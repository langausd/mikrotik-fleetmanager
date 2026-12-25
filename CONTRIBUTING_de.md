# Mitmachen

*[English](CONTRIBUTING.md)*

`mikrotik-fleetmanager` ist das Gesamtprojekt: **cfm** („config manager“), das Config-Management auf den MikroTiks,
dazu die Werkzeuge und Schnittstellen drumherum (`tools/`). `cfm:<key>` an einem Objekt heißt „config-managed“.

cfm steht unter der [Mozilla Public License 2.0](LICENSE). Du darfst es für alles nutzen, auch gewerblich und
zusammen mit eigenem Code unter anderer Lizenz. Wer geänderte Dateien von cfm weitergibt, muss diese Änderungen
unter derselben Lizenz offenlegen. Eigene neue Dateien (Site-Daten, eigene Rollen, Feature-Module) bleiben deine.

Maßgeblich ist allein der englische Text in [LICENSE](LICENSE). Eine inoffizielle deutsche Übersetzung zum Nachlesen
gibt es bei [SALTO Systems](https://support.saltosystems.com/de/xs4face/system-documents/software/licences/mpl-2/) ([Kopie im Internet Archive](https://web.archive.org/web/20260713152037/https://support.saltosystems.com/de/xs4face/system-documents/software/licences/mpl-2/)).

**Bitte gib Erweiterungen und Korrekturen zurück**, auch wenn du sie nur intern nutzt und die Lizenz dich dazu nicht
verpflichtet. Davon leben alle Standorte, die cfm einsetzen.

* **Fehler und Ideen:** als Issue auf GitHub, mit RouterOS-Version, Gerätemodell und der Meldung aus dem Log
  (`/log print where message~"cfm"`). Bitte keine Standortdaten (Namen, Adressen, MACs, Schlüssel). Issues werden
  nach bestem Bemühen behoben, ohne zugesagte Fristen. Breaking Changes werden vermieden, wo es geht; ist einer
  unvermeidbar, erklären die Release-Notes unter „Umstellung nötig“, was zu tun ist (DG1.8).
* **Änderungen:** als Pull Request gegen `main`. Was dazugehört, steht im Admin-Guide (Kapitel „Eigene Templates“ und
  Feature-Module): `tools/rsc-check.py` ohne Fehler, Tests im CHR-Labor (`tools/chr-lab/`), eine Zeile in
  `docs/de/DECISIONS.md`, wenn sich Verhalten ändert. Breaking Changes nach den Regeln in DG1.6.
* **Sprache:** Doku und Meldungen gibt es auf Englisch und Deutsch (DG1.7), Code-Kommentare sind englisch, Commit-Texte,
  `DECISIONS.md` und `TODO.md` deutsch. In den Vorlagen (`cfm/work/*.rsc`, `hosts/`, `cfm/meta/`) steht jeder Kommentar in
  beiden Sprachen, als `#de …` und `#en …` (DG1.7.4). Neue Dokumente beginnen englisch, mit einer deutschen `_de`-Variante.
  Issues und Pull Requests gern auf Englisch oder Deutsch.
