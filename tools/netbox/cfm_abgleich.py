"""NetBox Custom Scripts „cfm-Abgleich“ und „cfm-Ist“ (TODO 55, DT2.3, DT2.8; Anleitung: tools/netbox/README.md).

cfm-Abgleich vergleicht die Planung einer Site in NetBox mit cfm (Soll) und den Geräten (Ist), auf Knopfdruck aus
NetBox. Den Plan liest es über das ORM (kein API-Token), Soll und Ist holt tools/netbox-compare.py als User cfm-netbox
vom Manager (SSH, nur Lesen: global.rsc netbox). Es ändert nichts, weder in NetBox noch in cfm.
cfm-Ist hält die Ist-Felder aktuell wie netbox-import.py --live (cfm_live_ros, cfm_live_seen, cfm_live_neighbor, leere
Seriennummer), über das ORM statt REST; in NetBox als wiederkehrender Job planbar („Recurs every“). Ändert nur diese
Felder, nie den Plan. Läuft unter NetBox 3.7 bis 4.6.

Einstellungen in /etc/cfm-netbox.json (anderer Ort: Umgebungsvariable CFM_NETBOX_CONFIG):
  {"tool": "/opt/cfm/netbox-compare.py", "import_tool": "/opt/cfm/netbox-import.py", "key": "/opt/cfm/cfm-netbox.key",
   "known_hosts": "/opt/cfm/known_hosts",
   "sites": {"<slug>": {"manager": "cfm-netbox@192.168.10.2", "port": 22, "vlan_group": null}},
   "lang": "de"}   # optional: Sprache der Meldungen (de, en; sonst CFM_LANG bzw. Locale, 0.9.1)
"""
import importlib.util
import json
import os
import shutil
import tempfile

try:  # nur in NetBox vorhanden; die Tests (tools/netbox/cfm_abgleich-test.py) laden die Datei ohne
    from extras.scripts import BooleanVar, ObjectVar, Script
    from dcim.models import Site
except ImportError:  # pragma: no cover
    Script = object
    Site = None

    def ObjectVar(**kw):
        return None

    def BooleanVar(**kw):
        return None

CONFIG = os.environ.get("CFM_NETBOX_CONFIG", "/etc/cfm-netbox.json")


# --- cfm-i18n: erzeugt von tools/i18n.py embed aus cfm/i18n/*.tsv, nicht von Hand ändern ---
_I18N = {
    'de': {
        'TNC075': 'NetBox-Abgleich: Site {s} <-> cfm {v}',
        'TNI031': '(keiner)',
        'TNX001': 'Planung der Site mit cfm (Soll) und den Geräten (Ist) vergleichen – ändert nichts',
        'TNX002': 'Site = cfm-Standort (Eintrag in /etc/cfm-netbox.json)',
        'TNX003': 'auch Infos zeigen (z.B. Adressen, die nur in NetBox stehen)',
        'TNX004': 'Site {s} fehlt in {f} (sites)',
        'TNX005': 'Soll/Ist vom Manager {m}: {e}',
        'TNX006': 'Keine Abweichung ({n} Geräte, cfm v{v})',
        'TNX007': 'Ist-Felder (RouterOS, zuletzt gemeldet, Nachbarn, leere Seriennummer) aus cfm nachziehen – als Job planbar',
        'TNX008': 'Ist {d}: {f}',
        'TNX009': 'Ist {d} {p}: Nachbar {n}',
        'TNX011': '{n} Ist-Änderungen{p} (cfm v{v})',
        'TNX012': ' – Probelauf, nichts gespeichert',
        'TNX013': 'Gerät {d}: Seriennummer in NetBox {nb}, am Gerät {g} (Plan bleibt)',
        'TNX014': 'Planung der Site als wizard.json für den Konfigurations-Wizard ausgeben (Ausgabe kopieren bzw. herunterladen) – ändert nichts',
        'TNX015': 'Hinweis: {t}',
    },
    'en': {
        'TNC075': 'NetBox comparison: site {s} <-> cfm {v}',
        'TNI031': '(none)',
        'TNX001': 'compare the planning of the site with cfm (intended) and the devices (live) – changes nothing',
        'TNX002': 'site = cfm site (entry in /etc/cfm-netbox.json)',
        'TNX003': 'show infos too (e.g. addresses that are only in NetBox)',
        'TNX004': 'site {s} missing in {f} (sites)',
        'TNX005': 'intended/live state from the manager {m}: {e}',
        'TNX006': 'no deviation ({n} devices, cfm v{v})',
        'TNX007': 'update the live fields (RouterOS, last seen, neighbors, empty serial number) from cfm – can be scheduled as a job',
        'TNX008': 'live {d}: {f}',
        'TNX009': 'live {d} {p}: neighbor {n}',
        'TNX011': '{n} live changes{p} (cfm v{v})',
        'TNX012': ' – dry run, nothing saved',
        'TNX013': 'device {d}: serial number in NetBox {nb}, on the device {g} (plan stays)',
        'TNX014': 'Output the planning of the site as wizard.json for the configuration wizard (copy or download the output) – changes nothing',
        'TNX015': 'Note: {t}',
    },
}
import os as _i18n_os  # noqa: E402

