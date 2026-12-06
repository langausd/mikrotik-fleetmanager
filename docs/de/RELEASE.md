# Erstes Release des Frameworks – Vorschlag (TODO 106)

Entwurf aus der Nachtschicht 1./2.12.2026 als Grundlage für das Wochenende 5./6.12. Umgesetzt sind seit 3.12. die
Version im Framework, die Standortdaten-Prüfung, ein Entwurf der Release-Notes und die Lizenz; kein Tag, kein
Release. Entschieden (Nutzer, 3.12., DG1.6): SemVer, erstes Release `0.9.0` als Pre-Release, Lizenz MPL-2.0; Sprache
(DG1.7, 5.12. DG1.7.2: `0.9.0` schon zweisprachig, ein Archiv je Sprache); Zusage und Name (4.12., DG1.8). Alle Fragen unten sind entschieden; nach `0.9.0` wird hieraus die Checkliste
für jedes weitere Release.

„Release“ heißt hier: ein Stand des Repos mit Tag und Release-Notes auf GitHub. Das ist etwas anderes als
`$cfmRelease` (eine Version der Site-Daten auf dem Manager).

## Ausgangslage

* Repo `main`, öffentlich auf GitHub, 260 Commits seit 2026-09-12, ohne Tag. Bis 3.12. ohne LICENSE-Datei (ohne
  Lizenz darf niemand den Code verwenden, auch wenn er öffentlich ist), seitdem MPL-2.0.
* Zwei Standorte im Betrieb (RouterOS 7.25.2), Labor mit `e2e.sh`, `e2e-vrrp.sh`, `e2e-mlag.sh`, `e2e-onboard.sh`.
* Die Doku ist deutsch: README, Admin-Guide, DECISIONS, TODO/DONE, TEST-STATUS, ROUTEROS-QUIRKS.
* Standortdaten: `site-*` stehen in `.gitignore`. Die getrackten Dateien sind am 2.12. geprüft (Gerätenamen,
  Seriennummern, MACs, Domains, Webhook-IDs und Schlüssel aus den Overlays): Es gibt keine Treffer außer allgemeinen
  Beispielen. Zwei alte Fundstellen in der Historie hat der Nutzer als unkritisch eingestuft: Sie bleiben, die
  Historie wird nicht umgeschrieben. Neue echte Gerätenamen oder Subnetze kommen nicht dazu.

## Vorschlag

1. **Versionsschema:** *entschieden 2026-12-03 (Nutzer, DG1.6):* SemVer `MAJOR.MINOR.PATCH`, zum Üben zuerst
   `0.9.0` als Pre-Release. In `0.x` erhöhen Breaking Changes und neue Funktionen MINOR, Fehlerbehebungen PATCH; ab
   `1.0.0` gibt es Breaking Changes nur mit einer neuen MAJOR-Version, die alte Schreibweise läuft vorher mindestens
   eine MINOR-Version lang mit Warnung von `$cfmCheck` weiter. Was als Breaking Change zählt: DG1.6.
2. **Version im Framework:** *umgesetzt 2026-12-03 (DG1.5):* `lib/mgr-version.rsc` mit `$cfmVersion`
   (`0.9.0-dev`), `upload-seed.sh` hängt den Git-Stand an, `$cfmStatus` zeigt ihn in der ersten Zeile. Beim
   Release: `-dev` entfernen, committen, taggen; danach die nächste Version mit `-dev` eintragen.
3. **Tag und Notes:** annotierter Tag `v0.9.0` auf `main`, GitHub-Release mit Notes (`0.x` als Pre-Release markiert). Die Notes entstehen aus
   DONE „Verlauf“ und den DECISIONS-Sitzungen seit dem letzten Tag. Beim ersten Release ist das eine Übersicht
   der Funktionen, keine vollständige Liste.
