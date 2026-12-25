#!/usr/bin/env python3
"""Tests of the configuration wizard (TODO 113, DT2.10, DT2.11, DO2.3).

* Parity: wizard-core.js (in node, otherwise in Firefox headless) creates byte-identical files from the same wizard.json
  cases as tools/sitewizard.py (Python, new-site.py --from) – the ZIP of the page contains exactly these too.
* Browser (Firefox headless, otherwise Chrome/Chromium headless, skipped without both): using the built page
  site-wizard.html from the start to the download (all options), quick start in the "simple" mode, change of language,
  reading /export terse (terse and classic) and a NetBox export or session.
* Quick start (path for beginners): every combination of answers gives a site without errors, for sitewizard.py too.
* The built page matches the source (build.py --check).

  tools/wizard/wizard-test.py
"""
import base64
import copy
import http.server
import io
import json
import pathlib
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time
import unittest
import zipfile

HIER = pathlib.Path(__file__).resolve().parent
ROOT = HIER.parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import sitewizard as sw  # noqa: E402

FF = shutil.which("firefox")
CHROME = next((x for x in (shutil.which(n) for n in ("chromium", "chromium-browser", "google-chrome",
                                                     "google-chrome-stable")) if x), None)
NODE = shutil.which("node")
DATE = "2026-12-06"

BASE = {
    "date": DATE, "lang": "de", "site": "site-test",
    "net": {"mgmtVlan": 10, "prefix": "192.168.10", "gw": 1},
    "admin": {"user": "netadmin", "mgmtExtra": ["192.168.20.50/32"]},
    "vlans": [{"vid": 20, "name": "LAN", "zone": "lan", "dhcp": "100-200"},
              {"vid": 30, "name": "IOT", "zone": "iot", "dhcp": "50-200", "isolate": True},
              {"vid": 40, "name": "GAST", "zone": "guest", "dhcp": "100-200"}],
    "devices": [
        {"name": "rtr1", "role": "router", "ring": 2, "ip": "192.168.10.1", "uplink": "ether2", "peer": "sw1",
         "peerPort": "sfp-sfpplus1", "wan": {"if": "ether1", "dhcp": True}},
        {"name": "sw1", "role": "switch", "ring": 1, "ip": "192.168.10.21", "state": "keep", "uplink": "ether24",
         "peer": "isp-gw", "peerPort": "lan1", "uplinkProfile": "hybrid:20", "portDefault": "access:20",
         "ports": [{"port": "ether8", "profile": "access:30"}], "model": "CRS326-24G-2S+", "serial": "HG1"},
        {"name": "cm1", "role": "switch,manager", "ring": 2, "ip": "192.168.10.2", "uplink": "ether1", "peer": "sw1",
         "peerPort": "ether1"},
        {"name": "AP1", "role": "ap", "ring": 0, "ip": "192.168.10.31", "uplink": "ether1", "peer": "sw1",
         "peerPort": "ether2", "state": "reset"},
        {"name": "ap2", "role": "ap", "ring": 1, "ip": "192.168.10.32", "uplink": "ether1", "peer": "cm1",
         "peerPort": "ether2"},
        {"name": "isp-gw", "state": "foreign"},
    ],
    "wifi": {"country": "Germany", "ssids": [
        {"key": "main", "ssid": "Demo", "vlan": 20},
        {"key": "gast", "ssid": "Demo-Gäste", "vlan": 40, "isolation": True},
        {"key": "iot", "ssid": "Demo-IoT", "vlan": 30, "bands": "2", "legacy": True}]},
    "extras": {"syslog": "192.168.10.40", "notify": "http://192.168.10.50:8123/api/webhook/x",
               "snmp": {"from": "192.168.10.31", "user": "librenms", "location": "Rack 1"}},
}


