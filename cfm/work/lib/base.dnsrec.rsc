# ============================================================
# cfm lib/base.dnsrec.rsc – Feature-Modul der Rolle base (DG4.6): eigene DNS-Einträge aus dns.rsc records (DN3.3)
# base lädt es auf Routern und auf jedem Gerät mit eigenem DNS-Server (/ip/dns allow-remote-requests, z.B. ein Käfig
# aus post.rsc - dort ab dem Apply nach dem Einschalten). Typ aus dem Wert: IPv4 -> A, IPv6 -> AAAA, sonst CNAME.
# Namen und CNAME-Ziele ohne Punkt bekommen die Domain aus global.rsc (wie die Namen aus leases.rsc, DN1.1).
#   "iot-hub"="192.168.10.60"               A
#   "nas"={"192.168.10.5";"fd00:10::5"}       A und AAAA (Liste: je Wert ein Eintrag)
#   "wiki"="nas"                             CNAME auf nas.<domain>
#   "dev.example"={"a"="192.168.10.7";"sub"="yes";"ttl"="1h"}   lange Form: a/aaaa/cname (Wert oder Liste),
#                                             sub = samt Subdomains (match-subdomain), ttl (Standard 1d)
# RouterOS lehnt doppelte Einträge ab ("entry already exists"): Ein Name, den schon leases.rsc, ein Gerät oder eine
# post.rsc liefert, ist ein Fehler in $cfmCheck. Einträge mit demselben Namen und Wert übernimmt cfm (z.B. beim
# Umzug aus post.rsc im selben Release).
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
    # A/AAAA: erstes Label vor dem Kommentar, damit Home Assistant das Gerät so nennt (TODO 118)
    :local hl ""
    :if (($p->"type") != "CNAME") do={
      :set hl $name
      :if ([:typeof [:find $name "."]] != "nil") do={ :set hl [:pick $name 0 [:find $name "."]] }
    }
    $cfmEnsure m="/ip/dns/static" k=("dnsrec:" . $name . ":" . ($p->"type") . ":" . $v) h=$hl n=$n p=$p
  }
}
