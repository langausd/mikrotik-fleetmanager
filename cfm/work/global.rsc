# ============================================================
# cfm – globale Parameter (alle Geräte)
# Bearbeiten auf dem Manager in cfm/work/, wirksam nach $cfmRelease
# ============================================================
:global cfmG {
  "mgmtVlan"=10;
  "managers"={"192.168.10.2";"192.168.10.3"};
  "mgrPath"="cfm";
  "domain"="internal";
  "tz"="Europe/Berlin";
  "ntp"="192.168.10.1";
  "dns"="192.168.10.1";
  "syslog"="192.168.10.2";
  "syslogFormat"="syslog";
  "snmp"={};
  "logMemory"="info,!system";
  "wifiDebug"={};
  "interval"="15m";
  "reapply"="1d";
  "watchdog"="5m";
  "mgrTick"="10m";
  "ringSoak"={"30m";"2h"};
  "archiveKeep"=5;
  "pkgPath"="";
  "mgmtAccess"="mgmt";
  "mgmtExtra"={};
  "policy"={
    "mgmt"="*,*wan";
    "lan"="iot,guest,*wan";
    "iot"="*allow:iot-cloud";
    "guest"="*wan";
    "onboard"="*mtupdate"
  };
  "allow"={"iot-cloud"={"cloud.example.com";"203.0.113.10";"203.0.113.20:tcp/443,8883"}};
  "rosChannel"="stable";
  "rosMin"="7.22";
  "onboard"={"timeout"="60m";"mtHosts"={"upgrade.mikrotik.com";"download.mikrotik.com";"cdn.mikrotik.com"}};
  "users"={"netadmin"="full"};
  "adminUser"="disable";
  "services"={"ssh"=22;"winbox"=8291};
  "capsmanApi"={};
  "tls"={};
  "netbox"={};
  "lease"={};
  "hook"={"host"="";"user"="cfm"};
  "notify"={"url"="";"stale"="30m";"licWarn"="14d";"tlsWarn"="14d"};
  "ipv6"={"prefix"="";"ula"=""}
}
# Erläuterungen:
#  managers   Fallback-Liste (Primary zuerst). Geräte ziehen per SFTP von hier.
#  mgrTick    Intervall des allgemeinen Manager-Ticks (Status, Ring-Aufstieg, Secret-Sync,
#             Updates, Netzplan, Hook, Vault-Backup). Das Onboarding hat einen eigenen, festen
#             1m-Tick und bleibt davon unberührt.
#  ringSoak   Wartezeit nach erfolgreichem Ring 0 -> 1 bzw. 1 -> 2. "manual" = nur per $cfmPromote.
#  archiveKeep  so viele Versionen bleiben im Archiv (plus alle, die Ringe/Geräte nutzen).
#  pkgPath    Ablage der RouterOS-Pakete für $cfmUpgrade, leer = <cfm>/pkg. Bei kleinem Flash
#             auf USB/NVMe legen, z.B. "usb1/cfm-pkg" (ca. 20 MB pro Architektur und Version).
#  policy     Zonen-Matrix: von-Zone = erlaubte Ziele: Zonen, "wan" = Internet, "*" = alles,
#             "mtupdate" = nur die MikroTik-Update-Server aus onboard.mtHosts,
#             "allow:<Liste>" = nur die Ziele einer Liste aus allow.
#             NAT nur mit Kennzeichen (DR2.3): "*wan" = masquerade, "wan@192.0.2.5" = feste
#             NAT-Adresse (bei VRRP wandert sie mit dem Master); "wan" ohne Kennzeichen wird
#             geroutet, der Upstream-Router braucht dann eine Route zurück. Gilt auch für
#             "mtupdate" und "allow:…". Internet für eine Zone mit "*" per "*,*wan".
#             Zonen ohne "*" oder "wan": DNS-Anfragen an externe Server gehen an den Router.
#  allow      Freigabelisten für policy "allow:<Name>": Hostnamen (RouterOS löst sie
#             regelmäßig auf), IPs oder Netze; nur bestimmte Ports mit ":tcp/443,8883" bzw.
#             ":udp/123" am Eintrag (DP3.1), sonst alle Ports. "*.domain.example" (DR2.8): die
#             Domain samt Subdomains - jede Antwort des Router-DNS an einen Client landet in der
#             Adressliste (Geräte, deren Cloud-Adressen wechseln; braucht den Router als DNS).
#             Freigaben für einzelne Geräte statt der ganzen Zone: leases.rsc "allow" (DR2.9).
#  rosChannel Update-Kanal beim Onboarding; rosMin = Mindestversion (sonst Abbruch).
#  onboard    timeout = maximale Dauer einer Onboarding-Sitzung (Port fällt danach zurück).
#  mgmtAccess Zonen, aus denen Geräte-Management (SSH/Winbox) erlaubt ist.
#  mgmtExtra  zusätzliche Netze/Hosts mit Management-Zugriff, z.B. {"192.168.20.10/32"}
#             (Admin-PC, Git-Host für die externe Sicherung)
#  users      Admin-Benutzer -> Gruppe. Passwörter NUR im Vault (cfm:user.<name>), per Secret-Push.
#  adminUser  "disable" = Werks-User admin abschalten, sobald auf dem Gerät ein User aus users
#             aktiv ist (Passwort angekommen); "keep" = admin nicht anfassen.
#  services   aktive IP-Services, alle anderen werden deaktiviert (RouterOS-Namen: telnet, ftp, www,
#             www-ssl, reverse-proxy, api, api-ssl, ssh, winbox – nicht http/https).
#  hook       Git-Host für externe Sicherung (leer = aus).
#  notify     Benachrichtigungen (DU4.1) per HTTP-POST mit JSON-Body an url (leer = aus), z.B. ein
#             Webhook von Home Assistant "http://192.168.10.50:8123/api/webhook/<id>". Gemeldet wird
#             je Wechsel: Apply-Fehler/Rollback, Gerät stumm (kein Status seit stale), AP im lokalen
#             Fallback, RouterOS-Update fehlgeschlagen, Onboarding gescheitert, CHR-Lizenz des
#             Managers (Erneuerung überfällig oder Ablauf in weniger als licWarn), TLS-Zertifikat eines
#             Geräts (Fehler beim CSR/Import oder Ablauf in weniger als tlsWarn, DS3.6.1). Optional "site" =
#             Name in der Meldung (Default: Identity des Managers). Probe: $cfmNotify test=yes
#  syslog     Syslog-Server (leer = aus), z.B. LibreNMS - nicht der Manager: RouterOS nimmt keinen Syslog
#             entgegen (im Labor nur Testziel; new-site.py legt Sites mit leerem syslog an).
#             syslogFormat: "syslog" (Standard) = RFC-Kopf mit Facility daemon und Schwere aus dem Topic;
#             "default" = RouterOS-eigenes Format.
#  snmp       SNMPv3 nur lesend für LibreNMS (TODO 54), {} = aus (/snmp bleibt dann unangetastet), z.B.
#             {"from"={"192.168.10.31"};"user"="librenms";"auth"="SHA256";"contact"="admin@example.org";
#             "location"="Standort A"}. from = Adresse(n) des Servers im MGMT-VLAN, auth = SHA1|SHA256
#             (Standard)|SHA384|SHA512, Verschlüsselung immer AES (128 Bit, mehr kann RouterOS nicht).
#             location gilt für alle Geräte, der Hostfile-Schlüssel "location" überschreibt sie je Gerät.
#             Passwörter NUR im Vault, ein Satz für alle Geräte (mindestens 8 Zeichen):
#             $cfmSecret key=snmp.auth value=... und key=snmp.priv (Secret-Push). Die Standard-Community
#             public (v1/v2c) wird abgeschaltet.
#  wifiDebug  WLAN-Debug-Log für Messungen (DU3.5), z.B. {"cm1"=50000}: Gerät (Name wie im Inventar) -> Zeilen
#             im RAM-Puffer cfmwdebug (1000-100000) mit topics wireless,debug - Anmeldungen, Abweisungen der
#             access-list, Abbrüche, 802.11v. Lesen: /log/print where buffer=cfmwdebug. {} = aus (Eintrag
#             entfernen: die Rolle räumt Regel und Puffer weg). Nur für Messungen, nicht dauerhaft.
#  capsmanApi Lese-Zugang per RouterOS-API auf dem CAPsMAN (DU2.1), z.B. für Home Assistant (welcher
#             Client an welchem AP), auf Geräten mit portSwitch (Port aus HA schalten, DP1.4.1) und auf den
#             Managern (Flottenzustand cfm-fleet, TODO 99).
#             {"from"={"192.168.10.50/32"};"user"="homeassistant";"port"=8728}
#             öffnet dort den Dienst api nur für from, legt den User (Gruppe cfm-api: read,api,test) an,
#             Passwort NUR im Vault: $cfmSecret key=user.homeassistant value=... (Secret-Push). {} = aus.
#             Unverschlüsselt (api) – das Passwort geht im Klartext durchs Netz.
#  tls        Zertifikate einer öffentlichen CA, z.B. Let's Encrypt (DS3.6), für www-ssl und api-ssl:
#             {"signer"="http://192.168.10.40:8080";"from"={"192.168.10.40/32"};"services"={"www-ssl";"api-ssl"};
#             "renew"=30}. Jedes Gerät erzeugt Schlüssel und CSR für <name>.<domain> (Name klein) selbst; der
#             Schlüssel verlässt das Gerät nie. Ein Signer (tools/cert-signer/) liest die CSRs per SSH als User
#             cfm-cert (Gruppe ssh,read; nur Key aus authorized_keys.cfm-cert; nur von from) und startet danach
#             cfm-cert-pull: Der Manager holt <signer>/<name>.<domain>.pem und verteilt es. services: Dienste, die
#             das Zertifikat bekommen (sie gehen nur an, wenn sie in services stehen). renew: neuer Schlüssel und
#             CSR, wenn das Zertifikat weniger als so viele Tage gilt (Standard 30). {} = aus.
#  ipv6       IPv6-Grundgerüst der Rolle router (DR5.1), je VLAN eingeschaltet mit vlans.rsc "ipv6":
#             prefix = festes Präfix (z.B. "2001:db8:5::/48", Länge 16-64); leer = per DHCPv6-PD vom Upstream
#             (Hostfile des Routers wan.dhcp6="yes"). ula = ein /48 aus fd00::/8 für stabile interne Adressen
#             (einmal zufällig wählen, z.B. fd12:3456:789a::/48); der Router kündigt seine ULA je VLAN als DNS-Server
#             an. Clients per SLAAC, kein NAT; die Firewall folgt der policy (Zonen, "*", "wan", mtupdate und
#             Freigabelisten über Hostnamen/Domains; IPv4-Adressen darin gelten nur für IPv4, DR5.2).
#             Mit VRRP macht nur der Router mit routerId 1 IPv6.
#  netbox     Abgleich aus NetBox heraus (DT2.3, TODO 55): {"from"={"192.168.10.60/32"}} = Adresse des NetBox-Containers.
#             Die Manager bekommen den User cfm-netbox (Gruppe ssh,read; nur Key aus authorized_keys.cfm-netbox; nur
#             von from) und das Skript cfm-netbox-run, das $cfmNetbox startet. Das Custom Script in NetBox
#             (tools/netbox/) liest damit Soll und Ist; ändern kann der User nichts. {} = aus.
#  lease      Feste Leases von außen eintragen (DN1.3, TODO 102), z.B. aus einem Proxmox-Host (tools/pve/):
#             {"from"={"192.168.10.70/32"};"rest"="no";"acme"="<acme-dns-Subdomain>"}. Der Primary bekommt den User
#             cfm-lease (Gruppe ssh,read; per Key aus authorized_keys.cfm-lease; nur von from) und das Skript cfm-lease:
#               ssh cfm-lease@<manager> ':global cfmLeaseArg "add name=web1 vlan=30"; /system script run cfm-lease'
#             Es schreibt work/leases.rsc (ohne mac/ip: zufällige MAC 02:…, erste freie Adresse außerhalb des Pools),
#             prüft und gibt ein Release heraus, wenn work/ sonst dem letzten Release entspricht. rest="yes":
#             zusätzlich api,rest-api und www-ssl für from (REST /execute, Passwort von Hand am Primary:
#             /user/set cfm-lease password=…). acme: CNAME-Ziel für acme=yes (nur Ausgabe). {} = aus.
