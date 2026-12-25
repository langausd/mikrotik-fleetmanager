# ============================================================
# Rolle router – Inter-VLAN-Routing, DHCP, Zonen-Firewall, NAT, VRRP
#  NAT nur, wo die policy es kennzeichnet (DR2.3): "*wan" = masquerade, "wan@a.b.c.d" = src-nat auf
#  diese Adresse (liegt bei VRRP auf vrrp<VID> des WAN-VLANs und wandert mit dem Master).
#  Freigabelisten (DR2.4): policy-Ziel "allow:<Liste>" aus global.rsc "allow"; Einträge "*.domain" füllen die
#  Adressliste über den Router-DNS (DR2.8); Freigaben je Client aus leases.rsc "allow" (DR2.9).
#  IPv6 (DR5.1): vlans.rsc "ipv6", global.rsc ipv6 (prefix, ula), Hostfile wan.dhcp6/gw6 -> lib/router.ipv6.rsc.
#  Standortkopplung (DR4.3): wireguard.rsc "sites" -> Feature-Modul lib/router.site.rsc, Zone je Standort;
#  DynDNS (DR4.4): wireguard.rsc "self"."ddns" -> Skript cfm-ddns (Rumpf lib/router.ddns.rsc).
#  Hostfile-Parameter:
#   routerId=1..4   VRRP aktiv: reale IP .250+id, VIP .gw, Prio 210-10*id
#                   (weglassen = Einzelrouter, bekommt .gw direkt)
#   wan={"if"="vlan20";"gw"="192.168.20.1";"dns"="192.168.20.1"}
#     oder {"if"="ether1";"dhcp"="yes"}  [optional "addr"="x.x.x.x/nn", "ntp"=Server (Text oder Liste)]
#     IPv6 (DR5.1): "dhcp6"="yes" = Präfix per DHCPv6-PD vom Upstream, "gw6"="<IPv6-Gateway>" = Route 2000::/3
# ============================================================
:global cfmG; :global cfmVlans; :global cfmHost; :global cfmMf; :global cfmWg; :global cfmLeases; :global cfmMacUp
:global cfmEnsure; :global cfmSet; :global cfmBlock; :global cfmNet; :global cfmLog; :global cfmWarn
:global cfmIds; :global cfmRun; :global cfmTarget; :global cfmDry; :global cfmVlanKey
:global cfmDns; :global cfmKib; :global cfmFeat; :global cfmCtx; :global cfmBkSsh; :global cfmBody

:local vr ([:len [:tostr ($cfmHost->"routerId")]] > 0)
:local rid [:tonum ($cfmHost->"routerId")]
:local mv [:tostr ($cfmG->"mgmtVlan")]
# WireGuard bei VRRP (DR4.2): wg-admin läuft nur auf dem Master des WAN-VLANs (Endpoint = dessen VIP), alle
# Router mit demselben Schlüssel aus dem Vault; die Backups routen das WG-Netz über die MGMT-VIP zum Master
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

# --- Switch-Chip (DR1.2): Routing in der CPU. Mit l3-hw-offloading routet der Switch-Chip (CRS3xx/5xx)
#     an der Zonen-Firewall vorbei, und VRRP funktioniert laut MikroTik nur mit l3-hw-offloading=no.
#     Geräte ohne Switch-Menü (CHR) oder ohne die Eigenschaft bleiben unberührt. Nach Entfernen der
#     Rolle bleibt es aus (von Hand wieder einschalten). ---
:local sws ({})
:onerror e in={ :set sws [$cfmIds "/interface/ethernet/switch" N=({})] } do={ :set sws ({}) }
:foreach sw in=$sws do={
  :local sc [$cfmRun "/interface/ethernet/switch/get" I=$sw]
  :if ([:typeof ($sc->"l3-hw-offloading")] != "nothing") do={
    $cfmSet m="/interface/ethernet/switch" n=({"name"=($sc->"name")}) p=({"l3-hw-offloading"="no"})
  }
}

