#!/usr/bin/env python3
"""wlan-btm.py – transition proposals (802.11v BSS Transition) and client capabilities from a Wi-Fi capture.

For TODO 62/97: does a client get transition proposals, and is it able to handle them at all? Reads a capture of
/interface/wifi/sniffer (pcap-file=…, or recorded as a TZSP stream with tcpdump) and shows per client:

  * capabilities from Association/Reassociation Request and Probe Request: BSS Transition (802.11v, bit 19 of the
    Extended Capabilities), 802.11k (RM Enabled Capabilities), FT (Mobility Domain), AKMs from RSN.
    If the BTM bit is missing, the AP sends no proposals – then only the disconnect threshold works (drop/join/hold,
    DW2.5). Every version separately: per source (Association Request, directed Probe Request, wildcard probe) and SSID –
    phones send different Extended Capabilities depending on the probe. What counts is the (Re)Association Request;
    FT and AKM are only there (Probe Requests carry no Mobility Domain, mostly no RSN).
  * course: Authentication (Open/FT/SAE), (Re)Association with status, Deauth/Disassoc with reason, action frames.
    Without PMF, WNM frames are readable (BTM Request with Disassociation Imminent/candidates, BTM Response with status);
    with PMF (WPA3) they are encrypted – then only direction, time and length ("protected").

  tools/wlan-btm.py capture.pcap --mac 02:00:00:00:00:AA [--mac …] [--all] [--probe]

--mac   client(s), several times; without: all clients that send a (Re)Association Request
--all   show every management frame of the clients (otherwise Probe Requests only summarized)
--probe capabilities from Probe Requests without --mac too (random MACs of the phones then show up individually)

Link types: 105 (802.11), 127 (Radiotap, with signal), 1 (Ethernet with TZSP, UDP 37008). Only the standard library.
"""
import argparse
import importlib.util
import os
import struct
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("pcapziele", os.path.join(HERE, "pcap-targets.py"))
_pz = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_pz)
frames = _pz.frames
sys.path.insert(0, HERE)
import i18n  # noqa: E402
LANG = i18n.tool_lang(i18n.argv_opt("--lang"))
T = i18n.translator(LANG)


def mac_str(b):
    return ":".join("%02X" % x for x in b)


def norm_mac(s):
    h = "".join(c for c in s if c in "0123456789abcdefABCDEF")
    if len(h) != 12:
        sys.exit(T("TWB001", s=s))
    return ":".join(h[i:i + 2] for i in range(0, 12, 2)).upper()


# ---------- Kapselung ----------

# Radiotap: fields in the order of the bits (alignment, size) up to dBm Antenna Signal (bit 5)
RT_FIELDS = [(8, 8), (1, 1), (1, 1), (2, 4), (2, 2), (1, 1)]


def radiotap(b):
    """(802.11 frame, signal or None)"""
    if len(b) < 8:
        return None, None
    ln = struct.unpack("<H", b[2:4])[0]
    present = [struct.unpack("<I", b[4:8])[0]]
    p = 8
    while present[-1] & 0x80000000 and p + 4 <= ln:
        present.append(struct.unpack("<I", b[p:p + 4])[0])
        p += 4
    sig, fcs = None, False
    pr = present[0]
    for bit, (al, sz) in enumerate(RT_FIELDS):
        if not pr & (1 << bit):
            continue
        p = (p + al - 1) // al * al
        if p + sz > ln:
            break
        if bit == 1:
            fcs = bool(b[p] & 0x10)
        if bit == 5:
            sig = struct.unpack("b", b[p:p + 1])[0]
        p += sz
    f = b[ln:]
    if fcs and len(f) >= 4:
        f = f[:-4]
    return f, sig


def tzsp(b):
    """Ethernet/IPv4/UDP 37008/TZSP -> 802.11 frame (encapsulation 18) or None"""
    if len(b) < 14:
        return None
    et, p = struct.unpack(">H", b[12:14])[0], 14
    while et in (0x8100, 0x88A8) and len(b) >= p + 4:
        et, p = struct.unpack(">H", b[p + 2:p + 4])[0], p + 4
    if et != 0x0800 or len(b) < p + 20:
        return None
    ihl = (b[p] & 0x0F) * 4
    if b[p + 9] != 17:
        return None
    u = p + ihl
    if len(b) < u + 8 or struct.unpack(">H", b[u + 2:u + 4])[0] != 37008:
        return None
    t = u + 8
    if len(b) < t + 4 or b[t] != 1 or struct.unpack(">H", b[t + 2:t + 4])[0] != 18:
        return None
    q = t + 4
    while q < len(b):
        tag = b[q]
        if tag == 1:
            return b[q + 1:]
        if tag == 0:
            q += 1
            continue
        if q + 1 >= len(b):
            return None
        q += 2 + b[q + 1]
    return None


