#!/usr/bin/env python3
"""sitewizard – create site files and onboarding plan from a wizard.json (TODO 113, DT2.10, DO2.3).

Reference for the generator of the HTML page tools/wizard/site-wizard.html (wizard.js): both create byte-identical
files from the same wizard.json (with the same date); tools/wizard/wizard-parity-test.py checks that. Whoever changes
something here changes wizard.js in the same way (and vice versa).

Used by tools/new-site.py --from wizard.json. As a library:
  w = sitewizard.normalize(json.load(fh))      answers in canonical form (order of keys, types)
  errs = sitewizard.validate(w)                 list of (ID, {placeholder}) - texts WIZnnn in cfm/i18n/<lang>.tsv
  files = sitewizard.generate(w, tpl)           {relative path: content} for the site directory
  tpl = sitewizard.templates(root)              templates from the repo (sample data, STAND, bootstrap per language)
"""
import json
import math
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import i18n  # noqa: E402

FORMAT = 1
ONB_VLAN = 88
ROLES = ["router", "switch", "ap", "capsman", "manager", "manager-backup"]
STATES = ["new", "reset", "keep", "foreign"]
ZONES = ["lan", "iot", "guest", "mgmt"]
COPY = ["wireguard.rsc", "leases.rsc", "mlag.rsc", "dns.rsc"]
# Order within a level of the tree (admin guide 6.4)
ROLE_PRIO = {"router": 0, "switch": 1, "manager-backup": 2, "capsman": 3, "ap": 4}
FEATURES = ["WIZ160", "WIZ161", "WIZ162", "WIZ163", "WIZ164", "WIZ165", "WIZ166", "WIZ167", "WIZ168", "WIZ169",
            "WIZ170", "WIZ171"]

NAME_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_-]*$")
SITE_RE = re.compile(r"^site(-[A-Za-z0-9_-]+)?$")
PORT_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9/_.-]*$")
CIDR_RE = re.compile(r"^\d{1,3}(\.\d{1,3}){3}(/\d{1,2})?$")
IP_RE = re.compile(r"^\d{1,3}(\.\d{1,3}){3}$")
PREFIX_RE = re.compile(r"^\d{1,3}\.\d{1,3}\.\d{1,3}$")
PROFILE_RE = re.compile(r"^(trunk|trunk-ap|wan|off|(access|vport|hybrid):(\d+))$")
SSID_BAD = re.compile(r'["\\$]')
# other radio networks in the 2.4 GHz band (wifi.rsc others, DW3.5, TODO 51)
OTH_TYPES = ["zigbee", "thread", "milight-rgbw", "milight-cct", "milight-rgbcct", "ble", "bt"]


# ---------------------------------------------------------------- Canonical form

def _s(v):
    return "" if v is None else str(v).strip()


def _i(v, d=0):
    try:
        return int(str(v).strip())
    except (TypeError, ValueError):
        return d


def _b(v):
    return v is True or str(v).lower() in ("yes", "true", "1")


def normalize(w):
    """Bring the answers into the canonical form: fixed keys and order, numbers as int, texts trimmed.
    Has to return the same structure as normalize() in wizard.js (parity of the wizard.json)."""
    w = w or {}
    net = w.get("net") or {}
    adm = w.get("admin") or {}
    wifi = w.get("wifi") or {}
    ex = w.get("extras") or {}
    snmp = ex.get("snmp") or {}
    out = {
        "wizard": FORMAT,
        "date": _s(w.get("date")),
        "lang": _s(w.get("lang")) or "de",
        "site": _s(w.get("site")),
        "net": {
            "mgmtVlan": _i(net.get("mgmtVlan"), 10),
            "prefix": _s(net.get("prefix")),
            "gw": _i(net.get("gw"), 1),
            "domain": _s(net.get("domain")) or "internal",
            "tz": _s(net.get("tz")) or "Europe/Berlin",
        },
        "admin": {
            "user": _s(adm.get("user")),
            "mgmtExtra": [_s(x) for x in (adm.get("mgmtExtra") or []) if _s(x)],
            "wg": _b(adm.get("wg")),
        },
        "vlans": [],
        "devices": [],
        "wifi": {"country": _s(wifi.get("country")) or "Germany", "ssids": [], "others": []},
        "extras": {
            "syslog": _s(ex.get("syslog")),
            "notify": _s(ex.get("notify")),
            "snmp": {"from": _s(snmp.get("from")), "user": _s(snmp.get("user")), "location": _s(snmp.get("location"))},
        },
    }
    for v in w.get("vlans") or []:
        out["vlans"].append({
            "vid": _i(v.get("vid")),
            "name": _s(v.get("name")),
            "zone": _s(v.get("zone")) or "lan",
            "net": _s(v.get("net")),
            "gw": _i(v.get("gw"), 1),
            "dhcp": _s(v.get("dhcp")),
            "isolate": _b(v.get("isolate")),
        })
    for d in w.get("devices") or []:
        wan = d.get("wan") or {}
        out["devices"].append({
            "name": _s(d.get("name")),
            "role": ",".join(r for r in (_s(x) for x in _s(d.get("role")).split(",")) if r),
            "ring": _i(d.get("ring"), 1),
            "ip": _s(d.get("ip")),
            "model": _s(d.get("model")),
            "serial": _s(d.get("serial")),
            "state": _s(d.get("state")) or "new",
            "uplink": _s(d.get("uplink")),
            "peer": _s(d.get("peer")),
            "peerPort": _s(d.get("peerPort")),
            "uplinkProfile": _s(d.get("uplinkProfile")),
            "portDefault": _s(d.get("portDefault")),
            "ports": [{"port": _s(p.get("port")), "profile": _s(p.get("profile"))}
                      for p in (d.get("ports") or []) if _s(p.get("port"))],
            "wan": {
                "if": _s(wan.get("if")),
                "dhcp": _b(wan.get("dhcp")),
                "addr": _s(wan.get("addr")),
                "gw": _s(wan.get("gw")),
                "dns": _s(wan.get("dns")),
            },
        })
    for x in wifi.get("ssids") or []:
        out["wifi"]["ssids"].append({
            "key": _s(x.get("key")),
            "ssid": _s(x.get("ssid")),
            "vlan": _i(x.get("vlan")),
            "bands": _s(x.get("bands")) or "2,5",
            "isolation": _b(x.get("isolation")),
            "legacy": _b(x.get("legacy")),
        })
    for x in wifi.get("others") or []:
        x = x if isinstance(x, dict) else {}
        out["wifi"]["others"].append({
            "key": _s(x.get("key")),
            "type": _s(x.get("type")) or "zigbee",
            "ch": _s(x.get("ch")),
            "near": _s(x.get("near")),
            "energy": _s(x.get("energy")),
        })
    return out


