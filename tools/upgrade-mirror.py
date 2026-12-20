#!/usr/bin/env python3
"""Befristeter Spiegel für das eingebaute RouterOS-Update (TODO 38, DV1.5).

Geräte ohne Internet aktualisieren sich mit `$cfmUpgrade ver=<x.y.z> host=… via=mirror mirror=<IP>`:
Der Agent leitet upgrade.mikrotik.com per statischem DNS-Eintrag auf diesen Rechner um, stellt das
eingebaute Update auf HTTP und ruft /system/package/update/install auf. Das kommt auch mit 16 MB
Flash zurecht (RouterOS lädt dann in den RAM).

Der Spiegel liefert NEWESTa7.<Kanal> mit der festen Version (ein Update kann nur auf die angebotene
Version gehen) und holt alles andere (CHANGELOG, Pakete, packages.csv) bei Bedarf von
https://upgrade.mikrotik.com in den Zwischenspeicher. Ohne Internet hier vorher die Dateien unter
<dir>/routeros/<ver>/ ablegen, am besten mit der Prüfsumme <paket>.npk.sha256 daneben. Pakete sind von
MikroTik signiert; geprüft werden zusätzlich die NPK-Kennung und die SHA-256-Prüfsumme, die MikroTik neben jedes
Paket legt (TODO 37, DV1.4.1): falsch = verworfen, fehlt sie = Warnung.

  sudo tools/upgrade-mirror.py 7.24.5                # Port 80 auf allen Adressen
  tools/upgrade-mirror.py 7.24.5 --port 8080         # ohne root (nur mit Weiterleitung auf 80)
  tools/upgrade-mirror.py 7.24.5 --prefetch arm64:routeros,wifi-qcom mmips:routeros

Läuft auf Port 80 schon ein Webserver, legt --export die Dateien statisch dort ab und beendet sich
(danach wieder löschen):
  tools/upgrade-mirror.py 7.24.5 --prefetch mmips:routeros,dude
  sudo tools/upgrade-mirror.py 7.24.5 --dir ~/.cache/cfm-upgrade-mirror --offline --export /var/www/html

Geräte erreichen den Spiegel auf Port 80 der angegebenen Adresse (RouterOS fragt immer Port 80).
"""
import argparse
import hashlib
import http.server
import os
import re
import shutil
import sys
import threading
import time
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import i18n  # noqa: E402
LANG = i18n.tool_lang()
T = i18n.translator(LANG)

UPSTREAM = "https://upgrade.mikrotik.com/routeros/"
NPK_MAGIC = b"\x1e\xf1\xd0\xba"
VER_RE = r"\d+\.\d+(?:\.\d+)?(?:(?:alpha|beta|rc)\d+)?"


def channel(ver):
    # wie der Agent (lib/agent.rsc): RCs liegen bei MikroTik in testing, Betas in development
    if re.search(r"(alpha|beta)", ver):
        return "development"
    return "testing" if "rc" in ver else "stable"


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


def sha256_expected(path):
    """Prüfsumme aus <path>.sha256 ("<hex>  <name>" wie bei MikroTik); None, wenn die Datei fehlt."""
    try:
        with open(path + ".sha256", encoding="ascii", errors="replace") as f:
            m = re.match(r"\s*([0-9a-fA-F]{64})\b", f.read())
    except OSError:
        return None
    return m.group(1).lower() if m else ""


def pkg_name(pkg, ver, arch):
    # x86 heißt ohne Suffix (routeros-7.24.5.npk), alle anderen mit (routeros-7.24.5-arm64.npk)
    return f"{pkg}-{ver}.npk" if arch in ("x86", "x86_64", "") else f"{pkg}-{ver}-{arch}.npk"


