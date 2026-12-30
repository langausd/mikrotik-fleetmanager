# Design-Entscheidungen

Alle Entscheidungen des Frameworks, nach Themen geordnet. Die RouterOS-Eigenheiten, die die Umsetzung geprägt haben,
stehen in [ROUTEROS-QUIRKS.md](ROUTEROS-QUIRKS.md).

## Aufbau

* **Nummern:** `D` + Buchstabe des Themas + Nummer des Abschnitts + laufende Nummer, z.B. `DW1.5` (WLAN, Abschnitt 1,
  fünfte Entscheidung). Eine Unterentscheidung, die nachträglich zu einer bestehenden kommt, hängt eine Stufe an
  (`DG4.6.1`). Nummern werden nie umgehängt oder neu vergeben: Eine neue Entscheidung bekommt im passenden Abschnitt
  die nächste freie Nummer, ein neuer Abschnitt die nächste freie Abschnittsnummer.
* **Eintrag:** Überschrift mit Nummer und Titel, darunter Datum und Herkunft. Ohne Vermerk hat der Nutzer entschieden
  (Optionen zur Wahl gestellt); *technisch, nicht abgefragt* heißt technisch begründet umgesetzt. Felder: Frage,
  Entscheidung, Verworfen (bzw. Optionen mit der gewählten fett), Begründung oder Umsetzung.
* **Revision:** Eine Entscheidung, die eine andere ganz ersetzt, nennt sie unter **Löst ab** mit Grund; die alte wandert
  mit ihrer Nummer ins [Archiv](#archiv), im Thema bleibt ein Verweis. Ändert sie nur einen Teil, bleibt die alte im
  Thema und bekommt einen **Status** mit Datum, Nummer und dem, was sich geändert hat.
* **Alte Nummern:** Bis 2026-11-03 waren die Entscheidungen durchgezählt (D1–D104) und nach Runden geordnet. Commits
  und ältere Notizen nutzen diese Zählung; die [Zuordnung](#alte-nummern) und die [Chronik](#chronik) stehen am Ende.

## Inhalt

* [DG · Grundarchitektur](#dg) – Verteilung, Release, Apply-Engine, Code-Umfang
  [DG1 Daten und Quelle](#dg1) · [DG2 Release und Verteilung](#dg2) · [DG3 Apply-Engine](#dg3) · [DG4 Code-Umfang und Laufzeit](#dg4)
* [DM · Manager](#dm) – Module, Ticks, Nebenläufigkeit, Redundanz
  [DM1 Aufbau](#dm1) · [DM2 Nebenläufigkeit](#dm2) · [DM3 Redundanz](#dm3)
* [DS · Sicherheit](#ds) – Identität, Secrets, Benutzer und Dienste
  [DS1 Identität und Integrität](#ds1) · [DS2 Secrets und Sicherung](#ds2) · [DS3 Benutzer und Dienste](#ds3)
* [DO · Onboarding](#do) – Werksgeräte, Bestandsgeräte, Manager aufsetzen
  [DO1 Werksgeräte aufnehmen](#do1) · [DO2 Bestandsgeräte und Inventar](#do2) · [DO3 Manager aufsetzen](#do3)
* [DV · RouterOS-Versionen](#dv) – Updates, Pakete, Versionsangaben
  [DV1 Updates und Versionen](#dv1)
* [DP · Ports und VLANs](#dp) – Port-Profile, Bonds, MLAG, Isolation
  [DP1 Ports und VLANs](#dp1) · [DP2 Bonds und MLAG](#dp2) · [DP3 Isolation](#dp3)
* [DR · Routing und Firewall](#dr) – Gateway, VRRP, Firewall, NAT, Fernzugang
  [DR1 Gateway und VRRP](#dr1) · [DR2 Firewall, NAT, Queues](#dr2) · [DR3 Internet-Router im LAN](#dr3) · [DR4 Fernzugang](#dr4) · [DR5 IPv6](#dr5)
* [DN · Netzdienste](#dn) – DHCP, DNS, NTP
  [DN1 DHCP und Namen](#dn1) · [DN2 Zeit](#dn2) · [DN3 DNS-Resolver](#dn3)
* [DW · WLAN](#dw) – CAPsMAN, Sicherheit, Kanäle, SSID-Schalter
  [DW1 CAPsMAN, Datapath, Fallback](#dw1) · [DW2 Sicherheit und Clients](#dw2) · [DW3 Kanäle](#dw3) · [DW4 SSID-Schalter und Provisioning](#dw4)
* [DU · Überwachung](#du) – Anzeige, Clients, Logs, Meldungen
  [DU1 Anzeige am Manager](#du1) · [DU2 Clients und WLAN](#du2) · [DU3 Logs](#du3) · [DU4 Meldungen und Monitoring](#du4)
* [DT · Tools und Test](#dt) – Labor, Prüfskript, Site-Daten, Browser-Werkzeuge
  [DT1 Test und Prüfung](#dt1) · [DT2 Site-Daten](#dt2) · [DT3 Browser-Werkzeuge](#dt3)
* [Archiv](#archiv) · [Alte Nummern](#alte-nummern) · [Chronik](#chronik)

## <a id="dg"></a>DG · Grundarchitektur

### <a id="dg1"></a>DG1 · Daten und Quelle

#### <a id="dg1.1"></a>DG1.1 · Datenformat: RouterOS-Arrays

*2026-09-11 · alt D3*

**Entscheidung:** RouterOS-Arrays (.rsc)

**Verworfen:** JSON + `:deserialize`

**Umsetzung:** Native Arrays, per `/import` geladen, keine Parser-Abhängigkeit.

#### <a id="dg1.2"></a>DG1.2 · Source of Truth auf dem Manager

*2026-09-11 · alt D4*

**Entscheidung:** nur auf dem Manager

**Verworfen:** Git lokal + Deploy · Git-Server im Container

**Umsetzung:** Editiert wird in `cfm/work/` auf dem Manager. Historie über Archiv-Snapshots + externen Git-Hook (DS2.4). Dieses Projektverzeichnis ist Seed/Referenz.

#### <a id="dg1.3"></a>DG1.3 · Schichten und lokaler Hook

*2026-09-11 · alt D6*

**Thema:** Geräte-Spezifika

**Entscheidung:** Schichten + lokaler Hook

**Verworfen:** nur Parameter im Hostfile

**Umsetzung:** global → Rolle → `hosts/<name>.rsc` → optional `hosts/<name>.post.rsc`. **Ergänzung:** Audit-Lauf zeigt von Hand angelegte Objekte an und kann sie gezielt als `cfm-override` markieren oder entfernen.

#### <a id="dg1.4"></a>DG1.4 · Inventar ist Metadatum

*2026-09-12 · technisch, nicht abgefragt*

`meta/inventory.rsc` (Name, Seriennummer, Rolle, Ring, MGMT-IP) wirkt ohne Release; Inhalte (`work/`) nur per Release.

#### <a id="dg1.5"></a>DG1.5 · Version des Frameworks und Prüfung auf Standortdaten

*2026-12-03 · Nachtschicht, TODO 106 (Vorbereitung des ersten Releases)*

**Frage:** Am Manager war nicht zu sehen, welcher Stand des Frameworks läuft; die Prüfung auf Standortdaten vor einem
Push lief von Hand.

**Entscheidung:** `lib/mgr-version.rsc` setzt `$cfmVersion`: im Repo die Version des nächsten Releases mit `-dev`
(SemVer, DG1.6). `tools/upload-seed.sh` hängt beim Hochladen den Git-Stand
an (`git describe` nach einem Tag `v*`, sonst der kurze Commit; „geändert“ bei nicht committeten Änderungen an
`lib/`, `roles/`, `web/`), `$cfmStatus` zeigt ihn in der ersten Zeile. Ohne Git (Release-Archiv) bleibt die
Version aus der Datei. `tools/release-check.py` liest die Muster aus den lokalen Overlays (MACs, Seriennummern,
Gerätenamen, Domains, Webhook-IDs, Schlüssel, private Netze, Standortnamen) und prüft die getrackten Dateien sowie
Nachricht und hinzugefügte Zeilen der Commits seit dem letzten Tag (ohne Tag: seit dem Upstream). Die Ausgabe nennt
Datei, Zeile und Art, nie den Wert und nie den Namen des Overlays. Allgemeine Werte: Vorlage `cfm/work/*.rsc`,
Labor, Werks-Netze, Beispiele, `tools/release-check.allow`.

**Begründung:** Ein eigenes kleines Modul lässt sich beim Upload ersetzen, ohne `mgr-core.rsc` anzufassen; es kommt wie
jedes Manager-Modul mit dem Release und vorher über `$cfmMgrFromWork` (DM1.4). Ältere Historie prüft die Prüfung
nicht: Zwei alte Fundstellen hat der Nutzer als unkritisch eingestuft (kein Umschreiben).

**Verworfen:** `export-subst` in `.gitattributes` (`$Format:%h$` stört in RouterOS-Zeichenketten) · Version in den
Status jedes Agents (die Release-Version der Site-Daten reicht dort) · Muster als Datei im Repo (wären selbst
Standortdaten).

#### <a id="dg1.6"></a>DG1.6 · Versionsschema (SemVer ab 0.9.0) und Lizenz (MPL-2.0)

*2026-12-03 · Nutzer, TODO 106*

**Frage:** Wie heißen die Releases des Frameworks, wie streng ist der Umgang mit Breaking Changes, und unter welcher
Lizenz steht das öffentliche Repo?

**Optionen (gewählt fett, Nutzer):** Version: Kalenderversion `JJJJ.MM.N` (Vorschlag der Nachtschicht) · **SemVer,
zum Üben zuerst `0.9.0` als Pre-Release, ab `1.0.0` streng**. Lizenz: **MPL-2.0** · MIT · GPL-3.0/EUPL-1.2.

**Entscheidung:** Versionen `MAJOR.MINOR.PATCH`, Tag `vX.Y.Z` auf `main`; `0.x` erscheint auf GitHub als Pre-Release.
Im Repo steht in `lib/mgr-version.rsc` der nächste geplante Stand mit `-dev`.
* *Breaking Change* heißt: Nach dem Update muss jemand von Hand etwas tun, sonst ändert sich das Verhalten oder der
  Apply scheitert. Dazu zählen Schreibweisen und Felder der Site-Daten und Hostfiles, Namen und Parameter der
  Manager-Befehle, Objekte, die cfm neu als verwaltet ansieht (z.B. RA-Einträge auf `vlan<VID>`, DR5.1), der Weg von
  Upload und Bootstrap und ein höheres `rosMin`. Nicht dazu zählen Änderungen an der Vorlage (`cfm/work/*.rsc`),
  solange bestehende Sites sie nicht übernehmen müssen, um weiter zu funktionieren (Nutzer, 2026-12-04), und der
  Wortlaut von Meldungen hinter ihrem festen Kürzel (DG1.7).
* `0.x`: Breaking Changes erhöhen MINOR (`0.9.0` → `0.10.0`), ebenso neue Funktionen; PATCH nur für Fehler. Jeder
  Bruch steht in den Notes unter „Umstellung nötig“. Auch hier nur, wenn unvermeidbar, sonst Übergang wie ab `1.0.0`
  (DG1.8).
* ab `1.0.0`: Breaking Changes nur mit einer neuen MAJOR-Version. Vorher bleibt die alte Schreibweise mindestens eine
  MINOR-Version lang lauffähig, `$cfmCheck` warnt und nennt die neue (so wie bisher bei `skipDfs` → `dfs`); entfernt
  wird sie erst mit der nächsten MAJOR-Version. Neue Funktionen erhöhen MINOR, Fehlerbehebungen PATCH.
* Lizenz MPL-2.0: `LICENSE` mit dem unveränderten Text von mozilla.org, Hinweis im README, `CONTRIBUTING.md` (DG1.7: mit `_de`-Variante)
  bittet um Rückgabe von Erweiterungen und Korrekturen. Den Hinweis aus Exhibit A trägt keine einzelne Datei; die Lizenz
  erlaubt ihn an einer Stelle, an der man ihn sucht (`LICENSE`, README).

**Begründung:** SemVer kennt jeder, die Versionsnummer sagt dann selbst, ob ein Update Handarbeit braucht. `0.9.0`
übt den Ablauf (Checkliste, Tag, Notes) ohne Zusage. Der Übergang mit Warnung macht Updates ab `1.0.0` planbar. MPL-2.0
erlaubt jede Nutzung, auch zusammen mit eigenem geschlossenem Code; wer geänderte Dateien des Frameworks weitergibt,
muss diese Änderungen offenlegen (je Datei). Rein interne Änderungen erfasst keine gängige Lizenz – dafür die Bitte
in `CONTRIBUTING.md`. Ein Kopf in jeder `.rsc` kostete Platz unter der 60-KB-Grenze und landete auf jedem Gerät.

**Verworfen:** Kalenderversion (sagt nichts über Brüche) · Start mit `1.0.0` (erst üben) · MIT (keine Pflicht zur
Offenlegung) · GPL-3.0/EUPL-1.2 (Pflicht fürs ganze Werk, schreckt eher ab).

#### <a id="dg1.7"></a>DG1.7 · Zweisprachig ab 1.0 (englisch/deutsch)

*2026-12-03 · Nutzer, TODO 106, 108*

**Frage:** Bleibt die Doku deutsch, oder wird cfm für Leser ohne Deutsch geöffnet?

**Optionen (gewählt fett, Nutzer):** alles deutsch, nur eine kurze `README.en.md` (Vorschlag der Nachtschicht) ·
**Doku und Framework mit `1.0.0` zweisprachig, neue Dokumente ab sofort englisch mit `_de`-Variante**.

**Entscheidung:** Ab `1.0.0` sind Doku und Framework englisch und deutsch. Ablage (*Nutzer, 2026-12-04*): ein
Verzeichnis je Sprache, `docs/en/` und `docs/de/`, mit gleichen englischen Dateinamen in beiden (`docs/de/DONE.md`,
nicht `ERLEDIGT.md`); was es nur in einer Sprache gibt, liegt nur dort. Sprachneutral bleiben `docs/GLOSSARY.md`,
`docs/i18n-sync.json` und `docs/release-notes/`. Ausnahme Wurzel: `README.md` und `CONTRIBUTING.md` sind englisch,
die deutsche Fassung liegt als `README_de.md`/`CONTRIBUTING_de.md` daneben; ebenso READMEs in `tools/` (zuerst
`tools/chr-lab/README.md`, 2026-12-05). Die Fassungen verlinken sich gegenseitig
oben im Dokument. Neue Dokumente beginnen ab sofort so (zuerst `CONTRIBUTING.md`/`CONTRIBUTING_de.md`). `LICENSE` gibt es nur englisch: Mozilla veröffentlicht keine
amtliche Übersetzung, maßgeblich ist der englische Text. Für deutsche Leser verlinken `CONTRIBUTING_de.md`, README und
Release-Notes die inoffizielle Übersetzung von SALTO Systems, dazu eine Kopie im Internet Archive (falls der Link
verschwindet); eine eigene Übersetzung im Repo verwarf der Nutzer, die EUPL-1.2 (amtlich deutsch) ebenso. Die bestehende deutsche Doku und die Texte des Frameworks
(Meldungen, `$cfmCheck`, Web-Oberflächen) zieht TODO 108 bis `1.0.0` nach. `0.9.0` erscheint überwiegend deutsch.
Für das Framework gilt (Nutzer, 2026-12-04):
* **Sprache je Site, keine Config-Option:** Ein Release-Skript erzeugt die `.rsc`-Dateien (und Web-Oberflächen) in
  zwei Sprachvarianten; der Admin entscheidet, welche er installiert. Auf den Geräten liegt nur eine Sprache.
* **Meldungen mit festem Kürzel:** Jede Log-Meldung beginnt mit einem festen, maschinenlesbaren Kürzel, das in beiden
  Sprachen gleich ist. Filter, Monitoring und Werkzeuge werten nur das Kürzel aus; der Text dahinter darf jederzeit
  verständlicher werden und wechselt mit der Sprache.
* **Quelle:** Schlüssel im Code, Texte in einer zentralen Tabelle je Sprache (bei Log-Meldungen ist das Kürzel der
  Schlüssel); das Release-Skript setzt die Texte ein. Eigene Feature-Module dürfen eine eigene Tabelle mitbringen.

**Begründung:** Ein öffentliches Repo mit nur deutscher Doku erreicht wenige MikroTik-Admins. Den Umbau vor `1.0.0`
zu erledigen hält ihn aus den Zusagen von DG1.6 heraus: Englische Befehlsnamen oder englische Werte in den Site-Daten
wären danach Breaking Changes. Übersetzte Meldungen sind es nicht (niemand muss nach dem Update etwas tun); was
Werkzeuge auswerten, ist das Kürzel, und das bleibt fest. Varianten aus einem Release-Skript statt einer
Config-Option halten die Dateien klein (60-KB-Grenze, Speicher der Geräte) und den Code frei von Sprachweichen. Ein Verzeichnis je Sprache hält die Links zwischen den Dokumenten in jeder Sprache gleich (`admin-guide.md#…`
übersetzt man nicht, nur den Anker), eine weitere Sprache ist ein weiteres Verzeichnis, und ein Buch je Sprache ist
schlicht `docs/<sprache>/`. Das Suffix `_de` in der Wurzel lässt die englische Fassung dort, wo GitHub sie zuerst
zeigt (`README.md`, `CONTRIBUTING.md`).

**Verworfen:** nur `README.en.md` (für die Zusage ab 1.0 zu wenig) · Sprache als Option in `global.rsc` (alle
Texte zweisprachig auf jedem Gerät) · Suffix `.en.md` für Englisch (die Hauptsprache soll den schlichten Namen
tragen) · Suffix `_de` auch unter `docs/` (zuerst gewählt, 4.12. vom Nutzer ersetzt: deutsche Dateinamen ergäben
schiefe Paare wie `ERLEDIGT.md`/`DONE.md`, jeder Link wäre beim Übersetzen umzuschreiben, mehrere Sprachen machten
`docs/` unübersichtlich; dass der Umzug alte Deep-Links bricht, kostet vor dem ersten Release am wenigsten) ·
deutsche Wurzel-Dateien unter `docs/de/` (in der Wurzel nicht zu sehen).

##### <a id="dg1.7.1"></a>DG1.7.1 · Übersetzungen abschnittsweise per Hash verfolgen (`tools/doc-sync.py`)

*2026-12-04 · Nutzer, TODO 108*

**Entscheidung:** Für jedes zweisprachige Dokument hält `docs/i18n-sync.json` je Abschnitt (Text von einer Überschrift
bis zur nächsten) den Hash jeder Sprachfassung zum Zeitpunkt der letzten Bestätigung. Ändert sich eine Fassung, meldet
`tools/doc-sync.py`, dass die anderen nachzuziehen sind; nach dem Nachziehen oder bei reinen Korrekturen bestätigt
`doc-sync.py ok` den Abschnitt. Leerzeichen und Zeilenumbrüche zählen nicht als Änderung.
* **Zuordnung ohne Anker-Markup:** Alle Fassungen haben dasselbe Gerüst aus Überschriften (Ebene, Nummer,
  Reihenfolge); das Tool prüft es. Schlüssel ist die Nummer der Überschrift, ohne Nummer Elternnummer und Position
  (`8.6/2`). Dafür sind im Admin-Guide alle `###`-Abschnitte nummeriert. Links innerhalb einer Fassung nutzen die
  automatischen Anker von GitHub, das Tool prüft, dass sie ankommen.
* **Codeblöcke** dürfen sich nur in Kommentaren unterscheiden (Warnung, kein Fehler).
* **Prüfung:** Der pre-commit-Hook warnt bei offenen Abschnitten (Commit geht durch), `tools/release-check.py` lässt
  kein Release zu, solange ein Abschnitt offen ist und keinen Hinweis trägt.
* **Release trotz fehlender Übersetzung** (vor allem für weitere Sprachen später): Ein offener Abschnitt ist erlaubt,
  wenn er in der betroffenen Fassung den Hinweis „Übersetzung ausstehend“ bzw. „möglicherweise veraltet“ mit Link auf
  die aktuelle Fassung trägt (`doc-sync.py mark`). `release-check.py` listet diese Abschnitte für die Release-Notes
  („Known issues“).
* Der Admin-Guide bleibt eine Datei je Sprache (Buch, Konvertierung nach PDF/epub/HTML).

**Begründung:** Abschnitts-Hashes zeigen genau, wo eine Fassung hinterherhinkt, ohne dass jemand Diffs von Hand
vergleicht. Ein Gerüst mit Nummern hält das Markdown lesbar; Verweise im Code („Admin-Guide 8.23“) bleiben gültig.

**Verworfen:** Anker je Überschrift (`<span id>`/`<a id>`: funktionieren auf GitHub, machen aber das rohe Markdown
schwer lesbar) · Hashes als Kommentar in jedem Abschnitt (jede Bestätigung änderte die Doku-Datei) · Hook, der den
Commit blockiert (stört beim schrittweisen Übersetzen) · Admin-Guide in Kapitel-Dateien teilen.

##### <a id="dg1.7.2"></a>DG1.7.2 · Message-IDs `cfm-XXXnnn`, Quelle nur mit Schlüsseln, Generator Pflicht, `0.9.0` zweisprachig

*2026-12-05 · Nutzer, TODO 106, 108*

**Entscheidung:**
* **`0.9.0` erscheint schon zweisprachig** (ändert DG1.7 „`0.9.0` überwiegend deutsch“): erst die Umstellung, dann
  das Release mit einem Archiv je Sprache.
* **Quelle nur mit Schlüsseln, Generator Pflicht:** Im Code stehen nur IDs mit Werten, kein Meldungstext. Jeder Weg
  aufs Gerät (`upload-seed.sh`, `$cfmMgrFromWork`, Labor, Release) baut vorher per Generator die Sprachvariante.
* **ID-Format `cfm-XXXnnn`:** `cfm-`, Bereich aus drei Großbuchstaben, drei Ziffern, z.B. `cfm-APL012` – sicher zu
  greppen, auch per RegEx, alles von cfm lässt sich nach `cfm` filtern. Werte, die eine automatische Auswertung
  braucht, schließen **direkt mit Doppelpunkt** an die ID an, vor dem freien Text, z.B.
  `cfm-WIF666:17 Radios mit identischer Frequenz in direkter Nachbarschaft (20 dB oder stärker)` – die 17 liest
  ein Werkzeug neben der ID, ohne den Text zu verstehen.
* **Benannte Platzhalter** im Text: `{host}`; der Generator baut daraus die RouterOS-Verkettung, die Reihenfolge ist
  je Sprache frei; fehlende oder überzählige Namen sind ein Fehler.
* **Sichtbare ID** bei allem, was eine Meldung ist: RouterOS-Log (auch Plan-Zeilen aus `$cfmLog`), Fehler und
  Warnungen von `$cfmCheck`, Benachrichtigungen. Ohne ID: Tabellen, Hilfe, Web-Oberflächen. Das Log-Präfix `cfm: `
  entfällt (die ID beginnt mit `cfm-`).
* **Bereiche nach Funktion** (z.B. APL, CHK, WIF, DNS, ONB, BKP, REL, LEA), Liste in der Doku; IDs werden nie neu
  vergeben, ändert sich die Bedeutung, gibt es eine neue ID. Maschinenwerte dort, wo heute schon Tests, Werkzeuge,
  HA oder der Monitor Werte aus dem Text lesen, und sonst überall, wo es sprachlich passt.
* **Sprachwahl:** Datei `lang` im Site-Overlay (`de`/`en`, `new-site.py` fragt), `--lang` überschreibt, ohne beides
  bricht `upload-seed.sh` ab. Die Standorte des Nutzers bleiben deutsch.
* **Web-Oberflächen** wie `.rsc`: Marker in den Quellen unter `tools/editor`, Texte beim Bauen eingesetzt, kein
  Sprachschalter im Browser.
* **Werkzeuge (`tools/`)** über dieselbe Tabelle, Sprache zur Laufzeit: `--lang`, sonst `CFM_LANG`, sonst `lang` der
  Site, sonst die Locale (`de_*` → de, sonst en).
* **Feature-Module** bringen ihre Tabelle neben dem Modul mit (`lib/<rolle>.<feature>.<sprache>.tsv`), ihre IDs
  beginnen mit `X` (z.B. `cfm-XFB001`).
* **Release-Archiv** je Sprache, fertig gebaut (keine Marker), Werkzeuge mit allen Tabellen, die Doku immer in allen
  Sprachen (Verweise auf eine noch nicht übersetzte Fassung bleiben gültig).
* **Meldungskatalog** `docs/<sprache>/messages.md`, aus den Tabellen erzeugt; der Abschnitt „Framework output“ in
  GLOSSARY.md entfällt, der Guide zitiert Meldungen mit ID.
* **Deutsche Texte** beim Umstellen: Offensichtliches gleich glätten, schwierigere Fälle als Liste zur Entscheidung.
  Englisch nach GLOSSARY und MikroTik-Begriffen, Zweifelsfälle als Liste. Code-Kommentare: neue und geänderte
  englisch, der Rest später (TODO; *erledigt 2026-12-25, [DG1.7.4](#dg1.7.4)*).
* **Deutsche Befehls- und Parameternamen:** alle auflisten; was nur der Nutzer direkt aufruft (nicht der übrige
  Code), gleich englisch, der Rest nach Entscheidung.

**Umsetzung (Nachtschicht 5./6.12.):** `tools/i18n.py` (Generator, `check`, `catalog`, `text --re/--ere` für das
Labor), Tabellen `cfm/i18n/de.tsv`/`en.tsv` und je Feature-Modul; `upload-seed.sh` baut beim Hochladen,
`tools/release-build.py` die Archive (`release-lang` im Archiv, `upload-seed.sh` lehnt dann eine andere Sprache
ab). Benachrichtigungen tragen die ID der Meldung in `msg`/`text` (Auswertung weiter über `ev`/`key`). Die
Zustände der Links in `$cfmLinks` und `netzplan.csv` sind feste englische Codes (`ok`, `new`, `missing`,
`external`, `oneway`), die Anzeige übersetzt. `$cfmRelease` lehnt Dateien unter `work/` ab, die noch Marker enthalten
(von Hand aus dem Git-Baum kopiert). Umbenannt, weil nur vom Admin aufgerufen: `$cfmSniff dauer=` → `duration=`.
Werkzeuge nehmen ihre Texte aus denselben Tabellen (Bereiche `T..`; Shell `tools/i18n.sh`, Python
`i18n.tool_lang`/`translator`, längere Vorlagen in `tools/templates/<name>.<sprache>.*`); Sprache: `--lang`,
`CFM_LANG`, `lang` des Overlays, `release-lang` des Archivs, Locale. Übersetzt sind bisher die Werkzeuge des
Einstiegs (upload-seed, pull-site, lower-names, new-site, wifi-sign, pcap-ziele, wg-client-setup, upgrade-mirror);
*seit `0.9.1` alle ([DG1.7.3](#dg1.7.3)); `tools/i18n.py` und die Build-Skripte von Editor und Wizard (2026-12-08)
antworten in `CFM_LANG` bzw. der Locale, weil `--lang` dort die Zielsprache ist.*
Offen zur Entscheidung (deutsche Namen, die Code, Home Assistant oder Werkzeuge lesen): TODO 108.
*Entschieden 2026-12-05 (Nutzer):* Maschinenwerte und Optionen der Werkzeuge werden grundsätzlich englisch, auch die
der NetBox-Werkzeuge. Soll/Ist heißen `intended`/`live` (NetBox-Abgleich: Plan in NetBox, `intended` in den
Site-Daten, `live` an den Geräten; `cfm-fleet`-Schlüssel `soll`/`ist` → `intended`/`live`). Umlaute: Die deutsche
Tabelle schreibt einheitlich mit Umlauten, der Generator setzt Texte in `:log` und `:error` beim Bauen in `ae`/`oe`/`ue`/`ss`
um (Remote-Syslog macht aus Nicht-ASCII `?`, DU3.4; auch `:error` landet aus Scheduler und SSH im Log), alle
anderen Ausgaben behalten die Umlaute.

*Umgesetzt 2026-12-05:* Log-Kontext für die Umschrift sind `:log …`, `:error` und die Hüllen `$cfmLog`/`$cfmWarn`
(`tools/i18n.py`, Zeichen ohne Umschrift sind ein Fehler beim Bauen); *seit 2026-12-08 (TODO 111)* bekommen die Hüllen
beim Bauen keine Umschrift mehr (nur die Prüfung), sie setzen selbst zur Laufzeit um (`$cfmAsc`, dieselbe Tabelle,
Test in `i18n-test.py`) – so zeigt der Probelauf Umlaute; Muster fürs Labor (`text_re`) treffen beide
Schreibweisen. Englisch wurden: Webhook-`ev`/`key` `silent`/`license`, alle Schlüssel von `cfm-fleet`
(`count`, `updated`, `devices`, `messages`, `silent`, `since`, `intended`, `live`, `rosNew`, `license`;
`cfm_fleet.py` liest alte Manager mit, offene Meldungen in `notify.dat` zieht der Manager still um),
`state/topology.*` statt `netzplan.*` samt CSV-Kopf, WLAN-Plan `wide`, Lease-Protokoll `RESULT ok|error:`,
`LEASE exists|removed`, `RELEASE no` (Gründe aus der Tabelle; beide Werkzeuge lesen auch das alte Protokoll),
Optionen der NetBox- und Entwicklerwerkzeuge (alte deutsche als Alias, NetBox bis 1.0.0 mit Warnung; *seit 1.0.0
entfernt, Nutzer 2026-12-10*).
Bewusst geblieben: `portSwitch` `normal`/`alt` (englisch lesbar, in Hostfiles und Skriptnamen), Beispielnamen der
Vorlage (Daten des Nutzers, keine Schlüssel).

*Nachtrag 2026-12-07 (TODO 115, Hardware):* Ein Tabellentext, der erst in einer Variablen landet und dann ins Log geht
(Fehlergrund des Onboardings, Text der DNS-Freischaltung), behielt die Umlaute (Graylog: `best??tigt`). Die
DNS-Zeile nennt die Texte jetzt im Log-Aufruf selbst; am Manager schreibt `$cfmAsc` (`lib/mgr-core.rsc`, gleiche
Umschrift wie der Generator) solche Werte zur Laufzeit um (`cfm-ONB066`, `-ONB079`, `-ONB092`, `cfm-NTF004`). Die
Regel bleibt „Generator“; `$cfmAsc` nur, wo er nicht hinsieht.

**Begründung:** Eine Quelle für alle Texte, kein Deutsch im Code und keine Gefahr, dass Code und Tabelle
auseinanderlaufen; der Bauschritt ist ohnehin nötig, weil auf dem Gerät nur eine Sprache liegt. Maschinenwerte
direkt an der ID machen Auswertungen sprachunabhängig.

**Verworfen:** `0.9.0` deutsch und die Umstellung erst danach (Vorschlag) · Code bleibt deutsch lauffähig, Englisch per
Ersetzung (Text doppelt, Ersetzen fehleranfällig) · `[APL012]` (Vorschlag; schlechter zu filtern) · Ziffern-IDs wie
`E1201` (nicht sprechend) · nummerierte Platzhalter `{1}`.

##### <a id="dg1.7.3"></a>DG1.7.3 · `0.9.1`: englische Namen mit Weiterleitung, Einzeldatei-Werkzeuge mit eingebettetem Textblock

*2026-12-06 · Version und NetBox-Namen: Nutzer (Befragung vor der Nachtschicht); Textblock: technisch, nicht abgefragt –
zur Bestätigung*

**Frage:** Welche Version tragen die Umbenennungen des NetBox-Rests (TODO 108), und wie kommen Werkzeuge an ihre Texte,
die als einzelne Datei auf einem anderen Host laufen (NetBox-Skript unter `/opt/cfm`, `cfm-lease-pve.py` auf dem
PVE-Host, Home-Assistant-Skripte, Zertifikats-Signer, `cfm-git-sync`, `cfm-lease.sh`)?

**Entscheidung:** Version **`0.9.1`**, kein Minor-Sprung: Die alten Dateinamen `netbox-abgleich.py`/`netbox-uebernahme.py`
leiten bis `1.0.0` mit Warnung weiter, die Custom Fields `cfm_ist_*` benennt der erste `--live`-Lauf in
`cfm_live_*` um (NetBox zieht die Werte mit), Skript- und Jobnamen *cfm-Abgleich*/*cfm-Ist* bleiben – nichts bricht
ohne Vorwarnung (DG1.8). Nur Auswertungen von `--json` sehen neue Schlüssel; das steht unter „Umstellung nötig“.
Einzeldatei-Werkzeuge tragen zwischen `# --- cfm-i18n:` und `# --- cfm-i18n end ---` einen von `tools/i18n.py embed`
erzeugten Block mit den Texten ihrer IDs in allen Sprachen und `T()` (Python) bzw. `T` (Shell); `i18n.py check`
meldet einen veralteten Block (auch in der CI). Die Sprache kommt aus `--lang`, `CFM_LANG` (auch in der
Konfigurationsdatei des Werkzeugs, NetBox: `"lang"` in `/etc/cfm-netbox.json`) oder der Locale. `tools/i18n.py`
selbst bleibt deutsch (es meldet Fehler der Tabellen, aus denen es sonst lesen müsste).

**Verworfen:** Tabellen mitkopieren (zweite Datei je Host, Pfad je Installation verschieden) · Werkzeuge auf diesen
Hosts nur englisch (deutsche Admins lesen dort Fehler) · `0.10.0` wegen der Umbenennungen (Nutzer: alte Namen gehen
weiter).

**Umsetzung:** `tools/i18n.py embed` (Python und Shell), Bereiche TNC/TNI/TNA/TNX (NetBox), TWB, TCS/TCA, THA, TLP,
TGS, TLC, TRC, TRL, TFM, TDS. Doku: `tools/README.md` englisch, deutsch `tools/README_de.md` (wie `chr-lab/`);
`docs/en/` um ROUTEROS-QUIRKS, RADIUS, NETINSTALL und TEST-STATUS ergänzt – TEST-STATUS englisch nur mit Überblick,
Geräten und „Offen auf Hardware“ (Nutzer), die Verlaufsabschnitte verweisen auf die deutsche Fassung.

*Nachtrag 2026-12-10 (Nutzer, Plan 1.0):* 0.9.1 erscheint noch eigens vor 1.0.0. Mit 1.0.0 entfallen die Aliase wie
angekündigt: `netbox-abgleich.py`/`netbox-uebernahme.py`, die deutschen Optionen der NetBox-Werkzeuge (`old_options`,
TNC076/TNC077) und die stillen Aliase `--alle` (`feature-module.py`, `wlan-btm.py`), `--regeln` (`rsc-check.py`),
`--seit`/`--nur-baum` (`release-check.py`). Später wäre das ein Breaking Change mit neuer MAJOR-Version (DG1.6).
Bleiben, weil sie alte Daten lesen statt alte Aufrufe anzunehmen: `cfm_fleet.py` liest alte Manager, die Lease-Werkzeuge
das alte Protokoll, der Manager räumt `netzplan.*` weg, der erste `--live`-Lauf benennt `cfm_ist_*` um.
*Nachtrag 2026-12-15 (Nutzer, Review für 1.0):* Auch diese entfallen, 1.0 setzt 0.9.1 voraus (Chronik „Review für
1.0“, Release-Notes 1.0 „Umstellung nötig“).

##### <a id="dg1.7.4"></a>DG1.7.4 · Code-Kommentare englisch, Vorlagen zweisprachig

*2026-12-25 · Nutzer, TODO 133*

**Frage:** Die Kommentare im Code sind überwiegend deutsch, neue sollten schon englisch sein (DG1.7.2). Bleibt es bei
der Mischung? Und in welcher Sprache stehen die Kommentare der Dateien, die der Admin selbst bearbeitet?

**Optionen (gewählt fett):** so lassen, nur neue englisch · alles auf einmal englisch · **alles auf einmal englisch, dazu
die Vorlagen in der Sprache des Standorts**.

**Entscheidung:**
* **Kommentare und Docstrings im Code sind englisch**, überall außerhalb von `docs/` und der Site-Daten: `lib/`, `roles/`,
  Bootstrap, Werkzeuge samt Tests, Editor, Wizard, Labor, CI. DECISIONS und TODO bleiben deutsch.
* **Vorlagen** (`cfm/work/*.rsc`, `cfm/work/hosts/`, `cfm/meta/inventory.rsc`, Kopf von
  `bootstrap/bootstrap-manager.rsc`) tragen ihre Kommentare in beiden Sprachen: ganze Zeilen als `#de …` und `#en …`, am
  Ende einer Code-Zeile `;#de … ;#en …`. Auf den Manager, in eine neue Site und ins Release-Archiv kommt nur die Sprache
  des Standorts, als normaler Kommentar.

**Umsetzung:** `tools/i18n.py` (`lang_lines`) löst die Sprachzeilen auf, wo auch die Meldungen eingesetzt werden:
`build`, `expand`, `new-site.py`, Wizard (`tools/sitewizard.py`, Vorlagen je Sprache eingebettet). `i18n.py check` meldet
einen Kommentar, dem eine Sprache fehlt. Übersetzt wurde dateiweise; der Code ohne Kommentare ist vorher und nachher
verglichen. `# rsc-check: allow <regel>` ersetzt `erlaubt`, und die Regeln heißen englisch, z.B. `file-size` statt
`dateigroesse`, `missing-global` statt `global-fehlt` (Liste: `rsc-check.py --rules`, `OLD_NAMES`). Die alten Schreibweisen
gelten in Ausnahmen weiter (Site-Daten). Namen von Funktionen, Variablen und Tests in den Python-Werkzeugen bleiben teils
deutsch (Nutzer 2026-12-25).
`upload-seed.sh` hängt bei nicht committetem Framework-Code `modified` statt `geändert` an die Version.

**Begründung:** Seit 0.9.0 gibt es Doku und Meldungen in beiden Sprachen; wer mitentwickelt oder einen Fehler sucht, traf
aber weiter auf deutsche Erklärungen. Kommentare in zwei Sprachen im Code selbst liefen auseinander; bei den kurzen Köpfen
der Vorlagen ist das überschaubar, und nur sie liest auch, wer nicht entwickelt.

**Verworfen:** Vorlagen je Sprache als eigene Datei (die Daten stünden doppelt) · Kommentare der Vorlagen als IDs in den
Tabellen (im Git-Baum nicht mehr lesbar).

#### <a id="dg1.8"></a>DG1.8 · Gepflegt für Dritte; Name `cfm` im Code, `mikrotik-fleetmanager` als Repo

*2026-12-04 · Nutzer, TODO 106*

**Frage:** Erscheint cfm „so wie es ist“, oder wird es für andere gepflegt (Issues, Umstellungshinweise)? Bleiben
die zwei Namen `cfm` (Code) und `mikrotik-fleetmanager` (Repo)?

**Optionen (gewählt fett, Nutzer):** „so wie es ist“, ohne Zusage · **für Dritte gepflegt: möglichst keine Breaking
Changes, gute Umstellungshinweise, Issues nach bestem Bemühen beheben**. Name: **beide behalten** · Repo nach `cfm`
umbenennen · Code umbenennen.

**Entscheidung:**
* **Zusage:** cfm wird so gepflegt, dass Dritte es einsetzen können. Breaking Changes (Definition DG1.6) sind auch in
  `0.x` die Ausnahme: Zuerst wird geprüft, ob die alte Schreibweise mit Warnung von `$cfmCheck` weiterlaufen kann, wie
  ab `1.0.0` vorgeschrieben. Ist ein Bruch unvermeidbar, steht er in den Notes unter „Umstellung nötig“: was sich
  ändert, wer betroffen ist (woran man es erkennt, möglichst mit Meldung von `$cfmCheck`) und die Schritte zum
  Umstellen. Issues werden nach bestem Bemühen behoben, ohne zugesagte Fristen; Fehlerbehebungen erscheinen als
  PATCH-Release.
* **Name – zwei Ebenen:** **mikrotik-fleetmanager** ist das Gesamtprojekt (Repo): das Config-Management auf den
  Geräten und die Werkzeuge und Schnittstellen drumherum (`tools/`, Editor, NetBox, Home Assistant, Zertifikate,
  CHR-Labor). **cfm** („config manager“) ist nur das Config-Management innerhalb der Flotte: Manager, Agent, Rollen,
  Befehle `$cfm…`, Ordner `cfm/` auf den Geräten; `cfm:<key>` an einem Objekt heißt „config-managed“. README,
  `CONTRIBUTING` und Release-Notes erklären das gleich am Anfang, damit niemand zwei Projekte vermutet.

**Begründung:** Kollegen haben den Link schon; wer das Framework einsetzt, verlässt sich auf Updates ohne
Überraschung. Den Code umzubenennen wäre selbst ein Breaking Change an jeder Site (die Kommentare `cfm:<key>` sind
die Schlüssel des Reconcilers, die Befehle stehen in Skripten und in Home Assistant). Der Repo-Name sagt, wofür es
ist; eine kurze Form braucht der Code (60-KB-Grenze, Tippen auf der Konsole).

**Verworfen:** „so wie es ist“ (passt nicht zum Anspruch) · Repo umbenennen (Link ist weitergegeben; GitHub leitet
zwar um, aber Verweise in Mails und Notizen veralten) · Kurzform `mfm` passend zum Repo (Nutzer erwogen: über 12 000
Stellen in 182 Dateien, 242 Befehle, auf jedem Gerät die Schlüssel `cfm:<key>` des Reconcilers – ein vermeidbarer
Bruch an jeder Site, DG1.8) · `cfm` als „config fleet manager“ lesen (ergibt keinen Sinn, Nutzer).

#### <a id="dg1.9"></a>DG1.9 · Framework-Code ohne Kommentare auf den Geräten

*2026-12-15 · Nutzer (Review für 1.0, TODO 125)*

**Frage:** Ein Drittel des Framework-Codes sind Kommentare (245 von 768 KB), und sie gehen auf jedes Gerät. Die
größten Dateien liegen gebaut bei rund 50 KB, die Grenze von `/file get` ist 60 KB. Auslagern in weitere Dateien
oder Kommentare beim Upload entfernen?

**Entscheidung:** `tools/upload-seed.sh` entfernt nach `rsc-check` in `lib/` und `roles/` Kommentare und
Einrückung (`tools/rsc-strip.py`), standardmäßig; `--keep-comments` lädt sie mit hoch, etwa zum Debuggen direkt auf
einem größeren Router. Kommentarzeilen werden zu Leerzeilen, damit die Zeilennummern in Fehlermeldungen von
RouterOS zur Quelle passen. Die Dateien müssen auch mit Kommentaren unter 60 KB bleiben (`rsc-check`,
`footprint.py` messen mit Kommentaren). Site-Daten behalten ihre Kommentare (Doku des Nutzers, der Manager ist ihre
Quelle, `pull-site.sh` holt sie zurück).

**Verworfen:** Dateien weiter aufteilen (TODO 125, mehr Ladecode, die Kommentare blieben auf den Geräten) ·
Kommentarzeilen ganz löschen (spart nur 3 KB mehr, die Zeilennummern passten nicht mehr) · schon im Release-Archiv
entfernen (das Archiv ist auch zum Lesen da).

**Umsetzung:** `rsc-strip.py` lässt Strings über mehrere Zeilen und Fortsetzungszeilen unverändert und prüft je
Datei, dass die Token-Folge von `rsc-check.py` gleich bleibt; sonst bleibt die Datei, wie sie ist, und der Upload
bricht ab. Beispieldaten: lib + roles 786 → 530 KB, Switch 188 → 130 KB, `mgr-core.rsc` 48,6 → 28,1 KB,
`agent.rsc` 47,2 → 28,2 KB (de). Labor: wie jeder Upload über `upload-seed.sh`.

*Nachtrag (Nutzer, am selben Tag):* Lange Kommentare im Framework-Code gekürzt (mit Kommentaren jede Datei unter
50 KB), Wissen daraus nach ROUTEROS-QUIRKS. Die Config-Vorlagen (`cfm/work/*.rsc`) tragen statt der Erläuterungen nur
noch einen Kopf mit Verweis auf den Admin-Guide (4.1–4.8) und die Fallen beim Bearbeiten (Vault, leeres Array,
Kommentare im Array); sie gehen als Site-Daten auf jedes Gerät. Beispieldaten: Switch 188 → 103 KB.

#### <a id="dg1.10"></a>DG1.10 · Update auf 1.0 nur von 0.9.2

*2026-12-25 · Nutzer (Review für 1.0)*

**Frage:** Welche Übergänge von älteren Ständen trägt 1.0 noch mit?

**Entscheidung:** Nur den von 0.9.2. `tools/upload-seed.sh` prüft das und bricht sonst ab, mit Verweis auf 0.9.2
(`TUP043`). Maßgeblich ist, was die Geräte bekommen haben: die Versionen in `meta/rings.dat` und deren
`lib/mgr-version.rsc` im Archiv. Steht ein Ring noch auf einem älteren Stand, gilt das auch als zu alt. `0.9.2-dev` zählt
als 0.9.2. Ein Manager ohne `rings.dat` ist neu und wird nicht geprüft.

**Umsetzung:** Entfernt sind `tools/lower-names.sh` samt Prüfung und Rückfällen (DM1.3.1), der Umstieg weg von
`slaves-static` mit `cfm-apfollow` (DW1.12), der Rückfall auf Versionen ohne `mgr-mf.rsc` (DG2.5), das Räumen von
`flash/cfm` aus 0.9.1 (DG4.7) und die Frage nach dem alten Lader in `upload-seed.sh`.

### <a id="dg2"></a>DG2 · Release und Verteilung

#### <a id="dg2.1"></a>DG2.1 · Verteilung: Pull mit Push-Trigger

*2026-09-11 · alt D1*

**Entscheidung:** Pull + Push-Trigger

**Verworfen:** reiner Push per SSH · HTTPS-Pull aus Container

**Umsetzung:** Geräte holen per SFTP (Scheduler + Boot), der Manager stößt per `/system ssh-exec` sofort an. **Ergänzung:** Die aktive Config jedes Geräts (Export) liegt zentral in `state/<name>/`. *Umsetzung angepasst:* Der Manager holt Status und Export ab (Manager-Tick, `mgrTick`, Standard 10 min), weil ein Upload durch die Geräte die Policy `write` erfordern würde und damit SSH-Konfigurationsrechte am Manager.

#### <a id="dg2.2"></a>DG2.2 · Explizites Release

*2026-09-11 · alt D5*

**Entscheidung:** explizites Release

**Verworfen:** automatisch nach Ruhezeit

**Umsetzung:** `$cfmRelease` prüft Syntax, friert `work/` als `archive/<ver>/` ein, erzeugt Manifeste, triggert Push. Halbfertige Edits kommen nie an.

#### <a id="dg2.3"></a>DG2.3 · Schutz vor kaputter Config: Canary-Ringe, Backup, Watchdog

*2026-09-11 · alt D8*

**Entscheidung:** Canary-Ringe + Backup/Watchdog

**Verworfen:** Backup + Watchdog · nur Pre-Apply-Export

**Umsetzung:** Ring 0 → 1 → 2. Promotion automatisch nach Erfolg + Soak-Zeit oder manuell (`$cfmPromote`). Pro Gerät: Backup vor Apply, Watchdog-Rollback per `/system backup load`, Version wird als `bad` gemerkt.

#### <a id="dg2.3.1"></a>DG2.3.1 · Watchdog neben einem laufenden Apply

*2026-12-15 · Nutzer (Review für 1.0)*

**Frage:** Der Watchdog startet vor dem Import und läuft als einziger Lauf ohne die Sperre gegen parallele Läufe.
Dauert ein Apply länger als das Intervall (langsame Geräte, große Konfiguration), lief er mitten im Apply: Ist der
Manager in dem Moment nicht erreichbar, lädt er das Backup, während der Apply noch schreibt, und beide schreiben
`state.json`.

**Entscheidung:** Läuft noch ein Apply, setzt der Watchdog einmal aus (`cfmWdSkip`, Meldung `cfm-APL074`); beim
nächsten Feuern des Schedulers, ein Intervall später, handelt er in jedem Fall.

**Verworfen:** so lassen · Watchdog erst nach dem Import starten (ein hängender Import bliebe ohne Rollback) · nur als
TODO

**Begründung:** Ein langsamer, aber gesunder Apply wird nicht mehr mittendrin zurückgerollt. Ein hängender Apply wird
weiter zurückgerollt, aber erst nach bis zu doppelt so langer Zeit (Standard 10 statt 5 min). Das steht im
Admin-Guide beim Ablauf des Agents, bei `watchdog` und in der Fehlertabelle (Nutzer).

#### <a id="dg2.3.2"></a>DG2.3.2 · Fälliger Reapply erst im Trockenlauf

*2026-12-25 · Nutzer (Review für 1.0: Flash schonen)*

**Frage:** Der regelmäßige Reapply (`reapply`, Standard 24 h) schrieb auf jedem Gerät täglich eine Sicherung von bis zu
1 MB, auch wenn nichts abwich.

**Entscheidung:** Ist nur der Reapply fällig und das Manifest unverändert, importiert der Agent zuerst im Trockenlauf.
Weicht nichts ab, ist der Reapply damit erledigt (`cfm-APL081`), ohne Sicherung, Watchdog und Schreibzugriffe. Weicht
etwas ab, folgt der normale Apply mit Sicherung. Gehört ein `<gerät>.post.rsc` zum Gerät, wird immer angewendet: Seine
Befehle kennt der Trockenlauf nicht.

**Verworfen:** seltener anwenden (Abweichungen blieben länger stehen) · Sicherung in den RAM (nach einem Stromausfall
fehlte sie für den Rollback).

#### <a id="dg2.4"></a>DG2.4 · Archiv und Release-Prüfung

*2026-09-12 · technisch, nicht abgefragt · alt D27*

**Status:** teilweise geändert durch DG4.1 (2026-10-01): `archiveKeep` standardmäßig 5.

**Umsetzung:** Nach jedem Release (und auf dem Backup-Spiegel) bleiben die letzten `archiveKeep` Versionen (10, seit DG4.1 Standard 5) plus alle, die ein Ring nutzt oder ein Gerät meldet (angewendet, ausstehend, als fehlerhaft markiert). `$cfmCheck` prüft `work/` inhaltlich: VLANs/Zonen aus Profilen, WLAN, `policy`, `mgmtAccess` und Hostfiles; unbekannte Port-Profile; doppelte MGMT-IPs; Rollen ohne Datei. Fehler stoppen das Release, `force=yes` übergeht sie (`$cfmRollback` setzt es selbst); fehlende Hostfiles sind Warnungen.

##### <a id="dg2.4.1"></a>DG2.4.1 · `$cfmCheck` gibt das Ergebnis selbst aus

*2026-11-16 · technisch, Vorschlag aus TODO 83 (Nutzer: umsetzen)*

**Frage:** `$cfmCheck` lieferte nur `{"err"=…;"warn"=…}` zurück. Direkt im Terminal aufgerufen erschien nichts, auch bei
Fehlern; Rollout-Pläne verlassen sich aber auf „`$cfmCheck` ohne Fehler“ (Befund beim Rollout an beiden Standorten,
2026-11-13).

**Entscheidung:** `$cfmCheck [dir=…] [quiet=yes]` gibt Warnungen, Fehler und eine Zeile „Prüfung: N Fehler, M
Warnungen“ aus und liefert das Ergebnis weiter zurück. Interne Aufrufer mit eigener Ausgabe übergeben `quiet=yes`
(`$cfmRelease`, `$cfmPlan`, Editor „Prüfen“). Die Prüfung selbst heißt jetzt `$cfmCheckRun`; der Rahmen gibt so auch
beim vorzeitigen Ende („Daten in work/ nicht ladbar“) aus.

**Verworfen:** eigener Befehl zum Anzeigen (`$cfmCheckShow`) – der dokumentierte Name bliebe die Falle.

**Folge:** Das erste Release nach dem Framework-Update läuft noch mit dem installierten `$cfmRelease` ohne `quiet=yes`
und lädt den Prüfer aus `work/` – Warnungen und Fehler erscheinen dann einmal doppelt. Labor: `e2e.sh` Schritt 7.

#### <a id="dg2.5"></a>DG2.5 · Manifest-Bau mit den Regeln der jeweiligen Version

*2026-10-11 · alt D70*

**Frage:** Woher der Manifest-Bau seine Regeln nimmt

**Entscheidung:** Je Version aus dem Archiv: `lib/mgr-mf.rsc` (`$cfmMfWant`), `$cfmManifests` lädt das Modul der Version, die ein Gerät bekommt (`archive/vN`, beim Probelauf `plan/`)

**Verworfen:** nur das Modul der neuesten Version für alle Ringe · nur `$cfmRelease` lädt aus `work/` (wie der Prüfer, DG4.1)

**Begründung:** Neue Dateien, die eine Rolle braucht, wirken genau ab der Version, die sie mitbringt, auch wenn der installierte Manager-Code älter ist. Das Canary-Prinzip gilt damit auch für den Manifest-Bau: Ein Fehler im Modul trifft nur die Ringe auf dieser Version. Je Aufruf höchstens drei kleine Imports. Versionen ohne das Modul baut die installierte Fassung (Skript `cfm-mgr-mf`), fehlt auch die (Übergang), die der neuesten Version. Die Regeln bleiben abwärtskompatibel (Dateien, die ältere Versionen nicht haben, sind optional). Scheitert das Modul, bleiben die Manifeste dieser Version unverändert (Warnung im Log). Übergang von älterem Manager-Code: TODO 47, Handgriff jetzt vor **jedem** Release und Promote, bis der Manager die Version selbst hat

*Nachtrag 2026-12-25:* Jede Version ab 0.9.2 bringt `mgr-mf.rsc` mit, der Rückfall auf die installierte Fassung oder die
der neuesten Version ist entfernt (DG1.10).

#### <a id="dg2.6"></a>DG2.6 · Erzwungener Apply löscht `bad`

*2026-10-28 · technisch, nicht abgefragt*

`$cfmPush host=<g> force=yes` wandte eine als fehlerhaft markierte Version an, `bad` blieb stehen – `$cfmStatus` zeigte „bad vN ok“, die Meldung `apply:<g>` blieb offen und der tägliche Reapply übersprang die Version. Der Agent löscht `bad` jetzt nach einem erfolgreichen Apply derselben Version. Labor: `e2e.sh` Schritt 7.

### <a id="dg3"></a>DG3 · Apply-Engine

#### <a id="dg3.1"></a>DG3.1 · Daten und Reconciler mit Tags

*2026-09-11 · alt D2*

**Thema:** Apply-Engine

**Entscheidung:** Daten + Reconciler mit Tags

**Verworfen:** idempotente Befehlsskripte · Full-Rebuild per Reset

**Umsetzung:** Jedes verwaltete Objekt trägt `comment="cfm:<typ>:<key> …"`. Getaggte Objekte ohne Datensatz werden entfernt (VLAN löschen = Zeile löschen). Ungetaggte Objekte werden nie angefasst.

#### <a id="dg3.2"></a>DG3.2 · Reihenfolge-sensitive Listen als Block

*2026-09-12 · technisch, nicht abgefragt*

Reihenfolge-sensitive Listen (Firewall/NAT) werden als Block verwaltet. Bei geänderter Signatur wird der neue Block zuerst eingefügt und dann der alte entfernt (kein Moment ohne Regeln).

#### <a id="dg3.3"></a>DG3.3 · Werte nie in Code-Strings

*2026-09-12 · technisch, nicht abgefragt*

Der Reconciler erzeugt Kommandos per `:parse`, übergibt aber alle Werte als Variablen (`name=($P->"name")`). Dadurch gibt es kein Quoting/Escaping und keine Injection über Daten (SSIDs mit Leerzeichen/Anführungszeichen).

#### <a id="dg3.4"></a>DG3.4 · Probelauf gegen `work/`

*2026-09-13 · alt D29*

**Entscheidung:** Probelauf gegen work/

**Verworfen:** gegen freigegebene Version · nur Datei-Diff

**Umsetzung:** `$cfmPlan host=…` legt einen Schnappschuss `plan/` samt signiertem Plan-Manifest an. Das Gerät führt die Rollen mit `cfmDry=true` aus: `cfmRun` überspringt add/set/remove, die Meldungen des Reconcilers (mit Werten) sind der Plan. `*.post.rsc` wird übersprungen, direkte Befehle in Rollen sind mit `$cfmDry` abgesichert. Damit die cfm-Objekte der `*.post.rsc` nicht als verwaist erscheinen, merkt sich der echte Apply ihre Schlüssel (`cfm/post.json`, nur die Schlüssel, die erst diese Datei gesehen hat); der Probelauf derselben Datei behält genau diese. Start per `:execute`, Ergebnis per SFTP (ssh-exec bricht lange Befehle ab).

*Nachtrag 2026-11-22 (TODO 6):* Eine Datei fasst höchstens 61 439 Byte (ROUTEROS-QUIRKS). Ein längerer Plan (z.B. Erst-Apply eines Routers) ließ den Agent beim Schreiben scheitern, und der Manager meldete nach 3 min nur „keine Antwort“. Jetzt kürzt der Agent die Meldungen an einer Zeilengrenze bei 56 000 Zeichen („... gekuerzt: n weitere Zeilen“), die Summe `add/rem/set` darunter zählt weiter alles. Bleibt die Antwort aus, nennt `$cfmPlan` den letzten cfm-Fehler aus dem Log des Geräts – bei `contents too long` mit dem Hinweis, dass der installierte Agent erst nach dem nächsten Release kürzt (der Probelauf läuft immer mit dem Agent des Geräts).

### <a id="dg4"></a>DG4 · Code-Umfang und Laufzeit

#### <a id="dg4.1"></a>DG4.1 · Dateizugriff über den Namen

*2026-10-01 · technisch, nicht abgefragt · alt D59*

**Frage:** Dateizugriffe im Manager-Tick und beim Apply (TODO 21)

**Entscheidung:** Bekannte Dateinamen per `/file/get <Name>` statt `/file/find`; `cfmMB` merkt sich die Ablage je Sitzung; `archiveKeep` standardmäßig 5; `$cfmRelease` lädt den Prüfer aus `work/`

**Verworfen:** weiter suchen und nur das Archiv verkleinern

**Begründung:** `/file/find` wertet jede Datei in `/file` aus (Hardware ~0,2 ms je Datei; CHR mit 600 Dateien 8 ms je Suche), `/file/get <Name>` braucht 0,05 ms. `cfmRead`/`cfmWrite`/`cfmFileEx` und alle Prüfungen auf einen bekannten Namen greifen deshalb direkt zu; `cfmMB` merkt sich die Ablage je Sitzung (`cfmMBv`). Suchen per Regex bleiben, wo mehrere Dateien gemeint sind (Release, Archiv, Spiegel). `archiveKeep` ist jetzt standardmäßig 5. `$cfmRelease` lädt den Prüfer (`lib/mgr-check.rsc`) aus `work/`, bevor er prüft: Nach einem Framework-Update kannte der installierte die neuen Kennzeichen nicht und hielt das erste Release auf (`force=yes` nötig). Der Prüfer nutzt deshalb nur Helfer, die es auch in älteren Manager-Modulen gibt. Nachtrag 2026-10-11: Auf den Geräten greifen jetzt auch `base` (Prüfung auf `authorized_keys.<user>`) und der Agent (Flash-Ablage) über den Namen zu. Beim Apply war die Dateisuche aber nicht der Zeitfresser, sondern die SFTP-Abrufe mit je mindestens 1 s: Der Agent lädt nur noch geänderte Dateien (DG4.4).

#### <a id="dg4.2"></a>DG4.2 · Datei-Existenz nur mit nicht leerem Namen

*2026-10-04 · technisch, nicht abgefragt*

Im Labor gefunden und behoben (2026-10-04): Eine gelöschte Datei liefert `/file/get` u.U. dauerhaft als Eintrag ohne Namen weiter. Existenzprüfungen verlangen deshalb einen nicht leeren `name` (`$cfmFileEx`, `fex` im Prüfer, `cfmWrite` des Agents; Eigenheit in [ROUTEROS-QUIRKS.md](ROUTEROS-QUIRKS.md#auf-hardware-verifizierte-routeros-eigenheiten)).

#### <a id="dg4.3"></a>DG4.3 · Größe der Gerätebibliothek: WLAN-Teil auslagern

*2026-10-11 · alt D68*

**Entscheidung:** WLAN-Teil (`$cfmSsidState`, `$cfmWifiRender`, `$cfmPskMissing`, `$cfmCapsmanOn`) in `lib/lib-wifi.rsc`, nur im Manifest der Rollen `ap`, `capsman`, `manager` (*`manager` seit 1.0 nicht mehr, DW1.5.1*); dazu kleine Bereinigung im Agent

**Verworfen:** nur WLAN auslagern · nur als TODO festhalten. Nicht gewählt: RouterOS-Auftrag und Firmware aus dem Agent auslagern (heikelster Pfad, Gewinn nur Parse-Zeit); Kommentare beim Release entfernen (die Grenze gilt schon für die Quelle auf dem Manager, Zeilennummern in Fehlermeldungen passten nicht mehr)

**Begründung:** `lib.rsc` 46 → 23 KB, Switches und Router laden den WLAN-Code nicht mehr. `$cfmIsCapsman` bleibt in `lib.rsc`, `base` braucht es. Die Datei ist im Manifest optional, damit Ringe auf Versionen vor DG4.3 gültig bleiben (dort steht alles noch in `lib.rsc`). Fehlt sie trotzdem, bricht die Rolle mit Fehler ab (Rollback), statt dass der Abgleich die WLAN-Objekte als verwaist entfernt

#### <a id="dg4.4"></a>DG4.4 · Apply lädt nur geänderte Dateien

*2026-10-11 · alt D69*

**Frage:** Apply-Dauer

**Entscheidung:** `$cfmGetFiles` lädt nur Dateien, die in `dl/` (bzw. `pl/`) noch nicht mit dem Hash aus dem Manifest liegen; Dateien, die das Manifest nicht nennt, löscht es

**Verworfen:** Dateien parallel per `:execute` laden · ein Bündel je Version (scheitert an der 60-KB-Grenze)

**Begründung:** Ein Apply holt nur noch, was das Release geändert hat. Der tägliche Reapply holt gar nichts mehr. Der lokale Hash kostet je Datei rund 1 ms (CHR). Das Löschen der übrigen Dateien bleibt nötig: `base` erkennt eine entzogene `authorized_keys.<user>` nur daran, dass die Datei fehlt. Vom Nutzer als weitere Performance-Optimierung freigegeben

##### <a id="dg4.4.1"></a>DG4.4.1 · Dateien robust lesen

*2026-12-19 · Hardware-Befund 0.9.1-rc1, Nutzer: Fix auf dem Release-Branch*

**Frage:** Am zweiten Standort mit 0.9.1-rc1 (CRS310 und CRS328, 7.25.2, Ablage seit 0.9.1 unter `flash/cfm`) meldete
`/file/get <Name>` mehrmals „no such item“ für Dateien, die da waren: nach einem Download (`$cfmGetFiles`, Probelauf
brach ab), beim Prüfen eines Feature-Moduls (`$cfmFeat`, APL053), in `$cfmWrite` (`/file/add` „file already exists“),
beim Lesen von Manifest und `state.json` (der Lauf vergaß „bad“ und wendete eine gescheiterte Version an) und am
18.12. beim täglichen Reapply ohne Änderung für `dl/lib/agent.rsc`, die seit einem Tag unverändert lag (`roles/base`
→ Rollback mit Neustart des Switches, alle VMs dahinter ~70 s weg). hEX und hEX S mit `flash/cfm` blieben dabei
ohne Fehler (mit 0.9.1-rc2 aber auch sie, seltener); im CHR tritt es nicht auf.

**Optionen (gewählt fett):** **ein Helfer `$cfmFGet` für alle Lesestellen im Apply: erst per Name (schnell, TODO 21),
sonst über die Dateiliste; Dateien, die da sein müssen (`must=yes`), bis zu fünf Versuche mit 1 s Pause wie DM1.1.1** ·
nur Wiederholungen per Name · Release mit bekanntem Fehler, Abhilfe erst mit der RAM-Ablage in 0.9.2 (hilft nicht für
`state.json` auf dem Flash)

**Entscheidung:** Helfer `$cfmFGet` (in `lib/agent.rsc` und `lib/lib.rsc`, gleiche Fassung). Gelingt das Lesen erst über
die Dateiliste, steht `cfm-APL075` im Log (ab 0.9.2 als Info, als Warnung erst ab dem zweiten Versuch; siehe Nachtrag),
sonst endet `must=yes` mit `cfm-APL076`. `$cfmWrite` schreibt bei
„file already exists“ über die Dateiliste. Ein nicht lesbarer Download zählt in `$cfmGetFiles` wie ein unvollständiger
(neu laden statt Abbruch). Skripte, die eine Rolle als `/system/script` anlegt (Schalter `base.portsw`,
`capsman.ssidcheck`), lesen weiter selbst: Sie laufen auch ohne vorherigen Agent-Lauf. `/import` per Name bleibt.

**Begründung:** Der Fehler kostet am Gerät einen Neustart, auch ohne Änderung. Die Dateiliste kostet nur im
Fehlerfall Zeit (Manager 1343 Dateien 27 ms, CRS328 ~0,1 s); die Warnung zeigt, ob der Umweg greift. Ursache in RouterOS
offen ([Eigenheiten](ROUTEROS-QUIRKS.md)).

*Nachtrag 2026-12-20 (Hardware 0.9.1-rc2, ein Tag):* Umweg am CRS328 in 13 von ~74 Läufen, hEX 4, hEX S 2, CRS310 0;
keine Abbrüche. Nutzer: Warnung für 0.9.1 lassen (bekannt, Release-Notes), in 0.9.2 `cfm-APL075` als Info, Warnung erst
ab dem zweiten Versuch (umgesetzt 2026-12-20; `$cfmWrite` immer Info).

#### <a id="dg4.5"></a>DG4.5 · Geänderte Dateien überschreiben statt löschen

*2026-10-28 · technisch, nicht abgefragt*

`$cfmGetFiles` löschte eine Datei mit falschem Hash und lud sie gleich unter demselben Namen neu. Auf einem CRS418 (7.25, Framework-Update mit geänderten `mgr-check`/`mgr-show`) bestand die neue Datei noch die Hash-Prüfung, im Apply fand `/file get` sie in `roles/manager.rsc` aber nicht mehr („no such item“) – Rollback mit Neustart, danach war sie lesbar. Vermutlich wirkt das Löschen im Datei-Index von RouterOS verzögert (vgl. die gelöschte Datei als Eintrag ohne Namen, [Eigenheiten](ROUTEROS-QUIRKS.md)). Jetzt überschreibt `/tool/fetch` geänderte Dateien an Ort und Stelle; gelöscht werden nur noch Dateien, die das Manifest nicht nennt (`base` erkennt eine entzogene `authorized_keys.<user>` am Fehlen, DG4.4). Im CHR nicht nachstellbar; jedes Release in `e2e.sh` lädt geänderte Dateien.

#### <a id="dg4.6"></a>DG4.6 · Feature-Module

*2026-11-02 · alt D104*

**Anlass:** Wunsch des Nutzers, den RouterOS-Code zu straffen und Features, die nur manche Sites nutzen, in eigene Skripte auszulagern, die nur bei Nutzung geladen werden. Stand vorher: `roles/router.rsc` 41,6 KB, davon ~10 KB DNS (DN3.1/DN3.2, das Skript `cfm-dnsreq` Zeile für Zeile als String mit dreifachem Escape); `roles/base.rsc` 38,8 KB, davon ~5,5 KB Admin-SSH-Keys (DS3.3), ~3 KB Filter isolierter VLANs (DP3.1) und ~2 KB SNMP (DU4.3) – Rollen parst jedes Gerät bei jedem Apply.

**Frage:** Code einzelner Features nur auf Geräten laden, die sie nutzen

**Entscheidung:** Feature-Module `lib/<Rolle>.<Feature>.rsc`: Das Manifest liefert die Module einer Rolle jedem Gerät mit dieser Rolle (base: allen) ohne Import (`$cfmMfWant`, eine allgemeine Regel statt einer je Datei); die Rolle importiert eins per `$cfmFeat "<Rolle>.<Feature>"` nur, wenn das Gerät das Feature nutzt oder Reste davon aufzuräumen sind, die die GC nicht kennt. Werte der Rolle gehen über `:global cfmCtx` hinein. Ausnahme beim Download: `base.sshkeys` nur, wenn die Version eine `authorized_keys.<user>` enthält (aus dem Dateiindex der Version ablesbar)

**Verworfen:** Entscheidung auf dem Manager: Datei nur ins Manifest, wenn die Site-Daten das Feature nutzen · alles in den Rollen lassen

**Begründung:** Über die Nutzung entscheidet das Gerät, weil nur dort Daten **und** Hostfile der Version vorliegen, die es anwendet: Der Manifest-Bau kennt nur die Daten des neuesten Release (`$cfmLoadData`) und keine Hostfiles (`bonds`, `wan`, `routerId`). Ein Ring auf einer älteren Version bekäme sonst ein Modul nicht, das seine Rolle braucht (Apply-Fehler, Rollback) – das Canary-Prinzip (DG2.5) bliebe nicht gewahrt. Der Download kostet einmal je Änderung (DG4.4, unveränderte Dateien lädt der Agent nicht neu), geparst wird nur bei Nutzung. Fehlt ein Modul, bricht `$cfmFeat` ab (Rollback), statt dass der Abgleich die Objekte des Features als verwaist entfernt (wie DG4.3). Erste Module: `router.dns` (Adlisten, Ausnahmen, Weiterleitungen, Abfrage-Log, Selbstbedienung; geladen mit `dns.rsc` oder solange es die Aktion `cfmdns`, eine Log-Regel `dns,!packet` oder Einträge `dnsui:` gibt), `router.dnsreq` (Rumpf des Skripts `cfm-dnsreq` als echter Code statt Escape-Strings, als Funktion, damit die Datei allein `:parse` besteht; davor setzt `router.dns` die Locals `dur`/`deny`/`nu`/`site`, die `cfm-dns.js` liest), `router.wg` (WireGuard-Fernzugang, nur mit Peers), `base.sshkeys` (nur mit einer `authorized_keys.<user>` eines Users aus `users`), `base.snmp` (nur mit `snmp.from`), `base.iso` (Filter isolierter VLANs, nur mit `isolate` und Client-Ports), `base.bond` (Bonds und MLAG, nur mit `bonds` im Hostfile oder als Knoten in `mlag.rsc`), `router.limit` (Bandbreitenlimit, nur mit `limit`/`limitClient`). `roles/router.rsc` 41,6 → 27,3 KB, `roles/base.rsc` 38,8 → 27,6 KB. Nebenbei: zwei Log-Texte von `cfm-dnsreq` mit Umlaut („für“, „gültiger“) jetzt in ASCII (DU3.4) – als String im String fand `rsc-check` sie nicht. `tools/rsc-check.py` prüft `$cfmFeat`-Aufrufe (Regel `feature-module`: Name, Rolle base oder die eigene, Datei vorhanden), `$cfmDiff` ordnet die Module den Rollen zu. Weitere Kandidaten: TODO 73.

##### <a id="dg4.6.1"></a>DG4.6.1 · Nur genutzte Feature-Module hochladen

*2026-11-02 · alt D104, Nachtrag 1*

**Entscheidung:** `tools/upload-seed.sh` lädt nur die Module auf den Manager, deren Feature die Site-Daten nutzen, und entfernt die übrigen dort (`tools/feature-module.py`: liest die Site-Daten des Managers, mit `--site` darüber die hochgeladenen; im Zweifel – Wert per `:set`, Modul ohne Regel, keine Site-Daten – hochladen; `--all-features` für das Labor). Damit landen sie auch nicht im Release und auf den Geräten.

**Verworfen:** Module immer hochladen und nur bei der Verteilung filtern (Manifest-Bau kennt die Hostfiles nicht, siehe DG4.6).

**Folgen:** (1) Was die GC nicht kennt, baut die Rolle selbst ab, nicht das Modul – sonst bräuchte ein Gerät das Modul noch, wenn die Site das Feature längst nicht mehr nutzt (DNS: Log-Regeln ohne comment, `dnsui:tmp:`, der Forwarder `cfm-upstream` für `dnsui:`; Bonds: nicht mehr gewollte Bonds samt Bridge-Port vor den Ports; MLAG: `mlag-peer-port`). (2) Schaltet die Site ein Feature später ein (cfm-Editor), fehlt sein Modul in `work/`: `$cfmCheck` meldet das als Fehler (Bedingungen wie in den Rollen, Router-Module nur mit einem Gerät der Rolle `router`), das Release stoppt, statt dass die Geräte zurückrollen.

##### <a id="dg4.6.2"></a>DG4.6.2 · WLAN-Skripte des CAPsMAN als Rümpfe

*2026-11-02 · alt D104, Nachtrag 2*

**Entscheidung:** Auch die WLAN-Skripte des CAPsMAN werden Rümpfe: `capsman.ssid` (`cfm-ssid-<key>-on/-off`), `capsman.ssidcheck` (`cfm-ssid-check`, die SSIDs als Liste `ssids` statt je SSID eigener Code mit `cfmSsid<key>`-Variablen), `capsman.reprov` (`cfm-reprov`); gelesen per `$cfmBody` (lib.rsc, auch für `router.dnsreq`). Werte gehen als Locals davor, ein Rumpf ist eine Funktion (`:parse` der Datei allein); Name und Datei einer SSID kommen jetzt escaped in den Skripttext (vorher roh – ein `"` im SSID-Namen hätte das Skript zerbrochen). `capsman.*` geht auch an die Rolle `manager`, weil ohne Gerät mit Rolle `capsman` der Primary-Manager CAPsMAN ist (DW1.5). `cfm-reprov` braucht jeder CAPsMAN, die Schalt-Rümpfe nur Sites mit `switch` an einer SSID (`feature-module.py`, `$cfmCheck`).

#### <a id="dg4.7"></a>DG4.7 · Agent-Ablage: Kurzlebiges in den RAM

*2026-12-17 Plan (Nutzer), umgesetzt 2026-12-19 · TODO 129, Hardware-Befund 0.9.1-rc1*

**Frage:** Seit 0.9.1 legt der Agent auf Geräten mit `flash/` alles unter `flash/cfm` ab (APL073) – auch Manifeste,
Downloads, Probelauf und Ausgaben, die jeder Lauf (alle 15 min) neu schreibt. Das nutzt den Flash ab; auf einem CRS328
mit 16 MB lief er voll (`dl/`, `pl/` je ~250 KB, `pre.backup` ~890 KB), Config-Änderungen und der Rollback scheiterten.

**Entscheidung (Nutzer):** Auf `flash/cfm` nur, was einen Neustart überstehen muss: `state.json` (nur bei Änderung
geschrieben), `post.json`, Schalterstände, TLS-Schlüssel und -Zertifikat, `pre.backup`. Manifeste, `dl/`, `pl/`, `out/`
unter `cfm/` (auf diesen Geräten RAM, `cfmTmp`). Vor der Sicherung Platz prüfen (alte Sicherung + 256 KB, ohne sie
1,25 MB; die alte wird vorher gelöscht – sie zeigt nicht den aktuellen Stand); zu wenig → kein Apply, `cfm-APL078`,
nicht „bad“. Der erste Lauf räumt das Kurzlebige von `flash/cfm` weg (`cfm-APL077`, nur bekannte Namen, ein offener CSR
kommt mit). Nach einem Neustart ist `dl/` leer: Der nächste Lauf lädt die Dateien der angewendeten Version nach
(`cfm-APL079`), weil der TLS-Teil und ein Audit sie in jedem Lauf lesen. Der Manager sucht Status, Export und Plan
zuerst unter `cfm/out`, dann unter `flash/cfm/out` (Agents 0.9.1).

**Verworfen:** alles im RAM (Rollback nach Stromausfall bräuchte `pre.backup`, „bad“ ginge verloren) · alles auf dem
Flash wie 0.9.1 · tmpfs-Disk auch auf Geräten, deren Wurzel der Flash ist (hAP, cAP; eigener Punkt, falls nötig).

**Begründung:** Die Schreiblast auf dem Flash sinkt auf Applys und echte Zustandsänderungen; der Platzbedarf auf 16-MB-
Geräten auf Sicherung und Zustand. Kosten: Nach einem Neustart lädt der erste Lauf die Dateien einmal neu (~20 Dateien,
SFTP). `free-hdd-space` zählt auf diesen Geräten den Flash; im CHR (tmpfs als `flash`) die Wurzel – APL078 ist dort nicht
prüfbar.

##### <a id="dg4.7.1"></a>DG4.7.1 · RAM-Disk auf Geräten ohne `flash/`, nur Geändertes schreiben

*2026-12-25 · Nutzer (Review für 1.0: Flash schonen)*

**Frage:** Auf Geräten ohne Verzeichnis `flash/` (RB5009, CHR, viele APs) ist die Wurzel der Flash. Manifest, Status und
Export schrieb dort weiter jeder Lauf auf den Flash, ebenso der Manager die abgeholten Status aller Geräte.

**Messung (CHR 7.25.2, `write-sect-since-reboot`):** 100-mal dieselbe Datei schreiben kostet 864 Sektoren, auf einer
RAM-Disk 0. Erst lesen, vergleichen und nur bei Abweichung schreiben kostet fast nichts. Ein Agent-Lauf ohne Änderung
kommt damit auf höchstens rund 30 Sektoren; ein SSH-Login allein kostet schon so viel.

**Entscheidung:** Agent und Manager legen bei Bedarf eine RAM-Disk `cfm-ram` an (`/disk` Typ `tmpfs`, höchstens 32 MB,
belegt nur, was darin liegt). Dort liegen auf Geräten ohne `flash/` Manifest, Probelauf und Ausgaben, auf dem Manager die
zuletzt abgeholten Status (`$cfmSt` liest sie, die Ablage unter `state/` bekommt nur inhaltliche Änderungen). Geht die
RAM-Disk nicht, bleibt es beim bisherigen Ort. Auf Geräten mit `flash/` ändert sich nichts: Dort ist die Wurzel schon
RAM. `dl/` bleibt ohne `flash/` auf dem Flash, denn es ändert sich nur mit einem Release. `$cfmWrite` schreibt nicht,
wenn der Inhalt gleich ist; Rollback, Probelauf und Spiegel fassen nur abweichende Dateien an.

**Übergang:** Der erste Lauf räumt das Kurzlebige von 0.9.2 aus `cfm/` weg (`cfm-APL077`). Bis dahin sucht der Manager
Status und Export auch am alten Ort.

#### <a id="dg4.8"></a>DG4.8 · Kürzerer Import: Objekte in einem Zug lesen

*2026-12-25 · Review für 1.0*

**Befund:** Auf einem CRS328 als VRRP-Router dauerte der Import 27 s bei voller CPU, auf einem CRS310 15 s. Gemessen auf
einem CHR mit denselben Daten (rund 100 Leases, 25 Ports): Teuer ist nicht das Lesen eines Objekts, sondern jedes `find`
mit Bedingungen, denn es prüft alle Objekte des Menüs. Die Hälfte der Zeit kosteten ein `find` je Lease (Adresse schon
an eine andere MAC vergeben?) und drei je Port.

**Entscheidung:** Die Rollen lesen Leases und Ethernet-Ports einmal per `print as-value` und schlagen darin nach, ein
Portprofil lösen sie nur einmal auf. `$cfmIndex` liest vier Menüs mit vielen Objekten (`cfmPre` in `lib.rsc`) ebenso in
einem Zug. `$cfmEnsure` vergleicht zuerst damit: Sind alle Soll-Eigenschaften vorhanden und gleich, ist es fertig.
`print as-value` lässt manche Eigenschaften weg, die übrigen haben Wert und Typ wie bei `get` (geprüft über alle Menüs,
7.25.2). Fehlt eine oder weicht sie ab, entscheidet wie bisher das `get`.

**Ergebnis:** unveränderter Apply auf dem CHR 500 → 235 ms. Hardware offen (`$cfmPerf`).

*Nachtrag 2026-12-25 (Probelauf von rc1 am zweiten Standort):* Die einmal gelesene Liste veraltet im selben Apply. Tauschten zwei
Leases ihre Adressen, löschte die zweite die gerade umgezogene erste. Die Rolle nimmt die alte Adresse einer umgezogenen
Lease jetzt aus der Liste. Wer Objekte vorab liest, muss die Liste nach jeder eigenen Änderung nachführen, so wie es
`$cfmEnsure` mit `cfmObj` schon tut.

#### <a id="dg4.9"></a>DG4.9 · Der Primary holt seine eigenen Dateien ohne SSH

*2026-12-25 · Review für 1.0*

**Befund:** Der Agent auf dem Manager lud Manifest und Dateien per SFTP von der eigenen Adresse. Das kostet nur CPU und
brach auf dem CHR vereinzelt erst nach 40 s ab: Der erste Apply des Managers dauerte im Labor deshalb zwei bis drei
Minuten.

**Entscheidung:** Ist die Adresse die eigene und gibt es den Geräte-User auf dem Gerät (also nur auf dem Primary), kopiert
`$cfmFetch` die Datei örtlich. Die Prüfung per SHA-512 bleibt. Ein Backup-Manager überspringt seine Adresse wie bisher.

## <a id="dm"></a>DM · Manager

### <a id="dm1"></a>DM1 · Aufbau

#### <a id="dm1.1"></a>DM1.1 · Manager-Funktionen als Module mit Lader

*2026-09-12 · alt D26*

**Entscheidung:** Module + Lader

**Verworfen:** eine Datei

**Umsetzung:** `/file get` liest nur etwa 60 KB. Die Funktionen liegen daher in `lib/mgr-*.rsc`: `core`, `check` (Prüfung, Probelauf), `enroll`, `onboard`, `ros` (RouterOS-Updates), `auto`; später dazu `net` (Verkabelung und WLAN-Kanäle, DW2.2/DU1.1), `show` (DU1.2), `notify` (DU4.1) und `mf` (Manifest-Regeln, DG2.5); 2026-10-20 aus `core` `vault` (Vault, Secrets, Identitätsprüfung, Rekey) und aus `net` `scan` (`$cfmWifiScan`) ausgelagert, damit jedes Modul deutlich unter der Grenze bleibt (vorher 47 KB). 2026-11-30 `$cfmPlan` aus `check` nach `show` (`check` 55,4 → 49,5 KB, dazu zwei Übergangsprüfungen entfernt). 2026-11-04 aus `check` die WLAN-Prüfung nach `checkw` (`$cfmCheckWifi`, TODO 73; `check` 57,4 → 47,1 KB): `$cfmRelease` importiert nur `work/lib/mgr-check.rsc`, deshalb lädt `$cfmCheck` den WLAN-Teil selbst aus dem geprüften Stand nach (sonst prüfte beim ersten Release nach einem Update die alte, installierte Fassung); fehlt er dort und ist keiner installiert, meldet die Prüfung einen Fehler statt WLAN-Daten ungeprüft durchzulassen. Die Rolle `manager` installiert jedes Modul aus dem Manifest als Skript `cfm-mgr-<modul>`, das Skript `cfm-mgr` lädt alle (Befehl im Terminal unverändert). Fehlen die Module im Manifest, bricht der Apply ab. Seit 2026-12-25 stehen `$cfmPush`, `$cfmStatus`, `$cfmCollect` und `$cfmAudit` in `mgr-state`, `mgr-core` lag bei 58,7 KB.

##### <a id="dm1.1.1"></a>DM1.1.1 · Module erst lesen, dann setzen

*2026-11-08 · Nachtrag, Hardware-Befund*

**Frage:** Am ersten Framework-Update eines Backup-Managers (hAP be³ Media, 7.25.1) brach der Apply zweimal in der
Rolle `manager` ab: `no such item (/file/get; line 26)` beim Lesen eines Moduls, Rollback mit Neustart. Laut Syslog
jeweils direkt nach dem Ersetzen eines anderen Modul-Skripts (`/system script set source=`), an wechselnder Stelle
(erst nach `mgr-check`, dann nach `mgr-check` und `mgr-core`); im zweiten Lauf ohne Download, die Dateien waren
vorhanden. Von Hand (großes `set`, danach alle Module lesen; dazu die Dateizugriffe von DS2.5.1) nicht nachgestellt.

**Optionen (gewählt fett):** **Abwehr: alle Modultexte vor dem ersten `set` lesen, je Datei bis zu fünf Versuche mit
1 s Pause, unlesbare Datei mit Namen und Fehler im Log** · den Backup vorerst auf dem alten Stand lassen · weiter
untersuchen ohne Codeänderung

**Entscheidung:** Abwehr (Nutzer); ein Versuch über 1 kommt als Warnung ins Log. Ursache offen. *Hardware bis 2026-11-26: vier Framework-Updates am Backup auf Flash ohne Fehler (DONE, Behobene Fehler).*

**Begründung:** Jeder Fehlschlag kostet am Gerät einen Neustart; die Abwehr trennt Lesen und Schreiben und macht den
nächsten Fall eindeutig. Labor: `e2e.sh` (Module auf cm1/cm2), die Falle selbst tritt auf CHR nicht auf.

#### <a id="dm1.2"></a>DM1.2 · Manager-Tick einstellbar

*2026-09-17 · technisch, nicht abgefragt*

`mgrTick` in `global.rsc` (Standard 10 min) steuert Status-Abholung, Ring-Aufstieg, Secret-Sync, Updates, Netzplan, Hook und Vault-Backup. Das Onboarding läuft auf einem eigenen Scheduler jede Minute, damit eine laufende Sitzung nicht langsamer wird.

#### <a id="dm1.3"></a>DM1.3 · Gerätenamen ohne Groß-/Kleinschreibung

*2026-11-07 · TODO 77, Befund an einem Standort: `$cfmPlan host=hap-flur` → „unbekannter Host“, das Inventar kennt `hAP-Flur`*

**Status:** teilweise geändert durch DM1.3.1 (2026-11-29): Pfade aus dem Gerätenamen (`state/<name>/`,
`meta/keys/<name>.pem`, `work/hosts/<name>.rsc`, `onb/<name>-bootstrap.rsc`) sind klein geschrieben; der Inventarname
bleibt für Identity, Inventar, Meldungen und den User `cfmd-<name>`.

**Frage:** Wie sollen `host=` und `name=` mit einer anderen Schreibweise umgehen?

**Entscheidung:** Eine zentrale Suchfunktion (`$cfmHostName`, `lib/mgr-core.rsc`) löst den Namen zum Eintrag im Inventar auf: erst exakt, dann ohne Rücksicht auf die Schreibweise; unbekannt bleibt er unverändert (der Befehl meldet wie bisher „unbekannter Host“). Alle Befehle mit `host=` nutzen sie, dazu `name=` bei `$cfmEnroll`, `$cfmRegister`/`$cfmApprove`, `$cfmBootstrap`, `$cfmOnboard` (auch `sw=`) und `ap=` bei `$cfmFind`. Danach gilt nur der Inventarname (Pfade `state/<host>`, Hostfile, Meldungen). `$cfmCheck` lehnt Inventarnamen ab, die sich nur in der Schreibweise unterscheiden.

**Verworfen:** nur die Fehlermeldung verbessern („meintest du hAP-Flur?“); Namen im Inventar kleinschreiben (Identity und Hostfile tragen die Schreibweise des Nutzers).

**Umsetzung:** RouterOS-Script kennt kein `tolower` – `$cfmLower` ersetzt A–Z einzeln (leere Zeichenkette vorab abfangen: `:for … to=-1` läuft rückwärts). Ein Funktionsargument lässt sich nicht per `:set` ändern (Syntaxfehler), und in `:local host [… $host]` ist `$host` schon die neue, leere Variable; daher in jedem Befehl `:local hn [$cfmHostName $host]; :local host $hn`. `$cfmEnroll`/`$cfmRegister` nennen eine Umschreibung („hap-flur -> hAP-Flur“): ein Name in anderer Schreibweise ist dasselbe Gerät, sonst entstünden genau die Dubletten, die `$cfmCheck` ablehnt.

##### <a id="dm1.3.1"></a>DM1.3.1 · Dateinamen der Geräte klein (TODO 103)

*2026-11-29 · Nutzer*

**Frage:** Pfade aus dem Inventarnamen (`state/hAP-Flur/`, `hosts/hAP-Flur.rsc`, `meta/keys/hAP-Flur.pem`) tragen
die Schreibweise des Nutzers; an einem Standort lag daneben eine Altlast in anderer Schreibweise. Wie umsteigen?

**Optionen (gewählt fett):** Übergang: automatisch beim ersten Lauf · **einmal von Hand mit einem Skript unter
`tools/`** · nur neue klein; im Framework: **ohne Rückgriff auf die alte Schreibweise** · tolerant lesen (klein,
sonst alt); Overlays: **`upload-seed.sh`/`pull-site.sh` passen an** · Einmal-Skript für Overlays

**Entscheidung:** Der Manager bildet `state/<name>/`, `meta/keys/<name>.pem`, `work/hosts/<name>.rsc` und
`onb/<name>-bootstrap.rsc` mit `$cfmLower` (62 Stellen, `bootstrap-manager.rsc` eigene Kleinschreibung); Inventar,
Identity, Meldungen und User `cfmd-<name>` bleiben, wie sie sind. `$cfmCheck` (`$cfmCheckLower`, `lib/mgr-checkn.rsc`)
meldet Großbuchstaben in diesen Pfaden als Fehler. `tools/lower-names.sh` benennt einmal per SFTP um (lädt vorher die
Manager-Module neu; Ordner in beiden Schreibweisen zusammenführen, Dateien mit verschiedenem Inhalt = Konflikt).
`$cfmRollback` schreibt die Hostfiles einer älteren Version klein nach `work/` (das Archiv bleibt unverändert).
`upload-seed.sh` lädt Hostfiles klein hoch, `pull-site.sh` benennt sie im Overlay um, der cfm-Editor legt neue klein
an, `new-site.py` und die NetBox-Tools nutzen klein.

**Begründung:** Toleranz kostete an jeder lesenden Stelle ein zusätzliches `/file/find` (DG4.1) und später einen
zweiten Umbau; das Skript macht den Übergang an einem Standort in einem Schritt, `$cfmCheck` verhindert ein
Release davor. Rollback auf alte Versionen bleibt möglich, ohne das Archiv anzufassen. Labor: `e2e.sh` 14q (alte
Schreibweise gemeldet, Skript benennt um, Gerät meldet weiter), Skript gegen ein CHR mit Zusammenführen und
Konflikt.

*Nachtrag 2026-12-25:* Der Umstieg ist mit 0.9.2 abgeschlossen (DG1.10). `tools/lower-names.sh`, `$cfmCheckLower` und das
Kleinschreiben beim Rollback sind entfernt.

#### <a id="dm1.4"></a>DM1.4 · Manager-Module aus `work/` laden, Sperre nach einem Rollback

*2026-11-16 · Nutzer (TODO 78)*

**Frage:** `cfm-mgr` lud nur die installierten Skripte `cfm-mgr-*`. Nach einem Framework-Update liefen `$cfmCheck`,
`$cfmPlan` und das erste `$cfmRelease` deshalb mit dem alten Code; man musste jedes geänderte `lib/mgr-*.rsc` vorher
von Hand importieren (Admin-Guide 8.1, mehrfach vergessen: v95, v110), und `tools/upload-seed.sh` schlug ausgerechnet
`cfm-mgr` vor.

**Optionen (gewählt fett):** **`cfm-mgr` lädt nach den installierten Skripten jedes abweichende oder neue Modul aus
`work/lib/` – für alle Aufrufer, auch Tick und Editor** · nur ein Hinweis von `upload-seed.sh` mit den `/import`-Zeilen

**Entscheidung:** `work/` gewinnt (Nutzer), mit einer Sperre: Ist der letzte Apply auf dem Manager selbst gescheitert
oder hat der Watchdog zurückgerollt, gilt der Code des letzten angewendeten Release. Ein Release mit dieser Sperre
warnt und läuft trotzdem durch; scheitert es auf dem Manager wieder, rollt er zurück und markiert die Version als
`bad` wie bisher (Nutzer).

**Umsetzung:** Der Lader (Rolle `manager`) ruft nach den Skripten `$cfmMgrFromWork` (`mgr-core`) auf: Inhalt von
`work/lib/mgr-<m>.rsc` ungleich Quelltext von `cfm-mgr-<m>` oder kein solches Skript → `:parse`; scheitert das, gilt
wieder das installierte Skript (Warnung im Log). Eine Zeile im Terminal nennt die Module, `cfmMgrWork` hält sie fest.
Die Sperre (`$cfmMgrRollback`) kommt aus dem Zustand des eigenen Agents (`state.json`): `bad` größer als die
angewendete Version `v`. Sie setzt sich damit genau beim Rollback (Apply-Fehler und Watchdog schreiben beide `bad`
und lassen `v` stehen) und löst sich von selbst, sobald eine neuere Version durchläuft oder die markierte erzwungen
wird (DG2.6). Mit Sperre lädt `$cfmRelease` auch den Prüfer nicht aus `work/` (DG4.1); die WLAN- und WireGuard-Teile
der Prüfung kommen wie immer aus dem geprüften Stand.

**Begründung:** Die Funktionen sind globale Variablen und gelten für alle Sitzungen. Getrennter Code für Tick und
Admin geht nicht: Der Tick lädt `cfm-mgr` alle `mgrTick` neu und überschrieb schon bisher einen Import von Hand. Der
Code in `work/` ist genau der, den das nächste Release installiert; ohne die Sperre lüde der Lader nach einem Rollback
den Code, der ihn ausgelöst hat, sofort wieder. Ein Backup-Manager hat kein `work/` und lädt weiter nur installiert.

**Folge:** Den neuen Lader legt erst das Release an, das DM1.4 mitbringt (Übergang wie bisher, Admin-Guide 8.1).
Kosten je `cfm-mgr`: eine Dateisuche unter `work/lib/` und ein Vergleich je Modul (< 60 KB). Labor: `e2e.sh` Schritt 17.

### <a id="dm2"></a>DM2 · Nebenläufigkeit

#### <a id="dm2.1"></a>DM2.1 · Überlappende Manager-Ticks: Job-Sperre

*2026-09-22 · technisch, nicht abgefragt · alt D42*

**Entscheidung:** Job-Sperre je Scheduler, Onboarding-Tick lädt im Leerlauf nichts, Schrittmarken im Log

**Verworfen:** nur die Startzeiten der beiden Scheduler versetzen · einen gemeinsamen Scheduler für beide Aufgaben

**Umsetzung:** Befund (CRS418, 2026-09-21/22): Bei vollem Archiv und einer Supout-Datei dauerte jede `/file/find`-Suche so lange, dass ein Tick Minuten brauchte; `cfm-mgr-tick` und der minütliche `cfm-mgr-onb-tick` stapelten sich dann auf, bis zu `action timed out`. Beide Scheduler starten jetzt nur, wenn nicht schon ein Lauf desselben Schedulers in `/system/script/job` steht (wie beim Agenten), sonst eine Warnung „… übersprungen (Vorlauf hängt)“. Der Onboarding-Tick lädt die Manager-Module nur, wenn `meta/onboard.dat` Aufträge enthält. `$cfmTick` schreibt vor jedem Schritt `cfm: tick collect/promote/secrets/upgrade/net/hook/ende` ins Log, damit ein Hänger zu lokalisieren ist. Die langsamen Dateisuchen selbst behob DG4.1 (Dateizugriff über den Namen, 2026-10-01). Nummer nachgetragen: Sie stand zuerst nur im Commit `bd39385`.

##### <a id="dm2.1.1"></a>DM2.1.1 · Manager-Funktionen gleich nach dem Start laden

*2026-11-08 · Nachtrag, Hardware-Befund*

**Frage:** Nach einem Neustart des Primary fehlten an einem Standort alle `$cfm*`-Befehle, bis `/system script run
cfm-mgr` lief oder der erste Tick (10 min).

**Entscheidung:** Die Rolle `manager` legt den Scheduler `cfm-mgr-boot` an (`start-time=startup`, ohne Intervall), der
10 s nach dem Start `cfm-mgr` ausführt und nur die Funktionen lädt; der Tick bleibt im eigenen Takt.

**Begründung:** Ein Scheduler mit `start-time=startup` und Intervall läuft zum ersten Mal erst nach Ablauf des
Intervalls, nicht beim Booten – bekannte [Eigenheit](ROUTEROS-QUIRKS.md), wegen der der Agent schon
`cfm-agent-boot` hat; bei den Manager-Ticks übersehen (nachgeprüft im Labor 7.25.1: `run-count=0` 20 s nach dem
Start, 1 nach einer Minute bei `mgrTick` 1m). Globale
Variablen gelten für alle Sitzungen, eine Admin-Sitzung sieht die geladenen Funktionen sofort. Labor: `e2e.sh`
Schritt 16.

#### <a id="dm2.2"></a>DM2.2 · Gleichzeitige Manager-Ticks: kurz warten

*2026-10-01 · alt D57*

**Entscheidung:** Der allgemeine Tick wartet bis zu 60 s auf einen laufenden Onboarding-Tick (danach läuft er mit Warnung trotzdem) und setzt während seiner Arbeit `cfmTickBusy`; der Onboarding-Tick wartet bis zu 30 s auf einen arbeitenden allgemeinen Tick und lässt danach seine Minute aus

**Verworfen:** Onboarding-Tick überspringt sofort · beide überspringen

**Begründung:** Beide Scheduler starten zur selben Sekunde (`start-time=startup`). Mit sofortigem Überspringen käme das Onboarding bei `mgrTick=1m` (Labor) kaum dran, weil der allgemeine Tick die Sekunde jedes Mal gewinnen kann. Der Onboarding-Tick wartet nie auf einen allgemeinen Tick, der selbst noch wartet – so blockieren sie sich nicht gegenseitig. Der Onboarding-Tick prüft seine Aufträge jetzt über den Dateinamen statt per Suche über alle Dateien (DG4.1).

#### <a id="dm2.3"></a>DM2.3 · Sperre `cfmApplyBusy`

*2026-10-12 · technisch, nicht abgefragt*

Auf dem Manager teilen sich der Agent und die Manager-Funktionen dieselben globalen Variablen (`$cfmG`, Bibliothek). `$cfmLoadData` (fast jeder Manager-Befehl, der Tick) importierte `global.rsc` neu – fiel das in einen Apply des Managers selbst, lief `base` ohne die Werte aus seinem Hostfile (`adminUser`, `mgmtExtra`, Ports): Im Labor sperrte cm1 so admin und den Zugang vom Host, nachgestellt mit Push plus parallelem `$cfmLoadData`. `$cfmImportAll` setzt die Sperre für die Dauer des Apply (auch im Probelauf), `$cfmLoadData` wartet, solange sie gesetzt ist und ein Job `cfm-agent` läuft (höchstens 120 s, dann Warnung). Keine Rolle ruft Manager-Funktionen auf, eine Selbstblockade gibt es nicht. Labor: `e2e.sh` Schritt 14i.

#### <a id="dm2.4"></a>DM2.4 · Gegenrichtung: Zeitstempel `cfmMgrData`

*2026-10-12 · technisch, nicht abgefragt*

`cfmApplyBusy` schützte nur einen Apply, der schon lief, wenn ein Manager-Befehl begann. Startet der Apply erst während `$cfmCheck` oder `$cfmShow`, importieren diese weiter die Hostfiles anderer Geräte in `cfmHost`, den der Apply gerade liest (cm1 bekäme z.B. die Ports von sw1). `$cfmLoadData` setzt deshalb einen Zeitstempel und gibt ihn am Ende frei; mit `hold=yes` hält ihn der Aufrufer, und `$cfmCheck` frischt ihn vor jedem Hostfile auf. `$cfmImportAll` wartet, solange er jünger als 30 s ist (höchstens 120 s), und erst danach setzt es `cfmApplyBusy` – andersherum warteten beide aufeinander. Ein Zeitstempel statt eines Flags, damit ein abgebrochener Befehl nichts dauerhaft sperrt. Labor: `e2e.sh` Schritt 14j.

*Nachtrag 2026-12-25 (Review 1.0):* Zwei Manager-Befehle schützte das nicht voreinander. Der Tick vergleicht nach geänderten Hostfiles die Verkabelung (`$cfmLinkExpect`): Er las dafür alle Hostfiles, ohne die Daten zu halten, und lud danach die neueste Version nach. Lief gerade eine Release-Prüfung, rechnete sie halb mit `work/`, halb mit der neuesten Version. Im Labor brach so ein Release mit 2 Fehlern ab, die es nicht gab; genauso hätte ein Apply auf dem Manager ein fremdes Hostfile bekommen können. Jetzt belegt `$cfmDataLock` die Daten: Es wartet auf den Apply und auf jeden anderen Manager-Befehl, je höchstens 120 s. `$cfmLinkExpect` hält sie während des Lesens. Wer die Daten schon hält, lädt mit `own=yes` nach. Nach einem mit Strg-C abgebrochenen Befehl wartet der nächste bis zu 30 s.

#### <a id="dm2.5"></a>DM2.5 · Nur ein Release oder Aufstieg zugleich

*2026-12-25 · Review für 1.0*

**Befund:** `$cfmRelease`, `$cfmPromote`, `$cfmRollback`, `cfm-lease` und der automatische Aufstieg im Tick lesen
`rings.dat`, rechnen und schreiben es zurück. Dazwischen kopiert ein Release sekundenlang das Archiv. Zwei zugleich
konnten dieselbe Versionsnummer vergeben oder einen Aufstieg überschreiben.

**Entscheidung:** Eine Sperre (`$cfmRelLock`, `cfmRelBusy`) um diese Vorgänge. Der zweite wartet bis zu 120 s und meldet
sonst `cfm-MGR072`. Eine Sperre, die älter als 10 min ist, gilt als liegen geblieben. Kürzer (30 s wie bei DM2.4) hat der
Nutzer abgelehnt: Je nach Gerät dauert ein Release länger. Nach Strg-C gibt `:global cfmRelBusy; :set cfmRelBusy` sie frei. Hook und Push laufen nach der
Sperre, weil sie bei nicht erreichbaren Geräten lange dauern können. Jeder Vorgang gibt nur seine eigene Sperre frei
(Kennung = Zeitstempel).

#### <a id="dm2.6"></a>DM2.6 · Daten lesen, ohne gemeinsame Globale zu benutzen

*2026-12-25 · Review für 1.0*

**Befund:** Globale Variablen gelten auf dem ganzen Gerät, auch über User hinweg. `$cfmInvLoad` leerte `cfmInv`, führte
`inventory.rsc` aus und gab `cfmInv` zurück. Lief ein zweiter Aufruf dazwischen (Tick und Befehl von Hand), bekam der
erste ein leeres Inventar: im Labor 53 von 1200 Aufrufen bei drei Skripten zugleich. Las gerade `$cfmRegister` oder
`$cfmEnroll`, blieb danach im Inventar nur das neue Gerät übrig. `$cfmLeaseEval` tauschte `cfmLeases` kurz gegen den
Stand aus `work/` aus, den ein Apply auf dem Manager dann übernommen hätte.

**Entscheidung:** `$cfmParseVar` wertet eine Datendatei aus und macht ihre Globale dabei zur lokalen Variablen. Inventar
und Leases lesen so. `$cfmInvSave` vergleicht vor dem Schreiben mit der Datei: Fehlt im neuen Stand ein Gerät, das dort
steht, speichert es nicht (`cfm-MGR070`). Entfernt wird ein Gerät nur von Hand in der Datei.

**Weitere Stellen, an denen ein Lauf einen anderen überschrieb:**

* `$cfmUpgrade` liest die Aufträge vor dem Schreiben noch einmal, denn das Laden der Pakete dauert Minuten.
* Der Onboarding-Tick schreibt seine Sitzung nicht zurück, wenn `$cfmOnboardAbort` sie inzwischen beendet hat.
* `cfm-port-*` und `cfm-ssid-*` schreiben erst ihre Zustandsdatei und schalten dann. `cfm-port-*` wartet einen laufenden
  Apply ab (höchstens 60 s), der den Port sonst zurückstellte.
* `$cfmPlan` wartet, bis ein laufender Agent auf dem Gerät fertig ist. Vorher blieb der Probelauf ohne Ergebnis und
  meldete nach zwei Minuten einen Fehler.

### <a id="dm3"></a>DM3 · Redundanz

#### <a id="dm3.1"></a>DM3.1 · Manager-Redundanz: Fallback-Liste

*2026-09-11 · alt D7*

**Entscheidung:** Fallback-Liste

**Verworfen:** VRRP-VIP

**Umsetzung:** Geräte probieren Manager der Reihe nach. Backup spiegelt Primary (Pull) und ist read-only bis zur Beförderung.

#### <a id="dm3.2"></a>DM3.2 · SFTP blockiert während des Spiegels: wiederholen

*2026-10-01 · alt D58*

**Frage:** SFTP des Primary blockiert, solange der Backup-Manager spiegelt (Rest von TODO 44)

**Entscheidung:** Wiederholen mit exponentieller Pause 8/16/32/64 s (zusammen 2 min) – beim Abruf des Manifests (auch im Watchdog-Lauf) wie bei den Dateien; ein Agent, der aus einer Admin-Sitzung läuft, bricht weiter sofort ab

**Verworfen:** Wiederholungen + kürzerer Spiegel · Wiederholungen + der Primary steuert den Spiegel

**Begründung:** Der Watchdog-Lauf rollte bisher zurück (mit Neustart), wenn er den Manager während eines Spiegel-Syncs nicht erreichte. Exponentielle Pausen fangen kurze Störungen schnell ab und überbrücken den ~1 min langen Sync, ohne den Manager mit Versuchen zu überhäufen.

#### <a id="dm3.3"></a>DM3.3 · Tick des Backups ohne geladene Daten

*2026-11-16 · technisch, nicht abgefragt (Vorschlag aus „Bekannte Fehler“)*

**Frage:** Im Labor (7.25.1, 2026-11-08) brach der Tick des Backup-Managers mit `no such item (/file/get; line 237)` ab:
`$cfmTick` fragt zuerst `$cfmIsPrimary`, und das lud bei fehlendem `cfmG` die Daten ohne `:onerror`. Ohne
`rings.dat` (frischer Backup) liest `$cfmLoadData` `work/` – das der Backup nicht spiegelt –, sonst die neueste
Version, solange ihr Spiegel noch unvollständig ist. Mit dem Tick fiel auch der Spiegel aus, der die fehlenden Dateien
geholt hätte; `cfmG` gibt es meist nur, weil der Agent es beim Apply setzt.

**Entscheidung:** `$cfmIsPrimary` lädt die Daten weiter selbst (Aufrufer nutzen `cfmG` danach), aber in `:onerror`;
fehlt danach die Managerliste, kommt sie aus `cfm-conf` (`mgrs`, legt die Rolle `base` auf jedem Gerät an). Ohne
beides gilt das Gerät nicht als Primary. `$cfmNotifyBackupTick` lädt ebenso tolerant und arbeitet mit den zuletzt
geladenen Daten weiter.

**Verworfen:** `$cfmIsPrimary` ganz ohne `$cfmLoadData` – `$cfmAutoPromote` im Tick des Primary liest `cfmG`, ohne
selbst zu laden.

**Begründung:** Labor: `e2e.sh` Schritt 10 (cm2 mit `rings.dat` auf eine nicht gespiegelte Version: `false` statt
Abbruch; cm1 lädt die Daten weiter selbst).

#### <a id="dm3.4"></a>DM3.4 · Spiegel nach Verzeichnis, nur Geändertes

*2026-12-25 · Nutzer (Review für 1.0: Flash schonen)*

**Befund:** Der Backup-Manager lud in jedem Tick alle Manifeste und Status, verglich danach und schrieb auch
Gleichgebliebenes. Das kostete auf beiden Managern CPU und auf dem Backup Flash.

**Entscheidung:** Der Primary führt ein Verzeichnis der Dateien, die der Backup braucht, mit Größe und Änderungszeit
(`mirror.idx` in der RAM-Disk, `$cfmMirIdx`). Er schreibt es nach jedem Release, in jedem Tick und sobald sich Schlüssel,
Inventar oder Ringe ändern. Der Backup holt zuerst das Verzeichnis und dann nur, was abweicht. Unveränderte Dateien einer
neuen Version kopiert er aus der vorherigen. Im Verzeichnis steht auch der letzte Tick des Primary, daran erkennt der
Backup dessen Ausfall (DU4.1). Fehlt es (Primary noch auf 0.9.2), spiegelt er wie bisher.

#### <a id="dm3.5"></a>DM3.5 · Notfall-Kit für ein Gerät ohne Konfiguration

*2026-12-26 · Nutzer (nach einem Ausfall am zweiten Standort)*

**Befund:** Der zentrale Switch kam nach einem RouterOS-Update ohne Konfiguration hoch (Ursache offen). Damit stand das ganze
Netz, kein AP hatte Verbindung, und der Manager war nur über die Konsole seines Hosts erreichbar. `pre.backup` lag noch auf dem
Switch, das Passwort dafür aber im Vault, und zum Abtippen ist es zu lang. Ohne die Datei hätte eine Grundkonfiguration
von Hand eingetippt werden müssen.

**Optionen (gewählt fett):** `pre.backup` vor RouterOS-Updates löschen, damit mehr Flash frei ist (verworfen: Gerade diese
Datei war die Rettung) · **Notfall-Kit mit Übersicht und Skript je Gerät** (Nutzer). Ablage: **PC und Gerät** · nur PC.
Erzeuger: **Werkzeug am PC** · Manager bei jedem Release. Geräteschlüssel: **keine Geheimnisse im Kit** · zusätzliche
verschlüsselte Datei. Version: **1.0, weil nur Werkzeug und Doku dazukommen** · 1.0.1 · 1.1.

**Entscheidung:** `tools/rescue-kit.py` baut aus `state/` des Managers (Status und Export jedes Geräts) eine Seite, die ohne
Netz funktioniert, und je Gerät ein Skript mit Ports, Bridge, VLANs, Management-Adresse und dem Benutzer `cfm` samt
öffentlichen Schlüsseln der Manager. `--to-devices` legt es auch auf die Geräte. Danach lädt der Manager per `ssh-exec` die
letzte Sicherung des Geräts, das Passwort nimmt er selbst aus dem Vault. `$cfmEnroll` ist nur der Ersatzweg: Es vergibt
einen neuen Geräteschlüssel, das alte `pre.backup` ist danach nicht mehr zu öffnen.

**Begründung:** Der Export enthält alles in der Form, die RouterOS wieder annimmt, das Werkzeug muss die Regeln der Rollen
nicht nachbauen. Weil jeder Weg über die Konsole ohne Geheimnis auskommt, darf das Kit gedruckt neben dem Rack hängen. Auch
ohne Kit helfen zwei getippte Zeilen (alle Ports in eine Bridge ohne VLAN-Filter), denn eine solche Bridge reicht
getaggte Frames unverändert weiter. Offen: das Skript auch nach einem Werksreset starten (Branding-Paket, TODO 138).

##### <a id="dm3.5.1"></a>DM3.5.1 · Neuaufnahme nach verlorener Konfiguration

*2026-12-27 · technisch, nicht abgefragt (TODO 137)*

**Befund (Labor):** Verliert ein Gerät seine Konfiguration, aber nicht seine Dateien, blieb es nach `$cfmEnroll` ohne
Konfiguration. Auf Geräten ohne `flash/` hielt der Agent die leere Hülle der RAM-Disk (DG4.7.1) für die Disk und konnte dort
nichts schreiben. Außerdem nannte `state.json` die Version weiter als angewendet.

**Entscheidung:** `$cfmRamD` verlangt zusätzlich einen eingehängten Eintrag in `/disk` und legt die Disk sonst neu an.
`$cfmEnroll` löscht im `state.json` des Geräts den Hash des letzten Manifests und die Sperre `bad`. Der erste Lauf wendet
dann alles an wie auf einem neuen Gerät. Alles andere darin bleibt (Zertifikat, Firmware, Auftrag für ein Update).

**Verworfen:** den ersten Lauf mit `force` starten. Scheitert er, etwa weil der Manager gerade nicht antwortet, ändert der
nächste Lauf nach Plan wieder nichts. Auch nach `noapply=yes` fehlte es.

##### <a id="dm3.5.2"></a>DM3.5.2 · Netinstall als Weg ohne Passwort

*2026-12-29 · Nutzer*

**Befund:** Das Kit setzte voraus, dass man an der Konsole hineinkommt. Setzt der Reset-Taster ein Gerät zurück, gilt aber
wieder das Passwort vom Aufkleber, und im Rack ist der oft nicht zu lesen. Am laufenden Gerät lässt es sich laut Forum nicht auslesen,
`$defconfPassword` gibt es nur im Skript der Werks-Konfiguration.

**Entscheidung:** Das Kit beschreibt Netinstall mit leerer Konfiguration (`-e`) als letzten Weg, danach hat `admin` kein
Passwort. Der Befehl steht bei jedem Gerät fertig da, Version, Architektur und Pakete kommen aus `status.dat`. Beim einzigen
Manager kommt der Weg für seine Dateien dazu: vorher eine Kopie von `cfm/` per `scp`, danach zurückspielen und das Backup des
Vaults laden. Ohne die Kopie fehlen Inventar und Versionen.

**Technisch:** `-a 192.168.88.3` statt `-i`, dann sucht `netinstall-cli` den Anschluss selbst. Kein `--mac`: `status.dat`
nennt die MAC der Bridge, gestartet wird mit der des Ports `BOOT` oder `ether1`. Die Werte meldet das Gerät, der Befehl läuft
als root, deshalb kommen nur einfache Namen hinein.

## <a id="ds"></a>DS · Sicherheit

### <a id="ds1"></a>DS1 · Identität und Integrität

#### <a id="ds1.1"></a>DS1.1 · Zuordnung Gerät ↔ Hostfile

*2026-09-11 · alt D9*

**Entscheidung:** eigene Variante

**Verworfen:** Seriennummer · System-Identity

**Umsetzung:** Gerät matcht über Seriennummer, Dateien liegen nach Identity (`hosts/sw1.rsc`). Zuordnung Seriennummer → Name in `meta/inventory.rsc` (Manager-Metadaten, nicht versioniert). Gerätetausch = Seriennummer in einer Zeile ändern + Onboarding wiederholen.

#### <a id="ds1.2"></a>DS1.2 · Integritätsschutz: Manifest mit MAC je Gerät

*2026-09-12 · technisch, nicht abgefragt*

Jedes Gerät bekommt ein eigenes Manifest `live/m/<serial>.mf` mit Version, Rolle, Dateiliste + SHA-512 und einem MAC (`sha512(key . sha512(body))`) mit dem beim Onboarding ausgetauschten Geräteschlüssel. Geräte haben am Manager nur Lesezugriff. Der MAC schützt zusätzlich gegen manipulierte Spiegel oder Transportwege: Ein Gerät verwirft jedes Manifest, das nicht mit seinem Schlüssel gesichert ist.

#### <a id="ds1.3"></a>DS1.3 · Geräte-Rückmeldungen nur als Daten

*2026-09-12 · technisch, nicht abgefragt*

Status als JSON (`:deserialize`), Audit als Text. Der Manager führt nie etwas aus, das von einem Gerät stammt.

#### <a id="ds1.3.1"></a>DS1.3.1 · Aufnahme: Seriennummer geprüft, Agent mit Hash

*2026-12-25 · Review für 1.0, betrifft auch 0.9.x*

**Befund:** `$cfmEnroll` übernahm die Seriennummer ungeprüft aus der SSH-Antwort des noch unbekannten Geräts nach
`meta/inventory.rsc`. Diese Datei führt der Manager per `:parse` aus. Eine falsche Gegenstelle unter der angegebenen
Adresse hätte dort RouterOS-Code unterbringen können, entgegen DS1.3. Umgekehrt installierte das Gerät `agent.rsc` aus
dem ersten SFTP-Abruf ohne Prüfung.

**Entscheidung:** `$cfmEnroll` und `$cfmRegister` nehmen nur Zeichen echter Seriennummern und System-IDs an
(`cfm-ONB137`), das Onboarding übergibt die Nummer aus der Probe und bricht bei einer anderen ab (`cfm-ONB138`).
`$cfmInvSave` maskiert alle Werte. Der Manager gibt dem Gerät den SHA-512 von `agent.rsc` aus dem Release mit; stimmt er
nicht, installiert es nichts.

**Dazu:** Ist `inventory.rsc` oder `rings.dat` vorhanden, aber nicht lesbar (sporadisch auf `flash/`, DG4.4.1), wird
dreimal gelesen und dann abgebrochen (`cfm-MGR069`, `cfm-MGR070`). Vorher hätte die nächste Aufnahme ein Inventar mit nur
einem Gerät geschrieben und das nächste Release wieder bei v1 begonnen.

#### <a id="ds1.4"></a>DS1.4 · Identitätsprüfung und Geräteschlüssel

*2026-09-13 · alt D28*

**Thema:** Identität & Geräteschlüssel

**Entscheidung:** Rotation nur per Befehl

**Verworfen:** Rotation automatisch und per Befehl · automatisch inkl. SFTP-Key

**Umsetzung:** Vor jedem Secret-Push beweist das Gerät per Challenge-Response (`sha512(Schlüssel . Zufallswert)`), dass es seinen Geräteschlüssel kennt – ssh-exec prüft keine Host-Schlüssel. `$cfmRekey host=…|all=yes` erneuert den Schlüssel, nicht während eines Applys (dessen Rollback-Sicherung ist mit dem alten Schlüssel verschlüsselt), signiert die Manifeste neu und erhöht die Vault-Version (Backup-Manager und Vault-Backup ziehen nach).

#### <a id="ds1.5"></a>DS1.5 · RouterOS 7.25: Host-Key-Prüfung des SSH-Clients aus

*2026-10-11 · alt D71*

**Frage:** RouterOS 7.25: SSH-Client prüft Host-Keys

**Entscheidung:** Prüfung aus: Bootstrap (Manager und Geräte) und Rolle `base` setzen `known-hosts-validation=no` (nur, wo es die Property gibt)

**Verworfen:** Prüfung an, cfm-Wege per `known-hosts-trusted-subnets` frei · cfm pflegt `known-hosts` selbst (Keys der Manager im Manifest, Geräte-Keys beim Enroll)

**Begründung:** Nach einem Update steht die Prüfung auf `no`, nach Reset oder Neuinstallation auf `yes`. Dann scheitern die Übergabe des Manager-Bootstraps an sich selbst, der erste Pull eines Geräts und das Onboarding („host key not trusted“). Die Echtheit sichert cfm schon selbst ab: Manifeste sind signiert, der Secret-Push prüft die Identität (DS1.4). Ein vergessener Weg in einer Liste vertrauter Netze hätte ein Gerät abgeschnitten, auch beim Router-Umzug mit neuen Adressen

#### <a id="ds1.5.1"></a>DS1.5.1 · Host-Keys prüfen, wahlweise (`sshHostKeys`)

*2026-12-17 · Nutzer (TODO 126, Review für 1.0)*

**Frage:** Mit `known-hosts-validation=no` (DS1.5) kann sich ein Angreifer im MGMT-Netz als Manager ausgeben (Downloads
scheitern dann nur an der Signatur) oder als Gerät (`ssh-exec` des Managers, ohne Secrets dank DS1.4). Die in DS1.5
verworfene Pflege von `known-hosts` neu bewerten: Reset/Neuinstallation, Backup-Manager, Onboarding.

**Entscheidung:** Schalter `global.rsc` `"sshHostKeys"="pin"`, in 1.0 Standard aus; die Release-Notes empfehlen ihn
und kündigen an, dass er in einem späteren Release Standard wird (dann mit Warnung vorher, DG1.6). Mit `pin`:
* Geräte: Host-Keys der Adressen aus `managers` (je Adresse der Manager mit dieser IP im Inventar) im Manifest (`mk`),
  die Rolle `base` trägt sie als `cfm:kh:m` ein und schaltet die Prüfung an. Ohne `mk` (älterer Manager) bleibt sie
  aus (`cfm-SYS029`).
* Manager: zusätzlich alle aufgenommenen Geräte und `hook.hostKey` (`cfm:kh:d`, `$cfmKhLocal` nach dem Apply, beim
  Enroll, Schlüsselwechsel und Spiegel des Backups). Erster Kontakt: `known-hosts-trusted-subnets` = Onboarding-VLAN
  (Nutzer) plus die Adresse, mit der `$cfmEnroll` bzw. das Onboarding ein Gerät anspricht, bis sein Schlüssel
  feststeht (`cfmKhTmp`, 30 min). Ein Bestandsgerät per `$cfmEnroll ip=` ist damit Trust on first use – der Admin
  nennt die Adresse selbst.
* Schlüssel: `meta/hostkeys/<n>.pub` (OpenSSH, beim Enroll und Rekey geschrieben, der Backup spiegelt sie), sonst aus
  `meta/keys/<n>.pem` umgerechnet (Host-Key = SFTP-Schlüssel, DS2.5). Ein Rekey (`sftp=yes`) macht den neuen Schlüssel
  sofort bekannt: beim Gerät am Manager, beim Manager erst bei sich selbst, dann per `ssh-exec` auf allen Geräten
  (`$cfmKhPush`, ebenso `$cfmTrust`), noch bevor ein Gerät wieder zieht.
* Ersatz eines Managers (Nutzer: Host-Key im Vault statt Handarbeit oder Rückfall des Agents): Der private Host-Key
  jedes Managers liegt im Vault (`hostkey.<n>`, nur der Base64-Teil; beim Enroll, Rekey und nach dem Apply des
  Primary, falls er fehlt, sonst `$cfmHostKeySave`) und damit auch im Backup-Manager und im Vault-Backup.
  `$cfmHostKeyRestore` spielt ihn als Host-Key und als private Schlüssel der User ein.
* `$cfmCheck`: Fehler, wenn keine Adresse aus `managers` einem Manager mit Host-Key gehört (`cfm-CHK241`) – das
  Release schnitte sonst die Geräte ab; Warnung je Adresse ohne Schlüssel (`cfm-CHK244`, z.B. Backup noch nicht
  aufgenommen: die Geräte lassen sie aus), für fehlende Vault-Einträge und `hook.host` ohne `hostKey`. *Labor 17.12.:
  erst ein Fehler je Adresse – das blockierte eine Site, deren Backup-Manager noch fehlte.*

**Verworfen:** Standard an in 1.0 (ein Fehler im Verteilweg schneidet Geräte ab, Hardware-Test fehlt) · nur Konzept ·
kurz Prüfung aus beim Onboarding statt vertrautem Netz (ein Fenster für alle `ssh-exec`) · Hand plus Warnung bzw.
Rückfall des Agents bei Ersatz eines Managers (erzwingbar durch Blockieren) · Host-Keys im Inventar (Format von
`inventory.rsc` und den Werkzeugen) · alle Manager-Schlüssel je Adresse (RouterOS kennt nur einen Eintrag je Adresse)

**Begründung:** Bootstrap und Reset bleiben wie in DS1.5 (Prüfung aus bis zum ersten Apply; der Pull ist signiert),
die Prüfung greift ab dem ersten Apply mit `pin`. Die Schlüssel stehen dort, wo cfm sie ohnehin führt (Manifest,
`meta/`), ohne neue Datenquelle. Ein Watchdog-Rollback greift auch hier: Kann ein Gerät nach dem Apply keinen Manager
mehr erreichen, stellt er die vorige Konfiguration samt Prüfung aus wieder her. RouterOS-Eigenheiten (ein Eintrag je
Adresse, kein `set`, `trusted-subnets` nicht lesbar, Port egal): ROUTEROS-QUIRKS. Labor: `e2e.sh` 14t,
`e2e-onboard.sh pin`.

##### <a id="ds1.5.2"></a>DS1.5.2 · Altes Manifest noch einmal ausliefern: `pin` statt Versionsprüfung

*2026-12-25 · Nutzer (TODO 130, Review für 1.0)*

**Frage:** Ein Manifest ist mit dem Schlüssel des Geräts unterschrieben, aber nicht als neuestes erkennbar. Wer ein altes
aufhebt (lesen kann es jedes aufgenommene Gerät) und sich im MGMT-Netz als Manager ausgibt, brächte ein Gerät auf einen
alten Stand zurück.

**Optionen (gewählt fett):** Agent lehnt kleinere Versionen ab · **`sshHostKeys` `pin` auf Hardware erproben und später zum
Standard machen** · so lassen

**Begründung:** Mit `pin` erkennt das Gerät den falschen Manager schon beim Verbinden, das schützt auch die Secrets. Eine
Versionsprüfung stünde im Notfall im Weg: Ein beförderter Backup-Manager oder ein Manager ohne `rings.dat` liefert
womöglich kleinere Nummern aus.

**Nachtrag 2026-12-27 (Nutzer):** Die Warnung vor dem neuen Standard kommt schon mit 1.0.1. Ohne Eintrag `sshHostKeys` in
`global.rsc` meldet `$cfmCheck` `cfm-CHK248`. `"off"` galt schon als „aus“, heißt jetzt „bewusst aus“ und bleibt es auch, wenn
`pin` Standard wird. Am Verhalten ändert 1.0.1 nichts.

### <a id="ds2"></a>DS2 · Secrets und Sicherung

#### <a id="ds2.1"></a>DS2.1 · Rück-Export ohne Secrets

*2026-09-11 · alt D10*

**Entscheidung:** nur Export ohne Secrets

**Verworfen:** Export + verschl. Backup · Export mit Secrets

**Umsetzung:** `/export terse` (ohne `show-sensitive`). DR: zentrale Secrets liegen verschlüsselt im Vault (DS2.3); individuelle Secrets (Geräte-Key, MAC-Schlüssel) entstehen beim Onboarding und werden im DR-Fall per erneutem Onboarding neu erzeugt.

#### <a id="ds2.2"></a>DS2.2 · Secrets per Secret-Push

*2026-09-11 · alt D11*

**Thema:** Secrets-Transport

**Entscheidung:** Secret-Push per SSH

**Verworfen:** secrets.rsc nur auf Managern · Secrets nur lokal

**Umsetzung:** Nachträglich geändert: RouterOS-SFTP kennt keine Verzeichnisrechte, also könnte jedes Gerät jede Datei lesen. Deshalb schreibt der Manager Secrets per `ssh-exec` direkt in die Geräte-Config. Es gibt nie eine Secret-Datei. Benutzer werden bis zum ersten Push `disabled` angelegt.

#### <a id="ds2.3"></a>DS2.3 · Vault im verschlüsselten Manager-Backup

*2026-09-11 · alt D12*

**Entscheidung:** verschl. Manager-Backup

**Verworfen:** Vault-Datei mit Skript-Crypto

**Umsetzung:** Vault-Einträge sind deaktivierte `/ppp secret` namens `cfm:<key>`. Das Passwortfeld ist *sensitive*: Es fehlt im Export, ist aber im AES-verschlüsselten `/system backup` enthalten (zentrales Passwort). `$cfmVaultBackup` legt es in `vault/` ab, der Git-Hook spiegelt es.

##### <a id="ds2.3.1"></a>DS2.3.1 · Jeder neue Vault-Eintrag zählt die Version hoch

*2026-12-26 · Befund auf Hardware (TODO 136), Behebung in 1.0.1*

**Frage:** Backup-Manager und Vault-Backup holen sich den Vault nur, wenn `ver` in `meta/vault.dat` steigt. Das tat bisher nur
`$cfmSecret` und `$cfmRekey`. Aufnahme (`mac.<SN>`), Registrierung mit Passwort (`init.<SN>`) und `$cfmHostKeySave`
(`hostkey.<name>`) schrieben still. An einem Standort fehlte ein Gerät deshalb fast drei Wochen auf dem Backup-Manager; nach
einer Übernahme hätte er ihm kein Manifest signieren können. Und der mit DS1.5.1 versprochene Host-Key des Primary kam dort
nicht von selbst an.

**Entscheidung:** `$cfmVaultBump` zählt hoch, aufgerufen von allen drei Wegen und von `$cfmRekey`. `$cfmHostKeySave` nur, wenn
sich der Schlüssel geändert hat.

**Verworfen:** eigene Version nur für Backup-Manager (ein zweiter Zähler für einen seltenen Vorgang) · in `$cfmVaultSet` selbst
hochzählen (`$cfmSecret` und `$cfmWgKey` schreiben `vault.dat` danach mit weiteren Feldern und überschrieben den Wert).

**Begründung:** Nach einer Aufnahme bekommen dadurch alle Geräte einmal den Secret-Push. Er setzt dieselben Werte noch einmal,
`$cfmRekey` macht es seit jeher so. Bestehende Lücken schließt der nächste Eintrag oder einmal
`$cfmSecretPush host=<backup-manager>`. Labor: `e2e.sh` 14b und 14t.

#### <a id="ds2.4"></a>DS2.4 · Externe Sicherung über einen Git-Host

*2026-09-11 · alt D13*

**Entscheidung:** SSH-Exec → Git-Host

**Verworfen:** HTTP-Webhook · Log/Mail

**Umsetzung:** Hook-Events: `release`, `rollback`, `promote`, `state` (neue Geräte-Exporte, entprellt), `audit`, `vault`, `onboard`. Der Git-Host holt per SFTP und committet (`tools/git-host/cfm-git-sync`).

*Nachtrag 2026-12-31 (TODO 140, technisch, nicht abgefragt):* Erster Lauf der ganzen Kette im Labor (`e2e.sh` Schritt 21).
`ssh-exec` wartet genau 60 s auf das Ende des Befehls; danach meldete der Manager einen Fehler, obwohl der Abgleich
durchlief. Der Git-Host antwortet deshalb nach höchstens `WAIT` Sekunden und arbeitet im Hintergrund weiter. Er holt nur noch
Versionen, die im Repo fehlen oder einen anderen Index haben (vorher jedes Mal alle, im Labor 4,4 von 6,7 MB). Ein
Fehlercode der Gegenseite steht jetzt als Warnung `cfm-MGR008` im Log, vorher als Info. Ein neuer `hook.hostKey` gilt schon
für das Release, das ihn einführt. Der Benutzer `cfm-git` (Gruppe `cfm-dev`: `ssh,ftp,read`) darf per SFTP wirklich nur lesen.

#### <a id="ds2.5"></a>DS2.5 · SFTP-Schlüssel rotieren, Geräte-User auf dem Backup

*2026-10-08 · alt D67*

**Frage:** SFTP-Schlüssel rotieren (Rest von TODO 8) und Geräte-User auf dem Backup

**Optionen (gewählt fett):** Umfang: **beides zusammen** – der Spiegel überträgt `meta/keys/<name>.pem`, der Backup legt `cfmd-<name>` selbst an; `$cfmRekey … sftp=yes` · nur die Backup-Lücke · nur die Rotation; Manager-Geräte: **zweiphasig gleich mitbauen** · Manager erst ausnehmen; ab wann Geräte vom Backup ziehen: **erst nach der Beförderung – die User liegen gesperrt bereit, `$cfmPromoteManager` schaltet sie frei** · Agent fragt immer zuerst den Primary, Backup nur als Notfall · zusätzlich Schutz vor älteren Manifesten (Ringwechsel bringen legitim kleinere Versionen)

**Begründung:** Der SFTP-Schlüssel eines Geräts ist sein exportierter ed25519-Host-Key (DS1.4) – eine Rotation ändert deshalb den Host-Key mit (SSH-Clients melden das einmal). Ablauf ohne Lücke: neuer Host-Key auf dem Gerät → neuer Schlüssel *zusätzlich* bei `cfmd-<name>` → Gerät importiert den privaten Schlüssel → alter Schlüssel weg. Ein Manager-Schlüssel ist zugleich der Trust-Key im User `cfm` aller Geräte: Er kommt erst auf **alle** aufgenommenen Geräte; fehlt eines, bricht die Rotation ab und `$cfmTrust` stellt den alten Stand her (sonst sperrte sich der Manager bei einem Gerät aus, das gerade offline ist). Erst dann ersetzt der Manager die privaten Schlüssel **aller** User mit Schlüssel (alles Kopien des Host-Keys: `cfm`, Admin-User aus `users`), danach entfernt `$cfmTrust` den alten überall, die Bootstrap-Datei wird neu geschrieben. Der private Teil eines Manager-Schlüssels liegt nur Sekunden als Datei auf dem Gerät (dessen Geräte-User dürfen per SFTP lesen) und sonst nur im Speicher der Funktion. `$cfmDevUser` merkt einen Hash des Schlüssels im Kommentar und lässt einen User mit passendem Hash und genau einem Schlüssel stehen – so kostet der Abgleich auf dem Backup bei jedem Spiegel fast nichts. Nach einer Rotation hat der Backup bis zu seinem nächsten Spiegel (≥ 5 min) noch den alten Schlüssel. Ein Git-Host (`hook`) kennt den alten Manager-Schlüssel weiter – `$cfmRekey` weist darauf hin. Ohne Beförderung hat der Backup nie einen neueren Stand als der Primary – auszuliefern brächte nichts, konnte aber ältere Stände verteilen; die Geräte laufen im Ernstfall bis zur Beförderung mit ihrem Stand weiter. Den User für sich selbst legt der Backup nicht an (sein Agent zöge sonst aus dem eigenen Spiegel, Labor: v12 statt der neuen Version; er überspringt sich weiter, solange der User fehlt, TODO 44); `$cfmPromoteManager` legt ihn an (`$cfmDevUsersOn`). Weil die Schlüssel schon abgeglichen sind, greift die Beförderung sofort.

##### <a id="ds2.5.1"></a>DS2.5.1 · Unbeförderter Backup weist SSH der Geräte ab

*2026-11-08 · Nachtrag, Hardware-Befund*

**Frage:** Fällt der Primary aus, probieren die Agenten den Backup-Manager und scheitern an den gesperrten Usern
`cfmd-*`: `login failure for user cfmd-… via ssh` (`system,error,critical`), an einem Standort 65 Einträge in 25 min,
auch im Syslog. Fehlversuche von Admins sollen im Log bleiben.

**Optionen (gewählt fett):** **Firewall am Backup: SSH von Geräte-Adressen per TCP-Reset abweisen, bevor sie sich
anmelden** · Log-Regel mit `regex` (RouterOS kennt keine Verneinung; Ersatzkonstrukt unhandlich) · Agent probiert einen
Ersatz-Manager nach einem Fehlschlag erst nach einer Pause wieder (weniger, aber nicht null) · so lassen

**Entscheidung:** Ein Gerät mit Rolle `manager-backup` ohne `meta/PROMOTED` bekommt im input-Block (`fwb`, auf einem
Router der Zonen-Block `fw`) nach ICMP eine Regel `reject tcp-reset` für den SSH-Port aus `services` mit Quelle
`cfm-bkssh`. Die Liste füllt `$cfmBkSsh` (`lib.rsc`) aus dem gespiegelten Inventar: MGMT-Adressen aller Geräte, deren
Rolle keinen Manager enthält, ohne die Adressen aus `managers` und die eigenen. `$cfmDevUsersOn` (Teil von
`$cfmPromoteManager`) entfernt die Regel sofort; der nächste Apply nach der Beförderung legt sie nicht mehr an (die
Liste räumt die GC ab).

**Begründung:** Die Meldung unterscheidet sich von der eines Admins nur im Text, und `/system/logging` filtert per
`regex` nur positiv. Ein TCP-Reset kommt vor der Anmeldung, RouterOS loggt dann nichts; der Agent scheitert sofort
statt nach dem SSH-Handshake. Über das Inventar statt über das ganze MGMT-Netz, damit ein Admin im MGMT-VLAN (Rückfall
über ein getaggtes VLAN am Trunk) und der Primary (Push, `$cfmExec`) frei bleiben. Ein Gerät, das nach dem letzten
Spiegel aufgenommen wurde, fehlt bis zum nächsten Apply des Backups in der Liste – es erzeugt dann wie bisher Einträge.
Labor: `e2e.sh` Schritt 14g.

##### <a id="ds2.5.2"></a>DS2.5.2 · Geräte-User folgen dem Inventar

*2026-12-25 · Entscheidung des Nutzers: löschen statt sperren*

**Befund:** Nach dem Löschen eines Geräts aus dem Inventar blieb `cfmd-<name>` auf beiden Managern stehen. Das Gerät
konnte dort weiter lesen.

**Optionen (gewählt fett):** **löschen** · sperren (ohne Vorteil: Der User enthält nichts Eigenes, sein Passwort ist
zufällig, sein Schlüssel steht in `meta/keys/<name>.pem`)

**Entscheidung:** `$cfmDevUserSync` gleicht in jedem Tick ab. Es löscht den User, wenn weder Name noch Seriennummer
(Kommentar des Users) im Inventar stehen, und meldet `cfm-ONB140`. Ein umbenanntes Gerät behält also seinen Zugang.
Steht ein aufgenommenes Gerät im Inventar, hat aber keinen User, legt der Primary ihn an (`cfm-ONB141`); auf dem
Backup-Manager tut das der Spiegel. `meta/keys/<name>.pem` und `mac.<Seriennummer>` im Vault bleiben, damit ein Gerät
ohne neue Aufnahme zurückkommen kann.

**Grenzen gegen Versehen:** Gelöscht wird erst, wenn zwei Abgleiche nacheinander das Gerät vermissen. `$cfmEnroll` legt
den User kurz vor dem Eintrag im Inventar an, ein Tick dazwischen nähme ihn sonst wieder weg. Bei leerem oder nicht
lesbarem Inventar geschieht nichts. Eine offene Sitzung überlebt das Löschen ihres Users und liest weiter (Labor
7.25.3), der Abgleich beendet sie deshalb samt laufenden Jobs. Labor: `e2e.sh` Schritt 14g.

#### <a id="ds2.6"></a>DS2.6 · Private Schlüssel als Datei: lesende User solange aussperren

*2026-12-25 · Review für 1.0, Entscheidung des Nutzers, betrifft auch 0.9.x*

**Befund:** RouterOS gibt private SSH-Schlüssel nur als Datei her und nimmt sie nur aus einer Datei. cfm exportierte so den
Host-Key eines Managers, der zugleich sein Schlüssel für alle Geräte ist, für etwa eine Sekunde. Ein User mit den Rechten
von `cfm-dev` las ihn im Labor (7.25.3) bei 10 von 10 Exporten mit, per SSH, SFTP und API. Ein übernommenes Gerät hätte
damit das ganze Netz erreicht. Der Onboarding-Schlüssel stand außerdem im Log: `/file/add contents=` protokolliert den
Inhalt, mit Syslog auch über das Netz.

**Optionen (gewählt fett):** **lesende User sperren, Sitzungen und Jobs beenden** · nur sperren (offene Sitzungen lesen
weiter) · zufälliger Dateiname oder RAM-Disk (die Dateiliste zeigt beides) · SSH per Firewall anhalten (beendet keine
Hintergrundjobs, die auch ein lesender User mit `:execute` starten kann)

**Entscheidung:** `$cfmKeyGuard` umschließt jeden Export und Import: `$cfmHostKeySave`, `$cfmHostKeyRestore`, `$cfmRekey …
sftp=yes`, `$cfmEnroll` eines Managers, das Hinterlegen für neue Admins (Rolle `manager`) und den Onboarding-Schlüssel.
Betroffen sind alle User ohne das Recht `policy`. Lässt sich eine Sitzung nicht trennen, exportiert cfm nicht
(`cfm-SEC036`). Der Scheduler `cfm-keyguard` verhindert zwei Exporte zugleich (`cfm-SEC035`) und gibt die User nach
2 Minuten frei, falls ein Lauf abbricht. Auf ein laufendes `cfm-lease`, `cfm-netbox-run` oder `cfm-cert-pull` wartet die
Sperre bis zu 20 s, weil sie dessen Sitzung sonst mittendrin träfe.

Den eigenen öffentlichen Schlüssel nimmt das Onboarding jetzt aus `meta/keys/` statt aus einem Export. `$cfmRekey` lässt
auch auf Geräten ohne Manager-Rolle keine Schlüsseldatei mehr zwischen zwei Schritten liegen. Den Onboarding-Schlüssel
schreibt `$cfmKeyFile` ohne Log-Eintrag.

**Folgen:** Holt ein Gerät in diesen ein bis drei Sekunden gerade Dateien, versucht es der Agent noch einmal. Home Assistant
verbindet sich neu.

**Grenzen:** Der Bootstrap eines Managers exportiert ohne diese Sperre, dort gibt es noch keine lesenden User. Sitzungen
per RADIUS (`/user aaa`) sperrt sie nicht. Labor: `e2e.sh` Schritt 14g, `e2e-onboard.sh key`.

### <a id="ds3"></a>DS3 · Benutzer und Dienste

#### <a id="ds3.1"></a>DS3.1 · Werks-User `admin` automatisch abschalten

*2026-09-12 · alt D25*

**Entscheidung:** automatisch abschalten

**Verworfen:** behalten

**Umsetzung:** `adminUser="disable"` (Standard): Die Rolle `base` schaltet `admin` ab, sobald auf dem Gerät ein User aus `users` aktiv ist, nie vorher. Das Gerät meldet den effektiven Wert (inkl. Hostfile-Ausnahme) im Status; steht dort `disable`, schaltet der Manager `admin` beim Secret-Push gleich mit ab (kein zusätzlicher Apply, der mit anderen Läufen kollidieren könnte). Die Rolle `manager` hinterlegt den Manager-Schlüssel auch für diese User, damit die `$cfm…`-Befehle ohne `admin` funktionieren. Ausnahme pro Gerät per Hostfile (`"keep"`).

*DS3.2 · Admin-SSH-Keys in einer gemeinsamen Datei – abgelöst durch DS3.3, siehe [Archiv](#ds3.2).*

#### <a id="ds3.3"></a>DS3.3 · Admin-SSH-Keys je Person

*2026-10-04 · alt D65*

**Löst ab:** DS3.2: Eine gemeinsame Datei für alle Admin-User erlaubte keinen Entzug je Person.

**Optionen (gewählt fett):** Ablage: **eine Datei je User `work/authorized_keys.<user>` (OpenSSH-Format)** · Präfix `<user>:` je Zeile in einer Datei · Zuordnung über den Key-Kommentar (`user@host`); Verhältnis zur gemeinsamen Datei: **nur noch je User – `authorized_keys` gilt nicht mehr, `$cfmCheck` lehnt sie ab** (Prüfung 2026-11-30 entfernt, alle Standorte umgestellt) · Vereinigung (gemeinsame Keys für alle plus je User) · Datei je User ersetzt die gemeinsame; Abgleich: **gezielt über den Fingerprint (fehlende anlegen, übrige entfernen)** · alles neu schreiben, nur wenn sich die Datei ändert · wie bisher bei jedem Apply alles neu; User ohne Datei: **unangetastet** · entfernen, sobald irgendeine Key-Datei existiert

**Begründung:** Entzug pro Person ohne Nebenwirkung auf andere; das OpenSSH-Format bleibt, die Datei lässt sich direkt aus `~/.ssh/*.pub` zusammenstellen. RouterOS 7.24 nimmt den Key per `/user/ssh-keys/add user= key=` direkt an und liefert die ID; der `fingerprint` ist lesbar, ein `comment`/`set` gibt es nicht, und `:convert` kennt kein SHA-256 – den Fingerprint eines Soll-Keys erfährt `base` deshalb nur, indem es ihn anlegt; hat der User ihn schon, entfernt es den neuen Eintrag gleich wieder. So gibt es nie einen Moment ohne Key, und Log und Zähler nennen nur echte Änderungen (Apply idempotent). Scheitert ein Key, entfernt `base` für diesen User nichts (ein halber Sollzustand sperrt niemanden aus). Im Probelauf ist kein `add` möglich – dort Abgleich näherungsweise über den Kommentar (`info`). Folge von „unangetastet“: Eine gelöschte Datei entzieht nichts; alle Keys einer Person entzieht eine geleerte Datei. Umstellung der Sites: Keys nach `authorized_keys.<user>`, alte Datei auf dem Manager löschen – die vorhandenen Keys bleiben stehen (gleicher Fingerprint).

#### <a id="ds3.4"></a>DS3.4 · Dienst `reverse-proxy` aus

*2026-09-30 · technisch, nicht abgefragt*

Der Dienst `reverse-proxy` (TODO 30) steht in der Dienstliste der Rolle `base` wie `www-ssl`, ist also aus, sofern `services` ihn nicht nennt. RouterOS 7.2x schaltet ihn ab Werk auf Port 443 ohne Adressbeschränkung ein; ältere Versionen kennen ihn nicht (`$cfmSet` findet dann nichts). `$cfmCheck` meldet unbekannte Dienstnamen (z.B. `http`) und doppelte Ports in `services` als Fehler.

#### <a id="ds3.5"></a>DS3.5 · WebFig per HTTPS zurückgestellt

*2026-10-01 · technisch, nicht abgefragt*

WebFig per HTTPS (TODO 25) ist zurückgestellt, bis Let's Encrypt über acme-dns mit einer öffentlichen Domain steht. *Aufgelöst durch DS3.6.*

#### <a id="ds3.6"></a>DS3.6 · Zertifikate einer öffentlichen CA: Schlüssel auf dem Gerät, Signer außerhalb

*2026-11-23 · Nutzer (abgestimmt 2026-11-20, Transport 2026-11-23)*

**Thema:** `www-ssl` und `api-ssl` mit einem Zertifikat einer öffentlichen CA (Let's Encrypt), TODO 25.

**Optionen (gewählt fett):** Wer stellt aus: **zentraler Signer außerhalb von RouterOS (z.B. certbot mit acme-dns, DNS-01)** · eingebauter ACME-Client jedes Geräts (`/certificate/add-acme`, für eigene Domains nur HTTP-01: Port 80 jedes Geräts aus dem Internet, öffentliche DNS-Einträge je Gerät) · eigene CA auf dem Manager (Browser vertrauen ihr nicht); Schlüssel: **erzeugt das Gerät selbst, nur der CSR geht hinaus** · zentral erzeugt und per Secret-Push verteilt; Transport: **der Signer liest die CSRs am Manager per SSH als User ohne Schreibrecht (`ssh,read`) und startet ein Skript mit `dont-require-permissions`, das die Zertifikate per HTTP vom Signer holt** · Signer schreibt per SFTP auf den Manager (bräuchte `ftp` = Schreibzugriff auf alle Dateien) · REST; Namen: **`<name>.<domain>` je Gerät (eigenes Zertifikat, eigener Schlüssel)** · ein Zertifikat für alle; Erneuern: **das Gerät erzeugt rechtzeitig (`renew`, Standard 30 Tage) einen neuen Schlüssel und CSR, der Signer signiert jeden neuen CSR** · Signer verlängert nach Laufzeit mit demselben Schlüssel.

**Begründung:** Ein privater Schlüssel als Datei auf dem Manager widerspräche DS2.2 (RouterOS-SFTP kennt keine Verzeichnisrechte, jedes Gerät könnte ihn lesen). CSR und Zertifikat sind öffentlich: Sie dürfen über SFTP, HTTP ohne TLS und das Manifest laufen; geprüft wird am Ziel (das Gerät nimmt ein Zertifikat nur, wenn der Import den privaten Schlüssel dazu findet und der Name stimmt; der Signer prüft Signatur, Name unter einer erlaubten Domain und dass das Zertifikat zum CSR passt). Weil das Gerät die Erneuerung auslöst, braucht der Signer keine Laufzeitlogik, und jede Erneuerung bringt einen frischen Schlüssel. Der Signer-User kann nichts ändern; das Skript `cfm-cert-pull` holt nur von der festen Adresse `tls.signer`.

**Umsetzung:** `global.rsc` `tls` = `{"signer";"from";"services";"renew"}`. Gerät (`lib/base.tls.rsc`, vom Agent bei jedem Lauf geladen, nicht nur beim Apply): RouterOS 7.25 legt mit `/certificate/add` (Vorlage) und `create-certificate-request key-passphrase=` die Dateien `certificate-request.pem` und `certificate-request_key.pem` (verschlüsselt) an; die Vorlage selbst hat keinen Schlüssel. Der Agent hebt beide in `cfm/out/tls.csr` und `cfm/tls.key` auf (Passphrase = Anfang des Geräteschlüssels). Beim Import zuerst die Kette (Blatt und Zwischenzertifikat), dann den Schlüssel: RouterOS hängt ihn an das passende Zertifikat (Flag `K`) und löscht beide Dateien. Das Blatt heißt `cfm-tls`, die Kette `cfm-tls-ca-<skid>`, beide `trusted=no`; `www-ssl` liefert die Kette mit aus (Labor: `openssl s_client` mit der Test-CA „verify ok“). Manager: `$cfmCollect` holt den CSR nach `state/<name>/tls.csr`; `$cfmTlsPull` (Skript `cfm-cert-pull`) legt Zertifikate unter `live/c/<serial>.pem` ab und trägt Name, Pfad und SHA-512 ins Manifest (`tls`, wie `ros` nicht im Manifest-Hash des Agents: ein Zertifikat ist kein Apply). `base` bindet `cfm-tls` an die Dienste aus `tls.services` (bis dahin `certificate=none`) und öffnet SSH auf Managern für `tls.from`. Signer: `tools/cert-signer/` (certbot `--csr` mit acme-dns-Hook, im Labor eine Test-CA). Labor: `e2e.sh` Schritt 14n.

##### <a id="ds3.6.1"></a>DS3.6.1 · Meldung bei TLS-Fehler oder baldigem Ablauf

*2026-12-01 · Nutzer (TODO 25, Rest)*

**Frage:** Ein Zertifikat, dessen Erneuerung hängt (Signer aus, acme-dns gestört), fiel bisher nur in `$cfmTlsStatus`
oder im Log auf. Wann soll `notify` melden?

**Entscheidung:** Neue Meldung `ev` `tls` (`key` `tls:<Gerät>`, `level` `warning`) im Manager-Tick, wie die übrigen
Zustände einmal bei „on“ und einmal bei „wieder ok“. „on“ bei einem Fehler des Agents (`st` `err` oder Text in `e`:
CSR, Import) oder bei weniger als `notify.tlsWarn` Resttagen (Standard `14d`, wie `licWarn`; `$cfmCheck` prüft die
Zeitangabe). Ein Gerät ohne Zertifikat (Resttage −1, kurz nach dem Einschalten von `tls`) meldet nichts. Die Meldung
steht auch in `cfm-fleet` (Home Assistant).

**Verworfen:** nur Ablauf · nur Fehler · eine eigene Schwelle je Gerät.

**Begründung:** Das Gerät fordert 30 Tage vor dem Ablauf (`tls.renew`) einen neuen CSR an. Sind es weniger als
14 Tage, hat die Erneuerung zwei Wochen lang nicht geklappt. Ein Fehler beim CSR oder Import betrifft dagegen sofort.
Labor: `e2e.sh` 14f.

##### <a id="ds3.6.2"></a>DS3.6.2 · Signer: jedes Gerät nur mit eigenem Namen

*2026-12-25 · Review für 1.0, betrifft auch 0.9.x*

**Befund:** Den CSR schreibt das Gerät. Der Signer prüfte nur, ob der Name unter einer erlaubten Domain liegt. Ein
übernommenes Gerät hätte ein gültiges Zertifikat für den Manager oder einen anderen Namen der Domain bekommen, auch über
eine nachgemachte Kopfzeile im CSR.

**Entscheidung:** Der Signer liest die CSRs base64-kodiert, eine Zeile je Gerät. Er signiert nur `<gerät>.<domain>` und
die Namen aus `extra_names` (`TCS017`). Diese lassen sich auf bestimmte Geräte beschränken
(`{"dns.<domain>": ["rtr1","rtr2"]}`), sonst bekäme jedes Gerät ein Zertifikat für die DNS-Selbstbedienung. Im Subject
darf nur ein CN stehen: Bei zweien prüfte der Signer den ersten, die CA nähme womöglich den zweiten.

#### <a id="ds3.7"></a>DS3.7 · Skripte mit Eigentümerrechten nur für ihren User

*2026-12-25 · Review für 1.0*

**Befund:** `cfm-lease` und `cfm-netbox-run` tragen `dont-require-permissions`, damit ihr eingeschränkter User sie starten
kann. Starten konnte sie damit jeder User mit Leserecht, z.B. `cfmd-<gerät>`.

**Entscheidung:** Beide laufen nur, solange ihr eigener User angemeldet ist (`/user/active`), sonst `cfm-MGR071`. Den
Aufrufer selbst sieht ein solches Skript nicht: Als Eigentümer des Laufs nennt RouterOS den Eigentümer des Skripts.

**Grenze:** Während der User angemeldet ist, könnte auch ein anderer das Skript starten. Es liest seine Eingaben aber nur
aus der Übergabe seines Users.

## <a id="do"></a>DO · Onboarding

### <a id="do1"></a>DO1 · Werksgeräte aufnehmen

#### <a id="do1.1"></a>DO1.1 · Erstzugriff: Push in die Werks-Config

*2026-09-12 · alt D21*

**Thema:** Erstzugriff auf Werksgeräte

**Entscheidung:** Push in die Werks-Config

**Verworfen:** Netinstall-Station · Push + Branding-Paket

**Umsetzung:** Der Manager meldet sich mit `admin` + Aufkleber-Passwort (aus der Vorab-Registrierung) an und lädt Skripte per SFTP als `*.auto.rsc` hoch (werden sofort ausgeführt). Netinstall und Branding stehen in [TODO.md](TODO.md).

#### <a id="do1.2"></a>DO1.2 · Anschlussort: temporärer Onboarding-Port

*2026-09-12 · alt D22*

**Entscheidung:** am Zielort, temporärer Onboarding-Port

**Verworfen:** am Zielort (Onboarding-VLAN dauerhaft) · Werkbank-Port

**Umsetzung:** `$cfmOnboard sw=<switch> port=<port>` schaltet genau einen Port vorübergehend ins Onboarding-VLAN (untagged, die normalen tagged VLANs bleiben). Nach erfolgreichem Onboarding stellt ein erzwungener Apply des Switches das Port-Profil aus dem Hostfile wieder her. Ein Fail-safe-Timer auf dem Switch tut das spätestens nach Ablauf der Zeit.

*Nachtrag 2026-12-07 (TODO 115, Hardware):* Weil die normalen tagged VLANs bleiben, muss der Port das MGMT-VLAN schon
getaggt führen (Trunk-Profil) – nach dem Bootstrap spricht das Gerät nur noch MGMT getaggt. `$cfmOnboard` fragt das
am Switch ab und lehnt einen Port ohne MGMT getaggt ab (`cfm-ONB101`); an einem Access-Port sperrte zudem BPDU-Guard
die Werks-Bridge (RSTP) eines Routers.

#### <a id="do1.3"></a>DO1.3 · Freigabe per Vorab-Registrierung

*2026-09-12 · alt D23*

**Entscheidung:** Vorab-Registrierung

**Verworfen:** immer manuell · vollautomatisch

**Umsetzung:** `$cfmRegister` (Seriennummer, Name, Rolle, Ring, MGMT-IP, Aufkleber-Passwort → Vault). Nur passende Seriennummern werden aufgenommen; unbekannte landen in `$cfmPending` und werden per `$cfmApprove` freigegeben.

#### <a id="do1.4"></a>DO1.4 · Onboarding-VLAN 88

*2026-09-12 · technisch, nicht abgefragt*

**Onboarding-VLAN 88 = `192.168.88.0/24`**, bewusst passend zur Werks-IP `192.168.88.1` neuer Geräte. Gateway `.250` (Router), DHCP `.100–.199` vom Primary-Manager (für Geräte mit DHCP-Client in der Werks-Config, z.B. APs im CAPs-Modus). Die Manager erreichen die Geräte direkt auf Layer 2 und haben dort die Host-Adresse ihrer MGMT-IP.

#### <a id="do1.5"></a>DO1.5 · Zweistufiger Push: Probe, dann Reset mit Bootstrap

*2026-09-12 · technisch, nicht abgefragt*

Stufe 1 (Probe) liest Seriennummer/Modell/Version und stößt ggf. das Update an. Stufe 2 lädt den gerätespezifischen Bootstrap hoch und setzt das Gerät per `reset-configuration no-defaults=yes run-after-reset=` auf eine leere Config mit genau diesem Bootstrap zurück (keine Werks-Firewall/-DHCP-Reste). Danach läuft das normale `$cfmEnroll`.

#### <a id="do1.6"></a>DO1.6 · Eine Sitzung gleichzeitig, Werksgeräte finden

*2026-09-12 · technisch, nicht abgefragt*

**Immer nur eine Onboarding-Sitzung gleichzeitig** (alle Werksgeräte haben `192.168.88.1`).

**Werksgeräte findet der Manager unter `192.168.88.1` oder über ihre DHCP-Lease** im Onboarding-VLAN. Geräte mit PoE-Eingang nur an ether1 (hAP) starten dafür im CAPs-Modus (Reset-Taster ~10 s): Dort ist ether1 ein Management-Port mit DHCP-Client ohne Firewall, statt WAN-Port mit Firewall.

#### <a id="do1.7"></a>DO1.7 · Onboarding hinter einem unverwalteten Switch

*2026-09-30 · alt D50*

**Frage:** Onboarding hinter einem Switch, den cfm nicht verwaltet

**Entscheidung:** `$cfmOnboard manual=yes [name=] [sw= port=]`: Der Admin schaltet den Port selbst ins Onboarding-VLAN und zurück; kein Fail-safe, kein Push an den Switch, `sw`/`port` nur als Notiz; am Ende eine Warnung im Log, den Port zurückzustellen

**Verworfen:** `sw=-` · `port=manual`

**Begründung:** Hardware-Befund (TODO 31): Beim ersten Gerät hinter dem noch nicht übernommenen Core-Switch musste die Sitzung von Hand in `meta/onboard.dat` angelegt werden, und der Manager versuchte in jedem Tick, sich am Switch anzumelden. Ein eigener Schalter ist selbsterklärender als ein Sonderwert.

#### <a id="do1.8"></a>DO1.8 · Branding-Paket mit cfm-Stub und Netinstall-Station (geplant)

*2026-11-11 · Plan, noch nicht umgesetzt*

**Frage:** Zurückgesetzte oder neue Geräte ohne Aufkleber-Passwort ins Onboarding bringen (TODO, Abschnitt Onboarding;
DO1.1 hatte Netinstall und Branding zurückgestellt).

**Optionen (gewählt fett):** Netinstall-Server: **Container auf einem MikroTik des Standorts (tikoci/netinstall), an
einem Standort auf dem Backup-Manager mit Speicherkarte, ohne den dortigen Companion-Container zu stören** (Nutzer) · VM/LXC auf
Proxmox plus Laptop · nur Laptop; Stub (Default-Config im Branding-Paket): **ein generisches Paket für alle Standorte:
DHCP-Client, Identity `cfm-new`, SSH-Zugang für `admin` nur mit dem öffentlichen Teil eines standortübergreifenden
Onboarding-Schlüsselpaars (privater Teil im Vault jedes Managers)** (Nutzer) · Paket je Standort mit dem Manager-Hostkey ·
festes Onboarding-Passwort; GUI: **Login-Seite mit cfm-Start, Skin für die Gruppe `cfm-dns`, Logo/ASCII-Logo/Identity
„cfm“, CAPs-Mode-Skript** (Nutzer, alle vier)

**Begründung und Stand:** Plan in [NETINSTALL.md](NETINSTALL.md), Prototyp in `tools/branding/` (Login-Seite, Stub,
CAPs-Mode-Skript, Skin, Baubeschreibung für den Branding Maker). Umsetzung: TODO 79.

##### <a id="do1.8.1"></a>DO1.8.1 · Onboarding-Schlüssel nur beim User `cfm-onb` (O3)

*2026-12-18 · Nutzer (Variante A2), Branch `v0.9.2-dev`*

**Frage:** Der Stub lässt `admin` nur mit dem öffentlichen Onboarding-Schlüssel herein. `ssh-exec` und `/tool/fetch`
nehmen den privaten Schlüssel des ausführenden Users, bei `cfm` und den Admin-Usern ist das der Host-Schlüssel des
Managers, je Manager ein eigener. Wie kommt der Manager an den gemeinsamen Schlüssel?

**Optionen (gewählt fett):** A1: ein gemeinsamer `cfm`-Schlüssel für alle Manager, `$cfmTrust` verteilt ihn an alle
Geräte · **A2: eigener lokaler User `cfm-onb` auf dem Manager, nur er hat den privaten Onboarding-Schlüssel** (Nutzer) ·
B: Liste der Manager-Schlüssel im Paket

**Entscheidung:** Der private Schlüssel liegt im Vault (`$cfmSecret key=onboard.key value=<Base64-Zeile>`, PKCS#8 aus
`openssl genpkey -algorithm ed25519`). Hat der Vault ihn, legt die Rolle `manager` die Gruppe und den User `cfm-onb` an
(`ssh,ftp,read,write,test`, nur von der eigenen MGMT-IP). `$cfmOnbKey` importiert je Onboarding-Sitzung den privaten
Schlüssel für `cfm-onb` und den Host-Schlüssel des Managers als dessen erlaubten Schlüssel und prüft den Weg per
`ssh-exec`. In Stufe 1 versucht der Tick den Schlüssel zuerst: `ssh-exec` als `cfm-onb` an die eigene MGMT-IP, von dort
`/tool/fetch sftp://` als `admin` ohne Passwort. Scheitert das, kommen wie bisher die Aufkleber-Passwörter. Die
Folgeschritte der Sitzung (Ergebnis der Probe, Bootstrap, `cfm-go`) nehmen denselben Weg.

**Begründung:** Die Manager-Schlüssel, Rekey, `$cfmTrust` und alle Geräte bleiben unverändert. Der gemeinsame Schlüssel
öffnet nur frisch zurückgesetzte Geräte mit dem Stub. Nach Stufe 2 hat `admin` ihn nicht mehr (`reset-configuration
no-defaults=yes`). Ein Leck bedeutet also: Zugriff auf Geräte im Werkszustand im Onboarding-VLAN, nicht auf die Flotte.
Ohne Schlüssel im Vault bleibt alles wie bisher. Labor: `e2e-onboard.sh fresh key`.

#### <a id="do1.9"></a>DO1.9 · device-mode in der Probe, Warten auf die Freigabe am Gerät

*2026-11-26 · Nutzer (TODO 101)*

**Frage:** Neue Geräte kommen im device-mode `home`, der `/tool/fetch` und den Scheduler sperrt (Befund 2026-11-25, hAP
ax² mit 7.25.2). Das Onboarding lief bis zum Enroll und scheiterte dort („not allowed by device-mode“). Freigeben lässt
sich der Modus nur am Gerät (Taster oder Strom). Was soll das Onboarding tun?

**Optionen (gewählt fett):** **warten und erneut proben** (Nutzer) · sofort mit Fehler und Anleitung abbrechen

**Entscheidung:** Die Probe liest `/system/device-mode` und meldet `devmode` (Modus) und `devmiss` (gesperrt von dem,
was cfm braucht: `fetch`, `scheduler`, dazu `flagged`). Ist `devmiss` nicht leer, geht die Sitzung nach der
Seriennummer und vor der Update-Entscheidung in den Status `devmode`: Anleitung in `msg`, beim ersten Mal eine Warnung
im Log und eine Meldung (`ev=onboard`, `once`), und `onboard.timeout` beginnt einmal neu. Alle 2 min geht sie über `wait`
zur nächsten Probe (das erneuert auch den Fail-safe am Port); ist der Modus frei, läuft das Onboarding weiter. Die Probe
löscht ihr altes Ergebnis jetzt zuerst, damit der Manager kein früheres liest. `$cfmEnroll` (Bestandsgeräte) bricht mit
demselben Hinweis ab.

**Begründung:** Den Taster drückt ohnehin jemand vor Ort, oft kurz nach dem Einstecken. Mit dem Warten muss danach
niemand die Sitzung neu starten. Ohne Menü (vor 7.17) bleibt `devmiss` leer und alles wie bisher. Labor:
`e2e-onboard.sh fresh devmode` (CHR mit `mode=home`, bestätigt durch einen harten Neustart der VM).

### <a id="do2"></a>DO2 · Bestandsgeräte und Inventar

#### <a id="do2.1"></a>DO2.1 · Bestandsgerät übernehmen, das noch selbst routet

*2026-09-23 · technisch, nicht abgefragt · alt D43*

**Entscheidung:** Rolle `switch` plus Hostfile-Schlüssel `cpuVlans`, `gw`/`dns`/`ntp`, `bridgeFrames`, Freigaben in `local-input` per `post.rsc`; Aufnahme ohne Reset mit `$cfmEnroll noapply=yes` und `$cfmPlan` vor dem ersten Apply

**Verworfen:** erst nach dem Router-Umzug übernehmen · Rolle `router` sofort (kollidiert mit den laufenden Gateway-Adressen)

**Umsetzung:** Hardware-Befund (Core-Switch mit L3 im Switch-Chip): Der erste Apply der Rolle `base` hätte die Bridge aus den VLANs der eigenen VLAN-Interfaces genommen (Routing weg), Default-Route, DNS und NTP auf das Gerät selbst gesetzt (es ist das MGMT-Gateway) und mit dem input-Block DHCP-, NTP- und SNMP-Server abgeschnitten – still, ohne dass der Watchdog etwas merkt. Die Schlüssel greifen nur, wo das Hostfile sie setzt, und nur ohne Rolle `router`. `noapply` installiert Agent und Schlüssel mit ausgeschaltetem Scheduler, damit `$cfmPlan` jede Änderung zeigt, bevor etwas passiert; der erste Apply schaltet den Scheduler ein. Ohne Reset bleiben Objekte ohne cfm-Tag stehen (Skripte, Dienste); die Bootstrap-Route trägt den Tag `cfm:rt:default`, damit `gw=` sie übernimmt statt eine zweite Default-Route anzulegen.

#### <a id="do2.2"></a>DO2.2 · Nur aufgenommene Geräte ansprechen

*2026-09-30 · alt D49*

**Frage:** Welche Inventar-Einträge spricht der Manager an?

**Entscheidung:** Nur aufgenommene Geräte = Geräteschlüssel `mac.<Seriennr.>` im Vault (dasselbe Kriterium wie bei den Manifesten, `$cfmEnrolled`). Push, Secret-Push, Trust, Rekey (`all=yes`), Collect, Auto-Promote und `$cfmUpgrade` lassen die übrigen aus; `$cfmPush` nennt sie in einer Sammelzeile, `$cfmStatus` zeigt „nicht aufgenommen“

**Verworfen:** nur Platzhalter-Seriennummern (`SERIAL-…`, leer) ausschließen

**Begründung:** Befund an einem Standort (TODO 28): Drei noch nicht aufgenommene Geräte erzeugten bei jedem Release eine Fehlerzeile und beim Secret-Push eine Warnung; ein fremdes Gerät unter der geplanten Adresse wäre mit angestoßen worden. Auch ein per `$cfmRegister` eingetragenes Gerät ist bis zum Enroll nicht erreichbar. Nebenbei hielten solche Einträge den automatischen Ring-Aufstieg und `$cfmUpgrade ring=/all=yes` auf (Status ohne Architektur).

#### <a id="do2.3"></a>DO2.3 · Onboarding-Plan aus der Topologie

*2026-12-06 · Nutzer (TODO 113)*

**Frage:** Wie plant der Wizard das Onboarding – in welcher Reihenfolge, mit welchen Ports, und wie mit Geräten, die
schon laufen?

**Optionen (gewählt fett):** Automatik: Plan und Warteschlange am Manager · nur Plan mit Befehlen · **Plan jetzt,
Warteschlange als eigener TODO-Punkt** (Nutzer, TODO 114); Topologie: **je Gerät „hängt an Gerät/Port“** (Nutzer) · nur
Reihenfolge nach Rollen; Bestandsgeräte: **je Gerät wählbar: neu, Bestand mit Reset, Bestand ohne Reset, außerhalb
von cfm** (Nutzer) · nur neu oder Bestand mit Reset

**Umsetzung (*technisch, nicht abgefragt*):** Jedes Gerät nennt Uplink-Port und Gegenstelle (Gerät und Port, oder
„Bestandsnetz“). Daraus entsteht ein Baum: Beide Enden eines Kabels bekommen ein Trunk-Profil (`trunk-ap` zum AP) und,
wenn beide Geräte cfm verwaltet, einen Eintrag `links` für `$cfmLinks` (zu einem Gerät außerhalb von cfm nicht: die
Prüfung erwartet die Gegenstelle im Inventar, CHK180). Reihenfolge in `ONBOARDING.md`: Primary-Manager per Bootstrap (6.2), Secrets (6.3),
dann die Router samt den Geräten auf dem Weg dorthin, danach der Baum Ebene für Ebene vom Manager nach außen, innerhalb
einer Ebene Switch, Backup-Manager, CAPsMAN, AP (6.4). Für ein neues Gerät steht `$cfmRegister` und `$cfmOnboard
sw=<Gegenstelle> port=<Port>`, wenn die Gegenstelle im Plan vorher aufgenommen ist, sonst `manual=yes` mit dem Hinweis,
den Port von Hand ins Onboarding-VLAN zu legen (DO1.7); Bestand mit Reset und ohne Reset folgen 7.3 (vorher Export und
Backup); Geräte außerhalb von cfm erscheinen nur als Gegenstelle. Ein Gerät steht im Plan nie vor seiner Gegenstelle;
Zyklen und fehlende Gegenstellen meldet der Wizard vor dem Download.

**Begründung:** Ein Gerät ist erst über seine Gegenstelle erreichbar; Router zuerst, weil sie Gateway und den
Internetzugang für das RouterOS-Update beim Onboarding stellen (6.4). Die Warteschlange am Manager ändert
`mgr-onboard.rsc` und braucht eigene Tests – der Plan hilft schon ohne sie.

#### <a id="do2.4"></a>DO2.4 · Onboarding-Warteschlange am Manager

*2026-12-09 · Nachtschicht (TODO 114); Nutzer am selben Abend: CSV als Quelle, Port neu umschalten statt Warnung*

**Frage:** Wie arbeitet der Manager mehrere registrierte Geräte nacheinander ab – Format, Verhalten bei Fehlern,
Zusammenspiel mit Releases (offen aus DO2.3)?

**Optionen (gewählt fett):** Format: **Befehle am Manager (`$cfmOnboardQueue add …`), dazu optional eine hochgeladene
CSV (`add file=`, Nutzer: „sonst bei mehr als 3 Geräten sehr umständlich“); der Wizard schreibt beides** · nur
Befehle · nur Datei; Fehler/Timeout: **anhalten** ·
überspringen · wählbar; Releases: **der Tick schaltet den Port in jedem Zustand neu um, in dem das Werksgerät erreichbar sein
muss; keine Warnung** (Nutzer 2026-12-09) · warnen · `$cfmRelease` sperren

**Umsetzung:** `meta/onbqueue.dat` hält Zustand (`run`/`stop`/`halt`), Fehlertext und die Liste; ein Eintrag ist Text
`<name> <sw> <port> <manual>` (mit Leerzeichen, damit `:deserialize` nichts umdeutet). `add` nimmt nur registrierte,
noch nicht aufgenommene Geräte (Name wie im Inventar, ohne Leerzeichen). Das Ende einer Sitzung im Onboarding-Tick
(Erfolg, Fehler, Timeout) und `$cfmOnboardAbort` rufen `$cfmOnbQDone`: War es der Kopf der Liste, fliegt er bei Erfolg
heraus und die nächste Sitzung startet sofort über `$cfmOnboard` (dieselben Prüfungen wie von Hand), sonst hält die
Warteschlange an (Log `cfm-ONB118`, `notify`). Scheitert der Start (Gegenstelle nicht erreichbar, Port ohne MGMT
getaggt), hält sie ebenso an. Eine von Hand gestartete Sitzung hält nichts an; danach geht es mit dem Kopf weiter.
Der Onboarding-Tick bleibt unverändert, solange keine Sitzung läuft (Scheduler prüft nur `onboard.dat`).
Der Tick schaltet den Port in `wait`, `probe`, `eval`, `pending`, `devmode` und `push` vor dem Upload jede Minute neu
um (eine SSH-Verbindung zum Switch je Minute); ein Release während der Sitzung kostet so höchstens eine Minute.
Danach (Bootstrap, Enroll) spricht das Gerät MGMT getaggt, der zurückgesetzte Trunk-Port trägt es. Der Wizard schreibt die Befehle ab zwei neuen Geräten, deren
Gegenstelle vorher im Plan aufgenommen wird; Bestandsgeräte und Geräte hinter Switches ohne cfm bleiben von Hand.
CSV: Kopfzeile mit Spaltennamen (`name`, `sw`, `port`/`manual`, optional `serial`, `ip`, `role`, `ring`, `pw`), Trenner
`;` (Excel deutsch) oder `,`; erst alle Zeilen prüfen, dann registrieren (mit `serial`) und eintragen – ein Fehler
lässt alles unverändert. Eine Datei mit Passwörtern löscht der Manager danach (sie stünden sonst im Klartext in
`/file`); `tools/upload-seed.sh` lädt CSV-Listen nie hoch, sie landen also nicht in `work/` und damit in keinem
Release. Der Wizard legt `onboarding-queue.csv` mit den Geräten der Warteschlange ins ZIP.

**Begründung:** Befehle passen zu den übrigen Schritten in `ONBOARDING.md`, brauchen keinen Upload und lassen sich
von Hand ergänzen. Anhalten statt überspringen, weil Folgegeräte im Baum oft am gescheiterten Gerät hängen und dann
ohnehin scheitern würden. Ein Release sperren hätte automatische Releases (Git-Sync) aufgehalten; bisher brach ein
Release in `probe`/`eval` die Sitzung nach dem Timeout ab, mit dem Neu-Umschalten nicht mehr, die Warnung entfällt.

### <a id="do3"></a>DO3 · Manager aufsetzen

#### <a id="do3.1"></a>DO3.1 · Manager-Bootstrap auf leerer Config

*2026-09-13 · technisch, nicht abgefragt*

`bootstrap-manager.rsc` setzt das Gerät mit `clean="yes"` zuerst per `reset-configuration no-defaults=yes keep-users=yes run-after-reset=` zurück und läuft danach selbst weiter; `keep-users` erhält User, Passwörter und SSH-Schlüssel. Das run-after-reset-Skript läuft als Systemnutzer `*sys` ohne SSH-Schlüssel, und die Dienste starten erst nach ihm (siehe [Eigenheiten](ROUTEROS-QUIRKS.md)). Deshalb richtet es nur `post`, den MGMT-Zugang und den User cfm mit einem Einmal-Passwort ein. Ein Scheduler lädt nach dem Hochfahren per SFTP mit diesem Passwort eine `.auto.rsc` an 127.0.0.1 hoch, die RouterOS als cfm ausführt; sie legt einen Scheduler an, der cfm gehört und den eigentlichen Bootstrap samt Selbst-Enroll ausführt. Danach bekommt cfm ein neues Zufallspasswort. Die Stufen erkennt die Datei an Markierungsdateien, Fortschritt und Fehler stehen im Log. So bleiben keine Reste einer Werks- oder CAPs-Config; auf einem bestehenden Manager wird der Reset verweigert. Verworfen: ein zweiter Import von Hand nach dem Reset (einfacher, aber nicht automatisch).

## <a id="dv"></a>DV · RouterOS-Versionen

### <a id="dv1"></a>DV1 · Updates und Versionen

#### <a id="dv1.1"></a>DV1.1 · Update aus dem Internet beim Onboarding

*2026-09-12 · alt D24*

**Thema:** RouterOS-Version

**Entscheidung:** Update aus dem Internet

**Verworfen:** Zielversion vom Manager · nur Mindestversion

**Umsetzung:** Das Probe-Skript prüft den Kanal (`rosChannel`) und installiert Updates. Das Onboarding-VLAN darf über den Router nur die MikroTik-Update-Server erreichen (FQDN-Adressliste). `rosMin` ist Abbruchkriterium, falls kein Update möglich ist.

*Nachtrag 2026-12-07 (TODO 115, Hardware):* Die Probe stellt vorher die Uhr auf das Datum des Managers – ein hEX S
ohne Echtzeituhr startete mit 2026-06-01, die Prüfung lehnte das Zertifikat ab, und das Onboarding lief still mit
7.23.1 weiter. Eine gescheiterte Prüfung meldet jetzt `cfm-ONB100`; `rosMin` bleibt das Abbruchkriterium.
Funktionen, die eine neuere Version brauchen als `rosMin` (SNMP mit SHA256 ab 7.25), lassen ältere Geräte mit
Warnung aus, statt den Apply scheitern zu lassen.

#### <a id="dv1.2"></a>DV1.2 · Pakete vom Manager, Neustart nur per Befehl

*2026-09-13 · alt D30*

**Thema:** RouterOS-Versionen

**Optionen (gewählt fett):** Pakete: exakte Version aus dem Internet · **Manager hält Pakete** · nur Kanal; Neustart: Wartungsfenster · sofort · **nur per Befehl (sofort oder einmaliges Fenster)**

**Umsetzung:** `$cfmUpgrade ver=… host=|ring=|all=yes [at=…]`. Der Manager lädt vor dem Rollout alle Pakete (routeros + Zusatzpakete) für alle betroffenen Architekturen nach `pkgPath/<ver>/`; fehlt eins, startet nichts. Der Auftrag steht im signierten Manifest (Feld `ros`, zählt nicht zum Manifest-Hash). Der Agent lädt per SFTP, prüft die Größe (Hashes gehen nicht: `/file get` liest nur ~60 KB; die Signatur prüft RouterOS beim Installieren) und startet sofort oder per Scheduler neu. Ältere Zielversion = `/system/package/downgrade`. Ein erfolgloser Neustart wird nicht wiederholt (`fehlgeschlagen`). Versionen, die kein Gerät installiert hat und kein Auftrag nennt, löscht der Manager. Platzprüfung: DV1.3, Probe ohne Auftrag: DV1.4, Geräte mit wenig Flash: eingebautes Update (DV1.5).

*Nachtrag 2026-11-05 (TODO 7, technisch, nicht abgefragt):* Der Backup-Manager spiegelt `meta/upgrade.dat` und die
Pakete der offenen Aufträge in seine eigene Ablage (Pfad im Auftrag umgeschrieben, je Datei nur bei abweichender Größe,
Versionen ohne offenen Auftrag gelöscht; zu wenig Platz: Warnung). Nach einer Beförderung laden die Geräte dort. Nie zwei
Spiegel-Läufe zugleich (Sperre `cfmMirBusy`, verfällt nach 30 min): Zwei Abrufe in dieselbe Datei löschten sich im
Labor gegenseitig die Teildatei; der Tick überspringt dann, `$cfmMirror wait=yes` wartet. Labor: `e2e.sh` Schritt 13.

#### <a id="dv1.3"></a>DV1.3 · Platz für Pakete auf kleinen Geräten

*2026-09-30 · alt D51*

**Frage:** Platz für RouterOS-Pakete auf kleinen Geräten

**Entscheidung:** Doppelt prüfen: Der Agent meldet `free-hdd-space` im Status (`fs`, nicht bei Geräten mit `flash/`-Verzeichnis, deren Wurzel im RAM liegt); `$cfmUpgrade` erteilt Geräten, bei denen Pakete + 1 MB Reserve nicht passen, keinen Auftrag. Der Agent prüft vor dem Download erneut, lädt dann nichts und meldet „Platz fehlt“ (kein neuer Versuch)

**Verworfen:** nur Agent · nur Manager

**Begründung:** Hardware-Befund hEX RB750Gr3 (16 MB Flash, 2,4 MB frei, `routeros` ~12 MB, TODO 38): Ein halb voller Flash lässt auch Config und Log scheitern. Der Platz kann sich zwischen Auftrag und Download ändern. Für solche Geräte gibt es seit DV1.5 das eingebaute Update (der Weg über eine RAM-Disk geht nicht, Labor).

#### <a id="dv1.4"></a>DV1.4 · Fehlende Pakete am Manager ohne Internet

*2026-09-30 · alt D52*

**Entscheidung:** `$cfmUpgrade … check=yes`: Probe ohne Download und ohne Auftrag – je Gerät Version, Architektur, Bedarf, freier Platz, Urteil, dazu alle fehlenden Dateien mit Ablageort und Download-URL. Der echte Auftrag nennt ebenfalls alle fehlenden Pakete auf einmal. Pakete gelten nur mit NPK-Kennung (`1e f1 d0 ba`, per `/file/read`) als gültig statt über eine Mindestgröße

**Verworfen:** nur die volle Liste beim Auftrag

**Begründung:** Befund an einem Standort: Das MGMT-VLAN hat kein Internet, Pakete kommen von Hand nach `cfm/pkg/<ver>/`. Bisher brach der Auftrag beim ersten fehlenden Paket ab. Die Mindestgröße (erst 100, dann 20 KB) war ein Notbehelf (TODO 37).

##### <a id="dv1.4.1"></a>DV1.4.1 · Prüfsummen von MikroTik (SHA-256) für Pakete

*2026-12-20 · Nutzer (TODO 37)*

**Frage:** MikroTik legt neben jedes Paket eine Prüfsumme `<paket>.npk.sha256` (`<hex>  <dateiname>`, auf
download.mikrotik.com und upgrade.mikrotik.com, auch für RCs und `all_packages-*.zip`; eine Sammelliste gibt es
nicht). Wo nutzt cfm sie?

**Optionen (gewählt fett):** **Linux-Seite (`upgrade-mirror.py`) und ein eigenes Prüfwerkzeug (`tools/npk-verify.py`)
für Pakete, die von Hand auf den Manager kommen; der Manager prüft, falls RouterOS hashen kann** · nur
`upgrade-mirror.py` · nur Manager

**Entscheidung:** `upgrade-mirror.py` holt zu jedem Paket die `.sha256` mit und verwirft ein Paket mit falscher
Prüfsumme (`TUM013`); fehlt sie, bleibt es bei der NPK-Kennung mit Warnung (`TUM014`). Pakete aus dem Zwischenspeicher
prüft er beim ersten Ausliefern bzw. vor `--export` (ohne Netz gegen die `.sha256` daneben). `tools/npk-verify.py`
prüft Dateien und Verzeichnisse vor dem Hochladen nach `cfm/pkg/<ver>/` (Prüfsumme daneben, sonst von
download.mikrotik.com; `--save` legt sie ab, `--offline`, `--strict`). Der Manager (`$cfmUpgrade`) bleibt bei der
NPK-Kennung.

**Begründung:** RouterOS kann per Skript keine SHA-256 rechnen: `:convert transform=` kennt `md5` und `sha512` (Labor
7.25.2, 2026-12-20), und das nur über eine Zeichenkette – ein Paket (12–20 MB) lässt sich nicht in einem Stück lesen
(`/file get` bis ~60 KB, DV1.1). MikroTik veröffentlicht nur SHA-256. Die Signatur prüft RouterOS ohnehin beim
Installieren; die Prüfsumme fängt vorher abgeschnittene oder falsche Dateien ab, bevor sie auf die Geräte gehen.
Tests: `tools/npk-verify-test.py` (Werkzeug und Spiegel, ohne Netz).

#### <a id="dv1.5"></a>DV1.5 · Eingebautes Update für Geräte mit 16 MB Flash

*2026-10-03 · alt D63*

**Frage:** RouterOS-Update auf Geräten mit 16 MB Flash (TODO 38)

**Entscheidung:** `$cfmUpgrade … via=internet` bzw. `via=mirror mirror=<IP>`: das eingebaute Update des Geräts (`/system/package/update/install`); für den Spiegel setzt der Agent befristet einen statischen DNS-Eintrag `upgrade.mikrotik.com` → Spiegel und `mode=http`, danach zurück. Spiegel: `tools/upgrade-mirror.py <ver>` (hält die Version fest, holt den Rest bei Bedarf von MikroTik)

**Verworfen:** nur `via=internet` · nur Spiegel · nur Anleitung

**Begründung:** Laborversuch (CHR 7.24.2 → 7.24.5): Pakete in einer RAM-Disk (tmpfs) installiert RouterOS beim Neustart nicht; das eingebaute Update ließ sich dagegen per DNS-Umleitung und `mode=http` auf einen lokalen Spiegel lenken. Es braucht dort nur `NEWESTa7.<Kanal>`, `<ver>/CHANGELOG` und die Pakete (`packages.csv` der installierten Version fragt es an, kommt aber ohne aus). Mit wenig Flash kommt das eingebaute Update zurecht (Hardware: ein CRS328 mit 1,7 MB frei hat sich so aktualisiert). Es installiert nur die angebotene Version und kein Downgrade – der Agent vergleicht `latest-version` mit dem Auftrag. Die Pakete sind von MikroTik signiert; HTTP gilt nur für die Dauer des Updates. Kanal der Zielversion: RCs in `testing`, Betas in `development` (upgrade.mikrotik.com 2026-10-20: `NEWESTa7.testing` 7.25rc2, `NEWESTa7.development` 7.26beta3) – bis zum Code-Review vom 2026-10-20 nahmen Agent und Spiegel für Betas `testing`, eine Beta per `via=internet` scheiterte damit.

#### <a id="dv1.6"></a>DV1.6 · Versionsangaben: Präfix `v` und Kanal

*2026-10-11 · technisch, nicht abgefragt*

Versionsangaben überstehen den JSON-Umlauf nur geschützt (`:deserialize` macht aus `7.24.5` die IP-Adresse `7.24.0.5`). Befund 2026-10-11: Der Agent merkte sich die geflashte RouterBOARD-Firmware als `"7.24.5"` in `state.json`, der Schutz „je Firmware-Version höchstens ein Neustart“ (2026-09-23) griff deshalb nie – wird eine geflashte Firmware nicht aktiv, hätte der Agent bei jedem Lauf neu geflasht und neu gestartet. Jetzt trägt der Wert das Präfix `v` (wie die Werte im Manifest). Befund im Labor auf 7.25rc1: RouterOS meldet die Version ohne Kanal („7.25.1“ statt „7.24.5 (stable)“), beim Manager wurde daraus eine IP-Adresse (`7.25.0.1`, `7.25` → `7.0.0.25`), `$cfmUpgrade` hätte ein Update nie als erledigt erkannt. Jetzt hängt der Agent den Kanal an. `tools/rsc-check.py` meldet solche ungeschützten Werte (Regel `json-type`); die Regel fand im alten Stand auch den Fehler der Firmware-Sperre.

#### <a id="dv1.7"></a>DV1.7 · Downgrade nur auf Versionen, die das Gerät annimmt

*2026-12-25 · Review für 1.0, aus TODO 49 vorgezogen*

**Befund:** RouterOS 7.25.3 bringt eine Sperre mit, die bisher nur 7.26rc2 hatte: Laut device-mode (`allowed-versions`)
installiert ein Gerät nur noch Versionen aus bestimmten Bereichen (`7.24.4..7.*,7.23.7..7.23.*,6.49.22..6.49.*`). Bei
einer älteren startet es neu und bleibt auf seiner Version. cfm meldete danach nur `cfm-APL057`, ohne Grund.

**Entscheidung:** Der Agent meldet die Bereiche im Status (`av`). `$cfmUpgrade` erteilt für eine Version außerhalb keinen
Auftrag und nennt den Grund, auch mit `check=yes`. Die übrigen Geräte bekommen ihren Auftrag. Hat jemand am Gerät
`install-any-version` freigegeben, gilt keine Grenze. Angaben in anderer Form (7.25.2: `7186604..7ffffff,7.23.7+,…`)
halten nichts auf.

#### <a id="dv1.8"></a>DV1.8 · Der Manager räumt vor seinem eigenen Update auf

*2026-12-30 · Nutzer (TODO 141)*

**Befund:** Der Manager wird meist als Letzter aktualisiert. `$cfmPkgPrune` lässt die Pakete einer Version liegen, solange ein
Gerät sie installiert hat, also genau die seiner eigenen. Beim Update liegen dann drei Sätze im Flash: der alte, der neue und
die Kopie des neuen im Wurzelverzeichnis, die RouterOS installiert. Auf einem CRS418 blieben so rechnerisch 7 MB frei.

**Optionen (gewählt fett):** Pakete der laufenden Version vor dem eigenen Update immer löschen · **nur wenn es eng wird** · nur
warnen

**Entscheidung:** `$cfmUpgrade` löscht die Pakete der laufenden Version des Managers, wenn nach dem Laden weniger als 20 MB
frei blieben **und** kein anderes Gerät diese Version noch hat (auch kein offener Auftrag sie nennt). Es meldet das und schreibt
es ins Log (`cfm-ROS047`), `check=yes` kündigt es nur an. Braucht ein anderes Gerät die Pakete noch, bleiben sie, mit Hinweis.
Wer viel Platz hat oder Pakete nach `pkgPath` legt, behält sie als Rückweg.

**Umsetzung:** `$cfmPkgSelf` (`lib/mgr-ros.rsc`). Zählt für den Manager der freie Platz von jetzt statt des gemeldeten, weil der
Status vom letzten Lauf stammt und die eben geladenen Pakete nicht kennt. Labor: `e2e.sh` Schritt 22.

## <a id="dp"></a>DP · Ports und VLANs

### <a id="dp1"></a>DP1 · Ports und VLANs

#### <a id="dp1.1"></a>DP1.1 · Port-Profile

*2026-09-11 · alt D14*

**Thema:** VLAN ↔ Port

**Entscheidung:** Port-Profile

**Verworfen:** explizite Listen je Port

**Umsetzung:** Profile `trunk`, `trunk-ap`, `access:<vid>`, `hybrid:<vid>`, `wan`, `off` (später `vport:<vid>`, DP1.2). Neue VLANs erscheinen automatisch auf passenden Trunks. Bonds bekommen ihr Profil wie jeder Port (DP2.1).

#### <a id="dp1.2"></a>DP1.2 · Router/Manager als VM mit einer Karte je VLAN

*2026-09-17 · alt D40*

**Thema:** Router/Manager in einer VM mit einer Karte je VLAN und Spanning Tree

**Entscheidung:** RSTP auf der VM-Bridge abschalten (`stp="none"` im Hostfile)

**Verworfen:** eine Trunk-Karte statt einer Karte je VLAN (kostet Durchsatz, weil CHR-Lizenzen je Interface begrenzen) · lassen und nur den BPDU-Guard weglassen

**Umsetzung:** Die Karten der VM führen über die Bridge des Virtualisierungshosts alle ins selbe Netz. Für RSTP sieht das wie eine Schleife aus (es blockierte Ports und schnitte damit ganze VLANs ab), und die VM streut ihre BPDUs ungetaggt in jede dieser Karten, die der Host dann je VLAN taggt. Die Trennung leistet dort das VLAN-Filtering. Als Sicherheitsnetz warnt `$cfmCheck` bei `stp="none"`, wenn zwei Ports untagged im selben VLAN liegen oder mehrere Ports getaggte VLANs führen – dann wäre die Schleife echt. Auf Switches bleibt RSTP unverändert an; Ports zu Hypervisoren nehmen das Profil `vport` (kein BPDU-Guard, weil die Host-Bridge BPDUs durchreicht).

#### <a id="dp1.3"></a>DP1.3 · Vorhandene VLAN-Interfaces unter fremdem Namen

*2026-10-17 · alt D87*

**Entscheidung:** Natürlicher Schlüssel `$cfmVlanKey`: zuerst das Interface `vlan<VID>`, sonst eines auf der Bridge mit dieser VLAN-ID; `$cfmEnsure` übernimmt es und benennt es in `vlan<VID>` um (Rollen `base`, `router`, `manager`) (Nutzer, 2026-10-17)

**Verworfen:** weiter nur über den Namen · nur über Bridge und VLAN-ID

**Begründung:** Verweise auf das Interface (Adressen, DHCP-Server, Listen, Firewall) gehen in RouterOS über die ID und bleiben am umbenannten Interface. Der Name bleibt der erste Schlüssel, damit nichts anderes als bisher übernommen wird. Im Probelauf unterbleibt das Umbenennen: Objekte am Interface erscheinen dort noch als „neu“, der Apply übernimmt sie. Labor: `e2e.sh` Schritt 9 (Interface `GAST` mit VID 40 und Router-Adresse).

#### <a id="dp1.4"></a>DP1.4 · Umschaltbarer Port (Dockingstation)

*2026-11-05*

**Frage:** An einer Dockingstation hängen abwechselnd der Admin-Laptop (Haupt-VLAN ungetaggt, alle anderen getaggt) und
ein Firmen-Laptop, der nur ins Gäste-VLAN darf (TODO 65b). 802.1X steht aus (TODO 16). Wie schaltet man den Port um,
ohne jedes Gerät ohne Profil ins Gastnetz zu schicken?

**Optionen (gewählt fett):** Port fest auf Gast (`hybrid:<gast>`) · Port-Profil per Skript, Aufruf aus Home Assistant
(API-User am Gerät) · **Port-Profil per Skript, Aufruf von Hand oder am Mode-Taster des Geräts**; Profil im Zustand
Gast: `hybrid:<gast>` · **`access:<gast>`**; selbst zurückschalten nach einer Zeit: ja · **nein**

**Entscheidung:** Hostfile `"portSwitch"={"<name>"={"port"="ether5";"alt"="access:175";"button"="reset"}}`: Der Port
hat sein Profil aus `ports`/`portDefault` („normal“) und das `alt`-Profil. Die Rolle `base` legt die Skripte
`cfm-port-<name>-normal`, `-alt` und `-toggle` an (Rumpf `lib/base.portsw.rsc`, DG4.6); sie ändern nur diesen Port
(Bridge-Port, seine Einträge in den Bridge-VLANs, ggf. `cfm-iso` und `hw`), trennen danach den Link für 3 s und
schreiben den Zustand nach `<cfm>/port-<name>.txt`. Jeder Apply übernimmt den Zustand – ein Release schaltet nicht
zurück. `button="mode"` bzw. `"reset"` legt den Mode- bzw. Reset-Taster auf das toggle-Skript (ein Eintrag je Gerät;
ohne Taster eine Warnung; der Reset-Taster setzt beim Einschalten weiter zurück, das macht RouterBOOT). Kein
Auto-Zurück, kein API-Zugang (Nutzer, 2026-11-05 – API seit [DP1.4.1](#dp1.4.1); Reset-Taster: Nutzer, Geräte ohne Mode-Taster wie hAP be³ Media).

**Begründung:** Wie die schaltbare SSID (DW4.1): Schalten ohne Manager und ohne Apply (Sekunden statt eines Releases),
der Apply kennt den Zustand. Der Link-Abriss lässt das Gerät am Port per DHCP eine Adresse im neuen VLAN holen
(sonst behielte es die alte bis zum Ablauf der Lease) und ist zugleich die Rückmeldung – ein Summer fehlt vielen
Geräten. Ein Skript, das einen Apply anstieße, ginge vom Taster aus nicht: Der Agent holt das
Manifest nur als User `cfm` (Labor 2026-11-05). Die Werte je Zustand rechnet der Apply vor, das Skript liest nichts
aus den Site-Daten. `access:<gast>` statt `hybrid:<gast>`: Der Admin-Laptop braucht kein zweites Profil; am
Dock fehlt ihm im Gast-Zustand das MGMT-VLAN (Rückfall WLAN oder Konsole). Rückbau: `portSwitch` aus dem Hostfile –
der nächste Apply entfernt Skripte, Zustandsdatei und Taster-Belegung, der Port bekommt sein normales Profil.
Labor: `e2e.sh` Schritt 14 (EoIP-Interface als Port, CHR hat keinen Taster); auf Hardware offen.

**Nachtrag 2026-11-06 (Hardware):** Der Taster startet das Skript über `on-event="/system script run cfm-port-<name>-toggle"` (Code statt Name), und die Rolle setzt `hold-time=0s..1m` immer mit – sonst wirkt eine geänderte Belegung nicht (ROUTEROS-QUIRKS). Umschalten per Skript an einem hAP be³ Media bestanden (Gast-Adresse aus dem Pool am Dock, LAN gesperrt).

##### <a id="dp1.4.1"></a>DP1.4.1 · Umschaltbaren Port aus Home Assistant schalten

*2026-11-06 · Nachtrag, Hardware-Test*

**Frage:** Der Reset-Taster des hAP be³ Media löst unzuverlässig aus (normaler Druck 0 von 5, kräftiger 6 von 8) und
meldet nichts zurück; die Port-LED zeigt ACT, der Link-Abriss ist kaum zu sehen (TODO 76). Wie schaltet man den Port
mit Rückmeldung?

**Optionen (gewählt fett):** **API am Gerät mit dem Port** (wie DU2.1) · über den Manager (Manager-Skript schaltet per
ssh am Gerät); Rückmeldung nach einem Wechsel, der nicht von HA kommt: Abfrage alle 5 min · **das Gerät meldet jeden
Wechsel an den Webhook**

**Entscheidung:** Geräte mit `portSwitch` öffnen die RouterOS-API wie der CAPsMAN: derselbe Lese-User aus
`capsmanApi` (Gruppe `cfm-api`, `read,api,test`, Passwort per Secret-Push `user.<name>`), nur für `capsmanApi.from`.
User, Gruppe und Freigabe in `local-input` legt jetzt die Rolle `base` an (für CAPsMAN und Geräte mit `portSwitch`),
der Secret-Push setzt das Passwort auch dort: an jedem Gerät, auf dem es den User in `cfm-api` gibt (welches Gerät
einen `portSwitch` hat, weiß nur das Gerät; legt `base` den User neu an, fordert sie den Push an). HA startet mit
`tools/home-assistant/cfm_port.py <host> <name> normal|alt|state` die Skripte `cfm-port-<name>-normal` bzw. `-alt`
(setzen den Zustand fest, kein Toggle) und liest den Zustand aus `<cfm>/port-<name>.txt`. Jeder Wechsel – auch vom
Taster – geht als Meldung an `notify.url` (`ev` `port`, `state` `normal`/`alt`, `key` `port:<Gerät>:<Name>`, Felder
`port`, `interface`, `level` `info`); HA fragt daraufhin den Schalter neu ab. Der Taster bleibt (`button` optional).
(Nutzer, 2026-11-06)

**Begründung:** Gleiches Muster wie das Gast-WLAN (DW4.1): schaltet ohne Manager und ohne Release, der Zustand
kommt vom Gerät. Ein Weg über den Manager hinge an dessen Erreichbarkeit und bräuchte ssh-Rechte am Gerät. Die
Meldung ersetzt eine kurze Abfrage: Jede API-Abfrage schreibt zwei Zeilen ins Log des Geräts (DW4.1). Die Zustandsdatei
statt der PVID, weil `normal` und `alt` dieselbe PVID haben können. Der Manager liest im Secret-Push kein Hostfile:
Das setzt `cfmHost` auf dem Manager, auch mitten in dessen eigenen Apply (Labor 2026-11-06: cm2 holte danach v19 nicht
mehr – vermutlich, weil cm1 die Ports von cm2 übernahm) – das Passwort des Lese-Users geht deshalb im Push an alle Geräte und wird nur dort gesetzt,
wo es den User gibt. Die Freigabe am Router zielt jetzt auf die
MGMT-Zone statt auf die IP des CAPsMAN (Nachtrag DU2.1). Labor: `e2e.sh` Schritt 14 (EoIP-Port an sw1, Webhook-
Empfänger); auf Hardware offen.

#### <a id="dp1.5"></a>DP1.5 · Bridge-Port nach Profilwechsel neu in den Switch-Chip laden

*2026-12-06 · TODO 109; Umfang: Nutzer (Befragung vor der Nachtschicht); Beschränkung auf cfm-geführte Ports:
technisch, nicht abgefragt – zur Bestätigung*

**Frage:** Nach `access:177` → `hybrid:177` verwarf der Switch-Chip eines hAP be³ Media (QCA-8386, 7.25.2) getaggte
Frames weiter, obwohl Bridge-Port und VLAN-Tabelle stimmten; erst Aus/Ein des Bridge-Ports half
([ROUTEROS-QUIRKS.md](ROUTEROS-QUIRKS.md#auf-hardware-verifizierte-routeros-eigenheiten)). Wann und wo schaltet der
Apply den Port selbst?

**Entscheidung:** Ändert der Apply (Rolle `base`) an einem Bridge-Port mit `hw=yes` `pvid` oder `frame-types`,
schaltet er ihn nach der VLAN-Tabelle einmal aus und ein (1 s, Log `SYS018`) – nur bei echter Änderung, an allen
Chips; neue VLANs auf bestehenden Trunks lösen nichts aus. Den Port der Management-Verbindung schaltet er nicht,
er warnt nur (`SYS019`): gesucht über die MAC von Manager und Default-Gateway (ARP) in der Bridge-Host-Tabelle; ist der
Weg unbekannt (kein Eintrag, Gerät ist kein Manager), warnt er für jeden Port statt zu schalten. Der Probelauf nennt
das Aus/Ein (`SYS020`). Nur Bridge-Ports, die cfm schon führt (Kommentar `cfm…`): Der erste Apply nach der Übernahme
ändert fast jeden Port und schaltete sonst alle. Die Dock-Umschaltung (DP1.4) bleibt beim Link-Aus/Ein.

**Verworfen:** bei jedem Apply (Unterbrechung ohne Anlass) · nur QCA-8386 (andere Chips ungeprüft) · Uplink als
Hintergrund-Job zuletzt schalten (unterbricht den Weg zum Manager, RSTP) · auch bei neuen VLANs auf Trunks.

**Umsetzung:** `roles/base.rsc` (Liste `flap`). Labor: `e2e-mlag.sh` Schritt 12 stellt den Client-Port `sw2/ether5`
von `access:30` auf `hybrid:30` (Probelauf `SYS020`, einmal Aus/Ein `SYS018`, Client erreicht danach das Gateway,
nächster Apply ohne); `e2e.sh` Schritt 14 stellt `ether2` an cm1 (Weg zum Gateway, sw1 ist Router) und sw1 (Weg zum
Manager) um – beide nur `SYS019`, kein Aus/Ein. Der EoIP-Port `dock` hat kein `hw`, die CHR-Ethernet-Ports melden
`hw=yes`. Auf Hardware offen (TEST-STATUS).

### <a id="dp2"></a>DP2 · Bonds und MLAG

#### <a id="dp2.1"></a>DP2.1 · Bonds im Hostfile

*2026-10-12 · alt D74*

**Entscheidung:** Abschnitt `bonds` (`{"bond1"={"slaves"="sfp1,sfp2";"mode";"hash";"primary"}}`), das Profil steht wie bei jedem Port unter `ports` (`"bond1"="trunk"`)

**Verworfen:** Gruppe am Port-Profil (`"sfp1"="trunk@bond1"`)

**Begründung:** Der Bond ist ein Interface wie jedes andere, Profile, VLAN-Tabelle und `$cfmShow` behandeln ihn ohne Sonderfall. Standard: `802.3ad`, `lacp-rate=1sec`, `transmit-hash-policy=layer-2-and-3`; zweiter Modus `active-backup` (mit `primary`). `base` entfernt Bonds, die es nicht mehr geben soll, und nimmt Slaves vor dem Anlegen aus der Bridge – beides vor den Ports, sonst wären die Slaves dort noch belegt. Slaves gelten nicht mehr für `portDefault`/`ports` (`$cfmCheck` warnt). Labor: Ein 802.3ad-Port ohne LACP-Gegenstelle leitet weiter; ein einseitig umgestellter Uplink reißt also nicht sofort ab

#### <a id="dp2.2"></a>DP2.2 · MLAG-Paare

*2026-10-12 · alt D75*

**Entscheidung:** Zentrale Datei `mlag.rsc`: je Paar `nodes`, `primary`, `peer` (Ports der Verbindung beider Knoten), optional `stpPrio`, `lacpFallback`, `initDelay`, und `bonds` mit `id`, `ports`, `profile` (Ports als Text = auf beiden Knoten gleich, sonst je Knoten)

**Verworfen:** im Hostfile je Peer mit `partner`

**Begründung:** Beide Seiten an einem Ort, dadurch zwangsläufig konsistent (gleiche mlag-id, gleiches Profil). `base` legt den Peer-Bond `peer-<Paar>` an (LACP, alle VLANs getaggt, nur getaggte Frames), die MLAG-Bonds mit `mlag-id`, setzt nach dem VLAN-Filtering `mlag-peer-port` und `mlag-priority` (Primary 50, sonst 128) und schaltet L3-Hardware-Offloading ab (MikroTik: verträgt sich nicht mit MLAG). `stpPrio` des Paars gilt auf beiden Knoten. `$cfmCheck`: zwei Knoten aus dem Inventar im **selben Ring** (sonst liefe ein Knoten tagelang mit, der andere ohne MLAG), Primary einer davon, mlag-id eindeutig, Ports nicht zugleich im Hostfile, gleiche STP-Priorität, kein `stp="none"`. Voraussetzung RouterOS 7.22 (Bridge-Menü, sonst bricht `base` ab). `lacpFallback`/`initDelay` gibt es ab 7.25 (Werkseinstellung dort: `mlag-lacp-fallback=yes`, `mlag-init-delay=1m`). Labor: `e2e-mlag.sh`

### <a id="dp3"></a>DP3 · Isolation

#### <a id="dp3.1"></a>DP3.1 · IoT-Isolation über APs und Switches hinweg

*2026-10-12 · alt D76*

**Optionen (gewählt fett):** Einschalten: **VLAN-Attribut `isolate="yes"` in `vlans.rsc` mit Ausnahmen `isolateAllow` (Namen aus `leases.rsc` oder MAC-Adressen)** · ohne Ausnahmen · an der SSID/PPSK-Gruppe. Umfang: **über APs hinweg, Kabel-Ports, Freigaben mit Ports**; Proxy als Ziel später. WLAN: **Datapath der isolierten SSIDs mit `interface-list=cfm-iso`, Rolle `ap` trägt die Interfaces sonst selbst ein** · zentral über den CAPsMAN (`traffic-processing=on-capsman`). Kabel-Ports mit Hardware-Offload: **`hw=no` für isolierte Access-Ports, derselbe Bridge-Filter** · Regeln im Switch-Chip (modellabhängig, im Labor nicht prüfbar). Multicast zwischen Clients: **gesperrt** · erlaubt

**Begründung:** Client-Isolation am WLAN trennt nur Clients am selben Interface – auf Hardware nicht einmal die beiden Radios eines Geräts (2026-11-04, [Eigenheiten](ROUTEROS-QUIRKS.md)). Der Filter sitzt am Eingang jedes Client-Ports (Liste `cfm-iso`): Erlaubt sind Broadcast (ARP, DHCP), die Ausnahmen (Quell- oder Ziel-MAC), Frames an die VRRP-MAC (`00:00:5E:00:01:xx`) und an die Bridge-MACs der Router, IP aus dem eigenen Netz nach außerhalb und zu den Adressen der Router im VLAN (`.gw`, `.251`–`.254`, DR1.1) sowie ARP zu ihnen; Multicast wird vorher verworfen, alles andere am Ende. Ein Frame von Client zu Client endet so schon am Gerät des Absenders, auch wenn beide am selben Switch hängen. *Korrektur bei der Umsetzung:* Zuerst kam der Filter ohne Router-MACs aus (nur IP-Matcher). Mit e1000-Karten sah der Bridge-Filter die ungetaggt angekommenen Frames aber als `vlan`, die IP-Regeln griffen nicht, und die Clients erreichten das Gateway nicht ([Eigenheiten](ROUTEROS-QUIRKS.md)). Seitdem meldet der Agent die MAC seiner Bridge im Status (VLAN-Interfaces haben keine eigene), der Manager schreibt die MACs aller Geräte mit Rolle `router` ins Manifest (`rmac`, nur wenn ein VLAN isoliert ist), und MAC-Matcher greifen unabhängig von dieser Sicht; die IP-Regeln bleiben als Ergänzung. Nach einem Router-Tausch braucht es deshalb ein Release. Am Trunk-Eingang zu filtern ging nicht: Getaggte Frames erlauben keine IP-Matcher. Client-Ports sind reine Access-Ports eines isolierten VLANs (Hybrid-Ports: Warnung) und die WLAN-Interfaces isolierter SSIDs (Client-Isolation wird dort mit eingeschaltet). Der CAPsMAN gibt `interface-list` nicht an die CAPs weiter (Hardware 2026-11-04), es gelten die Einträge der Rolle `ap`; nach dem Umstellen auf `slaves-static` stimmen sie erst im zweiten Apply ([TODO.md](TODO.md), Bekannte Fehler); im lokalen Fallback (DW1.8) gilt der lokale Datapath ohnehin. IPv6 geht in isolierten VLANs nicht (cfm routet noch kein IPv6, TODO 13). Labor: `e2e-mlag.sh` Schritt 10

**Status:** ergänzt durch DP3.1.1 (2026-11-04): Der Agent trägt WLAN-Interfaces bei jedem Lauf in `cfm-iso` nach.

##### <a id="dp3.1.1"></a>DP3.1.1 · Agent trägt WLAN-Interfaces bei jedem Lauf in `cfm-iso` nach

*2026-11-04 · Nachtrag, Hardware-Test*

**Frage:** Der CAPsMAN gibt `interface-list` nicht an die CAPs weiter (Hardware 7.25), die Rolle `ap` trägt die
Interfaces isolierter VLANs selbst ein. Ein CAP legt seine virtuellen APs aber bei jedem Neuverbinden bzw. mit
`slaves-static` neu an (neue Namen) – bis zum nächsten Apply zeigt `cfm-iso` dann ins Leere, Gäste sind nicht getrennt.

**Optionen (gewählt fett):** **Agent prüft bei jedem Lauf (plus zweiter Apply nach `slaves-static`, DW1.8.1)** ·
`isolate` erzwingt `slaves-static` · nur der zweite Apply

**Entscheidung:** Der Agent eines AP merkt sich beim Apply die isolierten VLANs (`iso` im Zustand) und gleicht bei jedem
Lauf ab: dynamische Bridge-Ports von WLAN-Interfaces mit deren PVID kommen in `cfm-iso` (Schlüssel `ilm:ISO:<Interface>`
wie die Rolle), Einträge auf verschwundene Interfaces fliegen raus. Die Lücke ist damit höchstens ein Agent-Intervall.

**Begründung:** Deckt auch CAPs ohne `slaves-static` ab, ohne vollen Apply. Rückbau: Abschnitt im Agent entfernen.

## <a id="dr"></a>DR · Routing und Firewall

### <a id="dr1"></a>DR1 · Gateway und VRRP

#### <a id="dr1.1"></a>DR1.1 · Gateway: VRRP, optional

*2026-09-11 · alt D15*

**Entscheidung:** VRRP (wie ein vorhandenes Skript), optional

**Verworfen:** Einzelrouter mit freien Subnetzen

**Umsetzung:** `192.168.<VID>.0/24`, VIP `.gw` (Default 1), reale IP `.250+routerId`; ohne `routerId` bekommt der Router direkt `.gw`. DHCP läuft nur auf dem VRRP-Master.

#### <a id="dr1.2"></a>DR1.2 · Routing in der CPU statt im Switch-Chip

*2026-09-17 · alt D37*

**Thema:** Routing auf CRS-Switches mit L3-Hardware-Offloading

**Entscheidung:** alle VLANs über VRRP-Router in der CPU

**Verworfen:** Routing im Switch-Chip ohne VRRP, Filter nur zustandslos per Switch-Regeln, Gäste/IoT per Regel zur CPU · Hybrid: vertrauenswürdige VLANs im Switch-Chip, Gäste/IoT auf einem CPU-Router

**Umsetzung:** Laut MikroTik-Doku gibt es mit L3-Hardware-Offloading kein VRRP (dafür muss `l3-hw-offloading` am Switch ganz aus sein), die Chips kleinerer CRS3xx (z.B. 98DX3236, 98DX226S) können außerdem weder NAT noch Fasttrack im Chip, und die CPU-Firewall sieht im Switch-Chip gerouteten Verkehr nicht. Die Rolle `router` schaltet deshalb `l3-hw-offloading` am Switch ab (Geräte ohne die Eigenschaft bleiben unberührt; nach Entfernen der Rolle bleibt es aus). Ein Core-Switch kann trotzdem als VRRP-Reserve mitlaufen: mit der höchsten `routerId` (niedrigste Priorität) routet er nur im Ausfall, dann langsamer in der CPU.

#### <a id="dr1.3"></a>DR1.3 · VRRP-Interfaces in den Zonen-Listen

*2026-10-01 · technisch, nicht abgefragt*

Verkehr an die VIP kommt über `vrrp<VID>` herein, nicht über `vlan<VID>` – die Zonen-Firewall verwarf deshalb allen gerouteten Verkehr der Clients (sie nutzen die VIP als Gateway). Die VRRP-Interfaces stehen jetzt in derselben Zonen-Liste wie ihr VLAN, das des WAN-VLANs auch in `WAN`. Die reale Adresse (.250 + routerId) sucht die Rolle über Interface **und** Adresse – auf einem Router, der zugleich Primary-Manager ist, übernahm sie sonst dessen Onboarding-Adresse, und beide Rollen setzten sie bei jedem Apply hin und her. Im Onboarding-VLAN schalten die VRRP-Skripte keinen DHCP-Server mehr (dort vergibt der Primary-Manager; `on-backup` schaltete ihn ab).

#### <a id="dr1.4"></a>DR1.4 · Probelauf der Rolle `router` vor dem ersten VRRP

*2026-10-11 · technisch, nicht abgefragt*

Die Rolle fragte für den DHCP-Server den Zustand des VRRP-Interface ab; im Probelauf ist es noch nicht angelegt, der Lauf brach ab. Fehlt es, gilt das Gerät jetzt als „nicht Master“ (DHCP aus), wie beim ersten echten Apply bis zur VRRP-Wahl. Labor: `e2e.sh` Schritt 6 (VLAN mit DHCP, kein Fehler).

#### <a id="dr1.5"></a>DR1.5 · Startender VRRP-Backup: Dienste erst nach 5 s

*2026-10-18 · alt D85*

**Frage:** Ein startender VRRP-Backup ist kurz selbst Master (Befund bei Ausfalltests an einem Standort 2026-10-18, 7.24.5: Neustart eines Backups auf CHR – etwa 8 s nach dem Start hörte er die Werbung des Masters noch nicht, wurde per „master down timer“ für 2 s Master und schaltete dabei DHCP und `wg-admin` an; dasselbe Muster beim Start des Masters auf einem hAP be³)

**Entscheidung:** `on-master` wartet 5 s und schaltet DHCP, `wg-admin` und `rt:wg` nur, wenn das VRRP-Interface dann noch Master ist; `on-backup` schaltet weiter sofort (Nutzer)

**Verworfen:** nur dokumentieren (kostete im Test einen verlorenen Ping) · VRRP beim Start verzögert einschalten (Scheduler beim Boot; RouterOS kennt keine Startverzögerung, der Wettlauf mit dem Boot bliebe)

**Begründung:** Die VIP selbst wandert weiter ohne Verzögerung, nur die Dienste dahinter folgen 5 s später. Bei einem echten Ausfall fällt das nicht auf: DHCP-Clients wiederholen ihre Anfrage, ein WireGuard-Client braucht nach dem Wechsel ohnehin etwa 15 s für den neuen Handshake. Kein STP im Spiel (Bridge des CHR ohne Protokoll). Wechselt der Zustand in den 5 s mehrmals, prüft jeder Lauf erneut. Beim Update: Eine Änderung an `on-master`/`on-backup` startet das VRRP-Interface neu – der Master geht kurz auf Backup, ein Backup übernimmt für etwa 9 s (Labor 7.24.5), danach preemptet der Master wieder; das erste Release mit DR1.5 verursacht also je VLAN einen kurzen Wechsel (WireGuard-Clients etwa 15–30 s ohne Tunnel). Labor: `e2e-vrrp.sh` Schritt 7b (r2 verwirft die VRRP-Werbung 3 s lang per `raw`, wird Master, DHCP bleibt aus; nach der Rückkehr kein DHCP und kein Tunnel auf r2), Wartezeiten nach dem Umschalten in den Schritten 6, 8 und 9 von 6–8 auf 10 s; Gegenprobe ohne Wartezeit: r2 schaltet DHCP während des Ausflugs ein

#### <a id="dr1.5.1"></a>DR1.5.1 · `on-backup` nach 7 s noch einmal

*2026-12-07 · TODO 110*

**Frage:** Ein Ausflug von unter einer Sekunde (Labor 6.12., `e2e-vrrp.sh` Schritt 6, CHR 7.25.2: cm1 in derselben Sekunde Master und wieder Backup) ließ DHCP und WireGuard auf dem Backup an: `on-backup` lief sofort, `on-master` danach mit seiner Wartezeit von 5 s und fand `running` am VRRP-Interface noch wahr. Zwei DHCP-Server und zwei Tunnel bis zum nächsten Wechsel; einmal in vier Läufen, danach nicht wieder.

**Entscheidung:** `on-backup` schaltet weiter sofort ab und läuft nach 7 s noch einmal, wenn das Interface dann nicht Master ist (Nutzer). 7 s liegen hinter der Wartezeit von `on-master`.

**Verworfen:** `on-master` prüft nach der Wartezeit zusätzlich, ob ein anderer Master zu hören ist (genauer, aber aufwendiger und im Labor schwer nachzustellen) · nur beobachten.

**Begründung:** Abschalten auf einem Backup ist ungefährlich; ist er nach 7 s wieder Master, bleibt alles an. Wie bei DR1.5 startet die geänderte `on-backup` das VRRP-Interface beim ersten Release einmal neu (kurzer Wechsel je VLAN, Release-Notes 0.9.1). Umsetzung: Rolle `router`, Labor `e2e-vrrp.sh`.

#### <a id="dr1.5.2"></a>DR1.5.2 · Dienste und VRRP-Zustand jede Minute vergleichen

*2026-12-26 · Nutzer (TODO 135: Behebung in 1.0.1), Weg technisch*

**Frage:** Im Labor (7.25.2, drei Labore zugleich, Swap voll) wurde der dritte Router in derselben Sekunde Master und wieder
Backup. `on-master` fand `running` nach 5 s trotzdem wahr und schaltete DHCP und die Tunnel ein, die Wiederholung von
`on-backup` nach 7 s (DR1.5.1) fand es immer noch wahr und schaltete nicht ab. Betroffen war eins von drei VLANs mit demselben
Ausflug. Beide Skripte fragen nur je einmal; liegt die Antwort von RouterOS länger daneben, bleibt der falsche Zustand bis zum
nächsten Wechsel oder Apply.

**Entscheidung:** Das Skript `cfm-vrrp` läuft auf Routern mit VRRP jede Minute und vergleicht je VLAN `running` mit DHCP, im
WAN-VLAN auch mit `wg-admin` und `wg-site-*`. Passt es nicht, prüft es nach 8 s noch einmal, länger als beide Wartezeiten, damit
ein normaler Wechsel oder ein Ausflug nicht zählt. Passt es dann immer noch nicht, startet es `on-master` bzw. `on-backup`
dieses Interfaces und meldet `cfm-RTR007`. Das wirkt in beide Richtungen: Ein Master ohne DHCP wäre schlimmer als zwei Router mit.

**Verworfen:** in `on-master`/`on-backup` zusätzlich `backup` abfragen (`running` und `backup` waren in 2600 Proben nie zugleich
wahr, die Abfrage hilft also kaum; und jede Änderung an den Skripten startet beim Update die VRRP-Interfaces neu, DR1.5) ·
längere Wartezeiten (derselbe Einwand, und die Grenze ist unbekannt) · nur der tägliche Reapply (bis zu einem Tag zwei
DHCP-Server).

**Begründung:** Die Ursache ließ sich nicht nachstellen: rund 800 Wechsel Master → Backup in derselben Sekunde auf einem
eigenen Aufbau (3 CHR, 10 VLANs), zum größten Teil mit überlastetem Router (15 % einer CPU), ohne einen Treffer. Der Abgleich
braucht sie nicht zu kennen. Im Normalfall liest er nur, schreibt also nichts auf den Flash. Grenze: Meldet RouterOS dauerhaft
einen falschen Zustand, hilft auch er nicht. Wer DHCP am Master von Hand abschaltet, hat es nach einer Minute zurück; dafür
gibt es `dhcp` in `vlans.rsc`. Labor: `e2e-vrrp.sh` 9b.

#### <a id="dr1.6"></a>DR1.6 · VRRP-IDs über VID 255 vorab prüfen

*2026-11-26 · Nutzer (TODO 98)*

**Frage:** Mit `routerId` nimmt die Rolle `router` die VID als VRRP-ID, über 255 den VLAN-Schlüssel `vrid`. Fehlt er,
legt sie das VRRP-Interface ohne gültige ID an, der Apply scheitert (Rollback mit Neustart). Wie streng soll
`$cfmCheck` das vorher melden?

**Entscheidung:** als **Fehler** (stoppt `$cfmRelease`, Nutzer): VID über 255 mit Netz und einem Router mit `routerId`
ohne `vrid`; `vrid` außerhalb 1–255; VRRP-ID doppelt (auch gegen die VIDs bis 255, die selbst die ID sind); VID über
255 ohne `net` und ohne `l3=no` (es gibt kein Default-Netz, das Interface bliebe ohne Adresse und VRRP). `vrid` an
einer VID bis 255 ist nur eine Warnung (wirkt nicht).

**Verworfen:** nur Warnung (der Apply scheiterte ohnehin)

**Begründung:** Der Fehler fiele sonst erst auf den Routern auf, nacheinander je Ring, jedes Mal mit Neustart. Eindeutig
sein muss die ID, damit die virtuelle MAC `00:00:5E:00:01:<vrid>` an der gemeinsamen Bridge je VLAN verschieden
bleibt. Labor: `e2e.sh` Schritt 9 (VLAN 300–303 mit den vier Fehlern, VLAN 30 mit Warnung). Die Prüfung steht in `lib/mgr-checkn.rsc` (`$cfmCheckNet vrr=`), `mgr-check.rsc` ist nahe an der Grenze von 60 KB.

### <a id="dr2"></a>DR2 · Firewall, NAT, Queues

#### <a id="dr2.1"></a>DR2.1 · Firewall-Zonen über Interface-Listen

*2026-09-11 · alt D16*

**Entscheidung:** Zonen via Interface-Listen

**Verworfen:** Basis zentral, Rest lokal

**Umsetzung:** Zone je VLAN, Policy-Matrix in `global.rsc`. Lokale Regeln gehören in die Chains `local-input`/`local-forward` (Hook-Punkte vor dem finalen Drop).

#### <a id="dr2.2"></a>DR2.2 · Minimale Firewall für Nicht-Router

*2026-09-13 · alt D31*

**Optionen (gewählt fett):** Regelwerk: **Default-Drop** · nur Dienste sperren; IPv6: **IPv6-Firewall** · abschalten · nicht anfassen; Log: **begrenzt** · nein

**Umsetzung:** Nicht-Router (Switch, AP, Manager) bekommen den input-Block `fwb`: Antworten, ICMP, auf einem unbeförderten Backup-Manager SSH-Sperre für Geräte (DS2.5.1), Adressliste `cfm-mgmt` (MGMT-Netz, `mgmtAccess`, `mgmtExtra`), auf Managern DHCP im Onboarding-VLAN, Sprung in `local-input`, MNDP und DHCP-Discover mit Quelle `0.0.0.0` still (DR2.5, DR2.5.1), Log `cfm-drop` (10/min), Drop. IPv6-input `fw6` auf allen Geräten: Antworten, ICMPv6, Link-Local aus dem MGMT-VLAN. Bekommt ein Gerät die Rolle `router`, ersetzt dessen Zonen-Firewall den Block.

#### <a id="dr2.3"></a>DR2.3 · NAT je Zone

*2026-09-17 · alt D38*

**Entscheidung:** Kennzeichen am Policy-Ziel

**Verworfen:** Liste der Zonen mit NAT in `global.rsc` · am Uplink im Router-Hostfile

**Umsetzung:** Der Zonenname bleibt unverändert, das Ziel trägt das Kennzeichen: `*wan` = masquerade, `wan@<Adresse>` = `src-nat` auf eine feste Adresse (liegt bei VRRP als /32 auf `vrrp<VID>` des WAN-VLANs und wandert mit dem Master, sonst am WAN-Interface), `wan` = geroutet ohne NAT. Gilt auch für `mtupdate` und `allow:…`. Quelle der NAT-Regeln ist die Adressliste `cfm-z-<zone>` (Netze der Zone, bei `mgmt` samt WireGuard-Netz). **Bruch mit dem bisherigen Verhalten:** Bis DR2.3 wurde jeder Internet-Verkehr maskiert; bestehende Daten auf `*wan`/`*mtupdate` (und `"*,*wan"` statt `"*"`) umstellen, sonst fehlt NAT. `$cfmCheck` prüft Kennzeichen und Adresse.

#### <a id="dr2.4"></a>DR2.4 · Internet-Freigaben für einzelne Zonen

*2026-09-17 · alt D39*

**Entscheidung:** benannte Freigabelisten als Policy-Ziel

**Verworfen:** Listen je Gerätegruppe über feste Adressen · nur über einen Proxy

**Umsetzung:** `global.rsc` `allow`: Hostnamen (RouterOS löst sie selbst auf), IPs, Netze → Adressliste `cfm-allow-<name>`; Ziel `allow:<name>` erlaubt diese Adressen in jede Richtung (Internet oder z.B. ein Proxy in einer anderen Zone). Freigaben gelten je Zone; gerätespezifische Freigaben entstehen über kleinere Zonen (eigenes VLAN je Gerätegruppe). Zonen ohne `*` oder `wan` bekommen eine DNS-Umleitung (dstnat Port 53 an externe Ziele → Router), damit Geräte mit fest eingebautem DNS dieselben Antworten bekommen, die die Freigabelisten auflösen. Proxy bleibt als späterer Ausbau (Ziel `allow:` auf den Proxy). Freigaben je Client statt je Zone: Idee in TODO 20.

#### <a id="dr2.5"></a>DR2.5 · MNDP ohne Adresse still verwerfen

*2026-10-13 · alt D78*

**Frage:** Broadcasts an das Gerät selbst, die die minimale Firewall (DR2.2) loggt

**Entscheidung:** MNDP über Bridge-Ports ohne Adresse (Quelle `0.0.0.0`, UDP 5678) verwirft der input-Block `fwb` still, nach `local-input` und vor dem Log; ein Gerät mit eigener Adresse in einem Client-VLAN verwirft dort per `local-input` still (Site-Regel in der `post.rsc`) (Nutzer, am selben Tag revidiert)

**Verworfen:** VMs mit `stp="none"` ohne MNDP (zuerst gewählt, `7635c5e`: die VM fehlte dann in der Nachbarliste von Winbox) · VMs suchen nur über das MGMT-Interface · VM-Karten auf dem Host getaggt (Site, Umbau an der Manager-VM) · Broadcast/Multicast im input-Block ohne Log verwerfen · Log enger begrenzen

**Begründung:** Die Nachbarsuche läuft auf allen Bridge-Ports (DU1.1). Über einen Bridge-Port ohne eigene Adresse geht MNDP mit Quelle `0.0.0.0` an 255.255.255.255. An einem physischen Port landet es ungetaggt im Trunk-VLAN 1 und damit nirgends; hinter einer VM-Karte stellt die Bridge des Hosts es als Access-VLAN im ganzen VLAN zu, und jedes Gerät mit Adresse darin verwarf und loggte es alle 30 s. An der Quelle ließ es sich nicht ohne Verlust abstellen (Labor): `protocol` gilt für das ganze Gerät, die Liste `DISC` für alle drei Protokolle; eine output-Regel der IP-Firewall oder des Bridge-Filters auf der VM sieht die Pakete nicht (Zähler 0); ohne die Karte in `DISC` endet auch LLDP auf ihr, über das die VM den Host und dessen Interface meldet (Netzplan, z.B. `tap108i1`). Winbox findet Geräte nur per MNDP, das MNDP der MGMT-Adresse kommt weiter durch. Die Regel trifft genau diese Pakete (Gegenstück in `fw6`: MNDP aus anderen VLANs still); der Router-Block loggt ohnehin nicht. Labor: `e2e.sh` Schritt 14 stellt den Access-Port mit `pvid=10` an cm1:ether3 nach (Regel zählt, kein `cfm-drop`)

##### <a id="dr2.5.1"></a>DR2.5.1 · DHCP-Discover ohne Adresse still verwerfen

*2026-11-08 · Nachtrag*

**Entscheidung:** Der input-Block `fwb` verwirft DHCP-Anfragen eines Clients (`udp 68→67`, Quelle `0.0.0.0`) still wie
MNDP, vor dem Log `cfm-drop`. Manager mit Onboarding-VLAN nehmen `udp/67` weiter vorher an.

**Begründung:** Beim Umschalten eines Ports (DP1.4) loggte der Switch jedes Mal `cfm-drop … 0.0.0.0:68->255.255.255.255:67`
vom Gerät am Port (hAP be³ Media, 7.25, 2026-11-06); dasselbe gilt für jeden Client, der in einem VLAN mit Adresse
des Geräts nach DHCP fragt. Nicht-Router betreiben keinen DHCP-Server (außer dem Onboarding der Manager), das Paket
ist für sie nur Rauschen. Labor: `e2e.sh` Schritt 8 (Regel vorhanden; ein echter Discover braucht Hardware).

##### <a id="dr2.5.2"></a>DR2.5.2 · IPv6-Multicast mit Link-Scope still verwerfen

*2026-12-08 · Nutzer (TODO 111)*

**Frage:** Ein Gerät im Client-VLAN sendet alle 10 min UDP von seiner Link-Local-Adresse an `ff02::1` (Port 53805),
jeder Router loggt es mit `cfm-drop6` (Hardware 2026-12-06, erster Standort). Still verwerfen oder als auffällig loggen?

**Entscheidung:** Der IPv6-Block `fw6` aller Geräte verwirft im input alles an `ff02::/16` still, nach MNDP und vor
dem Log `cfm-drop6`.

**Verworfen:** loggen lassen, weil selten und damit auffällig – es ist regelmäßig und harmlos, das Log ist für
Unerwartetes da.

**Begründung:** Multicast mit Link-Scope erreicht jedes Gerät mit Adresse im VLAN; was cfm davon braucht, ist vorher
angenommen (ICMPv6 mit Neighbor Discovery und MLD, DHCPv6-Antworten am WAN im Block `fw6r`). Anders als bei IPv4
(DR2.5: kein allgemeines Verwerfen von Broadcast/Multicast) gibt es hier keinen Dienst der Geräte, der davon lebt.
Labor: `e2e.sh` Schritt 2 (Regel vorhanden).

#### <a id="dr2.6"></a>DR2.6 · Admin-PCs außerhalb des MGMT-VLANs hinter cfm-Routern

*2026-10-17 · alt D83*

**Entscheidung:** Rolle `router`: Forward-Regel `cfm-mgmt` → Zone des MGMT-VLANs im Regelblock `fw`, ganz vorn (vor Fasttrack und `drop invalid`) (Nutzer)

**Verworfen:** Policy-Eintrag `lan → mgmt` (öffnete das MGMT-VLAN für das ganze LAN) · Regel je Standort in `local-forward` per `post.rsc` (dort als Übergang genutzt)

**Begründung:** `mgmtExtra` heißt damit auf Routern wie auf allen Geräten „Management-Zugriff“: Dienste (input) und geroutet bis ins MGMT-VLAN. Andere Zonen bleiben außen vor. Vor `drop invalid`, weil Geräte mit eigener Adresse im Netz des Admin-PCs (Backup-Router, ein noch selbst routender Core, ein AP mit Käfig-Adresse) direkt antworten: Der Master sieht nur eine Richtung und hielte die Folgepakete für invalid – Ping ging, ssh hing im Banner (erste Fassung hinter `drop invalid`, am Standort aufgefallen). Labor: `e2e-vrrp.sh` Schritt 5 (Admin-PC .20.10 in `mgmtExtra` erreicht r2 im MGMT-VLAN über den Master; TCP zu r2, der über seine LAN-Adresse antwortet, ohne invalid-Drop beim Master; LAN .20.1 nicht)

##### <a id="dr2.6.1"></a>DR2.6.1 · Gefälschte Absender aus `mgmtExtra`: so lassen

*2026-12-25 · Nutzer (TODO 132, Review für 1.0)*

**Frage:** Router lassen Pakete mit einer Absenderadresse aus `mgmtExtra` zu sich und ins MGMT-VLAN durch, egal aus welchem
VLAN sie kommen. Ein Gerät in einer anderen Zone kann die Adresse eintragen.

**Optionen (gewählt fett):** **so lassen, im Guide einzelne Adressen statt Netze empfehlen** · je Adresse in einem eigenen
VLAN nur aus dessen Zone annehmen · `rp-filter=loose` (hilft nicht: Eine Route zum Absender gibt es ja)

**Begründung:** Eine TCP-Verbindung kommt nicht zustande, die Antwort geht an den echten Rechner. Es bleiben einzelne
UDP-Pakete: SNMP verlangt ein Passwort, im Syslog könnten falsche Zeilen landen. Dagegen steht das Risiko, sich
auszusperren. Ein Gerät im selben VLAN wie der Admin-PC könnte dessen Adresse ganz übernehmen, davor schützt keine der
Regeln, nur Passwort oder SSH-Key.

#### <a id="dr2.7"></a>DR2.7 · Bandbreitenlimit je VLAN

*2026-10-28 · alt D97*

**Optionen (gewählt fett):** Datenmodell: **`vlans.rsc` → `"limit"="50M/10M"` für das ganze Netz (Download/Upload aus Sicht der Clients), die Clients teilen es per PCQ gleich auf; optional `"limitClient"="10M/2M"` als Obergrenze je Client (mit oder ohne `limit`)** (Nutzer) · nur je Client (viele Gäste füllen zusammen die Leitung) · nur gesamt als FIFO (ein Client belegt alles); Fasttrack-Ausnahme: **je Netz des VLANs – vor der Fasttrack-Regel `accept` für `established,related` mit `src-address` bzw. `dst-address` = Netz** (Nutzer) · je Zone über `Z-<zone>` (nähme auch VLANs ohne Limit derselben Zone aus); Geltung: **aller gerouteter Verkehr des Netzes** (Nutzer, Queue nur mit `target`) · nur Richtung Internet (`dst` = WAN-Interface, bei WAN im LAN-VLAN und VRRP mehr Logik)

**Begründung:** Je VLAN eine Simple Queue `vlan<VID>` (`cfm:q:<VID>`, `target` = Netz, `max-limit` Upload/Download in der Schreibweise, die RouterOS zurückliest: größte Einheit, die glatt teilt, `1500k`), Queue-Typ `pcq-upload-default/pcq-download-default` (Rate 0 = gleiche Teile), mit `limitClient` eigene PCQ-Typen `cfm-pcq<VID>-down/-up` (`pcq-rate`, Klassifizierung `dst-address`/`src-address`). `/queue/type` hat kein `comment` (7.25: „bad parameter comment“) – neue Liste `cfmByName` in `lib.rsc`: In diesen Menüs sind der Name der Schlüssel und die Objekte „cfm-…“ die eigenen, Reconciler und Audit behandeln sie so. Aufräumen in der Reihenfolge von `cfmMenus` (Queue vor Typ): RouterOS löscht einen benutzten Typ ohne Fehler, die Queue zeigte dann `*7` (Labor). Bei VRRP auf jedem Router (nur der Master leitet weiter). Neue Simple Queues hängt `$cfmEnsure` hinten an, fremde Queues eines Standorts davor greifen zuerst. Eine schon per Fasttrack markierte Verbindung bleibt es bis zu ihrem Ende. `$cfmCheck`: Syntax (Fehler), Warnung ohne Router-Interface oder Subnetz. Labor 7.25 (drei CHRs: Client → Router → Server, `bandwidth-test` TCP, unter der 1-Mbit/s-Grenze der CHR-Lizenz): Limit 400k/200k → 371k/175k, je Client 100k/50k → 89k/37k; die Umgehung durch Fasttrack zeigt CHR nicht (Fast Path aus, `ipv4-fasttrack-packets` 0) – auf Hardware prüfen. `e2e.sh` Schritt 9 (Objekte, Ausnahme vor Fasttrack, idempotent, Abbau im Probelauf, Prüfung): 359, grün. Hardware (2026-10-28/29, CRS418 als Router und CAPsMAN, 7.25, Gast-VLAN `50M/10M`, je Client `20M/5M`): Speedtest eines Clients 19,8 Mbit/s Download, die Queue zählte über den Test ≈ 20M down/5M up und verwarf in beiden Richtungen, `pcq-queues=1/1`, keine Gast-Verbindung mit Fasttrack-Markierung. Gegenprobe ohne Ausnahme und CPU-Last unter Volllast offen

#### <a id="dr2.8"></a>DR2.8 · Freigaben nach Domain über den Router-DNS

*2026-11-11 · TODO 20*

**Frage:** Freigaben für Cloud-Geräte, deren Adressen häufig wechseln (TODO 20, „Proxy als Ziel“): Hostnamen in
`allow` löst RouterOS zwar regelmäßig auf, aber ein Hersteller nutzt viele Namen unter einer Domain (`*.lifeaiot.com`),
und ein Mitschnitt zeigt nie alle.

**Optionen (gewählt fett):** **DNS-gefüllte Adressliste: Eintrag `"*.domain:tcp/443"` in einer Freigabeliste wird zu
einem statischen DNS-Eintrag Typ FWD mit `match-subdomain` und `address-list=cfm-allow-<Liste>…` – jede Antwort des
Router-DNS an einen Client steht für ihre TTL (plus 30 min `address-list-extra-time`) in der Adressliste, die Firewall
erlaubt genau diese Adressen** (Nutzer) · TLS-SNI-Matcher `tls-host` (nur TLS, jedes erste Paket inspiziert) · beides ·
echter transparenter Proxy (RouterOS kann nur HTTP transparent; für IoT wertlos)

**Begründung:** Kein Proxy, keine Zertifikate, kein TLS-Parsen; der Router ist für diese Zonen ohnehin DNS (DNS-Umleitung,
DR2.4). Ziel des FWD-Eintrags ist der Forwarder `cfm-upstream` (Upstreams aus `dns.rsc` bzw. `wan.dns`), ohne feste
Upstreams (WAN per DHCP) die dynamischen Server; ohne beides Warnung und kein Eintrag. Die Extra-Zeit, weil IoT-Geräte
Adressen länger als die TTL behalten. Grenzen: Clients mit eigenem DNS (DoH) umgehen es; ein FWD-Eintrag geht an den
Adlisten vorbei (die Domain ist ausdrücklich erlaubt). `$cfmCheck`: `*` nur als Präfix `*.domain`. Labor: `e2e.sh`
Schritt 14m (FWD-Eintrag, dynamische Server als Ziel, Auflösung füllt die Liste, Abbau). Hardware: offen (TEST-STATUS).

#### <a id="dr2.9"></a>DR2.9 · Freigaben je Client statt je Zone

*2026-11-11 · TODO 20*

**Frage:** Ein einzelnes Gerät braucht seine Cloud (PV-Wechselrichter, Tuya-Lampe), `allow:<Liste>` in der Policy
erlaubt die Ziele aber jedem Gerät der Zone; eine Zone je Gerät wäre ein VLAN je Gerät.

**Optionen (gewählt fett):** **`leases.rsc`: `"allow"={"*liste";"liste2"}` an der festen Lease – forward-Regeln nur
für Adresse *und* MAC der Lease je Adressliste (mit Ports wie in DP3.1), NAT per `*`/`@Adresse` wie in der Policy
(DR2.3)** (Nutzer) · an der Freigabeliste in `global.rsc` (`"only"={…}`, ändert die Struktur von `allow`) · als
Policy-Ziel `allow:liste@gerät` (`@` ist für die NAT-Adresse belegt)

**Begründung:** Das Gerät ist in `leases.rsc` schon beschrieben (Name, MAC, feste Adresse); die Regel hängt an beidem,
damit ein anderer Client mit derselben Adresse nicht durchkommt. Die Regeln stehen hinter den Zonen-Regeln im
`fw`-Block, auf allen Routern (VRRP). Wirkt nur in gerouteten VLANs (Warnung bei `l3=no`). `$cfmCheck`: Liste
vorhanden, NAT-Kennzeichen gültig. Labor: `e2e.sh` Schritt 14m (Regeln mit Adresse + MAC je Liste, masquerade je
Liste, Prüfung, Abbau). Hardware: offen; an einem Standort sollen die Cloud-Geräte eigene Listen bekommen
(Admin-Guide 10.2: Liste per Mitschnitt erstellen).

### <a id="dr3"></a>DR3 · Internet-Router im LAN

#### <a id="dr3.1"></a>DR3.1 · WAN-VLAN zugleich Client-Netz

*2026-10-18 · alt D86*

**Frage:** Internet-Router im LAN: Das WAN-VLAN der Router ist zugleich ein Client-Netz (Befund an einem Standort 2026-10-18 vor dem Umzug des LAN-DHCP auf die Router: Die Router-Firewall nahm DNS/DHCP/NTP nur über `in-interface-list=!WAN` an, `vlan<VID>` und `vrrp<VID>` des LANs stehen aber in `WAN` – DNS-Anfragen aus dem LAN an die VIP liefen ins Leere; mit `dhcp` und `dhcpGw` (DN1.2) hätten alle LAN-Clients die VIP als DNS bekommen)

**Entscheidung:** Ist das WAN ein cfm-VLAN (`wan.if` = `vlan<VID>`), nehmen die Router DNS, DHCP und NTP auch aus dessen Netz an (`in-interface-list=WAN` mit `src-address` = Netz des VLANs) (Nutzer)

**Verworfen:** DNS der LAN-Clients bleibt der Internet-Router (`dns` in `vlans.rsc`; dann keine Namen `<name>.<domain>` im LAN)

**Begründung:** Gilt auch für Einzelrouter mit WAN in einem cfm-VLAN. Aus dem Internet trifft die Regel nichts: Der Absender muss im LAN-Netz liegen, davor NATet der Internet-Router. DHCP lief in der Gegenprobe auch ohne Regel (der DHCP-Server von RouterOS bekommt die Anfragen an der Firewall vorbei); `67` steht trotzdem wie bei den übrigen Zonen in der Regel. Labor: `e2e-vrrp.sh` – VLAN 20 mit `dhcp`/`dhcpGw`/`lease` wie am Standort, DHCP-Client auf inet (macvlan `mv20` in eigener VRF, feste Lease `labpc` .20.42); bei jedem Master (r1, r2, cm1) Lease vom Master (Server .250+routerId, Gateway .1, DNS VIP .2) und DNS-Antwort der VIP auf eine Anfrage aus dem LAN. Gegenprobe ohne Fix: alle fünf DNS-Prüfungen schlagen fehl, DHCP geht

#### <a id="dr3.2"></a>DR3.2 · VIP als Gateway trotz Internet-Router im Netz

*2026-10-31 · alt D100*

**Anlass:** Befund an einem Standort: Ein Server mit der VIP als Gateway erreichte das Internet per Ping, aber nicht per TCP (Internet-Router im selben Netz, DN1.2/DR3.1; Antwort direkt, `drop invalid` am Master). Ziel des Nutzers: Der Internet-Router soll nicht länger Single Point of Failure für die internen Netze sein; langfristig ein Transfernetz (auch für einen zweiten Anschluss), bis dahin eine schlanke Übergangslösung.

**Frage:** VIP als Gateway, obwohl der Internet-Router im selben Netz steht

**Entscheidung:** Asymmetrisch: `vlans.rsc` → `"asymRouting"="internet"` am WAN-VLAN, Standard aus. Die Rolle `router` setzt eine `raw`-Regel `prerouting` `notrack` (herein über `WAN`, Quelle = Netz des VLANs, Ziel `!cfm-private`); der forward-Block nimmt `untracked` schon an (Nutzer, 2026-10-31; Name statt „asyncRouting“: asymmetrisch, nicht asynchron)

**Verworfen:** Masquerade auf die VIP für Hosts mit Gateway VIP (Internet-Router sähe nur noch eine Adresse, Portfreigaben gingen nicht, Abriss beim VRRP-Wechsel) · Split-Routing per DHCP-Option 121 (Android wertet sie nicht aus) · Transfernetz für den Internet-Router (sauber, aber Mesh-Repeater, WLAN und IP-Telefon am Internet-Router müssten mit – eigenes Wartungsfenster) · Clients per ICMP-Redirect auf den Internet-Router umleiten (nur je Ziel, erstes Paket immer über den Router, Hosts ignorieren Redirects oft; am Standort mit `send-redirects=yes` ging TCP trotzdem nicht)

**Begründung:** Ohne conntrack gibt es kein `invalid`; der Internet-Router sieht weiter die echten Adressen (Kindersicherung, Freigaben), ein Wechsel des VRRP-Masters reißt nichts ab, nur der Upload geht durch den Router. Auf die Zone beschränkt, die ins Internet darf, ist der Verlust der Firewall-Prüfung für diesen Verkehr gering; Verkehr zwischen VLANs bleibt verfolgt. Eigener Schalter, weil es nur für die Migration bestehender Netze Sinn hat (Nutzer). `in-interface-list=WAN`, weil Verkehr an die VIP über `vrrp<VID>` hereinkommt (DR3.1 trägt es ins WAN ein). NAT der Zone ins Internet ginge mit `notrack` verloren: Die Router setzen die Regel dann nicht und warnen; `$cfmCheck` warnt nur (Hostfiles können die policy überschreiben), Fehler bei einem anderen Wert als `internet`, Warnungen bei `l3=no`, `ntp=redirect` und `limit`. Neues Menü `/ip/firewall/raw` in `cfmMenus` (GC räumt die Regel nach dem Abschalten weg). Labor: `e2e-vrrp.sh` Schritte 5c (Ausgangslage verworfen, mit Schalter TCP über die VIP, kein invalid-Drop, Gast-NAT und LAN → IoT unverändert), 6–9 (TCP nach jedem Masterwechsel) und 11 (Abschalten), `e2e.sh` (Prüfung); RouterOS 7.25: `e2e-vrrp.sh` 137, `e2e.sh` 374, grün

*Nachtrag 2026-12-08 (TODO 118, Nutzer):* ICMP-Redirects bleiben an (`send-redirects=yes`, Standard von RouterOS).
Hardware 2026-12-07: Linux-Hosts befolgen den Redirect der Router und schicken danach direkt an den Internet-Router,
auch zu Netzen aus DR3.2.1 (TTL 63 bei Gateway VIP, Zähler der `raw`-Regel 0). Erreichbar bleibt alles, der Router hat
weniger Last; die `raw`-Regel greift für Hosts, die Redirects ignorieren. Verworfen: `send-redirects=no` durch die
Rolle `router` (einheitlicher Rückweg, Firewall und Zähler sähen alles, mehr Last) – bleibt per Hostfile möglich
(Admin-Guide 10.3).

##### <a id="dr3.2.1"></a>DR3.2.1 · `asymRouting` auch für private Netze hinter dem Internet-Router

*2026-11-12 · Nachtrag, Befund an einem Standort*

**Frage:** Ein anderer Standort ist über ein VPN des Internet-Routers angebunden (Fritz!Box-LAN-LAN-WireGuard,
z.B. 192.168.99.0/24). Hosts mit der VIP als Gateway sind von dort nicht erreichbar, Hosts mit dem Internet-Router als
Gateway schon. Ursache wie in DR3.2: Die Anfrage kommt direkt vom Internet-Router, die Antwort geht über den Master
zurück zum Internet-Router; der Master sieht nur diese Richtung und verwirft sie. Die Regel aus DR3.2 greift nicht,
weil das Ziel in `cfm-private` liegt. Der Tunnel soll bleiben, bis eine A/B-Messung gegen die Standortkopplung
(DR4.3) entschieden hat (Nutzer).

**Optionen (gewählt fett):** **`asymRouting` als Liste: `"internet"` und/oder Netze (`"a.b.c.d/nn"`), je Netz eine
`notrack`-Regel (herein über `WAN`, Quelle = Netz des VLANs, Ziel = das Netz)** · eigener Schlüssel `asymNets` neben
`asymRouting` · statische Routen auf den betroffenen Hosts (Netz über den Internet-Router) · Masquerade auf die VIP;
Netz zugleich in einem Standort-Tunnel mit `pubkey`: **Router lassen die Regel aus und warnen, `$cfmCheck` warnt** ·
Fehler in der Prüfung · beides bleibt.

**Begründung:** Der Nutzer wollte die bestehende Einstellung erweitern; ein Einzelwert `"internet"` bleibt gültig,
bestehende Daten ändern sich nicht. Die Zonen-Policy prüft diesen Verkehr nicht (wie bei `internet`): Wer ein Netz
einträgt, gibt der Zone des WAN-VLANs den Weg dorthin frei. NAT spielt keine Rolle (Policy-Ziele mit NAT gelten nur
für Ziele außerhalb `cfm-private`), die NAT-Sperre aus DR3.2 betrifft nur `internet`. Führt ein Standort-Tunnel das Netz,
laufen beide Richtungen über den Router; ein `notrack` auf dem Hinweg würde dann die Verbindungen aus dem Tunnel
zerreißen (Rückweg ungetrackt, Hinweg getrackt). Deshalb lassen die Router die Regel automatisch aus, sobald der
`pubkey` eingetragen ist – die Umstellung von einem Tunnel auf den anderen braucht so nur eine Änderung. Die
Prüfung zog dafür von `lib/mgr-check.rsc` nach `lib/mgr-checkn.rsc` (neben die Standort-Netze; `mgr-check` lag bei
50,7 KB). Fehler: Eintrag weder `internet` noch Netz, eigenes VLAN, WG-Netz der Admin-Peers. Labor: `e2e-vrrp.sh` 5c
(192.168.99.0/24 hinter inet: ohne Eintrag invalid verworfen, mit Eintrag TCP über die VIP, auch nach jedem
Masterwechsel), 5d (Netz von site2 ab dem `pubkey` ohne Regel, Warnung im Log und in der Prüfung), 11 (Abschalten);
`e2e.sh` (Prüfung).

### <a id="dr4"></a>DR4 · Fernzugang

#### <a id="dr4.1"></a>DR4.1 · WireGuard-Fernzugang für Admins

*2026-09-17 · alt D36*

**Status:** teilweise geändert durch DR4.2 (2026-10-17): Der private Schlüssel ist jetzt allen Routern gemeinsam und liegt im Vault.

**Optionen (gewählt fett):** Adressen: **eigenes Subnetz (`wireguard.rsc` → `net`)** · Adressen aus dem MGMT-Subnetz mit Proxy-ARP (erste Version, im Pilot beim ersten Verbindungsaufbau unzuverlässig); privater Schlüssel des Routers: **lokal erzeugt, bleibt auf dem Gerät** · im Vault (seit DR4.2: gemeinsamer Schlüssel aller Router im Vault)

**Umsetzung:** Nur mit Rolle `router` und nur, wenn `peers` nicht leer ist. Der Router bekommt Host `.1` im WireGuard-Subnetz; daraus entsteht die verbundene Route automatisch, ohne Proxy-ARP und ohne Route je Peer. Die Peers stehen in der Interface-Liste `Z-mgmt` (volle mgmt-Rechte beim Routing), das Subnetz zusätzlich in `cfm-mgmt` (Dienste des Routers) und bei allen Geräten in den erlaubten Adressen der IP-Dienste (`base`; die wirken unabhängig von der Firewall). Der `listenPort` ist aus allen Richtungen offen, die Sicherheit kommt aus den Schlüsseln. `$cfmCheck` prüft: `net` gesetzt, sobald es Peers gibt, keine Überschneidung mit `vlans.rsc`, Pubkey und eindeutige Adresse je Peer. Client unter Linux: `tools/wg-client-setup.sh` (NetworkManager). Der Rückweg zum Router direkt nach dem Verbindungsaufbau klappt seit dem Umbau (Hardware, 2026-09-24).

#### <a id="dr4.2"></a>DR4.2 · WireGuard mit mehreren Routern (VRRP)

*2026-10-17 · alt D84*

**Frage:** WireGuard-Fernzugang mit mehreren Routern (VRRP) (Befund beim Router-Umzug eines Standorts 2026-10-17: jeder Router erzeugte seinen eigenen Schlüssel, ein Peer konnte nur einen Router als Gegenstelle haben; die Backups hatten das WG-Netz als eigenes verbundenes Netz und schickten ihre Antworten in den eigenen Tunnel, ohne Peer – über einen Tunnel zum Master war z.B. der Manager als Backup nicht erreichbar)

**Entscheidung:** Gemeinsamer privater Schlüssel aller Router im Vault (`wg.admin`, Secret-Push), Endpoint = VIP des WAN-VLANs, `wg-admin` nur auf dessen Master an (on-master/on-backup wie DHCP), Backups routen das WG-Netz über die MGMT-VIP zum Master (`rt:wg`) (Nutzer)

**Verworfen:** WG nur auf einem festen Router (bei dessen Ausfall kein Fernzugang) · Admin-PC mit Karte im MGMT-VLAN statt Tunnel

**Begründung:** Der Manager übernimmt beim ersten Release mit Peers den Schlüssel eines Routers, der `wg-admin` schon hat (Einzelrouter mit bestehenden Clients: nichts ändert sich), sonst erzeugt er einen (Hilfs-Interface, gleich wieder gelöscht); der öffentliche Schlüssel steht in `meta/vault.dat` und im Manifest der Router (`wgpub`). Weicht `wg-admin` davon ab (neu angelegt, von Hand geändert), fordert die Rolle beim Apply einen Secret-Push an (sv=0, wie bei fehlenden WLAN-Passphrasen). Erzeugt wird nur beim echten Release, nicht im Probelauf. `$cfmSecret key=wg.admin` setzt einen eigenen Schlüssel samt `wgpub`. Ohne VRRP oder mit `wan.if` außerhalb eines VLANs bleibt `wg-admin` an und ohne `rt:wg` (wie bisher). Laborbefund (7.24.5): RouterOS beantwortet ein Paket an die VIP von seiner eigenen Adresse im WAN-VLAN; der Client übernahm sie als Endpoint (Roaming) und hing nach dem Wechsel des Masters am alten Router. Deshalb `dst-nat` VIP:`listenPort` → eigene Adresse: Die Antwort gehört dann zur Verbindung und geht von der VIP zurück, auch hinter einer Portfreigabe des Internet-Routers. Geräte ohne Rolle `router` mit eigenem Ausgang (Hostfile `gw`, z.B. ein NAT-Käfig direkt über den Internet-Router) schickten ihre Antworten an Peers zu diesem Gateway, das das WG-Netz nicht kennt (Befund am Standort): Sie bekommen bei vorhandenen Peers ebenfalls `rt:wg` über das MGMT-Gateway. Beim Update gilt: `$cfmRelease` läuft mit der Manager-Bibliothek, die der Manager zuletzt selbst angewendet hat – das erste Release bringt die neue mit, erst das zweite übernimmt bzw. erzeugt den Schlüssel, danach `$cfmSecretPush`. Nebenbei behoben: Der Secret-Push schaltete den CAPsMAN auch ohne Passphrase der Master-SSID im Vault ein, die Rolle beim nächsten Apply wieder aus (fiel auf, weil im VRRP-Labor erstmals ein Secret-Push lief). Labor: `e2e-vrrp.sh` Schritt 5b (vorhandener Schlüssel auf r1 übernommen, gleicher Schlüssel auf allen, Tunnel nur am Master, Client über die VIP erreicht Master, Backup und Manager, Endpoint bleibt die VIP, Selbstheilung nach geändertem Schlüssel; Switch sw1 mit eigenem Ausgang erreichbar, keine Antwort über den Internet-Router), Schritte 6/7 (Tunnel nach Umschalten und Preemption)

#### <a id="dr4.3"></a>DR4.3 · WireGuard-Standortkopplung

*2026-11-11 · TODO 15*

**Frage:** Zwei Standorte mit eigenem Manager koppeln (beide hinter einer Fritz!Box, VLAN-IDs ohne Überschneidung),
so dass Clients und Dienste des einen die Netze des anderen erreichen – ohne NAT und ohne Vollzugriff.

**Optionen (gewählt fett):** Endpoint: **beide Seiten erreichbar (DynDNS-Name und Portfreigabe je Standort, DR4.4), der
Tunnel kommt von beiden Seiten hoch** · nur eine Seite erreichbar · vorerst nur im Labor; Zone: **eigene Zone je
Standort – Interface `wg-site-<name>` in `Z-<name>`, in `policy` wie jede andere Zone (Zeile `"<name>"="lan,iot"`, Ziel
`"lan"="…,<name>"`)** · entfernter Standort = Zone `mgmt` · ein gemeinsames Interface mit Zonen per Adressliste;
Rückweg für Clients mit dem Internet-Router als Gateway: **statische Routen nur auf cfm-Routern, Routen für die
Fritz!Box als Vorschlag (`$cfmShow`)** · NAT auf dem Tunnel · beides; Namen des anderen Standorts: **automatisch aus
`sites` (`domain` → FWD mit `match-subdomain` an `dns` durch den Tunnel)** · von Hand in `dns.rsc` · später (Nutzer).
Startwert der Policy an den Standorten: `lan` beider Seiten gegenseitig, `lan` → IoT der Gegenseite, kein
`mgmt`↔`mgmt` (Nutzer).

**Begründung:** `wireguard.rsc` → `sites` (`pubkey`, `endpoint`, `port`, `nets`, `domain`, `dns`; Vorlage).
Schlüssel: alle Router eines Standorts teilen `wg.site` (Vault, Secret-Push, öffentlich `wgsitepub` im Manifest und in
`$cfmShow` – den trägt die Gegenstelle ein; weicht ein Interface ab, fordert die Rolle den Push an, wie DR4.2). Bei
VRRP hält der Master des WAN-VLANs den Tunnel (on-master/on-backup wie `wg-admin`, `dst-nat` VIP:Port auf die eigene
Adresse); Routen zu den Netzen der Gegenseite liegen auf allen Routern doppelt: über das Interface (Distanz 1) und
über die MGMT-VIP (Distanz 10) – auf einem Backup ist der Tunnel aus, die Interface-Route inaktiv, die VIP-Route greift,
ohne Umschalten per Skript. Geräte mit eigenem Ausgang bekommen die Route über das MGMT-Gateway (wie `rt:wg`).
Endpoint-Namen löst der Router über den ersten Upstream auf (`:resolve server=`) und setzt die Adresse als
`endpoint-address`; das Skript `cfm-wgsite` (2 min) folgt einem DynDNS-Wechsel. Anlass: Die Domain der Gegenseite
wird in deren Tunnel weitergeleitet – ein Endpoint-Name darunter (`b.example.net` als Domain und `…example.net` als Name)
liefe über den eigenen DNS in den noch nicht stehenden Tunnel. Keepalive 25 s (beide hinter NAT). Ohne `pubkey`
oder `endpoint` steht das Interface ohne Peer bzw. passiv (Warnung, kein Fehler: beim Einrichten kennt man den
Schlüssel der Gegenseite erst nach deren erstem Release). GC: `/interface/wireguard` und `peers` stehen jetzt in
`cfmMenus` (räumt auch `wg-admin` ohne Peers weg). `$cfmCheck` (`lib/mgr-checkn.rsc`, eigene Datei wegen der
60-KB-Grenze): Name, Netze (gültig, nicht eigen), Ports eindeutig, Endpoint-Form, `domain` nur mit `dns`.
Labor: `e2e-vrrp.sh` Schritt 5d (Gegenstelle auf inet in einer VRF, Schlüssel, Zustand Master/Backups, Endpoint
aufgelöst, Policy in beide Richtungen, DNS-Weiterleitung, Route am Switch mit eigenem Ausgang), 6/7 (Tunnel folgt dem
Master), 12 (Abbau) – grün am 2026-11-12 (164), nachdem die `dst-nat`-Regel VIP:Port auch für die Standort-Tunnel
dazukam (ohne sie wechselte die Gegenstelle auf die reale Adresse des Masters). Hardware: offen (TEST-STATUS); Reihenfolge
an den Standorten im Admin-Guide 10.5.

##### <a id="dr4.3.1"></a>DR4.3.1 · Standort ohne `pubkey` nur vorbereitet

*2026-11-12 · Nachtrag vor dem Rollout*

**Frage:** Mit `sites` legten die Router die Routen zu den Netzen der Gegenseite schon ohne `pubkey` an. Der Tunnel
hat dann keinen Peer, der Verkehr dorthin endet im Interface. Am Standort sind dieselben Netze bis zur Umstellung über
das VPN des Internet-Routers erreichbar (DR3.2.1) – die Vorbereitung hätte diesen Weg abgeschnitten.

**Optionen (gewählt fett):** **ohne `pubkey`: Interface, Schlüssel, Zone, Portfreigabe und `dst-nat` ja, Routen
(auch an Geräten mit eigenem Ausgang) und DNS-Weiterleitung nein** · eigener Schalter je Standort (`disabled`) ·
unverändert, Standort erst bei der Umstellung eintragen.

**Begründung:** Ohne Gegenstelle trägt der Tunnel nichts; die Routen hatten keinen Nutzen, nur das Risiko. Der
Schlüssel muss trotzdem vorher entstehen, weil die Gegenseite ihn braucht (erstes Release mit `sites`). Kein neuer
Schalter: Der `pubkey` markiert ohnehin den Moment, ab dem der Tunnel stehen kann; zurück geht es mit leerem
`pubkey`. Warnung in `$cfmCheck` und `$cfmShow` sagt es dazu. Labor: `e2e-vrrp.sh` 5d (erst ohne, dann mit `pubkey`).

##### <a id="dr4.3.2"></a>DR4.3.2 · Standort über den Internet-Router (`via`)

*2026-12-10 · TODO 122, Befund an einem Standort*

**Frage:** Zwei Standorte sind über das LAN-LAN-VPN ihrer Internet-Router gekoppelt (DR3.2.1), die Standortkopplung
ist nur vorbereitet (DR4.3.1). Namen des anderen Standorts lösen nicht auf, selbst eine Anfrage direkt an dessen
Resolver (`dig @<VIP> <name>`) bleibt unbeantwortet. Ursache: Das LAN des Internet-Routers ist zugleich das WAN der
cfm-Router (DR3.1). Die Anfrage kommt über `WAN` mit einer Quelle außerhalb des WAN-Netzes, die Input-Firewall nimmt
DNS dort nur aus dem WAN-Netz an und verwirft sie. `asymRouting` hilft nur beim weitergeleiteten Verkehr. Außerdem
fehlt ohne `pubkey` die DNS-Weiterleitung der Domain.

**Optionen (gewählt fett):** **Schlüssel `"via"="wan"` je Standort in `sites`: solange `pubkey` leer ist, DNS-Weiterleitung
von `domain` an `dns` über die normale Route (also den Internet-Router) und DNS (udp/tcp 53) aus `nets` am `WAN` offen,
ohne Warnung; mit `pubkey` ohne Wirkung (Hinweis in `$cfmCheck`)** · DNS am `WAN` aus allen `asymRouting`-Netzen des
WAN-VLANs (deckt nur eine Seite ab, die Weiterleitung fehlte weiter; erster Vorschlag) · DNS-Weiterleitung von Hand
in `dns.rsc` `forward` und eigene Regel in `local-input` je Router (Sofortlösung ohne Release, bleibt möglich).

**Begründung:** Der Nutzer wollte die Ursache im Framework beheben, nicht nur am Standort (2026-12-10). Ein Schlüssel
am Standort beschreibt beide Seiten der Kopplung (Weiterleitung und Freigabe) an einer Stelle, wie DR4.3.1 schaltet
erst der `pubkey` auf den Tunnel um – die Umstellung braucht weiter nur eine Änderung. Freigegeben wird nur DNS,
nicht NTP/DHCP wie für das WAN-Netz, und nur aus den `nets` des Standorts; ICMP ist im Input ohnehin offen. Antworten
der Router gehen über ihre Standardroute an den Internet-Router zurück (Verkehr an den Router selbst, kein
asymmetrischer Weg). `$cfmShow` nennt den Zustand und lässt den Vorschlag für Routen am Internet-Router weg – dort
führt dessen VPN die Netze. Eine Domain des einen Standorts unter der des anderen (`b.example` unter `example`) ist
unkritisch: Eigene A-Einträge der Router gehen einer weitergeleiteten Oberdomain vor (Labor 7.25.2,
[ROUTEROS-QUIRKS](ROUTEROS-QUIRKS.md)) – *überholt, das gilt nur für bekannte Namen und A-Abfragen, siehe DR4.3.3.* Prüfung: `via` nur `wan` (Fehler), `via` mit `pubkey` (Warnung); CHK010 entfällt
mit `via=wan`. Labor: `e2e-vrrp.sh` 5d (Weiterleitung und Freigabe ohne `pubkey`, Anfrage vom Internet-Router aus
dem Standort-Netz beantwortet, aus einem anderen Netz nicht; mit `pubkey` keine Freigabe mehr, Hinweis in der Prüfung).

*Nachtrag 2026-12-18 (TODO 128, Hardware zwischen zwei Standorten, Labor 7.25.2):* Bei VRRP kam die Antwort trotzdem
nicht an. Der DNS-Dienst schickt sie über das Interface, auf dem die Anfrage an die VIP kam (`vrrp<WAN>`, nur die
/32-VIP), und sucht das geroutete Ziel dort per ARP, statt der Standardroute zu folgen. Kernel-ICMP ist nicht
betroffen, Clients im WAN-Netz auch nicht (dort stimmt „direkt angeschlossen“). Der Labortest oben war ein falsches
Grün: Eine neue NAT-Regel am Internet-Router greift erst nach kurzer Zeit, die Anfrage ging ohne `src-nat` aus dem
WAN-Netz raus. **Gewählt (Nutzer 18.12.):** Bei VRRP und festem WAN-Gateway eine Tabelle `cfm-wan` mit der
Standardroute über das WAN-Gateway und je Netz eines Standorts mit `via=wan` zwei Mangle-Regeln in `output`
(udp/tcp, `src-port=53`, `mark-routing` nach `cfm-wan`) – die Antwort wird damit neu geroutet und geht über
`vlan<WAN>` raus. Verworfen nach Labor: Route `<gw>%vrrp<WAN>` (Lösung 1 des Nutzers; bleibt inaktiv, an der /32-VIP
ist das Gateway nicht erreichbar, auch nicht mit Host-Route), `dst-nat` VIP:53 auf die eigene Adresse (Anfrage kommt
weiter auf `vrrp<WAN>`), Weiterleitung an die echten Adressen der Router statt der VIP (geht, aber die Gegenseite
müsste sie kennen, kein HA über die VIP). Mit DHCP am WAN (kein festes Gateway) legt cfm nichts an. Labor:
`e2e-vrrp.sh` 5d mit `:delay` nach der NAT-Regel und Zähler; Tabelle, Route und Regeln verschwinden mit `pubkey`.

##### <a id="dr4.3.3"></a>DR4.3.3 · Eigene Domain unter der eines anderen Standorts

*2026-12-30 · TODO 139, Befund zwischen zwei Standorten*

**Frage:** Standort B heißt `b.example`, Standort A `example`, beide leiten die Domain des anderen weiter. Was B unter seiner
eigenen Domain nicht selbst beantwortet, passt auf die Weiterleitung von `example` und geht an A. A schickt es als
`b.example` zurück an B, und so weiter, bis die Abfrage nach etwa 10 s abläuft. Das trifft unbekannte Namen, aber auch
AAAA- und HTTPS-Abfragen **bekannter** Namen, die Browser und Betriebssysteme neben der A-Abfrage stellen.

**Optionen (gewählt fett):** **B leitet seine eigene Domain an den eigenen Upstream (`FWD`, `cfm:dnsown`, Forwarder
`cfm-upstream`), aber nur, wenn sie unter der eines gekoppelten Standorts liegt** · `NXDOMAIN` für die eigene Domain (keine
Abfrage nach außen, aber Namen, die nur im öffentlichen DNS stehen, wären intern weg, und AAAA bekannter Namen bekäme
„gibt es nicht“ statt „keine Adresse“) · A schickt B nichts zurück, was von B kommt (A sieht nur den Router von B, nicht den
Ursprung; geht mit statischen Einträgen nicht) · nur dokumentieren und von Hand in `dns.rsc` `forward` eintragen (hilft nicht,
wenn der Eintrag hinter der Weiterleitung des Standorts landet).

**Begründung:** So verhält sich B wie ohne Kopplung: Unbekanntes in der eigenen Domain geht an den Upstream. Es reicht, wenn
der Standort mit der längeren Domain die Schleife beendet, der andere braucht nichts. RouterOS nimmt bei `match-subdomain`
den ersten Treffer der Liste, nicht die längste Domain. Deshalb setzt der Router die Weiterleitungen der Standorte und den
eigenen Eintrag ans Ende der Liste, die längere Domain zuerst, und prüft das bei jedem Apply (`cfm-XST006` im Log, wenn er
etwas verschiebt). Sonst verdeckten sie Einträge für einen Teil der Domain, die ein späteres Release hinten anfügt (`records`
mit `sub`, `forward`). Das hilft auch bei mehreren Standorten, deren Domains ineinander liegen. Gibt es für die eigene
Domain schon eine Weiterleitung (`allow` oder `forward` in `dns.rsc`, `allow` mit `*.` in `global.rsc`, von Hand), gilt
diese, denn RouterOS lehnt einen gleichen zweiten Eintrag ab. Fällt der Eintrag aus `dns.rsc` weg, übernimmt der Router ihn im
selben Apply als seinen. Ohne bekannten Upstream (DHCP am WAN, noch keine Adresse) legt
cfm nichts an. Nebenwirkung: Mit dem eigenen Eintrag antwortet RouterOS auf unbekannte Namen der eigenen Domain mit
„keine Adresse“ (`NOERROR`) statt `NXDOMAIN`. Labor: zwei CHR gegeneinander
(vorher 10 s bis zum Fehler, danach 0,02 s), `e2e-vrrp.sh` 5d.

#### <a id="dr4.4"></a>DR4.4 · DynDNS-Client auf den Routern

*2026-11-11 · TODO 15*

**Frage:** Die Standorte brauchen feste Namen für die Kopplung (und den Admin-Fernzugang), unabhängig von der Fritz!Box
(auch bei mehreren Providern).

**Optionen (gewählt fett):** **alle drei per Config wählbar: `dyndns2` (Update-URL des Anbieters mit `hostname`/`myip`,
HTTP-Basic; MyFRITZ!, dynv6, deSEC, DuckDNS-kompatibel, Strato, ddnss …), `cloud` (MikroTik-Cloud, `<SN>.sn.mynetname.net`
je Gerät), `api` (Anbieter-API mit Token – Schalter vorgemerkt, Anbieter noch offen)** (Nutzer) · nur eine davon

**Begründung:** `wireguard.rsc` → `self.ddns` (`type`, `url`, `name`, `ipUrl`, `interval`), Zugang `"user:passwort"` im
Vault (`ddns.auth`, per Secret-Push als abgeschaltetes `/ppp/secret cfm:ddns`, wie der Vault selbst). Skript `cfm-ddns`
(Rumpf `lib/router.ddns.rsc`, Scheduler, Standard 5 min) läuft bei VRRP nur auf dem Master des WAN-VLANs, holt die
eigene Adresse über `ipUrl` (Standard `https://api.ipify.org` – hinter NAT ist das die öffentliche), löst den Namen über
den Upstream auf und sendet nur bei Abweichung oder einmal täglich (`good`/`nochg` = ok, sonst Warnung im Log).
`cloud` schaltet nur `/ip/cloud ddns-enabled` ein: Der Name gilt je Gerät, bei VRRP zeigt er auf einen Router, nicht
auf den Master (Warnung in `$cfmCheck`, *seit 2026-12-17 nur, wenn ein Router `routerId` hat – Befund am zweiten Standort*). `api` warnt, bis ein Anbieter umgesetzt ist (TODO 80). Labor: `e2e-vrrp.sh`
Schritt 5d gegen `tools/chr-lab/fake-ddns.py` (Update mit Name, Adresse und Zugang, kein Update vom Backup).
Hardware: offen.

### <a id="dr5"></a>DR5 · IPv6

#### <a id="dr5.1"></a>DR5.1 · IPv6-Grundgerüst: Präfix, ULA, SLAAC, Firewall nach Zonen

*2026-12-03 · Nachtschicht, TODO 13*

**Frage:** Wie kommt IPv6 in die VLANs, ohne die Zonen-Firewall zu umgehen?

**Optionen (gewählt fett, Nutzer):** Präfix: **DHCPv6-PD vom Upstream und festes Präfix in den Daten** · nur PD · nur
fest. Adressen: **je VLAN einschalten, SLAAC und zusätzlich ULA** · je VLAN, nur SLAAC · alle VLANs. Firewall: **wie die
IPv4-Zonen, Freigaben mit IPv4-Adressen bleiben für IPv6 zu** · nur ins Internet, VLANs getrennt.

**Entscheidung:** Feature-Modul `lib/router.ipv6.rsc`, geladen, sobald ein VLAN `ipv6` trägt. `global.rsc` `ipv6`:
`prefix` (fest) und `ula` (ein /48 aus `fd00::/8`); ohne `prefix` per DHCPv6-PD (Hostfile `wan.dhcp6="yes"`, Pool
`cfm-pd6`, je VLAN ein /64 aus dem Pool), optional `wan.gw6` für die Route `2000::/3`. Je VLAN `"ipv6"="yes"`
(Subnetz-ID = VID, als Hex-Ziffern gelesen, VLAN 20 → `:20::/64`, lesbar wie bei IPv4) oder eine eigene ID aus 1–4
Hex-Ziffern. Router-Adresse `::1`, `advertise=yes`, ein `/ipv6/nd`-Eintrag je VLAN mit der eigenen ULA (sonst der
festen GUA) als DNS-Server. Firewall-Block `fw6r` vor `fw6` der Rolle `base`: input DNS/NTP aus den Zonen,
`mgmtAccess`, DHCPv6 am WAN; forward Antworten, ICMPv6, `policy` mit `"*"`, `"wan"` und Zonen, `local-forward`, Drop
mit Log. Mit VRRP macht nur `routerId` 1 IPv6.

**Begründung:** Die Interface-Listen der Zonen gelten für IPv4 und IPv6, die Policy lässt sich deshalb ohne
Adressen übertragen. Freigabelisten sind IPv4-Adresslisten (auch die über DNS gefüllten, DR2.8); sie für IPv6
mitzuführen, verdoppelt Listen und Regeln – bis dahin bleibt IPv6 für solche Zonen zu (sicherer Fehlerfall). Die
ULA hält die DNS-Adresse im RA stabil, auch wenn das PD-Präfix wechselt. VRRP mit IPv6 braucht eigene VRRP-Instanzen
für IPv6 und eine Lösung für das PD-Präfix je Router; ein einziger IPv6-Router hält den Zustand der Firewall an einer
Stelle (keine asymmetrischen Wege).

**Verworfen:** DHCPv6-Server (Android kann kein DHCPv6) · NAT66/NPTv6 · Subnetz-ID als Dezimalzahl der VID
(VLAN 20 → `:14::`, schwer lesbar) · IPv6 auf allen Routern einer VRRP-Gruppe ohne Umschalten des RA (Clients
wählten einen Router, die Antwort käme über einen anderen).

`/ipv6/nd` kennt weder `comment` noch `name` (7.25): `cfmByName` in `lib.rsc` nennt dafür je Menü Feld und Muster
(`/queue/type` Name `cfm-…`, `/ipv6/nd` Interface `vlan<VID>`). Ein von Hand angelegter RA-Eintrag auf einem
VLAN-Interface von cfm gilt damit als verwaltet; der Standardeintrag `all` bleibt unberührt.

**Labor:** `e2e.sh` 14r (Prüfung, festes Präfix mit ULA, SLAAC-Client mit DNS, Firewall, DHCPv6-PD ohne Server,
Idempotenz, Entfernen). Erster Lauf: RA-Einträge ohne Schlüssel (jeder Apply „geaendert: comment“, nicht idempotent),
SLAAC wartete nur 60 s auf das nächste RA (Intervall 200–600 s) – behoben. Hardware: offen (TEST-STATUS).

#### <a id="dr5.2"></a>DR5.2 · Freigabelisten und mtupdate für IPv6

*2026-12-10 · TODO 13*

**Frage:** Mit DR5.1 erreicht eine Zone, die nur Freigaben hat (`iot = *allow:iot-cloud`), über IPv6 nichts. Die
Clients versuchen IPv6 zuerst und fallen erst nach einem Timeout auf IPv4 zurück; Cloud-Geräte verbinden sich zäh.

**Optionen (gewählt fett):** **eigene IPv6-Adressliste je Freigabeliste mit gleichem Namen: Hostnamen als Eintrag
(RouterOS löst sie per AAAA auf), `*.domain` über den FWD-Eintrag aus DR2.8, IPv4-Adressen entfallen; Regeln wie für
IPv4, ohne NAT** · weiter zu lassen (DR5.1) · IPv6 in solchen Zonen ganz abschalten (kein RA)

**Begründung:** RouterOS trennt die Adresslisten von IPv4 und IPv6, auch bei gleichem Namen, und füllt eine
IPv6-Liste aus einem Hostnamen mit den AAAA-Antworten (Handbuch 7.26, Address lists). Der gleiche Name hält die
Regeln lesbar und lässt den FWD-Eintrag (`address-list=`) beide Listen füllen. Eine Liste nur aus IPv4-Adressen
bekommt keine IPv6-Regel. `mtupdate` geht genauso (Liste `cfm-mtupdate` mit den `mtHosts`). Freigaben je Client
(DR2.9) bleiben für IPv4: Ein SLAAC-Client hat keine feste Adresse, nur die MAC wäre zu schwach. Die GC kennt dafür
`/ipv6/firewall/address-list`.

**Labor:** `e2e.sh` 14r prüft Liste und Regel (Hostname `cloud.example.com` in der IPv6-Liste, Regel `iot` →
`cfm-allow-iot-cloud`, keine Regel für die Liste nur aus IPv4-Adressen, `mtupdate`-Liste) und das Entfernen;
bestanden 10.12.2026 (7.24.5, `e2e.sh fresh` 652/653, das ✘ nur wegen `git archive`). Hardware offen. Offen:
ob der FWD-Eintrag AAAA-Antworten in die IPv6-Liste schreibt (Handbuch sagt es nicht ausdrücklich).

#### <a id="dr5.3"></a>DR5.3 · Ziel `wan` heißt auch bei IPv6 Internet

*2026-12-25 · Review für 1.0*

**Befund:** Bei IPv4 schließt `wan` private Ziele aus (`cfm-private`), bei IPv6 galt die Regel für alles, was über das
WAN-Interface geht. Steht der Internet-Router in einem VLAN des LANs, erreichten Gäste die Clients dort per IPv6.

**Entscheidung:** Adressliste `cfm-private6` mit `fc00::/7`, `fe80::/10` und dem festen Präfix (`ipv6.prefix`), `wan` gilt
für alles andere.

**Grenze:** Ein Präfix per DHCPv6-PD wechselt und ist beim Apply nicht sicher bekannt. Clients im VLAN des
Internet-Routers mit öffentlicher Adresse bleiben dann erreichbar, wenn jemand die Adresse kennt. Abhilfe: Internet-Router
in ein eigenes VLAN ohne Clients (Admin-Guide).

## <a id="dn"></a>DN · Netzdienste

### <a id="dn1"></a>DN1 · DHCP und Namen

#### <a id="dn1.1"></a>DN1.1 · Feste DHCP-Leases und DNS-Namen aus zentralen Daten

*2026-10-03 · alt D62*

**Entscheidung:** Neue Datendatei `leases.rsc` je VLAN (`"<VID>"={"<name>"={"mac"=…;"ip"=<Host-Teil>}}`); die Rolle `router` legt die Leases am DHCP-Server des VLANs an und führt statische DNS-Einträge `<name>.<domain>` für Leases und alle aufgenommenen Geräte (MGMT-Adresse, Liste im Manifest der Router). Standard-Domain `internal`

**Verworfen:** Leases in `vlans.rsc` · flache Liste mit voller IP · nur Lease-Namen bzw. keine DNS-Namen · Domain `home.arpa` (RFC 8375) oder `.local`

**Begründung:** Je VLAN mit Host-Teil wie bei `gw`/`dhcp`. `.local` gehört mDNS (RFC 6762) und stört Bonjour/Avahi; `internal` hat ICANN 2024 für private Netze reserviert (Nutzerwahl). `leases.rsc` ist im Manifest optional (ältere Releases bleiben für Ringe gültig), der Agent leert `$cfmLeases` vor dem Import. Die MAC schreibt die Rolle groß (`$cfmMacUp`), sonst erschiene sie bei jedem Apply als Änderung. `/ip/dhcp-server/lease`, `/ip/firewall/mangle` und `/routing/table` stehen jetzt in `cfmMenus`, damit verwaiste Objekte auch verschwinden, wenn das Menü im Lauf gar nicht mehr vorkommt.

##### <a id="dn1.1.1"></a>DN1.1.1 · Name vor dem Kommentar der DNS-Einträge (Home Assistant)

*2026-12-17 · Nutzer (TODO 118), Branch `v0.9.2-dev`*

**Frage:** Die HACS-Integration „Mikrotik Router“ nennt Geräte nach dem Kommentar eines statischen DNS-Eintrags mit
derselben Adresse (Text vor `#`); mit cfm hießen sie deshalb `cfm:dns:<host>` (Befund Prüfliste 0.9.0).

**Optionen (gewählt fett):** nur Doku, in HA umbenennen · **Name vor dem Kommentar: `<host>#cfm:dns:<host>`** (Nutzer) ·
Kommentar mit `#` vorn (`#cfm:dns:<host>`, HA nimmt dann den DNS-Namen)

**Entscheidung:** `$cfmEnsure` kennt `h=` (Name vor dem Kommentar, `<h>#cfm:<k>`). Die Rolle `router` setzt ihn für die
DNS-Namen aus DN1.1 (`dns:<host>`), `dns.rsc` `records` (DN3.3) für A- und AAAA-Einträge mit dem ersten Label des Namens;
CNAME und FWD bleiben ohne. Unter `/ip/dns/static` zählt der Index Kommentare mit `^cfm:` oder `^<name>#cfm:` als
eigene (`cfmIdxPat`), ebenso `$cfmAudit`. Bestehende Einträge schreibt der erste Apply einmal um (nur `comment`).

**Begründung:** Der Name steht da, wo die Integration ihn sucht, ohne dass cfm seine Objekte anders erkennen muss als
über den Schlüssel hinter `cfm:`. Nach einem Rollback auf eine ältere Version übernimmt diese die Einträge über den
Namen (`n=`) und schreibt den alten Kommentar zurück – keine Doppel.

#### <a id="dn1.2"></a>DN1.2 · DHCP der cfm-Router neben einem fremden Internet-Router

*2026-10-17 · alt D82*

**Frage:** DHCP der cfm-Router in einem Netz, dessen Internet-Router ein anderes Gerät bleibt (Standort mit Fritz!Box: Namen und IPs des LANs für `$cfmFind`)

**Entscheidung:** `vlans.rsc` → `dhcpGw` (Host-Anteil): Gateway, das die DHCP-Clients bekommen; DNS bleibt Standard der Router (Gateway), `gw` bleibt die Adresse der Router für die übrigen VLANs (Nutzer)

**Verworfen:** Clients bekommen die VRRP-VIP als Gateway (Internet dann Router → Internet-Router im selben VLAN: Haarnadel, Rückweg direkt vom Internet-Router zum Client, die Router sehen nur eine Richtung, ICMP-Redirects) · Reverse-DNS bzw. TR-064-Abfrage der Fritz!Box statt eigenem DHCP

**Begründung:** Der Internet-Router bleibt Default-Gateway der Clients, die anderen VLANs erreichen sie über dessen statische Routen zur VIP (wie bisher). DNS über die Router löst die Namen aus `leases.rsc` als `<name>.<domain>` auf und fragt sonst weiter. `$cfmCheck`: dhcpGw nur mit `dhcp` (sonst Warnung), nicht im DHCP-Bereich, keine feste Lease auf dieser Adresse, Hinweis wenn gleich `gw`. `$cfmShow` nennt das Gateway der Clients. `$cfmFind` nimmt die festen Adressen aus `leases.rsc` als IP dazu. Labor: `e2e.sh` Schritt 9 (dhcpGw 5 in VLAN 30: Gateway .5, DNS .1; Prüfung im Pool bzw. ohne dhcp)

#### <a id="dn1.3"></a>DN1.3 · Feste Leases von außen eintragen

*2026-11-26*

**Status:** teilweise geändert durch DN1.3.1 (2026-11-29): Das REST-Passwort von `cfm-lease` kommt aus dem Vault
(`user.cfm-lease`) statt von Hand; `cfm-lease-pve.py sweep` entfernt Leases gelöschter Gäste (`del` mit MAC).

**Frage:** Wer einen Container, eine VM oder ein IoT-Gerät einrichtet, soll es ohne cfm-Editor als feste Lease eintragen können, auch automatisch aus Proxmox (TODO 102)

**Entscheidung:** Skript `cfm-lease` am Primary (`dont-require-permissions`) für den User `cfm-lease` (Gruppe `ssh,read`, mit `rest="yes"` dazu `api,rest-api`; nur von `global.rsc lease.from`; Key aus `authorized_keys.cfm-lease`, für REST ein Passwort von Hand). Argumente als Text in `$cfmLeaseArg`, gesetzt in derselben Sitzung (SSH-Befehl bzw. REST `/execute`); `$cfmLeaseRun` zerlegt ihn und lässt nur bekannte Schlüssel und Zeichen zu, nichts wird ausgeführt. `$cfmLease add|del|list` bearbeitet `work/leases.rsc` als Text (Kommentare und Reihenfolge bleiben; neue Zeile am Ende des VLAN-Blocks, sonst `:set`-Zeile), lädt das Ergebnis vor dem Schreiben, prüft danach mit `$cfmCheck` (Fehler zur neuen Lease → zurück) und gibt ein Release heraus, wenn `work/` sonst dem letzten Release entspricht (Hash aus `index.dat`), an alle Ringe, wenn sie auf dem neuesten Stand sind, sonst nur Ring 0. Ohne `mac` eine zufällige lokal verwaltete MAC (`02:…`), ohne `ip` die erste freie Adresse über dem Pool, sonst darunter; Name, MAC oder IP doppelt → Abbruch, dieselbe Lease noch einmal → „vorhanden“. `acme=yes` gibt nur die CNAME-Zeile aus (Ziel `lease.acme`). Proxmox: `tools/pve/cfm-lease-pve.py` als systemd-Timer für Gäste mit Tag `cfm` (Name, MAC, VLAN aus `net0`), dazu als Hook `var_post_install` der Proxmox Community Scripts (Nutzer, 2026-11-26)

**Verworfen:** Lease sofort am DHCP-Server und später abgleichen (Soll und Ist liefen auseinander) · nur `work/` ohne Release · Hookscript je Gast (PVE kennt keinen Hook beim Anlegen, nur Start/Stopp) · eigener Dienst · Parameter per Log wie DN3.2 · acme-dns-Konto oder CNAME beim Anbieter automatisch anlegen (vorerst nur Ausgabe)

**Begründung:** Labor 7.25.2: Eine `:global`, die ein User mit `ssh,read` in derselben SSH-Sitzung bzw. im selben `/execute` setzt, sieht das danach gestartete Skript mit `dont-require-permissions`; das Skript darf schreiben, der User selbst nicht. Ein Release nur bei sonst unverändertem `work/` verhindert, dass halbfertige Änderungen aus dem Editor mit hinausgehen. Die Adresse über dem Pool, weil unterhalb oft Geräte mit fester Adresse außerhalb von cfm stehen. Der Rückweg ins Site-Overlay bleibt `pull-site.sh`. Grenzen: Die erste DHCP-Anfrage eines neuen Gasts kann noch eine Adresse aus dem Pool bekommen (Release und Apply dauern etwa eine Minute); gelöschte Gäste bleiben in `leases.rsc`; REST bisher nur über `/execute` per SSH nachgestellt. Labor: `e2e.sh` Schritt 14p. TODO 102

##### <a id="dn1.3.1"></a>DN1.3.1 · Gelöschte Gäste und REST-Passwort aus dem Vault (TODO 102)

*2026-11-29 · Nutzer*

**Entscheidung:** `cfm-lease-pve.py sweep` entfernt die Lease eines Gasts, den es eingetragen hat (`STATE/<vmid>.done`),
sobald es ihn im ganzen Cluster nicht mehr gibt (`pvesh get /cluster/resources`; scheitert die Abfrage, entfernt es
nichts): `del name=<n> mac=<MAC>`. `$cfmLease del` nimmt `mac=` und lehnt ab, wenn die Lease eine andere MAC hat.
Trägt ein noch vorhandener Gast denselben Namen, bleibt die Lease, nur der alte Zustand geht. Abschaltbar
(`DEL_GONE=no`). Das REST-Passwort des Users `cfm-lease` kommt aus dem Vault (`user.cfm-lease`): Der Secret-Push setzt
es am Primary, die Rolle `manager` fordert den Push an, wenn sie den User neu anlegt; `$cfmCheck` warnt bei
`rest=yes` ohne Passwort.

**Begründung:** Nur „im Cluster weg“ zählt als gelöscht – ein migrierter Gast oder ein abgezogener Tag soll keine
Adresse verlieren. Die MAC beim Entfernen schützt eine Lease, die inzwischen ein anderes Gerät trägt. Das Passwort
von Hand ging bei einem neu angelegten User verloren und war in keinem Backup; im Vault gilt es wie die übrigen
API-User. Tests `cfm-lease-pve-test.py` (9), Labor `e2e.sh` 14p (del mit fremder MAC abgewiesen, mit richtiger
entfernt, Warnung ohne Passwort).

### <a id="dn2"></a>DN2 · Zeit

#### <a id="dn2.1"></a>DN2.1 · Zeitquelle der Router

*2026-10-20 · alt D88*

**Frage:** Woher die Router ihre eigene Zeit holen (TODO 59)

**Entscheidung:** `ntp` im Hostfile-Eintrag `wan` (Text oder Liste), sonst der DNS-Server aus `wan`, sonst `0.pool.ntp.org,1.pool.ntp.org`; mit `wan.dhcp` zusätzlich der NTP-Server der DHCP-Antwort (`use-peer-ntp`) (Nutzer)

**Verworfen:** Schlüssel in `global.rsc` für alle Router · nur dokumentieren

**Begründung:** Bisher fest der DNS-Server aus `wan` bzw. `0/1.de.pool.ntp.org`: Das setzte NTP beim DNS-Server voraus (ein öffentlicher DNS wie 1.1.1.1 hat keins) und band den Rückfall an Deutschland. Der Server aus DHCP erscheint als dynamischer Eintrag unter `/system/ntp/client/servers`, `get servers` liefert nur die festen – der Abgleich bleibt idempotent (Labor 7.24.5). Labor: `e2e.sh` Schritt 9 (WAN per DHCP), `e2e-vrrp.sh` Schritt 4 (Liste bzw. `wan.dns`).

#### <a id="dn2.2"></a>DN2.2 · NTP-Umleitung je VLAN

*2026-10-23 · alt D93*

**Entscheidung:** `vlans.rsc` → `"ntp"="redirect"`: Die Rolle router legt je VLAN eine dstnat-Regel an (`udp/123`, Quellnetz des VLANs, jedes Ziel außer dem Router selbst `dst-address-type=!local` → `redirect` auf Port 123); der NTP-Server der Router läuft schon (TODO 59), `input` nimmt udp/123 aus allen Nicht-WAN-Zonen an (Nutzer, 2026-10-23)

**Verworfen:** automatisch je Zone wie die DNS-Umleitung (DR2.4) · Regel in `post.rsc` je Router · nur externe Ziele (`!cfm-private`) wie bei DNS

**Begründung:** Eigener Schalter statt automatisch: Nicht jedes VLAN ohne Internet soll seine NTP-Ziele verlieren. Auch private Ziele, weil Geräte oft den Internet-Router im LAN als NTP-Server fest eingetragen haben; ein anderer NTP-Server im Haus ist aus dem VLAN dann nicht mehr erreichbar. Quellnetz statt `in-interface`, weil Verkehr an die VIP über `vrrp<VID>` hereinkommt (Laborprobe des Router-Umzugs, 2026-10-01). Die Antwort kommt von der Adresse, an die das Gerät gefragt hat (Verbindungsverfolgung). `$cfmCheck`: nur `redirect`, Hinweis bei `l3=no`. `$cfmShow` nennt es je VLAN. Labor: `e2e.sh` Schritt 9 (Regel nur für VLAN 30, idempotent, Prüfung).

### <a id="dn3"></a>DN3 · DNS-Resolver

#### <a id="dn3.1"></a>DN3.1 · DNS der Router: Upstream, Adblock, Ausnahmen, Abfrage-Log

*2026-10-31 · alt D101*

**Anlass:** Ausgangslage an einem Standort: Clients fragen die VIP, die Router fragen den Internet-Router, der wiederum zwei Resolver-Container (Cache, Adblock) – der Internet-Router steckt in jeder externen Abfrage. Ziel des Nutzers: kein Single Point of Failure, weniger Komponenten (Wartung, Angriffsfläche), Adblock mit Standardlisten und eigenen Ausnahmen, ein Abfrage-Log je Client zum Debuggen ohne dauerhafte Speicherung, später Namen über Standorte hinweg.

**Optionen (gewählt fett):** **Eigene Datei `dns.rsc` (`cfmDns`, optional, nur Rolle `router`): `servers` (Upstream statt `wan.dns`), `cache` (`cache-size`), `adlists` (`/ip/dns/adlist`, `ssl-verify` beim Standard `yes`), `allow` (statische `FWD`-Einträge mit `match-subdomain` an den Forwarder `cfm-upstream` mit allen Upstreams), `forward` (`FWD` je Domain an Adresse oder Liste), `log` mit `memory` (RAM-Puffer `cfmdns`) und `syslog` (zusätzlich an `cfmremote`), Topic `dns,!packet`. Ohne Einträge das bisherige Verhalten** (Nutzer, 2026-10-31: eigene Datei wegen langer Listen; beide Log-Wege als Option) · Schlüssel `resolver` in `global.rsc` · Ausnahmen in eigener Datei; Upstream: **Quad9, dahinter DNS4EU unfiltered** (Nutzer: Privacy-Fokus, kein Cloudflare) · Resolver-Container im Haus behalten (DNSSEC-Prüfung, Log und Regeln je Client, Oberfläche) · DoH (später möglich); standortübergreifend: **Weiterleitung je Domain** (Nutzer) · über den Internet-Router; Namensschema der Standorte: später

**Begründung:** RouterOS 7.25 kann alles Nötige (Labor): Adlisten im hosts-Format laden über HTTPS mit dem eingebauten Zertifikatsspeicher (`/certificate/settings builtin-trust-store`), gesperrte Namen → `0.0.0.0`; ein statischer `FWD`-Eintrag nimmt eine Domain samt Subdomains aus („To exempt certain domains from Adlist, you need to create a static DNS FWD entry“, MikroTik-Doku); `FWD` an einen bestimmten Server greift für Domain und Subdomains (Gegenprobe mit totem Server scheitert, andere Domains unberührt). Das Topic `dns` ohne `packet` nennt den Client (`query from <IP>: #n <Name> <Typ>`, `done query: #n … <Antwort>`), mit `packet` etwa zehnmal so lang. Die Adlisten liegen im DNS-Cache, etwa 70 Byte je Name (Hardware: 79 315 Namen ≈ 5,7 MB) – auch kleine Router (CRS310, 256 MB) haben Platz. Ausnahmen an einen Forwarder mit allen Upstreams statt an eine Adresse: Ein Ausfall des ersten Upstreams träfe sonst nur die Ausnahmen. `ssl-verify` setzt cfm nicht: RouterOS meldet nur `no` zurück, `yes` (Standard) fehlt im Readback – gesetzt erschiene es bei jedem Lauf als Änderung (Labor). Log-Regeln ohne `comment` wie in `base` (einige Builds lehnen es ab), vor der Aktion entfernt. Alle Objekte tragen `comment` und werden per GC entfernt (`/ip/dns/forwarders`, `/ip/dns/adlist` in `cfmMenus` vor `/ip/dns/static`, die GC läuft rückwärts). `cache` wird beim Wegfall nicht zurückgesetzt. Nicht dabei: DNSSEC-Prüfung (Upstream prüft), Regeln und Statistik je Client/Domain; Pflege der Ausnahmen aus Home Assistant später als eigener Schritt (eine von cfm nicht verwaltete Liste, wie der SSID-Schalter DW4.2). `$cfmCheck` prüft Adressen, Größe, URL, Domainnamen, Log-Schalter und warnt bei unbekannten Schlüsseln. Labor: `e2e.sh` Schritt 14l

#### <a id="dn3.2"></a>DN3.2 · DNS-Selbstbedienung

*2026-10-31 · alt D102*

**Entscheidung:** Ohne eigenen Dienst: Lesezeichen cfm-DNS (`web/cfm-dns.js`, DT3.2, Rolle `router`) in WebFig des Gateways, Daten per REST aus dem RAM-Puffer `cfmdns`; `dns.rsc` `self` = `zones` (WebFig/REST nur aus diesen Zonen: Dienst `www` – ohne Eintrag in `services` Port 80 –, Firewall `input` je Zone), `deny`, `hours` (Standard 2), `user` (Standard `dns`); gemeinsamer User der Gruppe `cfm-dns` (`read,api,rest-api`, Passwort aus dem Vault per Secret-Push), Ansicht nur der eigenen IP (Admin mit Schreibrecht: alle); Anfrage per Log-Eintrag `cfm-dnsreq: <Domain> <IP>` über `/execute` + Skript `cfm-dnsreq` (`dont-require-permissions`), das sofort für `hours` freischaltet (`FWD` an `cfm-upstream`, Kommentar `dnsui:tmp:<Ablauf> <IP>`), außer `deny`; Meldung `ev=dnsreq` an `notify.url`; Scheduler (1 min) räumt Abgelaufenes weg; Admin macht im Lesezeichen dauerhaft (`dnsui:perm`), jeder Apply warnt bis zur Übernahme nach `allow` (Nutzer, 2026-10-31)

**Verworfen:** eigener Dienst im Container (Syslog-Empfang oder Graylog-API, Freigabe per Webhook/HA) · Freigabe nur durch den Admin · je Person ein User · Begrenzung je Stunde · Blacklist als Adliste oder Regex

**Status:** ergänzt durch DN3.2.1 (2026-12-20): https unter eigenem Namen, Weitergabe an die anderen Router.

**Begründung:** Nutzer: lieber kein zusätzlicher Dienst, Muster wie der cfm-Editor. Labor 7.25: `GET /rest/log?buffer=cfmdns` liefert den Puffer, aber immer ganz (`.query` mit `.id>` oder `time>` filtert nicht; 20 000 Zeilen ≈ 2 s auf einem CHR – Standard alle 30 s, nur bei sichtbarem Tab); `/user/active` nennt Adresse und `via=rest-api` der laufenden Anfrage; REST braucht neben `rest-api` auch `api` (nur `read,rest-api,web` → 500), die Gruppe `read` hätte `password`; ein solcher User darf per REST ein Skript mit `dont-require-permissions=yes` starten, das schreibt; `:log info` per `/execute` geht, `:global` aus `/execute` kommt im Skript nicht an (Variablen gelten je User) – deshalb Übergabe und Erledigt-Vermerk (`req=<id>`) über das Log, nur Puffer `memory` (eine Zeile in zwei Puffern hätte zwei `.id`s). Ein neuer `FWD`-Eintrag wirkt sofort gegen die Adliste. Gesperrt erkennt das Lesezeichen an `done query: #n <Name>` mit genau dem gefragten Namen bei A/AAAA (PTR und NS stehen in derselben Form mit ihrer Antwort; Hardware). Der Forwarder `cfm-upstream` bleibt, solange `dnsui:`-Einträge auf ihn zeigen. Grenzen: Freischaltung gilt für alle Clients des Routers und nur auf diesem Router (bei VRRP-Wechsel ist eine befristete weg); die Sichtschranke wirkt nur im Browser; Browser mit DoH umgehen den Router; Anmeldung über `http` unverschlüsselt im VLAN (`www-ssl` später). Labor: `e2e.sh` Schritt 14l. Hardware 2026-10-31 (hAP ax³ als VRRP-Master, 7.25): Freischaltung aus dem Client-VLAN nach 3 s wirksam, dauerhaft machen und löschen als Admin ok, 20 000 Log-Zeilen in 2,3 s gelesen (`:time`, ohne REST). Das Passwort verteilt erst der nächste Manager-Tick nach der nächsten Statusmeldung, sofort per `$cfmSecretPush`. TODO 69

##### <a id="dn3.2.1"></a>DN3.2.1 · Selbstbedienung per https und auf allen Routern

*2026-12-20 · Nutzer (TODO 69)*

**Fragen:** (a) Die Anmeldung lief per http, das gemeinsame Passwort ging unverschlüsselt durchs VLAN. Das
Gerätezertifikat (DS3.6) nennt nur den eigenen Namen, die Clients rufen aber das Gateway (VIP) auf. (b) Eine
befristete Freischaltung galt nur auf dem Router, der sie annahm; nach einem VRRP-Wechsel war sie weg.

**Optionen (gewählt fett):** (a) Name: **ein Name (`self.name`, ohne Punkt + Domain) auf eine feste Adresse
(`self.addr`, ein A-Eintrag) als zweiter Name im Zertifikat jedes Routers** · ein Name mit der VIP jeder Zone (mehrere
A-Einträge) · ein Name je VLAN · https zusätzlich unter dem Gerätenamen · nur Doku. http: **zu, sobald ein gültiges
Zertifikat mit dem Namen aktiv ist (vorher offen, keine Lücke während der Ausstellung)** · bleibt offen · Schalter.
(b) **Der Router, der annimmt, reicht per REST an die anderen weiter** · über den Manager im nächsten Tick · beim
VRRP-Wechsel vom bisherigen Master holen

**Entscheidung (a):** Der Manager schreibt den Namen (`dns.<domain>`) als `tls.a` ins Manifest der Router; der Agent
nimmt ihn als zweiten SAN in den CSR (`lib/base.tls.rsc`) und behandelt ein Zertifikat ohne ihn wie ein fehlendes (das
alte bleibt bis zum neuen aktiv). Der Signer nimmt weitere Namen nur aus `extra_names` seiner Konfiguration an
(`cfm-cert-signer.py`; Test-CA mit allen Namen, `--cnames` nennt sie). `$cfmSelfHttps` (`lib.rsc`): Zertifikat
`cfm-tls` gültig, mit diesem Namen, `www-ssl` in `services` – dann geben `base` (Dienst) und `router` (Firewall) den
Zonen `www-ssl` statt `www`. Trägt ein neu übernommenes Zertifikat den Namen erstmals, vergisst der TLS-Teil den
Manifest-Hash und plant einen Folgelauf in 30 s (`cfm-agent-retry`), der wendet an (`cfm-XTL009`; ohne ihn erst nach dem Agent-Intervall, Labor 2026-12-21). A-Eintrag
`dns.<domain>` → `addr` auf jedem Router (`router.dns.rsc`). `$cfmCheck`: `name` als Label oder voller Name, `addr`
als IPv4 und nur beide zusammen (CHK235, CHK236), ohne `tls`/`www-ssl` Warnung (CHK237).

**Entscheidung (b):** Der Manager schreibt den Routern die MGMT-Adressen der anderen aufgenommenen Router ins Manifest
(`rpeer`). `cfm-dnsreq` reicht eine Freischaltung oder Verlängerung per `/rest/execute` weiter (User `self.user`,
http bzw. https wie für die Clients, `check-certificate=no` – Aufruf über die Adresse): Log-Eintrag
`cfm-dnsfwd: <Domain> <Ablauf> <IP>` und Lauf von `cfm-dnsreq` dort. Der Empfänger übernimmt den späteren Ablauf, prüft
`deny` selbst, reicht nicht weiter und meldet nichts an `notify.url` (`cfm-XDQ008`, abgelehnt `XDQ009`); der Sender
loggt `XDQ011`, Fehler je Router `XDQ010`, ohne Wiederholung. Das Passwort legt der Secret-Push zusätzlich in
`/ppp/secret` `cfm:dnsui` ab; `cfm-dnsreq` hat dafür die Policy `sensitive` (nur mit Nachbarn). Ohne Selbstbedienung (auch ganz ohne `dns.rsc`) entfernt die Rolle `router` das Secret wieder (kein `cfm:`-Objekt, die GC kennt es nicht; Labor `e2e-vrrp.sh` 15, 2026-12-21).

*Nachtrag 2026-12-24 (Hardware, zweiter Standort, vier Router):* (1) Nach dem Update fehlte `cfm:dnsui` auf allen
Routern, die Weitergabe scheiterte mit 401 – der Manager verteilt Secrets nur bei neuer Vault-Version, und die war
älter als das Update. Fehlt das Secret (mit Nachbarn) oder der User, legt `router.dns.rsc` einen Platzhalter an und
fordert den Secret-Push einmal an (`sv=0` wie bei SNMP und WLAN, `cfm-XDN003`). (2) Mit `as-string` antwortet
`/rest/execute` erst nach dem Lauf; ein CRS328 mit 20 000 Log-Zeilen brauchte 9 s, `/tool/fetch` brach nach 10 s ab
und `XDQ010` meldete einen Fehler, obwohl die Freischaltung ankam. Die Weitergabe geht jetzt ohne `as-string`: `XDQ011`
zählt angenommene Aufträge, das Ergebnis steht beim Nachbarn (`XDQ008`/`XDQ009`); scheitert dort der Lauf, holt ihn
der Scheduler (1 min) aus dem Log nach. (3) `cfm-XTL009` nennt den Namen der Selbstbedienung statt des Gerätenamens.

**Begründung:** Ein Name mit einer festen Adresse braucht nur einen CNAME beim Anbieter und einen A-Eintrag; jede VIP
ist aus allen freigegebenen Zonen erreichbar. Das Passwort ist ohnehin allen Nutzern der Selbstbedienung bekannt – im
`/ppp/secret` liegt es außerhalb der Dateien (kein Lesen per SFTP) und nur mit `sensitive` lesbar. Die Weitergabe per
REST wirkt sofort und braucht keinen Weg zum Manager; die Router erreichen sich über das MGMT-Netz (`mgmtAccess`).
Laborbefunde (CHR 7.25.2): `subject-alt-name` kommt als Liste (`DNS:a;DNS:b`), die Weitergabe an sich selbst über
REST legte den Eintrag `cfm-dnsfwd` an. Labor: `e2e.sh` Schritt 14n (https), `e2e-vrrp.sh` Schritt 15 (Weitergabe).

##### <a id="dn3.2.2"></a>DN3.2.2 · Anfragen nacheinander, Ablauf ohne Dauerlast

*2026-12-25 · Review für 1.0*

**Befund:** Kamen zwei Freischaltungen gleichzeitig, brach die zweite ab und die Anfrage blieb ohne Antwort. Der
Scheduler startete das Skript jede Minute und durchsuchte das Log, auch ohne offene Freischaltung.

**Entscheidung:** Läufe warten bis zu 60 s aufeinander. Der Scheduler prüft nur, ob eine Freischaltung abgelaufen ist, und
startet das Skript erst dann.

#### <a id="dn3.3"></a>DN3.3 · Eigene DNS-Einträge zentral in `dns.rsc`

*2026-12-07 · Nutzer, TODO 117*

**Entscheidung:** Schlüssel `records` in `dns.rsc`; Einträge auf allen Routern und auf jedem Gerät mit eigenem
DNS-Server (`allow-remote-requests`); Kurzform `"name"="wert"` mit dem Typ aus dem Wert (IPv4 → A, IPv6 → AAAA, sonst
CNAME), Liste für mehrere Werte, lange Form mit `a`/`aaaa`/`cname`/`ttl`/`sub`; Namen und CNAME-Ziele ohne Punkt
bekommen die Domain.

**Verworfen:** eigene Datei `dns-records.rsc` · nur Rolle `router` · alle Geräte · ausführliche Form mit `type` je
Eintrag · Namen immer voll ausgeschrieben · NXDOMAIN-Einträge zum Sperren (Nutzer 2026-12-07: Sperren nur über
`adlists`)

**Begründung:** Anlass: dieselben `/ip/dns/static`-Einträge standen je Router in einer `post.rsc` (erster Standort,
drei Router), eine Ergänzung im cfm-Editor musste dreimal gleich passieren. Ein Ort für alles DNS, Schreibweise wie
`leases.rsc`. Geräte mit DNS-Server statt nur Router, damit ein Käfig mit eigenem Resolver dieselben Namen
beantwortet; „alle Geräte“ hätte auf Switches nur Ballast erzeugt.

**Umsetzung:** Feature-Modul `lib/base.dnsrec.rsc` (DG4.6), Schlüssel `dnsrec:<name>:<typ>:<wert>`, natürlicher
Schlüssel Name/Typ/Wert – ein gleicher Eintrag aus einer `post.rsc` wird übernommen. RouterOS lehnt doppelte Einträge
ab (`entry already exists`, Labor 7.25.2); `$cfmCheck` (`$cfmCheckDnsRec`, `lib/mgr-checkn.rsc`) meldet deshalb Namen
aus `leases.rsc`, dem Inventar oder einer `post.rsc` als Fehler, dazu CNAME neben anderen Einträgen (RFC 1034) und
`0.0.0.0`/`::` (RouterOS: `bad A data`, Labor 2026-12-07 – ein Release damit scheiterte mit Rollback; Sperren über `adlists`).
Ein Gerät, das seinen DNS-Server erst in der `post.rsc` einschaltet, bekommt die Einträge ab dem folgenden Apply.

## <a id="dw"></a>DW · WLAN

### <a id="dw1"></a>DW1 · CAPsMAN, Datapath, Fallback

*DW1.1 · CAPsMAN auf dem Config-Manager mit Standby – abgelöst durch DW1.5 und DW1.6, siehe [Archiv](#dw1.1).*

#### <a id="dw1.2"></a>DW1.2 · Datapath lokal am CAP mit VLAN-Tag

*2026-09-11 · alt D18*

**Entscheidung:** lokal am CAP + VLAN-Tag

**Verworfen:** CAPsMAN-Forwarding

**Umsetzung:** `datapath vlan-id` je SSID. AP-Uplinks nutzen das Profil `trunk-ap`.

#### <a id="dw1.3"></a>DW1.3 · Bridge der WLAN-Radios am CAP

*2026-09-22 · technisch, nicht abgefragt · alt D41*

**Entscheidung:** lokaler Datapath `cfm-cap` mit `bridge=bridge`, Radios und `slaves-datapath` zeigen darauf (Weg der MikroTik-Doku)

**Verworfen:** `datapath.bridge` direkt an jedem Radio (ohne Wirkung auf virtuelle APs) · statische Bridge-Ports mit PVID (verlöre die VLANs je SSID vom CAPsMAN)

**Umsetzung:** Der CAPsMAN überträgt aus seinem Datapath `vlan-id` und `client-isolation`, aber nie `bridge` – die Bridge ist ein Interface des CAP. Ohne lokalen Datapath wurde kein Radio Bridge-Port: Clients authentifizierten sich, bekamen aber kein DHCP. Die Rolle `ap` legt `cfm-cap` ohne `vlan-id` an, das VLAN kommt weiter je SSID vom CAPsMAN; das Radio wird dynamischer Bridge-Port mit dieser PVID. Das `bridge` im Datapath des Managers gilt nur für dessen eigene Radios. `cap` ist als SSID-Schlüssel reserviert (`$cfmCheck`). Gilt für CAPs mit `wifi-qcom`; `wifi-qcom-ac` übernimmt laut Doku kein `vlan-id` vom CAPsMAN ([TODO.md](TODO.md) Punkt 23; die Rolle `ap` und `$cfmCheck` warnen seit 2026-10-04).

#### <a id="dw1.4"></a>DW1.4 · WLAN-Verkehr über das MLD-Interface (Wi-Fi 7)

*2026-09-23 · technisch, nicht abgefragt · alt D44*

**Entscheidung:** lokaler Datapath `cfm-mld` mit `bridge` und dem VLAN der `master`-SSID, per `/interface/wifi/cap mld-datapath`

**Verworfen:** MLO im CAPsMAN abschalten · `mld-static=yes` und eigene Bridge-Ports

**Umsetzung:** Hardware-Befund (hAP be³, `wifi-qcom-be`): Der CAPsMAN fasst die Radios eines Wi-Fi-7-CAP mit gleicher SSID zu einem MLD zusammen; der Verkehr läuft über das MLD, nicht über die Radios. Wie bei DW1.3 überträgt der CAPsMAN dafür weder Bridge noch `vlan-id`: Ohne `mld-datapath` war das MLD kein Bridge-Port (Clients ohne DHCP, Abbruch nach ~20 s), mit dem Datapath `cfm-cap` bekam es PVID 1. Ein `mld-datapath` gilt für alle MLDs des CAP – weitere SSIDs mit MLO bräuchten eine andere Lösung; seit DW2.3 ist MLO standardmäßig aus. Auf Geräten ohne Wi-Fi 7 ist die Einstellung wirkungslos (sie melden sich einmal neu am CAPsMAN an).

#### <a id="dw1.5"></a>DW1.5 · Ort des CAPsMAN: eigene Rolle `capsman`

*2026-09-27 · alt D45*

**Löst ab:** DW1.1 (zusammen mit DW1.6): Der CAPsMAN zieht auf ein Gerät ohne VM- und Host-Abhängigkeit, statt eines passiven Standbys senden die APs bei einem Ausfall lokal weiter.

**Frage:** Wo läuft der CAPsMAN?

**Entscheidung:** Eigene Rolle `capsman` auf genau einem Gerät (kein Standby); die APs erfahren Name und MGMT-IP über das Manifest-Feld `cm`; ohne Gerät mit dieser Rolle bleibt übergangsweise der Primary-Manager CAPsMAN (*seit 1.0 nicht mehr: DW1.5.1*)

**Verworfen:** Rolle `manager` rendert weiter, Ort per Schalter in `wifi.rsc` · passiver Standby auf dem Backup-Manager mit Netwatch-Übernahme (bisher)

**Begründung:** Hardware-Befund: Der Manager lief als VM. Ein Link-Abriss der Netzwerkkarte des Hosts (14 s, Realtek mit `r8169`) trennte alle CAPs rund 2 min vom CAPsMAN; ohne CAPsMAN schalten CAPs ihre Radios ab, die SSID war komplett weg. Der CAPsMAN gehört deshalb auf ein Gerät ohne VM- und Host-Abhängigkeit, der Config-Manager darf in der VM bleiben. Der passive Standby hätte erst nach ~3 min übernommen und eine zweite CA ins Netz gebracht (ein CAP vertraut nur der CA, bei der er sein Zertifikat angefordert hat, TODO 26) – er entfällt zugunsten des lokalen Fallbacks (DW1.6); bei einem längeren Ausfall wird die Rolle verschoben (`$cfmEnroll … role=` bzw. Inventar). Folgen: Die Rolle `ap` setzt `caps-man-addresses`/`-names` aus `cm` und erneuert die CAPsMAN-Zertifikate, wenn sich `cm` seit dem letzten Apply geändert hat (gemerkt im Kommentar des Datapaths `cfm-cap`) oder der CAP an einem CAPsMAN außerhalb von `cm` hängt; `base` schaltet auf allen anderen Geräten den CAPsMAN-Dienst ab. Ein neuer CAPsMAN bleibt aus, bis der Secret-Push die PSK der `master`-SSID gesetzt hat (sonst verteilte er SSIDs, an denen sich niemand anmelden kann); der Push schaltet ihn danach ein, bis dahin senden die APs im Fallback. Die CAPsMAN-Logik steckt in der Gerätebibliothek (`$cfmCapsmanOn`, seit DG4.3 in `lib/lib-wifi.rsc`), weil ein Manager mit älterem Stand noch Manifeste ohne `cm` baut: Ein Gerät entscheidet selbst (`$cfmIsCapsman`), fehlt `cm`, gilt die alte Regel „Rolle `manager` = CAPsMAN“. `$cfmCheck` warnt ohne Rolle `capsman` und lehnt sie mehrfach ab.

##### <a id="dw1.5.1"></a>DW1.5.1 · Kein CAPsMAN ohne die Rolle `capsman`

*2026-12-25 · Nutzer (TODO 73, vor 1.0)*

**Löst ab:** den Übergang aus DW1.5 („ohne Gerät mit dieser Rolle bleibt übergangsweise der Primary-Manager CAPsMAN“).

**Frage:** Der Übergang bestand seit September, mit Warnung `cfm-CHK191`. Vor 1.0 entfernen oder stehen lassen? Nach
1.0.0 dürfte er erst mit 2.0 weg (DG1.6).

**Entscheidung:** Jetzt entfernen. CAPsMAN ist nur noch, wer die Rolle `capsman` hat. Der Manager kann sie zusätzlich haben
(`switch,capsman,manager`).
* `$cfmCheck` lehnt APs oder eigene Radios (`capsmanRadios`) ohne ein Gerät mit der Rolle ab (`cfm-CHK191`, bisher Warnung).
  Ohne beides ist es kein Fehler: Eine Site ohne WLAN braucht die Rolle nicht.
* `$cfmManifests` baut in diesem Zustand keine Manifeste (`cfm-MGR073`), die Geräte behalten ihre bisherigen. Grund: Der
  Manager arbeitet nach dem Hochladen sofort mit dem neuen Code (DM1.4). Das nächste Manifest hätte ein leeres `cm`, der
  Primary schaltete seinen CAPsMAN ab, und das WLAN fiele in den lokalen Betrieb, noch vor dem ersten Release.
* `lib/lib-wifi.rsc` und die Module `capsman.*` gehen nur noch an Geräte mit WLAN-Rolle. Ein Manager ohne sie spart rund
  30 KB.
* Vorlage, `new-site.py` und Wizard geben die Rolle bei APs dem Manager, wenn kein anderes Gerät sie hat. `wizard.json`
  behält die Planung, wie sie eingegeben wurde.

**Verworfen:** stehen lassen bis 2.0 (Empfehlung von Claude, weil das Labor keine Radios hat; der Nutzer will 1.0 ohne
Altlasten, und die Vorlage baute noch darauf auf) · `upload-seed.sh` bricht vorher ab (die Sperre in `$cfmManifests` deckt auch
ein später geändertes Inventar ab).

#### <a id="dw1.6"></a>DW1.6 · Lokaler Fallback der APs

*2026-09-27 · alt D46*

**Frage:** Verhalten der APs, wenn der CAPsMAN weg ist

**Entscheidung:** Lokaler Fallback: Jedes Radio trägt eine lokale Kopie der `master`-SSID (`configuration.manager=capsman-or-local`, Master-Konfiguration `cfm-l<Band>`, Kanal = Pin aus `radios` oder Pool; Profile, PPSK und PSK wie beim CAPsMAN)

**Verworfen:** nur ein Standby-CAPsMAN · nur die Ursache des Abrisses beheben

**Begründung:** Hardware-Test (cAP ax, 7.24.4): Abriss per Bridge-Filter auf die MAC des CAPsMAN; nach 6 s „no connection to CAPsMAN, managed locally“, nach 8–9 s sendet der AP mit der lokalen Kopie weiter; Rückkehr ~20 s nach dem Ende, danach ~10 s Neuprovisionierung. Die MikroTik-Doku beschreibt `capsman-or-local` anders („wenn `/interface/wifi/cap` nicht aktiv ist“), verlässlich ist hier nur der Test. Im Fallback ruht FT zwischen den APs (jeder AP ist allein). Datapath des Radios = Datapath der `master`-SSID (Bridge + VLAN): dieselbe `vlan-id` schickt auch der CAPsMAN, sie gilt damit in beiden Betriebsarten. Radios ohne Band in `wifi.rsc` (6 GHz) bleiben reine CAPs. Wi-Fi 7 (hAP be³, 7.25beta5): Ab Werk hängen die Radios am statischen, abgeschalteten MLD `mld1`; im Fallback meldeten sie „mld-interface not enabled“ und blieben aus. Die Rolle löst sie davon (`mld-interface` leer, bei jedem Apply, sobald das Gerät ein statisches MLD hat) – lokal senden sie dann nach ~4–7 s als getrennte APs ohne MLO; im CAPsMAN-Betrieb baut der CAPsMAN sein MLD weiter dynamisch auf (geprüft). Fehlt die PSK in einem neu angelegten Profil, fordert die Rolle einen Secret-Push an (`sv=0` am Geräteschlüssel, der Agent meldet es gleich nach dem Apply). Weitere SSIDs im Fallback: DW1.12 (früher DW1.8; standardmäßig aus). Offen bleibt der Client-Test im Fallback ([TODO.md](TODO.md) Punkt 40a).

#### <a id="dw1.7"></a>DW1.7 · Eigene Radios des CAPsMAN-Geräts

*2026-10-01 · alt D53*

**Entscheidung:** Über den eigenen CAPsMAN provisionieren (`/interface/wifi/radio/provision [find where local]`), Schalter `capsmanRadios="yes"` im Hostfile des CAPsMAN, Standard aus. Neu provisioniert wird nur, wenn sich WLAN-Daten oder Provisioning-Regeln geändert haben (Signatur in `<cfm>/wifi-local.txt`); Schalter aus: cfm-Regeln kurz abschalten, neu provisionieren (Radios unkonfiguriert), Regeln wieder an

**Verworfen:** lokale Profile per Rolle (Master-SSID + virtuelle APs direkt am Radio)

**Begründung:** Laut MikroTik-Doku kann ein CAPsMAN seine eigenen Interfaces nicht mit `configuration.manager=capsman` verwalten; dokumentiert sind „dieselben Profile von Hand setzen“ und „über `/interface/wifi/radio` provisionieren“. Der zweite Weg ergibt dieselben Regeln, Kanal-Pins, Namen und virtuellen APs wie bei den CAPs und braucht wenig Code; FT im selben CAPsMAN-Verbund ist so am wahrscheinlichsten. Der zentrale Datapath trägt `bridge=bridge` schon (die CAPs ignorieren ihn, DW1.3). Auf Hardware seit 2026-10-03 an (hAP be³, drei Radios, Interface-Namen `<Name>-<Band>g` wie bei den CAPs, Scan darüber, TODO 46). Client-Test und FT zu den CAPs bestanden (an einem Standort, 2026-10-22, CRS418 mit zwei eingebauten Radios): Bridge-Port `cm1-5g` mit PVID 200, Bridge-Host-Tabelle lernt die Client-MAC mit VID 200, DHCP-Lease unverändert über den Server des VLANs – derselbe Datapath wie bei den CAPs. Roaming per Log beidseitig bestätigt (`cm1-5g → ap1-5g`, `ap1-5g → cm1-5g`, je `ft-wpa3-psk`). *Nachtrag 2026-10-22:* Ein Neustart des CAPsMAN-Geräts selbst provisioniert seine eigenen Radios automatisch neu, ohne den cfm-Agent – RouterOS tut das von sich aus (`wireless,info provision local radio …` im Log, Sekunden nach dem Boot, vor der ersten SSH-Verbindung des Agents); die Signaturdatei `wifi-local.txt` bleibt dabei unverändert, der Apply war nicht beteiligt. Beim Neustart verhalten sich die eigenen Radios also wie echte CAPs (automatische Wiederherstellung ohne Zutun des Frameworks); der verbleibende Unterschied ist der fehlende laufende CAPsMAN-Kontrollkanal (kein `operated by CAP` in `/interface/wifi/print`) – eine **Konfigurationsänderung** provisioniert die eigenen Radios nur über den nächsten cfm-Apply neu (Signaturvergleich), nicht über einen Push vom CAPsMAN wie bei einem CAP.

##### <a id="dw1.7.1"></a>DW1.7.1 · Wi-Fi-7-CAPsMAN: eigene Radios von `mld1` lösen

*2026-10-03 · technisch, nicht abgefragt*

Ab Werk hängen die Radios des hAP be³ am statischen, abgeschalteten MLD `mld1`; ohne MLO blieben sie nach dem Provisionieren aus. Wie die Rolle `ap` (DW1.6) löst `$cfmCapsmanOn` sie davon, bevor sie die eigenen Radios provisioniert.

#### <a id="dw1.8"></a>DW1.8 · Gast/IoT im lokalen Fallback

*2026-10-01 · alt D54*

**Entscheidung:** `fallback="yes"` an einer weiteren SSID in `wifi.rsc` schaltet auf den APs `slaves-static=yes` ein; die Rolle `ap` hängt den statischen virtuellen APs, die der CAPsMAN angelegt hat, eine lokale Kopie ihrer SSID an (`capsman-or-local`, Konfiguration `cfm-<SSID>` bzw. `cfm-<SSID>-<Band>g`, Datapath der SSID mit Bridge + VLAN). Die SSID eines virtuellen AP liest sie aus seiner Konfiguration bzw. dem Monitor

**Verworfen:** eigene statische virtuelle APs, die nur im Fallback laufen (Umschalten per Netwatch)

**Begründung:** Wie bei der Master-SSID (DW1.6), wenig Code. Ob RouterOS statische virtuelle APs im Fallback weitersenden lässt, zeigt nur der Test vor Ort. Bei ausgeschaltetem Schalter bleiben schon angelegte statische virtuelle APs stehen (der CAPsMAN legt sie beim Verbinden ohnehin neu an).

**Status:** ergänzt durch DW1.8.1 (2026-11-04): SSID der CAP-Slaves aus `about`, zweiter Apply vom Agent. **Ersetzt
durch DW1.12 (2026-11-16):** RouterOS nimmt die Slaves des CAPsMAN im Fallback außer Betrieb, auch mit `slaves-static`
und lokaler Konfiguration daran (Hardware 2026-11-16) – genau die hier verworfene Variante trägt.

##### <a id="dw1.8.1"></a>DW1.8.1 · Zweiter Apply nach `slaves-static` kommt vom Agent

*2026-11-04 · Nachtrag, Hardware-Test*

**Frage:** Wer sorgt für den zweiten Apply, den die Fallback-Kopie braucht? Bisher von Hand (`$cfmPush host=<AP> force=yes`).

**Entscheidung:** Stellt die Rolle `ap` `slaves-static` um, legt der Agent nach dem Apply den Scheduler `cfm-apfollow` an
(alle 30 s, höchstens 20 Versuche): Ist der CAP wieder mit einem CAPsMAN verbunden, wartet er 20 s (der CAPsMAN legt die
virtuellen APs neu an) und startet einen erzwungenen Apply, dann entfernt er sich. Die SSID eines virtuellen AP liest die
Rolle zusätzlich aus `monitor`→`about` („mode: AP, SSID: …“): Konfiguration und Monitor liefern sie am CAP nicht
(Hardware 7.25); bleibt sie unerkennbar, warnt der Lauf.

**Verworfen:** zweiter Apply vom Manager aus (der weiß nicht, wann der CAP wieder verbunden ist) · zweiter Apply
sofort im selben Lauf (die Interfaces entstehen erst nach dem Neuverbinden)

**Begründung:** Am 2026-11-04 hing ohne den zweiten Apply weder die Fallback-Kopie an noch stimmte `cfm-iso` (DP3.1.1).
Rückbau: Scheduler-Anlage im Agent entfernen, dann gilt wieder der Push von Hand. *Seit DW1.12 (2026-11-16) stößt
`cfm-apfollow` nur noch nach dem Abschalten von `slaves-static` den zweiten Apply an (er räumt die übrig gebliebenen
statischen virtuellen APs ab); die SSID aus `about` braucht die Rolle nicht mehr.*

#### <a id="dw1.9"></a>DW1.9 · `slaves-static` nur bei Bedarf setzen

*2026-10-04 · technisch, nicht abgefragt*

`slaves-static` setzt die Rolle `ap` nur noch, wenn ein `fallback` es verlangt (DW1.8) oder der Wert schon an ist (TODO 40): Jedes Setzen unter `/interface/wifi/cap` trennt den CAP kurz vom CAPsMAN. *Seit DW1.12 setzt sie es nur noch ab (einmal, wenn es an ist).*

#### <a id="dw1.10"></a>DW1.10 · Warnung bei `wifi-qcom-ac`

*2026-10-04 · technisch, nicht abgefragt*

Die Rolle `ap` und `$cfmCheck` warnen bei CAPs mit `wifi-qcom-ac`: Das Paket übernimmt laut Doku kein `vlan-id` vom CAPsMAN (TODO 23, DW1.3).

#### <a id="dw1.11"></a>DW1.11 · Neue Master-SSID: Secret-Push nachfassen

*2026-10-29 · alt D98*

**Frage:** Neue Master-SSID: CAPsMAN bis zum Secret-Push aus (Befund 2026-10-28: drei neue SSIDs, Passphrasen vorher im Vault; erst der Apply legt die Profile an, `$cfmPskMissing` schaltet den CAPsMAN aus und meldet SV 0, der Push kam erst mit dem nächsten Manager-Tick – bis 10 min ohne WLAN; danach fehlten den eigenen Radios die übrigen SSIDs bis zum nächsten Apply)

**Entscheidung:** Nachfassen nach dem Push: `$cfmPush` trägt angestoßene CAPsMAN-Geräte in `meta/follow.dat` ein, der Scheduler `cfm-mgr-follow` holt alle 30 s ihren Status ab (höchstens 10 min); meldet einer einen Lauf seit dem Push mit veraltetem SV, folgt der Secret-Push sofort. Schaltet der Push den CAPsMAN von aus auf an und hat er eigene Radios, stößt er dort einen erzwungenen Apply an (Nutzer)

**Verworfen:** Profile vorab anlegen: der Secret-Push legt fehlende Security-Profile samt Passphrase vor dem Anstoßen an (kein Ausfall, aber die Profile je Band müsste der Manager selbst herleiten) · beides

**Begründung:** Der Ausfall schrumpft auf die Dauer des Applys plus höchstens 30 s. Nur CAPsMAN-Geräte: Nur dort führt eine fehlende Passphrase zum Ausfall (die APs brauchen sie nur für den lokalen Fallback), und je Gerät kostet das Abholen gut 1 s. `seen` im Status (Start des Laufs, der ihn schrieb) muss nach dem Push liegen – sonst zählte ein alter Status; bei falsch gehender Uhr des Geräts übernimmt nach 10 min wieder der allgemeine Tick. Der Scheduler läuft nicht, während der allgemeine Tick arbeitet (`cfmTickBusy`), und entfernt sich, sobald nichts mehr offen ist (`cfm-sys:follow`, kein GC). Der erzwungene Apply startet erst nach dem neuen SV im Gerät, sonst meldete er noch den alten. Labor: `e2e.sh` Schritt 14 (neues 6-GHz-Profil ohne Passphrase, der Tick per `cfmSpTry` gesperrt); die eigenen Radios gibt es im CHR nicht

#### <a id="dw1.12"></a>DW1.12 · Weitere SSIDs im Fallback über eigene lokale virtuelle APs

*2026-11-16 · Nutzer (TODO 84, 85; ersetzt DW1.8, DW1.8.1, DW1.9)*

**Frage:** Wie senden Gast/IoT im lokalen Fallback, nachdem RouterOS die Slaves des CAPsMAN dort außer Betrieb nimmt
(Hardware 2026-11-16: nach 60 s ohne CAPsMAN nur noch die Master-Interfaces aktiv, auch mit `slaves-static` und lokaler
Konfiguration an den Slaves)?

**Entscheidung:** `fallback="yes"` an einer SSID → je Radio mit lokaler Konfiguration, dessen Band die SSID trägt, ein
eigener lokaler virtueller AP `fb-<key>-<Radio>` (Kommentar `cfm:wfb:…`, `master-interface` = Radio, Konfiguration
`cfm-<key>` bzw. `cfm-<key>-<Band>g`, `configuration.manager=local`), **dauerhaft angelegt, normal aus**. Das Skript
`cfm-fallback` (Rumpf `lib/ap.fbwatch.rsc`, Feature-Modul der Rolle `ap`, Scheduler alle **10 s**) liest
`/interface/wifi/cap` → `current-caps-man-identity`: zweimal hintereinander leer (~20 s) → die lokalen virtuellen APs
an; wieder verbunden → sofort aus. Log nur beim Wechsel; der Apply rührt den Schaltzustand nicht an. **`slaves-static`
schaltet cfm ab** (einmal, trennt den CAP kurz; der zweite Apply über `cfm-apfollow` räumt danach auf). **Aufräumen
(TODO 85):** Ist `slaves-static` aus, entfernt die Rolle statische virtuelle APs mit `master-interface`, deren Kommentar
nicht mit `cfm` beginnt (Reste aus `slaves-static`; nicht im Apply, der es abschaltet, nicht auf dem CAPsMAN-Gerät;
Probelauf nennt sie). **Isolierte VLANs:** Dasselbe Skript trägt zwei Takte nach dem Wiederverbinden (und nach dem
Start) die WLAN-Interfaces isolierter VLANs in `cfm-iso` nach und entfernt Verweise auf verschwundene – an jedem AP mit
isolierten VLANs, auch ohne `fallback` (der CAP legt seine virtuellen APs bei jedem Verbinden neu an, bisher griff das
erst mit dem nächsten Agent-Lauf, bis zu 15 min). **Kanal im Fallback:** unverändert der Pool bzw. Pin (DW1.6) – liegt
er im DFS-Bereich, ist 5 GHz im Fallback mindestens 60 s still (CAC), hingenommen. Alles Nutzer

**Verworfen:** Netwatch auf die IP des CAPsMAN (merkt nicht, ob CAPWAP läuft) · Takt 5 s · lokale virtuelle APs erst im
Fallback anlegen und danach löschen (Objekte außerhalb des Apply, Reste nach einem Absturz) – Rückfall, falls der
Hardware-Test zeigt, dass ein lokaler virtueller AP an einem vom CAPsMAN betriebenen Radio stört · `slaves-static`
behalten · lokaler Pool ohne DFS bzw. zuletzt genutzter Kanal · nur melden statt löschen (85) · nur deaktivierte löschen

**Begründung:** Die Master-SSID überlebt den Fallback über die lokale Konfiguration der Radios (DW1.6, bestanden
2026-11-16); ein lokaler virtueller AP am selben Radio ist der naheliegende Weg für weitere SSIDs. 20 s liegen knapp
hinter dem Umschalten der Master-SSID (~10 s) und überbrücken kurze Aussetzer beim Neuverbinden. Ohne `slaves-static`
entfallen die neuen Interface-Namen bei jedem Neuprovisionieren, die liegen gebliebenen alten (fünf an einem AP nach drei
Durchläufen) und die Lücke in `cfm-iso` bis zum zweiten Apply. Der Schalter einer SSID (`switch`, DW4.1) lebt auf dem
CAPsMAN – im Fallback sendet eine schaltbare SSID mit `fallback` unabhängig davon (`$cfmCheck` warnt). Labor: `e2e.sh`
Schritt 14c (Übergang `slaves-static`, Skript, `cfm-iso` nach dem Verbinden; CHR hat keine Radios). **Offen auf
Hardware:** ob RouterOS den lokalen virtuellen AP am vom CAPsMAN betriebenen Radio duldet (aus) und im Fallback sendet
(an), Zeit bis zur Gast-SSID, Rückkehr, Aufräumen der Reste, MAC-Adresse der lokalen virtuellen APs.

*Nachtrag 2026-12-25:* Der Umstieg von `slaves-static` ist mit 0.9.2 abgeschlossen (DG1.10). Umschalten, zweiter Apply
über `cfm-apfollow` und das Aufräumen der Reste sind entfernt.

### <a id="dw2"></a>DW2 · Sicherheit und Clients


##### <a id="dw1.12.1"></a>DW1.12.1 · Eigene Objekte unter `/interface/wifi` nur mit `cfm:wfb:`

*2026-11-17 · technisch, nicht abgefragt (Hardware-Befund vor dem ersten Rollout)*

RouterOS zeigt unter `/interface/wifi` an jedem Interface ohne eigenen Kommentar den des Datapaths (`cfm:wdp…`). Der
Index des Menüs (für das Abräumen der `fb-…`) hätte Radios und Slaves als cfm-Objekte gesehen: Doppelte Schlüssel
entfernt er sofort (wifi2, Slaves), den Rest hätte der Abgleich entfernen wollen (Probelauf an einem Standort:
`entfernt: /interface/wifi wdp-cap`, `wdp:guest`, `wdp:main`). Und das Aufräumen der Reste aus `slaves-static` hätte
nichts gefunden. **Entscheidung:** `cfmIdxPat` (lib.rsc) – im Menü `/interface/wifi` zählen nur Kommentare
`^cfm:wfb:`; das Aufräumen der Reste behandelt `cfm:wdp…` wie „kein Kommentar“. Im Labor nicht nachstellbar (CHR ohne
WLAN-Interfaces); Prüfung auf Hardware: Plan `add=4;rem=0;set=2` statt `rem=3`.

##### <a id="dw1.12.2"></a>DW1.12.2 · `cfm-fallback` gleicht `cfm-iso` in jedem Takt ab

*2026-11-18 · technisch, nicht abgefragt (Hardware-Befund beim ersten Rollout)*

`cfm-fallback` trug isolierte WLAN-Interfaces nur einmal nach, zwei Takte nach dem Wiederverbinden. Den virtuellen AP
am DFS-Radio legt der CAP aber erst nach der CAC an (≥ 60 s); er stand bis zum nächsten Agent-Lauf (bis 15 min) ohne
`cfm-iso`, Gäste daran waren untereinander nicht isoliert (Hardware 2026-11-18, zweimal). Ebenso die lokalen `fb-…`:
Sie bekommen ihren Bridge-Port erst beim Einschalten im Fallback, wo `cfm-fallback` gar nicht abglich.
**Entscheidung:** Abgleich in jedem Takt (10 s), verbunden wie im Fallback: dynamische Bridge-Ports isolierter VLANs
nachtragen, Verweise auf verschwundene Interfaces entfernen. Zwei kurze Listen je Takt; Log nur bei einer Änderung,
ein Fehler einmal. **Verworfen:** mehrere Takte nach dem Verbinden (Dauer der CAC hängt vom Kanal ab, Radar
verlängert sie); `interface-list` im Datapath (der CAPsMAN gibt sie nicht an die CAPs weiter, DP3.1.1).

#### <a id="dw2.1"></a>DW2.1 · WPA2/WPA3 mit FT und 802.11k/v

*2026-09-11 · alt D19*

**Thema:** WLAN-Sicherheit

**Entscheidung:** WPA2/WPA3 + FT + k/v

**Verworfen:** WPA3-only · WPA2-only

**Umsetzung:** `wpa2-psk,wpa3-psk`, `ft=yes ft-over-ds=yes`, Steering `rrm=yes wnm=yes`. IoT-Override: WPA2, FT aus.

#### <a id="dw2.2"></a>DW2.2 · WLAN-Ausbau: PPSK, Kanalwahl, vorerst kein Enterprise

*2026-09-13 · alt D32*

**Optionen (gewählt fett):** Enterprise: externer RADIUS · User Manager auf dem Manager · **vorerst kein Enterprise**; PPSK: **Multi-Passphrase-Gruppen** · Access-List je MAC; Kanäle: **RouterOS-Auswahl + Bericht** · zentrale Planung in cfm · nur RouterOS-Auswahl

**Umsetzung:** `wifi.rsc` → `ppsk`: je SSID Einträge mit `vlan` (optional `isolation`, `expires`). Die Rolle `manager` legt `/interface/wifi/security/multi-passphrase`-Einträge (Gruppe = Security-Profil) mit Zufallswert an, die echte Passphrase kommt per Secret-Push aus dem Vault (`ppsk.<ssid>.<name>`) und steht nie in Daten, Log oder Probelauf. `$cfmCheck` verlangt WPA2-PSK (RouterOS: kein Multi-Passphrase mit WPA3) und warnt, wenn das VLAN nicht auf den AP-Uplinks (`trunk-ap`) liegt. Kanäle: `reselect` (nächtliche Neuwahl) und je Band `skipDfs`; APs melden ihre Kanäle, `$cfmChannels` warnt bei gleichem Kanal an einem Switch (Näherung für „benachbart“). Kanalplan per Scan: DW3.2/DW3.3; andere Funknetze im 2,4-GHz-Band: DW3.5. Enterprise steht in [TODO.md](TODO.md) Punkt 16.

**Status:** ergänzt durch DW2.2.1 (2026-11-04): normale Passphrase als Gruppeneintrag, `ppskOnly`, Setzen nur bei Abweichung.

##### <a id="dw2.2.1"></a>DW2.2.1 · Normale Passphrase bei PPSK als Gruppeneintrag, `ppskOnly`

*2026-11-04 · Nachtrag, Hardware-Test*

**Frage:** Mit `multi-passphrase-group` am Profil nimmt RouterOS dessen `passphrase` nicht mehr an (Hardware 7.25,
[Eigenheiten](ROUTEROS-QUIRKS.md)) – Clients mit der normalen Passphrase der SSID kamen nicht mehr hinein.
Soll es SSIDs geben, die nur PPSK-Passphrasen annehmen?

**Optionen (gewählt fett):** immer mitführen · **mitführen, abschaltbar per `"ppskOnly"="yes"` an der SSID**

**Entscheidung:** Jede SSID mit `ppsk` bekommt einen Gruppeneintrag `cfm:mpp:<ssid>` ohne `vlan-id` (VLAN der SSID,
Isolation wie die SSID) mit ihrer normalen Passphrase – auf dem CAPsMAN und im lokalen Fallback der APs. Die Rolle legt
ihn mit dem Wert des Profils an und gleicht ihn bei Abweichung an, der Secret-Push setzt ihn mit `psk.<ssid>`.
`"ppskOnly"="yes"`: kein solcher Eintrag, `$cfmCheck` verlangt dann kein `psk.<ssid>`, aber mindestens einen
`ppsk`-Eintrag; nicht an der Master-SSID (der CAPsMAN schaltet sich ohne ihre Passphrase ab, DW1.5).
Secret-Push und Rolle setzen Passphrasen und Schlüssel nur bei Abweichung (WLAN-Profile, PPSK-Einträge, SNMP,
WireGuard; Benutzerpasswörter lassen sich nicht lesen): Jede Änderung eines PPSK-Eintrags trennt dessen Clients.

**Begründung:** So verhält sich eine SSID mit PPSK wie erwartet (normale Passphrase → VLAN der SSID); der Handtest
am 2026-11-04 bestätigte den Eintrag ohne VLAN. Rückbau: Eintrag und Schlüssel entfernen, dann gilt wieder nur PPSK.

##### <a id="dw2.2.2"></a>DW2.2.2 · Länge der Passphrasen prüfen

*2026-12-27 · Nutzer (TODO 49), für 1.0.1*

**Frage:** RouterOS 7.26 erzwingt für WPA2-PSK 8 bis 63 Zeichen. `$cfmCheck` sah bisher nur, ob eine Passphrase im Vault fehlt.
Warnung oder Fehler?

**Entscheidung:** Fehler nur, wo RouterOS heute schon ablehnt: an SSIDs mit PPSK außerhalb von 8 bis 64 Zeichen (`cfm-CHW091`),
für die PPSK-Einträge und für die normale Passphrase der SSID, die dort auch ein Eintrag ist (DW2.2.1). Der Secret-Push oder
der Apply am CAPsMAN scheiterte sonst. Sonst Warnung (`cfm-CHW090`), wenn eines der Bänder WPA2 anbietet. Nichts bei reinem
WPA3, dafür gilt die Regel nicht. Die Meldung nennt den Schlüssel im Vault, nie den Wert oder seine Länge.

**Begründung:** Ein Fehler für alle hielte nach einem Pflege-Release Releases an, die heute durchgehen (DG1.6). Am Profil
nimmt auch 7.26rc4 jede Länge an ([Eigenheiten](ROUTEROS-QUIRKS.md)), was dann am Radio passiert, ist offen. Mit 7.26 stable
nachsehen und die Schwere neu bewerten.

**Verworfen:** Prüfung in `$cfmSecret` (kennt die SSID und ihre Sicherheit nicht).

#### <a id="dw2.3"></a>DW2.3 · Wi-Fi 7 (MLO) und 6 GHz

*2026-09-27 · alt D48*

**Status:** ergänzt durch DW2.3.1 (2026-11-20): MLO je SSID (`multi-link-mode` je Regel `disabled`/`master`/`all`); das
globale `mlo` bleibt der Standard.

**Entscheidung:** MLO standardmäßig aus (`mlo` in `wifi.rsc` → `multi-link-mode` jeder Provisioning-Regel, nur gesetzt, wenn RouterOS den Parameter kennt); 6 GHz mit derselben SSID, Security je Band im Kanal-Eintrag (`sec`/`ft`/`ftOverDs`/`pmf`, eigenes Profil `cfm-<SSID>-<Band>g`, gleiche Passphrase per Secret-Push); `$cfmCheck` verlangt auf 6 GHz WPA3 mit PMF `required`

**Verworfen:** MLO an und FT aus · MLO nur in einer eigenen Wi-Fi-7-SSID · eigene SSID für 6 GHz · 6 GHz aus

**Begründung:** Hardware-Befund (hAP be³, RouterOS 7.24.4/7.25beta5): Als MLD bietet der AP kein FT an (RouterOS: „MLO does not support Fast Transition“). Ein Handy im FT-Verbund der übrigen APs meldete sich einen Tag lang nie am be³ an, auch direkt daneben; ein zweites Gerät flog nach 9 s wieder raus. Dazu gibt es nur ein `mld-datapath` je CAP (VLAN der `master`-SSID): Weitere SSIDs wie Gast/IoT landeten per MLO dort, also im falschen VLAN. Ohne MLO verhält sich der be³ wie die ax-APs. 6 GHz erlaubt keinen WPA2-Übergang; dieselbe SSID mit WPA3 auf 6 GHz hält die Clients in einem Netz (übliche Praxis bei Heimroutern), ältere Geräte bleiben auf 2,4/5 GHz. Die Master-SSID sendet auf allen Bändern aus `channels`, weitere SSIDs laut `bands`.

##### <a id="dw2.3.1"></a>DW2.3.1 · MLO je SSID

*2026-11-20 · Nutzer (TODO 48, 96)*

**Status:** teilweise geändert durch DW2.3.2 (2026-11-29): Mit `capsmanRadios` bekommen die eigenen Radios des CAPsMAN
eigene Regeln ohne MLO; die Radios werden immer vom statischen MLD gelöst. Hardware 2026-11-29: MLO an den eigenen
Radios des CAPsMAN abgebrochen (TODO 48), an CAPs noch ungetestet.

**Frage:** RouterOS 7.25 bringt FT für MLD-Geräte. MLO soll sich testen lassen, ohne dass Gast/IoT ins VLAN der
Master-SSID rutschen (ein `mld-datapath` je CAP).

**Optionen (gewählt fett):** **je SSID `"mlo"="enabled"|"disabled"` im `ssids`-Eintrag, das globale `mlo` als
Standard** · das globale `mlo` gilt nur noch für die Master-SSID

**Entscheidung:** `$cfmMloOf` ermittelt je SSID, ob MLO an ist (eigener Wert, sonst global: Master bei
`master`/`all`/`auto`, weitere SSIDs bei `all`/`auto`); `$cfmMloMode` setzt je Provisioning-Regel `multi-link-mode`:
`disabled`, `master` (nur die Master-SSID ins MLD – RouterOS-Wert, Doku: „only the master interface is added as an
affiliated MLD link“) oder `all`/`auto` (alle SSIDs der Regel). `$cfmCheck`: Fehler bei MLO an einer weiteren SSID ohne
die Master-SSID, in einem anderen VLAN als die Master-SSID, oder wenn auf einem Band nur einige weitere SSIDs MLO haben
(RouterOS kann je Regel nur Master oder alle); Hinweis, sobald MLO an ist. Der CAPsMAN löst die statischen MLDs seiner
eigenen Radios nur, wenn die Master-SSID kein MLO hat (seit DW2.3.2 immer).

**Verworfen:** MLO je SSID und Band (RouterOS kennt es nicht je Slave) · ein `mld-datapath` je SSID (gibt es nicht).

**Begründung:** Der Test braucht nur MLO an der Master-SSID; RouterOS bietet dafür `master`. Das alte globale `mlo`
bleibt gültig, eine Site ohne Änderung verhält sich wie vorher. Hardware-Test (Handy mit Wi-Fi 7, im Haus und am
Rand, ohne und mit MLO hintereinander) steht aus.

##### <a id="dw2.3.2"></a>DW2.3.2 · MLO-Schutz: eigene Radios des CAPsMAN ohne MLO

*2026-11-29 · Nutzer, Hardware-Befund am zweiten Standort (TODO 48)*

**Frage:** Mit `multi-link-mode=master` legte der CAPsMAN (hAP be³, `capsmanRadios`) seine eigenen Radios an das
statische, abgeschaltete Werks-MLD `mld1`; alle drei blieben aus. Für eigene Radios gibt es kein `mld-datapath`, und
`mld1` hat keine Eigenschaft `datapath`. Ziel des Nutzers bleibt MLO an allen MLO-fähigen APs.

**Optionen (gewählt fett):** **bis zur Lösung: eigene Regeln für den CAPsMAN ohne MLO** · MLO nur abraten (Doku) ·
`mld1` gleich einschalten und als Bridge-Port anlegen (auf Hardware noch nicht erprobt)

**Entscheidung:** Hat eine SSID MLO und das Hostfile des CAPsMAN `capsmanRadios="yes"`, bekommt der CAPsMAN in
`$cfmWifiRender` eigene Regeln (`^<Identity>$`, wie bei `radios`) mit `multi-link-mode=disabled`; die übrigen APs
behalten MLO. Der Apply löst die eigenen Radios jetzt immer vom statischen MLD (`mld-interface` leer), nicht mehr nur
ohne MLO. `$cfmCheck` nennt das im MLO-Hinweis.

**Begründung:** Ein Ausfall aller eigenen Radios ist schlimmer als ein CAPsMAN ohne MLO. Der Schutz ist eine
Zwischenlösung: Lässt sich `mld1` von Hand als Bridge-Port mit der PVID der Master-SSID einschalten, baut das
Framework das nach und der Schutz entfällt.

*Nachtrag 2026-12-04 (Versuch am Standort, Nutzer):* `mld1` von Hand eingeschaltet und als Bridge-Port mit der PVID der Master-SSID,
Regeln des CAPsMAN auf `master`: Die eigenen Radios laufen jetzt im MLD (`mld-link-id` 0/1/2), ein Wi-Fi-7-Handy
wechselt per FT hinein, auch mit zwei Links. **Zum Client kommen aber keine Daten:** Die Bridge lernt seine MAC an
`mld1`, DHCP gibt die Adresse nach 4–5 s wieder frei, dann „connection lost“ bei −39 dBm; auch mit `mld1` als
ungetaggtem Mitglied dieses VLANs nicht anders. Beim Zurückstellen der Regeln löschte RouterOS `mld1`. Der Schutz
bleibt. Weiter (TODO 48): zuerst MLO an einem CAP (mit `mld-datapath`) prüfen; geht es dort, ist der Umzug der
CAPsMAN-Rolle auf ein Gerät ohne eigene Radios (Admin-Guide 9.9) der Weg zu MLO an allen Wi-Fi-7-APs. Labor: `e2e.sh` (Render mit
`capsmanRadios` und MLO: eigene Regeln `disabled`, übrige `master`), Probe mit Standortdaten.

#### <a id="dw2.4"></a>DW2.4 · Steering für Clients an schwachen APs

*2026-10-01 · alt D55*

**Status:** teilweise geändert durch DW2.5 (2026-10-23): Der Kick trennt Clients mit FT nicht, die access-list kennt über Interface-Listen doch ein Band – Trennschwelle je Band im steer-Eintrag (`drop`/`join`/`hold`).

**Frage:** Clients, die an einem schwachen AP kleben (TODO 39)

**Entscheidung:** Steering je Band in `wifi.rsc` (`steer`={Band={threshold;after;kick;count;period}}) → Profil `cfm-steer-<Band>g`: Liegt ein Client länger als `after` unter `threshold`, schickt der AP unaufgefordert BSS-Transition-Requests (802.11v, ab RouterOS 7.21) mit den Nachbar-APs; `kick` trennt ihn danach (leer = nie). Dazu optional `minSignal` (dBm, alle Bänder) als access-list für die Anmeldung. Alles standardmäßig aus, Schwellen vor Ort ermitteln

**Verworfen:** nur access-list (`signal-range` + `allow-signal-out-of-range`)

**Begründung:** Der Client bekommt erst Nachbarn vorgeschlagen und wird nur getrennt, wenn er bleibt – näher an „nur trennen, wenn ein besserer AP da ist“. Ob ein anderer AP den Client besser hört, prüft RouterOS nicht (die APs tauschen keine Client-Pegel aus). Eine Anmeldeschwelle je Band geht nicht: Die access-list kennt kein Band, nur Interfaces, und die der CAPs entstehen dynamisch. Für weitere SSIDs legt die Rolle bei Steering je Band eigene Konfigurationen `cfm-<SSID>-<Band>g` an (Security bleibt `cfm-<SSID>`, sofern das Band keine eigene hat). Auf Hardware seit 2026-10-17 an einem Standort (5 und 6 GHz, mit `kick`).

**Nachtrag 2026-11-08** (*Test an einem Standort, Entscheidung des Nutzers*): Ein Tag mit WPA3-only und Steering nur per 802.11v, also ohne `kick`, `join`/`drop` und `minSignal`, zeigt: Die Vorschläge allein reichen nicht. Auf 6 GHz gingen sie nachweislich hinaus (mit `count=15` meldet das Log `all 15 transition requests sent`, mit `unlimited` nur `0 …`, siehe ROUTEROS-QUIRKS). Zwei Clients blieben trotzdem bei −78 bzw. über 10 h bei −84 am AP. Ohne Anmeldeschwelle meldeten sich Clients bei −80…−87 an, auf 5/6 GHz auch an einem AP zwei Stockwerke tiefer. Am Rand der Abdeckung (2,4 GHz) war ein Client bei −77…−85 noch angemeldet, aber praktisch ohne Verkehr, und klebte am fernen AP. Folge: Anmelde- und Trennschwelle (DW2.5) bleiben nötig; `count` als Zahl statt `unlimited`, damit das Log die Vorschläge zählt. 802.11b für mehr Reichweite am Rand gibt es mit wifi-qcom nicht (kein `2ghz-b`). Offen: Auf 2,4 GHz kam während des Rundgangs kein einziger Vorschlag, obwohl der Client 25 s unter der Schwelle lag.

#### <a id="dw2.5"></a>DW2.5 · Trennschwelle je Band, auch für Clients mit FT

*2026-10-23 · alt D92*

**Nachtrag 2026-11-20** (*Hardware 19.11., TODO 96*): Die beiden Regeln je Band decken jedes Signal ab – `minSignal`
(`wacl:min`, dahinter) wirkt auf Bändern mit `drop` nicht, dort gilt `join`. `$cfmCheck` nennt das als Hinweis, der
Admin-Guide beschreibt es bei `minSignal`.

**Entscheidung:** Im `steer`-Eintrag des Bands `drop` (dBm), optional `join` (Standard = drop) und `hold` (Standard 0 s). Je Band zwei access-list-Regeln (Regelblock `wcut`, Reihenfolge fest): Anmeldung unter `join` abweisen, sonst annehmen bis `drop` mit `allow-signal-out-of-range=hold`. Die Regeln zeigen auf die Interface-Liste `cfm-wifi-<Band>g`; in sie trägt RouterOS die Interfaces über einen eigenen datapath je Band und SSID (`cfm-<SSID>-<Band>g`, sonst wie `cfm-<SSID>`, dazu `interface-list`) selbst ein. SSIDs in isolierten VLANs (DP3.1) sind ausgenommen, `$cfmCheck` weist darauf hin (Nutzer, 2026-10-23)

**Verworfen:** Schwellen als `minSignal` je Band · Regel je Interface, vom Apply und einem Skript am CAPsMAN nachgeführt · verschachtelte Listen (`include`) für isolierte VLANs · FT auf dem Band aus (dann wirkt der Kick) · Band ganz aus

**Begründung:** Befunde an einem Standort (7.24.5, CAP auf 7.25beta5): Der Steering-Kick trennte einen Client mit `ft-wpa3-psk` nie (7 h 20 min unter −72, Vorschlag alle 5 s), einen ohne FT zuverlässig. Die access-list prüft laufend nur Verbindungen, die eine Regel **angenommen** hat, und trennt sie nach `allow-signal-out-of-range` – auch nach einem Wechsel per FT („disconnected, signal too weak“, danach 0–4 s ohne Verbindung); eine `reject`-Regel wies auch Wechselversuche per FT ab. Eine Anmeldung unterhalb der accept-Regel passt zu keiner Regel und wird nie geprüft (Handy 7 h an einem AP bei −87 im Mittel) – deshalb die reject-Regel davor. Mit gleicher Schwelle pendelte ein Client am Rand (getrennt, 3 s später wieder angemeldet); `join` über `drop` gibt Abstand. Ein Verweis der access-list auf ein Interface (auch eine Interface-Liste mit statischem Mitglied) zeigt nach dem Neu-Provisionieren ins Leere (`*90`); ein dynamisches Mitglied über `datapath interface-list` war danach sofort wieder da. Jede Änderung an der access-list prüft alle Verbindungen neu und kann auch Verbindungen trennen, die keine geänderte Regel angenommen hatte („access-list changed“, bis 31 s ohne WLAN) – neue Schwellen also gebündelt und nicht mitten am Tag ausrollen. Ein datapath trägt nur in eine Liste ein, isolierte VLANs brauchen schon `cfm-iso`. Labor: `e2e.sh` (Objekte, Reihenfolge, kein Probelauf-Unterschied, Entfernen, Prüfungen); das Trennen selbst nur an Hardware: von Hand nachgebaut 2026-10-22/23, ab 2026-10-24 an einem Standort im Betrieb, ausgewertet 2026-10-25 (wirkt wie gedacht: Hysterese ohne Pendeln, je Trennung etwa 3 s ohne Verbindung).

#### <a id="dw2.6"></a>DW2.6 · Fremdgerät per MAC in ein anderes VLAN

*2026-10-26 · alt D95*

**Entscheidung:** `leases.rsc` → `"wifi"="yes"` an der Lease: Die Access-List schickt diese MAC an jeder SSID in das VLAN der Lease (`vlan-id`). Die Einträge stehen vorn im Block `wcut`, bilden je MAC die Grenzen nach (je Band `join`/`drop`/`hold`, `minSignal`) und enden mit „annehmen mit VLAN“ (Nutzer, 2026-10-26)

**Verworfen:** eigener Eintrag `"clients"` in `wifi.rsc` · nur für angegebene SSIDs · PPSK auf der Haupt-SSID

**Begründung:** Lease statt `wifi.rsc`: Die MAC steht nur einmal, das Gerät bekommt zugleich feste IP und DNS-Namen, `$cfmFind` kennt es. PPSK scheidet für eine Haupt-SSID mit WPA3 aus (Multi-Passphrase nur mit WPA2, DW2.2); die Access-List hängt nur an der MAC und geht mit WPA3 und FT. Die Access-List nimmt den ersten passenden Eintrag: Ein einzelner MAC-Eintrag mit Signal-Grenze ließe das Gerät bei schwachem Signal zu den allgemeinen Regeln durchfallen, die ohne `vlan-id` annehmen – es landete doch im VLAN der SSID. Deshalb je MAC die vollständige Kette mit eigenem Abschluss. Im selben Block wie die Trennschwelle (DW2.5), nicht in einem eigenen: Ein später neu entstehender Block `wcut` käme sonst vor die MAC-Einträge (`$cfmBlock` setzt einen neuen Block an den Anfang). Ohne solche Leases bleibt der Block unverändert (gleiche Signatur). Gilt auch im lokalen Fallback der APs (DW1.6), dort baut dieselbe Funktion die Access-List. `$cfmCheck`: `wifi` nur `yes`/`no`; Fehler, wenn dieselbe MAC in zwei VLANs `wifi` hat; Hinweis bei lokal verwalteter (zufälliger) MAC und wenn das VLAN nicht auf den AP-Uplinks (`trunk-ap`) liegt. Hardware 2026-11-05: Der CAPsMAN gibt `vlan-id` aus der Access-List an die CAPs weiter (Laptop an einem CAP in VLAN
175, [TEST-STATUS.md](TEST-STATUS.md#bestanden)); offen: Roaming, auch mit FT. Kabel am gemeinsamen Dock bleibt offen (TODO 65b, wartet auf 802.1X). Labor: `e2e.sh` Schritt 14 (Reihenfolge, Probelauf ohne Scheinänderung, Prüfungen).

### <a id="dw3"></a>DW3 · Kanäle

#### <a id="dw3.1"></a>DW3.1 · Kanal-Pools und Pins zentral in `wifi.rsc`

*2026-09-12 · technisch, nicht abgefragt*

Kanal-Pools zentral in `wifi.rsc`, optionales Pinning pro AP ebenfalls in `wifi.rsc → radios`, weil der CAPsMAN (nicht der AP) die Radio-Config rendert. Vorschlag für die Pins per Scan: DW3.2/DW3.3.

#### <a id="dw3.2"></a>DW3.2 · Kanalplan per Scan

*2026-10-01 · alt D56*

**Entscheidung:** `$cfmWifiScan [host=] [band=2] [duration=10s] [data=yes]`: Alle APs scannen nacheinander per ssh-exec (`/interface/wifi/scan … as-value`, Clients wechseln kurz zum Nachbarn); die BSSIDs der eigenen APs liefert der CAPsMAN (Interface-Namen `<AP>-<Band>g`, DU2.1). Ergebnis in `state/wifiscan.json`; für 2,4 GHz Vorschlag für 1/6/11 und 1/5/9/13 samt Kosten des aktuellen Stands und der Zeile für `radios`. `wifi.rsc` bleibt unverändert

**Verworfen:** nur Radios ohne Clients scannen (`force=yes` für die übrigen)

**Begründung:** Vollständige Daten in einem Durchgang; die kurze Unterbrechung ist vertretbar. Kosten je AP = Summe über gehörte Netze: (Signal + 95 dB) × Überlappung (gleicher Kanal 4/4, ein Kanal daneben 3/4 … ab 4 Kanälen Abstand 0); eigene APs, die sich hören, zählen doppelt. Bis 6 APs alle Kombinationen (Labor: 4096 in 2 s), darüber schrittweise. Die Feldnamen der Scan-Ergebnisse liest der Befehl tolerant (Hardware 2026-10-03: `address`, `channel` „2437/ax“, `signal`, `ssid`). Seit 2026-10-04 zählt der mitfunkende CAPsMAN mit (TODO 46). Formel und Beispiel: Admin-Guide 9.5. Andere Funknetze im 2,4-GHz-Band (Zigbee, Thread, Bluetooth, Milight) und der Kanalsatz 1/5/9: DW3.5.

#### <a id="dw3.3"></a>DW3.3 · Scan über den CAPsMAN

*2026-10-03 · alt D60*

**Frage:** Scan, solange der CAPsMAN die Radios steuert (TODO 41)

**Entscheidung:** Auf dem CAPsMAN am Interface `<AP>-<Band>g` scannen (Mindestdauer 10 s), Radios ohne CAPsMAN direkt am AP

**Verworfen:** Radio für den Scan kurz auf `configuration.manager=local` und zurück · beides (CAPsMAN, sonst lösen)

**Begründung:** Der CAP lehnt den Scan ab („not allowed“), der CAPsMAN liefert ihn – unter 10 s allerdings leer. Der Weg über den CAPsMAN lässt das Radio am CAPsMAN; das Lösen (gebaut und auf Hardware geprüft, ~20 s ohne Gast/IoT auf dem Radio) entfiel, als sich der CAPsMAN-Scan mit 10 s doch als brauchbar erwies. Der Fernbefehl gibt nur vier Felder zurück (Adresse, Kanal, Signal, SSID), damit die Ausgabe von `ssh-exec` klein bleibt. Eine Messung ganz ohne Netze überschreibt `state/wifiscan.json` nicht und ergibt keinen Vorschlag.

#### <a id="dw3.4"></a>DW3.4 · Scan und Kanalbericht mit den eigenen Radios des CAPsMAN

*2026-10-04 · technisch, nicht abgefragt*

`$cfmWifiScan` und `$cfmChannels` beziehen die eigenen Radios des CAPsMAN mit ein (TODO 46) – nur über sein Interface `<Name>-<Band>g`, also nur, wenn sie senden. Der Agent eines CAPsMAN meldet nur seine eigenen Radios; `host=` ersetzt nur diesen AP in der letzten Messung.

#### <a id="dw3.5"></a>DW3.5 · Andere Funknetze im 2,4-GHz-Band

*2026-10-13 · alt D80*

**Entscheidung:** Kosten mit Nähe-Gewicht: `wifi.rsc` → `others` nennt je Netz `type` (zigbee, thread, milight-rgbw/-cct/-rgbcct, ble, bt), bei Zigbee/Thread `ch` (11–26 oder `auto`), optional `near` (APs neben dem Sender) und `w`; `$cfmWifiScan` rechnet sie wie ein fremdes WLAN in die Kosten ein (an `near`-APs volles Gewicht, sonst ein Drittel), schlägt für `auto` je Kanalsatz einen 802.15.4-Kanal vor und probiert zusätzlich den Satz 1/5/9; `$cfmCheck` warnt, wenn ein Pin einen festen Zigbee-/Thread-Kanal überdeckt. Bluetooth (classic und LE) und Milight zählen ebenfalls als Kosten (Nutzer)

**Verworfen:** harter Ausschluss der überdeckenden WLAN-Kanäle im ganzen Haus · Ausschluss nur am `near`-AP · Bluetooth/Milight nur als Hinweis · eigene Datei `radio.rsc` · Kanalsätze aus allen Kombinationen ableiten

**Begründung:** Ein harter Ausschluss ließe unter 1/5/9/13 keinen Kanal übrig (das Raster deckt 2402–2482 MHz lückenlos ab); die Kosten wägen so ab, wie es bei einer Kanalwahl von Hand an einem Standort geschah: Zigbee 25 neben dem Koordinator schwer, an entfernten APs leicht. Gewichte: Zigbee/Thread 60 (wie ein WLAN mit −35 dBm), Milight 30 und BLE-Advertising 20 je Frequenz, Bluetooth classic 2 je 1-MHz-Kanal (fast gleich auf allen WLAN-Kanälen). Überlappung eines schmalen Senders: bis 9 MHz neben der Kanalmitte 4, bis 13 MHz 1 (Seitenband, z.B. Zigbee 25 über WLAN 11), sonst 0. Beim Kanalvorschlag kostet ein belegter 802.15.4-Kanal 100, ein Nachbar 2, Kanal 26 verliert jeden Gleichstand. `$cfmCheck` rechnet ohne die Helfer aus `mgr-net` (heute `mgr-scan`; beim ersten Release mit DW3.5 laufen noch die alten Manager-Module). Energie-Messungen der Koordinatoren (ZHA, OpenThread `commissioner energy`) fließen noch nicht ein. Labor: `e2e.sh` Schritt 14 (erfundene Messung, Zigbee bei einem AP, Thread `auto`, Prüfung)

##### <a id="dw3.5.1"></a>DW3.5.1 · Energie-Messungen der Koordinatoren, Helfer für die Werte

*2026-12-20 · Nutzer (TODO 51)*

**Frage:** Die Koordinatoren von Zigbee und Thread können die Energie je 802.15.4-Kanal messen (ZHA-Diagnose
`energy_scan` in Prozent, OpenThread `scan energy` in dBm); die MikroTik-Radios sehen nur WLAN. Wie kommen die Werte in
cfm, und wofür?

**Optionen (gewählt fett):** **von Hand in `wifi.rsc` (`others` → `energy`), cfm rechnet damit; dazu Helfer: ein
Werkzeug (`tools/rf-others.py`, liest Zigbee2MQTT, ZHA-Diagnose und `ot-ctl`) und ein Abschnitt im
Konfigurations-Wizard, die Quellen ausführlich im Admin-Guide** · Werkzeug schreibt die Werte selbst · automatisch aus
Home Assistant (Token)

**Entscheidung:** `"energy"={"<Kanal>"=<Wert>;…}` je Zigbee-/Thread-Eintrag, ganze Zahlen, negativ = dBm, sonst Prozent.
Der Kanalvorschlag für `"ch"="auto"` addiert je Kanal `(dBm + 95) / 5` bzw. `Prozent · 0,12` zu den Kosten (−60 dBm =
7, 100 % = 12; ein voll überlappender AP kostet 4, an einem `near`-AP 12). `$cfmCheck`: Kanal 11–26, Wert −100…100
(CHW089), `energy` an anderen Typen wird ignoriert (CHW088). Der Wizard (WLAN, „Alle Optionen“) nimmt Typ, Kanal,
`near` und Energie als Text (`11=-82 12=-75`, gerundet) und schreibt `others` in `wifi.rsc` (Parität
`wizard-core.js`/`sitewizard.py`); `rf-others.py` gibt dieselbe Zeile aus.

**Begründung:** Die Messung gilt am Ort des Koordinators und ändert sich selten; ein Zugriff von cfm auf Home Assistant
wäre ein weiterer Zugang mit Token für wenig Nutzen. Die Werte wirken nur auf den Vorschlag des 802.15.4-Kanals, nicht
auf die WLAN-Kosten: Was dort laut ist, misst der WLAN-Scan selbst. Labor: `e2e.sh` Schritt 14 (Energie verschiebt den
Thread-Vorschlag, Prüfung), Tests `rf-others-test.py`, `sitewizard-test.py`, `wizard-test.py`.

#### <a id="dw3.6"></a>DW3.6 · 5-GHz-Pool der Vorlage: 5180–5240 und DFS, ohne 5745–5825

*2026-11-16 · Nutzer (TODO 87)*

**Status:** `skipDfs` heißt seit DW3.10 `dfs` (`"1min-cac"` statt `skipDfs="10min-cac"`). Seit DW3.9.3 (2026-12-01)
enthält der Pool auch 5260–5320 (52–64): drei 80-MHz-Blöcke statt zwei.

**Frage:** Welcher 5-GHz-Pool steht in der Vorlage `wifi.rsc`?

**Entscheidung:** 5180–5240 und DFS 5500–5580/5660–5700 mit `skipDfs="10min-cac"` (wie ein Standort seit 2026-11-16), Begründung als Kommentar darüber; die Variante ohne DFS (nur 5180–5240) steht auskommentiert als `:set` darunter (ein Kommentar im Array-Literal wäre ein Fehler). `$cfmCheck` nennt DFS-Kanäle in Pool und `radios` als **Hinweis** – eine neue Stufe neben Fehler und Warnung, ausgegeben von `$cfmCheck` und vom Editor („Prüfen“), nicht gezählt und im Release nicht wiederholt (Nutzer: Hinweis, keine Dauerwarnung)

**Verworfen:** nur 5180–5240 (ein 80-MHz-Block für alle APs) · gemischter Pool mit Kommentar · Pins eines anderen Standorts auf 5745 umstellen (dort aus Messung und Planung vor Ort; nach dem Abschalten der Fritz-WLANs neu planen, Nutzer)

**Begründung:** Mit `country=Germany` sendet ein Radio auf 5745–5825 nur mit 14 dBm (SRD-Band), auf 5180–5240 mit 23 dBm, auf DFS-Kanälen bis 30 dBm; RouterOS wählte aus dem gemischten Pool zweimal den oberen Bereich. Der Wechsel auf 5180–5240 + DFS hob den Pegel einer CRS418 am Nachbar-AP von −70 auf −51 dBm (Pegelmessung 2026-11-16). Preis: nach jedem Start eines Radios auf einem DFS-Kanal mindestens 60 s CAC, bei Radar Kanalwechsel – auch im lokalen Fallback (ROUTEROS-QUIRKS). Offen auf Hardware: ob RouterOS 80 MHz auf 5660–5700 korrekt begrenzt (der Block 5660–5720 reicht über 5725 MHz).

#### <a id="dw3.7"></a>DW3.7 · Je AP: Kanal-Pool, Sendeleistung, Band aus

*2026-11-16 · Nutzer (TODO 72)*

**Frage:** Wie stehen Sendeleistung, ein eigener Kanal-Pool und ein abgeschaltetes Band je AP in `wifi.rsc`?

**Entscheidung:** `radios` nimmt je AP und Band eine Frequenz (Pin wie bisher), eine Liste (Pool nur dieses AP) oder
`"off"`. Sendeleistung in einem eigenen Schlüssel `txPower` gleichen Aufbaus (`{"cm1"={"2"=14;"5"=17}}`, dBm am
Anschluss, 1–30) – beides auch für die eigenen Radios des CAPsMAN-Geräts und im lokalen Fallback. Technisch: Je AP und
Band mit Pin, Pool oder `txPower` eine Master-Konfiguration `cfm-m<Band>-<AP>` (Kanal = Pin/Pool des AP, sonst der
allgemeine Pool) mit Regel vor der allgemeinen; `"off"` = Regel mit `action=none` vor der allgemeinen, der AP schaltet
das Radio ab, ein CAPsMAN mit `capsmanRadios` sein eigenes Interface. `$cfmCheck`: Frequenzen im Band, `txPower` ganze
dBm 1–30, Warnung bei „alle Bänder off“ und bei `txPower` an einem abgeschalteten Band, Zigbee/Thread-Überdeckung für
jede Frequenz eines Pools (Nutzer)

**Verworfen:** `antennaGain` je AP (wirkt an der CRS418 nicht, Pegelmessung 2026-11-16) · Sendeleistung als Unterarray
in `radios` (`{"5"={"freq"=…;"tx"=17}}`, zwei Formen nebeneinander) · zusätzlich ein Standard je Band in `channels` ·
Band aus erst bei Bedarf (Nutzer: gleich mit umsetzen)

**Begründung:** Die Pins blieben unverändert (keine Änderung an bestehenden Sites, gleiche Objektnamen), `txPower`
liest sich wie `radios`. `antenna-gain` würde RouterOS die EIRP-Rechnung überlassen, tut es aber nicht (ROUTEROS-QUIRKS);
also stellt der Admin die Leistung selbst ein. Eine Regel mit `action=none` vor der allgemeinen ist der einzige Weg,
ein Band eines CAP am CAPsMAN auszunehmen, ohne die Regeln aller APs zu ändern. Labor: `e2e.sh` Schritt 14
(Objekte, Reihenfolge der Regeln, zweiter Apply ohne Änderung, Entfernen, Prüfungen). Offen auf Hardware: Wirkung von
`txPower` am CAP (Pegel), Radio aus im Fallback, `action=none` mit einem echten CAP.

### <a id="dw4"></a>DW4 · SSID-Schalter und Provisioning


#### <a id="dw3.8"></a>DW3.8 · Kanalbreite je AP und Band, Blöcke nicht über 5725 MHz

*2026-11-17 · Nutzer (TODO 89, 90; Hardware-Befund an einem Standort)*

**Frage:** Drei APs, die sich gegenseitig hören (−53 bis −71 dBm), brauchen drei getrennte 5-GHz-Blöcke. Mit 80 MHz
gibt es in der EU ohne Wetterradar nur zwei (36–48, 100–112); der Pool der Vorlage (DW3.6) ließ RouterOS außerdem
80 MHz auf 132–144 wählen (5650–5730, über dem Ende des Bands 5470–5725) – zwei APs saßen dort im selben Block.

**Entscheidung:** `radios` nimmt an Pin oder Liste optional die höchste Breite: `"5"="5500/80"`, `"5660/40"`,
`"5180,5200/40"` (20/40/80/160 → `width` `20mhz`, `20/40mhz`, `20/40/80mhz`, `20/40/80/160mhz` im Kanal-Objekt
`cfm-<Band>g-<AP>`); ohne `/` gilt wie bisher `width` aus `channels`. `$cfmCheck`: Fehler, wenn ein **Pin** mit seiner
Breite über 5725 MHz reicht, Warnung bei einer Liste bzw. beim Pool unter `channels` (RouterOS kann den Block wählen),
2,4 GHz höchstens 40 MHz. **Vorlage (TODO 90):** Pool nur noch 5180–5240 und 5500–5560 (die zwei 80-MHz-Blöcke);
5580 (Block 116–128 mit Wetterradar) und 5660–5700 je AP mit Breite (Nutzer).

**Verworfen:** Unterstruktur `{"freq"=…;"width"=…}` (länger, die Kurzform reicht) · alle APs auf 40 MHz über `channels`
(kostet cm1 die 80 MHz ohne Not) · Wetterradar-Kanäle erlauben (`skipDfs` je AP, 10 min CAC bei jedem Neuprovisionieren,
nachrangig: TODO 92 – umgesetzt als DW3.10, `dfs` je AP)

**Begründung:** Unterschiedliche Breiten je AP stören das Roaming nicht (die Breite steht in den Beacons jedes Senders,
FT hängt an SSID, Sicherheit und Mobility Domain); Clients, die den erwarteten Durchsatz mitbewerten, bleiben
höchstens etwas länger am breiteren AP. Schmaler heißt zudem mehr Leistung je Hz (≈ 3 dB je Halbierung) – am Rand der
Abdeckung ein Vorteil.

#### <a id="dw3.9"></a>DW3.9 · Kanalvorschlag für 5 und 6 GHz mit Breite

*2026-11-17/18 · Nutzer (TODO 93; Anlass: Kanalplanung an einem Standort mit drei APs, die sich hören)*

**Status:** korrigiert durch DW3.9.1 (Kanal vor dem Scan), DW3.9.2 (Leistung als EIRP, Suche ab dem laufenden Plan,
freies Spektrum), DW3.9.3 (CAC abwarten, Messpunkt ohne Netze) und DW3.9.4 (SRD-Grenze bis 23 dBm wie gemessen); `skipDfs` heißt seit DW3.10 `dfs` und gilt je AP.

**Frage:** `$cfmWifiScan` schlug nur für 2,4 GHz vor. Bei 5/6 GHz entscheiden Primärkanal **und** Breite, ob sich
Blöcke überlappen; dazu kommen DFS (CAC im lokalen Fallback), unterschiedliche EIRP-Grenzen je Teilband und fremde
Netze mit eigener Breite.

**Entscheidung:** Kandidaten je AP = (Primärfrequenz, Breite) aus dem Pool (`channels`), eine Liste in `radios` ersetzt
ihn für diesen AP, ein einzelner Pin kommt dazu, `all=yes` nimmt alle EU-Kanäle (5 GHz 36–64, 100–140; 6 GHz PSC); nur
ganze Blöcke in 5150–5350, 5470–5725 (DW3.8), 5725–5850 nur aus dem Pool, 6 GHz 5945–6425; `skipDfs` wirkt wie am
CAPsMAN. Kosten (Einheit: fremdes Netz mit Gewicht 1): **A** Ein fremder oder eigener Block, der unseren Primärkanal
überdeckt, zählt voll, sonst halb mal Anteil der überlappten MHz; fremde Netze mit dem Block aus dem Scan
(`5700/ax/eeCe` → 5650–5730), eigene APs doppelt. **B** Zwei Pläne: „breit“ (20 je fehlender Verdopplung bis zur
höchsten Breite, ≈ ein fremdes Netz mit −75 dBm voll überlappend) und „robust“ (keine Überlappung eigener APs, Breite
nur bei Gleichstand). **C** Leistung: 3 je dB unter der besten Möglichkeit des AP; EU-Grenze je Teilband (23/30/14 dBm,
6 GHz 23), begrenzt durch `txPower` oder die gemessene Leistung (`monitor` beim Scan), wenn sie unter der Grenze ihres
Teilbands lag. **D** DFS-Malus nur an APs mit lokalem Fallback (Rolle `ap`): 20, Wetterradar 60; der CAPsMAN funkt
ohne Fallback, ohne Malus. **E** 6 GHz gleich mit (PSC, kein DFS). Suche: alle Kombinationen der je AP besten K
Kandidaten (≤ 2000 Pläne, drei APs: K = 12), danach zwei Runden je AP alle Kandidaten bei festen übrigen. Ausgabe je
Plan: Kosten, Anteile (fremde Netze, eigene APs, DFS, Leistung, Breite) und die fertige Zeile `radios` mit
`/<Breite>` (Pins anderer Bänder und APs aus `wifi.rsc` übernommen).

**Verworfen:** nur ein Plan mit einstellbarem Breitengewicht (zwei feste Pläne zeigen den Zielkonflikt direkt) ·
Leistung nur aus der Tabelle (der hAP ax² schöpft 30 dBm nicht aus, der Bonus wäre falsch) · DFS-Malus auch am
CAPsMAN (er hat keinen Fallback, CAC nur beim Start) · alle Pläne vollständig (drei APs mit je 24–42 Kandidaten: bis
74 000 Pläne, zu langsam für RouterOS-Skript).

**Begründung:** Breite ist bei drei sich hörenden APs ein Tausch gegen Überlappung; welcher Plan besser ist, hängt von
der Nutzung ab – deshalb beide nebeneinander. Die Kandidaten kommen aus dem Pool, weil der Admin ihn bewusst
eingeschränkt hat; Kanäle wie 5660/40, die im Pool nur wegen der Breite fehlen (DW3.8), über `all=yes` oder als Pin.
Die Zahlen sind Anhaltspunkte, wie bei 2,4 GHz (DW3.2): verglichen werden nur Pläne derselben Messung.

##### <a id="dw3.9.1"></a>DW3.9.1 · Kanalvorschlag: Kanal vor dem Scan lesen, Zusätze im Kanal, CAPsMAN ohne Rolle

*2026-11-19 · Hardware an einem Standort am 18.11. (TODO 95)*

**Frage:** Beim ersten Einsatz von `$cfmWifiScan band=5` vor Ort stimmten drei Dinge nicht: (1) `monitor` meldet den
Kanal mit Zusätzen hinter den Buchstaben (`5500/ax/Ceee/D` bei DFS, `/I`); `cfmScanBlk` nahm das letzte Segment und
sah 20 MHz. (2) Kanal und Sendeleistung wurden **nach** dem Scan gelesen – während und kurz nach dem Scan meldet das
Radio die Scan-Kanäle oder nichts, „Aktuell“ und die Leistungsgrenze waren unzuverlässig. (3) `$cfmCheck` warnte bei
`radios`/`txPower`/`others near` für cm1 (`router,manager` mit `capsmanRadios`, Übergang ohne Rolle `capsman`).

**Entscheidung:** (1) Maßgeblich ist das Segment, das nur aus `C`/`e` besteht (mit genau einem Primärkanal `C`);
andere Segmente zählen nicht, ohne ein solches gilt 20 MHz um die Frequenz. Zeichenweise gelesen: `:find` mit Startposition
sucht erst **nach** ihr (`[:find "a//c" "/" 2]` = nichts) – eine Schleife darüber hing im Labor bei `2412/ax/`. (2) `$cfmWifiScan` liest `$cfmChLive`
**vor** dem ersten Scan, legt Kanal und Leistung daraus unter `pw` ab und reicht die Lesung als `pre=` an
`$cfmScanPlan`; nur `data=yes` (kein Scan) liest live. (3) Als Gerät mit Radios gilt neben Rolle `ap`/`capsman` jedes
Gerät aus `$cfmCapsmen` – ohne Gerät mit Rolle `capsman` also der Manager, wie beim CAPsMAN selbst.

**Verworfen:** nach dem Scan warten, bis `monitor` wieder einen Kanal meldet (Dauer je Radio unbekannt, CAC bis
10 min) · in `$cfmCheck` `capsmanRadios` des Hostfiles prüfen (die WLAN-Prüfung lädt keine Hostfiles; eine
`radios`-Zeile für den CAPsMAN ohne eigene Radios ist harmlos, `mgr-check` warnt dort schon über `capsmanRadios`).

##### <a id="dw3.9.2"></a>DW3.9.2 · Kanalvorschlag: Leistung als EIRP, Suche ab dem laufenden Plan, freies Spektrum

*2026-11-20 · Hardware an einem zweiten Standort am 19.11. (TODO 96), Nutzer*

**Frage:** Der zweite Einsatz von `$cfmWifiScan band=5` (fünf APs, hAP ax³ und hAP be³, Fritz-WLAN abgeschaltet) lieferte
zwei unbrauchbare Pläne: „robust“ legte einen AP auf 5825/20 (14 dBm statt 23 dBm EIRP, 20 statt 80 MHz) und rechnete
dafür nur 3 an Leistung; „breit“ kam auf Kosten 52, der laufende Plan nach derselben Spalte auf 27. Auf 6 GHz hörten
die beiden APs nichts – „kein Vorschlag“, und der Scan lief auch über die drei APs ohne 6-GHz-Radio.

**Entscheidung:** (1) **Leistung als EIRP:** `monitor` meldet `tx-power` am Anschluss; RouterOS hält `tx-power` +
`min-antenna-gain` des Radios unter der Grenze (hAP ax³ 8 + 6 = 14 auf 5745, 24 + 6 = 30 auf 5500; hAP be³ 15 + 8 = 23
auf 5180). `$cfmChLive` liest den Gewinn mit (`antenna-gain` der Konfiguration, sonst `min-antenna-gain`), die Messung
speichert ihn als `g`. Grenze des Radios ist `tx + g` nur, wenn das mehr als 1 dB unter der Grenze des Teilbands lag;
`txPower` + `g` begrenzt immer; ohne `g` wie bisher `tx` allein. Liegt die Messung an der Grenze, nimmt der Vorschlag
Reserve an und sagt es („Reserve bis 30 angenommen, zählt 1 je dB“): Verlust unter der gemessenen Leistung zählt 3 je
dB, angenommene Reserve darüber 1 je dB – mit 3 je dB schob das Labor alle fünf APs auf DFS (7 × 3 = 21 > DFS-Malus
20); ein AP ohne Messung zählt wie bisher voll. (2) **Suche:** Start beim laufenden Plan (nur wenn jeder AP darin einen Kandidaten hat), je AP
die besten K Kandidaten aus verschiedenen Blöcken, nach den Runden je AP auch Paare über ihre sechs besten Blöcke. (3)
**5/6 GHz ohne gemessene Netze:** Vorschlag für ein freies Spektrum (volle Breite), APs ohne Radio im Band überspringt
der Scan; 2,4 GHz und ganz ohne Messung wie bisher kein Vorschlag. (4) `$cfmChannels` zeigt die Leistung je Radio
(`am Anschluss+Gewinn=EIRP`). Dazu der Leitfaden Admin-Guide 9.2.

**Verworfen:** `current-max-reg-power` als Grenze des Kanals (meldet 30 auch auf 5180: höchste Grenze des Bands im
Land) · Höchstleistung des Radios aus früheren Messungen merken (eigener Zustand; ein Radio, das weniger kann, lässt
sich mit `txPower` ebenso genau beschreiben) · alle Kombinationen (bei fünf APs mit 25 Kandidaten ~10⁷ Pläne).

**Begründung:** Ohne Antennengewinn sah jede Messung wie eine Grenze des Radios aus – 5725–5850 kostete dadurch fast
nichts, obwohl dort 9 dB fehlen. Die Suche wählte die besten K je AP nach Einzelkosten, das waren derselbe Block mit
anderem Primärkanal; die Kombinationen sahen je AP nur einen Block, die Runden je AP finden keinen Tausch zweier APs.
Mit dem laufenden Plan als Start ist kein Vorschlag schlechter als er. Am Standort gewählt (Nutzer): ein Rand-AP von
5745 (14 dBm EIRP) auf 5500/80 DFS (30 dBm) – beim Rundgang hielt 5 GHz bis an die Grundstücksgrenze, die übrigen
Pins blieben.

##### <a id="dw3.9.3"></a>DW3.9.3 · Scan: CAC eines DFS-Radios abwarten, Messpunkt ohne Netze, Pool mit 52–64

*2026-12-01 · Hardware am ersten Standort (vier Radios, 7.25.2, TODO 104), Nutzer*

**Frage:** `$cfmWifiScan band=5` fragte die APs direkt nacheinander ab. Ein Radio auf einem DFS-Kanal startet nach
seinem Scan neu und schweigt mindestens 60 s (CAC, auf Wetterradar 10 min). Die danach scannenden APs hörten es nicht:
Nach dem ersten AP (5660) fehlte er in allen späteren Messungen. Das eigene Radio des CAPsMAN (5500, DFS) meldete
**0 Netze**, auch keine fremden, und sah deshalb im Vorschlag frei aus („breit“ legte es auf 5180, wo die APs fremde
Netze hören). Dazu ließ der Pool der Vorlage 5260–5320 aus. Mit vier APs, die sich hören, fehlte dadurch ein
80-MHz-Block.

**Entscheidung:** (1) **Reihenfolge:** Auf 5 GHz scannen erst die Radios ohne DFS, dann DFS, zuletzt Wetterradar.
Den Kanal liest der Scan vorher vom CAPsMAN (`monitor`), bei Radios ohne CAPsMAN am AP. (2) **CAC abwarten:**
Nach dem Scan eines Radios auf DFS wartet der Scan, bis `monitor` wieder `tx-power` zeigt, wenn danach noch ein AP
scannt: höchstens 90 s, auf Wetterradar höchstens 11 min. Er fragt alle 5 s, die erste Abfrage kommt nach 5 s, und
alle 60 s gibt er eine Zeile aus. Steckt ein DFS-Radio vor seinem Scan noch in der CAC, wartet der Scan auch dort.
Bleibt es stumm, sagt der Scan das und macht weiter. Ein Radio, das unter dem Namen nicht zu finden ist, wartet nicht.
(3) **Messpunkt ohne Netze:** Hören andere APs fremde Netze, rechnet ein AP mit 0 Netzen in der Auswertung mit den
fremden Netzen seiner Nachbarn: der APs, die ihn hören. Gibt es keine, nimmt er die aller übrigen APs, je BSSID das
stärkste Signal. Ein Hinweis nennt das. Die Messdatei bleibt, wie gemessen. (4) **Pool der Vorlage** um 5260–5320
(52–64, DFS, 23 dBm) ergänzt, also drei 80-MHz-Blöcke. Die beiden Site-Overlays sind vorbereitet, ohne Release.
(5) Der Vorschlag für 5/6 GHz liegt jetzt mit den DFS-Helfern in `lib/mgr-scan5.rsc`, denn `mgr-scan.rsc` wäre
über 50 KB gewachsen (DM1.1).

**Verworfen:** Den Messpunkt ohne Netze im Vorschlag auslassen (Nutzer: Warnen und Nachbarwerte) · nur warnen · fest
90 s auch für Wetterradar (dann fehlt der AP in den späteren Messungen) · eine einstellbare Wartezeit.

**Begründung:** Ein Messpunkt in der CAC hört nichts, und „nichts gehört“ ist für den Vorschlag die beste Nachricht.
Die Nachbarn liegen räumlich nah, ihre fremden Netze sind die beste Schätzung. Ob ein eigenes Radio auf DFS auch
außerhalb der CAC beim Scan nichts liefert, klärt der nächste Hardware-Lauf: Mit dem Abwarten vor dem Scan ist die
CAC als Ursache ausgeschlossen.

##### <a id="dw3.9.4"></a>DW3.9.4 · Kanalvorschlag: Radio an der SRD-Grenze zählt bis 23 dBm wie gemessen

*2026-12-13 · Hardware am ersten Standort (fünf APs, 7.25.2, TODO 124), Nutzer*

**Frage:** Ein cAP ax auf 5745 (149) sendete 8 dBm am Anschluss, mit 6 dB Antennengewinn 14 dBm EIRP – die Grenze
von 5725–5850 (SRD). Ein Client im Nebenraum sah das Radio gar nicht. `$cfmWifiScan band=5 all=yes` ließ den AP in
beiden Vorschlägen auf 5745: Weil er an der Grenze gemessen war, zählte der ganze Abstand bis 30 dBm als
angenommene Reserve (1 je dB, DW3.9.2) – 5745 kostete 16, 5260/80 (23 dBm, DFS) 7 + DFS 20 = 27.

**Entscheidung:** Misst ein 5-GHz-Radio an einer Grenze unter 23 dBm (heute nur 5725–5850), zählt der Abstand bis
23 dBm wie gemessen (3 je dB), nur der Teil darüber als Reserve (1 je dB). Die Leistungszeile sagt es („bis 23
gerechnet wie gemessen …“). Im Beispiel kostet 5745 dann 34, 5260 27. Für Radios an der 23-dBm-Grenze (5180) ändert
sich nichts; der DFS-Malus bleibt 20.

**Verworfen:** Den DFS-Malus senken (er schützt APs mit Fallback vor 60 s Stille nach jedem Start, DW3.9.2 hat ihn mit
Absicht gegen 7 dB Reserve abgewogen) · 5725–5850 aus dem Vorschlag streichen (für APs, die leise senden sollen,
bleibt der Block sinnvoll, Admin-Guide 9.2).

**Begründung:** 23 dBm EIRP schafft jedes 5-GHz-Radio, das für 36–48 zugelassen ist. Ungewiss ist nur, ob es auf
100–140 mehr kann. Ein schwächeres Radio (hAP ax²) begrenzt wie bisher `txPower`.

#### <a id="dw3.10"></a>DW3.10 · DFS als höchste erlaubte Wartezeit, je AP

*2026-11-21 · Nutzer (TODO 92)*

**Frage:** Wie erlaubt man Wetterradar-Kanäle (10 min CAC) nur an einzelnen APs? Dabei fiel auf: Die Kanal-Objekte je AP
aus `radios` (`cfm-5g-<AP>`) bekamen `skip-dfs-channels` gar nicht – eine Liste je AP konnte still auf Wetterradar landen.
Und `skipDfs="disabled"` las sich als doppelte Verneinung (Nutzer: „Heißt das jetzt, dass DFS genutzt wird oder nicht?“).

**Entscheidung:** `skipDfs` entfällt (Breaking Change). Neu `dfs` = **höchste erlaubte CAC am Radio**: `"no-cac"` (keine
DFS-Kanäle → `skip-dfs-channels=all`), `"1min-cac"` (DFS ohne Wetterradar → `10min-cac`), `"10min-cac"` (alle →
`disabled`; so auch ohne Angabe). Nur bei 5 GHz: unter `channels` → `"5"` für alle, je AP in einer eigenen Map ohne Band,
`"dfs"={"ap1"="10min-cac";"ap2"="no-cac"}`. Kanal-Objekte je AP erben den Wert (eigener, sonst der des Bands); ein AP nur
mit `dfs` bekommt ein eigenes Kanal-Objekt mit dem Pool des Bands. `$cfmWifiScan` rechnet die Kandidaten je AP mit
seinem Wert. `$cfmCheck`: **Fehler** bei `skipDfs` (mit Übersetzung `10min-cac` → `1min-cac`, `all` → `no-cac`,
`disabled` → `10min-cac`), `dfs` an einem anderen Band, unbekanntem Wert, `dfs` je AP mit Band, einem Pin, dessen Block
`dfs` ausschließt; **Warnung** bei einer Liste mit solchen Kanälen (RouterOS lässt sie aus) und bei `10min-cac` an APs
mit Fallback (Rolle `ap`) – ausdrücklich gesetzt, je AP oder unter `channels`; ohne Angabe nicht (RouterOS-Standard). Der
DFS-Hinweis (DW3.6) entfällt bei `no-cac`. *2026-11-30:* Der Fehler bei `skipDfs` ist wieder entfernt (beide Standorte
umgestellt, Platz in den Prüfmodulen).

**Verworfen:** `skipDfs` je AP (dieselbe doppelte Verneinung) · Zusatz `/wr` im `radios`-Wert (noch ein Format im
String) · `skipDfs` weiter lesen mit Warnung (beide Standorte stellen beim nächsten Release ohnehin um; Nutzer: Fehler)
· Band in der Map je AP (DFS gibt es nur bei 5 GHz).

**Begründung:** Der Wert sagt direkt, wie lange ein Radio nach dem Start schlimmstenfalls still ist – das ist die
Abwägung, die der Admin trifft. Am CAPsMAN-Gerät (ohne Fallback, CAC nur beim Start) lohnt Wetterradar eher als an einem
AP, der nach jedem Neuprovisionieren und im Fallback wartet.

#### <a id="dw3.11"></a>DW3.11 · Wi-Fi 7 (be) je AP und Band

*2026-11-29 · Nutzer, Befund vor dem MLO-Test am zweiten Standort*

**Frage:** `band` kommt aus `channels` und gilt für alle APs, im Bestand `…-ax`. Auch die hAP be³ sendeten deshalb
nur 802.11ax (`channel.band=5ghz-ax`, Radios können `…-be`) – MLO ist ein Teil von 802.11be, der MLO-Test hätte so
nur die MLD-Einstellung geprüft.

**Optionen (gewählt fett):** **Bänder je AP in `wifi.rsc` (`"be"={"ap1"="5,6"}`)** · ganzer AP (`"yes"`) ·
automatisch nach den Bändern, die das Radio meldet

**Entscheidung:** Ein AP in `be` ist wie bei `radios`/`txPower`/`dfs` ein AP mit eigener Einstellung: je genanntem
Band eigenes Kanal-Objekt `cfm-<Band>g-<AP>` mit `band=<Band>ghz-be`, eigene Master-Konfiguration und eine Regel
vor den generischen mit `supported-bands=<Band>ghz-be` (auch die lokale Kopie für den Fallback). Die generischen
Regeln bleiben beim Band aus `channels`.

**Begründung:** Je Band, damit 2,4 GHz mit WPA2-SSIDs (IoT, PPSK) ax bleiben kann, bis geprüft ist, wie RouterOS
be dort behandelt; gleiche Form wie `bands` bei den SSIDs. `supported-bands=…-be` macht den Eintrag fehlertolerant:
Ein AP ohne be-Radio passt nicht und nimmt die generische Regel (ax). Automatisch verworfen: hinge davon ab, ob der
AP beim Apply verbunden ist, und ließe sich je Band nicht abschalten. Labor: `e2e.sh` (Kanal und Regel be, generisch
ax; `$cfmCheck`), RouterOS nimmt `2ghz-be`/`5ghz-be`/`6ghz-be` auch auf CHR an. Hardware 2026-11-29 (hAP be³ als CAPsMAN und CAP,
7.25.2): be auf 5/6 GHz, FT zwischen ax- und be-APs in beide Richtungen; MLO an den eigenen Radios des CAPsMAN geht so
noch nicht (TODO 48).

#### <a id="dw4.1"></a>DW4.1 · Gast-SSID per Home Assistant schalten

*2026-10-03 · alt D64*

**Status:** teilweise geändert durch DW4.2 (2026-10-20): Provisioning mit festen Interfaces, die Skripte schalten nur noch die Interfaces der SSID; Signatur-Tabelle, Merker-Nachführung und der Start des Schalt-Skripts durch den Apply sind entfallen, HA liest den Zustand an den Interfaces.

**Frage:** Gast-SSID bei Bedarf per Home Assistant schalten (Airtime sparen)

**Entscheidung:** `"switch"="off"|"on"` (Grundzustand) und optional `"autoOff"` an der SSID; die Rolle `capsman` legt `cfm-ssid-<key>-on/-off` an (ändern nur die betroffenen Provisioning-Regeln, dann `radio/provision` der CAP-Radios), Zustand in `<cfm>/ssid-<key>.txt`, den jeder Apply übernimmt; `cfm-ssid-check` alle 10 min für Auto-Aus. HA liest den Zustand per API aus den Provisioning-Regeln, den Ablauf aus der Datei (`tools/home-assistant/cfm_ssid.py`, [home-assistant.md](home-assistant.md)). Im ersten Einsatz: Grundzustand aus, Auto-Aus nach 50 h

**Verworfen:** Schalten über den Manager (`$cfmSsid` → Daten + Release, Minuten, HA bräuchte Zugang zum Manager) · Zeitplan statt Schalter

**Begründung:** Dynamische Interfaces des CAPsMAN lassen sich nicht abschalten („can not change dynamic interface“, Hardware 2026-10-03) – es bleibt nur das Provisioning, also ein Neuprovisionieren (~3 s für alle SSIDs eines APs). `dont-require-permissions` lässt den API-User mit `read,api,test` die Skripte starten, ohne selbst schreiben zu dürfen (Labor: direktes Schreiben „not enough permissions“, das Skript schreibt). Schaltbare SSIDs kommen in `slave-configurations` immer hinter die festen (Apply wie Skript hängen sie an), sonst rutschten beim Schalten die Nummern der übrigen virtuellen Interfaces und Home Assistant verlor die Zuordnung (Hardware, 2026-10-14; vorher sortierte der Apply nach Schlüssel, `guest` vor `iot`). Die Skripte schreibt jeder Apply neu (Namen der Konfigurationen je Regel stehen darin); sie ändern die Regeln direkt und setzen Signatur des Blocks `wprov` und Merker der eigenen Radios (`wifi-local.txt`) auf die neue Kombination der Schaltzustände – beides rechnet der Apply für jede Kombination vor (bis 4 schaltbare SSIDs). Sonst baute der nächste Apply den Block mit gleichem Inhalt neu und provisionierte die eigenen Radios des CAPsMAN neu (~3 s; Hardware 2026-10-19 nach dem Auto-Aus). Passen Regeln und Zustand nicht zusammen, startet der Apply das Schalt-Skript (Nutzer 2026-10-20; nicht gewählt: Signatur über den Grundzustand und getrennte Zustandsprüfung; nur die Regeln still korrigieren). Zustand als Textdatei (`on <Ablauf>`/`off`), nicht JSON: `:deserialize` machte aus Wörtern Bools. Funkt der CAPsMAN selbst mit (`capsmanRadios`, DW1.7), provisionieren die Skripte auch seine Radios neu. Zuerst war `:global cfmSsid<key>` als Zustand für HA gedacht (Sensor „Environment“ der Integration). Das geht nicht: Die API zeigt globale Variablen nur Usern mit `write` und `policy`, und ein über die API gestartetes Skript ändert sie nicht (Labor 2026-10-03, siehe [Eigenheiten](ROUTEROS-QUIRKS.md); ab 7.25 setzt ein solches Skript sie zwar, lesen dürfen sie aber weiter nur User mit `write` und `policy`). Die Variable bleibt für die Konsole; HA fragt mit einem `command_line`-Schalter und Hilfsskript (nur Standardbibliothek) ab. Verworfen: Taster der Integration ohne Zustand, mehr Rechte für den HA-User, REST-API (`www`) zusätzlich öffnen.

#### <a id="dw4.2"></a>DW4.2 · Gast-Schalter ohne Unterbrechung der übrigen SSIDs

*2026-10-20 · alt D90*

**Entscheidung:** Provisioning mit festen Interfaces (`action=create-enabled`); schaltbare SSIDs stehen immer in `slave-configurations` (hinter den festen), die Skripte `cfm-ssid-<key>-on/-off` schalten nur noch deren Interfaces ab bzw. an. Ohne Schalter zum alten Verfahren, der Rückweg ist der vorige Framework-Stand (Admin-Guide 9.8) (Nutzer, 2026-10-20)

**Verworfen:** (b) aus TODO 58: APs nacheinander neu provisionieren (die Unterbrechung je AP bliebe) · beide Verfahren per Schalter in `wifi.rsc`

**Begründung:** Dynamische Interfaces lassen sich nicht abschalten („can not change dynamic interface“, Hardware 2026-10-03), feste schon. Der Zustand bleibt in `<cfm>/ssid-<key>.txt`; Apply und `cfm-ssid-check` (alle 10 min) setzen ihn an den Interfaces durch – an denen eines neu aufgenommenen AP, die eingeschaltet entstehen, also spätestens nach 10 min, an den eigenen Radios des CAPsMAN gleich nach deren Neuprovisionierung. Die Regeln ändern sich beim Schalten nicht mehr: Signatur-Tabelle und Merker-Nachführung aus DW4.1 und der Start des Schalt-Skripts durch den Apply entfallen. Fällt `switch` weg, schaltet der Apply die Interfaces der SSID ein und löscht die Zustandsdatei. Übergang: Das erste Release provisioniert die eigenen Radios des CAPsMAN neu (`capsmanRadios`, ihr Merker ändert sich); die APs behalten ihre dynamischen Interfaces, bis das erste Schalten sie einmal neu provisioniert (etwa 3 s, wie vorher bei jedem Schalten) – das Skript erkennt das an noch vorhandenen dynamischen cfm-Interfaces. `tools/home-assistant/cfm_ssid.py` liest den Zustand jetzt an den Interfaces (ein eingeschaltetes Interface mit der Konfiguration der SSID); das gilt auch für den Stand vor DW4.2, das alte Hilfsskript meldete mit DW4.2 immer `on`. Auf Hardware offen (TODO 58): ob das Abschalten eines virtuellen AP das Radio neu startet; was erneutes Provisionieren mit vorhandenen festen Interfaces macht (geklärt 2026-10-26: neu angelegt, eingeschaltet – DW4.3); Aufräumen der festen Interfaces eines abgebauten AP. Labor (CHR ohne Radios: Regeln, Skripte, Zustand, Auto-Aus, Apply): `e2e.sh` Schritt 14.

##### <a id="dw4.2.1"></a>DW4.2.1 · Feste Interfaces abgebauter APs aufräumen

*2026-12-20 · Nutzer (TODO 58)*

**Frage:** Die festen Interfaces eines abgebauten AP (`<Identity>-2g` usw.) blieben am CAPsMAN stehen und mussten von
Hand weg. Wann räumt cfm sie auf?

**Optionen (gewählt fett):** **Apply am CAPsMAN, sobald das Gerät nicht mehr mit Rolle `ap` im Inventar steht** ·
Apply warnt und schreibt ein Skript, das der Admin startet · zusätzlich nach einer Wartezeit ohne Verbindung

**Entscheidung:** Der Manager schreibt ins Manifest der CAPsMAN-Geräte die Namen aller Geräte mit Rolle `ap` (`aps`).
`$cfmCapsmanOn` entfernt feste Interfaces mit Konfiguration `cfm-*` und ohne `default-name`, deren Identity (Name vor
`-<Band>g[n]`, Groß-/Kleinschreibung egal) dort fehlt – erst die Slaves, dann die Master; nie die eigenen Radios
(eigene Identity, `default-name`) und nichts, solange ein Radio das Interface nutzt (CAP verbunden, z.B. ein AP ohne
cfm). Probelauf: `cfm-WIF049`, Apply: `cfm-WIF050`, zählt als „entfernt“. Fehlt `aps` (Manifest eines älteren
Managers), räumt der Apply nichts.

**Begründung:** Das Inventar ist die Quelle, ob ein AP noch dazugehört; ein AP, der nur offline ist (Strom, Umbau),
behält so seine Interfaces. Ein Tausch unter gleichem Namen braucht nichts: Neuprovisionieren legt die Interfaces unter
demselben Namen neu an (DW4.3). Der Rückfall aus TODO 58 (APs nacheinander provisionieren) entfällt, die festen
Interfaces tragen (Hardware seit 2026-11-04). Labor: CHR legt statische WLAN-Interfaces mit `radio-mac` an,
`e2e.sh` Schritt 14c (sw1 als CAPsMAN, cm2 als AP).

#### <a id="dw4.3"></a>DW4.3 · Veraltete Interfaces der CAPs nach einer Regeländerung

*2026-10-26 · alt D94*

**Entscheidung:** Der Apply vergleicht je CAP-Radio die erste passende Regel (Identity, Band) mit den Konfigurationen von Master und Slaves, warnt bei Abweichung oder dynamischen Interfaces (Log, im Probelauf `WARNUNG`) und schreibt das Skript `cfm-reprov` mit den betroffenen APs; es provisioniert sie nacheinander (30 s Abstand) und startet danach `cfm-ssid-check`. Wann die ~3 s je AP passen, entscheidet der Mensch (Nutzer, 2026-10-26)

**Verworfen:** Apply provisioniert die veralteten APs selbst nacheinander · nur Doku

**Begründung:** Neuprovisionieren bei vorhandenen festen Interfaces (offene Frage aus DW4.2/TODO 58, Hardware 2026-10-26): RouterOS löscht sie und legt sie neu an – gleiche Namen, neue Nummern, keine Reste, Konfigurationen nach den aktuellen Regeln. Sie entstehen eingeschaltet, eine ausgeschaltete SSID sendet also bis zum nächsten `cfm-ssid-check` (bis zu 10 min); deshalb startet das Skript ihn gleich. Slaves werden nach Namen verglichen, also in der Folge aus `slave-configurations` (bis 9 Slaves je Radio). Die Liste im Skript stammt vom letzten Apply; ein zweiter Lauf provisioniert dieselben APs noch einmal. Labor (CHR ohne Radios): `e2e.sh` Schritt 14 (Skript mit leerer Liste); Erkennung auf Hardware mit echten und verfälschten Regeln geprüft.

#### <a id="dw4.3.1"></a>DW4.3.1 · Alle Radios neu provisionieren (`cfm-reprov-all`)

*2026-11-29 · Nutzer, Vorbereitung MLO-Test am zweiten Standort*

**Frage:** Die Prüfung aus DW4.3 vergleicht nur die Konfigurationen der Interfaces. Eine geänderte `multi-link-mode`
(MLO an/aus) sieht sie nicht; `cfm-reprov` meldet dann „keine veralteten CAPs“, die Wi-Fi-7-CAPs bleiben ohne MLD.

**Optionen (gewählt fett):** Prüfung um `multi-link-mode`/MLD erweitern · **zweites Skript, das alles neu
provisioniert** · nur Doku (Befehl von Hand)

**Entscheidung:** Der Apply schreibt neben `cfm-reprov` das Skript `cfm-reprov-alle` (gleicher Rumpf
`capsman.reprov`): alle CAPs, die gerade Radios am CAPsMAN haben, nacheinander, mit `capsmanRadios` zuletzt die
eigenen Radios, jeweils danach `cfm-ssid-check`. `$cfmCheck` nennt es im MLO-Hinweis. *Nachtrag 2026-12-15
(Nutzer, vor 1.0, DG1.6):* heißt seit 1.0 `cfm-reprov-all` (letzter deutscher Name, den Nutzer aufrufen); der erste
Apply mit 1.0 legt es neu an, `$cfmPrune` entfernt `cfm-reprov-alle`.

**Begründung:** MLO schaltet man selten um; eigene Erkennung dafür wäre Code für einen Sonderfall (Nutzer). Ein
„force“ deckt auch andere Änderungen ab, die die Prüfung nicht sieht. Die eigenen Radios nur mit `capsmanRadios`,
sonst schalteten die Regeln ohne `identity-regexp` sie als AP ein. Labor: `e2e.sh` Schritt 14 (CHR ohne Radios:
Skript läuft, 0 CAPs). Hardware 2026-11-29: vier CAPs nacheinander (~30 s Abstand), danach die eigenen Radios.

## <a id="du"></a>DU · Überwachung

### <a id="du1"></a>DU1 · Anzeige am Manager

#### <a id="du1.1"></a>DU1.1 · Verkabelung per LLDP und Netzplan

*2026-09-13 · alt D33*

**Optionen (gewählt fett):** Ports: nur Infrastruktur · **alle Bridge-Ports**; Soll: **Baseline + optionale Angaben** · nur Hostfile · nur Baseline; Netzplan: **Mermaid + Tabelle, auf Anforderung zusätzlich Graphviz und CSV** · Graphviz · nur Tabelle

**Umsetzung:** Nachbarsuche (LLDP/MNDP/CDP) auf der Interface-Liste `DISC` (alle Bridge-Ports + MGMT-VLAN). Der Agent meldet die Nachbarn je physischem Port. `$cfmLinks` baut daraus die Links, vergleicht mit der Baseline (`accept=yes`, `meta/links.dat`) und den Angaben `"links"={"ether1"="rtr1:ether2"}` in `work/hosts/<name>.rsc` und schreibt `state/netzplan.md` (Mermaid + Tabelle), mit `export=yes` zusätzlich `netzplan.dot` und `netzplan.csv`. Der Manager-Tick prüft alle 15 min und loggt neue Abweichungen; der Netzplan wird nur bei Änderungen neu geschrieben (Git-Sicherung). MNDP über Bridge-Ports ohne Adresse hat die Quelle `0.0.0.0`; die Empfänger verwerfen es still (DR2.5).

*Nachtrag 2026-12-25:* Der Tick vergleicht die Verkabelung nur, wenn sich Nachbarn, Hostfiles oder Baseline geändert
haben, die WLAN-Kanäle stündlich. Vorher rechnete jeder zweite Tick alles neu, auf einem Standort mit elf Geräten 7–8 s.

#### <a id="du1.2"></a>DU1.2 · Effektive Konfiguration und Unterschiede anzeigen

*2026-10-03 · alt D61*

**Entscheidung:** `$cfmShow host=` zeigt die zusammengeführten Daten (Manager allein: Rollen, Ring, Hostfile, Ports mit aufgelöstem Profil, VLANs auf dem Gerät, WLAN, Leases; `ver=N` aus einem Release); `objects=yes` lässt das Gerät im Probelauf alle Soll-Objekte ausgeben. `$cfmDiff [ver=A] [to=B]` (Standard: letztes Release → `work/`) zeigt geänderte Dateien, betroffene Geräte und für Datendateien die geänderten Zeilen

**Verworfen:** nur Daten bzw. nur Soll-Objekte · `$cfmDiff` nur auf Dateiebene · Diff-Werkzeug am PC

**Begründung:** Die Daten gehen auch für Geräte, die offline sind; die Soll-Objekte zeigen, was cfm wirklich erzwingt. `objects=yes` nutzt den Probelauf (`$cfmPlan … show=yes`): `$cfmEnsure`/`$cfmBlock`/`$cfmSet` schreiben dann jedes Objekt mit gekürzten Werten in `cfmShowOut` (unter 50 000 Zeichen, `/file/get` liest nur ~60 KB). Zeilenvergleich auf dem Manager: gemeinsamer Anfang und gemeinsames Ende fallen weg, dazwischen LCS bis 40 000 Zellen (Datendateien bleiben weit darunter), sonst ein Block alt/neu; `lib/` und `roles/` nur als Datei. *Nachtrag 2026-12-17 (Befund am zweiten Standort, Nutzer):* Lange Zeilen
zeigen 150 Zeichen ab ~30 Zeichen vor der ersten Abweichung (k-te entfernte mit k-ter neuer Zeile eines Abschnitts);
vorher hart die ersten 150, eine Änderung weiter hinten blieb unsichtbar.

#### <a id="du1.3"></a>DU1.3 · `$cfmStatus`: `bad vN` nur, solange es zählt

*2026-10-04 · technisch, nicht abgefragt*

`$cfmStatus` zeigt `bad vN` nur, solange N nicht älter ist als IST oder gleich SOLL – vorn in der Spalte, weil sie nach 25 Zeichen endet. Dasselbe Kriterium nutzen die Benachrichtigungen (DU4.1).

#### <a id="du1.4"></a>DU1.4 · Geräte schnell finden: `$cfmFind`

*2026-10-16 · alt D81*

**Frage:** Geräte schnell finden (TODO 53)

**Entscheidung:** Live-Suche am Manager `$cfmFind <text>` mit Filtern `host=`, `port=`, `ap=`, `ssid=`, `vlan=`, `signal=`: der Manager fragt jedes aufgenommene Gerät per ssh-exec ab (Bridge-Hosts, ARP, DHCP-Leases, auf CAPsMAN und APs die WLAN-Registrierung) und verknüpft über die MAC; der bisherige interne Helfer `$cfmFind` heißt jetzt `$cfmIds` (Nutzer)

**Verworfen:** Schnappschuss je Tick mit Index und Verlauf auf dem Manager · Python-Tool am Admin-Rechner · nur LibreNMS; Namen `$cfmWhere`/`$cfmLocate`/`$cfmSearch` statt der Umbenennung; nur benannte Felder bzw. nur Freitext

**Begründung:** Kein Verlauf, keine Last im Tick, nichts auf dem Flash; Verlauf und Messwerte soll LibreNMS liefern (TODO 54). Endpunkt ist ein Port ohne verwalteten Nachbarn (LLDP/MNDP der abgefragten Geräte, Bonds über ihre Ports); unter mehreren gilt der mit den wenigsten MACs. Ohne diese Rangfolge landete an einem Standort fast das ganze LAN-VLAN an der VLAN-Karte des CHR (hinter der PVE-Bridge: 50 MACs, Nachbar der PVE-Host), richtig sind z.B. der Port zur Fritz!Box (3 MACs) und der zum Backbone-Switch (14). Eine MAC nur an Uplinks steht mit „über Uplink“ da. Eigene Geräte (Bridge-MAC aus dem Status) stehen dort, wo ein anderes Gerät sie per LLDP/MNDP an einem Bridge-Port sieht, im MGMT-VLAN – ihre MAC lernt sonst jeder Port mit MGMT-Verkehr (an einem Standort stand ein AP an der MGMT-Karte des CHR); ein zentraler Switch erscheint mit „N Links per LLDP“. Namen aus `leases.rsc` (gelesen per `:parse` mit lokaler Variable statt `/import`: kein Eingriff in den Apply des Agents auf dem Manager, keine Meldung je Datei im Terminal), aus den Leases der Geräte und für die eigenen Geräte aus dem Status (`mac`). Netze mit fremdem DHCP (Fritz!Box): IPs nur aus der ARP-Tabelle eigener Geräte. Gemessen an einem Standort: Antwort des Core 4,3 KB in 1,1 s (73 Bridge-Hosts), 9 Geräte zusammen 29 KB. Übergang: Die alte Gerätebibliothek definiert `$cfmFind` noch als Helfer; bis der Manager selbst die neue Version anwendet, kann ein Apply auf ihm den Namen überschreiben – dann zuerst `/system script run cfm-mgr`. Eigene Templates mit `$cfmFind` auf `$cfmIds` umstellen. Labor: `e2e.sh` Schritt 14 (live über drei VMs, Name aus `leases.rsc`, MAC-Schreibweisen; Auswertung mit erfundenen Antworten per `data=`); dazu die echten Antworten eines Standorts (nur lesend abgeholt) per `data=` ausgewertet

##### <a id="du1.4.1"></a>DU1.4.1 · Suche im Browser: Lesezeichen „cfm-Monitor“

*2026-10-16 · alt D81, Teil „Im Browser“*

**Entscheidung:** Das Lesezeichen „cfm-WLAN“ (DU2.2) heißt „cfm-Monitor“ und hat zwei Reiter, WLAN (live am CAPsMAN) und Suche (startet `$cfmFind … quiet=yes` per `:execute` auf dem Manager, Treffer als JSON in eine klickbare, sortierbare Tabelle) (Nutzer)

**Verworfen:** alles über den Manager (WLAN dann nur alle ~10 s, ohne die Log-Vorgeschichte des CAPsMAN) · Suche als Reiter im cfm-Editor; Textausgabe wie im Terminal.

**Begründung:** Ohne CORS spricht ein Lesezeichen nur das Gerät an, dessen WebFig offen ist; auf einem anderen Gerät nennt der Reiter Suche die Manager-Adresse aus `state.json` des Agents, der Reiter WLAN auf einem Gerät, das nicht CAPsMAN ist, den CAPsMAN aus dem Manifest (`cm`), beide mit Link zu dessen WebFig; ein Manager, der nicht CAPsMAN ist, startet im Reiter Suche.

#### <a id="du1.6"></a>DU1.6 · Tabellenköpfe fett, in normaler Schreibweise

*2026-12-01 · Nutzer (TODO 105)*

**Frage:** Die Spaltenköpfe der Manager-Tabellen standen in Großbuchstaben (`NAME RING SOLL …`, `GERAET`) und lasen
sich schlecht. RouterOS setzt seine Tabellenköpfe fett. Dieselben Ausgaben landen aber auch im cfm-Editor, in Logs
und in Skripten, und ein Skript erkennt kein Terminal.

**Entscheidung:** Die Funktion `$cfmHead` baut alle Kopfzeilen (`$cfmStatus`, `$cfmChannels`, `$cfmLinks`,
`$cfmFind`, `$cfmTlsStatus`): normale Schreibweise mit Umlauten („Gerät“, „Kanal“), fett per ANSI (`\1B[1m` …
`\1B[0m`). Die Spaltenbreite zählt Zeichen, ein Umlaut zählt als eins. Standard ist fett. `color=no` lässt die
Escapes weg. Der cfm-Editor ruft „Status“ und „Kanäle“ mit `color=no` auf, `$cfmFind` aus dem cfm-Monitor gibt mit
`quiet=yes` keine Kopfzeile aus. Einheiten in normaler Schreibweise (`dBm`).

**Verworfen:** Escapes im Editor herausfiltern (Nutzer: Editor ruft mit `color=no` auf) · ein globaler Schalter
`$cfmColor` · fett nur auf Wunsch · Großbuchstaben behalten.

**Begründung:** Am Terminal (SSH, Winbox) sieht die Tabelle aus wie die von RouterOS. Wer die Ausgabe weiterverarbeitet,
sagt das beim Aufruf. Die cfm-eigenen Aufrufer ohne Terminal sind wenige und bekannt. Labor: `e2e.sh` Schritt 3.

#### <a id="du1.5"></a>DU1.5 · `$cfmStatus` holt veraltete Stände frisch ab

*2026-10-20 · alt D89*

**Frage:** `$cfmStatus` zeigt nach einem Release bis zum nächsten Manager-Tick alte Stände (Bekannter Fehler, 2026-10-17)

**Entscheidung:** `$cfmStatus` holt vorher den Status der Geräte ab, deren Ist-Version nicht dem Soll entspricht oder bei denen ein Apply aussteht – je Gerät höchstens einmal in der Minute; Zeile „frisch abgeholt: …“ (Nutzer)

**Verworfen:** `fresh=yes` auf Wunsch · nur ein Hinweis in der Kopfzeile

**Begründung:** Kostet je betroffenem Gerät 1–2 s (SFTP), ein nicht erreichbares nur den Ping; alle übrigen kommen aus dem letzten Tick. Labor: `e2e.sh` Schritt 11.

*Nachtrag 2026-12-17 (Befund am zweiten Standort, Nutzer):* Sperre je Gerät 15 statt 60 s, `$cfmPush` setzt sie für jedes angestoßene
Gerät zurück. Mit 60 s zeigte ein `$cfmStatus` gleich nach dem Push (Apply noch nicht fertig, ~3–5 s) bis zu einer
Minute den alten Stand. Verworfen: Sperre ganz weg (jedes `$cfmStatus` pingt wieder alle unerreichbaren), nur 15 s ohne
Rücksetzen.

### <a id="du2"></a>DU2 · Clients und WLAN

#### <a id="du2.1"></a>DU2.1 · Clients je AP außerhalb von cfm: API am CAPsMAN

*2026-09-27 · alt D47*

**Frage:** Welcher Client hängt an welchem AP – Anzeige außerhalb von cfm

**Entscheidung:** Lese-Zugang per RouterOS-API nur auf dem CAPsMAN (`capsmanApi` in `global.rsc`: Adressen, User; Gruppe `cfm-api` mit `read,api,test`; unverschlüsselt auf 8728, nur für die genannten Adressen), dazu stabile Interface-Namen `%I-2g`/`%I-5g` im Provisioning; Anzeige in Home Assistant (HACS-Integration „Mikrotik Router“)

**Verworfen:** Manager-Befehl `$cfmClients` · API auf allen Geräten · `api-ssl` mit Zertifikat · nur WebFig/Winbox

**Begründung:** Die Registration-Tabelle des CAPsMAN enthält alle Clients aller APs; ein Zugang dort reicht. Er wandert mit der Rolle `capsman` (`base` öffnet den Dienst nur auf `$cfmIsCapsman`, die Rolle legt User, Gruppe und die Freigabe in `local-input` an, die GC räumt das alte Gerät auf); das Passwort kommt per Secret-Push (`user.<name>`). Unverschlüsselt auf Wunsch (Klartext-Passwort eines reinen Lese-Users im LAN). Ohne stabile Namen verschob sich `cap-wifiN` bei jeder Neuverbindung, eine Zuordnung Interface → AP war in einer Oberfläche nicht haltbar. Liegt der Monitoring-Host außerhalb des MGMT-VLANs, braucht der Router davor eine Forward-Freigabe auf den API-Port: Die Rolle `router` rendert sie in ihrem Firewall-Block (Quellen aus `capsmanApi.from`, Ziel der CAPsMAN aus dem Manifest, zieht also mit um); ein Bestandsrouter ohne Rolle `router` bekommt sie über seine `post.rsc` nach demselben Muster.

**Nachtrag 2026-11-06 (DP1.4.1):** Die API öffnen auch Geräte mit umschaltbarem Port (derselbe User; User, Gruppe und
Freigabe legt jetzt `base` an statt der Rolle `capsman`). Die Forward-Freigabe der Rolle `router` zielt deshalb auf die
MGMT-Zone (`out-interface-list=Z-<mgmt>`, Port aus `capsmanApi`) statt auf die IP des CAPsMAN – dort öffnet nur, wer
die API braucht, und die Freigabe gilt unverändert, wenn der CAPsMAN umzieht.

#### <a id="du2.1.1"></a>DU2.1.1 · API über TLS (api-ssl) für Home Assistant

*2026-12-17 · Nutzer (TODO 127, Review für 1.0)*

**Frage:** `cfm_ssid.py`, `cfm_port.py`, `cfm_fleet.py` und die HA-Integration sprechen die API auf 8728 im
Klartext; das Passwort des Users `homeassistant` geht beim Login unverschlüsselt durchs Netz.

**Entscheidung:** `capsmanApi` bekommt `"ssl"="yes"`: Dienst `api-ssl` auf `sslPort` (Standard 8729) nur für
`capsmanApi.from`, Freigaben (`local-input`, Forward der Rolle `router`) auf diesen Port. `"plain"="yes"` hält 8728
daneben offen (Übergang). Ohne `ssl` bleibt es bei 8728 (kein Breaking Change, DG1.6), `$cfmCheck` empfiehlt `ssl`
(`cfm-CHK246`). Die Vorlage setzt `{"from"={};"ssl"="yes";"plain"="no"}`, neue Sites bekommen also nur api-ssl.
Zertifikat: aus `tls` (DS3.6), wenn dort `api-ssl` steht; sonst ein selbstsigniertes `cfm-api` je Gerät (EC P-256,
10 Jahre, Fingerprint im Log `cfm-SYS023`), das die Rolle `base` ohne Bedarf wieder entfernt. Die Skripte prüfen mit
`"ssl": true` gegen die System-CAs und den Namen in `host`, optional `"ca"` (eigene CA), `"fingerprint"` (SHA-256,
auch je Host) oder `"verify": false` (nur verschlüsselt).

**Verworfen:** Standard `ssl` auch für bestehende Sites (Home Assistant fiele bis zur Umstellung aus) · beide Ports
immer offen · nur Warnung ohne Zertifikat (neue Sites ohne `tls` hätten gar keine API) · nur System-CAs ohne
Fingerprint (die tls-Zertifikate lauten auf `<name>.<domain>`, HA spricht die Geräte meist per IP an) · ohne
`"verify": false`

**Begründung:** Das selbstsignierte Zertifikat kostet auch auf kleinen Geräten etwa 1 s (EC statt RSA) und macht
api-ssl ohne Zertifikats-Infrastruktur nutzbar; die Echtheit sichert dann der Fingerprint. `trusted=no`, damit es nicht
als CA des Geräts gilt (RouterOS signiert ein eigenes Zertifikat nur mit `key-cert-sign`). Labor: Python-Tests
`tools/home-assistant/cfm_ssid-test.py` (TLS-Server mit eigenem Zertifikat); CHR `e2e.sh` (api-ssl mit `cfm-api`).

#### <a id="du2.2"></a>DU2.2 · Roaming nachvollziehen ohne Home Assistant

*2026-10-12 · alt D77*

**Frage:** Roaming nachvollziehen an einem Standort ohne Home Assistant

**Optionen (gewählt fett):** Ort: **Lesezeichen „cfm-WLAN“ (seit DU1.4 „cfm-Monitor“, Reiter WLAN) für WebFig des CAPsMAN (wie DT3.1, `tools/editor/`)** · Python-Skript auf dem Laptop mit eigener Seite · Mitschnitt per Scheduler auf dem CAPsMAN; Darstellung: **AP-Kacheln live und Zeitleiste je Client** · Grundriss mit AP-Positionen; Ablage: **allgemein in `tools/`** · nur im Site-Overlay

**Begründung:** Die Registrierungstabelle des CAPsMAN enthält alle Clients aller APs (DU2.1). Das Lesezeichen fragt sie per REST derselben Adresse ab (alle 5/10/30 s) und ändert nichts am Gerät. Den AP eines Interface liefert das Feld `cap` (`<Identity>@<MAC>%…`, Hardware), unabhängig vom Namen – auch `cap-wifiN` vor dem Provisionieren mit `name-format` (DU2.1). Die `uptime` der Verbindung gibt den Beginn eines Abschnitts, ein Wechsel des Interface ist ein Roaming. Die Zeit vor dem Öffnen kommt aus dem Log des Geräts (`<MAC>@<Interface> connected/disconnected`), das nur bis zum Ende seines RAM-Puffers reicht. Der Verlauf liegt 24 h im Browser (`localStorage`), Namen aus den DHCP-Leases des Geräts (cfm-Lease, sonst `host-name`) oder per Klick. Ein Mitschnitt auf dem Gerät hätte auch ohne offenen Browser aufgezeichnet, aber regelmäßig in den Flash geschrieben. Getestet gegen eine Attrappe der REST-API (Firefox headless) und die REST-Formate an einer CHR, mit echten Clients am 2026-10-13/14 (zwei Standorte, vier bzw. zwei APs). Dabei korrigiert: Roaming-Zeilen des CAPsMAN tragen die SSID am Interface (`<MAC>@ap1-5g(SSID) roamed to <MAC>@ap2-5g(SSID), signal strength …`); alle Abfragen mit `cache: 'no-store'` ([Eigenheiten](ROUTEROS-QUIRKS.md): REST und `Cache-Control`). Die REST-Ausgabe von `/interface/wifi` enthält die Passphrasen – nie ablegen

#### <a id="du2.3"></a>DU2.3 · Mitschnitt einzelner Geräte auf dem Router (`$cfmSniff`)

*2026-11-04*

**Status:** ergänzt durch DU2.3.1 (2026-11-05): `mirror=<Port>` spiegelt gebrückten Verkehr zur CPU.

**Frage:** Für eine `allow`-Liste (DR2.4) braucht man die Internet-Ziele eines IoT-Geräts über Stunden. Der
Mitschnitt an der Fritz!Box ist ein Download im Browser und riss am 2026-11-04 nach einer Minute ab (Laptop wechselte
die SSID). Wo soll cfm mitschneiden und wohin mit der Datei?

**Optionen (gewählt fett):** jedes Gerät, Datei dort, Abholen per scp · **nur Geräte mit Rolle `router` oder
`manager`, der Manager holt die Datei nach dem Ende selbst ab** · Streaming per TZSP an einen Rechner

**Entscheidung:** `$cfmSniff host=<n> mac=…|lease=… [duration=2h] [max=20] [iface=…]` (bis 5.12.2026 `dauer=`, DG1.7.2) startet per SSH `/tool/sniffer` auf
dem Gerät, nur die genannten MACs (höchstens 16), Datei `cfm/out/sniff.pcap` mit Grenze `max` MB; ein Scheduler
`cfm-sniff-stop` stoppt nach `dauer`. Der Auftrag steht in `meta/sniff.dat`; der Manager-Tick (`$cfmSniffTick`) holt
die Datei eine Minute nach dem Ende per SFTP nach `sniff/<n>-<Datum>-<Zeit>.pcap` und löscht sie auf dem Gerät.
Platz wird vorher auf Gerät und Manager geprüft. Ist das Gerät der Manager selbst (Router und Manager in einem), schreibt der Sniffer gleich nach `sniff/` (Abholen verdoppelte die Datei auf demselben Speicher). Auswerten mit `tools/pcap-targets.py`.

**Begründung:** Durch den Router läuft der Verkehr der Clients ins Internet, egal an welchem AP sie hängen; kein
Rechner muss laufen. Grenze: Der Sniffer sieht nur, was über die CPU läuft – geroutete Pakete und die eigenen
Radios. Brückt das Gerät nur (der Router ist ein anderer, z.B. eine Fritz!Box) und der Switch-Chip leitet zwischen
den Ports selbst weiter, fehlt dieser Verkehr ([TODO.md](TODO.md) Punkt 75). Rückbau: Modul `lib/mgr-sniff.rsc` und
der Aufruf im Tick entfallen.

##### <a id="du2.3.1"></a>DU2.3.1 · Mitschnitt bei gebrücktem Verkehr: Port zur CPU spiegeln

*2026-11-05*

**Frage:** Brückt das Gerät nur und vermittelt der Switch-Chip am Router vorbei, sieht der Sniffer die Clients nicht
(TODO 75). Wie kommt der Verkehr in den Mitschnitt?

**Optionen (gewählt fett):** nur Clients an den eigenen Radios (dokumentieren) · `hw=no` am Uplink für die Dauer ·
**Port-Spiegel des Switch-Chips zur CPU** · Mitschnitt auch auf dem AP erlauben

**Entscheidung:** `$cfmSniff … mirror=<Port>` spiegelt Ein- und Ausgang dieses Ports zur CPU, der MAC-Filter des
Sniffers bleibt. Zwei Varianten, nacheinander probiert: CRS3xx/5xx ab 7.15 je Port (`mirror-ingress`/`mirror-egress`,
Ziel der CPU-Port mit `mirror-target`), ältere Chips am Switch (`mirror-source`, `mirror-target=cpu`). Ist schon ein
Spiegel eingestellt, bricht der Befehl ab; geht keine Variante, startet nichts. Rückbau des Spiegels beim Abholen
bzw. `stop=yes` (der Scheduler auf dem Gerät stoppt nur den Sniffer; bis zum nächsten Manager-Tick bleibt der
Spiegel stehen) (Nutzer, 2026-11-05).

**Begründung:** Kein Durchsatzverlust für den übrigen Verkehr (anders als `hw=no`), kein Platz auf APs nötig. Last
auf der CPU: Alles, was über den Port läuft, kommt dort an – nur kurz und an ruhigen Ports nutzen. Auf Hardware
ungetestet: Eigenschaftsnamen je Chip und ob die CPU als Ziel geht ([TEST-STATUS.md](TEST-STATUS.md)). Rückbau: Parameter
`mirror` entfällt. Labor: nur die Meldung ohne Switch-Chip (`e2e.sh` Schritt 14).

### <a id="du3"></a>DU3 · Logs

#### <a id="du3.1"></a>DU3.1 · Disk-Logging zurückgestellt

*2026-10-01 · technisch, nicht abgefragt*

Disk-Logging für den Primary (TODO 22) ist zurückgestellt, weil ein externer Syslog-Server geplant ist (inzwischen DU4.3, DU3.4).

#### <a id="du3.2"></a>DU3.2 · Konfig-Änderungen nicht im RAM-Log

*2026-10-13 · alt D79*

**Frage:** Konfig-Änderungen füllen das RAM-Log

**Entscheidung:** Die Regel `info` → memory bekommt `info,!system` (Rolle `base`, alle Geräte; `logMemory` in `global.rsc`, `"info"` = RouterOS-Standard, z.B. sobald ein Syslog-Server mitschreibt) (Nutzer)

**Verworfen:** gar kein `info` im RAM-Puffer (zuerst erwogen: dann fehlen auch die cfm-Meldungen wie „angewendet“, `cfm-drop`, WLAN-Ereignisse für cfm-WLAN und Link up/down) · `info` raus mit Ausnahmen `script`/`wireless`/`interface` · eigener Puffer für `system` · zusätzlich die Ursache am Gerät abstellen (Manager mit eigener Adresse im LAN-VLAN, Site-Regel wie DR2.5; nicht gewollt, entfällt mit dem Router-Umzug)

**Begründung:** RouterOS loggt jede Konfig-Änderung als `system,info`, bei Skripten mit dem ganzen Quelltext, dazu jede Anmeldung (`system,info,account`). Nach dem Framework-Update eines Standorts (v39) waren 536 der 1000 Zeilen im Puffer des Managers Quelltext (fünf Skripte, ~135 KB), auf dem CAPsMAN 44. Die Regel ist eine RouterOS-Standardregel (bleibt `default`, das Audit meldet sie nicht); der Syslog (`cfmremote`) bekommt weiter alle `info`. Labor 7.24.5: mit `info,!system` keine Zeile für `script add/set`, Identity und Anmeldungen, `script,info` kommt an; mit `info` wieder alles (`e2e.sh` Schritt 2). Seit 2026-10-20 stellt schon der Manager-Bootstrap die Regel vor dem ersten Release um: Beim Schreiben des Archivs loggte RouterOS jede Datei samt Inhalt, und die frühen Bootstrap-Meldungen fielen aus dem Puffer (Labor, nach dem Aufteilen der Manager-Module)

#### <a id="du3.3"></a>DU3.3 · Leeres `syslog` räumt auf

*2026-10-29 · technisch, nicht abgefragt*

Beide Standorte schickten den Syslog an ihren Manager – RouterOS nimmt aber keinen Syslog entgegen (nur mit dem Paket The Dude), die Meldungen gingen ins Leere; Vorlage war das Labor-Muster `global.rsc` mit der Manager-Adresse. Ohne `syslog` entfernte bisher nur die GC die Aktion, die Einträge blieben ungültig stehen. Jetzt entfernt `base` die Einträge mit `action=cfmremote`, solange es die Aktion noch gibt; die Aktion selbst räumt die GC weg. `new-site.py` legt neue Sites mit leerem `syslog` an. Labor: `e2e.sh` Schritt 14k.

#### <a id="du3.4"></a>DU3.4 · Was über den Syslog geht

*2026-11-01 · alt D103*

**Optionen (gewählt fett):** Dateiinhalte: **im Code vermeiden** (Nutzer) · zusätzlicher Topic-Filter `syslogTopics` · nur im Syslog-Server verwerfen; Umlaute: **Log-Meldungen nur in ASCII** (Nutzer) · zur Laufzeit in `$cfmLog` umschreiben · lassen

**Begründung:** RouterOS protokolliert `/file/add|set contents=` mit vollständigem Inhalt (`system,info`, im RAM-Log seit DU3.2 ausgeblendet, an den Syslog geht alles), `/file/copy` gar nicht; geheime Felder (Passwort, Passphrase, SNMP-Passwörter, WireGuard-`private-key`) schwärzt es (Hardware 7.25). `$cfmRelease` und `$cfmRollback` kopieren das Archiv per `/file/copy` (ohne: wie bisher Lesen und Schreiben) – ein Release schickte vorher ~750 KB an den Syslog. `$cfmRekey` eines Managers exportiert den Host-Key je User neu (`/ip/ssh/export-host-key`, der Import verbraucht die Datei), statt den privaten Schlüssel per `/file/add` zurückzuschreiben – er stünde sonst im Syslog (UDP im Klartext übers MGMT-VLAN). Log-Texte (`:log`, `$cfmLog`, `$cfmWarn`, `:error` des Agenten, Bootstrap) mit ae/oe/ue/ss und `-`, weil RouterOS jedes Nicht-ASCII-Byte als `?` sendet; `tools/rsc-check.py` Regel `log-ascii` (Fehler unter `cfm/work/`, sonst Hinweis). Terminal-Ausgaben (`:put`) und Kommentare bleiben. Labor: `e2e.sh` 14g/14h prüfen, dass nach Rekey und Release weder `PRIVATE KEY` noch Archivinhalt im Log stehen (7.25: 405 grün). Hardware 2026-11-02: Das erste Release nach dem Update läuft noch mit dem installierten alten Code (`cfm-mgr` lädt `cfm-mgr-*`), ab dem nächsten schickt der Manager statt ~1250 nur ~100 Zeilen (zwei kleine `/file add`: `index.dat`, meta). Skript-Änderungen (`/system script set source=`) protokolliert RouterOS mit Quelltext – nur bei Code-Änderungen, ohne Geheimnisse

#### <a id="du3.5"></a>DU3.5 · WLAN-Debug-Log als Feature

*2026-11-20 · Nutzer (TODO 96)*

**Frage:** Messungen am Rand der Abdeckung brauchen `wireless,debug` am CAPsMAN (Abweisungen der access-list,
Abbrüche, 802.11v) – bisher ein Handeintrag `wdebug`, der vor jedem Release weg musste.

**Optionen (gewählt fett):** **`global.rsc` `"wifiDebug"={"<Gerät>"=<RAM-Zeilen>}`, Topics fest `wireless,debug`** ·
im Hostfile des Geräts mit eigenen Topics

**Entscheidung:** Die Rolle `base` legt für das genannte Gerät die Aktion `cfmwdebug` (RAM, Zeilen aus dem Eintrag)
und die Regel `wireless,debug` → `cfmwdebug` an; entfällt der Eintrag, entfernt sie die Regel, solange es die Aktion
gibt, die GC die Aktion (wie bei `cfmremote`, DU3.3). `$cfmCheck`: Name wie im Inventar, 1000–100000 Zeilen, Hinweis,
solange es an ist. Die Dauermessung einer Site nutzt den Puffer, wenn es ihn gibt.

**Verworfen:** eigene Topics je Gerät (bisher nur `wireless,debug` gebraucht; die Regel ohne Kommentar ließe sich
mit wechselnden Topics nicht sauber abgleichen).

**Begründung:** Ein Release lässt den Puffer stehen, kein Rollback durch einen gleichnamigen Handeintrag, und das
Abschalten ist ein Release – vergessen wird er so nicht mehr (Hinweis in `$cfmCheck`).

### <a id="du4"></a>DU4 · Meldungen und Monitoring

#### <a id="du4.1"></a>DU4.1 · Benachrichtigungen per HTTP-POST

*2026-10-08 · alt D66*

**Frage:** Benachrichtigungen (TODO 2)

**Optionen (gewählt fett):** Kanal: **HTTP-POST mit JSON-Body an `global.rsc` `notify.url`** (z.B. ein Webhook von Home Assistant, das aufs Handy weiterleitet) · ntfy-Format (Text-Body, Title/Priority-Header) · E-Mail über einen SMTP-Relay; Ereignisse: **Apply-Fehler/Rollback, Gerät stumm (`stale`, Default 30 min), AP im lokalen Fallback, RouterOS-Update fehlgeschlagen, Onboarding gescheitert, CHR-Lizenz des Managers (Erneuerung überfällig oder Ablauf in weniger als `licWarn`, Default 14 Tage)**; Entprellung: **nur Wechsel – einmal beim Eintreten, einmal „wieder ok“** · Wechsel plus Erinnerung alle N Stunden · Tageszusammenfassung

**Begründung:** Das MGMT-VLAN hat kein Internet, der Manager erreicht aber Dienste im LAN; ein allgemeiner POST deckt Home Assistant, ntfy und eigene Empfänger mit derselben Funktion ab. Neues Modul `lib/mgr-notify.rsc`: `$cfmNotifyTick` läuft am Ende des Manager-Ticks (nur Primary), bildet aus den gesammelten Status die Menge `<art>:<gerät>` und meldet die Unterschiede zu `meta/notify.dat`. Scheitert die Zustellung, bleibt der Zustand offen (nächster Tick versucht es erneut), und im selben Tick folgen keine weiteren Versuche (ein toter Empfänger bremst den Tick nicht vielfach). Das JSON baut die Funktion selbst (`$cfmJStr`), damit Umlaute als UTF-8 ankommen. „Stumm“ vergleicht wie `$cfmStatus` den Zeitstempel `seen` des Geräts; `bad vN` zählt nur, solange `$cfmStatus` sie zeigt. Die Lizenzdaten liest der Manager aus `/system/license` (nur CHR hat `next-renewal-at`/`deadline-at`); überfällig heißt mindestens einen Tag zurück. Onboarding meldet einmalig (`state=once`), ohne „wieder ok“. Probe: `$cfmNotify test=yes`.

**Nachtrag 2026-11-06:** `$cfmNotifyTick` läuft nie zweimal zugleich (Sperre `cfmNotBusy`, wartet bis 60 s, verfällt nach 5 min). Ein Aufruf von Hand neben dem Scheduler-Tick las sonst dasselbe `notify.dat` und schickte jede Meldung doppelt (Labor, `e2e.sh` „kein zweites Mal“).

##### <a id="du4.1.1"></a>DU4.1.1 · Felder `level`/`device`/`message`, neue RouterOS-Versionen

*2026-10-11 · alt D66, Nachtrag 1*

**Status:** teilweise geändert durch DU4.2 (2026-10-27): `ros` ist ein Zustand mit „off“ und `key`.

**Entscheidung:** Zusätzlich `level`/`device`/`message` – `error` für apply, onboard und stumm, `warning` für wlan und jedes „wieder ok“, `action` für update, lizenz und **neu `ros`** (neue RouterOS-Version: einmal am Tag `NEWESTa7.<rosChannel>` bei upgrade.mikrotik.com, je Version eine Meldung, solange ein aufgenommenes Gerät älter ist; seit DU4.2 als Zustand mit „off“ und `key`), `info` für die Probe; `device` = betroffenes Gerät, nicht der Absender. Die Version wird mit Präfix `v` gespeichert (`:deserialize` liest `7.24.5` sonst als IP-Adresse).

**Verworfen:** „wieder ok“ nur als info und stumm als warning.

##### <a id="du4.1.2"></a>DU4.1.2 · Backup-Manager überwacht den Primary

*2026-10-11 · alt D66, Nachtrag 2*

**Optionen (gewählt fett):** Erkennung: **SFTP-Abruf des Spiegels und Frische der gespiegelten Gerätestatus** (zwei Meldungen `primary`/`primary-tick`, level error) · nur SFTP · nur Ping; Schwelle: **wie `notify.stale`** · 15 min · eigener Wert.

**Begründung:** Der Primary holt die Status in jedem Tick ab; sind alle älter als `stale`, obwohl SFTP geht, hängt sein Tick. Bei SFTP-Ausfall meldet der Backup nur das (sonst doppelt). Eigene Zustandsdatei `meta/notify-b.dat`.

#### <a id="du4.2"></a>DU4.2 · „Erledigt“-Meldung für neue RouterOS-Versionen

*2026-10-27 · alt D96*

**Status:** ergänzt 2026-11-05 (TODO 64): Ist keine Meldung offen, aber ein Gerät älter als die zuletzt gesehene
Version (später aufgenommen oder zurückgestuft), öffnet der nächste Tick sie wieder (`"on"`, ohne Abfrage bei MikroTik).

**Entscheidung:** `ros` als Zustand: `"on"` beim Melden, offen in `meta/notify.dat` `roso`; in jedem Tick `"off"` („auf allen Geräten“), sobald kein aufgenommenes Gerät älter ist; kommt vorher eine neuere Version, erst `"off"` für die alte („überholt durch …“), dann `"on"` für die neue. Jede Meldung trägt `key` (`<ev>:<host>`, bei `ros` `ros:<Version>`) und bei `ros` `ver`. Absichtlich ausgelassene Geräte halten die Meldung offen – abgehakt wird beim Empfänger, cfm kümmert sich nur um die Zustände der Geräte (Nutzer, 2026-10-27)

**Verworfen:** Ausnahmeliste `rosHold` in `global.rsc` · `"off"` nur beim täglichen Abruf

**Begründung:** Die Prüfung „alle aktuell“ braucht `upgrade.mikrotik.com` nicht (gesammelter Status `ros`, `$cfmVerGe`), deshalb in jedem Tick: Die Meldung kommt kurz nach dem letzten `$cfmUpgrade`. Scheitert die Zustellung, bleibt `roso` stehen, der nächste Tick versucht es erneut. Übergang: Fehlt `roso` in `notify.dat` (Stand vor DU4.2), gilt die zuletzt gemeldete Version (`rosv`) als offen – an einem Standort mit aktuellen Geräten kommt beim ersten Tick ihr `"off"`. Bestehende Empfänger, die nur `level`/`device`/`message` lesen, laufen unverändert. Labor: `e2e.sh` Schritt 14f.

#### <a id="du4.3"></a>DU4.3 · LibreNMS: SNMPv3 und Syslog

*2026-10-29 · alt D99*

**Frage:** LibreNMS anbinden (TODO 54): SNMPv3 und Syslog

**Optionen (gewählt fett):** Passwörter: **ein Satz für alle Geräte (Vault `snmp.auth`, `snmp.priv`, Secret-Push)** (Nutzer) · je Gerät; Syslog: **`remote-log-format=syslog` (Facility `daemon`, Schwere aus dem Topic), Schlüssel `syslogFormat` zum Zurückstellen** (Nutzer) · RouterOS-Format lassen; Geräte per LibreNMS-API anlegen: **später** (Nutzer) · gleich mit Tool; sysLocation: **`snmp.location` in `global.rsc`, Hostfile `location` überschreibt** (Nutzer) · nur global

**Begründung:** `global.rsc` → `snmp`: `from` (MGMT-Adresse des Servers – laut TODO 54 bekommt er eine zweite Schnittstelle im MGMT-VLAN, entschieden 2026-10-16), `user` (Standard `librenms`), `auth` (Standard SHA256), `contact`, `location`. Die Rolle `base` legt die Community `cfm:snmp:<user>` an (authPriv, AES, nur lesend, `addresses` = `from`, Hostadressen als `/32` wie RouterOS sie zurückliest), Passwörter beim Anlegen zufällig (`a=`) – dabei fordert sie den Secret-Push an (SV 0, wie bei WireGuard DR4.2), sonst blieben sie bis zur nächsten Vault-Änderung zufällig –, schaltet die Standard-Community `public` ab und SNMP ein. Ohne `snmp` bleibt `/snmp` unangetastet – ein Bestandsgerät kann es für anderes nutzen; nach dem Wegfall entfernt die GC die Community (`/snmp/community` in `cfmMenus`). Keine Firewall-Regel: Der input-Block der Nicht-Router und die Zonen-Firewall der Router nehmen das MGMT-Netz an (`cfm-mgmt`). RouterOS 7.25 (Labor): Auth MD5/SHA1/SHA256/SHA384/SHA512, Verschlüsselung nur AES (128) oder DES, `public` lässt sich nicht löschen („can not remove default community“), abgeschaltet antwortet v2c nicht mehr; `/tool/snmp-get` mit v3 (`security=private`, `authentication-protocol`/`-password`, `encryption-protocol`/`-password`) liefert mit richtigem Passwort, mit falschem oder von einer nicht freigegebenen Adresse nichts. `$cfmCheck`: `from` gültig, `auth` bekannt (ohne MD5), Passwörter vorhanden (Warnung) und mindestens 8 Zeichen (Fehler), `syslogFormat`. `remote-log-format` setzt `base` nur, wenn RouterOS es kennt. Was das `wifi`-Paket per SNMP liefert, bleibt am hAP zu prüfen. Labor: `e2e.sh` Schritt 14k

#### <a id="du4.4"></a>DU4.4 · Von BPDU-Guard gesperrte Ports melden

*2026-11-26 · Nutzer (TODO 100)*

**Frage:** Ein NAS mit eigener Bridge (STP) an einem `access`-Port war wochenlang offline (Pilot-Standort 2026-11-25):
BPDU-Guard hatte den Port abgeschaltet, sichtbar nur als inaktiver Bridge-Port, das Log reichte nicht mehr so weit
zurück. Wie weit soll cfm die Sperre melden?

**Optionen (gewählt fett):** **Status, `$cfmStatus` und Benachrichtigung** (Nutzer) · nur Status und `$cfmStatus` ·
zusätzlich nach einer Zeit selbst entsperren (bei einer echten Schleife gefährlich). Fehlende Profile der Vorlage:
**Hinweis in `tools/upload-seed.sh --site`, Fehlermeldung bei unbekanntem Profil mit Verweis, Admin-Guide** (Nutzer) ·
Prüfung in `$cfmCheck` (bräuchte eine Kopie der Profile im Code; der Manager kennt die Vorlage nicht mehr, die Site
ersetzt `profiles.rsc` ganz).

**Entscheidung:** Der Agent meldet bei jedem Lauf `bpdu` = Bridge-Ports, die inaktiv und nicht abgeschaltet sind und
deren `about` „BPDU guard“ nennt (RouterOS: „BPDU guard changed port role to disabled due to received BPDU frame,
manual bridge port re-enable is required“, Labor 7.25.2). `$cfmStatus` zeigt `BPDU!` in der Spalte ERGEBNIS und je
Gerät eine Warnzeile unter der Tabelle; `$cfmNotifyTick` meldet `bpdu:<gerät>` (Stufe `warning`, „wieder ok“, sobald
der Port frei ist); `tools/netbox-abgleich.py` nennt den Port als Abweichung statt „Release noch nicht angewendet“.
Entsperren bleibt Handarbeit (Profil `vport`/`trunk`, Port aus und an).

**Begründung:** Die Sperre ist ein Dauerzustand, den RouterOS nur einmal ins Log schreibt. Der Status des Agents trägt
ihn so lange, wie er besteht. Selbst entsperren hieße, eine echte Schleife wieder aufzumachen. Labor: `e2e.sh` Schritt
18 (cm1/ether2 als `access` vor sw1 mit RSTP), `netbox-abgleich-test.py`, `upload-seed-test.py`.

#### <a id="du4.5"></a>DU4.5 · Flottenzustand für Home Assistant (Skript `cfm-fleet`)

*2026-11-26 · Nutzer (TODO 99)*

**Frage:** HA bekommt Meldungen nur beim Wechsel (DU4.1). Wie kommt der aktuelle Zustand der Geräte dorthin?

**Optionen (gewählt fett):** Inhalt: **je Gerät erreichbar/stumm, Release und Apply, RouterOS-Version mit Update und
Lizenz, offene Meldungen; keine Summen** (Nutzer). Zugriff: **RouterOS-API mit dem Lese-User aus `capsmanApi`**
(Nutzer) · REST über `www-ssl`. User auf den Managern: **immer, sobald `capsmanApi.from` gesetzt ist** (Nutzer) · nur
mit eigenem Schalter. Form in HA: **ein Sensor, Zustand = Anzahl offener Meldungen, Geräte und Meldungen als
Attribute** (Nutzer) · ein Sensor je Gerät.

**Entscheidung:** Der Primary schreibt in `$cfmNotifyTick` (auch ohne `notify.url`) den Flottenzustand als Quelltext des
Skripts `cfm-fleet` (nie ausgeführt, `policy` leer), von Hand als
JSON gebaut wie `$cfmNotify` (`:serialize` schriebe Ziffern-Strings als Zahl), nur wenn sich der Inhalt ändert;
„stumm“ hat dort einen festen Text mit `seit`, damit das Skript nicht jede Minute neu entsteht. Die Rolle `base` legt
den API-User auch auf Primary und Backup an. `tools/home-assistant/cfm_fleet.py` fragt alle genannten Manager und
nimmt den neuesten Stand (es gibt keine gemeinsame Adresse der Manager), Zeiten als ISO 8601.

**Begründung:** Die Zustände rechnet der Tick ohnehin für die Meldungen. Ein Skript statt globaler Variablen, weil die
API globale Variablen nur Usern mit `write` und `policy` zeigt; statt einer Datei, weil `/file/print` über die API
den Inhalt nur bis 4 KB liefert (der erste Laborlauf mit `state/fleet.json` scheiterte daran) und `/file/read` mehr
als `read` braucht (ROUTEROS-QUIRKS). Vorbild: `cfm-conf` auf jedem Gerät (Daten im Skript). Nur auf dem Primary: ein
ausgefallener Primary meldet sich schon über `primary` (DU4.1). Labor: `e2e.sh` Schritt 14c
(API auf beiden Managern, `cfm_fleet.py` über die API-Weiterleitung des Labors) und 18 (Meldung `bpdu:cm1`, kein
Neuschreiben ohne Änderung), `cfm_fleet-test.py`.

## <a id="dt"></a>DT · Tools und Test

### <a id="dt1"></a>DT1 · Test und Prüfung

#### <a id="dt1.1"></a>DT1.1 · Testlabor: CHR in QEMU

*2026-09-11 · alt D20*

**Entscheidung:** CHR in QEMU

**Verworfen:** nur statisch · Testgerät

**Umsetzung:** `tools/chr-lab/` startet Manager + Geräte als CHR-VMs; Testläufe `e2e.sh`, `e2e-onboard.sh`, `e2e-vrrp.sh`, `e2e-mlag.sh` ([tools/chr-lab/README.md](../../tools/chr-lab/README.md)).

#### <a id="dt1.2"></a>DT1.2 · Prüfskript für RouterOS-Fallen

*2026-09-13 · alt D34*

**Optionen (gewählt fett):** Sprache: **Python 3** · Bash/awk; CI: Lint + `:parse`, e2e manuell · Lint + `:parse` + e2e bei Push · **nur Lint** · keine; Hook: **Fehler blockieren** · nur warnen

**Umsetzung:** `tools/rsc-check.py` zerlegt Skripte mit einem kleinen Tokenizer (Strings, Kommentare, Zeilenfortsetzung, Klammerebenen) und prüft die statisch erkennbaren [Eigenheiten](ROUTEROS-QUIRKS.md): `[` am Zeilenanfang, `\"` in direkten Funktionsargumenten, `:return` in `:onerror … in={}` (außer in Funktionsrümpfen), geräteabhängige Menüs in Slash-Schreibweise (außerhalb von Strings), Array-Literal ohne runde Klammern, `/import … verbose=yes`, unausgeglichene Klammern, Dateien über 60 KB (Hinweis ab 50 KB) und Dotfiles unter `cfm/work/`. Ausnahme per `# rsc-check: allow <regel>`. Der Hook `tools/git-hooks/pre-commit` prüft den Index-Stand der gestagten Dateien; die GitHub Action prüft jeden Push samt Tests des Skripts. `:parse` und `e2e.sh` bleiben im lokalen Labor (CHR-Download, Laufzeit).

#### <a id="dt1.3"></a>DT1.3 · Release-Kriterium: ca. ein Tag ohne Befund, ausgelegt nach Abdeckung

*2026-12-06 · Vorschlag im Gespräch, vom Nutzer präzisiert*

**Frage:** Wann ein Release des Frameworks (Tag, Archive) rausgeht: nach einer festen Betriebszeit an einem Standort
oder wenn das Geänderte geprüft ist.

**Entscheidung:** Grundsatz ist **ca. ein Tag ohne Befund** an mindestens einem Standort mit genau diesem Stand
(Upload, `$cfmRelease`, alle Geräte `ok`, Log des Managers ohne neue Fehler), vor allem, wenn sich die Auswirkungen
einer Änderung nicht gut einschätzen lassen. Wie das „ca.“ auszulegen ist, richtet sich danach, ob die relevanten
Funktionen des Releases in der Zeit einmal in echt geprüft sind:

* **Relevant** ist, was das Release neu bringt oder ändert und auf dem Gerät oder gegen ein echtes Gegenüber wirkt:
  Rollen und Bibliotheken unter `cfm/`, Manager-Funktionen, Migrationen, Werkzeuge mit echtem System (NetBox, PVE,
  Home Assistant, Signer). Reine Doku und Labor- oder Entwicklerwerkzeuge brauchen keinen Test vor Ort.
* **Kürzer**, wenn die Änderung klein und gut einzuschätzen ist und die relevanten Funktionen geprüft sind. Im
  Extremfall sehr kurz: ein isolierter Security-Patch geht nach der Prüfung des Fixes raus, zu langes Warten wäre
  grob fahrlässig.
* **Länger**, wenn eine relevante Funktion im Tag nicht gelaufen ist oder ein Umbau viele, selten laufende Stellen
  berührt (z.B. Meldungen DG1.7.2): dann bis sie geprüft ist.
* **Nicht prüfbar** – keine Site nutzt die Funktion, oder sie hängt an einem seltenen Ereignis (Zertifikat erneuern,
  Radar, Ausfall des Managers): steht unter „Ungeprüft auf Hardware“ in den Release-Notes und hält das Release nicht
  auf.
* **`0.9.0`:** Das erste Release nach dem Umbau der Meldungen, der jede Ausgabe berührt. Möglichst alle Funktionen,
  die der Standort nutzt, sollen einmal mit dem Stand geprüft sein, nicht nur die Änderungen.

**Verworfen:** starre Betriebszeit ohne Auslegung – sagt nicht, ob die geänderte Funktion in der Zeit lief, und hält
dringende Fixes auf · nur Abdeckung ohne Grundzeit – unterschätzt Nebenwirkungen, die man nicht vorhersieht.

**Umsetzung:** [RELEASE.md](RELEASE.md) Checkliste; unter „Getestet“ in den Release-Notes der Zeitraum am Standort und
je relevanter Funktion Datum und Befund.

#### <a id="dt1.4"></a>DT1.4 · Labor: Grundschritte einmal, dann Gruppen ab einem Schnappschuss

*2026-12-25 · Nutzer (Review für 1.0: die Labortests dauern zu lang)*

**Frage:** Der Gesamttest lief zuletzt rund zwei Stunden, für ein Release in zwei Sprachen. Wo lässt sich Zeit sparen, ohne
etwas ungeprüft zu lassen?

**Entscheidung:**
* `e2e.sh` besteht aus Schritten. Die Grundschritte 1 bis 9 bauen Manager, Router und Backup-Manager auf, danach
  speichert QEMU die VMs samt Arbeitsspeicher (`savevm`). Jede Gruppe weiterer Schritte startet in einem eigenen Labor ab
  diesem Schnappschuss, mehrere nebeneinander (`parallel`, `JOBS`).
* `only "<Schritte>"` wiederholt einzelne Schritte ab dem Schnappschuss, etwa nach einem ✘ oder beim Entwickeln.
* Statt fester Pausen warten die Skripte auf den Zustand und holen den Status selbst ab, statt auf den nächsten Tick zu
  warten.
* Englisch (`CFM_LANG=en`) laufen vor einem Release nur noch die Grundschritte und die Schritte mit geänderten Texten. Die
  Prüfungen suchen IDs und Werte, die in beiden Sprachen gleich sind.

**Entfallen:** die Prüfungen der Übergänge vor 0.9.2 (DG1.10).

**Folge:** Ein Schritt darf nur voraussetzen, was die Grundschritte oder seine eigene Gruppe herstellen.

### <a id="dt2"></a>DT2 · Site-Daten

#### <a id="dt2.1"></a>DT2.1 · Lokale Site anlegen und hochladen

*2026-09-14 · technisch, nicht abgefragt*

`tools/new-site.py` erzeugt ein Overlay aus den Beispieldaten samt `STAND.md` (aktueller Stand, Logbuch mit den neuesten Einträgen oben, nächste Schritte, offene Punkte; ausführliche Analysen in einer `BEFUNDE.md` daneben) und ausgefülltem Bootstrap-Kopf; das Manager-Hostfile enthält nur den Uplink, weil Ports, die es auf dem Gerät nicht gibt, den Apply scheitern ließen. `tools/upload-seed.sh` lädt aus einem Overlay nur `*.rsc` (außer `bootstrap*.rsc`, die per `--bootstrap` einzeln ins Wurzelverzeichnis geht), `authorized_keys.<user>` und `hosts/`, `roles/`, `lib/`, `meta/` – die Site-Daten (Dateien direkt in `work/` und `work/hosts/`) seit DT2.2 nur mit `--site`; Notizen (`STAND.md`, `BEFUNDE.md`) und CSV-Listen bleiben lokal (vorher landeten sie in `work/` und damit in jedem Release). `meta/inventory.rsc` geht nur mit `--seed-inventory` hinüber, weil das Inventar nach dem ersten Aufsetzen auf dem Manager lebt. Dateien werden einzeln mit bis zu drei Versuchen übertragen; ein `sftp`-Batch mit vielen `put` scheiterte im Pilot lautlos.

#### <a id="dt2.2"></a>DT2.2 · Site-Daten führt der Manager

*2026-10-12 · alt D72*

**Frage:** Browser-Bearbeitung und lokales Overlay

**Entscheidung:** Der Manager führt die Site-Daten (wie DG1.2 gedacht): `upload-seed.sh` lädt ohne `--site` nur Framework-Code (`lib/`, `roles/`); `--site` lädt die Site-Daten und nennt vorher, was auf dem Manager anders ist; `--seed-inventory` schließt `--site` ein; `tools/pull-site.sh` holt Site-Daten und Inventar als Sicherung ins Overlay (alte lokale Fassung als `datei~`)

**Verworfen:** Upload mit Prüfsummen-Schutz (Abbruch, wenn auf dem Manager seit dem letzten Upload geändert) · nur Anleitung

**Begründung:** Eine Änderung im Browser darf der nächste Framework-Upload nicht still überschreiben. Site-Daten sind die Dateien direkt in `work/` und `work/hosts/`

**Nachtrag 2026-11-08** (*technisch, nicht abgefragt*): Mit `--site` und Overlay kommen die Hostfiles nur noch aus dem Overlay. Vorher füllte die Vorlage `cfm/work/hosts/` auf, und die Labor-Hostfiles (`ap1.rsc`, `cm1.rsc` …) landeten an einem Standort auf dem Manager und in jedem Release. Dateien direkt in `work/`, die dem Overlay fehlen, ergänzt die Vorlage weiter (meist leere Vorgaben wie `mlag.rsc`, `dns.rsc`), das Skript nennt sie. Mit `--seed-inventory` (Labor, erstes Aufsetzen) bleibt das Auffüllen, die Labor-Overlays bauen darauf.

**Nachtrag 2026-11-06:** `upload-seed.sh` prüft vor dem Upload alles, was hinübergeht, mit `tools/rsc-check.py` und bricht bei einem Fehler ab, ohne etwas hochzuladen (`--no-check` überspringt das). Anlass: Ein Hostfile mit Kommentar im Array-Literal kam auf den Manager, erst `$cfmCheck` meldete den Syntaxfehler – rsc-check kennt die Regel, lief aber nur von Hand und in der CI.

#### <a id="dt2.3"></a>DT2.3 · NetBox: planen und abgleichen

*2026-11-24 · Nutzer (TODO 55)*

**Frage:** Geräte, Verkabelung, Ports, VLANs, Prefixe und Adressen in NetBox planen – und wie verhält sich das zu den
Site-Daten, die nach DT2.2 der Manager führt?

**Optionen (gewählt fett):** Richtung: Einweg-Export cfm → NetBox (nur Doku) · NetBox als Quelle der Site-Daten (bräuchte
eine Ablösung von DT2.2) · **in NetBox planen, Abgleich gegen cfm berichtet, NetBox schreibt nicht** (Nutzer);
Portkonfiguration: **Custom Fields mit dem vollständigen cfm-Profil** (`cfm_port` am Interface, `cfm_port_default` und
`cfm_role` am Gerät), dazu der native 802.1Q-Modus geprüft (Nutzer) · nur Portliste; Auslöser: **nur auf Wunsch, aus
NetBox heraus (Custom Script)** (Nutzer) · regelmäßig; Umfang: **auch VLANs, Prefixe und alle konfigurierten Adressen**
(Nutzer); Ablauf: **im NetBox-Container, SSH zum Manager** (Nutzer) · HTTP-Dienst auf einem anderen Host; Tunnel:
**als NetBox-Tunnel** (ab 3.7) (Nutzer) · nur Interfaces; abgeleitete Adressen (Router .250+id, VIPs, Onboarding):
**in NetBox planen** (Nutzer) · nur anzeigen; Start: **einmaliger Import cfm → NetBox** (Nutzer); Zugangsdaten: **im
Container** (Nutzer) · Vault

**Umsetzung (Baustein 1, *technisch, nicht abgefragt*):** Die Site-Daten sind RouterOS-Skripte (Schleifen in
`vlans.rsc`, Hostfiles dürfen zentrale Daten überschreiben) und lassen sich außerhalb von RouterOS nicht zuverlässig
auswerten. Deshalb wertet der Manager sie selbst aus: `$cfmNetbox [ver=N]` (`lib/mgr-netbox.rsc`, Standard letztes
Release) schreibt `state/netbox.json` (VLANs mit Netz und Gateway, Leases mit Adresse, WireGuard, Inventar) und je Gerät
`state/<name>/netbox.json` (Hostfile, Ports mit aufgelöstem Profil wie `$cfmShow`, Bond-Slaves, MLAG; Daten je Gerät neu
geladen). Das Ist kommt aus dem, was der Manager ohnehin sammelt: `status.dat` (Seriennummer, Modell, Nachbarn) und
`export.rsc` (Adressen, Bridge-Ports und -VLANs, Bonds). Neu meldet der Agent seine Ethernet-Ports (`eth`, seit 2026-11-25 auch das Routerboard-Modell `rb`, weil `board-name`
beim hAP ax² nur „hAP ax²“ ist und die Device-Type-Library `C52iG-5HaxD2HaxD-TC` führt), weil der
Export nur Ports mit eigener Einstellung nennt. `tools/netbox-abgleich.py` liest NetBox per REST (oder einen gespeicherten
Plan) und berichtet je Bereich Abweichungen und Hinweise; Kabel dreifach (NetBox ↔ Hostfile `links` ↔ LLDP/MNDP), Ports
nach Profil und aufgelöstem 802.1Q-Ergebnis, ein vom Soll abweichendes Gerät nur als Hinweis (Release ausstehend).
`:serialize` schreibt Ziffern-Strings als Zahl (`"10"` → `10.000000`); das Tool liest solche Werte als Text. Labor:
`e2e.sh` Schritt 14, Tests `tools/netbox-abgleich-test.py`. Offen: Vorschlag für Hostfiles als eigene Datei (TODO 55)

**Start-Import (Baustein 2, 2026-11-25, *technisch, nicht abgefragt*):** `tools/netbox-import.py` baut aus denselben
Daten einen Plan im Format, das der Abgleich aus NetBox liest (`plan_from_cfm`). Damit gilt als Prüfung: Plan aus cfm
gegen dasselbe Soll/Ist ergibt keine Abweichung (Tests, `e2e.sh`). Geschrieben wird per REST mit eigenem Token mit
Schreibrecht, nur nach `--schreiben`, sonst Probelauf. Vorhandenes in NetBox wird weder geändert noch gelöscht, nur
leere Felder werden gefüllt, damit ein Import in eine schon teilweise gepflegte NetBox nichts überschreibt und
wiederholbar ist. Ports, die `portDefault` erben, bekommen kein `cfm_port` (sonst wäre eine spätere Änderung des
Standards in NetBox wirkungslos). Eine Adresse auf mehreren Routern (VIP) ist in NetBox nur einem Interface
zuordenbar, deshalb nicht zugeordnet mit Rolle VRRP. Kabel kommen aus `links`, sonst aus LLDP/MNDP, nur zwischen
Geräten im Inventar.

**Aus NetBox (Baustein 3, 2026-11-25, *technisch, nicht abgefragt*; Rahmen vom Nutzer: Container, SSH, lesender User):**
`global.rsc` `netbox`={"from"=…} legt auf dem Primary-Manager den User `cfm-netbox` an (Gruppe `ssh,read`, nur per Key
aus `authorized_keys.cfm-netbox`, nur von `from`) und das Skript `cfm-netbox-run` mit `dont-require-permissions`, das
`$cfmNetbox` für das letzte Release startet – nach dem Muster von `cfm-cert`/`cfm-cert-pull` (DS3.6). Das Skript gibt
die Dateien gleich mit aus (`$cfmNetboxOut`, `/file/read` in Stücken zu 30 000 Bytes), ein SSH-Aufruf genügt. SFTP
bräuchte die Policy `ftp` (= Schreibrecht), `/file/read` lehnt RouterOS für einen User mit nur `read` ab („not enough
permissions“, Labor 2026-11-25), `/file/get` liest nur ~60 KB (`export.rsc` eines Managers hat ~500 KB). Nur auf dem Primary, weil dort der Status der Geräte liegt. Das Custom Script
liest den Plan über das ORM (kein Token im Container) und ruft für Soll, Ist und Abgleich `netbox-abgleich.py` auf, das
im Container liegt; so gibt es die Logik nur einmal. Die ORM-Abbildung ist gegen den REST-Weg getestet.

#### <a id="dt2.4"></a>DT2.4 · NetBox: Ist regelmäßig nachziehen

*2026-11-26*

**Frage:** Nach dem Start-Import (DT2.3) soll NetBox den Ist-Zustand regelmäßig zeigen, ohne die Planung zu überschreiben

**Entscheidung:** Modus `--ist` in `tools/netbox-import.py` (kein eigenes Tool): pflegt nur Ist-Felder als eigene Custom Fields (`cfm_ist_ros`, `cfm_ist_seen` am Gerät, `cfm_ist_nachbar` am Interface; leere Seriennummer), schreibt nur Änderungen, zeigt neue Objekte (Probelauf des Imports) und Abweichungen des Plans (Bericht von `netbox-abgleich.py`); `--plan-uebernehmen` legt Neues an und füllt leere Plan-Felder, abweichende Plan-Werte bleiben (Nutzer, 2026-11-26)

**Verworfen:** alles aus cfm nachziehen (NetBox wäre nur ein Spiegel, widerspricht Variante C) · eigenes Tool `netbox-sync.py` · Ist in Journal-Einträgen oder Tags

**Begründung:** Gemeinsamer Code mit dem Start-Import und dem Abgleich; Ist und Plan bleiben in getrennten Feldern unterscheidbar. Offen: abweichende Plan-Werte auf Wunsch überschreiben, Lauf aus dem Custom Script (geplanter Job), Gegenrichtung NetBox → Site-Daten (TODO 55). Tests `netbox-import-test.py` (Ist-Felder). TODO 55

#### <a id="dt2.5"></a>DT2.5 · NetBox: Plan als Vorschlag für die Site-Daten

*2026-11-26*

**Frage:** Wie kommen neue oder geänderte Plan-Daten aus NetBox in die cfm-Config, ohne DT2.2 (NetBox schreibt nicht in die Site-Daten) aufzugeben?

**Entscheidung:** Eigenes Tool `tools/netbox-uebernahme.py` beim Admin: Plan aus NetBox (REST oder gespeicherter Plan) gegen ein Site-Overlay als unified diff, `--schreiben` ändert das Overlay lokal, `--diff-datei` legt ihn als Datei ab; Hostfiles (`ports` aus `cfm_port`, `portDefault`, `links` aus Kabeln zwischen cfm-Geräten), `leases.rsc` (Adressen mit DNS-Namen und MAC, die keinem cfm-Gerät gehören), `vlans.rsc` (neue VLANs nur als Kommentar); nichts wird gelöscht, Dateien als Text bearbeitet (Kommentare, Reihenfolge bleiben) (Nutzer, 2026-11-26)

**Verworfen:** nur Patch-Datei ohne `--schreiben` · NetBox erzeugt die Dateien (Variante B) · Lauf im Custom Script mit Schreiben ins Overlay

**Begründung:** Der Admin sieht den Vorschlag als Diff und übernimmt ihn bewusst (`upload-seed.sh --site`, Release). Lease-MAC: NetBox kennt MACs nur am Interface; was der Start-Import anlegt, trägt sie in der Beschreibung. Grenzen: neue Geräte, Bonds/MLAG, WireGuard und Zonen/DHCP neuer VLANs bleiben Handarbeit; eine Lease, die das VLAN wechselt, nur als Hinweis. Tests `netbox-uebernahme-test.py` (9). TODO 55

#### <a id="dt2.6"></a>DT2.6 · NetBox: Netze mehrerer Standorte in einer VRF

*2026-11-28 · Nutzer, Start-Import am zweiten Standort*

**Frage:** Beide Standorte nutzen dieselben Netze für Onboarding (VLAN 88) und WireGuard-Admin. Der Start-Import suchte
Prefixe und Adressen ohne VRF und hätte die Adressen des zweiten Standorts auf die Objekte des ersten gelegt (Rolle
geändert); doppelte Adressen in der globalen Tabelle lehnt NetBox ab. Wie trennen?

**Optionen (gewählt fett):** VRF je Standort für alle Netze · **nur die gemeinsam genutzten Netze je Standort in eine
VRF** · Import ohne diese Netze

**Entscheidung:** `netbox-import.py --vrf <name> --vrf-netz <cidr>` (mehrfach): Prefixe und Adressen in diesen Netzen
sucht und legt der Import in der VRF an (legt sie an, `enforce_unique`), alle anderen in der globalen Tabelle
(`vrf_id=null`). Ohne die Option überspringt er einen globalen Prefix einer anderen Site samt seinen Adressen und nennt
die Option. Der Abgleich (REST und Custom Script) liest die Adressen eines Prefix nur aus dessen VRF – braucht keine
Option.

**Begründung:** Nur zwei Netze überschneiden sich; alles andere bleibt global und wie bisher. Der Abgleich leitet die
VRF aus den Prefixen der Site ab, so findet er ohne Einstellung die richtigen Adressen, auch für den ersten Standort,
dessen Netze global bleiben. Tests `netbox-import-test.py` 22, `netbox-abgleich-test.py` 38. TODO 55

#### <a id="dt2.7"></a>DT2.7 · NetBox: Geräte außerhalb von cfm, Ports ohne Ethernet

*2026-11-28 · Nutzer*

**Frage:** NetBox führt auch Server und NAS (keine cfm-Geräte), und Typen der Device-Type-Library bringen Ports mit, die
RouterOS nicht als Ethernet meldet (USB des hEX als `lte`). Der Abgleich meldete beides als Abweichung.

**Entscheidung:** Ein Gerät ohne `cfm_role`, das nicht im Inventar steht, ist ein Hinweis („Gerät außerhalb von cfm“),
mit `cfm_role` bleibt es eine Abweichung. NetBox-Interfaces, die cfm nicht meldet und deren Typ kein Ethernet ist
(Kupfer, SFP/QSFP …), bleiben in NetBox und sind aus dem Abgleich ausgenommen, auch beim Profil; meldet cfm sie
einmal (z.B. ein USB-Netzwerkadapter), zählen sie (Nutzer: USB-Ports samt Verbindungen wie dem Stream Deck sollen in
NetBox abbildbar bleiben).

**Verworfen:** Fremdgeräte weiter als Abweichung; das USB-Interface in NetBox löschen (kommt mit jedem neuen Gerät des
Typs wieder).

*Nachtrag 2026-12-08 (TODO 112, Nutzer: einfache Teile in 0.9.1):* Der Vergleich Nachbar ↔ Kabel ignoriert Groß- und
Kleinschreibung, ein Nachbar passt zum Gerät auch über das erste Label seines DNS-Namens (LLDP `host.example.org:LAN` =
NetBox `host`/`lan`). Endet ein Kabel in NetBox an einem Rear-/Front-Port (Patchfeld) oder einer Circuit-Termination,
nennt der Abgleich das als Hinweis statt „in NetBox kein Kabel“ (REST und Job *cfm-Abgleich* gleich); dem Weg durchs
Patchfeld folgt er nicht. Kabel zu Fremdgeräten legt der Import erst in 0.9.2 an (TODO 112).

*Nachtrag 2026-12-17 (TODO 112, Nutzer: auch über die MAC, für 0.9.2 und 1.0):* Der Import legt Kabel zu Geräten
außerhalb von cfm an, die schon in NetBox stehen (ohne `cfm_role`, an der Site): über `links` oder LLDP/MNDP mit
derselben Namensregel, genau ein Interface mit dem gemeldeten Namen; sonst – und bei Nachbarn ohne Identität – über die
MAC am NetBox-Interface (bis 4.1 `mac_address`, ab 4.2 MAC-Objekte; Filter `mac_address`). Nur eindeutige Treffer, beide
Enden frei; mehrere Nachbarn an einem Port: kein Kabel, Hinweis. Geräte legt er nicht an. Umschaltbare Ports: `$cfmNetbox`
liefert das aufgelöste `alt`-Profil (`portAlt`); steht der Port darin, meldet der Abgleich Info statt „Release noch
nicht angewendet?“. Import und `--overwrite` nehmen weiter das Soll.

#### <a id="dt2.8"></a>DT2.8 · Ist-Felder als Job in NetBox

*2026-11-29 · Nutzer (TODO 55)*

**Frage:** `netbox-import.py --ist` braucht einen Timer und ein Token mit Schreibrecht. Geht es in NetBox selbst?

**Entscheidung:** Zweites Custom Script *cfm-Ist* in `tools/netbox/cfm_abgleich.py`: Soll und Ist wie der Abgleich
(User `cfm-netbox`, nur lesend), die Werte aus `ist_soll` von `netbox-import.py`, geschrieben über das ORM (mit
`snapshot()` fürs Änderungsprotokoll) nur bei Änderung. Neue Objekte legt es nicht an. Planbar als wiederkehrender Job
(*Recurs every*); ohne Commit ein Probelauf.

**Begründung:** Kein zusätzliches Token im Container, dieselbe Berechnung wie der REST-Weg (Test: gleiche Änderungen,
danach keine mehr; `cfm_abgleich-test.py`), NetBox plant und protokolliert die Läufe selbst.

#### <a id="dt2.9"></a>DT2.9 · NetBox: Bonds, MLAG und Tunnel übernehmen, Plan-Werte auf Wunsch überschreiben

*2026-12-01 · Nutzer (TODO 55, Rest)*

**Frage:** Die Übernahme NetBox → Site-Daten (DT2.5) ließ LAGs und Tunnel aus. `--plan-uebernehmen` füllte nur leere
Plan-Felder; nach einem Umbau, der zuerst in cfm passierte, blieben die alten Werte in NetBox als Abweichung stehen.

**Entscheidung:** (1) **Bonds:** Eine LAG mit Mitgliedern wird im Hostfile ein Eintrag unter `bonds` (`slaves` aus den
Mitgliedern, übrige Schlüssel eines vorhandenen Eintrags bleiben). Ihr `cfm_port` kommt unter `ports`. Mitglieder
unter `ports` nennt ein Hinweis. (2) **MLAG:** Eine LAG gleichen Namens an beiden Knoten eines Paars aus `mlag.rsc` ist
ein MLAG-Bond. Neue oder abweichende Bonds kommen als `:set`-Zeile ans Ende von `mlag.rsc`, so bleibt das Array oben
unberührt. Eine neue `id` (mlag-id) ist die höchste des Paars plus eins; ein Kommentar darüber sagt, dass sie zu prüfen
ist. `peer-<Paar>` wird nur verglichen. (3) **Tunnel:** Ein `wg-site-<standort>` nur in NetBox kommt als
auskommentierter `:set`-Vorschlag nach `wireguard.rsc` (pubkey und Netze kennt NetBox nicht), den `endpoint` liefert die
outside IP der Termination. (4) **Überschreiben:** `netbox-import.py --ueberschreiben` ersetzt abweichende Plan-Werte
durch die aus cfm (`cfm_role`, `cfm_port_default`, `cfm_port`, 802.1Q, LAG, DNS-Name, Rolle und Interface einer Adresse,
primary IPv4), nur zusammen mit `--schreiben` bzw. `--ist --plan-uebernehmen`, sonst als Probelauf. Jede Ersetzung
steht als `≠ alt -> neu` im Bericht. Die Seriennummer bleibt (Ist, DT2.4).

**Verworfen:** MLAG-Bonds direkt im Array von `mlag.rsc` umschreiben (verschachtelte Literale, Kommentare) · Tunnel
aktiv eintragen (ohne pubkey ein Prüffehler) · eine mlag-id aus einem Custom Field (NetBox hat keins, ein neues Feld
nur dafür lohnt nicht) · Überschreiben als Standard.

**Begründung:** Die Übernahme bleibt ein Vorschlag, den der Admin liest (DT2.2). `:set`-Zeilen sind gültiges RouterOS,
lassen sich im Diff leicht prüfen und wie in `leases.rsc` von Hand einarbeiten. Überschreiben ändert die Planung in
NetBox und soll deshalb eine bewusste Entscheidung sein. Tests: `netbox-uebernahme-test.py` (15),
`netbox-import-test.py` (24).

#### <a id="dt2.10"></a>DT2.10 · Konfigurations-Wizard für neue Standorte

*2026-12-06 · Nutzer (TODO 113)*

**Frage:** Wie kommen neue Nutzer ohne Handarbeit an den Beispieldaten zu einer lokalen Site für ein frisches
Deployment?

**Optionen (gewählt fett):** Form: Python-CLI · **lokale HTML-Seite** (Nutzer) · `new-site.py` erweitern; Umfang: nur
Kern · **Kern plus WLAN, weitere Funktionen als Hinweis mit Kapitel im Admin-Guide; was einfacher einzubauen als zu
beschreiben ist, gleich im Wizard** (Nutzer) · möglichst vollständig; Ausgabe: **ZIP-Download mit `wizard.json`**
(Nutzer) · File System Access API · beides; zwei Generatoren: **beide behalten, Paritätstest, `new-site.py` liest
zusätzlich `wizard.json`** (Nutzer: niedrigschwelliger Einstieg ohne Python; später prüfen, ob der JS-Generator durch
`new-site.py` ersetzt wird) · nur `new-site.py --from` · `new-site.py` ablösen; Tests: **Browser-Test, Paritätstest,
e2e im CHR-Labor** (Nutzer)

**Umsetzung (*technisch, nicht abgefragt*):** `tools/wizard/site-wizard.html` ist eine einzelne Datei ohne Netz und ohne
Bibliotheken, gebaut von `tools/wizard/build.py` aus `wizard.js` und den Vorlagen des Repos (Beispieldaten aus
`cfm/work`, Inventar-Kopf, `STAND.<lang>.md`, `bootstrap-manager.rsc` je Sprache ausgefüllt), deshalb wie
`install.html` im Repo und im Pre-Commit-Hook mit `--check`. Oberfläche in beiden Sprachen in derselben Datei (Texte
`WIZnnn` aus `cfm/i18n/<lang>.tsv`), umschaltbar; die Sprache der Site wählt man getrennt davon. Das ZIP schreibt die Seite
selbst (unkomprimiert, CRC32), damit kein Code aus dem Netz nötig ist. Die Site-Dateien entstehen wie bei `new-site.py`
aus den Beispieldateien, deren Kopfkommentare erhalten bleiben; die Datenblöcke (`cfmVlans`, `cfmInv`, `ssids`,
Hostfiles) schreibt der Generator neu, einzelne Werte in `global.rsc` und `wifi.rsc` ersetzt er. `policy` in
`global.rsc` und das Profil `trunk-ap` kürzt er auf die Zonen, die die Site hat (`mgmt`, `onboard` und die der VLANs) –
eine Zone ohne VLAN lehnt `$cfmCheck` ab (CHK071, CHK130, CHK132; Befund im ersten Labor-Lauf, `rsc-check` sieht das
nicht). `wizard.json` trägt
Version, Datum und alle Antworten; mit demselben Datum erzeugen beide Generatoren byteweise dieselben Dateien.

**Begründung:** Der erste Schritt soll ohne Python, Git und Shell gehen (Download, Doppelklick). Die Vorlagen kommen beim
Bauen aus dem Repo, damit der Wizard nicht hinter den Beispieldaten zurückbleibt; der Paritätstest hält beide
Generatoren gleich.

#### <a id="dt2.11"></a>DT2.11 · Wizard: Bestandsgeräte aus Export oder NetBox

*2026-12-06 · Nutzer (TODO 113)*

**Frage:** Woher kennt der Wizard die Geräte eines laufenden Geräteparks?

**Optionen (gewählt fett):** **dem Admin vorschlagen: `/export terse` der Geräte oder, falls vorhanden, NetBox, sonst
alles im Dialog** (Nutzer); NetBox: über `netbox-adopt.py` ins neue Overlay · direkt per API aus dem Browser (CORS) ·
**JSON-Export einlesen** (Nutzer); Exportwerkzeug: **ein Modul als Custom Script und als `tools/netbox-export.py`**
(Nutzer) · nur CLI · nur Custom Script

**Umsetzung (*technisch, nicht abgefragt*):** Aus einem `/export terse` (auch mehrere Dateien auf einmal) liest der
Wizard Identity, Modell und Seriennummer aus dem Kopf, Ethernet-Ports, Bridge-Ports mit PVID und Bridge-VLANs, die
MGMT-Adresse (Adresse im MGMT-VLAN). Uplink und Gegenstelle wählt der Admin, ein Export nennt sie nicht. Daraus wird je Port ein Profil vorgeschlagen, wie Admin-Guide 7.3 es verlangt: `trunk` bei getaggten VLANs ohne
PVID-Wechsel, `hybrid:<pvid>` bei getaggten VLANs mit eigener PVID, `access:<vid>` sonst; das Gerät bekommt den Zustand
„Bestand“. Der NetBox-Export schreibt dasselbe Format wie der Wizard (`wizard.json`, Teil `devices` und `vlans`, Quelle
`netbox`), sodass er wie eine gespeicherte Sitzung eingelesen wird. Das Modul liest NetBox als Custom Script über das
ORM, als CLI über REST mit lesendem Token (wie DT2.3).

**Begründung:** Ein gemeinsames Format für Sitzung und NetBox-Export braucht im Wizard nur einen Einlesepfad. Ein
Browser-Zugriff auf NetBox bräuchte eine CORS-Freigabe und ein Token in der Seite.

### <a id="dt3"></a>DT3 · Browser-Werkzeuge

#### <a id="dt3.1"></a>DT3.1 · Editor im Browser: Lesezeichen für WebFig

*2026-10-12 · alt D73*

**Status:** ergänzt durch DT3.2 (2026-10-22): Der Code liegt jetzt auf dem Gerät (`web/`, mit dem Release verteilt) und wird über ein festes Lade-Lesezeichen „cfm“ per REST geladen; die vollständigen Lesezeichen bleiben als Rückfall.

**Optionen (gewählt fett):** **Lesezeichen für WebFig (`tools/editor/`): läuft in der WebFig-Seite des Managers und spricht die REST-API derselben Adresse an** · Userscript (Browser-Erweiterung) · Container auf dem Manager · Python-Dienst im Netz · Home-Assistant-Panel; Verbindung: **REST, bis zu den Let's-Encrypt-Zertifikaten über HTTP, danach HTTPS** (das Lesezeichen nutzt die Adresse, unter der WebFig läuft); Umfang: **Bearbeiten und Speichern, Prüfen, Diff zum Release, Probelauf, Release (Ring 0)**

**Begründung:** RouterOS liefert über `www` keine eigenen Dateien aus, und die REST-API sendet keine CORS-Header (`OPTIONS` → 503). Eine Seite von anderswo darf sie im Browser also nicht aufrufen. „File Share“ (Back To Home) liegt unter `<seriennummer>.routingthecloud.net`, also unter einer anderen Adresse, ist öffentlich und fehlt auf CHR. Ein Skript in der WebFig-Seite läuft dagegen unter derselben Adresse wie `/rest`. Der ganze Editor steckt im Lesezeichen, auf dem Manager ändert sich nichts, und es lädt nichts aus dem Netz. Lesen per `POST /rest/file/get` (`value-name=contents`), Schreiben per `PATCH /rest/file/<id>`, Umlaute als UTF-8. Befehle laufen per `:execute … file=` im Hintergrund, der Editor liest die Ausgabe laufend aus der Datei (REST bricht lange Aufrufe ab). Vor dem Speichern prüft er, ob die Datei inzwischen geändert wurde; danach `:parse`. `lib/` und `roles/` zeigt er nur an (DT2.2), seit DT3.2 auch `web/`. Ein Lesezeichen trägt seinen Stand (build.py), eine neue Fassung ersetzt die alte in der offenen WebFig-Seite (vorher nur wieder eingeblendet – ein ersetztes Lesezeichen wirkte erst nach F5). Verworfen: Installation auf dem Gerät (Skins sind nur JSON, Hotspot-Seiten unter anderer Adresse).

##### <a id="dt3.1.1"></a>DT3.1.1 · Anmeldung der Lesezeichen

*2026-10-15 · alt D73, Teil „Anmeldung“*

**Entscheidung:** Für beide Lesezeichen (auch DU2.2): eigenes Formular (der Passwort-Manager füllt es aus dem WebFig-Eintrag derselben Adresse), geprüft per XHR mit User/Passwort; der Browser merkt sich die Daten und schickt sie bei REST-Aufrufen ohne `Authorization`-Kopf bis zum Schließen mit, auch für das andere Lesezeichen (Merker `cfmRestOk` in `sessionStorage`, ohne Passwort).

**Verworfen:** Passwort nur im Speicher der Seite (bis 2026-10-15, je Öffnen neu bestätigen); nur der Anmeldedialog des Browsers (eigener Passwort-Eintrag `http://<IP>`, nach einem Tippfehler keine neue Abfrage bis zum Löschen der Website-Daten; Hardware); die WebFig-Sitzung mitnutzen (Dateien über `/jsproxy`, Befehle über ein unsichtbares WebFig-Terminal – geht, aber undokumentierte Interna).

##### <a id="dt3.1.2"></a>DT3.1.2 · Promote und Status im Editor, Rückfrage ohne Release-Notiz

*2026-11-16 · Nutzer*

**Entscheidung:** Der Editor ruft neben `$cfmRelease` auch `$cfmPromote` (Auswahl „nächster Ring“, Ring 1 oder 2,
mit Rückfrage) und `$cfmStatus` per Knopf auf. Ist die Release-Notiz leer, warnt er zuerst und releast erst nach einer
eigenen Bestätigung ohne Notiz.

**Begründung:** Der Ablauf Release → Status → Promote ging bisher nur zur Hälfte im Browser, für den Rest musste man
ins Terminal. Eine Version ohne Notiz ist im Archiv, im Git-Hook und im Log nur an der Nummer zu erkennen. Der Befehl
selbst bleibt unverändert (im Terminal ist `msg=` weiter optional). Geprüft im Browser mit nachgebildeter REST-API
(Firefox headless: Knöpfe, Reihenfolge der Rückfragen).

##### <a id="dt3.1.3"></a>DT3.1.3 · Hinweis, wenn eine offene Datei auf dem Manager geändert wird

*2026-12-01 · Nutzer (TODO 102, Rest)*

**Frage:** Seit DN1.3 schreibt `cfm-lease` Leases von außen in `leases.rsc`, auch während die Datei im cfm-Editor
offen ist. Bisher fiel das erst beim Speichern auf (Rückfrage „inzwischen geändert … überschreiben?“), und ein
„Ja“ hätte die neue Lease still gelöscht.

**Entscheidung:** Der Editor fragt alle 15 s nach dem Stand der offenen Datei. Hat er sich geändert, erscheint über
dem Textfeld ein Hinweis: Stand, bei `leases.rsc` „wohl cfm-lease“, und ob eigene Änderungen ungespeichert sind.
Dazu drei Knöpfe: **Unterschiede** zeigt im Ausgabefeld den Zeilen-Diff zwischen dem geladenen Stand und dem
Manager, darunter die eigenen ungespeicherten Änderungen. **Neu laden** übernimmt den Stand des Managers. Eigene
Änderungen gehen dabei nach einer Rückfrage verloren, stehen aber als Diff im Ausgabefeld zum Nachtragen.
**Ausblenden** blendet den Hinweis bis zur nächsten Änderung aus. Speichern ohne Neu laden fragt wie bisher nach und
verweist auf „Unterschiede“. Der Diff liegt als eigene Datei `tools/editor/cfm-diff.js` (Test `cfm-diff-test.py`
mit gjs oder node).

**Verworfen:** Speichern sperren, bis neu geladen ist · nur ein Hinweis ohne Diff · automatisch zusammenführen
(drei Fassungen, Konflikte; für einzelne Zeilen von `cfm-lease` lohnt das nicht).

**Begründung:** `cfm-lease` schreibt selten und nur einzelne Zeilen. Wer gerade `leases.rsc` bearbeitet, soll es
sehen, bevor er speichert, und die neue Zeile nicht verlieren. Geprüft in Firefox headless gegen eine nachgebildete
REST-API (`tools/editor/cfm-editor-browser-test.py`). Nebenbei: Das vollständige Lesezeichen des Editors liegt damit
bei 59 990 von 60 000 Zeichen (TODO 107). `build.py` entfernt dafür auch Kommentare am Zeilenende (nach zwei
Leerzeichen, außerhalb von Zeichenketten), und `build.py --check` prüft im Pre-Commit-Hook, ob die gebauten Dateien zur
Quelle passen: Zwei Änderungen (DU1.6, TODO 103) standen nur in der gebauten Fassung.

##### <a id="dt3.1.4"></a>DT3.1.4 · Kein vollständiges Lesezeichen mehr für den cfm-Editor

*2026-12-03 · Nachtschicht, TODO 107*

**Frage:** Das vollständige Lesezeichen des Editors (Rückfall für Geräte ohne `web/`) lag bei 59 990 von 60 000
Zeichen. Jede weitere Funktion im Editor hätte `build.py` abbrechen lassen.

**Entscheidung (Nutzer):** `install.html` bietet den cfm-Editor nur noch über das Lade-Lesezeichen „cfm“ (DT3.2) an.
`build.py` prüft für ihn nur noch die Grenze der Fassung fürs Gerät (`web/cfm-editor.js`, 60 KB wegen `/file get`).
cfm-Monitor und cfm-DNS behalten ihr vollständiges Lesezeichen, weil sie weit unter der Grenze liegen.

**Begründung:** Alle Manager haben `web/` seit DT3.2. Ein Manager mit älterem Stand bekommt den Editor mit dem
nächsten Framework-Upload.

**Verworfen:** eine Verkleinerung in `build.py`, die Zeichenketten und reguläre Ausdrücke kennt (Aufwand und Risiko
für wenige Kilobyte).

#### <a id="dt3.2"></a>DT3.2 · Lade-Lesezeichen „cfm“

*2026-10-22 · alt D91*

**Frage:** Lesezeichen ohne Hantieren (TODO 52): nach jeder neuen Fassung von cfm-Editor/cfm-Monitor musste das Lesezeichen aus `install.html` neu gezogen werden

**Entscheidung:** Ein festes Lade-Lesezeichen „cfm“, einmal angelegt: Anmeldung wie bisher (Formular, XHR, `cfmRestOk`), dann liest es `web/cfm-editor.js` bzw. `web/cfm-monitor.js` per `POST /rest/file/get` vom offenen Gerät und startet sie. `tools/editor/build.py` legt die Fassungen (ohne Kommentarzeilen und Einrückung, unter 60 KB) nach `cfm/work/web/`; sie kommen mit `upload-seed.sh` auf den Manager und mit dem Release zu den Geräten – der Editor zur Rolle `manager`, der Monitor zu `manager` und `capsman` (`cfm/dl/web/`, optional, ohne `/import`). Das Lesezeichen sucht zuerst `cfm/dl/web/` (freigegebener Stand), dann `cfm/work/web/` (hochgeladen, noch nicht freigegeben), jeweils auch unter `flash/`. Liegt nur eine Datei auf dem Gerät, startet es sie gleich. Die vollständigen Lesezeichen bleiben in `install.html` als Rückfall für Geräte ohne `web/` (Nutzer, 2026-10-22)

**Verworfen:** Lesezeichen wie heute mit Hinweis auf eine neue Fassung · Userscript (Violentmonkey/Tampermonkey, Updates aus dem öffentlichen Repo) · Container auf dem Gerät, der die Seite ausliefert und `/rest` durchreicht · Laden über die WebFig-Sitzung (`/jsproxy`)

**Begründung:** Nur dokumentierte REST-API, nichts aus dem Netz, keine Browser-Erweiterung; die Anmeldung braucht es ohnehin für die REST-Aufrufe der beiden Lesezeichen, `/jsproxy` brächte also nichts. Ohne CORS muss der Code auf dem Gerät liegen, dessen WebFig offen ist – deshalb verteilt der Release ihn auch an den CAPsMAN, wenn er nicht der Manager ist (zusammen etwa 50 KB Flash, Switches und APs bekommen nichts). Ein Update kommt so mit dem Framework-Update und geht ringweise wie der übrige Code. `/file get` liest nur etwa 60 KB (Release und Hash-Prüfung des Agents lesen so, die REST-API ebenso) – `build.py` bricht bei einer größeren Gerätefassung ab, `$cfmParseWork` würde sie ablehnen. `tools/pull-site.sh` überspringt `web/` wie `lib/` und `roles/`. Labor: `e2e.sh` Schritte 1, 2 und 14c (Dateien je Rolle); das Lade-Lesezeichen mit nachgebildetem Browser (Node) gegen die REST-API von cm1 (7.24.5): falsches Passwort, Auswahl, Start beider Dateien unverändert, gemerkte und abgelaufene Anmeldung (2026-10-22). Im echten Browser (Firefox 153 ESR, WebFig 7.25, 2026-10-26): Formular, falsches Passwort, Start des Monitors auf dem CAPsMAN, Menü und Editor auf dem Manager, gemerkte Anmeldung.

#### <a id="dt3.3"></a>DT3.3 · cfm auf der WebFig-Login-Seite (geplant)

*2026-11-11 · Plan, noch nicht umgesetzt*

**Frage:** Die cfm-Werkzeuge im Browser ohne Lesezeichen erreichen – „fast wie ein Teil der GUI“ (Nutzer).

**Entscheidung:** Das Branding-Paket (DO1.8) bringt eine eigene WebFig-Login-Seite (`index2.html`, `assets/script.js`,
`assets/style.css` – laut MikroTik-Doku erlaubt) mit: normaler Login plus Knopf „cfm“, der sich an der REST-API
derselben Adresse anmeldet und Editor/Monitor/DNS aus `cfm/dl/web/` vom Gerät lädt (Logik des Lade-Lesezeichens, DT3.2).
Auf dem Gerät, also nach jedem Reset vorhanden; die Lesezeichen bleiben als Rückfall.

**Verworfen:** Code ins eingeloggte WebFig einschleusen (nicht vorgesehen, Skins sind nur JSON) · eigener Dienst auf dem
Gerät (Container) · Userscript im Browser

**Begründung:** Die Login-Seite ist der einzige Ort, an dem RouterOS eigenes JavaScript unter der Adresse des Geräts
ausliefert. Prototyp: `tools/branding/webfig/` (gegen die REST-Attrappe testbar), Plan in [NETINSTALL.md](NETINSTALL.md).

#### <a id="dt3.4"></a>DT3.4 · WLAN-Schild als PDF

*2026-11-12*

**Frage:** Ein Schild fürs Gäste-WLAN (QR-Code, SSID, Passphrase) zum Aushängen; allgemein ein Werkzeug für solche
Schilder als A4-PDF.

**Optionen (gewählt fett):** **erst ein Python-Werkzeug im Repo (`tools/wifi-sign.py`), eine Seite im cfm-Editor
später (TODO 82)** · gleich im cfm-Editor (Browser, Druckdialog) · nur der Editor; Passphrase: **per SSH aus dem
Vault des Managers, sonst verdeckte Eingabe** · nur Eingabe; Inhalt: **zweisprachig de/en**, kein Hinweistext
voreingestellt (`--hint` optional) (Nutzer).

**Begründung:** Die SSID steht in `wifi.rsc`, die Passphrase nur im Vault (`cfm:psk.<Schlüssel>`) – das Werkzeug
liest sie direkt aus `/ppp/secret` (ohne geladene Manager-Bibliothek) und schreibt sie nur ins PDF (Rechte `0600`).
QR-Code mit segno (reines Python, Debian `python3-segno`), Seite mit pycairo (`python3-cairo`) – kein eigener
QR-Encoder. Typ `WPA` deckt WPA2 und gemischt WPA2/WPA3 ab; `SAE` nur bei reinem WPA3, weil ältere Geräte `SAE` im
QR-Code nicht kennen. Tests: `tools/wifi-sign-test.py` (Lesen von `wifi.rsc`, Typ, Maskierung; PDF nur mit beiden
Paketen, in der GitHub Action installiert).

##### <a id="dt3.4.1"></a>DT3.4.1 · WLAN-Schild im cfm-Editor

*2026-11-16 · Nutzer (TODO 82)*

**Frage:** Das Schild aus DT3.4 auch ohne Python-Umgebung, direkt aus dem cfm-Editor: Woher kommt die Passphrase,
und welche stehen zur Wahl?

**Optionen (gewählt fett):** **aus dem Vault, dazu die PPSK-Einträge der SSID wählbar** · nur die Passphrase der SSID
aus dem Vault · Eingabe von Hand

**Entscheidung:** Knopf „WLAN-Schild“ im Editor (Nutzer). Die SSIDs kommen aus der neuesten Version (`$cfmLoadData`,
das, was die Geräte ausstrahlen), die Passphrase per `/ppp/secret/get` aus dem Vault – `cfm:psk.<key>` bzw.
`cfm:ppsk.<key>.<name>`; der Editor läuft ohnehin auf dem Manager mit einem User der Gruppe full. Vorschau als A4-Blatt
(Aufbau wie `tools/wifi-sign.py`: de/en, QR rund 12 cm, SSID, Passphrase in Monospace, Hinweis unten), Druck über den
Druckdialog des Browsers („Als PDF speichern“). Fehlt die Passphrase im Vault, nennt die Seite den `$cfmSecret`-Befehl
und sperrt den Druck. PPSK-Einträge gelten als `WPA` (PPSK nur mit WPA2-PSK).

**Verworfen:** QR-Bibliothek von einem CDN – der Editor lädt seinen Code vom Gerät, aus dem Netz nichts (DT3.2).

**Umsetzung:** Eigener QR-Encoder `tools/editor/cfm-qr.js` (Byte-Modus UTF-8, Stufe M wie segno im Python-Werkzeug,
Version 1–40, Maske nach den Strafpunkten der Norm), `build.py` setzt ihn an der Marke im Editor ein. Test
`tools/editor/cfm-qr-test.py`: der Encoder läuft in gjs, libzbar dekodiert die Matrix (Versionsgrenzen 1–12,
Version 40 voll, Umlaute, alle acht Masken); die WIFI-Zeichenkette gleicht der von `wifi-sign.py`. Dazu einmal von
Hand im Browser (Firefox headless, REST nachgebildet): Vorschau, Druckansicht nur mit dem Blatt, QR-Code aus dem
Screenshot mit zbar dekodiert.

#### <a id="dt3.5"></a>DT3.5 · Kanalplanung im cfm-Editor

*2026-11-20 · Nutzer (TODO 96)*

**Frage:** Kanäle prüfen und einen Vorschlag übernehmen, ohne die Zeile `"radios"` von Hand zu kopieren.

**Optionen (gewählt fett):** **Knöpfe „Kanäle“ und „WLAN-Scan“, Vorschlag per Knopf in `wifi.rsc` im Editor
übernehmen (Speichern bleibt von Hand, Rückweg als Kommentar)** · nur Anzeige · ohne GUI

**Entscheidung:** „Kanäle“ = `$cfmChannels`. „WLAN-Scan“ öffnet eine Leiste (Band, alle EU-Kanäle, letzte Messung, ein
AP) und startet `$cfmWifiScan`; danach je Vorschlag ein Knopf. Übernehmen ersetzt in `wifi.rsc` je AP **nur das
gescannte Band** (die Zeile der 2,4-GHz-Vorschläge nennt nur `"2"` – sonst gingen die 5/6-GHz-Pins verloren), die
übrigen Pins, Listen und `off` bleiben; der alte Eintrag steht als Kommentar `# <Datum> Kanalvorschlag … Rückweg:
"radios"=…` hinter dem Array. Gespeichert wird erst mit Strg+S; Prüfen, Probelauf und Release wie sonst.

**Umsetzung:** `tools/editor/cfm-radios.js` (Eintrag finden ohne Kommentarzeilen und Zeichenketten, kleiner Parser
für `radios`, Werte als Rohtext), `build.py` setzt es ein; Test `tools/editor/cfm-radios-test.py` (node).

## <a id="archiv"></a>Archiv

Abgelöste Entscheidungen, mit ihrer Nummer und dem Text zum Zeitpunkt der Ablösung.

#### <a id="ds3.2"></a>DS3.2 · Admin-SSH-Keys in einer gemeinsamen Datei

*2026-09-17 · alt D35*

**Status:** abgelöst durch DS3.3 (2026-10-04): Keys je Person in einer Datei je User, damit sich ein Key entziehen lässt, ohne die anderen anzufassen.

**Thema:** Persönliche Admin-SSH-Keys

**Optionen (gewählt fett):** Format/Ablage: **`work/authorized_keys`, OpenSSH-Format, eine Zeile je Key** · eigene `.rsc`-Datenstruktur · Secret-Push wie Passwörter (bliebe dann geheim, unnötig für Public Keys); Geltung: **alle Admin-User aus `global.rsc` `users`** · ein Key fest an einen bestimmten User gebunden (bräuchte Datei-je-User oder Spaltenformat); nicht mehr gelistete Keys: **bei jedem Apply entfernen (voll deklarativ, wie VLANs/Profile)** · nur ergänzen, Reste bleiben stehen

**Umsetzung:** `work/authorized_keys` ist optional, kein RouterOS-Skript (kein `/import`), sondern nur Bestandteil des normalen Manifests (Rolle `base` liest die Rohdatei über `cfmDl`). Fehlt sie, bleiben `ssh-keys` unangetastet; ist sie da, gilt sie als vollständiger Sollzustand: `base` schreibt bei jedem Apply für jeden User aus `users` `/user/ssh-keys` komplett neu (kein `comment`-Feld für Teil-Reconciliation vorhanden, daher remove-all + reimport wie beim Manager-eigenen Schlüssel in `mgr-enroll.rsc`). Revocation = Zeile löschen + `$cfmRelease`. Passwort-Login (Secret-Push) bleibt davon unberührt und ist immer zusätzlich möglich, ein kaputter Key sperrt also nicht aus. `$cfmCheck` prüft grob das Zeilenformat, `tools/upload-seed.sh` lädt die Datei wie die übrigen Top-Level-`.rsc`-Dateien mit hoch. Bewusst nicht in `tools/new-site.py` aufgenommen: eine automatisch mitkopierte Datei ohne echten Key wäre bei jedem Apply ein leises "alle Keys entfernen" für jede neue Site.

#### <a id="dw1.1"></a>DW1.1 · CAPsMAN auf dem Config-Manager mit Standby

*2026-09-11 · alt D17*

**Status:** abgelöst durch DW1.5 und DW1.6 (2026-09-27): Der CAPsMAN gehört auf ein Gerät ohne VM- und Host-Abhängigkeit, und statt eines passiven Standbys senden die APs bei einem Ausfall lokal weiter.

**Entscheidung:** Config-Manager + Netwatch

**Verworfen:** folgt VRRP-Master · beide aktiv

**Umsetzung:** Primary-CM ist CAPsMAN. Der Backup-CM rendert dieselbe Config mit `enabled=no`, Netwatch schaltet ihn bei Ausfall des Primary ein. Ein Controller → ein FT-Verbund.

## <a id="alte-nummern"></a>Alte Nummern

Zuordnung der bis 2026-11-03 gültigen Nummern. Teile alter Einträge, die jetzt eigene Unterentscheidungen sind,
stehen mit dabei.

| Alt | Neu | Titel |
|---|---|---|
| D1 | DG2.1 | Verteilung: Pull mit Push-Trigger |
| D2 | DG3.1 | Daten und Reconciler mit Tags |
| D3 | DG1.1 | Datenformat: RouterOS-Arrays |
| D4 | DG1.2 | Source of Truth auf dem Manager |
| D5 | DG2.2 | Explizites Release |
| D6 | DG1.3 | Schichten und lokaler Hook |
| D7 | DM3.1 | Manager-Redundanz: Fallback-Liste |
| D8 | DG2.3 | Schutz vor kaputter Config: Canary-Ringe, Backup, Watchdog |
| D9 | DS1.1 | Zuordnung Gerät ↔ Hostfile |
| D10 | DS2.1 | Rück-Export ohne Secrets |
| D11 | DS2.2 | Secrets per Secret-Push |
| D12 | DS2.3 | Vault im verschlüsselten Manager-Backup |
| D13 | DS2.4 | Externe Sicherung über einen Git-Host |
| D14 | DP1.1 | Port-Profile |
| D15 | DR1.1 | Gateway: VRRP, optional |
| D16 | DR2.1 | Firewall-Zonen über Interface-Listen |
| D17 | DW1.1 | CAPsMAN auf dem Config-Manager mit Standby |
| D18 | DW1.2 | Datapath lokal am CAP mit VLAN-Tag |
| D19 | DW2.1 | WPA2/WPA3 mit FT und 802.11k/v |
| D20 | DT1.1 | Testlabor: CHR in QEMU |
| D21 | DO1.1 | Erstzugriff: Push in die Werks-Config |
| D22 | DO1.2 | Anschlussort: temporärer Onboarding-Port |
| D23 | DO1.3 | Freigabe per Vorab-Registrierung |
| D24 | DV1.1 | Update aus dem Internet beim Onboarding |
| D25 | DS3.1 | Werks-User `admin` automatisch abschalten |
| D26 | DM1.1 | Manager-Funktionen als Module mit Lader |
| D27 | DG2.4 | Archiv und Release-Prüfung |
| D28 | DS1.4 | Identitätsprüfung und Geräteschlüssel |
| D29 | DG3.4 | Probelauf gegen `work/` |
| D30 | DV1.2 | Pakete vom Manager, Neustart nur per Befehl |
| D31 | DR2.2 | Minimale Firewall für Nicht-Router |
| D32 | DW2.2 | WLAN-Ausbau: PPSK, Kanalwahl, vorerst kein Enterprise |
| D33 | DU1.1 | Verkabelung per LLDP und Netzplan |
| D34 | DT1.2 | Prüfskript für RouterOS-Fallen |
| D35 | DS3.2 | Admin-SSH-Keys in einer gemeinsamen Datei |
| D36 | DR4.1 | WireGuard-Fernzugang für Admins |
| D37 | DR1.2 | Routing in der CPU statt im Switch-Chip |
| D38 | DR2.3 | NAT je Zone |
| D39 | DR2.4 | Internet-Freigaben für einzelne Zonen |
| D40 | DP1.2 | Router/Manager als VM mit einer Karte je VLAN |
| D41 | DW1.3 | Bridge der WLAN-Radios am CAP |
| D42 | DM2.1 | Überlappende Manager-Ticks: Job-Sperre |
| D43 | DO2.1 | Bestandsgerät übernehmen, das noch selbst routet |
| D44 | DW1.4 | WLAN-Verkehr über das MLD-Interface (Wi-Fi 7) |
| D45 | DW1.5 | Ort des CAPsMAN: eigene Rolle `capsman` |
| D46 | DW1.6 | Lokaler Fallback der APs |
| D47 | DU2.1 | Clients je AP außerhalb von cfm: API am CAPsMAN |
| D48 | DW2.3 | Wi-Fi 7 (MLO) und 6 GHz |
| D49 | DO2.2 | Nur aufgenommene Geräte ansprechen |
| D50 | DO1.7 | Onboarding hinter einem unverwalteten Switch |
| D51 | DV1.3 | Platz für Pakete auf kleinen Geräten |
| D52 | DV1.4 | Fehlende Pakete am Manager ohne Internet |
| D53 | DW1.7 | Eigene Radios des CAPsMAN-Geräts |
| D54 | DW1.8 | Gast/IoT im lokalen Fallback |
| D55 | DW2.4 | Steering für Clients an schwachen APs |
| D56 | DW3.2 | Kanalplan per Scan |
| D57 | DM2.2 | Gleichzeitige Manager-Ticks: kurz warten |
| D58 | DM3.2 | SFTP blockiert während des Spiegels: wiederholen |
| D59 | DG4.1 | Dateizugriff über den Namen |
| D60 | DW3.3 | Scan über den CAPsMAN |
| D61 | DU1.2 | Effektive Konfiguration und Unterschiede anzeigen |
| D62 | DN1.1 | Feste DHCP-Leases und DNS-Namen aus zentralen Daten |
| D63 | DV1.5 | Eingebautes Update für Geräte mit 16 MB Flash |
| D64 | DW4.1 | Gast-SSID per Home Assistant schalten |
| D65 | DS3.3 | Admin-SSH-Keys je Person |
| D66 | DU4.1 | Benachrichtigungen per HTTP-POST |
| D66, Nachtrag (Felder, `ros`) | DU4.1.1 | Felder `level`/`device`/`message`, neue RouterOS-Versionen |
| D66, Nachtrag 2026-10-11 | DU4.1.2 | Backup-Manager überwacht den Primary |
| D67 | DS2.5 | SFTP-Schlüssel rotieren, Geräte-User auf dem Backup |
| D68 | DG4.3 | Größe der Gerätebibliothek: WLAN-Teil auslagern |
| D69 | DG4.4 | Apply lädt nur geänderte Dateien |
| D70 | DG2.5 | Manifest-Bau mit den Regeln der jeweiligen Version |
| D71 | DS1.5 | RouterOS 7.25: Host-Key-Prüfung des SSH-Clients aus |
| D72 | DT2.2 | Site-Daten führt der Manager |
| D73 | DT3.1 | Editor im Browser: Lesezeichen für WebFig |
| D73, Teil „Anmeldung“ | DT3.1.1 | Anmeldung der Lesezeichen |
| D74 | DP2.1 | Bonds im Hostfile |
| D75 | DP2.2 | MLAG-Paare |
| D76 | DP3.1 | IoT-Isolation über APs und Switches hinweg |
| D77 | DU2.2 | Roaming nachvollziehen ohne Home Assistant |
| D78 | DR2.5 | MNDP ohne Adresse still verwerfen |
| D79 | DU3.2 | Konfig-Änderungen nicht im RAM-Log |
| D80 | DW3.5 | Andere Funknetze im 2,4-GHz-Band |
| D81 | DU1.4 | Geräte schnell finden: `$cfmFind` |
| D81, Teil „Im Browser“ | DU1.4.1 | Suche im Browser: Lesezeichen „cfm-Monitor“ |
| D82 | DN1.2 | DHCP der cfm-Router neben einem fremden Internet-Router |
| D83 | DR2.6 | Admin-PCs außerhalb des MGMT-VLANs hinter cfm-Routern |
| D84 | DR4.2 | WireGuard mit mehreren Routern (VRRP) |
| D85 | DR1.5 | Startender VRRP-Backup: Dienste erst nach 5 s |
| D86 | DR3.1 | WAN-VLAN zugleich Client-Netz |
| D87 | DP1.3 | Vorhandene VLAN-Interfaces unter fremdem Namen |
| D88 | DN2.1 | Zeitquelle der Router |
| D89 | DU1.5 | `$cfmStatus` holt veraltete Stände frisch ab |
| D90 | DW4.2 | Gast-Schalter ohne Unterbrechung der übrigen SSIDs |
| D91 | DT3.2 | Lade-Lesezeichen „cfm“ |
| D92 | DW2.5 | Trennschwelle je Band, auch für Clients mit FT |
| D93 | DN2.2 | NTP-Umleitung je VLAN |
| D94 | DW4.3 | Veraltete Interfaces der CAPs nach einer Regeländerung |
| D95 | DW2.6 | Fremdgerät per MAC in ein anderes VLAN |
| D96 | DU4.2 | „Erledigt“-Meldung für neue RouterOS-Versionen |
| D97 | DR2.7 | Bandbreitenlimit je VLAN |
| D98 | DW1.11 | Neue Master-SSID: Secret-Push nachfassen |
| D99 | DU4.3 | LibreNMS: SNMPv3 und Syslog |
| D100 | DR3.2 | VIP als Gateway trotz Internet-Router im Netz |
| D101 | DN3.1 | DNS der Router: Upstream, Adblock, Ausnahmen, Abfrage-Log |
| D102 | DN3.2 | DNS-Selbstbedienung |
| D103 | DU3.4 | Was über den Syslog geht |
| D104 | DG4.6 | Feature-Module |
| D104, Nachtrag | DG4.6.1 | Nur genutzte Feature-Module hochladen |
| D104, Nachtrag 2 | DG4.6.2 | WLAN-Skripte des CAPsMAN als Rümpfe |

Bisher ohne Nummer (Umsetzungsentscheidungen, Umsetzungsdetails des Onboardings, Punkte „ohne eigene
Entscheidung“ aus den Einleitungen der Runden):

| Bisher | Neu |
|---|---|
| Umsetzungsentscheidungen: Inventar ist Metadatum | DG1.4 |
| Umsetzungsentscheidungen: Erzwungener Apply löscht `bad` | DG2.6 |
| Umsetzungsentscheidungen: Reihenfolge-sensitive Listen | DG3.2 |
| Umsetzungsentscheidungen: Werte nie in Code-Strings einsetzen | DG3.3 |
| Einleitung „Dritte Remote-Runde“: Datei-Existenz nur mit nicht leerem Namen | DG4.2 |
| Umsetzungsentscheidungen: Geänderte Dateien überschreiben statt löschen | DG4.5 |
| Umsetzungsentscheidungen: Manager-Tick einstellbar | DM1.2 |
| Gerätenamen ohne Groß-/Kleinschreibung (TODO 77, 2026-11-07) | DM1.3 |
| Umsetzungsentscheidungen: Sperre `cfmApplyBusy` | DM2.3 |
| Umsetzungsentscheidungen: Gegenrichtung: Zeitstempel `cfmMgrData` | DM2.4 |
| Umsetzungsentscheidungen: Integritätsschutz | DS1.2 |
| Umsetzungsentscheidungen: Geräte-Rückmeldungen nur als Daten | DS1.3 |
| Umsetzungsentscheidungen: Dienst `reverse-proxy` | DS3.4 |
| Umsetzungsentscheidungen, „Zurückgestellt“: WebFig per HTTPS zurückgestellt | DS3.5 |
| Zertifikate einer öffentlichen CA (TODO 25) | DS3.6 |
| Umsetzungsdetails Onboarding: Onboarding-VLAN 88 | DO1.4 |
| Umsetzungsdetails Onboarding: Zweistufiger Push: Probe, dann Reset mit Bootstrap | DO1.5 |
| Umsetzungsdetails Onboarding: Eine Sitzung gleichzeitig, Werksgeräte finden | DO1.6 |
| Umsetzungsentscheidungen: Manager-Bootstrap auf leerer Config | DO3.1 |
| Einleitungen „Straffung und Laufzeit“, „Fünfte Remote-Runde“: Versionsangaben: Präfix `v` und Kanal | DV1.6 |
| Umsetzungsentscheidungen: Rolle `router` mit VRRP | DR1.3 |
| Umsetzungsentscheidungen: Probelauf der Rolle `router` vor dem ersten VRRP | DR1.4 |
| Umsetzungsentscheidungen: Eigene Radios eines Wi-Fi-7-CAPsMAN | DW1.7.1 |
| Einleitung „Dritte Remote-Runde“: `slaves-static` nur bei Bedarf setzen | DW1.9 |
| Einleitung „Dritte Remote-Runde“: Warnung bei `wifi-qcom-ac` | DW1.10 |
| Umsetzungsentscheidungen: Kanalplanung | DW3.1 |
| Einleitung „Dritte Remote-Runde“: Scan und Kanalbericht mit den eigenen Radios des CAPsMAN | DW3.4 |
| Einleitung „Dritte Remote-Runde“: `$cfmStatus`: `bad vN` nur, solange es zählt | DU1.3 |
| Umsetzungsentscheidungen, „Zurückgestellt“: Disk-Logging zurückgestellt | DU3.1 |
| Umsetzungsentscheidungen: `syslog` leer räumt auf | DU3.3 |
| Umsetzungsentscheidungen: Lokale Site anlegen | DT2.1 |
| Umsetzungsentscheidungen: Dateizugriff über den Namen | DG4.1 (in den Eintrag übernommen) |

## <a id="chronik"></a>Chronik

Die Entscheidungen fielen in Runden; hier die Runden mit ihren Einleitungen (Stand des jeweiligen Tages), in
Klammern die alte Nummer.

### Grundentwurf (2026-09-11)

Entscheidungen: DG2.1 (D1), DG3.1 (D2), DG1.1 (D3), DG1.2 (D4), DG2.2 (D5), DG1.3 (D6), DM3.1 (D7), DG2.3 (D8), DS1.1 (D9), DS2.1 (D10), DS2.2 (D11), DS2.3 (D12), DS2.4 (D13), DP1.1 (D14), DR1.1 (D15), DR2.1 (D16), DW1.1 (D17), DW1.2 (D18), DW2.1 (D19), DT1.1 (D20)

Die ersten 20 Entscheidungen fielen interaktiv an einem Tag (damals Abschnitte „Architektur des Frameworks“, „Identität, Secrets, Backups“, „Netzwerk & WLAN“).

### Automatisches Onboarding (Runde 2026-09-12)

Entscheidungen: DO1.1 (D21), DO1.2 (D22), DO1.3 (D23), DV1.1 (D24), DS3.1 (D25), DM1.1 (D26), DO1.4, DO1.5, DO1.6

### Verbesserungsplan, Punkte 3 und 5–9 (Runde 2026-09-12/13)

Entscheidungen: DG2.4 (D27), DS1.4 (D28), DG3.4 (D29), DV1.2 (D30), DR2.2 (D31)

### Verbesserungsplan, Punkte 16 und 17 (Runde 2026-09-13)

Entscheidungen: DW2.2 (D32), DU1.1 (D33)

### Verbesserungsplan, Punkt 4 (Runde 2026-09-13)

Entscheidungen: DT1.2 (D34)

### Hardware-Pilot (Runde 2026-09-17)

Entscheidungen: DS3.2 (D35), DR4.1 (D36)

Erster Einsatz auf echter Hardware: ein CRS418 (Rolle `router,manager`) und ein hAP ax² (Rolle `ap`).

### Planung eines größeren Heimnetzes (Runde 2026-09-17)

Entscheidungen: DR1.2 (D37), DR2.3 (D38), DR2.4 (D39), DP1.2 (D40)

### Hardware-Pilot, Fortsetzung (Runde 2026-09-21 bis 23)

Entscheidungen: DW1.3 (D41), DM2.1 (D42), DO2.1 (D43), DW1.4 (D44)

Befunde am CRS418 (`router,manager`) und an zwei hAP ax² (`ap`). Nicht separat abgefragt, weil technisch begründet; die Alternativen stehen trotzdem dabei.

### WLAN-Stabilität (Runde 2026-09-27)

Entscheidungen: DW1.5 (D45), DW1.6 (D46), DU2.1 (D47), DW2.3 (D48)

### Betrieb aus der Ferne (Runde 2026-09-30)

Entscheidungen: DO2.2 (D49), DO1.7 (D50), DV1.3 (D51), DV1.4 (D52)

### Vorbereitung aus der Ferne (Runde 2026-10-01)

Entscheidungen: DW1.7 (D53), DW1.8 (D54), DW2.4 (D55), DW3.2 (D56), DM2.2 (D57), DM3.2 (D58), DG4.1 (D59)

Die WLAN-Punkte DW1.7, DW1.8, DW2.4, DW3.2 sind gebaut und im Labor nur auf Darstellung und Prüfung getestet (CHR hat keine Radios); alle sind standardmäßig aus und werden vor Ort eingeschaltet und geprüft. Stand 2026-10-13: DW1.7 auf Hardware eingeschaltet (hAP be³, Client-Test offen), DW3.2 auf Hardware gelaufen (über den CAPsMAN, DW3.3; Pins danach zweimal neu gesetzt), DW1.8 weiter aus; DW2.4 seit 2026-10-17 auf Hardware eingeschaltet (5 und 6 GHz, mit `kick`), Auswertung offen.

### Zweite Remote-Runde (2026-10-02/03)

Entscheidungen: DW3.3 (D60), DU1.2 (D61), DN1.1 (D62), DV1.5 (D63), DW4.1 (D64)

Aus der Ferne gebaut. Labor: DU1.2/DN1.1 in `e2e.sh` Schritt 9, DV1.5 in Schritt 13e (Update vom Spiegel), DW4.1 in Schritt 14. Hardware (2026-10-03, neun Geräte, vier APs an einem hAP be³ als CAPsMAN): DW3.3 (Scan mit Pin-Vorschlag und Zeile „Aktuell“), DU1.2 (`$cfmShow`, `objects=yes` am Manager, `$cfmDiff`), DV1.5 (hEX über den Spiegel auf 7.24.5) und DW4.1 (Gast-SSID aus); DN1.1 wirkt nur auf Geräten mit Rolle `router`.

### Dritte Remote-Runde (2026-10-04)

Entscheidungen: DS3.3 (D65), DW1.9, DW1.10, DW3.4, DU1.3, DG4.2

Aus der Ferne gebaut, Labor: DS3.3 in `e2e.sh` Schritt 14e. Dazu technisch: DW1.9, DW1.10, DW3.4, DU1.3. Hardware (2026-10-04, neun Geräte): DS3.3 ohne Änderung an den vorhandenen Keys übernommen (gleiche Fingerprints), Scan und Kanalbericht mit den drei Radios eines hAP be³ als CAPsMAN. Im Labor gefunden und behoben: DG4.2.

### Vierte Remote-Runde (2026-10-08)

Entscheidungen: DU4.1 (D66), DS2.5 (D67)

Aus der Ferne gebaut, Labor: DU4.1 in `e2e.sh` Schritt 14f (Empfänger `tools/chr-lab/notify-sink.py`), DS2.5 in Schritt 14g. Beim Sichten gefunden: Der Backup-Manager hatte keine Geräte-User `cfmd-<name>` – nur `$cfmEnroll` legte sie an, und zwar auf dem Primary; der Spiegel übertrug weder `meta/keys/` noch die User. Die im Admin-Guide beschriebene Lage „Primary fällt aus → Geräte ziehen vom Backup“ scheiterte damit an der SFTP-Anmeldung (ungetestet; `e2e.sh` prüfte nur den Spiegel). Behoben mit DS2.5 – nach der Beförderung. Im Labor zeigte sich dabei, warum ein unbeförderter Backup gar nicht ausliefern darf: Mit freigeschalteten Usern holte sich ein Gerät, dessen Primary gerade blockiert war (Spiegel-Sync, DM3.2), das ältere, aber gültig signierte Manifest vom Backup (cm1 wandte v6 statt v12 an).

### Straffung und Laufzeit (2026-10-11)

Entscheidungen: DG4.3 (D68), DG4.4 (D69), DV1.6

Anlass: `lib/lib.rsc` lag mit 46 KB bei 77 % der 60-KB-Grenze von `/file get` (DM1.1). Gemessen im Labor (CHR 7.24.5, sw1 mit Rollen switch und router): Ein Apply ohne Änderung dauerte 17–19 s. Davon entfielen etwa 0,1 s auf Import und Abgleich aller Dateien, 3 ms auf `backup save` und 60 ms auf den Export. Der Rest ging in 12 SFTP-Abrufe zu je mindestens 1 s, plus 300 ms Pause je Datei. Ein normaler Lauf ohne Apply dauert 1 s, fast nur der Abruf des Manifests. Beim Sichten gefunden: Die Sperre „je Firmware-Version höchstens ein Neustart“ griff nie, weil die Version den JSON-Umlauf nicht überstand (DV1.6).

### Fünfte Remote-Runde (2026-10-11 bis 13)

Entscheidungen: DG2.5 (D70), DS1.5 (D71), DT2.2 (D72), DT3.1 (D73), DV1.6

Anlass: Vorbereitung des Updates auf RouterOS 7.25 und des Router-Umzugs, dazu der Wunsch, die Konfiguration im Browser zu bearbeiten. Beim Sichten gefunden: Der Handgriff aus TODO 47 lud den neuen Manifest-Bau nur für die Sitzung von `$cfmRelease`. Ein späteres `$cfmPromote` baute die Manifeste wieder mit dem installierten Code, und der kennt `lib/lib-wifi.rsc` nicht. Beim ringweisen Ausrollen hätte das die WLAN-Geräte in Ring 0 und 1 getroffen, solange der Manager (Ring 2) die Version noch nicht hat. Im Labor auf 7.25rc1 gefunden: Der SSH-Client prüft dort Host-Keys (DS1.5). Außerdem meldet 7.25 die Version ohne Kanal (DV1.6).

### Sechste Remote-Runde (2026-10-12)

Entscheidungen: DP2.1 (D74), DP2.2 (D75), DP3.1 (D76), DU2.2 (D77), DM2.4

Anlass: Link-Bündel und Redundanz über zwei Switches (TODO 10, MLAG von Anfang an mitgedacht) und die Trennung von IoT-Geräten über mehrere APs hinweg (TODO 20). Im Labor geklärt: Seit RouterOS 7.22 läuft MLAG an der Bridge und auf jedem Gerät, auch auf CHR (in Software). LACP bündelt im Labor nur mit e1000-Karten mehr als einen Port (virtio meldet keine Geschwindigkeit). Ein Bridge-Filter unterscheidet ungetaggt ankommende Frames nicht nach VLAN, in getaggten Frames erlaubt er keine IP-Matcher, und ob er einen ungetaggt angekommenen Frame als IP sieht, hängt von der Karte ab (Tabelle der [Eigenheiten](ROUTEROS-QUIRKS.md), DP3.1). Bei der Durchsicht der Doku gefunden: `$cfmDiff` zählte `mlag.rsc` nicht zu den gemeinsamen Datendateien (betroffen: keine, keine Zeilen) – behoben, `e2e-mlag.sh` Schritt 4. Beim Review vor dem nächsten Framework-Update einer Site gefunden: Die Sperre `cfmApplyBusy` wirkte nur in eine Richtung (DM2.4).

### Nachbereitung (2026-10-13)

Entscheidungen: DR2.5 (D78), DU3.2 (D79), DW3.5 (D80), DU1.4 (D81), DN1.2 (D82), DR2.6 (D83), DR4.2 (D84), DR1.5 (D85), DR3.1 (D86)

Anlass: Das RAM-Log von APs und CAPsMAN eines Standorts bestand zu über 80 % aus `cfm-drop`-Einträgen und reichte nur etwa 7 h zurück (TODO 50). Verworfen wurde nur, was an das Gerät selbst ging (Chain `input`); den Verkehr der Clients untereinander betrifft die Firewall nicht.

### Code-Review und Folgearbeiten (2026-10-20)

Entscheidungen: DP1.3 (D87), DN2.1 (D88), DU1.5 (D89), DW4.2 (D90), DT3.2 (D91), DW2.5 (D92), DN2.2 (D93), DW4.3 (D94), DW2.6 (D95), DU4.2 (D96), DR2.7 (D97)

Nach dem Code-Review (Befunde und Bereinigung: [DONE.md](DONE.md#verlauf), Code-Review am 2026-10-20) vom Nutzer entschieden.

### Befunde vom Hardware-Update und LibreNMS (2026-10-29)

Entscheidungen: DW1.11 (D98), DU4.3 (D99), DG4.5, DG2.6

Drei „Bekannte Fehler“ vom Update eines Standorts (2026-10-28, [DONE.md](DONE.md#behobene-fehler)) und TODO 54, vom Nutzer entschieden. Technisch dazu: DG4.5, DG2.6.

### Internet-Router im LAN: VIP als Gateway (2026-10-31)

Entscheidungen: DR3.2 (D100)

Anlass: siehe DR3.2.

### DNS der Router (2026-10-31)

Entscheidungen: DN3.1 (D101), DN3.2 (D102), DU3.4 (D103)

Anlass: siehe DN3.1.

### Feature-Module (2026-11-02)

Entscheidungen: DG4.6 (D104)

Anlass: siehe DG4.6.

### Hardware-Test WLAN (2026-11-04)

Entscheidungen: DW1.8.1, DW2.2.1, DP3.1.1, DU2.3

Anlass: Hardware-Test an einem Standort (CRS418 als CAPsMAN, zwei hAP ax², 7.25): Fallback-Kopie fehlte, normale
Passphrase galt mit PPSK nicht mehr, `cfm-iso` zeigte nach `slaves-static` auf alte Interfaces.

### Vorbereitung Rollout: Dock-Port, Spiegel, Pakete (2026-11-05)

Entscheidungen: DP1.4, DU2.3.1; Nachträge DV1.2 (TODO 7), DU4.2 (TODO 64), DU4.1 (Sperre des Notify-Ticks, 2026-11-06), DT2.2 (rsc-check vor dem Upload, 2026-11-06), DP1.4 (Taster: Code und hold-time, 2026-11-06), DP1.4.1 (Schalten aus Home Assistant, 2026-11-06), DU2.1 (API auch am Gerät mit dem Port, 2026-11-06)

Anlass: Rollout an einem Standort mit RouterOS 7.25.1, Backup-Manager und dem Hardware-Test aus TODO 74 (Nutzer,
2026-11-05).

### Hostnamen ohne Groß-/Kleinschreibung, Upload ohne Labor-Hostfiles (2026-11-07/08)

Entscheidungen: DM1.3; Nachtrag DT2.2 (Hostfiles mit `--site` nur aus dem Overlay, 2026-11-08).

Anlass: Befunde an einem Standort – `$cfmPlan host=hap-flur` fand `hAP-Flur` nicht (Nutzer, 2026-11-07), und auf
dem Manager lagen die Labor-Hostfiles der Vorlage (2026-11-08).

### WLAN: WPA3-only und Steering nur per 802.11v getestet (2026-11-08)

Entscheidungen: Nachtrag DW2.4 (802.11v allein reicht nicht, `count` als Zahl). Eigenheit: `0 transition requests
sent` bei `count=unlimited`. Admin-Guide 9.6 (Steering einstellen und prüfen).

Anlass: Test an einem Standort über Nacht und mit einem Rundgang ums Haus (Nutzer, 2026-11-08).

### Backup-Manager leise, Manager nach dem Start, DHCP-Rauschen (2026-11-08 abends)

Entscheidungen: DS2.5.1 (SSH-Sperre am unbeförderten Backup), DM2.1.1 (`cfm-mgr-boot`), DR2.5.1 (DHCP-Discover still).
Bekannte Eigenheit bei den Manager-Ticks übersehen: Scheduler mit `start-time=startup` und Intervall laufen erst
nach dem Intervall.
Nachtrag DM1.1.1 (Module erst lesen, dann setzen) nach dem Rollout am Standort.

Anlass: Befunde vom Ausfalltest des Backup-Managers und vom Dock-Port an einem Standort (Nutzer, 2026-11-08).

### Standortkopplung, DynDNS, Freigaben je Domain und Client, Netinstall-Plan (2026-11-11)

Entscheidungen: DR4.3 (WireGuard-Standortkopplung), DR4.4 (DynDNS-Client), DR2.8 (Freigaben nach Domain), DR2.9
(Freigaben je Client), DO1.8 und DT3.3 (Branding-Paket, Netinstall-Station, cfm auf der Login-Seite – geplant).
Nebenbei: WireGuard-Prüfungen in `lib/mgr-checkn.rsc` ausgelagert (60-KB-Grenze), `/interface/wireguard` in der GC.

Anlass: TODO 15 und 20 sowie der Netinstall-Plan, vom Nutzer in vier Fragerunden entschieden (Nacht auf den
2026-11-11); Umsetzung und Labortests unbeaufsichtigt.

### Fritz!Box-VPN neben der Standortkopplung (2026-11-12)

Entscheidungen: DR3.2.1 (`asymRouting` auch für Netze hinter dem Internet-Router), DR4.3.1 (Standort ohne `pubkey` nur
vorbereitet).

Dazu DT3.4 (WLAN-Schild als PDF, `tools/wifi-sign.py`).

Anlass: Hosts mit der VIP als Gateway waren über das LAN-LAN-VPN der Fritz!Boxen nicht erreichbar. Der Nutzer will
diesen Tunnel behalten, gegen die Standortkopplung messen (A/B) und danach entscheiden (Nutzer, 2026-11-12).

### Kleinigkeiten aus den Rollouts (2026-11-16)

Entscheidungen: DG2.4.1 (`$cfmCheck` gibt aus), DM1.4 (Manager-Module aus `work/`, Sperre nach einem Rollback),
DM3.3 (Tick des Backups ohne geladene Daten), DT3.1.2 (Promote und Status im Editor, Rückfrage ohne Release-Notiz),
DT3.4.1 (WLAN-Schild im Editor).

Anlass: Befunde beim Rollout an beiden Standorten (2026-11-13) und offene Punkte (TODO 78, 82, 83). Der Nutzer
entschied in einer Fragerunde (Laden aus `work/` mit Sperre nach einem Rollback; Passphrase aus dem Vault, PPSK
wählbar) und gab zwei Wünsche zum Editor dazu; Umsetzung und Labortests unbeaufsichtigt.

### Fallback weiterer SSIDs, Kanäle je AP (2026-11-16 bis 19)

Entscheidungen: DW1.12 (weitere SSIDs im Fallback über eigene lokale virtuelle APs, ersetzt DW1.8/DW1.8.1/DW1.9),
DW3.6 (5-GHz-Pool der Vorlage mit DFS), DW3.7 (je AP: Pool, Sendeleistung, Band aus), DW3.8 (Kanalbreite je AP und
Band), DW3.9 (Kanalvorschlag für 5 und 6 GHz); technisch dazu DW1.12.1 (eigene Objekte unter `/interface/wifi` nur mit
`cfm:wfb:`), DW1.12.2 (`cfm-fallback` gleicht `cfm-iso` in jedem Takt ab) und DW3.9.1 (Kanal vor dem Scan lesen).

Anlass: Hardware-Tests an einem Standort (2026-11-16 bis 19): Die Gast-Kopie sendete im Fallback nicht, die
Sendeleistung auf 5 GHz war durch den Pool begrenzt, zwei APs lagen im selben 80-MHz-Block (TODO 72, 84, 85, 87–90,
93, 95). Der Nutzer entschied in Fragerunden vor Ort und am Abend; Umsetzung und Labortests jeweils über Nacht
unbeaufsichtigt, die technischen Nachträge aus den Rollouts am 17. und 18.11.

### Kanalplanung, MLO je SSID, Debug-Log (2026-11-19/20)

Entscheidungen: DW3.9.2 (Kanalvorschlag: Leistung als EIRP, Suche ab dem laufenden Plan, freies Spektrum), DW2.3.1
(MLO je SSID), DU3.5 (WLAN-Debug-Log als Feature), DT3.5 (Kanalplanung im cfm-Editor).

Anlass: Abend an einem Standort (2026-11-19): Altnetz auf die MikroTiks gezogen, Fremd-WLAN abgeschaltet, Scans ohne
Fremdradios (TODO 96). Der Nutzer entschied den Umfang und die Form in drei Fragerunden; Umsetzung, Labortests und
Doku in der Nacht unbeaufsichtigt.

### DFS je AP (2026-11-21)

Entscheidung: DW3.10 (`dfs` = höchste erlaubte CAC, global und je AP, ersetzt `skipDfs`). Nebenbei: Paket-Download des
Managers mit drei Versuchen (`$cfmPkgFetch`, Abbrüche „Bad message“ im Labor), MNDP-Prüfung im Labor mit Diagnose.

Anlass: TODO 92 und die Lücke bei den Kanal-Objekten je AP; der Nutzer entschied Name und Werte in zwei Fragerunden
(positive Formulierung statt doppelter Verneinung, Breaking Change mit Fehler in `$cfmCheck`).

### Zertifikate einer öffentlichen CA (2026-11-20/23)

Entscheidung: DS3.6 (Schlüssel auf dem Gerät, CSR über den Manager, Signer außerhalb von RouterOS mit certbot und
acme-dns).

Anlass: TODO 25 (WebFig und API per HTTPS, DS3.5 zurückgestellt). Der Nutzer stimmte Aussteller und Ablauf am 20.11.
ab, den Transport zwischen Manager und Signer am 23.11.; am selben Tag an einem Standort mit drei Geräten bestanden.

### NetBox-Abgleich (2026-11-24)

Entscheidung: DT2.3 (in NetBox planen, cfm abgleichen; Baustein 1: `$cfmNetbox`, Ethernet-Ports im Agent-Status,
`tools/netbox-abgleich.py`).

Anlass: Wunsch des Nutzers, Geräteinventar, Verkabelung und Portkonfiguration in NetBox zu planen und mit cfm
abzugleichen (TODO 55, Idee seit 2026-10-16). Der Nutzer entschied Richtung, Umfang und Ablauf in zwei Fragerunden und
wollte Baustein 1 vor den weiteren sehen. Baustein 2 (Start-Import, `tools/netbox-import.py`) am 2026-11-25 auf seinen
Wunsch vorbereitet, solange er nicht testen konnte.

### Nachtschicht: Prüfungen, Meldungen, Flottenzustand (2026-11-26)

Entscheidungen: DR1.6 (VRRP-IDs über 255 vorab prüfen), DO1.9 (device-mode in der Probe, Warten auf die Freigabe),
DU4.4 (von BPDU-Guard gesperrte Ports melden), DU4.5 (Flottenzustand im Skript `cfm-fleet` für Home Assistant).

Anlass: offene Punkte 98–101 aus der Doku-Prüfung und vom Pilot-Standort (2026-11-24/25). Der Nutzer wählte die Punkte
für eine Nachtschicht und entschied sie in drei Fragerunden; Umsetzung und Labortests unbeaufsichtigt.

### Leases von außen, NetBox in beide Richtungen (2026-11-26)

Entscheidungen: DN1.3 (feste Leases von außen über das Skript `cfm-lease`, auch aus Proxmox), DT2.4 (NetBox: Ist
regelmäßig nachziehen), DT2.5 (NetBox: Plan als Vorschlag für die Site-Daten).

Anlass: Wunsch des Nutzers, neue Container und VMs ohne cfm-Editor einzutragen (TODO 102), und die Bausteine 4 und 5
der NetBox-Anbindung (TODO 55). Fragen vor dem Bau, Umsetzung und Labortests am selben Tag.

### NetBox am zweiten Standort (2026-11-28)

Entscheidungen: DT2.6 (gemeinsam genutzte Netze mehrerer Standorte in einer VRF), DT2.7 (Geräte außerhalb von cfm und
Ports ohne Ethernet-Typ nur als Hinweis).

Anlass: Start-Import gegen die echte NetBox am zweiten Standort: Beide Standorte nutzen dieselben Netze für Onboarding
und WireGuard-Admin, der Import hätte die Adressen auf die Objekte des ersten Standorts gelegt; Server, NAS und
Nicht-Ethernet-Ports der Device-Type-Library erschienen als Abweichung. Der Nutzer entschied am selben Abend.

### Wi-Fi 7, MLO-Schutz, Dateinamen klein (2026-11-29/30)

Entscheidungen: DW4.3.1 (`cfm-reprov-alle`), DW3.11 (Wi-Fi 7 je AP und Band), DW2.3.2 (eigene Radios des CAPsMAN ohne
MLO), DM1.3.1 (Dateinamen der Geräte klein), DN1.3.1 (gelöschte Gäste, REST-Passwort aus dem Vault), DT2.8 (Ist-Felder
als Job in NetBox).

Anlass: Vorbereitung und Ablauf des MLO-Tests am zweiten Standort (2026-11-29): `cfm-reprov` sah `multi-link-mode`
nicht, die hAP be³ sendeten nur ax, und mit MLO blieben die eigenen Radios des CAPsMAN aus (TODO 48). Dazu die offenen
Reste von TODO 55, 102 und 103. Der Nutzer entschied in Fragerunden am 29.11.; DW4.3.1 und DW3.11 am selben Tag
umgesetzt und auf Hardware geprüft, die übrigen in der Nachtschicht zum 30.11. unbeaufsichtigt.

### Nachtschicht: Kanal-Scan mit DFS, Tabellenköpfe, TLS-Meldung, NetBox (2026-12-01/02)

Entscheidungen: DW3.9.3 (Scan wartet die CAC ab, Messpunkt ohne Netze, Pool mit 52–64), DU1.6 (Tabellenköpfe fett,
in normaler Schreibweise), DS3.6.1 (Meldung bei TLS-Fehler oder baldigem Ablauf),
DT3.1.3 (Hinweis im Editor, wenn eine offene Datei auf dem Manager geändert wird), DT2.9 (NetBox: Bonds, MLAG und Tunnel
übernehmen, Plan-Werte auf Wunsch überschreiben).

Anlass: Hardware-Lauf am ersten Standort am 1.12. (TODO 104, 105) und offene Reste von TODO 25, 55 und 102. Der Nutzer
wählte die Punkte und entschied sie in drei Fragerunden; Umsetzung und Labortests in der Nacht unbeaufsichtigt.

### Nachtschicht: Release vorbereiten, IPv6-Grundgerüst (2026-12-02/03)

Entscheidungen: DT3.1.4 (cfm-Editor nur noch über das Lade-Lesezeichen), DG1.5 (Version des Frameworks,
Prüfung auf Standortdaten), DR5.1 (IPv6-Grundgerüst).

Anlass: TODO 106 (erstes Release am Wochenende), 107 und 13. Der Nutzer wählte die Punkte und entschied sie in zwei
Fragerunden (Präfix, Adressen, Firewall); Umsetzung und Labortests in der Nacht unbeaufsichtigt. Dazu weitere Läufe
für den Wackler cm2 (TODO, Bekannte Fehler): Lauf 7 traf ihn in 14b. Die Diagnose zeigte die Ursache: Der Spiegel des
Backups lief knapp 2 min (Primary gleichzeitig mit einer Release beschäftigt), solange antwortet der SFTP-Server des
Primary keinem weiteren Download, die Wiederholungen des Agenten auf cm2 (zusammen 2 min) liefen ins Leere. Behoben in
`$cfmFetch`: Der Agent eines Backup-Managers wartet zuerst, bis sein eigener Spiegel fertig ist (Sperre `cfmMirBusy`,
höchstens 5 min).

### Versionsschema und Lizenz (2026-12-03)

Entscheidungen: DG1.6 (SemVer ab `0.9.0`, ab `1.0.0` Breaking Changes nur mit neuer MAJOR-Version und Übergang;
Lizenz MPL-2.0), DG1.7 (zweisprachig ab `1.0.0`).

Anlass: TODO 106. Der Nutzer entschied nach der Nachtschicht: MPL-2.0 wie vorgeschlagen, statt der vorgeschlagenen
Kalenderversion SemVer, zum Üben zuerst `0.9.0` als Pre-Release.

Nachtrag: DG1.7 (zweisprachig ab `1.0.0`). Der Nutzer entschied die offene Sprachfrage aus RELEASE.md: Doku und
Framework bis `1.0.0` englisch und deutsch, neue Dokumente ab sofort englisch mit `_de`-Variante. `CONTRIBUTING.md`
ist jetzt englisch, der deutsche Text steht in `CONTRIBUTING_de.md`; Umbau des Bestands als TODO 108. Lizenz auf
Deutsch: Der Nutzer fragte nach einer Lizenz mit amtlicher deutscher Fassung (EUPL-1.2, d-fsl) und blieb bei MPL-2.0;
verlinkt ist eine inoffizielle Übersetzung (SALTO Systems, mit Kopie im Internet Archive). Am 4.12. ergänzt (Nutzer):
Änderungen an der Vorlage sind kein Breaking Change, solange bestehende Sites sie nicht übernehmen müssen (DG1.6);
Log-Meldungen bekommen ein festes Kürzel, der Text dahinter ist frei; Sprache je Site über Varianten aus einem
Release-Skript, nicht über eine Config-Option (DG1.7).

Nachtrag 4.12.: DG1.8 (Nutzer, offene Fragen aus RELEASE.md): cfm wird für Dritte gepflegt – Breaking Changes auch in
`0.x` nur, wenn unvermeidbar, sonst Übergang mit Warnung; Umstellungshinweise in den Notes; Issues nach bestem
Bemühen. Die Namen bleiben auf zwei Ebenen: `mikrotik-fleetmanager` = Gesamtprojekt mit Tools und Schnittstellen, `cfm`
(„config manager“, `cfm:` = „config-managed“) = das Config-Management in der Flotte; `mfm` verworfen.

Nachtrag 4.12.: Ablage der Sprachfassungen umgestellt (Nutzer, DG1.7): `docs/de/` und `docs/en/` mit gleichen
englischen Dateinamen statt `_de`-Suffix; `ERLEDIGT.md` → `DONE.md`, `TESTSTAND.md` → `TEST-STATUS.md`,
`ROUTEROS-EIGENHEITEN.md` → `ROUTEROS-QUIRKS.md`. Wurzel-Dateien behalten `_de`. Links und Pfadangaben in Repo,
Code-Kommentaren und Overlays angepasst; `doc-sync.py` brauchte keine Änderung (Links relativ).

*Nachtrag 4.12. (Nutzer, DG1.7):* Die englische Doku zitiert Meldungen, Ausgaben und Web-Oberflächen schon mit den
künftigen englischen Texten statt deutsch mit Glosse; ein Hinweis oben im Admin-Guide sagt, dass das Framework bis
`1.0.0` deutsch ausgibt. Jedes Paar steht in `docs/GLOSSARY.md` (Abschnitt „Framework output“), die englische
Texttabelle (TODO 108) übernimmt es. Verworfen: deutsch mit Glosse bis `1.0.0` (jede Stelle zweimal anfassen) ·
nur umschreiben ohne Zitat (Ausgabe schlecht wiederzuerkennen).
### Meldungs-IDs und zweisprachiges Release (2026-12-05/06)

Nutzer (Befragung vor der Nachtschicht): `0.9.0` erscheint schon zweisprachig, Meldungen mit ID `cfm-XXXnnn` und
Maschinenwerten direkt hinter der ID, Quelle nur mit Schlüsseln, Generator Pflicht, Tabellen je Sprache und je
Feature-Modul, ein Release-Archiv je Sprache, Katalog statt GLOSSARY-Abschnitt (DG1.7.2). Umgesetzt in der Nachtschicht
5./6.12.: Code, Web-Oberflächen und Labor-Skripte auf IDs, `tools/i18n.py`, `tools/release-build.py`, Admin-Guide 2.8,
Release-Notes in beiden Sprachen; offen: Werkzeuge unter `tools/`, übrige Doku englisch, deutsche Namen zur
Entscheidung (TODO 108).

### Release-Kriterium (2026-12-06)

Nutzer im Gespräch nach der Nachtschicht 0.9.1: Grundsatz ca. ein Tag ohne Befund am Standort; das „ca.“ legt die
Abdeckung der relevanten Funktionen aus, bis hin zu sehr kurz bei einem isolierten Security-Patch; `0.9.0` möglichst
mit voller Abdeckung am Standort (DT1.3).

### Version 0.9.1: NetBox englisch, Werkzeuge und Doku zweisprachig, Port neu laden (2026-12-06)

Nutzer (Befragung vor der Nachtschicht): NetBox-Rest englisch mit Weiterleitung der alten Namen und Umbenennung der
Custom Fields, Version bleibt `0.9.1` (DG1.7.3); übrige Werkzeuge übersetzen, Doku englisch (TEST-STATUS nur
teilweise); TODO 109 nur bei Änderung von `pvid`/`frame-types`, alle Ports mit `hw=yes`, am Management-Port nur warnen
(DP1.5). Technisch dazu und zur Bestätigung: eingebetteter Textblock der Einzeldatei-Werkzeuge, Beschränkung von DP1.5
auf cfm-geführte Ports.

### Konfigurations-Wizard (2026-12-06)

Nutzer (Befragung am Nikolaustag, Branch `dev-0.9.1`): lokale HTML-Seite mit ZIP-Download und `wizard.json`, Kern plus
WLAN, zwei Generatoren mit Paritätstest (`new-site.py --from`), Bestand aus `/export terse` oder NetBox-Export (Custom
Script und CLI aus einem Modul), Onboarding-Plan aus der Topologie mit Zustand je Gerät, Warteschlange am Manager
später (DT2.10, DT2.11, DO2.3; TODO 113, 114).

### DNS-Einträge, VRRP-Ausflug (2026-12-07)

Nutzer (vor der Nachtschicht 7./8.12.): eigene DNS-Einträge zentral in `dns.rsc` unter `records`, Sperren weiter nur
über `adlists`, NXDOMAIN in `records` verworfen (DN3.3, TODO 117); ein kurzer Master-Ausflug wird mit einem zweiten
Lauf von `on-backup` nach 7 s abgefangen (DR1.5.1, TODO 110).

### Release 0.9.0 (2026-12-08)

Nutzer: `v0.9.0` nach dem Kriterium DT1.3 getaggt (Prüfliste am ersten Standort 6.–8.12., zuletzt der tägliche
Reapply) und auf GitHub als Pre-Release veröffentlicht (DG1.6). `dev-0.9.1` danach in `main` zurückgeführt, 0.9.1
entsteht auf `main`. Die Labor-Skripte nennen ihre Prüfungen in 0.9.1 noch deutsch (bekannter Fehler, Übersetzung
danach, TODO 119); `tools/i18n.py` und die Build-Skripte antworten in `CFM_LANG` bzw. der Locale, `--lang` bleibt
dort die Zielsprache (DG1.7.3).

### Onboarding-Warteschlange (2026-12-09)

Nachtschicht für 1.0 (Plan des Nutzers, Schritt 4): `$cfmOnboardQueue` am Manager, Befehle im Onboarding-Plan des
Wizards, Halt bei Fehlern (DO2.4, TODO 114). Nutzer abends: zusätzlich CSV als Quelle (`add file=`), und der Tick
schaltet den Port neu um, statt bei Releases zu warnen; Labor `e2e-onboard.sh fresh queue` 52/52 (7.24.5, 10.12.), Hardware offen.

### DNS zwischen Standorten über den Internet-Router (2026-12-10)

Nutzer: Namen des anderen Standorts lösten über das LAN-LAN-VPN der Fritz!Boxen nicht auf; Ursache im Framework
beheben und gleich umsetzen. `sites` → `"via"="wan"`: DNS-Weiterleitung und DNS-Freigabe am WAN, solange der Standort
keinen `pubkey` hat (DR4.3.2, TODO 122).

### Onboarding-Adresse eines Managers mit MGMT-IP .1 (2026-12-10)

Labor des Nutzers mit dem Wizard-Schnellstart „Router + Manager“: Der Manager nimmt im Onboarding-VLAN den Host-Anteil
seiner MGMT-IP; bei .1 (Router-Manager als Gateway) ist das die Werks-IP 192.168.88.1, die `$cfmOnboard` bei neuen
Geräten anpingt – das Onboarding fand nur sich selbst. Jetzt: Host-Anteil .1 → keine eigene Adresse, wenn die Rolle
router im VLAN schon eine hat (Gateway .250 bzw. .250+routerId), sonst .249. Die alte Adresse räumt der nächste Apply ab.

### Kanal-Scan: Radio an der SRD-Grenze, Band-Hinweis (2026-12-13)

Entscheidung: DW3.9.4 (Radio an der SRD-Grenze zählt bis 23 dBm wie gemessen). Anlass: Am ersten Standort sah ein
Client den cAP auf 5745 nicht, der Scan hielt den Kanal trotzdem (TODO 124). Dazu TODO 120: `$cfmWifiScan` ohne
`band=` nennt den Standard 2,4 GHz. Der Nutzer wählte die Punkte, Umsetzung und Labor in der Nacht unbeaufsichtigt.

### Release-Branch für 0.9.1, `main` auf 1.0 (2026-12-15)

Nutzer: Der Kandidat für 0.9.1 (`a0f4f4f`, Labor 14./15.12. grün) geht auf den Branch `v0.9.1-dev`; dort nur noch die
Hardware-Prüfung, Fixes für Befunde und Doku, Tag und GitHub-Release auf diesem Branch. `main` entwickelt sofort an
1.0 weiter (`1.0.0-dev`). Ablauf künftiger Releases entsprechend: [RELEASE.md](RELEASE.md) (Release-Branch statt
`dev-<nächste>`).

### Review für 1.0 (2026-12-15)

Nutzer: 1.0 schlank und ohne Altlasten; offensichtliche Fixes direkt, alles andere nach Rückfrage, große Themen als
TODO. Entschieden: Watchdog neben einem laufenden Apply setzt einmal aus (DG2.3.1, Rollback bei hängendem Apply nach
bis zum doppelten Intervall, im Admin-Guide dokumentiert); Apply und Manager-Befehle setzen erst ihren Merker, dann
prüfen sie (`cfmApplyBusy`/`cfmMgrData`); 1.0 setzt 0.9.1 voraus, der Übergang 0.9.0 → 0.9.1 entfällt
(RAM-Ablage, `cfm_ist_*`); die Werkzeug-Fixes an `cfm-lease` kommen auch in 0.9.1. Als TODO: 125–127.
Nachmittags (Nutzer): Kommentare im Framework-Code gehen nicht mehr auf die Geräte (DG1.9, `--keep-comments` behält
sie; erledigt damit TODO 125), auch mit Kommentaren bleibt jede Datei unter 60 KB; ausufernde Kommentare kürzen, die
Erläuterungen in den Config-Dateien durch Verweise auf den Admin-Guide ersetzen; `cfm-reprov-alle` heißt
`cfm-reprov-all`.

### Befunde vom zweiten Standort und Review-Themen für 1.0 (2026-12-17)

Nutzer: die vier Befunde der Prüfung 0.9.1-rc1 umsetzen, danach 126, 127 und 119. `$cfmDiff` zeigt lange Zeilen ab
der ersten Abweichung (DU1.2 Nachtrag); `$cfmStatus` holt alle 15 s selbst ab, `$cfmPush` gibt sofort frei (DU1.5
Nachtrag); `cfm-CHK035` nur mit VRRP (DR4.4); der Prüfpunkt zum Editor war ungenau (TEST-STATUS). 127: api-ssl mit
`capsmanApi` `"ssl"="yes"`, Bestand bleibt auf 8728, Vorlage nur api-ssl, ohne `tls` selbstsigniert, HA mit Name, CA,
Fingerprint oder `"verify": false` (DU2.1.1). 126: Schalter `sshHostKeys`, in 1.0 aus und in den Release-Notes
empfohlen, Onboarding-VLAN vertraut, Host-Key der Manager im Vault (DS1.5.1). 119: Prüfnamen der Labor-Skripte nur
noch englisch statt zweisprachig.

### Feature-Branch 0.9.2 bis zum Feature-Freeze (2026-12-17)

Nutzer abends: Neue Features bis Sonntag 20.12. auf `v0.9.2-dev` (von `v0.9.1-dev`), danach Merge nach `main` (1.0) –
abweichend vom Ablauf in RELEASE.md, weil sie auch als 0.9.2 erscheinen sollen. Erste Punkte: TODO 112 (Kabel zu
Geräten außerhalb von cfm, auch über die MAC; Hinweis für umschaltbare Ports), TODO 118 (DN1.1.1, Name vor dem
DNS-Kommentar), O3 des Branding-Pakets (DO1.8, gemeinsames Onboarding-Schlüsselpaar; am 18.12. Variante A2, eigener
User `cfm-onb`, DO1.8.1), `pcap-ziele.py` → `pcap-targets.py` (in 0.9.2 mit Weiterleitung, in 1.0 ohne).

### Dateien robust lesen, Fix auf dem Release-Branch 0.9.1 (2026-12-19)

Hardware-Prüfung 0.9.1-rc1 am zweiten Standort: `/file/get` per Name fand auf `flash/` von CRS310/CRS328 sporadisch
vorhandene Dateien nicht; der tägliche Reapply eines Switches rollte deshalb mit Neustart zurück. Nutzer: Fix auf
`v0.9.1-dev` statt bekanntem Fehler (die RAM-Ablage für 0.9.2 ist nur geplant und hilft `state.json` nicht) –
DG4.4.1, danach Labor, Kandidat neu am Standort.

### Agent-Ablage: Kurzlebiges in den RAM (2026-12-19)

Nutzer nachts, nach dem Merge von `v0.9.1-dev` (DG4.4.1): TODO 129 auf `v0.9.2-dev` umsetzen, wie am 17.12. geplant
(DG4.7). Labor und Hardware offen.

### Nachtschicht: Prüfsummen, 7.26, Funknetze, AP-Abbau, DNS-Selbstbedienung (2026-12-20)

Nutzer abends: TODO 37, 49, 51, 58 und 69 noch auf `v0.9.2-dev`, unbeaufsichtigt über Nacht. Vorgaben: 37 – Prüfsummen
von MikroTik in `upgrade-mirror.py` und einem eigenen Prüfwerkzeug (DV1.4.1); 49 – nur Labor und Changelog von
7.26rc2, keine neuen Funktionen bis 7.26 stable; 51 – Werte der 802.15.4-Netze weiter von Hand, dazu ein Helfer
(Werkzeug und Abschnitt im Wizard) und die Informationsquellen im Admin-Guide; 58 – der Apply am CAPsMAN räumt die
festen Interfaces abgebauter APs auf; 69 – Anmeldung per https unter einem eigenen Namen auf einer festen Adresse,
http zu, sobald das Zertifikat passt; befristete Freischaltungen reicht der Router an die anderen Router weiter.

### Release 0.9.1 (2026-12-21)

Nutzer: `v0.9.1` nach DT1.3 getaggt – 0.9.1-rc2 lief seit 20.12. einen Tag am zweiten Standort ohne Befund; danach nur
Site-Daten und Doku, kein zweiter Tag nötig. Labor: der englische Gesamttest scheiterte nur am Paket-Download von
MikroTik in Schritt 13 (deutsch grün), keine Wiederholung. `cfm-APL075` bleibt in 0.9.1 eine Warnung (bekannter
Fehler in den Notes), ab 0.9.2 der erste Umweg nur als Info. Auf GitHub als Pre-Release veröffentlicht, `v0.9.1-dev`
in `main` zurückgeführt (der Umzug aus der RAM-Ablage, APL073, bleibt auf `main` entfernt).

### Release 0.9.2 (2026-12-24)

Nutzer: Release nicht auf den Test am ersten Standort (28.12.) warten lassen – der Browser-Test der DNS-Selbstbedienung
(TODO 69) ist am zweiten Standort mit vier Routern bestanden, https mit nur einem Router im Labor. DT1.3 in der kurzen
Form: Der Release-Code lief erst einen Abend am zweiten Standort (aus dem Git-Klon), geändert hatte sich seit dem Stand
vom 21./22.12. auf den Geräten nur die DNS-Selbstbedienung, und die ist dort geprüft. TODO 51 ist kein Hindernis (die
Werte sind optional). Merge in `main`: `main` und `v0.9.2-dev` hatten `cfm-CHK235`–`237` verschieden vergeben. Weil 0.9.2
veröffentlicht ist, behält es seine IDs, die Prüfungen von `capsmanApi` in 1.0 heißen `cfm-CHK245`–`247`. Künftig neue
IDs vor dem Vergeben in allen offenen Branches prüfen.

### Release 1.0 vorbereiten (2026-12-25)

Nutzer abends: Der Übergang „CAPsMAN auf dem Primary-Manager“ (TODO 73) kommt noch vor 1.0 heraus (DW1.5.1), damit läuft das
Labor neu. Ist es grün, geht 1.0.0-rc1 noch am selben Abend ringweise an den zweiten Standort. Getaggt wird nach ungefähr
einem Tag ohne Befund (DT1.3). In dieser Zeit werden dort auch `sshHostKeys` `pin`, Home Assistant über api-ssl und RouterOS
7.25.3 geprüft, der Tag wartet aber nicht darauf. Der erste Standort bekommt am 28.12. gleich 1.0 statt 0.9.2.

### Release 1.0.0 (2026-12-27)

Nutzer: taggen, pushen und veröffentlichen, sobald der Kabeltest (Netzplan, DU1.1) als letzter Punkt der Prüfliste bestanden
ist. DT1.3 mit 1.0.0-rc2: seit dem 26.12. nachts an elf Geräten, der Code auf den Geräten ist bis auf die Versionszeile derselbe.
Das Notfall-Kit (DM3.5) kam danach noch dazu, weil es nur Werkzeug und Doku ist. Bewusst mit bekannten Fehlern veröffentlicht:
135, 136 und 137 folgen mit 1.0.1. Die Konfiguration, die der CRS328 beim Update auf RouterOS 7.25.3 verlor, hielt das Release
nicht auf. Die Ursache ist offen, dafür gibt es das Kit und einen Hinweis in den Notes.

### Pflege-Release 1.0.1 (2026-12-26)

Nutzer: Der VRRP-Fehler aus dem Labor (TODO 135) hält 1.0 nicht auf, er steht dort als bekannter Fehler. 1.0.1 folgt bald
danach, der Branch `v1.0.1-dev` entsteht schon vor dem Tag von 1.0.0. Dazu kommt der Befund vom selben Tag, dass dem
Backup-Manager neue Geräteschlüssel fehlen (TODO 136). Geprüft wird 1.0.1 am ersten Standort und danach am zweiten, denn nur
dort läuft VRRP.

*Nachtrag 2026-12-27 (Nutzer):* Zwei neue Prüfungen in `$cfmCheck` kommen noch hinein, die Warnung zu `sshHostKeys` (TODO 130,
DS1.5.2) und die Länge der WLAN-Passphrasen (aus TODO 49, DW2.2.2). Streng nach DG1.6 wären das neue Funktionen für 1.1. Sie
ändern aber kein Verhalten, und die Warnung nützt nur, wenn sie früh kommt.