def _i18n_lang(cli=None):
    """--lang, CFM_LANG, release-lang neben tools/, Locale (de_* -> de, sonst en)"""
    loc = _i18n_os.environ.get("LC_ALL") or _i18n_os.environ.get("LC_MESSAGES") or _i18n_os.environ.get("LANG") or ""
    cands = [cli, _i18n_os.environ.get("CFM_LANG")]
    try:
        with open(_i18n_os.path.join(_i18n_os.path.dirname(_i18n_os.path.dirname(_i18n_os.path.abspath(__file__))), "release-lang"),
                  encoding="utf-8") as fh:
            cands.append(fh.read().strip())
    except OSError:
        pass
    cands.append("de" if loc.startswith("de") else "en")
    return next((c for c in cands if c in _I18N), "en")


LANG = _i18n_lang()


def set_lang(lang):
    """Sprache umstellen (z.B. --lang oder Einstellung des Aufrufers); unbekannte bleiben ohne Wirkung."""
    global LANG
    LANG = _i18n_lang(lang)


def T(mid, **kw):
    return _I18N[LANG][mid].format(**kw)
# --- cfm-i18n Ende ---


def _cfg_lang():
    """Sprache aus /etc/cfm-netbox.json ("lang": "de"/"en"), sonst CFM_LANG bzw. Locale des NetBox-Dienstes."""
    try:
        with open(CONFIG, encoding="utf-8") as f:
            return json.load(f).get("lang")
    except (OSError, ValueError, AttributeError):
        return None


set_lang(_cfg_lang())


def _tools_lang(*mods):
    for m in mods:
        if hasattr(m, "set_lang"):
            m.set_lang(LANG)


def tool_pfad(cfg):
    """netbox-compare.py aus der Konfiguration; ohne Eintrag /opt/cfm/netbox-compare.py, liegt dort nur der Name vor
    0.9.1 (netbox-abgleich.py), dieser."""
    if cfg.get("tool"):
        return cfg["tool"]
    neu = "/opt/cfm/netbox-compare.py"
    return neu if os.path.exists(neu) or not os.path.exists("/opt/cfm/netbox-abgleich.py") else "/opt/cfm/netbox-abgleich.py"


def lade_tool(path, name="cfm_netbox_abgleich"):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def _cf(o, k):
    v = (getattr(o, "custom_field_data", None) or {}).get(k)
    return v.strip() if isinstance(v, str) and v.strip() else None


def _ip(a):
    return str(a.address) if a is not None else None


def _peer_art(p):
    """Art eines Kabelendes im ORM: "interface", "rearport", "frontport", "circuittermination" … (Attrappen ohne
    _meta gelten als Interface)"""
    return getattr(getattr(p, "_meta", None), "model_name", "interface")


def _mac(i):
    """MAC eines Interfaces wie netbox-compare.plan_from_netbox (TODO 112): ab 4.2 primary_mac_address, bis 4.1
    mac_address"""
    m = getattr(i, "primary_mac_address", None)
    v = getattr(m, "mac_address", None) if m is not None else getattr(i, "mac_address", None)
    return str(v or "").upper()


