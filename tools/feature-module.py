#!/usr/bin/env python3
"""feature-module – welche Feature-Module (lib/<Rolle>.<Feature>.rsc, DG4.6) braucht eine Site?

tools/upload-seed.sh lädt nur die Module hoch, deren Feature die Site-Daten nutzen, und entfernt die übrigen
auf dem Manager. Dieses Skript liest dazu die Site-Daten (global.rsc, vlans.rsc, wifi.rsc, wireguard.rsc, dns.rsc,
mlag.rsc, hosts/*.rsc, authorized_keys.<user>) und nennt die Module, die die Site nicht braucht (auch router.site und
router.ddns aus wireguard.rsc sites bzw. self.ddns, DR4.3/DR4.4). Dazu zählen
auch die Skript-Rümpfe (lib/<Rolle>.<Name>.rsc, $cfmBody), z.B. der Schalt-Skripte schaltbarer SSIDs.

Aufruf:
  tools/feature-module.py <site-verzeichnis> <lib-verzeichnis>         nicht gebrauchte Module, eins je Zeile
  tools/feature-module.py <site-verzeichnis> <lib-verzeichnis> --all   alle Module mit Bedarf und Grund

Im Zweifel gilt ein Modul als gebraucht: Die Daten sind RouterOS-Skripte (Schleifen, :set), sie werden
nicht ausgeführt, sondern nur nach den Schlüsseln durchsucht. Ein Feature gilt nur dann als ungenutzt, wenn
jede Nennung seines Schlüssels eindeutig leer bzw. aus ist. Module ohne Regel hier gelten immer als
gebraucht. Gegenstück auf dem Manager: $cfmCheck lehnt ein Release ab, wenn ein genutztes Feature sein
Modul nicht hat (cfm/work/lib/mgr-check.rsc), die Rollen laden es per $cfmFeat (Bedingungen dort).
"""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import i18n  # noqa: E402
T = i18n.translator(i18n.tool_lang(i18n.argv_opt("--lang")))

MODUL = re.compile(r"^([a-z-]+)\.([a-z0-9-]+)\.rsc$")


def tokens(text):
    """Zerlegt RouterOS-Skript in Token (Kommentare entfernt): ("s", Text) für Strings, sonst ("p", Zeichen)
    bzw. ("w", Wort)."""
    out = []
    i, n = 0, len(text)
    zeilenanfang = True
    while i < n:
        c = text[i]
        if c == "\n":
            zeilenanfang = True
            i += 1
            continue
        if c in " \t\r":
            i += 1
            continue
        if c == "#" and (zeilenanfang or (out and out[-1] == ("p", ";"))):
            while i < n and text[i] != "\n":
                i += 1
            continue
        zeilenanfang = False
        if c == '"':
            j, s = i + 1, []
            while j < n and text[j] != '"':
                if text[j] == "\\" and j + 1 < n:
                    s.append(text[j + 1])
                    j += 2
                    continue
                s.append(text[j])
                j += 1
            out.append(("s", "".join(s)))
            i = j + 1
            continue
        if c in "{}()[];=":
            out.append(("p", c))
            i += 1
            continue
        j = i
        while j < n and text[j] not in ' \t\r\n"{}()[];=':
            j += 1
        out.append(("w", text[i:j]))
        i = j
    return out


def leer(toks, i):
    """Steht ab toks[i] ein leeres Array ({} bzw. ({}))?"""
    t = [x for x in toks[i:i + 4]]
    return t[:2] == [("p", "{"), ("p", "}")] or t[:4] == [("p", "("), ("p", "{"), ("p", "}"), ("p", ")")]


def wert(toks, i):
    """Einfacher Wert ab toks[i] (String oder Wort, auch in runden Klammern) oder None"""
    if i < len(toks) and toks[i][0] in "sw":
        return toks[i][1]
    if i + 2 < len(toks) and toks[i] == ("p", "(") and toks[i + 1][0] in "sw" and toks[i + 2] == ("p", ")"):
        return toks[i + 1][1]
    return None


