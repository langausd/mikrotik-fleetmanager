#!/usr/bin/env python3
"""cfm-lease-pve – Gäste eines Proxmox-Hosts als feste Lease in cfm eintragen (TODO 102, DN1.3).

Läuft auf dem PVE-Host als root. Für jeden Gast (VM oder Container) mit dem Tag aus TAG (Standard "cfm") liest es
Name, MAC und VLAN von net0 und ruft am Primary-Manager das Skript cfm-lease auf (User cfm-lease per SSH-Key,
global.rsc lease). Der Manager wählt die Adresse (erste freie außerhalb des DHCP-Pools), schreibt leases.rsc und gibt
ein Release heraus. Ist die Lease schon da (gleicher Name, VLAN und MAC), ändert er nichts.

Aufruf:
  cfm-lease-pve.py sweep              alle Gäste mit dem Tag (systemd-Timer cfm-lease-pve.timer); Leases gelöschter
                                      Gäste (im ganzen Cluster weg) entfernt es wieder (del mit MAC, DEL_GONE=no: aus)
  cfm-lease-pve.py hook               für var_post_install der Proxmox Community Scripts (Umgebung CTID, HN):
                                      setzt beim neuen Container den Tag und trägt ihn sofort ein
  cfm-lease-pve.py add <vmid>         einen Gast eintragen (auch ohne Tag)
  cfm-lease-pve.py sweep --probe      nur zeigen, was es täte (ruft den Manager nicht auf)
Konfiguration: /etc/cfm-lease-pve.conf (Shell-Format KEY=wert, siehe cfm-lease-pve.conf.example), Pfad per
CFM_LEASE_CONF. Exit-Code: 0 = alles eingetragen oder schon da, 1 = mindestens ein Fehler, 2 = Bedienfehler.

Der Name der Lease ist der VM-Name bzw. der Hostname des Containers, als DNS-Label (Buchstaben, Ziffern, "-",
höchstens 63 Zeichen). VLAN: tag= von net0, sonst VLAN_MAP (Bridge=VLAN) bzw. DEFAULT_VLAN. Container mit fester
IPv4 in net0 (ip=<Adresse>) werden übersprungen: Sie fragen nicht per DHCP.
"""
import json
import os
import re
import shlex
import socket
import subprocess
import sys

