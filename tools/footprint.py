#!/usr/bin/env python3
"""footprint – how much cfm ends up on every device? (compactness for hEX, CRS328 & co., plan for 1.0)

Computes for every device of the inventory which files it gets from the manager (rules like $cfmMfWant in
cfm/work/lib/mgr-mf.rsc, feature modules only if the site uses them, like tools/feature-module.py) and how big they
are after the message texts have been inserted (tools/i18n.py, language of the site or --lang). The totals count like
tools/upload-seed.sh: lib/ and roles/ without comments (tools/rsc-strip.py, DG1.9), with --keep-comments including them.

Checked are:
  * every file against the limit of RouterOS: /file get only reads ~60 KB (ROUTEROS-QUIRKS, $cfmRelease refuses
    bigger ones). More than 60 000 bytes is an error, from --warn (default 52 000) on a warning – always measured
    with comments, so that an upload with --keep-comments fits too;
  * the total per device against --budget (bytes, default off): an error above it.

Usage:
  tools/footprint.py [<site directory>] [--lang de|en] [--budget N] [--warn N] [--files] [--keep-comments]
    without a site: the sample data from cfm/work and cfm/meta
    --files: additionally the files with their size per device

Exit 0 without errors, 1 with errors, 2 with a wrong call. Only the standard library.
"""
import importlib.util
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import i18n  # noqa: E402

_spec = importlib.util.spec_from_file_location("rsc_strip", os.path.join(HERE, "rsc-strip.py"))
rsc_strip = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(rsc_strip)

WORK = os.path.join(ROOT, "cfm", "work")
META = os.path.join(ROOT, "cfm", "meta")
GRENZE = 60000
DATEN = ["global.rsc", "vlans.rsc", "profiles.rsc", "wifi.rsc", "wireguard.rsc", "leases.rsc", "mlag.rsc", "dns.rsc"]
MODUL = re.compile(r"^lib/([a-z-]+)\.([a-z0-9-]+)\.rsc$")


def _feature_module():
    spec = importlib.util.spec_from_file_location("feature_module", os.path.join(HERE, "feature-module.py"))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def quelle(site, rel):
    """Path of a file: from the overlay of the site, otherwise from cfm/work (lib/, roles/, web/ always from cfm/work)."""
    if site and not rel.startswith(("lib/", "roles/", "web/")):
        p = os.path.join(site, rel)
        if os.path.isfile(p):
            return p
    p = os.path.join(WORK, rel)
    return p if os.path.isfile(p) else None


def inventar(site):
    """[(name, roles)] from meta/inventory.rsc of the site or cfm/meta"""
    p = os.path.join(site, "meta", "inventory.rsc") if site else None
    if not p or not os.path.isfile(p):
        p = os.path.join(META, "inventory.rsc")
    with open(p, encoding="utf-8") as fh:
        txt = fh.read()
    return [(m.group(1), m.group(2)) for m in re.finditer(r'"([^"]+)"=\{[^{}]*?"role"="([^"]*)"', txt)]


def index(site):
    """all paths a version can contain (like the file index fx of the manager)"""
    fx = set()
    for d in ("lib", "roles", "web"):
        if os.path.isdir(os.path.join(WORK, d)):
            fx.update(f"{d}/{f}" for f in os.listdir(os.path.join(WORK, d)))
    for basis in filter(None, (WORK, site)):
        for f in os.listdir(basis):
            if f.startswith("authorized_keys.") or f in DATEN:
                fx.add(f)
        if os.path.isdir(os.path.join(basis, "hosts")):
            fx.update("hosts/" + f for f in os.listdir(os.path.join(basis, "hosts")))
    return fx


