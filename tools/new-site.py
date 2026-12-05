#!/usr/bin/env python3
"""new-site – eine lokale Site (Overlay für tools/upload-seed.sh) aus den Beispieldaten anlegen.

Kopiert die neutralen Beispieldaten aus cfm/work und cfm/meta in ein neues Verzeichnis, setzt
Manager-Name, Uplink, Admin-User und mgmtExtra ein und legt dazu an:
  STAND.md               Stand der Site: aktueller Stand, Logbuch, nächste Schritte (was vor dem
                         Einsatz zu prüfen und zu ergänzen ist), offene Punkte
  bootstrap-manager.rsc  bootstrap/bootstrap-manager.rsc mit ausgefülltem Kopf, Texte in der Sprache der Site
  lang                   Sprache der Site (de/en, DG1.7.2) für tools/upload-seed.sh; --lang, sonst CFM_LANG,
                         sonst die Locale (de_* → de, sonst en)
Beide lädt tools/upload-seed.sh nicht mit hoch (ebenso eine BEFUNDE.md für ausführliche Analysen).

Aufruf:
  tools/new-site.py site-lab
  tools/new-site.py site-lab --lang en --name cm-lab --uplink ether2 --user netadmin --mgmt-extra 192.168.10.100/32
Verzeichnisse site/ und site-*/ im Repo ignoriert Git.
"""
import argparse
import datetime
import os
import re
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WORK = os.path.join(ROOT, "cfm", "work")
sys.path.insert(0, os.path.join(ROOT, "tools"))
import i18n  # noqa: E402
# output language until the site language is known (DG1.7.2): --lang, CFM_LANG, locale
t = i18n.translator(i18n.tool_lang(i18n.argv_opt("--lang")))
DATA = ["global.rsc", "vlans.rsc", "profiles.rsc", "wifi.rsc", "wireguard.rsc", "leases.rsc", "mlag.rsc", "dns.rsc"]


def read(p):
    with open(p, encoding="utf-8") as fh:
        return fh.read()


def write(p, s):
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w", encoding="utf-8") as fh:
        fh.write(s)


def sub1(s, pattern, repl, what):
    s2, n = re.subn(pattern, repl, s, count=1, flags=re.M)
    if n != 1:
        sys.exit(t("TNS001", w=what))
    return s2


def find(pattern, s, what):
    m = re.search(pattern, s, re.M)
    if not m:
        sys.exit(t("TNS001", w=what))
    return m.group(1)


