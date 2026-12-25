# ============================================================
# cfm lib/router.dnsreq.rsc – body of the script cfm-dnsreq (role router, DNS self-service DN3.2)
# Not imported: lib/router.dns.rsc puts ":local dur/deny/nu/site" in front (cfm-dns.js reads dur and deny from it) and
# the call behind. As a function, so that the file also passes :parse on its own ($cfmRelease).
#  dur   duration of a permission in s      deny  domains that are never unblocked (including subdomains)
#  nu    notify.url (empty = no message)    site  name of the site for the message
#  peers management addresses of the other routers    pa/pp URL before/after (http(s)://, :<port>)   su  user (REST)
# Passing on (TODO 69, DN3.2.1): a permission goes over REST (/rest/execute as su, password from /ppp/secret cfm:dnsui)
# to the other routers: log entry "cfm-dnsfwd: <domain> <expiry> <IP>" and a run of cfm-dnsreq there. That one takes
# over the expiry (deny applies there as well), does not pass it on and reports nothing to notify.url.
# Request = log entry "cfm-dnsreq: <domain> <IP>" (bookmark cfm-DNS with /execute). Request done once its own log line
# "cfm-DNS010:<result>:<domain>:<log id> <text>" exists (DG1.7.2). Permission = FWD to cfm-upstream with the comment
# dnsui:tmp:<expiry> <IP> (the GC only touches cfm:); message ev=dnsreq to notify.url (DU4.1)
# ============================================================
:local dnsreq do={
  :local dre "^[a-z0-9_]([a-z0-9_-]*[a-z0-9])?(\\.[a-z0-9_]([a-z0-9_-]*[a-z0-9])?)+\$"
  :local isDeny do={ :local r false; :foreach x in=$2 do={ :local lx [:len $x]; :if ($1 = $x or ([:len $1] > $lx and [:pick $1 ([:len $1] - $lx - 1) [:len $1]] = ("." . $x))) do={ :set r true } }; :return $r }
  # One after the other: if a run that started before this one is still going, wait for its end first (60 s at most) -
  # it may not have seen the request of this run any more. Before, a run every minute made up for that and searched the
  # whole log each time (about 9 s of CPU on a CRS328)
  :local js [/system/script/job/find where script="cfm-dnsreq"]
  :local me [:pick $js ([:len $js] - 1)]
  :local jw 0
  :while ($jw < 60 and [:len $js] > 1 and [:pick $js 0] != $me) do={ :delay 1s; :set jw ($jw + 1); :set js [/system/script/job/find where script="cfm-dnsreq"] }
  {
    :local now ([:tonsec [:timestamp]] / 1000000000)
    :local ident [/system/identity/get name]
    # remove expired permissions
    :foreach i in=[/ip/dns/static/find where comment~"^dnsui:tmp:"] do={
      :local c [:tostr [/ip/dns/static/get $i comment]]
      :local p [:find $c " " 10]
      :if ([:typeof $p] != "num") do={ :set p [:len $c] }
      :if ([:tonum [:pick $c 10 $p]] <= $now) do={
        :log info ({%XDQ001 name=[/ip/dns/static/get $i name]%})
        /ip/dns/static/remove $i
      }
    }
    # passed on by another router: take over the expiry (the later one), do not pass it on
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
    # new requests from the log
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
        # the same texts once more in the log call itself, so that the generator turns them into ASCII (DG1.7.2); $msg
        # keeps the umlauts for the webhook (hardware 2026-12-06: "f\C3\BCr" in the log)
        :local lcl ""
        :if ([:len $ip] > 0) do={ :set lcl ({%XDQ007 ip=$ip%}) }
        :if ($res = "exists") do={ :log info ({%DNS010 res=$res d=$d req=$id t=({%XDQ004 d=$d cl=$lcl%})%}) }
        :if ($res = "denied") do={ :log info ({%DNS010 res=$res d=$d req=$id t=({%XDQ005 d=$d cl=$lcl%})%}) }
        :if ($res = "invalid") do={ :log info ({%DNS010 res=$res d=$d req=$id t=({%XDQ006 d=$d cl=$lcl%})%}) }
        :if (!($res ~ "^(exists|denied|invalid)\$")) do={ :log info ({%DNS010 res=$res d=$d req=$id t=({%XDQ003 d=$d h=($dur / 3600) cl=$lcl%})%}) }
        # pass on to the other routers (TODO 69): permission and extension
        :if (($res = "allowed" or $res = "extended") and [:len $peers] > 0) do={
          :local pw ""
          :onerror e in={ :set pw [/ppp/secret/get [find where name="cfm:dnsui"] password] } do={}
          # without as-string: the neighbor accepts it and works in the background. With as-string it only answers after
          # the run - a CRS328 with a full log buffer needs 9 s, /tool/fetch gave up (hardware 2026-12-24)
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
          # Fields like the messages of the manager (DU4.1), fixed order
          :local j ("{\"site\":\"" . $site . "\",\"host\":\"" . $ident . "\",\"ev\":\"dnsreq\",\"state\":\"once\",\"msg\":\"" . $msg . "\",\"text\":\"" . $t . "\",\"time\":\"" . [/system/clock/get date] . " " . [/system/clock/get time] . "\",\"level\":\"action\",\"device\":\"" . $ident . "\",\"message\":\"" . $t . "\",\"key\":\"dnsreq:" . $d . "\",\"domain\":\"" . $d . "\",\"client\":\"" . $ip . "\",\"result\":\"" . $res . "\",\"until\":" . $until . "}")
          :onerror e in={ /tool/fetch url=$nu http-method=post http-header-field="Content-Type: application/json" http-data=$j output=none } do={ :log warning ({%XDQ002 e=$e%}) }
        }
      }
    }
  }
}