class Mirror:
    def __init__(self, ver, cache, offline=False):
        self.ver, self.cache, self.offline = ver, cache, offline
        self.newest = f"{ver} {int(time.time())}\n".encode()
        # Der Server bedient Anfragen parallel (RouterOS fragt HEAD und GET derselben Datei zugleich):
        # ohne Sperre schrieben beide dieselbe .part-Datei, und der zweite fand sie nach dem Umbenennen
        # nicht mehr (Labor 2026-10-13, leerer Zwischenspeicher)
        self.lock = threading.Lock()
        self.checked = {}                                   # Pfad -> Ergebnis von verify() (je Lauf einmal)

    def local(self, rel):
        return os.path.join(self.cache, "routeros", rel)

    def fetch(self, rel):
        """Datei aus dem Zwischenspeicher oder von MikroTik; None, wenn es sie nicht gibt (oder die Prüfsumme
        eines Pakets nicht stimmt)."""
        path = self.local(rel)
        if os.path.isfile(path):
            return path if self.verify(rel) else None
        if self.offline:
            return None
        with self.lock:
            return self._download(rel, path)

    def verify(self, rel):
        """Paket gegen <rel>.sha256 prüfen (TODO 37). Fehlt die Prüfsumme im Zwischenspeicher, wird sie geholt
        (außer --offline); ohne Prüfsumme bleibt es bei der NPK-Kennung und einer Warnung. False nur bei falscher
        Prüfsumme."""
        if not rel.endswith(".npk"):
            return True
        path = self.local(rel)
        if path in self.checked:
            return self.checked[path]
        exp = sha256_expected(path)
        if exp is None and not self.offline:
            with self.lock:
                self._download(rel + ".sha256", path + ".sha256", quiet=True)
            exp = sha256_expected(path)
        if not exp:
            print(T("TUM014", r=rel), file=sys.stderr)
            ok = True
        else:
            got = sha256_file(path)
            ok = got == exp
            print(T("TUM015", r=rel) if ok else T("TUM013", r=rel, e=exp, g=got), file=sys.stderr)
        self.checked[path] = ok
        return ok

    def _download(self, rel, path, quiet=False):
        if os.path.isfile(path):                            # inzwischen von einer anderen Anfrage geladen
            return path
        os.makedirs(os.path.dirname(path), exist_ok=True)
        tmp = path + ".part"
        try:
            with urllib.request.urlopen(UPSTREAM + rel, timeout=60) as r, open(tmp, "wb") as f:
                while True:
                    b = r.read(1 << 20)
                    if not b:
                        break
                    f.write(b)
        except Exception as e:                              # noqa: BLE001 - jede Störung = nicht da
            if not quiet:
                print(f"  upstream {rel}: {e}", file=sys.stderr)
            if os.path.exists(tmp):
                os.remove(tmp)
            return None
        if rel.endswith(".npk"):
            with open(tmp, "rb") as f:
                if f.read(4) != NPK_MAGIC:
                    print(T("TUM002", r=rel), file=sys.stderr)
                    os.remove(tmp)
                    return None
        if rel.endswith(".npk"):
            # Prüfsumme von MikroTik (liegt neben jedem Paket, auch auf upgrade.mikrotik.com)
            self._download(rel + ".sha256", path + ".sha256", quiet=True)
            exp = sha256_expected(path)
            got = sha256_file(tmp)
            if exp and got != exp:
                print(T("TUM013", r=rel, e=exp, g=got), file=sys.stderr)
                os.remove(tmp)
                return None
            print(T("TUM015", r=rel) if exp else T("TUM014", r=rel), file=sys.stderr)
            self.checked[path] = True
        os.replace(tmp, path)
        if not quiet:
            print(T("TUM003", r=rel, n=os.path.getsize(path)), file=sys.stderr)
        return path


