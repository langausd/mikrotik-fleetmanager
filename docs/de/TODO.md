# TODO – geplante Verbesserungen

## Übersicht offener Punkte (Stand 2026-12-25)

Hier steht nur, was noch offen ist. Erledigtes mit Nummern, Verlauf und behobene Fehler: [DONE.md](DONE.md). Was auf
Hardware noch zu prüfen ist: [TEST-STATUS.md](TEST-STATUS.md#offen-auf-hardware). Neue Punkte bekommen die nächste freie
Nummer (zuletzt vergeben: 134).

**Vor 1.0**

| Nr. | Punkt | Was fehlt |
|---|---|---|
| 123 | Kompaktheit auf hEX und CRS328 | mit 1.0 messen (`$cfmPerf`): Import halb so lang (DG4.8), weniger Flash (DG4.7.1) |
| 25 | WebFig nur per HTTPS | zweiter Standort, danach `www` im Management abschalten |
| 131 | Privater Host-Key kurz als Datei | klären, ob ein lesender User ihn in dieser Sekunde holen kann |
| 134 | RouterOS 7.25.3 | schließt drei Sicherheitslücken, Labor grün: an beiden Standorten ringweise einspielen |

**Sicherheit**

| Nr. | Punkt | Was fehlt |
|---|---|---|
| 130 | Altes Manifest noch einmal ausliefern | entscheiden, ob der Agent ältere Versionen ablehnt |
| 132 | Gefälschte Absender aus dem Management-Netz | auf Routern Pakete mit Management-Absender an anderen Interfaces verwerfen |
| 14, 16, 65 | Zentrale Anmeldung (RADIUS), WPA-Enterprise, 802.1X am Kabel | Fragen in [RADIUS.md](RADIUS.md) beantworten, dann Umsetzung |

**Falls es noch ein 0.9.3 gibt:** Diese Fixe betreffen auch 0.9.2 und lassen sich einzeln übernehmen: **neue Geräte mit
`flash/` lassen sich mit 0.9.2 nicht aufnehmen** (`2cb8105`, Abhilfe `/file/add type=directory name=flash/cfm`), Aufnahme mit
geprüfter Seriennummer (DS1.3.1, `ce90edc`), Signer nur für den eigenen Namen (DS3.6.2, `d87f4e7`), IPv6-Ziel `wan` (DR5.3,
`3db64ff`), `cfm-lease` und `cfm-netbox-run` nur für ihren User (DS3.7, `614566c`), Sperre für die
gemeinsamen Daten (DM2.4, `$cfmDataLock`: Der Tick konnte ein Release mit Fehlern abbrechen lassen, die es nicht gibt),
**Inventar lesen ohne gemeinsame Globale** (DM2.6, `$cfmParseVar`/`$cfmInvSave`: Mit Pech blieb nach einer Aufnahme nur das
neue Gerät im Inventar).

**WLAN**

| Nr. | Punkt | Was fehlt |
|---|---|---|
| 48 | MLO (Wi-Fi 7) mit schnellem Roaming | an einem AP testen, dann über eigene Radios des CAPsMAN entscheiden |
| 58 | Schaltbare SSID | bleiben beim Abschalten von `capsmanRadios` Interfaces stehen? |
| 62 | Mitschnitt der Wechselvorschläge | nur noch optional |
| 23 | APs mit `wifi-qcom-ac` | erst mit einem solchen Gerät |

**Netz und Standorte**

| Nr. | Punkt | Was fehlt |
|---|---|---|
| 80, 81 | Standortkopplung | Messung gegen den Tunnel der Internet-Router, danach entscheiden; DynDNS per Anbieter-API |
| 67 | VIP als Gateway | Ausfall des Internet-Routers prüfen; Ziel: Transfernetz |
| 13 | IPv6 | Hardware; VRRP, feste Adressen, isolierte VLANs |
| 68, 63 | DNS und Zeit | alte Resolver abbauen; OpenBeken-Uhrzeit prüfen |

**Betrieb und Werkzeuge**

| Nr. | Punkt | Was fehlt |
|---|---|---|
| 79 | Branding-Paket und Netinstall | Paket bauen, Hardware |
| 49 | RouterOS 7.26 | mit stable: Befundliste abarbeiten |
| 121 | Wizard für laufende Netze | zweiter Durchlauf auf Hardware |
| 55 | NetBox | Übernahme (`netbox-adopt.py`) gegen die echte NetBox |
| 102 | Leases aus Proxmox | Hardware; CNAME beim DNS-Anbieter automatisch anlegen |
| 54 | LibreNMS | Geräte per API anlegen |
| 73, 75, 21 | Kleinere Prüfungen auf Hardware | siehe unten |
| 18 | Git als Arbeitsort mit Review | nur bei mehreren Admins |
| 22 | Log auf Disk | zurückgestellt, der Syslog-Server deckt das ab |
| 133 | Code-Kommentare englisch | entscheiden, ob vor 1.x |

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

13. **IPv6 – Rest** (*Grundgerüst umgesetzt 2026-12-03, DR5.1, Admin-Guide 10.6, Labor `e2e.sh` 14r*: Präfix fest oder
    per DHCPv6-PD, ULA, SLAAC mit DNS im RA, Firewall nach Zonen). Offen: Hardware (TEST-STATUS); IPv6 mit VRRP
    (Umschalten von RA und Firewall-Zustand, PD je Router); Freigaben je Client für IPv6 (DR2.9;
    Freigabelisten und `mtupdate`: DR5.2, Labor grün 10.12.); isolierte VLANs (DP3.1); feste Adressen/DNS-Namen für IPv6; IPv6 auf den Management-Adressen der Geräte.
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
    `api-ssl`, Schlüssel auf dem Gerät, Signer `tools/cert-signer/`; Labor `e2e.sh` 14n, Admin-Guide 11.9; Hardware
    2026-11-23 an einem Standort mit drei Geräten bestanden, TEST-STATUS). **Offen:** zweiter Standort, danach `www` in den Management-Netzen
    abschalten (auf Routern bleibt es für die DNS-Selbstbedienung, DN3.2); Home-Assistant-Integration auf `api-ssl` umstellen (8.20, 6.7).
    *Meldung per `notify` bei TLS-Fehler oder Ablauf in weniger als 14 Tagen umgesetzt 1./2.12. (DS3.6.1, Labor).*
