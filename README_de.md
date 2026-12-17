# mikrotik-fleetmanager – Config-Management für MikroTik-Flotten (RouterOS 7)

*[English](README.md)*

> **Neu hier?** Die [Kurzanleitung](docs/de/QUICKSTART.md) bringt dich in etwa einer Stunde von null zur ersten verwalteten Flotte.
> Was brauchst du von so einem Werkzeug? [Kurzer Fragebogen](docs/de/SURVEY.md) (5 Minuten).

*`mikrotik-fleetmanager` ist das Gesamtprojekt: **cfm** („config manager“), das Config-Management auf den MikroTiks
selbst, dazu Werkzeuge und Schnittstellen (`tools/`: Editor, NetBox, Home Assistant, Zertifikate, CHR-Labor).
`cfm:<key>` an einem Objekt heißt „config-managed“.*

Minimalistisches, **auf MikroTiks selbst gehostetes** Config-Management für 5–20 Geräte.
Ein Template-Satz (Rollen) wird auf allen Geräten aktuell gehalten. Gerätespezifika und
lokale Ausnahmen bleiben möglich. Kein Ansible, kein Container, keine externe Abhängigkeit.

* **Source of Truth ist der Config-Manager** (ein MikroTik, z.B. RB5009/hAP ax³, oder ein CHR in
  einer VM). Editiert wird dort in `cfm/work/`. `$cfmRelease` friert eine Version ein.
* **Pull + Push-Trigger:** Jedes Gerät holt per SFTP (Geräte-Key, kein Passwort) sein Manifest und
  bei Bedarf die Dateien. Der Manager stößt per `ssh-exec` sofort an.
* **Reconciler statt Befehlslisten:** Verwaltete Objekte tragen `comment="cfm:<key>"`. Was nicht mehr
  in den Daten steht, wird entfernt (VLAN löschen = Zeile löschen). Von Hand angelegte Objekte bleiben
  unangetastet und lassen sich per Audit anzeigen, als `cfm-override` markieren oder entfernen.
* **Sicherheitsnetz:** Rollout in Canary-Ringen 0 → 1 → 2. Vor jedem Apply wird ein Backup gezogen,
  ein Watchdog rollt zurück, wenn der Manager danach nicht mehr erreichbar ist. Fehlerhafte Versionen
  werden pro Gerät als `bad` gemerkt.
* **Secrets verlassen den Manager nie als Datei:** Der Vault liegt als deaktivierte `/ppp secret`
  (im Export ausgeblendet, im verschlüsselten Backup enthalten). Verteilt wird per SSH direkt in die
  Geräte-Config.
* **Rückkanal:** Der Manager holt von jedem Gerät Status (JSON) und aktive Config (`/export`, ohne
  Secrets) nach `state/<name>/`. Geräte haben am Manager nur Lesezugriff. Ein Hook stößt eine
  externe Git-Sicherung an.
* **Benachrichtigungen:** Zustandswechsel (Apply-Fehler, stumme Geräte, APs ohne CAPsMAN,
  gescheiterte Updates und Onboardings, von BPDU-Guard gesperrte Ports, CHR-Lizenz, TLS-Zertifikate kurz vor dem
  Ablauf) gehen per HTTP-POST an einen Webhook, z.B. von Home Assistant (`notify` in `global.rsc`, DU4.1); den Zustand aller Geräte liest Home Assistant
  zusätzlich per API (DU4.5).
* **WLAN:** Ein Gerät mit der Rolle `capsman` (ohne sie der Primary-Manager) ist wifi-CAPsMAN für
  alle SSIDs (lokales Forwarding mit VLAN, WPA2/WPA3, 802.11r/k/v, 6 GHz, Wi-Fi 7 je AP und Band, MLO je SSID). Fällt
  er aus, senden die APs mit einer lokalen Kopie der Haupt-SSID weiter, weitere SSIDs auf Wunsch ebenso.
* **Betrieb:** `$cfmFind` findet ein Gerät live nach MAC, IP, Name, Port, AP, SSID oder Signal (DU1.4).
  Im Browser startet ein Lesezeichen „cfm“ in WebFig den cfm-Editor (Site-Daten bearbeiten, Release, Promote,
  Status, WLAN-Schild mit QR-Code als A4-PDF)
  und den cfm-Monitor (WLAN-Clients und Roaming, Gerätesuche), auf Routern cfm-DNS (Clients sehen gesperrte
  Domains und schalten sie befristet frei, DN3.2); den Code lädt es vom Gerät (DT3.2).
