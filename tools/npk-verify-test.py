#!/usr/bin/env python3
"""Tests for tools/npk-verify.py and the checksums in tools/upgrade-mirror.py (TODO 37, DV1.4.1), without network."""
import hashlib
import importlib.util
import io
import os
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout

HERE = os.path.dirname(os.path.abspath(__file__))
os.environ["CFM_LANG"] = "de"  # messages of the tests in German (DG1.7.2)


def load(name, fn):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, fn))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


nv = load("npkverify", "npk-verify.py")
um = load("upgrademirror", "upgrade-mirror.py")

NPK = b"\x1e\xf1\xd0\xba" + b"inhalt" * 100


def write(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(data)
    return path


def sha(data):
    return hashlib.sha256(data).hexdigest()


class Version(unittest.TestCase):
    def test_names(self):
        self.assertEqual(nv.version_of("routeros-7.25.2-arm64.npk"), "7.25.2")
        self.assertEqual(nv.version_of("routeros-7.25.2.npk"), "7.25.2")
        self.assertEqual(nv.version_of("wifi-qcom-7.26rc2-arm64.npk"), "7.26rc2")
        self.assertEqual(nv.version_of("wifi-qcom-ac-7.25-arm.npk"), "7.25")
        self.assertEqual(nv.version_of("all_packages-mmips-7.25.2.zip"), "7.25.2")
        self.assertIsNone(nv.version_of("irgendwas.npk"))


class Verify(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.calls = []

    def fake(self, result):
        def f(ver, fn, timeout=30):
            self.calls.append((ver, fn))
            return result
        return f

    def test_sidecar_ok_and_wrong(self):
        p = write(os.path.join(self.d, "routeros-7.25.2-arm64.npk"), NPK)
        write(p + ".sha256", f"{sha(NPK)}  routeros-7.25.2-arm64.npk\n".encode())
        self.assertEqual(nv.check(p, fetch=self.fake(None))[0], "ok")
        self.assertEqual(self.calls, [])                     # checksum next to the file: no fetch
        write(p + ".sha256", ("0" * 64 + "  x\n").encode())
        self.assertEqual(nv.check(p)[0], "bad")

    def test_web_and_save(self):
        p = write(os.path.join(self.d, "wifi-qcom-7.25.2-arm64.npk"), NPK)
        res, txt = nv.check(p, save=True, fetch=self.fake(sha(NPK)))
        self.assertEqual(res, "ok")
        self.assertIn("download.mikrotik.com", txt)
        self.assertEqual(self.calls, [("7.25.2", "wifi-qcom-7.25.2-arm64.npk")])
        with open(p + ".sha256") as f:
            self.assertTrue(f.read().startswith(sha(NPK)))

    def test_offline_unchecked_and_magic(self):
        p = write(os.path.join(self.d, "routeros-7.25.2.npk"), NPK)
        self.assertEqual(nv.check(p, offline=True, fetch=self.fake("x"))[0], "unchecked")
        self.assertEqual(self.calls, [])
        q = write(os.path.join(self.d, "kaputt-7.25.2-arm64.npk"), b"<html>404</html>")
        self.assertEqual(nv.check(q)[0], "magic")
        z = write(os.path.join(self.d, "all_packages-arm64-7.25.2.zip"), b"PK\x03\x04rest")
        self.assertEqual(nv.check(z, fetch=self.fake(sha(b"PK\x03\x04rest")))[0], "ok")

    def test_main_exit_codes(self):
        write(os.path.join(self.d, "pkg", "routeros-7.25.2-arm64.npk"), NPK)
        out = io.StringIO()
        with redirect_stdout(out), redirect_stderr(io.StringIO()):
            self.assertEqual(nv.main([os.path.join(self.d, "pkg")], fetch=self.fake(None)), 0)
            self.assertEqual(nv.main(["--strict", os.path.join(self.d, "pkg")], fetch=self.fake(None)), 1)
            self.assertEqual(nv.main([os.path.join(self.d, "pkg")], fetch=self.fake("1" * 64)), 1)
        self.assertIn("ungeprüft", out.getvalue())
        self.assertIn("FALSCH", out.getvalue())


class Mirror(unittest.TestCase):
    """upgrade-mirror.py: packages from the cache only with a matching checksum (offline, without network)."""

    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.m = um.Mirror("7.25.2", self.d, offline=True)
        self.rel = "7.25.2/routeros-7.25.2-arm64.npk"
        self.p = write(self.m.local(self.rel), NPK)

    def fetch(self):
        with redirect_stderr(io.StringIO()) as err:
            return self.m.fetch(self.rel), err.getvalue()

    def test_without_checksum_warns(self):
        path, err = self.fetch()
        self.assertEqual(path, self.p)
        self.assertIn("keine Prüfsumme", err)

    def test_matching_checksum(self):
        write(self.p + ".sha256", f"{sha(NPK)}  routeros-7.25.2-arm64.npk\n".encode())
        path, err = self.fetch()
        self.assertEqual(path, self.p)
        self.assertIn("Prüfsumme stimmt", err)

    def test_wrong_checksum_refused(self):
        write(self.p + ".sha256", ("f" * 64 + "  routeros-7.25.2-arm64.npk\n").encode())
        path, err = self.fetch()
        self.assertIsNone(path)
        self.assertIn("falsch", err)

    def test_other_files_unchecked(self):
        p = write(self.m.local("7.25.2/CHANGELOG"), b"What's new")
        self.assertEqual(self.m.fetch("7.25.2/CHANGELOG"), p)


if __name__ == "__main__":
    unittest.main()