def dumps(w):
    """wizard.json like JSON.stringify(w, null, 2) + line break."""
    return json.dumps(w, indent=2, ensure_ascii=False) + "\n"


# ---------------------------------------------------------------- Helpers

def roles(d):
    return [r for r in d["role"].split(",") if r]


def has(d, r):
    return r in roles(d)


def cfm_devices(w):
    return [d for d in w["devices"] if d["state"] != "foreign"]


def primary(w):
    for d in cfm_devices(w):
        if has(d, "manager"):
            return d
    return None


def routers(w):
    return [d for d in cfm_devices(w) if has(d, "router")]


def router_id(w, d):
    """VRRP from two routers on: routerId 1..n in the order of the list; a single router without."""
    rs = routers(w)
    if len(rs) < 2 or d not in rs:
        return 0
    return rs.index(d) + 1


def gw_ip(w):
    return w["net"]["prefix"] + "." + str(w["net"]["gw"])


def ip_hint(w, d):
    """Expected management IP of a router (DR1: single router = gateway, VRRP = .250+routerId), otherwise empty."""
    if not has(d, "router"):
        return ""
    rid = router_id(w, d)
    return w["net"]["prefix"] + "." + str(250 + rid if rid else w["net"]["gw"])


def link_profile(child):
    """Profile of both ends of a cable: as given (existing devices, admin guide 7.3), otherwise trunk-ap to a pure AP,
    otherwise trunk."""
    if child["uplinkProfile"]:
        return child["uplinkProfile"]
    rs = roles(child)
    return "trunk-ap" if "ap" in rs and not any(r in rs for r in ("router", "switch", "manager", "capsman",
                                                                   "manager-backup")) else "trunk"


def by_name(w):
    return {d["name"]: d for d in w["devices"]}


def vlan_ids(w):
    return [w["net"]["mgmtVlan"], ONB_VLAN] + [v["vid"] for v in w["vlans"]]


def children(w, d):
    return [c for c in w["devices"] if c["peer"] == d["name"] and c["state"] != "foreign"]


def depth(w, d, seen=None):
    seen = seen or set()
    if d["name"] in seen:
        return -1
    seen.add(d["name"])
    p = by_name(w).get(d["peer"])
    if not p:
        return 0
    k = depth(w, p, seen)
    return -1 if k < 0 else k + 1


def upstream(w, d):
    """Chain of the other ends from d to the existing network (without d), nearest first."""
    out, seen = [], {d["name"]}
    m = by_name(w)
    p = m.get(d["peer"])
    while p and p["name"] not in seen:
        out.append(p)
        seen.add(p["name"])
        p = m.get(p["peer"])
    return out


# ---------------------------------------------------------------- Check

def energy_of(t):
    """Energy per 802.15.4 channel (TODO 51): "11=-82 12=-75" (dBm) or percent (ZHA) -> [(channel, rounded), ...];
    None if there is something else in it (like energyOf in wizard-core.js)."""
    r = []

    def take(m):
        r.append((int(m.group(1)), math.floor(float(m.group(2)) + 0.5)))
        return ""
    rest = re.sub(r"(\d+)\s*[=:]\s*(-?\d+(?:\.\d+)?)", take, t)
    return None if re.search(r"[^\s,;]", rest) else r


def _near(t):
    return [x.strip() for x in t.split(",") if x.strip()]


