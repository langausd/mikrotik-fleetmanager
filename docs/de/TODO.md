# TODO – geplante Verbesserungen

## Übersicht offener Punkte (Stand 2026-12-25)

Hier steht nur, was noch offen ist. Erledigtes mit Nummern, Verlauf und behobene Fehler: [DONE.md](DONE.md). Was auf
Hardware noch zu prüfen ist: [TEST-STATUS.md](TEST-STATUS.md#offen-auf-hardware). Neue Punkte bekommen die nächste freie
Nummer (zuletzt vergeben: 138).

**Vor 1.0**

| Nr. | Punkt | Was fehlt |
|---|---|---|
| 123 | Kompaktheit auf hEX und CRS328 | mit 1.0 messen (`$cfmPerf`): Import halb so lang (DG4.8), weniger Flash (DG4.7.1) |
| 134 | RouterOS 7.25.3 | schließt drei Sicherheitslücken, Labor grün: ringweise einspielen |

**Sicherheit**

| Nr. | Punkt | Was fehlt |
|---|---|---|
| 130 | Host-Keys prüfen als Standard | am zweiten Standort bestanden (26.12.); am ersten einschalten, Aufnahme damit prüfen, danach zum Standard machen |
| 25 | WebFig nur per HTTPS | `www` in den Management-Netzen abschalten |
| 14, 16, 65 | Zentrale Anmeldung (RADIUS), WPA-Enterprise, 802.1X am Kabel | Fragen in [RADIUS.md](RADIUS.md) beantworten, dann Umsetzung |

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
| 135 | VRRP: DHCP und WireGuard bleiben selten auf dem dritten Router an | Rennen beim Wechsel, bisher zweimal im Labor; Behebung in 1.0.1 |
| 67 | VIP als Gateway | Ausfall des Internet-Routers prüfen; Ziel: Transfernetz |
| 13 | IPv6 | Hardware; VRRP, feste Adressen, isolierte VLANs |
| 68, 63 | DNS und Zeit | alte Resolver abbauen; OpenBeken-Uhrzeit prüfen |

**Betrieb und Werkzeuge**

| Nr. | Punkt | Was fehlt |
|---|---|---|
| 136 | Backup-Manager ohne neue Geräteschlüssel | Vault-Version bei Aufnahme und `$cfmHostKeySave` hochzählen, für 1.0.1 |
| 137 | Neuaufnahme nach verlorener Konfiguration | leere Hülle der RAM-Disk erkennen, nach `$cfmEnroll` erzwungen anwenden, für 1.0.1 |
| 138 | Grundkonfiguration nach einem Werksreset | Stub des Branding-Pakets startet das Skript aus dem Notfall-Kit |
| 79 | Branding-Paket und Netinstall | Paket bauen, Hardware |
| 49 | RouterOS 7.26 | mit stable: Befundliste abarbeiten |
| 121 | Wizard für laufende Netze | zweiter Durchlauf auf Hardware |
| 55 | NetBox | Übernahme (`netbox-adopt.py`) gegen die echte NetBox |
| 102 | Leases aus Proxmox | Hardware; CNAME beim DNS-Anbieter automatisch anlegen |
| 54 | LibreNMS | Geräte per API anlegen |
| 75, 21 | Kleinere Prüfungen auf Hardware | `$cfmSniff mirror=`, USB-Stick und Dateiliste |
| 18 | Git als Arbeitsort mit Review | nur bei mehreren Admins |
| 22 | Log auf Disk | zurückgestellt, der Syslog-Server deckt das ab |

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
Behobene Fehler: [DONE.md](DONE.md#behobene-fehler).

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

* **hAP be³ Media meldet beim Start einen Fehler im Werks-Skript** (Befund 2026-10-18, 7.24.5):
  `error while running customized default configuration script: no such item (/interface/wifi/get; line 1)`,
  obwohl `/system/default-configuration` kein eigenes Skript hat. Vermutlich sucht das Werks-Skript ein
  WLAN-Interface unter dem Werksnamen (cfm benennt sie um). Ohne erkennbare Folge; Ursache offen.

## Verbesserungsplan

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
25. **WebFig per HTTPS – Rest** (umgesetzt: DS3.6, Admin-Guide 11.9; auf Hardware an beiden Standorten bestanden, zuletzt
    2026-12-23): `www` in den Management-Netzen abschalten (auf Routern bleibt es für die DNS-Selbstbedienung, DN3.2).
    Home Assistant läuft seit 2026-12-26 am zweiten Standort über `api-ssl` (DU2.1.1).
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
    `e2e.sh` 656/663, alle ✘ durch die Downgrade-Sperre (seit 7.25.3, DV1.7, [TEST-STATUS.md](TEST-STATUS.md#läufe-je-routeros-version)).
    Entscheidung 20.12.: nur Labor und Changelog, neue Funktionen erst mit 7.26 stable.
    Befunde aus 7.26rc2, die cfm betreffen (zu tun mit stable):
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
54. **LibreNMS – Rest** (umgesetzt: DU4.3, Admin-Guide 11.5; SNMP und Syslog auf Hardware bestanden,
    [TEST-STATUS.md](TEST-STATUS.md#bestanden)): Geräte per LibreNMS-API aus dem Inventar anlegen (Nutzer: später;
    von Hand geht `lnms device:add --v3` mit den v3-Daten aus den Einstellungen, Admin-Guide 11.5). Ungeprüft:
    was das `wifi`-Paket direkt am CAP per SNMP liefert (der CAPsMAN zeigt keine Clients – Signal/SSID bleiben
    bei `$cfmFind`/cfm-Monitor). Standorte, die nur per WireGuard erreichbar sind: Peer für den
    LibreNMS-Server. Die Netzanbindung (zweite Schnittstelle im MGMT-VLAN, entschieden 2026-10-16) steht in
    [DONE.md](DONE.md#frühere-fassungen).
55. **NetBox – Rest** (umgesetzt: DT2.3 bis DT2.9; Start-Import und Abgleich gegen NetBox 4.6 an beiden Standorten bestanden,
    früherer Text in [DONE.md](DONE.md#frühere-fassungen)): gegen die echte NetBox prüfen: die Übernahme NetBox → Site-Daten
    (`tools/netbox-adopt.py`, auch Bonds, MLAG und WireGuard), das Custom Script *cfm-Ist* als geplanten Job und
    `netbox-import.py --live --adopt-plan --overwrite`.
<!-- -->
58. **Schaltbare SSID – Rest** (umgesetzt: DW4.2, DW4.2.1, DW4.3, Admin-Guide 9.8; auf Hardware bestanden, zuletzt 2026-12-23):
    Bleiben beim Abschalten von `capsmanRadios` feste Interfaces der eigenen Radios stehen?
<!-- -->
62. **Mitschnitt der Wechselvorschläge (802.11v) – nur noch optional** (die Ursache ist seit 2026-11-28 geklärt, siehe 97 in
    [DONE.md](DONE.md#erledigte-punkte)): ein Mitschnitt mit Association Request, um das BTM-Bit mit und ohne den Schalter am
    Handy direkt zu sehen. Weg: am AP `/interface/wifi/cap/set enabled=no`, dann `/interface/wifi/sniffer`, Handy direkt
    daneben, WLAN aus und an; auswerten mit `tools/wlan-btm.py`.
63. **NTP-Umleitung – Rest** (umgesetzt: DN2.2, seit 2026-10-24 an einem Standort): Uhrzeit in der
    Weboberfläche einer OpenBeken-Lampe prüfen.
65. **Fremdgerät im Gäste-VLAN – Rest** (umgesetzt und seit November an einem Standort im Betrieb: WLAN per MAC DW2.6,
    umschaltbarer Port am Dock DP1.4, geschaltet aus Home Assistant oder am Taster): Roaming zwischen zwei APs
    ([TEST-STATUS.md](TEST-STATUS.md#offen-auf-hardware)). Ohne Umschalten am Dock geht es nur mit 802.1X (16,
    [RADIUS.md](RADIUS.md)); warum die einfachen Wege nicht tragen, steht in [DONE.md](DONE.md#frühere-fassungen).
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
102. **Leases von außen – Rest** (umgesetzt: DN1.3, DN1.3.1, DT3.1.3, Admin-Guide 11.8): Hardware-Test am Primary eines Standorts
    mit einem Proxmox-Host (`tools/pve/README_de.md`): Eintragen, Sweep für gelöschte Gäste, REST über https, Hinweis im
    Editor bei Änderung von außen. acme-dns: CNAME beim Anbieter per API anlegen bzw. eigenes Konto je System (Änderungen am
    produktiven acme-dns nur nach Freigabe und Snapshot).
121. **Wizard: Befunde aus dem ersten Hardware-Test, Weg „Laufender Gerätepark“ – Rest** (2026-12-08/09, erster
    Standort, vier Geräte, Nachfolger von 113). 1.–5. umgesetzt (10.12., Entwurfs-PR; früherer Text in
    [DONE.md](DONE.md#frühere-fassungen)): Manager im Bestand ohne Reset und ohne ersten Apply, Router-Manager ohne
    getaggtes MGMT am Uplink, VLANs der Vorlage zuordnen, MGMT am Namen, erkannte Profile an Kabel-Ports bleiben,
    `portDefault`-Vorschlag, Portnamen zur Auswahl, Uplinks aus LLDP/MNDP, Sammeldatei. **Offen:** am zweiten Durchlauf
    auf Hardware prüfen (Sammeldatei aus der SSH-Schleife, Bootstrap mit `apply="no"` auf einem laufenden Manager).
    6. (Vorbelegung Rolle/Ring) und 7. (SSID-Schlüssel abfragen) erledigt mit PR 5 (Einsteigerpfad).
    Wege NetBox-Script und `netbox-export.py` (W2/W3) noch nicht getestet.
130. **Host-Keys prüfen als Standard** (DS1.5.1, DS1.5.2, Entscheidung 2026-12-25): `"sshHostKeys"="pin"` verhindert auch, dass
    jemand ein altes Manifest noch einmal ausliefert. Nach dem Update auf 1.0 zuerst am zweiten Standort einschalten,
    Ablauf in [TEST-STATUS.md](TEST-STATUS.md), dann am ersten. Läuft es dort, in einem späteren Release Standard, ein
    Release vorher mit Warnung (DG1.6).
134. **RouterOS 7.25.3** (erschienen 2026-12-07, gefunden 2026-12-25): enthält „improve security measures“ mit drei CVEs,
    dazu Fixe für SSH, Port-Zustände im Switch-Chip nach einem Neustart und die Verzögerung nach falschen Anmeldungen. Labor mit
    7.25.3 grün ([TEST-STATUS.md](TEST-STATUS.md)). Offen: ringweise einspielen. Danach gehen Downgrades nur noch bis
    7.24.4 (DV1.7).
135. **VRRP: Nach einem Wechsel bleiben DHCP und WireGuard selten auf einem Backup an** (Rest von 110, DR1.5.1; Labor 2026-12-25,
    `e2e-vrrp.sh` Schritt 6, 7.25.2): r1 fällt aus, cm1 (dritter Router) wird Master und in derselben Sekunde wieder Backup.
    `on-master` fand `running` nach 5 s trotzdem wahr und schaltete `dhcp20`, `wg-admin` und den Standort-Tunnel ein, die
    Wiederholung von `on-backup` nach 7 s schaltete nicht ab. So blieb es bis zum nächsten echten Wechsel, eine
    Anfrage durch den Tunnel scheiterte. *Nachstellen gelang nicht:* 90 Wechsel mit r1 aus/an (in 40 davon 2600 Proben, nie
    `running` und `backup` zugleich wahr) und 25-mal cm1 für 1,6 s eingefroren. Aufgetreten nur bei stark ausgelastetem Testrechner. Wege: `on-master`
    und `on-backup` zusätzlich nach `backup` fragen; oder ein Minuten-Takt auf Routern mit VRRP, der auf einem Backup abschaltet.
    *Entscheidung 2026-12-26 (Nutzer):* in 1.0 als bekannter Fehler, Behebung in 1.0.1 (Branch `v1.0.1-dev`).
136. **Backup-Manager bekommt neue Vault-Einträge nicht von selbst** (Hardware 2026-12-26, seit es den Backup-Manager gibt):
    `$cfmEnroll` (`mac.<SN>`), die Registrierung mit Passwort (`init.<SN>`) und `$cfmHostKeySave` (`hostkey.<name>`) schreiben in
    den Vault, zählen aber `ver` in `meta/vault.dat` nicht hoch. `$cfmSecretSync` und das Vault-Backup sehen deshalb nichts
    Neues, bis sich irgendein Secret ändert. An einem Standort fehlte so ein im Dezember aufgenommenes Gerät auf dem
    Backup-Manager; aufgefallen, weil er mit `sshHostKeys` `pin` dessen Host-Key nicht eintrug. Nach `$cfmPromoteManager` könnte
    er für dieses Gerät keine Manifeste signieren. Abhilfe bis dahin: `$cfmSecretPush host=<backup>` und `$cfmVaultBackup`.
137. **Ein Gerät, das seine Konfiguration verloren hat, bleibt nach `$cfmEnroll` ohne Konfiguration** (Labor 2026-12-26,
    `e2e.sh` Schritt 20, seit 1.0.0-rc1): Zwei Ursachen, beide nur, wenn die Dateien auf dem Gerät überlebt haben. (a) Auf
    Geräten ohne `flash/` bleibt der Einhängepunkt der RAM-Disk `cfm-ram` als leere Hülle stehen
    ([ROUTEROS-QUIRKS.md](ROUTEROS-QUIRKS.md)). `$cfmRamD` prüft nur den Typ der Datei und hält sie für die Disk, jeder Abruf des
    Manifests scheitert, bis das Gerät neu startet. Die Aufnahme über das Onboarding-VLAN ist nicht betroffen, sie startet
    das Gerät zweimal neu. Fix: auch den Eintrag in `/disk` prüfen. (b) `state.json` nennt die alte Version als angewendet, der
    erste Lauf ändert deshalb nichts. Fix: `$cfmEnroll` startet den Agenten mit `force`. Bis dahin: Skript aus dem
    Notfall-Kit (legt die Disk neu an), danach `$cfmPush host=<n> force=yes`.
138. **Grundkonfiguration nach einem Werksreset** (Nutzer 2026-12-26, DM3.5): Der Stub des Branding-Pakets (79) soll
    `cfm/rescue.rsc` starten, wenn die Datei auf dem Gerät liegt, sonst wie geplant ins Onboarding gehen
    ([NETINSTALL.md](NETINSTALL.md) O9). Zu klären: Wer ein Gerät absichtlich zurücksetzt, um es woanders einzusetzen, will
    die alte Konfiguration nicht wiederhaben. Bei dem Ausfall am 2026-12-26 hat RouterOS keine Default-Konfiguration
    geladen, der Stub wäre dort also nicht gelaufen. Er ersetzt das Notfall-Kit nicht.