def plan_aus_objekten(site_slug, devices, interfaces, vlans, prefixes, ips, terms):
    """NetBox-Objekte (Modelle oder Attrappen mit denselben Attributen) -> Plan wie netbox-compare.plan_from_netbox.
    terms = Tunnel-Terminations oder None (NetBox ohne VPN-Modul)."""
    plan = {"site": site_slug, "devices": {}, "interfaces": {}, "cables": [], "vlans": {}, "prefixes": {}, "ips": [],
            "tunnels": {}}
    for d in devices:
        if not d.name:
            continue
        role = getattr(d, "role", None) or getattr(d, "device_role", None)
        dt = d.device_type
        pip = _ip(d.primary_ip4)
        plan["devices"][d.name] = {
            "serial": d.serial or "", "model": dt.model or "", "part": dt.part_number or "",
            "nbrole": role.name if role else "", "role": _cf(d, "cfm_role"), "port_default": _cf(d, "cfm_port_default"),
            "ip": pip.split("/")[0] if pip else None, "status": d.status}
        plan["interfaces"][d.name] = {}
    seen = set()
    for i in interfaces:
        dn = i.device.name
        if dn not in plan["interfaces"]:
            continue
        plan["interfaces"][dn][i.name] = {
            "type": i.type or "", "enabled": i.enabled, "mode": i.mode or None,
            "untag": i.untagged_vlan.vid if i.untagged_vlan else None,
            "tag": sorted(v.vid for v in i.tagged_vlans.all()),
            "lag": i.lag.name if i.lag else None, "spec": _cf(i, "cfm_port"), "mac": _mac(i)}
        if getattr(i, "cable", None):
            alle = list(i.link_peers or [])
            peers = [p for p in alle if _peer_art(p) == "interface" and hasattr(p, "device") and hasattr(p, "name")]
            sonst = [p for p in alle if _peer_art(p) != "interface"]
            if not peers and sonst:  # Patchfeld o.ä. wie netbox-compare.plan_from_netbox (TODO 112)
                txt = ", ".join("%s %s" % (_peer_art(p), "%s:%s" % (p.device.name, p.name)
                                            if getattr(p, "device", None) else getattr(p, "name", "?")) for p in sonst)
                plan.setdefault("cable_ends", []).append([dn, i.name, txt])
            if len(peers) == 1:
                a, b = (dn, i.name), (peers[0].device.name, peers[0].name)
                key = tuple(sorted([a, b]))
                if key not in seen:
                    seen.add(key)
                    plan["cables"].append([a[0], a[1], b[0], b[1]])
    for v in vlans:
        plan["vlans"][str(v.vid)] = v.name or ""
    for p in prefixes:
        plan["prefixes"][str(p.prefix)] = p.vlan.vid if p.vlan else None
    got = set()
    for a in ips:
        if a.pk in got:
            continue
        got.add(a.pk)
        ao = a.assigned_object
        dev = ao.device.name if ao is not None and hasattr(ao, "device") and getattr(ao, "device", None) else None
        plan["ips"].append({"addr": str(a.address), "dns": a.dns_name or "", "dev": dev,
                            "if": ao.name if dev else None, "role": a.role or None})
    if terms is None:
        plan["tunnels"] = None
    else:
        for t in terms:
            tn = t.tunnel.name
            term = t.termination
            dev = term.device.name if term is not None and getattr(term, "device", None) else None
            plan["tunnels"].setdefault(tn, [])
            if dev and dev not in plan["tunnels"][tn]:
                plan["tunnels"][tn].append(dev)
    return plan


def plan_from_orm(site, vlan_group=None):  # pragma: no cover - braucht NetBox
    from django.contrib.contenttypes.models import ContentType
    from django.core.exceptions import FieldError
    from dcim.models import Device, Interface
    from ipam.models import VLAN, IPAddress, Prefix
    devices = list(Device.objects.filter(site=site).select_related("device_type", "primary_ip4"))
    interfaces = list(Interface.objects.filter(device__site=site).select_related("device", "untagged_vlan", "lag")
                      .prefetch_related("tagged_vlans"))
    vlans = VLAN.objects.filter(group__slug=vlan_group) if vlan_group else VLAN.objects.filter(site=site)
    try:
        prefixes = list(Prefix.objects.filter(_site=site))   # ab 4.2 (scope), _site ist der Cache
    except FieldError:
        prefixes = list(Prefix.objects.filter(site=site))
    ips = []
    for p in prefixes:
        ips.extend(IPAddress.objects.filter(address__net_host_contained=str(p.prefix), vrf=p.vrf))  # DT2.6
    ct = ContentType.objects.get_for_model(Interface)
    ids = [i.pk for i in interfaces]
    ips.extend(IPAddress.objects.filter(assigned_object_type=ct, assigned_object_id__in=ids))
    try:
        from vpn.models import TunnelTermination
        terms = list(TunnelTermination.objects.filter(termination_type=ct, termination_id__in=ids).select_related("tunnel"))
    except ImportError:
        terms = None
    return plan_aus_objekten(site.slug, devices, interfaces, vlans, prefixes, ips, terms)


