#!/usr/bin/env python3
"""Tests for tools/editor/cfm-diff.js (line diff in the cfm editor, TODO 102, DT3.1.3).

Runs the file in gjs or node and compares with expected outputs: same content empty, a lease inserted
in the middle of the block, changed line, removed line at the end, two separate places, line numbers of the blocks.
Without gjs and node the tests are skipped.

  tools/editor/cfm-diff-test.py
"""
import json
import pathlib
import sys
import shutil
import os
import subprocess
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))
import i18n  # noqa: E402

HIER = pathlib.Path(__file__).resolve().parent
JS = HIER / "cfm-diff.js"
GJS = shutil.which("gjs")
NODE = shutil.which("node")


def diff(a, b, k=2):
    src = i18n.expand_lang(JS.read_text(encoding="utf-8"), "de")
    prog = src + "\nconst r = lineDiff(" + json.dumps(a) + ", " + json.dumps(b) + ", " + str(k) + ");\n"
    if GJS:
        prog += "print(JSON.stringify(r));\n"
        # gjs aborts with umlauts in the argument if the locale is C
        out = subprocess.run([GJS, "-c", prog], capture_output=True, encoding="utf-8", check=True,
                             env={**os.environ, "LC_ALL": "C.UTF-8"}).stdout
    else:
        prog += "console.log(JSON.stringify(r));\n"
        out = subprocess.run([NODE, "-e", prog], capture_output=True, text=True, check=True).stdout
    return json.loads(out)


LEASES = "\n".join(["# Kopf", "{", "  \"a\"={\"mac\"=\"1\"};", "  \"b\"={\"mac\"=\"2\"};", "  \"c\"={\"mac\"=\"3\"};",
                    "  \"d\"={\"mac\"=\"4\"};", "  \"e\"={\"mac\"=\"5\"};", "}", ""])


@unittest.skipUnless(GJS or NODE, "weder gjs noch node")
class DiffTest(unittest.TestCase):
    def test_gleich(self):
        self.assertEqual(diff(LEASES, LEASES), "")

    def test_eingefuegt(self):
        b = LEASES.replace("  \"c\"={\"mac\"=\"3\"};\n", "  \"c\"={\"mac\"=\"3\"};\n  \"neu\"={\"mac\"=\"9\"};\n")
        self.assertEqual(diff(LEASES, b), "\n".join([
            "@@ -4,4 +4,5 @@", "   \"b\"={\"mac\"=\"2\"};", "   \"c\"={\"mac\"=\"3\"};", "+  \"neu\"={\"mac\"=\"9\"};",
            "   \"d\"={\"mac\"=\"4\"};", "   \"e\"={\"mac\"=\"5\"};"]))

    def test_geaendert_und_entfernt(self):
        b = LEASES.replace("\"a\"={\"mac\"=\"1\"}", "\"a\"={\"mac\"=\"7\"}").replace("  \"e\"={\"mac\"=\"5\"};\n", "")
        r = diff(LEASES, b, 0)
        self.assertEqual(r, "\n".join(["@@ -3,1 +3,1 @@", "-  \"a\"={\"mac\"=\"1\"};", "+  \"a\"={\"mac\"=\"7\"};",
                                       "@@ -7,1 +7,0 @@", "-  \"e\"={\"mac\"=\"5\"};"]))

    def test_crlf_gleich(self):
        self.assertEqual(diff(LEASES.replace("\n", "\r\n"), LEASES), "")


if __name__ == "__main__":
    unittest.main()
