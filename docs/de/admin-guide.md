# cfm – Admin-Guide

*[English](../en/admin-guide.md)*

Dieser Guide richtet sich an alle, die ein Netz aus etwa 5 bis 20 MikroTik-Geräten mit RouterOS 7 zentral verwalten
wollen. Er erklärt, wie cfm arbeitet, wie du es einrichtest und wie der Alltag damit aussieht.

**So liest du ihn am besten:**

* **Schnell anfangen:** [QUICKSTART.md](QUICKSTART.md) führt vom leeren Gerät zum ersten Release. Danach hier Kapitel 2
  und 8.
* **RouterOS ist dir vertraut, cfm ist neu:** Kapitel 1 bis 3, dann 6 und 7. Kapitel 4 ist zum Nachschlagen.
* **RouterOS oder VLANs sind dir noch fremd:** Kapitel [19 Grundlagen](#19-grundlagen) erklärt die Begriffe, auf denen
  alles aufbaut: VLANs, Zonen und NAT, VRRP, Link-Bündel, WLAN-Kanäle, Roaming. Der Text verweist an den passenden
  Stellen dorthin. Wer das kennt, überspringt es.

Warum etwas so gebaut ist, steht in [DECISIONS.md](DECISIONS.md). Die Kürzel wie DG4.7 verweisen dorthin, du brauchst
sie nicht zum Arbeiten. Eigenheiten von RouterOS sammelt [ROUTEROS-QUIRKS.md](ROUTEROS-QUIRKS.md), offene Punkte
[TODO.md](TODO.md).

> **Teststand:** Alle Tests laufen im CHR-Labor mit RouterOS 7.25.2 und 7.25.3, Funk ausgenommen. Auf Hardware läuft cfm an zwei
> Standorten mit zusammen 14 Geräten. Was dort geprüft ist und was noch offen ist, steht in
> [TEST-STATUS.md](TEST-STATUS.md). Fang mit jedem neuen Gerätetyp klein an: ein Testgerät, Ring 0.

**Inhalt**

| | |
|---|---|
| **Verstehen** | [1 Was cfm macht](#1-was-cfm-macht) · [2 Konzepte](#2-konzepte) · [3 Planung](#3-planung) |
| **Nachschlagen: Daten** | [4 Datenmodell](#4-datenmodell) · [5 Rollen](#5-rollen) |
| **Einrichten** | [6 Inbetriebnahme](#6-inbetriebnahme) · [7 Geräte aufnehmen](#7-geräte-aufnehmen) |
| **Betreiben** | [8 Tägliche Arbeit](#8-tägliche-arbeit) · [9 WLAN planen und betreiben](#9-wlan-planen-und-betreiben) · [10 Netzdienste und Fernzugang](#10-netzdienste-und-fernzugang) · [11 Anbindungen](#11-anbindungen) |
| **Wenn etwas klemmt** | [12 Sicherheitsnetze und Notfälle](#12-sicherheitsnetze-und-notfälle) · [18 Fehlersuche](#18-fehlersuche) |
| **Hintergrund** | [13 Sicherheit](#13-sicherheit) · [14 Eigene Templates](#14-eigene-templates) · [15 Testlabor](#15-testlabor) · [19 Grundlagen](#19-grundlagen) |
| **Nachschlagen: Technik** | [16 Befehlsreferenz](#16-befehlsreferenz) · [17 Dateien und Objekte](#17-dateien-und-objekte) · [messages.md](messages.md) (alle Meldungen) |

---

## 1. Was cfm macht

Ein MikroTik-Gerät deiner Wahl wird zum **Manager**. Er hält die Soll-Konfiguration des ganzen Netzes: VLANs, Ports,
Firewall-Zonen, WLAN, Benutzer und alles, was nur ein einzelnes Gerät betrifft. Jedes Gerät holt sich seinen Teil selbst
und gleicht sich regelmäßig damit ab. Du änderst eine Datei an einer Stelle, und das Netz zieht nach.

**Was du davon hast**

* **Eine Änderung, alle Geräte.** Ein neues VLAN ist eine Zeile. Löschst du sie, verschwindet das VLAN wieder überall.
* **Vorher sehen, was passiert.** Ein Probelauf zeigt für jedes Gerät, welche Objekte sich ändern würden.
* **Fehler bleiben klein.** Neue Stände gehen erst an wenige Geräte (Ring 0), dann an die übrigen. Jedes Gerät sichert
  sich vorher und kehrt von selbst zurück, wenn es den Manager danach nicht mehr erreicht.
* **Neue Geräte fast ohne Handarbeit.** Einstecken am Zielort genügt, der Manager nimmt sie auf.
* **WLAN aus einem Guss.** Ein Gerät steuert alle APs (CAPsMAN), mit WPA2/WPA3 und schnellem Roaming. Fällt es aus,
  senden die APs die wichtigste SSID allein weiter.
* **Passwörter bleiben auf dem Manager.** Er verteilt sie verschlüsselt per SSH, als Datei liegen sie nie herum.

**Was sonst noch geht**

* RouterOS-Updates für viele Geräte, sofort oder im Wartungsfenster (8.6)
* Verkabelung prüfen und als Netzplan ausgeben (8.7), Geräte im Netz finden (8.8)
* Meldungen, wenn etwas ausfällt, per Webhook an Home Assistant oder andere (8.9)
* DNS mit Sperrlisten und Selbstbedienung für die Nutzer (10.1), WireGuard-Fernzugang (10.4), Kopplung zweier Standorte
  (10.5), IPv6 (10.6)
* Anbindung an Home Assistant, LibreNMS, Graylog, NetBox und Proxmox, Zertifikate einer öffentlichen CA (Kapitel 11)

**Was cfm nicht macht**

* Kein Monitoring mit Messwerten und Verlauf. Es zeigt den aktuellen Zustand und meldet Wechsel. Verläufe liefert
  LibreNMS (11.5), Logs sammelt Graylog (11.6).
* Keine eigene Oberfläche. Du arbeitest im Terminal des Managers oder mit einem Lesezeichen in WebFig: cfm-Editor (8.1),
  cfm-Monitor (9.7) und cfm-DNS (10.1).
* Keine RouterOS-Updates ohne deinen Befehl.
* Es fasst nichts an, was es nicht kennt. Von Hand angelegte Objekte bleiben stehen, bis du etwas anderes sagst (2.3).

---

## 2. Konzepte

### 2.1 Manager, Arbeitsstand und Versionen

Alles, was dein Netz ausmacht, liegt als Dateien auf dem Manager unter `cfm/work/`. Das ist der **Arbeitsstand**.
Solange du dort änderst, passiert auf den Geräten nichts.

Mit `$cfmRelease` wird daraus eine **Version**: Der Manager prüft Syntax und Inhalt, friert den Stand unter
`archive/v<N>/` ein und gibt ihn für die ersten Geräte frei. Was sich dabei ändert, zeigen dir vorher `$cfmDiff`
(Dateien) und `$cfmPlan` (Objekte auf einem Gerät). Alte Versionen bleiben im Archiv, `$cfmRollback` macht eine davon
wieder gültig.

Der Manager ist damit die Quelle der Wahrheit. Das Git-Repo, aus dem du cfm installiert hast, liefert nur den Code und
die Vorlagen. Eine Kopie deiner Daten außerhalb des Managers bekommst du mit `tools/pull-site.sh` (8.1) oder automatisch
in ein Git-Repo (11.10).

### 2.2 Agent auf jedem Gerät

Auf jedem Gerät läuft das Skript `cfm-agent`: 20 Sekunden nach dem Start, alle 15 Minuten und sofort, wenn der Manager
es anstößt. Ein Lauf:

1. **Nachsehen.** Das Gerät holt vom ersten erreichbaren Manager sein *Manifest*, eine Liste mit Version, Rollen und den
   Prüfsummen seiner Dateien. Die Unterschrift darunter prüft es mit seinem eigenen Schlüssel.
2. **Nur bei Bedarf arbeiten.** Hat sich nichts geändert, ist der Lauf hier fertig. Sonst lädt es die geänderten
   Dateien, prüft sie, sichert seine Konfiguration und startet einen Watchdog.
3. **Anwenden.** Es legt an, was fehlt, ändert, was abweicht, und entfernt, was nicht mehr in den Daten steht. Was schon
   stimmt, fasst es nicht an.
4. **Verbindung bestätigen.** Erreicht es danach den Manager, ist die Version gültig. Sonst stellt der Watchdog die
   Sicherung wieder her, und die Version gilt auf diesem Gerät als fehlerhaft (`bad`).
5. **Berichten.** Status und Konfiguration legt es zum Abholen bereit. Der Manager sammelt sie in seinem *Tick* ein,
   standardmäßig alle 10 Minuten.

Einmal am Tag (`reapply`) prüft das Gerät auch ohne neue Version, ob noch alles stimmt. Handänderungen an verwalteten
Objekten nimmt es dabei zurück. Weicht nichts ab, schreibt es auch nichts.

**Wie lange der Rollback dauert:** Der Watchdog feuert nach 5 Minuten (`watchdog`) und versucht dann noch einige
Minuten, den Manager zu erreichen. Im Labor war das Gerät nach rund 10 Minuten zurück. Läuft der Apply beim ersten
Feuern noch, weil das Gerät langsam oder die Konfiguration groß ist, setzt er einmal aus (`cfm-APL074`). Dann sind es
rund 16 Minuten.

### 2.3 Was cfm verwaltet und was nicht

cfm erkennt seine Objekte am Kommentar:

| Kommentar | Bedeutung |
|---|---|
| `cfm:<schlüssel> …` | gehört cfm: wird angelegt, angeglichen und entfernt, wenn es nicht mehr in den Daten steht |
| `cfm-override …` | bleibt bewusst so, wie es auf dem Gerät ist. cfm legt kein Duplikat an |
| `cfm-sys:…` | gehört zum Framework selbst (Agent, Schlüssel) |
| etwas anderes oder nichts | von Hand angelegt: cfm fasst es nie an, zeigt es aber im Audit |

`$cfmAudit host=<gerät>` listet alles auf, was auf einem Gerät von Hand angelegt ist. Du kannst es dort behalten
(`op=mark`) oder entfernen lassen (`op=purge`). Sei mit `op=purge sel=all` vorsichtig: Gerade auf übernommenen Geräten
stehen dort oft feste Leases, Bonds oder Filterregeln, die noch gebraucht werden.

Welche Menüs cfm aufräumt, steht in `cfmMenus` am Anfang von `lib/lib.rsc`. Queue-Typen haben in RouterOS keinen
Kommentar, dort gehören cfm die Typen mit Namen `cfm-…`.

### 2.4 Rollen, Hostfile und Inventar

Was ein Gerät bekommt, entscheiden drei Dinge:

* **Rollen** sagen, was es tut: `base` gilt immer, dazu kommen `switch`, `ap`, `capsman`, `router`, `manager` oder
  `manager-backup`, auch kombiniert (`"router,manager"`). Was jede Rolle einrichtet, steht in Kapitel 5.
* **Das Hostfile** `hosts/<name>.rsc` enthält, was nur dieses Gerät betrifft: Ports, WAN, Router-Nummer. Reicht das
  nicht, kommen eigene Befehle in `hosts/<name>.post.rsc`. Sie laufen nach allen Rollen.
* **Das Inventar** `meta/inventory.rsc` verbindet Name, Seriennummer, Rollen, Ring und Management-Adresse. Änderungen
  dort wirken sofort, ohne Release.

Schreibe Gerätenamen, wie du willst (`hAP-Flur`). In Dateinamen verwendet cfm sie klein: `hosts/hap-flur.rsc`,
`state/hap-flur/`. Befehle nehmen jede Schreibweise.

### 2.5 Ringe

Jedes Gerät gehört zu Ring 0, 1 oder 2. Ein Release geht zuerst an Ring 0. Melden dort alle Geräte Erfolg und ist die
Wartezeit um (`ringSoak`, Standard 30 Minuten und 2 Stunden), rückt die Version in den nächsten Ring auf. Mit
`$cfmPromote` geht es sofort weiter, mit `all=yes` am Release an alle zugleich.

Bewährt hat sich:

* **Ring 0:** je Gerätetyp ein Gerät, dessen Ausfall nicht wehtut, und der Backup-Manager
* **Ring 1:** der Rest
* **Ring 2:** Primary-Manager und Router

### 2.6 Secrets

Passwörter, WLAN-Passphrasen und private Schlüssel liegen im **Vault** des Managers: deaktivierte `/ppp secret` mit
Namen `cfm:<schlüssel>`. Dort erscheinen sie in keinem Export, stecken aber im verschlüsselten Backup. Du setzt sie mit
`$cfmSecret`. Der Manager schreibt sie per SSH direkt in die Konfiguration der Geräte, nachdem das Gerät bewiesen hat,
dass es das richtige ist (Kapitel 13).

### 2.7 Überblick

```text
          ┌───────────────────── cm1 (Primary-Manager) ────────────────┐
 Admin ─▶ │ work/ ─$cfmRelease─▶ archive/vN + Manifeste    Vault       │ ─ssh─▶ Git-Host
          │ meta/ (Inventar, Ringe)   state/<gerät>/ (Status, Export)   │
          └───▲ holt Dateien (SFTP)      │ stößt an, Secrets, Status ───┘
              │                           ▼
        rtr1 · sw1 · ap1 …  (cfm-agent)          cm2 (Backup-Manager, spiegelt cm1)
```

Die Geräte holen sich alles selbst und dürfen auf dem Manager nur lesen. Der Manager meldet sich nur, um sie anzustoßen,
Secrets zu setzen und ihren Status abzuholen.

### 2.8 Sprache und Meldungen

cfm gibt es deutsch und englisch, ein Release-Archiv je Sprache. An einem Standort gilt eine Sprache, und zwar die, mit
der der Code hochgeladen wurde. Deine Daten sind davon unabhängig: Die Schlüssel in den Dateien sind immer englisch.

* **Sprache wählen:** das Archiv `cfm-<version>-de.tar.gz` nehmen oder aus dem Git-Klon `tools/upload-seed.sh --lang
  de`. Ohne `--lang` gilt `CFM_LANG`, dann die Datei `lang` im Overlay. Zum Umstellen neu hochladen und releasen.
* **Jede Meldung trägt eine ID**, z.B. `cfm-APL033 Platz fehlt: 69608 KB frei, 879930 KB nötig`. Sie ist in beiden
  Sprachen gleich und ändert ihre Bedeutung nie. Baue Filter in Graylog, Home Assistant oder eigenen Skripten deshalb
  auf der ID auf, nicht auf dem Text. Werte zum Auswerten folgen direkt mit Doppelpunkt (`cfm-DNS010:allowed:…`). Alle
  Meldungen mit ihrer Bedeutung: [messages.md](messages.md).
* **Werkzeuge auf deinem Rechner** antworten in der Sprache aus `--lang`, sonst `CFM_LANG`, sonst nach dem Overlay oder
  dem Release-Archiv, zuletzt nach der Locale.
* **Wer den Code ändert:** Im Git-Baum stehen statt der Texte Marker (`{%APL033 free=$f req=$r%}`). Erst
  `upload-seed.sh` setzt die Texte ein, kopiere Dateien aus dem Git-Baum also nicht direkt nach `cfm/work/`. Mehr dazu
  in [tools/README_de.md](../../tools/README_de.md#i18npy).

---

## 3. Planung

### 3.1 Was du vorher klären solltest

| Frage | Wo es steht |
|---|---|
| Welches VLAN ist fürs Management, welche Adressen haben die Manager? | `global.rsc`: `mgmtVlan`, `managers` (Primary zuerst); `vlans.rsc` |
| Wer ist dort Gateway, DNS und Zeitserver? | ein cfm-Router, sonst `dns` und `ntp` in `global.rsc` |
| Welche VLANs gibt es, und was darf wohin? | `vlans.rsc` (`zone`), `global.rsc` (`policy`) |
| Ein Router oder zwei mit Ausfallsicherung (VRRP)? | Hostfile: `routerId`, ohne = einzelner Router |
| **Von wo administrierst du?** | `global.rsc`: `mgmtAccess`, `mgmtExtra`, siehe Warnung |
| Wer darf sich anmelden? | `global.rsc`: `users`, Passwörter per `$cfmSecret` |
| Welche SSIDs in welchem VLAN? | `wifi.rsc` |
| Was hängt an welchem Port? | Hostfiles |
| Kabel bündeln, Geräte an zwei Switches zugleich? | Hostfile `bonds`, `mlag.rsc` |
| Sollen Geräte eines VLANs einander nicht sehen (IoT)? | `vlans.rsc`: `isolate` |
| Welches Gerät in welchen Ring? | Inventar |
| Wohin mit den RouterOS-Paketen (etwa 20 MB je Architektur)? | `global.rsc`: `pkgPath`, leer = Speicher des Managers |

> **Warnung: Sperr dich nicht aus.** Nach dem ersten Apply nehmen alle Geräte SSH und Winbox nur noch aus dem
> Management-VLAN und aus den Netzen in `mgmtExtra` an. Telnet, FTP, WebFig und die API sind aus, Winbox über die
> MAC-Adresse geht nur im Management-VLAN. Steht dein Rechner woanders, trag ihn vorher in `mgmtExtra` ein. cfm-Router
> leiten ihn dann auch ins Management-VLAN weiter.

### 3.2 Konventionen

cfm rechnet vieles aus der VLAN-ID aus. Wer sich daran hält, muss weniger eintragen:

* **Subnetz:** VLAN 30 ist `192.168.30.0/24` mit Gateway `.1`. Abweichungen gehen mit `net` und `gw`.
* **Router mit VRRP:** Die echten Adressen sind `.251`, `.252` … (250 + `routerId`), das Gateway wandert mit dem aktiven
  Router. Router 1 ist der bevorzugte.
* **Namen:** VLAN-Interfaces heißen `vlan30`, VRRP-Interfaces `vrrp30`, die Bridge heißt `bridge`.
* **VLAN 88 ist fürs Onboarding reserviert.** `192.168.88.0/24` passt zur Werksadresse neuer Geräte. Verwende es nicht
  anderweitig.

### 3.3 Hardware und Software

* **RouterOS** ab 7.22 (`rosMin`), empfohlen 7.25.3. Diese Version schließt drei Sicherheitslücken, und ab 7.25 gibt es
  Funktionen wie die Prüfung der SSH-Host-Keys.
* **Manager:** jedes MikroTik-Gerät mit genug Speicher für einige Versionen und, falls er Updates verteilt, für die
  RouterOS-Pakete. Er braucht dafür Internet, geht es nicht, legst du die Pakete von Hand ab (8.6). Ein kleiner Router
  oder ein CHR als VM reicht.
* **CAPsMAN:** Das Gerät kann mit eigenen Radios mitfunken (`capsmanRadios`), es braucht dafür nicht die Rolle `ap`.
* **APs** brauchen den neuen WLAN-Treiber: `wifi-qcom` (Wi-Fi 6) oder `wifi-qcom-be` (Wi-Fi 7). Geräte mit dem alten
  `wireless`-Treiber gehen nicht. Geräte mit `wifi-qcom-ac` (hAP ac², cAP ac) übernehmen das VLAN einer SSID nicht vom
  CAPsMAN, davor warnt `$cfmCheck`.

---
## 4. Datenmodell

Dieses Kapitel ist zum Nachschlagen. Alle Dateien liegen unter `cfm/work/` und sind RouterOS-Skripte, die ein Array
füllen. Bearbeiten kannst du sie im cfm-Editor (8.1). Tippfehler findet `$cfmRelease`, bevor etwas ausgerollt wird.

Zwei Regeln für alle Dateien:

* Kommentare (`#`) nur zwischen Anweisungen, nie innerhalb eines Arrays.
* Ein leeres Array schreibst du `({})`, nicht `{}`.

### 4.1 `global.rsc`

**Management und Manager**

| Schlüssel | Bedeutung | Standard |
|---|---|---|
| `mgmtVlan` | Management-VLAN | `10` |
| `managers` | Adressen der Manager, Primary zuerst. In dieser Reihenfolge fragen die Geräte | |
| `mgmtAccess`, `mgmtExtra` | Zonen und einzelne Adressen oder Netze, aus denen SSH und Winbox gehen. Trag in `mgmtExtra` lieber einzelne Rechner ein als ganze Netze (Kapitel 13) | `mgmt` / `{}` |
| `users` | Admin-Benutzer → Gruppe. Passwörter: `$cfmSecret key=user.<name>` | |
| `adminUser` | `disable`: Werks-User `admin` abschalten, sobald ein eigener Benutzer aktiv ist. `keep`: nicht anfassen | `disable` |
| `services` | eingeschaltete IP-Dienste mit Port, alle anderen schaltet cfm ab. Namen wie in RouterOS: `ssh`, `winbox`, `www` (nicht `http`), `www-ssl`, `api`, `api-ssl`, `telnet`, `ftp`, `reverse-proxy` | `ssh`, `winbox` |
| `sshHostKeys` | `pin`: Geräte und Manager prüfen gegenseitig ihre SSH-Host-Keys (ab RouterOS 7.25, Kapitel 13). Empfohlen. `off`: bewusst aus. Leer ist auch aus, `$cfmCheck` warnt dann | leer (aus) |
| `mgrPath` | Verzeichnis auf dem Manager | `cfm` |

**Netz und Dienste**

| Schlüssel | Bedeutung | Standard |
|---|---|---|
| `domain` | Domain für DHCP und DNS-Namen (`<name>.<domain>`). Nicht `.local`, das gehört mDNS | `internal` |
| `policy` | wer darf wohin: `"zone"="ziel,ziel"`, siehe unten | |
| `allow` | Freigabelisten für die Policy, siehe unten | `{}` |
| `dns`, `ntp`, `tz` | DNS- und Zeitserver für alle Geräte, die nicht Router sind, und die Zeitzone. Router: `wan` im Hostfile | |
| `ipv6` | `prefix` = festes Präfix, leer = vom Provider per DHCPv6-PD; `ula` = eigenes internes /48. Eingeschaltet je VLAN (10.6) | leer |

**Ablauf von Updates**

| Schlüssel | Bedeutung | Standard |
|---|---|---|
| `interval` / `reapply` / `watchdog` | Takt des Agents / tägliche Prüfung ohne neue Version / Zeit bis zum Rollback (2.2) | `15m` / `1d` / `5m` |
| `mgrTick` | wie oft der Manager Status einsammelt, Ringe weiterschaltet, Secrets verteilt und meldet. Das Onboarding hat einen eigenen Takt von einer Minute | `10m` |
| `ringSoak` | Wartezeit Ring 0→1 und 1→2. `"manual"` = nur mit `$cfmPromote` | `{"30m";"2h"}` |
| `archiveKeep` | so viele Versionen bleiben im Archiv, dazu alle, die noch gebraucht werden | `5` |
| `pkgPath` | Ablage der RouterOS-Pakete, z.B. `"usb1/cfm-pkg"` | leer = `<cfm>/pkg` |
| `rosChannel`, `rosMin` | Update-Kanal und Mindestversion beim Onboarding | `stable`, `7.22` |
| `onboard` | `timeout` einer Sitzung, `mtHosts` = Update-Server von MikroTik | `60m` |

**Logs und Anbindungen**

| Schlüssel | Bedeutung | Standard |
|---|---|---|
| `syslog`, `syslogFormat` | Adresse eines Syslog-Servers (11.5, 11.6) und Format: `syslog` für LibreNMS und Graylog, `default` = Format von RouterOS | leer, `syslog` |
| `logMemory` | was ins RAM-Log geht. Der Standard lässt Konfigurationsänderungen weg, sie verdrängen sonst alles andere. Der Syslog-Server bekommt sie trotzdem | `info,!system` |
| `wifiDebug` | ausführliches WLAN-Log zum Messen, `{"<Gerät>"=<Zeilen>}`, z.B. `{"cm1"=50000}` am CAPsMAN (9.6). Danach wieder leeren | `{}` |
| `snmp` | SNMPv3, nur lesend: `{"from"={"192.168.10.31"};"user"="librenms";"auth"="SHA256";"contact"=…;"location"=…}` (11.5) | `{}` |
| `notify` | Meldungen (8.9): `url` = Webhook, `stale` = ab wann ein Gerät als stumm gilt, `licWarn` und `tlsWarn` = Vorwarnzeit für Lizenz und Zertifikat, `site` = Name in der Meldung | leer, `30m`, `14d`, `14d` |
| `capsmanApi` | Lese-Zugang per API für Home Assistant (11.1) | aus |
| `tls` | Zertifikate einer öffentlichen CA (11.9) | `{}` |
| `netbox` | Abgleich aus NetBox heraus (11.7) | `{}` |
| `lease` | feste Leases von außen eintragen (11.8) | `{}` |
| `hook` | Git-Host für die Sicherung (11.10): `host`, `user`, mit `sshHostKeys` auch `hostKey` | leer |

**Die Policy.** Links steht, woher der Verkehr kommt, rechts, wohin er darf. Alles andere ist gesperrt:

```
"policy"={
  "mgmt"="*";
  "lan"="*wan,iot";
  "iot"="*allow:iot-cloud";
  "guest"="wan@192.168.20.250"
}
```

Hier darf das Management überallhin, das LAN mit NAT ins Internet und in die Zone `iot`. IoT-Geräte erreichen nur die
Ziele einer Liste, Gäste das Internet mit fester NAT-Adresse.

* **Ziele:** eine Zone, `wan` (Internet, ohne private Netze), `mtupdate` (nur die Update-Server von MikroTik),
  `allow:<Liste>` oder allein `*` (alles).
* **NAT nur mit Kennzeichen.** Ein `*` vor dem Ziel heißt Masquerade, `@<Adresse>` dahinter eine feste NAT-Adresse. Ohne
  beides wird nur geroutet. Der Internet-Router braucht dann eine Route zurück in dein Netz.
* Zonen ohne Zugang zum Internet fragen automatisch den DNS des Routers, auch wenn ein Gerät einen fremden DNS-Server
  fest eingebaut hat.

**Freigabelisten (`allow`).** Eine Liste nennt Namen, Adressen oder Netze:
`"iot-cloud"={"cloud.example.com";"203.0.113.10"}`.

* Nur bestimmte Ports: `"cloud.example.com:tcp/443,8883"` oder `":udp/123"`.
* Eine Domain mit allen Subdomains: `"*.example.com:tcp/443"`. Das passt für Clouds mit wechselnden Adressen: Der Router
  merkt sich jede Adresse, die er selbst für diese Domain beantwortet hat. Das Gerät muss dafür den Router als DNS
  nutzen.
* Freigaben nur für ein einzelnes Gerät: `allow` in `leases.rsc` (4.6). Wie du die Ziele herausfindest: 10.2.

### 4.2 `vlans.rsc`

Der Schlüssel ist die VLAN-ID als Text: `"30"={"name"="IoT";"zone"="iot";"dhcp"="100-200"}`.

| Feld | Bedeutung |
|---|---|
| `name`, `zone` | Anzeigename und Firewall-Zone |
| `net`, `gw` | eigenes Subnetz und Host-Anteil des Gateways, sonst `192.168.<VID>.0/24` und `.1` |
| `dhcp`, `lease`, `dns` | DHCP-Bereich als Host-Anteile (`"100-200"`), Lease-Zeit, DNS-Server für die Clients |
| `dhcpGw` | anderes Gateway für die DHCP-Clients, z.B. der Internet-Router im selben Netz (`"dhcpGw"=1`, 10.3) |
| `ntp` | `"redirect"`: Zeitabfragen aus dem VLAN beantwortet immer der Router. Für Geräte mit fest eingebautem Zeitserver |
| `limit`, `limitClient` | Bandbreite `"Download/Upload"` für das ganze Netz bzw. je Client, z.B. `"50M/10M"`. Einheiten `k`, `M`, `G`, ohne Komma. Gilt für allen gerouteten Verkehr des Netzes, auch in andere Zonen. Unter `limit` teilen sich die Clients die Bandbreite gleichmäßig |
| `l3` | `"no"`: der Router hat in diesem VLAN keine Adresse |
| `isolate`, `isolateAllow` | Clients trennen, mit Ausnahmen, siehe unten |
| `ipv6` | `"yes"` oder eigene Subnetz-ID (10.6) |
| `asymRouting` | nur mit dem Internet-Router im LAN (10.3) |
| `onboard` | `"yes"`: das Onboarding-VLAN, genau eines |
| `vrid` | VRRP-ID, nur nötig bei VRRP und einer VLAN-ID über 255. Solche VLANs brauchen auch `net` |

**Clients trennen (`isolate="yes"`).** Geräte in diesem VLAN erreichen nur noch das Gateway, nicht einander, auch nicht
über verschiedene APs oder Switches. Das passt für IoT und Gäste. Was sie im Internet oder in anderen Zonen dürfen,
regelt weiter die Policy.

* **Ausnahmen:** `"isolateAllow"="zigbee-hub,drucker"` mit Namen aus `leases.rsc` oder MAC-Adressen. Diese Geräte
  erreichen alle anderen und umgekehrt.
* **Grenzen:** Nur Ports mit reinem Access-Profil für das VLAN und seine SSIDs werden getrennt. Bei einem Hybrid-Port
  warnt `$cfmCheck`. IPv6 geht dort nicht.
* **Auch Multicast geht nicht durch.** Geräte, die sich gegenseitig suchen (Streaming, Drucker), finden sich dort nicht.
* **PPSK:** Eine Passphrase, die in ein getrenntes VLAN führt, braucht eine SSID, deren VLAN ebenso getrennt ist.
  `$cfmCheck` warnt sonst.
* **Kosten:** Der Verkehr dieser Ports läuft durch die CPU statt durch den Switch-Chip.
* **Nach dem Tausch eines Routers** ein Release machen, damit seine neue MAC-Adresse bei den Geräten ankommt.

### 4.3 `profiles.rsc` – Port-Profile

Ein Port bekommt sein Verhalten über ein Profil im Hostfile, z.B. `"ether5"="access:40"`.

| Profil | Wirkung | Wofür |
|---|---|---|
| `trunk` | alle VLANs getaggt | zwischen cfm-Geräten |
| `trunk-ap` | Management und die WLAN-VLANs getaggt | zu einem AP |
| `access:<vid>` | ein VLAN ungetaggt, gesperrt, sobald dort ein Switch auftaucht (BPDU-Guard) | Endgeräte |
| `vport:<vid>` | wie `access`, aber ohne diese Sperre | virtuelle Maschinen, Ports mit einem Switch dahinter |
| `hybrid:<vid>` | ein VLAN ungetaggt, alle anderen getaggt | Telefone mit PC, Bestands-Switches |
| `wan` | nicht in der Bridge | Internetanschluss eines Routers |
| `off` | abgeschaltet | unbenutzte Ports |

Eigene Profile legst du mit `tag` (`"*"`, Zonen, VLAN-IDs, `"!x"` schließt aus), `untag` (`"arg"` = Wert hinter dem
Doppelpunkt), `edge`, `bridge` und `disabled` an.

Bringt eine neue cfm-Version ein Profil mit, fehlt es in deiner `profiles.rsc`, bis du es dort einträgst.
`tools/upload-seed.sh --site` nennt solche Profile, und `$cfmCheck` meldet, wenn ein Hostfile ein unbekanntes nutzt.

### 4.4 `wifi.rsc`

Die ganze WLAN-Konfiguration in einer Datei. Diese Übersicht nennt alle Schlüssel. Wie du Kanäle planst, Clients zum
richtigen AP bringst und SSIDs schaltest, erklärt Kapitel 9.

```
:global cfmWifi {
  "master"="main";
  "ssids"={
    "main"={"ssid"="Zuhause";"vlan"=20;"bands"="2,5,6"};
    "iot"={"ssid"="Zuhause-IoT";"vlan"=30;"bands"="2";"sec"="wpa2-psk";"ft"="no";"pmf"="disabled"};
    "guest"={"ssid"="Gast";"vlan"=40;"bands"="2,5";"switch"="off";"autoOff"="50h"}
  };
  ...
}
```

**SSIDs**

| Schlüssel | Bedeutung |
|---|---|
| `ssids` | je SSID ein kurzer Schlüssel (nur `a-z`, `0-9`) mit `ssid`, `vlan` und `bands`. Passphrase: `$cfmSecret key=psk.<schlüssel>`, für WPA2 mit 8 bis 63 Zeichen |
| `master` | die wichtigste SSID. Sie sendet auf allen Bändern und auch dann weiter, wenn der CAPsMAN ausfällt (9.1) |
| `defaults` | Vorgaben für alle SSIDs: `sec`, `ft`, `ftOverDs` (schnelles Roaming), `pmf`, `isolation`, `rrm`, `wnm` |
| `fallback="yes"` | an einer SSID: auch diese sendet beim Ausfall des CAPsMAN weiter (9.1) |
| `switch`, `autoOff` | an einer SSID: ein- und ausschaltbar, optional mit Zeitgrenze (9.8) |
| `ppsk`, `ppskOnly` | mehrere Passphrasen mit eigenem VLAN an einer SSID, siehe unten |
| `mlo` | Wi-Fi 7 mit mehreren Bändern zugleich, global oder je SSID, siehe unten |

**Kanäle und Leistung**

| Schlüssel | Bedeutung |
|---|---|
| `channels` | je Band `"2"`, `"5"`, `"6"` die erlaubten Kanäle (`freq`), Breite (`width`) und Technik (`band`). Der CAPsMAN wählt daraus |
| `radios` | je AP und Band ein fester Kanal, eine eigene Auswahl oder `"off"`: `"radios"={"ap1"={"5"="5180/80"};"ap2"={"2"="off"}}`. Breite optional mit `/20`, `/40`, `/80`, `/160` |
| `txPower` | je AP und Band die Sendeleistung am Antennenanschluss in dBm: `"txPower"={"cm1"={"2"=14;"5"=17}}`. Ohne Eintrag das Landeslimit. Bei externen Antennen selbst rechnen: höchstens Limit − Antennengewinn + Kabeldämpfung |
| `dfs` | wie lange ein AP vor dem Senden auf Radar horchen darf: `no-cac`, `1min-cac` (Vorlage) oder `10min-cac`, unter `channels` → `"5"` für alle, in der Map `dfs` je AP (9.2) |
| `reselect` | Uhrzeit, zu der der CAPsMAN Kanäle neu wählt |
| `be` | Wi-Fi 7 je AP und Band: `"be"={"ap1"="5,6"}`. Ohne Eintrag sendet auch ein Wi-Fi-7-AP nur Wi-Fi 6 |
| `others` | andere Funknetze (Zigbee, Thread …), die der Kanalvorschlag berücksichtigen soll (9.5) |

**Clients steuern**

| Schlüssel | Bedeutung |
|---|---|
| `steer` | je Band: ab welchem Signal ein Client Vorschläge für einen besseren AP bekommt, abgewiesen oder getrennt wird (9.6) |
| `minSignal` | Mindestsignal bei der Anmeldung, auf Bändern ohne `join`/`drop` (9.6) |

`$cfmCheck` prüft Frequenzen und Breiten gegen die Regeln in der EU, warnt bei DFS an APs, die beim Ausfall des CAPsMAN
allein senden, und bei Kanälen, die einen festen Zigbee-Kanal überdecken.

**6 GHz** erlaubt nur WPA3 mit geschützten Verwaltungsframes. Trag das am Kanal ein, dann gilt es für alle SSIDs auf
diesem Band: `"6"={"band"="6ghz-ax";"sec"="wpa3-psk";"pmf"="required";…}`.

**Mehrere Passphrasen an einer SSID (PPSK).** Jede Passphrase führt in ihr eigenes VLAN:

```
"ppsk"={"iot"={"kameras"={"vlan"=31;"isolation"="yes"}}}
```

Die Passphrase kommt in den Vault: `$cfmSecret key=ppsk.iot.kameras value=…`. Die normale Passphrase der SSID gilt
weiter und führt ins VLAN der SSID. Mit `"ppskOnly"="yes"` an der SSID gelten nur noch die PPSK-Passphrasen (nicht an
der `master`-SSID). Das geht nur mit `sec="wpa2-psk"` und mit APs, die `wifi-qcom` nutzen. Änderst oder entfernst du
eine Passphrase, trennt das die Geräte, die sie verwenden. Mit `"expires"` läuft eine Passphrase ab, z.B. für Gäste.

**Wi-Fi 7 (MLO)** ist standardmäßig aus. RouterOS kann je AP nur ein VLAN über mehrere Bänder zugleich führen, das der
`master`-SSID, und bis 7.24 kein schnelles Roaming dabei. Zum Ausprobieren: `"mlo"="enabled"` an der `master`-SSID, `be`
für die Wi-Fi-7-APs setzen, releasen und am CAPsMAN `cfm-reprov-all` starten (9.8). Eigene Radios des CAPsMAN bleiben
ohne MLO.

**Weniger Reichweite auf 5745–5825 MHz.** In Deutschland darf ein AP dort nur mit 14 dBm senden, auf 5180–5240 mit 23
und auf 5500–5700 (DFS) mit 30 dBm. Die Vorlage meidet deshalb den oberen Bereich. Mehr dazu in 9.2.

### 4.5 `wireguard.rsc`

Fernzugang für Admins (10.4), Kopplung zweier Standorte und DynDNS (10.5).

| Schlüssel | Bedeutung |
|---|---|
| `listenPort`, `net` | UDP-Port und eigenes Subnetz für die Admin-Tunnel. Das Subnetz darf in keinem VLAN vorkommen |
| `peers` | je Admin `"<name>"={"pubkey"=…;"addr"=<Host-Anteil>}`. Leer = Fernzugang aus |
| `self` | `name` = Kurzname dieses Standorts, `ddns` = DynDNS: `type` (`dyndns2` oder `cloud`), `url`, `name`, optional `ipUrl` und `interval` |
| `sites` | je entferntem Standort `pubkey`, `endpoint`, `port`, `nets`, `domain`, `dns`, bei Bedarf `via` (10.5) |

Alle Router eines Standorts teilen sich je Zweck einen privaten Schlüssel aus dem Vault (`wg.admin`, `wg.site`). Den
Zugang zum DynDNS-Anbieter setzt du mit `$cfmSecret key=ddns.auth value="user:passwort"`.

### 4.6 `leases.rsc`

Feste Adressen je VLAN. Der Name wird zugleich DNS-Name (`drucker.<domain>`):

```
:global cfmLeases {
  "30"={"drucker"={"mac"="02:00:00:00:00:30";"ip"=20};"kamera-hof"={"mac"="02:00:00:00:00:31";"ip"=21}}
}
```

* `ip` ist der Host-Anteil, hier also `192.168.30.20`. Nimm Adressen außerhalb des DHCP-Bereichs und nicht `.251` bis
  `.254`, die gehören den Routern.
* **`"wifi"="yes"`:** Das Gerät landet an jeder SSID im VLAN dieser Lease, z.B. ein Firmen-Laptop mit der normalen
  Passphrase im Gäste-VLAN. Die MAC muss dafür fest sein. Viele Handys und Laptops wechseln sie je SSID, das lässt sich
  je Netz abschalten.
* **`"allow"={"*pv-cloud"}`:** Freigaben nur für dieses Gerät, mit den Listen aus `global.rsc` (4.1). `*` davor heißt
  mit NAT. Die Regeln der Zone bleiben, wie sie sind.
* **Umzug in ein anderes VLAN:** Die MAC darf in mehreren VLANs stehen, der Name nicht. Gib dem alten Eintrag so lange
  einen anderen Namen (`drucker-alt`) und lösch ihn danach.
* **Gerät hängt schon im Netz:** Es behält seine bisherige Adresse, oft auch nach einem Neustart, während der Name schon auf
  die neue zeigt. Lösch nach dem Release auf dem Router, der gerade DHCP gibt (mit VRRP der Master), das alte Lease:
  `/ip/dhcp-server/lease/remove [find where dynamic and address=192.168.30.57]`. Danach das Gerät neu verbinden oder neu starten.

Ohne Einträge steht dort `:global cfmLeases ({})`. Leases lassen sich auch von außen eintragen, etwa aus Proxmox (11.8).

### 4.7 `mlag.rsc`

Zwei Switches, an denen Server oder andere Switches mit je einem Kabel hängen und die sich wie einer verhalten. Fällt
einer aus, läuft alles über den anderen weiter (Grundlagen: 19.5).

```
:global cfmMlag {
  "core"={"nodes"="sw1,sw2";"primary"="sw1";"peer"="sfp-sfpplus3,sfp-sfpplus4";"stpPrio"="0x4000";
    "bonds"={"pve1"={"id"=11;"ports"="ether1";"profile"="trunk"};
             "nas"={"id"=12;"ports"={"sw1"="ether2";"sw2"="ether5"};"profile"="access:177"}}}
}
```

* `nodes` sind die beiden Switches, beide im selben Ring. `peer` sind die Ports der direkten Verbindung zwischen ihnen.
* `bonds`: je doppelt angeschlossenem Gerät ein Eintrag mit eigener `id`. Ports als Text gelten auf beiden Switches.
* Die Ports aus `mlag.rsc` dürfen nicht mehr im Hostfile stehen. Das Gerät am anderen Ende braucht einen LACP-Bond.
* **Ausrollen** mit `all=yes`, beide Switches und die angeschlossenen cfm-Geräte zusammen, am besten in einem
  Wartungsfenster.
* Routing im Switch-Chip geht mit MLAG nicht, cfm schaltet es ab.
* Ab RouterOS 7.25 gibt es dazu `lacpFallback` und `initDelay`.

### 4.8 `dns.rsc`

DNS der Router: Upstreams, Sperrlisten, Ausnahmen, Weiterleitungen, eigene Namen und das Abfrage-Log. Bedienung im
Alltag: 10.1.

```
:global cfmDns {
  "servers"={"9.9.9.9";"149.112.112.112"};
  "cache"="64M";
  "adlists"={"https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts"};
  "allow"={"beispiel.de"};
  "forward"={"standort2.example"="192.168.99.2"};
  "records"={"iot-hub"="192.168.10.60";"wiki"="nas"};
  "log"={"memory"=20000;"syslog"="no"};
  "self"={"zones"={"lan"};"deny"={"tracker.example"};"hours"=2}
}
```

| Schlüssel | Bedeutung |
|---|---|
| `servers` | Upstream-Server. Ohne Eintrag fragt der Router die Server aus `wan.dns` im Hostfile |
| `cache` | Größe des DNS-Caches. Mit Sperrlisten nötig, je 100 000 Namen gut 7 MB |
| `adlists` | Sperrlisten im hosts-Format. RouterOS lädt sie alle 4 Stunden neu |
| `allow` | Ausnahmen, immer samt Subdomains |
| `forward` | Domain an einen anderen DNS-Server weiterleiten, z.B. die eines anderen Standorts |
| `records` | eigene Einträge, siehe unten |
| `log` | Abfragen mitschreiben: `memory` = Zeilen im RAM, `syslog="yes"` = zusätzlich an den Syslog-Server |
| `self` | Clients sehen ihre gesperrten Abfragen und schalten sie befristet frei (10.1): `zones`, `hours`, `deny`, `user`, für https `name` und `addr` |

**Eigene Einträge (`records`)** landen auf allen Routern und auf Geräten, die selbst DNS beantworten:

```
"records"={
  "iot-hub"="192.168.10.60";
  "nas"={"192.168.10.5";"fd00:10::5"};
  "wiki"="nas";
  "dev.example"={"a"="192.168.10.7";"sub"="yes";"ttl"="1h"}
}
```

Eine IPv4-Adresse wird ein A-, eine IPv6-Adresse ein AAAA-, ein Name ein CNAME-Eintrag. Namen ohne Punkt bekommen die
Domain aus `global.rsc`. Die lange Form kennt `a`, `aaaa`, `cname`, `sub="yes"` (auch alle Subdomains) und `ttl`. Namen,
die es schon als Lease oder Gerät gibt, lehnt `$cfmCheck` ab. Sperren geht hier nicht, dafür gibt es `adlists`.

### 4.9 `authorized_keys.<user>`

Optional: SSH-Keys der Admins, eine Datei je Person, z.B. `authorized_keys.alice` für den Benutzer `alice` aus `users`.
Format wie bei OpenSSH, eine Zeile je Key. RouterOS nimmt `ssh-ed25519`, `ssh-rsa` und `sk-ssh-ed25519@openssh.com` an,
Optionen vor dem Key nicht.

* Die Datei ist vollständig gemeint: Was nicht darin steht, entfernt cfm auf allen Geräten, auch von Hand hinzugefügte
  Keys dieses Benutzers.
* **Einen Key entziehen:** Zeile löschen, releasen. **Alle Keys entziehen:** Datei leeren, releasen. Nicht löschen: Ohne
  Datei fasst cfm die Keys des Benutzers nicht an.
* Hat ein Benutzer einen Key, lehnt RouterOS seine SSH-Anmeldung per Passwort ab. Winbox und WebFig gehen weiter mit dem
  Passwort.

### 4.10 `meta/inventory.rsc`

`"<name>"={"serial"=…;"role"=…;"ring"=0|1|2;"ip"=<Management-Adresse>}`. Beim Aufnehmen trägt der Manager die Geräte
selbst ein, du kannst die Datei aber auch bearbeiten. Änderungen wirken sofort.

### 4.11 `hosts/<name>.rsc`

**Für alle Geräte**

| Schlüssel | Bedeutung |
|---|---|
| `ports` | Port → Profil (4.3) |
| `portDefault` | Profil für alle nicht genannten Ethernet-Ports |
| `bonds` | Kabel bündeln: `{"bond1"={"slaves"="sfp-sfpplus1,sfp-sfpplus2"}}`, Standard LACP. Mit `"mode"="active-backup"` und `"primary"` läuft immer nur ein Kabel. `"hash"` bestimmt, wie sich der Verkehr verteilt (Standard `layer-2-and-3`). Das Profil steht unter `ports` beim Bond |
| `stpPrio` | Priorität im Spanning Tree, z.B. `"0x4000"` für den zentralen Switch |
| `stp` | `"none"` schaltet Spanning Tree ab, für einen Manager in einer VM mit einer Karte je VLAN |
| `links` | erwartete Verkabelung für `$cfmLinks`: `{"ether1"="rtr1:ether2";"ether8"="-"}`, `-` = hier darf nichts hängen |
| `location` | Standort für SNMP |
| `portSwitch` | ein umschaltbarer Port, siehe unten |

**Für Router**

| Schlüssel | Bedeutung |
|---|---|
| `routerId` | 1 bis 4, schaltet VRRP ein. Die kleinste Nummer ist der bevorzugte Router |
| `wan` | Internetanschluss: `{"if"="ether1";"dhcp"="yes"}` oder `{"if"="vlan20";"gw"=…;"dns"=…}`, optional `addr`, `ntp`; für IPv6 `dhcp6="yes"` oder `gw6` (10.6) |

**Für alle anderen**

| Schlüssel | Bedeutung |
|---|---|
| `gw`, `dns`, `ntp` | eigenes Gateway, DNS, Zeitserver statt der Vorgaben aus `global.rsc` |
| `cpuVlans` | VLANs, in denen das Gerät selbst eine Adresse hat, z.B. `{165;175}`. Für Geräte, die noch selbst routen (7.3) |
| `bridgeFrames` | `"admit-all"`: die Bridge nimmt weiter ungetaggte Pakete an, für eine Adresse in VLAN 1 |
| `igmp`, `dhcpSnoop` | nur Rolle `switch`: IGMP-Snooping, DHCP-Snooping |
| `capsmanRadios` | nur CAPsMAN: `"yes"` = eigene Radios senden mit |

**Ein umschaltbarer Port (`portSwitch`)** wechselt auf Knopfdruck das VLAN, z.B. an einer Dockingstation, an der mal der
private, mal der Firmen-Laptop hängt:

```
"portSwitch"={"dock"={"port"="ether5";"alt"="access:175";"button"="reset"}}
```

Normal gilt das Profil aus `ports`. Umgeschaltet wird mit dem Skript `cfm-port-dock-toggle` (oder `-alt`, `-normal`),
aus Home Assistant (11.3) oder mit dem Mode- bzw. Reset-Taster des Geräts. Danach ist der Port kurz weg, damit sich der
Laptop eine neue Adresse holt. Läuft gerade ein Apply, wartet das Umschalten bis zu seinem Ende. Ein Release ändert den Schaltzustand nicht.
Umgeschaltet führt der Port nur noch das andere Profil: Ein Admin-Laptop dort erreicht das Management-VLAN dann nicht
mehr. Der Taster ist an manchen Geräten unzuverlässig, Home Assistant zeigt den Zustand dagegen an.

**Zentrale Werte für ein Gerät ändern** geht direkt im Hostfile, z.B. `:global cfmVlans; :set ($cfmVlans->"119"->"l3")
"no"`.

---

## 5. Rollen

`base` gilt für jedes Gerät. Die übrigen Rollen kommen dazu, auch mehrere zugleich.

| Rolle | Was sie einrichtet |
|---|---|
| `base` | Name, Bridge mit VLANs, Ports nach Profil, Management-Adresse, Route, DNS und Zeit · Dienste nur aus dem Management · kleine Firewall (auf Routern übernimmt das die Rolle `router`) · Benutzer und SSH-Keys, Werks-User `admin` aus · Syslog, SNMP, Nachbarsuche (LLDP) · Bonds, MLAG, getrennte VLANs, umschaltbare Ports · RouterBOARD-Firmware passend zum RouterOS, mit einem Neustart · Zertifikate |
| `switch` | IGMP-Snooping und DHCP-Snooping. Die Ports erledigt `base` |
| `router` | Adressen in allen VLANs, auf Wunsch doppelt ausgelegt per VRRP · Firewall nach der Policy, NAT, Freigabelisten · DHCP mit festen Leases · DNS samt Sperrlisten und Selbstbedienung · Zeitserver · Bandbreitenlimits · WireGuard, DynDNS, IPv6. Routing im Switch-Chip schaltet sie ab, es ginge an der Firewall vorbei |
| `ap` | verbindet den AP mit dem CAPsMAN und legt die Kopie der wichtigsten SSID für dessen Ausfall an |
| `capsman` | die ganze WLAN-Konfiguration aus `wifi.rsc` für alle APs. Genau ein Gerät, sobald es APs gibt, auf Wunsch der Manager |
| `manager` | die Befehle dieses Guides, Verteilung, Onboarding, Meldungen. Soll er auch das WLAN steuern, bekommt er dazu die Rolle `capsman` |
| `manager-backup` | spiegelt den Primary, gibt selbst nichts frei. Nach einer Beförderung übernimmt er (Kapitel 12) |

**Eigene Firewall-Regeln** gehören auf allen Geräten in die Chain `local-input`, auf Routern dazu in `local-forward`, am
besten in `hosts/<name>.post.rsc`. Sie greifen vor der letzten Regel, die alles andere verwirft.

---
## 6. Inbetriebnahme

Du brauchst einen Rechner mit Linux oder macOS. Dort laufen die Werkzeuge aus `tools/`, auf den Geräten läuft nur
RouterOS.

| Was | Wofür |
|---|---|
| bash, OpenSSH (`ssh`, `sftp`) | Hochladen und Sichern. Der Zugang zum Manager braucht einen SSH-Key, ein Passwort kann das Skript nicht abfragen |
| Python 3 (ohne Zusatzpakete) | Vorlage anlegen, Prüfungen vor dem Hochladen |
| Git oder das Release-Archiv | der Code von cfm |

Die Beschreibung aller Werkzeuge steht in [tools/README_de.md](../../tools/README_de.md).

### 6.1 Vorlage anpassen

Deine Daten liegen getrennt vom Code in einem eigenen Verzeichnis, dem **Overlay** (`site/` oder `site-<name>/`). Git
ignoriert es, neue cfm-Versionen überschreiben es nicht.

**Mit dem Wizard (empfohlen):** `tools/wizard/site-wizard.html` im Browser öffnen, Netz, Geräte, Verkabelung und WLAN
eingeben, das ZIP herunterladen und im Hauptverzeichnis von cfm auspacken. Du bekommst alle Dateien und mit
`ONBOARDING.md` einen Plan, der die Schritte 6.2 bis 7.3 für deine Geräte in der richtigen Reihenfolge auflistet.
Details: 6.5.

**Von Hand:** Das Skript kopiert die Beispieldaten und trägt die wichtigsten Werte ein:

```bash
tools/new-site.py site --name cm1 --uplink ether1 --user <dein-benutzer> --mgmt-extra <admin-pc>/32
```

Das Beispielnetz ist erfunden. Geh deshalb die Schritte in der mitgelieferten `STAND.md` durch: Adressen, Inventar,
Hostfiles, WLAN. Die Datei taugt danach auch als Logbuch für deinen Standort. Notizen und Listen im Overlay bleiben auf
deinem Rechner, hochgeladen werden nur die Konfigurationsdateien.

### 6.2 Primary-Manager

1. **Anschließen.** Ein Port des Managers hängt an einem Trunk, der das Management-VLAN getaggt führt.

2. **Vorlage hochladen**, beim ersten Mal mit dem Inventar:
   ```bash
   tools/upload-seed.sh admin@<aktuelle-adresse> --overlay site --seed-inventory --bootstrap
   ```
   Vorher prüft das Skript alle Dateien. `--bootstrap` legt die `bootstrap-manager.rsc` aus dem Overlay dazu. Darin
   stehen Name, Adresse und Uplink des Managers. Schau vor dem nächsten Schritt noch einmal hinein.

   Hat das Gerät unter Files ein Verzeichnis `flash`, geht alles außerhalb davon beim Neustart verloren. Ergänze dann
   `--base flash/cfm` und trag in `global.rsc` `"mgrPath"="flash/cfm"` ein.

3. **Bootstrap starten**, im Terminal des Geräts:
   ```
   /import bootstrap-manager.rsc
   ```
   Das Gerät setzt sich auf eine leere Konfiguration zurück und startet neu. Deine SSH-Sitzung bricht dabei ab. Dateien,
   Benutzer, Passwörter und SSH-Keys bleiben erhalten. Danach richtet es sich als Manager ein, erzeugt Version v1 und
   nimmt sich selbst als erstes Gerät auf.

4. **Fertig?** Der Manager ist jetzt unter seiner Management-Adresse am Uplink erreichbar. Das Log zeigt am Ende
   `cfm-BST025 Primary-Manager bereit`:
   ```
   /log print where message~"^cfm-"
   ```
   Steht dort `cfm-BST023 Bootstrap fehlgeschlagen: …`, behebe die Ursache und importiere noch einmal mit `clean="no"`
   im Kopf der Datei, dann ohne Zurücksetzen.

Zwei Sonderfälle:

* **Manager in einer VM:** eine Netzwerkkarte je VLAN, Profil `vport:<vid>` und `stp="none"` im Hostfile. Nach dem
  Zurücksetzen nummeriert RouterOS die Karten neu, prüf die Zuordnung an den MAC-Adressen. Über seine Management-Adresse
  ist er erst nach dem ersten Apply erreichbar, bis dahin über die Konsole.
* **Gerät mit Strom nur über ether1 (PoE, z.B. hAP ax³):** Starte es im CAPs-Modus: Reset-Taster beim Einstecken halten,
  bis die LED nach etwa 10 Sekunden dauerhaft leuchtet. Dann ist ether1 ohne Firewall erreichbar.

> **Später nur noch ohne `--seed-inventory` hochladen.** Ab jetzt pflegt der Manager das Inventar selbst. Das Skript
> bricht ab, wenn dort schon echte Seriennummern stehen. Ein normaler Upload bringt nur neuen Code, deine Daten führt
> der Manager (8.1).

### 6.3 Secrets setzen

Lade im Terminal des Managers die cfm-Befehle. Das machst du auch später am Anfang jeder Sitzung:

```
/system script run cfm-mgr
```

Dann die Passwörter:

```
$cfmSecret key=user.<name> value="…"     # je Benutzer aus global.rsc users
$cfmSecret key=psk.<ssid> value="…"      # je SSID aus wifi.rsc
$cfmSecret key=vaultpw value="…"         # Passwort für das verschlüsselte Backup des Vaults
```

Nimm für `vaultpw` ein langes, zufälliges Passwort und bewahre es außerhalb des Managers auf, am besten in einem
Passwortmanager. Jedes aufgenommene Gerät darf das verschlüsselte Backup lesen, nur dieses Passwort schützt den Inhalt.
Ohne das Passwort ist das Backup im Notfall wertlos.

Der Manager verteilt die Secrets, sobald ein Gerät erfolgreich angewendet hat. Der CAPsMAN bleibt aus, bis die
Passphrase der `master`-SSID da ist.

**Arbeite ab jetzt mit deinem eigenen Benutzer.** Sobald er auf einem Gerät aktiv ist, schaltet cfm dort den Werks-User
`admin` ab.

### 6.4 Reihenfolge der Geräte

1. **Router**, denn er stellt Gateway, DNS, Zeit und den Internetzugang für Updates beim Aufnehmen.
2. **Switches** auf dem Weg nach außen, damit Management- und Onboarding-VLAN überall ankommen.
3. **Backup-Manager**, z.B. mit den Rollen `switch,manager-backup`.
4. **CAPsMAN**, am besten ein Gerät, das nicht als VM läuft. Ohne eigenes Gerät bekommt der Primary-Manager die Rolle
   dazu, z.B. `switch,capsman,manager`.
5. **APs.**

Ein Gerät kommt nie vor dem Gerät, an dem es hängt. Der Plan des Wizards berücksichtigt das.

### 6.5 Konfigurations-Wizard

`tools/wizard/site-wizard.html` ist eine einzelne Datei und läuft ohne Netz im Browser. Nichts verlässt deinen Rechner,
der Stand bleibt im Browser gespeichert und lässt sich als `wizard.json` sichern.

**Woher die Geräte kommen**

* **Neu aufbauen:** alles im Dialog eingeben.
* **Laufendes Netz übernehmen:** Der Wizard liest die Exporte deiner Geräte und trägt Modell, Seriennummer, Ports, VLANs
  und Verkabelung daraus ein. Am schnellsten sammelst du alles mit SSH in eine Datei:
  ```bash
  for d in 10.0.99.1 10.0.99.21; do echo "### cfm-device $d"; ssh admin@$d /export terse
    ssh admin@$d /ip/neighbor/print terse; done > gesamt.rsc
  ```
  Prüfe danach vor allem die Port-Profile. Ein Port, hinter dem ein Switch hängen kann, braucht `vport` statt `access`,
  das sieht man einem Export nicht an.
* **Aus NetBox** oder aus einer gespeicherten `wizard.json` (11.7).

**Die Schritte:** Netz (Management, VLANs, dein Zugang), Geräte (Rollen, Ring, Uplink und Gegenstelle), WLAN (SSIDs,
Land), Extras (Syslog, Meldungen, SNMP), Prüfen und Download. Einfache Netze kommen mit den Vorgaben aus, „Alle
Optionen“ zeigt den Rest. Die erste SSID wird die `master`-SSID.

**Das Ergebnis** ist ein ZIP mit dem Overlay und `ONBOARDING.md`. Dieser Plan nennt für jedes Gerät die fertigen
Befehle, auch für Geräte, die du mit oder ohne Zurücksetzen übernimmst, und warnt vor Stolperstellen, z.B. wenn ein
neues Gerät zwischen Manager und Bestandsnetz liegt.

Bonds, MLAG, WireGuard, Freigaben und feste Leases gibt es nicht im Wizard, die trägst du später ein. Ändern sich die
Eingaben, erzeugt `tools/new-site.py --from <site>/wizard.json --force` das Overlay neu.

---

## 7. Geräte aufnehmen

### 7.1 Automatisch (empfohlen)

Du steckst ein Gerät im Werkszustand am Zielort ein, den Rest macht der Manager. Voraussetzung: Alle Switches auf dem
Weg dorthin gehören schon zu cfm.

1. **Registrieren**, mit Seriennummer und Passwort vom Aufkleber (ohne Aufkleber-Passwort `pw` weglassen):
   ```
   $cfmRegister name=ap3 serial=HG1234567 role=ap ring=1 ip=192.168.10.33 pw="…"
   ```
   Lege dazu das Hostfile `hosts/ap3.rsc` mit dem Uplink-Port an und mach ein Release.

   > **Tipp:** Scanne den Datamatrix-Code auf dem Aufkleber mit dem Handy, statt die Seriennummer abzutippen. Einen
   > Tippfehler bemerkst du sonst erst spät: Das Gerät bekommt dann einfach keine Konfiguration.
2. **Port freischalten:**
   ```
   $cfmOnboard sw=sw1 port=ether5 name=ap3
   ```
3. **Einstecken und einschalten.** Der Manager prüft die Seriennummer, aktualisiert bei Bedarf RouterOS, setzt das Gerät
   auf eine leere Konfiguration zurück, nimmt es auf und stellt den Port wieder auf sein Profil. Das dauert 5 bis 15
   Minuten. Den Fortschritt zeigt `$cfmOnboardStatus`, abbrechen geht mit `$cfmOnboardAbort`.

**Darauf kommt es an**

* **Der Zielport braucht ein Trunk-Profil** (`trunk`, `trunk-ap`). Danach spricht das Gerät im getaggten
  Management-VLAN, an einem Access-Port wäre es weg. `$cfmOnboard` prüft das vorher.
* **Router über einen LAN-Port anschließen.** `ether1` ist im Werkszustand der Internetanschluss mit Firewall.
  Soll der Router später an `ether1` hängen (z.B. wegen PoE), trag im Hostfile vorübergehend den LAN-Port als `trunk`
  ein. Nach der Aufnahme steckst du um und nimmst den Eintrag wieder heraus.
* **Geräte mit Strom nur über ether1** (z.B. hAP) im **CAPs-Modus** starten: Reset-Taster halten, Kabel einstecken, erst
  loslassen, wenn die LED nach etwa 10 Sekunden dauerhaft leuchtet. Bei 5 Sekunden blinkt sie, das wäre der normale
  Reset. An einem laufenden Gerät geht das mit `/system reset-configuration caps-mode=yes`.
* **Wartet die Sitzung auf `devmode`,** sperrt das Gerät im Werkszustand Funktionen, die cfm braucht. Freigeben geht nur
  am Gerät: im Terminal (WebFig oder SSH) `/system/device-mode/update mode=advanced`, dann binnen 5 Minuten den Mode-
  oder Reset-Taster kurz drücken oder den Strom aus- und einschalten. Danach geht es von selbst weiter.
* **Nur ein Gerät zugleich.** Für mehrere nimmst du die Warteschlange (7.5). Releases während einer Sitzung sind kein
  Problem.
* **Unbekannte Geräte** im Onboarding-VLAN zeigt `$cfmPending`, freigeben kannst du sie mit `$cfmApprove`.
* **Hängt etwas,** endet die Sitzung nach `onboard.timeout` (60 Minuten), und der Port fällt zurück.

**Der Switch am Zielort gehört noch nicht zu cfm,** etwa beim ersten Gerät hinter einem Bestands-Switch. Dann schaltest
du den Port selbst:

```
$cfmOnboard manual=yes name=ap3 sw=core port=ether7
```

Stell den Port vorher von Hand ins Onboarding-VLAN (ungetaggt, PVID = Onboarding-VLAN, `frame-types=admit-all`) und nach dem Ende auf das
richtige Profil. Der Manager erinnert dich im Log daran. `sw` und `port` sind hier nur Notizen.

### 7.2 Manuell mit einer Bootstrap-Datei

Für Sonderfälle oder wenn es noch kein Onboarding-VLAN gibt:

1. `$cfmBootstrap` erzeugt `cfm/cfm-bootstrap.rsc` auf dem Manager.
2. Bring die Datei auf das Gerät, passe im Kopf `ip` und `uplink` an und starte sie: `/import cfm-bootstrap.rsc`.
3. Am Manager: `$cfmEnroll name=sw3 ip=192.168.10.23 role=switch ring=1`.

Im Hostfile muss der Uplink ein Trunk-Profil haben. Sonst verliert das Gerät beim ersten Apply die Verbindung, und der
Watchdog rollt zurück.

### 7.3 Geräte aus einem laufenden Netz übernehmen

Sichere das Gerät zuerst (`/export terse`, `/system/backup/save`) und bau das Hostfile aus seinem echten Export. Achte
vor allem auf die Ports: Der Uplink bekommt das Profil, das die Gegenseite heute liefert, z.B. `hybrid:20`. Ports,
hinter denen ein Switch hängen kann, bekommen `vport` statt `access`. Fang mit einem Gerät in Ring 0 an.

**Mit Zurücksetzen,** wenn nichts Eigenes bleiben muss:

1. `$cfmBootstrap name=<gerät>` erzeugt eine Bootstrap-Datei für genau dieses Gerät. Bring sie auf das Gerät.
2. `/system/reset-configuration no-defaults=yes keep-users=yes skip-backup=yes run-after-reset=<gerät>-bootstrap.rsc`
3. Am Manager `$cfmEnroll …` wie in 7.2.

Eigene Funktionen, die bleiben sollen, gehören vorher in `hosts/<gerät>.post.rsc`.

**Ohne Zurücksetzen,** wenn Skripte oder Dienste bleiben sollen. cfm lässt alles stehen, was nicht von ihm stammt:

1. Leg von Hand an, was sonst der Bootstrap macht: den User `cfm` (Gruppe `full`) mit dem Schlüssel des Managers (er
   steht unter `keys` in der Datei aus `$cfmBootstrap`), das Interface `vlan<MGMT-VID>` auf der Bridge und die
   Management-Adresse. Die Bridge muss `bridge` heißen. VLAN-Interfaces mit anderen Namen übernimmt cfm und benennt sie
   um. Hat das Management-Interface mehrere Adressen, gib der richtigen vorher den Kommentar `cfm:ip:mgmt`, sonst nimmt
   cfm die erste.
2. Aufnehmen, ohne gleich anzuwenden: `$cfmEnroll name=<gerät> ip=<ip> role=<rolle> ring=<0-2> noapply=yes`
3. Ansehen, was sich ändern würde: `$cfmPlan host=<gerät>`. Objekte aus der `post.rsc` fehlen darin.
4. Anwenden: `$cfmPush host=<gerät> force=yes`
5. Aufräumen: `$cfmAudit host=<gerät>` zeigt, was cfm nicht kennt. Überflüssiges entfernst du mit `op=purge`, was
   bleiben soll, markierst du mit `op=mark`. Sieh dir vor allem Bridge-VLAN-Einträge mit mehreren VLAN-IDs an, sie
   stören die von cfm.

**Das Gerät routet noch selbst,** z.B. ein zentraler Switch, bevor der neue Router übernimmt? Dann reicht die Rolle
`switch`, seine Adressen und Routen bleiben. Trag ins Hostfile `cpuVlans` (alle VLANs, in denen es eine Adresse hat) und
eigene Werte für `gw`, `dns` und `ntp` ein. Dienste für andere, etwa DHCP oder DNS, gibst du in der `post.rsc` in der
Chain `local-input` frei, sonst sperrt sie die Firewall von cfm.

### 7.4 Gerätetausch, Reset und Abbau

* **Ersatzgerät:** unter demselben Namen mit der neuen Seriennummer registrieren und wie in 7.1 aufnehmen. Die alte
  Seriennummer und ihr Schlüssel werden ersetzt. Ein getauschter AP bekommt am CAPsMAN dieselben Interfaces.
* **Gerät zurückgesetzt:** noch einmal `$cfmOnboard … name=<name>`. Das Aufkleber-Passwort hat der Manager gespeichert.
* **Gerät abgebaut:** Zeile aus `meta/inventory.rsc` und Hostfile löschen, dann releasen. Der Manager löscht nach zwei
  Läufen seiner Automatik (`mgrTick`) auch den Lesezugang `cfmd-<name>`. Die Schlüssel behält er: Kommt das Gerät
  zurück, trägst du beides wieder ein und releast. Es läuft dann ohne neue Aufnahme weiter.
* **AP abgebaut:** Dabei entfernt der CAPsMAN auch die Interfaces des APs. Ein AP, der nur ausgeschaltet ist, behält sie.

### 7.5 Mehrere Geräte: die Warteschlange

Der Manager nimmt registrierte Geräte der Reihe nach auf und schaltet den nächsten Port erst, wenn das vorige Gerät
fertig ist. So kann ein AP an einem Switch hängen, der selbst erst in derselben Warteschlange aufgenommen wird:

```
$cfmRegister name=sw2 serial=HG2345678 role=switch ring=1 ip=192.168.10.22 pw="…"
$cfmRegister name=ap3 serial=HG1234567 role=ap ring=1 ip=192.168.10.33 pw="…"
$cfmOnboardQueue add name=sw2 sw=sw1 port=sfp1
$cfmOnboardQueue add name=ap3 sw=sw2 port=ether5
$cfmOnboardQueue start
```

Schließ alle Geräte vorher an, sie warten, bis sie dran sind. `$cfmOnboardQueue` allein zeigt die Liste.

**Bequemer mit einer Datei:** Der Wizard legt eine `onboarding-queue.csv` ins ZIP. Ergänze Seriennummern und Passwörter,
lad sie auf den Manager und lies sie ein. Der Manager registriert die Geräte gleich mit und löscht die Datei danach,
falls Passwörter darin stehen:

```text
name;sw;port;serial;ip;role;ring;pw
sw2;sw1;sfp1;HG2345678;192.168.10.22;switch;1;…
ap3;sw2;ether5;HG1234567;192.168.10.33;ap;1;…
```
```
$cfmOnboardQueue add file=onboarding-queue.csv
```

**Geht etwas schief,** hält die Warteschlange an, weil die nächsten Geräte oft an dem gescheiterten hängen. Behebe die
Ursache, dann `start` für einen neuen Versuch oder `skip`, um das Gerät auszulassen. `stop` hält nach dem laufenden
Gerät an, `clear` leert die Liste.

---
## 8. Tägliche Arbeit

Die Befehle in diesem Guide laufen im Terminal des Primary-Managers. Am Anfang jeder Sitzung lädst du sie einmal:

```
/system script run cfm-mgr
```

Der übliche Ablauf ist immer derselbe: **Datei ändern → `$cfmDiff` → `$cfmPlan` → `$cfmRelease` → `$cfmStatus`.**

### 8.1 Dateien bearbeiten

**Im Browser mit dem cfm-Editor** ist es am bequemsten. Einmal einrichten:

1. `tools/editor/install.html` auf deinem Rechner öffnen und den Knopf „cfm“ in die Lesezeichen-Leiste ziehen.
2. WebFig des Managers öffnen, das Lesezeichen anklicken und mit einem Benutzer der Gruppe `full` anmelden.
3. „cfm-Editor“ wählen.

Voraussetzung ist der Dienst `www` oder `www-ssl` in `services`. Das Lesezeichen lädt nichts aus dem Internet, der Code
kommt vom Manager.

Links wählst du die Datei, Strg+S speichert und prüft die Syntax. Die Knöpfe oben machen den ganzen Ablauf: Prüfen, Diff
zum Release, Probelauf, Release, Promote, Status. Dazu kommen „Kanäle“ und „WLAN-Scan“ für die Kanalplanung (9.2) und
„WLAN-Schild“, das ein A4-Blatt mit QR-Code für Gäste druckt. Hat jemand die offene Datei inzwischen geändert, etwa eine
Automatik, die eine Lease einträgt, zeigt der Editor das an und lässt dich die Unterschiede ansehen.

**Andere Wege:**

* im Terminal: `/file edit cfm/work/vlans.rsc contents`, Strg+O speichert. Umlaute kannst du dort nicht neu eintippen.
* in Winbox unter Files oder per SFTP. Achtung: Dateien, die auf `.auto.rsc` enden, führt RouterOS beim Hochladen sofort
  aus.

**Sicherung auf deinem Rechner.** Der Manager führt deine Daten, das Overlay ist eine Kopie:

```bash
tools/pull-site.sh admin@<manager> --overlay site      # vom Manager ins Overlay holen
tools/upload-seed.sh admin@<manager>                    # neuen cfm-Code hochladen, deine Daten bleiben
tools/upload-seed.sh admin@<manager> --overlay site --site   # auch deine Daten hochladen und dort ersetzen
```

Mit `--site` nennt das Skript vorher jede Datei, die auf dem Manager anders ist. Automatisch in ein Git-Repo sichern:
11.10.

**cfm aktualisieren:** das neue Archiv auspacken, `tools/upload-seed.sh admin@<manager>`, am Manager `/system script run
cfm-mgr`, `$cfmDiff`, `$cfmRelease`. Der neue Code der Manager-Befehle gilt sofort, der der Geräte mit dem Release. Das
Skript prüft vorher, ob dein Stand für dieses Update neu genug ist, und sagt sonst, welche Version du zuerst brauchst.
Lies die Release-Notes, vor allem „Umstellung nötig“.

### 8.2 Release und Rollout

```
$cfmRelease msg="VLAN 180 für Kameras"
$cfmStatus
$cfmPromote                # optional: den nächsten Ring nicht abwarten
```

Zuerst prüft `$cfmRelease` alles, was sich ohne die Geräte prüfen lässt: Syntax, unbekannte VLANs, Zonen und Profile,
doppelte Adressen, falsche Dienste und vieles mehr. Findet es Fehler, bricht es ab, bevor etwas ausgerollt wird. Mit
`force=yes` gibst du bewusst trotzdem frei.

Dann bekommt Ring 0 die neue Version. Der Manager stößt die Geräte nur an und wartet nicht auf sie. Ein Apply dauert auf
kleinen Geräten einige Sekunden, auf großen Routern mit vielen Leases bis zu einer halben Minute, nach einem Update von
cfm beim ersten Mal länger. Der Status zeigt die neue Version, sobald ein Gerät fertig ist. Ohne `$cfmPromote` rücken
die Ringe von selbst auf (2.5).

Zwei Releases zugleich gibt es nicht. Läuft schon eines, etwa von einer Automatik, wartet das zweite bis zu 2 Minuten.
Auch andere Befehle warten, solange der Manager gerade prüft. Hast du einen Befehl mit Strg-C abgebrochen, braucht der
nächste deshalb bis zu 30 Sekunden länger.

Hast du `$cfmRelease`, `$cfmPromote` oder `$cfmRollback` selbst abgebrochen, hält der Manager den Vorgang noch bis zu
10 Minuten für laufend, denn ein großes Release darf so lange dauern. Der nächste bricht so lange mit `cfm-MGR072` ab.
Läuft sicher keiner mehr, gibst du die Sperre sofort frei:

```
:global cfmRelBusy; :set cfmRelBusy
```

> Schreib die Notiz ohne Umlaute, wenn du den Befehl als Argument von `ssh` mitgibst. RouterOS verliert sie sonst.

### 8.3 Vorher sehen, was sich ändert

```
$cfmDiff                       # letztes Release gegen den Arbeitsstand
$cfmDiff ver=40 to=41          # zwei Releases vergleichen
```

`$cfmDiff` nennt geänderte Dateien, die betroffenen Geräte und die geänderten Zeilen.

```
$cfmPlan host=sw1
```

`$cfmPlan` geht einen Schritt weiter: Das Gerät spielt den Arbeitsstand durch, ohne etwas zu ändern, und meldet jede
Änderung (`neu`, `geändert`, `entfernt`). Befehle aus `hosts/<gerät>.post.rsc` überspringt es, weil dort alles stehen
darf. Das Ergebnis liegt danach auch in `cfm/state/<gerät>/plan.txt`.

```
$cfmShow host=sw1              # was gilt für dieses Gerät: Ports, VLANs, WLAN, Leases …
$cfmShow host=sw1 ver=41       # dasselbe aus Release 41
$cfmShow host=sw1 objects=yes  # jedes Objekt mit Sollwerten, live vom Gerät
```

**Einen größeren Umbau vorbereiten:** Leg einen vollständigen Stand wie `work/` in ein eigenes Verzeichnis, z.B.
`cfm/umzug/`, und probiere ihn mit anderen Rollen aus: `$cfmPlan host=sw1 from=umzug role=switch,router`. Der
Arbeitsstand und das Inventar bleiben unberührt.

### 8.4 Rezepte

| Aufgabe | So geht es |
|---|---|
| VLAN hinzufügen | Zeile in `vlans.rsc`, bei Bedarf `policy` → Release. Trunks führen es automatisch |
| VLAN entfernen | Zeile löschen → Release. Es verschwindet überall |
| Port ändern | Profil im Hostfile → Release |
| Feste Adresse mit Namen | Eintrag in `leases.rsc` → Release |
| Neue SSID | `wifi.rsc`, `$cfmSecret key=psk.<ssid> value=…` → Release, danach `$cfmSecretPush` und am CAPsMAN `cfm-reprov` (9.8) |
| Passphrase ändern | `$cfmSecret key=psk.<ssid> value=…`, kein Release nötig |
| Ein Gerät per WLAN in ein anderes VLAN | Lease im Ziel-VLAN mit `"wifi"="yes"` → Release |
| Gäste-WLAN nur bei Bedarf | `"switch"="off"` an der SSID → Release (9.8) |
| Gäste-WLAN begrenzen | `"limit"` und `"limitClient"` am VLAN → Release |
| Geräte eines VLANs voneinander trennen | `"isolate"="yes"` am VLAN → Release (4.2) |
| Zone ins Internet lassen | `policy` in `global.rsc`: `*wan` mit NAT, `wan` ohne → Release |
| Nur bestimmte Ziele erlauben | Liste in `allow`, in der Policy `*allow:<liste>` → Release. Ziele herausfinden: 10.2 |
| Dienst im LAN für ein IoT-Gerät | `"broker"={"192.168.20.30:tcp/1883"}` in `allow`, Policy `"iot"="allow:broker"` → Release |
| Eigene Firewall-Regel | Chain `local-input` oder `local-forward` in `hosts/<router>.post.rsc` |
| Werbung blocken, Ausnahme eintragen | `dns.rsc`: `adlists`, `allow` → Release (10.1) |
| Kabel bündeln (LACP) | `bonds` im Hostfile beider Geräte, das Profil unter `ports` → Release für beide zugleich |
| Neuer Admin | `users` in `global.rsc` → Release, dann `$cfmSecret key=user.<name> value=…` |
| SSH-Key hinzufügen oder entziehen | Zeile in `authorized_keys.<user>` → Release (4.9) |
| Gerät sofort anstoßen | `$cfmPush host=<gerät>`, mit `force=yes` auch ohne neue Version |
| Ring eines Geräts ändern | Inventar bearbeiten, wirkt sofort |
| Zurück auf einen alten Stand | `$cfmRollback ver=<N>`. Achtung: überschreibt den Arbeitsstand |
| Von Hand Angelegtes finden | `$cfmAudit host=<gerät>` (2.3) |
| Kanäle neu planen | 9.2 |
| Schlüssel erneuern | `$cfmRekey host=<gerät>` bzw. `all=yes`, auch die für SSH mit `sftp=yes` (Kapitel 13) |

### 8.5 Zustand der Geräte

`$cfmStatus` ist der Blick aufs Ganze. Oben stehen die Version von cfm, die Releases je Ring und der Stand des Vaults,
darunter eine Zeile je Gerät: Ring, Soll- und Ist-Version, Ergebnis, Secrets-Stand, RouterOS-Version und das Alter der
letzten Meldung.

| Ergebnis | Bedeutung |
|---|---|
| `ok` | alles angewendet |
| `failed …` | Fehler beim Anwenden, das Gerät ist zurückgerollt |
| `bad vN` | Version N ist auf diesem Gerät gescheitert und wird nicht noch einmal versucht. Neue Version freigeben oder `$cfmPush host=<gerät> force=yes` |
| `pend vN` | Version N läuft gerade oder wartet auf Bestätigung |
| `WLAN lokal` | der AP erreicht den CAPsMAN nicht und sendet nur, was lokal eingerichtet ist (9.1) |
| `BPDU!` | ein Port ist gesperrt, weil dort ein Switch hängt (Kapitel 18) |
| `fw X!` | die RouterBOARD-Firmware ließ sich nicht aktualisieren (Kapitel 18) |
| `nicht aufgenommen` | nur im Inventar, noch nicht aufgenommen |

Weicht ein Gerät vom Soll ab, holt `$cfmStatus` seinen Stand vorher frisch ab. Alle übrigen Zeilen stammen aus dem
letzten Tick. `$cfmCollect` holt alles sofort.

Die aktuelle Konfiguration jedes Geräts liegt als Export unter `cfm/state/<gerät>/export.rsc`, der letzte Audit daneben.
Wie lange ein Apply je Gerät dauert und wie viel Speicher frei ist, zeigt `$cfmPerf`. Das Log eines Geräts filterst du
mit `/log print where message~"cfm"`.

### 8.6 RouterOS-Updates

cfm aktualisiert RouterOS nur auf Befehl:

```
$cfmUpgrade ver=7.25.3 all=yes check=yes                # nur prüfen: Pakete, Platz
$cfmUpgrade ver=7.25.3 ring=0                           # Ring 0 sofort
$cfmUpgrade ver=7.25.3 ring=1 at="2027-01-10 02:00"     # Ring 1 im Wartungsfenster
$cfmUpgrade                                             # Stand der Aufträge
$cfmUpgrade cancel=yes ring=1                           # Auftrag zurückziehen
```

Der Manager lädt alle nötigen Pakete von MikroTik, prüft den freien Platz auf jedem Gerät und verteilt sie. Die Geräte
starten neu und melden danach das Ergebnis. Nur der Manager braucht Internet. Passen die Pakete nicht auf ein Gerät,
bekommt es keinen Auftrag, die übrigen schon. Geh ringweise vor und schau dir nach Ring 0 ein, zwei Tage das Netz an.
Vor dem Update eines zentralen Switches: Notfall-Kit neu erzeugen (Kapitel 12), Laptop und Konsolenkabel bereitlegen.

* **Ältere Version = Downgrade.** Die Konfiguration bleibt erhalten. Ab RouterOS 7.25.3 nimmt ein Gerät allerdings nur
  noch Versionen ab 7.24.4 an, dazu die letzten von 7.23 und 6.49. cfm kennt diese Grenzen und erteilt sonst keinen
  Auftrag.
* **Vorabversionen** (`7.26beta3`, `7.26rc1`) gehen genauso.
* **Fenster verpasst** oder **fehlgeschlagen:** Das Gerät versucht es nicht von selbst noch einmal. Log am Gerät lesen,
  neuen Auftrag erteilen.
* **Der Backup-Manager** spiegelt offene Aufträge samt Paketen. Nach einer Beförderung laden die Geräte dort weiter.
* **Den Manager zuletzt.** Blieben bei seinem eigenen Update weniger als 20 MB frei, löscht er vorher die Pakete seiner
  bisherigen Version, sofern kein anderes Gerät sie noch hat. Liegen die neuen Pakete schon da, kündigt `check=yes` das an.

**Geräte mit 16 MB Speicher** (hEX, CRS328 …) haben für die Pakete meist zu wenig Platz. Sie nutzen das eingebaute
Update von RouterOS, das direkt in den Arbeitsspeicher lädt:

* `$cfmUpgrade ver=7.25.3 host=sw1 via=internet`, wenn das Gerät selbst Internet hat. Es installiert nur, wenn MikroTik
  genau diese Version gerade anbietet.
* `$cfmUpgrade ver=7.25.3 host=sw1 via=mirror mirror=192.168.10.50` für Geräte ohne Internet. Auf dem Rechner
  `192.168.10.50` läuft solange `sudo tools/upgrade-mirror.py 7.25.3`. Er holt die Dateien bei MikroTik, prüft sie und
  gibt sie ans Gerät weiter. Läuft dort schon ein Webserver auf Port 80, legt `--export <verzeichnis>` die Dateien
  stattdessen hinein.

**Manager ohne Internet:** `check=yes` listet alle fehlenden Dateien. Leg sie unter `<pkgPath>/<version>/` ab und prüfe
sie vorher mit `tools/npk-verify.py` gegen die Prüfsummen von MikroTik.

### 8.7 Verkabelung und Netzplan

Alle Geräte erkennen ihre Nachbarn per LLDP, MNDP und CDP und melden sie dem Manager.

```
$cfmLinks                  # Verbindungen und Abweichungen
$cfmLinks accept=yes       # den aktuellen Stand als richtig festhalten
$cfmLinks export=yes       # zusätzlich als Graphviz und CSV
```

* Nach dem ersten Aufbau einmal `accept=yes`. Danach meldet der Manager im Log, wenn ein Kabel fehlt oder dazukommt
  (`cfm-NET014`). Er vergleicht immer dann, wenn sich an der Verkabelung etwas geändert hat.
* Feste Erwartungen stehen im Hostfile unter `links` (4.11).
* Den Netzplan schreibt der Befehl nach `cfm/state/topology.md`, mit einem Mermaid-Diagramm, das GitHub, Gitea und viele
  Editoren anzeigen.
* Status eines Links: `ok`, `einseitig` (nur eine Seite meldet), `extern` (Gerät außerhalb von cfm), `neu`, `fehlt`.

### 8.8 Geräte finden

„An welchem Port hängt der Drucker?“ `$cfmFind` fragt alle Geräte live ab, das dauert etwa eine Sekunde je Gerät:

```
$cfmFind drucker                # Name aus Lease oder DHCP
$cfmFind 3a:f0                  # Teil einer MAC, jede Schreibweise
$cfmFind 192.168.30.5           # Teil einer IP
$cfmFind host=sw1 port=ether7   # was hängt an diesem Port?
$cfmFind ap=ap2 ssid=gast       # Clients eines APs
$cfmFind signal=-75             # WLAN-Clients mit schwachem Signal
$cfmFind vlan=40                # alles in einem VLAN
```

```text
MAC               IP              Name           Ort          VLAN Info
3A:00:00:00:0A:01 192.168.30.120  handy-gast     ap2 2g       30   gast -60 dBm 154 Mbit/s seit 02:27:52
02:00:00:00:0C:01 192.168.30.50   drucker        sw1 ether7   30
```

**Ort** ist der Port, an dem das Gerät wirklich hängt, nicht jeder Trunk auf dem Weg. „N MACs am Port“ heißt: Dort hängt
noch ein Switch oder Hypervisor. „nur ARP/Lease“ heißt: Das Gerät ist bekannt, war aber zuletzt still.

Im Browser geht dasselbe mit dem Reiter **Suche** im cfm-Monitor: WebFig des Managers öffnen, Lesezeichen „cfm“ →
„cfm-Monitor“ (Benutzer der Gruppe `full`). Dort führt ein Klick auf Port, AP oder VLAN gleich zur nächsten Suche.

### 8.9 Benachrichtigungen

Trägst du in `global.rsc` unter `notify` eine Adresse ein (`url`), meldet der Manager Störungen per HTTP-POST. Jede
Störung meldet er einmal, wenn sie beginnt, und einmal, wenn sie vorbei ist. Kommt eine Meldung nicht an, versucht er es
beim nächsten Tick erneut. Probe: `$cfmNotify test=yes`.

| `ev` | Wann |
|---|---|
| `apply` | ein Gerät konnte eine Version nicht anwenden oder ist zurückgerollt |
| `silent` | ein Gerät hat sich seit `notify.stale` nicht gemeldet |
| `wlan` | ein AP erreicht den CAPsMAN nicht |
| `bpdu` | ein Port ist gesperrt, weil dort ein Switch hängt |
| `update` | ein RouterOS-Update ist gescheitert oder hat das Fenster verpasst |
| `ros` | es gibt eine neuere RouterOS-Version, und mindestens ein Gerät hat sie noch nicht |
| `tls` | ein Zertifikat läuft bald ab oder ließ sich nicht erneuern |
| `license` | die Lizenz des Managers (CHR) läuft ab |
| `onboard` | eine Aufnahme ist gescheitert oder wartet auf dich |
| `primary`, `primary-tick` | nur vom Backup-Manager: der Primary ist nicht erreichbar oder arbeitet nicht mehr |
| `dnsreq` | ein Client hat sich eine gesperrte Domain freigeschaltet (10.1), direkt vom Router |

Der Inhalt ist JSON:

```json
{"site":"Haus","host":"ap1","device":"ap1","ev":"apply","state":"on","level":"error","key":"apply:ap1",
 "text":"Haus: ap1 - cfm-NTF092 Apply-Fehler: failed …","time":"2027-01-10 12:00:00"}
```

`text` (auch als `message`) ist fertig zum Anzeigen, `state` ist `on`, `off` oder `once`. `level` ist `error`,
`warning`, `action` (du musst etwas tun) oder `info`. Mit `key` ordnest du das `off` dem `on` zu, etwa um eine Aufgabe
zu schließen.

* `stale` muss länger sein als `interval`, sonst gelten Geräte zwischen zwei Läufen als stumm.
* Die Werte in `ev` ändern sich nie. `dnsreq` bringt zusätzlich `domain`, `client`, `result` (`allowed`, `extended`,
  `denied`) und `until` (Ende als Unixzeit) mit, `ros` die Version in `ver`.
* Der Manager muss die Adresse erreichen. Für `ros` braucht er außerdem Zugang zu `upgrade.mikrotik.com`.
* Einrichtung in Home Assistant: [home-assistant.md](home-assistant.md#7-benachrichtigungen-von-cfm). Zum Ausprobieren
  schreibt `tools/chr-lab/notify-sink.py <port> <datei> --bind 0.0.0.0` alles mit.

---
## 9. WLAN planen und betreiben

Dieses Kapitel führt vom Aufbau über die Kanalplanung bis zum Alltag. Die Schlüssel in `wifi.rsc` stehen gesammelt in
4.4. Begriffe wie Band, Kanalbreite, DFS oder Roaming erklärt [19.6](#196-wlan-bänder-kanäle-roaming) für alle, die
damit neu anfangen.

### 9.1 So ist das WLAN aufgebaut

**Ein Gerät steuert alle APs.** Es hat die Rolle `capsman`. Von dort bekommen die APs SSIDs, Passphrasen, Kanäle und
Sendeleistung. Die Clients kommen direkt am AP ins richtige VLAN, ihr Verkehr läuft nicht über das steuernde Gerät. Hat
es eigene Radios, senden sie mit `capsmanRadios="yes"` im Hostfile mit.

**Jede SSID führt in ihr VLAN.** Die `master`-SSID sendet auf allen Bändern, weitere SSIDs nur auf denen, die du unter
`bands` nennst. Mit PPSK führen mehrere Passphrasen an einer SSID in verschiedene VLANs (4.4).

**Fällt der CAPsMAN aus, sendet die wichtigste SSID weiter.** Jeder AP hat eine lokale Kopie der `master`-SSID und nimmt
sie nach etwa 10 Sekunden selbst in Betrieb. Weitere SSIDs mit `fallback="yes"` folgen nach etwa 30 Sekunden, z.B. das
WLAN für IoT-Geräte. Ist der CAPsMAN wieder da, übernimmt er von allein. In dieser Zeit fehlt das schnelle Roaming
zwischen den APs, und auf einem DFS-Kanal bleibt 5 GHz mindestens eine Minute still. `$cfmStatus` zeigt `WLAN lokal`.

**Kanäle** wählt der CAPsMAN aus dem Vorrat unter `channels`, sobald ein AP sich verbindet, und zur Uhrzeit in
`reselect` neu. Für ein ruhiges Netz legst du sie besser je AP fest (`radios`), wie im nächsten Abschnitt beschrieben.

**Nach Änderungen am CAPsMAN:** Kommt eine SSID dazu oder ändert sich ein fester Kanal, behalten die APs den alten
Stand, bis der CAPsMAN ihre Radios neu einrichtet. Er meldet sie dann als veraltet (`CAP-Radio … veraltet`). Starte dort
zu einer ruhigen Zeit das Skript `cfm-reprov`. Es geht die betroffenen APs nacheinander durch, jeder ist etwa 3 Sekunden
weg:

```
/system/script/run cfm-reprov         # nur veraltete APs
/system/script/run cfm-reprov-all     # alle, z.B. nach dem Umschalten von MLO
```

### 9.2 Kanäle planen

Ein guter Kanalplan wägt vier Dinge ab:

* **Reichweite:** Auf manchen Kanälen darf ein AP viel lauter senden als auf anderen.
* **Tempo:** Ein breiter Kanal überträgt mehr, belegt aber auch mehr vom Band.
* **Störungen** durch fremde Netze und durch deine eigenen APs, wenn sie sich hören.
* **DFS:** Auf vielen 5-GHz-Kanälen muss ein AP vor dem Senden auf Radar horchen und bei Radar den Kanal wechseln.

**Die 5-GHz-Bereiche in der EU** (`country=Germany`)

| Kanäle | Frequenz (MHz) | höchstens (EIRP) | DFS | Geeignet für |
|---|---|---|---|---|
| 36–48 | 5180–5240 | 23 dBm | nein | der einfache Normalfall, ein Kanal mit 80 MHz |
| 52–64 | 5260–5320 | 23 dBm | ja, 1 min | weiterer Kanal mit 80 MHz innen |
| 100–112 | 5500–5560 | 30 dBm | ja, 1 min | viel Reichweite, z.B. am Rand oder außen |
| 116–128 | 5580–5640 | 30 dBm | ja, 10 min (Wetterradar) | besser meiden |
| 132–140 | 5660–5700 | 30 dBm | ja, 1 min | schmale Kanäle (bis 40 MHz) |
| 149–165 | 5745–5825 | 14 dBm | nein | nur, wo ein AP absichtlich leise sein soll |

6 GHz erlaubt 23 dBm ohne DFS, verlangt WPA3 und reicht kaum durch Wände. Auf 2,4 GHz sind die Kanäle 1, 6 und 11 mit 20
MHz die sichere Wahl.

**So gehst du vor:**

1. **Ausgangslage ansehen.** `$cfmChannels` zeigt je AP Kanal und Leistung, live vom CAPsMAN (`*`). Die Spalte `dBm`
   rechnet vor: `24+6=30` heißt 24 dBm am Anschluss, 6 dB Antennengewinn, 30 dBm abgestrahlt. Schalte fremde alte Netze
   ab, die ohnehin wegsollen, und warte nach dem letzten WLAN-Release etwa 5 Minuten.
2. **Messen.** `$cfmWifiScan band=5` lässt jeden AP der Reihe nach horchen. Dabei verlässt er seinen Kanal, die Clients
   wechseln kurz zum Nachbarn, also nicht zur Hauptzeit. Mit DFS-Kanälen dauert es einige Minuten länger, weil der Scan
   wartet, bis jeder AP wieder sendet.
3. **Entscheiden.** Der Vorschlag kommt in zwei Fassungen, „wide“ und „robust“ (9.4).
4. **Übernehmen.** Im cfm-Editor per Knopf: Er ändert nur das gemessene Band und lässt den alten Eintrag als Kommentar
   stehen. Sonst kopierst du die Zeile `"radios"=…` von Hand nach `wifi.rsc`. Dann Release, Ringe durchlaufen lassen, am
   CAPsMAN `cfm-reprov`.
   Nennt der Vorschlag einen Kanal, der nicht in `channels` steht (mit `all=yes`), ergänze ihn dort unter `freq`.
5. **Prüfen.** `$cfmChannels` soll alle APs auf dem neuen Plan zeigen und nicht vor gleichen Kanälen warnen. DFS-Kanäle
   senden erst nach der Wartezeit. Geh danach einmal mit dem Handy durch die Randbereiche.
6. **Beobachten.** Springt ein AP in den nächsten Tagen von seinem Kanal, hat er Radar erkannt. Passiert das öfter, gib
   ihm Kanal 36–48.

**Faustregeln**

* Ein AP am Rand (Garten, Einfahrt, Garage) gehört auf 100–112 oder 36–48, nie auf 149–165.
* Höchstens ein AP je Bereich auf DFS, dann fangen die Nachbarn seine Clients auf, während er horcht.
* Drei APs, die sich hören, bekommen mit 80 MHz keine drei getrennten Kanäle ohne Wetterradar. Einer bekommt 40 MHz.
  Verschiedene Breiten stören das Roaming nicht.
* Mehr Leistung am AP verbessert den Empfang am Handy, nicht umgekehrt: Das Handy sendet weiter leise. Den Erfolg siehst
  du an der Rate vom AP zum Client (`tx-rate`), kaum am Signal, das der AP meldet.
* Kann ein Radio weniger als erlaubt (z.B. hAP ax²: 18 dBm), trag das als `txPower` ein. Sonst rechnet der Vorschlag mit
  Reserven, die es nicht gibt.

### 9.3 Scan und Vorschlag lesen

```
$cfmWifiScan band=5                # 5 GHz messen und vorschlagen, ohne band= 2,4 GHz
$cfmWifiScan band=5 host=ap2       # nur einen AP neu messen
$cfmWifiScan data=yes              # letzte Messung noch einmal auswerten, ohne zu scannen
$cfmWifiScan band=5 all=yes        # alle in der EU erlaubten Kanäle zulassen, nicht nur die aus channels
```

Die Ausgabe nennt je AP die fremden Netze mit dem stärksten Signal, welche eigenen APs sich hören, und die Leistung vor
dem Scan. Darunter stehen der aktuelle Plan und die Vorschläge mit ihren **Kosten**. Das ist eine Punktzahl für
Störungen und Nachteile, je kleiner, desto besser. Die Einheit spielt keine Rolle, vergleichen kannst du nur Pläne aus
derselben Messung.

```text
Aktuell:          Kosten 200 ap1=5180/80 ap2=5200/80 cm1=5500/80
Vorschlag wide   Kosten 40  ap1=5220/40 ap2=5180/40 cm1=5500/80
  Anteile: fremde Netze 0, eigene APs 0, DFS 0, Leistung 0, Breite 40
  wifi.rsc: "radios"={"ap1"={"2"="2462";"5"="5220/40"};"ap2"={…};"cm1"={…}}
Vorschlag robust Kosten 0   …
```

Hier senden ap1 und ap2 heute auf demselben Bereich. Der Vorschlag trennt sie, dafür mit halber Breite.

* Für 2,4 GHz gibt es drei Vorschläge für die Kanalsätze 1/6/11, 1/5/9/13 und 1/5/9.
* Hört ein AP gar nichts, seine Nachbarn aber schon, rechnet cfm mit deren Messung und weist darauf hin. Miss ihn dann
  noch einmal einzeln.
* Gemessen wird am AP, nicht beim Client, und die Auslastung fremder Netze ist nicht bekannt. Nimm den Vorschlag als
  guten Startpunkt und vergleiche nach ein paar Tagen.
* Wie die Kosten entstehen: 9.10.

### 9.4 Breit oder robust?

Beide Vorschläge rechnen gleich, nur die Kanalbreite bewerten sie verschieden:

| | „wide“ | „robust“ |
|---|---|---|
| Ziel | viel Tempo je AP | die eigenen APs stören sich nicht |
| Breite | so breit wie möglich | nur, wenn es sonst nichts kostet |
| Eigene APs, die sich hören | dürfen sich überlappen, wenn die Breite das aufwiegt | überlappen nie, falls möglich |
| Typisches Ergebnis | 80 MHz, wo Platz ist | schmalere Kanäle, öfter DFS |

* **Steht bei „wide“ unter „eigene APs“ mehr als 0,** teilen sich deine APs Sendezeit. Hören sie sich stärker als etwa
  −70 dBm, nimm „robust“. Bei −85 dBm fällt es kaum ins Gewicht.
* **Viele Clients, Telefonate, Videokonferenzen:** „robust“. **Wenige Clients mit großen Datenmengen:** „wide“.
* **Steht bei „robust“ unter „DFS“ deutlich mehr,** ist das der Preis für getrennte Kanäle.
* **Sind beide gleich,** ist genug Platz für volle Breite ohne Überlappung.

Vergleiche die Anteile ohne „Breite“, nicht die Summen: Nur „wide“ zählt die Breite mit. Im Zweifel „robust“, wechseln
kostet nur ein Release.

### 9.5 Andere Funknetze auf 2,4 GHz

Zigbee, Thread, Bluetooth und manche Lampen funken im selben Band, der Scan sieht sie aber nicht. Trag sie in `wifi.rsc`
ein, dann rechnet der Vorschlag sie mit. Ein Release brauchst du dafür nicht:

```
"others"={
  "zha"={"type"="zigbee";"ch"=25;"near"="ap1"};
  "thread"={"type"="thread";"ch"="auto";"near"="ap2,ap3"};
  "lampen"={"type"="milight-rgbw"}
}
```

* **`type`:** `zigbee`, `thread`, `milight-rgbw`, `milight-cct`, `milight-rgbcct`, `ble` (Bluetooth Low Energy) oder
  `bt` (klassisches Bluetooth).
* **`ch`:** Kanal 11 bis 26 oder `"auto"`, dann schlägt cfm zu jedem WLAN-Plan den passenden Zigbee- oder Thread-Kanal
  vor.
* **`near`:** die APs in der Nähe des Senders, etwa bis 5 m oder im selben Raum. Gemeint ist der Koordinator, nicht die
  einzelnen Lampen und Sensoren.
* **`energy`** (optional): vom Koordinator gemessene Belegung je Kanal, `"energy"={"11"=-82;"12"=-75}` in dBm oder
  Prozent.
* **`w`** (optional): eigenes Gewicht von 1 bis 200 statt des Standards aus 9.10, wenn ein Netz mehr oder weniger stört.

`$cfmCheck` warnt, wenn ein fester WLAN-Kanal einen festen Zigbee-Kanal überdeckt.

**Wo die Werte stehen.** `tools/rf-others.py` und der Wizard („Alle Optionen“) lesen sie ein und bauen die fertige
Zeile:

| System | Kanal | Belegung je Kanal | `rf-others.py` |
|---|---|---|---|
| Zigbee2MQTT | Einstellungen → Erweitert, oder `configuration.yaml` | – | `--z2m configuration.yaml` |
| ZHA (Home Assistant) | Zigbee → Konfigurieren | in der heruntergeladenen Diagnose | `--zha <diagnose>.json` |
| OpenThread Border Router | `ot-ctl channel` | `ot-ctl scan energy 300` | `--ot <ausgabe>.txt` |
| Hue, IKEA, deCONZ … | in deren App | – | von Hand |

* **Zigbee-Kanal wechseln ist mühsam,** viele Geräte müssen danach neu angelernt werden. Richte eher das WLAN danach.
  Für Zigbee auf 24 bis 26 passen die WLAN-Kanäle 1, 5 und 9, für 25 und 26 auch 1, 6 und 11.
* **Halte 1 bis 2 m Abstand** zwischen Koordinator und AP. Sonst übertönt der AP ihn auch auf einem freien Kanal.

### 9.6 Clients zum richtigen AP bringen

Ob ein Handy den AP wechselt, entscheidet das Handy. Viele bleiben zu lange an einem entfernten AP hängen, und dann ist
das WLAN dort langsam, obwohl daneben ein guter AP steht. cfm kennt drei Mittel, je Band einstellbar:

| Mittel | Was passiert | Schlüssel |
|---|---|---|
| **Vorschlagen** | liegt ein Client eine Weile unter der Schwelle, schickt ihm der AP eine Liste besserer APs. Viele Clients folgen, manche ignorieren sie | `threshold`, `after`, `count`, `period` |
| **Abweisen** | ein zu schwacher Client darf sich gar nicht erst anmelden | `join`, auf Bändern ohne `join`/`drop` `minSignal` |
| **Trennen** | bleibt er zu lange zu schwach, trennt ihn der AP | `drop`, `hold` |

```
"steer"={
  "2"={"threshold"=-78;"after"="10s";"join"=-86;"drop"=-90;"hold"="2m"};
  "5"={"threshold"=-74;"after"="10s"};
  "6"={"threshold"=-72;"after"="10s";"join"=-65;"drop"=-74;"hold"="60s"}
};
"minSignal"=-80
```

So sieht es in einem Wohnhaus mit fünf APs gut aus, ein brauchbarer Anfang für eigene Versuche.

* **Fang vorsichtig an:** erst nur Vorschläge, dann Abweisen am Rand, zuletzt Trennen.
* **`join` einige dB über `drop`,** sonst meldet sich ein Client am Rand immer wieder an und ab.
* **2,4 GHz ist der Rand:** Hier großzügig bleiben, sonst fliegen Geräte raus, die keinen besseren AP haben. Unter etwa
  −90 dBm kommen ohnehin kaum noch Daten durch.
* **Änderungen bündeln.** Jede neue Schwelle prüft alle Verbindungen des Bands neu, alle Clients sind kurz weg.
* `kick` trennt nach vergeblichen Vorschlägen, wirkt aber bei Clients mit schnellem Roaming nicht. Nimm dafür `drop`.
* SSIDs in einem VLAN mit `isolate` sind von `join` und `drop` ausgenommen, dort gilt `minSignal`.

**Nachsehen, was passiert.** Schalte am CAPsMAN das ausführliche WLAN-Log ein (`global.rsc`
`"wifiDebug"={"<capsman>"=50000}`, Release) und filtere es:

```
/log/print where buffer=cfmwdebug and message~"transition"
```

`all 3 transition requests sent` heißt: drei Vorschläge geschickt, der Client ist geblieben. Setze `count` für Tests auf
eine Zahl. Schalte das Log danach wieder aus.

**Bekannte Fälle**

* **Samsung-Handys ignorieren Vorschläge:** Nach vielen erfolglosen Vorschlägen schaltet One UI sie für diese SSID ab.
  Zu finden unter WLAN → Intelligentes WLAN → Connectivity Labs → „Enhanced Wi-Fi compatibility“. Dort ausschalten und
  neu verbinden. Lass `count` deshalb begrenzt.
* **Umstellung auf reines WPA3** (`"sec"="wpa3-psk";"pmf"="required"`): Prüf vorher am CAPsMAN unter
  `/interface/wifi/registration-table print detail`, wer sich schon per WPA3 anmeldet (`auth-type`). Geräte, die nur
  WPA2 können, verschwinden danach ohne Log-Eintrag. Linux fragt einmal nach dem Passwort.
* **Sehr alte Geräte am Rand:** Aktuelle MikroTik-APs können das alte 802.11b nicht mehr. Ein alter Router damit wirkte
  am Rand ein paar dB weiter.

**Messen am Rand:** Miss beide Richtungen. Der AP zeigt in seiner Tabelle, wie gut er den Client hört, eine App auf dem
Handy, wie gut es den AP hört. Erst zusammen siehst du, wo die Verbindung abreißt. Miss an mehreren Tagen, bevor du
Schwellen lockerst: Nasses Laub oder Personen im Weg ändern viel.

### 9.7 Clients und Roaming ansehen

Der **cfm-Monitor** zeigt im Browser, wer an welchem AP hängt und wie jemand zwischen den APs wechselt:

1. Lesezeichen „cfm“ einrichten wie für den Editor (8.1).
2. WebFig des CAPsMAN öffnen, Lesezeichen anklicken, anmelden (Leserecht genügt), „cfm-Monitor“ wählen.

Oben steht je AP eine Kachel mit seinen Clients, darunter eine Zeitleiste mit einer Zeile je Client: Die Farbe ist der
AP, die Linie das Signal, ▼ ein Wechsel. Aufgezeichnet wird, solange die Seite offen ist, und bis zu 24 Stunden im
Browser behalten. Für einen Roaming-Test lässt du sie beim Durchlaufen des Hauses offen, Abfrage alle 5 Sekunden. Ein
Klick auf einen Namen vergibt einen eigenen.

### 9.8 SSIDs ein- und ausschalten

Eine SSID, die selten gebraucht wird, kostet auf jedem Kanal Sendezeit, auch wenn niemand sie nutzt. Mit `switch` wird
sie schaltbar:

```
"guest"={"ssid"="Gast";"vlan"=40;"bands"="2,5";"switch"="off";"autoOff"="50h"}
```

`"off"` ist der Grundzustand. Am CAPsMAN gibt es dann zwei Skripte je SSID, andere SSIDs merken vom Schalten nichts:

```
/system/script/run cfm-ssid-guest-on
/system/script/run cfm-ssid-guest-off
```

* `autoOff` schaltet nach dieser Zeit von selbst wieder ab, spätestens 10 Minuten danach.
* Der Zustand überlebt Releases und Neustarts. Neue APs senden die SSID anfangs bis zu 10 Minuten, auch wenn sie aus
  ist.
* Im lokalen Betrieb ohne CAPsMAN sendet eine SSID mit `fallback="yes"` unabhängig vom Schalter.
* Aus Home Assistant heraus: 11.2.

### 9.9 Den CAPsMAN umziehen

Die Steuerung des WLANs kann auf jedes Gerät wandern, das die Manager erreichen. Die APs erfahren den neuen Ort über ihr
Manifest und überbrücken den Wechsel mit ihrer lokalen `master`-SSID:

1. Rolle umtragen: `/file/edit cfm/meta/inventory.rsc contents`. Gib dem neuen Gerät die Rolle `capsman` und nimm sie dem
   alten, beides in einem Schritt, danach `$cfmManifests`. Genau ein Gerät darf sie haben, sonst lehnt `$cfmCheck` ab. Hat
   sie keines, behalten alle Geräte ihr bisheriges Manifest (`cfm-MGR073`).
2. Den neuen CAPsMAN anwenden lassen und ihm die Passphrasen geben: `$cfmPush host=<gerät>`, `$cfmSecretPush
   host=<gerät>`.
3. Die APs und das alte Gerät anstoßen: `$cfmPush ring=<n>`.
4. Prüfen: `$cfmChannels`, und am AP zeigt `/interface/wifi/cap/print` unter `current-caps-man-identity` den neuen
   Namen.

`capsmanRadios` wandert nicht mit: Nimm den Schalter beim alten Gerät heraus und setze ihn beim neuen.

### 9.10 So rechnet der Vorschlag

Für alle, die einen Vorschlag nachvollziehen wollen.

**Gewicht eines Signals:** dBm + 95, mindestens 0. Ein Netz mit −60 dBm zählt 35, eines mit −95 dBm nichts.

**2,4 GHz.** Für jeden AP und jeden Kanal zählt cfm die gehörten Netze zusammen: Gewicht mal Überlappung. Bei gleichem
Kanal zählt die Überlappung 4, je Kanal Abstand einen weniger, ab vier Kanälen Abstand 0. Eigene APs, die sich hören,
zählen doppelt. Dazu kommen die Funknetze aus `others`, an den APs aus `near` voll, sonst zu einem Drittel (Zigbee und
Thread 60, Milight 30 je Frequenz, BLE 20). Bis 6 APs prüft cfm alle Kombinationen, darüber sucht es schrittweise.

*Beispiel:* ap1 hört ein fremdes Netz auf Kanal 6 mit −60 dBm, das ist Gewicht 35. Auf Kanal 5 stört es mit 35 × 3 =
105, auf Kanal 1 gar nicht.

**5 und 6 GHz.** Hier zählen Kanal und Breite zusammen als Block:

| Anteil | Kosten |
|---|---|
| Fremde Netze | Gewicht, wenn sie unseren Hauptkanal überdecken, sonst halb und nur für den überlappten Teil |
| Eigene APs | wie fremde, aber doppelt |
| DFS | 20 je Block, 60 mit Wetterradar. Nur an APs, die beim Ausfall des CAPsMAN allein senden, denn dort zählt die Wartezeit |
| Leistung | 3 je dB, das ein AP unter seiner besten Möglichkeit bleibt. Ist unklar, ob er mehr kann, nur 1 je dB |
| Breite | nur bei „wide“: 20 je Halbierung gegenüber der größten Breite |

Die Suche beginnt beim heutigen Plan. Ein Vorschlag ist deshalb nie schlechter als er. Messwerte liegen in
`cfm/state/wifiscan.json`.

---
## 10. Netzdienste und Fernzugang

### 10.1 DNS: Sperren ansehen und freischalten

Mit `adlists` in `dns.rsc` (4.8) sperren die Router Werbung und Tracker für das ganze Netz. Funktioniert deshalb eine
Seite nicht, gibt es drei Wege:

* **Dauerhaft für alle:** die Domain in `dns.rsc` unter `allow` eintragen und releasen.
* **Nachsehen, was gesperrt wird:** im Lesezeichen cfm-DNS mit deinem Admin-Benutzer. Oder im Terminal des Routers mit
  `/log/print where buffer=cfmdns`: Steht hinter `done query` nur der Name ohne Antwort, war die Abfrage gesperrt.
* **Der Nutzer selbst, für ein paar Stunden,** mit der Selbstbedienung.

**Selbstbedienung einrichten**

1. In `dns.rsc`: `"self"={"zones"={"lan"};"hours"=2;"deny"={"tracker.example"}}`. `zones` sind die Zonen, deren Nutzer
   freischalten dürfen, `deny` die Domains, die nie jemand freischalten darf.
2. `$cfmRelease`.
3. `$cfmSecret key=user.dns value="…"`, ein gemeinsames Passwort für alle Nutzer. Mit `$cfmSecretPush` gilt es sofort.

**Besser mit https.** Ohne Weiteres geht das Passwort unverschlüsselt durchs Netz. Hast du Zertifikate eingerichtet
(11.9), ergänze in `self` `"name"="dns";"addr"="192.168.20.1"`. `addr` ist die Adresse des Routers im Netz der Nutzer,
bei VRRP das Gateway. Trag den Namen `dns.<domain>` mit deinen Routern beim Signer unter `extra_names` ein und leg beim
DNS-Anbieter seinen CNAME an. Sobald das neue Zertifikat da ist, schalten die Router auf https um.

**Das gibst du den Nutzern:**

1. Die Datei `tools/editor/install.html` einmal öffnen und den Knopf „cfm“ in die Lesezeichen-Leiste ziehen.
2. `https://dns.<domain>/` öffnen (ohne https die Adresse des Gateways), Lesezeichen anklicken, „cfm-DNS“ wählen, als
   `dns` anmelden.
3. Unter **Gesperrt** steht, was zuletzt für das eigene Gerät gesperrt wurde. „Freischalten anfragen“ wirkt sofort, für
   zwei Stunden. Kürze den Namen auf die Hauptdomain (`ads.beispiel.de` → `beispiel.de`), wenn alles davon frei sein
   soll. Danach die Seite neu laden.

**Gut zu wissen**

* Eine Freischaltung gilt für alle im Netz, und auch auf den anderen Routern bei VRRP.
* Du bekommst jede als Meldung (`dnsreq`, 8.9). Als Admin kannst du sie im Lesezeichen dauerhaft machen oder löschen.
  Dauerhafte gelten nur auf diesem Router, übernimm sie nach `allow`. Jeder Apply erinnert dich daran.
* Browser mit „DNS über HTTPS“ gehen am Router vorbei. Dort wirkt weder die Sperre noch die Freischaltung.
* Mit dem gemeinsamen Benutzer lässt sich mehr lesen, als das Lesezeichen zeigt. Gib das Passwort nur an Leute, denen du
  das zutraust, und nimm keine Gäste-Zone dazu (Kapitel 13).

### 10.2 Freigaben für Cloud-Geräte ermitteln

Ein IoT-Gerät soll ins abgeschottete VLAN, braucht aber seine Cloud. Statt der ganzen Zone das Internet zu öffnen,
findest du heraus, wohin es will, und gibst ihm genau das frei:

1. **Mitschneiden.** Starte das Gerät dabei einmal neu und bediene es, auch die Anmeldung in der App:
   ```
   $cfmSniff host=<router> lease=<name> duration=2h
   ```
   Danach liegt die Datei unter `cfm/sniff/` auf dem Manager.
2. **Auswerten** auf deinem Rechner. Das Werkzeug zeigt Namen und Verbindungen und schlägt eine Liste vor:
   ```bash
   tools/pcap-targets.py <datei> --mac <MAC> --leases site/leases.rsc --list pv-cloud
   ```
   Fasse viele Namen einer Domain zusammen: `"*.example.com:tcp/443,8883"`.
3. **Eintragen:** die Liste in `global.rsc` unter `allow`, dann `"allow"={"*pv-cloud"}` an der Lease des Geräts.
   Release.
4. **Prüfen:** Unter `/ip/firewall/address-list/print where list~"cfm-allow-pv-cloud"` füllt sich die Liste, sobald das
   Gerät Namen abfragt. Bleibt sie leer, fragt es einen anderen DNS-Server. Dann helfen nur feste Adressen.

`$cfmSniff` sieht nur Verkehr, der durch den Router läuft. Verkehr innerhalb eines VLANs, den der Switch-Chip direkt
weiterleitet, bekommst du mit `mirror=<port>` dazu.

### 10.3 Der Internet-Router steht im LAN

In vielen Häusern steht der Internet-Router (z.B. eine Fritz!Box) im selben Netz wie die Clients. Das geht mit cfm, hat
aber eine Eigenheit.

**Normalfall:** Die Clients behalten ihn als Gateway. Trag am VLAN `"dhcpGw"=1` ein (Host-Anteil des Internet-Routers).
Er braucht statische Routen zu deinen anderen VLANs mit dem cfm-Router als nächstem Schritt, bei VRRP dessen gemeinsamer
Adresse. Fällt er aus, sind allerdings auch die Wege zu den internen Netzen weg.

**Alternative:** Die Clients nehmen den cfm-Router als Gateway. Das klappt ohne Weiteres nicht:

```text
hin:    Client → cfm-Router → Internet-Router → Internet
zurück: Internet → Internet-Router → Client            (direkt, am cfm-Router vorbei)
```

Der cfm-Router sieht nur den Hinweg, hält die Verbindung für defekt und verwirft sie. Setze deshalb am VLAN:

```
"20"={"name"="LAN";"zone"="lan";"gw"=2;"dhcpGw"=1;"asymRouting"="internet"}
```

Dann prüft der Router Verkehr ins Internet nicht mehr auf Zusammenhang, alles andere schon. Ohne Internet-Router
erreichen diese Clients weiter die internen Netze.

* **Netze hinter dem Internet-Router,** z.B. sein VPN zu einem anderen Standort, nimmst du mit in die Liste:
  `"asymRouting"={"internet";"192.168.99.0/24"}`.
* **Kein NAT** für diese Zone ins Internet, das geht hier nicht zusammen. `$cfmCheck` warnt.
* **Welche Clients das nutzen,** entscheidet ihr Gateway. Lass `dhcpGw` weg, dann bekommen alle DHCP-Clients den
  cfm-Router. Oder lass es stehen und stell einzelne Geräte von Hand um.
* **Für diesen Verkehr prüft der Router nichts:** Die Umleitung der Zeitabfragen (`ntp`) greift ins Internet nicht, und
  `limit` bremst nur den Upload.
* Portfreigaben und Kindersicherung am Internet-Router funktionieren weiter, er sieht die echten Adressen.
* **Sauberer** ist auf Dauer ein eigenes kleines VLAN nur für den Internet-Router. Dann ist der cfm-Router für alle das
  Gateway, und dieser Schalter entfällt.

### 10.4 Fernzugang für Admins mit WireGuard

Ein Tunnel von deinem Laptop zum cfm-Router. Du bekommst dieselben Rechte wie ein Gerät im Management-VLAN.

1. **Laptop** (Linux mit NetworkManager): `tools/wg-client-setup.sh genkey` gibt deinen öffentlichen Schlüssel aus.
2. **`wireguard.rsc`:** ein eigenes Subnetz, das in keinem VLAN vorkommt, und dich als Peer eintragen:
   `"net"="192.168.250.0/24";"peers"={"laptop"={"pubkey"="…";"addr"=10}}`. Release, bis der Router es hat.
3. **Portfreigabe:** Steht ein Internet-Router davor, leite dort den UDP-Port `listenPort` auf den cfm-Router, bei VRRP
   auf dessen gemeinsame Adresse.
4. **Verbinden:**
   ```bash
   tools/wg-client-setup.sh connect --name cfm-mgmt --endpoint <öffentliche-adresse>:<listenPort> \
     --server-pubkey <schlüssel-des-routers> --address 192.168.250.10/32 \
     --allowed-ips 192.168.250.0/24,192.168.10.0/24
   nmcli connection up cfm-mgmt
   ```
   Den öffentlichen Schlüssel des Routers zeigt dort `/interface/wireguard/print`.

* `--allowed-ips` sind das Tunnelnetz und die Netze, die du erreichen willst. Fass sie eng, sonst leitet der Laptop auch
  dein lokales Netz in den Tunnel.
* Alle Router eines Standorts haben denselben Schlüssel. Wechselt bei VRRP der aktive Router, steht der Tunnel nach etwa
  15 Sekunden wieder.
* Einen eigenen Schlüssel statt des erzeugten setzt du mit `$cfmSecret key=wg.admin value=…`.

### 10.5 Zwei Standorte koppeln

Zwei Netze mit je einem eigenen Manager verbinden sich über einen WireGuard-Tunnel zwischen ihren Routern. Die VLANs der
beiden Standorte dürfen sich nicht überschneiden, und jeder braucht einen öffentlichen Namen.

An Standort A steht in `wireguard.rsc`, an B spiegelbildlich:

```
"self"={"name"="a";"ddns"={"type"="dyndns2";"url"="https://update.dedyn.io/nic/update";"name"="a-wan.example.net"}};
"sites"={"b"={"pubkey"="<öffentlicher Schlüssel von B>";"endpoint"="b-wan.example.net:13232";
              "nets"={"192.168.99.0/24"};"domain"="b.example.net";"dns"="192.168.99.2"}}
```

Der andere Standort ist damit eine Zone wie jede andere. In der Policy legst du fest, was er hier darf (`"b"="lan"`) und
wohin deine Netze dürfen (`"lan"="*wan,b"`).

**Schritt für Schritt, an beiden Standorten:**

1. **DynDNS** unter `self.ddns` eintragen. `type="cloud"` nutzt den kostenlosen Dienst von MikroTik ohne Zugangsdaten,
   `dyndns2` einen eigenen Anbieter mit `$cfmSecret key=ddns.auth value="user:passwort"`. Am Internet-Router den
   UDP-Port 13232 auf den cfm-Router leiten.
2. **Den anderen Standort ohne `pubkey` eintragen,** Policy ergänzen, releasen. cfm legt alles an, leitet aber noch
   nichts um. `$cfmShow host=<router>` zeigt jetzt den eigenen öffentlichen Schlüssel (`wgsitepub`).
3. **Schlüssel austauschen:** den der Gegenseite als `pubkey` eintragen, releasen. Der Tunnel steht, sobald beide Seiten
   so weit sind, spätestens nach zwei Minuten.
4. **Clients, deren Gateway der Internet-Router ist,** brauchen dort eine Route zu den Netzen des anderen Standorts.
   `$cfmShow` nennt sie fertig.

**Gibt es schon ein VPN zwischen den Internet-Routern,** trag vorübergehend `"via"="wan"` dazu. Dann funktionieren die
Namen des anderen Standorts schon vor dem Umzug. Nach Schritt 3 schaltest du das alte VPN ab, gleich danach.

**Domains:** Beide Standorte brauchen verschiedene Domains, die eine darf unter der anderen liegen (`b.example.net` unter
`example.net`). Was ein Standort dann in seiner eigenen Domain nicht kennt, fragt er bei seinem Internet-DNS nach.

**Prüfen:** `/interface/wireguard/peers/print` zeigt unter `last-handshake`, ob der Tunnel lebt. Namen des anderen
Standorts lösen die Router über den Tunnel auf. Seine Verwaltung (Management-VLAN) ist bewusst nicht erreichbar.

### 10.6 IPv6 einschalten

cfm gibt ausgewählten VLANs IPv6 und schützt sie nach derselben Policy wie IPv4.

1. **Präfix.** Hast du ein festes, trag es in `global.rsc` ein: `"ipv6"={"prefix"="2001:db8:5::/48"}`. Der
   Internet-Router braucht dann eine Route für dieses Präfix zum cfm-Router, der cfm-Router im Hostfile `gw6` für die
   Gegenrichtung. Bekommst du es vom Provider, bleibt `prefix` leer, und das Hostfile des Routers bekommt `"wan"={…;"dhcp6"="yes"}`. Der
   Internet-Router muss dann Präfixe an andere Router weitergeben (Fritz!Box: IPv6-Einstellungen im Heimnetz,
   DHCPv6-Server, „IA_PD“).
2. **Interne Adressen** (empfohlen): ein zufälliges /48 unter `"ula"`:
   ```bash
   printf 'fd%s:%s%s:%s%s::/48\n' $(openssl rand -hex 5 | sed 's/../& /g')
   ```
   Damit haben die Router feste interne Adressen, und die Clients fragen ihren DNS auch über IPv6.
3. **VLANs einschalten:** `"ipv6"="yes"` in `vlans.rsc`. Das Netz bekommt die VLAN-ID als Nummer, VLAN 20 wird
   `…:20::/64`. Ist das Präfix klein (z.B. `/56`), vergib eigene Nummern: `"ipv6"="3a"`.
4. `$cfmCheck`, `$cfmRelease`.

**Firewall.** Es gilt dieselbe Policy. `wan` meint auch hier nur das Internet, nicht private Netze hinter dem
Internet-Router. In Freigabelisten zählen Namen, IPv4-Adressen gelten nur für IPv4.

**Grenzen**

* Bei VRRP macht nur Router 1 IPv6. Fällt er aus, bleibt IPv4.
* VLANs mit `isolate` können kein IPv6. Feste Leases, Namen und Freigaben je Gerät gibt es nur für IPv4.
* **Gäste und ein Internet-Router im LAN:** Kommt das Präfix vom Provider, kennt cfm es beim Einrichten nicht. Geräte im
  Netz des Internet-Routers mit öffentlicher IPv6-Adresse sind dann aus einer Zone mit `wan` erreichbar, wenn jemand die
  Adresse kennt. Stell den Internet-Router in ein eigenes VLAN ohne Clients oder schalte IPv6 für Gäste nicht ein.

---
## 11. Anbindungen

### 11.1 Home Assistant: Zugang und Clients je AP

cfm öffnet für Home Assistant (HA) die RouterOS-API auf dem CAPsMAN, nur lesend und nur für dessen Adresse. Damit sieht
HA alle WLAN-Clients aller APs, und die Schalter aus 11.2 bis 11.4 nutzen denselben Zugang.

1. `global.rsc`: `"capsmanApi"={"from"={"<ip-von-HA>/32"};"user"="homeassistant";"ssl"="yes"}`
2. `$cfmSecret key=user.homeassistant value="…"`, dann `$cfmRelease`.
3. In HA die Integration „Mikrotik Router“ einrichten: Host = Management-Adresse des CAPsMAN, Port 8729 mit SSL, dazu
   Benutzer und Passwort.

**Zertifikat:** Hast du Zertifikate nach 11.9 und nimmst als Host den Namen `<gerät>.<domain>`, schalte in HA die
Prüfung ein. Sonst legt jedes Gerät ein eigenes Zertifikat an, dann muss die Prüfung aus bleiben.

* Ohne `"ssl"="yes"` ginge das Passwort im Klartext durchs Netz. Für den Umstieg hält `"plain"="yes"` beide Wege offen.
* Steht HA nicht im Management-VLAN, geben cfm-Router den Weg dorthin selbst frei. Routet noch ein
  Gerät außerhalb von cfm, erlaube dort TCP 8729 von HA ins Management-VLAN.
* Zieht der CAPsMAN um, ändere in HA die Adresse.

Die ausführliche Anleitung für alle vier Anbindungen: [home-assistant.md](home-assistant.md).

### 11.2 Home Assistant: WLAN schalten

Schaltbare SSIDs (9.8) bekommen in HA einen Schalter mit Rückmeldung und auf Wunsch die Liste der eingebuchten Gäste.
Das Hilfsskript `tools/home-assistant/cfm_ssid.py` kommt in die Konfiguration von HA. Jede Abfrage ist eine Anmeldung am
CAPsMAN mit Log-Eintrag, frag also nicht öfter als alle 5 Minuten ab.

### 11.3 Home Assistant: Port umschalten

Ein Port mit `portSwitch` (4.11) lässt sich ebenso schalten, mit `cfm_port.py`. Host ist hier das Gerät mit dem Port.
Jeder Wechsel kommt auch als Meldung `port` an, selbst wenn jemand den Taster am Gerät drückt.

### 11.4 Home Assistant: Zustand aller Geräte

`cfm_fleet.py` liefert HA den Überblick aus `$cfmStatus`: je Gerät erreichbar oder stumm, Version, letztes Ergebnis,
verfügbare RouterOS-Updates und offene Meldungen. HA fragt beide Manager und nimmt den neueren Stand. Fällt der Primary
aus, wird der Sensor nicht verfügbar, und der Backup-Manager meldet den Ausfall (8.9).

### 11.5 LibreNMS

LibreNMS zeichnet Messwerte und Verläufe auf und kennt die Verkabelung. cfm richtet auf allen Geräten SNMPv3 ein, nur
lesend und nur für den Server. Gib dem Server eine zweite Schnittstelle im Management-VLAN mit fester Adresse und ohne
Gateway.

```
"syslog"="192.168.10.31";
"snmp"={"from"={"192.168.10.31"};"user"="librenms";"auth"="SHA256";"contact"="admin@example.org";"location"="Haus"};
```
```
$cfmSecret key=snmp.auth value="…"      # je mindestens 8 Zeichen
$cfmSecret key=snmp.priv value="…"
```

Release, dann in LibreNMS jedes Gerät mit seiner Management-Adresse anlegen: SNMP v3, `authPriv`, SHA256, AES (128 Bit),
Benutzer `librenms`. Viele Geräte legst du auf der Kommandozeile an, wenn die Zugangsdaten einmal zentral hinterlegt
sind: `lnms device:add --v3 -d '{{ $sysName_fallback }}' <adresse>`.

SHA256 geht erst ab RouterOS 7.25. Ältere Geräte bekommen kein SNMP, bis du sie aktualisierst (`cfm-XSN002` im Log).

### 11.6 Graylog

Graylog sammelt die Logs aller Geräte, durchsucht sie und hebt sie unterschiedlich lange auf. LibreNMS zeigt sie dann
beim jeweiligen Gerät. Auch dieser Server bekommt eine Schnittstelle im Management-VLAN.

```
"syslog"="192.168.10.32";                        # global.rsc
"log"={"memory"=20000;"syslog"="yes"};           # dns.rsc, falls auch das DNS-Log mit soll
```

**In Graylog, einmalig:**

1. **Input:** System → Inputs → „Syslog UDP“, Adresse im Management-VLAN, Port 514, „Store full message“ an, Zeitzone
   wie in `global.rsc`. Danach „Setup Input“ und „Start Input“, bis dort „Running“ steht.
2. **Benutzer für LibreNMS:** `librenms`, als „Service Account“. Die normale Rolle `Reader` darf nicht suchen. Die
   passende Rolle gibt es nur über die API, auf dem Server:
   ```
   curl -u admin -H 'Content-Type: application/json' -H 'X-Requested-By: cli' \
     -X POST http://127.0.0.1:9000/api/roles \
     -d '{"name":"LibreNMS-Read","description":"Suche für LibreNMS","permissions":["searches:relative","searches:absolute","searches:keyword"],"read_only":false}'
   ```
   Gib sie dem Benutzer und teile den „Default Stream“ mit ihm.
3. **DNS-Log getrennt aufheben (optional):** ein eigenes „Index Set“ mit 7 Tagen und ein Stream mit der Regel `message`
   passt auf `^\S+ (query from |done query: |local query: |\[adlist\])`, „Remove matches from Default Stream“ an.
   Teile diesen Stream nicht mit `librenms`, sonst füllt er dort die Log-Seiten der Router.

**In LibreNMS** (auf dem Server, als Benutzer `librenms`), das Passwort danach in der Oberfläche unter Global Settings →
External → Graylog:

```
lnms config:set graylog.server http://<graylog>
lnms config:set graylog.port 9000
lnms config:set graylog.username librenms
lnms config:set graylog.version 2.1
lnms config:set graylog.timezone Europe/Berlin
lnms config:set graylog.match-any-address true
```

**Probe:** auf einem Gerät `:log warning "Test Graylog"`. Nach ein paar Sekunden steht die Zeile in beiden Oberflächen.
Filtere am besten nach den Meldungs-IDs (2.8). Umlaute ersetzt RouterOS beim Versand durch `?`, cfm schreibt seine
Meldungen im Log deshalb ohne.

### 11.7 NetBox

Du planst Geräte, Kabel, VLANs und Adressen in NetBox (ab 3.7, geprüft bis 4.6)? Dann vergleicht cfm diesen Plan mit
seinen Daten und mit den Geräten. **NetBox ändert dabei nie etwas in cfm.** Du übernimmst Änderungen bewusst, wie jede
andere.

| Werkzeug | Was es tut | Schreibt |
|---|---|---|
| `netbox-import.py` | überträgt den Stand von cfm nach NetBox, einmal am Anfang | NetBox, nur Neues |
| `netbox-import.py --live` | hält in NetBox aktuell, was die Geräte melden | nur eigene Felder `cfm_live_*` |
| `netbox-compare.py` | vergleicht Plan, cfm-Daten und Geräte | nichts |
| `netbox-adopt.py` | schlägt Änderungen aus NetBox für deine cfm-Daten vor | nur mit `--write`, in dein Overlay |
| Skript in NetBox | der Vergleich per Knopf in NetBox | nichts |

**Einrichten**

1. **Gerätetypen** deiner MikroTik-Geräte aus der Device-Type-Library in NetBox importieren.
2. **Zugangsschlüssel:** in NetBox unter „API Tokens“ einen mit Schreibrecht für den Import und einen ohne für alles
   Weitere. Ab NetBox 4.5 muss vorher `API_TOKEN_PEPPERS` in `configuration.py` stehen. Leg die Schlüssel in Dateien ab,
   die nur du lesen darfst:
   ```bash
   install -m 600 /dev/null ~/.netbox-token && nano ~/.netbox-token
   ```
3. **Import**, erst ohne `--write` (zeigt nur an), dann mit:
   ```bash
   tools/netbox-import.py --site <slug> --manager admin@<manager> --netbox https://netbox.example \
     --token-file ~/.netbox-token-rw --write
   ```
   Ein zweiter Lauf legt nichts mehr an. Lösch danach den Schlüssel mit Schreibrecht, außer du nutzt `--live`.
4. **Vergleichen**, jederzeit:
   ```bash
   tools/netbox-compare.py --site <slug> --manager admin@<manager> --netbox https://netbox.example \
     --token-file ~/.netbox-token
   ```
   `✘` ist eine Abweichung, `!` ein Hinweis, z.B. eine fertige Zeile für `links` im Hostfile.

**Ab jetzt planst du in NetBox.** `tools/netbox-adopt.py --overlay site …` zeigt, was sich in deinen Dateien ändern
würde, `--write` trägt es ein. Dann wie immer `git diff`, `upload-seed.sh --site`, `$cfmCheck`, `$cfmRelease`.

**So bildet cfm sich in NetBox ab**

* Drei eigene Felder: `cfm_role` und `cfm_port_default` am Gerät, `cfm_port` am Interface, mit denselben Werten wie in
  den cfm-Dateien. Der Import legt sie an. Bonds sind LAG-Interfaces, ein gekoppelter Standort ein Tunnel.
* **Server, NAS und Internet-Router** legst du selbst in NetBox an, ohne `cfm_role`. Kabel dorthin ergänzt der Import,
  wenn der Name oder die MAC-Adresse eindeutig passt.
* **Netze, die mehrere Standorte gleich nutzen** (Onboarding-VLAN 88, WireGuard-Admin), kommen mit `--vrf <standort>
  --vrf-net 192.168.88.0/24` in eine eigene VRF.
* **Weicht ein Wert ab,** bleibt der aus NetBox stehen, denn die Planung gehört NetBox. Nur `--overwrite` ersetzt ihn
  durch den aus cfm.
* Kabel zu Geräten ohne LLDP und Adressen aus fremdem DHCP sieht der Vergleich nicht.

**Regelmäßig und per Knopf:** `--live` läuft am besten als Timer oder als Skript in NetBox. Beides liest den Manager
über einen eigenen Benutzer, der nichts ändern darf: `"netbox"={"from"={"<ip>/32"}}` in `global.rsc` und den SSH-Key als
`authorized_keys.cfm-netbox`. Anleitung: [tools/netbox/README.md](../../tools/netbox/README.md).

### 11.8 Feste Leases von außen, z.B. aus Proxmox

Eine neue VM oder ein Container bekommt seine feste Adresse von allein: Der Aufrufer nennt Name, VLAN und MAC, der
Manager trägt die Lease ein, prüft sie und gibt ein Release heraus.

**Einrichten**

1. `global.rsc`: `"lease"={"from"={"<adresse-des-aufrufers>"}}`
2. Einen SSH-Key erzeugen, den öffentlichen Teil als `work/authorized_keys.cfm-lease` ablegen, releasen.
3. Aufrufen:
   ```bash
   tools/cfm-lease.sh -k <key> cfm-lease@<manager> add name=web1 vlan=30
   ```

**Was passiert:** Ohne `ip` nimmt der Manager die erste freie Adresse außerhalb des DHCP-Bereichs, ohne `mac` erzeugt er
eine, die du am Gast einträgst. Name, MAC oder Adresse schon vergeben? Dann bricht er ab und ändert nichts. Liegen im
Arbeitsstand noch andere Änderungen, trägt er die Lease ein, überlässt das Release aber dir. `del name=web1` und `list`
gibt es auch.

**Proxmox:** Das Werkzeug unter `tools/pve/` läuft als Timer auf dem Host und trägt jeden Gast mit dem Tag `cfm` ein.
Gibt es den Gast nicht mehr, entfernt es die Lease. Anleitung: [tools/pve/README_de.md](../../tools/pve/README_de.md).

**Zertifikat für den Gast:** Mit `"acme"="<acme-dns-subdomain>"` unter `lease` und `acme=yes` am Aufruf nennt cfm den
CNAME, den du beim DNS-Anbieter für `_acme-challenge.<name>.<domain>` anlegst.

**Aus Home Assistant oder anderen Programmen** geht es auch per https: `"rest"="yes"`, Passwort mit `$cfmSecret
key=user.cfm-lease`, Aufruf mit `cfm-lease.sh -r`.

Bis die Lease auf den Routern ist, vergeht etwa eine Minute. Holt sich der Gast vorher eine Adresse, starte sein Netz
einmal neu.

### 11.9 Zertifikate für WebFig und API

Jedes Gerät bekommt ein Zertifikat einer öffentlichen CA (z.B. Let's Encrypt) für `<gerät>.<domain>`. Browser und Home
Assistant vertrauen ihm dann ohne Warnung, solange du den Namen benutzt und nicht die Adresse.

**So läuft es:** Das Gerät erzeugt seinen Schlüssel selbst und gibt ihn nie heraus. Es legt nur eine Anfrage bereit. Ein
kleiner Linux-Dienst, der **Signer**, holt sie beim Manager ab, lässt sie von der CA bestätigen und stellt das
Zertifikat bereit. Der Manager verteilt es. 30 Tage vor dem Ablauf
(`renew` in `tls`) beginnt das von vorn, ganz ohne dich.

**Einrichten**

1. Den Signer aufsetzen: [tools/cert-signer/README_de.md](../../tools/cert-signer/README_de.md). Beim DNS-Anbieter für
   jedes Gerät einen CNAME anlegen. `cfm-cert-signer.py --cnames` listet sie auf.
2. Seinen öffentlichen SSH-Key als `work/authorized_keys.cfm-cert` ablegen.
3. `global.rsc`, dazu die Dienste in `services`:
   ```
   "services"={…;"www-ssl"=443;"api-ssl"=8729};
   "tls"={"signer"="http://<signer>:8080";"from"={"<signer-ip>"};"services"={"www-ssl";"api-ssl"}}
   ```
4. `$cfmRelease`. Nach dem nächsten Lauf des Signers sind die Zertifikate da.

`$cfmTlsStatus` zeigt je Gerät Name, Resttage und Zustand. Läuft eines bald ab oder klappt die Erneuerung nicht, meldet
sich der Manager (`tls`, 8.9).

**Was der Signer darf:** lesen, was die Geräte anfragen, und die Verteilung anstoßen, sonst nichts. Jedes Gerät bekommt
nur ein Zertifikat für seinen eigenen Namen. `www` ohne Verschlüsselung kannst du abschalten, wenn alle Geräte `ok`
melden.

### 11.10 Sicherung in ein Git-Repo

Bei jedem Release, bei neuen Geräten und bei Änderungen holt ein Linux-Rechner den ganzen Stand vom Manager und legt ihn
als Commit ab: Daten, Versionen, die Konfiguration jedes Geräts und das verschlüsselte Backup des Vaults. Damit hast du
eine Historie und im Ernstfall alles für einen neuen Manager.

Die Anleitung steht am Anfang von `tools/git-host/cfm-git-sync`. In Kurzform: ein Benutzer `cfm` auf dem Linux-Rechner,
der nur dieses Skript starten darf, ein Lese-Benutzer `cfm-git` auf dem Manager, in `global.rsc`
`"hook"={"host"=…;"user"="cfm"}` (mit `sshHostKeys` auch `hostKey`) und die Adresse des Rechners in `mgmtExtra`. Damit
erreicht er die Verwaltung aller Geräte, nimm also keinen Rechner, auf dem noch vieles andere läuft.

Was der Rechner geantwortet hat, steht im Log des Managers: `cfm-MGR007` mit dem Commit oder dem Hinweis, dass der Abgleich
im Hintergrund weiterläuft, `cfm-MGR008` als Warnung, wenn etwas gescheitert ist. Ein Release läuft in jedem Fall weiter. Ist
der Rechner nicht erreichbar, dauert es bis zu eine Minute länger.

---
## 12. Sicherheitsnetze und Notfälle

| Was passiert | Was cfm tut | Was du tust |
|---|---|---|
| **Eine Version hat einen Fehler** | das Gerät rollt zurück, meldet `failed …` und rührt diese Version nicht mehr an (`bad`) | Fehler beheben, neu releasen |
| **Ein Gerät ist nach dem Apply nicht erreichbar** | der Watchdog stellt nach etwa 10 Minuten die Sicherung wieder her, bei langem Apply nach etwa 16 (2.2) | Ports und VLANs im Hostfile prüfen |
| **Ein Fehler steckt schon in Ring 0** | die Ringe 1 und 2 bekommen ihn nicht | reparieren oder `$cfmRollback ver=<N>` |
| **Zurück auf einen alten Stand** | – | `$cfmRollback ver=<N>`, mit `all=yes` für alle Ringe. Der Arbeitsstand wird dabei ersetzt |
| **Der CAPsMAN fällt aus** | die APs senden die wichtigsten SSIDs allein weiter (9.1) | dauert es länger, die Rolle verschieben (9.9) |
| **Ein Switch eines MLAG-Paars fällt aus** | doppelt angeschlossene Geräte laufen über den anderen weiter | Gerät tauschen (7.4) |
| **Eine Aufnahme hängt** | sie endet nach 60 Minuten, der Port fällt zurück | `$cfmOnboardStatus` und Log lesen, `$cfmOnboardAbort` |
| **Ein RouterOS-Update schlägt fehl** | das Gerät bleibt auf der alten Version | Log am Gerät lesen, neuen Auftrag erteilen |
| **Ein Gerät hat seine Konfiguration verloren** | – | mit dem Notfall-Kit zurückholen, siehe unten |
| **Das Inventar ist weg oder überschrieben** | die Geräte laufen mit ihrem Stand weiter | aus dem Overlay oder Git zurückholen. Sonst je Gerät `$cfmEnroll name=<n> ip=<ip> role=<rolle> ring=<r>`, das liest die Seriennummer neu |

**Ein Gerät hat seine Konfiguration verloren,** z.B. durch einen Reset oder einen Fehler beim RouterOS-Update: Es läuft,
heißt aber `MikroTik` und hat keine Adresse. Trifft es den zentralen Switch, steht das ganze Netz, und auch der Manager ist
nicht mehr erreichbar. Dafür gibt es das **Notfall-Kit**. Erzeug es, solange alles läuft:

```bash
tools/rescue-kit.py --manager admin@192.168.10.2 --out site/rescue-kit --to-devices
```

Es besteht aus einer Seite für Browser oder Ausdruck (`index.html`) mit Adressen, VLANs und Ports aller Geräte und einem
Skript je Gerät. Im Notfall führt dich die Seite durch zwei Schritte:

1. **Am Gerät,** an der seriellen Konsole oder mit WinBox: Eine Zeile oder das eingefügte Skript stellt Ports, VLANs und
   Management wieder her. Ab da läuft das Netz wieder, und der Manager erreicht das Gerät.
2. **Am Manager:** Zwei Befehle zum Kopieren laden die letzte Sicherung des Geräts und wenden den aktuellen Stand an. Den
   Schlüssel der Sicherung nimmt der Manager aus seinem Vault, du musst nichts abtippen.

Das Kit enthält keine Passwörter. Es gehört auf den Laptop, mit dem du im Notfall am Rack stehst. Erzeug es neu, wenn sich
Ports, VLANs oder Geräte geändert haben, und vor jedem RouterOS-Update. Mit `--to-devices` liegt das Skript auch auf den
Geräten selbst. Mehr in [tools/README_de.md](../../tools/README_de.md#rescue-kitpy).

Nimm ein solches Gerät nicht gleich mit `$cfmEnroll` neu auf: Es bekommt dabei einen neuen Schlüssel, und seine Sicherung
lässt sich nicht mehr öffnen. Gibt es keine Sicherung mehr, ist das der richtige Weg. Das Gerät wendet danach alles an wie
ein neues.

**Trifft es deinen einzigen Manager,** ist auch sein Vault weg. Er kommt mit seinem eigenen Backup zurück, das du nur mit `vaultpw`
öffnen kannst. Die Befehle stehen im Kit bei diesem Gerät. Die Datei muss dafür auf `.backup` enden, nicht auf `.bak`.

**Du kommst nicht als `admin` hinein?** Nach einem Druck auf den Reset-Taster gilt wieder das Passwort ab Werk. Es steht auf dem
Aufkleber des Geräts, auf dem Karton und im Quick Guide. Hast du es nicht, installierst du RouterOS mit Netinstall und leerer
Konfiguration neu, danach hat `admin` kein Passwort. Die Schritte und den Befehl für jedes Gerät findest du im Kit (Schritt 4).
Netinstall löscht alle Dateien auf dem Gerät. Leg deshalb vorher auf den Laptop:

* Netinstall und die RouterOS-Pakete, die im Kit beim Gerät stehen.
* Bei nur einem Manager eine Kopie seiner Dateien: `scp -r admin@<manager>:cfm .`, vor jedem RouterOS-Update neu. Darin steckt
  auch das Backup des Vaults, du brauchst dazu also `vaultpw`.

**Der Primary-Manager fällt aus.** Alle Geräte laufen mit ihrem Stand weiter, nur Änderungen gehen nicht. Der
Backup-Manager meldet den Ausfall. Dauert es länger, übernimmt er:

1. Auf dem Backup-Manager: `$cfmPromoteManager`. Die Geräte holen sich ihren Stand ab sofort von dort.
2. In `global.rsc` seine Adresse in `managers` nach vorn, releasen. Hatte der ausgefallene Manager auch die Rolle `capsman`,
   trag sie vorher auf ein anderes Gerät um (9.9).
3. Kommt der alte Primary zurück, setz ihn neu als Backup-Manager auf. Lass ihn nicht als zweiten Primary laufen.

**Beide Manager sind verloren.** Alles Nötige liegt im Git-Repo (11.10), sofern du es eingerichtet hast: `work/`,
`meta/`, `archive/` und das Backup des Vaults unter `vault/`. Setz einen neuen Manager auf und spiel es zurück. Das
Backup des Vaults öffnest du mit `vaultpw`, am sichersten auf einem Gerät desselben Modells. Ob dabei auf
einem anderen Gerät alle Schlüssel zurückkommen, ist nicht getestet. Fehlen sie, nimmst du die Geräte neu auf (Kapitel 7),
ihre Konfiguration kommt wieder aus dem Archiv.

**Der Manager wurde ersetzt, und die Geräte lehnen ihn ab** („host key not trusted“). Das passiert nur mit
`"sshHostKeys"="pin"`. `$cfmHostKeyRestore name=<alter-name>` spielt den alten Schlüssel aus dem Vault ein.

---

## 13. Sicherheit

**Wer den Manager hat, hat das Netz.** Schütze ihn entsprechend: wenige Admins, Zugriff nur aus dem Management-VLAN,
nicht für jeden zugänglich aufgestellt.

**Wie sich Manager und Geräte vertrauen**

* Geräte dürfen auf dem Manager nur lesen. Was sie melden, behandelt er als Daten und führt es nie aus.
* Jedes Manifest ist mit dem Schlüssel des jeweiligen Geräts unterschrieben, jede Datei mit einer Prüfsumme gesichert.
* Bevor der Manager Secrets schickt, muss das Gerät beweisen, dass es seinen Schlüssel kennt. Ein Gerät, das nur dessen
  Adresse übernommen hat, bekommt nichts.
* Verdächtig? `$cfmRekey host=<gerät>` gibt ihm einen neuen Schlüssel.

**SSH-Host-Keys prüfen** (`"sshHostKeys"="pin"`, ab RouterOS 7.25). Ohne diese Einstellung könnte sich im
Management-VLAN jemand als Manager oder als Gerät ausgeben. Manifeste kann er trotzdem nicht fälschen, höchstens ein
altes noch einmal ausliefern. Auch Secrets sind geschützt, außer jemand sitzt genau zwischen beiden und verändert den
Verkehr, davor schützt nur `pin`. Wir empfehlen die Einstellung. Auf Hardware läuft sie an zwei
Standorten mit 15 Geräten; neue Geräte damit aufzunehmen ist bisher nur im Labor geprüft.
Einschalten: Wert setzen, `$cfmCheck`, releasen. Zurück: `"off"` setzen, releasen. In einem späteren Release wird `pin`
Standard; ohne Eintrag warnt `$cfmCheck` deshalb (`cfm-CHK248`), mit `pin` oder `off` nicht. Der Vault hebt die Schlüssel der Manager für den Fall eines Austauschs auf.

**SSH-Schlüssel erneuern** mit `$cfmRekey host=<gerät> sftp=yes`, die Manager zuletzt. Dein eigenes SSH meldet danach
einmal einen geänderten Schlüssel (`ssh-keygen -R <adresse>`). Mit Git-Sicherung braucht auch der Git-Host den neuen
Schlüssel des Managers (`meta/hostkeys/<manager>.pub`).

**Kurz ausgesperrt:** RouterOS gibt private Schlüssel nur als Datei her. Muss cfm einen anfassen (Schlüssel erneuern,
sichern oder für einen neuen Admin hinterlegen, Aufnahme mit Onboarding-Schlüssel), sperrt und trennt es solange alle
Benutzer ohne volle Rechte auf diesem Gerät. Das dauert wenige Sekunden. Geräte und Home Assistant verbinden sich danach
von selbst neu. Bricht der Vorgang ab, sind sie nach 2 Minuten wieder frei.

**Firewall**

* Switches, APs und Manager nehmen nur Verbindungen aus dem Management an, dazu ICMP. Router haben ihre Zonen-Firewall.
  Alles andere wird verworfen und in Maßen protokolliert (`cfm-drop`).
* `mgmtExtra` prüft nur die Absenderadresse. Trag deshalb einzelne Rechner ein statt ganzer Netze. Am sichersten steht dein
  Admin-PC im Management-VLAN: In einem VLAN mit fremden Geräten könnte eines seine Adresse übernehmen.
* Der Werks-User `admin` hat an älteren Modellen nach einem Reset kein Passwort. cfm schaltet ihn ab, sobald ein eigener
  Benutzer aktiv ist, nie vorher.
* Das Onboarding-VLAN liegt nur während einer Aufnahme an einem Port und kommt nur zu den Update-Servern von MikroTik.
  Lass in dieser Zeit kein fremdes Gerät dort hängen.

**Passwörter und Geheimnisse**

* **`vaultpw` ist das wichtigste Passwort.** Jedes aufgenommene Gerät kann das verschlüsselte Backup des Vaults lesen.
  Nimm mindestens 20 zufällige Zeichen und bewahre es außerhalb des Managers auf.
* Was du in eine Datei schreibst, landet beim Anlegen mit Inhalt im Log und beim Syslog-Server. Das gilt für `/file/add
  … contents=` und `/system/script set source=`. Passwörter in eigenen Befehlen oder `.post.rsc`-Dateien gehören deshalb
  in den Vault. Passwörter in anderen Menüs schwärzt RouterOS selbst.
* Der Syslog geht unverschlüsselt durchs Management-VLAN.
* **PPSK:** Wer eine Passphrase kennt, landet in ihrem VLAN. Gib sie weiter wie einen Schlüssel.
* **DNS-Selbstbedienung:** Der gemeinsame Benutzer kann per API die Router-Konfiguration ohne Passwörter und das DNS-Log
  aller Nutzer lesen. Nur für Zonen, denen du das zutraust, und besser mit https (10.1).

**Benutzer für Anbindungen** (`cfm-lease`, `cfm-netbox`, `cfm-cert`, `homeassistant`) dürfen nur, was sie brauchen, und
nur von der eingetragenen Adresse. Die Skripte dahinter laufen nur, solange ihr eigener Benutzer angemeldet ist.

**Nachbarsuche (LLDP)** läuft auch an Ports für Endgeräte. Wer dort hängt, sieht Name, Modell und Version des Switches.

---

## 14. Eigene Templates

Reicht cfm nicht, ergänzt du eigene Logik: für ein einzelnes Gerät in `hosts/<name>.post.rsc`, für mehrere als neue
Rolle `roles/<name>.rsc`. Du brauchst dafür Erfahrung mit RouterOS-Skripten. Teste im Labor (Kapitel 15), bevor du
releast.

### 14.1 Bausteine

| Funktion | Zweck |
|---|---|
| `$cfmEnsure m=<menü> k=<schlüssel> p=({…}) [n=({…})] [a=({…})]` | ein Objekt verwalten: anlegen, angleichen, entfernen, wenn es wegfällt. `n` = woran ein vorhandenes Objekt erkannt wird, `a` = Werte nur beim Anlegen |
| `$cfmSet m=<menü> p=({…}) [n=({…})]` | Werte an Einstellungen setzen, die es nur einmal gibt |
| `$cfmBlock m=<menü> k=<schlüssel> l=<liste>` | Listen, bei denen die Reihenfolge zählt: Firewall, NAT |
| `$cfmNet <vid>`, `$cfmVids <angabe>`, `$cfmProfile <angabe>`, `$cfmHas <rolle>` | Adressen eines VLANs, Mengen von VLANs, Port-Profil, Rolle abfragen |

```
:global cfmEnsure
$cfmEnsure m="/ip/dns/static" k="post:dns:nas" p=({"name"="nas.internal";"address"="192.168.20.20"})
```

* Gib deinen Schlüsseln ein eigenes Präfix (hier `post:`). Verwendet eine Rolle denselben, streiten sich beide bei jedem
  Apply.
* **Im Probelauf darf nichts passieren.** `$cfmEnsure`, `$cfmSet` und `$cfmBlock` beachten das selbst, eigene Befehle
  nicht. Schreib sie als `:if ($cfmDry != true) do={ … }`, vorher `:global cfmDry`.
* Räumt cfm ein Menü noch nicht auf, ergänze es in `cfmMenus` am Anfang von `lib/lib.rsc`. Hat es kein `comment`, kommt
  es auch in `cfmByName`.

**Feature-Module.** Code, den nur manche Standorte brauchen, liegt in `lib/<rolle>.<feature>.rsc`. Die Rolle lädt ihn
mit `$cfmFeat "<rolle>.<feature>"` nur, wenn die Daten das Feature nutzen. `tools/upload-seed.sh` lädt ihn auch nur dann
hoch, die Regel dafür steht in `tools/feature-module.py`. Der Import sieht die lokalen Variablen der Rolle nicht, Werte
gehen über `:global cfmCtx`. Skripte, die eine Rolle auf dem Gerät anlegt, stehen ebenso in eigenen Dateien und werden
mit `$cfmBody` gelesen.

### 14.2 Fallen in RouterOS-Skripten

Diese Fehler zeigen sich erst beim Ausführen, nicht bei der Syntaxprüfung:

* Funktionen ohne eckige Klammern aufrufen: `$cfmEnsure …`. Eine Zeile, die mit `[` anfängt, liest RouterOS als Teil der
  vorigen.
* Arrays in Aufrufen in runde Klammern: `p=({…})`. Ein leeres Array ist `({})`.
* Texte mit `\n`, `\"` oder `\$` als Argument ebenfalls in runde Klammern: `("{\"a\":1}")`.
* `:global X` gehört in jede Funktion, die `X` benutzt. Ohne ist der Wert leer, ohne Fehlermeldung.
* `:return` in `:onerror … in={}` beendet die Funktion nicht.
* `:for i from=5 to=4` läuft rückwärts, statt gar nicht.
* Es gibt kein `!~`. Schreib `!($x ~ "…")`.
* Fehlertexte nie mit `=` vergleichen, RouterOS hängt Zeilennummern an.
* Geräteabhängige Menüs in der Schreibweise mit Leerzeichen (`/system routerboard`), sonst bricht das ganze Skript auf
  Geräten ohne dieses Menü ab.

Alle bekannten Eigenheiten: [ROUTEROS-QUIRKS.md](ROUTEROS-QUIRKS.md). Die meisten findet `tools/rsc-check.py` ohne
Gerät, auch vor jedem Commit, wenn du den Haken einrichtest:

```bash
tools/rsc-check.py site/                    # dein Overlay prüfen
tools/rsc-check.py --rules                  # alle Regeln
git config core.hooksPath tools/git-hooks   # vor jedem Commit
```

Ist ein Fund gewollt, schreib `# rsc-check: allow <regel>` in die Zeile darüber.

---

## 15. Testlabor

`tools/chr-lab/` startet RouterOS als virtuelle Maschinen (CHR) auf deinem Linux-Rechner: einen Manager und zwei Geräte.
Damit testest du eigene Templates und neue Stände, bevor sie ins echte Netz gehen. Funk lässt sich dort nicht testen.

```bash
cd tools/chr-lab
./e2e.sh parallel          # alles, in mehreren Laboren nebeneinander
./e2e.sh base              # nur Grundschritte, danach ein Schnappschuss
./e2e.sh only "14f 14g"    # einzelne Schritte ab dem Schnappschuss
./e2e.sh list              # was es gibt
./e2e-onboard.sh fresh     # automatische Aufnahme
./e2e-vrrp.sh              # drei Router mit VRRP hinter einem Internet-Router
./e2e-mlag.sh              # Bonds, MLAG, getrennte VLANs
```

Einrichtung, Image, Ausgabe lesen und mehrere Labore zugleich:
[tools/chr-lab/README_de.md](../../tools/chr-lab/README_de.md). Bisherige Ergebnisse:
[TEST-STATUS.md](TEST-STATUS.md#läufe-je-routeros-version).

---
## 16. Befehlsreferenz

Alle Befehle laufen im Terminal des Primary-Managers nach `/system script run cfm-mgr`. Gerätenamen darfst du in jeder
Schreibweise angeben. Tabellen haben eine fette Kopfzeile, `color=no` lässt die Steuerzeichen dafür weg.

**Ändern und ausrollen**

| Befehl | Wirkung |
|---|---|
| `$cfmCheck [quiet=yes]` | den Arbeitsstand prüfen, ohne etwas freizugeben |
| `$cfmDiff [ver=<A>] [to=<B>\|work]` | Unterschiede: Dateien, Geräte, Zeilen (8.3) |
| `$cfmPlan host=<n> [from=<verz>] [role=<rollen>]` | Probelauf auf dem Gerät (8.3) |
| `$cfmShow host=<n> [ver=<N>] [objects=yes]` | was für ein Gerät gilt (8.3) |
| `$cfmRelease [msg="…"] [all=yes] [force=yes]` | Version freigeben: an Ring 0, mit `all=yes` an alle, mit `force=yes` trotz Prüffehlern |
| `$cfmPromote [ring=1\|2]` | den nächsten Ring sofort freigeben |
| `$cfmRollback ver=<N> [all=yes]` | alten Stand als neue Version freigeben. Überschreibt den Arbeitsstand |
| `$cfmArchivePrune [keep=<n>]` | alte Versionen löschen, sonst automatisch |

**Geräte im Blick**

| Befehl | Wirkung |
|---|---|
| `$cfmStatus [color=no]` | Zustand aller Geräte (8.5) |
| `$cfmPush [host=<n>\|ring=<r>] [force=yes]` | Geräte anstoßen, mit `force=yes` auch ohne neue Version anwenden |
| `$cfmCollect [host=<n>]` | Status und Export sofort abholen |
| `$cfmAudit host=<n> [op=report\|mark\|purge] [sel=all\|A1,A3]` | von Hand Angelegtes zeigen, behalten, entfernen (2.3) |
| `$cfmFind [text] [host=] [port=] [ap=] [ssid=] [vlan=] [signal=]` | Gerät im Netz suchen (8.8) |
| `$cfmLinks [accept=yes] [export=yes]` | Verkabelung und Netzplan (8.7) |
| `$cfmPerf` | Dauer des letzten Applys, freier Speicher |
| `$cfmTlsStatus` | Zertifikate je Gerät (11.9) |
| `$cfmNotify test=yes` | Probemeldung (8.9) |

**WLAN**

| Befehl | Wirkung |
|---|---|
| `$cfmChannels` | Kanal und Leistung je AP |
| `$cfmWifiScan [band=2\|5\|6] [host=<ap>] [data=yes] [all=yes] [duration=10s]` | messen und Kanäle vorschlagen (9.3) |

**Aufnehmen**

| Befehl | Wirkung |
|---|---|
| `$cfmRegister name= serial= ip= [role=] [ring=] [pw=]` | Gerät vormerken |
| `$cfmOnboard sw= port= [name=]` · `manual=yes` | automatisch aufnehmen, mit `manual=yes` hinter einem fremden Switch (7.1) |
| `$cfmOnboardStatus` · `$cfmOnboardAbort` | Fortschritt, Abbruch |
| `$cfmOnboardQueue [add …\|start\|stop\|skip\|clear]` | Warteschlange (7.5) |
| `$cfmPending` · `$cfmApprove serial= name= ip= …` | unbekannte Geräte ansehen und freigeben |
| `$cfmBootstrap [name=<n>]` | Bootstrap-Datei erzeugen (7.2) |
| `$cfmEnroll name= ip= [role=] [ring=] [rekey=yes] [noapply=yes]` | manuell aufnehmen (7.2, 7.3) |

**Secrets und Schlüssel**

| Befehl | Wirkung |
|---|---|
| `$cfmSecret key=<k> value=<v>` | im Vault speichern: `user.<name>`, `psk.<ssid>`, `ppsk.<ssid>.<name>`, `vaultpw`, `snmp.auth`, `snmp.priv`, `wg.admin`, `wg.site`, `ddns.auth`, `onboard.key` |
| `$cfmSecretPush [host=<n>]` | Secrets sofort verteilen |
| `$cfmVaultBackup` | verschlüsseltes Backup des Managers schreiben, sonst automatisch |
| `$cfmRekey host=<n>\|all=yes [sftp=yes]` | Geräteschlüssel, mit `sftp=yes` SSH-Schlüssel erneuern (Kapitel 13) |
| `$cfmTrust [host=<n>]` | Schlüssel der Manager an Geräte verteilen |
| `$cfmHostKeySave` · `$cfmHostKeyRestore name=<manager>` | Host-Key eines Managers sichern bzw. einspielen |
| `$cfmPromoteManager` | auf dem Backup-Manager: zum Primary machen (Kapitel 12) |

**RouterOS, Netzdienste, Anbindungen**

| Befehl | Wirkung |
|---|---|
| `$cfmUpgrade ver=<v> host=\|ring=\|all=yes [at="…"] [check=yes] [via=internet\|mirror] [mirror=<ip>]` | RouterOS aktualisieren (8.6), ohne Argumente Stand der Aufträge, `cancel=yes` zieht zurück |
| `$cfmPkgPrune` | nicht mehr gebrauchte Pakete löschen, sonst automatisch |
| `$cfmSniff host=<router> mac=\|lease= [duration=2h] [max=20] [iface=] [mirror=<port>] [stop=yes]` | Verkehr eines Geräts mitschneiden (10.2) |
| `$cfmLease add name= vlan= [mac=] [ip=] [wifi=yes] [allow=] [acme=yes] [release=no]` · `del name=` · `list` | feste Lease eintragen (11.8) |
| `$cfmTlsPull [host=<n>] [all=yes]` | Zertifikate beim Signer holen (11.9) |
| `$cfmNetbox [ver=<N>]` | Daten für den Vergleich mit NetBox bereitstellen (11.7) |

---

## 17. Dateien und Objekte

### Auf dem Manager

Alles liegt unter `cfm/`, auf Geräten mit einem Verzeichnis `flash` unter `flash/cfm/`.

| Pfad | Inhalt |
|---|---|
| `work/` | Arbeitsstand: deine Daten, Rollen, Bibliothek |
| `archive/v<N>/` | freigegebene Versionen |
| `live/m/`, `live/c/` | Manifeste und Zertifikate der Geräte |
| `plan/` | Schnappschuss für den Probelauf |
| `meta/` | Inventar, Ringe, Vault-Stand, Schlüssel, laufende Aufträge und offene Meldungen |
| `state/<gerät>/` | zuletzt gemeldeter Status, Export, Audit, Probelauf |
| `state/topology.md`, `state/wifiscan.json` | Netzplan, letzte WLAN-Messung |
| `vault/<manager>-vault.bak` | verschlüsseltes Backup |
| `pkg/` (oder `pkgPath`) | RouterOS-Pakete |
| `sniff/` | Mitschnitte |
| `cfm-ram/` | RAM-Disk: aktuelle Statusmeldungen und Zwischenstände. Nach einem Neustart leer, das ist gewollt |

Dateien enden auf `.dat` statt `.json`, weil RouterOS lesenden Benutzern `.json` verweigert.

### Auf jedem Gerät

| Pfad | Inhalt |
|---|---|
| `cfm/state.json` | Stand des Agents, geschrieben nur bei einer Änderung |
| `cfm/pre.backup` | Sicherung für den Rollback |
| `cfm/dl/` | die geladenen Dateien der aktuellen Version |
| `cfm-ram/` | RAM-Disk: Manifest, Probelauf, Status und Export zum Abholen |
| `cfm/port-<name>.txt`, `cfm/ssid-<key>.txt` | Zustand umschaltbarer Ports und SSIDs |

**Geräte mit einem Verzeichnis `flash`** (z.B. hEX, CRS328): Dort ist alles außerhalb von `flash/` schon
Arbeitsspeicher, eine RAM-Disk gibt es nicht. Dauerhaftes (Zustand, Sicherung, Schalterstände, TLS-Schlüssel) liegt
unter `flash/cfm/`, der Rest unter `cfm/`. Nach einem Neustart lädt das Gerät seine Dateien einmal neu. Ist der Speicher
für die Sicherung zu klein, wendet es nicht an und meldet `cfm-APL078`.

Lass die RAM-Disk `cfm-ram` unter `/disk` stehen. Fehlt sie, legt der Agent sie beim nächsten Lauf wieder an.

### Skripte, Benutzer und Einträge von cfm

Du erkennst sie am Namen `cfm-…` oder am Kommentar `cfm:…` bzw. `cfm-sys:…` (2.3).

| Name | Wo | Zweck |
|---|---|---|
| Skripte und Scheduler `cfm-agent`, `cfm-agent-boot` | überall | der Agent |
| Skript `cfm-conf`, Benutzer `cfm`, `/ppp secret` `cfm:key` | überall | Zugang des Managers, Geräteschlüssel |
| Scheduler `cfm-watchdog`, `cfm-agent-retry`, `cfm-upgrade` | überall, vorübergehend | Rollback, Wiederholung, geplantes Update |
| `cfm:fwb`, `cfm:fw6` in der Firewall | überall | kleine Firewall für IPv4 und IPv6 |
| Skripte `cfm-mgr`, `cfm-mgr-…`, Scheduler `cfm-mgr-tick`, `cfm-mgr-onb-tick`, `cfm-mgr-boot` | Manager | Befehle, Takt, Onboarding |
| Benutzer `cfmd-<gerät>` | Manager | Lesezugang jedes Geräts, auf dem Backup-Manager gesperrt |
| Scheduler `cfm-keyguard` | Geräte, meist Manager, vorübergehend | gibt Benutzer wieder frei, die während eines Schlüssel-Exports gesperrt sind (Kapitel 13) |
| Benutzer `cfm-cert`, `cfm-netbox`, `cfm-lease`, `cfm-git` | Primary, je nach Einstellung | Anbindungen (Kapitel 11) |
| Skript `cfm-fleet` | Primary | Zustand aller Geräte für Home Assistant, wird nie ausgeführt |
| Skripte `cfm-reprov`, `cfm-reprov-all`, `cfm-ssid-…` | CAPsMAN | Radios neu einrichten, SSIDs schalten (Kapitel 9) |
| WLAN-Interfaces `<gerät>-2g`, `-5g`, `-6g` | CAPsMAN | die Radios der APs |
| Skript `cfm-fallback`, Interfaces `fb-…` | APs | weitere SSIDs ohne CAPsMAN |
| Skripte `cfm-port-<name>-…` | Geräte mit `portSwitch` | Port umschalten |
| Skripte `cfm-dnsreq`, `cfm-wgsite`, `cfm-ddns`, Benutzer `dns` | Router | Selbstbedienung, Standortkopplung, DynDNS |
| `dnsui:tmp:…`, `dnsui:perm …` im DNS | Router | Freischaltungen der Nutzer |
| Interface-Listen `Z-<zone>`, `DISC`, `cfm-iso` | je nach Rolle | Zonen, Nachbarsuche, getrennte VLANs |

---
## 18. Fehlersuche

Fang immer mit `$cfmStatus` und dem Log des betroffenen Geräts an: `/log print where message~"cfm"`. Jede Meldung hat
eine ID, [messages.md](messages.md) erklärt sie alle.

### Releasen und Anwenden

| Symptom | Ursache | Abhilfe |
|---|---|---|
| Release bricht mit „Prüfung“ ab | Fehler in den Daten | Meldung lesen, beheben. Bewusst trotzdem: `force=yes` |
| „Ein anderes Release … läuft noch“ (`cfm-MGR072`) | eine Automatik oder ein zweiter Admin gibt gerade frei, oder du hast ein Release mit Strg-C abgebrochen | gleich noch einmal, nach Strg-C siehe 8.2 |
| Gerät meldet `failed <datei>: …` und `bad` | Fehler in Daten oder Template, das Gerät ist zurückgerollt | beheben, neu releasen |
| `failed … entry already exists` | dasselbe Objekt gibt es schon von Hand | von Hand Angelegtes löschen, `$cfmPush host=<n> force=yes` |
| `rollback-watchdog` | nach dem Apply war der Manager nicht mehr erreichbar | Ports und VLANs im Hostfile prüfen |
| `cfm-SYS019`: Port nicht neu gestartet | der Port führt zum Manager, cfm schaltet ihn nicht selbst aus und ein | kommt getaggter Verkehr nicht an, den Port von Hand aus- und einschalten |
| „kein Manager erreichbar“ | Verbindung, Route oder Firewall zum Manager | Ping vom Gerät, `managers` prüfen. Kurze Aussetzer fängt der Agent selbst ab |
| … aber nur nach einem Start von Hand | `cfm-agent` aus einer Admin-Sitzung hat nicht den richtigen Schlüssel | `$cfmPush host=<n>` am Manager |
| „Manifest-MAC ungültig“ | der Geräteschlüssel passt nicht, z.B. nach einem Reset | `$cfmEnroll name=<n> ip=<ip> rekey=yes` |
| „host key not trusted“ | mit `sshHostKeys` `pin`: der Manager hat einen neuen Schlüssel | `$cfmHostKeyRestore` (Kapitel 12) |
| Secrets-Stand bleibt alt | Gerät nicht per SSH erreichbar | `$cfmSecretPush host=<n>` und Ausgabe lesen |
| „Schlüssel nicht exportiert“ (`cfm-SEC035`, `cfm-SEC036`) | ein zweiter Export lief, oder eine Sitzung mit Leserecht ließ sich nicht trennen | nach 2 Minuten noch einmal. Bleibt es dabei, `/user/active/print` ansehen und die Sitzung beenden |
| „Identitätsprüfung fehlgeschlagen“ | falscher Geräteschlüssel, oder ein anderes Gerät antwortet unter der Adresse | Gerät prüfen, nach einem Reset `$cfmEnroll … rekey=yes` |
| `cfm-APL078`, kein Apply | zu wenig freier Speicher für die Sicherung | unter Files aufräumen |
| `cfm-mgr` meldet „aus work/lib/ …“ | normal nach dem Hochladen einer neuen cfm-Version | erledigt sich mit dem Release |
| `cfm-mgr` meldet „Rollback von vN“ | der letzte Apply auf dem Manager selbst ist gescheitert | Ursache im Log suchen, beheben, releasen |
| `lib/….rsc fehlt, … nutzt das Feature` | ein Feature erst nach dem letzten Hochladen eingeschaltet | `tools/upload-seed.sh` noch einmal, dann releasen |

### Zugang

| Symptom | Ursache | Abhilfe |
|---|---|---|
| Kein SSH oder Winbox mehr vom eigenen Rechner | nur das Management und `mgmtExtra` dürfen | Rechner in `mgmtExtra`, releasen. Notfalls über einen Port im Management-VLAN |
| `admin` geht nicht mehr | gewollt, dein eigener Benutzer ist aktiv | mit ihm anmelden |
| SSH mit Passwort abgelehnt, Winbox geht | der Benutzer hat einen SSH-Key | mit dem Key anmelden (4.9) |
| WebFig bleibt aus | falscher Dienstname, z.B. `http` statt `www` | Namen wie in 4.1 |
| `upload-seed.sh`: „keine SFTP-Anmeldung per SSH-Key“ | kein Key für diesen Benutzer hinterlegt | Key hinterlegen, `ssh-agent` laden oder `SFTP_OPTS="-i <key>"` |
| `upload-seed.sh`: „noch ein älterer Stand“ | der Manager oder ein Ring ist älter als 0.9.2 | erst 0.9.2 einspielen, wie die Meldung sagt |
| Über WireGuard kein SSH | Peer noch nicht ausgerollt, oder `allowed-ips` ohne das Tunnelnetz | `$cfmCheck`, Einstellungen am Laptop (10.4) |
| Eigener Dienst nicht erreichbar, Log `cfm-drop` | die kleine Firewall sperrt ihn | Regel in `local-input` (Kapitel 5) |

### WLAN

| Symptom | Ursache | Abhilfe |
|---|---|---|
| `WLAN lokal` im Status | der AP erreicht den CAPsMAN nicht | am CAPsMAN `/interface/wifi/capsman/print`, am AP `/interface/wifi/cap/print` und Log |
| SSID mit `fallback` fehlt beim Ausfall | Skript `cfm-fallback` läuft nicht | am AP `/interface/wifi/print where comment~"cfm:wfb"`, Log `cfm-XFB002` |
| Neue SSID erscheint nicht | Radios der APs noch auf dem alten Stand | am CAPsMAN `cfm-reprov` (9.1) |
| „falsches Passwort“ mit PPSK kurz nach dem Release | die Passphrase kommt erst mit dem nächsten Tick | `$cfmSecretPush` |
| PPSK-Client im falschen VLAN | VLAN fehlt auf `trunk-ap` | Warnung von `$cfmCheck` beachten |
| Gerät hat neue WLAN-Daten, bleibt aber im alten Netz | manche IoT-Module übernehmen sie erst nach einem Neustart | Gerät neu starten |
| IoT-Gerät verbindet sich alle paar Minuten neu | altes WLAN noch als zweites Netz gespeichert | im Gerät löschen |
| Warnung zu `wifi-qcom-ac` | alter Treiber, übernimmt VLANs nicht vom CAPsMAN | nicht als `ap` betreiben |

### Netz und DNS

| Symptom | Ursache | Abhilfe |
|---|---|---|
| `BPDU!` im Status, Port tot | an einem `access`-Port hängt ein Switch oder Hypervisor | Profil `vport` oder `trunk`, Port einmal aus und wieder ein |
| `cfm-NET014`: Verbindung fehlt | Kabel gezogen oder umgesteckt | prüfen, gewollt: `$cfmLinks accept=yes` |
| Clients in einem VLAN mit `isolate` erreichen das Gateway nicht | neue MAC des Routers unbekannt | `$cfmCollect`, dann Release |
| Anmeldung an cfm-DNS scheitert | Passwort noch nicht verteilt oder falsche Zone | `$cfmSecretPush host=<router>`, `self.zones` prüfen |
| Freigeschaltet, Seite bleibt gesperrt | Browser nutzt DNS über HTTPS, oder der Cache ist alt | DNS über HTTPS ausschalten, Browser neu starten |
| Log voller `cfm-drop` mit Broadcasts | das Gerät hat in diesem VLAN eine eigene Adresse | in der `post.rsc` still verwerfen: `{"chain"="local-input";"action"="drop";"in-interface"="vlan<VID>"}` |
| `$cfmFind`: „nur ARP/Lease“ | Gerät war zuletzt still | anpingen, noch einmal suchen |

### Aufnahme und Updates

| Symptom | Ursache | Abhilfe |
|---|---|---|
| Aufnahme bleibt in `wait` | Kabel, Router an `ether1`, falsches Passwort | `$cfmOnboardStatus`, Log am Manager |
| Aufnahme bleibt in `devmode` | das Gerät sperrt ab Werk Funktionen | am Gerät freigeben (7.1) |
| „Seriennummer passt nicht“ | ein anderes Gerät am Port, oder Tippfehler | Registrierung prüfen |
| „RouterOS … älter als …“ | kein Internet im Onboarding-VLAN | Router und Policy prüfen, sonst von Hand aktualisieren |
| Gerät `nicht aufgenommen` | nur vorgemerkt | aufnehmen oder aus dem Inventar löschen |
| „zu wenig Platz“ beim Update | Gerät mit kleinem Speicher | eingebautes Update nutzen (8.6) |
| `cfm-ONB100`: Update-Prüfung gescheitert | kein Internet oder DNS im Onboarding-VLAN | die Aufnahme geht mit der vorhandenen Version weiter, danach `$cfmUpgrade` |
| `Fenster verpasst` | Pakete kamen zu spät | neuen Auftrag erteilen |
| `fw X!` im Status | RouterBOARD-Firmware nicht aktualisiert | am Gerät `/system/routerboard/upgrade`, dann neu starten |
| Log `cfm-APL044 … Neustart zum Aktivieren` | gewollt, neue Firmware braucht einen Neustart | nichts |

### Anbindungen

| Symptom | Ursache | Abhilfe |
|---|---|---|
| Graylog: Input „Not running“ | Graylog legt Inputs erst im Einrichtungsmodus an | „Setup Input“ und „Start Input“ (11.6) |
| LibreNMS: „403“ bei Graylog | Rolle `Reader` darf nicht suchen | eigene Rolle anlegen (11.6) |
| cfm-Editor: „Anmeldung abgelaufen“ | Passwort geändert oder anderswo vertippt | neu anmelden, ungespeicherte Änderungen bleiben |
| cfm-Editor: WLAN-Schild gesperrt | Passphrase nicht im Vault | `$cfmSecret key=psk.<ssid> value=…` |
| `cfm-lease` abgelehnt: „User … ist nicht angemeldet“ (`cfm-MGR071`) | mit einem anderen Benutzer aufgerufen | als `cfm-lease` anmelden |

---

## 19. Grundlagen

Kurze Erklärungen für alle, denen die Begriffe neu sind. Wer VLANs, NAT und Roaming kennt, kann das Kapitel
überspringen.

### 19.1 VLANs: ein Kabel, mehrere Netze

Ein VLAN trennt ein Netz in mehrere, ohne dass du mehr Kabel ziehst. Geräte in verschiedenen VLANs sehen sich nicht, als
hingen sie an verschiedenen Switches. Jedes VLAN hat eine Nummer, die VLAN-ID.

Damit auf einem Kabel mehrere VLANs laufen können, hängt ein Switch jedem Paket die Nummer an. Das nennt man
**getaggt**. Ein Drucker oder Laptop versteht diese Nummern nicht, für ihn liefert der Switch ein VLAN ohne Nummer,
**ungetaggt**.

* **Access-Port:** ein VLAN ungetaggt. Für Endgeräte.
* **Trunk:** alle VLANs getaggt. Zwischen Switches, zu Routern und APs.
* **Hybrid:** eines ungetaggt, die übrigen getaggt. Zum Beispiel ein Telefon mit einem PC dahinter.

In cfm legst du das mit den Port-Profilen fest (4.3).

### 19.2 Router, Zonen und Firewall

Von einem VLAN ins andere geht es nur über einen **Router**. Er entscheidet, was durchdarf. Damit du nicht für jedes
VLAN einzeln Regeln schreiben musst, fasst cfm VLANs zu **Zonen** zusammen, z.B. alle VLANs der Familie in `lan`. Die
**Policy** sagt dann, welche Zone wohin darf (4.1). Was dort nicht steht, ist gesperrt.

Antworten kommen immer zurück. Darf `lan` nach `iot`, kann dein Handy die Lampe schalten, die Lampe aber keine
Verbindung zu deinem Handy aufbauen.

### 19.3 NAT: viele Geräte, eine Adresse

Adressen wie `192.168.…` gibt es millionenfach, im Internet funktionieren sie nicht. Der Router am Internet ersetzt sie
durch seine eigene öffentliche Adresse und merkt sich, wohin die Antwort gehört. Das ist **NAT**, in RouterOS
„masquerade“.

Hast du zwei Router hintereinander, etwa eine Fritz!Box und einen cfm-Router, reicht es, wenn einer davon NAT macht. In
der Policy schaltest du es mit einem `*` vor dem Ziel ein. Ohne NAT braucht die Fritz!Box eine Route zurück in deine
Netze, dafür sieht sie dann jedes Gerät einzeln.

### 19.4 VRRP: zwei Router, ein Gateway

Fällt der einzige Router aus, steht alles. Mit VRRP teilen sich mehrere Router eine gemeinsame Adresse, das Gateway.
Einer ist aktiv (Master), die anderen warten. Fällt er aus, übernimmt der nächste in wenigen Sekunden, und kein Gerät im
Netz merkt es. DHCP und WireGuard laufen dabei immer nur auf dem aktiven Router.

In cfm genügt je Router eine Zeile im Hostfile: `"routerId"=1`, `2` und so weiter.

### 19.5 Kabel bündeln: LACP und MLAG

Zwei Kabel zwischen zwei Switches einfach so zu stecken, gibt eine Schleife, und der Switch schaltet eines ab. Mit
**LACP** werden sie zu einem Bündel (Bond): mehr Tempo, und fällt ein Kabel aus, läuft es über das andere weiter. Beide
Seiten müssen es so eingestellt haben.

**MLAG** geht einen Schritt weiter: Ein Server hängt mit je einem Kabel an zwei Switches, und sie verhalten sich ihm
gegenüber wie einer. So überlebt er sogar den Ausfall eines ganzen Switches. Die beiden Switches brauchen dafür eine
direkte Verbindung untereinander.

### 19.6 WLAN: Bänder, Kanäle, Roaming

**Drei Bänder.** 2,4 GHz reicht weit und geht durch Wände, ist aber langsam und voll. 5 GHz ist schnell und reicht
weniger weit. 6 GHz (Wi-Fi 6E und 7) ist sehr schnell und fast leer, aber oft schon hinter der ersten Wand schwach.

**Kanäle und Breite.** Ein Band ist in Kanäle geteilt. Zwei APs auf demselben Kanal müssen sich abwechseln, zwei auf
überlappenden Kanälen stören sich. Ein breiterer Kanal (40, 80 oder 160 MHz) überträgt mehr, belegt aber mehrere normale
Kanäle. Auf 2,4 GHz passen nur drei nebeneinander: 1, 6 und 11.

**dBm** misst die Stärke des Signals, je näher an 0, desto besser: −50 ist sehr gut, −67 reicht für Videotelefonie,
unter −80 wird es zäh. 10 dBm mehr sind zehnmal so viel Leistung. Bei der Sendeleistung zählt, was die Antenne abstrahlt
(EIRP). Dafür gibt es gesetzliche Grenzen je Kanal.

**DFS.** Viele 5-GHz-Kanäle teilt sich WLAN mit Radar. Ein AP muss dort vor dem Senden mindestens eine Minute horchen,
in der Nähe von Wetterradar zehn, und den Kanal sofort räumen, wenn er Radar erkennt.

**Roaming.** Im Haus wechselt das Handy von AP zu AP. Wann, entscheidet das Handy allein. Drei Techniken helfen ihm: Der
AP nennt ihm Nachbarn (**802.11k**), empfiehlt einen Wechsel (**802.11v**), und der Wechsel selbst geht in Millisekunden
(**802.11r**, in RouterOS `ft`). Mehr dazu in 9.6.

**WPA2, WPA3, PPSK.** WPA3 schützt besser, aber alte Geräte können es nicht. Üblich sind beide zugleich, für IoT-Geräte
eine eigene SSID nur mit WPA2. Mit PPSK hat eine SSID mehrere Passphrasen, und jede führt in ein anderes VLAN.

### 19.7 WireGuard: Tunnel durchs Internet

WireGuard verbindet zwei Geräte verschlüsselt durchs Internet, als hinge ein Kabel dazwischen. Jede Seite hat ein
Schlüsselpaar und kennt den öffentlichen Schlüssel der anderen. Ein Passwort gibt es nicht. Nach außen offen ist nur ein
UDP-Port, der ohne passenden Schlüssel nicht einmal antwortet.