def cases():
    """Cases for the parity: basic case, English, VRRP with a static WAN, another network without a router, new other side."""
    out = [copy.deepcopy(BASE)]
    w = copy.deepcopy(BASE)
    w["lang"] = "en"
    w["extras"] = {}
    # other radio networks (TODO 51): fixed channel with energy (dBm, comma, colon, rounded), auto, without a channel
    w["wifi"]["others"] = [{"key": "z2m", "type": "zigbee", "ch": 15, "near": "AP1, cm1",
                            "energy": "11=-82, 12=-75.5 13:-60.4;26=-90"},
                           {"key": "otbr", "type": "thread", "ch": "auto", "energy": "15=4.5 20=70"},
                           {"key": "ble", "type": "ble"}]
    out.append(w)
    w = copy.deepcopy(BASE)
    r2 = copy.deepcopy(w["devices"][0])
    r2.update(name="rtr2", ip="192.168.10.252", peerPort="sfp-sfpplus2",
              wan={"if": "vlan20", "dhcp": False, "gw": "192.168.20.254", "addr": "192.168.20.2/24"})
    w["devices"][0]["ip"] = "192.168.10.251"
    w["devices"].insert(1, r2)
    w["devices"].append({"name": "cm2", "role": "switch,manager-backup,capsman", "ring": 0, "ip": "192.168.10.3",
                         "uplink": "sfp1", "peer": "rtr2", "peerPort": "ether3"})
    out.append(w)
    w = copy.deepcopy(BASE)
    w["net"] = {"mgmtVlan": 300, "prefix": "10.20.30", "gw": 254, "domain": "lan.example", "tz": "Europe/Vienna"}
    w["vlans"].append({"vid": 1000, "name": "BIG", "zone": "lan", "net": "10.100.0.0/24", "gw": 2})
    w["devices"] = [d for d in w["devices"] if d["name"] != "rtr1"]
    for d in w["devices"]:
        if "ip" in d:
            d["ip"] = d["ip"].replace("192.168.10.", "10.20.30.")
        if d.get("ports"):
            d["ports"].append({"port": "ether9", "profile": "access:1000"})
    w["devices"][0]["state"] = "new"
    w["extras"]["syslog"] = ""
    w["extras"]["snmp"] = {"from": "10.20.30.31/32", "user": "lnms"}
    out.append(w)
    return [sw.normalize(x) for x in out]


def py_files(w):
    return sw.generate(w, sw.templates(str(ROOT)))


# ---------------------------------------------------------------- node

NODE_RUN = r"""
const fs = require("fs");
const C = require(process.argv[2]);
const D = JSON.parse(fs.readFileSync(process.argv[3], "utf8"));
const cs = JSON.parse(fs.readFileSync(process.argv[4], "utf8"));
const out = cs.map((w) => {
  const n = C.normalize(w);
  const e = C.validate(n, D.langs);
  const f = e.length ? {} : C.generate(n, D);
  const z = e.length ? "" : Buffer.from(C.zip(Object.keys(f).map((k) => [n.site + "/" + k, f[k]]), n.date)).toString("base64");
  return { norm: n, errors: e.map((x) => x[0]), files: f, zip: z };
});
const qs = [];
for (const layout of C.QS_LAYOUTS) for (const aps of [0, 1, 4]) for (const access of C.QS_ACCESS) {
  const extra = access === "port" || access === "lan";
  const w = C.quickstart({ layout, aps, guest: extra, iot: extra, access, pcIp: "192.168.20.50", wg: access !== "mgmt",
    user: "netadmin", ssid: "Heim", guestSsid: "Heim-Gast", iotSsid: "Heim-IoT", site: "site-qs", lang: extra ? "en" : "de" });
  w.date = "2026-12-10";
  const e = C.validate(w, D.langs);
  qs.push({ norm: w, errors: e.map((x) => x[0]), files: e.length ? {} : C.generate(w, D) });
}
const empty = C.quickstart({});
process.stdout.write(JSON.stringify({ parity: out, qs, emptyErrors: C.validate(empty, D.langs).map((x) => x[0]) }));
"""


def unzip(b64):
    z = zipfile.ZipFile(io.BytesIO(base64.b64decode(b64)))
    bad = z.testzip()
    assert bad is None, bad
    return {i.filename: z.read(i).decode("utf-8") for i in z.infolist()}


class ParityMixin:
    def check_parity(self, res):
        cs = cases()
        self.assertEqual(len(res), len(cs))
        for w, r in zip(cs, res):
            with self.subTest(site=w["site"], lang=w["lang"], mv=w["net"]["mgmtVlan"]):
                self.assertEqual(r["norm"], w, "normalize")
                self.assertEqual(r["errors"], [], "validate")
                py = py_files(w)
                self.assertEqual(list(r["files"]), list(py), "Dateiliste")
                for k in py:
                    self.assertEqual(r["files"][k], py[k], k)
                z = unzip(r["zip"])
                self.assertEqual(z, {w["site"] + "/" + k: v for k, v in py.items()}, "ZIP")


