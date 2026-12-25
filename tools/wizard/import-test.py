#!/usr/bin/env python3
"""Tests for the path "running fleet" in the configuration wizard (TODO 121).

* Core (node): split the collection file, read neighbors (LLDP/MNDP) and prefill them as uplink/other side, management by
  name, networks of the VLANs, map found VLANs to the template, keep recognized profiles on cable ports, portDefault
  proposal.
* Manager among the existing devices or as a router (121.1): bootstrap without a reset and without a first apply, the
  plan for it – JS and Python create the same files.
* Interface (Chromium with Playwright in node, otherwise skipped): read the collection file, map VLANs, set roles,
  uplinks from the neighbors, port names to choose from.

  tools/wizard/import-test.py
"""
import copy
import json
import pathlib
import shutil
import subprocess
import sys
import tempfile
import unittest

HIER = pathlib.Path(__file__).resolve().parent
ROOT = HIER.parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import sitewizard as sw  # noqa: E402

NODE = shutil.which("node")
DATE = "2026-12-10"

# Collection file as from the SSH loop in admin guide 6.5: router, switch, AP; management is called "MGMT" (VLAN 99)
BUNDLE = """### cfm-device 10.0.99.1
# 2026-12-08 21:00:00 by RouterOS 7.20.4
# software id = AAAA-BBBB
#
# model = RB5009UG+S+
# serial number = HFR0001
/interface bridge add name=bridge vlan-filtering=yes
/interface vlan add interface=bridge name=MGMT vlan-id=99
/interface vlan add interface=bridge name=daten vlan-id=100
/interface vlan add interface=bridge name=gaeste vlan-id=110
/interface bridge port add bridge=bridge interface=ether2
/interface bridge vlan add bridge=bridge tagged=bridge,ether2 vlan-ids=99,100,110
/ip address add address=10.0.99.1/24 interface=MGMT network=10.0.99.0
/ip address add address=10.0.100.1/24 interface=daten network=10.0.100.0
/ip address add address=192.168.110.1/24 interface=gaeste network=192.168.110.0
/system identity set name=rtr1
 0 interface=ether2,bridge address=10.0.99.21 address4=10.0.99.21 mac-address=02:00:00:00:00:02 identity=sw1 \
platform=MikroTik version=7.20.4 (stable) system-description=MikroTik RouterOS 7.20.4 (stable) CRS328-24P-4S+ \
board=CRS328-24P-4S+ interface-name=bridge/ether24 system-caps=bridge,router discovered-by=cdp,lldp,mndp
 1 interface=MGMT address=10.0.99.21 identity=sw1 platform=MikroTik interface-name=MGMT discovered-by=mndp
### cfm-device 10.0.99.21
# 2026-12-08 21:00:05 by RouterOS 7.20.4
# model = CRS328-24P-4S+
# serial number = HFS0002
/interface bridge add name=bridge vlan-filtering=yes
/interface ethernet set [ find default-name=ether24 ] comment=uplink
/interface vlan add interface=bridge name=MGMT vlan-id=99
/interface bridge port add bridge=bridge interface=ether1 pvid=100
/interface bridge port add bridge=bridge interface=ether2
/interface bridge port add bridge=bridge interface=ether3 pvid=100
/interface bridge port add bridge=bridge interface=ether4 pvid=100
/interface bridge port add bridge=bridge interface=ether5 pvid=110
/interface bridge port add bridge=bridge interface=ether24 pvid=100
/interface bridge vlan add bridge=bridge tagged=bridge,ether2,ether24 vlan-ids=99,110
/interface bridge vlan add bridge=bridge tagged=ether2 untagged=ether1,ether3,ether4,ether24 vlan-ids=100
/ip address add address=10.0.99.21/24 interface=MGMT network=10.0.99.0
/ip route add gateway=10.0.99.1
/system identity set name=sw1
 0 interface=ether24,bridge address=10.0.99.1 identity=rtr1 platform=MikroTik interface-name=bridge/ether2 discovered-by=lldp
 1 interface=ether2,bridge address=10.0.99.31 identity=ap1 platform=MikroTik interface-name=ether1 discovered-by=lldp,mndp
### cfm-device 10.0.99.31
# 2026-12-08 21:00:09 by RouterOS 7.20.4
# model = cAP ax
# serial number = HFA0003
/interface bridge add name=bridge vlan-filtering=yes
/interface vlan add interface=bridge name=MGMT vlan-id=99
/interface wifi set [ find default-name=wifi1 ] disabled=no
/interface bridge port add bridge=bridge interface=ether1
/interface bridge port add bridge=bridge interface=ether2
/interface bridge vlan add bridge=bridge tagged=bridge,ether1 vlan-ids=99,100,110
/ip address add address=10.0.99.31/24 interface=MGMT network=10.0.99.0
/system identity set name=ap1
 0 interface=ether1,bridge address=10.0.99.21 identity=sw1 interface-name=bridge/ether2 discovered-by=lldp,mndp
"""
# without separator lines: two exports one after the other, split at the header line
PLAIN2 = """# 2026-12-08 21:00:00 by RouterOS 7.20.4
/system identity set name=a1
# 2026-12-08 21:00:01 by RouterOS 7.20.4
/system identity set name=a2
"""
# Neighbors in the format "print detail" (indented continuation lines, values with spaces in quotation marks)
DETAIL = """Flags: X - disabled
 0   interface=sfp-sfpplus1,bridge address=10.0.99.5 mac-address=02:00:00:00:00:05 identity="core sw" platform=MikroTik
     version="7.20.4 (stable)" interface-name=bridge/sfp-sfpplus2 discovered-by=lldp
"""

