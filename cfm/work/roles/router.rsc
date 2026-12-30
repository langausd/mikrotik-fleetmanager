# ============================================================
# Role router – inter-VLAN routing, DHCP, zone firewall, NAT, VRRP
#  NAT only where the policy marks it (DR2.3): "*wan" = masquerade, "wan@a.b.c.d" = src-nat to this address (with VRRP
#  on vrrp<VID> of the WAN VLAN, moves with the master).
#  Allow lists (DR2.4): policy target "allow:<list>" from global.rsc "allow"; entries "*.domain" fill the address list
#  through the router DNS (DR2.8); permissions per client from leases.rsc "allow" (DR2.9).
#  IPv6 (DR5.1): vlans.rsc "ipv6", global.rsc ipv6 (prefix, ula), host file wan.dhcp6/gw6 -> lib/router.ipv6.rsc.
#  Site coupling (DR4.3): wireguard.rsc "sites" -> feature module lib/router.site.rsc, one zone per site; DynDNS
#  (DR4.4): wireguard.rsc "self"."ddns" -> script cfm-ddns (body lib/router.ddns.rsc).
#  Host file parameters:
#   routerId=1..4   VRRP active: real IP .250+id, VIP .gw, prio 210-10*id
#                   (leave it out = single router, gets .gw directly)
#   wan={"if"="vlan20";"gw"="192.168.20.1";"dns"="192.168.20.1"}
#     or {"if"="ether1";"dhcp"="yes"}  [optional "addr"="x.x.x.x/nn", "ntp"=server (text or list)]
#     IPv6 (DR5.1): "dhcp6"="yes" = prefix by DHCPv6-PD from the upstream, "gw6"="<IPv6 gateway>" = route 2000::/3
# ============================================================
:global cfmG; :global cfmVlans; :global cfmHost; :global cfmMf; :global cfmWg; :global cfmLeases; :global cfmMacUp
:global cfmEnsure; :global cfmSet; :global cfmBlock; :global cfmNet; :global cfmLog; :global cfmWarn
:global cfmIds; :global cfmRun; :global cfmTarget; :global cfmDry; :global cfmVlanKey
:global cfmDns; :global cfmKib; :global cfmFeat; :global cfmCtx; :global cfmBkSsh; :global cfmBody

:local vr ([:len [:tostr ($cfmHost->"routerId")]] > 0)
:local rid [:tonum ($cfmHost->"routerId")]
:local mv [:tostr ($cfmG->"mgmtVlan")]
# WireGuard with VRRP (DR4.2): wg-admin only runs on the master of the WAN VLAN (endpoint = its VIP), all routers with
# the same key from the vault; the backups route the WG network through the management VIP to the master
:local wgOn ([:typeof $cfmWg] = "array" and [:len ($cfmWg->"peers")] > 0)
:local siteOn ([:typeof $cfmWg] = "array" and [:len ($cfmWg->"sites")] > 0)
:local wgV ""
:if ($vr and ($wgOn or $siteOn)) do={
  :local wi [:tostr ($cfmHost->"wan"->"if")]
  :if ($wi ~ "^vlan[0-9]+\$") do={
    :local wv [:pick $wi 4 [:len $wi]]
    :if ([:typeof ($cfmVlans->$wv)] = "array" and $wv != $mv) do={ :set wgV $wv }
  }
}

# --- Switch chip (DR1.2): routing in the CPU. With l3-hw-offloading the switch chip (CRS3xx/5xx) routes past the zone
# firewall, and according to MikroTik VRRP only works with l3-hw-offloading=no. Devices without a switch menu (CHR) or
# without the property stay untouched. It stays off after removing the role (switch it on again by hand). ---
:local sws ({})
:onerror e in={ :set sws [$cfmIds "/interface/ethernet/switch" N=({})] } do={ :set sws ({}) }
:foreach sw in=$sws do={
  :local sc [$cfmRun "/interface/ethernet/switch/get" I=$sw]
  :if ([:typeof ($sc->"l3-hw-offloading")] != "nothing") do={
    $cfmSet m="/interface/ethernet/switch" n=({"name"=($sc->"name")}) p=({"l3-hw-offloading"="no"})
  }
}

# --- Zones (interface lists) ---
:local zones ({})
:foreach vid,v in=$cfmVlans do={
  :if ([:tostr ($v->"l3")] != "no" and [:len [:tostr ($v->"zone")]] > 0) do={ :set ($zones->($v->"zone")) 1 }
}
# Site coupling (DR4.3): per remote site a zone with its name (interface wg-site-<name>)
:if ($siteOn) do={ :foreach sn,sd in=($cfmWg->"sites") do={ :set ($zones->$sn) 1 } }
:foreach z,x in=$zones do={ $cfmEnsure m="/interface/list" k=("il:Z-" . $z) n=({"name"=("Z-" . $z)}) p=({"name"=("Z-" . $z)}) }
$cfmEnsure m="/interface/list" k="il:WAN" n=({"name"="WAN"}) p=({"name"="WAN"})