4. **Voraussetzungen (Checkliste):**
   * Labor grün auf der RouterOS-Version der Standorte: `e2e.sh fresh`, `e2e-vrrp.sh`, `e2e-mlag.sh` und die
     Varianten von `e2e-onboard.sh`. Bekannte Wackler wiederholen (TODO „Bekannte Fehler“).
   * Tool-Tests (`tools/*-test.py`, `tools/editor/*-test.py`), `rsc-check.py` über alles, `build.py --check`.
   * Übersetzungen der Meldungen (DG1.7.2): `tools/i18n.py check` ohne Fehler, Katalog aktuell
     (`tools/i18n.py catalog --check`); beides prüft auch `release-check.py --release`. Labor mindestens `e2e.sh`
     auch mit `CFM_LANG=en`.
   * Standortdaten-Prüfung: `tools/release-check.py` (*umgesetzt 2026-12-03, DG1.5*). Die Muster kommen aus den
     lokalen Overlays, das Skript nennt nur Datei, Zeile und Art, nie den Wert. Mit `--release` prüft es auch die
     Übersetzungen (`tools/doc-sync.py`, DG1.7.1): offene Abschnitte ohne Hinweis verhindern das Release, markierte
     kommen als „Known issues“ in die Notes.
   * Release-Notes: Entwurf für das erste Release in [release-notes/0.9.0_de.md](../release-notes/0.9.0_de.md).
   * TEST-STATUS: Was auf Hardware offen ist, steht in den Notes als „ungeprüft auf Hardware“.
   * Mindestens ein Standort läuft mit genau diesem Commit ca. einen Tag ohne Befund (Upload, `$cfmRelease`, alle
     Geräte `ok`, Log des Managers ohne neue Fehler). Das „ca.“ legt DT1.3 aus: kürzer, wenn die relevanten Funktionen
     des Releases in echt geprüft und die Auswirkungen gut einzuschätzen sind (im Extremfall sehr kurz, z.B.
     isolierter Security-Patch), länger, bis jede relevante Funktion einmal gelaufen ist. Unter „Getestet“ Zeitraum
     und je Funktion Datum und Befund; was keine Site nutzt oder an einem seltenen Ereignis hängt, steht unter
     „Ungeprüft auf Hardware“. `0.9.0`: möglichst alle Funktionen, die der Standort nutzt.
5. **Inhalt:** *umgesetzt 2026-12-05 (DG1.7.2):* je Sprache ein fertig gebautes Archiv aus dem Tag,
   `tools/release-build.py --ref v0.9.0` → `dist/cfm-0.9.0-de.tar.gz`, `dist/cfm-0.9.0-en.tar.gz` und `SHA256SUMS`
   (Code mit eingesetzten Texten, `install.html` in der Sprache, Werkzeuge mit allen Tabellen, Doku in allen
   Sprachen, ohne `site-*` und `.claude/`). Die drei Dateien kommen als Assets an das GitHub-Release.
   `upload-seed.sh` aus einem entpackten Archiv nimmt dessen Sprache und lehnt eine andere ab.
6. **Ablauf am Release-Tag:** `-dev` in `lib/mgr-version.rsc` entfernen, Release-Notes fertig (Zahlen unter
   „Getestet“, Entwurfszeile weg), `tools/release-check.py --release`, committen, annotierten Tag setzen,
   `tools/release-build.py --ref v<version>`, pushen (Commit und Tag), GitHub-Release als Pre-Release mit den Notes
   und den Assets; danach die nächste Version mit `-dev` eintragen.

## Offene Fragen an den Nutzer

* ~~**Lizenz**~~ – *entschieden 2026-12-03 (Nutzer, DG1.6): MPL-2.0.* `LICENSE` mit dem unveränderten Text von
  mozilla.org, Hinweis im README, `CONTRIBUTING.md` (englisch, dazu `CONTRIBUTING_de.md`) mit der Bitte um Rückgabe. Fremder Code im Repo: keiner
  (`tools/branding/` ist eigener Code, MikroTiks `index2.html` liegt nicht im Repo).
* ~~**Sprache**~~ – *entschieden 2026-12-03 (Nutzer, DG1.7): `0.9.0` überwiegend deutsch; bis `1.0.0` Doku und
  Framework englisch und deutsch (TODO 108). Neue Dokumente ab sofort englisch mit `_de`-Variante
  (`CONTRIBUTING.md`/`CONTRIBUTING_de.md`). Geändert 2026-12-05 (DG1.7.2): `0.9.0` erscheint schon zweisprachig,
  Meldungen mit ID `cfm-XXXnnn`, ein Archiv je Sprache.*
* ~~**Zielgruppe und Zusage**~~ – *entschieden 2026-12-04 (Nutzer, DG1.8): für Dritte gepflegt. Breaking Changes auch in
  `0.x` nur, wenn unvermeidbar (sonst Übergang mit Warnung), dann mit Umstellungshinweis unter „Umstellung nötig“;
  Issues nach bestem Bemühen, ohne zugesagte Fristen, Fehlerbehebungen als PATCH-Release.*
* ~~**Name**~~ – *entschieden 2026-12-04 (Nutzer, DG1.8): `mikrotik-fleetmanager` ist das Gesamtprojekt (mit Tools
  und Schnittstellen), `cfm` („config manager“) das Config-Management in der Flotte; README, `CONTRIBUTING` und
  Release-Notes erklären das am Anfang. Umbenennen nach `mfm` verworfen.*
