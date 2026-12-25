#!/usr/bin/env python3
"""Tests for tools/sitewizard.py and tools/new-site.py --from (TODO 113, DT2.10, DO2.3).

  tools/sitewizard-test.py
"""
import copy
import json
import os
import subprocess
import sys
import tempfile
import unittest

HIER = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HIER)
sys.path.insert(0, HIER)
import sitewizard as sw  # noqa: E402

BASE = {
    "date": "2026-12-06", "lang": "de", "site": "site-test",
    "net": {"mgmtVlan": 10, "prefix": "192.168.10", "gw": 1},
    "admin": {"user": "netadmin", "mgmtExtra": ["192.168.20.50/32"]},
    "vlans": [{"vid": 20, "name": "LAN", "zone": "lan", "dhcp": "100-200"},
              {"vid": 40, "name": "GAST", "zone": "guest", "dhcp": "100-200", "isolate": True}],
    "devices": [
        {"name": "rtr1", "role": "router", "ring": 2, "ip": "192.168.10.1", "uplink": "ether2", "peer": "sw1",
         "peerPort": "sfp1", "wan": {"if": "ether1", "dhcp": True}},
        {"name": "sw1", "role": "switch", "ring": 1, "ip": "192.168.10.21", "state": "keep", "uplink": "ether24",
         "peer": "isp-gw", "peerPort": "lan1", "ports": [{"port": "ether8", "profile": "access:40"}]},
        {"name": "cm1", "role": "switch,manager", "ring": 2, "ip": "192.168.10.2", "uplink": "ether1", "peer": "sw1",
         "peerPort": "ether1"},
        {"name": "ap1", "role": "ap", "ring": 0, "ip": "192.168.10.31", "uplink": "ether1", "peer": "cm1",
         "peerPort": "ether2"},
        {"name": "isp-gw", "state": "foreign"},
    ],
    "wifi": {"country": "Germany", "ssids": [{"key": "main", "ssid": "Demo", "vlan": 20},
                                             {"key": "gast", "ssid": "Demo-Gast", "vlan": 40, "isolation": True}]},
}


def w_(**kw):
    w = copy.deepcopy(BASE)
    w.update(kw)
    return sw.normalize(w)


def ids(w):
    return [e[0] for e in sw.validate(w)]


class Validate(unittest.TestCase):
    def test_ok(self):
        self.assertEqual(sw.validate(w_()), [])

    def test_site_name(self):
        self.assertIn("WIZ001", ids(w_(site="standort")))

    def test_manager_count(self):
        w = w_()
        w["devices"][2]["role"] = "switch"
        self.assertIn("WIZ036", ids(w))

    def test_cable_twice(self):
        w = w_()
        w["devices"][3]["peer"], w["devices"][3]["peerPort"] = "sw1", "ether1"
        self.assertIn("WIZ030", ids(w))

    def test_loop(self):
        w = w_()
        w["devices"][1]["peer"], w["devices"][1]["peerPort"] = "ap1", "ether5"
        self.assertIn("WIZ031", ids(w))

    def test_router_ip(self):
        w = w_()
        w["devices"][0]["ip"] = "192.168.10.251"
        self.assertIn("WIZ026", ids(w))

    def test_profile_unknown_vlan(self):
        w = w_()
        w["devices"][1]["ports"][0]["profile"] = "access:99"
        self.assertIn("WIZ035", ids(w))

    def test_port_twice(self):
        w = w_()
        w["devices"][1]["ports"][0]["port"] = "ether1"
        self.assertIn("WIZ034", ids(w))

    def test_missing_answers(self):
        w = w_()
        w["admin"]["user"] = ""
        w["wifi"]["ssids"][0]["ssid"] = ""
        self.assertIn("WIZ016", ids(w))
        self.assertIn("WIZ017", ids(w))
        self.assertNotIn("WIZ007", ids(w))
        self.assertNotIn("WIZ043", ids(w))

    def test_wg_needs_router(self):
        w = w_()
        w["admin"]["wg"] = True
        self.assertNotIn("WIZ018", ids(w))
        w["devices"] = [d for d in w["devices"] if "router" not in d.get("role", "")]
        self.assertIn("WIZ018", ids(w))

    def test_ssid_chars(self):
        w = w_()
        w["wifi"]["ssids"][0]["ssid"] = 'a"b'
        self.assertIn("WIZ043", ids(w))

    def test_others(self):
        # other radio networks (TODO 51): key, type, channel, energy, next to an AP
        w = w_()
        w["wifi"]["others"] = [{"key": "z2m", "type": "zigbee", "ch": 15, "near": "ap1", "energy": "11=-82 26:-90"},
                               {"key": "ot", "type": "thread", "ch": "auto"}, {"key": "bt", "type": "bt"}]
        self.assertEqual(sw.validate(sw.normalize(w)), [])
        w["wifi"]["others"] = [{"key": "Z", "type": "zigbee"}, {"key": "a", "type": "funk"},
                               {"key": "b", "type": "zigbee", "ch": 27}, {"key": "c", "type": "ble", "ch": 11},
                               {"key": "d", "type": "zigbee", "energy": "11=-82 x"}, {"key": "e", "type": "ble", "energy": "11=1"},
                               {"key": "f", "type": "thread", "energy": "10=-80"}, {"key": "g", "type": "thread", "near": "ap9"}]
        e = sw.validate(sw.normalize(w))
        self.assertEqual([x[0] for x in e], ["WIZ376", "WIZ377", "WIZ378", "WIZ378", "WIZ379", "WIZ379", "WIZ379", "WIZ380"])

    def test_energy_of(self):
        self.assertEqual(sw.energy_of("11=-82, 12=-75.5 13:-60.4;26=4.5"), [(11, -82), (12, -75), (13, -60), (26, 5)])
        self.assertEqual(sw.energy_of(""), [])
        self.assertIsNone(sw.energy_of("11=-82 zwölf"))

    def test_texts_exist(self):
        tpl = sw.templates(ROOT)
        for lg, t in tpl["texts"].items():
            for mid in ["WIZ%03d" % i for i in range(1, 50)]:
                if mid in tpl["texts"]["de"]:
                    self.assertIn(mid, t, lg)