TEMPLATE = {"lang": "de", "site": "site-bestand", "net": {"mgmtVlan": 10, "prefix": "192.168.10", "gw": 1},
            "admin": {"user": "netadmin"},
            "vlans": [{"vid": 20, "name": "LAN", "zone": "lan", "dhcp": "100-200"},
                      {"vid": 40, "name": "GAST", "zone": "guest", "dhcp": "100-200", "isolate": True}],
            "devices": [],
            "wifi": {"ssids": [{"key": "main", "ssid": "Haus", "vlan": 20},
                               {"key": "guest", "ssid": "Haus-Gast", "vlan": 40, "isolation": True}]}}

CORE_RUN = r"""
const fs = require("fs");
const C = require(process.argv[2]);
const t = JSON.parse(fs.readFileSync(process.argv[3], "utf8"));
const out = {};
out.parts = C.splitBundle(t.bundle).map((p) => p.label);
out.plain = C.splitBundle(t.plain).map((p) => C.parseExport(p.text, 10, "").name);
out.single = C.splitBundle("/system identity set name=x\n").length;
out.exp = C.splitBundle(t.bundle).map((p) => C.parseExport(p.text, 10, "192.168.10"));
out.nb = C.splitBundle(t.bundle).map((p) => C.parseNeighbors(p.text));
out.detail = C.parseNeighbors(t.detail);
out.pd = [C.suggestPortDefault([{ port: "e1", profile: "access:20" }, { port: "e2", profile: "access:20" },
  { port: "e3", profile: "trunk" }], []),
  C.suggestPortDefault([{ port: "e1", profile: "access:20" }, { port: "e2", profile: "access:20" }], ["e9"]),
  C.suggestPortDefault([{ port: "e1", profile: "access:20" }], [])];
// Nachbarn vorbelegen: rtr1 ist Router -> Wurzel; ein Gerät mit Gegenstelle von Hand bleibt, done verhindert Wiederholung
const devs = (r) => [{ name: "rtr1", role: r, state: "keep", ip: "10.0.99.1", uplink: "", peer: "", peerPort: "", ports: [] },
  { name: "sw1", role: "switch", state: "keep", ip: "10.0.99.21", uplink: "ether1", peer: "", peerPort: "", ports: [] },
  { name: "ap1", role: "ap", state: "keep", ip: "10.0.99.31", uplink: "", peer: "", peerPort: "", ports: [] }];
const nb = { rtr1: out.nb[0], sw1: out.nb[1], ap1: out.nb[2] };
let st = { devices: devs("router") }, done = [];
out.lldp = C.applyNeighbors(st, nb, done);
out.lldpDevs = st.devices.map((d) => [d.name, d.uplink, d.peer, d.peerPort]);
st.devices[2].peer = ""; st.devices[2].peerPort = "";
out.lldp2 = C.applyNeighbors(st, nb, done);
st = { devices: devs("switch") };
out.lldpNoRoot = C.applyNeighbors(st, nb, []);
// Kabel-Ports: Uplink-Profil aus "Weitere Ports"; gleiches wie automatisch -> Eintrag weg; Widerspruch bleibt stehen
st = { devices: [
  { name: "sw1", role: "switch", state: "keep", uplink: "ether24", peer: "", peerPort: "",
    ports: [{ port: "ether24", profile: "access:20" }, { port: "ether2", profile: "trunk" }, { port: "ether3", profile: "access:30" }] },
  { name: "ap1", role: "ap", state: "keep", uplink: "ether1", peer: "sw1", peerPort: "ether2", ports: [] },
  { name: "sw2", role: "switch", state: "keep", uplink: "ether1", peer: "sw1", peerPort: "ether3", uplinkProfile: "trunk", ports: [] }] };
C.absorbLinks(st);
out.absorb = st.devices.map((d) => [d.name, d.uplinkProfile || "", d.ports.map((p) => p.port + "=" + p.profile).join(",")]);
// VLANs zuordnen
st = JSON.parse(JSON.stringify(t.template));
st.vlans.push({ vid: 100, name: "daten", zone: "lan", net: "10.0.100.0/24", gw: 1 }, { vid: 99, name: "Verwaltung", zone: "lan", net: "10.0.99.0/24", gw: 1 });
st.devices = [{ name: "sw1", role: "switch,manager", ip: "192.168.10.21", uplink: "ether1", ports: [{ port: "ether3", profile: "access:20" }, { port: "ether4", profile: "access:10" }], portDefault: "access:20" }];
C.mapVlans(st, [[st.vlans[2], 20], [st.vlans[3], "mgmt"]]);
out.map = st;
process.stdout.write(JSON.stringify(out));
"""

