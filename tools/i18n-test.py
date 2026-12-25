#!/usr/bin/env python3
"""Tests for tools/i18n.py (DG1.7.2): markers, escaping per target language, log IDs, patterns for the lab."""
import os
import re
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import i18n  # noqa: E402

TAB = {
    "TST001": {"log": True, "text": "Apply auf {h} fehlgeschlagen: {e}"},
    "TST002": {"log": False, "text": 'Wert "{v}" kostet $5\\nzweite Zeile'},
    "TST003": {"log": True, "text": ":{res}:{d} Rest {t}"},
    "TST004": {"log": False, "text": "Klammer {{x}} bleibt"},
    "TST005": {"log": False, "text": "nur {a}"},
    "TST006": {"log": False, "text": "</script> {n}"},
    "TST007": {"log": True, "text": "Gerät {n} läuft – Größe übrig"},
}


class Render(unittest.TestCase):
    def test_rsc_log_mit_id_und_verkettung(self):
        out = i18n.expand(':log error ({%TST001 h=$host e=($err . "!")%})', TAB, "rsc")
        self.assertEqual(out, ':log error ("cfm-TST001 Apply auf " . $host . " fehlgeschlagen: " . ($err . "!"))')

    def test_rsc_escaping(self):
        out = i18n.expand("({%TST002 v=$x%})", TAB, "rsc")
        self.assertEqual(out, '("Wert \\"" . $x . "\\" kostet \\$5\\nzweite Zeile")')

    def test_maschinenwerte_direkt_an_der_id(self):
        out = i18n.expand("({%TST003 res=$r d=$d t=$t%})", TAB, "rsc")
        self.assertTrue(out.startswith('("cfm-TST003:" . $r . ":" . $d . " Rest " . $t'), out)

    def test_doppelte_klammer(self):
        self.assertEqual(i18n.expand("{%TST004%}", TAB, "js"), '"Klammer {x} bleibt"')

    def test_einzelner_platzhalter_bleibt_string(self):
        # only one placeholder: "" in front, so that the result is a string
        self.assertEqual(i18n.expand("{%TST005 a=$n%}", TAB, "rsc"), '"nur " . $n')
        self.assertEqual(i18n.expand("{%TST005 a=n%}", TAB, "js"), '"nur " + (n)')

    def test_js_skript_ende_maskiert(self):
        self.assertIn("<\\/script>", i18n.expand("{%TST006 n=1%}", TAB, "js"))

    def test_log_text_ascii(self):
        # Remote syslog turns non-ASCII into "?": :log and :error get the conversion when building
        want = '"cfm-TST007 Geraet " . $n . " laeuft - Groesse uebrig"'
        for pre in (":log warning (", ":error (", ':if ($x) do={ :log info (', '$cfmWarn ("x"); :log info ('):
            self.assertEqual(i18n.expand(pre + "{%TST007 n=$n%})", TAB, "rsc"), pre + want + ")", pre)

    def test_log_huelle_setzt_zur_laufzeit_um(self):
        # $cfmLog/$cfmWarn convert themselves ($cfmAsc) and show the text in the dry run: umlauts stay (TODO 111),
        # characters without a conversion are an error when building nevertheless
        for pre in ("$cfmLog (", "$cfmWarn (", ':log info "x"; $cfmWarn ('):
            self.assertIn("Gerät", i18n.expand(pre + "{%TST007 n=$n%})", TAB, "rsc"), pre)
        tab = dict(TAB, TST008={"log": True, "text": "Smiley ☺"})
        with self.assertRaises(i18n.I18nError):
            i18n.expand("$cfmWarn ({%TST008%})", tab, "rsc")

    def test_asc_tabelle_wie_generator(self):
        # $cfmAsc (agent.rsc, mgr-core.rsc) has to convert the same characters as ASCII_MAP
        import re
        for fn in ("cfm/work/lib/agent.rsc", "cfm/work/lib/mgr-core.rsc"):
            s = open(os.path.join(i18n.ROOT, fn), encoding="utf-8").read()
            blk = s[s.find(":global cfmAsc do="):][:2500]
            pairs = re.findall(r'\{"((?:\\[0-9A-F]{2})+)";"((?:\\"|[^"])*)"\}', blk)
            d = {bytes.fromhex(k.replace("\\", "")).decode(): v.replace('\\"', '"') for k, v in pairs}
            self.assertEqual(d, i18n.ASCII_MAP, fn)

    def test_ausgabe_behaelt_umlaute(self):
        for pre in (":put (", ":set m (", ':log info "x"; :put ('):
            self.assertIn("Gerät", i18n.expand(pre + "{%TST007 n=$n%})", TAB, "rsc"), pre)
        self.assertIn("läuft", i18n.expand("x = {%TST007 n=n%};", TAB, "js"))

    def test_log_text_ohne_umschrift_ist_fehler(self):
        tab = dict(TAB, TST008={"log": True, "text": "Smiley ☺"})
        with self.assertRaises(i18n.I18nError):
            i18n.expand(":log info ({%TST008%})", tab, "rsc")

    def test_marker_im_argument(self):
        out = i18n.expand("x = {%TST005 a=(ok ? {%TST004%} : '')%};", TAB, "js")
        self.assertEqual(out, "x = \"nur \" + ((ok ? \"Klammer {x} bleibt\" : ''));")

    def test_platzhalter_passen_nicht(self):
        with self.assertRaises(i18n.I18nError):
            i18n.expand("{%TST001 h=$h%}", TAB, "rsc")
        with self.assertRaises(i18n.I18nError):
            i18n.expand("{%TST005 a=$a b=$b%}", TAB, "rsc")

    def test_unbekannte_id(self):
        with self.assertRaises(i18n.I18nError):
            i18n.expand("{%TST999%}", TAB, "rsc")

    def test_einzelne_klammer_im_text(self):
        with self.assertRaises(i18n.I18nError):
            i18n.parse_text("kaputt { hier")


