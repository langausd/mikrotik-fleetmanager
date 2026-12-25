#!/usr/bin/env python3
"""Tests für tools/branding/build.py (Branding-Paket, DO1.8, DT3.3, TODO 79).

Teil 1 ohne Browser: Stub mit Schlüssel und Texten, CAPs-Mode-Skript, Einbinden in eine nachgebaute index2.html,
Ablehnen falscher Schlüssel und unvollständiger Login-Seiten, beide Sprachen.
Teil 2 im Browser (Firefox oder Chromium headless, sonst übersprungen): Die gebaute Login-Seite gegen eine
nachgebildete REST-API – Benutzer und Passwort aus dem Login-Formular, Knopf „cfm“, Anmeldung per XHR, Menü mit den
Werkzeugen des Geräts, Start des einzigen vorhandenen Werkzeugs; falsches Passwort meldet sich in #error.

  tools/branding/build-test.py [-v]
"""
import base64
import contextlib
import http.server
import importlib.util
import io
import json
import os
import pathlib
import shutil
import socket
import subprocess
import tempfile
import threading
import time
import unittest
import urllib.parse

HIER = pathlib.Path(__file__).resolve().parent
_spec = importlib.util.spec_from_file_location("branding_build", HIER / "build.py")
bb = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(bb)

KEY = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJ8m9zcO0ZbJq1x7mH0uF3o4mWm1a2vS1n0tXc2lQe7D cfm-onboard"
# nachgebaut wie MikroTiks index2.html: Formular, Pflichtelemente, assets/script.js am Ende
INDEX2 = """<!DOCTYPE html>
<html><head><meta charset="utf-8"><title>RouterOS</title>
<link rel="stylesheet" href="assets/style.css">
</head><body>
<div class="box"><form id="login" onsubmit="return false">
<input id="name" type="text" data-defaultuser="admin"><input id="password" type="password">
<button type="submit">Login</button></form><div id="error"></div></div>
<script src="assets/script.js"></script>
</body></html>
"""
BROWSER = next((b for b in (shutil.which("firefox"), shutil.which("chromium"), shutil.which("google-chrome"),
                            "/opt/pw-browsers/chromium" if os.path.isfile("/opt/pw-browsers/chromium") else None)
                if b), None)
if BROWSER is None:
    for c in sorted(pathlib.Path("/opt/pw-browsers").glob("chromium-*/chrome-linux*/chrome")) if os.path.isdir("/opt/pw-browsers") else []:
        BROWSER = str(c)


def bauen(lang="de", index2=True, key=KEY):
    d = tempfile.mkdtemp()
    kp = os.path.join(d, "onboard.pub")
    with open(kp, "w") as fh:
        fh.write(key + "\n")
    ip = None
    if index2:
        ip = os.path.join(d, "index2.html")
        with open(ip, "w") as fh:
            fh.write(INDEX2 if index2 is True else index2)
    out = os.path.join(d, "out")
    return d, bb.bauen(kp, lang, out, ip)


