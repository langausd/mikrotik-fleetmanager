#!/usr/bin/env python3
"""rescue-kit – emergency kit for a site: what you need when a device has lost its configuration and the network is down.

Writes a folder that works without any network (laptop, printout):
  index.html      steps for an emergency, all devices, VLANs and ports, per device the script to copy and the command for
                  Netinstall (no password for admin)
  <device>.rsc    basic configuration of the device for the console: name, ports, bridge with VLANs, management address
                  and the user cfm with the public keys of the managers. Then the manager reaches the device again and
                  restores the rest.

Source is state/ on the manager (status.dat and export.rsc of every device, collected after every apply). The public keys of
the managers are in the exports from RouterOS 7.25 on, for older versions they come from meta/keys/. The kit holds no
passwords and no private keys: only listed parts of the export are used (PARTS below).

Usage (from the root directory of the repo):
  tools/rescue-kit.py --manager admin@192.168.10.2 --out site/rescue-kit
  tools/rescue-kit.py --manager … --out … --to-devices    also puts <device>.rsc as cfm/rescue.rsc on every device
  tools/rescue-kit.py --state <dir> --out <dir>           state/ is already here (repo of cfm-git-sync, copy; meta/ next
                                                          to it)
Options: --port, --base (like upload-seed.sh), --device-user <user> (for --to-devices, default: the user of --manager),
  --title <text>, --lang de|en. SFTP_OPTS in the environment is passed on to sftp (e.g. -i <key>).
Exit code: 0 = complete, 1 = something is missing (named in the output), 2 = error. Only the standard library.
"""
import argparse
import base64
import binascii
import collections
import datetime
import html
import ipaddress
import json
import os
import re
import shlex
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import i18n  # noqa: E402

T = i18n.translator(i18n.tool_lang())

# Parts of the export that go into the script, in this order. Everything else stays out.
PARTS = ("interface ethernet", "interface bonding", "interface bridge", "interface bridge mlag", "interface vlan",
         "interface bridge port", "interface bridge vlan", "ip address", "ip route")
ETH_KEYS = ("name", "comment", "disabled", "poe-out")
SSHOPT = ["-o", "BatchMode=yes", "-o", "ConnectTimeout=10", "-o", "LogLevel=ERROR"]


# ---------------------------------------------------------------- Export

def split_words(line):
    """Words of an export line as they are ("…" with escapes and [ … ] stay together, nothing is unescaped)"""
    out, cur, i, n = [], "", 0, len(line)
    while i < n:
        c = line[i]
        if c.isspace():
            if cur:
                out.append(cur)
            cur = ""
        elif c in '"[':
            end, j = ('"' if c == '"' else "]"), i + 1
            while j < n and line[j] != end:
                j += 2 if line[j] == "\\" and c == '"' else 1
            cur += line[i:j + 1]
            i = j
        else:
            cur += c
        i += 1
    return out + ([cur] if cur else [])


def commands(text):
    """Export -> (menu, verb, selector, {key: value as written}). /export terse switches to "/menu" plus "set …" in the
    middle of a menu where RouterOS adds a comment (seen with "# poe-out status", 7.25), so both forms are read."""
    menu, cur = "", ""
    for raw in text.replace("\r", "").split("\n"):
        if raw.endswith("\\"):
            cur += raw[:-1] if not cur else raw[:-1].lstrip()
            continue
        line, cur = (cur + (raw.lstrip() if cur else raw)).strip(), ""
        if not line or line.startswith("#"):
            continue
        w = split_words(line)
        k = 0
        if line.startswith("/"):
            while k < len(w) and w[k] not in ("add", "set") and "=" not in w[k] and not w[k].startswith("["):
                k += 1
            menu = " ".join(w[:k])[1:]
        if k >= len(w):
            continue
        verb, rest = w[k], w[k + 1:]
        sel = next((x for x in rest if x.startswith("[")), "")
        yield menu, verb, sel, collections.OrderedDict(x.split("=", 1) for x in rest if "=" in x and not x.startswith("["))


def plain(v):
    """Value of the export as text: quotes and escapes resolved (\\C3\\BC is UTF-8, single bytes from Winbox cp1252)"""
    v = v or ""
    if v.startswith('"') and v.endswith('"') and len(v) > 1:
        v = v[1:-1]
    b = re.sub(rb"\\([0-9A-F]{2})", lambda m: bytes([int(m.group(1), 16)]), v.encode("utf-8"))
    b = re.sub(rb"\\([\"\\$?])", rb"\1", b)
    try:
        return b.decode("utf-8")
    except UnicodeDecodeError:
        return b.decode("cp1252", "replace")


