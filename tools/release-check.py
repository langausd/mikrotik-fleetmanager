#!/usr/bin/env python3
"""Checks before a push or release whether the public part of the repo contains site data (TODO 106, DG1.5).

Usage: tools/release-check.py [--since <ref>] [--tree-only] [--overlay DIR ...] [--release]

With --release additionally: translations of the docs (tools/doc-sync.py check --release, DG1.7.1). Pending sections
without a notice prevent the release; marked sections are listed for "Known issues" in the notes. Plus the
message tables (tools/i18n.py check) and the catalog docs/<language>/messages.md (tools/i18n.py catalog --check).

The patterns come from the local overlays (site-*/, ignored by Git): MAC addresses, serial numbers, device names
from the inventory, domains, webhook IDs, WireGuard keys, private networks (/24) and the site names themselves
(directory name without "site-"). Checked are
  * all tracked files outside site-* (state in the working directory),
  * the commits since <ref> (default: last tag v*, without a tag the upstream branch, e.g. origin/main): text of the
    commit message and added lines. The script does not check older history (considered uncritical,
    no rewriting).
The output names file or commit, line and kind of the match, never the pattern itself: it may go into a ticket
or a chat. Exit code 1 with matches, 2 without an overlay.

General values do not count as site data: examples (example.*, beispiel.de, 02:00:… and the like), what is in the
template cfm/work/*.rsc and in the lab tools/chr-lab/, factory networks (192.168.88.0/24 and the like) and the entries
in tools/release-check.allow (one value per line, # comment). The exception list and the test with made-up values
(tools/release-check-test.py) are not checked.
"""
import argparse
import collections
import os
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
TEXT = (".rsc", ".md", ".txt", ".csv", ".yaml", ".yml", ".json", ".py", ".sh")

MAC = re.compile(r"(?i)\b(?:[0-9a-f]{2}:){5}[0-9a-f]{2}\b")
NETZ = re.compile(r"\b(10\.\d{1,3}\.\d{1,3}\.|172\.(?:1[6-9]|2\d|3[01])\.\d{1,3}\.|192\.168\.\d{1,3}\.)")
DOMAIN = re.compile(r"(?i)\b(?:[a-z0-9-]+\.)+(?:de|org|net|com|io|eu|info|biz)\b")
SERIAL = re.compile(r'"serial"="([A-Za-z0-9]{8,})"')
INVNAME = re.compile(r'^\s*"([A-Za-z][A-Za-z0-9_-]{3,})"=\{"serial"', re.M)
WEBHOOK = re.compile(r"webhook/([A-Za-z0-9_-]{10,})")
PUBKEY = re.compile(r'"(?:pubkey|psk|key)"="([A-Za-z0-9+/]{40,}=?)"')

# allgemeine Werte (Beispiele, Hersteller, Dienste, Werks-Netze) - nie Standortdaten
ALLGEMEIN = {
    "example.com", "example.org", "example.net", "beispiel.de", "mikrotik.com", "mynetname.net", "ntp.org",
    "pool.ntp.org", "debian.org", "github.com", "githubusercontent.com", "ipify.org", "dedyn.io", "desec.io",
    "openssh.com", "letsencrypt.org", "cloudflare.com", "google.com", "quad9.net", "home-assistant.io",
    "192.168.88.", "192.168.0.", "192.168.1.", "192.168.178.", "10.0.0.", "172.16.0.",
}
# own files: exception list and test (made-up site data)
EIGENE = {"tools/release-check.allow", "tools/release-check-test.py"}
ALLGEMEIN_MAC = re.compile(r"(?i)^(02:00:|00:00:00|ff:ff:ff|01:00:|33:33:|01:80:c2|00:00:5e|aa:bb:cc)")
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import i18n  # noqa: E402
T = i18n.translator(i18n.tool_lang(i18n.argv_opt("--lang")))
# The kinds stay German internally (logic, release-check.allow); translated only in the output
_ART = {'Standortname': 'TRL001', 'MAC': 'TRL002', 'Netz': 'TRL003', 'Domain': 'TRL004', 'Seriennummer': 'TRL005', 'Gerätename': 'TRL006', 'Webhook-ID': 'TRL007', 'Schlüssel': 'TRL008'}


