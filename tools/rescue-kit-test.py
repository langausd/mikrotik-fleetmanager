#!/usr/bin/env python3
"""Tests for tools/rescue-kit.py: script and page from status and export, both languages, nothing secret in the kit."""
import contextlib
import importlib.util
import io
import json
import os
import pathlib
import re
import tempfile
import unittest
import unittest.mock

HERE = pathlib.Path(__file__).resolve().parent
_spec = importlib.util.spec_from_file_location("rescue_kit", HERE / "rescue-kit.py")
rk = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(rk)

K1 = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIK1"
K2 = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIK2"
# core switch: renamed port, a menu that is not terse in the middle, Winbox umlaut, bridge VLAN with an interface list,
# ports of a container, secrets that must not get into the kit
CORE = r'''# 2027-01-02 03:04:05 by RouterOS 7.25.3
/interface bridge add comment=cfm:br frame-types=admit-only-vlan-tagged name=bridge priority=0x2000 vlan-filtering=yes
/interface bridge add name=containers
/interface ethernet set [ find default-name=ether1 ] l2mtu=1596
/interface ethernet
# poe-out status: voltage_on_poe-in
set [ find default-name=ether2 ] comment="B\FCro \"Nord\"" l2mtu=1596 poe-out=forced-on
/interface ethernet set [ find default-name=sfp-sfpplus1 ] comment="Uplink \C3\BC" name=uplink
/interface ethernet set [ find default-name=ether4 ] disabled=yes
/interface vlan add comment="cfm:vlan:10 MGMT" interface=bridge name=vlan10 vlan-id=10
/interface vlan add comment="cfm:vlan:30 LAN" interface=bridge name=vlan30 vlan-id=30
/interface bonding add mode=802.3ad name=bond1 slaves=ether5,ether6
/interface wireguard add name=wg-admin private-key="GEHEIMWG="
/interface wifi security add name=main passphrase=GEHEIMWLAN
/interface bridge port add bridge=bridge comment=cfm:bp:ether1 frame-types=admit-only-vlan-tagged interface=ether1
/interface bridge port add bridge=bridge comment=cfm:bp:ether2 frame-types=admit-only-untagged-and-priority-tagged \
    interface=ether2 pvid=30
/interface bridge port add bridge=bridge comment=cfm:bp:uplink interface=uplink pvid=30
/interface bridge port add bridge=bridge comment=cfm:bp:bond1 frame-types=admit-only-vlan-tagged interface=bond1
/interface bridge port add bridge=bridge interface=veth-x pvid=30
/interface bridge port add bridge=containers interface=ether3
/interface bridge vlan add bridge=bridge comment=cfm:bv:10 tagged=bridge,ether1,uplink,bond1 vlan-ids=10
/interface bridge vlan add bridge=bridge comment=cfm:bv:30 tagged=bridge,ether1,bond1 untagged=ether2,uplink,veth-x vlan-ids=30
/interface bridge vlan add bridge=bridge comment="Reserve" tagged=bridge,TRUNK vlan-ids=201
/ip address add address=192.168.10.2/24 comment=cfm:ip:mgmt interface=vlan10 network=192.168.10.0
/ip address add address=192.168.30.3/24 comment=cfm:ip:30 interface=vlan30 network=192.168.30.0
/ip address add address=192.168.30.1 comment=cfm:vip:30 interface=vrrp30 network=192.168.30.1
/ip route add comment=cfm:rt:wan dst-address=0.0.0.0/0 gateway=192.168.30.254
/system identity set name=Core
/user ssh-keys add key="ssh-ed25519 ADMINKEY" user=admin
/user ssh-keys add key="''' + K1 + r'''" user=cfm
/user ssh-keys add key="''' + K2 + '''" user=cfm
/snmp community set [ find default=yes ] authentication-password=GEHEIMSNMP
'''
AP = '''/interface bridge add comment=cfm:br name=bridge vlan-filtering=yes
/interface vlan add comment="cfm:vlan:10 MGMT" interface=bridge name=vlan10 vlan-id=10
/interface bridge port add bridge=bridge comment=cfm:bp:ether1 frame-types=admit-only-vlan-tagged interface=ether1
/interface bridge vlan add bridge=bridge comment=cfm:bv:10 tagged=bridge,ether1 vlan-ids=10
/ip address add address=192.168.10.11/24 comment=cfm:ip:mgmt interface=vlan10 network=192.168.10.0
/ip route add comment=cfm:rt:default dst-address=0.0.0.0/0 gateway=192.168.10.1
/system identity set name=AP1
'''
CORE_ST = {"name": "Core", "model": "CRS3xx", "serial": "SN1", "mac": "02:00:00:00:00:01", "role": "switch,router,manager",
           "ros": "7.25.3 (stable)", "v": 12, "eth": ["ether1", "ether2", "ether3", "ether4", "ether5", "ether6", "uplink"],
           "nb": [["ether1", "AP1", "ether1", "m02:00:00:00:00:02", "MikroTik"], ["ether2", "", "", "m02:00:00:00:00:09", ""],
                  ["uplink", "<b>x</b>", "p1", "m02:00:00:00:00:08", ""]]}