def vids(s):
    r = set()
    for p in plain(s).split(","):
        a, _, b = p.strip().partition("-")
        if a.isdigit():
            r.update(range(int(a), int(b if b.isdigit() else a) + 1))
    return r


# ---------------------------------------------------------------- Device

class Device:
    def __init__(self, status, export):
        self.st = status
        self.name = str(status.get("name") or "")
        self.cmd = collections.defaultdict(list)
        self.keys = []                        # public keys of the managers (user cfm), as written
        for menu, verb, sel, kv in commands(export):
            if menu in PARTS:
                self.cmd[menu].append((verb, sel, kv))
            elif menu == "user ssh-keys" and verb == "add" and plain(kv.get("user")) == "cfm" and "key" in kv:
                self.keys.append(kv["key"])
            elif menu == "system identity" and not self.name:
                self.name = plain(kv.get("name"))
        self.file = self.name.lower()
        self.bonds = [plain(kv.get("name")) for v, _s, kv in self.cmd["interface bonding"] if v == "add"]
        eth = [plain(kv["name"]) if "name" in kv else re.search(r"default-name=([^\s\]]+)", s).group(1)
               for _v, s, kv in self.cmd["interface ethernet"] if "default-name=" in s]
        self.eth = [str(x) for x in status.get("eth") or eth]
        self.ports_known = set(self.eth) | set(eth) | set(self.bonds)
        # bridge of cfm: tagged cfm:br, otherwise the only one
        br = [kv for v, _s, kv in self.cmd["interface bridge"] if v == "add"]
        own = [kv for kv in br if plain(kv.get("comment")) == "cfm:br"] or (br if len(br) == 1 else [])
        self.bridge = own[0] if own else None
        self.brname = plain(own[0].get("name")) if own else ""
        self.mgmt = next((kv for v, _s, kv in self.cmd["ip address"] if plain(kv.get("comment")) == "cfm:ip:mgmt"), None)
        self.ip = plain(self.mgmt["address"]).split("/")[0] if self.mgmt else ""
        self.vlan = next((kv for v, _s, kv in self.cmd["interface vlan"]
                          if self.mgmt and plain(kv.get("name")) == plain(self.mgmt.get("interface"))), None)
        self.gw = next((plain(kv.get("gateway")) for v, _s, kv in self.cmd["ip route"]
                        if plain(kv.get("comment")) == "cfm:rt:default"), "")
        self.dir = ""                         # cfm or flash/cfm, known after --to-devices
        self.left_out = []

    @property
    def usable(self):
        return bool(self.name and self.bridge and self.mgmt and self.vlan)

    @property
    def mvid(self):
        return plain(self.vlan.get("vlan-id")) if self.vlan else ""

    def neighbors(self):
        """port -> [text]"""
        r = collections.defaultdict(list)
        for x in self.st.get("nb") or []:
            port, name, rport, mac = (list(x) + [""] * 5)[:4]
            t = str(name or str(mac)[1:])
            r[port].append(t + (" (%s)" % rport if rport and len(str(rport)) <= 20 else ""))
        return r

    def port_table(self):
        """[(port, label, neighbors, untagged vid or "", tagged vids, kind)], kind: trunk, hybrid, access, none, off"""
        label, off = {}, set()
        for _v, s, kv in self.cmd["interface ethernet"]:
            m = re.search(r"default-name=([^\s\]]+)", s)
            if m:
                n = plain(kv["name"]) if "name" in kv else m.group(1)
                label[n] = plain(kv.get("comment", ""))
                if plain(kv.get("disabled")) == "yes":
                    off.add(n)
        members, bp = {}, {}
        for v, _s, kv in self.cmd["interface bonding"]:
            for x in plain(kv.get("slaves")).split(","):
                members[x] = plain(kv.get("name"))
        for v, _s, kv in self.cmd["interface bridge port"]:
            if plain(kv.get("bridge")) == self.brname:
                bp[plain(kv.get("interface"))] = kv
                if plain(kv.get("disabled")) == "yes":
                    off.add(plain(kv.get("interface")))
        nb, rows = self.neighbors(), []
        for p in self.eth + self.bonds:
            tag = set()
            for v, _s, kv in self.cmd["interface bridge vlan"]:
                if p in plain(kv.get("tagged")).split(","):
                    tag |= vids(kv.get("vlan-ids"))
            unt = ""
            if p in bp and plain(bp[p].get("frame-types")) != "admit-only-vlan-tagged":
                unt = plain(bp[p].get("pvid")) or "1"
            kind = "off" if p in off else "none" if p not in bp else "hybrid" if unt and tag else "access" if unt else "trunk"
            txt = label.get(p, "") + (" → %s" % members[p] if p in members else "")
            rows.append((p, txt.strip(), nb.get(p, []), unt, sorted(tag), kind))
        return rows

    # ------------------------------------------------------------ Script
    def script(self, gw="", keys=(), stamp=""):
        """Basic configuration for the console. Every command is one line and catches its own error: the file can be
        imported (/import stops at the first error otherwise) and pasted line by line."""
        self.left_out = []
        out = ["# " + i18n.to_ascii(T("TRK010", name=self.name, stamp=stamp)), "# " + i18n.to_ascii(T("TRK011"))]

        def cmd(menu, verb, sel, kv):
            body = "/%s/%s %s" % (menu.replace(" ", "/"), verb, " ".join(([sel] if sel else []) + ["%s=%s" % x for x in kv.items()]))
            what = plain(kv.get("name") or kv.get("interface") or kv.get("vlan-ids") or sel.rpartition("=")[2].rstrip(" ]"))
            what = re.sub(r"[^A-Za-z0-9 ,./:_+-]", "", "%s %s" % (menu.split()[-1], what)).strip()
            out.append(':onerror e in={ %s } do={ :put ("%s: " . $e) }' % (body.strip(), what))

        # A makeshift bridge from step 3c or an interrupted run: start over. A running device is left alone
        out.append(':if ([:len [/interface/bridge/find where comment="cfm:br"]] = 0) do={ /interface/bridge/port/remove '
                   '[find]; /interface/bridge/remove [find] } else={ :error "%s" }' % i18n.to_ascii(T("TRK012")))
        cmd("system identity", "set", "", {"name": '"%s"' % self.name})
        for v, s, kv in self.cmd["interface ethernet"]:
            keep = collections.OrderedDict((k, kv[k]) for k in ETH_KEYS if k in kv)
            if v == "set" and "default-name=" in s and keep:
                cmd("interface ethernet", "set", s, keep)
        for v, s, kv in self.cmd["interface bonding"]:
            cmd("interface bonding", v, s, kv)
        # filtering only at the end: until then every port of the bridge still reaches every other
        cmd("interface bridge", "add", "", collections.OrderedDict((k, v) for k, v in self.bridge.items() if k != "vlan-filtering"))
        cmd("interface vlan", "add", "", self.vlan)
        for v, s, kv in self.cmd["interface bridge port"]:
            p = plain(kv.get("interface"))
            if plain(kv.get("bridge")) != self.brname:
                continue
            if p in self.ports_known:
                cmd("interface bridge port", "add", "", kv)
            else:
                self.left_out.append(p)
        for v, s, kv in self.cmd["interface bridge mlag"]:
            cmd("interface bridge mlag", v, s, kv)
        for v, s, kv in self.cmd["interface bridge vlan"]:
            if plain(kv.get("bridge")) != self.brname:
                continue
            kv, mem = collections.OrderedDict(kv), set()
            for k in ("tagged", "untagged"):
                m = [x for x in plain(kv.pop(k, "")).split(",") if x]
                good = [x for x in m if x in self.ports_known or x == self.brname]
                self.left_out += [x for x in m if x not in good]
                if good:
                    kv[k] = '"%s"' % ",".join(good)
                    mem |= set(good)
            if mem - {self.brname} or plain(kv.get("vlan-ids")) == self.mvid:
                cmd("interface bridge vlan", "add", "", kv)
        cmd("interface bridge", "set", '[find where name="%s"]' % self.brname, {"vlan-filtering": "yes"})
        cmd("ip address", "add", "", self.mgmt)
        gw = self.gw or gw
        if gw and gw != self.ip:
            cmd("ip route", "add", "", collections.OrderedDict(
                [("comment", "cfm:rt:default"), ("dst-address", "0.0.0.0/0"), ("gateway", gw)]))
        # access for the managers, like bootstrap-body.rsc
        out.append(':if ([:len [/user/find where name="cfm"]] = 0) do={ /user/add name=cfm group=full comment="cfm-sys:user" '
                   'password=[:rndstr length=40 from="abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"] }')
        for k in self.keys or keys:
            cmd("user ssh-keys", "add", "", collections.OrderedDict([("user", "cfm"), ("key", k)]))
        # The empty mount point of the RAM disk stays behind when the configuration is lost. The agent takes it for the disk
        # and cannot write there (lab 2026-12-26), so create the disk again. Not every device has the menu /disk (:parse)
        out.append(':onerror e in={ :if ([:len [/file/find where name="cfm-ram"]] > 0) do={ :local f [:parse '
                   '"/disk/add type=tmpfs slot=cfm-ram tmpfs-max-size=32M"]; $f } } do={}')
        out.append('/ip/service/set [find where name="ssh" and !dynamic] disabled=no')
        out.append(':onerror e in={ /ip/ssh/set known-hosts-validation=no } do={}')
        out.append(':if ([:len [/system/logging/find]] = 0) do={ :foreach t in={"info";"warning";"error";"critical"} do={ '
                   '/system/logging/add topics=$t action=memory } }')
        out.append(':put ("%s " . [/system/identity/get name] . ", " . [:len [/interface/bridge/port/find]] . " %s, " . '
                   '[/ip/address/get [find where comment="cfm:ip:mgmt"] address])'
                   % (i18n.to_ascii(T("TRK013")), i18n.to_ascii(T("TRK014"))))
        self.left_out = sorted(set(self.left_out))
        return "\n".join(out) + "\n"