def ART(art):
    return T(_ART[art]) if art in _ART else art


def lesen(p):
    try:
        return p.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return ""


def git(*args):
    # errors="replace": the combined diff of a merge cuts off header lines in the middle of an umlaut
    return subprocess.run(["git", "-C", str(ROOT), *args], capture_output=True, encoding="utf-8",
                          errors="replace").stdout


def allgemein_aus_repo():
    """Values from template and lab are general by definition (otherwise they would not be there)."""
    werte = set()
    quellen = [ROOT / "cfm" / "work" / f for f in git("ls-files", "cfm/work").split() if f.count("/") == 2]
    quellen += [ROOT / f for f in git("ls-files", "tools/chr-lab").split()]
    for p in quellen:
        if p.suffix not in TEXT or not p.is_file():
            continue
        t = lesen(p)
        werte.update(m.lower() for m in NETZ.findall(t))
        werte.update(m.lower() for m in DOMAIN.findall(t))
        werte.update(m.lower() for m in MAC.findall(t))
    erlaubt = ROOT / "tools" / "release-check.allow"
    if erlaubt.is_file():
        for z in lesen(erlaubt).splitlines():
            z = z.split("#", 1)[0].strip()
            if z:
                werte.add(z.lower())
    return werte


def muster(overlays):
    """{Muster (klein): (Art, Overlay)}"""
    frei = ALLGEMEIN | allgemein_aus_repo()
    m = {}

    def neu(wert, art, ov):
        w = wert.lower()
        if w in frei or (art == "MAC" and ALLGEMEIN_MAC.match(w)):
            return
        # Subdomain of a general domain (cdn.mikrotik.com, 0.de.pool.ntp.org, <SN>.sn.mynetname.net)
        if art == "Domain" and any(w.endswith("." + f) for f in frei):
            return
        m.setdefault(w, (art, ov))

    for i, ov in enumerate(overlays, 1):
        name = ov.name[len("site-"):] if ov.name.startswith("site-") else ov.name
        if len(name) >= 3:
            neu(name, "Standortname", f"Overlay {i}")
        for wurzel, _, dateien in os.walk(ov):
            for f in dateien:
                p = pathlib.Path(wurzel, f)
                if not (p.suffix in TEXT or ".rsc." in f or f.startswith("authorized_keys")):
                    continue
                t = lesen(p)
                for x in MAC.findall(t):
                    neu(x, "MAC", f"Overlay {i}")
                for x in NETZ.findall(t):
                    neu(x, "Netz", f"Overlay {i}")
                for x in DOMAIN.findall(t):
                    neu(x, "Domain", f"Overlay {i}")
                for x in SERIAL.findall(t):
                    neu(x, "Seriennummer", f"Overlay {i}")
                for x in INVNAME.findall(t):
                    neu(x, "Gerätename", f"Overlay {i}")
                for x in WEBHOOK.findall(t):
                    neu(x, "Webhook-ID", f"Overlay {i}")
                for x in PUBKEY.findall(t):
                    neu(x, "Schlüssel", f"Overlay {i}")
            # Host files: file name = device name (short ones like sw1 are general)
            if os.path.basename(wurzel) == "hosts":
                for f in dateien:
                    n = f.split(".", 1)[0]
                    if f.endswith(".rsc") and len(n) >= 5 and not re.fullmatch(r"[a-z]+\d*", n.lower()):
                        neu(n, "Gerätename", f"Overlay {i}")
    return m


def suchmuster(m):
    # Names and networks only as a whole word (a site name "qx4" must not match in "0xqx4f")
    teile = []
    for w in sorted(m, key=len, reverse=True):
        e = re.escape(w)
        if m[w][0] == "Netz":
            teile.append(r"(?<![\d.])" + e)
        else:
            teile.append(r"(?<![A-Za-z0-9_])" + e + r"(?![A-Za-z0-9_])")
    return re.compile("|".join(teile), re.I) if teile else None


