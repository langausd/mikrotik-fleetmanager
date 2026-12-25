# ============================================================
# cfm lib/router.ddns.rsc – body of the script cfm-ddns (role router, DynDNS DR4.4, DG4.6): update with the dyndns2
# protocol. Not imported: roles/router.rsc puts ":local url/name/ipUrl/wgV/dns" in front and the call behind. As a
# function, so that the file also passes :parse on its own ($cfmRelease).
#  url    update URL of the provider without hostname/myip (e.g. https://update.dedyn.io/nic/update)
#  name   its own DynDNS name       ipUrl  returns its own public address (default https://api.ipify.org)
#  wgV    WAN VLAN with VRRP (empty = single router: always)   dns  upstream for checking the name
# Steps per run (scheduler, default every 5 min): only as the master of the WAN VLAN; get its own address by ipUrl;
# resolve the name through the upstream (not through its own DNS: cache, forwarding); only if it differs or once a day
# GET url?hostname=<name>&myip=<ip> with HTTP basic "user:password" from /ppp/secret cfm:ddns (vault ddns.auth, secret
# push). Answer good/nochg = ok, otherwise a warning. Markers in RAM (cfmDdnsT/cfmDdnsIp): after a reboot the script
# sends once. No :return in :onerror (RouterOS peculiarity) - result through flags.
# ============================================================
:local ddns do={
  :global cfmDdnsT; :global cfmDdnsIp
  :local go true
  :if ([:len $wgV] > 0) do={
    :set go false
    :local vi [/interface/vrrp/find where name=("vrrp" . $wgV)]
    :if ([:len $vi] > 0) do={ :if ([:tostr [/interface/vrrp/get [:pick $vi 0] running]] = "true") do={ :set go true } }
  }
  :local cred ""
  :if ($go) do={
    :onerror e in={ :set cred [/ppp/secret/get [find where name="cfm:ddns"] password] } do={}
    :if ([:len $cred] = 0) do={ :log warning {%XDD001%}; :set go false }
  }
  :local ip ""
  :if ($go) do={
    :local raw ""
    :onerror e in={ :set raw [:tostr ([/tool/fetch url=$ipUrl output=user as-value]->"data")] } do={ :log warning ({%XDD002 ipUrl=$ipUrl e=$e%}) }
    :if ([:len $raw] > 0) do={ :for i from=0 to=([:len $raw] - 1) do={ :local ch [:pick $raw $i]; :if ($ch ~ "[0-9.]") do={ :set ip ($ip . $ch) } } }
    :if ([:typeof [:toip $ip]] != "ip") do={ :if ([:len $raw] > 0) do={ :log warning ({%XDD003 ipUrl=$ipUrl%}) }; :set go false }
  }
  :local ok false
  :if ($go) do={
    :local cur ""
    :onerror e in={ :if ([:len $dns] > 0) do={ :set cur [:tostr [:resolve domain-name=$name server=$dns]] } else={ :set cur [:tostr [:resolve domain-name=$name]] } } do={}
    :local now ([:tonsec [:timestamp]] / 1000000000)
    :local day true
    :if ([:typeof $cfmDdnsT] = "num") do={ :if (($now - $cfmDdnsT) < 86400 and $now >= $cfmDdnsT) do={ :set day false } }
    :if ($cur = $ip and [:tostr $cfmDdnsIp] = $ip and !$day) do={ :set ok true } else={
      :local u $cred; :local p ""
      :local c [:find $cred ":"]
      :if ([:typeof $c] != "nil") do={ :set u [:pick $cred 0 $c]; :set p [:pick $cred ($c + 1) [:len $cred]] }
      :local sep "?"
      :if ([:typeof [:find $url "?"]] != "nil") do={ :set sep "&" }
      :local full ($url . $sep . "hostname=" . $name . "&myip=" . $ip)
      :local ans ""
      :onerror e in={ :set ans [:tostr ([/tool/fetch url=$full user=$u password=$p output=user as-value http-header-field="User-Agent: cfm-ddns/1"]->"data")] } do={ :log warning ({%XDD004 name=$name e=$e%}); :set ans "" }
      :set ans [:pick $ans 0 40]
      :if ($ans ~ "^(good|nochg)") do={
        :set cfmDdnsT $now; :set cfmDdnsIp $ip; :set ok true
        :if ($cur != $ip) do={ :log info ({%XDD006 name=$name ip=$ip ans=$ans%}) }
      } else={ :if ([:len $ans] > 0) do={ :log warning ({%XDD005 ans=$ans name=$name%}) } }
    }
  }
  :return $ok
}
