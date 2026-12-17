#!/usr/bin/env python3
"""Tests für tools/netbox-import.py: Plan aus cfm, Import in eine NetBox im Speicher, Rundlauf über den Abgleich."""
import contextlib
import copy
import importlib.util
import io
import ipaddress
import os
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
os.environ["CFM_LANG"] = "de"  # die Tests prüfen die deutschen Texte (englisch: eigener Test)


def _load(name, fn):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, fn))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


imp = _load("nbimport", "netbox-import.py")
ab = imp.ab
T = _load("nbabtest", "netbox-compare-test.py")


class MemNB:
    """NetBox im Speicher: POST/PATCH speichern flach, GET liefert verschachtelt wie die REST-API."""

    def __init__(self, version="4.6.4"):
        self.version = version
        self.db = {}
        self.nid = 0
        self.posts = []

    def status(self):
        return {"netbox-version": self.version}

    def _all(self, path):
        return self.db.setdefault(path, {})

    def obj(self, path, oid):
        return self._all(path).get(oid)

    def post(self, path, data):
        self.nid += 1
        o = copy.deepcopy(data)
        o["id"] = self.nid
        self._all(path)[self.nid] = o
        self.posts.append((path, data))
        if path == "dcim/cables":
            for side in ("a_terminations", "b_terminations"):
                for t in o[side]:
                    self.obj("dcim/interfaces", t["object_id"])["cable"] = self.nid
        return self.render(path, o)

    def patch(self, path, oid, data):
        o = self._all(path)[oid]
        if path == "extras/custom-fields" and data.get("name", o["name"]) != o["name"]:
            # NetBox (Signal handle_cf_renamed) benennt die Werte an allen Objekten mit um
            for objs in self.db.values():
                for x in objs.values():
                    cf = x.get("custom_fields")
                    if isinstance(cf, dict) and o["name"] in cf:
                        cf[data["name"]] = cf.pop(o["name"])
        for k, v in data.items():
            if k == "custom_fields":
                o.setdefault("custom_fields", {}).update(v)
            else:
                o[k] = v
        return self.render(path, o)

    # --- Darstellung wie die API ---
    def _dev_of_if(self, iid):
        i = self.obj("dcim/interfaces", iid)
        return self.obj("dcim/devices", i["device"]) if i else None

    def _ifref(self, iid):
        i = self.obj("dcim/interfaces", iid)
        return {"id": iid, "name": i["name"], "device": {"name": self.obj("dcim/devices", i["device"])["name"]}}

    def render(self, path, o):
        r = copy.deepcopy(o)
        val = lambda x: {"value": x} if x else None  # noqa: E731
        if path == "dcim/devices":
            dt = self.obj("dcim/device-types", o["device_type"])
            r["device_type"] = {"model": dt["model"], "part_number": dt.get("part_number", "")}
            rk = "role" if "role" in o else "device_role"
            r[rk] = {"name": self.obj("dcim/device-roles", o[rk])["name"]}
            r["status"] = val(o.get("status"))
            pi = o.get("primary_ip4")
            r["primary_ip4"] = {"address": self.obj("ipam/ip-addresses", pi)["address"]} if pi else None
            r.setdefault("custom_fields", {})
        elif path == "dcim/interfaces":
            r["device"] = {"name": self.obj("dcim/devices", o["device"])["name"]}
            r["type"] = val(o["type"])
            r["mode"] = val(o.get("mode"))
            uv = o.get("untagged_vlan")
            r["untagged_vlan"] = {"vid": self.obj("ipam/vlans", uv)["vid"]} if uv else None
            r["tagged_vlans"] = [{"vid": self.obj("ipam/vlans", x)["vid"]} for x in o.get("tagged_vlans") or []]
            r["lag"] = {"name": self.obj("dcim/interfaces", o["lag"])["name"]} if o.get("lag") else None
            r.setdefault("custom_fields", {})
            r.setdefault("enabled", True)
        elif path == "dcim/cables":
            for side in ("a_terminations", "b_terminations"):
                r[side] = [{"object_type": "dcim.interface", "object": self._ifref(t["object_id"])} for t in o[side]]
        elif path == "ipam/prefixes":
            r["vlan"] = {"vid": self.obj("ipam/vlans", o["vlan"])["vid"]} if o.get("vlan") else None
            r["vrf"] = {"id": o["vrf"]} if o.get("vrf") else None
            if o.get("scope_id"):
                r["scope"] = {"id": o["scope_id"]}
            elif o.get("site"):
                r["site"] = {"id": o["site"]}
        elif path == "ipam/ip-addresses":
            r["role"] = val(o.get("role"))
            r["vrf"] = {"id": o["vrf"]} if o.get("vrf") else None
            if o.get("assigned_object_id"):
                r["assigned_object"] = self._ifref(o["assigned_object_id"])
        elif path == "vpn/tunnel-terminations":
            r["tunnel"] = {"name": self.obj("vpn/tunnels", o["tunnel"])["name"]}
            r["termination"] = self._ifref(o["termination_id"])
        return r

    def _site_of(self, path, o):
        if path == "dcim/devices":
            return o["site"]
        if path == "dcim/interfaces":
            return self.obj("dcim/devices", o["device"])["site"]
        if path == "dcim/cables":
            return self._dev_of_if(o["a_terminations"][0]["object_id"])["site"]
        if path == "ipam/prefixes":
            return o.get("scope_id") or o.get("site")
        return o.get("site")

    def _match(self, path, o, k, v):
        vs = v if isinstance(v, list) else [v]
        if k == "site_id":
            return self._site_of(path, o) in vs
        if k == "device_id":
            if path == "dcim/interfaces":
                return o["device"] in vs
            if path == "ipam/ip-addresses":
                i = o.get("assigned_object_id")
                return bool(i) and self.obj("dcim/interfaces", i)["device"] in vs
            if path == "vpn/tunnel-terminations":
                return self.obj("dcim/interfaces", o["termination_id"])["device"] in vs
        if k == "group_id":
            return o.get("group") in vs
        if k == "vrf_id":   # "null" = globale Tabelle (REST)
            return o.get("vrf") is None if vs == ["null"] else o.get("vrf") in vs
        if k == "tunnel_id":
            return o.get("tunnel") in vs
        if k == "address":
            return ab._host(o["address"]) in vs
        if k == "parent":
            return ipaddress.ip_address(ab._host(o["address"])) in ipaddress.ip_network(vs[0], strict=False)
        if k.endswith("_id") and k not in o:
            return o.get(k[:-3]) in vs
        return o.get(k) in vs

    def get(self, path, **f):
        out = []
        for o in self._all(path).values():
            if all(self._match(path, o, k, v) for k, v in f.items() if v is not None):
                out.append(self.render(path, o))
        return out