AP_ST = {"name": "AP1", "model": "hAP", "serial": "SN2", "mac": "02:00:00:00:00:02", "role": "ap", "ros": "7.25.3 (stable)",
         "v": 12, "eth": ["ether1"], "nb": [["ether1", "Core", "ether1", "m02:00:00:00:00:01", "MikroTik"]]}


def write_state(d, more=()):
    for n, st, ex in [("core", CORE_ST, CORE), ("ap1", AP_ST, AP)] + list(more):
        os.makedirs(os.path.join(d, n))
        pathlib.Path(d, n, "status.dat").write_text(json.dumps(st), encoding="utf-8")
        if ex is not None:
            pathlib.Path(d, n, "export.rsc").write_text(ex, encoding="utf-8")


class Script(unittest.TestCase):
    def setUp(self):
        self.d = rk.Device(CORE_ST, CORE)
        self.t = self.d.script(gw="192.168.10.1", stamp="x")
        self.lines = self.t.splitlines()

    def line(self, part):
        r = [x for x in self.lines if part in x]
        self.assertEqual(len(r), 1, "%s: %r" % (part, r))
        return r[0]

    def test_words_and_text(self):
        self.assertEqual(rk.split_words(r'set [ find default-name=e1 ] comment="a \"b\" [c]" x=1'),
                         ["set", "[ find default-name=e1 ]", r'comment="a \"b\" [c]"', "x=1"])
        self.assertEqual(rk.plain(r'"B\FCro \"Nord\""'), 'Büro "Nord"')
        self.assertEqual(rk.plain(r'"Uplink \C3\BC"'), "Uplink ü")

    def test_ports_and_names(self):
        self.assertIn("name=uplink", self.line("default-name=sfp-sfpplus1"))
        self.assertIn("poe-out=forced-on", self.line("default-name=ether2"))      # from the part that is not terse
        self.assertIn("disabled=yes", self.line("default-name=ether4"))
        self.assertNotIn("l2mtu", self.t)
        self.assertNotIn("default-name=ether1 ", self.t)                          # nothing to set there
        self.assertIn("pvid=30", self.line("bp:ether2"))                          # continued line of the export
        self.assertIn("/interface/bonding/add mode=802.3ad name=bond1", self.t)

    def test_bridge(self):
        add = self.line("/interface/bridge/add")
        self.assertIn("comment=cfm:br", add)
        self.assertNotIn("vlan-filtering", add)
        i = {k: next(n for n, x in enumerate(self.lines) if k in x) for k in
             ("vlan-filtering=yes", "/interface/bridge/vlan/add", "/interface/bridge/port/add", "/ip/address/add", "name=uplink")}
        self.assertLess(i["name=uplink"], i["/interface/bridge/port/add"])
        self.assertLess(i["/interface/bridge/vlan/add"], i["vlan-filtering=yes"])
        self.assertLess(i["vlan-filtering=yes"], i["/ip/address/add"])
        self.assertIn('untagged="ether2,uplink"', self.line("cfm:bv:30"))
        self.assertNotIn("containers", self.t)
        self.assertNotIn("vlan-ids=201", self.t)
        self.assertEqual(self.d.left_out, ["TRUNK", "veth-x"])

    def test_management(self):
        self.assertIn("address=192.168.10.2/24", self.line("/ip/address/add"))
        self.assertEqual(self.t.count("/interface/vlan/add"), 1)
        self.assertIn("gateway=192.168.10.1", self.line("/ip/route/add"))         # a router has none of its own here
        self.assertNotIn("/ip/route/add", self.d.script(gw="192.168.10.2"))       # it is the gateway itself
        self.assertEqual([k in self.t for k in (K1, K2, "ADMINKEY")], [True, True, False])
        self.assertIn(K1, rk.Device(AP_ST, AP).script(keys=['"%s"' % K1]))        # keys of another device

    def test_lines_stand_alone(self):
        """Every line is a complete command: importable and pasted line by line"""
        for x in self.lines:
            bare = re.sub(r'"(?:\\.|[^"\\])*"', '""', x)
            if not x.startswith("#"):
                self.assertRegex(x, r"^[:/]")
                for a, b in ("{}", "[]", "()"):
                    self.assertEqual(bare.count(a), bare.count(b), x)
            self.assertTrue(x.isascii(), x)

    def test_nothing_secret(self):
        self.assertNotIn("GEHEIM", self.t)
        self.assertNotIn("password=\"", self.t)
        self.assertNotIn("wg-admin", self.t)

    def test_port_table(self):
        r = {x[0]: x[1:] for x in self.d.port_table()}
        self.assertEqual(r["ether1"], ("", ["AP1 (ether1)"], "", [10, 30], "trunk"))
        self.assertEqual(r["ether2"][0], 'Büro "Nord"')
        self.assertEqual(r["ether2"][1:], (["02:00:00:00:00:09"], "30", [], "access"))
        self.assertEqual(r["uplink"][2:], ("30", [10], "hybrid"))
        self.assertEqual((r["ether3"][4], r["ether4"][4], r["ether5"][0]), ("none", "off", "→ bond1"))