def validate(w):
    """Errors as a list of (ID, placeholders). Empty = the answers are fit for generate()."""
    e = []
    n = w["net"]
    if not SITE_RE.match(w["site"]):
        e.append(("WIZ001", {"s": w["site"]}))
    if w["lang"] not in i18n.langs():
        e.append(("WIZ002", {"l": w["lang"], "ls": ", ".join(i18n.langs())}))
    if not (1 <= n["mgmtVlan"] <= 4094) or n["mgmtVlan"] == ONB_VLAN:
        e.append(("WIZ003", {"v": n["mgmtVlan"]}))
    if not PREFIX_RE.match(n["prefix"]) or any(int(x) > 255 for x in n["prefix"].split(".")):
        e.append(("WIZ004", {"p": n["prefix"]}))
    elif n["prefix"] == "192.168." + str(ONB_VLAN):
        e.append(("WIZ005", {"p": n["prefix"]}))
    if not (1 <= n["gw"] <= 254):
        e.append(("WIZ006", {"g": n["gw"]}))
    if not w["admin"]["user"]:
        e.append(("WIZ016", {}))
    elif not NAME_RE.match(w["admin"]["user"]) or w["admin"]["user"] in ("admin", "cfm"):
        e.append(("WIZ007", {"u": w["admin"]["user"]}))
    if w["admin"]["wg"] and not routers(w):
        e.append(("WIZ018", {}))
    for x in w["admin"]["mgmtExtra"]:
        if not CIDR_RE.match(x):
            e.append(("WIZ008", {"n": x}))
    seen = set()
    for v in w["vlans"]:
        vid = v["vid"]
        if not (2 <= vid <= 4094) or vid in (n["mgmtVlan"], ONB_VLAN) or vid in seen:
            e.append(("WIZ010", {"v": vid}))
        seen.add(vid)
        if not NAME_RE.match(v["name"]):
            e.append(("WIZ011", {"v": vid, "n": v["name"]}))
        if v["zone"] not in ZONES:
            e.append(("WIZ012", {"v": vid, "z": v["zone"], "zs": ", ".join(ZONES)}))
        if v["dhcp"] and not _range_ok(v["dhcp"]):
            e.append(("WIZ013", {"v": vid, "d": v["dhcp"]}))
        if vid > 255 and not v["net"]:
            e.append(("WIZ014", {"v": vid}))
        if v["net"] and not CIDR_RE.match(v["net"]):
            e.append(("WIZ015", {"v": vid, "n": v["net"]}))
        if not (1 <= v["gw"] <= 254):
            e.append(("WIZ006", {"g": v["gw"]}))
    names, ips, cables = set(), set(), {}
    m = by_name(w)
    vids = vlan_ids(w)
    for d in w["devices"]:
        nm = d["name"]
        if not NAME_RE.match(nm) or nm.lower() in names:
            e.append(("WIZ020", {"n": nm}))
        names.add(nm.lower())
        if d["state"] not in STATES:
            e.append(("WIZ021", {"n": nm, "s": d["state"]}))
        if d["state"] == "foreign":
            continue
        rs = roles(d)
        if not rs or any(r not in ROLES for r in rs):
            e.append(("WIZ022", {"n": nm, "r": d["role"], "rs": ", ".join(ROLES)}))
        if not (0 <= d["ring"] <= 2):
            e.append(("WIZ023", {"n": nm, "r": d["ring"]}))
        if not IP_RE.match(d["ip"]) or not d["ip"].startswith(n["prefix"] + "."):
            e.append(("WIZ024", {"n": nm, "i": d["ip"], "p": n["prefix"]}))
        elif d["ip"] in ips:
            e.append(("WIZ025", {"n": nm, "i": d["ip"]}))
        ips.add(d["ip"])
        hint = ip_hint(w, d)
        if hint and d["ip"] != hint:
            e.append(("WIZ026", {"n": nm, "i": d["ip"], "h": hint}))
        if not PORT_RE.match(d["uplink"]):
            e.append(("WIZ027", {"n": nm}))
        if d["peer"]:
            p = m.get(d["peer"])
            if not p or p is d:
                e.append(("WIZ028", {"n": nm, "p": d["peer"]}))
            elif not PORT_RE.match(d["peerPort"]):
                e.append(("WIZ029", {"n": nm, "p": d["peer"]}))
            else:
                k = (p["name"], d["peerPort"])
                if k in cables:
                    e.append(("WIZ030", {"p": p["name"], "pp": d["peerPort"], "a": cables[k], "b": nm}))
                cables[k] = nm
            if depth(w, d) < 0:
                e.append(("WIZ031", {"n": nm}))
        own = [d["uplink"]] + [c["peerPort"] for c in children(w, d)]
        wi = d["wan"]["if"]
        if has(d, "router"):
            if not PORT_RE.match(wi):
                e.append(("WIZ032", {"n": nm}))
            elif not d["wan"]["dhcp"] and not IP_RE.match(d["wan"]["gw"]):
                e.append(("WIZ033", {"n": nm}))
            if not wi.startswith("vlan"):
                own.append(wi)
        for x in own:
            if own.count(x) > 1:
                e.append(("WIZ034", {"n": nm, "p": x}))
                break
        for pp in d["ports"]:
            if pp["port"] in own or not PORT_RE.match(pp["port"]):
                e.append(("WIZ034", {"n": nm, "p": pp["port"]}))
            own.append(pp["port"])
            if not _profile_ok(pp["profile"], vids):
                e.append(("WIZ035", {"n": nm, "p": pp["port"], "f": pp["profile"]}))
        if d["uplinkProfile"] and not _profile_ok(d["uplinkProfile"], vids):
            e.append(("WIZ035", {"n": nm, "p": d["uplink"], "f": d["uplinkProfile"]}))
        if d["portDefault"] and not _profile_ok(d["portDefault"], vids):
            e.append(("WIZ035", {"n": nm, "p": "portDefault", "f": d["portDefault"]}))
    mgr = [d for d in cfm_devices(w) if has(d, "manager")]
    if len(mgr) != 1:
        e.append(("WIZ036", {"c": len(mgr)}))
    if len([d for d in cfm_devices(w) if has(d, "capsman")]) > 1:
        e.append(("WIZ037", {}))
    if len(routers(w)) > 4:
        e.append(("WIZ038", {}))
    ks = set()
    if not w["wifi"]["country"]:
        e.append(("WIZ040", {}))
    if not w["wifi"]["ssids"]:
        e.append(("WIZ041", {}))
    for x in w["wifi"]["ssids"]:
        if not re.match(r"^[a-z][a-z0-9]*$", x["key"]) or x["key"] in ks:
            e.append(("WIZ042", {"k": x["key"]}))
        ks.add(x["key"])
        if not x["ssid"]:
            e.append(("WIZ017", {"k": x["key"]}))
        elif len(x["ssid"].encode("utf-8")) > 32 or SSID_BAD.search(x["ssid"]):
            e.append(("WIZ043", {"k": x["key"], "s": x["ssid"]}))
        if x["vlan"] not in vids or x["vlan"] == ONB_VLAN:
            e.append(("WIZ044", {"k": x["key"], "v": x["vlan"]}))
        if x["bands"] not in ("2", "5", "2,5"):
            e.append(("WIZ045", {"k": x["key"], "b": x["bands"]}))
    ok2 = set()
    dn = {d["name"] for d in w["devices"]}
    for x in w["wifi"]["others"]:
        if not re.match(r"^[a-z][a-z0-9]*$", x["key"]) or x["key"] in ok2:
            e.append(("WIZ376", {"k": x["key"]}))
        ok2.add(x["key"])
        z = x["type"] in ("zigbee", "thread")
        if x["type"] not in OTH_TYPES:
            e.append(("WIZ377", {"k": x["key"], "t": x["type"]}))
        elif (not (x["ch"] in ("", "auto") or (re.match(r"^\d+$", x["ch"]) and 11 <= int(x["ch"]) <= 26))) if z \
                else x["ch"] != "":
            e.append(("WIZ378", {"k": x["key"], "c": x["ch"]}))
        en = energy_of(x["energy"])
        if x["energy"] and (not z or en is None or any(c < 11 or c > 26 or v < -100 or v > 100 for c, v in en)):
            e.append(("WIZ379", {"k": x["key"]}))
        for n in _near(x["near"]):
            if n not in dn:
                e.append(("WIZ380", {"k": x["key"], "n": n}))
    ex = w["extras"]
    if ex["syslog"] and not IP_RE.match(ex["syslog"]):
        e.append(("WIZ046", {"i": ex["syslog"]}))
    if ex["notify"] and not re.match(r"^https?://\S+$", ex["notify"]):
        e.append(("WIZ047", {"u": ex["notify"]}))
    s = ex["snmp"]
    if s["from"] and (not CIDR_RE.match(s["from"]) or not NAME_RE.match(s["user"])):
        e.append(("WIZ048", {}))
    for v in [w["site"], w["admin"]["user"], ex["snmp"]["location"], ex["notify"], w["wifi"]["country"],
              w["net"]["domain"], w["net"]["tz"]] + [d["model"] for d in w["devices"]]:
        if SSID_BAD.search(v):
            e.append(("WIZ049", {"t": v}))
    return e