class Tabellen(unittest.TestCase):
    def test_sprachen_gleich(self):
        # both tables: same IDs, flags, placeholders and machine values
        de, en = i18n.load_table("de"), i18n.load_table("en")
        self.assertEqual(sorted(de), sorted(en))
        for m in de:
            self.assertEqual(de[m]["log"], en[m]["log"], m)
            self.assertEqual(sorted(i18n.placeholders(de[m]["text"])), sorted(i18n.placeholders(en[m]["text"])), m)
            self.assertEqual(i18n.machine_prefix(de[m]["text"]), i18n.machine_prefix(en[m]["text"]), m)

    def test_build_dir_entfernt_modultabellen(self):
        with tempfile.TemporaryDirectory() as d:
            lib = os.path.join(d, "work", "lib")
            os.makedirs(lib)
            with open(os.path.join(lib, "x.y.rsc"), "w") as fh:
                fh.write(":log info ({%XYY001 n=$n%})\n")
            for lg, t in (("de", "Modul {n}"), ("en", "module {n}")):
                with open(os.path.join(lib, f"x.y.{lg}.tsv"), "w") as fh:
                    fh.write(f"XYY001\tL\t{t}\n")
            i18n.build_dir(d, "en")
            self.assertEqual(sorted(os.listdir(lib)), ["x.y.rsc"])
            with open(os.path.join(lib, "x.y.rsc")) as fh:
                self.assertEqual(fh.read(), ':log info ("cfm-XYY001 module " . $n)\n')



