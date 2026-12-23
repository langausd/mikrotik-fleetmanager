#!/usr/bin/env python3
"""netbox-compare – vergleicht die Planung in NetBox mit cfm (Soll) und den Geräten (Ist), TODO 55.

NetBox ist der Planungsstand, cfm bleibt führend (DT2.2): Das Tool ändert weder NetBox noch die Site-Daten, es
berichtet nur. Verglichen werden Geräte (Name, Seriennummer, Modell, Rolle, MGMT-IP), Ports (vorhanden,
cfm-Profil, 802.1Q-Modus in NetBox, Bond), Kabel (NetBox ↔ "links" der Hostfiles ↔ LLDP/MNDP), VLANs,
Prefixe, IP-Adressen (MGMT, Gateways, feste Leases, WireGuard, alle Adressen auf den Geräten) und Tunnel
(Standortkopplung).

Quellen:
  Soll  state/netbox.json und state/<gerät>/netbox.json, geschrieben von $cfmNetbox auf dem Manager
  Ist   state/<gerät>/status.dat (Seriennummer, Modell, Nachbarn, Ethernet-Ports) und state/<gerät>/export.rsc
  Plan  NetBox per REST-API (ab 3.7), oder eine zuvor mit --save-plan abgelegte Datei

Aufruf (aus dem Wurzelverzeichnis des Repos):
  tools/netbox-compare.py --netbox https://netbox.example --site <slug> --manager admin@192.168.10.2
  tools/netbox-compare.py --netbox … --site … --state <verz>     # state/ liegt schon lokal (Kopie vom Manager)
  tools/netbox-compare.py --plan plan.json --state <verz>        # ohne NetBox (Tests, offline)
Optionen: --token-file <datei> (sonst $NETBOX_TOKEN), --vlan-group <slug> (VLANs einer Gruppe statt der Site),
  --read-only [--key <datei>] (als User cfm-netbox: nur Lesen, global.rsc netbox; so ruft es das Custom Script auf),
  --ver <N> ($cfmNetbox ver=, 0 = work/; Standard: letztes Release), --port, --base (wie upload-seed.sh),
  --save-plan <datei>, --json (Befunde als JSON), --all (auch Infos: z.B. Adressen nur in NetBox).
Exit-Code: 0 = keine Abweichung, 1 = Abweichungen, 2 = Fehler.

NetBox-Felder (Custom Fields, Admin-Guide 8.x):
  Gerät      cfm_role (Text, z.B. "switch,manager"), cfm_port_default (Text, Profil wie portDefault)
  Interface  cfm_port (Text, Profil wie unter ports: trunk, trunk-ap, access:<vid>, hybrid:<vid>, …)
Ein Interface ohne cfm_port erbt cfm_port_default des Geräts (nur Ethernet-Ports, keine Bond-Slaves).
"""
import argparse
import ipaddress
import json
import os
import re
import shutil
import ssl
import subprocess
import sys
import tempfile
import urllib.parse
import urllib.request

