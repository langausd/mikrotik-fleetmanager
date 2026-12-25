#!/usr/bin/env python3
"""Builds the versions for the devices and the page install.html from cfm-editor.js, cfm-monitor.js and cfm-dns.js.

Usage:  tools/editor/build.py   -> cfm/work/web/*.js (with text markers, DG1.7.2) and tools/editor/install.html (German)
        tools/editor/build.py --lang en --html <file>   install.html in another language (release script)
        tools/editor/build.py --check   write nothing, exit code 1 if a built file does not match the source
        (cfm/work/web/*.js changed by hand; also in the pre-commit hook)
The loader bookmark "cfm" (cfm-loader.js, DT3.2) is dragged into the bookmarks bar once and starts the
version from the device (cfm/work/web/, comes with tools/upload-seed.sh and the release). After a change
to a .js file build again, upload and release - nothing changes at the bookmark. The complete
bookmarks "cfm-Monitor" (DU2.2, DU1.4) and "cfm-DNS" (DN3.2) stay as a fallback (device without web/). The
cfm editor no longer has a complete bookmark since TODO 107: it was at the limit of 60 000 characters, and all
managers have had web/ since DT3.2. Only the limit of the version for the device applies to it.
"""
import hashlib
import html
import pathlib
import re
import sys
import urllib.parse

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))
import i18n  # noqa: E402

HIER = pathlib.Path(__file__).resolve().parent
WEB = HIER.parent.parent / "cfm" / "work" / "web"

# (file, title, instructions as an ID in cfm/i18n/<lang>.tsv, complete bookmark as a fallback)
TEILE = [
    ("cfm-editor.js", "cfm-Editor", "INS001", False),
    ("cfm-monitor.js", "cfm-Monitor", "INS002", True),
    ("cfm-dns.js", "cfm-DNS", "INS003", True),
]


# Firefox accepts bookmarks up to 65 536 characters (cfm-Monitor had 73 700 on 2026-10-16 and could not be installed).
# Therefore: comment lines, indentation and empty lines are dropped (the .js files have no multi-line strings in which
# that matters - CSS lines never start with //), and characters that are allowed in a URL stay unencoded. Line breaks
# stay (as %0A), so that // comments at the end of a line end.
GRENZE = 60000
SICHER = "!$&'()*+,;=:@/?~-._"


# Comment at the end of a line: only after at least two spaces and if all quotation marks before it are closed (this way
# "http://…" and // in strings stay untouched)
ENDKOMMENTAR = re.compile(r"\s{2,}//\s.*$")


def ohne_endkommentar(z):
    m = ENDKOMMENTAR.search(z)
    if m and all(z[:m.start()].count(q) % 2 == 0 for q in "'\"`"):
        return z[:m.start()]
    return z


def schrumpfen(src):
    zeilen = (ohne_endkommentar(z.strip()) for z in src.split("\n"))
    return "\n".join(z for z in zeilen if z and not z.startswith("//"))


def bookmarklet(src):
    return "javascript:" + urllib.parse.quote(schrumpfen(src), safe=SICHER)


def schreiben(pfad, inhalt, pruefen, abw):
    if pruefen:
        alt = pfad.read_text(encoding="utf-8") if pfad.exists() else None
        if alt != inhalt:
            abw.append(str(pfad.relative_to(HIER.parent.parent)))
    else:
        pfad.write_text(inhalt, encoding="utf-8")


