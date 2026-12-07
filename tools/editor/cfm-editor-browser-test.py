#!/usr/bin/env python3
"""Browser-Test des cfm-Editors (TODO 102, DT3.1.3): Hinweis, wenn eine offene Datei auf dem Manager geändert wird;
abgelaufene Anmeldung (TODO 116): neu anmelden über der Ansicht, nichts Leeres anzeigen oder speichern.

Startet eine nachgebildete REST-API (wie WebFig des Managers), lädt die gebaute Fassung cfm/work/web/cfm-editor.js
in Firefox headless, öffnet leases.rsc, ändert sie lokal, lässt die Attrappe eine Lease "von außen" eintragen (wie
cfm-lease) und prüft: Hinweis nach höchstens 30 s, „Unterschiede“ zeigt die neue Lease und die eigene Änderung,
„Neu laden“ übernimmt den Stand des Managers und zeigt die verworfene eigene Änderung. Ohne firefox übersprungen.

  tools/editor/cfm-editor-browser-test.py
"""
import base64
import http.server
import json
import pathlib
import sys
import shutil
import socket
import subprocess
import tempfile
import threading
import time
import unittest
import urllib.parse

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))
import i18n  # noqa: E402

HIER = pathlib.Path(__file__).resolve().parent
JSDATEI = HIER.parent.parent / "cfm" / "work" / "web" / "cfm-editor.js"
FF = shutil.which("firefox")

L0 = '# leases\n:global cfmLeases {\n  "20"={\n    "nas"={"mac"="02:00:00:00:00:01";"ip"=10};\n    "pve"={"mac"="02:00:00:00:00:02";"ip"=11}\n  }\n}\n'
L1 = L0.replace('"ip"=11}\n', '"ip"=11};\n    "ct105"={"mac"="02:00:00:00:00:05";"ip"=12}\n')
F = {"*1": ["cfm/work/lib/mgr-core.rsc", "x", "dec/01/2026 10:00:00"], "*2": ["cfm/work/leases.rsc", L0, "dec/01/2026 10:00:00"]}
PAGE = """<!doctype html><meta charset=utf-8><body><script>sessionStorage.setItem('cfmRestOk','1');
window.confirm=()=>true;
const rep=(k,v)=>fetch('/report',{method:'POST',body:JSON.stringify({k,v})});
</script><script src="/e.js"></script><script>
const q=(s)=>document.querySelector('#cfmed '+s);
const sl=(ms)=>new Promise(r=>setTimeout(r,ms));
(async()=>{
 for(let i=0;i<50&&!q('nav div');i++)await sl(200);
 [...document.querySelectorAll('#cfmed nav div')].find(d=>d.textContent==='leases.rsc').click();
 await sl(1000);
 rep('geladen',q('textarea').value.length);
 q('textarea').value=q('textarea').value.replace('# leases','# leases (lokal)');q('textarea').dispatchEvent(new Event('input'));
 await fetch('/aendern',{method:'POST'});
 for(let i=0;i<100&&getComputedStyle(q('#cfmed-warn')).display==='none';i++)await sl(300);
 rep('banner',q('#cfmed-warn').textContent);
 [...q('#cfmed-warn').querySelectorAll('button')].find(b=>b.textContent==='Unterschiede').click();
 await sl(800);
 rep('diff',q('pre').textContent);
 [...q('#cfmed-warn').querySelectorAll('button')].find(b=>b.textContent==='Neu laden').click();
 await sl(1500);
 rep('neu',{ta:q('textarea').value.includes('ct105'),lokal:q('textarea').value.includes('(lokal)'),pre:q('pre').textContent,banner:getComputedStyle(q('#cfmed-warn')).display});
 rep('fertig',1);
})().catch(e=>rep('fehler',String(e)));
</script>"""
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def send(self, obj, ct="application/json"):
        b = obj.encode() if isinstance(obj, str) else json.dumps(obj).encode()
        self.send_response(200); self.send_header("Content-Type", ct); self.end_headers(); self.wfile.write(b)
    def body(self):
        n = int(self.headers.get("Content-Length") or 0); return self.rfile.read(n).decode() if n else ""
    def lst(self, i): return {".id": i, "name": F[i][0], "size": str(len(F[i][1])), "type": ".rsc file", "last-modified": F[i][2]}
    def do_GET(self):
        u = urllib.parse.urlparse(self.path); qs = urllib.parse.parse_qs(u.query)
        if u.path == "/": return self.send(PAGE, "text/html; charset=utf-8")
        if u.path == "/e.js": return self.send(i18n.expand_lang(JSDATEI.read_text(encoding="utf-8"), "de"), "application/javascript; charset=utf-8")
        if u.path == "/rest/system/identity": return self.send({"name": "mock"})
        if u.path == "/rest/system/script/job": return self.send([])
        if u.path == "/rest/file":
            if "name" in qs: return self.send([self.lst(i) for i in F if F[i][0] == qs["name"][0]])
            return self.send([self.lst(i) for i in F])
        self.send({})
    def do_POST(self):
        b = self.body()
        if self.path == "/report":
            j = json.loads(b); self.server.res[j["k"]] = j["v"]; return self.send({})
        if self.path == "/aendern":
            def later(): time.sleep(2); F["*2"][1] = L1; F["*2"][2] = "dec/01/2026 10:05:00"
            threading.Thread(target=later).start(); return self.send({})
        if self.path == "/rest/file/get": return self.send({"ret": F[json.loads(b)[".id"]][1]})
        if self.path == "/rest/execute": return self.send({"ret": "H=apA,"})
        self.send({})


