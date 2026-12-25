# ============================================================
# cfm lib/router.dns.rsc – feature module of the role router (DG4.6): DNS from dns.rsc (DN3.1) and DNS self-service for
# clients (DN3.2). router.rsc only loads it with $cfmFeat if there is a dns.rsc; the role itself takes care of
# upstreams, cache, the forwarder cfm-upstream and the removal without dns.rsc.
# From the role: cfmCtx->"dup" = upstreams (dns.rsc servers, otherwise wan.dns)
# ============================================================
:global cfmG; :global cfmDns; :global cfmCtx; :global cfmDry
:global cfmEnsure; :global cfmWarn; :global cfmLog; :global cfmBody
:local dup ($cfmCtx->"dup")

# Ad lists (hosts format, updated every 4 h by RouterOS); certificate against the built-in store. ssl-verify stays at
# the default yes: RouterOS only reports it as no, if set it would be new with every run
:foreach u in=($cfmDns->"adlists") do={
  $cfmEnsure m="/ip/dns/adlist" k=("dnsal:" . $u) n=({"url"=$u}) p=({"url"=$u})
}
# Exceptions and forwarding are FWD entries with match-subdomain (the domain including subdomains). Exceptions go to the
# forwarder cfm-upstream with all upstreams (created by the role) - so a failure of the first one does not take them
# down
:if ([:len $dup] > 0) do={
  :foreach a in=($cfmDns->"allow") do={
    $cfmEnsure m="/ip/dns/static" k=("dnsallow:" . $a) n=({"name"=$a;"type"="FWD"}) p=({"name"=$a;"type"="FWD";"forward-to"="cfm-upstream";"match-subdomain"="yes"})
  }
}
:foreach fd,fs in=($cfmDns->"forward") do={
  # Target: an address or a list (RouterOS: separated by commas)
  :local ft ""
  :foreach s in=[:toarray $fs] do={ :if ([:len $ft] > 0) do={ :set ft ($ft . ",") }; :set ft ($ft . [:tostr $s]) }
  $cfmEnsure m="/ip/dns/static" k=("dnsfwd:" . $fd) n=({"name"=$fd;"type"="FWD"}) p=({"name"=$fd;"type"="FWD";"forward-to"=$ft;"match-subdomain"="yes"})
}

# Query log per client: topic dns without packet ("query from <client>: #n <name>" / "done query: #n … <answer>").
# log.memory = lines in the RAM buffer cfmdns (0/empty = off), log.syslog = "yes" additionally to the syslog server
# (cfmremote from base). Rules without comment as in base; topics come back as a list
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
  # Remove the rule before the action (the GC removes the action, a rule without its action would stay invalid)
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