# --- per VLAN: interface, addresses, VRRP, DHCP ---
:local dnsN ({})
# existing cfm leases by "<server>|<address>" -> {ID;MAC;comment}, read once: with about 100 leases a find per lease
# cost half of the role (DG4.8)
:local leA ({})
:local leK ({})
:foreach o in=[/ip/dhcp-server/lease/print as-value where comment~"^cfm:lease:"] do={
  :local sa ([:tostr ($o->"server")] . "|" . [:tostr ($o->"address")])
  :set ($leA->$sa) ({($o->".id");[:tostr ($o->"mac-address")];[:tostr ($o->"comment")]})
  :set ($leK->[:tostr ($o->"comment")]) $sa
}
:global cfmIdx
# VLANs whose services follow the VRRP master ("20";"30"), for cfm-vrrp below
:local vrS ""
:foreach vid,v in=$cfmVlans do={
  :if ([:tostr ($v->"l3")] != "no") do={
    :local ifn ("vlan" . $vid)
    $cfmEnsure m="/interface/vlan" k=("vlan:" . $vid) n=[$cfmVlanKey $vid] p=({"name"=$ifn;"interface"="bridge";"vlan-id"=[:tonum $vid]}) x=($v->"name")
    :local z [:tostr ($v->"zone")]
    :if ([:len $z] > 0) do={
      $cfmEnsure m="/interface/list/member" k=("ilm:" . $vid) n=({"list"=("Z-" . $z);"interface"=$ifn}) p=({"list"=("Z-" . $z);"interface"=$ifn})
    }
    :local nn [$cfmNet $vid]
    :if ([:len ($nn->"net")] > 0) do={
      :local gw ($nn->"gw")
      :local gwIf $ifn
      :if ($vr) do={
        :if ($vid != $mv) do={
          # natural key with the address: on a router that is also the primary manager, the onboarding VLAN already has
          # the address of the manager (role manager) - it must not be taken over (otherwise both roles set it back and
          # forth with every apply, tested in the lab 2026-10-01). If it is the same address (host part of the
          # management IP = 250+routerId), the role manager leaves out its own
          :local ra ([:tostr (($nn->"addr") + 250 + $rid)] . "/" . ($nn->"pfx"))
          $cfmEnsure m="/ip/address" k=("ip:" . $vid) n=({"interface"=$ifn;"address"=$ra}) p=({"address"=$ra;"interface"=$ifn})
        }
        :local vrid [:tonum $vid]
        :if ($vrid > 255) do={ :set vrid [:tonum ($v->"vrid")] }
        :local om ""; :local ob ""
        # DHCP follows the master - not in the onboarding VLAN: there the primary manager hands out addresses (role
        # manager), its server must not go on and off with the VRRP state
        :if ([:len [:tostr ($v->"dhcp")]] > 0 and [:tostr ($v->"dhcp")] != "no" and [:tostr ($v->"onboard")] != "yes") do={
          :set om ("/ip/dhcp-server/enable [find name=dhcp" . $vid . "]")
          :set ob ("/ip/dhcp-server/disable [find name=dhcp" . $vid . "]")
        }
        :if ($vid = $wgV) do={
          :if ([:len $om] > 0) do={ :set om ($om . "; "); :set ob ($ob . "; ") }
          # wg-admin (DR4.2) and the site tunnels wg-site-* (DR4.3) follow the master of the WAN VLAN; the routes of the
          # site coupling switch by distance by themselves (tunnel off -> route through the management VIP)
          :set om ($om . "/interface/wireguard/enable [find name=wg-admin]; /ip/route/disable [find comment=\"cfm:rt:wg\"]; /interface/wireguard/enable [find name~\"^wg-site-\"]")
          :set ob ($ob . "/interface/wireguard/disable [find name=wg-admin]; /ip/route/enable [find comment=\"cfm:rt:wg\"]; /interface/wireguard/disable [find name~\"^wg-site-\"]")
        }
        :if ([:len $om] > 0) do={ :set vrS ($vrS . ";\"" . $vid . "\"") }
        # Only after 5 s and only if it is still master then: a starting backup does not hear the master at first and is
        # master itself for about 2 s (found at a site, DR1.5); on-backup at once
        :if ([:len $om] > 0) do={ :set om (":delay 5s; :if ([/interface/vrrp/get [find name=vrrp" . $vid . "] running]) do={ " . $om . " }") }
        # on-backup at once and once more after 7 s if it is not master then (TODO 110, DR1.5.1): with an excursion of
        # less than 1 s, on-master with its waiting time ran after on-backup and still found running true - DHCP and
        # WireGuard stayed on on the backup. 7 s is after the waiting time of on-master
        :if ([:len $ob] > 0) do={ :set ob ($ob . "; :delay 7s; :if (![/interface/vrrp/get [find name=vrrp" . $vid . "] running]) do={ " . $ob . " }") }
        $cfmEnsure m="/interface/vrrp" k=("vrrp:" . $vid) n=({"name"=("vrrp" . $vid)}) p=({"name"=("vrrp" . $vid);"interface"=$ifn;"vrid"=$vrid;"priority"=(210 - 10 * $rid);"interval"="400ms";"version"=3;"on-master"=$om;"on-backup"=$ob})
        # Traffic to the VIP (virtual MAC) comes in through vrrp<VID>, not vlan<VID>: so the VRRP interface belongs to
        # the same zone, otherwise no in-interface-list rule matches and the routed traffic falls to the drop at the end
        # (lab test of the router move, 2026-10-01)
        :if ([:len $z] > 0) do={
          $cfmEnsure m="/interface/list/member" k=("ilm:vrrp" . $vid) n=({"list"=("Z-" . $z);"interface"=("vrrp" . $vid)}) p=({"list"=("Z-" . $z);"interface"=("vrrp" . $vid)})
        }
        :set gwIf ("vrrp" . $vid)
        $cfmEnsure m="/ip/address" k=("vip:" . $vid) n=({"interface"=$gwIf}) p=({"address"=([:tostr $gw] . "/32");"interface"=$gwIf})
      } else={
        :if ($vid != $mv or [:tostr $gw] != ($cfmMf->"ip")) do={
          $cfmEnsure m="/ip/address" k=("ip:" . $vid) n=({"interface"=$ifn;"address"=([:tostr $gw] . "/" . ($nn->"pfx"))}) p=({"address"=([:tostr $gw] . "/" . ($nn->"pfx"));"interface"=$ifn})
        }
      }
      # DHCP (only if dhcp="a-b"); with VRRP it only runs on the master
      :local dh [:tostr ($v->"dhcp")]
      :if ([:len $dh] > 0 and $dh != "no" and [:tostr ($v->"onboard")] != "yes") do={
        :local s [:find $dh "-"]
        :local ra (($nn->"addr") + [:tonum [:pick $dh 0 $s]])
        :local rb (($nn->"addr") + [:tonum [:pick $dh ($s + 1) [:len $dh]]])
        $cfmEnsure m="/ip/pool" k=("pool:" . $vid) n=({"name"=("pool" . $vid)}) p=({"name"=("pool" . $vid);"ranges"=([:tostr $ra] . "-" . [:tostr $rb])})
        :local lt [:tostr ($v->"lease")]
        :if ([:len $lt] = 0) do={ :set lt "30m" }
        $cfmEnsure m="/ip/dhcp-server" k=("dhcp:" . $vid) n=({"name"=("dhcp" . $vid)}) p=({"name"=("dhcp" . $vid);"interface"=$ifn;"address-pool"=("pool" . $vid);"lease-time"=$lt}) a=({"disabled"="yes"})
        :local on "yes"
        # The VRRP interface is missing in the dry run as long as it has not been created: then not master
        :if ($vr) do={
          :local vi [/interface/vrrp/find where name=("vrrp" . $vid)]
          :set on "no"
          :if ([:len $vi] > 0) do={ :if ([:tostr [/interface/vrrp/get [:pick $vi 0] running]] = "true") do={ :set on "yes" } }
        }
        :local dis "yes"
        :if ($on = "yes") do={ :set dis "no" }
        $cfmSet m="/ip/dhcp-server" n=({"name"=("dhcp" . $vid)}) p=({"disabled"=$dis})
        :local dns [:tostr ($v->"dns")]
        :if ([:len $dns] = 0) do={ :set dns [:tostr $gw] }
        # dhcpGw (DN1.2): clients get another gateway, e.g. the internet router in the same network
        :local dg [:tostr $gw]
        :if ([:len [:tostr ($v->"dhcpGw")]] > 0) do={ :set dg [:tostr (($nn->"addr") + [:tonum ($v->"dhcpGw")])] }
        $cfmEnsure m="/ip/dhcp-server/network" k=("dn:" . $vid) n=({"address"=($nn->"net")}) p=({"address"=($nn->"net");"gateway"=$dg;"dns-server"=$dns;"domain"=($cfmG->"domain")})
        # static leases from leases.rsc (DN1.1); the name is comment and DNS name
        :if ([:typeof $cfmLeases] = "array") do={
          :foreach ln,ld in=($cfmLeases->$vid) do={
            :local la [:tostr (($nn->"addr") + [:tonum ($ld->"ip")])]
            :local lm [$cfmMacUp ($ld->"mac")]
            # Address given to another MAC (hardware 2026-12-07: old lease .114 -> new .114 with another MAC): the old
            # cfm lease still occupies the address, creating the new one failed ("already have static lease with this IP
            # address") and the apply rolled back. Remove it first; if it is still in leases.rsc itself, its own entry
            # creates it again with the new values. $cfmEnsure takes over the same MAC (only renamed).
            :local lt ("cfm:lease:" . $vid . ":" . $ln)
            :local lo ($leA->("dhcp" . $vid . "|" . $la))
            :if ([:typeof $lo] = "array") do={
              :local oc ($lo->2)
              :if (($lo->1) != $lm and $oc != $lt) do={
                # take it out of the index, otherwise its own entry or the cleanup at the end looks for the removed ID
                :if ($cfmDry != true) do={ /ip/dhcp-server/lease/remove ($lo->0); :set ($cfmIdx->"/ip/dhcp-server/lease"->[:pick $oc 4 [:len $oc]]) }
                $cfmLog ({%RTR006 oc=[:pick $oc 4 [:len $oc]] ln=$ln la=$la%})
              }
            }
            $cfmEnsure m="/ip/dhcp-server/lease" k=("lease:" . $vid . ":" . $ln) n=({"mac-address"=$lm;"server"=("dhcp" . $vid)}) p=({"address"=$la;"mac-address"=$lm;"server"=("dhcp" . $vid)})
            # moved: its old address is free now. Otherwise the next entry with that address would remove this lease
            # (two leases swap addresses, second site 2026-12-25)
            :local sa ($leK->$lt)
            :if ([:typeof $sa] = "str" and $sa != ("dhcp" . $vid . "|" . $la)) do={ :set ($leA->$sa) }
            :set ($dnsN->$ln) $la
          }
        }
      }
    }
  }
}

