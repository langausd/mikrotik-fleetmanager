# Erledigt

Was aus [TODO.md](TODO.md) erledigt ist, mit den Nummern der Punkte (neue Punkte in TODO.md zählen weiter, zuletzt 142).
Begründungen stehen in [DECISIONS.md](DECISIONS.md), Testergebnisse in [TEST-STATUS.md](TEST-STATUS.md).

* [Verlauf](#verlauf) – was wann erledigt wurde, neueste oben
* [Erledigte Punkte](#erledigte-punkte) – die Punkte des Verbesserungsplans mit Befund und Umsetzung
* [Frühere Fassungen](#frühere-fassungen) – Volltext der Punkte, die in TODO.md auf ihren offenen Rest gekürzt sind
* [Behobene Fehler](#behobene-fehler)

## Verlauf

* **Am 2026-12-31 (für 1.1.0):** 140 (Sicherung in ein Git-Repo, ganze Kette vom Manager bis zum Push, DS2.4) und 141 (der
  Manager räumt vor seinem eigenen RouterOS-Update auf, DV1.8) im Labor bestanden, Hardware folgt.
* **Am 2026-12-30 (für 1.1.0):** 139 (DNS-Schleife zwischen Standorten mit verschachtelter Domain, DR4.3.3) im Labor bestanden,
  Hardware folgt. 134 abgeschlossen: RouterOS 7.25.3 läuft seit dem 29.12. an beiden Standorten.
* **Am 2026-12-30 (Pflege-Release 1.0.1):** 135 auf Hardware bestanden (zweiter Standort, vier Router mit VRRP). 1.0.1-rc1 läuft
  damit an beiden Standorten.
* **Am 2026-12-28 (Pflege-Release 1.0.1):** Aus 49 die Länge der WLAN-Passphrasen in `$cfmCheck` (DW2.2.2), aus 130 die Warnung
  ohne `sshHostKeys` (DS1.5.2), beides im Labor bestanden. Offen bleibt in 130 der neue Standard `"pin"`. Auf Hardware: Update
  von 0.9.2-dev direkt auf 1.0.1-rc1 und 69 mit nur einem Router.
* **Am 2026-12-27 (Pflege-Release 1.0.1):** 137 (Neuaufnahme eines Geräts, das nur seine Konfiguration verloren hat, DM3.5.1)
  im Labor bestanden.
* **Am 2026-12-26 (Pflege-Release 1.0.1):** 135 (Router mit VRRP vergleichen jede Minute Zustand und Dienste, DR1.5.2) und 136
  (neue Vault-Einträge erreichen Backup-Manager und Vault-Backup, DS2.3.1) im Labor bestanden, Hardware folgt.
* **Am 2026-12-27:** Release `1.0.0` auf GitHub, das erste ohne Pre-Release (Tag `v1.0.0` auf `v1.0.0-dev`, Kriterium DT1.3: rc2
  gut einen Tag am zweiten Standort mit elf Geräten ohne Befund, der gegen das Release spricht; Labor siehe
  [TEST-STATUS.md](TEST-STATUS.md#läufe-je-routeros-version)). 123 abgeschlossen: Import ohne Änderungen mit 1.0 auf dem CRS328
  9,4 statt 63,3 s, auf dem hEX nur 5,6 statt 6,5 s. Neu dabei das Notfall-Kit (DM3.5), nachdem der CRS328 beim Update auf
  RouterOS 7.25.3 seine Konfiguration verlor. 135, 136 und 137 folgen mit 1.0.1.
* **Am 2026-12-25 (Release 1.0 vorbereiten):** 73 abgeschlossen. Ohne ein Gerät mit der Rolle `capsman` ist niemand mehr CAPsMAN
  (DW1.5.1), `$cfmCheck` und `$cfmManifests` fangen das ab, Vorlage und Wizard geben die Rolle dem Manager. Aus dem Rest von
  73 bleibt nichts offen: Wird `mgr-check.rsc` wieder zu groß, warnt `rsc-check.py`.
* **Am 2026-12-25 (Aufräumen):** TODO.md gegen TEST-STATUS und die Logbücher der Standorte geprüft. Erledigt: HTTPS am zweiten
  Standort (25), DNS-Freischaltung und Module aus `work/` auf Hardware (73), Umschalten am Taster und aus Home Assistant
  (65), Aufräumen abgebauter APs (58), Downgrade-Sperre von RouterOS (49, DV1.7), Pilotbetrieb (0), Labor-Wackler cm2. Die
  Punkte 25, 55, 58, 62, 65, 73 und 102 sind in TODO.md auf ihren Rest gekürzt, der frühere Text steht unter
  [Frühere Fassungen](#frühere-fassungen).
* **Am 2026-12-25 (Nachtschicht, Review für 1.0):** Sicherheit: Seriennummer beim Aufnehmen geprüft, Agent mit Prüfsumme
  (DS1.3.1), Signer nur für den eigenen Gerätenamen (DS3.6.2), IPv6-Ziel `wan` ohne private Netze (DR5.3), `cfm-lease` und
  `cfm-netbox-run` nur für ihren User (DS3.7), User entfernter Geräte gelöscht (DS2.5.2), gefälschte Absender aus `mgmtExtra` bewusst so gelassen (132, DR2.6.1), private Schlüssel beim Export nicht mehr mitlesbar (131, DS2.6). Code-Kommentare englisch, Vorlagen
  zweisprachig (133, DG1.7.4). Kein 0.9.3:
  Die Fixe kommen mit 1.0 (Entscheidung des Nutzers). Nebenläufigkeit: Sperre um Release und Aufstieg (DM2.5), Anfragen der
  DNS-Selbstbedienung nacheinander (DN3.2.2). Laufzeit und Flash: Import halbiert (DG4.8), RAM-Disk (DG4.7.1), Reapply im
  Trockenlauf (DG2.3.2), Spiegel nach Verzeichnis (DM3.4), örtliche Abrufe (DG4.9). Übergänge vor 0.9.2 entfernt, das
  Upload-Skript prüft den Stand (DG1.10). Admin-Guide neu gegliedert und in beiden Sprachen neu geschrieben, Labor mit
  Schnappschuss und Gruppen (DT1.4).
* **Am 2026-12-24:** Release `0.9.2` als GitHub-Pre-Release (Tag `v0.9.2` auf `v0.9.2-dev`): 37, 51, 58, 69, 112, 118,
  128, 129, am zweiten Standort auf Hardware geprüft. Danach in `main` gemergt; dort bekamen die drei Prüfungen von
  `capsmanApi` neue IDs (`cfm-CHK245`–`247`), und `pcap-ziele.py` samt `--liste` entfiel.
* **Am 2026-12-21:** Release `0.9.1` als GitHub-Pre-Release (Tag `v0.9.1` auf `v0.9.1-dev`, Kriterium DT1.3: rc2 einen
  Tag am zweiten Standort ohne Befund; Labor `e2e.sh` 660/660, englisch bis auf den Paket-Download in Schritt 13,
  mlag, wizard, alle Onboarding-Läufe grün). Davor am 19.12. der Lese-Fix DG4.4.1 auf dem Release-Branch, am 20./21.12.
  auf Hardware 109, 116, 117, 124, `netbox-compare.py`, `footprint.py`. `v0.9.1-dev` danach in `main`.
* **Am 2026-12-20 (Nachtschicht, Branch `v0.9.2-dev`):** Prüfsummen der RouterOS-Pakete (37, DV1.4.1); feste
  WLAN-Interfaces abgebauter APs räumt der CAPsMAN auf (58, DW4.2.1); DNS-Selbstbedienung per https und auf allen
  Routern (69, DN3.2.1); Energie der 802.15.4-Koordinatoren im Kanalvorschlag, Helfer im Wizard und
  `tools/rf-others.py` (51, DW3.5.1).
* **Am 2026-12-13 (Nachtschicht):** Kanal-Scan bewertet ein Radio an der SRD-Grenze bis 23 dBm wie gemessen (124,
  DW3.9.4), `$cfmWifiScan` ohne `band=` nennt den Standard 2,4 GHz (120). Anlass: cAP ax am ersten Standort auf 5745
  mit 14 dBm EIRP, für einen Client im Nebenraum unsichtbar.
* **Am 2026-12-10:** Wizard, Weg „Laufender Gerätepark“ (121.1–121.5): Manager im Bestand ohne Reset
  (`bootstrap-manager.rsc` `apply="no"`, MGMT-Interface über die VLAN-ID, Bridge-Name geprüft), Router-Manager ohne
  getaggtes MGMT am Uplink, gefundene VLANs der Vorlage zuordnen, MGMT am Namen, Netze der VLANs, erkannte Profile an
  Kabel-Ports bleiben, `portDefault`-Vorschlag, Portnamen zur Auswahl, Uplinks aus LLDP/MNDP, Sammeldatei per SSH.
* **Am 2026-12-10:** DNS zum anderen Standort über das LAN-LAN-VPN der Internet-Router (122, DR4.3.2): `sites` →
  `"via"="wan"` mit DNS-Weiterleitung und DNS-Freigabe am WAN, solange der Standort keinen `pubkey` hat. Overlays beider
  Standorte vorbereitet, Release beim Nutzer.
* **Am 2026-12-07/08 (Branch `dev-0.9.1`, ab 8.12. `main`):** eigene DNS-Einträge zentral (117, DN3.3), Anmeldung
  im cfm-Editor (116), `on-backup` nach einem Master-Ausflug noch einmal (110, DR1.5.1); Befunde 118 geklärt. Am 8.12.
  Release `0.9.0` als GitHub-Pre-Release (106, Prüfliste am ersten Standort 6.–8.12.), `dev-0.9.1` in `main`
  zurückgeführt; 111 (Ausgaben aus der Prüfliste, DR2.5.2) und die einfachen Teile von 112 (NetBox-Abgleich);
  [RELEASE.md](RELEASE.md) ist jetzt die Checkliste für jedes Release. Hardware für 109–111, 116, 117 am Wochenende
  12./13.12.
* **Nachtschicht 6./7.12.2026 (Branch `dev-0.9.1`, unbeaufsichtigt, Labor):** Befunde der Hardware-Prüfung 0.9.0
  behoben (115): Lease an andere MAC, Zielport beim Onboarding, Umlaute im Log, Ablage auf `flash/` als Disk, SNMP
  SHA256 vor 7.25, Uhr in der Probe. Anlass am Standort: Onboarding eines hEX S (7.23.1) in einer Neustart-Schleife
  und ein Release mit umbenannter Lease, das zwei Router zurückrollen ließ.
* **Am 2026-12-06 abends (Nikolaus, Branch `dev-0.9.1`):** Konfigurations-Wizard (113) nach Befragung umgesetzt:
  HTML-Seite, Python-Generator mit `new-site.py --from`, NetBox-Export, Paritäts-, Browser- und Labortest; neu 114
  (Onboarding-Warteschlange am Manager, später).
* **Nachtschicht 2./3.12.2026 (unbeaufsichtigt, Labor):** cfm-Editor ohne vollständiges Lesezeichen, nur noch über
  „cfm“ (107, DT3.1.4). Release vorbereitet (106, DG1.5): `$cfmVersion` mit Git-Stand in `$cfmStatus`,
  `tools/release-check.py` (Standortdaten, Muster aus den Overlays), Entwurf der Release-Notes. IPv6-Grundgerüst
  (13, DR5.1): Präfix fest oder per DHCPv6-PD, ULA, SLAAC mit DNS im RA, Firewall `fw6r` nach den Zonen; mit VRRP
  nur `routerId` 1. Labor-Wackler cm2 (14b/14c) reproduziert und behoben: Der Agent des Backup-Managers wartet auf
  den eigenen Spiegel, bevor er beim Primary abruft.
* **Nachtschicht 1./2.12.2026 (unbeaufsichtigt, Labor):** `$cfmWifiScan` wartet die CAC ab, scannt ohne DFS zuerst
  und rechnet einen Messpunkt ohne Netze mit den Netzen der Nachbarn; Pool der Vorlage mit 52–64 (TODO 104, DW3.9.3;
  Vorschlag 5/6 GHz jetzt in `lib/mgr-scan5.rsc`). Tabellenköpfe fett in normaler Schreibweise, `color=no` (105,
  DU1.6). Meldung `tls` bei TLS-Fehler oder Ablauf unter `notify.tlsWarn` (25, DS3.6.1). cfm-Editor: Hinweis, wenn
  die offene Datei auf dem Manager geändert wird (102, DT3.1.3). NetBox: Bonds, MLAG und Tunnel in der Übernahme,
  `--ueberschreiben` (55, DT2.9). Nebenbei: Zwei Änderungen standen nur in der gebauten Editor-Datei, jetzt auch in
  der Quelle; `build.py --check` im Pre-Commit-Hook. Neu: 106 (erstes Release, Vorschlag `RELEASE.md`), 107
  (Lesezeichen des Editors an der Grenze).
* **Am 2026-12-01 (Hardware, erster Standort):** Framework-Stand vom 30.11. und RouterOS 7.25.2 auf allen Geräten;
  Kanalvorschlag nach DW3.9.1/DW3.9.2 (TODO 95, 96 für 5 GHz) und Gast-Limit je Client bestanden (TEST-STATUS). Neu
  in TODO.md: 104 (Scan wartet die CAC nicht ab), 105 (Tabellenköpfe); `$cfmChannels` schreibt die Spalte `dBm`.
* **Am 2026-11-30 (Tag):** `$cfmPlan` von `mgr-check.rsc` nach `mgr-show.rsc` (TODO 73; `mgr-check.rsc` 55,4 →
  49,5 KB); entfernt die Übergangsprüfungen zur gemeinsamen Datei `authorized_keys` (DS3.3) und zum alten `skipDfs`
  (DW3.10), beide Standorte waren umgestellt. Labor `e2e.sh` 608/608 mit 7.25.1 und 7.25.2.
* **Am 2026-11-30 (Nachtschicht):** MLO-Schutz (DW2.3.2): mit `capsmanRadios` und MLO eigene Regeln des CAPsMAN
  ohne MLO, eigene Radios immer vom Werks-MLD gelöst (Befund 29.11.). TODO 103 Dateinamen klein (DM1.3.1): 62
  Pfadstellen mit `$cfmLower`, `$cfmCheckLower`, `tools/lower-names.sh`, Rollback schreibt Hostfiles klein,
  `upload-seed.sh`/`pull-site.sh`/Editor/`new-site.py`/NetBox-Tools; Admin-Guide 8.23. TODO 102 (DN1.3.1): Sweep
  entfernt Leases gelöschter Gäste (`del` mit MAC), REST-Passwort `user.cfm-lease` aus dem Vault. TODO 55 (DT2.8):
  Custom Script *cfm-Ist* als Job in NetBox.
* **Am 2026-11-29 (abends):** Wi-Fi 7 je AP und Band (DW3.11, `"be"={"<AP>"="5,6"}` in `wifi.rsc`): Befund vor
  dem MLO-Test – die hAP be³ sendeten mit `band` aus `channels` (`…-ax`), also ohne 802.11be und ohne echtes MLO.
  Hardware am selben Abend: be an den be³ und `cfm-reprov-alle` bestanden, MLO abgebrochen (TODO 48).
* **Am 2026-11-29:** `cfm-reprov-alle` (DW4.3.1): provisioniert alle CAPs und mit `capsmanRadios` die eigenen
  Radios neu – für Änderungen, die die Prüfung auf veraltete Interfaces nicht sieht (`multi-link-mode` beim
  Umschalten von MLO, Befund bei der Vorbereitung des MLO-Tests); Labor `e2e.sh` 599/599. Admin-Guide 8.21: Überblick
  und Einführung der NetBox-Anbindung Schritt für Schritt.
* **Am 2026-11-28 (spät):** NetBox-Start-Import am zweiten Standort gegen die echte NetBox (TODO 55): gemeinsam
  genutzte Netze in einer VRF (DT2.6, `netbox-import.py --vrf/--vrf-netz`, Abgleich liest Adressen je VRF), Geräte
  außerhalb von cfm und Ports ohne Ethernet-Typ nur Hinweis bzw. ausgenommen (DT2.7); Abgleich danach 0 Abweichungen.
* **Am 2026-11-28 (Hardware, zweiter Standort, 7.25.2):** **TODO 74** erledigt (Gast-Fallback mit Rückkehr und
  Isolation, zwei Gäste an verschiedenen APs, PPSK mit normaler und eigener Passphrase samt AP-Wechsel); **TODO 97**
  erledigt (Samsung stellt 802.11v je SSID selbst ab); Fehler „PPSK-Passphrase vor dem Release“ gefunden und behoben
  (neuer Eintrag fordert den Secret-Push an, Labor).
* **Am 2026-11-28:** Bekannter Fehler „Backup-Manager: Einspielen der Manager-Module scheitert“ geschlossen (vier
  Framework-Updates am Backup auf Flash ohne Fehler, DM1.1.1); neu in TODO.md: 103 (Dateinamen der Geräte klein).
* **Am 2026-11-26 (Tag):** **TODO 102** umgesetzt (DN1.3, Admin-Guide 8.22): feste Leases von außen über das Skript
  `cfm-lease` am Primary (User `cfm-lease`, SSH oder REST), `tools/cfm-lease.sh`, Proxmox-Gäste mit Tag `cfm` per
  Timer und Hook der Community Scripts (`tools/pve/`); Rest (Hardware, REST über https, acme-dns) bleibt in TODO 102.
* **Am 2026-11-26 (Nachtschicht):** **TODO 98** behoben (DR1.6, `$cfmCheck` prüft VRRP-IDs über VID 255). **TODO 101**
  erledigt (DO1.9, das Onboarding wartet bei device-mode `home` auf die Freigabe am Gerät). **TODO 100** erledigt
  (DU4.4, von BPDU-Guard gesperrte Ports in Status, `$cfmStatus`, Meldung und NetBox-Abgleich; fehlende Port-Profile
  in `upload-seed.sh`). **TODO 99** erledigt (DU4.5, Flottenzustand im Skript `cfm-fleet`, `cfm_fleet.py` für Home
  Assistant).

* **Am 2026-11-24 (Abgleich mit den Session-Logs der Termine an einem Standort):** **TODO 94** erledigt – Hardware 2026-11-23
  (v42, ap2): Rückkehr aus dem Fallback, `cfm-fallback` trägt in derselben Sekunde beide Gast-Slaves (2,4 und 5 GHz)
  in `cfm-iso` ein und entfernt die Verweise auf die alten Interfaces. **TODO 40** erledigt (Fallback weiterer SSIDs,
  Hardware 2026-11-18). **TODO 74** bis auf einen Rest bestanden (17.11.: normale Passphrase bei PPSK und FT-Roaming
  mit PPSK zwischen drei APs; 18.11.: Fallback weiterer SSIDs; 23.11.: Isolation nach der Rückkehr); offen bleiben zwei
  Gäste an verschiedenen APs und der zweite Standort. Die drei WLAN-Fehler vom 2026-11-04/16 stehen jetzt unter
  „Behobene Fehler“.

* **Am 2026-11-22:** **TODO 6** (Plan-Modus, Rest Berichtsgröße) erledigt: Der Agent kürzt den Planbericht vor dem
  Schreiben auf ~56 KB an einer Zeilengrenze („gekuerzt: N weitere Zeilen“, die Summe zählt alles), die
  FEHLER-Zeile auf 2000 Zeichen; `$cfmPlan` meldet bei Zeitüberschreitung die letzte `cfm:`-Fehlerzeile des Geräts
  (alter Agent: „contents too long“). **TODO 62** vorbereitet: `tools/wlan-btm.py` wertet einen WLAN-Mitschnitt
  (Radiotap/TZSP) auf 802.11v aus (BSS-Transition-Bit in Association Requests, BTM-Anfragen/-Antworten, PMF-geschützte
  Aktionen), mit Test in der CI; Messung vor Ort offen. **Konzept RADIUS/802.1X** (`docs/de/RADIUS.md`): User Manager auf
  dem Manager statt PacketFence, Ziel Dock-Port (65b), Laborbefunde zu Dot1X, offene Fragen. Labor e2e 544/544, VRRP
  184, MLAG 72, Onboarding 14/15/18.
* **Am 2026-11-21:** **TODO 92** umgesetzt (Hardware offen, bleibt in TODO.md): `dfs` als höchste erlaubte CAC
  (`no-cac`/`1min-cac`/`10min-cac`) unter `channels` 5 GHz und je AP als eigene Map, ersetzt `skipDfs` (Breaking
  Change, `$cfmCheck` lehnt den alten Schlüssel mit Übersetzung ab); Kanal-Objekte je AP aus `radios` setzen jetzt
  `skip-dfs-channels`; `$cfmWifiScan` rechnet je AP mit dessen Wert; Warnung bei `10min-cac` an APs mit Fallback
  (DW3.10). **Paket-Download** mit bis zu drei Versuchen (Pause 5 s/20 s) nach den Abbrüchen „Bad message“ im Labor.
  MNDP-Prüfung im Labor mit eigener raw-Regel und zweitem Anstoß, ohne ankommende Pakete übersprungen statt rot.
  Auswertung der Dauermessungen zum 5-GHz-Steering → **TODO 97**. Labor: `e2e.sh` **542 von 542**, VRRP, MLAG,
  Onboarding grün ([TEST-STATUS.md](TEST-STATUS.md)).

* **Am 2026-11-19/20 (vor Ort an einem Standort, danach Nachtschicht):** Hardware: Altnetz (2,4 GHz) auf die
  MikroTiks gezogen, Fremd-WLAN abgeschaltet, zweiter Einsatz von `$cfmWifiScan` (Befunde → TODO 96). **TODO 96**
  umgesetzt (Hardware offen, bleibt in TODO.md): Leistung vor dem Scan als EIRP mit Antennengewinn, Suche mit dem
  laufenden Plan als Start und Paar-Zügen („breit“ nie schlechter als Aktuell), freies Spektrum und APs ohne Band bei
  5/6 GHz (DW3.9.2); `$cfmChannels` zeigt `tx+g=EIRP`. Dazu **MLO je SSID** (`"mlo"` im ssids-Eintrag, DW2.3.1),
  **`wifiDebug`** in `global.rsc` statt Handeintrag (DU3.5), `$cfmCheck`-Hinweis zu `minSignal` neben einer
  Trennschwelle, Editor-Knöpfe „Kanäle“/„WLAN-Scan“ mit Übernahme des Vorschlags in `wifi.rsc` (DT3.5), Admin-Guide
  8.19 „WLAN-Kanäle planen“. Labor: `e2e.sh` **532 von 532**, VRRP, MLAG, Onboarding grün ([TEST-STATUS.md](TEST-STATUS.md)).

* **Am 2026-11-18/19 (vor Ort an einem Standort und nachts):** Hardware: Release v40 mit **DW1.12** auf allen drei Geräten,
  Fallback des Gasts auf 2,4 und 5 GHz bestanden ([TEST-STATUS.md](TEST-STATUS.md)); Kanalplan v41 nach dem ersten
  `$cfmWifiScan band=5` (Plan „breit“). **TODO 94** `cfm-fallback` gleicht `cfm-iso` in jedem Takt ab – der
  Gast-Slave am 5-GHz-Radio entsteht erst nach der CAC und blieb bis zum Agent-Lauf offen (DW1.12.2). **TODO 95**
  Kanalvorschlag nach dem ersten Einsatz korrigiert: Kanal mit Zusatz `/D`/`/I`, Kanal und Leistung vor dem Scan,
  keine Rollen-Warnung für den Manager als CAPsMAN (DW3.9.1); Admin-Guide „Breit oder robust?“. Labor:
  513 von 517, rot nur der neue Test selbst (korrigiert, einzeln grün) und zwei Zeitfehler (TEST-STATUS). **CI:**
  seit 2026-11-12 rot im Schritt `wifi-sign.py` (siehe Behobene Fehler).

* **Am 2026-11-17/18 (unbeaufsichtigt nach einer Fragerunde, aus dem Termin vor Ort am 17.11.):** **TODO 88** Index
  unter `/interface/wifi` nur noch `cfm:wfb:` – RouterOS zeigt den Kommentar des Datapaths an jedem Interface
  (DW1.12.1). **TODO 89/90** Kanalbreite je AP und Band in `radios` (`"5500/80"`), `$cfmCheck` prüft die
  EU-Blockgrenze 5725 MHz und 2,4 GHz bis 40 MHz, Vorlage-Pool 5180–5240 und 5500–5560 (DW3.8). **TODO 91**
  `$cfmChannels` zeigt die Kanäle live vom CAPsMAN (mit `*`), ohne virtuelle APs. **TODO 93** `$cfmWifiScan band=5|6`
  schlägt Kanal und Breite je AP vor (Kostenmodell mit DFS und Wetterradar, Leistung und Breite; Vorschlag „breit“
  und „robust“ mit fertiger `radios`-Zeile; Kandidaten aus dem Pool, `all=yes` für alle EU-Kanäle; DW3.9, Nutzer).
  Labor 7.25.1: `e2e.sh` **515 von 515** (nach einem Lauf mit Download-Abbruch in Schritt 13,
  [TEST-STATUS.md](TEST-STATUS.md)).

* **Am 2026-11-16/17 (unbeaufsichtigt nach einer Fragerunde):** **TODO 84/85** Weitere SSIDs im lokalen Fallback über
  eigene lokale virtuelle APs `fb-<key>-<Radio>`, geschaltet vom Skript `cfm-fallback` (Feature-Modul `ap.fbwatch`,
  alle 10 s, ~20 s nach dem Verlust des CAPsMAN an, beim Wiederverbinden aus, danach `cfm-iso` nachtragen);
  `slaves-static` schaltet cfm ab und räumt dessen Reste ab (DW1.12, ersetzt DW1.8/DW1.8.1/DW1.9, Nutzer). **TODO 72**
  `txPower` je AP und Band, Pool je AP und `"off"` je Band in `radios` (DW3.7, Nutzer). **TODO 87** 5-GHz-Pool der
  Vorlage 5180–5240 + DFS, `$cfmCheck` mit einer neuen Stufe „Hinweis“ (DW3.6, Nutzer). **TODO 86** `upload-seed.sh`
  fragt per `ssh` nach dem Lader des Managers. Labor 7.25.1: `e2e.sh` **501 von 501** (nach einem Lauf mit
  Download-Abbruch in Schritt 13, [TEST-STATUS.md](TEST-STATUS.md)). Hardware-Tests offen (74, Testplan in TEST-STATUS).

* **Am 2026-11-16 (unbeaufsichtigt nach einer Fragerunde):** **TODO 83** `$cfmCheck` gibt Warnungen, Fehler und
  „Prüfung: N Fehler, M Warnungen“ selbst aus, `quiet=yes` für interne Aufrufer (DG2.4.1). Bekannter Fehler behoben:
  Der Tick des Backup-Managers bricht ohne geladene Daten nicht mehr ab, `$cfmIsPrimary` nimmt dann die Managerliste
  aus `cfm-conf` (DM3.3). **TODO 78** `cfm-mgr` lädt abweichende Manager-Module aus `work/lib/`; nach einem Rollback
  auf dem Manager (Apply-Fehler oder Watchdog) gilt der installierte Code, `$cfmRelease` warnt und läuft trotzdem
  (DM1.4, Nutzer). **TODO 82** Knopf „WLAN-Schild“ im cfm-Editor mit eigenem QR-Encoder (`tools/editor/cfm-qr.js`,
  Test mit gjs und libzbar), Passphrase der SSID oder ein PPSK-Eintrag aus dem Vault (DT3.4.1, Nutzer). Dazu im
  Editor „Promote“ und „Status“ sowie eine eigene Rückfrage bei leerer Release-Notiz (DT3.1.2, Nutzer). Labor 7.25.1:
  `e2e.sh` **485 von 485** (erster Lauf 478 – sieben Folgefehler eines einmaligen Download-Abbruchs der Labor-VM in
  Schritt 13, [TEST-STATUS.md](TEST-STATUS.md)). Dazu offene Frage O8 in [NETINSTALL.md](NETINSTALL.md) (Branding-Paket
  auf Bestandsgeräten).

* **Am 2026-11-12 (Befund an einem Standort, vor dem Rollout der Standortkopplung):** `asymRouting` auch für private
  Netze hinter dem Internet-Router, als Liste `{"internet";"<Netz>"}` (DR3.2.1): Hosts mit der VIP als Gateway sind
  über ein VPN des Internet-Routers (Fritz!Box-LAN-LAN-WireGuard) erreichbar; führt ein Standort-Tunnel mit `pubkey`
  dasselbe Netz, lassen die Router die Regel aus und warnen. Ein Standort ohne `pubkey` ist nur vorbereitet –
  Interface, Schlüssel, Zone, Port, aber keine Routen und keine DNS-Weiterleitung (DR4.3.1). Die `asymRouting`-Prüfung
  zog nach `lib/mgr-checkn.rsc`. Labor 7.25.1: `e2e-vrrp.sh` 184 von 184, `e2e.sh` 477 von 477. Dazu `tools/wifi-sign.py`
  (WLAN-Schild als A4-PDF, DT3.4). Neu: TODO 81 (A/B-Messung Fritz-Tunnel gegen Standortkopplung), 82 (Schild im
  cfm-Editor). Offen auf Hardware: TODO 67 (DR3.2.1), 81.
* **Am 2026-11-11 (nachts, unbeaufsichtigt nach vier Fragerunden):** **TODO 15** WireGuard-Standortkopplung (DR4.3:
  `wireguard.rsc` `sites`, Zone je Standort, Tunnel am VRRP-Master mit Routen über die MGMT-VIP auf den Backups,
  DNS-Weiterleitung der Domain, Modul `lib/router.site.rsc`, Schlüssel `wg.site`) mit **DynDNS-Client** (DR4.4:
  `self.ddns` dyndns2/cloud/api, Skript `cfm-ddns`, Vault `ddns.auth`). **TODO 20** Freigaben nach Domain (DR2.8:
  `"*.domain"` in `allow` → FWD-Eintrag mit `address-list`) und je Client (DR2.9: `leases.rsc` `allow`). WireGuard-Prüfung
  in `lib/mgr-checkn.rsc` ausgelagert; `/interface/wireguard` in der GC. Labor am 12.11. (neu aufgesetzt, 7.25.1):
  `e2e-vrrp.sh` 164 von 164 nach einem Fix (dst-nat VIP:Port je Standort-Tunnel), `e2e.sh` 475 von 477 (zwei veraltete
  Erwartungen, korrigiert; 14m grün). Admin-Guide 8.17/8.18, Site-Overlays beider
  Standorte vorbereitet (ohne Release). Netinstall/Branding als Plan ([NETINSTALL.md](NETINSTALL.md), DO1.8, DT3.3,
  Prototyp `tools/branding/`), Umsetzung TODO 79; DynDNS-API TODO 80.
* **Am 2026-11-08 abends (Befunde vom Backup-Manager):** Der unbeförderte Backup weist SSH der Geräte per TCP-Reset
  ab, bevor sie sich anmelden – kein `login failure` mehr während eines Ausfalls des Primary, Fehlversuche von Admins
  bleiben im Log (DS2.5.1). Nach einem Neustart lädt `cfm-mgr-boot` die Manager-Funktionen gleich (DM2.1.1). Der
  input-Block der Nicht-Router verwirft DHCP-Discover mit Quelle `0.0.0.0` still (DR2.5.1). Labor-Wackler MNDP
  nur entschärft (Senden anstoßen, 120 s – im zweiten Lauf wieder rot, offen). Neu: TODO 78 (Manager-Bibliothek beim Release aus `work/`).
* **Am 2026-11-08 (Backup-Manager am Standort, TODO 77):** Ein hAP be³ Media läuft als
  `switch,ap,manager-backup` an einem Standort: Spiegel im Takt, `cfmd-*` gesperrt. Ausfalltest mit gestopptem
  Primary bestanden, `primary/on` nach 33 min und `primary/off` nach der Rückkehr kamen am Webhook an (TEST-STATUS).
  Befund dabei: Die Geräte versuchen während des Ausfalls den Backup und scheitern an den gesperrten Usern – 65
  `login failure` (`critical`) in rund 25 min, offen zur Entscheidung. Am selben Standort als v103 die Haupt-SSID nur
  WPA3 (Steering ohne kick/drop) und als v104 eine Forward-Freigabe IoT → MQTT-Broker. TODO 77 (DM1.3): `host=`
  ohne Groß-/Kleinschreibung. Behoben: `upload-seed.sh --site` lud die Labor-Hostfiles der Vorlage mit (Nachtrag
  DT2.2). Labor 7.25.1 grün: `e2e.sh` 461, vrrp 137, mlag 72, Onboarding 14/15/18. Danach am selben Standort
  WPA3-only mit Steering nur per 802.11v getestet: reicht nicht, Schwellen wieder an (Nachtrag DW2.4, Admin-Guide
  8.16, zwei Eigenheiten).
* **Am 2026-11-07 (HA-Port-Schalter am Standort):** Framework `0ca97f7` als v102 an allen 10 Geräten `ok`. TODO 76
  (DP1.4.1) bestanden: HA schaltet den Dock-Port per `cfm_port.py`, die Meldungen kommen am Webhook an (TEST-STATUS).
  Das API-Passwort für das Gerät mit `portSwitch` kam erst mit `$cfmSecretPush` nach Ring 2: Den vom Apply
  angeforderten Push führte der Manager noch mit seiner alten Bibliothek aus. Neu: TODO 77 (Hostnamen ohne
  Groß-/Kleinschreibung).
* **Am 2026-11-06 (Abschluss der Vorbereitung, Rollout an einem Standort):** Labor 7.25.1 grün (`e2e.sh` 447,
  vrrp 137, mlag 72, Onboarding 14/15/18), Commit `673a944`. Dabei behoben: doppelte Benachrichtigungen bei zwei
  gleichzeitigen `$cfmNotifyTick` (Sperre `cfmNotBusy`, Nachtrag DU4.1, unten unter „Behobene Fehler“); der e2e-Test
  „ppskOnly im Probelauf“ wartet, bis der Agent frei ist. Neu: `upload-seed.sh` prüft vor dem Upload mit
  `rsc-check.py` und bricht bei Fehlern ab (`--no-check`, Nachtrag DT2.2) – Anlass: ein Hostfile mit Kommentar im
  Array-Literal erreichte den Manager, erst `$cfmCheck` fing es ab. Admin-Guide 8.1: Nach dem Import der neuen
  Manager-Bibliothek nicht mehr `cfm-mgr` starten (lädt die alten Skripte zurück). Hardware: Framework als v99 an
  allen 10 Geräten `ok` (v98 lief noch mit dem alten Manager-Code), Dock-Port (65b, DP1.4) als v100 an einem
  hAP be³ Media: Umschalten per Skript bestanden (Pool-Adresse in 175, Internet ja, LAN nein). Der Reset-Taster löste zunächst
  nicht aus; eingegrenzt mit Log-Befehl und Probe-Skript: `on-event` ist Code (nicht der Skriptname), und eine
  geänderte Belegung wirkt erst mit `hold-time` – Rolle entsprechend geändert (Nachtrag DP1.4, EIGENHEITEN), unten
  unter „Behobene Fehler“. Abends als v101 an allen 10 Geräten `ok`; die Rolle setzte am hAP be³ Media die eigene
  Taster-Belegung. Umschalten per Taster in beide Richtungen mit dem Admin-Laptop am Dock bestanden (65b auf
  Hardware bis auf `hw` an einem CRS und ein Release im alt-Zustand, [TEST-STATUS.md](TEST-STATUS.md)). Der Taster löst
  aber nur bei kräftigem Druck und auch dann nicht immer aus – Schalten aus Home Assistant vorgezogen (TODO 76).
* **Umgesetzt am 2026-11-05 (Vorbereitung eines Standort-Rollouts):** 7 (Nachtrag DV1.2) – der Backup-Manager
  spiegelt offene RouterOS-Aufträge samt Paketen; 64 (Nachtrag DU4.2) – ein später aufgenommenes oder
  zurückgestuftes Gerät öffnet die `ros`-Meldung wieder; 65b-Rückfall (DP1.4) – umschaltbarer Port per Skript und
  Reset- oder Mode-Taster; 75 (DU2.3.1) – `$cfmSniff mirror=<Port>` spiegelt gebrückten Verkehr zur CPU. Labor: `e2e.sh`;
  Hardware offen.
* **Umgesetzt am 2026-11-02:** 73 (DG4.6) – Feature-Module: Code einzelner Features (DNS,
  WireGuard, Bandbreitenlimit, Bonds/MLAG, isolierte VLANs, SNMP, Admin-SSH-Keys) und die Skripte des CAPsMAN in
  eigenen Dateien, nur bei Nutzung geladen; `upload-seed.sh` lädt nur, was die Site nutzt. Labor 7.25 grün
  (`e2e.sh` 410, vrrp 137, mlag 72, onboard 14); Hardware an einem Standort ohne DNS-Selbstbedienung ok, offen nur
  noch `cfm-dnsreq` auf einem Router mit `dns.rsc`.
* **Neu am 2026-11-02 (Abgleich mit den Plänen beider Standorte):** Backup-Manager unter „Offen auf Hardware“
  ([TEST-STATUS.md](TEST-STATUS.md#offen-auf-hardware)) (Test an einem Standort geplant 2026-11-07/08), 72 (Band je AP abschalten, Antennengewinn –
  nur bei Außenantenne).
* **Erledigt am 2026-11-01 (Hardware, ein Standort):** Syslog aller Geräte an Graylog 7.0, LibreNMS liest
  ihn über die Graylog-API je Gerät, DNS-Abfrage-Log (68) in eigenem Stream mit einer Woche Aufbewahrung –
  Admin-Guide 8.15, kein Code. Damit erledigt: offener Syslog-Punkt von 54/DU4.3 (Schwere richtig: warning 4,
  info 6, error 3) und der Syslog-Weg von 68; 22 (Disk-Logging) bleibt unnötig – der Grund eines
  fehlgeschlagenen Applys stand vor dem Rollback-Neustart in Graylog. Neu: 70 (Umlaute im Syslog), 71
  (Dateiinhalte im Syslog) – *beide am selben Tag umgesetzt (DU3.4):* Release-Archiv per `/file/copy`, Manager-Rekey
  ohne privaten Schlüssel als Dateiinhalt, Log-Meldungen in ASCII mit `rsc-check`-Regel `log-ascii`. Labor 7.25: `e2e.sh` 405, grün. Hardware
  2026-11-02 (v95/v96): Release-Syslog des Managers ~1250 → ~100 Zeilen.
* **Umgesetzt am 2026-10-31:** 67 (DR3.2) – `"asymRouting"="internet"` am WAN-VLAN: VIP als Gateway, obwohl der
  Internet-Router im selben Netz steht (`notrack` für Verkehr ins Internet). Labor 7.25: `e2e-vrrp.sh` 137,
  `e2e.sh` 374, grün. Offen auf Hardware (TODO 67).
* **Umgesetzt am 2026-10-31:** 68 (DN3.1) – DNS der Router aus `dns.rsc` (Upstream, Adlisten, Ausnahmen,
  Weiterleitung, Abfrage-Log) und 69 (DN3.2) – DNS-Selbstbedienung mit Lesezeichen cfm-DNS. Labor 7.25: `e2e.sh`
  402, `e2e-vrrp.sh` 137, grün. Hardware an einem Standort (vier Router, VRRP): DN3.1 v90, DN3.2 v91 – Freischaltung
  aus dem Client-VLAN binnen 3 s, dauerhaft machen und löschen als Admin ok. ~~Offen: Syslog-Weg des Abfrage-Logs (68).~~ Erledigt 2026-11-01 (Graylog, 8.15).
* **Erledigt am 2026-10-29:** die drei „Bekannten Fehler“ vom 2026-10-28 – Dateien beim Abholen überschreiben statt
  löschen, `force` löscht `bad`, neue Master-SSID: Nachfassen nach dem Push (DW1.11, Secret-Push sofort, erzwungener
  Apply für die eigenen Radios) – und 54 (DU4.3, SNMPv3 für LibreNMS, Syslog im RFC-Format); leeres `syslog` räumt Aktion und Einträge weg (beide Standorte schickten an ihren Manager, der keinen Syslog annimmt). Labor 7.25: `e2e.sh` 373 grün.
  Offen auf Hardware: eigene Radios nach dem Einschalten per Secret-Push; ~~Syslog an LibreNMS~~ (über Graylog
  bestanden 2026-11-01); SNMP gegen LibreNMS bestanden 2026-10-30.
* **Umgesetzt am 2026-10-28:** 66 (DR2.7) – Bandbreitenlimit je VLAN (`limit` gesamt, `limitClient` je Client, PCQ),
  Fasttrack-Ausnahme je Netz; Queue-Typen ohne `comment` über `cfmByName`. Labor 7.25: Limit und PCQ gemessen
  (unter der 1-Mbit/s-Grenze der CHR), `e2e.sh` 359, grün. Offen auf Hardware: Umgeht Fasttrack ohne die
  Ausnahme wirklich die Queue (CHR hat keinen Fast Path), Last der CPU auf der CRS418.
* **Am 2026-10-28/29 an einem Standort (Hardware, v31/v32):** DR2.7 ausgerollt und mit einem Gast-WLAN bestätigt
  (Limit greift in beiden Richtungen, keine Gast-Verbindung im Fasttrack); dazu drei neue „Bekannte Fehler“ – Datei
  beim Abholen gelöscht und gleichnamig neu geladen (Apply des Managers scheiterte, Rollback mit Neustart), `force`
  löscht `bad` nicht, neue SSIDs schalten den CAPsMAN bis zum Secret-Push aus.
* **Erledigt am 2026-10-27 (vor dem Update eines Standorts):** 65a (DW2.6, Client-VLAN je MAC über `"wifi"="yes"` an
  der Lease; Hardware-Test der Weitergabe an die CAPs offen), drei „Bekannte Fehler“ – Audit-Purge mit
  verschwundenen Folgeobjekten, Labor-Wackler MNDP (14) und `Rekey SFTP cm2` (14g). Labor 7.25: `e2e.sh` 347, grün.
* **Erledigt am 2026-10-27 vormittags:** 64 (DU4.2) – `ros` als Zustand mit „erledigt“-Meldung (`off`, sobald alle
  Geräte aktuell sind oder die Version überholt ist), Felder `key`/`ver` an den Meldungen. Labor 7.25: `e2e.sh` 354, grün.
* **Umgesetzt am 2026-10-26:** 58 (Teil „Neuprovisionieren mit festen Interfaces“, DW4.3) – der Apply warnt bei
  CAP-Radios, deren feste Interfaces nicht mehr zu den Regeln passen, `cfm-reprov` provisioniert sie
  nacheinander und setzt den Schaltzustand durch. Labor 7.25: `e2e.sh` 341, grün. **Neu:** 64 („Erledigt“-Meldung
  für `ros`), 65 (Fremdgerät per MAC ins Gäste-VLAN: (a) WLAN-Access-List, (b) Kabel wartet auf 802.1X).
* **Neu am 2026-10-23:** 62 (Mitschnitt der 802.11v-Vorschläge per Sniffer: schickt RouterOS sie einem
  Client mit FT, und wie antwortet er?).
* **Umgesetzt am 2026-10-23:** 61 (DW2.5) – Trennschwelle je Band (`drop`/`join`/`hold` im steer-Eintrag),
  trennt anders als der Steering-Kick auch Clients mit FT; an einem Standort von Hand erprobt und am
  2026-10-24 dort eingeschaltet (6 GHz).
* **Umgesetzt am 2026-10-23:** 63 (DN2.2) – NTP-Umleitung je VLAN (`"ntp"="redirect"`), für Geräte mit
  fest eingebautem NTP-Server; im Labor geprüft, am 2026-10-24 an einem Standort ausgerollt.
* **Erledigt am 2026-10-22 (Update auf `main` an einem Standort + eigene Radios der CRS418):** 24 (eigene Radios
  des CAPsMAN, DW1.7) – Client-Test und FT-Roaming zu den CAPs bestanden, dabei auch das Neustart-Verhalten
  geklärt (RouterOS provisioniert die eigenen Radios dabei selbst, ohne den cfm-Agent).
* **Erledigt am 2026-10-22:** 52 (DT3.2) – ein festes Lade-Lesezeichen „cfm“ startet cfm-Editor und
  cfm-Monitor in der Fassung vom Gerät; neue Fassungen kommen mit dem Framework-Update, das Lesezeichen bleibt.
* **Erledigt am 2026-10-20:** „Bekannter Fehler“ SSID-Schalten (DW4.1) – die Schalt-Skripte führen die
  Signatur des Regelblocks und den Merker der eigenen Radios nach, der nächste Apply baut nichts mehr neu
  auf; passen die Regeln nicht zum Schaltzustand, startet der Apply das Schalt-Skript; `e2e.sh` 323, grün.
* **Code-Review am 2026-10-20 (gesamtes Framework, Doku gegen den Code abgeglichen):** behoben – Betas
  holen Agent und `tools/upgrade-mirror.py` über den Kanal `development` (bisher `testing`, dort liegen nur
  RCs: eine Beta per `via=internet` scheiterte, DV1.5), „Bekannter Fehler“ Adresse im Onboarding-VLAN auf einem
  Manager mit Rolle `router` (siehe unten), Abschlussmeldung von `upload-seed.sh` (riet nach jedem
  Framework-Upload zum Manager-Bootstrap), `wg-client-setup.sh connect` verlangte unnötig `wg`; entfernt – toter Code (`cfmLibVer`, ungenutzte Locals und
  Deklarationen, doppelte PEM-Umwandlung in `mgr-enroll`, Altlast `cfm-takeover` von vor DW1.5); Doku –
  Befehlsreferenz, Dateiübersicht, NTP der Router, Update-Kanäle, Beispiele, fehlende Zeile DG4.1. Neu offen:
  59 (NTP der Router), 60 (`rsc-check.py` auf ein Overlay mit Exporten). Labor 7.24.5: `e2e.sh` 323,
  `e2e-vrrp.sh` 118, Onboarding 14/15/18, `e2e-mlag.sh` 72, alles grün.
* **Erledigt am 2026-10-20 abends (Folgearbeiten zum Review, Auswahl des Nutzers):** 56 (vorhandene
  VLAN-Interfaces übernehmen, DP1.3), 57 (`wg-client-setup.sh genkey` mit OpenSSL), 59 (NTP der Router,
  DN2.1), 60 (`rsc-check.py` auf Overlays), „Bekannter Fehler“ `$cfmStatus` (holt veraltete Stände selbst ab,
  DU1.5); Manager-Module aufgeteilt (`mgr-vault.rsc` aus `mgr-core`, `mgr-scan.rsc` aus `mgr-net`, beide
  vorher 47 KB nahe der 60-KB-Grenze, DM1.1); Bootstrap des Managers stellt das RAM-Log schon vor dem ersten
  Release um (DU3.2). Labor 7.24.5: `e2e.sh` 328, `e2e-vrrp.sh` 120, Onboarding 14/15/18, `e2e-mlag.sh` 72,
  alles grün.
* **Umgesetzt am 2026-10-20 (58a, DW4.2), Test auf Hardware beim nächsten Gast-Schalten:** Gast-Schalter
  ohne Unterbrechung der übrigen SSIDs – feste WLAN-Interfaces (`create-enabled`), die Schalt-Skripte
  schalten nur die Interfaces der SSID; `tools/home-assistant/cfm_ssid.py` liest den Zustand an den
  Interfaces (die Kopie in Home Assistant erneuern). Labor 7.24.5: `e2e.sh` 325, grün. Seit 2026-10-21 an
  einem Standort in Betrieb (CAPsMAN mit eigenen Radios, vier APs; Plan danach leer), das erste Schalten steht aus.
* **Erledigt am 2026-10-19:** zwei „Bekannte Fehler“ – Umbenennen einer festen Lease (übernommenes Objekt
  wird nicht mehr zugleich als verwaist entfernt) und Steering `kick` über 59 s (`$cfmSame` vergleicht Dauern
  als Zeit); `e2e.sh` 317, `e2e-vrrp.sh` 118, alles grün.
* **Erledigt am 2026-10-18 (Ausfalltests und LAN-DHCP am selben Standort):** DR1.5 (ein startender
  VRRP-Backup ist kurz selbst Master – DHCP/WireGuard folgen dem Master erst nach 5 s), DR3.1 (DNS/DHCP/NTP
  der Router auch aus dem LAN, wenn es zugleich ihr WAN ist; danach LAN-DHCP mit `dhcpGw` am Standort in
  Betrieb). Neu unter „Bekannte Fehler“: Umbenennen einer festen Lease löscht sie beim ersten Apply (behoben
  2026-10-19); Fehler im Werks-Skript des hAP be³ Media beim Start.
* **Erledigt am 2026-10-17 (Router-Umzug eines Standorts):** DR2.6 (`mgmtExtra` hinter cfm-Routern bis ins
  MGMT-VLAN), DR4.2 (WireGuard-Fernzugang mit VRRP: gemeinsamer Schlüssel, Endpoint VIP, Route für Geräte
  mit eigenem Ausgang). **Neu, offen:** 56 (vorhandene VLAN-Interfaces übernehmen), 57
  (`wg-client-setup.sh` ohne `wireguard-tools`), 58 (Gast-Schalter ohne Unterbrechung der übrigen SSIDs)
  und vier kleine Befunde unter „Bekannte Fehler“.
* **Erledigt am 2026-10-16:** 53 (DU1.4): Gerätesuche `$cfmFind` live am Manager, Lesezeichen cfm-WLAN heißt
  „cfm-Monitor“ mit Reiter Suche. ~~**Entschieden, offen:** 54 (LibreNMS: SNMPv3 + Syslog)~~ – umgesetzt 2026-10-29 (DU4.3). **Idee:** 55 (Netbox:
  Export oder als Quelle).
* **Erledigt am 2026-10-16:** 51 (DW3.5): andere Funknetze im 2,4-GHz-Band (`wifi.rsc` → `others`) in
  den Kosten von `$cfmWifiScan`, Kanalvorschlag für neue Zigbee-/Thread-Netze, Kanalsatz 1/5/9; offen
  bleibt nur, Energie-Messungen der Koordinatoren einzubeziehen.
* **Erledigt am 2026-10-13 nachmittags:** RAM-Log ohne `system,info` (DU3.2): Nach einem Framework-Update
  bestand der Puffer des Managers zur Hälfte aus Skript-Quelltext (RouterOS loggt Konfig-Änderungen samt
  Wert); Schlüssel `logMemory` in `global.rsc`.
  Dazu `tools/upgrade-mirror.py`: Zwei gleichzeitige Anfragen nach einer noch nicht zwischengespeicherten
  Datei schrieben dieselbe `.part`-Datei, die zweite brach ab (Labor mit leerem Zwischenspeicher, das
  eingebaute Update scheiterte); jetzt lädt eine Sperre jede Datei nur einmal.
* **Erledigt am 2026-10-13:** 50 (DR2.5): MNDP mit Quelle `0.0.0.0` verwirft der input-Block still (an
  der Quelle nicht ohne Verlust abstellbar, siehe DR2.5); ein Gerät mit eigener Adresse in einem
  Client-VLAN verwirft dort still (Site-Regel in der `post.rsc`).
* **Erledigt am 2026-10-12 abends:** Lesezeichen „cfm-WLAN“ (DU2.2): Clients je AP live und Roaming als
  Zeitleiste, für Standorte ohne Home Assistant. Getestet gegen eine Attrappe der REST-API; offen ist
  der Test mit echten Clients (inzwischen bestanden, [TEST-STATUS.md](TEST-STATUS.md#bestanden)).
* **Erledigt am 2026-10-12 (sechste Remote-Runde):** 10 (Bonds im Hostfile, DP2.1; MLAG-Paare in
  `mlag.rsc`, DP2.2), 20 bis auf den Proxy (isolierte VLANs über APs und Switches hinweg, Freigaben mit
  Ports je Eintrag, DP3.1). Review von DG2.5, DS1.5, DT2.2 und DT3.1 vor dem nächsten Framework-Update einer Site: Die Sperre `cfmApplyBusy` wirkte nur
  in eine Richtung – jetzt wartet auch ein Apply, der während `$cfmCheck`/`$cfmShow` startet
  (`cfmMgrData`, `e2e.sh` 14j; im Labor nicht nachgestellt, das Fenster ist klein). RouterOS 7.25rc1:
  Globals über die API geprüft (48), 7.26beta1: `e2e.sh` grün, Changelog gesichtet (49). Labor: `lab.sh`
  mit freier Topologie (`LABLINKS`) und Kartentyp (`LABNIC`), neuer Test `e2e-mlag.sh`; 7.24.5 und
  7.25rc1: `e2e.sh` 294, `e2e-mlag.sh` alles grün. Bei der Durchsicht der Doku gefunden und behoben:
  `$cfmDiff` kannte `mlag.rsc` nicht als gemeinsame Datendatei.
* ~~**Einmalig beim nächsten Framework-Update jeder bestehenden Installation:** 47~~ – an beiden Standorten
  erledigt (2026-10-11/14); bleibt als Anleitung für Installationen von vor DG4.3.
* **Erledigt am 2026-10-11/13 (fünfte Remote-Runde):** Manifest-Regeln je Version aus dem Archiv (DG2.5,
  schließt die Lücke von TODO 47 bei `$cfmPromote`), RouterOS 7.25: Host-Key-Prüfung des SSH-Clients aus
  (DS1.5) und Versionsmeldung mit Kanal (sonst IP-Adresse beim Manager), Site-Daten führt der Manager
  (DT2.2: `upload-seed.sh` ohne `--site` nur Framework-Code, `tools/pull-site.sh`), Editor als WebFig-
  Lesezeichen über die REST-API (DT3.1, `tools/editor/`), Regel `json-typ` in `tools/rsc-check.py`,
  `$cfmPlan from=<verzeichnis> role=<rollen>` (Probelauf eines Umbaus, z.B. des Router-Umzugs). Labor
  7.24.5: `e2e.sh` 292, Onboarding 14/15/18, `e2e-vrrp.sh` 79, alles grün (auch 7.25rc1: e2e 292, Onboarding 14/15/18, VRRP 79); Übergang vom Stand vor DG4.3
  durchgespielt (TODO 47). Labor auf 7.25rc1 siehe 48. Beim Probelauf des Router-Umzugs gefunden und
  behoben: Probelauf der Rolle `router` brach vor dem ersten VRRP ab; im Labor unter Last gefunden und
  behoben: Wettlauf zwischen Apply des Managers und `$cfmLoadData` (Sperre `cfmApplyBusy`).
* **Erledigt am 2026-10-11:** WLAN-Teil der Gerätebibliothek ausgelagert (`lib/lib-wifi.rsc`, DG4.3;
  `lib.rsc` 46 → 23 KB), Apply lädt nur geänderte Dateien (DG4.4; Labor: Reapply 1 s statt 16 s auf
  einem Switch, 48 s auf dem Manager). Beim Sichten gefunden und behoben: Der Agent merkte sich die
  geflashte RouterBOARD-Firmware so, dass `:deserialize` sie zur IP-Adresse machte – der Schutz gegen
  wiederholtes Flashen und Neustarten griff nie (DV1.6).
* **Erledigt am 2026-10-08:** 2 (Benachrichtigungen per HTTP-POST, DU4.1), 8 Rest (SFTP-/Host-Schlüssel
  rotieren, Manager zweiphasig, DS2.5); beim Sichten gefunden und behoben: Der Backup-Manager hatte
  keine Geräte-User `cfmd-<name>`, Geräte konnten auch nach der Beförderung nicht von ihm ziehen
  (DS2.5: gesperrt bereit, `$cfmPromoteManager` schaltet frei; Labor: `e2e.sh` 14g). Dazu `level`/`device`/`message` für einfache Webhook-Empfänger und der Hinweis auf neue
  RouterOS-Versionen (`ros`). Seit 2026-10-11 meldet auch der Backup-Manager, wenn der Primary per
  SFTP weg ist oder sein Tick steht.
* **Erledigt am 2026-10-04:** 19 (Admin-SSH-Keys je Person, DS3.3), 46 (`$cfmWifiScan` mit den eigenen
  Radios des CAPsMAN), 40 (`slaves-static` nur bei Bedarf), 23 (Warnung bei `wifi-qcom-ac`; die
  Unterstützung selbst bleibt offen), `$cfmStatus` blendet eine veraltete `bad`-Version aus. Im Labor
  gefunden: `/file/get` meldet gelöschte Dateien u.U. dauerhaft als Eintrag ohne Namen – die
  Existenzprüfungen verlangen jetzt einen Namen (DG4.2).
* **Erledigt am 2026-10-02/03:** 11 (feste Leases und DNS-Namen, DN1.1), 12 (`$cfmShow`/`$cfmDiff`,
  DU1.2), 41 (`$cfmWifiScan` über den CAPsMAN, auf Hardware gelaufen, DW3.3), 38 (Update bei 16 MB
  Flash über das eingebaute Update, Spiegel `tools/upgrade-mirror.py`, DV1.5); dazu schaltbare SSIDs
  für Home Assistant (DW4.1, neu auf Wunsch).
* **Erledigt am 2026-10-01:** 21 (Dateizugriff über den Namen, DG4.1), 36 (Labortest), 44 (Rest,
  DM3.2), „Manager-Ticks starten gleichzeitig“ (DM2.2); Labortest des Watchdog-Rollbacks (`e2e.sh`
  Schritt 14d) und Probe des Router-Umzugs mit drei VRRP-Routern (`e2e-vrrp.sh`). Am 2026-09-30:
  28, 29, 30, 31, 35, 37, 38 (Vorab-Prüfung).

### Chronik aus TODO.md (bis 2026-12-25)

Die frühere Übersicht der offenen Punkte, hierher verschoben, als TODO.md auf das Offene gekürzt wurde.

* **Release 0.9.1 (2026-12-21):** GitHub-Pre-Release `v0.9.1` (Notes [release-notes/0.9.1_de.md](../release-notes/0.9.1_de.md)),
  `v0.9.1-dev` in `main` zurückgeführt. Auf Hardware bestanden: 109, 110, 111, 116, 117, 124, DG4.4.1; weiter offen
  in TEST-STATUS „Offen auf Hardware“ und den Notes unter „Ungeprüft auf Hardware“.
* **Release 0.9.2 (2026-12-24):** GitHub-Pre-Release `v0.9.2` (Notes [release-notes/0.9.2_de.md](../release-notes/0.9.2_de.md)),
  Tag in `main` (1.0) gemergt. Erledigt damit 37, 51, 69, 112, 118, 128, 129; auf Hardware auch 58. Nachtrag auf
  Hardware: 69 mit nur einem Router am ersten Standort. Bekannt offen: Downgrade-Sperre von 7.26 (49), `cfm-APL078`
  im Labor nicht prüfbar (129).
* **Neu 2026-11-11, Labor grün (12.11.):** Standortkopplung (15, DR4.3) mit DynDNS (DR4.4) und Freigaben nach Domain
  bzw. je Client (20, DR2.8/DR2.9) sind umgesetzt und im Labor bestanden (`e2e-vrrp.sh` 164, `e2e.sh` 477). Nächster
  Schritt: Rollout an beiden Standorten (Site-Overlays vorbereitet, Reihenfolge Admin-Guide 10.5), Hardware-Test (80).
  Netinstall/Branding: Plan in [NETINSTALL.md](NETINSTALL.md), Umsetzung 79.
  *Nachtrag 2026-11-12:* Der LAN-LAN-Tunnel der Fritz!Boxen bleibt vorerst (DR3.2.1: `asymRouting` mit Netzen, damit
  Hosts mit Gateway VIP darüber erreichbar sind; DR4.3.1: Standort ohne `pubkey` nur vorbereitet). Reihenfolge des
  Nutzers: erst die offenen Tests an Standort B (74, *erledigt 2026-11-28*), dann cfm-Tunnel vorbereiten, A/B-Messung
  gegen den Fritz-Tunnel (81).
* **Neu 2026-11-16 (Hardware), abends umgesetzt (unbeaufsichtigt, Labor):** Fallback weiterer SSIDs über eigene lokale
  virtuelle APs und das Skript `cfm-fallback`, `slaves-static` entfällt samt Resten (84, 85 → DW1.12); `txPower`, Pool
  je AP und Band aus (72 → DW3.7); 5-GHz-Pool der Vorlage mit DFS (87 → DW3.6); Hinweis in `upload-seed.sh` (86).
  *Hardware 2026-11-18 (v40) bestanden* bis auf die Isolation nach dem Wiederverbinden (→ 94); offen aus DW3.7 der
  Pegeltest von `txPower` am CAP ([TEST-STATUS.md](TEST-STATUS.md#offen-auf-hardware)).
* **Neu 2026-11-24:** 55 (NetBox) entschieden als Variante C: in NetBox planen (Geräte, Kabel, Ports mit
  cfm-Profil als Custom Field, VLANs, Prefixe, alle IPs), Abgleich gegen Soll und Ist nur auf Wunsch, aus NetBox
  per Custom Script auslösbar, das im NetBox-Container läuft; Tunnel als NetBox-Objekte; einmaliger Start-Import;
  NetBox schreibt nicht in die Site-Daten (DT2.2). *Baustein 1 umgesetzt (DT2.3, Labor 562/563):* `$cfmNetbox` (Soll als JSON),
  Ethernet-Ports im Agent-Status, `tools/netbox-compare.py` (Admin-Guide 11.7). *Baustein 2 vorbereitet (25.11.):*
  `tools/netbox-import.py`. *2026-11-28:* Start-Import und Abgleich am zweiten Standort gegen die echte NetBox (DT2.6,
  DT2.7, siehe 55).
* **Neu 2026-11-25, erledigt 2026-11-26 (Nachtschicht):** 99 (Flottenzustand für Home Assistant, DU4.5), 100 (von
  BPDU-Guard gesperrte Ports melden, DU4.4) und 101 (Onboarding prüft `device-mode`, DO1.9), dazu 98 (DR1.6); Hardware
  offen ([TEST-STATUS.md](TEST-STATUS.md#offen-auf-hardware)).
* **Neu 2026-12-15 (Review für 1.0, Nutzer: offensichtliche Fixes direkt, Rest nach Rückfrage):** *umgesetzt auf
  main:* `cfm-lease.sh` ohne Passwort in der Prozessliste, `cfm-lease` mit zwei Aufrufen zugleich (auch 0.9.1,
  Werkzeuge), Watchdog neben einem laufenden Apply (DG2.3.1), Merker zwischen Apply und Manager-Befehlen (setzen, dann
  prüfen), Bootstrap mit `flash/` als Disk, Übergänge vor 0.9.0 und von 0.9.0 → 0.9.1 entfernt (1.0 setzt 0.9.1
  voraus). Labor offen. Größere Themen für Folgesitzungen: 126 (SSH-Host-Keys statt Prüfung aus, *erledigt 2026-12-17 als Schalter
  `sshHostKeys`, DS1.5.1*), 127 (Home Assistant über
  api-ssl, *erledigt 2026-12-17, DU2.1.1, siehe [DONE.md](DONE.md#erledigte-punkte)*); 125 (Kern-Dateien schlanker) *am selben Tag anders gelöst: Kommentare gehen nicht mehr auf die Geräte
  (DG1.9), siehe [DONE.md](DONE.md#erledigte-punkte)*.
* **Neu 2026-12-09 (Nutzer, Plan 1.0): 123 – Kompaktheit auf kleinen Geräten (hEX, CRS328):** `tools/footprint.py`
  rechnet die cfm-Dateien je Gerät nach (Grenze von `/file get`, Budget), der Agent misst je Apply Dauer, RAM und
  Größe, `$cfmPerf` zeigt sie. Offen: Labor (`e2e.sh`) und Messung auf hEX und CRS328, danach Budget festlegen.
* **Neu 2026-12-10 (Nutzer, Befund zwischen den Standorten): 122 – DNS zum anderen Standort über das VPN des
  Internet-Routers**, *umgesetzt am selben Tag (DR4.3.2, `sites` → `"via"="wan"`, Labor `e2e-vrrp.sh` 221/221), Overlays
  beider Standorte vorbereitet (ohne Release), Hardware offen, siehe [DONE.md](DONE.md#erledigte-punkte)*.
* **Neu 2026-12-08 (Nutzer, nach 0.9.1): 119 – Labor-Skripte zweisprachig** (bekannter Fehler 0.9.1), *erledigt
  2026-12-17 anders: nur englisch (Nutzer), siehe [DONE.md](DONE.md#erledigte-punkte)*.
* **Neu 2026-12-07 (Hardware, Prüfliste 0.9.0 abends): 118 – zwei Befunde zur Entscheidung:** doppelte Geräte in
  Home Assistant mit Namen `cfm:dns:<host>` und Antworten an den anderen Standort per ICMP-Redirect am Router vorbei.
  *Redirect 2026-12-08 entschieden (so lassen, DR3.2/8.13); HA: wohl ein Gerät mit zwei MACs, Prüfung beim Nutzer.*
* **Neu 2026-12-07 (Nutzer, für 0.9.1): 117 – eigene DNS-Einträge (A, AAAA, CNAME) zentral in `dns.rsc`**, *umgesetzt
  2026-12-07 (DN3.3), Labor bestanden (Bestätigungslauf 8.12.), Hardware bestanden 21.12. (0.9.1), siehe
  [DONE.md](DONE.md#erledigte-punkte)*
* **Neu 2026-12-06 (Nutzer, für 0.9.1): 116 – cfm-Editor zeigt nach abgelaufener Anmeldung leere Dateien ohne
  Hinweis** (am ersten Standort als 110 notiert, Nummer schon vergeben; bekannter Fehler 0.9.0), *erledigt
  2026-12-07 (Branch `dev-0.9.1`, Browser-Test `cfm-editor-browser-test.py`), Hardware bestanden 16.12. (0.9.1), siehe
  [DONE.md](DONE.md#erledigte-punkte)*.
* **Neu 2026-12-07 (Hardware, Prüfliste 0.9.0): 115 – sechs Fehler aus der Prüfung**, *behoben in der Nachtschicht
  (Branch `dev-0.9.1`, siehe [DONE.md](DONE.md#erledigte-punkte))*: Lease an andere MAC, Zielport beim Onboarding,
  Umlaute im Log, Ablage auf `flash/` als Disk, SNMP SHA256 vor 7.25, Uhr in der Probe. Hardware offen.
* **Neu 2026-12-06 (Nutzer): 113 – Konfigurations-Wizard für neue Standorte**, *umgesetzt am selben Abend (Branch
  `dev-0.9.1`, Labor `e2e-wizard.sh` 24/24, siehe [DONE.md](DONE.md#erledigte-punkte))*; offen bleibt **114 –
  Onboarding-Warteschlange am Manager** (*umgesetzt 2026-12-09, DO2.4, Labor 52/52*). Nächster Schritt für
  113: ein echter Standort mit dem Wizard.
* **Neu 2026-12-06 (Nutzer): 112 – NetBox-Import legt Kabel zu Geräten außerhalb von cfm an**, wenn der
  LLDP/MNDP-Nachbar eindeutig zu einem Gerät und Interface in NetBox passt; Abgleich erkennt den Alternativ-Modus
  eines umschaltbaren Ports. *Einfache Teile im Abgleich umgesetzt 2026-12-08 (0.9.1), Import für 0.9.2.*
* **Neu 2026-12-06 (Hardware, Prüfliste 0.9.0 am ersten Standort): 111 – Kleinigkeiten in den Ausgaben**
  (`$cfmStatus`, `$cfmPlan`, `$cfmChannels`, Log von `cfm-drop6`); Nutzer: im Anschluss an 0.9.0 in 0.9.1 beheben.
  *Erledigt 2026-12-08 (DR2.5.2), Hardware bestanden 17.12. (0.9.1), siehe [DONE.md](DONE.md#erledigte-punkte).*
* **Neu 2026-12-06 (Labor, Nachtschicht 0.9.1): 110 – nach einem kurzen Master-Ausflug (DR1.5) bleiben DHCP und
  WireGuard auf dem Backup an** (einmal in vier VRRP-Läufen, Router-Code wie 0.9.0). *Erledigt 2026-12-08 (DR1.5.1):* `on-backup` nach 7 s noch einmal;
  Hardware bestanden 17.12. (0.9.1), siehe [DONE.md](DONE.md#erledigte-punkte).
* *Erledigt 2026-12-06 (Nachtschicht, Branch `dev-0.9.1`):* 109 (DP1.5), Hardware bestanden 21.12. (0.9.1), siehe [DONE.md](DONE.md#erledigte-punkte).
* **Neu 2026-12-05 (Hardware): 109 – Switch-Chip übernimmt einen Profilwechsel erst nach Aus/Ein des Bridge-Ports**
  (hAP be³ Media, 7.25.2).
* **Neu 2026-12-03 (Nutzer): 108 – Doku und Framework zweisprachig bis `1.0.0` (DG1.7).**
* **Neu 2026-12-01 (Nutzer): 106 – erstes Release des Frameworks, geplant fürs Wochenende 5./6.12.** *Erledigt
  2026-12-08: 0.9.0 als GitHub-Pre-Release, siehe [DONE.md](DONE.md#erledigte-punkte); Ablauf künftiger Releases:
  [RELEASE.md](RELEASE.md).*
* **Neu 2026-12-01 (Hardware, erster Standort, 7.25.2):** 104 (`$cfmWifiScan` wartet die CAC nicht ab; *umgesetzt
  1./2.12., DW3.9.3*) und 105
  (Tabellenköpfe: fett, Einheiten; *erledigt 1./2.12., DU1.6*); 95 auf Hardware bestanden, 96 für 5 GHz bestanden (6 GHz offen); MLO-Schutz ohne
  MLO und das Gast-Limit je Client bestanden (TEST-STATUS). Der erste Standort braucht für 103 keinen Umstieg.
* **2026-11-30 (Tag):** `$cfmPlan` von `mgr-check.rsc` nach `mgr-show.rsc` (73), die Übergangsprüfungen zu
  `authorized_keys` (DS3.3) und `skipDfs` (DW3.10) entfernt; Labor `e2e.sh` 608/608 mit 7.25.1 und 7.25.2.
* **Neu/erledigt 2026-11-30 (Nachtschicht):** MLO-Schutz für die eigenen Radios des CAPsMAN (48, DW2.3.2); 103
  umgesetzt (DM1.3.1, `tools/lower-names.sh`, Umstieg je Standort offen); 102 Rest teilweise (DN1.3.1: Sweep
  gelöschter Gäste, REST-Passwort aus dem Vault); 55: `--ist` als Job in NetBox (DT2.8, Custom Script *cfm-Ist*).
* **Neu 2026-11-28:** 103 (Dateinamen der Geräte klein schreiben, Nachtrag zu DM1.3; vor dem Bau Übergang klären);
  97 und 74 erledigt (Hardware, zweiter Standort); Fehler „PPSK-Passphrase vor dem Release“ am selben Tag behoben
  (Labor; DONE, Behobene Fehler); 55: NetBox-Start-Import am zweiten Standort (DT2.6 VRF, DT2.7).
* **Neu 2026-11-26:** 102 (neue Systeme von außen als Lease eintragen) *umgesetzt am selben Tag (DN1.3, Admin-Guide
  8.22, Labor `e2e.sh` 14p)*: Skript `cfm-lease` am Primary (SSH/REST), `tools/cfm-lease.sh`, Proxmox per Timer und Hook
  der Community Scripts (`tools/pve/`). Rest siehe 102.
* **Neu 2026-11-22 (Nachtschicht):** 6 erledigt (Plan-Bericht über 60 KB, DONE); 62 vorbereitet (`tools/wlan-btm.py`,
  Hardware-Test mit 97); Konzept 802.1X/RADIUS für 65b in [RADIUS.md](RADIUS.md) (Fragen an den Nutzer offen).
* **Neu 2026-11-18 (Hardware, Rollout DW1.12):**
  * **94 – Gast-Isolation nach dem Wiederverbinden und im Fallback** (DW1.12.2): *erledigt, Hardware bestanden
    2026-11-23 (v42)*, siehe [DONE.md](DONE.md#erledigte-punkte).
  * **95 – Kanalvorschlag 5 GHz auf Hardware korrigiert** (*umgesetzt 19.11. nachts, DW3.9.1, Labor; nur
    Framework-Upload, kein Release*): `cfmScanBlk` versteht `5500/ax/Ceee/D` und `/I`; Kanal und Sendeleistung
    werden vor dem Scan gelesen; `$cfmCheck` warnt nicht mehr bei `radios`/`txPower` für den Manager als CAPsMAN
    (cm1). Hardware: nächster `$cfmWifiScan band=5` am Standort („Aktuell“ mit 80 MHz, keine Rollen-Warnung zu cm1);
    6 GHz erstmals an einem Standort mit 6-GHz-Radios. *Hardware 19.11. (5 CAPs, hAP be³ als CAPsMAN, 7.25.1):
    „Aktuell“ mit Breite und `/D`/`/I` richtig, keine Rollen-Warnung; Leistung nicht bestanden → 96.*
* **Neu 2026-11-19 (Hardware, zweiter Standort), in der Nacht umgesetzt (unbeaufsichtigt, Labor):**
  * **96 – `$cfmWifiScan`: Leistung, Suche, 6 GHz** (*umgesetzt 20.11., DW3.9.2, Labor; Hardware offen*):
    1. *Leistung als EIRP:* `monitor` meldet `tx-power` am Anschluss, RouterOS zieht `min-antenna-gain` ab (hAP ax³ 8 dBm
       auf 5745 = 14 EIRP). Der Scan liest den Gewinn mit (`g`), rechnet EIRP und sagt in „Leistung vor dem Scan“, was
       er annimmt; an der Grenze gemessen = „Reserve bis 30 angenommen“, zählt nur 1 je dB (schwächere Radios per `txPower`).
       `$cfmChannels` mit Spalte `DBM`.
    2. *Suche:* Start beim laufenden Plan, beste K je AP aus verschiedenen Blöcken, Paar-Tausch.
    3. *6 GHz/freies Spektrum:* Vorschlag auch ohne gemessene Netze, APs ohne Radio im Band übersprungen.
    4. *Radar beobachten:* erster DFS-Pin auf Hardware (5500/80, CAC ohne Logzeile) – beim ersten Treffer Meldung und
       Verhalten in ROUTEROS-QUIRKS festhalten.
    5. *`minSignal`:* wirkt nur auf Bändern ohne `drop` – Admin-Guide, Vorlage und `$cfmCheck`-Hinweis.
    Dazu (Nutzer): **MLO je SSID** (DW2.3.1, Hardware-Test ohne/mit MLO → 48), **`wifiDebug`** statt Handeintrag
    (DU3.5), **Editor** „Kanäle“/„WLAN-Scan“ mit Übernehmen (DT3.5), Admin-Guide **9.2 WLAN-Kanäle planen**.
    Hardware: `$cfmWifiScan band=5` am Standort (Leistungszeile plausibel, „breit“ ≤ Aktuell), `band=6` mit Vorschlag,
    Editor-Knöpfe im Browser, `wifiDebug` am CAPsMAN, MLO-Test (48).
* **Neu 2026-11-21:**
  * **92 – DFS je AP** (*umgesetzt 21.11., DW3.10, Labor; Hardware offen*): `skipDfs` ersetzt durch `dfs` = höchste
    erlaubte CAC (`no-cac` | `1min-cac` | `10min-cac`), unter `channels` und je AP (`"dfs"={"ap1"="10min-cac"}`); die
    Kanal-Objekte je AP aus `radios` erben den Wert (bisher ohne `skip-dfs-channels`). Beide Standorte sind auf `dfs`
    umgestellt; der Fehler zu `skipDfs` in `$cfmCheck` ist seit 2026-11-30 wieder entfernt (cfm ignoriert den
    Schlüssel). Hardware: `cfm-5g-<AP>` mit `skip-dfs-channels` nach `dfs` (TEST-STATUS, Offen auf Hardware).
  * **97 – 5-GHz-Steering erreicht das Handy nicht**: *erledigt 2026-11-28 (Hardware, Ursache am Client: Samsung
    stellt 802.11v je SSID selbst ab)*, siehe [DONE.md](DONE.md#erledigte-punkte).
* **Neu 2026-11-17 (Hardware, Entscheidungen des Nutzers), Umsetzung über Nacht:**
  * **88 – Index unter `/interface/wifi`** (DW1.12): RouterOS zeigt dort den Kommentar des Datapaths an jedem
    Interface ohne eigenen (`cfm:wdp…`); der Plan wollte Radios und Slaves entfernen. Fix im Arbeitsstand
    (`cfmIdxPat`, Reste-Aufräumen ignoriert `cfm:wdp…`), Labor grün (17.11. abends, 503/504, der eine Fehler ein
    Zeitproblem im DNS-Test); *Hardware bestanden 18.11.* (Probelauf ohne `entfernt: … wdp…`).
  * **89 – Kanalbreite je AP und Band** (Option 2, *umgesetzt 17./18.11. DW3.8, Labor; Hardware 18.11.: Warnung
    zur Blockgrenze wie erwartet, Kanalplan mit `/80` und `/40` läuft*): `radios` `"5"="5500/80"` – ohne `/` gilt die Breite aus
    `channels`. `$cfmCheck`: Block darf nicht über 5725 MHz (EU) reichen. Anlass: ap1 und ap2 im selben 80-MHz-Block
    132–144, der bis 5730 reicht; nur zwei zulässige 80-MHz-Blöcke für drei APs, die sich hören.
  * **90 – Vorlage DW3.6 korrigieren** (*umgesetzt, DW3.8: Pool 5180–5240, 5500–5560*): 5660–5700 im Pool nur bis 40 MHz (80 MHz → 5650–5730).
  * **91 – `$cfmChannels`/`$cfmWifiScan`** (*umgesetzt: live vom CAPsMAN mit `*`, ohne virtuelle APs, Switch-Spalte; Hardware 18.11.: zeigt den neuen Plan nach `cfm-reprov`*): Status und live (`monitor`) wichen ab, die Kanäle wechselten am Abend
    mehrfach (2,4 GHz: ap1 2437 → 2462, ap2 2412 → 2437 – löst der Scan selbst eine Neuwahl aus?); prüfen, woher
    der Status die Kanäle nimmt und wie alt sie sind. Virtuelle APs (wifi9–17) als leere Zeilen, Spalte SWITCH bei cm1
    „ap1“.
  * **93 – `$cfmWifiScan` mit Vorschlag für 5 GHz** (Nutzer; *umgesetzt in der Nacht 17./18.11., DW3.9, mit 6 GHz,
    Labor; erster Einsatz 18.11.: Plan „breit“ übernommen, Fehler → 95*): Kandidaten je AP = Primärkanal × Breite aus dem Pool,
    Nebenbedingungen (EU-Bandgrenzen, `skipDfs`, DFS/CAC im Fallback, Sendeleistung je Teilband), Überlappung der
    belegten Blöcke statt nur des Primärkanals, fremde Netze mit ihrer Breite aus dem Scan. Setzt 89 voraus. Erst
    Konzept mit Fragen an den Nutzer, dann Umsetzung. **Konzept (Entwurf 2026-11-17):**
    1. *Kandidaten* je AP: (Primärfrequenz, Breite) mit Primärkanal im Pool bzw. Pin-Liste des AP und vollständigem
       Block in einem zulässigen Teilband (5150–5250, 5250–5350, 5470–5725; 5725–5850 nur, wenn im Pool), ohne
       Wetterradar 5600–5650 (außer Erlaubnis je AP, 92). Breiten bis `width` aus `channels`. Drei APs ≈ 15 Kandidaten
       je AP → ~3400 Pläne, vollständig; ab 5 APs reihum wie bei 2,4 GHz.
    2. *Störung* = Überlappung der belegten Blöcke in MHz (statt Kanalabstand), gewichtet mit `w(Signal) = s + 95`;
       fremde Netze mit dem Block aus dem Scan (`5700/ax/eeCe` → 80 MHz 5650–5730), eigene Nachbarn doppelt. Nur ein
       Bruchteil der Überlappung zählt, wenn ein fremdes Netz nur seinen Nebenkanal bei uns hat? (Frage A)
    3. *Nutzen der Breite*: Bonus je AP proportional zur Breite (40 = 1, 80 = 2, 160 = 3?) mal einem Gewicht `bw`
       (Frage B: wie viel Störung ist eine Verdopplung der Breite wert?).
    4. *Sendeleistung*: Bonus, wenn das Teilband mehr EIRP erlaubt und das Radio sie ausschöpft (Landeslimit aus
       `monitor` → `tx-power` je Kanal ist bekannt, sobald der AP dort sendete; sonst Tabelle EU: 23/23/30 dBm)
       (Frage C: Tabelle fest oder gemessen?).
    5. *DFS*: Malus für DFS an APs mit Fallback (60 s CAC), höher bei Wetterradar (600 s); am CAPsMAN-Gerät selbst 0
       (Frage D: fester Malus oder Schalter „AP darf DFS“ je AP?).
    6. *Ausgabe*: zwei Pläne – „breit“ (bw hoch) und „robust“ (bw niedrig, keine Überlappung eigener APs) – je mit
       Zeile `radios` (Pins mit `/<Breite>`, 2,4-GHz-Pins der letzten Messung übernommen) und den Kosten-Anteilen.
    **Entscheidungen (Nutzer, 2026-11-17):** A – Überlappung mit unserem Primär-20-MHz voll, sonst ×0,5 × Anteil der MHz;
    B – zwei Pläne „breit“ (Bonus je Verdopplung ≈ fremdes Netz −75 dBm voll überlappend, w = 20) und „robust“ (kein
    Breitenbonus, eigene APs ohne Überlappung); C – Leistung gemessen (`tx-power` aus `monitor` je Radio und Teilband,
    soweit bekannt), sonst EU-Tabelle begrenzt auf das bekannte Maximum des Radios, Bonus je dB; D – DFS-Malus nur an
    APs mit Fallback (Rolle `ap`), Wetterradar höher, CAPsMAN-Gerät ohne Malus; E – **6 GHz gleich mit** (PSC-Raster,
    kein DFS; Test an einem Standort mit zwei 6-GHz-Radios). **Umgesetzt** wie entschieden; abweichend vom Entwurf
    oben: Kandidaten aus dem Pool, `all=yes` für alle EU-Kanäle (der Pool aus TODO 90 enthält 5660 nicht mehr);
    Suche über die je AP besten K Kandidaten statt aller ~3400 Pläne, danach zwei Runden reihum.
* **74 erledigt 2026-11-28** (Hardware, zweiter Standort; am ersten Standort schon vorher): Fallback der Gast-SSID mit
  Rückkehr und Isolation, zwei Gäste an verschiedenen APs, PPSK mit normaler und eigener Passphrase samt AP-Wechsel,
  siehe [DONE.md](DONE.md#erledigte-punkte).
* **Vorbereitet, Test nur mit Hardware vor Ort** (Code fertig, standardmäßig aus): 39 (Steering je Band +
  Mindestsignal, DW2.4) läuft seit 2026-10-17 an einem Standort ([TEST-STATUS.md](TEST-STATUS.md#bestanden)).
* **Nur mit Hardware:** die Punkte unter „Offen auf Hardware“ in [TEST-STATUS.md](TEST-STATUS.md#offen-auf-hardware). Das eingebaute Update
  (38, DV1.5) lief über den Spiegel (hEX) und per `via=internet` (CRS, 7.25).
* **RouterOS 7.25:** stable seit 2026-10-22, beide Standorte seit 2026-10-26/28 darauf, der zweite seit 2026-11-28
  auf 7.25.2 ([TEST-STATUS.md](TEST-STATUS.md)); offen aus 48: MLO an den CAPs, danach FT für MLD (DW2.3).
* **Im Einsatz an einem Standort:** 25 (Zertifikate für WebFig/API, DS3.6, seit 2026-11-23; Rest siehe 25).
* **Zurückgestellt:** 22 (Disk-Logging
  – ein externer Syslog-Server ist geplant; *seit 2026-11-01 an einem Standort in Betrieb, Graylog 8.15*).
* **Vorbereitet, Test nur mit Hardware:** MLAG auf CRS3xx (Hardware-Offload, Ausfall eines Knotens,
  Umbau im laufenden Betrieb), isolierte VLANs an echten APs (seit 2026-11-04 im Betrieb an einem Standort; der
  CAPsMAN gibt `interface-list` **nicht** an die CAPs weiter; zwei Gäste an verschiedenen APs bestanden 2026-11-28,
  es greift die Schlussregel `drop`) und an Switch-Ports mit `hw=no`.
* **Größere Ausbauten:** 13, 14, 16, 18 sowie 79 (Netinstall-Station und Branding-Paket, Plan in
  [NETINSTALL.md](NETINSTALL.md)).
* **Offen im Verbesserungsplan:** 13, 14, 16, 18, 21–23, 25, 48, 49, 54, 55, 58, 62, 63, 65, 67, 68, 73, 75,
  79–81, 102, 103, 108, 121.

## Erledigte Punkte

**0.** ~~**Pilotbetrieb mit echter Hardware**~~ – *erledigt: Router, Switch, AP, CAPsMAN, Manager und Backup-Manager laufen an zwei
Standorten im Betrieb; was je Funktion fehlt, steht in [TEST-STATUS.md](TEST-STATUS.md#offen-auf-hardware)* – ein Gerät je Typ (Router, Switch, AP, Manager); deckt
die oben genannten ungetesteten Punkte ab. Größter Risikominderer vor jedem neuen Feature.
*Begonnen 2026-09-17* mit CRS418 (Router + Manager) und hAP ax² (AP), seit 2026-09-26 ein
zweiter Standort mit Switches, eigenem CAPsMAN und Manager in einer VM (siehe oben). Auf Hardware
lief der Backup-Manager am 2026-11-08 an einem Standort (Ausfalltest bestanden); VRRP mit vier Routern läuft seit 2026-10-17 an einem Standort.

1. ~~**`manager.rsc` aufteilen**~~ – *erledigt (DM1.1):* `lib/mgr-core.rsc`, `mgr-enroll.rsc`,
   `mgr-onboard.rsc`, `mgr-auto.rsc` (je höchstens 21 KB statt 53 KB in einer Datei; RouterOS liest
   per `/file get` nur etwa 60 KB, `$cfmRelease` lehnt größere Dateien ab).
2. ~~**Benachrichtigungen**~~ – *erledigt (DU4.1):* `global.rsc` `notify` (HTTP-POST mit JSON, z.B. an
   einen Webhook von Home Assistant), je Zustandswechsel: Apply-Fehler/Rollback, stumm, WLAN lokal,
   Update fehlgeschlagen, Onboarding gescheitert, CHR-Lizenz; Labor: `e2e.sh` Schritt 14f. Der
   Backup-Manager meldet einen stummen Primary (SFTP weg oder Tick steht). – (E-Mail oder Push-Dienst wie
   ntfy/Telegram) bei Fehler/Rollback, stummen Geräten, gescheitertem Onboarding, CAPs im lokalen
   Fallback (DW1.6).
3. ~~**Archiv aufräumen**~~ – *erledigt (DG2.4):* nach jedem Release und auf dem Backup-Spiegel;
   behalten werden `archiveKeep` (10) plus alle von Ringen/Geräten genutzten Versionen.
4. ~~**Prüfskript für RouterOS-Fallen**~~ – *erledigt (DT1.2):* `tools/rsc-check.py` (Zeile beginnt
   mit `[`, `\"` in Argumenten, `:return` in `:onerror`, Slash-Syntax für geräteabhängige Menüs,
   Array-Klammern, `verbose=yes`, Klammern, Dateigröße, Dotfiles), Pre-Commit-Hook
   `tools/git-hooks/pre-commit`, GitHub Action `rsc-check`. Offen: `:parse` und `e2e.sh` in der CI
   (bisher bewusst lokal im Labor).
5. ~~**Inhaltliche Prüfung beim Release**~~ – *erledigt (DG2.4):* `$cfmCheck`, Fehler stoppen das
   Release (`force=yes` übergeht sie), fehlende Hostfiles sind Warnungen.
<!-- -->
15. ~~**WireGuard-Standortkopplung** (Schlüssel aus dem Vault)~~ – *erledigt 2026-11-11 (DR4.3, DR4.4):* `wireguard.rsc`
    `sites` (Zone je Standort, `pubkey`/`endpoint`/`port`/`nets`/`domain`/`dns`), Schlüssel `wg.site` im Vault
    (Secret-Push, `wgsitepub` im Manifest und in `$cfmShow`), Tunnel am Master des WAN-VLANs, Routen mit Distanz 10 über
    die MGMT-VIP auf den Backups, Endpoint-Namen über den Upstream aufgelöst (`cfm-wgsite`), DynDNS-Client `cfm-ddns`
    (`self.ddns`, dyndns2/cloud, Vault `ddns.auth`). Labor `e2e-vrrp.sh` 5d/6/7/12 grün (2026-11-12, 164), Admin-Guide 8.17.
    Rest: Anbieter-API (80), Hardware-Test an beiden Standorten. Der Fernzugang für Admins war schon umgesetzt
    (DR4.1, DR4.2).
20. ~~**IoT-Isolation ausbauen – Rest: Proxy als Ziel, Freigaben je Client**~~ – *erledigt 2026-11-11 (DR2.8, DR2.9):*
    statt Proxy eine DNS-gefüllte Adressliste (`"*.domain[:tcp/443]"` in `allow` → statischer FWD-Eintrag mit
    `match-subdomain` und `address-list`, `address-list-extra-time` 30 min); Freigaben je Client in `leases.rsc`
    (`"allow"={"*liste"}` → forward-Regeln mit Adresse + MAC, NAT nach Kennzeichen). Labor `e2e.sh` 14m grün (2026-11-12),
    Admin-Guide 4 und 8.18 (Liste per Mitschnitt). Volltext unten unter „Frühere Fassungen“. Rest (Standort): eigene
    Listen für die Cloud-Geräte an einem Standort anlegen (`tuya` schon auf Domains umgestellt).
6. ~~**Plan-Modus – Rest: Berichtsgröße**~~ – *erledigt 2026-11-22 (Nachtrag DG3.4):* Eine Datei fasst höchstens
   61 439 Byte; der Agent kürzt den Bericht eines Probelaufs an einer Zeilengrenze (Summe vollständig), `$cfmPlan`
   nennt bei ausbleibender Antwort den letzten cfm-Fehler des Geräts. Labor: `e2e.sh` Schritt 6 (Plan mit ~74 KB).
7. ~~**RouterOS-Versionspflege – Rest: Pakete auf den Backup-Manager**~~ – *umgesetzt 2026-11-05 (Nachtrag DV1.2):*
   `$cfmMirror` holt `meta/upgrade.dat` und die Pakete offener Aufträge in die eigene Ablage (Pfad umgeschrieben),
   löscht Versionen ohne Auftrag. Labor: `e2e.sh` Schritt 13.
8. ~~**Identitätsprüfung vor dem Secret-Push**~~ – *erledigt (DS1.4):* Challenge-Response mit dem
   Geräteschlüssel; Erneuerung per `$cfmRekey`. ~~Offen: SFTP-Schlüssel (`cfmd-<name>`) rotieren
   (bisher nur per `$cfmEnroll … rekey=yes`).~~ – *erledigt (DS2.5):* `$cfmRekey … sftp=yes`, bei
   Managern zweiphasig (neuer Trust-Key erst auf allen Geräten, sonst Abbruch); der Backup-Manager legt
   die Geräte-User aus dem Spiegel selbst an. Labor: `e2e.sh` Schritt 14g.
9. ~~**Minimale Firewall auf allen Geräten**~~ – *erledigt (DR2.2):* Default-Drop auf Nicht-Routern,
   IPv6-input auf allen Geräten. Offen: IPv6-Forward auf Routern (mit Punkt 13).
10. ~~**Link-Bündel (Bonding/LACP) als Port-Profil** für Uplinks.~~ – *erledigt 2026-10-12:* Hostfile
    `bonds` (DP2.1), MLAG-Paare zentral in `mlag.rsc` (DP2.2). Labor: `e2e-mlag.sh` (fünf VMs, e1000). Offen:
    Test auf Hardware (CRS3xx mit Marvell-Chip: MLAG im Switch-Chip), Verhalten beim Umbau eines
    Uplinks, über den der Weg zum Manager läuft.
11. ~~**Feste DHCP-Leases und DNS-Namen aus zentralen Daten**~~ – *erledigt (DN1.1):* `leases.rsc` je
    VLAN, die Rolle `router` legt Leases und DNS-Namen `<name>.<domain>` (Leases und aufgenommene
    Geräte) an; Standard-Domain `internal`. Labor: `e2e.sh` Schritt 9.
12. ~~**Effektive Config und Diff anzeigen**~~ – *erledigt (DU1.2):* `$cfmShow host=<n> [ver=] [objects=yes]`
    (Daten bzw. Soll-Objekte per Probelauf), `$cfmDiff [ver=A] [to=B]` (Dateien, betroffene Geräte,
    Zeilen der Datendateien). Labor: `e2e.sh` Schritt 9.
<!-- -->
17. ~~**Verkabelung prüfen per LLDP**~~ – *erledigt (DU1.1):* `$cfmLinks` mit Baseline und
    Hostfile-Angaben, `netzplan.md` (Mermaid + Tabelle), `export=yes` für Graphviz/CSV.
<!-- -->
19. ~~**Individuelle `authorized_keys` je Admin-Benutzer**~~ – *erledigt (DS3.3):* `work/authorized_keys.<user>`
    je Person, Abgleich über den Fingerprint, Users ohne Datei unangetastet, die gemeinsame Datei gilt
    nicht mehr. Labor: `e2e.sh` Schritt 14e. Hardware 2026-10-04: neun Geräte von der gemeinsamen Datei
    umgestellt, die drei vorhandenen Keys blieben ohne Änderung stehen (gleiche Fingerprints). – Aktuell (DS3.2) gilt eine einzige
    `authorized_keys`-Datei für ALLE User aus `global.rsc` `users`; bei mehreren Admins sollte
    jeder Benutzer nur seine eigenen Keys bekommen (z.B. `authorized_keys.<user>` oder Zuordnung
    innerhalb der Datei), inkl. Revocation pro Person statt nur global.
<!-- -->
24. ~~**Eigene Radios des Managers**~~ – *erledigt (DW1.7):* Hostfile `capsmanRadios="yes"` auf dem
    CAPsMAN provisioniert dessen eigene Radios über den eigenen CAPsMAN
    (`/interface/wifi/radio/provision [find where local]`, dieselben Regeln wie für die CAPs). Auf
    Hardware seit 2026-10-03 an (hAP be³). Client-Test und FT zu den CAPs bestanden (an einem
    Standort, 2026-10-22, CRS418: Bridge-Port/VLAN korrekt, Roaming cm1-5g ↔ ap1-5g beidseitig); dabei auch das
    Verhalten bei einem Neustart des Geräts geklärt: RouterOS provisioniert die eigenen Radios dabei
    selbst neu, ohne den cfm-Agent (Einzelheiten DW1.7).
<!-- -->
26. ~~**Fremder CAPsMAN im MGMT-VLAN**~~ – Hardware-Befund: Läuft im MGMT-VLAN noch ein anderer
    wifi-CAPsMAN (z.B. auf dem bisherigen Core-Switch), meldet sich ein frisch aufgenommener CAP per
    Discovery dort an, obwohl `caps-man-addresses` auf die cfm-Manager zeigt, und übernimmt dessen
    CA und Zertifikat. Danach scheitert die Verbindung zum cfm-Manager an
    `ssl: no trusted CA certificate found` bzw. `missing key`. Abhilfe von Hand: `caps-man-names`
    auf die Identities der Manager setzen, die fremden Zertifikate löschen und `certificate` einmal
    auf `none` und zurück auf `request` setzen. *Behoben mit DW1.5:* Die Rolle `ap` setzt
    `caps-man-names`/`-addresses` aus dem Manifest-Feld `cm` (Rolle `capsman`) und erneuert die
    CAPsMAN-Zertifikate, wenn der CAP an einem anderen CAPsMAN hängt oder `cm` sich ändert; `base`
    schaltet auf allen anderen verwalteten Geräten den CAPsMAN-Dienst ab. Ein CAPsMAN auf einem
    Gerät außerhalb von cfm bleibt möglich – `caps-man-names` hält die CAPs davon fern.
27. ~~**Unnötige Änderungen bei jedem Apply**~~ – *behoben (drei Ursachen, siehe unten)* – `geändert: /interface/bridge br: priority` auf einer
    Bridge mit `protocol-mode=none` und `gesetzt: /user: disabled` auf dem Manager erscheinen bei
    jedem Apply, obwohl sich nichts ändert. Harmlos, verrauscht aber Log und Probelauf.
    Behoben: `priority` bei `stp="none"` (ohne RSTP liefert RouterOS keinen Wert, `base` setzt sie dann
    nicht mehr). Behoben: `al:mgmt:<ip>/32` (RouterOS speichert Adresslisten-Einträge ohne `/32`) – `cfmSame`
    vergleicht Hostadressen jetzt ohne Präfix.
    Behoben (Befund 2026-09-28): `stpPrio` in Großbuchstaben (`"0xE000"`) – RouterOS liefert `0xe000`
    (als Text), der Textvergleich schlug fehl, `priority` wurde bei jedem Apply neu gesetzt (set=1).
    `cfmSame` vergleicht Zahlen in Textform (dezimal oder `0x…`) jetzt numerisch.
28. ~~**`$cfmPush` an nicht aufgenommene Geräte**~~ – *erledigt (DO2.2):* Nur Geräte mit Geräteschlüssel
    im Vault gelten als aufgenommen; Push, Secret-Push, Trust, Rekey, Collect, Auto-Promote und
    `$cfmUpgrade` lassen die übrigen aus, `$cfmPush` nennt sie in einer Sammelzeile, `$cfmStatus` zeigt
    „nicht aufgenommen“. – `$cfmRelease all=yes` stößt jeden
    Inventar-Eintrag an, auch Platzhalter ohne Seriennummer (Befund 2026-09-29: drei noch nicht
    aufgenommene Geräte erzeugen bei jedem Release eine Fehlerzeile, beim Secret-Push eine Warnung). Das erzeugt Fehlerzeilen und trifft im
    Zweifel ein fremdes Gerät, das gerade die geplante Adresse hat. Einträge ohne echte
    Seriennummer überspringen.
29. ~~**Zugang und Upload**~~ – *erledigt:* `upload-seed.sh` prüft die Anmeldung vorab und erklärt,
    dass ein SSH-Key nötig ist; Admin-Guide korrigiert (Kapitel 4 `authorized_keys`, Sicherheit,
    Fehlersuche). – `tools/upload-seed.sh` nutzt `sftp -b`: Ohne SSH-Key bricht es nur mit
    `Connection closed` ab. Klare Meldung ausgeben (Key nötig, Batch-SFTP fragt kein Passwort ab).
    Admin-Guide (`authorized_keys`): Hat ein User einen Key, lehnt RouterOS dessen SSH-Login per
    Passwort ab (`/ip/ssh always-allow-password-login=no`); nur Winbox geht weiter mit Passwort.
30. ~~**Dienst `reverse-proxy`**~~ – *erledigt:* steht in der Dienstliste, aus, sofern nicht in
    `services`; `$cfmCheck` meldet unbekannte Dienstnamen und doppelte Ports. – Befund: Der Dienst
    (neu in RouterOS 7.2x, Port 443) fehlte in der Dienstliste der Rolle `base` und blieb aktiv, ohne
    Adressbeschränkung.
31. ~~**Onboarding an einem nicht verwalteten Switch**~~ – *erledigt (DO1.7):* `$cfmOnboard manual=yes
    [name=] [sw= port=]`, Labortest `e2e-onboard.sh manual`. – `$cfmOnboard sw= port=` setzt voraus, dass
    der Switch aufgenommen ist, sonst lässt sich der Port nicht schalten. Beim ersten Gerät hinter
    einem noch nicht übernommenen Core-Switch (Hardware-Befund) musste der Port von Hand in das
    Onboarding-VLAN (PVID) und die Sitzung von Hand in `meta/onboard.dat` angelegt werden; der
    Manager versuchte dabei in jedem Tick, sich am Switch anzumelden. Vorschlag: `$cfmOnboard
    port=manual` (bzw. `sw=-`): kein Umschalten, kein Fail-safe, am Ende kein Push – der Admin
    schaltet den Port selbst hin und zurück.
32. ~~**6 GHz und Wi-Fi 7 (MLO)**~~ – *umgesetzt (DW2.3):* MLO standardmäßig aus, 6 GHz mit Security je
    Band; offen nur noch lokales MLO bzw. MLO mit mehreren SSIDs, falls es je gebraucht wird.
    Hardware-Befund mit einem Tri-Band-AP (`wifi-qcom-be`): Das
    dritte Radio (6 GHz, `6ghz-ax`/`6ghz-be`) bleibt deaktiviert, weil `wifi.rsc` nur die Bänder
    2 und 5 kennt; der CAPsMAN legt außerdem dynamisch ein MLO-Interface (`mld*`) an. Offen:
    Kanal-Pool für Band `6` in `channels`, Provisioning-Regel dafür, 6 GHz verlangt WPA3-SAE mit
    PMF (kein WPA2-Übergang), Umgang mit MLO. `vlan-id` aus dem Datapath funktioniert mit
    `wifi-qcom-be` (`max-vlans=4095`).
    MLO-Befund: Der CAPsMAN fasst die Radios eines Wi-Fi-7-CAP bei gleicher SSID zu einem
    MLD-Interface zusammen; dafür kommen Bridge und `vlan-id` ebenfalls nicht vom CAPsMAN (wie DW1.3).
    Behoben in der Rolle `ap` per `/interface/wifi/cap mld-datapath` mit eigenem Datapath im VLAN der
    Master-SSID. Offen: Da es nur ein `mld-datapath` je CAP gibt, bräuchten weitere SSIDs mit MLO
    eigene Lösungen (MLO für Slave-SSIDs abschalten oder `mld-static` + eigene Datapaths).
33. ~~**Bestandsgeräte, die noch selbst routen**~~ (Hardware-Befund, Core-Switch mit L3 im Switch-Chip):
    Neu in der Rolle `base`: Hostfile-Schlüssel
    `cpuVlans` (Bridge bleibt in VLANs mit eigenen VLAN-Interfaces getaggt), `gw`/`dns`/`ntp` (statt
    MGMT-Gateway bzw. globaler Werte – sonst zeigt ein Gerät, das selbst das MGMT-Gateway ist, auf
    sich selbst), `bridgeFrames` (Bridge nimmt weiter ungetaggte Frames an, z.B. eine Adresse in VLAN 1);
    der Agent-Scheduler wird immer eingeschaltet; `$cfmEnroll … noapply=yes` nimmt ein Gerät ohne
    ersten Apply auf, damit vorher `$cfmPlan` läuft. *Erledigt (DO2.1):* Admin-Guide 7.3 (Ablauf ohne
    Reset, cfm-Tags vorab, Freigaben in `local-input`), Labortest `e2e.sh` Schritt 14b (cm2: Overrides
    und zurück, sw1: Enroll ohne Apply). Hardware: Core-Switch und hEX so übernommen.
34. ~~**Bootstrap-Default-Route ohne cfm-Tag**~~ – Mit `gw=` im Hostfile legte die Rolle `base` eine
    zweite Default-Route an, die Bootstrap-Route blieb stehen → ECMP über zwei Gateways. Behoben in
    `lib/bootstrap-body.rsc` (Route mit Tag `cfm:rt:default`). *Erledigt:* Labortest `e2e.sh` Schritt
    14b (cm2 per Bootstrap aufgenommen, mit `gw=` genau eine Default-Route).
35. ~~**Agent aus einer Admin-Sitzung gestartet**~~ – `/system script run cfm-agent` aus einer SSH-Sitzung
    eines Admin-Users scheitert mit „kein Manager erreichbar“: `/tool/fetch` (SFTP) nimmt den privaten
    Schlüssel des aufrufenden Users, den nur `cfm` hat. *Doku erledigt* (Admin-Guide 7.3 und
    Fehlersuche: immer `$cfmPush host=…`); *erledigt:* Der Agent erkennt den Besitzer des Jobs und
    meldet „der Agent läuft als <user> … `$cfmPush host=<n>` verwenden“ (Terminal und Log).
36. ~~**Vorabversionen in `$cfmUpgrade`**~~ – *erledigt:* Labortest `e2e.sh` Schritt 13 (12 Fälle für
    `$cfmVerGe`, `check=yes` auf eine Beta der nächsten Version ergibt „upgrade“). – `$cfmVerGe` las „7.25beta5“ als 7.0 (`[:tonum "25beta5"]`
    ist `nil`) und stufte ein Update von 7.24.4 als Downgrade ein (`/system/package/downgrade`).
    Hardware-Befund: hAP be³ Media, dessen Switch-Ports erst ab 7.25beta4 funktionieren, dort von
    Hand aktualisiert. Behoben in `lib/mgr-onboard.rsc` (alpha < beta < rc < fertig), auf RouterOS
    7.24.4 mit 16 Fällen geprüft; Labortest (e2e) offen.
<!-- -->
37. ~~**Paketprüfung**~~ – *Rest erledigt 2026-12-20 (DV1.4.1):* MikroTik legt neben jedes Paket eine Prüfsumme
    `<paket>.npk.sha256`; `tools/upgrade-mirror.py` prüft dagegen (falsch = verworfen, fehlt = Warnung), neu
    `tools/npk-verify.py` für Pakete, die von Hand auf den Manager kommen (Tests `npk-verify-test.py`). Der Manager
    bleibt bei der NPK-Kennung (DV1.4): RouterOS rechnet per Skript nur MD5 und SHA-512. Früher: Prüfsummen von MikroTik
    nutzen, falls es eine Liste gibt.
38. ~~**RouterOS-Update auf Geräten mit 16 MB Flash**~~ (hEX RB750Gr3, CRS328 u.ä.) – *erledigt
    (DV1.5):* `$cfmUpgrade … via=internet|via=mirror mirror=<IP>` nutzt das eingebaute Update des
    Geräts, der Spiegel ist `tools/upgrade-mirror.py`; Labor: `e2e.sh` Schritt 13e. tmpfs geht nicht
    (Laborversuch 2026-10-03). Auf Hardware: hEX mit 2,4 MB frei über den Spiegel aktualisiert. – *Vorab-Prüfung
    erledigt (DV1.3):* Agent meldet den freien Platz (`fs`), `$cfmUpgrade` erteilt zu vollen Geräten
    keinen Auftrag, der Agent prüft vor dem Download erneut. Offen bleibt das Update selbst (tmpfs
    oder eingebautes Update, nur mit Hardware testbar). – `$cfmUpgrade` lädt
    die Pakete per SFTP in den Flash des Geräts; dort sind oft nur 2–3 MB frei, `routeros` braucht
    ~12 MB. Das eingebaute Update (`/system/package/update`) kommt damit zurecht, braucht aber Internet
    am Gerät. Optionen: Pakete in eine tmpfs-Disk (`/disk add type=tmpfs`) laden und von dort
    installieren, falls RouterOS das zulässt; oder für solche Geräte das eingebaute Update über einen
    Proxy/Update-Pfad des Managers. `$cfmUpgrade` sollte vorab den freien Platz prüfen und klar abbrechen.
39. **Mindestsignal für Clients** – *vorbereitet (DW2.4):* `wifi.rsc` `steer` je Band (802.11v-Vorschläge
    an Clients unter der Schwelle, optional Trennen nach `kick`) und `minSignal` für die Anmeldung,
    standardmäßig aus. Vor Ort: Abdeckung prüfen, Schwellen je Band ermitteln, dann einschalten. – Hardware-Befund Roaming-Test mit FT: Die
    Wechsel selbst dauern meist unter 1 s, aber Clients bleiben lange an einem schwachen AP hängen
    (z.B. −79 dBm auf 2,4 GHz, viele kurze Aussetzer), obwohl ein stärkerer AP in Reichweite ist; ein
    Client verlor sogar erst die Verbindung, bevor er wechselte. FT beschleunigt nur den Wechsel, nicht
    die Entscheidung dazu. Idee: `/interface/wifi/access-list` mit `signal-range` aus `wifi.rsc`
    rendern (z.B. Clients unter −75 dBm abweisen bzw. trennen), optional je Band oder AP; dazu prüfen,
    ob die Steering-Einstellungen (`rrm`/`wnm`, BSS Transition) aktiv zum Wechsel auffordern.
    Risiko: In Randbereichen ohne besseren AP verliert ein Client dann ganz die Verbindung – vorher
    die Abdeckung prüfen (Löcher zwischen APs). Steering trennt Clients mit FT nicht → 61 (DW2.5, Trennschwelle).
    *Abgeschlossen 2026-11-03:* Steering (DW2.4) und Trennschwelle (DW2.5) laufen seit 2026-10-17 bzw. -24 an
    einem Standort ([TEST-STATUS.md](TEST-STATUS.md#bestanden)); ob Clients auf 802.11v-Vorschläge wechseln: 62.
<!-- -->
41. ~~**Kanalplan per Scan**~~ (entschieden 2026-09-27: fester Plan, gelegentlich neu optimieren) –
    *erledigt (DW3.2, DW3.3):* `$cfmWifiScan` scannt über den CAPsMAN (der CAP selbst lehnt den Scan ab,
    der CAPsMAN liefert erst ab ~10 s Ergebnisse) und schlägt Pins für 1/6/11 und 1/5/9/13 vor.
    Hardware 2026-10-03: Feldnamen `address`, `channel` („2437/ax“), `signal`, `ssid`; 30–42 Netze je
    AP auf 2,4 GHz. Die Zeile „Aktuell“ blieb leer, weil `monitor` auf einem CAP keinen Kanal liefert
    – der Agent liest ihn jetzt aus `about`. Eine Messung ohne Netze ergibt keinen Vorschlag mehr
    (vorher „alle auf 2412, Kosten 0“). –
    Manager-Befehl `$cfmWifiScan`: über den CAPsMAN von jedem AP aus scannen
    (`/interface/wifi/scan cap-wifiN duration=…`, nur Radios ohne Clients oder mit Hinweis), fremde
    Netze und ihre Kanäle je AP sammeln, einen Pin-Vorschlag für `wifi.rsc → radios` berechnen
    (Kanalsätze 1/6/11 und 1/5/9/13, fremde APs mit festem Kanal als Randbedingung, Gewicht nach
    Signalstärke) und ausgeben. Ob 3 oder 4 Kanäle besser sind, im Betrieb mit beiden Plänen
    vergleichen (Paketverlust der Clients auf 2,4 GHz). Ohne Pins wählt der CAPsMAN die Kanäle bei
    jeder Neuverbindung neu – nach einem Aussetzer also womöglich andere.
42. ~~**Seriennummern mit `/` (CHR)**~~ – *behoben:* Manager, Backup-Spiegel und Agent bilden den
    Manifest-Dateinamen gleich (`/` → `_`); Inventar, Status und Vault behalten die echte Seriennummer.
    Befund run46: sw1 `d22cZ/i6gUB` verwarf danach jedes Manifest („Manifest-MAC ungültig“). – Labor-Befund 2026-09-27: Die System-ID einer frischen CHR-VM
    begann mit `/` (`/G9Di3fN32A`). Der Manifest-Pfad `live/m/<serial>.mf` wird dann zu
    `live/m//….mf`; RouterOS legt die Datei beim ersten Mal an, `/file/find` findet sie unter diesem
    Namen aber nicht wieder, jedes weitere `$cfmWrite` scheitert mit „file already exists“ – jedes
    Release bricht nach dem Archiv ab. RouterBOARD-Seriennummern sind alphanumerisch (nicht
    betroffen). Lösung: Seriennummer für Dateinamen einheitlich umsetzen (z.B. `/`→`_`), auf Agent-
    und Manager-Seite gleich; `$cfmEnroll` sollte solche Zeichen melden.
43. ~~**`/ip/service address` ist ab RouterOS 7.24 veraltet**~~ – *behoben:* `base` setzt
    `available-from`, sofern das Eigenschafts-Array es kennt, sonst `address` (7.23 und älter). – Befund 2026-09-27 (hAP be³, 7.25beta):
    Setzt die Rolle `base` `address`, meldet RouterOS „deprecation warning: address … will be
    removed in future versions“ und übernimmt den Wert nach `available-from`. `get` liefert beide
    Felder, der Vergleich bleibt deshalb idempotent. Vor dem Wegfall auf `available-from` umstellen,
    ältere Versionen kennen nur `address` → Feldname nach der Version wählen (oder nach dem
    Eigenschafts-Array von `get`).
44. ~~**Agent auf einem Backup-Manager fragt sich selbst**~~ – *Rest erledigt (DM3.2):* auch der Abruf des
    Manifests (normal und im Watchdog-Lauf) wiederholt mit 8/16/32/64 s Pause; die Dateien ebenso.
    Labor (run57b): Fällt der Apply des Backup-Managers in seinen eigenen Spiegel-Sync, dauert er so
    gut 3 min statt 25 s – er gelingt aber. Der Spiegel-Sync selbst wird nicht gesperrt (bewusst,
    Entscheidung 2026-10-01). – *behoben:* `$cfmFetch` überspringt die
    eigenen Adressen, wenn es den Geräte-User lokal nicht gibt (der Primary behält seinen SFTP-Weg zu
    sich selbst); `$cfmGetFiles` versucht es bis zu fünfmal mit 10/20/30/40 s Pause. Labor-Befund run45/48/49:
    Solange der Backup-Manager seinen Spiegel zieht (~1 min), beantwortet der SFTP-Server des Primary
    keine weiteren Downloads – auch nicht den Agent des Primary selbst; drei Versuche in 30 s reichten
    nicht. Offen: den Spiegel-Sync und die Agent-Läufe gegeneinander sperren statt nur zu warten; der Abruf
    des Manifests selbst wird noch nicht wiederholt (run50/51: „kein Manager erreichbar“ auf cm2
    während des Syncs, ein Labortest in 14c scheiterte dadurch einmal). Betrifft nur Standorte mit
    Backup-Manager. – Labor-Befund 2026-09-27: Erreicht der
    Agent von cm2 (`manager-backup`) den Primary nicht (Timeout, während cm2 seinen Spiegel
    synchronisiert), versucht er die nächste Manager-Adresse – seine eigene – mit dem Geräte-User
    `cfmd-<name>`, den es dort nicht gibt („login failure … critical“ im Log, danach „kein Manager
    erreichbar“). Der nächste Lauf holt es nach. Eigene Adresse aus der Liste nehmen oder dort lokal
    aus dem Spiegel lesen; ein einmaliger Timeout sollte einen kurzen Wiederholversuch auslösen.
45. **RouterOS 7.24.5 (2026-09-29)** – Changelog-Punkte, die cfm berühren: „scheduler scripts with the
    default start date and time not being triggered (introduced in v7.24)“ betrifft `cfm-watchdog`,
    `cfm-agent-retry`, `cfm-onboard-revert` und die Bootstrap-Stufen (alle ohne `start-time`); im
    Labor feuern sie unter 7.24.2 und 7.24.5 (Watchdog-Rollback: `e2e.sh` Schritt 14d). Außerdem
    „poe-out – fix loss of PoE-out capability on CRS328-24P-4S+ after a reboot“ (Core-Switch, der
    APs per PoE versorgt) und für den hAP be³ Media VLAN-Offloading im Switch-Chip und stabilere
    Ethernet-Ports (womöglich der Fehler der Kabel-Ports unter 7.24.2–7.24.4). Der Labortest aller
    Skripte auf 7.24.5 ist grün (e2e 169, Onboarding 14/15/18, `e2e-vrrp.sh` 79), e2e auf 7.24.2
    ebenso. Update auf Hardware: vor Ort.
    *Abgeschlossen 2026-11-03:* alle Geräte beider Standorte laufen mit 7.25 ([TEST-STATUS.md](TEST-STATUS.md)).
46. ~~**`$cfmWifiScan` mit den eigenen Radios des CAPsMAN**~~ – *erledigt 2026-10-04:* Der CAPsMAN
    scannt mit, wenn er ein eigenes Interface `<Name>-<Band>g` hat (also mitfunkt), und steht dann im
    Vorschlag; sein Agent meldet die Kanäle seiner eigenen Radios (`$cfmChannels`, Zeile „Aktuell“).
    Ohne dieses Interface bleibt er draußen (abgeschaltete Radios gehören nicht in den Plan).
    `host=` ersetzt nur diesen AP in der letzten Messung, statt sie zu überschreiben (eine Messung eines
    anderen Bands ersetzt es ganz). Hardware 2026-10-04: hAP be³ als CAPsMAN mit drei eigenen Radios in
    `$cfmChannels` und im Vorschlag, `host=` mit vier APs aus einer früheren Messung zusammengeführt. – Der Scan und der Pin-Vorschlag umfassen nur
    Geräte mit Rolle `ap`. Funkt der CAPsMAN selbst mit (`capsmanRadios`), fehlt er in der Rechnung;
    seine Radios lassen sich direkt scannen (auch abgeschaltet, Hardware 2026-10-03). Einbauen, damit
    ein Vorschlag alle Sender kennt.
47. **Erstes Release nach dem Update auf DG4.3 (einmalig je bestehender Installation)** – *an beiden Standorten
    erledigt (2026-10-11/14); gilt nur noch für Installationen von vor DG4.3.* Das erste Release nach
    dem Hochladen baut noch der installierte Manager-Code. Der kennt `lib/lib-wifi.rsc` nicht, die
    Manifeste der WLAN-Geräte (Rollen `ap`, `capsman`, `manager`) nennen die Datei dann nicht. Geräte,
    die seit ihrem letzten Apply neu gestartet sind, haben die WLAN-Funktionen nicht mehr im Speicher
    und brechen mit „lib/lib-wifi.rsc fehlt im Manifest (DG4.3)“ ab: Rollback mit Neustart, die
    Version gilt als `bad`. Die übrigen laufen mit den Funktionen aus dem Speicher durch. Vorgehen:
    1. Framework wie gewohnt hochladen.
    2. Am Manager vor dem Release den neuen Manifest-Bau aus `work/` laden:
       `/system script run cfm-mgr; /import cfm/work/lib/mgr-core.rsc verbose=no`
    3. Gleich danach in derselben Sitzung `$cfmRelease msg="…"` (ringweise oder `all=yes`); der
       Manager-Tick lädt sonst wieder den installierten Code. **Korrektur 2026-10-11:** Schritt 2 gilt
       vor **jedem** Befehl, der Manifeste baut (`$cfmRelease`, `$cfmPromote`, `$cfmEnroll`,
       `$cfmUpgrade`), bis der Manager die neue Version selbst angewendet hat (`$cfmStatus`). Ein
       `$cfmPromote ring=1` aus einer neuen Sitzung baute sonst mit dem alten Code alle Manifeste neu,
       ohne `lib-wifi` auch für Ring 0. Ab DG2.5 (Regeln je Version aus dem Archiv) entfällt der Handgriff
       bei künftigen Updates; für den ersten Sprung auf DG2.5 bleibt er nötig. Achtung `ringSoak`: Nach
       dessen erstem Wert befördert der Manager-Tick den nächsten Ring selbst, mit dem installierten
       Code. Ring 1 und 2 deshalb vorher von Hand befördern (je mit dem Import) oder gleich `all=yes`.
    4. Prüfen: `$cfmStatus` ohne Fehler; das Manifest eines AP nennt den WLAN-Teil, z.B.
       `:put [:find [/file/get cfm/live/m/<Seriennummer>.mf contents] "lib-wifi"]` (Zahl, nicht leer).
    Falls Schritt 2 vergessen wurde: Sobald der Manager die Version angewendet hat, `$cfmManifests`,
    dann je zurückgerolltem Gerät `$cfmPush host=<name> force=yes`. Im Labor (2026-10-11) mit dem
    Stand von v19 durchgespielt: alle drei Geräte ok, nur der Manager bekam den WLAN-Teil.
<!-- -->
50. ~~**Broadcasts füllen das Log der Nicht-Router**~~ – *erledigt 2026-10-13 (DR2.5):* MNDP mit Quelle
    `0.0.0.0` verwirft der input-Block `fwb` still, vor dem Log. Zuerst an der Quelle (`7635c5e`: VMs mit
    `stp="none"` ohne MNDP), am selben Tag zurückgenommen: Die VM fehlte dann in Winbox, und gezielt nur
    für die Karte geht es nicht (Labor, DR2.5); das Gerät mit
    eigener Adresse im Client-VLAN verwirft dort per `local-input` still (Site-Regel, an dem Standort
    ausgerollt: kein `cfm-drop` mehr aus dem VLAN). Befund 2026-10-12: Die minimale Firewall (DR2.2)
    loggt jedes verworfene Paket an das Gerät selbst (Chain `input`), auch Broadcasts. Weitergeleitet
    wird davon alles normal: Der Filter sieht nur, was an das Gerät geht, nicht den Verkehr der Clients
    untereinander. Zwei Quellen an einem Standort, jeweils über 80 % der 1000 Zeilen des RAM-Logs (es
    reichte nur etwa 7 h zurück, WLAN-Ereignisse (DU2.2) und Fehler fallen früh heraus, über Syslog
    entsteht dieselbe Menge):
    * **MNDP des Managers in einer VM:** Die Nachbarsuche läuft auf allen Bridge-Ports (DU1.1). Über seine
      Karte im MGMT-VLAN (DP1.2, ohne eigene Adresse an der Karte) sendet er MNDP (UDP 5678) mit Quelle
      `0.0.0.0` an 255.255.255.255, alle 30 s. Jedes Gerät im MGMT-VLAN verwirft das (Quelle nicht in
      `cfm-mgmt`) und loggt es; die MNDP-Pakete mit seiner MGMT-Adresse kommen durch.
    * **Gerät mit eigener Adresse in einem Client-VLAN** (z.B. ein AP mit NAT-Käfig per `post.rsc`):
      bekommt jeden Broadcast dieses VLANs zugestellt (Discovery von Medienservern UDP 32412/32414,
      SSDP, NetBIOS, MNDP anderer Geräte).
    Verworfen: Broadcast/Multicast allgemein ohne Log verwerfen bzw. das Log enger begrenzen
    (behandelt nur die Wirkung, der Nutzer wollte die Ursachen beheben); für MNDP mit Quelle `0.0.0.0`
    blieb nur der Empfänger, und die Regel trifft genau diese Pakete.
<!-- -->
51. ~~**Kanalplanung mit anderen Funknetzen – Rest**~~ – *erledigt 2026-12-20 (DW3.5.1, Admin-Guide 8.7):* Energie je
    802.15.4-Kanal von Hand in `wifi.rsc` (`others` → `energy`), der Vorschlag für `"ch"="auto"` rechnet sie ein;
    Helfer `tools/rf-others.py` (Zigbee2MQTT, ZHA-Diagnose, `ot-ctl`) und Abschnitt „Andere Funknetze“ im Wizard,
    Quellen im Admin-Guide. Früher: Energie-Messungen der Koordinatoren einbeziehen (Energie-Scan je 802.15.4-Kanal
    aus den ZHA-Diagnosedaten bzw. `commissioner energy` in OpenThread; die MikroTik-Radios sehen nur WLAN).
52. ~~**Lesezeichen ohne Hantieren**~~ (Wunsch des Nutzers, 2026-10-15) – *erledigt 2026-10-22 (DT3.2): festes
    Lade-Lesezeichen „cfm“, das die Fassung vom Gerät startet (`cfm/work/web/`, mit dem Release zu Manager und
    CAPsMAN); entschieden aus den Wegen unten, im Labor geprüft (Verteilung je Rolle, Laden per REST mit nachgebildetem
    Browser). Im echten Browser geprüft 2026-10-26 (Firefox 153 ESR, WebFig 7.25, an einem Standort): Formular,
    401 bei falschem Passwort, Start des Monitors auf dem CAPsMAN (einzige Datei), Menü und Editor auf dem
    Manager, gemerkte Anmeldung. Die Fehler `attrs is undefined` in der Konsole kommen von WebFig selbst (auch
    ohne Lesezeichen). Dabei behoben: Der Editor führte `web/` unter „Site-Daten“ (bearbeitbar), jetzt wie `lib/`
    und `roles/` nur lesen. Offen: am zweiten Standort nach dessen Framework-Update anlegen und die alten
    Lesezeichen löschen.* –
    Die Lesezeichen von DT3.1/DU2.2 müssen
    aus `install.html` in die Leiste gezogen und nach jeder neuen Fassung ersetzt werden. Auf dem Gerät
    selbst lässt sich nichts installieren: Wegen fehlender CORS-Header muss der Code unter derselben Adresse
    laufen wie `/rest`, `www` liefert keine eigenen Dateien aus, Skins sind nur JSON, Hotspot-Seiten liegen
    unter einer anderen Adresse (Befunde in ROUTEROS-QUIRKS.md). Bekannte, vorerst verworfene Wege:
    * **Festes Lade-Lesezeichen, Code auf dem Gerät:** ein winziges Lesezeichen „cfm“, einmal angelegt;
      es liest `cfm-editor.js`/`cfm-monitor.js` über die bestehende WebFig-Sitzung (`fetchFile` über
      `/jsproxy`, im Labor geprüft) vom Gerät und startet sie. Updates kommen mit `upload-seed.sh`.
      Dagegen: undokumentierte WebFig-Interna (Rückfall: Laden per REST nach der Anmeldung); der CAPsMAN
      braucht die Dateien auch, wenn er nicht der Manager ist.
    * **Userscript** (Violentmonkey/Tampermonkey): einmal `cfm.user.js` installieren, es blendet in jeder
      WebFig-Seite Knöpfe für Editor und WLAN ein, Updates per `@updateURL` aus dem öffentlichen Repo.
      Dagegen: Browser-Erweiterung nötig (DT3.1), Code aus dem Netz.
    * **Container auf dem Gerät** (RouterOS-Container bzw. „Apps“), der die Seite ausliefert und `/rest`
      durchreicht; im Browser nichts. Dagegen: Container-Paket und Speicher nötig (ein CRS328 im Einsatz hat 1,6 MB frei,
      hAPs knapp).
53. ~~**Gerätesuche `$cfmFind` und Lesezeichen „cfm-Monitor“**~~ (Wunsch des Nutzers, entschieden 2026-10-16) –
    *erledigt 2026-10-16 (DU1.4, Admin-Guide 8.10/8.11): `$cfmFind`, der bisherige interne Helfer heißt
    `$cfmIds`; Lesezeichen cfm-Monitor mit den Reitern WLAN und Suche. Offen: Test der Suche an einem
    Standort (Labor: e2e Schritt 14, Antworten eines Standorts per `data=`, Lesezeichen gegen die Labor-VM).* –
    Für den Betrieb: auffällige Geräte schnell finden, nach MAC, IP, Name oder Port bzw. AP/SSID/Signal.
    * **Entschieden:** Live-Suche am Manager, `$cfmFind <text>` (Teiltext über MAC, IP, Name, Port). Der
      Manager fragt die Geräte per ssh-exec ab (wie `$cfmSecretPush`); gesucht wird auf dem Gerät durch
      eine kleine lib-Funktion, ssh-exec stößt sie nur kurz an (lange Befehle: „action timed out“).
      Quellen: FDB (`/interface/bridge/host`), ARP/IPv6-Nachbarn der Router, DHCP-Leases und
      `leases.rsc`, Registrierungstabelle des CAPsMAN (AP, SSID, Signal, Rate). Den Endport bestimmt der
      Manager über die Uplinks (Ports mit Infrastruktur-Nachbarn aus `nb`/`$cfmLinks`, Port-Profile).
      Kein Verlauf und keine Tick-/Flash-Last – Verlauf liefert LibreNMS (54). Verworfen: Schnappschuss
      je Tick mit Index auf dem Manager, Python-Tool am Admin-PC, nur LibreNMS.
    * **Bedienung:** Terminal und ein Suchfeld im Lesezeichen, das `$cfmFind` per `:execute file=` auf
      dem Manager startet (wie der cfm-Editor). Das Lesezeichen „cfm-WLAN“ (DU2.2) heißt dann
      **„cfm-Monitor“** (`tools/editor/`, `install.html`, `build.py`, tools/README, Admin-Guide 8.10).
    * Grenzen: In Netzen mit fremdem DHCP (z.B. Fritz!Box) kennt cfm IPs nur aus der ARP-Tabelle eines
      eigenen Routers mit Adresse im VLAN, Namen nur aus `leases.rsc`. Rolle `ap` läuft im Labor nicht
      (CHR ohne Radios) – WLAN-Teil nur mit Hardware testbar.
<!-- -->
56. ~~**Vorhandene VLAN-Interfaces an Bridge und VLAN-ID übernehmen**~~ (entschieden 2026-10-17) – *erledigt
    2026-10-20 (DP1.3):* `$cfmVlanKey` sucht zuerst `vlan<VID>`, sonst ein VLAN-Interface auf der Bridge mit
    dieser VLAN-ID; die Rollen übernehmen es und benennen es um. Labor: `e2e.sh` Schritt 9. – `router`
    (`vlan:<VID>`) und `base` (MGMT-VLAN) übernehmen ein vorhandenes VLAN-Interface nur, wenn es schon
    `vlan<VID>` heißt. Heißt es anders (z.B. `GAST`, `IOT` aus einer Konfiguration von Hand), legt der
    Probelauf ein zweites Interface mit derselben VID auf der Bridge an (`neu: /interface/vlan vlan:<VID>`),
    der Apply scheitert oder doppelt das VLAN. Befund beim Router-Umzug eines Standorts: dort vorher
    von Hand umbenannt. Umsetzen: natürlicher Schlüssel `interface` + `vlan-id`, beim Übernehmen in
    `vlan<VID>` umbenennen (Verweise in RouterOS gehen über die ID, Adressen bleiben am Interface).
    Labor: `e2e.sh` mit einem vorher angelegten VLAN-Interface unter fremdem Namen, Probelauf zeigt
    „übernommen“, Apply ohne Duplikat, Adresse bleibt.
57. ~~**`wg-client-setup.sh` ohne `wireguard-tools`**~~ (Befund 2026-10-17) – *erledigt 2026-10-20:* `genkey`
    nimmt ohne `wg` OpenSSL (Weg wie unten); drei so erzeugte Schlüssel gegen eine eigene X25519-Rechnung
    und gegen RouterOS (öffentlicher Schlüssel eines `wireguard`-Interface) geprüft. – Das Skript bricht ohne `wg` ab,
    auf einem Admin-Rechner ohne root lässt sich das Paket aber nicht nachinstallieren. NetworkManager
    kann WireGuard selbst; nur die Schlüssel brauchen `wg`. Ersatz mit OpenSSL: privater Schlüssel =
    die letzten 32 Byte von `openssl genpkey -algorithm X25519 -outform DER`, Base64; öffentlicher
    über den PKCS#8-Kopf `302e020100300506032b656e04220420` + privater Schlüssel →
    `openssl pkey -inform DER -pubout -outform DER`, letzte 32 Byte. Am Standort so gemacht und
    gegen RouterOS geprüft (Handshake). Umsetzen: `genkey` und `connect` fallen auf OpenSSL zurück,
    wenn `wg` fehlt; `--keepalive` mit VRRP als Standard 25. *Nachtrag Code-Review 2026-10-20:* `connect`
    braucht `wg` gar nicht (nur `nmcli`), die Prüfung am Anfang verlangte es trotzdem – jetzt prüft das
    Skript `wg` nur noch bei `genkey`; `--keepalive` ist schon seit dem ersten Stand Standard 25. Offen
    bleibt nur der OpenSSL-Weg in `genkey`.
<!-- -->
59. ~~**NTP der Router**~~ (Code-Review 2026-10-20) – *erledigt am selben Tag (DN2.1):* `wan.ntp` (Text oder
    Liste), sonst `wan.dns`, sonst `0/1.pool.ntp.org`; mit `wan.dhcp` zusätzlich `use-peer-ntp`. Labor:
    `e2e.sh` Schritt 9, `e2e-vrrp.sh` Schritt 4. – Die Rolle `router` stellt ihren eigenen NTP-Client auf den
    DNS-Server aus dem Hostfile-Eintrag `wan` (`dns`), ohne ihn (auch bei `wan.dhcp`) fest auf
    `0.de.pool.ntp.org,1.de.pool.ntp.org`; `ntp` aus `global.rsc` und aus dem Hostfile gilt nur für
    Nicht-Router (Admin-Guide, Kapitel 4). Das setzt voraus, dass der DNS-Server auch NTP anbietet (ein
    DSL- oder Kabel-Router meist ja, ein öffentlicher DNS wie 1.1.1.1 nicht), und der Pool ist auf
    Deutschland festgelegt. Vorschlag: optional `"ntp"` im Eintrag `wan` (oder ein Schlüssel in
    `global.rsc`), sonst wie bisher; als Rückfall `pool.ntp.org` ohne Länderkennung; bei `wan.dhcp`
    `use-peer-ntp=yes` erwägen. Offen: wo der Schlüssel hingehört (Entscheidung).
60. ~~**`rsc-check.py` auf ein Overlay mit Exporten**~~ (Code-Review 2026-10-20) – *erledigt am selben Tag:*
    In einem als Verzeichnis übergebenen Overlay prüft es die Größe nur für Dateien, die `upload-seed.sh`
    hochlädt; Test in `tools/rsc-check-test.py`. – Die Regel `dateigroesse`
    (60 KB) gilt für jede `.rsc`-Datei. Liegen im Overlay Exporte als Notiz (z.B. `ist/<gerät>.rsc`, die
    `upload-seed.sh` gar nicht hochlädt), meldet `tools/rsc-check.py site-…/` sie als Fehler; die Vorlage der
    `STAND.md` (`new-site.py`) verlangt aber „ohne Fund“. Vorschlag: außerhalb von `cfm/work/` die Größe nur
    für Dateien prüfen, die `upload-seed.sh` hochlädt (oberste Ebene, `hosts/`, `roles/`, `lib/`, `meta/`),
    sonst höchstens als Hinweis.
61. ~~**Trennschwelle per access-list, auch mit FT**~~ (Wunsch des Nutzers, 2026-10-22; Anlass: Steering trennt
    FT-Clients nicht, 39/DW2.4) – *umgesetzt 2026-10-23 (DW2.5):* `steer` je Band mit `drop`/`join`/`hold`, zwei
    Regeln je Band für die Liste `cfm-wifi-<Band>g`, die RouterOS über einen datapath je Band füllt; isolierte
    VLANs ausgenommen. Labor `e2e.sh` (Objekte, Reihenfolge, Entfernen, Prüfungen); das Trennen von Hand an
    einem Standort erprobt (Liste, Hysterese, FT). Dort am 2026-10-24 mit dem Framework
    eingeschaltet (6 GHz −74/−68/60 s), Handregeln entfernt; **offen:** Wirkung über einige Tage auswerten. – Befund an einem Standort (18./19.10.): `steer` mit `kick` trennte einen
    Client ohne FT zuverlässig nach `after` + `kick`, ein Handy mit `ft-wpa3-psk` nie (18 min bei −88…−93 dBm);
    `minSignal` (access-list `reject`) griff bei einem Wechsel per FT nicht (Wechsel mit −83 bei Schwelle −80).
    Laut RouterOS-Doku prüft die access-list nur Verbindungen **laufend**, die eine Regel **angenommen** hat
    (`signal-range`, `time`), und trennt sie, wenn das Signal länger als `allow-signal-out-of-range` außerhalb
    liegt (Standard `0s`, `always` = nur bei der Anmeldung). Die Regel `wacl:min` lehnt nur ab – eine
    angenommene Verbindung unter der Schwelle trennt sie also nie. `interface` nimmt auch eine Interface-Liste.
    Idee: je Band (oder AP) eine `accept`-Regel mit `signal-range=<Schwelle>..0` und
    `allow-signal-out-of-range=<Zeit>` vor `wacl:min`, dazu `reject` darunter; `interface` = eine Liste der
    WLAN-Interfaces des Bands. Seit DW4.2 sind die Interfaces fest – der Grund aus DW2.4 („Interfaces der CAPs
    entstehen dynamisch“) fällt weg, solange alle Interfaces fest sind. **Offen, vor dem Bauen von Hand an
    der Hardware prüfen:** (1) ~~Wird eine per FT übernommene Verbindung überhaupt einer Regel zugeordnet und
    laufend geprüft?~~ *Ja (Test von Hand 2026-10-22, 7.24.5, CAPsMAN mit CAP auf 7.25beta5): nach FT-Wechsel
    viermal „disconnected, signal too weak“ ~20 s nach Unterschreiten der Schwelle, 0–4 s bis zur neuen
    Verbindung.* Weitere Befunde dabei: Die Regel verweist per ID auf das Interface – nach dem Provisionieren
    (auch der eigenen Radios) zeigt sie ins Leere (`*90`), der Apply muss sie also jedes Mal nachführen; jede
    Änderung an der access-list prüft alle Verbindungen neu und trennt Clients, die dann unter eine
    `reject`-Regel fallen („access-list changed“). Ob 802.11v-Vorschläge des Steerings (`period`/`count`) vor
    der Trennung einen Wechsel bewirken, wird an dem Standort gemessen (selbst gewechselt vs. getrennt).
    (2) Wirkt eine Regel mit `interface=<Liste>` am CAPsMAN auf die Interfaces der CAPs (`wacl:min` am
    CAPsMAN wirkt dort)? *Mit einzelnem Interface ja (getestet an einem CAP-Interface), mit Liste ungeprüft.* (3) Trennt sie hart – ohne vorherige 802.11v-Vorschläge, auch wenn kein besserer AP
    da ist (Randbereiche, siehe 39). Vorab-Test ohne Framework am CAPsMAN, z.B.
    `/interface/wifi/access-list add interface=<AP>-6g signal-range=-72..0 allow-signal-out-of-range=20s
    action=accept comment=test place-before=0`, Client mit FT dorthin wechseln lassen und entfernen. Im Labor
    nicht prüfbar (CHR ohne Radios).
<!-- -->
64. ~~**„Erledigt“-Meldung für RouterOS-Versionen – Rest**~~ – *umgesetzt 2026-11-05 (Nachtrag DU4.2):* Ist keine
    Meldung offen, aber ein Gerät älter als die zuletzt gesehene Version, öffnet der nächste Tick sie wieder. Labor:
    `e2e.sh` Schritt 14f.
66. ~~**Bandbreitenlimit je Zone/VLAN (Gast-WLAN)**~~ (Wunsch des Nutzers, 2026-10-28) – *umgesetzt am selben Tag
    (DR2.7):* `vlans.rsc` → `"limit"="50M/10M"` (ganzes Netz, PCQ teilt gleich auf) und/oder `"limitClient"` (je
    Client, eigene PCQ-Typen); Fasttrack-Ausnahme je Netz (`src-`/`dst-address` vor der Fasttrack-Regel); gilt für
    allen gerouteten Verkehr des Netzes. `/queue/type` kennt kein `comment` → `cfmByName` (Schlüssel = Name
    `cfm-…`). Labor siehe DR2.7; auf Hardware am 2026-10-28/29 bestätigt (Gast-WLAN, DR2.7), Rest unter „Noch nicht
    mit echter Hardware getestet“. – *Anlass:*
    An einem Standort kommt ein Gast-WLAN (eigenes VLAN, Zone `guest`, Policy `"guest"="*wan"`, isoliert) dazu,
    das nur Internet bekommt und in der Bandbreite begrenzt sein soll. Bis das umgesetzt ist, läuft es ohne Limit.
    Das Framework kennt bisher keine Queues.
    * **Hindernis Fasttrack:** Die Rolle `router` setzt im `forward`-Block `fasttrack-connection` für alle
      `established,related` (`roles/router.rsc`, nach der `cfm-mgmt`-Regel). Fasttrack-Verbindungen umgehen
      Simple Queues und Queue Trees – eine begrenzte Zone muss davon ausgenommen sein, z.B. eine
      `accept`-Regel `established,related` mit `in-interface-list`/`out-interface-list` `Z-<zone>` vor dem
      Fasttrack (die Listen gibt es schon), oder Fasttrack nur für `connection-mark=!cfm-limit`. Die
      L3-Hardware-Offload ist auf Routern ohnehin aus (DR1.2) – die Last trägt die CPU; auf einer CRS418
      (Router + CAPsMAN) messen.
    * **Datenmodell (in der Session entscheiden, ≥ 2 Varianten vorlegen):** Feld an der VLAN-Zeile in
      `vlans.rsc`, z.B. `"limit"="20M/5M"` (Download/Upload aus Sicht der Clients). Offen: Limit **je Client**
      (PCQ, `pcq-rate` mit Klassifizierung `dst-address`/`src-address`, optional Gesamtgrenze `max-limit`) oder
      **gesamt für das Netz** (eine Simple Queue `target=<Netz>`) – oder beides (`"limit"` gesamt,
      `"limitClient"` je Client). Ggf. `burst`. Gilt nur für Zonen mit Router-Interface (nicht `l3=no`).
    * **Umsetzung:** Rolle `router` rendert `/queue/type` (PCQ je Richtung) und `/queue/simple` mit cfm-Tag
      (`$cfmEnsure`, Reconciler räumt ab, wenn `limit` wegfällt); bei VRRP auf jedem Router (nur der Master
      leitet weiter, schadet nicht). Reihenfolge der Simple Queues beachten (erste passende gewinnt; fremde
      Queues des Standorts nicht verdrängen). `$cfmCheck`: Syntax von `limit`, Warnung bei Zone ohne
      Router-Interface. Gilt das Limit auch für Verkehr zwischen Zonen (z.B. Gast → nichts, IoT → Broker)? Für
      Gast egal (nur `wan`), allgemein entscheiden.
    * **Labor:** `e2e.sh` – Queues/Typen und Fasttrack-Ausnahme vorhanden, nach Entfernen von `limit`
      aufgeräumt; Durchsatz messen (z.B. `/tool/bandwidth-test` oder `fetch` einer großen Datei zwischen zwei
      CHR durch den Router, mit und ohne Limit) – Messweg im Labor gibt es noch nicht. Gegenprobe: andere Zonen
      bleiben im Fasttrack.
    * **Doku:** DECISIONS (neue Nummer), Admin-Guide (`vlans.rsc`-Tabelle, Aufgabenliste „Gast-WLAN
      begrenzen“), danach am Standort im VLAN des Gast-WLANs einschalten (Site-Daten, Release).
<!-- -->
69. ~~**DNS-Selbstbedienung – Rest**~~ – *umgesetzt 2026-12-20 (DN3.2.1, Admin-Guide 8.14):* Anmeldung per https unter
    `self.name` (A-Eintrag auf `self.addr`, zweiter Name im Zertifikat der Router, Signer `extra_names`; http für die
    Zonen zu, sobald das Zertifikat ihn trägt); befristete Freischaltungen reicht der annehmende Router per REST an die
    anderen weiter. Labor `e2e.sh` 14n, `e2e-vrrp.sh` 15; Hardware 2026-12-24 mit vier Routern bestanden, 2026-12-28 mit nur einem (TEST-STATUS). Früher: `www-ssl` für die
    Anmeldung; befristete Freischaltung auch auf den anderen Routern (VRRP-Wechsel).
70. ~~**Umlaute im Syslog**~~ – *umgesetzt 2026-11-01 (DU3.4):* Log-Meldungen (`:log`, `$cfmLog`, `$cfmWarn`,
    `:error` des Agenten, Bootstrap) in ASCII, `rsc-check` Regel `log-ascii`; Labor-Greps angepasst; `e2e.sh` 405 grün. –
    Befund 2026-11-01 – RouterOS 7.25 ersetzt beim Remote-Logging jedes Nicht-ASCII-Byte
    durch `?` („Pr??fung ??? Ende“, Mitschnitt; ROUTEROS-QUIRKS.md, Hardware). cfm-Meldungen enthalten Umlaute und
    Gedankenstriche („Apply vN fehlgeschlagen“ ist lesbar, „übersprungen“ nicht). Idee: Log-Texte des Agenten und
    der Rollen auf ASCII umstellen (ue/ae/oe, `-`), zumindest die Meldungen ab Schwere warning. Entschieden: ASCII für alle
    Log-Meldungen.
71. ~~**Dateiinhalte im Syslog**~~ – *umgesetzt 2026-11-01 (DU3.4):* `$cfmRelease`/`$cfmRollback` kopieren per
    `/file/copy` (wird nicht protokolliert), `$cfmRekey` eines Managers exportiert den Host-Key je User neu statt ihn
    per `/file/add` zu schreiben; `e2e.sh` 14g/14h prüft beides im RAM-Log von cm1/cm2; `e2e.sh` 405 grün. – Befund
    2026-11-01: Nicht Skript-Quelltext, sondern `/file/add contents=` des Release-Archivs (64 Dateien) – ein Release
    erzeugte auf dem Manager ~1070 Zeilen/~750 KB in einer Minute (Graylog). Geheime Felder schwärzt RouterOS
    (Test: User, PPP-Secret, SNMP-Community, WLAN-Security, WireGuard), Dateiinhalte nicht – beim Manager-Rekey
    wäre der private SSH-Schlüssel im Syslog gelandet (an diesem Standort lief seit dem Syslog keiner).

76. ~~**Umschaltbaren Port aus Home Assistant schalten, Zustand anzeigen**~~ – *umgesetzt 2026-11-06 (DP1.4.1),
    Labor `e2e.sh` 456 von 456, am Standort bestanden 2026-11-07 (v102):* Der Reset-Taster des hAP be³ Media löst
    unzuverlässig aus (normaler Druck 0 von 5, kräftiger 6 von 8) und meldet nichts zurück. Geräte mit `portSwitch`
    öffnen die API für `capsmanApi.from` wie der CAPsMAN, HA schaltet mit `tools/home-assistant/cfm_port.py` und
    liest den Zustand aus `<cfm>/port-<name>.txt`; jeder Wechsel geht als `ev` `port` an den Webhook
    ([home-assistant.md](home-assistant.md), Abschnitt 8). Am Standort: Schalten aus HA in beide Richtungen,
    Meldung am Webhook ([TEST-STATUS.md](TEST-STATUS.md#bestanden)).
77. ~~**Hostnamen am Manager ohne Groß-/Kleinschreibung**~~ – *umgesetzt 2026-11-08 (DM1.3), Labor `e2e.sh` 461
    von 461:* Befund am Standort 2026-11-07: `$cfmPlan host=hap-flur` → „unbekannter Host“, das Inventar kennt
    `hAP-Flur`. `$cfmHostName` (`mgr-core`) löst `host=` (auch `name=`, `sw=`, `ap=`) über `$cfmLower` zum Namen
    im Inventar auf; alle Befehle mit Hostnamen nutzen ihn, danach gilt nur der Inventarname (Pfade, Hostfile,
    Meldungen). `$cfmEnroll` und `$cfmRegister` nennen eine abweichende Schreibweise. `$cfmCheck` lehnt Namen ab, die
    sich nur in der Schreibweise unterscheiden. Labor: Plan/Show/Audit/Push mit `SW1`/`Sw1`, Kollision im Check.
78. ~~**Manager-Bibliothek beim Release aus `work/` laden**~~ – *umgesetzt 2026-11-16 (DM1.4):* `cfm-mgr` lud nur
    die installierten Skripte `cfm-mgr-*`; nach einem Framework-Update liefen Prüfung, Probelauf und das erste
    Release mit dem alten Code (Admin-Guide 8.1, mehrfach vergessen: v95, v110), `tools/upload-seed.sh` schlug
    ausgerechnet `cfm-mgr` vor. Jetzt lädt der Lader nach den installierten Skripten jedes abweichende oder neue Modul
    aus `work/lib/` (`$cfmMgrFromWork`) und nennt es. Nach einem Rollback auf dem Manager (Apply-Fehler oder Watchdog:
    `bad` neuer als `v` im Agent-Zustand) bleibt `work/lib/` ungenutzt, `$cfmRelease` warnt und läuft trotzdem
    (Nutzer). Der Hinweis von `upload-seed.sh` stimmt damit wieder. Labor: `e2e.sh` Schritt 17.
82. ~~**WLAN-Schild im cfm-Editor**~~ – *umgesetzt 2026-11-16 (DT3.4.1):* Knopf „WLAN-Schild“: SSID aus der
    neuesten Version, Passphrase der SSID oder ein PPSK-Eintrag aus dem Vault (Nutzer), Vorschau als A4-Blatt wie
    `tools/wifi-sign.py`, Druck über den Druckdialog als PDF; fehlt die Passphrase, nennt die Seite den
    `$cfmSecret`-Befehl und sperrt den Druck. Eigener QR-Encoder `tools/editor/cfm-qr.js` (kein CDN), Test
    `tools/editor/cfm-qr-test.py` (gjs erzeugt, libzbar dekodiert; Version 1–40, Umlaute, alle Masken). Im Browser
    mit nachgebildeter REST-API geprüft (Firefox headless: Vorschau, Druckansicht, QR aus dem Screenshot dekodiert);
    auf dem echten Manager steht der Test aus.
83. ~~**`$cfmCheck` im Terminal ohne Ausgabe**~~ – *umgesetzt 2026-11-16 (DG2.4.1):* Befund beim Rollout an beiden
    Standorten (2026-11-13): `$cfmCheck` gab nur `{"err"=…;"warn"=…}` zurück, im Terminal erschien nichts, auch bei
    Fehlern. Jetzt gibt es Warnungen, Fehler und „Prüfung: N Fehler, M Warnungen“ selbst aus und liefert das Ergebnis
    weiter zurück; `$cfmRelease`, `$cfmPlan` und der Editor („Prüfen“) übergeben `quiet=yes`. Die Prüfung heißt intern
    `$cfmCheckRun`. Labor: `e2e.sh` Schritt 7 (Ausgabe ohne `:put`, `quiet=yes` still).
86. ~~**`upload-seed.sh`: Hinweis im Übergang auf DM1.4**~~ – *umgesetzt 2026-11-16:* Befund vom selben Tag: Das Skript
    schlug nach dem Upload `/system script run cfm-mgr` vor; auf einem Manager ohne den neuen Lader lädt das die alten
    Module. Jetzt fragt es per `ssh` (dieselben Optionen wie `sftp`, `BatchMode`), ob der installierte `cfm-mgr`
    `cfmMgrFromWork` enthält: ja → `cfm-mgr`, nein → `/import cfm/work/lib/<modul>.rsc` je geändertem Modul (Admin-Guide
    8.1, Übergang); scheitert `ssh`, nennt es beide Fälle. Test: `tools/upload-seed-test.py` (nachgebautes `ssh`).

87. ~~**Kanal-Pool 5 GHz in der Vorlage**~~ – *umgesetzt 2026-11-16 (DW3.6, Nutzer):* Befund vom selben Tag: Die
    Vorlage mischte 5180–5240 (23 dBm) und 5745–5825 (in DE 14 dBm), RouterOS wählte an einem Standort zweimal den
    oberen Bereich. Jetzt 5180–5240 und DFS 5500–5580/5660–5700 mit Begründung im Kopf von `wifi.rsc`, die Variante
    ohne DFS auskommentiert darunter; Admin-Guide (WLAN) ergänzt. `$cfmCheck` gibt bei DFS-Kanälen in Pool oder `radios`
    einen Hinweis aus (neue Stufe, zählt nicht als Warnung; auch im Editor). Offen auf Hardware: 80 MHz auf 5660–5700
    ([TEST-STATUS.md](TEST-STATUS.md#offen-auf-hardware)).

72. ~~**Band je AP abschalten, Antennengewinn je AP**~~ – *umgesetzt 2026-11-16 (DW3.7, Nutzer):* Nach der
    Pegelmessung (`antenna-gain` wirkt an der CRS418 nicht, `tx-power` schon) statt `antennaGain` ein Schlüssel
    **`txPower`** je AP und Band (dBm am Anschluss, 1–30), dazu in `radios` je AP ein **Pool** (Liste) oder **`"off"`**
    (Regel `action=none` am CAPsMAN, Radio am AP aus; eigene Radios des CAPsMAN-Geräts schaltet der Apply ab). `$cfmCheck`:
    Frequenzen im Band, `txPower`-Bereich, Warnungen bei „alle Bänder off“ und `txPower` an einem abgeschalteten Band,
    Zigbee/Thread-Überdeckung für jede Frequenz eines Pools; `$cfmShow` nennt beides. Labor: `e2e.sh` Schritt 14.
    Offen auf Hardware ([TEST-STATUS.md](TEST-STATUS.md#offen-auf-hardware)). Frühere Fassung unten.

84. ~~**Weitere SSIDs im lokalen Fallback neu lösen**~~ – *umgesetzt 2026-11-16 (DW1.12, Nutzer):* Befund vom selben
    Tag: RouterOS nimmt im Fallback die Slaves des CAPsMAN außer Betrieb. Jetzt je Fallback-SSID und Radio ein eigener
    lokaler virtueller AP `fb-<key>-<Radio>` (dauerhaft angelegt, normal aus); das Skript `cfm-fallback` (Rumpf
    `lib/ap.fbwatch.rsc`, Feature-Modul, alle 10 s) schaltet sie nach zwei Takten ohne CAPsMAN ein und beim
    Wiederverbinden sofort aus und trägt danach `cfm-iso` nach (an jedem AP mit isolierten VLANs). `slaves-static`
    schaltet cfm ab. Kanal im Fallback unverändert (CAC auf DFS hingenommen). `$cfmCheck` warnt bei `fallback` mit
    `switch`. Labor: `e2e.sh` Schritt 14c. Hardware-Test offen (74 a).
85. ~~**Alte virtuelle APs am CAP aufräumen**~~ – *umgesetzt 2026-11-16 (DW1.12, Nutzer):* Ist `slaves-static` aus,
    entfernt die Rolle `ap` statische virtuelle APs mit `master-interface`, deren Kommentar nicht mit `cfm` beginnt –
    nicht im Apply, der `slaves-static` abschaltet, nicht auf dem CAPsMAN-Gerät; der Probelauf nennt sie. Ohne
    `slaves-static` entstehen keine neuen mehr. Hardware-Test offen (74).

40. ~~**Lokaler Fallback der APs: weitere SSIDs**~~ (DW1.6) – *erledigt 2026-11-18 (DW1.12, Hardware):* An einem
    Standort (CRS418 als CAPsMAN, zwei hAP ax², 7.25, v40) senden im Fallback beide `fb-guest-…` (2,4 GHz ~33 s, 5 GHz
    nach der CAC ~83 s nach dem Abriss), Laptop mit fester BSSID an beiden, Lease im Gast-VLAN, Internet; Rückkehr ohne
    Aussetzer. Die Isolation nach der Rückkehr folgte mit 94. Frühere Fassungen unten.
74. ~~**Hardware-Test WLAN nach den Fixes vom 2026-11-04**~~ – *erledigt 2026-11-28 (Hardware an beiden Standorten):*
    Am zweiten Standort (hAP be³ als CAPsMAN, fünf APs, 7.25.2): Fallback der Gast-SSID mit Rückkehr, auch wenn sie am
    CAPsMAN ausgeschaltet ist; Isolation im Fallback, nach dem Einschalten (`cfm-iso` nach 9 s) und zwischen zwei Gästen
    am selben und an verschiedenen APs (die Schlussregel `drop` des Blocks verwirft die Antwort am AP des Empfängers);
    PPSK mit normaler Passphrase (VLAN der SSID) und eigener (VLAN des Eintrags), fünf AP-Wechsel ohne FT mit
    gleichbleibendem VLAN und Lease; `$cfmSecretPush` trennt keine Clients. Befund: Secret vor dem Release erreicht den
    neuen Eintrag nicht (TODO.md, Bekannte Fehler). Frühere Fassungen unter [Frühere Fassungen](#frühere-fassungen).
    Text bis dahin:

74. **Hardware-Test WLAN nach den Fixes vom 2026-11-04 – Rest** (bestanden an beiden Standorten, siehe
    [DONE.md](DONE.md#frühere-fassungen) und [TEST-STATUS.md](TEST-STATUS.md#bestanden)): am zweiten Standort ein
    PPSK-Client mit eigener Passphrase, der bei bestehender Verbindung den AP wechselt (SSID ohne FT) – bleibt das
    VLAN des Eintrags?

94. ~~**Gast-Isolation nach dem Wiederverbinden und im Fallback**~~ – *erledigt 2026-11-23 (DW1.12.2, Hardware v42):*
    `cfm-fallback` gleicht `cfm-iso` in jedem Takt ab. Test an einem AP per Bridge-Filter (3 min): Fallback-SSIDs an
    nach ~20 s, bei der Rückkehr beide Gast-Slaves in derselben Sekunde in `cfm-iso` („nachgetragen (cfm-fallback)“),
    Verweise auf die vorher neu angelegten Interfaces entfernt. Befund vom 18.11.: Der 5-GHz-Gast-Slave entsteht erst
    nach der CAC und stand bis zum Agent-Lauf (bis 15 min) ohne Isolation. Text bis dahin:

  * **94 – Gast-Isolation nach dem Wiederverbinden und im Fallback** (*umgesetzt 18.11. abends, DW1.12.2, Labor;
    Hardware offen, Testplan in TEST-STATUS*): `cfm-fallback` trug `cfm-iso` nur zwei Takte nach dem Verbinden nach – der
    Gast-Slave am 5-GHz-Radio entsteht erst nach der CAC und blieb bis zum Agent-Lauf (bis 15 min) offen, die `fb-…`
    im Fallback ebenso. Jetzt Abgleich in jedem Takt.

97. ~~**5-GHz-Steering erreicht das Handy nicht**~~ – *erledigt 2026-11-28 (Hardware, zweiter Standort, Ursache am
    Client):* Samsung-Handys (One UI) stellen 802.11v je SSID selbst ab, wenn sie ein Kompatibilitätsproblem mit dem
    Router vermuten: Einstellungen → Verbindungen → WLAN → Intelligentes WLAN → Connectivity Labs (versteckt, erscheint
    nach mehrfachem Tippen auf die Versionsnummer) → „Enhanced Wi-Fi compatibility“, Abschnitt „BTM compatibility
    detected“: je SSID „BTM option changed“ (Schalter an) bzw. „Default BTM option“. Mit Schalter an meldet das Handy
    für die SSID kein BSS Transition – RouterOS schickt dann weder Vorschläge noch kickt es (zwei Tests unter der
    Schwelle ohne eine Zeile); passend dazu fehlte das BTM-Bit in den gezielten Probes (62). Wahrscheinlicher Auslöser:
    6 GHz mit `transition-request-count=unlimited` am 2026-11-08 – Vorschläge alle 5 s über 10 h, alle ignoriert;
    seitdem bekam das Handy keine mehr. Schalter aus, WLAN neu verbunden: binnen 2 min ein Steering-Kick auf 6 GHz und
    `all 3 transition requests sent` auf 5 GHz, das Handy wechselte 1 s später per FT. Folgen: Admin-Guide 8.16
    (Hinweis), `count` begrenzen statt `unlimited`; ob Samsung den Schalter wieder umstellt, beobachtet der Standort.
    Text bis dahin:

  * **97 – 5-GHz-Steering erreicht das Handy nicht** (*Befund 21.11. aus den Dauermessungen, Test offen*): Ein Samsung
    S24U (`ft-wpa3-psk`) lag am 20.11. 44 min am Stück unter `threshold` −74 (5-s-Proben −75 … −86) – im Debug-Puffer
    keine einzige Zeile `transition requests`, kein Kick. In allen Messungen seit 26.10. bekam es auf keinem Band
    Vorschläge (nur „0 transition requests sent“ als Kandidat auf 6 GHz), andere Clients schon (Laptop ohne FT:
    Vorschläge und Kick auf 5 GHz; ein OnePlus mit FT: Vorschläge auf 2,4 GHz). Vermutung: Das Handy meldet kein BSS
    Transition (802.11v) – RouterOS schickt dann nichts, und der Kick trennt FT-Clients ohnehin nicht (DW2.5). Test vor
    Ort: Handy und Laptop nebeneinander unter der Schwelle, Puffer live mitlesen, dazu ein Mitschnitt am Funk (62). Bestätigt sich das, hilft bei
    solchen Clients nur die Trennschwelle (`drop`/`join`/`hold`) auch auf 5 GHz.

99. ~~**Flottenzustand für Home Assistant**~~ – *erledigt 2026-11-26 (DU4.5, Labor `e2e.sh` 14c und 18):* Der Primary
    schreibt in `$cfmNotifyTick` (auch ohne `notify.url`) den Zustand als JSON in den Quelltext des Skripts `cfm-fleet`
    (nie ausgeführt), nur bei einer Änderung: je Gerät stumm (seit), Ring, Soll/Ist, Apply, RouterOS-Version,
    `rosNeu`, Update, beim CHR-Manager die Lizenz; dazu die offenen Meldungen, ohne Summen (Nutzer). Der Lese-User aus
    `capsmanApi` steht jetzt auch auf den Managern. `tools/home-assistant/cfm_fleet.py` fragt alle Manager per API und
    nimmt den neuesten Stand; in HA ein `command_line`-Sensor mit Attributen (`home-assistant.md` 9). Erst als Datei
    `state/fleet.json` gebaut – über die API kommt `contents` nur bis 4 KB (ROUTEROS-QUIRKS). Hardware offen: der
    Sensor in der echten HA. Text bis dahin:

  * **99 – Flottenzustand als JSON für Home Assistant** (Idee des Nutzers, 2026-11-25, nach dem Muster von `$cfmNetbox`,
    DT2.3): HA bekommt heute nur Ereignisse per Webhook (`$cfmNotify`, DU4.1) und live über die RouterOS-API
    Clients, SSID und Port (6.7–6.9, `cfm_ssid.py`, `cfm_port.py`; die bleiben live, ein Export wäre zu alt). Ein
    dauerhafter Zustand fehlt. Vorschlag: Der Manager schreibt in `$cfmNotifyTick` (rechnet die Zustände ohnehin)
    zusätzlich `state/fleet.json` mit je Gerät: erreichbar/stumm (seit), Release und Ring (Soll/Ist, Apply
    ok/Fehler), RouterOS-Version und offenes Update, Lizenz, offene Meldungen aus `meta/notify.dat`; dazu Summen
    (z.B. „3 Geräte nicht aktuell“). Nur schreiben, wenn sich etwas ändert (Flash). HA liest die Datei mit dem
    vorhandenen Lese-User über die API (Client aus `cfm_ssid.py`, neues Hilfsskript `cfm_fleet.py`, Ausgabe für
    `command_line`-Sensoren mit `json_attributes`) oder per REST, falls `www-ssl` an ist. Zu klären vor dem Bau: welche
    Sensoren HA wirklich braucht, Zugriff auf Dateien über die API mit `read`-Gruppe (Größe, `contents`),
    Standby/Backup-Manager (Datei nur auf dem Primary; HA fragt die Manager-VIP oder beide). Ersetzt nichts
    Vorhandenes (`$cfmStatus`, `netzplan.*` bleiben für die Konsole). Kommt ein zweites Python-Tool dazu, das die
    Manager-JSONs liest, wandert das Einlesen (Zahlen aus `:serialize`, `[]`) aus `tools/netbox-abgleich.py` in ein
    gemeinsames `tools/cfm_state.py`.

100. ~~**Von BPDU-Guard gesperrte Ports melden**~~ – *erledigt 2026-11-26 (DU4.4, Labor `e2e.sh` 18):* Der Agent meldet
    inaktive Bridge-Ports, die BPDU-Guard gesperrt hat (`bpdu`), `$cfmStatus` zeigt `BPDU!` mit Warnung und Abhilfe,
    `$cfmNotify` meldet `bpdu:<gerät>`, `netbox-abgleich.py` nennt den Port als Abweichung. Fehlende Port-Profile:
    `upload-seed.sh --site` nennt Profile der Vorlage, die der `profiles.rsc` des Overlays fehlen; die Fehlermeldung
    „unbekanntes Port-Profil“ verweist auf `profiles.rsc` (Admin-Guide 4). Hardware offen: ein echter BPDU-Fall. Text
    bis dahin:

  * **100 – Von BPDU-Guard gesperrte Ports melden** (Hardware, Pilot-Standort 2026-11-25): Ein NAS mit Virtual Switch (STP)
    an einem `access`-Port war wochenlang offline, ohne dass es auffiel – der Port stand nur als inaktiv in
    `/interface/bridge/port` („BPDU guard changed port role to disabled“), das Log reichte nicht mehr so weit zurück.
    Vorschlag: Der Agent meldet inaktive Bridge-Ports mit `bpdu-guard=yes` im Status (`bpdu`), `$cfmStatus`/`$cfmNotify`
    warnen („Port gesperrt (BPDU-Guard), Profil `vport`?“), `netbox-abgleich.py` nennt sie statt „nicht in der Bridge“
    (dort Export-Zeile eines inaktiven Ports prüfen). Lösung im Fall: Profil `vport:<vid>`, Port einmal aus/an.
    Nebenbefund: `vport` fehlte in der `profiles.rsc` der Site (älter als die Vorlage) – `$cfmCheck` könnte auf
    Profile der Vorlage hinweisen, die der Site fehlen.

101. ~~**Onboarding: `device-mode` prüfen**~~ – *erledigt 2026-11-26 (DO1.9, Labor `e2e-onboard.sh fresh devmode` 20/20):*
    Die Probe liest `/system/device-mode`; sperrt er `fetch` oder `scheduler` (oder ist das Gerät `flagged`), wartet
    die Sitzung im Status `devmode` mit Anleitung (Warnung im Log, Meldung `onboard`, Zeitfenster einmal neu) und probt
    alle 2 min neu, bis jemand am Gerät freigibt. `$cfmEnroll` nennt die Freigabe bei „not allowed by device-mode“.
    Hardware offen: ein neues Gerät im Modus `home` mit Taster. Text bis dahin:

  * **101 – Onboarding: `device-mode` prüfen** (Hardware, 2026-11-25, neuer hAP ax² mit 7.25.2): Neue Geräte kommen im Modus
    `home`, der `/tool/fetch` und den Scheduler sperrt; das Onboarding lief bis zum Enroll und scheiterte dort mit
    „Agent-Installation fehlgeschlagen: not allowed by device-mode“. Freigabe nur am Gerät
    (`/system/device-mode/update mode=advanced`, dann Mode-/Reset-Taster oder Strom aus), danach reichte
    `$cfmEnroll`. Vorschlag: In der Probe des Onboardings `device-mode` lesen und bei `home` (bzw. ohne `fetch`/
    `scheduler`) sofort mit Anleitung abbrechen; Admin-Guide 7.1 um den Schritt ergänzen.

103. **Dateinamen der Geräte klein schreiben** – *abgeschlossen 2026-12-25: beide Standorte auf 0.9.2, Umstieg samt Skript entfernt (DG1.10).* – *umgesetzt 2026-11-30 (DM1.3.1, Admin-Guide 8.23, Labor `e2e.sh`
    14q)*: Pfade unter `state/`, `meta/keys/`, `work/hosts/` aus `$cfmLower`, ohne Rückgriff auf die alte
    Schreibweise; Umstieg einmal mit `tools/lower-names.sh`. Offen: Umstieg am zweiten Standort (Hardware); der
    erste brauchte keinen (2026-12-01: alle Namen schon klein, Release ohne Befund).
105. ~~**Tabellenköpfe der Manager-Befehle**~~ – *erledigt 2026-12-02 (Nachtschicht, DU1.6, Labor `e2e.sh` 3):* Die
    Kopfzeilen von `$cfmStatus`, `$cfmChannels`, `$cfmLinks`, `$cfmFind` und `$cfmTlsStatus` baut `$cfmHead`: normale
    Schreibweise mit Umlauten, fett per ANSI wie in RouterOS, Breite in Zeichen. `color=no` lässt die Escapes weg; der
    cfm-Editor ruft „Status“ und „Kanäle“ damit auf (Nutzer). Einheiten: `$cfmChannels` Spalte `dBm` (2026-12-01).
    *Anlass (Nutzer, 2026-12-01):* Großgeschriebene Spaltenköpfe lesen sich schlecht; dieselben Ausgaben landen auch im
    Editor und in Skripten, die kein Terminal erkennen.

106. ~~**Erstes Release des Frameworks**~~ – *erledigt 2026-12-08:* `0.9.0` als GitHub-Pre-Release (Tag `v0.9.0`,
    Archive je Sprache, DT1.3 mit der Prüfliste am ersten Standort 6.–8.12.); [RELEASE.md](RELEASE.md) ist seitdem die
    Checkliste für jedes Release.
    (Nutzer, 2026-12-01; *geplant fürs Wochenende 5./6.12.2026*): Vorschlag der
    Nachtschicht vom 1./2.12. in [RELEASE.md](RELEASE.md) (Versionsschema, Checkliste, offene Fragen: Lizenz – das Repo
    ist öffentlich und hat keine, Vorschlag MPL-2.0 –, Sprache) als Grundlage – Versionsschema und Tag, Release-Notes aus DONE/DECISIONS,
    Voraussetzungen (RouterOS-Version, Labor grün, Hardware-Stand aus TEST-STATUS), Prüfung auf Standortdaten
    (`site-*` nur lokal), was ein Release enthält (Repo-Stand, `git archive`, Upload per `upload-seed.sh`) und was
    bewusst offen bleibt (TODO-Übersicht). *Vorbereitet 2./3.12. (DG1.5): `$cfmVersion` mit Git-Stand in `$cfmStatus`,
    `tools/release-check.py`, Entwurf [release-notes/0.9.0_de.md](../release-notes/0.9.0_de.md). Entschieden 3.12.
    (DG1.6): SemVer, erstes Release `0.9.0` als Pre-Release, Lizenz MPL-2.0 (`LICENSE`, `CONTRIBUTING.md`);
    Sprache (DG1.7): `0.9.0` überwiegend deutsch, zweisprachig bis `1.0.0` (108). Entschieden 4.12. (DG1.8): für
    Dritte gepflegt, Namen bleiben (Projekt `mikrotik-fleetmanager`, darin `cfm`). Offen: Tag.*
107. ~~**Lesezeichen des cfm-Editors an der Grenze**~~ – *erledigt 2026-12-03 (DT3.1.4):* `install.html` bietet
    den Editor nur noch über das Lade-Lesezeichen „cfm“ an; `build.py` prüft für ihn nur die Fassung fürs Gerät.
    cfm-Monitor und cfm-DNS behalten ihr vollständiges Lesezeichen.

108. **Doku und Framework zweisprachig (englisch/deutsch) bis `1.0.0`** – *abgeschlossen 2026-12-25, Rest (Code-Kommentare) als 133.* (Nutzer, 2026-12-03, DG1.7;
    *entschieden 5.12., DG1.7.2: IDs `cfm-XXXnnn` mit Maschinenwerten `:wert` direkt dahinter, Quelle nur mit
    Schlüsseln, Generator Pflicht, benannte Platzhalter, `0.9.0` schon zweisprachig – Umsetzung Nachtschicht 5./6.12.*). Schema
    (4.12. umgestellt): `docs/en/` und `docs/de/` mit gleichen englischen Dateinamen, in der Wurzel `<name>.md`
    englisch und `<name>_de.md` deutsch, gegenseitig verlinkt; neue Dokumente ab sofort so (erledigt:
    `CONTRIBUTING.md`). Vorher zu klären und umzubauen:
    * **Doku:** Reihenfolge (README, Admin-Guide, RELEASE und Release-Notes zuerst; DECISIONS, TODO, DONE,
      TEST-STATUS als Arbeitsprotokolle eher nur deutsch oder nur englisch?). *Entschieden 4.12. (DG1.7.1): Der
      Admin-Guide bleibt eine Datei je Sprache und wird zuerst übersetzt; `tools/doc-sync.py` verfolgt beide
      Fassungen abschnittsweise per Hash (gleiches Gerüst aus nummerierten Überschriften, `docs/i18n-sync.json`,
      Warnung im pre-commit-Hook, `release-check.py --release`). Erfasst: Admin-Guide (`docs/de/`,
      `docs/en/`; *4.12. vollständig übersetzt, alle 83 Abschnitte bestätigt*), CONTRIBUTING. Feste Begriffe: [GLOSSARY.md](../GLOSSARY.md).*
    * **Framework:** Meldungen im Log, `$cfmCheck`, `$cfmStatus`, Hilfe der Manager-Befehle, Web-Oberflächen
      (Editor, Monitor, cfm-DNS, WLAN-Schild). *Entschieden 4.12. (Nutzer, DG1.7):* Sprache je Site über zwei
      Varianten der Dateien aus einem Release-Skript, der Admin installiert eine davon; keine Config-Option. Quelle
      (*Nutzer 4.12.*): Schlüssel im Code, Texte in einer zentralen Tabelle je Sprache; das Release-Skript setzt die
      Texte beim Erzeugen ein (auf dem Gerät kein Nachschlagen). Bei Log-Meldungen ist das Kürzel der Schlüssel.
      Eigene Feature-Module dürfen eine eigene Tabelle mitbringen. Zu klären beim Bau: Platzhalter für Werte in
      Meldungen, wie
      `upload-seed.sh` und `$cfmMgrFromWork` die Variante wählen (auch ohne Release, direkt aus Git), Prüfung auf
      fehlende Übersetzungen, Web-Oberflächen. *Nutzer 4.12.:* Die englische Doku zitiert Meldungen und Ausgaben schon
      englisch (Hinweis oben im Guide), jedes Paar stand in GLOSSARY.md („Framework output“, *seit 5.12. ersetzt durch die Tabellen `cfm/i18n/` und den Katalog `docs/<sprache>/messages.md`, DG1.7.2*) – Quelle
      der englischen Tabelle. Schlüssel und Feldnamen der Site-Daten sind schon englisch; deutsche
      Werte in der Vorlage (z.B. Zonennamen) sind kein Breaking Change (DG1.6), nur Doku.
    * **Kürzel für Log-Meldungen** (*entschieden 4.12., DG1.7*): jede Meldung beginnt mit einem festen,
      maschinenlesbaren Kürzel, gleich in beiden Sprachen; der Text dahinter ist frei. Zu klären: Format (Vorschlag:
      Bereich und Nummer, z.B. `[APL012]`), Liste der Kürzel in der Doku, `$cfmLog` nimmt Kürzel und Text getrennt,
      `rsc-check.py` prüft, dass keine Meldung ohne Kürzel bleibt. Bestehende Auswertungen (Log-Präfixe der Firewall
      wie `cfm-drop6f`, Felder, die `tools/` oder Home Assistant lesen) bleiben fest. Kann schon vor der
      Übersetzung kommen.
    * **Code-Kommentare:** englisch umschreiben oder deutsch lassen? (Betrifft keine Nutzer, aber Beiträge.)
    * Was Befehlsnamen oder die Schreibweise der Site-Daten ändert, vor `1.0.0` erledigen (danach Breaking Change,
      DG1.6). Die Kürzel vor `1.0.0` einführen, damit Auswertungen ab dann darauf bauen können; Meldungstexte und
      Vorlage lassen sich auch später übersetzen.
    * *Entschieden 5.12. (Nutzer, DG1.7.2):* Maschinenwerte und Werkzeug-Optionen (auch NetBox) englisch, Soll/Ist
      = `intended`/`live`; Tabelle mit Umlauten, Generator schreibt `:log`/`:error` in ASCII um. Umgesetzt 5.12.
      (DG1.7.2 „Umgesetzt“). **Für 0.9.1 (Nutzer 5.12.):** NetBox-Seite – Custom Fields `cfm_ist_*` (Daten in
      NetBox, Umbenennen braucht eine Migration), JSON von `netbox-abgleich.py --json` (`bereich`, `art`, `objekt`;
      Werte `abweichung`/`hinweis`/`info`) und Plan-Datei, Dateinamen `netbox-abgleich.py`/`-uebernahme.py`.
      *Entschieden 6.12. (Nutzer):* Custom Fields umbenennen mit Migration (`cfm_live_ros`, `cfm_live_seen`,
      `cfm_live_neighbor`; `netbox-import.py --live` legt die neuen an, übernimmt die Werte, löscht die alten),
      Werkzeuge `netbox-compare.py`, `netbox-import.py`, `netbox-adopt.py` (alte Namen als Weiterleitung mit
      Warnung bis 1.0.0), Version bleibt `0.9.1` (alte Namen gehen mit Warnung weiter). Dazu in 0.9.1: übrige
      Werkzeuge übersetzen, Doku englisch (ROUTEROS-QUIRKS, RADIUS, NETINSTALL, TEST-STATUS, tools/README), 109.
    * *Aus der Umstellung (Nachtschicht 5./6.12.), erledigt 5.12. (Stand vorher, portSwitch und Vorlage bleiben):* deutsche Maschinenwerte und Namen, die
      Code, Home Assistant oder Werkzeuge lesen (nicht nur der Nutzer): portSwitch-Zustände `normal`/`alt`/`toggle`
      (Hostfile-Schlüssel `alt`, Skripte `cfm-port-<nm>-alt`), Plan-Namen `breit`/`robust` von `$cfmWifiScan`,
      Schlüssel von `cfm-fleet` (`stumm`, `seit`, `soll`, `ist`, `lizenz`, `meldungen`, `geraete`), Webhook-`ev`
      `stumm`/`lizenz`, Dateien `netzplan.md/.dot/.csv` mit CSV-Kopf `geraet_a;port_a;…`, Lease-Protokoll (`LEASE`,
      `RELEASE`, `ERGEBNIS fehler: …`), Beispielwerte der Vorlage (`drucker`, `gast`, `kameras`). Umbenannt (nur vom
      Nutzer aufgerufen): `$cfmSniff dauer=` → `duration=`. Link-Zustände in `$cfmLinks`/CSV jetzt englische Codes
      (`new`, `missing`, `external`, `oneway`), Anzeige übersetzt. Werkzeuge: übersetzt `upload-seed.sh`,
      `pull-site.sh`, `lower-names.sh`, `new-site.py` (STAND.md-Vorlage je Sprache), `wifi-sign.py`,
      `pcap-ziele.py` (Option `--list` neben `--liste`; *seit 2026-12-17 `pcap-targets.py`, der alte Name leitet bis 1.0 mit Warnung weiter*), `wg-client-setup.sh`, `upgrade-mirror.py`; noch deutsch die NetBox-Werkzeuge
      (dazu deutsche Optionen `--schreiben`, `--lesend`, `--unsicher`, `--ist`, `--plan-uebernehmen`,
      `--ueberschreiben`, `--plan-speichern`: englische Namen als Alias?), wlan-btm, cert-signer,
      home-assistant (Fehlermeldungen), pve, cfm-git-sync sowie die Entwicklerwerkzeuge (rsc-check, release-check,
      doc-sync, feature-module, i18n.py, chr-lab). Dateiname `STAND.md` bleibt in beiden Sprachen. Doku englisch:
      README, CONTRIBUTING, Admin-Guide, home-assistant, Release-Notes; offen bis `1.0.0` ROUTEROS-QUIRKS, RADIUS,
      NETINSTALL, TEST-STATUS, tools/README (chr-lab/README englisch, deutsch `README_de.md`; Arbeitsakten DECISIONS/TODO/DONE bleiben deutsch).
      doc-sync warnt bei home-assistant über Codeblöcke, die sich nicht nur in Kommentaren unterscheiden – dort
      absichtlich (übersetzte Entitätsnamen). Code-Kommentare deutsch (neue englisch).
    * **Texte zur Entscheidung (Nachtschicht 5./6.12.):** *deutsch:* Log-Texte mischen Umlaute (94 Einträge mit
      Flag `L`) und Umschrift `ae/oe/ue` (88, wegen DU3.4 „Log nur ASCII“) – Vorschlag: Tabellen einheitlich mit
      Umlauten, der Generator schreibt `L`-Texte in `.rsc` beim Bauen in ASCII um; Befehls- und Skriptnamen wie
      `cfm-reprov-alle` stehen in Meldungen beider Sprachen (siehe Liste oben). *englisch:* `enrolled`/`Enroll` in den
      Onboarding-Meldungen (ONB033–036, APL014) neben „adopt“ aus GLOSSARY – Befehl heißt `$cfmEnroll`, Vorschlag:
      „enrolled“ für den Befehl lassen, im Fließtext „adopt“; „Secret push“ als fester Begriff in GLOSSARY
      aufnehmen; die WLAN-Schild-Überschrift (EDT096) ist absichtlich zweisprachig.
109. ~~**Bridge-Port nach Profilwechsel neu in den Switch-Chip laden**~~ – *erledigt 2026-12-06 (DP1.5, Labor), Hardware
    offen ([TEST-STATUS.md](TEST-STATUS.md#offen-auf-hardware)).*
    (Hardware 2026-12-05, hAP be³ Media, QCA-8386,
    7.25.2; [ROUTEROS-QUIRKS.md](ROUTEROS-QUIRKS.md#auf-hardware-verifizierte-routeros-eigenheiten)): Nach `access:177` →
    `hybrid:177` per cfm-Editor verwarf der Chip an einem Kabel-Port getaggte Frames, obwohl Bridge-Port und VLAN-Tabelle
    stimmten; erst ein Aus/Ein des Bridge-Ports half. Vorschlag: Hat der Apply (Rolle `base`) an einem Bridge-Port mit
    `hw=yes` `pvid` oder `frame-types` geändert, den Port nach der VLAN-Tabelle kurz `disable`/`enable` – nur bei
    echter Änderung, nie bei jedem Apply. Zu klären:
    * Nur Profilwechsel oder auch neue VLANs auf bestehenden Trunks? Nur QCA-8386 bzw. be³ Media (nach
      `/interface/ethernet/switch` `type` einschränken) oder alle Switch-Chips?
    * Uplink bzw. Port der Management-Verbindung: Aus/Ein unterbricht den Weg zum Manager und löst RSTP aus – als
      Hintergrund-Job (`:execute`) zuletzt, oder dort nur warnen?
    * Dock-Umschaltung (`lib/base.portsw.rsc`): trennt bisher nur den Link (`/interface disable`, 3 s) – reicht das,
      oder auch dort den Bridge-Port? (Nutzer: läuft meist ohne angesteckten Laptop, bisher unauffällig.)
    * *Entschieden 6.12. (Nutzer):* nur bei Änderung von `pvid`/`frame-types` (nicht bei neuen VLANs auf Trunks),
      an allen Bridge-Ports mit `hw=yes` (unabhängig vom Chip), am Port der Management-Verbindung nicht schalten,
      nur warnen. Dock-Umschaltung bleibt.
    * *Umgesetzt 6.12. (Nachtschicht, Branch dev-0.9.1, DP1.5):* `roles/base.rsc` schaltet nach der VLAN-Tabelle,
      Meldungen `SYS018`–`SYS021`, nur cfm-geführte Ports (zur Bestätigung); Labor `e2e-mlag.sh` 12 (Client-Port
      schaltet), `e2e.sh` 14 (Gateway- und Manager-Weg nur Warnung). Offen:
      Hardware.
    * Nachstellen an einem be³ Media mit freiem Kabel-Port: access → hybrid per Release,
      getaggt testen (Bridge-Host-Tabelle je VID), dann Link-Flap gegen Bridge-Port-Aus/Ein; 7.25.1 gegen 7.25.2;
      ggf. an MikroTik melden. Im CHR-Labor (kein Switch-Chip) nur der Code-Pfad prüfbar.
110. ~~**Kurzer Master-Ausflug lässt DHCP und WireGuard auf dem Backup an**~~ – *erledigt 2026-12-08 (DR1.5.1, Labor),
    Hardware offen ([TEST-STATUS.md](TEST-STATUS.md#offen-auf-hardware)).*
    (Labor 2026-12-06, `e2e-vrrp.sh` deutsch
    in Lauf d der Nachtschicht 0.9.1, CHR 7.25.2, zwei Labore parallel; Belege `~/messung/2026-12-06/lab-d/`):
    Schritt 6 schaltet den Uplink von r1 ab. cm1 (Priorität 180) wird um 08:12:03 in allen VLANs Master und in derselben
    Sekunde wieder Backup (r2, 190) – der Ausflug, den DR1.5 abfängt (`on-master` wartet 5 s und prüft `running`). In
    VLAN 10, 30, 40 wirkte das, in VLAN 20 (WAN-VLAN, dazu `wg-admin` und `wg-site-*`) nicht: um 08:12:08 gingen
    `wg-admin` und `wg-site-site2` hoch, `dhcp20` ist an, obwohl cm1 Backup ist (`running=false`) – also war `running`
    um 08:12:08 noch bzw. wieder wahr, ein zweiter Wechsel steht nicht im Log. Um 08:12:06 meldet cm1 „bridge RX looped
    packet“ mit der VRRP-MAC von VLAN 20 (00:00:5e:00:01:14) an ether3. Folge: zwei DHCP-Server im LAN, zwei Tunnel
    (Prüfungen „DHCP nur auf r2/r1“, „Tunnel nach dem Umschalten“, „Standort-Zustand“ rot), bis zum nächsten Wechsel.
    Nicht in den VRRP-Läufen von 0.9.0 (2×) und in VRRP englisch dieser Nacht (2×; im ersten ein anderer, einmaliger
    Fehlschlag in Schritt 10: „r2 idempotent: add=8;rem=3“, VMs danach neu aufgesetzt, nicht untersucht). Auch der
    LAN-Client bekam seine Lease von cm1 (DHCP-Server .253). Vorschlag zur Entscheidung: `on-master` prüft
    nach der Wartezeit zusätzlich, ob kein anderer Master zu hören ist, oder `on-backup` läuft nach 5 s noch einmal
    (Abschalten ist ungefährlich); dazu prüfen, wann RouterOS `running` am VRRP-Interface zurücksetzt.
    *Entschieden 2026-12-07 (Nutzer), umgesetzt in der Nachtschicht 7./8.12. ([DR1.5.1](DECISIONS.md#dr1.5.1)):*
    `on-backup` läuft nach 7 s noch einmal, wenn das Interface dann nicht Master ist. Labor: `e2e-vrrp.sh` 210/210
    (7.12. abends, CHR 7.25.2). Offen: Hardware (erstes Release startet die VRRP-Interfaces einmal neu).
111. ~~**Kleinigkeiten aus der Prüfliste 0.9.0**~~ – *erledigt 2026-12-08 (DR2.5.2, Labor), Hardware offen
    ([TEST-STATUS.md](TEST-STATUS.md#offen-auf-hardware)).*
    (Hardware 2026-12-06, erster Standort, Framework 0.9.0-dev, 7.25.2; alle
    schon vor 0.9.0 vorhanden oder ohne Folgen für den Betrieb, deshalb nach 0.9.0 in 0.9.1):
    * **`$cfmStatus`:** Bei eingetragenen, nicht aufgenommenen Geräten steht in der Spalte „Ist“ ein einzelnes `v`
      (Präfix ohne Versionsnummer). Vorschlag: `-` wie in „Zuletzt“. *Umgesetzt 2026-12-08.*
    * **`$cfmPlan`:** Die Prüfungen am Manager schreiben „Warnung: cfm-CHK…“, die Warnungen aus dem Probelauf am Router
      „WARNUNG cfm-X…“ – einheitlich ein Präfix. Dieselbe Sache steht zweimal (CHK010 am Manager, XST003 am Router:
      Standort ohne `pubkey`); XST003 erscheint dabei in der Konsole in ASCII („Schluessel“), weil der Text mit
      Flag `L` beim Bauen umgeschrieben wird (DG1.7.2) – im Probelauf ist es aber Konsolenausgabe. Vorschlag: im
      Probelauf die Warnungen des Routers weglassen, die der Manager schon gemeldet hat, oder die Konsolenfassung
      mit Umlauten ausgeben. *Umgesetzt 2026-12-08 (Nutzer: beides):* ein Präfix „Warnung: “ (APL900 wie CHK062);
      `$cfmPlan` lässt Router-Warnungen weg, deren Prüf-ID `$cfmCheck` schon gemeldet hat (XST003/CHK010,
      RTR003/CHK034, RTR004/CHK044, RTR005/CHK040, WIF034/CHK154); `$cfmLog`/`$cfmWarn` bekommen beim Bauen keine
      Umschrift mehr, sie setzen zur Laufzeit selbst um (`$cfmAsc`), der Probelauf zeigt Umlaute (DG1.7.2,
      `rsc-check` log-ascii nur noch für `:log`). Labor: `e2e-vrrp.sh` (Probelauf r1 mit Standort ohne `pubkey`).
    * **`$cfmChannels`:** Ein abgeschaltetes WLAN-Interface ohne cfm-Kommentar (Rest eines MLO-Tests, `mld1`)
      erscheint als Zeile ohne Band und Kanal. Vorschlag: Interfaces ohne Kanal bzw. abgeschaltete weglassen oder als
      „aus“ kennzeichnen. *Umgesetzt 2026-12-08:* Radio ohne Kanal steht mit „aus“ in der Spalte Kanal, ohne Leistung
      und ohne Prüfung auf gleiche Kanäle; Hardware offen.
    * **`cfm-drop6`:** Ein Gerät im Client-VLAN sendet alle 10 min UDP von seiner Link-Local-Adresse an `ff02::1`
      (Port 53805); jeder Router loggt das. Zur Entscheidung: Multicast an `ff02::/16` vor der Log-Regel still
      verwerfen (wie MNDP, UDP 5678), oder loggen lassen, weil selten und damit auffällig. *Umgesetzt 2026-12-08
      (Nutzer: still verwerfen, DR2.5.2):* `fw6` verwirft `ff02::/16` nach MNDP und vor dem Log; Labor `e2e.sh`
      Schritt 2, Hardware offen.
113. ~~**Konfigurations-Wizard für neue Standorte**~~ – *erledigt 2026-12-06 abends (Branch `dev-0.9.1`; DT2.10, DT2.11,
    DO2.3; Admin-Guide 6.11; Labor `e2e-wizard.sh` 24/24):* `tools/wizard/site-wizard.html` (einzelne Datei, ohne Netz,
    de/en) schreibt Netz, VLANs, Geräte mit Topologie, Hostfiles mit Trunks und `links`, WLAN und Extras als ZIP mit
    `wizard.json` und `ONBOARDING.md` (Reihenfolge nach 6.4 und Kabelbaum, Befehle je Gerät für neu, Bestand mit und
    ohne Reset). Bestand aus `/export terse` oder NetBox (`tools/netbox-export.py`, Custom Script *cfm-Export*);
    `tools/new-site.py --from` erzeugt dasselbe in Python (`tools/sitewizard.py`, Paritätstest
    `tools/wizard/wizard-test.py`). Befund im Labor: `policy` und `trunk-ap` müssen auf die Zonen der Site gekürzt
    werden. Offen als eigener Punkt: 114 (Warteschlange am Manager). Text bis dahin:

  113. **Konfigurations-Wizard für neue Standorte** (Nutzer 2026-12-06, für 0.9.1; DT2.10, DT2.11, DO2.3): Neue Nutzer
      schreiben die lokale Site für ein frisches Deployment nicht mehr von Hand aus den Beispieldaten, und das Onboarding
      der Geräte wird geplant – automatisch in geeigneter Reihenfolge oder manuell in einem laufenden Gerätepark.
      * **Form:** lokale HTML-Seite `tools/wizard/site-wizard.html` (offline, ohne Python), erzeugt ein ZIP mit
        `site-<name>/` (Site-Daten, `meta/inventory.rsc`, `hosts/`, `lang`, `STAND.md`, `bootstrap-manager.rsc`,
        `ONBOARDING.md`) und den Antworten als `wizard.json`; eine `wizard.json` lässt sich wieder einlesen.
      * **Umfang:** Netz und MGMT-VLAN, VLANs, Manager, Admin, `mgmtExtra`, Geräte (Name, Rolle, Ring, IP, Modell),
        Topologie (je Gerät Uplink-Port und Gegenstelle), Hostfiles, Router/WAN, WLAN (Land, SSIDs). Weitere Funktionen
        als Hinweis mit Kapitel im Admin-Guide; einfache Felder (Syslog, Benachrichtigung, SNMP) gleich im Wizard.
      * **Zwei Generatoren:** `tools/new-site.py --from wizard.json` erzeugt dasselbe in Python; ein Paritätstest
        vergleicht beide. Später prüfen, ob der JS-Generator durch `new-site.py` ersetzt werden kann.
      * **Bestand:** Der Wizard schlägt `/export terse` der Geräte oder einen NetBox-Export als Quelle vor, sonst fragt
        er alles ab. NetBox-Export als JSON aus einem Modul, das als Custom Script und als `tools/netbox-export.py`
        läuft.
      * **Plan:** je Gerät neu (Onboarding 7.1), Bestand mit Reset, Bestand ohne Reset (7.3) oder außerhalb von cfm;
        Reihenfolge entlang des Baums, `$cfmOnboard sw=… port=…` bzw. `manual=yes`.
      * **Tests:** Browser-Test (Firefox headless), Paritätstest mit `new-site.py`, e2e im CHR-Labor (Site aus einer
        `wizard.json` der Labortopologie, Plan in der erzeugten Reihenfolge).

115. ~~**Befunde der Hardware-Prüfung 0.9.0**~~ – *erledigt 2026-12-07 nachts (Nachtschicht, Branch `dev-0.9.1`;
    Labor `e2e-onboard.sh`, `e2e-vrrp.sh`; Release-Notes 0.9.1 „Behoben“):* sechs Fehler aus der Prüfliste am ersten
    Standort (Framework 0.9.0-dev `5307d00`, RouterOS 7.23.1/7.25.2), drei davon als bekannte Fehler in 0.9.0:
    * **Lease an andere MAC** (7.12. 00:04): `leases.rsc` `alt` .114 → `neu` .114 mit neuer MAC – zwei der
      VRRP-Router `already have static lease with this IP address`, Rollback mit Neustart. `roles/router.rsc` entfernt
      eine cfm-Lease mit derselben Adresse und anderer MAC vor dem Anlegen (`cfm-RTR006`); gleiche MAC übernimmt
      `$cfmEnsure` wie bisher. Labor: `e2e-vrrp.sh` Schritt 13.
    * **Onboarding an einem Access-Port** (6.12. 23:11): BPDU-Guard sperrte die Werks-Bridge (RSTP) des hEX S, nach
      dem Bootstrap fehlte MGMT am Port. `$cfmOnboard` fragt den Switch, ob der Port das MGMT-VLAN getaggt führt, und
      lehnt sonst ab (`cfm-ONB101`); Admin-Guide 7.1 (Trunk-Profil, LAN-Port für Router an `ether1`). Labor:
      `e2e-onboard.sh` Schritt 3 (Ablehnung), Schritt 2 Werks-Bridge mit RSTP.
    * **Umlaute im Log:** `cfm-DNS010` „f\C3\BCr“ (6.12.), `cfm-ONB092`/`ONB066`/`NTF004` „best??tigt“ (7.12.). Der
      Generator setzt nur Tabellentexte direkt im Log-Aufruf um; Texte aus Variablen nun über `$cfmAsc`
      (`lib/mgr-core.rsc`), die DNS-Zeile mit den Texten im Log-Aufruf. *Nachtrag 7.12. morgens (Nutzer: in 0.9.1
      beheben):* Durchsicht aller 35 Tabellentexte mit Umlaut, die in einer Variablen landen – echte Log-Wege noch
      `cfm-APL020` (Fehlerfänger des Agents), `XTL008`, `ONB032`, `ROS016`, `ROS029`. `$cfmAsc` steht nun auch in
      `agent.rsc` (alle Geräte), `$cfmLog`/`$cfmWarn` und der Fehlerfänger schreiben um; `tools/i18n-test.py` prüft
      beide Kopien gegen `ASCII_MAP`. Im Labor zuerst wirkungslos: RouterOS verstümmelt Array-Schlüssel aus
      Escape-Bytes (ROUTEROS-QUIRKS), jetzt Liste von Paaren.
    * **Ablage im RAM** (7.12.): `flash` meldet `/file` als Typ `disk` (hEX S 7.23.1, hEX RB750Gr3 7.25.2), cfm prüfte
      nur `directory` – Zustand, `pre.backup`, Downloads und Schalterstände lagen im RAM. Agent und Probe nehmen beide
      Typen, der Agent zieht um (`cfm-APL073`: `state.json`, `post.json`, `port-*`/`ssid-*`/`wifi-local.txt`), der
      Manager liest `flash/cfm/out` zuerst. Labor: `e2e-onboard.sh` Schritt 6 (tmpfs-Disk `slot=flash`).
      *Nachtrag (Nutzer):* auch der Manager – `$cfmMB`, `cfmBkSsh`, `roles/manager.rsc` und `$cfmSniff` nehmen
      `flash/cfm` bei beiden Typen; ein Altbestand unter `cfm/` (Inventar dort, keins unter `flash/cfm`) bleibt, weil
      die Geräte über den beim Enroll gespeicherten Pfad holen, und warnt (`cfm-MGR068`). Labor: Schritt 8.
    * **SNMP SHA256 vor 7.25** (7.12., hEX S 7.23.1): `input does not match any value of authentication-protocol` →
      Rollback → nach dem Neustart fehlte die Ablage (s.o.) → Neustart-Schleife alle 15 min. `lib/base.snmp.rsc` lässt
      die Community unter 7.25 weg (`cfm-XSN002`). Labor: CHR 7.23.1, 7.24, 7.24.2, 7.25.2 gegeneinander;
      `e2e-onboard.sh` Schritt 7.
    * **Probe ohne Update** (7.12.): Uhr des hEX S auf 2026-06-01, Update-Prüfung `cert not valid (before …)`, die
      Probe meldete `update=error …`, der Manager ging still weiter. Die Probe stellt die Uhr auf das Datum des Managers
      (`@DATE@`/`@TIME@`), eine gescheiterte Prüfung meldet `cfm-ONB100`. Labor: `e2e-onboard.sh` Schritt 2/4.
116. ~~**cfm-Editor: abgelaufene Anmeldung zeigt leere Dateien**~~ – *erledigt 2026-12-07 (Browser-Test), am Standort
    offen ([TEST-STATUS.md](TEST-STATUS.md#offen-auf-hardware)).*
    (Nutzer 2026-12-06, erster Standort, für 0.9.1): War die
    Anmeldung des Lesezeichens abgelaufen, stand die Dateiliste links noch da, beim Anklicken einer Datei blieben aber
    das Editor-Feld und die Titelzeile darüber (Dateiname, drei Knöpfe) leer, ohne jeden Hinweis (aufgefallen bei
    der Suche nach einem Eintrag in einer `post.rsc`). Soll: Das Lesezeichen erkennt die abgelaufene Anmeldung und
    startet sie neu, mindestens aber eine deutliche Warnung statt leerer Inhalte. Zu klären:
    * Was liefert RouterOS-REST in diesem Fall genau (401, leere Antwort, Weiterleitung auf die Anmeldeseite)?
    * Kann Strg+S in diesem Zustand eine Datei mit leerem Inhalt überschreiben? Falls ja, Speichern sperren.
    * Gleiches Verhalten in cfm-Monitor und cfm-DNS prüfen.

    *Umgesetzt 2026-12-07 (Branch `dev-0.9.1`):* Laborbefund 7.25.2: Mit falschen oder nicht mehr gültigen Daten
    antwortet REST `401` ohne `WWW-Authenticate`, der Browser fragt nicht selbst; der Editor schrieb den Fehler nur
    in die Ausgabe unten. Ungültig werden die gemerkten Daten durch ein neues Passwort, einen gesperrten User oder
    einen Tippfehler in der Anmeldung eines anderen cfm-Lesezeichens (die XHR-Anmeldung ersetzt sie,
    [ROUTEROS-QUIRKS](ROUTEROS-QUIRKS.md)). Jetzt: Anmeldung über der Ansicht, danach läuft der Aufruf weiter, der
    Inhalt des Editors bleibt; Abbrechen zeigt rot „Nicht angemeldet“ mit Knopf. Fehler beim Öffnen stehen rot über
    dem Editor. Strg+S konnte nichts Leeres schreiben (der Fehler kam vor dem Speichern) – aber `/file/get` liefert
    für eine leere Datei `[]`, und der Editor nahm jede Antwort ohne `ret` als leeren Inhalt: Jetzt gilt nur `[]`
    oder `{ret}`, leer gelesen bei einer Datei mit Inhalt ist ein Fehler, HTML statt JSON auch, und leeren Inhalt
    über eine Datei mit Inhalt speichert er nur nach Rückfrage. cfm-Monitor ging schon zur Anmeldung zurück, cfm-DNS
    jetzt auch (`DNU110`). Offen: einmal am Standort ansehen.
117. ~~**Eigene DNS-Einträge zentral**~~ – *erledigt 2026-12-07 (DN3.3, Labor), Umzug am ersten Standort offen
    ([TEST-STATUS.md](TEST-STATUS.md#offen-auf-hardware)).*
    (Nutzer 2026-12-07, für 0.9.1, DN3.3): Anlass waren die `/ip/dns/static`-Einträge
    je Router in einer `post.rsc` (erster Standort, drei Router; ein neuer Name dreimal von Hand). Soll:
    eine Liste in `dns.rsc` für alle möglichen DNS-Server, A, AAAA und CNAME. *Umgesetzt 2026-12-07:* `records`,
    Modul `lib/base.dnsrec.rsc`, Prüfung `$cfmCheckDnsRec`, Admin-Guide 4.8. *Labor bestanden 2026-12-07:*
    `e2e-vrrp.sh` 14 (210/210, dabei zwei Befunde behoben: `0.0.0.0`/`::` nimmt RouterOS nicht an → CHK232;
    `match-subdomain` fehlt im `get`, wenn aus → `$cfmSame`), `e2e.sh` 14s (Router immer, andere Geräte nur mit
    eigenem DNS-Server), `e2e-onboard.sh` 9. Sperren nur über `adlists` (NXDOMAIN in `records` verworfen, Nutzer
    7.12.). Offen: Umzug der Einträge am ersten Standort (im selben Release aus den `post.rsc` löschen).
122. ~~**DNS zum anderen Standort über das VPN des Internet-Routers**~~ – *erledigt 2026-12-10 (DR4.3.2, Labor),
    Hardware offen ([TEST-STATUS.md](TEST-STATUS.md#offen-auf-hardware)).*
    (Nutzer 2026-12-10): Zwischen zwei Standorten mit LAN-LAN-VPN der Fritz!Boxen und vorbereiteter Standortkopplung
    (ohne `pubkey`) lösten Namen des anderen Standorts nicht auf, auch `dig @<Resolver-VIP> <name>` blieb ohne Antwort.
    Ursache: Das LAN des Internet-Routers ist das WAN der cfm-Router, die Input-Firewall nahm DNS am `WAN` nur aus dem
    WAN-Netz an; ohne `pubkey` fehlte außerdem die DNS-Weiterleitung. *Umgesetzt:* `"via"="wan"` je Standort
    (`roles/router.rsc` Freigabe udp/tcp 53 aus `nets` am `WAN`, `lib/router.site.rsc` Weiterleitung, `$cfmCheck`
    CHK233/CHK234, `$cfmShow` SHW071 ohne Routen-Vorschlag), Vorlage `wireguard.rsc`, Admin-Guide 8.17, Quirk zur
    Reihenfolge von `FWD`-Einträgen. *Labor:* `e2e-vrrp.sh` 5d **221/221** (RouterOS 7.25.2; Anfrage vom Internet-Router
    aus dem Standort-Netz beantwortet, aus einem anderen Netz nicht; mit `pubkey` keine Freigabe mehr, Hinweis CHK234).
120. ~~**`$cfmWifiScan` ohne `band=`: Hinweis auf den Standard**~~ – *erledigt 2026-12-13 (Labor `e2e.sh`, SCN053).*
    (Hardware 2026-12-08, erster Standort): Ein Tippfehler (`and=5`) startete still einen 2,4-GHz-Scan – RouterOS reicht unbekannte Parameter als lokale Variablen durch,
    eine allgemeine Prüfung ist nicht billig. Soll: Ohne `band=` eine Zeile „Band 2,4 GHz (Standard); 5/6 GHz:
    `band=5|6`“ vor dem Scan. Klein, nach Gelegenheit; Verhalten sonst richtig (Nutzer).
124. ~~**`$cfmWifiScan` 5 GHz: Leistungsabstand bis 23 dBm nicht als „angenommene Reserve“ zählen**~~ – *erledigt
    2026-12-13 (DW3.9.4, Labor), Hardware offen ([TEST-STATUS.md](TEST-STATUS.md#offen-auf-hardware)).*
    (Hardware 2026-12-13, erster Standort, `band=5 all=yes`): Ein Radio, das an der Grenze seines Kanals misst (cAP ax auf 5745: 8+6=14 dBm
    EIRP), bekommt den ganzen Abstand bis 30 dBm nur als Reserve mit 100 je dB (`la` in `mgr-scan5.rsc`). Ein
    DFS-Kanal kostet einen AP mit Fallback pauschal 2000. Folge: 5745 (1600) schlägt 5260/80 (700 + 2000), obwohl
    9 dB mehr EIRP (14 → 23) sicher sind, die schafft jedes Radio. Soll: Nur der Teil oberhalb von 23 dBm ist
    ungewiss (100 je dB), bis 23 gilt 300 je dB wie gemessen. Damit läge 5260 bei 2700 gegen 3400. Prüfen, ob der
    DFS-Malus von 2000 (= 20 dB) gegenüber der Leistung zu hoch ist. Labor: Fall „Radio an der SRD-Grenze“; Hardware:
    `$cfmWifiScan band=5 data=yes` auf den Daten vom 13.12. (`state/wifiscan.json`) neu bewerten.
    *Umgesetzt:* `lib/mgr-scan5.rsc` – misst ein Radio unter 23 dBm EIRP, zählt der Abstand bis 23 mit 300 je dB, erst
    darüber Reserve mit 100 je dB (Zeile SCN052); DFS-Malus bleibt 2000. *Labor:* `e2e.sh` (AP auf 5745 mit 8+6 dBm
    gegen 5180-Nachbarn → Vorschlag „wide“ auf 5260–5320/80), de und en je **657/657** (RouterOS 7.25.2).
125. ~~**Kern-Dateien schlanker**~~ – *erledigt 2026-12-15 anders als vorgeschlagen (DG1.9, Nutzer)* (Review für 1.0, 2026-12-15, Folgesitzung; zu 123): Die größten Dateien unter `work/`
    liegen gebaut bei rund 50 KB – `mgr-check.rsc` 50,7 KB, `mgr-core.rsc` 50,4 KB (de), `agent.rsc` 47,6 KB –, die
    Grenze von `/file get` und `$cfmRelease` ist 60 KB (`rsc-check` meldet ab 50 KB). Jede neue Funktion dort frisst den
    Rest. Vorschlag: selten genutzte Teile als Feature-Module (DG4.6) bzw. eigene `lib/mgr-*.rsc` auslagern (z.B.
    Archiv und Rollback aus `mgr-core`, Audit und Probelauf aus `agent`), lange Kommentarblöcke nach `docs/` (Kommentare
    zählen mit und gehen auf jedes Gerät). Ziel: unter 45 KB je Datei. Messen mit `tools/footprint.py`, danach Labor.
    *Umgesetzt:* `tools/upload-seed.sh` entfernt nach `rsc-check` in `lib/` und `roles/` Kommentare und Einrückung
    (`tools/rsc-strip.py`, Kommentarzeilen werden leer, die Zeilennummern bleiben; `--keep-comments` behält sie).
    Beispieldaten (de): lib + roles 786 → 530 KB, `mgr-core.rsc` 48,6 → 28,1 KB, `agent.rsc` 47,2 → 28,2 KB,
    Switch 188 → 130 KB. Mit Kommentaren gilt weiter die Grenze von 60 KB (`rsc-check`, `footprint.py`).
119. ~~**Labor-Skripte zweisprachig**~~ – *erledigt 2026-12-17 anders: Prüfnamen nur englisch (Nutzer)* (Nutzer 2026-12-08, nach 0.9.1, bekannter Fehler in 0.9.1): Die Namen der
    Prüfungen in `tools/chr-lab/e2e*.sh` sind deutsch, auch mit `CFM_LANG=en` (rund 1.000: `e2e.sh` ~300 `ok`/`bad`
    und ~400 `expect`, dazu vrrp, mlag, onboard, wizard); die geprüften Meldungen folgen schon der Sprache. Soll: Texte
    in die Tabellen (eigener Bereich), Ausgabe nach `CFM_LANG`; danach voller Laborlauf deutsch und englisch. Alle
    übrigen Werkzeuge sind seit 0.9.1 zweisprachig.
    *Umgesetzt:* rund 1.100 Schritte und Prüfnamen in `e2e.sh`, `e2e-vrrp.sh`, `e2e-mlag.sh`, `e2e-onboard.sh`,
    `e2e-wizard.sh` und `lab.sh` englisch; ersetzt nur die Texte von `step`/`ok`/`bad`/`expect`/`echo` (Abgleich der
    Zeilen ohne Texte), Muster auf Framework-Ausgaben, Testdaten und Zustandswerte (`an/aus`) bleiben. Kommentare
    bleiben deutsch (neue englisch). README des Labors de/en.
126. ~~**SSH-Host-Keys selbst pflegen statt Prüfung aus**~~ – *erledigt 2026-12-17 als Schalter `sshHostKeys` (DS1.5.1, Nutzer)* (Review für 1.0, 2026-12-15, Folgesitzung; DS1.5): Bootstrap
    und Rolle `base` setzen `known-hosts-validation=no`. Echtheit sichern bisher signierte Manifeste (DS1.2) und die
    Challenge-Response vor dem Secret-Push (DS1.4); ein Angreifer im MGMT-Netz kann sich aber als Manager ausgeben
    (Downloads scheitern dann nur an der Signatur) oder als Gerät (`ssh-exec` des Managers ohne Secrets). Verworfene
    Variante aus DS1.5 neu bewerten: Keys der Manager im Manifest, Geräte-Keys beim Enroll in `known-hosts`, Prüfung an.
    Vorher klären: Verhalten nach Reset/Neuinstallation (Prüfung steht dann auf `yes`), Backup-Manager, Onboarding.
    *Umgesetzt:* `"sshHostKeys"="pin"` (in 1.0 aus, später Standard): Geräte pinnen die Manager (Manifest `mk`), Manager
    die Geräte (`meta/hostkeys/`, sonst `meta/keys/`) und `hook.hostKey`; erster Kontakt über das Onboarding-VLAN und
    die Adresse beim Enroll; Rekey und `$cfmTrust` geben Schlüssel sofort weiter; privater Host-Key der Manager im
    Vault, `$cfmHostKeySave`/`$cfmHostKeyRestore`; `$cfmCheck` CHK239–243. Labor `e2e.sh` 14t, `e2e-onboard.sh pin`.
    Hardware offen (TEST-STATUS).
127. ~~**Home Assistant über api-ssl**~~ – *erledigt 2026-12-17 (DU2.1.1, Nutzer)* (Review für 1.0, 2026-12-15, Folgesitzung): `cfm_ssid.py`, `cfm_fleet.py` und
    `cfm_port.py` sprechen nur die API auf 8728 im Klartext; das Passwort des Users `homeassistant` geht beim
    `/login` unverschlüsselt durchs Netz. api-ssl gibt es mit den Zertifikaten aus DS3.6 schon (`tls.services`).
    Vorschlag: Option `"ssl": true` (Port 8729, Zertifikat gegen die System-CAs bzw. eine angegebene CA prüfen), in der
    Anleitung als Standard, sobald ein Standort `tls` hat; ohne `tls` ein Hinweis in `$cfmCheck`.
    *Umgesetzt:* `capsmanApi` `"ssl"="yes"` öffnet api-ssl (`sslPort`, 8729) nur für `from`, `"plain"="yes"` zusätzlich
    8728; ohne `ssl` wie bisher (Warnung `cfm-CHK246`), Vorlage `{"from"={};"ssl"="yes";"plain"="no"}`. Zertifikat aus
    `tls`, sonst selbstsigniert `cfm-api` (EC, ~1 s). Skripte: `"ssl"`, `"ca"`, `"fingerprint"` (auch je Host),
    `"verify": false`; Tests `cfm_ssid-test.py`, Labor `e2e.sh` (api-ssl auf 8728 des Labors, Fingerprint, cm2 mit
    eigenem Zertifikat, Rückweg). Admin-Guide 6.7, home-assistant 2/3.1/6. Hardware offen.
104. ~~**`$cfmWifiScan`: CAC eines DFS-Radios abwarten**~~ – *erledigt 2026-12-08 (DW3.9.3, Hardware bestanden)* (Hardware 2026-12-01, erster Standort, vier Radios; *umgesetzt in der
    Nachtschicht 1./2.12. (DW3.9.3, Labor; Hardware offen, TEST-STATUS):* Reihenfolge ohne DFS zuerst, CAC abwarten
    (90 s, Wetterradar 11 min), Messpunkt ohne Netze mit den Netzen der Nachbarn, Pool mit 5260–5320 in Vorlage und
    beiden Overlays, Vorschlag 5/6 GHz in `lib/mgr-scan5.rsc`. *Hardware bestanden 2026-12-08* (erster Standort, 0.9.0,
    Pool mit 5260–5320): ap2 ohne DFS zuerst, CAC an ap1/ap3 je 70 s abgewartet, das CAPsMAN-Radio (DFS) meldete 12
    Netze, „wide“ = laufender Plan. Ursprünglicher Befund:) Der Scan
    fragt die APs direkt nacheinander ab. Ein Radio auf einem DFS-Kanal startet nach seinem Scan neu und schweigt
    mindestens 60 s (CAC, 10 min auf Wetterradar) – die danach scannenden APs sehen es nicht: nach dem ersten AP
    (5660) fehlte er in allen späteren Messungen, der CAPsMAN sah einen AP auf 5500 nicht. Nach dem Scan eines AP auf
    DFS warten, bis `monitor` wieder `tx-power` zeigt (mit Obergrenze), dann den nächsten; Reihenfolge so, dass
    Radios ohne DFS zuerst scannen. Dazu klären: Das eigene Radio des CAPsMAN (CRS418, 5500 mit DFS) meldete beim Scan
    **0 Netze**, auch keine fremden – Folge der CAC, oder liefert ein eigenes Radio auf DFS beim Scan nichts? Folge im
    Vorschlag: Ein Messpunkt ohne fremde Netze sieht frei aus („breit“ legte den CAPsMAN auf 5180, wo die APs fremde
    Netze hören). Außerdem: Der Pool der Vorlage lässt 5260–5320 (DFS, 23 dBm) aus (DW3.6 ohne Grund) – mit vier APs,
    die sich hören, fehlt dadurch ein 80-MHz-Block; `all=yes` nahm ihn dazu. Pool der Vorlage ergänzen?
114. ~~**Onboarding-Warteschlange am Manager**~~ – *erledigt 2026-12-09 (DO2.4, Labor), Hardware offen (TEST-STATUS)* (Nutzer 2026-12-06, aus 113 abgetrennt, später): Der Manager arbeitet
    registrierte Geräte nacheinander ab (z.B. `$cfmOnboardQueue`) und schaltet den nächsten Port erst, wenn das
    vorige Gerät „ok“ meldet – Reihenfolge und Ports aus dem Onboarding-Plan des Wizards (DO2.3). Zu klären: Format der
    Warteschlange (Datei aus dem Plan oder Befehle), Verhalten bei Fehler/Timeout (anhalten oder überspringen),
    Zusammenspiel mit Releases während der Sitzung (DO1.6).
    *Umgesetzt 2026-12-09 (Nachtschicht für 1.0, DO2.4, Admin-Guide 7.1):* `$cfmOnboardQueue add|start|stop|skip|clear`
    in `lib/mgr-onboard.rsc` (Befehle oder CSV per `add file=`, Nutzer 9.12.; der Wizard schreibt ab zwei Geräten
    beides: Befehle in `ONBOARDING.md`, Liste als `onboarding-queue.csv`), Halt bei Fehler,
    Timeout und Abbruch, der Tick schaltet den Port neu um, solange das Werksgerät erreichbar sein muss (Releases
    während der Sitzung, Nutzer 9.12.). Labor `e2e-onboard.sh
    fresh queue` 52/52 (Nutzer, RouterOS 7.24.5, 2026-12-10, mit CSV und Neu-Umschalten); offen: Hardware.
112. ~~**NetBox: Kabel zu Geräten außerhalb von cfm, umschaltbare Ports**~~ – *erledigt mit 0.9.2 (2026-12-24), in 1.0* (Nutzer 2026-12-06, Prüfliste 0.9.0 am ersten
    Standort; DT2.3, DT2.7):
    * **Kabel:** `netbox-import.py` legt Kabel nur zwischen zwei Geräten im cfm-Inventar an. Sieht ein Router per
      LLDP/MNDP einen Host außerhalb von cfm (z.B. Proxmox-Host `host.example:lan`), bleibt es beim Hinweis „in NetBox
      kein Kabel (Gerät außerhalb von cfm)“. Vorschlag: Steht das Gerät schon in NetBox (ohne `cfm_role`) und hat es
      ein Interface mit dem gemeldeten Namen, legt der Import (`--write`, `--live --adopt-plan`) das Kabel an – nur bei
      eindeutigem Treffer (Name des Geräts bzw. erstes Label des DNS-Namens, genau ein Interface), beide Enden frei;
      sonst wie bisher Hinweis. Geräte selbst legt der Import nicht an (Typ, Rolle, Standort entscheidet der Admin).
      Zu klären: Nachbar ohne Identität (nur MAC, z.B. PC) – über die MAC am NetBox-Interface zuordnen? *Nutzer 2026-12-17: ja; Umsetzung
      auf `v0.9.2-dev` (auch für 1.0).*
    * **Abgleich, Kabel zu Fremdgeräten (Hardware 2026-12-06):** (a) Ein Kabel, dessen anderes Ende kein Interface
      ist (Rear-/Front-Port, z.B. weil der Gerätetyp den Anschluss als Rear Port anlegt), überspringt `netbox-abgleich.py`
      still – es bleibt der Hinweis „in NetBox kein Kabel“. Vorschlag: eigener Hinweis „Kabel endet an Rear Port …“.
      (b) Der Vergleich Nachbar ↔ Kabel ist wörtlich: LLDP meldet `host.example.org:lan`, in NetBox heißt das Gerät
      `host` und das Interface `LAN` – das wäre eine Abweichung. Vorschlag: Gerät über den vollen Namen oder das erste
      Label des DNS-Namens, Interface ohne Groß-/Kleinschreibung; dieselbe Regel für den Import oben.
      *Umgesetzt 2026-12-08 im Abgleich (Nutzer: einfache Teile in 0.9.1, DT2.7 Nachtrag):* (a) Hinweis `cfm-TNC099`
      „endet das Kabel an rearport …“ (REST und NetBox-Job), (b) Vergleich wie vorgeschlagen (`same_neighbor`). Für
      0.9.2: Kabel anlegen im Import (oben) mit derselben Regel, Zuordnung über die MAC.
    * **Umschaltbarer Port (`portSwitch`, DP1.4):** Steht der Port im Alternativ-Modus (z.B. `access:175` statt
      `hybrid:177`), meldet der Abgleich „Soll …, Gerät untagged 175 – Release noch nicht angewendet?“. Das führt in die
      Irre. Vorschlag: Entspricht das Ist dem `alt`-Profil des `portSwitch`, ein eigener Hinweis „Umschaltung: alt
      (access:175)“ bzw. gar keiner. Import und `--overwrite` nehmen weiter das Soll aus dem Hostfile (nie den
      Alternativ-Modus) – so ist es heute schon, im Test festhalten.
    *Umgesetzt 2026-12-17 (Branch `v0.9.2-dev`, Nutzer: Nachbar ohne Identität per MAC zuordnen):* Import legt Kabel
    zu Geräten außerhalb von cfm an (eindeutiger Treffer über Name, erstes DNS-Label oder MAC), `portSwitch`-Hinweis
    im Abgleich; Tool-Tests grün. Offen: Hardware, Merge nach 1.0.
    *Hardware 2026-12-22 (zweiter Standort, echte NetBox):* `--write` legt Kabel zu zwei Servern über den Namen an und,
    nachdem der Nutzer einen Windows-PC ohne LLDP-Identität in NetBox angelegt hatte (Interface mit MAC), das Kabel
    dorthin über die MAC. **Befund, behoben:** Der Abgleich meldete genau dieses Kabel als Abweichung (`cfm-TNC051`),
    weil `same_neighbor` nur Namen vergleicht und der Plan die MAC der NetBox-Interfaces nicht enthielt. Jetzt nimmt
    der Plan (REST und NetBox-Job `cfm_abgleich.py`) die MAC mit, ein Nachbar passt auch über sie; Test
    `test_kabel_nachbar_per_mac`. Danach 0 Abweichungen. **Bestanden.**
118. ~~**Befunde der Prüfliste 0.9.0, abends**~~ – *erledigt mit 0.9.2 (2026-12-24), in 1.0* (Hardware 2026-12-07, erster Standort, 7.25.2; Ursachen in der Nachtschicht
    geklärt, nichts geändert):
    * **Home Assistant: Geräte doppelt, je mit Namen `cfm:dns:<host>` und Klarnamen.** Ursache: Die HACS-Integration
      „Mikrotik Router“ (tomaae) nimmt als Gerätenamen den Kommentar eines statischen DNS-Eintrags mit derselben
      Adresse (Text vor `#`), dann den Kommentar der Lease, dann den DNS-Namen; cfm kommentiert seine Einträge mit
      `cfm:dns:<host>`. Die eingebaute Integration „MikroTik“ nimmt den DHCP-Hostnamen – die Doppelung kommt
      vermutlich daher, dass beide eingerichtet sind (beim Nutzer nachfragen). Vorschläge: (a) nur eine der beiden
      Integrationen nutzen, in `home-assistant.md` beschreiben (Empf.); (b) cfm schreibt den Namen vor den
      Kommentar (`<host>#cfm:dns:<host>`) – bricht die Erkennung eigener Objekte am Präfix `cfm:`, eher nicht;
      (c) in HA die Entitäten umbenennen. *Nutzer 2026-12-08: nur „Mikrotik Router“ eingerichtet* – die Vermutung
      oben stimmt nicht (ein Hub, 223 Geräte). Code der Integration (`entity.py`, `device_tracker_types.py`): ein
      HA-Gerät je MAC (`connections` = MAC, Unique-ID `<hub>-host-<mac>`), Name aus den Host-Daten dieser MAC. Ein
      Paar ist damit wohl ein Gerät mit zwei MACs (LAN/WLAN, private WLAN-MAC): die MAC mit fester Lease und
      cfm-DNS-Eintrag heißt `cfm:dns:<host>`, die andere trägt den DHCP-Namen. Zu prüfen: MACs eines Paars
      vergleichen (Gerät → Verbindungen). Offen bleibt in jedem Fall der Name `cfm:dns:<host>` (Vorschlag b).
      *Entschieden 2026-12-17 (Nutzer): (b). Die Integration nimmt den Text vor `#` im Kommentar des DNS-Eintrags
      (sonst den der Lease, dann das erste Label des DNS-Namens); cfm schreibt `<host>#cfm:dns:<host>` und erkennt
      eigene DNS-Einträge an `(^|#)cfm:dns:`. Umsetzung auf `v0.9.2-dev`.*
    * **asymRouting (DR3.2): Antworten an den anderen Standort laufen nicht über den Router** (C7: TTL 63 bei Gateway
      .1 und .2, Zähler `cfm:raw:01` 0). Ursache: Die Standardroute der Router zeigt auf den Internet-Router im
      selben VLAN, RouterOS schickt dann ICMP-Redirects (`/ip/settings send-redirects=yes`, Standard), Linux-Hosts
      senden danach direkt an den Internet-Router. Erreichbar bleibt alles; die `raw`-Regel greift nur für Hosts,
      die Redirects ignorieren. Vorschläge: (a) so lassen und in DR3.2/Admin-Guide 8.13 beschreiben (Empf.: weniger
      Last, funktioniert); (b) die Rolle `router` setzt `send-redirects=no`, damit der Rückweg einheitlich über den
      Router läuft (Firewall und Zähler sehen alles, mehr Last auf dem Router). *Entschieden 2026-12-08 (Nutzer):
      (a), beschrieben in DR3.2 (Nachtrag) und Admin-Guide 8.13.*
    * *Name `cfm:dns:<host>`: entschieden 2026-12-17 (Nutzer) Variante (b), umgesetzt auf `v0.9.2-dev` (DN1.1.1):
      Kommentar `<host>#cfm:dns:<host>`, Erkennung eigener Einträge an `#cfm:dns:`. Labor `e2e.sh` grün. Hardware
      bestanden 2026-12-22 (zweiter Standort: HA zeigt den Klarnamen).*
128. ~~**DNS an die VIP aus Standort-Netzen über das WAN**~~ – *erledigt mit 0.9.2 (2026-12-24), in 1.0* (Hardware 2026-12-18, erster und zweiter Standort mit
    0.9.1-rc1; DR4.3.2): Bei `"via"="wan"` beantworten die VRRP-Router Anfragen des anderen Standorts an die
    VIP nicht – RouterOS schickt die DNS-Antwort über `vrrp<WAN>` und sucht das Ziel dort per ARP
    ([ROUTEROS-QUIRKS](ROUTEROS-QUIRKS.md)). *Umgesetzt 2026-12-18 auf `v0.9.2-dev` (Nutzer: Mangle + Tabelle):*
    Tabelle `cfm-wan` (Standardroute über das WAN-Gateway) und je Standort-Netz `mark-routing` in `output` für
    udp/tcp `src-port=53` (`lib/router.site.rsc`); `$cfmRun` setzt Werte vom Typ bool als Schalter (`fib`).
    Labor: `e2e-vrrp.sh` 5d prüft jetzt mit `:delay` und Zähler (vorher falsches Grün). *Hardware bestanden 2026-12-21:*
    erster Standort auf 0.9.2-dev, `dig @<VIP>` vom ersten Standort an die VRRP-Router
    des zweiten beantwortet, die Gegenrichtung ebenso.
129. ~~**Agent-Ablage: kurzlebige Daten in den RAM, Flash nur für den Neustart**~~ – *erledigt mit 0.9.2 (2026-12-24), in 1.0* (für 0.9.2; Hardware 2026-12-17, erster
    Standort mit 0.9.1-rc1; Plan vom Nutzer 2026-12-17 bestätigt): Seit 0.9.1 liegt die ganze Ablage auf Geräten mit
    `flash/` unter `flash/cfm` (APL073) – auch Downloads, Probelauf und Ausgaben, die jeder Lauf neu schreibt. Das
    nutzt den Flash unnötig ab, und auf einem CRS328 mit 16 MB lief er voll: `dl/` und `pl/` je ~250 KB, dazu
    `pre.backup` ~890 KB → „could not save configuration changes“, Apply-Fehler, Rollback per `backup load` scheiterte.
    Soll: auf den Flash nur, was einen Neustart überstehen muss – `state.json` (nur schreiben, wenn sich etwas ändert),
    `post.json`, Schalterstände (`port-*`, `ssid-*`, `wifi-local`) und `pre.backup`; `out/`, `dl/`, `pl/` in den RAM
    (`cfm/`). Vor `pre.backup` freien Platz prüfen (zu wenig → kein Apply, Meldung statt halber Sicherung); Umzug der
    vorhandenen Dateien wie APL073. Robustes Lesen ist mit DG4.4.1 (`$cfmFGet`, Fix auf `v0.9.1-dev`) schon da – vor
    der Umsetzung `v0.9.1-dev` nach `v0.9.2-dev` mergen. Labor: `e2e.sh` (Neustart, Rollback), Hardware: CRS328 und hEX.
    *Umgesetzt 2026-12-19 auf `v0.9.2-dev` (nach dem Merge, DG4.7):* `cfmTmp` = `cfm/` für Manifeste, `dl/`, `pl/`,
    `out/`; Aufräumen `cfm-APL077`, Platzprüfung `cfm-APL078` (alte Sicherung + 256 KB, sonst 1,25 MB; kein „bad“),
    `state.json` nur bei Änderung, nach leerem `dl/` Nachladen der angewendeten Version (`cfm-APL079`); Manager holt
    Status/Export/Plan zuerst aus `cfm/out`. Labor `e2e-onboard.sh` Schritt 6 erweitert (tmpfs als `flash`).
    *Hardware bestanden 2026-12-21/22 (zweiter Standort, CRS328 und hEX, TEST-STATUS):* APL077 einmal, danach nichts
    Kurzlebiges auf `flash/cfm`, `state.json` ohne Apply unverändert, nach Neustart APL079. **Offen:** APL078 im CHR
    nicht prüfbar (`free-hdd-space` zählt dort die Wurzel). Geräte ohne `flash/` (Wurzel = Flash, z.B. hAP) schreiben
    weiter alles nach `cfm/` – dafür bräuchte es eine tmpfs-Disk (nicht Teil von 129).
133. ~~**Code-Kommentare englisch**~~ – *erledigt 2026-12-25 (DG1.7.4, Nutzer)* (Rest von 108): Doku, Meldungen und Werkzeuge
    gab es in beiden Sprachen, die Kommentare im Code waren überwiegend deutsch. Jetzt sind sie überall englisch, die Vorlagen
    tragen beide Sprachen (`#de …`/`#en …`), der Generator behält die des Standorts. Code vorher und nachher verglichen.
134. ~~**RouterOS 7.25.3**~~ – *erledigt 2026-12-29, an beiden Standorten eingespielt* (erschienen 2026-12-07, gefunden
    2026-12-25): enthält „improve security measures“ mit drei CVEs, dazu Fixe für SSH, Port-Zustände im Switch-Chip nach einem
    Neustart und die Verzögerung nach falschen Anmeldungen. Labor mit 7.25.3 grün ([TEST-STATUS.md](TEST-STATUS.md)). Downgrades
    gehen damit nur noch bis 7.24.4 (DV1.7).
135. ~~**VRRP: Nach einem Wechsel bleiben DHCP und WireGuard selten auf einem Backup an**~~ – *erledigt 2026-12-26 mit 1.0.1
    (DR1.5.2, Labor; Hardware 2026-12-30)* (Rest von 110, DR1.5.1; Labor 2026-12-25,
    `e2e-vrrp.sh` Schritt 6, 7.25.2): r1 fällt aus, cm1 (dritter Router) wird Master und in derselben Sekunde wieder Backup.
    `on-master` fand `running` nach 5 s trotzdem wahr und schaltete `dhcp20`, `wg-admin` und den Standort-Tunnel ein, die
    Wiederholung von `on-backup` nach 7 s schaltete nicht ab. So blieb es bis zum nächsten echten Wechsel, eine
    Anfrage durch den Tunnel scheiterte. *Nachstellen gelang nicht:* 90 Wechsel mit r1 aus/an (in 40 davon 2600 Proben, nie
    `running` und `backup` zugleich wahr) und 25-mal cm1 für 1,6 s eingefroren. Aufgetreten nur bei stark ausgelastetem Testrechner. Wege: `on-master`
    und `on-backup` zusätzlich nach `backup` fragen; oder ein Minuten-Takt auf Routern mit VRRP, der auf einem Backup abschaltet.
    *Entscheidung 2026-12-26 (Nutzer):* in 1.0 als bekannter Fehler, Behebung in 1.0.1 (Branch `v1.0.1-dev`).
136. ~~**Backup-Manager bekommt neue Vault-Einträge nicht von selbst**~~ – *erledigt 2026-12-26 mit 1.0.1 (DS2.3.1, Labor;
    Hardware offen)* (Hardware 2026-12-26, seit es den Backup-Manager gibt):
    `$cfmEnroll` (`mac.<SN>`), die Registrierung mit Passwort (`init.<SN>`) und `$cfmHostKeySave` (`hostkey.<name>`) schreiben in
    den Vault, zählen aber `ver` in `meta/vault.dat` nicht hoch. `$cfmSecretSync` und das Vault-Backup sehen deshalb nichts
    Neues, bis sich irgendein Secret ändert. An einem Standort fehlte so ein im Dezember aufgenommenes Gerät auf dem
    Backup-Manager; aufgefallen, weil er mit `sshHostKeys` `pin` dessen Host-Key nicht eintrug. Nach `$cfmPromoteManager` könnte
    er für dieses Gerät keine Manifeste signieren. Abhilfe bis dahin: `$cfmSecretPush host=<backup>` und `$cfmVaultBackup`.
137. ~~**Ein Gerät, das seine Konfiguration verloren hat, bleibt nach `$cfmEnroll` ohne Konfiguration**~~ – *erledigt
    2026-12-27 mit 1.0.1 (DM3.5.1, Labor)* (Labor 2026-12-26,
    `e2e.sh` Schritt 20, seit 1.0.0-rc1): Zwei Ursachen, beide nur, wenn die Dateien auf dem Gerät überlebt haben. (a) Auf
    Geräten ohne `flash/` bleibt der Einhängepunkt der RAM-Disk `cfm-ram` als leere Hülle stehen
    ([ROUTEROS-QUIRKS.md](ROUTEROS-QUIRKS.md)). `$cfmRamD` prüft nur den Typ der Datei und hält sie für die Disk, jeder Abruf des
    Manifests scheitert, bis das Gerät neu startet. Die Aufnahme über das Onboarding-VLAN ist nicht betroffen, sie startet
    das Gerät zweimal neu. Fix: auch den Eintrag in `/disk` prüfen. (b) `state.json` nennt die alte Version als angewendet, der
    erste Lauf ändert deshalb nichts. Fix: `$cfmEnroll` startet den Agenten mit `force`. Bis dahin: Skript aus dem
    Notfall-Kit (legt die Disk neu an), danach `$cfmPush host=<n> force=yes`.
    *Umgesetzt:* (a) wie vorgeschlagen, (b) `$cfmEnroll` löscht den gemerkten Hash im `state.json` des Geräts statt `force`.
139. ~~**Gekoppelte Standorte schicken sich DNS-Abfragen im Kreis**~~ – *erledigt 2026-12-30 mit 1.1.0 (DR4.3.3, Labor; Hardware
    offen)* (Hardware 2026-12-29, zwei Standorte): Liegt die Domain des einen Standorts unter der des anderen (`b.example` unter
    `example`), gehen Abfragen, die B in seiner eigenen Domain nicht beantwortet, an A und von dort zurück, bis sie ablaufen.
    Betroffen sind unbekannte Namen und AAAA- und HTTPS-Abfragen bekannter Namen, an beiden Standorten. Jetzt endet die eigene
    Domain am eigenen Upstream (`cfm:dnsown`), und die Weiterleitungen stehen in fester Reihenfolge am Ende der Liste. Bis dahin
    von Hand: am Router mit der längeren Domain einen `FWD` für die eigene Domain mit `match-subdomain=yes` an den Upstream
    anlegen und **vor** den des anderen Standorts schieben.
140. ~~**Hook vom Manager zum Git-Host**~~ – *erledigt 2026-12-31 mit 1.1.0 (DS2.4, Labor; Hardware offen)*: Getestet war bisher nur
    der Abruf durch `cfm-git-sync`, nicht der Aufruf durch den Manager. Befunde im Labor: (a) `ssh-exec` bricht nach 60 s ab, der
    Manager meldet dann einen Fehler, obwohl der Abgleich durchläuft; (b) jedes Ereignis lud alle Versionen neu; (c) ein
    Fehlercode der Gegenseite stand nur als Info im Log; (d) nach einem gescheiterten `git push` blieb der Commit liegen, bis sich
    wieder etwas änderte; (e) die Anleitung ließ den Schlüssel des Managers mit `ssh-keygen -i -m PKCS8` umwandeln, das geht mit
    Ed25519 nicht; (f) ein neuer `hook.hostKey` galt erst ab dem übernächsten Ereignis. Alle behoben.
141. ~~**Der Manager hat beim eigenen Update zu wenig Platz**~~ – *erledigt 2026-12-31 mit 1.1.0 (DV1.8, Entscheidung Nutzer 30.12.,
    Labor; Hardware offen)* (Hardware 2026-12-29): Der Manager kommt meist als Letzter dran. Dann liegen im Flash die Pakete seiner
    alten Version, die der neuen und deren Kopie zum Installieren. Jetzt löscht `$cfmUpgrade` die alten, wenn sonst weniger als 20 MB
    frei blieben und kein anderes Gerät sie noch hat.

## Frühere Fassungen

### 25 · WebFig per HTTPS – Rest (Stand bis 2026-12-25)

25. **WebFig per HTTPS – Rest** (umgesetzt 2026-11-23: DS3.6, Zertifikate einer öffentlichen CA für `www-ssl` und
    `api-ssl`, Schlüssel auf dem Gerät, Signer `tools/cert-signer/`; Labor `e2e.sh` 14n, Admin-Guide 11.9; Hardware
    2026-11-23 an einem Standort mit drei Geräten bestanden, TEST-STATUS). **Offen:** zweiter Standort, danach `www` in den Management-Netzen
    abschalten (auf Routern bleibt es für die DNS-Selbstbedienung, DN3.2); Home-Assistant-Integration auf `api-ssl` umstellen (8.20, 6.7).
    *Meldung per `notify` bei TLS-Fehler oder Ablauf in weniger als 14 Tagen umgesetzt 1./2.12. (DS3.6.1, Labor).*

### 55 · NetBox: planen und abgleichen (Stand bis 2026-12-25)

55. **NetBox: planen und abgleichen** (Idee 2026-10-16; *Variante C entschieden 2026-11-24, DT2.3*; Baustein 1
    umgesetzt 2026-11-24, siehe unten). Eine NetBox-Instanz gibt es bereits. Die beiden früheren Varianten bleiben verworfen bzw. zurückgestellt:
    * ~~**A – Einweg-Export cfm → NetBox**~~ (nur Doku, für die Fehlersuche wenig Nutzen).
    * ~~**B – NetBox als Quelle**~~ (NetBox erzeugt `vlans.rsc`/`leases.rsc`; widerspricht DT2.2).
    * **C – In NetBox planen, cfm abgleichen** (Wunsch des Nutzers): In NetBox werden Geräte, Verkabelung, Ports
      samt Portkonfiguration, VLANs, Prefixe und alle konfigurierten IPs geplant. Ein Abgleich vergleicht den Plan mit
      dem Soll in cfm (Site-Daten) und dem Ist (Inventar, Nachbarn, Adressen am Gerät) und berichtet die Abweichungen.
      NetBox schreibt **nicht** in die Site-Daten (DT2.2 bleibt). Wahlweise erzeugt der Abgleich einen Vorschlag
      (Diff) für die Hostdateien, `vlans.rsc` und `leases.rsc`, den man per cfm-Editor oder `upload-seed.sh --site` übernimmt.
      * **Gegenstücke:** Geräte (Modell, Seriennummer, Rolle, Standort) ↔ `meta/inventory.rsc`; Kabel ↔ `"links"`
        der Hostdateien (Soll) und `$cfmLinks`/`netzplan.csv` (Ist per LLDP/MNDP), also Plan, Soll und Ist
        nebeneinander; Portliste ↔ Interface-Vorlagen des Device-Type (NetBox Device-Type-Library) gegen die Ports
        am Gerät; VLANs ↔ `vlans.rsc`; Prefixe ↔ Netze in `vlans.rsc`; IPs ↔ feste Leases (mit DNS-Namen),
        statische DNS-Einträge, MGMT-Adressen, VIPs (VRRP), WireGuard-Adressen und die Adressen am Gerät.
      * **Portkonfiguration über Custom Fields**, die alles abbilden, was cfm kennt: am Interface `cfm_port` mit dem
        vollständigen Profil (`trunk`, `trunk-ap`, `access:<vid>`, `hybrid:<vid>`, `access-sw:<vid>`, `wan`, `off`,
        später `vport:<vid>`, außerdem Sonderwerte wie `cage`), am Gerät `cfm_port_default` (`portDefault`) und
        ggf. weitere Host-Schlüssel (`stpPrio`, `igmp`, `portSwitch` …). Der Abgleich prüft zusätzlich, ob der
        native 802.1Q-Modus (access/tagged, untagged/tagged VLANs) in NetBox zum Profil passt. Dann bleibt auch die
        normale NetBox-Ansicht aussagekräftig. Bonds gehören als LAG-Interfaces dazu.
      * **Nur auf Wunsch, aus NetBox auslösbar:** als NetBox Custom Script („cfm-Abgleich“ je Site, Ergebnis im
        Job-Log, Vorschlag als Datei). Die Logik steckt in einem eigenständigen `tools/netbox-compare.py`
        (CLI, im Labor testbar), das Custom Script ruft nur auf. Kein Lauf im Manager-Tick.
      * **Entschieden 2026-11-24:** (1) Der Abgleich läuft im NetBox-Container. Das Custom Script holt die Daten
        selbst per SSH vom Manager (eigener Nutzer nur zum Lesen, wie `cfm-cert`; `pull-site.sh`). (2) Standortkopplung
        und Tunnel (WireGuard, Fritz!Box) als eigene NetBox-Objekte (VPN → Tunnels mit Terminations, ab NetBox 3.7).
        (3) Auch die Adressen, die cfm aus den Rollen berechnet, werden in NetBox geplant. Der Abgleich meldet,
        wenn das Ergebnis abweicht. (4) Einmaliger Start-Import cfm → NetBox (Geräte, Ports mit `cfm_port`, Kabel,
        VLANs, Prefixe, IPs, Tunnel), danach wird in NetBox gepflegt. (5) SSH-Schlüssel (und ggf. Einstellungen)
        liegen im NetBox-Container, nicht im Repo. Das Custom Script arbeitet über das ORM und braucht kein API-Token.
      * NetBox-Version: mindestens 3.7 (Nutzer, 2026-11-24), Tunnels also vorhanden. Im Einsatz ist **4.6.4** im
        Container (Nutzer, 2026-11-25). Das Custom Script so schreiben, dass es unter 3.7 und 4.x läuft (Unterschiede
        u.a. bei `log_*` und beim Ablegen von Scripts); erster echter Abgleich gegen 4.6.4 steht aus. Der Container
        braucht für Baustein 3 SSH-Zugang zum Manager (Quelle in `mgmtExtra` oder über das MGMT-VLAN).
        *Geklärt:* Für das Ist der Adressen braucht es keinen neuen Bericht. Der Agent legt `/export terse` ab, der
        Manager holt es nach `state/<name>/export.rsc` (`$cfmCollect`). Daraus liest der Abgleich `/ip address`,
        VRRP, WireGuard, Bridge-Ports und VLANs je Gerät, zusammen mit `status.json` (Modell, Seriennummer,
        Version, Nachbarn).
      * **Bausteine:** (1) *umgesetzt 2026-11-24:* Abgleich-Tool samt Tests. Der Manager wertet die Site-Daten selbst
        aus (`$cfmNetbox`, `lib/mgr-netbox.rsc` → `state/netbox.json`, `state/<name>/netbox.json`), weil sie
        RouterOS-Skripte sind; das Ist kommt aus `status.dat` (neu: Ethernet-Ports `eth`) und `export.rsc`.
        `tools/netbox-compare.py` (REST oder gespeicherter Plan, `--manager` per SSH/SFTP als Admin) berichtet
        Geräte, Ports, Kabel, VLANs, Prefixe, IP-Adressen und Tunnel. Tests `tools/netbox-compare-test.py` (29), Labor
        `e2e.sh` Schritt 14 (2026-11-24: 562/563, der eine rote Punkt ein bekannter Zeitfehler, nachgestellt grün). Gegen
        eine echte NetBox noch nicht gelaufen. (2) *vorbereitet 2026-11-25:* `tools/netbox-import.py` legt an, was in
        NetBox fehlt (Custom Fields, Site, Typen, Rollen, VLANs, Prefixe, Geräte, Interfaces mit `cfm_port`, Kabel aus
        `links`/LLDP, Adressen samt primary IPv4, Tunnel), ändert nichts Vorhandenes, füllt nur Leeres; Probelauf ohne
        `--schreiben`. Tests 12 (NetBox im Speicher, Rundlauf Import → Abgleich ohne Abweichung, 3.7/4.2/4.6), mit
        dem Labor-Stand vom 24.11. ohne Abweichung; `e2e.sh` Schritt 14 prüft das künftig mit. Gegen die echte NetBox
        (4.6.4) noch nicht gelaufen (Token mit Schreibrecht nötig).
        (3) *umgesetzt 2026-11-25:* `global.rsc` `netbox`={"from"=…}: der Primary-Manager bekommt den User `cfm-netbox`
        (nur `ssh,read`, Key aus `authorized_keys.cfm-netbox`, nur von `from`, SSH-Freigabe in base) und das Skript
        `cfm-netbox-run` (`dont-require-permissions`, startet `$cfmNetbox` und gibt die Dateien per `/file/read` in
        Stücken aus, `$cfmNetboxOut`: der User selbst darf weder SFTP noch `/file/read`); `$cfmCheck` prüft `from` und
        Key. `netbox-compare.py --lesend` braucht dafür einen SSH-Aufruf. Custom Script `tools/netbox/cfm_abgleich.py` (Plan per ORM, 3.7–4.6) mit Anleitung
        `tools/netbox/README.md`, Tests (ORM-Abbildung gleich REST), `e2e.sh` Schritt 14o. (4) *umgesetzt 2026-11-26
        (DT2.4):* `netbox-import.py --ist` pflegt Ist-Felder regelmäßig, zeigt Neues und Abweichungen,
        `--plan-uebernehmen` legt Neues an. (5) *umgesetzt 2026-11-26 (DT2.5):* Gegenrichtung
        NetBox → Site-Daten, `tools/netbox-adopt.py` (Diff für `hosts/*.rsc`, `leases.rsc`, `vlans.rsc`,
        `--schreiben` ändert das Overlay lokal; Tests 9). *Echte NetBox 2026-11-28 (zweiter Standort, NetBox 4.6):*
        Start-Import 236 angelegt, 88 ergänzt, zweiter Lauf 0, Abgleich 0 Abweichungen – dafür DT2.6 (gemeinsam
        genutzte Netze in einer VRF, `--vrf`/`--vrf-netz`) und DT2.7 (Geräte ohne `cfm_role` und Ports ohne
        Ethernet-Typ nur Hinweis bzw. ausgenommen). Befund: NetBox konnte Gerätetypen mit Foto nicht löschen
        (`Permission denied` im media-Ordner des Containers). *Offen:* Übernahme (NetBox → Site-Daten) gegen die
        echte NetBox. *Umgesetzt 1./2.12. (DT2.9, Tests):* Bonds/MLAG und WireGuard in der Übernahme,
        `--ueberschreiben` für abweichende Plan-Werte. *`--ist` als Job umgesetzt 2026-11-30 (DT2.8):* Custom Script
        *cfm-Ist* (ORM, planbar in NetBox).

### 58 · Schaltbare SSID – Rest (Stand bis 2026-12-25)

58. **Schaltbare SSID – Rest** (umgesetzt: feste Interfaces DW4.2, Neuprovisionieren DW4.3; Umstieg und
    Rückweg im Admin-Guide 9.8; *Hardware 2026-11-04:* Grundzustand aus, Einschalten mit Ablauf nach 8 h, Aus/Ein
    startet das Radio nicht neu – andere SSIDs ohne Unterbrechung). *Aufräumen der festen Interfaces eines abgebauten
    AP umgesetzt 2026-12-20 (DW4.2.1, Labor `e2e.sh` 14c), Hardware offen; der Rückfall „nacheinander provisionieren“
    entfällt (die festen Interfaces tragen).* *Hardware bestanden 2026-12-23 (zweiter Standort, cAP ax, TEST-STATUS):*
    WIF049/WIF050, Interfaces weg, Wiederaufnahme ohne Handgriff; Admin-Guide 7.4: Inventarzeile statt nur Hostfile.
    Offen: bleiben beim Abschalten von `capsmanRadios` feste Interfaces der eigenen Radios stehen?

### 62 · Mitschnitt der Wechselvorschläge (802.11v) per Sniffer (Stand bis 2026-12-25)

62. **Mitschnitt der Wechselvorschläge (802.11v) per Sniffer** (Wunsch des Nutzers, 2026-10-23; zu 61/DW2.5) –
    Ungeklärt ist, auf welcher Seite der Wechsel scheitert: Schickt RouterOS einem Client mit FT überhaupt
    BSS-Transition-Requests (das wireless-Debug-Log zeigt sie nicht), und wie antwortet der Client
    (BTM-Response mit accept/reject, oder gar nicht)? Befund an einem Standort: Ein Android-Handy mit FT blieb
    7 h unter der Schwelle trotz Vorschlag alle 5 s; ein anderes Handy mit FT wechselte bei −75 selbst. Weg:
    `/interface/wifi/sniffer` (vorhanden ab 7.24.5; Optionen, Ausgabe als Datei oder Strom an Wireshark noch
    prüfen) auf einem freien Radio im Kanal des betroffenen APs – das Radio fehlt so lange im Netz (z.B. einen
    AP kurz aus dem CAPsMAN nehmen oder ein Ersatzgerät). Filter auf die MAC des Clients, Action-Frames
    (WNM). Nutzen: Klarheit für eine Fehlermeldung an den Hersteller; wechselt der Client auf Vorschläge,
    ließen sich `drop`/`hold` der Trennschwelle großzügiger setzen – jede harte Trennung kostet ~3 s
    Verbindung, ein Wechsel per FT fast nichts.
    *Vorbereitet 2026-11-22 (Hardware-Test offen, mit 97):* Optionen laut MikroTik-Doku: `/interface/wifi/sniffer
    <Interface> pcap-file=… pcap-size-limit=… duration=… filter="…"` (libpcap-ähnlich: `addr1..3`, `type`/`subtype`,
    Flags) oder `stream-address=` (TZSP); er hört auf dem aktuellen Kanal des Interfaces. Auswertung
    `tools/wlan-btm.py` (tools/README): Fähigkeiten aus (Re)Association/Probe Request (BTM-Bit, 802.11k, FT, AKM),
    Ablauf, WNM-Frames. Mit PMF (WPA3) sind BTM-Request/-Response verschlüsselt – die Frage „kann der Client BTM“
    beantwortet dann der unverschlüsselte Association Request. Die Registration-Table zeigt keine Client-Fähigkeiten.
    *Hardware 2026-11-22 (hAP ax³ als Mitschneider, 7.25.1):* Am vom CAPsMAN verwalteten Radio lehnt RouterOS den
    Sniffer ab (`failure: not allowed`, auch mit Policy `sniff`); mit `/interface/wifi/cap/set enabled=no` geht er,
    das Radio läuft dabei lokal weiter und hört trotzdem fremde Frames auf seinem Kanal (Monitor-Modus) – aber nur in
    Funkreichweite: Ein Client am anderen Ende des Hauses fehlte ganz, direkt daneben 62 Probe Requests in 10 min.
    Befund Android-Handy (FT): gezielte Probes für die eigene SSID ohne BTM-Bit, Wildcard-Probes teils mit – passt dazu,
    dass es nie Vorschläge bekam; der Association Request fehlt noch. *2026-11-24:* `tools/wlan-btm.py` zeigt jede
    Fassung getrennt (Quelle und SSID), urteilt nur nach dem Association Request und leitet FT nicht mehr aus Probe
    Requests ab (vorher eine Fassung je Client, pauschal „BTM nein“). **Offen:** Mitschnitt mit Association Request
    (WLAN am Handy aus/an neben dem Mitschneider), zusammen mit 97.
    *2026-11-28:* Für 97 nicht mehr nötig – das Handy zeigt die Ursache selbst an (Samsung-Schalter je SSID, siehe
    DONE 97), und mit Schalter aus folgte es den Vorschlägen. Offen nur noch optional: ein Mitschnitt mit
    Association Request, um das BTM-Bit mit und ohne Schalter direkt zu sehen.

### 65 · Fremdgerät mit der Haupt-SSID bzw. am gemeinsamen Dock ins Gäste-VLAN – Rest (Stand bis 2026-12-25)

65. **Fremdgerät mit der Haupt-SSID bzw. am gemeinsamen Dock ins Gäste-VLAN** (Wunsch des Nutzers, 2026-10-26)
    – *Anlass:* Ein Firmen-Laptop soll nicht ins Hauptnetz, ist aber kein richtiger Gast (kennt die
    Haupt-SSID). Er hängt zeitweise an derselben Dockingstation wie der Admin-Laptop, der dort über
    NetworkManager das ungetaggte Haupt-VLAN und getaggt alle übrigen VLANs nutzt (auch MGMT). Zwei Teile:
    * **(a) WLAN** ist umgesetzt (DW2.6), auf Hardware seit 2026-11-05 an einem Standort im Betrieb (an einem CAP:
      VLAN, Lease, Internet ja, LAN nein); offen: Roaming ([TEST-STATUS.md](TEST-STATUS.md#offen-auf-hardware)).
    * **(b) Kabel am gemeinsamen Dock** – *wartet auf 802.1X* (WPA-Enterprise/RADIUS, TODO 16; *Konzept 2026-11-22 mit
      Laborbefunden: [RADIUS.md](RADIUS.md), User Manager statt PacketFence, Fragen an den Nutzer offen*): Port mit
      dot1x und MAC-Auth, VLAN vom RADIUS. Die einfachen Wege tragen nicht: Eine Switch-Regel je MAC
      (`src-mac-address` + `new-vlan-id`; das Menü gibt es auf dem QCA-8386 eines hAP be³, Wirkung
      ungetestet) scheitert, wenn das Dock für beide Laptops mit seiner eigenen MAC sendet (ohne
      MAC-Passthrough). Den Port ungetaggt ins Gäste-VLAN zu legen (`hybrid:<gast>`, Admin-Laptop dann
      mit getaggtem Haupt-VLAN) wäre ohne Code möglich, schickt aber jedes Gerät ohne NM-Profil ins
      Gastnetz. **Rückfall umgesetzt 2026-11-05 (DP1.4):** Hostfile `portSwitch`, Skripte
      `cfm-port-<name>-normal/-alt/-toggle`, optional am Reset- oder Mode-Taster; Zustand in einer Datei, die jeder
      Apply übernimmt. Seit 2026-11-06 an einem Standort im Betrieb (hAP be³ Media): per Skript bestanden (Firmen-Laptop
      am Dock: Pool-Adresse in 175, Internet ja, LAN nein); Reset-Taster nach dem Fix (Code + `hold-time`, von Hand
      gesetzt) startet Skripte. Offen: Release mit dem Fix, dann Umschalten per Taster in beide Richtungen. Ohne Umschalten bleibt (b) bei 802.1X.

### 73 · Feature-Module – Rest (Stand bis 2026-12-25)

73. **Feature-Module – Rest** (umgesetzt: DG4.6; Labor und Hardware an einem Standort:
    [TEST-STATUS.md](TEST-STATUS.md#bestanden)):
    * Hardware an einem Router mit `dns.rsc`: `/system/script/get cfm-dnsreq source` prüfen
      (Kopf `:local dur …`/`:local deny …` für cfm-DNS, Rumpf als Funktion `$dnsreq`), cfm-DNS-Freischaltung einmal
      durchspielen; dort auch die Listen „nicht hochgeladen“/„entfernt“ von `upload-seed.sh`.
    * *2026-11-04:* WLAN-Prüfung aus `mgr-check.rsc` nach `mgr-checkw.rsc` ausgelagert (DM1.1; 57,4 → 47,1 KB),
      Labor 7.25 ok (Gesamttest und Übergang, TEST-STATUS), Hardware offen: erstes Release nach dem Update (der WLAN-Teil kommt aus `work/`).
    * *2026-11-30:* `$cfmPlan` nach `mgr-show.rsc`, Übergangsprüfungen `authorized_keys` (DS3.3) und `skipDfs`
      (DW3.10) entfernt (`mgr-check.rsc` 55,4 → 49,5 KB). Aufteilen erst, wenn es wieder eng wird. Später: die Warnung
      „kein Gerät mit Rolle capsman – CAPsMAN bleibt übergangsweise auf dem Primary-Manager“ (DW1.5) entfernen, sobald
      alle Standorte ein Gerät mit expliziter Rolle `capsman` haben. Nicht empfohlen:
      RouterOS-Update/Firmware aus dem Agent (DG4.3: heikelster Pfad).

### 102 · Neue Systeme von außen eintragen – Rest (Stand bis 2026-12-25)

102. **Neue Systeme von außen eintragen – Rest** (umgesetzt 2026-11-26: DN1.3, Admin-Guide 11.8, `e2e.sh` 14p;
    Fragen und Entscheidungen in DECISIONS): Hardware-Test am Primary eines Standorts mit einem PVE-Host
    (`tools/pve/README_de.md`); REST (`/rest/execute`) bisher nur per `/execute` über SSH nachgestellt, nicht über https;
    *umgesetzt 2026-11-30 (DN1.3.1):* Passwort für REST aus dem Vault (`user.cfm-lease`), gelöschte Gäste per Sweep
    entfernen (`del` mit MAC). *Offen:* acme-dns: CNAME beim Anbieter per API anlegen bzw. eigenes Konto je System
    (Änderungen am produktiven acme-dns nur nach Freigabe und Snapshot); *Editor-Hinweis, wenn `cfm-lease` während einer
    Bearbeitung schreibt: umgesetzt 1./2.12. (DT3.1.3, Browser-Test mit Attrappe; am echten Manager offen).*

### 49 · RouterOS 7.26: Downgrade-Sperre (Stand bis 2026-12-25)

    * **Downgrade-Sperre im device-mode:** `allowed-versions` (7.26rc2: `7.24.4..7.*`, …); ältere Pakete
      installiert RouterOS nicht (Log `system,error … not allowed by device-mode`), ändern nur mit Bestätigung am
      Gerät. *Erledigt 2026-12-25 (DV1.7), die Sperre steckt schon in 7.25.3.*

### 121 · Wizard: Befunde aus dem ersten Hardware-Test, Laufender Gerätepark (Stand bis 2026-12-10)

121. **Wizard: Befunde aus dem ersten Hardware-Test, Weg „Laufender Gerätepark“** (2026-12-08/09, erster Standort,
    vier Geräte, Nachfolger von 113). Geräte, Seriennummern, MGMT, VLANs, Ports, Prüfliste gut. Zu ändern:
    1. *Onboarding-Plan:* Ein Primary-Manager im Zustand „Bestand“ bekommt den Bootstrap **mit Reset** – braucht einen
       Weg „Manager übernehmen“ ohne Reset; „MGMT getaggt am Uplink“ nicht annehmen, wenn der Manager selbst Router ist.
    2. *VLANs der Vorlage beim Import:* nicht still neben den gefundenen VLANs stehen lassen, sondern anbieten, ein
       gefundenes VLAN als LAN/GAST/IoT … der Vorlage zu übernehmen (sonst SSIDs, Policy und `trunk-ap` auf Vorlagen-VLANs).
       MGMT-VLAN am Namen erkennen (`mgmt`/`management`, ohne Groß/klein).
    3. *Uplink-Angabe überschreibt erkannte Ports:* „→ Bestandsnetz“ setzte einen erkannten `access`-Port auf `trunk`.
    4. *Ports:* häufigsten Typ je Gerät als `portDefault` vorschlagen statt jeden Port auszuschreiben; bekannte Portnamen
       als Auswahl in Port-Feldern.
    5. *Uplinks aus LLDP:* optional `/ip/neighbor/print detail file=…` je Gerät einlesen und Uplink/Gegenstelle vorbelegen.
       *Sammeldatei (Nutzer, 9.12.):* Mit SSH zu allen Geräten in Sekunden statt Export und Download je Gerät –
       `for d in <MGMT-IPs>; do echo "### cfm-device $d"; ssh <user>@$d /export terse; ssh <user>@$d /ip/neighbor/print
       terse; done > gesamt.rsc`. Der Wizard nimmt eine solche Datei an (je Gerät an der Kopfzeile von `/export` bzw.
       der Trennzeile teilen, `terse` = Schlüssel=Wert, parsebar); Admin-Guide 6.11 nennt die Schleife, der bisherige Weg
       (Dateien über WebFig/Winbox) bleibt für Geräte ohne SSH.

### 74 · Hardware-Test WLAN nach den Fixes vom 2026-11-04 – Rest (Stand bis 2026-11-28)

74. **Hardware-Test WLAN nach den Fixes vom 2026-11-04 – Rest** (bestanden am ersten Standort, siehe
    [DONE.md](DONE.md#frühere-fassungen) und [TEST-STATUS.md](TEST-STATUS.md#bestanden)): **(c)** zwei Gäste an
    *verschiedenen* APs – kein Ping untereinander, Gateway und Internet gehen, Zähler `cfm:iso` an beiden APs (sieht der
    Bridge-Filter WLAN-Frames als `ip` oder `vlan`?); bisher nur an den Radios des CAPsMAN geprüft (12.11.). **Zweiter
    Standort** (hAP be³ als CAPsMAN): Fallback weiterer SSIDs mit Rückkehr, PPSK mit normaler Passphrase und
    FT-Roaming zwischen zwei CAPs. Geplant: Wochenende 28./29.11. am zweiten Standort.

### 74 · Hardware-Test WLAN nach den Fixes vom 2026-11-04 (Stand bis 2026-11-24)

74. **Hardware-Test WLAN nach den Fixes vom 2026-11-04** (an beiden Standorten: CRS418 bzw. hAP be³ als CAPsMAN,
    nächste Termine vor Ort): (a) Fallback einer Gast-SSID – CAPWAP zu einem AP sperren, sendet die SSID lokal weiter,
    Lease, Isolation, Rückkehr (40, DW1.8); (b) PPSK: normale Passphrase und PPSK nebeneinander, FT-Roaming zwischen
    den APs mit PPSK, gibt der CAPsMAN die Gruppe an die CAPs weiter (oder gelten die lokalen Einträge), trennt der
    Secret-Push laufende PPSK-Clients (DW2.2); (c) isoliertes Gast-VLAN mit zwei Gästen an verschiedenen APs, Zähler
    der Bridge-Filter am AP (sieht er WLAN-Frames als `ip` oder `vlan`?), Limit unverändert (DP3.1); (d) zweiter Apply
    nach `slaves-static` kommt von selbst. Danach [TEST-STATUS.md](TEST-STATUS.md) „Offen auf Hardware“ nachziehen.
    *2026-11-12 an einem Standort (v37):* (b) bestanden bis auf das Roaming zwischen zwei CAPs (Befund „falsches
    Passwort“ beim ersten PPSK-Versuch, Ursache offen – nicht WPA3, Korrektur 2026-11-13, siehe TEST-STATUS), (c) bestanden an den Radios des CAPsMAN, die lokale Kopie aus (a) hängt an; offen: (a) Client-Test im
    Fallback, (c) an zwei APs mit Zählern, (d), der zweite Standort.
    *2026-11-16 (v39):* (a) Master-SSID im Fallback bestanden, **Gast-Kopie sendet im Fallback nicht** (TEST-STATUS,
    „Weitere SSIDs im lokalen Fallback“) – Ursache offen, nächster Schritt: Diagnose-Durchgang mit Log aus dem AP;
    (d) `cfm-iso` folgte nach dem Neuprovisionieren (Kanalwechsel) den neuen Interface-Namen. Nebenbefund:
    deaktivierte alte virtuelle APs bleiben am CAP liegen (je Neuprovisionierung neue Namen).
    *2026-11-16 abends (unbeaufsichtigt, DW1.12):* (a) neu gelöst über eigene lokale virtuelle APs und das Skript
    `cfm-fallback`, (d) entfällt (`slaves-static` wird abgeschaltet, die Reste räumt die Rolle ab, TODO 85). Testplan
    für den nächsten Termin: [TEST-STATUS.md](TEST-STATUS.md#offen-auf-hardware) „Fallback weiterer SSIDs (DW1.12)“.
    *Nachtrag 2026-11-24 (aus den Session-Logs):* (b) am 2026-11-17 bestanden – normale Passphrase einer Test-SSID mit
    `vlan-id=200` (der erste Versuch brach nach 7 s mit Lease aus VLAN 200 ab: der Schlüssel wurde angenommen, Ursache
    beim Handy), FT-Roaming mit PPSK `ft-wpa2-psk` ap1 → ap2 → cm1 → ap1 mit VLAN 2, Dauer-Ping ohne Verlust; (a) am
    2026-11-18 bestanden bis auf die Isolation nach der Rückkehr (94, bestanden 2026-11-23); (d) entfällt (DW1.12).

### 40 · Lokaler Fallback der APs: weitere SSIDs (Stand bis 2026-11-24)

40. **Lokaler Fallback der APs: weitere SSIDs** (DW1.6) – *neu gelöst 2026-11-16 (DW1.12, TODO 84):* `fallback="yes"`
    an einer SSID → eigene lokale virtuelle APs je Radio, normal aus, das Skript `cfm-fallback` schaltet sie ~20 s nach
    dem Verlust des CAPsMAN ein und beim Wiederverbinden aus; `slaves-static` (DW1.8) entfällt. Offen: Test vor Ort
    (74 a, [TEST-STATUS.md](TEST-STATUS.md#offen-auf-hardware)). Frühere Teile in [DONE.md](DONE.md#frühere-fassungen).

### 40 · Lokaler Fallback der APs: weitere SSIDs (Stand bis 2026-11-16)

40. **Lokaler Fallback der APs: weitere SSIDs** (DW1.6) – *vorbereitet (DW1.8):* `fallback="yes"` an einer
    SSID schaltet `slaves-static` ein und hängt den virtuellen APs eine lokale Kopie an. Offen ist der Test vor
    Ort (CAPsMAN-Dienst kurz aus): Lässt `/interface/wifi/cap slaves-static=yes` die vom CAPsMAN angelegten
    virtuellen APs im Fallback mit ihrer lokalen Konfiguration weiterlaufen? Erst mit einer zweiten aktiven
    SSID auf Hardware testbar; bis dahin fallen Gast/IoT im Fallback aus. *2026-11-04:* an einem Standort aktiv
    (`slaves-static` gesetzt, virtuelle APs statisch), die lokale Kopie fehlt wegen eines Fehlers („Bekannte Fehler“);
    Test nach dem Fix (74). Die erledigten Teile (b)–(e) stehen
    in [DONE.md](DONE.md#frühere-fassungen).

### 84 · Weitere SSIDs im lokalen Fallback neu lösen (Stand bis 2026-11-16)

84. **Weitere SSIDs im lokalen Fallback neu lösen** (Befund 2026-11-16, „Bekannte Fehler“): RouterOS nimmt im Fallback
    die vom CAPsMAN angelegten statischen Slaves außer Betrieb, eine daran gehängte lokale Konfiguration kommt nie zum
    Zug. Idee: eigene lokale virtuelle APs je Fallback-SSID (nicht vom CAPsMAN), im Normalbetrieb aus, eingeschaltet
    vom Agent bzw. einem Netwatch/Scheduler auf dem AP, sobald `/interface/wifi/cap` keinen CAPsMAN mehr meldet, und
    beim Wiederverbinden aus. Vorher klären: Darf ein lokaler virtueller AP am Master hängen, während der Master vom
    CAPsMAN betrieben wird (Zustand nach der Rückkehr)? Wie schnell reagiert der AP (Agent alle 15 min reicht nicht)?
    Dazu **DFS im Fallback**: Die lokale Konfiguration wählt aus demselben Kanal-Pool, liegt der neue Kanal im DFS-Bereich,
    ist 5 GHz am AP mindestens 1 min still (CAC) – lokaler Pool ohne DFS-Kanäle oder der zuletzt genutzte Kanal.
    Diagnose am Gerät (SSH hängt während der Trennung): Zustand per `:execute` ins Log schreiben – nur Einzelfelder,
    nie `[:tostr [/interface/wifi/get …]]` (enthält die Passphrase, ROUTEROS-QUIRKS).

### 72 · Band je AP abschalten, Antennengewinn je AP (Stand bis 2026-11-16)

72. **Band je AP abschalten, Antennengewinn je AP** (Idee eines Standorts, 2026-10-26; nur nötig, wenn dort eine
    Außenantenne kommt) – Anlass: Ein AP soll eine seiner beiden Antennen (je Kette beide Bänder) nach außen führen.
    In der EU ist 5150–5350 MHz nur in Innenräumen erlaubt; `wifi.rsc` kennt je AP heute nur das Pinning `radios`
    (fester Kanal je Band) – weder ein Band je AP abschalten noch `antenna-gain` (EIRP) noch Sendeleistung. Idee:
    `radios` → `{"<ap>"={"5"="off"}}` (keine Provisionierung dieses Bands, Radio aus) und `antennaGain` je AP und
    Band (Parameter in der RouterOS-wifi-Doku prüfen; hält er beim Provisionieren durch den CAPsMAN?). Alternative
    ohne Framework: eigener Außen-AP (dieselbe 5-GHz-Regel). Offen, Entscheidung des Nutzers.
    *Neuer Anlass 2026-11-13 (Nutzer):* Die Antennen einer CRS418 im Stahlrack sollen per Pigtail und Magnetfuß-Antennen
    aufs Rack (Kabel ≈ 1 m, ≈ 2–3 dB Dämpfung). Befund: Die Radios haben kein `min-antenna-gain`, `monitor` zeigt die
    volle EU-EIRP als `tx-power` und blieb mit `antenna-gain=5` am Interface gleich (ROUTEROS-QUIRKS). Vor der
    Umsetzung klären, ob `antenna-gain` wirkt und wo (Interface oder Konfiguration) – Pegelmessung an einem festen
    Empfänger mit und ohne Wert. Wirkt die Formel „Sendeleistung + Gewinn ≤ Limit“ und rechnet RouterOS ohne Wert mit
    0 dBi, sendet ein Gerät mit externen Antennen über dem Limit → `antennaGain` je AP und Band dann für alle Geräte mit
    abnehmbaren/externen Antennen eintragen.
    *Ergebnis 2026-11-16 (Pegelmessung vor Ort, ROUTEROS-QUIRKS):* `antenna-gain` wirkt an der CRS418 nicht
    (Pegel und `tx-power` unverändert), `tx-power` wirkt (−9,5 dB bei 10 statt 20). Folgerung: statt `antennaGain`
    **`txPower` je AP und Band** (EIRP-Grenze bei externen Antennen von Hand einhalten); dazu ein **Kanal-Pool je AP**
    (z. B. `radios` → `{"cm1"={"5"="5180,5200,5220,5240"}}`, falls das Pinning Listen schon trägt – prüfen). Nebenbefund:
    5745–5825 MHz nur 14 dBm statt 23 dBm auf 5180–5240.

### 20 · IoT-Isolation ausbauen – Rest (Stand bis 2026-11-11)

20. **IoT-Isolation ausbauen – Rest** (umgesetzt: isolierte VLANs, DP3.1; Test an echten APs und Switches:
    [TEST-STATUS.md](TEST-STATUS.md#offen-auf-hardware)): **Proxy als Ziel** (transparent, Filter nach Domain) für
    Geräte, deren Cloud-Adressen häufig wechseln; gerätespezifische Freigaben über kleinere Zonen erproben
    (eigenes VLAN/PPSK-Gruppe je Gerätegruppe). – **Freigaben je Client** (Wunsch 2026-10-13): eine
    Freigabeliste nur für einzelne Clients einer Zone gelten lassen (Quelle = Namen aus `leases.rsc` oder IPs),
    statt für die ganze Zone und ohne eigenes VLAN. Anlass: Ein einzelnes Gerät braucht seine Cloud (z.B. ein
    PV-Wechselrichter), `iot="*allow:<Liste>"` erlaubt diese Ziele aber jedem Gerät der Zone. Bis dahin gilt
    sie zonenweit.

Stand 2026-11-03, bevor die Punkte in TODO.md auf ihren offenen Rest gekürzt wurden.

6. ~~**Plan-Modus**~~ – *erledigt (DG3.4):* `$cfmPlan host=<n>`, Probelauf gegen `work/` (ohne
   `*.post.rsc`). Offen: Grenze der Berichtsgröße bei sehr großen Plänen prüfen.
7. ~~**RouterOS-Versionspflege**~~ – *erledigt (DV1.2):* `$cfmUpgrade` (sofort oder einmaliges
   Wartungsfenster, auch Downgrade), Pakete vom Manager, automatisches Aufräumen. RouterBOOT-Firmware
   nach dem Update *erledigt*: `agent.rsc` erkennt `current-firmware != upgrade-firmware` (auf
   Hardware bestätigt: hAP AX² blieb nach einem RouterOS-Update sonst dauerhaft auf der alten
   Firmware stehen) und stößt selbst einen weiteren Neustart an. Zusatzpakete (`wifi-qcom-be`,
   `container`, `iot`, `ups` …) auf arm und arm64 auf Hardware gelaufen (2026-09-26). Offen: Pakete
   auf den Backup-Manager spiegeln. ~~Vorabversionen im Labortest~~ (TODO 36, erledigt).
<!-- -->
15. **WireGuard-Rolle** (Fernzugang, Standortkopplung; Schlüssel aus dem Vault).
16. ~~**WLAN-Ausbau**~~ – *erledigt (DW2.2):* PPSK per Multi-Passphrase-Gruppen, nächtliche
    Kanal-Neuwahl, Kanalbericht `$cfmChannels`. Offen: **WPA2/WPA3-Enterprise** (externer RADIUS
    oder User Manager); Kanalbericht und PPSK-VLANs mit echten APs testen (CHR hat keine Radios).
<!-- -->
20. **IoT-Isolation ausbauen** – *bis auf den Proxy erledigt 2026-10-12 (DP3.1):* `isolate="yes"` am VLAN
    mit Ausnahmen `isolateAllow`, Filter am Eingang der Client-Ports (Access-Ports mit `hw=no`,
    WLAN über die Liste `cfm-iso`), Freigaben mit Ports je Eintrag (`"ziel:tcp/443"`). Labor:
    `e2e-mlag.sh` Schritt 10, `e2e.sh` Schritt 9. Offen: Test an echten APs und Switches (siehe
    [TEST-STATUS.md](TEST-STATUS.md#offen-auf-hardware)), Proxy als Ziel. – (nach DR2.3/DR2.4): gerätespezifische Freigaben über kleinere Zonen
    erproben (eigenes VLAN/PPSK-Gruppe je Gerätegruppe); Freigaben nur für bestimmte Ports;
    Proxy als Ziel (transparent, Filter nach Domain) für Geräte, deren Cloud-Adressen häufig
    wechseln. WLAN-Client-Isolation trennt laut MikroTik nur Clients am selben AP – für
    isolierte Zonen über mehrere APs zusätzlich einen Bridge-Filter auf den APs (nur zum Gateway).
    – **Freigaben je Client** (Wunsch 2026-10-13): eine Freigabeliste nur für einzelne Clients einer
    Zone gelten lassen (Quelle = Namen aus `leases.rsc` oder IPs), statt für die ganze Zone und ohne
    eigenes VLAN. Anlass: Ein einzelnes Gerät braucht seine Cloud (z.B. ein PV-Wechselrichter),
    `iot="*allow:<Liste>"` erlaubt diese Ziele aber jedem Gerät der Zone. Bis dahin gilt sie zonenweit.
21. ~~**Weniger `/file/find` im Manager-Tick**~~ – *erledigt (DG4.1):* Zugriffe auf bekannte Dateinamen per
    `/file/get <Name>` statt Suche (CHR, 600 Dateien: 0,05 statt 8 ms), `cfmMB` je Sitzung gemerkt,
    `archiveKeep` standardmäßig 5, `$cfmRelease` lädt den Prüfer aus `work/`. Nachtrag 2026-10-11:
    auch die Geräte prüfen bekannte Namen per `get`; schneller wird das Apply erst durch DG4.4. Offen: auf Geräten mit
    USB-Stick prüfen, ob er die Dateiliste bremst. – Hardware-Befund (CRS418, RouterOS 7.22.2): eine
    `/file/find`-Suche kostet ca. 0,23 ms je Datei in `/file` (624 Dateien: 120 ms, 351: 80 ms).
    Fast jede Funktion (`cfmMB`, `cfmWrite`, `cfmRead`, `cfmJson`) sucht sich ihre Datei so;
    ein Tick lief mit 624 Dateien 87 s, nach dem Aufräumen (`archiveKeep` 3, Supout weg) 33 s.
    Überlappende minütliche Läufe führten zu `action timed out` und aufgestauten Scheduler-Jobs
    (Abhilfe: Job-Sperre je Scheduler, Onboarding-Tick lädt im Leerlauf nichts,
    Schrittmarken `cfm: tick …` im Log). Offen: `cfmMB` einmal zwischenspeichern, Dateisuchen
    bündeln, `archiveKeep` als Default niedriger; auf Geräten mit USB-Stick prüfen, ob er die
    Dateiliste bremst. Auch `$cfmRelease` gegen den eigenen Prüfer: nach einem Framework-Update
    meldet der alte Prüfer auf dem Manager neue Zonenkennzeichen (`*wan`) als Fehler, das erste
    Release braucht dann `force=yes` (Henne-Ei; künftig Prüfer aus dem neuen Archiv laden).
<!-- -->
37. ~~**Mindestgröße in `$cfmPkgFetch`**~~ – *erledigt (DV1.4):* NPK-Kennung (`1e f1 d0 ba`) statt
    Mindestgröße, `$cfmUpgrade … check=yes` listet fehlende Pakete samt Ablageort, der Auftrag nennt
    alle auf einmal. Offen: Prüfsummen von MikroTik (falls es eine Liste gibt). – Pakete unter 100 KB galten als kaputter Download und wurden
    gelöscht; echte Zusatzpakete sind kleiner (`ups` für `arm` ~45 KB). Grenze auf 20 KB gesenkt
    (Admin-Guide 8.6: Pakete für einen Manager ohne Internet von Hand ablegen).
    Besser: echte Prüfung (NPK-Kennung am Dateianfang oder Größe aus einer Prüfsummenliste von
    MikroTik). Außerdem: Ohne Internet am Manager müssen alle installierten Pakete eines Geräts vorab
    in `<pkgPath>/<ver>/` liegen – `$cfmUpgrade` könnte die fehlenden vor dem Auftrag auflisten.
<!-- -->
40. **Lokaler Fallback der APs (DW1.6), offene Punkte** (a vorbereitet, b/c/d/e erledigt) – *40a vorbereitet
    (DW1.8):* `fallback="yes"` an einer SSID schaltet `slaves-static` ein und hängt den virtuellen APs
    eine lokale Kopie an; Test vor Ort (CAPsMAN-Dienst kurz aus). Hardware-Befund beim Ausrollen
    (2026-10-02): Das erste Setzen von `slaves-static=no` (vorher nicht gesetzt) trennt jeden AP kurz
    vom CAPsMAN (3–24 s, „configuration changed“), danach nie wieder. ~~Verbesserung: den Wert nur
    setzen, wenn ein `fallback` es verlangt oder er gerade `yes` ist.~~ – *erledigt 2026-10-04*
    (Labor: `e2e.sh` 14c; ein AP, der den Wert schon gesetzt hat, bleibt unberührt). – Umgesetzt ist die `master`-SSID je Radio
    (`capsman-or-local`, Hardware-Test mit einem cAP ax). Offen: (a) weitere SSIDs als lokale
    virtuelle APs – ob `/interface/wifi/cap slaves-static=yes` die vom CAPsMAN angelegten virtuellen
    APs im Fallback mit ihrer lokalen Konfiguration weiterlaufen lässt, erst mit einer zweiten aktiven
    SSID auf Hardware testen; bis dahin fallen Gast/IoT im Fallback aus. (b) Client im Fallback
    – ~~geprüft~~ 2026-09-27: bei einem CAPsMAN-Ausfall aller APs meldete sich ein Handy nach 2 s
    lokal an und blieb im VLAN der SSID erreichbar. (c) ~~MLO~~ – geklärt: im Fallback ohne MLO (Radios vom Werks-MLD `mld1`
    gelöst, DW1.6); lokales MLO wäre ein eigener Ausbau. ~~(d) Anzeige, wenn ein AP im
    Fallback läuft~~ – erledigt: Der Agent meldet `wfb` (CAP an, aber kein CAPsMAN verbunden) und
    schreibt eine Warnung ins Log, `$cfmStatus` zeigt „WLAN lokal“; eine Benachrichtigung hängt an 2. (e) ~~Dynamisches MLD~~ – ein
    CAPsMAN auf einem hAP be³ legte das MLD eines Wi-Fi-7-CAP beim ersten Kontakt abgeschaltet an
    (siehe ROUTEROS-QUIRKS.md, Hardware); 2026-09-27 geprüft: von Hand eingeschaltet, blieb es nach einem
    Neustart des CAPsMAN an, und nach einer Neuprovisionierung (neue Namen, DU2.1) legte er es aktiv
    an. Nur beim allerersten Kontakt eines CAP prüfen.
<!-- -->
48. **RouterOS 7.25 (Labor mit 7.25rc1, 2026-10-11)** – Changelog-Punkte und Laborbefunde, die cfm
    berühren:
    * ~~SSH-Client prüft Host-Keys~~ – *erledigt (DS1.5).* Ein frisches oder zurückgesetztes 7.25 brach den
      Bootstrap ab („host key not trusted“), nach einem Update bleibt die Prüfung aus.
    * ~~Version ohne Kanal~~ – *erledigt:* Der Agent meldet `7.25.1 (stable)`; ohne Kanal machte
      `:deserialize` beim Manager eine IP-Adresse daraus (DV1.6).
    * **PoE-Firmware:** 7.25 aktualisiert die PoE-Firmware der 802.3at/bt-Geräte, laut Changelog mit
      kurzer Unterbrechung an allen PoE-Ports. Betrifft Switches, die APs per PoE versorgen: Update im
      Wartungsfenster, die APs starten mit.
    * **FT für MLD-Geräte** („wifi - add fast transition support for MLD devices“): DW2.3 hat MLO
      abgeschaltet, weil der hAP be³ als MLD kein FT anbot. Nach dem Update auf 7.25 mit einem Client
      prüfen, ob MLO mit FT jetzt geht (`wifi.rsc` `mlo`).
    * ~~**Globals über die API**~~ – *geprüft 2026-10-12 (7.25rc1 gegen 7.24.5):* Ein über die API
      gestartetes Skript setzt jetzt `:global`-Variablen in der gemeinsamen Umgebung (7.24.5: nicht).
      Lesen kann `/system/script/environment` weiterhin nur ein User mit `write` und `policy` (getestet
      mit read+api+rest-api+test, +policy, +write, +sensitive: „not enough permissions“). Für den
      Gast-Schalter (DW4.1) ändert sich nichts: HA liest den Zustand weiter per API (bis DW4.2 aus den Regeln,
      seitdem an den Interfaces); `cfmSsid<key>`
      auf der Konsole stimmt ab 7.25 auch nach dem Schalten aus HA.
    * **WebFig** zeigt Dateiinhalte weiter nicht an (DT3.1, Lesezeichen-Editor).
    * **Laborläufe mit 7.25rc1, 7.25rc2 und 7.25 sowie das Update der Standorte auf 7.25:** siehe
      [TEST-STATUS.md](TEST-STATUS.md).
    * **Changelog-Durchsicht:** 7.25rc2 (2026-10-17, für einen Standort) – nichts, was ein Update vor einem
      Router-Umbau nötig macht; das PoE-Firmware-Update (kurze Unterbrechung aller PoE-Ports) gehört in ein eigenes
      Wartungsfenster; unter rc1 meldete ein Nutzer hAP-ax³-CAPs mit fehlenden SSIDs (zu rc2 noch keine Meldungen).
      7.25 stable – Punkte für die Hardware: „ethernet - fix occasional packet loss on hAP be3 Media“ (Kabel-Ports an
      einem Standort aus, bis 7.25 läuft), „wifi - add more steering debug logs“ (802.11v-Vorschläge bisher nicht im
      Log), „wifi-qcom - fix disconnects during fast transition roaming“, FT für MLD (DW2.3), PoE-Firmware 802.3at/bt
      (siehe oben, Wartungsfenster).
<!-- -->
51. ~~**Kanalplanung mit den anderen Funknetzen im 2,4-GHz-Band**~~ (Idee des Nutzers, 2026-10-13) –
    *erledigt 2026-10-16 (DW3.5):* `wifi.rsc` → `others`, Kosten mit Nähe-Gewicht (auch Bluetooth und
    Milight), Kanalvorschlag für Zigbee/Thread mit `auto`, Kanalsatz 1/5/9, Warnung in `$cfmCheck`.
    Offen: Energie-Messungen der Koordinatoren einbeziehen. Befund und Herleitung:
    `$cfmWifiScan`/`$cfmChannels` (DW3.2) sehen nur WLAN. Im selben Haus funken oft auch Zigbee, Thread,
    Bluetooth (classic und LE) und proprietäre Funkbrücken (z.B. Milight). Beides berücksichtigen:
    * **Andere Netze bei der Wahl der WLAN-Kanäle:** Site-Daten (z.B. ein Schlüssel in `wifi.rsc`)
      nennen die Netze mit Art und Kanal; `$cfmChannels` rechnet sie in die Kosten ein oder schließt
      WLAN-Kanäle aus, die ein Netz mit festem Kanal überdecken, und warnt, wenn ein Pin das tut.
    * **Kanalvorschlag für neue Netze:** Für ein 802.15.4-Netz mit Kanal `auto` (ein neues Thread- oder
      Zigbee-Netz) den Kanal mit dem größten Abstand zu den WLAN-Kanälen des Plans und zu den übrigen
      802.15.4-Netzen vorschlagen; 26 nur nachrangig (manche Geräte beherrschen ihn nicht oder nur mit
      weniger Leistung).

    | Funk | Kanäle | Verhalten |
    |---|---|---|
    | WLAN 20 MHz | Mitte 2407 + 5·n MHz, belegt Mitte ±10 MHz | fester Kanal je AP (Pins) |
    | 802.15.4 (Zigbee, Thread) | 11–26: 2405 + 5·(k−11) MHz, je etwa 2 MHz | fester Kanal je Netz, jedes Netz einen eigenen. Zigbee wechselt mit Aufwand (schlafende Endgeräte folgen erst beim Aufwachen, manche gar nicht), Thread über das Pending Dataset ohne Neuanlernen |
    | Bluetooth classic | 79 × 1 MHz, 2402–2480 MHz | springt, AFH meidet belegte Kanäle von selbst |
    | Bluetooth LE | 40 × 2 MHz, Advertising 37/38/39 = 2402/2426/2480 MHz | Advertising auf festen Kanälen, Daten springen nach Kanalliste |
    | Milight (LT8900/PL1167) | 2402 + n MHz, je Gerätetyp drei feste Kanäle: RGBW 9/40/71 (2411/2442/2473 MHz), CCT 4/39/74, RGB+CCT 8/39/70 | jeder Befehl auf allen drei Kanälen, ohne Rückmeldung |

    Folgerungen für die Kanalsätze von DW3.2 (umgesetzt in DW3.5):
    * **1/5/9/13** deckt 2402–2482 MHz lückenlos ab, jeder 802.15.4-Kanal liegt in einem WLAN-Kanal.
      Frei wird einer nur, wenn ein WLAN-Kanal im ganzen Haus frei bleibt. Ohne 13 (also **1/5/9**)
      sind 24–26 frei, 23 liegt nur 2 MHz über WLAN 9. Den Satz 1/5/9 probiert `$cfmWifiScan` seit DW3.5
      mit; Sätze aus allen Kombinationen abzuleiten wurde nicht gewählt (Rechenzeit auf dem Manager, DW3.5).
    * **1/6/11:** 15 und 20 liegen in den Lücken, 25 und 26 über 11 (11 endet 2 MHz vor 25). Daher
      stammt die übliche Zigbee-Empfehlung 15/20/25. Auch BLE 38 und 39 liegen außerhalb.
    * Milight RGBW: unter 1/5/9/13 liegen alle drei Kanäle in WLAN-Kanälen, unter 1/5/9 ist 2473 MHz frei.
    * Ein AP direkt neben einem Koordinator kann dessen Empfänger auch auf einem freien Kanal
      übersteuern: 1–2 m Abstand.

    Entschieden 2026-10-16 (DW3.5): Kosten mit Nähe-Gewicht, Daten in `wifi.rsc`, Bluetooth und Milight
    als Kosten. Noch offen: ob Messungen der Koordinatoren einfließen (Energie-Scan je 802.15.4-Kanal aus
    den ZHA-Diagnosedaten bzw. `commissioner energy` in OpenThread; die MikroTik-Radios sehen nur WLAN).
    Quellen: [Zigbee2MQTT, Zigbee-Netz](https://www.zigbee2mqtt.io/guide/configuration/zigbee-network.html),
    [OpenThread Channel Manager](https://docs.silabs.com/openthread/2.5.0/openthread-api/api-channel-manager),
    [TI SWRA475A, BLE-Koexistenz mit WLAN](https://www.ti.com/document-viewer/lit/html/SWRA475A/coexistence-swra4755506),
    [Argenox, BLE Advertising](https://argenox.com/library/bluetooth-low-energy/ble-advertising-primer),
    [esp8266_milight_hub, Funkparameter](https://github.com/sidoh/esp8266_milight_hub/blob/master/lib/Radio/MiLightRadioConfig.cpp),
    [Milight-Funkprotokoll (Hackaday)](https://hackaday.io/project/5888-reverse-engineering-the-milight-on-air-protocol/log/18456-in-the-radio-domain).
<!-- -->
54. **LibreNMS anbinden: SNMPv3 und Syslog** (entschieden 2026-10-16) – *umgesetzt 2026-10-29 (DU4.3):* `global.rsc` →
    `snmp` (Community authPriv nur von `from`, `public` aus, Passwörter `snmp.auth`/`snmp.priv` im Vault),
    `syslogFormat` (Standard `syslog`), Hostfile `location`; Admin-Guide 8.12. *SNMP an einem Standort bestanden
    2026-10-30* (Befunde: hAP be³ meldet nur CPU-Temperatur und -Takt, keine Spannung/Leistung – die liefert der
    PoE-Switch je Port als Sensor; der CAPsMAN (wifi-Paket, 7.25) zeigt unter `…14988.1.1.1` nur drei Zähler des alten
    `wireless`-Pakets mit 0, keine Clients – Signal/SSID bleiben bei `$cfmFind`/cfm-Monitor; direkt am CAP noch
    ungeprüft). ~~**Offen:** Syslog~~ (*2026-11-01 über Graylog, LibreNMS liest mit, 8.15*); **Offen:** Geräte per LibreNMS-API aus dem Inventar anlegen (Nutzer: später; von Hand geht
    `lnms device:add --v3` mit den v3-Daten aus den Einstellungen, Admin-Guide 8.12). – LibreNMS übernimmt Verlauf und
    Messwerte (FDB/ARP mit Suche, LLDP-Karte, Port-Graphen, Alerts) und wird der geplante externe
    Syslog-Server (22). Rolle `base`: SNMPv3 authPriv nur von der LibreNMS-Adresse, Freigabe UDP 161 im
    input-Block, Schlüssel `snmp` in `global.rsc`, Passwort über den Vault/`$cfmSecretPush`; `syslog`
    zeigt auf LibreNMS. Optional: Geräte aus dem Inventar per LibreNMS-API anlegen. Vorher am hAP per
    `snmpwalk` prüfen, was das `wifi`-Paket über SNMP liefert (seit 7.17 „wifi fields“ in der
    MIKROTIK-MIB; ob die Clients am CAPsMAN dabei sind, ist offen – sonst bleiben Signal/SSID bei
    `$cfmFind`/cfm-Monitor). Standorte, die nur per WireGuard erreichbar sind: Peer für den LibreNMS-Server.
    * **Netz (entschieden 2026-10-16):** Steht der LibreNMS-Server in einem Client-VLAN, bekommt er eine
      **zweite Schnittstelle im MGMT-VLAN** (feste Adresse, ohne Gateway, kein IP-Forwarding auf dem
      Host). SNMP-Abfragen und Syslog laufen nur über diese Adresse, Weboberfläche, Updates und Alerts
      über die bisherige. Die Geräte geben SNMP nur dieser MGMT-Adresse frei – nicht über `mgmtExtra`,
      das vollen Management-Zugang gäbe. Verworfen: ganz ins MGMT-VLAN (dort kein Internet für Updates
      und Alerts), im Client-VLAN lassen mit gezielter Freigabe (Monitoring-Zugang aus dem Client-LAN).
<!-- -->
58. **Schaltbare SSID ohne Unterbrechung der übrigen** (entschieden 2026-10-17) – *(a) umgesetzt 2026-10-20
    (DW4.2), seit 2026-10-21 an einem Standort ausgerollt, Test beim ersten Schalten offen:* Provisioning mit
    `create-enabled`, die Skripte schalten nur die
    Interfaces der SSID; Umstieg und Rückweg im Admin-Guide 6.8. Auf Hardware klären: Startet das Abschalten
    eines virtuellen AP das Radio neu? ~~Was macht erneutes Provisionieren bei vorhandenen festen Interfaces
    (neue SSID in `wifi.rsc`, geänderter Pin)?~~ *Geklärt 2026-10-26 (DW4.3):* RouterOS legt sie neu an,
    eingeschaltet; der Apply warnt bei veralteten CAP-Radios, `cfm-reprov` provisioniert nacheinander. Aufräumen der festen Interfaces eines abgebauten AP (bisher von
    Hand, Admin-Guide 7.4); bleiben beim Abschalten von `capsmanRadios` feste Interfaces der eigenen Radios
    stehen? Zusammenspiel mit `slaves-static` (DW1.8). (b) bleibt der Rückfall. – Ausgangslage: `cfm-ssid-<key>-on/-off`
    (DW4.1) ändern die Provisioning-Regeln und provisionieren alle Radios neu; das baut je Radio Master und
    alle virtuellen APs neu auf, alle SSIDs aller APs sind gleichzeitig ~3 s weg. Zwei Ansätze, in dieser
    Reihenfolge: (a) **statische Interfaces** – Provisioning mit `action=create-enabled` statt
    `create-dynamic-enabled`; feste Interfaces auf dem CAPsMAN lassen sich einzeln ab-/anschalten
    (dynamische nicht: „can not change dynamic interface“). Auf Hardware prüfen (CHR hat keine Radios):
    Betrifft das Abschalten nur den virtuellen AP, oder startet RouterOS das Radio trotzdem neu? Dazu
    klären: Aufräumen fester Interfaces, wenn ein AP verschwindet; Namen (`name-format`) und die Zuordnung in
    Home Assistant; Zusammenspiel mit `slaves-static` (DW1.8). (b) Falls (a) nichts bringt: **nacheinander
    provisionieren** – je AP `/interface/wifi/radio/provision` mit einigen Sekunden Abstand, damit nie alle
    APs gleichzeitig dunkel sind und Clients zu einem Nachbarn wechseln können; die Unterbrechung je AP bleibt.
<!-- -->
63. ~~**NTP-Umleitung je VLAN**~~ (Wunsch des Nutzers, 2026-10-23) – *umgesetzt 2026-10-23 (DN2.2):* OpenBeken-Lampen
    haben einen fest eingebauten NTP-Server und bekommen in der IoT-Zone ohne Internet keine Zeit. `vlans.rsc`
    `"ntp"="redirect"` leitet `udp/123` aus dem VLAN an jedes Ziel außer dem Router auf dessen NTP-Server um.
    Am 2026-10-24 an einem Standort ausgerollt (Regel zählte sofort). Offen: Zeit an einer Lampe prüfen.
64. ~~**„Erledigt“-Meldung für neue RouterOS-Versionen (`ros`)**~~ – *umgesetzt 2026-10-27 (DU4.2):* `ros` als Zustand
    (`roso`), `off` sobald alle aktuell bzw. „überholt“, Felder `key`/`ver`; offene Frage entschieden: keine
    Ausnahmeliste, ausgelassene Geräte beim Empfänger abhaken. Empfänger in HA: HA-Session. – (Wunsch des Nutzers, 2026-10-26, aus der
    HA-Session) – *Anlass:* Home Assistant macht aus jeder `action`-Meldung einen Eintrag in einer
    To-do-Liste, der täglich im Bericht steht, bis man ihn abhakt. `ros` kommt nur einmal (`"state":"once"`),
    ein „wieder ok“ gibt es nicht. Folge an einem Standort: Der Eintrag zu 7.24.5 (11.10.) stand nach dem
    Update weiter als erster Punkt im Bericht, die neue 7.25 (24.10.) darunter wurde übersehen. *Ziel:* Sobald
    kein aufgenommenes Gerät mehr älter ist als die gemeldete Version, meldet cfm das einmal, der Empfänger
    schließt die Aufgabe. Vorschlag (Details entscheidet die Umsetzung):
    * **`ros` als Zustand statt einmalig:** beim Melden `st="on"` statt `once` und die offene Version in
      `meta/notify.dat` merken (z.B. `roso`, mit Präfix `v` wie `rosv`, wegen `:deserialize`).
    * **Prüfung „alle aktuell“ in jedem `$cfmNotifyTick`**, nicht nur beim täglichen Abruf: dieselbe Schleife
      wie beim Melden (`status.dat` `ros`, `$cfmVerGe`), braucht kein `upgrade.mikrotik.com`. Damit kommt die
      Meldung kurz nach dem letzten `$cfmUpgrade`. Ist kein Gerät mehr älter als `roso`: `$cfmNotify ev="ros"
      host="" st="off" msg="RouterOS <ver> auf allen Geräten"` und `roso` leeren. Scheitert die Zustellung,
      bleibt `roso` stehen und der nächste Tick versucht es erneut (wie bei den übrigen Zuständen).
    * **Neuere Version, während eine ältere offen ist** (z.B. 7.25.1 vor dem Update auf 7.25): erst `off` für
      die alte („überholt durch 7.25.1“), dann `on` für die neue. Dann bleibt beim Empfänger nie mehr als
      eine RouterOS-Aufgabe offen.
    * **Schlüssel im JSON:** neues Feld `key`, damit der Empfänger `off` und `on` ohne Textvergleich
      zuordnet: `"<ev>:<host>"` wie in `meta/notify.dat`, bei `ros` `"ros:<ver>"`. Zusätzlich bei `ros` das
      Feld `ver`. Bestehende Empfänger, die nur `level`/`device`/`message` lesen, laufen unverändert weiter.
    * **Bewusst ausgelassene Version:** Der Nutzer hakt die Aufgabe beim Empfänger ab. cfm meldet dieselbe
      Version nicht erneut (bleibt wie heute über `rosv`). Kommt später doch das `off`, findet der Empfänger
      keine offene Aufgabe mehr, das ist harmlos.
    * **Offene Frage:** Geräte, die absichtlich auf einer älteren Version bleiben (z.B. 16-MB-Geräte, siehe
      38), verhindern das `off` dauerhaft. Reicht Abhaken von Hand, oder braucht es eine Ausnahmeliste
      (z.B. `rosHold` in `global.rsc`)? Ebenso offen: Ein später aufgenommenes älteres Gerät öffnet heute
      keine neue Meldung.
    * **Doku:** Admin-Guide (Tabelle der Meldungsarten, `ros`, Felder) und `docs/de/home-assistant.md`
      Abschnitt 7 (Felder `state`, `key`, `ver`, Hinweis: `off` schließt die Aufgabe; Beispiel für
      `todo.update_item … status: completed`). Labor: `on` beim Melden, `off` genau einmal nach dem Update
      aller Geräte, überholte Version während `on`, Zustellfehler mit Wiederholung.
    * **Empfänger an einem Standort (macht die HA-Session):** `automation.mikrotik_meldung_empfangen` legt
      `key` in die Beschreibung der Aufgabe und hakt bei `state=off` die offene Aufgabe mit diesem Schlüssel
      ab. Das gilt dann auch für `update` und `lizenz`, die schon heute ein `off` schicken, deren Aufgabe
      in HA aber bisher offen bleibt. Bitte der HA-Session über den Nutzer melden, wenn Feldnamen und
      Release stehen.
65. **Fremdgerät mit der Haupt-SSID bzw. am gemeinsamen Dock ins Gäste-VLAN** (Wunsch des Nutzers, 2026-10-26)
    – *Anlass:* Ein Firmen-Laptop soll nicht ins Hauptnetz, ist aber kein richtiger Gast (kennt die
    Haupt-SSID). Er hängt zeitweise an derselben Dockingstation wie der Admin-Laptop, der dort über
    NetworkManager das ungetaggte Haupt-VLAN und getaggt alle übrigen VLANs nutzt (auch MGMT). Zwei Teile:
    * ~~**(a) WLAN: VLAN je MAC über die Access-List**~~ – *umgesetzt 2026-10-27 (DW2.6):* `"wifi"="yes"` an der
      Lease, Einträge je MAC vorn im Block `wcut`; auf Hardware offen: Weitergabe von `vlan-id` an die CAPs,
      FT-Roaming. – *Vorschlag war:* `/interface/wifi/access-list`
      mit `mac-address` und `vlan-id` (am CAPsMAN angenommen, Probe 2026-10-26). Geht auch mit WPA3 und FT;
      PPSK scheidet für die Haupt-SSID aus, Multi-Passphrase verlangt WPA2 (DW2.2). Vorschlag: aus den Leases
      ableiten. Eine Lease mit MAC in einem VLAN, das nicht das VLAN der SSID ist, ergibt einen Eintrag vor
      den Signal-Grenzen (`wcut`/`wacl`, DW2.5), mit denselben Grenzen; oder ausdrücklich in `wifi.rsc`
      (`"clients"={"<mac>"={"vlan"=175}}`). Auf Hardware klären: Gibt der CAPsMAN `vlan-id` aus der
      Access-List an die CAPs weiter (wie bei PPSK)? Roaming/FT zwischen APs; Clients mit zufälliger MAC je
      SSID (Windows: stabil je Netz) – `$cfmCheck` könnte auf lokal verwaltete MACs hinweisen. Labor: Regeln
      und Reihenfolge (CHR ohne Radios).
    * **(b) Kabel am gemeinsamen Dock** – *wartet auf 802.1X* (WPA-Enterprise/RADIUS, TODO 16): Port mit
      dot1x und MAC-Auth, VLAN vom RADIUS. Die einfachen Wege tragen nicht: Eine Switch-Regel je MAC
      (`src-mac-address` + `new-vlan-id`; das Menü gibt es auf dem QCA-8386 eines hAP be³, Wirkung
      ungetestet) scheitert, wenn das Dock für beide Laptops mit seiner eigenen MAC sendet (ohne
      MAC-Passthrough). Den Port ungetaggt ins Gäste-VLAN zu legen (`hybrid:<gast>`, Admin-Laptop dann
      mit getaggtem Haupt-VLAN) wäre ohne Code möglich, schickt aber jedes Gerät ohne NM-Profil ins
      Gastnetz. **Rückfall, wenn 802.1X zu lange dauert oder zu aufwändig wird:** das Port-Profil des
      Dock-Ports umschalten – von Hand oder automatisiert über Home Assistant, z.B. nach dem Muster der
      Schalt-Skripte (DW4.1/DW4.2: Skript `cfm-port-<name>-<profil>` mit `dont-require-permissions`, Zustand
      in einer Datei, die jeder Apply übernimmt, damit ein Release nicht zurückschaltet).
<!-- -->
67. **VIP als Gateway, obwohl der Internet-Router im selben Netz steht** (Befund an einem Standort und Wunsch des
    Nutzers, 2026-10-31) – *umgesetzt 2026-10-31 (DR3.2):* `vlans.rsc` → `"asymRouting"="internet"` am WAN-VLAN
    (Standard aus): `raw`-Regel `notrack` für Verkehr aus dem Netz ins Internet, Hinweg über die Router, Antwort
    direkt vom Internet-Router; Admin-Guide 8.13. **Offen:** Hardware-Test (Server mit Gateway VIP: TCP ins
    Internet, Ausfall des Internet-Routers – interne Wege bleiben, VRRP-Wechsel), Portfreigabe auf einen Host mit
    Gateway VIP. **Ziel danach:** Transfernetz für den Internet-Router (dann VIP für alle, zweiter Anschluss als
    Backup möglich), der Schalter entfällt.
68. **DNS der Router: Upstream, Adblock, Ausnahmen, Weiterleitung je Domain, Abfrage-Log** (Wunsch des Nutzers,
    2026-10-31) – *umgesetzt 2026-10-31 (DN3.1):* optionale `dns.rsc` (Admin-Guide Kapitel 4). ~~**Offen:**
    Abfrage-Log über Syslog~~ – *erledigt 2026-11-01:* `log.syslog=yes` an Graylog, eigener Stream per Regex auf
    `query from`/`done query:`/`local query:`/`[adlist]`, Index-Set eine Woche (Admin-Guide 8.15; ein Router mit vielen
    Clients ~4,6 Zeilen/s, ~270 MB Index am Tag). Hardware: Adlisten laden und RAM auf vier Routern ok, 2026-10-31. **Offen:** die
    Resolver-Container eines Standorts nach Parallelbetrieb abbauen; Selbstbedienung für Clients siehe 69;
    Namensschema der Standorte für `forward` (später, mit einem Standort-VPN der Router); DoH als Option.
69. **DNS-Selbstbedienung für Clients: eigene Abfragen sehen, gesperrte Domain freischalten** (Wunsch des Nutzers,
    2026-10-31, DN3.2) – *umgesetzt am selben Tag:* `dns.rsc` `self` (Admin-Guide Kapitel 4), Lesezeichen cfm-DNS
    (`tools/editor/cfm-dns.js`), Skript `cfm-dnsreq` der Rolle `router`, Labor `e2e.sh` Schritt 14l. *Hardware
    bestanden 2026-10-31* (hAP ax³ als VRRP-Master, 7.25: Freischaltung nach 3 s, dauerhaft/löschen ok, 20 000
    Log-Zeilen in 2,3 s gelesen). Befund: Nach `$cfmSecret` verteilt erst der nächste Tick das Passwort – sofort
    mit `$cfmSecretPush host=` (Admin-Guide 8.14). **Offen:** `www-ssl` für die Anmeldung; befristete Freischaltung auch auf den anderen Routern (VRRP-Wechsel);
    `mgr-check.rsc` nähert sich der 60-KB-Grenze (55 KB) – beim nächsten Prüfblock aufteilen.
<!-- -->
73. **Feature-Module (DG4.6)** (Wunsch des Nutzers, 2026-11-02) – *umgesetzt am selben Tag, Labor grün, Hardware teils:*
    `lib/<Rolle>.<Feature>.rsc`, geladen per `$cfmFeat` nur bei Nutzung: `router.dns` (+ Skript-Rumpf
    `router.dnsreq`), `router.wg`, `router.limit`, `base.sshkeys`, `base.snmp`, `base.iso`, `base.bond`; Skript-Rümpfe
    des CAPsMAN `capsman.ssid`, `capsman.ssidcheck`, `capsman.reprov` (`$cfmBody`).
    `roles/router.rsc` 41,6 → 27,3 KB, `roles/base.rsc` 38,8 → 27,6 KB. `tools/upload-seed.sh` lädt nur die
    Module hoch, die die Site nutzt (`tools/feature-module.py`), und entfernt die übrigen auf dem Manager;
    `$cfmCheck` stoppt ein Release, dem ein genutztes Modul fehlt. Grün: `rsc-check` (Regel `feature-modul`),
    `feature-module-test.py`, `upload-seed-test.py` (nachgebauter SFTP-Server). Das CHR-Labor lief in der
    Cloud-Sitzung nicht (kein KVM, `download.mikrotik.com` gesperrt).
    * *Labor 7.25 (2026-11-02, erledigt):* `e2e.sh` 410, `e2e-vrrp.sh` 137, `e2e-mlag.sh` 72, `e2e-onboard.sh` 14 –
      alle ohne Fehler (Labor-Skripte mit `--all-features`). Übergangsprobe alter Stand (vor DW1.11) → DG4.6 ohne
      `--all-features` (Modulauswahl aus den Seed-Daten): Release ringweise und zweites Release ok.
    * *Hardware, Standort ohne DNS-Selbstbedienung (2026-11-02, erledigt):* `upload-seed.sh` ließ genau die sieben
      ungenutzten Module weg (bond, iso, snmp, ssid, ssidcheck, dns, dnsreq), `$cfmCheck` ohne Fehler, Release
      ringweise inkl. Router ohne Rollback, zweites Release mit neuem Manager-Code ok; kein `cfm-dnsreq`, WireGuard,
      Queues, SSH-Schlüssel und `cfm-reprov` unverändert.
    **Offen:**
    * Hardware an einem Router mit `dns.rsc`: `/system/script/get cfm-dnsreq source` prüfen
      (Kopf `:local dur …`/`:local deny …` für cfm-DNS, Rumpf als Funktion `$dnsreq`), cfm-DNS-Freischaltung einmal
      durchspielen; dort auch die Listen „nicht hochgeladen“/„entfernt“ von `upload-seed.sh`.
    * Nachtrag: Die WLAN-Skripte des CAPsMAN kommen ebenfalls aus Rümpfen (`capsman.ssid`, `capsman.ssidcheck`,
      `capsman.reprov`, `$cfmBody`); Labor `e2e.sh` Schritt 14 (schaltbare SSID, Auto-Aus, `cfm-reprov`) prüft sie.
    * Weitere Kandidaten: `mgr-check.rsc` (57 KB) aufteilen, bevor die
      60-KB-Grenze greift (`$cfmRelease` lädt den Prüfer aus `work/` – dann beide Dateien). Nicht empfohlen:
      RouterOS-Update/Firmware aus dem Agent (DG4.3: heikelster Pfad).

## Behobene Fehler

* ~~**Labor-Wackler Backup-Manager cm2 in `e2e.sh` 14b/14c**~~ – *behoben 2026-12-03, bestätigt 2026-12-25* (7.25.2, 2026-11-26, TEST-STATUS): erster Lauf zwei ✘ in
  14b (cm2 Apply v20, Backup wartet auf den SFTP des Primary), zweiter Lauf 14b grün, dafür 6 ✘ in 14c: Rolle
  `manager-backup,ap` ohne WLAN-Teil angewendet, Folgeprüfungen ebenso. Danach am Labor dreimal von Hand richtig.
  Vermutung: Zeitfehler mit dem Spiegel des Backups (Warnung „Spiegel unvollstaendig“ zur selben Zeit; `invrole`
  baut die Manifeste ohne neues Release). Bei Wiederkehr vor dem Stoppen das Agent-Log von cm2 und `meta/` des
  Spiegels sichern. *Wieder 2026-11-30* (7.25.2, erster von drei Läufen): 7 ✘ im Block „cm2 als AP“, der Agent
  meldete `ok` mit einem älteren Stand; beide Wiederholungen grün. *Nachtschicht 2026-12-02:* `e2e.sh` sichert bei
  einem ✘ in 14b/14c die Diagnose selbst (`$LAB/diag-cm2-<Schritt>-<Zeit>.txt`: Log, Jobs, `meta/` und `rings.dat`
  von cm2, Sicht von cm1). Sechs frische Läufe mit 7.25.2 (einer vollständig 620/620, fünf bis vor 14d. je 395/395):
  kein ✘, keine Diagnose. *Lauf 7 (2026-12-03):* 2 ✘ in 14b, Diagnose ausgewertet: Nach dem Release v19 zog cm2 seinen
  Spiegel knapp 2 min lang (cm1 gab zugleich v20 heraus), der SFTP-Server von cm1 beantwortete solange den
  Manifest-Abruf des Agenten auf cm2 nicht (`connection timeout`), nach 8+16+32+64 s „kein Manager erreichbar“.
  Die 14c-Variante („ok“ mit älterem Stand) passt dazu: Scheitert der Primary, fragt `$cfmFetch` den nächsten
  Manager der Liste, auf dem Backup also u.U. den eigenen, älteren Spiegel. *Behoben:* `$cfmFetch` wartet auf einem
  Backup-Manager erst, bis dessen Spiegel fertig ist (`cfmMirBusy`, höchstens 5 min). *Bestätigt:* Die
  Gesamttests vom 2026-12-21 (660), 24. (712) und 25. (714, 715, 731, 730) liefen in 14b und 14c ohne ✘.
* ~~**Inventar kann alle übrigen Geräte verlieren**~~ (auch 0.9.x) – *behoben 2026-12-25 (Labor `e2e.sh` 14j, DM2.6):* Zwei
  Aufrufe von `$cfmInvLoad` zugleich teilten sich `cfmInv`, einer bekam ein leeres Inventar. Speicherte er danach, stand nur
  noch das neue Gerät darin. Im Betrieb nicht beobachtet, im Labor mit drei Skripten zugleich 53 von 1200 Aufrufen.
* ~~**Release bricht mit Fehlern ab, die es nicht gibt**~~ (auch 0.9.x) – *behoben 2026-12-25 (Labor `e2e-mlag.sh` Schritt 8,
  neue Prüfung in `e2e.sh` 14j):* Der Tick las für den Abgleich der Verkabelung alle Hostfiles und lud die neueste Version
  nach, während die Release-Prüfung mit `work/` rechnete (`cfm-MGR019 … 2 Fehler`). Jetzt belegt `$cfmDataLock` die Daten (DM2.4).
* ~~**Neue Geräte mit `flash/` lassen sich nicht aufnehmen**~~ (0.9.2) – *behoben 2026-12-25 (Labor `e2e-onboard.sh`
  Schritt 6):* Seit DG4.7 liegt alles, was der Agent vor der ersten Sicherung schreibt, unter `cfm/`. `flash/cfm` legte
  danach niemand mehr an, und `/system/backup/save` legt kein Verzeichnis an: `cfm-APL000 failure: invalid file name`. Mit
  0.9.2 nachgestellt. Geräte, die schon mit einer früheren Version liefen, hatten das Verzeichnis. Abhilfe unter 0.9.2:
  `/file/add type=directory name=flash/cfm` auf dem Gerät.

* ~~**PPSK-Passphrase aus dem Vault erreicht neue Einträge erst mit `$cfmSecretPush`**~~ – *behoben 2026-11-28
  (Labor `e2e.sh` Schritt 14):* Legt die Rolle einen PPSK-Eintrag neu an, fordert sie den Secret-Push an (SV 0, wie bei
  einer neuen SNMP-Community oder einem neuen API-User); der Manager schiebt die Passphrase mit dem nächsten Tick, am
  CAPsMAN über das Nachfassen nach 30 s. Hardware: beim nächsten neuen PPSK-Eintrag. Befund bis dahin (Hardware
  2026-11-28, zweiter Standort, 7.25.2): Die Rolle legt einen PPSK-Eintrag (`cfm:mpp:<SSID>.<Name>`) mit einem Zufallswert an, die echte
  Passphrase bringt der Secret-Push. Wird das Secret wie empfohlen **vor** dem Release gesetzt, läuft der Push, bevor es
  den Eintrag gibt (`ok false`), und wiederholt sich danach nicht – Clients bekommen „falsches Passwort“ (Log `key
  handshake timeout (wrong pass)`). Abhilfe bis dahin: nach dem Release `$cfmSecretPush` (trennt keine Clients).

* ~~**Backup-Manager: Einspielen der Manager-Module scheitert**~~ – *erledigt 2026-11-27 (Hardware):* seit DM1.1.1
  liefen v108, v110, v119 und v122 (10 Module ersetzt/neu, `add=3;rem=0;set=7`) an einem Backup-Manager (hAP be³
  Media, 7.25.1, Flash) ohne Fehler und ohne Rollback. Text bis dahin:
  (`roles/manager.rsc`, hAP be³ Media 7.25.1,
  2026-11-08): zweimal `no such item (/file/get; line 26)` gleich nach dem Ersetzen eines anderen Modul-Skripts,
  Rollback mit Neustart; von Hand nicht nachgestellt. Abwehr seit DM1.1.1 (erst lesen, dann setzen, Wiederholung,
  Log-Zeile mit Dateiname). Bleibt hier, bis ein Framework-Update an einem Backup auf Flash durchläuft; tritt es
  wieder auf, steht die Datei im Log.

* ~~**98 – VLAN-ID über 255 mit VRRP ohne `vrid`**~~ – *behoben 2026-11-26 (DR1.6, Labor `e2e.sh` Schritt 9):*
  `$cfmCheck` meldet als Fehler: VID über 255 mit Netz und VRRP ohne `vrid`, `vrid` außerhalb 1–255, doppelte
  VRRP-ID (auch gegen VIDs bis 255) und VID über 255 ohne `net` und ohne `l3=no`; `vrid` an einer VID bis 255 ist eine
  Warnung. Text bis dahin:

  * **98 – VLAN-ID über 255 mit VRRP ohne `vrid`** (Befund 2026-11-24 bei der Doku-Prüfung, nicht beobachtet):
    `roles/router.rsc` nimmt die VID als VRRP-ID, über 255 den VLAN-Schlüssel `vrid`. Fehlt er, legt die Rolle das
    VRRP-Interface ohne gültige `vrid` an (Apply-Fehler, Rollback). `$cfmCheck` sollte das vorher melden (VID > 255,
    `l3` nicht `no`, ein Router mit `routerId` → `vrid` 1–255 und eindeutig). Dokumentiert ist `vrid` seit 2026-11-24
    (Admin-Guide 4, Kopf von `vlans.rsc`); ebenso braucht ein solches VLAN `net` (`$cfmNet`).

* ~~**Gast-Kopie im lokalen Fallback sendet nicht**~~, ~~**Mit PPSK geht die normale Passphrase der SSID nicht
  mehr**~~ und ~~**`cfm-iso` nach dem Neuverbinden veraltet**~~ – *auf Hardware behoben (TODO 74):* PPSK 2026-11-17
  (DW2.2.1, normale Passphrase im VLAN der SSID, FT-Roaming mit PPSK zwischen den APs), Fallback weiterer SSIDs
  2026-11-18 (DW1.12), `cfm-iso` nach der Rückkehr 2026-11-23 (DW1.12.2, TODO 94). Frühere Texte:

  * **Gast-Kopie im lokalen Fallback sendet nicht** (DW1.8/DW1.8.1, Hardware 2026-11-16, hAP ax² als CAPs, 7.25):
    RouterOS nimmt die vom CAPsMAN angelegten Slaves im Fallback außer Betrieb, auch mit `slaves-static` und lokaler
    Konfiguration daran; nur die Master-SSID sendet lokal weiter. *Neu gelöst 2026-11-16 (DW1.12, TODO 84):* eigene
    lokale virtuelle APs je Fallback-SSID, geschaltet vom Skript `cfm-fallback` (alle 10 s); `slaves-static` schaltet
    cfm ab. Im Labor geprüft ohne Funk, Test vor Ort offen (74 a).
  * **Mit PPSK geht die normale Passphrase der SSID nicht mehr** (DW2.2, `lib/lib-wifi.rsc`, Secret-Push): RouterOS
    ignoriert die `passphrase` eines Profils mit `multi-passphrase-group`. Fix: Für jede SSID mit `ppsk` einen
    Gruppeneintrag ohne `vlan-id` (Kommentar z.B. `cfm:mpp:<ssid>`) mit der Passphrase aus `psk.<ssid>` anlegen – auf
    dem CAPsMAN und im lokalen Fallback der APs; der Secret-Push setzt ihn wie die übrigen Einträge. Weil Ändern oder
    Entfernen eines Eintrags dessen Clients trennt: Secret-Push und Rolle setzen die Passphrase nur, wenn sie sich
    ändert (Vergleich vor dem `set`; ob ein `set` mit gleichem Wert trennt, ist offen), und legen Einträge nicht neu an.
    Admin-Guide (PPSK) und DW2.2 ergänzen. Bis dahin ist die betroffene SSID an einem Standort aus.
  * **`cfm-iso` nach dem Neuverbinden veraltet** (DP3.1/DW1.8, `roles/ap.rsc`; *auf Hardware bestätigt 2026-11-12 und
    2026-11-16*): Der CAP legt seine virtuellen APs nach jedem Neuverbinden (mit `slaves-static` auch nach jedem
    Neuprovisionieren) mit neuen Namen an; das statische Mitglied in `cfm-iso` zeigt dann ins Leere, bis Rolle oder Agent
    nachtragen (bis zu 15 min greift der Bridge-Filter für Gäste nicht). *Neu gelöst 2026-11-16 (DW1.12):* Ohne
    `slaves-static` keine neuen Namen beim Neuprovisionieren; das Skript `cfm-fallback` trägt zwei Takte (~20 s) nach
    dem Wiederverbinden nach – an jedem AP mit isolierten VLANs. Im Labor geprüft, Test vor Ort offen (74 c/d).

* **CI rot seit 2026-11-12 (`wifi-sign-test.py`)** – *behoben 2026-11-19:* `ubuntu-latest` zieht auf Ubuntu 26 um;
  dessen cairo schreibt PDF 1.7 mit komprimierten Objekt-Streams, die MediaBox `595.27` steht nicht mehr im Klartext.
  Der Test sucht jetzt auch in den entpackten Streams. Die Schritte danach (QR-Encoder, `upload-seed.sh`,
  `new-site.py`) liefen in der Zeit nicht, lokal geprüft grün.

* ~~**Zweiter Apply nach `slaves-static` stellt noch einmal um**~~ und ~~**`fallback="yes"` hängt keine lokale Kopie an**~~ –
  *gegenstandslos 2026-11-16 (DW1.12):* cfm setzt `slaves-static` nicht mehr (nur noch einmal ab) und hängt keine
  Kopie mehr an die Slaves des CAPsMAN, die RouterOS im Fallback ohnehin außer Betrieb nimmt. Frühere Texte:

  * **Zweiter Apply nach `slaves-static` stellt noch einmal um** (DW1.8.1, Labor 7.25.1, 2026-11-05): Nach dem
    Umstellen startet `cfm-apfollow` den zweiten Apply; der setzt `slaves-static` erneut („gesetzt: /interface/wifi/cap:
    slaves-static“) und legt `cfm-apfollow` noch einmal an – ein zusätzliches Neuverbinden des CAP, danach ist Ruhe.
    In zwei Läufen gesehen, in den Läufen auf 7.25 nicht. Von Hand nicht nachgestellt: Mit zwei VMs (CAPsMAN + CAP,
    7.25.1) bleibt der Wert nach dem Neuverbinden `true`. Ursache offen; bis dahin `fallback` an weiteren SSIDs nur zu
    ruhiger Zeit einschalten. Der e2e-Test traf das Zeitfenster nur manchmal (wackelt).
  * **`fallback="yes"` hängt keine lokale Kopie an** (DW1.8, `roles/ap.rsc`): Die Rolle erkennt die SSID eines vom
    CAPsMAN angelegten virtuellen AP an `configuration.ssid` bzw. `monitor`→`ssid` – am CAP ist beides leer, die SSID
    steht nur in `monitor`→`about` („mode: AP, SSID: Gast“). Folge: Nur `slaves-static` wirkt, im Fallback fällt die
    SSID weiter aus. Fix: SSID ersatzweise aus `about` lesen (Text nach `SSID: ` bis `,`/`;` – wie schon der Kanal
    im Agent), im Probelauf melden, wenn ein virtueller AP ohne erkennbare SSID bleibt.

* ~~**Tick des Backup-Managers bricht ab: `no such item (/file/get; line 237)`**~~ – *behoben 2026-11-16 (DM3.3):*
  `$cfmIsPrimary` lädt die Daten in `:onerror` und nimmt sonst die Managerliste aus `cfm-conf`; `$cfmNotifyBackupTick`
  lädt ebenso tolerant. Labor: `e2e.sh` Schritt 10. (Befund im Labor 7.25.1, 2026-11-08, cm2: ohne geladenes `cfmG`
  las `$cfmLoadData` `work/global.rsc`, das der Backup nicht spiegelt; der Tick fiel samt Spiegel aus.)

* ~~**`cfm-drop` für DHCP-Discover beim Umschalten eines Ports**~~ – *behoben 2026-11-08 (DR2.5.1):* Der input-Block
  `fwb` verwirft `udp 68->67` mit Quelle `0.0.0.0` still. (Befund 2026-11-06 an einem Standort, hAP be³ Media 7.25:
  bei jedem Umschalten einmal `cfm-drop input: in:ether5 … 0.0.0.0:68->255.255.255.255:67`.)

* ~~**Manager-Funktionen fehlen nach einem Neustart bis zum ersten Tick**~~ – *behoben 2026-11-08 (DM2.1.1):*
  Scheduler `cfm-mgr-boot`. (Befund beim Ausfalltest an einem Standort, 2026-11-08.)

* ~~**`upload-seed.sh --site` lädt Labor-Hostfiles der Vorlage auf den Manager**~~ – *behoben 2026-11-08 (Nachtrag
  DT2.2):* Mit `--site` und Overlay kommen die Hostfiles nur noch aus dem Overlay; Dateien direkt in `work/`, die die
  Vorlage ergänzt, nennt das Skript (Test in `upload-seed-test.py`). (Befund an einem Standort, v104: `hosts/ap1.rsc`,
  `cm1.rsc` … standen auf dem Manager und in jedem Release; dort gelöscht.)

* ~~**Taster startet das Umschalt-Skript nicht**~~ – *im Code behoben 2026-11-06 (Nachtrag DP1.4), Release offen:*
  Die Rolle setzt `on-event="/system script run cfm-port-<name>-toggle"` zusammen mit `hold-time=0s..1m`. (Befund
  hAP be³ Media, 7.25: Mit `on-event=<Skriptname>`, wie die MikroTik-Doku es beschreibt, startete kein Druck etwas,
  `run-count` blieb 0, kein Log; auch von Hand gesetzter Code wirkte erst nach einem `set hold-time=…`.)

* ~~**Benachrichtigung doppelt, wenn `$cfmNotifyTick` zweimal zugleich läuft**~~ – *behoben 2026-11-06 (Nachtrag
  DU4.1):* Sperre `cfmNotBusy`, ein zweiter Aufruf wartet bis 60 s, eine Sperre älter als 5 min verfällt. (Befund
  Labor 7.25.1, `e2e.sh` „kein zweites Mal“: Ein Aufruf von Hand neben dem Scheduler-Tick las dasselbe
  `notify.dat`, jede Meldung ging gut eine Sekunde versetzt zweimal hinaus.)

* ~~**Apply scheitert am Manager-Modul: „no such item (/file/get)“ in `roles/manager.rsc`**~~ – *behoben 2026-10-29:*
  `$cfmGetFiles` überschreibt geänderte Dateien per `/tool/fetch`, gelöscht werden nur Dateien, die das Manifest
  nicht mehr nennt (DG4.5); im CHR nicht nachstellbar, beim nächsten Framework-Update
  eines Standorts beobachten. (Befund 2026-10-28,
  Hardware: CRS418 als Router + Manager, 7.25, Framework-Update mit geänderten `mgr-check`/`mgr-show`):
  `failed roles/manager.rsc: Script Error: no such item (/file/get; line 26)` → Rollback per Backup-Load, Neustart.
  Nach dem Neustart lagen alle Dateien in `cfm/dl` mit dem neuen Stand und ließen sich über den Namen lesen.
  Vermutung: `$cfmGetFiles` löscht eine geänderte Datei und lädt sie unter demselben Namen neu; RouterOS hält die
  gelöschte noch als Eintrag ohne Inhalt (Eigenheit, siehe ROUTEROS-QUIRKS.md), `/file/get <Name>` trifft ihn.
  Beheben: geänderte Dateien nicht vorher löschen (`/tool/fetch` überschreibt), nur Dateien entfernen, die nicht
  mehr im Manifest stehen; ggf. `/file get` der Rolle `manager` bei „no such item“ nach kurzer Pause wiederholen.
  Labor: im CHR bisher nicht aufgetreten (e2e lädt Manager-Module bei jedem Framework-Update).
* ~~**Neue SSID: CAPsMAN bis zum nächsten Manager-Tick aus, eigene Radios ohne virtuelle SSIDs**~~ – *behoben
  2026-10-29 (DW1.11):* `$cfmPush` fasst bei CAPsMAN-Geräten alle 30 s nach (`cfm-mgr-follow`) und pusht die Secrets,
  sobald einer SV 0 meldet; schaltet der Push den CAPsMAN ein und hat er eigene Radios, folgt dort ein erzwungener
  Apply. Labor: `e2e.sh` Schritt 14 (6-GHz-Profil); die eigenen Radios nur auf Hardware. (Befund 2026-10-28,
  Release mit drei neuen SSIDs, Passphrasen vorher im Vault): Erst der Apply legt die Security-Profile `cfm-<ssid>` an,
  ein Secret-Push davor geht für sie ins Leere. Der Apply auf dem CAPsMAN schaltet ihn deshalb aus (`$cfmPskMissing`)
  und fordert den Push an (SV 0); der kommt erst mit dem nächsten Manager-Tick (bis 10 min, so lange kein WLAN aus
  dem CAPsMAN). Außerdem überspringt die Rolle bei ausgeschaltetem CAPsMAN die eigenen Radios (`capsmanRadios`), der
  Push schaltet ihn zwar ein, provisioniert sie aber nicht – sie behalten bis zum nächsten Apply (Reapply 1 d) nur den
  Master. Abhilfe von Hand: `$cfmSecretPush`, `$cfmPush host=<cm> force=yes`, `cfm-reprov`. Beheben: Manager pusht
  sofort, wenn ein Gerät nach dem Apply SV 0 meldet (`$cfmCollect`/Tick des Release-Ablaufs), und der Secret-Push
  provisioniert die eigenen Radios, wenn er den CAPsMAN einschaltet (oder fordert einen Apply an).
* ~~**Erzwungener Apply einer `bad`-Version lässt `bad` stehen**~~ – *behoben 2026-10-29:* Der Agent löscht `bad`
  nach einem erfolgreichen Apply derselben Version; Labor: `e2e.sh` Schritt 7. (Befund 2026-10-28, gleiche Gelegenheit):
  `$cfmPush host=<g> force=yes` wendete v31 an (`res=ok`), `bad` blieb v31 – `$cfmStatus` zeigt „bad v31 ok“, die
  Benachrichtigung `apply:<g>` bleibt offen, der tägliche Reapply wird als „fehlerhaft markiert“ übersprungen. Erledigt
  sich mit dem nächsten Release (ältere `bad` blendet der Manager aus). Beheben: im Agent nach erfolgreichem Apply
  `bad` löschen, wenn es die angewendete Version ist; Labor: `e2e.sh` Schritt 7 (force nach bad) um den Status ergänzen.
* ~~**Labor: Die MNDP-Prüfung in `e2e.sh` Schritt 14 schlägt vereinzelt fehl**~~ – *behoben 2026-10-27:* wartet bis
  70 s auf das erste Paket. (2026-10-20, ein Lauf von vier,
  drei Labore parallel): In den 40 s mit `pvid=10` an cm1:ether3 kam kein MNDP-Paket von cm2 an (Zähler der
  Regel 0, kein Log), obwohl `discover-interval` 30 s ist; derselbe Code bestand im Parallellauf. Wieder
  2026-10-25 (7.25, zwei Labore parallel; von Hand nachgestellt bestanden). Beheben:
  statt fest 40 s auf das erste Paket warten (bis etwa 70 s).
* ~~**Labor: `Rekey SFTP cm2` in `e2e.sh` Schritt 14g schlägt vereinzelt fehl**~~ – *behoben 2026-10-27:* wartet,
  bis auf cm2 kein Agent läuft, und wiederholt bei „gerade nicht möglich“ einmal. (2026-10-23, ein Lauf von zwei
  mit demselben Code): `$cfmRekey host=cm2 sftp=yes` meldete `busy` – auf cm2 lief gerade der Agent (bzw. stand
  `cfm-watchdog`), dann lehnt der Rekey bewusst ab (`mgr-vault.rsc`); die Folgeprüfung „cfmd-cm2 unverändert“
  scheitert mit. Beheben: im Test vorher warten, bis auf cm2 kein Agent läuft, oder `$cfmRekey` wiederholt
  nach kurzer Pause.
* ~~**Umbenennen einer festen Lease löscht sie beim ersten Apply**~~ (Befund 2026-10-18, 7.24.5): In
  `leases.rsc` dieselbe Lease (gleiche MAC und Adresse) unter neuem Namen → der Plan zeigt
  `übernommen: … lease:<VID>:<neu>` (Kommentar wird umgeschrieben) **und** `entfernt: … lease:<VID>:<alt>` –
  beides trifft dasselbe Objekt, danach fehlt die Lease auf allen Routern. Erst ein zweiter Apply
  (`$cfmPush host=<r> force=yes`) legt sie neu an. Der DNS-Name ist richtig. Bis zur Korrektur: nach einem
  Umbenennen die Leases prüfen und ggf. erneut pushen. Beheben: Objekte, die in diesem Lauf übernommen wurden,
  nicht mehr als verwaist entfernen (gilt vermutlich für jeden `$cfmEnsure`-Typ mit natürlichem Schlüssel);
  Labor: `e2e.sh` mit Umbenennen einer Lease. – *behoben 2026-10-19:* `$cfmEnsure` nimmt beim Übernehmen
  den bisherigen `cfm:`-Schlüssel des Objekts aus dem Index, `$cfmPrune` sieht es nicht mehr als verwaist
  (gilt für alle Typen). Labor: `e2e.sh` Schritt 9 benennt eine Lease um.
* ~~**Steering `kick` über 59 s ist nie idempotent**~~ (Befund 2026-10-17): `wifi.rsc` → `kick`="90s"
  setzt `transition-time=90s`, RouterOS liest `1m30s` zurück – jeder Apply auf dem CAPsMAN meldet
  `geändert: /interface/wifi/steering wst:<n>: transition-time` (set=2). Harmlos; beheben durch
  Normalisieren (Sekunden in RouterOS-Schreibweise) vor dem Vergleich oder in `$cfmEnsure` allgemein für Zeiten.
  – *behoben 2026-10-19:* `$cfmSame` vergleicht zwei Dauern als Text (`1m30s`, `90s`) über `:totime`.
* ~~**Steering `count`="unlimited" ist nie idempotent**~~ (Befund 2026-10-22 an einem Standort):
  RouterOS liest `transition-request-count=unlimited` als Zahl 4294967295 zurück, `$cfmSame` verglich sie
  mit `[:tonum "unlimited"]` – jeder Plan des CAPsMAN meldet `geändert: … wst:<n>: transition-request-count`
  (set=1, harmlos, die eigenen Radios werden dabei nicht neu provisioniert). – *behoben am selben Tag:*
  `$cfmSame` nimmt „unlimited“ bei Zahlen als 4294967295; Labor `e2e.sh` (Einzeltest neben dem für Dauern).
* ~~**Nach dem Schalten einer SSID (DW4.1) baut der nächste Apply das Provisioning neu**~~ (Befund 2026-10-19,
  7.24.5): Die Skripte `cfm-ssid-<key>-on/-off` ändern `slave-configurations` direkt, die Signatur des
  Regelblocks `wprov` (`sig=` im Kommentar) und `<cfm>/wifi-local.txt` stammen aber vom letzten Apply. Der
  nächste Apply meldet `Regelblock /interface/wifi/provisioning wprov neu aufgebaut` mit gleichem Inhalt und
  provisioniert die eigenen Radios des CAPsMAN neu (`capsmanRadios`, ~3 s ohne WLAN). Beheben: die Skripte
  auch Signatur und Merker nachführen lassen, oder Signatur und Merker ohne die schaltbaren SSIDs bilden
  und deren Zustand getrennt vergleichen. – *behoben 2026-10-20 (DW4.1):* Die Skripte führen beides nach
  (Tabelle je Kombination der Schaltzustände aus dem Apply); passen Regeln und Zustand nicht zusammen,
  startet der Apply das Schalt-Skript. Labor: `e2e.sh` Schritt 14. *Seit DW4.2 gegenstandslos:* Schalten
  ändert die Regeln nicht mehr, Tabelle und Nachführung sind entfallen.
* ~~**Manager mit Rolle `router` im Onboarding-VLAN:**~~ Dieselbe Adresse (`.250+routerId`) legen die
  Onboarding-Funktion (`obip:<VID>`) und die Rolle `router` (`ip:<VID>`) an; die Rollen übernehmen sie
  abwechselnd (`übernommen: /ip/address ip:88` und Kommentarwechsel in jedem Plan; seit der Korrektur der
  Lease-Umbenennung 2026-10-19 erscheinen beide als „übernommen“). Harmlos, aber jeder Apply zählt sie mit. Eine der beiden sollte die Adresse der anderen als ihre ansehen.
  – *behoben 2026-10-20 (Code-Review):* Legt die Rolle `router` im Onboarding-VLAN dieselbe Adresse an
  (VRRP `.250+routerId`, sonst das Gateway), lässt die Rolle `manager` ihre `obip:<VID>` weg; die Adresse
  gehört dann `ip:<VID>`. Der erste Apply danach übernimmt sie einmal (`übernommen: … ip:<VID>`), danach
  bleibt der Plan leer. Labor: mit `lib/lib.rsc` auf einer CHR nachgestellt (eine Adresse, zuletzt als
  `obip:88` getaggt): vorher je Lauf `set=2`, nachher einmal `set=1`, danach 0; `e2e-vrrp.sh` als
  Regression (dort liegen Manager- und Router-Adresse verschieden). Am Standort mit dem nächsten Release
  prüfen: Probelauf des Managers ohne `ip:88`.
* ~~**`$cfmAudit op=purge` meldet FEHLER für dynamische Folgeobjekte**~~ – *behoben 2026-10-27:* `get` auf ein
  eben verschwundenes Objekt liefert ohne Fehler nur `.id`, das Audit prüft jetzt, ob es das Objekt noch gibt;
  zugleich verschoben solche Zeilen die Nummern (`sel=A2` konnte ein anderes Objekt treffen als im Bericht). Labor: `e2e.sh`
  Schritt 5. – (Befund 2026-10-17: ein
  VLAN-Interface samt Adresse entfernt, zwei FEHLER-Zeilen für Objekte, die RouterOS dazu dynamisch
  angelegt hatte): Sie verschwinden mit dem entfernten Objekt, das Löschen danach scheitert.
  Harmlos, aber verwirrend; dynamische Einträge beim Purge überspringen.
* ~~**`$cfmStatus` zeigt bis zum nächsten Manager-Tick den alten Stand:**~~ – *behoben 2026-10-20 (DU1.5):*
  `$cfmStatus` holt den Status von Geräten mit Ist ≠ Soll oder ausstehendem Apply vorher selbst ab. Labor:
  `e2e.sh` Schritt 11. – Nach einem Release stand ein
  Gerät noch mit der alten Version da, obwohl es längst angewendet hatte; erst `$cfmCollect` holte den
  Status. Vorschlag: `$cfmStatus` holt veraltete Status selbst ab (oder weist auf `$cfmCollect` hin).
* ~~**Labor 2026-10-11: cm1 nimmt keine Anmeldung mehr an.**~~ – *geklärt und behoben 2026-10-12:* Wettlauf
  zwischen dem Apply des Managers und `$cfmLoadData` (DM2.3, Sperre
  `cfmApplyBusy`); nachgestellt in Labor B (Push an cm1 plus paralleles `$cfmLoadData` → `adminUser`
  aus `global.rsc` statt aus dem Hostfile), mit der Sperre nicht mehr, `e2e.sh` Schritt 14i. Der
  Fehler bestand schon vorher; unter Last (zwei Labore parallel) wurde das Fenster groß genug.
  Ursprünglicher Befund: Im ersten `e2e.sh`-Lauf mit DG2.5/DS1.5
  (7.24.5, parallel zu einem zweiten Labor) scheiterte ab Schritt 14 jede Anmeldung an cm1: admin
  (leeres Passwort) und netadmin per SSH und an der seriellen Konsole, `cfmd-sw1` per SFTP-Key von sw1,
  `/system/ssh-exec` von cm2 als `cfm`.
  Der Manager-Tick von cm1 lief weiter, er meldete sich alle 10 min per Key an cm2 und sw1 an. Mit demselben
  Code und Diagnose alle 5 s (freier Speicher 40 MB, Platz 68 MB) lief Schritt 14 danach fehlerfrei. Die
  VM-Disks gingen mit dem nächsten `fresh` verloren. Tritt es wieder auf: VM nicht neu aufsetzen, Disk
  sichern (`qemu-img convert`), dann zuerst prüfen, ob cm1 neu gestartet ist (Uptime im Status) und ob
  ein Rollback lief (Log von cm2/sw1 und `cfm/state/cm1/status.dat` im Spiegel von cm2).
* ~~**Manager-Ticks starten gleichzeitig:**~~ – *erledigt (DM2.2):* Der allgemeine Tick wartet bis zu
  60 s auf einen laufenden Onboarding-Tick und setzt während seiner Arbeit `cfmTickBusy`, der
  Onboarding-Tick wartet bis zu 30 s darauf und lässt dann seine Minute aus. – `cfm-mgr-tick` (alle `mgrTick`) und `cfm-mgr-onb-tick` (jede
  Minute) haben beide `start-time=startup` und laufen deshalb zur selben Sekunde los, im Labor mit
  `mgrTick=1m` jede Minute. Bisher nur als Zeitversatz beobachtet (Onboarding-Test: Status von ob1
  und Rückstellung des Onboarding-Ports einige Sekunden später, einmal ein leerer Status beim Lesen).
  Vorschlag damals: Start des Onboarding-Ticks versetzen oder beide Ticks gegenseitig ausschließen.
  Vor DM2.2 (DM2.1) übersprang sich nur jeder Tick selbst, solange sein eigener Vorlauf noch lief.
* ~~**WireGuard-Fernzugang: Rückweg zu cm1 selbst startet nicht zuverlässig ohne Anstoß.**~~ –
  *erledigt, am 2026-09-24 auf Hardware bestätigt:* Nach frischem `nmcli connection up` läuft der
  Verkehr zum MGMT-Netz sofort durch den Tunnel (Quelle ist die Tunnel-Adresse), SSH zu cm1 klappt
  auf Anhieb. Ursache war das früher überlappende
  Peer-Subnetz im MGMT-Netz (RouterOS legt dafür keine Route an, dazu Proxy-ARP); seit dem eigenen
  WireGuard-Subnetz (`wireguard.rsc` → `net`) ist das behoben.
