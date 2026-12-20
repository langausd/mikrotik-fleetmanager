# ============================================================
# cfm – DNS der Router (DN3.1, optional, nur Rolle router; records auch auf Geräten mit eigenem DNS-Server,
# DN3.3). Leer = wie ohne Datei: Die Router fragen
# wan.dns aus ihrem Hostfile und beantworten nur die eigenen Namen (<name>.<domain>, DN1.1).
#  "servers"={"9.9.9.9";"149.112.112.112"}   Upstream statt wan.dns, Reihenfolge = Vorrang
#  "cache"="64M"            DNS-Cache (k/M/G oder Zahl in KiB, Standard RouterOS 2M); die Adlisten
#                           liegen darin - je 100 000 Namen gut 7 MB
#  "adlists"={"https://…/hosts"}   Sperrlisten im hosts-Format; gesperrte Namen -> 0.0.0.0, RouterOS lädt
#                           sie alle 4 h neu (Zertifikat geprüft, eingebauter Speicher)
#  "allow"={"beispiel.de"}  Ausnahmen von den Adlisten: Domain samt Subdomains geht an die Upstreams
#  "forward"={"standort2.example"="192.168.20.2"}   Domain samt Subdomains an einen anderen DNS-Server
#                           (Adresse oder Liste {"a";"b"}), z.B. die Namen eines anderen Standorts
#  "log"={"memory"=20000;"syslog"="yes"}   Abfrage-Log je Client (Topic dns): memory = Zeilen im
#                           RAM-Puffer cfmdns (0 = aus), syslog = zusätzlich an den Syslog-Server (global.rsc
#                           syslog). Aus beidem: kein Log
#  "self"={"zones"={"lan"};"deny"={"tracker.example"};"hours"=2}   DNS-Selbstbedienung (DN3.2): Clients der
#                           Zonen öffnen WebFig ihres Gateways, sehen im Lesezeichen cfm-DNS ihre Abfragen und
#                           schalten eine gesperrte Domain für hours (Standard 2) selbst frei - außer deny
#                           (samt Subdomains); Meldung an notify.url. Anmeldung mit user (Standard "dns",
#                           Passwort: $cfmSecret key=user.dns value=...). Braucht log.memory. Per https (DN3.2.1):
#                           "name"="dns";"addr"="192.168.20.2" -> dns.<domain> (A auf addr, z.B. die VIP) als zweiter
#                           Name im Zertifikat der Router (tls in global.rsc, www-ssl in services, Signer extra_names);
#                           trägt es ihn, bekommen die Zonen www-ssl statt www. Befristete Freischaltungen gehen an
#                           die anderen Router weiter
#  "records"={"iot-hub"="192.168.10.60";"nas"={"192.168.10.5";"fd00:10::5"};"wiki"="nas"}   eigene Einträge
#                           (DN3.3) auf allen Routern und Geräten mit eigenem DNS-Server: IPv4 -> A, IPv6 -> AAAA,
#                           sonst CNAME; Namen ohne Punkt + Domain. Lang: "x.example"={"a"="192.168.10.7";"sub"="yes";
#                           "ttl"="1h"} (sub = samt Subdomains). Ein Name aus leases.rsc, dem Inventar oder einer
#                           post.rsc ist ein Fehler ($cfmCheck: RouterOS lehnt doppelte Einträge ab)
# Beispiel:
#  :global cfmDns {
#    "servers"={"9.9.9.9";"149.112.112.112";"86.54.11.100";"86.54.11.200"};
#    "cache"="64M";
#    "adlists"={"https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts"};
#    "allow"={"beispiel.de"};
#    "forward"={"standort2.example"="192.168.20.2"};
#    "log"={"memory"=20000;"syslog"="no"};
#    "self"={"zones"={"lan"};"deny"={"tracker.example"};"hours"=2}
#  }
# Leer bleibt es bei ({}) - ein leeres {} liest RouterOS als Codeblock (Syntaxfehler beim /import).
# ============================================================
:global cfmDns ({})
