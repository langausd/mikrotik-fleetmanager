#!/usr/bin/env python3
"""Baut den Konfigurations-Wizard tools/wizard/site-wizard.html (TODO 113, DT2.10).

Aufruf: tools/wizard/build.py            -> tools/wizard/site-wizard.html
        tools/wizard/build.py --check    nichts schreiben, Exit-Code 1, wenn die gebaute Datei nicht zur Quelle passt
                                         (auch im Pre-Commit-Hook und in der CI)
        tools/wizard/build.py --data F   nur die eingebetteten Daten als JSON nach F (Paritätstest in node)

Die Seite ist eine einzelne Datei ohne Netz: wizard.html (Rahmen, CSS), die Daten aus tools/sitewizard.templates()
(Beispieldaten aus cfm/work, Inventar-Kopf, STAND.<lang>.md, bootstrap-manager.rsc je Sprache ausgefüllt, alle Texte
WIZnnn) sowie wizard-core.js und wizard-ui.js. Nach einer Änderung an einer dieser Quellen – auch an den
Beispieldaten oder den Texten – neu bauen und die gebaute Datei mit committen.
"""
import json
import pathlib
import sys

HIER = pathlib.Path(__file__).resolve().parent
ROOT = HIER.parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import i18n  # noqa: E402
import sitewizard  # noqa: E402

OUT = HIER / "site-wizard.html"


def data():
    d = sitewizard.templates(str(ROOT))
    d["langs"] = i18n.langs()
    return d


def script(s):
    # in <script> darf kein </script> stehen; U+2028/2029 sind in alten Engines Zeilenenden
    return s.replace("</", "<\\/").replace("\u2028", "\\u2028").replace("\u2029", "\\u2029")


def build():
    shell = (HIER / "wizard.html").read_text(encoding="utf-8")
    js = "window.CFM_WIZ_DATA = " + json.dumps(data(), ensure_ascii=False, sort_keys=True) + ";"
    out = shell.replace("/*DATA*/", script(js), 1)
    out = out.replace("/*CORE*/", script((HIER / "wizard-core.js").read_text(encoding="utf-8")), 1)
    out = out.replace("/*UI*/", script((HIER / "wizard-ui.js").read_text(encoding="utf-8")), 1)
    head = ("<!-- GEBAUT von tools/wizard/build.py aus wizard.html, wizard-core.js, wizard-ui.js und den Vorlagen "
            "des Repos - nicht von Hand ändern -->\n")
    return out.replace("<!doctype html>\n", "<!doctype html>\n" + head, 1)


def main(argv):
    if "--data" in argv:
        p = pathlib.Path(argv[argv.index("--data") + 1])
        p.write_text(json.dumps(data(), ensure_ascii=False), encoding="utf-8")
        return 0
    html = build()
    if "--check" in argv:
        cur = OUT.read_text(encoding="utf-8") if OUT.exists() else ""
        if cur != html:
            print("tools/wizard/site-wizard.html passt nicht zur Quelle: tools/wizard/build.py ausführen", file=sys.stderr)
            return 1
        return 0
    OUT.write_text(html, encoding="utf-8")
    print(f"{OUT.relative_to(ROOT)} ({len(html) // 1024} KB)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
