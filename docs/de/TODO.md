# TODO – geplante Verbesserungen

## Übersicht offener Punkte (Stand 2026-12-08)

Erledigtes steht in [DONE.md](DONE.md): der Verlauf, die erledigten Punkte mit ihren Nummern und die
behobenen Fehler. Ist von einem Punkt nur ein Rest offen, steht er hier gekürzt auf diesen Rest, der frühere
Text ebenfalls dort. Neue Punkte bekommen die nächste freie Nummer (zuletzt vergeben: 119). Was auf Hardware und im Labor
geprüft ist: [TEST-STATUS.md](TEST-STATUS.md). Offen, grob nach Nutzen:

* **Neu 2026-11-11, Labor grün (12.11.):** Standortkopplung (15, DR4.3) mit DynDNS (DR4.4) und Freigaben nach Domain
  bzw. je Client (20, DR2.8/DR2.9) sind umgesetzt und im Labor bestanden (`e2e-vrrp.sh` 164, `e2e.sh` 477). Nächster
  Schritt: Rollout an beiden Standorten (Site-Overlays vorbereitet, Reihenfolge Admin-Guide 8.17), Hardware-Test (80).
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
  Ethernet-Ports im Agent-Status, `tools/netbox-compare.py` (Admin-Guide 8.21). *Baustein 2 vorbereitet (25.11.):*
  `tools/netbox-import.py`. *2026-11-28:* Start-Import und Abgleich am zweiten Standort gegen die echte NetBox (DT2.6,
  DT2.7, siehe 55).