class Generate(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tpl = sw.templates(ROOT)

    def test_order(self):
        w = w_()
        # rtr1 is connected to sw1: sw1 first (path to the router), then rtr1, then ap1
        self.assertEqual([d["name"] for d in sw.plan_order(w)], ["sw1", "rtr1", "ap1"])

    def test_vrrp(self):
        w = w_()
        r2 = copy.deepcopy(w["devices"][0])
        r2.update(name="rtr2", ip="192.168.10.252", peerPort="sfp2")
        w["devices"].insert(1, r2)
        w["devices"][0]["ip"] = "192.168.10.251"
        self.assertEqual(sw.validate(w), [])
        f = sw.generate(w, self.tpl)
        self.assertIn('"routerId"=1', f["hosts/rtr1.rsc"])
        self.assertIn('"routerId"=2', f["hosts/rtr2.rsc"])

    def test_hosts_links(self):
        f = sw.generate(w_(), self.tpl)
        self.assertIn('"ports"={"ether24"="trunk";"sfp1"="trunk";"ether1"="trunk";"ether8"="access:40"}',
                      f["hosts/sw1.rsc"])
        self.assertIn('"links"={"sfp1"="rtr1:ether2";"ether1"="cm1:ether1"}', f["hosts/sw1.rsc"])
        self.assertIn('"ether2"="trunk-ap"', f["hosts/cm1.rsc"])
        self.assertIn('"wan"={"if"="ether1";"dhcp"="yes"}', f["hosts/rtr1.rsc"])
        self.assertNotIn("hosts/isp-gw.rsc", f)

    def test_uplink_profile(self):
        w = w_()
        w["devices"][1]["uplinkProfile"] = "hybrid:20"
        f = sw.generate(w, self.tpl)
        self.assertIn('"ether24"="hybrid:20"', f["hosts/sw1.rsc"])
        w["devices"][2]["uplinkProfile"] = "hybrid:20"
        self.assertIn('"ether1"="hybrid:20"', sw.generate(w, self.tpl)["hosts/sw1.rsc"])

    def test_zones(self):
        f = sw.generate(w_(), self.tpl)
        # no IoT VLANs: policy and trunk-ap without iot (otherwise CHK071/CHK130/CHK132 on the manager)
        self.assertIn('"lan"="guest,*wan";', f["global.rsc"])
        self.assertNotIn('"iot"=', f["global.rsc"].split('"allow"')[0].split('"policy"')[1])
        self.assertIn('"trunk-ap"={"tag"="mgmt,lan,guest"}', f["profiles.rsc"])

    def test_net_other_prefix(self):
        w = w_()
        w["net"]["prefix"] = "10.1.10"
        for d in w["devices"]:
            d["ip"] = d["ip"].replace("192.168.10.", "10.1.10.")
        f = sw.generate(w, self.tpl)
        self.assertIn('"10"={"name"="MGMT";"zone"="mgmt";"net"="10.1.10.0/24"}', f["vlans.rsc"])
        self.assertIn('"managers"={"10.1.10.2"};', f["global.rsc"])

    def test_capsman_default(self):
        """With APs and no role capsman planned, the primary manager gets it (DW1.5.1); wizard.json stays as planned"""
        f = sw.generate(w_(), self.tpl)
        self.assertIn('"cm1"={"serial"="";"role"="switch,capsman,manager"', f["meta/inventory.rsc"].replace("SERIAL-CM1", ""))
        self.assertIn(':local role "switch,capsman,manager"', f["bootstrap-manager.rsc"])
        self.assertEqual(json.loads(f["wizard.json"])["devices"][2]["role"], "switch,manager")
        w = w_()
        w["devices"][1]["role"] = "switch,capsman"
        self.assertIn(':local role "switch,manager"', sw.generate(w, self.tpl)["bootstrap-manager.rsc"])
        w = w_()
        w["devices"] = [d for d in w["devices"] if d["role"] != "ap"]
        self.assertIn(':local role "switch,manager"', sw.generate(w, self.tpl)["bootstrap-manager.rsc"])

    def test_upstream_warning(self):
        w = w_()
        w["devices"][1]["state"] = "new"
        self.assertEqual([m for m, _ in sw.warnings(w)], ["WIZ108"])
        self.assertIn("**Achtung:** sw1", sw.generate(w, self.tpl)["ONBOARDING.md"])

    def test_manual_onboard(self):
        w = w_()
        w["devices"][1]["state"] = "new"
        plan = sw.generate(w, self.tpl)["ONBOARDING.md"]
        self.assertIn("$cfmOnboard manual=yes name=sw1 sw=isp-gw port=lan1", plan)
        self.assertIn("$cfmOnboard sw=sw1 port=sfp1 name=rtr1", plan)

    def test_onboard_queue(self):
        # TODO 114: queue only for new devices whose other side is adopted before, from two devices on
        w = w_()
        w["devices"][1]["state"] = "new"       # sw1 is connected to isp-gw (outside cfm): by hand
        plan = sw.generate(w, self.tpl)["ONBOARDING.md"]
        q = [x for x in plan.splitlines() if x.startswith("$cfmOnboardQueue")]
        self.assertEqual(q, ["$cfmOnboardQueue add name=rtr1 sw=sw1 port=sfp1",
                             "$cfmOnboardQueue add name=ap1 sw=cm1 port=ether2", "$cfmOnboardQueue start"])
        self.assertLess(plan.index("$cfmOnboardQueue start"), plan.index("### 4.1 "))
        csv = sw.generate(w, self.tpl)["onboarding-queue.csv"].splitlines()
        self.assertEqual(csv[0], "name;sw;port;serial;ip;role;ring;pw")
        self.assertEqual([x.split(";")[:3] for x in csv[1:]], [["rtr1", "sw1", "sfp1"], ["ap1", "cm1", "ether2"]])
        for d in w["devices"]:
            if d["name"] == "ap1":
                d["state"] = "keep"           # only rtr1 left: one device needs no queue
        f = sw.generate(w, self.tpl)
        self.assertNotIn("$cfmOnboardQueue", f["ONBOARDING.md"])
        self.assertNotIn("onboarding-queue.csv", f)

    def test_wizard_json_roundtrip(self):
        w = w_()
        f = sw.generate(w, self.tpl)
        self.assertEqual(sw.normalize(json.loads(f["wizard.json"])), w)

    def test_others_generated(self):
        w = w_()
        w["wifi"]["others"] = [{"key": "z2m", "type": "zigbee", "ch": 15, "near": "ap1 , cm1", "energy": "11=-82 26:-90.5"},
                               {"key": "ot", "type": "thread", "ch": "auto"}, {"key": "bt", "type": "bt"}]
        f = sw.generate(sw.normalize(w), self.tpl)
        self.assertIn('"others"={"z2m"={"type"="zigbee";"ch"=15;"near"="ap1,cm1";"energy"={"11"=-82;"26"=-90}};'
                      '"ot"={"type"="thread";"ch"="auto"};"bt"={"type"="bt"}}', f["wifi.rsc"])
        f = sw.generate(sw.normalize(w_()), self.tpl)
        self.assertIn('"others"={}', f["wifi.rsc"])

    def test_english(self):
        f = sw.generate(w_(lang="en"), self.tpl)
        self.assertIn("# Onboarding plan", f["ONBOARDING.md"])
        self.assertEqual(f["lang"], "en\n")


class NewSiteFrom(unittest.TestCase):
    def test_cli(self):
        with tempfile.TemporaryDirectory() as td:
            src = os.path.join(td, "w.json")
            with open(src, "w", encoding="utf-8") as fh:
                json.dump(BASE, fh)
            r = subprocess.run([sys.executable, os.path.join(HIER, "new-site.py"), "--from", src,
                                os.path.join(td, "site-test")], capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, r.stderr + r.stdout)
            for f in ("global.rsc", "hosts/cm1.rsc", "ONBOARDING.md", "wizard.json", "STAND.md"):
                self.assertTrue(os.path.exists(os.path.join(td, "site-test", f)), f)

    def test_cli_error(self):
        with tempfile.TemporaryDirectory() as td:
            src = os.path.join(td, "w.json")
            bad = copy.deepcopy(BASE)
            bad["devices"][2]["role"] = "switch"
            with open(src, "w", encoding="utf-8") as fh:
                json.dump(bad, fh)
            r = subprocess.run([sys.executable, os.path.join(HIER, "new-site.py"), "--from", src,
                                os.path.join(td, "x")], capture_output=True, text=True)
            self.assertEqual(r.returncode, 2)
            self.assertIn("manager", r.stderr)
            self.assertFalse(os.path.exists(os.path.join(td, "x")))


if __name__ == "__main__":
    unittest.main()
