#!/usr/bin/env python3
"""Stellt das cfm-Branding-Paket baufertig zusammen (DO1.8, DT3.3, TODO 79): ein Ordner mit allen Dateien für
MikroTiks „Branding maker“ (mikrotik.com-Konto) und einer Anleitung, welche Datei in welches Feld gehört.

  tools/branding/build.py --key <onboard.pub> [--index2 <index2.html>] [--lang de|en] [--out <ordner>]

  --key     öffentlicher Onboarding-Schlüssel (eine Zeile, ssh-ed25519 oder ssh-rsa), kommt in den Stub (@ONBKEY@)
  --index2  MikroTiks Standard-index2.html aus dem Branding Maker: Das Skript bindet cfm.css und cfm.js ein und prüft
            die Pflichtelemente der Login-Seite. Ohne die Datei liegt der Ausschnitt zum Einfügen von Hand bei.
  --lang    Sprache der Texte (Stub, Login-Knopf, Anleitung); Standard wie die anderen Werkzeuge (CFM_LANG, Locale)
  --out     Zielordner, Standard dist/branding-<lang>/ im Repo (von Git ignoriert); wird neu angelegt

Den Bau selbst (MAKE) und den Download des .dpk machst du im Branding Maker; danach Paket aufs Gerät, Neustart.
Plan und offene Fragen: docs/de/NETINSTALL.md. Nur Standardbibliothek. Exit 0 = fertig, 1 = Fehler in den Eingaben.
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

# Ein Schlüssel im OpenSSH-Format; keine Zeichen, die im RouterOS-String des Stubs etwas bedeuten (" $ \ ;)
SCHLUESSEL = re.compile(r"^(ssh-ed25519|ssh-rsa) [A-Za-z0-9+/]+={0,3}( [A-Za-z0-9@._+-]{1,64})?$")
# Pflichtelemente der Login-Seite (MikroTik-Doku zum Branding: WebFig login page)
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
    """entfernt die Zeilen von '# @<name>-START@' bis '# @<name>-END@' (einschließlich)"""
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
    """(Default-Config, CAPs-Mode-Skript) mit Schlüssel und Texten"""
    src = lesen(os.path.join(HIER, "cfm-stub.rsc")).replace("@ONBKEY@", key)
    marken = re.compile(r"^# @(CAPS|DEFAULT)-(START|END)@.*\n", re.M)
    default = marken.sub("", block_weg(src, "CAPS"))
    caps = marken.sub("", block_weg(src, "DEFAULT"))
    # Kommentarzeilen der Quelle fallen weg (sie beschreiben die Quelle, nicht das Ergebnis); eine Kopfzeile bleibt
    kopf = "# cfm stub (DO1.8): tools/branding/build.py <- tools/branding/cfm-stub.rsc\n"
    ohne = lambda t: kopf + "\n".join(z for z in t.split("\n") if not z.lstrip().startswith("#"))
    return ohne(i18n.expand(default, tab, "rsc")), ohne(i18n.expand(caps, tab, "rsc"))


def login_seite(html, T):
    """bindet cfm.css und cfm.js in MikroTiks index2.html ein (ein zweiter Lauf ändert nichts)"""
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
    # cfm.js nach MikroTiks script.js: Der Knopf hängt sich an das Formular, das script.js vorbereitet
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