def _range_ok(r):
    m = re.match(r"^(\d+)-(\d+)$", r)
    return bool(m) and 1 <= int(m.group(1)) < int(m.group(2)) <= 254


def _profile_ok(p, vids):
    m = PROFILE_RE.match(p)
    return bool(m) and (not m.group(3) or int(m.group(3)) in vids)


def warnings(w):
    """Notes that do not prevent the download (they are in the plan as well)."""
    out = []
    mgr = primary(w)
    if mgr:
        for p in upstream(w, mgr):
            if p["state"] == "new":
                out.append(("WIZ108", {"n": p["name"]}))
    return out


# ---------------------------------------------------------------- Templates

def templates(root):
    """Templates from the repo, as tools/wizard/build.py embeds them into the HTML page."""
    work = os.path.join(root, "cfm", "work")

    def rd(*p):
        with open(os.path.join(*p), encoding="utf-8") as fh:
            return fh.read()
    tpl = {"work": {}, "stand": {}, "bootstrap": {}, "bst025": {}, "texts": {}, "inventory": {}}
    data = {f: rd(work, f) for f in ["global.rsc", "vlans.rsc", "wifi.rsc", "profiles.rsc"] + COPY}
    inv = rd(root, "cfm", "meta", "inventory.rsc")
    src = rd(root, "bootstrap", "bootstrap-manager.rsc")
    for lg in i18n.langs():
        tpl["work"][lg] = {f: i18n.lang_lines(v, lg) for f, v in data.items()}
        tpl["inventory"][lg] = i18n.lang_lines(inv, lg)
        tpl["stand"][lg] = rd(root, "tools", "templates", f"STAND.{lg}.md")
        tpl["bootstrap"][lg] = i18n.expand_lang(src, lg, "rsc")
        tpl["bst025"][lg] = i18n.text("BST025", lg)
        tab = i18n.table(lg)
        tpl["texts"][lg] = {k: v["text"] for k, v in tab.items() if k.startswith("WIZ")}
    return tpl


def fmt(text, kw):
    """Text of an ID with placeholders {name}, {{ }} and \\n (like i18n.parse_text)."""
    out = []
    for k, v in i18n.parse_text(text):
        out.append(v if k == "lit" else str(kw[v]))
    return "".join(out)


def pyformat(s, kw):
    """str.format only with {name}, {{ and }} (STAND template) - wizard.js does the same."""
    return re.sub(r"\{\{|\}\}|\{([a-z_0-9]+)\}",
                  lambda m: "{" if m.group(0) == "{{" else "}" if m.group(0) == "}}" else str(kw[m.group(1)]), s)


# ---------------------------------------------------------------- Create

def _sub1(s, pattern, repl):
    s2, k = re.subn(pattern, lambda m: repl(m) if callable(repl) else repl, s, count=1, flags=re.M)
    if k != 1:
        raise ValueError("template: " + pattern)
    return s2


def _q(s):
    return '"' + s + '"'


def _list(xs):
    return "{" + ";".join(_q(x) for x in xs) + "}"


def zones(w):
    """Zones of the site: always mgmt and onboard, plus those of the VLANs."""
    return ["mgmt", "onboard"] + [z for z in ZONES if z not in ("mgmt",) and any(v["zone"] == z for v in w["vlans"])]