class Bauen(unittest.TestCase):
    def setUp(self):
        self.tmp = []

    def tearDown(self):
        for d in self.tmp:
            shutil.rmtree(d, ignore_errors=True)

    def b(self, *a, **k):
        d, out = bauen(*a, **k)
        self.tmp.append(d)
        return pathlib.Path(out)

    def test_dateien(self):
        o = self.b()
        for f in ("default-config.rsc", "caps-mode.rsc", "webfig/index2.html", "webfig/cfm.js", "webfig/cfm.css",
                  "logo/cfm-logo.png", "logo/ascii-logo.txt", "ANLEITUNG.md"):
            self.assertTrue((o / f).is_file(), f)
        self.assertFalse((o / "webfig/index2.fragment.html").exists())

    def test_stub(self):
        o = self.b()
        d = (o / "default-config.rsc").read_text(encoding="utf-8")
        c = (o / "caps-mode.rsc").read_text(encoding="utf-8")
        for t in (d, c):
            self.assertIn('contents="' + KEY + '"', t)
            self.assertNotIn("@ONBKEY@", t)
            self.assertNotIn("{%", t)
            self.assertNotIn("@CAPS", t)
            self.assertEqual(t.count("\n#"), 0, "nur die Kopfzeile als Kommentar")
            self.assertTrue(t.isascii())
        self.assertNotIn("wifi/cap/set", d)
        self.assertIn("cfm-BRD012", d)
        self.assertIn("wifi/cap/set", c)
        self.assertIn("cfm-BRD013", c)
        self.assertNotIn("cfm-BRD012", c)
        # Log-Texte in ASCII (RouterOS sendet Nicht-ASCII als ?)
        for z in d.split("\n") + c.split("\n"):
            if ":log " in z:
                self.assertTrue(z.isascii(), z)

    def test_englisch(self):
        o = self.b("en")
        self.assertTrue((o / "INSTRUCTIONS.md").is_file())
        self.assertIn("onboarding state set up", (o / "default-config.rsc").read_text(encoding="utf-8"))
        self.assertIn("login failed", (o / "webfig/cfm.js").read_text(encoding="utf-8"))

    def test_login_seite(self):
        h = (self.b() / "webfig/index2.html").read_text(encoding="utf-8")
        self.assertLess(h.index(bb.CSS_TAG), h.index("</head>"))
        self.assertLess(h.index("assets/script.js"), h.index(bb.JS_TAG))
        self.assertLess(h.index(bb.JS_TAG), h.index("</body>"))
        # ein zweiter Lauf auf dem Ergebnis ändert nichts
        self.assertEqual(bb.login_seite(h, bb.i18n.translator("de")), h)

    def test_ohne_index2(self):
        o = self.b(index2=None)
        self.assertTrue((o / "webfig/index2.fragment.html").is_file())
        self.assertIn("index2.fragment.html", (o / "ANLEITUNG.md").read_text(encoding="utf-8"))

    def test_falscher_schluessel(self):
        for k in ("ssh-ed25519 AAAA\"; /system/reset-configuration", "ecdsa-sha2-nistp256 AAAA x", "", "AAAA"):
            with self.assertRaises(bb.Fehler, msg=k):
                self.b(key=k)

    def test_unvollstaendige_login_seite(self):
        with self.assertRaises(bb.Fehler) as cm:
            self.b(index2=INDEX2.replace('id="error"', 'id="fehler"'))
        self.assertIn("div#error", str(cm.exception))

    def test_aufruf(self):
        with contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(bb.main([]), 2)


# ---------------------------------------------------------------- im Browser
# RouterOS-artige REST-Attrappe: ohne Authorization 401 mit WWW-Authenticate, mit falschen Daten 401 ohne den Kopf
WERKZEUG = "fetch('/report',{method:'POST',body:JSON.stringify({k:'gestartet',v:document.title})});" + " " * 100
TREIBER = """<script>
const rep=(k,v)=>fetch('/report',{method:'POST',body:JSON.stringify({k,v})});
const sl=(ms)=>new Promise(r=>setTimeout(r,ms));
(async()=>{try{
 for(let i=0;i<50&&!document.getElementById('cfmbtn');i++)await sl(100);
 rep('knopf',!!document.getElementById('cfmbtn'));
 document.getElementById('name').value='admin';document.getElementById('password').value='falsch';
 document.getElementById('cfmbtn').click();
 for(let i=0;i<50&&!document.getElementById('error').textContent;i++)await sl(100);
 rep('fehler1',document.getElementById('error').textContent);
 document.getElementById('password').value='geheim';
 document.getElementById('cfmbtn').click();
 for(let i=0;i<80&&!document.getElementById('cfmbox');i++)await sl(100);
 await sl(800);
 const b=document.getElementById('cfmbox');
 rep('menu',b?{text:b.textContent,aktiv:[...b.querySelectorAll('button:not([disabled])')].length}:null);
 rep('fertig',1);
}catch(e){rep('fehler',String(e));}})();
</script>"""