def main():
    args = sys.argv[1:]
    pruefen = "--check" in args
    # Language of the page install.html and the bookmarks in it (DG1.7.2); the version for the device (cfm/work/web/)
    # keeps the markers, upload-seed.sh and the release script insert the texts
    lang = args[args.index("--lang") + 1] if "--lang" in args else "de"
    seite_pfad = pathlib.Path(args[args.index("--html") + 1]) if "--html" in args else HIER / "install.html"

    def T(mid, **kw):
        return i18n.text(mid, lang, **kw)

    # Outputs of the script: language of the caller (CFM_LANG, locale) - --lang is the language of the page
    TT = i18n.translator(i18n.tool_lang())

    abw = []
    teile, nur_lader, staende, staende_aus = [], [], [], []
    WEB.mkdir(exist_ok=True)
    for datei, titel, tid, voll in TEILE:
        text = T(tid)
        src = (HIER / datei).read_text(encoding="utf-8")
        # QR encoder for the Wi-Fi sign (DT3.4.1): a file of its own, so that cfm-qr-test.py can check it alone
        src = src.replace("/*@@cfm-qr.js@@*/", (HIER / "cfm-qr.js").read_text(encoding="utf-8"))
        # Take over a channel proposal (DT3.5): a file of its own, so that cfm-radios-test.py can check it alone
        src = src.replace("/*@@cfm-radios.js@@*/", (HIER / "cfm-radios.js").read_text(encoding="utf-8"))
        # Line diff for changes on the manager (TODO 102): a file of its own, test cfm-diff-test.py
        src = src.replace("/*@@cfm-diff.js@@*/", (HIER / "cfm-diff.js").read_text(encoding="utf-8"))
        stand = hashlib.sha256(src.encode()).hexdigest()[:12]
        # State into the bookmark: a new version replaces the old one in the WebFig page
        src = src.replace("'@@STAND@@'", "'" + stand + "'")
        # Check the limits in every language (translated texts differ in length)
        for lg in i18n.langs():
            n = len(bookmarklet(i18n.expand_lang(src, lg, "js")))
            if voll and n > GRENZE:
                raise SystemExit(TT("TEB001", t=titel, l=lg, n=n, g=GRENZE))
        url = bookmarklet(i18n.expand_lang(src, lang, "js"))
        # Version for the device (DT3.2): with /file get RouterOS only reads about 60 KB ($cfmParseWork)
        geraet = f"// {datei} {stand} - generated by tools/editor/build.py, do not edit by hand\n" + schrumpfen(src) + "\n"
        for lg in i18n.langs():
            n = len(i18n.expand_lang(geraet, lg, "js").encode())
            if n > GRENZE:
                raise SystemExit(TT("TEB002", t=titel, l=lg, f=datei, n=n, g=GRENZE))
        schreiben(WEB / datei, geraet, pruefen, abw)
        if not voll:
            staende.append(T("INS006", titel=titel, stand=stand))
            staende_aus.append(TT("INS006", titel=titel, stand=stand))
            nur_lader.append(f"<h3>{titel}</h3>{text}")
            continue
        staende.append(T("INS007", titel=titel, stand=stand, n=len(url)))
        staende_aus.append(TT("INS007", titel=titel, stand=stand, n=len(url)))
        teile.append(f"""<h3>{titel}</h3>{text}
<p><a class="bm2" href="{html.escape(url, quote=True)}">{titel}</a></p>""")
    lader = bookmarklet(i18n.expand_lang((HIER / "cfm-loader.js").read_text(encoding="utf-8"), lang, "js"))
    seite = f"""<!doctype html>
<html lang="{lang}"><meta charset="utf-8"><title>{T("INS005")}</title>
<style>body{{font:15px/1.5 system-ui,sans-serif;max-width:720px;margin:40px auto;padding:0 16px;color:#1d2321}}
a.bm,a.bm2{{display:inline-block;padding:8px 16px;background:#13534b;color:#fff;border-radius:6px;text-decoration:none;font-weight:600}}
a.bm2{{background:#5f6b6d}}
code{{background:#eef1ef;padding:1px 4px;border-radius:3px}}</style>
{T("INS004", lader=html.escape(lader, quote=True), nur="".join(nur_lader), teile="".join(teile), stand="; ".join(staende))}
</html>
"""
    schreiben(seite_pfad, seite, pruefen, abw)
    if pruefen:
        if abw:
            print(TT("TEB003", f=", ".join(abw)))
            sys.exit(1)
        print(TT("TEB004"))
        return
    print(TT("TEB005", s="; ".join(staende_aus)))


if __name__ == "__main__":
    main()