GEN_RUN = r"""
const fs = require("fs");
const C = require(process.argv[2]);
const D = JSON.parse(fs.readFileSync(process.argv[3], "utf8"));
const cs = JSON.parse(fs.readFileSync(process.argv[4], "utf8"));
process.stdout.write(JSON.stringify(cs.map((w) => { const n = C.normalize(w); const e = C.validate(n, D.langs);
  return { errors: e.map((x) => x[0]), files: e.length ? {} : C.generate(n, D) }; })));
"""


def node(script, *args):
    with tempfile.TemporaryDirectory() as td:
        p = pathlib.Path(td) / "run.js"
        p.write_text(script, encoding="utf-8")
        r = subprocess.run([NODE, str(p), *map(str, args)], capture_output=True, text=True)
    if r.returncode:
        raise AssertionError(r.stderr)
    return r.stdout


def manager_cases():
    """Manager among the existing devices (switch) and router manager among the existing devices."""
    base = {"date": DATE, "lang": "de", "site": "site-bestand", "net": {"mgmtVlan": 99, "prefix": "10.0.99", "gw": 1},
            "admin": {"user": "netadmin"}, "vlans": [{"vid": 100, "name": "daten", "zone": "lan", "net": "10.0.100.0/24"}],
            "wifi": {"ssids": [{"key": "main", "ssid": "Haus", "vlan": 100}]}}
    a = copy.deepcopy(base)
    a["devices"] = [{"name": "sw1", "role": "switch,manager", "ring": 0, "ip": "10.0.99.21", "state": "keep",
                     "uplink": "ether24", "uplinkProfile": "hybrid:100", "portDefault": "access:100"},
                    {"name": "ap1", "role": "ap", "ring": 1, "ip": "10.0.99.31", "state": "keep", "uplink": "ether1",
                     "peer": "sw1", "peerPort": "ether2"}]
    b = copy.deepcopy(base)
    b["lang"] = "en"
    b["devices"] = [{"name": "rtr1", "role": "router,switch,manager", "ring": 0, "ip": "10.0.99.1", "state": "keep",
                     "uplink": "ether2", "wan": {"if": "ether1", "dhcp": True}},
                    {"name": "sw1", "role": "switch", "ring": 1, "ip": "10.0.99.21", "state": "keep", "uplink": "ether24",
                     "peer": "rtr1", "peerPort": "ether3", "uplinkProfile": "hybrid:100"}]
    return [sw.normalize(a), sw.normalize(b)]


