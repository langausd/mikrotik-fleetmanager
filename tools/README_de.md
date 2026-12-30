# Werkzeuge (`tools/`)

*English: [README.md](README.md)*

Die Werkzeuge laufen auf deinem Admin-Rechner, nicht auf den MikroTik-Geräten. Ausnahmen:
`cfm-git-sync` läuft auf einem Linux-Server, die Lesezeichen in `editor/` im Browser. Rufe alles aus
dem Wurzelverzeichnis des Repos auf (`tools/…`). Hilfe zu den Optionen steht jeweils im Kopf der Datei.

**Du brauchst:** bash, OpenSSH (`ssh`, `sftp`), Python 3 (nur Standardbibliothek) und Git. Für Upload
und Pull einen **SSH-Key** am Manager: Beide nutzen Batch-SFTP, und das kann kein Passwort abfragen.
Einen anderen Key als den Standard gibst du mit `SFTP_OPTS="-i ~/.ssh/<key>"` vor dem Aufruf an.

**Sprache der Ausgaben** (DG1.7.2): `--lang`, sonst `CFM_LANG`, sonst die Datei `lang` des Overlays, sonst die
Sprache des Release-Archivs, sonst die Locale (`de_*` → deutsch, sonst englisch). Seit 0.9.1 sind alle Werkzeuge
übersetzt (die Labor-Skripte in `chr-lab/` nennen ihre Prüfungen immer englisch); bei `i18n.py` und den Build-Skripten unter `editor/` und `wizard/` ist `--lang` die Zielsprache, sie
antworten in `CFM_LANG` bzw. der Locale. Einzeldatei-Werkzeuge für andere Hosts (NetBox-Skript, PVE, Home Assistant,
Zertifikate, `cfm-git-sync`, `cfm-lease.sh`) tragen ihre Texte in einem erzeugten Block mit (`i18n.py embed`, siehe
unten); dort gilt `--lang` bzw. `CFM_LANG`, auch in ihrer Konfiguration, sonst die Locale.