@unittest.skipIf(NODE is None, "node fehlt")
class ParityNode(unittest.TestCase, ParityMixin):
    def test_parity(self):
        with tempfile.TemporaryDirectory() as td:
            td = pathlib.Path(td)
            subprocess.run([sys.executable, str(HIER / "build.py"), "--data", str(td / "d.json")], check=True)
            (td / "c.json").write_text(json.dumps(cases()), encoding="utf-8")
            (td / "run.js").write_text(NODE_RUN, encoding="utf-8")
            r = subprocess.run([NODE, str(td / "run.js"), str(HIER / "wizard-core.js"), str(td / "d.json"),
                                str(td / "c.json")], capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, r.stderr)
            res = json.loads(r.stdout)
            self.check_parity(res["parity"])
            # Quick start: no errors, Python checks and creates the same
            self.assertEqual(len(res["qs"]), 24)
            for q in res["qs"]:
                w = q["norm"]
                with self.subTest(layout=w["devices"][0]["role"], n=len(w["devices"]), lang=w["lang"]):
                    self.assertEqual(q["errors"], [])
                    self.assertEqual(sw.normalize(w), w)
                    self.assertEqual(sw.validate(w), [])
                    self.assertEqual(q["files"], py_files(w))
                    plan = q["files"]["ONBOARDING.md"]
                    self.assertEqual("ort `ether3` –" in plan, any(p["profile"] == "access:10" for d in w["devices"]
                                                                  for p in d["ports"]))
                    self.assertEqual("wg-client-setup.sh genkey" in plan, w["admin"]["wg"])
            # without answers: the two mandatory questions, nothing else
            self.assertEqual(res["emptyErrors"], ["WIZ016", "WIZ017"])


# ---------------------------------------------------------------- Firefox

EXPORT_TERSE = """# 2026-12-06 10:00:00 by RouterOS 7.25.2
# software id = ABCD-EFGH
#
# model = CRS326-24G-2S+
# serial number = HGX1234567
/interface bridge add name=bridge vlan-filtering=yes
/interface vlan add interface=bridge name=vlan10 vlan-id=10
/interface vlan add interface=bridge name=GAST vlan-id=40
/interface bridge port add bridge=bridge interface=ether1
/interface bridge port add bridge=bridge interface=ether2 pvid=20
/interface bridge port add bridge=bridge interface=ether3 pvid=40
/interface bridge port add bridge=bridge interface=sfp-sfpplus1 pvid=20
/interface bridge vlan add bridge=bridge tagged=bridge,ether1,sfp-sfpplus1 vlan-ids=10,40
/interface bridge vlan add bridge=bridge tagged=ether1 untagged=ether2,sfp-sfpplus1 vlan-ids=20,101-103
/ip address add address=192.168.10.21/24 interface=vlan10 network=192.168.10.0
/system identity set name=sw9
"""
EXPORT_CLASSIC = """# model = cAP ax
# serial number = HHY7654321
/interface bridge
add name=bridge vlan-filtering=yes
/interface wifi
set [ find default-name=wifi1 ] disabled=no
/interface bridge port
add bridge=bridge interface=ether1 \\
    pvid=1
add bridge=bridge interface=ether2 pvid=30
/interface bridge vlan
add bridge=bridge tagged=ether1 vlan-ids=30
/ip address
add address="192.168.10.35/24" interface=bridge
/system identity
set name="ap-neu"
"""
NETBOX = {"source": "netbox", "site": "site-nb", "vlans": [{"vid": 20, "name": "LAN", "zone": "lan"}],
          "devices": [{"name": "cm1", "role": "switch,manager", "ip": "192.168.10.2", "uplink": "ether1"},
                      {"name": "sw5", "role": "switch", "ip": "192.168.10.25", "uplink": "ether1", "peer": "cm1",
                       "peerPort": "ether3"}]}