class CfmAbgleich(Script):
    class Meta:
        name = "cfm-Abgleich"
        description = T("TNX001")
        commit_default = False

    site = ObjectVar(model=Site, description=T("TNX002"))
    alle = BooleanVar(default=False, description=T("TNX003"))

    def run(self, data, commit):
        with open(CONFIG, encoding="utf-8") as f:
            cfg = json.load(f)
        site = data["site"]
        sc = (cfg.get("sites") or {}).get(site.slug)
        if not sc:
            self.log_failure(T("TNX004", s=site.slug, f=CONFIG))
            return
        ab = lade_tool(tool_pfad(cfg))
        set_lang(cfg.get("lang"))
        _tools_lang(ab)
        plan = plan_from_orm(site, sc.get("vlan_group"))
        tmp = tempfile.mkdtemp(prefix="cfm-nb-")
        try:
            n = ab.fetch_state_lesend(sc["manager"], int(sc.get("port", 22)), tmp, cfg.get("key"), cfg.get("known_hosts"))
            soll, ist = ab.load_state(tmp)
        except Exception as e:
            self.log_failure(T("TNX005", m=sc["manager"], e=e))
            return
        finally:
            shutil.rmtree(tmp, ignore_errors=True)
        items = ab.abgleich(plan, soll, ist, data.get("alle", False))
        for x in items:
            msg = "%s – %s: %s" % (ab.area_name(x["area"]), x["object"], x["text"])
            {"deviation": self.log_failure, "note": self.log_warning}.get(x["kind"], self.log_info)(msg)
        na = sum(1 for x in items if x["kind"] == "deviation")
        if not na:
            self.log_success(T("TNX006", n=n, v=ab._s(soll.get("v"))))
        return ab.bericht(items, ab.T("TNC075", s=site.slug, v="v%s" % ab._s(soll.get("v"))))


class CfmExport(Script):
    """Planung der Site als wizard.json für den Konfigurations-Wizard (TODO 113, DT2.11): Plan über das ORM wie
    cfm-Abgleich, Umsetzung mit wizard_from_plan() aus tools/netbox-export.py ("export_tool" in der Einstellung,
    sonst /opt/cfm/netbox-export.py). Braucht keinen Manager und keinen Eintrag unter "sites"."""
    class Meta:
        name = "cfm-Export"
        description = T("TNX014")
        commit_default = False

    site = ObjectVar(model=Site, description=T("TNX002"))

    def run(self, data, commit):  # pragma: no cover - braucht NetBox
        try:
            with open(CONFIG, encoding="utf-8") as f:
                cfg = json.load(f)
        except (OSError, ValueError):
            cfg = {}
        site = data["site"]
        sc = (cfg.get("sites") or {}).get(site.slug) or {}
        ex = lade_tool(cfg.get("export_tool", "/opt/cfm/netbox-export.py"), "cfm_netbox_export")
        set_lang(cfg.get("lang"))
        _tools_lang(ex, getattr(ex, "ab", None))
        return export_text(ex, plan_from_orm(site, sc.get("vlan_group")), self.log_warning)


def export_text(ex, plan, warn):
    """wizard.json-Text aus einem Plan (für cfm-Export und die Tests); Hinweise gehen an warn."""
    notes = []
    w = ex.wizard_from_plan(plan, notes)
    for n in notes:
        warn(T("TNX015", t=n))
    return json.dumps(w, indent=2, ensure_ascii=False) + "\n"


def ist_aenderungen(devs, soll):
    """Was cfm-Ist schreiben würde (DT2.8, wie ist_update in netbox-import.py). devs = {Gerätename: {"cf": {..},
    "serial": .., "ifs": {Port: cfm_live_neighbor}}} aus NetBox, soll = ist_soll(ist) aus netbox-import.py.
    -> (änderungen, hinweise): [("dev", name, {Feld: Wert}, serial|None) | ("if", name, port, wert)]"""
    ch, hin = [], []
    for n, w in sorted(soll.items()):
        d = devs.get(n)
        if d is None:
            continue  # neues Gerät: Start-Import bzw. --adopt-plan
        cf = {k: v for k, v in w["cf"].items() if ((d.get("cf") or {}).get(k) or None) != v}
        ser = None
        if w["serial"] and not d.get("serial"):
            ser = w["serial"]
        elif w["serial"] and d.get("serial") != w["serial"]:
            hin.append(T("TNX013", d=n, nb=d.get("serial"), g=w["serial"]))
        if cf or ser:
            ch.append(("dev", n, cf, ser))
        for p, have in sorted((d.get("ifs") or {}).items()):
            want = w["neighbor"].get(p) or None
            if (have or None) != want:
                ch.append(("if", n, p, want))
    return ch, hin


