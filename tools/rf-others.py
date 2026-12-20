#!/usr/bin/env python3
"""Andere Funknetze im 2,4-GHz-Band für wifi.rsc "others" zusammenstellen (TODO 51, DW3.5, DW3.5.1).

$cfmWifiScan rechnet Zigbee, Thread, Milight und Bluetooth in den Kanalvorschlag ein; für Zigbee/Thread mit Kanal
"auto" schlägt er einen 802.15.4-Kanal vor und nimmt dabei die Energie je Kanal, die der Koordinator gemessen hat.
Die Werte trägst du von Hand in wifi.rsc ein – dieses Werkzeug hilft, sie zu finden, und gibt den fertigen Eintrag
aus. Wo die Werte stehen: Admin-Guide 8.7 (Andere Funknetze).

  tools/rf-others.py                                   # fragt je Funknetz nach (Typ, Quelle, neben welchem AP)
  tools/rf-others.py --overlay site-x                  # dazu die APs des Standorts zur Auswahl
  tools/rf-others.py --z2m configuration.yaml --near ap1           # Zigbee2MQTT: Kanal (auch bridge/info als JSON)
  tools/rf-others.py --zha zha-diagnostics.json --near ap2         # ZHA: Kanal und Energie-Scan (Prozent)
  tools/rf-others.py --ot ot-ctl.txt --near ap1 --key otbr         # OpenThread: ot-ctl channel / scan energy (dBm)

Ausgabe: die Zeile "others"={...} für wifi.rsc (ersetzt "others"={}) und je Netz das Energie-Feld für den Wizard.
Mehrere Quellen auf einmal ergeben mehrere Einträge.
"""
import argparse
import json
import math
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import i18n  # noqa: E402

LANG = i18n.tool_lang(cli=i18n.argv_opt("--lang"), site=i18n.argv_opt("--overlay"))
T = i18n.translator(LANG)

TYPES = ["zigbee", "thread", "milight-rgbw", "milight-cct", "milight-rgbcct", "ble", "bt"]
KEY_RE = re.compile(r"^[a-z][a-z0-9]*$")


# ---------------------------------------------------------------- Quellen

def _round(v):
    return math.floor(float(v) + 0.5)


def from_z2m(text):
    """Zigbee2MQTT: configuration.yaml (advanced: channel: N) oder bridge/info als JSON -> {"ch": N} oder {}."""
    try:
        j = json.loads(text)
    except ValueError:
        j = None
    if isinstance(j, dict):
        for path in (("network", "channel"), ("config", "advanced", "channel")):
            v = j
            for k in path:
                v = v.get(k) if isinstance(v, dict) else None
            if isinstance(v, int):
                return {"ch": v}
        return {}
    # YAML ohne Bibliothek: "channel:" unter "advanced:"
    adv = False
    for line in text.splitlines():
        if re.match(r"^advanced\s*:", line):
            adv = True
            continue
        if adv and re.match(r"^\S", line):
            adv = False
        m = re.match(r"^\s+channel\s*:\s*(\d+)", line)
        if adv and m:
            return {"ch": int(m.group(1))}
    return {}


def _walk(o):
    if isinstance(o, dict):
        yield o
        for v in o.values():
            yield from _walk(v)
    elif isinstance(o, list):
        for v in o:
            yield from _walk(v)


def from_zha(text):
    """ZHA-Diagnose (Home Assistant, JSON): Kanal aus network_info, Energie aus energy_scan (Prozent je Kanal)."""
    j = json.loads(text)
    out = {}
    for d in _walk(j):
        ni = d.get("network_info")
        if isinstance(ni, dict) and isinstance(ni.get("channel"), int) and "ch" not in out:
            out["ch"] = ni["channel"]
        es = d.get("energy_scan")
        if isinstance(es, dict) and "energy" not in out:
            en = {}
            for k, v in es.items():
                if str(k).isdigit() and isinstance(v, (int, float)):
                    en[int(k)] = _round(v)
            if en:
                out["energy"] = dict(sorted(en.items()))
    return out


def from_ot(text):
    """OpenThread: Ausgabe von "ot-ctl channel" (eine Zahl) und "ot-ctl scan energy" (| Ch | RSSI |) -> dBm."""
    out = {}
    en = {}
    for line in text.splitlines():
        m = re.match(r"^\s*\|\s*(\d+)\s*\|\s*(-?\d+)\s*\|\s*$", line)
        if m:
            en[int(m.group(1))] = int(m.group(2))
            continue
        m = re.match(r"^\s*(\d{2})\s*$", line)
        if m and 11 <= int(m.group(1)) <= 26 and "ch" not in out:
            out["ch"] = int(m.group(1))
    if en:
        out["energy"] = dict(sorted(en.items()))
    return out


# ---------------------------------------------------------------- Ausgabe

def check(e):
    """Fehler eines Eintrags als Liste von Texten (wie $cfmCheck und der Wizard)."""
    err = []
    if not KEY_RE.match(e["key"]):
        err.append(T("TRF010", k=e["key"]))
    z = e["type"] in ("zigbee", "thread")
    ch = e.get("ch", "")
    if e["type"] not in TYPES:
        err.append(T("TRF011", k=e["key"], t=e["type"]))
    elif (not (ch in ("", "auto") or (isinstance(ch, int) and 11 <= ch <= 26))) if z else ch not in ("", None):
        err.append(T("TRF012", k=e["key"], c=ch))
    en = e.get("energy") or {}
    if en and (not z or any(not (11 <= c <= 26 and -100 <= v <= 100) for c, v in en.items())):
        err.append(T("TRF013", k=e["key"]))
    return err