# --- cfm-i18n: erzeugt von tools/i18n.py embed aus cfm/i18n/*.tsv, nicht von Hand ändern ---
_I18N = {
    'de': {
        'TNC001': 'Geräte',
        'TNC002': 'Ports',
        'TNC003': 'Kabel',
        'TNC004': 'VLANs',
        'TNC005': 'Prefixe',
        'TNC006': 'IP-Adressen',
        'TNC007': 'Tunnel',
        'TNC008': '{d}/netbox.json fehlt oder ist kein JSON - $cfmNetbox auf dem Manager gelaufen?',
        'TNC009': '$cfmNetbox auf {dest}: {e}',
        'TNC010': 'keine Ausgabe (global.rsc netbox gesetzt, Release angewendet?)',
        'TNC011': 'cfm-netbox-run: state/netbox.json fehlt in der Ausgabe',
        'TNC012': 'SSH zu {dest}: {e}',
        'TNC013': 'Site {s} gibt es in NetBox nicht',
        'TNC014': 'keine VLANs',
        'TNC015': 'in NetBox ohne cfm_role, nicht im cfm-Inventar (Gerät außerhalb von cfm)',
        'TNC016': 'in NetBox, nicht im cfm-Inventar',
        'TNC017': 'im cfm-Inventar, nicht in NetBox (Site {s})',
        'TNC018': 'Seriennummer NetBox {nb}, Gerät {d}',
        'TNC019': 'Seriennummer fehlt in NetBox (Gerät: {d})',
        'TNC020': 'Modell NetBox {nb}, Gerät meldet {d}',
        'TNC021': 'Rolle NetBox (cfm_role) {nb}, Inventar {i}',
        'TNC022': 'cfm_role fehlt in NetBox (Inventar: {i})',
        'TNC023': 'MGMT-IP NetBox {nb} (primary IPv4), Inventar {i}',
        'TNC024': 'kein Ist vom Gerät (state/{d} fehlt - nicht aufgenommen oder nicht erreichbar)',
        'TNC025': 'in NetBox, das Gerät hat keinen solchen Port',
        'TNC026': 'am Gerät, fehlt in NetBox',
        'TNC027': 'Bond in cfm, fehlt in NetBox (Interface Typ LAG)',
        'TNC028': 'Slave von {b} in cfm, in NetBox LAG {l}',
        'TNC029': 'steht im Hostfile ({s}), fehlt in NetBox und am Gerät',
        'TNC030': 'Profil NetBox {nb}, cfm {c}',
        'TNC031': 'Profil NetBox {nb}, cfm ohne Profil (nicht in ports/portDefault)',
        'TNC032': 'cfm {c}, in NetBox kein cfm_port (und kein cfm_port_default)',
        'TNC033': 'Profil {c} in cfm nicht auflösbar: {e}',
        'TNC034': '802.1Q-Modus {m} in NetBox, Profil {c} ist nicht in der Bridge',
        'TNC035': '802.1Q in NetBox {nb}, Profil {c} ergibt {r}',
        'TNC036': 'aktiv',
        'TNC037': 'abgeschaltet',
        'TNC038': 'schaltet ab',
        'TNC039': 'ist aktiv',
        'TNC040': 'NetBox {nb}, Profil {c} {r}',
        'TNC041': 'am Gerät von BPDU-Guard gesperrt (inaktiv) - Switch oder VM-Bridge dahinter? Profil vport:<vid> oder trunk statt {c}, dann Port aus und an',
        'TNC042': 'Soll {c} ({r}), am Gerät nicht in der Bridge - Release noch nicht angewendet?',
        'TNC043': 'Soll {c} ({r}), Gerät {d} - Release noch nicht angewendet?',
        'TNC044': '802.1Q-Modus in NetBox nicht gepflegt: {p}',
        'TNC045': 'nichts',
        'TNC046': 'NetBox {nb}, Hostfile links: hier hängt nichts',
        'TNC047': 'NetBox {nb}, Hostfile links {l}',
        'TNC048': 'NetBox {nb}, im Hostfile fehlt links (Vorschlag: "{p}"="{nb}")',
        'TNC049': 'LLDP/MNDP sieht {s}, in NetBox kein Kabel',
        'TNC050': '{t} (Gerät außerhalb von cfm)',
        'TNC051': 'NetBox {nb}, LLDP/MNDP sieht {s}',
        'TNC052': 'NetBox {nb}, kein Nachbar gemeldet (Link aus oder keine Nachbarsuche)',
        'TNC053': 'in cfm ({c}), fehlt in NetBox',
        'TNC054': 'in NetBox ({nb}), nicht in vlans.rsc',
        'TNC055': 'Name NetBox {nb}, cfm {c}',
        'TNC056': 'nur in NetBox',
        'TNC057': 'VLAN NetBox {nb}, cfm {c}',
        'TNC058': ' (auf {a})',
        'TNC059': 'in cfm ({c}){a}, fehlt in NetBox',
        'TNC060': 'auf {a}, fehlt in NetBox',
        'TNC061': 'in NetBox auf {d} {i}, nicht auf dem Gerät',
        'TNC062': 'nur in NetBox{x}',
        'TNC063': 'NetBox auf {nb}, Gerät: {d}',
        'TNC064': 'NetBox Interface {d} {i}, Gerät {r}',
        'TNC065': 'nicht zugewiesen',
        'TNC066': 'MGMT von {d}, in NetBox {nb}',
        'TNC067': 'leer',
        'TNC068': '{w}: DNS-Name in NetBox {nb}, cfm {c}',
        'TNC069': 'auf mehreren Geräten ({d}) - in NetBox Rolle VIP/VRRP setzen',
        'TNC070': 'NetBox ohne VPN-Modul (vor 3.7): Standortkopplung nicht abgeglichen',
        'TNC071': 'Standortkopplung wg-site-{s} in cfm, kein Tunnel in NetBox',
        'TNC072': 'nur in NetBox (an {d})',
        'TNC073': '{a} Abweichungen, {h} Hinweise',
        'TNC074': 'Keine Abweichungen.',
        'TNC075': 'NetBox-Abgleich: Site {s} <-> cfm {v}',
        'TNC076': 'Warnung: {o} heißt jetzt {n} (die alte Schreibweise geht bis cfm 1.0.0)',
        'TNC077': 'Warnung: {o} heißt jetzt {n} (der alte Name geht bis cfm 1.0.0)',
        'TNC078': 'NetBox-Planung mit cfm abgleichen (TODO 55)',
        'TNC079': 'URL der NetBox',
        'TNC080': 'Slug der NetBox-Site',
        'TNC081': 'CA-Zertifikat (PEM) für eine NetBox mit eigenem Zertifikat',
        'TNC082': 'Zertifikat der NetBox nicht prüfen',
        'TNC083': 'NetBox-Plan aus Datei statt per API',
        'TNC084': 'DATEI',
        'TNC085': 'lokale Kopie von state/ (statt --manager)',
        'TNC086': 'user@host des Primary-Managers',
        'TNC087': 'als User cfm-netbox (nur Lesen, global.rsc netbox)',
        'TNC088': 'SSH-Schlüssel (z.B. für cfm-netbox)',
        'TNC089': 'known_hosts-Datei für --read-only (neue Hosts werden aufgenommen)',
        'TNC090': '--netbox und --site (oder --plan) angeben',
        'TNC091': 'API-Token fehlt (--token-file oder NETBOX_TOKEN)',
        'TNC092': 'Plan gespeichert: {f} ({n})',
        'TNC093': '--ver geht nicht mit --read-only (cfm-netbox-run wertet das letzte Release aus)',
        'TNC094': '--state oder --manager angeben',
        'TNC095': 'FEHLER: {e}',
        'TNC096': 'Ausgabesprache (de, en; sonst CFM_LANG bzw. Locale)',
        'TNC097': 'keiner',
        'TNC098': 'keins',
        'TNC099': 'LLDP/MNDP sieht {s}, in NetBox endet das Kabel an {t} (Weg über Patchfeld nicht verglichen)',
        'TNC100': 'umgeschaltet (portSwitch {n}): {a} statt {c}',
    },
    'en': {
        'TNC001': 'Devices',
        'TNC002': 'Ports',
        'TNC003': 'Cables',
        'TNC004': 'VLANs',
        'TNC005': 'Prefixes',
        'TNC006': 'IP addresses',
        'TNC007': 'Tunnels',
        'TNC008': '{d}/netbox.json missing or not JSON - did $cfmNetbox run on the manager?',
        'TNC009': '$cfmNetbox on {dest}: {e}',
        'TNC010': 'no output (global.rsc netbox set, release applied?)',
        'TNC011': 'cfm-netbox-run: state/netbox.json missing in the output',
        'TNC012': 'SSH to {dest}: {e}',
        'TNC013': 'site {s} does not exist in NetBox',
        'TNC014': 'no VLANs',
        'TNC015': 'in NetBox without cfm_role, not in the cfm inventory (device outside cfm)',
        'TNC016': 'in NetBox, not in the cfm inventory',
        'TNC017': 'in the cfm inventory, not in NetBox (site {s})',
        'TNC018': 'serial number NetBox {nb}, device {d}',
        'TNC019': 'serial number missing in NetBox (device: {d})',
        'TNC020': 'model NetBox {nb}, device reports {d}',
        'TNC021': 'role NetBox (cfm_role) {nb}, inventory {i}',
        'TNC022': 'cfm_role missing in NetBox (inventory: {i})',
        'TNC023': 'MGMT IP NetBox {nb} (primary IPv4), inventory {i}',
        'TNC024': 'no actual state from the device (state/{d} missing - not adopted or not reachable)',
        'TNC025': 'in NetBox, the device has no such port',
        'TNC026': 'on the device, missing in NetBox',
        'TNC027': 'bond in cfm, missing in NetBox (interface type LAG)',
        'TNC028': 'slave of {b} in cfm, in NetBox LAG {l}',
        'TNC029': 'in the hostfile ({s}), missing in NetBox and on the device',
        'TNC030': 'profile NetBox {nb}, cfm {c}',
        'TNC031': 'profile NetBox {nb}, cfm without profile (not in ports/portDefault)',
        'TNC032': 'cfm {c}, in NetBox no cfm_port (and no cfm_port_default)',
        'TNC033': 'profile {c} cannot be resolved in cfm: {e}',
        'TNC034': '802.1Q mode {m} in NetBox, profile {c} is not in the bridge',
        'TNC035': '802.1Q in NetBox {nb}, profile {c} gives {r}',
        'TNC036': 'enabled',
        'TNC037': 'disabled',
        'TNC038': 'disables it',
        'TNC039': 'is enabled',
        'TNC040': 'NetBox {nb}, profile {c} {r}',
        'TNC041': 'blocked by BPDU guard on the device (inactive) - switch or VM bridge behind it? Profile vport:<vid> or trunk instead of {c}, then port off and on',
        'TNC042': 'intended {c} ({r}), on the device not in the bridge - release not applied yet?',
        'TNC043': 'intended {c} ({r}), device {d} - release not applied yet?',
        'TNC044': '802.1Q mode not maintained in NetBox: {p}',
        'TNC045': 'nothing',
        'TNC046': 'NetBox {nb}, hostfile links: nothing connected here',
        'TNC047': 'NetBox {nb}, hostfile links {l}',
        'TNC048': 'NetBox {nb}, links missing in the hostfile (proposal: "{p}"="{nb}")',
        'TNC049': 'LLDP/MNDP sees {s}, no cable in NetBox',
        'TNC050': '{t} (device outside cfm)',
        'TNC051': 'NetBox {nb}, LLDP/MNDP sees {s}',
        'TNC052': 'NetBox {nb}, no neighbor reported (link down or no neighbor discovery)',
        'TNC053': 'in cfm ({c}), missing in NetBox',
        'TNC054': 'in NetBox ({nb}), not in vlans.rsc',
        'TNC055': 'name NetBox {nb}, cfm {c}',
        'TNC056': 'only in NetBox',
        'TNC057': 'VLAN NetBox {nb}, cfm {c}',
        'TNC058': ' (on {a})',
        'TNC059': 'in cfm ({c}){a}, missing in NetBox',
        'TNC060': 'on {a}, missing in NetBox',
        'TNC061': 'in NetBox on {d} {i}, not on the device',
        'TNC062': 'only in NetBox{x}',
        'TNC063': 'NetBox on {nb}, device: {d}',
        'TNC064': 'NetBox interface {d} {i}, device {r}',
        'TNC065': 'not assigned',
        'TNC066': 'MGMT of {d}, in NetBox {nb}',
        'TNC067': 'empty',
        'TNC068': '{w}: DNS name in NetBox {nb}, cfm {c}',
        'TNC069': 'on several devices ({d}) - set role VIP/VRRP in NetBox',
        'TNC070': 'NetBox without VPN module (before 3.7): site coupling not compared',
        'TNC071': 'site coupling wg-site-{s} in cfm, no tunnel in NetBox',
        'TNC072': 'only in NetBox (on {d})',
        'TNC073': '{a} deviations, {h} notes',
        'TNC074': 'No deviations.',
        'TNC075': 'NetBox comparison: site {s} <-> cfm {v}',
        'TNC076': 'Warning: {o} is now {n} (the old spelling works until cfm 1.0.0)',
        'TNC077': 'Warning: {o} is now {n} (the old name works until cfm 1.0.0)',
        'TNC078': 'compare the planning in NetBox with cfm (TODO 55)',
        'TNC079': 'URL of the NetBox',
        'TNC080': 'slug of the NetBox site',
        'TNC081': 'CA certificate (PEM) for a NetBox with its own certificate',
        'TNC082': 'do not verify the NetBox certificate',
        'TNC083': 'NetBox plan from a file instead of the API',
        'TNC084': 'FILE',
        'TNC085': 'local copy of state/ (instead of --manager)',
        'TNC086': 'user@host of the primary manager',
        'TNC087': 'as user cfm-netbox (read only, global.rsc netbox)',
        'TNC088': 'SSH key (e.g. for cfm-netbox)',
        'TNC089': 'known_hosts file for --read-only (new hosts are added)',
        'TNC090': 'give --netbox and --site (or --plan)',
        'TNC091': 'API token missing (--token-file or NETBOX_TOKEN)',
        'TNC092': 'plan saved: {f} ({n})',
        'TNC093': '--ver does not work with --read-only (cfm-netbox-run evaluates the latest release)',
        'TNC094': 'give --state or --manager',
        'TNC095': 'ERROR: {e}',
        'TNC096': 'output language (de, en; otherwise CFM_LANG or locale)',
        'TNC097': 'none',
        'TNC098': 'none',
        'TNC099': 'LLDP/MNDP sees {s}, in NetBox the cable ends at {t} (path through a patch panel not compared)',
        'TNC100': 'switched (portSwitch {n}): {a} instead of {c}',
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

PHYS_SKIP = ("virtual", "bridge", "lag")


def _ethernet_typ(t):
    """NetBox-Interface-Typ eines Ethernet-Ports (Kupfer, SFP/QSFP/...), wie ihn cfm in eth meldet"""
    return bool(re.search(r"base-|sfp|xfp|cfp|osfp|gbase|ethernet", str(t or "")))


# ---------------------------------------------------------------- Ist: Export (terse)

def _tokens(line):
    """Zerlegt eine Export-Zeile in Wörter; "…" mit Escapes, [ … ] als ein Wort."""
    out, i, n = [], 0, len(line)
    while i < n:
        c = line[i]
        if c.isspace():
            i += 1
            continue
        if c == "[":
            j = line.find("]", i)
            j = n if j < 0 else j + 1
            out.append(line[i:j])
            i = j
            continue
        buf = []
        while i < n and not line[i].isspace():
            if line[i] == '"':
                i += 1
                while i < n and line[i] != '"':
                    if line[i] == "\\" and i + 1 < n:
                        i += 1
                    buf.append(line[i])
                    i += 1
                i += 1
            else:
                buf.append(line[i])
                i += 1
        out.append("".join(buf))
    return out


def _lines(text):
    """Export-Zeilen, Fortsetzungen (\\ am Zeilenende) zusammengefügt."""
    cur = ""
    for raw in text.replace("\r", "").split("\n"):
        if raw.endswith("\\"):
            cur += raw[:-1]
            continue
        cur += raw
        if cur.strip():
            yield cur.strip()
        cur = ""


def _kv(words):
    d = {}
    for w in words:
        if "=" in w and not w.startswith("["):
            k, v = w.split("=", 1)
            d[k] = v
    return d


def _s(x):
    """Wert aus RouterOS-JSON als Text: :serialize macht aus "10" die Zahl 10.000000 (ROUTEROS-QUIRKS)"""
    if isinstance(x, bool):
        return "yes" if x else "no"
    if isinstance(x, float) and x.is_integer():
        return str(int(x))
    return "" if x is None else str(x)


def _vids(s):
    r = set()
    for p in _s(s).split(","):
        p = p.strip()
        if not p:
            continue
        if "-" in p:
            a, b = p.split("-", 1)
            r.update(range(int(a), int(b) + 1))
        elif p.isdigit():
            r.add(int(p))
    return r


def parse_export(text):
    """-> {"ren": {default-name: name}, "eth_set": [...], "bports": {if: {...}}, "bvlans": [...],
    "ips": [(adresse, interface)], "bonds": {name: [slaves]}, "vlans": {name: vid}, "wg": [namen]}"""
    r = {"ren": {}, "eth_set": [], "eth_off": set(), "bports": {}, "bvlans": [], "ips": [], "bonds": {},
         "vlans": {}, "wg": []}
    for line in _lines(text):
        if line.startswith("#") or not line.startswith("/"):
            continue
        w = _tokens(line)
        if len(w) < 2:
            continue
        menu = []
        k = 0
        while k < len(w) and "=" not in w[k] and not w[k].startswith("[") and w[k] not in ("add", "set"):
            menu.append(w[k])
            k += 1
        path = " ".join(menu)
        verb = w[k] if k < len(w) else ""
        kv = _kv(w[k + 1:])
        find = next((x for x in w if x.startswith("[")), "")
        if path == "/interface ethernet" and verb == "set":
            m = re.search(r"default-name=(\S+)", find)
            if m:
                dn = m.group(1)
                nm = kv.get("name", dn)
                if nm != dn:
                    r["ren"][dn] = nm
                r["eth_set"].append(nm)
                if kv.get("disabled") == "yes":
                    r["eth_off"].add(nm)
        elif path == "/interface bridge port" and verb == "add":
            r["bports"][kv.get("interface", "")] = {
                "pvid": int(kv.get("pvid", "1")), "frames": kv.get("frame-types", "admit-all"),
                "disabled": kv.get("disabled") == "yes"}
        elif path == "/interface bridge vlan" and verb == "add":
            r["bvlans"].append({"vids": _vids(kv.get("vlan-ids")),
                                "tagged": [x for x in kv.get("tagged", "").split(",") if x],
                                "untagged": [x for x in kv.get("untagged", "").split(",") if x]})
        elif path == "/ip address" and verb == "add":
            if kv.get("address"):
                r["ips"].append((kv["address"], kv.get("interface", "")))
        elif path == "/interface bonding" and verb == "add":
            r["bonds"][kv.get("name", "")] = [x for x in kv.get("slaves", "").split(",") if x]
        elif path == "/interface vlan" and verb == "add":
            r["vlans"][kv.get("name", "")] = int(kv.get("vlan-id", "0") or 0)
        elif path == "/interface wireguard" and verb == "add":
            r["wg"].append(kv.get("name", ""))
    return r


def ist_ports(ex):
    """Ports in der Bridge laut Export -> {port: {"untag": vid|None, "tag": set, "disabled": bool}}"""
    out = {}
    for p, bp in ex["bports"].items():
        untag = None if bp["frames"] == "admit-only-vlan-tagged" else bp["pvid"]
        out[p] = {"untag": untag, "tag": set(), "disabled": bp["disabled"] or p in ex["eth_off"]}
    for bv in ex["bvlans"]:
        for p in bv["tagged"]:
            if p in out:
                out[p]["tag"] |= bv["vids"]
        for p in bv["untagged"]:
            if p in out and out[p]["untag"] is None:
                out[p]["untag"] = min(bv["vids"]) if bv["vids"] else None
    for p in out.values():
        if p["untag"] is not None:
            p["tag"].discard(p["untag"])
    return out


# ---------------------------------------------------------------- Soll und Ist aus state/

def _readjson(path):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return None


def load_state(d):
    """-> (soll, ist). soll = state/netbox.json mit "hosts" aus state/<n>/netbox.json; ist = {n: {status, export}}"""
    soll = _readjson(os.path.join(d, "netbox.json"))
    if not soll:
        raise RuntimeError(T("TNC008", d=d))
    soll["hosts"] = {}
    ist = {}
    for n in soll.get("inv", {}):
        # Ordner je Gerät klein (TODO 103); eine ältere lokale Kopie trägt noch die Schreibweise des Inventars
        dn = n.lower() if os.path.isdir(os.path.join(d, n.lower())) or not os.path.isdir(os.path.join(d, n)) else n
        h = _readjson(os.path.join(d, dn, "netbox.json"))
        if h is not None:
            soll["hosts"][n] = h
        st = _readjson(os.path.join(d, dn, "status.dat"))
        ex = None
        try:
            with open(os.path.join(d, dn, "export.rsc"), encoding="utf-8", errors="replace") as f:
                ex = parse_export(f.read())
        except OSError:
            pass
        if st is not None or ex is not None:
            ist[n] = {"status": st or {}, "export": ex}
    return soll, ist


def _sshopts(port):
    return ["-o", "BatchMode=yes", "-o", "ConnectTimeout=10", "-o", "LogLevel=ERROR", "-p", str(port)]


def fetch_state(dest, port, base, ver, out, key=None):
    """$cfmNetbox auf dem Manager starten, dann state/ (nur die nötigen Dateien) per SFTP nach out holen."""
    arg = "" if ver is None else " ver=%d" % ver
    cmd = '/system script run cfm-mgr; :global cfmNetbox; :put ("CFMNB=" . [$cfmNetbox%s])' % arg
    kopt = ["-i", key] if key else []
    r = subprocess.run(["ssh"] + _sshopts(port) + kopt + [dest, cmd], capture_output=True, text=True, timeout=600)
    m = re.search(r"CFMNB=(\d+)", r.stdout)
    if not m:
        raise RuntimeError(T("TNC009", dest=dest, e=(r.stdout + r.stderr).strip()[-400:]))
    sopt = _sshopts(port) + kopt
    sopt[sopt.index("-p")] = "-P"

    def sftp(batch):
        subprocess.run(["sftp", "-q", "-b", "-"] + sopt + [dest], input=batch, capture_output=True, text=True,
                       timeout=600)
    sftp("get %s/state/netbox.json %s/netbox.json\n" % (base, out))
    soll = _readjson(os.path.join(out, "netbox.json")) or {}
    b = []
    for n in soll.get("inv", {}):
        n = n.lower()  # state/<gerät>/ klein (TODO 103)
        os.makedirs(os.path.join(out, n), exist_ok=True)
        for f in ("netbox.json", "status.dat", "export.rsc"):
            b.append("-get %s/state/%s/%s %s/%s/%s" % (base, n, f, out, n, f))
    sftp("\n".join(b) + "\n")
    return int(m.group(1))


def _ro_parse(raw):
    """Ausgabe von cfm-netbox-run ($cfmNetboxOut, Bytes) -> {pfad: bytes|None}; Zeilenenden kommen als LF an. Je Datei "##CFMF <pfad>" (fehlt sie:
    "##CFMF <pfad> NONE"), je Stück "##CFMC <offset>" und die Daten; :put hängt an jedes Stück ein Zeilenende an."""
    raw = raw.replace(b"\r\n", b"\n")
    out, cur, chunks = {}, None, []

    def fertig():
        if cur is not None:
            out[cur] = b"".join(chunks) if chunks is not None else None
    for part in re.split(rb"(?m)^(##CFM[FC] [^\n]*)\n", raw)[1:]:
        if part.startswith(b"##CFMF "):
            fertig()
            w = part[7:].decode("utf-8", "replace").rsplit(" NONE", 1)
            cur = w[0]
            chunks = None if part.endswith(b" NONE") else []
        elif part.startswith(b"##CFMC "):
            continue
        elif chunks is not None and cur is not None:
            chunks.append(part[:-1] if part.endswith(b"\n") else part)
    fertig()
    return out


def _ro_save(raw, out):
    """Ausgabe von cfm-netbox-run -> Dateien unter out (wie fetch_state: netbox.json, <gerät>/…); Rückgabe: Anzahl Geräte"""
    txt = raw.decode("utf-8", "replace")
    m = re.search(r"CFMNB=(\d+)", txt)
    if not m:
        raise RuntimeError("cfm-netbox-run: %s" % (txt.strip()[-400:] or T("TNC010")))
    files = _ro_parse(raw)
    got = False
    for p, data in files.items():
        if data is None or "/state/" not in p:
            continue
        rel = p.split("/state/", 1)[1]
        if ".." in rel.split("/") or rel.startswith("/"):
            continue
        dst = os.path.join(out, *rel.split("/"))
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        with open(dst, "wb") as f:
            f.write(data)
        got = got or rel == "netbox.json"
    if not got:
        raise RuntimeError(T("TNC011"))
    return int(m.group(1))


def fetch_state_lesend(dest, port, out, key=None, known_hosts=None):
    """Wie fetch_state, aber als User cfm-netbox (ssh,read; global.rsc netbox, DT2.3): startet cfm-netbox-run. Das
    wertet das letzte Release aus ($cfmNetbox) und gibt die Dateien als Text aus ($cfmNetboxOut) - der User selbst darf
    weder SFTP (Policy ftp) noch /file/read. Die Ablage (cfm oder flash/cfm) kennt der Manager selbst."""
    opt = _sshopts(port)
    if key:
        opt += ["-i", key]
    if known_hosts:
        opt += ["-o", "UserKnownHostsFile=" + known_hosts, "-o", "StrictHostKeyChecking=accept-new"]
    r = subprocess.run(["ssh"] + opt + [dest, "/system script run cfm-netbox-run"], capture_output=True, timeout=900)
    if r.returncode != 0 and not r.stdout:
        raise RuntimeError(T("TNC012", dest=dest, e=r.stderr.decode("utf-8", "replace").strip()[-400:]))
    return _ro_save(r.stdout, out)


# ---------------------------------------------------------------- Plan: NetBox REST

class NetBox:
    def __init__(self, url, token, ca=None, unsicher=False):
        self.url = url.rstrip("/")
        self.token = token
        self.ctx = None
        if unsicher:
            self.ctx = ssl._create_unverified_context()
        elif ca:
            self.ctx = ssl.create_default_context(cafile=ca)

    def get(self, path, **params):
        q = []
        for k, v in params.items():
            for x in (v if isinstance(v, (list, tuple)) else [v]):
                q.append((k, str(x)))
        q.append(("limit", "500"))
        url = self.url + "/api/" + path.strip("/") + "/?" + urllib.parse.urlencode(q)
        out = []
        while url:
            data = self.fetch(url)
            out.extend(data.get("results", []))
            url = data.get("next")
        return out

    def fetch(self, url, method="GET", data=None):
        auth = ("Bearer " if self.token.startswith("nbt_") else "Token ") + self.token
        hdr = {"Authorization": auth, "Accept": "application/json"}
        body = None
        if data is not None:
            body = json.dumps(data).encode("utf-8")
            hdr["Content-Type"] = "application/json"
        req = urllib.request.Request(url, data=body, headers=hdr, method=method)
        kw = {"context": self.ctx} if self.ctx else {}
        with urllib.request.urlopen(req, timeout=60, **kw) as r:
            return json.loads(r.read().decode("utf-8") or "{}")

    def status(self):
        return self.fetch(self.url + "/api/status/")

    # nur für tools/netbox-import.py (Start-Import); der Abgleich liest nur
    def post(self, path, data):
        return self.fetch(self.url + "/api/" + path.strip("/") + "/", "POST", data)

    def patch(self, path, oid, data):
        return self.fetch(self.url + "/api/%s/%d/" % (path.strip("/"), oid), "PATCH", data)


def _v(x, key="value"):
    return x.get(key) if isinstance(x, dict) else x


def _cf(o, k):
    v = (o.get("custom_fields") or {}).get(k)
    return v.strip() if isinstance(v, str) and v.strip() else None


def _term(t):
    """Kabel-Ende -> (gerät, interface) oder None (Front-Port, Circuit …)"""
    if t.get("object_type") != "dcim.interface":
        return None
    o = t.get("object") or {}
    return ((o.get("device") or {}).get("name"), o.get("name"))


def _term_other(t):
    """Kabel-Ende, das kein Interface ist, als Text: "rearport Patchfeld:3" (TODO 112)"""
    o = t.get("object") or {}
    typ = str(t.get("object_type") or "?").split(".")[-1]
    dev = (o.get("device") or {}).get("name")
    name = o.get("name") or o.get("display") or o.get("id") or "?"
    return "%s %s" % (typ, "%s:%s" % (dev, name) if dev else name)


def same_neighbor(seen, nb):
    """LLDP/MNDP-Nachbar (gerät, interface) passt zum Kabelende in NetBox (TODO 112): Gerät mit vollem Namen oder
    erstem Label des DNS-Namens ("host.example.org" = "host"), Groß-/Kleinschreibung egal; Interface ebenso, ein
    Nachbar ohne Interface passt zu jedem."""
    sd, si = str(seen[0] or "").lower(), str(seen[1] or "").lower()
    nd, ni = str(nb[0] or "").lower(), str(nb[1] or "").lower()
    if sd != nd and sd.split(".")[0] != nd.split(".")[0]:
        return False
    return not si or si == ni


def plan_from_netbox(nb, site, vlan_group=None):
    sites = nb.get("dcim/sites", slug=site)
    if not sites:
        raise RuntimeError(T("TNC013", s=site))
    sid = sites[0]["id"]
    plan = {"site": site, "devices": {}, "interfaces": {}, "cables": [], "vlans": {}, "prefixes": {}, "ips": [],
            "tunnels": {}}
    ids = {}
    for d in nb.get("dcim/devices", site_id=sid):
        if not d.get("name"):
            continue
        ids[d["id"]] = d["name"]
        dt = d.get("device_type") or {}
        role = d.get("role") or d.get("device_role") or {}
        pip = (d.get("primary_ip4") or {}).get("address")
        plan["devices"][d["name"]] = {
            "serial": d.get("serial") or "", "model": dt.get("model") or "", "part": dt.get("part_number") or "",
            "nbrole": role.get("name") or "", "role": _cf(d, "cfm_role"), "port_default": _cf(d, "cfm_port_default"),
            "ip": pip.split("/")[0] if pip else None, "status": _v(d.get("status"))}
        plan["interfaces"][d["name"]] = {}
    for i in nb.get("dcim/interfaces", site_id=sid):
        dn = (i.get("device") or {}).get("name")
        if dn not in plan["interfaces"]:
            continue
        plan["interfaces"][dn][i["name"]] = {
            "type": _v(i.get("type")) or "", "enabled": i.get("enabled", True), "mode": _v(i.get("mode")),
            "untag": (i.get("untagged_vlan") or {}).get("vid"),
            "tag": sorted(v["vid"] for v in (i.get("tagged_vlans") or []) if v.get("vid") is not None),
            "lag": (i.get("lag") or {}).get("name"), "spec": _cf(i, "cfm_port"),
            # MAC für den Abgleich der Kabel zu Geräten ohne LLDP-Identität (TODO 112): bis 4.1 mac_address, ab 4.2
            # primary_mac_address
            "mac": (i.get("mac_address") or (i.get("primary_mac_address") or {}).get("mac_address") or "").upper()}
    for c in nb.get("dcim/cables", site_id=sid):
        a = [_term(t) for t in c.get("a_terminations") or []]
        b = [_term(t) for t in c.get("b_terminations") or []]
        ao = [_term_other(t) for t in c.get("a_terminations") or [] if not _term(t)]
        bo = [_term_other(t) for t in c.get("b_terminations") or [] if not _term(t)]
        a = [x for x in a if x]
        b = [x for x in b if x]
        if len(a) == 1 and len(b) == 1:
            plan["cables"].append([a[0][0], a[0][1], b[0][0], b[0][1]])
        # Interface an einem Patchfeld o.ä. (Rear-/Front-Port, Circuit): Ende merken, damit der Abgleich das nennt
        # statt "kein Kabel" (TODO 112)
        for x, other in ((a, bo), (b, ao)):
            if len(x) == 1 and other:
                plan.setdefault("cable_ends", []).append([x[0][0], x[0][1], ", ".join(other)])
    vl = nb.get("ipam/vlans", group=vlan_group) if vlan_group else nb.get("ipam/vlans", site_id=sid)
    for v in vl:
        plan["vlans"][str(v["vid"])] = v.get("name") or ""
    seen = set()

    def addip(a):
        if a["id"] in seen:
            return
        seen.add(a["id"])
        ao = a.get("assigned_object") or {}
        dev = (ao.get("device") or {}).get("name") if a.get("assigned_object_type") == "dcim.interface" else None
        plan["ips"].append({"addr": a["address"], "dns": a.get("dns_name") or "", "dev": dev,
                            "if": ao.get("name") if dev else None, "role": _v(a.get("role"))})
    for p in nb.get("ipam/prefixes", site_id=sid):
        plan["prefixes"][p["prefix"]] = (p.get("vlan") or {}).get("vid")
        # Adressen nur aus der VRF des Prefix (DT2.6): Netze, die mehrere Standorte gleich nutzen, liegen je Standort
        # in einer eigenen VRF - ohne den Filter kämen die Adressen des anderen Standorts mit
        vrf = (p.get("vrf") or {}).get("id")
        for a in nb.get("ipam/ip-addresses", parent=p["prefix"], vrf_id=vrf if vrf else "null"):
            addip(a)
    if ids:
        for a in nb.get("ipam/ip-addresses", device_id=list(ids)):
            addip(a)
        try:
            for t in nb.get("vpn/tunnel-terminations", device_id=list(ids)):
                tn = (t.get("tunnel") or {}).get("name")
                term = t.get("termination") or {}
                dev = (term.get("device") or {}).get("name")
                oip = (t.get("outside_ip") or {}).get("address")
                if tn and oip:
                    # outside IP der Termination: Vorschlag für endpoint (netbox-adopt.py, TODO 55)
                    plan.setdefault("tunnel_out", {})[tn] = _host(oip)
                if tn:
                    plan["tunnels"].setdefault(tn, [])
                    if dev and dev not in plan["tunnels"][tn]:
                        plan["tunnels"][tn].append(dev)
        except Exception:  # NetBox < 3.7: kein VPN-Modul
            plan["tunnels"] = None
    return plan


# ---------------------------------------------------------------- Abgleich

# Bereich (Überschrift im Bericht, Reihenfolge) -> Code in --json; Art -> Code
AREA = {"Geräte": "devices", "Ports": "ports", "Kabel": "cables", "VLANs": "vlans", "Prefixe": "prefixes",
        "IP-Adressen": "ips", "Tunnel": "tunnels"}
KIND = {"abweichung": "deviation", "hinweis": "note", "info": "info"}
AREA_TEXT = dict(zip(AREA.values(), ['TNC001', 'TNC002', 'TNC003', 'TNC004', 'TNC005', 'TNC006', 'TNC007']))


def area_name(code):
    """Überschrift eines Bereichs im Bericht (Sprache LANG)."""
    return T(AREA_TEXT[code])


class Befunde:
    def __init__(self):
        self.items = []

    def add(self, bereich, art, obj, text):
        # JSON (--json) englisch seit 0.9.1 (DG1.7.2): area/kind/object/text, Werte als feste Codes
        self.items.append({"area": AREA[bereich], "kind": KIND[art], "object": obj, "text": text})

    def abw(self, bereich, obj, text):
        self.add(bereich, "abweichung", obj, text)

    def hinweis(self, bereich, obj, text):
        self.add(bereich, "hinweis", obj, text)

    def info(self, bereich, obj, text):
        self.add(bereich, "info", obj, text)


def _norm(s):
    # hochgestellte Ziffern wie Ziffern: "hAP ax³" ist nicht "hAP ax" (RouterOS meldet "hAP ax^2", NetBox "hAP ax²")
    s = str(s or "").translate(str.maketrans("¹²³⁴⁵⁶⁷⁸⁹⁰", "1234567890"))
    return re.sub(r"[^a-z0-9]", "", s.lower())


def modell_passt(model, part, board, rb=None):
    """NetBox-Gerätetyp (Modell, Teilenummer) passt zum Gerät: board-name (z.B. "hAP ax²", "CRS326-24G-2S+") oder
    Routerboard-Modell (z.B. "C52iG-5HaxD2HaxD"); die Library hängt oft noch etwas an (RM, IN, TC)."""
    have = [_norm(x) for x in (model, part) if x]
    want = [_norm(x) for x in (board, rb) if x]
    return any(h and w and (h == w or (len(w) >= 4 and h.startswith(w)) or (len(h) >= 4 and w.startswith(h)))
               for h in have for w in want)


def _roles(s):
    return set(x.strip() for x in str(s or "").split(",") if x.strip() and x.strip() != "base")


def _host(addr):
    return str(addr).split("/")[0]


def soll_ports(soll, name, eth):
    """Soll je Port: {port: {"spec","untag","tag","bridge","disabled"} | {"bond": name}}; eth = Ethernet-Ports"""
    h = (soll.get("hosts") or {}).get(name) or {}
    ports = h.get("ports") or {}
    slaves = h.get("slaves") or {}
    out = {}
    for p, e in ports.items():
        if p != "*":
            out[p] = e
    if isinstance(slaves, list):  # leeres Array serialisiert RouterOS als []
        slaves = {}
    for p in eth:
        if p in slaves:
            out[p] = {"bond": slaves[p]}
        elif p not in out and "*" in ports:
            out[p] = ports["*"]
    return out


def _resolved(e):
    if not e or "bond" in e or e.get("err"):
        return None
    untag = int(_s(e["untag"])) if _s(e.get("untag")).isdigit() else None
    return {"untag": untag, "tag": _vids(e.get("tag")), "bridge": bool(e.get("bridge", True)),
            "disabled": bool(e.get("disabled"))}


def _plan_native(pi, all_vids):
    """802.1Q-Einstellung eines NetBox-Interfaces -> {"untag","tag"} oder None (kein Modus gepflegt)"""
    mode = pi.get("mode")
    if not mode:
        return None
    untag = pi.get("untag")
    if mode == "access":
        return {"untag": untag, "tag": set()}
    if mode == "tagged-all":
        return {"untag": untag, "tag": set(all_vids) - {untag}}
    return {"untag": untag, "tag": set(pi.get("tag") or [])}


def _fmt(r):
    t = []
    if r["untag"] is not None:
        t.append("untagged %s" % r["untag"])
    if r["tag"]:
        t.append("tagged " + ",".join(str(x) for x in sorted(r["tag"])))
    return " ".join(t) or T("TNC014")


def abgleich(plan, soll, ist, alle=False):
    B = Befunde()
    inv = soll.get("inv") or {}
    pdev = plan.get("devices") or {}
    soll_vids = set(int(v) for v in (soll.get("vlans") or {}) if str(v).isdigit())

    # --- Geräte ---
    for n in sorted(set(pdev) | set(inv)):
        p, s, i = pdev.get(n), inv.get(n), (ist.get(n) or {}).get("status") or {}
        if p and not s:
            # ohne cfm_role ein Gerät außerhalb von cfm (Server, NAS, ...) - nur Hinweis (DT2.7)
            if p.get("role") is None:
                B.hinweis("Geräte", n, T("TNC015"))
            else:
                B.abw("Geräte", n, T("TNC016"))
            continue
        if s and not p:
            B.abw("Geräte", n, T("TNC017", s=plan.get("site")))
            continue
        serial = _s(i.get("serial") or s.get("serial"))
        if p["serial"] and serial and not str(serial).startswith("SERIAL-") and p["serial"] != serial:
            B.abw("Geräte", n, T("TNC018", nb=p["serial"], d=serial))
        elif not p["serial"] and serial and not str(serial).startswith("SERIAL-"):
            B.hinweis("Geräte", n, T("TNC019", d=serial))
        board = i.get("model")
        if board and (p["model"] or p["part"]):
            if not modell_passt(p["model"], p["part"], board, i.get("rb")):
                B.hinweis("Geräte", n, T("TNC020", nb=p["model"] or p["part"],
                                     d=board + (" (%s)" % i["rb"] if i.get("rb") else "")))
        if p["role"] is not None and _roles(p["role"]) != _roles(s.get("role")):
            B.abw("Geräte", n, T("TNC021", nb=p["role"], i=s.get("role")))
        elif p["role"] is None:
            B.hinweis("Geräte", n, T("TNC022", i=s.get("role")))
        if p["ip"] and s.get("ip") and p["ip"] != s.get("ip"):
            B.abw("Geräte", n, T("TNC023", nb=p["ip"], i=s.get("ip")))
        if n in inv and n not in ist:
            B.hinweis("Geräte", n, T("TNC024", d=n.lower()))

    # --- Ports ---
    for n in sorted(set(pdev) & set(inv)):
        pif = (plan.get("interfaces") or {}).get(n) or {}
        st = (ist.get(n) or {}).get("status") or {}
        ex = (ist.get(n) or {}).get("export")
        eth = list(st.get("eth") or [])
        bpdu = set(st.get("bpdu") or [])
        if not eth and ex:
            eth = sorted(set(ex["eth_set"]) | {p for p in ex["bports"] if p not in ex["bonds"]})
        bonds = set((ex or {}).get("bonds", {}))
        sp = soll_ports(soll, n, eth or [k for k, v in pif.items() if v["type"] not in PHYS_SKIP])
        sh = (soll.get("hosts") or {}).get(n) or {}
        bonds |= {k for k in (sh.get("bonds") or {})}
        bonds |= set((sh.get("slaves") or {}).values())
        phys = {k: v for k, v in pif.items() if v["type"] not in ("virtual", "bridge") and
                not str(v["type"]).startswith("ieee802.11")}
        # Ports, die cfm nicht meldet und die keine Ethernet-Ports sind (USB als "lte" aus der Device-Type-Library,
        # Mobilfunk, "other"): bleiben in NetBox, aus dem Abgleich ausgenommen (DT2.7); meldet cfm sie, zählen sie
        phys = {k: v for k, v in phys.items() if k in eth or v["type"] == "lag" or _ethernet_typ(v["type"])}
        if eth:
            for p in sorted(set(phys) - set(eth) - bonds):
                if phys[p]["type"] != "lag":
                    B.abw("Ports", "%s %s" % (n, p), T("TNC025"))
            for p in sorted(set(eth) - set(pif)):
                B.abw("Ports", "%s %s" % (n, p), T("TNC026"))
        for b in sorted(bonds - set(pif)):
            B.abw("Ports", "%s %s" % (n, b), T("TNC027"))
        ip_ports = ist_ports(ex) if ex else {}
        palt = ((soll.get("hosts") or {}).get(n) or {}).get("portAlt") or {}
        if isinstance(palt, list):  # leeres Array serialisiert RouterOS als []
            palt = {}
        nomode = []
        pdef = pdev[n]["port_default"]
        all_vids = set(int(v) for v in plan.get("vlans") or {} if str(v).isdigit()) or soll_vids
        for p in sorted(set(phys) | set(sp)):
            if p == "*":
                continue
            pi, se = phys.get(p), sp.get(p)
            obj = "%s %s" % (n, p)
            if se and "bond" in se:
                if pi and pi.get("lag") != se["bond"]:
                    B.abw("Ports", obj, T("TNC028", b=se["bond"], l=pi.get("lag") or T("TNC097")))
                continue
            if not pi:
                if se and p not in eth and p not in bonds:
                    B.hinweis("Ports", obj, T("TNC029", s=_s(se.get("spec"))))
                continue
            pspec = pi["spec"] or (pdef if pi["type"] not in ("lag",) and not pi.get("lag") else None)
            sspec = _s(se.get("spec")) or None if se else None
            if pspec != sspec:
                if pspec and sspec:
                    B.abw("Ports", obj, T("TNC030", nb=pspec, c=sspec))
                elif pspec:
                    B.abw("Ports", obj, T("TNC031", nb=pspec))
                else:
                    B.abw("Ports", obj, T("TNC032", c=sspec))
            rs = _resolved(se)
            if se and se.get("err"):
                B.abw("Ports", obj, T("TNC033", c=sspec, e=se["err"]))
            if rs and pspec == sspec:
                pn = _plan_native(pi, all_vids)
                if pn is None:
                    if rs["bridge"]:
                        nomode.append(p)
                elif not rs["bridge"]:
                    B.hinweis("Ports", obj, T("TNC034", m=pi["mode"], c=sspec))
                elif pn["untag"] != rs["untag"] or pn["tag"] != rs["tag"]:
                    B.abw("Ports", obj, T("TNC035", nb=_fmt(pn), c=sspec, r=_fmt(rs)))
                if rs["disabled"] == pi.get("enabled", True):
                    B.hinweis("Ports", obj, T("TNC040", nb=T("TNC036") if pi.get("enabled", True) else T("TNC037"), c=sspec,
                                                   r=T("TNC038") if rs["disabled"] else T("TNC039")))
            if p in bpdu:
                # TODO 100: der Port steht in der Bridge, RouterOS hat ihn wegen empfangener BPDUs abgeschaltet
                B.abw("Ports", obj, T("TNC041", c=sspec or "access"))
            elif rs and ex is not None and rs["bridge"]:
                ii = ip_ports.get(p)
                # umschaltbarer Port (DP1.4, TODO 112): steht er im alt-Profil, ist das kein ausstehender Release
                ae = palt.get(p)
                ra = _resolved(ae)
                if ra and ((ii is None and not ra["bridge"]) or
                           (ii is not None and ra["bridge"] and ii["untag"] == ra["untag"] and ii["tag"] == ra["tag"])):
                    B.info("Ports", obj, T("TNC100", n=_s(ae.get("name")), a=_s(ae.get("spec")), c=sspec))
                elif ii is None:
                    B.hinweis("Ports", obj, T("TNC042", c=sspec, r=_fmt(rs)))
                elif ii["untag"] != rs["untag"] or ii["tag"] != rs["tag"]:
                    B.hinweis("Ports", obj, T("TNC043", c=sspec, r=_fmt(rs), d=_fmt(ii)))
        if nomode:
            B.hinweis("Ports", n, T("TNC044", p=", ".join(nomode)))

    # --- Kabel ---
    peer_plan = {}
    for a, ai, b, bi in plan.get("cables") or []:
        peer_plan[(a, ai)] = (b, bi)
        peer_plan[(b, bi)] = (a, ai)
    end_other = {(d, i): t for d, i, t in plan.get("cable_ends") or []}
    for n in sorted(set(pdev) & set(inv)):
        links = ((soll.get("hosts") or {}).get(n) or {}).get("links") or {}
        nbs = {}
        nbmacs = {}
        for e in ((ist.get(n) or {}).get("status") or {}).get("nb") or []:
            if len(e) > 3 and str(e[3])[1:]:
                nbmacs.setdefault(e[0], set()).add(str(e[3])[1:].upper())
            if len(e) >= 3:
                # ohne Identität (z.B. ein PC): MAC und Plattform zeigen; [3] = "m"MAC, [4] = Plattform
                ident = e[1] or ("%s %s" % (str(e[3])[1:] if len(e) > 3 else "", e[4] if len(e) > 4 else "")).strip()
                nbs.setdefault(e[0], []).append((ident, e[2]))
        ports = {p for (d, p) in peer_plan if d == n} | set(links) | set(nbs)
        for p in sorted(ports):
            obj = "%s %s" % (n, p)
            pp = peer_plan.get((n, p))
            ptxt = "%s:%s" % pp if pp else T("TNC045")
            sl = links.get(p)
            if sl is not None:
                sl = _s(sl)
                if sl == "-":
                    if pp:
                        B.abw("Kabel", obj, T("TNC046", nb=ptxt))
                elif ":" in sl:
                    if not pp or "%s:%s" % pp != sl:
                        B.abw("Kabel", obj, T("TNC047", nb=ptxt, l=sl))
                elif not pp or pp[0] != sl:
                    B.abw("Kabel", obj, T("TNC047", nb=ptxt, l=sl))
            elif pp and pp[0] in inv:
                B.hinweis("Kabel", obj, T("TNC048", nb=ptxt, p=p))
            seen = nbs.get(p) or []
            if seen:
                if not pp and (n, p) in end_other:
                    B.hinweis("Kabel", obj, T("TNC099", t=end_other[(n, p)],
                                              s=", ".join("%s:%s" % x if x[1] else x[0] for x in seen)))
                elif not pp:
                    txt = T("TNC049", s=", ".join("%s:%s" % x if x[1] else x[0] for x in seen))
                    if any(x[0] in inv for x in seen):
                        B.abw("Kabel", obj, txt)
                    else:  # Gerät außerhalb von cfm (Fritzbox, PC): in NetBox optional
                        B.hinweis("Kabel", obj, T("TNC050", t=txt))
                elif not any(same_neighbor(x, pp) for x in seen) and not (
                        ((plan.get("interfaces") or {}).get(pp[0]) or {}).get(pp[1], {}).get("mac") in nbmacs.get(p, ())):
                    # passt weder Name noch MAC des Kabelendes in NetBox (der Import ordnet ebenso über die MAC zu)
                    B.abw("Kabel", obj, T("TNC051", nb=ptxt, s=", ".join("%s:%s" % x for x in seen)))
            elif pp and pp[0] in inv and n in ist and ist[n].get("status"):
                B.hinweis("Kabel", obj, T("TNC052", nb=ptxt))

    # --- VLANs ---
    sv = {str(k): _s(v.get("name")) for k, v in (soll.get("vlans") or {}).items()}
    pv = plan.get("vlans") or {}
    for vid in sorted(set(sv) | set(pv), key=lambda x: int(x) if x.isdigit() else 0):
        if vid not in pv:
            B.abw("VLANs", vid, T("TNC053", c=sv[vid]))
        elif vid not in sv:
            B.abw("VLANs", vid, T("TNC054", nb=pv[vid]))
        elif _norm(pv[vid]) != _norm(sv[vid]):
            B.hinweis("VLANs", vid, T("TNC055", nb=pv[vid], c=sv[vid]))

    # --- Prefixe ---
    snets = {}
    for vid, v in (soll.get("vlans") or {}).items():
        if v.get("net"):
            snets[str(ipaddress.ip_network(v["net"], strict=False))] = int(vid)
    wg = soll.get("wg") or {}
    if not wg.get("peers"):  # ohne Peers bleibt der Fernzugang aus (wireguard.rsc): kein Netz, keine Adresse
        wg = {"sites": wg.get("sites")}
    if wg.get("net"):
        snets[str(ipaddress.ip_network(wg["net"], strict=False))] = None
    pp_ = {}
    for k, v in (plan.get("prefixes") or {}).items():
        try:
            pp_[str(ipaddress.ip_network(k, strict=False))] = v
        except ValueError:
            pass
    for net in sorted(set(snets) | set(pp_)):
        if net not in pp_:
            B.abw("Prefixe", net, T("TNC053", c="VLAN %s" % snets[net] if snets[net] else "WireGuard"))
        elif net not in snets:
            B.info("Prefixe", net, T("TNC056"))
        elif snets[net] and pp_[net] != snets[net]:
            B.abw("Prefixe", net, T("TNC057", nb=pp_[net] or T("TNC098"), c=snets[net]))

    # --- IP-Adressen ---
    pips = {}
    for a in plan.get("ips") or []:
        pips.setdefault(_host(a["addr"]), []).append(a)
    sips = {}

    def s_add(ip, was, dev=None, dns=None):
        if ip:
            sips.setdefault(ip, []).append({"was": was, "dev": dev, "dns": dns})
    for n, s in inv.items():
        s_add(s.get("ip"), "MGMT", n)
    for vid, v in (soll.get("vlans") or {}).items():
        if v.get("gw") and v.get("l3", True):
            s_add(v["gw"], "Gateway VLAN %s" % vid)
    for l in soll.get("leases") or []:
        s_add(l.get("ip"), "Lease VLAN %s" % _s(l.get("vlan")), dns=_s(l.get("name")))
    if wg.get("router"):
        s_add(wg["router"], "WireGuard Router")
    for pn, a in (wg.get("peers") or {}).items():
        s_add(a, "WireGuard Peer", dns=pn)
    iips = {}
    for n, x in ist.items():
        for addr, ifn in ((x.get("export") or {}).get("ips") or []):
            iips.setdefault(_host(addr), []).append((n, ifn))
    dom = str((soll.get("g") or {}).get("domain") or "")
    for ip in sorted(set(sips) | set(iips) | set(pips), key=lambda x: tuple(int(o) for o in x.split(".")) if re.match(r"^[\d.]+$", x) else (999,)):
        pl, sl, il = pips.get(ip) or [], sips.get(ip) or [], iips.get(ip) or []
        was = ", ".join(sorted(set(e["was"] for e in sl)))
        if (sl or il) and not pl:
            if sl:
                auf = T("TNC058", a=", ".join("%s %s" % x for x in il)) if il else ""
                B.abw("IP-Adressen", ip, T("TNC059", c=was, a=auf))
            else:
                B.abw("IP-Adressen", ip, T("TNC060", a=", ".join("%s %s" % x for x in il)))
            continue
        if pl and not sl and not il:
            pa = pl[0]
            if pa["dev"] in inv:
                B.abw("IP-Adressen", ip, T("TNC061", d=pa["dev"], i=pa["if"]))
            elif alle:
                B.info("IP-Adressen", ip, T("TNC062", x=" (%s)" % pa["dns"] if pa["dns"] else ""))
            continue
        devs_ist = {d for d, _ in il}
        for pa in pl:
            if pa["dev"] and il and pa["dev"] not in devs_ist:
                B.abw("IP-Adressen", ip, T("TNC063", nb=pa["dev"], d=", ".join("%s %s" % x for x in il)))
            elif pa["dev"] and il:
                ifs = {f for d, f in il if d == pa["dev"]}
                if pa["if"] not in ifs:
                    B.hinweis("IP-Adressen", ip, T("TNC064", d=pa["dev"], i=pa["if"], r=", ".join(sorted(ifs))))
        for e in sl:
            if e["was"] == "MGMT" and not any(pa["dev"] == e["dev"] for pa in pl):
                B.abw("IP-Adressen", ip, T("TNC066", d=e["dev"], nb=", ".join(pa["dev"] or T("TNC065") for pa in pl)))
            if e["dns"]:
                names = {_norm(pa["dns"]) for pa in pl}
                want = {_norm(e["dns"]), _norm("%s.%s" % (e["dns"], dom))}
                if not names & want:
                    B.hinweis("IP-Adressen", ip, T("TNC068", w=e["was"], nb=", ".join(pa["dns"] or T("TNC067") for pa in pl), c=e["dns"]))
        if len(il) > 1 and len(devs_ist) > 1 and not any(pa["role"] in ("vip", "vrrp", "anycast") for pa in pl):
            B.hinweis("IP-Adressen", ip, T("TNC069", d=", ".join(sorted(devs_ist))))

    # --- Tunnel (Standortkopplung) ---
    sites = (wg.get("sites") or {})
    tun = plan.get("tunnels")
    if tun is None:
        if sites:
            B.hinweis("Tunnel", "-", T("TNC070"))
    else:
        names = {t: t for t in tun}
        names.update({t[len("wg-site-"):]: t for t in tun if t.startswith("wg-site-")})
        for sn in sorted(sites):
            if sn not in names:
                B.abw("Tunnel", sn, T("TNC071", s=sn))
        for t in sorted(tun):
            key = t[len("wg-site-"):] if t.startswith("wg-site-") else t
            if key not in sites:
                B.info("Tunnel", t, T("TNC072", d=", ".join(tun[t])))
    if not alle:
        B.items = [x for x in B.items if x["kind"] != "info"]
    return B.items


# ---------------------------------------------------------------- Ausgabe

ART = {"deviation": "✘", "note": "!", "info": "·"}


def bericht(items, kopf):
    out = [kopf]
    for b, code in AREA.items():
        xs = [x for x in items if x["area"] == code]
        if not xs:
            continue
        out.append("")
        out.append(area_name(code))
        for x in xs:
            out.append("  %s %-22s %s" % (ART[x["kind"]], x["object"], x["text"]))
    na = sum(1 for x in items if x["kind"] == "deviation")
    nh = sum(1 for x in items if x["kind"] == "note")
    out.append("")
    out.append(T("TNC073", a=na, h=nh) if items else T("TNC074"))
    return "\n".join(out) + "\n"


# Optionen bis cfm 0.9.0 (deutsch, DG1.7.2) -> englisch; gehen bis 1.0.0 mit Warnung
OLD_OPTS = {"--unsicher": "--insecure", "--lesend": "--read-only", "--plan-speichern": "--save-plan", "--alle": "--all",
            "--schreiben": "--write", "--typ-yaml": "--type-yaml", "--vrf-netz": "--vrf-net", "--ist": "--live",
            "--plan-uebernehmen": "--adopt-plan", "--ueberschreiben": "--overwrite", "--diff-datei": "--diff-file"}


def renamed(old, new):
    """Warnung der Weiterleitung unter dem alten Dateinamen (netbox-abgleich.py, netbox-uebernahme.py)."""
    print(T("TNC077", o=old, n=new), file=sys.stderr)


def old_options(argv):
    """Deutsche Optionen (vor 0.9.0) in die englischen umsetzen, je eine Warnung nach stderr."""
    argv = list(sys.argv[1:] if argv is None else argv)
    out = []
    for x in argv:
        k, eq, v = x.partition("=")
        if k in OLD_OPTS:
            print(T("TNC076", o=k, n=OLD_OPTS[k]), file=sys.stderr)
            x = OLD_OPTS[k] + eq + v
        out.append(x)
    return out


def main(argv=None):
    argv = old_options(argv)
    set_lang(next((argv[i + 1] for i, x in enumerate(argv[:-1]) if x == "--lang"), None))
    ap = argparse.ArgumentParser(description=T("TNC078"))
    ap.add_argument("--netbox", help=T("TNC079"))
    ap.add_argument("--token-file")
    ap.add_argument("--site", help=T("TNC080"))
    ap.add_argument("--vlan-group")
    ap.add_argument("--ca", help=T("TNC081"))
    ap.add_argument("--insecure", dest="unsicher", action="store_true", help=T("TNC082"))
    ap.add_argument("--plan", help=T("TNC083"))
    ap.add_argument("--save-plan", dest="plan_speichern", metavar=T("TNC084"))
    ap.add_argument("--state", help=T("TNC085"))
    ap.add_argument("--manager", help=T("TNC086"))
    ap.add_argument("--port", type=int, default=22)
    ap.add_argument("--read-only", dest="lesend", action="store_true", help=T("TNC087"))
    ap.add_argument("--key", help=T("TNC088"))
    ap.add_argument("--known-hosts", help=T("TNC089"))
    ap.add_argument("--base", default="cfm")
    ap.add_argument("--ver", type=int)
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--all", dest="alle", action="store_true")
    ap.add_argument("--lang", help=T("TNC096"))
    a = ap.parse_args(argv)
    tmp = None
    try:
        if a.plan:
            with open(a.plan, encoding="utf-8") as f:
                plan = json.load(f)
        else:
            if not a.netbox or not a.site:
                ap.error(T("TNC090"))
            tok = os.environ.get("NETBOX_TOKEN", "")
            if a.token_file:
                with open(a.token_file, encoding="utf-8") as f:
                    tok = f.read().strip()
            if not tok:
                ap.error(T("TNC091"))
            plan = plan_from_netbox(NetBox(a.netbox, tok, a.ca, a.unsicher), a.site, a.vlan_group)
        if a.plan_speichern:
            with open(a.plan_speichern, "w", encoding="utf-8") as f:
                json.dump(plan, f, indent=1, ensure_ascii=False, sort_keys=True)
            if not a.state and not a.manager:
                # nur NetBox lesen (z.B. vor dem Rollout von $cfmNetbox): Plan speichern, kurz zusammenfassen
                print(T("TNC092", f=a.plan_speichern, n=", ".join(
                    "%s %d" % (k, len(v)) for k, v in sorted(plan.items()) if isinstance(v, (list, dict)))))
                return 0
        if a.state:
            d = a.state
        elif a.manager:
            tmp = tempfile.mkdtemp(prefix="cfm-nb-")
            if a.lesend:
                if a.ver is not None:
                    ap.error(T("TNC093"))
                fetch_state_lesend(a.manager, a.port, tmp, a.key, a.known_hosts)
            else:
                fetch_state(a.manager, a.port, a.base, a.ver, tmp, a.key)
            d = tmp
        else:
            ap.error(T("TNC094"))
        soll, ist = load_state(d)
        items = abgleich(plan, soll, ist, a.alle)
    except (RuntimeError, OSError, ValueError) as e:
        print(T("TNC095", e=e), file=sys.stderr)
        return 2
    finally:
        if tmp:
            shutil.rmtree(tmp, ignore_errors=True)
    if a.json:
        json.dump(items, sys.stdout, indent=1, ensure_ascii=False)
        sys.stdout.write("\n")
    else:
        src = "v%s" % soll.get("v") if soll.get("v") else "work/"
        sys.stdout.write(bericht(items, T("TNC075", s=plan.get("site", "?"), v=src)))
    return 1 if any(x["kind"] == "deviation" for x in items) else 0


if __name__ == "__main__":
    sys.exit(main())