def _zone_item_ok(it, zs):
    """Keep the target of a policy line? Zones only if they exist; *, wan, mtupdate, allow:… always."""
    b = it.lstrip("*")
    return it == "*" or b in zs or b in ("wan", "mtupdate") or b.startswith("wan@") or b.startswith("allow:")


def gen_policy(w, s):
    """Reduce the policy of the template to the zones of the site (otherwise $cfmCheck refuses the release: CHK130/CHK132)."""
    zs = zones(w)

    def block(m):
        rows = []
        for line in m.group(2).split("\n"):
            mm = re.match(r'^(\s*)"([^"]+)"="([^"]*)";?$', line)
            if not mm or mm.group(2) not in zs:
                continue
            items = [x for x in mm.group(3).split(",") if _zone_item_ok(x, zs)]
            rows.append(mm.group(1) + '"' + mm.group(2) + '"="' + ",".join(items) + '"')
        return m.group(1) + ";\n".join(rows) + m.group(3)
    return _sub1(s, r'("policy"=\{\n)([\s\S]*?)(\n  \};)', block)


def gen_profiles(w, src):
    """trunk-ap only tags the zones that exist (otherwise CHK071)."""
    zs = zones(w)
    return _sub1(src, r'("trunk-ap"=\{"tag"=")([^"]*)(")',
                 lambda m: m.group(1) + ",".join(z for z in m.group(2).split(",") if z in zs) + m.group(3))


def gen_global(w, src):
    n, ex = w["net"], w["extras"]
    mgrs = [d["ip"] for d in cfm_devices(w) if has(d, "manager")] + \
           [d["ip"] for d in cfm_devices(w) if has(d, "manager-backup") and not has(d, "manager")]
    s = src
    s = _sub1(s, r'"mgmtVlan"=\d+;', '"mgmtVlan"=' + str(n["mgmtVlan"]) + ";")
    s = _sub1(s, r'"managers"=\{[^}]*\};', '"managers"=' + _list(mgrs) + ";")
    s = _sub1(s, r'"domain"="[^"]*";', '"domain"=' + _q(n["domain"]) + ";")
    s = _sub1(s, r'"tz"="[^"]*";', '"tz"=' + _q(n["tz"]) + ";")
    s = _sub1(s, r'"ntp"="[^"]*";', '"ntp"=' + _q(gw_ip(w)) + ";")
    s = _sub1(s, r'"dns"="[^"]*";', '"dns"=' + _q(gw_ip(w)) + ";")
    s = _sub1(s, r'"syslog"="[^"]*";', '"syslog"=' + _q(ex["syslog"]) + ";")
    sn = ex["snmp"]
    snmp = "{}"
    if sn["from"]:
        snmp = '{"from"=' + _list([sn["from"]]) + ';"user"=' + _q(sn["user"])
        if sn["location"]:
            snmp += ';"location"=' + _q(sn["location"])
        snmp += "}"
    s = _sub1(s, r'"snmp"=\{\};', '"snmp"=' + snmp + ";")
    s = _sub1(s, r'"mgmtExtra"=\{[^}]*\};', '"mgmtExtra"=' + _list(w["admin"]["mgmtExtra"]) + ";")
    s = _sub1(s, r'"users"=\{[^}]*\};', '"users"={' + _q(w["admin"]["user"]) + '="full"};')
    s = _sub1(s, r'("notify"=\{"url"=)"[^"]*"', lambda m: m.group(1) + _q(ex["notify"]))
    return gen_policy(w, s)


def _vlan_entry(vid, fields):
    return "  " + _q(str(vid)) + "={" + ";".join(f'"{k}"={v}' for k, v in fields) + "}"


def gen_vlans(w, src):
    n = w["net"]
    head = src[:src.index(":global cfmVlans {")]
    rows = []
    f = [("name", '"MGMT"'), ("zone", '"mgmt"')]
    if n["prefix"] != "192.168." + str(n["mgmtVlan"]):
        f.append(("net", _q(n["prefix"] + ".0/24")))
    if n["gw"] != 1:
        f.append(("gw", str(n["gw"])))
    rows.append(_vlan_entry(n["mgmtVlan"], f))
    for v in w["vlans"]:
        f = [("name", _q(v["name"])), ("zone", _q(v["zone"]))]
        if v["net"]:
            f.append(("net", _q(v["net"])))
        if v["gw"] != 1:
            f.append(("gw", str(v["gw"])))
        if v["dhcp"]:
            f.append(("dhcp", _q(v["dhcp"])))
        if v["isolate"]:
            f.append(("isolate", '"yes"'))
        rows.append(_vlan_entry(v["vid"], f))
    rows.append(_vlan_entry(ONB_VLAN, [("name", '"ONBOARD"'), ("zone", '"onboard"'), ("gw", "250"),
                                       ("dhcp", '"100-199"'), ("lease", '"10m"'), ("onboard", '"yes"')]))
    return head + ":global cfmVlans {\n" + ";\n".join(rows) + "\n}\n"


