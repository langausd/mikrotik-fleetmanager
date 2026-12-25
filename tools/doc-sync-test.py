#!/usr/bin/env python3
"""Tests für tools/doc-sync.py (Übersetzungen abschnittsweise verfolgen, DG1.7.1) in einem Wegwerf-Verzeichnis."""
import os as _os
_os.environ["CFM_LANG"] = "de"  # die Tests prüfen die deutschen Texte
import contextlib
import importlib.util
import io
import json
import pathlib
import shutil
import tempfile
import unittest

HIER = pathlib.Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("ds", HIER / "doc-sync.py")
ds = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ds)

DE = """# Handbuch

## 1. Einleitung

Text eins.

### 1.1 Teil

Mehr Text, siehe [Teil](#11-teil).

```
$cfmStatus   # zeigt den Stand
```

#### Unterpunkt

Klein.

## 2. Schluss

Ende.
"""

EN = """# Manual

## 1. Introduction

Text one.

### 1.1 Part

More text, see [part](#11-part).

```
$cfmStatus   # shows the state
```

#### Subitem

Small.

## 2. End

The end.
"""


class DocSync(unittest.TestCase):
    def setUp(self):
        self.tmp = pathlib.Path(tempfile.mkdtemp())
        (self.tmp / "docs").mkdir()
        self.de = self.tmp / "docs" / "guide_de.md"
        self.en = self.tmp / "docs" / "guide.md"
        self.de.write_text(DE, encoding="utf-8")
        self.en.write_text(EN, encoding="utf-8")
        ds.ROOT, ds.STORE = self.tmp, self.tmp / "docs" / "i18n-sync.json"
        self.run_("init", "guide", "en=docs/guide.md", "de=docs/guide_de.md")

    def tearDown(self):
        shutil.rmtree(self.tmp)

    def run_(self, *args):
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            rc = ds.main(list(args))
        self.out = buf.getvalue()
        return rc

    def ersetze(self, datei, alt, neu):
        t = datei.read_text(encoding="utf-8")
        self.assertIn(alt, t)
        datei.write_text(t.replace(alt, neu), encoding="utf-8")

    def test_init_gleich(self):
        self.assertEqual(self.run_("check"), 0, self.out)
        self.assertIn("alle Fassungen gleich", self.out)
        st = json.loads(ds.STORE.read_text())
        self.assertEqual(list(st["docs"]["guide"]["files"]), ["en", "de"])
        self.assertEqual(set(st["docs"]["guide"]["sections"]), {"/1", "1", "1.1", "1.1/1", "2"})

    def test_aenderung_nachziehen_markieren_bestaetigen(self):
        self.ersetze(self.de, "Text eins.", "Text eins, jetzt länger.")
        self.assertEqual(self.run_("check"), 1)
        self.assertIn("guide 1 ", self.out)
        self.assertIn("in de geändert, en nachziehen", self.out)
        self.assertEqual(self.run_("check", "--release"), 1)
        self.assertEqual(self.run_("check", "--hook"), 0)
        self.run_("mark", "guide", "1", "en")
        self.assertIn("> **Possibly outdated** – current: [German version](guide_de.md#1-einleitung)",
                      self.en.read_text())
        self.assertEqual(self.run_("check", "--release"), 0, self.out)
        self.assertEqual(self.run_("check"), 1)
        self.run_("known-issues")
        self.assertIn("`docs/guide.md` 1 „Introduction“", self.out)
        self.ersetze(self.en, "Text one.", "Text one, now longer.")
        self.run_("ok", "guide", "1")
        self.assertNotIn("Possibly outdated", self.en.read_text())
        self.assertEqual(self.run_("check"), 0, self.out)

    def test_leerraum_ist_keine_aenderung(self):
        self.ersetze(self.de, "Mehr Text, siehe", "Mehr  Text,\nsiehe")
        self.assertEqual(self.run_("check"), 0, self.out)

    def test_beide_geaendert(self):
        self.ersetze(self.de, "Ende.", "Das Ende.")
        self.ersetze(self.en, "The end.", "Finally the end.")
        self.assertEqual(self.run_("check"), 1)
        self.assertIn("prüfen, dann ok", self.out)

    def test_geruest_ungleich(self):
        self.ersetze(self.de, "## 2. Schluss", "### 1.2 Neu\n\nx\n\n## 2. Schluss")
        self.assertEqual(self.run_("check"), 1)
        self.assertIn("Gerüst de weicht von en ab bei Überschrift 5 (docs/guide_de.md:19): en ## 2, de ### 1.2", self.out)
        with self.assertRaises(SystemExit):
            self.run_("ok", "guide", "--all")

    def test_umnummerieren(self):
        for d, a, b in ((self.de, "## 2. Schluss", "## 3. Schluss"), (self.en, "## 2. End", "## 3. End")):
            self.ersetze(d, a, b)
        self.assertEqual(self.run_("check"), 0, self.out)
        self.assertIn("2 → 3: nur umnummeriert", self.out)
        self.run_("ok", "guide", "3")
        st = json.loads(ds.STORE.read_text())
        self.assertIn("3", st["docs"]["guide"]["sections"])
        self.assertNotIn("2", st["docs"]["guide"]["sections"])

    def test_stub_und_nur(self):
        self.run_("init", "nur-de", "de=docs/guide_de.md")
        self.run_("stub", "nur-de", "en", "docs/stub.md")
        stub = (self.tmp / "docs" / "stub.md").read_text()
        self.assertIn("> **Translation pending** – current: [German version](guide_de.md#11-teil)", stub)
        self.assertEqual(self.run_("check", "--release"), 0, self.out)
        self.run_("status")
        self.assertIn("nur-de", self.out)
        self.assertIn("5 markiert", self.out)
        # Korrektur in de bestätigen, en bleibt ausstehend
        self.ersetze(self.de, "Ende.", "Ende!")
        self.run_("ok", "nur-de", "2", "--nur", "de")
        self.assertIn("Translation pending", (self.tmp / "docs" / "stub.md").read_text().split("## 2.")[1])
        self.run_("check", "--release")
        self.assertNotIn("nur-de", self.out)  # (guide teilt sich guide_de.md und meldet die Änderung)

    def test_kaputter_link(self):
        self.ersetze(self.en, "(#11-part)", "(#11-teil)")
        self.assertEqual(self.run_("check"), 1)
        self.assertIn("Link auf #11-teil in docs/guide.md kommt nicht an", self.out)

    def test_code_nur_kommentar_unterschied(self):
        self.assertNotIn("Codeblöcke", (self.run_("check"), self.out)[1])
        self.ersetze(self.en, "$cfmStatus   # shows", "$cfmStatus detail=yes  # shows")
        self.run_("check")
        self.assertIn("Warnung guide 1.1: Codeblöcke", self.out)
        self.run_("ok", "guide", "1.1")                 # nennt den Unterschied beim Bestätigen, danach Ruhe
        self.assertIn("Warnung guide 1.1: Codeblöcke", self.out)
        self.run_("check")
        self.assertNotIn("Codeblöcke", self.out)

    def test_textblock_wird_uebersetzt(self):
        self.ersetze(self.de, "Ende.", "Ende.\n\n```text\nManager ─▶ Gerät\n```")
        self.ersetze(self.en, "The end.", "The end.\n\n```text\nmanager ─▶ device\n```")
        self.run_("ok", "guide", "2")
        self.run_("check")
        self.assertNotIn("Codeblöcke", self.out)

    def test_slug_wie_github(self):
        v = {}
        self.assertEqual(ds.slug("8.19 WLAN-Kanäle planen (DW3.9.2, DW3.9.3)", v), "819-wlan-kanäle-planen-dw392-dw393")
        self.assertEqual(ds.slug("`git-hooks/pre-commit`", v), "git-hookspre-commit")
        self.assertEqual(ds.slug("4.3 `profiles.rsc` – Port-Profile", v), "43-profilesrsc--port-profile")
        self.assertEqual(ds.slug("`git-hooks/pre-commit`", v), "git-hookspre-commit-1")


if __name__ == "__main__":
    unittest.main()