# --- Zonen (Interface-Listen) ---
:local zones ({})
:foreach vid,v in=$cfmVlans do={
  :if ([:tostr ($v->"l3")] != "no" and [:len [:tostr ($v->"zone")]] > 0) do={ :set ($zones->($v->"zone")) 1 }
}
# Standortkopplung (DR4.3): je entferntem Standort eine Zone mit dessen Namen (Interface wg-site-<name>)
:if ($siteOn) do={ :foreach sn,sd in=($cfmWg->"sites") do={ :set ($zones->$sn) 1 } }
:foreach z,x in=$zones do={ $cfmEnsure m="/interface/list" k=("il:Z-" . $z) n=({"name"=("Z-" . $z)}) p=({"name"=("Z-" . $z)}) }
$cfmEnsure m="/interface/list" k="il:WAN" n=({"name"="WAN"}) p=({"name"="WAN"})

# --- pro VLAN: Interface, Adressen, VRRP, DHCP ---
:local dnsN ({})
# vorhandene cfm-Leases nach "<Server>|<Adresse>" -> {ID;MAC;Kommentar}, einmal gelesen: Ein find je Lease kostete bei
# rund 100 Leases die Hälfte der Rolle (DG4.8)
:local leA ({})
:foreach o in=[/ip/dhcp-server/lease/print as-value where comment~"^cfm:lease:"] do={ :set ($leA->([:tostr ($o->"server")] . "|" . [:tostr ($o->"address")])) ({($o->".id");[:tostr ($o->"mac-address")];[:tostr ($o->"comment")]}) }
:global cfmIdx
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
          # natürlicher Schlüssel mit Adresse: Auf einem Router, der zugleich Primary-Manager ist, liegt
          # im Onboarding-VLAN schon dessen Adresse (Rolle manager) - sie darf nicht übernommen werden
          # (sonst setzen beide Rollen sie bei jedem Apply hin und her, Laborprobe 2026-10-01). Ist es dieselbe
          # Adresse (Host-Anteil der MGMT-IP = 250+routerId), lässt die Rolle manager ihre weg
          :local ra ([:tostr (($nn->"addr") + 250 + $rid)] . "/" . ($nn->"pfx"))
          $cfmEnsure m="/ip/address" k=("ip:" . $vid) n=({"interface"=$ifn;"address"=$ra}) p=({"address"=$ra;"interface"=$ifn})
        }
        :local vrid [:tonum $vid]
        :if ($vrid > 255) do={ :set vrid [:tonum ($v->"vrid")] }
        :local om ""; :local ob ""
        # DHCP folgt dem Master - nicht im Onboarding-VLAN: Dort vergibt der Primary-Manager (Rolle
        # manager), sein Server darf nicht mit dem VRRP-Zustand an- und ausgehen
        :if ([:len [:tostr ($v->"dhcp")]] > 0 and [:tostr ($v->"dhcp")] != "no" and [:tostr ($v->"onboard")] != "yes") do={
          :set om ("/ip/dhcp-server/enable [find name=dhcp" . $vid . "]")
          :set ob ("/ip/dhcp-server/disable [find name=dhcp" . $vid . "]")
        }
        :if ($vid = $wgV) do={
          :if ([:len $om] > 0) do={ :set om ($om . "; "); :set ob ($ob . "; ") }
          # wg-admin (DR4.2) und die Standort-Tunnel wg-site-* (DR4.3) folgen dem Master des WAN-VLANs; die Routen
          # der Standortkopplung schalten über die Distanz von selbst um (Tunnel aus -> Route über die MGMT-VIP)
          :set om ($om . "/interface/wireguard/enable [find name=wg-admin]; /ip/route/disable [find comment=\"cfm:rt:wg\"]; /interface/wireguard/enable [find name~\"^wg-site-\"]")
          :set ob ($ob . "/interface/wireguard/disable [find name=wg-admin]; /ip/route/enable [find comment=\"cfm:rt:wg\"]; /interface/wireguard/disable [find name~\"^wg-site-\"]")
        }
        # Erst nach 5 s und nur, wenn er dann noch Master ist: Ein startender Backup hört den Master
        # anfangs nicht und ist für etwa 2 s selbst Master (Befund am Standort, DR1.5); on-backup sofort
        :if ([:len $om] > 0) do={ :set om (":delay 5s; :if ([/interface/vrrp/get [find name=vrrp" . $vid . "] running]) do={ " . $om . " }") }
        # on-backup sofort und nach 7 s noch einmal, wenn er dann nicht Master ist (TODO 110, DR1.5.1): Bei einem
        # Ausflug von unter 1 s lief on-master mit seiner Wartezeit nach on-backup und fand running noch wahr -
        # DHCP und WireGuard blieben auf dem Backup an. 7 s liegt hinter der Wartezeit von on-master
        :if ([:len $ob] > 0) do={ :set ob ($ob . "; :delay 7s; :if (![/interface/vrrp/get [find name=vrrp" . $vid . "] running]) do={ " . $ob . " }") }
        $cfmEnsure m="/interface/vrrp" k=("vrrp:" . $vid) n=({"name"=("vrrp" . $vid)}) p=({"name"=("vrrp" . $vid);"interface"=$ifn;"vrid"=$vrid;"priority"=(210 - 10 * $rid);"interval"="400ms";"version"=3;"on-master"=$om;"on-backup"=$ob})
        # Verkehr an die VIP (virtuelle MAC) kommt über vrrp<VID> herein, nicht über vlan<VID>: das
        # VRRP-Interface gehört deshalb in dieselbe Zone, sonst greift keine in-interface-list-Regel und
        # der geroutete Verkehr fällt auf das drop am Ende (Laborprobe des Router-Umzugs, 2026-10-01)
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
      # DHCP (nur wenn dhcp="a-b"); bei VRRP läuft er nur auf dem Master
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
        # Das VRRP-Interface fehlt im Probelauf, solange es noch nicht angelegt ist: dann nicht Master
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
        # dhcpGw (DN1.2): Clients bekommen ein anderes Gateway, z.B. den Internet-Router im selben Netz
        :local dg [:tostr $gw]
        :if ([:len [:tostr ($v->"dhcpGw")]] > 0) do={ :set dg [:tostr (($nn->"addr") + [:tonum ($v->"dhcpGw")])] }
        $cfmEnsure m="/ip/dhcp-server/network" k=("dn:" . $vid) n=({"address"=($nn->"net")}) p=({"address"=($nn->"net");"gateway"=$dg;"dns-server"=$dns;"domain"=($cfmG->"domain")})
        # feste Leases aus leases.rsc (DN1.1); der Name ist Kommentar und DNS-Name
        :if ([:typeof $cfmLeases] = "array") do={
          :foreach ln,ld in=($cfmLeases->$vid) do={
            :local la [:tostr (($nn->"addr") + [:tonum ($ld->"ip")])]
            :local lm [$cfmMacUp ($ld->"mac")]
            # Adresse an eine andere MAC vergeben (Hardware 2026-12-07: Lease alt .114 -> neu .114 mit anderer MAC): Die
            # alte cfm-Lease belegt die Adresse noch, das Anlegen scheiterte ("already have static lease with this IP
            # address") und der Apply rollte zurück. Sie vorher entfernen; steht sie selbst noch in leases.rsc, legt ihr
            # eigener Eintrag sie mit den neuen Werten wieder an. Gleiche MAC (nur umbenannt) übernimmt $cfmEnsure.
            :local lt ("cfm:lease:" . $vid . ":" . $ln)
            :local lo ($leA->("dhcp" . $vid . "|" . $la))
            :if ([:typeof $lo] = "array") do={
              :local oc ($lo->2)
              :if (($lo->1) != $lm and $oc != $lt) do={
                # aus dem Index nehmen, sonst sucht ihr eigener Eintrag bzw. das Aufräumen am Ende die entfernte ID
                :if ($cfmDry != true) do={ /ip/dhcp-server/lease/remove ($lo->0); :set ($cfmIdx->"/ip/dhcp-server/lease"->[:pick $oc 4 [:len $oc]]) }
                $cfmLog ({%RTR006 oc=[:pick $oc 4 [:len $oc]] ln=$ln la=$la%})
              }
            }
            $cfmEnsure m="/ip/dhcp-server/lease" k=("lease:" . $vid . ":" . $ln) n=({"mac-address"=$lm;"server"=("dhcp" . $vid)}) p=({"address"=$la;"mac-address"=$lm;"server"=("dhcp" . $vid)})
            :set ($dnsN->$ln) $la
          }
        }
      }
    }
  }
}