def gen_wifi(w, src):
    ss = w["wifi"]["ssids"]
    rows = []
    for x in ss:
        f = '"ssid"=' + _q(x["ssid"]) + ';"vlan"=' + str(x["vlan"]) + ';"bands"=' + _q(x["bands"])
        if x["isolation"]:
            f += ';"isolation"="yes"'
        if x["legacy"]:
            f += ';"sec"="wpa2-psk";"ft"="no";"pmf"="disabled"'
        rows.append("    " + _q(x["key"]) + "={" + f + "}")
    s = src
    s = _sub1(s, r'"country"="[^"]*";', '"country"=' + _q(w["wifi"]["country"]) + ";")
    s = _sub1(s, r'"master"="[^"]*";', '"master"=' + _q(ss[0]["key"]) + ";")
    s = _sub1(s, r'"ssids"=\{\n[\s\S]*?\n  \};', '"ssids"={\n' + ";\n".join(rows) + "\n  };")
    if w["wifi"]["others"]:
        it = []
        for x in w["wifi"]["others"]:
            f = '"type"=' + _q(x["type"])
            if x["ch"]:
                f += ';"ch"=' + (_q("auto") if x["ch"] == "auto" else x["ch"])
            if x["near"]:
                f += ';"near"=' + _q(",".join(_near(x["near"])))
            en = energy_of(x["energy"]) or []
            if en:
                f += ';"energy"={' + ";".join(_q(str(c)) + "=" + str(v) for c, v in en) + "}"
            it.append(_q(x["key"]) + "={" + f + "}")
        s = _sub1(s, r'"others"=\{\}', '"others"={' + ";".join(it) + "}")
    return s


def gen_inventory(w, src):
    head = src[:src.index(":global cfmInv {")]
    rows = []
    for d in cfm_devices(w):
        ser = d["serial"] or "SERIAL-" + d["name"].upper()
        rows.append("  " + _q(d["name"]) + '={"serial"=' + _q(ser) + ';"role"=' + _q(d["role"]) + ';"ring"=' +
                    str(d["ring"]) + ';"ip"=' + _q(d["ip"]) + "}")
    return head + ":global cfmInv {\n" + ";\n".join(rows) + "\n}\n"


def host_ports(w, d):
    """Ports and links of a device: uplink, cables to the devices behind it, WAN port, own ports."""
    ports, links = [], []
    prof = link_profile(d)
    ports.append((d["uplink"], prof))
    p = by_name(w).get(d["peer"])
    # links only between cfm devices: $cfmCheck expects the other side in the inventory (CHK180)
    if p is not None and p["state"] != "foreign":
        links.append((d["uplink"], d["peer"] + (":" + d["peerPort"] if d["peerPort"] else "")))
    for c in children(w, d):
        ports.append((c["peerPort"], link_profile(c)))
        links.append((c["peerPort"], c["name"] + ":" + c["uplink"]))
    if has(d, "router") and d["wan"]["if"] and not d["wan"]["if"].startswith("vlan"):
        ports.append((d["wan"]["if"], "wan"))
    for pp in d["ports"]:
        ports.append((pp["port"], pp["profile"]))
    return ports, links


def gen_host(w, d):
    ports, links = host_ports(w, d)
    rows = []
    if d["portDefault"]:
        rows.append('  "portDefault"=' + _q(d["portDefault"]))
    rid = router_id(w, d)
    if rid:
        rows.append('  "routerId"=' + str(rid))
    rows.append('  "ports"={' + ";".join(_q(p) + "=" + _q(f) for p, f in ports) + "}")
    if links:
        rows.append('  "links"={' + ";".join(_q(p) + "=" + _q(t) for p, t in links) + "}")
    if has(d, "router"):
        wn = d["wan"]
        f = '"if"=' + _q(wn["if"])
        if wn["dhcp"]:
            f += ';"dhcp"="yes"'
        else:
            if wn["addr"]:
                f += ';"addr"=' + _q(wn["addr"])
            f += ';"gw"=' + _q(wn["gw"]) + ';"dns"=' + _q(wn["dns"] or wn["gw"])
        rows.append('  "wan"={' + f + "}")
    return "# " + d["name"] + " - " + d["role"] + ", cfm-Wizard " + w["date"] + "\n:global cfmHost {\n" + \
        ";\n".join(rows) + "\n}\n"


def gen_bootstrap(w, tpl):
    lg = w["lang"]
    t = tpl["texts"][lg]
    mgr = primary(w)
    b = tpl["bootstrap"][lg]
    for key, val in (("myname", _q(mgr["name"])), ("ip", _q(mgr["ip"] + "/24")), ("uplink", _q(mgr["uplink"])),
                     ("mv", str(w["net"]["mgmtVlan"])), ("gw", _q(gw_ip(w))), ("role", _q(mgr["role"]))):
        b = _sub1(b, r'^(:local ' + key + r' )(?:"[^"]*"|\d+)', lambda m, val=val: m.group(1) + val)
    if mgr["state"] == "keep":
        # running manager (existing device): take it over without a reset and without a first apply (TODO 121.1)
        for key in ("clean", "apply"):
            b = _sub1(b, r'^(:local ' + key + r' )"[^"]*"', lambda m: m.group(1) + '"no"')
    return fmt(t["WIZ050"], {"s": w["site"], "d": w["date"]}) + "\n" + b


def gen_stand(w, tpl):
    lg = w["lang"]
    t = tpl["texts"][lg]
    mgr = primary(w)
    extra = ", ".join(w["admin"]["mgmtExtra"]) if w["admin"]["mgmtExtra"] else fmt(t["WIZ051"], {})
    s = pyformat(tpl["stand"][lg], {
        "site": w["site"], "today": w["date"], "mv": w["net"]["mgmtVlan"], "net": w["net"]["prefix"], "gw": gw_ip(w),
        "name": mgr["name"], "ip": mgr["ip"], "uplink": mgr["uplink"], "role": mgr["role"],
        "user": w["admin"]["user"], "extra": extra, "devices": ", ".join(d["name"] for d in cfm_devices(w)),
        "rel": w["site"], "name_lower": mgr["name"].lower(), "bst025": tpl["bst025"][lg],
        "origin": fmt(t["WIZ052"], {})})
    return s