def ros(t):
    """Text as the content of a RouterOS string"""
    return t.replace("\\", "\\\\").replace('"', '\\"').replace("$", "\\$")


def restore_cmd(d):
    """For the terminal of a manager: the device loads its own pre.backup, the key goes from the vault straight to it"""
    a = (':local f [/file/find where name~"cfm/pre.backup\\$"]; :if ([:len $f] = 0) do={ :put "%s" } else={ '
         '/system/backup/load name=[/file/get $f name] password="' % i18n.to_ascii(T("TRK016")))
    return ("/system/script/run cfm-mgr\n"
            ":global cfmVaultGet; :global cfmExec; :global cfmKhTrust; $cfmKhTrust ip=%s on=yes; "
            ':put ([$cfmExec ip=%s cmd=("%s" . [$cfmVaultGet "mac.%s"] . "%s")]->"output")'
            % (d.ip, d.ip, ros(a), d.st.get("serial", ""), ros('" }')))


# ---------------------------------------------------------------- Page

CSS = """
:root{--line:#c9ced6;--soft:#f3f5f8;--ink:#1b1f24;--mute:#5a6472;--mark:#fff1c9;--accent:#0a5ea8}
*{box-sizing:border-box}
body{font:15px/1.5 system-ui,-apple-system,"Segoe UI",sans-serif;color:var(--ink);background:#fff;margin:0 auto;max-width:62rem;padding:1.2rem}
h1{font-size:1.6rem;margin:0 0 .2rem}h2{font-size:1.25rem;margin:2rem 0 .5rem;border-bottom:2px solid var(--ink)}
h3{font-size:1rem;margin:1.2rem 0 .3rem}
p,ol,ul{margin:.4rem 0}li{margin:.25rem 0}
td:first-child{white-space:nowrap}
.mute{color:var(--mute)}
.scroll{overflow-x:auto}
table{border-collapse:collapse;width:100%;font-size:.88rem;margin:.4rem 0}
th,td{border:1px solid var(--line);padding:.2rem .45rem;text-align:left;vertical-align:top}
th{background:var(--soft)}tr.trunk td,tr.hybrid td{background:var(--mark)}tr.off td,tr.none td{color:var(--mute)}
code{font:.86em/1.4 ui-monospace,"DejaVu Sans Mono",Consolas,monospace}
pre{font:.78rem/1.45 ui-monospace,"DejaVu Sans Mono",Consolas,monospace;background:var(--soft);border:1px solid var(--line);
padding:.6rem;margin:.3rem 0;overflow:auto;max-height:22rem;white-space:pre-wrap;overflow-wrap:anywhere}
.cp{font:inherit;font-size:.82rem;padding:.2rem .7rem;border:1px solid var(--accent);background:#fff;color:var(--accent);border-radius:4px;cursor:pointer}
.cp:focus-visible,a:focus-visible{outline:3px solid var(--accent);outline-offset:2px}
a{color:var(--accent)}
@media print{body{max-width:none;padding:0;font-size:10pt}pre{max-height:none;font-size:7pt}.cp{display:none}
section.dev{break-before:page}table{font-size:8pt}tr{break-inside:avoid}}
"""
JS = """
document.addEventListener('click',function(ev){var b=ev.target.closest('.cp');if(!b)return;
var p=document.getElementById(b.dataset.t),t=p.textContent,done=function(){var o=b.dataset.o||(b.dataset.o=b.textContent);
b.textContent=b.dataset.d;setTimeout(function(){b.textContent=o},1500)};
var old=function(){var r=document.createRange();r.selectNodeContents(p);var s=getSelection();s.removeAllRanges();s.addRange(r);
document.execCommand('copy');done()};
if(navigator.clipboard&&window.isSecureContext)navigator.clipboard.writeText(t).then(done,old);else old()});
"""


