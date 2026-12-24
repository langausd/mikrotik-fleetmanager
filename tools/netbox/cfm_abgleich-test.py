#!/usr/bin/env python3
"""Tests für tools/netbox/cfm_abgleich.py (Custom Script): Die Abbildung der NetBox-Objekte (ORM) ergibt denselben Plan
wie der REST-Weg von netbox-compare.py. Dafür wird eine NetBox im Speicher (aus netbox-import-test.py) per Start-Import
gefüllt und einmal über REST, einmal als Objekte mit den ORM-Attributen gelesen."""
import importlib.util
import ipaddress
import os
import sys
import unittest
from types import SimpleNamespace as NS

HERE = os.path.dirname(os.path.abspath(__file__))
os.environ["CFM_LANG"] = "de"  # die Tests prüfen die deutschen Texte (englisch: eigener Test)
TOOLS = os.path.dirname(HERE)


def _load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


sys.path.insert(0, TOOLS)
cs = _load("cfm_abgleich", os.path.join(HERE, "cfm_abgleich.py"))
it = _load("nbimporttest", os.path.join(TOOLS, "netbox-import-test.py"))
ab = it.ab


class Menge(list):
    def all(self):
        return self


def objekte(nb, rk="role"):
    """MemNB-Inhalt -> Objekte mit den Attributen der NetBox-Modelle"""
    vl = {i: NS(vid=o["vid"], name=o["name"]) for i, o in nb._all("ipam/vlans").items()}
    types = {i: NS(model=o["model"], part_number=o.get("part_number", "")) for i, o in nb._all("dcim/device-types").items()}
    roles = {i: NS(name=o["name"]) for i, o in nb._all("dcim/device-roles").items()}
    ips = {}
    devs = {}
    for i, o in nb._all("dcim/devices").items():
        d = NS(name=o["name"], serial=o.get("serial", ""), device_type=types[o["device_type"]], status=o["status"],
               custom_field_data=o.get("custom_fields") or {}, primary_ip4=None)
        setattr(d, rk, roles[o.get("role") or o.get("device_role")])
        devs[i] = d
    ifs = {}
    for i, o in nb._all("dcim/interfaces").items():
        ifs[i] = NS(pk=i, name=o["name"], device=devs[o["device"]], type=o["type"], enabled=o.get("enabled", True),
                    mode=o.get("mode") or "", untagged_vlan=vl.get(o.get("untagged_vlan")),
                    tagged_vlans=Menge(vl[x] for x in o.get("tagged_vlans") or []),
                    custom_field_data=o.get("custom_fields") or {}, cable=o.get("cable"), link_peers=[], lag=None,
                    mac_address=o.get("mac_address"))
    for i, o in nb._all("dcim/interfaces").items():
        if o.get("lag"):
            ifs[i].lag = ifs[o["lag"]]
    for c in nb._all("dcim/cables").values():
        a, b = c["a_terminations"][0]["object_id"], c["b_terminations"][0]["object_id"]
        ifs[a].link_peers = [ifs[b]]
        ifs[b].link_peers = [ifs[a]]
    for i, o in nb._all("ipam/ip-addresses").items():
        ips[i] = NS(pk=i, address=o["address"], dns_name=o.get("dns_name", ""), role=o.get("role") or "",
                    assigned_object=ifs.get(o.get("assigned_object_id")))
    for i, o in nb._all("dcim/devices").items():
        if o.get("primary_ip4"):
            devs[i].primary_ip4 = ips[o["primary_ip4"]]
    prefixes = [NS(prefix=o["prefix"], vlan=vl.get(o.get("vlan"))) for o in nb._all("ipam/prefixes").values()]
    # wie plan_from_orm: Adressen in den Prefixen der Site plus die an Interfaces
    sel = []
    for p in prefixes:
        net = ipaddress.ip_network(p.prefix)
        sel += [a for a in ips.values() if ipaddress.ip_address(a.address.split("/")[0]) in net]
    sel += [a for a in ips.values() if a.assigned_object is not None]
    terms = [NS(tunnel=NS(name=nb.obj("vpn/tunnels", o["tunnel"])["name"]), termination=ifs[o["termination_id"]])
             for o in nb._all("vpn/tunnel-terminations").values()]
    return list(devs.values()), list(ifs.values()), list(vl.values()), prefixes, sel, terms


