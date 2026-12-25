#!/usr/bin/env python3
"""Tests for tools/feature-module.py: which feature modules (DG4.6) a site needs."""
import importlib.util
import os
import pathlib
import shutil
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
_spec = importlib.util.spec_from_file_location("feature_module", pathlib.Path(__file__).with_name("feature-module.py"))
fm = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(fm)


class Bedarf(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        # Template: no feature in use
        for f in ("global.rsc", "vlans.rsc", "wifi.rsc", "wireguard.rsc", "dns.rsc", "mlag.rsc"):
            shutil.copy(ROOT / "cfm/work" / f, self.d)
        os.makedirs(os.path.join(self.d, "hosts"))
        shutil.copy(ROOT / "cfm/work/hosts/sw1.rsc", os.path.join(self.d, "hosts"))

    def tearDown(self):
        shutil.rmtree(self.d)

    def schreiben(self, name, text):
        with open(os.path.join(self.d, name), "w", encoding="utf-8") as fh:
            fh.write(text)

    def anhaengen(self, name, text):
        with open(os.path.join(self.d, name), "a", encoding="utf-8") as fh:
            fh.write(text)

    def genutzt(self, alle=False):
        return sorted(m for m, (ja, _) in fm.bedarf(self.d).items() if ja and (alle or m != "capsman.reprov"))

    def test_vorlage_nutzt_nichts(self):
        # only cfm-reprov, which every CAPsMAN gets
        self.assertEqual(self.genutzt(alle=True), ["capsman.reprov"])
        # every rule belongs to a module of the template, every module of the template has a rule
        self.assertEqual(sorted(fm.bedarf(self.d)), fm.module(ROOT / "cfm/work/lib"))

    def test_snmp(self):
        self.schreiben("global.rsc", ':global cfmG {"snmp"={"from"={"192.168.10.5"}}}\n')
        self.assertEqual(self.genutzt(), ["base.snmp"])
        self.schreiben("global.rsc", ':global cfmG {"snmp"=({})}\n# "snmp"={"from"={"x"}}\n')
        self.assertEqual(self.genutzt(), [])
        # set with :set: value unknown -> needed
        self.schreiben("global.rsc", ':global cfmG {"snmp"={}}\n:set ($cfmG->"snmp") $x\n')
        self.assertEqual(self.genutzt(), ["base.snmp"])

    def test_iso_und_limit(self):
        self.anhaengen("vlans.rsc", ':set ($cfmVlans->"30"->"isolate") "yes"\n')
        # cfm-fallback adds to cfm-iso after connecting (DW1.12)
        self.assertEqual(self.genutzt(), ["ap.fbwatch", "base.iso"])
        self.schreiben("vlans.rsc", ':global cfmVlans {"30"={"isolate"="no";"limit"=""};"40"={"limitClient"="10M/2M"}}\n')
        self.assertEqual(self.genutzt(), ["router.limit"])

    def test_ipv6(self):
        # DR5.1: a VLAN with ipv6 (yes or subnet ID) needs router.ipv6, "no" does not
        self.anhaengen("vlans.rsc", ':set ($cfmVlans->"20"->"ipv6") "yes"\n')
        self.assertEqual(self.genutzt(), ["router.ipv6"])
        self.schreiben("vlans.rsc", ':global cfmVlans {"20"={"ipv6"="no"};"30"={"name"="IOT"}}\n# "ipv6"="yes"\n')
        self.assertEqual(self.genutzt(), [])
        self.schreiben("vlans.rsc", ':global cfmVlans {"20"={"ipv6"="a1"}}\n')
        self.assertEqual(self.genutzt(), ["router.ipv6"])

    def test_sshkeys(self):
        self.schreiben("authorized_keys.alice", "ssh-ed25519 AAAA x\n")
        self.schreiben("authorized_keys.bob~", "")
        self.assertEqual(self.genutzt(), ["base.sshkeys"])

    def test_wireguard(self):
        self.schreiben("wireguard.rsc", ':global cfmWg {"net"="10.9.0.0/24";"peers"={"laptop"={"addr"=2;"pubkey"="x"}}}\n')
        self.assertEqual(self.genutzt(), ["router.wg"])

    def test_standortkopplung_und_ddns(self):
        # sites (DR4.3) without peers: only router.site
        self.schreiben("wireguard.rsc", ':global cfmWg {"listenPort"=13231;"net"="10.9.0.0/24";"peers"={};"sites"={"b"={"pubkey"="x";"nets"={"192.168.99.0/24"}}}}\n')
        self.assertEqual(self.genutzt(), ["router.site"])
        # plus self.ddns.type (DR4.4)
        self.schreiben("wireguard.rsc", ':global cfmWg {"peers"={};"self"={"ddns"={"type"="dyndns2";"url"="https://x/nic/update";"name"="a.example"}};"sites"={}}\n')
        self.assertEqual(self.genutzt(), ["router.ddns"])
        # leerer type: nichts
        self.schreiben("wireguard.rsc", ':global cfmWg {"peers"={};"self"={"ddns"={"type"=""}};"sites"={}}\n')
        self.assertEqual(self.genutzt(), [])

    def test_dns(self):
        self.schreiben("dns.rsc", ':global cfmDns {"adlists"={"https://x/hosts"}}\n')
        self.assertEqual(self.genutzt(), ["router.dns"])
        self.schreiben("dns.rsc", ':global cfmDns {"self"={"zones"={"lan"}}}\n')
        self.assertEqual(self.genutzt(), ["router.dns", "router.dnsreq"])
        self.schreiben("dns.rsc", "# leer\n:global cfmDns ({})\n")
        self.assertEqual(self.genutzt(), [])
        # own entries (DN3.3): module of the role base, router.dns because of the non-empty cfmDns
        self.schreiben("dns.rsc", ':global cfmDns {"records"={"nas"="192.168.10.5";"wiki"="nas"}}\n')
        self.assertEqual(self.genutzt(), ["base.dnsrec", "router.dns"])
        self.schreiben("dns.rsc", ':global cfmDns {"records"=({});"cache"="8M"}\n')
        self.assertEqual(self.genutzt(), ["router.dns"])

    def test_bonds(self):
        self.schreiben("hosts/srv1.rsc", ':global cfmHost {"bonds"={"bond1"={"slaves"="ether2,ether3"}}}\n')
        self.assertEqual(self.genutzt(), ["base.bond"])
        os.remove(os.path.join(self.d, "hosts/srv1.rsc"))
        self.schreiben("mlag.rsc", ':global cfmMlag {"p1"={"nodes"={"sw1";"sw2"}}}\n')
        self.assertEqual(self.genutzt(), ["base.bond"])

    def test_portswitch(self):
        self.schreiben("hosts/ap1.rsc", ':global cfmHost {"ports"={"ether5"="hybrid:20"};'
                       '"portSwitch"={"dock"={"port"="ether5";"alt"="access:40"}}}\n')
        self.assertEqual(self.genutzt(), ["base.portsw"])

    def test_schaltbare_ssid(self):
        self.anhaengen("wifi.rsc", ':set ($cfmWifi->"ssids"->"guest"->"switch") "off"\n')
        self.assertEqual(self.genutzt(), ["capsman.ssid", "capsman.ssidcheck"])
        self.schreiben("wifi.rsc", ':global cfmWifi {"ssids"={"guest"={"ssid"="Gast";"switch"=""}}}\n')
        self.assertEqual(self.genutzt(), [])

    def test_fallback(self):
        # fallback on an SSID: body of cfm-fallback on the APs (DW1.12)
        self.anhaengen("wifi.rsc", ':set ($cfmWifi->"ssids"->"guest"->"fallback") "yes"\n')
        self.assertEqual(self.genutzt(), ["ap.fbwatch"])
        self.schreiben("wifi.rsc", ':global cfmWifi {"ssids"={"guest"={"ssid"="Gast";"fallback"="no"}}}\n')
        self.assertEqual(self.genutzt(), [])

    def test_ausgabe(self):
        lib = tempfile.mkdtemp()
        try:
            for f in ("base.snmp.rsc", "base.neu.rsc", "lib.rsc", "mgr-core.rsc"):
                open(os.path.join(lib, f), "w").close()
            self.schreiben("global.rsc", ':global cfmG {"snmp"={"from"={"x"}}}\n')
            # without a rule (base.neu) always needed; lib.rsc and mgr-* are not feature modules
            self.assertEqual(fm.module(lib), ["base.neu", "base.snmp"])
            self.assertEqual([m for m in fm.module(lib) if not fm.bedarf(self.d).get(m, (True,))[0]], [])
        finally:
            shutil.rmtree(lib)


if __name__ == "__main__":
    unittest.main()
