# Teststand

*English (Überblick, Geräte, Offen auf Hardware): [../en/TEST-STATUS.md](../en/TEST-STATUS.md)*

Was im CHR-Labor und auf echter Hardware geprüft ist und was auf Hardware noch offen ist (Stand 2026-12-25).
Wie die Labortests laufen: [Admin-Guide Kapitel 15](admin-guide.md#15-testlabor) und
[tools/chr-lab/README_de.md](../../tools/chr-lab/README_de.md). Nummern wie DW1.5 verweisen auf
[DECISIONS.md](DECISIONS.md), Nummern wie „TODO 58“ auf [TODO.md](TODO.md), Eigenheiten von RouterOS stehen in
[ROUTEROS-QUIRKS.md](ROUTEROS-QUIRKS.md).

Neue Ergebnisse kommen hierher: ein Laborlauf unter [Läufe je RouterOS-Version](#läufe-je-routeros-version), ein
Hardware-Ergebnis mit Datum unter [Bestanden](#bestanden), was noch fehlt unter [Offen auf Hardware](#offen-auf-hardware).

## Überblick

* **Labor:** Alle Tests laufen fehlerfrei mit RouterOS 7.25.2 und 7.25.3, deutsch und englisch, zuletzt am 2026-12-27 für
  1.0 (Gesamttest 749 Prüfungen, VRRP 255, MLAG 78, Aufnahme 31 bis 46 je Variante, Wizard 24) und am 2026-12-28 für 1.0.1
  (Gesamttest 761, VRRP 261, der Rest wie bei 1.0). Der Entwicklungsstand 1.1 lief am 2026-12-31 mit 7.25.3 (Gesamttest 795
  Prüfungen, VRRP 272). Funkteile lassen sich auf CHR nicht testen. Alle früheren Läufe, auch mit 7.24.x und 7.26beta1, stehen
  unter [Läufe je RouterOS-Version](#läufe-je-routeros-version).
* **Hardware:** cfm läuft an zwei Standorten mit 15 Geräten, überall mit 1.0.1-rc1 und RouterOS 7.25.3, am ersten (vier Geräte)
  seit dem 2026-12-29, am zweiten (elf Geräte) seit dem 2026-12-30; am zweiten routen seit dem
  17.10. vier Geräte alle VLANs per VRRP hinter einer Fritz!Box. Die gefundenen Fehler sind behoben
  ([DONE.md](DONE.md#behobene-fehler)) oder stehen in [TODO.md](TODO.md#bekannte-fehler) unter „Bekannte Fehler“.
* **Noch nicht auf Hardware:** Beförderung und Rekey mit dem Backup-Manager (Spiegel und Ausfallmeldung am
  2026-11-08 bestanden), Onboarding gegen Werks-Configs von Routern
  und CRS-Switches, `txPower`/Band aus je AP
  (DW3.7), LACP-Bonds, MLAG und isolierte VLANs an Switches (DP2.1, DP2.2, DP3.1), dazu Einzelfragen unter [Offen auf Hardware](#offen-auf-hardware). Plane für jeden weiteren
  Gerätetyp einen Pilotbetrieb mit einem Testgerät ein. Neu seit 2026-11-05: `$cfmSniff mirror=` (DU2.3.1), Pakete
  auf dem Backup (TODO 7); der umschaltbare Port (DP1.4) nur an einem hAP be³ Media, nicht an einem CRS.

## Labor (CHR)

### Was die Tests abdecken

* `e2e.sh` (Gesamttest): Manager-Bootstrap mit Reset, Aufnahme, Firewall, Probelauf, `$cfmShow`/`$cfmDiff`,
  Prüfung, Rollback und Watchdog-Rollback, Backup-Manager, Schlüsselwechsel, Archiv, Router-Rolle mit festen
  Leases, DNS-Namen, NTP-Umleitung und Bandbreitenlimit, DNS der Router samt Selbstbedienung, Netzplan, PPSK
  (mit normaler Passphrase und `ppskOnly`), WLAN-Scan, CAPsMAN-Rolle und -Umzug, AP-Rolle mit Fallback-Skript
  `cfm-fallback` (Abschalten von `slaves-static`, Abgleich von `cfm-iso` nach dem Verbinden und im Agent, DW1.12),
  Pool/`txPower`/Band aus je AP (DW3.7), Mitschnitt per `$cfmSniff`, Bestandsgeräte, Admin-Keys je User, Benachrichtigungen, Gerätesuche, NetBox-Abgleich (`$cfmNetbox`, Ethernet-Ports im Status, `tools/netbox-compare.py` gegen einen kleinen Plan, DT2.3),
  SNMPv3, Syslog-Inhalt, Feature-Module, ein RouterOS-Downgrade auf 7.24.5 und das eingebaute Update von einem
  Spiegel; seit 2026-11-11 Freigaben nach Domain und je Client (Schritt 14m, DR2.8/DR2.9); seit 2026-11-16 die Ausgabe
  von `$cfmCheck` (Schritt 7), `$cfmIsPrimary` ohne Daten auf dem Backup (Schritt 10) und Manager-Module aus `work/`
  samt Sperre nach einem Rollback (Schritt 17, DM1.4); seit 2026-11-23 Zertifikate (Schritt 14n, DS3.6): Schlüssel und CSR
  auf dem Gerät, Signer mit Test-CA über SSH als `cfm-cert` ohne Schreibrecht, `cfm-cert-pull`, Import mit Kette, Bindung
  an `www-ssl`/`api-ssl`, Erneuern mit neuem Schlüssel, Aufräumen; seit 2026-11-26 die VRRP-IDs in `$cfmCheck` (Schritt 9, DR1.6), der API-User
  auf beiden Managern und `cfm_fleet.py` über die API (14c, DU4.5) sowie ein von BPDU-Guard gesperrter Port in Status,
  `$cfmStatus` und `cfm-fleet` (Schritt 18, DU4.4).
  Seit 2026-12-26 das Notfall-Kit (Schritt 20, DM3.5): Gerät ohne Konfiguration, Skript über die serielle Konsole
  (`console.py`), Sicherung vom Manager aus, Neuaufnahme. Seit 2026-12-29 auch der einzige Manager ohne seine Dateien, wie nach
  Netinstall (DM3.5.2).
* `tools/editor/cfm-qr-test.py`: QR-Encoder des WLAN-Schilds (gjs erzeugt, libzbar dekodiert), auch in der CI.
* `tools/editor/cfm-radios-test.py`: Kanalvorschlag in `wifi.rsc` übernehmen (node; nur das gescannte Band, Rückweg-Kommentar), auch in der CI.
* `e2e-onboard.sh`: automatisches Onboarding mit Werks-IP (14 Prüfungen), im CAPs-Modus per DHCP (15), hinter
  einem nicht verwalteten Switch (18) und im device-mode `home` (`devmode`, 20: Warten, erneute Probe, Freigabe per
  hartem Neustart der VM, DO1.9).
* `e2e-vrrp.sh`: drei VRRP-Router hinter einem Internet-Router im LAN (5 VMs) – VIPs und DHCP nur auf dem Master,
  DHCP und DNS im LAN, das zugleich WAN ist, Zonen-Policy mit fester NAT-Adresse, `mgmtExtra`, WireGuard über die
  VIP, `asymRouting`, Ausfall und Rückkehr des Masters, kurzer Master-Ausflug eines Backups, Ausfall zweier Router;
  seit 2026-11-11 Standortkopplung (Schritt 5d: Gegenstelle in einer VRF auf inet, Schlüssel, Tunnel am Master, Routen
  über die VIP, Policy, DNS-Weiterleitung; 6/7: Tunnel folgt dem Master; 12: Abbau) und DynDNS gegen `fake-ddns.py`
  (DR4.3, DR4.4); seit 2026-12-30 dort auch die eigene Domain unter der des Standorts (DR4.3.3).
* `e2e-mlag.sh`: LACP-Bonds, MLAG-Paar, isolierte VLANs und Aus/Ein eines Client-Ports nach dem Profilwechsel
  (TODO 109; 5 VMs, e1000-Karten).
* `e2e-wizard.sh`: Konfigurations-Wizard (TODO 113): Site aus `wizard-lab.json` per `new-site.py --from`, Manager,
  Secrets und Onboarding eines Routers mit den Befehlen aus der erzeugten `ONBOARDING.md` in deren Reihenfolge,
  `$cfmCheck` ohne Fehler, Verkabelung gegen die erzeugten `links` (24 Prüfungen). Ohne Labor:
  `tools/sitewizard-test.py`, `tools/wizard/wizard-test.py` (Parität Python/JS, Bedienung und ZIP in Firefox headless),
  `tools/netbox-export-test.py`.

### Läufe je RouterOS-Version

* **7.24.2:** Gesamttest grün (2026-10-02, 169).
* **7.24.5:** alle Skripte grün – 2026-10-02 `e2e.sh` 169, Onboarding 14/15/18, `e2e-vrrp.sh` 79; 2026-10-20 (Code-
  Review) `e2e.sh` 323, `e2e-vrrp.sh` 118, Onboarding 14/15/18, `e2e-mlag.sh` 72; 2026-10-20 abends `e2e.sh` 328,
  `e2e-vrrp.sh` 120, Onboarding 14/15/18, `e2e-mlag.sh` 72; 2026-12-07/08 (Branch `dev-0.9.1`, `b5cc88d`) `e2e.sh`
  651/651, Onboarding 34/31/34 (Einzelheiten unter 7.25); 2026-12-14/15 (Release-Kandidat 0.9.1, `a0f4f4f`) `e2e.sh`
  658/658, `e2e-vrrp.sh` 221/221, Onboarding 34/34.
* **7.25rc1 (2026-10-12):** alle Skripte grün – `e2e.sh` 292, Onboarding 14/15/18, `e2e-vrrp.sh` 79. Abends mit
  DP2.1, DP2.2 und DP3.1: `e2e.sh` 294, `e2e-mlag.sh` grün. Befunde und Changelog-Punkte: TODO 48.
* **7.25rc2 (2026-10-13):** alle Skripte grün – `e2e.sh` 298 (mit DU3.2), Onboarding 14/15/18, `e2e-vrrp.sh` 79,
  `e2e-mlag.sh` 72; kein neuer Befund zu cfm.
* **7.25rc2 (2026-10-17, Stand DN1.2):** alle Skripte grün – `e2e.sh` 315, Onboarding 14/15/18, `e2e-vrrp.sh` 79,
  `e2e-mlag.sh` 72. Eine Forumsmeldung aus der Beta-Zeit (Skripte über ~16 kB nach einem Neustart ungültig) ließ
  sich nicht nachstellen: ein Skript mit 45 KB bleibt nach dem Neustart gültig und läuft per Scheduler `startup`.
* **7.25 stable (2026-10-25, erschienen 2026-10-22, Stand `47646d9`):** alle Skripte grün – `e2e.sh` 338 (ein ✘:
  MNDP-Prüfung in Schritt 14, ein bekannter Timing-Fehler, inzwischen behoben, zwei Labore parallel; von Hand
  nachgestellt: erstes Paket nach knapp 20 s, still verworfen), `e2e-vrrp.sh` 120, `e2e-mlag.sh` 72, Onboarding
  14/15/18. 7.25 meldet die Version als `7.25` ohne Kanal-Zusatz; der Agent hängt den Kanal an, `$cfmUpgrade`
  erkennt das Update (Schritt 13, DV1.6).
* **7.25, mit den folgenden Ausbauten:** `e2e.sh` 341 (2026-10-26, DW4.3), 347 und 354 (2026-10-27, DW2.6, DU4.2),
  359 (2026-10-28, DR2.7), 373 (2026-10-29, DU4.3), 374 und `e2e-vrrp.sh` 137 (2026-10-31, DR3.2), 402 (2026-10-31,
  DN3.1/DN3.2), 405 (2026-11-02, DU3.4), zuletzt 410 mit `e2e-vrrp.sh` 137, `e2e-mlag.sh` 72 und Onboarding 14
  (2026-11-02, DG4.6) – alles grün. 2026-11-04 (TODO 73, WLAN-Prüfung in `mgr-checkw.rsc`): 409 von 410, ein ✘
  in der Primary-Überwachung des Backups (Entwarnung „Tick“ blieb aus; vermutlich überschneidet sich der echte Tick
  von cm2 mit dem Test, Code unverändert, bisher nie aufgetreten). Übergang von Hand nachgestellt: ohne installiertes
  `cfm-mgr-checkw` lädt `$cfmCheck` die Datei aus `work/`, ein WLAN-Fehler kommt an, fehlt die Datei: Fehler statt
  ungeprüft.
  2026-11-05 (Fixes aus dem Hardware-Test: DW1.8.1, DW2.2.1, DP3.1.1, `$cfmSniff` DU2.3, Backup-Test ohne echten
  Tick von cm2): `e2e-vrrp.sh` 137, `e2e-mlag.sh` 72, Onboarding 14/15/18 grün; `e2e.sh` 430 von 431 – das ✘ lag
  am Test (startete den Agent für den Abgleich von `cfm-iso` per SSH als admin – so holt er kein Manifest und bricht
  vorher ab; jetzt per `$cfmPush`), danach 431 von 431.
  2026-11-05 abends, **RouterOS 7.25.1** (Ausbauten DP1.4, DU2.3.1, TODO 7 und 64, Laden per `:parse`): erster Lauf
  `e2e.sh` 445 von 448 (Paketspiegel: zwei Spiegel-Läufe zugleich, behoben mit einer Sperre; zweiter Apply nach
  `slaves-static` stellt noch einmal um, TODO „Bekannte Fehler“), `e2e-vrrp.sh` 137, `e2e-mlag.sh` 72, Onboarding
  14/15/18. Abschlusslauf 2026-11-05/06 mit Sperre und `:parse`: `e2e-vrrp.sh` 137, `e2e-mlag.sh` 72, Onboarding
  14/15/18 grün, `e2e.sh` 445 von 447 (Paketspiegel und Dock-Port grün; ✘ doppelte Notify-Meldungen – Tick von Hand
  neben dem Scheduler-Tick, behoben mit der Sperre `cfmNotBusy`, DU4.1 – und ppskOnly-Probelauf – Agent noch
  beschäftigt, Test wartet jetzt); Nachlauf `e2e.sh` 447 von 447.
  2026-11-06, Taster-Fix und rsc-check im Upload: `e2e.sh` 446 von 447 und 445 von 447 (je ein bis zwei bekannte
  Wackler: MNDP mit Quelle 0.0.0.0, zweiter Apply nach `slaves-static` – TODO „Bekannte Fehler“). Abends mit dem
  HA-Port-Schalter (DP1.4.1): erster Lauf 454 von 456 (cm2 holte v19 nicht – der Secret-Push lud Hostfiles und setzte
  damit `cfmHost` auf dem Manager; behoben, lädt keine mehr), danach **456 von 456**.
  2026-11-08 mit TODO 77 (`host=` ohne Groß-/Kleinschreibung, DM1.3): `e2e.sh` **461 von 461**, `e2e-vrrp.sh` 137,
  `e2e-mlag.sh` 72, Onboarding 14/15/18 – alle grün.
  2026-11-08 abends mit DS2.5.1/DM2.1.1/DR2.5.1 (SSH-Sperre am Backup, `cfm-mgr-boot`, DHCP-Discover still):
  `e2e.sh` 467 von 469 – die zwei roten waren veraltete Erwartungen an den input-Block (eine Regel mehr mit
  `dst-port=67`, 10 statt 9 Regeln), korrigiert und auf den laufenden VMs nachgeprüft; `e2e-vrrp.sh` 137,
  Onboarding 14/15/18. `e2e-mlag.sh` erst 71 von 72 (sw2 im zweiten Apply `add=6;rem=3;set=6`, einmalig, sw1 mit
  derselben Rolle sauber), Wiederholung 72 von 72.
  Mit DM1.1.1 (Module erst lesen, dann setzen) nur `e2e.sh`: 451 von 469 – rot nur Fremdursachen: Schritt 13 (ein
  Download von download.mikrotik.com scheiterte, 12 Folgefehler), cm2-Apply 4 min wegen Spiegel/SFTP (DM3.2, 4 Folgen),
  MNDP-Wackler, Schlüssel-Spiegel nach Rekey im Zeitfenster; Module und SSH-Sperre grün.
  2026-11-11/12 mit Standortkopplung, DynDNS und Freigaben nach Domain/je Client (DR4.3, DR4.4, DR2.8, DR2.9; Labor
  neu auf dem Arbeitsrechner aufgesetzt, 7.25.1): `e2e-vrrp.sh` erster Lauf 158 von 162 – die vier Tunnel-Pings in 5d:
  die `dst-nat`-Regel VIP:Port fehlte für die Standort-Tunnel (die Gegenstelle wechselte auf die reale Adresse des
  Masters, wie DR4.2), dazu im Test die VRF-Routen auf inet (`gateway=wgs@site2`) und das MGMT-Ziel; zweiter Lauf 162
  von 163 (Handshake nach der Preemption brauchte länger als 30 s), dritter Lauf **164 von 164**. `e2e.sh` 475 von 477
  – beide roten veraltete Erwartungen (15 statt 14 Manager-Module durch `mgr-checkn.rsc`, `address-list-extra-time`
  kommt als `00:30:00`), Schritt 14m inhaltlich grün (Liste füllt sich über den Router-DNS mit einer echten Antwort
  auf `www.example.com`). Erkenntnis: Der Endpoint der Gegenstelle bleibt nur mit `dst-nat` an der VIP; die
  Distanz-Umschaltung der Routen (Tunnel 1, VIP 10) trägt beim Ausfall, bei der Rückkehr und nach dem Neustart.
  2026-11-16 mit DG2.4.1 (`$cfmCheck` gibt aus), DM3.3 (Backup-Tick ohne Daten), DM1.4 (Manager-Module aus `work/`,
  Sperre nach einem Rollback, neuer Schritt 17), DT3.4.1/DT3.1.2 (Editor): `e2e.sh` erster Lauf 478 von 485 – rot nur
  Schritt 13, ein einmaliger Abbruch des Paket-Downloads auf cm1 (`/tool/fetch`: „Bad message“, 7 Folgefehler; derselbe
  Download gelang im selben Schritt kurz darauf und danach dreimal von Hand), Wiederholung **485 von 485**. Der
  QR-Encoder des Editors hat einen eigenen Test (`tools/editor/cfm-qr-test.py`, gjs + libzbar).
  2026-11-16/17 (Nachtschicht, DW3.6, DW3.7, DW1.12, `upload-seed.sh` mit `ssh`): `e2e.sh` erster Lauf (Stand mit 72)
  495 von 497 – beide rot im neuen Block zu 72: `tx-power` blieb nach dem Entfernen von `txPower` stehen (`$name` in
  `find where`, ROUTEROS-QUIRKS) und eine falsch formulierte Prüfung; zweiter Lauf (alles) 493 von 501 – rot nur
  Schritt 13, wieder ein Abbruch des Paket-Downloads („Bad message“, 8 Folgefehler; vom Rechner aus gleich danach
  HTTP 200), alle neuen WLAN-Prüfungen grün; Wiederholung **501 von 501**. Dazu `upload-seed-test.py` 8,
  `feature-module-test.py` 12.
  2026-11-17/18 (Nachtschicht, DW1.12.1, DW3.8, DW3.9, `$cfmChannels` live): `e2e.sh` erster Lauf (Stand 88–91)
  503 von 504 – rot nur die DNS-Prüfung in Schritt 6 (Zeitpunkt, jetzt mit Wiederholung 5 × 4 s); zweiter Lauf (mit
  TODO 93) 507 von 515 – rot nur Schritt 13, wieder ein Abbruch des Paket-Downloads („Bad message“, 8 Folgefehler;
  vom Rechner aus gleich danach HTTP 200), alle 11 neuen Prüfungen zum Kanalvorschlag 5/6 GHz grün; Wiederholung
  **515 von 515**.
  2026-11-18/19 (DW1.12.2, DW3.9.1): `e2e.sh` mit TODO 94 500 von 514 – rot nur Schritt 13 (Abbruch des
  Paket-Downloads „Bad message“, 14 Folgefehler; von der VM gleich danach HTTP 200), die neue Prüfung „cfm-fallback
  räumt cfm-iso schon im ersten Takt auf“ grün. Erster Lauf mit TODO 95 hing in Schritt 14 (`cfmScanBlk`: `:find` mit
  Startposition sucht erst nach ihr, Endlosschleife bei `2412/ax/`; ROUTEROS-QUIRKS); Funktion zeichenweise neu,
  sieben Fälle einzeln auf einer CHR geprüft; voller Lauf **513 von 517**: rot
  zwei Fehler im neuen Test selbst (Array-Argumente ohne `({…})`, `$out` überschrieben – korrigiert, beide Prüfungen
  einzeln am Manager-Stand nach dem Lauf grün) und zwei Zeitfehler ohne Bezug zu TODO 95 („ppskOnly im Probelauf“:
  Agent noch beschäftigt; „cm2 Apply v21“: `agentwait`-Timeout, Prüfung danach grün).
  2026-11-19/20 (Nachtschicht, TODO 96: DW3.9.2, DW2.3.1, DU3.5, DT3.5): `e2e.sh` erster Lauf 527 von 531 – rot
  drei Scan-Prüfungen (Startpunkt der Suche aus einem lückenhaften `radios`, angenommene Leistungsreserve zu hoch
  gewichtet – alle APs auf DFS; Code korrigiert) und die neue Prüfung „MLO wieder aus, Puffer cfmwdebug und Regel
  entfernt“ (die Prüfung selbst: `find where action="cfmwdebug"` trifft ohne die Aktion die Regeln von `memory`,
  ROUTEROS-QUIRKS); zweiter Lauf 518 von 532 – rot nur Schritt 13 (Abbruch des Paket-Downloads „Bad message“,
  14 Folgefehler; vom Rechner aus gleich danach geladen); Wiederholung **532 von 532**. Mit dem Stand davor (Änderungen
  danach nur in `mgr-scan`, `$cfmAudit` und Kommentaren): `e2e-vrrp.sh` **184**, `e2e-mlag.sh` **72**,
  `e2e-onboard.sh` **14/15/18**. Dazu `cfm-radios-test.py` 6.
  2026-11-21 (TODO 92 DW3.10, Download-Wiederholung, MNDP-Prüfung): `e2e.sh` **542 von 542** im ersten Lauf – neu
  „Paket-Download: drei Versuche, dann Fehler“ (Version ohne Paket, Warnung je Fehlversuch, keine Reste), `dfs` je AP
  im Scan (Wetterradar nur für den AP mit `10min-cac`), im Apply (`skip-dfs-channels` am eigenen Kanal-Objekt, Pin
  erbt `dfs` des Bands) und in `$cfmCheck` (altes `skipDfs` mit Übersetzung abgelehnt, Pin auf Wetterradar Fehler bzw.
  in einer Liste Warnung); MNDP-Gegenprobe mit eigener raw-Regel grün. Mit demselben Stand `e2e-vrrp.sh` **184**,
  `e2e-mlag.sh` **72**, `e2e-onboard.sh` **14/15/18**.
  2026-11-22 (TODO 6 Berichtsgröße): `e2e.sh` **544 von 544** im ersten Lauf – neu in Schritt 6 „Probelauf über
  60 KB“ (1000 Hostnamen: Bericht gekürzt mit Zeilenzahl, Summe zählt alles, keine Zeitüberschreitung) und „Plan-Datei
  auf dem Manager unter 60 KB und lesbar“. Mit demselben Stand `e2e-vrrp.sh` **184**, `e2e-mlag.sh` **72**,
  `e2e-onboard.sh` **14/15/18**. Dazu `wlan-btm-test.py` 7 (seit 2026-11-24: 11). Dot1X/User Manager von Hand im Probe-Labor (Befunde in
  RADIUS.md §3 und ROUTEROS-QUIRKS).
  2026-11-24 (TODO 55 Baustein 1, DT2.3: `$cfmNetbox`, Agent meldet `eth`): `e2e.sh` **562 von 563** im ersten Lauf – neu
  in Schritt 14 „Agent meldet die Ethernet-Ports“, „`$cfmNetbox`: Soll für 3 Geräte“ und zwei Prüfungen des Abgleichs
  (geplantes Kabel passt zu LLDP, ungeplantes gemeldet; Ports aus `eth`, Adressen aus Soll und Export, VLANs), alle grün.
  Rot nur „ppskOnly im Probelauf“ (Agent noch beschäftigt, „keine Antwort vom Probelauf“, wie am 2026-11-19);
  danach am selben Labor mit derselben Ausgangslage (PPSK-Release v47, Secrets) einzeln nachgestellt: grün. Dazu
  `netbox-abgleich-test.py` 29. `e2e-vrrp.sh`, `e2e-mlag.sh` und `e2e-onboard.sh` nicht wiederholt (Änderung nur im
  Status des Agents und in einem neuen Manager-Modul).
  2026-11-25 (TODO 55 Baustein 2, `tools/netbox-import.py`): kein neuer Lauf (kein RouterOS-Code geändert). Die neue
  Prüfung in Schritt 14 („NetBox-Import: Plan aus cfm ohne Abweichung“) mit dem Labor-Stand vom 24.11. (`nb-state`,
  3 Geräte, 21 Interfaces, 2 Kabel, 16 Adressen) von Hand nachgestellt: grün; derselbe Stand über die NetBox im
  Speicher importiert (61 Objekte) und zurückgelesen: 0 Abweichungen, nur die 4 erwarteten Hinweise „im Hostfile fehlt
  links“. Dazu `netbox-import-test.py` 12, `netbox-abgleich-test.py` 30.
  2026-11-25 (`6efc385`, Agent meldet `rb` per `:parse`, Zuordnung der Gerätetypen): `e2e.sh fresh` **564 von 564**
  im ersten Lauf (rund 2 h). Auf CHR fehlt `/system/routerboard`, der Fehler wird abgefangen, `rb` bleibt leer.
  2026-11-25 (TODO 55 Baustein 3, `global.rsc netbox`, User `cfm-netbox`): `e2e.sh fresh` 570 von 573 – alle Fehler in
  14o: `/file/read` lehnt RouterOS für einen User mit nur `read` ab („not enough permissions“). Umgebaut: Das Skript
  `cfm-netbox-run` gibt die Dateien selbst aus (`$cfmNetboxOut`), Zeilenenden kommen als LF. Schritt 14o danach am selben
  Labor einzeln: **9 von 9** (Ausgabe gleich SFTP für alle 3 Geräte, cm1 `export.rsc` ~530 KB in ~8 s; Abgleich
  `--lesend` 0 Abweichungen; GC räumt auf). Kein zweiter voller Lauf (Änderung nur im netbox-Block und einem neuen
  Manager-Modul-Teil, der übrige Lauf war grün). Dazu `netbox-abgleich-test.py` 33, `cfm_abgleich-test.py` 2.
  2026-11-25 abends, **RouterOS 7.25.2** (`c2fcdbd`, CHR-Image 7.25.2): `e2e.sh fresh` **573 von 573** im ersten Lauf
  (20:24–22:20), damit auch Schritt 14o im vollen Lauf grün. Freigabe für das Update der Geräte auf 7.25.2.
  2026-11-26 Nachtschicht (TODO 98–101): `e2e-onboard.sh fresh devmode` **20 von 20**. `e2e.sh fresh` mit 98, 100
  und 99 als Datei `state/fleet.json`: 580 von 583 – `cfm_fleet.py` las die Datei leer, weil `/file/print` über die
  API `contents` nur bis 4 KB liefert (ROUTEROS-QUIRKS); dazu zwei ✘ in 14b (cm2 Apply v20, Backup wartet auf den
  SFTP des Primary). Umgebaut auf das Skript `cfm-fleet`, am Labor von Hand mit 100 Geräten (~8 KB) über die API
  gelesen. Zweiter Lauf: **579 von 585**, alle neuen Prüfungen grün (14c API auf beiden Managern und `cfm_fleet.py`,
  Schritt 18 BPDU und `cfm-fleet`), 14b diesmal grün; 6 ✘ in 14c am AP-Teil von cm2 (Rolle `manager-backup,ap`
  ohne WLAN-Teil angewendet, Folgeprüfungen ebenso). Nicht nachstellbar: derselbe Rollenwechsel am Labor danach
  dreimal hintereinander richtig angewendet. Vermutung: Zeitfehler mit dem Spiegel des Backups (Warnung „Spiegel
  unvollstaendig“ zur selben Zeit; `invrole` baut die Manifeste ohne neues Release), im ersten Lauf grün.
  2026-11-28 (Fix „PPSK-Passphrase vor dem Release“, CHR-Image 7.25.1): `e2e.sh fresh` bis vor 14b (`E2E_BIS`)
  **320 von 320**, darunter die neue Prüfung „neuer PPSK-Eintrag fordert den Secret-Push an“. Kein voller Lauf
  (Änderung nur im PPSK-Teil der Rolle `capsman`/`ap`).
  2026-11-29 (`cfm-reprov-alle`, DW4.3.1, CHR-Image 7.25.1): `e2e.sh fresh` **599 von 599**, darunter Skript
  angelegt (ohne `capsmanRadios` ohne eigene Radios) und Lauf mit 0 CAPs; an CAPs mit echten Radios offen
  (MLO-Test am zweiten Standort).
  2026-11-29 abends (DW3.11, `be` je AP): `$cfmCheck`-Prüfungen grün; Kanal und Regel `…-be` mit den Site-Daten
  eines Standorts im Probe-Labor gerendert (nur die be³ auf 5/6 GHz `…-be`, sonst ax), RouterOS nimmt `2/5/6ghz-be`
  auf CHR an. `e2e.sh fresh` **600 von 601** – rot nur die falsch formulierte Prüfung (`identity-regexp=""` trifft
  eine nicht gesetzte Eigenschaft nicht; korrigiert zu `!identity-regexp`).
  2026-11-30 (Nachtschicht: DW2.3.2 MLO-Schutz, DM1.3.1 Dateinamen klein, DN1.3.1, DT2.8; CHR-Image 7.25.1): **alle
  Skripte grün** – `e2e.sh fresh` 609/609 (neu: MLO-Schutz im Render, 14q alte Schreibweise gemeldet und von
  `tools/lower-names.sh` umbenannt, `del` mit MAC, Warnung ohne REST-Passwort), Onboarding 14/15/18, `e2e-vrrp.sh`
  184, `e2e-mlag.sh` 72. `lower-names.sh` zusätzlich gegen ein CHR mit Zusammenführen und Konflikt; MLO-Schutz und
  Kleinschreibung mit den Site-Daten eines Standorts im Probe-Labor.
  2026-11-30 (`$cfmPlan` nach `mgr-show.rsc`, Übergangsprüfungen `authorized_keys`/`skipDfs` entfernt): `e2e.sh fresh`
  **608/608** mit 7.25.1 und mit 7.25.2 (ein erster Lauf mit 7.25.2 hatte 7 Fehler im Block cm2 als AP – der Agent
  meldete `ok` mit einem älteren Stand; in beiden Wiederholungen grün, kein Zusammenhang mit der Änderung).
  2026-12-02 (Nachtschicht: DW3.9.3 Kanal-Scan mit DFS, Tabellenköpfe, DS3.6.1 TLS-Meldung, DT3.1.3, DT2.9; CHR-Image
  7.25.2): `e2e.sh fresh` **620/620** im ersten Lauf (neu: DFS-Klasse je Kanal, Warten auf die CAC, AP ohne Netze,
  Tabellenköpfe fett und mit `color=no`, TLS-Fehler und Ablauf in 14f). Die Ausgabe von `tools/netbox-uebernahme.py`
  (Hostfile mit Bonds, `:set`-Zeilen in `mlag.rsc`, auch ohne `bonds` im Paar, Vorschlag in `wireguard.rsc`) auf cm1
  importiert: RouterOS liest alle Dateien wie erwartet. Editor-Hinweis (DT3.1.3) in Firefox headless gegen eine
  nachgebildete REST-API. `e2e-vrrp.sh`, `e2e-mlag.sh` und `e2e-onboard.sh` nicht wiederholt (keine Änderung an
  Render, Agent oder Onboarding). Danach fünf weitere frische Läufe bis vor 14d. für den Wackler cm2 (14b/14c):
  je 395/395.
  2026-12-03 (Nachtschicht: DG1.5 Version, DR5.1 IPv6-Grundgerüst, Spiegel-Fix des Backups): Ein weiterer Lauf bis vor
  14d. traf den Wackler cm2 (2 ✘ in 14b, Diagnose → Ursache Spiegel gegen Wiederholungen des Agenten, behoben in
  `$cfmFetch`). Danach `e2e.sh fresh` mit dem Fix und 14r: **637/638**; 14b/14c grün, das ✘ war ein Fehler im
  Prüfausdruck von 14r (`[:tostr dns]` in `find where`), korrigiert, 14r am Labor einzeln wiederholt: 17/17.
  2026-12-05 (Nachtschicht DG1.7.2: Message-IDs, Texte aus Tabellen, Werkzeuge übersetzt): `e2e.sh fresh` englisch
  (`CFM_LANG=en`) **638/638**; deutsch **634/640**, alle 6 ✘ in 14c an cm2 (Rolle `ap` nicht angewendet: ein
  verspäteter Report des vorigen Laufs ließ `applied` gelingen, derselbe Wackler wie 2026-11-28) → `applied <name>
  [rolle]` wartet jetzt auf einen Report mit der Rolle; Neulauf deutsch **638/638**, 14c grün. `e2e-onboard.sh` 14/14,
  `dhcp` 15/15, `manual` 18/18, `e2e-vrrp.sh` **184/184**, `e2e-mlag.sh` 71/72 (Prüfung „Bond-Modus“ suchte noch den
  Text ohne ID, auf `txr CHK171` umgestellt), Neulauf **72/72**.
  2026-12-05 abends, Stand `5307d00` (DG1.7.2 Schritt 2: Maschinenwerte englisch, Umlaute nur im Log umgeschrieben,
  Lease-Protokoll `RESULT`): `e2e.sh fresh` deutsch **639/639** und englisch **639/639** (neu: Übergang offener
  Meldungen `stumm:` → `silent:` ohne neue Meldung, `topology.*`, Plan `wide`, Lease-Fehler mit ID),
  `e2e-onboard.sh` **14/14**, `dhcp` **15/15**, `manual` **18/18**, `e2e-vrrp.sh` **184/184** (zweimal),
  `e2e-mlag.sh` **72/72**.
  2026-12-06 morgens, Branch `dev-0.9.1` (Nachtschicht 0.9.1: NetBox und Werkzeuge englisch, TODO 109), aus Kopien mit
  zwei Laboren parallel: `e2e.sh fresh` deutsch **645/645** und englisch **645/645** (neu: 109 an Gateway- und
  Manager-Weg nur Warnung `SYS019`; Signer-Prüfung über Text-IDs), `e2e-onboard.sh` **14/14**, `dhcp` **15/15**,
  `manual` **18/18**, `e2e-mlag.sh` englisch **78/78** (neu Schritt 12: Client-Port `sw2/ether5` wird nach dem
  Profilwechsel einmal aus/ein geschaltet, `SYS018`; `$cfmShow`-Prüfung über `SHW006`), `e2e-vrrp.sh` englisch
  **184/184** und deutsch **184/184** (zweimal). Dazwischen je ein einmaliger VRRP-Fehlschlag: englisch „r2
  idempotent: add=8;rem=3“, deutsch DHCP und WireGuard nach einem Master-Ausflug auf dem Backup an (TODO 110).
  2026-12-06 abends, Branch `dev-0.9.1` (Konfigurations-Wizard, TODO 113): `e2e-wizard.sh fresh` **24/24** (vierter
  Lauf). Der erste fand einen Fehler im Generator: `policy` und `trunk-ap` nannten die Zone `iot` ohne IoT-VLAN,
  `$cfmCheck` lehnte das erste Release im Bootstrap ab (behoben, `09efcb0`); die beiden folgenden scheiterten an Test-
  Timing (Secret-Schleife, veralteter Nachbar nach dem Onboarding), korrigiert im Skript.
  2026-12-07, Branch `dev-0.9.1` (TODO 115 Nachtrag, 116, 117, 110; zwei Labore parallel, 7.25.2 und 7.24.5): Die
  Zwischenläufe fanden zwei Fehler im neuen DNS-Teil (DN3.3) – `0.0.0.0`/`::` nimmt RouterOS als DNS-Eintrag nicht an
  (jetzt `cfm-CHK232`), `match-subdomain` fehlt im `get`, wenn aus (`$cfmSame`: fehlender Wert = `no`) – und drei
  Testfehler: PPSK-Gruppeneintrag vor dem Folge-Apply des Secret-Push geprüft (1 von 16 Läufen), „sw1 vom Backup“
  ohne Warten auf den Agent, Erwartungen von 14s an die falschen Rollen. Unter 7.24.5 prüft 14k jetzt keine SNMP-
  Community mit SHA512 mehr, sondern die Warnung `cfm-XSN002` (SHA256/384/512 erst ab 7.25); der Befund „Lease
  sensor: forward-Regeln“ war ein Testfehler – `find where protocol=tcp` trifft unter 7.24.5 nichts, `protocol="tcp"`
  schon (ROUTEROS-QUIRKS), die Regeln selbst entstehen richtig. `e2e-vrrp.sh` mit DR1.5.1 (TODO 110) **210/210**.
  cfm-Editor (TODO 116): `tools/editor/cfm-editor-browser-test.py` mit REST-Nachbildung wie RouterOS (401 ohne
  `WWW-Authenticate`, `/file/get` `[]`) **2/2**, gegen den alten Stand rot.
  **Abschlusslauf 2026-12-07/08, Stand `b5cc88d`:** 7.24.5: `e2e.sh fresh` **651/651**, `e2e-onboard.sh` **34/34**, `dhcp`
  **31/31**, `manual` **34/34**; 7.25.2: `e2e.sh fresh` **652/653**, `e2e-vrrp.sh` **210/210**, `e2e-mlag.sh`
  **78/78**, `e2e-onboard.sh` **33/33**. Das ✘ unter 7.25.2: „ppskOnly im Probelauf“ – der Probelauf auf cm1 bekam
  zweimal hintereinander keine Antwort (`cfm-SHW050`, im Log von cm1 `cfm-APL015` Plan-Manifest nicht abrufbar, das
  Manifest lag aber da); zweimal in rund sieben Läufen mit 7.25.2 seit 2026-12-07, nie unter 7.24.5.
  **Ursache (Nacht 2026-12-08):** Wiederholschleife nur mit Schritt 1–13 von `e2e.sh` (p1–p5): p1/p3/p4 339/339, p2
  9 ✘ (Download von `download.mikrotik.com` scheiterte, „Bad message“ – Internet; dazu einmal Schritt 6 „Version nach
  dem Probelauf geändert“, Meldung zeigt jetzt die Werte), **p5 der Fehler** – mit der erweiterten Diagnose an den
  laufenden VMs: SFTP per `/tool/fetch` von cm1 zur eigenen Adresse bricht vereinzelt mit `connection timeout` ab
  (3 von 160 Abrufen in Ruhe, unter Last öfter; die Firewall verwirft nichts), `$cfmFetch` versuchte jeden Manager
  nur einmal, und cm2 kennt den Geräte-Benutzer von cm1 nicht → `cfm-APL015`. Behoben in `00ec889`: nach einem
  Timeout ein zweiter Durchgang nach 2 s (fehlende Dateien nicht). Von Hand an cm1: unerreichbarer Manager 2
  Durchgänge (22 s), dazu ein erreichbarer ok, fehlende Datei ohne zweiten Durchgang, 200 Abrufe zur eigenen Adresse
  ohne Fehler (ROUTEROS-QUIRKS).
  **Bestätigung 2026-12-08, Stand `00ec889`:** 7.25.2: `e2e.sh fresh` **653/653**, `e2e-vrrp.sh` **210/210**,
  `e2e-onboard.sh` **33/33**; 7.24.5: `e2e.sh fresh` **651/651**.
  **Release-Kandidat 0.9.1, 2026-12-14/15, Stand `a0f4f4f`** (`main` mit PR #6 und #9, aus einem eigenen Klon des
  Commits, nacheinander, alles ohne ✘): 7.25.2: `e2e-wizard.sh fresh` **24/24**, `e2e-onboard.sh fresh`
  **33/33**, `dhcp` **30/30**, `manual` **33/33**, `devmode` **39/39**, `queue` **51/51**, `e2e-vrrp.sh` **221/221**,
  `e2e-mlag.sh` **78/78**, `e2e.sh fresh` **660/660**, mit `CFM_LANG=en` **660/660**; 7.24.5: `e2e.sh fresh`
  **658/658**, `e2e-vrrp.sh` **221/221**, `e2e-onboard.sh fresh` **34/34**. Die Zahlen hängen zum Teil an der
  RouterOS-Version (z.B. `e2e-onboard.sh` Schritt 7: SNMP mit SHA256 ab 7.25 eine Prüfung, darunter zwei). Tool-Tests
  in deutscher und englischer Locale grün; die JS- und Browser-Fälle von Wizard und Editor (17) liefen ohne `node`
  nicht (CI).
  **Branch `v0.9.2-dev`, 2026-12-18, Stand `4ba2fd6`** (112, 118, O3 A2, pcap-targets, TODO 128), 7.25.2:
  `e2e-onboard.sh fresh` **33/33**, `key` **40/40**, `dhcp` **30/30**, `manual` **33/33**, `devmode` **39/39**,
  `queue` **51/51**, `e2e-vrrp.sh` **224/224**, `e2e-mlag.sh` **78/78**, `e2e-wizard.sh fresh` **24/24**;
  `e2e.sh fresh` (Stand `ea9e468`) zweimal ohne vollen Durchgang, jede Prüfung in einem der Läufe grün: 656/663
  (Schritt 13: Download von mikrotik.com abgebrochen) und 662/663 (14g, Timing im Test, behoben in `f2125bf`).
  Tool-Tests grün. Offen: ein voller `e2e.sh`-Lauf ohne ✘.
  **Nachtschicht 2026-12-20/21** (TODO 37, 51, 58, 69), 7.25.2: `e2e-vrrp.sh` **238/238** (Stand `c8e3971`, neu
  Schritt 15: Weitergabe der DNS-Freischaltung per REST; der erste Lauf 234/238 fand das liegengebliebene Secret
  `cfm:dnsui`, behoben in `c8e3971`, und einmal „cm1 idempotent“ in Schritt 10 – VRRP-Timing nach dem
  Master-Wechsel in Schritt 9, im zweiten Lauf grün). `e2e.sh fresh` 676/678 (`82ecdbf`) und 676/678 (`c8e3971`):
  alle ✘ in 14n (https der Selbstbedienung) – erst fehlte der Folgelauf nach XTL009 (`aab41ba`), dann waren es
  Prüfungen im Test (`d7ece75`, `dadecf9`: `subject-alt-name` ist ein Array); danach `e2e.sh` bis vor 14o
  **603/603** (`dadecf9`). 14 (Energie, TODO 51) und 14c (WLAN-Interfaces abgebauter APs, TODO 58) in allen Läufen
  grün. Danach `e2e.sh fresh` 677/678 (`8d067f8`, nach dem Merge von 0.9.1): einmal „timeout waiting data“ beim
  https-Abruf direkt nach dem Wechsel auf www-ssl, Dienst, User und Firewall richtig; der Test versucht es seit
  `8843d80` bis zu dreimal.
  **DNS-Selbstbedienung, Fixes TODO 69, 2026-12-24** (Commit vom 24.12.), 7.25.2: `e2e-vrrp.sh` **246/246** (Schritt 15
  neu: Router fordern das Passwort selbst an, auch wenn nur `cfm:dnsui` nach einem Update fehlt; Weitergabe im
  Hintergrund). `e2e.sh fresh` 677/678 – rot nur „Version in `$cfmStatus`“, weil der Lauf aus `git archive` ohne
  Git-Stand kam; dieselben Dateien aus einem Klon bis vor Schritt 6 44/44.
  **Stand `8843d80`, 2026-12-21/22** (Kandidat 0.9.2, zwei Labore parallel), 7.25.2: `e2e.sh fresh` **678/678**, mit
  `CFM_LANG=en` **678/678** (diesmal auch der Paket-Download in Schritt 13), `e2e-onboard.sh fresh` **38/38**, `key`
  **45/45**, `dhcp` **35/35**, `manual` **38/38**, `devmode` **44/44**, `queue` **56/56**, `e2e-mlag.sh` **78/78**,
  `e2e-wizard.sh fresh` **24/24**; `e2e-vrrp.sh` **238/238** auf `c8e3971` (seitdem kein Code am Agent oder Manager).
  **Release 0.9.1, 2026-12-20/21, Stand `a42d95d`** (Code = 0.9.1-rc2, mit dem Lese-Fix DG4.4.1; Klon, zwei Labore
  parallel): 7.25.2: `e2e.sh fresh` **660/660**, mit `CFM_LANG=en` 646/660 (14 ✘ alle Schritt 13, Paket-Download von
  download.mikrotik.com „Bad message“), `e2e-mlag.sh` **78/78**, `e2e-wizard.sh` **24/24**, `e2e-onboard.sh fresh`
  **33/33**, `dhcp` **30/30**, `manual` **33/33**, `devmode` **39/39**, `queue` **51/51**; Lese-Fix allein (19.12.)
  `e2e-vrrp.sh` **221/221**, `e2e.sh fresh` 659/660 (14m: Prüfung direkt nach `/file/set`, Lauf am 21.12. grün).
* **7.25.2 und 7.25.3 (erschienen 2026-12-07), Review für 1.0, 2026-12-25:**
  * **Gesamttest** auf dem Endstand (`bed5f3c`): 7.25.2 deutsch **714/714**, 7.25.3 englisch **715/715**, je rund 40 min mit
    `JOBS=2`. Eine Prüfung mehr mit 7.25.3: Ein Downgrade unter die erlaubten Versionen wird abgelehnt (DV1.7).
  * **Übrige Skripte** mit 7.25.3 (`86d75a0`): `e2e-vrrp.sh` **246/246**, `e2e-mlag.sh` **78/78**, `e2e-wizard.sh fresh`
    **24/24**, `e2e-onboard.sh fresh` mit `key pin` **43/43**, `dhcp queue` **46/46**, `manual` **31/31**, `devmode`
    **37/37**. Dieselben Zahlen vorher mit 7.25.2.
  * **Gefunden und behoben** haben die Läufe unter anderem: Der Tick ließ ein Release mit Fehlern abbrechen, die es nicht
    gab (DM2.4). Ein neues Gerät mit `flash/` ließ sich nicht aufnehmen (Fehler in 0.9.2). `$cfmPlan` blieb ohne
    Ergebnis, wenn der Agent gerade lief (DM2.6). Mit 7.25.3 lehnt RouterOS den Downgrade auf 7.24.1 ab.
  * **Nach dem Aufteilen von `mgr-core`** (`mgr-state`) noch einmal: Gesamttest mit 7.25.2 **714/714**, mit 7.25.3 VRRP
    **246/246**, MLAG **78/78**, Wizard **24/24**, Aufnahme `key pin` **43/43** und `dhcp queue` **46/46**.
  * **Mit den letzten Sicherheitsfixes** (Geräte-User DS2.5.2, Schlüssel-Sperre DS2.6), 7.25.3 deutsch: Gesamttest
    **731/731**, Aufnahme `key pin` **44/44**.
  * **Mit englischen Kommentaren und zweisprachigen Vorlagen** (`f1a3551`, DG1.7.4; enthält die Sicherheitsfixes), 7.25.2:
    Gesamttest englisch **730/730**, `e2e-wizard.sh fresh` deutsch **24/24**, `e2e-vrrp.sh` deutsch **246/246**, `e2e-mlag.sh`
    englisch **78/78**. Die Aufnahme (`e2e-onboard.sh`) damit nicht wiederholt.
  * **Update 0.9.2 → 1.0** an drei Geräten (Manager, Router, Backup-Manager, 7.25.2) nach Anleitung: Hochladen ohne `--site`,
    Release, beide Ringe. Kurzlebiges zieht auf die RAM-Disk um (`cfm-APL077`), der Spiegel holt danach nur Geändertes.
    Zurück mit `$cfmRollback` auf die Version mit 0.9.2 und noch einmal auf 1.0, ohne Fehler.
  * **Tool-Tests** grün, auch mit `LC_ALL=C`.
* **7.25.2, Kandidat für 1.0, 2026-12-25/26** (CAPsMAN nur mit Rolle `capsman` DW1.5.1, Fix für den Adresstausch bei Leases DG4.8):
  * **Gesamttest** auf `a17cc55` deutsch **733/733**. Davor auf `3ff05d3` englisch die Grundschritte **119/119** und 14b/14c
    **75/75**.
  * **Aufnahme** auf `3ff05d3`, zum ersten Mal mit den zweisprachigen Vorlagen: `key pin` **44/44**, `dhcp queue` englisch
    **46/46**, `manual` **31/31**, `devmode` englisch **37/37**. **Wizard 24/24, MLAG 78/78.**
  * **VRRP** auf `3ff05d3` **246/246**, auf `a17cc55` **254/255** (neu: Schritt 13b, Adresstausch). Das ✘ war ein Rennen im Test:
    Der Tick reparierte den Schlüssel von r2 kurz vor der Prüfung. Der Test hält ihn jetzt an.
  * **Gegenprobe:** Schritt 13b mit dem alten Code schlägt auf allen drei Routern fehl.
  * **Update 0.9.2 → 1.0 ohne die Rolle `capsman`**, 21 Prüfungen ohne Fehler: Rolle vorher vergeben ändert am WLAN nichts
    (0/0/0). Vergessen: Release abgelehnt, der Manager bleibt CAPsMAN. Danach Rolle nachgeholt, Release, zurück auf 0.9.2 und
    wieder vor.
  * **Rote Läufe durch den Testrechner:** Mit drei Laboren zugleich und vollem Swap kamen in MLAG 10 und in einem VRRP-Lauf 10
    Fehlschläge dazu. MLAG war danach grün. Hinter dem VRRP-Lauf steckt ein Rennen, siehe TODO 135.
* **7.25.2, Stand für 1.0.1, 2026-12-26** (`66242ad`, Abgleich der VRRP-Dienste DR1.5.2, Vault-Version DS2.3.1):
  * **Gesamttest** deutsch **737/737**, neu in 14b und 14t: Der Backup-Manager bekommt den Schlüssel eines neu aufgenommenen
    Geräts und die Host-Keys der Manager.
  * **VRRP** deutsch 260/261, Wiederholung **261/261**, neu Schritt 9b. Das ✘ war die REST-Anfrage in Schritt 15: Der Router
    hatte die Freischaltung ausgeführt und weitergegeben, die Antwort kam als Fehler an. Kam nicht wieder; der Test zeigt jetzt
    den Fehlertext.
  * **Nachstellen von TODO 135** ohne Treffer: rund 800 Wechsel Master → Backup in derselben Sekunde (3 CHR, 10 VLANs), zum
    größten Teil mit überlastetem Router.
* **7.25.3, Stand für 1.0 mit Notfall-Kit, 2026-12-27** (`f6d46f1`):
  * **Gesamttest** englisch **749/749** in zwei Teilen: 700 im ersten Lauf, die 49 der Gruppe 7 (14n, 14o, 14p) danach einzeln.
    Im ersten Lauf waren ihre Ports noch von liegen gebliebenen VMs eines anderen Laufs belegt, die Gruppe startete gar nicht.
  * In 14n wartet der Test bei der Wiederholung auf den neuen CSR. Ohne diese Korrektur (nur am Test, auf dem Branch für 1.0.1)
    kann er den alten erwischen und fünf Prüfungen rot melden.
* **7.25.3, Stand für 1.0.1, 2026-12-27** (`9057a29`, dazu die Neuaufnahme nach verlorener Konfiguration DM3.5.1):
  * **Gesamttest** deutsch **748/753**. Alle fünf ✘ in 14n haben eine Ursache im Test: Die Test-CA stellt für 20 Tage aus, der
    Test verlangt die Erneuerung ab 25 Tagen, also liegt immer ein CSR bereit, und er holte den alten eine Sekunde zu früh ab.
    Er wartet jetzt auf den neuen (`ab7d22e`); 14n danach dreimal **25/25**.
  * **VRRP** englisch **261/261**, **MLAG** deutsch **78/78**, **Wizard** deutsch **24/24**. **Aufnahme:** `key pin` deutsch
    **44/44**, `dhcp queue` englisch **46/46**, `manual` deutsch **31/31**, `devmode` englisch **37/37**.
  * **Schritt 20** auch auf 7.25.2 **16/16**, jetzt ohne den Umweg über einen zweiten Push. Eine RAM-Disk, von der nur die Hülle
    übrig ist, erkennt der Agent auf 7.23.1, 7.24.4 und 7.25.2.
* **7.25.3, Stand für 1.0.1 mit den neuen Prüfungen in `$cfmCheck`, 2026-12-28** (`6ff3349`, TODO 49 und 130), die
  Testskripte im ersten Lauf ohne ✘:
  * **Gesamttest** deutsch **761/761**, neu in 14 die Länge der WLAN-Passphrasen (DW2.2.2) und in 14t die Warnung ohne
    `sshHostKeys` (`cfm-CHK248`). Englisch dazu die Grundschritte **119/119** und 14 mit 14t **212/212**.
  * **VRRP** englisch **261/261**, **MLAG** deutsch **78/78**, **Wizard** deutsch **24/24**. **Aufnahme:** `key pin` deutsch
    **44/44**, `dhcp queue` englisch **46/46**, `manual` deutsch **31/31**, `devmode` englisch **37/37**.
  * **Update 0.9.2-dev → 1.0.1 ohne Umweg über 1.0.0** (7.25.2, ein Router als Manager und CAPsMAN, ein AP, mit den Daten
    des ersten Standorts): Rolle `capsman` noch unter 0.9.2-dev ohne Änderung am Gerät, Release ringweise,
    Kontroll-Release 0/0/0, `$cfmRollback` auf 0.9.2-dev und wieder vor. Beide Geräte jedes Mal `ok`, die WLAN-Objekte
    dieselben. Die vier ✘ des eigens geschriebenen Skripts lagen am Skript (falsche Versionsnummer erwartet, zu früh
    geprüft), von Hand geprüft. Auf dem AP kommt die RAM-Disk erst mit dem zweiten Lauf des Agents. Echte Radios fehlen im
    Labor.
  * **WPA2-Passphrasen** nimmt RouterOS 7.25.3 und auch 7.26rc4 auf CHR in jeder Länge an, bei PPSK nur 8 bis 64 Zeichen.
* **Notfall-Kit mit Netinstall, 7.25.3 (2026-12-29, DM3.5.2):** Grundschritte **119/119** und Schritt 20 **21/21**, deutsch. Neu: Der
  Primary-Manager verliert Konfiguration und Dateien, bekommt die Kopie von `cfm/` und sein Vault-Backup zurück. Host-Key und
  Versionen sind wieder da, das nächste Release zählt weiter. Der erste Lauf hatte ein ✘, weil der Test auch `cfm-ram` weg
  haben wollte; diese leere Hülle lässt RouterOS nicht löschen. Von Hand dazu `netinstall-cli` 7.25.3 mit den Optionen aus dem Kit an
  einer leeren x86-VM: `admin` ohne Passwort, Ordner per `scp` hin und zurück gleich.
* **7.25.3, Entwicklungsstand 1.1.0-dev, 2026-12-31** (`cdc3dd9`; TODO 139, 140, 141):
  * **Gesamttest** deutsch **794/795**. Neu sind Schritt 21 (Git-Host: Der Manager ruft `cfm-git-sync` per SSH, dazu Host aus, falscher und
    richtiger Host-Key, Beförderung im Ring, Rollback) und 22 (Pakete des Managers bei wenig Platz, 11 Prüfungen). Das eine ✘ lag am
    Test: Er erwartete bei ausgeschaltetem Git-Host genau eine Warnung, der Tick meldete aber noch ein zweites Ereignis. Mit
    `938bf83` Schritt 21 deutsch und englisch je **18/18**.
  * **VRRP** deutsch und englisch je **272/272**, **MLAG** englisch **78/78**, **Wizard** deutsch **24/24**. **Aufnahme:** `key pin`
    englisch **44/44**, `dhcp queue` deutsch **46/46**, `manual` englisch **31/31**, `devmode` deutsch **37/37**.
  * **Danach geändert:** der Kurvenname für das Zertifikat `cfm-api` (TODO 49). Schritt 14c dafür noch einmal, 7.25.3 deutsch **64/64**.
* **Eigene Domain unter der eines gekoppelten Standorts, 7.25.3 (2026-12-30, DR4.3.3, TODO 139):** `e2e-vrrp.sh` deutsch **272/272**,
  neu in 5d: Reihenfolge der Weiterleitungen, Auflösung über den eigenen Upstream, vorhandener Eintrag von Hand, veralteter Eintrag
  aus `dns.rsc`, später angefügter Eintrag mit Subdomains, Abbau. Zwei Läufe davor scheiterten an den Testdaten (Domain des
  Standorts ohne Punkt, `cfm-CHK021`). Von Hand dazu zwei Router, die sich gegenseitig weiterleiten: vorher 10 s bis zum Fehler,
  danach 0,02 s. Die übrigen Testskripte liefen nicht neu, geändert ist nur das Modul für die Standortkopplung und sein Aufruf.
* **Notfall-Kit, 7.25.2 (2026-12-26, `e2e.sh` Schritt 20):** deutsch und englisch je 15/15. Gerät per Reset geleert, Skript
  über die serielle Konsole eingefügt, letzte Sicherung vom Manager aus geladen, Stand neu angewendet; dasselbe ohne Sicherung
  mit der Datei auf dem Gerät und `$cfmEnroll`; der Primary-Manager allein aus seinem Vault-Backup. Von Hand dazu: zwei
  getippte Zeilen auf dem Gerät in der Mitte (der VLAN-Trunk zwischen den beiden anderen geht wieder, 0 → 3 von 3 Pings), der
  Primary-Manager geleert und vom Backup-Manager aus zurückgeholt (Vault und Module wieder da), beide Wege mit `sshHostKeys`
  `pin`, das Skript auf 7.24.4 und auf einer VM mit 28 Ports. Dabei TODO 137 gefunden.
* **7.26rc4 (Kanal testing), Entwicklungsstand 1.1.0-dev, 2026-12-31** (`cdc3dd9`, Schritt 21 mit `938bf83`): Gesamttest englisch
  **794/795**. Das ✘ war ein echter Befund in 14c: 7.26 benennt die Kurve `prime256v1` in `secp256r1` um und warnt beim Import von
  `base.rsc`. Nach der Behebung Grundschritte **119/119** und 14c **64/64**. Die Downgrade-Prüfungen, an denen 7.26rc2 scheiterte,
  sind mit DV1.7 grün. VRRP, MLAG, Wizard und Aufnahme liefen mit 7.26rc4 nicht.
* **7.26beta1 (Kanal development, 2026-10-12):** `e2e.sh` grün (292); Changelog-Punkte: TODO 49.
* **7.26rc2 (Kanal testing, erschienen 2026-12-08; Lauf 2026-12-20/21, Branch `v0.9.2-dev`, Stand `44258a5`):**
  `e2e.sh fresh` 656/663. Alle sieben ✘ haben eine Ursache: 7.26rc2 setzt im device-mode
  `allowed-versions: 7.24.4..7.*,7.23.7..7.23.*,6.49.22..6.49.*` und verweigert den Downgrade des Labors auf 7.24.1
  („will not install package system-7.24.1, not allowed by device-mode“, von Hand auf cm2 nachgestellt). Der Agent
  meldet richtig `APL057` (Schritt 13), die Folgeprüfungen (Auftrag offen, Spiegel-Update „hat bereits“, offener
  Zustand `update:cm2` in `notify.dat`, 14f) scheitern daran. Sonst kein Befund; Changelog-Punkte: TODO 49.

## Hardware

### Geräte und Standorte

* **Erster Standort (Pilot ab 2026-09-17):** ein CRS418 als Router, Primary-Manager und CAPsMAN mit eigenen Radios,
  zwei hAP ax² als APs (seit 2026-11-25 ein dritter, per Onboarding aufgenommen) – Haupt-, Legacy-, Gast- und Test-SSID, Gast-VLAN mit Bandbreitenlimit, WireGuard.
* **Zweiter Standort (ab 2026-09-20/26):** elf Geräte (das elfte, ein hEX S, seit 2026-12-07) – der Manager als CHR in einer VM (PVE, Karte je VLAN; dabei
  kamen DP1.2, die Namensprüfung im Bootstrap, der Host-Key-Typ nach Reset und der Schutz des Inventars dazu),
  ein CRS328 als Core-Switch (übernommen ohne Reset, DO2.1), ein CRS310 als Switch der Server, ein hAP be³ als
  CAPsMAN mit eigenen Radios, APs (hAP be³, hAP ax³, cAP ax) mit lokalem Fallback, hEX und L009 als Switches. Seit
  dem 17.10. routen vier Geräte (hAP be³, CHR, CRS310, CRS328) alle VLANs per VRRP hinter einer Fritz!Box als
  Internet-Gateway, mit DHCP, festen Leases, DNS-Namen, DNS-Resolver und WireGuard-Zugang; LibreNMS und Graylog
  lesen mit.
* RouterOS: am zweiten Standort 7.25.3 seit 2026-12-26 (7.25.2 seit 2026-11-28), am ersten 7.25.3 seit 2026-12-29 (7.25.2 seit
  2026-12-01, der dritte AP kam schon mit 7.25.2 aus dem Onboarding); vorher seit 7.23.1.

### Läufe mit RouterOS 7.25

* **Erster Standort, 7.25.3 (2026-12-29, 4 Geräte, cfm 1.0.1-rc1):** `$cfmUpgrade` je Gerät samt Firmware, der CRS418 (Router,
  CAPsMAN, einziger Manager) zuletzt. Alle `ok`, `$cfmPlan` danach null, die Radios auf ihren Kanälen, keine Meldung „Bridge-Ports werden
  neu gestartet“. Vorher Notfall-Kit, Vault-Backup und eine Kopie der Dateien des Managers. Seine alten Pakete in `cfm/pkg` von Hand
  gelöscht: Sie liegen dort, bis kein Gerät die alte Version mehr hat, und der Manager braucht die neuen zweimal (Ablage und Installation).
* **Zweiter Standort, 7.25.3 (2026-12-26, 11 Geräte, cfm 1.0.0-rc2):** `$cfmUpgrade` je Gerät samt Firmware, das nächste erst
  nach `ok` des vorigen. Zehn Geräte ohne Befund, hEX, hEX S und CRS328 mit `via=internet`. Der CRS328 (16 MB Flash, 1,2 MB
  frei) kam danach **ohne Konfiguration** hoch, die Dateien auf dem Flash waren noch da. Wiederhergestellt über die serielle
  Konsole aus `pre.backup`, danach v155 neu angewendet. Ursache offen (bekannter Fehler in den Notes zu 1.0.0), daraus
  entstand das Notfall-Kit (DM3.5).
* **Erster Standort, 7.25.2 (2026-12-01, 3 Geräte; der dritte AP hatte es schon):** Probe ok, die Pakete lud der
  Manager beim ersten Auftrag selbst; je Gerät einzeln, CRS418 (Router, Manager, CAPsMAN) zuletzt, Firmware
  angeglichen. Keine Meldung „Bridge-Ports werden neu gestartet“ nach dem Neustart der CRS418.
* **Zweiter Standort, 7.25.2 (2026-11-28, 10 Geräte):** `$cfmUpgrade ver=7.25.2 host=<n>` je Gerät, das nächste erst
  nach `ok` des vorigen. Die Probe (`check=yes`) war bis auf zwei Geräte `ok`: Der Core-Switch hat zu wenig Platz
  (Update per `via=internet`), der hEX läuft über den Spiegel (`via=mirror`, `tools/upgrade-mirror.py`). Alle 10 auf
  7.25.2 samt Firmware, keine offenen Aufträge; die PoE-APs liefen diesmal ohne Neustart des PoE-Gebers durch.
* **Zweiter Standort (2026-10-25/26, 10 Geräte: hAP ax², hAP ax³, hAP be³ Media, cAP ax, CRS, hEX, CHR):**
  `$cfmUpgrade` je Gerät ohne Fehler (16-MB-hEX per `via=mirror`, ein CRS mit wenig Flash per `via=internet`),
  Firmware-Angleich mit zweitem Neustart wie erwartet. Befunde: Die eigenen Radios des CAPsMAN zeigen ohne
  eingebuchten Client `running=false`, ihr Bridge-Port `inactive` – Beacons gehen trotzdem raus, ein Client bucht
  sofort ein (CAPs zeigen `running` auch ohne Client). PoE-APs laufen nach dem Neustart des PoE-Gebers etwa 5 min mit
  alter Uhrzeit (NTP `waiting`), `$cfmStatus` zeigt solange falsche „ZULETZT“-Werte. **Kabel-Ports des hAP be³
  Media** (packet-loss-Fix): zwei Ports gegen einen Switch (2,5 Gbit/s, je eine VRF mit DHCP-Client), Ping, Zähler,
  Link-Wechsel und Neustart bestanden, Langzeit 6 h ohne Verlust, ohne FCS-Fehler und Link-Abbruch (ein FCS-Fehler
  nur im Neustartfenster des Switches).
* **Erster Standort (2026-10-27/28, 3 Geräte: CRS418 als Router/Manager/CAPsMAN, 2× hAP ax²):** `$cfmUpgrade` je
  Gerät, Firmware angeglichen. Die Neustarts brachten die CAP-Radios ohne `cfm-reprov` auf feste Interfaces
  (DW4.2/DW4.3). Lade-Lesezeichen, Client- und FT-Test (auch FT-SAE in einer WPA3-SSID) bestanden.

### Bestanden

Älteste zuerst; wo ein Teil offen bleibt, steht er unter [Offen auf Hardware](#offen-auf-hardware).

* **Manager-Bootstrap mit Reset** (`clean="yes"`, DO3.1) – 2026-09-20 auf einem CHR in PVE (Stufen 2 und 3 samt
  Übergabe per SFTP-`.auto.rsc`).
* **WLAN mit CAPsMAN** – zwei hAP ax² mit CAPsMAN, SSID-VLAN über den lokalen Datapath (DW1.3), WPA2/WPA3 + FT und
  Clients mit `ft-wpa3-psk` seit 2026-09-24, Roaming zwischen den APs (2026-09-25).
* **Onboarding eines hAP per PoE an ether1 im CAPs-Modus** – 2026-09-26 mit zwei APs (Neustart per
  `/interface/ethernet/poe/power-cycle` am verwalteten Switch, Lease im Onboarding-VLAN, Probe, Bootstrap, Enroll).
* **Umzug der Rolle `capsman`** (DW1.5) – 2026-09-27 von einer CHR auf einen hAP be³, vier APs folgten samt
  Zertifikatswechsel. Lokaler Fallback der Haupt-SSID (DW1.6) bei einem Abriss des CAPsMAN (cAP ax).
* **`$cfmShow objects=yes`** auf einem Manager mit vielen Skripten – 2026-10-03: CHR als Manager mit acht Modulen,
  109 Soll-Objekte, 9,5 KB – weit unter der Kürzung.
* **Kanal-Scan über den CAPsMAN** (DW3.3) – 2026-10-03, mit Pin-Vorschlag; mit den eigenen Radios eines hAP be³ als
  CAPsMAN (DW3.4) 2026-10-04.
* **Eingebautes Update** (DV1.5) – 2026-10-03: hEX RB750Gr3 von 7.23.1 auf 7.24.5 über `via=mirror` (Apache als
  Spiegel, `--export`), 2,4 MB frei, vier Pakete, gut 4 min samt Neustart; `mode` blieb danach auf `http`, der Agent
  prüft den Rückbau seitdem in einem späteren Lauf nach. Per `via=internet` 2026-10-25 auf einem CRS mit wenig Flash
  (7.25).
* **Admin-Keys je User** (DS3.3) – 2026-10-04 ohne Änderung an den vorhandenen Keys übernommen (gleiche
  Fingerprints).
* **Lesezeichen cfm-WLAN** (DU2.2) mit echten Clients – 2026-10-14 (zwei Standorte mit vier bzw. zwei APs):
  Zuordnung, Signal, Wechsel live und aus dem Log des CAPsMAN, Uhrzeit stimmt mit `cache: 'no-store'`. Wechsel
  erscheinen in den Ereignissen doppelt (live und „Log“).
* **Gerätesuche `$cfmFind`** (DU1.4) – 2026-10-16 an einem Standort: Suche nach SSID mit Band, Signal und Rate,
  Suche an einem Port (Fritz!Box mit 3 MACs), 9 Geräte in 3 s; danach den Ort eigener Geräte per LLDP
  korrigiert (sie standen an der MGMT-Karte des virtualisierten Managers).
* **VRRP mit vier Routern** – seit 2026-10-17 an einem Standort (hAP be³, CHR, CRS310, CRS328) mit DHCP nur am Master,
  WireGuard mit gemeinsamem Schlüssel (DR4.2) und `mgmtExtra` bis ins MGMT-VLAN (DR2.6); Ausfalltests per Neustart
  2026-10-18 (dabei gefunden: DR1.5); LAN-DHCP der Router neben der Fritz!Box
  (DN1.2, DR3.1) seit 2026-10-18.
* **Steering** (DW2.4) – 5 und 6 GHz mit Schwelle und Kick ab 2026-10-17; der Kick trennt Clients mit FT nicht, daher
  die **Trennschwelle je Band** (DW2.5): ab 2026-10-24 ausgerollt, Auswertung 2026-10-25 „wirkt wie gedacht“
  (Hysterese ohne Pendeln, je Trennung ~3 s ohne Verbindung).
* **Schaltbare Gast-SSID per Home Assistant** (DW4.1, seit 2026-10-21 mit festen Interfaces, DW4.2) – Grundzustand
  aus, Einschalten aus HA, Auto-Aus nach 50 h (z.B. 2026-10-31 22:41).
* **Eigene Radios des CAPsMAN** (DW1.7) – Client-Test und FT zu den CAPs 2026-10-22 (CRS418 mit zwei Radios);
  2026-10-29 auf einem hAP be³ mit Haupt-, IoT- und Gast-SSID, je im richtigen VLAN, Wechsel weg per FT.
* **NTP-Umleitung je VLAN** (DN2.2) – 2026-10-24 an einem Standort ausgerollt.
* **Lade-Lesezeichen „cfm“** (DT3.2) – 2026-10-26 in Firefox 153 ESR mit WebFig 7.25: Formular, falsches Passwort,
  Monitor auf dem CAPsMAN, Menü und Editor auf dem Manager, gemerkte Anmeldung (zweiter Standort); am ersten Standort
  2026-10-28.
* **Neuprovisionieren bei festen Interfaces** (DW4.3) – 2026-10-26: RouterOS legt sie neu an (gleiche Namen, neue
  Nummern, eingeschaltet); Erkennung veralteter CAP-Radios mit echten und verfälschten Regeln, `cfm-reprov` für vier
  CAPs.
* **„Erledigt“-Meldung für neue RouterOS-Versionen** (DU4.2) – 2026-10-27: Der erste Tick nach dem Update schickte
  `off` für `ros:7.25` („auf allen Geräten“) an Home Assistant.
* **Feste Leases und DNS-Namen** (DN1.1) – Namen an einem Standort mit drei VRRP-Routern seit 2026-10-28; neue
  Leases 2026-11-01 auf allen drei sofort auflösbar.
* **Bandbreitenlimit** (DR2.7) – Grundtest 2026-10-28/29 (CRS418, ein Client: 19,8 Mbit/s bei `limitClient` 20M,
  Queue bremst in beiden Richtungen, keine Gast-Verbindung im Fasttrack). 2026-10-29 am zweiten Standort (vier
  Router): Gast vorher ~300/30, mit `limit` 100M/20M und `limitClient` 50M/10M konsistent 51/11, CPU des Masters
  (hAP be³) höchstens 14 %; der Umbau des Firewall-Blocks kostete den CRS328 einmalig ~70 s bei 99 % CPU.
* **SNMPv3** (DU4.3) gegen LibreNMS – 2026-10-30 (10 Geräte, RouterOS 7.25, LibreNMS 26.6.1: authPriv SHA256/AES über
  die MGMT-Adresse, sysLocation aus dem Hostfile mit Umlauten, danach Probelauf 0/0/0). **Syslog im RFC-Format**
  2026-11-01 über Graylog 7.0: Facility `daemon`, Schwere aus dem Topic (warning 4, info 6, error 3), Zeit Ortszeit
  ohne Zone (Input-Zeitzone setzen), `source` = Identity; LibreNMS ordnet über den sysName zu (Integrationstest mit
  einer Warnung je Gerät). Befund: Nicht-ASCII-Bytes kommen als `?` an (DU3.4).
* **VIP als Gateway trotz Internet-Router im Netz** (DR3.2, `asymRouting`) – 2026-10-31 auf vier Routern: Ein Server
  mit der VIP als Gateway erreicht das Internet per HTTPS, DHCP-Clients behalten den Internet-Router als Gateway.
* **DNS der Router** (DN3.1) – 2026-10-31 auf vier Routern: Adliste mit 76 750 Namen (Cache ~6 MB, auch auf einem
  Router mit 256 MB genug frei), Sperre, Ausnahmen und Weiterleitung je Domain, Abfrage-Log nennt den Client.
  **DNS-Selbstbedienung** (DN3.2) am selben Tag: Freischaltung aus dem Client-VLAN nach 3 s wirksam, dauerhaft
  machen und löschen als Admin, 20 000 Log-Zeilen in 2,3 s gelesen. Abfrage-Log über Syslog an Graylog seit
  2026-11-01.
* **Bridge nach einem Rollback mit Neustart** – Datenpunkt 2026-11-01: hAP be³ (VRRP-Master, CAPsMAN, 7.25) ohne
  die Meldung „Bridge-Ports werden neu gestartet“, CAPs und Clients nach ~1 min wieder da. Zweiter Datenpunkt
  2026-12-01: CRS418 (Router, Manager, CAPsMAN) nach dem Update auf 7.25.2, ebenfalls ohne.
* **Was über den Syslog geht** (DU3.4) – 2026-11-02: Ab dem zweiten Release mit dem neuen Manager-Code schickt der
  Manager statt ~1250 nur ~100 Zeilen je Release, cfm-Meldungen kommen ohne `?` an.
* **Feature-Module** (DG4.6) – 2026-11-02 am ersten Standort: Upload nur der genutzten Module, Release ringweise und
  ein zweites Release mit dem neuen Manager-Code, alle Geräte ohne Rollback, auf dem Manager genau die erwarteten
  Module.
* **Fremdgerät per MAC in ein anderes VLAN** (DW2.6) – 2026-11-05 am zweiten Standort (hAP be³ als CAPsMAN, 7.25):
  Laptop mit fester MAC an der Haupt-SSID (WPA3, an einem CAP auf 5 GHz) per MAC-Regel der Access-List in VLAN
  175, feste Lease, Internet ja, LAN nein. Der CAPsMAN gibt `vlan-id` aus der Access-List an die CAPs weiter.
* **WLAN-Hardware-Test** – 2026-11-04 am ersten Standort (CRS418 als CAPsMAN, zwei hAP ax², 7.25):
  **Gast-Limit** (DR2.7) mit zwei Clients je ≈ 20/5 Mbit/s; Gegenprobe ohne die Fasttrack-Ausnahmen 46/6 mit
  Verbindungen im Fasttrack – die Ausnahmen sind nötig. **Schaltbare SSID** (DW4.1/DW4.2): Grundzustand aus,
  Einschalten mit Ablauf, Aus/Ein startet das Radio nicht neu, andere SSIDs laufen ohne Unterbrechung. **PPSK**
  (DW2.2): Eintrag mit eigener Passphrase landet im VLAN des Eintrags, auch mit FT. Drei Fehler gefunden (Fallback,
  normale Passphrase bei PPSK, `cfm-iso` nach `slaves-static`), Fixes DW1.8.1, DW2.2.1, DP3.1.1 (TODO 74).
* **WPA3-only und Steering nur per 802.11v** (DW2.4, DW2.5) – 2026-11-08 am zweiten Standort (CAPsMAN hAP be³, fünf
  APs, 7.25.1), über Nacht und mit einem Rundgang: Kein Client scheiterte dauerhaft an WPA3-only (Fehler nur am
  Rand: `authentication timeout`, `FT failed`, `no cached PMK`); ein Linux-Client mit NetworkManager brauchte das
  Passwort neu. Roaming per FT ohne längere Lücke. 802.11v allein reicht nicht: Vorschläge auf 6 GHz gehen hinaus
  (`all 15` mit `count=15`), die Clients blieben trotzdem bei −78 bzw. −84; ohne Anmeldeschwelle Anmeldungen bei
  −80…−87. Danach Schwellen wieder an (Admin-Guide 9.6).
* **Backup-Manager** (`manager-backup`, DM3.1/DM3.2/DS2.5, DU4.1) – 2026-11-08 am zweiten Standort (hAP be³ Media
  als `switch,ap,manager-backup`, 7.25.1, v102–v104): Aufnahme ohne Rollback, Spiegel im Takt (live, archive, meta),
  alle `cfmd-*` gesperrt, `$cfmPlan` des Geräts ohne Änderung. Ausfalltest: Primary (CHR) gestoppt, die Geräte
  liefen mit ihrem Stand weiter und zogen nichts vom Backup; nach 33 min ohne Spiegel kam `primary/on` am
  Webhook an, nach dem Neustart des Primary und dem nächsten Spiegel (v104) `primary/off`. Befund: Die Geräte
  versuchen in der Zeit den Backup per SSH und scheitern an den gesperrten Usern – 65 `login failure`
  (`system,error,critical`) in rund 25 min, auch im Syslog-Server – seither abgewiesen ohne Anmeldung (DS2.5.1).
  Nach dem Neustart des CHR fehlten die Manager-Funktionen bis zum ersten Takt bzw. `/system script run cfm-mgr` –
  seither `cfm-mgr-boot` (DM2.1.1). Beides im Labor, auf Hardware mit dem nächsten Release.
  Framework-Updates am Backup auf Flash (DM1.1.1, Module erst lesen, dann setzen): v108, v110, v119 und v122 bis
  2026-11-26 ohne Fehler und ohne Rollback – der Fehler `no such item (/file/get; line 26)` ist geschlossen.
* **Umschaltbarer Port aus Home Assistant** (DP1.4.1, TODO 76) – 2026-11-07 am zweiten Standort (hAP be³ Media,
  7.25.1, v102): Release ohne Rollback (Gruppe `cfm-api`, User, Regelblock `capi`, Dienst `api` nur für HA; auf den
  vier Routern die Forward-Freigabe in die MGMT-Zone); das API-Passwort kam mit dem Secret-Push, nachdem der Manager
  selbst die neue Version hatte. HA schaltet per `cfm_port.py` in beide Richtungen, jeder Wechsel kommt als `ev`
  `port` am Webhook an. Ein Container von Hand auf dem Gerät (eigene Bridge, veth, NAT) blieb unberührt.
* **`asymRouting` mit Netzen, Standort ohne `pubkey`, DynDNS `cloud`** (DR3.2.1, DR4.3.1, DR4.4) – 2026-11-13 an
  beiden Standorten, remote (vier VRRP-Router mit RouterOS 7.25.1 bzw. ein CRS418 als Router und CAPsMAN mit 7.25):
  Release mit `sites` ohne `pubkey` legt Schlüssel, Zone, Interface `wg-site-<name>` und die Portfreigabe an, **keine**
  Routen `cfm:rts`/`cfm:rtb` und keine DNS-Weiterleitung; der Weg über den LAN-LAN-Tunnel der Fritz!Boxen bleibt. Der
  Tunnel läuft nur am VRRP-Master, an den Backups ist er aus; den gemeinsamen Schlüssel bringt der Secret-Push, den
  die Rolle selbst anfordert (`sv=0`, Log „Schluessel … weicht vom gemeinsamen … ab“). `/ip/cloud` meldet je Router
  `<SN>.sn.mynetname.net` mit der öffentlichen Adresse (`status: updated`, Hinweis „behind a NAT“). **DR3.2.1:** Host
  mit Gateway VIP aus dem anderen Standort über den Fritz-Tunnel erreichbar – Ping und HTTP (200), die `notrack`-Regel
  für das Netz zählt (0 → 13 Pakete); Vergleichshost mit Fritz!Box-Gateway ebenso (TTL 62 gegen 61 zeigt den Weg der
  Antwort). Dabei: Steering 5 GHz mit `join`/`drop` braucht beim ersten Einschalten je Band eigene Datapaths – die
  CAP-Radios übernehmen sie erst nach `cfm-reprov` (Warnung im Plan), die Radios des CAPsMAN sofort.
* **Kanal-Pool und Sendeleistung 5 GHz** (TODO 72/87) – 2026-11-16 an einem Standort (CRS418 als CAPsMAN, zwei hAP ax²,
  7.25): Pegelmessung mit einem CAP als Empfänger (Scan vom CAPsMAN aus): `antenna-gain` ändert weder `tx-power` noch
  Pegel, `tx-power=10` senkt den Pegel um ~9,5 dB. Pool ohne 5745–5825, dafür DFS 5500–5580/5660–5700 (v39): CRS418
  27 dBm statt 14 (Pegel am CAP −70 → −51 dBm), hAP ax² 18 dBm (Maximum der Hardware) statt 14; 1 min CAC nach dem
  Wechsel auf einen DFS-Kanal. Framework-Update mit DM1.4/DG2.4.1 im selben Release: Module vorab importiert,
  `$cfmCheck` gibt selbst aus, alle Geräte `ok`.
* **PPSK mit normaler Passphrase und FT-Roaming** (DW2.2, DW2.2.1, TODO 74 b): Die VLANs aus den Einträgen gelten, auch mit FT (2026-11-04). *2026-11-12 (CRS418 als CAPsMAN,
  7.25, v37):* normale Passphrase als Gruppeneintrag (DW2.2.1) und PPSK nebeneinander in einer SSID, Secret-Push trennt
  verbundene PPSK-Clients nicht mehr, FT-Wechsel zwischen den Bändern eines Radios-Paars behält das VLAN (der Kommentar
  mit der Gruppe steht nur nach einer vollen Anmeldung). Ein neues Android-Profil
  meldete mit der PPSK zunächst „falsches Passwort“, ein späterer Versuch ging. *Korrektur 2026-11-13:* Die SSID bot
  nur WPA2 an (`authentication-types=wpa2-psk` an allen Radios) – die Vermutung „zuerst SAE“ trifft nicht zu, Ursache
  offen (Tippfehler oder WPA3 im Profil gewählt?), Wiederholung vor Ort.
  *2026-11-17 bestanden (v39):* normale Passphrase einer Test-SSID → `vlan-id=200` (ein erster Versuch brach nach 7 s
  ab, mit Lease aus VLAN 200 – der Schlüssel war angenommen, Ursache beim Handy); FT-Roaming mit PPSK (`ft-wpa2-psk`,
  VLAN 2) ap1 → ap2 → cm1 → ap1, auch zwischen den Bändern, Dauer-Ping ohne Verlust.
* **Weitere SSIDs im lokalen Fallback, Vorgeschichte** (DW1.8 bis 2026-11-16, TODO 40): 2026-11-04 hing keine
  lokale Kopie an (SSID der CAP-Slaves nur in `monitor`→`about`); Fix DW1.8.1 mit zweitem Apply vom Agent.
  *2026-11-12 (v37):* beide hAP ax² hängen die lokale Kopie `cfm-guest` an die Gast-Interfaces, ohne `force`-Push.
  Offen: der Client-Test im Fallback (CAPWAP zu einem AP sperren).
  *2026-11-16 (v39, hAP ax², 7.25; Trennung per Bridge-Filter `output` auf die CAPsMAN-MAC, 3 min):* die
  **Master-SSID sendet lokal weiter** (gleiche BSSID, Client nach ~10 s wieder verbunden, VLAN des Masters geht,
  Rückkehr ohne Aussetzer). Die **Gast-Kopie sendet nicht**: Laptop mit fester BSSID der Gast-SSID → NetworkManager
  `ssid-not-found` nach 16 s; Scan im Fallback zeigt am AP nur die Master-SSID, obwohl `cfm-guest` an den
  Gast-Interfaces hängt und sie nach der Rückkehr `running` sind. cfm greift im Fallback nicht ein (erst der
  Agent-Lauf meldet „WLAN im lokalen Fallback“). Diagnose (Log aus dem AP nach 60 s ohne CAPsMAN): nur die Master
  aktiv, die vom CAPsMAN angelegten Slaves deaktiviert oder weg – Ursache gefunden, neu gelöst mit DW1.12 (nächster Eintrag). Dabei 5 GHz im
  Fallback in DFS-CAC (lokale Kanalwahl). Clients ohne feste BSSID wechseln in 1–3 s zum Nachbarn.
* **Fallback weiterer SSIDs (DW1.12)** – 2026-11-18 an einem Standort (CRS418 als CAPsMAN, zwei hAP ax², 7.25, v40):
  Probelauf je AP `add=4;rem=0;set=2` (DW1.12.1: kein `entfernt: … wdp…`). Erster Apply schaltet `slaves-static` ab
  (CAP trennt ~4 s), `cfm-apfollow` startet den zweiten Apply ~50 s später von selbst, er entfernt je AP **10** alte
  statische virtuelle APs; danach je AP 4 dynamische Slaves und `fb-guest-wifi1/2` (aus). Gast über den CAPsMAN
  unverändert. Trennung per Bridge-Filter (3 min): „lokale Fallback-SSIDs an“ nach 11–18 s, 2,4 GHz im Scan ~33 s
  nach dem Abriss, 5 GHz (DFS) ~83 s; Laptop mit fester BSSID an beiden `fb-guest-…`, Lease im Gast-VLAN, Internet.
  Rückkehr: „aus“ 0–6 s nach dem Verbinden. **Befund:** den Gast-Slave am 5-GHz-Radio legt der CAP erst nach der
  CAC an – `cfm-fallback` trug nur zwei Takte nach dem Verbinden nach, der Slave stand bis zum nächsten Agent-Lauf
  (bis 15 min) ohne `cfm-iso` (zweimal reproduziert); die `fb-…` im Fallback ebenso. Fix DW1.12.2 (Abgleich in jedem
  Takt): *2026-11-23 bestanden (v42, ap2, TODO 94):* Fallback-SSIDs an nach ~20 s, bei der Rückkehr beide Gast-Slaves
  (2,4 und 5 GHz) in derselben Sekunde in `cfm-iso` („nachgetragen (cfm-fallback)“), Verweise auf die vorher neu
  angelegten Interfaces entfernt. Nicht geprüft: zwei Gäste im Fallback ohne Ping untereinander.
* **Kanalbreite in `radios`, Kanäle live, Vorschlag 5 GHz (DW3.8, TODO 91, DW3.9)** – 2026-11-18 am selben Standort:
  `$cfmCheck` warnt bei 5660–5700 mit 80 MHz vor der Blockgrenze 5725 (5580 nicht). `$cfmWifiScan band=5` lieferte
  „breit“ und „robust“ mit fertiger Zeile `radios`; „breit“ übernommen (zwei Radios vorher Gleichkanal 5500/80,
  −52 dBm untereinander; danach `/80`, `/80`, `/40` in getrennten Blöcken). Die CAPs übernehmen die Pins erst nach
  `cfm-reprov` am CAPsMAN (Admin-Guide 9.3), danach `$cfmChannels` live mit `*` wie geplant. Pegel an sechs Orten
  vorher/nachher (2026-11-19): im Mittel gleich, Randlage leicht besser; ein Radio nach dem Wechsel auf 5180 bei
  gleicher Leistung (18 dBm) 4–10 dB schwächer, Ursache offen. Fehler im Vorschlag (Breite `/20` wegen Zusatz `/D`,
  CAPsMAN-Radio `?` in der CAC, Fehlalarm Rolle) → DW3.9.1, Hardware offen (unten).
* **Zertifikate für WebFig und API** (DS3.6, 2026-11-23, an einem Standort, v42, 7.25, hAP ax² und CRS418): Schlüssel und
  CSR auf dem Gerät (mit dem zweiten Agent-Lauf nach dem Apply), Signer im anderen Standort per SSH als `cfm-cert`
  über eine Fritz!Box-Kopplung, certbot `--csr` mit acme-dns (~10 s je Gerät), `cfm-cert-pull`, Import der echten Kette
  von Let's Encrypt; `$cfmTlsStatus` alle drei `ok`, 89 Tage.
* **NetBox-Start-Import und Abgleich** (DT2.3–DT2.7, TODO 55) – gegen eine echte NetBox 4.6: 2026-11-25 am ersten
  Standort (44 angelegt, 38 ergänzt), 2026-11-28 am zweiten (12 Geräte, 140 Interfaces, 8 Kabel, 138 Adressen: 236
  angelegt, 88 ergänzt, zweiter Lauf 0). Gerätetypen vorher aus der Device-Type-Library, der hAP be³ Media als
  eigene Vorlage. Die gemeinsam genutzten Netze (Onboarding, WireGuard-Admin) liegen am zweiten Standort in einer VRF
  (DT2.6); der Plan des ersten Standorts sieht danach unverändert nur seine Adressen. Abgleich: 0 Abweichungen (Hinweise:
  Geräte außerhalb von cfm, abgeschaltete Ports, fehlende `links`).
* **WLAN-Fixes am zweiten Standort** (DW1.12, DW2.2, DW2.2.1, DP3.1, TODO 74) – 2026-11-28 (hAP be³ als CAPsMAN, fünf
  APs, 7.25.2): **Gast-Fallback** – Verbindung eines AP zum CAPsMAN gesperrt (Bridge-Filter `output` auf dessen MAC,
  löscht sich nach 3 min selbst): nach 15 s sendet der AP die Gast-SSID lokal, obwohl sie am CAPsMAN ausgeschaltet ist
  (5 GHz mit DFS erst nach der CAC); zwei Gäste mit Lease aus dem Gast-VLAN und Internet, untereinander kein Ping;
  nach der Rückkehr Fallback-SSIDs aus. **Isolation** – Gast eingeschaltet: die Gast-Interfaces aller APs stehen nach
  9 s in `cfm-iso`; zwei Gäste am selben AP und an verschiedenen APs erreichen einander nicht, Gateway und Internet
  gehen. Die ARP-Anfrage (Broadcast) passiert, verworfen wird die Antwort am AP des Empfängers von der Schlussregel
  `drop` des Blocks. **PPSK** (WPA2-SSID, ohne FT): normale Passphrase → VLAN der SSID, eigene → VLAN des Eintrags,
  auch nach fünf AP-Wechseln beim Rundgang (Ping ohne Unterbrechung); der Secret-Push trennt keine verbundenen Clients. Befund: Ein Secret, das vor dem Release gesetzt wird, erreichte den neuen
  Eintrag erst mit `$cfmSecretPush` – behoben am selben Tag ([DONE.md](DONE.md#behobene-fehler)).
* **802.11v an einem Samsung-Handy** (DW2.5, TODO 97) – 2026-11-28 am zweiten Standort: Das Handy bekam nie
  Vorschläge, weil es selbst für die SSID „BTM option changed“ eingestellt hatte (Connectivity Labs, „Enhanced Wi-Fi
  compatibility“). Schalter aus: Steering-Kick auf 6 GHz, auf 5 GHz `all 3 transition requests sent` und Wechsel per FT
  nach 1 s (Admin-Guide 9.6).
* **Wi-Fi 7 (be) je AP und `cfm-reprov-alle`** (DW3.11, DW4.3.1) – 2026-11-29 am zweiten Standort (hAP be³ als
  CAPsMAN mit eigenen Radios und als CAP, 7.25.2): `"be"="5,6"` an beiden – 5 und 6 GHz senden be (CAPs übernehmen
  die geänderten Kanal-Objekte live), 2,4 GHz bleibt ax. Handy mit Wi-Fi 7 per FT ax↔be in beide Richtungen, je
  höchstens ein verlorener Ping (1/s); an 6 GHz be rx 1,9–2,4 Gbit/s. Ältere Clients (2,4 GHz n, WPA2) unberührt.
  `cfm-reprov-alle`: vier CAPs je ~30 s nacheinander, danach die eigenen Radios. **MLO** (`multi-link-mode=master`)
  am selben Tag abgebrochen: Die eigenen Radios des CAPsMAN hingen danach am statischen, abgeschalteten Werks-MLD
  und blieben aus (~3 min, Rückweg per Release) – TODO 48.
* **Framework-Update, Kanalplan mit vier Radios, Gast-Limit** (DW2.3.2, DW3.9.1, DW3.9.2, DR2.7) – 2026-12-01 am
  ersten Standort (CRS418 als CAPsMAN mit eigenen Radios, drei hAP ax², 7.25.2): Release ringweise ohne Befund, der
  Manager-Apply wartet auf laufende Manager-Befehle (einige Minuten länger). **Kanalvorschlag (TODO 95, 96):**
  „Aktuell“ mit echten Breiten (`5180/80`, `5660/40`), kein `cm1=?`, keine Rollen-Warnung, Zeile „Leistung vor dem
  Scan“ plausibel (CRS418 27 dBm ohne Antennengewinn, hAP ax² 25+5 bzw. 18+5); „breit“ 105 gegen „Aktuell“ 161. Der
  automatisch gewählte Kanal des neuen AP lag auf dem Kanal des CAPsMAN (−64 dBm) – mit Pin behoben, live per
  `$cfmChannels`. **Befund:** Der Scan wartet die CAC eines DFS-Radios nicht ab, Nachbarn fehlen (TODO 104).
  **Gast-Limit 20M/5M je Client** mit der Queue je Sekunde mitgeschrieben: Upload-Phase konstant 5,0 Mbit/s, nur
  die erste Sekunde ~6 Mbit/s (Token-Bucket), Mittel ~4,6; der Browser-Test zeigte 5,5–5,9 (misst den Upload zu hoch).
* **0.9.1 aus dem Archiv** (DR1.5.1, DR2.5.2, DG4.4.1, TODO 110, 111) – 2026-12-17 bis 20 am zweiten Standort,
  rc1 und rc2: Release ringweise, alle zehn `ok`, ein Tag ohne Befund mit rc2. Master-Ausflug beim ersten Release mit
  0.9.1: ein Backup 7 s Master, danach DHCP und WireGuard nur am Master. Ablage `flash/cfm` an CRS328, CRS310, hEX,
  hEX S (`cfm-APL073`); `cfm-drop6` ohne den Multicast an `ff02::1`; `$cfmStatus` mit `-` für ein nicht aufgenommenes
  Gerät; `$cfmPerf` auf allen Modellen. **Befunde:** CRS328 mit 16 MB Flash voll (TODO 129); `/file/get` auf `flash/`
  sporadisch „no such item“ – mit rc1 ein Rollback mit Neustart am CRS310, mit rc2 (DG4.4.1) nur noch der Umweg
  (CRS328 13 von ~74 Läufen, hEX 4, hEX S 2); `"via"="wan"` mit VRRP beantwortet den anderen Standort nicht (TODO 128).
  Dazu am 20./21.12.: Port nach Profilwechsel neu laden (DP1.5, TODO 109) am hAP be³ Media – freier Port per Release
  `access` → `hybrid:177`: `cfm-SYS020` im Probelauf, `cfm-SYS018` im Apply, 4 s danach DHCP über das getaggte VLAN 165
  am angeschlossenen Rechner, ohne Handgriff (Link blieb oben, `/interface/bridge/host` mit VID 165); zurück ebenso,
  danach nur noch VID 177. Eigene DNS-Einträge (`records`, TODO 117) aus den `post.rsc` dreier Router umgezogen –
  übernommen, der vierte Router bekam sie neu, alle lösen auf; `$cfmWifiScan band=5 data=yes` rechnet den cAP ax an
  der SRD-Grenze „bis 23 wie gemessen“, ohne 5745 im Vorschlag (TODO 124); cfm-Editor nach abgelaufener Anmeldung
  (TODO 116, auch am ersten Standort); `netbox-compare.py`, `footprint.py` (= `$cfmPerf`). **Befund:** Der Probelauf
  (`$cfmPlan`) legt mit 0.9.1 `pl/` auf den Flash und füllte den CRS328 bis zur Reserve (TODO 129); `$cfmPlan` wartet
  3 min, der CRS328 braucht länger.
* **Standort über den Internet-Router mit VRRP** (DR4.3.2, TODO 122 und 128) – 2026-12-21: erster Standort auf
  0.9.2-dev (alle vier Geräte `ok`); `dig @<VIP>` vom ersten Standort an die VRRP-Router des zweiten wird
  beantwortet, die Gegenrichtung vom zweiten Standort aus ebenso. Mit 0.9.1-rc1 blieb die Anfrage an die VIP am
  17./18.12. ohne Antwort.
* **Agent-Ablage im RAM** (DG4.7, TODO 129) – 2026-12-21/22, zweiter Standort auf 0.9.2-dev (zehn Geräte): CRS328
  und hEX melden im ersten Lauf einmal `cfm-APL077` (34 bzw. 24 Dateien), danach liegen auf `flash/cfm` nur
  `state.json`, `post.json`, `out/` und `pre.backup`; der CRS328 hat 1,15 MB frei statt 729 KB. `state.json` blieb
  über ~80 Agent-Läufe ohne Apply unverändert (Stand des letzten Apply). Nach einem Neustart des hEX lädt der
  Boot-Lauf einmal nach (`cfm-APL079`), sonst nichts. *Befund Text:* APL079 sagt „nach dem Neustart“, erscheint
  aber auch direkt nach dem Umzug (APL077 leert `dl/`).
* **Klarname der DNS-Einträge** (DN1.1.1, TODO 118 b) – 2026-12-22, zweiter Standort: alle 109 Host-Einträge am
  Primary tragen `<host>#cfm:dns:<host>` (Freigaben, Weiterleitungen und `records` behalten ihr Format); in Home
  Assistant heißt keiner der 64 Geräte-Tracker mehr `cfm:dns:<host>`.
* **NetBox-Import: Kabel zu Fremdgeräten** (DT2.7, TODO 112) – 2026-12-22, zweiter Standort gegen die echte NetBox:
  `--write` legt die Kabel zu zwei Servern über den LLDP-Namen an, nach dem Anlegen eines Windows-PCs (Interface mit
  MAC) in NetBox auch das Kabel dorthin über die MAC; Nachbarn ohne Gerät in NetBox bleiben Hinweis. Der Abgleich
  meldete das MAC-Kabel zunächst als Abweichung (`cfm-TNC051`, behoben: MAC im Plan, REST und NetBox-Job), danach
  0 Abweichungen.
* **DNS-Selbstbedienung per https und Weitergabe** (DN3.2.1, TODO 69) – 2026-12-23/24, zweiter Standort, vier Router
  mit VRRP, 7.25.2: Zertifikate aller elf Geräte von Let's Encrypt, die der Router mit beiden Namen (`cfm-XTL009`);
  `https://dns.<domain>/` aus dem LAN ohne Warnung, http dort zu; Freischaltung im Browser am Master sofort wirksam.
  Die Weitergabe scheiterte zuerst mit 401, weil `cfm:dnsui` nach dem Update fehlte; nach `$cfmSecretPush` standen
  die Einträge auf allen vier Routern (`cfm-XDQ008`, gleicher Ablauf). Mit den Fixes (DN3.2.1, Nachtrag; Release am 24.12.): Weitergabe an alle drei
  Nachbarn ohne falsche `cfm-XDQ010`, obwohl der CRS328 14 s für die Übernahme brauchte. VRRP-Wechsel mit aktiver
  Freischaltung (Priorität des Masters gesenkt, kein Ausfall): eine DNS-Anfrage an die VIP ohne Antwort, danach löste
  der neue Master die Domain weiter auf, `https://dns.<domain>/` mit seinem gültigen Zertifikat; Verlängerung dort kam
  auf den anderen drei an; Rückwechsel ohne verlorene Anfrage. Nur im Labor: `cfm-XDN003` (Passwort selbst angefordert).
  Damit auch auf Hardware geprüft: `cfm-dnsreq` als Feature-Modul (DG4.6, TODO 73; Freischaltung schon am 2026-12-06) und ein
  Signer für die Manager zweier Standorte (DS3.6).
* **DNS-Selbstbedienung per https mit nur einem Router** (DN3.2.1, TODO 69) – 2026-12-28, erster Standort, CRS418, 7.25.2,
  1.0.1-rc1: neuer CSR gleich beim Apply, Zertifikat mit beiden Namen nach gut 3 min (`cfm-XTL009`), danach `www-ssl` für die
  Zone auf und `www` zu. Im Browser aus dem Test-Netz: Domain gesperrt, `https://dns.<domain>/` ohne Warnung, http zu,
  Freischaltung sofort wirksam (`cfm-DNS010:allowed`). Keine Weitergabe versucht (weder `cfm-XDQ010` noch `cfm-XDQ011`).
* **Update von 0.9.2-dev direkt auf 1.0.1-rc1** – 2026-12-28, erster Standort, ein CRS418 (Router, CAPsMAN, Manager) und drei
  hAP ax², 7.25.2: zuerst das Notfall-Kit auf alle vier Geräte (DM3.5), dann die Rolle `capsman` noch unter 0.9.2-dev
  (Probelauf 0/0/0). Probelauf mit 1.0.1 wie im Labor (Manager `add=2;rem=1;set=25`, AP `set=2`), nichts unter
  `/interface/wifi`. Release ringweise und Kontroll-Release: alle vier `ok`, 20 Clients vorher und nachher, keine Fehler im Log.
  Hier nicht prüfbar: VRRP (TODO 135), Backup-Manager (136) und die Neuaufnahme (137). `cfm-APL077` nicht nachgesehen.
* **Update von 1.0.0 auf 1.0.1-rc1** – 2026-12-30, zweiter Standort, elf Geräte, 7.25.3: Release ringweise in acht Minuten, alle elf
  `ok`, kein Neustart. Geändert wie im Probelauf: überall der Agent, auf den vier Routern neu Skript und Zeitplan `cfm-vrrp`, auf den
  beiden Managern die Manager-Module. Ping an die VIP 221/221 und DNS 45/45, während der VRRP-Master dran war. Der Vault war auf beiden
  Managern schon vorher gleich, TODO 136 zeigt sich also erst bei der nächsten Aufnahme.
* **VRRP-Wechsel und Abgleich** (DR1.5.2, TODO 135) – 2026-12-30, zweiter Standort, vier Router, 1.0.1-rc1: Master (hAP be³) per Priorität auf
  die CHR gewechselt, nach etwa 1 s in allen Netzen, mit DHCP, `wg-admin` und Standort-Tunnel; Ping 270/270, eine DNS-Anfrage ohne
  Antwort. Die beiden Switches waren dabei für einen Augenblick Master (der Fall aus TODO 135), DHCP und WireGuard blieben dort aus,
  der Abgleich hatte nichts zu tun. Zurück: Ping 196/196, DNS 124/124. Danach DHCP eines Netzes auf dem Master von Hand aus: nach 28 s
  wieder an, `cfm-RTR007` im Log. Nur im Labor: DHCP, das auf einem Backup an geblieben ist.
* **Hook Manager → Git-Host** (DS2.4) – 2026-12-31, zweiter Standort, Manager 1.0.1-rc1, `cfm-git-sync` von 1.1.0-dev in einem
  Debian-13-Container mit Push auf einen eigenen Git-Server: `$cfmVaultBackup` ruft den Git-Host per `ssh-exec`, `cfm-MGR007 Hook vault: OK
  <commit>` im Log, der Commit kommt auf dem Server an, ein Abgleich dauert 1,5 s. Der Zugang zum Manager läuft hier über `tls.from`; der
  Container erreicht damit kein anderes Gerät. Beim ersten Release mit `hook` je Ereignis einmal `cfm-MGR008 … host key not trusted`
  (Release und zwei Promotes), bis der Manager das Release selbst angewendet hatte. Noch offen: ein Release mit schon bekanntem Schlüssel.
* **Abgebauter AP und Wiederaufnahme** (DW4.2.1, TODO 58) – 2026-12-23, zweiter Standort: cAP ax per PoE am Switch
  abgeschaltet, aus Inventar und Hostfiles genommen; Probelauf am CAPsMAN `cfm-WIF049` mit allen sechs festen
  Interfaces (Slaves zuerst) und dem DNS-Eintrag, Release: `cfm-WIF050`, keine Interfaces mehr, alle übrigen Geräte
  `ok`. Zurück: Inventarzeile und Hostfiles wieder hinein, Release, PoE an – der cAP holte den Release selbst
  (der Push an das ausgeschaltete Gerät scheiterte erwartungsgemäß), der CAPsMAN legte die sechs Interfaces unter
  denselben Namen wieder fest an, abgeschaltete SSID weiter aus, alle zehn Geräte `ok`, ohne Handgriff am Gerät.
* **Update von 0.9.2 auf 1.0** (Review für 1.0) – 2026-12-26/27, zweiter Standort, elf Geräte, 1.0.0-rc2, zuerst 7.25.2, ab
  dem 26.12. mittags 7.25.3:
  * **Upload und Release** ringweise ohne Fehler, alle elf `ok`, seitdem keine Fehlermeldung von cfm im Log des Managers.
  * **RAM-Disk** (DG4.7.1): `cfm-ram` an CHR, hAP, cAP und L009, keine an hEX und CRS328.
  * **Flash** (DG4.7.1): 28 h nach dem Neustart 600 bis 900 Sektoren an cAP ax, hAP ax³, L009 und hEX S (ein zweiter hAP ax³
    2300), am Manager 60 bis 80 je Minute (virtuelle Platte).
  * **Dauer** (DG4.8), Import ohne Änderungen, 0.9.2 mit 7.25.2 → 1.0 mit 7.25.3: CRS328 63,3 → 9,4 s, hAP be³ 10,0 → 6,3 s,
    hEX 6,5 → 5,6 s. Auf dem hEX bleibt der Gewinn also klein.
  * **Reapply** (DG2.3.2): L009, hEX S und CRS310 melden nach einem Tag `cfm-APL081`, `pre.backup` behält sein Datum. Die acht
    Geräte mit `post.rsc` wenden wieder an, alle mit null Änderungen und ohne Speicherfehler, auch der CRS328.
  * **Spiegel** (DM3.4): zwei Stunden ohne neue Dateien unter `cfm/` am Backup-Manager.
  * **Geräte-User** (DS2.5.2): alle `cfmd-<name>` noch da. **Schlüssel-Sperre** (DS2.6): nach dem Apply alle User frei.
  * **Netzplan** (DU1.1): ein Gerät am CRS328 auf einen anderen Port gesteckt, `cfm-NET014` meldete „fehlt“ nach 24 und „neu“
    nach 23 min. `$cfmLinks accept=yes` übernahm danach die neue Verkabelung.
  * **Signer** (DS3.6.2): neues Skript, Lauf ohne `TCS017`, alle Zertifikate `ok`. Ein neuer Antrag kam noch nicht.

## Offen auf Hardware

* **Review für 1.0** (2026-12-25, Labor siehe unter „Läufe je RouterOS-Version“): am zweiten Standort bestanden, siehe
  [Bestanden](#bestanden). Offen:
  * **`cfm-lease`** (DS3.7): Der Timer auf dem Proxmox-Host trägt weiter ein. Von einem anderen User gestartet kommt
    `cfm-MGR071`.
  * **Geräte-User** (DS2.5.2): Wurden schon Geräte entfernt, nach zwei Ticks `cfm-ONB140` im Log beider Manager.
  * **Schlüssel-Sperre** (DS2.6): Home Assistant am Primary verbindet sich nach `$cfmHostKeySave` neu.
  * **Signer** (DS3.6.2): Erneuerung eines Zertifikats mit dem neuen Skript.
* **Notfall-Kit** (DM3.5, 2026-12-26, Labor `e2e.sh` 20): noch an keinem echten Gerät eingespielt. Ablauf: ein entbehrliches Gerät
  mit serieller Konsole, `pre.backup` vorher herunterladen, `/system/reset-configuration no-defaults=yes skip-backup=yes`. Prüfen:
  Sind die Dateien noch da? `/import …/rescue.rsc`, danach eingefügt mit 100 ms je Zeile (gehen Zeichen verloren?), Ports und
  VLANs wie vorher, Befehle vom Manager. Dazu ein Reset per Taster (überleben die Dateien? TODO 138).
  **Netinstall** (DM3.5.2, seit 2026-12-29 im Kit): an einem Gerät mit Aufkleber-Passwort den Befehl aus dem Kit nehmen, über den
  Port `BOOT` oder `ether1` starten, einmal mit Strg+E und einmal mit dem Reset-Taster. Kommt `admin` danach ohne Passwort hinein?
* **SSH-Host-Keys prüfen** (DS1.5.1, TODO 126, 2026-12-17, Labor `e2e.sh` 14t, `e2e-onboard.sh pin`) – am 2026-12-26 am
  zweiten Standort (1.0.0-rc2, 11 Geräte, 7.25.2) bestanden: Release ringweise, Push, Secret-Push, Host-Keys der Manager im
  Vault, `$cfmRekey host=<ap> sftp=yes`; ein Gerät lehnt einen nicht hinterlegten Schlüssel ab. Dabei TODO 136 gefunden. Am
  2026-12-28 auch am ersten Standort (1.0.1-rc1, ein Manager, drei APs, 7.25.2): Schlüssel vorher verglichen, Release ringweise,
  ein weiteres Release mit eingeschalteter Prüfung, Push, Secret-Push; den Host-Key des Managers legte cfm selbst in den Vault.
  Offen: Aufnahme mit `pin`. Ablauf: `"sshHostKeys"="pin"`, `$cfmCheck` (kein `cfm-CHK241`), Release ringweise. Erwartet: `cfm-SYS030` auf dem
  Manager, `/ip/ssh/known-hosts` mit `cfm:kh:m` (Manager) auf jedem Gerät und `cfm:kh:d` (Geräte) auf dem Manager,
  `$cfmStatus` alle `ok`, `$cfmPush`/`$cfmSecretPush` gehen. Dann `$cfmHostKeySave` (Vault), ein Onboarding bzw.
  `$cfmEnroll` eines Bestandsgeräts, `$cfmRekey host=<ap> sftp=yes`. Zurück: Schlüssel löschen, releasen.
* **Home Assistant über api-ssl** (DU2.1.1, TODO 127, 2026-12-17, Labor `e2e.sh`, `cfm_ssid-test.py`) – am 2026-12-26 am zweiten
  Standort mit Zertifikaten aus `tls` bestanden: Integration, Gast-WLAN und Dock-Port über 8729 mit Prüfung des Namens in den
  Skripten, danach `"plain"` weg und 8728 zu, Home Assistant ohne Ausfall. Offen: selbstsigniertes `cfm-api` mit Fingerprint.
  Ablauf dafür: an einem Standort
  mit `capsmanApi` erst `"ssl"="yes";"plain"="yes"`. Erwartet: `cfm-SYS023` mit Fingerprint auf CAPsMAN, Managern und
  Geräten mit `portSwitch` (auf einem hEX unter 5 s), 8728 und 8729 offen. Dann `cfm_ssid.json` auf `"ssl": true` mit
  `"fingerprint"` (je Host), die HA-Integration „Mikrotik Router“ auf 8729 mit SSL ohne Prüfung; Gast-WLAN, Port und
  Flottenzustand schalten bzw. lesen. Zuletzt `"plain"` weg: 8728 zu, `$cfmCheck` ohne `cfm-CHK246`.
* **Energie anderer Funknetze** (DW3.5.1, TODO 51, 2026-12-20, Tool-Tests): `tools/rf-others.py` mit echten Daten
  (Zigbee2MQTT `configuration.yaml`/`bridge/info`, ZHA-Diagnose, `ot-ctl`), Werte in `wifi.rsc` `others`; dabei die
  Angaben zur Oberfläche im Admin-Guide 9.5 prüfen (wo die Werte in Home Assistant stehen, ungeprüft).
  *2026-12-24:* Zigbee2MQTT (2.1.3, zweiter Standort, nicht in Home Assistant eingebunden): `bridge/info` gelesen, Kanal
  stimmt mit `wifi.rsc` überein. `ot-ctl scan energy` am Thread-Funkmodul eines hAP be³ Media
  (7.25.2, Image `openthread/border-router` von Hand als Container, kein Thread-Netz): 16 Kanäle, vier Läufe
  bis auf einzelne Spitzen gleich, `--ot` liest sie richtig; laut sind die Kanäle um das eigene WLAN (2437 MHz, bis
  −19 dBm). Offen: ZHA-Diagnose, `configuration.yaml` selbst, die App `otbr` und der Kanalvorschlag mit echten Werten.
  Kein Hindernis für 0.9.2 (Nutzer, 2026-12-24).
* **Ausgaben aus der Prüfliste 0.9.0** (TODO 111, DR2.5.2, 2026-12-08, Labor `e2e.sh`, `e2e-vrrp.sh`):
  * `$cfmPlan` an einem Router mit Warnung des Probelaufs: ein Präfix „Warnung: “, Umlaute, keine Dublette zu
    `$cfmCheck`.
  * `$cfmChannels` zeigt ein Radio ohne Kanal mit „aus“.
* **IPv6-Grundgerüst** (DR5.1, 2026-12-03, Labor `e2e.sh` 14r): am Router eines Standorts mit DHCPv6-PD von der
  Fritz!Box (Präfix kommt an, je VLAN ein /64, Default-Route über den DHCPv6-Client), ULA und ein VLAN mit `"ipv6"="yes"`:
  Clients (Windows, Android, iOS, Linux) bekommen per SLAAC eine Adresse und die ULA des Routers als DNS-Server,
  erreichen das Internet über IPv6, aus dem Internet nichts herein (`fw6r`), eine Zone mit nur Freigabelisten
  erreicht über IPv6 nichts. Danach am zweiten Standort mit VRRP: nur `routerId` 1 macht IPv6.
* **Kanal-Scan mit DFS** (DW3.9.3, 2026-12-01, Labor grün; braucht Framework-Upload, die Pools in `wifi.rsc` erst mit
  Release): `$cfmWifiScan band=5` an einem Standort mit DFS-APs. Erwartet: Reihenfolge erst ohne DFS, dann DFS; nach
  jedem DFS-AP „warte auf das Ende der CAC“ und „sendet wieder nach ~60–70 s“; jeder AP hört die DFS-APs, die vor ihm
  gescannt haben. Klären: Meldet das eigene Radio des CAPsMAN auf DFS (5500) nach abgewarteter CAC Netze, oder liefert
  ein eigenes Radio auf DFS beim Scan nie etwas? Bei 0 Netzen erwartet: der „Hinweis“ mit den Nachbarn. Danach der
  Vorschlag mit dem Pool 36–64/100–112: nutzt „breit“ den Block 52–64?

* **Leases von außen** (DN1.3, 2026-11-26, Labor `e2e.sh` 14p): `lease.from` = PVE-Host, `cfm-lease-pve.py add <vmid>`
  für einen Gast mit Tag `cfm`; erwartet `LEASE ok`, Release, Lease am DHCP-Server, Eintrag im Overlay nach
  `pull-site.sh` sauber im VLAN-Block; danach Timer und ein Container über die Community Scripts (`var_post_install`).
  REST über https (`tools/cfm-lease.sh -r`) mit `lease.rest="yes"`, Passwort aus dem Vault (`user.cfm-lease`, DN1.3.1);
  Gast löschen → der Sweep entfernt seine Lease (`del` mit MAC).
* **NetBox – Rest** (DT2.4, DT2.5, DT2.8, DT2.9; Start-Import und Abgleich gegen NetBox 4.6 an beiden Standorten
  bestanden, siehe oben): Übernahme NetBox → Site-Daten (`tools/netbox-adopt.py`, seit DT2.9 mit Bonds, MLAG und
  Tunneln) und das Custom Script *cfm-Ist* als geplanter Job gegen die echte NetBox, dabei die Umbenennung der
  Custom Fields `cfm_ist_*` → `cfm_live_*` (0.9.1); `netbox-import.py --live --adopt-plan --overwrite` erst als
  Probelauf (ohne `--adopt-plan`) ansehen.
* **TLS-Meldung** (DS3.6.1, Labor `e2e.sh` 14f): mit `notify.url` am Standort mit Zertifikaten; erwartet keine Meldung,
  solange alle `ok` und über 14 Tage. Zum Testen `notify.tlsWarn` kurz auf mehr als die Resttage setzen (z.B. `100d`),
  Release, nach dem nächsten Tick `ev tls` „on“, zurücksetzen, „off“.
* **cfm-Editor: Hinweis bei Änderung von außen** (DT3.1.3, Browser-Test mit Attrappe): `leases.rsc` im Editor öffnen,
  `tools/cfm-lease.sh add …` laufen lassen; erwartet nach höchstens 15 s den gelben Hinweis, „Unterschiede“ zeigt die
  neue Zeile, „Neu laden“ übernimmt sie. Dazu die Tabellenköpfe (DU1.6) fett im SSH- und Winbox-Terminal.
* **Von BPDU-Guard gesperrter Port** (DU4.4, 2026-11-26, Labor grün): Gerät mit STP (Switch, Bridge eines
  Virtualisierungshosts) an einen `access`-Port; erwartet `BPDU!` in `$cfmStatus` mit Warnung, Meldung `bpdu` am
  Webhook, im NetBox-Abgleich eine Abweichung; nach Profil `vport`/`trunk` und Port aus/an wieder frei.
* **Flottenzustand in Home Assistant** (DU4.5, 2026-11-26, Labor grün): Sensor nach `home-assistant.md` 9 gegen beide
  Manager; API-User auf den Managern nach dem Secret-Push, Freigabe vom HA-Netz ins MGMT, Größe des Skripts
  `cfm-fleet` mit allen Geräten, Wechsel der Attribute bei einer Meldung.
* **Onboarding im device-mode `home`** (DO1.9, 2026-11-26, Labor grün): neues Gerät mit Werks-Modus `home` an den
  Onboarding-Port; erwartet Status `devmode` mit Anleitung und eine Meldung `onboard`. Freigabe per
  `/system/device-mode/update mode=advanced` und Mode- oder Reset-Taster, danach weiter ohne Neustart der Sitzung.
* **Zertifikate – Rest** (DS3.6): `api-ssl` mit dem Namen (Home Assistant), Erneuern nach `renew` Tagen ohne Eingriff
  (erstmals ~Januar 2027).
* **Je AP: Pool, `txPower`, Band aus** (DW3.7, 2026-11-16, Labor grün): Senkt `txPower` am CAP den Pegel wie an der
  CRS418 (Pegel an einem festen Empfänger, nicht nur `monitor`)? Übernimmt der CAP die Leistung aus der
  Master-Konfiguration des CAPsMAN, auch für die virtuellen APs? `"off"`: Regel `action=none` mit einem echten CAP,
  Radio aus im CAPsMAN-Betrieb und im Fallback, Zurücknehmen; eigene Radios des CAPsMAN-Geräts.
* **5-GHz-Pool mit DFS** (DW3.6, Vorlage seit 2026-11-16, an einem Standort seit v39): Begrenzt RouterOS 80 MHz auf
  5660–5700 korrekt (der 80-MHz-Block 5660–5720 reicht über 5725 MHz – erwartet 40 bzw. 20 MHz, `monitor` →
  `channel`)? CAC-Dauer nach einem Neustart des Radios, Verhalten bei Radar (Log `dfs`).
* **Standortkopplung und DynDNS** (DR4.3, DR4.4, 2026-11-11; Labor grün 2026-11-12): Tunnel zwischen zwei Standorten hinter Fritz!Boxen
  (Portfreigaben, DynDNS-Update beim echten Anbieter, Endpoint-Auflösung nach einem Adresswechsel), VRRP-Wechsel mit
  stehendem Tunnel, Fritz!Box-Routen für Clients mit dem Internet-Router als Gateway, DNS-Namen der Gegenseite.
  *2026-11-13:* beide Standorte vorbereitet ohne `pubkey`, Cloud-DDNS meldet (siehe oben); der Tunnel selbst folgt mit
  der Messung B (TODO 81).
* **Eigene Domain unter der eines anderen Standorts** (DR4.3.3, TODO 139, Labor 2026-12-30): Release mit 1.1 am Standort mit
  der längeren Domain, danach an beiden Seiten einen unbekannten Namen und AAAA eines bekannten Namens abfragen. Beides muss
  sofort beantwortet werden.
* **Freigaben nach Domain und je Client** (DR2.8, DR2.9, 2026-11-11; Labor grün 2026-11-12): Füllt ein echtes IoT-Gerät die Adressliste über
  den Router-DNS (TTL, `address-list-extra-time`)? Regel mit Adresse + MAC an einem VRRP-Router; `tuya`-Liste an
  einem Standort auf Domains umgestellt (*2026-11-13 ausgerollt*: statische Einträge raus, `dnsal:`-Einträge am
  Router-DNS da; die Liste steht in keiner Policy, gefüllt erst beim Anlernen eines Tuya-Geräts).
* **Onboarding-Push gegen echte Werks-Configs:** Router (ether1 = WAN mit Firewall), CRS-Switches, Geräte mit
  `flash/`-Verzeichnis; Aufkleber-Passwort (beim einzigen Versuch, einem hAP ax³ mit RouterOS 7.8, passte es nicht –
  das Gerät hatte ein leeres Passwort, der Fallback griff). Im CAPs-Modus das LED-Verhalten je Modell.
* **Manager-Bootstrap mit Reset** auf einem Gerät mit `flash/`-Verzeichnis.
* **Bridge nach Neustart/Rollback:** Auf CHR nimmt eine Bridge mit VLAN-Filtering nach dem Boot sporadisch keine
  getaggten Frames an (cfm startet die Ports dann neu). Betrifft das auch Geräte mit Switch-Chip? Auf Hardware
  prüfen, ob die Log-Meldung „Bridge-Ports werden neu gestartet“ auftritt (bisher zwei Datenpunkte ohne: hAP be³ und
  CRS418, siehe oben).
* **PPSK – Rest** (DW2.2): `ppskOnly`; SSIDs mit `ppsk` nur WPA2 (Daten oder `$cfmCheck`-Warnung, nicht entschieden –
  MikroTik: multi-passphrase nicht mit WPA3-PSK); zweiter Standort bestanden 2026-11-28 (TODO 74).
* **Backup-Manager** (`manager-backup`, DM3.1/DM3.2/DS2.5) – bisher nur im Labor (`e2e.sh`: cm2, auch als
  `manager-backup,ap`). *2026-11-08 an einem Standort bestanden (siehe oben):* Spiegel, gesperrte Geräte-User,
  `primary/on`/`off` am Webhook, Geräte ziehen nicht vom Backup. Offen: Platz auf dem Backup über längere Zeit,
  zweiphasiger Rekey mit zwei echten Managern, SSH-Sperre der Geräte am Backup (DS2.5.1) bei einem Ausfall;
  `$cfmPromoteManager` nur im Ernstfall.
* **Umschaltbarer Port** (DP1.4): Skripte und Taster an einem echten Gerät (Dockingstation), Bridge-Port mit
  Switch-Chip (`hw`), DHCP des Geräts am Port nach dem Umschalten. *2026-11-06 an einem Standort (hAP be³ Media, v100):
  Umschalten per Skript bestanden – Link-Abriss, Firmen-Laptop am Dock mit Pool-Adresse in VLAN 175 (MAC des Docks),
  Internet ja, LAN nein. Reset-Taster: startet Skripte erst mit Code in `on-event` und gesetzter `hold-time` (von Hand
  geprüft, Rolle angepasst). Abends, Release v101 mit dem Fix: Die Rolle ersetzt eine abweichende Belegung durch
  ihre eigene (auf Hardware bestätigt). Umschalten per Taster in beide Richtungen bestanden, Admin-Laptop am Dock:
  normal 177 mit `dock.42`, alt Pool-Adresse in 175, der Laptop folgt jedem Wechsel sofort per DHCP. Der
  Reset-Taster ist mechanisch unzuverlässig (normaler Druck 0 von 5, kräftiger 6 von 8, ohne Rückmeldung) – Schalten
  aus Home Assistant folgt (TODO 76). Bei jedem Umschalten ein `cfm-drop` für den DHCP-Discover des Geräts am Port
  (TODO, Bekannte Fehler). Offen: Release im alt-Zustand (darf nicht zurückschalten), Bridge-Port mit `hw` an einem
  CRS, Meldung an den Webhook beim Tasterdruck (gleicher Skriptrumpf wie beim Schalten aus HA, das 2026-11-07
  bestanden hat, siehe oben).*
* **`$cfmSniff mirror=<Port>`** (DU2.3.1): Eigenschaftsnamen je Switch-Chip, CPU als Spiegelziel, CPU-Last, sieht
  der Sniffer die gespiegelten Frames (TODO 75).
* **Steering 2,4 GHz:** Beim Rundgang 2026-11-08 kein einziger Vorschlag, obwohl ein Client 25 s unter `threshold`
  lag (an einem Tag nur einer auf 2,4 GHz). Gezielt prüfen: Client 2 min unter der Schwelle halten, `count` als
  Zahl, Log `wireless,debug`.
* **Pakete auf dem Backup-Manager** (TODO 7): Spiegel offener Aufträge und Laden nach einer Beförderung.
* **RouterOS-Update des Managers bei wenig Platz** (DV1.8, TODO 141): im Labor bestanden, auf einem echten Manager mit knappem
  Speicher offen.
* **Rolle `router` auf einem CRS mit L3-Hardware-Offloading** (DR1.2): Schaltet sie `l3-hw-offloading` ab, läuft
  VRRP danach, und gibt es beim Umschalten einen Aussetzer im gerouteten Verkehr?
* **Feste NAT-Adresse** (`wan@<Adresse>`, DR2.3) bei VRRP: Wandert die Adresse mit dem Master, und übernimmt der neue
  Master den ausgehenden Verkehr ohne Hand-Eingriff (bestehende Verbindungen brechen ab, conntrack wird nicht
  abgeglichen)?
* **Feste Leases** (DN1.1): Stört eine schon dynamisch vergebene Lease derselben MAC das Anlegen der festen? (Am
  Standort vorher von Hand gelöscht.)
* **Schaltbare SSID** (DW4.1/DW4.2, TODO 58): Bleiben beim Abschalten von `capsmanRadios` feste Interfaces der eigenen
  Radios stehen?
* **MLO mit FT** unter 7.25 („wifi - add fast transition support for MLD devices“, DW2.3, TODO 48). *2026-11-29:* be
  an den Wi-Fi-7-APs bestanden (DW3.11, siehe [Bestanden](#bestanden)); MLO an den eigenen Radios des CAPsMAN
  abgebrochen (Werks-MLD `mld1`). Offen: MLO an CAPs (mit `mld-datapath`), danach FT mit MLO.
* **MLO-Schutz** (DW2.3.2, 2026-11-30, Labor grün): Mit `capsmanRadios` und einer SSID mit MLO bekommt der CAPsMAN
  eigene Regeln ohne MLO; erwartet: eigene Radios laufen, die CAPs bekommen MLO, `mld-interface` der eigenen Radios
  leer. *Ohne MLO bestanden 2026-12-01* (CRS418 als CAPsMAN mit eigenen Radios, kein Werks-MLD): nach dem
  Framework-Update beide eigenen Radios in Betrieb, Clients wieder da.
* **DFS je AP** (DW3.10, TODO 92, 2026-11-21, Labor grün): Am zweiten Standort seit 2026-11-22 (v119) tragen die
  Kanal-Objekte je AP und die lokalen Kopien `skip-dfs-channels=10min-cac` (aus `"dfs"="1min-cac"`). Offen: ein AP mit
  `10min-cac` auf einem Wetterradar-Kanal (Pin), die übrigen ohne.
* **Kanalvorschlag nach DW3.9.2** (TODO 96, 2026-11-20, Labor grün): *5 GHz bestanden 2026-12-01* (siehe
  [Bestanden](#bestanden)); offen `band=6` mit Vorschlag an einem Standort mit 6-GHz-Radios; die Knöpfe „Kanäle“/„WLAN-Scan“ im cfm-Editor (DT3.5). `wifiDebug` (DU3.5) läuft am
  zweiten Standort seit 2026-11-22 am CAPsMAN (Puffer `cfmwdebug` statt Handeintrag).
* **Neue Master-SSID mit eigenen Radios** (DW1.11): Schaltet der Secret-Push den CAPsMAN ein, provisioniert der
  erzwungene Apply die eigenen Radios mit allen SSIDs? (CHR hat keine Radios.) Beim nächsten Release mit neuer
  Master-SSID: Ausfall nur für die Dauer des Applys plus höchstens 30 s, Log `meldet nach dem Push Secrets v0`.
* **Fremdgerät per MAC in ein anderes VLAN** (DW2.6): Roaming zwischen APs (2026-11-05 nur an einem CAP getestet,
  siehe Bestanden), Roaming mit FT.
* **MLAG** (DP2.2) auf CRS3xx: Offload im Switch-Chip, Ausfall eines Knotens (Strom aus, nicht nur Link), Umbau eines
  Uplinks, über den der Weg zum Manager läuft (Labor: ein 802.3ad-Port ohne Gegenstelle leitet weiter),
  `mlag-lacp-fallback` ab 7.25. Ebenso LACP-Bonds (DP2.1).
* **Isolierte VLANs** (DP3.1) an echten APs: Der CAPsMAN gibt `interface-list` nicht an die CAPs weiter, und
  Client-Isolation trennt nicht zwischen den Radios eines AP (beides 2026-11-04). *2026-11-12 (v37):* zwei Gäste an
  verschiedenen Radios des CAPsMAN (CRS418, 2,4 und 5 GHz) erreichen einander nicht mehr (Bridge-Filter, letzte
  Regel `drop`), Gateway und Internet gehen; `cfm-iso` an den APs enthält die Gast-Interfaces. *2026-11-28 am zweiten
  Standort bestanden:* zwei Gäste an verschiedenen APs (siehe [Bestanden](#bestanden)); es greift die Schlussregel
  `drop` ohne Protokoll, die Frage `ip` oder `vlan` stellt sich dafür nicht. Offen an Switches: `hw=no` an isolierten
  Access-Ports (Durchsatz über die CPU).
* **Bandbreitenlimit** (DR2.7): drei Clients gleichzeitig (erst dann greift bei 20M/5M je Client die Gesamtgrenze
  50M/10M); Gegenprobe der Annahme aus der
  MikroTik-Doku – Ausnahme kurz abschalten, läuft der Gast dann ungebremst?; CPU-Last der CRS418 unter Volllast.
* **`asymRouting`** (DR3.2, TODO 67): Ausfall des Internet-Routers – bleiben die internen Wege?; VRRP-Wechsel;
  Portfreigabe auf einen Host mit Gateway VIP. **Netze** (DR3.2.1): bestanden 2026-11-13 (siehe oben); offen nur, dass
  die Regel mit dem `pubkey` der Standortkopplung entfällt (TODO 81).