def plan_order(w):
    """Order of the devices after the primary manager (DO2.3): routers including their path, then level by level,
    within a level by role; a device never before its other side (except the manager itself)."""
    mgr = primary(w)
    rest = [d for d in cfm_devices(w) if d is not mgr]
    out, done = [], {mgr["name"]} if mgr else set()

    def place(d):
        if d["name"] in done or d["state"] == "foreign":
            return
        for p in reversed(upstream(w, d)):
            if p["name"] not in done and p["state"] != "foreign":
                done.add(p["name"])
                out.append(p)
        done.add(d["name"])
        out.append(d)
    for r in routers(w):
        place(r)
    idx = {d["name"]: i for i, d in enumerate(w["devices"])}

    def prio(d):
        return min((ROLE_PRIO.get(r, 5) for r in roles(d)), default=5)
    for d in sorted(rest, key=lambda d: (depth(w, d), prio(d), idx[d["name"]])):
        place(d)
    return out


def _code(lines, ind=""):
    return [ind + "```", *(ind + x for x in lines), ind + "```"]


def mgmt_ports(w):
    """Management ports without VLAN tagging (profile access:<management VLAN>) as (device, port), for the admin PC."""
    prof = "access:" + str(w["net"]["mgmtVlan"])
    return [(d, p["port"]) for d in cfm_devices(w) for p in d["ports"] if p["profile"] == prof]


def queue_devs(w):
    """Queue on the manager (TODO 114, DO2.4): new devices whose other side cfm adopts earlier in the plan."""
    placed, q = {primary(w)["name"]}, []
    for d in plan_order(w):
        if d["state"] == "new" and d["peer"] in placed:
            q.append(d)
        placed.add(d["name"])
    return q


def gen_queue_csv(w):
    """onboarding-queue.csv for $cfmOnboardQueue add file= (the admin adds serial numbers and passwords)."""
    L = ["name;sw;port;serial;ip;role;ring;pw"]
    for d in queue_devs(w):
        L.append(";".join([d["name"], d["peer"], d["peerPort"], d["serial"], d["ip"], d["role"], str(d["ring"]), ""]))
    return "\n".join(L) + "\n"