def stille(fn, *a, **k):
    with contextlib.redirect_stdout(io.StringIO()):
        return fn(*a, **k)


def abweichungen(plan, soll, ist):
    return [x for x in ab.abgleich(plan, soll, ist) if x["kind"] == "deviation"]


class PlanTest(unittest.TestCase):
    def test_plan_rundlauf_ohne_netbox(self):
        """Der Plan aus cfm, als NetBox-Plan abgeglichen, ergibt keine Abweichung."""
        soll, ist = T.soll_basis(), T.ist_basis()
        plan = imp.plan_from_cfm(soll, ist, "s1")
        self.assertEqual(abweichungen(plan, soll, ist), [])

    def test_plan_inhalt(self):
        plan = imp.plan_from_cfm(T.soll_basis(), T.ist_basis(), "s1")
        sw = plan["interfaces"]["sw1"]
        self.assertEqual(sw["bond1"]["type"], "lag")
        self.assertEqual(sw["ether5"]["lag"], "bond1")
        self.assertEqual(sw["uplink"]["type"], "1000base-x-sfp")  # umbenannt aus sfp1
        self.assertEqual((sw["ether3"]["mode"], sw["ether3"]["untag"], sw["ether3"]["tag"], sw["ether3"]["spec"]),
                         ("tagged", 30, [20], "hybrid:30"))
        self.assertEqual((sw["ether2"]["mode"], sw["ether2"]["untag"], sw["ether2"]["spec"]), ("access", 20, None))
        self.assertTrue(sw["ether7"]["enabled"])  # im Soll aktiv (access:20); abgeschaltet ist er nur am Gerät
        self.assertEqual(plan["devices"]["sw1"]["port_default"], "access:20")
        self.assertEqual(plan["cables"], [["rtr1", "ether1", "sw1", "uplink"]])
        ips = {ab._host(x["addr"]): x for x in plan["ips"]}
        self.assertEqual(ips["192.168.30.20"]["dns"], "drucker.internal")
        self.assertEqual(ips["192.168.30.20"]["addr"], "192.168.30.20/24")
        self.assertEqual(ips["192.168.10.21"]["dev"], "sw1")
        self.assertEqual(ips["192.168.30.1"]["role"], "vrrp")

    def test_kabel_belegt(self):
        soll, ist = T.soll_basis(), T.ist_basis()
        ist["sw1"]["status"]["nb"].append(["ether2", "rtr1", "ether1", "", ""])
        plan = imp.plan_from_cfm(soll, ist, "s1")
        self.assertEqual(len(plan["cables"]), 1)
        self.assertTrue(any("schon belegt" in x for x in plan["notes"]))

    def test_geraet_ohne_ist(self):
        soll, ist = T.soll_basis(), T.ist_basis()
        del ist["rtr1"]
        plan = imp.plan_from_cfm(soll, ist, "s1")
        self.assertIn("vlan10", plan["interfaces"]["rtr1"])
        ips = {ab._host(x["addr"]): x for x in plan["ips"]}
        self.assertEqual((ips["192.168.10.251"]["dev"], ips["192.168.10.251"]["if"]), ("rtr1", "vlan10"))