@unittest.skipUnless(FF, "kein firefox")
class EditorBrowserTest(unittest.TestCase):
    def test_hinweis_bei_aenderung_von_aussen(self):
        s = socket.socket(); s.bind(("127.0.0.1", 0)); port = s.getsockname()[1]; s.close()
        srv = http.server.ThreadingHTTPServer(("127.0.0.1", port), H)
        srv.res = {}
        threading.Thread(target=srv.serve_forever, daemon=True).start()
        with tempfile.TemporaryDirectory() as prof:
            ff = subprocess.Popen([FF, "--headless", "--new-instance", "--profile", prof, f"http://127.0.0.1:{port}/"],
                                  stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            try:
                for _ in range(90):
                    if "fertig" in srv.res or "fehler" in srv.res:
                        break
                    time.sleep(1)
            finally:
                ff.kill(); ff.wait(); srv.shutdown()
        r = srv.res
        self.assertNotIn("fehler", r, r.get("fehler"))
        self.assertIn("fertig", r, "kein Ergebnis aus dem Browser: " + json.dumps(r, ensure_ascii=False))
        self.assertIn("leases.rsc auf dem Manager geändert", r["banner"])
        self.assertIn("wohl cfm-lease", r["banner"])
        self.assertIn("nicht gespeichert", r["banner"])
        self.assertIn('+    "ct105"={"mac"="02:00:00:00:00:05";"ip"=12}', r["diff"])
        self.assertIn("+# leases (lokal)", r["diff"])
        self.assertTrue(r["neu"]["ta"])
        self.assertFalse(r["neu"]["lokal"])
        self.assertIn("Deine verworfene Änderung", r["neu"]["pre"])
        self.assertEqual(r["neu"]["banner"], "none")


# Abgelaufene Anmeldung (TODO 116). Die Attrappe antwortet wie RouterOS 7.25.2 im Labor: ohne Authorization 401 mit
# WWW-Authenticate (der Browser schickt dann die gemerkten Daten), mit falschen/alten Daten 401 OHNE den Kopf (der
# Browser fragt nicht selbst), leere Datei per /file/get als []. "Ablaufen" = das Passwort ändert sich.
D0 = '# dns\n:global cfmDns {"domain"="example"}\n'
PAGE2 = """<!doctype html><meta charset=utf-8><body><script>
window.confirm=()=>true;
const rep=(k,v)=>fetch('/report',{method:'POST',body:JSON.stringify({k,v})});
const q=(s)=>document.querySelector('#cfmed '+s);
const sl=(ms)=>new Promise(r=>setTimeout(r,ms));
const ctl=(m)=>fetch('/ctl',{method:'POST',body:m});
const warte=async(f)=>{for(let i=0;i<50&&!f();i++)await sl(200);return f();};
const klick=(t)=>[...document.querySelectorAll('#cfmed nav div')].find(d=>d.textContent===t).click();
const anmelden=async(pw)=>{q('.relogin input[name=password]').value=pw;q('.relogin form').requestSubmit();await sl(800);};
const x=new XMLHttpRequest();x.open('GET','/rest/system/identity',true,'admin','alt');
x.onload=()=>{sessionStorage.setItem('cfmRestOk','1');sessionStorage.setItem('cfmRestUser','admin');
 const e=document.createElement('script');e.src='/e.js';e.onload=lauf;document.body.append(e);};
x.send();
async function lauf(){try{
 await warte(()=>q('nav div'));
 klick('leases.rsc'); await sl(800);
 q('textarea').value=q('textarea').value.replace('# leases','# leases (lokal)');q('textarea').dispatchEvent(new Event('input'));
 await ctl('pw=neu');
 q('textarea').dispatchEvent(new KeyboardEvent('keydown',{key:'s',ctrlKey:true,bubbles:true}));
 rep('overlay',await warte(()=>q('.relogin')) ? q('.relogin').textContent : '');
 rep('ta1',q('textarea').value.includes('(lokal)'));
 await anmelden('falsch'); rep('falsch',{da:!!q('.relogin'),msg:q('.relogin .fehler').textContent});
 await anmelden('neu'); await sl(1500);
 rep('gespeichert',{weg:!q('.relogin'),pre:q('pre').textContent});
 await ctl('pw=neu2');
 klick('dns.rsc');
 await warte(()=>q('.relogin'));
 [...q('.relogin').querySelectorAll('button')].find(b=>b.textContent==='Abbrechen').click(); await sl(800);
 rep('abbruch',{warn:q('#cfmed-warn').textContent,rot:q('#cfmed-warn').classList.contains('rot'),sicht:getComputedStyle(q('#cfmed-warn')).display,
   name:q('#cfmed-name').textContent,ta:q('textarea').value.includes('(lokal)')});
 await ctl('pw=neu'); await ctl('mode=leer');
 klick('dns.rsc'); await sl(1200);
 rep('leer',{warn:q('#cfmed-warn').textContent,name:q('#cfmed-name').textContent,ta:q('textarea').value.includes('(lokal)')});
 await ctl('mode=html');
 klick('dns.rsc'); await sl(1200);
 rep('html',{warn:q('#cfmed-warn').textContent,name:q('#cfmed-name').textContent});
 await ctl('mode=');
 klick('dns.rsc'); await sl(1200);
 rep('ok',{ta:q('textarea').value,name:q('#cfmed-name').textContent,sicht:getComputedStyle(q('#cfmed-warn')).display});
 rep('fertig',1);
}catch(e){rep('fehler',String(e)+' '+e.stack);}}
</script>"""


class H2(H):
    def ok(self):
        a = self.headers.get("Authorization")
        if a == "Basic " + base64.b64encode(("admin:" + self.server.pw).encode()).decode():
            return True
        self.send_response(401); self.send_header("Content-Type", "application/json")
        if not a: self.send_header("WWW-Authenticate", "Basic")
        self.end_headers(); self.wfile.write(b'{"error":401,"message":"Unauthorized"}')
        return False
    def do_GET(self):
        if self.path == "/": return self.send(PAGE2, "text/html; charset=utf-8")
        if self.path.startswith("/rest/") and not self.ok(): return
        super().do_GET()
    def do_POST(self):
        if self.path == "/ctl":
            k, v = self.body().split("="); setattr(self.server, k, v); return self.send({})
        if self.path.startswith("/rest/"):
            if not self.ok(): return
            if self.path == "/rest/file/get" and self.server.mode == "leer": self.body(); return self.send([])
            if self.path == "/rest/file/get" and self.server.mode == "html": self.body(); return self.send("<html>login</html>", "text/html")
        super().do_POST()
    def do_PATCH(self):
        if not self.ok(): return
        i = self.path.rsplit("/", 1)[1]; F[i][1] = json.loads(self.body())["contents"]; F[i][2] = "dec/01/2026 10:09:00"
        self.send({})


@unittest.skipUnless(FF, "kein firefox")
class AnmeldungTest(unittest.TestCase):
    def test_abgelaufene_anmeldung(self):
        F["*2"] = ["cfm/work/leases.rsc", L0, "dec/01/2026 10:00:00"]
        F["*3"] = ["cfm/work/dns.rsc", D0, "dec/01/2026 10:00:00"]
        s = socket.socket(); s.bind(("127.0.0.1", 0)); port = s.getsockname()[1]; s.close()
        srv = http.server.ThreadingHTTPServer(("127.0.0.1", port), H2)
        srv.res = {}; srv.pw = "alt"; srv.mode = ""
        threading.Thread(target=srv.serve_forever, daemon=True).start()
        with tempfile.TemporaryDirectory() as prof:
            ff = subprocess.Popen([FF, "--headless", "--new-instance", "--profile", prof, f"http://127.0.0.1:{port}/"],
                                  stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            try:
                for _ in range(90):
                    if "fertig" in srv.res or "fehler" in srv.res:
                        break
                    time.sleep(1)
            finally:
                ff.kill(); ff.wait(); srv.shutdown()
            del F["*3"]
        r = srv.res
        self.assertNotIn("fehler", r, r.get("fehler"))
        self.assertIn("fertig", r, "kein Ergebnis aus dem Browser: " + json.dumps(r, ensure_ascii=False))
        # Speichern mit abgelaufener Anmeldung: Anmeldung über der Ansicht, Änderung bleibt, nach der Anmeldung gespeichert
        self.assertIn("Anmeldung abgelaufen", r["overlay"])
        self.assertTrue(r["ta1"])
        self.assertTrue(r["falsch"]["da"]); self.assertIn("fehlgeschlagen", r["falsch"]["msg"])
        self.assertTrue(r["gespeichert"]["weg"], r["gespeichert"])
        self.assertIn("(lokal)", F["*2"][1])
        # Abbrechen: roter Hinweis oben, die offene Datei bleibt
        self.assertIn("Nicht angemeldet", r["abbruch"]["warn"]); self.assertTrue(r["abbruch"]["rot"])
        self.assertEqual(r["abbruch"]["sicht"], "flex")
        self.assertEqual(r["abbruch"]["name"], "cfm/work/leases.rsc"); self.assertTrue(r["abbruch"]["ta"])
        # leer gelesen trotz Inhalt, HTML statt JSON: nicht übernehmen
        self.assertIn("Leer gelesen", r["leer"]["warn"]); self.assertEqual(r["leer"]["name"], "cfm/work/leases.rsc")
        self.assertTrue(r["leer"]["ta"])
        self.assertIn("Unerwartete Antwort", r["html"]["warn"]); self.assertEqual(r["html"]["name"], "cfm/work/leases.rsc")
        # wieder normal: Datei geladen, Hinweis weg
        self.assertEqual(r["ok"]["ta"], D0); self.assertEqual(r["ok"]["name"], "cfm/work/dns.rsc")
        self.assertEqual(r["ok"]["sicht"], "none")


if __name__ == "__main__":
    unittest.main()