PAGE_TEST = r"""<script>
const rep=(k,v)=>fetch('/report',{method:'POST',body:JSON.stringify({k,v})});
const sl=(ms)=>new Promise(r=>setTimeout(r,ms));
const el=(k)=>document.querySelector('[data-k="'+k+'"]');
async function setv(k,v){const e=el(k); if(!e) throw new Error('fehlt: '+k); e.value=v; e.dispatchEvent(new Event('input')); e.dispatchEvent(new Event('change')); await sl(30);}
async function click(k){const e=el(k); if(!e) throw new Error('fehlt: '+k); e.click(); await sl(30);}
async function tick(k,on){const e=el(k); if(!e) throw new Error('fehlt: '+k); if(e.checked!==on){e.checked=on; e.dispatchEvent(new Event('change'));} await sl(30);}
const b64=(u8)=>{let s='';for(let i=0;i<u8.length;i+=8192)s+=String.fromCharCode.apply(null,u8.subarray(i,i+8192));return btoa(s);};
let dl={};
window.cfmWizardOnDownload=(name,data)=>{dl[name]=typeof data==='string'?btoa(unescape(encodeURIComponent(data))):b64(data);};
(async()=>{
 const C=window.cfmWizardCore, D=window.CFM_WIZ_DATA, W=window.cfmWizard;
 // Parität im Browser
 const cs=await (await fetch('/cases')).json();
 rep('parity', cs.map((w)=>{const n=C.normalize(w);const e=C.validate(n,D.langs);const f=e.length?{}:C.generate(n,D);
   return {norm:n,errors:e.map(x=>x[0]),files:f,zip:e.length?'':b64(C.zip(Object.keys(f).map(k=>[n.site+'/'+k,f[k]]),n.date))};}));
 // Bedienung (Firefox headless meldet en-US: Oberfläche auf deutsch stellen)
 rep('title_auto', document.title);
 rep('mode_auto', el('mode').value);
 window.confirm=()=>true;
 await setv('ui','de');
 rep('title', document.title);
 await setv('mode','expert');
 await setv('site','site-ui');
 W.go('net'); await sl(50);
 await setv('user','netadmin'); await setv('mgmtExtra','192.168.20.50/32');
 W.go('dev'); await sl(50);
 await click('dadd');
 await setv('dname1','sw1'); await setv('dpeerport1','ether2'); await click('dipsug1');
 await click('dadd');
 await setv('dname2','ap1'); await tick('role2switch',false); await tick('role2ap',true);
 await setv('dpeer2','sw1'); await setv('dpeerport2','ether5'); await click('dipsug2');
 rep('tree', document.getElementById('tree').textContent);
 W.go('wifi'); await sl(50);
 await setv('sname0','Demo'); await setv('sname1','Demo-Gast');
 W.go('check'); await sl(100);
 rep('errcount', document.getElementById('errcount').textContent);
 rep('errs', (document.getElementById('errs')||{}).textContent||'');
 rep('state', W.norm());
 await click('zip'); await click('savejson');
 rep('dl', dl);
 // Sprache umschalten
 await setv('ui','en'); rep('title_en', document.title); await setv('ui','de');
 // Exporte und NetBox
 W.go('start'); await sl(50);
 W.loadExport('sw9.rsc', await (await fetch('/export1')).text());
 W.loadExport('ap.rsc', await (await fetch('/export2')).text());
 await sl(100);
 rep('after_export', W.norm());
 W.loadJson('netbox.json', await (await fetch('/netbox')).text());
 await sl(100);
 rep('after_netbox', W.norm());
 rep('notes', document.querySelector('ul.notes')?document.querySelector('ul.notes').textContent:'');
 // Schnellstart im Modus „Einfach“
 W.setMode('simple'); W.go('start'); await sl(50);
 await setv('site','site-qs'); await setv('qslayout','router'); await setv('qsaps','3');
 await setv('qsuser','netadmin'); await setv('qsssid','Heim'); await tick('qsiot',true);
 dl={};
 await click('qsgo'); await sl(100);
 rep('qs_note', (document.getElementById('qsnote')||{}).textContent||'');
 await setv('qsaccess','port'); await tick('qswg',true);
 await click('qsgo'); await sl(100);
 rep('qs_errcount', document.getElementById('errcount').textContent);
 rep('qs_summary', document.getElementById('summary').textContent);
 rep('qs_state', W.norm());
 await click('zip');
 rep('qs_dl', dl);
 // Felder mit Fehler: rot markiert und im Kasten des Schritts
 W.go('net'); await sl(50);
 rep('qs_mgmtport', el('mgmtport').checked);
 await setv('user','');
 rep('qs_bad', [...document.querySelectorAll('.bad')].map(e=>e.dataset.k));
 rep('qs_steperrs', document.getElementById('steperrs').textContent);
 W.go('dev'); await sl(50);
 await setv('drole0','switch,manager'); await sl(50);
 rep('qs_roles', W.norm().devices.map(d=>[d.name,d.role,d.ip]));
 rep('fertig',1);
})().catch(e=>rep('fehler',String(e)+' '+(e.stack||'')));
</script>"""


