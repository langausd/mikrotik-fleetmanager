#!/usr/bin/env python3
"""netbox-export – Planung einer Site aus NetBox als wizard.json für den Konfigurations-Wizard (TODO 113, DT2.11).

Der Wizard (tools/wizard/site-wizard.html, „NetBox oder gespeicherte Sitzung“) und tools/new-site.py --from lesen
die Datei wie eine gespeicherte Sitzung: Geräte mit cfm_role (Rolle, Modell, Seriennummer, MGMT-IP, Profile der Ports
aus cfm_port und cfm_port_default), die Verkabelung als Uplink und Gegenstelle, VLANs der Site, MGMT-VLAN und -Netz.
Was NetBox nicht kennt (WLAN, Admin-Benutzer, Zonen, DHCP-Bereiche), ergänzt man im Wizard.

Topologie: Kabel zählen nur an Ports mit Trunk-artigem Profil (trunk, trunk-ap, hybrid, vport oder ohne cfm_port);
Ports mit wan oder access gehören Endgeräten bzw. dem Internet. Wurzel ist das Bestandsnetz, also Geräte ohne
cfm_role mit einem solchen Kabel (sie kommen als „außerhalb von cfm“ mit), sonst der Primary-Manager. Von dort bekommt
jedes Gerät seinen Uplink (Port Richtung Wurzel) und die Gegenstelle. Zustand: in NetBox „planned“/„staged“ = neu,
sonst Bestand ohne Reset. Bonds (LAG) übernimmt der Wizard nicht – das Hostfile bekommt sie mit netbox-adopt.py.

Dasselbe Modul nutzt das Custom Script „cfm-Export“ in NetBox (tools/netbox/cfm_abgleich.py) über wizard_from_plan().

Aufruf (aus dem Wurzelverzeichnis des Repos):
  tools/netbox-export.py --netbox https://netbox.example --token-file <ro-token> --site <slug> [-o wizard.json]
  tools/netbox-export.py --plan plan.json [-o wizard.json]      # Plan aus netbox-compare.py --save-plan
Ohne -o geht das JSON auf stdout. Exit-Code: 0 = geschrieben, 2 = Fehler.
"""
import argparse
import importlib.util
import ipaddress
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
_ab = os.path.join(HERE, "netbox-compare.py")
if not os.path.exists(_ab):
    _ab = os.path.join(HERE, "netbox-abgleich.py")
_spec = importlib.util.spec_from_file_location("nbabgleich", _ab)
ab = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(ab)