# --- VRRP: compare state and services once a minute (TODO 135, DR1.5.2). On an overloaded router RouterOS still returned
# running=true to on-master after 5 s and to on-backup after 7 s although it was a backup again within the same second: DHCP and
# WireGuard stayed on on two routers until the next change. If they do not match the state, and still do not 8 s later (longer
# than both waiting times, so a normal change does not count), cfm-vrrp runs on-master or on-backup of the interface again. In the
# normal case it only reads; without VRRP the GC removes both ---
:if ([:len $vrS] > 0) do={
  :local src (":local chk do={ :local r ({}); :foreach v in={" . [:pick $vrS 1 [:len $vrS]] . "} do={ :foreach i in=[/interface/vrrp/find where name=(\"vrrp\" . \$v) and !disabled] do={\n")
  :set src ($src . "  :local on [/interface/vrrp/get \$i running]; :local n [:len [/ip/dhcp-server/find where name=(\"dhcp\" . \$v) and disabled=\$on]]\n")
  :set src ($src . "  :if (\$v = \"" . $wgV . "\") do={ :set n (\$n + [:len [/interface/wireguard/find where (name=\"wg-admin\" or name~\"^wg-site-\") and disabled=\$on]]) }\n")
  :set src ($src . "  :if (\$n > 0) do={ :set (\$r->(\"vrrp\" . \$v)) \$on } } }; :return \$r }\n")
  :set src ($src . ":local a [\$chk]\n:if ([:len \$a] > 0) do={ :delay 8s; :foreach n,on in=[\$chk] do={ :if ((\$a->\$n) = \$on) do={\n")
  :set src ($src . "  :local s \"on-backup\"; :local c [/interface/vrrp/get [find name=\$n] on-backup]\n  :if (\$on) do={ :set s \"on-master\"; :set c [/interface/vrrp/get [find name=\$n] on-master] }\n")
  :set src ($src . "  :log warning (\"" . {%RTR007%} . "\" . \$n . \" \" . \$s); :execute \$c } } }\n")
  $cfmEnsure m="/system/script" k="sys:vrrp" n=({"name"="cfm-vrrp"}) p=({"name"="cfm-vrrp";"source"=$src;"policy"="read,write,test"})
  $cfmEnsure m="/system/scheduler" k="sys:vrrp" n=({"name"="cfm-vrrp"}) p=({"name"="cfm-vrrp";"interval"="1m";"start-time"="startup";"on-event"="/system/script/run cfm-vrrp";"policy"="read,write,test"})
}

# --- Bandwidth limit per VLAN (DR2.7): feature module lib/router.limit.rsc (DG4.6), only if a VLAN has limit or
# limitClient. It returns the networks with a limit, the firewall block excludes them from the fasttrack ---
:local limNets ({})
:local limF false
:foreach vid,v in=$cfmVlans do={ :if ([:len [:tostr ($v->"limit")]] > 0 or [:len [:tostr ($v->"limitClient")]] > 0) do={ :set limF true } }
:if ($limF) do={
  :set cfmCtx ({"limNets"=({})}); $cfmFeat "router.limit"
  :set limNets ($cfmCtx->"limNets")
}