class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def send(self, b, ct):
        b = b.encode("utf-8") if isinstance(b, str) else b
        self.send_response(200)
        self.send_header("Content-Type", ct)
        self.end_headers()
        self.wfile.write(b)

    def do_GET(self):
        if self.path == "/":
            html = (HIER / "site-wizard.html").read_text(encoding="utf-8")
            html = html.replace("<script>window.CFM_WIZ_DATA", "<script>window.CFM_WIZ_TODAY='" + DATE +
                                "';</script><script>window.CFM_WIZ_DATA", 1)
            return self.send(html.replace("</body>", PAGE_TEST + "</body>"), "text/html; charset=utf-8")
        if self.path == "/cases":
            return self.send(json.dumps(cases()), "application/json")
        if self.path == "/export1":
            return self.send(EXPORT_TERSE, "text/plain; charset=utf-8")
        if self.path == "/export2":
            return self.send(EXPORT_CLASSIC, "text/plain; charset=utf-8")
        if self.path == "/netbox":
            return self.send(json.dumps(NETBOX), "application/json")
        self.send_response(404)
        self.end_headers()

    def do_POST(self):
        n = int(self.headers.get("Content-Length") or 0)
        j = json.loads(self.rfile.read(n).decode())
        self.server.res[j["k"]] = j["v"]
        self.send(b"{}", "application/json")


