# ============================================================
# cfm lib/router.site.rsc – feature module of the role router (DG4.6): site coupling with WireGuard (DR4.3). router.rsc
# only loads it with $cfmFeat if there are "sites" in wireguard.rsc. Per remote site:
#  * interface wg-site-<name> (listen-port of its own, default 13232) in the interface list Z-<name> - the site is a
#    zone like any other, the policy in global.rsc decides (line "<name>"=... and target <name>)
#  * a peer with its public key, allowed-address = its networks, keepalive 25 s; the endpoint (name:port) is resolved
#    through the first upstream (:resolve server=), not through the router DNS - otherwise a name in a forwarded domain
#    would go into the tunnel that is not up yet. The script cfm-wgsite resolves names again every 2 min and sets the
#    address anew after a DynDNS change
#  * routes to its networks through the interface; with VRRP additionally with distance 10 through the management VIP:
#    on the backups the tunnel is off (on-master/on-backup like wg-admin), the route through the interface inactive, the
#    one through the VIP takes effect - without switching by script
#  * DNS forwarding of its domain to its resolver ("domain" -> "dns", FWD with match-subdomain); if the own domain lies
#    below it, the own domain goes to the own upstream before that (DR4.3.3)
#  Without a pubkey (other side not set up yet) the site is only prepared: interface, key, zone and open port yes,
#  routes and DNS forwarding no - otherwise traffic to its networks would end in the tunnel without a peer, even if they
#  can be reached in another way until the switch (e.g. through a VPN of the internet router, DR4.3.1).
#  With "via"="wan" (DR4.3.2) the site runs through the internet router until then: DNS forwarding yes (normal route,
#  i.e. through the internet router), DNS from its networks open on the WAN (firewall in router.rsc), no warning. With
#  VRRP the DNS service sends the answer to a request to the VIP through its interface (vrrp<WAN>, only /32) and looks
#  for a routed target there by ARP instead of following the route - the answer gets lost (hardware, two sites
#  2026-12-18, ROUTEROS-QUIRKS). Hence: table cfm-wan with a default through the WAN gateway, answers from port 53 to
#  the networks of the site go there by mark-routing (mangle output) (TODO 128). A route through "gw%vrrp<WAN>" stays
#  inactive, dst-nat to the own address does not help (lab 7.25.2)
# All routers of a site have the same private key (vault wg.site, secret push; public "wgsitepub" in the manifest). If
# an interface differs, the role requests the secret push (sv=0, like DR4.2).
# From the role: cfmCtx->"wgV" = VLAN of the WAN with VRRP (empty = single router), "mv" = management VLAN, "up" =
# first upstream, "dup" = all upstreams (empty with DHCP on the WAN and no servers in dns.rsc), "wgw" = WAN gateway
# (empty with DHCP on the WAN)
# ============================================================
:global cfmG; :global cfmWg; :global cfmMf; :global cfmCtx; :global cfmDry
:global cfmEnsure; :global cfmNet; :global cfmLog; :global cfmWarn; :global cfmAllowEntry; :global cfmSeen
:local wgV [:tostr ($cfmCtx->"wgV")]
:local mv [:tostr ($cfmCtx->"mv")]
:local up [:tostr ($cfmCtx->"up")]
:local dup ($cfmCtx->"dup")
:local wgw [:tostr ($cfmCtx->"wgw")]
# DNS forwarding of the sites, sorted from the longest to the shortest domain (key = 900 - length, then the domain)
:local fwd ({})
:local own [:tostr ($cfmG->"domain")]
:local below false
# Networks of the sites through the WAN (via=wan without a pubkey) for the DNS answers of the VIP
:local wanNets ({})
# with VRRP only on on the master of the WAN VLAN (like wg-admin; afterwards on-master/on-backup switch it)
:local wgDis "no"
:if ([:len $wgV] > 0) do={
  :set wgDis "yes"
  :local vi [/interface/vrrp/find where name=("vrrp" . $wgV)]
  :if ([:len $vi] > 0) do={ :if ([:tostr [/interface/vrrp/get [:pick $vi 0] running]] = "true") do={ :set wgDis "no" } }
}
:local spub [:tostr ($cfmMf->"wgsitepub")]
:local asked false
:local names ({})
:foreach sn,sd in=($cfmWg->"sites") do={
  :local ifn ("wg-site-" . $sn)
  :local port [:tonum ($sd->"port")]
  :if ([:typeof $port] != "num") do={ :set port 13232 }
  $cfmEnsure m="/interface/wireguard" k=("wg:site:" . $sn) n=({"name"=$ifn}) p=({"name"=$ifn;"listen-port"=$port;"disabled"=$wgDis})
  :if ([:len $spub] > 0 and !$asked) do={
    :local cur ""
    :onerror e in={ :set cur [:tostr [/interface/wireguard/get [find where name=$ifn] public-key]] } do={}
    :if ($cur != $spub) do={
      :set asked true
      :if ($cfmDry != true) do={ :onerror e in={ /ppp/secret/set [find where name="cfm:key"] comment="cfm-sys:key sv=0" } do={} }
      $cfmLog ({%XST001 ifn=$ifn%})
    }
  }
  $cfmEnsure m="/interface/list/member" k=("ilm:site:" . $sn) n=({"list"=("Z-" . $sn);"interface"=$ifn}) p=({"list"=("Z-" . $sn);"interface"=$ifn})
  # Peer: without a pubkey (other side not set up yet) the interface stays without a peer
  :local pk [:tostr ($sd->"pubkey")]
  :local aa ""
  :foreach n in=($sd->"nets") do={ :if ([:len $aa] > 0) do={ :set aa ($aa . ",") }; :set aa ($aa . [:tostr $n]) }
  :if ([:len $pk] > 0 and [:len $aa] > 0) do={
    :local pp ({"interface"=$ifn;"public-key"=$pk;"allowed-address"=$aa;"persistent-keepalive"="25s"})
    :local ep [:tostr ($sd->"endpoint")]
    :if ([:len $ep] > 0) do={
      :local c [:find $ep ":"]
      :local eh $ep
      :local epo 13232
      :if ([:typeof $c] != "nil") do={ :set eh [:pick $ep 0 $c]; :set epo [:tonum [:pick $ep ($c + 1) [:len $ep]]] }
      :set ($pp->"endpoint-port") $epo
      :if ([:typeof [:toip $eh]] = "ip") do={ :set ($pp->"endpoint-address") $eh } else={
        :set ($names->[:len $names]) ({("wgp:site:" . $sn);$eh})
        :local rip ""
        :onerror e in={ :if ([:len $up] > 0) do={ :set rip [:tostr [:resolve domain-name=$eh server=$up]] } else={ :set rip [:tostr [:resolve domain-name=$eh]] } } do={}
        :if ([:len $rip] > 0) do={ :set ($pp->"endpoint-address") $rip } else={ $cfmWarn ({%XST002 sn=$sn eh=$eh%}) }
      }
    }
    $cfmEnsure m="/interface/wireguard/peers" k=("wgp:site:" . $sn) n=({"interface"=$ifn;"public-key"=$pk}) p=$pp
  } else={
    :if ([:len $pk] = 0 and [:tostr ($sd->"via")] != "wan") do={ $cfmWarn ({%XST003 sn=$sn%}) }
  }
  # Routes to the networks of the site; with VRRP falling back through the management VIP (distance 10) while the tunnel
  # is off here. Only with a pubkey (DR4.3.1): before that the tunnel has no other side
  :if ([:len $pk] > 0) do={
    :local i 0
    :foreach n in=($sd->"nets") do={
      $cfmEnsure m="/ip/route" k=("rts:" . $sn . ":" . $i) p=({"dst-address"=[:tostr $n];"gateway"=$ifn;"distance"=1})
      :if ([:len $wgV] > 0) do={
        $cfmEnsure m="/ip/route" k=("rtb:" . $sn . ":" . $i) p=({"dst-address"=[:tostr $n];"gateway"=[:tostr ([$cfmNet $mv]->"gw")];"distance"=10})
      }
      :set i ($i + 1)
    }
  }
  # Names of the site: its domain including subdomains to its resolver - through the tunnel (pubkey) or without a pubkey
  # with via=wan through the internet router (DR4.3.2)
  :if ([:len $pk] > 0 or [:tostr ($sd->"via")] = "wan") do={
    :local dom [:tostr ($sd->"domain")]
    :local dns [:tostr ($sd->"dns")]
    :if ([:len $dom] > 0 and [:len $dns] > 0) do={
      :local id [$cfmEnsure m="/ip/dns/static" k=("dnssite:" . $sn) n=({"name"=$dom;"type"="FWD"}) p=({"name"=$dom;"type"="FWD";"forward-to"=$dns;"match-subdomain"="yes"})]
      :set ($fwd->([:tostr (900 - [:len $dom])] . $dom)) $id
      :local cut ([:len $own] - [:len $dom] - 1)
      :if ($cut > 0) do={ :if ([:pick $own $cut [:len $own]] = ("." . $dom)) do={ :set below true } }
    }
  }
  :if ([:len $pk] = 0 and [:tostr ($sd->"via")] = "wan") do={
    :local i 0
    :foreach n in=($sd->"nets") do={ :set ($wanNets->[:len $wanNets]) ({$sn;$i;[:tostr $n]}); :set i ($i + 1) }
  }
}
# Own domain below the domain of a site (b.example under example, DR4.3.3): what the own entries do not answer (unknown
# names, AAAA/HTTPS of known ones) would go to the site, which sends it back here - until the query times out. So the own
# domain ends at the own upstream. Not if another entry already forwards it (dns.rsc allow/forward, global.rsc allow
# "*.domain", by hand): that one counts, and RouterOS rejects an identical second one. An entry from dns.rsc that this
# run did not confirm is about to go (GC) - it is taken over
:if ($below and [:len $up] > 0) do={
  :local has false
  :foreach i in=[/ip/dns/static/find where !dynamic and name=$own and type="FWD"] do={
    :local c [:tostr [/ip/dns/static/get $i comment]]
    :if (!($c ~ "^cfm:(dnsown\$|dnsfwd:|dnsallow:)") or [:typeof ($cfmSeen->"/ip/dns/static"->[:pick $c 4 [:len $c]])] != "nothing") do={ :set has true }
  }
  :foreach ln,lst in=($cfmG->"allow") do={ :foreach h in=$lst do={ :if ([:tostr ([$cfmAllowEntry $ln $h]->"w")] = $own) do={ :set has true } } }
  :if (!$has) do={
    :local ft $up
    :if ([:len $dup] > 0) do={
      :set ft "cfm-upstream"
      $cfmEnsure m="/ip/dns/forwarders" k="dnsfw:upstream" n=({"name"="cfm-upstream"}) p=({"name"="cfm-upstream";"dns-servers"=$dup})
    }
    :set ($fwd->([:tostr (900 - [:len $own])] . $own)) [$cfmEnsure m="/ip/dns/static" k="dnsown" n=({"name"=$own;"type"="FWD"}) p=({"name"=$own;"type"="FWD";"forward-to"=$ft;"match-subdomain"="yes"})]
  }
}
# RouterOS takes the first matching entry with match-subdomain, not the longest domain (ROUTEROS-QUIRKS). So these
# entries belong at the end of the list, the longer domain first: own entries for a part of these domains (records with
# sub, forward) stay in front of them, even if a later release adds them. Permissions of the self-service (dnsui:) come
# and go, they do not count
:if ([:len $fwd] > 0 and $cfmDry != true) do={
  :local have [/ip/dns/static/find where !dynamic and match-subdomain and !(comment~"^dnsui:")]
  :local i ([:len $have] - [:len $fwd])
  :local good true
  :foreach dk,id in=$fwd do={ :if ([:tostr ($have->$i)] != [:tostr $id]) do={ :set good false }; :set i ($i + 1) }
  :if (!$good) do={
    :foreach dk,id in=$fwd do={ /ip/dns/static/move $id }
    $cfmLog ({%XST006%})
  }
}
# DNS answers of the VIP to sites through the WAN (DR4.3.2, TODO 128): only with VRRP and a fixed WAN gateway. On the
# backups the rule matches nothing (the VIP is not there), it exists nevertheless so that nothing is missing after a
# failover
:if ([:len $wgV] > 0 and [:len $wgw] > 0 and [:len $wanNets] > 0) do={
  $cfmEnsure m="/routing/table" k="rtab:wan" n=({"name"="cfm-wan"}) p=({"name"="cfm-wan";"fib"=true})
  $cfmEnsure m="/ip/route" k="rtw:wan" p=({"dst-address"="0.0.0.0/0";"gateway"=$wgw;"routing-table"="cfm-wan"})
  :foreach e in=$wanNets do={
    :foreach pr in={"udp";"tcp"} do={
      $cfmEnsure m="/ip/firewall/mangle" k=("mgl:site:" . ($e->0) . ":" . ($e->1) . ":" . $pr) p=({"chain"="output";"action"="mark-routing";"new-routing-mark"="cfm-wan";"passthrough"="no";"protocol"=$pr;"src-port"="53";"dst-address"=($e->2)})
    }
  }
}
# Resolve endpoint names again regularly (DynDNS of the other side): script + scheduler only if there are names;
# otherwise the GC removes both
:if ([:len $names] > 0) do={
  :local lst ""
  :foreach e in=$names do={ :if ([:len $lst] > 0) do={ :set lst ($lst . ";") }; :set lst ($lst . "{\"" . ($e->0) . "\";\"" . ($e->1) . "\"}") }
  :local src {%XST004%}
  :set src ($src . ":local up \"" . $up . "\"\n:foreach e in={" . $lst . "} do={\n  :onerror err in={\n    :local ip\n    :if ([:len \$up] > 0) do={ :set ip [:resolve domain-name=(\$e->1) server=\$up] } else={ :set ip [:resolve domain-name=(\$e->1)] }\n    :local i [/interface/wireguard/peers/find where comment~(\"^cfm:\" . (\$e->0))]\n    :if ([:len \$i] > 0) do={\n      :if ([:tostr [/interface/wireguard/peers/get \$i endpoint-address]] != [:tostr \$ip]) do={ /interface/wireguard/peers/set \$i endpoint-address=\$ip; :log info (\"" . {%XST005%} . "\" . (\$e->1) . \" -> \" . \$ip) }\n    }\n  } do={}\n}\n")
  $cfmEnsure m="/system/script" k="sys:wgsite" n=({"name"="cfm-wgsite"}) p=({"name"="cfm-wgsite";"source"=$src;"policy"="read,write,test"})
  $cfmEnsure m="/system/scheduler" k="sys:wgsite" n=({"name"="cfm-wgsite"}) p=({"name"="cfm-wgsite";"interval"="2m";"start-time"="startup";"on-event"="/system/script/run cfm-wgsite";"policy"="read,write,test"})
}