def dot11(link, data):
    if link == 105:
        return data, None
    if link == 127:
        return radiotap(data)
    if link == 1:
        return tzsp(data), None
    return None, None


# ---------- 802.11 ----------

SUB = {0: "Association Request", 1: "Association Response", 2: "Reassociation Request",
       3: "Reassociation Response", 4: "Probe Request", 5: "Probe Response", 8: "Beacon",
       10: "Disassociation", 11: "Authentication", 12: "Deauthentication", 13: "Action", 14: "Action No Ack"}
AUTH_ALG = {0: "Open", 1: "Shared Key", 2: "FT", 3: "SAE", 4: "FILS", 5: "FILS-PFS", 6: "FILS-PK"}
AKM = {1: "802.1X", 2: "PSK", 3: "FT-802.1X", 4: "FT-PSK", 5: "802.1X-SHA256", 6: "PSK-SHA256", 8: "SAE",
       9: "FT-SAE", 11: "802.1X-SuiteB", 12: "802.1X-SuiteB-192", 18: "OWE", 24: "SAE-EXT", 25: "FT-SAE-EXT"}
BTM_STATUS = {0: "Accept", 1: "Reject: unspecified", 2: "Reject: insufficient beacons",
              3: "Reject: insufficient capacity", 4: "Reject: BSS termination undesired",
              5: "Reject: BSS termination delay", 6: "Reject: candidate list provided",
              7: "Reject: no suitable candidates", 8: "Reject: leaving ESS"}
CAT = {0: "Spectrum", 3: "Block Ack", 4: "Public", 5: "Radio Measurement", 6: "FT", 8: "SA Query",
       10: "WNM", 21: "VHT", 30: "HE", 31: "Protected HE"}
WNM = {6: "BTM Query", 7: "BTM Request", 8: "BTM Response", 26: "Notification Request"}
RM = {0: "Radio Measurement Request", 1: "Radio Measurement Report", 4: "Neighbor Report Request",
      5: "Neighbor Report Response"}


def ies(b):
    out, p = {}, 0
    while p + 2 <= len(b):
        i, ln = b[p], b[p + 1]
        if p + 2 + ln > len(b):
            break
        out.setdefault(i, b[p + 2:p + 2 + ln])
        p += 2 + ln
    return out


def caps(el):
    """Capabilities from the IEs: dict with btm (True/False/None), rrm, ft, akm"""
    c = {}
    ext = el.get(127)
    c["btm"] = None if ext is None else (len(ext) >= 3 and bool(ext[2] & 0x08))
    c["extlen"] = None if ext is None else len(ext)
    c["rrm"] = 70 in el
    c["ft"] = 54 in el
    rsn = el.get(48)
    akms = []
    if rsn and len(rsn) >= 8:
        p = 2 + 4
        n = struct.unpack("<H", rsn[p:p + 2])[0]
        p += 2 + 4 * n
        if p + 2 <= len(rsn):
            n = struct.unpack("<H", rsn[p:p + 2])[0]
            p += 2
            for k in range(n):
                s = rsn[p + 4 * k:p + 4 * k + 4]
                if len(s) == 4:
                    akms.append(AKM.get(s[3], f"AKM {s[3]}") if s[:3] == b"\x00\x0f\xac" else s.hex())
    c["akm"] = akms
    ssid = el.get(0)
    c["ssid"] = ssid.decode("utf-8", "replace") if ssid else ""
    return c


def caps_str(c, probe=False):
    """Capabilities as text; probe=True: do not derive FT/AKM (only in the Association Request)"""
    b = {True: T("TWB002"), False: T("TWB003"), None: T("TWB005")}[c["btm"]]
    if c["btm"] is False and c.get("extlen") is not None and c["extlen"] < 3:
        b += T("TWB006", n=c["extlen"])
    s = f"BTM (802.11v) {b}, 802.11k {T('TWB002') if c['rrm'] else T('TWB004')}"
    if not probe:
        s += f", FT {T('TWB002') if c['ft'] else T('TWB004')}"
    if c["akm"]:
        s += ", AKM " + "/".join(c["akm"])
    return s


