# cfm – Admin-Guide

*[English](../en/admin-guide.md)*

Für Netzwerk-Admins, die eine MikroTik-Flotte (etwa 5–20 Geräte, RouterOS 7) mit cfm betreiben
wollen: Konzept, Planung, Inbetriebnahme, tägliche Arbeit, Notfälle und eigene Templates.
Warum etwas so gebaut ist, steht in [DECISIONS.md](DECISIONS.md), Eigenheiten von RouterOS in
[ROUTEROS-QUIRKS.md](ROUTEROS-QUIRKS.md), offene Punkte in [TODO.md](TODO.md), erledigte in
[DONE.md](DONE.md).

> **Sprache:** cfm gibt es deutsch und englisch, ein Release-Archiv je Sprache; jede Meldung trägt eine ID
> `cfm-XXXnnn`, in beiden Sprachen gleich (Abschnitt 2.8, Katalog [messages.md](messages.md)).

> **Teststand:** Im CHR-Labor laufen alle Tests mit RouterOS 7.25.1 und 7.25.2 fehlerfrei (Funkteile ausgenommen). Auf
> Hardware läuft cfm an zwei Standorten mit 14 Geräten und RouterOS 7.25 bzw. 7.25.2, an einem davon routen vier Geräte per VRRP. Was
> im Einzelnen geprüft ist und was auf Hardware noch offen ist (u.a. Backup-Manager, Onboarding gegen Werks-Configs
> von Routern, MLAG, isolierte VLANs), steht in [TEST-STATUS.md](TEST-STATUS.md). Plane für jeden weiteren Gerätetyp
> einen Pilotbetrieb mit einem Testgerät ein.

**Inhalt:** [1 Was cfm macht](#1-was-cfm-macht) · [2 Konzepte](#2-konzepte) ·
[3 Planung](#3-planung) · [4 Datenmodell](#4-datenmodell) · [5 Rollen](#5-rollen) ·
[6 Inbetriebnahme](#6-inbetriebnahme) (6.8 SSID per Home Assistant) · [7 Geräte aufnehmen](#7-geräte-aufnehmen) ·
[8 Tägliche Arbeit](#8-tägliche-arbeit) · [9 Notfälle](#9-sicherheitsnetze-und-notfälle) ·
[10 Sicherheit](#10-sicherheit) · [11 Eigene Templates](#11-eigene-templates) ·
[12 Testlabor](#12-testlabor) · [13 Befehle](#13-befehlsreferenz) ·
[14 Dateien und Objekte](#14-dateien-und-objekte) · [15 Fehlersuche](#15-fehlersuche)

---

## 1. Was cfm macht

* Ein **Config-Manager** (ein MikroTik) hält die Soll-Konfiguration der ganzen Flotte: VLANs,
  Port-Profile, Link-Bündel (LACP, MLAG über zwei Switches), Firewall-Zonen, WLAN, Benutzer,
  Gerätespezifika.
* Jedes Gerät gleicht sich selbst regelmäßig mit dieser Soll-Konfiguration ab. Änderungen gehen
  in **Canary-Ringen** raus, jedes Gerät sichert sich vorher und rollt bei Problemen selbst zurück.
* Ein Gerät mit der Rolle `capsman` ist **wifi-CAPsMAN** für alle APs (mehrere SSIDs, WPA2/WPA3,
  802.11r/k/v); ohne diese Rolle übernimmt das übergangsweise der Manager. Fällt der CAPsMAN aus,
  senden die APs mit einer lokalen Kopie der Haupt-SSID weiter (DW1.5/DW1.6).
* Secrets (Passwörter, PSKs) liegen nur im **Vault** des Managers und werden per SSH verteilt.
* Die aktive Config jedes Geräts liegt zentral auf dem Manager und optional in einem **Git-Repo**.
* **Neue Geräte** im Werkszustand werden am Zielort weitgehend automatisch aufgenommen.
* **RouterOS-Updates** per Befehl: Der Manager lädt die Pakete und verteilt sie, sofort oder in
  einem Wartungsfenster.
* Jedes Gerät bekommt eine **minimale Firewall**, die nur Management-Zugriffe zulässt.
* Die Router lösen **DNS** nach `dns.rsc` auf: eigene Upstreams, Werbe-/Tracker-Sperrlisten, Ausnahmen,
  Weiterleitung je Domain, Abfrage-Log je Client (DN3.1). Clients sehen im Browser ihre gesperrten
  Abfragen und schalten eine Domain selbst für ein paar Stunden frei (Lesezeichen cfm-DNS, DN3.2, 8.14).
* Die **Verkabelung** wird per LLDP erfasst und gegen einen Soll-Stand geprüft; daraus entsteht
  ein Netzplan.
* **Zustandswechsel** (Apply-Fehler, stumme Geräte, APs ohne CAPsMAN, gescheiterte Updates …)
  meldet der Manager per Webhook, z.B. an Home Assistant (8.9).
* **Geräte finden:** `$cfmFind` zeigt live, an welchem Port oder AP eine MAC, IP oder ein Name hängt,
  mit SSID und Signal bei WLAN-Clients (8.11).
* **Zertifikate:** WebFig und API jedes Geräts bekommen ein Zertifikat einer öffentlichen CA; den Schlüssel erzeugt
  das Gerät selbst, signiert wird außerhalb von RouterOS (8.20).
* **NetBox:** Wer Geräte, Kabel, Ports und Adressen in NetBox plant, gleicht den Plan mit cfm und den Geräten ab
  (8.21); NetBox schreibt dabei nichts in cfm.
* **Leases von außen:** Neue Container, VMs oder Geräte bekommen ihre feste Lease per SSH oder REST, z.B.
  automatisch aus Proxmox (8.22).

**Was cfm nicht macht:** kein Monitoring mit Messwerten und Verlauf (es gibt Status, Logs, Syslog
und die Meldungen bei Zustandswechseln; Messwerte und Verlauf liefert LibreNMS über SNMPv3, 8.12; Syslog sammelt z.B. Graylog, 8.15), keine eigene grafische Oberfläche (Terminal-Befehle am
Manager, dazu cfm-Editor, cfm-Monitor und cfm-DNS in WebFig über das Lesezeichen „cfm“, 8.1, 8.10, 8.14), keine RouterOS-Updates ohne deinen
Befehl, und es konfiguriert nur, was die mitgelieferten Rollen abdecken. Alles andere bleibt
unangetastet oder kommt über eigene Templates dazu.

---

## 2. Konzepte

### 2.1 Manager, Arbeitsstand und Versionen

Die **Source of Truth ist der Manager**. Dort liegt der Arbeitsstand in `cfm/work/`. Solange du
dort editierst, passiert auf den Geräten nichts. Erst `$cfmRelease` prüft Syntax und Inhalt,
friert den Stand als Version `archive/v<N>/` ein und gibt ihn an Ring 0 frei. Was ein Release auf
einem Gerät ändern würde, zeigt vorher der Probelauf `$cfmPlan`. Dieses Projektverzeichnis ist
nach dem Einrichten nur noch Vorlage und Referenz; die Historie liefern Archiv und Git-Sicherung.
Das Archiv behält die letzten `archiveKeep` Versionen und alle, die noch gebraucht werden.

### 2.2 Agent auf jedem Gerät

Das Skript `cfm-agent` läuft 20 Sekunden nach jedem Booten, alle 15 Minuten (`interval`) und
sofort bei einem Push vom Manager:

1. Manifest `live/m/<Seriennummer>.mf` per SFTP vom ersten erreichbaren Manager holen
   (Fallback-Liste `managers`) und dessen MAC mit dem Geräteschlüssel prüfen.
2. Nur wenn sich etwas geändert hat (oder einmal täglich, `reapply`): Dateien laden, SHA-512
   prüfen, verschlüsseltes Backup ziehen, Watchdog scharf schalten. Geladen werden nur Dateien, die
   nicht schon mit diesem Hash in `cfm/dl/` liegen (DG4.4): Jeder SFTP-Abruf dauert mindestens 1 s.
3. Bibliothek, Daten, Hostfile und Rollen importieren; verwaiste Objekte entfernen.
4. Erreichbarkeit des Managers bestätigen. Sonst rollt der Watchdog nach 5 Minuten (`watchdog`)
   per `/system backup load` zurück. Läuft der Apply dann noch (langsames Gerät, große Konfiguration), setzt der
   Watchdog einmal aus (`cfm-APL074` im Log) und prüft ein Intervall später erneut, dann in jedem Fall: Hängt ein
   Apply, kommt der Rollback also erst nach bis zu doppelt so langer Zeit, beim Standard nach 10 statt 5 Minuten
   (DG2.3.1). Vor dem Zurückrollen versucht der Watchdog-Lauf den Manager noch einige Minuten zu erreichen
   (Pausen 8/16/32/64 s, jeder Abruf zu allen Managern mit Zeitüberschreitung): Im Labor kam der Rollback nach rund
   10 Minuten, mit Aussetzen nach rund 16 Minuten, dazu der Neustart.
5. Steht im Manifest ein RouterOS-Auftrag (`$cfmUpgrade`): Pakete vom Manager laden und sofort
   oder im Wartungsfenster neu starten.
6. Status und Export nach `cfm/out/` legen. Der Manager holt beides in seinem Tick ab (`mgrTick`,
   Standard alle 10 Minuten).

### 2.3 Was cfm verwaltet und was nicht

cfm erkennt „seine“ Objekte am Kommentar:

| Kommentar | Bedeutung |
|---|---|
| `cfm:<key> …` | verwaltet: wird angelegt, angeglichen und entfernt, wenn es nicht mehr in den Daten steht |
| `cfm-override …` | bewusst lokal behalten (per Audit markiert); cfm legt kein Duplikat an |
| `cfm-sys:…` | framework-intern (Agent, Keys, Vault); weder aufgeräumt noch im Audit |
| kein Präfix | von Hand angelegt: nie angefasst, aber im Audit sichtbar |

Konsequenz: **Eine Zeile aus den Daten löschen genügt**, damit das Objekt auf allen Geräten
verschwindet, zum Beispiel ein VLAN. Hand-Änderungen an verwalteten Objekten werden beim
nächsten Apply zurückgesetzt.

Aufräumen und Audit umfassen die Menüs aus `cfmMenus` im Kopf von `lib/lib.rsc` (Bonds, Bridge
samt Bridge-Filter, VLANs, Adressen, Routen und Routing-Tabellen, DHCP samt statischer Leases,
Firewall inkl. Mangle, DNS, Queues, WLAN, Benutzer, Skripte, Scheduler …). Queue-Typen haben in RouterOS
keinen Kommentar: Dort gehören cfm die Typen mit Namen `cfm-…` (DR2.7). Seit DN1.1 gehören statische
DHCP-Leases, Mangle-Regeln und Routing-Tabellen dazu, seit DP2.1/DP3.1 Bonds und Bridge-Filter: Auf
einem Bestandsgerät zeigt `$cfmAudit` von Hand angelegte feste Leases, Bonds oder Filterregeln
(z.B. eine DHCP-Sperre am Uplink) deshalb als unverwaltet – sie bleiben, solange du sie nicht per
`op=purge` entfernst. Vorsicht mit `op=purge sel=all`.

### 2.4 Rollen, Hostfile und Inventar

* **Rollen** (`roles/*.rsc`) sind die Templates. `base` gilt immer, dazu kommen `switch`, `ap`,
  `capsman`, `router`, `manager` oder `manager-backup`, auch kombiniert (`"router,manager"`).
* Das **Hostfile** `hosts/<name>.rsc` enthält die Gerätespezifika (Ports, Router-ID, WAN …).
  Optional kommt `hosts/<name>.post.rsc` mit freien Befehlen nach allen Rollen hinzu.
* **Dateinamen klein** (TODO 103, DM1.3.1): `<name>` in Pfaden ist der Inventarname in Kleinbuchstaben
  (`hAP-Flur` → `hosts/hap-flur.rsc`, `state/hap-flur/`, `meta/keys/hap-flur.pem`); Inventar, Identity und
  Meldungen behalten deine Schreibweise. `upload-seed.sh` und `pull-site.sh` schreiben Hostfiles des Overlays klein,
  der cfm-Editor legt neue klein an. Umstieg eines Standorts mit älterem Framework: siehe 8.23.
* Das **Inventar** `meta/inventory.rsc` ordnet Name ↔ Seriennummer, Rolle, Ring und MGMT-IP zu.
  Es ist Metadatum und wirkt sofort, ohne Release.

### 2.5 Ringe

Jedes Gerät gehört zu Ring 0, 1 oder 2. Ein Release geht zuerst an Ring 0. Melden alle Geräte
eines Rings Erfolg, rückt die Version nach der Wartezeit (`ringSoak`, Standard 30 min bzw. 2 h)
in den nächsten Ring auf, oder sofort per `$cfmPromote`. Empfehlung: Ring 0 = ein unkritisches
Gerät je Typ plus Backup-Manager, Ring 2 = Primary-Manager und Core-Router.

### 2.6 Secrets

Zentrale Secrets (Admin-Passwörter, WLAN-PSKs, Vault-Passwort) liegen als deaktivierte
`/ppp secret` namens `cfm:<key>` auf dem Manager. Diese erscheinen nicht im Export, sind aber im
verschlüsselten Backup enthalten. Der Manager schreibt sie per SSH direkt in die Geräte-Config,
als Datei existieren sie nie. Geräteschlüssel entstehen beim Aufnehmen des Geräts.

### 2.7 Überblick

```text
          ┌───────────────────── cm1 (Primary-Manager) ────────────────┐
 Admin ─▶ │ work/ ─$cfmRelease─▶ archive/vN + Manifeste    Vault       │ ─ssh-exec─▶ Git-Host
          │ meta/ (Inventar, Ringe)   state/<gerät>/ (Status, Export)   │
          └───▲ SFTP-Pull (nur lesend)    │ Push, Secrets, Abholen ─────┘
              │                           ▼
        rtr1 · sw1 · ap1 …  (cfm-agent)          cm2 (Backup-Manager, spiegelt cm1)
```

### 2.8 Sprache und Meldungen (DG1.7.2)

cfm gibt es deutsch und englisch. An einem Standort gilt eine Sprache: Meldungen im Log, Ausgaben und Hilfe der
Befehle und die Web-Oberflächen (cfm-Editor, cfm-Monitor, cfm-DNS) erscheinen in der Sprache, mit der der Code
hochgeladen wurde.

* **Sprache wählen:** das Release-Archiv der Sprache (`cfm-<version>-de.tar.gz`) nehmen oder aus dem Git-Klon
  `tools/upload-seed.sh --lang de|en`; ohne `--lang` gilt `CFM_LANG`, dann die Datei `lang` im Overlay
  (`tools/new-site.py --lang` legt sie an). Umstellen: Sprache ändern, `upload-seed.sh` (ohne `--site`),
  `$cfmRelease`. Die Site-Daten bleiben gleich: Ihre Schlüssel sind englisch, Namen wie die der Zonen frei.
* **Meldungs-IDs:** Jede Meldung beginnt mit einer ID `cfm-XXXnnn` (Bereich aus drei Buchstaben, Nummer), in beiden
  Sprachen gleich, z.B. `cfm-APL033 Platz fehlt: 69608 KB frei, 879930 KB nötig`. Werte für Auswertungen folgen
  direkt mit Doppelpunkt (`cfm-DNS010:allowed:…`). Filter in Graylog, Home Assistant oder Skripten bauen auf der ID
  auf, nicht auf dem Text: Eine ID behält ihre Bedeutung, ändert die sich, gibt es eine neue. Feature-Module haben
  IDs mit X (`cfm-XFB001`). Alle Meldungen mit Bedeutung: [messages.md](messages.md). Ohne ID sind Tabellen, Hilfe
  und Web-Oberflächen.
* **Code ändern:** Der Code enthält statt Texten Marker (`{%APL033 free=$f req=$r%}`), `upload-seed.sh` setzt die
  Texte beim Hochladen ein. Eine Datei aus dem Git-Baum deshalb nicht direkt nach `cfm/work/` kopieren:
  `$cfmRelease` lehnt sie ab („Texte nicht eingesetzt“). Neue Texte trägst du mit `tools/i18n.py` ein
  ([tools/README_de.md](../../tools/README_de.md#i18npy)).
* **Werkzeuge** auf deinem Rechner antworten in der Sprache aus `--lang`, sonst `CFM_LANG`, sonst `lang` im
  Overlay, sonst der des Release-Archivs, sonst der Locale. Seit 0.9.1 sind alle übersetzt (die Labor-Skripte nennen ihre Prüfungen noch deutsch); bei `tools/i18n.py` und den
  Build-Skripten unter `tools/editor/` und `tools/wizard/` ist `--lang` die Zielsprache, sie antworten in `CFM_LANG` bzw. der Locale. Werkzeuge, die als einzelne Datei auf einem anderen Host laufen (NetBox-Skript, `cfm-lease-pve.py`,
  `cfm-git-sync`, `cfm-lease.sh`, Zertifikats- und Home-Assistant-Skripte), tragen ihre Texte in einem erzeugten
  Block (`tools/i18n.py embed`) mit; dort gilt `--lang` bzw. `CFM_LANG` (auch in ihrer Konfigurationsdatei, NetBox:
  `"lang"` in `/etc/cfm-netbox.json`), sonst die Locale.

---

## 3. Planung

Bevor du etwas einspielst, kläre diese Punkte:

| Frage | Wo eintragen |
|---|---|
| MGMT-VLAN und -Subnetz, IPs der beiden Manager (Primary zuerst) | `global.rsc`: `mgmtVlan`, `managers`; `vlans.rsc` |
| Wer ist Gateway, DNS und NTP im MGMT-Netz? | Router-Rolle (VRRP-VIP `.gw`) oder externes Gateway; `global.rsc`: `dns`, `ntp` |
| VLANs und ihre Firewall-Zonen, was darf wohin? | `vlans.rsc` (`zone`), `global.rsc` (`policy`) |
| Einzelrouter oder VRRP? | Hostfile des Routers: `routerId` (weglassen = Einzelrouter) |
| Von wo administrierst du? | `global.rsc`: `mgmtAccess`, `mgmtExtra` (siehe Warnung) |
| Admin-Benutzer | `global.rsc`: `users`; Passwörter per `$cfmSecret` |
| SSIDs, VLANs der SSIDs, Kanäle | `wifi.rsc` |
| Welche Ports haben welches Profil? | Hostfiles |
| Uplinks aus mehreren Kabeln, Geräte redundant an zwei Switches? | Hostfile `bonds`, `mlag.rsc` |
| Welche VLANs trennen ihre Clients voneinander (IoT)? | `vlans.rsc`: `isolate`, `isolateAllow` |
| Ring je Gerät, Name je Gerät | Inventar |
| Git-Sicherung gewünscht? | `global.rsc`: `hook`; Git-Host einrichten |
| Platz für RouterOS-Pakete (ca. 20 MB je Architektur und Version) | `global.rsc`: `pkgPath` (leer = Flash des Managers) |

> **Warnung zum Management-Zugang:** Nach dem ersten Apply lassen alle Geräte SSH und Winbox nur
> noch aus den Zonen in `mgmtAccess` (Standard: `mgmt`) und aus `mgmtExtra` zu. Alle anderen
> Dienste (Telnet, FTP, WebFig, API) sind aus, MAC-Winbox gibt es nur im MGMT-VLAN. Zusätzlich
> verwirft die minimale Firewall auf Switches, APs und Managern alles, was nicht aus diesen Netzen
> kommt. Trage deinen Admin-PC in `mgmtExtra` ein, wenn er nicht im MGMT-VLAN hängt. Hinter
> cfm-Routern leiten diese ihn auch ins MGMT-VLAN weiter (DR2.6), das übrige Netz seiner Zone nicht.

**Konventionen:**
* Subnetz eines VLANs ist `192.168.<VID>.0/24`, Gateway `.1` (änderbar per `gw`, eigenes Netz per `net`).
* VRRP: reale Router-IP `.250 + routerId`, VIP = Gateway, Priorität `210 − 10 · routerId` (routerId 1 ist
  bevorzugter Master). DHCP und WireGuard schaltet ein neuer Master erst nach 5 s ein, wenn er dann
  noch Master ist (DR1.5); der Backup schaltet sie sofort ab und nach 7 s noch einmal, falls er dann nicht
  Master ist (DR1.5.1).
* Interfaces heißen `vlan<VID>` bzw. `vrrp<VID>`, die Bridge heißt `bridge`.
* **VLAN 88 (`192.168.88.0/24`) ist für das Onboarding reserviert** und darf nicht anderweitig
  benutzt werden; es passt bewusst zur Werks-IP `192.168.88.1` neuer Geräte.

**Hardware und Software:**
* RouterOS ≥ `rosMin` (7.22); im CHR-Labor getestet mit 7.24.2, 7.24.5, 7.25rc1, 7.25rc2, 7.25 und
  7.26beta1, auf Hardware seit 7.23.1, inzwischen 7.25 (siehe [TEST-STATUS.md](TEST-STATUS.md)).
* Manager: jeder MikroTik mit genug Flash (das Archiv hält `archiveKeep` Versionen; RouterOS-Pakete
  brauchen ca. 20 MB je Architektur und Version, notfalls auf USB/NVMe per `pkgPath`) und mit
  Internetzugang für die Paket-Downloads (ohne Internet: Pakete von Hand ablegen, 8.6).
* Der CAPsMAN kann mit eigenen Radios mitfunken (Hostfile `capsmanRadios`, DW1.7), ein eigenes Gerät
  mit der Rolle `ap` braucht er dafür nicht.
* APs brauchen den **neuen wifi-Stack** mit `wifi-qcom` (ax) bzw. `wifi-qcom-be` (Wi-Fi 7). Der alte
  `wireless`-Stack wird nicht unterstützt; APs mit `wifi-qcom-ac` (hAP ac², cAP ac) übernehmen das
  VLAN einer SSID nicht vom CAPsMAN – die Rolle `ap` und `$cfmCheck` warnen davor (TODO 23).

---

## 4. Datenmodell

Alle Dateien sind RouterOS-Skripte mit Arrays. Tipp: Syntaxfehler findet `$cfmRelease`, bevor
irgendetwas ausgerollt wird.

### 4.1 `global.rsc`

| Schlüssel | Bedeutung | Standard |
|---|---|---|
| `mgmtVlan` | MGMT-VLAN | `10` |
| `managers` | Manager-IPs, Primary zuerst (Fallback-Reihenfolge der Geräte) | |
| `mgrPath` | Basisverzeichnis auf dem Manager | `cfm` |
| `domain` | Domain für DHCP und die DNS-Namen der Router (`<name>.<domain>`, DN1.1). Nicht `.local` – das gehört mDNS (RFC 6762), Unicast-Einträge dort stören Bonjour/Avahi | `internal` (ICANN-Reservierung für private Netze) |
| `tz`, `ntp`, `dns` | Zeitzone, NTP/DNS für Nicht-Router (Router: `wan` im Hostfile) | |
| `syslog` | Adresse eines Syslog-Servers, z.B. LibreNMS (8.12) oder Graylog (8.15); leer = aus. RouterOS selbst nimmt keinen Syslog entgegen, auch der Manager nicht. Wird es geleert, entfernt der nächste Apply die Aktion `cfmremote` und ihre Einträge | leer (`new-site.py`) |
| `syslogFormat` | Format an den Syslog-Server: `syslog` = RFC-Kopf mit Facility `daemon` und Schwere aus dem Topic (LibreNMS sortiert danach), `default` = RouterOS-eigenes Format (TODO 54). Zeit ohne Zeitzone (`bsd-syslog`), das Topic selbst steht nicht in der Meldung. Ältere RouterOS-Versionen ohne `remote-log-format` bleiben beim eigenen | `syslog` |
| `snmp` | SNMPv3 nur lesend für LibreNMS (8.12): `{"from"={"192.168.10.31"};"user"="librenms";"auth"="SHA256";"contact"=…;"location"=…}`. Ohne `from` bleibt `/snmp` unangetastet | `{}` |
| `logMemory` | Topics der Log-Regel `info` → RAM-Puffer (beginnt mit `info`). Der Standard lässt `system,info` weg: Konfig-Änderungen (bei Skripten samt Quelltext) und Anmeldungen verdrängten sonst nach jedem Framework-Update die Hälfte des Puffers (DU3.2). `"info"` = RouterOS-Standard, z.B. sobald ein Syslog-Server mitschreibt; Syslog (`syslog`) bekommt immer alles | `info,!system` |
| `wifiDebug` | WLAN-Debug-Log für Messungen (DU3.5): `{"<Gerät>"=<Zeilen>}`, z.B. `{"cm1"=50000}` am CAPsMAN – RAM-Puffer `cfmwdebug` (1000–100000 Zeilen) mit `wireless,debug`: Anmeldungen, Abweisungen der access-list, Abbrüche, 802.11v. Lesen: `/log/print where buffer=cfmwdebug`. Ersetzt den Handeintrag früherer Messungen (ein Release lässt ihn stehen). Leeren und releasen schaltet ihn ab, die Rolle entfernt Regel und Puffer. `$cfmCheck`: Name wie im Inventar, Hinweis, solange er an ist | `{}` (aus) |
| `interval` / `reapply` / `watchdog` | Agent-Takt / täglicher Voll-Apply / Rollback-Timeout (läuft der Apply noch: bis zum Doppelten, DG2.3.1) | `15m` / `1d` / `5m` |
| `mgrTick` | Intervall des allgemeinen Manager-Ticks (Status, Ring-Aufstieg, Secret-Sync, Updates, Netzplan, Hook, Vault-Backup). Onboarding hat einen eigenen, festen 1m-Tick, unabhängig davon; die beiden sperren sich gegenseitig (DM2.2) | `10m` |
| `ringSoak` | Wartezeit Ring 0→1 und 1→2; `"manual"` = nur per `$cfmPromote` | `{"30m";"2h"}` |
| `archiveKeep` | so viele Versionen bleiben im Archiv (plus alle, die Ringe oder Geräte nutzen) | `5` |
| `pkgPath` | Ablage der RouterOS-Pakete für `$cfmUpgrade`, leer = `<cfm>/pkg`; bei kleinem Flash auf USB/NVMe, z.B. `"usb1/cfm-pkg"` (ca. 20 MB je Architektur und Version) | leer |
| `mgmtAccess`, `mgmtExtra` | Zonen bzw. Netze mit Management-Zugriff | `mgmt` / `{}` |
| `policy` | Zonen-Matrix: `von = Ziele` mit Zonen, `wan` (Internet), `*` (alles), `mtupdate` (nur MikroTik-Update-Server), `allow:<Liste>` (nur die Ziele der Liste). **NAT nur mit Kennzeichen:** `*wan` = masquerade, `wan@<Adresse>` = feste NAT-Adresse (bei VRRP wandert sie mit dem Master); gilt auch für `mtupdate` und `allow:…`. `wan` ohne Kennzeichen wird geroutet, der Upstream braucht eine Route zurück. Zonen ohne `*`/`wan`: DNS an externe Server wird auf den Router umgeleitet | |
| `allow` | Freigabelisten: `{"name"={"host.example.com";"203.0.113.10";"198.51.100.0/24"}}`; nur bestimmte Ports mit `":tcp/443,8883"` bzw. `":udp/123"` am Eintrag (DP3.1), z.B. `"cloud.example.com:tcp/443"` – je Port-Kombination eine eigene Adressliste `cfm-allow-<Liste>-tcp443` mit eigener Regel, Einträge ohne Ports gelten wie bisher für alle. **`"*.domain.example[:tcp/443]"`** (DR2.8): die Domain samt Subdomains – kein Adresslisten-Eintrag, sondern ein statischer DNS-Eintrag (FWD, `match-subdomain`, `address-list`): jede Antwort des Router-DNS an einen Client landet für ihre TTL plus 30 min in der Adressliste. Für Geräte, deren Cloud-Adressen wechseln; die Zone muss den Router als DNS nutzen (DNS-Umleitung gibt es für Zonen ohne Internet), DoH-Clients umgehen es. Freigaben nur für einzelne Geräte: `leases.rsc` `allow` (DR2.9); Liste erstellen: 8.18 | `{}` |
| `rosChannel`, `rosMin` | Update-Kanal und Mindestversion beim Onboarding | `stable`, `7.22` |
| `onboard` | `timeout` einer Onboarding-Sitzung, `mtHosts` (Update-Server) | `60m` |
| `users` | Admin-Benutzer → Gruppe | |
| `adminUser` | `disable` = Werks-User `admin` abschalten, sobald auf dem Gerät ein User aus `users` aktiv ist; `keep` = nicht anfassen | `disable` |
| `sshHostKeys` | `pin` = SSH-Clients der Geräte und Manager prüfen Host-Keys (RouterOS ab 7.25, DS1.5.1, Abschnitt 10): Geräte kennen die Manager, Manager alle aufgenommenen Geräte, erster Kontakt über das Onboarding-VLAN. Empfohlen, aber in 1.0 noch nicht auf Hardware erprobt; wird in einem späteren Release Standard. Leer = Prüfung aus (wie bisher) | leer |
| `services` | aktive IP-Dienste mit Port (RouterOS-Namen: `telnet`, `ftp`, `www`, `www-ssl`, `reverse-proxy`, `api`, `api-ssl`, `ssh`, `winbox` – **nicht** `http`/`https`), alle anderen werden abgeschaltet – auch `reverse-proxy`, den RouterOS 7.2x ab Werk auf Port 443 ohne Adressbeschränkung einschaltet. `$cfmCheck` meldet unbekannte Namen und doppelte Ports als Fehler | `ssh`, `winbox` |
| `tls` | Zertifikate einer öffentlichen CA für `www-ssl`/`api-ssl` (DS3.6, 8.20): `{"signer"="http://…:8080";"from"={"<Signer-IP>"};"services"={"www-ssl";"api-ssl"};"renew"=30}` – Name je Gerät `<name>.<domain>`; leer = aus | `{}` |
| `capsmanApi` | Lese-Zugang per RouterOS-API auf dem CAPsMAN und auf Geräten mit `portSwitch`, z.B. für Home Assistant (DU2.1, DP1.4.1, 6.7): `{"from"={"192.168.10.50/32"};"user"="homeassistant";"ssl"="yes"}`, Passwort `$cfmSecret key=user.<user>`; `"ssl"="yes"` = nur api-ssl (`"sslPort"`, Standard 8729; Zertifikat aus `tls`, sonst selbstsigniert), `"plain"="yes"` zusätzlich die API ohne TLS (`"port"`, 8728); ohne `ssl` nur 8728 (DU2.1.1); leer oder ohne `from` = aus | `{"from"={};"ssl"="yes";"plain"="no"}` |
| `netbox` | Abgleich aus NetBox heraus (DT2.3, 8.21): `{"from"={"192.168.10.60/32"}}` = Adresse des NetBox-Containers; der Primary-Manager bekommt den User `cfm-netbox` (nur `ssh,read`, Key aus `authorized_keys.cfm-netbox`) und das Skript `cfm-netbox-run`; leer = aus | `{}` |
| `lease` | Leases von außen (DN1.3, 8.22): `{"from"={"192.168.10.70/32"};"rest"="no";"acme"="<acme-dns-Subdomain>"}`; der Primary-Manager bekommt den User `cfm-lease` (`ssh,read`, Key aus `authorized_keys.cfm-lease`; `rest="yes"`: dazu `api,rest-api` und `www-ssl` für `from`) und das Skript `cfm-lease`; leer = aus | `{}` |
| `hook` | Git-Host (`host`, `user`; mit `sshHostKeys` `pin` auch `hostKey`: `"ssh-ed25519 AAAA…"`, z.B. aus `ssh-keyscan -t ed25519 <host>`), leer = aus | |
| `notify` | Benachrichtigungen (DU4.1, 8.9): `url` (HTTP-POST mit JSON, leer = aus), `stale` (Gerät gilt als stumm), `licWarn` (Vorlauf vor dem Ablauf einer CHR-Lizenz), `tlsWarn` (Vorlauf vor dem Ablauf eines Zertifikats, DS3.6.1), optional `site` (Name in der Meldung, Standard: Identity des Managers) | `{"url"="";"stale"="30m";"licWarn"="14d";"tlsWarn"="14d"}` |
| `ipv6` | IPv6-Grundgerüst der Rolle `router` (DR5.1, 8.24): `prefix` = festes Präfix (`"2001:db8:5::/48"`, Länge 16–64; leer = per DHCPv6-PD, Hostfile `wan.dhcp6`), `ula` = ein /48 aus `fd00::/8` für stabile interne Adressen und den DNS-Server im RA. Eingeschaltet je VLAN (`vlans.rsc` `ipv6`) | `{"prefix"="";"ula"=""}` |

### 4.2 `vlans.rsc`

Schlüssel ist die VLAN-ID als String.

| Feld | Bedeutung |
|---|---|
| `name` | Anzeigename (landet im Kommentar) |
| `zone` | Firewall-Zone |
| `net`, `gw` | eigenes Subnetz bzw. Host-Anteil des Gateways (Standard `192.168.<VID>.0/24`, `.1`) |
| `dhcp`, `lease`, `dns` | DHCP-Bereich als Host-Anteile (`"100-200"`), Lease-Zeit, DNS für Clients |
| `dhcpGw` | Gateway der DHCP-Clients als Host-Anteil, wenn es nicht der Router sein soll, z.B. der Internet-Router im selben Netz (`"dhcpGw"=1`, DN1.2). Die cfm-Router bleiben über `gw` erreichbar (Routen der Clients bzw. des Internet-Routers zu den anderen VLANs) und DNS-Server, sofern `dns` nichts anderes sagt. Ist das VLAN zugleich das WAN der Router (Internet-Router im LAN), nehmen sie DNS, DHCP und NTP aus diesem Netz trotzdem an (DR3.1) |
| `ntp` | `"redirect"`: NTP (`udp/123`) aus dem VLAN an jedes Ziel außer dem Router landet beim NTP-Server der Router – für Geräte mit fest eingebautem NTP-Server, z.B. OpenBeken (DN2.2). Ein anderer NTP-Server im Haus ist aus dem VLAN dann nicht erreichbar |
| `asymRouting` | `"internet"` und/oder Netze, als Wert oder Liste (`{"internet";"192.168.99.0/24"}`): nur am WAN-VLAN, wenn der Internet-Router im selben Netz steht. Hosts, die die VIP (`gw`) als Gateway nehmen, kommen damit ins Internet bzw. in private Netze hinter dem Internet-Router (z.B. dessen VPN zu einem anderen Standort) – Hinweg über die Router ohne Verbindungsverfolgung, Antwort direkt vom Internet-Router. Übergangslösung bis zu einem Transfernetz, Standard aus (8.13, DR3.2, DR3.2.1) |
| `limit`, `limitClient` | Bandbreite `"Download/Upload"` aus Sicht der Clients, Einheiten `k`/`M`/`G` ohne Komma (`"1500k"` statt `"1.5M"`). `limit` gilt für das ganze Netz, die Clients teilen es gleich auf; `limitClient` ist die Obergrenze je Client, mit oder ohne `limit`. Die Router legen dafür eine Simple Queue `vlan<VID>` an (bei `limitClient` dazu PCQ-Typen `cfm-pcq<VID>-down/-up`) und nehmen das Netz vom Fasttrack aus. Das Limit gilt für allen gerouteten Verkehr des Netzes, auch zwischen Zonen (DR2.7) |
| `l3` | `"no"` = reines L2-VLAN ohne Router-Interface |
| `vrid` | VRRP-ID (1–255), nur nötig mit VRRP (`routerId`) bei einer VID über 255 – sonst ist die VID die VRRP-ID. Solche VLANs brauchen auch `net` (oder `l3=no`). `$cfmCheck` meldet ein fehlendes oder ungültiges `vrid`, eine doppelte VRRP-ID (auch gegen die VIDs bis 255) und `net` als Fehler (DR1.6) |
| `onboard` | `"yes"` markiert das Onboarding-VLAN (genau eins) |
| `ipv6` | `"yes"`: IPv6 im VLAN (DR5.1, 8.24) – Router-Adresse `::1` aus `ipv6.prefix` bzw. DHCPv6-PD und aus `ipv6.ula`, Clients per SLAAC; Subnetz-ID = VID als Hex-Ziffern (VLAN 20 → `<Präfix>:20::/64`). `"<1–4 Hex-Ziffern>"` = eigene Subnetz-ID, nötig, wenn die VID nicht ins Präfix passt (z.B. `/56`: höchstens `ff`). Nicht mit `isolate` |
| `isolate` | `"yes"`: Clients des VLANs erreichen nur das Gateway und Broadcast, nicht einander – auch nicht über verschiedene APs oder Switches (DP3.1). Die Client-Isolation einer SSID allein trennt nur Clients am selben Radio. Neu angelegte WLAN-Interfaces der APs trägt der Agent bei jedem Lauf nach (DP3.1.1) |
| `isolateAllow` | Ausnahmen der Isolation: Namen aus `leases.rsc` (desselben VLANs) oder MAC-Adressen, z.B. `"zigbee-hub,drucker"`; diese Geräte erreichen alle Clients und umgekehrt |

**Isolierte VLANs (DP3.1).** Gefiltert wird am Eingang jedes Client-Ports: reine Access-Ports des
VLANs (Profil mit nur diesem VLAN ungetaggt; sie bekommen `hw=no`, ihr Verkehr läuft über die CPU,
sonst sähe der Bridge-Filter ihn im Switch-Chip nicht) und die WLAN-Interfaces der SSIDs in diesem
VLAN (Client-Isolation wird dort mit eingeschaltet, Datapath mit `interface-list=cfm-iso`). Erlaubt
sind Broadcast (ARP, DHCP), Frames an die VRRP-MAC und an die Router (deren Bridge-MACs meldet der
Agent, der Manager schreibt sie ins Manifest), IP aus dem eigenen Netz nach außerhalb und zu den
Router-Adressen sowie die Ausnahmen; Multicast zwischen Clients nicht, IPv6 auch nicht (cfm routet
noch kein IPv6). Was die Clients ins Internet oder in andere Zonen dürfen, regelt weiter `policy`.
Hybrid-Ports mit dem isolierten VLAN ungetaggt werden nicht isoliert (`$cfmCheck` warnt), ebenso
PPSK-Gruppen, die anders isoliert sind als ihre SSID. Nach dem Tausch eines Routers ein Release, damit
seine neue MAC in die Manifeste kommt. Offen auf Hardware: ob der CAPsMAN die Interface-Liste an die
CAPs weitergibt (sonst trägt die Rolle `ap` die WLAN-Interfaces beim Apply selbst ein).

### 4.3 `profiles.rsc` – Port-Profile

Im Hostfile als `"<port>"="<profil>[:<arg>]"`, zum Beispiel `"ether5"="access:40"`.

| Profil | Wirkung |
|---|---|
| `trunk` | alle VLANs tagged (inkl. Onboarding-VLAN für den Transport) |
| `trunk-ap` | nur MGMT und WLAN-Zonen tagged – für AP-Uplinks |
| `access:<vid>` | ein VLAN untagged, Edge-Port mit BPDU-Guard |
| `vport:<vid>` | wie `access`, aber ohne Edge und BPDU-Guard – für Karten virtueller Maschinen |
| `hybrid:<vid>` | ein VLAN untagged, alle anderen tagged |
| `wan` | nicht in der Bridge (WAN eines Routers) |
| `off` | nicht in der Bridge und abgeschaltet |

Eigene Profile: `tag` (`"*"`, Zonen, VIDs, `"!x"` schließt aus), `untag` (`"arg"` = Argument),
`edge`, `bridge`, `disabled`.

Die `profiles.rsc` einer Site ersetzt die der Vorlage ganz. Kommt in der Vorlage ein Profil dazu (z.B. `vport`), fehlt
es am Standort, bis man es dort einträgt: im cfm-Editor oder im Overlay. `tools/upload-seed.sh --site` nennt die
Profile der Vorlage, die im Overlay fehlen („Profile der Vorlage fehlen in profiles.rsc des Overlays: …“, nur ein
Hinweis). Nutzt ein Hostfile ein unbekanntes Profil, meldet `$cfmCheck` einen Fehler mit Verweis auf diesen Abschnitt.

### 4.4 `wifi.rsc`

* `ssids`: interner Schlüssel → `ssid`, `vlan`, `bands` (`"2,5"`, mit 6 GHz `"2,5,6"`); optional `sec`, `ft`,
  `ftOverDs`, `pmf`, `isolation` als Abweichung von `defaults`. Die Passphrase kommt **nur** aus dem Vault:
  `$cfmSecret key=psk.<schlüssel> value=…`.
* `defaults`: Standard für alle SSIDs – `sec`, `ft`, `ftOverDs`, `pmf`, `isolation`, dazu `rrm` (802.11k) und `wnm`
  (802.11v) für die Steering-Profile (DW2.4, DW2.5).
* `master`: die SSID, die das physische Radio trägt, alle anderen werden virtuelle APs.
* `channels`: Kanal-Pools je Band; `radios`: optional je AP und Band ein fester Kanal (`{"ap1"={"5"="5180"}}`),
  ein eigener Pool nur für diesen AP (`{"cm1"={"5"="5180,5200,5220,5240"}}`, RouterOS wählt daraus) oder `"off"`
  (`{"ap2"={"5"="off"}}`: das Band sendet an diesem AP nicht – am CAPsMAN eine Regel ohne Provisionierung
  `action=none` vor der allgemeinen, am AP ist das Radio abgeschaltet, auch im Fallback; bei den eigenen Radios
  des CAPsMAN-Geräts schaltet der Apply das Interface ab bzw. wieder an, DW3.7). Ohne Eintrag wählt der CAPsMAN
  den Kanal bei jeder Neuverbindung eines APs aus dem Pool unter `channels` neu; der Eintrag gilt auch für den
  lokalen Fallback der APs (DW1.6). `$cfmCheck` prüft Frequenzen gegen das Band und warnt, wenn an einem AP alle
  Bänder `off` sind oder ein Pin/Pool einen festen Zigbee-/Thread-Kanal überdeckt.
  **Breite je AP** (DW3.8): Pin oder Liste mit `/20`, `/40`, `/80` oder `/160` – z.B.
  `"radios"={"cm1"={"5"="5500/80"};"ap1"={"5"="5180/80"};"ap2"={"5"="5660/40"}}`; ohne Angabe gilt `width` aus
  `channels`. Ein Pin, dessen Block über 5725 MHz reicht (80 MHz auf 5660–5700 = 5650–5730), ist ein Fehler, im Pool eine
  Warnung. Drei APs, die sich hören, bekommen mit 80 MHz keine drei getrennten Blöcke (EU ohne Wetterradar: 36–48 und
  100–112) – einer davon mit 40 MHz, z.B. 132+136 (`5660/40`). Unterschiedliche Breiten stören das Roaming nicht.
* `txPower`: optional Sendeleistung je AP und Band in dBm am Antennenanschluss (TODO 72, DW3.7), z.B.
  `"txPower"={"cm1"={"2"=14;"5"=17}}` – ganze Zahlen 1–30, ohne Eintrag das Landeslimit. Wirkt beim CAPsMAN (eigene
  Master-Konfiguration `cfm-m<Band>-<AP>`, gilt für alle SSIDs des Radios) und im lokalen Fallback. **`antenna-gain`
  der Konfiguration wirkt nicht** (CRS418, Pegelmessung 2026-11-16: Pegel und angezeigte `tx-power` unverändert).
  Ohne `txPower` hält RouterOS selbst `tx-power` + eingebauter Antennengewinn (`min-antenna-gain` des Radios, hAP ax³
  6 dB, hAP be³ 8 dB auf 5 GHz) unter dem Limit – `monitor` zeigt also die Leistung am Anschluss, nicht die EIRP
  (Hardware 2026-11-19: hAP ax³ 8 dBm auf 5745 = 14 EIRP, 24 dBm auf 5500 = 30 EIRP). Bei externen Antennen die
  EIRP-Grenze selbst einhalten: `txPower` ≤ Limit − Antennengewinn + Kabeldämpfung (Limit in DE: 20 dBm auf 2,4 GHz, 23 dBm auf 5150–5350, 30 dBm auf 5470–5725, 14 dBm auf
  5745–5825). Entfernen nimmt `tx-power` aus der Konfiguration wieder heraus (Log `cfm-WIF015 … tx-power entfernt`). Ein neuer
  Wert startet das Radio neu (Clients kurz weg).
* `reselect`: Uhrzeit der nächtlichen Kanal-Neuwahl (in der Vorlage `03:00`; leer = nur beim Start).
* `dfs` (DW3.10, nur 5 GHz): die **höchste erlaubte Wartezeit vor dem Senden** (CAC) auf DFS-Kanälen – unter
  `channels` → `"5"` für alle APs, in der Map `dfs` je AP abweichend (ohne Band):
  `"no-cac"` (keine DFS-Kanäle), `"1min-cac"` (DFS ohne Wetterradar 5600–5650, Vorlage), `"10min-cac"` (alle; so
  verhält sich RouterOS ohne Angabe). Beispiel: `"dfs"={"cm1"="10min-cac";"ap2"="no-cac"}` – der CAPsMAN funkt ohne
  Fallback und wartet nur beim Start, ap2 bleibt ganz ohne DFS. Der Wert gilt auch für Pins und Listen aus `radios`
  (Kanal-Objekt `cfm-5g-<AP>`). `$cfmCheck`: Fehler bei einem Pin, den `dfs` ausschließt (in einer Liste Warnung:
  RouterOS lässt den Kanal aus), Warnung bei `10min-cac` an APs mit Fallback (Rolle `ap`: bis zu 10 min kein 5 GHz
  nach jedem Neuprovisionieren und im Fallback). Das frühere `skipDfs` gibt es nicht mehr (cfm ignoriert den
  Schlüssel): `10min-cac` → `dfs` `1min-cac`, `all` → `no-cac`, `disabled` → `10min-cac`.
* **5-GHz-Pool bewusst wählen** (TODO 87): Mit `country=Germany` sendet ein Radio auf 5745–5825 MHz nur mit
  14 dBm, auf 5180–5240 mit 23 dBm und im DFS-Bereich 5470–5725 bis 30 dBm EIRP (Pegelmessung 2026-11-16: −70 → −51 dBm
  am Nachbar-AP nach dem Wechsel von 5745 auf DFS). Aus einem gemischten Pool nahm RouterOS zweimal den oberen Bereich.
  Die Vorlage nimmt deshalb drei 80-MHz-Blöcke: 5180–5240, DFS 5260–5320 (23 dBm, seit 2026-12-01, DW3.9.3) und
  DFS 5500–5560 (30 dBm). `dfs="1min-cac"` spart das Wetterradar aus. **DFS kostet:** Nach jedem Start eines Radios auf einem DFS-Kanal ist 5 GHz mindestens 60 s still (CAC), bei
  Radar wechselt der Kanal – das gilt auch im lokalen Fallback eines AP. Die Variante ohne DFS steht auskommentiert in
  der Vorlage (keine CAC, aber nur ein 80-MHz-Block, alle APs im selben Kanal). `$cfmCheck` weist auf DFS-Kanäle in
  Pool oder Pins hin. 5745–5825 nur, wo die Reichweite reicht oder ein AP bewusst leise senden soll.
* 6 GHz: Kanal-Eintrag `"6"` mit `band="6ghz-ax"` und der Security des Bands, z.B.
  `"sec"="wpa3-psk";"pmf"="required"` (6 GHz erlaubt kein WPA2, `$cfmCheck` meldet das). Solche
  Angaben im Kanal-Eintrag (`sec`, `ft`, `ftOverDs`, `pmf`) gelten für alle SSIDs auf dem Band und
  ergeben ein eigenes Profil `cfm-<schlüssel>-6g` mit derselben Passphrase (DW2.3). Die `master`-SSID
  sendet auf allen Bändern aus `channels`, weitere SSIDs nur laut `bands` (z.B. `"2,5,6"`).
* `be` (DW3.11): Wi-Fi 7 (802.11be) je AP und Band, z.B. `"be"={"ap1"="5,6"}` für einen hAP be³. Ohne Eintrag
  sendet jeder AP mit `band` aus `channels` (meist `…-ax`), auch ein Wi-Fi-7-AP – dann ohne 802.11be und ohne echtes
  MLO. Mit Eintrag bekommt der AP auf diesen Bändern ein eigenes Kanal-Objekt (`cfm-<Band>g-<AP>`, `band=<Band>ghz-be`)
  und eine eigene Regel mit `supported-bands=<Band>ghz-be`; be ist abwärtskompatibel (a/n/ac/ax). Ein AP ohne
  be-Radio passt nicht auf diese Regel und bekommt die normale (ax). Bestehende CAP-Radios danach mit
  `cfm-reprov-all` neu provisionieren (6.8). 2,4 GHz mit WPA2-SSIDs (IoT, PPSK) lieber auf ax lassen, bis geprüft.
  `$cfmCheck`: Fehler bei Band nicht in `channels` oder Wert nicht als Text, Warnung bei Band `off` oder AP ohne Rolle.
* `mlo`: Wi-Fi 7 Multi-Link, Standard `"disabled"` (DW2.3). Bis RouterOS 7.24 bot ein MLD kein FT an, Clients im
  FT-Verbund mieden den AP dann (7.25: „add fast transition support for MLD devices“, auf Hardware noch zu prüfen,
  TODO 48). Außerdem gibt es nur ein `mld-datapath` je CAP (`cfm-mld`, VLAN der `master`-SSID, DW1.4) – SSIDs in
  anderen VLANs dürfen nie ins MLD. **Je SSID** (DW2.3.1): `"mlo"="enabled"` bzw. `"disabled"` im Eintrag unter
  `ssids`, z.B. `"main"={"ssid"="Demo";"vlan"=20;"bands"="2,5,6";"mlo"="enabled"}`; ohne Angabe gilt das globale
  `mlo` (`master` = nur die Master-SSID, `all`/`auto` = alle). RouterOS kann je Provisioning-Regel nur die
  Master-SSID (`multi-link-mode=master`) oder alle SSIDs der Regel (`all`) ins MLD nehmen; `$cfmCheck` meldet einen
  Fehler, wenn eine weitere SSID MLO ohne die Master-SSID hat, in einem anderen VLAN liegt oder auf einem Band nur
  einige SSIDs MLO haben, und einen Hinweis, sobald MLO an ist. Nach dem Umschalten am CAPsMAN `cfm-reprov-all` (alle
  Radios neu provisionieren, 6.8; `cfm-reprov` sieht `multi-link-mode` nicht). Für einen Test: erst nur die Master-SSID. Echtes MLO braucht `be` an den Wi-Fi-7-APs.
  Die eigenen Radios des CAPsMAN (`capsmanRadios`) bleiben vorerst ohne MLO (DW2.3.2): Mit MLO hingen sie am
  abgeschalteten Werks-MLD und blieben aus; mit eingeschaltetem MLD als Bridge-Port laufen sie, aber zum Client kommen
  keine Daten (Hardware 2026-12-04, TODO 48).
* Interface-Namen am CAPsMAN: `<Identity>-2g` bzw. `<Identity>-5g` (Provisioning `name-format`, DU2.1)
  statt `cap-wifiN`; neu vergeben erst beim nächsten Provisionieren eines Radios
  (`cfm-reprov`, siehe 6.8, oder `/interface/wifi/radio/provision [find where !local]` am CAPsMAN, alle
  APs ~3 s weg). Nur die
  Radios der CAPs: `[find]` träfe auch die eigenen Radios des CAPsMAN (Flag `L`), die Regeln ohne
  `identity-regexp` würden sie als APs einschalten. Das MLD eines Wi-Fi-7-CAP heißt danach
  `mld-<Identity>-2g` (nur mit MLO); Radios ohne passende Regel (Band nicht in `channels`) behalten
  `cap-wifiN`.
* `steer`: Steering je Band (RouterOS ≥ 7.21, DW2.4), z.B.
  `"steer"={"2"={"threshold"=-78;"after"="10s";"kick"="5m"};"5"={"threshold"=-75;"after"="10s"}}`.
  Liegt ein Client länger als `after` unter `threshold` (dBm), schlägt ihm der AP per 802.11v die
  Nachbar-APs derselben SSID vor (`count` Vorschläge alle `period`, Standard 3 alle 30 s); `kick`
  trennt ihn, wenn er danach noch bleibt (weglassen = nie trennen). Ob ein anderer AP ihn besser
  hört, prüft RouterOS nicht – Schwellen vor Ort ermitteln und erst vorsichtig (ohne `kick`)
  einschalten.
  **Clients mit FT trennt der `kick` nicht** (Befund 2026-10-18/22, 7.24.5), und manche ignorieren die
  Vorschläge. Dafür gibt es je Band die **Trennschwelle** (DW2.5): `drop` (dBm), dazu `join` und `hold`,
  z.B. `"6"={"threshold"=-72;"after"="5s";"drop"=-74;"join"=-68;"hold"="30s"}`. Eine Anmeldung unter
  `join` weist der AP ab (Standard: gleich `drop`); liegt ein angemeldeter Client länger als `hold`
  (Standard 0 s) unter `drop`, trennt er ihn – hart, ohne Vorschlag, auch nach einem Wechsel per FT; der
  Client ist danach ein paar Sekunden weg. `join` einige dB über `drop` setzen, sonst pendelt ein Client
  am Rand zwischen Trennen und Wiederanmelden (`$cfmCheck` weist darauf hin). Technisch: zwei
  access-list-Regeln je Band für die Interface-Liste `cfm-wifi-<Band>g`, in die RouterOS die Interfaces
  über einen eigenen datapath je Band (`cfm-<SSID>-<Band>g`) selbst einträgt – auch nach dem
  Neu-Provisionieren. SSIDs in einem isolierten VLAN (DP3.1) sind ausgenommen. **Jede Änderung an
  `join`/`drop`/`hold` trennt beim Apply alle Clients des Bands einmal** (RouterOS prüft bei jeder Änderung
  der access-list alle Verbindungen neu, ein Handy war danach bis zu 31 s weg) – Werte gebündelt ändern.
* `minSignal`: Mindestsignal bei der Anmeldung (dBm), z.B. `-82`. Schwächere Clients weist der AP ab (access-list).
  **Gilt nur auf Bändern ohne Trennschwelle**: Die Regeln von `drop`/`join` stehen davor und decken jedes Signal ab –
  dort entscheidet `join` (Hardware 2026-11-19: 2,4 GHz mit `join` −88 nahm Anmeldungen bis −88 an, `minSignal` −80
  wirkte nur auf 5 GHz). SSIDs in isolierten VLANs (ohne Trennschwelle) prüft `minSignal` auf allen Bändern.
  `$cfmCheck` nennt das als Hinweis. Vorsicht in Randbereichen ohne zweiten AP. Eine
  laufende Verbindung trennt sie nie, auch wenn das Signal danach sinkt (die access-list prüft laufend nur
  Verbindungen, die eine Regel angenommen hat – dafür die Trennschwelle oben). Am 2026-10-18 wechselte ein
  Client per FT mit -83 dBm trotz Schwelle -80; die Abweisung der Trennschwelle griff am 2026-10-23 dagegen
  auch bei FT-Wechseln (Ursache des Unterschieds offen).
* `others`: andere Funknetze im 2,4-GHz-Band (Zigbee, Thread, Milight, Bluetooth) für den
  Kanal-Vorschlag von `$cfmWifiScan` (DW3.5), z.B. `"others"={"zha"={"type"="zigbee";"ch"=25;"near"="ap1"}}`.
  Wirkt nur auf den Vorschlag und die Prüfung, nicht auf die Geräte; Typen und Gewichte in 8.7.
  Optional `"energy"={"11"=-82;"12"=-75}`: am Koordinator gemessene Energie je Kanal (DW3.5.1, 8.7).
* `fallback="yes"` an einer weiteren SSID (z.B. Gast): Sie sendet auch im lokalen Fallback der APs weiter (DW1.12).
  Die `master`-SSID tut das immer (DW1.6). Dafür legt die Rolle `ap` je Radio einen eigenen lokalen virtuellen AP
  `fb-<schlüssel>-<Radio>` an (Kommentar `cfm:wfb:…`), normal ausgeschaltet. Das Skript `cfm-fallback` (alle 10 s)
  schaltet ihn ein, wenn der AP ~20 s keinen CAPsMAN hat, und sofort wieder aus, wenn er verbunden ist – im Log
  „kein CAPsMAN seit ~20 s - lokale Fallback-SSIDs an: …“ bzw. „CAPsMAN wieder verbunden - lokale Fallback-SSIDs
  aus: …“. Im Fallback gilt der Kanal aus Pool bzw. Pin; auf einem DFS-Kanal ist 5 GHz dann mindestens 60 s still
  (CAC). Eine schaltbare SSID (`switch`) sendet im Fallback unabhängig vom Schalter (`$cfmCheck` warnt). Die frühere
  Lösung über `slaves-static` (DW1.8) trug nicht: RouterOS nimmt die virtuellen APs des CAPsMAN im Fallback außer
  Betrieb. cfm schaltet `slaves-static` deshalb ab (einmal, trennt jeden AP kurz) und räumt danach die statischen
  virtuellen APs ab, die davon übrig sind (Log `cfm-WIF043 statischer virtueller AP … entfernt`; eigene von Hand bleiben, wenn
  ihr Kommentar mit `cfm` beginnt, z.B. `cfm-override`). Auf Hardware bestanden
  2026-11-18 (TEST-STATUS); Fallback-Test: Fehlersuche, Abschnitt 15. Isolierte VLANs (DP3.1): `cfm-fallback` trägt in jedem Takt die WLAN-Interfaces isolierter VLANs in
  `cfm-iso` nach – die `fb-…` im Fallback und die Slaves, die der CAP nach dem Wiederverbinden neu anlegt (am
  DFS-Radio erst nach der CAC), Log `cfm-XFB003 … in cfm-iso nachgetragen (cfm-fallback)` (DW1.12.2).
* `switch="off"|"on"` an einer weiteren SSID: schaltbar per Skript, der Wert ist der Grundzustand
  (DW4.1, siehe 6.8); dazu optional `autoOff` (z.B. `"50h"`): so lange nach dem Einschalten schaltet
  der CAPsMAN sie selbst wieder ab. Schlüssel der SSID nur aus Kleinbuchstaben und Ziffern.
  Schaltbare SSIDs stehen in den Provisioning-Regeln immer, auch ausgeschaltet (geschaltet werden ihre
  festen Interfaces, DW4.2), und immer hinter den festen SSIDs: So behalten die virtuellen Interfaces
  der übrigen ihre Nummern (Home Assistant, Monitoring).
* `ppsk`: mehrere Passphrasen mit eigenem VLAN je SSID, z.B.
  `"ppsk"={"iot"={"kameras"={"vlan"=31;"isolation"="yes"}}}` (optional `expires`). Geht nur mit
  `sec="wpa2-psk"`, die VLAN-Zuordnung nur auf wifi-qcom-APs (RouterOS ≥ 7.17). Passphrase:
  `$cfmSecret key=ppsk.iot.kameras value=…` (vor oder nach dem Release: Legt ein Apply einen Eintrag neu an, fordert
  er den Secret-Push an – bis dahin, höchstens einen Manager-Tick, gilt ein Zufallswert). Die normale Passphrase der SSID (`psk.<ssid>`) gilt weiter
  und führt ins VLAN der SSID: cfm legt sie als eigenen Eintrag in die Gruppe, weil RouterOS die Passphrase
  des Profils mit PPSK sonst ignoriert (DW2.2.1). Soll eine SSID **nur** PPSK-Passphrasen annehmen:
  `"ppskOnly"="yes"` an der SSID (nicht an der Master-SSID; `psk.<ssid>` ist dann nicht nötig).
  Achtung: Ändern oder Entfernen einer PPSK-Passphrase trennt die Clients, die sie nutzen.

### 4.5 `wireguard.rsc`

Admin-Fernzugang auf dem Router (siehe 8.8), Peers zählen als Zone `mgmt`; Standortkopplung und DynDNS (8.17).

* `listenPort`: UDP-Port des Routers (auf dem WAN-Interface offen, Quelle nicht beschränkt).
* `net`: eigenes Subnetz für Router (Host `.1`) und Peers, darf sich nicht mit einem VLAN aus
  `vlans.rsc` überschneiden (`$cfmCheck` prüft das) – so legt RouterOS die Route fürs ganze
  Subnetz automatisch über die WireGuard-Schnittstelle an, ohne Proxy-ARP-Tricks.
* `peers`: Key = Name; `pubkey` = Public Key des Peers; `addr` = Host-Anteil der Tunnel-IP in
  `net`. Leere `peers={}` = WireGuard-Interface bleibt aus. Alle Router haben denselben privaten
  Schlüssel aus dem Vault (`wg.admin`, DR4.2), er steht nicht in den Daten.
* **`sites`** (DR4.3, optional): je entferntem Standort `"<name>"={"pubkey"=…;"endpoint"="<Name>:<Port>";"port"=13232;
  "nets"={…};"domain"="…";"dns"="…"}`. Der Standort wird eine **Zone** mit diesem Namen (Interface `wg-site-<name>`),
  Freigaben stehen in `policy` wie bei jeder Zone. `pubkey` = `wgsitepub` der Gegenstelle (`$cfmShow` dort);
  `endpoint` = deren öffentlicher Name/Adresse samt Port (fehlt er, wartet dieser Standort auf den Aufbau durch die
  Gegenstelle); `port` = eigener UDP-Port für diesen Tunnel (Standard 13232, je Standort eindeutig, am Internet-Router
  auf die VIP des WAN-VLANs weiterleiten); `nets` = Netze des Standorts (Routen, `allowed-address`); `domain`/`dns` =
  dessen DNS-Namen samt Subdomains an dessen Resolver durch den Tunnel. Alle Router haben denselben Schlüssel
  `wg.site` (Vault, entsteht beim ersten Release mit `sites`).
* **`self`** (DR4.4, optional): `"name"` (Kurzname des Standorts) und `"ddns"` = `{"type"="dyndns2";"url"=
  "https://update.dedyn.io/nic/update";"name"="s1.example";"ipUrl"=…;"interval"="5m"}`. `type` `dyndns2` =
  Update-URL des Anbieters (hostname/myip, HTTP-Basic; Zugang `$cfmSecret key=ddns.auth value="user:passwort"`),
  `cloud` = MikroTik-Cloud (`<SN>.sn.mynetname.net` je Gerät), `api` = vorgemerkt (TODO 80). `ipUrl` liefert die
  eigene öffentliche Adresse als Text (Standard `https://api.ipify.org`), `interval` ist das Prüfintervall (Standard
  `5m`); gesendet wird nur bei neuer Adresse, sonst einmal täglich. Bei VRRP aktualisiert nur der Master des WAN-VLANs.

### 4.6 `leases.rsc`

Feste DHCP-Leases je VLAN (DN1.1), wirksam auf Geräten mit Rolle `router` in VLANs mit `dhcp`
(bei VRRP auf allen Routern, der DHCP-Server läuft nur auf dem Master):

```
:global cfmLeases {
  "30"={"drucker"={"mac"="02:00:00:00:00:30";"ip"=20};"kamera-hof"={"mac"="02:00:00:00:00:31";"ip"=21}}
}
```

* `ip` ist der Host-Anteil im Netz des VLANs (wie `gw`/`dhcp` in `vlans.rsc`), hier `.20`.
* Der Name ist Kommentar der Lease (`cfm:lease:<VID>:<name>`) und DNS-Name `<name>.<domain>` auf
  den Routern. Die Router führen außerdem die Namen aller aufgenommenen Geräte mit ihrer
  MGMT-Adresse (`sw1.<domain>`).
* `$cfmCheck` prüft: VLAN vorhanden (Warnung ohne DHCP), Name aus Buchstaben, Ziffern und `-`,
  über alle VLANs eindeutig (er ist ein DNS-Name) und kein Gerätename, MAC gültig und je VLAN
  eindeutig, Adresse im Netz, eindeutig und nicht die des Gateways (Warnung für .251–.254, dort liegen
  die eigenen Adressen von VRRP-Routern).
* Umzug eines Geräts in ein anderes VLAN: Die MAC darf in mehreren VLANs stehen. Soll die alte Adresse
  bis zum Umzug reserviert bleiben, bekommt der alte Eintrag einen eigenen Namen (z.B. `drucker-alt`)
  und fliegt nach dem Umzug raus. Eine umbenannte Lease (gleiche MAC und Adresse) übernimmt der Apply
  unter dem neuen Namen, sie bleibt bestehen.
* Die MAC darf klein geschrieben sein, die Rolle schreibt sie wie RouterOS groß.
* **`"wifi"="yes"`** (DW2.6): Das Gerät landet im WLAN an jeder SSID im VLAN dieser Lease, z.B. ein
  Firmen-Laptop mit der Haupt-SSID im Gäste-VLAN: `"40"={"firma-laptop"={"mac"="…";"ip"=30;"wifi"="yes"}}`.
  Der CAPsMAN (und der lokale Fallback der APs) legt dafür vorn in der Access-List Einträge je MAC mit
  `vlan-id` an, mit denselben Signal-Grenzen wie für alle (`minSignal`, Trennschwelle je Band). Die MAC
  muss fest sein: Viele Geräte nehmen je SSID eine zufällige, die unter Windows je Netz gleich bleibt,
  unter Android/iOS meist auch (abschaltbar je Netz). `$cfmCheck` weist auf lokal verwaltete MACs hin,
  verlangt `yes`/`no`, nur ein VLAN mit `wifi` je MAC und warnt, wenn das VLAN nicht in `trunk-ap` liegt.
  Am Kabel wirkt das nicht (TODO 65).
* **`"allow"={"*liste";"liste2"}`** (DR2.9): Freigaben nur für dieses Gerät – forward-Regeln mit Adresse **und** MAC
  der Lease für die Ziele der Listen aus `global.rsc` `allow` (mit Ports wie dort), `*` = masquerade, `liste@Adresse` =
  feste NAT-Adresse (wie `allow:` in der Policy, DR2.3). Die Zone bleibt unberührt; wirkt nur in gerouteten VLANs.
  Beispiel: `"wr-pv"={"mac"="…";"ip"=50;"allow"={"*pv-cloud"}}` mit `"pv-cloud"={"*.sma.de:tcp/443"}` in `allow`.
* Ohne Einträge steht dort `:global cfmLeases ({})` – ein leeres `{}` wäre ein Syntaxfehler.
* Ältere Releases ohne diese Datei bleiben gültig (die Datei ist im Manifest optional).

### 4.7 `mlag.rsc`

MLAG-Paare (DP2.2): zwei Switches, an denen Geräte per LACP über beide hängen. Fällt ein Switch aus,
läuft der Verkehr über den anderen weiter.

```
:global cfmMlag {
  "core"={"nodes"="sw1,sw2";"primary"="sw1";"peer"="sfp-sfpplus3,sfp-sfpplus4";"stpPrio"="0x4000";
    "bonds"={"pve1"={"id"=11;"ports"="ether1";"profile"="trunk"};
             "nas"={"id"=12;"ports"={"sw1"="ether2";"sw2"="ether5"};"profile"="access:177"}}}
}
```

* `nodes`: die beiden Knoten (Inventar, **gleicher Ring**), `primary` bekommt `mlag-priority` 50.
* `peer`: Ports der direkten Verbindung beider Knoten. cfm bündelt sie zum Bond `peer-<Paar>` (LACP),
  der alle VLANs getaggt trägt und nur getaggte Frames annimmt.
* `bonds`: je doppelt angebundenem Gerät ein Bond mit derselben `id` (mlag-id) auf beiden Knoten,
  Profil wie unter `ports`. Ports als Text gelten auf beiden Knoten, sonst je Knoten.
* optional `stpPrio` (gilt auf beiden Knoten statt des Hostfiles), ab RouterOS 7.25 `lacpFallback`
  (`mlag-lacp-fallback`) und `initDelay` (`mlag-init-delay`).
* Die Ports aus `mlag.rsc` gehören nicht mehr ins Hostfile. Das Gegenüber (Server, Switch) braucht einen
  LACP-Bond über beide Links, bei einem cfm-Gerät im Hostfile unter `bonds`.
* Voraussetzungen: RouterOS 7.22 oder neuer (MLAG an der Bridge), kein L3-Hardware-Offloading (`base`
  schaltet es ab – ein Core, der heute im Switch-Chip routet, routet danach in der CPU).
* Ausrollen: beide Knoten und die doppelt angebundenen cfm-Geräte im selben Release, am besten mit
  `all=yes` im Wartungsfenster. Ein 802.3ad-Port ohne LACP-Gegenstelle leitet weiter, der Weg zum
  Manager reißt also nicht ab, solange erst eine Seite umgestellt ist (Labor; auf Hardware zu bestätigen).
* `$cfmCheck` prüft Ring, Primary, eindeutige mlag-ids, Ports nicht zugleich im Hostfile, gleiche
  STP-Priorität und kein `stp="none"`; `$cfmShow host=<knoten>` zeigt Peer- und MLAG-Bonds.
* Ohne Paare steht dort `:global cfmMlag ({})`. Ältere Releases ohne die Datei bleiben gültig.

### 4.8 `dns.rsc`

DNS der Router (DN3.1, nur Rolle `router`): Upstream-Server, Adblocking, Ausnahmen, Weiterleitung je Domain
und ein Abfrage-Log je Client. Ohne Einträge (`:global cfmDns ({})`) bleibt es beim bisherigen Verhalten:
Die Router fragen `wan.dns` aus dem Hostfile und beantworten selbst nur die Namen aus DN1.1.

```
:global cfmDns {
  "servers"={"9.9.9.9";"149.112.112.112";"86.54.11.100";"86.54.11.200"};
  "cache"="64M";
  "adlists"={"https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts"};
  "allow"={"beispiel.de";"cdn.beispiel.com"};
  "forward"={"standort2.example"="192.168.20.2";"vpn.example"={"10.8.0.1";"10.8.0.2"}};
  "log"={"memory"=20000;"syslog"="no"};
  "self"={"zones"={"lan"};"deny"={"tracker.example"};"hours"=2};
  "records"={"iot-hub"="192.168.10.60";"nas"={"192.168.10.5";"fd00:10::5"};"wiki"="nas"}
}
```

* `servers`: Upstream statt `wan.dns`, in dieser Reihenfolge. Damit hängt die Namensauflösung nicht mehr
  am Internet-Router oder an einem Resolver im Haus.
* `cache`: DNS-Cache (`k`/`M`/`G` oder KiB als Zahl, RouterOS-Standard 2 MB). Die Adlisten liegen im Cache,
  je 100 000 Namen gut 7 MB (Hardware: 79 315 Namen ≈ 5,7 MB). Ohne `cache` mit Adlisten warnt `$cfmCheck`.
  Fällt `cache` weg, bleibt der zuletzt gesetzte Wert stehen.
* `adlists`: Sperrlisten im hosts-Format (`0.0.0.0 name`). Gesperrte Namen beantwortet der Router mit
  `0.0.0.0`; RouterOS lädt die Listen alle 4 Stunden neu und prüft das Zertifikat gegen seinen eingebauten
  Speicher (`ssl-verify` bleibt beim Standard `yes`, kein eigenes Zertifikat nötig, Labor 7.25). `http://` geht, `$cfmCheck` warnt.
* `allow`: Ausnahmen – die Domain **samt Subdomains** geht als statischer `FWD`-Eintrag an den Forwarder
  `cfm-upstream` (alle Upstreams, so trägt ein Ausfall des ersten die Ausnahme nicht mit). Eine Liste mit
  Ausnahmen braucht `servers` oder `wan.dns`.
* `forward`: Domain samt Subdomains an einen anderen DNS-Server (Adresse oder Liste), z.B. die Namen eines
  anderen Standorts über ein VPN. Der Server muss Anfragen der Router annehmen.
* `log`: Abfrage-Log je Client über das Topic `dns` (ohne `packet`): `query from <Client>: #<n> <Name> <Typ>`
  und `done query: #<n> <Name> <Antwort>` (gesperrt: nur der Name, bei PTR steht dort dafür die Antwort). `memory` = Zeilen im RAM-Puffer
  `cfmdns` (0 = aus, nichts auf Platte; ansehen mit `/log/print where buffer=cfmdns`), `syslog="yes"`
  schickt dieselben Zeilen zusätzlich an den Syslog-Server aus `global.rsc` (Graylog: eigener Stream mit
  kurzer Aufbewahrung, 8.15). Daneben stehen dort `local query: #<n> <Name> <Typ>` (Abfragen des Routers
  selbst, z.B. Adlisten-Download, Update-Prüfung) und `[adlist] …` (Laden der Adlisten). Mit `packet` würde das Log etwa zehnmal so lang, deshalb nicht.
* Mehrere Router mit VRRP bekommen dieselbe Einstellung, jeder lädt die Adlisten selbst.
* `$cfmCheck` prüft Adressen, Größe, URLs, Domainnamen und die Log-Schalter und warnt bei unbekannten
  Schlüsseln. `$cfmShow host=<router>` zeigt eine Zusammenfassung. Fehlen die Einträge, räumt der nächste
  Apply Adlisten, Forwarder, FWD-Einträge und Log-Regeln wieder weg.
* `self`: DNS-Selbstbedienung (DN3.2), siehe unten.
* `records`: eigene Einträge (A, AAAA, CNAME, DN3.3), siehe unten – auch auf Geräten mit eigenem DNS-Server.
* Nicht dabei: DNSSEC-Prüfung im Router (den Upstream so wählen, dass er prüft, z.B. Quad9), Regeln je
  Client (RouterOS kennt keine), Statistik über das RAM-Log hinaus (dafür `syslog`).

**DNS-Selbstbedienung (`self`, DN3.2).** Clients sehen ihre eigenen DNS-Abfragen und schalten eine gesperrte
Domain selbst für ein paar Stunden frei – ohne zusätzlichen Dienst, alles auf dem Router:

* `zones`: Zonen, deren Clients WebFig/REST ihres Gateways erreichen (Dienst `www`, ohne Eintrag in
  `services` auf Port 80, zusätzlich zu den Management-Netzen; Firewall `input` je Zone). Ohne `zones` aus.
* `user` (Standard `dns`): gemeinsamer User der Gruppe `cfm-dns` (`read,api,rest-api` – nur lesen, kein
  Passwortwechsel). Passwort per `$cfmSecret key=user.dns value=...`, der Secret-Push setzt es auf den
  Routern; bis dahin ist der User aus.
* `name` und `addr` (nur zusammen, DN3.2.1): Anmeldung per https unter `<name>.<domain>`, `addr` ist die Adresse
  dazu (z.B. die VIP). Der Name kommt als zweiter Name ins Zertifikat der Router (`tls`, `www-ssl` in `services`,
  beim Signer `extra_names`); sobald es ihn trägt, bekommen die Zonen `www-ssl` statt `www`.
* `hours` (Standard 2, 1–168): Dauer einer Freischaltung. `deny`: Domains (samt Subdomains), die nie per
  Selbstbedienung frei werden – nur über `allow`.
* Ablauf: Der Client öffnet WebFig seines Gateways (`http://<Gateway>/`) und das Lesezeichen `cfm` →
  cfm-DNS (`tools/editor/install.html`), meldet sich als `dns` an und sieht nur die Abfragen seiner IP:
  gesperrte Namen der letzten Minuten, häufigste Abfragen, Freischaltungen. „Freischalten anfragen“
  (Name kürzbar, z.B. auf die Hauptdomain) schreibt per `/execute` den Log-Eintrag
  `cfm-dnsreq: <Domain> <IP>` und startet das Skript `cfm-dnsreq` (`dont-require-permissions`). Das legt
  einen `FWD`-Eintrag an `cfm-upstream` mit Kommentar `dnsui:tmp:<Ablauf> <IP>` an, sofort wirksam, und
  meldet `ev=dnsreq` an `notify.url` (wie DU4.1, dazu `domain`, `client`, `result`, `until`). Ein Scheduler
  (1 min) räumt Abgelaufenes weg und holt verpasste Anfragen nach.
* Admin (User mit Schreibrecht) sieht im Lesezeichen alle Clients und macht eine befristete Freischaltung
  dauerhaft (`dnsui:perm`) oder entfernt sie. Dauerhafte bleiben stehen (die GC fasst nur `cfm:` an), jeder
  Apply warnt, bis sie in `allow` stehen.
* Mehrere Router: Eine befristete Freischaltung reicht der Router sofort an die anderen Router weiter (DN3.2.1),
  nach einem VRRP-Wechsel gilt sie also weiter. Eine dauerhafte gehört in `allow`.
* Grenzen: Eine Freischaltung gilt für **alle** Clients. Die Sichtschranke wirkt nur im Browser – per REST könnte
  der User das ganze Log lesen. Ohne `name`/`addr` läuft die Anmeldung über `http`, also unverschlüsselt im VLAN. Browser mit „DNS über HTTPS“
  umgehen den Router (dann sieht er nichts). Das Lesezeichen lädt das ganze Log (RouterOS filtert REST-
  Abfragen des Logs nicht), 20 000 Zeilen ≈ 2 s auf einem CHR, 2,3 s auf einem hAP ax³ (Hardware
  2026-10-31, gemessen ohne REST); Standard alle 30 s, nur bei sichtbarem Tab.
* Fällt `self` weg, räumt der nächste Apply User, Gruppe, Skript, Scheduler und die befristeten Einträge weg.
* Bedienung im Alltag, Einrichtung Schritt für Schritt: 8.14.

**Eigene Einträge (`records`, DN3.3).** Namen, die weder aus `leases.rsc` noch aus dem Inventar kommen – ein
Server mit fester Adresse, ein Alias, ein Name samt Subdomains –, stehen einmal hier statt in der `post.rsc` jedes
Routers. cfm legt sie auf allen Routern an und auf jedem anderen Gerät, das selbst DNS beantwortet
(`/ip/dns allow-remote-requests=yes`, z.B. ein Käfig aus einer `post.rsc`; dort ab dem Apply nach dem Einschalten).

```
"records"={
  "iot-hub"="192.168.10.60";                            # A
  "nas"={"192.168.10.5";"fd00:10::5"};                    # A und AAAA (Liste: je Wert ein Eintrag)
  "wiki"="nas";                                          # CNAME auf nas.<domain>
  "dev.example"={"a"="192.168.10.7";"sub"="yes";"ttl"="1h"}  # lange Form
}
```

* Der Typ folgt aus dem Wert: IPv4-Adresse → A, IPv6-Adresse → AAAA, sonst CNAME. Ein CNAME steht allein, ohne
  weitere Einträge desselben Namens.
* Namen und CNAME-Ziele ohne Punkt bekommen die Domain aus `global.rsc` (`iot-hub` → `iot-hub.<domain>`), mit
  Punkt bleiben sie, wie sie sind.
* Lange Form: `a`, `aaaa`, `cname` (Wert oder Liste), `sub="yes"` gilt auch für alle Subdomains
  (`match-subdomain`), `ttl` als Zeit (Standard `1d`).
* Sperren gehen nicht: RouterOS nimmt `0.0.0.0` und `::` als Eintrag nicht an (`bad A data`), `$cfmCheck` meldet sie
  als Fehler. Dafür sind `adlists` da.
* RouterOS lehnt doppelte Einträge ab (`entry already exists`). Ein Name, den schon `leases.rsc` oder ein Gerät
  liefert, ist deshalb ein Fehler in `$cfmCheck`, ebenso ein Eintrag desselben Namens in einer `post.rsc`.
  **Umzug aus `post.rsc`:** den Eintrag dort im selben Release löschen, in dem er nach `records` kommt – cfm übernimmt
  das vorhandene Objekt.
* Fällt ein Eintrag weg oder schaltet ein Gerät seinen DNS-Server ab, räumt der nächste Apply ihn dort weg.

### 4.9 `authorized_keys.<user>` (optional)

Persönliche Admin-SSH-Keys **je User** (DS3.3), eine Datei je Person: `authorized_keys.alice` gilt nur
für den User `alice` aus `global.rsc` `users`. Format wie bei OpenSSH: eine Zeile je Key,
`<typ> <base64> [kommentar]`, z.B. `ssh-ed25519 AAAAC3... alice@laptop`. RouterOS kennt nur
`ssh-ed25519`, `ssh-rsa` und `sk-ssh-ed25519@openssh.com`; OpenSSH-Optionen vor dem Typ
(`command=...`, `no-port-forwarding`, …) gehen nicht; `#`-Zeilen und Leerzeilen zählen nicht.

Die Rolle `base` gleicht auf **jedem** Gerät die Keys jedes Users ab, für den es eine Datei gibt:

* Die Datei ist der **vollständige Sollzustand** dieses Users: Fehlende Keys legt `base` an, alle
  übrigen Keys des Users entfernt es – auch von Hand hinzugefügte.
* **Entzug** eines Keys: Zeile löschen + `$cfmRelease`. **Alle Keys einer Person entziehen:** die
  Datei leeren (nur Kommentare stehen lassen) + `$cfmRelease`.
* **Ohne Datei bleiben die Keys eines Users unangetastet.** Eine gelöschte Datei entzieht also
  nichts – erst leeren, ausrollen, dann löschen.
* Abgleich über den **Fingerprint**: Jeder Key wird angelegt und sofort wieder entfernt, wenn der
  User ihn schon hat. Es gibt nie einen Moment ohne Key, und Log/Status zählen nur echte
  Änderungen (`neu: /user/ssh-keys alice …`, `entfernt: …`). Scheitert ein Key (z.B. ein Typ, den
  RouterOS nicht kennt), entfernt `base` für diesen User nichts und warnt.
* Im Probelauf (`$cfmPlan`) kann RouterOS keinen Fingerprint berechnen, ohne den Key anzulegen –
  dort vergleicht `base` näherungsweise über den Kommentar (`Admin-SSH-Keys alice: 1 neu,
  0 entfernt`).

Die frühere gemeinsame Datei `authorized_keys` für alle User (DS3.2) gilt nicht mehr; `tools/upload-seed.sh`
lädt sie nicht hoch, der Manager liest sie nicht. Umstellen: Keys je Person nach `authorized_keys.<user>`
verschieben, hochladen, die alte Datei auf dem Manager löschen (`/file/remove cfm/work/authorized_keys`), dann
`$cfmRelease`. Die Keys, die schon auf den Geräten sind, bleiben dabei stehen (gleicher Fingerprint).

Das ist eine **Zusatzoption**, kein Ersatz für das Passwort: `$cfmSecret key=user.<name> value=…`
gilt unabhängig davon weiter. Aber: Hat ein User einen Key, lehnt RouterOS **SSH**-Anmeldungen
dieses Users per Passwort ab (`/ip/ssh always-allow-password-login=no`, Werkseinstellung) – nur
Winbox und WebFig gehen weiter mit Passwort. Auch kein Ersatz für die Geräteschlüssel der Rolle
`manager` (`cfm`/`cfmd-<name>`) – die sind Maschinen-Identität für Push/Pull, hier geht es um
menschliche Admins.

`$cfmCheck` prüft das Zeilenformat (Typ, Base64-Teil) und warnt bei einer Datei für einen User,
der nicht in `users` steht. Editor-Sicherungen (`authorized_keys.alice~`) lädt
`tools/upload-seed.sh` nicht hoch.

### 4.10 `meta/inventory.rsc`

`"<name>"={"serial"=…;"role"=…;"ring"=0|1|2;"ip"=<MGMT-IP>}`. `$cfmEnroll` und `$cfmRegister`
pflegen die Datei selbst, du kannst sie aber auch direkt editieren (wirkt sofort).

### 4.11 `hosts/<name>.rsc`

| Schlüssel | Bedeutung |
|---|---|
| `ports` | Port → Profil. Ändert ein Release `pvid` oder `frame-types` eines Bridge-Ports mit `hw=yes`, schaltet der Apply ihn danach einmal kurz aus und ein, damit der Switch-Chip den neuen Stand übernimmt (DP1.5); am Port zum Manager bzw. Gateway nur eine Warnung (`cfm-SYS019`) – dann von Hand aus/ein |
| `portDefault` | Profil für alle nicht genannten Ethernet-Ports |
| `bonds` | Link-Bündel (DP2.1): `{"bond1"={"slaves"="sfp-sfpplus1,sfp-sfpplus2"}}`, optional `"mode"` (`802.3ad` = LACP, Standard, oder `active-backup` mit `"primary"=<slave>`) und `"hash"` (Standard `layer-2-and-3`); LACP mit `lacp-rate=1sec`. Das Profil des Bonds steht unter `ports` (`"bond1"="trunk"`), Einträge der Slaves unter `ports`/`portDefault` gelten nicht. MLAG über zwei Switches: `mlag.rsc` |
| `stpPrio` | RSTP-Priorität der Bridge (z.B. `"0x4000"` für den Core) |
| `portSwitch` | umschaltbarer Port (DP1.4), z.B. Dockingstation: `{"dock"={"port"="ether5";"alt"="access:175";"button"="reset"}}`. Normal gilt das Profil aus `ports`/`portDefault`; die Skripte `cfm-port-dock-alt`, `-normal` und `-toggle` (Terminal: `/system script run cfm-port-dock-toggle`) schalten nur diesen Port in Sekunden um, ohne Release, und trennen danach den Link für 3 s (das Gerät am Port holt eine neue Adresse); jeder Apply behält den Zustand (`<cfm>/port-dock.txt`). `button="mode"` bzw. `"reset"`: der Mode- bzw. Reset-Taster des Geräts startet `-toggle` bei kräftigem Druck – normaler Druck löst am hAP be³ Media nichts aus, auch kräftiger nicht immer, ohne Rückmeldung; mit Rückmeldung aus Home Assistant schalten: 6.9 (ein Eintrag je Gerät; beim Einschalten gehalten setzt der Reset-Taster weiter zurück). Die Belegung von Hand nur zusammen mit `hold-time` ändern, sonst wirkt sie nicht (ROUTEROS-QUIRKS). Im alt-Zustand fehlen dem Port die übrigen VLANs – z.B. MGMT für den Admin-Laptop am Dock (Rückfall WLAN/Konsole). Entfernen: Eintrag löschen, Release |
| `stp` | `"none"` schaltet RSTP auf der Bridge ab – für Router/Manager in einer VM mit einer Karte je VLAN (siehe DP1.2). `$cfmCheck` warnt dann bei zwei Ports im selben VLAN oder mehreren Trunks. |
| `igmp`, `dhcpSnoop` | nur Rolle `switch`: IGMP-Snooping, DHCP-Snooping (Trunks = trusted) |
| `routerId` | nur Rolle `router`: 1–4, schaltet VRRP ein (kleinere Zahl = höhere Priorität) |
| `wan` | nur Rolle `router`: `{"if"="vlan20";"gw"=…;"dns"=…}` oder `{"if"="ether1";"dhcp"="yes"}`, optional `"addr"` und `"ntp"` (Zeitquelle des Routers, Text oder Liste, DN2.1). Ohne `ntp` gilt `dns` auch als NTP-Server, ohne beide `0.pool.ntp.org`/`1.pool.ntp.org`; mit `dhcp` kommt der NTP-Server der DHCP-Antwort dazu. IPv6 (DR5.1, 8.24): `"dhcp6"="yes"` holt ein Präfix per DHCPv6-PD vom Upstream, `"gw6"` = IPv6-Gateway für die Route `2000::/3` (bei festem Präfix) |
| `links` | erwartete Verkabelung für `$cfmLinks`: `{"ether1"="rtr1:ether2";"ether8"="-"}` (Gerät:Port, nur Gerät oder `-` für „hier hängt nichts“) |
| `cpuVlans` | nur Nicht-Router: VLANs, in denen die Bridge (CPU) getaggt bleibt, z.B. `{165;175;177}` – für eigene VLAN-Interfaces aus der `post.rsc` oder eines Bestandsgeräts, das noch selbst routet (7.3). MGMT ist immer dabei |
| `gw`, `dns`, `ntp` | nur Nicht-Router: Default-Route, DNS- und NTP-Server statt MGMT-Gateway bzw. `dns`/`ntp` aus `global.rsc` – für ein Gerät, das selbst das MGMT-Gateway ist, oder einen eigenen Ausgang (z.B. ein NAT-Käfig direkt über den Internet-Router). `ntp` auch als Liste. Mit eigenem `gw` und WireGuard-Peers zusätzlich die Route ins WG-Netz über das MGMT-Gateway (DR4.2) |
| `bridgeFrames` | `"admit-all"`: die Bridge (CPU) nimmt weiter ungetaggte Frames an, statt nur getaggte – für eine Adresse direkt auf der Bridge (VLAN 1), die erhalten bleiben soll |
| `location` | SNMP-Standort dieses Geräts (sysLocation, z.B. `"Keller, Rack 1"`), sonst `snmp.location` aus `global.rsc` |
| `capsmanRadios` | nur auf dem CAPsMAN: `"yes"` provisioniert dessen eigene Radios über den eigenen CAPsMAN – dieselben SSIDs, Pins (`radios` mit der Identity des CAPsMAN) und Namen wie bei den APs (DW1.7). Neu provisioniert nur bei geänderten WLAN-Daten (kurzer Aussetzer der eigenen Radios); wieder `"no"` bzw. weglassen setzt die Radios zurück. Bei einem Neustart des Geräts provisioniert RouterOS die eigenen Radios selbst wieder, ohne den cfm-Agent (vor der ersten SSH-Verbindung des Agents im Log, DW1.7) – kein Unterschied zu echten CAPs. Client-Test und FT-Roaming zu den CAPs bestanden (hAP be³ und CRS418, DW1.7) |

Im Hostfile darfst du auch zentrale Daten gezielt überschreiben, etwa
`:global cfmVlans; :set ($cfmVlans->"119"->"l3") "no"`.

---

## 5. Rollen

| Rolle | Konfiguriert |
|---|---|
| `base` (immer) | Identity; Bridge mit VLAN-Filtering; Ports nach Profil; Bridge-VLAN-Tabelle; MGMT-VLAN, -IP, Route, DNS, NTP; IP-Dienste nur aus MGMT, `mgmtExtra` und dem WireGuard-Subnetz; SSH-Härtung; Zeitzone, Syslog (`syslogFormat`), SNMPv3 nur lesend für LibreNMS (`snmp`, DU4.3), RAM-Log ohne `system,info` (`logMemory`, DU3.2); Admin-Benutzer (bis zum Secret-Push deaktiviert); Werks-User `admin` abschalten; minimale Firewall (Nicht-Router) und IPv6-input-Firewall (alle Geräte); Nachbarsuche (LLDP) auf allen Bridge-Ports; Firmware-Auto-Upgrade (passt die RouterBOARD-Firmware nicht zur RouterOS-Version, flasht der Agent sie und startet einmal neu); persönliche Admin-SSH-Keys aus `authorized_keys.<user>` (optional); Bonds aus dem Hostfile (DP2.1), MLAG aus `mlag.rsc` (DP2.2); Filter isolierter VLANs an den Client-Ports (DP3.1); umschaltbare Ports (`portSwitch`, Skripte `cfm-port-<name>-…`, DP1.4); Zertifikat für `www-ssl`/`api-ssl` (`tls`, DS3.6, 8.20); Lese-User für die API (`capsmanApi`, Gruppe `cfm-api`) auf CAPsMAN, Managern und Geräten mit `portSwitch` (6.7, 6.10); Agent |
| `switch` | IGMP-Snooping, DHCP-Snooping (Trunks, Bonds und MLAG-Peer = trusted; bewusst schlank, Ports erledigt `base`) |
| `ap` | CAP des CAPsMAN (Adresse und Name aus dem Manifest, DW1.5); erneuert die CAPsMAN-Zertifikate nach einem Umzug oder bei einem fremden CAPsMAN; lokaler Fallback: jedes Radio trägt eine Kopie der `master`-SSID (`capsman-or-local`, PSK per Secret-Push, DW1.6); lokale Datapaths `cfm-cap` (virtuelle APs), `cfm-<master>` (Radios) und `cfm-mld` (MLO bei Wi-Fi 7); WLAN-Interfaces isolierter VLANs in der Liste `cfm-iso` (DP3.1); weitere SSIDs mit `fallback="yes"` auch im Fallback (eigene lokale virtuelle APs `fb-<schlüssel>-<Radio>`, geschaltet vom Skript `cfm-fallback` alle 10 s, das auch `cfm-iso` in jedem Takt abgleicht, DW1.12/DW1.12.2); schaltet `slaves-static` ab und räumt dessen Reste ab (TODO 85); Band je AP aus (`radios` `"off"`, DW3.7); Warnung bei `wifi-qcom-ac` |
| `capsman` | komplette CAPsMAN-Konfiguration aus `wifi.rsc` inkl. PPSK, Kanal-Pools, Pinning und Kanal-Neuwahl; Dienst im MGMT-VLAN – eingeschaltet erst, wenn die PSK der `master`-SSID gesetzt ist (DW1.5). Genau ein Gerät; ohne übernimmt der Primary-Manager; mit Hostfile `capsmanRadios="yes"` auch die eigenen Radios (DW1.7); Provisioning mit festen Interfaces (DW4.2); Schalt-Skripte für SSIDs mit `switch` (DW4.1, 6.8); Skripte `cfm-reprov` (veraltete CAPs) und `cfm-reprov-all` (alle Radios) zum Neuprovisionieren (DW4.3, DW4.3.1); Wi-Fi 7 je AP und Band (`be`, DW3.11) und MLO je SSID (DW2.3.1; die eigenen Radios des CAPsMAN vorerst ohne, DW2.3.2); WLAN-Debug-Log (`wifiDebug`, DU3.5) |
| `router` | VLAN-Interfaces und Adressen; VRRP (optional) mit DHCP nur auf dem Master, die VRRP-Interfaces in den Zonen-Listen; Zonen-Listen; Firewall als geordneter Block mit den Chains `local-input`/`local-forward` für eigene Regeln (DNS, DHCP und NTP der Router aus allen Zonen, bei einem WAN in einem cfm-VLAN auch aus dessen Netz, DR3.1); DNS (Upstream, Adlisten, Ausnahmen, Weiterleitungen und Abfrage-Log aus `dns.rsc`, DN3.1; Selbstbedienung mit User, Skript `cfm-dnsreq` und WebFig-Zugang aus `self.zones`, DN3.2); NTP-Server für alle Zonen (die eigene Zeit aus `wan`: `ntp`, sonst `dns`, sonst pool.ntp.org, DN2.1); NAT nur für gekennzeichnete Policy-Ziele; `notrack` für Verkehr ins Internet bei `asymRouting` (DR3.2); Freigabelisten (`allow`); feste DHCP-Leases aus `leases.rsc` und DNS-Namen `<name>.<domain>` für Leases und aufgenommene Geräte (DN1.1); DNS-Umleitung für Zonen ohne Internet; Update-Server-Adressliste; auf Switches mit L3-Hardware-Offloading (CRS3xx/5xx) schaltet sie das Routing im Switch-Chip ab (sonst umgeht es die Firewall, und VRRP funktioniert nicht); WireGuard-Fernzugang für Admins aus `wireguard.rsc` (optional, 8.8) |
| `manager` | Manager-Funktionen (Skripte `cfm-mgr` und `cfm-mgr-<modul>`, nach dem Start geladen von `cfm-mgr-boot`, DM2.1.1); SFTP-Gruppe der Geräte; Adresse und DHCP im Onboarding-VLAN; CAPsMAN nur, solange kein Gerät die Rolle `capsman` hat; Scheduler `cfm-mgr-tick` (alle `mgrTick`) und `cfm-mgr-onb-tick` (Onboarding, jede Minute), die nicht gleichzeitig arbeiten (DM2.2); auf dem Primary je nach `global.rsc` die User `cfm-cert` (`tls`, Skript `cfm-cert-pull`, 8.20), `cfm-netbox` (`netbox`, Skript `cfm-netbox-run`, 8.21) und `cfm-lease` (`lease`, Skript `cfm-lease`, 8.22) sowie auf dem Primary der Flottenzustand im Skript `cfm-fleet` (DU4.5, 6.10) |
| `manager-backup` | wie `manager`, aber ohne CAPsMAN, spiegelt den Primary, Releases gesperrt; die SFTP-User der Geräte liegen gesperrt bereit (Geräte ziehen erst nach `$cfmPromoteManager` von hier, DS2.5); bis dahin weist er SSH von Geräte-Adressen per TCP-Reset ab, damit ein Ausfall des Primary kein `login failure` je Agent-Lauf erzeugt (Liste `cfm-bkssh`, DS2.5.1) |

Eigene Firewall-Regeln gehören auf allen Geräten in die Chain `local-input`, auf Routern
zusätzlich `local-forward`, zum Beispiel per `hosts/<name>.post.rsc`. Sie greifen vor dem finalen
Drop.

---

## 6. Inbetriebnahme

**Auf deinem Admin-Rechner** (Linux oder macOS; die Werkzeuge in `tools/` laufen dort, nicht auf
den Geräten) brauchst du:

| Software | wofür |
|---|---|
| bash | `upload-seed.sh`, `pull-site.sh` |
| OpenSSH (`ssh`, `sftp`) und ein SSH-Key am Manager | Upload und Pull per Batch-SFTP, das kein Passwort abfragen kann (6.2) |
| Python 3, nur Standardbibliothek | `new-site.py` (6.1), `rsc-check.py`; `upload-seed.sh` wählt damit die Feature-Module, die die Site braucht (`feature-module.py`, DG4.6) – ohne Python lädt es alle hoch |
| Git | Repo holen und aktualisieren |

Python-Pakete außerhalb der Standardbibliothek braucht kein Werkzeug. Eigene Voraussetzungen haben nur
optionale Werkzeuge: `wg-client-setup.sh` braucht NetworkManager (`nmcli`, 8.8), das Testlabor QEMU (12). Auf
den Geräten und dem Manager läuft nur RouterOS. Einzelheiten zu jedem Werkzeug: [tools/README_de.md](../../tools/README_de.md).

### 6.1 Vorlage anpassen

Lege deine Standortdaten als privates Overlay an; Git ignoriert die Verzeichnisse `site/` und
`site-*/`. Am einfachsten geht das mit dem **Konfigurations-Wizard** (6.11): `tools/wizard/site-wizard.html` im
Browser öffnen, Netz, Geräte, Verkabelung und WLAN eingeben, das ZIP herunterladen und im Wurzelverzeichnis des Repos
auspacken. Er schreibt die ganze Site samt Hostfiles und einen Onboarding-Plan (`ONBOARDING.md`), der die
Abschnitte 6.2 bis 7.3 für deine Geräte in der richtigen Reihenfolge zusammenfasst; Python braucht er nicht.
Ohne Wizard legt `tools/new-site.py` das Overlay aus den Beispieldaten an, setzt Manager-Name, Uplink,
Admin-User und Management-Zugang ein und schreibt dazu eine `STAND.md` und einen
`bootstrap-manager.rsc` mit ausgefülltem Kopf:

```bash
tools/new-site.py site --name cm1 --uplink ether1 --user <your-user> --mgmt-extra <admin-pc>/32
```

Die mitgelieferten Beispiele sind ein fiktives Netz (VLAN 10, 192.168.10.0/24), keine fertige
Konfiguration: Arbeite die nächsten Schritte in der `STAND.md` ab (Adressen, Inventar, Hostfiles,
WLAN). So bleiben deine Daten aus dem Repo, und neue Versionen des Frameworks lassen sich einfach
übernehmen. Die `STAND.md` begleitet die Site danach weiter: oben der aktuelle Stand, dann ein
Logbuch (neueste Einträge oben), die nächsten Schritte und offene Punkte; ausführliche Analysen
gehören in eine `BEFUNDE.md` daneben. `tools/upload-seed.sh` lädt aus dem Overlay nur die Daten
(`*.rsc`, `authorized_keys.<user>`, `hosts/`, `meta/` …); Notizen wie diese oder eigene CSV-Listen bleiben
lokal. Die Site-Daten lädt es nur beim ersten Aufsetzen (`--seed-inventory`) oder mit `--site` hoch;
danach führt sie der Manager, und ein normaler Upload bringt nur neuen Framework-Code (DT2.2, 8.1). Die Bootstrap-Datei
gehört nicht nach `work/` (das wird an die Flotte verteilt), sondern ins Wurzelverzeichnis des
Geräts – `--bootstrap <datei>` nimmt sie beim selben Aufruf mit, ohne Pfad die
`bootstrap-manager.rsc` aus dem Overlay.

### 6.2 Primary-Manager

1. Den Manager mit einem Port an einen Trunk hängen, der das MGMT-VLAN tagged führt.

   **Manager in einer VM:** Eine Karte je VLAN (`vport:<vid>`) und `stp="none"` im Hostfile (DP1.2).
   Der Reset im Bootstrap nummeriert die Karten neu – die Zuordnung danach über die MAC-Adressen
   prüfen, nicht über die Reihenfolge. Das MGMT-VLAN kommt an einer solchen Karte ungetaggt an, der
   Bootstrap legt es aber getaggt auf den Uplink: Der Manager ist über seine MGMT-IP deshalb erst
   nach dem ersten Apply erreichbar, bis dahin über die Konsole des Hosts.
2. Die Vorlage hochladen, beim ersten Mal mit dem Inventar:
   ```bash
   tools/upload-seed.sh admin@<current-manager-ip> --overlay site --seed-inventory
   ```
   Danach lebt das Inventar auf dem Manager (`$cfmRegister` und `$cfmEnroll` pflegen es). Spätere
   Uploads ohne `--seed-inventory` lassen es unangetastet, damit echte Seriennummern und Ringe nicht
   auf die lokale Vorlage zurückfallen; mit `--seed-inventory` bricht das Skript ab, sobald auf dem
   Gerät echte Seriennummern stehen (`--force` überschreibt trotzdem). Geht das Inventar doch
   verloren, holt `$cfmEnroll name=<name> ip=<ip> role=<rolle> ring=<n>` die Seriennummer vom Gerät
   zurück – sonst findet es sein Manifest nicht mehr, das unter der Seriennummer liegt. Jede Datei
   geht einzeln mit bis zu drei Versuchen hinüber; scheitert eine, bricht das Skript mit einer
   Meldung ab. Das Skript braucht einen SSH-Key (Batch-SFTP fragt kein Passwort ab).
3. In `bootstrap/bootstrap-manager.rsc` den Kopf anpassen (`myname`, `ip` = `managers[0]`,
   `uplink`, `mv`, `gw`, `admin`, `role`), die Datei als `bootstrap-manager.rsc` ins
   Wurzelverzeichnis hochladen (oder gleich mit dem Seed: eine Kopie im Overlay und
   `tools/upload-seed.sh … --bootstrap`) und im Terminal ausführen:
   ```
   /import bootstrap-manager.rsc
   ```
   Mit `clean="yes"` (Standard) setzt sich das Gerät zuerst auf eine leere Config zurück, damit
   keine Reste der Werks- oder CAPs-Config bleiben, startet neu und führt den Bootstrap danach
   selbst aus. Die hochgeladenen Dateien, User, Passwörter und SSH-Schlüssel bleiben erhalten
   (`keep-users`), die SSH-Sitzung bricht ab. Nach dem Neustart ist der Manager über seine MGMT-IP
   am Uplink erreichbar; den Rest erledigt der Bootstrap als User cfm, sobald RouterOS
   hochgefahren ist. Den Fortschritt zeigt `/log print where message~"^cfm-"`, am Ende steht
   `cfm-BST025 Primary-Manager bereit`. Scheitert der Bootstrap, steht der Grund dort
   (`cfm-BST023 Bootstrap fehlgeschlagen: …`); nach der Korrektur mit `clean="no"` erneut importieren.
   In `post` kannst du Befehle eintragen, die direkt nach dem Reset laufen, z.B. einen
   zusätzlichen Zugang; ein Fehler darin gibt nur eine Warnung im Log. Auf einem Gerät, das
   schon Manager ist, verweigert der Bootstrap den Reset; `clean="no"` baut auf der vorhandenen
   Config auf. Der Bootstrap richtet den MGMT-Zugang und den Manager-Schlüssel ein, erzeugt
   Release v1 und nimmt den Manager selbst als Gerät auf. Nach wenigen Minuten meldet
   `$cfmStatus` ihn mit v1.
4. **Manager mit PoE-Eingang nur an ether1** (z.B. hAP ax³): Starte ihn im CAPs-Modus
   (Reset-Taster beim Einstecken des PoE-Kabels halten, bis die LED nach etwa 10 s dauerhaft
   leuchtet). Dann ist ether1 ohne Firewall erreichbar, per DHCP aus deinem Netz oder mit Winbox
   über die MAC-Adresse. Seed und Bootstrap hochladen, `uplink "ether1"` lassen und importieren;
   der Reset entfernt die CAPs-Config wieder.

### 6.3 Secrets setzen

Im Terminal des Managers laden die Befehle mit `/system script run cfm-mgr`. Dann:

```
$cfmSecret key=user.netadmin value="…"      # für jeden Benutzer aus global.rsc users
$cfmSecret key=psk.main value="…"        # für jede SSID aus wifi.rsc
$cfmSecret key=vaultpw value="…"         # Passwort des verschlüsselten Vault-Backups
$cfmSecret key=snmp.auth value="…"       # nur mit snmp in global.rsc: SNMPv3-Passwörter (je mind. 8 Zeichen)
$cfmSecret key=snmp.priv value="…"
```

Bewahre `vaultpw` getrennt und sicher auf (Passwortmanager). Ohne es ist das Vault-Backup im
Notfall wertlos. Der Manager verteilt die Secrets automatisch, sobald ein Gerät „ok“ meldet.
Einen CAPsMAN, den `$cfmPush` (auch der eines Releases) angestoßen hat, fragt er danach alle 30 s ab
(Scheduler `cfm-mgr-follow`, höchstens 10 min): Legt der Apply eine neue Master-SSID an, schaltet er den
CAPsMAN aus, bis ihre Passphrase da ist – der Secret-Push folgt dann gleich, nicht erst mit dem nächsten
Manager-Tick. Schaltet der Push den CAPsMAN wieder ein und hat er eigene Radios, stößt er dort einen
erzwungenen Apply an, der sie mit allen SSIDs provisioniert.

Sobald dein Benutzer auf einem Gerät aktiv ist, schaltet cfm dort den Werks-User `admin` ab
(`adminUser`). Arbeite am Manager deshalb mit deinem eigenen Benutzer: Die Rolle `manager`
hinterlegt den Manager-Schlüssel auch für die Benutzer aus `users`, alle `$cfm…`-Befehle
funktionieren damit unverändert.

### 6.4 Reihenfolge der Geräte

1. **Router/Core zuerst.** Er stellt Gateway, DNS und NTP im MGMT-Netz und den Internetzugang
   für RouterOS-Updates beim Onboarding bereit.
2. **Switches entlang des Pfads**, damit MGMT- und Onboarding-VLAN überall ankommen.
3. **Backup-Manager** (Rolle z.B. `switch,manager-backup`), anschließend `managers` in
   `global.rsc` prüfen und releasen.
4. **CAPsMAN** (Rolle `capsman`, z.B. `switch,capsman`) – am besten ein Gerät ohne VM darunter;
   ohne übernimmt der Primary-Manager (6.6).
5. **APs.**

Der Onboarding-Plan des Wizards (6.11) folgt dieser Reihenfolge und berücksichtigt die Verkabelung: Ein Gerät kommt
nie vor dem Gerät, an dem es hängt.

### 6.5 Git-Sicherung (optional)

Anleitung im Kopf von `tools/git-host/cfm-git-sync`. Kurz: Linux-Host mit User `cfm`, Forced
Command für den Manager-Schlüssel, am Manager ein Lese-User `cfm-git` mit dem Schlüssel des
Git-Hosts, in `global.rsc` `hook` setzen und die Host-IP in `mgmtExtra` aufnehmen. Gesichert
werden Arbeitsstand, Metadaten, Archiv, Geräte-Exporte und das verschlüsselte Vault-Backup
(`vault/*.bak`), bei jedem Release, Rollback, Onboarding und bei neuen Exporten.

### 6.6 CAPsMAN auf ein eigenes Gerät legen oder umziehen

Der CAPsMAN ist ein eigener Dienst (Rolle `capsman`, DW1.5), unabhängig vom Config-Manager. Die APs
erfahren über ihr Manifest (Feld `cm`), wo er läuft; wandert die Rolle, folgen sie beim nächsten
Lauf, erneuern ihre CAPsMAN-Zertifikate und verbinden sich neu. Den kurzen Abriss überbrücken
sie mit ihrer lokalen Kopie der `master`-SSID (DW1.6).

1. Alle Geräte auf einem Stand mit DW1.5/DW1.6 (Release, alle Ringe). Einträge `caps-man-names` in
   `hosts/*.post.rsc` entfernen, sie würden die Namen aus dem Manifest überschreiben.
2. Rolle vergeben: `$cfmEnroll name=<gerät> ip=<mgmt-ip> role=<bisher>,capsman`. Das nimmt das
   Gerät mit neuer Rolle neu auf (neuer Geräteschlüssel, Agent neu, erster Lauf) und baut die
   Manifeste aller Geräte neu – ab da zeigen sie auf den neuen CAPsMAN. `$cfmCheck` lehnt zwei
   CAPsMAN-Geräte ab.
3. Zuerst den neuen CAPsMAN anwenden lassen: `$cfmPush host=<gerät>`. Er bleibt aus, bis die
   Passphrasen da sind – sofort nachschieben: `$cfmSecretPush host=<gerät>` (sonst im nächsten Tick).
4. Die APs und den bisherigen CAPsMAN anstoßen: `$cfmPush host=<ap>` bzw. `$cfmPush ring=…`.
   Der alte CAPsMAN schaltet sich ab und räumt seine WLAN-Profile weg.
5. Prüfen: auf dem neuen CAPsMAN `/interface/wifi/print` (je AP dynamische Interfaces
   `<AP>-2g`/`-5g`, DU2.1; vor der ersten Provisionierung `cap-wifiN`), auf einem AP
   `/interface/wifi/cap/print` (`current-caps-man-identity`).

Fällt der CAPsMAN länger aus, genauso auf ein anderes Gerät verschieben.

Hat das CAPsMAN-Gerät eigene Radios, funken sie mit `capsmanRadios="yes"` in seinem Hostfile mit
(DW1.7). Zieht der CAPsMAN um, den Schalter im Hostfile des alten Geräts entfernen (setzt dessen
Radios zurück) und beim neuen setzen.

### 6.7 Clients je AP in Home Assistant (DU2.1)

Die Registration-Tabelle des CAPsMAN zeigt alle Clients aller APs. Für einen Monitoring-Host (z.B.
Home Assistant) öffnet cfm dort die RouterOS-API, nur lesend und nur für dessen Adresse (ohne Home
Assistant: Lesezeichen „cfm-Monitor“, 8.10):

1. `global.rsc`: `"capsmanApi"={"from"={"<ip-des-HA>/32"};"user"="homeassistant";"ssl"="yes"}`, Passwort in
   den Vault: `$cfmSecret key=user.homeassistant value=…`, `$cfmRelease` (bzw. Ringe durchlaufen lassen).
   Der CAPsMAN bekommt Dienst `api-ssl` (8729, nur diese Adresse), Gruppe `cfm-api` (`read,api,test`),
   den User und eine Freigabe in `local-input`; der Secret-Push setzt das Passwort und schaltet ihn ein.
   **Verschlüsselung (DU2.1.1):** Mit `"ssl"="yes"` läuft der Login über TLS. Das Zertifikat kommt aus `tls`
   (8.20), wenn dort `api-ssl` unter `services` steht; sonst legt jedes Gerät ein selbstsigniertes `cfm-api` an
   (EC P-256, 10 Jahre, Fingerprint im Log `cfm-SYS023` und unter `/certificate print detail where name=cfm-api`).
   Ohne `ssl` (Stand vor 1.0) öffnet cfm wie bisher die API ohne TLS auf 8728 – das Passwort geht dann beim Login
   im Klartext durchs Netz, `$cfmCheck` warnt (`cfm-CHK246`). Übergang: `"plain"="yes"` hält 8728 neben api-ssl
   offen, bis alle HA-Zugänge umgestellt sind; die Vorlage setzt `"plain"="no"`.
   Dasselbe bekommen Geräte mit `portSwitch` im Hostfile, damit HA den Port schalten kann (DP1.4.1, 6.9).
2. Liegt HA außerhalb des MGMT-VLANs, gibt die Rolle `router` den Weg von `capsmanApi.from` in die
   MGMT-Zone auf dem API-Port frei (Firewall-Block; dort öffnen nur CAPsMAN und Geräte mit `portSwitch` die
   API). Ein Router ohne Rolle `router` (Bestandsgerät, das noch selbst routet) braucht die Freigabe in
   seiner `post.rsc`:
   ```
   :global cfmG; :global cfmNet; :global cfmBlock
   :local capi ($cfmG->"capsmanApi")
   :local fl ({})
   :if ([:typeof $capi] = "array") do={
     :local port [:tostr ($capi->"port")]
     :if ([:len $port] = 0) do={ :set port "8728" }
     :if ([:tostr ($capi->"ssl")] = "yes") do={ :set port "8729"; :if ([:tostr ($capi->"plain")] = "yes") do={ :set port "8728,8729" } }
     :local mn ([$cfmNet [:tostr ($cfmG->"mgmtVlan")]]->"net")
     :foreach a in=($capi->"from") do={
       :set ($fl->[:len $fl]) ({"chain"="forward";"action"="accept";"protocol"="tcp";"src-address"=$a;"dst-address"=$mn;"dst-port"=$port}) }
   }
   $cfmBlock m="/ip/firewall/filter" k="capifwd" l=$fl
   ```
   Ein neuer Regelblock steht ganz oben in `/ip/firewall/filter`, also vor eigenen Sperrregeln.
3. In HA die Integration einrichten: Host = MGMT-IP des CAPsMAN, Port 8729 mit SSL (ohne `ssl`: 8728 ohne SSL),
   User/Passwort wie oben. „SSL-Zertifikat überprüfen“ nur mit einem Zertifikat aus `tls` und dem Namen
   `<name>.<domain>` als Host; beim selbstsignierten `cfm-api` aus. Zieht der CAPsMAN um, dort die Adresse ändern (die Freigaben ziehen selbst mit).

### 6.8 SSID per Home Assistant schalten (DW4.1, DW4.2)

Eine selten gebrauchte SSID (z.B. Gast) kostet auf jedem Kanal Airtime für ihre Beacons. Mit
`"switch"="off"` an der SSID in `wifi.rsc` (optional `"autoOff"="50h"`) bekommt der CAPsMAN:

* feste WLAN-Interfaces: Die Provisioning-Regeln legen die Interfaces der APs fest an
  (`action=create-enabled`, DW4.2; mit `capsmanRadios` auch die der eigenen Radios), die schaltbare SSID
  steht immer darin. Anders als dynamische lassen sich feste Interfaces einzeln ab- und anschalten;
* die Skripte `cfm-ssid-<key>-on` und `cfm-ssid-<key>-off`: Sie schalten nur die Interfaces der SSID an
  bzw. ab (Konfiguration `cfm-<key>` bzw. `cfm-<key>-<Band>g`), die übrigen SSIDs senden weiter, neu
  provisioniert wird nichts. `dont-require-permissions` ist gesetzt: Der API-User aus 6.7 (Gruppe
  `read,api,test`) darf sie starten, ohne selbst schreiben zu dürfen;
* den Zustand in `<cfm>/ssid-<key>.txt` (`on <Ablauf>` bzw. `off`). Jeder Apply übernimmt ihn und setzt
  ihn an den Interfaces durch (der Probelauf meldet `SSID …: Interface … wuerde geschaltet`), ein Release
  schaltet die SSID also nicht zurück; ohne Datei gilt der Grundzustand aus `switch`. Die Regeln ändern
  sich beim Schalten nicht, der nächste Apply sieht darin keine Änderung;
* das Skript `cfm-ssid-check` (Scheduler alle 10 min): Es schaltet nach `autoOff` ab, setzt den Zustand
  an den Interfaces durch – auch an denen eines neu aufgenommenen AP, die eingeschaltet entstehen; dort
  sendet eine ausgeschaltete SSID also bis zu 10 min – und hält die Variable `:global cfmSsid<key>`
  (`on`/`off`) für die Konsole. Für HA taugt sie nicht: Die API zeigt `/system/script/environment` nur
  Usern mit `write` und `policy` (auch mit 7.25rc1). Ein über die API gestartetes Skript ändert sie
  unter 7.24.5 nicht, dann folgt sie erst mit dem nächsten `cfm-ssid-check`; ab 7.25 setzt es sie gleich.

Fällt `switch` an einer SSID weg, schaltet der nächste Apply ihre Interfaces ein und löscht die
Zustandsdatei.

**CAPs nach einer Regeländerung neu provisionieren (DW4.3):** Ändern sich die Konfigurationen in den
Regeln (neue SSID, Aufteilung nach Band, neuer Pin), behalten die festen Interfaces der CAPs die alten,
bis ihr Radio neu provisioniert wird. Der Apply provisioniert nur die eigenen Radios des CAPsMAN. Er
erkennt veraltete CAP-Radios und warnt (`CAP-Radio … veraltet`, im Probelauf als `WARNUNG`). Dann zu
einer ruhigen Zeit am CAPsMAN `/system/script/run cfm-reprov`. Das Skript provisioniert die betroffenen
APs nacheinander (je etwa 3 s ohne WLAN, 30 s Abstand) und setzt danach gleich den Schaltzustand durch:
Neu provisionierte feste Interfaces entstehen eingeschaltet, auch die einer ausgeschalteten SSID.

**Alle neu provisionieren (DW4.3.1):** Manches sieht die Prüfung nicht, vor allem das Umschalten von MLO
(`multi-link-mode` der Regeln; `cfm-reprov` meldet dann „keine veralteten CAPs“). Dafür
`/system/script/run cfm-reprov-all`: alle CAPs, die gerade am CAPsMAN hängen, nacheinander wie oben, mit
`capsmanRadios` zuletzt auch die eigenen Radios. Im Log `cfm-XRP005:<n> reprov-all: … CAPs … neu provisioniert`.

In HA: **Anleitung [home-assistant.md](home-assistant.md)**, ein `command_line`-Schalter mit dem
Hilfsskript `tools/home-assistant/cfm_ssid.py` (nur Python-Standardbibliothek). Es startet die
Skripte per API (`/system/script/run` mit `number=cfm-ssid-guest-on`) und liest den Zustand mit den
Rechten aus 6.7 an den WLAN-Interfaces (`on`, solange ein Interface mit der Konfiguration der SSID
eingeschaltet ist), den Ablauf aus der Datei, auf Wunsch die eingebuchten Clients (Registrierungstabelle,
Hostname und IP aus den DHCP-Leases des CAPsMAN). Die Taster der Integration „Mikrotik Router“
schalten auch, kennen aber keinen Zustand. Jede Abfrage ist eine API-Anmeldung mit zwei Log-Zeilen
am CAPsMAN – Abfrageintervall nicht unter 5 min.
Von Hand am CAPsMAN: `/system/script/run cfm-ssid-guest-on`.

**Umstieg vom Stand vor DW4.2:** Das erste Release provisioniert die eigenen Radios des CAPsMAN neu (mit
`capsmanRadios`, dieses Gerät etwa 3 s ohne WLAN). Die APs behalten ihre dynamischen Interfaces bis
zum ersten Schalten. Das provisioniert ihre Radios einmal neu (alle APs etwa 3 s weg, wie vorher bei
jedem Schalten, das Skript braucht dann rund 10 s), danach gibt es nur noch feste Interfaces. In HA
das Hilfsskript aus diesem Stand verwenden: Das alte las den Zustand aus den Provisioning-Regeln und
meldet mit DW4.2 immer `on`. Das neue gilt auch für den Stand vor DW4.2.

**Zurück zum Stand vor DW4.2:** den vorigen Framework-Stand hochladen und releasen, danach am CAPsMAN
die festen Interfaces entfernen und die Radios neu provisionieren (alle APs etwa 3 s weg; die dritte
Zeile nur mit `capsmanRadios`):

```
/interface/wifi/remove [find where !dynamic and default-name="" and configuration~"^cfm-"]
/interface/wifi/radio/provision [find where !local]
/interface/wifi/radio/provision [find where local]
```

---

### 6.9 Umschaltbaren Port per Home Assistant schalten (DP1.4.1)

Ein Port mit `portSwitch` (Feld im Hostfile) lässt sich aus HA schalten, mit Rückmeldung – der Taster
am Gerät ist dafür zu unzuverlässig (hAP be³ Media). Voraussetzung ist `capsmanApi` wie in 6.7. Nach dem Release
öffnet das Gerät mit dem Port die API für `capsmanApi.from` (User, Gruppe, Freigabe wie am CAPsMAN), der
Secret-Push setzt das Passwort (`$cfmSecretPush host=<gerät>` beschleunigt). HA nutzt
`tools/home-assistant/cfm_port.py` (Anleitung `home-assistant.md`, Abschnitt 8): Host = MGMT-IP des Geräts, Name aus
`portSwitch`. Jeder Wechsel – auch vom Taster – geht als Meldung `ev` `port` an `notify.url`. Entfernt man
`portSwitch`, räumt der nächste Apply API, User und Freigabe dort wieder ab (außer am CAPsMAN).

### 6.10 Zustand der Geräte in Home Assistant (TODO 99)

Der Primary-Manager schreibt im Manager-Tick den Flottenzustand als JSON in den Quelltext des Skripts `cfm-fleet` (wird
nie ausgeführt), nur wenn sich etwas ändert: je Gerät stumm oder
erreichbar, Ring, Soll- und Ist-Version, Ergebnis des letzten Apply, RouterOS-Version, eine neuere Version
(`rosNew`, mit `notify.url`) und den Zustand eines Updates, beim Manager als CHR die Lizenz; dazu die offenen Meldungen
mit denselben Zuständen und Schlüsseln wie `notify` (8.9), auch ohne `notify.url`. Mit `capsmanApi` legt cfm den
Lese-User auch auf den Managern an (Primary und Backup, gleiche Freigabe für `capsmanApi.from`). HA liest das Skript
mit `tools/home-assistant/cfm_fleet.py` (Anleitung `home-assistant.md`, Abschnitt 9) von allen Managern und nimmt
den neuesten Stand. Ein Skript statt einer Datei, weil die API Dateien über 4 KB nicht liefert (ROUTEROS-QUIRKS).
Nur der Primary schreibt es: Fällt er aus, meldet `cfm_fleet.py` einen Fehler (Sensor in HA nicht verfügbar), der
Backup meldet den Ausfall wie gehabt (`primary`, 8.9). Das Skript ersetzt nichts: `$cfmStatus` und die Meldungen bleiben, wie sie sind.

### 6.11 Konfigurations-Wizard: Site und Onboarding-Plan (DT2.10, DT2.11, DO2.3)

`tools/wizard/site-wizard.html` ist eine einzelne HTML-Datei, die ohne Netz und ohne Python im Browser läuft (auch
aus dem entpackten Release). Der Stand bleibt im Browser gespeichert; nichts verlässt den Rechner. Die Schritte:

1. **Start:** Name der Site (`site-<name>`) und ihre Sprache. Woher die Geräte kommen:
   * *Neu aufbauen* – alles im Dialog.
   * *Laufender Gerätepark* – auf jedem Gerät `/export terse file=<name>`, die Dateien herunterladen und auswählen
     (mehrere auf einmal). Schneller mit SSH: eine **Sammeldatei** aller Geräte samt Nachbarn in Sekunden,
     ```
     for d in 10.0.99.1 10.0.99.21 10.0.99.31; do echo "### cfm-device $d"; ssh admin@$d /export terse
       ssh admin@$d /ip/neighbor/print terse; done > gesamt.rsc
     ```
     (MGMT-Adressen und User anpassen; der Wizard teilt die Datei an den Trennzeilen, ohne sie an der Kopfzeile von
     `/export`). Der Wizard übernimmt Identity, Modell, Seriennummer, MGMT-Adresse, ein Profil je Bridge-Port (`trunk`
     bei getaggten VLANs, `hybrid:<pvid>` mit eigener PVID, sonst `access:<pvid>`) und die VLANs samt Netz; das Gerät
     steht danach auf „Bestand“. Haben mindestens zwei Ports dasselbe Profil und kein Bridge-Port keines, schlägt er
     das häufigste als `portDefault` vor und nennt nur die übrigen. Ein VLAN-Interface namens `mgmt`/`management`
     (ohne Groß/klein) wird das MGMT-VLAN, wenn das eingestellte auf dem Gerät fehlt. Gefundene VLANs lassen sich
     einem VLAN der Vorlage zuordnen (LAN, GAST …: ID und Name bleiben, Zone, DHCP und Isolation kommen aus der
     Vorlage, SSIDs und Profile zeigen danach darauf). Mit den Nachbarn (LLDP/MNDP) belegt er Uplink und Gegenstelle
     vor, sobald ein Router oder der Manager feststeht – von dort aus nach außen, nur bei Geräten ohne Gegenstelle;
     Portnamen aus Export und Nachbarn stehen in den Port-Feldern zur Auswahl. Ein erkanntes Profil am Uplink oder am
     Port dort bleibt als Uplink-Profil erhalten. Ein Port, hinter dem ein Switch hängen kann, braucht `vport:<vid>`
     statt `access:<vid>` – das sieht der Export nicht, bitte von Hand ändern (7.3). Steht der Primary-Manager auf
     „Bestand“, übernimmt ihn der Plan **ohne Reset**: `bootstrap-manager.rsc` mit `clean="no"` und `apply="no"`
     (die Bridge muss `bridge` heißen), nach den Secrets `$cfmPlan`, `$cfmPush … force=yes` und `$cfmAudit` wie
     bei jedem Bestandsgerät. Ist der Manager selbst Router, legt er das MGMT-VLAN an, statt es getaggt zu erwarten.
   * *NetBox oder gespeicherte Sitzung* – eine `wizard.json` von früher oder den NetBox-Export: Custom Script
     *cfm-Export* in NetBox (`tools/netbox/README.md`) oder `tools/netbox-export.py --netbox … --token-file …
     --site <slug> -o wizard.json`. Geräte mit `cfm_role`, Port-Profile, Kabel (als Uplink und Gegenstelle), VLANs
     und das MGMT-Netz kommen dann aus NetBox; Geräte ohne `cfm_role` vor den cfm-Geräten werden „außerhalb von cfm“.
2. **Netz:** MGMT-VLAN und -Netz, Gateway, dein Admin-Benutzer, Management-Zugang (`mgmtExtra`), VLANs mit Zone,
   DHCP-Bereich und Isolation. MGMT und das Onboarding-VLAN 88 legt der Wizard selbst an; `policy` und das Profil
   `trunk-ap` nennen nur die Zonen, die es in der Site gibt.
3. **Geräte:** je Gerät Name, Zustand, Rollen, Ring, MGMT-IP (Knopf „Vorschlag“), Modell, Seriennummer und die
   Verkabelung: **Uplink-Port** (Richtung Manager bzw. Bestandsnetz), **hängt an** (Gerät oder Bestandsnetz) und der
   **Port dort**. Daraus entstehen beide Enden des Kabels im Hostfile (`trunk`, zu einem reinen AP `trunk-ap`) und
   zwischen zwei cfm-Geräten `links` für `$cfmLinks`. Ein Bestandsgerät behält am Uplink das Profil, das die Gegenseite heute liefert
   („Uplink-Profil“, z.B. `hybrid:20`). Router bekommen das WAN (Port oder `vlan<VID>`, DHCP oder festes Gateway);
   ab zwei Routern vergibt der Wizard `routerId` 1, 2 … (VRRP), die MGMT-IP ist dann `.250 + routerId`, beim
   Einzelrouter das Gateway. Weitere Ports als `Port=Profil`, dazu `portDefault`. Gegenstellen, die cfm nicht
   verwaltet (Internet-Router, Bestands-Switch), legst du als „außerhalb von cfm“ an.
4. **WLAN:** Land und SSIDs (die erste ist die master-SSID), je SSID VLAN, Bänder, Isolation und „alte Geräte“
   (WPA2 ohne FT und PMF, wie die IoT-SSID der Vorlage). Kanäle und alles Weitere kommen aus der Vorlage.
5. **Extras:** Syslog-Server, Benachrichtigungs-URL, SNMPv3 (Server, Benutzer, Standort) und die Liste der weiteren
   Funktionen mit ihren Kapiteln hier im Admin-Guide.
6. **Prüfen und Download:** Fehler mit Sprung zum Schritt; ohne Fehler eine Vorschau jeder Datei, „Site als ZIP
   herunterladen“ und „wizard.json speichern“.

Das ZIP enthält `site-<name>/` mit `global.rsc`, `vlans.rsc`, `wifi.rsc`, den übrigen Vorlagen, `meta/inventory.rsc`,
`hosts/<gerät>.rsc`, `lang`, `bootstrap-manager.rsc`, `STAND.md`, `ONBOARDING.md` und `wizard.json`. Die Kommentare der
Beispieldateien bleiben erhalten. **`ONBOARDING.md`** ist der Plan zum Abhaken: Vorbereitung (Prüfung, Weg des
MGMT-VLANs zum Manager, Gateway, Sicherung der Bestandsgeräte), der Primary-Manager (6.2), die Secrets mit allen
Schlüsseln (6.3), dann je Gerät die Befehle – `$cfmRegister` und `$cfmOnboard sw=<Gegenstelle> port=<Port>` für neue
Geräte, `manual=yes`, solange die Gegenstelle nicht von cfm verwaltet wird (DO1.7), Übernahme mit oder ohne Reset für
Bestandsgeräte (7.3). Die Reihenfolge: Router samt den Geräten auf dem Weg dorthin zuerst, dann vom Manager nach
außen, innerhalb einer Ebene Switch, Backup-Manager, CAPsMAN, AP. Liegt ein neues Gerät zwischen Manager und
Bestandsnetz, warnt der Plan: Es muss das MGMT-VLAN schon vor dem Bootstrap des Managers durchreichen.

Mit Python erzeugt `tools/new-site.py --from <site>/wizard.json --force` die Site jederzeit neu – dieselben Dateien wie
der Wizard (ein Test hält beide Generatoren gleich). Bewusst nicht im Wizard: Bonds und MLAG, WireGuard,
Freigabelisten, Leases und alles aus Abschnitt 8; nach dem Onboarding wie gewohnt in den Site-Daten ergänzen.

## 7. Geräte aufnehmen

### 7.1 Automatisch: Push in die Werks-Config (empfohlen)

Voraussetzung: Router und Switches bis zum Zielport sind bereits aufgenommen (sonst
`manual=yes`, siehe Ende des Abschnitts).

1. **Registrieren** mit Seriennummer und Passwort vom Aufkleber (Geräte ohne
   Aufkleber-Passwort: `pw` weglassen):
   ```
   $cfmRegister name=ap3 serial=HG1234567 role=ap ring=1 ip=192.168.10.33 pw="…"
   ```
   Dazu `cfm/work/hosts/ap3.rsc` mit dem Uplink-Port anlegen und `$cfmRelease`.

   > **Tipp:** Die Seriennummer nicht abtippen, sondern den **Datamatrix-Code** auf dem
   > Aufkleber mit dem Handy scannen und per Copy & Paste einfügen. Ein Zahlen- oder
   > Buchstabendreher fällt sonst erst spät auf: Der Schlüssel `mac.<Seriennummer>` passt dann
   > nicht, das Framework erzeugt für das Gerät kein Manifest, und es bleibt still auf dem
   > Stand ohne Konfiguration.
2. **Port am Zielort freischalten:**
   ```
   $cfmOnboard sw=sw1 port=ether5 name=ap3
   ```
3. **Gerät im Werkszustand einstecken und einschalten.** Den Rest erledigt der Onboarding-Tick des
   Managers (jede Minute):
   Probe → Seriennummer prüfen → ggf. RouterOS-Update aus dem Internet → gerätespezifischer
   Bootstrap mit Reset auf eine leere Config → Enroll → erster Apply → Port zurück auf sein
   Profil. Den Fortschritt zeigt `$cfmOnboardStatus`, abbrechen geht mit `$cfmOnboardAbort`.

Das dauert je nach Update 5–15 Minuten. Zu beachten:
* immer nur **ein** Gerät gleichzeitig. Releasen während einer Sitzung geht: Setzt der Apply des Switches den Port
  zurück, schaltet ihn der Onboarding-Tick binnen einer Minute wieder um, solange das Werksgerät erreichbar sein muss;
* **Zielport mit Trunk-Profil** (`trunk`, `trunk-ap`): Nach dem Bootstrap spricht das Gerät MGMT getaggt. Ein Port
  mit Access-Profil führt das MGMT-VLAN nicht, das Gerät wäre danach unerreichbar; dazu sperrt sein BPDU-Guard schon
  die Werks-Bridge eines Routers (RSTP). `$cfmOnboard` prüft den Port am Switch und lehnt ihn dann ab („führt das
  MGMT-VLAN … nicht getaggt“);
* **Router** mit Werks-Config über einen **LAN-Port** anschließen, `ether1` ist dort WAN mit Firewall. Hängt der
  Router im Betrieb an `ether1` (z.B. PoE-Eingang), im Hostfile vorübergehend den LAN-Port als Trunk eintragen
  (`"ether2"="trunk"`), nach dem Onboarding umstecken und den Eintrag wieder entfernen;
* **Uhr und Update-Prüfung:** Die Probe stellt die Uhr des Geräts auf das Datum des Managers. Geräte ohne
  Echtzeituhr (z.B. hEX S) starten mit einem alten Datum, dann lehnte die Update-Prüfung das Zertifikat des
  Update-Servers ab. Scheitert die Prüfung trotzdem (kein Internet im Onboarding-VLAN, DNS), steht das im Log
  (`cfm-ONB100`); das Onboarding geht mit der installierten Version weiter, sofern sie `rosMin` erreicht. Ältere
  Versionen können Teile der Konfiguration nicht (z.B. SNMP mit SHA256 erst ab 7.25, 8.12) – dann das Gerät später
  per `$cfmUpgrade` aktualisieren;
* **APs** müssen im Werkszustand per DHCP eine Adresse holen (CAPs-Modus) oder `192.168.88.1` haben;
* **Geräte mit PoE-Eingang nur an ether1** (z.B. hAP): Ihre normale Werks-Config macht ether1 zum
  WAN-Port mit Firewall, darüber geht kein Onboarding. Starte sie stattdessen im **CAPs-Modus**:
  Reset-Taster gedrückt halten, PoE-Kabel einstecken und erst loslassen, wenn die LED nach etwa
  10 s dauerhaft leuchtet (nach etwa 5 s blinkt sie, das wäre der normale Reset). Im CAPs-Modus ist
  ether1 ein Management-Port mit DHCP-Client ohne Firewall; der Manager findet das Gerät über seine
  DHCP-Lease im Onboarding-VLAN, der Rest läuft wie gewohnt. Ein laufendes Gerät bringst du mit
  `/system reset-configuration caps-mode=yes` in diesen Zustand;
* **device-mode:** Neue Geräte ab RouterOS 7.17 kommen oft im Modus `home`, der unter anderem
  `/tool/fetch` und den Scheduler sperrt; ohne beide läuft der Agent nicht. Die Probe liest den Modus. Sperrt er
  etwas, wartet die Sitzung im Status `devmode` (Meldung im Log und per `notify`, `$cfmOnboardStatus` nennt die
  Schritte) und probt alle 2 Minuten neu. Freigeben geht nur am Gerät: per WebFig oder SSH (Werks-IP bzw. Lease im
  Onboarding-VLAN, Aufkleber-Passwort) `/system/device-mode/update mode=advanced`, dann binnen 5 Minuten den
  **Mode- oder Reset-Taster kurz drücken** oder den **Strom aus- und wieder einschalten**. Danach macht das
  Onboarding von selbst weiter; mit dem Eintritt in `devmode` beginnt `onboard.timeout` einmal neu (TODO 101, DO1.9).
  Beim Aufnehmen eines Bestandsgeräts (7.3) bricht `$cfmEnroll` mit demselben Hinweis ab;
* ein Fail-safe-Timer auf dem Switch setzt den Port spätestens nach `onboard.timeout` + 10 min zurück;
* ohne `name=` sucht der Manager unter allen registrierten, noch nicht aufgenommenen Geräten;
  unbekannte Seriennummern erscheinen in `$cfmPending` und werden per `$cfmApprove` freigegeben.

**Switch am Zielport noch nicht aufgenommen** (z.B. das erste Gerät hinter einem Bestands-Switch,
DO1.7): Den Port schaltest du selbst, der Manager erledigt den Rest wie oben.
```
$cfmOnboard manual=yes name=ap3 sw=core port=ether7     # sw/port nur als Notiz
```
1. Vorher den Port am Switch **von Hand** ins Onboarding-VLAN schalten: untagged, PVID = VID des
   Onboarding-VLANs (die Meldung nennt sie), `frame-types=admit-all`.
2. Gerät einstecken; Fortschritt mit `$cfmOnboardStatus` („Sitzung manuell …“).
3. Nach dem Ende (Erfolg, Fehler, Timeout oder `$cfmOnboardAbort`) steht im Log des Managers
   „Port jetzt von Hand zurueck auf sein Profil stellen“ – cfm fasst den Port nie an, es gibt
   auch keinen Fail-safe-Timer.

**Mehrere Geräte nacheinander: Warteschlange** (TODO 114, DO2.4). Der Manager nimmt registrierte Geräte der Reihe
nach auf und schaltet den nächsten Port erst, wenn das vorige Gerät mit dem ersten Apply „ok“ gemeldet hat. So kann
ein Gerät am Port eines Switches hängen, der selbst erst in derselben Warteschlange aufgenommen wird. Reihenfolge und
Ports stehen im Onboarding-Plan des Wizards (`ONBOARDING.md`, 6.11), sobald er zwei solche Geräte hat.
```
$cfmRegister name=sw2 serial=HG2345678 role=switch ring=1 ip=192.168.10.22 pw="…"
$cfmRegister name=ap3 serial=HG1234567 role=ap ring=1 ip=192.168.10.33 pw="…"
$cfmOnboardQueue add name=sw2 sw=sw1 port=sfp1
$cfmOnboardQueue add name=ap3 sw=sw2 port=ether5
$cfmOnboardQueue start
```
Die Geräte im Werkszustand anschließen und einschalten; sie dürfen schon vorher stecken, ihr Port führt das
Onboarding-VLAN erst, wenn sie dran sind.
* `$cfmOnboardQueue` zeigt die Liste und den Zustand (läuft, angehalten, angehalten nach Fehler); `$cfmOnboardStatus`
  nennt die Zahl offener Geräte.
* **Mit Liste:** `$cfmOnboardQueue add file=<datei>` liest eine CSV, die vorher auf den Manager geladen wurde (WebFig >
  Files oder SFTP). Kopfzeile mit Spaltennamen in beliebiger Reihenfolge: `name`, `sw`, `port` (oder `manual` mit
  `yes`), optional `serial`, `ip`, `role`, `ring`, `pw`; Trenner `;` oder `,`, Zeilen mit `#` zählen nicht. Steht eine
  Seriennummer da, registriert der Manager das Gerät gleich mit (`$cfmRegister`). Er prüft erst alle Zeilen: Ist eine
  fehlerhaft, nennt er sie und trägt nichts ein. Enthält die Datei Passwörter, löscht er sie danach. Der Wizard legt
  die Liste als `onboarding-queue.csv` ins ZIP, Seriennummern und Passwörter ergänzt du:
```text
name;sw;port;serial;ip;role;ring;pw
sw2;sw1;sfp1;HG2345678;192.168.10.22;switch;1;…
ap3;sw2;ether5;HG1234567;192.168.10.33;ap;1;…
```
* `add` nimmt nur registrierte, noch nicht aufgenommene Geräte an. Mit `manual=yes` (Switch ohne cfm, siehe unten)
  wartet die Sitzung, bis du den Port von Hand schaltest – für eine Warteschlange, die allein durchlaufen soll, besser
  von Hand vorher oder nachher.
* `start` startet bzw. setzt fort, `stop` hält nach dem laufenden Gerät an, `skip` nimmt das erste Gerät heraus (nicht
  während seiner Sitzung), `clear` leert die Liste.
* **Fehler, Timeout oder `$cfmOnboardAbort`** halten die Warteschlange an (Log `cfm-ONB118`, `notify`), weil
  Folgegeräte oft an dem gescheiterten hängen. Ebenso, wenn schon der Start einer Sitzung scheitert (Gegenstelle noch
  nicht aufgenommen, Zielport ohne MGMT getaggt). Ursache beheben, dann `start` (dasselbe Gerät noch einmal) oder
  `skip` und `start`.
* **Releases** während der Warteschlange gehen (siehe oben). Jedes Gerät bekommt den Stand, der beim Start seiner
  Sitzung der neueste ist.
* Eine von Hand gestartete Sitzung (`$cfmOnboard`) hat Vorrang; die Warteschlange macht nach ihrem Ende weiter.

### 7.2 Manuell: Bootstrap-Datei

Für Sonderfälle oder wenn das Onboarding-VLAN (noch) nicht zur Verfügung steht:

1. `$cfmBootstrap` erzeugt `cfm/cfm-bootstrap.rsc` (mit den Manager-Schlüsseln).
2. Datei aufs Gerät bringen (Winbox → Files), im Kopf `ip` und `uplink` anpassen, `/import cfm-bootstrap.rsc`.
3. Am Manager: `$cfmEnroll name=sw3 ip=192.168.10.23 role=switch ring=1`.

Das Hostfile muss den Uplink-Port mit einem Trunk-Profil führen, sonst verliert das Gerät beim
ersten Apply seinen MGMT-Zugang (der Watchdog rollt dann zurück).

### 7.3 Bestandsgeräte übernehmen

Zuerst sichern (`/export terse`, `/system/backup/save`) und das Hostfile aus dem echten Export
bauen – vor allem die Ports: Uplinks mit dem Profil, das die Gegenseite heute liefert (z.B.
`hybrid:<vid>`), Ports, hinter denen ein Switch hängen kann, mit `vport:<vid>` statt `access:<vid>`
(ohne BPDU-Guard, wie bisher).
Die Umstellung auf VLAN-Filtering ist ein Eingriff; am besten zuerst ein Gerät in Ring 0.

**Mit Reset** (nichts Eigenes muss bleiben): gerätespezifischer Bootstrap (`$cfmBootstrap
name=<n>`) aufs Gerät, `/system/reset-configuration no-defaults=yes keep-users=yes
skip-backup=yes run-after-reset=<n>-bootstrap.rsc`, danach `$cfmEnroll`. Eigene Funktionen (z.B.
ein NAT-Käfig, Freigaben) vorher in `hosts/<n>.post.rsc` übernehmen, sonst sind sie weg.

**Ohne Reset** (Skripte, Dienste o.ä. sollen bleiben – cfm lässt Objekte ohne cfm-Tag stehen):

1. Auf dem Gerät von Hand, was sonst der Bootstrap macht: User `cfm` (Gruppe `full`) mit dem
   Manager-Schlüssel (Inhalt wie `keys` in der Bootstrap-Datei), das MGMT-VLAN-Interface
   `vlan<mgmtVlan>` auf der Bridge `bridge` und die MGMT-Adresse. Die Bridge muss `bridge` heißen
   (vorab umbenennen). VLAN-Interfaces auf ihr mit anderem Namen (z.B. `GAST`) übernimmt cfm über die
   VLAN-ID und benennt sie in `vlan<VID>` um, Adressen und DHCP bleiben daran (DP1.3); im Probelauf
   erscheinen Objekte an einem solchen Interface noch als „neu“.
   Passen mehrere Objekte auf dasselbe Suchmuster – etwa zwei Adressen am MGMT-Interface –, die
   richtige vorab taggen (`comment="cfm:ip:mgmt"`), sonst übernimmt die Rolle die erste gefundene.
2. `$cfmEnroll name=<n> ip=<ip> role=<rolle> ring=<0-2> noapply=yes` – Agent und Schlüssel werden
   installiert, der Agent-Scheduler bleibt aus.
3. `$cfmPlan host=<n>` zeigt jede Änderung des ersten Applys. Die Objekte aus `hosts/<n>.post.rsc`
   fehlen darin (Probelauf überspringt sie).
4. Anwenden mit `$cfmPush host=<n> force=yes`; der Apply schaltet den Scheduler ein. **Nicht**
   `/system script run cfm-agent` aus einer Admin-Sitzung: Der Download läuft mit dem Schlüssel
   des aufrufenden Users, den nur `cfm` hat („kein Manager erreichbar“).
5. `$cfmAudit host=<n>` zeigt, was cfm nicht verwaltet: Werks-Reste entfernen (`op=purge`), was
   bleiben soll, als Override markieren (`op=mark`) – vor allem **Bridge-VLAN-Einträge mit
   mehreren VLAN-IDs** (Kollision).

**Gerät routet noch selbst** (z.B. ein Core-Switch mit L3 im Switch-Chip vor dem Router-Umzug):
Rolle `switch` reicht, die L3-Objekte bleiben unverwaltet. Damit der erste Apply sie nicht
beschädigt (DO2.1): im Hostfile `cpuVlans` (die Bridge bleibt in den VLANs der eigenen
VLAN-Interfaces getaggt), `gw`/`dns`/`ntp` (sonst zeigen Route, DNS und NTP auf das Gerät selbst),
ggf. `bridgeFrames="admit-all"`; in der `post.rsc` Freigaben in `local-input` für die Dienste, die
das Gerät für andere erbringt (DHCP UDP 67, NTP 123, SNMP 161, DNS …) – der input-Block der Rolle
`base` verwirft sonst alles außer MGMT.

### 7.4 Gerätetausch und Reset

* **Tausch:** neues Gerät unter demselben Namen registrieren (neue Seriennummer, neues
  Aufkleber-Passwort) und per `$cfmOnboard … name=<name>` aufnehmen, oder manuell per
  Bootstrap und `$cfmEnroll`. Die alte Seriennummer und ihr Schlüssel werden ersetzt.
* **Zurückgesetztes Gerät:** einfach erneut `$cfmOnboard … name=<name>`. Das Aufkleber-Passwort
  bleibt dafür im Vault gespeichert.
* **AP abgebaut:** das Gerät aus dem Inventar nehmen (Zeile in `meta/inventory.rsc`, oder ihm dort die Rolle `ap`
  nehmen), sein Hostfile löschen und releasen – das Hostfile allein reicht nicht, ohne es warnt `$cfmCheck` nur
  (`cfm-CHK155`). Der nächste Apply am CAPsMAN entfernt dann dessen feste WLAN-Interfaces (DW4.2, `<Identity>-2g`,
  `<Identity>-5g1` …): `cfm-WIF050` im Log, der Probelauf nennt sie vorher (`cfm-WIF049`). Ein AP, der nur offline
  ist, behält seine Interfaces; solange ein CAP mit diesem Namen verbunden ist, bleiben sie ebenfalls (DW4.2.1).
  Vor einem Manager mit dieser Version räumt der Apply nichts – dann von Hand:
  `/interface/wifi/remove [find where !dynamic and name~"^<identity>-"]`. Kommt der AP zurück: Inventarzeile und
  Hostfile wieder hinein, releasen, AP einschalten – sein Zugang zum Manager (`cfmd-<name>`, Schlüssel) bleibt beim
  Herausnehmen stehen, er holt den Release selbst, und der CAPsMAN legt die festen Interfaces beim Verbinden unter
  denselben Namen neu an. Ein `radios`-Eintrag in `wifi.rsc` darf dazwischen stehen bleiben (`cfm-CHW026` ist nur eine
  Warnung).
* **AP getauscht** (gleicher Name): Das Ersatzgerät bekommt beim Provisionieren die Interfaces unter demselben Namen
  neu (DW4.3), es bleibt nichts zurück.

---

## 8. Tägliche Arbeit

### 8.1 Dateien bearbeiten

Alle Befehle laufen im Terminal des Primary-Managers nach `/system script run cfm-mgr`.
Die Site-Daten unter `cfm/work/` (`global.rsc`, `vlans.rsc`, …, `hosts/`, `authorized_keys.<user>`)
führt der Manager (DT2.2). Du bearbeitest sie auf einem dieser Wege:
* **im Browser mit dem cfm-Editor** (DT3.1): einmal `tools/editor/install.html` öffnen und den Knopf
  „cfm“ in die Lesezeichen-Leiste ziehen (DT3.2). Dann WebFig des Managers öffnen, „cfm“ anklicken, mit
  einem RouterOS-User der Gruppe full anmelden und „cfm-Editor“ wählen (der Browser merkt sich die
  Anmeldung bis zum Schließen, auch für cfm-Monitor und cfm-DNS). Links die Datei wählen, ändern,
  Strg+S (speichert per REST, prüft danach die Syntax; war die Datei inzwischen anderswo geändert,
  fragt er nach). Ändert sich die offene Datei auf dem Manager, z.B. weil `cfm-lease` eine Lease in `leases.rsc`
  einträgt (8.22), erscheint nach höchstens 15 s ein gelber Hinweis mit „Unterschiede“ (Diff im Ausgabefeld),
  „Neu laden“ (eigene ungespeicherte Änderungen stehen danach als Diff im Ausgabefeld) und „Ausblenden“ (DT3.1.3). Die Knöpfe oben: „Prüfen“ (`$cfmParseWork`, `$cfmCheck`), „Diff zum Release“
  (`$cfmDiff`), „Probelauf“ (`$cfmPlan host=`), „Release (Ring 0)“ (`$cfmRelease`, Notiz mit Umlauten
  geht; ohne Notiz fragt er eigens nach), „Promote“ (`$cfmPromote`, Ring wählbar, mit Rückfrage), „Status“
  (`$cfmStatus`), „WLAN-Schild“ (A4-Schild mit QR-Code, SSID und Passphrase aus dem Vault – auch für einen PPSK-Eintrag;
  „Drucken / als PDF speichern“ öffnet den Druckdialog, dort A4, Ränder keine, 100 %; DT3.4.1), „Kanäle“
  (`$cfmChannels`: Kanal und Leistung je AP) und „WLAN-Scan“ (DT3.5: Band, alle EU-Kanäle, letzte Messung oder ein
  AP; nach dem Lauf je Vorschlag ein Knopf ‚„wide“ übernehmen‘, der in `wifi.rsc` im Editor nur das gescannte Band je
  AP ersetzt und den alten Eintrag als Rückweg-Kommentar hinterlässt – gespeichert wird erst mit Strg+S, 8.19). `lib/`, `roles/`
  und `web/` zeigt er nur an. Voraussetzung: Dienst `www` bzw. `www-ssl` in `services`;
  das Lesezeichen lädt nichts aus dem Netz, sondern den Code vom Manager (`cfm/dl/web/`, kommt mit dem
  Framework-Update). Nach einer neuen Version von `cfm-editor.js`: `tools/editor/build.py`, hochladen,
  releasen – das Lesezeichen bleibt;
* im Terminal (auch im WebFig-Terminal): `/file edit cfm/work/vlans.rsc contents` (Strg+O speichert).
  Vorhandene Umlaute bleiben erhalten, neue lassen sich dort nicht eintippen;
* in Winbox unter Files;
* per SFTP vom Admin-PC (`sftp admin@<manager>`: `get`, lokal editieren, `put`).
  Achtung: Dateien, die auf `.auto.rsc` enden, führt RouterOS beim Upload sofort aus.

Das lokale Overlay (`site-…/`) ist Sicherung und Referenz: `tools/pull-site.sh admin@<manager>
--overlay site-…` holt Site-Daten und Inventar vom Manager (geänderte lokale Fassungen bleiben als
`datei~`, `--dry-run` zeigt nur die Unterschiede). `tools/upload-seed.sh` lädt ohne `--site` nur den
Framework-Code (`lib/`, `roles/`) hoch; `--site` ersetzt die Site-Daten auf dem Manager und nennt
vorher, welche Dateien dort anders sind. Vorher prüft es alles mit `tools/rsc-check.py` und bricht bei einem
Fehler ab (`--no-check` überspringt das). Danach entfernt es im Framework-Code Kommentare und Einrückung (DG1.9,
rund ein Drittel weniger auf jedem Gerät); die Zeilennummern in Fehlermeldungen von RouterOS passen weiter zur Quelle
im Repo. Zum Debuggen direkt auf einem Gerät lädt `--keep-comments` den Code mit Kommentaren hoch. Site-Daten
behalten ihre Kommentare immer.

**Geänderte Manager-Bibliothek (`lib/mgr-*.rsc`):** `/system script run cfm-mgr` lädt erst die Skripte `cfm-mgr-*`,
die der Manager zuletzt selbst angewendet hat, dann jedes Modul aus `work/lib/`, das davon abweicht oder neu ist
(DM1.4). Nach `tools/upload-seed.sh` laufen `$cfmCheck`, `$cfmPlan`, `$cfmRelease` – und der Tick – also gleich mit
dem neuen Code; `cfm-mgr` nennt die Module in einer Zeile („aus work/lib/ …“). Nach dem Release sind installierter
Stand und `work/` wieder gleich. Ein eigener `/import cfm/work/lib/<modul>.rsc` ist nicht mehr nötig.

* **Rollback auf dem Manager:** Ist der letzte Apply auf dem Manager selbst gescheitert oder hat der Watchdog
  zurückgerollt (im Agent-Zustand `bad` neuer als die angewendete Version), bleibt `work/lib/` ungenutzt – sonst lüde
  `cfm-mgr` den Code, der den Rollback ausgelöst hat, gleich wieder. `cfm-mgr` meldet „Rollback von vN … es gilt der
  installierte Code“, `$cfmRelease` warnt und läuft trotzdem; scheitert die neue Version auf dem Manager wieder, rollt
  er zurück und markiert sie als `bad` wie jedes Gerät. Das Flag geht von selbst weg, sobald eine neuere Version auf
  dem Manager durchläuft (oder die markierte per `$cfmPush host=<manager> force=yes`).
* **Übergang:** Den neuen Lader legt erst das Release an, das DM1.4 mitbringt. Bis dahin lädt `cfm-mgr` nur die
  installierten Skripte; wer neuen Manager-Code schon in diesem Release braucht, importiert ihn wie früher direkt vor
  `$cfmRelease` (`/import cfm/work/lib/<modul>.rsc verbose=no`, danach nicht mehr `cfm-mgr`). `tools/upload-seed.sh` sieht per
  `ssh` nach, ob der installierte `cfm-mgr` schon `cfmMgrFromWork` aufruft, und nennt den passenden nächsten Schritt.

### 8.2 Release und Rollout

```
$cfmRelease msg=" VLAN 180 für Kameras"
$cfmStatus                 # Ring 0 bekommt die Version zuerst
$cfmPromote                # optional: nächsten Ring sofort freigeben
```

Gibst du den Befehl als Argument von `ssh` mit (`ssh admin@<manager> '…; $cfmRelease msg="…"'`), gehen
Umlaute in der Notiz verloren (aus „hängt“ wird „hngt“). Dort ohne Umlaute schreiben; der cfm-Editor
übernimmt sie.

`$cfmRelease` bricht bei Syntaxfehlern oder Dateien über 60 KB ab, bevor irgendetwas
ausgerollt wird, und ebenso bei inhaltlichen Fehlern (`$cfmCheck`): unbekannte VLANs, Zonen oder
Port-Profile, doppelte MGMT-IPs, Rollen ohne Datei, unbekannte IP-Dienste oder doppelte Ports in
`services`. Mit `force=yes` releast du bewusst trotzdem.
Ohne `$cfmPromote` rücken die Ringe automatisch auf, sobald alle Geräte des vorigen Rings „ok“
melden und `ringSoak` abgelaufen ist.

Der Push stößt jedes Gerät nur an und kehrt sofort zurück. Ein Apply dauert an einer kleinen Site (4 Geräte)
auf einem AP etwa 3 s, auf dem Manager etwa 5 s (Router, Manager, CAPsMAN; Werte je Gerät: `$cfmPerf`). Mit
einem neuen Framework dauert der erste Apply deutlich länger – auf dem Manager im Test etwa 40 s: Noch der alte
Agent spielt den neuen Code ein, samt Manager-Skripten und Agent. `$cfmStatus` zeigt die neue Version erst, wenn
der Apply durch ist. Weicht ein Gerät vom Soll ab, holt `$cfmStatus` dessen Stand selbst ab („frisch abgeholt“),
je Gerät höchstens alle 15 s, gleich nach einem Push sofort – war der Apply beim ersten Aufruf noch nicht fertig,
zeigt ein zweites `$cfmStatus` einige Sekunden später den neuen Stand. Sofort neu abholen: `$cfmCollect; $cfmStatus`.
Ein wiederholtes `$cfmStatus` verzögert den Apply nicht: Manager-Befehle und Apply sperren sich nur, solange einer von beiden gerade Daten importiert,
und geben die Sperre danach sofort frei (`cfmMgrData`; die 30 s sind nur die Grenze für eine liegen gebliebene
Sperre, gewartet wird höchstens 120 s, Log `cfm-APL009`). Fortschritt: `/log print where message~"cfm-APL"` –
`APL028` beim Start, `APL070` am Ende.

### 8.3 Probelauf

```
$cfmPlan host=sw1
```

zeigt, was ein Release des aktuellen `work/` auf diesem Gerät ändern würde, ohne etwas
anzuwenden: je Änderung eine Zeile (`neu: …`, `geändert: … feld=wert`, `entfernt: …`,
`Regelblock … neu aufgebaut`), am Ende die Summe. Fehler der inhaltlichen Prüfung erscheinen
vorab. Der Probelauf überspringt `hosts/*.post.rsc`, weil dort beliebige Befehle stehen dürfen.
Die cfm-Objekte, die diese Datei beim letzten echten Apply angelegt hat, behält er trotzdem
(`… im Probelauf uebersprungen, N Objekte daraus beibehalten`); Änderungen an der `.post.rsc`
selbst zeigt er nicht.

Einen Umbau probt `$cfmPlan host=<n> from=<verzeichnis> role=<rollen>`: Er nimmt den Stand aus
`cfm/<verzeichnis>/` statt `work/` (ein vollständiger Stand wie `work/`, etwa ein Zielbild, per SFTP
hochgeladen) und für dieses Gerät die angegebenen Rollen statt der aus dem Inventar, z.B.
`$cfmPlan host=sw1 from=umzug role=switch,router`. `work/`, Inventar und Releases bleiben
unberührt; die inhaltliche Prüfung läuft gegen das Verzeichnis, rollenabhängige Prüfungen aber mit
den Rollen aus dem Inventar.
Das Ergebnis liegt auch in `cfm/state/<name>/plan.txt`.

**Effektive Konfiguration eines Geräts** (DU1.2):

```
$cfmShow host=sw1              # Daten: Rollen, Ring, Hostfile, Ports mit Profil, Bonds, VLANs, WLAN, Leases
$cfmShow host=sw1 ver=41       # dasselbe aus Release 41 statt aus work/
$cfmShow host=sw1 objects=yes  # Soll-Objekte: jedes Objekt, das cfm dort verlangt (Probelauf)
```

Ohne `objects` rechnet der Manager allein, auch für Geräte, die gerade nicht erreichbar sind.
`objects=yes` lässt das Gerät seine Rollen wie beim Probelauf durchgehen und listet alle
verlangten Objekte mit Schlüssel und Sollwerten (lange Werte gekürzt, ohne `post.rsc`); ein Agent
vor diesem Stand liefert stattdessen den normalen Plan.

**Unterschiede zwischen zwei Ständen** (DU1.2):

```
$cfmDiff                       # letztes Release -> work/: was ändert das nächste Release?
$cfmDiff ver=40 to=41          # zwischen zwei Releases (to=work ist der Standard)
```

Ausgabe: geänderte, neue und entfernte Dateien, die betroffenen Geräte (bei gemeinsamen Dateien
wie `global.rsc` oder `lib/lib.rsc` alle, bei `lib/lib-wifi.rsc` die mit Rolle `ap`, `capsman` oder
`manager`, bei Feature-Modulen `lib/<rolle>.<feature>.rsc` die mit dieser Rolle, bei `base.*` alle), für
Datendateien (`global`, `vlans`, `profiles`, `wifi`, `wireguard`, `leases`, `mlag`, `dns`, `hosts/*`,
`authorized_keys.*`) die geänderten Zeilen
(`@@ Zeile <alt> / <neu>`, `-` alt, `+` neu). Lange Zeilen zeigen 150 Zeichen; eine geänderte Zeile beginnt
dabei kurz vor ihrer ersten Abweichung von der alten, `…` markiert Gekürztes. `lib/` und `roles/` erscheinen nur als Datei.

### 8.4 Rezepte

| Aufgabe | Vorgehen |
|---|---|
| VLAN hinzufügen | Zeile in `vlans.rsc` mit `zone`; ggf. `policy` ergänzen → Release. Trunks tragen es automatisch |
| VLAN entfernen | Zeile löschen → Release. Interfaces, Adressen, DHCP, Bridge-Einträge verschwinden überall |
| Port umkonfigurieren | Profil im Hostfile ändern → Release |
| SSID ändern/hinzufügen | `wifi.rsc` → Release; neue SSID: `$cfmSecret key=psk.<key> value=…` vor dem Release, **danach** sofort `$cfmSecretPush` (das Release legt das Profil erst an; bis zum Push bleibt der CAPsMAN aus), mit `capsmanRadios` dann `$cfmPush host=<capsman> force=yes`, zuletzt `cfm-reprov` (TODO, „Bekannte Fehler“) |
| PSK wechseln | `$cfmSecret key=psk.<key> value=…` (kein Release nötig) |
| Admin-Benutzer | `users` in `global.rsc` → Release, dann `$cfmSecret key=user.<name> value=…` |
| SSH-Key einer Person hinzufügen/entziehen | Zeile in `authorized_keys.<user>` ergänzen bzw. löschen → Release; alle Keys entziehen: Datei leeren, nicht löschen (Kapitel 4) |
| Firewall-Freigabe zwischen Zonen | `policy` in `global.rsc` → Release |
| Internet für eine Zone | `policy`: `wan` (geroutet, Upstream kennt das Netz), `*wan` (masquerade) oder `wan@<Adresse>` (feste NAT-Adresse im WAN-Netz) → Release |
| Zone nur zu bestimmten Internet-Zielen (z.B. IoT-Cloud) | Mitschnitt der Geräte am Router: `$cfmSniff host=<router> lease=<name> duration=12h` (DU2.3), Datei aus `sniff/` per scp holen, Ziele mit `tools/pcap-targets.py` ermitteln, Liste in `allow` anlegen, `policy` z.B. `"iot"="allow:tuya"` (mit NAT `*allow:tuya`) → Release. Feiner als je Zone geht es über kleinere Zonen (eigenes VLAN je Gerätegruppe) |
| Eigene Firewall-Regel | Chain `local-input`/`local-forward` per `hosts/<router>.post.rsc` |
| Gerät sofort aktualisieren | `$cfmPush host=<name>`; Voll-Apply trotz gleicher Version: `force=yes` |
| Ring eines Geräts ändern | Inventar editieren (wirkt sofort) |
| Hand-Objekte finden | `$cfmAudit host=<name>` → `op=mark|purge sel=…` |
| Vorher sehen, was sich ändert | `$cfmDiff` (Dateien und Zeilen), `$cfmPlan host=<name>` (Objekte auf dem Gerät) |
| Effektive Konfiguration eines Geräts | `$cfmShow host=<name>` bzw. `objects=yes` |
| Feste Adresse und DNS-Name für ein Gerät im VLAN | `leases.rsc` → Release (nur mit Rolle `router`) |
| Uplink aus zwei Kabeln (LACP) | Hostfile `bonds` und Profil unter `ports` auf beiden Seiten → Release beider Geräte zugleich (DP2.1) |
| Server oder Switch redundant an zwei Switches | Paar in `mlag.rsc`, Ports aus den Hostfiles nehmen, Gegenstelle mit LACP-Bond → Release mit `all=yes` im Wartungsfenster (DP2.2) |
| Werbung/Tracker blocken, Ausnahme eintragen, Namen eines anderen Standorts | `dns.rsc` (`adlists`, `allow`, `forward`) → Release (DN3.1) |
| Clients sollen gesperrte Domains selbst sehen und freischalten | `dns.rsc` `self` (Zonen, `deny`), `$cfmSecret key=user.dns`, Release, Secret-Push; Lesezeichen `cfm` → cfm-DNS (DN3.2) |
| Syslog aller Geräte zentral sammeln, DNS-Log eine Woche aufheben, in LibreNMS je Gerät ansehen | Graylog einrichten (8.15), `global.rsc` `syslog`, ggf. `dns.rsc` `log.syslog=yes` → Release |
| IoT-Geräte voneinander trennen | `"isolate"="yes"` am VLAN, Ausnahmen per `isolateAllow` (Namen aus `leases.rsc`) → Release (DP3.1) |
| Freigabe nur für bestimmte Ports | Eintrag in `allow` mit `":tcp/443"` bzw. `":udp/123"` → Release (DP3.1) |
| IoT-Gerät soll selbst einen Dienst im LAN erreichen (z.B. MQTT-Broker) | Liste in `allow` mit Adresse und Port, z.B. `"broker"={"192.168.20.30:tcp/1883"}`, `policy` `"iot"="allow:broker"` ohne NAT-Kennzeichen → Release. Abfragen aus dem LAN ins IoT-Netz brauchen keine Freigabe (`lan` → `iot`) |
| Gast-WLAN begrenzen | `"limit"="50M/10M"` (ganzes Netz) und/oder `"limitClient"="10M/2M"` (je Client) an der VLAN-Zeile → Release (DR2.7). Wirkt auf neue Verbindungen; Probe: `/queue/simple/print stats` am Router |
| Gast-WLAN nur bei Bedarf | `"switch"="off"` (+ `autoOff`) an der SSID → Release; schalten per `cfm-ssid-<key>-on/-off` am CAPsMAN (nur diese SSID, die übrigen senden weiter, DW4.2), z.B. aus Home Assistant (6.8) |
| RouterOS aktualisieren | `$cfmUpgrade ver=<x.y.z> ring=0`, später die anderen Ringe (siehe 8.6) |
| Geräteschlüssel erneuern | `$cfmRekey host=<name>` bzw. `all=yes` |
| SFTP-/Host-Schlüssel erneuern | `$cfmRekey host=<name> sftp=yes` bzw. `all=yes sftp=yes` (10, DS2.5) |
| Archiv verkleinern | `$cfmArchivePrune keep=5` (sonst automatisch mit `archiveKeep`) |
| Verkabelung prüfen, Netzplan | `$cfmLinks`; Soll einfrieren mit `accept=yes`, Graphviz/CSV mit `export=yes` (siehe 8.7) |
| Zweite Passphrase mit eigenem VLAN | `ppsk` in `wifi.rsc` → Release → `$cfmSecret key=ppsk.<ssid>.<name> value=…` |
| Ein Gerät im WLAN in ein anderes VLAN (per MAC) | Lease in `leases.rsc` im Ziel-VLAN mit `"wifi"="yes"` → Release (DW2.6) |
| WLAN-Kanäle ansehen | `$cfmChannels` |
| Clients je AP und Roaming verfolgen | Lesezeichen „cfm-Monitor“ in WebFig des CAPsMAN, Reiter WLAN (8.10) |
| Gerät finden: wo hängt MAC, IP oder Name? | `$cfmFind <text>` bzw. cfm-Monitor, Reiter Suche; was hängt an einem Port: `$cfmFind host=<gerät> port=<port>`; schwache WLAN-Clients: `$cfmFind signal=-75` (8.11) |
| Kanalplan für 2,4 GHz neu bestimmen | `$cfmWifiScan` (Clients wechseln kurz), Vorschlag prüfen, Zeile `radios` in `wifi.rsc` übernehmen → Release (8.7) |
| Kanal und Breite für 5/6 GHz neu bestimmen | `$cfmWifiScan band=5` (bzw. `6`), Plan „wide“ oder „robust“ wählen, Zeile `radios` übernehmen → Release (8.7, DW3.9) |

### 8.5 Überblick

* `$cfmStatus` zeigt in der ersten Zeile die Version des Frameworks auf dem Manager (`$cfmVersion`, z.B.
  `0.9.0-dev (a1b2c3d)`: Release-Version nach SemVer, dahinter der Git-Stand von `upload-seed.sh`, DG1.5), die Releases je
  Ring und die Version des Vaults. Darunter je Gerät Ring, Soll- und Ist-Version, Ergebnis (`ok`, `failed …`,
  `bad vN` = Version N ist gescheitert, der Agent wendet sie nicht erneut an (vorn in der Spalte;
  ausgeblendet, sobald eine neuere Version ok läuft; `$cfmPush host=<n> force=yes` wendet sie trotzdem an und
  löscht `bad`, wenn es klappt), `pend vN`, `fw X!` = Firmware X trotz Neustart nicht aktiv, `WLAN lokal` = AP ohne Verbindung zum CAPsMAN,
  sendet nur die lokale Kopie der `master`-SSID, DW1.6; `nicht aufgenommen` = Inventar-Eintrag ohne
  Geräteschlüssel, z.B. Platzhalter oder per `$cfmRegister` vorgemerkt – solche Geräte stößt der
  Manager nicht an, DO2.2), Secrets-Version, RouterOS-Version (bei offenem Auftrag mit Zielversion)
  und das Alter der letzten Meldung. Weicht bei einem Gerät Ist von Soll ab oder steht ein Apply aus,
  holt der Befehl dessen Status vorher selbst ab („frisch abgeholt: …“, je Gerät höchstens alle 15 s, nach
  `$cfmPush` sofort, DU1.5); alle übrigen Zeilen stammen aus dem letzten Manager-Tick.
* Die aktive Config jedes Geräts liegt in `cfm/state/<name>/export.rsc`, der letzte Audit in
  `audit.txt`, beides auch im Git.
* Logs: auf jedem Gerät `/log print where message~"cfm"`, zentral per Syslog (`syslog`), wenn ein
  Syslog-Server mitschreibt. Konfig-Änderungen und Anmeldungen (`system,info`) stehen nur dort, nicht im
  RAM-Puffer (`logMemory`, DU3.2) – ohne Syslog-Server gehen sie verloren (`"logMemory"="info"` holt sie zurück).
* `$cfmCollect host=<name>` holt Status und Export sofort statt beim nächsten Tick.

### 8.6 RouterOS-Updates

Updates laufen nur per Befehl:

```
$cfmUpgrade ver=7.25.1 host=sw1                         # sofort
$cfmUpgrade ver=7.25.1 ring=1 at="2026-10-01 02:00"     # einmaliges Wartungsfenster
$cfmUpgrade ver=7.25.1 all=yes check=yes                # Probe: Pakete, Platz - kein Auftrag
$cfmUpgrade                                             # offene Aufträge und ihr Stand
$cfmUpgrade cancel=yes ring=1                           # Auftrag zurückziehen
$cfmUpgrade ver=7.25.1 host=sw1 via=mirror mirror=192.168.10.50   # eingebautes Update vom Spiegel
$cfmUpgrade ver=7.25.1 host=core via=internet           # eingebautes Update, Gerät hat Internet
```

* Der Manager lädt vorher alle nötigen Pakete (`routeros` und Zusatzpakete wie `wifi-qcom`) für
  alle Architekturen der betroffenen Geräte von download.mikrotik.com nach `pkgPath` und prüft die
  NPK-Kennung am Dateianfang. Fehlt eines oder ist es ungültig, startet nichts; die Meldung nennt
  alle fehlenden Dateien auf einmal. Architektur, Pakete und freien Platz meldet jedes Gerät in
  seinem Status. Nicht aufgenommene Inventar-Einträge überspringt `ring=`/`all=yes` (DO2.2).
* Vor dem Auftrag zeigt eine Tabelle je Gerät Version, Architektur, Bedarf, freien Platz und
  Urteil. `check=yes` zeigt nur diese Tabelle und die fehlenden Pakete (mit Download-URL und
  Ablageort) – ohne Download und ohne Auftrag, auch auf dem Backup-Manager (DV1.4).
* **Platz:** Passen die Pakete plus 1 MB Reserve nicht in den gemeldeten freien Platz, bekommt das
  Gerät keinen Auftrag („zu wenig Platz … kein Auftrag“), die übrigen schon. Der Agent prüft vor
  dem Download noch einmal und lädt dann nichts („Platz fehlt: … KB frei, … KB nötig“ in
  `$cfmUpgrade`); nach dem Aufräumen einen neuen Auftrag erteilen (DV1.3). Geräte mit
  `flash/`-Verzeichnis melden keinen Wert (ihre Wurzel liegt im RAM) und werden nicht geprüft.
* Die Geräte holen die Pakete per SFTP vom Manager, prüfen die Größe und starten sofort bzw. zum
  Zeitpunkt `at` neu. RouterOS prüft die Signatur der Pakete beim Installieren.
* Eine ältere Zielversion bedeutet **Downgrade** (`/system/package/downgrade`); die Konfiguration
  bleibt erhalten.
* Vorabversionen gehen genauso (`ver=7.25beta5`, `ver=7.25rc1`). Sie zählen als älter als die fertige
  Version: 7.25beta5 < 7.25rc1 < 7.25 < 7.25.1. Von 7.24.4 auf 7.25beta5 ist also ein Update,
  von 7.25beta5 zurück auf 7.24.4 ein Downgrade.
* Die Geräte laden die Pakete sofort, nur der Neustart wartet auf das Fenster. Ist das Fenster
  schon vorbei, wenn die Pakete da sind (Gerät war offline, Download zu langsam), startet das
  Gerät nicht und meldet „Fenster verpasst“. Erteile dann einen neuen Auftrag.
* Läuft ein Gerät nach dem Neustart nicht mit der Zielversion, meldet es „fehlgeschlagen“ und
  versucht es nicht erneut.
* Erledigte Aufträge trägt der Manager selbst aus, Paketversionen ohne Einsatz löscht er.
* Nutze die Ringe: erst Ring 0, prüfen, dann die anderen.
* Der Manager braucht Internetzugang, die Geräte nicht. Die Pakete werden nicht auf den
  Backup-Manager gespiegelt, offene Aufträge brauchen den Primary.
* **Manager ohne Internet:** alle installierten Pakete der betroffenen Geräte (je Architektur, z.B.
  `routeros`, `wifi-qcom`, `container`, `iot` …) vorab nach `<pkgPath>/<ver>/` legen
  (`<paket>-<ver>-<arch>.npk`, bei x86 ohne Architektur). Welche ein Gerät hat, steht in dessen
  Status (`pkgs`); am einfachsten vorab `$cfmUpgrade ver=… all=yes check=yes` aufrufen, das listet
  alle fehlenden Dateien. Platz auf dem Manager beachten; nicht mehr gebrauchte Pakete einer
  laufenden Version darfst du von Hand löschen. Prüfe die Dateien vor dem Hochladen mit
  `tools/npk-verify.py <dateien|verzeichnis>` (DV1.4.1): NPK-Kennung und SHA-256 gegen die Prüfsumme, die MikroTik
  neben jedes Paket legt (`<paket>.npk.sha256`). Der Manager selbst prüft nur die NPK-Kennung – RouterOS kann per
  Skript keine SHA-256 rechnen.
* **Geräte mit 16 MB Flash** (hEX, CRS328 …) haben oft nur 2–3 MB frei, `routeros` braucht ~12 MB:
  Dort lehnt `$cfmUpgrade` den normalen Auftrag ab (TODO 38). Für sie gibt es das **eingebaute
  Update** (DV1.5, `via=`): Das Gerät lädt selbst und kommt mit wenig Flash zurecht (RouterOS lädt dann
  in den RAM). Der Manager braucht dafür keine Pakete und prüft keinen Platz.
  * `via=internet`: Das Gerät braucht selbst Internet (und DNS).
  * `via=mirror mirror=<IP>`: Für Geräte ohne Internet. Auf einem Rechner, den die Geräte
    erreichen, läuft `sudo tools/upgrade-mirror.py <ver>` (Port 80; er holt die Dateien bei Bedarf
    von MikroTik und speichert sie zwischen, ohne Internet vorher unter `<dir>/routeros/<ver>/`
    ablegen). Läuft dort schon ein Webserver auf Port 80, schreibt `--export <DocumentRoot>` die
    Dateien statisch hinein (z.B. `sudo tools/upgrade-mirror.py 7.24.5 --dir ~/.cache/cfm-upgrade-mirror
    --offline --export /var/www/html`, vorher ohne sudo mit `--prefetch` laden, danach
    `routeros/` wieder löschen). Der Agent leitet `upgrade.mikrotik.com` per statischem DNS-Eintrag
    (`cfm-sys:upgrade-mirror`) auf den Spiegel um und stellt das eingebaute Update auf HTTP; nach
    dem Update nimmt er beides zurück. Die Pakete sind von MikroTik signiert, RouterOS prüft das beim
    Installieren; der Spiegel prüft vorher die SHA-256-Prüfsumme von MikroTik (DV1.4.1) und liefert ein Paket mit
    falscher Prüfsumme nicht aus. Beim Wartungsfenster (`at=`) muss der Spiegel zu dieser Zeit laufen.
  * Nur Upgrades, und nur auf die Version, die Internet bzw. Spiegel anbieten: Bietet das Internet
    inzwischen eine neuere Version an, installiert der Agent nichts und meldet
    „fehlgeschlagen: internet bietet … statt …“. Vorabversionen holt er über den Kanal, in dem
    MikroTik sie anbietet: RCs (`7.25rc2`) über `testing`, Betas (`7.26beta3`) über `development`
    (`tools/upgrade-mirror.py` bietet sie im selben Kanal an).

### 8.7 Verkabelung und Netzplan

Alle Geräte betreiben die Nachbarsuche (LLDP, MNDP, CDP) auf ihren Bridge-Ports und melden
ihre Nachbarn je Port mit jedem Agent-Lauf.

```
$cfmLinks                  # Links und Abweichungen anzeigen, schreibt cfm/state/topology.md
$cfmLinks accept=yes       # aktuellen Stand als Soll (Baseline) einfrieren
$cfmLinks export=yes       # zusätzlich topology.dot (Graphviz) und topology.csv
```

* Status je Link: `ok` (beide Seiten melden), `einseitig`, `extern` (Gerät außerhalb von cfm,
  z.B. ein Telefon mit LLDP), `neu` (nicht in der Baseline) und `fehlt` (in der Baseline, aber
  nicht mehr gemeldet).
* Feste Erwartungen im Hostfile: `"links"={"ether1"="rtr1:ether2";"ether8"="-"}` (Gerät:Port,
  nur Gerät oder `-` für „hier hängt nichts“). Sie gelten sofort aus `work/`, ohne Release.
* `topology.md` enthält ein Mermaid-Diagramm (rendert in Gitea, GitHub, GitLab und vielen
  Editoren) und die Link-Tabelle; neue Links sind dick, fehlende gestrichelt gezeichnet. Die Datei
  wird nur bei Änderungen neu geschrieben und landet mit der Git-Sicherung im Repo.
* Der Manager prüft alle 15 Minuten selbst und schreibt neue Abweichungen ins Log (`cfm-NET014 Netz: …`).
* `$cfmChannels` zeigt die Kanäle der APs (und die des CAPsMAN, wenn er mitfunkt – `capsmanRadios`), live vom
  CAPsMAN abgefragt (`*`; sonst Stand des letzten Agent-Laufs, TODO 91), dazu in der Spalte `dBm` die Sendeleistung
  als `am Anschluss+Antennengewinn=EIRP` (TODO 96, z.B. `8+6=14` auf 5745, `24+6=30` auf 5500), und warnt, wenn zwei
  APs am selben Switch denselben Kanal nutzen. Die Kanäle wählt der CAPsMAN aus den Pools in `wifi.rsc` (Neuwahl `reselect`),
  feste Kanäle je AP über `radios`.
* `$cfmWifiScan [host=<ap>] [band=2|5|6] [duration=10s] [data=yes] [all=yes]` lässt alle APs nacheinander auf ihren Radios
  des Bands scannen (DW3.2); ohne `band=` 2,4 GHz, das sagt eine Zeile vor dem Scan. Ein Radio unter CAPsMAN-Kontrolle lehnt den Scan am AP ab; cfm scannt
  deshalb auf dem CAPsMAN am Interface `<AP>-<Band>g` (DW3.3), Radios ohne CAPsMAN direkt am AP.
  Funkt der CAPsMAN selbst mit (`capsmanRadios`), scannt er über sein Interface `<Name>-<Band>g`
  mit und steht im Vorschlag; ohne dieses Interface (Radios aus) bleibt er draußen.
  Unter 10 s Dauer liefert der CAPsMAN keine Ergebnisse, kürzere Angaben hebt der Befehl auf 10 s
  an. **Während des Scans verlässt das Radio seinen Kanal, verbundene Clients wechseln kurz zum
  Nachbarn** – also nicht zur Hauptnutzungszeit. Ausgabe je AP: fremde Netze nach
  Frequenz (Anzahl/stärkstes Signal), welche eigenen APs sich hören (BSSIDs vom CAPsMAN), die Kosten
  des aktuellen Stands und je ein Vorschlag für 1/6/11, 1/5/9/13 und 1/5/9 samt fertiger Zeile für
  `radios` in `wifi.rsc` (dort von Hand übernehmen, bestehende 5/6-GHz-Pins ergänzen, Release).
  Bei `band=5`/`6` schlägt er Kanal **und Breite** je AP vor, als Plan „wide“ und „robust“
  (DW3.9, [Kostenmodell 5/6 GHz](#kostenmodell-5-und-6-ghz-dw39)); die Zeile `radios` enthält dann
  alle Pins aus `wifi.rsc` mit den neuen 5/6-GHz-Pins.
  APs ohne Radio im Band (z.B. 6 GHz an einem Wi-Fi-6-AP) überspringt der Scan („kein Radio im Band“). Hören die APs
  auf 5/6 GHz gar nichts – auch einander nicht –, gibt es trotzdem einen Vorschlag (freies Spektrum: volle Breite);
  auf 2,4 GHz und ganz ohne Messung keinen (TODO 96).
  Leitfaden mit Ablauf und Abwägungen: [8.19](#819-wlan-kanäle-planen-dw392-dw393).
  Die Messung liegt in `state/wifiscan.json`; `data=yes` rechnet ohne neuen Scan, `host=<AP>`
  scannt nur diesen AP und ersetzt ihn in der letzten Messung desselben Bands (die übrigen behalten
  ihre Werte und müssen nicht erneut vom Kanal). Liegt dort eine Messung eines anderen Bands,
  ersetzt `host=` sie ganz – Messungen, die du behalten willst, vorher wegkopieren.

#### Kostenmodell des Kanal-Vorschlags (DW3.2)

Dieser Abschnitt gilt für 2,4 GHz (5 und 6 GHz: [eigener Abschnitt](#kostenmodell-5-und-6-ghz-dw39)). Der Vorschlag bewertet
jeden möglichen Plan – eine Frequenz je AP – mit einer Kostenzahl und nennt den billigsten. Die
Zahl hat keine Einheit; vergleichen lassen sich nur Pläne aus **derselben Messung**.

1. **Messung je AP:** jedes gehörte Netz mit BSSID, Frequenz des Hauptkanals (MHz) und Signal (dBm).
   Die BSSIDs der eigenen Sender liefert der CAPsMAN (Interface `<Name>-<Band>g` → MAC); ein so
   erkanntes Netz zählt als **eigener Nachbar** (je Paar „A hört B“ das stärkste Signal), alle
   anderen als **fremd**. Die eigenen SSIDs des scannenden APs (virtuelle APs) zählen gar nicht.
2. **Gewicht** eines Signals: `w(s) = s + 95`, mindestens 0. −95 dBm und schwächer zählen nicht,
   −75 dBm wiegen 20, −45 dBm 50.
3. **Überlappung** zweier Frequenzen in Vierteln, bei 20 MHz Kanalbreite und 5 MHz Raster:
   `d = |f1 − f2| / 5` (Abstand in Kanälen), `o = 4 − d` für `d < 4`, sonst 0. Gleicher Kanal 4,
   Nachbarkanal 3, zwei Kanäle daneben 2, drei daneben 1, ab vier Kanälen (1 und 5, 1 und 6) 0.
4. **Kosten eines APs `a` auf Frequenz `f`** durch fremde Netze: Summe über alle fremden Netze, die
   `a` hört, von `w(Signal) × o(f, Frequenz des Netzes)`, dazu die anderen Funknetze aus
   `wifi.rsc` → `others` (siehe unten).
5. **Kosten eines Plans `P`:** Summe der Fremdkosten aller APs auf ihrer Plan-Frequenz, dazu je
   gehörtem eigenem Nachbarn `2 × w(Signal) × o(P(a), P(b))`. Eigene Nachbarn zählen doppelt – sie
   senden den eigenen Verkehr, und ihren Kanal bestimmt der Plan selbst. Hören sich zwei APs
   gegenseitig, zählt jede Richtung für sich.
6. **Suche:** je Kanalsatz 1/6/11 (2412/2437/2462 MHz), 1/5/9/13 (2412/2432/2452/2472 MHz) und
   1/5/9 (2412/2432/2452 MHz, lässt oberhalb 2462 MHz Platz für Zigbee/Thread 24–26).
   Bis 6 APs prüft der Befehl alle Kombinationen (bei 4 Kanälen und 6 APs 4096), darüber
   schrittweise: alle APs auf dem ersten Kanal, dann dreimal reihum für jeden AP den besten Kanal
   bei festen übrigen. Bei gleichen Kosten bleibt der zuerst gefundene Plan.
7. **„Aktuell“** rechnet dieselbe Formel mit den Kanälen, die die APs gerade melden (Status-Feld
   `radios`), auch abseits der Raster. Die Zeile fehlt, solange ein AP keinen 2,4-GHz-Kanal meldet.

Beispiel: AP A hört ein fremdes Netz auf Kanal 6 (2437) mit −60 dBm (`w` = 35) und den eigenen AP B
mit −70 dBm (`w` = 25). A auf Kanal 5 (2432, `d` = 1, `o` = 3) und B auf 9 (2452, `d` = 4 zu A):
Fremdkosten 35 × 3 = 105, Nachbarkosten 2 × 25 × 0 = 0, zusammen 105. Mit A auf Kanal 1 (`d` = 5 zum
fremden Netz) sinken die Fremdkosten auf 0.

Grenzen: Gemessen wird am AP, nicht bei den Clients. Fremde Netze mit 40 MHz zählen nur mit ihrem
Hauptkanal, und fremde APs mit automatischer Kanalwahl wechseln womöglich später. Die Kosten
bilden die Auslastung der fremden Netze nicht ab, nur ihre Stärke. Den Vorschlag deshalb als
Anhaltspunkt nehmen und im Betrieb vergleichen (Paketverlust und Abbrüche auf 2,4 GHz). Die Formel
wertet einen fremden AP auf demselben Kanal als die stärkste Störung; in der Praxis teilen sich
Netze auf demselben Kanal die Sendezeit geordnet, halb überlappende stören sich eher.

#### Kostenmodell 5 und 6 GHz (DW3.9)

Bei `band=5` und `band=6` wählt der Vorschlag je AP eine Primärfrequenz und eine Breite. Einheit der Kosten: ein
fremdes Netz mit Gewicht 1 (Gewicht wie bei 2,4 GHz: `w(s) = s + 95`), die Ausgabe rundet auf ganze Zahlen ab.

1. **Kandidaten je AP:** Primärfrequenzen aus dem Pool in `channels`; eine Liste in `radios` ersetzt ihn für diesen AP
   (`"5640,5660,5680/40"`: auch die Breite höchstens 40), ein einzelner Pin kommt dazu. `all=yes` nimmt alle EU-Kanäle
   dazu (5 GHz 36–64 und 100–140, 6 GHz die PSC-Kanäle 5975, 6055 … 6375). Breiten 20/40/80/160 bis zur höchsten aus
   `width`. Zulässig sind nur ganze Blöcke in 5150–5350, 5470–5725 und (nur Pool-Kanäle) 5725–5850 MHz, 6 GHz
   5945–6425; `dfs` (je AP, sonst unter `channels`) `1min-cac` lässt Blöcke mit Wetterradar (5600–5650) weg,
   `no-cac` alle DFS-Blöcke.
   `radios` `"off"` nimmt den AP heraus.
2. **Blöcke im Raster:** 40/80/160 MHz ab Kanal 36 bzw. 149 (5 GHz) und Kanal 1 (6 GHz), wie RouterOS sie belegt –
   z.B. 5500/80 → 5490–5570, 5660/40 → 5650–5690, 6135/160 → 6105–6265. Fremde Netze bringen ihren Block aus dem
   Scan mit: `5700/ax/eeCe` (vier Buchstaben = 80 MHz, `C` an dritter Stelle = Primärkanal) → 5650–5730.
3. **Störung** eines Blocks `B` (fremd oder eigener Nachbar) an unserem Kanal: überdeckt `B` unseren Primärkanal
   (±10 MHz), zählt er voll, sonst halb mal Anteil der überlappten MHz an unserer Breite. Fremd: `w(s) ×` Anteil;
   eigener AP, den wir hören: `2 × w(s) ×` Anteil, jede Richtung für sich.
4. **DFS:** an APs mit lokalem Fallback (Rolle `ap`; ein AP, den das Inventar nicht kennt, zählt als AP) 20 je
   DFS-Block (5250–5725), 60 mit Wetterradar – im Fallback stünde der AP nach jedem Start 60 s bzw. 10 min still. Der
   CAPsMAN mit eigenen Radios hat keinen Fallback: kein Malus.
5. **Leistung** (EIRP, TODO 96): 3 je dB unter der besten Möglichkeit des AP, soweit die Messung sie belegt; nur
   angenommene Reserve über der gemessenen Leistung zählt 1 je dB. Grenze je Teilband (EU): 5150–5350
   23 dBm, 5470–5725 30, 5725–5850 14, 6 GHz 23. Gelesen wird **vor** dem Scan am CAPsMAN: `tx-power` aus `monitor`
   (am Anschluss) und der Antennengewinn (`antenna-gain` der Konfiguration, sonst `min-antenna-gain` des Radios),
   gespeichert unter `pw` in `state/wifiscan.json` (`tx`, `g`); EIRP = `tx + g`. Liegt sie mehr als 1 dB unter der
   Grenze ihres Teilbands, ist das die Grenze des Radios (100–140 bringt dann nichts); `txPower` (+ `g`) begrenzt
   immer. Liegt sie an der Grenze, verrät RouterOS nicht, ob das Radio auf 5470–5725 mehr kann (es meldet keine
   Höchstleistung) – angenommen ja, aber nur mit 1 je dB („Reserve bis 30 angenommen, zählt 1 je dB“): 7 dB Reserve
   wiegen den DFS-Malus (20) nicht auf, ein an 5180 gemessener AP bleibt ohne weiteren Grund auf 36–48. Mit voller
   Gewichtung (7 × 3 = 21) schob das Labor alle fünf APs eines Plans auf DFS. Misst ein Radio an einer Grenze unter
   23 dBm (5725–5850: 14), zählt der Abstand bis 23 wie gemessen, erst der Teil darüber als Reserve („bis 23 gerechnet
   wie gemessen …“, DW3.9.4): 23 dBm schafft jedes Radio, sonst bliebe ein AP auf 5745 mit 9 dB weniger, weil DFS mehr
   kostet. Ein AP ohne Messung zählt voll (wie bisher). Ein schwächeres Radio (hAP ax²:
   18 dBm am Anschluss auf allen 5-GHz-Kanälen) dann mit `txPower` auf seinen Höchstwert begrenzen. Ohne `g` (ältere
   Messung, 6-GHz-Radios melden keinen) gilt `tx` allein – das unterschätzt Radios mit Antennengewinn. Bis DW3.9.2
   rechnete der Vorschlag `tx` als EIRP: 5745–5825 kostete dadurch fast nichts (Hardware 2026-11-19: „robust“ schlug
   5825/20 statt 5180/80 vor, 9 dB weniger Leistung). Die Zeile „Leistung vor dem Scan“ der Ausgabe zeigt die Werte
   je AP.
6. **Pläne:** „wide“ zählt dazu 20 je fehlender Verdopplung bis zur höchsten Breite (80 statt 40: ≈ ein fremdes
   Netz mit −75 dBm voll überlappend). „robust“ lässt eigene APs, die sich hören, nicht überlappen und zählt die
   Breite nur bei Gleichstand; geht das nicht, steht „(ohne Überlappung eigener APs nicht möglich)“ dahinter.
7. **Suche** (DW3.9.2): Startpunkt ist der laufende Plan („Aktuell“) – kein Vorschlag ist schlechter als er. Dann alle
   Kombinationen der je AP besten K Kandidaten aus **verschiedenen Blöcken** (höchstens ~2000 Pläne, bei drei APs
   K = 12, bei fünf K = 4), danach zweimal reihum je AP alle Kandidaten bei festen übrigen, je zwei APs zugleich ihre
   sechs besten Blöcke und noch eine Runde je AP. Vorher waren die besten K oft derselbe Block mit anderem
   Primärkanal; bei fünf APs blieb die Suche so in einem lokalen Minimum (Hardware 2026-11-19: „breit“ Kosten 52,
   der laufende Plan 27).
8. **„Aktuell“** mit Kanal und Breite vom CAPsMAN, gelesen **vor** dem Scan (während des Scans meldet das Radio die
   Scan-Kanäle; mit `data=yes` live, sonst aus der Messung); Zusätze wie `/D` (DFS) in `5500/ax/Ceee/D` zählen nicht
   zur Breite (DW3.9.1). Liegt ein Kanal außerhalb der Kandidaten (z.B. 5660/80, über 5725), steht „(kein
   Kandidat)“ dahinter, und die Kosten fehlen.

Ausgabe (gekürzt, drei APs, die sich mit −50 dBm hören, zwei 80-MHz-Blöcke):

```text
Kandidaten (Kanal/Breite) je AP: ap1 24 ap2 24 cm1 24 - bis 80 MHz, Pool 5180,…,5560, dfs 1min-cac
Aktuell:          Kosten 200 ap1=5180/80 ap2=5200/80 cm1=5500/80
Vorschlag wide   Kosten 40  ap1=5220/40 ap2=5180/40 cm1=5500/80
  Anteile: fremde Netze 0, eigene APs 0, DFS 0, Leistung 0, Breite 40
  wifi.rsc: "radios"={"ap1"={"2"="2462";"5"="5220/40"};"ap2"={"2"="2437";"5"="5180/40"};"cm1"={"2"="2412";"5"="5500/80"}}
Vorschlag robust Kosten 0   …
```

Grenzen wie bei 2,4 GHz: gemessen am AP, Auslastung der fremden Netze unbekannt. Zusätzlich: der Scan sieht fremde
Netze nur auf Kanälen, die das Radio abhört, und die gemessene Leistung gilt für den Kanal zur Zeit des Scans.

##### Breit oder robust?

Beide Pläne rechnen dieselben Anteile – fremde Netze, eigene APs, DFS, Leistung –, sie unterscheiden sich nur in der
Breite:

| | „wide“ | „robust“ |
|---|---|---|
| Ziel | Durchsatz je AP | keine gegenseitige Störung der eigenen APs |
| Breite | 20 je fehlender Verdopplung bis zur höchsten Breite | nur bei sonst gleichen Kosten |
| eigene APs, die sich hören | dürfen überlappen, wenn die Breite das aufwiegt | überlappen nie (geht das nicht, steht es dabei) |
| typisches Ergebnis | 80 MHz, wo Platz ist; Überlappung bei schwach gehörten APs | schmaler, öfter DFS, weil mehr Blöcke gebraucht werden |

**Die Kosten der beiden Pläne sind nicht direkt vergleichbar**: „wide“ enthält den Anteil „Breite“, „robust“ nicht.
Vergleichen lassen sich die Anteile ohne „Breite“ – und die Kanäle selbst.

Woran man die Wahl festmacht:

* **„eigene APs“ im Plan „wide“ über 0** – wide lässt eigene APs überlappen. Hören sie sich stark (über etwa
  −70 dBm), teilen sie sich dort die Sendezeit, und Clients am Rand sehen beide; dann „robust“. Bei −85 dBm und
  schwächer kostet die Überlappung kaum etwas, und die Breite lohnt sich.
* **Viele Clients, Roaming, Telefonie und Video** (gleichmäßige Latenz wichtiger als Spitzenrate): „robust“.
  **Wenige Clients mit großen Übertragungen** (Backups, Streaming in hoher Auflösung): „wide“.
* **DFS:** „robust“ braucht mehr getrennte Blöcke und landet deshalb öfter auf DFS-Kanälen. An APs mit lokalem
  Fallback heißt das: nach jedem Start 60 s (Wetterradar 10 min) kein 5 GHz, bei Radar ein Kanalwechsel. Steht im
  Anteil „DFS“ von „robust“ deutlich mehr als bei „wide“, ist das der Preis.
* **Sind beide Pläne gleich**, gibt es keinen Zielkonflikt: Es ist genug Platz für die volle Breite ohne Überlappung.
* Die Rechnung kennt die Auslastung nicht. Im Zweifel „robust“ nehmen und nach ein paar Tagen mit `$cfmChannels` und
  dem Erleben der Nutzer vergleichen – ein Wechsel ist nur ein Release.

Beispiel (ein Standort, 18.11., drei APs; ap1 hört ap2 mit −74 dBm, ap1/cm1 −57, ap2/cm1 −52):

```text
Vorschlag wide   Kosten 61  ap1=5660/40 ap2=5180/80 cm1=5500/80
  Anteile: fremde Netze 0, eigene APs 0, DFS 20, Leistung 21, Breite 20
Vorschlag robust Kosten 40  ap1=5700/20 ap2=5660/40 cm1=5500/80
  Anteile: fremde Netze 0, eigene APs 0, DFS 40, Leistung 0, Breite 0
```

Ohne den Anteil „Breite“ liegen beide gleich (41 zu 40), keiner lässt eigene APs überlappen. „wide“ gibt ap2 80 statt
40 MHz und ap1 40 statt 20 MHz und braucht dafür nur einen DFS-Kanal (ap1) statt zwei – gewählt wurde „wide“
(Release v41). Der Anteil „Leistung 21“ (ap2 auf 5180: 7 dB unter 30 dBm) war ein Fehler: Die Leistung wurde nach dem
Scan gelesen und war dort unzuverlässig; das Radio schafft ohnehin nur 18 dBm (`monitor` 19.11.). Seit DW3.9.1 liest der Befehl sie vor dem Scan, der
Anteil fällt dort weg. Seit DW3.9.2 (Leistung als EIRP mit Antennengewinn) kann er als „Reserve bis 30 angenommen“
wiederkommen – ob ein Radio mehr kann, verrät RouterOS nicht; für solche hAP ax² `txPower` `"5"=18` setzen.

**Vorschlag übernehmen** (Ablauf an einem Standort 2026-11-18): die Zeile `"radios"=…` in `wifi.rsc` einsetzen – im
cfm-Editor nach einem WLAN-Scan per Knopf, z.B. ‚„wide“ übernehmen‘ (8.19) –,
`$cfmCheck`, `$cfmRelease`, Ringe durch (`$cfmPromote`; an den APs ändert sich nur der Fallback-Kanal, die Pins setzt
der CAPsMAN um). Der Apply am CAPsMAN provisioniert nur dessen eigene Radios neu und meldet die übrigen als
„CAP-Radio … veraltet“ – erst **`/system/script/run cfm-reprov`** am CAPsMAN bringt die APs auf die neuen Kanäle
(je ~3 s ohne WLAN, DW4.3). Danach `$cfmChannels` (alle mit `*`, keine Warnung „mehrfach“); DFS-Kanäle senden erst
nach der CAC (≥ 60 s). Mit isolierten VLANs vor DW1.12.2 danach `$cfmPush host=<AP>` je AP, damit die neu angelegten
virtuellen APs gleich in `cfm-iso` stehen.
`radios`/`txPower` für einen Manager, der ohne Gerät mit Rolle `capsman` selbst CAPsMAN ist und mit `capsmanRadios`
mitfunkt, sind zulässig – `$cfmCheck` warnt dort nicht (DW3.9.1).

#### Andere Funknetze im 2,4-GHz-Band (DW3.5)

Zigbee, Thread, Bluetooth und Funkbrücken wie Milight sieht der Scan nicht – die MikroTik-Radios
messen nur WLAN. Du trägst sie in `wifi.rsc` unter `others` ein, `$cfmWifiScan` rechnet sie in die
Kosten ein (auch mit `data=yes`; gelesen wird der Arbeitsstand in `work/`, kein Release nötig):

```
"others"={
  "zha"={"type"="zigbee";"ch"=25;"near"="ap1"};
  "otbr"={"type"="thread";"ch"="auto";"near"="ap2,ap3"};
  "milight"={"type"="milight-rgbw"};
  "bt"={"type"="ble"}
}
```

| `type` | Frequenzen | Gewicht an `near`-APs (übrige: ein Drittel) |
|---|---|---|
| `zigbee`, `thread` | `ch` 11–26: 2405 + 5 · (ch − 11) MHz; `"auto"` = Kanal vorschlagen | 60 |
| `milight-rgbw` / `-cct` / `-rgbcct` | 2411/2442/2473, 2406/2441/2476, 2410/2441/2472 MHz | 30 je Frequenz |
| `ble` | Advertising 2402/2426/2480 MHz | 20 je Frequenz |
| `bt` (classic) | alle 79 Kanäle 2402–2480 MHz | 2 je Kanal |

* **Gewicht:** wie ein fremdes WLAN mit `w(s)`; 60 entspricht −35 dBm. `near` nennt die APs, die
  neben dem Sender stehen (Koordinator, Bridge), durch Komma getrennt; dort zählt das Netz mit dem
  vollen Gewicht, an allen anderen APs mit einem Drittel. Ohne `near` überall ein Drittel. `"w"=<1–200>`
  ersetzt das Gewicht an den `near`-APs.
* **Überlappung** eines schmalen Senders mit einem WLAN-Kanal (Mitte `f`), `d` = Abstand in MHz:
  `d ≤ 9` → 4 (im Kanal), `d ≤ 13` → 1 (Seitenband), sonst 0. Zigbee 25 (2475) liegt 13 MHz über
  WLAN 11 → 1; Thread 24 (2470) liegt in WLAN 11 → 4.
* **Bluetooth classic** springt über das ganze Band und kostet auf jedem WLAN-Kanal fast gleich viel:
  Es erhöht die Zahlen, ändert den Vorschlag aber kaum. AFH meidet belegte Kanäle von selbst.
* **Kanalvorschlag:** Für jedes Zigbee-/Thread-Netz mit `"ch"="auto"` nennt der Befehl unter jedem
  Vorschlag den 802.15.4-Kanal, den dessen WLAN-Kanäle am wenigsten überdecken (APs aus `near`
  dreifach). Ein Kanal, auf dem schon ein anderes 802.15.4-Netz funkt, kostet 100, ein direkter
  Nachbarkanal 2. Hat der Koordinator die Energie je Kanal gemessen (`energy`, unten), kostet ein lauter Kanal mehr:
  dBm wie ein WLAN mit diesem Signal (`(dBm + 95) / 5`, −60 dBm = 7), Prozent mal 0,12 (100 % = 12) – zum Vergleich:
  ein voll überlappender AP kostet 4, an einem `near`-AP 12. Kanal 26 verliert jeden Gleichstand (manche Geräte können ihn nicht oder nur mit
  weniger Leistung), danach gewinnt der größere Abstand zum nächsten WLAN-Kanal.
* **`$cfmCheck`** prüft Typ, Kanal und Gewicht, warnt bei unbekannten `near`-APs, bei zwei
  802.15.4-Netzen auf demselben Kanal und wenn ein Pin in `radios` (2,4 GHz) einen festen
  Zigbee-/Thread-Kanal überdeckt – an einem AP aus `near`, ohne `near` an jedem AP.
* Einen Zigbee-Kanal wechselst du nur mit Aufwand (schlafende Endgeräte folgen erst beim Aufwachen,
  manche gar nicht), Thread wechselt über das Pending Dataset ohne Neuanlernen. Das Raster 1/5/9/13
  überdeckt das ganze Band; für ein Netz auf 24–26 eignen sich 1/6/11 (25/26) oder 1/5/9.
* Auch auf einem freien Kanal kann ein AP direkt neben einem Koordinator dessen Empfänger
  übersteuern: 1–2 m Abstand halten.

#### Werte finden: Kanal, Energie, `near` (DW3.5.1)

Die Einträge pflegst du von Hand. Beim Zusammentragen hilft `tools/rf-others.py` (fragt nach oder liest die Dateien
unten, gibt die Zeile `"others"={…}` aus) und im Konfigurations-Wizard der Abschnitt „Andere Funknetze“ (WLAN, unter
„Alle Optionen“). `"energy"={"11"=-82;"12"=-75;…}` ist optional, nur für `zigbee`/`thread`: ganze Zahlen, negativ =
dBm, sonst Prozent; `$cfmCheck` prüft Kanal 11–26 und Wert −100…100. Die Messung gilt am Ort des Koordinators – sie
sagt, welche 802.15.4-Kanäle dort ohnehin laut sind (WLAN der Nachbarn, Mikrowelle), und hilft bei `"ch"="auto"`.

| Quelle | Kanal | Energie je Kanal | mit `rf-others.py` |
|---|---|---|---|
| **Zigbee2MQTT** | Frontend unter Einstellungen (Settings, Advanced); `configuration.yaml` → `advanced: channel:`; MQTT `zigbee2mqtt/bridge/info` → `network.channel` | keine eigene Messung | `--z2m configuration.yaml` oder die gespeicherte `bridge/info` (`mosquitto_sub -t zigbee2mqtt/bridge/info -C 1 > info.json`) |
| **ZHA** (Home Assistant) | Einstellungen → Geräte & Dienste → Zigbee → Konfigurieren: Kanal; in der Diagnose unter `network_info.channel` | „Diagnose herunterladen“ der ZHA-Integration: `energy_scan` (Prozent je Kanal, gemessen beim Start von ZHA) | `--zha config_entry-zha-….json` |
| **OpenThread Border Router** (OTBR, auch das Add-on in HA, Matter über Thread) | `ot-ctl channel`; in HA: Thread-Integration → Netzwerk | `ot-ctl scan energy 300` (RSSI in dBm je Kanal, kurz vorher ohne Last messen) | Ausgabe beider Befehle in eine Datei, `--ot datei.txt` |
| **Andere Koordinatoren** (deCONZ/Phoscon, Hersteller-Bridges wie Hue oder IKEA) | in deren Oberfläche bzw. App, meist unter Gateway/Netzwerk | selten verfügbar | von Hand |
| **Milight/MiBoxer**, **BLE**, **Bluetooth classic** | fest (Tabelle oben), kein Kanal | – | nur Typ und `near` |

* **`near`:** die APs, die näher als etwa 5 m am Sender stehen oder im selben Raum – beim Koordinator (USB-Stick am
  Server, Bridge), nicht bei den Endgeräten. Mehrere mit Komma; die Namen wie im Inventar.
* **Mehrere Zigbee-/Thread-Netze** je ein Eintrag; zwei auf demselben Kanal meldet `$cfmCheck`.
* **hAP be³ Media als Messgerät:** Sein Thread-Funkmodul misst auch ohne Thread-Netz, der OpenThread Border Router läuft
  als Container (App `otbr`, braucht einen Speicher am USB-Port). Ohne Netz erst `ot-ctl ifconfig up`; `ot-ctl channel`
  zeigt dann nur die Vorgabe 11 – `"ch"="auto"` eintragen, nicht 11. Rund um den eigenen 2,4-GHz-Kanal misst das Gerät
  vor allem sein eigenes WLAN.
* **Werte veralten:** Ein neuer Nachbar oder ein umgestellter AP ändert die Energie. Nach einem Kanalwechsel des WLANs
  lohnt ein neuer Scan am Koordinator, bevor du den 802.15.4-Kanal anfasst.

### 8.8 WireGuard-Fernzugang

Für Admins, die Geräte ohne direkten Laptop-Zugriff erreichen müssen (kein Agent-Forwarding im
RouterOS-SSH-Client, daher kein Sprung über einen Manager möglich): ein WireGuard-Tunnel zum
Router (Rolle `router`), dessen Peers als Zone `mgmt` zählen – volle Rechte wie ein Gerät im
MGMT-VLAN. Siehe `wireguard.rsc`.

**Server (einmalig pro Peer):**

1. Public Key des Admin-Laptops besorgen (siehe Client unten, Schritt 1).
2. Einmalig ein eigenes Subnetz in `wireguard.rsc` → `net` festlegen (darf keins von `vlans.rsc`
   sein, `$cfmCheck` prüft das). Dann je Peer eintragen: `"peers"={"<name>"={"pubkey"="<PUBKEY>";
   "addr"=<Host-Teil in net, frei>}}` → `$cfmRelease` + `$cfmPromote` bis zum Ring des Routers.
3. Schlüssel des Routers (DR4.2): Alle Router haben denselben, Vault-Eintrag `wg.admin`. Beim ersten
   Release mit Peers übernimmt der Manager den Schlüssel eines Routers, der `wg-admin` schon hat
   (bestehende Clients behalten den Server-Schlüssel), sonst erzeugt er einen; verteilt wird er
   per Secret-Push. Ein Router mit anderem Schlüssel (neu angelegt, von Hand geändert) fordert beim
   Apply selbst einen Secret-Push an. Öffentlichen Schlüssel abrufen: `/interface/wireguard/print`
   auf einem Router. Eigenen Schlüssel setzen: `$cfmSecret key=wg.admin value=<privat>`.
   Beim Update auf diese Version braucht es zwei Releases: `$cfmRelease` läuft mit der
   Manager-Bibliothek, die der Manager zuletzt selbst angewendet hat. Das erste Release bringt die
   neue mit, erst das zweite übernimmt bzw. erzeugt den Schlüssel; danach `$cfmSecretPush`.
   **Mit VRRP:** Endpoint ist die VIP des WAN-VLANs (`wan.if` = `vlan<VID>`), z.B. per
   Portfreigabe am Internet-Router auf diese VIP. `wg-admin` läuft nur auf dem Master dieses VLANs
   (umgeschaltet wie DHCP); die Backups routen das WG-Netz über die MGMT-VIP zum Master (`rt:wg`),
   so erreichen Peers auch die Backup-Router. Damit die Antworten von der VIP kommen (sonst wechselt
   der Client auf die eigene Adresse des Masters), lenkt eine `dst-nat`-Regel VIP:`listenPort` auf die
   eigene Adresse. Nach einem Wechsel des Masters baut der Client den Tunnel mit dem nächsten
   Handshake neu auf (`persistent-keepalive` setzen; gemessen etwa 15 s Unterbrechung je Wechsel, weil
   der neue Master die Sitzung nicht kennt).
4. Firewall/Routing laufen automatisch mit: eigene Adresse (Host `.1`) auf der
   WireGuard-Schnittstelle (die verbundene Route fürs ganze Subnetz entsteht daraus von selbst,
   kein Proxy-ARP, keine Route je Peer nötig), das Subnetz in `cfm-mgmt` (Zugriff auf die eigenen
   Dienste des Routers) und eine offene Eingangsregel für den `listenPort` (UDP, von überall –
   Sicherheit kommt aus der Kryptografie, nicht aus einer Quell-IP-Beschränkung). Geräte ohne Rolle
   `router` mit eigenem Ausgang (Hostfile `gw`) bekommen die Route ins WG-Netz über das
   MGMT-Gateway (`rt:wg`), sonst gingen ihre Antworten an den Internet-Router.

**Client (Linux mit NetworkManager, `tools/wg-client-setup.sh` statt GNOME-Panel):**

```
# 1) Einmalig: Schlüsselpaar erzeugen, Public Key für wireguard.rsc ausgeben
tools/wg-client-setup.sh genkey

# 2) Sobald der Router den Peer kennt (siehe oben) und dessen Public Key bekannt ist:
tools/wg-client-setup.sh connect --name cfm-mgmt \
  --endpoint <router-WAN-address-or-VIP>:<listenPort> --server-pubkey <ROUTER-PUBKEY> \
  --address <peer-addr-from-wireguard.rsc>/32 --allowed-ips <WG-subnet from wireguard.rsc "net", e.g. 192.168.250.0/24>,<MGMT-network, e.g. 192.168.10.0/24>
nmcli connection up cfm-mgmt
```

Mit VRRP ist der Endpoint die VIP des WAN-VLANs (bzw. die Portfreigabe des Internet-Routers darauf),
der Public Key ist für alle Router derselbe (`wgpub` in `meta/vault.dat`). Das Skript setzt
`PersistentKeepalive` standardmäßig auf 25 s (`--keepalive`): Nach einem Wechsel des Masters steht der
Tunnel damit mit dem nächsten Handshake wieder.

`allowed-ips` braucht sowohl das WG-Subnetz selbst (um den Router unter seiner `.1`-Adresse zu
erreichen) als auch die Netze, die man über den Router routen will (z.B. das MGMT-VLAN, um andere
Geräte zu erreichen).

`--allowed-ips` bewusst eng auf die tatsächlich benötigten Subnetze fassen (nicht `192.168.0.0/16`
o.ä.) – sonst überlagert die Route das eigene lokale Netz des Laptops, falls es zufällig auch im
`192.168.0.0/16`-Bereich liegt, und bricht die normale Internetverbindung während der Tunnel aktiv
ist. Bei mehreren WireGuard-Verbindungen (z.B. weitere Standorte) auf sich nicht überschneidende
`allowed-ips` achten.

### 8.9 Benachrichtigungen (DU4.1)

Der Primary-Manager meldet Zustandswechsel per HTTP-POST an `global.rsc` `notify.url`, am Ende jedes
Manager-Ticks (`mgrTick`). Gemeldet wird jeweils einmal beim Eintreten (`"state":"on"`) und einmal,
wenn der Zustand wieder in Ordnung ist (`"off"`); offene Meldungen stehen in `meta/notify.dat`.

| `ev` | wann |
|---|---|
| `apply` | Gerät meldet einen Apply-Fehler, Rollback (`failed …`, `rollback-watchdog`) oder eine noch aktuelle `bad`-Version |
| `silent` | kein neuer Status seit `notify.stale` (Standard 30 min; Uhr des Geräts wie bei `$cfmStatus`) |
| `wlan` | AP läuft im lokalen Fallback (kein CAPsMAN verbunden, DW1.6) |
| `bpdu` | ein Bridge-Port ist von BPDU-Guard gesperrt (Rolle disabled, inaktiv bis zum Aus- und Einschalten; Text nennt die Ports, TODO 100) |
| `update` | RouterOS-Update fehlgeschlagen, Fenster verpasst oder zu wenig Platz |
| `tls` | Zertifikat eines Geräts (DS3.6.1): Fehler beim CSR oder Import (`st` `err` im Agent-Status), oder es läuft in weniger als `notify.tlsWarn` ab (Standard 14 Tage; die Erneuerung beginnt 30 Tage vorher, die Meldung heißt also: sie hängt). Ohne Zertifikat (gerade eingeschaltet, Resttage `-` in `$cfmTlsStatus`) keine Meldung |
| `license` | CHR-Lizenz des Managers: `next-renewal-at` mindestens einen Tag überfällig, oder `deadline-at` näher als `notify.licWarn` (Standard 14 Tage) |
| `onboard` | Onboarding gescheitert oder abgelaufen, oder es wartet auf die Freigabe des device-mode am Gerät (`"state":"once"`, kein „wieder ok“; DO1.9) |
| `primary` | nur vom **Backup-Manager**: Spiegel-Abruf per SFTP beim Primary scheitert seit `notify.stale` (`device` = Primary) |
| `primary-tick` | nur vom Backup-Manager: Primary erreichbar, aber der neueste gespiegelte Gerätestatus ist älter als `notify.stale` – sein Manager-Tick steht |
| `dnsreq` | nur von einem **Router** mit DNS-Selbstbedienung (DN3.2, 8.14), direkt und sofort, nicht über den Manager-Tick: ein Client hat eine Domain freigeschaltet (`result` `allowed`), verlängert (`extended`) oder wurde wegen `self.deny` abgewiesen (`denied`); `"state":"once"`, `level` `action`, dazu `domain`, `client`, `result`, `until` (Ablauf, Unixzeit), `key` `dnsreq:<Domain>`. Ohne Wiederholung: Kommt sie nicht an, steht nur im Log des Routers `cfm-XDQ002 DNS-Freischaltung: Meldung nicht zugestellt: …` |
| `ros` | neue RouterOS-Version im Kanal `rosChannel` (einmal am Tag bei `upgrade.mikrotik.com` gefragt), wenn ein aufgenommenes Gerät älter ist (`"on"`, offen in `meta/notify.dat` `roso`). `"off"`, sobald kein Gerät mehr älter ist (in jedem Tick geprüft, also kurz nach dem letzten `$cfmUpgrade`), oder `"off"` mit „überholt durch …“, wenn eine neuere Version kommt, bevor alle aktualisiert sind – dann erst danach das `"on"` der neuen. Absichtlich ausgelassene Geräte halten die Meldung offen: beim Empfänger abhaken (TODO 64) |

Die Namen in `ev` sind feste Werte für Empfänger, in jeder Sprache gleich (DG1.7.2).
Zusätzlich trägt jede Meldung `level`, `device` und `message` für einfache Empfänger: `level` ist
`error` (`apply`, `onboard`, `silent`, `primary`, `primary-tick`), `warning` (`wlan`, `bpdu`, `tls` und jedes „wieder ok“), `action`
(Admin-Eingriff nötig: `update`, `license`, `ros`) oder `info` (Probemeldung); `device` ist das
betroffene Gerät (bei `ros` der Manager), `message` gleich `text`. `key` ordnet `"on"` und `"off"` ohne
Textvergleich einander zu: `<ev>:<host>` (z.B. `apply:ap1`), bei `ros` `ros:<Version>` mit dem Feld `ver`
(TODO 64); ein Empfänger, der aus Meldungen Aufgaben macht, schließt mit dem `"off"` die Aufgabe mit
demselben `key`. Für `ros` braucht der Manager
einen Weg zu `upgrade.mikrotik.com` (HTTPS). Der Backup-Manager meldet nur `primary`/`primary-tick`
(Zustand in `meta/notify-b.dat`) und braucht dafür ebenfalls einen Weg zu `notify.url`. `stale` muss
größer sein als das Agent-Intervall `interval`, sonst gelten Geräte zwischen zwei Läufen als stumm.

Body (UTF-8):
`{"site":"Haus","host":"ap1","ev":"apply","state":"on","msg":"cfm-NTF092 Apply-Fehler: failed …","text":"Haus: ap1 - cfm-NTF092 Apply-Fehler: failed …","time":"2026-10-08 12:00:00","level":"error","device":"ap1","message":"Haus: ap1 - cfm-NTF092 Apply-Fehler: failed …","key":"apply:ap1"}`.
`text` ist fertig zum Anzeigen. Kommt eine Meldung nicht an (Log `cfm-NTF003 Meldung nicht zugestellt …`),
bleibt sie offen und der nächste Tick versucht es erneut. Probe: `$cfmNotify test=yes`. Die Adresse des
Empfängers muss der Manager erreichen (Route, Firewall des Gateways); das MGMT-VLAN braucht dafür kein
Internet. Einrichtung in Home Assistant: [home-assistant.md](home-assistant.md#7-benachrichtigungen-von-cfm).
Zum Ausprobieren ohne Home Assistant: `tools/chr-lab/notify-sink.py <port> <datei> --bind 0.0.0.0`
schreibt jede Meldung als JSON-Zeile.

### 8.10 WLAN-Clients und Roaming ansehen (DU2.2)

Ohne Home Assistant (6.7) zeigt das Lesezeichen **cfm-Monitor** (bis 2026-10-16 „cfm-WLAN“) im Reiter
**WLAN** die Clients aller APs direkt in WebFig des CAPsMAN. Der Reiter **Suche** gehört zu 8.11.

1. Einmalig `tools/editor/install.html` im Browser öffnen und den Knopf „cfm“ in die
   Lesezeichen-Leiste ziehen (dasselbe Lesezeichen wie für den cfm-Editor, 8.1, DT3.2).
2. WebFig des **CAPsMAN** öffnen (Gerät mit Rolle `capsman`, ohne sie der Primary-Manager), „cfm“
   anklicken und anmelden – ein User mit Leserecht genügt; auf dem Manager „cfm-Monitor“ wählen. Auf einem anderen Gerät nennt
   der Reiter WLAN den CAPsMAN (aus dem Manifest des Geräts) mit Link zu dessen WebFig.
   Voraussetzung ist der Dienst `www` in `services`.
3. Oben je AP eine Kachel mit Frequenzen und den verbundenen Clients (Band, Signal in dBm, seit
   wann; nach einem Wechsel kurz gelb mit dem vorigen AP). Darunter die Zeitleiste: eine Zeile je
   Client, Farbe = AP (kräftig 5/6 GHz, blass 2,4 GHz), Linie = Signal von −90 bis −30 dBm, ▼ =
   Wechsel; der Tooltip nennt Interface, Zeitraum und Signalbereich. Ganz unten die Ereignisse
   (Wechsel, verbunden, getrennt).

Abfrage alle 5, 10 oder 30 s, Zeitraum 15 min bis 24 h. Das Lesezeichen ändert nichts am Gerät.
Aufgezeichnet wird nur, solange die Ansicht offen ist; das Aufgezeichnete bleibt 24 h im Browser
(`localStorage`), auch über ein Neuladen hinweg. Was vor dem Öffnen geschah, liest es aus dem Log
des CAPsMAN (schmale Abschnitte); das reicht nur so weit zurück wie dessen RAM-Puffer (1000 Zeilen). Namen kommen aus den DHCP-Leases
des Geräts (Name aus `leases.rsc`, sonst der Hostname des Clients), sonst steht die MAC da; ein Klick
auf den Namen vergibt einen eigenen (nur im Browser). Zum Roaming-Test die Ansicht beim Durchlaufen
des Gebäudes offen lassen, Abfrage alle 5 s.

### 8.11 Geräte finden (DU1.4)

`$cfmFind` beantwortet „wo hängt dieses Gerät?“. Der Manager fragt dafür alle aufgenommenen Geräte
live per SSH ab: die gelernten MACs der Bridge, die ARP-Tabellen, die DHCP-Leases und auf dem CAPsMAN
und den APs die angemeldeten WLAN-Clients. Das dauert etwa eine Sekunde je Gerät und ändert nichts.

```
$cfmFind 3a:f0                  # Teil einer MAC (auch 3af040cebd27 oder 3A-F0-…)
$cfmFind 192.168.30.5           # Teil einer IP
$cfmFind drucker                # Name aus leases.rsc oder aus einer DHCP-Lease, groß/klein egal
$cfmFind host=sw1 port=ether7   # was hängt an diesem Port?
$cfmFind ap=ap2 ssid=gast       # Clients eines APs in einer SSID
$cfmFind signal=-75             # WLAN-Clients mit -75 dBm oder schwächer
$cfmFind vlan=40                # alles in VLAN 40
```

Der Text sucht in MAC, IP, Namen, Gerät:Port, dem Nachbarn am Port, AP und SSID. Filter und Text lassen sich kombinieren;
`host=` meint bei WLAN-Clients den AP. Eine Zeile je Treffer:

```text
MAC               IP              Name                 Ort                        VLAN Info
3A:00:00:00:0A:01 192.168.30.120  handy-gast           ap2 2g                     30   gast -60 dBm 154 Mbit/s seit 02:27:52
02:00:00:00:0C:01 192.168.30.50   drucker              sw1 ether7                 30
02:00:00:00:0C:02                                      sw1 ether9                 30   Nachbar mini-switch, 3 MACs am Port
```

* **Ort** ist der Port, an dem das Gerät wirklich hängt: ein Port ohne verwalteten Nachbarn
  (LLDP/MNDP). Sieht man eine MAC an mehreren solchen Ports, gilt der mit den wenigsten MACs. Ein
  Port zu einem fremden Switch oder Hypervisor sieht viele, der Port des Geräts wenige. „Nachbar …“
  nennt ein fremdes Gerät mit LLDP an diesem Port, „N MACs am Port“ zeigt, dass dort mehr hängt.
* **cfm-Gerät, per LLDP**: ein eigenes Gerät; als Ort gilt der Port, an dem ein anderes es per LLDP/MNDP
  sieht, als VLAN das MGMT-VLAN. Ein zentraler Switch hat viele solche Links („N Links per LLDP“).
* **über Uplink zu …**: Die MAC war nur an Ports zu verwalteten Geräten zu sehen, z.B. ein Gerät hinter
  einem Port, an dem auch ein verwaltetes Gerät hängt. **nur ARP/Lease bei …**: Das Gerät kennt die IP,
  aber keine Bridge hat die MAC gerade gelernt (Gerät still oder aus).
* **Name** kommt aus `leases.rsc`, aus den DHCP-Leases der Geräte und bei eigenen Geräten aus dem
  Inventar; die feste Adresse aus `leases.rsc` zählt auch dann als IP, wenn kein Gerät sie gerade kennt. In Netzen mit fremdem DHCP (z.B. Fritz!Box) kennt cfm IPs nur aus der ARP-Tabelle eines
  eigenen Routers mit Adresse im VLAN, Namen nur aus `leases.rsc`.
* Ein Gerät, das nicht antwortet, steht mit „nicht erreichbar“ bzw. „keine Daten“ vor der Tabelle.
* Kein Verlauf: Die Suche sieht nur, was die Geräte gerade wissen (Bridge-Einträge verfallen nach
  einigen Minuten Stille). Den Verlauf soll ein Monitoring wie LibreNMS liefern (TODO 54).
* `quiet=yes` lässt die Tabelle weg und gibt die Treffer als Liste zurück (für Skripte und das
  Lesezeichen). `data=<datei>` wertet gespeicherte Antworten aus statt die Geräte abzufragen (Labor).

**Im Browser:** Das Lesezeichen **cfm-Monitor** (8.10) hat einen Reiter **Suche**. Er geht nur in WebFig
des Managers (auf einem anderen Gerät nennt er dessen Adresse) und braucht einen User der Gruppe full,
weil er `$cfmFind` auf dem Manager startet. Felder für Text, Gerät, Port, AP, SSID, VLAN und Signal; die
Treffer stehen in einer Tabelle, sortierbar per Klick auf die Spalte. Ein Klick auf Gerät, Port, AP,
SSID, VLAN oder MAC sucht danach, z.B. „was hängt noch an diesem Port?“. Eigene Namen aus dem Reiter
WLAN gelten auch hier.

### 8.12 LibreNMS: SNMPv3 und Syslog (DU4.3)

LibreNMS übernimmt Verlauf und Messwerte (Port-Graphen, FDB/ARP mit Suche, LLDP-Karte, Alerts) und
sammelt den Syslog. Steht der Server in einem Client-VLAN, bekommt er eine **zweite Schnittstelle im
MGMT-VLAN** (feste Adresse, ohne Gateway, kein IP-Forwarding); SNMP und Syslog laufen nur über diese
Adresse. Der input-Block lässt das MGMT-Netz ohnehin durch, auf genau diese Adresse beschränkt die
SNMP-Community selbst – nicht `mgmtExtra`, das vollen Management-Zugang gäbe.

```
# global.rsc
"syslog"="192.168.10.31";
"snmp"={"from"={"192.168.10.31"};"user"="librenms";"auth"="SHA256";"contact"="admin@example.org";"location"="Haus"};
# am Manager (je mindestens 8 Zeichen), dann releasen
$cfmSecret key=snmp.auth value="…"
$cfmSecret key=snmp.priv value="…"
```

Die Rolle `base` legt auf jedem Gerät die Community `librenms` an (authPriv, `auth` SHA256 bzw.
SHA1/SHA384/SHA512 – SHA256 bis SHA512 erst ab RouterOS 7.25; ältere Geräte bekommen keine Community, das Log
warnt mit `cfm-XSN002`, SNMP fehlt dort bis zum Update –, Verschlüsselung AES – 128 Bit, mehr kann RouterOS nicht –, nur lesend, nur von
`from`), schaltet die Standard-Community `public` ab (v1/v2c ohne Passwort; löschen lässt RouterOS sie
nicht) und SNMP ein, mit `contact` und `location` (je Gerät überschreibbar per Hostfile `location`). Bis
der Secret-Push die Passwörter bringt, trägt die Community Zufallswerte; legt der Apply sie neu an, fordert
er den Push an (SV 0), der Manager schickt die Passwörter mit seinem nächsten Tick (sofort: `$cfmSecretPush`).
In LibreNMS: Gerät per Adresse aus dem MGMT-VLAN, SNMP v3, `authPriv`, Benutzer `librenms`, dieselben
Protokolle. Hinterlegt man die v3-Daten einmal zentral (bis 26.x Global Settings → Poller → SNMP → „SNMP v3
Authentication“ bzw. `snmp.v3`, neuere Versionen: Secrets und `snmp.default_credentials`), legt
`lnms device:add --v3 -d '{{ $sysName_fallback }}' <adresse>` die Geräte ohne Passwort auf der Kommandozeile an.
Fällt `snmp` weg, entfernt der nächste Apply die Community; SNMP selbst bleibt eingeschaltet,
antwortet aber niemandem mehr (`public` bleibt aus). Syslog: `syslog` auf die MGMT-Adresse des Servers,
`syslogFormat` `syslog` (Standard). Mit Graylog als Syslog-Server zeigt LibreNMS dessen Meldungen je Gerät (8.15).

### 8.13 Internet-Router im LAN: VIP als Gateway mit `asymRouting` (DR3.2)

**Ausgangslage.** Steht der Internet-Router (z.B. ein DSL- oder Kabel-Router) im selben Netz wie die Clients und ist
dieses Netz zugleich das WAN der cfm-Router (DR3.1), behalten die Clients ihn als Gateway (`dhcpGw`, DN1.2). Der
Internet-Router reicht Verkehr in die übrigen VLANs über statische Routen an die VIP weiter. Fällt er aus,
sind auch die Wege zu den internen Netzen weg – er ist ein Single Point of Failure für das ganze Haus.

**Warum die VIP als Gateway ohne Schalter nicht geht.** Ein Host mit Gateway VIP schickt Verkehr ins Internet
an den Router, der ihn ins selbe Netz zum Internet-Router weiterreicht. Die Antwort kommt vom Internet-Router
direkt zum Host (gleiches Netz). Der Router sieht nur die eine Richtung; bei TCP ist das zweite Paket für ihn
`invalid`, die Firewall verwirft es (`drop invalid`). Ping geht, TCP nicht.

```text
hin:    Host → VIP (cfm-Router, ohne conntrack) → Internet-Router → Internet
zurück: Internet → Internet-Router → Host            (direkt, am Router vorbei)
```

**Was `"asymRouting"="internet"` macht.** Am WAN-VLAN in `vlans.rsc` gesetzt, legt die Rolle `router` eine
Regel in `/ip/firewall/raw` an: `prerouting`, herein über die Liste `WAN`, Quelle = Netz des VLANs, Ziel
außerhalb von `cfm-private` → `notrack`. Ungetrackter Verkehr hat keinen Zustand und ist nie `invalid`; der
forward-Block nimmt ihn mit `established,related,untracked` an. Verkehr zwischen den VLANs bleibt
verfolgt, die Zonen-Policy gilt dort unverändert.

```
:global cfmVlans {
  "20"={"name"="LAN";"zone"="lan";"gw"=2;"dhcp"="20-150";"dhcpGw"=1;"lease"="10d";"asymRouting"="internet"};
  ...
}
```

**Folgen**
* Hosts mit Gateway VIP erreichen die internen Netze immer über die Router – auch ohne Internet-Router. Für
  welche Hosts das gilt, entscheidest Du über deren Gateway: feste Adresse von Hand oder für alle
  DHCP-Clients `dhcpGw` entfernen (dann bekommen sie `gw`). Hosts mit dem Internet-Router als Gateway merken
  vom Schalter nichts.
* Der Internet-Router sieht weiter die echten Absenderadressen (kein NAT): Kindersicherung, Zähler und
  Portfreigaben je Gerät bleiben. Eine Portfreigabe auf einen Host mit Gateway VIP sollte auch gehen: Die
  Anfrage kommt direkt, die Antwort über den Router ohne conntrack (nicht getestet).
* Fällt der VRRP-Master aus, laufen bestehende Verbindungen weiter – es gibt keinen Zustand, der verloren geht.
* Nur der Upload läuft durch die CPU des VRRP-Masters, Downloads kommen direkt vom Internet-Router.
* Die Router schicken solchen Hosts ICMP-Redirects („nimm direkt den Internet-Router“), weil Pakete im selben
  Netz zurückgehen (`/ip/settings send-redirects=yes`, Standard von RouterOS). Folgt ein Host – Linux tut das –,
  geht sein Verkehr zu diesem Ziel direkt, auch zu den Netzen aus DR3.2.1; der Zähler der `raw`-Regel bleibt
  dann bei 0. Das stört nicht, beide Wege funktionieren, und der Router hat weniger Last; die Regel greift für
  Hosts, die Redirects ignorieren. cfm lässt den Standard deshalb stehen (TODO 118). Soll aller Verkehr über
  den Router laufen (Firewall und Zähler sehen alles), `send-redirects=no` in den Hostfiles der Router setzen.
* Die Firewall der Router prüft diesen Verkehr nicht. Die Policy muss die Zone ohnehin ins Internet lassen
  (`lan` → `wan`); eingehender Verkehr aus dem Internet läuft weiter nur über den Internet-Router.
* Nicht kombinierbar mit NAT der Zone ins Internet (`*wan`, `wan@…`, NAT auf Freigabelisten): ungetrackter
  Verkehr wird nicht übersetzt. Hat die Zone NAT, setzen die Router die Regel nicht und warnen im Log;
  `$cfmCheck` warnt ebenso. Eine NTP-Umleitung (`ntp`) des VLANs greift für Ziele im Internet nicht, ein
  `limit` bremst ins Internet nur den Upload (`$cfmCheck` warnt).

**Netze hinter dem Internet-Router (DR3.2.1).** Dasselbe Problem tritt bei privaten Zielen auf, die der
Internet-Router selbst erreicht – typisch ein VPN zu einem anderen Standort (Fritz!Box-LAN-LAN-WireGuard). Von dort
kommt die Anfrage direkt zum Host; antwortet der über die VIP, sieht der Router nur diese Richtung. Hosts mit dem
Internet-Router als Gateway sind erreichbar, Hosts mit der VIP nicht. Abhilfe: das Netz in die Liste aufnehmen, je
Netz entsteht eine weitere `notrack`-Regel mit diesem Ziel:

```
  "20"={…;"dhcpGw"=1;"asymRouting"={"internet";"192.168.99.0/24"}};
```

* Ein Netz braucht keine Policy (der Verkehr läuft ungeprüft, wie bei `internet`) und verträgt NAT der Zone ins
  Internet. Es darf kein eigenes VLAN und nicht das WG-Netz der Admin-Peers sein (`$cfmCheck`: Fehler).
* Führt eine Standortkopplung (8.17) dasselbe Netz und hat ihr Eintrag einen `pubkey`, lassen die Router die Regel
  aus und warnen: Dann laufen beide Richtungen über den Router, und ein ungetrackter Hinweg zerrisse die
  Verbindungen aus dem Tunnel. Beim Wechsel vom VPN des Internet-Routers auf die Standortkopplung reicht also der
  `pubkey`; den Listeneintrag danach aufräumen (`$cfmCheck` erinnert daran).

**Prüfen.** `/ip/firewall/raw/print stats where comment~"cfm:raw"` – der Zähler steigt mit dem Upload der Hosts
mit Gateway VIP, die keinen Redirect befolgen (siehe oben); `/ip/firewall/filter/print stats where connection-state~"invalid"` steigt bei deren Verkehr
nicht mehr. `$cfmShow` nennt den Schalter am VLAN („Internet asymmetrisch“, je Netz „<Netz> asymmetrisch“).

**Rückweg.** Schlüssel entfernen und releasen: Die Regel verschwindet, Hosts mit Gateway VIP kommen nicht mehr
ins Internet (vorher auf den Internet-Router zurückstellen). Der saubere Endzustand ist ein eigenes
Transfernetz für den Internet-Router (dann ist die VIP für alle das Gateway, auch für einen zweiten
Internet-Anschluss); dort entfällt der Schalter.

### 8.14 DNS: Sperren ansehen und freischalten (DN3.1, DN3.2, DN3.2.1)

Die Router sperren Werbung und Tracker nach `dns.rsc` (`adlists`, 4. Datenmodell). Klemmt dadurch eine
Seite, gibt es drei Wege:

* **Du als Admin, dauerhaft:** Domain in `dns.rsc` `allow` eintragen, `$cfmRelease` – gilt auf allen Routern.
* **Du als Admin, nachsehen:** auf dem Router `/log/print where buffer=cfmdns` (gesperrt: `done query: #<n> <Name>`
  ohne Antwort dahinter), oder bequemer das Lesezeichen cfm-DNS mit deinem Admin-User:
  Es zeigt alle Clients.
* **Der Client selbst, befristet:** mit `self` in `dns.rsc` (Einrichtung unten).

**Einrichtung (einmal):**
1. In `dns.rsc` `"self"={"zones"={"lan"};"hours"=2}` (Zonen, deren Clients es dürfen; optional `deny`:
   Domains, die nie per Selbstbedienung frei werden). `$cfmCheck` warnt, solange das Passwort fehlt.
2. `$cfmRelease`. Danach gibt es auf den Routern die Gruppe `cfm-dns`, den User `dns` (noch aus),
   das Skript `cfm-dnsreq` und WebFig/REST aus den Zonen.
3. `$cfmSecret key=user.dns value="…"` – Passwort für alle Clients gemeinsam. Der Manager verteilt es im
   nächsten Tick (`mgrTick`, nach der nächsten Statusmeldung der Router), sofort mit
   `$cfmSecretPush host=<router>` je Router. Erst dann ist der User `dns` an. Stand das Passwort schon vorher im
   Vault oder fehlt einem Router nach einem Update das Passwort für die Weitergabe an die anderen, fordert er es
   selbst an (`cfm-XDN003`), der nächste Tick bringt es.

**Anmeldung per https (optional, DN3.2.1):** Ohne weiteres melden sich die Clients per http an, das Passwort geht
unverschlüsselt durchs VLAN. Mit Zertifikaten (8.20) geht es per https unter einem eigenen Namen:
1. In `self` zusätzlich `"name"="dns";"addr"="192.168.20.2"` – `name` ohne Punkt bekommt die Domain
   (`dns.<domain>`), `addr` ist eine feste Adresse, die alle Clients der Zonen erreichen (mit VRRP die VIP ihres
   Netzes). Die Router legen den A-Eintrag `dns.<domain>` → `addr` an. Voraussetzung: `tls` in `global.rsc` und
   `www-ssl` in `services` (sonst warnt `$cfmCheck` und es bleibt bei http).
2. Beim Signer den Namen in `extra_names` eintragen (`tools/cert-signer/`, README) und beim DNS-Anbieter
   `_acme-challenge.dns.<domain>` als CNAME auf dasselbe Ziel wie die Geräte (`cfm-cert-signer.py --cnames` nennt
   die Zeile).
3. `$cfmRelease`. Jeder Router erzeugt einen neuen CSR mit beiden Namen; sein bisheriges Zertifikat bleibt bis dahin
   aktiv. Trägt das neue Zertifikat den Namen, wendet der Router gut eine halbe Minute später an (`cfm-XTL009`, Folgelauf): Die Zonen
   bekommen `www-ssl` statt `www`, die Firewall öffnet den https-Port statt Port 80.

Die Clients öffnen dann `https://dns.<domain>/` statt `http://<Gateway>/`.

**Für die Clients** (zum Weitergeben):
1. Einmal `install.html` öffnen (vom Admin, liegt in `tools/editor/`) und den Knopf „cfm“ in die
   Lesezeichen-Leiste ziehen.
2. `http://<Gateway>/` öffnen – die Adresse des Routers im eigenen Netz, mit VRRP die VIP; mit https
   `https://dns.<domain>/` – und das
   Lesezeichen „cfm“ anklicken, „cfm-DNS“ wählen, als `dns` anmelden.
3. Reiter **Gesperrt**: gesperrte Namen der letzten Minuten; Reiter **Abfragen**: die häufigsten Namen;
   Reiter **Freischaltungen**: was gerade frei ist und bis wann. Die Ansicht zeigt nur die eigene IP.
4. Bei einem gesperrten Namen „Freischalten anfragen“, den Namen bei Bedarf auf die Hauptdomain kürzen
   (`ads.beispiel.de` → `beispiel.de` gibt alle Subdomains frei). Die Freischaltung wirkt sofort für
   `hours` Stunden; danach Seite neu laden (der Browser hat die Sperre evtl. noch im Cache).

**Was du davon mitbekommst:** jede Freischaltung als Meldung `ev=dnsreq` an `notify.url` (8.9), in Home
Assistant also als Benachrichtigung. Mit deinem Admin-User siehst du im Reiter Freischaltungen alle
Einträge und machst eine befristete **dauerhaft** (bleibt auf diesem Router, jeder Apply erinnert dich, sie
nach `allow` zu übernehmen) oder **löschst** sie. Hardware-Test 2026-10-31 (hAP ax³ als VRRP-Master):
Freischaltung nach 3 s wirksam, dauerhaft machen und löschen ok.

**Mehrere Router (VRRP):** Eine befristete Freischaltung reicht der Router, der sie annimmt, sofort per REST an die
anderen Router weiter (MGMT-Adressen aus dem Inventar, User `dns`, http bzw. https wie für die Clients; DN3.2.1):
`cfm-XDQ011` bei ihm, `cfm-XDQ008` bei den anderen, mit demselben Ablauf und ohne zweite Meldung. Ist ein Router
gerade nicht erreichbar, bekommt er sie nicht nachgereicht (`cfm-XDQ010`). Steht dort `401`, passt das Passwort in
`/ppp/secret` `cfm:dnsui` nicht: `$cfmSecretPush host=<router>`. Der Nachbar übernimmt im Hintergrund, auf einem
CRS3xx mit großem Abfrage-Log nach rund 10 s. Dauerhafte (`dnsui:perm`) gelten weiter
nur auf dem einen Router – dafür ist `allow` da.

**Wichtig:** Eine Freischaltung gilt für alle Clients des Routers. Clients mit „DNS über HTTPS“ im Browser gehen am
Router vorbei – ihre Abfragen sieht er nicht, sperrt sie aber auch nicht. Sicherheit: 10.

### 8.15 Graylog: zentraler Syslog, LibreNMS liest mit (DU4.3, DU3.4)

Graylog sammelt den Syslog aller Geräte, durchsucht ihn und hält ihn je Stream unterschiedlich lange –
etwa das DNS-Abfrage-Log (4. Datenmodell, `dns.rsc` `log`) nur eine Woche. LibreNMS zeigt die Meldungen je
Gerät (Gerät → Logs → Graylog). Getestet mit Graylog 7.0 (Data Node, MongoDB im selben Container) und LibreNMS.
Wie bei LibreNMS bekommt der Server eine **zweite Schnittstelle im MGMT-VLAN** (feste Adresse, ohne Gateway);
nur darüber kommt der Syslog an.

```
# global.rsc, dann releasen
"syslog"="192.168.10.32";
# dns.rsc, wenn das Abfrage-Log mit soll
"log"={"memory"=20000;"syslog"="yes"};
```

**Graylog, einmalig in der Oberfläche (Port 9000):**

1. *Input:* System → Inputs → „Syslog UDP“ → „Launch new input“. Bind address = MGMT-Adresse des Servers,
   Port `514` (die systemd-Unit des Pakets hat `CAP_NET_BIND_SERVICE`), „Store full message“ an, Time Zone
   wie `tz` in `global.rsc` – RouterOS schickt Ortszeit ohne Zone. Graylog 7 legt den Input im
   Einrichtungsmodus an: „Setup Input“ → Default Stream → „Start Input“, danach muss er „Running“ zeigen.
2. *Lese-User für LibreNMS:* System → Users and Teams → „Create user“, z.B. `librenms`, Haken
   **Service Account** (keine Anmeldung an der Oberfläche; Basic Auth an der API geht weiter), Rolle `Reader`
   (bekommt jeder User automatisch). `Reader` darf in Graylog 7 nicht suchen (403) – die Rolle dafür gibt es
   nur über die API, auf dem Server (fragt nach dem Admin-Passwort):
   ```
   curl -u admin -H 'Content-Type: application/json' -H 'X-Requested-By: cli' \
     -X POST http://127.0.0.1:9000/api/roles \
     -d '{"name":"LibreNMS-Read","description":"Suche für LibreNMS","permissions":["searches:relative","searches:absolute","searches:keyword"],"read_only":false}'
   ```
   Dann dem User die Rolle `LibreNMS-Read` geben und den Default Stream mit ihm teilen (Streams → „Share“,
   Viewer).
3. *DNS-Log (optional):* System → Indices → „Create index set“ (Präfix z.B. `dns`, Data Tiering max. 7 Tage),
   dann Streams → „Create stream“ mit diesem Index-Set und „Remove matches from Default Stream“. Regel
   (Streams → More → Manage Rules → „1: Intake“ → „Create Rule“): Feld `message`, „match regular expression“,
   `^\S+ (query from |done query: |local query: |\[adlist\])`. Diesen Stream **nicht** mit `librenms`
   teilen, sonst füllen die DNS-Zeilen die Log-Seiten der Router. Menge: ein Router mit vielen Clients
   schreibt einige Zeilen pro Sekunde (gemessen ~4,6/s, ~270 MB Index am Tag).

**LibreNMS** (auf dem Server, als User `librenms`):

```
lnms config:set graylog.server http://<Graylog-Adresse>
lnms config:set graylog.port 9000
lnms config:set graylog.username librenms
lnms config:set graylog.version 2.1        # Auswahl 2.0/2.1/other; 2.1 = „2.1 oder neuer“
lnms config:set graylog.timezone Europe/Berlin
lnms config:set graylog.match-any-address true
```

Das Passwort trägt man in der Oberfläche ein (Global Settings → External → Graylog), nicht auf der
Kommandozeile.

**Was ankommt:** `source` ist die Identity des Geräts, `level` die Schwere aus dem Topic (warning = 4,
info = 6), Facility `daemon`; die Meldung beginnt mit der Identity. Das Topic selbst überträgt RouterOS
nicht – Streams unterscheiden deshalb am Text. Umlaute und andere Nicht-ASCII-Zeichen ersetzt RouterOS beim
Versand durch `?`; cfm schreibt seine Log-Meldungen deshalb in ASCII (DU3.4). Konfig-Änderungen stehen mit
Benutzer und Befehl im Syslog, Passwörter und Schlüssel darin schwärzt RouterOS (10). LibreNMS ordnet die Meldungen über den sysName zu (Groß-/Kleinschreibung egal). **Probe:** auf einem Gerät `:log warning "Test Graylog"`, nach wenigen Sekunden
steht die Zeile in LibreNMS beim Gerät (Logs → Graylog) und in Graylog unter Search.

---

### 8.16 WLAN-Steering einstellen und prüfen (DW2.4, DW2.5)

Was `steer` und `minSignal` bedeuten, steht in Kapitel 4 (`wifi.rsc`). Hier geht es um das Einstellen vor Ort
und um das, was ein Test an einem Standort gezeigt hat (2026-11-08).

**Vorschläge allein reichen nicht.** 802.11v schlägt einem Client Nachbar-APs nur vor. Viele Clients ignorieren
das: Im Test blieb ein Laptop über 10 h bei −84 an einem 6-GHz-AP, obwohl der AP alle 5 s Vorschläge schickte.
Ohne Anmeldeschwelle melden sich Clients außerdem bei −80…−87 an, auch an einem AP zwei Stockwerke tiefer.
Darum je Band `join`/`drop` setzen (5/6 GHz) bzw. `minSignal`. `kick` wirkt bei Clients mit FT nicht.

**Erprobte Werte** (Wohnhaus, fünf APs, 2,4/5/6 GHz): 6 GHz `threshold` −72, `join` −65, `drop` −74, `hold`
60 s; 5 GHz `threshold` −74; `minSignal` −80 für 5/6 GHz; 2,4 GHz als Rand mit `join` −86…−88, `drop`
−90…−92, `hold` 2–3 min. Unter etwa −80 dBm war auf 2,4 GHz kaum noch Verkehr möglich. Lockerer zu setzen bringt
dann keine Verbindung, nur längeres Kleben am fernen AP.

**Prüfen, ob die Vorschläge hinausgehen:** `wireless,debug` in einen RAM-Puffer loggen (am CAPsMAN) – seit DU3.5 per
`global.rsc` `"wifiDebug"={"<CAPsMAN>"=50000}` und Release (vorher ein Handeintrag), dann:
```
/log/print where buffer=cfmwdebug and message~"transition"
```
`all 3 transition requests sent` heißt: drei Vorschläge gesendet, der Client blieb. **Mit `count=unlimited`
steht dort nur `0 transition requests sent`**, auch wenn Vorschläge hinausgehen – für Tests `count` als Zahl
setzen (z.B. 15). Ob der Client sie bekommt und warum er ablehnt, zeigt nur ein Log am Client (z.B.
wpa_supplicant im Debug-Modus); in der Luft sind die Vorschläge mit PMF verschlüsselt, mit WPA3 (SAE) lässt
sich das aus der Passphrase nicht entschlüsseln. Danach `wifiDebug` wieder leeren und releasen.

**Bekommt ein Samsung-Handy nie Vorschläge** (keine Zeile `transition requests`, kein Kick, obwohl es lange unter
`threshold` liegt): One UI stellt 802.11v je SSID selbst ab, wenn es ein Kompatibilitätsproblem vermutet. Zu sehen
unter Einstellungen → Verbindungen → WLAN → Intelligentes WLAN → Connectivity Labs (versteckt, erscheint nach
mehrfachem Tippen auf die Versionsnummer) → „Enhanced Wi-Fi compatibility“: „BTM option changed“ bei der SSID.
Schalter aus und WLAN neu verbinden – danach kamen im Test Vorschläge, und das Handy folgte ihnen per FT. Ausgelöst
hat es vermutlich eine Nacht mit `count=unlimited` (Vorschläge alle 5 s, alle ignoriert); deshalb `count` begrenzen.

**Reichweite am Rand:** Die Radios mit wifi-qcom können kein 802.11b. Ihre Beacons gehen mit mindestens
6 Mbit/s hinaus, ein alter AP mit 802.11b (1 Mbit/s) ist am Rand daher noch einige dB länger sichtbar. Einstellen
lässt sich das nicht.

**WPA3-only** (`"sec"="wpa3-psk";"pmf"="required"`): Im Test scheiterte kein Client dauerhaft. Linux mit
NetworkManager fragt nach der Umstellung das Passwort neu ab, weil das gespeicherte Profil noch auf WPA2 steht.
Nach der Eingabe verbindet er sich. Vorher prüfen, welche Clients sich schon per WPA3 anmelden
(`auth-type` in `/interface/wifi/registration-table print detail` am CAPsMAN, z.B. `ft-wpa3-psk`): Ein Gerät, das nur WPA2 kann, versucht es danach gar nicht
mehr und taucht in keinem Log auf.

### 8.17 Standorte koppeln: WireGuard-Standortkopplung und DynDNS (DR4.3, DR4.4)

Zwei Standorte mit eigenem Manager, beide hinter einem Internet-Router (z.B. Fritz!Box), erreichen sich über einen
WireGuard-Tunnel zwischen ihren Routern. Voraussetzungen: VLAN-IDs (Netze `192.168.<VID>.0/24`) ohne
Überschneidung, je Standort ein öffentlicher Name (DynDNS) und eine Portfreigabe UDP auf die VIP des WAN-VLANs
bzw. den Router.

**Daten** (`wireguard.rsc`, beide Standorte spiegelbildlich; hier A = `a`, B = `b`):

```
"self"={"name"="a";"ddns"={"type"="dyndns2";"url"="https://update.dedyn.io/nic/update";"name"="a-wan.example.net"}};
"sites"={"b"={"pubkey"="<wgsitepub of B>";"endpoint"="b-wan.example.net:13232";
                "nets"={"192.168.99.0/24"};"domain"="b.example.net";"dns"="192.168.99.2"}}
```

und in `global.rsc` die Policy: `"b"="lan,iot"` (was B hier erreicht) sowie `"lan"="…,b"` (wohin das eigene LAN
darf). `mgmt`↔`mgmt` bewusst nicht (Entscheidung 2026-11-11); Router↔Router (DNS-Weiterleitung, Keepalive) geht immer.

**Reihenfolge:**

1. DynDNS: `self.ddns` eintragen – `type="cloud"` (MikroTik-Cloud, kein Zugang: jeder Router meldet
   `<seriennummer klein>.sn.mynetname.net`, braucht UDP 15252 zu cloud2.mikrotik.com; hängen alle Router eines Standorts
   hinter demselben Internet-Router, zeigt jeder dieser Namen auf dieselbe öffentliche Adresse, die Gegenseite nimmt den
   des üblichen Masters) oder `type="dyndns2"` mit `$cfmSecret key=ddns.auth value="user:passwort"`; Portfreigabe UDP
   `port` (Standard 13232) am Internet-Router auf die VIP des WAN-VLANs (bzw. den Router).
2. `sites` mit `nets`, `endpoint`, `domain`/`dns` der Gegenseite, **`pubkey` zunächst leer** (Warnung, kein Fehler),
   Policy ergänzen → `$cfmRelease … all=yes`. Ohne `pubkey` ist der Standort nur vorbereitet (DR4.3.1): Interface,
   Schlüssel, Zone und Portfreigabe entstehen, Routen und DNS-Weiterleitung nicht – ein bestehender Weg zu diesen
   Netzen (z.B. ein VPN des Internet-Routers, 8.13) bleibt bis Schritt 3 unberührt. Das erste Release erzeugt `wg.site` und zeigt `wgsitepub` in
   `$cfmShow host=<router>` (bzw. `meta/vault.dat`). Wie bei `wg.admin` braucht es nach einem Framework-Update zwei
   Releases (das erste bringt die Manager-Bibliothek mit), danach `$cfmSecretPush`.
   **Läuft der Weg bis dahin über ein VPN des Internet-Routers** (z.B. LAN-LAN-VPN der Fritz!Boxen), an beiden
   Standorten `"via"="wan"` dazu (DR4.3.2): Dann leiten die Router `domain` schon jetzt an `dns` weiter (über ihre
   Standardroute, also den Internet-Router) und nehmen DNS (Port 53) aus `nets` auch am WAN an – sonst verwerfen sie
   Anfragen des anderen Standorts, weil das LAN des Internet-Routers ihr WAN ist. Bei VRRP mit festem WAN-Gateway
   kommen dazu die Tabelle `cfm-wan` und Mangle-Regeln in `output`: Sie schicken die Antworten der VIP an `nets` über
   das WAN-Gateway raus (sonst verliert RouterOS sie, TODO 128). Ohne Warnung; `$cfmShow` nennt den Zustand und lässt
   den Routen-Vorschlag aus Schritt 4 weg. Ab dem `pubkey` (Schritt 3) wirkt `via` nicht mehr (Hinweis in `$cfmCheck`)
   und kann weg.
3. Den `wgsitepub` der Gegenseite als `pubkey` eintragen → Release. Beide Seiten gleich: Der Tunnel steht, sobald
   beide Peers ihre Endpoints aufgelöst haben (`cfm-wgsite` alle 2 min; `/interface/wireguard/peers/print` zeigt
   `last-handshake`). Ab jetzt routen die Router die Netze der Gegenseite durch den Tunnel. Lief der Weg bisher über
   ein VPN des Internet-Routers, dieses im selben Zug abschalten (sonst gehen Hin- und Rückweg getrennte Tunnel); ein
   `asymRouting`-Eintrag für dieselben Netze wird damit wirkungslos (8.13) und kann weg. Zurück: VPN wieder an,
   `pubkey` leeren, Release.
4. Clients, die den Internet-Router als Gateway nutzen (Fritz!Box-LAN): dort statische Routen zu `nets` der Gegenseite
   auf die VIP/den Router – `$cfmShow` nennt den Vorschlag. Ohne sie antworten solche Clients nicht; cfm setzt
   diese Routen bewusst nicht (nur auf seinen Routern, Geräte mit eigenem Ausgang eingeschlossen).

**Was passiert:** Interface `wg-site-<name>` in `Z-<name>`, Peer mit `allowed-address` = `nets`, Keepalive 25 s;
Routen zu `nets` über das Interface (Distanz 1) und bei VRRP über die MGMT-VIP (Distanz 10) – auf Backups ist der
Tunnel aus (on-master/on-backup wie `wg-admin`), dort greift die VIP-Route; `dst-nat` VIP:Port auf die eigene Adresse
des Masters; FWD-Eintrag `domain` → `dns`; Endpoint-Namen löst der Router über den ersten Upstream auf (nicht über den
eigenen DNS, der die Domain der Gegenseite in den Tunnel leitet). Skript `cfm-ddns` (Scheduler) meldet die eigene
Adresse nur bei Änderung, Log `cfm-XDD006 DynDNS: <name> -> <ip>`; Warnungen bei `badauth` o.ä.

**Prüfen:** `$cfmCheck` (Namen, Netze, Ports, Endpoint, `domain`/`dns`), `/interface/wireguard/peers/print` (Handshake,
`current-endpoint-address`), `/ip/route/print where dst-address=<Netz>` (aktiv über Tunnel oder VIP), Ping aus dem LAN,
`:resolve <name>.<domain der Gegenseite>` am Router. Labor: `e2e-vrrp.sh` Schritte 5d, 6, 7, 12.

### 8.18 Freigaben für Cloud-Geräte: Liste per Mitschnitt erstellen (DR2.8, DR2.9)

Ein IoT-Gerät soll ins isolierte VLAN, braucht aber seine Cloud. Statt die ganze Zone freizugeben, bekommt das Gerät
eine eigene Liste an seiner Lease:

1. **Mitschneiden:** `$cfmSniff host=<router> lease=<Name> duration=2h` (DU2.3; das Gerät dabei einmal neu starten und
   bedienen, App-Anmeldung eingeschlossen). Nach Ablauf liegt die Datei unter `sniff/` auf dem Manager (`scp`). Ohne
   cfm-Router geht auch der Mitschnitt der Fritz!Box (`http://fritz.box/html/capture.html`).
2. **Auswerten:** `tools/pcap-targets.py <datei> --mac <MAC> --leases site/leases.rsc --list <name>` zeigt je Gerät
   DNS-Anfragen, TLS-Servernamen (SNI), HTTP-Hosts und Verbindungen und schlägt eine `allow`-Liste vor. Viele Namen
   unter einer Domain (`a3-eu.lifeaiot.com`, `m3-eu.lifeaiot.com`, …) → als Domain zusammenfassen:
   `"*.lifeaiot.com:tcp/443,8883"`. Feste Adressen oder Netze wie bisher.
3. **Eintragen:** `global.rsc` `allow` → `"<name>"={…}`; `leases.rsc` → `"allow"={"*<name>"}` an der Lease (`*` =
   masquerade ins Internet). Die Zone selbst behält ihre Policy (z.B. `iot` ohne Internet). `$cfmRelease`.
4. **Prüfen:** `/ip/firewall/address-list/print where list~"cfm-allow-<name>"` füllt sich, sobald das Gerät Namen der
   Domain auflöst (dynamische Einträge mit Ablauf); `/ip/firewall/filter/print where src-address=<IP>` zählt. Löst das
   Gerät nicht über den Router auf (eigener DNS, DoH), bleibt die Liste leer – dann hilft nur ein fester Eintrag oder
   die Zone.

Hinweise: Ein `*.domain`-Eintrag gilt für alle Listen-Nutzer derselben Domain; die DNS-Antworten gehen an den
Adlisten vorbei (die Domain ist erlaubt). `address-list-extra-time` steht auf 30 min, weil Geräte Adressen länger als
die TTL behalten. Wechselt das Gerät später die Zone oder die Adresse, zieht die Regel mit der Lease um.

### 8.19 WLAN-Kanäle planen (DW3.9.2, DW3.9.3)

Ein guter Kanalplan wägt vier Dinge ab: **Leistung** (wie weit ein AP reicht), **Breite** (Durchsatz je AP),
**Störungen** (fremde Netze und die eigenen APs, die sich hören) und **DFS** (Wartezeit und Kanalwechsel bei Radar).
Werkzeuge: `$cfmChannels` (Kanal und Leistung je AP, live), `$cfmWifiScan` (Messung und Vorschlag), im cfm-Editor die
Knöpfe „Kanäle“ und „WLAN-Scan“ (Vorschlag in `wifi.rsc` übernehmen) und für Messungen am Rand `wifiDebug`
(`global.rsc`, Kapitel 4).

#### Die 5-GHz-Teilbänder (EU, `country=Germany`)

| Bereich (MHz) | Kanäle | höchstens (EIRP) | DFS | Hinweis |
|---|---|---|---|---|
| 5150–5250 | 36–48 | 23 dBm | nein | nur innen; der einzige 80-MHz-Block ohne DFS mit voller Leistung |
| 5250–5350 | 52–64 | 23 dBm | ja, CAC 60 s | nur innen |
| 5470–5725 | 100–140 | 30 dBm | ja, CAC 60 s; 5600–5650 (120–128, Wetterradar) 10 min | 80 MHz: 100–112, (116–128 Wetterradar); 132–136 nur bis 40 MHz, 140 nur 20 MHz |
| 5725–5850 | 149–165 | 14 dBm | nein | 9 dB weniger als 36–48, 16 dB weniger als 100–140 |
| 5945–6425 (6 GHz) | 1–93 | 23 dBm | nein | nur WPA3 mit PMF; reicht kaum durch Wände |

Die Grenzen setzt RouterOS selbst (`country`). `$cfmCheck` lehnt Blöcke über 5725 MHz ab (DW3.8).

#### Leistung: am Anschluss, Antennengewinn, EIRP

* `monitor` zeigt `tx-power` **am Antennenanschluss**. RouterOS hält `tx-power` + eingebauten Antennengewinn
  (`min-antenna-gain` des Radios: hAP ax³ 6 dB, hAP be³ 8 dB auf 5 GHz) unter der Grenze des Teilbands. Ein hAP ax³
  auf 5745 zeigt deshalb 8 dBm (= 14 EIRP), auf 5500 24 dBm (= 30 EIRP). `$cfmChannels` rechnet das in der Spalte
  `dBm` vor (`8+6=14`), `$cfmWifiScan` in der Zeile „Leistung vor dem Scan“.
* **Mehr Leistung am AP hilft vor allem in eine Richtung.** Das Handy sendet unverändert leise; das Signal, das der AP
  vom Client meldet (Registration-Tabelle, `$cfmFind`), ändert sich kaum. Besser werden Empfang und Rate am Client:
  An einem Standort (19.11.) hörte der AP ein Handy an der Haustür nach dem Wechsel von 14 auf 30 dBm EIRP weiter mit
  −77 bis −82 dBm, sendete ihm aber mit 69–103 Mbit/s statt es auf 2,4 GHz fallen zu lassen; die Verbindung riss erst
  bei −87 dBm ab. Den Erfolg daher an der Rate AP → Client (`tx-rate`) oder an einer Messung am Client ablesen.
* **Faustregel:** Ein AP am Rand der Abdeckung (Einfahrt, Garten, Garage) gehört in einen Block mit viel Leistung –
  100–112 (DFS, 30 dBm) oder 36–48 (23 dBm) –, nicht auf 149–165. Dort nur APs, die bewusst leise senden sollen,
  oder wenn die anderen Blöcke schon von eigenen APs belegt sind, die sich hören.
* Ein Radio, das weniger kann als die Grenze (hAP ax²: 18 dBm am Anschluss auf allen 5-GHz-Kanälen), sieht der
  Vorschlag nur, wenn es dabei schon unter einer Grenze gemessen wurde; sonst nimmt er Reserve an, wertet sie aber
  nur mit 1 je dB („Reserve bis 30 angenommen, zählt 1 je dB“). Belegt ist sie erst mit einer Messung auf dem
  Teilband (z.B. 24 + 6 = 30 auf 5500). Für Radios, die weniger können, `txPower` auf den Höchstwert setzen.
* Ein AP auf 149–165 misst dort an der Grenze von 14 dBm. Bis 23 dBm rechnet der Vorschlag das wie gemessen (DW3.9.4),
  er schlägt also einen Block mit 23 oder 30 dBm vor, auch mit DFS. An einem Standort (13.12.) sah ein Client im
  Nebenraum einen cAP auf 5745 (8 dBm am Anschluss) gar nicht, auf 5260/80 (16 dBm) mit 70 %.

#### DFS: Wartezeit und Radar

* **CAC** (Channel Availability Check): Nach jedem Start des Radios auf einem DFS-Kanal – Neustart, `cfm-reprov`,
  neuer Kanal, im lokalen Fallback – lauscht es mindestens 60 s (Wetterradar 10 min), bevor es sendet. In der Zeit
  ist 5 GHz an diesem AP still, die Clients weichen auf 2,4 GHz oder andere APs aus. `monitor` zeigt dabei `/D`.
* **Radar:** Erkennt das Radio Radar, verlässt es den Kanal und meidet ihn danach 30 min. Erkennbar daran, dass
  `$cfmChannels` einen anderen Kanal als den Pin zeigt (oder eine neue Warnung „mehrfach“); im Syslog (Graylog) nach
  `radar` suchen. Flughafen-Rundsichtradare senden meist im S-Band (2,7–2,9 GHz), nicht bei 5 GHz; auf 5 GHz
  schützt DFS vor allem Wetterradar (5600–5650, `dfs` `1min-cac` lässt es aus) und einzelne andere Radare.
  Fehlalarme gibt es. Springt ein AP öfter, ihn auf 36–48 legen.
* **Wann DFS lohnt:** wenn ein AP weit reichen muss (Rand, außen) oder mehr getrennte 80-MHz-Blöcke nötig sind, als
  36–48 hergibt. Nicht für jeden AP: Ein CAC oder Radar trifft dann viele zugleich. Gut verteilt: höchstens ein
  DFS-AP je Bereich, seine Nachbarn ohne DFS fangen die Clients während der CAC auf.
* Der Vorschlag rechnet DFS an APs mit lokalem Fallback mit 20 (Wetterradar 60) – ungefähr so viel wie 7 dB
  gemessene Leistung (3 je dB), aber viel mehr als 7 dB nur angenommene Reserve (1 je dB). Die Zeile „Anteile“ zeigt,
  was den Ausschlag gab.

#### Ablauf

1. **Vorher:** fremde WLANs, die bleiben sollen, laufen; abgeschaltete alte Netze sind aus. Nach dem letzten
   Release mit WLAN-Änderung ~5 min warten (direkt nach dem Verbinden meldet `monitor` unzuverlässig).
2. **`$cfmChannels`** (Editor: „Kanäle“): Steht jeder AP live (`*`) auf seinem Pin? Ist die Leistung plausibel
   (z.B. nicht 14 dBm EIRP an einem Rand-AP)?
3. **`$cfmWifiScan band=5`** (Editor: „WLAN-Scan“, Band 5 GHz). Je AP ~10 s ohne 5 GHz – nicht zur Hauptzeit. Lesen:
   fremde Netze je Frequenz, eigene Nachbarn, „Leistung vor dem Scan“, „Aktuell“, die Pläne „wide“ und „robust“ mit
   ihren Anteilen. Zum Vergleich ohne neuen Scan: `data=yes all=yes` (alle EU-Kanäle, auch DFS außerhalb des Pools).
   **Mit DFS dauert der Scan länger (DW3.9.3):** Erst scannen die APs ohne DFS, dann die auf DFS, zuletzt die auf
   Wetterradar. Nach jedem DFS-AP wartet der Scan, bis das Radio wieder sendet (Zeile „warte auf das Ende der CAC“,
   höchstens 90 s, auf Wetterradar 11 min), sonst hörten die folgenden APs es nicht. Mit drei DFS-APs also rund
   3–4 Minuten mehr. Meldet ein AP **0 Netze**, obwohl andere APs fremde Netze hören, steht dazu ein „Hinweis“. Der
   Vorschlag rechnet für ihn dann mit den fremden Netzen seiner Nachbarn statt mit freiem Spektrum. Den AP danach
   einzeln nachmessen: `$cfmWifiScan band=5 host=<AP>`.
   Danach `band=6`; 2,4 GHz erst, wenn keine Altgeräte mehr ein eigenes Netz brauchen.
4. **Entscheiden:** „wide“ oder „robust“ (8.7), DFS ja oder nein (oben), Rand-APs mit voller Leistung. Ein Pin
   außerhalb des Pools (aus `all=yes`): den Kanal in `channels` → `"5"` → `freq` ergänzen.
5. **Übernehmen:** im Editor der Knopf ‚„wide“ übernehmen‘ bzw. ‚„robust“ übernehmen‘: ersetzt in `wifi.rsc` nur das gescannte Band je AP,
   die übrigen Pins bleiben, der alte Eintrag steht als Rückweg-Kommentar unter dem Array. Speichern, „Prüfen“,
   „Probelauf“ für den CAPsMAN, „Release (Ring 0)“, Ringe weiter. Meldet der CAPsMAN „CAP-Radio … veraltet“, dort
   `/system/script/run cfm-reprov`. Ohne Editor: die Zeile `"radios"=…` von Hand einsetzen.
6. **Prüfen:** `$cfmChannels` (alle auf dem neuen Plan, keine „mehrfach“-Warnung), DFS-Kanäle nach der CAC; ein Gang
   mit dem Handy durch die Randbereiche. Für Abweisungen und Abbrüche am Rand: `wifiDebug` am CAPsMAN einschalten.
7. **Beobachten:** einige Tage `$cfmChannels` (Radar), Rückmeldungen der Nutzer. Zurück: Rückweg-Zeile einsetzen,
   Release, `cfm-reprov`.

#### Messen am Rand der Abdeckung

* Anmelden am Rand: Bänder mit Trennschwelle nehmen Clients bis `join` an, `minSignal` gilt dort nicht (4,
  `wifi.rsc`). Abweisungen loggt RouterOS nur unter `wireless,debug` – also `wifiDebug` einschalten, dann
  `/log/print where buffer=cfmwdebug`.
* Beide Richtungen messen: AP-Seite aus der Registration-Tabelle (Signal = Uplink, `tx-rate` = Downlink-Rate), die
  Client-Seite mit einer App oder einem Skript auf dem Gerät (Empfangsstärke, Link-Rate). Erst beide zusammen zeigen,
  ob ein Abriss am AP (Uplink) oder am Client liegt.
* An mehreren Tagen messen, bevor `join`/`minSignal` gelockert werden: Die Luftfeuchte selbst dämpft auf wenigen
  Dutzend Metern kaum, nasses Laub, beschlagene oder nasse Scheiben und Personen im Weg aber schon, und Clients
  verhalten sich je nach Akku- und Energiesparzustand anders.

### 8.20 Zertifikate für WebFig und API (DS3.6)

Mit `tls` in `global.rsc` bekommt jedes Gerät ein Zertifikat einer öffentlichen CA (z.B. Let's Encrypt) für
`<name>.<domain>` (Name klein) und hängt es an `www-ssl` und `api-ssl`. Browser und Home Assistant vertrauen ihm ohne
Ausnahme – vorausgesetzt, der Name wird benutzt (`https://ap1.site.example.org`), nicht die IP-Adresse: Für private
Adressen stellt keine öffentliche CA aus.

**Ablauf.** Das Gerät erzeugt Schlüssel und CSR selbst; der Schlüssel verlässt es nie. Der Manager holt den CSR mit dem
Status (`state/<name>/tls.csr`). Ein **Signer** außerhalb von RouterOS – ein Linux-Host mit certbot und acme-dns,
Vorlage in `tools/cert-signer/` – liest die CSRs per SSH als User `cfm-cert`, lässt sie per DNS-01 signieren, legt die
Zertifikate per HTTP bereit und startet am Manager `cfm-cert-pull`. Der Manager holt sie, schreibt die Manifeste neu und
stößt die Geräte an; jedes Gerät nimmt sein Zertifikat nur, wenn es zu seinem Schlüssel passt. Gilt es nur noch `renew`
Tage (Standard 30), erzeugt das Gerät einen neuen Schlüssel und CSR – die Erneuerung läuft dann von selbst.

**Einrichten.**

1. Signer aufsetzen (`tools/cert-signer/README_de.md`): Hook, Konfiguration, SSH-Key, HTTP-Dienst, Timer. Für jeden
   Gerätenamen einen CNAME `_acme-challenge.<name>.<domain>` auf die acme-dns-Subdomain des Signers anlegen (ein
   gemeinsames Konto für alle Geräte; `cfm-cert-signer.py --cnames` listet die bekannten Namen).
2. Den öffentlichen Key des Signers als `work/authorized_keys.cfm-cert` ablegen.
3. `global.rsc`: `"tls"={"signer"="http://<signer>:8080";"from"={"<signer-ip>"};"services"={"www-ssl";"api-ssl"}}`
   und die Dienste in `services` aufnehmen, z.B. `"www-ssl"=443;"api-ssl"=8729`. Der Signer braucht einen Weg zum
   Manager (SSH) und der Manager zum Signer (HTTP); `base` öffnet SSH am Manager nur für `tls.from`.
4. `$cfmRelease`. Nach dem Apply erzeugt jedes Gerät seinen CSR; spätestens nach dem nächsten Manager-Tick liegt er am
   Manager (`$cfmCollect` holt sofort), der Signer holt ihn bei seinem nächsten Lauf.
5. `$cfmTlsStatus` zeigt je Gerät Name, Resttage und Zustand; `ok` = Zertifikat aktiv. Mit `notify.url` meldet der
   Manager einen TLS-Fehler oder ein Zertifikat, das in weniger als `notify.tlsWarn` (14 Tage) abläuft (`ev` `tls`,
   8.9, DS3.6.1).

**Was der Signer darf.** `cfm-cert` hat nur `ssh,read` (kein `write`, kein `ftp` – das wäre Schreibzugriff auf alle
Dateien), meldet sich nur per Key und nur von `tls.from` an. Er kann CSRs lesen und das Skript `cfm-cert-pull` starten,
das mit `dont-require-permissions` nur von der festen Adresse `tls.signer` holt. Ein falsches oder fremdes Zertifikat
lehnt das Gerät ab (kein passender Schlüssel), das alte bleibt aktiv; `$cfmTlsStatus` und das Log nennen den Grund.

**Grenzen.** `www` (HTTP) bleibt, solange es in `services` steht – erst abschalten, wenn alle Geräte `ok` melden (auf
Routern dient `www` außerdem der DNS-Selbstbedienung, DN3.2). Die Namen müssen intern auflösen: die Router
beantworten `<name>.<domain>` selbst (DN1.1). Den Schlüssel erneuert erst der nächste CSR; nach einem Reset erzeugt das
Gerät von selbst einen neuen.

### 8.21 NetBox: planen und abgleichen (DT2.3)

Du planst Geräte, Verkabelung, Ports, VLANs, Prefixe und Adressen in NetBox (ab 3.7, auch 4.x bis 4.6). `tools/netbox-compare.py`
vergleicht diesen Plan mit dem Soll in cfm und dem Ist auf den Geräten und nennt die Unterschiede. Übernehmen musst du
sie selbst: im cfm-Editor oder in den Site-Daten, wie jede andere Änderung. NetBox schreibt nichts in cfm (DT2.2).

**So hängt es zusammen.** Es gibt drei Stände: den **Plan** in NetBox (was sein soll, aus Sicht der Planung), das
**Soll** in cfm (Site-Daten bzw. letztes Release) und das **Ist** auf den Geräten (Status und Export, den der Agent an
den Manager meldet). Die Tools laufen auf einem Rechner mit Zugang zu NetBox (REST-API, Token) und zum
Primary-Manager (SSH); auf den Geräten selbst ändert keines etwas.

| Tool | Richtung | schreibt | Token |
|---|---|---|---|
| `netbox-import.py` | cfm → NetBox, einmal am Anfang | NetBox (nur Neues und leere Felder) | mit Schreibrecht |
| `netbox-import.py --live` | Ist → NetBox, regelmäßig | nur die Ist-Felder `cfm_live_*` | mit Schreibrecht |
| `netbox-compare.py` | vergleicht Plan, Soll, Ist | nichts | lesend |
| `netbox-adopt.py` | NetBox → Site-Daten | nur mit `--write`, ins lokale Overlay | lesend |
| Custom Script `cfm_abgleich.py` | wie der Abgleich, aus NetBox | nichts | keins (Datenbank), SSH als `cfm-netbox` |

Die Optionen sind seit cfm 0.9.0 englisch (DG1.7.2): `--write`, `--live`, `--adopt-plan`, `--overwrite`,
`--read-only`, `--insecure`, `--save-plan`, `--all`, `--type-yaml`, `--vrf-net`, `--diff-file`. Die alten deutschen
(`--schreiben`, `--ist`, `--plan-uebernehmen` …) gingen bis 0.9.x mit Warnung, seit 1.0.0 nicht mehr. Seit 0.9.1
sind auch die Namen englisch: `netbox-compare.py` (bis 0.9.0 `netbox-abgleich.py`) und `netbox-adopt.py`
(`netbox-uebernahme.py`); die alten Dateien gibt es seit 1.0.0 nicht mehr – Timer, Skripte und `"tool"` in
`/etc/cfm-netbox.json` auf die neuen Namen umstellen. Die Ist-Felder heißen `cfm_live_*`, `--json` liefert englische Schlüssel (`area`, `kind`, `object`, `text`).

**Einführung an einem Standort**, Schritt für Schritt (so am zweiten Standort gegen NetBox 4.6 gelaufen, TEST-STATUS):

1. NetBox: ab 4.5 `API_TOKEN_PEPPERS` setzen (siehe *Token anlegen*). Gerätetypen der MikroTik-Geräte aus der
   Device-Type-Library importieren; Site, Custom Fields und fehlende Typen legt der Import an (Slug = `--site`).
   Der media-Ordner (`/opt/netbox/netbox/media`, im Docker-Image ein Volume) muss dem User des NetBox-Prozesses
   gehören, sonst lassen sich Typen mit Foto nicht mehr löschen (`Permission denied`).
2. Ein Token **mit** Schreibrecht anlegen, Probelauf `netbox-import.py` ohne `--write` lesen, dann mit
   `--write`. Nutzt schon ein anderer Standort dieselben Netze (Onboarding, WireGuard-Admin), meldet der Probelauf
   das: dann mit `--vrf`/`--vrf-net` (siehe *Start-Import*). Ein zweiter Lauf zeigt nichts Neues mehr.
3. Das Schreib-Token sperren oder löschen, außer `--live` soll regelmäßig laufen (dann eigenes Token dafür).
4. `netbox-compare.py` mit dem lesenden Token: Direkt nach dem Import 0 Abweichungen. Die Hinweise (`!`) lesen:
   fehlende `links` (fertige Zeile fürs Hostfile), abgeschaltete Ports, Geräte außerhalb von cfm, Geräte ohne Ist,
   Kabel an einem Patchfeld (Rear-/Front-Port: der Weg dahinter wird nicht verglichen). Nachbarn vergleicht der
   Abgleich ohne Rücksicht auf Groß-/Kleinschreibung, ein DNS-Name passt auch über sein erstes Label
   (`host.example.org:LAN` = Gerät `host`, Interface `lan`); ein Nachbar ohne Namen (z.B. ein PC) passt über seine
   MAC, wenn das Interface am anderen Kabelende in NetBox sie trägt – so ordnet ihn auch der Import zu. Steht ein umschaltbarer Port (`portSwitch`) gerade im
   `alt`-Profil, ist das kein ausstehender Release: `--all` zeigt ihn als Info „umgeschaltet“; NetBox behält das Soll.
5. Ab jetzt planst du in NetBox. Ändern geht immer über die Site-Daten: `netbox-adopt.py` zeigt den Vorschlag,
   `--write` trägt ihn ins Overlay, dann `git diff`, `upload-seed.sh --site`, `$cfmCheck`, `$cfmRelease`. Danach
   wieder abgleichen. Umgekehrt: Was du direkt in cfm änderst, zeigt der Abgleich als Abweichung, bis es in NetBox
   nachgetragen ist (oder `--live --adopt-plan` es anlegt).
6. Optional: Abgleich per Knopf in NetBox (*Aus NetBox auslösen*, `tools/netbox/README.md`), `--live` per Timer.

**NetBox vorbereiten.** Eine Site je cfm-Standort. Gerätenamen wie im Inventar. Drei Custom Fields (Typ Text):

| Objekt | Feld | Inhalt |
|---|---|---|
| Device | `cfm_role` | Rollen wie im Inventar, z.B. `switch,manager` (ohne `base`) |
| Device | `cfm_port_default` | Profil wie `portDefault` im Hostfile, z.B. `access:20` |
| Interface | `cfm_port` | Profil wie unter `ports`, z.B. `trunk`, `trunk-ap`, `access:30`, `hybrid:177`, `wan`, `off` |

Ein Ethernet-Port ohne `cfm_port` erbt `cfm_port_default` (wie in cfm, nicht für Bond-Slaves). Bonds sind Interfaces
vom Typ LAG, die Slaves zeigen mit `lag` darauf. Den 802.1Q-Modus (access, tagged, tagged-all mit untagged/tagged
VLANs) pflegst du am besten mit – der Abgleich prüft, ob er zum Profil passt. Kabel zwischen Interfaces; die
Standortkopplung als Tunnel mit dem Namen des Standorts aus `wireguard.rsc` (`sites`), auch `wg-site-<name>` geht.
Adressen planst du vollständig: MGMT (primary IPv4), Gateways und VIPs (Rolle VIP oder VRRP, wenn sie auf mehreren
Routern liegen), die realen Adressen der Router (`.250+routerId`), Onboarding, feste Leases mit DNS-Namen
(`<name>` oder `<name>.<domain>`) und die WireGuard-Adressen.

**Token anlegen.** Das Tool liest nur, ein Token ohne Schreibrecht genügt. In NetBox oben rechts im Benutzermenü
„API Tokens“ → „Add a Token“ (4.x; in 3.7 unter „Profile“), „Write enabled“ aus, wahlweise Ablaufdatum und „Allowed
IPs“ (der Rechner, auf dem das Tool läuft). Ab 4.5 beginnt das Token mit `nbt_` und ist nur beim Anlegen zu sehen,
gleich kopieren. Meldet NetBox, dass keine Peppers definiert sind, fehlt `API_TOKEN_PEPPERS = {1: '<mindestens 50
Zeichen>'}` in `configuration.py` (Wert z.B. von `generate_secret_key.py`, nicht `SECRET_KEY`; sicher aufbewahren,
ohne ihn sind die Tokens ungültig), danach NetBox neu starten. Wer einen eigenen User dafür anlegt (z.B. `cfm-abgleich`), gibt ihm Leserechte (view) auf Sites,
Devices, Device Types, Interfaces, Cables, VLANs, Prefixe, IP-Adressen und Tunnel. Ablegen nur für dich lesbar:

```bash
install -m 600 /dev/null ~/.netbox-token && nano ~/.netbox-token      # nur das Token, eine Zeile
```

**Abgleichen.**

```bash
tools/netbox-compare.py --netbox https://netbox.example --token-file ~/.netbox-token --site <slug> --manager admin@<manager>
```

Statt `--token-file` geht auch `NETBOX_TOKEN=…`. Hat die NetBox ein eigenes oder selbstsigniertes Zertifikat (das
Docker-Image bringt eines für `localhost` mit), gibst du die CA mit `--ca <pem>` an; `--insecure` schaltet die Prüfung
ab (nur im eigenen Netz). Nur NetBox lesen, ohne Manager: `--save-plan plan.json` ohne `--manager`.

Das Tool startet am Manager `$cfmNetbox`: Der Manager wertet seine Site-Daten aus (Standard letztes Release; `--ver 0`
= `work/`, also auch Änderungen, die noch nicht freigegeben sind) und legt sie unter `state/` ab. Das Tool holt sie
zusammen mit dem Status und dem Export jedes Geräts und vergleicht. `✘` ist eine Abweichung zwischen NetBox und cfm
bzw. Gerät, `!` ein Hinweis, z.B. „im Hostfile fehlt links“ mit fertiger Zeile oder „Release noch nicht angewendet“,
wenn ein Gerät vom Soll abweicht. Ein Gerät, das noch nichts gemeldet hat, fehlt im Ist (`kein Ist vom Gerät`). Einen
Port, den BPDU-Guard gesperrt hat, nennt der Abgleich als Abweichung „am Gerät von BPDU-Guard gesperrt“ (TODO 100).
Geräte ohne `cfm_role` (Server, NAS …) sind nur ein Hinweis, Ports ohne Ethernet-Typ, die cfm nicht meldet (z.B. USB
aus der Device-Type-Library), lässt der Abgleich aus (DT2.7).

**Start-Import.** Einmal am Anfang überträgt `tools/netbox-import.py` den Stand von cfm nach NetBox, danach pflegst du
dort. Es liest dieselben Daten wie der Abgleich und legt an, was fehlt: die drei Custom Fields, Site, Hersteller
MikroTik, Gerätetypen (Modell, das das Gerät meldet) und Geräterollen (Router, Switch, Access Point, Manager), VLANs,
Prefixe, Geräte mit Seriennummer und `cfm_role`/`cfm_port_default`, Interfaces (Ethernet-Ports, Bonds als LAG,
VLAN-, VRRP- und WireGuard-Interfaces mit Adressen) mit `cfm_port` und 802.1Q-Modus, Kabel (aus `links`, sonst aus
LLDP/MNDP), alle Adressen (am Interface, MGMT als primary IPv4 mit DNS-Namen, VIPs mehrerer Router nicht zugeordnet mit
Rolle VRRP, feste Leases mit DNS-Namen) und die Standortkopplung als Tunnel. Vorhandenes ändert oder löscht es nicht,
es füllt nur leere Felder; ein zweiter Lauf legt nichts mehr an. Ports, die `portDefault` erben, bekommen kein
`cfm_port`, damit sie weiter `cfm_port_default` folgen.

**Kabel zu Geräten außerhalb von cfm** (Server, NAS, Internet-Router; TODO 112): Geräte ohne `cfm_role` legt der Import
nicht an, das bleibt bei dir (Typ, Rolle, Standort). Stehen sie schon in NetBox, legt er das Kabel an, wenn der Nachbar
eindeutig passt: über `links` (`"ether7"="pve1:lan"`) oder LLDP/MNDP mit dem Namen des Geräts (voll oder erstes Label
des DNS-Namens) und genau einem Interface dieses Namens (Groß-/Kleinschreibung egal); ohne Treffer, oder wenn der
Nachbar keinen Namen meldet (PC), über seine MAC am NetBox-Interface. Beide Enden müssen frei sein. Melden an einem Port
mehrere Nachbarn (Switch ohne cfm dahinter) oder passt nichts eindeutig, sagt der Import das mit `!` und legt kein
Kabel an.

```bash
tools/netbox-import.py --site <slug> --manager admin@<manager>                                  # nur der Plan aus cfm
tools/netbox-import.py --site <slug> --manager admin@<manager> --netbox https://netbox.example \
  --token-file ~/.netbox-token-rw                                                                # Probelauf
tools/netbox-import.py … --write                                                             # anlegen
```

Ohne `--write` liest das Tool NetBox nur und zeigt mit `+`, was es anlegen, mit `~`, was es ergänzen würde. Zum
Schreiben brauchst du ein eigenes Token **mit** Schreibrecht. Lösch es nach dem Import wieder, der Abgleich kommt mit
dem lesenden aus. Gerätetypen aus der NetBox Device-Type-Library (mit Interface-Vorlagen) legst du am besten vorher
an: Das Tool nimmt einen vorhandenen MikroTik-Typ mit gleichem Modell oder gleicher Teilenummer, sonst einen, dessen
Modell mit dem Namen des Geräts beginnt. Verglichen wird mit `board-name` und dem Routerboard-Modell, das der Agent
seit 2026-11-25 mitmeldet (`rb`, z.B. `C52iG-5HaxD2HaxD` für den hAP ax², in der Library `C52iG-5HaxD2HaxD-TC`). Passen
mehrere (z.B. `…RM` und `…IN`), nimmt es den ersten und sagt das; ein Treffer über `rb` geht vor. Fehlt ein Typ
(z.B. hAP be³, CHR), legt es ihn an, mit Interface-Vorlagen aus den physischen Ports des ersten Geräts (Typ aus dem
Namen geschätzt: `ether` = 1000base-t). `--type-yaml <verzeichnis>` schreibt dazu je neuem Typ einen Entwurf im
Format der Library – Grundlage für einen Pull-Request, nach dem Datenblatt zu ergänzen (Geschwindigkeit, PoE, wifi,
Netzteil). Ein Gerät, das noch nichts
gemeldet hat, kommt nur mit MGMT-Adresse an `vlan<mgmtVlan>`.

**Netze, die mehrere Standorte gleich nutzen** (z.B. Onboarding-VLAN 88, WireGuard-Admin, DT2.6): Gibt es den
Prefix schon global an einer anderen Site, überspringt der Import ihn samt Adressen und nennt die Option. Mit
`--vrf <standort> --vrf-net 192.168.88.0/24 --vrf-net 192.168.250.0/24` legt er diese Netze und ihre Adressen in
einer eigenen VRF an, alles andere bleibt global. Der Abgleich findet die VRF selbst über die Prefixe der Site.

Danach `tools/netbox-compare.py`: Direkt nach dem Import sollte es keine Abweichung melden.

**Regelmäßiges Update (`--live`, DT2.4).** Nach dem Start-Import hält `netbox-import.py --live` die Ist-Felder in NetBox
aktuell, z.B. per Timer im NetBox-Container (Token mit Schreibrecht):

```bash
tools/netbox-import.py --site <slug> --manager cfm-netbox@<manager> --read-only --key <key> \
  --netbox https://netbox.example --token-file ~/.netbox-token-rw --live                # Ist pflegen, Rest zeigen
tools/netbox-import.py … --live --adopt-plan                                      # Neues auch anlegen
```

* Ist-Felder (eigene Custom Fields, nur cfm schreibt sie): `cfm_live_ros` (RouterOS) und `cfm_live_seen` (letzte
  Statusmeldung, UTC) am Gerät, `cfm_live_neighbor` (LLDP/MNDP: `<Gerät>:<Port>`) am Interface; eine leere Seriennummer
  wird gefüllt, eine abweichende nur gemeldet. Geschrieben wird nur, was sich geändert hat.
* Neue Objekte (Gerät, Port, Kabel, Adresse …) zeigt der Lauf wie der Probelauf mit `+`; `--adopt-plan` legt sie
  an und füllt leere Plan-Felder. Abweichende Plan-Werte (z.B. ein anderes `cfm_port`) bleiben in NetBox stehen und
  erscheinen danach im Bericht des Abgleichs – die Planung gehört NetBox. Nur wenn cfm recht hat (z.B. nach einem
  Umbau, den du zuerst in den Site-Daten gemacht hast), ersetzt `--overwrite` sie durch die Werte aus cfm:
  `cfm_role`, `cfm_port_default`, `cfm_port`, 802.1Q-Modus samt VLANs, LAG, DNS-Name, Rolle und Interface einer Adresse,
  primary IPv4 (DT2.9). Jede Zeile `≠ … alt -> neu` nennt den alten Wert; ohne `--adopt-plan` bzw. `--write`
  nur gezeigt. Die Seriennummer bleibt immer.
* Exit-Code 1, wenn der Plan abweicht.
* Ohne Timer und Token geht es auch in NetBox: Custom Script *cfm-Ist* (`tools/netbox/cfm_abgleich.py`, DT2.8) als
  wiederkehrender Job (*Recurs every*), Einrichtung wie der Abgleich in `tools/netbox/README.md`.

**Plan übernehmen (NetBox → cfm, DT2.5).** Was in NetBox geplant ist, kommt als Vorschlag in die Site-Daten:
`tools/netbox-adopt.py` zeigt einen unified diff gegen das Site-Overlay, `--write` trägt ihn dort ein.
NetBox selbst schreibt nie in cfm – übernommen wird erst mit `upload-seed.sh --site` und einem Release.

```bash
tools/netbox-adopt.py --overlay site-a --netbox https://netbox.example --token-file ~/.netbox-token --site <slug>
tools/netbox-adopt.py … --diff-file vorschlag.diff     # als Datei (patch -p1 -d site-a < vorschlag.diff)
tools/netbox-adopt.py … --write                     # Overlay ändern, dann git diff, upload-seed.sh --site
```

* `hosts/<gerät>.rsc`: `ports` aus `cfm_port` der Interfaces, `portDefault` aus `cfm_port_default`,
  `links` aus Kabeln zwischen zwei Geräten mit Hostfile. Eine LAG mit Mitgliedern wird ein Bond (DP2.1):
  `"bonds"={"<LAG>"={"slaves"="<Mitglieder>"}}`, ein vorhandener Eintrag behält `mode`, `hash` und `primary`; ihr
  Profil (`cfm_port` der LAG) kommt unter `ports`. Mitglieder einer LAG gehören nicht unter `ports` (Hinweis, DT2.9).
* `mlag.rsc`: Eine LAG gleichen Namens an beiden Knoten eines Paars ist ein MLAG-Bond (DP2.2). Neue oder geänderte
  kommen als Zeile `:set ($cfmMlag->"<Paar>"->"bonds"->"<LAG>") {"id"=…;"ports"=…;"profile"=…}` ans Ende; eine neue
  `id` ist die höchste des Paars plus eins (Kommentar darüber: prüfen). `peer-<Paar>` wird nur verglichen.
* `wireguard.rsc`: ein Tunnel `wg-site-<standort>` nur in NetBox als auskommentierter Vorschlag für `sites` (DR4.3),
  mit `endpoint` aus der outside IP der Termination, wenn gepflegt. `pubkey` und `nets` trägst du ein.
* `leases.rsc`: Adressen mit DNS-Namen in einem Prefix mit VLAN, die keinem cfm-Gerät gehören und eine MAC haben (am
  Interface des Geräts bzw. der VM, sonst `cfm-Lease <MAC>` in der Beschreibung wie nach dem Start-Import). Name = erstes
  Label des DNS-Namens, Adresse als Host-Anteil; neue Leases ans Ende des VLAN-Blocks, geänderte MAC/Adresse in der Zeile.
* `vlans.rsc`: VLANs, die es nur in NetBox gibt, als Kommentar-Vorschlag am Ende – Zone, DHCP usw. entscheidest du.
* Nichts wird gelöscht; was nur in cfm steht, nennt das Tool als Hinweis. Kommentare und Reihenfolge bleiben. Neue
  Geräte (ohne Hostfile) nimmst du wie gewohnt auf. Exit-Code 1 = Vorschlag vorhanden.

**Aus NetBox auslösen.** Das Custom Script `tools/netbox/cfm_abgleich.py` startet den Abgleich auf Knopfdruck in NetBox
(*Anpassen → Skripte → cfm-Abgleich*, Site wählen). Es liest den Plan über die Datenbank, Soll und Ist als User
`cfm-netbox` vom Primary-Manager. Der darf nur lesen und `cfm-netbox-run` starten; das Skript gibt Soll und Ist als Text
aus (kein SFTP). Dafür in `global.rsc` `"netbox"={"from"={"<IP des Containers>/32"}}` und den Schlüssel des
Containers als `authorized_keys.cfm-netbox`; Einrichtung im Container: `tools/netbox/README.md`. Dasselbe von der
Kommandozeile: `netbox-compare.py … --manager cfm-netbox@<manager> --read-only --key <datei>`.

**Grenzen.** Kabel zu Geräten ohne LLDP/MNDP sieht nur NetBox und das Hostfile. Adressen aus DHCP (z.B. ein WAN mit
`dhcp`) fehlen im Export. Der Weg über `cfm-netbox` wertet immer das letzte Release aus (kein `--ver`). Vorschläge für
die Site-Daten macht `netbox-adopt.py` (siehe oben).

### 8.22 Leases von außen eintragen (DN1.3)

Ein neuer Container, eine VM oder ein IoT-Gerät bekommt seine feste Lease, ohne dass jemand den cfm-Editor öffnet:
Ein Skript am Primary-Manager trägt sie in `work/leases.rsc` ein, prüft und gibt ein Release heraus.

**Was der Befehl macht** (`$cfmLease add …`, von außen über das Skript `cfm-lease`):

* Ohne `mac` wählt er eine zufällige, lokal verwaltete MAC (`02:…`) – die setzt man dann am Gast. Ohne `ip` nimmt er
  die erste freie Adresse über dem DHCP-Pool, sonst darunter, nie Gateway, `dhcpGw` oder .251–.254.
* Name, MAC oder IP schon vergeben → Abbruch, nichts geändert. Dieselbe Lease noch einmal (Name, VLAN, MAC gleich)
  → `LEASE exists`, kein Release. Ein Fehler von `$cfmCheck` zur neuen Lease nimmt sie wieder heraus.
* Release nur, wenn `work/` sonst dem letzten Release entspricht – liegen im Editor noch andere Änderungen, bleibt die
  Lease in `work/` und das Release macht der Admin (`RELEASE no (…)`). Ist `leases.rsc` dabei im cfm-Editor offen,
  zeigt er einen Hinweis mit „Unterschiede“ und „Neu laden“ (DT3.1.3). Stehen alle Ringe auf der neuesten Version,
  geht das Release an alle, sonst nur an Ring 0.
* `acme=yes` gibt den CNAME `_acme-challenge.<name>.<domain>` für acme-dns aus (Ziel aus `lease.acme`); anlegen muss
  man ihn beim DNS-Anbieter selbst.
* `del name=<n>` entfernt eine Lease, die als eigene Zeile in `leases.rsc` steht (so legt `add` sie an: im Block des
  VLANs oder, ohne Block, als angehängte `:set`-Zeile); mehrere Leases in einer Zeile löscht man im Editor.
  `list [vlan=<vid>]` zeigt die Leases. Danach `pull-site.sh`, damit das Site-Overlay
  den Stand bekommt.

Die Zeilen `LEASE …`, `RELEASE …`, `CNAME …` und `RESULT …` sind ein Protokoll, das `tools/cfm-lease.sh` und der
Proxmox-Sweep auswerten: Schlüsselwörter (`ok`, `exists`, `removed`, `no`, `error`) fest englisch, Gründe und Fehler in
der Sprache des Builds.

**Einrichten.**

1. `global.rsc`: `"lease"={"from"={"<Adresse des Aufrufers>"}}`, für acme-dns zusätzlich `"acme"="<fulldomain>"`.
2. Schlüssel des Aufrufers erzeugen (`ssh-keygen -t ed25519 -N "" -f …`), den öffentlichen Teil als
   `work/authorized_keys.cfm-lease` ablegen, `$cfmRelease`.
3. Aufruf: `tools/cfm-lease.sh -k <key> cfm-lease@<manager> add name=web1 vlan=30` oder direkt
   `ssh cfm-lease@<manager> ':global cfmLeaseArg "add name=web1 vlan=30"; /system script run cfm-lease'`.
   Die Ausgabe nennt `LEASE ok … ip=…`, `RELEASE v<N>` und am Ende `RESULT ok` bzw. `RESULT error: …`.
4. REST (z.B. Home Assistant): `"rest"="yes"` und `www-ssl` in `services`; Passwort in den Vault
   (`$cfmSecret key=user.cfm-lease value=…`), der Secret-Push setzt es am Primary (auch nach dem Neuanlegen des Users,
   `$cfmCheck` warnt, solange es fehlt), dann `CFM_LEASE_PW=… tools/cfm-lease.sh -r cfm-lease@<manager> add …`
   (POST `/rest/execute` mit demselben Befehl).
5. Entfernen: `del name=<n>`; mit `mac=<MAC>` nur, wenn die Lease noch diese MAC hat (so arbeitet der Proxmox-Sweep).

**Proxmox** (`tools/pve/`, Anleitung in `tools/pve/README_de.md`): `cfm-lease-pve.py` läuft als systemd-Timer alle zwei
Minuten und trägt jeden Gast mit dem Tag `cfm` ein – Name = VM-Name bzw. Hostname des Containers, MAC und VLAN
(`tag=`) aus `net0`, ohne Tag das VLAN aus `VLAN_MAP`/`DEFAULT_VLAN`. Container mit fester Adresse in `net0` lässt es aus.
Für die Proxmox Community Scripts gibt es zusätzlich den Hook `cfm-lease-hook.sh` (`var_post_install` in
`/usr/local/community-scripts/default.vars`): Er setzt beim neuen Container den Tag und trägt ihn sofort ein.
Gibt es einen Gast, den das Tool eingetragen hat, im ganzen Cluster nicht mehr, entfernt der Sweep seine Lease wieder
(`del` mit seiner MAC; ein migrierter Gast bleibt, ein neuer Gast mit gleichem Namen behält die Lease; `DEL_GONE=no`
schaltet das ab).

**Grenzen.** Die erste DHCP-Anfrage eines neuen Gasts kann noch eine Adresse aus dem Pool bekommen (Release und Apply
brauchen etwa eine Minute); dann im Gast die Lease erneuern oder neu starten. Nimmt man einem Gast nur den Tag weg,
bleibt seine Lease (`del` von Hand). Nur `net0` zählt.

### 8.23 Dateinamen klein: Umstieg eines Standorts (TODO 103, DM1.3.1)

Seit dem Framework vom 2026-11-30 sucht der Manager `state/<name>/`, `meta/keys/<name>.pem` und
`work/hosts/<name>.rsc` nur noch in Kleinbuchstaben. Ein Standort mit Namen wie `hAP-Flur` braucht beim Update einmal
`tools/lower-names.sh`, sonst fände der Manager Status, Schlüssel und Hostfiles nicht. `$cfmCheck` meldet einen
Fehler (und das Release bricht ab), solange in diesen Pfaden Großbuchstaben stehen.

```bash
tools/upload-seed.sh admin@<primary> --overlay site --site     # Hostfiles gehen klein hoch (Hinweis)
tools/lower-names.sh admin@<primary> --dry-run                 # zeigt, was umbenannt wird
tools/lower-names.sh admin@<primary>                           # lädt die Manager-Module neu, benennt um
# am Manager: $cfmCheck (ohne Meldung zur Schreibweise), $cfmRelease ...
tools/lower-names.sh admin@<backup>                            # wenn der Backup-Manager das Release hat
tools/pull-site.sh admin@<primary> --overlay site              # Overlay: hosts/ klein (alte Namen umbenannt)
```

* Das Skript benennt per SFTP um (User mit `ftp`-Recht, wie `upload-seed.sh`). Gibt es einen Ordner schon in
  beiden Schreibweisen (der neue Manager hat schon geschrieben), wandern die fehlenden Dateien in den kleinen, der
  alte verschwindet; zwei Schlüssel- oder Hostfiles mit verschiedenem Inhalt meldet es als Konflikt (Exit-Code 1).
* `archive/v*` bleibt, wie es ist: `$cfmRollback` auf eine Version davor schreibt deren Hostfiles klein nach `work/`.
* User `cfmd-<name>` auf dem Manager und die Manifeste (`live/m/<serial>.mf`) ändern sich nicht; die Geräte merken
  nichts. Ein Git-Export von `state/` (Hook) sieht die Ordner danach klein.

### 8.24 IPv6 einschalten (DR5.1, TODO 13)

Grundgerüst: Die Rolle `router` gibt ausgewählten VLANs IPv6 mit SLAAC, kündigt sich per Router Advertisement an und
filtert IPv6 wie IPv4 nach der `policy`. Kein NAT, kein DHCPv6-Server.

1. **Präfix wählen.** Fest: `global.rsc` `"ipv6"={"prefix"="2001:db8:5::/48";…}` (vom Provider fest zugeteilt;
   der Upstream muss das Präfix zum Router routen, `gw6` im Hostfile ist die Gegenrichtung). Dynamisch: `prefix`
   leer lassen und im Hostfile des Routers `"wan"={…;"dhcp6"="yes"}`. Der Router holt per DHCPv6-PD ein Präfix
   (Fritz!Box: in den IPv6-Einstellungen des Heimnetzes den DHCPv6-Server Präfixe an andere Router vergeben lassen,
   IA_PD; Wortlaut je nach FRITZ!OS), Pool `cfm-pd6`, und
   gibt jedem VLAN ein /64 daraus, in der Reihenfolge, in der RouterOS sie vergibt.
2. **ULA wählen** (empfohlen): einmal ein zufälliges /48 aus `fd00::/8`, z.B. mit
   `printf 'fd%s:%s%s:%s%s::/48\n' $(openssl rand -hex 5 | sed 's/../& /g')`, als `"ula"` eintragen. Damit
   hat jedes VLAN eine feste interne Adresse des Routers (`<ULA>:<ID>::1`), und das RA nennt sie als DNS-Server;
   die Clients fragen dann den DNS des Routers (Adlisten, DN3.1) auch über IPv6.
3. **VLANs einschalten:** `vlans.rsc` `"ipv6"="yes"` (Subnetz-ID = VID als Hex-Ziffern: VLAN 20 → `…:20::/64`)
   oder eine eigene ID (`"ipv6"="3a"`). Bei einem `/56` passen nur IDs bis `ff`, bei einem `/60` bis `f`; `$cfmCheck`
   meldet, was nicht passt.
4. `$cfmCheck`, `$cfmRelease`. Am Router: `/ipv6/address/print`, `/ipv6/nd/print`; an einem Client die Adresse aus
   dem Präfix und als DNS-Server die ULA des Routers.

**Firewall:** Block `fw6r` vor `fw6` der Rolle `base`. Input: DNS und NTP aus allen Zonen, alles aus den
`mgmtAccess`-Zonen, mit DHCPv6-PD die Antworten am WAN (`udp/546` von `fe80::/10`). Forward: Antworten, ICMPv6, dann
die `policy` – `"*"` (alles), `"wan"` (ins Internet), Zonen, `mtupdate` und Freigabelisten (`allow:…`, DR5.2). Eine
Freigabeliste bekommt dazu eine eigene IPv6-Adressliste gleichen Namens: Hostnamen löst RouterOS dort per AAAA auf,
Einträge `*.domain` füllt der DNS des Routers mit seinen Antworten. IPv4-Adressen und -Netze in einer Liste gelten nur
für IPv4; eine Liste nur aus IPv4-Adressen bekommt keine IPv6-Regel (die Zone erreicht deren Ziele über IPv6 nicht).
Danach `local-forward` (eigene Regeln) und Drop mit Log `cfm-drop6f`.

**Grenzen des Grundgerüsts:** Mit VRRP (`routerId`) macht nur der Router mit `routerId` 1 IPv6, ohne Umschalten:
Fällt er aus, haben die Clients kein IPv6 mehr, IPv4 läuft weiter (`$cfmCheck` warnt). Isolierte VLANs (`isolate`)
können kein IPv6 (der Filter kennt nur IPv4). Mit nur DHCPv6-PD und ohne ULA kündigt das RA keinen DNS-Server an (die
Adresse aus dem Pool kann wechseln); die Clients fragen dann per IPv4. Feste Leases, DNS-Namen und Freigaben je
Client (DR2.9: Adresse und MAC der Lease) gibt es nur für IPv4.

## 9. Sicherheitsnetze und Notfälle

| Situation | Automatisch | Deine Aufgabe |
|---|---|---|
| Fehler in einem Template | Gerät bricht ab, rollt per Backup zurück, meldet `failed …` und merkt die Version als `bad` | Fehler beheben, neu releasen (die neue Version ist nicht `bad`) |
| Gerät nach dem Apply unerreichbar | Watchdog rollt nach 5 min plus einigen Minuten Wiederholungen zurück (im Labor ~10 min; läuft der Apply noch oder hängt er: ein Intervall später, ~16 min, `cfm-APL074`), Ergebnis `rollback-watchdog` | Ursache (Ports/VLANs) im Hostfile beheben |
| Fehlerhafte Version schon in Ring 0 | Ringe 1 und 2 bekommen sie nicht | reparieren oder `$cfmRollback ver=<N>` |
| Zurück auf einen alten Stand | – | `$cfmRollback ver=<N> [all=yes]`. **Achtung:** überschreibt `work/` mit dem alten Stand |
| Primary-Manager fällt aus | Geräte laufen mit ihrem Stand weiter; der Backup hält ihre SFTP-User gesperrt bereit (DS2.5), weist ihre SSH-Versuche ohne Log-Eintrag ab (DS2.5.1) und liefert erst nach der Beförderung aus; ist der Primary zugleich CAPsMAN, senden die APs im lokalen Fallback weiter (ohne FT zwischen den APs) | bei längerem Ausfall auf cm2 `$cfmPromoteManager` (schaltet die SFTP-User frei und hebt die SSH-Sperre auf, die Geräte ziehen sofort von cm2), dann `managers` tauschen und releasen |
| Primary kommt zurück | – | nach einer Beförderung den alten Primary neu als Backup aufsetzen |
| Ein Switch eines MLAG-Paars fällt aus | doppelt angebundene Geräte laufen über den anderen Knoten weiter (LACP, DP2.2; auf Hardware noch nicht geprüft) | Gerät tauschen bzw. aufnehmen (7.4), beide Knoten im selben Ring lassen |
| CAPsMAN fällt aus | APs senden nach ~10 s mit der lokalen Kopie der `master`-SSID weiter (weitere SSIDs nur mit `fallback="yes"`, DW1.12, auf Hardware geprüft); kommt er zurück, übernimmt er wieder | bei längerem Ausfall die Rolle `capsman` auf ein anderes Gerät verschieben (6.6) |
| Onboarding hängt | Sitzung endet nach `onboard.timeout`, der Port fällt zurück | `$cfmOnboardStatus`, Log, ggf. `$cfmOnboardAbort` |
| Release stoppt mit „Prüfung“ | nichts wurde ausgerollt | Fehler beheben oder bewusst `force=yes` |
| RouterOS-Update schlägt fehl | Gerät bleibt auf der alten Version, Status `fehlgeschlagen`, kein weiterer Neustart | Log am Gerät lesen, `$cfmUpgrade cancel=yes host=<name>`, neuen Auftrag erteilen |
| Beide Manager verloren | – | Git-Kopie (`work/`, `meta/`, `archive/`) auf neuen Manager, Vault aus `vault/*.bak` (mit `vaultpw`); mit `sshHostKeys` `pin` dann `$cfmHostKeyRestore name=<alter Name>` |
| Primary ersetzt, Geräte prüfen Host-Keys (`pin`) | Geräte weisen den neuen Manager ab („host key not trusted“), laufen aber mit ihrem Stand weiter | auf dem neuen Manager (Vault aus dem Backup-Manager bzw. `vault/*.bak`) `$cfmHostKeyRestore name=<alter Name>`: alter Host-Key und User-Schlüssel, die Geräte ziehen wieder |

Zum Totalverlust: Das Vault-Backup ist ein vollständiges, verschlüsseltes RouterOS-Backup des
Managers. Am sichersten stellst du es auf **baugleicher** Hardware wieder her. Ob dabei auch alle
Schlüssel übernommen werden, ist nicht getestet. Andernfalls musst du die Geräte neu aufnehmen
(Bootstrap bzw. Onboarding), ihre Konfiguration kommt dann wieder aus dem Archiv.

---

## 10. Sicherheit

* **Vertrauensmodell:** Manager steuern Geräte über den User `cfm` mit ihrem Schlüssel. Geräte
  haben am Manager nur Lesezugriff (Gruppe `cfm-dev`). Jedes Manifest ist mit einem
  gerätespezifischen Schlüssel signiert, Dateien per SHA-512 geprüft. Rückmeldungen der Geräte
  liest der Manager nur als Daten und führt sie nie aus.
* **Identitätsprüfung:** Vor jedem Secret-Push beweist das Gerät per Challenge-Response, dass es
  seinen Geräteschlüssel kennt (`ssh-exec` prüft ohne `sshHostKeys` keine Host-Schlüssel). Ein Gerät, das sich nur
  unter der IP ausgibt, bekommt keine Secrets. `$cfmRekey` erneuert Geräteschlüssel, zum Beispiel
  bei Verdacht auf eine Kompromittierung.
* **Host-Keys prüfen (DS1.5.1, `"sshHostKeys"="pin"`, ab RouterOS 7.25):** Ohne gibt sich im MGMT-Netz jeder als
  Manager aus (Downloads scheitern dann an der Signatur) oder als Gerät (`ssh-exec` des Managers ohne Secrets). Mit
  `pin` tragen die Geräte die Host-Keys der Manager-Adressen aus `managers` in `/ip/ssh/known-hosts` ein (Kommentar
  `cfm:kh:m`, aus dem Manifest), die Manager zusätzlich die aller aufgenommenen Geräte (`cfm:kh:d`, nach jedem Apply,
  Enroll und Schlüsselwechsel) und den Git-Host (`hook.hostKey`); dann schalten sie die Prüfung ein. Ersten Kontakt
  haben Manager über das Onboarding-VLAN (`known-hosts-trusted-subnets`) und beim `$cfmEnroll` mit der angegebenen
  Adresse, bis der Schlüssel des Geräts feststeht (höchstens 30 min). `$cfmRekey … sftp=yes` und `$cfmTrust` geben
  neue Schlüssel sofort weiter. Den privaten Host-Key jedes Managers hält der Vault (`hostkey.<name>`, beim Enroll,
  Schlüsselwechsel, sonst `$cfmHostKeySave`); `$cfmHostKeyRestore` spielt ihn auf einem Ersatzgerät ein (Abschnitt 9).
  `$cfmCheck` weist ein Release ab, wenn keine Adresse aus `managers` einem Manager mit Host-Key gehört
  (`cfm-CHK241`) – sonst wären die Geräte danach abgeschnitten; fehlt der Schlüssel nur für eine Adresse (z.B. ein
  Backup-Manager, der noch nicht aufgenommen ist), warnt es (`cfm-CHK244`), und die Geräte lassen sie aus. Nach einem Reset steht die Prüfung auf dem Gerät
  wieder an, der Bootstrap schaltet sie bis zum ersten Apply aus. Eigene Einträge in `known-hosts` unter den
  Adressen der Manager bzw. Geräte ersetzt cfm. Einführung: `pin` setzen, `$cfmCheck`, releasen; zurück: Schlüssel
  löschen und releasen (die Einträge `cfm:kh:*` verschwinden wieder).
* **SFTP-/Host-Schlüssel erneuern (DS2.5):** `$cfmRekey host=<n> sftp=yes` (bzw. `all=yes sftp=yes`,
  Manager zuletzt) erzeugt auf dem Gerät einen neuen ed25519-Host-Key – er ist zugleich sein
  SFTP-Schlüssel am Manager. Deine SSH-Clients melden den Host-Key danach einmal als geändert
  (`ssh-keygen -R <ip>`). Bei einem Manager kommt der neue Schlüssel zuerst auf **alle** aufgenommenen
  Geräte (User `cfm`); ist eines nicht erreichbar, bricht der Befehl ab und der alte gilt weiter.
  Danach haben `cfm` und die Admin-User aus `users` den neuen Schlüssel, `$cfmTrust` entfernt den
  alten, und eine vorhandene `cfm-bootstrap.rsc` wird neu geschrieben. Ein Git-Host (`hook`) braucht
  den neuen Manager-Schlüssel von Hand (`meta/keys/<manager>.pem`, umwandeln mit
  `ssh-keygen -i -m PKCS8 -f <datei>`; mit `sshHostKeys` `pin` steht er schon umgewandelt in
  `meta/hostkeys/<manager>.pub`). Der Backup-Manager übernimmt neue Geräteschlüssel mit seinem
  nächsten Spiegel (spätestens nach etwa 10 min); seine Geräte-User bleiben bis zu einer Beförderung
  gesperrt. Offene RouterOS-Aufträge (`$cfmUpgrade`) spiegelt er samt Paketen in seine eigene Ablage – nach
  einer Beförderung laden die Geräte dort (Platz: so viel wie die Pakete der offenen Aufträge).
* **Minimale Firewall:** Switches, APs und Manager lassen nur Antworten, ICMP und Verbindungen aus
  den Management-Netzen zu (MGMT, `mgmtAccess`, `mgmtExtra`), Manager zusätzlich DHCP für das
  Onboarding. MNDP mit Quelle `0.0.0.0` (Bridge-Ports ohne Adresse, z.B. hinter den Karten einer VM)
  wird still verworfen (DR2.5), der Rest begrenzt geloggt (`cfm-drop`) und verworfen. Für IPv6 gilt auf allen
  Geräten: nur Antworten, ICMPv6 und Link-Local aus dem MGMT-VLAN. Router behalten ihre
  Zonen-Firewall.
* **Syslog (DU3.4):** Er geht per UDP im Klartext übers MGMT-VLAN (8.15). Konfig-Änderungen stehen darin mit
  Benutzer und Befehl; Passwörter, Passphrasen, SNMP-Passwörter und WireGuard-Schlüssel schwärzt RouterOS.
  **Dateiinhalte nicht:** `/file/add`/`/file/set` mit `contents=` landen vollständig im Log. cfm überträgt
  deshalb keine Schlüssel als Dateiinhalt (der Rekey eines Managers exportiert den Host-Key neu) und kopiert
  das Release-Archiv per `/file/copy`. Eigene `.post.rsc` und Templates: keine Geheimnisse per `/file/add`.
  Ändert ein Release Skripte (Agent, Manager-Bibliothek, SSID-Schalter), steht auch `/system script set`
  mit dem ganzen Quelltext im Log; cfm-Skripte enthalten keine Geheimnisse, eigene Skripte sollten es auch nicht.
* **Nachbarsuche:** LLDP/MNDP/CDP läuft auch an Access-Ports; Endgeräte sehen Modell, Version und
  Identität des Switches (bewusste Entscheidung für den Netzplan).
* **PPSK:** Passphrasen liegen nur im Vault und kommen per Secret-Push. Wer eine Passphrase kennt,
  landet in deren VLAN; vergib sie wie Schlüssel und begrenze Gäste-Passphrasen per `expires`.
* **Manager schützen:** Wer den Manager kontrolliert, kontrolliert die Flotte. Physischer Schutz,
  wenige Admins, Zugriff nur aus dem MGMT-Netz.
* **Werks-User `admin`:** Nach dem Onboarding-Reset hat er wieder das Aufkleber-Passwort, bei
  älteren Modellen ein **leeres Passwort**. Mit `adminUser="disable"` (Standard) schaltet cfm ihn ab,
  sobald auf dem Gerät ein eigener Benutzer aus `users` aktiv ist, nie vorher. Nach einem
  Secret-Push passiert das sofort, und ein von Hand wieder aktivierter `admin` wird beim nächsten
  Apply erneut abgeschaltet. Ausnahme für einzelne Geräte im Hostfile:
  `:global cfmG; :set ($cfmG->"adminUser") "keep"`.
* **Onboarding:** Das Onboarding-VLAN ist nur während einer Sitzung an genau einem Port
  untagged und erreicht nur die MikroTik-Update-Server. RouterOS prüft bei `ssh-exec`/`fetch`
  keine Host-Schlüssel. Sorge deshalb dafür, dass niemand anderes im Onboarding-VLAN hängt.
* **DNS-Selbstbedienung (DN3.2):** Der gemeinsame User `dns` darf nichts ändern, aber per REST alles
  lesen, was die Gruppe `read` zeigt: die Konfiguration des Routers ohne Passwörter und Schlüssel
  (`!sensitive`) und das ganze DNS-Log aller Clients – die Beschränkung auf die eigene IP macht nur das
  Lesezeichen. Anmeldung über `http`, also im Klartext im VLAN. Passwort deshalb nur an Leute geben, denen
  du das zutraust, und `self.zones` auf vertrauenswürdige Zonen beschränken (keine Gäste). Wechsel:
  `$cfmSecret key=user.dns value=…`, dann `$cfmSecretPush host=<router>`.
* **`vaultpw`** gehört offline in einen Passwortmanager, nicht auf den Manager allein.
* **Git-Host:** nur Forced Command für den Manager-Schlüssel, der Lese-User `cfm-git` am Manager.
* **Persönliche Admin-SSH-Keys:** optional über `authorized_keys.<user>` je Person (siehe
  Datenmodell, DS3.3). Das Passwort gilt danach nur noch für Winbox/WebFig, SSH verlangt den Key. Gibt
  es die Datei eines Users, entfernt jeder Apply dessen Keys, die nicht drinstehen – auch von Hand
  hinzugefügte. Entzug je Person: Zeile löschen bzw. Datei leeren, dann `$cfmRelease`.

---

## 11. Eigene Templates

Eigene Logik gehört in eine neue Rolle (`roles/<name>.rsc`) oder in `hosts/<name>.post.rsc`.

### 11.1 Bausteine aus `lib/lib.rsc`

| Funktion | Zweck |
|---|---|
| `$cfmEnsure m=<menü> k=<key> p=({…}) [n=({…})] [a=({…})] [x="Text"]` | Objekt verwalten: anlegen, angleichen, bei Wegfall entfernen. `n` = natürlicher Schlüssel zum Übernehmen vorhandener Objekte, `a` = Werte nur beim Anlegen |
| `$cfmSet m=<menü> p=({…}) [n=({…})]` | Werte an Singletons oder eingebauten Objekten setzen (ohne Tag, ohne Aufräumen) |
| `$cfmBlock m=<menü> k=<key> l=<Liste>` | reihenfolge-sensitive Listen (Firewall, NAT, Provisioning) als Block |
| `$cfmNet <vid>`, `$cfmVids <spec>`, `$cfmProfile <spec>`, `$cfmHas <rolle>` | Adressdaten eines VLANs, VLAN-Mengen, Port-Profil, Rollenprüfung |

Beispiel:

```
:global cfmEnsure
$cfmEnsure m="/ip/dns/static" k="post:dns:nas" p=({"name"="nas.internal";"address"="192.168.20.20"})
```

Eigene Schlüssel mit eigenem Präfix (hier `post:`): Ein Schlüssel, den auch eine Rolle vergibt (z.B.
`dns:<name>` für die Leases der Rolle `router`), meint dasselbe Objekt, und beide setzen bei jedem
Apply ihre Werte.

Neue Menüs, die aufgeräumt werden sollen, gehören in die Liste `cfmMenus` in `lib/lib.rsc`. Kennt ein
Menü kein `comment` (z.B. `/queue/type`, `/ipv6/nd`), kommt es zusätzlich in `cfmByName` mit Schlüsselfeld und
Muster: Dort ist `k` der Wert dieses Feldes, und cfm gehören die Objekte, auf die das Muster passt (`/queue/type`:
Name `cfm-…`, DR2.7; `/ipv6/nd`: Interface `vlan<VID>`, DR5.1).
Der WLAN-Teil (`$cfmWifiRender`, `$cfmCapsmanOn` …) steht in `lib/lib-wifi.rsc` und ist nur auf
Geräten mit Rolle `ap`, `capsman` oder `manager` geladen (DG4.3).

**Feature-Module (DG4.6):** Code, den nur Sites mit einem bestimmten Feature brauchen, gehört in eine
eigene Datei `lib/<rolle>.<feature>.rsc` (Name nur aus `a-z`, `0-9`, `-`). Das Manifest liefert sie
jedem Gerät mit dieser Rolle (`base.*` allen), ohne sie zu importieren; die Rolle lädt sie per
`$cfmFeat "<rolle>.<feature>"` nur, wenn das Gerät das Feature nutzt – oder solange Reste aufzuräumen
sind, die der Abgleich nicht kennt (Objekte ohne `cfm:`-Kommentar). Ein Import sieht die Locals der
Rolle nicht: Werte über `:global cfmCtx` übergeben. Beispiel aus `roles/base.rsc`:

```
:local snmp ($cfmG->"snmp")
:if ([:typeof $snmp] = "array") do={ :if ([:len ($snmp->"from")] > 0) do={ $cfmFeat "base.snmp" } }
```

Erzeugt eine Rolle ein Skript (`/system/script`), gehört dessen Code ebenso in eine Datei
`lib/<rolle>.<name>.rsc` statt in Strings mit Escapes: als Funktion (`:local f do={ … }`, damit die Datei
allein `:parse` besteht), gelesen per `[$cfmBody "<rolle>.<name>"]`; die Rolle setzt die Werte als Locals davor
und den Aufruf dahinter (Beispiele: `router.dnsreq`, `capsman.ssid`). Für die Auslieferung gilt dasselbe wie
für Module; `capsman.*` bekommt auch die Rolle `manager` (ohne Gerät mit Rolle `capsman` ist sie CAPsMAN).

Objekte, die nur das Modul anlegt, räumt der Abgleich weg, sobald es nicht mehr geladen wird. Was der
Abgleich nicht kennt (Objekte ohne `cfm:`-Kommentar, z.B. Log-Regeln), baut die Rolle selbst ab, nicht das
Modul: `tools/upload-seed.sh` lädt ein Modul nur hoch, wenn die Site das Feature nutzt, und entfernt es
sonst auf dem Manager. Die Regel dafür gehört nach `tools/feature-module.py` (ohne Regel wird das Modul
immer hochgeladen), dieselbe Bedingung nach `$cfmCheck` (`lib/mgr-check.rsc`, Abschnitt Feature-Module).
`tools/rsc-check.py` prüft Namen, Rolle und Datei (Regel `feature-modul`).

**Probelauf beachten:** `$cfmPlan` führt die Rollen mit `cfmDry=true` aus. `$cfmEnsure`,
`$cfmSet` und `$cfmBlock` ändern dann nichts, direkte Befehle dagegen schon. Schreibe sie deshalb
als `:if ($cfmDry != true) do={ … }` (vorher `:global cfmDry`).

### 11.2 RouterOS-Syntaxfallen

Diese Fallen zeigen sich erst beim echten Laden per `/import`, nicht beim Syntaxcheck:

* Funktionen **ohne eckige Klammern** aufrufen (`$cfmEnsure …`). Eine Zeile, die mit `[` beginnt,
  liest RouterOS u.U. als Fortsetzung der vorigen Zeile.
* Array-Literale in Aufrufen in runde Klammern: `p=({…})`.
* Ein leeres Array direkt nach `:global`/`:local` (`{}`, auch über zwei Zeilen) ist ein Codeblock
  und beim `/import` ein Syntaxfehler – `({})` schreiben.
* Kein String-Literal mit Escape (`\n`, `\"`, `\$`) direkt als Argument einer eigenen Funktion –
  positionell wie `k="…"` ein Syntaxfehler, an der Konsole wie beim `/import`. In runde Klammern
  setzen (`$cfmWrite "x.json" ("{\"a\":1}")`) oder vorher in eine Local legen. Eingebaute Befehle
  (`:pick`, `/file/set …`) sind nicht betroffen.
* `:for i from=5 to=4` läuft rückwärts (zweimal) – Schleifen über eine möglicherweise leere
  Spanne vorher mit `:if` absichern.
* Kein Operator `!~` („cannot invert string“), stattdessen `!($x ~ "re")`.
* Fehlertexte aus `:onerror` nie per `=` vergleichen: RouterOS 7.24.4 hängt „ (:error; line N)“ an,
  also per `~ "^text"` prüfen.
* `:return` innerhalb von `:onerror … in={}` verlässt die Funktion nicht, ein Flag benutzen.
* Geräteabhängige Menüs (z.B. `/system routerboard`) in Leerzeichen-Schreibweise, sonst ist das
  Fehlen auf CHR/x86 ein nicht abfangbarer Syntaxfehler.

Die vollständige Liste steht im Kopf von `cfm/work/lib/lib.rsc` und in [ROUTEROS-QUIRKS.md](ROUTEROS-QUIRKS.md#im-chr-labor-verifizierte-routeros-eigenheiten-ab-7242),
die auf Hardware gefundenen Eigenheiten (z.B. `find` liefert auch dynamische Einträge)
[gleich darunter](ROUTEROS-QUIRKS.md#auf-hardware-verifizierte-routeros-eigenheiten).

**Prüfskript:** `tools/rsc-check.py` findet diese Fallen ohne Gerät, dazu unausgeglichene
Klammern, zu große Dateien und Dotfiles unter `work/`:

```bash
tools/rsc-check.py                          # alle .rsc-Dateien im Repo
tools/rsc-check.py site/                    # dein Overlay
tools/rsc-check.py --rules                  # Regeln mit Erklärung
git config core.hooksPath tools/git-hooks   # Pre-Commit-Hook: blockiert Commits mit Fehlern
```

Ist ein Fund gewollt, nimm die Zeile mit `# rsc-check: erlaubt <regel>` in der Zeile darüber
aus. Auf GitHub prüft die Action `rsc-check` jeden Push. Das Skript ersetzt weder `:parse`
(`$cfmRelease`) noch den Labortest: **Teste neue Templates im Labor**, bevor du sie releast.

---

## 12. Testlabor

`tools/chr-lab/` betreibt RouterOS-CHR-VMs in QEMU/KVM (Stern-Topologie: vm1 ist Manager und
„Switch“, vm2/vm3 hängen an dessen `ether2`/`ether3`). Schritt für Schritt für den Einstieg
(Voraussetzungen, Image, Ergebnis lesen, Fehlersuche): [tools/chr-lab/README_de.md](../../tools/chr-lab/README_de.md).
Ergebnisse der Läufe je RouterOS-Version: [TEST-STATUS.md](TEST-STATUS.md#läufe-je-routeros-version).

```bash
cd tools/chr-lab
./lab.sh start 3          # CHR-Image chr-<version>.img in ~/.cache/cfm-chr-lab
./e2e.sh fresh            # Gesamttest: Aufnahme, Firewall, Probelauf, Prüfung, Rollback, Backup-Manager,
                          # Router, Leases/DNS, Bandbreitenlimit, $cfmShow/$cfmDiff, Archiv, Schlüsselwechsel,
                          # RouterOS-Downgrade und Update vom Spiegel, Netzplan, PPSK, WLAN-Scan,
                          # Bestandsgeräte (Hostfile gw/dns/ntp/cpuVlans/bridgeFrames, Enroll ohne Apply),
                          # CAPsMAN-Umzug, Watchdog-Rollback, Admin-Keys je User, Gerätesuche, SNMPv3,
                          # Zertifikate (Test-CA), NetBox-Abgleich, Leases von außen, Dateinamen klein …
./e2e-onboard.sh fresh    # automatisches Onboarding eines "Werksgeräts" (Werks-IP 192.168.88.1)
./e2e-onboard.sh fresh dhcp   # dasselbe im CAPs-Modus (DHCP-Client, wie ein hAP an PoE/ether1)
./e2e-onboard.sh fresh manual # Switch gilt als nicht verwaltet ($cfmOnboard manual=yes)
./e2e-onboard.sh fresh devmode # Werksgerät im device-mode home: Onboarding wartet auf die Freigabe (DO1.9)
./e2e-vrrp.sh             # Router-Umzug: drei VRRP-Router hinter einem Internet-Router im LAN (5 VMs)
./e2e-mlag.sh             # LACP-Bonds, MLAG-Paar und isolierte VLANs (5 VMs, e1000-Karten)
./lab.sh stop
```

`e2e-vrrp.sh` startet fünf VMs: cm1 (Manager, zentraler Switch, dritter Router), r1 und r2 als
Router, vm4 als nicht verwalteter Internet-Router mit je einer VRF als Client in IoT und Gast, vm5
als Switch mit eigenem Ausgang über den Internet-Router (Daten in `seed-vrrp/`). Geprüft werden VIPs
und DHCP nur auf dem Master, DHCP und DNS der Router im LAN, das zugleich ihr WAN ist (DR3.1, DHCP-Client
auf vm4), die Zonen-Policy samt fester NAT-Adresse der Gäste, `mgmtExtra` bis ins
MGMT-VLAN, WireGuard über die VIP, Ausfall und Rückkehr des Masters, ein kurzer Master-Ausflug eines
Backups ohne DHCP/WireGuard (DR1.5), der Neustart des Masters und der Ausfall von zwei Routern.
`e2e-mlag.sh` verbindet fünf VMs frei per `LABLINKS` (Paare von VM-Nummern, ein Paar je Kabel; ohne
Angabe Stern) und nutzt e1000-Karten (`LABNIC=e1000`): Mit virtio meldet RouterOS keine
Geschwindigkeit, LACP bündelt dann nur einen Port. sw1/sw2 bilden das MLAG-Paar, srv1 hängt per LACP
an beiden, vm5 trägt drei Clients (VRFs) im IoT-VLAN. Geprüft werden `$cfmCheck`, Umbau, Zustand,
Ausfall eines Links (im Labor an beiden Enden abgeschaltet: Socket-Verbindungen melden keinen
Link-Ausfall), Idempotenz und Rückbau, danach die Isolation (Daten in `seed-mlag*/`).
`lab.sh` nimmt das neueste `chr-*.img` im Labor-Verzeichnis; eine andere Version per
`CHR_IMG=…/chr-7.24.2.img ./e2e.sh fresh`. Zwei Labore gleichzeitig brauchen ein eigenes
Verzeichnis und eigene Port-Basen, z.B. `LAB=~/.cache/cfm-chr-lab-b LABPORT=2300 LABSOCK=13000
./e2e.sh fresh` (Standard 2200/12000). Ein laufendes `e2e*.sh` nie bearbeiten – bash liest es
stückweise; bei längeren Läufen aus einer Kopie des Baums starten.

Das CHR-Image lädst du von download.mikrotik.com (`chr-<version>.img.zip`, entpacken). Mit
`./lab.sh ssh <n>` kommst du an die Konsole einer VM. Funkteile lassen sich auf CHR nicht testen.
Die Lab-Hostfiles setzen `adminUser="keep"`, weil `lab.sh` sich als `admin` anmeldet.
Der Update-Schritt lädt ein RouterOS-Paket (ca. 20 MB) aus dem Internet; dafür legt der Test auf
cm1 zwei Routen über `ether1` an. SFTP zwischen den CHRs ist langsam (etwa 100 KB/s), der Schritt
dauert deshalb einige Minuten. Danach aktualisiert sich cm2 mit dem eingebauten Update über
`tools/upgrade-mirror.py` (DV1.5): Die VMs erreichen den Spiegel als `10.0.2.100:80`, `lab.sh` leitet
das per QEMU auf `127.0.0.1:LABPORT+90` des Rechners weiter (braucht `nc`); der Zwischenspeicher
liegt unter `$LAB/mirror`.

---

## 13. Befehlsreferenz

Nach `/system script run cfm-mgr` im Terminal des Primary-Managers (nach einem Neustart lädt der Scheduler
`cfm-mgr-boot` die Befehle 10 s nach dem Start selbst, DM2.1.1). Gerätenamen in `host=`, `name=`, `sw=` und `ap=`
dürfen anders geschrieben sein als im Inventar (`host=hap-flur` findet `hAP-Flur`, DM1.3); ausgegeben wird der
Inventarname.

| Befehl | Wirkung |
|---|---|
| `$cfmRelease [msg="…"] [all=yes] [force=yes]` | `work/` prüfen und als neue Version an Ring 0 (bzw. alle) freigeben; `force=yes` trotz inhaltlicher Prüffehler |
| `$cfmCheck [quiet=yes]` | inhaltliche Prüfung von `work/` (läuft bei jedem Release): gibt Warnungen, Fehler und „Prüfung: N Fehler, M Warnungen“ aus und liefert `{"err"=…;"warn"=…}` zurück; `quiet=yes` nur zurückgeben (DG2.4.1) |
| `$cfmPlan host=<n>` | Probelauf: was ein Release von `work/` auf dem Gerät ändern würde (lange Berichte kürzt der Agent bei ~56 000 Zeichen, die Summe zählt alles; TODO 6) |
| `$cfmPlan host=<n> from=<verz> role=<rollen>` | Probelauf eines anderen Stands (`cfm/<verz>/`) bzw. mit anderen Rollen, ohne `work/` und Inventar zu ändern |
| `$cfmShow host=<n> [ver=<N>] [objects=yes]` | effektive Konfiguration: zusammengeführte Daten bzw. Soll-Objekte vom Gerät (8.3) |
| `$cfmDiff [ver=<A>] [to=<B>\|work]` | Unterschiede zwischen zwei Ständen: Dateien, betroffene Geräte, Zeilen der Datendateien (8.3) |
| `$cfmTlsStatus [color=no]` | Zertifikate je Gerät: Name, Resttage, Zustand (`ok`/`csr`/`err`), offener CSR am Manager, Fehler (DS3.6) |
| `$cfmTlsPull [host=<n>] [all=yes]` | Zertifikate vom Signer holen (sonst nur für Geräte mit offenem CSR), Manifeste neu, Geräte anstoßen; dasselbe startet der Signer per Skript `cfm-cert-pull` |
| `$cfmArchivePrune [keep=<n>]` | alte Versionen löschen (automatisch nach jedem Release) |
| `$cfmPromote [ring=1\|2]` | Version des vorigen Rings freigeben |
| `$cfmRollback ver=<N> [all=yes]` | alten Stand als neue Version freigeben (überschreibt `work/`) |
| `$cfmStatus [color=no]` | Flottenübersicht, erste Zeile mit der Version des Frameworks (DG1.5); holt veraltete Stände vorher selbst ab (DU1.5). Wie bei allen Tabellen (`$cfmChannels`, `$cfmLinks`, `$cfmFind`, `$cfmTlsStatus`) ist die Kopfzeile fett; `color=no` lässt die ANSI-Escapes weg, für Skripte und Logs (DU1.6) |
| `$cfmPerf [color=no]` | Messwerte des letzten Applys je Gerät: Dauer von Download samt Sicherung und Import, freier und gesamter RAM, Größe der cfm-Dateien auf dem Gerät (Kompaktheit auf kleinen Geräten wie hEX und CRS328; `tools/footprint.py` rechnet die Größe vorab nach) |
| `$cfmPush [host=<n>\|ring=<r>] [force=yes]` | sofortigen Pull auslösen (nur aufgenommene Geräte, DO2.2) |
| `$cfmCollect [host=<n>]` | Status und Export sofort abholen |
| `$cfmAudit host=<n> [op=report\|mark\|purge] [sel=all\|A1,A3]` | unverwaltete Objekte anzeigen, markieren, entfernen |
| `$cfmSecret key=<k> value=<v>` | Vault-Eintrag setzen (`user.<name>`, `psk.<ssid>`, `ppsk.<ssid>.<name>`, `vaultpw`, `wg.admin`, `wg.site`, `ddns.auth`) |
| `$cfmSecretPush [host=<n>]` | Secrets sofort verteilen |
| `$cfmVaultBackup` | verschlüsseltes Manager-Backup nach `vault/` |
| `$cfmRekey host=<n>\|all=yes` | Geräteschlüssel erneuern |
| `$cfmRekey host=<n>\|all=yes sftp=yes` | SFTP-/Host-Schlüssel erneuern (Manager zweiphasig, DS2.5) |
| `$cfmNotify test=yes` | Probemeldung an `notify.url` (DU4.1) |
| `$cfmUpgrade ver=<x.y.z> host=<n>\|ring=<r>\|all=yes [at="YYYY-MM-DD HH:MM"]` | RouterOS-Update oder -Downgrade, sofort oder im Wartungsfenster |
| `$cfmUpgrade ver=<x.y.z> host=…\|ring=…\|all=yes check=yes` | Probe ohne Download und Auftrag: Bedarf, freier Platz, fehlende Pakete |
| `$cfmUpgrade ver=<x.y.z> host=…\|ring=… via=internet\|via=mirror mirror=<IP>` | eingebautes Update des Geräts, auch bei 16 MB Flash (DV1.5, Spiegel: `tools/upgrade-mirror.py`) |
| `$cfmUpgrade` · `$cfmUpgrade cancel=yes host=…\|ring=…\|all=yes` | offene Aufträge anzeigen bzw. zurückziehen |
| `$cfmPkgPrune` | Paketversionen ohne Einsatz löschen (läuft automatisch) |
| `$cfmLinks [accept=yes] [export=yes] [color=no]` | Verkabelung prüfen, Netzplan schreiben; Baseline einfrieren bzw. Graphviz/CSV |
| `$cfmLease add name=<n> vlan=<vid> [mac=..] [ip=..] [wifi=yes] [allow=..] [acme=yes] [release=no]` / `del name=<n>` / `list [vlan=<vid>]` | feste Lease in `work/leases.rsc` eintragen bzw. entfernen, prüfen, Release (8.22) |
| `$cfmNetbox [ver=<N>]` | Soll-Daten als JSON nach `state/netbox.json` und `state/<name>/netbox.json` für den NetBox-Abgleich (8.21); Standard letztes Release, `ver=0` = `work/` |
| `$cfmFind [text] [host=<n>] [port=<p>] [ap=<ap>] [ssid=<s>] [vlan=<vid>] [signal=<dBm>]` | Gerät suchen: live über alle Geräte, Endpunkt-Port bzw. AP mit Band, SSID und Signal (8.11, DU1.4) |
| `$cfmChannels` | Kanäle der APs (und des mitfunkenden CAPsMAN) live vom CAPsMAN, Sendeleistung am Anschluss + Antennengewinn = EIRP (Spalte `dBm`), Warnung bei gleichem Kanal an einem Switch |
| `$cfmSniff host=<router> mac=<MAC,…>\|lease=<Name,…> [duration=2h] [max=20] [iface=…] [mirror=<Port>]` | Mitschnitt nur dieser Geräte auf einem Gerät mit Rolle `router`/`manager` (DU2.3); nach `dauer` holt der Manager-Tick die Datei nach `sniff/` (abholen per scp, auswerten mit `tools/pcap-targets.py`); `stop=yes` beendet vorzeitig, ohne Argumente Übersicht. Sieht nur Verkehr über die CPU (geroutet oder eigene Radios); vom Switch-Chip gebrückten Verkehr holt `mirror=<Port>` dazu (Port zur CPU spiegeln, DU2.3.1, auf Hardware ungetestet; Last auf der CPU, am Ende zurückgebaut) |
| `$cfmWifiScan [host=<ap>] [band=2\|5\|6] [duration=10s] [data=yes] [all=yes]` | Kanal-Scan aller APs (und des mitfunkenden CAPsMAN) nacheinander über den CAPsMAN (Clients wechseln kurz), Pin-Vorschlag für 2,4 GHz (Kostenmodell 8.7, mit den anderen Funknetzen aus `others` und einem Kanalvorschlag für neue Zigbee-/Thread-Netze), für 5/6 GHz Kanal und Breite je AP als Plan „wide“ und „robust“ (DW3.9, DW3.9.2: Leistung als EIRP, Start beim laufenden Plan, Vorschlag auch bei freiem Spektrum, APs ohne Radio im Band übersprungen; `all=yes`: alle EU-Kanäle statt des Pools); `host=` ersetzt nur diesen AP in der letzten Messung; Leitfaden 8.19 |
| `$cfmRegister name= serial= ip= [role=] [ring=] [pw=]` | Gerät für das Onboarding registrieren |
| `$cfmOnboard sw= port= [name=]` · `$cfmOnboardStatus` · `$cfmOnboardAbort` | automatisches Onboarding |
| `$cfmOnboard manual=yes [name=] [sw= port=]` | Onboarding hinter einem nicht verwalteten Switch, Port schaltet der Admin (DO1.7) |
| `$cfmPending` · `$cfmApprove serial= name= ip= [role=] [ring=] [pw=]` | unbekannte Geräte |
| `$cfmBootstrap [name=<n>]` | Bootstrap-Datei für die manuelle Aufnahme; `name=`: gerätespezifisch für ein Gerät aus dem Inventar (`cfm/onb/<n>-bootstrap.rsc`, alle Ports, 7.3) |
| `$cfmEnroll name= ip= [role=] [ring=] [rekey=yes] [noapply=yes]` | Gerät aufnehmen (manuell); `noapply=yes`: ohne ersten Apply, Scheduler aus (7.3) |
| `$cfmTrust [host=<n>]` | Manager-Schlüssel an Geräte verteilen (mit `sshHostKeys` `pin` auch als known-hosts) |
| `$cfmHostKeySave [host=<manager>]` | private Host-Keys der Manager im Vault sichern (DS1.5.1) |
| `$cfmHostKeyRestore [name=<manager>]` | Host-Key eines Managers aus dem Vault einspielen (Ersatzgerät, DS1.5.1) |
| `$cfmPromoteManager` | auf dem Backup: zum Primary befördern, schaltet die SFTP-User der Geräte frei (DS2.5) |

---

## 14. Dateien und Objekte

**Auf dem Manager** (`cfm/`, auf Geräten mit `flash/` – RouterOS meldet es je nach Version als Verzeichnis oder als
Disk – `flash/cfm/`; den Seed dann mit `tools/upload-seed.sh … --base flash/cfm` hochladen).

| Pfad | Inhalt |
|---|---|
| `work/` | Arbeitsstand (Daten, Rollen, Hostfiles, Bibliothek, `web/` mit dem Code für das Lesezeichen „cfm“, DT3.2) |
| `archive/v<N>/` | freigegebene Versionen mit `index.dat` (Dateien + SHA-512) |
| `live/m/<serial>.mf` | signierte Manifeste je Gerät |
| `live/c/<serial>.pem` | Zertifikat mit Kette je Gerät (öffentlich, DS3.6; der Hash steht im Manifest) |
| `plan/` | Schnappschuss von `work/` für den Probelauf, mit Plan-Manifesten `plan/m/` |
| `pkg/<ver>/` | RouterOS-Pakete für `$cfmUpgrade` (oder unter `pkgPath`) |
| `meta/` | `inventory.rsc`, `rings.dat`, `vault.dat`, `keys/`, `onboard.dat`, `pending.dat`, `upgrade.dat`, `links.dat` (Baseline), `netcheck.dat`, `notify.dat` (offene Meldungen, DU4.1), `hook.dat` (Stand der Git-Sicherung), `sniff.dat` (laufende Mitschnitte, DU2.3), nach einem Push an einen CAPsMAN `follow.dat` (Nachfassen, Scheduler `cfm-mgr-follow`); auf dem Backup-Manager `notify-b.dat`, `upgrade-mirror.dat` (gespiegelte Update-Aufträge, TODO 7) und nach der Beförderung `PROMOTED` |
| `onb/` | Arbeitsdateien des Onboardings (`probe.rsc`, `probe.txt`, `go.rsc`, `<name>-bootstrap.rsc`) |
| `cfm-bootstrap.rsc` | Bootstrap-Datei für neue Geräte (`$cfmBootstrap`) |
| `state/<name>/` | `status.dat`, `export.rsc`, `audit.txt`, `plan.txt` je Gerät, offener CSR `tls.csr` (DS3.6); `<name>` klein (DM1.3.1) |
| `state/topology.md` | Netzplan (Mermaid + Tabelle), auf Anforderung `topology.dot` und `topology.csv` |
| `state/wifiscan.json` | letzte Messung von `$cfmWifiScan` (ein Band; nur mit gemessenen Netzen) |
| `state/netbox.json`, `state/<name>/netbox.json` | ausgewertete Site-Daten für den NetBox-Abgleich (`$cfmNetbox`, 8.21), nur auf Anforderung |
| `sniff/` | abgeholte Mitschnitte von `$cfmSniff` (`<name>-<Zeit>.pcap`, DU2.3) |
| `vault/<name>-vault.bak` | verschlüsseltes Manager-Backup |

`.dat` statt `.json`, weil RouterOS lesenden SFTP-Nutzern `.json`- und `.backup`-Dateien verweigert.

**Objekte auf dem Manager** (Rolle `manager`/`manager-backup`): Skript `cfm-mgr` (Lader) und je Modul
`cfm-mgr-<modul>` (DM1.1, DM1.4), Scheduler `cfm-mgr-boot` (lädt die Befehle 10 s nach dem Start, DM2.1.1),
`cfm-mgr-tick` und `cfm-mgr-onb-tick`, zeitweise `cfm-mgr-follow`; Gruppe `cfm-dev` und je Gerät der SFTP-User
`cfmd-<name>` (auf dem Backup gesperrt, DS2.5), dort zusätzlich die Adressliste `cfm-bkssh` (DS2.5.1). Auf dem
Primary je nach `global.rsc`: `tls` → Gruppe und User `cfm-cert`, Skript `cfm-cert-pull` (DS3.6); `netbox` → Gruppe
und User `cfm-netbox`, Skript `cfm-netbox-run` (DT2.3); `lease` → Gruppe und User `cfm-lease`, Skript `cfm-lease`
(DN1.3). Auf dem Primary das Skript `cfm-fleet` mit dem Flottenzustand als JSON (nie ausgeführt; Home Assistant liest
es mit dem API-User aus `capsmanApi`, DU4.5).

**Auf jedem Gerät:** User `cfm` (Manager-Schlüssel), Skripte `cfm-agent` und `cfm-conf`, Scheduler
`cfm-agent` (Takt) und `cfm-agent-boot` (20 s nach jedem Neustart), Geräteschlüssel als `/ppp secret` `cfm:key`, Dateien `cfm/state.json`, `cfm/out/`,
`cfm/dl/` (auf Manager und CAPsMAN mit `web/` für das Lesezeichen „cfm“, DT3.2; auf Routern `web/cfm-dns.js`), `cfm/pre.backup`, mit `hosts/<name>.post.rsc` `cfm/post.json` (deren cfm-Objekte, für
den Probelauf), beim Probelauf `cfm/pl/` und `cfm/out/plan.txt` – auf Geräten mit `flash/` (Verzeichnis oder Disk,
z.B. hEX, CRS328) liegen `state.json`, `post.json`, `pre.backup`, Schalterstände und der TLS-Schlüssel unter
`flash/cfm/` (übersteht einen Neustart), Manifeste, `dl/`, `pl/` und `out/` unter `cfm/` im RAM (jeder Lauf schreibt
sie neu; schont den Flash, TODO 129). `state.json` schreibt der Agent nur, wenn sich etwas geändert hat. Vor der
Sicherung prüft er den Platz auf dem Flash (alte Sicherung + 256 KB, ohne sie 1,25 MB); reicht er nicht, wendet er
nicht an (`cfm-APL078`). Ein Agent 0.9.1 legte alles unter `flash/cfm/`, der erste Lauf ab 0.9.2
räumt das Kurzlebige dort weg (`cfm-APL077`); Firewall-Blöcke
`cfm:fwb…` (Nicht-Router) und `cfm:fw6…` (IPv6); Interface-Liste `DISC` (Nachbarsuche); Bonds
`cfm:bond:<name>` (Peer-Bond eines MLAG-Paars `peer-<Paar>`); mit isolierten VLANs die Interface-Liste
`cfm-iso` und der Bridge-Filter-Block `cfm:iso…`; mit `syslog` die Log-Aktion `cfmremote` samt Regeln, mit
`wifiDebug` die Aktion `cfmwdebug` (RAM-Puffer, DU3.5); mit `capsmanApi` (CAPsMAN, Manager, `portSwitch`) Gruppe
`cfm-api` und der Lese-User; mit `portSwitch` die Skripte `cfm-port-<name>-normal/-alt/-toggle` und der Zustand in
`cfm/port-<name>.txt` (DP1.4); während eines Applys der Scheduler
`cfm-watchdog`, nach einem übersprungenen Lauf `cfm-agent-retry`, während eines Onboardings auf dem
Switch `cfm-onboard-revert`, bei einem geplanten RouterOS-Update `cfm-upgrade` und die Pakete im
Wurzelverzeichnis, beim eingebauten Update über einen Spiegel der DNS-Eintrag `cfm-sys:upgrade-mirror`. Auf APs
mit weiteren Fallback-SSIDs oder isolierten VLANs das Skript `cfm-fallback` samt Scheduler, mit Fallback-SSIDs die
lokalen virtuellen APs `fb-<schlüssel>-<Radio>` (DW1.12), nach dem Abschalten von `slaves-static` kurz der Scheduler `cfm-apfollow`.
Auf dem CAPsMAN feste WLAN-Interfaces je Radio der APs (`<Identity>-<Band>g` samt virtuellen APs,
Provisioning `create-enabled`, DW4.2; sie bleiben nach dem Abbau eines AP stehen), mit schaltbaren SSIDs
(DW4.1) Skripte `cfm-ssid-<key>-on/-off` und `cfm-ssid-check`
samt Scheduler, Zustand in `cfm/ssid-<key>.txt`; mit eigenen Radios (`capsmanRadios`, DW1.7) der Merker
`cfm/wifi-local.txt`; immer die Skripte `cfm-reprov` und `cfm-reprov-all` (DW4.3, DW4.3.1). Mit `snmp` (TODO 54) die Community `cfm:snmp:<user>`. Auf Routern mit `dns.rsc` (DN3.1) die
Adlisten, der Forwarder `cfm-upstream`, `FWD`-Einträge `cfm:dnsallow:`/`cfm:dnsfwd:`, die Log-Aktion
`cfmdns` samt Regeln; mit `self` (DN3.2) Gruppe `cfm-dns`, User `dns`, Skript und Scheduler `cfm-dnsreq`
sowie die Freischaltungen `dnsui:tmp:<Ablauf> <IP>` und `dnsui:perm <IP> <Datum>` (Letztere fasst cfm nicht an);
mit `wireguard.rsc` `sites` das Skript `cfm-wgsite` samt Scheduler (DR4.3), mit `self.ddns` Typ `dyndns2` das Skript
`cfm-ddns` samt Scheduler (DR4.4). Nach einem Audit liegt der Bericht in `cfm/out/audit.txt`.

---

## 15. Fehlersuche

| Symptom | Ursache | Abhilfe |
|---|---|---|
| Gerät meldet „kein Manager erreichbar“ | Route/Gateway im MGMT-Netz, Firewall, Manager-Dienste nur aus MGMT | Ping zum Manager vom Gerät, `managers` prüfen. Der Agent hat da schon 2 min lang wiederholt (8/16/32/64 s, Log `cfm-APL023 Manifest nicht abrufbar - neuer Versuch …`, DM3.2); kurze Aussetzer, etwa während ein Backup-Manager spiegelt, fängt das ab |
| „Manifest-MAC ungueltig“ | Geräteschlüssel passt nicht mehr (Reset, Restore); direkt nach `$cfmRekey` kurzzeitig normal | `$cfmEnroll name=<n> ip=<ip> rekey=yes` |
| „Release abgebrochen (Prüfung)“ | inhaltlicher Fehler in `work/` | Meldung lesen und beheben; bewusst: `force=yes` |
| `cfm-mgr: aus work/lib/ (weicht vom installierten Stand ab): …` | nach einem Framework-Upload: neuer Manager-Code in `work/`, noch nicht releast (DM1.4) | normal; mit dem nächsten Release sind beide gleich. Bleibt die Zeile nach dem Apply auf dem Manager, wurde `work/lib/` danach geändert |
| `cfm-mgr: Rollback von vN auf diesem Manager - es gilt der installierte Code` bzw. Warnung beim Release | der letzte Apply auf dem Manager selbst scheiterte oder der Watchdog rollte zurück (DM1.4) | Ursache im Log des Managers suchen (`cfm: Apply vN fehlgeschlagen` bzw. `Watchdog`), beheben, releasen – das Flag geht weg, sobald eine neuere Version durchläuft (oder `$cfmPush host=<manager> force=yes`) |
| cfm-Editor „WLAN-Schild“: „Vault: cfm:psk.<key> fehlt“, Druck gesperrt | Passphrase nicht im Vault dieses Managers | `$cfmSecret key=psk.<key> value=…` (bzw. `ppsk.<key>.<name>`), Schild neu öffnen |
| cfm-Editor: „Anmeldung abgelaufen – bitte neu anmelden“ über der Ansicht, oder rot „Nicht angemeldet“ | Die im Browser gemerkten Zugangsdaten gelten nicht mehr: Passwort geändert, User gesperrt oder Tippfehler in der Anmeldung eines anderen cfm-Lesezeichens (ersetzt die gemerkten Daten) | neu anmelden; ungespeicherte Änderungen bleiben, der Aufruf läuft danach weiter (TODO 116) |
| Log `cfm-XSK002 authorized_keys.<user>: Key N nicht angelegt …`, danach „vorhandene Keys bleiben stehen“ | Zeile ist kein Key, den RouterOS annimmt (nur rsa, ed25519, ed25519-sk) | Zeile korrigieren, releasen; bis dahin entfernt cfm für diesen User keine Keys |
| Warnung „Paket wifi-qcom-ac“ (Log des AP bzw. `$cfmCheck`) | AP mit altem Treiber übernimmt das VLAN einer SSID nicht vom CAPsMAN (TODO 23) | Gerät nicht als `ap` unter cfm betreiben |
| Secret-Push: „Identitätsprüfung fehlgeschlagen“ (Log: „Identitaetspruefung …“) | Geräteschlüssel passt nicht, oder ein anderes Gerät antwortet unter der IP | Gerät prüfen; nach einem Reset `$cfmEnroll … rekey=yes` |
| Graylog: Input „Not running“, auf UDP 514 lauscht nichts (`ss -ulnp`) | Graylog 7 legt Inputs im Einrichtungsmodus an | Inputs → „Setup Input“ durchklicken, „Start Input“ (8.15) |
| LibreNMS → Graylog: „HTTP 403 Not authorized“ bei der Suche | Rolle `Reader` darf in Graylog 7 nicht suchen | Rolle mit `searches:*` per API anlegen und zuweisen, Stream als Viewer teilen (8.15) |
| Release: ein Gerät `bad vN failed …: entry already exists`, danach Neustart | Objekt von Hand angelegt (z.B. Test), das der Release nun per `$cfmEnsure` anlegt; der Agent rollt mit `pre.backup` zurück, das startet das Gerät neu | Handobjekt löschen, `$cfmPush host=<name> force=yes`. Künftig Handobjekte vor dem Release entfernen |
| cfm-DNS: Anmeldung als `dns` scheitert | User noch aus (Passwort nicht verteilt), Client nicht in `self.zones`, oder `http://` des Gateways nicht erreichbar | `$cfmSecretPush host=<router>` (sonst erst im nächsten Tick); `/user/print where name=dns`; `/ip/service/print` (`www`, `available-from`) |
| Freischaltung im Lesezeichen ok, Seite bleibt gesperrt | Browser nutzt „DNS über HTTPS“ oder einen anderen DNS-Server; Cache des Clients; anderer Router hält die VIP | DoH im Browser aus; `ipconfig /flushdns` bzw. Browser neu; `/ip/dns/static/print where comment~"dnsui"` auf dem Master |
| Jeder Apply warnt „dauerhafte Freischaltungen … nach dns.rsc allow uebernehmen“ | `dnsui:perm`-Einträge aus dem Lesezeichen | Domain in `dns.rsc` `allow`, releasen, Eintrag im Lesezeichen löschen – oder nur löschen |
| Probelauf: „keine Antwort“ | Agent war gerade beschäftigt | später erneut |
| Update: `Fenster verpasst` / `fehlgeschlagen` | Pakete zu spät da bzw. Installation gescheitert | `$cfmUpgrade` zeigt den Stand, Log am Gerät, neuen Auftrag erteilen |
| Eigener Dienst am Gerät nicht erreichbar, Log `cfm-drop` | minimale Firewall | Regel in der Chain `local-input` oder Netz in `mgmtExtra` |
| Log voller `cfm-drop input: in:vlan<VID> … 0.0.0.0:5678->255.255.255.255:5678` | MNDP über einen Bridge-Port ohne Adresse hinter einem Access-Port, z.B. die Karten einer VM (DP1.2); das Gerät hat den Framework-Stand vor DR2.5 | Framework-Update mit Release: der input-Block verwirft es dann still (DR2.5) |
| Log voller `cfm-drop input: in:vlan<VID>` mit Broadcasts aus einem Client-VLAN | das Gerät hat dort eine eigene Adresse (z.B. Ausgang eines NAT-Käfigs per `post.rsc`) und bekommt jeden Broadcast zugestellt | in der `post.rsc` `{"chain"="local-input";"action"="drop";"in-interface"="vlan<VID>"}` (still, nach den Freigaben, DR2.5) |
| Agent meldet „kein Manager erreichbar - der Agent laeuft als …“ (bzw. nur „kein Manager erreichbar“ und SFTP „authentication failure“) nach Start von Hand | `/system script run cfm-agent` aus einer Admin-Sitzung: der Download nimmt den Schlüssel des aufrufenden Users, nur `cfm` hat ihn | `$cfmPush host=<n>` am Manager (läuft als `cfm`) |
| Zwei Default-Routen (ECMP), eine ohne cfm-Tag | Bootstrap-Route eines vor dem Fix (TODO 34) aufgenommenen Geräts neben einer Route mit `gw=` aus dem Hostfile | die Route ohne Tag löschen |
| `$cfmLinks`: Link `einseitig` | die Gegenstelle meldet (noch) keine Nachbarn | nächsten Agent-Lauf abwarten oder `$cfmPush host=<n>` |
| Log `cfm-NET014 Netz: fehlt …` | Kabel gezogen, umgesteckt oder Gerät aus | Verkabelung prüfen; gewollte Änderung: `$cfmLinks accept=yes` |
| `$cfmFind <text>` meldet `… IN: :return [<text>/find where !dynamic]` | auf dem Manager ist noch der gleichnamige alte Helfer geladen (Gerätebibliothek vor DU1.4, z.B. nach einem Apply der alten Version auf dem Manager) | `/system script run cfm-mgr`, dann erneut; dauerhaft, sobald der Manager selbst die neue Version hat |
| `$cfmFind`: Gerät „nicht erreichbar“ bzw. „keine Daten“ | Gerät aus, kein Ping im MGMT-Netz oder ssh-exec als `cfm` scheitert | `$cfmStatus`; die übrigen Geräte werden trotzdem ausgewertet, MACs hinter dem stummen Gerät stehen dann „über Uplink“ |
| `$cfmFind`: Gerät steht unter „nur ARP/Lease“ | keine Bridge hat die MAC gerade gelernt (Gerät still, Eintrag nach einigen Minuten verfallen) | Gerät ansprechen (Ping), erneut suchen |
| cfm-Monitor, Reiter Suche: „Fehler … 401/403“ oder kein Ergebnis | User ohne Gruppe `full` (die Suche startet `$cfmFind` per `:execute`) bzw. WebFig nicht die des Managers | mit einem User der Gruppe `full` in WebFig des Managers anmelden |
| cfm-Monitor, Reiter Suche: „Dieser Manager hat die Suche noch nicht“ | die Manager-Module auf dem Manager sind älter als DU1.4 (Framework hochgeladen, aber der Ring des Managers hat die neue Version noch nicht angewendet) | Framework-Update zu Ende bringen: `$cfmRelease`, Ringe befördern, bis der Manager selbst sie anwendet |
| PPSK-Client: „falsches Passwort“ (Log `key handshake timeout (wrong pass)`) kurz nach dem Release | neuer Eintrag trägt noch den Zufallswert, der angeforderte Secret-Push kommt mit dem nächsten Manager-Tick | warten oder `$cfmSecretPush`; fehlt `ppsk.<ssid>.<name>` im Vault, meldet es `$cfmCheck` |
| PPSK-Client landet nicht im richtigen VLAN | VLAN fehlt auf dem AP-Uplink (`trunk-ap`) oder AP ohne wifi-qcom | Warnung von `$cfmCheck` beachten, Profil erweitern |
| „Hash stimmt nicht“ / „Download fehlgeschlagen“ | unvollständiges Archiv (z.B. auf dem Backup) | Primary prüfen, neu releasen |
| Ergebnis `failed <datei>: …`, Version `bad` | Fehler in Daten/Template, Gerät hat zurückgerollt | Meldung lesen, beheben, releasen |
| `rollback-watchdog` | Gerät hat nach dem Apply den Manager verloren | Ports/VLANs im Hostfile prüfen |
| `expected end of command` / `syntax error` | RouterOS-Syntaxfalle (Kapitel 11) | Template korrigieren, im Labor testen |
| Secrets-Version (SV) bleibt alt | Gerät per SSH nicht erreichbar oder Objekt fehlt noch | `$cfmSecretPush host=<n>`, Ausgabe prüfen |
| Kein Winbox/SSH mehr vom Admin-PC | Dienste nur aus `mgmtAccess`/`mgmtExtra` | Admin-PC in `mgmtExtra`, releasen |
| Anmeldung als `admin` geht nicht mehr | gewollt: `adminUser="disable"`, ein eigener Benutzer ist aktiv | mit dem eigenen Benutzer anmelden; Ausnahme per `adminUser="keep"` im Hostfile |
| Apply: „can not change dynamic“ | eine eigene Suche per `find` ohne `!dynamic` trifft einen dynamischen Eintrag (z.B. vom Switch-Chip angelegte Bridge-VLANs) | `$cfmEnsure`/`$cfmIds` verwenden oder `!dynamic` in die Suche aufnehmen |
| Log `cfm-APL001 WLAN im lokalen Fallback`, in `$cfmStatus` `WLAN lokal` | AP erreicht den CAPsMAN nicht (CAPsMAN aus, MGMT-Verbindung, Zertifikat) – nur die `master`-SSID und SSIDs mit `fallback` laufen weiter | am CAPsMAN `/interface/wifi/capsman/print`, am AP `/interface/wifi/cap/print` (`current-caps-man-identity`) und das Log (`caps`) |
| SSID mit `fallback` fehlt im Fallback | Skript `cfm-fallback` läuft nicht oder die lokalen virtuellen APs fehlen (DW1.12) | am AP `/system/scheduler/print where name=cfm-fallback`, `/interface/wifi/print where comment~"cfm:wfb"` (im Fallback ohne `X`), Log `cfm-XFB002 kein CAPsMAN seit`. **Fallback-Test:** am AP einen Bridge-Filter auf die MAC des CAPsMAN setzen (DW1.6) oder am CAPsMAN `/interface/wifi/capsman/set enabled=no` (trifft alle APs), nach ~30 s Client an der SSID anmelden, danach zurücknehmen. Diagnose nur mit Einzelfeldern ins Log, nie `[:tostr [/interface/wifi/get …]]` (enthält die Passphrase) |
| Log `cfm-WIF043 statischer virtueller AP … entfernt - Rest aus slaves-static` | einmaliges Aufräumen nach dem Abschalten von `slaves-static` (DW1.12, TODO 85) | normal; ein von Hand angelegter virtueller AP bleibt nur mit einem Kommentar, der mit `cfm` beginnt |
| Log `cfm-APL044 RouterBOARD-Firmware … geflasht … Neustart zum Aktivieren` | gewollt: neue Firmware wird nach einem RouterOS-Update erst mit einem weiteren Neustart aktiv | nichts zu tun, der Agent startet einmal neu |
| Log `cfm-APL042 RouterBOARD-Firmware … nach dem Neustart nicht aktiv`, in `$cfmStatus` `fw X!` | Flashen hat nicht gewirkt; der Agent startet dafür nur einmal neu | auf dem Gerät `/system/routerboard/print` prüfen, `/system/routerboard/upgrade`, dann `/system/reboot` |
| `upload-seed.sh`: „ABBRUCH: … enthält echte Seriennummern“ | `--seed-inventory` auf einen Manager mit aufgenommenen Geräten | ohne `--seed-inventory` hochladen; nur mit `--force`, wenn das Inventar wirklich ersetzt werden soll |
| `$cfmStatus` `BPDU!` und „Warnung: <gerät>: <port> von BPDU-Guard gesperrt“, Meldung `bpdu`; Bridge-Port inaktiv, Log „BPDU guard changed port role to disabled“ | Edge-Port (`access`) bekommt BPDUs, z.B. von der Bridge eines Virtualisierungshosts oder einem Switch | Profil `vport:<vid>` (bzw. `trunk` für einen Switch) verwenden, Port einmal `disabled=yes` und wieder `no` setzen. Der Agent meldet die Sperre bei jedem Lauf (`bpdu` im Status, TODO 100), bis der Port wieder frei ist |
| `$cfmPush`: „kein Push (nicht aufgenommen): …“, `$cfmStatus`: `nicht aufgenommen` | Inventar-Eintrag ohne Geräteschlüssel (Platzhalter oder per `$cfmRegister` vorgemerkt) | gewollt; Gerät aufnehmen (Kapitel 7) oder Eintrag aus `meta/inventory.rsc` löschen |
| `$cfmUpgrade`: „zu wenig Platz für die Pakete … kein Auftrag“, Agent: „Platz fehlt“ | Pakete + 1 MB Reserve passen nicht in den freien Speicher (16-MB-Geräte) | aufräumen (`/file`), dann neuer Auftrag; sonst das eingebaute Update mit Internet am Gerät (TODO 38) |
| `$cfmUpgrade`: „Pakete fehlen oder sind ungültig“ | Manager ohne Internet oder Paket ohne NPK-Kennung (z.B. Fehlerseite) | die genannten Dateien von download.mikrotik.com nach `<pkgPath>/<ver>/` legen; vorab `check=yes` |
| Onboarding `manual=yes` beendet, Gerät hängt weiter im Onboarding-VLAN | gewollt: cfm fasst den Port bei `manual=yes` nicht an | Port am Switch von Hand auf sein Profil zurückstellen (Log-Hinweis) |
| `$cfmRelease`: „lib/<rolle>.<feature>.rsc fehlt, … nutzt das Feature (DG4.6)“ | Feature erst nach dem letzten Framework-Upload eingeschaltet (z.B. im cfm-Editor); `upload-seed.sh` lädt nur Module hoch, die die Site nutzt | `tools/upload-seed.sh <user>@<manager> --overlay site` erneut aufrufen, dann releasen |
| `upload-seed.sh`: „keine SFTP-Anmeldung per SSH-Key“ (früher nur „Connection closed“) | das Skript nutzt Batch-SFTP, das kein Passwort abfragt | Public Key für den User auf dem Gerät hinterlegen, `ssh-agent` laden oder `SFTP_OPTS="-i <key>"` setzen |
| SSH-Anmeldung per Passwort wird abgelehnt, Winbox geht | der User hat einen SSH-Key (z.B. aus `authorized_keys.<user>`), RouterOS erlaubt dann per SSH nur noch den Key | mit dem Key anmelden; Key-Datei prüfen (Kapitel 4, `authorized_keys.<user>`) |
| `upload-seed.sh`: „Seed unvollständig hochgeladen“ | einzelne Dateien auch nach drei Versuchen nicht übertragen | erneut aufrufen; Verbindung und freien Platz am Manager prüfen |
| Über WireGuard kein SSH/Winbox | Peer fehlt in `wireguard.rsc` oder ist noch nicht ausgerollt; Client-`allowed-ips` ohne das WireGuard-Subnetz | `$cfmCheck`, am Router `/interface/wireguard/peers/print`, Client-Konfiguration prüfen |
| Webfig o.ä. bleibt aus, obwohl in `services` eingetragen | falscher Dienstname (`http` statt `www`) | RouterOS-Namen verwenden (Kapitel 4, `services`) |
| Onboarding bleibt in `wait` | Gerät nicht erreichbar: Kabel, Router an `ether1`, falsches Aufkleber-Passwort | `$cfmOnboardStatus`, Log am Manager, Registrierung prüfen |
| Onboarding: „Seriennummer passt nicht“ | anderes Gerät am Port | Registrierung oder Gerät prüfen |
| Onboarding in `devmode`, oder `$cfmEnroll`: „Agent-Installation fehlgeschlagen: not allowed by device-mode“ | Gerät im device-mode `home` (Standard vieler neuer Geräte), `fetch` und Scheduler gesperrt | am Gerät `/system/device-mode/update mode=advanced`, binnen 5 min Mode-/Reset-Taster kurz drücken oder Strom aus und an; das Onboarding macht dann selbst weiter, sonst `$cfmEnroll` wiederholen (7.1) |
| Onboarding: „RouterOS … älter als …“ | kein Update möglich (Internet über den Router?) | Router-Rolle/`policy` `onboard`, notfalls von Hand updaten |
| Log `cfm-APL009 Apply wartete N s auf einen Manager-Befehl` (Manager) | gewollt: ein Manager-Befehl (`$cfmCheck`, `$cfmShow` …) importierte gerade Daten, der Apply wartet darauf (`cfmMgrData`, höchstens 120 s) | nichts zu tun; bei „120 s gewartet“ den Befehl prüfen, der so lange lief |
| Apply: „MLAG (mlag.rsc) braucht RouterOS 7.22 oder neuer“ | Knoten eines MLAG-Paars mit älterem RouterOS | Knoten aktualisieren, bis dahin das Paar aus `mlag.rsc` nehmen |
| Log `cfm-SYS007 Port … ist Slave von …: Profil … gilt nicht` | Port steht unter `ports`, gehört aber zu einem Bond | Eintrag aus `ports` nehmen, das Profil gilt am Bond |
| Isolierte Clients erreichen das Gateway nicht | Manifest ohne Router-MAC (Log am Gerät „keine Router-MACs im Manifest“, am Manager „keine MAC von Router … im Status“), etwa nach einem Router-Tausch | `$cfmCollect`, dann Release (die MAC kommt aus dem Status des Routers) |
| Log `cfm-XIS001 isolateAllow <name> (VLAN …): keine MAC in leases.rsc` | Ausnahme ohne Lease mit MAC | Lease in `leases.rsc` anlegen oder die MAC direkt angeben |
| IoT-Gerät nach dem Umzug in ein neues WLAN alle ~5 min „connection lost“, Sekunden später wieder da | beobachtet bei ESP-Firmware (ESPurna, Tasmota) mit dem alten WLAN als zweitem Netz: das Gerät sucht regelmäßig das bessere bzw. fällt ins alte zurück | altes WLAN im Gerät löschen, sobald es unter der neuen Adresse antwortet |
| Gerät hat neue WLAN-Daten gespeichert, bleibt aber im alten Netz | manche Funkmodule (z.B. HF-LPB100 in milight-Bridges) übernehmen sie erst nach einem Neustart | Gerät neu starten (Strom oder `AT+Z` über UDP 48899) |

Hilfreich auf dem Gerät: `/log print where message~"cfm"` und `:put [/file get cfm/state.json contents]`.
Auf dem Manager: `$cfmStatus`, `$cfmOnboardStatus` und `/log print where message~"cfm"`.