def pruefe_text(rx, m, text):
    for nr, z in enumerate(text.splitlines(), 1):
        for t in rx.finditer(z):
            yield nr, m[t.group(0).lower()]


def seit_standard():
    tag = git("describe", "--tags", "--abbrev=0", "--match", "v[0-9]*").strip()
    if tag:
        return tag
    up = git("rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{upstream}").strip()
    return up or None


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--since", dest="seit", help=T("TRL009"))
    ap.add_argument("--tree-only", dest="nur_baum", action="store_true", help=T("TRL010"))
    ap.add_argument("--overlay", action="append", type=pathlib.Path, help=T("TRL011"))
    ap.add_argument("--release", action="store_true", help=T("TRL012"))
    ap.add_argument("--lang", help=T("TRL023"))
    a = ap.parse_args()
    if a.release:
        rc = subprocess.run([sys.executable, str(ROOT / "tools" / "doc-sync.py"), "check", "--release"]).returncode
        ki = subprocess.run([sys.executable, str(ROOT / "tools" / "doc-sync.py"), "known-issues"],
                            capture_output=True, text=True).stdout
        if ki:
            print(T("TRL013") + "\n" + ki, end="")
        if rc:
            print(T("TRL014"))
        # Message tables and catalog (DG1.7.2): errors or an outdated catalog prevent the release
        for args in (["check"], ["catalog", "--check"]):
            r = subprocess.run([sys.executable, str(ROOT / "tools" / "i18n.py"), *args], capture_output=True, text=True)
            print(r.stdout.strip().splitlines()[-1] if r.stdout.strip() else r.stderr.strip())
            if r.returncode:
                print(r.stdout + r.stderr, end="")
                rc = 1
        erg = main_standortdaten(a)
        return erg or (1 if rc else 0)
    return main_standortdaten(a)


def main_standortdaten(a):
    overlays = a.overlay or sorted(p for p in ROOT.glob("site-*") if p.is_dir())
    if not overlays:
        print(T("TRL015"), file=sys.stderr)
        return 2
    m = muster(overlays)
    rx = suchmuster(m)
    treffer = collections.Counter()
    zeilen = []
    if rx:
        # also new files that are not committed yet (not ignored): they go out with the next commit
        for f in git("ls-files", "--cached", "--others", "--exclude-standard").split("\n"):
            if not f or f.startswith("site-") or f in EIGENE:
                continue
            p = ROOT / f
            if not p.is_file() or b"\0" in p.read_bytes()[:4096]:
                continue
            for nr, (art, ov) in pruefe_text(rx, m, lesen(p)):
                zeilen.append(f"{f}:{nr}: {ART(art)} ({ov})")
                treffer[art] += 1
        seit = None if a.nur_baum else (a.seit or seit_standard())
        if seit:
            for c in git("rev-list", f"{seit}..HEAD").split():
                kurz = c[:8]
                for nr, (art, ov) in pruefe_text(rx, m, git("log", "-1", "--format=%B", c)):
                    zeilen.append(T("TRL018", c=kurz, n=nr, a=ART(art), o=ov))
                    treffer[art] += 1
                datei = None
                for z in git("show", "--format=", "--unified=0", c, "--", ".", ":!site-*").splitlines():
                    if z.startswith("+++ "):
                        datei = z[6:] if z.startswith("+++ b/") else None
                    elif z.startswith("+") and datei and datei not in EIGENE:
                        for _, (art, ov) in pruefe_text(rx, m, z[1:]):
                            zeilen.append(T("TRL019", c=kurz, d=datei, a=ART(art), o=ov))
                            treffer[art] += 1
    bereich = "" if a.nur_baum or not (a.seit or seit_standard()) else T("TRL016", s=a.seit or seit_standard())
    # Overlays only counted: their names are site names (the output may go into a ticket)
    print(T("TRL017", m=len(m), o=len(overlays), b=bereich))
    for z in zeilen:
        print("  " + z)
    if treffer:
        print(T("TRL020", t=", ".join(f"{n}× {ART(art)}" for art, n in sorted(treffer.items()))))
        print(T("TRL021"))
        return 1
    print(T("TRL022"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