class Kit(unittest.TestCase):
    def run_main(self, *args):
        o, e = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(o), contextlib.redirect_stderr(e):
            rc = rk.main(list(args))
        return rc, o.getvalue(), e.getvalue()

    def test_kit_both_languages(self):
        for lang, word in (("de", "Geräte"), ("en", "Devices")):
            with self.subTest(lang=lang), tempfile.TemporaryDirectory() as t:
                st, out = os.path.join(t, "state"), os.path.join(t, "kit")
                write_state(st, [("neu", {"name": "neu"}, None)])
                rc, o, _e = self.run_main("--state", st, "--out", out, "--lang", lang, "--title", "Lab & Co")
                self.assertEqual(rc, 1)                                           # neu has no export yet
                self.assertIn("neu", o)
                self.assertEqual(sorted(os.listdir(out)), ["ap1.rsc", "core.rsc", "index.html"])
                h = pathlib.Path(out, "index.html").read_text(encoding="utf-8")
                self.assertTrue("<title>Lab &amp; Co</title>" in h, "missing in index.html")
                self.assertTrue(word in h, "missing in index.html")
                self.assertFalse("TRK0" in h)
                self.assertIsNone(re.search(r"GEHEIM|<b>x</b>|https?://", h))            # offline, nothing foreign as HTML
                self.assertLess(h.index('id="ap1"'), h.index('id="core"'))        # same number of links: by name
                self.assertTrue("<td>192.168.30.0/24</td><td>192.168.30.1</td>" in h, "missing in index.html")
                self.assertTrue("<td>192.168.10.0/24</td><td>192.168.10.1</td>" in h, "missing in index.html")
                self.assertTrue("mac.SN1" in h, "missing in index.html")
                self.assertEqual(h.count("vault/"), 3)                            # only at the manager
                self.assertTrue('load name="cfm/vault/Core-vault.backup"' in h, "missing in index.html")
                self.assertEqual(sorted(re.findall(r'data-t="(c\d+)"', h)), sorted(re.findall(r'<pre id="(c\d+)"', h)))

    def test_netinstall(self):
        """Command with the packages of the device, nothing for CHR or for names that do not belong into a shell"""
        def cmd(**kv):
            return rk.netinstall_cmd(rk.Device(dict(CORE_ST, **dict({"arch": "arm64", "pkgs": ["wifi-qcom", "routeros"]}, **kv)), CORE))
        self.assertEqual(cmd(), "sudo ./netinstall-cli -a 192.168.88.3 -v -e routeros-7.25.3-arm64.npk wifi-qcom-7.25.3-arm64.npk")
        self.assertTrue(cmd(arch="x86_64", ros="7.26rc4 (testing)", pkgs=["routeros"]).endswith(" -e routeros-7.26rc4.npk"))
        self.assertEqual([cmd(model="CHR QEMU"), cmd(pkgs=[]), cmd(pkgs="routeros"), cmd(pkgs=["x;reboot"]), cmd(arch="a b"),
                          cmd(ros="7.25$(id)"), rk.netinstall_cmd(rk.Device(CORE_ST, CORE))], [""] * 7)
        d = rk.Device(CORE_ST, CORE)
        self.assertEqual(rk.copy_cmds(d, "cfm", "netadmin")[0], "scp -r netadmin@192.168.10.2:cfm .")
        self.assertTrue(rk.copy_cmds(d, "cfm", "")[1].endswith(" cfm admin@192.168.88.1:"))
        self.assertTrue(rk.copy_cmds(d, "flash/cfm", "")[0].endswith(":flash/cfm ."))
        self.assertTrue(rk.copy_cmds(d, "flash/cfm", "")[1].endswith(" cfm admin@192.168.88.1:flash/"))

    def test_netinstall_on_the_page(self):
        for lang in ("de", "en"):
            with self.subTest(lang=lang), tempfile.TemporaryDirectory() as t:
                st, out, hw = os.path.join(t, "state"), os.path.join(t, "kit"), {"arch": "arm64", "pkgs": ["routeros"]}
                write_state(st)
                for n, x in (("core", CORE_ST), ("ap1", AP_ST)):
                    pathlib.Path(st, n, "status.dat").write_text(json.dumps(dict(x, **hw)), encoding="utf-8")
                self.assertEqual(self.run_main("--state", st, "--out", out, "--lang", lang)[0], 0)
                h = pathlib.Path(out, "index.html").read_text(encoding="utf-8")
                self.assertEqual(h.count("netinstall-cli -a"), 2)
                self.assertEqual((h.count(">scp -r "), h.count("address=192.168.88.1/24")), (2, 1))          # only the manager
                self.assertGreater(h.index(">scp -r "), h.index('load name="cfm/vault/Core-vault.backup"'))
                self.assertIsNone(re.search(r"GEHEIM|TRK0|https?://", h))
                self.assertEqual(sorted(re.findall(r'data-t="(c\d+)"', h)), sorted(re.findall(r'<pre id="(c\d+)"', h)))

    def test_order_by_links(self):
        with tempfile.TemporaryDirectory() as t:
            st = os.path.join(t, "state")
            two = dict(AP_ST, name="AP0", serial="SN3")
            write_state(st, [("ap0", two, AP)])
            core = json.loads(pathlib.Path(st, "core", "status.dat").read_text())
            core["nb"].append(["ether5", "AP0", "ether1", "m0", ""])
            pathlib.Path(st, "core", "status.dat").write_text(json.dumps(core))
            devs, bad = rk.load(st)
            rk.build(devs, os.path.join(t, "kit"), "x", "x", "en")
            self.assertEqual(([d.name for d in devs], bad), (["Core", "AP0", "AP1"], []))

    def test_errors(self):
        with tempfile.TemporaryDirectory() as t:
            self.assertEqual(self.run_main("--state", t, "--out", t)[0], 2)
            with self.assertRaises(SystemExit), contextlib.redirect_stderr(io.StringIO()):
                rk.main(["--out", t])

    def test_to_devices(self):
        """Folder flash decides about the path; what comes back is compared"""
        with tempfile.TemporaryDirectory() as t:
            st, out = os.path.join(t, "state"), os.path.join(t, "kit")
            write_state(st)
            store, calls = {}, []

            def fake(dest, port, batch):
                calls.append(dest)
                if batch.startswith("ls"):
                    return 0, ("flash\n" if dest.endswith(".2") else "cfm\nskins\n"), ""
                put, get = batch.splitlines()
                store[put.split()[2]] = pathlib.Path(put.split()[1]).read_bytes()
                pathlib.Path(get.split()[2]).write_bytes(store[get.split()[1]] + (b"x" if dest == "root@192.168.10.11" else b""))
                return 0, "", ""
            with unittest.mock.patch.object(rk, "sftp", fake):
                rc, o, _e = self.run_main("--state", st, "--out", out, "--to-devices", "--device-user", "adm", "--lang", "en")
                self.assertEqual(rc, 0, o)
                self.assertEqual(sorted(store), ["cfm/rescue.rsc", "flash/cfm/rescue.rsc"])
                self.assertEqual(set(calls), {"adm@192.168.10.2", "adm@192.168.10.11"})
                h = pathlib.Path(out, "index.html").read_text(encoding="utf-8")
                self.assertTrue("<p><code>/import flash/cfm/rescue.rsc</code></p>" in h, "missing in index.html")
                self.assertEqual(store["flash/cfm/rescue.rsc"], pathlib.Path(out, "core.rsc").read_bytes())
                rc, o, _e = self.run_main("--state", st, "--out", out, "--to-devices", "--device-user", "root", "--lang", "en")
                self.assertEqual(rc, 1)
                self.assertRegex(o, r"AP1: script not on the device")

    def test_fetch(self):
        with tempfile.TemporaryDirectory() as t:
            batches = []

            def fake(dest, port, batch):
                batches.append(batch)
                return 0, "cfm/state/core\ncfm/state/ap1\ncfm/state/netbox.json\ncfm/state/topology.md\n", ""
            with unittest.mock.patch.object(rk, "sftp", fake):
                rk.fetch("a@b", 22, "cfm", t)
            self.assertEqual((sorted(os.listdir(t)), sorted(os.listdir(t + "/state"))), (["keys", "state"], ["ap1", "core"]))
            self.assertEqual(batches[1].count("-get "), 6)

    def test_keys_from_pem(self):
        """RouterOS 7.24 has no SSH keys in the export: meta/keys/ next to state/, otherwise a warning"""
        with tempfile.TemporaryDirectory() as t:
            st, out = os.path.join(t, "state"), os.path.join(t, "kit")
            write_state(st)
            p = pathlib.Path(st, "core", "export.rsc")
            p.write_text("\n".join(x for x in CORE.splitlines() if "ssh-keys" not in x))
            rc, o, _e = self.run_main("--state", st, "--out", out, "--lang", "en")
            self.assertEqual(rc, 1)
            self.assertIn("No keys of the managers", o)
            os.makedirs(os.path.join(t, "meta", "keys"))
            pathlib.Path(t, "meta", "keys", "core.pem").write_text(
                "-----BEGIN PUBLIC KEY-----\nMCowBQYDK2VwAyEASXSxozWOLXCAVAeeTtLLI14TP3t1RvaC70ERNsVxgro=\n-----END PUBLIC KEY-----\n")
            self.assertEqual(self.run_main("--state", st, "--out", out, "--lang", "en")[0], 0)
            for n in ("core", "ap1"):
                self.assertIn('key="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEl0saM1ji1wgFQHnk7SyyNeEz97dUb2gu9BETbFcYK6"',
                              pathlib.Path(out, n + ".rsc").read_text())


if __name__ == "__main__":
    unittest.main()