class Languages(unittest.TestCase):
    """Bilingual comments in the templates (DG1.7.4)"""

    SRC = ('# ====\n#de Kopf\n#de  zwei\n#en Head\n# ====\n:local a "x"   ;#de Name ;#en name\n'
           '               ;#de nur "a" ;#en only "a"\n  #de innen\n  #en inside\n:put "#de bleibt"; # neutral\n#define x\n')

    def test_lines(self):
        self.assertEqual(i18n.lang_lines(self.SRC, "de"),
                         '# ====\n# Kopf\n#  zwei\n# ====\n:local a "x"   ;# Name\n               ;# nur "a"\n'
                         '  # innen\n:put "#de bleibt"; # neutral\n#define x\n')
        en = i18n.lang_lines(self.SRC, "en")
        self.assertIn('# Head\n# ====\n:local a "x"   ;# name\n               ;# only "a"\n  # inside\n', en)
        self.assertEqual(i18n.lang_lines(en, "de"), en)

    def test_gaps(self):
        self.assertEqual(i18n.lang_gaps(self.SRC), [])
        self.assertEqual(i18n.lang_gaps("#de a\n\n#en b\n#de c\n:put 1 ;#de d\n"), [1, 5])

    def test_templates(self):
        """every template: the English version has no umlauts in comments, both have the same code"""
        files = i18n.template_files()
        self.assertGreater(len(files), 14)
        for p in files:
            with open(p, encoding="utf-8") as fh:
                src = fh.read()
            code = {}
            for lg in ("de", "en"):
                out = i18n.lang_lines(src, lg)
                self.assertNotRegex(out, r"#(de|en) ", p)
                code[lg] = [re.sub(r"\s*;#.*$", "", x) for x in out.split("\n") if not x.lstrip().startswith("#")]
                for x in out.split("\n"):
                    c = re.search(r"(?:^\s*|;)#.*$", x)
                    if lg == "en" and c:
                        self.assertNotRegex(c.group(0), "[äöüßÄÖÜ]", p)
            self.assertEqual(code["de"], code["en"], p)


class Einbetten(unittest.TestCase):
    """embed (0.9.1): tools as a single file carry their texts in a generated block"""

    SRC = ('import sys\n\n' + i18n.EMBED_START + "\nalt\n" + i18n.EMBED_END + "\n\n"
           'def f(n):\n    return T("TQQ001", n=n) + "|" + T("TQQ002")\n')

    def tabellen(self, d, de2="Klammer {{x}} bleibt"):
        for lg, t1, t2 in (("de", "Gerät {n} fehlt", de2), ("en", "device {n} missing", "brace {{x}} stays")):
            with open(os.path.join(d, lg + ".tsv"), "w", encoding="utf-8") as fh:
                fh.write(f"TQQ000\t-\tTest\nTQQ001\tL\t{t1}\nTQQ002\t-\t{t2}\nTQQ003\t-\tungenutzt\n")

    def lauf(self, src, lang):
        g = {"__file__": "/nirgends/tools/x.py"}
        old = os.environ.get("CFM_LANG")
        os.environ["CFM_LANG"] = lang
        try:
            exec(compile(src, "x.py", "exec"), g)
        finally:
            if old is None:
                os.environ.pop("CFM_LANG")
            else:
                os.environ["CFM_LANG"] = old
        return g

    def test_block_und_sprachen(self):
        with tempfile.TemporaryDirectory() as d:
            self.tabellen(d)
            out = i18n.embed(self.SRC, table_dir=d)
            self.assertNotIn("TQQ003", out)
            self.assertEqual(i18n.embed(out, table_dir=d), out)  # twice the same
            self.assertEqual(self.lauf(out, "de")["f"](3), "cfm-TQQ001 Gerät 3 fehlt|Klammer {x} bleibt")
            g = self.lauf(out, "en")
            self.assertEqual(g["f"](3), "cfm-TQQ001 device 3 missing|brace {x} stays")
            g["set_lang"]("de")
            self.assertEqual(g["LANG"], "de")
            g["set_lang"]("xx")  # unknown: go on with CFM_LANG/locale
            self.assertIn(g["LANG"], ("de", "en"))

    def test_shell(self):
        src = ("#!/bin/bash\n" + i18n.EMBED_START + "\n" + i18n.EMBED_END + "\n"
               'echo "$(T TQQ001 n="a b")|$(T TQQ002)|$(T TQQ004 x="it\'s")"\n')
        with tempfile.TemporaryDirectory() as d:
            self.tabellen(d)
            for lg in ("de", "en"):
                with open(os.path.join(d, lg + ".tsv"), "a", encoding="utf-8") as fh:
                    fh.write("TQQ004\t-\t'{x}' \"q\" $HOME\n")
            out = i18n.embed(src, table_dir=d, kind="sh")
            self.assertEqual(i18n.embed(out, table_dir=d, kind="sh"), out)
            p = os.path.join(d, "x.sh")
            with open(p, "w", encoding="utf-8") as fh:
                fh.write(out)
            for lg, want in (("de", "cfm-TQQ001 Gerät a b fehlt|Klammer {x} bleibt|'it's' \"q\" $HOME"),
                             ("en", "cfm-TQQ001 device a b missing|brace {x} stays|'it's' \"q\" $HOME")):
                r = subprocess.run(["bash", p], capture_output=True, text=True, env=dict(os.environ, CFM_LANG=lg))
                self.assertEqual(r.stdout.strip(), want, r.stderr)

    def test_veraltet_und_fehlend(self):
        with tempfile.TemporaryDirectory() as d:
            self.tabellen(d)
            out = i18n.embed(self.SRC, table_dir=d)
        with tempfile.TemporaryDirectory() as d:
            self.tabellen(d, de2="anders")
            self.assertNotEqual(i18n.embed(out, table_dir=d), out)
        with tempfile.TemporaryDirectory() as d:
            self.tabellen(d)
            with self.assertRaises(i18n.I18nError):
                i18n.embed(self.SRC.replace("TQQ002", "TQQ009"), table_dir=d)
            with self.assertRaises(i18n.I18nError):
                i18n.embed("kein Block", table_dir=d)


