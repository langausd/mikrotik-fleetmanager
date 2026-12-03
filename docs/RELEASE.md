# Erstes Release des Frameworks – Vorschlag (TODO 106)

Entwurf aus der Nachtschicht 1./2.12.2026 als Grundlage für das Wochenende 5./6.12. Umgesetzt sind seit 3.12. die
Version im Framework, die Standortdaten-Prüfung, ein Entwurf der Release-Notes und die Lizenz; kein Tag, kein
Release. Entschieden (Nutzer, 3.12., DG1.6): SemVer, erstes Release `0.9.0` als Pre-Release, Lizenz MPL-2.0. Die
übrigen Fragen unten entscheidet der Nutzer, danach wird hieraus die Checkliste für jedes weitere Release.

„Release“ heißt hier: ein Stand des Repos mit Tag und Release-Notes auf GitHub. Das ist etwas anderes als
`$cfmRelease` (eine Version der Site-Daten auf dem Manager).

## Ausgangslage

* Repo `main`, öffentlich auf GitHub, 260 Commits seit 2026-09-12, ohne Tag. Bis 3.12. ohne LICENSE-Datei (ohne
  Lizenz darf niemand den Code verwenden, auch wenn er öffentlich ist), seitdem MPL-2.0.
* Zwei Standorte im Betrieb (RouterOS 7.25.2), Labor mit `e2e.sh`, `e2e-vrrp.sh`, `e2e-mlag.sh`, `e2e-onboard.sh`.
* Die Doku ist deutsch: README, Admin-Guide, DECISIONS, TODO/ERLEDIGT, TESTSTAND, ROUTEROS-EIGENHEITEN.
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
   ERLEDIGT „Verlauf“ und den DECISIONS-Sitzungen seit dem letzten Tag. Beim ersten Release ist das eine Übersicht
   der Funktionen, keine vollständige Liste.
4. **Voraussetzungen (Checkliste):**
   * Labor grün auf der RouterOS-Version der Standorte: `e2e.sh fresh`, `e2e-vrrp.sh`, `e2e-mlag.sh` und die
     Varianten von `e2e-onboard.sh`. Bekannte Wackler wiederholen (TODO „Bekannte Fehler“).
   * Tool-Tests (`tools/*-test.py`, `tools/editor/*-test.py`), `rsc-check.py` über alles, `build.py --check`.
   * Standortdaten-Prüfung: `tools/release-check.py` (*umgesetzt 2026-12-03, DG1.5*). Die Muster kommen aus den
     lokalen Overlays, das Skript nennt nur Datei, Zeile und Art, nie den Wert.
   * Release-Notes: Entwurf für das erste Release in [release-notes/0.9.0.md](release-notes/0.9.0.md).
   * TESTSTAND: Was auf Hardware offen ist, steht in den Notes als „ungeprüft auf Hardware“.
   * Mindestens ein Standort läuft mit genau diesem Commit (Upload, `$cfmRelease`, ein Tag ohne Befund).
5. **Inhalt:** der Repo-Stand ohne `site-*` und `.claude/`, dazu ein `git archive` als Asset (das, was `upload-seed.sh`
   braucht). `tools/editor/install.html` als eigenes Asset, weil es das Lesezeichen enthält.

## Offene Fragen an den Nutzer

* ~~**Lizenz**~~ – *entschieden 2026-12-03 (Nutzer, DG1.6): MPL-2.0.* `LICENSE` mit dem unveränderten Text von
  mozilla.org, Hinweis im README, `CONTRIBUTING.md` (englisch, dazu `CONTRIBUTING_de.md`) mit der Bitte um Rückgabe. Fremder Code im Repo: keiner
  (`tools/branding/` ist eigener Code, MikroTiks `index2.html` liegt nicht im Repo).
* ~~**Sprache**~~ – *entschieden 2026-12-03 (Nutzer, DG1.7): `0.9.0` überwiegend deutsch; bis `1.0.0` Doku und
  Framework englisch und deutsch (TODO 108). Neue Dokumente ab sofort englisch mit `_de`-Variante
  (`CONTRIBUTING.md`/`CONTRIBUTING_de.md`).*
* **Zielgruppe und Zusage:** „so wie es ist“, oder pflegst du Releases für andere (Issues, Umstellungshinweise)?
* **Name:** `cfm` im Code, `mikrotik-fleetmanager` als Repo – so lassen?
