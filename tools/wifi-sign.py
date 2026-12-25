#!/usr/bin/env python3
"""wifi-sign.py – Wi-Fi sign as an A4 PDF: QR code, SSID and passphrase, bilingual (de/en).

What for: a sign for the guest Wi-Fi (or any other SSID) to put up. The QR code uses the usual
format for Wi-Fi credentials (WIFI:T:…;S:…;P:…;;) – iOS and Android connect directly from the camera.

  tools/wifi-sign.py --overlay site-b --ssid guest --manager netadmin@192.168.10.1
  tools/wifi-sign.py --overlay site-b --ssid guest -o ~/signs/guest.pdf   # ask for the passphrase
  echo -n 'secret' | tools/wifi-sign.py --name Demo-Guest --passphrase-stdin

The SSID comes from wifi.rsc of the overlay ("ssids" -> <key> -> "ssid", encryption from "sec" or
"defaults"). The passphrase is only in the vault of the manager (cfm:psk.<key>): with --manager the
tool reads it over SSH (/ppp/secret, needs an admin with read and sensitive rights), otherwise it asks without echo.
It only ends up in the PDF – the tool writes it with permissions 0600; do not put it into the repo.

Needs segno (QR) and pycairo (PDF): Debian/Ubuntu `sudo apt install python3-segno python3-cairo`.
"""
import argparse
import getpass
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import i18n  # noqa: E402
t = i18n.translator(i18n.tool_lang(site=i18n.argv_opt("--overlay")))

A4 = (595.276, 841.89)  # Punkte (1/72 Zoll)
MM = 72 / 25.4

TEXT = {
    "title": ("Gäste-WLAN", "Guest Wi-Fi"),
    "wlan": ("WLAN", "Wi-Fi"),
    "ssid": ("Netzwerk", "Network"),
    "pass": ("Passwort", "Password"),
    "scan": ("QR-Code mit der Kamera scannen", "Scan the QR code with your camera"),
}


def parse_wifi(path):
    """Reads the fields "defaults" and "ssids" from wifi.rsc (a dict per SSID key)."""
    with open(path, encoding="utf-8") as f:
        txt = f.read()
    # Remove comment lines, otherwise examples like "ppsk"={"test"=…} disturb
    txt = "\n".join(l for l in txt.splitlines() if not l.lstrip().startswith("#"))
    pairs = lambda s: dict(re.findall(r'"([A-Za-z0-9_]+)"\s*=\s*"([^"]*)"', s))
    d = re.search(r'"defaults"\s*=\s*\{([^{}]*)\}', txt)
    defaults = pairs(d.group(1)) if d else {}
    m = re.search(r'"ssids"\s*=\s*\{', txt)
    ssids = {}
    if m:
        i, depth, start = m.end(), 1, m.end()
        while i < len(txt) and depth:
            depth += {"{": 1, "}": -1}.get(txt[i], 0)
            i += 1
        for key, body in re.findall(r'"([A-Za-z0-9_-]+)"\s*=\s*\{([^{}]*)\}', txt[start:i - 1]):
            ssids[key] = pairs(body)
    return defaults, ssids


def auth_type(sec):
    """WIFI QR "T:": WPA for WPA2 (also mixed with WPA3), SAE only for pure WPA3, nopass without a key."""
    s = (sec or "").lower()
    if not s or s == "none":
        return "nopass"
    if "wpa3" in s and "wpa2" not in s and "wpa-" not in s:
        return "SAE"
    return "WPA"


def esc(s):
    """Escape special characters in the WIFI QR with a backslash: \\ ; , : \""""
    return re.sub(r'([\\;,:"])', r"\\\1", s)


def qr_payload(ssid, passphrase, typ, hidden=False):
    p = "WIFI:T:%s;S:%s;" % (typ, esc(ssid))
    if typ != "nopass":
        p += "P:%s;" % esc(passphrase)
    if hidden:
        p += "H:true;"
    return p + ";"


def from_manager(target, key, port=None):
    """Passphrase from the vault of the manager (disabled /ppp secret cfm:psk.<key>) over SSH."""
    cmd = ["ssh", "-o", "BatchMode=yes", "-o", "ConnectTimeout=10"]
    if port:
        cmd += ["-p", str(port)]
    name = "cfm:psk." + key
    cmd += [target, ':local i [/ppp/secret/find where name="%s"]; :if ([:len $i] = 0) do={ :put "P-" } else={ :put ("P=" . [/ppp/secret/get $i password]) }' % name]
    out = subprocess.run(cmd, capture_output=True, text=True, timeout=30)
    for line in out.stdout.replace("\r", "").splitlines():
        if line.startswith("P="):
            return line[2:]
        if line.startswith("P-"):
            sys.exit(t("TWS001", n=name, k=key))
    sys.exit(t("TWS002", t=target, e=(out.stderr or out.stdout).strip()[:200]))


def fit(ctx, text, family, weight, max_w, size):
    """Biggest font <= size with which text fits into max_w."""
    import cairo
    ctx.select_font_face(family, cairo.FONT_SLANT_NORMAL, weight)
    while size > 6:
        ctx.set_font_size(size)
        if ctx.text_extents(text).x_advance <= max_w:
            break
        size -= 0.5
    return size


def centered(ctx, text, y, family, weight, size, max_w, rgb=(0, 0, 0)):
    import cairo
    size = fit(ctx, text, family, weight, max_w, size)
    ctx.set_source_rgb(*rgb)
    ext = ctx.text_extents(text)
    ctx.move_to((A4[0] - ext.x_advance) / 2, y)
    ctx.show_text(text)
    return size