| Werkzeug | Wofür |
|---|---|
| [`upload-seed.sh`](#upload-seedsh) | Framework-Code (und beim ersten Mal die Site-Daten) auf den Manager laden |
| [`pull-site.sh`](#pull-sitesh) | Site-Daten vom Manager als Sicherung ins lokale Overlay holen |
| [`wizard/`](#wizard) | Konfigurations-Wizard im Browser: neue Site samt Onboarding-Plan, ohne Python |
| [`new-site.py`](#new-sitepy) | eine neue Site (Overlay) aus den Beispieldaten anlegen, oder aus einer `wizard.json` |
| [`rsc-check.py`](#rsc-checkpy) | RouterOS-Fallen in `.rsc`-Dateien finden, ohne Gerät |
| [`feature-module.py`](#feature-modulepy) | welche Feature-Module eine Site braucht (nutzt `upload-seed.sh`) |
| [`footprint.py`](#footprintpy) | wie viel cfm auf jedem Gerät landet, Grenze von `/file get` je Datei, Budget je Gerät |
| [`rsc-strip.py`](#rsc-strippy) | Kommentare aus dem Framework-Code entfernen, bevor er hochgeht (nutzt `upload-seed.sh`) |
| [`git-hooks/pre-commit`](#git-hookspre-commit) | `rsc-check.py` vor jedem Commit, Warnung bei offenen Übersetzungen |
| [`release-check.py`](#release-checkpy) | vor Push oder Release: keine Standortdaten im öffentlichen Teil des Repos |
| [`i18n.py`](#i18npy) | Meldungstexte je Sprache: Marker im Code durch Texte ersetzen, Tabellen prüfen, Meldungskatalog |
| [`release-build.py`](#release-buildpy) | Release-Archive bauen, eines je Sprache (`cfm-<version>-<sprache>.tar.gz`) |
| [`doc-sync.py`](#doc-syncpy) | Übersetzungen der Doku abschnittsweise verfolgen: was ist in einer Sprache nachzuziehen? |
| [`editor/`](#editor) | cfm-Editor, cfm-Monitor und cfm-DNS als Lesezeichen für WebFig |
| [`rescue-kit.py`](#rescue-kitpy) | Notfall-Kit: Übersicht des Standorts und je Gerät ein Skript für die Konsole, falls es seine Konfiguration verliert |
| [`upgrade-mirror.py`](#upgrade-mirrorpy) | RouterOS-Update für Geräte ohne Internet |
| [`rf-others.py`](#rf-otherspy) | andere Funknetze (Zigbee, Thread …) für `wifi.rsc` `others`: Kanal und Energie aus Zigbee2MQTT, ZHA, OpenThread |
| [`npk-verify.py`](#npk-verifypy) | RouterOS-Pakete vor dem Hochladen prüfen (NPK-Kennung, SHA-256 von MikroTik) |
| [`pcap-targets.py`](#pcap-targetspy) | Internet-Ziele eines Geräts aus einem Mitschnitt, Vorschlag für `allow` |
| [`wlan-btm.py`](#wlan-btmpy) | WLAN-Mitschnitt: kann ein Client Wechselvorschläge (802.11v), bekommt er welche? |
| [`wifi-sign.py`](#wifi-signpy) | WLAN-Schild als A4-PDF: QR-Code, SSID, Passphrase (de/en) |
| [`netbox-compare.py`](#netbox-comparepy) | Planung in NetBox mit cfm (Soll) und den Geräten (Ist) abgleichen |
| [`netbox-import.py`](#netbox-importpy) | Einmaliger Start-Import cfm → NetBox |
| [`netbox-adopt.py`](#netbox-adoptpy) | Plan aus NetBox als Vorschlag (Diff) für die Site-Daten |
| [`netbox-export.py`](#netbox-exportpy) | Planung einer Site aus NetBox als `wizard.json` für den Konfigurations-Wizard |
| [`netbox/`](netbox/README.md) | NetBox Custom Scripts „cfm-Abgleich“, „cfm-Ist“ (Ist-Felder als Job) und „cfm-Export“: aus NetBox heraus (eigene Anleitung) |
| [`cfm-lease.sh`](#cfm-leasesh) | feste Lease von außen eintragen (SSH oder REST, DN1.3) |
| [`pve/`](pve/README_de.md) | Proxmox-Gäste mit Tag `cfm` automatisch als Lease (Timer, Hook der Community Scripts) |
| [`wg-client-setup.sh`](#wg-client-setupsh) | WireGuard-Zugang am Linux-Laptop einrichten |
| [`git-host/cfm-git-sync`](#git-hostcfm-git-sync) | Sicherung des Managers in ein Git-Repo |
| [`home-assistant/cfm_ssid.py`](#home-assistantcfm_ssidpy) | Gast-SSID aus Home Assistant schalten |
| [`home-assistant/cfm_port.py`](#home-assistantcfm_portpy) | Umschaltbaren Port (Dockingstation) aus Home Assistant schalten |
| [`home-assistant/cfm_fleet.py`](#home-assistantcfm_fleetpy) | Zustand aller Geräte (Skript `cfm-fleet` des Managers) für Home Assistant |
| [`cert-signer/`](cert-signer/README_de.md) | Signer für Gerätezertifikate (Let's Encrypt per acme-dns, DS3.6): CSRs vom Manager lesen, signieren, Manager anstoßen |
| [`chr-lab/`](chr-lab/README_de.md) | Testlabor mit RouterOS-CHR in QEMU (eigene Anleitung); `fake-ddns.py` = dyndns2-Attrappe für den DynDNS-Test |
| [`branding/`](branding/README_de.md) | cfm-Branding-Paket baufertig zusammenstellen (`build.py`): Stub nach jedem Reset, Knopf „cfm“ auf der WebFig-Login-Seite, Logo (Plan: [docs/de/NETINSTALL.md](../docs/de/NETINSTALL.md), noch nicht auf Hardware) |

**Typischer Ablauf:** `wizard/site-wizard.html` (oder `new-site.py`) → Daten anpassen, `rsc-check.py site/` → `upload-seed.sh … --seed-inventory
--bootstrap` (erstes Aufsetzen, Admin-Guide 6.2). Später bei einem neuen Framework-Stand: `git pull`,
`upload-seed.sh … --overlay site`, auf dem Manager `$cfmDiff` und `$cfmRelease`. Zwischendurch
`pull-site.sh`, damit deine lokale Kopie der Site-Daten aktuell bleibt.

---

## `upload-seed.sh`

Lädt die Vorlage aus `cfm/` (plus dein Overlay) per SFTP auf den Primary-Manager. Seit DT2.2 führt
der Manager die Site-Daten selbst. Ein normaler Upload bringt deshalb nur neuen Framework-Code
(`lib/`, `roles/`) und lässt deine Daten auf dem Manager unangetastet.

```bash
tools/upload-seed.sh admin@192.168.10.2 --overlay site            # Framework-Update (der Normalfall)
tools/upload-seed.sh admin@192.168.10.2 --overlay site --site     # zusätzlich die Site-Daten ersetzen
tools/upload-seed.sh admin@192.168.10.2 --overlay site --seed-inventory --bootstrap   # erstes Aufsetzen
```

* `--site` nennt vorher, welche Dateien auf dem Manager anders sind. Hast du dort etwas geändert
  (z.B. im cfm-Editor), hol es vorher mit `pull-site.sh`, sonst ist es weg. Hostfiles kommen dabei nur aus
  dem Overlay; fehlt dem Overlay eine Datei direkt in `work/` (z.B. `mlag.rsc`), nimmt das Skript die
  Vorlage und nennt sie. Ebenso nennt es Port-Profile der Vorlage, die in der `profiles.rsc` des Overlays fehlen
  (nur ein Hinweis, TODO 100).
* Hostfiles, die du im Overlay gelöscht hast, bleiben auf dem Manager und damit im nächsten Release. Lösch sie dort von Hand:
  `/file/remove cfm/work/hosts/<name>.post.rsc`. `$cfmDiff` zeigt sie danach unter „entfernt“.
* `--seed-inventory` lädt auch `meta/inventory.rsc`. Das ist nur beim allerersten Mal sinnvoll und
  bricht ab, sobald auf dem Manager echte Seriennummern stehen (`--force` überschreibt trotzdem).
* `--bootstrap [datei]` legt die Bootstrap-Datei ins Wurzelverzeichnis des Geräts (ohne Angabe:
  `bootstrap-manager.rsc` aus dem Overlay). Weitere Optionen: `--port`, `--base flash/cfm`.
* Feature-Module (`lib/<rolle>.<feature>.rsc`, DG4.6) gehen nur hinüber, wenn die Site das Feature nutzt
  (SNMP, isolierte VLANs, Admin-SSH-Keys, Bonds/MLAG, DNS aus `dns.rsc`, DNS-Selbstbedienung,
  Bandbreitenlimit, WireGuard, schaltbare SSIDs, IPv6); nicht gebrauchte entfernt das Skript auf dem Manager und
  nennt sie.
  Maßgeblich sind die Site-Daten auf dem Manager, mit `--site` die hochgeladenen. Schaltest du ein
  Feature später ein (z.B. im cfm-Editor), stoppt `$cfmCheck` das Release mit „lib/… fehlt“ – dann
  das Skript erneut aufrufen. `--all-features` lädt alle hoch (Testlabor).
* Vor dem Upload prüft `rsc-check.py` alles, was hinübergeht (auch die Bootstrap-Datei). Bei einem Fehler,
  z.B. einem Kommentar in einem Array-Literal, bricht das Skript ab, ohne etwas hochzuladen;
  `--no-check` überspringt die Prüfung.
* Nach der Prüfung entfernt `rsc-strip.py` in `lib/` und `roles/` Kommentare und Einrückung (DG1.9): rund ein Drittel
  weniger auf jedem Gerät, die Zeilennummern bleiben. Site-Daten behalten ihre Kommentare. `--keep-comments` lädt den
  Framework-Code mit Kommentaren hoch, z.B. zum Debuggen direkt auf einem größeren Router.
* Sprache (DG1.7.2): Der Code enthält statt Texten nur Marker (`i18n.py`); das Skript setzt beim Hochladen die
  Texte einer Sprache ein. Welche: `--lang de|en`, sonst `CFM_LANG`, sonst die Datei `lang` im Overlay (legt
  `new-site.py` an), sonst Abbruch. Aus einem Release-Archiv gilt dessen Sprache (`release-lang`), eine andere
  lehnt das Skript ab.
* Version (DG1.5): Das Skript hängt den Git-Stand an `$cfmVersion` in `lib/mgr-version.rsc` und nennt ihn
  („Framework 0.9.0-dev (a1b2c3d)“, mit „geändert“ bei nicht committeten Änderungen an `lib/`, `roles/`,
  `web/`). `$cfmStatus` zeigt ihn auf dem Manager in der ersten Zeile.
* Notizen (`STAND.md`, `BEFUNDE.md`, CSV-Listen) bleiben lokal. Jede Datei geht einzeln mit bis zu
  drei Versuchen hinüber. Am Ende steht `Seed hochgeladen nach … (N Dateien)`.
* Danach auf dem Manager: `/system script run cfm-mgr`, dann `$cfmDiff` (was ist neu?) und
  `$cfmRelease msg="…"`. Läuft auf dem Manager noch Code von vor DG2.5 (vor 2026-10-11), gilt bis
  zu seinem eigenen Update der Handgriff aus [TODO 47](../docs/de/DONE.md#erledigte-punkte).

## `feature-module.py`

Sagt, welche Feature-Module (`cfm/work/lib/<rolle>.<feature>.rsc`, DG4.6) eine Site braucht, aus ihren
Site-Daten (`global.rsc`, `vlans.rsc`, `wifi.rsc`, `wireguard.rsc`, `dns.rsc`, `mlag.rsc`, `hosts/`,
`authorized_keys.<user>`). `upload-seed.sh` ruft es auf; von Hand zum Nachsehen:

```bash
tools/feature-module.py site cfm/work/lib --all     # je Modul ja/nein und der Grund
```

Die Daten werden nicht ausgeführt, nur nach den Schlüsseln durchsucht. Im Zweifel (Wert per `:set`
gesetzt, unbekanntes Modul) gilt ein Modul als gebraucht. Tests: `tools/feature-module-test.py`,
`tools/upload-seed-test.py` (gegen einen nachgebauten SFTP-Server, beide in der GitHub Action).

## `footprint.py`

Rechnet für jedes Gerät des Inventars nach, welche Dateien es vom Manager bekommt (Regeln wie `$cfmMfWant` in
`lib/mgr-mf.rsc`, Feature-Module nur, wenn die Site sie nutzt) und wie groß sie nach dem Einsetzen der Meldungstexte
sind. Die Summen zählen wie `upload-seed.sh` hochlädt: `lib/` und `roles/` ohne Kommentare (`--keep-comments`: mit).
Damit bleibt cfm auch auf kleinen Geräten wie hEX oder CRS328 überschaubar:

```bash
tools/footprint.py site --files            # je Gerät Summe, größte Datei und alle Dateien
tools/footprint.py --budget 200000         # Beispieldaten, Fehler über 200 000 Byte je Gerät
```

Eine Datei über 60 000 Byte ist ein Fehler (`/file get` liest sie nicht mehr, `$cfmRelease` weist sie ab), ab
`--warn` (Standard 52 000) gibt es eine Warnung. Beides gilt mit Kommentaren, damit auch ein Upload mit
`--keep-comments` passt. Ohne Site gelten die Beispieldaten mit allen Feature-Modulen.
Tests: `tools/footprint-test.py` (GitHub Action, dort auch die Prüfung beider Sprachen).

## `rsc-strip.py`

Entfernt Kommentare und Einrückung aus `lib/*.rsc` und `roles/*.rsc` unterhalb eines `work`-Verzeichnisses, an Ort
und Stelle (DG1.9). `upload-seed.sh` ruft es im Staging nach `rsc-check.py` auf (dessen Ausnahmen sind Kommentare);
`--keep-comments` lässt es weg. Kommentarzeilen werden zu Leerzeilen, Fehlermeldungen von RouterOS („line 123“)
passen also weiter zur Quelle; Strings über mehrere Zeilen und Fortsetzungszeilen bleiben, wie sie sind.
Sicherheitsnetz: Würde sich die Token-Folge von `rsc-check.py` ändern, bleibt die Datei unverändert und das Werkzeug
endet mit 1 (`upload-seed.sh` lädt dann nichts hoch).

```bash
tools/rsc-strip.py /tmp/stage/work     # was upload-seed.sh tut
```

Tests: `tools/rsc-strip-test.py` (GitHub Action; prüft alle Framework-Dateien in beiden Sprachen).

## `pull-site.sh`

Holt die Site-Daten (`global.rsc`, `vlans.rsc`, …, `hosts/`, `authorized_keys.<user>`) und
`meta/inventory.rsc` vom Manager in dein Overlay. `lib/` und `roles/` bleiben unberührt.

```bash
tools/pull-site.sh admin@192.168.10.2 --overlay site --dry-run    # nur zeigen, was anders ist
tools/pull-site.sh admin@192.168.10.2 --overlay site              # holen
```

* Eine lokale Datei, die anders war, bleibt als `datei~` liegen. `upload-seed.sh` lädt solche
  Dateien nie hoch, du kannst sie vergleichen und dann löschen.
* Dateien, die es nur im Overlay gibt, nennt das Skript, löscht sie aber nicht.
* Hostfiles mit Großbuchstaben im Overlay (`hosts/hAP-Flur.rsc`) benennt es klein um, wenn der Manager sie klein
  führt (TODO 103); `upload-seed.sh` lädt sie ohnehin klein hoch.
* `--port` (SSH) und `--base flash/cfm` wie bei `upload-seed.sh`.
* Wann: nach Änderungen am Manager, vor einem Upload mit `--site` und regelmäßig als Sicherung.
  `site/` und `site-*/` sind von Git ausgenommen. Sichere sie selbst, z.B. in einem privaten Repo.

## `new-site.py`

Legt ein neues Overlay aus den Beispieldaten an (ein fiktives Netz, MGMT-VLAN 10 mit 192.168.10.0/24) und
setzt Manager-Name, Uplink, Admin-User und deinen Management-Zugang ein.

```bash
tools/new-site.py site --name cm1 --uplink ether1 --user <your-user> --mgmt-extra <admin-pc>/32
```

* Ergebnis: das Verzeichnis `site/` mit allen Datendateien, eine `STAND.md` mit den nächsten
  Schritten (was du vor dem Einsatz anpassen musst) und ein `bootstrap-manager.rsc` mit ausgefülltem Kopf.
* `--mgmt-extra` darf mehrfach vorkommen. `--force` schreibt auch in ein nicht leeres Verzeichnis.
* `--lang de|en` wählt die Sprache der Meldungen (ohne: `CFM_LANG`, sonst deutsch bei deutscher Locale, sonst
  englisch); sie steht in `site/lang` und gilt für `upload-seed.sh`.
* Weiter geht es mit der `STAND.md` und dem Admin-Guide, Abschnitt 6.1.
* `--from <datei>/wizard.json` erzeugt die Site aus den Antworten des Konfigurations-Wizards ([`wizard/`](#wizard)):
  dieselben Dateien wie dessen ZIP, dazu `ONBOARDING.md`. Sprache und Datum kommen aus der Datei, ohne Verzeichnis
  heißt es wie die Site. Der Generator liegt in `tools/sitewizard.py` (Tests: `tools/sitewizard-test.py`).

## `rsc-check.py`

Findet bekannte RouterOS-Fallen in Skripten, ohne Gerät: `[` am Zeilenanfang, Escapes in
Funktionsargumenten, `:return` in `:onerror`, leere Arrays nach `:global`, Werte, die
`:deserialize` umdeutet, Dateien über 60 KB, Log-Meldungen mit Umlauten (kommen im Syslog als `?` an)
und mehr.

```bash
tools/rsc-check.py              # alle .rsc-Dateien im Repo
tools/rsc-check.py site/        # dein Overlay
tools/rsc-check.py --rules      # alle Regeln mit Erklärung
python3 tools/rsc-check-test.py # Tests des Prüfskripts
```

* Ausgabe je Fund: `datei:zeile: FEHLER [regel] Erklärung` (bzw. `HINWEIS`; englisch `ERROR`/`NOTE`), am Ende eine
  Zusammenfassung. Bei Fehlern ist der Rückgabewert 1.
* Ist ein Fund gewollt, schreib `# rsc-check: erlaubt <regel>` in die Zeile darüber.
* In einem Overlay gilt die 60-KB-Grenze nur für Dateien, die `upload-seed.sh` hochlädt (oberste Ebene,
  `hosts/`, `roles/`, `lib/`, `meta/`); Exporte als Notiz, z.B. unter `ist/`, prüft es nur auf die übrigen Regeln.
* Das Skript ersetzt weder `:parse` noch das Labor: Ob ein Befehl auf dem Gerät existiert, sieht es nicht.

## `release-check.py`

Prüft vor einem Push oder Release, ob Standortdaten im öffentlichen Teil des Repos stehen (DG1.5). Die Muster liest
es aus den lokalen Overlays `site-*`: MAC-Adressen, Seriennummern, Gerätenamen (Inventar, Hostfiles), Domains,
Webhook-IDs, WireGuard-Schlüssel, private Netze und die Standortnamen selbst.

```bash
tools/release-check.py                    # getrackte Dateien + Commits seit dem letzten Tag (ohne Tag: seit origin/main)
tools/release-check.py --since v0.9.0     # Commits ab einem anderen Stand
tools/release-check.py --tree-only        # nur die getrackten Dateien
python3 tools/release-check-test.py       # Tests mit einem erfundenen Overlay
```

* Ausgabe je Treffer: Datei und Zeile (bzw. Commit und Datei) und die Art, z.B. `docs/x.md:12: Netz (Overlay 2)`.
  Den gefundenen Wert und den Namen des Overlays nennt sie nie: Die Ausgabe darf in ein Ticket. Bei Treffern ist
  der Rückgabewert 1.
* Allgemeine Werte zählen nicht: was in der Vorlage `cfm/work/*.rsc` oder im Labor steht, Werks-Netze
  (192.168.88.0/24 u.ä.), Beispiele, Domains der Hersteller und Dienste. Weitere allgemeine Werte kommen in
  `tools/release-check.allow` (öffentlich, also nie echte Standortdaten).
* Ältere Historie prüft es bewusst nicht (zwei alte Fundstellen sind als unkritisch eingestuft).
* `--release` prüft zusätzlich die Übersetzungen (`doc-sync.py check --release`) und gibt die Liste für „Known
  issues“ aus.

## `i18n.py`

Der Code unter `cfm/work/` und `bootstrap/` enthält keine Meldungstexte, sondern Marker wie `{%APL012 host=$h%}`
(DG1.7.2). Die Texte stehen je Sprache in `cfm/i18n/<sprache>.tsv` (`ID`, Flag `L` = Log-Meldung mit
`cfm-<ID> ` davor, Text mit `{platzhaltern}`); Feature-Module bringen eigene Tabellen mit
(`lib/<rolle>.<feature>.<sprache>.tsv`, IDs mit X).

```bash
tools/i18n.py check                        # Tabellen und alle Marker prüfen (auch CI und Pre-Commit)
tools/i18n.py text --lang en APL033 free=1 req=2   # Text einer ID; --re/--ere als grep-Muster (Labor)
tools/i18n.py expand --lang de cfm/work/lib/agent.rsc   # eine Datei mit eingesetzten Texten
tools/i18n.py catalog                      # docs/<sprache>/messages.md neu schreiben (--check: aktuell?)
tools/i18n.py embed                        # Textblöcke der Einzeldatei-Werkzeuge erneuern (0.9.1)
python3 tools/i18n-test.py                 # Tests des Generators (auch in der GitHub Action)
```

* Neue Meldung: ID in beiden Tabellen eintragen (nächste freie Nummer des Bereichs, nie eine alte wieder
  vergeben), im Code den Marker setzen, `check` und `catalog` aufrufen.
* Eine Datei aus dem Quellbaum direkt auf den Manager kopieren geht nicht mehr: `$cfmRelease` lehnt Dateien mit
  Markern ab. Hochladen mit `upload-seed.sh`, einzeln mit `expand`.
* Werkzeuge nutzen dieselben Tabellen (Bereiche `T..`, gemeinsame Texte `TOL`): Shell-Skripte mit
  `. tools/i18n.sh` und `t <ID> name=wert`, Python mit `i18n.translator(i18n.tool_lang(...))`. Längere Vorlagen
  liegen je Sprache in `tools/templates/` (z.B. `STAND.<sprache>.md` für `new-site.py`).
* Werkzeuge, die als einzelne Datei auf einem anderen Host laufen (NetBox-Skript, PVE, Home Assistant,
  Zertifikate, `cfm-git-sync`, `cfm-lease.sh`), finden die Tabellen dort nicht. Sie tragen zwischen
  `# --- cfm-i18n:` und `# --- cfm-i18n end ---` einen erzeugten Block mit den Texten ihrer IDs in allen Sprachen
  und `T(ID, name=wert)` (Shell: `$(T ID name=wert)`). Nach einer Änderung an den Tabellen oder neuen IDs
  `tools/i18n.py embed` aufrufen; `check` meldet einen veralteten Block.
* Kommentare im Code sind englisch. In den Vorlagen (`cfm/work/*.rsc`, `hosts/`, `cfm/meta/`, Kopf des Bootstraps) stehen sie
  in beiden Sprachen: ganze Zeilen `#de …` und `#en …`, hinter Code `;#de … ;#en …`. Der Generator behält nur die Sprache des
  Standorts, `check` meldet fehlende (DG1.7.4).

## `release-build.py`

Baut die Release-Archive (DG1.7.2), je Sprache eines: `dist/cfm-<version>-<sprache>.tar.gz` plus `SHA256SUMS`.
Im Archiv stehen Code und Bootstrap mit eingesetzten Texten, `install.html` der Lesezeichen in der Sprache, die
Werkzeuge mit allen Tabellen und die Doku in allen Sprachen; nie ein `site-*`.

```bash
tools/release-build.py --ref v0.9.0        # aus dem Tag (git archive), Version aus lib/mgr-version.rsc
tools/release-build.py --worktree --version 0.9.0-test   # Probe aus dem Arbeitsbaum, vor dem Commit
```

* Prüft je Archiv: kein Marker übrig, keine Datei unter `work/` über 60 KB, kein `site-*`. Bei einem Fehler
  Exit 1, es entsteht kein Archiv. Es lädt nichts hoch und setzt keinen Tag.
* Ablauf eines Releases: [RELEASE.md](../docs/de/RELEASE.md).

## `doc-sync.py`

Verfolgt zweisprachige Dokumente abschnittsweise (DG1.7.1): Ändert sich ein Abschnitt in einer Sprache, meldet es,
dass die andere Fassung nachzuziehen ist. Welche Dokumente dazugehören und den Stand der letzten Bestätigung je
Abschnitt hält `docs/i18n-sync.json`. Beide Fassungen brauchen dieselben Überschriften (Ebene, Nummer, Reihenfolge).

```bash
tools/doc-sync.py check                    # was ist offen? (auch: Gerüst ungleich, kaputte Links, Codeblöcke)
tools/doc-sync.py status                   # je Dokument: gleich / offen / markiert
tools/doc-sync.py ok admin-guide 8.7      # Abschnitt nachgezogen oder nur korrigiert: bestätigen
tools/doc-sync.py ok admin-guide 8.7 --only de  # nur die deutsche Korrektur bestätigen, Übersetzung steht aus
tools/doc-sync.py mark admin-guide 8.7 en # englisch „Possibly outdated“ mit Link auf die deutsche Fassung
tools/doc-sync.py stub admin-guide en docs/en/admin-guide.md   # neue Sprache als Gerüst anlegen
python3 tools/doc-sync-test.py             # Tests
```

* Abschnittsnummer = Nummer der Überschrift; ohne Nummer Elternnummer und Position (`8.6/2`).
* Leerzeichen, Zeilenumbrüche und reines Umnummerieren gelten nicht als Änderung.
* Codeblöcke sollen in allen Sprachen bis auf Kommentare gleich sein. Unterschiede nennt das Skript bis zum Bestätigen
  mit `ok`, übersetzte Beispielnamen sind in Ordnung; Diagramme und Beispielausgaben
  als ` ```text ` auszeichnen, die werden übersetzt.
* Ein offener Abschnitt mit Hinweis (`mark`, `stub`) ist für ein Release erlaubt und steht unter „Known issues“;
  `ok` entfernt den Hinweis wieder.
* `test-status`: Die englische Fassung enthält nur Überblick, Geräte und offene Punkte; die übrigen Abschnitte
  verweisen nur auf die deutsche. Ändern sie sich im Deutschen, mit `ok test-status <nr>` bestätigen.

## `git-hooks/pre-commit`

Prüft vor jedem Commit die gestagten `.rsc`-Dateien mit `rsc-check.py --staged` und blockiert den
Commit bei Fehlern. Bei geänderten `.md`-Dateien meldet es offene Übersetzungen (`doc-sync.py check --hook`), lässt
den Commit aber durch.

```bash
git config core.hooksPath tools/git-hooks    # einmal je Klon
git commit --no-verify                       # im Ausnahmefall ohne Prüfung
```

Auf GitHub prüft zusätzlich die Action `rsc-check` (`.github/workflows/rsc-check.yml`) jeden Push – neben
`rsc-check.py` auch die Tests der übrigen Werkzeuge (`wifi-sign.py`, QR-Encoder, `upload-seed.sh`, `wlan-btm.py`, `new-site.py`).
Ein Fehler bricht die Schritte danach ab; im Log der Action den ersten roten Schritt ansehen.

## `editor/`

Drei Werkzeuge für WebFig, die über die REST-API derselben Adresse arbeiten. Gestartet werden sie über ein
festes Lesezeichen „cfm“ (DT3.2), das ihren Code vom Gerät lädt. Aus dem Netz wird nichts geladen.

* **cfm-Editor** (DT3.1): Site-Daten auf dem Manager bearbeiten, prüfen, Diff zum Release, Probelauf,
  Release an Ring 0 (ohne Notiz nur nach Rückfrage), Promote, Status, WLAN-Schild drucken (DT3.4.1, Passphrase aus dem Vault),
  Kanäle und Sendeleistung der APs, WLAN-Scan mit „Vorschlag übernehmen“ in `wifi.rsc` (DT3.5). Anmelden mit einem User der Gruppe `full`.
* **cfm-Monitor** (DU2.2, DU1.4; früher cfm-WLAN): Reiter WLAN mit den Clients je AP live und Roaming als
  Zeitleiste (in WebFig des CAPsMAN, Leserecht genügt); Reiter Suche findet Geräte nach MAC, IP, Name,
  Port, AP oder SSID (`$cfmFind`, in WebFig des Managers, Gruppe `full`).
* **cfm-DNS** (DN3.2): DNS-Selbstbedienung in WebFig eines Routers mit `self` in `dns.rsc` – gesperrte Namen
  der letzten Minuten, häufigste Abfragen, „Freischalten anfragen“. Der User `dns` sieht nur das eigene
  Gerät, ein Admin alle und macht Freischaltungen dauerhaft. Für die Clients: `install.html` weitergeben,
  „cfm“ ziehen, WebFig des eigenen Gateways öffnen.

So richtest du sie ein:

1. `tools/editor/install.html` im Browser öffnen (als lokale Datei) und den Knopf „cfm“ einmal in die
   Lesezeichen-Leiste ziehen.
2. WebFig öffnen (`http://<IP>/webfig/` des Managers bzw. des CAPsMAN), „cfm“ anklicken und anmelden
   (der Passwort-Manager trägt die WebFig-Daten ein). Auf dem Manager wählst du Editor oder Monitor, auf
   dem CAPsMAN startet gleich der Monitor, auf einem Router cfm-DNS. Der Browser merkt sich die Anmeldung bis zum Schließen.
   Voraussetzung: Dienst `www` (oder `www-ssl`) in `services`.

Den Code legt `tools/editor/build.py` nach `cfm/work/web/` (und baut `install.html`). Nach einer Änderung an
`cfm-editor.js`, `cfm-qr.js` (QR-Encoder des WLAN-Schilds, Test: `tools/editor/cfm-qr-test.py` mit gjs und libzbar),
`cfm-radios.js` (Kanalvorschlag in `wifi.rsc` übernehmen, Test: `tools/editor/cfm-radios-test.py` mit node),
`cfm-diff.js` (Zeilen-Diff für den Hinweis „auf dem Manager geändert“, Test: `tools/editor/cfm-diff-test.py` mit gjs
oder node; Browser-Test des Hinweises: `tools/editor/cfm-editor-browser-test.py` mit Firefox headless),
`cfm-monitor.js` oder `cfm-dns.js`: `build.py`, mit `upload-seed.sh` hochladen, releasen – das
Lesezeichen bleibt. Die Dateien in `cfm/work/web/` nie von Hand ändern: `build.py --check` meldet, wenn sie nicht
zur Quelle passen (läuft auch im Pre-Commit-Hook). Für Geräte mit einem Framework-Stand ohne `web/` stehen in `install.html` weiter die
vollständigen Lesezeichen von cfm-Monitor und cfm-DNS (Code im Lesezeichen, nach jeder Fassung neu ziehen); den
cfm-Editor gibt es nur noch über „cfm“ (DT3.1.4). Alte Lesezeichen
„cfm-Editor“, „cfm-Monitor“ und „cfm-WLAN“ kannst du danach löschen. Mehr im Admin-Guide, 8.1, 9.7, 8.8.

## `wizard/`

Der Konfigurations-Wizard (TODO 113, Admin-Guide 6.5): `site-wizard.html` im Browser öffnen, Netz, Geräte,
Verkabelung und WLAN eingeben, die Site als ZIP herunterladen. Bestandsgeräte kommen aus `/export terse` der Geräte
oder als NetBox-Export ([`netbox-export.py`](#netbox-exportpy)). Die Seite läuft ohne Netz und ohne Python.

* `site-wizard.html` ist gebaut: `build.py` fügt `wizard.html` (Rahmen, CSS), `wizard-core.js` (Prüfung, Generator,
  Plan, ZIP, Export-Leser) und `wizard-ui.js` (Oberfläche) mit den Vorlagen des Repos zusammen – Beispieldaten aus
  `cfm/work`, Inventar-Kopf, `templates/STAND.<sprache>.md`, `bootstrap-manager.rsc` je Sprache und die Texte
  `WIZnnn`. Nach Änderungen an einer dieser Quellen `tools/wizard/build.py` und die gebaute Datei mit committen;
  `build.py --check` prüft das (Pre-Commit-Hook, CI).
* Einsteigerpfad (1.0): Schnellstart auf der Startseite (`quickstart()` in `wizard-core.js`, nur Oberfläche, ohne
  Gegenstück in Python) und Modus „Einfach“ (Schalter oben rechts, gemerkt im Browser). Wer schon einen Stand im
  Browser hat, startet mit „Alle Optionen“. Gesetzte Werte bleiben auch im Modus „Einfach“ sichtbar.
* `wizard-core.js` und `tools/sitewizard.py` (für `new-site.py --from`) sind zwei Fassungen desselben Generators.
  `wizard-test.py` prüft, dass sie aus denselben `wizard.json` byteweise dieselben Dateien erzeugen (in node, sonst
  Firefox oder Chromium headless), dazu die Bedienung der Seite samt Schnellstart, das ZIP und das Einlesen von Exporten (Firefox, sonst Chromium). Im Labor:
  `chr-lab/e2e-wizard.sh`.

## `rescue-kit.py`

Baut das Notfall-Kit für den Fall, dass ein Gerät seine Konfiguration verliert und das Netz steht (Admin-Guide 12). Die
Daten sind schon da: Der Manager sammelt nach jedem Anwenden Status und Export jedes Geräts unter `state/`.

```bash
tools/rescue-kit.py --manager <user>@<manager> --out site/rescue-kit                 # nur der Ordner am PC
tools/rescue-kit.py --manager <user>@<manager> --out site/rescue-kit --to-devices    # dazu das Skript auf jedes Gerät
tools/rescue-kit.py --state <dir> --out site/rescue-kit                              # aus einer Kopie, z.B. cfm-git-sync
```

* **`index.html`:** Anleitung, Geräte, VLANs und Ports mit dem, was daran hängt. Braucht kein Netz, lässt sich ausdrucken. Falls
  du nicht als `admin` hineinkommst, steht bei jedem Gerät auch der Befehl für Netinstall mit seinen Paketen, bei einem CHR nicht.
* **`<gerät>.rsc`:** Name, Ports, Bridge mit VLANs, Management-Adresse und der Benutzer `cfm` mit den öffentlichen Schlüsseln
  der Manager. Es ändert nichts, wenn auf dem Gerät noch eine Konfiguration von cfm läuft. Router-Funktionen und WLAN fehlen,
  die kommen mit der Sicherung zurück.
* **`--to-devices`** legt das Skript als `cfm/rescue.rsc` auf jedes Gerät, an Geräten mit Ordner `flash` als
  `flash/cfm/rescue.rsc`. Dafür brauchst du an jedem Gerät einen Benutzer mit SSH-Schlüssel und Gruppe `full`
  (`--device-user`, sonst derselbe wie bei `--manager`).

Aus dem Export kommen nur Ports, Bridge, VLANs, Management-Adresse und öffentliche Schlüssel ins Kit, keine Passwörter. Es
zeigt aber den Aufbau deines Netzes, leg es also nicht öffentlich ab. Klappt alles, endet das Werkzeug mit 0; fehlt ein
Gerät, nennt es den Namen und endet mit 1. Weitere Optionen: `--title`, `--port`, `--base`, `--lang`. Tests:
`tools/rescue-kit-test.py`, im Labor Schritt 20 von `e2e.sh`.

## `upgrade-mirror.py`

Ein Spiegel für das eingebaute RouterOS-Update (DV1.5). Damit aktualisieren sich Geräte, die selbst
kein Internet haben (z.B. im MGMT-VLAN), von deinem Rechner aus.

```bash
sudo tools/upgrade-mirror.py 7.24.5     # lauscht auf Port 80, holt Dateien bei Bedarf von MikroTik
```

Auf dem Manager dann `$cfmUpgrade ver=7.24.5 host=<gerät> via=mirror mirror=<IP deines Rechners>`.
Ist das Update durch, beendest du den Spiegel mit Strg+C.

* `--prefetch arm64:routeros,wifi-qcom mmips:routeros` lädt vorab (z.B. solange du noch Internet
  hast), `--offline` nimmt dann nur den Zwischenspeicher (`--dir`, Standard `~/.cache/cfm-upgrade-mirror`).
* Port 80 schon belegt (z.B. Apache)? `--export /var/www/html` schreibt die Dateien statisch hinein.
  Danach `routeros/` dort wieder löschen.
* Ohne root: `--port 8080` und eine Weiterleitung von Port 80 dorthin; `--bind <IP>` lauscht nur auf einer Adresse.
* Die Geräte müssen deinen Rechner auf Port 80 erreichen (Firewall des Rechners). Die Pakete sind
  von MikroTik signiert, RouterOS prüft das beim Installieren.
* Prüfsummen (DV1.4.1): Zu jedem Paket holt der Spiegel `<paket>.npk.sha256` von MikroTik mit und verwirft ein Paket,
  dessen SHA-256 nicht passt. Ohne Prüfsumme (offline, nicht im Zwischenspeicher) warnt er und prüft nur die
  NPK-Kennung; lege sie deshalb neben von Hand abgelegte Pakete (`npk-verify.py --save`).

## `npk-verify.py`

Prüft RouterOS-Pakete, bevor du sie auf den Manager (`cfm/pkg/<ver>/`, Manager ohne Internet) oder in den
Zwischenspeicher des Spiegels legst (TODO 37, DV1.4.1): NPK-Kennung (bei `all_packages-*.zip` der Zip-Kopf) und
SHA-256 gegen die Prüfsumme, die MikroTik neben jedes Paket legt.

```bash
tools/npk-verify.py ~/Downloads/routeros-7.25.2-arm64.npk ~/Downloads/wifi-qcom-7.25.2-arm64.npk
tools/npk-verify.py --save pkg/7.25.2/          # Verzeichnis; geholte Prüfsummen als .sha256 daneben ablegen
tools/npk-verify.py --offline --strict pkg/     # nur Prüfsummen daneben; ohne Prüfsumme = Fehler
```

* Die Prüfsumme kommt aus `<datei>.sha256` daneben, sonst von `download.mikrotik.com/routeros/<ver>/` (Version aus
  dem Dateinamen); `--offline` holt nichts.
* Je Datei `ok`, `FALSCH`, `keine NPK-Kennung` oder `ungeprüft`; Exit-Code 1 bei `FALSCH` oder fehlender Kennung, mit
  `--strict` auch bei `ungeprüft`.
* Der Manager prüft beim Download selbst nur die NPK-Kennung: RouterOS kann per Skript keine SHA-256 rechnen
  (`:convert transform=` kennt nur `md5` und `sha512`).

## `rf-others.py`

Stellt die Einträge für `wifi.rsc` `others` zusammen (TODO 51, DW3.5.1): andere Funknetze im 2,4-GHz-Band, die
`$cfmWifiScan` in den Kanalvorschlag einrechnet. Ohne Datei fragt es je Netz nach (Typ, Kanal, Energie, neben welchem
AP), mit Datei liest es Kanal und Energie selbst:

```bash
tools/rf-others.py --overlay site-x                         # interaktiv, APs des Standorts zur Auswahl
tools/rf-others.py --z2m configuration.yaml --near ap1      # Zigbee2MQTT (auch bridge/info als JSON)
tools/rf-others.py --zha config_entry-zha.json --near ap2   # ZHA-Diagnose aus Home Assistant: Kanal, Energie in %
tools/rf-others.py --ot ot-ctl.txt --key otbr               # Ausgabe von "ot-ctl channel" und "ot-ctl scan energy"
```

Ausgabe ist die Zeile `"others"={…}` für `wifi.rsc` und je Netz der Wert für das Energie-Feld des Wizards. Wo die
Werte in Zigbee2MQTT, ZHA und OpenThread stehen: Admin-Guide 9.5 („Werte finden“).

## `pcap-targets.py`

*Bis 0.9.1 `pcap-ziele.py`; der alte Name und die Option `--liste` (jetzt `--list`) sind mit 1.0 entfallen.*

Ein Gerät soll in eine Zone ohne Internet (z.B. IoT), braucht aber seine Cloud. Freigeben kannst du
sie mit einer `allow`-Liste in `global.rsc` (Admin-Guide, `policy`/`allow`) – vorher musst du wissen,
welche Namen und Ports das Gerät anspricht. Das Skript liest dazu einen Mitschnitt.

1. Mitschnitt aufnehmen, während das Gerät arbeitet (App bedienen, Programm starten), am besten
   einige Stunden: an einer Fritz!Box unter `http://fritz.box/html/capture.html` die Schnittstelle,
   an der das Gerät hängt (WLAN oder LAN) – der Mitschnitt ist ein Download im Browser und reißt ab, sobald der
   Rechner das Netz wechselt. Besser am cfm-Router: `$cfmSniff host=<router> lease=<name> duration=12h` auf dem
   Manager (Admin-Guide, DU2.3) schneidet nur dieses Gerät mit, der Manager legt die Datei unter `sniff/` ab
   (`scp <user>@<manager>:cfm/sniff/<datei>.pcap .`).
2. Auswerten:

```bash
tools/pcap-targets.py mitschnitt.eth --leases site/leases.rsc        # welche Geräte sind drin?
tools/pcap-targets.py mitschnitt.eth --mac 02:00:00:00:00:AA --list iot-geraet
```

Je Gerät siehst du die DNS-Anfragen, die Verbindungen ins Internet (Port, Adresse, Name aus DNS,
TLS oder HTTP) und im LAN, am Ende einen Vorschlag wie `"iot-geraet"={"api.example.com:tcp/443"}`.
Prüfe ihn: Einträge mit einer IP statt eines Namens können sich ändern. Liest pcap (auch das „modifizierte“ der Fritz!Box) und pcapng, auch abgebrochene `.part`-Dateien, ohne
Fremdpakete. Verschlüsseltes QUIC (`udp/443`) zeigt nur die Adresse, den Namen dann aus den DNS-Anfragen.

## `wlan-btm.py`

Ein Client bleibt an einem schwachen AP hängen, obwohl `steer` (DW2.4) ihn wechseln lassen soll. Vorschläge zum
Wechsel (BSS Transition, 802.11v) schickt der AP nur Clients, die das in ihrer Anmeldung melden. Das Skript liest einen
Mitschnitt vom Funk und zeigt es je Client – dazu 802.11k, FT, die AKMs und den Ablauf (Anmeldung, Trennung mit Grund,
Wechselvorschläge mit Antwort).

1. Mitschnitt auf einem freien Radio im Kanal des APs (es sendet währenddessen nicht als AP):
   `/interface/wifi/sniffer wifi1 pcap-file=btm pcap-size-limit=20000000 duration=4m filter="type == 0 && subtype != 8"`
   (nur Management-Frames ohne Beacons), Datei per `scp` holen. Oder als Strom: `stream-address=<Rechner>` und am
   Rechner `tcpdump -i <if> -w btm.pcap udp port 37008`. An einem Radio, das der CAPsMAN verwaltet, lehnt RouterOS den
   Sniffer ab (`failure: not allowed`, 7.25.1); vorher `/interface/wifi/cap/set enabled=no` – das Radio hört dann im
   Monitor-Modus auch fremde Frames auf seinem Kanal, aber nur in Funkreichweite: Gerät nahe an den Client stellen.
2. Während der Aufnahme am Client WLAN aus und wieder an – erst der Association Request zeigt die Fähigkeiten.
3. Auswerten:

```bash
tools/wlan-btm.py btm.pcap --mac 02:00:00:00:00:AA     # ein Client
tools/wlan-btm.py btm.pcap                              # alle, die sich im Mitschnitt anmelden
```

Die Zusammenfassung zeigt jede Fassung der Fähigkeiten getrennt – je Quelle (Association Request, gezielter Probe
Request, Wildcard-Probe) und SSID, mit Anzahl und Zeit. Handys schicken je nach Probe verschiedene Extended
Capabilities (ein Android-Handy: gezielte Probes ohne BTM-Bit, Wildcard-Probes mit); das Urteil („→ …“) stützt sich
deshalb nur auf den (Re)Association Request je SSID. FT und AKM nennt das Skript nur dort – Probe Requests tragen keine
Mobility Domain. Fehlt der Association Request, sagt die letzte Zeile das. Steht dort „meldet KEIN BSS Transition“,
hilft bei diesem Client nur eine Trennschwelle (`drop`/`join`/`hold`).
`--all` zeigt jeden Management-Frame der Clients (sonst Probe Requests nur zusammengefasst), `--probe` die Fähigkeiten
aus Probe Requests auch ohne `--mac` (zufällige MACs der Handys erscheinen dann einzeln).
Mit PMF (WPA3) sind die Wechselvorschläge selbst verschlüsselt – das Skript zeigt dann nur Zeit, Richtung und Länge.
Liest pcap/pcapng mit 802.11, Radiotap (mit Signal) oder TZSP; nur Standardbibliothek.

## `wifi-sign.py`

Ein Schild zum Aushängen, z.B. fürs Gäste-WLAN: A4-PDF mit Überschrift (Deutsch und Englisch), QR-Code (rund
12 cm, das übliche Format `WIFI:T:…;S:…;P:…;;` – iOS und Android verbinden sich direkt aus der Kamera), darunter SSID
und Passphrase zum Abtippen (Monospace, `0/O` und `l/1` unterscheidbar). Die SSID kommt aus `wifi.rsc` des Overlays,
die Passphrase aus dem Vault des Managers (`cfm:psk.<Schlüssel>`, per SSH) oder verdeckt von der Tastatur:

```bash
tools/wifi-sign.py --overlay site --ssid guest --manager <user>@<manager> -o ~/gast-wlan.pdf
tools/wifi-sign.py --overlay site --ssid guest                    # Passphrase abfragen
tools/wifi-sign.py --name Cafe --sec none                         # offenes Netz, ohne Passphrase
```

Optionen: `--title "Gäste-WLAN|Guest Wi-Fi"` (zwei Zeilen), `--hint "…"` (Zeile am unteren Rand), `--hidden` (SSID
nicht ausgestrahlt), `--passphrase-stdin` (Passphrase aus einer Pipe), `--port` (SSH-Port des Managers). Typ im QR-Code: `WPA` für WPA2 und gemischt WPA2/WPA3, `SAE` nur bei reinem WPA3. Das PDF enthält
die Passphrase und entsteht mit Rechten `0600` – nicht ins Repo legen, nach einem Passwortwechsel neu erzeugen. Braucht
`python3-segno` und `python3-cairo` (Debian/Ubuntu). Tests: `tools/wifi-sign-test.py`.
Dasselbe Schild ohne Python: Knopf „WLAN-Schild“ im cfm-Editor (DT3.4.1).

## `netbox-compare.py`

Vergleicht die Planung in NetBox mit cfm und den Geräten (TODO 55, DT2.3, Admin-Guide 11.7). NetBox ist der
Planungsstand, cfm bleibt führend: Das Tool ändert nichts, weder in NetBox noch in den Site-Daten, es berichtet nur.
Bis 0.9.0 hieß es `netbox-abgleich.py` (Weiterleitung bis 0.9.x, seit 1.0.0 entfernt).

```bash
NETBOX_TOKEN=… tools/netbox-compare.py --netbox https://netbox.example --site <slug> --manager admin@192.168.10.2
tools/netbox-compare.py --netbox … --site … --token-file ~/.netbox-token --state <verz>   # state/ liegt lokal
tools/netbox-compare.py --plan plan.json --state <verz>                                  # ohne NetBox
```

* Mit `--manager` startet das Tool am Manager `$cfmNetbox` (wertet die Site-Daten aus, Standard: letztes Release,
  `--ver 0` = `work/`) und holt per SFTP `state/netbox.json` und je Gerät `state/<name>/netbox.json`, `status.dat`
  und `export.rsc`. Dafür brauchst du wie bei `pull-site.sh` einen SSH-Key am Manager.
* Verglichen werden Geräte (Seriennummer, Modell, `cfm_role`, MGMT-IP), Ports (vorhanden, Profil `cfm_port` bzw.
  `cfm_port_default`, 802.1Q-Modus, Bond), Kabel (NetBox ↔ `links` im Hostfile ↔ LLDP/MNDP), VLANs, Prefixe,
  IP-Adressen (MGMT, Gateways/VIPs, feste Leases, WireGuard und alle Adressen auf den Geräten) und Tunnel der
  Standortkopplung.
* Ausgabe je Bereich: `✘` Abweichung, `!` Hinweis, mit `--all` auch `·` Info (z.B. Adressen, die nur in NetBox
  stehen). `--json` gibt die Befunde als JSON aus (je Befund `area` = `devices`/`ports`/`cables`/`vlans`/`prefixes`/`ips`/`tunnels`, `kind` = `deviation`/`note`/`info`, `object`, `text`; bis 0.9.0 deutsche Schlüssel), `--save-plan <datei>` legt den gelesenen Plan ab. Exit-Code
  0 ohne Abweichung, 1 mit, 2 bei einem Fehler.
* `--port` (SSH) und `--base flash/cfm` wie bei `upload-seed.sh`.
* `--save-plan <datei>` ohne `--state`/`--manager`: nur NetBox lesen und den Plan speichern (Test von Token und
  Zugriff, auch bevor `$cfmNetbox` auf dem Manager ist).
* `--read-only [--key <datei>] [--known-hosts <datei>]`: Soll und Ist als User `cfm-netbox` holen (nur Lesen, `global.rsc` `netbox`; das Skript
  `cfm-netbox-run` gibt die Dateien aus, kein SFTP; immer das letzte Release, die Ablage kennt der Manager). So ruft es das Custom Script in `tools/netbox/` auf.
* Token anlegen (nur lesend) und ablegen: Admin-Guide 11.7. `--ca <pem>` für eine NetBox mit eigenem Zertifikat,
  `--insecure` prüft das Zertifikat nicht.
* `--vlan-group <slug>`: VLANs aus einer VLAN-Gruppe statt der Site. Token mit `nbt_` (NetBox 4.5) geht als Bearer,
  ältere als `Token`. Nur Standardbibliothek; Tests: `tools/netbox-compare-test.py`.

## `netbox-import.py`

Einmaliger Start-Import cfm → NetBox (TODO 55 Baustein 2, DT2.3, Admin-Guide 11.7): legt in NetBox an, was dort fehlt,
damit danach dort geplant und mit `netbox-compare.py` verglichen werden kann.

```bash
tools/netbox-import.py --site <slug> --manager admin@192.168.10.2 --save-plan plan.json   # nur der Plan
tools/netbox-import.py --site <slug> --state <verz> --netbox https://netbox.example --token-file <rw-token>   # Probelauf
tools/netbox-import.py … --write                                                          # anlegen
```

* Quellen wie beim Abgleich (`--manager` startet `$cfmNetbox`, oder `--state`; `--ver`, `--port`, `--base`).
* Ohne `--netbox`: nur der Plan aus cfm (Zusammenfassung, Hinweise auf Übersprungenes, mit `--save-plan` als
  Datei im Format des Abgleichs). Mit `--netbox` ohne `--write`: Probelauf, NetBox wird nur gelesen, `+` =
  würde angelegt, `~` = würde ergänzt. `--write` braucht ein Token mit Schreibrecht.
* Vorhandenes bleibt, nur leere Felder werden gefüllt; ein zweiter Lauf legt nichts an. Die Site wird angelegt, wenn
  sie fehlt. NetBox 3.7 bis 4.6 (`device_role`/`role`, `content_types`/`object_types`, Prefix-`site`/`scope` ab 4.2,
  Tunnel mit Kapselung WireGuard ab 4.0, davor `ip-ip`).
* `--vlan-group`, `--ca`, `--insecure` wie beim Abgleich. Tests: `tools/netbox-import-test.py` (NetBox im Speicher,
  Rundlauf Import → Abgleich ohne Abweichung).
* Netze, die mehrere Standorte nutzen: `--vrf <name> --vrf-net <cidr>` (mehrfach) legt sie samt Adressen in eine VRF
  (DT2.6); ohne die Option bleibt ein Prefix einer anderen Site unberührt.
* Regelmäßig (DT2.4): `--live` pflegt nur Ist-Felder (`cfm_live_ros`, `cfm_live_seen`, `cfm_live_neighbor`; leere
  Seriennummer), zeigt neue Objekte und die Abweichungen des Plans; `--live --adopt-plan` legt Neues an und füllt
  leere Plan-Felder; `--overwrite` (mit `--write` bzw. `--live --adopt-plan`) ersetzt auch abweichende
  Plan-Werte durch die aus cfm (DT2.9, Zeilen `≠`). `--read-only --key … --known-hosts …` wie beim Abgleich (User
  `cfm-netbox`). Exit-Code 1 bei Abweichungen.

* Fehlt in NetBox ein Gerätetyp, legt der Import ihn mit Interface-Vorlagen aus den Ports des ersten Geräts an.
  `--type-yaml <verzeichnis>` schreibt je neuem Typ einen Entwurf für die Device-Type-Library (auch im Probelauf).

## `wg-client-setup.sh`

Legt die WireGuard-Verbindung zum Admin-Netz als NetworkManager-Verbindung an (Linux, braucht
`nmcli`; den Schlüssel erzeugt `genkey` mit `wg` aus `wireguard-tools`, ohne das Paket mit OpenSSL). Das
geht in zwei Schritten, weil jede Seite den Public Key der anderen braucht:

```bash
tools/wg-client-setup.sh genkey      # 1. Schlüssel erzeugen, Public Key nach wireguard.rsc (peers)
                                     #    dann $cfmRelease; den Key des Routers zeigt /interface/wireguard/print
tools/wg-client-setup.sh connect --name cfm-mgmt --endpoint <öffentliche-IP>:13231 \
  --server-pubkey <KEY-DES-ROUTERS> --address 192.168.250.2/32 \
  --allowed-ips 192.168.250.0/24,192.168.10.0/24     # 2. Verbindung anlegen
nmcli connection up cfm-mgmt                         # verbinden
```

Den Schlüssel legt `genkey` unter `~/.config/wireguard/<name>.key` ab (`--keyfile` ändert das, bei `connect`
ebenso); `--keepalive 25` hält die Verbindung hinter NAT offen. Die Adresse passt zu `peers.<name>.addr` in `wireguard.rsc`. Mit VRRP ist der Endpoint die VIP des
WAN-VLANs, der Key ist auf allen Routern derselbe. Mehr dazu im Admin-Guide, Abschnitt 10.4.

## `git-host/cfm-git-sync`

Externe Sicherung (DS2.4): Nach Release, Rollback, Promote, Audit, Onboarding, Vault-Backup und neuen
Geräte-Exporten ruft der Manager per SSH dieses Skript auf einem Linux-Server auf. Es holt den
Stand per SFTP und committet ihn in ein Git-Repo, auf Wunsch mit `git push`.

* Einrichtung einmalig, Schritt für Schritt im Kopf des Skripts: User `cfm` auf dem Server, Key des
  Managers als Forced Command in `~cfm/.ssh/authorized_keys`, ein SFTP-User `cfm-git` auf den
  Managern, `/etc/cfm-git-sync.conf`, in `global.rsc` `"hook"={"host"=…;"user"="cfm"}`.
* Versionen unter `archive/` holt es nur, wenn sie im Repo fehlen oder sich geändert haben.
* RouterOS wartet höchstens 60 s auf eine Antwort. Dauert ein Lauf länger als `WAIT` (20 s), geht er im Hintergrund weiter.
  Scheitert er dort, meldet es der nächste Aufruf; der letzte Fehler steht in `<REPO>.err`. Ein gescheiterter `git push` wird
  beim nächsten Lauf nachgeholt.
* Von Hand auf dem Server: `cfm-git-sync manual`. Admin-Guide, Abschnitt 11.10.

## `home-assistant/cfm_ssid.py`

Schaltet eine schaltbare SSID (DW4.1, DW4.2, z.B. das Gast-WLAN) aus Home Assistant und fragt ihren
Zustand (an den WLAN-Interfaces) und die eingebuchten Clients ab. Es spricht direkt die RouterOS-API
des CAPsMAN an.

```bash
cfm_ssid.py guest on | off | state | until | clients
```

Die Zugangsdaten stehen in `cfm_ssid.json` neben dem Skript. Einbau in Home Assistant, Test und
Fehlersuche: [docs/de/home-assistant.md](../docs/de/home-assistant.md).

## `home-assistant/cfm_port.py`

Schaltet einen umschaltbaren Port (`portSwitch` im Hostfile, DP1.4.1, z.B. die Dockingstation) aus Home Assistant
zwischen `normal` und `alt` und fragt den Zustand ab. Es spricht die RouterOS-API des Geräts mit dem Port an, mit
demselben User wie `cfm_ssid.py`.

```bash
cfm_port.py 192.168.10.30 dock normal | alt | state
```

Liegt neben `cfm_ssid.py` (nutzt dessen API-Client und `cfm_ssid.json`). Einbau in Home Assistant:
[docs/de/home-assistant.md](../docs/de/home-assistant.md), Abschnitt 8.

## `home-assistant/cfm_fleet.py`

Liest den Flottenzustand aus dem Skript `cfm-fleet` (TODO 99, DU4.5) per RouterOS-API von den Managern und gibt ihn als eine
Zeile JSON für einen `command_line`-Sensor aus: je Gerät stumm, Release, Apply, RouterOS-Version, Update, Lizenz,
dazu die offenen Meldungen. Fragt alle genannten Manager und nimmt den neuesten Stand.

```bash
cfm_fleet.py 192.168.10.2,192.168.10.3        # oder "managers" in cfm_ssid.json
```

Liegt neben `cfm_ssid.py` (nutzt dessen API-Client und `cfm_ssid.json`). Tests: `cfm_fleet-test.py`. Einbau in Home
Assistant: [docs/de/home-assistant.md](../docs/de/home-assistant.md), Abschnitt 9.

## `chr-lab/`

Das Testlabor startet RouterOS als virtuelle Maschinen und spielt ganze Abläufe durch (Aufnahme,
Release, Rollback, Onboarding, VRRP, MLAG …). Anleitung: [chr-lab/README_de.md](chr-lab/README_de.md).

## `cfm-lease.sh`

Feste Lease von außen eintragen (TODO 102, DN1.3, Admin-Guide 11.8): ruft am Primary-Manager das Skript `cfm-lease`
auf, per SSH als User `cfm-lease` (Key, `global.rsc lease.from`) oder mit `-r` per REST (`/rest/execute`, Passwort in
`CFM_LEASE_PW`, `lease.rest="yes"`).

```bash
tools/cfm-lease.sh -k ~/.ssh/cfm-lease cfm-lease@192.168.10.2 add name=web1 vlan=30        # MAC und IP wählt der Manager
tools/cfm-lease.sh -k ~/.ssh/cfm-lease cfm-lease@192.168.10.2 add name=cam2 vlan=40 mac=02:00:00:00:00:41 ip=60 acme=yes
tools/cfm-lease.sh -k ~/.ssh/cfm-lease cfm-lease@192.168.10.2 del name=web1
CFM_LEASE_PW=… tools/cfm-lease.sh -r -c ca.pem cfm-lease@manager.example.net list vlan=30
```

Ausgabe: `LEASE ok vlan=… name=… mac=… ip=…`, `RELEASE v<N>` bzw. `RELEASE no (<Grund>)`, ggf. `CNAME …`, am Ende
`RESULT ok` (Exit-Code 0) oder `RESULT error: …` (1). Für Proxmox: `tools/pve/`.

## `netbox-adopt.py`

Bis 0.9.0 `netbox-uebernahme.py` (Weiterleitung bis 0.9.x, seit 1.0.0 entfernt). Gegenrichtung zu `netbox-import.py` (TODO 55,
DT2.5, Admin-Guide 11.7): Plan aus NetBox als unified diff gegen ein
Site-Overlay – `ports`/`portDefault`/`links` der Hostfiles, Leases mit DNS-Namen und MAC, neue VLANs als Kommentar,
LAGs als `bonds` im Hostfile bzw. als MLAG-Bond in `mlag.rsc`, Tunnel `wg-site-*` als Kommentar in `wireguard.rsc` (DT2.9).

```bash
tools/netbox-adopt.py --overlay site-a --netbox https://netbox.example --token-file <ro-token> --site <slug>
tools/netbox-adopt.py --overlay site-a --plan plan.json        # Plan aus netbox-compare.py --save-plan (ohne Leases)
tools/netbox-adopt.py … --diff-file vorschlag.diff | --write
```

Nichts wird gelöscht, Kommentare und Reihenfolge bleiben; Exit-Code 0 = nichts zu tun, 1 = Vorschlag, 2 = Fehler.
Tests: `tools/netbox-adopt-test.py`.

## `netbox-export.py`

Gibt die Planung einer Site aus NetBox als `wizard.json` für den Konfigurations-Wizard aus (DT2.11): Geräte mit
`cfm_role`, Port-Profile, Kabel als Uplink und Gegenstelle, VLANs, MGMT-Netz. Dasselbe als Custom Script *cfm-Export*
in NetBox ([netbox/README.md](netbox/README.md)).

```bash
tools/netbox-export.py --netbox https://netbox.example --token-file <ro-token> --site <slug> -o wizard.json
tools/netbox-export.py --plan plan.json -o wizard.json     # Plan aus netbox-compare.py --save-plan
```

Kabel zählen nur an Trunk-artigen Ports (nicht `wan`, nicht `access`); Wurzel ist das Bestandsnetz (Geräte ohne
`cfm_role`), sonst der Primary-Manager. LAGs übernimmt der Wizard nicht (Hinweis, danach `netbox-adopt.py`). Tests:
`tools/netbox-export-test.py`.

