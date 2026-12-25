#!/usr/bin/env python3
"""Check RouterOS packages before the upload (TODO 37, DV1.4.1).

Without internet on the manager, packages are put by hand into cfm/pkg/<ver>/ (DV1.4) or into the cache of
upgrade-mirror.py. There the manager only checks the NPK signature bytes (RouterOS cannot compute a SHA-256 of a
file in a script). This tool checks beforehand on the admin computer:

  * NPK signature bytes (1e f1 d0 ba) for .npk, zip header for all_packages-*.zip
  * SHA-256 against the checksum that MikroTik puts next to every package (<file>.sha256): first the file next to it,
    otherwise from https://download.mikrotik.com/routeros/<ver>/<file>.sha256 (not with --offline)

  tools/npk-verify.py ~/Downloads/routeros-7.25.2-arm64.npk ~/Downloads/wifi-qcom-7.25.2-arm64.npk
  tools/npk-verify.py --save pkg/7.25.2/          # directory; stores fetched checksums next to it as .sha256
  tools/npk-verify.py --offline --strict pkg/     # only checksums next to the files; without a checksum = error

Result per file: ok, WRONG (checksum differs), no NPK signature bytes, unchecked (no checksum). Exit code 1 with
WRONG or missing signature bytes, with --strict also with unchecked.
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
    """Checksum from MikroTik; None if there is none or the fetch fails."""
    try:
        with urllib.request.urlopen(f"{DOWNLOAD}{ver}/{fn}.sha256", timeout=timeout) as r:
            return parse_sha(r.read(512).decode("ascii", "replace"))
    except Exception:                                       # noqa: BLE001 - any failure = no checksum
        return None


def check(path, offline=False, save=False, fetch=fetch_sha):
    """-> (result, text); result: ok | bad | magic | unchecked."""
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