# --- Bandbreitenlimit je VLAN (DR2.7): Feature-Modul lib/router.limit.rsc (DG4.6), nur wenn ein VLAN limit oder
#     limitClient trägt. Es liefert die Netze mit Limit zurück, der Firewall-Block nimmt sie vom Fasttrack aus ---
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
  # WAN in einem cfm-VLAN (Internet-Router im LAN): dessen Netz merken (Firewall, DR3.1); bei VRRP zählt
  # auch das VRRP-Interface als WAN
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
# --- DNS der Router (DN3.1, dns.rsc optional): Upstreams und Cache. Ohne dns.rsc fragen die Router wan.dns wie
#     bisher ---
:local dp ({"allow-remote-requests"="yes";"servers"=$wdns})
:local dup $wdns
:if ([:len ($cfmDns->"servers")] > 0) do={ :set dup ($cfmDns->"servers"); :set ($dp->"servers") $dup }
:if ([:len [:tostr ($cfmDns->"cache")]] > 0) do={ :set ($dp->"cache-size") [:tostr [$cfmKib ($cfmDns->"cache")]] }
$cfmSet m="/ip/dns" p=$dp
# Freigaben nach Domain (DR2.8, global.rsc allow "*.domain"): FWD-Einträge an den Forwarder cfm-upstream (sonst an
# die dynamischen Server des WAN-DHCP); die Antworten landen für ihre TTL plus address-list-extra-time in der Adressliste
:global cfmAllowEntry
:local wild false
:foreach ln,lst in=($cfmG->"allow") do={ :foreach h in=$lst do={ :if ([:len ([$cfmAllowEntry $ln $h]->"w")] > 0) do={ :set wild true } } }
:local fwdTo ""
:if ($wild) do={
  :if ([:len $dup] > 0) do={ :set fwdTo "cfm-upstream" } else={
    :onerror e in={ :set fwdTo [:tostr [/ip/dns/get dynamic-servers]] } do={}
    :if ([:len $fwdTo] = 0) do={ $cfmWarn {%RTR001%} }
  }
  # Geräte mit eigenem DNS-Cache halten Adressen länger als die TTL: Einträge 30 min über die TTL hinaus behalten
  :if ([:typeof ([/ip/dns/get]->"address-list-extra-time")] != "nothing") do={ $cfmSet m="/ip/dns" p=({"address-list-extra-time"=[:totime "30m"]}) }
}
# Forwarder cfm-upstream mit allen Upstreams für Ausnahmen (allow), Domain-Freigaben (DR2.8) und die Selbstbedienung
# (DN3.2); er bleibt, solange Freischaltungen der Selbstbedienung (dnsui:) auf ihn zeigen - auch ohne dns.rsc
:if (([:len ($cfmDns->"allow")] > 0 or [:len ($cfmDns->"self"->"zones")] > 0 or $wild or [:len [/ip/dns/static/find where comment~"^dnsui:"]] > 0) and [:len $dup] > 0) do={
  $cfmEnsure m="/ip/dns/forwarders" k="dnsfw:upstream" n=({"name"="cfm-upstream"}) p=({"name"="cfm-upstream";"dns-servers"=$dup})
}
# Adlisten, Ausnahmen, Weiterleitungen, Abfrage-Log und Selbstbedienung (DN3.1, DN3.2): Feature-Modul lib/router.dns.rsc
# (DG4.6), nur mit dns.rsc. Ohne baut die Rolle selbst ab, was die GC nicht kennt - so muss das Modul dafür nicht auf
# dem Manager liegen (tools/upload-seed.sh lädt es nur für Sites mit dns.rsc hoch): Log-Regeln (ohne comment) der
# Aktion cfmdns und dns,!packet an cfmremote, solange es die Aktion noch gibt (sonst blieben sie ungültig stehen,
# und find action= träfe die Standardregeln), dazu befristete Freischaltungen (liefen sonst nie ab) und das Passwort
# der Weitergabe an die anderen Router (/ppp/secret cfm:dnsui)
:if ([:len $cfmDns] > 0) do={ :set cfmCtx ({"dup"=$dup}); $cfmFeat "router.dns" } else={
  :if ($cfmDry != true) do={
    :if ([:len [/system/logging/action/find where name="cfmdns"]] > 0) do={ /system/logging/remove [find where action="cfmdns"] }
    :if ([:len [/system/logging/action/find where name="cfmremote"]] > 0) do={
      :foreach i in=[/system/logging/find where action="cfmremote"] do={ :if ([:tostr [/system/logging/get $i topics]] = "dns;!packet") do={ /system/logging/remove $i } }
    }
    /ip/dns/static/remove [find where comment~"^dnsui:tmp:"]
    # Passwort der Weitergabe (DN3.2.1, Secret-Push) - kein cfm:-Objekt, die GC kennt es nicht
    /ppp/secret/remove [find where name="cfm:dnsui"]
  }
}
# DNS-Namen (DN1.1): feste Leases und alle aufgenommenen Geräte (MGMT-Adresse, Liste im Manifest) als
# <name>.<domain>; bei gleichem Namen gilt die Lease ($cfmCheck meldet das als Fehler)
:local dom [:tostr ($cfmG->"domain")]
:if ([:len $dom] > 0) do={
  :if ([:typeof ($cfmMf->"dns")] = "array") do={
    :foreach hn,hip in=($cfmMf->"dns") do={ :if ([:typeof ($dnsN->$hn)] = "nothing") do={ :set ($dnsN->$hn) $hip } }
  }
  :foreach hn,hip in=$dnsN do={
    $cfmEnsure m="/ip/dns/static" k=("dns:" . $hn) h=$hn n=({"name"=($hn . "." . $dom)}) p=({"name"=($hn . "." . $dom);"address"=[:tostr $hip]})
  }
}
# Zeit der Router selbst (TODO 59): wan.ntp (Text oder Liste), sonst der DNS-Server aus wan (meist der
# Internet-Router), sonst pool.ntp.org. Mit wan.dhcp kommt der NTP-Server der DHCP-Antwort dazu
# (use-peer-ntp, als dynamischer Eintrag - get servers liefert nur die festen, Labor 7.24.5)
:local ntpSrv $wdns
:if ([:typeof $wan] = "array") do={
  :local wn ($wan->"ntp")
  :if ([:len $wn] > 0) do={ :set ntpSrv $wn }
}
:if ([:len $ntpSrv] = 0) do={ :set ntpSrv "0.pool.ntp.org,1.pool.ntp.org" }
$cfmSet m="/system/ntp/client" p=({"enabled"="yes";"servers"=$ntpSrv})
$cfmSet m="/system/ntp/server" p=({"enabled"="yes"})