def art(r):
    """Source of a version: Association Request (also Re-), directed Probe Request or wildcard probe"""
    if r["sub"] in (0, 2):
        return "Association Request"
    return "Probe Request gezielt" if r["caps"]["ssid"] else "Probe Request Wildcard"


def fassung_key(r):
    c = r["caps"]
    probe = r["sub"] == 4
    return (art(r), c["ssid"], c["btm"], c.get("extlen") if c["btm"] is False else None, c["rrm"],
            None if probe else c["ft"], tuple(c["akm"]))


ART_ORDER = {"Association Request": 0, "Probe Request gezielt": 1, "Probe Request Wildcard": 2}
ART_TXT = dict(zip(ART_ORDER, ['TWB034', 'TWB035', 'TWB036']))  # display per language


def parse(f):
    """802.11 management frame -> dict or None"""
    if len(f) < 24:
        return None
    fc = struct.unpack("<H", f[:2])[0]
    typ, sub = (fc >> 2) & 3, (fc >> 4) & 15
    if typ != 0:
        return None
    flags = fc >> 8
    r = {"sub": sub, "name": SUB.get(sub, f"Mgmt {sub}"), "prot": bool(flags & 0x40), "retry": bool(flags & 0x08),
         "a1": mac_str(f[4:10]), "a2": mac_str(f[10:16]), "a3": mac_str(f[16:22]), "len": len(f)}
    body = f[24:]
    if sub in (0, 2):
        r["caps"] = caps(ies(body[4 if sub == 0 else 10:]))
    elif sub == 4:
        r["caps"] = caps(ies(body))
    elif sub in (1, 3) and len(body) >= 6:
        r["status"] = struct.unpack("<H", body[2:4])[0]
        r["caps"] = caps(ies(body[6:]))
    elif sub == 11 and len(body) >= 6:
        alg, seq, st = struct.unpack("<HHH", body[:6])
        r["info"] = T("TWB007", a=AUTH_ALG.get(alg, alg), s=seq, st=st)
    elif sub in (10, 12) and len(body) >= 2 and not r["prot"]:
        r["info"] = T("TWB008", g=struct.unpack('<H', body[:2])[0])
    elif sub in (13, 14):
        if r["prot"]:
            r["info"] = T("TWB009", n=len(f))
        elif len(body) >= 2:
            cat, act = body[0], body[1]
            name = CAT.get(cat, T("TWB010", c=cat))
            if cat == 10:
                name = WNM.get(act, f"WNM {act}")
                if act == 7 and len(body) >= 7:
                    mode, timer, valid = body[3], struct.unpack("<H", body[4:6])[0], body[6]
                    flags_s = [T(n) for bit, n in ((1, "TWB011"), (2, "TWB012"), (4, "TWB013"), (8, "TWB014"),
                                                   (16, "TWB015")) if mode & bit]
                    nb = sum(1 for _ in _neighbors(body[7:]))
                    name += T("TWB017", f=", ".join(flags_s) or T("TWB016"), t=timer, v=valid, n=nb)
                elif act == 8 and len(body) >= 4:
                    st = body[3]
                    name += T("TWB018", s=st, t=BTM_STATUS.get(st, ""))
            elif cat == 5:
                name = RM.get(act, f"RM {act}")
            else:
                name += T("TWB019", a=act)
            r["info"] = name
    return r


def _neighbors(b):
    p = 0
    while p + 2 <= len(b):
        if b[p] == 52:
            yield b[p + 2:p + 2 + b[p + 1]]
        p += 2 + b[p + 1]


# ---------- Auswertung ----------