BRIDGE = ("/interface/bridge/add name=bridge\n"
          ":foreach i in=[/interface/ethernet/find] do={/interface/bridge/port/add bridge=bridge interface=$i}")


def rich(t):
    """Text of the tables -> HTML: `code` and **bold**"""
    t = html.escape(t, quote=False)
    t = re.sub(r"`([^`]+)`", r"<code>\1</code>", t)
    return re.sub(r"\*\*([^*]+)\*\*", r"<strong>\1</strong>", t)


def vault_cmd(d, base):
    """A manager restores itself from $cfmVaultBackup (password vaultpw). RouterOS only loads files named .backup"""
    f = "%s/vault/%s-vault" % (base, d.name)
    return '/file/set [find where name="%s.bak"] name="%s.backup"\n/system/backup/load name="%s.backup"' % (f, f, f)


def netinstall_cmd(d):
    """Netinstall with an empty configuration (admin without a password) and the packages of the device; "" if the status
    does not name them and for CHR. The values come from the device and end up in a root shell: only plain names pass."""
    ver, arch = str(d.st.get("ros", "")).split(" ")[0], str(d.st.get("arch", ""))
    pkgs = d.st.get("pkgs") if isinstance(d.st.get("pkgs"), list) else []
    if not pkgs or str(d.st.get("model", "")).startswith("CHR") or not re.fullmatch(r"\d+(\.\d+)+((alpha|beta|rc)\d+)?", ver):
        return ""
    names = ["routeros"] + sorted({str(p) for p in pkgs} - {"routeros"})
    if not all(re.fullmatch(r"[a-z0-9][a-z0-9_-]*", x) for x in names + [arch]):
        return ""
    end = "-%s%s.npk" % (ver, "" if arch.startswith("x86") else "-" + arch)      # x86 has no suffix
    return "sudo ./netinstall-cli -a 192.168.88.3 -v -e " + " ".join(x + end for x in names)


