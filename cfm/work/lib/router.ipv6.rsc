# ============================================================
# cfm lib/router.ipv6.rsc – feature module of the role router (DG4.6): basic IPv6 (TODO 13, DR5.1)
# router.rsc only loads it with $cfmFeat if a VLAN has "ipv6"; without it the GC removes addresses, RA, DHCPv6 client,
# route and the firewall block fw6r.
#  Prefix: global.rsc ipv6.prefix (fixed, e.g. "2001:db8:5::/48") or by DHCPv6-PD from the upstream (host file
#          wan.dhcp6="yes", e.g. Fritz!Box "assign prefixes to other IPv6 routers"; pool cfm-pd6, one /64 per VLAN
#          in the order in which RouterOS assigns them). A fixed prefix takes precedence.
#  ULA:    global.rsc ipv6.ula (a /48 from fd00::/8, choose it randomly once) - stable internal addresses; the router
#          announces its ULA per VLAN as the DNS server (RDNSS).
#  per VLAN: vlans.rsc "ipv6"="yes" (subnet ID = VID, read as hex digits: VLAN 20 -> :20::/64) or
#          "ipv6"="<1-4 hex digits>" (subnet ID of your own). Router address ::1, clients by SLAAC.
#  Firewall (block fw6r, before fw6 of the role base): input DNS/NTP from the zones, DHCPv6 answers on the WAN,
#          mgmtAccess zones; forward like the IPv4 policy as far as it works without IPv4 addresses (zones, "*",
#          "wan"), allow lists and mtupdate through IPv6 address lists of their own (RouterOS resolves host names by
#          AAAA, the FWD entry from router.rsc fills "*.domain"; IPv4 addresses are dropped). No NAT.
#  VRRP:   only the router with routerId 1 does IPv6 (without failover; the others get nothing), $cfmCheck warns.
# ============================================================
:global cfmG; :global cfmVlans; :global cfmHost; :global cfmCtx
:global cfmEnsure; :global cfmBlock; :global cfmLog; :global cfmTarget; :global cfmAllowEntry

# "<prefix>/<length>" + subnet ID (hex digits) -> "<address>::1/64"
:local adr6 do={
  :local s [:find $1 "/"]
  :return ([:tostr ([:toip6 [:pick $1 0 $s]] | [:toip6 ("0:0:0:" . $2 . "::1")])] . "/64")
}

