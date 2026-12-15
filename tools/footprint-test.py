#!/usr/bin/env python3
"""Tests für tools/footprint.py: Dateien je Gerät wie $cfmMfWant (mgr-mf.rsc) und Prüfung der Größen."""
import contextlib
import importlib.util
import io
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
_spec = importlib.util.spec_from_file_location("footprint", pathlib.Path(__file__).with_name("footprint.py"))
fp = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(fp)
MF = (ROOT / "cfm/work/lib/mgr-mf.rsc").read_text(encoding="utf-8")


def laufen(*args):
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        rc = fp.main(list(args) + ["--lang", "de"])
    return rc, out.getvalue()


class Regeln(unittest.TestCase):
    def setUp(self):
        self.fx = fp.index(None)

    def test_datenliste_wie_manager(self):
        # die feste Liste in $cfmMfWant plus die optionalen Dateien
        fest = re.search(r':foreach f in=\{([^}]*)\} do=\{ :set \(\$want', MF).group(1)
        opt = re.findall(r'\(\{"([a-z]+\.rsc)";1;0\}\)', MF)
        self.assertEqual(fp.DATEN, re.findall(r'"([^"]+)"', fest) + opt)

    def test_web_wie_manager(self):
        self.assertEqual(sorted(set(re.findall(r'"(web/[a-z-]+\.js)"', MF))),
                         ["web/cfm-dns.js", "web/cfm-editor.js", "web/cfm-monitor.js"])

    def test_switch(self):
        w = fp.want("SW1", "switch", self.fx, set())
        self.assertEqual(w[:2], ["lib/lib.rsc", "lib/agent.rsc"])
        self.assertNotIn("lib/lib-wifi.rsc", w)
        self.assertFalse([p for p in w if p.startswith(("lib/mgr-", "web/", "lib/ap.", "lib/router."))])
        self.assertIn("hosts/sw1.rsc", w)
        self.assertEqual(w[-2:], ["roles/switch.rsc", "hosts/sw1.post.rsc"])

    def test_ap_und_router(self):
        ap = fp.want("ap1", "ap", self.fx, set())
        self.assertIn("lib/lib-wifi.rsc", ap)
        self.assertIn("lib/ap.fbwatch.rsc", ap)
        rt = fp.want("rtr1", "router", self.fx, set())
        self.assertIn("web/cfm-dns.js", rt)
        self.assertIn("lib/router.wg.rsc", rt)
        self.assertNotIn("lib/lib-wifi.rsc", rt)

    def test_manager(self):
        w = fp.want("cm1", "switch,manager", self.fx, set())
        self.assertIn("lib/mgr-core.rsc", w)
        self.assertIn("web/cfm-editor.js", w)
        self.assertIn("lib/capsman.ssid.rsc", w)
        b = fp.want("cm2", "switch,manager-backup", self.fx, set())
        self.assertIn("roles/manager.rsc", b)
        self.assertIn("roles/manager-backup.rsc", b)

    def test_ungenutzte_module_fehlen(self):
        w = fp.want("sw1", "switch", self.fx, {"lib/base.snmp.rsc"})
        self.assertNotIn("lib/base.snmp.rsc", w)
        self.assertIn("lib/base.tls.rsc", w)


class Pruefung(unittest.TestCase):
    def test_beispieldaten_ohne_fehler(self):
        rc, out = laufen()
        self.assertEqual(rc, 0, out)
        self.assertRegex(out, r"(?m)^sw1 +switch ")

    def test_budget(self):
        rc, out = laufen("--budget", "1000")
        self.assertEqual(rc, 1)
        self.assertIn("sw1", out)

    def test_warnschwelle(self):
        rc, out = laufen("--warn", "100")
        self.assertEqual(rc, 0)
        self.assertIn("lib/agent.rsc", out)

    def test_grenze_nach_texten(self):
        # Marker werden vor dem Messen ersetzt: die Größe weicht von der Quelle ab
        src = (ROOT / "cfm/work/lib/agent.rsc").stat().st_size
        self.assertNotEqual(fp.groesse(str(ROOT / "cfm/work/lib/agent.rsc"), "lib/agent.rsc",
                                       fp.i18n.load_table("de"), {}), src)

    def test_falscher_aufruf(self):
        with contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(fp.main(["/gibt/es/nicht"]), 2)



class Kommentare(unittest.TestCase):
    def test_summe_wie_hochgeladen(self):
        # DG1.9: upload-seed.sh entfernt die Kommentare in lib/ und roles/; die Grenze gilt mit Kommentaren
        _rc, ohne = laufen()
        _rc, mit = laufen("--keep-comments")

        def summe(out):
            return float(re.search(r"^sw1 .*?(\d+\.\d) K", out, re.M).group(1))
        self.assertLess(summe(ohne), summe(mit) * 0.8)
        self.assertIn("ohne Kommentare", ohne)

    def test_grenze_mit_kommentaren(self):
        g = fp.groesse(str(ROOT / "cfm/work/lib/agent.rsc"), "lib/agent.rsc", fp.i18n.load_table("de"), {})
        self.assertGreater(g[0], g[1])
        g = fp.groesse(str(ROOT / "cfm/work/global.rsc"), "global.rsc", fp.i18n.load_table("de"), {})
        self.assertEqual(g[0], g[1])


if __name__ == "__main__":
    unittest.main()