def wrap_mono(text, per_line):
    return [text[i:i + per_line] for i in range(0, len(text), per_line)] or [""]


def render(out, ssid, passphrase, typ, title=None, hint=None, hidden=False):
    import cairo
    import segno
    qr = segno.make(qr_payload(ssid, passphrase, typ, hidden), error="m", micro=False)
    surf = cairo.PDFSurface(out, *A4)
    surf.set_metadata(cairo.PDF_METADATA_TITLE, "WLAN %s" % ssid)
    ctx = cairo.Context(surf)
    W = A4[0]
    margin = 18 * MM
    max_w = W - 2 * margin
    sans, mono = "DejaVu Sans", "DejaVu Sans Mono"
    bold, normal = cairo.FONT_WEIGHT_BOLD, cairo.FONT_WEIGHT_NORMAL
    grey = (0.35, 0.35, 0.35)

    y = margin + 16 * MM
    t_de, t_en = title.split("|", 1) if title and "|" in title else ((title, title) if title else TEXT["title"])
    centered(ctx, t_de, y, sans, bold, 40, max_w)
    y += 13 * MM
    if t_en != t_de:
        centered(ctx, t_en, y, sans, normal, 26, max_w, grey)
    y += 10 * MM

    # QR code: modules as rectangles, quiet zone 4 modules (not contained in the matrix)
    side = 120 * MM
    n = len(qr.matrix)
    mod = side / (n + 8)
    x0 = (W - side) / 2
    ctx.set_source_rgb(0, 0, 0)
    for r, row in enumerate(qr.matrix):
        for c, v in enumerate(row):
            if v:
                ctx.rectangle(x0 + (c + 4) * mod, y + (r + 4) * mod, mod + 0.01, mod + 0.01)
    ctx.fill()
    y += side + 2 * MM
    centered(ctx, "%s · %s" % TEXT["scan"], y, sans, normal, 11, max_w, grey)
    y += 14 * MM

    def label(key, yy):
        centered(ctx, "%s / %s" % TEXT[key], yy, sans, normal, 13, max_w, grey)

    label("ssid", y)
    y += 12 * MM
    centered(ctx, ssid, y, sans, bold, 30, max_w)
    y += 16 * MM
    if typ != "nopass":
        label("pass", y)
        y += 12 * MM
        # Monospace: 0/O and l/1 distinguishable; wrap long passphrases instead of setting them too small
        lines = wrap_mono(passphrase, 24)
        size = min(fit(ctx, l, mono, bold, max_w, 28) for l in lines)
        for l in lines:
            ctx.select_font_face(mono, cairo.FONT_SLANT_NORMAL, bold)
            ctx.set_font_size(size)
            ctx.set_source_rgb(0, 0, 0)
            ext = ctx.text_extents(lines[0])
            ctx.move_to((W - ext.x_advance) / 2, y)
            ctx.show_text(l)
            y += size * 1.3
    if hint:
        centered(ctx, hint, A4[1] - margin, sans, normal, 12, max_w, grey)
    surf.finish()


def main(argv=None):
    ap = argparse.ArgumentParser(description=t("TWS003"))
    ap.add_argument("--overlay", help=t("TWS004"))
    ap.add_argument("--ssid", default="guest", help=t("TWS005"))
    ap.add_argument("--name", help=t("TWS006"))
    ap.add_argument("--sec", help=t("TWS007"))
    ap.add_argument("--manager", help=t("TWS008"))
    ap.add_argument("--port", type=int, help=t("TWS009"))
    ap.add_argument("--passphrase-stdin", action="store_true", help=t("TWS010"))
    ap.add_argument("--title", help=t("TWS011"))
    ap.add_argument("--hint", help=t("TWS012"))
    ap.add_argument("--hidden", action="store_true", help=t("TWS013"))
    ap.add_argument("-o", "--out", help=t("TWS014"))
    a = ap.parse_args(argv)

    ssid, sec = a.name, a.sec
    if a.overlay:
        defaults, ssids = parse_wifi(os.path.join(a.overlay, "wifi.rsc"))
        if a.ssid not in ssids:
            sys.exit(t("TWS015", k=a.ssid, l=", ".join(sorted(ssids)) or t("TWS016")))
        ssid = ssid or ssids[a.ssid].get("ssid")
        sec = sec or ssids[a.ssid].get("sec") or defaults.get("sec")
    if not ssid:
        sys.exit(t("TWS017"))
    typ = auth_type(sec or "wpa2-psk")

    pw = ""
    if typ != "nopass":
        if a.passphrase_stdin:
            pw = sys.stdin.read().rstrip("\r\n")
        elif a.manager:
            pw = from_manager(a.manager, a.ssid, a.port)
        else:
            pw = getpass.getpass(t("TWS018", s=ssid))
        if not pw:
            sys.exit(t("TWS019"))

    try:
        import cairo  # noqa: F401
        import segno  # noqa: F401
    except ImportError as e:
        sys.exit(t("TWS020", e=e))
    out = a.out or "wlan-%s.pdf" % re.sub(r"[^A-Za-z0-9_.-]", "_", ssid)
    fd = os.open(out, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    os.close(fd)
    render(out, ssid, pw, typ, a.title, a.hint, a.hidden)
    print(t("TWS021", o=out, s=ssid, t=typ))


if __name__ == "__main__":
    main()