class ImportTest(unittest.TestCase):
    def setUp(self):
        self.soll, self.ist = T.soll_basis(), T.ist_basis()
        self.soll["wg"] = {"net": "192.168.250.0/24", "router": "192.168.250.1", "peers": {"laptop": "192.168.250.34"},
                           "sites": {"b": {"endpoint": "b.example.org", "port": "13232", "nets": "", "domain": "",
                                           "prepared": True}}}
        self.ist["rtr1"]["export"]["wg"] = ["wg-admin", "wg-site-b"]
        self.ist["rtr1"]["export"]["ips"].append(("192.168.250.1/24", "wg-admin"))
        self.plan = imp.plan_from_cfm(self.soll, self.ist, "s1")

    def importiere(self, nb, schreiben=True, **kw):
        out = io.StringIO()
        i = imp.Importer(nb, "s1", schreiben, out=out, **kw)
        i.run(self.plan)
        return i, out.getvalue()

    def test_rundlauf(self):
        """Import in eine leere NetBox, dann Abgleich über die REST-Abbildung: keine Abweichung."""
        nb = MemNB()
        i, _ = self.importiere(nb)
        self.assertGreater(i.neu, 30)
        plan = ab.plan_from_netbox(nb, "s1")
        self.assertEqual(abweichungen(plan, self.soll, self.ist), [])
        self.assertEqual(plan["tunnels"], {"wg-site-b": ["rtr1"]})
        self.assertEqual(plan["devices"]["sw1"]["ip"], "192.168.10.21")
        self.assertEqual(plan["interfaces"]["sw1"]["ether3"]["spec"], "hybrid:30")
        t = list(nb._all("vpn/tunnels").values())[0]
        self.assertEqual((t["status"], t["encapsulation"]), ("planned", "wireguard"))

    def test_zweiter_lauf_legt_nichts_an(self):
        nb = MemNB()
        self.importiere(nb)
        n = len(nb.posts)
        i, _ = self.importiere(nb)
        self.assertEqual((i.neu, i.ergaenzt), (0, 0))
        self.assertEqual(len(nb.posts), n)

    def test_vorhandener_prefix_bekommt_vlan(self):
        """Pilot-Standort 2026-11-25: Prefix von Hand angelegt, ohne VLAN -> VLAN ergänzen, nicht doppelt anlegen"""
        nb = MemNB()
        p, vid = next((p, v) for p, v in sorted(self.plan["prefixes"].items()) if v is not None)
        o = nb.post("ipam/prefixes", {"prefix": p, "status": "active"})
        i, out = self.importiere(nb)
        self.assertIn("~ Prefix %s (VLAN %s): vlan" % (p, vid), out)
        self.assertTrue(nb.obj("ipam/prefixes", o["id"]).get("vlan"))
        self.assertEqual(len([x for x in nb._all("ipam/prefixes").values() if x["prefix"] == p]), 1)

    def test_ist_felder(self):
        """--live (DT2.4): Ist-Felder nur bei Änderung, Plan-Felder bleiben, abweichende Seriennummer nur gemeldet"""
        nb = MemNB()
        self.importiere(nb)
        self.ist["sw1"]["status"].update({"ros": "7.25.2", "seen": 1795000000})
        self.ist["rtr1"]["status"]["ros"] = "7.25.1"
        sw1 = next(d for d in nb._all("dcim/devices").values() if d["name"] == "sw1")
        nb.patch("dcim/devices", sw1["id"], {"serial": "HANDPLAN"})
        out = io.StringIO()
        i = imp.Importer(nb, "s1", True, out=out)
        n = imp.ist_update(i, self.ist)
        o = out.getvalue()
        self.assertIn("~ Ist sw1: cfm_live_ros, cfm_live_seen", o)
        self.assertIn("~ Ist sw1 uplink: Nachbar rtr1:ether1", o)
        self.assertIn("! Gerät sw1: Seriennummer in NetBox HANDPLAN, am Gerät BBB222 (Plan bleibt)", o)
        d = nb.obj("dcim/devices", sw1["id"])
        self.assertEqual(d["serial"], "HANDPLAN")
        self.assertEqual(d["custom_fields"]["cfm_live_ros"], "7.25.2")
        self.assertEqual(d["custom_fields"]["cfm_live_seen"], "2026-11-18 11:06 UTC")
        self.assertGreaterEqual(n, 3)
        # zweiter Lauf ohne Änderung schreibt nichts
        out = io.StringIO()
        self.assertEqual(imp.ist_update(imp.Importer(nb, "s1", True, out=out), self.ist), 0)
        # Nachbar weg -> Feld geleert
        self.ist["sw1"]["status"]["nb"] = []
        out = io.StringIO()
        imp.ist_update(imp.Importer(nb, "s1", True, out=out), self.ist)
        self.assertIn("~ Ist sw1 uplink: Nachbar (keiner)", out.getvalue())

    def test_ist_felder_migration(self):
        """0.9.1 (DG1.7.2): cfm_ist_* aus 0.9.0 werden umbenannt, die Werte bleiben, der Probelauf ändert nichts"""
        nb = MemNB()
        self.importiere(nb)
        sw1 = next(d for d in nb._all("dcim/devices").values() if d["name"] == "sw1")
        for alt, ot in (("cfm_ist_ros", "dcim.device"), ("cfm_ist_seen", "dcim.device"), ("cfm_ist_nachbar", "dcim.interface")):
            nb.post("extras/custom-fields", {"name": alt, "label": "alt", "type": "text", "object_types": [ot]})
        nb.patch("dcim/devices", sw1["id"], {"custom_fields": {"cfm_ist_ros": "7.25.2"}})
        self.ist["sw1"]["status"]["ros"] = "7.25.2"
        out = io.StringIO()
        imp.ist_update(imp.Importer(nb, "s1", False, out=out), self.ist)
        self.assertIn("~ Custom Field cfm_ist_ros -> cfm_live_ros", out.getvalue())
        self.assertTrue(imp.Importer(nb, "s1", False, out=out).one("extras/custom-fields", name="cfm_ist_ros"))
        out = io.StringIO()
        imp.ist_update(imp.Importer(nb, "s1", True, out=out), self.ist)
        names = sorted(c["name"] for c in nb._all("extras/custom-fields").values() if "live" in c["name"] or "ist" in c["name"])
        self.assertEqual(names, ["cfm_live_neighbor", "cfm_live_ros", "cfm_live_seen"])
        self.assertEqual(nb.obj("dcim/devices", sw1["id"])["custom_fields"].get("cfm_live_ros"), "7.25.2")
        self.assertNotIn("cfm_ist_ros", nb.obj("dcim/devices", sw1["id"])["custom_fields"])
        self.assertNotIn("~ Ist sw1: cfm_live_ros", out.getvalue())  # Wert kam mit dem Umbenennen
        # beide Namen da (z.B. neues Feld von Hand angelegt): altes bleibt, Hinweis
        nb.post("extras/custom-fields", {"name": "cfm_ist_seen", "label": "alt", "type": "text"})
        out = io.StringIO()
        imp.ist_update(imp.Importer(nb, "s1", True, out=out), self.ist)
        self.assertIn("! Custom Field cfm_ist_seen gibt es neben cfm_live_seen", out.getvalue())

    def fremd(self, nb, name, ifs, role=None):
        """Gerät außerhalb von cfm in NetBox anlegen (ohne cfm_role); ifs = [(name, mac)]"""
        site = nb.get("dcim/sites", slug="s1")[0]["id"]
        dt = nb.post("dcim/device-types", {"model": "Server", "slug": "server-" + name})["id"]
        dr = nb.post("dcim/device-roles", {"name": "Server", "slug": "server-" + name})["id"]
        d = nb.post("dcim/devices", {"name": name, "site": site, "role": dr, "device_type": dt, "status": "active",
                                     "custom_fields": {"cfm_role": role} if role else {}})
        for n, mac in ifs:
            nb.post("dcim/interfaces", {"device": d["id"], "name": n, "type": "1000base-t", "mac_address": mac})
        return d

    def kabel_von(self, nb, dev, port):
        for c in nb._all("dcim/cables").values():
            ends = [nb._ifref(t["object_id"]) for t in c["a_terminations"] + c["b_terminations"]]
            names = [(e["device"]["name"], e["name"]) for e in ends]
            if (dev, port) in names:
                return [x for x in names if x != (dev, port)][0]
        return None

    def test_kabel_fremdgeraet(self):
        """TODO 112: LLDP-Nachbar außerhalb von cfm, in NetBox vorhanden - Kabel über Name bzw. MAC"""
        self.ist["sw1"]["status"]["nb"] += [["ether7", "PVE1.example.org", "LAN", "m02:00:00:00:00:43", "Linux"],
                                            ["ether2", "", "", "m02:00:00:00:00:42", ""]]
        self.plan = imp.plan_from_cfm(self.soll, self.ist, "s1")
        self.assertEqual(sorted(x[:2] for x in self.plan["ext"]), [["sw1", "ether2"], ["sw1", "ether7"]])
        nb = MemNB()
        self.importiere(nb)                       # Site und cfm-Geräte; Fremdgeräte gibt es noch nicht
        self.assertIsNone(self.kabel_von(nb, "sw1", "ether7"))
        self.fremd(nb, "pve1", [("lan", "02:00:00:00:00:43"), ("lan2", "")])
        self.fremd(nb, "pc", [("eth0", "02:00:00:00:00:42")])
        i, out = self.importiere(nb)
        self.assertEqual(self.kabel_von(nb, "sw1", "ether7"), ("pve1", "lan"))
        self.assertEqual(self.kabel_von(nb, "sw1", "ether2"), ("pc", "eth0"))
        self.assertIn("+ Kabel sw1:ether7 - pve1:lan (Gerät außerhalb von cfm, über den Namen)", out)
        self.assertIn("+ Kabel sw1:ether2 - pc:eth0 (Gerät außerhalb von cfm, über die MAC)", out)
        n = len(nb.posts)
        i, _ = self.importiere(nb)
        self.assertEqual((i.neu, len(nb.posts)), (0, n))    # zweiter Lauf legt nichts an
        # Abgleich: kein Hinweis mehr auf ein fehlendes Kabel
        items = ab.abgleich(ab.plan_from_netbox(nb, "s1"), self.soll, self.ist)
        self.assertFalse([x for x in items if x["object"] in ("sw1 ether7", "sw1 ether2") and "kein Kabel" in x["text"]])

    def test_kabel_fremdgeraet_nicht_eindeutig(self):
        """TODO 112: zwei Geräte mit derselben MAC, ein Gerät mit cfm_role, mehrere Nachbarn - kein Kabel"""
        self.ist["sw1"]["status"]["nb"] += [["ether2", "", "", "m02:00:00:00:00:42", ""],
                                            ["ether7", "nas", "eth0", "m02:00:00:00:00:44", ""]]
        self.plan = imp.plan_from_cfm(self.soll, self.ist, "s1")
        nb = MemNB()
        self.importiere(nb)
        self.fremd(nb, "pc", [("eth0", "02:00:00:00:00:42")])
        self.fremd(nb, "pc2", [("eth0", "02:00:00:00:00:42")])
        self.fremd(nb, "nas", [("eth0", "02:00:00:00:00:44")], role="switch")   # gehört cfm, nicht anfassen
        i, out = self.importiere(nb)
        self.assertIsNone(self.kabel_von(nb, "sw1", "ether2"))
        self.assertIsNone(self.kabel_von(nb, "sw1", "ether7"))
        self.assertIn("! sw1 ether2: Nachbar 02:00:00:00:00:42 - in NetBox kein eindeutiges Gerät", out)
        # mehrere Nachbarn an einem Port (unverwalteter Switch dahinter)
        self.ist["sw1"]["status"]["nb"].append(["ether2", "drucker", "", "m02:00:00:00:00:45", ""])
        plan = imp.plan_from_cfm(self.soll, self.ist, "s1")
        self.assertNotIn(["sw1", "ether2"], [x[:2] for x in plan["ext"]])
        self.assertTrue(any("sw1 ether2: mehrere Nachbarn" in x for x in plan["notes"]))

    def test_kabel_fremdgeraet_belegt_und_links(self):
        """TODO 112: Gegenstelle hat schon ein Kabel - nichts anlegen; links "<gerät>:<port>" geht vor LLDP"""
        self.soll["hosts"]["sw1"]["links"]["ether7"] = "pve1:lan2"
        self.ist["sw1"]["status"]["nb"] += [["ether7", "pve1", "lan", "m02:00:00:00:00:43", "Linux"]]
        self.plan = imp.plan_from_cfm(self.soll, self.ist, "s1")
        nb = MemNB()
        self.importiere(nb)
        self.fremd(nb, "pve1", [("lan", "02:00:00:00:00:43"), ("lan2", "")])
        i, out = self.importiere(nb)
        self.assertEqual(self.kabel_von(nb, "sw1", "ether7"), ("pve1", "lan2"))

    def test_umschaltbarer_port_nimmt_soll(self):
        """TODO 112: Import und --overwrite nehmen das Soll aus dem Hostfile, nie das alt-Profil des portSwitch"""
        self.soll["hosts"]["sw1"]["portAlt"] = {"ether2": {"spec": "access:40", "name": "dock", "untag": "40", "tag": "",
                                                            "bridge": True, "disabled": False}}
        self.ist["sw1"]["export"]["bports"]["ether2"]["pvid"] = 40
        plan = imp.plan_from_cfm(self.soll, self.ist, "s1")
        e = plan["interfaces"]["sw1"]["ether2"]
        self.assertEqual((e["mode"], e["untag"]), ("access", 20))

    def test_probelauf_schreibt_nicht(self):
        nb = MemNB()
        i, out = self.importiere(nb, schreiben=False)
        self.assertEqual(nb.posts, [])
        self.assertGreater(i.neu, 30)
        self.assertIn("+ Gerät sw1", out)
        self.assertIn("+ Kabel rtr1:ether1 - sw1:uplink", out)

    def test_vorhandenes_bleibt_leeres_wird_gefuellt(self):
        nb = MemNB()
        site = nb.post("dcim/sites", {"name": "S1", "slug": "s1"})
        mf = nb.post("dcim/manufacturers", {"name": "MikroTik", "slug": "mikrotik"})
        dt = nb.post("dcim/device-types", {"manufacturer": mf["id"], "model": "CRS326-24G-2S+", "slug": "crs"})
        ro = nb.post("dcim/device-roles", {"name": "Core", "slug": "core"})
        d = nb.post("dcim/devices", {"name": "sw1", "site": site["id"], "role": ro["id"], "device_type": dt["id"],
                                     "serial": "", "custom_fields": {"cfm_role": "switch,manager"}})
        e2 = nb.post("dcim/interfaces", {"device": d["id"], "name": "ether2", "type": "1000base-t",
                                         "custom_fields": {"cfm_port": "access:30"}})
        i, out = self.importiere(nb)
        o = nb.obj("dcim/devices", d["id"])
        self.assertEqual(o["serial"], "BBB222")                       # leer -> gefüllt
        self.assertEqual(o["custom_fields"]["cfm_role"], "switch,manager")  # vorhanden -> bleibt
        self.assertEqual(o["custom_fields"]["cfm_port_default"], "access:20")
        self.assertEqual(o["role"], ro["id"])
        self.assertEqual(nb.obj("dcim/interfaces", e2["id"])["custom_fields"]["cfm_port"], "access:30")
        self.assertEqual(nb.obj("dcim/interfaces", e2["id"])["mode"], "access")  # Modus war leer
        self.assertIn("~ Gerät sw1: custom_fields, serial", out)
        self.assertEqual(len([x for x in nb._all("dcim/devices").values() if x["name"] == "sw1"]), 1)

    def _handplan(self, nb):
        site = nb.post("dcim/sites", {"name": "S1", "slug": "s1"})
        mf = nb.post("dcim/manufacturers", {"name": "MikroTik", "slug": "mikrotik"})
        dt = nb.post("dcim/device-types", {"manufacturer": mf["id"], "model": "CRS326-24G-2S+", "slug": "crs"})
        ro = nb.post("dcim/device-roles", {"name": "Core", "slug": "core"})
        d = nb.post("dcim/devices", {"name": "sw1", "site": site["id"], "role": ro["id"], "device_type": dt["id"],
                                     "serial": "", "custom_fields": {"cfm_role": "switch,manager"}})
        e3 = nb.post("dcim/interfaces", {"device": d["id"], "name": "ether3", "type": "1000base-t", "mode": "tagged",
                                         "custom_fields": {"cfm_port": "access:30"}})
        return d, e3

    def test_ueberschreiben(self):
        """TODO 55: --overwrite ersetzt abweichende Plan-Werte (Probelauf zeigt nur), ohne bleibt alles"""
        nb = MemNB()
        d, e2 = self._handplan(nb)
        want_role = self.plan["devices"]["sw1"]["role"]
        want_spec = self.plan["interfaces"]["sw1"]["ether3"]["spec"]
        self.assertNotEqual(want_role, "switch,manager")
        self.assertNotEqual(want_spec, "access:30")
        i, out = self.importiere(nb)                                   # ohne: bleibt
        self.assertNotIn("≠", out)
        self.assertEqual(nb.obj("dcim/devices", d["id"])["custom_fields"]["cfm_role"], "switch,manager")
        self.assertTrue(abweichungen(ab.plan_from_netbox(nb, "s1"), self.soll, self.ist))
        n = len(nb.posts)
        i, out = self.importiere(nb, schreiben=False, ueber=True)      # Probelauf: zeigt, ändert nichts
        self.assertIn("≠ Gerät sw1: cfm_role switch,manager -> %s" % want_role, out)
        self.assertIn("≠ Interface sw1 ether3: cfm_port access:30 -> %s" % want_spec, out)
        self.assertIn("≠ Interface sw1 ether3: 802.1Q tagged, keine VLANs -> ", out)
        self.assertEqual(nb.obj("dcim/devices", d["id"])["custom_fields"]["cfm_role"], "switch,manager")
        self.assertEqual(len(nb.posts), n)
        i, out = self.importiere(nb, ueber=True)                        # schreibt
        self.assertGreaterEqual(i.ueberschrieben, 3)
        self.assertEqual(nb.obj("dcim/devices", d["id"])["custom_fields"]["cfm_role"], want_role)
        self.assertEqual(nb.obj("dcim/interfaces", e2["id"])["custom_fields"]["cfm_port"], want_spec)
        self.assertEqual(abweichungen(ab.plan_from_netbox(nb, "s1"), self.soll, self.ist), [])
        i, out = self.importiere(nb, ueber=True)                        # danach gleich: nichts mehr
        self.assertEqual((i.ueberschrieben, i.ergaenzt, i.neu), (0, 0, 0))

    def test_ueberschreiben_adresse(self):
        """DNS-Name und Interface einer Adresse; primary IPv4"""
        nb = MemNB()
        self.importiere(nb)
        ip = next(x for x in nb._all("ipam/ip-addresses").values() if ab._host(x["address"]) == "192.168.10.21")
        alt_if = ip.get("assigned_object_id")
        nb.patch("ipam/ip-addresses", ip["id"], {"dns_name": "falsch.example", "assigned_object_id": None})
        i, out = self.importiere(nb)
        self.assertEqual(nb.obj("ipam/ip-addresses", ip["id"])["dns_name"], "falsch.example")
        i, out = self.importiere(nb, ueber=True)
        self.assertIn("≠ IP 192.168.10.21", out)
        o = nb.obj("ipam/ip-addresses", ip["id"])
        self.assertNotEqual(o["dns_name"], "falsch.example")
        self.assertEqual(o["assigned_object_id"], alt_if)

    def test_geraetetyp_aus_library(self):
        """hAP ax² meldet board-name "hAP ax²", die Library heißt C52iG-5HaxD2HaxD-TC: Treffer über rb"""
        self.ist["rtr1"]["status"].update({"model": "hAP ax²", "rb": "C52iG-5HaxD2HaxD"})
        self.ist["sw1"]["status"]["model"] = "CRS326-24G-2S+"
        self.plan = imp.plan_from_cfm(self.soll, self.ist, "s1")
        nb = MemNB()
        mf = nb.post("dcim/manufacturers", {"name": "MikroTik", "slug": "mikrotik"})
        hap = nb.post("dcim/device-types", {"manufacturer": mf["id"], "model": "C52iG-5HaxD2HaxD-TC", "slug": "a"})
        nb.post("dcim/device-types", {"manufacturer": mf["id"], "model": "CRS326-24G-2S+RM", "slug": "b"})
        din = nb.post("dcim/device-types", {"manufacturer": mf["id"], "model": "CRS326-24G-2S+IN", "slug": "c"})
        i, out = self.importiere(nb)
        devs = {d["name"]: d for d in nb._all("dcim/devices").values()}
        self.assertEqual(devs["rtr1"]["device_type"], hap["id"])
        self.assertEqual(devs["sw1"]["device_type"], din["id"])  # mehrere passen: kürzester, dann alphabetisch
        self.assertIn("mehrere passen", out)
        self.assertNotIn("+ Gerätetyp", out)
        plan = ab.plan_from_netbox(nb, "s1")
        self.assertFalse([x for x in ab.abgleich(plan, self.soll, self.ist) if "Modell" in x["text"]])

    def test_geraetetyp_ohne_rb_vom_gleichen_modell(self):
        """Gerät ohne rb (offline, alter Agent) bekommt den Typ eines Geräts gleichen Modells mit rb"""
        self.ist["rtr1"]["status"].update({"model": "hAP ax²"})
        self.ist["rtr1"]["status"].pop("rb", None)
        self.ist["sw1"]["status"].update({"model": "hAP ax²", "rb": "C52iG-5HaxD2HaxD"})
        self.plan = imp.plan_from_cfm(self.soll, self.ist, "s1")
        nb = MemNB()
        mf = nb.post("dcim/manufacturers", {"name": "MikroTik", "slug": "mikrotik"})
        hap = nb.post("dcim/device-types", {"manufacturer": mf["id"], "model": "C52iG-5HaxD2HaxD-TC", "slug": "a"})
        i, out = self.importiere(nb)
        devs = {d["name"]: d for d in nb._all("dcim/devices").values()}
        self.assertEqual(devs["rtr1"]["device_type"], hap["id"])
        self.assertEqual(devs["sw1"]["device_type"], hap["id"])
        self.assertNotIn("+ Gerätetyp", out)

    def test_geraetetyp_hap_ax2_nicht_ax3(self):
        """Pilot-Standort 2026-11-25: board-name "hAP ax^2", in NetBox gibt es "hAP ax³" (anderer Standort) und den Library-Typ"""
        self.ist["rtr1"]["status"].update({"model": "hAP ax^2", "rb": "C52iG-5HaxD2HaxD"})
        self.ist["sw1"]["status"].update({"model": "hAP ax^2"})
        self.ist["sw1"]["status"].pop("rb", None)
        self.plan = imp.plan_from_cfm(self.soll, self.ist, "s1")
        nb = MemNB()
        mf = nb.post("dcim/manufacturers", {"name": "MikroTik", "slug": "mikrotik"})
        nb.post("dcim/device-types", {"manufacturer": mf["id"], "model": "hAP ax³", "slug": "x"})
        hap = nb.post("dcim/device-types", {"manufacturer": mf["id"], "model": "C52iG-5HaxD2HaxD-TC", "slug": "a"})
        i, out = self.importiere(nb)
        devs = {d["name"]: d for d in nb._all("dcim/devices").values()}
        self.assertEqual(devs["rtr1"]["device_type"], hap["id"])
        self.assertEqual(devs["sw1"]["device_type"], hap["id"])
        self.assertNotIn("mehrere passen", out)
        self.assertFalse(ab.modell_passt("hAP ax³", "", "hAP ax^2"))
        self.assertTrue(ab.modell_passt("hAP ax²", "", "hAP ax^2"))

    def test_geraetetyp_neu_mit_teilenummer(self):
        self.ist["rtr1"]["status"].update({"model": "hAP ax²", "rb": "C52iG-5HaxD2HaxD"})
        self.plan = imp.plan_from_cfm(self.soll, self.ist, "s1")
        nb = MemNB()
        self.importiere(nb)
        t = [x for x in nb._all("dcim/device-types").values() if x["model"] == "hAP ax²"][0]
        self.assertEqual(t["part_number"], "C52iG-5HaxD2HaxD")
        # Interface-Vorlagen aus den physischen Ports von rtr1 (ohne VLAN/WireGuard/Bridge)
        vl = [x for x in nb._all("dcim/interface-templates").values() if x["device_type"] == t["id"]]
        phys = [p for p, e in self.plan["interfaces"]["rtr1"].items() if e["type"] not in ("lag", "bridge", "virtual")]
        self.assertEqual(sorted(x["name"] for x in vl), sorted(phys))
        self.assertTrue(phys)

    def test_typ_yaml(self):
        self.ist["rtr1"]["status"].update({"model": "hAP be³ Media", "rb": "MA53UG+HbeH"})
        self.plan = imp.plan_from_cfm(self.soll, self.ist, "s1")
        i, out = self.importiere(MemNB(), schreiben=False)
        t = [x for x in i.neue_typen if x["model"] == "hAP be³ Media"][0]
        y = imp.typ_yaml(t)
        self.assertIn("model: hAP be³ Media\n", y)
        self.assertIn("part_number: MA53UG+HbeH\n", y)
        self.assertIn("  - name: ether1\n    type: 1000base-t\n", y)
        self.assertNotIn("vlan", y.split("interfaces:")[1].split("# power-ports")[0])
        self.assertEqual(imp._yq("a: b"), "'a: b'")
        self.assertEqual(imp.slug("mikrotik-hAP be³ Media"), "mikrotik-hap-be3-media")
        self.assertEqual(imp.slug("mikrotik-C53UiG+5HPaxD2HPaxD"), "mikrotik-c53uig-plus-5hpaxd2hpaxd")

    def test_netbox_37(self):
        nb = MemNB("3.7.8")
        self.importiere(nb)
        d = list(nb._all("dcim/devices").values())[0]
        self.assertIn("device_role", d)
        cf = list(nb._all("extras/custom-fields").values())[0]
        self.assertIn("content_types", cf)
        p = list(nb._all("ipam/prefixes").values())[0]
        self.assertIn("site", p)
        t = list(nb._all("vpn/tunnels").values())[0]
        self.assertEqual(t["encapsulation"], "ip-ip")

    def _fremde_site(self, nb, net="192.168.250.0/24", host="192.168.250.1/24"):
        """anderer Standort mit demselben Netz (Pilot 2026-11-28: Onboarding und WireGuard-Admin an beiden gleich)"""
        s2 = nb.post("dcim/sites", {"name": "s2", "slug": "s2", "status": "active"})
        p = nb.post("ipam/prefixes", {"prefix": net, "status": "active", "scope_type": "dcim.site", "scope_id": s2["id"]})
        ip = nb.post("ipam/ip-addresses", {"address": host, "status": "active"})
        return s2, p, ip

    def test_fremder_prefix_wird_uebersprungen(self):
        """DT2.6: ohne --vrf-net bleibt das Netz eines anderen Standorts unberührt (vorher: Rolle an dessen Adresse)"""
        nb = MemNB()
        _, p, ip = self._fremde_site(nb)
        i, out = self.importiere(nb)
        self.assertIn("! Prefix 192.168.250.0/24 gehört zu einer anderen Site", out)
        self.assertIn("--vrf-net 192.168.250.0/24", out)
        self.assertEqual(nb.obj("ipam/ip-addresses", ip["id"]), {"address": "192.168.250.1/24", "status": "active",
                                                                  "id": ip["id"]})
        self.assertFalse([x for x in nb._all("ipam/ip-addresses").values() if x["address"].startswith("192.168.250.")
                          and x["id"] != ip["id"]])
        self.assertNotIn("~ Prefix 192.168.250.0/24", out)

    def test_vrf_netz(self):
        """DT2.6: das gemeinsame Netz und seine Adressen landen in der VRF, der andere Standort bleibt, Rundlauf ohne
        Abweichung, und der Plan des anderen Standorts sieht die Adressen der VRF nicht"""
        nb = MemNB("4.2.0")
        _, p, ip = self._fremde_site(nb)
        i, out = self.importiere(nb, vrf="s1", vrf_netze=["192.168.250.0/24"])
        self.assertIn("+ VRF s1", out)
        vrf = next(v["id"] for v in nb._all("ipam/vrfs").values())
        mine = [x for x in nb._all("ipam/prefixes").values() if x["prefix"] == "192.168.250.0/24" and x.get("vrf")]
        self.assertEqual(len(mine), 1)
        self.assertEqual(mine[0]["vrf"], vrf)
        a = [x for x in nb._all("ipam/ip-addresses").values() if x["address"] == "192.168.250.1/24"]
        self.assertEqual(sorted(str(x.get("vrf")) for x in a), sorted(["None", str(vrf)]))
        self.assertFalse(any(x.get("vrf") for x in nb._all("ipam/prefixes").values() if x["prefix"] != "192.168.250.0/24"))
        self.assertEqual(abweichungen(ab.plan_from_netbox(nb, "s1"), self.soll, self.ist), [])
        p2 = ab.plan_from_netbox(nb, "s2")
        self.assertEqual([x["addr"] for x in p2["ips"]], ["192.168.250.1/24"])
        i2, _ = self.importiere(nb, vrf="s1", vrf_netze=["192.168.250.0/24"])
        self.assertEqual((i2.neu, i2.ergaenzt), (0, 0))

    def test_prefix_scope_ab_42(self):
        nb = MemNB("4.2.0")
        self.importiere(nb)
        p = list(nb._all("ipam/prefixes").values())[0]
        self.assertEqual(p["scope_type"], "dcim.site")

    def test_vlan_gruppe(self):
        nb = MemNB()
        g = nb.post("ipam/vlan-groups", {"name": "G", "slug": "g"})
        self.importiere(nb, vlan_group="g")
        self.assertTrue(all(v.get("group") == g["id"] for v in nb._all("ipam/vlans").values()))
        with self.assertRaises(RuntimeError):
            self.importiere(MemNB(), vlan_group="fehlt")