def gen_plan(w, tpl):
    lg = w["lang"]
    t = tpl["texts"][lg]

    def T(mid, **kw):
        return fmt(t[mid], kw)
    mgr = primary(w)
    m = by_name(w)
    mv = w["net"]["mgmtVlan"]
    order = plan_order(w)
    L = [T("WIZ100", site=w["site"]), "", T("WIZ101", date=w["date"]), ""]
    sec = 0

    # 1. Preparation
    sec += 1
    L += [T("WIZ102", n=sec), ""]
    L.append(T("WIZ103", site=w["site"]))
    up = upstream(w, mgr)
    if up:
        path = " → ".join([T("WIZ109")] + [p["name"] for p in reversed(up)] + [mgr["name"]])
    else:
        path = T("WIZ109") + " → " + mgr["name"]
    L.append(T("WIZ104", mv=mv, uplink=mgr["uplink"], path=path))
    for d, p in mgmt_ports(w):
        L.append(T("WIZ148", dev=d["name"], port=p, mv=mv, ip=w["net"]["prefix"] + ".240", gw=gw_ip(w)))
    if routers(w):
        L.append(T("WIZ105", gw=gw_ip(w)))
    else:
        L.append(T("WIZ106", gw=gw_ip(w)))
    old = [d["name"] for d in order if d["state"] in ("reset", "keep")]
    if mgr["state"] in ("reset", "keep"):
        old.insert(0, mgr["name"])
    if old:
        L.append(T("WIZ107", list=", ".join(old)))
    fr = [d["name"] for d in w["devices"] if d["state"] == "foreign"]
    if fr:
        L.append(T("WIZ145", list=", ".join(fr)))
    for mid, kw in warnings(w):
        L.append(T(mid, **kw))
    if has(mgr, "router"):
        # The manager is a router itself (TODO 121.1): management does not arrive tagged, it provides it including the
        # gateway itself
        L[L.index(T("WIZ104", mv=mv, uplink=mgr["uplink"], path=path))] = T("WIZ180", mv=mv, gw=gw_ip(w),
                                                                            uplink=mgr["uplink"])
        L.remove(T("WIZ105", gw=gw_ip(w)))
    L.append("")

    # 2. Primary-Manager
    sec += 1
    L += [T("WIZ110", n=sec, name=mgr["name"]), ""]
    L.append(T("WIZ111"))
    L += _code(["tools/upload-seed.sh admin@<ip> --overlay " + w["site"] + " --seed-inventory --bootstrap"], "   ")
    L.append(T("WIZ112"))
    if mgr["state"] == "keep":
        L.append(T("WIZ181", ip=mgr["ip"], bst025=tpl["bst025"][lg]))
    else:
        L.append(T("WIZ113", bst025=tpl["bst025"][lg]))
    L.append(T("WIZ114", name=mgr["name"]))
    L.append("")

    # 3. Secrets
    sec += 1
    L += [T("WIZ115", n=sec), "", T("WIZ116"), ""]
    cmds = ['$cfmSecret key=user.' + w["admin"]["user"] + ' value="…"']
    cmds += ['$cfmSecret key=psk.' + x["key"] + ' value="…"' for x in w["wifi"]["ssids"]]
    cmds.append('$cfmSecret key=vaultpw value="…"')
    if w["extras"]["snmp"]["from"]:
        cmds += ['$cfmSecret key=snmp.auth value="…"', '$cfmSecret key=snmp.priv value="…"']
    L += _code(cmds)
    L += ["", T("WIZ117"), ""]
    if mgr["state"] == "keep":
        n = mgr["name"]
        L += [T("WIZ182", name=n), *_code(["$cfmPlan host=" + n, "$cfmPush host=" + n + " force=yes",
                                            "$cfmAudit host=" + n]), ""]

    # 4. Devices
    sec += 1
    L += [T("WIZ120", n=sec), ""]
    q = ["$cfmOnboardQueue add name=" + d["name"] + " sw=" + d["peer"] + " port=" + d["peerPort"] for d in queue_devs(w)]
    if len(q) > 1:
        L += [T("WIZ146"), *_code(q + ["$cfmOnboardQueue start"]), T("WIZ147"), ""]
    placed = {mgr["name"]}
    for i, d in enumerate(order, 1):
        L += [T("WIZ121", n=sec, i=i, name=d["name"], role=d["role"], ring=d["ring"], ip=d["ip"]), ""]
        lo = d["name"].lower()
        enroll = "$cfmEnroll name=" + d["name"] + " ip=" + d["ip"] + " role=" + d["role"] + " ring=" + str(d["ring"])
        p = m.get(d["peer"])
        where = (d["peer"] + ":" + d["peerPort"]) if d["peer"] else T("WIZ109")
        if d["state"] == "new":
            L += [T("WIZ122"), ""]
            ser = d["serial"] or "<" + T("WIZ129") + ">"
            L.append(T("WIZ123"))
            L += _code(["$cfmRegister name=" + d["name"] + " serial=" + ser + " role=" + d["role"] + " ring=" +
                        str(d["ring"]) + " ip=" + d["ip"] + ' pw="…"'], "   ")
            if p is not None and p["name"] in placed:
                L.append(T("WIZ124", where=where))
                L += _code(["$cfmOnboard sw=" + d["peer"] + " port=" + d["peerPort"] + " name=" + d["name"]], "   ")
                L.append(T("WIZ126"))
            else:
                L.append(T("WIZ125", where=where))
                c = "$cfmOnboard manual=yes name=" + d["name"]
                if d["peer"]:
                    c += " sw=" + d["peer"] + " port=" + d["peerPort"]
                L += _code([c], "   ")
                L.append(T("WIZ126"))
                L.append(T("WIZ127", where=where))
        elif d["state"] == "reset":
            L += [T("WIZ130"), ""]
            L.append(T("WIZ131", name=d["name"], lower=lo))
            L.append(T("WIZ132", name=d["name"], lower=lo))
            L += _code(["/system/reset-configuration no-defaults=yes keep-users=yes skip-backup=yes "
                        "run-after-reset=" + lo + "-bootstrap.rsc"], "   ")
            L.append(T("WIZ134"))
            L += _code([enroll], "   ")
        else:
            L += [T("WIZ135"), ""]
            L.append(T("WIZ131", name=d["name"], lower=lo))
            L.append(T("WIZ136", mv=mv, ip=d["ip"]))
            L.append(T("WIZ137"))
            L += _code([enroll + " noapply=yes", "$cfmPlan host=" + d["name"], "$cfmPush host=" + d["name"] +
                        " force=yes", "$cfmAudit host=" + d["name"]], "   ")
            L += ["", T("WIZ138", name=d["name"])]
        hints = []
        if has(d, "router"):
            wn = d["wan"]
            hints.append(T("WIZ140", gw=gw_ip(w), wan=wn["if"] + (" (DHCP)" if wn["dhcp"] else " → " + wn["gw"])))
        if has(d, "capsman"):
            hints.append(T("WIZ141", name=d["name"]))
        if has(d, "manager-backup"):
            hints.append(T("WIZ142"))
        if hints:
            L += [""] + hints
        L.append("")
        placed.add(d["name"])

    # 5. Afterwards
    sec += 1
    L += [T("WIZ150", n=sec), "", T("WIZ151")]
    if w["admin"]["wg"]:
        L.append(T("WIZ149", r=routers(w)[0]["name"]))
    L.append(T("WIZ152"))
    for f in FEATURES:
        if (f == "WIZ162" and w["extras"]["notify"]) or (f == "WIZ160" and w["admin"]["wg"]):
            continue
        L.append("  - " + T(f))
    return "\n".join(L) + "\n"


def with_capsman(w):
    """With APs exactly one device needs the role capsman (DW1.5.1). If the planning does not name one, the primary
    manager gets it; wizard.json keeps the planning as it is."""
    cfm = cfm_devices(w)
    mgr = primary(w)
    if mgr is None or not any(has(d, "ap") for d in cfm) or any(has(d, "capsman") for d in cfm):
        return w
    role = ",".join("capsman,manager" if r == "manager" else r for r in roles(mgr))
    return dict(w, devices=[dict(d, role=role) if d is mgr else d for d in w["devices"]])


def generate(plan, tpl):
    """All files of the site as {path relative to the site directory: content}, fixed order."""
    w = with_capsman(plan)
    work = tpl["work"][w["lang"]]
    f = {}
    f["global.rsc"] = gen_global(w, work["global.rsc"])
    f["vlans.rsc"] = gen_vlans(w, work["vlans.rsc"])
    f["wifi.rsc"] = gen_wifi(w, work["wifi.rsc"])
    f["profiles.rsc"] = gen_profiles(w, work["profiles.rsc"])
    for c in COPY:
        f[c] = work[c]
    f["meta/inventory.rsc"] = gen_inventory(w, tpl["inventory"][w["lang"]])
    for d in cfm_devices(w):
        f["hosts/" + d["name"].lower() + ".rsc"] = gen_host(w, d)
    f["lang"] = w["lang"] + "\n"
    f["bootstrap-manager.rsc"] = gen_bootstrap(w, tpl)
    f["STAND.md"] = gen_stand(w, tpl)
    f["ONBOARDING.md"] = gen_plan(w, tpl)
    if len(queue_devs(w)) > 1:
        f["onboarding-queue.csv"] = gen_queue_csv(w)
    f["wizard.json"] = dumps(plan)
    return f