def nennungen(toks, schluessel):
    """Positionen hinter jeder Nennung von "schluessel": hinter '=' (Array-Literal) oder None, wenn er
    anders vorkommt (z.B. :set ($cfmG->"snmp") …) - dann ist der Wert nicht ohne Ausführen bekannt."""
    r = []
    for i, t in enumerate(toks):
        if t == ("s", schluessel):
            r.append(i + 2 if i + 1 < len(toks) and toks[i + 1] == ("p", "=") else None)
    return r


def genutzt_wenn_nicht_leer(toks, schluessel):
    """Feature genutzt, sobald eine Nennung kein leeres Array ist (Arrays wie snmp, peers, self)"""
    return any(p is None or not leer(toks, p) for p in nennungen(toks, schluessel))


def nur_leer(toks, name):
    """Datei leer oder nur ":global <name> ({})" bzw. "{}" (wie dns.rsc, mlag.rsc in der Vorlage)"""
    return toks in ([], [("w", ":global"), ("w", name), ("p", "("), ("p", "{"), ("p", "}"), ("p", ")")],
                    [("w", ":global"), ("w", name), ("p", "{"), ("p", "}")])


def lesen(site, name):
    p = os.path.join(site, name)
    if not os.path.isfile(p):
        return None
    with open(p, encoding="utf-8", errors="replace") as fh:
        return fh.read()


