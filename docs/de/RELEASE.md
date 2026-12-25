# Release-Checkliste

Ablauf für jedes Release des Frameworks. „Release“ heißt hier: ein Stand von `main` mit annotiertem Tag `vX.Y.Z`,
Release-Notes und einem Archiv je Sprache auf GitHub. Das ist etwas anderes als `$cfmRelease` (eine Version der
Site-Daten auf dem Manager).

Die Regeln dahinter stehen in DECISIONS: Version im Framework und Standortdaten-Prüfung (DG1.5), SemVer und
Pre-Release (DG1.6), Sprachen und Archive (DG1.7.2), Zusage an Dritte (DG1.8), Hardware-Kriterium (DT1.3). Entstanden
ist die Liste aus dem Vorschlag zu TODO 106 (Nachtschicht 1./2.12.2026) und dem ersten Release `0.9.0` am 2026-12-08;
den Vorschlag in der alten Fassung zeigt `git show v0.9.0:docs/de/RELEASE.md`.

## Regeln in Kürze

* **Version:** SemVer `MAJOR.MINOR.PATCH`. In `0.x` erhöhen neue Funktionen und unvermeidbare Breaking Changes MINOR,
  Fehlerbehebungen PATCH; `0.x` erscheint als Pre-Release. Ab `1.0.0` Breaking Changes nur mit neuer MAJOR-Version,
  vorher mindestens eine MINOR-Version lang mit Warnung von `$cfmCheck`. Was als Breaking Change zählt: DG1.6.
* **Zwischen zwei Releases** steht in `cfm/work/lib/mgr-version.rsc` die nächste Version mit `-dev`.
  `upload-seed.sh` hängt den Git-Stand an, `$cfmStatus` zeigt ihn.
* **Breaking Changes** auch in `0.x` nur, wenn unvermeidbar, sonst Übergang mit Warnung; immer mit Hinweis unter
  „Umstellung nötig“ in den Notes (DG1.8).
* **Release-Branch** (seit 0.9.1, Nutzer 2026-12-15): Steht der Kandidat (Labor grün), zweigt von ihm der Branch
  `vX.Y.Z-dev` ab, z.B. `v0.9.1-dev`. Dort kommen nur noch Fixes für Befunde der Hardware-Prüfung und Doku hin;
  getaggt wird auf diesem Branch. `main` geht sofort mit der nächsten Version weiter (`-dev` in `mgr-version.rsc`).
  Ein blockierender Befund wird auf dem Release-Branch behoben, danach beginnt die Prüfung dafür neu (DT1.3); der Fix
  geht per Merge nach `main`. Alle anderen Befunde gehen in die nächste Version, mit TODO-Nummer und als „Bekannte
  Fehler“ in die Notes. *Bis 0.9.0 blieb `main` auf dem Kandidaten, Neues kam auf einen Branch `dev-<nächste>`.*
* **Push** nur nach der Standortdaten-Prüfung (unten), das Repo ist öffentlich.

## 1. Während der Entwicklung

* [ ] Release-Notes mitführen: `docs/release-notes/<version>_de.md` und `<version>.md` (englisch), gegenseitig
  verlinkt, oben die Zeile „Entwurf …“. Abschnitte wie in `0.9.1`: Neu und geändert, Behoben, Umstellung nötig,
  Getestet, Ungeprüft auf Hardware, Bekannte Fehler.
* [ ] TODO-Übersicht: Punkte „für <version>“ kennzeichnen; was erledigt ist, mit Verlauf nach DONE.
* [ ] Vor jedem Push: `tools/release-check.py` (Commits seit dem letzten Tag und getrackte Dateien, Muster aus den
  lokalen Overlays; nennt nur Datei, Zeile und Art).

## 2. Voraussetzungen für den Tag

* [ ] **Labor grün** auf der RouterOS-Version der Standorte, aus einem Schnappschuss des Kandidaten: `e2e.sh parallel`,
  `e2e-vrrp.sh`, `e2e-mlag.sh`, `e2e-onboard.sh` (Varianten), `e2e-wizard.sh`. Mit `CFM_LANG=en` genügen die
  Grundschritte (`e2e.sh base`) und die Schritte, deren Texte sich geändert haben (DT1.4). Einzelne ✘ mit
  `e2e.sh only "<Schritte>"` wiederholen (TODO „Bekannte Fehler“). Ergebnisse in [TEST-STATUS.md](TEST-STATUS.md).
* [ ] **Tool-Tests** (`tools/*-test.py`, `tools/*/*-test.py`) in deutscher und englischer Locale, z.B. mit
  `LC_ALL=C` (die CI läuft englisch). `tools/rsc-check.py` über alles; `build.py --check` für Editor und Wizard.
