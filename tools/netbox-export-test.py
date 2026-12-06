#!/usr/bin/env python3
"""Tests für tools/netbox-export.py und das Custom Script cfm-Export (TODO 113, DT2.11).

  tools/netbox-export-test.py
"""
import contextlib
import copy
import importlib.util
import io
import json
import os
import sys
import tempfile
import unittest

HIER = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HIER)
import sitewizard as sw  # noqa: E402


def lade(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


ex = lade("nbexport", os.path.join(HIER, "netbox-export.py"))
ex.set_lang("de")


def i(spec=None, typ="1000base-t", lag=None):
    return {"type": typ, "enabled": True, "mode": None, "untag": None, "tag": [], "lag": lag, "spec": spec}


PLAN = {
    "site": "standort-a",
    "devices": {
        "isp-gw": {"serial": "", "model": "DSL-Router", "role": None, "port_default": None, "ip": None, "status": "active"},
        "rtr1": {"serial": "R1", "model": "RB5009", "role": "router", "port_default": None, "ip": "192.168.10.1",
                 "status": "active"},
        "sw1": {"serial": "S1", "model": "CRS326", "role": "switch", "port_default": "access:20", "ip": "192.168.10.21",
                "status": "active"},
        "cm1": {"serial": "", "model": "hAP ax3", "role": "base,switch,manager", "port_default": None,
                "ip": "192.168.10.2", "status": "planned"},
        "ap1": {"serial": "", "model": "cAP ax", "role": "ap", "port_default": None, "ip": "192.168.10.31",
                "status": "planned"},
        "pc1": {"serial": "", "model": "PC", "role": None, "port_default": None, "ip": None, "status": "active"},
    },
    "interfaces": {
        "isp-gw": {"lan1": i(), "lan2": i()},
        "rtr1": {"ether1": i("wan"), "ether2": i("trunk")},
        "sw1": {"ether24": i("hybrid:20"), "sfp1": i("trunk"), "ether1": i("trunk"), "ether2": i("trunk-ap"),
                "ether8": i("access:30"), "ether9": i("access:20"), "bond1": i("trunk", "lag")},
        "cm1": {"ether1": i("trunk"), "ether3": i("access:10")},
        "ap1": {"ether1": i("trunk-ap")},
        "pc1": {"eth0": i()},
    },
    "cables": [["isp-gw", "lan1", "sw1", "ether24"], ["rtr1", "ether1", "isp-gw", "lan2"], ["sw1", "sfp1", "rtr1", "ether2"],
               ["cm1", "ether1", "sw1", "ether1"], ["sw1", "ether2", "ap1", "ether1"], ["sw1", "ether8", "pc1", "eth0"]],
    "vlans": {"10": "MGMT", "20": "LAN", "30": "IoT Geräte", "88": "ONBOARD"},
    "prefixes": {"192.168.10.0/24": 10, "192.168.20.0/24": 20, "10.0.30.0/24": 30},
    "ips": [], "tunnels": {},
}


class Export(unittest.TestCase):
    def test_wizard_from_plan(self):
        notes = []
        w = ex.wizard_from_plan(copy.deepcopy(PLAN), notes)
        self.assertEqual(w["source"], "netbox")
        self.assertEqual(w["site"], "site-standort-a")
        self.assertEqual(w["net"], {"prefix": "192.168.10", "mgmtVlan": 10, "gw": 1})
        self.assertEqual(w["vlans"], [{"vid": 20, "name": "LAN", "zone": "lan"},
                                      {"vid": 30, "name": "IoT-Geraete", "zone": "lan", "net": "10.0.30.0/24"}])
        d = {x["name"]: x for x in w["devices"]}
        self.assertEqual([x["name"] for x in w["devices"]], ["cm1", "rtr1", "sw1", "ap1", "isp-gw"])
        self.assertEqual(d["isp-gw"], {"name": "isp-gw", "state": "foreign"})
        self.assertNotIn("pc1", d)
        s = d["sw1"]
        self.assertEqual((s["uplink"], s["peer"], s["peerPort"], s["uplinkProfile"], s["state"]),
                         ("ether24", "isp-gw", "lan1", "hybrid:20", "keep"))
        self.assertEqual(s["ports"], [{"port": "ether8", "profile": "access:30"},
                                      {"port": "ether9", "profile": "access:20"}])
        self.assertEqual(s["portDefault"], "access:20")
        r = d["rtr1"]
        self.assertEqual((r["uplink"], r["peer"], r["peerPort"], r["wan"]), ("ether2", "sw1", "sfp1",
                                                                             {"if": "ether1", "dhcp": True}))
        self.assertEqual(r["ports"], [])
        c = d["cm1"]
        self.assertEqual((c["role"], c["state"], c["ring"], c["uplink"], c["peer"], c["uplinkProfile"]),
                         ("switch,manager", "new", 2, "ether1", "sw1", ""))
        self.assertEqual(c["ports"], [{"port": "ether3", "profile": "access:10"}])
        self.assertEqual((d["ap1"]["peer"], d["ap1"]["peerPort"], d["ap1"]["uplinkProfile"]), ("sw1", "ether2", ""))
        self.assertTrue(any("bond1" in n for n in notes), notes)

    def test_through_wizard(self):
        w = ex.wizard_from_plan(copy.deepcopy(PLAN))
        w.update({"lang": "de", "date": "2026-12-06", "admin": {"user": "netadmin"},
                  "wifi": {"ssids": [{"key": "main", "ssid": "Demo", "vlan": 20}]}})
        n = sw.normalize(w)
        self.assertEqual(sw.validate(n), [])
        f = sw.generate(n, sw.templates(os.path.dirname(HIER)))
        self.assertIn('"ether24"="hybrid:20"', f["hosts/sw1.rsc"])
        self.assertIn('"sfp1"="trunk"', f["hosts/sw1.rsc"])
        self.assertIn('"ether1"="wan"', f["hosts/rtr1.rsc"])
        self.assertIn('"30"={"name"="IoT-Geraete";"zone"="lan";"net"="10.0.30.0/24"}', f["vlans.rsc"])

    def test_manager_root(self):
        p = copy.deepcopy(PLAN)
        p["cables"] = [c for c in p["cables"] if "isp-gw" not in c]
        p["interfaces"]["cm1"]["ether5"] = i("trunk")
        p["cables"].append(["cm1", "ether2", "sw1", "ether1"])
        p["interfaces"]["cm1"]["ether2"] = i("trunk")
        p["cables"] = [c for c in p["cables"] if c != ["cm1", "ether1", "sw1", "ether1"]]
        notes = []
        w = ex.wizard_from_plan(p, notes)
        d = {x["name"]: x for x in w["devices"]}
        self.assertEqual((d["cm1"]["uplink"], d["cm1"]["peer"]), ("ether1", ""))
        self.assertEqual((d["sw1"]["uplink"], d["sw1"]["peer"], d["sw1"]["peerPort"]), ("ether1", "cm1", "ether2"))
        self.assertNotIn("isp-gw", d)

    def test_no_cfm(self):
        p = copy.deepcopy(PLAN)
        for d in p["devices"].values():
            d["role"] = None
        with self.assertRaises(RuntimeError):
            ex.wizard_from_plan(p)

    def test_cli_plan(self):
        with tempfile.TemporaryDirectory() as td:
            pf, out = os.path.join(td, "plan.json"), os.path.join(td, "w.json")
            with open(pf, "w", encoding="utf-8") as fh:
                json.dump(PLAN, fh)
            err = io.StringIO()
            with contextlib.redirect_stderr(err):
                rc = ex.main(["--plan", pf, "-o", out, "--lang", "de"])
            self.assertEqual(rc, 0, err.getvalue())
            with open(out, encoding="utf-8") as fh:
                self.assertEqual(json.load(fh)["site"], "site-standort-a")
            self.assertIn("4 Geräte, 2 VLANs", err.getvalue())

    def test_custom_script(self):
        cs = lade("cfmabgleich", os.path.join(HIER, "netbox", "cfm_abgleich.py"))
        warn = []
        text = cs.export_text(ex, copy.deepcopy(PLAN), warn.append)
        self.assertEqual(json.loads(text), ex.wizard_from_plan(copy.deepcopy(PLAN)))
        self.assertTrue(warn and "bond1" in warn[0])


if __name__ == "__main__":
    unittest.main()
