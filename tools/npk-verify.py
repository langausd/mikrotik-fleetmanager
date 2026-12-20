#!/usr/bin/env python3
"""RouterOS-Pakete vor dem Hochladen prüfen (TODO 37, DV1.4.1).

Ohne Internet am Manager kommen Pakete von Hand nach cfm/pkg/<ver>/ (DV1.4) oder in den Zwischenspeicher von
upgrade-mirror.py. Der Manager prüft dort nur die NPK-Kennung (RouterOS kann per Skript keine SHA-256 über eine
Datei rechnen). Dieses Werkzeug prüft vorher auf dem Admin-Rechner:

  * NPK-Kennung (1e f1 d0 ba) bei .npk, Zip-Kopf bei all_packages-*.zip
  * SHA-256 gegen die Prüfsumme, die MikroTik neben jedes Paket legt (<datei>.sha256): zuerst die Datei daneben,
    sonst von https://download.mikrotik.com/routeros/<ver>/<datei>.sha256 (nicht mit --offline)

  tools/npk-verify.py ~/Downloads/routeros-7.25.2-arm64.npk ~/Downloads/wifi-qcom-7.25.2-arm64.npk
  tools/npk-verify.py --save pkg/7.25.2/          # Verzeichnis; legt geholte Prüfsummen als .sha256 daneben
  tools/npk-verify.py --offline --strict pkg/     # nur Prüfsummen daneben; ohne Prüfsumme = Fehler

Ergebnis je Datei: ok, FALSCH (Prüfsumme weicht ab), keine NPK-Kennung, ungeprüft (keine Prüfsumme). Exit-Code 1 bei
FALSCH oder fehlender Kennung, mit --strict auch bei ungeprüft.
"""
import argparse
import hashlib
import os
import re
import sys
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import i18n  # noqa: E402

LANG = i18n.tool_lang(cli=i18n.argv_opt("--lang"))
T = i18n.translator(LANG)

DOWNLOAD = "https://download.mikrotik.com/routeros/"
NPK_MAGIC = b"\x1e\xf1\xd0\xba"
ZIP_MAGIC = b"PK\x03\x04"
VER_RE = r"\d+\.\d+(?:\.\d+)?(?:(?:alpha|beta|rc)\d+)?"
# routeros-7.25.2-arm64.npk, routeros-7.25.2.npk (x86), wifi-qcom-7.25.2-arm64.npk, all_packages-arm64-7.25.2.zip
NAME_RES = (re.compile(rf"^[a-z0-9-]+?-({VER_RE})(?:-[a-z0-9]+)?\.npk$"),
            re.compile(rf"^all_packages-[a-z0-9]+-({VER_RE})\.zip$"))


def version_of(fn):
    for rx in NAME_RES:
        m = rx.match(fn)
        if m:
            return m.group(1)
    return None


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


def parse_sha(text):
    m = re.match(r"\s*([0-9a-fA-F]{64})\b", text or "")
    return m.group(1).lower() if m else None


def fetch_sha(ver, fn, timeout=30):
    """Prüfsumme von MikroTik; None, wenn es keine gibt oder der Abruf scheitert."""
    try:
        with urllib.request.urlopen(f"{DOWNLOAD}{ver}/{fn}.sha256", timeout=timeout) as r:
            return parse_sha(r.read(512).decode("ascii", "replace"))
    except Exception:                                       # noqa: BLE001 - jede Störung = keine Prüfsumme
        return None


def check(path, offline=False, save=False, fetch=fetch_sha):
    """-> (Ergebnis, Text); Ergebnis: ok | bad | magic | unchecked."""
    fn = os.path.basename(path)
    with open(path, "rb") as f:
        head = f.read(4)
    want = ZIP_MAGIC if fn.endswith(".zip") else NPK_MAGIC
    if head != want:
        return "magic", T("TNV002", f=path)
    exp, src = None, None
    try:
        with open(path + ".sha256", encoding="ascii", errors="replace") as f:
            exp, src = parse_sha(f.read()), "file"
    except OSError:
        pass
    if exp is None and not offline:
        ver = version_of(fn)
        if ver:
            exp, src = fetch(ver, fn), "web"
            if exp and save:
                with open(path + ".sha256", "w", encoding="ascii") as f:
                    f.write(f"{exp}  {fn}\n")
    if not exp:
        return "unchecked", T("TNV003", f=path)
    got = sha256_file(path)
    if got != exp:
        return "bad", T("TNV004", f=path, e=exp, g=got)
    return "ok", T("TNV005", f=path, s=T("TNV006") if src == "file" else T("TNV007"))


def collect(args):
    out = []
    for a in args:
        if os.path.isdir(a):
            for root, _dirs, files in os.walk(a):
                out += [os.path.join(root, x) for x in sorted(files) if x.endswith((".npk", ".zip"))]
        else:
            out.append(a)
    return out


def main(argv=None, fetch=fetch_sha):
    ap = argparse.ArgumentParser(description=__doc__ if LANG == "de" else T("TNV001"),
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("paths", nargs="+", metavar="PATH", help=T("TNV008"))
    ap.add_argument("--offline", action="store_true", help=T("TNV009"))
    ap.add_argument("--save", action="store_true", help=T("TNV010"))
    ap.add_argument("--strict", action="store_true", help=T("TNV011"))
    ap.add_argument("--lang", help=T("TNV012"))
    a = ap.parse_args(argv)
    files = collect(a.paths)
    if not files:
        print(T("TNV013"), file=sys.stderr)
        return 1
    rc, n = 0, {"ok": 0, "bad": 0, "magic": 0, "unchecked": 0}
    for p in files:
        if not os.path.isfile(p):
            print(T("TNV014", f=p), file=sys.stderr)
            rc = 1
            continue
        res, txt = check(p, a.offline, a.save, fetch)
        n[res] += 1
        print(txt)
        if res in ("bad", "magic") or (res == "unchecked" and a.strict):
            rc = 1
    print(T("TNV015", o=n["ok"], b=n["bad"] + n["magic"], u=n["unchecked"]))
    return rc


if __name__ == "__main__":
    sys.exit(main())