# --- WAN / Uplink ---
:local wan ($cfmHost->"wan")
:local wdns ""
:local wanNet ""
:local asym ""
:local asymZ ""
:if ([:typeof $wan] = "array") do={
  $cfmEnsure m="/interface/list/member" k="ilm:wan" n=({"list"="WAN";"interface"=($wan->"if")}) p=({"list"="WAN";"interface"=($wan->"if")})
  # WAN in a cfm VLAN (internet router in the LAN): remember its network (firewall, DR3.1); with VRRP the VRRP interface
  # counts as WAN as well
  :local wif [:tostr ($wan->"if")]
  :if ($wif ~ "^vlan[0-9]+\$") do={
    :local wvid [:pick $wif 4 [:len $wif]]
    :if ([:typeof ($cfmVlans->$wvid)] = "array" and [:tostr ($cfmVlans->$wvid->"l3")] != "no") do={
      :set wanNet [:tostr ([$cfmNet $wvid]->"net")]
      :set asym ($cfmVlans->$wvid->"asymRouting")
      :set asymZ [:tostr ($cfmVlans->$wvid->"zone")]
      :if ($vr) do={
        $cfmEnsure m="/interface/list/member" k="ilm:wan-vrrp" n=({"list"="WAN";"interface"=("vrrp" . $wvid)}) p=({"list"="WAN";"interface"=("vrrp" . $wvid)})
      }
    }
  }
  :if ([:len [:tostr ($wan->"addr")]] > 0) do={
    $cfmEnsure m="/ip/address" k="ip:wan" p=({"address"=($wan->"addr");"interface"=($wan->"if")})
  }
  :if ([:tostr ($wan->"dhcp")] = "yes") do={
    $cfmEnsure m="/ip/dhcp-client" k="dc:wan" n=({"interface"=($wan->"if")}) p=({"interface"=($wan->"if");"add-default-route"="yes";"use-peer-dns"="yes";"use-peer-ntp"="yes"})
  } else={
    $cfmEnsure m="/ip/route" k="rt:wan" p=({"dst-address"="0.0.0.0/0";"gateway"=($wan->"gw")})
  }
  :set wdns [:tostr ($wan->"dns")]
}
# --- DNS of the routers (DN3.1, dns.rsc optional): upstreams and cache. Without dns.rsc the routers ask wan.dns as
# before ---
:local dp ({"allow-remote-requests"="yes";"servers"=$wdns})
:local dup $wdns
:if ([:len ($cfmDns->"servers")] > 0) do={ :set dup ($cfmDns->"servers"); :set ($dp->"servers") $dup }
:if ([:len [:tostr ($cfmDns->"cache")]] > 0) do={ :set ($dp->"cache-size") [:tostr [$cfmKib ($cfmDns->"cache")]] }
$cfmSet m="/ip/dns" p=$dp
# Permissions by domain (DR2.8, global.rsc allow "*.domain"): FWD entries to the forwarder cfm-upstream (otherwise to
# the dynamic servers of the WAN DHCP); the answers go to the address list for their TTL plus address-list-extra-time
:global cfmAllowEntry
:local wild false
:foreach ln,lst in=($cfmG->"allow") do={ :foreach h in=$lst do={ :if ([:len ([$cfmAllowEntry $ln $h]->"w")] > 0) do={ :set wild true } } }
:local fwdTo ""
:if ($wild) do={
  :if ([:len $dup] > 0) do={ :set fwdTo "cfm-upstream" } else={
    :onerror e in={ :set fwdTo [:tostr [/ip/dns/get dynamic-servers]] } do={}
    :if ([:len $fwdTo] = 0) do={ $cfmWarn {%RTR001%} }
  }
  # Devices with a DNS cache of their own keep addresses longer than the TTL: keep entries 30 min beyond the TTL
  :if ([:typeof ([/ip/dns/get]->"address-list-extra-time")] != "nothing") do={ $cfmSet m="/ip/dns" p=({"address-list-extra-time"=[:totime "30m"]}) }
}
# Forwarder cfm-upstream with all upstreams for exceptions (allow), domain permissions (DR2.8) and the self-service
# (DN3.2); it stays while permissions of the self-service (dnsui:) point to it - even without dns.rsc
:if (([:len ($cfmDns->"allow")] > 0 or [:len ($cfmDns->"self"->"zones")] > 0 or $wild or [:len [/ip/dns/static/find where comment~"^dnsui:"]] > 0) and [:len $dup] > 0) do={
  $cfmEnsure m="/ip/dns/forwarders" k="dnsfw:upstream" n=({"name"="cfm-upstream"}) p=({"name"="cfm-upstream";"dns-servers"=$dup})
}
# Ad lists, exceptions, forwarding, query log and self-service (DN3.1, DN3.2): feature module lib/router.dns.rsc
# (DG4.6), only with dns.rsc. Without it the role itself removes what the GC does not know - so the module does not have
# to be on the manager for that (tools/upload-seed.sh only uploads it for sites with dns.rsc): log rules (without
# comment) of the action cfmdns and dns,!packet to cfmremote while the action still exists (otherwise they would stay
# invalid, and find action= would match the default rules), plus temporary permissions (would never expire otherwise)
# and the password for passing them on to the other routers (/ppp/secret cfm:dnsui)
:if ([:len $cfmDns] > 0) do={ :set cfmCtx ({"dup"=$dup}); $cfmFeat "router.dns" } else={
  :if ($cfmDry != true) do={
    :if ([:len [/system/logging/action/find where name="cfmdns"]] > 0) do={ /system/logging/remove [find where action="cfmdns"] }
    :if ([:len [/system/logging/action/find where name="cfmremote"]] > 0) do={
      :foreach i in=[/system/logging/find where action="cfmremote"] do={ :if ([:tostr [/system/logging/get $i topics]] = "dns;!packet") do={ /system/logging/remove $i } }
    }
    /ip/dns/static/remove [find where comment~"^dnsui:tmp:"]
    # Password for passing on (DN3.2.1, secret push) - not a cfm: object, the GC does not know it
    /ppp/secret/remove [find where name="cfm:dnsui"]
  }
}
# DNS names (DN1.1): static leases and all adopted devices (management address, list in the manifest) as
# <name>.<domain>; for the same name the lease counts ($cfmCheck reports that as an error)
:local dom [:tostr ($cfmG->"domain")]
:if ([:len $dom] > 0) do={
  :if ([:typeof ($cfmMf->"dns")] = "array") do={
    :foreach hn,hip in=($cfmMf->"dns") do={ :if ([:typeof ($dnsN->$hn)] = "nothing") do={ :set ($dnsN->$hn) $hip } }
  }
  :foreach hn,hip in=$dnsN do={
    $cfmEnsure m="/ip/dns/static" k=("dns:" . $hn) h=$hn n=({"name"=($hn . "." . $dom)}) p=({"name"=($hn . "." . $dom);"address"=[:tostr $hip]})
  }
}
# Time of the routers themselves (TODO 59): wan.ntp (text or list), otherwise the DNS server from wan (usually the
# internet router), otherwise pool.ntp.org. With wan.dhcp the NTP server of the DHCP answer is added (use-peer-ntp, as a
# dynamic entry - get servers only returns the static ones, lab 7.24.5)
:local ntpSrv $wdns
:if ([:typeof $wan] = "array") do={
  :local wn ($wan->"ntp")
  :if ([:len $wn] > 0) do={ :set ntpSrv $wn }
}
:if ([:len $ntpSrv] = 0) do={ :set ntpSrv "0.pool.ntp.org,1.pool.ntp.org" }
$cfmSet m="/system/ntp/client" p=({"enabled"="yes";"servers"=$ntpSrv})
$cfmSet m="/system/ntp/server" p=({"enabled"="yes"})

