#!/usr/bin/env python3
"""Puts the cfm branding package together ready to build (DO1.8, DT3.3, TODO 79): a folder with all files for
MikroTik's "Branding maker" (mikrotik.com account) and instructions which file belongs into which field.

  tools/branding/build.py --key <onboard.pub> [--index2 <index2.html>] [--lang de|en] [--out <folder>]

  --key     public onboarding key (one line, ssh-ed25519 or ssh-rsa), goes into the stub (@ONBKEY@)
  --index2  MikroTik's standard index2.html from the branding maker: the script includes cfm.css and cfm.js and checks
            the mandatory elements of the login page. Without the file, the snippet to insert by hand is included.
  --lang    language of the texts (stub, login button, instructions); default as for the other tools (CFM_LANG, locale)
  --out     target folder, default dist/branding-<lang>/ in the repo (ignored by Git); is created anew

You do the build itself (MAKE) and the download of the .dpk in the branding maker; then package to the device, reboot.
Plan and open questions: docs/en/NETINSTALL.md. Only the standard library. Exit 0 = done, 1 = errors in the input.
"""
import os
import re
import shutil
import subprocess
import sys

HIER = os.path.dirname(os.path.abspath(__file__))
TOOLS = os.path.dirname(HIER)
ROOT = os.path.dirname(TOOLS)
sys.path.insert(0, TOOLS)
import i18n  # noqa: E402

# A key in OpenSSH format; no characters that mean something in the RouterOS string of the stub (" $ \ ;)
SCHLUESSEL = re.compile(r"^(ssh-ed25519|ssh-rsa) [A-Za-z0-9+/]+={0,3}( [A-Za-z0-9@._+-]{1,64})?$")
# Mandatory elements of the login page (MikroTik docs on branding: WebFig login page)
PFLICHT = [("form#login", r"<form\b[^>]*\bid=[\"']login[\"']"), ("input#name", r"<input\b[^>]*\bid=[\"']name[\"']"),
           ("input#password", r"<input\b[^>]*\bid=[\"']password[\"']"), ("div#error", r"<div\b[^>]*\bid=[\"']error[\"']"),
           ("assets/script.js", r"<script\b[^>]*\bsrc=[\"'][^\"']*assets/script\.js[\"']")]
CSS_TAG = '<link rel="stylesheet" href="cfm.css">'
JS_TAG = '<script src="cfm.js"></script>'


class Fehler(Exception):
    pass


def lesen(p):
    with open(p, encoding="utf-8") as fh:
        return fh.read()


def schreiben(p, text):
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(text)


def schluessel(pfad, T):
    try:
        zeilen = [z.strip() for z in lesen(pfad).splitlines() if z.strip()]
    except OSError as ex:
        raise Fehler(T("BRB001", f=pfad, e=ex.strerror))
    if len(zeilen) != 1 or not SCHLUESSEL.match(zeilen[0]):
        raise Fehler(T("BRB002", f=pfad))
    return zeilen[0]


def block_weg(src, name):
    """removes the lines from '# @<name>-START@' to '# @<name>-END@' (inclusive)"""
    out, drin = [], False
    for z in src.split("\n"):
        if z.startswith(f"# @{name}-START@"):
            drin = True
            continue
        if z.startswith(f"# @{name}-END@"):
            drin = False
            continue
        if not drin:
            out.append(z)
    return "\n".join(out)


def stubs(key, tab):
    """(default config, CAPs mode script) with key and texts"""
    src = lesen(os.path.join(HIER, "cfm-stub.rsc")).replace("@ONBKEY@", key)
    marken = re.compile(r"^# @(CAPS|DEFAULT)-(START|END)@.*\n", re.M)
    default = marken.sub("", block_weg(src, "CAPS"))
    caps = marken.sub("", block_weg(src, "DEFAULT"))
    # Comment lines of the source are dropped (they describe the source, not the result); one header line stays
    kopf = "# cfm stub (DO1.8): tools/branding/build.py <- tools/branding/cfm-stub.rsc\n"
    ohne = lambda t: kopf + "\n".join(z for z in t.split("\n") if not z.lstrip().startswith("#"))
    return ohne(i18n.expand(default, tab, "rsc")), ohne(i18n.expand(caps, tab, "rsc"))


def login_seite(html, T):
    """includes cfm.css and cfm.js in MikroTik's index2.html (a second run changes nothing)"""
    fehlt = [n for n, rx in PFLICHT if not re.search(rx, html, re.I)]
    if fehlt:
        raise Fehler(T("BRB003", x=", ".join(fehlt)))
    if CSS_TAG not in html:
        m = re.search(r"</head\s*>", html, re.I)
        if not m:
            raise Fehler(T("BRB004", x="</head>"))
        html = html[:m.start()] + CSS_TAG + "\n" + html[m.start():]
    if JS_TAG not in html:
        m = list(re.finditer(r"</body\s*>", html, re.I))
        if not m:
            raise Fehler(T("BRB004", x="</body>"))
        html = html[:m[-1].start()] + JS_TAG + "\n" + html[m[-1].start():]
    # cfm.js after MikroTik's script.js: the button attaches to the form that script.js prepares
    if html.index(JS_TAG) < re.search(PFLICHT[4][1], html, re.I).start():
        raise Fehler(T("BRB005"))
    return html