def copy_cmds(d, base, user):
    """All files of a manager to the PC and back (scp -r). The address after Netinstall is new, so is the host key"""
    top, _, name = base.rpartition("/")
    return ("scp -r %s@%s:%s ." % (user or "admin", d.ip, base),
            "scp -r -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null %s admin@192.168.88.1:%s" % (name, top and top + "/"))


def page(devs, vlans, title, stamp, lang, base="cfm", user=""):
    n = [0]
    e = html.escape

    def block(text):
        n[0] += 1
        return ('<p><button type="button" class="cp" data-t="c%d" data-d="%s">%s</button></p>\n<pre id="c%d">%s</pre>\n'
                % (n[0], e(T("TRK021")), e(T("TRK020")), n[0], e(text.rstrip("\n"), quote=False)))

    def table(head, rows, cls=None):
        r = "".join("<tr%s>%s</tr>\n" % (' class="%s"' % cls[i] if cls else "", "".join("<td>%s</td>" % c for c in row))
                    for i, row in enumerate(rows))
        return ('<div class="scroll"><table><thead><tr>%s</tr></thead><tbody>\n%s</tbody></table></div>\n'
                % ("".join("<th>%s</th>" % e(h) for h in head), r))

    def role(d):
        return ", ".join(str(d.st.get("role", "")).split(","))
    mgrs = [d for d in devs if "manager" in str(d.st.get("role", ""))]
    mvid = next((d.mvid for d in devs if d.mvid), "")
    o = ['<!DOCTYPE html>\n<html lang="%s"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width">'
         '<title>%s</title><style>%s</style></head><body>\n' % (lang, e(title), CSS),
         "<h1>%s</h1>\n<p class=mute>%s</p>\n" % (e(title), rich(T("TRK022", stamp=stamp)))]
    # Steps
    o.append("<h2>%s</h2>\n<p>%s</p>\n" % (e(T("TRK023")), rich(T("TRK024"))))
    o.append("<h3>%s</h3>\n<p>%s</p>\n" % (e(T("TRK025")), rich(T("TRK026"))))
    o.append("<h3>%s</h3>\n<p>%s</p>\n<ol type=a>\n" % (e(T("TRK027")), rich(T("TRK028"))))
    o.append("<li>%s</li>\n<li>%s</li>\n<li>%s\n%s</li>\n</ol>\n" % (
        rich(T("TRK029")), rich(T("TRK030")), rich(T("TRK031")),
        block(BRIDGE)))
    o.append("<p>%s</p>\n" % rich(T("TRK032")))
    o.append("<pre>/system/reset-configuration no-defaults=yes skip-backup=yes</pre>\n")
    o.append("<h3>%s</h3>\n<p>%s</p>\n<p>%s</p>\n<p>%s</p>\n" % (
        e(T("TRK033")), rich(T("TRK034", m=", ".join("%s (%s)" % (d.name, d.ip) for d in mgrs) or "–")),
        rich(T("TRK035", vid=mvid)), rich(T("TRK036"))))
    o.append("<h3>%s</h3>\n<p>%s</p>\n<ol type=a>\n%s</ol>\n" % (
        e(T("TRK060")), rich(T("TRK061")),
        "".join("<li>%s</li>\n" % rich(x) for x in (T("TRK062"), T("TRK063"), T("TRK064"), T("TRK065"), T("TRK066")))))
    # Overview
    o.append("<h2>%s</h2>\n" % e(T("TRK037")))
    o.append(table([T("TRK038"), "IP", T("TRK039"), T("TRK040"), T("TRK041"), "MAC", "RouterOS"],
                   [['<a href="#%s">%s</a>' % (e(d.file), e(d.name)), e(d.ip), e(role(d)), e(str(d.st.get("model", ""))),
                     e(str(d.st.get("serial", ""))), e(str(d.st.get("mac", ""))), e(str(d.st.get("ros", "")).split(" ")[0])] for d in devs]))
    o.append("<h2>VLANs</h2>\n")
    o.append(table(["VLAN", T("TRK038"), T("TRK042"), "Gateway"],
                   [[str(v), e(x["name"]) + (" (Management)" if str(v) == mvid and x["name"].upper() != "MANAGEMENT" else ""),
                     e(x["net"]), e(x["gw"])] for v, x in sorted(vlans.items())]))
    # Devices
    kinds = {"trunk": T("TRK043"), "hybrid": T("TRK044"), "access": T("TRK045"), "none": T("TRK046"), "off": T("TRK047")}
    for d in devs:
        o.append('<section class="dev" id="%s"><h2>%s</h2>\n<p>%s</p>\n' % (
            e(d.file), e(d.name), rich(T("TRK048", ip=d.ip, vid=d.mvid, model=d.st.get("model", ""), serial=d.st.get("serial", ""),
                                         v=d.st.get("v", "")))))
        rows = d.port_table()
        o.append(table(["Port", T("TRK049"), T("TRK050"), T("TRK051"), T("TRK052"), T("TRK053")],
                       [[e(p), e(lb), "<br>".join(e(x) for x in nb), e(u), e(", ".join(map(str, tg))), e(kinds[k])]
                        for p, lb, nb, u, tg, k in rows], [r[5] for r in rows]))
        imp = ["/import %s/rescue.rsc" % x for x in ([d.dir] if d.dir else ["flash/cfm", "cfm"])]
        o.append("<h3>%s</h3>\n<p>%s</p>\n" % (e(T("TRK054")), rich((" %s " % T("TRK055")).join("`%s`" % x for x in imp))))
        o.append(block(d.text))
        if d.left_out:
            o.append("<p class=mute>%s</p>\n" % rich(T("TRK056", w=", ".join(d.left_out))))
        o.append("<h3>%s</h3>\n" % e(T("TRK057")))
        o.append("<p>%s</p>\n" % rich(T("TRK058")))
        o.append(block(restore_cmd(d)))
        o.append("<p>%s</p>\n" % rich(T("TRK059")))
        o.append(block("$cfmPush host=%s force=yes" % d.name))
        mgr, ni = "manager" in str(d.st.get("role", "")).split(","), netinstall_cmd(d)      # not the backup manager
        if mgr:
            o.append("<p>%s</p>\n" % rich(T("TRK018")))
            o.append(block(vault_cmd(d, base)))
            o.append("<p>%s</p>\n" % rich(T("TRK019")))
        if ni:
            o.append("<h3>%s</h3>\n<p>%s</p>\n" % (e(T("TRK067")), rich(T("TRK068"))))
            o.append(block(ni))
        if ni and mgr:
            get, put = copy_cmds(d, base, user)
            for text, cmd in ((T("TRK069"), get), (T("TRK070"), BRIDGE + "\n/ip/address/add address=192.168.88.1/24 interface=bridge"),
                              (T("TRK071"), put)):
                o.append("<p>%s</p>\n" % rich(text))
                o.append(block(cmd))
            o.append("<p>%s</p>\n" % rich(T("TRK072")))
        o.append("</section>\n")
    o.append("<script>%s</script></body></html>\n" % JS)
    return "".join(o)