def make_handler(m):
    class Handler(http.server.BaseHTTPRequestHandler):
        def send_body(self, data=None, path=None, head=False):
            self.send_response(200)
            size = len(data) if data is not None else os.path.getsize(path)
            self.send_header("Content-Length", str(size))
            self.send_header("Content-Type", "application/octet-stream")
            self.end_headers()
            if head:
                return
            if data is not None:
                self.wfile.write(data)
            else:
                with open(path, "rb") as f:
                    while True:
                        b = f.read(1 << 20)
                        if not b:
                            break
                        self.wfile.write(b)

        def handle_req(self, head):
            rel = self.path.split("?", 1)[0]
            if not rel.startswith("/routeros/"):
                return self.send_error(404)
            rel = rel[len("/routeros/"):]
            if rel == f"NEWESTa7.{channel(m.ver)}":
                return self.send_body(data=m.newest, head=head)
            # nur die feste Version ausliefern; packages.csv auch für die installierte (Größenrechnung)
            mm = re.fullmatch(rf"({VER_RE})/([A-Za-z0-9._-]+)", rel)
            if not mm or (mm.group(1) != m.ver and mm.group(2) != "packages.csv"):
                return self.send_error(404)
            path = m.fetch(rel)
            if not path:
                return self.send_error(404)
            return self.send_body(path=path, head=head)

        def do_GET(self):
            self.handle_req(False)

        def do_HEAD(self):
            self.handle_req(True)

        def log_message(self, fmt, *args):
            print(f"{self.client_address[0]} {fmt % args}", file=sys.stderr)

    return Handler


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__ if LANG == "de" else T("TUM001"),
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("version", help=T("TUM004"))
    ap.add_argument("--port", type=int, default=80)
    ap.add_argument("--bind", default="0.0.0.0")
    ap.add_argument("--dir", default=os.path.expanduser("~/.cache/cfm-upgrade-mirror"),
                    help=T("TUM005"))
    ap.add_argument("--offline", action="store_true", help=T("TUM006"))
    ap.add_argument("--prefetch", nargs="*", default=[], metavar="ARCH:PAKET,…",
                    help=T("TUM007"))
    ap.add_argument("--export", metavar="DOCROOT",
                    help=T("TUM008"))
    a = ap.parse_args(argv)
    if not re.fullmatch(VER_RE, a.version):
        ap.error(T("TUM009", v=repr(a.version)))
    m = Mirror(a.version, a.dir, a.offline)
    m.fetch(f"{a.version}/CHANGELOG")
    for spec in a.prefetch:
        arch, _, pkgs = spec.partition(":")
        for p in filter(None, pkgs.split(",")):
            if not m.fetch(f"{a.version}/{pkg_name(p, a.version, arch)}"):
                print(T("TUM010", p=p, a=arch), file=sys.stderr)
                return 1
    if a.export:
        dst = os.path.join(a.export, "routeros")
        os.makedirs(os.path.join(dst, a.version), exist_ok=True)
        with open(os.path.join(dst, f"NEWESTa7.{channel(a.version)}"), "wb") as f:
            f.write(m.newest)
        src = m.local(a.version)
        for fn in sorted(os.listdir(src)) if os.path.isdir(src) else []:
            if fn.endswith(".npk") and not m.verify(f"{a.version}/{fn}"):
                return 1
        n = 0
        for fn in sorted(os.listdir(src)) if os.path.isdir(src) else []:
            if not fn.endswith(".part"):
                shutil.copyfile(os.path.join(src, fn), os.path.join(dst, a.version, fn))
                n += 1
        for root, dirs, files in os.walk(dst):           # für den Webserver lesbar
            for x in dirs:
                os.chmod(os.path.join(root, x), 0o755)
            for x in files:
                os.chmod(os.path.join(root, x), 0o644)
        print(T("TUM011", v=a.version, d=dst, n=n, c=channel(a.version)), file=sys.stderr)
        return 0
    srv = http.server.ThreadingHTTPServer((a.bind, a.port), make_handler(m))
    print(T("TUM012", v=a.version, c=channel(a.version), b=a.bind, p=a.port, d=a.dir), file=sys.stderr)
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
