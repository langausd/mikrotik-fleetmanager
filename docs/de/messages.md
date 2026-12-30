# Meldungen von cfm

Erzeugt von `tools/i18n.py catalog` aus `cfm/i18n/de.tsv` und den Tabellen der Feature-Module (`cfm/work/lib/*.de.tsv`), nicht von Hand ändern. Jede Meldung beginnt mit ihrer ID `cfm-XXXnnn` (DG1.7.2). Werte für Auswertungen stehen direkt nach der ID mit Doppelpunkt (`cfm-WIF033:3 …`), `{name}` steht für einen eingesetzten Wert. Im Log stehen Umlaute als ae/oe/ue/ss (der Remote-Syslog von RouterOS kann kein UTF-8), in Ausgaben der Befehle wie hier. Die ID bleibt in allen Sprachen gleich: die englische Fassung steht in [../en/messages.md](../en/messages.md).

[APL](#apl) · [AUT](#aut) · [BRD](#brd) · [BST](#bst) · [CHK](#chk) · [CHW](#chw) · [DNS](#dns) · [LEA](#lea) · [MGR](#mgr) · [NBX](#nbx) · [NET](#net) · [NTF](#ntf) · [ONB](#onb) · [ROS](#ros) · [RTR](#rtr) · [SEC](#sec) · [SHW](#shw) · [SNF](#snf) · [SYS](#sys) · [TLS](#tls) · [WIF](#wif) · [XFB](#xfb) · [XBD](#xbd) · [XIS](#xis) · [XPS](#xps) · [XSN](#xsn) · [XSK](#xsk) · [XTL](#xtl) · [XRP](#xrp) · [XSS](#xss) · [XDD](#xdd) · [XDN](#xdn) · [XDQ](#xdq) · [XIP](#xip) · [XST](#xst) · [XWG](#xwg)

<a id="apl"></a>
## APL – Apply und Agent auf dem Gerät

| ID | Meldung |
|---|---|
| `cfm-APL001` | `WLAN im lokalen Fallback - kein CAPsMAN verbunden` |
| `cfm-APL002` | `Export fehlgeschlagen: {e}` |
| `cfm-APL003` | `Manifest ohne MAC - verworfen` |
| `cfm-APL004` | `Manifest-MAC ungültig - verworfen` |
| `cfm-APL007` | `Hash stimmt nicht: {fe} ({info})` |
| `cfm-APL008` | `Apply startet, obwohl ein Manager-Befehl noch Daten importiert (120 s gewartet)` |
| `cfm-APL009` | `Apply wartete {mw} s auf einen Manager-Befehl` |
| `cfm-APL010` | `({cur} im Probelauf übersprungen, {n} Objekte daraus beibehalten)` |
| `cfm-APL011` | `post.json nicht geschrieben: {e3}` |
| `cfm-APL012` | `Agent läuft bereits - neuer Versuch in 30 s` |
| `cfm-APL013` | `Agent läuft bereits - bitte später erneut` |
| `cfm-APL014` | `kein Geräteschlüssel cfm:key - Gerät ist nicht enrolled ($cfmEnroll am Manager)` |
| `cfm-APL015` | `Plan-Manifest nicht abrufbar` |
| `cfm-APL021` | `nach dem Neustart kein Manager erreichbar - Bridge-Ports werden neu gestartet` |
| `cfm-APL022` | `Manager nach dem Neustart der Bridge-Ports wieder erreichbar` |
| `cfm-APL023` | `Manifest nicht abrufbar - neuer Versuch in {w}` |
| `cfm-APL024` | `Watchdog - Manager erreichbar, v{pending} bestätigt` |
| `cfm-APL025` | `Watchdog - kein Manager erreichbar nach Apply v{pending} -> Rollback` |
| `cfm-APL026` | `kein Manager erreichbar` |
| `cfm-APL027` | `v{v} ist als fehlerhaft markiert - übersprungen (force am Manager: $cfmPush host={name} force=yes)` |
| `cfm-APL028` | `wende v{v} an (Rollen: base,{role})` |
| `cfm-APL029` | `Apply v{v} fehlgeschlagen ({aerr}) -> Rollback` |
| `cfm-APL031` | `RouterOS {tv} nicht installiert - Auftrag fehlgeschlagen` |
| `cfm-APL032` | `RouterOS {tv}: {via} bietet {lv} - nichts installiert` |
| `cfm-APL033` | `Platz fehlt: {free} KB frei, {req} KB nötig` |
| `cfm-APL034` | `RouterOS {tv}: zu wenig Platz ({free} KB frei, {req} KB nötig) - nichts geladen` |
| `cfm-APL035` | `Paket-Download fehlgeschlagen: {fn}` |
| `cfm-APL036` | `Paketgröße stimmt nicht: {fn}` |
| `cfm-APL037` | `Fenster verpasst {at}, neuen Auftrag erteilen` |
| `cfm-APL038` | `RouterOS {tv}: Wartungsfenster {at} verpasst` |
| `cfm-APL039` | `RouterOS {tv} geplant für {at}` |
| `cfm-APL040` | `Neustart für {tv}` |
| `cfm-APL041` | `geplantes RouterOS-Update verworfen` |
| `cfm-APL042` | `RouterBOARD-Firmware {rbUpg} nach dem Neustart nicht aktiv (aktuell {rbCur}) - kein weiterer Neustart, /system/routerboard/upgrade von Hand` |
| `cfm-APL043` | `RouterBOARD-Firmware {rbUpg} flashen fehlgeschlagen: {e}` |
| `cfm-APL044` | `RouterBOARD-Firmware {rbUpg} geflasht (aktuell {rbCur}) - Neustart zum Aktivieren` |
| `cfm-APL045` | `{nm} (VLAN {pv}) in cfm-iso nachgetragen` |
| `cfm-APL046` | `cfm-iso: Verweis auf {cm} entfernt (Interface neu angelegt)` |
| `cfm-APL047` | `cfm-iso nicht nachgetragen: {e}` |
| `cfm-APL048` | `TLS: {e}` |
| `cfm-APL049` | `Neustart für RouterOS-Update ({boot})` |
| `cfm-APL050` | `override respektiert: {m} {k}` |
| `cfm-APL051` | `Regelblock {m} {k} neu aufgebaut ({l} Einträge)` |
| `cfm-APL052` | `entfernen fehlgeschlagen: {m} {k}: {e}` |
| `cfm-APL053` | `.rsc fehlt im Manifest (DG4.6)` |
| `cfm-APL054` | `unbekanntes Port-Profil: ` |
| `cfm-APL055` | ` (fehlt in profiles.rsc)` |
| `cfm-APL057` | `fehlgeschlagen {tv}` |
| `cfm-APL058` | `fehlgeschlagen: {via} bietet {lv} statt {tv} ({st})` |
| `cfm-APL059` | `geplant {tv} am {at}` |
| `cfm-APL060` | `übernommen: {m} {k}` |
| `cfm-APL061` | `neu: {m} {k}` |
| `cfm-APL062` | `geändert: {m} {k}:{s}` |
| `cfm-APL063` | `gesetzt: {m}:{s}` |
| `cfm-APL064` | `entfernt: {m} {k}` |
| `cfm-APL065` | `audit {op} {ref} {m}{sum}` |
| `cfm-APL070` | `:{v} v{v} angewendet {st}` |
| `cfm-APL074` | `Watchdog - Apply läuft noch, einmal ausgesetzt: nächste Prüfung nach einem weiteren Intervall, dann auch bei hängendem Apply Rollback` |
| `cfm-APL075` | `{f} per Name nicht lesbar, über die Dateiliste gelesen (Versuch {t})` |
| `cfm-APL076` | `Datei {f} nicht lesbar ({n} Versuche)` |
| `cfm-APL077` | `kurzlebige Dateien aus {dir}/ entfernt ({n}) - Manifeste und Ausgaben liegen jetzt unter {tmp} (RAM, schont den Flash)` |
| `cfm-APL078` | `v{v} nicht angewendet: zu wenig Platz für die Sicherung ({free} KB frei, nötig {req} KB) - alte Dateien vom Flash löschen` |
| `cfm-APL079` | `Dateien von v{v} nach dem Neustart neu geladen (dl/ liegt im RAM)` |
| `cfm-APL080` | `Dateien der angewendeten Version nicht ladbar: {e}` |
| `cfm-APL081` | `v{v} geprüft (Reapply), nichts zu ändern` |

<a id="aut"></a>
## AUT – Automatik des Managers

| ID | Meldung |
|---|---|
| `cfm-AUT001` | `{name} meldet nach dem Push Secrets v{sv} (Vault v{vv}) - Secret-Push sofort` |
| `cfm-AUT002` | `Spiegel v{v} unvollständig, neuer Versuch beim nächsten Lauf` |
| `cfm-AUT003` | `Spiegel: kein Platz für {fn} ({sz} MB) - Geräte laden es nach einer Beförderung nicht` |
| `cfm-AUT004` | `Spiegel: Paket {fn} nicht abgerufen` |
| `cfm-AUT005` | `Spiegel: Pakete {fv} entfernt (kein offener Auftrag)` |
| `cfm-AUT006` | `Spiegel abgebrochen: {me}` |
| `cfm-AUT009` | `tick collect` |
| `cfm-AUT010` | `tick promote` |
| `cfm-AUT011` | `tick secrets` |
| `cfm-AUT012` | `tick upgrade` |
| `cfm-AUT013` | `tick net` |
| `cfm-AUT014` | `tick hook` |
| `cfm-AUT015` | `tick notify` |
| `cfm-AUT016` | `tick ende` |
| `cfm-AUT017` | `tick: {e}` |
| `cfm-AUT018` | `onb-tick: {e}` |

<a id="brd"></a>
## BRD – Branding-Paket (Stub, Login-Seite)

| ID | Meldung |
|---|---|
| `cfm-BRD010` | `Stub: Onboarding-Schlüssel nicht importiert: {e}` |
| `cfm-BRD012` | `Stub: Onboarding-Zustand hergestellt (DHCP in VLAN 88, 192.168.88.1, Schlüssel für admin)` |
| `cfm-BRD013` | `Stub (CAP-Modus): Onboarding-Zustand hergestellt (DHCP in VLAN 88, 192.168.88.1, Schlüssel für admin, CAP an)` |

<a id="bst"></a>
## BST – Bootstrap

| ID | Meldung |
|---|---|
| `cfm-BST002` | `inventory.rsc nicht lesbar: {e}` |
| `cfm-BST003` | `myname "{myname}" steht nicht im Inventar ({invf}). Bekannt:{known}` |
| `cfm-BST005` | `Gerät ist bereits Manager: kein Reset (für einen Neuaufbau erst von Hand zurücksetzen oder clean=no)` |
| `cfm-BST006` | `diese Datei muss als {me} im Wurzelverzeichnis liegen` |
| `cfm-BST007` | `User {admin} fehlt: admin im Kopf anpassen` |
| `cfm-BST008` | `Bootstrap - Reset auf leere Config, danach läuft der Bootstrap automatisch weiter` |
| `cfm-BST011` | `Reset läuft` |
| `cfm-BST012` | `Bootstrap Stufe 2 nach dem Reset` |
| `cfm-BST013` | `Bootstrap - post fehlgeschlagen: {e}` |
| `cfm-BST014` | `Bootstrap - post erledigt` |
| `cfm-BST015` | `Bootstrap - Übergabe an cfm folgt nach dem Hochfahren` |
| `cfm-BST016` | `Bootstrap Stufe 2 fehlgeschlagen: {e}` |
| `cfm-BST018` | `Scheduler cfm-bootstrap-3 fehlt` |
| `cfm-BST019` | `Bootstrap - Übergabe an cfm erfolgt` |
| `cfm-BST020` | `Bootstrap - Übergabe an cfm noch nicht möglich: {e}` |
| `cfm-BST021` | `Bootstrap Stufe 3 als cfm` |
| `cfm-BST022` | `Host-Key-Export ohne ed25519-Datei - /ip/ssh/print prüfen (host-key-type)` |
| `cfm-BST023` | `Bootstrap fehlgeschlagen: {err}` |
| `cfm-BST024` | `Bootstrap fehlgeschlagen: {err}` |
| `cfm-BST025` | `Primary-Manager bereit` |
| `cfm-BST030` | `Seed fehlt: {b}/work/ hochladen (tools/upload-seed.sh)` |
| `cfm-BST032` | `Bridge heißt {br}: vor dem Bootstrap ohne Reset in bridge umbenennen (Admin-Guide 7.3)` |

<a id="chk"></a>
## CHK – Prüfung der Site-Daten ($cfmCheck)

| ID | Meldung |
|---|---|
| `cfm-CHK001` | `wireguard.rsc: peers vorhanden, aber net fehlt` |
| `cfm-CHK002` | `wireguard.rsc: net {vn} überlappt mit VLAN {vid}` |
| `cfm-CHK003` | `wireguard.rsc: peer {k}: pubkey fehlt` |
| `cfm-CHK004` | `wireguard.rsc: peer {k}: addr fehlt` |
| `cfm-CHK005` | `wireguard.rsc: peer {k}: addr {ad} doppelt vergeben ({ad2})` |
| `cfm-CHK007` | `{sw}Name nur aus Kleinbuchstaben, Ziffern und "-" (wird Zone und Interface wg-site-<Name>)` |
| `cfm-CHK008` | `{sw}Name ist schon eine Zone in vlans.rsc` |
| `cfm-CHK009` | `{sw}unbekannter Schlüssel {k} (pubkey, endpoint, port, nets, domain, dns, via)` |
| `cfm-CHK010` | `{sw}pubkey fehlt - nur vorbereitet (Schlüssel, Zone, Port), ohne Routen und DNS-Weiterleitung, bis der Schlüssel des anderen Standorts eingetragen ist (DR4.3.1)` |
| `cfm-CHK011` | `{sw}nets fehlt (Netze des Standorts, z.B. {{"192.168.20.0/24"}})` |
| `cfm-CHK012` | `{sw}nets: {n} ist kein Netz (a.b.c.d/nn)` |
| `cfm-CHK013` | `{sw}nets: {n} ist das eigene VLAN {vid}` |
| `cfm-CHK014` | `{sw}nets: {n} ist das WG-Netz der Admin-Peers` |
| `cfm-CHK015` | `{sw}port {sp} ist keine Zahl` |
| `cfm-CHK016` | `{sw}port {sp} schon bei {sp2} - je Standort ein eigener Port` |
| `cfm-CHK017` | `{sw}endpoint ohne Port - es gilt 13232` |
| `cfm-CHK018` | `{sw}endpoint {ep}: Port ist keine Zahl` |
| `cfm-CHK019` | `{sw}endpoint {ep}: weder Adresse noch Name` |
| `cfm-CHK020` | `{sw}endpoint fehlt - dieser Standort wartet auf den Verbindungsaufbau der Gegenstelle` |
| `cfm-CHK021` | `{sw}domain {sdom} ist kein Domainname` |
| `cfm-CHK022` | `{sw}domain braucht dns (Resolver des Standorts, z.B. dessen MGMT- oder LAN-Gateway)` |
| `cfm-CHK023` | `{sw}domain ist die eigene Domain (global.rsc)` |
| `cfm-CHK024` | `{sw}dns {sdns} ist keine IPv4-Adresse` |
| `cfm-CHK025` | `wireguard.rsc: self: unbekannter Schlüssel {k} (name, ddns)` |
| `cfm-CHK027` | `{dw}unbekannter Schlüssel {k} (type, url, name, ipUrl, interval)` |
| `cfm-CHK028` | `{dw}type {dt} (dyndns2, cloud oder api)` |
| `cfm-CHK029` | `{dw}url fehlt oder ist keine http(s)-URL (Update-URL des Anbieters, z.B. https://update.dedyn.io/nic/update)` |
| `cfm-CHK030` | `{dw}name fehlt (der eigene DynDNS-Name)` |
| `cfm-CHK031` | `{dw}kein Zugang im Vault - $cfmSecret key=ddns.auth value="user:passwort"` |
| `cfm-CHK032` | `{dw}ipUrl ist keine http(s)-URL` |
| `cfm-CHK033` | `{dw}interval {di} ist keine Zeitangabe (z.B. 5m)` |
| `cfm-CHK034` | `{dw}type api ist vorgemerkt, noch nicht umgesetzt - kein Update` |
| `cfm-CHK035` | `{dw}cloud: der Name gilt je Gerät (<SN>.sn.mynetname.net) - bei VRRP zeigt er auf einen Router, nicht auf den Master` |
| `cfm-CHK037` | `{vw}{as} ist weder internet noch ein Netz (a.b.c.d/nn)` |
| `cfm-CHK038` | `{vw}{as} ist das eigene VLAN {vid2}` |
| `cfm-CHK039` | `{vw}{as} ist das WG-Netz der Admin-Peers` |
| `cfm-CHK040` | `{vw}{as} geht durch den Standort-Tunnel {sn} - die Router setzen dafür kein notrack, Eintrag entfernen` |
| `cfm-CHK041` | `{vw}ohne Router (l3=no) wirkt nicht` |
| `cfm-CHK042` | `{vw}+ limit: bremst diesen Verkehr nur im Upload (Antworten laufen am Router vorbei)` |
| `cfm-CHK043` | `{vw}+ ntp redirect: NTP an Server im Internet wird nicht umgeleitet` |
| `cfm-CHK044` | `{vw}internet wirkt nicht, solange die Zone {z} NAT hat ({t0}) - die Router setzen dann kein notrack` |
| `cfm-CHK046` | `{vw}VID über 255 braucht net (kein Default 192.168.<VID>.0/24) oder l3=no` |
| `cfm-CHK047` | `{vw}vrid wirkt nur bei VID über 255, sonst gilt die VID` |
| `cfm-CHK048` | `{vw}VID über 255 mit VRRP (routerId an {vrN}) braucht vrid 1-255` |
| `cfm-CHK049` | `{vw}VRRP-ID {id} hat schon VLAN {id2} - vrid eindeutig wählen` |
| `cfm-CHK050` | `global.rsc: ipv6.prefix {p6} (Präfix wie 2001:db8:5::/48, Länge 16-64)` |
| `cfm-CHK051` | `global.rsc: ipv6.ula {u6} (ein /48 aus fd00::/8, z.B. fd12:3456:789a::/48)` |
| `cfm-CHK053` | `{vw}wirkt nicht mit l3=no` |
| `cfm-CHK054` | `{vw}{i6} (yes oder Subnetz-ID aus 1-4 Hex-Ziffern)` |
| `cfm-CHK055` | `{vw}Subnetz-ID {sid} passt nicht in ipv6.prefix {p6} ({pl} Bit) - eigene ID setzen, z.B. "ipv6"="1"` |
| `cfm-CHK056` | `{vw}ipv6.prefix ist ein /64: nur ein VLAN mit Subnetz-ID 0` |
| `cfm-CHK057` | `{vw}Subnetz-ID {sid} hat schon VLAN {n}` |
| `cfm-CHK058` | `{vw}geht nicht mit isolate (der Filter isolierter VLANs kennt nur IPv4, DP3.1)` |
| `cfm-CHK059` | `vlans.rsc: IPv6 ohne ipv6.prefix und ipv6.ula in global.rsc - Adressen nur per DHCPv6-PD (Hostfile wan.dhcp6=yes am Router)` |
| `cfm-CHK060` | `vlans.rsc: IPv6 mit VRRP (routerId an {vrN}): nur der Router mit routerId 1 macht IPv6, ohne Umschalten (DR5.1)` |
| `cfm-CHK066` | `lib/lib.rsc nicht geladen: Prüfung von VLAN-Netzen und Policy-Zielen nicht möglich` |
| `cfm-CHK067` | `Daten in work/ nicht ladbar: {le}` |
| `cfm-CHK070` | `profiles.rsc: {pn}: untag {u} ist kein VLAN` |
| `cfm-CHK071` | `profiles.rsc: {pn}: unbekannte VLANs/Zonen:{bs}` |
| `cfm-CHK073` | `{w}muss ein Host-Anteil 1-254 sein` |
| `cfm-CHK074` | `{w}wirkt nur mit dhcp` |
| `cfm-CHK075` | `{w}liegt im DHCP-Bereich {dh}` |
| `cfm-CHK076` | `{w}ist das Gateway selbst (Eintrag überflüssig)` |
| `cfm-CHK077` | `leases.rsc: VLAN {vid} fehlt in vlans.rsc` |
| `cfm-CHK078` | `leases.rsc: VLAN {vid} ohne DHCP der Router - die Leases wirken nicht` |
| `cfm-CHK080` | `{w}Name nur aus Buchstaben, Ziffern und "-" (DNS)` |
| `cfm-CHK081` | `{w}Name schon in VLAN {ln}` |
| `cfm-CHK082` | `{w}MAC fehlt oder ungültig (AA:BB:CC:DD:EE:FF)` |
| `cfm-CHK083` | `{w}MAC schon bei {mac}` |
| `cfm-CHK084` | `{w}wifi: MAC schon mit wifi in VLAN {mac} - nur ein VLAN je MAC` |
| `cfm-CHK085` | `{w}wifi: lokal verwaltete (zufällige) MAC - wechselt das Gerät sie, gilt wieder das VLAN der SSID` |
| `cfm-CHK086` | `{w}wifi: VLAN {vid} fehlt im AP-Uplink-Profil trunk-ap` |
| `cfm-CHK087` | `{w}wifi nur "yes" oder "no"` |
| `cfm-CHK088` | `{w}allow als Liste {{"*liste";"liste2"}}` |
| `cfm-CHK089` | `{w}allow {t0}: Liste {t} fehlt in global.rsc allow` |
| `cfm-CHK090` | `{w}allow {t0}: ungültiges NAT-Kennzeichen (*liste oder liste@Adresse)` |
| `cfm-CHK091` | `{w}allow wirkt nicht - VLAN ohne Routing (l3=no)` |
| `cfm-CHK092` | `{w}ip ist die Adresse des Gateways` |
| `cfm-CHK093` | `{w}ip ist dhcpGw (Gateway der Clients)` |
| `cfm-CHK094` | `{w}ip schon bei {h}` |
| `cfm-CHK095` | `{w}.251-.254 nutzen VRRP-Router als eigene Adresse (routerId 1-4)` |
| `cfm-CHK096` | `leases.rsc: Name {hn} ist auch ein Gerät (gleicher DNS-Name)` |
| `cfm-CHK097` | `vlans.rsc: VLAN {vid}: ntp {nt} (nur redirect)` |
| `cfm-CHK098` | `vlans.rsc: VLAN {vid}: ntp redirect ohne Router (l3=no) wirkt nicht` |
| `cfm-CHK099` | `{dn}unbekannter Schlüssel {k} (servers, cache, adlists, allow, forward, log, self, records)` |
| `cfm-CHK100` | `{dn}servers: {a} ist keine IPv4-Adresse` |
| `cfm-CHK101` | `{dn}cache {dc} (z.B. 64M, Einheiten k/M/G oder KiB als Zahl)` |
| `cfm-CHK102` | `{dn}adlists ohne cache - die Listen liegen im DNS-Cache (RouterOS-Standard 2M), je 100 000 Namen gut 7 MB` |
| `cfm-CHK103` | `{dn}adlists: {us} ohne https (keine Zertifikatsprüfung)` |
| `cfm-CHK104` | `{dn}adlists: {us} ist keine http(s)-URL` |
| `cfm-CHK105` | `{dn}allow: {a} ist kein Domainname` |
| `cfm-CHK106` | `{dn}forward: {fd} ist kein Domainname` |
| `cfm-CHK107` | `{dn}forward {fd}: {a} ist keine IPv4-Adresse` |
| `cfm-CHK108` | `{dn}log memory {dlm} (Zeilen als Zahl, 0 = aus)` |
| `cfm-CHK109` | `{dn}log syslog {dls} (yes oder no)` |
| `cfm-CHK110` | `{dn}log syslog=yes wirkt nur mit syslog in global.rsc` |
| `cfm-CHK111` | `{dn}self: unbekannter Schlüssel {k} (zones, deny, hours, user, name, addr)` |
| `cfm-CHK112` | `{dn}self ohne zones - Selbstbedienung aus` |
| `cfm-CHK113` | `{dn}self zones: keine geroutete Zone {z} in vlans.rsc` |
| `cfm-CHK114` | `{dn}self deny: {a} ist kein Domainname (klein geschrieben)` |
| `cfm-CHK115` | `{dn}self hours {sh} (Stunden, 1 bis 168)` |
| `cfm-CHK116` | `{dn}self user {su} (Kleinbuchstaben, nicht einer der users oder der capsmanApi-User)` |
| `cfm-CHK117` | `{dn}self: Passwort fehlt, $cfmSecret key=user.{su} value=... (bis dahin ist der User aus)` |
| `cfm-CHK118` | `{dn}self braucht log memory (das Lesezeichen liest den RAM-Puffer cfmdns)` |
| `cfm-CHK119` | `{dn}self ohne notify.url in global.rsc - Freischaltungen werden nicht gemeldet` |
| `cfm-CHK120` | `{dn}self ohne servers: Freischaltungen gehen an wan.dns der Router, ein Router ohne wan.dns bekommt keine Selbstbedienung` |
| `cfm-CHK121` | `vlans.rsc: VLAN {vid}: {f} {lv} (Download/Upload, z.B. 50M/10M; Einheiten k, M, G ohne Komma)` |
| `cfm-CHK122` | `vlans.rsc: VLAN {vid}: limit ohne Router-Interface (l3=no) oder Subnetz wirkt nicht` |
| `cfm-CHK123` | `{vw}isolate {is} (yes oder no)` |
| `cfm-CHK124` | `{vw}das Onboarding-VLAN nicht isolieren` |
| `cfm-CHK125` | `{vw}isolate ohne Router (l3=no) - die Clients erreichen nur Broadcast und die Ausnahmen` |
| `cfm-CHK126` | `{vw}isolateAllow {a}: weder MAC-Adresse noch Name mit MAC in leases.rsc (VLAN {vid})` |
| `cfm-CHK127` | `{vw}isolateAllow wirkt nur mit isolate=yes` |
| `cfm-CHK128` | `global.rsc: services nennt unbekannten Dienst {sn} (RouterOS-Namen: telnet, ftp, www, www-ssl, reverse-proxy, api, api-ssl, ssh, winbox)` |
| `cfm-CHK129` | `global.rsc: services: Port {pk} doppelt ({pk2}, {sn})` |
| `cfm-CHK130` | `global.rsc: policy nennt Zone {z}, kein VLAN hat diese Zone (und kein Standort in wireguard.rsc heißt so)` |
| `cfm-CHK131` | `global.rsc: policy {z} -> {t0}: Liste fehlt in allow` |
| `cfm-CHK132` | `global.rsc: policy {z} -> unbekannte Zone {t}` |
| `cfm-CHK133` | `global.rsc: policy {z} -> {t0}: NAT nur für wan, mtupdate und allow:<Liste>` |
| `cfm-CHK134` | `global.rsc: policy {z} -> {t0}: ungültiges NAT-Kennzeichen (*ziel oder ziel@Adresse)` |
| `cfm-CHK135` | `global.rsc: allow {ln} ist keine Liste` |
| `cfm-CHK136` | `global.rsc: allow {ln}: {e} - Ports als ziel:tcp/443,8883 oder ziel:udp/123` |
| `cfm-CHK137` | `global.rsc: allow {ln}: {e} - Domain-Freigabe als *.domain.example (samt Subdomains)` |
| `cfm-CHK138` | `global.rsc: mgmtAccess nennt unbekannte Zone {z}` |
| `cfm-CHK139` | `global.rsc: mgmtVlan {mgmtVlan} fehlt in vlans.rsc` |
| `cfm-CHK140` | `inventory: {l} und {n} unterscheiden sich nur in der Schreibweise - host= trifft sie nicht eindeutig` |
| `cfm-CHK152` | `inventory: MGMT-IP {ip} doppelt ({ip2}, {n})` |
| `cfm-CHK153` | `inventory: {n}: Rolle {r} ohne roles/{r2}.rsc` |
| `cfm-CHK154` | `inventory: {n} hat das Paket wifi-qcom-ac - SSIDs bekommen dort ihr VLAN nicht vom CAPsMAN` |
| `cfm-CHK155` | `inventory: {n} hat kein hosts/{n2}.rsc` |
| `cfm-CHK159` | `{pw}Name nur a-z0-9` |
| `cfm-CHK160` | `{pw}port fehlt` |
| `cfm-CHK161` | `{pw}Port {pp} hat kein Profil (ports/portDefault)` |
| `cfm-CHK162` | `{pw}alt fehlt` |
| `cfm-CHK163` | `{pw}button = mode, reset oder no` |
| `cfm-CHK164` | `hosts/{n}.rsc: portSwitch: button nur an einem Eintrag` |
| `cfm-CHK165` | `hosts/{n}.rsc: {ps}: unbekanntes Port-Profil {sp} - fehlt in profiles.rsc (Profile einer neueren Vorlage nachtragen, Admin-Guide 4 "profiles.rsc")` |
| `cfm-CHK166` | `hosts/{n}.rsc: {ps}: VLAN {arg} fehlt in vlans.rsc` |
| `cfm-CHK167` | `hosts/{n}.rsc: {ps}: isoliertes VLAN {arg} an einem Port mit getaggten VLANs - dort wird nicht isoliert (nur reine Access-Ports)` |
| `cfm-CHK168` | `hosts/{n}.rsc: {arg} und {ps} liegen beide untagged in VLAN {arg2}; mit stp=none fängt keine Bridge die Schleife ab` |
| `cfm-CHK169` | `hosts/{n}.rsc: mehrere Ports mit getaggten VLANs bei stp=none; mit stp=none fängt keine Bridge die Schleife ab` |
| `cfm-CHK171` | `{bw}mode {md} (802.3ad oder active-backup)` |
| `cfm-CHK172` | `{bw}slaves fehlt` |
| `cfm-CHK173` | `{bw}Port {x} steckt schon in {x2}` |
| `cfm-CHK174` | `{bw}Port {x} ist Slave, sein Eintrag unter ports gilt nicht` |
| `cfm-CHK175` | `{bw}primary {pp} ist kein Slave` |
| `cfm-CHK176` | `{bw}kein Profil unter ports - der Bond kommt nicht in die Bridge` |
| `cfm-CHK177` | `{mw}Port {x} steckt in {x2} und {bn}` |
| `cfm-CHK178` | `{mw}Bond {bn} steht auch im Hostfile` |
| `cfm-CHK179` | `{mw}Port {x} ({bn}) steht auch im Hostfile unter ports/bonds` |
| `cfm-CHK180` | `hosts/{n}.rsc: links {lp}: {pe} steht nicht im Inventar` |
| `cfm-CHK181` | `hosts/{n}.rsc: capsmanRadios ohne Rolle capsman - wirkt nur auf dem CAPsMAN` |
| `cfm-CHK182` | `{mw}nodes braucht genau zwei Geräte` |
| `cfm-CHK183` | `{mw}{x} steht nicht im Inventar` |
| `cfm-CHK184` | `{mw}{x} ist schon Knoten von {x2}` |
| `cfm-CHK185` | `{mw}peer: keine Ports für {x}` |
| `cfm-CHK186` | `{mw}{n0} (Ring {r0}) und {n1} (Ring {r1}) in denselben Ring legen - sonst läuft ein Knoten mit MLAG, der andere ohne` |
| `cfm-CHK187` | `{mw}primary muss {n0} oder {n1} sein` |
| `cfm-CHK188` | `{mw}STP-Priorität von {n0} und {n1} verschieden - stpPrio im Paar setzen` |
| `cfm-CHK189` | `{mw}bonds {bn}: id fehlt (Zahl ab 1)` |
| `cfm-CHK190` | `{mw}bonds {bn}: keine Ports für {x}` |
| `cfm-CHK191` | `inventory: kein Gerät hat die Rolle capsman - niemand steuert das WLAN. Gib sie genau einem Gerät, z.B. dem Manager: switch,capsman,manager (DW1.5.1)` |
| `cfm-CHK192` | `inventory: Rolle capsman mehrfach vergeben ({cmn}) – nur ein CAPsMAN vorgesehen (DW1.5)` |
| `cfm-CHK193` | `global.rsc: notify url {nu} ist keine http(s)-URL` |
| `cfm-CHK194` | `global.rsc: notify {nk}={nv} ist keine Zeitangabe (z.B. 30m, 14d)` |
| `cfm-CHK195` | `global.rsc: notify muss ein Array sein ({{"url"=…}})` |
| `cfm-CHK196` | `global.rsc: capsmanApi from: {a} ist keine IPv4-Adresse/kein Netz` |
| `cfm-CHK197` | `global.rsc: capsmanApi user {au} steht auch in users (Admin) - eigenen Namen wählen` |
| `cfm-CHK198` | `Vault: Passwort des API-Users fehlt, $cfmSecret key=user.{au} value=...` |
| `cfm-CHK199` | `global.rsc: snmp from: {a} ist keine IPv4-Adresse/kein Netz` |
| `cfm-CHK200` | `global.rsc: snmp auth={sa} unbekannt (SHA1\|SHA256\|SHA384\|SHA512)` |
| `cfm-CHK201` | `Vault: SNMP-Passwort fehlt, $cfmSecret key={k} value=...` |
| `cfm-CHK202` | `Vault: {k} ist kürzer als 8 Zeichen (RouterOS lehnt es ab)` |
| `cfm-CHK203` | `global.rsc: snmp muss ein Array sein ({{"from"=…}})` |
| `cfm-CHK204` | `global.rsc: syslogFormat={slf} unbekannt (syslog\|default)` |
| `cfm-CHK205` | `global.rsc: wifiDebug nennt {dn}, nicht im Inventar (Groß/Klein wie dort)` |
| `cfm-CHK206` | `global.rsc: wifiDebug {dn}={ln}: RAM-Zeilen 1000-100000` |
| `cfm-CHK207` | `global.rsc: wifiDebug an ({wdg} Gerät(e)) - Puffer cfmwdebug wieder abschalten, wenn die Messung vorbei ist` |
| `cfm-CHK208` | `global.rsc: wifiDebug muss ein Array sein ({{"<Gerät>"=50000}})` |
| `cfm-CHK209` | `lib/mgr-checkw.rsc fehlt: WLAN-Daten nicht geprüft - Framework hochladen: tools/upload-seed.sh` |
| `cfm-CHK210` | `lib/mgr-checkn.rsc fehlt: wireguard.rsc nicht geprüft - Framework hochladen: tools/upload-seed.sh` |
| `cfm-CHK211` | `{rel}: {u} steht nicht in global.rsc users - die Keys wirken nirgends` |
| `cfm-CHK212` | `global.rsc users: cfm-cert ist der User des Zertifikat-Signers (DS3.6) - anderen Namen wählen` |
| `cfm-CHK213` | `global.rsc users: cfm-lease ist der User für Leases von außen (DN1.3) - anderen Namen wählen` |
| `cfm-CHK214` | `global.rsc users: cfm-netbox ist der User des NetBox-Abgleichs (DT2.3) - anderen Namen wählen` |
| `cfm-CHK215` | `{rel}: Zeile {ln}: kein gültiger OpenSSH-Public-Key ("<typ> <base64> [kommentar]", Typ ssh-ed25519, ssh-rsa oder sk-ssh-ed25519@openssh.com, keine Optionen wie command=... davor)` |
| `cfm-CHK216` | `lib/{m}.rsc fehlt, {why} nutzt das Feature (DG4.6) - Framework hochladen: tools/upload-seed.sh` |
| `cfm-CHK219` | `{w}ip = Host-Anteil 1-{hmax}` |
| `cfm-CHK220` | `{mw}mlag-id {id} doppelt ({a}, {bn})` |
| `cfm-CHK221` | `{dn}leer oder kein Array - Einträge als "name"="wert" (dns.rsc, DN3.3)` |
| `cfm-CHK222` | `{dn}{v} ist kein gültiger Name` |
| `cfm-CHK223` | `{dn}{name} gibt es schon ({src}) - RouterOS lehnt den zweiten Eintrag ab, der Apply scheiterte` |
| `cfm-CHK226` | `{dn}{name}: unbekannter Schlüssel {k} (a, aaaa, cname, ttl, sub)` |
| `cfm-CHK227` | `{dn}{name}: ungültiger Wert {v} (ttl als Zeit wie 1h oder 1d, sub yes/no)` |
| `cfm-CHK228` | `{dn}{name}: {f}={v} passt nicht zum Typ des Werts (IPv4 = a, IPv6 = aaaa, Name = cname)` |
| `cfm-CHK229` | `{dn}{name}: CNAME und weitere Einträge für denselben Namen - ein CNAME steht allein` |
| `cfm-CHK230` | `{dn}{name} steht auch in {f} - dort entfernen (im selben Release), sonst scheitert der Apply mit "entry already exists"` |
| `cfm-CHK232` | `{dn}{name}: {v} nimmt RouterOS als Eintrag nicht an (bad A data) - Sperren gehen über adlists` |
| `cfm-CHK233` | `{sw}via {via} unbekannt - nur "wan" (Standort über den Internet-Router, DR4.3.2)` |
| `cfm-CHK234` | `{sw}via=wan wirkt mit pubkey nicht mehr (Tunnel statt Internet-Router) - Eintrag entfernen` |
| `cfm-CHK235` | `{dn}self name {sn} ist kein gültiger Name (Label oder voller Name, klein)` |
| `cfm-CHK236` | `{dn}self name und addr gehören zusammen, addr als IPv4-Adresse (name={sn}, addr={sa})` |
| `cfm-CHK237` | `{dn}self name {sn} ohne tls.signer oder www-ssl in services - die Selbstbedienung bleibt bei http` |
| `cfm-CHK238` | `capsmanApi: "sslPort" ist keine Zahl ({csp})` |
| `cfm-CHK239` | `global.rsc sshHostKeys: "pin" oder "off", nicht "{shk}"` |
| `cfm-CHK240` | `global.rsc hook.hostKey: OpenSSH-Format "ssh-ed25519 AAAA..." (z.B. aus ssh-keyscan -t ed25519 <host>)` |
| `cfm-CHK241` | `sshHostKeys=pin: keine Adresse aus managers gehört zu einem Manager mit Host-Key im Inventar - die Geräte erreichten danach keinen Manager mehr` |
| `cfm-CHK242` | `sshHostKeys=pin: privater Host-Key von {n} nicht im Vault - $cfmHostKeySave host={n} (für den Ersatz des Managers, $cfmHostKeyRestore)` |
| `cfm-CHK243` | `sshHostKeys=pin: hook.host ohne hook.hostKey - die externe Sicherung scheitert an der Host-Key-Prüfung` |
| `cfm-CHK244` | `sshHostKeys=pin: zur Adresse {ip} aus managers gibt es keinen Manager mit Host-Key im Inventar - die Geräte nutzen sie nicht, bis er aufgenommen ist` |
| `cfm-CHK245` | `capsmanApi: "ssl" ist "yes" oder "no", nicht "{cs}"` |
| `cfm-CHK246` | `capsmanApi ohne "ssl"="yes": das Passwort des API-Users geht beim Login unverschlüsselt durchs Netz - "ssl"="yes" empfohlen (api-ssl, Admin-Guide 11.1)` |
| `cfm-CHK247` | `capsmanApi: "plain" wirkt nur mit "ssl"="yes"` |
| `cfm-CHK248` | `global.rsc sshHostKeys ist nicht gesetzt, SSH-Host-Keys bleiben ungeprüft. In einem späteren Release wird "pin" Standard - jetzt mit "pin" einschalten (Admin-Guide 13) oder mit "off" bewusst aus lassen` |

<a id="chw"></a>
## CHW – Prüfung der WLAN-Daten ($cfmCheck)

| ID | Meldung |
|---|---|
| `cfm-CHW001` | `wifi.rsc: SSID {k}: VLAN {vv} fehlt in vlans.rsc` |
| `cfm-CHW002` | `wifi.rsc: SSID-Schlüssel cap ist reserviert (Datapath cfm-cap der APs, DW1.3)` |
| `cfm-CHW003` | `wifi.rsc: SSID {k}: switch = on oder off (Grundzustand)` |
| `cfm-CHW004` | `wifi.rsc: SSID {k}: die Master-SSID ist nicht schaltbar` |
| `cfm-CHW005` | `wifi.rsc: SSID {k}: schaltbar nur mit Schlüssel aus Kleinbuchstaben und Ziffern` |
| `cfm-CHW006` | `wifi.rsc: SSID {k}: switch gilt nur für den CAPsMAN, im lokalen Fallback sendet sie trotzdem` |
| `cfm-CHW007` | `wifi.rsc: SSID {k}: autoOff {ao} ist keine Dauer (z.B. 50h)` |
| `cfm-CHW008` | `wifi.rsc: SSID {k}: autoOff wirkt nur mit switch` |
| `cfm-CHW009` | `wifi.rsc: SSID {k}: ppskOnly = yes oder no` |
| `cfm-CHW010` | `wifi.rsc: SSID {k}: ppskOnly braucht mindestens einen Eintrag unter ppsk` |
| `cfm-CHW011` | `wifi.rsc: SSID {k}: die Master-SSID braucht eine eigene Passphrase (kein ppskOnly)` |
| `cfm-CHW012` | `Vault: WLAN-Passphrase fehlt, $cfmSecret key=psk.{k} value=...` |
| `cfm-CHW013` | `wifi.rsc: Kanal {b} (6 GHz) braucht "sec"="wpa3-psk" und "pmf"="required"` |
| `cfm-CHW014` | `wifi.rsc: mlo={mlo} unbekannt (disabled\|auto\|all\|master)` |
| `cfm-CHW015` | `wifi.rsc: SSID {k}: mlo = enabled oder disabled` |
| `cfm-CHW016` | `wifi.rsc: SSID {k}: MLO nur zusammen mit der Master-SSID {mmk} (RouterOS: multi-link-mode master oder all)` |
| `cfm-CHW017` | `wifi.rsc: SSID {k}: MLO nur im VLAN der Master-SSID ({mlv}) - es gibt ein mld-datapath je CAP, der Verkehr landete dort` |
| `cfm-CHW018` | `wifi.rsc: MLO auf Band {b} nur an{on}, nicht an{off} - RouterOS nimmt je Regel nur die Master-SSID oder alle (DW2.3.1)` |
| `cfm-CHW019` | `wifi.rsc: MLO an der Master-SSID {mmk} - FT am MLD erst ab RouterOS 7.25 (vorher mieden FT-Clients die Wi-Fi-7-APs); nach dem Umschalten am CAPsMAN cfm-reprov-all (cfm-reprov sieht multi-link-mode nicht); die eigenen Radios des CAPsMAN (capsmanRadios) bleiben ohne MLO` |
| `cfm-CHW020` | `wifi.rsc: ppsk nennt unbekannte SSID {k}` |
| `cfm-CHW021` | `wifi.rsc: PPSK auf SSID {k} braucht sec=wpa2-psk (Multi-Passphrase gibt es nicht mit WPA3)` |
| `cfm-CHW022` | `wifi.rsc: PPSK {k}.{e}: VLAN {vv} fehlt in vlans.rsc` |
| `cfm-CHW023` | `wifi.rsc: PPSK {k}.{e}: VLAN {vv} fehlt im AP-Uplink-Profil trunk-ap` |
| `cfm-CHW024` | `Vault: Passphrase fehlt, $cfmSecret key=ppsk.{k}.{e} value=...` |
| `cfm-CHW025` | `wifi.rsc: ppsk {k}.{e}: VLAN {gv} anders isoliert als VLAN {sv} der SSID - es gilt die Isolation der SSID (DP3.1)` |
| `cfm-CHW026` | `wifi.rsc: radios nennt {apn}, nicht im Inventar` |
| `cfm-CHW027` | `wifi.rsc: radios nennt {apn} ohne Rolle ap oder capsman` |
| `cfm-CHW028` | `wifi.rsc: radios {apn}: Band {bb} fehlt in channels` |
| `cfm-CHW029` | `wifi.rsc: radios {apn} {bb}={fv}: weder Frequenz (MHz), Liste (je mit /20, /40, /80 oder /160) noch off` |
| `cfm-CHW030` | `wifi.rsc: radios {apn} 2={fv}: 2,4 GHz höchstens 40 MHz` |
| `cfm-CHW031` | `wifi.rsc: radios {apn} {bb}: {n} MHz liegt nicht im Band ({lo}-{hi})` |
| `cfm-CHW033` | `{t} - RouterOS kann diesen Block wählen; Breite angeben (z.B. /40)` |
| `cfm-CHW034` | `{t} - schmaler pinnen (z.B. /40)` |
| `cfm-CHW038` | `{t} - anderen Kanal pinnen oder dfs je AP erlauben ("dfs"={{"{apn}"="10min-cac"}})` |
| `cfm-CHW039` | `{t} - RouterOS lässt diesen Kanal aus` |
| `cfm-CHW040` | `wifi.rsc: radios {apn}: alle Bänder off - der AP sendet nichts` |
| `cfm-CHW041` | `wifi.rsc: channels {bb}: dfs nur bei 5 GHz` |
| `cfm-CHW042` | `wifi.rsc: channels {bb}: dfs={dv} unbekannt (no-cac \| 1min-cac \| 10min-cac)` |
| `cfm-CHW043` | `wifi.rsc: dfs nennt {apn}, nicht im Inventar` |
| `cfm-CHW044` | `wifi.rsc: dfs nennt {apn} ohne Rolle ap oder capsman` |
| `cfm-CHW045` | `wifi.rsc: dfs {apn}: nur der Wert, ohne Band (gilt für 5 GHz), z.B. "{apn2}"="10min-cac"` |
| `cfm-CHW046` | `wifi.rsc: dfs {apn}={dv} unbekannt (no-cac \| 1min-cac \| 10min-cac)` |
| `cfm-CHW047` | `wifi.rsc: dfs {apn} wirkt nicht, channels hat kein Band 5` |
| `cfm-CHW048` | `wifi.rsc: dfs 10min-cac an APs mit Fallback ({wl}): auf Wetterradar-Kanälen (5600-5650) ist 5 GHz nach jedem Neuprovisionieren und im Fallback bis zu 10 min still` |
| `cfm-CHW049` | `wifi.rsc: be nennt {apn}, nicht im Inventar` |
| `cfm-CHW050` | `wifi.rsc: be nennt {apn} ohne Rolle ap oder capsman` |
| `cfm-CHW051` | `wifi.rsc: be {apn}: Bänder als Text, z.B. "{apn2}"="5,6"` |
| `cfm-CHW052` | `wifi.rsc: be {apn}: Band {bb} fehlt in channels` |
| `cfm-CHW053` | `wifi.rsc: be {apn} {bb} wirkt nicht, das Band ist dort off` |
| `cfm-CHW054` | `wifi.rsc: txPower nennt {apn}, nicht im Inventar` |
| `cfm-CHW055` | `wifi.rsc: txPower nennt {apn} ohne Rolle ap oder capsman` |
| `cfm-CHW056` | `wifi.rsc: txPower {apn}: je Band angeben, z.B. {{"5"=17}}` |
| `cfm-CHW057` | `wifi.rsc: txPower {apn}: Band {bb} fehlt in channels` |
| `cfm-CHW058` | `wifi.rsc: txPower {apn} {bb}={v}: ganze dBm 1-30` |
| `cfm-CHW059` | `wifi.rsc: txPower {apn} {bb} wirkt nicht, das Band ist dort off` |
| `cfm-CHW060` | `wifi.rsc: others {k}: type {t} unbekannt (zigbee\|thread\|milight-rgbw\|milight-cct\|milight-rgbcct\|ble\|bt)` |
| `cfm-CHW061` | `wifi.rsc: others {k}: ch {ch} liegt nicht in 11-26` |
| `cfm-CHW062` | `wifi.rsc: others {k} und {ok} auf demselben Kanal {c}` |
| `cfm-CHW063` | `wifi.rsc: others {k}: ch {ch} ist weder 11-26 noch auto` |
| `cfm-CHW064` | `wifi.rsc: others {k}: ch gilt nur für zigbee/thread ({t} hat feste Kanäle)` |
| `cfm-CHW065` | `wifi.rsc: others {k}: w {w} ist kein Gewicht (1-200)` |
| `cfm-CHW066` | `wifi.rsc: others {k}: near nennt {apn}, nicht im Inventar` |
| `cfm-CHW067` | `wifi.rsc: others {k}: near nennt {apn} ohne Rolle ap oder capsman` |
| `cfm-CHW068` | `wifi.rsc: radios {apn} 2={pf} überdeckt {k} ({type} Kanal {c}, {fz} MHz)` |
| `cfm-CHW069` | `wifi.rsc: steer: Band {bb} fehlt in channels` |
| `cfm-CHW070` | `wifi.rsc: steer {bb}: threshold {threshold} ist kein Pegel in dBm (-100..-40)` |
| `cfm-CHW071` | `wifi.rsc: steer {bb}: {f} {f2} ist kein Pegel in dBm (-100..-40)` |
| `cfm-CHW072` | `wifi.rsc: steer {bb}: join/hold wirken nur mit drop` |
| `cfm-CHW073` | `wifi.rsc: steer {bb}: hold {hold} ist keine Dauer (z.B. 30s)` |
| `cfm-CHW074` | `wifi.rsc: steer {bb}: join {jn} liegt unter drop {dr} - angemeldete Clients würden sofort getrennt` |
| `cfm-CHW075` | `wifi.rsc: steer {bb}: join = drop - am Rand pendelt ein Client (getrennt, Sekunden später wieder angemeldet); join einige dB über drop setzen (DW2.5)` |
| `cfm-CHW076` | `wifi.rsc: steer {bb}: drop gilt nicht für SSID {k} (VLAN {vlan} isoliert, DP3.1/DW2.5)` |
| `cfm-CHW077` | `wifi.rsc: minSignal {minSignal} ist kein Pegel in dBm (-100..-40)` |
| `cfm-CHW080` | `wifi.rsc: minSignal {ms} gilt bei der Anmeldung nur auf {wo} (und für isolierte SSIDs); mit Trennschwelle gilt join: {jl} (DW2.5)` |
| `cfm-CHW081` | `wifi.rsc: fallback an der Master-SSID {k} ist überflüssig (DW1.6)` |
| `cfm-CHW082` | `wifi.rsc: SSID {k}: fallback = yes oder no` |
| `cfm-CHW083` | `wifi.rsc: SSID {k}: fallback mit switch - im lokalen Fallback sendet sie unabhängig vom Schalter` |
| `cfm-CHW084` | `wifi.rsc: channels 5: {over} MHz mit bis zu {w5} MHz reicht über 5725 MHz (Ende des Bands 5470-5725, EU) - aus dem Pool nehmen oder width schmaler; je AP z.B. radios "5"="5660/40" (DW3.8)` |
| `cfm-CHW087` | `{s}): nach jedem Start eines Radios dort mindestens 60 s kein 5 GHz (CAC), bei Radar Kanalwechsel - auch im lokalen Fallback der APs` |
| `cfm-CHW088` | `wifi.rsc others {k}: energy gilt nur für zigbee und thread (Typ {t}), wird ignoriert` |
| `cfm-CHW089` | `wifi.rsc others {k}: energy als {{"11"=-82;...}} - Kanal 11 bis 26, ganze Zahl von -100 bis 100 (dBm oder Prozent)` |
| `cfm-CHW090` | `Vault: {key}: WPA2 verlangt 8 bis 63 Zeichen, RouterOS erzwingt das ab 7.26 - $cfmSecret key={key} value=...` |
| `cfm-CHW091` | `Vault: {key}: an einer SSID mit PPSK nimmt RouterOS nur 8 bis 64 Zeichen an, sonst scheitern Apply oder Secret-Push - $cfmSecret key={key} value=...` |

<a id="dns"></a>
## DNS – DNS-Freischaltung

| ID | Meldung |
|---|---|
| `cfm-DNS010` | `:{res}:{d}:{req} {t}` |

<a id="lea"></a>
## LEA – Lease zwischen den Managern

| ID | Meldung |
|---|---|
| `cfm-LEA011` | `global.rsc: lease {k} unbekannt (from, rest, acme)` |
| `cfm-LEA012` | `global.rsc: lease ohne from - niemand kann Leases eintragen (kein User cfm-lease)` |
| `cfm-LEA013` | `global.rsc: lease from: {a} ist keine IPv4-Adresse/kein Netz` |
| `cfm-LEA014` | `global.rsc: lease rest nur "yes" oder "no"` |
| `cfm-LEA015` | `Vault: REST-Passwort des Lease-Users fehlt, $cfmSecret key=user.cfm-lease value=... (dann $cfmSecretPush)` |
| `cfm-LEA016` | `global.rsc: lease rest=yes ohne www-ssl in services - REST geht nur über https` |
| `cfm-LEA017` | `lease: authorized_keys.cfm-lease fehlt in work/ - Anmeldung per SSH nicht möglich` |
| `cfm-LEA018` | `global.rsc: lease acme = CNAME-Ziel (acme-dns-Subdomain, z.B. 0123….auth.example.net)` |

<a id="mgr"></a>
## MGR – Manager

| ID | Meldung |
|---|---|
| `cfm-MGR001` | `inventory.rsc: {e}` |
| `cfm-MGR002` | `Daten geladen, obwohl der Agent noch anwendet (120 s gewartet)` |
| `cfm-MGR005` | `work/lib/{m}.rsc nicht geladen: {e}` |
| `cfm-MGR007` | `Hook {ev}: {output}` |
| `cfm-MGR008` | `Hook {ev} fehlgeschlagen: {e}` |
| `cfm-MGR009` | `isoliertes VLAN, aber keine MAC von Router {rn} im Status` |
| `cfm-MGR010` | `Manifest-Regeln aus {src} nicht geladen: {e}` |
| `cfm-MGR011` | `keine Manifest-Regeln für {src} (lib/mgr-mf.rsc) - deren Manifeste bleiben unverändert` |
| `cfm-MGR012` | `{name}: Manifest-Regeln aus {how} fehlgeschlagen: {e}` |
| `cfm-MGR013` | `{name}: Pflichtdatei fehlt in {src}: {w}` |
| `cfm-MGR014` | `nicht Primary: Backup-Manager ist read-only ($cfmPromoteManager)` |
| `cfm-MGR015` | `Release abgebrochen:{bad}` |
| `cfm-MGR019` | `Release abgebrochen (Prüfung): {err} Fehler - beheben oder force=yes` |
| `cfm-MGR020` | `Release v{v} {msg}` |
| `cfm-MGR023` | `Ring {r} -> v{v}` |
| `cfm-MGR024` | `Version v{ver} nicht im Archiv` |
| `cfm-MGR031` | `unbekannter Host {host}` |
| `cfm-MGR032` | `mark/purge braucht sel=all oder sel=A1,A3` |
| `cfm-MGR033` | `TLS - CSR von {name} nicht geholt: {e}` |
| `cfm-MGR034` | `Archiv: {n} alte Versionen gelöscht (behalten: {k} + genutzte)` |
| `cfm-MGR035` | `Manager-Modul {p} nicht lesbar (5 Versuche): {le}` |
| `cfm-MGR036` | `Manager-Modul {p} nicht lesbar: {le}` |
| `cfm-MGR037` | `Manager-Modul {p} erst im {n}. Versuch lesbar ({le})` |
| `cfm-MGR038` | `Manager-Module lib/mgr-*.rsc fehlen im Manifest` |
| `cfm-MGR039` | `tls: authorized_keys.cfm-cert fehlt - der Signer kann sich nicht anmelden` |
| `cfm-MGR040` | `netbox: authorized_keys.cfm-netbox fehlt - NetBox kann sich nicht anmelden` |
| `cfm-MGR041` | `Lease-User cfm-lease neu (REST) - Secret-Push angefordert` |
| `cfm-MGR042` | `lease: authorized_keys.cfm-lease fehlt - Anmeldung per SSH nicht möglich` |
| `cfm-MGR043` | `Manager-Schlüssel für {u} würde importiert` |
| `cfm-MGR044` | `Manager-Schlüssel für {u} fehlgeschlagen: {e}` |
| `cfm-MGR045` | `Manager-Schlüssel für {u} importiert` |
| `cfm-MGR056` | `mgr-tick: ` |
| `cfm-MGR057` | `follow: ` |
| `cfm-MGR058` | `cfm-mgr: ` |
| `cfm-MGR059` | `mgr-boot: ` |
| `cfm-MGR060` | `mgr-tick läuft trotz Onboarding-Tick (60 s gewartet)` |
| `cfm-MGR061` | `mgr-tick übersprungen (Vorlauf hängt)` |
| `cfm-MGR062` | `mgr-onb-tick übersprungen (Vorlauf hängt)` |
| `cfm-MGR069` | `{f} ist da, aber nicht lesbar - Abbruch, sonst begänne die Zählung der Versionen bei 1 (Sicherung: Backup-Manager, archive/v*)` |
| `cfm-MGR070` | `inventory.rsc war nicht lesbar oder wurde gerade geändert - nicht gespeichert, sonst fehlten Geräte. Bitte noch einmal` |
| `cfm-MGR071` | `{job} abgelehnt: User {u} ist nicht angemeldet` |
| `cfm-MGR072` | `Ein anderes Release oder ein Ring-Aufstieg läuft noch - bitte gleich noch einmal` |
| `cfm-MGR073` | `kein Gerät hat die Rolle capsman, es gibt aber APs oder eigene Radios - die Manifeste bleiben, wie sie sind. Gib die Rolle im Inventar einem Gerät, z.B. dem Manager (DW1.5.1)` |

<a id="nbx"></a>
## NBX – NetBox

| ID | Meldung |
|---|---|
| `cfm-NBX001` | `Stand nicht vorhanden: {dir}` |
| `cfm-NBX002` | `global.rsc: netbox muss ein Array sein ({{"from"=…}})` |
| `cfm-NBX003` | `global.rsc: netbox ohne from - NetBox kann sich nicht anmelden (kein User cfm-netbox)` |
| `cfm-NBX004` | `global.rsc: netbox from: {a} ist keine IPv4-Adresse/kein Netz` |
| `cfm-NBX005` | `netbox: authorized_keys.cfm-netbox fehlt in work/ - NetBox kann sich nicht anmelden` |

<a id="net"></a>
## NET – Netz-Übersichten

| ID | Meldung |
|---|---|
| `cfm-NET011` | `Kanal {k} mehrfach an {p}:{lst}` |
| `cfm-NET014` | `Netz: {x}` |
| `cfm-NET015` | `Netz: keine Abweichungen` |

<a id="ntf"></a>
## NTF – Benachrichtigungen

| ID | Meldung |
|---|---|
| `cfm-NTF002` | `Probemeldung von cfm` |
| `cfm-NTF003` | `Meldung nicht zugestellt ({e} {h}): {x}` |
| `cfm-NTF004` | `Meldung ` |
| `cfm-NTF010` | `neueste RouterOS-Version nicht abrufbar: {x}` |
| `cfm-NTF011` | `Primary nicht erreichbar: Spiegel-Abruf per SFTP seit {mirLast} min gescheitert (Geräte laufen mit ihrem Stand weiter; bei längerem Ausfall $cfmPromoteManager)` |
| `cfm-NTF012` | `Primary erreichbar, aber sein Tick steht: neuester Gerätestatus {nw} min alt (Scheduler cfm-mgr-tick und Log auf dem Primary prüfen)` |
| `cfm-NTF013` | `stumm: kein Status` |
| `cfm-NTF014` | `notify: {e}` |
| `cfm-NTF015` | `stumm: kein Status seit {sn} min` |
| `cfm-NTF016` | `WLAN lokal: kein CAPsMAN verbunden` |
| `cfm-NTF017` | `Port {bpdu} von BPDU-Guard gesperrt - Profil vport:<vid> oder trunk, dann Port aus und an` |
| `cfm-NTF020` | `Zertifikat {cn} {tt} - Erneuerung hängt? Signer und $cfmTlsStatus prüfen` |
| `cfm-NTF021` | `cfm-fleet: {e}` |
| `cfm-NTF090` | `RouterOS-Update: {ug}` |
| `cfm-NTF091` | `TLS-Fehler: {te} ($cfmTlsStatus)` |
| `cfm-NTF092` | `Apply-Fehler: {p}` |
| `cfm-NTF093` | `RouterOS {ov} auf allen Geräten` |
| `cfm-NTF094` | `RouterOS {ov} überholt durch {nv}` |
| `cfm-NTF095` | `RouterOS {nv} ({ch}) verfügbar, älter:{old} - prüfen mit $cfmUpgrade ver={nv} all=yes check=yes` |
| `cfm-NTF096` | `wieder ok (war: {m})` |
| `cfm-NTF098` | `{lm}` |

<a id="onb"></a>
## ONB – Onboarding

| ID | Meldung |
|---|---|
| `cfm-ONB006` | `Trust {n}: {output}` |
| `cfm-ONB007` | `SFTP-User {du}: Import fehlgeschlagen: {e}` |
| `cfm-ONB008` | `SSH-Sperre der Geräte nicht entfernt: {e}` |
| `cfm-ONB016` | `Rekey SFTP {host} abgebrochen, nicht erreicht:{miss}` |
| `cfm-ONB021` | `SFTP-/Host-Schlüssel {host} erneuert` |
| `cfm-ONB023` | `Aufruf: $cfmEnroll name=<identity> ip=<erreichbare IP> [role=..] [ring=..] [rekey=yes] [noapply=yes]` |
| `cfm-ONB024` | `Gerät nicht per SSH (User cfm) erreichbar: {output}` |
| `cfm-ONB025` | `Schlüsselexport fehlgeschlagen: {pub}` |
| `cfm-ONB026` | `SFTP-User {du}: Schlüssel-Import fehlgeschlagen (Log)` |
| `cfm-ONB032` | `Agent-Installation fehlgeschlagen: {output}{dh}` |
| `cfm-ONB034` | `enrolled (noapply) {name} {serial}` |
| `cfm-ONB036` | `enrolled {name} {serial}` |
| `cfm-ONB038` | `unbekanntes Gerät {name}` |
| `cfm-ONB043` | `Aufruf: $cfmRegister name=<n> serial=<Seriennr.> ip=<MGMT-IP> [role=<r>] [ring=<0-2>] [pw=<Aufkleber-Passwort>]` |
| `cfm-ONB049` | `unbekannter Switch {sw}` |
| `cfm-ONB050` | `kein Onboarding-VLAN in vlans.rsc (onboard=yes)` |
| `cfm-ONB053` | `Aufruf: $cfmOnboard sw=<Switch> port=<Port> [name=<registriertes Gerät>] \| $cfmOnboard manual=yes [name=..] [sw=.. port=..]` |
| `cfm-ONB054` | `es läuft bereits eine Sitzung ({ses}, {state}), ggf. $cfmOnboardAbort` |
| `cfm-ONB055` | `Gerät {name} ist nicht registriert ($cfmRegister)` |
| `cfm-ONB059` | `Onboarding (manuell) gestartet, {wo} schaltet der Admin` |
| `cfm-ONB061` | `Port konnte nicht umgeschaltet werden (Switch wird zurückgesetzt): {r}` |
| `cfm-ONB066` | `Onboarding {s} beendet: {msg}` |
| `cfm-ONB067` | `Onboarding (manuell): Port jetzt von Hand zurück auf sein Profil stellen` |
| `cfm-ONB071` | `Onboarding abgebrochen: Timeout im Status {st}` |
| `cfm-ONB079` | `Onboarding {nm}: {msg}` |
| `cfm-ONB080` | `Onboarding wartet: {msg}` |
| `cfm-ONB081` | `Onboarding {nm}: device-mode {devmode} erlaubt fetch und scheduler, weiter` |
| `cfm-ONB092` | `Onboarding fehlgeschlagen: {fail}` |
| `cfm-ONB094` | `Onboarding-Port {sw}/{port} aktiv` |
| `cfm-ONB100` | `Onboarding {nm}: Update-Prüfung gescheitert ({up}) - weiter mit RouterOS {ver}` |
| `cfm-ONB101` | `{sw}/{port} führt das MGMT-VLAN {mv} nicht getaggt (Access-Profil?) - das Gerät wäre nach dem Bootstrap nicht erreichbar, und BPDU-Guard sperrt seine Werks-Bridge. Zielport mit Trunk-Profil wählen (z.B. trunk, trunk-ap)` |
| `cfm-ONB112` | `Aufruf: $cfmOnboardQueue [add name=<n> sw=<switch> port=<port> \| add name=<n> manual=yes [sw=.. port=..] \| add file=<csv> \| start \| stop \| skip \| clear]` |
| `cfm-ONB117` | `Onboarding-Warteschlange abgearbeitet` |
| `cfm-ONB118` | `Onboarding-Warteschlange angehalten bei {name}: {err} – $cfmOnboardQueue zeigt den Stand, start versucht es erneut, skip lässt das Gerät aus` |
| `cfm-ONB119` | `Onboarding-Warteschlange: {name} startet ({w})` |
| `cfm-ONB121` | `Name, Switch und Port ohne Leerzeichen` |
| `cfm-ONB123` | `Datei {f} nicht gefunden (hochladen, z.B. per WebFig > Files)` |
| `cfm-ONB124` | `{f}: keine Einträge (Kopfzeile und mindestens eine Zeile)` |
| `cfm-ONB125` | `{f}, Zeile {i} (Leer- und #-Zeilen nicht gezählt): {e} - nichts eingetragen` |
| `cfm-ONB126` | `CSV-Kopfzeile braucht die Spalten name sowie sw und port (oder manual); dazu optional serial, ip, role, ring, pw` |
| `cfm-ONB134` | `Onboarding ohne Onboarding-Schluessel (nur Aufkleber-Passwort): {e}` |
| `cfm-ONB136` | `Onboarding: Geraet {name} unter {a} mit dem Onboarding-Schluessel erreicht (ohne Passwort)` |
| `cfm-ONB137` | `Seriennummer mit unzulässigen Zeichen: {s}` |
| `cfm-ONB138` | `Am Gerät steht Seriennummer {s}, erwartet {x} - nicht aufgenommen` |
| `cfm-ONB139` | `archive/v{v}: kein Hash für lib/agent.rsc - neues Release nötig` |
| `cfm-ONB140` | `User {du} gelöscht: Gerät steht nicht mehr im Inventar` |
| `cfm-ONB141` | `User {du} wieder angelegt: Gerät steht im Inventar` |
| `cfm-ONB142` | `User {du} nicht gelöscht: {e}` |

<a id="ros"></a>
## ROS – RouterOS-Updates

| ID | Meldung |
|---|---|
| `cfm-ROS002` | `Download {fn} Versuch {n} fehlgeschlagen ({fe}) - neuer Versuch in {w} s` |
| `cfm-ROS006` | `Paketversion {ver} gelöscht (nicht mehr im Einsatz)` |
| `cfm-ROS008` | `Aufruf: $cfmUpgrade ver=<x.y.z> host=<n>\|ring=<r>\|all=yes [at="YYYY-MM-DD HH:MM"] [via=internet\|via=mirror mirror=<IP>] [check=yes]` |
| `cfm-ROS009` | `{name} ist nicht aufgenommen` |
| `cfm-ROS011` | `kein passendes Gerät im Inventar` |
| `cfm-ROS013` | `at liegt nicht in der Zukunft (jetzt {now})` |
| `cfm-ROS016` | `Update abgebrochen:{err}` |
| `cfm-ROS023` | `RouterOS-Auftrag {ver} über {vt} für {ok} Geräte` |
| `cfm-ROS029` | `Update abgebrochen: {mhint}` |
| `cfm-ROS033` | `RouterOS-Auftrag {ver} für {plan} Geräte` |
| `cfm-ROS034` | `RouterOS {name} -> {tv} erledigt` |
| `cfm-ROS047` | `{name}: Pakete {ver} gelöscht ({del}), sonst blieben beim Update weniger als 20 MB frei` |

<a id="rtr"></a>
## RTR – Rolle router

| ID | Meldung |
|---|---|
| `cfm-RTR001` | `allow: *.domain braucht einen Upstream (wan.dns oder dns.rsc servers) - Domain-Freigaben nicht angelegt (DR2.8)` |
| `cfm-RTR003` | `wireguard.rsc self.ddns type api ist noch nicht umgesetzt (DR4.4) - kein DynDNS-Update` |
| `cfm-RTR004` | `asymRouting: Zone {asymZ} hat NAT ins Internet (policy) - notrack nicht gesetzt (DR3.2)` |
| `cfm-RTR005` | `asymRouting: {as} geht durch den Standort-Tunnel {tun} - notrack nicht gesetzt (DR3.2.1)` |
| `cfm-RTR006` | `{oc} belegt die Adresse {la} von {ln} mit anderer MAC - entfernt, damit {ln} angelegt werden kann` |
| `cfm-RTR007` | `VRRP: DHCP oder WireGuard passten nicht zum Zustand, starte neu: ` |

<a id="sec"></a>
## SEC – Vault und Secrets

| ID | Meldung |
|---|---|
| `cfm-SEC001` | `Aufruf: $cfmSecret key=<user.NAME\|psk.SSIDKEY\|vaultpw\|wg.admin\|wg.site\|ddns.auth> value=<geheim>` |
| `cfm-SEC003` | `WireGuard-Schlüssel der Router von {n} übernommen (DR4.2)` |
| `cfm-SEC004` | `WireGuard-Schlüssel {vk} neu erzeugt` |
| `cfm-SEC005` | `Secret-Push {name}: Identitätsprüfung fehlgeschlagen (Geräteschlüssel falsch oder Gerät nicht erreichbar) - übersprungen` |
| `cfm-SEC015` | `Secrets v{vv} -> {name}` |
| `cfm-SEC016` | `Secret-Push {name} unvollständig/fehlgeschlagen: {output}` |
| `cfm-SEC017` | `Vault-Passwort fehlt: $cfmSecret key=vaultpw value=...` |
| `cfm-SEC018` | `Vault-Backup geschrieben` |
| `cfm-SEC019` | `Aufruf: $cfmRekey host=<name> \| all=yes [sftp=yes]` |
| `cfm-SEC023` | `Geräteschlüssel {name} erneuert` |
| `cfm-SEC025` | `CAPsMAN per Secret-Push eingeschaltet - Apply für die eigenen Radios` |
| `cfm-SEC026` | `known-hosts auf {nm} nicht gesetzt: {o}` |
| `cfm-SEC032` | `Host-Key von {nm} aus dem Vault eingespielt` |
| `cfm-SEC033` | `sshHostKeys=pin: {n} Geräten den neuen Host-Key von {host} mitgeteilt` |
| `cfm-SEC035` | `Schlüssel nicht exportiert: ein anderer Export läuft noch - bitte gleich noch einmal` |
| `cfm-SEC036` | `Schlüssel nicht exportiert: Sitzungen lesender User ließen sich nicht trennen` |

<a id="shw"></a>
## SHW – Anzeigen und Probelauf

| ID | Meldung |
|---|---|
| `cfm-SHW001` | `Aufruf: $cfmShow host=<name> [ver=<N>] [objects=yes]` |
| `cfm-SHW033` | `Stand {va} nicht vorhanden (Archiv: archiveKeep)` |
| `cfm-SHW034` | `Stand {vb} nicht vorhanden (Archiv: archiveKeep)` |
| `cfm-SHW039` | `Aufruf: $cfmPlan host=<name> [from=<verzeichnis>] [role=<rollen>]` |
| `cfm-SHW044` | `Probelauf abgebrochen:{bad}` |
| `cfm-SHW046` | `kein Plan-Manifest für {host} (Geräteschlüssel oder Pflichtdateien fehlen, siehe Log)` |
| `cfm-SHW047` | `Gerät nicht erreichbar: {output}` |
| `cfm-SHW050` | `keine Antwort vom Probelauf - letzter cfm-Fehler im Log von {host} (evtl. älter): {le}` |
| `cfm-SHW051` | `keine Antwort vom Probelauf (Agent beschäftigt?) - später erneut` |

<a id="snf"></a>
## SNF – Mitschnitt

| ID | Meldung |
|---|---|
| `cfm-SNF003` | `cfmSniff: {host} nicht im Inventar` |
| `cfm-SNF004` | `cfmSniff: {host} hat weder Rolle router noch manager - dort läuft der Verkehr der Clients nicht durch` |
| `cfm-SNF005` | `cfmSniff: {host} nicht erreichbar: {output}` |
| `cfm-SNF007` | `cfmSniff: Lease {nm} ohne MAC in leases.rsc` |
| `cfm-SNF008` | `Aufruf: $cfmSniff host=<n> mac=<MAC[,MAC]>\|lease=<Name[,Name]> [duration=2h] [max=20] [iface=<Interface>] [mirror=<Port>]` |
| `cfm-SNF009` | `cfmSniff: höchstens 16 MACs (Grenze von /tool/sniffer)` |
| `cfm-SNF010` | `cfmSniff: {m} ist keine MAC-Adresse` |
| `cfm-SNF011` | `cfmSniff: duration {duration} ist keine Dauer (z.B. 2h, 30m)` |
| `cfm-SNF012` | `cfmSniff: max in MB (Zahl)` |
| `cfm-SNF013` | `cfmSniff: auf dem Manager sind keine {mx} MB frei für die Abholung - max kleiner wählen` |
| `cfm-SNF016` | `cfmSniff: mirror={mp} ist kein Port-Name` |
| `cfm-SNF020` | `cfmSniff: auf {host} ist schon ein Spiegel eingestellt - erst von Hand lösen` |
| `cfm-SNF021` | `cfmSniff: Spiegeln von {mp} auf {host} geht nicht (kein Switch-Chip, Port nicht am Chip oder andere RouterOS-Eigenschaften):{why}` |
| `cfm-SNF022` | `Mitschnitt {host}: {mp} wird zur CPU gespiegelt` |
| `cfm-SNF023` | `cfmSniff: Start auf {host} gescheitert: {out}` |
| `cfm-SNF024` | `Mitschnitt auf {host} gestartet ({ml}, {du} min, max {mx} MB)` |
| `cfm-SNF030` | `Mitschnitt {h} nicht abgeholt: {e}` |
| `cfm-SNF031` | `Mitschnitt {h} abgeholt: {dst}` |
| `cfm-SNF035` | `Mitschnitt {h} fertig: {od}/{fn}` |

<a id="sys"></a>
## SYS – Rolle base

| ID | Meldung |
|---|---|
| `cfm-SYS005` | `MLAG (mlag.rsc) braucht RouterOS 7.22 oder neuer` |
| `cfm-SYS006` | `Bond {bn} entfernt, seine Ports bekommen wieder ihr eigenes Profil` |
| `cfm-SYS007` | `Port {p} ist Slave von {p2}: Profil {spec} gilt nicht` |
| `cfm-SYS008` | `portSwitch {nm}: Port {p} hat kein Profil - nicht umschaltbar` |
| `cfm-SYS009` | `Port {p} aus Bridge genommen (Profil {spec})` |
| `cfm-SYS011` | `Port {port} ({nm}) steht auf alt: {alt}` |
| `cfm-SYS012` | `portSwitch {nm} entfernt: Zustandsdatei gelöscht` |
| `cfm-SYS013` | `{bk}-Taster startet {btn}` |
| `cfm-SYS014` | `{bk}-Taster: cfm-Belegung entfernt` |
| `cfm-SYS015` | `{bk}-Taster nicht belegt ({e}) - {btn} von Hand starten` |
| `cfm-SYS016` | `API-User {au} neu - Secret-Push angefordert` |
| `cfm-SYS017` | `gesetzt: /system/logging: topics={lm}` |
| `cfm-SYS018` | `Bridge-Port {p} neu in den Switch-Chip geladen (aus/ein, {w})` |
| `cfm-SYS019` | `Bridge-Port {p}: {w} geändert, Port der Management-Verbindung (oder Weg unbekannt) - nicht neu gestartet; getaggten Verkehr prüfen, ggf. Port von Hand aus/ein` |
| `cfm-SYS020` | `Bridge-Port {p}: wird nach dem Apply aus/ein geschaltet ({w})` |
| `cfm-SYS021` | `Bridge-Port {p}: aus/ein fehlgeschlagen: {e}` |
| `cfm-SYS022` | `Probelauf: würde ein selbstsigniertes Zertifikat cfm-api für api-ssl anlegen` |
| `cfm-SYS023` | `Zertifikat cfm-api für api-ssl angelegt (selbstsigniert), Fingerprint {fp}` |
| `cfm-SYS024` | `Zertifikat cfm-api für api-ssl nicht angelegt: {e}` |
| `cfm-SYS025` | `Zertifikat cfm-api entfernt (capsmanApi ohne ssl oder api-ssl aus tls)` |
| `cfm-SYS026` | `known-hosts: Eintrag {h} entfernt (nicht mehr im Soll oder anderer Schlüssel)` |
| `cfm-SYS027` | `known-hosts: Host-Key für {h} gesetzt` |
| `cfm-SYS028` | `known-hosts: Host-Key für {h} nicht gesetzt: {e}` |
| `cfm-SYS029` | `sshHostKeys=pin, aber das Manifest bringt keine Host-Keys der Manager - Prüfung bleibt aus (Manager älter als 1.0?)` |
| `cfm-SYS030` | `SSH-Client prüft Host-Keys (sshHostKeys=pin), vertraute Netze: {ts}` |

<a id="tls"></a>
## TLS – TLS-Zertifikate

| ID | Meldung |
|---|---|
| `cfm-TLS013` | `TLS - neues Zertifikat für {cn}` |
| `cfm-TLS017` | `global.rsc: tls muss ein Array sein ({{"signer"=…}})` |
| `cfm-TLS018` | `global.rsc: tls ohne signer - Zertifikate sind aus` |
| `cfm-TLS019` | `global.rsc: tls signer {sg} ist keine http(s)-URL` |
| `cfm-TLS020` | `global.rsc: tls: domain {dom} ist keine öffentliche Domain - eine öffentliche CA stellt dafür nichts aus` |
| `cfm-TLS021` | `global.rsc: tls ohne from - der Signer kann die CSRs nicht lesen (kein User cfm-cert)` |
| `cfm-TLS022` | `global.rsc: tls from: {a} ist keine IPv4-Adresse/kein Netz` |
| `cfm-TLS023` | `global.rsc: tls services: {x} (nur www-ssl, api-ssl)` |
| `cfm-TLS024` | `global.rsc: tls services nennt {x}, services aber nicht - der Dienst bleibt aus` |
| `cfm-TLS025` | `tls: authorized_keys.cfm-cert fehlt in work/ - der Signer kann sich nicht anmelden` |

<a id="wif"></a>
## WIF – WLAN

| ID | Meldung |
|---|---|
| `cfm-WIF010` | `PPSK-Gruppe an {nm} entfernt` |
| `cfm-WIF011` | `Datapath {nm}: nicht mehr isoliert` |
| `cfm-WIF012` | `PPSK-Eintrag {k}.{e} neu - Secret-Push angefordert` |
| `cfm-WIF013` | `PPSK {k}: Eintrag der normalen Passphrase an das Profil angeglichen` |
| `cfm-WIF014` | `PPSK {k}: Passphrase nicht angeglichen: {e}` |
| `cfm-WIF015` | `Konfiguration {name}: tx-power entfernt` |
| `cfm-WIF016` | `WLAN-Passphrase fehlt ({nm}) - Secret-Push angefordert` |
| `cfm-WIF017` | `CAPsMAN bleibt aus, bis der Secret-Push die WLAN-Passphrasen gesetzt hat` |
| `cfm-WIF020` | `SSID {ssid} {st}: Interface {nm} würde geschaltet` |
| `cfm-WIF021` | `SSID {ssid} nicht mehr schaltbar: {n} Interfaces eingeschaltet, Zustandsdatei entfernt` |
| `cfm-WIF024` | `CAP-Radio {mi} veraltet ({why}) - neu provisionieren: /system/script/run cfm-reprov (~3 s ohne WLAN je AP)` |
| `cfm-WIF025` | `Prüfung der CAP-Interfaces fehlgeschlagen: {e}` |
| `cfm-WIF026` | `eigene Radios ({nr}) würden über den eigenen CAPsMAN provisioniert` |
| `cfm-WIF027` | `eigene Radios ({nr}) würden zurückgesetzt (capsmanRadios aus)` |
| `cfm-WIF028` | `eigene Radios ({nr}) über den eigenen CAPsMAN provisioniert` |
| `cfm-WIF029` | `eigene Radios ({nr}) zurückgesetzt (capsmanRadios aus)` |
| `cfm-WIF030` | `eigenes Radio {mi}: Band {b} aus (wifi.rsc radios)` |
| `cfm-WIF031` | `eigenes Radio {mi}: Band {b} wieder an` |
| `cfm-WIF032` | `eigene Radios: Band aus/an nicht gesetzt: {e}` |
| `cfm-WIF033` | `lib/lib-wifi.rsc fehlt im Manifest (DG4.3)` |
| `cfm-WIF034` | `Paket wifi-qcom-ac: SSIDs bekommen ihr VLAN nicht vom CAPsMAN - Rolle ap hier nicht verwenden` |
| `cfm-WIF035` | `CAPsMAN-Zertifikate würden erneuert (verbunden: {cur}, bisher: {oldCm}, jetzt: {cmS})` |
| `cfm-WIF036` | `CAPsMAN-Zertifikate erneuert (verbunden: {cur}, bisher: {oldCm}, jetzt: {cmS})` |
| `cfm-WIF037` | `mld-datapath nicht gesetzt: {e}` |
| `cfm-WIF038` | `Radio {rn}: Band {b} aus (wifi.rsc radios)` |
| `cfm-WIF039` | `Radio {rn}: CAPsMAN mit lokalem Fallback {cfg}, Datapath {mdpn}` |
| `cfm-WIF040` | `Radio {rn} -> CAPsMAN, Datapath {dp}` |
| `cfm-WIF044` | `SSID {ssid} {st}: Interface {nm} geschaltet` |
| `cfm-WIF049` | `AP {id} nicht mehr im Inventar: feste Interfaces würden entfernt:{l}` |
| `cfm-WIF050` | `AP {id} nicht mehr im Inventar: feste Interfaces entfernt:{l}` |
| `cfm-WIF051` | `festes Interface eines abgebauten AP nicht entfernt: {e}` |

<a id="xfb"></a>
## XFB – Feature-Modul `lib/ap.fbwatch.rsc`

| ID | Meldung |
|---|---|
| `cfm-XFB001` | `CAPsMAN wieder verbunden - lokale Fallback-SSIDs aus:{s}` |
| `cfm-XFB002` | `kein CAPsMAN seit ~{fbN} s - lokale Fallback-SSIDs an:{s}` |
| `cfm-XFB003` | `{nm} (VLAN {pv}) in cfm-iso nachgetragen (cfm-fallback)` |

<a id="xbd"></a>
## XBD – Feature-Modul `lib/base.bond.rsc`

| ID | Meldung |
|---|---|
| `cfm-XBD001` | `Port {x} aus der Bridge genommen (Slave von {bn})` |

<a id="xis"></a>
## XIS – Feature-Modul `lib/base.iso.rsc`

| ID | Meldung |
|---|---|
| `cfm-XIS001` | `isolateAllow {a} (VLAN {vid}): keine MAC in leases.rsc` |
| `cfm-XIS002` | `isolierte VLANs: keine Router-MACs im Manifest - Clients erreichen das Gateway nur, wenn der Filter IP-Adressen sieht` |

<a id="xps"></a>
## XPS – Feature-Modul `lib/base.portsw.rsc`

| ID | Meldung |
|---|---|
| `cfm-XPS001` | `Port {p} ist kein Bridge-Port - nicht umgeschaltet` |
| `cfm-XPS002` | `Port {p} ({nm}) auf {s}: {spec}` |
| `cfm-XPS003` | `Port {p}: Meldung nicht zugestellt: {e}` |
| `cfm-XPS005` | `Port {p} ({nm}) auf {s}` |

<a id="xsn"></a>
## XSN – Feature-Modul `lib/base.snmp.rsc`

| ID | Meldung |
|---|---|
| `cfm-XSN001` | `SNMP-Community {su} neu - Secret-Push angefordert` |
| `cfm-XSN002` | `SNMP: RouterOS {rv} kennt {sa} noch nicht (ab 7.25) - Community nicht angelegt, SNMP fehlt bis zum RouterOS-Update` |

<a id="xsk"></a>
## XSK – Feature-Modul `lib/base.sshkeys.rsc`

| ID | Meldung |
|---|---|
| `cfm-XSK001` | `Admin-SSH-Keys {u}: {na} neu, {nr} entfernt (Abgleich im Probelauf über den Kommentar)` |
| `cfm-XSK002` | `authorized_keys.{u}: Key {i} nicht angelegt: {e}` |
| `cfm-XSK003` | `authorized_keys.{u}: {fail} Key(s) fehlgeschlagen - vorhandene Keys bleiben stehen` |
| `cfm-XSK004` | `entfernt: /user/ssh-keys {u} (doppelt)` |

<a id="xtl"></a>
## XTL – Feature-Modul `lib/base.tls.rsc`

| ID | Meldung |
|---|---|
| `cfm-XTL005` | `TLS-Zertifikat für {cn} übernommen (gültig bis {after})` |
| `cfm-XTL006` | `CSR oder Schlüssel leer` |
| `cfm-XTL007` | `TLS - neuer Schlüssel und CSR für {cn}` |
| `cfm-XTL008` | `TLS {cn}: {err}` |
| `cfm-XTL009` | `TLS: Zertifikat trägt jetzt den Namen der DNS-Selbstbedienung ({cn}) - Folgelauf in 30 s wendet an (www-ssl für die Zonen)` |

<a id="xrp"></a>
## XRP – Feature-Modul `lib/capsman.reprov.rsc`

| ID | Meldung |
|---|---|
| `cfm-XRP001` | `reprov: keine veralteten CAPs` |
| `cfm-XRP002` | `reprov: {a} neu provisioniert` |
| `cfm-XRP003` | `reprov: eigene Radios neu provisioniert` |
| `cfm-XRP005` | `:{n} reprov-all: {l} CAPs{t} neu provisioniert` |

<a id="xss"></a>
## XSS – Feature-Modul `lib/capsman.ssid.rsc`

| ID | Meldung |
|---|---|
| `cfm-XSS001` | `SSID {ssid} {st}` |

<a id="xdd"></a>
## XDD – Feature-Modul `lib/router.ddns.rsc`

| ID | Meldung |
|---|---|
| `cfm-XDD001` | `DynDNS: kein Zugang (Vault ddns.auth, $cfmSecretPush)` |
| `cfm-XDD002` | `DynDNS: eigene Adresse nicht ermittelt ({ipUrl}): {e}` |
| `cfm-XDD003` | `DynDNS: keine IPv4-Adresse von {ipUrl}` |
| `cfm-XDD004` | `DynDNS: Update {name} fehlgeschlagen: {e}` |
| `cfm-XDD005` | `DynDNS: Anbieter antwortet "{ans}" für {name}` |
| `cfm-XDD006` | `DynDNS: {name} -> {ip} ({ans})` |

<a id="xdn"></a>
## XDN – Feature-Modul `lib/router.dns.rsc`

| ID | Meldung |
|---|---|
| `cfm-XDN002` | `dauerhafte Freischaltungen aus der DNS-Selbstbedienung (dnsui:perm) nach dns.rsc allow übernehmen:{pm}` |
| `cfm-XDN003` | `DNS-Selbstbedienung: Passwort für User {su} beim Manager angefordert (Secret-Push)` |

<a id="xdq"></a>
## XDQ – Feature-Modul `lib/router.dnsreq.rsc`

| ID | Meldung |
|---|---|
| `cfm-XDQ001` | `DNS-Freischaltung abgelaufen: {name}` |
| `cfm-XDQ002` | `DNS-Freischaltung: Meldung nicht zugestellt: {e}` |
| `cfm-XDQ008` | `:{d}:{req} DNS-Freischaltung {d} von einem anderen Router übernommen` |
| `cfm-XDQ009` | `:{d}:{req} DNS-Freischaltung {d} von einem anderen Router nicht übernommen (abgelaufen, self.deny oder kein gültiger Name)` |
| `cfm-XDQ010` | `DNS-Freischaltung {d}: an {p} nicht weitergereicht: {e}` |
| `cfm-XDQ011` | `DNS-Freischaltung {d} an {n} weitere Router weitergereicht` |

<a id="xip"></a>
## XIP – Feature-Modul `lib/router.ipv6.rsc`

| ID | Meldung |
|---|---|
| `cfm-XIP001` | `IPv6: nur der Router mit routerId 1 (dieser hat {rid})` |

<a id="xst"></a>
## XST – Feature-Modul `lib/router.site.rsc`

| ID | Meldung |
|---|---|
| `cfm-XST001` | `Standortkopplung: Schlüssel von {ifn} weicht vom gemeinsamen der Router ab - Secret-Push angefordert (DR4.3)` |
| `cfm-XST002` | `Standort {sn}: Endpoint {eh} nicht auflösbar - Tunnel wartet auf die Gegenstelle bzw. cfm-wgsite` |
| `cfm-XST003` | `Standort {sn}: pubkey fehlt - nur vorbereitet, ohne Routen und DNS (eigener Schlüssel: wgsitepub in $cfmShow)` |
| `cfm-XST005` | `Standortkopplung: ` |
| `cfm-XST006` | `DNS-Weiterleitungen der Standorte ans Ende der Liste gesetzt, längere Domain zuerst (DR4.3.3)` |

<a id="xwg"></a>
## XWG – Feature-Modul `lib/router.wg.rsc`

| ID | Meldung |
|---|---|
| `cfm-XWG001` | `WireGuard: Schlüssel weicht vom gemeinsamen der Router ab - Secret-Push angefordert (DR4.2)` |
