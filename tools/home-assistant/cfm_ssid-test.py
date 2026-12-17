#!/usr/bin/env python3
"""Tests for the TLS paths of the API client in cfm_ssid.py (api-ssl, DU2.1.1): verify against a CA file, fingerprint,
verify off, failure without a matching CA. Starts a small TLS server with a self-signed certificate (openssl CLI)
that answers /login like RouterOS."""
import hashlib
import os
import shutil
import socket
import ssl
import subprocess
import sys
import tempfile
import threading
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cfm_ssid as cs  # noqa: E402


def _word(s):
    b = s.encode()
    return cs.Api._enc_len(len(b)) + b


class FakeRouter(threading.Thread):
    """TLS server: reads one sentence (/login), answers !done, repeated until the client closes."""

    def __init__(self, cert, key):
        super().__init__(daemon=True)
        self.ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        self.ctx.load_cert_chain(cert, key)
        self.srv = socket.create_server(("127.0.0.1", 0))
        self.port = self.srv.getsockname()[1]

    def run(self):
        while True:
            try:
                c, _ = self.srv.accept()
            except OSError:
                return
            try:
                with self.ctx.wrap_socket(c, server_side=True) as s:
                    while True:
                        n = s.recv(1)
                        if not n:
                            break
                        if n == b"\x00":
                            s.sendall(_word("!done") + b"\x00")
                            continue
                        s.recv(n[0])
            except (ssl.SSLError, OSError):
                pass

    def stop(self):
        self.srv.close()


@unittest.skipUnless(shutil.which("openssl"), "openssl missing")
class TlsTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.mkdtemp()
        cls.cert = os.path.join(cls.tmp, "c.pem")
        cls.key = os.path.join(cls.tmp, "k.pem")
        subprocess.run(["openssl", "req", "-x509", "-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:prime256v1",
                        "-nodes", "-keyout", cls.key, "-out", cls.cert, "-days", "2", "-subj", "/CN=localhost",
                        "-addext", "subjectAltName=DNS:localhost"], check=True, capture_output=True)
        with open(cls.cert) as f:
            der = ssl.PEM_cert_to_DER_cert(f.read())
        cls.fp = hashlib.sha256(der).hexdigest()
        cls.srv = FakeRouter(cls.cert, cls.key)
        cls.srv.start()

    @classmethod
    def tearDownClass(cls):
        cls.srv.stop()
        shutil.rmtree(cls.tmp)

    def cfg(self, **kw):
        c = {"user": "homeassistant", "password": "x", "ssl": True, "port": self.srv.port}
        c.update(kw)
        return c

    def test_default_port(self):
        self.assertEqual(cs.default_port({}), 8728)
        self.assertEqual(cs.default_port({"ssl": True}), 8729)
        self.assertEqual(cs.default_port({"ssl": True, "port": 9000}), 9000)
        self.assertIsNone(cs.tls_options({}, "h"))

    def test_ca_and_name(self):
        cs.connect(self.cfg(ca=self.cert), "localhost", 5)

    def test_name_mismatch(self):
        with self.assertRaises(cs.ApiError):
            cs.connect(self.cfg(ca=self.cert), "127.0.0.1", 5)

    def test_system_cas_fail(self):
        with self.assertRaises(cs.ApiError):
            cs.connect(self.cfg(), "localhost", 5)

    def test_fingerprint(self):
        fp = ":".join(self.fp[i:i + 2] for i in range(0, len(self.fp), 2)).upper()
        cs.connect(self.cfg(fingerprint=fp), "127.0.0.1", 5)
        cs.connect(self.cfg(fingerprint={"127.0.0.1": self.fp}), "127.0.0.1", 5)
        with self.assertRaises(cs.ApiError):
            cs.connect(self.cfg(fingerprint="00" * 32), "127.0.0.1", 5)

    def test_verify_off(self):
        cs.connect(self.cfg(verify=False), "127.0.0.1", 5)


if __name__ == "__main__":
    unittest.main()