:local rid [:tostr ($cfmHost->"routerId")]
:if ([:len $rid] > 0 and [:tonum $rid] != 1) do={
  $cfmLog ({%XIP001 rid=$rid%})
} else={
  :local zones ($cfmCtx->"zones")
  :local pfx [:tostr ($cfmG->"ipv6"->"prefix")]
  :local ula [:tostr ($cfmG->"ipv6"->"ula")]
  :local wan ($cfmHost->"wan")
  :local pd false
  :if ([:typeof $wan] = "array") do={
    :if ([:tostr ($wan->"dhcp6")] = "yes") do={
      :set pd true
      $cfmEnsure m="/ipv6/dhcp-client" k="dc6:wan" n=({"interface"=($wan->"if")}) p=({"interface"=($wan->"if");"request"="prefix";"pool-name"="cfm-pd6";"pool-prefix-length"=64;"add-default-route"="yes";"use-peer-dns"="no"})
    }
    :if ([:len [:tostr ($wan->"gw6")]] > 0) do={
      $cfmEnsure m="/ipv6/route" k="rt6:wan" p=({"dst-address"="2000::/3";"gateway"=($wan->"gw6")})
    }
  }
  :foreach vid,v in=$cfmVlans do={
    :local i6 [:tostr ($v->"ipv6")]
    :if ([:len $i6] > 0 and $i6 != "no" and [:tostr ($v->"l3")] != "no") do={
      :local sid $i6
      :if ($i6 = "yes") do={ :set sid $vid }
      :local ifn ("vlan" . $vid)
      :local dns ""
      :if ([:len $ula] > 0) do={
        :local a [$adr6 $ula $sid]
        $cfmEnsure m="/ipv6/address" k=("ula6:" . $vid) n=({"interface"=$ifn;"address"=$a}) p=({"address"=$a;"interface"=$ifn;"advertise"="yes"})
        :set dns [:pick $a 0 [:find $a "/"]]
      }
      :if ([:len $pfx] > 0) do={
        :local a [$adr6 $pfx $sid]
        $cfmEnsure m="/ipv6/address" k=("ip6:" . $vid) n=({"interface"=$ifn;"address"=$a}) p=({"address"=$a;"interface"=$ifn;"advertise"="yes"})
        :if ([:len $dns] = 0) do={ :set dns [:pick $a 0 [:find $a "/"]] }
      } else={
        :if ($pd) do={
          # Address from the pool: RouterOS inserts the prefix, afterwards it returns address differently - only set it
          # on creation
          $cfmEnsure m="/ipv6/address" k=("pd6:" . $vid) n=({"interface"=$ifn;"from-pool"="cfm-pd6"}) p=({"interface"=$ifn;"from-pool"="cfm-pd6";"advertise"="yes"}) a=({"address"="::1/64"})
        }
      }
      # Router advertisement per VLAN; DNS server = its own ULA (otherwise the fixed GUA). With only PD and no ULA no
      # announcement: the address from the pool may change, clients then ask the DNS server over IPv4. /ipv6/nd has no
      # comment (7.25): the key is the interface (cfmByName in lib.rsc)
      :local nd ({"interface"=$ifn;"advertise-dns"="no"})
      :if ([:len $dns] > 0) do={ :set nd ({"interface"=$ifn;"advertise-dns"="yes";"dns"=$dns}) }
      $cfmEnsure m="/ipv6/nd" k=$ifn p=$nd
    }
  }

  # --- IPv6 address lists: allow lists (DR2.4, DP3.1, DR2.8) and mtupdate. In the IPv6 list RouterOS resolves host
  # names by AAAA, the FWD entry from router.rsc fills entries "*.domain" (same list name), IPv4 addresses/networks are
  # dropped. al6 = lists with at least one entry usable for IPv6
  :local al6 ({})
  :foreach ln,lst in=($cfmG->"allow") do={
    :set ($al6->$ln) ({})
    :foreach h in=$lst do={
      :local ae [$cfmAllowEntry $ln $h]
      :local hh [:tostr ($ae->"h")]
      :if (!($hh ~ "^[0-9./]+\$")) do={
        :if ([:len ($ae->"w")] = 0) do={
          $cfmEnsure m="/ipv6/firewall/address-list" k=("al6:allow:" . $ln . ":" . $h) p=({"list"=($ae->"l");"address"=$hh})
        }
        :set ($al6->$ln->($ae->"l")) ({"p"=($ae->"p");"d"=($ae->"d")})
      }
    }
  }
  :foreach h in=($cfmG->"onboard"->"mtHosts") do={
    $cfmEnsure m="/ipv6/firewall/address-list" k=("al6:mt:" . $h) p=({"list"="cfm-mtupdate";"address"=$h})
  }

  # "wan" means the internet, not the network at the WAN interface (DR5.3, like cfm-private with IPv4): if the internet
  # router is in a VLAN of the LAN, a zone with policy "wan" (guests) would otherwise reach the clients there over IPv6.
  # The router does not reliably know the prefix assigned by DHCPv6-PD during the apply (admin guide 10.6)
  :foreach n in=({"fc00::/7";"fe80::/10";$pfx}) do={
    :if ([:len $n] > 0) do={ $cfmEnsure m="/ipv6/firewall/address-list" k=("al6:priv:" . $n) p=({"list"="cfm-private6";"address"=$n}) }
  }

  # --- IPv6 firewall (block fw6r, before fw6 of the role base) ---
  :local r ({})
  :if ($pd) do={
    :set ($r->[:len $r]) ({"chain"="input";"action"="accept";"in-interface-list"="WAN";"protocol"="udp";"dst-port"="546";"src-address"="fe80::/10"})
  }
  :foreach z in=[:toarray ($cfmG->"mgmtAccess")] do={
    :if (($zones->$z) = 1) do={ :set ($r->[:len $r]) ({"chain"="input";"action"="accept";"in-interface-list"=("Z-" . $z)}) }
  }
  :set ($r->[:len $r]) ({"chain"="input";"action"="accept";"in-interface-list"="!WAN";"protocol"="udp";"dst-port"="53,123"})
  :set ($r->[:len $r]) ({"chain"="input";"action"="accept";"in-interface-list"="!WAN";"protocol"="tcp";"dst-port"="53"})
  :set ($r->[:len $r]) ({"chain"="forward";"action"="accept";"connection-state"="established,related,untracked"})
  :set ($r->[:len $r]) ({"chain"="forward";"action"="drop";"connection-state"="invalid"})
  :set ($r->[:len $r]) ({"chain"="forward";"action"="accept";"protocol"="icmpv6"})
  :foreach from,to in=($cfmG->"policy") do={
    :if (($zones->$from) = 1) do={
      :foreach t0 in=[:toarray $to] do={
        :local t ([$cfmTarget $t0]->"t")
        :if ($t = "*") do={ :set ($r->[:len $r]) ({"chain"="forward";"action"="accept";"in-interface-list"=("Z-" . $from)}) }
        :if ($t = "wan") do={ :set ($r->[:len $r]) ({"chain"="forward";"action"="accept";"in-interface-list"=("Z-" . $from);"out-interface-list"="WAN";"dst-address-list"="!cfm-private6"}) }
        :if ($t = "mtupdate") do={ :set ($r->[:len $r]) ({"chain"="forward";"action"="accept";"in-interface-list"=("Z-" . $from);"out-interface-list"="WAN";"dst-address-list"="cfm-mtupdate"}) }
        :if ([:pick $t 0 6] = "allow:") do={
          :foreach gl,gp in=($al6->[:pick $t 6 [:len $t]]) do={
            :local fr ({"chain"="forward";"action"="accept";"in-interface-list"=("Z-" . $from);"dst-address-list"=$gl})
            :if ([:len ($gp->"p")] > 0) do={ :set ($fr->"protocol") ($gp->"p"); :set ($fr->"dst-port") ($gp->"d") }
            :set ($r->[:len $r]) $fr
          }
        }
        :if (($zones->$t) = 1) do={ :set ($r->[:len $r]) ({"chain"="forward";"action"="accept";"in-interface-list"=("Z-" . $from);"out-interface-list"=("Z-" . $t)}) }
      }
    }
  }
  :set ($r->[:len $r]) ({"chain"="forward";"action"="jump";"jump-target"="local-forward"})
  :set ($r->[:len $r]) ({"chain"="forward";"action"="log";"log-prefix"="cfm-drop6f";"limit"="10/1m,5:packet"})
  :set ($r->[:len $r]) ({"chain"="forward";"action"="drop"})
  $cfmBlock m="/ipv6/firewall/filter" k="fw6r" l=$r
}