def want(name, role, fx, ungenutzt):
    """Files of a device, replica of $cfmMfWant (mgr-mf.rsc); unused feature modules are missing"""
    rl = "," + role + ","
    w = ["lib/lib.rsc"]
    if re.search(r",(ap|capsman|manager),", rl):
        w.append("lib/lib-wifi.rsc")
    w.append("lib/agent.rsc")
    if ",manager" in rl:
        w += sorted(p for p in fx if p.startswith("lib/mgr-"))
    w += DATEN
    ak = sorted(p for p in fx if p.startswith("authorized_keys."))
    w += ak
    if ",manager" in rl:
        w.append("web/cfm-editor.js")
    if re.search(r",(capsman|manager)", rl):
        w.append("web/cfm-monitor.js")
    if ",router," in rl:
        w.append("web/cfm-dns.js")
    rs = ",base" + rl + ("capsman," if ",manager," in rl else "")
    for p in sorted(fx):
        m = MODUL.match(p)
        if m and ("," + m.group(1) + ",") in rs and (p != "lib/base.sshkeys.rsc" or ak) and p not in ungenutzt:
            w.append(p)
    w.append(f"hosts/{name.lower()}.rsc")
    w.append("roles/base.rsc")
    if ",manager-backup," in rl:
        w.append("roles/manager.rsc")
    w += [f"roles/{r}.rsc" for r in role.split(",") if r]
    w.append(f"hosts/{name.lower()}.post.rsc")
    seen, out = set(), []
    for p in w:
        if p not in seen:
            seen.add(p)
            out.append(p)
    return out


def groesse(pfad, rel, tab, cache):
    """(bytes with comments, bytes as uploaded without comments); only lib/ and roles/ lose them"""
    if rel not in cache:
        with open(pfad, encoding="utf-8") as fh:
            src = fh.read()
        kind = "js" if rel.endswith(".js") else "rsc"
        txt = i18n.expand(src, tab, kind)
        mit = len(txt.encode("utf-8"))
        ohne = mit
        if kind == "rsc" and rel.split("/")[0] in rsc_strip.DIRS:
            ohne = len(rsc_strip.strip(txt).encode("utf-8"))
        cache[rel] = (mit, ohne)
    return cache[rel]


def opt(argv, name, default):
    if name in argv:
        i = argv.index(name)
        if i + 1 < len(argv):
            return argv[i + 1]
    return default


def main(argv):
    T = i18n.translator(i18n.tool_lang(opt(argv, "--lang", None)))
    frei, i = [], 0
    while i < len(argv):
        if argv[i] in ("--lang", "--budget", "--warn"):
            i += 2
            continue
        if not argv[i].startswith("--"):
            frei.append(argv[i])
        i += 1
    if len(frei) > 1 or (frei and not os.path.isdir(frei[0])):
        print(T("TFP001"), file=sys.stderr)
        return 2
    site = frei[0] if frei else None
    try:
        budget = int(opt(argv, "--budget", "0"))
        warn = int(opt(argv, "--warn", "52000"))
    except ValueError:
        print(T("TFP001"), file=sys.stderr)
        return 2
    lang = i18n.tool_lang(opt(argv, "--lang", None), site=site) if site else (opt(argv, "--lang", None) or "de")
    tab = i18n.load_table(lang)
    ungenutzt = set()
    if site:
        fm = _feature_module()
        b = fm.bedarf(site)
        ungenutzt = {f"lib/{m}.rsc" for m, (geb, _g) in b.items() if not geb}
    fx = index(site)
    k = 0 if "--keep-comments" in argv else 1
    cache, fehler, warnungen = {}, [], set()
    print(f"{T('TFP002'):<12} {T('TFP003'):<24} {T('TFP004'):>7} {T('TFP005'):>9}  {T('TFP006')}")
    for name, role in inventar(site):
        dateien = []
        for rel in want(name, role, fx, ungenutzt):
            p = quelle(site, rel)
            if p:
                dateien.append((rel, groesse(p, rel, tab, cache)))
        summe = sum(g[k] for _r, g in dateien)
        gr = max(dateien, key=lambda x: x[1][k]) if dateien else ("-", (0, 0))
        print(f"{name:<12} {role:<24} {len(dateien):>7} {summe / 1024:>7.1f} K  {gr[0]} ({gr[1][k] / 1024:.1f} K)")
        if "--files" in argv:
            for rel, g in dateien:
                print(f"{'':<12} {rel:<40} {g[k]:>8}")
        if budget and summe > budget:
            fehler.append(T("TFP007", host=name, n=summe, max=budget))
        for rel, (g, _o) in dateien:
            if g > GRENZE:
                fehler.append(T("TFP008", f=rel, n=g, max=GRENZE))
            elif g >= warn:
                warnungen.add(T("TFP009", f=rel, n=g, rest=GRENZE - g))
    print(T("TFP013" if k else "TFP012"))
    for w in sorted(warnungen):
        print(T("TFP010") + " " + w)
    for f in sorted(set(fehler)):
        print(T("TFP011") + " " + f)
    return 1 if fehler else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
