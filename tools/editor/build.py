#!/usr/bin/env python3
"""Baut aus cfm-editor.js, cfm-monitor.js und cfm-dns.js die Fassungen für die Geräte und die Seite install.html.

Aufruf: tools/editor/build.py   -> cfm/work/web/*.js (mit Text-Markern, DG1.7.2) und tools/editor/install.html (deutsch)
        tools/editor/build.py --lang en --html <datei>   install.html in einer anderen Sprache (Release-Skript)
        tools/editor/build.py --check   nichts schreiben, Exit-Code 1, wenn eine gebaute Datei nicht zur Quelle passt
        (von Hand geänderte cfm/work/web/*.js; auch im Pre-Commit-Hook)
Das Lade-Lesezeichen „cfm“ (cfm-loader.js, DT3.2) wird einmal in die Lesezeichen-Leiste gezogen und startet
die Fassung vom Gerät (cfm/work/web/, kommt mit tools/upload-seed.sh und dem Release). Nach einer Änderung
an einer .js-Datei neu bauen, hochladen und releasen - am Lesezeichen ändert sich nichts. Die vollständigen
Lesezeichen „cfm-Monitor“ (DU2.2, DU1.4) und „cfm-DNS“ (DN3.2) bleiben als Rückfall (Gerät ohne web/). Der
cfm-Editor hat seit TODO 107 kein vollständiges Lesezeichen mehr: Er lag an der Grenze von 60 000 Zeichen, und alle
Manager haben web/ seit DT3.2. Für ihn gilt nur noch die Grenze der Fassung fürs Gerät.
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

# (Datei, Titel, Anleitung als ID in cfm/i18n/<lang>.tsv, vollständiges Lesezeichen als Rückfall)
TEILE = [
    ("cfm-editor.js", "cfm-Editor", "INS001", False),
    ("cfm-monitor.js", "cfm-Monitor", "INS002", True),
    ("cfm-dns.js", "cfm-DNS", "INS003", True),
]


# Firefox nimmt Lesezeichen bis 65 536 Zeichen an (cfm-Monitor hatte 2026-10-16 so 73 700 und ließ sich
# nicht installieren). Deshalb: Kommentarzeilen, Einrückung und Leerzeilen fallen weg (die .js-Dateien haben
# keine mehrzeiligen Strings, in denen das zählt - CSS-Zeilen beginnen nie mit //), und Zeichen, die in
# einer URL erlaubt sind, bleiben unkodiert. Zeilenumbrüche bleiben (als %0A), damit //-Kommentare am
# Zeilenende enden.
GRENZE = 60000
SICHER = "!$&'()*+,;=:@/?~-._"


# Kommentar am Zeilenende: nur nach mindestens zwei Leerzeichen und wenn davor alle Anführungszeichen geschlossen sind
# (so bleiben "http://…" und // in Zeichenketten unberührt)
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
    # Sprache der Seite install.html und der Lesezeichen darin (DG1.7.2); die Fassung fürs Gerät
    # (cfm/work/web/) behält die Marker, upload-seed.sh und das Release-Skript setzen die Texte ein
    lang = args[args.index("--lang") + 1] if "--lang" in args else "de"
    seite_pfad = pathlib.Path(args[args.index("--html") + 1]) if "--html" in args else HIER / "install.html"

    def T(mid, **kw):
        return i18n.text(mid, lang, **kw)

    # Ausgaben des Skripts: Sprache des Aufrufers (CFM_LANG, Locale) - --lang ist die Sprache der Seite
    TT = i18n.translator(i18n.tool_lang())

    abw = []
    teile, nur_lader, staende, staende_aus = [], [], [], []
    WEB.mkdir(exist_ok=True)
    for datei, titel, tid, voll in TEILE:
        text = T(tid)
        src = (HIER / datei).read_text(encoding="utf-8")
        # QR-Encoder fürs WLAN-Schild (DT3.4.1): eigene Datei, damit cfm-qr-test.py sie allein prüfen kann
        src = src.replace("/*@@cfm-qr.js@@*/", (HIER / "cfm-qr.js").read_text(encoding="utf-8"))
        # Kanalvorschlag übernehmen (DT3.5): eigene Datei, damit cfm-radios-test.py sie allein prüfen kann
        src = src.replace("/*@@cfm-radios.js@@*/", (HIER / "cfm-radios.js").read_text(encoding="utf-8"))
        # Zeilen-Diff für Änderungen auf dem Manager (TODO 102): eigene Datei, Test cfm-diff-test.py
        src = src.replace("/*@@cfm-diff.js@@*/", (HIER / "cfm-diff.js").read_text(encoding="utf-8"))
        stand = hashlib.sha256(src.encode()).hexdigest()[:12]
        # Stand ins Lesezeichen: eine neue Fassung ersetzt die alte in der WebFig-Seite
        src = src.replace("'@@STAND@@'", "'" + stand + "'")
        # Grenzen in jeder Sprache prüfen (übersetzte Texte sind verschieden lang)
        for lg in i18n.langs():
            n = len(bookmarklet(i18n.expand_lang(src, lg, "js")))
            if voll and n > GRENZE:
                raise SystemExit(TT("TEB001", t=titel, l=lg, n=n, g=GRENZE))
        url = bookmarklet(i18n.expand_lang(src, lang, "js"))
        # Fassung fürs Gerät (DT3.2): RouterOS liest per /file get nur ca. 60 KB ($cfmParseWork)
        geraet = f"// {datei} {stand} - erzeugt von tools/editor/build.py, nicht von Hand ändern\n" + schrumpfen(src) + "\n"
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