class ManagerPython(unittest.TestCase):
    """121.1 in sitewizard.py (new-site.py --from)."""

    def setUp(self):
        self.tpl = sw.templates(str(ROOT))

    def test_keep_manager(self):
        w = manager_cases()[0]
        self.assertEqual(sw.validate(w), [])
        f = sw.generate(w, self.tpl)
        b = f["bootstrap-manager.rsc"]
        self.assertRegex(b, r'(?m)^:local clean "no"')
        self.assertRegex(b, r'(?m)^:local apply "no"')
        plan = f["ONBOARDING.md"]
        self.assertIn("**ohne Reset**", plan)
        self.assertNotIn("Reset auf eine leere Config", plan)
        self.assertIn("$cfmPush host=sw1 force=yes", plan)
        self.assertLess(plan.index("$cfmPlan host=sw1"), plan.index("## 4. Geräte"))

    def test_new_manager_resets(self):
        w = manager_cases()[0]
        w["devices"][0]["state"] = "new"
        b = sw.generate(w, self.tpl)["bootstrap-manager.rsc"]
        self.assertRegex(b, r'(?m)^:local clean "yes"')
        self.assertRegex(b, r'(?m)^:local apply "yes"')

    def test_router_manager(self):
        w = manager_cases()[1]
        self.assertEqual(sw.validate(w), [])
        plan = sw.generate(w, self.tpl)["ONBOARDING.md"]
        self.assertIn("is a router itself", plan)
        self.assertNotIn("arrives tagged", plan)
        self.assertNotIn("until the cfm router takes over", plan)


