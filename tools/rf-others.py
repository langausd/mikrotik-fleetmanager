#!/usr/bin/env python3
"""Compile other radio networks in the 2.4 GHz band for wifi.rsc "others" (TODO 51, DW3.5, DW3.5.1).

$cfmWifiScan takes Zigbee, Thread, Milight and Bluetooth into account for the channel proposal; for Zigbee/Thread with
channel "auto" it proposes an 802.15.4 channel, based on the energy per channel measured by the coordinator.
You enter the values in wifi.rsc by hand – this tool helps to find them and prints the finished entry.
Where the values are found: admin guide 9.5 (other radio networks).

  tools/rf-others.py                                   # asks per radio network (type, source, next to which AP)
  tools/rf-others.py --overlay site-x                  # plus the APs of the site to choose from
  tools/rf-others.py --z2m configuration.yaml --near ap1           # Zigbee2MQTT: channel (also bridge/info as JSON)
  tools/rf-others.py --zha zha-diagnostics.json --near ap2         # ZHA: channel and energy scan (percent)
  tools/rf-others.py --ot ot-ctl.txt --near ap1 --key otbr         # OpenThread: ot-ctl channel / scan energy (dBm)

Output: the line "others"={...} for wifi.rsc (replaces "others"={}) and per network the energy field for the wizard.
Several sources at once give several entries.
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
    """Zigbee2MQTT: configuration.yaml (advanced: channel: N) or bridge/info as JSON -> {"ch": N} or {}."""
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
    # YAML without a library: "channel:" below "advanced:"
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
    """ZHA diagnostics (Home Assistant, JSON): channel from network_info, energy from energy_scan (percent per channel)."""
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
    """OpenThread: output of "ot-ctl channel" (a number) and "ot-ctl scan energy" (| Ch | RSSI |) -> dBm."""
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
    """Errors of an entry as a list of texts (like $cfmCheck and the wizard)."""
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
    """An entry as a RouterOS literal "key"={...} (order like the wizard)."""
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
    """Names of the devices with role ap from the inventory of an overlay (meta/inventory.rsc)."""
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