* **Neu 2026-11-25, erledigt 2026-11-26 (Nachtschicht):** 99 (Flottenzustand für Home Assistant, DU4.5), 100 (von
  BPDU-Guard gesperrte Ports melden, DU4.4) und 101 (Onboarding prüft `device-mode`, DO1.9), dazu 98 (DR1.6); Hardware
  offen ([TEST-STATUS.md](TEST-STATUS.md#offen-auf-hardware)).
* **Neu 2026-12-08 (Nutzer, nach 0.9.1): 119 – Labor-Skripte zweisprachig** (bekannter Fehler 0.9.1).
* **Neu 2026-12-07 (Hardware, Prüfliste 0.9.0 abends): 118 – zwei Befunde zur Entscheidung:** doppelte Geräte in
  Home Assistant mit Namen `cfm:dns:<host>` und Antworten an den anderen Standort per ICMP-Redirect am Router vorbei.
  *Redirect 2026-12-08 entschieden (so lassen, DR3.2/8.13); HA: wohl ein Gerät mit zwei MACs, Prüfung beim Nutzer.*
* **Neu 2026-12-07 (Nutzer, für 0.9.1): 117 – eigene DNS-Einträge (A, AAAA, CNAME) zentral in `dns.rsc`**, *umgesetzt
  2026-12-07 (DN3.3), Labor bestanden (Bestätigungslauf 8.12.), Hardware am Wochenende 12./13.12.*
* **Neu 2026-12-06 (Nutzer, für 0.9.1): 116 – cfm-Editor zeigt nach abgelaufener Anmeldung leere Dateien ohne
  Hinweis** (am ersten Standort als 110 notiert, Nummer schon vergeben; bekannter Fehler 0.9.0), *umgesetzt
  2026-12-07 (Branch `dev-0.9.1`, Browser-Test `cfm-editor-browser-test.py`), Hardware offen*.
* **Neu 2026-12-07 (Hardware, Prüfliste 0.9.0): 115 – sechs Fehler aus der Prüfung**, *behoben in der Nachtschicht
  (Branch `dev-0.9.1`, siehe [DONE.md](DONE.md#erledigte-punkte))*: Lease an andere MAC, Zielport beim Onboarding,
  Umlaute im Log, Ablage auf `flash/` als Disk, SNMP SHA256 vor 7.25, Uhr in der Probe. Hardware offen.
* **Neu 2026-12-06 (Nutzer): 113 – Konfigurations-Wizard für neue Standorte**, *umgesetzt am selben Abend (Branch
  `dev-0.9.1`, Labor `e2e-wizard.sh` 24/24, siehe [DONE.md](DONE.md#erledigte-punkte))*; offen bleibt **114 –
  Onboarding-Warteschlange am Manager** (später). Nächster Schritt für 113: ein echter Standort mit dem Wizard.
* **Neu 2026-12-06 (Nutzer): 112 – NetBox-Import legt Kabel zu Geräten außerhalb von cfm an**, wenn der
  LLDP/MNDP-Nachbar eindeutig zu einem Gerät und Interface in NetBox passt; Abgleich erkennt den Alternativ-Modus
  eines umschaltbaren Ports. *Einfache Teile im Abgleich umgesetzt 2026-12-08 (0.9.1), Import für 0.9.2.*
* **Neu 2026-12-06 (Hardware, Prüfliste 0.9.0 am ersten Standort): 111 – Kleinigkeiten in den Ausgaben**
  (`$cfmStatus`, `$cfmPlan`, `$cfmChannels`, Log von `cfm-drop6`); Nutzer: im Anschluss an 0.9.0 in 0.9.1 beheben.
  *Umgesetzt 2026-12-08 (DR2.5.2), Hardware offen.*
* **Neu 2026-12-06 (Labor, Nachtschicht 0.9.1): 110 – nach einem kurzen Master-Ausflug (DR1.5) bleiben DHCP und
  WireGuard auf dem Backup an** (einmal in vier VRRP-Läufen, Router-Code wie 0.9.0). *Umgesetzt 2026-12-08 (DR1.5.1):* `on-backup` nach 7 s noch einmal.
* *Umgesetzt 2026-12-06 (Nachtschicht, Branch `dev-0.9.1`):* 109 (DP1.5), Hardware offen.
* **Neu 2026-12-05 (Hardware): 109 – Switch-Chip übernimmt einen Profilwechsel erst nach Aus/Ein des Bridge-Ports**
  (hAP be³ Media, 7.25.2).
* **Neu 2026-12-03 (Nutzer): 108 – Doku und Framework zweisprachig bis `1.0.0` (DG1.7).**
* **Neu 2026-12-01 (Nutzer): 106 – erstes Release des Frameworks, geplant fürs Wochenende 5./6.12.** *Erledigt
  2026-12-08: 0.9.0 als GitHub-Pre-Release.*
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
    (DU3.5), **Editor** „Kanäle“/„WLAN-Scan“ mit Übernehmen (DT3.5), Admin-Guide **8.19 WLAN-Kanäle planen**.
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
* **Offen im Verbesserungsplan:** 13, 14, 16, 18, 21–23, 25, 37, 48, 49, 51, 54, 55, 58, 62, 63, 65, 67–69, 73, 75,
  79–81, 102–104, 106–108.

## Onboarding: weitere Wege in den Onboarding-Zustand

Umgesetzt ist der **Push in die Werks-Config** (siehe README, Abschnitt Onboarding). Zwei weitere
Methoden wurden geprüft und für später vorgemerkt – *seit 2026-11-11 als Plan ausgearbeitet in
[NETINSTALL.md](NETINSTALL.md) (DO1.8, DT3.3; Umsetzung: 79). Die Entscheidung dort: Branding-Paket mit cfm-Stub
(generisch, Onboarding-Schlüsselpaar) plus Netinstall-Container auf einem MikroTik des Standorts; die beiden
Abschnitte unten bleiben als ursprüngliche Bewertung.*

### 1. Netinstall-Station (Zero-Touch inkl. Neuinstallation)

**Idee:** Neues Gerät am Onboarding-Port, beim Einschalten die Reset-Taste halten (Bestandsgeräte:
`/system routerboard settings set boot-device=try-ethernet-once-then-nand` + Reboot). Ein
Netinstall-Server installiert RouterOS in einer festen Version samt Paketen (z.B. `wifi-qcom`)
und den cfm-Stub als *Konfigurationsskript* (`netinstall-cli -s cfm-stub.rsc`).

**Vorteile**
* kein Aufkleber-Passwort nötig (das Gerät wird neu installiert)
* definierte RouterOS-Version, sauberer Ausgangszustand
* laut MikroTik-Doku führt jeder spätere `reset-configuration` bzw. Reset-Knopf das
  Netinstall-Skript erneut aus → ein zurückgesetztes Gerät landet automatisch wieder im Onboarding
* `--mac <MAC>` begrenzt die Installation auf genau ein Gerät

**Voraussetzungen / offene Fragen**
* Netinstall-Server: Linux (`netinstall-cli`) oder als Container auf einem MikroTik
  ([tikoci/netinstall](https://github.com/tikoci/netinstall), ARM/ARM64 per QEMU-Emulation;
  braucht `container`-Paket, `/system/device-mode` mit Container, USB-/NVMe-Speicher)
* Netinstall arbeitet per BOOTP/TFTP auf Layer 2: Der Container muss im Onboarding-VLAN hängen
* Etherboot braucht einen Handgriff am Gerät (Reset-Taste beim Einschalten)
* Paketquellen (npk je Architektur) müssen auf dem Server liegen und gepflegt werden

### 2. Push + Branding-Paket (Reset-fest ohne Neuinstallation)

**Idee:** Wie der umgesetzte Push, zusätzlich installiert der Manager beim ersten Onboarding ein
Branding-Paket (`.dpk`, erzeugt im mikrotik.com-Konto unter „Branding maker“) mit dem cfm-Stub
als *Default configuration*. Laut Doku stellt danach jeder Reset (auch per Reset-Knopf) diese
Default-Config wieder her → Re-Onboarding ohne Aufkleber-Passwort und ohne Netinstall-Server.

**Offene Fragen**
* Branding-Paket je Architektur? Nutzungsbedingungen des Branding Makers prüfen
* Stub-Änderungen (z.B. neue Manager-Schlüssel) erfordern ein neues `.dpk` für alle Geräte
* Zusammenspiel mit `/system/reset-configuration no-defaults=yes` (Stufe 2 des Pushs)

## Noch nicht mit echter Hardware getestet

Steht seit 2026-11-03 in [TEST-STATUS.md](TEST-STATUS.md#offen-auf-hardware) („Offen auf Hardware“), zusammen mit dem,
was auf Hardware und im Labor schon bestanden hat.

## Bekannte Fehler

Eigenheiten von RouterOS stehen in [ROUTEROS-QUIRKS.md](ROUTEROS-QUIRKS.md#auf-hardware-verifizierte-routeros-eigenheiten).
Die drei WLAN-Fehler aus den Hardware-Tests vom 2026-11-04 und 2026-11-16 (Gast-Kopie im Fallback, normale Passphrase
bei PPSK, `cfm-iso` nach dem Neuverbinden) sind seit 2026-11-23 auf Hardware behoben:
[DONE.md](DONE.md#behobene-fehler).

* **Labor-Wackler MNDP mit Quelle 0.0.0.0** (`e2e.sh` Abschnitt 14, DR2.5): Die Prüfung „cm1: MNDP mit Quelle
  0.0.0.0 still verworfen“ wartet auf einen Treffer im Zähler der Drop-Regel. Fehlschläge 2026-10-31, 2026-11-06 und
  2026-11-08 (7.25.1) – auch nach dem Anstoßen (MNDP an cm2 aus und wieder an, danach bis zu 120 s): Zähler 0, cm2
  sendet MNDP (`cdp;lldp;mndp`, 30 s). Das Verhalten stimmt jeweils (kein `cfm-drop` im Log). *2026-11-21:* Mit zwei
  VMs nachgestellt (Trunk-Port ohne Adresse, `protocol-mode=none`, Gegenseite `pvid=10`, derselbe Ablauf mit Anstoßen):
  11 von 11 Mal kam das erste Paket nach 3 s an, immer `connection-state=new` – kein Hinweis auf Connection-Tracking.
  Die Prüfung stößt jetzt nach 60 s ein zweites Mal an und zählt davor in `raw`/prerouting (Handregel): Kam nichts mit
  Quelle 0.0.0.0 an, gilt sie als übersprungen („cm2 sendet nicht“, kein Fehler von cm1); kam etwas an und die
  Drop-Regel zählt nicht, ist sie rot. Offen bleibt, warum cm2 im vollen Labor manchmal nicht sendet.

* **Labor-Wackler MLAG: sw2 im zweiten Apply nicht idempotent** (`e2e-mlag.sh` Schritt 7, 7.25.1, 2026-11-08): einmal
  `add=6;rem=3;set=6`, sw1 mit derselben Rolle sauber, die Wiederholung grün. Die VMs waren schon ersetzt, das
  Agent-Log von sw2 fehlt. Bei Wiederkehr vor dem Stoppen `/log/print where message~"gesetzt|entfernt|angelegt"`
  auf sw2 sichern.

* **Labor-Wackler Backup-Manager cm2 in `e2e.sh` 14b/14c** (7.25.2, 2026-11-26, TEST-STATUS): erster Lauf zwei ✘ in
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
  Backup-Manager erst, bis dessen Spiegel fertig ist (`cfmMirBusy`, höchstens 5 min). Bestätigung: weitere Läufe ohne ✘.

* **hAP be³ Media meldet beim Start einen Fehler im Werks-Skript** (Befund 2026-10-18, 7.24.5):
  `error while running customized default configuration script: no such item (/interface/wifi/get; line 1)`,
  obwohl `/system/default-configuration` kein eigenes Skript hat. Vermutlich sucht das Werks-Skript ein
  WLAN-Interface unter dem Werksnamen (cfm benennt sie um). Ohne erkennbare Folge; Ursache offen.

## Verbesserungsplan (Stand 2026-09-12)

Reihenfolge: 0 → 1 → 2, 3, 4 → 6, 7 → Rest nach Bedarf.

**0. Pilotbetrieb mit echter Hardware** – ein Gerät je Typ (Router, Switch, AP, Manager); deckt
die oben genannten ungetesteten Punkte ab. Größter Risikominderer vor jedem neuen Feature.
*Begonnen 2026-09-17* mit CRS418 (Router + Manager) und hAP ax² (AP), seit 2026-09-26 ein
zweiter Standort mit Switches, eigenem CAPsMAN und Manager in einer VM (siehe oben). Auf Hardware
lief der Backup-Manager am 2026-11-08 an einem Standort (Ausfalltest bestanden); VRRP mit vier Routern läuft seit 2026-10-17 an einem Standort.

### Kurzfristig (großer Nutzen, wenig Aufwand)

Alle erledigt, siehe [DONE.md](DONE.md#erledigte-punkte).

### Mittelfristig

Alle erledigt (zuletzt 6 am 2026-11-22), siehe [DONE.md](DONE.md#erledigte-punkte).

### Größere Ausbauten

13. **IPv6 – Rest** (*Grundgerüst umgesetzt 2026-12-03, DR5.1, Admin-Guide 8.24, Labor `e2e.sh` 14r*: Präfix fest oder
    per DHCPv6-PD, ULA, SLAAC mit DNS im RA, Firewall nach Zonen). Offen: Hardware (TEST-STATUS); IPv6 mit VRRP
    (Umschalten von RA und Firewall-Zustand, PD je Router); Freigabelisten und Freigaben je Client für IPv6 (DR2.8,
    DR2.9); isolierte VLANs (DP3.1); feste Adressen/DNS-Namen für IPv6; IPv6 auf den Management-Adressen der Geräte.
14. **Zentrale Admin-Anmeldung per RADIUS** (User Manager auf dem Manager; Grundlage: [RADIUS.md](RADIUS.md), Schritt 5).
16. **WPA2/WPA3-Enterprise** (externer RADIUS oder User Manager) – Rest von „WLAN-Ausbau“ (umgesetzt: DW2.2);
    Für 65b reicht der RADIUS-Teil ([RADIUS.md](RADIUS.md), Schritt 5: danach WPA-Enterprise mit denselben
    Benutzern). PPSK-VLANs auf Hardware: [TEST-STATUS.md](TEST-STATUS.md#offen-auf-hardware).
<!-- -->
18. **Optional Git als Arbeitsort** mit Review vor dem Release – bewusste Alternative zu DG1.2,
    z.B. bei mehreren Admins.
<!-- -->
21. **Weniger `/file/find` – Rest** (umgesetzt: DG4.1): auf Geräten mit USB-Stick prüfen, ob er die
    Dateiliste bremst.
22. **Fehlgeschlagener Apply löst über den Watchdog einen Reboot aus (Design-Falle, kein Bug)** –
    *Disk-Logging zurückgestellt (2026-10-01): Ein externer Syslog-Server ist geplant; den Grund eines
    Rollbacks meldet der Agent schon vor dem Neustart (`res` in `$cfmStatus`).* *Bestätigt 2026-11-01:* Bei einem
    gescheiterten Apply (Objekt von Hand angelegt, `entry already exists`) stand „Apply vN fehlgeschlagen …“ als
    Fehler im Syslog (Graylog), bevor der Rollback das Gerät neu startete. –
    Hardware-Befund, 2026-09-22: ein ungültiges RouterOS-Property (`local-forwarding` im
    WLAN-Datapath – ein Feld des alten CAPsMAN `/caps-man`, das es im wifi-Paket nicht gibt; RouterOS
    lehnt es als "bad parameter" ab) ließ `$cfmImportAll` auf
    cm1 mit einem Script-Fehler abbrechen; die Standard-Fehlerbehandlung markiert die Version als
    `bad` und rollt per `/system/backup/load` zurück - das lädt IMMER neu (RouterOS-Eigenheit,
    kein Rollback ohne Reboot möglich). Bei einem Manager, der sein eigener Primary ist, heißt
    das: ein einziges kaputtes Property in `roles/manager.rsc` bringt cm1 bei JEDEM Release in
    eine Reboot-Schleife, bis der Fehler im Quelltext behoben ist - `$cfmRelease`/`force=yes`
    verhindert das nicht, weil der interne Prüfer (`mgr-check`) RouterOS-Property-Namen nicht
    kennt. Zusätzlich: RouterOS löscht sein Log beim Reboot (RAM-Puffer) - die entscheidende
    Fehlerzeile war beim ersten und zweiten Reboot bereits weg, erst nach Einrichten von
    Disk-Logging (`/system/logging/action/add target=disk ...`) wurde die eigentliche Meldung
    ("bad parameter local-forwarding") sichtbar. Für produktive Manager erwägen: testweiser Apply
    (`$cfmPlan`) VOR dem echten Release stärker bewerben, oder Disk-Logging für warning/critical
    standardmäßig für Primary-Manager vorsehen (Flash-Verschleiß gegen Abwägen).
23. **APs mit `wifi-qcom-ac`** (hAP ac², cAP ac u.ä.): Laut MikroTik-Doku übernehmen sie `vlan-id`
    nicht vom CAPsMAN – der Datapath `cfm-cap` (DW1.3) reicht dort nicht. Die Rolle `ap` müsste je
    Radio bzw. virtuellem AP einen statischen Bridge-Port mit der PVID der SSID anlegen, und der
    CAPsMAN dürfte solchen CAPs keinen Datapath mit `vlan-id` schicken. Erst mit einem solchen
    Gerät umsetzen und testen. *Seit 2026-10-04 warnen die Rolle `ap` (Log, Probelauf) und `$cfmCheck`
    (aus den gemeldeten Paketen), wenn ein AP das Paket hat.*
<!-- -->
25. **WebFig per HTTPS – Rest** (umgesetzt 2026-11-23: DS3.6, Zertifikate einer öffentlichen CA für `www-ssl` und
    `api-ssl`, Schlüssel auf dem Gerät, Signer `tools/cert-signer/`; Labor `e2e.sh` 14n, Admin-Guide 8.20; Hardware
    2026-11-23 an einem Standort mit drei Geräten bestanden, TEST-STATUS). **Offen:** zweiter Standort, danach `www` in den Management-Netzen
    abschalten (auf Routern bleibt es für die DNS-Selbstbedienung, DN3.2); Home-Assistant-Integration auf `api-ssl` umstellen (8.20, 6.7).
    *Meldung per `notify` bei TLS-Fehler oder Ablauf in weniger als 14 Tagen umgesetzt 1./2.12. (DS3.6.1, Labor).*
<!-- -->
37. **Paketprüfung – Rest** (umgesetzt: DV1.4, NPK-Kennung): Prüfsummen von MikroTik nutzen, falls es eine
    Liste gibt.
<!-- -->
48. **RouterOS 7.25 – Rest** (Befunde und Changelog-Durchsicht: [DONE.md](DONE.md#frühere-fassungen),
    Läufe: [TEST-STATUS.md](TEST-STATUS.md)): **FT für MLD-Geräte** („wifi - add fast transition support for MLD
    devices“): DW2.3 hat MLO abgeschaltet, weil der hAP be³ als MLD kein FT anbot. Mit einem Client prüfen, ob
    MLO mit FT jetzt geht – seit DW2.3.1 je SSID (`"mlo"="enabled"` nur an der Master-SSID); geplant: direkt
    hintereinander ohne und mit MLO, im Haus und an den Messpunkten am Rand (Dauermessung). Nach dem Umschalten
    `cfm-reprov-alle` (DW4.3.1; `cfm-reprov` sieht `multi-link-mode` nicht). Echtes MLO braucht `be` an den
    Wi-Fi-7-APs (DW3.11, 2026-11-29: bis dahin sendeten die be³ nur ax). *Hardware 2026-11-29 (zweiter Standort,
    7.25.2):* be an den be³ läuft, FT ax↔be beidseitig. MLO abgebrochen: Mit `multi-link-mode=master` legt der
    CAPsMAN seine eigenen Radios an das statische, abgeschaltete Werks-MLD `mld1`, sie bleiben aus (kein
    `mld-datapath` für eigene Radios; der Apply löst `mld-interface` nur ohne MLO). **Ziel (Nutzer): MLO an allen
    MLO-fähigen APs, auch an den eigenen Radios des CAPsMAN.** Offen: wie das MLD der eigenen Radios eingeschaltet
    und in die Bridge (VLAN der Master-SSID) kommt – erst von Hand am CAPsMAN erproben; MLO am CAP (mit
    `mld-datapath`) seit 7.25 noch ungetestet. *Bis dahin (DW2.3.2, 2026-11-30):* mit `capsmanRadios` bleiben die
    eigenen Radios des CAPsMAN ohne MLO (eigene Regeln `disabled`), die übrigen APs bekommen es. *Hardware 2026-12-04:*
    `mld1` eingeschaltet und Bridge-Port (PVID der Master-SSID): Radios laufen im MLD, das Handy kommt per FT hinein (auch zwei
    Links), aber zum Client fließen keine Daten (DHCP nach 4–5 s frei, „connection lost“ bei −39 dBm); beim Zurückstellen
    löschte RouterOS `mld1` (DW2.3.2, STAND-Logbuch). **Weiter:** 1. MLO an einem Wi-Fi-7-CAP (mit `mld-datapath`) testen,
    mit `wifiDebug`; 2. geht es dort, CAPsMAN-Rolle auf ein Gerät ohne eigene Radios legen (6.6), dann MLO an allen
    Wi-Fi-7-APs; 3. sonst den lokalen Datenweg weiter untersuchen (Mitschnitt, Doku/Forum, wie `mld1` neu entsteht).
    Danach ggf. MLO für weitere SSIDs oder lokal (32).
49. **RouterOS 7.26beta1 (Kanal development, 2026-10-01)** – `e2e.sh` im Labor grün ([TEST-STATUS.md](TEST-STATUS.md)).
    Punkte aus dem Changelog, die cfm berühren können:
    * „l3hw - add VRRP hardware offloading support“: DR1.2 schaltet für VRRP das Routing im Switch-Chip
      ab. Mit 7.26 prüfen, ob ein CRS als VRRP-Router im Chip routen kann (Zonen-Firewall bleibt aber in
      der CPU – also nur für Netze ohne Filter interessant).
    * „switch - add interface-list support to port isolation“: Alternative für isolierte Kabel-Ports
      (DP3.1) im Switch-Chip statt `hw=no`.
    * „bridge - add a per-VLAN DHCP snooping option“ (Rolle `switch`, `dhcpSnoop`).
    * „cmr - add initial implementation of centralised platform for RouterOS devices, allowing updates,
      monitoring, alerts“: eine zentrale Verwaltung von MikroTik selbst – beobachten, wie weit sie reicht.
    * „wifi - add a default-country parameter in radio settings“, „ethernet - move the port bandwidth
      setting to the switch port menu“ (cfm setzt beides nicht).
<!-- -->
51. **Kanalplanung mit anderen Funknetzen – Rest** (umgesetzt: DW3.5): Energie-Messungen der Koordinatoren
    einbeziehen (Energie-Scan je 802.15.4-Kanal aus den ZHA-Diagnosedaten bzw. `commissioner energy` in
    OpenThread; die MikroTik-Radios sehen nur WLAN).
<!-- -->
54. **LibreNMS – Rest** (umgesetzt: DU4.3, Admin-Guide 8.12; SNMP und Syslog auf Hardware bestanden,
    [TEST-STATUS.md](TEST-STATUS.md#bestanden)): Geräte per LibreNMS-API aus dem Inventar anlegen (Nutzer: später;
    von Hand geht `lnms device:add --v3` mit den v3-Daten aus den Einstellungen, Admin-Guide 8.12). Ungeprüft:
    was das `wifi`-Paket direkt am CAP per SNMP liefert (der CAPsMAN zeigt keine Clients – Signal/SSID bleiben
    bei `$cfmFind`/cfm-Monitor). Standorte, die nur per WireGuard erreichbar sind: Peer für den
    LibreNMS-Server. Die Netzanbindung (zweite Schnittstelle im MGMT-VLAN, entschieden 2026-10-16) steht in
    [DONE.md](DONE.md#frühere-fassungen).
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
<!-- -->
58. **Schaltbare SSID – Rest** (umgesetzt: feste Interfaces DW4.2, Neuprovisionieren DW4.3; Umstieg und
    Rückweg im Admin-Guide 6.8; *Hardware 2026-11-04:* Grundzustand aus, Einschalten mit Ablauf nach 8 h, Aus/Ein
    startet das Radio nicht neu – andere SSIDs ohne Unterbrechung). Offen: Aufräumen der festen Interfaces eines abgebauten AP (bisher von Hand, Admin-Guide 7.4); bleiben beim
    Abschalten von `capsmanRadios` feste Interfaces der eigenen Radios stehen? Rückfall, falls feste Interfaces nicht tragen: nacheinander provisionieren (je AP
    `/interface/wifi/radio/provision` mit einigen Sekunden Abstand; die Unterbrechung je AP bleibt).
<!-- -->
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
63. **NTP-Umleitung – Rest** (umgesetzt: DN2.2, seit 2026-10-24 an einem Standort): Uhrzeit in der
    Weboberfläche einer OpenBeken-Lampe prüfen.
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
<!-- -->
67. **VIP als Gateway – Rest** (umgesetzt: `asymRouting`, DR3.2, Admin-Guide 8.13; TCP ins Internet auf
    Hardware bestanden 2026-10-31; 2026-11-12 auch für Netze hinter dem Internet-Router, DR3.2.1): **Offen:** Ausfall
    des Internet-Routers – bleiben die internen Wege?; VRRP-Wechsel; Portfreigabe auf einen Host mit Gateway VIP
    (DR3.2.1 auf Hardware bestanden 2026-11-13, [TEST-STATUS.md](TEST-STATUS.md#bestanden)). **Ziel danach:** Transfernetz für den
    Internet-Router (dann VIP für alle, zweiter Anschluss als Backup möglich), der Schalter entfällt.
68. **DNS der Router – Rest** (umgesetzt: DN3.1, Abfrage-Log per Syslog an Graylog, Admin-Guide 8.15;
    Hardware: [TEST-STATUS.md](TEST-STATUS.md#bestanden)): die Resolver-Container eines Standorts nach dem
    Parallelbetrieb abbauen; Namensschema der Standorte für `forward` (später, mit einem Standort-VPN der
    Router); DoH als Option. Selbstbedienung: 69.
69. **DNS-Selbstbedienung – Rest** (umgesetzt: DN3.2, Admin-Guide 8.14; Hardware bestanden 2026-10-31):
    `www-ssl` für die Anmeldung; befristete Freischaltung auch auf den anderen Routern (VRRP-Wechsel).
<!-- -->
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
75. **`$cfmSniff` bei gebrücktem Verkehr – Rest** (umgesetzt 2026-11-05: `mirror=<Port>`, DU2.3.1): auf Hardware
    prüfen – Eigenschaftsnamen je Switch-Chip (CRS3xx/5xx je Port, ältere Chips am Switch), geht die CPU als Ziel,
    CPU-Last, sieht der Sniffer die gespiegelten Frames. Erster Test: CRS418 an dem Standort, der nur brückt.
79. **Netinstall-Station und Branding-Paket umsetzen** (Plan 2026-11-11: [NETINSTALL.md](NETINSTALL.md), DO1.8,
    DT3.3; Prototyp `tools/branding/`): Branding-Paket im Branding Maker bauen (Login-Seite mit cfm-Start, Stub,
    CAPs-Mode-Skript, Skin, Logo), Onboarding-Schlüsselpaar im Manager (`$cfmSecret key=onboard.key`, Stufe 1 per
    `ssh-exec` statt Aufkleber-Passwort), Netinstall-Container (tikoci/netinstall) auf dem Backup-Manager eines
    Standorts mit VETH im Onboarding-VLAN, Paketquelle aus dem Spiegel-Cache; Test mit einem Ersatzgerät (hAP ax²).
    Vor dem Rollout auf Bestandsgeräte klären, ob die Installation des Pakets die Default-Config ausführt
    („Do not run script on install“, NETINSTALL.md O8).
80. **DynDNS per Anbieter-API** (`wireguard.rsc` `self.ddns.type="api"`, DR4.4): Schalter und Prüfung sind da, der
    Anbieter (Cloudflare, deSEC, Hetzner …) ist noch offen – bis dahin `dyndns2` (die meisten Anbieter, auch deSEC)
    oder `cloud`. Dazu aus 15 offen: Hardware-Test der Standortkopplung an beiden Standorten (Admin-Guide 8.17),
    `mgmt`↔`mgmt` über den Tunnel (bewusst nicht freigegeben, 2026-11-11), Namen der Standorte: B wechselt die
    Domain auf eine Subdomain von A (`b.example.net`) (Let's Encrypt später).
81. **A/B-Messung Fritz-Tunnel gegen cfm-Standortkopplung** (Nutzer, 2026-11-12): Beide Standorte bekommen die
    Kopplung vorbereitet (`sites` ohne `pubkey`, DR4.3.1), A `asymRouting` mit dem Netz von B (DR3.2.1). **A:** über
    den LAN-LAN-Tunnel der Fritz!Boxen messen. **B:** Fritz-Tunnel an beiden Boxen aus, Fritz!Box-Routen setzen
    (B: Netze von A → Router von B; A: Netz von B → VIP), `pubkey` beidseitig eintragen, Release; dieselben Messungen. *Stand 2026-11-13:* Vorbereitung an beiden Standorten
    ausgerollt (ohne `pubkey`, DR3.2.1 bestanden); beide `wgsitepub` notiert (Site-Logbücher). Als Nächstes Messung A
    (Laptop am Kabel im LAN von B, vor Ort). Messgrößen:
    Durchsatz in beide Richtungen (iperf3, ein und vier Streams), Latenz und Jitter (Ping 100×), CPU der Router beider Standorte
    unter Last, je ein Host mit Gateway VIP und einer mit Fritz!Box-Gateway in A. Danach Entscheidung (Nutzer), welcher
    Tunnel bleibt; beim cfm-Tunnel den `asymRouting`-Eintrag entfernen, beim Fritz-Tunnel `pubkey` wieder leer.
102. **Neue Systeme von außen eintragen – Rest** (umgesetzt 2026-11-26: DN1.3, Admin-Guide 8.22, `e2e.sh` 14p;
    Fragen und Entscheidungen in DECISIONS): Hardware-Test am Primary eines Standorts mit einem PVE-Host
    (`tools/pve/README.md`); REST (`/rest/execute`) bisher nur per `/execute` über SSH nachgestellt, nicht über https;
    *umgesetzt 2026-11-30 (DN1.3.1):* Passwort für REST aus dem Vault (`user.cfm-lease`), gelöschte Gäste per Sweep
    entfernen (`del` mit MAC). *Offen:* acme-dns: CNAME beim Anbieter per API anlegen bzw. eigenes Konto je System
    (Änderungen am produktiven acme-dns nur nach Freigabe und Snapshot); *Editor-Hinweis, wenn `cfm-lease` während einer
    Bearbeitung schreibt: umgesetzt 1./2.12. (DT3.1.3, Browser-Test mit Attrappe; am echten Manager offen).*
103. **Dateinamen der Geräte klein schreiben** – *umgesetzt 2026-11-30 (DM1.3.1, Admin-Guide 8.23, Labor `e2e.sh`
    14q)*: Pfade unter `state/`, `meta/keys/`, `work/hosts/` aus `$cfmLower`, ohne Rückgriff auf die alte
    Schreibweise; Umstieg einmal mit `tools/lower-names.sh`. Offen: Umstieg am zweiten Standort (Hardware); der
    erste brauchte keinen (2026-12-01: alle Namen schon klein, Release ohne Befund).
104. **`$cfmWifiScan`: CAC eines DFS-Radios abwarten** (Hardware 2026-12-01, erster Standort, vier Radios; *umgesetzt in der
    Nachtschicht 1./2.12. (DW3.9.3, Labor; Hardware offen, TEST-STATUS):* Reihenfolge ohne DFS zuerst, CAC abwarten
    (90 s, Wetterradar 11 min), Messpunkt ohne Netze mit den Netzen der Nachbarn, Pool mit 5260–5320 in Vorlage und
    beiden Overlays, Vorschlag 5/6 GHz in `lib/mgr-scan5.rsc`. Offen nur: Hardware-Lauf. Ursprünglicher Befund:) Der Scan
    fragt die APs direkt nacheinander ab. Ein Radio auf einem DFS-Kanal startet nach seinem Scan neu und schweigt
    mindestens 60 s (CAC, 10 min auf Wetterradar) – die danach scannenden APs sehen es nicht: nach dem ersten AP
    (5660) fehlte er in allen späteren Messungen, der CAPsMAN sah einen AP auf 5500 nicht. Nach dem Scan eines AP auf
    DFS warten, bis `monitor` wieder `tx-power` zeigt (mit Obergrenze), dann den nächsten; Reihenfolge so, dass
    Radios ohne DFS zuerst scannen. Dazu klären: Das eigene Radio des CAPsMAN (CRS418, 5500 mit DFS) meldete beim Scan
    **0 Netze**, auch keine fremden – Folge der CAC, oder liefert ein eigenes Radio auf DFS beim Scan nichts? Folge im
    Vorschlag: Ein Messpunkt ohne fremde Netze sieht frei aus („breit“ legte den CAPsMAN auf 5180, wo die APs fremde
    Netze hören). Außerdem: Der Pool der Vorlage lässt 5260–5320 (DFS, 23 dBm) aus (DW3.6 ohne Grund) – mit vier APs,
    die sich hören, fehlt dadurch ein 80-MHz-Block; `all=yes` nahm ihn dazu. Pool der Vorlage ergänzen?
106. **Erstes Release des Frameworks** (Nutzer, 2026-12-01; *geplant fürs Wochenende 5./6.12.2026*): Vorschlag der
    Nachtschicht vom 1./2.12. in [RELEASE.md](RELEASE.md) (Versionsschema, Checkliste, offene Fragen: Lizenz – das Repo
    ist öffentlich und hat keine, Vorschlag MPL-2.0 –, Sprache) als Grundlage – Versionsschema und Tag, Release-Notes aus DONE/DECISIONS,
    Voraussetzungen (RouterOS-Version, Labor grün, Hardware-Stand aus TEST-STATUS), Prüfung auf Standortdaten
    (`site-*` nur lokal), was ein Release enthält (Repo-Stand, `git archive`, Upload per `upload-seed.sh`) und was
    bewusst offen bleibt (TODO-Übersicht). *Vorbereitet 2./3.12. (DG1.5): `$cfmVersion` mit Git-Stand in `$cfmStatus`,
    `tools/release-check.py`, Entwurf [release-notes/0.9.0_de.md](../release-notes/0.9.0_de.md). Entschieden 3.12.
    (DG1.6): SemVer, erstes Release `0.9.0` als Pre-Release, Lizenz MPL-2.0 (`LICENSE`, `CONTRIBUTING.md`);
    Sprache (DG1.7): `0.9.0` überwiegend deutsch, zweisprachig bis `1.0.0` (108). Entschieden 4.12. (DG1.8): für
    Dritte gepflegt, Namen bleiben (Projekt `mikrotik-fleetmanager`, darin `cfm`). Offen: Tag.*
108. **Doku und Framework zweisprachig (englisch/deutsch) bis `1.0.0`** (Nutzer, 2026-12-03, DG1.7;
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
      `pcap-ziele.py` (Option `--list` neben `--liste`), `wg-client-setup.sh`, `upgrade-mirror.py`; noch deutsch die NetBox-Werkzeuge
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
109. **Bridge-Port nach Profilwechsel neu in den Switch-Chip laden** (Hardware 2026-12-05, hAP be³ Media, QCA-8386,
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
110. **Kurzer Master-Ausflug lässt DHCP und WireGuard auf dem Backup an** (Labor 2026-12-06, `e2e-vrrp.sh` deutsch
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
111. **Kleinigkeiten aus der Prüfliste 0.9.0** (Hardware 2026-12-06, erster Standort, Framework 0.9.0-dev, 7.25.2; alle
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
112. **NetBox: Kabel zu Geräten außerhalb von cfm, umschaltbare Ports** (Nutzer 2026-12-06, Prüfliste 0.9.0 am ersten
    Standort; DT2.3, DT2.7):
    * **Kabel:** `netbox-import.py` legt Kabel nur zwischen zwei Geräten im cfm-Inventar an. Sieht ein Router per
      LLDP/MNDP einen Host außerhalb von cfm (z.B. Proxmox-Host `host.example:lan`), bleibt es beim Hinweis „in NetBox
      kein Kabel (Gerät außerhalb von cfm)“. Vorschlag: Steht das Gerät schon in NetBox (ohne `cfm_role`) und hat es
      ein Interface mit dem gemeldeten Namen, legt der Import (`--write`, `--live --adopt-plan`) das Kabel an – nur bei
      eindeutigem Treffer (Name des Geräts bzw. erstes Label des DNS-Namens, genau ein Interface), beide Enden frei;
      sonst wie bisher Hinweis. Geräte selbst legt der Import nicht an (Typ, Rolle, Standort entscheidet der Admin).
      Zu klären: Nachbar ohne Identität (nur MAC, z.B. PC) – über die MAC am NetBox-Interface zuordnen?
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
114. **Onboarding-Warteschlange am Manager** (Nutzer 2026-12-06, aus 113 abgetrennt, später): Der Manager arbeitet
    registrierte Geräte nacheinander ab (z.B. `$cfmOnboardQueue`) und schaltet den nächsten Port erst, wenn das
    vorige Gerät „ok“ meldet – Reihenfolge und Ports aus dem Onboarding-Plan des Wizards (DO2.3). Zu klären: Format der
    Warteschlange (Datei aus dem Plan oder Befehle), Verhalten bei Fehler/Timeout (anhalten oder überspringen),
    Zusammenspiel mit Releases während der Sitzung (DO1.6).
116. **cfm-Editor: abgelaufene Anmeldung zeigt leere Dateien** (Nutzer 2026-12-06, erster Standort, für 0.9.1): War die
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
117. **Eigene DNS-Einträge zentral** (Nutzer 2026-12-07, für 0.9.1, DN3.3): Anlass waren die `/ip/dns/static`-Einträge
    je Router in einer `post.rsc` (erster Standort, drei Router; v135 mit einem neuen Namen dreimal von Hand). Soll:
    eine Liste in `dns.rsc` für alle möglichen DNS-Server, A, AAAA und CNAME. *Umgesetzt 2026-12-07:* `records`,
    Modul `lib/base.dnsrec.rsc`, Prüfung `$cfmCheckDnsRec`, Admin-Guide 4.8. *Labor bestanden 2026-12-07:*
    `e2e-vrrp.sh` 14 (210/210, dabei zwei Befunde behoben: `0.0.0.0`/`::` nimmt RouterOS nicht an → CHK232;
    `match-subdomain` fehlt im `get`, wenn aus → `$cfmSame`), `e2e.sh` 14s (Router immer, andere Geräte nur mit
    eigenem DNS-Server), `e2e-onboard.sh` 9. Sperren nur über `adlists` (NXDOMAIN in `records` verworfen, Nutzer
    7.12.). Offen: Umzug der Einträge am ersten Standort (im selben Release aus den `post.rsc` löschen).
118. **Befunde der Prüfliste 0.9.0, abends** (Hardware 2026-12-07, erster Standort, 7.25.2; Ursachen in der Nachtschicht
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
    * **asymRouting (DR3.2): Antworten an den anderen Standort laufen nicht über den Router** (C7: TTL 63 bei Gateway
      .1 und .2, Zähler `cfm:raw:01` 0). Ursache: Die Standardroute der Router zeigt auf den Internet-Router im
      selben VLAN, RouterOS schickt dann ICMP-Redirects (`/ip/settings send-redirects=yes`, Standard), Linux-Hosts
      senden danach direkt an den Internet-Router. Erreichbar bleibt alles; die `raw`-Regel greift nur für Hosts,
      die Redirects ignorieren. Vorschläge: (a) so lassen und in DR3.2/Admin-Guide 8.13 beschreiben (Empf.: weniger
      Last, funktioniert); (b) die Rolle `router` setzt `send-redirects=no`, damit der Rückweg einheitlich über den
      Router läuft (Firewall und Zähler sehen alles, mehr Last auf dem Router). *Entschieden 2026-12-08 (Nutzer):
      (a), beschrieben in DR3.2 (Nachtrag) und Admin-Guide 8.13.*
119. **Labor-Skripte zweisprachig** (Nutzer 2026-12-08, nach 0.9.1, bekannter Fehler in 0.9.1): Die Namen der
    Prüfungen in `tools/chr-lab/e2e*.sh` sind deutsch, auch mit `CFM_LANG=en` (rund 1.000: `e2e.sh` ~300 `ok`/`bad`
    und ~400 `expect`, dazu vrrp, mlag, onboard, wizard); die geprüften Meldungen folgen schon der Sprache. Soll: Texte
    in die Tabellen (eigener Bereich), Ausgabe nach `CFM_LANG`; danach voller Laborlauf deutsch und englisch. Alle
    übrigen Werkzeuge sind seit 0.9.1 zweisprachig.
