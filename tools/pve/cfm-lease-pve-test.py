#!/usr/bin/env python3
"""Tests für tools/pve/cfm-lease-pve.py: net0 lesen, Name/VLAN, Sweep mit Tag, Hook, Zustand, Aufruf am Manager."""
import contextlib
import importlib.util
import io
import json
import os
import re
import tempfile
import unittest

os.environ["CFM_LANG"] = "de"  # die Tests prüfen die deutschen Texte
HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("clp", os.path.join(HERE, "cfm-lease-pve.py"))
P = importlib.util.module_from_spec(spec)
spec.loader.exec_module(P)

VM = """boot: order=scsi0
name: web_01.lab
net0: virtio=02:00:00:aa:bb:01,bridge=vmbr0,firewall=1,tag=30
tags: cfm;prod
"""
CT = """arch: amd64
hostname: db1
net0: name=eth0,bridge=vmbr1,hwaddr=02:00:00:AA:BB:02,ip=dhcp,type=veth
tags: other
"""
CT_STATIC = """hostname: fix
net0: name=eth0,bridge=vmbr0,hwaddr=02:00:00:AA:BB:03,ip=192.168.30.9/24,gw=192.168.30.1,type=veth
tags: cfm
"""


class Fake:
    # {name}: Name aus dem Aufruf (der Sweep lässt nur Antworten mit dem angefragten Namen gelten)
    def __init__(self, guests, cfgs, answer="LEASE ok vlan=30 name={name} mac=y ip=z\nRELEASE v9\nRESULT ok\n"):
        self.guests, self.cfgs, self.answer, self.calls = guests, cfgs, answer, []

    def __call__(self, cmd, inp=None):
        self.calls.append(cmd)
        if cmd[0] == "pvesh" and cmd[2] == "/cluster/resources":
            if getattr(self, "cluster_fail", False):
                return 1, "", "kaputt"
            return 0, json.dumps([{"vmid": int(v)} for k, v in self.guests + getattr(self, "elsewhere", [])]), ""
        if cmd[0] == "pvesh":
            kind = cmd[2].rsplit("/", 1)[1]
            return 0, json.dumps([{"vmid": int(v)} for k, v in self.guests if k == kind]), ""
        if cmd[0] in ("qm", "pct") and cmd[1] == "config":
            return 0, self.cfgs[cmd[2]], ""
        if cmd[0] == "pct" and cmd[1] == "set":
            return 0, "", ""
        if cmd[0] == "ssh":
            m = re.search(r"\bname=(\S+?)[\s\"]", cmd[-1])
            return 0, self.answer.replace("{name}", m.group(1) if m else "").replace("\n", "\r\n"), ""
        raise AssertionError(cmd)


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.c = dict(P.DEFAULTS, MANAGER="cfm-lease@10.0.0.2", STATE=self.d, NODE="pve1", VLAN_MAP="vmbr1=40")

    def run_main(self, fake, args, env=None):
        P.run = fake
        P.load_conf = lambda path=None: self.c
        out = io.StringIO()
        old = dict(os.environ)
        os.environ.update(env or {})
        try:
            with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
                rc = P.main(args)
        finally:
            os.environ.clear()
            os.environ.update(old)
        return rc, out.getvalue()

    def test_net_vm_und_ct(self):
        self.assertEqual(P.guest_net("qemu", P.parse_config(VM)), ("02:00:00:AA:BB:01", "vmbr0", "30", ""))
        self.assertEqual(P.guest_net("lxc", P.parse_config(CT)), ("02:00:00:AA:BB:02", "vmbr1", "", ""))
        self.assertEqual(P.guest_net("lxc", P.parse_config(CT_STATIC))[3], "192.168.30.9/24")

    def test_name(self):
        self.assertEqual(P.lease_name("web_01.lab"), "web-01-lab")
        self.assertEqual(P.lease_name("--a..b--"), "a-b")
        self.assertEqual(len(P.lease_name("x" * 80)), 63)

    def test_plan(self):
        a, _ = P.plan_guest(self.c, "qemu", "101", P.parse_config(VM))
        self.assertEqual(a, "add name=web-01-lab vlan=30 mac=02:00:00:AA:BB:01")
        a, _ = P.plan_guest(self.c, "lxc", "102", P.parse_config(CT))
        self.assertEqual(a, "add name=db1 vlan=40 mac=02:00:00:AA:BB:02")  # VLAN aus VLAN_MAP
        a, why = P.plan_guest(self.c, "lxc", "103", P.parse_config(CT_STATIC))
        self.assertIsNone(a)
        self.assertIn("feste Adresse", why)
        self.c["ACME"] = "yes"
        a, _ = P.plan_guest(dict(self.c, VLAN_MAP=""), "lxc", "102", P.parse_config(CT))
        self.assertIsNone(a)  # kein VLAN

    def test_sweep_nur_mit_tag_und_zustand(self):
        f = Fake([("qemu", "101"), ("lxc", "102"), ("lxc", "103")], {"101": VM, "102": CT, "103": CT_STATIC})
        rc, out = self.run_main(f, ["sweep"])
        self.assertEqual(rc, 0, out)
        ssh = [c for c in f.calls if c[0] == "ssh"]
        self.assertEqual(len(ssh), 1)  # 102 ohne Tag, 103 feste Adresse
        self.assertIn(':global cfmLeaseArg "add name=web-01-lab vlan=30 mac=02:00:00:AA:BB:01"; /system script run cfm-lease', ssh[0][-1])
        self.assertIn("101: RELEASE v9", out)
        self.assertIn("103: übersprungen (feste Adresse", out)
        # zweiter Lauf: Zustand bekannt -> kein Aufruf
        f.calls.clear()
        rc, out = self.run_main(f, ["sweep"])
        self.assertEqual([c for c in f.calls if c[0] == "ssh"], [])
        # net0 geändert (andere MAC) -> neuer Aufruf
        f.cfgs["101"] = VM.replace("02:00:00:aa:bb:01", "02:00:00:aa:bb:09")
        rc, out = self.run_main(f, ["sweep"])
        self.assertEqual(len([c for c in f.calls if c[0] == "ssh"]), 1)

    def test_fehler_vom_manager(self):
        f = Fake([("qemu", "101")], {"101": VM}, answer="RESULT error: name web-01-lab already taken\n")
        rc, out = self.run_main(f, ["sweep"])
        self.assertEqual(rc, 1)
        self.assertIn("101: RESULT error: name web-01-lab already taken", out)
        self.assertFalse(os.path.exists(os.path.join(self.d, "101.done")))

    def test_manager_vor_090(self):
        # Manager mit altem Stand antwortet deutsch (ERGEBNIS …) - eingetragen und Zustand gemerkt
        f = Fake([("qemu", "101")], {"101": VM}, answer="LEASE ok vlan=30 name={name} mac=y ip=z\nRELEASE v9\nERGEBNIS ok\n")
        rc, out = self.run_main(f, ["sweep"])
        self.assertEqual(rc, 0, out)
        self.assertIn("101: ERGEBNIS ok", out)
        self.assertTrue(os.path.exists(os.path.join(self.d, "101.done")))
        # Sweep: Lease am alten Manager schon weg
        os.remove(os.path.join(self.d, "101.done"))
        with open(os.path.join(self.d, "105.done"), "w") as fh:
            fh.write("add name=alt vlan=30 mac=02:00:00:AA:BB:05\n")
        f.answer = "ERGEBNIS fehler: Lease alt gibt es nicht\n"
        rc, out = self.run_main(f, ["sweep"])
        self.assertFalse(os.path.exists(os.path.join(self.d, "105.done")))

    def test_antwort_eines_anderen_aufrufs(self):
        # zwei Aufrufe zugleich: Der Manager antwortet zu einem anderen Namen -> nicht als eingetragen merken
        f = Fake([("qemu", "101")], {"101": VM}, answer="LEASE ok vlan=30 name=db-02 mac=y ip=z\nRELEASE v9\nRESULT ok\n")
        rc, out = self.run_main(f, ["sweep"])
        self.assertEqual(rc, 1, out)
        self.assertIn(P.T("TLP018", v="web-01-lab"), out)
        self.assertFalse(os.path.exists(os.path.join(self.d, "101.done")))
        # Sweep einer gelöschten Lease: "gibt es nicht" zu einem anderen Namen zählt nicht
        with open(os.path.join(self.d, "105.done"), "w") as fh:
            fh.write("add name=alt vlan=30 mac=02:00:00:AA:BB:05\n")
        f.answer = "RESULT error: lease db-02 does not exist\n"
        rc, out = self.run_main(f, ["sweep"])
        self.assertTrue(os.path.exists(os.path.join(self.d, "105.done")))

    def test_hook_setzt_tag(self):
        f = Fake([("lxc", "102")], {"102": CT})
        rc, out = self.run_main(f, ["hook"], env={"CTID": "102", "HN": "db1"})
        self.assertEqual(rc, 0, out)
        self.assertIn(["pct", "set", "102", "--tags", "other;cfm"], f.calls)
        self.assertEqual(len([c for c in f.calls if c[0] == "ssh"]), 1)
        rc, out = self.run_main(f, ["hook"])
        self.assertEqual(rc, 2)

    def test_sweep_entfernt_geloeschte(self):
        f = Fake([("qemu", "101")], {"101": VM})
        self.run_main(f, ["sweep"])
        self.assertTrue(os.path.exists(os.path.join(self.d, "101.done")))
        # 101 gelöscht, 104 auf einem anderen Knoten (migriert) -> nur 101 entfernen, mit MAC
        with open(os.path.join(self.d, "104.done"), "w") as fh:
            fh.write("add name=mig vlan=30 mac=02:00:00:AA:BB:04\n")
        f.guests, f.elsewhere = [], [("qemu", "104")]
        f.calls.clear()
        f.answer = "LEASE removed vlan=30 name=web-01-lab\nRELEASE v10\nRESULT ok\n"
        rc, out = self.run_main(f, ["sweep", "--probe"])
        self.assertIn("101: gelöscht, würde entfernen: del name=web-01-lab mac=02:00:00:AA:BB:01", out)
        self.assertEqual([c for c in f.calls if c[0] == "ssh"], [])
        rc, out = self.run_main(f, ["sweep"])
        self.assertEqual(rc, 0, out)
        ssh = [c for c in f.calls if c[0] == "ssh"]
        self.assertEqual(len(ssh), 1)
        self.assertIn(':global cfmLeaseArg "del name=web-01-lab mac=02:00:00:AA:BB:01"', ssh[0][-1])
        self.assertFalse(os.path.exists(os.path.join(self.d, "101.done")))
        self.assertTrue(os.path.exists(os.path.join(self.d, "104.done")))
        # Manager kennt die Lease nicht mehr -> Zustand trotzdem weg; pvesh kaputt -> nichts entfernen
        with open(os.path.join(self.d, "105.done"), "w") as fh:
            fh.write("add name=alt vlan=30 mac=02:00:00:AA:BB:05\n")
        f.cluster_fail = True
        f.calls.clear()
        rc, out = self.run_main(f, ["sweep"])
        self.assertEqual([c for c in f.calls if c[0] == "ssh"], [])
        f.cluster_fail = False
        f.answer = "RESULT error: lease alt does not exist\n"
        rc, out = self.run_main(f, ["sweep"])
        self.assertFalse(os.path.exists(os.path.join(self.d, "105.done")))

    def test_sweep_name_neu_vergeben(self):
        # 101 gelöscht, 106 heißt genauso (neue VM) -> Lease bleibt, nur der alte Zustand geht
        for v, mac in (("101", "01"), ("106", "06")):
            with open(os.path.join(self.d, v + ".done"), "w") as fh:
                fh.write("add name=web-01-lab vlan=30 mac=02:00:00:AA:BB:%s\n" % mac)
        f = Fake([("qemu", "106")], {"106": VM.replace("02:00:00:aa:bb:01", "02:00:00:aa:bb:06")})
        rc, out = self.run_main(f, ["sweep"])
        self.assertIn("101: gelöscht, Lease web-01-lab gehört jetzt einem anderen Gast - bleibt", out)
        self.assertEqual([c for c in f.calls if c[0] == "ssh" and "del" in c[-1]], [])
        self.assertFalse(os.path.exists(os.path.join(self.d, "101.done")))

    def test_probe(self):
        f = Fake([("qemu", "101")], {"101": VM})
        rc, out = self.run_main(f, ["sweep", "--probe"])
        self.assertIn("101: würde eintragen: add name=web-01-lab", out)
        self.assertEqual([c for c in f.calls if c[0] == "ssh"], [])


if __name__ == "__main__":
    unittest.main()
