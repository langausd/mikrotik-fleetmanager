#!/usr/bin/env python3
"""new-site – create a local site (overlay for tools/upload-seed.sh) from the sample data.

Copies the neutral sample data from cfm/work and cfm/meta into a new directory, inserts manager
name, uplink, admin user and mgmtExtra and additionally creates:
  STAND.md               state of the site: current state, log, next steps (what has to be checked and
                         added before use), open points
  bootstrap-manager.rsc  bootstrap/bootstrap-manager.rsc with the head filled in, texts in the language of the site
  lang                   language of the site (de/en, DG1.7.2) for tools/upload-seed.sh; --lang, otherwise CFM_LANG,
                         otherwise the locale (de_* → de, otherwise en)
tools/upload-seed.sh does not upload the first two (nor a file with detailed analyses).

With --from wizard.json (TODO 113, DT2.10) the site is created from the answers of the configuration wizard
(tools/wizard/site-wizard.html) instead of the sample data: the same files as the download of the page, plus
ONBOARDING.md (onboarding plan, DO2.3) and the wizard.json itself. Language and date come from the file; without DIR
the directory is called like the site (site-…) in the current directory. new-site.py shares the generator with the
page through tools/sitewizard.py; tools/wizard/wizard-parity-test.py checks that both create the same.

Usage:
  tools/new-site.py site-lab
  tools/new-site.py site-lab --lang en --name cm-lab --uplink ether2 --user netadmin --mgmt-extra 192.168.10.100/32
  tools/new-site.py --from ~/Downloads/site-lab/wizard.json [site-lab]
Git ignores the directories site/ and site-*/ in the repo.
"""
import argparse
import datetime
import json
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WORK = os.path.join(ROOT, "cfm", "work")
sys.path.insert(0, os.path.join(ROOT, "tools"))
import i18n  # noqa: E402
import sitewizard  # noqa: E402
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
    ap.add_argument("ziel", metavar="DIR", nargs="?", help=t("TNS003"))
    ap.add_argument("--from", dest="src", metavar="wizard.json", help=t("TNS024"))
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
    if a.src:
        return from_wizard(a)
    if not a.ziel:
        ap.error(t("TNS025"))
    lang = i18n.tool_lang(a.lang)
    t = i18n.translator(lang)

    ziel = os.path.abspath(a.ziel)
    if os.path.exists(ziel) and os.listdir(ziel) and not a.force:
        sys.exit(t("TNS011", d=a.ziel))
    for n in a.mgmt_extra:
        if not re.fullmatch(r"\d{1,3}(\.\d{1,3}){3}(/\d{1,2})?", n):
            sys.exit(t("TNS012", n=n))

    # Read the sample data
    g = read(os.path.join(WORK, "global.rsc"))
    inv = read(os.path.join(ROOT, "cfm", "meta", "inventory.rsc"))
    mv = find(r'"mgmtVlan"=(\d+);', g, "mgmtVlan")
    ip = find(r'"managers"=\{"([\d.]+)"', g, "managers")
    old = find(r'^\s*"([^"]+)"=\{[^}]*"ip"="' + re.escape(ip) + '"', inv, t("TNS018"))
    role = find(r'^\s*"' + re.escape(old) + r'"=\{[^}]*"role"="([^"]+)"', inv, t("TNS019"))
    user = find(r'"users"=\{"([^"]+)"=', g, "users")
    vl = read(os.path.join(WORK, "vlans.rsc"))
    ventry = find(r'^\s*"' + mv + r'"=\{([^}]*)\}', vl, t("TNS020", v=mv))
    gwhost = re.search(r'"gw"=(\d+)', ventry)
    gw = ".".join(ip.split(".")[:3] + [gwhost.group(1) if gwhost else "1"])
    name = a.name or old
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_-]*", name):
        sys.exit(t("TNS013", n=name))

    # Copy the data, with the comments in the language of the site (DG1.7.4)
    os.makedirs(ziel, exist_ok=True)
    for f in list(DATA) + ["hosts/" + h for h in sorted(os.listdir(os.path.join(WORK, "hosts"))) if h.endswith(".rsc")]:
        write(os.path.join(ziel, f), i18n.lang_lines(read(os.path.join(WORK, f)), lang))
    write(os.path.join(ziel, "meta", "inventory.rsc"), i18n.lang_lines(inv, lang))
    # Language of the site: upload-seed.sh reads it from this file (does not upload it)
    write(os.path.join(ziel, "lang"), lang + "\n")

    # Name of the manager: inventory key, host file, references in the data
    if name != old:
        # File name in lower case (TODO 103), inventory and identity keep the spelling
        os.replace(os.path.join(ziel, "hosts", old + ".rsc"), os.path.join(ziel, "hosts", name.lower() + ".rsc"))
        word = re.compile(r"(?<![A-Za-z0-9_-])" + re.escape(old) + r"(?![A-Za-z0-9_-])")
        for d, _, fs in os.walk(ziel):
            for f in fs:
                if f.endswith(".rsc"):
                    p = os.path.join(d, f)
                    write(p, word.sub(name, read(p)))
    # Host file of the manager: only the uplink as a trunk (ports that do not exist would make the apply fail)
    hp = os.path.join(ziel, "hosts", name.lower() + ".rsc")
    write(hp, sub1(read(hp), r'"ports"=\{[^}]*\}', f'"ports"={{"{a.uplink}"="trunk"}}', t("TNS021")))
    # global.rsc: Admin-User, mgmtExtra
    gp = os.path.join(ziel, "global.rsc")
    s = read(gp)
    if a.user:
        s = sub1(s, r'"users"=\{"[^"]+"=', f'"users"={{"{a.user}"=', "users")
        user = a.user
    if a.mgmt_extra:
        s = sub1(s, r'"mgmtExtra"=\{[^}]*\}', '"mgmtExtra"={' + ";".join(f'"{n}"' for n in a.mgmt_extra) + "}", "mgmtExtra")
    # Syslog off: the lab sample sends to the manager, but RouterOS does not accept syslog
    s = sub1(s, r'"syslog"="[^"]*"', '"syslog"=""', "syslog")
    write(gp, s)

    # bootstrap-manager.rsc with the head filled in. Insert the texts in the language of the site (the source only has
    # markers, DG1.7.2)
    b = i18n.expand_lang(read(os.path.join(ROOT, "bootstrap", "bootstrap-manager.rsc")), lang, "rsc")
    for key, val in (("myname", f'"{name}"'), ("ip", f'"{ip}/24"'), ("uplink", f'"{a.uplink}"'), ("mv", mv),
                     ("gw", f'"{gw}"'), ("role", f'"{role}"')):
        b = sub1(b, r'^(:local ' + key + r' )(?:"[^"]*"|\d+)', r"\g<1>" + val.replace("\\", "\\\\"), t("TNS022", k=key))
    heute = datetime.date.today().isoformat()
    write(os.path.join(ziel, "bootstrap-manager.rsc"),
          t("TNS014", s=os.path.basename(ziel), d=heute) + "\n" + b)

    # State of the site: current state, log (latest first), next steps, open points
    geraete = re.findall(r'^\s*"([^"]+)"=\{', read(os.path.join(ziel, "meta", "inventory.rsc")), re.M)
    extra = ", ".join(a.mgmt_extra) if a.mgmt_extra else t("TNS015")
    rel = os.path.relpath(ziel, ROOT) if ziel.startswith(ROOT + os.sep) else ziel
    with open(os.path.join(ROOT, "tools", "templates", f"STAND.{lang}.md"), encoding="utf-8") as fh:
        stand = fh.read()
    write(os.path.join(ziel, "STAND.md"), stand.format(
        site=os.path.basename(ziel), today=heute, mv=mv, net=".".join(ip.split(".")[:3]), gw=gw, name=name, ip=ip,
        uplink=a.uplink, role=role, user=user, extra=extra, devices=", ".join(geraete), rel=rel,
        name_lower=name.lower(), bst025=i18n.text("BST025", lang), origin=t("TNS023")))


    # Checks and notes
    rc = subprocess.run([sys.executable, os.path.join(ROOT, "tools", "rsc-check.py"), ziel])
    if ziel.startswith(ROOT + os.sep):
        ign = subprocess.run(["git", "-C", ROOT, "check-ignore", "-q", ziel]).returncode == 0
        if not ign:
            print(t("TNS016", r=rel), file=sys.stderr)
    print(t("TNS017", r=rel, n=len(geraete), r2=rel))
    return rc.returncode