class Muster(unittest.TestCase):
    def test_text_re_trifft_den_text(self):
        t = i18n.text("APL033", "en", free=5, req=9)
        self.assertTrue(re.search(i18n.text_re("APL033", "en", ere=True), t))
        self.assertTrue(re.search(i18n.text_re("APL033", "en", ere=True, req="9"), t))
        self.assertFalse(re.search(i18n.text_re("APL033", "en", ere=True, req="8"), t))

    def test_text_re_trifft_umlaut_und_umschrift(self):
        for ere in (False, True):
            p = i18n.text_re("APL013", "de", ere=ere)
            for s in ("cfm-APL013 Agent läuft bereits - bitte später erneut",
                      "cfm-APL013 Agent laeuft bereits - bitte spaeter erneut"):
                r = subprocess.run(["grep", "-E" if ere else "-G", "-q", p], input=s, text=True)
                self.assertEqual(r.returncode, 0, (ere, p, s))

    def test_unbekannte_id_nie_leeres_muster(self):
        r = subprocess.run([sys.executable, os.path.join(HERE, "i18n.py"), "text", "--lang", "de", "--re", "APL" + "999"],
                           capture_output=True, text=True)
        self.assertEqual(r.returncode, 1)
        self.assertTrue(r.stdout)  # grep -q "" would match everything
        self.assertNotIn(r.stdout, "cfm-APL033 Platz fehlt")


    def test_cfmasc_gleich_ascii_map(self):
        # $cfmAsc (conversion at run time, TODO 115) is in agent.rsc and mgr-core.rsc: both the same and with the same
        # pairs as ASCII_MAP of the generator
        lib = os.path.join(HERE, "..", "cfm", "work", "lib")
        fns = []
        for f in ("agent.rsc", "mgr-core.rsc"):
            src = open(os.path.join(lib, f), encoding="utf-8").read()
            i = src.index(":global cfmAsc do={")
            fns.append(src[i:src.index("\n}\n", i)])
        self.assertEqual(fns[0], fns[1])
        pairs = re.findall(r'\{"((?:\\[0-9A-F]{2})+)";"((?:\\"|[^"])*)"\}', fns[0])
        got = {bytes.fromhex(k.replace("\\", "")).decode("utf-8"): v.replace('\\"', '"') for k, v in pairs}
        self.assertEqual(got, i18n.ASCII_MAP)


if __name__ == "__main__":
    unittest.main()
