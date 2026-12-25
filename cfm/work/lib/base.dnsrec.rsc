# ============================================================
# cfm lib/base.dnsrec.rsc – feature module of the role base (DG4.6): own DNS entries from dns.rsc records (DN3.3)
# base loads it on routers and on every device with its own DNS server (/ip/dns allow-remote-requests, e.g. a cage from
# a post.rsc - there from the apply after switching it on). Type from the value: IPv4 -> A, IPv6 -> AAAA, otherwise
# CNAME. Names and CNAME targets without a dot get the domain from global.rsc (like the names from leases.rsc, DN1.1).
#   "iot-hub"="192.168.10.60"               A
#   "nas"={"192.168.10.5";"fd00:10::5"}       A and AAAA (list: one entry per value)
#   "wiki"="nas"                             CNAME to nas.<domain>
#   "dev.example"={"a"="192.168.10.7";"sub"="yes";"ttl"="1h"}   long form: a/aaaa/cname (value or list),
#                                             sub = including subdomains (match-subdomain), ttl (default 1d)
# RouterOS rejects duplicate entries ("entry already exists"): a name that leases.rsc, a device or a post.rsc already
# provides is an error in $cfmCheck. cfm takes over entries with the same name and value (e.g. when moving from a
# post.rsc in the same release).
# ============================================================
:global cfmG; :global cfmDns; :global cfmEnsure
:local dom [:tostr ($cfmG->"domain")]
:foreach nm,x in=($cfmDns->"records") do={
  :local name [:tostr $nm]
  :if ([:typeof [:find $name "."]] = "nil" and [:len $dom] > 0) do={ :set name ($name . "." . $dom) }
  :local vals ({})
  :local ttl "1d"
  :local sub "no"
  :local long false
  :if ([:typeof $x] = "array") do={
    :foreach f in={"a";"aaaa";"cname"} do={ :if ([:typeof ($x->$f)] != "nothing") do={ :set long true } }
  }
  :if ($long) do={
    :foreach f in={"a";"aaaa";"cname"} do={
      :local y ($x->$f)
      :if ([:typeof $y] = "array") do={
        :foreach z in=$y do={ :set ($vals->[:len $vals]) [:tostr $z] }
      } else={
        :if ([:len [:tostr $y]] > 0) do={ :set ($vals->[:len $vals]) [:tostr $y] }
      }
    }
    :if ([:len [:tostr ($x->"ttl")]] > 0) do={ :set ttl [:tostr ($x->"ttl")] }
    :if ([:tostr ($x->"sub")] = "yes") do={ :set sub "yes" }
  } else={
    :if ([:typeof $x] = "array") do={
      :foreach z in=$x do={ :set ($vals->[:len $vals]) [:tostr $z] }
    } else={
      :set ($vals->[:len $vals]) [:tostr $x]
    }
  }
  :foreach v in=$vals do={
    :local p ({"name"=$name;"ttl"=$ttl;"match-subdomain"=$sub})
    :local n ({"name"=$name})
    :if ([:typeof [:toip $v]] = "ip") do={
      :set ($p->"type") "A"; :set ($p->"address") $v
    } else={
      :if ([:typeof [:toip6 $v]] = "ip6") do={
        :set ($p->"type") "AAAA"; :set ($p->"address") $v
      } else={
        :local c $v
        :if ([:typeof [:find $c "."]] = "nil" and [:len $dom] > 0) do={ :set c ($c . "." . $dom) }
        :set ($p->"type") "CNAME"; :set ($p->"cname") $c
      }
    }
    :set ($n->"type") ($p->"type")
    :if (($p->"type") = "CNAME") do={ :set ($n->"cname") ($p->"cname") } else={ :set ($n->"address") ($p->"address") }
    # A/AAAA: first label in front of the comment, so that Home Assistant names the device like that (TODO 118)
    :local hl ""
    :if (($p->"type") != "CNAME") do={
      :set hl $name
      :if ([:typeof [:find $name "."]] != "nil") do={ :set hl [:pick $name 0 [:find $name "."]] }
    }
    $cfmEnsure m="/ip/dns/static" k=("dnsrec:" . $name . ":" . ($p->"type") . ":" . $v) h=$hl n=$n p=$p
  }
}