def from_wizard(a):
    """Create a site from a wizard.json (configuration wizard) - the same files as the HTML page."""
    global t
    try:
        with open(a.src, encoding="utf-8") as fh:
            w = sitewizard.normalize(json.load(fh))
    except (OSError, ValueError) as ex:
        sys.exit(t("TNS026", f=a.src, e=ex))
    if w["lang"] in i18n.langs():
        t = i18n.translator(w["lang"])
    if not w["date"]:
        w["date"] = datetime.date.today().isoformat()
    errs = sitewizard.validate(w)
    if errs:
        tw = i18n.translator(w["lang"] if w["lang"] in i18n.langs() else i18n.tool_lang(a.lang))
        for mid, kw in errs:
            print("new-site: " + tw(mid, **kw), file=sys.stderr)
        return 2
    ziel = os.path.abspath(a.ziel or w["site"])
    if os.path.exists(ziel) and os.listdir(ziel) and not a.force:
        sys.exit(t("TNS011", d=a.ziel or w["site"]))
    files = sitewizard.generate(w, sitewizard.templates(ROOT))
    for rel, text in files.items():
        write(os.path.join(ziel, rel), text)
    for mid, kw in sitewizard.warnings(w):
        print("new-site: " + t(mid, **kw).lstrip("- []").replace("**", ""), file=sys.stderr)
    rc = subprocess.run([sys.executable, os.path.join(ROOT, "tools", "rsc-check.py"), ziel])
    rel = os.path.relpath(ziel, ROOT) if ziel.startswith(ROOT + os.sep) else ziel
    if ziel.startswith(ROOT + os.sep):
        if subprocess.run(["git", "-C", ROOT, "check-ignore", "-q", ziel]).returncode != 0:
            print(t("TNS016", r=rel), file=sys.stderr)
    print(t("TNS027", r=rel, n=len(sitewizard.cfm_devices(w)), r2=rel))
    return rc.returncode


if __name__ == "__main__":
    sys.exit(main())