def bedarf(site):
    """{Modul: (gebraucht, Grund)} für die Module mit Regel"""
    r = {}
    g = tokens(lesen(site, "global.rsc") or "")
    snmp = genutzt_wenn_nicht_leer(g, "snmp")
    r["base.snmp"] = (snmp, "global.rsc snmp" + ("" if snmp else " " + T("TFM001")))
    tls = genutzt_wenn_nicht_leer(g, "tls")
    r["base.tls"] = (tls, "global.rsc tls" + ("" if tls else " " + T("TFM001")))

    v = tokens(lesen(site, "vlans.rsc") or "")
    iso = False
    for p in nennungen(v, "isolate"):
        if p is None or wert(v, p) not in ("no", ""):
            iso = True
    r["base.iso"] = (iso, "vlans.rsc isolate" + ("" if iso else " " + T("TFM003")))

    keys = sorted(f for f in os.listdir(site) if f.startswith("authorized_keys.") and not f.endswith("~")) \
        if os.path.isdir(site) else []
    r["base.sshkeys"] = (bool(keys), ", ".join(keys) if keys else T("TFM007"))

    w = tokens(lesen(site, "wireguard.rsc") or "")
    wg = genutzt_wenn_nicht_leer(w, "peers")
    r["router.wg"] = (wg, "wireguard.rsc peers" + ("" if wg else " " + T("TFM001")))
    # Standortkopplung (DR4.3) und DynDNS (DR4.4): sites bzw. self.ddns.type in wireguard.rsc
    st = genutzt_wenn_nicht_leer(w, "sites")
    r["router.site"] = (st, "wireguard.rsc sites" + ("" if st else " " + T("TFM001")))
    dd = any(p is None or wert(w, p) != "" for p in nennungen(w, "type"))
    r["router.ddns"] = (dd, "wireguard.rsc self.ddns.type" + ("" if dd else " " + T("TFM002")))

    lim = False
    for k in ("limit", "limitClient"):
        for p in nennungen(v, k):
            if p is None or wert(v, p) != "":
                lim = True
    r["router.limit"] = (lim, "vlans.rsc limit/limitClient" + ("" if lim else " " + T("TFM004")))

    # IPv6 (DR5.1): ein VLAN mit ipv6 (nicht "no")
    v6 = any(p is None or wert(v, p) not in ("no", "") for p in nennungen(v, "ipv6"))
    r["router.ipv6"] = (v6, "vlans.rsc ipv6" + ("" if v6 else " " + T("TFM004")))

    # dns.rsc: ungenutzt nur als ":global cfmDns ({})" (bzw. leer oder fehlt); die Rolle lädt das Modul
    # bei jedem nicht leeren cfmDns
    d = tokens(lesen(site, "dns.rsc") or "")
    dleer = nur_leer(d, "cfmDns")
    r["router.dns"] = (not dleer, "dns.rsc" + (" " + T("TFM001") if dleer else ""))
    selbst = not dleer and genutzt_wenn_nicht_leer(d, "self")
    r["router.dnsreq"] = (selbst, "dns.rsc self" + ("" if selbst else " " + T("TFM002")))
    # eigene DNS-Einträge (DN3.3): records in dns.rsc, Modul der Rolle base (Router und Geräte mit DNS-Server)
    rec = not dleer and genutzt_wenn_nicht_leer(d, "records")
    r["base.dnsrec"] = (rec, "dns.rsc records" + ("" if rec else " " + T("TFM002")))

    # Bonds: mlag.rsc mit einem Paar oder bonds in einem Hostfile
    grund = []
    if not nur_leer(tokens(lesen(site, "mlag.rsc") or ""), "cfmMlag"):
        grund.append("mlag.rsc")
    hd = os.path.join(site, "hosts")
    for f in sorted(os.listdir(hd)) if os.path.isdir(hd) else []:
        if f.endswith(".rsc") and genutzt_wenn_nicht_leer(tokens(lesen(hd, f) or ""), "bonds"):
            grund.append("hosts/" + f + " bonds")
    r["base.bond"] = (bool(grund), ", ".join(grund) if grund else T("TFM008"))

    # umschaltbare Ports (DP1.4): Rumpf der Skripte cfm-port-<name>-* auf dem Gerät mit portSwitch
    ps = [f for f in (sorted(os.listdir(hd)) if os.path.isdir(hd) else [])
          if f.endswith(".rsc") and genutzt_wenn_nicht_leer(tokens(lesen(hd, f) or ""), "portSwitch")]
    r["base.portsw"] = (bool(ps), ", ".join("hosts/" + f + " portSwitch" for f in ps) if ps else T("TFM009"))

    # schaltbare SSIDs (DW4.1): Rümpfe von cfm-ssid-<key>-on/-off und cfm-ssid-check; cfm-reprov immer (CAPsMAN)
    wi = tokens(lesen(site, "wifi.rsc") or "")
    sw = any(p is None or wert(wi, p) != "" for p in nennungen(wi, "switch"))
    for m in ("capsman.ssid", "capsman.ssidcheck"):
        r[m] = (sw, "wifi.rsc switch" + ("" if sw else " " + T("TFM005")))
    r["capsman.reprov"] = (True, T("TFM010"))

    # lokaler Fallback weiterer SSIDs und cfm-iso nach dem Verbinden (DW1.12): Rumpf von cfm-fallback auf den APs
    fbk = any(p is None or wert(wi, p) not in ("no", "") for p in nennungen(wi, "fallback"))
    grund = [x for x, ja in (("wifi.rsc fallback", fbk), ("vlans.rsc isolate", iso)) if ja]
    r["ap.fbwatch"] = (bool(grund), ", ".join(grund) if grund else T("TFM011"))
    return r


def module(lib):
    return sorted(f[:-4] for f in os.listdir(lib) if MODUL.match(f)) if os.path.isdir(lib) else []


def main(argv):
    argv = [a for i, a in enumerate(argv) if a != "--lang" and (i == 0 or argv[i - 1] != "--lang")]
    args = [a for a in argv if not a.startswith("--")]
    if len(args) != 2:
        print(T("TFM015"), file=sys.stderr)
        return 2
    site, lib = args
    b = bedarf(site)
    for m in module(lib):
        gebraucht, grund = b.get(m, (True, T("TFM012")))
        if "--all" in argv or "--alle" in argv:  # --alle: Schreibweise vor 0.9.0
            print(f"{T('TFM013') if gebraucht else T('TFM014'):4} lib/{m}.rsc ({grund})")
        elif not gebraucht:
            print(f"lib/{m}.rsc")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