# DNS self-service (DN3.2, dns.rsc self): clients from self.zones see their queries in the bookmark cfm-DNS (WebFig of
# the gateway, user self.user of the group cfm-dns: read,api,rest-api - without password) and unblock a blocked domain
# for self.hours. Request = log entry "cfm-dnsreq: <domain> <IP>" with /execute, then /system/script/run cfm-dnsreq
# (dont-require-permissions: the user itself may not write anything; a :global from /execute would not arrive in the
# script). lib/router.dnsreq.rsc provides the body of the script, the settings are in front as locals. The scheduler (1
# min) only starts it if a permission has expired. dnsui:perm (by the admin in the bookmark) stays until it is in allow.
# The WebFig permission from the zones is set by base (service www) and router.rsc (firewall)
:local dself ($cfmDns->"self")
:if ([:typeof $dself] = "array" and [:len ($dself->"zones")] > 0 and [:len $dup] > 0) do={
  :local su [:tostr ($dself->"user")]
  :if ([:len $su] = 0) do={ :set su "dns" }
  :local sh [:tonum ($dself->"hours")]
  :if ([:typeof $sh] != "num" or $sh < 1) do={ :set sh 2 }
  # Values end up in the script text: quotation marks, backslash and $ are dropped ($cfmCheck checks the names)
  :local san do={ :local o ""; :for i from=0 to=([:len $1] - 1) do={ :local ch [:pick $1 $i]; :if ($ch != "\"" and $ch != "\\" and $ch != "\$") do={ :set o ($o . $ch) } }; :return $o }
  :local dl ""
  :foreach x in=($dself->"deny") do={ :if ([:len $dl] > 0) do={ :set dl ($dl . ";") }; :set dl ($dl . "\"" . [$san [:tostr $x]] . "\"") }
  :local site [:tostr ($cfmG->"notify"->"site")]
  :if ([:len $site] = 0) do={ :set site [:tostr ($cfmG->"domain")] }
  :local body [$cfmBody "router.dnsreq"]
  :local src {%XDN001%}
  :set src ($src . ":local dur " . ($sh * 3600) . "\n:local deny ({" . $dl . "})\n")
  :set src ($src . ":local nu \"" . [$san [:tostr ($cfmG->"notify"->"url")]] . "\"\n:local site \"" . [$san $site] . "\"\n")
  # Passing on to the other routers (TODO 69, DN3.2.1): management addresses from the manifest (rpeer), REST with the
  # user of the self-service (password by secret push in /ppp/secret cfm:dnsui), https as soon as the certificate
  # carries the name
  :global cfmMf; :global cfmSelfHttps
  :local pl ""
  :foreach x in=($cfmMf->"rpeer") do={ :if ([:len $pl] > 0) do={ :set pl ($pl . ";") }; :set pl ($pl . "\"" . [$san [:tostr $x]] . "\"") }
  # URL per neighbor: <pa><address><pp>/rest/execute
  :local pa "http://"
  :local pp (":" . [:tostr ($cfmG->"services"->"www")])
  :if ([:len [:tostr ($cfmG->"services"->"www")]] = 0) do={ :set pp ":80" }
  :if ([$cfmSelfHttps]) do={ :set pa "https://"; :set pp (":" . [:tostr ($cfmG->"services"->"www-ssl")]) }
  :set src ($src . ":local peers ({" . $pl . "})\n:local pa \"" . $pa . "\"\n:local pp \"" . $pp . "\"\n:local su \"" . [$san $su] . "\"\n")
  :set src ($src . $body . "\n\$dnsreq dur=\$dur deny=\$deny nu=\$nu site=\$site peers=\$peers pa=\$pa pp=\$pp su=\$su\n")
  # If the user or (with neighbors) the password for passing on is missing, request a secret push (SV 0): with the same
  # vault state none would come otherwise (update to 0.9.2: passing on with 401, hardware 2026-12-24). The placeholder
  # makes sure that the role only requests it once, even without a password in the vault
  :if ($cfmDry != true) do={
    :local np ([:len $pl] > 0 and [:len [/ppp/secret/find where name="cfm:dnsui"]] = 0)
    :if ($np or [:len [/user/find where name=$su]] = 0) do={
      :if ($np) do={ /ppp/secret/add name="cfm:dnsui" password=[:rndstr length=40 from="abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"] disabled=yes comment="cfm-sys:dnsui" }
      :onerror e in={ /ppp/secret/set [find where name="cfm:key"] comment="cfm-sys:key sv=0" } do={}
      $cfmLog ({%XDN003 su=$su%})
    }
  }
  $cfmEnsure m="/user/group" k="grp:dns" n=({"name"="cfm-dns"}) p=({"name"="cfm-dns";"policy"="read,api,rest-api"})
  # Password by secret push from the vault (user.<self.user>), disabled until then
  $cfmEnsure m="/user" k=("user:" . $su) n=({"name"=$su}) p=({"name"=$su;"group"="cfm-dns"}) a=({"password"=[:rndstr length=40 from="abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"];"disabled"="yes"})
  # sensitive: the script reads the password for passing on from /ppp/secret (only with neighbors)
  :local pol "read,write,test"
  :if ([:len $pl] > 0) do={ :set pol "read,write,test,sensitive" }
  $cfmEnsure m="/system/script" k="sys:dnsreq" n=({"name"="cfm-dnsreq"}) p=({"name"="cfm-dnsreq";"source"=$src;"policy"=$pol;"dont-require-permissions"="yes"})
  # Name of the self-service (TODO 69, DN3.2.1): A entry to the fixed address self.addr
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
  # without self-service: the GC removes user, group, script and scheduler; temporary permissions would never expire
  # otherwise
  :if ($cfmDry != true) do={
    /ip/dns/static/remove [find where comment~"^dnsui:tmp:"]
    /ppp/secret/remove [find where name="cfm:dnsui"]
  }
}