@unittest.skipIf(NODE is None, "node fehlt")
class Core(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        with tempfile.TemporaryDirectory() as td:
            p = pathlib.Path(td) / "t.json"
            p.write_text(json.dumps({"bundle": BUNDLE, "plain": PLAIN2, "detail": DETAIL, "template": TEMPLATE}),
                         encoding="utf-8")
            cls.r = json.loads(node(CORE_RUN, HIER / "wizard-core.js", p))

    def test_split(self):
        self.assertEqual(self.r["parts"], ["10.0.99.1", "10.0.99.21", "10.0.99.31"])
        self.assertEqual(self.r["plain"], ["a1", "a2"])
        self.assertEqual(self.r["single"], 1)

    def test_export(self):
        rtr, swi, ap = self.r["exp"]
        self.assertEqual((rtr["name"], rtr["ip"]), ("rtr1", "10.0.99.1"))
        # Management by name although the management VLAN set is 10
        self.assertEqual(rtr["mgmt"], {"vid": 99, "name": "MGMT", "net": "10.0.99.0/24", "gw": 1, "len": 24})
        self.assertEqual(swi["mgmt"]["gw"], 1)     # gateway from the default route, not the own address
        v = {x["vid"]: x for x in rtr["vlans"]}
        self.assertEqual((v[100]["name"], v[100]["net"]), ("daten", "10.0.100.0/24"))
        self.assertEqual(v[110]["net"], "")          # default network 192.168.110.0/24 stays empty
        self.assertEqual(swi["bare"], [])
        self.assertEqual(ap["bare"], ["ether2"])
        self.assertEqual(swi["ifaces"][:2], ["ether24", "ether1"])

    def test_neighbors(self):
        self.assertEqual(self.r["nb"][1], [
            {"port": "ether24", "identity": "rtr1", "rport": "ether2", "address": "10.0.99.1"},
            {"port": "ether2", "identity": "ap1", "rport": "ether1", "address": "10.0.99.31"}])
        self.assertEqual(self.r["nb"][0][0]["rport"], "ether24")
        self.assertEqual(self.r["detail"], [{"port": "sfp-sfpplus1", "identity": "core sw", "rport": "sfp-sfpplus2",
                                             "address": "10.0.99.5"}])

    def test_lldp(self):
        self.assertEqual(self.r["lldp"], ["sw1", "ap1"])
        self.assertEqual(self.r["lldpDevs"], [["rtr1", "", "", ""], ["sw1", "ether24", "rtr1", "ether2"],
                                              ["ap1", "ether1", "sw1", "ether2"]])
        self.assertEqual(self.r["lldp2"], [])        # changed by hand: stays
        self.assertEqual(self.r["lldpNoRoot"], [])

    def test_absorb(self):
        self.assertEqual(self.r["absorb"], [["sw1", "access:20", "ether3=access:30"], ["ap1", "trunk", ""],
                                            ["sw2", "trunk", ""]])

    def test_port_default(self):
        self.assertEqual(self.r["pd"], [{"def": "access:20", "n": 2}, None, None])

    def test_map(self):
        w = sw.normalize(self.r["map"])
        self.assertEqual((w["net"]["mgmtVlan"], w["net"]["prefix"]), (99, "10.0.99"))
        self.assertEqual([(v["vid"], v["name"], v["zone"], v["dhcp"], v["net"]) for v in w["vlans"]],
                         [(100, "daten", "lan", "100-200", "10.0.100.0/24"), (40, "GAST", "guest", "100-200", "")])
        self.assertEqual([x["vlan"] for x in w["wifi"]["ssids"]], [100, 40])
        d = w["devices"][0]
        self.assertEqual((d["ip"], d["portDefault"], d["ports"]), ("10.0.99.21", "access:100", [
            {"port": "ether3", "profile": "access:100"}, {"port": "ether4", "profile": "access:99"}]))


@unittest.skipIf(NODE is None, "node fehlt")
class ManagerParity(unittest.TestCase):
    def test_parity(self):
        cs = manager_cases()
        with tempfile.TemporaryDirectory() as td:
            td = pathlib.Path(td)
            subprocess.run([sys.executable, str(HIER / "build.py"), "--data", str(td / "d.json")], check=True)
            (td / "c.json").write_text(json.dumps(cs), encoding="utf-8")
            res = json.loads(node(GEN_RUN, HIER / "wizard-core.js", td / "d.json", td / "c.json"))
        tpl = sw.templates(str(ROOT))
        for w, r in zip(cs, res):
            self.assertEqual(r["errors"], [])
            py = sw.generate(w, tpl)
            self.assertEqual(list(r["files"]), list(py))
            for k in py:
                self.assertEqual(r["files"][k], py[k], k)


BROWSER_RUN = r"""
const { chromium } = require("playwright");
const fs = require("fs");
(async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ locale: "de-DE" });
  const errs = [];
  p.on("pageerror", (e) => errs.push(String(e)));
  // volle Ansicht (Rollen als Kästchen), auch mit dem Modus „Einfach“ des Einsteigerpfads
  await p.addInitScript(() => { try { localStorage.setItem("cfm-wizard-mode", "expert"); } catch (e) { /* egal */ } });
  await p.goto("file://" + process.argv[2]);
  const t = JSON.parse(fs.readFileSync(process.argv[3], "utf8"));
  const r = await p.evaluate(async (t) => {
    const sl = (ms) => new Promise((r) => setTimeout(r, ms));
    const el = (k) => { const e = document.querySelector('[data-k="' + k + '"]'); if (!e) throw new Error("fehlt: " + k); return e; };
    const tick = async (k) => { const e = el(k); e.checked = !e.checked; e.dispatchEvent(new Event("change")); await sl(20); };
    const setv = async (k, v) => { const e = el(k); e.value = v; e.dispatchEvent(new Event("input")); e.dispatchEvent(new Event("change")); await sl(20); };
    const W = window.cfmWizard, out = {};
    localStorage.removeItem("cfm-wizard-found");
    W.state = t.template;
    W.go("start");
    W.loadExport("gesamt.rsc", t.bundle);
    await sl(50);
    out.notes = document.querySelector("ul.notes").innerText;
    out.sel = [...document.querySelectorAll('[data-k^="fmap"]')].filter((e) => e.tagName === "SELECT").map((e) => e.dataset.k + "=" + e.value);
    el("fmapgo").click();
    await sl(50);
    out.mapped = JSON.parse(JSON.stringify(W.norm()));
    W.go("dev");
    await sl(50);
    await tick("role0router"); await tick("role0manager");
    await setv("dwanif0", "ether1"); await tick("dwandhcp0"); await setv("duplink0", "ether3");
    out.state = JSON.parse(JSON.stringify(W.norm()));
    out.lists = [...document.querySelectorAll("input[list]")].map((e) => e.dataset.k + ":" +
      [...document.getElementById(e.getAttribute("list")).options].map((o) => o.value).join(","));
    W.go("check");
    await sl(50);
    out.errs = document.getElementById("errs") ? document.getElementById("errs").innerText : "";
    return out;
  }, t);
  r.pageErrors = errs;
  process.stdout.write(JSON.stringify(r));
  await b.close();
})().catch((e) => { console.error(e); process.exit(1); });
"""


def has_playwright():
    if NODE is None:
        return False
    return subprocess.run([NODE, "-e", "require('playwright')"], capture_output=True).returncode == 0


@unittest.skipUnless(has_playwright(), "node mit playwright fehlt")
class Browser(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        with tempfile.TemporaryDirectory() as td:
            p = pathlib.Path(td) / "t.json"
            p.write_text(json.dumps({"bundle": BUNDLE, "template": TEMPLATE}), encoding="utf-8")
            cls.r = json.loads(node(BROWSER_RUN, HIER / "site-wizard.html", p))

    def test_flow(self):
        r = self.r
        self.assertEqual(r["pageErrors"], [])
        self.assertIn("Sammeldatei mit 3 Geräten", r["notes"])
        self.assertIn("MGMT-VLAN 99 am Namen „MGMT“ erkannt", r["notes"])
        self.assertIn("sw1: portDefault access:100 vorgeschlagen (3 Ports)", r["notes"])
        self.assertEqual(r["sel"], ["fmap100=20", "fmap110=40"])
        m = sw.normalize(r["mapped"])
        self.assertEqual([(v["vid"], v["name"], v["zone"]) for v in m["vlans"]], [(100, "daten", "lan"),
                                                                                   (110, "gaeste", "guest")])
        self.assertEqual([x["vlan"] for x in m["wifi"]["ssids"]], [100, 110])
        w = sw.normalize(r["state"])
        d = {x["name"]: x for x in w["devices"]}
        self.assertEqual((d["sw1"]["peer"], d["sw1"]["peerPort"], d["sw1"]["uplink"], d["sw1"]["uplinkProfile"]),
                         ("rtr1", "ether2", "ether24", "hybrid:100"))
        self.assertEqual((d["ap1"]["peer"], d["ap1"]["peerPort"], d["ap1"]["uplink"]), ("sw1", "ether2", "ether1"))
        self.assertEqual(d["rtr1"]["ports"], [])        # ether2 = trunk as automatically
        self.assertEqual([p["port"] for p in d["sw1"]["ports"]], ["ether5"])
        self.assertIn("duplink1:ether24,ether1,ether2,ether3,ether4,ether5", r["lists"])
        self.assertIn("dpeerport1:ether2", r["lists"])
        self.assertEqual(sw.validate(w), [])
        self.assertEqual(r["errs"], "")


if __name__ == "__main__":
    unittest.main()
