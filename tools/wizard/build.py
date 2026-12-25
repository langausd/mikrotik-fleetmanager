#!/usr/bin/env python3
"""Builds the configuration wizard tools/wizard/site-wizard.html (TODO 113, DT2.10).

Usage:  tools/wizard/build.py            -> tools/wizard/site-wizard.html
        tools/wizard/build.py --check    write nothing, exit code 1 if the built file does not match the source
                                         (also in the pre-commit hook and in the CI)
        tools/wizard/build.py --data F   only the embedded data as JSON to F (parity test in node)

The page is a single file without network: wizard.html (frame, CSS), the data from tools/sitewizard.templates()
(sample data from cfm/work, inventory header, STAND.<lang>.md, bootstrap-manager.rsc filled in per language, all texts
WIZnnn) and wizard-core.js and wizard-ui.js. After a change to one of these sources – also to the sample
data or the texts – build again and commit the built file as well.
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
    # there must be no </script> in <script>; U+2028/2029 are line ends in old engines
    return s.replace("</", "<\\/").replace("\u2028", "\\u2028").replace("\u2029", "\\u2029")


def build():
    shell = (HIER / "wizard.html").read_text(encoding="utf-8")
    js = "window.CFM_WIZ_DATA = " + json.dumps(data(), ensure_ascii=False, sort_keys=True) + ";"
    out = shell.replace("/*DATA*/", script(js), 1)
    out = out.replace("/*CORE*/", script((HIER / "wizard-core.js").read_text(encoding="utf-8")), 1)
    out = out.replace("/*UI*/", script((HIER / "wizard-ui.js").read_text(encoding="utf-8")), 1)
    head = ("<!-- BUILT by tools/wizard/build.py from wizard.html, wizard-core.js, wizard-ui.js and the templates "
            "of the repo - do not edit by hand -->\n")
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
            print(i18n.text("TWD001", i18n.tool_lang()), file=sys.stderr)
            return 1
        return 0
    OUT.write_text(html, encoding="utf-8")
    print(f"{OUT.relative_to(ROOT)} ({len(html) // 1024} KB)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