# --- WireGuard-Fernzugang (DR4.1, DR4.2): Feature-Modul lib/router.wg.rsc (DG4.6), nur mit Peers in wireguard.rsc.
#     Interface wg-admin zählt als Zone mgmt; Firewall und NAT unten kennen es über wgIf ---
:local wgIf ""
:if ($wgOn) do={
  :set wgIf "wg-admin"
  :set cfmCtx ({"wgV"=$wgV;"mv"=$mv}); $cfmFeat "router.wg"
}
# --- Standortkopplung (DR4.3): Feature-Modul lib/router.site.rsc, nur mit sites in wireguard.rsc. Je Standort ein
#     Interface wg-site-<name> in der Zone Z-<name>, Routen zu dessen Netzen (bei VRRP mit Rückfall über die MGMT-VIP),
#     DNS-Weiterleitung seiner Domain; erster Upstream für die Auflösung der Endpoint-Namen; WAN-Gateway für die
#     DNS-Antworten der VIP an Standorte über das WAN (DR4.3.2, TODO 128) ---
:local up1 ""
:if ([:len $dup] > 0) do={ :set up1 [:tostr [:pick [:toarray $dup] 0]] } else={ :onerror e in={ :set up1 [:tostr [:pick [:toarray [/ip/dns/get dynamic-servers]] 0]] } do={} }
:if ($siteOn) do={
  :set cfmCtx ({"wgV"=$wgV;"mv"=$mv;"up"=$up1;"wgw"=[:tostr ($cfmHost->"wan"->"gw")]}); $cfmFeat "router.site"
}
# --- DynDNS (DR4.4, wireguard.rsc self.ddns): type "cloud" = MikroTik-Cloud-Name je Gerät (<SN>.sn.mynetname.net);
#     type "dyndns2" = Skript cfm-ddns (Rumpf lib/router.ddns.rsc) meldet die öffentliche Adresse an den Anbieter, nur auf
#     dem Master des WAN-VLANs; Zugang "user:passwort" aus dem Vault (ddns.auth, Secret-Push); type "api" ist vorgemerkt ---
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