# --- WireGuard remote access (DR4.1, DR4.2): feature module lib/router.wg.rsc (DG4.6), only with peers in
# wireguard.rsc. Interface wg-admin counts as zone mgmt; firewall and NAT below know it through wgIf ---
:local wgIf ""
:if ($wgOn) do={
  :set wgIf "wg-admin"
  :set cfmCtx ({"wgV"=$wgV;"mv"=$mv}); $cfmFeat "router.wg"
}
# --- Site coupling (DR4.3): feature module lib/router.site.rsc, only with sites in wireguard.rsc. Per site an interface
# wg-site-<name> in the zone Z-<name>, routes to its networks (with VRRP falling back through the management VIP), DNS
# forwarding of its domain; first upstream for resolving the endpoint names; WAN gateway for the DNS answers of the VIP
# to sites through the WAN (DR4.3.2, TODO 128) ---
:local up1 ""
:if ([:len $dup] > 0) do={ :set up1 [:tostr [:pick [:toarray $dup] 0]] } else={ :onerror e in={ :set up1 [:tostr [:pick [:toarray [/ip/dns/get dynamic-servers]] 0]] } do={} }
:if ($siteOn) do={
  :set cfmCtx ({"wgV"=$wgV;"mv"=$mv;"up"=$up1;"dup"=$dup;"wgw"=[:tostr ($cfmHost->"wan"->"gw")]}); $cfmFeat "router.site"
}
# --- DynDNS (DR4.4, wireguard.rsc self.ddns): type "cloud" = MikroTik cloud name per device (<SN>.sn.mynetname.net);
# type "dyndns2" = script cfm-ddns (body lib/router.ddns.rsc) reports the public address to the provider, only on the
# master of the WAN VLAN; credentials "user:password" from the vault (ddns.auth, secret push); type "api" is reserved
# ---
:local dd ($cfmWg->"self"->"ddns")
:local ddt [:tostr ($dd->"type")]
:if ($ddt = "cloud") do={ $cfmSet m="/ip/cloud" p=({"ddns-enabled"="yes"}) }
:if ($ddt = "dyndns2") do={
  :local di [:tostr ($dd->"interval")]
  :if ([:len $di] = 0) do={ :set di "5m" }
  :local diu [:tostr ($dd->"ipUrl")]
  :if ([:len $diu] = 0) do={ :set diu "https://api.ipify.org" }
  :local san do={ :local o ""; :for i from=0 to=([:len $1] - 1) do={ :local ch [:pick $1 $i]; :if ($ch != "\"" and $ch != "\\" and $ch != "\$") do={ :set o ($o . $ch) } }; :return $o }
  :local src {%RTR002%}
  :set src ($src . ":local url \"" . [$san [:tostr ($dd->"url")]] . "\"\n:local name \"" . [$san [:tostr ($dd->"name")]] . "\"\n:local ipUrl \"" . [$san $diu] . "\"\n")
  :set src ($src . ":local wgV \"" . $wgV . "\"\n:local dns \"" . [$san $up1] . "\"\n")
  :set src ($src . [$cfmBody "router.ddns"] . "\n\$ddns url=\$url name=\$name ipUrl=\$ipUrl wgV=\$wgV dns=\$dns\n")
  $cfmEnsure m="/system/script" k="sys:ddns" n=({"name"="cfm-ddns"}) p=({"name"="cfm-ddns";"source"=$src;"policy"="read,write,test"})
  $cfmEnsure m="/system/scheduler" k="sys:ddns" n=({"name"="cfm-ddns"}) p=({"name"="cfm-ddns";"interval"=$di;"start-time"="startup";"on-event"="/system/script/run cfm-ddns";"policy"="read,write,test"})
}
:if ($ddt = "api") do={ $cfmWarn {%RTR003%} }

# --- Address lists ---
:foreach n in={"10.0.0.0/8";"172.16.0.0/12";"192.168.0.0/16"} do={
  $cfmEnsure m="/ip/firewall/address-list" k=("al:priv:" . $n) p=({"list"="cfm-private";"address"=$n})
}
# MikroTik update servers as FQDN (RouterOS resolves them dynamically) – target for policy "mtupdate"
:foreach h in=($cfmG->"onboard"->"mtHosts") do={
  $cfmEnsure m="/ip/firewall/address-list" k=("al:mt:" . $h) p=({"list"="cfm-mtupdate";"address"=$h})
}
# Allow lists (DR2.4): RouterOS resolves host names dynamically, IPs/networks apply directly. Entries with ports
# ("target:tcp/443,8883", DP3.1) go into a list of their own per port combination with a rule of its own. "*.domain"
# (DR2.8): static DNS entry FWD with match-subdomain and address-list - every answer of the router DNS to a client
# (domain including subdomains) is in the address list for its TTL
:local alg ({})
:foreach ln,lst in=($cfmG->"allow") do={
  :set ($alg->$ln) ({})
  :foreach h in=$lst do={
    :local ae [$cfmAllowEntry $ln $h]
    :if ([:len ($ae->"w")] > 0) do={
      :if ([:len $fwdTo] > 0) do={
        $cfmEnsure m="/ip/dns/static" k=("dnsal:" . $ln . ":" . $h) n=({"name"=($ae->"w");"type"="FWD";"address-list"=($ae->"l")}) p=({"name"=($ae->"w");"type"="FWD";"forward-to"=$fwdTo;"match-subdomain"="yes";"address-list"=($ae->"l")})
      }
    } else={
      $cfmEnsure m="/ip/firewall/address-list" k=("al:allow:" . $ln . ":" . $h) p=({"list"=($ae->"l");"address"=($ae->"h")})
    }
    :set ($alg->$ln->($ae->"l")) ({"p"=($ae->"p");"d"=($ae->"d")})
  }
}
:foreach n in=($cfmG->"mgmtExtra") do={
  $cfmEnsure m="/ip/firewall/address-list" k=("al:mgmt:" . $n) p=({"list"="cfm-mgmt";"address"=$n})
}