def literal(e):
    """Ein Eintrag als RouterOS-Literal "key"={...} (Reihenfolge wie der Wizard)."""
    f = '"type"="%s"' % e["type"]
    ch = e.get("ch", "")
    if ch not in ("", None):
        f += ';"ch"=' + ('"auto"' if ch == "auto" else str(ch))
    if e.get("near"):
        f += ';"near"="%s"' % ",".join(x.strip() for x in e["near"].split(",") if x.strip())
    if e.get("energy"):
        f += ';"energy"={' + ";".join('"%d"=%d' % (c, v) for c, v in sorted(e["energy"].items())) + "}"
    return '"%s"={%s}' % (e["key"], f)


def wizard_field(e):
    return " ".join("%d=%d" % (c, v) for c, v in sorted((e.get("energy") or {}).items()))


def overlay_aps(site):
    """Namen der Geräte mit Rolle ap aus dem Inventar eines Overlays (meta/inventory.rsc)."""
    aps = []
    try:
        with open(os.path.join(site, "meta", "inventory.rsc"), encoding="utf-8") as f:
            for m in re.finditer(r'"([^"]+)"=\{[^}]*"role"="([^"]*)"', f.read()):
                if "ap" in m.group(2).split(","):
                    aps.append(m.group(1))
    except OSError:
        pass
    return aps


# ---------------------------------------------------------------- interaktiv

def ask(prompt, default="", choices=None, inp=input):
    while True:
        s = inp("%s%s: " % (prompt, " [%s]" % default if default else "")).strip() or default
        if not choices or s in choices:
            return s
        print(T("TRF020", c=", ".join(choices)))


def read_file(path):
    with open(os.path.expanduser(path), encoding="utf-8", errors="replace") as f:
        return f.read()


def interactive(aps, inp=input):
    out = []
    while True:
        print()
        t = ask(T("TRF021"), "zigbee", TYPES, inp)
        key = ask(T("TRF022"), {"zigbee": "zigbee", "thread": "thread"}.get(t, t.replace("-", "")), None, inp)
        e = {"key": key, "type": t, "ch": "", "near": ""}
        if t in ("zigbee", "thread"):
            src = ask(T("TRF023"), "4", ["1", "2", "3", "4"], inp)
            try:
                if src in ("1", "2", "3"):
                    p = ask(T("TRF024"), "", None, inp)
                    e.update({"1": from_z2m, "2": from_zha, "3": from_ot}[src](read_file(p)))
            except (OSError, ValueError) as x:
                print(T("TRF025", e=x))
            ch = ask(T("TRF026"), str(e.get("ch") or "auto"), None, inp)
            e["ch"] = int(ch) if ch.isdigit() else ch
            if not e.get("energy"):
                raw = ask(T("TRF027"), "", None, inp)
                en = {int(c): _round(v) for c, v in re.findall(r"(\d+)\s*[=:]\s*(-?\d+(?:\.\d+)?)", raw)}
                if en:
                    e["energy"] = en
        if aps:
            print(T("TRF028", a=", ".join(aps)))
        e["near"] = ask(T("TRF029"), "", None, inp)
        for x in check(e):
            print("  " + x)
        out.append(e)
        if ask(T("TRF030"), "n", ["j", "n", "y"], inp) == "n":
            return out


def main(argv=None, inp=input):
    ap = argparse.ArgumentParser(description=__doc__ if LANG == "de" else T("TRF001"),
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--z2m", metavar="FILE", help=T("TRF002"))
    ap.add_argument("--zha", metavar="FILE", help=T("TRF003"))
    ap.add_argument("--ot", metavar="FILE", help=T("TRF004"))
    ap.add_argument("--key", help=T("TRF005"))
    ap.add_argument("--near", default="", help=T("TRF006"))
    ap.add_argument("--overlay", help=T("TRF007"))
    ap.add_argument("--lang", help=T("TRF008"))
    a = ap.parse_args(argv)
    aps = overlay_aps(a.overlay) if a.overlay else []
    out = []
    for opt, fn, t, k in ((a.z2m, from_z2m, "zigbee", "z2m"), (a.zha, from_zha, "zigbee", "zha"),
                          (a.ot, from_ot, "thread", "otbr")):
        if opt:
            try:
                d = fn(read_file(opt))
            except (OSError, ValueError) as x:
                print(T("TRF025", e=x), file=sys.stderr)
                return 1
            if "ch" not in d and "energy" not in d:
                print(T("TRF014", f=opt), file=sys.stderr)
            e = {"key": a.key or k, "type": t, "ch": d.get("ch", "auto"), "near": a.near}
            if d.get("energy"):
                e["energy"] = d["energy"]
            out.append(e)
    if not out:
        print(T("TRF031"))
        out = interactive(aps, inp)
    rc = 0
    for e in out:
        for x in check(e):
            print(x, file=sys.stderr)
            rc = 1
        for n in (x.strip() for x in e.get("near", "").split(",") if x.strip()):
            if aps and n not in aps:
                print(T("TRF015", k=e["key"], n=n), file=sys.stderr)
    print()
    print(T("TRF032"))
    print('  "others"={' + ";".join(literal(e) for e in out) + "}")
    for e in out:
        if e.get("energy"):
            print(T("TRF033", k=e["key"], f=wizard_field(e)))
    return rc


if __name__ == "__main__":
    sys.exit(main())