def rsc_pruefen(pfade):
    r = subprocess.run([sys.executable, "-I", os.path.join(TOOLS, "rsc-check.py")] + pfade,
                       capture_output=True, text=True)
    return r.returncode, (r.stdout + r.stderr).strip()


def anleitung(T, mit_index2):
    zeilen = [
        "# " + T("BRB010"), "", T("BRB011"), "",
        "| " + T("BRB012") + " | " + T("BRB013") + " |", "|---|---|",
        "| Router name | `cfm` |",
        "| Default configuration | `default-config.rsc` |",
        "| CAPs mode script | `caps-mode.rsc` |",
        "| WebFig login page | " + ("`webfig/index2.html`" if mit_index2 else T("BRB014")) + ", " + T("BRB015") + " |",
        "| WebFig logo | `logo/cfm-logo.png` |",
        "| ASCII logo | `logo/ascii-logo.txt` |",
        "| Manual URL | `https://github.com/langausd/mikrotik-fleetmanager` |",
        "", "## " + T("BRB016"), "",
        "* Hide Default configuration prompt: " + T("BRB017"),
        "* Hide default caps-mode-script: " + T("BRB017"),
        "* Do not run script on install: " + T("BRB018"),
        "", "## " + T("BRB019"), "", T("BRB020"), "",
    ]
    return "\n".join(zeilen)


def opt(argv, name):
    if name in argv:
        i = argv.index(name)
        if i + 1 < len(argv):
            return argv[i + 1]
        return ""
    return None


def bauen(key_pfad, lang, out, index2=None):
    T = i18n.translator(lang)
    tab = i18n.load_table(lang, lib_dir=None)
    key = schluessel(key_pfad, T)
    default, caps = stubs(key, tab)
    html = login_seite(lesen(index2), T) if index2 else None
    if os.path.isdir(out):
        shutil.rmtree(out)
    os.makedirs(out)
    schreiben(os.path.join(out, "default-config.rsc"), default)
    schreiben(os.path.join(out, "caps-mode.rsc"), caps)
    web = os.path.join(out, "webfig")
    schreiben(os.path.join(web, "cfm.js"), i18n.expand(lesen(os.path.join(HIER, "webfig", "cfm.js")), tab, "js"))
    shutil.copy(os.path.join(HIER, "webfig", "cfm.css"), web)
    if html is not None:
        schreiben(os.path.join(web, "index2.html"), html)
    else:
        shutil.copy(os.path.join(HIER, "webfig", "index2.fragment.html"), web)
    os.makedirs(os.path.join(out, "logo"))
    for f in ("cfm-logo.png", "ascii-logo.txt"):
        shutil.copy(os.path.join(HIER, "logo", f), os.path.join(out, "logo"))
    skin = os.path.join(HIER, "skins", "cfm-dns.json")
    if os.path.isfile(skin):
        os.makedirs(os.path.join(out, "skins"))
        shutil.copy(skin, os.path.join(out, "skins"))
    schreiben(os.path.join(out, "ANLEITUNG.md" if lang == "de" else "INSTRUCTIONS.md"), anleitung(T, html is not None))
    rest = [f for f in ("default-config.rsc", "caps-mode.rsc", "webfig/cfm.js")
            if re.search(r"@ONBKEY@|\{%[A-Z]{3}[0-9]{3}", lesen(os.path.join(out, f)))]
    if rest:
        raise Fehler(T("BRB006", x=", ".join(rest)))
    rc, txt = rsc_pruefen([os.path.join(out, "default-config.rsc"), os.path.join(out, "caps-mode.rsc")])
    if rc != 0:
        raise Fehler(T("BRB007", x=txt))
    return out


def main(argv):
    lang = i18n.tool_lang(opt(argv, "--lang"))
    T = i18n.translator(lang)
    key, index2, out = opt(argv, "--key"), opt(argv, "--index2"), opt(argv, "--out")
    if not key or index2 == "" or out == "" or "-h" in argv or "--help" in argv:
        print(T("BRB008"), file=sys.stderr)
        return 2
    out = out or os.path.join(ROOT, "dist", "branding-" + lang)
    try:
        bauen(key, lang, out, index2)
    except Fehler as ex:
        print(T("BRB009") + " " + str(ex), file=sys.stderr)
        return 1
    print(T("BRB021", out=out))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