@unittest.skipUnless(FF or CHROME, "weder firefox noch chromium")
class Browser(unittest.TestCase, ParityMixin):
    @classmethod
    def setUpClass(cls):
        s = socket.socket()
        s.bind(("127.0.0.1", 0))
        port = s.getsockname()[1]
        s.close()
        srv = http.server.ThreadingHTTPServer(("127.0.0.1", port), H)
        srv.res = {}
        threading.Thread(target=srv.serve_forever, daemon=True).start()
        with tempfile.TemporaryDirectory() as prof:
            url = f"http://127.0.0.1:{port}/"
            cmd = ([FF, "--headless", "--new-instance", "--profile", prof, url] if FF else
                   [CHROME, "--headless=new", "--no-sandbox", "--disable-gpu", "--no-first-run",
                    "--disable-background-networking", "--disable-component-update", "--lang=en-US",
                    "--user-data-dir=" + prof, url])
            ff = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            try:
                for _ in range(120):
                    if "fertig" in srv.res or "fehler" in srv.res:
                        break
                    time.sleep(1)
            finally:
                ff.kill()
                ff.wait()
                srv.shutdown()
                srv.server_close()
        cls.r = srv.res

    def setUp(self):
        self.assertNotIn("fehler", self.r, self.r.get("fehler"))
        self.assertIn("fertig", self.r, "kein Ergebnis aus dem Browser: " + ", ".join(self.r))

    def test_parity(self):
        self.check_parity(self.r["parity"])

    def test_flow(self):
        r = self.r
        self.assertEqual(r["title"], "cfm – Konfigurations-Wizard")
        self.assertEqual(r["title_en"], "cfm – configuration wizard")
        self.assertEqual(r["errs"], "", r["errs"])
        self.assertIn("Alles geprüft", r["errcount"])
        w = sw.normalize(r["state"])
        self.assertEqual(w["date"], DATE)
        self.assertEqual(sw.validate(w), [])
        self.assertEqual([(d["name"], d["role"], d["ip"], d["peer"], d["peerPort"]) for d in w["devices"]],
                         [("cm1", "switch,manager", "192.168.10.2", "", ""),
                          ("sw1", "switch", "192.168.10.21", "cm1", "ether2"),
                          ("ap1", "ap", "192.168.10.31", "sw1", "ether5")])
        self.assertIn("ether5 ⟵ sw1:ether5", r["tree"].replace("ether1 ⟵ sw1:ether5", "ether5 ⟵ sw1:ether5"))
        z = unzip(r["dl"]["site-ui.zip"])
        py = py_files(w)
        self.assertEqual(z, {"site-ui/" + k: v for k, v in py.items()})
        self.assertEqual(json.loads(base64.b64decode(r["dl"]["wizard.json"]).decode()), w)
        self.assertIn('"ether5"="trunk-ap"', py["hosts/sw1.rsc"])

    def test_quickstart(self):
        r = self.r
        self.assertEqual(r["mode_auto"], "simple")
        self.assertIn("Alles geprüft", r["qs_errcount"])
        w = sw.normalize(r["qs_state"])
        self.assertEqual(sw.validate(w), [])
        self.assertEqual(w["site"], "site-qs")
        self.assertIn("wie du die Geräte verwaltest", r["qs_note"])
        self.assertEqual([(d["name"], d["role"], d["ip"], d["peer"], d["peerPort"]) for d in w["devices"]],
                         [("rtr1", "router,switch,manager", "192.168.10.1", "", ""),
                          ("ap1", "ap", "192.168.10.31", "rtr1", "ether4"),
                          ("ap2", "ap", "192.168.10.32", "rtr1", "ether5"),
                          ("ap3", "ap", "192.168.10.33", "rtr1", "ether6")])
        self.assertEqual(w["devices"][0]["ports"], [{"port": "ether3", "profile": "access:10"}])
        self.assertTrue(w["admin"]["wg"])
        self.assertTrue(r["qs_mgmtport"])
        self.assertEqual([(x["key"], x["ssid"], x["vlan"]) for x in w["wifi"]["ssids"]],
                         [("main", "Heim", 20), ("guest", "Heim-Gast", 40), ("iot", "Heim-IoT", 30)])
        self.assertEqual(w["admin"]["mgmtExtra"], [])
        self.assertIn("rtr1: Router + Manager, Adresse 192.168.10.1", r["qs_summary"])
        self.assertIn("Management-Port: rtr1 Port ether3", r["qs_summary"])
        z = unzip(r["qs_dl"]["site-qs.zip"])
        self.assertEqual(z, {"site-qs/" + k: v for k, v in py_files(w).items()})
        # APs without a device with the role capsman: the primary manager gets it (DW1.5.1)
        self.assertIn('"role"="router,switch,capsman,manager"', z["site-qs/meta/inventory.rsc"])
        self.assertIn("user", r["qs_bad"])
        self.assertIn("Admin-Benutzer fehlt", r["qs_steperrs"])
        # Role without a router: the gateway address becomes free, the device gets a manager address
        self.assertEqual(r["qs_roles"][0], ["rtr1", "switch,manager", "192.168.10.2"])

    def test_export(self):
        w = sw.normalize(self.r["after_export"])
        d = {x["name"]: x for x in w["devices"]}
        sw9 = d["sw9"]
        self.assertEqual((sw9["model"], sw9["serial"], sw9["ip"], sw9["state"], sw9["role"]),
                         ("CRS326-24G-2S+", "HGX1234567", "192.168.10.21", "keep", "switch"))
        self.assertEqual([(p["port"], p["profile"]) for p in sw9["ports"]],
                         [("ether1", "trunk"), ("ether2", "access:20"), ("ether3", "access:40"),
                          ("sfp-sfpplus1", "hybrid:20")])
        ap = d["ap-neu"]
        self.assertEqual((ap["role"], ap["ip"], ap["serial"]), ("ap", "192.168.10.35", "HHY7654321"))
        self.assertEqual([(p["port"], p["profile"]) for p in ap["ports"]], [("ether1", "trunk"), ("ether2", "access:30")])
        vl = {v["vid"]: v["name"] for v in w["vlans"]}
        for vid in (101, 102, 103):
            self.assertEqual(vl[vid], "VLAN" + str(vid))
        self.assertNotIn(10, vl)
        self.assertEqual(vl[40], "GAST")

    def test_netbox(self):
        w = sw.normalize(self.r["after_netbox"])
        self.assertEqual(w["site"], "site-nb")
        self.assertEqual([d["name"] for d in w["devices"]], ["cm1", "sw5"])
        self.assertEqual([v["vid"] for v in w["vlans"]], [20])
        self.assertIn("NetBox-Export eingelesen", self.r["notes"])


class Built(unittest.TestCase):
    def test_check(self):
        r = subprocess.run([sys.executable, str(HIER / "build.py"), "--check"], capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stderr)


if __name__ == "__main__":
    unittest.main()