# --- Firewall (rule block; rules of your own in the chains local-input / local-forward) ---
:local r ({})
:set ($r->[:len $r]) ({"chain"="input";"action"="accept";"connection-state"="established,related,untracked"})
:set ($r->[:len $r]) ({"chain"="input";"action"="drop";"connection-state"="invalid"})
:set ($r->[:len $r]) ({"chain"="input";"action"="accept";"protocol"="icmp"})
# backup manager that has not been promoted: reject SSH of the devices (DS2.5.1), before the permissions of the zones
:foreach x in=[$cfmBkSsh] do={ :set ($r->[:len $r]) $x }
:if ([:len $wgIf] > 0) do={ :set ($r->[:len $r]) ({"chain"="input";"action"="accept";"protocol"="udp";"dst-port"=[:tostr ($cfmWg->"listenPort")]}) }
:if ($siteOn) do={
  :foreach sn,sd in=($cfmWg->"sites") do={
    :local sp [:tostr ($sd->"port")]
    :if ([:len $sp] = 0) do={ :set sp "13232" }
    :set ($r->[:len $r]) ({"chain"="input";"action"="accept";"protocol"="udp";"dst-port"=$sp})
  }
}
:if ($vr) do={ :set ($r->[:len $r]) ({"chain"="input";"action"="accept";"protocol"="vrrp"}) }
:foreach z in=[:toarray ($cfmG->"mgmtAccess")] do={
  :if (($zones->$z) = 1) do={ :set ($r->[:len $r]) ({"chain"="input";"action"="accept";"in-interface-list"=("Z-" . $z)}) }
}
:set ($r->[:len $r]) ({"chain"="input";"action"="accept";"src-address-list"="cfm-mgmt"})
:set ($r->[:len $r]) ({"chain"="input";"action"="accept";"in-interface-list"="!WAN";"protocol"="udp";"dst-port"="53,67,123"})
:set ($r->[:len $r]) ({"chain"="input";"action"="accept";"in-interface-list"="!WAN";"protocol"="tcp";"dst-port"="53"})
# Internet router in the LAN (DR3.1): the WAN VLAN is also a network of its own with clients - DNS/DHCP/NTP from this
# network as from the other zones (the DHCP server gets its requests even without a rule)
:if ([:len $wanNet] > 0) do={
  :set ($r->[:len $r]) ({"chain"="input";"action"="accept";"in-interface-list"="WAN";"src-address"=$wanNet;"protocol"="udp";"dst-port"="53,67,123"})
  :set ($r->[:len $r]) ({"chain"="input";"action"="accept";"in-interface-list"="WAN";"src-address"=$wanNet;"protocol"="tcp";"dst-port"="53"})
}
# Site through the internet router (DR4.3.2: sites via=wan, without a pubkey): DNS from its networks comes in through
# the WAN
:if ($siteOn) do={
  :foreach sn,sd in=($cfmWg->"sites") do={
    :if ([:len [:tostr ($sd->"pubkey")]] = 0 and [:tostr ($sd->"via")] = "wan") do={
      :foreach n in=($sd->"nets") do={
        :foreach pr in={"udp";"tcp"} do={ :set ($r->[:len $r]) ({"chain"="input";"action"="accept";"in-interface-list"="WAN";"src-address"=[:tostr $n];"protocol"=$pr;"dst-port"="53"}) }
      }
    }
  }
}
:set ($r->[:len $r]) ({"chain"="input";"action"="accept";"dst-address"="127.0.0.1"})
# DNS self-service (DN3.2): WebFig/REST of the gateway from the zones in dns.rsc self.zones (service www, base)
:if ([:len ($cfmDns->"self"->"zones")] > 0) do={
  :local wp [:tostr ($cfmG->"services"->"www")]
  :if ([:len $wp] = 0) do={ :set wp "80" }
  # over https (TODO 69, DN3.2.1) as soon as the certificate carries the name from self.name
  :global cfmSelfHttps
  :if ([$cfmSelfHttps]) do={ :set wp [:tostr ($cfmG->"services"->"www-ssl")] }
  :foreach z in=($cfmDns->"self"->"zones") do={
    :if (($zones->$z) = 1) do={ :set ($r->[:len $r]) ({"chain"="input";"action"="accept";"in-interface-list"=("Z-" . $z);"protocol"="tcp";"dst-port"=$wp}) }
  }
}
# Connections of the device to itself (router + manager: collecting the status, pull of the agent and confirmation of
# the watchdog at its own management IP) do not come in through Z-mgmt
:set ($r->[:len $r]) ({"chain"="input";"action"="accept";"src-address-type"="local"})
:set ($r->[:len $r]) ({"chain"="input";"action"="jump";"jump-target"="local-input"})
:set ($r->[:len $r]) ({"chain"="input";"action"="drop"})
# Admin PCs from mgmtExtra (address list cfm-mgmt) also reach the devices in the management VLAN by routing (DR2.6);
# otherwise the policy would only let them to the services of the routers themselves (input). Before "drop invalid":
# devices with an address of their own in the network of the admin PC (backup router, core) answer directly, the master
# only sees one direction, and the following packets would be invalid for it
:local mz [:tostr ($cfmVlans->$mv->"zone")]
:if (($zones->$mz) = 1) do={
  :set ($r->[:len $r]) ({"chain"="forward";"action"="accept";"src-address-list"="cfm-mgmt";"out-interface-list"=("Z-" . $mz)})
}
# Networks with a bandwidth limit (DR2.7) not into the fasttrack, otherwise their connections bypass the queue
:foreach ln in=$limNets do={
  :set ($r->[:len $r]) ({"chain"="forward";"action"="accept";"connection-state"="established,related";"src-address"=$ln})
  :set ($r->[:len $r]) ({"chain"="forward";"action"="accept";"connection-state"="established,related";"dst-address"=$ln})
}
:set ($r->[:len $r]) ({"chain"="forward";"action"="fasttrack-connection";"connection-state"="established,related"})
:set ($r->[:len $r]) ({"chain"="forward";"action"="accept";"connection-state"="established,related,untracked"})
:set ($r->[:len $r]) ({"chain"="forward";"action"="drop";"connection-state"="invalid"})
:local natR ({})
:local natZ ({})
:local natA ({})
:local inet ({})
:foreach from,to in=($cfmG->"policy") do={
  :if (($zones->$from) = 1) do={
    :foreach t0 in=[:toarray $to] do={
      :local pt [$cfmTarget $t0]
      :local t ($pt->"t")
      :local dl ""
      :if ($t = "*") do={
        :set ($r->[:len $r]) ({"chain"="forward";"action"="accept";"in-interface-list"=("Z-" . $from)})
        :set ($inet->$from) 1
      }
      :if ($t = "wan") do={
        :set dl "!cfm-private"
        :set ($r->[:len $r]) ({"chain"="forward";"action"="accept";"in-interface-list"=("Z-" . $from);"out-interface-list"="WAN";"dst-address-list"=$dl})
        :set ($inet->$from) 1
      }
      :if ($t = "mtupdate") do={
        :set dl "cfm-mtupdate"
        :set ($r->[:len $r]) ({"chain"="forward";"action"="accept";"in-interface-list"=("Z-" . $from);"out-interface-list"="WAN";"dst-address-list"=$dl})
      }
      # Allow list: targets anywhere (internet or e.g. a proxy in another zone); one rule per address list, with ports
      # only for these (DP3.1). NAT rules per list, see below (dls)
      :local dls ({})
      :if ([:pick $t 0 6] = "allow:") do={
        :foreach gl,gp in=($alg->[:pick $t 6 [:len $t]]) do={
          :local fr ({"chain"="forward";"action"="accept";"in-interface-list"=("Z-" . $from);"dst-address-list"=$gl})
          :if ([:len ($gp->"p")] > 0) do={ :set ($fr->"protocol") ($gp->"p"); :set ($fr->"dst-port") ($gp->"d") }
          :set ($r->[:len $r]) $fr
          :set ($dls->[:len $dls]) $gl
        }
      }
      :if (($zones->$t) = 1) do={ :set ($r->[:len $r]) ({"chain"="forward";"action"="accept";"in-interface-list"=("Z-" . $from);"out-interface-list"=("Z-" . $t)}) }
      # NAT only towards the WAN and only if marked
      :local nat [:tostr ($pt->"nat")]
      :if ([:len $dl] > 0) do={ :set ($dls->[:len $dls]) $dl }
      :if ([:len $nat] > 0) do={
        :foreach ndl in=$dls do={
          :set ($natZ->$from) 1
          :local nr ({"chain"="srcnat";"src-address-list"=("cfm-z-" . $from);"out-interface-list"="WAN";"dst-address-list"=$ndl})
          :if ($nat = "masq") do={ :set ($nr->"action") "masquerade" } else={
            :set ($nr->"action") "src-nat"; :set ($nr->"to-addresses") $nat; :set ($natA->$nat) 1
          }
          :set ($natR->[:len $natR]) $nr
        }
      }
    }
  }
}
# Permissions per client (DR2.9): leases.rsc "allow"={"*list";"list2"} on a static lease - only this device (address and
# MAC) reaches the targets of the lists, the zone stays untouched; "*" = masquerade, "@address" = fixed NAT address as
# in the policy (DR2.3)
:if ([:typeof $cfmLeases] = "array") do={
  :foreach lvid,lls in=$cfmLeases do={
    :local lv ($cfmVlans->[:tostr $lvid])
    :if ([:typeof $lv] = "array" and [:tostr ($lv->"l3")] != "no") do={
      :local lnn [$cfmNet $lvid]
      :foreach ln,ld in=$lls do={
        :if ([:len ($ld->"allow")] > 0 and [:len ($lnn->"net")] > 0) do={
          :local la [:tostr (($lnn->"addr") + [:tonum ($ld->"ip")])]
          :local lm [$cfmMacUp ($ld->"mac")]
          :foreach t0 in=[:toarray ($ld->"allow")] do={
            :local pt [$cfmTarget $t0]
            :local nat [:tostr ($pt->"nat")]
            :foreach gl,gp in=($alg->($pt->"t")) do={
              :local fr ({"chain"="forward";"action"="accept";"src-address"=$la;"src-mac-address"=$lm;"dst-address-list"=$gl})
              :if ([:len ($gp->"p")] > 0) do={ :set ($fr->"protocol") ($gp->"p"); :set ($fr->"dst-port") ($gp->"d") }
              :set ($r->[:len $r]) $fr
              :if ([:len $nat] > 0) do={
                :local nr ({"chain"="srcnat";"src-address"=$la;"out-interface-list"="WAN";"dst-address-list"=$gl})
                :if ($nat = "masq") do={ :set ($nr->"action") "masquerade" } else={
                  :set ($nr->"action") "src-nat"; :set ($nr->"to-addresses") $nat; :set ($natA->$nat) 1
                }
                :set ($natR->[:len $natR]) $nr
              }
            }
          }
        }
      }
    }
  }
}
# Monitoring -> RouterOS API (DU2.1, DP1.4.1): sources from capsmanApi.from, the target is the management zone - there
# only the CAPsMAN and devices with a switchable port open the API (for capsmanApi.from, role base), so the permission
# moves along with them. If the router itself is one of them, the permission in local-input is enough.
:local capi ($cfmG->"capsmanApi")
:if ([:typeof $capi] = "array" and ($zones->$mz) = 1) do={
  # Ports as in the role base: 8728 without "ssl" or with "plain"="yes", api-ssl (sslPort, 8729) with "ssl"="yes"
  :local cport ""
  :local cssl ([:tostr ($capi->"ssl")] = "yes")
  :if (!$cssl or [:tostr ($capi->"plain")] = "yes") do={
    :set cport [:tostr ($capi->"port")]
    :if ([:len $cport] = 0) do={ :set cport "8728" }
  }
  :if ($cssl) do={
    :local sp [:tostr ($capi->"sslPort")]
    :if ([:len $sp] = 0) do={ :set sp "8729" }
    :if ([:len $cport] > 0) do={ :set cport ($cport . "," . $sp) } else={ :set cport $sp }
  }
  :foreach a in=($capi->"from") do={
    :set ($r->[:len $r]) ({"chain"="forward";"action"="accept";"protocol"="tcp";"src-address"=$a;"out-interface-list"=("Z-" . $mz);"dst-port"=$cport})
  }
}
:set ($r->[:len $r]) ({"chain"="forward";"action"="accept";"connection-nat-state"="dstnat"})
:set ($r->[:len $r]) ({"chain"="forward";"action"="jump";"jump-target"="local-forward"})
:set ($r->[:len $r]) ({"chain"="forward";"action"="drop"})
$cfmBlock m="/ip/firewall/filter" k="fw" l=$r

