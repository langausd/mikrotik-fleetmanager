#!/usr/bin/env python3
"""Tests für tools/release-check.py (Standortdaten-Prüfung, TODO 106) mit einem erfundenen Overlay."""
import os as _os
_os.environ["CFM_LANG"] = "de"  # die Tests prüfen die deutschen Texte
import importlib.util
import pathlib
import shutil
import subprocess
import sys
import tempfile
import unittest

HIER = pathlib.Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("rc", HIER / "release-check.py")
rc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(rc)

# erfundene Standortdaten (keine echten): MAC mit Hersteller-Präfix, Seriennummer, Gerätename, Domain, Netz
OVERLAY = {
    "global.rsc": ':global cfmG {"domain"="haus-zz9.de";"notify"={"url"="http://ha:8123/api/webhook/AbCdEf123456XyZ"}}\n',
    "vlans.rsc": ':global cfmVlans {"lan"={"id"=10;"net"="192.168.231.0/24"};"lab"={"net"="192.168.88.0/24"}}\n',
    "meta/inventory.rsc": ':global cfmInv {\n  "kuechen-ap"={"serial"="HQZ0912ABCD";"ring"=0}\n}\n',
    "leases.rsc": ':global cfmLeases {"10"={"tv"={"mac"="4C:5E:0C:12:34:56"};"x"={"mac"="02:00:00:00:00:07"}}}\n',
    "hosts/wohnzimmer-sw.rsc": ':global cfmHost {"ports"={}}\n',
    "hosts/sw1.rsc": ':global cfmHost {"ports"={}}\n',
}


class ReleaseCheck(unittest.TestCase):
    def setUp(self):
        self.tmp = pathlib.Path(tempfile.mkdtemp())
        self.ov = self.tmp / "site-zz9"
        for name, text in OVERLAY.items():
            p = self.ov / name
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(text, encoding="utf-8")
        self.m = rc.muster([self.ov])
        self.rx = rc.suchmuster(self.m)

    def tearDown(self):
        shutil.rmtree(self.tmp)

    def arten(self, text):
        return sorted(art for _, (art, _) in rc.pruefe_text(self.rx, self.m, text))

    def test_muster_aus_dem_overlay(self):
        for w, art in [("haus-zz9.de", "Domain"), ("192.168.231.", "Netz"), ("hqz0912abcd", "Seriennummer"),
                       ("kuechen-ap", "Gerätename"), ("4c:5e:0c:12:34:56", "MAC"), ("abcdef123456xyz", "Webhook-ID"),
                       ("wohnzimmer-sw", "Gerätename"), ("zz9", "Standortname")]:
            self.assertEqual(self.m.get(w, ("fehlt",))[0], art, w)

    def test_allgemeine_werte_kein_muster(self):
        # Werks-Netz, Beispiel-MAC, kurzer Hostname, Werte aus Vorlage/Labor
        for w in ["192.168.88.", "02:00:00:00:00:07", "sw1", "192.168.10."]:
            self.assertNotIn(w, self.m)

    def test_treffer_im_text(self):
        self.assertEqual(self.arten("Gateway 192.168.231.1 am kuechen-ap"), ["Gerätename", "Netz"])
        self.assertEqual(self.arten('"mac"="4c:5e:0c:12:34:56"'), ["MAC"])
        # nur ganze Wörter bzw. ganze Netze
        self.assertEqual(self.arten("10.192.168.2310 und 0xzz9f und kuechen-apx"), [])
        self.assertEqual(self.arten("site-zz9 und ZZ9"), ["Standortname", "Standortname"])

    def test_ausgabe_ohne_muster(self):
        # ohne Treffer im Repo: Exit 0, die Werte des Overlays tauchen nicht auf
        r = subprocess.run([sys.executable, str(HIER / "release-check.py"), "--tree-only", "--overlay", str(self.ov)],
                           capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("keine Treffer", r.stdout)
        for w in ["zz9", "192.168.231", "HQZ0912ABCD", "kuechen-ap"]:
            self.assertNotIn(w, r.stdout)

    def test_treffer_ohne_wert_in_der_ausgabe(self):
        # ein Overlay "site-probelauf": das Wort steht in der Doku -> Treffer, Ausgabe nennt Datei und Art, nicht
        # das Wort und nicht den Namen des Overlays
        ov = self.tmp / "site-probelauf"
        ov.mkdir()
        r = subprocess.run([sys.executable, str(HIER / "release-check.py"), "--tree-only", "--overlay", str(ov)],
                           capture_output=True, text=True)
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        self.assertIn("README.md:", r.stdout)
        self.assertIn("Standortname (Overlay 1)", r.stdout)
        self.assertNotIn("probelauf", r.stdout.lower())

    def test_ohne_overlay(self):
        leer = self.tmp / "site-q"   # Name zu kurz für ein Muster
        leer.mkdir()
        r = subprocess.run([sys.executable, str(HIER / "release-check.py"), "--tree-only", "--overlay", str(leer)],
                           capture_output=True, text=True)
        self.assertEqual(r.returncode, 0)
        self.assertIn("0 Muster", r.stdout)


if __name__ == "__main__":
    unittest.main()
