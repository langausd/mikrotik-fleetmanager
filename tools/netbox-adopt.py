#!/usr/bin/env python3
"""netbox-adopt – Plan aus NetBox als Vorschlag für die Site-Daten (TODO 55, DT2.5).

Gegenrichtung zu netbox-import.py: Was in NetBox geplant ist, wird als unified diff gegen ein Site-Overlay gezeigt
(oder mit --write dort eingetragen). NetBox selbst schreibt nie in cfm (DT2.2) – das Tool läuft beim Admin, und
übernommen wird erst mit upload-seed.sh --site (bzw. dem cfm-Editor) und einem Release.

  hosts/<gerät>.rsc  "ports" aus dem Custom Field cfm_port der Interfaces, "portDefault" aus cfm_port_default,
                     "links" aus Kabeln zwischen zwei Geräten mit Hostfile ("<port>"="<gerät>:<port>")
  leases.rsc         Adressen mit DNS-Namen in einem Prefix mit VLAN mit MAC (am Interface des Geräts bzw. der VM, sonst
                     "cfm-Lease <MAC>" in der Beschreibung wie vom Start-Import), die keinem cfm-Gerät gehören: neue Lease bzw. geänderte MAC/Adresse (Name = erstes Label des DNS-Namens)
  vlans.rsc          VLANs, die es nur in NetBox gibt, als Kommentar-Vorschlag am Ende (Zone, DHCP usw. entscheidet der Admin)
  Bonds (DP2.1)      LAG-Interfaces eines Geräts -> "bonds"={"<LAG>"={"slaves"="<Mitglieder>"}} im Hostfile (andere
                     Schlüssel wie mode bleiben), das Profil (cfm_port der LAG) unter "ports"
  MLAG (DP2.2)       LAG gleichen Namens an beiden Knoten eines Paars aus mlag.rsc -> Zeile
                     :set ($cfmMlag->"<Paar>"->"bonds"->"<LAG>") {"id"=…;"ports"=…;"profile"=…} am Ende von mlag.rsc
                     (neue id = höchste des Paars + 1, prüfen); peer-<Paar> nur verglichen
  wireguard.rsc      Tunnel wg-site-<Standort> nur in NetBox -> Kommentar-Vorschlag für "sites" (pubkey, nets ergänzt
                     der Admin; endpoint aus der outside IP der Termination, wenn gepflegt)

Nichts wird gelöscht: Was nur in cfm steht, nennt das Tool als Hinweis. Kommentare und Reihenfolge der Dateien bleiben;
neue Einträge kommen ans Ende des jeweiligen Blocks. Lässt sich ein Block nicht sicher lesen, gibt es einen Hinweis.

Aufruf (aus dem Wurzelverzeichnis des Repos):
  tools/netbox-adopt.py --overlay site-a --netbox https://netbox.example --token-file <ro-token> --site <slug>
  tools/netbox-adopt.py --overlay site-a --plan plan.json         # Plan aus netbox-compare.py --save-plan
  … --diff-file vorschlag.diff    Diff zusätzlich als Datei (anwenden: patch -p1 -d site-a < vorschlag.diff)
  … --write                    die Dateien im Overlay ändern
Exit-Code: 0 = keine Änderung, 1 = Vorschlag vorhanden, 2 = Fehler.
"""
import argparse
import difflib
import importlib.util
import ipaddress
import json
import os
import re
import sys
import urllib.error

HERE = os.path.dirname(os.path.abspath(__file__))
# netbox-compare.py (bis 0.9.0 netbox-abgleich.py: Kopie mit altem Stand daneben geht auch)
_ab = os.path.join(HERE, "netbox-compare.py")
if not os.path.exists(_ab):
    _ab = os.path.join(HERE, "netbox-abgleich.py")
_spec = importlib.util.spec_from_file_location("nbabgleich", _ab)
ab = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(ab)

