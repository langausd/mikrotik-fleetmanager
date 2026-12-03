#!/usr/bin/env python3
"""Baut aus cfm-editor.js, cfm-monitor.js und cfm-dns.js die Fassungen für die Geräte und die Seite install.html.

Aufruf: tools/editor/build.py   -> cfm/work/web/*.js und tools/editor/install.html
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

HIER = pathlib.Path(__file__).resolve().parent
WEB = HIER.parent.parent / "cfm" / "work" / "web"

# (Datei, Titel, Anleitung, vollständiges Lesezeichen als Rückfall)
TEILE = [
    ("cfm-editor.js", "cfm-Editor", """
<p>Site-Daten des Managers im Browser bearbeiten, prüfen, Probelauf, Release (DT3.1).</p>
<ol>
<li>WebFig des Managers öffnen und anmelden (z.B. <code>http://192.168.10.2/webfig/</code>).</li>
<li>Lesezeichen „cfm“ anklicken, „cfm-Editor“ wählen, mit einem RouterOS-User der Gruppe full anmelden (REST-API).
Der Browser merkt sich die Anmeldung bis zum Schließen, auch für cfm-Monitor.</li>
<li>Site-Datei links wählen, ändern, Strg+S. Dann „Prüfen“, „Diff zum Release“, „Probelauf“,
„Release (Ring 0)“, „Promote“ (nächster Ring bzw. Ring 1/2) und „Status“; „WLAN-Schild“ druckt ein A4-Schild.
„Kanäle“ zeigt Kanal und Sendeleistung je AP, „WLAN-Scan“ misst je Band und übernimmt einen Vorschlag in wifi.rsc
(nur in den Editor – speichern, prüfen und releasen wie sonst).</li>
</ol>""", False),
    ("cfm-monitor.js", "cfm-Monitor", """
<p>Zwei Reiter (DU2.2, DU1.4; früher „cfm-WLAN“): <b>WLAN</b> zeigt die Clients aller APs live und als
Zeitleiste je Client – Roaming nachvollziehen. <b>Suche</b> findet Geräte nach MAC, IP, Name, Port, AP,
SSID oder Signal (<code>$cfmFind</code>).</p>
<ol>
<li>WLAN: WebFig des <b>CAPsMAN</b> öffnen (Gerät mit Rolle <code>capsman</code>, ohne sie der Manager),
Lesezeichen anklicken und anmelden; ein User mit Leserecht genügt, die Ansicht ändert nichts am Gerät.</li>
<li>Suche: WebFig des <b>Managers</b> öffnen, Lesezeichen anklicken, mit einem User der Gruppe full
anmelden. Klick auf Gerät, Port, AP, SSID oder VLAN in der Tabelle sucht danach.</li>
<li>Ist der Manager zugleich CAPsMAN, gehen beide Reiter an derselben Stelle. Der WLAN-Verlauf bleibt
24 h im Browser; Namen per Klick.</li>
</ol>""", True),
    ("cfm-dns.js", "cfm-DNS", """
<p>DNS-Selbstbedienung (DN3.2): gesperrte Namen der letzten Minuten, häufigste Abfragen, Freischaltungen; eine
gesperrte Domain für einige Stunden freischalten lassen. Nur auf Routern mit <code>self</code> in
<code>dns.rsc</code>.</p>
<ol>
<li>WebFig des eigenen Gateways öffnen (z.B. <code>http://192.168.20.1/</code>), Lesezeichen anklicken.</li>
<li>Mit dem User der DNS-Selbstbedienung anmelden (<code>self.user</code>, Standard <code>dns</code>): Die Seite
zeigt nur die Abfragen des eigenen Geräts. Ein Admin (Gruppe full) sieht alle Clients und macht eine
Freischaltung dauerhaft oder nimmt sie zurück.</li>
<li>„Freischalten anfragen“ gilt samt Subdomains für alle Geräte, die diesen Router fragen, und meldet sich
beim Admin (<code>notify.url</code>).</li>
</ol>""", True),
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
    pruefen = "--check" in sys.argv[1:]
    abw = []
    teile, nur_lader, staende = [], [], []
    WEB.mkdir(exist_ok=True)
    for datei, titel, text, voll in TEILE:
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
        url = bookmarklet(src)
        if voll and len(url) > GRENZE:
            raise SystemExit(f"{titel}: Lesezeichen mit {len(url)} Zeichen zu lang (Grenze {GRENZE}, Firefox 65 536)")
        # Fassung fürs Gerät (DT3.2): RouterOS liest per /file get nur ca. 60 KB ($cfmParseWork)
        geraet = f"// {datei} {stand} - erzeugt von tools/editor/build.py, nicht von Hand ändern\n" + schrumpfen(src) + "\n"
        if len(geraet.encode()) > GRENZE:
            raise SystemExit(f"{titel}: web/{datei} mit {len(geraet.encode())} Bytes zu groß (Grenze {GRENZE})")
        schreiben(WEB / datei, geraet, pruefen, abw)
        if not voll:
            staende.append(f"{titel} {stand}, nur über „cfm“")
            nur_lader.append(f"<h3>{titel}</h3>{text}")
            continue
        staende.append(f"{titel} {stand}, {len(url)} Zeichen")
        teile.append(f"""<h3>{titel}</h3>{text}
<p><a class="bm2" href="{html.escape(url, quote=True)}">{titel}</a></p>""")
    lader = bookmarklet((HIER / "cfm-loader.js").read_text(encoding="utf-8"))
    seite = f"""<!doctype html>
<html lang="de"><meta charset="utf-8"><title>cfm-Lesezeichen installieren</title>
<style>body{{font:15px/1.5 system-ui,sans-serif;max-width:720px;margin:40px auto;padding:0 16px;color:#1d2321}}
a.bm,a.bm2{{display:inline-block;padding:8px 16px;background:#13534b;color:#fff;border-radius:6px;text-decoration:none;font-weight:600}}
a.bm2{{background:#5f6b6d}}
code{{background:#eef1ef;padding:1px 4px;border-radius:3px}}</style>
<h1>cfm-Lesezeichen für WebFig</h1>
<p>Den Knopf in die Lesezeichen-Leiste ziehen (oder per Rechtsklick als Lesezeichen speichern).</p>
<h2>cfm</h2>
<p>Ein Lesezeichen für beide, einmal anlegen (DT3.2): WebFig des Geräts öffnen, „cfm“ anklicken, anmelden.
Es startet cfm-Editor oder cfm-Monitor in der Fassung, die auf dem Gerät liegt – neue Fassungen kommen mit
dem Framework-Update (<code>upload-seed.sh</code>, Release), das Lesezeichen bleibt.</p>
<p><a class="bm" href="{html.escape(lader, quote=True)}">cfm</a></p>
{"".join(nur_lader)}
<h2>Vollständige Lesezeichen (Rückfall)</h2>
<p>Für ein Gerät mit einem Framework-Stand vor DT3.2 (ohne <code>web/</code>). Der ganze Code steckt im
Lesezeichen; nach einer neuen Fassung hier neu ziehen und das alte ersetzen. Den cfm-Editor gibt es nur noch über
„cfm“ (TODO 107).</p>
{"".join(teile)}
<p>Voraussetzung: Dienst <code>www</code> (später <code>www-ssl</code>) auf dem Gerät, siehe
<code>services</code> in <code>global.rsc</code>. Die Lesezeichen laden nichts aus dem Netz.
Stand: {"; ".join(staende)}.</p>
</html>
"""
    schreiben(HIER / "install.html", seite, pruefen, abw)
    if pruefen:
        if abw:
            print("passt nicht zur Quelle in tools/editor/ (neu bauen: tools/editor/build.py): " + ", ".join(abw))
            sys.exit(1)
        print("gebaute Dateien passen zur Quelle")
        return
    print("install.html und cfm/work/web/ geschrieben (" + "; ".join(staende) + ")")


if __name__ == "__main__":
    main()
