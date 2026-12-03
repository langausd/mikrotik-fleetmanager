# Erstes Release des Frameworks – Vorschlag (TODO 106)

Entwurf aus der Nachtschicht 1./2.12.2026 als Grundlage für das Wochenende 5./6.12. Umgesetzt sind seit 3.12. die
Version im Framework, die Standortdaten-Prüfung und ein Entwurf der Release-Notes; kein Tag, kein Release. Die
Fragen unten entscheidet der Nutzer, danach wird hieraus die Checkliste für jedes weitere Release.

„Release“ heißt hier: ein Stand des Repos mit Tag und Release-Notes auf GitHub. Das ist etwas anderes als
`$cfmRelease` (eine Version der Site-Daten auf dem Manager).

## Ausgangslage

* Repo `main`, öffentlich auf GitHub, 260 Commits seit 2026-09-12, **ohne Tag und ohne LICENSE-Datei**: Ohne Lizenz
  darf niemand den Code verwenden, auch wenn er öffentlich ist.
* Zwei Standorte im Betrieb (RouterOS 7.25.2), Labor mit `e2e.sh`, `e2e-vrrp.sh`, `e2e-mlag.sh`, `e2e-onboard.sh`.
* Die Doku ist deutsch: README, Admin-Guide, DECISIONS, TODO/ERLEDIGT, TESTSTAND, ROUTEROS-EIGENHEITEN.
* Standortdaten: `site-*` stehen in `.gitignore`. Die getrackten Dateien sind am 2.12. geprüft (Gerätenamen,
  Seriennummern, MACs, Domains, Webhook-IDs und Schlüssel aus den Overlays): Es gibt keine Treffer außer allgemeinen
  Beispielen. Zwei alte Fundstellen in der Historie hat der Nutzer als unkritisch eingestuft: Sie bleiben, die
  Historie wird nicht umgeschrieben. Neue echte Gerätenamen oder Subnetze kommen nicht dazu.

## Vorschlag

1. **Versionsschema:** Kalenderversion `JJJJ.MM.N` (erstes Release `2026.12.0`). Breaking Changes an den Site-Daten
   kommen fast jeden Monat vor (z.B. `skipDfs` → `dfs`). Bei SemVer stiege so die Hauptversion ständig; die Notes
   haben dafür einen eigenen Abschnitt „Umstellung nötig“. Alternative: SemVer ab `1.0.0`.
2. **Version im Framework:** *umgesetzt 2026-12-03 (DG1.5):* `lib/mgr-version.rsc` mit `$cfmVersion`
   (`2026.12.0-dev`), `upload-seed.sh` hängt den Git-Stand an, `$cfmStatus` zeigt ihn in der ersten Zeile. Beim
   Release: `-dev` entfernen, committen, taggen; danach die nächste Version mit `-dev` eintragen.
3. **Tag und Notes:** annotierter Tag `v2026.12.0` auf `main`, GitHub-Release mit Notes. Die Notes entstehen aus
   ERLEDIGT „Verlauf“ und den DECISIONS-Sitzungen seit dem letzten Tag. Beim ersten Release ist das eine Übersicht
   der Funktionen, keine vollständige Liste.
4. **Voraussetzungen (Checkliste):**
   * Labor grün auf der RouterOS-Version der Standorte: `e2e.sh fresh`, `e2e-vrrp.sh`, `e2e-mlag.sh` und die
     Varianten von `e2e-onboard.sh`. Bekannte Wackler wiederholen (TODO „Bekannte Fehler“).
   * Tool-Tests (`tools/*-test.py`, `tools/editor/*-test.py`), `rsc-check.py` über alles, `build.py --check`.
   * Standortdaten-Prüfung: `tools/release-check.py` (*umgesetzt 2026-12-03, DG1.5*). Die Muster kommen aus den
     lokalen Overlays, das Skript nennt nur Datei, Zeile und Art, nie den Wert.
   * Release-Notes: Entwurf für das erste Release in [release-notes/2026.12.0.md](release-notes/2026.12.0.md).
   * TESTSTAND: Was auf Hardware offen ist, steht in den Notes als „ungeprüft auf Hardware“.
   * Mindestens ein Standort läuft mit genau diesem Commit (Upload, `$cfmRelease`, ein Tag ohne Befund).
5. **Inhalt:** der Repo-Stand ohne `site-*` und `.claude/`, dazu ein `git archive` als Asset (das, was `upload-seed.sh`
   braucht). `tools/editor/install.html` als eigenes Asset, weil es das Lesezeichen enthält.

## Offene Fragen an den Nutzer

* **Lizenz** (Nutzer, 2026-12-02: möglichst einfach, keine Nutzung ausschließen, Rückgabe von Erweiterungen und
  Korrekturen stark ermutigen). Vorschlag: **MPL-2.0**.
  * Jede Nutzung bleibt erlaubt: privat, gewerblich, zusammen mit eigenem geschlossenem Code.
  * Wer geänderte Dateien des Frameworks weitergibt, muss genau diese Änderungen offenlegen, unter derselben Lizenz.
    Das gilt je Datei: Eigene neue Dateien (z.B. Site-Daten, eigene Rollen) bleiben frei.
  * Grenze: Wer nur intern ändert und nichts weitergibt, muss nichts zurückgeben. Das gilt bei jeder gängigen
    Lizenz, auch GPL/AGPL. Darum zusätzlich eine kurze `CONTRIBUTING.md` mit der Bitte um Rückgabe (Issue/PR).
  * Alternativen: MIT (noch einfacher, aber keine Pflicht zur Offenlegung), GPL-3.0/EUPL-1.2 (Pflicht fürs ganze
    Werk, schreckt Firmen eher ab).
  * Umsetzung: `LICENSE` mit dem unveränderten Text von mozilla.org, Hinweis im README. Fremder Code im Repo vorher
    prüfen (z.B. `tools/branding/`; der QR-Encoder ist eigener Code).
* **Sprache:** Bleibt die Doku deutsch? Vorschlag: eine kurze englische `README.en.md` (Zweck, Grenzen, Einstieg), der
  Rest bleibt deutsch.
* **Zielgruppe und Zusage:** „so wie es ist“, oder pflegst du Releases für andere (Issues, Umstellungshinweise)?
* **Name:** `cfm` im Code, `mikrotik-fleetmanager` als Repo – so lassen?