class OrmTest(unittest.TestCase):
    def setUp(self):
        t = it.ImportTest("test_rundlauf")
        t.setUp()
        self.soll, self.ist, self.plan = t.soll, t.ist, t.plan
        self.t = t

    def test_kabel_an_patchfeld(self):
        # TODO 112: Front-/Rear-Port als Kabelende wie im REST-Weg ("frontport Patch:1"), kein Kabel zum Interface
        nb = it.MemNB()
        self.t.importiere(nb)
        devs, ifs, *rest = objekte(nb)
        fp = NS(name="1", device=NS(name="Patch"), _meta=NS(model_name="frontport"))
        ifs[0].cable, ifs[0].link_peers = 1, [fp]
        plan = cs.plan_aus_objekten("s1", devs, ifs, *rest)
        self.assertIn([ifs[0].device.name, ifs[0].name, "frontport Patch:1"], plan["cable_ends"])
        self.assertFalse(any("Patch" in c for c in plan["cables"]))

    def test_orm_gleich_rest(self):
        nb = it.MemNB()
        self.t.importiere(nb)
        i1 = next(iter(nb._all("dcim/interfaces")))
        nb.patch("dcim/interfaces", i1, {"mac_address": "02:00:00:00:00:4a"})   # TODO 112: MAC im Plan, beide Wege
        rest = ab.plan_from_netbox(nb, "s1")
        orm = cs.plan_aus_objekten("s1", *objekte(nb))
        for k in ("devices", "interfaces", "vlans", "prefixes", "tunnels"):
            self.assertEqual(orm[k], rest[k], k)
        self.assertEqual(sorted(map(sorted, orm["cables"])), sorted(map(sorted, rest["cables"])))
        key = lambda x: x["addr"]  # noqa: E731
        self.assertEqual(sorted(orm["ips"], key=key), sorted(rest["ips"], key=key))
        self.assertEqual([x for x in ab.abgleich(orm, self.soll, self.ist) if x["kind"] == "deviation"], [])

    def test_ist_job_wie_rest(self):
        """cfm-Ist (DT2.8): dieselben Änderungen wie netbox-import.py --live über REST, danach nichts mehr"""
        nb = it.MemNB()
        self.t.importiere(nb)
        self.ist["sw1"]["status"].update({"ros": "7.25.2", "seen": 1795000000})
        sw1 = next(d for d in nb._all("dcim/devices").values() if d["name"] == "sw1")
        nb.patch("dcim/devices", sw1["id"], {"serial": "HANDPLAN"})

        def devs():
            r = {}
            for d in nb._all("dcim/devices").values():
                ifs = {i["name"]: (i.get("custom_fields") or {}).get("cfm_live_neighbor")
                       for i in nb._all("dcim/interfaces").values() if i.get("device") == d["id"]}
                r[d["name"]] = {"cf": dict(d.get("custom_fields") or {}), "serial": d.get("serial") or "", "ifs": ifs}
            return r
        ch, hin = cs.ist_aenderungen(devs(), it.imp.ist_soll(self.ist))
        self.assertIn("Gerät sw1: Seriennummer in NetBox HANDPLAN, am Gerät BBB222 (Plan bleibt)", hin)
        dev = {c[1]: c for c in ch if c[0] == "dev"}
        self.assertEqual(dev["sw1"][2], {"cfm_live_ros": "7.25.2", "cfm_live_seen": "2026-11-18 11:06 UTC"})
        self.assertIsNone(dev["sw1"][3])  # abweichende Seriennummer nur gemeldet
        self.assertIn(("if", "sw1", "uplink", "rtr1:ether1"), ch)
        # REST-Weg schreibt dasselbe -> danach meldet auch der Job nichts mehr
        out = it.io.StringIO()
        it.imp.ist_update(it.imp.Importer(nb, "s1", True, out=out), self.ist)
        self.assertEqual(cs.ist_aenderungen(devs(), it.imp.ist_soll(self.ist))[0], [])

    def test_netbox_37_device_role_ohne_vpn(self):
        nb = it.MemNB("3.7.8")
        self.t.importiere(nb)
        d, i, v, p, a, _ = objekte(nb, rk="device_role")
        orm = cs.plan_aus_objekten("s1", d, i, v, p, a, None)
        self.assertEqual(orm["devices"]["rtr1"]["nbrole"], "Router")
        self.assertIsNone(orm["tunnels"])


if __name__ == "__main__":
    unittest.main()