* [ ] **Übersetzungen** (DG1.7.2): `tools/i18n.py check` ohne Fehler, Katalog aktuell (`tools/i18n.py catalog
  --check`).
* [ ] **Standortdaten und Doku:** `tools/release-check.py --release` prüft dazu `doc-sync.py` (DG1.7.1). Abschnitte,
  die in einer Sprache offen und markiert sind, kommen in die Notes unter „Bekannte Fehler“; offene ohne Markierung
  verhindern das Release.
* [ ] **Probe-Archiv:** `tools/release-build.py --worktree --version <version>-test`. Es prüft auf übrige Marker,
  Dateien unter `work/` über 60 KB, `site-*` und `__pycache__`.
* [ ] **Hardware (DT1.3):** Mindestens ein Standort läuft mit genau diesem Commit, installiert aus dem Archiv, ca.
  einen Tag ohne Befund. Geprüft werden Upload, `$cfmRelease`, alle Geräte `ok` und das Log des Managers ohne neue
  Fehler. Dazu eine Prüfliste der Funktionen des Releases, im `STAND.md` des Standorts. Kürzer geht, wenn die
  relevanten Funktionen in echt geprüft sind (im Extremfall ein isolierter Security-Patch). Länger, bis jede
  relevante Funktion einmal gelaufen ist.
* [ ] **Notes vollständig**, in beiden Sprachen gleich:
  * „Getestet“: Labor mit Zahlen; Hardware mit Zeitraum, Code-Stand sowie Datum und Befund je Funktion.
  * „Ungeprüft auf Hardware“: was kein Standort nutzt oder an einem seltenen Ereignis hängt (aus TEST-STATUS).
  * „Bekannte Fehler“: aus TODO.
* [ ] **Doku:** DECISIONS auf Überholtes prüfen; Admin-Guide in beiden Sprachen (`doc-sync.py`).

## 3. Am Release-Tag

Schritte 1–7 auf dem Release-Branch `vX.Y.Z-dev`.

1. `-dev` in `cfm/work/lib/mgr-version.rsc` entfernen.
2. Notes fertig: die Zeile „Entwurf …“ löschen, „Getestet“ mit den letzten Zahlen.
3. `tools/release-check.py --release` und die Tool-Tests noch einmal.
4. Commit `X.Y.Z: Version ohne -dev, Release-Notes fertig – <Kurzfassung „Getestet“>`.
5. Annotierter Tag: `git tag -a vX.Y.Z -m "cfm X.Y.Z (Pre-Release) – <Satz>, Release-Notes: docs/release-notes/X.Y.Z.md"`.
6. Archive bauen: `tools/release-build.py --ref vX.Y.Z` → `dist/cfm-X.Y.Z-de.tar.gz`, `dist/cfm-X.Y.Z-en.tar.gz`,
   `dist/SHA256SUMS` (`dist/` ist nicht getrackt).
7. Standortdaten-Prüfung der Historie, dann pushen: `git push origin main vX.Y.Z-dev vX.Y.Z`.
8. Text für GitHub aus `docs/release-notes/X.Y.Z.md`: die Titelzeile weglassen. Relative Links werden absolut auf
   den Tag (`<URL aus gh repo view>/blob/vX.Y.Z/…`). Ganz oben steht der Link zur deutschen Fassung, ebenfalls absolut.
9. Release anlegen und prüfen:
   ```bash
   gh release create vX.Y.Z --verify-tag --prerelease --title "cfm X.Y.Z (pre-release)" --notes-file <notes> \
     dist/cfm-X.Y.Z-de.tar.gz dist/cfm-X.Y.Z-en.tar.gz dist/SHA256SUMS
   gh release view vX.Y.Z --json isPrerelease,assets,url
   ```
   Ab `1.0.0` ohne `--prerelease`.
10. `main` trägt die nächste Version mit `-dev` schon seit dem Abzweig; dort den Entwurf der nächsten Notes anlegen,
    falls er fehlt, committen.

## 4. Danach

* [ ] Release-Branch `vX.Y.Z-dev` in `main` mergen; in `mgr-version.rsc` bleibt die Version von `main`. Danach den
  Branch löschen (der Tag bleibt), alte Worktrees und Branches entfernen.
* [ ] DECISIONS: Eintrag „Release X.Y.Z“ in der Chronik. DONE: Verlauf. TODO: Punkt bzw. Übersicht zum Release
  schließen.
* [ ] Standorte aus dem Archiv aktualisieren: `upload-seed.sh` aus dem entpackten Archiv nimmt dessen Sprache und
  lehnt eine andere ab. Den Stand im `STAND.md` des Standorts festhalten.
* [ ] Befunde nach dem Release: TODO-Nummer; Fehler als PATCH-Release (DG1.8).