# ---------------------------------------------------------------- Site

def load(state):
    """state/ -> (devices, [names without data])"""
    devs, bad = [], []
    for n in sorted(os.listdir(state), key=str.lower):
        d = os.path.join(state, n)
        if not os.path.isdir(d):
            continue
        try:
            with open(os.path.join(d, "status.dat"), encoding="utf-8", errors="replace") as f:
                st = json.load(f)
            with open(os.path.join(d, "export.rsc"), encoding="utf-8", errors="replace") as f:
                dev = Device(st, f.read())
        except (OSError, ValueError):
            bad.append(n)
            continue
        if dev.usable:
            devs.append(dev)
        else:
            bad.append(n)
    return devs, bad


def pem_keys(meta, devs):
    """Public keys of the managers from meta/keys/<name>.pem (ed25519) in the form of the export"""
    r = []
    for d in devs:
        if "manager" not in str(d.st.get("role", "")):
            continue
        try:
            with open(os.path.join(meta, "keys", d.file + ".pem"), encoding="ascii", errors="replace") as f:
                der = base64.b64decode("".join(x.strip() for x in f if "-----" not in x))
        except (OSError, binascii.Error):
            continue
        if len(der) == 44 and der[:12] == bytes.fromhex("302a300506032b6570032100"):
            b = b"\x00\x00\x00\x0bssh-ed25519\x00\x00\x00\x20" + der[12:]
            r.append('"ssh-ed25519 %s"' % base64.b64encode(b).decode())
    return r


