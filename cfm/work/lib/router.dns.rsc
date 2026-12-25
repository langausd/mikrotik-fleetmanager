# ============================================================
# cfm lib/router.dns.rsc – Feature-Modul der Rolle router (DG4.6): DNS aus dns.rsc (DN3.1) und
# DNS-Selbstbedienung für Clients (DN3.2). router.rsc lädt es per $cfmFeat nur mit dns.rsc; Upstreams, Cache,
# den Forwarder cfm-upstream und den Abbau ohne dns.rsc erledigt die Rolle selbst.
# Von der Rolle: cfmCtx->"dup" = Upstreams (dns.rsc servers, sonst wan.dns)
# ============================================================
:global cfmG; :global cfmDns; :global cfmCtx; :global cfmDry
:global cfmEnsure; :global cfmWarn; :global cfmLog; :global cfmBody
:local dup ($cfmCtx->"dup")

# Adlisten (hosts-Format, Aktualisierung alle 4 h durch RouterOS); Zertifikat gegen den eingebauten Speicher.
# ssl-verify bleibt beim Standard yes: RouterOS meldet es nur als no zurück, gesetzt wäre es bei jedem Lauf neu
:foreach u in=($cfmDns->"adlists") do={
  $cfmEnsure m="/ip/dns/adlist" k=("dnsal:" . $u) n=({"url"=$u}) p=({"url"=$u})
}
# Ausnahmen und Weiterleitungen sind FWD-Einträge mit match-subdomain (die Domain samt Subdomains). Ausnahmen
# gehen an den Forwarder cfm-upstream mit allen Upstreams (legt die Rolle an) - so trägt ein Ausfall des ersten
# sie nicht mit
:if ([:len $dup] > 0) do={
  :foreach a in=($cfmDns->"allow") do={
    $cfmEnsure m="/ip/dns/static" k=("dnsallow:" . $a) n=({"name"=$a;"type"="FWD"}) p=({"name"=$a;"type"="FWD";"forward-to"="cfm-upstream";"match-subdomain"="yes"})
  }
}
:foreach fd,fs in=($cfmDns->"forward") do={
  # Ziel: eine Adresse oder eine Liste (RouterOS: durch Komma getrennt)
  :local ft ""
  :foreach s in=[:toarray $fs] do={ :if ([:len $ft] > 0) do={ :set ft ($ft . ",") }; :set ft ($ft . [:tostr $s]) }
  $cfmEnsure m="/ip/dns/static" k=("dnsfwd:" . $fd) n=({"name"=$fd;"type"="FWD"}) p=({"name"=$fd;"type"="FWD";"forward-to"=$ft;"match-subdomain"="yes"})
}

# Abfrage-Log je Client: Topic dns ohne packet ("query from <Client>: #n <Name>" / "done query: #n … <Antwort>").
# log.memory = Zeilen im RAM-Puffer cfmdns (0/leer = aus), log.syslog = "yes" zusätzlich an den Syslog-Server
# (cfmremote aus base). Regeln ohne comment wie in base; topics kommen als Liste zurück
:local dlr do={
  :local r ({})
  :foreach i in=[/system/logging/find where action=$1] do={ :if ([:tostr [/system/logging/get $i topics]] = "dns;!packet") do={ :set ($r->[:len $r]) $i } }
  :return $r
}
:local dlm [:tonum ($cfmDns->"log"->"memory")]
:if ([:typeof $dlm] = "num" and $dlm > 0) do={
  $cfmEnsure m="/system/logging/action" k="log:dns" n=({"name"="cfmdns"}) p=({"name"="cfmdns";"target"="memory";"memory-lines"=[:tostr $dlm]})
  :if ([:len [$dlr "cfmdns"]] = 0 and $cfmDry != true) do={ /system/logging/add action="cfmdns" topics="dns,!packet" }
} else={
  # Regel vor der Aktion entfernen (die Aktion räumt die GC weg, eine Regel ohne Aktion bliebe ungültig stehen)
  :if ([:len [/system/logging/action/find where name="cfmdns"]] > 0 and $cfmDry != true) do={ /system/logging/remove [find where action="cfmdns"] }
}
:if ([:len [/system/logging/action/find where name="cfmremote"]] > 0) do={
  :local drs [$dlr "cfmremote"]
  :if ([:tostr ($cfmDns->"log"->"syslog")] = "yes") do={
    :if ([:len $drs] = 0 and $cfmDry != true) do={ /system/logging/add action="cfmremote" topics="dns,!packet" }
  } else={
    :if ([:len $drs] > 0 and $cfmDry != true) do={ :foreach i in=$drs do={ /system/logging/remove $i } }
  }
}

