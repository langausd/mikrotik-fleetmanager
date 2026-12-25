# ============================================================
# cfm lib/router.dnsreq.rsc – Rumpf des Skripts cfm-dnsreq (Rolle router, DNS-Selbstbedienung DN3.2)
# Kein Import: lib/router.dns.rsc setzt davor ":local dur/deny/nu/site" (cfm-dns.js liest dur und deny
# daraus) und dahinter den Aufruf. Als Funktion, damit die Datei auch allein :parse besteht ($cfmRelease).
#  dur   Dauer einer Freischaltung in s     deny  Domains, die nie freigeschaltet werden (samt Subdomains)
#  nu    notify.url (leer = keine Meldung)  site  Name des Standorts für die Meldung
#  peers MGMT-Adressen der anderen Router    pa/pp URL davor/danach (http(s)://, :<Port>)   su  User (REST)
# Weitergabe (TODO 69, DN3.2.1): Eine Freischaltung geht per REST (/rest/execute als su, Passwort aus /ppp/secret
# cfm:dnsui) an die anderen Router: Log-Eintrag "cfm-dnsfwd: <Domain> <Ablauf> <IP>" und Lauf von cfm-dnsreq dort.
# Der übernimmt den Ablauf (deny gilt auch dort), reicht nicht weiter und meldet nichts an notify.url.
# Anfrage = Log-Eintrag "cfm-dnsreq: <Domain> <IP>" (Lesezeichen cfm-DNS per /execute).
# Request done once its own log line "cfm-DNS010:<result>:<domain>:<log id> <text>" exists (DG1.7.2). Freischaltung = FWD an cfm-upstream mit Kommentar
# dnsui:tmp:<Ablauf> <IP> (die GC fasst nur cfm: an); Meldung ev=dnsreq an notify.url (DU4.1)
# ============================================================
:local dnsreq do={
  :local dre "^[a-z0-9_]([a-z0-9_-]*[a-z0-9])?(\\.[a-z0-9_]([a-z0-9_-]*[a-z0-9])?)+\$"
  :local isDeny do={ :local r false; :foreach x in=$2 do={ :local lx [:len $x]; :if ($1 = $x or ([:len $1] > $lx and [:pick $1 ([:len $1] - $lx - 1) [:len $1]] = ("." . $x))) do={ :set r true } }; :return $r }
  # Nacheinander: Läuft schon ein Lauf, der vor diesem begann, erst dessen Ende abwarten (höchstens 60 s) - er hat die
  # Anfrage dieses Laufs vielleicht nicht mehr gesehen. Früher holte das ein Lauf je Minute nach, der jedes Mal das ganze
  # Log durchsuchte (auf einem CRS328 rund 9 s CPU)
  :local js [/system/script/job/find where script="cfm-dnsreq"]
  :local me [:pick $js ([:len $js] - 1)]
  :local jw 0
  :while ($jw < 60 and [:len $js] > 1 and [:pick $js 0] != $me) do={ :delay 1s; :set jw ($jw + 1); :set js [/system/script/job/find where script="cfm-dnsreq"] }
  {
    :local now ([:tonsec [:timestamp]] / 1000000000)
    :local ident [/system/identity/get name]
    # abgelaufene Freischaltungen entfernen
    :foreach i in=[/ip/dns/static/find where comment~"^dnsui:tmp:"] do={
      :local c [:tostr [/ip/dns/static/get $i comment]]
      :local p [:find $c " " 10]
      :if ([:typeof $p] != "num") do={ :set p [:len $c] }
      :if ([:tonum [:pick $c 10 $p]] <= $now) do={
        :log info ({%XDQ001 name=[/ip/dns/static/get $i name]%})
        /ip/dns/static/remove $i
      }
    }
    # von einem anderen Router weitergereicht: Ablauf übernehmen (den späteren), nicht weiterreichen
    :foreach i in=[/log/find where buffer=memory and message~"^cfm-dnsfwd: "] do={
      :local id [:tostr $i]
      :set id [:pick $id 1 [:len $id]]
      :if ([:len [/log/find where buffer=memory and message~("^cfm-XDQ00[89]:[^ ]*:" . $id . " ")]] = 0) do={
        :local r [:pick [:tostr [/log/get $i message]] 12 1000]
        :local d ""
        :local u 0
        :local ip ""
        :local p1 [:find $r " "]
        :if ([:typeof $p1] = "num") do={
          :set d [:pick $r 0 $p1]
          :local r2 [:pick $r ($p1 + 1) [:len $r]]
          :local p2 [:find $r2 " "]
          :if ([:typeof $p2] = "num") do={ :set u [:tonum [:pick $r2 0 $p2]]; :set ip [:pick $r2 ($p2 + 1) [:len $r2]] } else={ :set u [:tonum $r2] }
        }
        :if ([:typeof [:toip $ip]] != "ip") do={ :set ip "" }
        :local ok ([:len $d] <= 253 and $d ~ $dre and [:typeof $u] = "num")
        :if ($ok) do={ :set ok ($u > $now and ![$isDeny $d $deny]) }
        :if ($ok) do={
          :local ex [/ip/dns/static/find where name=$d and type="FWD"]
          :if ([:len $ex] > 0) do={
            :local c [:tostr [/ip/dns/static/get [:pick $ex 0] comment]]
            :local p [:find $c " " 10]
            :if ([:typeof $p] != "num") do={ :set p [:len $c] }
            :if ($c ~ "^dnsui:tmp:" and [:tonum [:pick $c 10 $p]] < $u) do={ /ip/dns/static/set [:pick $ex 0] comment=("dnsui:tmp:" . $u . " " . $ip) }
          } else={
            /ip/dns/static/add name=$d type=FWD forward-to=cfm-upstream match-subdomain=yes comment=("dnsui:tmp:" . $u . " " . $ip)
          }
          :log info ({%XDQ008 d=$d req=$id%})
        } else={
          :if (!($d ~ $dre)) do={ :set d "?" }
          :log info ({%XDQ009 d=$d req=$id%})
        }
      }
    }
    # neue Anfragen aus dem Log
    :foreach i in=[/log/find where buffer=memory and message~"^cfm-dnsreq: "] do={
      :local id [:tostr $i]
      :set id [:pick $id 1 [:len $id]]
      :if ([:len [/log/find where buffer=memory and message~("^cfm-DNS010:[a-z]+:[^ ]*:" . $id . " ")]] = 0) do={
        :local m [:tostr [/log/get $i message]]
        :local r [:pick $m 12 [:len $m]]
        :local d $r
        :local ip ""
        :local sp [:find $r " "]
        :if ([:typeof $sp] = "num") do={ :set d [:pick $r 0 $sp]; :set ip [:pick $r ($sp + 1) [:len $r]] }
        :if ([:typeof [:toip $ip]] != "ip") do={ :set ip "" }
        :if ([:pick $d ([:len $d] - 1)] = ".") do={ :set d [:pick $d 0 ([:len $d] - 1)] }
        :local res "allowed"
        :if ([:len $d] > 253 or !($d ~ $dre)) do={ :set res "invalid"; :set d "?" }
        :if ($res = "allowed" and [$isDeny $d $deny]) do={ :set res "denied" }
        :local until 0
        :if ($res = "allowed") do={
          :set until ($now + $dur)
          :local ex [/ip/dns/static/find where name=$d and type="FWD"]
          :if ([:len $ex] > 0) do={
            :local c [:tostr [/ip/dns/static/get [:pick $ex 0] comment]]
            :if ($c ~ "^dnsui:tmp:") do={
              /ip/dns/static/set [:pick $ex 0] comment=("dnsui:tmp:" . $until . " " . $ip)
              :set res "extended"
            } else={ :set res "exists"; :set until 0 }
          } else={
            /ip/dns/static/add name=$d type=FWD forward-to=cfm-upstream match-subdomain=yes comment=("dnsui:tmp:" . $until . " " . $ip)
          }
        }
        # Log only in ASCII (DU3.4). Machine values after the ID: result, domain, request id (cfm-dns.js reads them)
        :local cl ""
        :if ([:len $ip] > 0) do={ :set cl ({%XDQ007 ip=$ip%}) }
        :local msg ({%XDQ003 d=$d h=($dur / 3600) cl=$cl%})
        :if ($res = "exists") do={ :set msg ({%XDQ004 d=$d cl=$cl%}) }
        :if ($res = "denied") do={ :set msg ({%XDQ005 d=$d cl=$cl%}) }
        :if ($res = "invalid") do={ :set msg ({%XDQ006 d=$d cl=$cl%}) }
        # dieselben Texte noch einmal im Log-Aufruf selbst, damit der Generator sie in ASCII setzt (DG1.7.2); $msg
        # behält die Umlaute für den Webhook (Hardware 2026-12-06: "f\C3\BCr" im Log)
        :local lcl ""
        :if ([:len $ip] > 0) do={ :set lcl ({%XDQ007 ip=$ip%}) }
        :if ($res = "exists") do={ :log info ({%DNS010 res=$res d=$d req=$id t=({%XDQ004 d=$d cl=$lcl%})%}) }
        :if ($res = "denied") do={ :log info ({%DNS010 res=$res d=$d req=$id t=({%XDQ005 d=$d cl=$lcl%})%}) }
        :if ($res = "invalid") do={ :log info ({%DNS010 res=$res d=$d req=$id t=({%XDQ006 d=$d cl=$lcl%})%}) }
        :if (!($res ~ "^(exists|denied|invalid)\$")) do={ :log info ({%DNS010 res=$res d=$d req=$id t=({%XDQ003 d=$d h=($dur / 3600) cl=$lcl%})%}) }
        # an die anderen Router weiterreichen (TODO 69): Freischaltung und Verlängerung
        :if (($res = "allowed" or $res = "extended") and [:len $peers] > 0) do={
          :local pw ""
          :onerror e in={ :set pw [/ppp/secret/get [find where name="cfm:dnsui"] password] } do={}
          # ohne as-string: Der Nachbar nimmt an und arbeitet im Hintergrund. Mit as-string antwortet er erst nach dem
          # Lauf - ein CRS328 mit vollem Log-Puffer braucht 9 s, /tool/fetch brach ab (Hardware 2026-12-24)
          :local js ("{\"script\":\":log info \\\"cfm-dnsfwd: " . $d . " " . $until . " " . $ip . "\\\"; /system/script/run cfm-dnsreq\"}")
          :local nok 0
          :foreach p in=$peers do={
            :onerror e in={
              /tool/fetch url=($pa . $p . $pp . "/rest/execute") http-method=post user=$su password=$pw check-certificate=no http-header-field="Content-Type: application/json" http-data=$js output=none
              :set nok ($nok + 1)
            } do={ :log warning ({%XDQ010 d=$d p=$p e=$e%}) }
          }
          :if ($nok > 0) do={ :log info ({%XDQ011 d=$d n=$nok%}) }
        }
        :if ([:len $nu] > 0 and $res != "invalid") do={
          :local t ($site . ": " . $ident . " - " . $msg)
          # Felder wie die Meldungen des Managers (DU4.1), Reihenfolge fest
          :local j ("{\"site\":\"" . $site . "\",\"host\":\"" . $ident . "\",\"ev\":\"dnsreq\",\"state\":\"once\",\"msg\":\"" . $msg . "\",\"text\":\"" . $t . "\",\"time\":\"" . [/system/clock/get date] . " " . [/system/clock/get time] . "\",\"level\":\"action\",\"device\":\"" . $ident . "\",\"message\":\"" . $t . "\",\"key\":\"dnsreq:" . $d . "\",\"domain\":\"" . $d . "\",\"client\":\"" . $ip . "\",\"result\":\"" . $res . "\",\"until\":" . $until . "}")
          :onerror e in={ /tool/fetch url=$nu http-method=post http-header-field="Content-Type: application/json" http-data=$j output=none } do={ :log warning ({%XDQ002 e=$e%}) }
        }
      }
    }
  }
}