def site_vlans(devs):
    """vid -> {name, net, gw} from the exports: names from the VLAN interfaces, networks and gateways from the addresses"""
    r, gws = {}, collections.Counter(d.gw for d in devs if d.gw)
    for d in devs:
        for _v, _s, kv in d.cmd["interface bridge vlan"]:
            if plain(kv.get("comment")).startswith("cfm:bv:"):
                for v in vids(kv.get("vlan-ids")):
                    r.setdefault(v, {"name": "", "net": "", "gw": ""})
        ifs = {}
        for _v, _s, kv in d.cmd["interface vlan"]:
            v, m = plain(kv.get("vlan-id")), re.match(r"cfm:vlan:\d+ (.+)", plain(kv.get("comment")))
            if v.isdigit():
                ifs[plain(kv.get("name"))] = int(v)
                x = r.setdefault(int(v), {"name": "", "net": "", "gw": ""})
                x["name"] = x["name"] or (m.group(1) if m else "")
        for _v, _s, kv in d.cmd["ip address"]:
            c, a = plain(kv.get("comment")), plain(kv.get("address"))
            v = ifs.get(plain(kv.get("interface")))
            if v and "/" in a and re.match(r"cfm:(ip|obip):", c):
                r[v]["net"] = r[v]["net"] or str(ipaddress.ip_interface(a).network)
            m = re.match(r"cfm:vip:(\d+)", c)
            if m and int(m.group(1)) in r:
                r[int(m.group(1))]["gw"] = a.split("/")[0]
    gw = gws.most_common(1)[0][0] if gws else ""
    for x in r.values():
        if gw and not x["gw"] and x["net"] and ipaddress.ip_address(gw) in ipaddress.ip_network(x["net"]):
            x["gw"] = gw
    return r, gw


def build(devs, out, title, stamp, lang, keys=(), base="cfm", user=""):
    """Writes the kit; devices with the most connections come first (that is where to start)"""
    names = {d.name for d in devs}
    links = {d.name: len({str(x[1]) for x in d.st.get("nb") or [] if len(x) > 1 and str(x[1]) in names}) for d in devs}
    devs.sort(key=lambda d: (-links[d.name], d.name.lower()))
    vlans, gw = site_vlans(devs)
    keys = next((d.keys for d in devs if d.keys), []) or keys
    os.makedirs(out, exist_ok=True)
    for d in devs:
        d.text = d.script(gw=gw, keys=keys, stamp=stamp)
        with open(os.path.join(out, d.file + ".rsc"), "w", encoding="utf-8", newline="\n") as f:
            f.write(d.text)
    with open(os.path.join(out, "index.html"), "w", encoding="utf-8") as f:
        f.write(page(devs, vlans, title, stamp, lang, base, user))


# ---------------------------------------------------------------- SFTP

