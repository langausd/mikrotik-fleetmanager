#!/usr/bin/env python3
"""Tests for tools/rsc-strip.py: comments and indentation go, code and line numbers stay (DG1.9)."""
import importlib.util
import os
import pathlib
import shutil
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import i18n  # noqa: E402

_spec = importlib.util.spec_from_file_location("rsc_strip", ROOT / "tools" / "rsc-strip.py")
rs = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(rs)


class Strip(unittest.TestCase):
    def test_comments_and_indentation(self):
        src = "# head\n:global f do={\n  # inside\n  :local a 1\n\n  :return $a\n}\n"
        self.assertEqual(rs.strip(src), "\n:global f do={\n\n:local a 1\n\n:return $a\n}\n")

    def test_line_numbers_stay(self):
        src = (ROOT / "cfm/work/lib/agent.rsc").read_text(encoding="utf-8")
        self.assertEqual(rs.strip(src).count("\n"), src.count("\n"))

    def test_string_over_lines_verbatim(self):
        src = ':local s "a\n  # no comment\n  b"\n  :put $s\n'
        self.assertEqual(rs.strip(src), ':local s "a\n  # no comment\n  b"\n:put $s\n')

    def test_escaped_quote_and_hash_in_string(self):
        src = '  :put "x \\" # y"\n  # c "\n  :put 1\n'
        self.assertEqual(rs.strip(src), ':put "x \\" # y"\n\n:put 1\n')

    def test_continuation_line_verbatim(self):
        src = "  :put (1 + \\\n    2)\n"
        self.assertEqual(rs.strip(src), ":put (1 + \\\n    2)\n")

    def test_idempotent(self):
        src = (ROOT / "cfm/work/lib/lib.rsc").read_text(encoding="utf-8")
        once = rs.strip(src)
        self.assertEqual(rs.strip(once), once)

    def test_framework_code_same_tokens_both_languages(self):
        # what upload-seed.sh uploads: texts inserted, then stripped
        for lang in i18n.langs():
            tab = i18n.load_table(lang)
            for d in rs.DIRS:
                for f in sorted((ROOT / "cfm/work" / d).glob("*.rsc")):
                    src = f.read_text(encoding="utf-8")
                    if "{%" in src:
                        src = i18n.expand(src, tab, "rsc")
                    with self.subTest(lang=lang, f=f.name):
                        new = rs.strip(src)
                        self.assertEqual(rs.tokens(new), rs.tokens(src))
                        self.assertLess(len(new), len(src))


class Dir(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d)
        for rel in ("lib/x.rsc", "roles/r.rsc", "global.rsc", "hosts/h.rsc"):
            p = os.path.join(self.d, rel)
            os.makedirs(os.path.dirname(p), exist_ok=True)
            with open(p, "w") as fh:
                fh.write("# comment\n  :put 1\n")

    def read(self, rel):
        with open(os.path.join(self.d, rel)) as fh:
            return fh.read()

    def test_only_lib_and_roles(self):
        n, a, b, failed = rs.strip_dir(self.d)
        self.assertEqual((n, failed), (2, []))
        self.assertEqual(self.read("lib/x.rsc"), "\n:put 1\n")
        self.assertEqual(self.read("roles/r.rsc"), "\n:put 1\n")
        self.assertEqual(self.read("global.rsc"), "# comment\n  :put 1\n")
        self.assertEqual(self.read("hosts/h.rsc"), "# comment\n  :put 1\n")
        self.assertGreater(a, b)

    def test_different_tokens_leave_file(self):
        orig = rs.strip
        rs.strip = lambda t: t.replace(":put 1", ":put 2")
        try:
            n, _a, _b, failed = rs.strip_dir(self.d)
        finally:
            rs.strip = orig
        self.assertEqual(n, 0)
        self.assertEqual(len(failed), 2)
        self.assertEqual(self.read("lib/x.rsc"), "# comment\n  :put 1\n")

    def test_main_exit_codes(self):
        self.assertEqual(rs.main([]), 2)
        self.assertEqual(rs.main([os.path.join(self.d, "fehlt")]), 2)
        self.assertEqual(rs.main(["--lang", "en", self.d]), 0)


if __name__ == "__main__":
    unittest.main()