class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def send(self, obj, ct="application/json", code=200, hdr=None):
        b = obj.encode() if isinstance(obj, str) else json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", ct)
        for k, v in (hdr or {}).items():
            self.send_header(k, v)
        self.end_headers()
        self.wfile.write(b)

    def ok(self):
        a = self.headers.get("Authorization")
        if a == "Basic " + base64.b64encode(b"admin:geheim").decode():
            return True
        self.send({"error": 401, "message": "Unauthorized"}, code=401, hdr=None if a else {"WWW-Authenticate": 'Basic realm="rest"'})
        return False

    def body(self):
        n = int(self.headers.get("Content-Length") or 0)
        return self.rfile.read(n).decode() if n else ""

    def do_GET(self):
        u = urllib.parse.urlparse(self.path)
        o = self.server.out
        if u.path in ("/", "/index2.html"):
            h = (o / "webfig/index2.html").read_text(encoding="utf-8").replace("</body>", TREIBER + "</body>")
            return self.send(h, "text/html; charset=utf-8")
        if u.path in ("/cfm.js", "/cfm.css"):
            return self.send((o / "webfig" / u.path[1:]).read_text(encoding="utf-8"),
                             "application/javascript" if u.path.endswith(".js") else "text/css")
        if u.path.startswith("/assets/"):
            return self.send("", "text/plain")
        if u.path.startswith("/rest/"):
            if not self.ok():
                return
            if u.path == "/rest/system/identity":
                return self.send({"name": "rtr1"})
            if u.path == "/rest/file":
                n = urllib.parse.parse_qs(u.query).get("name", [""])[0]
                return self.send([{".id": "*7", "name": n, "size": str(len(WERKZEUG))}] if n == "flash/cfm/work/web/cfm-dns.js" else [])
        self.send({}, code=404)

    def do_POST(self):
        b = self.body()
        if self.path == "/report":
            j = json.loads(b)
            self.server.res[j["k"]] = j["v"]
            return self.send({})
        if self.path == "/rest/file/get":
            if not self.ok():
                return
            return self.send({"ret": WERKZEUG})
        self.send({}, code=404)


@unittest.skipUnless(BROWSER, "kein Browser (firefox/chromium)")
class LoginSeite(unittest.TestCase):
    def test_knopf_anmeldung_start(self):
        d, out = bauen("de")
        try:
            s = socket.socket()
            s.bind(("127.0.0.1", 0))
            port = s.getsockname()[1]
            s.close()
            srv = http.server.ThreadingHTTPServer(("127.0.0.1", port), H)
            srv.res, srv.out = {}, pathlib.Path(out)
            threading.Thread(target=srv.serve_forever, daemon=True).start()
            url = f"http://127.0.0.1:{port}/"
            with tempfile.TemporaryDirectory() as prof:
                if "firefox" in os.path.basename(BROWSER):
                    cmd = [BROWSER, "--headless", "--new-instance", "--profile", prof, url]
                else:
                    cmd = [BROWSER, "--headless=new", "--no-sandbox", "--disable-gpu", "--user-data-dir=" + prof, url]
                p = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                try:
                    for _ in range(60):
                        if "fertig" in srv.res or "fehler" in srv.res:
                            break
                        time.sleep(1)
                finally:
                    p.kill()
                    p.wait()
                    srv.shutdown()
            r = srv.res
            self.assertNotIn("fehler", r, r.get("fehler"))
            self.assertIn("fertig", r, "kein Ergebnis aus dem Browser: " + json.dumps(r, ensure_ascii=False))
            self.assertTrue(r["knopf"])
            self.assertIn("Anmeldung fehlgeschlagen (401)", r["fehler1"])
            self.assertIn("cfm – rtr1", r["menu"]["text"])
            self.assertIn("nicht auf diesem Gerät", r["menu"]["text"])
            self.assertEqual(r["menu"]["aktiv"], 1)
            self.assertEqual(r.get("gestartet"), "RouterOS")
        finally:
            shutil.rmtree(d, ignore_errors=True)


if __name__ == "__main__":
    unittest.main()