# --- IPv6 (TODO 13, DR5.1): feature module lib/router.ipv6.rsc, only if a VLAN has ipv6 - prefix fixed or by DHCPv6-PD,
# ULA, SLAAC, RA with DNS, firewall block fw6r by the zones. Without it the GC removes everything ---
:local v6 false
:foreach vid,v in=$cfmVlans do={
  :local i6 [:tostr ($v->"ipv6")]
  :if ([:len $i6] > 0 and $i6 != "no" and [:tostr ($v->"l3")] != "no") do={ :set v6 true }
}
:if ($v6) do={ :set cfmCtx ({"zones"=$zones}); $cfmFeat "router.ipv6" }

# --- NAT (DR2.3) ---
# Source networks per zone with NAT as an address list for the srcnat rules
:foreach vid,v in=$cfmVlans do={
  :local z [:tostr ($v->"zone")]
  :if ([:tostr ($v->"l3")] != "no" and ($natZ->$z) = 1) do={
    :local nn [$cfmNet $vid]
    :if ([:len ($nn->"net")] > 0) do={
      $cfmEnsure m="/ip/firewall/address-list" k=("al:z:" . $z . ":" . $vid) p=({"list"=("cfm-z-" . $z);"address"=($nn->"net")})
    }
  }
}
:if ([:len $wgIf] > 0 and ($natZ->"mgmt") = 1) do={
  $cfmEnsure m="/ip/firewall/address-list" k="al:z:mgmt:wg" p=({"list"="cfm-z-mgmt";"address"=($cfmWg->"net")})
}
# Fixed NAT addresses: with VRRP on vrrp<VID> of the WAN VLAN (only active on the master), otherwise on the WAN
:foreach na,x in=$natA do={
  :local nif [:tostr ($wan->"if")]
  :if ($vr and [:pick $nif 0 4] = "vlan") do={
    :local wv [:pick $nif 4 [:len $nif]]
    :if ([:typeof ($cfmVlans->$wv)] = "array" and [:tostr ($cfmVlans->$wv->"l3")] != "no") do={ :set nif ("vrrp" . $wv) }
  }
  :if ([:len $nif] > 0) do={
    $cfmEnsure m="/ip/address" k=("ip:nat:" . $na) n=({"interface"=$nif;"address"=($na . "/32")}) p=({"address"=($na . "/32");"interface"=$nif})
  }
}
# DNS redirect (DR2.4) for zones without general internet access: external DNS servers built into devices end up at the
# router, which uses the same answers as for the allow lists
:foreach z,x in=$zones do={
  :if ([:typeof ($inet->$z)] = "nothing") do={
    :foreach pr in={"udp";"tcp"} do={
      :set ($natR->[:len $natR]) ({"chain"="dstnat";"action"="redirect";"to-ports"="53";"in-interface-list"=("Z-" . $z);"protocol"=$pr;"dst-port"="53";"dst-address-list"="!cfm-private"})
    }
  }
}
# NTP redirect per VLAN (DN2.2, "ntp"="redirect"): devices with a built-in NTP server (e.g. OpenBeken) get the time from
# the router - every target except the router itself, private ones too (internet router in the LAN). By the source
# network, because the traffic to the VIP comes in through vrrp<VID>, otherwise through vlan<VID>
:foreach vid,v in=$cfmVlans do={
  :if ([:tostr ($v->"ntp")] = "redirect" and [:tostr ($v->"l3")] != "no") do={
    :local nn [$cfmNet $vid]
    :if ([:len ($nn->"net")] > 0) do={
      :set ($natR->[:len $natR]) ({"chain"="dstnat";"action"="redirect";"to-ports"="123";"src-address"=($nn->"net");"protocol"="udp";"dst-port"="123";"dst-address-type"="!local"})
    }
  }
}
# WireGuard through the VIP (DR4.2): otherwise RouterOS answers from its own address in the WAN VLAN, the client takes
# that over as the endpoint and is stuck at the old router after the master changes. With dst-nat to its own address the
# answer belongs to the connection and goes back from the VIP (behind a port forwarding as well)
:if ([:len $wgV] > 0) do={
  :local wn [$cfmNet $wgV]
  :local own [:tostr (($wn->"addr") + 250 + $rid)]
  :if ($wgOn) do={ :set ($natR->[:len $natR]) ({"chain"="dstnat";"action"="dst-nat";"protocol"="udp";"dst-address"=[:tostr ($wn->"gw")];"dst-port"=[:tostr ($cfmWg->"listenPort")];"to-addresses"=$own}) }
  # the same per site tunnel (DR4.3): otherwise the other side switches to the own address of the master (lab 7.25.1)
  :if ($siteOn) do={
    :foreach sn,sd in=($cfmWg->"sites") do={
      :local sp [:tostr ($sd->"port")]
      :if ([:len $sp] = 0) do={ :set sp "13232" }
      :set ($natR->[:len $natR]) ({"chain"="dstnat";"action"="dst-nat";"protocol"="udp";"dst-address"=[:tostr ($wn->"gw")];"dst-port"=$sp;"to-addresses"=$own})
    }
  }
}
$cfmBlock m="/ip/firewall/nat" k="nat" l=$natR