# --- Adresslisten ---
:foreach n in={"10.0.0.0/8";"172.16.0.0/12";"192.168.0.0/16"} do={
  $cfmEnsure m="/ip/firewall/address-list" k=("al:priv:" . $n) p=({"list"="cfm-private";"address"=$n})
}
# MikroTik-Update-Server als FQDN (RouterOS löst sie dynamisch auf) – Ziel für policy "mtupdate"
:foreach h in=($cfmG->"onboard"->"mtHosts") do={
  $cfmEnsure m="/ip/firewall/address-list" k=("al:mt:" . $h) p=({"list"="cfm-mtupdate";"address"=$h})
}
# Freigabelisten (DR2.4): Hostnamen löst RouterOS dynamisch auf, IPs/Netze gelten direkt. Einträge mit
# Ports ("ziel:tcp/443,8883", DP3.1) kommen je Port-Kombination in eine eigene Liste mit eigener Regel.
# "*.domain" (DR2.8): statischer DNS-Eintrag FWD mit match-subdomain und address-list - jede Antwort des Router-DNS
# an einen Client (Domain samt Subdomains) steht für ihre TTL in der Adressliste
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

# --- Firewall (Regelblock; eigene Regeln in Chains local-input / local-forward) ---
:local r ({})
:set ($r->[:len $r]) ({"chain"="input";"action"="accept";"connection-state"="established,related,untracked"})
:set ($r->[:len $r]) ({"chain"="input";"action"="drop";"connection-state"="invalid"})
:set ($r->[:len $r]) ({"chain"="input";"action"="accept";"protocol"="icmp"})
# unbeförderter Backup-Manager: SSH der Geräte abweisen (DS2.5.1), vor den Freigaben der Zonen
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
# Internet-Router im LAN (DR3.1): Das WAN-VLAN ist zugleich ein eigenes Netz mit Clients - DNS/DHCP/NTP
# aus diesem Netz wie aus den übrigen Zonen (der DHCP-Server bekommt seine Anfragen auch ohne Regel)
:if ([:len $wanNet] > 0) do={
  :set ($r->[:len $r]) ({"chain"="input";"action"="accept";"in-interface-list"="WAN";"src-address"=$wanNet;"protocol"="udp";"dst-port"="53,67,123"})
  :set ($r->[:len $r]) ({"chain"="input";"action"="accept";"in-interface-list"="WAN";"src-address"=$wanNet;"protocol"="tcp";"dst-port"="53"})
}
# Standort über den Internet-Router (DR4.3.2: sites via=wan, ohne pubkey): DNS aus seinen Netzen kommt über das WAN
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
# DNS-Selbstbedienung (DN3.2): WebFig/REST des Gateways aus den Zonen in dns.rsc self.zones (Dienst www, base)
:if ([:len ($cfmDns->"self"->"zones")] > 0) do={
  :local wp [:tostr ($cfmG->"services"->"www")]
  :if ([:len $wp] = 0) do={ :set wp "80" }
  # per https (TODO 69, DN3.2.1), sobald das Zertifikat den Namen aus self.name trägt
  :global cfmSelfHttps
  :if ([$cfmSelfHttps]) do={ :set wp [:tostr ($cfmG->"services"->"www-ssl")] }
  :foreach z in=($cfmDns->"self"->"zones") do={
    :if (($zones->$z) = 1) do={ :set ($r->[:len $r]) ({"chain"="input";"action"="accept";"in-interface-list"=("Z-" . $z);"protocol"="tcp";"dst-port"=$wp}) }
  }
}
# Verbindungen des Geräts zu sich selbst (Router + Manager: Status-Abholung, Agent-Pull und
# Watchdog-Bestätigung an die eigene MGMT-IP) kommen nicht über Z-mgmt herein
:set ($r->[:len $r]) ({"chain"="input";"action"="accept";"src-address-type"="local"})
:set ($r->[:len $r]) ({"chain"="input";"action"="jump";"jump-target"="local-input"})
:set ($r->[:len $r]) ({"chain"="input";"action"="drop"})
# Admin-PCs aus mgmtExtra (Adressliste cfm-mgmt) erreichen die Geräte im MGMT-VLAN auch geroutet (DR2.6);
# sonst ließe die Policy sie nur an die Dienste der Router selbst (input). Vor "drop invalid": Geräte mit
# eigener Adresse im Netz des Admin-PCs (Backup-Router, Core) antworten direkt, der Master sieht nur eine
# Richtung, die Folgepakete wären für ihn invalid
:local mz [:tostr ($cfmVlans->$mv->"zone")]
:if (($zones->$mz) = 1) do={
  :set ($r->[:len $r]) ({"chain"="forward";"action"="accept";"src-address-list"="cfm-mgmt";"out-interface-list"=("Z-" . $mz)})
}
# Netze mit Bandbreitenlimit (DR2.7) nicht in den Fasttrack, sonst umgehen ihre Verbindungen die Queue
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
      # Freigabeliste: Ziele überall (Internet oder z.B. ein Proxy in einer anderen Zone); je Adressliste
      # eine Regel, mit Ports nur für diese (DP3.1). NAT-Regeln je Liste, siehe unten (dls)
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
      # NAT nur Richtung WAN und nur, wenn gekennzeichnet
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
# Freigaben je Client (DR2.9): leases.rsc "allow"={"*liste";"liste2"} an einer festen Lease - nur dieses Gerät
# (Adresse und MAC) erreicht die Ziele der Listen, die Zone bleibt unberührt; "*" = masquerade, "@Adresse" = feste
# NAT-Adresse wie in der Policy (DR2.3)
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
# Monitoring -> RouterOS-API (DU2.1, DP1.4.1): Quellen aus capsmanApi.from, Ziel ist die MGMT-Zone - dort
# öffnen nur der CAPsMAN und Geräte mit umschaltbarem Port die API (für capsmanApi.from, Rolle base), die
# Freigabe zieht also mit ihnen um. Ist der Router selbst eines davon, reicht die Freigabe in local-input.
:local capi ($cfmG->"capsmanApi")
:if ([:typeof $capi] = "array" and ($zones->$mz) = 1) do={
  # Ports wie in der Rolle base: 8728 ohne "ssl" oder mit "plain"="yes", api-ssl (sslPort, 8729) mit "ssl"="yes"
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

# --- IPv6 (TODO 13, DR5.1): Feature-Modul lib/router.ipv6.rsc, nur wenn ein VLAN ipv6 trägt - Präfix fest oder per
#     DHCPv6-PD, ULA, SLAAC, RA mit DNS, Firewall-Block fw6r nach den Zonen. Ohne räumt die GC alles weg ---
:local v6 false
:foreach vid,v in=$cfmVlans do={
  :local i6 [:tostr ($v->"ipv6")]
  :if ([:len $i6] > 0 and $i6 != "no" and [:tostr ($v->"l3")] != "no") do={ :set v6 true }
}
:if ($v6) do={ :set cfmCtx ({"zones"=$zones}); $cfmFeat "router.ipv6" }

# --- NAT (DR2.3) ---
# Quellnetze je Zone mit NAT als Adressliste für die srcnat-Regeln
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
# Feste NAT-Adressen: bei VRRP auf vrrp<VID> des WAN-VLANs (nur auf dem Master aktiv), sonst am WAN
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
# DNS-Umleitung (DR2.4) für Zonen ohne allgemeinen Internetzugang: fest eingebaute externe
# DNS-Server landen beim Router, der dieselben Antworten wie für die Freigabelisten nutzt
:foreach z,x in=$zones do={
  :if ([:typeof ($inet->$z)] = "nothing") do={
    :foreach pr in={"udp";"tcp"} do={
      :set ($natR->[:len $natR]) ({"chain"="dstnat";"action"="redirect";"to-ports"="53";"in-interface-list"=("Z-" . $z);"protocol"=$pr;"dst-port"="53";"dst-address-list"="!cfm-private"})
    }
  }
}
# NTP-Umleitung je VLAN (DN2.2, "ntp"="redirect"): Geräte mit fest eingebautem NTP-Server (z.B. OpenBeken)
# bekommen die Zeit vom Router - jedes Ziel außer dem Router selbst, auch private (Internet-Router im LAN).
# Über das Quellnetz, weil der Verkehr an die VIP über vrrp<VID> hereinkommt, sonst über vlan<VID>
:foreach vid,v in=$cfmVlans do={
  :if ([:tostr ($v->"ntp")] = "redirect" and [:tostr ($v->"l3")] != "no") do={
    :local nn [$cfmNet $vid]
    :if ([:len ($nn->"net")] > 0) do={
      :set ($natR->[:len $natR]) ({"chain"="dstnat";"action"="redirect";"to-ports"="123";"src-address"=($nn->"net");"protocol"="udp";"dst-port"="123";"dst-address-type"="!local"})
    }
  }
}
# WireGuard über die VIP (DR4.2): RouterOS antwortet sonst von der eigenen Adresse im WAN-VLAN, der Client
# übernimmt sie als Endpoint und hängt nach einem Wechsel des Masters am alten Router. Mit dst-nat auf die
# eigene Adresse gehört die Antwort zur Verbindung und geht von der VIP zurück (auch hinter einer Portfreigabe)
:if ([:len $wgV] > 0) do={
  :local wn [$cfmNet $wgV]
  :local own [:tostr (($wn->"addr") + 250 + $rid)]
  :if ($wgOn) do={ :set ($natR->[:len $natR]) ({"chain"="dstnat";"action"="dst-nat";"protocol"="udp";"dst-address"=[:tostr ($wn->"gw")];"dst-port"=[:tostr ($cfmWg->"listenPort")];"to-addresses"=$own}) }
  # dasselbe je Standort-Tunnel (DR4.3): sonst wechselt die Gegenstelle auf die eigene Adresse des Masters (Labor 7.25.1)
  :if ($siteOn) do={
    :foreach sn,sd in=($cfmWg->"sites") do={
      :local sp [:tostr ($sd->"port")]
      :if ([:len $sp] = 0) do={ :set sp "13232" }
      :set ($natR->[:len $natR]) ({"chain"="dstnat";"action"="dst-nat";"protocol"="udp";"dst-address"=[:tostr ($wn->"gw")];"dst-port"=$sp;"to-addresses"=$own})
    }
  }
}
$cfmBlock m="/ip/firewall/nat" k="nat" l=$natR

# --- Asymmetrisches Routing (DR3.2, DR3.2.1: "asymRouting" am WAN-VLAN, "internet" und/oder Netze) ---
# Clients im WAN-VLAN mit Gateway VIP: Hinweg über den Router zum Internet-Router im selben Netz, die
# Antwort kommt von dort direkt. Ohne conntrack ist der Hinweg nicht "invalid"; "accept untracked" im
# forward-Block lässt ihn durch. "internet" = Ziele außerhalb cfm-private; NATet die Zone ins Internet
# (policy dieses Routers), ginge das NAT verloren - dann keine Regel, nur Warnung. Ein Netz (DR3.2.1) ist ein
# privates Ziel hinter dem Internet-Router (z.B. dessen VPN zu einem anderen Standort). Führt ein Standort-Tunnel
# mit pubkey dasselbe Netz (DR4.3), routet der Router es selbst in beide Richtungen - dann keine Regel, nur
# Warnung. Ohne Schalter bleibt der Block leer (räumt alte Regeln weg)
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
