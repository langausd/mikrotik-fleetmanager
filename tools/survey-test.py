#!/usr/bin/env python3
"""Tests for tools/survey.py: evaluation of the survey from issues and filled-in copies, both languages."""
import contextlib
import importlib.util
import io
import json
import pathlib
import re
import unittest
import unittest.mock

ROOT = pathlib.Path(__file__).resolve().parent.parent
_spec = importlib.util.spec_from_file_location("survey", pathlib.Path(__file__).with_name("survey.py"))
sv = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(sv)
T = sv.i18n.translator("de")

# this is how GitHub renders an issue from the form (sections ### label, boxes as - [X], empty fields _No response_)
ISSUE = """### 1. How many MikroTik devices do you manage?

11–20

### 3. Which device types?

- [X] Routers (hEX, RB5009, CCR, L009 …)
- [ ] Switches (CRS, CSS)
- [X] CHR in VMs

### 4. Smallest device in the fleet

hAP ac lite

### 6. How do you manage the devices today?

- [X] Winbox/WebFig by hand
- [ ] Ansible or similar

### 6. …

_No response_

### 13. What matters to you? (tick any; some exist already, some are planned)

- [X] full IPv6 (including VRRP, per-client rules)
- [X] central admin login via RADIUS

### 18. Contact

jemand@example.org
"""


def ausfuellen(lang, ersetzungen):
    s = (ROOT / "docs" / lang / "SURVEY.md").read_text(encoding="utf-8")
    for a, b in ersetzungen:
        assert a in s, a
        s = s.replace(a, b, 1)
    return s


class Bogen(unittest.TestCase):
    def test_sprachen_gleich_aufgebaut(self):
        de, en = sv.bogen("de"), sv.bogen("en")
        self.assertEqual(sorted(de), list(range(1, 21)))
        self.assertEqual(sorted(de), sorted(en))
        for nr in de:
            self.assertEqual(len(de[nr]["opts"]), len(en[nr]["opts"]), nr)
        self.assertEqual(len(de[13]["opts"]), 21)

    def test_formulare_passen_zum_bogen(self):
        # every option of the issue forms is an option of the questionnaire (otherwise the evaluation counts it as free
        # text)
        a = sv.Auswertung()
        for f, lang in (("umfrage-de.yml", "de"), ("survey-en.yml", "en")):
            y = (ROOT / ".github/ISSUE_TEMPLATE" / f).read_text(encoding="utf-8")
            for block in re.split(r"\n  - type: ", y)[1:]:
                m = re.search(r'label: "(\d+)\. ', block)
                if not m:
                    continue
                nr = int(m.group(1))
                for o in re.findall(r'^        - (?:label: )?"(.*)"$', block, re.M):
                    self.assertIsNotNone(a.option(nr, o.replace('\\"', '"')), f"{f} {nr}: {o}")


class Auswerten(unittest.TestCase):
    def test_mail_beide_sprachen(self):
        a = sv.Auswertung()
        a.datei(ausfuellen("de", [("[ ] 5–10", "[x] 5–10"), ("(Modell): ____", "(Modell): hEX RB750Gr3"),
                                  ("[ ] anderes: ____", "[x] anderes: eigene Skripte"),
                                  ("* [ ] Redundanz", "* [x] Redundanz"), ("* [ ] IPv6", "* [x] IPv6"),
                                  ("(optional, nur wenn du testen magst): ____", "(optional, nur wenn du testen magst): a@b.de")]), "a1")
        a.datei(ausfuellen("en", [("[ ] 5–10", "[X] 5–10"), ("* [ ] full IPv6", "* [x] full IPv6")]), "a2")
        self.assertEqual(a.n, 2)
        self.assertEqual(a.zahl[(1, 1)], 2)
        ipv6 = sv.bogen("de")[13]["opts"].index(next(o for o in sv.bogen("de")[13]["opts"] if o.startswith("IPv6")))
        self.assertEqual(a.zahl[(13, ipv6)], 2)
        self.assertIn("hEX RB750Gr3", a.frei[4])
        self.assertIn("eigene Skripte", a.frei[6])
        r = a.bericht("de", T)
        self.assertIn("2 Antworten.", r)
        self.assertNotIn("a@b.de", r)
        self.assertIn("a@b.de", a.bericht("de", T, kontakte=True))
        # Question 13 sorted by votes: IPv6 (2) before redundancy (1) before the rest
        teil = r[r.index("## 13."):r.index("## 14.")]
        self.assertLess(teil.index("IPv6"), teil.index("Redundanz"))

    def test_leere_kopie_zaehlt_nicht(self):
        a = sv.Auswertung()
        a.datei((ROOT / "docs/de/SURVEY.md").read_text(encoding="utf-8"), "leer")
        self.assertEqual(a.n, 0)

    def test_issue(self):
        a = sv.Auswertung()
        a.issue(ISSUE, "#1")
        self.assertEqual(a.n, 1)
        self.assertEqual(a.zahl[(1, 2)], 1)
        self.assertEqual(a.zahl[(3, 0)], 1)
        self.assertEqual(a.zahl[(3, 5)], 1)
        self.assertNotIn((3, 1), a.zahl)
        self.assertEqual(a.zahl[(6, 0)], 1)
        self.assertEqual(a.frei[4], ["hAP ac lite"])
        self.assertNotIn(6, a.frei)
        self.assertEqual(sum(v for (nr, _i), v in a.zahl.items() if nr == 13), 2)
        self.assertNotIn("jemand@example.org", a.bericht("en", sv.i18n.translator("en")))

    def test_marken_und_titel(self):
        # copies from before 1.0 have no marks "✔", the issues were called "Umfrage 1.0"/"Survey 1.0": count both
        neu = (ROOT / "docs/de/SURVEY.md").read_text(encoding="utf-8")
        self.assertIn("Redundanz: VRRP-Router, Backup-Manager ✔", neu)
        alt = re.sub(r" \(?✔\)?$", "", neu, flags=re.M)
        a = sv.Auswertung()
        for t in (neu, alt):
            a.datei(t.replace("* [ ] Redundanz", "* [x] Redundanz").replace("[ ] ja, im Labor/CHR", "[x] ja, im Labor/CHR"), "x")
        self.assertEqual(a.n, 2)
        self.assertEqual([v for (nr, _i), v in a.zahl.items() if nr == 13], [2])
        self.assertEqual(a.frei, {})
        antwort = [{"title": t, "body": ""} for t in ("Umfrage", "Umfrage 1.0", "Survey", "Survey 1.0", "Umfragewerte", "Bug")]
        with unittest.mock.patch.object(sv.urllib.request, "urlopen") as u:
            u.return_value.__enter__.return_value = io.StringIO(json.dumps(antwort))
            self.assertEqual([i["title"] for i in sv.issues("x/y", T)], ["Umfrage", "Umfrage 1.0", "Survey", "Survey 1.0"])

    def test_aufruf(self):
        with contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(sv.main([]), 2)
            self.assertEqual(sv.main(["/gibt/es/nicht.md"]), 1)


if __name__ == "__main__":
    unittest.main()