# DNS-Selbstbedienung (DN3.2, dns.rsc self): Clients aus self.zones sehen im Lesezeichen cfm-DNS (WebFig des
# Gateways, User self.user der Gruppe cfm-dns: read,api,rest-api - ohne password) ihre Abfragen und schalten eine
# gesperrte Domain für self.hours frei. Anfrage = Log-Eintrag "cfm-dnsreq: <Domain> <IP>" per /execute, danach
# /system/script/run cfm-dnsreq (dont-require-permissions: der User selbst darf nichts schreiben; ein :global aus
# /execute käme im Skript nicht an). Den Rumpf des Skripts liefert lib/router.dnsreq.rsc, davor stehen die
# Einstellungen als Locals. Der Scheduler (1 min) startet es nur, wenn eine Freischaltung abgelaufen ist.
# dnsui:perm (vom Admin im Lesezeichen) bleibt stehen, bis es in allow steht. Die WebFig-Freigabe aus den Zonen
# setzen base (Dienst www) und router.rsc (Firewall)
:local dself ($cfmDns->"self")
:if ([:typeof $dself] = "array" and [:len ($dself->"zones")] > 0 and [:len $dup] > 0) do={
  :local su [:tostr ($dself->"user")]
  :if ([:len $su] = 0) do={ :set su "dns" }
  :local sh [:tonum ($dself->"hours")]
  :if ([:typeof $sh] != "num" or $sh < 1) do={ :set sh 2 }
  # Werte landen im Skripttext: Anführungszeichen, Backslash und $ fallen weg ($cfmCheck prüft die Namen)
  :local san do={ :local o ""; :for i from=0 to=([:len $1] - 1) do={ :local ch [:pick $1 $i]; :if ($ch != "\"" and $ch != "\\" and $ch != "\$") do={ :set o ($o . $ch) } }; :return $o }
  :local dl ""
  :foreach x in=($dself->"deny") do={ :if ([:len $dl] > 0) do={ :set dl ($dl . ";") }; :set dl ($dl . "\"" . [$san [:tostr $x]] . "\"") }
  :local site [:tostr ($cfmG->"notify"->"site")]
  :if ([:len $site] = 0) do={ :set site [:tostr ($cfmG->"domain")] }
  :local body [$cfmBody "router.dnsreq"]
  :local src {%XDN001%}
  :set src ($src . ":local dur " . ($sh * 3600) . "\n:local deny ({" . $dl . "})\n")
  :set src ($src . ":local nu \"" . [$san [:tostr ($cfmG->"notify"->"url")]] . "\"\n:local site \"" . [$san $site] . "\"\n")
  # Weitergabe an die anderen Router (TODO 69, DN3.2.1): MGMT-Adressen aus dem Manifest (rpeer), REST mit dem User der
  # Selbstbedienung (Passwort per Secret-Push in /ppp/secret cfm:dnsui), https sobald das Zertifikat den Namen trägt
  :global cfmMf; :global cfmSelfHttps
  :local pl ""
  :foreach x in=($cfmMf->"rpeer") do={ :if ([:len $pl] > 0) do={ :set pl ($pl . ";") }; :set pl ($pl . "\"" . [$san [:tostr $x]] . "\"") }
  # URL je Nachbar: <pa><Adresse><pp>/rest/execute
  :local pa "http://"
  :local pp (":" . [:tostr ($cfmG->"services"->"www")])
  :if ([:len [:tostr ($cfmG->"services"->"www")]] = 0) do={ :set pp ":80" }
  :if ([$cfmSelfHttps]) do={ :set pa "https://"; :set pp (":" . [:tostr ($cfmG->"services"->"www-ssl")]) }
  :set src ($src . ":local peers ({" . $pl . "})\n:local pa \"" . $pa . "\"\n:local pp \"" . $pp . "\"\n:local su \"" . [$san $su] . "\"\n")
  :set src ($src . $body . "\n\$dnsreq dur=\$dur deny=\$deny nu=\$nu site=\$site peers=\$peers pa=\$pa pp=\$pp su=\$su\n")
  # Fehlt der User oder (mit Nachbarn) das Passwort der Weitergabe, Secret-Push anfordern (SV 0): Bei gleichem
  # Vault-Stand käme sonst keiner (Update auf 0.9.2: Weitergabe mit 401, Hardware 2026-12-24). Der Platzhalter
  # sorgt dafür, dass die Rolle nur einmal anfordert, auch ohne Passwort im Vault
  :if ($cfmDry != true) do={
    :local np ([:len $pl] > 0 and [:len [/ppp/secret/find where name="cfm:dnsui"]] = 0)
    :if ($np or [:len [/user/find where name=$su]] = 0) do={
      :if ($np) do={ /ppp/secret/add name="cfm:dnsui" password=[:rndstr length=40 from="abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"] disabled=yes comment="cfm-sys:dnsui" }
      :onerror e in={ /ppp/secret/set [find where name="cfm:key"] comment="cfm-sys:key sv=0" } do={}
      $cfmLog ({%XDN003 su=$su%})
    }
  }
  $cfmEnsure m="/user/group" k="grp:dns" n=({"name"="cfm-dns"}) p=({"name"="cfm-dns";"policy"="read,api,rest-api"})
  # Passwort per Secret-Push aus dem Vault (user.<self.user>), bis dahin abgeschaltet
  $cfmEnsure m="/user" k=("user:" . $su) n=({"name"=$su}) p=({"name"=$su;"group"="cfm-dns"}) a=({"password"=[:rndstr length=40 from="abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"];"disabled"="yes"})
  # sensitive: das Skript liest das Passwort für die Weitergabe aus /ppp/secret (nur mit Nachbarn)
  :local pol "read,write,test"
  :if ([:len $pl] > 0) do={ :set pol "read,write,test,sensitive" }
  $cfmEnsure m="/system/script" k="sys:dnsreq" n=({"name"="cfm-dnsreq"}) p=({"name"="cfm-dnsreq";"source"=$src;"policy"=$pol;"dont-require-permissions"="yes"})
  # Name der Selbstbedienung (TODO 69, DN3.2.1): A-Eintrag auf die feste Adresse self.addr
  :global cfmSelfFqdn
  :local fq [$cfmSelfFqdn]
  :if ([:len $fq] > 0 and [:len [:tostr ($dself->"addr")]] > 0) do={
    $cfmEnsure m="/ip/dns/static" k="dnsself" n=({"name"=$fq;"type"="A"}) p=({"name"=$fq;"type"="A";"address"=[:tostr ($dself->"addr")]})
  }
  $cfmEnsure m="/system/scheduler" k="sys:dnsreq" n=({"name"="cfm-dnsreq"}) p=({"name"="cfm-dnsreq";"interval"="1m";"start-time"="startup";"on-event"=":local n ([:tonsec [:timestamp]] / 1000000000); :local go false; :foreach i in=[/ip/dns/static/find where comment~\"^dnsui:tmp:\"] do={ :local c [:tostr [/ip/dns/static/get \$i comment]]; :local p [:find \$c \" \" 10]; :if ([:typeof \$p] != \"num\") do={ :set p [:len \$c] }; :if ([:tonum [:pick \$c 10 \$p]] <= \$n) do={ :set go true } }; :if (\$go) do={ /system/script/run cfm-dnsreq }";"policy"="read,write,test"})
  :local pm ""
  :foreach i in=[/ip/dns/static/find where comment~"^dnsui:perm"] do={ :set pm ($pm . " " . [/ip/dns/static/get $i name]) }
  :if ([:len $pm] > 0) do={ $cfmWarn ({%XDN002 pm=$pm%}) }
} else={
  # ohne Selbstbedienung: User, Gruppe, Skript und Scheduler räumt die GC weg; befristete Freischaltungen
  # liefen sonst nie ab
  :if ($cfmDry != true) do={
    /ip/dns/static/remove [find where comment~"^dnsui:tmp:"]
    /ppp/secret/remove [find where name="cfm:dnsui"]
  }
}