* **Zertifikate:** Jedes Gerät bekommt für WebFig und API ein Zertifikat einer öffentlichen CA (z.B. Let's Encrypt);
  den Schlüssel erzeugt es selbst, signiert wird außerhalb von RouterOS (`tools/cert-signer/`, DS3.6).
* **NetBox:** Geräte, Kabel, Ports, VLANs und Adressen in NetBox planen und mit cfm und den Geräten abgleichen
  (`tools/netbox-compare.py`, DT2.3), einmaliger Start-Import, Ist-Felder als Job, Plan als Vorschlag für die
  Site-Daten (DT2.4–DT2.8); NetBox schreibt nichts direkt in cfm.
* **Leases von außen:** Neue Container, VMs oder Geräte bekommen ihre feste Lease samt DNS-Namen per SSH oder REST,
  z.B. automatisch aus Proxmox (`tools/cfm-lease.sh`, `tools/pve/`, DN1.3).

* **Zwei Sprachen:** Meldungen, Hilfe und Web-Oberflächen deutsch oder englisch, ein Release-Archiv je Sprache;
  jede Meldung trägt eine ID `cfm-XXXnnn`, gleich in beiden Sprachen (Katalog
  [docs/de/messages.md](docs/de/messages.md), DG1.7.2).

Alle Design-Entscheidungen samt verworfener Alternativen stehen in [docs/de/DECISIONS.md](docs/de/DECISIONS.md).
**Für den Einsatz in der eigenen Flotte:** [docs/de/admin-guide.md](docs/de/admin-guide.md) (Planung,
Inbetriebnahme, tägliche Arbeit, Notfälle, eigene Templates, Befehlsreferenz).

## Architektur

```text
                 ┌───────────────────────── cm1 (Primary-Manager) ───────────────────────┐
  Admin ──SSH──▶ │ cfm/work/  ──$cfmRelease──▶ archive/v<N>/  +  live/m/<serial>.mf (MAC)│
                 │ meta/ (Inventar, Ringe, Keys)   state/<gerät>/ (Status, Export, Audit)│
                 │ Vault = /ppp secret cfm:*   Scheduler cfm-mgr-tick (Promote, Secrets) │
                 └───────▲──────────────┬──────────────────────┬─────────────┬───────────┘
         SFTP pull (Key) │   ssh-exec   │ Push-Trigger/Secrets │ Mirror      │ ssh-exec Hook
                         │              ▼                      ▼             ▼
     ┌──────────┐  ┌──────────┐  ┌──────────┐        ┌──────────────┐  ┌────────────┐
     │ rtr1     │  │ sw1      │  │ ap1..n   │  ...   │ cm2 (Backup) │  │ Git-Host   │
     │ router   │  │ switch   │  │ ap (CAP) │        │ read-only,   │  │ cfm-git-   │
     │ cfm-agent│  │ cfm-agent│  │ cfm-agent│        │ Spiegel      │  │ sync       │
     └──────────┘  └──────────┘  └──────────┘        └──────────────┘  └────────────┘
```

Ablauf pro Gerät (`cfm-agent`, beim Boot, alle 15 min, per Push):
Manifest holen (Fallback cm1 → cm2) → MAC prüfen → neue/geänderte Dateien laden, SHA-512 prüfen → `backup save`
→ Watchdog scharf → `lib` + Daten + Hostfile + Rollen importieren → verwaiste Objekte entfernen
→ Erreichbarkeit bestätigen → Status/Export nach `cfm/out/` (der Manager holt sie in seinem Tick ab, `mgrTick`, Standard 10 min).

## Verzeichnisse

| Pfad (Projekt) | Zweck |
|---|---|
| `cfm/work/global.rsc` | globale Parameter, Zonen-Policy, Admin-User, Hook |
| `cfm/work/vlans.rsc` | VLAN-Tabelle (Zone, Subnetz, Gateway, DHCP) |
| `cfm/work/profiles.rsc` | Port-Profile (`trunk`, `trunk-ap`, `access:<vid>`, `vport:<vid>`, …) |
| `cfm/work/wifi.rsc` | SSIDs, Security-Defaults, Kanal-Pools, AP-Pinning, andere Funknetze im 2,4-GHz-Band |
| `cfm/work/wireguard.rsc` | optional: WireGuard-Fernzugang für Admins (Subnetz, Peers), nur mit Rolle `router` |
| `cfm/work/leases.rsc` | feste DHCP-Leases je VLAN (MAC, Host-Anteil, Name = DNS-Name), nur mit Rolle `router` |
| `cfm/work/mlag.rsc` | MLAG-Paare: zwei Switches, Peer-Ports, doppelt angebundene Geräte (DP2.2) |
| `cfm/work/dns.rsc` | optional: DNS der Router – Upstream, Adlisten, Ausnahmen, Weiterleitung je Domain, Abfrage-Log (DN3.1), Selbstbedienung für Clients (DN3.2) |
| `cfm/work/authorized_keys.<user>` | optional: persönliche Admin-SSH-Keys je User (OpenSSH-Format), siehe Sicherheitsmodell |
| `cfm/work/roles/*.rsc` | Rollen `base`, `switch`, `ap`, `capsman`, `router`, `manager`, `manager-backup` |
| `cfm/work/hosts/<name>.rsc` | Gerätespezifika (+ optional `<name>.post.rsc`) |
| `cfm/work/lib/` | Reconciler (`lib.rsc`, WLAN-Teil `lib-wifi.rsc`), Feature-Module `<rolle>.<feature>.rsc` (nur bei Nutzung geladen, DG4.6), Agent, Manager-Funktionen (Module `mgr-*.rsc`, Manifest-Regeln je Version `mgr-mf.rsc`), Bootstrap-Rumpf, Onboarding-Stufen (`onboard-probe.rsc`, `onboard-go.rsc`) |
| `cfm/i18n/<sprache>.tsv` | Meldungstexte je Sprache; der Code enthält nur IDs, `tools/upload-seed.sh` und `tools/release-build.py` setzen die Texte ein (DG1.7.2) |
| `cfm/meta/inventory.rsc` | Name → Seriennummer, Rolle(n), Ring, MGMT-IP |
| `site/` (privat, von Git ignoriert) | eigene Standortdaten als Overlay für `tools/upload-seed.sh --overlay site` |
| `bootstrap/bootstrap-manager.rsc` | Ersteinrichtung des Primary-Managers |
| `tools/upload-seed.sh` | Vorlage auf den Manager laden: beim ersten Mal alles, danach nur Framework-Code (`--site` auch die Site-Daten, DT2.2); Feature-Module nur, wenn die Site sie nutzt (`tools/feature-module.py`, DG4.6) |
| `tools/release-build.py`, `tools/i18n.py` | Release-Archive je Sprache; Meldungstexte, Prüfung und Katalog (DG1.7.2) |
| `tools/pull-site.sh` | Site-Daten und Inventar vom Manager ins Overlay holen (Sicherung, DT2.2) |
| `tools/editor/` | Lesezeichen „cfm“ für WebFig (REST-API, lädt den Code vom Gerät, DT3.2): cfm-Editor – Site-Daten im Browser bearbeiten, prüfen, Probelauf, Release, Promote, Status (DT3.1, DT3.1.2), WLAN-Schild drucken (DT3.4.1, QR-Encoder `cfm-qr.js`), Kanäle und WLAN-Scan mit „Vorschlag übernehmen“ (DT3.5, `cfm-radios.js`); cfm-Monitor – Clients je AP live und Roaming als Zeitleiste (DU2.2), Gerätesuche (DU1.4); cfm-DNS – gesperrte Domains sehen und befristet freischalten (DN3.2); `build.py` erzeugt `install.html` und `cfm/work/web/` |
| `tools/new-site.py` | lokale Site (Overlay) aus den Beispieldaten anlegen, mit `STAND.md` (Stand, Logbuch, nächste Schritte) und ausgefülltem Bootstrap |
| `tools/rsc-check.py` | RouterOS-Fallen in `.rsc`-Dateien statisch finden; Pre-Commit-Hook `tools/git-hooks/`, GitHub Action `rsc-check` |
| `tools/wg-client-setup.sh` | WireGuard-Verbindung zum Router per NetworkManager (`nmcli`) anlegen |
| `tools/pcap-targets.py` | Internet-Ziele eines Geräts aus einem Mitschnitt (pcap/pcapng), Vorschlag für eine `allow`-Liste |
| `tools/wifi-sign.py` | WLAN-Schild als A4-PDF mit QR-Code, SSID und Passphrase |
| `tools/wlan-btm.py` | WLAN-Mitschnitt auswerten: meldet ein Client 802.11v/k/r, bekommt er Wechselvorschläge (DW2.5) |
| `tools/netbox-compare.py` | Planung in NetBox mit cfm (Soll) und den Geräten (Ist) abgleichen (DT2.3) |
| `tools/netbox-import.py` | Einmaliger Start-Import cfm → NetBox (DT2.3), Ist-Felder nachziehen (`--live`, DT2.4) |
| `tools/netbox-adopt.py` | Plan aus NetBox als Vorschlag (Diff) für die Site-Daten (DT2.5) |
| `tools/netbox/` | NetBox Custom Scripts „cfm-Abgleich“ und „cfm-Ist“ (aus NetBox heraus, DT2.3, DT2.8) |
| `tools/cfm-lease.sh` | feste Lease von außen eintragen (SSH oder REST, DN1.3) |
| `tools/pve/` | Proxmox-Gäste mit Tag `cfm` automatisch als Lease (Timer, Hook der Community Scripts) |
| `tools/lower-names.sh` | einmal je Standort: Dateinamen der Geräte auf dem Manager klein schreiben (DM1.3.1) |
| `tools/home-assistant/` | Gast-SSID und umschaltbaren Port aus Home Assistant schalten, Zustand aller Geräte als Sensor ([Anleitung](docs/de/home-assistant.md)) |
| `tools/cert-signer/` | Signer für die Gerätezertifikate: CSRs vom Manager lesen, per certbot und acme-dns signieren (DS3.6) |
| `tools/upgrade-mirror.py` | befristeter Spiegel für das eingebaute RouterOS-Update (Geräte ohne Internet, `$cfmUpgrade … via=mirror`) |
| `tools/git-host/cfm-git-sync` | externe Git-Sicherung (Forced Command auf einem Linux-Host) |
| `tools/chr-lab/` | Testlabor mit RouterOS-CHR in QEMU: `lab.sh`, Gesamttest `e2e.sh`, Onboarding-Test `e2e-onboard.sh`, Router-Probe mit drei VRRP-Routern und Standortkopplung `e2e-vrrp.sh`, LACP/MLAG und isolierte VLANs `e2e-mlag.sh`, Lab-Overlays `seed/`, `seed-vrrp/`, `seed-mlag*/`, Empfänger für Meldungen `notify-sink.py`, dyndns2-Attrappe `fake-ddns.py` |
| `tools/branding/` | Prototyp für ein Branding-Paket (DO1.8, DT3.3): cfm-Stub als Default-Config (Reset-fest ins Onboarding), CAPs-Mode-Skript, cfm-Start auf der WebFig-Login-Seite; Plan für die Netinstall-Station in [docs/de/NETINSTALL.md](docs/de/NETINSTALL.md) |

Anleitung zu jedem Werkzeug: [tools/README_de.md](tools/README_de.md), zum Testlabor: [tools/chr-lab/README_de.md](tools/chr-lab/README_de.md).

Auf dem Manager (`cfm/` bzw. `flash/cfm/`): `work/`, `meta/`, `archive/v<N>/`, `live/m/`, `state/<name>/`, `vault/`.

## Rollen

| Rolle | Inhalt |
|---|---|
| `base` (immer) | Identity, Bridge + VLAN-Filtering, Port-Profile, Bridge-VLAN-Tabelle, MGMT-VLAN/IP/Route, IP-Services nur aus MGMT, SSH-Härtung, Zeitzone/NTP/Syslog, SNMPv3 für LibreNMS (`snmp`, DU4.3), RAM-Log ohne `system,info` (DU3.2), Admin-User und optional deren SSH-Keys (`authorized_keys.<user>`), Firmware-Aktivierung, Bonds (`bonds` im Hostfile) und MLAG (`mlag.rsc`), Filter isolierter VLANs, Zertifikat für `www-ssl`/`api-ssl` (`tls`, DS3.6), Agent |
| `switch` | IGMP-Snooping, DHCP-Snooping (Trunks = trusted). Bewusst schlank. |
| `ap` | CAP des wifi-CAPsMAN (Name und Adresse aus dem Manifest), lokaler Fallback der Haupt-SSID je Radio (`capsman-or-local`), weitere SSIDs mit `fallback="yes"` |
| `capsman` | wifi-CAPsMAN aus `wifi.rsc` (Security, Datapath, Steering je Band, Mindestsignal, Trennschwelle je Band, Kanäle, Provisioning, PPSK, Wi-Fi 7 je AP und Band, MLO je SSID); genau ein Gerät, eigene Radios optional (`capsmanRadios`); schaltbare SSIDs (`switch`, Skripte z.B. für Home Assistant, Auto-Aus; feste Interfaces, die übrigen SSIDs senden beim Schalten weiter); Skripte `cfm-reprov`/`cfm-reprov-alle` zum Neuprovisionieren |
| `router` | VLAN-Interfaces, Adressen (VRRP optional: `.250+routerId`, VIP `.gw`), IPv6 je VLAN (Präfix fest oder per DHCPv6-PD, ULA, SLAAC, Firewall nach Zonen, DR5.1), DHCP (bei VRRP nur Master) mit festen Leases aus `leases.rsc`, Zonen-Listen, Firewall-Block mit Hook-Chains `local-input`/`local-forward`, NAT je Policy-Ziel, Freigabelisten, DNS mit Namen `<name>.<domain>` für Leases und alle aufgenommenen Geräte, optional Upstream/Adlisten/Ausnahmen/Weiterleitungen/Abfrage-Log aus `dns.rsc` (DN3.1) und DNS-Selbstbedienung für Clients (DN3.2), NTP-Server, WireGuard-Fernzugang (optional) |
| `manager` | Manager-Funktionen, SFTP-Gruppe, DHCP im Onboarding-VLAN, mit `tls` der User `cfm-cert` für den Zertifikat-Signer (nur lesend), mit `netbox` der User `cfm-netbox`, mit `lease` der User `cfm-lease`; Flottenzustand für Home Assistant (`cfm-fleet`); CAPsMAN nur, solange kein Gerät die Rolle `capsman` hat; Manager-Tick alle `mgrTick`, Onboarding jede Minute |
| `manager-backup` | wie `manager`, ohne CAPsMAN, spiegelt den Primary, read-only; Geräte ziehen erst nach `$cfmPromoteManager` von hier (SFTP-User bis dahin gesperrt) |

Rollen sind kombinierbar (`"switch,manager"`, `"router,manager"`, `"switch,capsman"`).

## Schnellstart

Der einfachste Weg mit dem Konfigurations-Wizard steht in der [Kurzanleitung](docs/de/QUICKSTART.md); hier der Weg ohne Wizard.

1. **Eigene Daten anlegen:** `tools/new-site.py site --lang de --name cm1 --user <admin> --mgmt-extra <admin-pc>/32`
   legt das private Overlay `site/` an (von Git ignoriert, gleiche Struktur wie `cfm/work` plus
   `meta/`), samt `STAND.md` (was zu prüfen ist, danach Logbuch der Site) und ausgefülltem
   `bootstrap-manager.rsc`. Die Beispieldaten sind ein
   fiktives Netz (VLAN 10/20/30/40, 101–119, SSIDs Demo, Demo-Gast, Demo-Event, Demo-IoT). Anpassen:
   `global.rsc` (Manager-IPs, MGMT-VLAN, User, Domain – Standard `internal`), `vlans.rsc`, `wifi.rsc`,
   `hosts/`, `meta/inventory.rsc`, optional `wireguard.rsc`, `leases.rsc`, `mlag.rsc`, `dns.rsc` und `authorized_keys.<user>`.
2. **Primary-Manager:** `tools/upload-seed.sh admin@<cm1> --overlay site --seed-inventory --bootstrap`
   (das Inventar nur beim ersten Mal; `--bootstrap` nimmt `site/bootstrap-manager.rsc` mit ins
   Wurzelverzeichnis), dann auf dem Gerät `/import bootstrap-manager.rsc`.
   Das Gerät setzt sich dabei zuerst auf eine leere Config zurück (`clean`), erzeugt danach Release v1
   und enrollt cm1 selbst.
3. **Secrets:**
   `$cfmSecret key=user.netadmin value=…`, `$cfmSecret key=psk.main value=…` (je SSID-Key), `$cfmSecret key=vaultpw value=…`
4. **Weitere Geräte:** `$cfmBootstrap` erzeugt `cfm/cfm-bootstrap.rsc`. Datei aufs neue Gerät
   (Winbox → Files), IP/Uplink oben anpassen, `/import cfm-bootstrap.rsc`. Dann am Manager:
   `$cfmEnroll name=sw1 ip=192.168.10.21 role=switch ring=1`.
5. **Backup-Manager:** wie ein Gerät, mit `role=switch,manager-backup` enrollen.
6. **Git-Sicherung (optional):** siehe Kopf von `tools/git-host/cfm-git-sync` ([tools/README_de.md](tools/README_de.md#git-hostcfm-git-sync)), dann `hook` in `global.rsc` setzen.

## Tägliche Arbeit (im Terminal des Managers, nach `/system script run cfm-mgr`)

| Aufgabe | Vorgehen |
|---|---|
| VLAN hinzufügen/ändern/löschen | `cfm/work/vlans.rsc` editieren → `$cfmRelease msg="VLAN 180"` |
| Vorher sehen, was sich ändert | `$cfmDiff`: geänderte Dateien, betroffene Geräte und Zeilen (letztes Release → `work/`); `$cfmPlan host=sw1`: Probelauf gegen `work/`, das Gerät ändert nichts |
| Effektive Konfiguration eines Geräts | `$cfmShow host=sw1` (Daten: Rollen, Ports mit Profil, VLANs, WLAN, Leases); `objects=yes`: alle Soll-Objekte vom Gerät |
| Feste Adresse + DNS-Name für ein Gerät | `leases.rsc` → `$cfmRelease` (wirkt auf Routern) |
| Uplink aus zwei Kabeln (LACP), redundant über zwei Switches (MLAG) | Hostfile `bonds` bzw. `mlag.rsc` → `$cfmRelease … all=yes` |
| Zeit für IoT-Geräte mit fest eingebautem NTP-Server | `"ntp"="redirect"` am VLAN → `$cfmRelease` (DN2.2) |
| Werbung/Tracker blocken, Ausnahmen, Namen eines anderen Standorts | `dns.rsc` (`adlists`, `allow`, `forward`) → `$cfmRelease` (DN3.1) |
| Syslog zentral (Graylog), DNS-Log mit kurzer Aufbewahrung, Meldungen je Gerät in LibreNMS | `global.rsc` `syslog`, `dns.rsc` `log.syslog` → `$cfmRelease`; Graylog/LibreNMS einrichten (Admin-Guide 8.15) |
| Clients schalten gesperrte Domains selbst befristet frei | `dns.rsc` `self` → `$cfmRelease`, `$cfmSecret key=user.dns`; Lesezeichen „cfm“ → cfm-DNS (Admin-Guide 8.14, DN3.2) |
| Bandbreite eines Netzes begrenzen (z.B. Gast-WLAN) | `"limit"="50M/10M"`, optional `"limitClient"` je Client, am VLAN → `$cfmRelease` (DR2.7) |
| IoT-Geräte voneinander trennen, auch über mehrere APs | `"isolate"="yes"` am VLAN (Ausnahmen `isolateAllow`) → `$cfmRelease` |
| Cloud eines IoT-Geräts freigeben, nur für dieses Gerät | `global.rsc` `allow` mit `"*.hersteller-cloud.com:tcp/443"` (DNS-gefüllte Adressliste, DR2.8), `leases.rsc` `"allow"={"*liste"}` an der Lease (DR2.9) → `$cfmRelease`; Liste per Mitschnitt: Admin-Guide 8.18 |
| Zweiten Standort koppeln (Netze, Namen) | `wireguard.rsc` `sites` (Zone je Standort), `policy` → `$cfmRelease`; öffentlicher Name per `self.ddns` (DynDNS, `$cfmSecret key=ddns.auth`); Reihenfolge Admin-Guide 8.17 (DR4.3, DR4.4) |
| Daten prüfen | `$cfmCheck` (gibt Warnungen, Fehler und Zusammenfassung aus; läuft bei jedem `$cfmRelease`, Fehler stoppen das Release, `force=yes` übergeht sie) |
| Schild fürs Gäste-WLAN | cfm-Editor → „WLAN-Schild“ (Passphrase aus dem Vault, Druckdialog → PDF) oder `tools/wifi-sign.py` |
| SSID/PSK ändern | `wifi.rsc` → `$cfmRelease`; PSK: `$cfmSecret key=psk.<ssid> value=…` |
| SSH-Key einer Person | Zeile in `authorized_keys.<user>` ergänzen/löschen → `$cfmRelease` (alle entziehen: Datei leeren) |
| Status der Flotte | `$cfmStatus` (`bad vN` = gescheiterte Version, solange sie aktuell ist; veraltete Stände holt er vorher selbst ab) |
| Ring vorziehen | `$cfmPromote` (bzw. automatisch nach `ringSoak`) |
| Zurück auf alten Stand | `$cfmRollback ver=12 all=yes` |
| Sofort anwenden | `$cfmPush` / `$cfmPush host=sw1 force=yes` |
| Rückmeldungen sofort abholen | `$cfmCollect host=sw1` (sonst automatisch im Manager-Tick) |
| Manager-Schlüssel neu verteilen | `$cfmTrust` (läuft beim Enroll automatisch) |
| Hand-Objekte finden | `$cfmAudit host=sw1` → `$cfmAudit host=sw1 op=mark sel=A2` / `op=purge sel=A5` |
| Gerät tauschen | Ersatz bootstrappen → `$cfmEnroll name=sw1 ip=…` (neue Seriennummer wird übernommen) |
| Manager-Ausfall | Geräte ziehen automatisch von cm2. Dauerhaft: `$cfmPromoteManager` auf cm2 |
| RouterOS aktualisieren | `$cfmUpgrade ver=7.25 ring=0` (sofort) bzw. `host=sw1 at="2026-10-01 02:00"` (einmaliges Wartungsfenster). Der Manager lädt vorher alle Pakete und prüft den Platz der Geräte; ältere Zielversion = Downgrade. Probe: `check=yes`, Übersicht: `$cfmUpgrade`, zurückziehen: `cancel=yes`. Geräte mit 16 MB Flash: `via=internet` bzw. `via=mirror mirror=<IP>` (eingebautes Update, Spiegel `tools/upgrade-mirror.py`) |
| Geräteschlüssel erneuern | `$cfmRekey host=sw1` bzw. `all=yes` |
| Archiv verkleinern | automatisch nach jedem Release (`archiveKeep`), von Hand `$cfmArchivePrune keep=5` |
| Verkabelung prüfen, Netzplan | `$cfmLinks` (Soll einfrieren: `accept=yes`; Graphviz/CSV: `export=yes`) → `cfm/state/topology.md` |
| Zweite Passphrase mit eigenem VLAN (PPSK) | `wifi.rsc` → `ppsk`, Release, dann `$cfmSecret key=ppsk.<ssid>.<name> value=…` |
| WLAN-Kanäle der APs | `$cfmChannels` (live vom CAPsMAN, mit `*` markiert; auch die eigenen Radios des CAPsMAN; Warnung bei gleichem Kanal an einem Switch) |
| Gerät finden (MAC, IP, Name, Port, AP/SSID) | `$cfmFind <text>`, Filter `host=` `port=` `ap=` `ssid=` `vlan=` `signal=-75`; im Browser: cfm-Monitor in WebFig des Managers, Reiter Suche (Admin-Guide 8.11) |
| Clients je AP, Roaming nachvollziehen | Lesezeichen „cfm-Monitor“ in WebFig des CAPsMAN, Reiter WLAN (`tools/editor/install.html`, Admin-Guide 8.10) |
| Gast-WLAN nur bei Bedarf | `"switch"="off"` an der SSID → Release; am CAPsMAN `cfm-ssid-guest-on`/`-off` (z.B. aus Home Assistant über die API, [Anleitung](docs/de/home-assistant.md)), Auto-Aus mit `autoOff` |
| Gerät mitschneiden (z.B. für eine `allow`-Liste) | `$cfmSniff host=<router> lease=<name> duration=12h` → Datei unter `cfm/sniff/`, auswerten mit `tools/pcap-targets.py` (DU2.3) |
| Zertifikate der Geräte | `tls` in `global.rsc` und Signer (Admin-Guide 8.20); Stand je Gerät: `$cfmTlsStatus` |
| Planung in NetBox abgleichen | `tools/netbox-compare.py --netbox … --site … --manager …` oder Custom Script „cfm-Abgleich“ in NetBox (Admin-Guide 8.21) |
| Feste Lease von außen (Container, VM) | `$cfmLease add name=<n> vlan=<vid>` am Manager, von außen `tools/cfm-lease.sh` bzw. aus Proxmox `tools/pve/` (Admin-Guide 8.22) |
| Alle APs neu provisionieren (z.B. nach MLO an/aus) | am CAPsMAN `/system/script/run cfm-reprov-alle` (je AP ~3 s Unterbrechung, nacheinander; DW4.3.1) |
| Kanalplan per Scan | `$cfmWifiScan` (der CAPsMAN scannt über jeden AP und seine eigenen Radios nacheinander, Pin-Vorschlag für 2,4 GHz nach einem Kostenmodell, Admin-Guide 8.7, für 5/6 GHz Kanal und Breite je AP als Plan „wide“ und „robust“, DW3.9; Zigbee, Thread, Milight und Bluetooth aus `wifi.rsc` → `others` zählen mit, DW3.5); `host=<ap>` misst nur einen AP neu |

## Automatisches Onboarding (Push in die Werks-Config)

1. **Registrieren** (einmal pro Gerät, Seriennummer und Passwort vom Aufkleber), dazu
   `cfm/work/hosts/ap3.rsc` anlegen und `$cfmRelease`:
   `$cfmRegister name=ap3 serial=HG1234567 role=ap ring=1 ip=192.168.10.33 pw="<Aufkleber-Passwort>"`
2. **Port am Zielort freischalten:** `$cfmOnboard sw=sw1 port=ether5` (optional `name=ap3`).
   Der Port bekommt vorübergehend das Onboarding-VLAN 88 untagged, die normalen VLANs bleiben tagged.
   Hängt der Port an einem Switch, den cfm (noch) nicht verwaltet: `$cfmOnboard manual=yes name=ap3`
   und den Port selbst umschalten.
3. **Gerät im Werkszustand** (oder nach einem Reset) dort einstecken bzw. einschalten.

Danach läuft alles im Onboarding-Tick (jede Minute):
Probe per `*.auto.rsc` mit dem Aufkleber-Passwort → Seriennummer prüfen → RouterOS-Update aus dem
Internet (das Onboarding-VLAN erreicht nur die MikroTik-Update-Server) → gerätespezifischer Bootstrap
per `reset-configuration no-defaults run-after-reset` → `$cfmEnroll` → erster Apply → der Port fällt
auf sein normales Profil zurück. Stand: `$cfmOnboardStatus`, Abbruch: `$cfmOnboardAbort`. Mehrere Geräte
nacheinander: `$cfmOnboardQueue` (Admin-Guide 7.1).

* Es läuft immer nur eine Sitzung gleichzeitig (alle Werksgeräte haben `192.168.88.1`).
* Ein Fail-safe-Timer auf dem Switch setzt den Port spätestens nach `onboard.timeout` + 10 min zurück.
* Unbekannte Seriennummern landen in `$cfmPending` und werden per `$cfmApprove` freigegeben.
* Router mit Werks-Config über einen LAN-Port anschließen (ether1 ist dort WAN mit Firewall).
  APs funktionieren im CAPs-Modus (DHCP-Client) oder mit `192.168.88.1`.
* Geräte mit PoE-Eingang nur an ether1 (hAP): im **CAPs-Modus** starten (Reset-Taster beim Einstecken
  des PoE-Kabels halten, bis die LED nach ~10 s dauerhaft leuchtet). Dann ist ether1 ohne Firewall
  per DHCP erreichbar, und das Onboarding läuft über den PoE-Port.
* Auf Hardware gelaufen mit APs im CAPs-Modus (hAP ax³, hAP be³); Werks-Configs von Routern und
  CRS-Switches sind noch offen, siehe [docs/de/TEST-STATUS.md](docs/de/TEST-STATUS.md#offen-auf-hardware).

## Sicherheitsmodell (Kurzfassung)

* Geräte authentifizieren sich am Manager per **ed25519-Host-Key** (Onboarding exportiert ihn; der
  Manager importiert nur den Public Key für den User `cfmd-<name>`, Gruppe `ssh,ftp,read`; der
  Backup-Manager hält dieselben User gesperrt bereit, bis er befördert wird). Erneuern: `$cfmRekey … sftp=yes`
  (ändert den Host-Key mit; Manager-Schlüssel zweiphasig, DS2.5).
* Der Manager steuert Geräte über den User `cfm` mit **seinem** Key (Push, Secrets, Audit, Enroll).
* Geräte haben am Manager **nur Lesezugriff** (Schreiben würde `write` erfordern und damit
  SSH-Konfigurationsrechte). Status und Export holt der Manager selbst ab.
* Jedes **Manifest ist per MAC** mit einem gerätespezifischen Schlüssel (`cfm:key` / Vault
  `mac.<serial>`) gesichert und nennt die SHA-512 aller Dateien. Manipulierte Dateien (z.B. auf
  einem Spiegel) werden verworfen.
* `$cfmTrust` verteilt die Schlüssel aller Manager an die Geräte (läuft automatisch beim Enroll),
  damit auch ein später hinzugekommener Backup-Manager im DR-Fall steuern kann.
* Status-Dateien der Geräte werden am Manager nur als JSON gelesen, nie ausgeführt.
* Der Werks-User `admin` wird abgeschaltet, sobald auf einem Gerät ein eigener Admin-User aktiv ist
  (`adminUser` in `global.rsc`, Ausnahmen pro Gerät im Hostfile).
* **Menschen** melden sich mit **Passwort** an (`$cfmSecret key=user.<name> value=…`, Push wie
  oben, nie als Datei). Optional zusätzlich eigene SSH-Keys je Person über
  `cfm/work/authorized_keys.<user>` (OpenSSH-Format, eine Zeile je Key, DS3.3): existiert die Datei
  eines Users, ist sie dessen vollständiger Sollzustand – nicht mehr gelistete Keys verschwinden
  beim nächsten Apply, auch von Hand hinzugefügte; Users ohne Datei bleiben unangetastet. Entzug =
  Zeile löschen (alle Keys: Datei leeren) + `$cfmRelease`. Das Passwort gilt danach nur noch für
  Winbox/WebFig: Hat ein User einen Key, lehnt RouterOS SSH per Passwort ab.
* Vor jedem Secret-Push beweist das Gerät per **Challenge-Response**, dass es seinen Geräteschlüssel
  kennt. Ein Gerät, das sich nur unter der IP ausgibt, bekommt keine Secrets.
* **Minimale Firewall** auf Switches, APs und Managern: nur Antworten, ICMP und Management-Netze
  (MGMT, `mgmtAccess`, `mgmtExtra`), MNDP mit Quelle `0.0.0.0` still verworfen, der Rest begrenzt
  geloggt (`cfm-drop`) und verworfen. IPv6 auf allen Geräten nur ICMPv6 und Link-Local aus dem
  MGMT-VLAN. Eigene Regeln: Chain `local-input`.
* RouterOS-Pakete lädt nur der Manager; Geräte holen sie per SFTP, RouterOS prüft die Signatur.
  Ausnahme ist das eingebaute Update (`via=internet|mirror`, für Geräte mit wenig Flash): Dort lädt
  das Gerät selbst, beim Spiegel befristet per HTTP über einen statischen DNS-Eintrag – die Signatur
  prüft RouterOS auch dann.
* Die Nachbarsuche (LLDP/MNDP/CDP) läuft auf allen Bridge-Ports, auch an Access-Ports: Endgeräte
  sehen Modell, Version und Identität des Switches (bewusste Entscheidung für den Netzplan, DU1.1).

## Grenzen & Hinweise

* Einzelne Dateien < 60 KB (`/file get`-Grenze), das prüft `$cfmRelease`.
* **Bestandsgeräte:** Vor dem ersten Apply `$cfmAudit` laufen lassen. Alte Bridge-VLAN-Einträge mit
  mehreren VIDs kollidieren sonst mit den verwalteten Einträgen (per `op=purge` entfernen).
* RouterOS ≥ 7.22 (`rosMin`); im CHR-Labor getestet mit 7.24.2, 7.24.5, 7.25rc1, 7.25rc2, 7.25, 7.25.1, 7.25.2 und
  7.26beta1 (Einzelheiten: [docs/de/TEST-STATUS.md](docs/de/TEST-STATUS.md)). Auf
  Hardware im Einsatz an zwei Standorten (seit 7.23.1, inzwischen alle Geräte auf 7.25 bzw. 7.25.2): CRS418 als Router und Manager, Manager als
  CHR in einer VM, CRS328 als Core-Switch, CRS310, hAP be³ als CAPsMAN und AP, hAP ax²/ax³, cAP ax, hEX,
  L009; an einem Standort routen vier davon (hAP be³, CHR, CRS310, CRS328) per VRRP. Ab 7.24
  brauchen Skripte, die aus Winbox gestartet `ssh-exec` nutzen, ggf. `dont-require-permissions=yes`.
* Das CHR-Labor testet alles außer echten Funkteilen (CAPsMAN-Config ja, Radios nein).
* `$cfmPlan` überspringt `hosts/*.post.rsc` (dort sind beliebige Befehle erlaubt). Direkte Befehle in
  eigenen Rollen nur mit `:if ($cfmDry != true) do={ … }`, sonst würde der Probelauf sie ausführen.
* RouterOS-Pakete brauchen ca. 20 MB pro Architektur und Version (`pkgPath` für USB/NVMe). Sie
  werden nicht auf den Backup-Manager gespiegelt; offene Aufträge brauchen den Primary.
* **Eigene Templates schreiben:** Objekte mit `$cfmEnsure m=<menü> k=<key> p=({…})` anlegen
  (verwaltet inkl. Aufräumen), Singletons/Built-ins mit `$cfmSet`. Code, den nur manche Sites brauchen,
  als Feature-Modul `lib/<rolle>.<feature>.rsc` und per `$cfmFeat` nur bei Nutzung laden (DG4.6). Funktionen als Anweisung **ohne**
  eckige Klammern aufrufen: Eine Zeile, die mit `[` beginnt, liest RouterOS u.U. als Fortsetzung
  der vorigen Anweisung. Strings mit Escape (`\n`, `\"`) als Funktionsargument in runde Klammern setzen,
  ein leeres Array nach `:global`/`:local` als `({})` schreiben – sonst Syntaxfehler. `tools/rsc-check.py`
  findet solche Fallen, `$cfmRelease` prüft nur mit `:parse`; im Zweifel im CHR-Labor testen. Details
  im Kopf von `cfm/work/lib/lib.rsc`. Meldungen kommen als Marker in den Code (`{%APL033 free=$f req=$r%}`), ihre
  Texte nach `cfm/i18n/` (Admin-Guide 2.8).

## Lizenz

[Mozilla Public License 2.0](LICENSE) (maßgeblich ist der englische Text; inoffizielle deutsche Übersetzung bei
[SALTO Systems](https://support.saltosystems.com/de/xs4face/system-documents/software/licences/mpl-2/), [Kopie im Internet Archive](https://web.archive.org/web/20260713152037/https://support.saltosystems.com/de/xs4face/system-documents/software/licences/mpl-2/)). Jede Nutzung ist erlaubt; wer geänderte Dateien von cfm weitergibt, legt
diese Änderungen offen. Erweiterungen und Korrekturen bitte zurückgeben:
[CONTRIBUTING_de.md](CONTRIBUTING_de.md) ([English](CONTRIBUTING.md)).
Versionen nach SemVer, erstes Release `0.9.0` (Pre-Release); Regeln für Breaking Changes: DG1.6 in
[docs/de/DECISIONS.md](docs/de/DECISIONS.md#dg1.6). Framework und Admin-Guide sind deutsch und englisch, die übrige
Doku folgt bis `1.0.0` (DG1.7).