# --- cfm-i18n: erzeugt von tools/i18n.py embed aus cfm/i18n/*.tsv, nicht von Hand ändern ---
_I18N = {
    'de': {
        'TLP001': 'Fehler: pvesh {k}: {e}',
        'TLP002': 'Fehler: pvesh /cluster/resources: {e} - gelöschte Gäste nicht geprüft',
        'TLP003': '{v}: gelöscht, Lease {n} gehört jetzt einem anderen Gast - bleibt',
        'TLP004': '{v}: gelöscht, würde entfernen: {a}',
        'TLP005': 'kein net0',
        'TLP006': 'feste Adresse {a} in net0',
        'TLP007': 'kein Name',
        'TLP008': 'keine MAC in net0',
        'TLP009': 'kein VLAN (tag= in net0, VLAN_MAP oder DEFAULT_VLAN)',
        'TLP010': 'MANAGER fehlt in {c}',
        'TLP011': '{v}: übersprungen ({w})',
        'TLP012': '{v}: würde eintragen: {a}',
        'TLP013': '{v}: keine Antwort vom Manager',
        'TLP014': 'Fehler: {e}',
        'TLP015': 'hook: CTID fehlt (var_post_install der Community Scripts)',
        'TLP016': 'Gast {v} nicht auf diesem Knoten',
        'TLP017': 'cfm-lease-pve.py sweep|hook|add <vmid> [--probe] [--force] – Leases der Proxmox-Gäste beim cfm-Manager eintragen; Hilfe im Kopf der Datei und in tools/pve/README.md',
        'TLP018': '{v}: Antwort gehört zu einem anderen Aufruf (zwei Aufrufe gleichzeitig), nächster Lauf versucht es wieder',
    },
    'en': {
        'TLP001': 'error: pvesh {k}: {e}',
        'TLP002': 'error: pvesh /cluster/resources: {e} - deleted guests not checked',
        'TLP003': '{v}: deleted, lease {n} now belongs to another guest - stays',
        'TLP004': '{v}: deleted, would remove: {a}',
        'TLP005': 'no net0',
        'TLP006': 'static address {a} in net0',
        'TLP007': 'no name',
        'TLP008': 'no MAC in net0',
        'TLP009': 'no VLAN (tag= in net0, VLAN_MAP or DEFAULT_VLAN)',
        'TLP010': 'MANAGER missing in {c}',
        'TLP011': '{v}: skipped ({w})',
        'TLP012': '{v}: would add: {a}',
        'TLP013': '{v}: no answer from the manager',
        'TLP014': 'error: {e}',
        'TLP015': 'hook: CTID missing (var_post_install of the community scripts)',
        'TLP016': 'guest {v} not on this node',
        'TLP017': 'cfm-lease-pve.py sweep|hook|add <vmid> [--probe] [--force] – register leases of the Proxmox guests with the cfm manager; help in the head of the file and in tools/pve/README.md',
        'TLP018': '{v}: answer belongs to another call (two calls at the same time), the next run tries again',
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

CONF = os.environ.get("CFM_LEASE_CONF", "/etc/cfm-lease-pve.conf")
DEFAULTS = {"MANAGER": "", "PORT": "22", "KEY": "/etc/cfm-lease-pve/id_ed25519", "KNOWN_HOSTS": "/etc/cfm-lease-pve/known_hosts",
            "TAG": "cfm", "DEFAULT_VLAN": "", "VLAN_MAP": "", "ACME": "no", "STATE": "/var/lib/cfm-lease-pve",
            "NODE": "", "DEL_GONE": "yes"}


def load_conf(path=CONF):
    c = dict(DEFAULTS)
    if os.path.exists(path):
        with open(path) as f:
            for line in f:
                line = line.strip()
                if not line or line.startswith("#") or "=" not in line:
                    continue
                k, v = line.split("=", 1)
                v = " ".join(shlex.split(v)) if v.strip() else ""
                c[k.strip()] = v
    return c


def run(cmd, inp=None):
    p = subprocess.run(cmd, input=inp, capture_output=True, text=True)
    return p.returncode, p.stdout, p.stderr


def parse_kv(s):
    """'virtio=02:00:00:..,bridge=vmbr0,tag=30' -> dict (das erste Feld ohne = wird 'model')."""
    d = {}
    for part in s.split(","):
        if "=" in part:
            k, v = part.split("=", 1)
            d[k.strip()] = v.strip()
    return d


def parse_config(text):
    """Ausgabe von 'qm config' / 'pct config' -> dict."""
    d = {}
    for line in text.splitlines():
        if ":" in line and not line.startswith("#"):
            k, v = line.split(":", 1)
            d[k.strip()] = v.strip()
    return d


MODELS = ("virtio", "e1000", "e1000e", "rtl8139", "vmxnet3", "ne2k_pci", "pcnet", "i82551", "i82557b", "i82559er")


def guest_net(kind, cfg):
    """-> (mac, bridge, tag, static_ip) aus net0."""
    n = parse_kv(cfg.get("net0", ""))
    mac = ""
    if kind == "lxc":
        mac = n.get("hwaddr", "")
    else:
        for m in MODELS:
            if m in n:
                mac = n[m]
                break
        mac = mac or n.get("macaddr", "")
    ip = n.get("ip", "") if kind == "lxc" else ""
    static = ip if ip and ip not in ("dhcp", "manual") else ""
    return mac.upper(), n.get("bridge", ""), n.get("tag", ""), static


def lease_name(s):
    s = re.sub(r"[^A-Za-z0-9-]+", "-", s or "").strip("-")
    s = re.sub(r"-{2,}", "-", s)[:63].strip("-")
    return s


def guest_tags(cfg):
    return [t for t in re.split(r"[;, ]+", cfg.get("tags", "")) if t]


def vlan_for(c, bridge, tag):
    if tag:
        return tag
    for pair in c.get("VLAN_MAP", "").split():
        if "=" in pair:
            b, v = pair.split("=", 1)
            if b == bridge:
                return v
    return c.get("DEFAULT_VLAN", "")


def node_name(c):
    return c.get("NODE") or socket.gethostname().split(".")[0]


def list_guests(c):
    """-> [(kind, vmid)] dieses Knotens."""
    out = []
    for kind in ("qemu", "lxc"):
        rc, so, se = run(["pvesh", "get", "/nodes/%s/%s" % (node_name(c), kind), "--output-format", "json"])
        if rc != 0:
            print(T("TLP001", k=kind, e=se.strip()), file=sys.stderr)
            continue
        for g in json.loads(so or "[]"):
            out.append(("lxc" if kind == "lxc" else "qemu", str(g.get("vmid"))))
    return sorted(out, key=lambda x: int(x[1]))


def cluster_vmids():
    """-> Menge aller VMIDs im Cluster (alle Knoten) oder None, wenn pvesh scheitert oder keine nennt (dann nichts
    entfernen)."""
    rc, so, se = run(["pvesh", "get", "/cluster/resources", "--type", "vm", "--output-format", "json"])
    if rc != 0:
        print(T("TLP002", e=se.strip()), file=sys.stderr)
        return None
    try:
        # leere Liste = Cluster-Dienst noch nicht so weit, sonst fielen alle Leases weg
        return {str(g.get("vmid")) for g in json.loads(so or "[]") if g.get("vmid") is not None} or None
    except ValueError:
        return None


def done_args(text):
    """'add name=x vlan=30 mac=AA:..' -> {name, vlan, mac, ...}"""
    return dict(t.split("=", 1) for t in text.split()[1:] if "=" in t)


def sweep_gone(c, probe=False):
    """Leases von Gästen, die es im Cluster nicht mehr gibt, entfernen (TODO 102). Eingetragen hat sie dieses
    Werkzeug (STATE/<vmid>.done). Gleicher Name bei einem noch vorhandenen Gast: nur den Zustand vergessen.
    del mit mac= - der Manager entfernt nur, wenn die Lease noch diese MAC hat."""
    if c.get("DEL_GONE", "yes") != "yes" or not os.path.isdir(c["STATE"]):
        return True
    alle = cluster_vmids()
    if alle is None:
        return True
    done = {}
    for fn in sorted(os.listdir(c["STATE"])):
        if fn.endswith(".done") and fn[:-5].isdigit():
            with open(os.path.join(c["STATE"], fn)) as f:
                done[fn[:-5]] = done_args(f.read().strip())
    ok = True
    for vmid, a in sorted(done.items(), key=lambda x: int(x[0])):
        if vmid in alle or not a.get("name"):
            continue
        sf = state_file(c, vmid)
        if any(v != vmid and o.get("name") == a["name"] and v in alle for v, o in done.items()):
            print(T("TLP003", v=vmid, n=a["name"]))
            if not probe:
                os.remove(sf)
            continue
        args = "del name=%s" % a["name"] + (" mac=%s" % a["mac"] if a.get("mac") else "")
        if probe:
            print(T("TLP004", v=vmid, a=args))
            continue
        good, lines = remote(c, args)
        for l in lines:
            if l.startswith(SHOW):
                print("%s: %s" % (vmid, l))
        n = re.escape(a["name"])
        gibts_nicht = any(re.search(GONE % (n, n), l) for l in lines)
        if good or gibts_nicht:
            os.remove(sf)
        else:
            ok = False
    return ok


def guest_config(kind, vmid):
    rc, so, se = run(["pct" if kind == "lxc" else "qm", "config", vmid])
    if rc != 0:
        raise RuntimeError("%s config %s: %s" % ("pct" if kind == "lxc" else "qm", vmid, se.strip()))
    return parse_config(so)


def plan_guest(c, kind, vmid, cfg):
    """-> (args, grund): args = Text für $cfmLeaseArg oder None, grund = warum nicht."""
    mac, bridge, tag, static = guest_net(kind, cfg)
    name = lease_name(cfg.get("hostname") if kind == "lxc" else cfg.get("name"))
    if not cfg.get("net0"):
        return None, T("TLP005")
    if static:
        return None, T("TLP006", a=static)
    if not name:
        return None, T("TLP007")
    if not re.match(r"^([0-9A-F]{2}:){5}[0-9A-F]{2}$", mac):
        return None, T("TLP008")
    vlan = vlan_for(c, bridge, tag)
    if not re.match(r"^[0-9]+$", vlan or ""):
        return None, T("TLP009")
    a = "add name=%s vlan=%s mac=%s" % (name, vlan, mac)
    if c.get("ACME") == "yes":
        a += " acme=yes"
    return a, ""


# Zeilen des Managers (mgr-lease.rsc): Schlüsselwörter englisch, Warnungen und Hinweise in der Sprache des Builds
SHOW = ("LEASE", "RELEASE", "RESULT", "Warning", "Warnung", "Note", "Hinweis")
# Lease am Manager schon weg (LEA024 de/en; die Zeile RESULT trägt keine Meldungs-ID)
GONE = r"(Lease %s gibt es nicht|lease %s does not exist)"


def state_file(c, vmid):
    return os.path.join(c["STATE"], "%s.done" % vmid)


def remote(c, args):
    """cfm-lease am Manager aufrufen -> (ok, Ausgabezeilen)."""
    if not c.get("MANAGER"):
        return False, [T("TLP010", c=CONF)]
    cmd = ":global cfmLeaseArg \"%s\"; /system script run cfm-lease" % args
    ssh = ["ssh", "-p", c["PORT"], "-i", c["KEY"], "-o", "BatchMode=yes", "-o", "ConnectTimeout=10",
           "-o", "StrictHostKeyChecking=accept-new", "-o", "UserKnownHostsFile=%s" % c["KNOWN_HOSTS"], c["MANAGER"], cmd]
    rc, so, se = run(ssh)
    lines = [l.rstrip("\r") for l in (so + se).splitlines() if l.strip()]
    ok = any(l.startswith("RESULT ok") for l in lines)
    # Zwei Aufrufe zugleich teilen sich am Manager die Übergabe (cfmLeaseArg): Antwort nur gelten lassen, wenn
    # sie den angefragten Namen trägt
    m = re.search(r"\bname=(\S+)", args)
    if ok and m and not any(l.startswith("LEASE ") and re.search(r"\bname=%s(\s|$)" % re.escape(m.group(1)), l)
                            for l in lines):
        ok = False
        lines.append("RESULT error: " + T("TLP018", v=m.group(1)))
    return ok, lines


def do_guest(c, kind, vmid, cfg, probe=False, force=False):
    args, why = plan_guest(c, kind, vmid, cfg)
    if not args:
        print(T("TLP011", v=vmid, w=why))
        return True
    sf = state_file(c, vmid)
    if not force and os.path.exists(sf) and open(sf).read().strip() == args:
        return True
    if probe:
        print(T("TLP012", v=vmid, a=args))
        return True
    ok, lines = remote(c, args)
    for l in lines:
        if l.startswith(SHOW + ("CNAME",)):
            print("%s: %s" % (vmid, l))
    if ok:
        os.makedirs(c["STATE"], exist_ok=True)
        with open(sf, "w") as f:
            f.write(args + "\n")
    elif not lines:
        print(T("TLP013", v=vmid))
    return ok


def main(argv=None):
    argv = list(sys.argv[1:] if argv is None else argv)
    probe = "--probe" in argv
    force = "--force" in argv
    argv = [a for a in argv if a not in ("--probe", "--force")]
    if not argv or argv[0] not in ("sweep", "hook", "add"):
        print(__doc__.split("Konfiguration:")[0] if LANG == "de" else T("TLP017"), file=sys.stderr)
        return 2
    c = load_conf()
    set_lang(c.get("CFM_LANG"))  # Sprache auch in der Konfiguration (0.9.1)
    ok = True
    if argv[0] == "sweep":
        for kind, vmid in list_guests(c):
            try:
                cfg = guest_config(kind, vmid)
            except RuntimeError as e:
                print(T("TLP014", e=e), file=sys.stderr)
                ok = False
                continue
            if c["TAG"] in guest_tags(cfg):
                ok = do_guest(c, kind, vmid, cfg, probe, force) and ok
        ok = sweep_gone(c, probe) and ok
    elif argv[0] == "hook":
        vmid = os.environ.get("CTID", "")
        if not re.match(r"^[0-9]+$", vmid):
            print(T("TLP015"), file=sys.stderr)
            return 2
        cfg = guest_config("lxc", vmid)
        tags = guest_tags(cfg)
        if c["TAG"] not in tags and not probe:
            run(["pct", "set", vmid, "--tags", ";".join(tags + [c["TAG"]])])
        ok = do_guest(c, "lxc", vmid, cfg, probe, force)
    else:
        if len(argv) < 2 or not re.match(r"^[0-9]+$", argv[1]):
            print("add <vmid>", file=sys.stderr)
            return 2
        vmid = argv[1]
        kind = next((k for k, v in list_guests(c) if v == vmid), None)
        if not kind:
            print(T("TLP016", v=vmid), file=sys.stderr)
            return 2
        ok = do_guest(c, kind, vmid, guest_config(kind, vmid), probe, force)
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