def _ist_cf_anlegen(imp_mod):  # pragma: no cover - braucht NetBox
    """Custom Fields cfm_live_* anlegen, falls sie fehlen (NetBox 4: object_types, 3.7: content_types); die Namen bis
    0.9.0 (cfm_ist_*) vorher umbenennen - CustomField.save() zieht die Werte an den Objekten mit."""
    from django.contrib.contenttypes.models import ContentType
    from extras.models import CustomField
    label = {n: lb for n, lb, _ in imp_mod.IST_CF}
    for alt, neu in imp_mod.IST_CF_ALT.items():
        cf = CustomField.objects.filter(name=alt).first()
        if cf and not CustomField.objects.filter(name=neu).exists():
            cf.name, cf.label = neu, label[neu]
            cf.save()
    for name, label, ot in imp_mod.IST_CF:
        cf, neu = CustomField.objects.get_or_create(name=name, defaults={"label": label, "type": "text"})
        if neu:
            app, model = ot.split(".")
            try:
                from core.models import ObjectType
                cf.object_types.add(ObjectType.objects.get(app_label=app, model=model))
            except ImportError:
                cf.content_types.add(ContentType.objects.get(app_label=app, model=model))


class CfmIst(Script):
    class Meta:
        name = "cfm-Ist"
        description = T("TNX007")
        commit_default = True

    site = ObjectVar(model=Site, description=T("TNX002"))

    def run(self, data, commit):  # pragma: no cover - braucht NetBox
        from dcim.models import Device, Interface
        with open(CONFIG, encoding="utf-8") as f:
            cfg = json.load(f)
        site = data["site"]
        sc = (cfg.get("sites") or {}).get(site.slug)
        if not sc:
            self.log_failure(T("TNX004", s=site.slug, f=CONFIG))
            return
        ab = lade_tool(tool_pfad(cfg))
        im = lade_tool(cfg.get("import_tool", "/opt/cfm/netbox-import.py"), "cfm_netbox_import")
        set_lang(cfg.get("lang"))
        _tools_lang(ab, im, getattr(im, "ab", None))
        tmp = tempfile.mkdtemp(prefix="cfm-nb-")
        try:
            ab.fetch_state_lesend(sc["manager"], int(sc.get("port", 22)), tmp, cfg.get("key"), cfg.get("known_hosts"))
            soll_cfm, ist = ab.load_state(tmp)
        except Exception as e:
            self.log_failure(T("TNX005", m=sc["manager"], e=e))
            return
        finally:
            shutil.rmtree(tmp, ignore_errors=True)
        _ist_cf_anlegen(im)
        objs = {d.name: d for d in Device.objects.filter(site=site)}
        devs = {}
        for n, d in objs.items():
            ifs = {i.name: (i.custom_field_data or {}).get("cfm_live_neighbor") for i in Interface.objects.filter(device=d)}
            devs[n] = {"cf": dict(d.custom_field_data or {}), "serial": d.serial or "", "ifs": ifs}
        ch, hin = ist_aenderungen(devs, im.ist_soll(ist))
        for h in hin:
            self.log_warning(h)
        for c in ch:
            d = objs[c[1]]
            if c[0] == "dev":
                d.snapshot()
                d.custom_field_data.update(c[2])
                if c[3]:
                    d.serial = c[3]
                d.save()
                self.log_info(T("TNX008", d=c[1], f=", ".join(sorted(list(c[2]) + (["serial"] if c[3] else [])))))
            else:
                i = Interface.objects.get(device=d, name=c[2])
                i.snapshot()
                i.custom_field_data["cfm_live_neighbor"] = c[3]
                i.save()
                self.log_info(T("TNX009", d=c[1], p=c[2], n=c[3] or T("TNI031")))
        self.log_success(T("TNX011", n=len(ch), p="" if commit else T("TNX012"), v=ab._s(soll_cfm.get("v"))))