# --- cfm-i18n: erzeugt von tools/i18n.py embed aus cfm/i18n/*.tsv, nicht von Hand ändern ---
_I18N = {
    'de': {
        'TNC084': 'DATEI',
        'TNC090': '--netbox und --site (oder --plan) angeben',
        'TNC091': 'API-Token fehlt (--token-file oder NETBOX_TOKEN)',
        'TNC095': 'FEHLER: {e}',
        'TNC096': 'Ausgabesprache (de, en; sonst CFM_LANG bzw. Locale)',
        'TNE001': 'Site {s}: kein Gerät mit cfm_role in NetBox – nichts zu exportieren',
        'TNE002': 'kein Gerät mit MGMT-Adresse (primary IPv4) – MGMT-Netz im Wizard eintragen',
        'TNE003': '{d}: kein Kabel zum Bestandsnetz oder Manager – Uplink und Gegenstelle im Wizard eintragen',
        'TNE004': '{d} {i}: LAG – Bonds übernimmt der Wizard nicht, nach dem Anlegen mit netbox-adopt.py ins Hostfile',
        'TNE010': 'Planung einer Site aus NetBox als wizard.json für den Konfigurations-Wizard ausgeben.',
        'TNE011': 'Plan aus netbox-compare.py --save-plan statt NetBox zu fragen',
        'TNE012': 'Datei statt stdout',
        'TNE013': '{n} Geräte, {v} VLANs -> {f}. Im Wizard unter „NetBox oder gespeicherte Sitzung“ einlesen.',
    },
    'en': {
        'TNC084': 'FILE',
        'TNC090': 'give --netbox and --site (or --plan)',
        'TNC091': 'API token missing (--token-file or NETBOX_TOKEN)',
        'TNC095': 'ERROR: {e}',
        'TNC096': 'output language (de, en; otherwise CFM_LANG or locale)',
        'TNE001': 'Site {s}: no device with cfm_role in NetBox – nothing to export',
        'TNE002': 'no device with MGMT address (primary IPv4) – enter the MGMT network in the wizard',
        'TNE003': '{d}: no cable to the existing network or the manager – enter uplink and peer in the wizard',
        'TNE004': '{d} {i}: LAG – the wizard does not take over bonds, add them to the host file with netbox-adopt.py afterwards',
        'TNE010': 'Output the planning of a site from NetBox as wizard.json for the configuration wizard.',
        'TNE011': 'plan from netbox-compare.py --save-plan instead of asking NetBox',
        'TNE012': 'file instead of stdout',
        'TNE013': '{n} devices, {v} VLANs -> {f}. Read it in the wizard under "NetBox or saved session".',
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

ONB_VLAN = 88
LINK_SPEC = re.compile(r"^(trunk|trunk-ap|hybrid:\d+|vport:\d+)$")
NAME_BAD = re.compile(r"[^A-Za-z0-9_-]")
ROLE_PRIO = ["manager", "router", "manager-backup", "switch", "capsman", "ap"]


def natkey(s):
    """ether2 vor ether10"""
    return [int(x) if x.isdigit() else x for x in re.split(r"(\d+)", s or "")]


def vlan_name(s):
    """NetBox-Name -> Name für vlans.rsc (Buchstaben, Ziffern, - und _): Umlaute umschreiben, Leerzeichen zu -."""
    for a, b in (("ä", "ae"), ("ö", "oe"), ("ü", "ue"), ("Ä", "Ae"), ("Ö", "Oe"), ("Ü", "Ue"), ("ß", "ss"), (" ", "-")):
        s = (s or "").replace(a, b)
    return NAME_BAD.sub("", s).strip("-")


def _roles(s):
    return [r.strip() for r in (s or "").split(",") if r.strip() and r.strip() != "base"]


def _auto_profile(roles):
    return "trunk-ap" if "ap" in roles and not any(r in roles for r in ("router", "switch", "manager", "capsman",
                                                                        "manager-backup")) else "trunk"


def wizard_from_plan(plan, notes=None):
    """Plan (netbox-compare.plan_from_netbox bzw. cfm_abgleich.plan_from_orm) -> wizard.json (Teile devices, vlans,
    net, site; source netbox). notes: Liste für Hinweise (TNE-Texte)."""
    notes = notes if notes is not None else []
    devs = plan.get("devices") or {}
    ifs = plan.get("interfaces") or {}
    cfm = {n: d for n, d in devs.items() if d.get("role")}
    if not cfm:
        raise RuntimeError(T("TNE001", s=plan.get("site", "")))

    def roles(n):
        return _roles(cfm[n]["role"])
    mgr = next((n for n in cfm if "manager" in roles(n)), None)

    # MGMT-Netz und -VLAN aus der Adresse des Primary-Managers (sonst des ersten Geräts mit Adresse)
    ref = mgr if mgr and cfm[mgr].get("ip") else next((n for n in cfm if cfm[n].get("ip")), None)
    net = {}
    mv = None
    if ref:
        ip = ipaddress.ip_address(cfm[ref]["ip"])
        net["prefix"] = ".".join(str(ip).split(".")[:3])
        for p, vid in (plan.get("prefixes") or {}).items():
            try:
                if vid and ip in ipaddress.ip_network(p, strict=False):
                    mv = int(vid)
                    break
            except ValueError:
                continue
        if mv:
            net["mgmtVlan"] = mv
        # Gateway: VIP/VRRP-Adresse im MGMT-Netz, sonst die Adresse eines Einzelrouters
        gw = None
        for a in plan.get("ips") or []:
            try:
                ai = ipaddress.ip_interface(a["addr"]).ip
            except ValueError:
                continue
            if (a.get("role") or "") in ("vip", "vrrp") and str(ai).startswith(net["prefix"] + "."):
                gw = int(str(ai).split(".")[3])
                break
        rs = [n for n in cfm if "router" in roles(n)]
        if gw is None and len(rs) == 1 and cfm[rs[0]].get("ip", "") and cfm[rs[0]]["ip"].startswith(net["prefix"] + "."):
            gw = int(cfm[rs[0]]["ip"].split(".")[3])
        if gw:
            net["gw"] = gw
    else:
        notes.append(T("TNE002"))

    vlans = []
    for vid, name in sorted((plan.get("vlans") or {}).items(), key=lambda x: int(x[0])):
        v = int(vid)
        if v in (1, ONB_VLAN) or v == mv:
            continue
        e = {"vid": v, "name": vlan_name(name) or "VLAN%d" % v, "zone": "lan"}
        std = "192.168.%d.0/24" % v
        for p, pv in (plan.get("prefixes") or {}).items():
            if pv is not None and int(pv) == v and p != std and ":" not in p:
                e["net"] = p
                break
        vlans.append(e)

    # Kabel, die zur Topologie gehören (Trunk-artige Profile an cfm-Geräten)
    def link_port(dev, port):
        if dev not in cfm:
            return True
        i = (ifs.get(dev) or {}).get(port) or {}
        if i.get("lag"):
            return False
        spec = i.get("spec")
        return spec is None or bool(LINK_SPEC.match(spec))
    adj = {}
    for a, ap, b, bp in plan.get("cables") or []:
        if a not in devs or b not in devs or (a not in cfm and b not in cfm):
            continue
        if not (link_port(a, ap) and link_port(b, bp)):
            continue
        adj.setdefault(a, []).append((ap, b, bp))
        adj.setdefault(b, []).append((bp, a, ap))
    roots = sorted(n for n in adj if n not in cfm)
    if not roots and mgr:
        roots = [mgr]
    parent = {}
    seen = set(roots)
    queue = list(roots)
    while queue:
        n = queue.pop(0)
        for port, m, mport in sorted(adj.get(n, []), key=lambda x: natkey(x[0])):
            if m in seen or m not in cfm:
                continue
            seen.add(m)
            parent[m] = (mport, n, port)   # eigener Port, Gegenstelle, deren Port
            queue.append(m)
    foreign = sorted({p[1] for p in parent.values() if p[1] not in cfm})

    order = sorted(cfm, key=lambda n: (min(ROLE_PRIO.index(r) if r in ROLE_PRIO else 9 for r in roles(n) or ["x"]), n))
    out = []
    for n in order:
        d = cfm[n]
        rs = roles(n)
        up, peer, pport = parent.get(n, ("", "", ""))
        if n not in parent and n not in roots:
            notes.append(T("TNE003", d=n))
        kids = {cp for (cp, c, _) in adj.get(n, []) if parent.get(c, ("", "", ""))[1] == n}
        if n == mgr and n in roots:
            # Wurzel ohne Bestandsnetz: Uplink = erster Port mit trunk/hybrid, der zu keinem Gerät dahinter führt
            for port, i in sorted((ifs.get(n) or {}).items(), key=lambda x: natkey(x[0])):
                spec = i.get("spec") or ""
                if port not in kids and (spec == "trunk" or spec.startswith("hybrid:")):
                    up = port
                    break
        ports, wan_if, up_prof = [], "", ""
        for port, i in sorted((ifs.get(n) or {}).items(), key=lambda x: natkey(x[0])):
            spec = i.get("spec")
            if not spec or i.get("lag") or (i.get("type") or "") == "lag":
                if (i.get("type") or "") == "lag" and spec:
                    notes.append(T("TNE004", d=n, i=port))
                continue
            if port == up:
                if spec != _auto_profile(rs):
                    up_prof = spec
                continue
            if port in kids:
                continue
            if spec == "wan" and "router" in rs and not wan_if:
                wan_if = port
                continue
            ports.append({"port": port, "profile": spec})
        e = {"name": n, "role": ",".join(rs), "ring": 2 if "manager" in rs else 1, "ip": d.get("ip") or "",
             "model": d.get("model") or "", "serial": d.get("serial") or "",
             "state": "new" if (d.get("status") or "") in ("planned", "staged") else "keep",
             "uplink": up, "peer": peer, "peerPort": pport, "uplinkProfile": up_prof,
             "portDefault": d.get("port_default") or "", "ports": ports}
        if "router" in rs:
            e["wan"] = {"if": wan_if, "dhcp": True}
        out.append(e)
    for f in foreign:
        out.append({"name": NAME_BAD.sub("-", f), "state": "foreign"})
        if NAME_BAD.search(f):
            for e in out:
                if e.get("peer") == f:
                    e["peer"] = NAME_BAD.sub("-", f)
    w = {"source": "netbox", "site": "site-" + NAME_BAD.sub("-", plan.get("site") or "netbox")}
    if net:
        w["net"] = net
    w["vlans"] = vlans
    w["devices"] = out
    return w


def main(argv=None):
    ap = argparse.ArgumentParser(description=T("TNE010"))
    ap.add_argument("--netbox", metavar="URL")
    ap.add_argument("--token-file", metavar=T("TNC084"))
    ap.add_argument("--site", metavar="SLUG")
    ap.add_argument("--vlan-group", metavar="SLUG")
    ap.add_argument("--plan", metavar=T("TNC084"), help=T("TNE011"))
    ap.add_argument("--ca", metavar=T("TNC084"))
    ap.add_argument("--insecure", action="store_true")
    ap.add_argument("-o", "--out", metavar=T("TNC084"), help=T("TNE012"))
    ap.add_argument("--lang", help=T("TNC096"))
    a = ap.parse_args(argv)
    if a.lang:
        set_lang(a.lang)
    try:
        if a.plan:
            with open(a.plan, encoding="utf-8") as fh:
                plan = json.load(fh)
        else:
            if not a.netbox or not a.site:
                ap.error(T("TNC090"))
            tok = os.environ.get("NETBOX_TOKEN", "")
            if a.token_file:
                with open(a.token_file, encoding="utf-8") as fh:
                    tok = fh.read().strip()
            if not tok:
                ap.error(T("TNC091"))
            plan = ab.plan_from_netbox(ab.NetBox(a.netbox, tok, a.ca, a.insecure), a.site, a.vlan_group)
        notes = []
        w = wizard_from_plan(plan, notes)
    except Exception as ex:  # noqa: BLE001 - Meldung für den Admin
        print(T("TNC095", e=ex), file=sys.stderr)
        return 2
    text = json.dumps(w, indent=2, ensure_ascii=False) + "\n"
    if a.out:
        with open(a.out, "w", encoding="utf-8") as fh:
            fh.write(text)
    else:
        sys.stdout.write(text)
    for n in notes:
        print("! " + n, file=sys.stderr)
    print(T("TNE013", n=len([d for d in w["devices"] if d.get("state") != "foreign"]), v=len(w["vlans"]),
            f=a.out or "stdout"), file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