def sftp(dest, port, batch):
    r = subprocess.run(["sftp", "-q", "-b", "-"] + SSHOPT + shlex.split(os.environ.get("SFTP_OPTS", "")) + ["-P", str(port), dest], input=batch, capture_output=True,
                       text=True, timeout=300)
    return r.returncode, "\n".join(x for x in r.stdout.replace("\r", "").split("\n") if not x.startswith("sftp>")), r.stderr.strip()


def fetch(dest, port, base, top):
    """state/ of all devices and the public keys in meta/keys/ -> top/state, top/keys"""
    out = os.path.join(top, "state")
    rc, ls, err = sftp(dest, port, "ls -1 %s/state\n" % base)
    names = [x.rsplit("/", 1)[-1] for x in ls.split()]
    names = [x for x in names if re.match(r"^[a-z0-9][a-z0-9_-]*$", x)]      # directories (files have an extension)
    if rc or not names:
        raise RuntimeError(T("TRK002", dest=dest, b=base, e=err or "-"))
    for n in names:
        os.makedirs(os.path.join(out, n), exist_ok=True)
    os.makedirs(os.path.join(top, "keys"), exist_ok=True)
    sftp(dest, port, "".join("-get %s/state/%s/%s %s/%s/%s\n" % (base, n, f, out, n, f)
                             for n in names for f in ("status.dat", "export.rsc"))
         + "".join("-get %s/meta/keys/%s.pem %s/keys/%s.pem\n" % (base, n, top, n) for n in names))


def to_device(d, user, port, kit):
    """Puts the script next to pre.backup and reads it back; returns the error or "" """
    dest = (user + "@" if user else "") + d.ip
    rc, ls, err = sftp(dest, port, "ls -1\n")
    if rc:
        return err or "sftp %d" % rc
    base = "flash/cfm" if "flash" in ls.split() else "cfm"
    src = os.path.join(kit, d.file + ".rsc")
    with tempfile.TemporaryDirectory() as tmp:
        rc, _o, err = sftp(dest, port, "put %s %s/rescue.rsc\nget %s/rescue.rsc %s/x\n" % (src, base, base, tmp))
        if rc:
            return err or "sftp %d" % rc
        with open(src, "rb") as a, open(os.path.join(tmp, "x"), "rb") as b:
            if a.read() != b.read():
                return T("TRK003")
    d.dir = base
    return ""


def main(argv=None):
    global T
    lang = i18n.tool_lang(i18n.argv_opt("--lang", argv))
    T = i18n.translator(lang)
    ap = argparse.ArgumentParser(description=T("TRK001"))
    ap.add_argument("--manager")
    ap.add_argument("--state")
    ap.add_argument("--out", required=True)
    ap.add_argument("--port", type=int, default=22)
    ap.add_argument("--base", default="cfm")
    ap.add_argument("--to-devices", action="store_true")
    ap.add_argument("--device-user")
    ap.add_argument("--title", default="")
    ap.add_argument("--lang")
    a = ap.parse_args(argv)
    if bool(a.manager) == bool(a.state):
        ap.error(T("TRK004"))
    stamp = datetime.datetime.now().strftime("%Y-%m-%d %H:%M")
    try:
        with tempfile.TemporaryDirectory() as tmp:
            if a.manager:
                fetch(a.manager, a.port, a.base, tmp)
            devs, bad = load(a.state or os.path.join(tmp, "state"))
            keys = pem_keys(os.path.join(a.state, os.pardir, "meta") if a.state else tmp, devs)
    except (RuntimeError, OSError, subprocess.SubprocessError) as ex:
        print(ex, file=sys.stderr)
        return 2
    if not devs:
        print(T("TRK005", d=a.state or a.manager), file=sys.stderr)
        return 2
    title = a.title or T("TRK006")
    muser = a.manager.split("@")[0] if a.manager and "@" in a.manager else ""
    build(devs, a.out, title, stamp, lang, keys, a.base, muser)
    rc = 0
    if not keys and not any(d.keys for d in devs):
        print(T("TRK017"))
        rc = 1
    if a.to_devices:
        user = a.device_user or muser
        for d in devs:
            err = to_device(d, user, a.port, a.out)
            print(T("TRK008", name=d.name, e=err) if err else T("TRK007", name=d.name, f=d.dir + "/rescue.rsc"))
            rc = 1 if err else rc
        build(devs, a.out, title, stamp, lang, keys, a.base, muser)       # now with the path on the devices
    if bad:
        print(T("TRK009", n=", ".join(bad)))
        rc = 1
    print(T("TRK015", n=len(devs), out=os.path.join(a.out, "index.html")))
    return rc


if __name__ == "__main__":
    sys.exit(main())
