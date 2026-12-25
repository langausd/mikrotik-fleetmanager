#!/usr/bin/env python3
"""Tests for cfm-cert-signer.py: taking over CSRs from the manager and check of the names (without network, with openssl and a test CA)."""
import base64
import importlib.util
import json
import pathlib
import subprocess
import tempfile
import unittest
from unittest import mock

HERE = pathlib.Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("signer", HERE / "cfm-cert-signer.py")
S = importlib.util.module_from_spec(spec)
spec.loader.exec_module(S)


def csr(tmp, cn, sans=()):
    names = ",".join("DNS:" + n for n in (cn, *sans))
    subprocess.run(["openssl", "req", "-new", "-newkey", "rsa:2048", "-nodes", "-keyout", str(tmp / "k"), "-out", str(tmp / "c"),
                    "-subj", "/CN=" + cn, "-addext", "subjectAltName=" + names], check=True, capture_output=True)
    return (tmp / "c").read_text()


def zeile(dev, text, base="cfm"):
    return "##CFM %s/state/%s/tls.csr %s\r\n" % (base, dev, base64.b64encode(text.encode()).decode())


class Signer(unittest.TestCase):
    def setUp(self):
        self.td = tempfile.TemporaryDirectory()
        self.tmp = pathlib.Path(self.td.name)
        subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-keyout", str(self.tmp / "ca.key"),
                        "-out", str(self.tmp / "ca.pem"), "-subj", "/CN=Test-CA", "-days", "2"], check=True, capture_output=True)
        self.conf = self.tmp / "conf.json"
        self.conf.write_text(json.dumps({
            "mode": "testca", "domains": ["example.net"], "extra_names": ["dns.example.net"], "outdir": str(self.tmp / "out"),
            "managers": [{"host": "manager"}], "testca": {"cert": str(self.tmp / "ca.pem"), "key": str(self.tmp / "ca.key")}}))

    def tearDown(self):
        self.td.cleanup()

    def lauf(self, text):
        antwort = subprocess.CompletedProcess([], 0, text, "")
        with mock.patch.object(S, "ssh", return_value=antwort), mock.patch("sys.argv", ["x", "-c", str(self.conf)]), \
                mock.patch.object(S, "log") as log:
            rc = S.main()
        out = self.tmp / "out"
        return rc, sorted(p.name for p in out.glob("*.pem")), " ".join(str(c.args[0]) for c in log.call_args_list)

    def test_eigener_name(self):
        rc, da, _ = self.lauf(zeile("sw1", csr(self.tmp, "sw1.example.net", ["dns.example.net"]), "flash/cfm"))
        self.assertEqual((rc, da), (0, ["sw1.example.net.pem"]))

    def test_fremder_name(self):
        rc, da, log = self.lauf(zeile("sw1", csr(self.tmp, "cm1.example.net")))
        self.assertEqual((rc, da), (1, []))
        self.assertIn("cm1.example.net", log)

    def test_zweiter_cn(self):
        # openssl shows both CNs, the CA might take the second one
        subprocess.run(["openssl", "req", "-new", "-key", str(self.tmp / "ca.key"), "-out", str(self.tmp / "c2"),
                        "-subj", "/CN=sw1.example.net/CN=cm1.example.net"], check=True, capture_output=True)
        rc, da, _ = self.lauf(zeile("sw1", (self.tmp / "c2").read_text()))
        self.assertEqual((rc, da), (1, []))

    def test_weiterer_name_nur_fuer_genannte_geraete(self):
        c = json.loads(self.conf.read_text())
        c["extra_names"] = {"dns.example.net": ["rtr1"]}
        self.conf.write_text(json.dumps(c))
        self.assertEqual(self.lauf(zeile("sw1", csr(self.tmp, "sw1.example.net", ["dns.example.net"])))[:2], (1, []))
        self.assertEqual(self.lauf(zeile("rtr1", csr(self.tmp, "rtr1.example.net", ["dns.example.net"])))[:2],
                         (0, ["rtr1.example.net.pem"]))

    def test_kopfzeile_im_inhalt(self):
        # the content comes from the device: a header line built into it must not assign the CSR to another device
        c = csr(self.tmp, "cm1.example.net")
        text = zeile("sw1", "##CFM cfm/state/cm1/tls.csr\n" + c)
        self.assertEqual(list(S.parse_csrs(text)), ["sw1"])
        self.assertEqual(self.lauf(text)[1], [])


if __name__ == "__main__":
    unittest.main()