# --- Asymmetric routing (DR3.2, DR3.2.1: "asymRouting" on the WAN VLAN, "internet" and/or networks) ---
# Clients in the WAN VLAN with the VIP as their gateway: the way there goes through the router to the internet router in
# the same network, the answer comes directly from there. Without conntrack the way there is not "invalid"; "accept
# untracked" in the forward block lets it pass. "internet" = targets outside cfm-private; if the zone uses NAT to the
# internet (policy of this router), the NAT would get lost - then no rule, only a warning. A network (DR3.2.1) is a
# private target behind the internet router (e.g. its VPN to another site). If a site tunnel with a pubkey carries the
# same network (DR4.3), the router routes it itself in both directions - then no rule, only a warning. Without the
# switch the block stays empty (removes old rules)
:local rw ({})
:if ([:len $wanNet] > 0) do={
  :local al $asym
  :if ([:typeof $al] != "array") do={ :local a1 [:tostr $al]; :set al ({}); :if ([:len $a1] > 0) do={ :set ($al->0) $a1 } }
  :foreach a in=$al do={
    :local as [:tostr $a]
    :if ($as = "internet") do={
      :if (($natZ->$asymZ) = 1) do={
        $cfmWarn ({%RTR004 asymZ=$asymZ%})
      } else={
        :set ($rw->[:len $rw]) ({"chain"="prerouting";"action"="notrack";"in-interface-list"="WAN";"src-address"=$wanNet;"dst-address-list"="!cfm-private"})
      }
    } else={
      :local tun ""
      :if ($siteOn) do={
        :foreach sn,sd in=($cfmWg->"sites") do={
          :if ([:len [:tostr ($sd->"pubkey")]] > 0) do={ :foreach n in=($sd->"nets") do={ :if ([:tostr $n] = $as) do={ :set tun $sn } } }
        }
      }
      :if ([:len $tun] > 0) do={
        $cfmWarn ({%RTR005 as=$as tun=$tun%})
      } else={
        :set ($rw->[:len $rw]) ({"chain"="prerouting";"action"="notrack";"in-interface-list"="WAN";"src-address"=$wanNet;"dst-address"=$as})
      }
    }
  }
}
$cfmBlock m="/ip/firewall/raw" k="raw" l=$rw
