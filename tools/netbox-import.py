#!/usr/bin/env python3
"""netbox-import – einmaliger Start-Import cfm -> NetBox (TODO 55 Baustein 2, DT2.3).

Liest dieselben Daten wie tools/netbox-compare.py (Soll von $cfmNetbox, Ist aus status.dat und export.rsc) und legt
in NetBox an, was dort fehlt: Custom Fields, Site, Hersteller, Gerätetypen und -rollen, VLANs, Prefixe, Geräte,
Interfaces (mit cfm_port, 802.1Q-Modus, LAG), Kabel, IP-Adressen (samt primary IPv4) und Tunnel. Danach wird in NetBox
gepflegt und mit netbox-compare.py verglichen.

Vorhandenes wird nie geändert oder gelöscht, nur leere Felder werden gefüllt (Seriennummer, cfm_role,
cfm_port_default, cfm_port, 802.1Q-Modus, LAG, DNS-Name, Zuordnung einer Adresse, primary IPv4). Ein zweiter Lauf
legt nichts mehr an. Ohne --write zeigt das Tool nur, was es täte (NetBox wird dabei nur gelesen).

Aufruf (aus dem Wurzelverzeichnis des Repos):
  tools/netbox-import.py --site <slug> --manager admin@192.168.10.2 --netbox https://netbox.example --token-file <f>
  tools/netbox-import.py … --write                 # wirklich anlegen (Token mit Schreibrecht)
  tools/netbox-import.py --site <slug> --state <verz> --save-plan plan.json   # ohne NetBox: nur der Plan
Optionen wie netbox-compare.py: --state, --manager, --port, --base, --ver, --vlan-group, --ca, --insecure.
Regelmäßiges Update (TODO 55, DT2.4):
  tools/netbox-import.py --site <slug> --manager … --netbox … --token-file <f> --live
      pflegt nur Ist-Felder (Custom Fields cfm_live_ros, cfm_live_seen am Gerät, cfm_live_neighbor am Interface; bis 0.9.0 cfm_ist_*, --live benennt sie um; leere
      Seriennummer), zeigt neue Objekte (wie der Probelauf) und die Abweichungen des Plans (wie netbox-compare.py);
      Plan-Felder bleiben, wie sie sind. Für einen Timer oder ein geplantes Custom Script.
  … --live --adopt-plan    legt die neuen Objekte zusätzlich an und füllt leere Plan-Felder (wie --write);
      abweichende Plan-Werte bleiben stehen und erscheinen im Bericht.
  … --overwrite            (mit --write oder --live --adopt-plan, sonst nur gezeigt) ersetzt auch
      abweichende Plan-Werte durch die aus cfm: cfm_role, cfm_port_default, cfm_port, 802.1Q-Modus samt VLANs, LAG,
      DNS-Name, Rolle und Interface einer Adresse, primary IPv4 (Zeilen mit "≠ … alt -> neu"). Seriennummer nie.
  --read-only/--key/--known-hosts wie netbox-compare.py (User cfm-netbox).
Exit-Code: 0 = gelaufen, 1 = (--live) Abweichungen im Plan, 2 = Fehler.
"""
import datetime
import argparse
import importlib.util
import ipaddress
import json
import os
import re
import shutil
import sys
import tempfile
import urllib.error

HERE = os.path.dirname(os.path.abspath(__file__))
# netbox-compare.py (bis 0.9.0 netbox-abgleich.py: Kopie mit altem Stand daneben geht auch)
_ab = os.path.join(HERE, "netbox-compare.py")
if not os.path.exists(_ab):
    _ab = os.path.join(HERE, "netbox-abgleich.py")
_spec = importlib.util.spec_from_file_location("nbabgleich", _ab)
ab = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(ab)

_s = ab._s