<!-- -->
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
49. **RouterOS 7.26** – 7.26beta1 (Kanal development, 2026-10-01): `e2e.sh` im Labor grün; 7.26rc2 (2026-12-08):
    `e2e.sh` 656/663, alle ✘ durch die Downgrade-Sperre unten ([TEST-STATUS.md](TEST-STATUS.md#läufe-je-routeros-version)).
    Entscheidung 20.12.: nur Labor und Changelog, neue Funktionen erst mit 7.26 stable.
    Befunde aus 7.26rc2, die cfm betreffen (zu tun mit stable):
    * **Downgrade-Sperre im device-mode:** `allowed-versions` (7.26rc2: `7.24.4..7.*`, …); ältere Pakete
      installiert RouterOS nicht (Log `system,error … not allowed by device-mode`), ändern nur mit Bestätigung am
      Gerät. *Erledigt 2026-12-25 (DV1.7), die Sperre steckt schon in 7.25.3.*
    * **wifi: CAPsMAN-Interfaces nach Radioverlust nicht entfernbar** – behoben in 7.26; unter 7.25 kann das Aufräumen
      von TODO 58 (DW4.2.1) an solchen Interfaces `WIF051` melden. Auf Hardware beobachten.
    * **wifi-qcom: antenna-gain wirkt auf die Sendeleistung** – `txPower` je AP (DW3.7) und die Prüfung der Grenzen
      mit stable nachmessen.
    * **wifi: Kanalangabe des CAP nach CAPsMAN-Wechsel** (TODO 91) und **MLD-Verkehr über CAPsMAN** (TODO 48) – mit
      stable dort nachprüfen.
    * **ssh: Exitcode bei fehlgeschlagenem Befehl** – `$cfmExec` und `tools/` werten Exitcodes aus; mit stable prüfen,
      ob ein bisher „grüner“ Aufruf jetzt scheitert. **ssh: ECDSA-Schlüssel** – DS3.3 lässt drei Typen zu, ggf. erweitern.
    * **WPA2-Passwort 8–63 Zeichen erzwungen** (`$cfmCheck` prüft die Länge der WLAN-Passwörter im Vault noch nicht – ergänzen), **WPA3-Übergang lehnt Clients ohne MFP ab** (Hinweis
      im Admin-Guide), **REST-Login ohne Policy `api`** behoben (DN3.2.1 nutzt REST), **console: Größenangaben G/M**
      (DNS `cache-size`), **wireguard: ohne Peers nicht mehr running**, **netinstall aus dem Update-Kanal** (TODO 79),
      **Zertifikat per PEM einfügen**, **SNMP AES-256** (DU4.3), **system: VRF für Paket-Updates** (DV1.5).
    Punkte aus dem Changelog von 7.26beta1, die cfm berühren können:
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
<!-- -->
54. **LibreNMS – Rest** (umgesetzt: DU4.3, Admin-Guide 11.5; SNMP und Syslog auf Hardware bestanden,
    [TEST-STATUS.md](TEST-STATUS.md#bestanden)): Geräte per LibreNMS-API aus dem Inventar anlegen (Nutzer: später;
    von Hand geht `lnms device:add --v3` mit den v3-Daten aus den Einstellungen, Admin-Guide 11.5). Ungeprüft:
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
    Rückweg im Admin-Guide 9.8; *Hardware 2026-11-04:* Grundzustand aus, Einschalten mit Ablauf nach 8 h, Aus/Ein
    startet das Radio nicht neu – andere SSIDs ohne Unterbrechung). *Aufräumen der festen Interfaces eines abgebauten
    AP umgesetzt 2026-12-20 (DW4.2.1, Labor `e2e.sh` 14c), Hardware offen; der Rückfall „nacheinander provisionieren“
    entfällt (die festen Interfaces tragen).* *Hardware bestanden 2026-12-23 (zweiter Standort, cAP ax, TEST-STATUS):*
    WIF049/WIF050, Interfaces weg, Wiederaufnahme ohne Handgriff; Admin-Guide 7.4: Inventarzeile statt nur Hostfile.
    Offen: bleiben beim Abschalten von `capsmanRadios` feste Interfaces der eigenen Radios stehen?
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
67. **VIP als Gateway – Rest** (umgesetzt: `asymRouting`, DR3.2, Admin-Guide 10.3; TCP ins Internet auf
    Hardware bestanden 2026-10-31; 2026-11-12 auch für Netze hinter dem Internet-Router, DR3.2.1): **Offen:** Ausfall
    des Internet-Routers – bleiben die internen Wege?; VRRP-Wechsel; Portfreigabe auf einen Host mit Gateway VIP
    (DR3.2.1 auf Hardware bestanden 2026-11-13, [TEST-STATUS.md](TEST-STATUS.md#bestanden)). **Ziel danach:** Transfernetz für den
    Internet-Router (dann VIP für alle, zweiter Anschluss als Backup möglich), der Schalter entfällt.
68. **DNS der Router – Rest** (umgesetzt: DN3.1, Abfrage-Log per Syslog an Graylog, Admin-Guide 11.6;
    Hardware: [TEST-STATUS.md](TEST-STATUS.md#bestanden)): die Resolver-Container eines Standorts nach dem
    Parallelbetrieb abbauen; Namensschema der Standorte für `forward` (später, mit einem Standort-VPN der
    Router); DoH als Option. Selbstbedienung: 69.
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
    *2026-12-09 (Plan 1.0, Nachtschicht):* `tools/branding/build.py` stellt das Paket baufertig zusammen (Stub mit
    Schlüssel und Texten, CAPs-Mode-Skript daraus erzeugt, Login-Seite aus MikroTiks `index2.html` mit Knopf „cfm“,
    Logo, ASCII-Logo, Anleitung je Feld), Tests auch im Browser. Offen: O3 (Manager-Seite), Bau im Branding Maker, Hardware.
    *2026-12-18 (Nutzer, Branch `v0.9.2-dev`):* O3 entschieden und umgesetzt als **A2** (DO1.8.1): eigener User
    `cfm-onb` auf dem Manager mit dem privaten Onboarding-Schlüssel aus dem Vault (`onboard.key`), Stufe 1/2 zuerst
    per SFTP über `cfm-onb`, sonst Aufkleber-Passwort; Labor `e2e-onboard.sh fresh key` 40/40. Offen: Bau im Branding
    Maker (Nutzer, bis 19.12.), Hardware.
80. **DynDNS per Anbieter-API** (`wireguard.rsc` `self.ddns.type="api"`, DR4.4): Schalter und Prüfung sind da, der
    Anbieter (Cloudflare, deSEC, Hetzner …) ist noch offen – bis dahin `dyndns2` (die meisten Anbieter, auch deSEC)
    oder `cloud`. Dazu aus 15 offen: Hardware-Test der Standortkopplung an beiden Standorten (Admin-Guide 10.5),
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
102. **Neue Systeme von außen eintragen – Rest** (umgesetzt 2026-11-26: DN1.3, Admin-Guide 11.8, `e2e.sh` 14p;
    Fragen und Entscheidungen in DECISIONS): Hardware-Test am Primary eines Standorts mit einem PVE-Host
    (`tools/pve/README_de.md`); REST (`/rest/execute`) bisher nur per `/execute` über SSH nachgestellt, nicht über https;
    *umgesetzt 2026-11-30 (DN1.3.1):* Passwort für REST aus dem Vault (`user.cfm-lease`), gelöschte Gäste per Sweep
    entfernen (`del` mit MAC). *Offen:* acme-dns: CNAME beim Anbieter per API anlegen bzw. eigenes Konto je System
    (Änderungen am produktiven acme-dns nur nach Freigabe und Snapshot); *Editor-Hinweis, wenn `cfm-lease` während einer
    Bearbeitung schreibt: umgesetzt 1./2.12. (DT3.1.3, Browser-Test mit Attrappe; am echten Manager offen).*
121. **Wizard: Befunde aus dem ersten Hardware-Test, Weg „Laufender Gerätepark“ – Rest** (2026-12-08/09, erster
    Standort, vier Geräte, Nachfolger von 113). 1.–5. umgesetzt (10.12., Entwurfs-PR; früherer Text in
    [DONE.md](DONE.md#frühere-fassungen)): Manager im Bestand ohne Reset und ohne ersten Apply, Router-Manager ohne
    getaggtes MGMT am Uplink, VLANs der Vorlage zuordnen, MGMT am Namen, erkannte Profile an Kabel-Ports bleiben,
    `portDefault`-Vorschlag, Portnamen zur Auswahl, Uplinks aus LLDP/MNDP, Sammeldatei. **Offen:** am zweiten Durchlauf
    auf Hardware prüfen (Sammeldatei aus der SSH-Schleife, Bootstrap mit `apply="no"` auf einem laufenden Manager).
    6. (Vorbelegung Rolle/Ring) und 7. (SSID-Schlüssel abfragen) erledigt mit PR 5 (Einsteigerpfad).
    Wege NetBox-Script und `netbox-export.py` (W2/W3) noch nicht getestet.
130. **Altes Manifest noch einmal ausliefern** (Review 2026-12-25): Ein Manifest ist mit dem Schlüssel des Geräts
    unterschrieben, sagt aber nicht, dass es das neueste ist. Ohne `sshHostKeys` `pin` könnte jemand im Management-Netz ein
    früher mitgelesenes Manifest samt Dateien noch einmal ausliefern und das Gerät auf einen alten Stand bringen.
    Vorschlag: Der Agent lehnt eine kleinere Version ab als die zuletzt angewendete (`$cfmRollback` vergibt immer eine neue
    Nummer). Gefahr: Nach Verlust von `rings.dat` beginnt der Manager wieder bei v1, dann nähmen die Geräte nichts mehr an.
    Dafür bräuchte es einen Ausweg (`$cfmPush … force=yes`). Mit `pin` als Standard entfällt der Angriff weitgehend.
131. **Privater Host-Key kurz als Datei** (Review 2026-12-25): `$cfmEnroll`, `$cfmRekey` und das Sichern des Host-Keys
    exportieren den privaten Schlüssel eines Geräts für etwa eine Sekunde als Datei (`cfm-hv_…`, `cfm-uk_…`, `cfm-rk_…`).
    Zu klären, ob ein User mit reinem Lesezugriff (`cfmd-<name>`, Gruppe `cfm-dev`) ihn in dieser Zeit per SFTP holen
    kann. Test im Labor vorbereitet, noch nicht gelaufen. Falls ja: Dateiname zufällig, oder die SFTP-User so lange
    sperren.
132. **Gefälschte Absender aus dem Management-Netz** (Review 2026-12-25): Die Adressliste `cfm-mgmt` lässt Pakete nach
    Absenderadresse zu. Ein Gerät in einem anderen VLAN kann eine solche Adresse eintragen. Eine TCP-Verbindung kommt so
    nicht zustande, einzelne UDP-Pakete (SNMP) kämen durch. Abhilfe auf Routern: `rp-filter=loose` bzw. eine Regel, die
    Management-Absender nur am Management-Interface und an `mgmtExtra` annimmt.
133. **Code-Kommentare englisch** (Rest von 108): Doku, Meldungen und Werkzeuge gibt es in beiden Sprachen, die Kommentare im
    Code sind überwiegend deutsch. Das betrifft nur Leute, die mitentwickeln. Entscheiden, ob und wann.
134. **RouterOS 7.25.3** (erschienen 2026-12-07, gefunden 2026-12-25): enthält „improve security measures“ mit drei CVEs,
    dazu Fixe für SSH, Port-Zustände im Switch-Chip nach einem Neustart und die Verzögerung nach falschen Anmeldungen. Labor mit
    7.25.3 grün ([TEST-STATUS.md](TEST-STATUS.md)). Offen: ringweise einspielen. Danach gehen Downgrades nur noch bis
    7.24.4 (DV1.7).