class MainTest(unittest.TestCase):
    def test_vrf_nur_mit_netz(self):
        for args in (["--vrf", "x"], ["--vrf-net", "192.168.88.0/24"]):
            with self.assertRaises(SystemExit), contextlib.redirect_stderr(io.StringIO()), \
                    contextlib.redirect_stdout(io.StringIO()):
                imp.main(["--site", "s1", "--state", HERE, "--netbox", "https://nb", "--token-file", __file__] + args)

    def test_main_ohne_netbox(self):
        import json
        import tempfile
        with tempfile.TemporaryDirectory() as d:
            s = T.soll_basis()
            hosts = s.pop("hosts")
            with open(os.path.join(d, "netbox.json"), "w") as f:
                json.dump(s, f)
            for n, h in hosts.items():
                os.makedirs(os.path.join(d, n))
                with open(os.path.join(d, n, "netbox.json"), "w") as f:
                    json.dump(h, f)
            with open(os.path.join(d, "sw1", "export.rsc"), "w") as f:
                f.write(T.EXPORT_SW1)
            pf = os.path.join(d, "plan.json")
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                rc = imp.main(["--site", "s1", "--state", d, "--save-plan", pf])
            self.assertEqual(rc, 0)
            self.assertIn("Plan aus cfm v7: 2 Geräte", out.getvalue())
            self.assertIn("rtr1: kein Ist vom Gerät", out.getvalue())
            with open(pf) as f:
                self.assertIn("sw1", json.load(f)["devices"])


if __name__ == "__main__":
    unittest.main()