# --- cfm-i18n: erzeugt von tools/i18n.py embed aus cfm/i18n/*.tsv, nicht von Hand ändern ---
_I18N = {
    'de': {
        'TNC084': 'DATEI',
        'TNC087': 'als User cfm-netbox (nur Lesen, global.rsc netbox)',
        'TNC088': 'SSH-Schlüssel (z.B. für cfm-netbox)',
        'TNC091': 'API-Token fehlt (--token-file oder NETBOX_TOKEN)',
        'TNC094': '--state oder --manager angeben',
        'TNC095': 'FEHLER: {e}',
        'TNC096': 'Ausgabesprache (de, en; sonst CFM_LANG bzw. Locale)',
        'TNI001': '{n} {p}: steht im Hostfile, das Gerät hat keinen solchen Port - nicht angelegt',
        'TNI002': 'Kabel {a}:{ai} - {b}:{bi} ({q}): Port schon belegt ({u}) - nicht angelegt',
        'TNI003': '{n} {p}: links "{l}" ohne Gegenport (kein LLDP) - Kabel nicht angelegt',
        'TNI004': '# Entwurf aus cfm (tools/netbox-import.py --type-yaml), Ports von {d}. Vor einem Pull-Request prüfen:',
        'TNI005': '# Geschwindigkeit je Port (hier aus dem Namen geschätzt), PoE (poe_mode/poe_type), wifi-Interfaces,',
        'TNI006': '# power-ports aus dem Datenblatt; USB/microSD hat NetBox nicht als Komponente -> nur in comments.',
        'TNI007': '#     maximum_draw: <W aus dem Datenblatt>',
        'TNI008': 'Gerätetyp für {m}: mehrere passen ({c}), nehme {t}',
        'TNI009': 'Gerätetyp {m}{r} (nicht in NetBox{p})',
        'TNI010': ', {n} Interface-Vorlagen aus {d}',
        'TNI011': ', ohne Interface-Vorlagen',
        'TNI012': 'Hersteller MikroTik',
        'TNI013': 'Geräterolle {r}',
        'TNI014': 'VLAN-Gruppe {g} gibt es in NetBox nicht',
        'TNI015': 'cfm: Netze, die auch andere Standorte nutzen',
        'TNI016': 'Prefix {p} gehört zu einer anderen Site - Prefix und Adressen übersprungen; nutzen mehrere Standorte das Netz: --vrf <name> --vrf-net {p} (DT2.6)',
        'TNI017': 'Gerät {n}',
        'TNI018': 'Gerät {n} primary IPv4 {ip}',
        'TNI019': 'Kabel {a}:{ai} - {b}:{bi}: ein Ende hat schon ein Kabel',
        'TNI020': 'Kabel {a}:{ai} - {b}:{bi}',
        'TNI021': 'DNS-Name',
        'TNI022': 'Rolle',
        'TNI023': 'NetBox vor 3.7 ohne VPN-Modul: Tunnel nicht angelegt',
        'TNI024': 'cfm-Standortkopplung (WireGuard)',
        'TNI025': 'Tunnel {t} an {n} {i}',
        'TNI026': 'Custom Field {o} gibt es neben {n} - das alte bitte von Hand löschen',
        'TNI027': 'Site {s} fehlt in NetBox - erst den Start-Import',
        'TNI028': 'Gerät {n}: Seriennummer in NetBox {nb}, am Gerät {d} (Plan bleibt)',
        'TNI029': 'Ist {n}: {f}',
        'TNI030': 'Ist {n} {p}: Nachbar {x}',
        'TNI031': '(keiner)',
        'TNI032': ' (davon {n} Werte {w})',
        'TNI033': 'überschrieben',
        'TNI034': 'zu überschreiben',
        'TNI035': 'Start-Import cfm -> NetBox (TODO 55 Baustein 2), mit --live regelmäßig',
        'TNI036': 'Slug der NetBox-Site (wird angelegt, wenn sie fehlt)',
        'TNI037': 'URL der NetBox (ohne: nur den Plan bauen)',
        'TNI038': 'VRF für Netze, die auch andere Standorte nutzen (DT2.6), mit --vrf-net',
        'TNI039': 'Netz in die VRF legen (mehrfach), z.B. 192.168.88.0/24',
        'TNI040': 'wirklich anlegen (sonst Probelauf)',
        'TNI041': 'VERZ',
        'TNI042': 'für neu angelegte Gerätetypen je einen Entwurf im Format der Device-Type-Library schreiben (auch im Probelauf)',
        'TNI044': 'regelmäßig: nur Ist-Felder pflegen, Neues und Abweichungen zeigen',
        'TNI045': 'mit --live: neue Objekte anlegen, leere Plan-Felder füllen',
        'TNI046': 'auch abweichende Plan-Werte durch die aus cfm ersetzen (mit --write bzw. --live --adopt-plan)',
        'TNI049': 'known_hosts-Datei für --read-only',
        'TNI051': '--vrf und --vrf-net nur zusammen',
        'TNI053': 'Plan aus cfm {v}: {d} Geräte, {i} Interfaces, {c} Kabel, {vl} VLANs, {p} Prefixe, {a} Adressen, {t} Tunnel',
        'TNI054': '  ! {n}: kein Ist vom Gerät - Modell, Ports und Kabel fehlen, nur MGMT-Adresse',
        'TNI056': '--adopt-plan nur mit --live (sonst --write)',
        'TNI057': 'NetBox {a}.{b}, Site {s} - neue Objekte und leere Plan-Felder {x}',
        'TNI058': '(lege an)',
        'TNI059': '(nur gezeigt, --adopt-plan legt an)',
        'TNI060': '{n} angelegt',
        'TNI061': '{n} neu',
        'TNI062': '{n} anzulegen',
        'TNI063': '{n} ergänzt',
        'TNI064': '{n} zu ergänzen',
        'TNI065': 'Site {s} fehlt in NetBox - erst der Start-Import (--write) oder --adopt-plan',
        'TNI066': 'Ist-Felder',
        'TNI067': '{n} Objekte mit neuem Ist',
        'TNI068': 'Plan in NetBox <-> cfm {v} (Abweichungen bleiben im Plan stehen)',
        'TNI069': 'NetBox {a}.{b}, Site {s} - {x}',
        'TNI070': 'schreibe',
        'TNI071': 'Probelauf (nichts wird angelegt)',
        'TNI072': '  Entwurf für die Device-Type-Library: {f}',
        'TNI073': 'Mit --write anlegen (Token mit Schreibrecht), danach tools/netbox-compare.py.',
        'TNI074': 'FEHLER: NetBox {c} {r}: {b}',
        'TNI075': '{n} {p}: mehrere Nachbarn ({s}) - kein Kabel zu einem Gerät außerhalb von cfm',
        'TNI076': '{n} {p}: Nachbar {s} - in NetBox kein eindeutiges Gerät mit passendem Interface (Name oder MAC), kein Kabel',
        'TNI077': 'Kabel {a}:{ai} - {b}:{bi} (Gerät außerhalb von cfm, über den Namen)',
        'TNI078': 'Kabel {a}:{ai} - {b}:{bi} (Gerät außerhalb von cfm, über die MAC)',
    },
    'en': {
        'TNC084': 'FILE',
        'TNC087': 'as user cfm-netbox (read only, global.rsc netbox)',
        'TNC088': 'SSH key (e.g. for cfm-netbox)',
        'TNC091': 'API token missing (--token-file or NETBOX_TOKEN)',
        'TNC094': 'give --state or --manager',
        'TNC095': 'ERROR: {e}',
        'TNC096': 'output language (de, en; otherwise CFM_LANG or locale)',
        'TNI001': '{n} {p}: in the hostfile, the device has no such port - not created',
        'TNI002': 'cable {a}:{ai} - {b}:{bi} ({q}): port already in use ({u}) - not created',
        'TNI003': '{n} {p}: links "{l}" without a peer port (no LLDP) - cable not created',
        'TNI004': '# draft from cfm (tools/netbox-import.py --type-yaml), ports of {d}. Check before a pull request:',
        'TNI005': '# speed per port (estimated from the name here), PoE (poe_mode/poe_type), wifi interfaces,',
        'TNI006': '# power-ports from the datasheet; NetBox has no component for USB/microSD -> only in comments.',
        'TNI007': '#     maximum_draw: <W from the datasheet>',
        'TNI008': 'device type for {m}: several match ({c}), taking {t}',
        'TNI009': 'device type {m}{r} (not in NetBox{p})',
        'TNI010': ', {n} interface templates from {d}',
        'TNI011': ', without interface templates',
        'TNI012': 'manufacturer MikroTik',
        'TNI013': 'device role {r}',
        'TNI014': 'VLAN group {g} does not exist in NetBox',
        'TNI015': 'cfm: networks that other sites use too',
        'TNI016': 'prefix {p} belongs to another site - prefix and addresses skipped; if several sites use the network: --vrf <name> --vrf-net {p} (DT2.6)',
        'TNI017': 'device {n}',
        'TNI018': 'device {n} primary IPv4 {ip}',
        'TNI019': 'cable {a}:{ai} - {b}:{bi}: one end already has a cable',
        'TNI020': 'cable {a}:{ai} - {b}:{bi}',
        'TNI021': 'DNS name',
        'TNI022': 'role',
        'TNI023': 'NetBox before 3.7 without VPN module: tunnels not created',
        'TNI024': 'cfm site coupling (WireGuard)',
        'TNI025': 'tunnel {t} on {n} {i}',
        'TNI026': 'custom field {o} exists next to {n} - please delete the old one by hand',
        'TNI027': 'site {s} missing in NetBox - run the initial import first',
        'TNI028': 'device {n}: serial number in NetBox {nb}, on the device {d} (plan stays)',
        'TNI029': 'live {n}: {f}',
        'TNI030': 'live {n} {p}: neighbor {x}',
        'TNI031': '(none)',
        'TNI032': ' (of these {n} values {w})',
        'TNI033': 'overwritten',
        'TNI034': 'to overwrite',
        'TNI035': 'initial import cfm -> NetBox (TODO 55 part 2), with --live regularly',
        'TNI036': 'slug of the NetBox site (created if missing)',
        'TNI037': 'URL of the NetBox (without: only build the plan)',
        'TNI038': 'VRF for networks that other sites use too (DT2.6), with --vrf-net',
        'TNI039': 'put a network into the VRF (repeatable), e.g. 192.168.88.0/24',
        'TNI040': 'really create (otherwise dry run)',
        'TNI041': 'DIR',
        'TNI042': 'write a draft in the format of the device type library for each new device type (also in a dry run)',
        'TNI044': 'regularly: only maintain the live fields, show new objects and deviations',
        'TNI045': 'with --live: create new objects, fill empty plan fields',
        'TNI046': 'also replace differing plan values with those from cfm (with --write or --live --adopt-plan)',
        'TNI049': 'known_hosts file for --read-only',
        'TNI051': '--vrf and --vrf-net only together',
        'TNI053': 'plan from cfm {v}: {d} devices, {i} interfaces, {c} cables, {vl} VLANs, {p} prefixes, {a} addresses, {t} tunnels',
        'TNI054': '  ! {n}: no live state from the device - model, ports and cables missing, only the MGMT address',
        'TNI056': '--adopt-plan only with --live (otherwise --write)',
        'TNI057': 'NetBox {a}.{b}, site {s} - new objects and empty plan fields {x}',
        'TNI058': '(creating)',
        'TNI059': '(only shown, --adopt-plan creates them)',
        'TNI060': '{n} created',
        'TNI061': '{n} new',
        'TNI062': '{n} to create',
        'TNI063': '{n} completed',
        'TNI064': '{n} to complete',
        'TNI065': 'site {s} missing in NetBox - first the initial import (--write) or --adopt-plan',
        'TNI066': 'live fields',
        'TNI067': '{n} objects with a new live state',
        'TNI068': 'plan in NetBox <-> cfm {v} (deviations stay in the plan)',
        'TNI069': 'NetBox {a}.{b}, site {s} - {x}',
        'TNI070': 'writing',
        'TNI071': 'dry run (nothing is created)',
        'TNI072': '  draft for the device type library: {f}',
        'TNI073': 'create with --write (token with write permission), then tools/netbox-compare.py.',
        'TNI074': 'ERROR: NetBox {c} {r}: {b}',
        'TNI075': '{n} {p}: several neighbors ({s}) - no cable to a device outside of cfm',
        'TNI076': '{n} {p}: neighbor {s} - no unique device with a matching interface in NetBox (name or MAC), no cable',
        'TNI077': 'cable {a}:{ai} - {b}:{bi} (device outside of cfm, by name)',
        'TNI078': 'cable {a}:{ai} - {b}:{bi} (device outside of cfm, by MAC)',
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

CF = [("cfm_role", "cfm-Rollen", "dcim.device"), ("cfm_port_default", "cfm-Portprofil (Standard)", "dcim.device"),
      ("cfm_port", "cfm-Portprofil", "dcim.interface")]
# Ist-Felder (--live): nur von cfm geschrieben, nie Plan; seit 0.9.1 englisch (DG1.7.2)
IST_CF = [("cfm_live_ros", "cfm live: RouterOS", "dcim.device"), ("cfm_live_seen", "cfm live: last seen", "dcim.device"),
          ("cfm_live_neighbor", "cfm live: neighbor (LLDP/MNDP)", "dcim.interface")]
# Namen bis 0.9.0 -> neue: umbenennen, NetBox zieht die Werte an den Objekten mit
IST_CF_ALT = {"cfm_ist_ros": "cfm_live_ros", "cfm_ist_seen": "cfm_live_seen", "cfm_ist_nachbar": "cfm_live_neighbor"}
ROLLEN = [("router", "Router"), ("switch", "Switch"), ("capsman", "Access Point"), ("ap", "Access Point"),
          ("cap", "Access Point"), ("manager", "Manager")]


def slug(s):
    s = str(s).translate(str.maketrans("¹²³⁴⁵⁶⁷⁸⁹⁰", "1234567890")).replace("+", "-plus-")  # be³ -> be3, + -> plus, wie die Library
    return re.sub(r"-+", "-", re.sub(r"[^a-z0-9_]+", "-", s.lower())).strip("-") or "x"


def if_typ(name):
    n = name.lower()
    for pre, t in (("qsfp28", "100gbase-x-qsfp28"), ("qsfpplus", "40gbase-x-qsfpp"), ("sfp28", "25gbase-x-sfp28"),
                   ("sfp-sfpplus", "10gbase-x-sfpp"), ("sfpplus", "10gbase-x-sfpp"), ("sfp", "1000base-x-sfp"),
                   ("combo", "1000base-t"), ("ether", "1000base-t")):
        if n.startswith(pre):
            return t
    return "other"


def nb_rolle(roles):
    rs = ab._roles(roles)
    for k, name in ROLLEN:
        if k in rs:
            return name
    return "Netzwerkgerät"


# ---------------------------------------------------------------- Plan aus cfm (Format wie plan_from_netbox)

def plan_from_cfm(soll, ist, site):
    """-> Plan im Format von netbox-compare.plan_from_netbox, dazu "notes" (Übersprungenes) und je Adresse "desc".
    Ein Abgleich dieses Plans gegen dasselbe Soll/Ist ergibt keine Abweichung."""
    inv = soll.get("inv") or {}
    hosts = soll.get("hosts") or {}
    g = soll.get("g") or {}
    dom = _s(g.get("domain"))
    mgmt = _s(g.get("mgmtVlan"))
    plan = {"site": site, "devices": {}, "interfaces": {}, "cables": [], "vlans": {}, "prefixes": {}, "ips": [],
            "tunnels": {}, "notes": []}
    nets = []
    for vid, v in (soll.get("vlans") or {}).items():
        plan["vlans"][str(vid)] = _s(v.get("name"))
        if v.get("net"):
            n = ipaddress.ip_network(v["net"], strict=False)
            nets.append(n)
            plan["prefixes"][str(n)] = int(vid)
    wg = soll.get("wg") or {}
    wg_on = bool(wg.get("peers")) and not isinstance(wg.get("peers"), list)
    if wg_on and wg.get("net"):
        n = ipaddress.ip_network(wg["net"], strict=False)
        nets.append(n)
        plan["prefixes"][str(n)] = None

    def mit_maske(addr):
        h = ab._host(addr)
        try:
            ip = ipaddress.ip_address(h)
        except ValueError:
            return None
        for n in nets:
            if ip in n:
                return "%s/%d" % (h, n.prefixlen)
        return addr if "/" in str(addr) else "%s/32" % h

    # --- Geräte und Interfaces ---
    for n, s in sorted(inv.items()):
        st = (ist.get(n) or {}).get("status") or {}
        ex = (ist.get(n) or {}).get("export") or {}
        h = hosts.get(n) or {}
        ports = h.get("ports") or {}
        serial = _s(st.get("serial") or s.get("serial"))
        if serial.startswith("SERIAL-"):
            serial = ""
        plan["devices"][n] = {
            "serial": serial, "model": _s(st.get("model")), "part": "", "rb": _s(st.get("rb")), "nbrole": nb_rolle(s.get("role")),
            "role": ",".join(sorted(ab._roles(s.get("role")))), "port_default": _s((ports.get("*") or {}).get("spec")) or None,
            "ip": _s(s.get("ip")) or None, "status": "active"}
        eth = list(st.get("eth") or [])
        if not eth and ex:
            eth = sorted(set(ex.get("eth_set") or []) | {p for p in (ex.get("bports") or {}) if p not in (ex.get("bonds") or {})})
        ren = {v: k for k, v in (ex.get("ren") or {}).items()}
        sp = ab.soll_ports(soll, n, eth)
        slaves = h.get("slaves") or {}
        if isinstance(slaves, list):
            slaves = {}
        bonds = set(h.get("bonds") or {}) | set(slaves.values()) | set(ex.get("bonds") or {})
        ifs = {}

        def iface(name, typ, se=None, spec=None):
            e = {"type": typ, "enabled": True, "mode": None, "untag": None, "tag": [], "lag": None, "spec": spec}
            if se and "bond" in se:
                e["lag"] = se["bond"]
            r = ab._resolved(se)
            if r:
                e["enabled"] = not r["disabled"]
                if r["bridge"]:
                    e["mode"] = "tagged" if r["tag"] else "access"
                    e["untag"] = r["untag"]
                    e["tag"] = sorted(r["tag"])
            ifs[name] = e
        for b in sorted(bonds):
            pe = ports.get(b)
            iface(b, "lag", pe, _s((pe or {}).get("spec")) or None)
        for p in eth:
            if p in ifs:
                continue
            pe = ports.get(p) if p != "*" else None
            spec = _s(pe.get("spec")) or None if pe else None
            iface(p, if_typ(ren.get(p, p)), sp.get(p), spec)
        for p in sorted(set(ports) - set(ifs) - {"*"}):
            if p not in eth and eth:
                plan["notes"].append(T("TNI001", n=n, p=p))
            elif not eth:
                pe = ports[p]
                iface(p, if_typ(p), pe, _s(pe.get("spec")) or None)
        virt = {}
        for addr, ifn in ex.get("ips") or []:
            if ifn and ifn not in ifs:
                virt[ifn] = "bridge" if ifn == "bridge" else "virtual"
        for w in ex.get("wg") or []:
            if w not in ifs:
                virt[w] = "virtual"
        if s.get("ip") and not ex and mgmt:
            virt.setdefault("vlan" + mgmt, "virtual")
        for v, t in virt.items():
            iface(v, t)
        plan["interfaces"][n] = ifs

    # --- Kabel: links im Hostfile, sonst LLDP/MNDP; nur zwischen Geräten im Inventar ---
    used, seen = {}, set()

    def kabel(a, ai, b, bi, quelle):
        if b not in inv or bi not in plan["interfaces"].get(b, {}) or ai not in plan["interfaces"].get(a, {}):
            return
        key = frozenset([(a, ai), (b, bi)])
        if key in seen:
            return
        if (a, ai) in used or (b, bi) in used:
            plan["notes"].append(T("TNI002", a=a, ai=ai, b=b, bi=bi, q=quelle, u=used.get((a, ai)) or used.get((b, bi))))
            return
        seen.add(key)
        used[(a, ai)] = "%s:%s" % (b, bi)
        used[(b, bi)] = "%s:%s" % (a, ai)
        plan["cables"].append([a, ai, b, bi])
    nbs, nbx = {}, {}
    for n in inv:
        for e in ((ist.get(n) or {}).get("status") or {}).get("nb") or []:
            if len(e) >= 3:
                nbs.setdefault(n, {}).setdefault(e[0], []).append((e[1], e[2]))
                # TODO 112: Identität, Port, MAC ([3] = "m"MAC) für Kabel zu Geräten außerhalb von cfm
                mac = str(e[3])[1:].upper() if len(e) > 3 and str(e[3]).startswith("m") else ""
                nbx.setdefault(n, {}).setdefault(e[0], []).append((_s(e[1]), _s(e[2]), mac))
    for n in sorted(inv):
        for p, l in sorted(((hosts.get(n) or {}).get("links") or {}).items()):
            l = _s(l)
            if l == "-" or not l:
                continue
            if ":" in l:
                b, bi = l.split(":", 1)
                kabel(n, p, b, bi, "links")
            else:
                cand = [x for x in nbs.get(n, {}).get(p, []) if x[0] == l and x[1]]
                if cand:
                    kabel(n, p, l, cand[0][1], "links+LLDP")
                else:
                    plan["notes"].append(T("TNI003", n=n, p=p, l=l))
    for n in sorted(nbs):
        links = (hosts.get(n) or {}).get("links") or {}
        for p, xs in sorted(nbs[n].items()):
            if p in links:
                continue
            for b, bi in xs:
                if b in inv and bi:
                    kabel(n, p, b, bi, "LLDP")

    # --- Kabel zu Geräten außerhalb von cfm (TODO 112): nur Kandidaten, aufgelöst gegen NetBox im Importer ---
    # [gerät, port, identität, gegenport, mac, quelle]; links "<gerät>:<port>" bzw. "<gerät>" geht vor LLDP/MNDP
    plan["ext"] = []
    for n in sorted(inv):
        links = (hosts.get(n) or {}).get("links") or {}
        for p in sorted(set(links) | set(nbx.get(n, {}))):
            if (n, p) in used or p not in plan["interfaces"].get(n, {}):
                continue
            seen = [x for x in nbx.get(n, {}).get(p, []) if x[0] not in inv]
            l = _s(links.get(p)) if p in links else None
            if l == "-" or (l and l.split(":", 1)[0] in inv):
                continue
            if l:
                b, bi = (l.split(":", 1) + [""])[:2]
                m = [x for x in seen if ab.same_neighbor((x[0], x[1]), (b, bi))]
                plan["ext"].append([n, p, b, bi or (m[0][1] if len(m) == 1 else ""), m[0][2] if len(m) == 1 else "", "links"])
            elif any(x[0] in inv for x in nbx.get(n, {}).get(p, [])):
                continue
            elif len({(x[0].lower(), x[2]) for x in seen}) > 1:
                plan["notes"].append(T("TNI075", n=n, p=p, s=", ".join(sorted({x[0] or x[2] for x in seen}))))
            elif seen:
                plan["ext"].append([n, p, seen[0][0], seen[0][1], seen[0][2], "LLDP"])

    # --- IP-Adressen ---
    on_dev = {}
    for n in sorted(inv):
        for addr, ifn in ((ist.get(n) or {}).get("export") or {}).get("ips") or []:
            on_dev.setdefault(ab._host(addr), []).append((n, ifn, addr))
    ips = {}

    def ip(addr, dev=None, ifn=None, role=None, dns="", desc=""):
        a = mit_maske(addr)
        if not a:
            return
        h = ab._host(a)
        e = ips.get(h)
        if e is None:
            ips[h] = {"addr": a, "dns": dns, "dev": dev, "if": ifn, "role": role, "desc": desc}
            return
        if dns and not e["dns"]:
            e["dns"] = dns
        if desc and not e["desc"]:
            e["desc"] = desc
    for h, xs in sorted(on_dev.items()):
        devs = {d for d, _, _ in xs}
        if len(devs) > 1:
            ip(xs[0][2], role="vrrp" if any(f.startswith("vrrp") for _, f, _ in xs) else "vip",
               desc="auf " + ", ".join(sorted(devs)))
        else:
            d, f, a = xs[0]
            ip(a, d, f, "vrrp" if f.startswith("vrrp") else None)
    for n, s in sorted(inv.items()):
        if s.get("ip"):
            h = _s(s["ip"])
            if h in ips:
                if not ips[h]["dns"]:
                    ips[h]["dns"] = "%s.%s" % (n, dom) if dom else n
            elif mgmt:
                ip(h, n, "vlan" + mgmt, dns="%s.%s" % (n, dom) if dom else n, desc="MGMT")
    for vid, v in sorted((soll.get("vlans") or {}).items()):
        if v.get("gw") and v.get("l3", True):
            ip(v["gw"], desc="Gateway VLAN %s" % vid)
    for l in soll.get("leases") or []:
        if l.get("ip"):
            nm = _s(l.get("name"))
            ip(l["ip"], dns="%s.%s" % (nm, dom) if dom else nm, desc="cfm-Lease %s" % _s(l.get("mac")))
    if wg_on:
        if wg.get("router"):
            ip(wg["router"], desc="WireGuard Router")
        for pn, a in sorted((wg.get("peers") or {}).items()):
            ip(a, dns=pn, desc="WireGuard Peer %s" % pn)
    plan["ips"] = [ips[h] for h in sorted(ips, key=lambda x: tuple(int(o) for o in x.split(".")) if re.match(r"^[\d.]+$", x) else (999,))]

    # --- Tunnel: Standortkopplung ---
    sites = wg.get("sites") or {}
    if isinstance(sites, list):
        sites = {}
    plan["tunnel_status"] = {}
    for sn, sd in sorted(sites.items()):
        tn = "wg-site-" + sn
        plan["tunnels"][tn] = [n for n in sorted(inv) if tn in (((ist.get(n) or {}).get("export") or {}).get("wg") or [])]
        plan["tunnel_status"][tn] = "planned" if sd.get("prepared") else "active"
    return plan


# ---------------------------------------------------------------- Schreiben

def _natkey(s):
    """ether2 vor ether10"""
    return [int(x) if x.isdigit() else x for x in re.split(r"(\d+)", s)]


def typ_yaml(t):
    """Entwurf einer Datei für die Device-Type-Library (netbox-community/devicetype-library) - von Hand prüfen und
    ergänzen: Port-Geschwindigkeiten (aus dem Namen geschätzt), PoE, wifi, Netzteil, Gewicht, Datenblatt-Link."""
    L = ["---", T("TNI004", d=t["dev"]),
         T("TNI005"),
         T("TNI006"),
         "manufacturer: MikroTik", "model: %s" % _yq(t["model"]), "slug: %s" % t["slug"]]
    if t["part_number"]:
        L.append("part_number: %s" % _yq(t["part_number"]))
    L += ["u_height: 0", "is_full_depth: false", "airflow: passive", "interfaces:"]
    for name, typ in t["interfaces"]:
        L += ["  - name: %s" % _yq(name), "    type: %s" % typ]
    L += ["# power-ports:", "#   - name: DC", "#     type: dc-terminal", T("TNI007"),
          "comments: '[%s Datasheet](https://mikrotik.com/product/<seite>)'" % (t["part_number"] or t["model"]).replace("'", "")]
    return "\n".join(L) + "\n"


def _prefix_site(o):
    """Site-ID eines Prefix (ab NetBox 4.2 über scope, davor site); None ohne Site"""
    if o.get("scope_type") == "dcim.site" or (o.get("scope") and not o.get("scope_type")):
        return (o.get("scope") or {}).get("id") or o.get("scope_id")
    s = o.get("site")
    return s.get("id") if isinstance(s, dict) else s


def _yq(s):
    s = str(s)
    return "'%s'" % s.replace("'", "''") if re.search(r"[:#'\"{}\[\],&*?|<>=!%@`]|^\s|\s$", s) else s


class Importer:
    def __init__(self, nb, site, schreiben=False, vlan_group=None, out=None, vrf=None, vrf_netze=(), ueber=False):
        self.nb = nb
        # TODO 55: abweichende Plan-Werte durch die aus cfm ersetzen (nur auf Wunsch, --overwrite)
        self.ueber = ueber
        self.ueberschrieben = 0
        self.site = site
        self.schreiben = schreiben
        self.vlan_group = vlan_group
        # DT2.6: Netze, die mehrere Standorte gleich nutzen (z.B. Onboarding, WireGuard-Admin), je Standort in eine VRF
        self.vrf = vrf
        self.vrf_netze = [ipaddress.ip_network(n, strict=False) for n in vrf_netze]
        self.vrf_id = None
        self.out = out or sys.stdout
        self.neu = 0
        self.ergaenzt = 0
        self.fake = 0
        self._typen = None
        self.neue_typen = []   # für --type-yaml: [{model, slug, part_number, interfaces: [(name, typ)], dev}]
        st = nb.status()
        m = re.match(r"(\d+)\.(\d+)", str(st.get("netbox-version", "")))
        self.ver = (int(m.group(1)), int(m.group(2))) if m else (4, 0)

    def log(self, zeichen, text):
        self.out.write("  %s %s\n" % (zeichen, text))

    def one(self, path, **f):
        if any(isinstance(v, int) and v < 0 for v in f.values()):
            return None  # Probelauf: Bezug auf ein noch nicht angelegtes Objekt
        r = self.nb.get(path, **f)
        return r[0] if r else None

    def create(self, path, data, was):
        self.neu += 1
        self.log("+", was)
        if not self.schreiben:
            self.fake -= 1
            return dict(data, id=self.fake)
        return self.nb.post(path, data)

    def fill(self, path, obj, data, was):
        """leere Felder füllen; data nur mit Feldern, die in obj leer sind"""
        if not data:
            return obj
        self.ergaenzt += 1
        self.log("~", "%s: %s" % (was, ", ".join(sorted(data))))
        if not self.schreiben or obj["id"] < 0:
            return obj
        return self.nb.patch(path, obj["id"], data)

    def nimm(self, was, feld, alt, neu):
        """Feld setzen? leer -> ja; abweichend -> nur mit --overwrite (mit Zeile "≠"), gleich -> nein"""
        if alt in (None, "", [], set()):
            return True
        if alt == neu:
            return False
        if self.ueber:
            self.ueberschrieben += 1
            self.log("≠", "%s: %s %s -> %s" % (was, feld, alt, neu))
            return True
        return False

    @staticmethod
    def _mac(i):
        """MAC eines NetBox-Interfaces: bis 4.1 mac_address, ab 4.2 primary_mac_address"""
        m = i.get("mac_address") or (i.get("primary_mac_address") or {}).get("mac_address") or ""
        return str(m).upper()

    def fremdkabel(self, plan, ifid, sid):
        """Kabel zu Geräten außerhalb von cfm (TODO 112): Das Gerät steht schon in NetBox (ohne cfm_role) und hat genau
        ein passendes Interface - über den Namen (voll oder erstes Label des DNS-Namens, Interface ohne Groß-/
        Kleinschreibung) oder, ohne Treffer, über die MAC des Nachbarn. Beide Enden frei; Geräte legt der Import nicht an."""
        if not plan.get("ext") or sid < 0:
            return
        fremd = [d for d in self.nb.get("dcim/devices", site_id=sid)
                 if d.get("name") and d["name"] not in plan["devices"] and not (d.get("custom_fields") or {}).get("cfm_role")]
        ifs = {}

        def ifs_of(d):
            if d["id"] not in ifs:
                ifs[d["id"]] = self.nb.get("dcim/interfaces", device_id=d["id"])
            return ifs[d["id"]]
        for a, ai, ident, pport, mac, quelle in plan["ext"]:
            ia = ifid.get((a, ai))
            if ia is None or ifid.get((a, ai, "cable")):
                continue
            ziel, weg = None, None
            ds = [d for d in fremd if ident and ab.same_neighbor((ident, ""), (d["name"], ""))]
            if len(ds) == 1:
                cand = [i for i in ifs_of(ds[0]) if pport and str(i.get("name", "")).lower() == pport.lower()]
                if len(cand) != 1 and mac:
                    cand = [i for i in ifs_of(ds[0]) if self._mac(i) == mac]
                if len(cand) == 1:
                    ziel, weg = (ds[0], cand[0]), "name"
            if ziel is None and mac and len(ds) <= 1:
                ids = {d["id"]: d for d in fremd}
                cand = [i for i in self.nb.get("dcim/interfaces", mac_address=mac, site_id=sid)
                        if ((i.get("device") or {}).get("id") in ids or (i.get("device") or {}).get("name") in
                            {d["name"] for d in fremd})]
                if len(cand) == 1:
                    dn = (cand[0].get("device") or {}).get("name")
                    ziel, weg = (next(d for d in fremd if d["name"] == dn), cand[0]), "mac"
            if ziel is None:
                self.log("!", T("TNI076", n=a, p=ai, s=":".join(x for x in (ident or mac, pport) if x)))
                continue
            d, i = ziel
            b, bi = d["name"], i["name"]
            if i.get("cable"):
                self.log("=", T("TNI019", a=a, ai=ai, b=b, bi=bi))
                continue
            self.create("dcim/cables", {"a_terminations": [{"object_type": "dcim.interface", "object_id": ia}],
                                        "b_terminations": [{"object_type": "dcim.interface", "object_id": i["id"]}],
                                        "status": "connected"},
                        T("TNI077" if weg == "name" else "TNI078", a=a, ai=ai, b=b, bi=bi))
            ifid[(a, ai, "cable")] = True

    def in_vrf(self, addr):
        """Prefix oder Adresse in einem der --vrf-netz-Netze?"""
        n = ipaddress.ip_network(addr, strict=False)
        return any(n.version == v.version and n.subnet_of(v) for v in self.vrf_netze)

    def vrf_filter(self, addr):
        return {"vrf_id": self.vrf_id} if self.in_vrf(addr) else {"vrf_id": "null"}

    def get_or_create(self, path, filt, data, was):
        o = self.one(path, **filt)
        return o if o else self.create(path, data, was)

    def geraetetyp(self, mf, model, rb, ports=None, dev=None):
        """Gerätetyp von MikroTik: gleiches Modell/gleiche Teilenummer, sonst einer, der mit board-name oder
        Routerboard-Modell beginnt (Library: "C52iG-5HaxD2HaxD-TC" für "hAP ax²"/C52iG-5HaxD2HaxD); sonst neu."""
        if self._typen is None:
            self._typen = [] if mf["id"] < 0 else self.nb.get("dcim/device-types", manufacturer_id=mf["id"])
        exakt = [t for t in self._typen if model in (t.get("model"), t.get("part_number")) or
                 (rb and rb in (t.get("model"), t.get("part_number")))]
        # rb (Routerboard-Modell) ist eindeutiger als der board-name: Treffer darüber zuerst
        cand = exakt or ([t for t in self._typen if rb and ab.modell_passt(t.get("model"), t.get("part_number"), None, rb)]
                         or [t for t in self._typen if ab.modell_passt(t.get("model"), t.get("part_number"), model, rb)])
        if cand:
            cand.sort(key=lambda t: (len(t.get("model") or ""), t.get("model") or ""))
            if len(cand) > 1:
                self.log("!", T("TNI008", m=model, c=", ".join(t["model"] for t in cand), t=cand[0]["model"]))
            return cand[0]
        data = {"manufacturer": mf["id"], "model": model, "slug": slug("mikrotik-" + model)}
        if rb and rb != model:
            data["part_number"] = rb
        ports = list(ports or [])
        t = self.create("dcim/device-types", data, T("TNI009", m=model, r=" / " + rb if rb and rb != model else "",
                                                       p=T("TNI010", n=len(ports), d=dev) if ports else T("TNI011")))
        # Vorlagen aus den Ports des ersten Geräts: Geräte dieses Typs bekommen ihre Interfaces dann von NetBox
        if self.schreiben and t["id"] >= 0:
            for name, typ in ports:
                self.nb.post("dcim/interface-templates", {"device_type": t["id"], "name": name, "type": typ})
        self.neue_typen.append({"model": model, "slug": data["slug"], "part_number": data.get("part_number", ""),
                                "interfaces": ports, "dev": dev})
        self._typen.append(t)
        return t

    def run(self, plan):
        v4 = self.ver >= (4, 0)
        # Custom Fields
        for name, label, ot in CF:
            self.get_or_create("extras/custom-fields", {"name": name},
                               {"name": name, "label": label, "type": "text",
                                ("object_types" if v4 else "content_types"): [ot]}, "Custom Field %s" % name)
        site = self.get_or_create("dcim/sites", {"slug": self.site},
                                  {"name": self.site, "slug": self.site, "status": "active"}, "Site %s" % self.site)
        sid = site["id"]
        mf = self.get_or_create("dcim/manufacturers", {"slug": "mikrotik"}, {"name": "MikroTik", "slug": "mikrotik"},
                                T("TNI012"))
        roles, types = {}, {}
        # rb je Modell von irgendeinem Gerät: Ein Gerät ohne rb (offline, alter Agent) bekommt denselben Typ
        rbm = {}
        for d in plan["devices"].values():
            if d.get("rb"):
                rbm.setdefault(d["model"] or "RouterOS", d["rb"])
        for dn, d in plan["devices"].items():
            r = d["nbrole"]
            if r not in roles:
                roles[r] = self.get_or_create("dcim/device-roles", {"slug": slug(r)},
                                              {"name": r, "slug": slug(r), "color": "607d8b"}, T("TNI013", r=r))["id"]
            m = d["model"] or "RouterOS"
            if m not in types:
                # physische Ports (ohne LAG, Bridge, VLAN, WireGuard) des Geräts als Vorlage für einen neuen Typ
                phys = [(p, e["type"]) for p, e in sorted((plan["interfaces"].get(dn) or {}).items(), key=lambda x: _natkey(x[0]))
                        if e["type"] not in ("lag", "bridge", "virtual")]
                types[m] = self.geraetetyp(mf, m, d.get("rb") or rbm.get(m, ""), phys, dn)["id"]
        # VLANs
        vl = {}
        gid = None
        if self.vlan_group:
            g = self.one("ipam/vlan-groups", slug=self.vlan_group)
            if not g:
                raise RuntimeError(T("TNI014", g=self.vlan_group))
            gid = g["id"]
        for vid, name in sorted(plan["vlans"].items(), key=lambda x: int(x[0])):
            f = {"vid": int(vid), "group_id": gid} if gid else {"vid": int(vid), "site_id": sid}
            data = {"vid": int(vid), "name": name or "VLAN %s" % vid, "status": "active"}
            data.update({"group": gid} if gid else {"site": sid})
            vl[int(vid)] = self.get_or_create("ipam/vlans", f, data, "VLAN %s %s" % (vid, name))["id"]
        # VRF für die Netze mehrerer Standorte (DT2.6)
        if self.vrf_netze:
            self.vrf_id = self.get_or_create("ipam/vrfs", {"name": self.vrf},
                                             {"name": self.vrf, "enforce_unique": True,
                                              "description": T("TNI015")},
                                             "VRF %s" % self.vrf)["id"]
        # Prefixe; ein globaler Prefix einer anderen Site = Netz eines anderen Standorts: weder ihn noch seine
        # Adressen anfassen (sonst landeten die Adressen auf dessen Objekten), Hinweis auf --vrf-net
        self.fremd = []
        for p, vid in sorted(plan["prefixes"].items()):
            o = self.one("ipam/prefixes", prefix=p, **self.vrf_filter(p))
            os_ = _prefix_site(o) if o else None
            if o and os_ is not None and os_ != sid:
                self.fremd.append(ipaddress.ip_network(p, strict=False))
                self.log("!", T("TNI016", p=p))
                continue
            if o:
                if vid is not None and vid in vl and not o.get("vlan"):
                    self.fill("ipam/prefixes", o, {"vlan": vl[vid]}, "Prefix %s (VLAN %s)" % (p, vid))
                continue
            data = {"prefix": p, "status": "active"}
            if self.in_vrf(p):
                data["vrf"] = self.vrf_id
            if vid is not None and vid in vl:
                data["vlan"] = vl[vid]
            else:
                data["description"] = "WireGuard"
            if self.ver >= (4, 2):
                data.update({"scope_type": "dcim.site", "scope_id": sid})
            else:
                data["site"] = sid
            self.create("ipam/prefixes", data, "Prefix %s%s" % (p, " (VLAN %s)" % vid if vid else ""))
        # Geräte
        dev = {}
        rk = "role" if v4 else "device_role"
        for n, d in sorted(plan["devices"].items()):
            o = self.one("dcim/devices", name=n, site_id=sid)
            cf = {"cfm_role": d["role"] or None, "cfm_port_default": d["port_default"]}
            if not o:
                o = self.create("dcim/devices", {"name": n, "site": sid, rk: roles[d["nbrole"]], "status": "active",
                                                 "device_type": types[d["model"] or "RouterOS"], "serial": d["serial"],
                                                 "custom_fields": {k: v for k, v in cf.items() if v}}, T("TNI017", n=n))
            else:
                ch = {}
                if d["serial"] and not o.get("serial"):
                    ch["serial"] = d["serial"]
                ocf = o.get("custom_fields") or {}
                ncf = {k: v for k, v in cf.items() if v and self.nimm(T("TNI017", n=n), k, ocf.get(k), v)}
                if ncf:
                    ch["custom_fields"] = ncf
                o = self.fill("dcim/devices", o, ch, T("TNI017", n=n))
            dev[n] = o
        # Interfaces (LAGs zuerst, die Slaves zeigen darauf)
        ifid = {}
        for n, ifs in sorted(plan["interfaces"].items()):
            did = dev[n]["id"]
            have = {} if did < 0 else {i["name"]: i for i in self.nb.get("dcim/interfaces", device_id=did)}
            for name, e in sorted(ifs.items(), key=lambda x: (x[1]["type"] != "lag", x[0])):
                data = {}
                if e["spec"]:
                    data["custom_fields"] = {"cfm_port": e["spec"]}
                if e["mode"]:
                    data["mode"] = e["mode"]
                    if e["untag"] in vl:
                        data["untagged_vlan"] = vl[e["untag"]]
                    if e["mode"] == "tagged":
                        data["tagged_vlans"] = [vl[x] for x in e["tag"] if x in vl]
                if e["lag"] and (n, e["lag"]) in ifid:
                    data["lag"] = ifid[(n, e["lag"])]
                o = have.get(name)
                if not o:
                    data.update({"device": did, "name": name, "type": e["type"], "enabled": e["enabled"]})
                    o = self.create("dcim/interfaces", data, "Interface %s %s%s" % (n, name, " (%s)" % e["spec"] if e["spec"] else ""))
                else:
                    ch = {}
                    wi = "Interface %s %s" % (n, name)
                    if data.get("custom_fields") and self.nimm(wi, "cfm_port", (o.get("custom_fields") or {}).get("cfm_port"), e["spec"]):
                        ch["custom_fields"] = data["custom_fields"]
                    if data.get("mode"):
                        om = ab._v(o.get("mode"))
                        q = lambda m, u, t: "%s, %s" % (m, ab._fmt({"untag": u, "tag": set(t) if m == "tagged" else set()}))  # noqa: E731
                        alt = q(om, (o.get("untagged_vlan") or {}).get("vid"), [v.get("vid") for v in o.get("tagged_vlans") or []]) if om else None
                        neu = q(e["mode"], e["untag"] if e["untag"] in vl else None, [x for x in e["tag"] if x in vl])
                        if self.nimm(wi, "802.1Q", alt, neu):
                            ch.update({k: data[k] for k in ("mode", "untagged_vlan", "tagged_vlans") if k in data})
                            if om and e["mode"] != "tagged" and o.get("tagged_vlans"):
                                ch["tagged_vlans"] = []
                    if data.get("lag") and self.nimm(wi, "LAG", (o.get("lag") or {}).get("name"), e["lag"]):
                        ch["lag"] = data["lag"]
                    o = self.fill("dcim/interfaces", o, ch, "Interface %s %s" % (n, name))
                ifid[(n, name)] = o["id"]
                ifid[(n, name, "cable")] = o.get("cable")
        # Kabel
        for a, ai, b, bi in plan["cables"]:
            ia, ib = ifid.get((a, ai)), ifid.get((b, bi))
            if ia is None or ib is None:
                continue
            if ifid.get((a, ai, "cable")) or ifid.get((b, bi, "cable")):
                self.log("=", T("TNI019", a=a, ai=ai, b=b, bi=bi))
                continue
            self.create("dcim/cables", {"a_terminations": [{"object_type": "dcim.interface", "object_id": ia}],
                                        "b_terminations": [{"object_type": "dcim.interface", "object_id": ib}],
                                        "status": "connected"}, T("TNI020", a=a, ai=ai, b=b, bi=bi))
        self.fremdkabel(plan, ifid, sid)
        # IP-Adressen
        ipid = {}
        for e in plan["ips"]:
            h = ab._host(e["addr"])
            if any(ipaddress.ip_address(h) in n for n in self.fremd):
                continue
            o = self.one("ipam/ip-addresses", address=h, **self.vrf_filter(h))
            iid = ifid.get((e["dev"], e["if"])) if e["dev"] else None
            if not o:
                data = {"address": e["addr"], "status": "active"}
                if self.in_vrf(h):
                    data["vrf"] = self.vrf_id
                if e["dns"]:
                    data["dns_name"] = e["dns"]
                if e["role"]:
                    data["role"] = e["role"]
                if e.get("desc"):
                    data["description"] = e["desc"][:200]
                if iid is not None:
                    data.update({"assigned_object_type": "dcim.interface", "assigned_object_id": iid})
                o = self.create("ipam/ip-addresses", data, "IP %s%s%s" % (
                    e["addr"], " %s %s" % (e["dev"], e["if"]) if iid is not None else "", " (%s)" % e["dns"] if e["dns"] else ""))
            else:
                ch = {}
                wa = "IP %s" % e["addr"]
                if e["dns"] and self.nimm(wa, T("TNI021"), o.get("dns_name"), e["dns"]):
                    ch["dns_name"] = e["dns"]
                if e["role"] and self.nimm(wa, T("TNI022"), ab._v(o.get("role")), e["role"]):
                    ch["role"] = e["role"]
                if iid is not None:
                    ao = o.get("assigned_object") or {}
                    alt = "%s %s" % ((ao.get("device") or {}).get("name") or "?", ao.get("name") or "?") if ao or o.get("assigned_object_id") else None
                    if self.nimm(wa, "Interface", alt, "%s %s" % (e["dev"], e["if"])):
                        ch.update({"assigned_object_type": "dcim.interface", "assigned_object_id": iid})
                o = self.fill("ipam/ip-addresses", o, ch, "IP %s" % e["addr"])
            ipid[h] = (o["id"], e["dev"] if iid is not None else None)
        for n, d in sorted(plan["devices"].items()):
            x = ipid.get(d["ip"] or "")
            if x and x[1] == n and self.nimm(T("TNI017", n=n), "primary IPv4",
                                             ab._host((dev[n].get("primary_ip4") or {}).get("address") or "") or None, d["ip"]):
                self.fill("dcim/devices", dev[n], {"primary_ip4": x[0]}, T("TNI018", n=n, ip=d["ip"]))
        # Tunnel (ab 3.7; WireGuard als Kapselung ab 4.0)
        if plan["tunnels"] and self.ver < (3, 7):
            self.log("=", T("TNI023"))
            return
        for tn, devs in sorted(plan["tunnels"].items()):
            t = self.get_or_create("vpn/tunnels", {"name": tn}, {
                "name": tn, "status": (plan.get("tunnel_status") or {}).get(tn, "active"),
                "encapsulation": "wireguard" if v4 else "ip-ip", "description": T("TNI024")},
                "Tunnel %s" % tn)
            have = set()
            if t["id"] > 0:
                for x in self.nb.get("vpn/tunnel-terminations", tunnel_id=t["id"]):
                    have.add(x.get("termination_id") or (x.get("termination") or {}).get("id"))
            for n in devs:
                iid = ifid.get((n, tn))
                if iid is None or iid in have:
                    continue
                self.create("vpn/tunnel-terminations", {"tunnel": t["id"], "role": "peer",
                                                        "termination_type": "dcim.interface", "termination_id": iid},
                            T("TNI025", t=tn, n=n, i=tn))


def _seen(x):
    try:
        t = int(float(x))
    except (TypeError, ValueError):
        return None
    if t <= 0:
        return None
    return datetime.datetime.fromtimestamp(t, datetime.timezone.utc).strftime("%Y-%m-%d %H:%M UTC")


def ist_soll(ist):
    """Ist-Werte je Gerät: {n: {"cf": {cfm_live_ros, cfm_live_seen}, "serial": .., "neighbor": {port: text}}}"""
    r = {}
    for n, x in sorted(ist.items()):
        st = x.get("status") or {}
        nbr = {}
        for e in st.get("nb") or []:
            if len(e) >= 2 and e[0]:
                t = _s(e[1]) + (":" + _s(e[2]) if len(e) > 2 and _s(e[2]) else "")
                if not _s(e[1]) and len(e) > 3:
                    t = _s(e[3]).lstrip("m")
                nbr.setdefault(_s(e[0]), []).append(t)
        r[n] = {"cf": {"cfm_live_ros": _s(st.get("ros")) or None, "cfm_live_seen": _seen(st.get("seen"))},
                "serial": _s(st.get("serial")), "neighbor": {p: ", ".join(sorted(set(v))) for p, v in nbr.items()}}
    return r


def ist_cf_migrieren(imp):
    """Custom Fields cfm_ist_* (bis 0.9.0) in cfm_live_* umbenennen (0.9.1). NetBox benennt dabei die Werte an den
    Objekten mit um. Gibt es beide Namen schon, bleibt das alte Feld stehen (Hinweis). -> Anzahl umbenannter Felder"""
    label = {n: lb for n, lb, _ in IST_CF}
    n = 0
    for alt, neu in sorted(IST_CF_ALT.items()):
        o = imp.one("extras/custom-fields", name=alt)
        if not o:
            continue
        if imp.one("extras/custom-fields", name=neu):
            imp.log("!", T("TNI026", o=alt, n=neu))
            continue
        n += 1
        imp.log("~", "Custom Field %s -> %s" % (alt, neu))
        if imp.schreiben:
            imp.nb.patch("extras/custom-fields", o["id"], {"name": neu, "label": label[neu]})
    return n


def ist_update(imp, ist):
    """Ist-Felder in NetBox nachziehen (schreibt nur bei Änderung). -> Anzahl geänderter Objekte"""
    v4 = imp.ver >= (4, 0)
    n_ch = ist_cf_migrieren(imp)
    for name, label, ot in IST_CF:
        imp.get_or_create("extras/custom-fields", {"name": name},
                          {"name": name, "label": label, "type": "text",
                           ("object_types" if v4 else "content_types"): [ot]}, "Custom Field %s" % name)
    site = imp.one("dcim/sites", slug=imp.site)
    if not site:
        imp.log("!", T("TNI027", s=imp.site))
        return 0
    for n, w in ist_soll(ist).items():
        o = imp.one("dcim/devices", name=n, site_id=site["id"])
        if not o:
            continue  # neues Gerät: zeigt der Probelauf
        ocf = o.get("custom_fields") or {}
        ch = {}
        cf = {k: v for k, v in w["cf"].items() if (ocf.get(k) or None) != v}
        if cf:
            ch["custom_fields"] = cf
        if w["serial"] and not o.get("serial"):
            ch["serial"] = w["serial"]
        elif w["serial"] and o.get("serial") != w["serial"]:
            imp.log("!", T("TNI028", n=n, nb=o.get("serial"), d=w["serial"]))
        if ch:
            n_ch += 1
            imp.log("~", T("TNI029", n=n, f=", ".join(sorted(list(cf) + (["serial"] if "serial" in ch else [])))))
            if imp.schreiben:
                imp.nb.patch("dcim/devices", o["id"], ch)
        for i in imp.nb.get("dcim/interfaces", device_id=o["id"]):
            want = w["neighbor"].get(i["name"]) or None
            have = (i.get("custom_fields") or {}).get("cfm_live_neighbor") or None
            if want != have:
                n_ch += 1
                imp.log("~", T("TNI030", n=n, p=i["name"], x=want or T("TNI031")))
                if imp.schreiben:
                    imp.nb.patch("dcim/interfaces", i["id"], {"custom_fields": {"cfm_live_neighbor": want}})
    return n_ch


def ueb(imp, schreibt):
    if not imp.ueber:
        return ""
    return T("TNI032", n=imp.ueberschrieben, w=T("TNI033") if schreibt else T("TNI034"))


def main(argv=None):
    argv = ab.old_options(argv)
    set_lang(next((argv[i + 1] for i, x in enumerate(argv[:-1]) if x == "--lang"), None))
    ab.set_lang(LANG)
    ap = argparse.ArgumentParser(description=T("TNI035"))
    ap.add_argument("--site", required=True, help=T("TNI036"))
    ap.add_argument("--netbox", help=T("TNI037"))
    ap.add_argument("--token-file")
    ap.add_argument("--ca")
    ap.add_argument("--insecure", dest="unsicher", action="store_true")
    ap.add_argument("--vlan-group")
    ap.add_argument("--vrf", help=T("TNI038"))
    ap.add_argument("--vrf-net", dest="vrf_netz", action="append", default=[], metavar="CIDR",
                    help=T("TNI039"))
    ap.add_argument("--write", dest="schreiben", action="store_true", help=T("TNI040"))
    ap.add_argument("--type-yaml", dest="typ_yaml", metavar=T("TNI041"), help=T("TNI042"))
    ap.add_argument("--save-plan", dest="plan_speichern", metavar=T("TNC084"))
    ap.add_argument("--state")
    ap.add_argument("--manager")
    ap.add_argument("--port", type=int, default=22)
    ap.add_argument("--base", default="cfm")
    ap.add_argument("--ver", type=int)
    ap.add_argument("--live", dest="ist", action="store_true", help=T("TNI044"))
    ap.add_argument("--adopt-plan", dest="plan_uebernehmen", action="store_true", help=T("TNI045"))
    ap.add_argument("--overwrite", dest="ueberschreiben", action="store_true",
                    help=T("TNI046"))
    ap.add_argument("--read-only", dest="lesend", action="store_true", help=T("TNC087"))
    ap.add_argument("--key", help=T("TNC088"))
    ap.add_argument("--known-hosts", help=T("TNI049"))
    ap.add_argument("--lang", help=T("TNC096"))
    a = ap.parse_args(argv)
    if bool(a.vrf) != bool(a.vrf_netz):
        ap.error(T("TNI051"))
    tmp = None
    try:
        if a.state:
            d = a.state
        elif a.manager:
            tmp = tempfile.mkdtemp(prefix="cfm-nbi-")
            if a.lesend:
                ab.fetch_state_lesend(a.manager, a.port, tmp, a.key, a.known_hosts)
            else:
                ab.fetch_state(a.manager, a.port, a.base, a.ver, tmp, a.key)
            d = tmp
        else:
            ap.error(T("TNC094"))
        soll, ist = ab.load_state(d)
        plan = plan_from_cfm(soll, ist, a.site)
        if a.plan_speichern:
            with open(a.plan_speichern, "w", encoding="utf-8") as f:
                json.dump(plan, f, indent=1, ensure_ascii=False, sort_keys=True)
        print(T("TNI053", v="v%s" % _s(soll.get("v")) if soll.get("v") else "work/", d=len(plan["devices"]),
                i=sum(len(x) for x in plan["interfaces"].values()), c=len(plan["cables"]), vl=len(plan["vlans"]),
                p=len(plan["prefixes"]), a=len(plan["ips"]), t=len(plan["tunnels"])))
        for x in plan["notes"]:
            print("  ! " + x)
        for n in sorted(soll.get("inv") or {}):
            if n not in ist:
                print(T("TNI054", n=n))
        if not a.netbox:
            return 0
        tok = os.environ.get("NETBOX_TOKEN", "")
        if a.token_file:
            with open(a.token_file, encoding="utf-8") as f:
                tok = f.read().strip()
        if not tok:
            ap.error(T("TNC091"))
        if a.plan_uebernehmen and not a.ist:
            ap.error(T("TNI056"))
        nbc = ab.NetBox(a.netbox, tok, a.ca, a.unsicher)
        if a.ist:
            # 1. neue Objekte (gezeigt bzw. angelegt), 2. Ist-Felder (schreibt immer), 3. Abweichungen des Plans
            imp = Importer(nbc, a.site, a.plan_uebernehmen, a.vlan_group, vrf=a.vrf, vrf_netze=a.vrf_netz, ueber=a.ueberschreiben)
            print(T("TNI057", a=imp.ver[0], b=imp.ver[1], s=a.site,
                    x=T("TNI058") if a.plan_uebernehmen else T("TNI059")))
            imp.run(plan)
            print("%s, %s%s" % (T("TNI060" if a.plan_uebernehmen else "TNI061", n=imp.neu),
                                  T("TNI063" if a.plan_uebernehmen else "TNI064", n=imp.ergaenzt), ueb(imp, a.plan_uebernehmen)))
            if not imp.one("dcim/sites", slug=a.site):
                print(T("TNI065", s=a.site))
                return 0
            ii = Importer(nbc, a.site, True, a.vlan_group, vrf=a.vrf, vrf_netze=a.vrf_netz)
            print(T("TNI066"))
            print(T("TNI067", n=ist_update(ii, ist)))
            items = ab.abgleich(ab.plan_from_netbox(nbc, a.site, a.vlan_group), soll, ist)
            src = "v%s" % soll.get("v") if soll.get("v") else "work/"
            sys.stdout.write("\n" + ab.bericht(items, T("TNI068", v=src)))
            return 1 if any(x["kind"] == "deviation" for x in items) else 0
        imp = Importer(nbc, a.site, a.schreiben, a.vlan_group, vrf=a.vrf, vrf_netze=a.vrf_netz, ueber=a.ueberschreiben)
        print(T("TNI069", a=imp.ver[0], b=imp.ver[1], s=a.site,
                    x=T("TNI070") if a.schreiben else T("TNI071")))
        imp.run(plan)
        if a.typ_yaml and imp.neue_typen:
            os.makedirs(a.typ_yaml, exist_ok=True)
            for t in imp.neue_typen:
                fn = os.path.join(a.typ_yaml, t["slug"] + ".yaml")
                with open(fn, "w", encoding="utf-8") as f:
                    f.write(typ_yaml(t))
                print(T("TNI072", f=fn))
        print("%s, %s%s" % (T("TNI060" if a.schreiben else "TNI062", n=imp.neu),
                              T("TNI063" if a.schreiben else "TNI064", n=imp.ergaenzt), ueb(imp, a.schreiben)))
        if not a.schreiben and (imp.neu or imp.ergaenzt):
            print(T("TNI073"))
    except urllib.error.HTTPError as e:
        body = e.read().decode("utf-8", "replace")[:600]
        print(T("TNI074", c=e.code, r=e.reason, b=body), file=sys.stderr)
        return 2
    except (RuntimeError, OSError, ValueError) as e:
        print(T("TNC095", e=e), file=sys.stderr)
        return 2
    finally:
        if tmp:
            shutil.rmtree(tmp, ignore_errors=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