def main(argv=None):
    global t
    ap = argparse.ArgumentParser(description=t("TNS002"))
    ap.add_argument("ziel", metavar="DIR", help=t("TNS003"))
    ap.add_argument("--name", help=t("TNS004"))
    ap.add_argument("--uplink", default="ether1", help=t("TNS005"))
    ap.add_argument("--user", help=t("TNS006"))
    ap.add_argument("--mgmt-extra", action="append", default=[], metavar="CIDR",
                    help=t("TNS007"))
    ap.add_argument("--force", action="store_true", help=t("TNS008"))
    ap.add_argument("--lang", help=t("TNS009", ls=", ".join(i18n.langs())))
    a = ap.parse_args(argv)
    if a.lang and a.lang not in i18n.langs():
        sys.exit(t("TNS010", l=a.lang, ls=", ".join(i18n.langs())))
    lang = i18n.tool_lang(a.lang)
    t = i18n.translator(lang)

    ziel = os.path.abspath(a.ziel)
    if os.path.exists(ziel) and os.listdir(ziel) and not a.force:
        sys.exit(t("TNS011", d=a.ziel))
    for n in a.mgmt_extra:
        if not re.fullmatch(r"\d{1,3}(\.\d{1,3}){3}(/\d{1,2})?", n):
            sys.exit(t("TNS012", n=n))

    # Beispieldaten lesen
    g = read(os.path.join(WORK, "global.rsc"))
    inv = read(os.path.join(ROOT, "cfm", "meta", "inventory.rsc"))
    mv = find(r'"mgmtVlan"=(\d+);', g, "mgmtVlan")
    ip = find(r'"managers"=\{"([\d.]+)"', g, "managers")
    old = find(r'^\s*"([^"]+)"=\{[^}]*"ip"="' + re.escape(ip) + '"', inv, "Manager im Inventar")
    role = find(r'^\s*"' + re.escape(old) + r'"=\{[^}]*"role"="([^"]+)"', inv, "Rolle des Managers")
    user = find(r'"users"=\{"([^"]+)"=', g, "users")
    vl = read(os.path.join(WORK, "vlans.rsc"))
    ventry = find(r'^\s*"' + mv + r'"=\{([^}]*)\}', vl, f"VLAN {mv} in vlans.rsc")
    gwhost = re.search(r'"gw"=(\d+)', ventry)
    gw = ".".join(ip.split(".")[:3] + [gwhost.group(1) if gwhost else "1"])
    name = a.name or old
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_-]*", name):
        sys.exit(t("TNS013", n=name))

    # Daten kopieren
    os.makedirs(ziel, exist_ok=True)
    for f in DATA:
        shutil.copy(os.path.join(WORK, f), os.path.join(ziel, f))
    shutil.copytree(os.path.join(WORK, "hosts"), os.path.join(ziel, "hosts"), dirs_exist_ok=True)
    write(os.path.join(ziel, "meta", "inventory.rsc"), inv)
    # Sprache der Site: upload-seed.sh liest sie aus dieser Datei (lädt sie nicht hoch)
    write(os.path.join(ziel, "lang"), lang + "\n")

    # Manager-Name: Inventar-Schlüssel, Hostfile, Verweise in den Daten
    if name != old:
        # Dateiname klein (TODO 103), Inventar und Identity behalten die Schreibweise
        os.replace(os.path.join(ziel, "hosts", old + ".rsc"), os.path.join(ziel, "hosts", name.lower() + ".rsc"))
        word = re.compile(r"(?<![A-Za-z0-9_-])" + re.escape(old) + r"(?![A-Za-z0-9_-])")
        for d, _, fs in os.walk(ziel):
            for f in fs:
                if f.endswith(".rsc"):
                    p = os.path.join(d, f)
                    write(p, word.sub(name, read(p)))
    # Manager-Hostfile: nur der Uplink als Trunk (Ports, die es nicht gibt, ließen den Apply scheitern)
    hp = os.path.join(ziel, "hosts", name.lower() + ".rsc")
    write(hp, sub1(read(hp), r'"ports"=\{[^}]*\}', f'"ports"={{"{a.uplink}"="trunk"}}', "ports im Manager-Hostfile"))
    # global.rsc: Admin-User, mgmtExtra
    gp = os.path.join(ziel, "global.rsc")
    s = read(gp)
    if a.user:
        s = sub1(s, r'"users"=\{"[^"]+"=', f'"users"={{"{a.user}"=', "users")
        user = a.user
    if a.mgmt_extra:
        s = sub1(s, r'"mgmtExtra"=\{[^}]*\}', '"mgmtExtra"={' + ";".join(f'"{n}"' for n in a.mgmt_extra) + "}", "mgmtExtra")
    # Syslog aus: das Labor-Muster schickt an den Manager, RouterOS nimmt aber keinen Syslog entgegen
    s = sub1(s, r'"syslog"="[^"]*"', '"syslog"=""', "syslog")
    write(gp, s)

    # bootstrap-manager.rsc mit ausgefülltem Kopf
    # Texte in der Sprache der Site einsetzen (die Quelle trägt nur Marker, DG1.7.2)
    b = i18n.expand_lang(read(os.path.join(ROOT, "bootstrap", "bootstrap-manager.rsc")), lang, "rsc")
    for key, val in (("myname", f'"{name}"'), ("ip", f'"{ip}/24"'), ("uplink", f'"{a.uplink}"'), ("mv", mv),
                     ("gw", f'"{gw}"'), ("role", f'"{role}"')):
        b = sub1(b, r'^(:local ' + key + r' )(?:"[^"]*"|\d+)', r"\g<1>" + val.replace("\\", "\\\\"), f"{key} im Bootstrap-Kopf")
    heute = datetime.date.today().isoformat()
    write(os.path.join(ziel, "bootstrap-manager.rsc"),
          t("TNS014", s=os.path.basename(ziel), d=heute) + "\n" + b)

    # Stand der Site: aktueller Stand, Logbuch (neueste oben), nächste Schritte, offene Punkte
    geraete = re.findall(r'^\s*"([^"]+)"=\{', read(os.path.join(ziel, "meta", "inventory.rsc")), re.M)
    extra = ", ".join(a.mgmt_extra) if a.mgmt_extra else t("TNS015")
    rel = os.path.relpath(ziel, ROOT) if ziel.startswith(ROOT + os.sep) else ziel
    with open(os.path.join(ROOT, "tools", "templates", f"STAND.{lang}.md"), encoding="utf-8") as fh:
        stand = fh.read()
    write(os.path.join(ziel, "STAND.md"), stand.format(
        site=os.path.basename(ziel), today=heute, mv=mv, net=".".join(ip.split(".")[:3]), gw=gw, name=name, ip=ip,
        uplink=a.uplink, role=role, user=user, extra=extra, devices=", ".join(geraete), rel=rel,
        name_lower=name.lower(), bst025=i18n.text("BST025", lang)))


    # Prüfen und Hinweise
    rc = subprocess.run([sys.executable, os.path.join(ROOT, "tools", "rsc-check.py"), ziel])
    if ziel.startswith(ROOT + os.sep):
        ign = subprocess.run(["git", "-C", ROOT, "check-ignore", "-q", ziel]).returncode == 0
        if not ign:
            print(t("TNS016", r=rel), file=sys.stderr)
    print(t("TNS017", r=rel, n=len(geraete), r2=rel))
    return rc.returncode


if __name__ == "__main__":
    sys.exit(main())