def analyse(path, macs, alle=False, probe=False, out=sys.stdout):
    macs = {norm_mac(m) for m in macs}
    auto = not macs
    clients = {}   # MAC -> {"caps": {...}, "quelle": str, "n": {...}}
    events = []
    n_frames = n_mgmt = 0
    t0 = None
    for ts, link, data in frames(path):
        n_frames += 1
        f, sig = dot11(link, data)
        if not f:
            continue
        r = parse(f)
        if not r:
            continue
        n_mgmt += 1
        if t0 is None:
            t0 = ts
        sub = r["sub"]
        if auto and sub in (0, 2):
            macs.add(r["a2"])
        cl = r["a2"] if r["a2"] in macs else (r["a1"] if r["a1"] in macs else None)
        if cl is None and probe and sub == 4 and r["a1"] == "FF:FF:FF:FF:FF:FF":
            cl = r["a2"]
        if cl is None:
            continue
        von = "Client" if r["a2"] == cl else "AP " + r["a2"]
        c = clients.setdefault(cl, {"caps": None, "quelle": "", "n": {}, "fassungen": {}})
        key = ("Client→AP " if von == "Client" else "AP→Client ") + r["name"]
        c["n"][key] = c["n"].get(key, 0) + 1
        if "caps" in r and von == "Client" and sub in (0, 2, 4):
            k = fassung_key(r)
            fa = c["fassungen"].setdefault(k, {"caps": r["caps"], "art": k[0], "n": 0, "von": ts, "bis": ts})
            fa["n"] += 1
            fa["bis"] = ts
            if sub in (0, 2) or c["quelle"] in ("", "Probe Request"):
                c["caps"], c["quelle"] = r["caps"], r["name"]
        if sub in (4, 5) and not alle:
            continue
        if sub in (8,):
            continue
        txt = r["name"]
        if "info" in r:
            txt = r["info"] if sub in (13, 14) else f"{txt}: {r['info']}"
        if "status" in r:
            txt += T("TWB020", s=r["status"])
        if "caps" in r and von == "Client" and sub in (0, 2, 4):
            txt += f" [{caps_str(r['caps'], probe=sub == 4)}" + \
                (f", SSID {r['caps']['ssid']}" if r["caps"]["ssid"] else "") + "]"
        if r["retry"]:
            txt += T("TWB021")
        events.append((ts, cl, von, txt, sig))

    print(T("TWB022", p=path, f=n_frames, m=n_mgmt), file=out)
    for ts, cl, von, txt, sig in events:
        zeit = time.strftime("%H:%M:%S", time.localtime(ts)) + f".{int(ts * 1000) % 1000:03d}"
        s = f" {sig} dBm" if sig is not None else ""
        print(f"  {zeit} {cl} {von:>20}{s}: {txt}", file=out)
    print(T("TWB023"), file=out)
    if not clients:
        print(T("TWB024"), file=out)
    for cl in sorted(clients):
        c = clients[cl]
        print(f"  {cl}:", file=out)
        for line in summary(c):
            print("    " + line, file=out)
        for k in sorted(c["n"]):
            print(f"    {c['n'][k]:5d} × {k}", file=out)
    return clients


def hm(ts):
    return time.strftime("%H:%M:%S", time.localtime(ts))


def summary(c):
    """Lines of the summary of a client: every version separately, then the verdict"""
    fs = sorted(c["fassungen"].values(), key=lambda f: (ART_ORDER[f["art"]], f["caps"]["ssid"], f["von"]))
    if not fs:
        return [T("TWB025")]
    out = []
    for f in fs:
        wo = f"SSID {f['caps']['ssid']}" if f["caps"]["ssid"] else T("TWB026")
        zeit = hm(f["von"]) if f["n"] == 1 else f"{hm(f['von'])}–{hm(f['bis'])}"
        out.append(f"{T(ART_TXT[f['art']])}, {wo}: {caps_str(f['caps'], probe=f['art'] != 'Association Request')} "
                   f"({f['n']}×, {zeit})")
    assoc = [f for f in fs if f["art"] == "Association Request"]
    if assoc:
        for ssid in sorted({f["caps"]["ssid"] for f in assoc}):
            btm = {f["caps"]["btm"] for f in assoc if f["caps"]["ssid"] == ssid}
            wo = f"SSID {ssid}" if ssid else T("TWB026")
            if btm == {True}:
                out.append(T("TWB027", w=wo))
            elif True in btm:
                out.append(T("TWB028", w=wo))
            else:
                out.append(T("TWB029", w=wo))
    else:
        btm = {f["caps"]["btm"] for f in fs}
        if btm == {True}:
            t = T("TWB030")
        elif True in btm:
            t = T("TWB031")
        else:
            t = T("TWB032")
        out.append(T("TWB033", t=t))
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0] if LANG == "de" else T("TWB038"))
    ap.add_argument("pcap")
    ap.add_argument("--mac", action="append", default=[])
    ap.add_argument("--all", dest="alle", action="store_true")
    ap.add_argument("--probe", action="store_true")
    ap.add_argument("--lang", help=T("TWB037"))
    a = ap.parse_args()
    analyse(a.pcap, a.mac, a.alle, a.probe)


if __name__ == "__main__":
    main()