# --- cfm-i18n: erzeugt von tools/i18n.py embed aus cfm/i18n/*.tsv, nicht von Hand ändern ---
_I18N = {
    'de': {
        'TNA001': "{w}: kein ':global cfmHost {{' über mehrere Zeilen - {k} von Hand",
        'TNA002': '{w}: {k} nicht lesbar - von Hand',
        'TNA003': '{w}: Ende von {k} nicht gefunden - von Hand',
        'TNA004': '{w}: Zeile in {k} nicht lesbar ({l}) - von Hand',
        'TNA005': "{w}: kein ':global cfmHost {{' - {k} von Hand",
        'TNA006': "{w}: kein ':global cfmHost {{' über mehrere Zeilen - bonds von Hand",
        'TNA007': '{w}: bonds nicht sicher lesbar (Kommentar im Block?) - von Hand: {b}',
        'TNA008': '{w}: bonds nicht lesbar - von Hand',
        'TNA009': 'leases.rsc: {n} (VLAN {v}) steht als :set-Zeile - von Hand ändern auf {m} .{i}',
        'TNA010': "leases.rsc: keine Zeile ':global cfmLeases' - {n} von Hand",
        'TNA011': 'leases.rsc: Ende des Blocks {v} nicht gefunden - {n} von Hand',
        'TNA012': 'leases.rsc: Ende von cfmLeases nicht gefunden - {n} von Hand',
        'TNA013': 'Site {s} gibt es in NetBox nicht',
        'TNA014': 'NetBox {a}: DNS-Name {d} ist kein gültiger Lease-Name',
        'TNA015': 'NetBox {a} ({d}): keine MAC am Interface - keine Lease',
        'TNA016': 'mlag.rsc nicht lesbar - MLAG-Bonds von Hand',
        'TNA017': 'NetBox-Gerät {d}: kein Hostfile im Overlay (neues Gerät: $cfmEnroll, Hostfile anlegen)',
        'TNA018': '{d} {i}: Slave einer LAG in NetBox, im Hostfile unter ports ({c}) - gilt nicht, von Hand entfernen',
        'TNA019': '{d} {l}: LAG ohne Mitglieder in NetBox - nicht übernommen',
        'TNA020': '{d} {l}: LAG ohne cfm_port in NetBox - Profil unter ports von Hand',
        'TNA021': '{d}: Bond {l} nur in cfm (in NetBox keine LAG) - bleibt',
        'TNA022': '{d} {i}: in NetBox ohne cfm_port, im Hostfile {c} (bleibt)',
        'TNA023': 'leases.rsc fehlt im Overlay',
        'TNA024': 'Lease {n}: in cfm VLAN {a}, in NetBox VLAN {b} - von Hand umziehen',
        'TNA025': 'Lease {n} (VLAN {v}) nur in cfm - bleibt',
        'TNA026': 'mlag.rsc {p}: Knoten {n} nicht beide in NetBox - nicht abgeglichen',
        'TNA027': 'mlag.rsc {p}: peer {c}, in NetBox LAG peer-{p} an {d}: {m} - von Hand',
        'TNA028': 'mlag.rsc {p}: LAG {l} ohne Mitglieder an einem Knoten - nicht übernommen',
        'TNA029': 'mlag.rsc {p}: LAG {l} mit verschiedenem cfm_port ({na} {sa}, {nb} {sb}) - {sa} genommen',
        'TNA030': 'mlag.rsc {p}: LAG {l} ohne cfm_port in NetBox - Profil von Hand',
        'TNA031': '# {l}: id {i} neu vergeben - prüfen (je Paar eindeutig)',
        'TNA032': 'mlag.rsc {p}: Bond {l} nur in cfm (in NetBox keine LAG an beiden Knoten) - bleibt',
        'TNA033': '# Vorschlag aus NetBox (netbox-adopt.py), MLAG-Bonds (DP2.2):',
        'TNA034': 'wireguard.rsc nicht lesbar - Tunnel von Hand',
        'TNA035': 'NetBox-Tunnel {t}: kein Name für eine Standortkopplung (wg-site-<standort>, klein) - nicht übernommen',
        'TNA036': 'Standortkopplung {s} nur in cfm (kein Tunnel wg-site-{s} in NetBox) - bleibt',
        'TNA037': '# Vorschlag aus NetBox (netbox-adopt.py) - Standortkopplung (DR4.3): pubkey (wgsitepub der Gegenstelle) und nets ergänzen, dann einkommentieren:',
        'TNA038': 'wireguard.rsc: Vorschlag aus NetBox steht schon drin',
        'TNA039': '# Vorschlag aus NetBox (netbox-adopt.py) - zone, dhcp usw. ergänzen und in cfmVlans aufnehmen:',
        'TNA040': 'vlans.rsc: Vorschlag aus NetBox steht schon drin ({v})',
        'TNA041': 'Plan aus NetBox als Vorschlag für die Site-Daten (TODO 55, DT2.5)',
        'TNA042': 'Site-Overlay (Verzeichnis mit hosts/, leases.rsc, vlans.rsc)',
        'TNA043': 'NetBox-Plan aus Datei (netbox-compare.py --save-plan; ohne Leases)',
        'TNA044': 'DATEI',
        'TNA045': 'Dateien im Overlay ändern',
        'TNA046': 'Ausgabesprache (de, en; sonst CFM_LANG bzw. Locale)',
        'TNA047': 'Overlay {o} gibt es nicht',
        'TNA048': '--netbox und --site (oder --plan) angeben',
        'TNA049': 'API-Token fehlt (--token-file oder NETBOX_TOKEN)',
        'TNA050': 'FEHLER: NetBox {c} {r}',
        'TNA051': 'FEHLER: {e}',
        'TNA052': 'Hinweis: {h}',
        'TNA053': '{n} Dateien im Overlay geändert - prüfen (git diff), dann upload-seed.sh --site und Release',
        'TNA054': '{n} Dateien mit Vorschlag{d} - mit --write ins Overlay übernehmen',
        'TNA055': ' (auch in {f})',
        'TNA056': 'Keine Änderung: Das Overlay entspricht dem Plan in NetBox.',
    },
    'en': {
        'TNA001': "{w}: no multi-line ':global cfmHost {{' - {k} by hand",
        'TNA002': '{w}: {k} not readable - by hand',
        'TNA003': '{w}: end of {k} not found - by hand',
        'TNA004': '{w}: line in {k} not readable ({l}) - by hand',
        'TNA005': "{w}: no ':global cfmHost {{' - {k} by hand",
        'TNA006': "{w}: no multi-line ':global cfmHost {{' - bonds by hand",
        'TNA007': '{w}: bonds not safely readable (comment in the block?) - by hand: {b}',
        'TNA008': '{w}: bonds not readable - by hand',
        'TNA009': 'leases.rsc: {n} (VLAN {v}) is a :set line - change by hand to {m} .{i}',
        'TNA010': "leases.rsc: no line ':global cfmLeases' - {n} by hand",
        'TNA011': 'leases.rsc: end of block {v} not found - {n} by hand',
        'TNA012': 'leases.rsc: end of cfmLeases not found - {n} by hand',
        'TNA013': 'site {s} does not exist in NetBox',
        'TNA014': 'NetBox {a}: DNS name {d} is not a valid lease name',
        'TNA015': 'NetBox {a} ({d}): no MAC on the interface - no lease',
        'TNA016': 'mlag.rsc not readable - MLAG bonds by hand',
        'TNA017': 'NetBox device {d}: no hostfile in the overlay (new device: $cfmEnroll, create a hostfile)',
        'TNA018': '{d} {i}: slave of a LAG in NetBox, in the hostfile under ports ({c}) - does not apply, remove by hand',
        'TNA019': '{d} {l}: LAG without members in NetBox - not adopted',
        'TNA020': '{d} {l}: LAG without cfm_port in NetBox - profile under ports by hand',
        'TNA021': '{d}: bond {l} only in cfm (no LAG in NetBox) - stays',
        'TNA022': '{d} {i}: in NetBox without cfm_port, in the hostfile {c} (stays)',
        'TNA023': 'leases.rsc missing in the overlay',
        'TNA024': 'lease {n}: in cfm VLAN {a}, in NetBox VLAN {b} - move by hand',
        'TNA025': 'lease {n} (VLAN {v}) only in cfm - stays',
        'TNA026': 'mlag.rsc {p}: nodes {n} not both in NetBox - not compared',
        'TNA027': 'mlag.rsc {p}: peer {c}, in NetBox LAG peer-{p} on {d}: {m} - by hand',
        'TNA028': 'mlag.rsc {p}: LAG {l} without members on one node - not adopted',
        'TNA029': 'mlag.rsc {p}: LAG {l} with different cfm_port ({na} {sa}, {nb} {sb}) - took {sa}',
        'TNA030': 'mlag.rsc {p}: LAG {l} without cfm_port in NetBox - profile by hand',
        'TNA031': '# {l}: id {i} newly assigned - check (unique per pair)',
        'TNA032': 'mlag.rsc {p}: bond {l} only in cfm (no LAG on both nodes in NetBox) - stays',
        'TNA033': '# Proposal from NetBox (netbox-adopt.py), MLAG bonds (DP2.2):',
        'TNA034': 'wireguard.rsc not readable - tunnels by hand',
        'TNA035': 'NetBox tunnel {t}: not a name for a site coupling (wg-site-<site>, lowercase) - not adopted',
        'TNA036': 'site coupling {s} only in cfm (no tunnel wg-site-{s} in NetBox) - stays',
        'TNA037': '# Proposal from NetBox (netbox-adopt.py) - site coupling (DR4.3): add pubkey (wgsitepub of the peer) and nets, then uncomment:',
        'TNA038': 'wireguard.rsc: the proposal from NetBox is already in it',
        'TNA039': '# Proposal from NetBox (netbox-adopt.py) - add zone, dhcp etc. and include in cfmVlans:',
        'TNA040': 'vlans.rsc: the proposal from NetBox is already in it ({v})',
        'TNA041': 'plan from NetBox as a proposal for the site data (TODO 55, DT2.5)',
        'TNA042': 'site overlay (directory with hosts/, leases.rsc, vlans.rsc)',
        'TNA043': 'NetBox plan from a file (netbox-compare.py --save-plan; without leases)',
        'TNA044': 'FILE',
        'TNA045': 'change the files in the overlay',
        'TNA046': 'output language (de, en; otherwise CFM_LANG or locale)',
        'TNA047': 'overlay {o} does not exist',
        'TNA048': 'give --netbox and --site (or --plan)',
        'TNA049': 'API token missing (--token-file or NETBOX_TOKEN)',
        'TNA050': 'ERROR: NetBox {c} {r}',
        'TNA051': 'ERROR: {e}',
        'TNA052': 'Note: {h}',
        'TNA053': '{n} files changed in the overlay - check (git diff), then upload-seed.sh --site and release',
        'TNA054': '{n} files with a proposal{d} - take them into the overlay with --write',
        'TNA055': ' (also in {f})',
        'TNA056': 'No change: the overlay matches the plan in NetBox.',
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

ENTRY = re.compile(r'^(\s*)"([^"]+)"="([^"]*)"(;?)\s*$')
NAME_OK = re.compile(r"^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?$")


def natkey(s):
    return [int(t) if t.isdigit() else t for t in re.split(r"(\d+)", s)]


# ---------------------------------------------------------------- Hostfile

def _host_block(lines):
    """Zeilenbereich von ':global cfmHost {' bis zur schließenden '}' -> (start, ende) oder None"""
    st = next((i for i, l in enumerate(lines) if re.match(r"^:global cfmHost \{\s*$", l)), None)
    if st is None:
        return None
    en = next((i for i in range(st + 1, len(lines)) if re.match(r"^\}\s*$", lines[i])), None)
    return (st, en) if en is not None else None


def set_map(text, key, want, hinweise, wer):
    """Block "key"={…} im Hostfile: Werte aus want setzen (nichts löschen). -> neuer Text"""
    if not want:
        return text
    lines = text.split("\n")
    hb = _host_block(lines)
    if not hb:
        hinweise.append(T("TNA001", w=wer, k=key))
        return text
    st, en = hb
    kre = re.compile(r'^(\s*)"%s"=\{(.*)$' % re.escape(key))
    bi = next((i for i in range(st + 1, en) if kre.match(lines[i])), None)
    if bi is None:
        # neuer Block als erster Eintrag (endet mit ";", weil danach noch etwas kommt) oder einziger
        last = en - 1 > st
        body = ['    "%s"="%s"%s' % (k, v, ";" if j < len(want) - 1 else "")
                for j, (k, v) in enumerate(sorted(want.items(), key=lambda x: natkey(x[0])))]
        new = ['  "%s"={' % key] + body + ["  }" + (";" if last else "")]
        lines[st + 1:st + 1] = new
        return "\n".join(lines)
    m = kre.match(lines[bi])
    rest = m.group(2)
    if rest.strip():
        # einzeilig: "ports"={"a"="b";"c"="d"};
        mm = re.match(r'^(.*?)\}(;?)\s*$', rest)
        if not mm:
            hinweise.append(T("TNA002", w=wer, k=key))
            return text
        items = re.findall(r'"([^"]+)"="([^"]*)"', mm.group(1))
        cur = dict(items)
        order = [k for k, _ in items] + [k for k in sorted(want, key=natkey) if k not in dict(items)]
        cur.update(want)
        lines[bi] = '%s"%s"={%s}%s' % (m.group(1), key, ";".join('"%s"="%s"' % (k, cur[k]) for k in order), mm.group(2))
        return "\n".join(lines)
    # mehrzeilig
    ei = next((i for i in range(bi + 1, en + 1) if re.match(r"^\s*\}(;?)\s*$", lines[i])), None)
    if ei is None:
        hinweise.append(T("TNA003", w=wer, k=key))
        return text
    rows = []
    for i in range(bi + 1, ei):
        if not lines[i].strip():
            continue
        e = ENTRY.match(lines[i])
        if not e:
            hinweise.append(T("TNA004", w=wer, k=key, l=lines[i].strip()))
            return text
        rows.append([e.group(1), e.group(2), e.group(3)])
    ind = rows[0][0] if rows else "    "
    have = {r[1] for r in rows}
    for r in rows:
        if r[1] in want:
            r[2] = want[r[1]]
    for k in sorted(want, key=natkey):
        if k not in have:
            rows.append([ind, k, want[k]])
    body = ['%s"%s"="%s"%s' % (r[0], r[1], r[2], ";" if j < len(rows) - 1 else "") for j, r in enumerate(rows)]
    lines[bi + 1:ei] = body
    return "\n".join(lines)


def set_scalar(text, key, val, hinweise, wer):
    lines = text.split("\n")
    hb = _host_block(lines)
    if not hb:
        hinweise.append(T("TNA005", w=wer, k=key))
        return text
    st, en = hb
    kre = re.compile(r'^(\s*)"%s"="([^"]*)"(;?)\s*$' % re.escape(key))
    for i in range(st + 1, en):
        m = kre.match(lines[i])
        if m:
            lines[i] = '%s"%s"="%s"%s' % (m.group(1), key, val, m.group(3))
            return "\n".join(lines)
    lines.insert(st + 1, '  "%s"="%s"%s' % (key, val, ";" if en - 1 > st else ""))
    return "\n".join(lines)


def host_values(text, key):
    """aktuelle Einträge eines Blocks (ein- oder mehrzeilig) und Skalare -> dict"""
    m = re.search(r'"%s"=\{(.*?)\}' % re.escape(key), text, re.S)
    return dict(re.findall(r'"([^"]+)"="([^"]*)"', m.group(1))) if m else {}


def host_scalar(text, key):
    m = re.search(r'^\s*"%s"="([^"]*)"' % re.escape(key), text, re.M)
    return m.group(1) if m else None


# ---------------------------------------------------------------- RouterOS-Arrays lesen (mlag.rsc, wireguard.rsc, bonds)

_TOK = re.compile(r'\s+|#[^\n]*|"(?:\\.|[^"\\])*"|->|[{}();=]|\$?-?[A-Za-z0-9_.:/+]+')


def _tokens(text):
    out = []
    for m in _TOK.finditer(text):
        t = m.group(0)
        if t.strip() and not t.startswith("#"):
            out.append(t)
    return out


def _val(tk, i):
    """Wert ab tk[i] -> (wert, nächster Index); Arrays als dict (mit Schlüsseln) bzw. list"""
    t = tk[i]
    if t == "(":
        v, i = _val(tk, i + 1)
        if tk[i] != ")":
            raise ValueError("')' erwartet")
        return v, i + 1
    if t == "{":
        d, lst, i = {}, [], i + 1
        while tk[i] != "}":
            if tk[i].startswith('"') and tk[i + 1] == "=":
                k = tk[i][1:-1]
                v, i = _val(tk, i + 2)
                d[k] = v
            else:
                v, i = _val(tk, i)
                lst.append(v)
            if tk[i] == ";":
                i += 1
        return (d if d or not lst else lst), i + 1
    if t.startswith('"'):
        return re.sub(r'\\(.)', r'\1', t[1:-1]), i + 1
    if re.match(r"^-?\d+$", t):
        return int(t), i + 1
    return t, i + 1


def ros_global(text, var):
    """:global <var> {…} bzw. ({}) samt späterer Zeilen :set ($var->"a"->"b") <wert> -> dict"""
    r = {}
    tk = _tokens(text)
    i = 0
    while i < len(tk):
        if tk[i] == ":global" and i + 1 < len(tk) and tk[i + 1] == var and i + 2 < len(tk) and tk[i + 2] in ("{", "("):
            v, i = _val(tk, i + 2)
            r = v if isinstance(v, dict) else {}
            continue
        if tk[i] == ":set" and i + 2 < len(tk) and tk[i + 1] == "(" and tk[i + 2] == "$" + var:
            j, path = i + 3, []
            while tk[j] == "->":
                path.append(tk[j + 1][1:-1])
                j += 2
            v, i = _val(tk, j + 1)
            cur = r
            for k in path[:-1]:
                cur = cur.setdefault(k, {})
                if not isinstance(cur, dict):
                    break
            else:
                if path:
                    cur[path[-1]] = v
            continue
        i += 1
    return r


def ros_lit(v):
    """Python-Wert -> RouterOS-Literal (dict mit Schlüsseln, Text in Anführungszeichen, Zahlen ohne)"""
    if isinstance(v, dict):
        return "{" + ";".join('"%s"=%s' % (k, ros_lit(x)) for k, x in v.items()) + "}"
    if isinstance(v, list):
        return "{" + ";".join(ros_lit(x) for x in v) + "}"
    if isinstance(v, int):
        return str(v)
    return '"%s"' % str(v).replace("\\", "\\\\").replace('"', '\\"')


def set_bonds(text, want, hinweise, wer):
    """Hostfile "bonds" setzen: want {LAG: slaves}; vorhandene Einträge behalten ihre übrigen Schlüssel -> neuer Text"""
    if not want:
        return text
    lines = text.split("\n")
    hb = _host_block(lines)
    if not hb:
        hinweise.append(T("TNA006", w=wer))
        return text
    st, en = hb
    bi = next((i for i in range(st + 1, en) if re.match(r'^\s*"bonds"=\{', lines[i])), None)
    if bi is None:
        body = {k: {"slaves": v} for k, v in sorted(want.items(), key=lambda x: natkey(x[0]))}
        lines.insert(st + 1, '  "bonds"=%s%s' % (ros_lit(body), ";" if en - 1 > st else ""))
        return "\n".join(lines)
    # Ende des Blocks per Klammerzählung (Zeichenketten mit Klammern gibt es in bonds nicht)
    depth, ei = 0, None
    for i in range(bi, en + 1):
        for ch in lines[i]:
            depth += ch == "{"
            depth -= ch == "}"
        if depth == 0:
            ei = i
            break
    blk = "\n".join(lines[bi:ei + 1]) if ei is not None else ""
    if ei is None or "#" in blk:
        hinweise.append(T("TNA007", w=wer, b=", ".join('"%s"={"slaves"="%s"}' % kv for kv in sorted(want.items()))))
        return text
    try:
        cur = ros_global(":global X {%s}" % blk.strip().rstrip(";"), "X").get("bonds") or {}
    except (ValueError, IndexError):
        hinweise.append(T("TNA008", w=wer))
        return text
    for k, v in want.items():
        e = cur.get(k) if isinstance(cur.get(k), dict) else {}
        cur[k] = dict({"slaves": v}, **{x: y for x, y in e.items() if x != "slaves"}) if k not in cur else dict(e, slaves=v)
    semi = ";" if blk.rstrip().endswith(";") else ""
    ind = re.match(r"^(\s*)", lines[bi]).group(1)
    if ei == bi:
        new = ['%s"bonds"=%s%s' % (ind, ros_lit(cur), semi)]
    else:
        items = list(cur.items())
        new = ['%s"bonds"={' % ind] + ['%s  "%s"=%s%s' % (ind, k, ros_lit(v), ";" if j < len(items) - 1 else "")
                                       for j, (k, v) in enumerate(items)] + ["%s}%s" % (ind, semi)]
    lines[bi:ei + 1] = new
    return "\n".join(lines)


def host_bonds(text):
    """Hostfile "bonds" -> dict (leer, wenn es keinen Block gibt oder er nicht lesbar ist)"""
    m = re.search(r'"bonds"=\{', text)
    if not m:
        return {}
    depth, i = 0, m.end() - 1
    for j in range(i, len(text)):
        depth += text[j] == "{"
        depth -= text[j] == "}"
        if depth == 0:
            try:
                b = ros_global(":global X {%s}" % text[m.start():j + 1], "X").get("bonds")
            except (ValueError, IndexError):
                return {}
            return b if isinstance(b, dict) else {}
    return {}


def _lags(ifs):
    """LAG-Interfaces eines Geräts -> {LAG: (spec, [Mitglieder])}"""
    out = {}
    for n, e in ifs.items():
        if e.get("type") == "lag":
            out[n] = ((e.get("spec") or "").strip(), sorted((m for m, x in ifs.items() if x.get("lag") == n), key=natkey))
    return out


# ---------------------------------------------------------------- Leases

LBLOCK = re.compile(r'^  "(\d+)"=\{\s*$')
LENTRY = re.compile(r'^(\s*)"([A-Za-z0-9-]+)"=\{(.*)\}(;?)\s*$')


def parse_leases(text):
    """-> {vid: {name: {"mac", "ip", "line"}}} aus Block- und :set-Form"""
    r = {}
    vid = None
    for i, l in enumerate(text.split("\n")):
        if l.startswith("#"):
            continue
        b = LBLOCK.match(l)
        if b:
            vid = b.group(1)
            r.setdefault(vid, {})
            continue
        if re.match(r"^  \}", l):
            vid = None
            continue
        e = LENTRY.match(l)
        if e and vid:
            f = e.group(3)
            mac = re.search(r'"mac"="([^"]*)"', f)
            ip = re.search(r'"ip"=(\d+)', f)
            r[vid][e.group(2)] = {"mac": (mac.group(1) if mac else "").upper(), "ip": int(ip.group(1)) if ip else None, "line": i}
            continue
        s = re.match(r'^:set \(\$cfmLeases->"(\d+)"(?:->"([A-Za-z0-9-]+)")?\) (.*)$', l)
        if s:
            v = s.group(1)
            ents = [(s.group(2), s.group(3))] if s.group(2) else re.findall(r'"([A-Za-z0-9-]+)"=(\{[^{}]*\})', s.group(3))
            for n, f in ents:
                mac = re.search(r'"mac"="([^"]*)"', f)
                ip = re.search(r'"ip"=(\d+)', f)
                r.setdefault(v, {})[n] = {"mac": (mac.group(1) if mac else "").upper(), "ip": int(ip.group(1)) if ip else None,
                                          "line": None}
    return r


def lease_text(mac, ip):
    return '{"mac"="%s";"ip"=%d}' % (mac, ip)


def leases_apply(text, changes, hinweise):
    """changes: [(vid, name, mac, ip, alt)] alt = bestehender Eintrag oder None -> neuer Text"""
    lines = text.split("\n")
    for vid, name, mac, ip, alt in changes:
        if alt:
            if alt["line"] is None:
                hinweise.append(T("TNA009", n=name, v=vid, m=mac, i=ip))
                continue
            e = LENTRY.match(lines[alt["line"]])
            f = e.group(3)
            f = re.sub(r'"mac"="[^"]*"', '"mac"="%s"' % mac, f)
            f = re.sub(r'"ip"=\d+', '"ip"=%d' % ip, f)
            lines[alt["line"]] = '%s"%s"={%s}%s' % (e.group(1), name, f, e.group(4))
            continue
        ent = '"%s"=%s' % (name, lease_text(mac, ip))
        g = next((i for i, l in enumerate(lines) if l.startswith(":global cfmLeases")), None)
        if g is None:
            hinweise.append(T("TNA010", n=name))
            continue
        if lines[g].strip() == ":global cfmLeases ({})":
            lines[g:g + 1] = [":global cfmLeases {", '  "%s"={' % vid, "    " + ent, "  }", "}"]
            continue
        bs = next((i for i in range(g, len(lines)) if lines[i] == '  "%s"={' % vid), None)
        if bs is not None:
            be = next((i for i in range(bs + 1, len(lines)) if re.match(r"^  \}", lines[i])), None)
            if be is None:
                hinweise.append(T("TNA011", v=vid, n=name))
                continue
            if be > bs + 1 and not lines[be - 1].rstrip().endswith(";"):
                lines[be - 1] = lines[be - 1].rstrip() + ";"
            lines.insert(be, "    " + ent)
            continue
        # neuer Block vor der schließenden Klammer von cfmLeases
        ce = next((i for i in range(g + 1, len(lines)) if re.match(r"^\}\s*$", lines[i])), None)
        if ce is None:
            hinweise.append(T("TNA012", n=name))
            continue
        if ce > g + 1 and not lines[ce - 1].rstrip().endswith(";"):
            lines[ce - 1] = lines[ce - 1].rstrip() + ";"
        lines[ce:ce] = ['  "%s"={' % vid, "    " + ent, "  }"]
    return "\n".join(lines)


def netbox_leases(nb, site, cfm_devs):
    """Adressen mit DNS-Namen in Prefixen mit VLAN, Interface mit MAC, kein cfm-Gerät ->
    [{"vid", "name", "mac", "addr", "net"}], Hinweise"""
    sites = nb.get("dcim/sites", slug=site)
    if not sites:
        raise RuntimeError(T("TNA013", s=site))
    out, hin = [], []
    low = {d.lower() for d in cfm_devs}
    for p in nb.get("ipam/prefixes", site_id=sites[0]["id"]):
        vid = (p.get("vlan") or {}).get("vid")
        if vid is None:
            continue
        net = ipaddress.ip_network(p["prefix"], strict=False)
        for a in nb.get("ipam/ip-addresses", parent=p["prefix"]):
            dns = (a.get("dns_name") or "").strip()
            if not dns:
                continue
            ao = a.get("assigned_object") or {}
            typ = a.get("assigned_object_type")
            owner = ((ao.get("device") or {}).get("name") if typ == "dcim.interface"
                     else (ao.get("virtual_machine") or {}).get("name") if typ == "virtualization.vminterface" else None)
            if owner and owner.lower() in low:
                continue  # Adresse eines cfm-Geräts
            if ab._v(a.get("role")) in ("vip", "vrrp", "anycast"):
                continue
            name = dns.split(".")[0]
            if not NAME_OK.match(name):
                hin.append(T("TNA014", a=a["address"], d=dns))
                continue
            mac = ""
            if typ in ("dcim.interface", "virtualization.vminterface") and ao.get("id"):
                path = "dcim/interfaces" if typ == "dcim.interface" else "virtualization/interfaces"
                i = nb.get(path, id=ao["id"])
                i = i[0] if i else {}
                mac = i.get("mac_address") or (i.get("primary_mac_address") or {}).get("mac_address") or ""
            if not mac:
                # vom Start-Import (netbox-import.py): Beschreibung "cfm-Lease <MAC>"
                m = re.search(r"cfm-Lease ((?:[0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2})", a.get("description") or "")
                mac = m.group(1) if m else ""
            if not mac:
                hin.append(T("TNA015", a=a["address"], d=dns))
                continue
            out.append({"vid": str(vid), "name": name, "mac": mac.upper(),
                        "addr": a["address"].split("/")[0], "net": str(net)})
    return out, hin


# ---------------------------------------------------------------- VLANs

def vlan_ids(text):
    return set(re.findall(r'^\s*"(\d+)"=\{', text, re.M))


# ---------------------------------------------------------------- Ablauf

def vorschlag(plan, overlay, nb_leases=None):
    """-> ({relpfad: (alt, neu)}, hinweise)"""
    files, hin = {}, []

    def rd(rel):
        try:
            with open(os.path.join(overlay, rel), encoding="utf-8") as f:
                return f.read()
        except OSError:
            return None
    hdir = os.path.join(overlay, "hosts")
    hosts = {}
    if os.path.isdir(hdir):
        for fn in os.listdir(hdir):
            if fn.endswith(".rsc") and not fn.endswith(".post.rsc"):
                hosts[fn[:-4].lower()] = fn[:-4]
    # MLAG-Paare aus dem Overlay (DP2.2): LAGs gleichen Namens an beiden Knoten gehören nach mlag.rsc
    mtext = rd("mlag.rsc")
    try:
        mlag = ros_global(mtext, "cfmMlag") if mtext else {}
    except (ValueError, IndexError):
        mlag = {}
        hin.append(T("TNA016"))
    node_of = {}
    for pn, pr in mlag.items():
        if isinstance(pr, dict):
            for nd in str(pr.get("nodes") or "").split(","):
                if nd.strip():
                    node_of[nd.strip().lower()] = pn
    lags = {dn: _lags(plan.get("interfaces", {}).get(dn) or {}) for dn in plan.get("devices") or {}}
    mlag_lags = set()   # (gerät, LAG)
    for pn, pr in mlag.items():
        if not isinstance(pr, dict):
            continue
        nodes = [x.strip() for x in str(pr.get("nodes") or "").split(",") if x.strip()]
        nbn = {d.lower(): d for d in lags}
        nds = [nbn.get(x.lower()) for x in nodes]
        if len(nodes) != 2 or None in nds:
            continue
        for dn in nds:
            mlag_lags.add((dn, "peer-" + pn))
        both = sorted(set(lags[nds[0]]) & set(lags[nds[1]]) - {"peer-" + pn}, key=natkey)
        for ln in both:
            mlag_lags.add((nds[0], ln))
            mlag_lags.add((nds[1], ln))
    for dn in sorted(plan.get("devices") or {}):
        hn = hosts.get(dn.lower())
        if not hn:
            hin.append(T("TNA017", d=dn))
            continue
        rel = "hosts/%s.rsc" % hn
        alt = rd(rel)
        neu = alt
        d = plan["devices"][dn]
        ifs = plan.get("interfaces", {}).get(dn) or {}
        cur = host_values(alt, "ports")
        want = {}
        slaves = {m for ln, (_, ms) in lags.get(dn, {}).items() for m in ms}
        for ifn, e in ifs.items():
            spec = (e.get("spec") or "").strip()
            if e.get("type") in ("bridge", "virtual") or not spec or ifn in slaves or (dn, ifn) in mlag_lags:
                continue
            if e.get("type") == "lag" and not lags[dn][ifn][1]:
                continue
            if cur.get(ifn) != spec:
                want[ifn] = spec
        for ifn in sorted(set(cur) & slaves, key=natkey):
            hin.append(T("TNA018", d=dn, i=ifn, c=cur[ifn]))
        # Bonds (DP2.1): LAGs mit Mitgliedern, die nicht zu einem MLAG-Paar gehören
        hbo = host_bonds(alt)
        bw = {}
        for ln, (spec, ms) in sorted(lags.get(dn, {}).items(), key=lambda x: natkey(x[0])):
            if (dn, ln) in mlag_lags:
                continue
            if not ms:
                hin.append(T("TNA019", d=dn, l=ln))
                continue
            have = hbo.get(ln) if isinstance(hbo.get(ln), dict) else None
            if not have or sorted(str(have.get("slaves") or "").split(","), key=natkey) != ms:
                bw[ln] = ",".join(ms)
            if not spec and ln not in cur:
                hin.append(T("TNA020", d=dn, l=ln))
        for ln in sorted(set(hbo) - set(lags.get(dn, {})), key=natkey):
            hin.append(T("TNA021", d=dn, l=ln))
        for ifn in cur:
            if ifn in ifs and not (ifs[ifn].get("spec") or "").strip():
                hin.append(T("TNA022", d=dn, i=ifn, c=cur[ifn]))
        neu = set_bonds(neu, bw, hin, rel)
        neu = set_map(neu, "ports", want, hin, rel)
        pd = (d.get("port_default") or "").strip()
        if pd and host_scalar(alt, "portDefault") != pd:
            neu = set_scalar(neu, "portDefault", pd, hin, rel)
        # Kabel zwischen zwei Geräten mit Hostfile
        cl = host_values(alt, "links")
        lw = {}
        for a, ai, b, bi in plan.get("cables") or []:
            for x, xi, y, yi in ((a, ai, b, bi), (b, bi, a, ai)):
                if x == dn and y.lower() in hosts and cl.get(xi) != "%s:%s" % (y, yi):
                    lw[xi] = "%s:%s" % (y, yi)
        neu = set_map(neu, "links", lw, hin, rel)
        if neu != alt:
            files[rel] = (alt, neu)
    # Leases
    if nb_leases is not None:
        rel = "leases.rsc"
        alt = rd(rel)
        if alt is None:
            hin.append(T("TNA023"))
        else:
            have = parse_leases(alt)
            byname = {n: (v, e) for v, ls in have.items() for n, e in ls.items()}
            ch = []
            seen = set()
            for l in nb_leases:
                h = int(ipaddress.ip_address(l["addr"])) - int(ipaddress.ip_network(l["net"]).network_address)
                seen.add(l["name"])
                old = byname.get(l["name"])
                if old and old[0] != l["vid"]:
                    hin.append(T("TNA024", n=l["name"], a=old[0], b=l["vid"]))
                    continue
                if old and old[1]["mac"] == l["mac"] and old[1]["ip"] == h:
                    continue
                ch.append((l["vid"], l["name"], l["mac"], h, old[1] if old else None))
            for n in sorted(byname):
                if n not in seen:
                    hin.append(T("TNA025", n=n, v=byname[n][0]))
            if ch:
                files[rel] = (alt, leases_apply(alt, ch, hin))
    # MLAG-Bonds (DP2.2)
    if mtext is not None:
        add = []
        nbn = {d.lower(): d for d in lags}
        for pn, pr in sorted(mlag.items()):
            if not isinstance(pr, dict):
                continue
            nodes = [x.strip() for x in str(pr.get("nodes") or "").split(",") if x.strip()]
            nds = [nbn.get(x.lower()) for x in nodes]
            if len(nodes) != 2 or None in nds:
                hin.append(T("TNA026", p=pn, n=",".join(nodes)))
                continue
            la, lb = lags[nds[0]], lags[nds[1]]
            peer = sorted(str(pr.get("peer") or "").split(","), key=natkey)
            for dn, l in ((nds[0], la), (nds[1], lb)):
                pe = l.get("peer-" + pn)
                if pe and pe[1] and pe[1] != peer:
                    hin.append(T("TNA027", p=pn, c=",".join(peer), d=dn, m=",".join(pe[1])))
            bonds = pr.get("bonds") if isinstance(pr.get("bonds"), dict) else {}
            ids = [b.get("id") for b in bonds.values() if isinstance(b, dict) and isinstance(b.get("id"), int)]
            nid = max(ids + [10]) + 1
            for ln in sorted(set(la) & set(lb) - {"peer-" + pn}, key=natkey):
                (sa, ma), (sb, mb) = la[ln], lb[ln]
                if not ma or not mb:
                    hin.append(T("TNA028", p=pn, l=ln))
                    continue
                if sa and sb and sa != sb:
                    hin.append(T("TNA029", p=pn, l=ln, na=nds[0], sa=sa, nb=nds[1], sb=sb))
                ports = ",".join(ma) if ma == mb else {nodes[0]: ",".join(ma), nodes[1]: ",".join(mb)}
                prof = sa or sb
                e = bonds.get(ln) if isinstance(bonds.get(ln), dict) else None
                if e:
                    ep = e.get("ports")
                    ep = ep if isinstance(ep, dict) else str(ep or "")
                    if ep == ports and (not prof or e.get("profile") == prof):
                        continue
                    w = {"id": e.get("id"), "ports": ports, "profile": prof or e.get("profile") or ""}
                    add.append(':set ($cfmMlag->"%s"->"bonds"->"%s") %s' % (pn, ln, ros_lit(w)))
                else:
                    if not prof:
                        hin.append(T("TNA030", p=pn, l=ln))
                    w = {"id": nid, "ports": ports, "profile": prof or "?"}
                    nid += 1
                    add.append(T("TNA031", l=ln, i=w["id"]))
                    add.append(':set ($cfmMlag->"%s"->"bonds"->"%s") %s' % (pn, ln, ros_lit(w)))
            for ln in sorted(set(bonds) - (set(la) & set(lb)), key=natkey):
                hin.append(T("TNA032", p=pn, l=ln))
        if add:
            files["mlag.rsc"] = (mtext, mtext.rstrip("\n") + "\n\n" + T("TNA033") + "\n" +
                                 "\n".join(add) + "\n")
    # WireGuard: Standortkopplung (DR4.3) als Kommentar-Vorschlag
    tun = plan.get("tunnels")
    wtext = rd("wireguard.rsc")
    if tun and wtext is not None:
        try:
            sites = (ros_global(wtext, "cfmWg").get("sites") or {})
        except (ValueError, IndexError):
            sites = None
            hin.append(T("TNA034"))
        if sites is not None:
            sites = sites if isinstance(sites, dict) else {}
            outs = plan.get("tunnel_out") or {}
            add = []
            for t in sorted(tun):
                key = t[len("wg-site-"):] if t.startswith("wg-site-") else t
                if key in sites:
                    continue
                if not re.match(r"^[a-z0-9-]+$", key):
                    hin.append(T("TNA035", t=t))
                    continue
                ep = outs.get(t)
                add.append('#  :set ($cfmWg->"sites"->"%s") {"pubkey"="?";%s"nets"={"?"}}' % (
                    key, '"endpoint"="%s:13232";' % ep if ep else ""))
            for sn in sorted(sites):
                if sn not in {(t[len("wg-site-"):] if t.startswith("wg-site-") else t) for t in tun}:
                    hin.append(T("TNA036", s=sn))
            if add and not hat_vorschlag(wtext):
                files["wireguard.rsc"] = (wtext, wtext.rstrip("\n") + "\n\n" + T("TNA037") + "\n" +
                                          "\n".join(add) + "\n")
            elif add:
                hin.append(T("TNA038"))
    # VLANs
    rel = "vlans.rsc"
    alt = rd(rel)
    if alt is not None:
        have = vlan_ids(alt)
        nets = {}
        for p, vid in (plan.get("prefixes") or {}).items():
            if vid is not None:
                nets.setdefault(str(vid), p)
        neu_v = [(v, n) for v, n in sorted((plan.get("vlans") or {}).items(), key=lambda x: int(x[0])) if v not in have]
        if neu_v:
            add = ["", T("TNA039")]
            for v, n in neu_v:
                net = nets.get(v)
                extra = ';"net"="%s"' % net if net and net != "192.168.%s.0/24" % v else ""
                add.append('#  "%s"={"name"="%s";"zone"="?"%s};' % (v, n, extra))
            neu = alt.rstrip("\n") + "\n" + "\n".join(add) + "\n"
            if neu != alt and not hat_vorschlag(alt):
                files[rel] = (alt, neu)
            elif hat_vorschlag(alt):
                hin.append(T("TNA040", v=", ".join(v for v, _ in neu_v)))
    return files, hin


def hat_vorschlag(text):
    """Steht schon ein Vorschlag aus NetBox in der Datei (Kommentar in einer der Sprachen)?"""
    return any(m in text for m in ("# Vorschlag aus NetBox", "# Proposal from NetBox"))


def unified(files):
    out = []
    for rel in sorted(files):
        a, b = files[rel]
        out.extend(difflib.unified_diff(a.splitlines(True), b.splitlines(True), "a/" + rel, "b/" + rel))
    return "".join(x if x.endswith("\n") else x + "\n" for x in out)


def main(argv=None):
    argv = ab.old_options(argv)
    set_lang(next((argv[i + 1] for i, x in enumerate(argv[:-1]) if x == "--lang"), None))
    ab.set_lang(LANG)
    ap = argparse.ArgumentParser(description=T("TNA041"))
    ap.add_argument("--overlay", required=True, help=T("TNA042"))
    ap.add_argument("--plan", help=T("TNA043"))
    ap.add_argument("--netbox")
    ap.add_argument("--site")
    ap.add_argument("--token-file")
    ap.add_argument("--ca")
    ap.add_argument("--insecure", dest="unsicher", action="store_true")
    ap.add_argument("--vlan-group")
    ap.add_argument("--diff-file", dest="diff_datei", metavar=T("TNA044"))
    ap.add_argument("--write", dest="schreiben", action="store_true", help=T("TNA045"))
    ap.add_argument("--lang", help=T("TNA046"))
    a = ap.parse_args(argv)
    try:
        if not os.path.isdir(a.overlay):
            raise RuntimeError(T("TNA047", o=a.overlay))
        nbl, nbh = None, []
        if a.plan:
            with open(a.plan, encoding="utf-8") as f:
                plan = json.load(f)
        else:
            if not a.netbox or not a.site:
                ap.error(T("TNA048"))
            tok = os.environ.get("NETBOX_TOKEN", "")
            if a.token_file:
                with open(a.token_file, encoding="utf-8") as f:
                    tok = f.read().strip()
            if not tok:
                ap.error(T("TNA049"))
            nb = ab.NetBox(a.netbox, tok, a.ca, a.unsicher)
            plan = ab.plan_from_netbox(nb, a.site, a.vlan_group)
            nbl, nbh = netbox_leases(nb, a.site, list(plan.get("devices") or {}))
        files, hin = vorschlag(plan, a.overlay, nbl)
    except urllib.error.HTTPError as e:
        print(T("TNA050", c=e.code, r=e.reason), file=sys.stderr)
        return 2
    except (RuntimeError, OSError, ValueError) as e:
        print(T("TNA051", e=e), file=sys.stderr)
        return 2
    d = unified(files)
    sys.stdout.write(d)
    for h in nbh + hin:
        print(T("TNA052", h=h))
    if a.diff_datei:
        with open(a.diff_datei, "w", encoding="utf-8") as f:
            f.write(d)
    if a.schreiben:
        for rel, (_, neu) in files.items():
            with open(os.path.join(a.overlay, rel), "w", encoding="utf-8") as f:
                f.write(neu)
        print(T("TNA053", n=len(files)))
    elif files:
        print(T("TNA054", n=len(files), d=T("TNA055", f=a.diff_datei) if a.diff_datei else ""))
    else:
        print(T("TNA056"))
    return 1 if files else 0


if __name__ == "__main__":
    sys.exit(main())
