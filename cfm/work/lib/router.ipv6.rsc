# ============================================================
# cfm lib/router.ipv6.rsc – Feature-Modul der Rolle router (DG4.6): IPv6-Grundgerüst (TODO 13, DR5.1)
# router.rsc lädt es per $cfmFeat nur, wenn ein VLAN "ipv6" trägt; ohne räumt die GC Adressen, RA, DHCPv6-Client,
# Route und den Firewall-Block fw6r weg.
#  Präfix: global.rsc ipv6.prefix (fest, z.B. "2001:db8:5::/48") oder per DHCPv6-PD vom Upstream (Hostfile
#          wan.dhcp6="yes", z.B. Fritz!Box „anderen IPv6-Routern Präfixe zuweisen“; Pool cfm-pd6, je VLAN ein /64
#          in der Reihenfolge, in der RouterOS sie vergibt). Ein festes Präfix geht vor.
#  ULA:    global.rsc ipv6.ula (ein /48 aus fd00::/8, einmal zufällig wählen) - stabile interne Adressen; der Router
#          kündigt seine ULA je VLAN als DNS-Server an (RDNSS).
#  je VLAN: vlans.rsc "ipv6"="yes" (Subnetz-ID = VID, als Hex-Ziffern gelesen: VLAN 20 -> :20::/64) oder
#          "ipv6"="<1-4 Hex-Ziffern>" (eigene Subnetz-ID). Router-Adresse ::1, Clients per SLAAC.
#  Firewall (Block fw6r, vor fw6 der Rolle base): input DNS/NTP aus den Zonen, DHCPv6-Antworten am WAN,
#          mgmtAccess-Zonen; forward wie die IPv4-Policy, soweit sie ohne IPv4-Adressen auskommt (Zonen, "*",
#          "wan"), Freigabelisten und mtupdate über eigene IPv6-Adresslisten (Hostnamen löst RouterOS per AAAA auf,
#          "*.domain" füllt der FWD-Eintrag aus router.rsc; IPv4-Adressen entfallen). Kein NAT.
#  VRRP:   Nur der Router mit routerId 1 macht IPv6 (ohne Umschalten; die übrigen bekommen nichts), $cfmCheck warnt.
# ============================================================
:global cfmG; :global cfmVlans; :global cfmHost; :global cfmCtx
:global cfmEnsure; :global cfmBlock; :global cfmLog; :global cfmTarget; :global cfmAllowEntry

# "<Präfix>/<Länge>" + Subnetz-ID (Hex-Ziffern) -> "<Adresse>::1/64"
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
          # Adresse aus dem Pool: RouterOS setzt das Präfix ein, address liest es danach anders zurück - nur beim
          # Anlegen setzen
          $cfmEnsure m="/ipv6/address" k=("pd6:" . $vid) n=({"interface"=$ifn;"from-pool"="cfm-pd6"}) p=({"interface"=$ifn;"from-pool"="cfm-pd6";"advertise"="yes"}) a=({"address"="::1/64"})
        }
      }
      # Router Advertisement je VLAN; DNS-Server = eigene ULA (sonst feste GUA). Mit nur PD ohne ULA keine
      # Ankündigung: Die Adresse aus dem Pool kann wechseln, Clients fragen dann den DNS-Server per IPv4.
      # /ipv6/nd kennt kein comment (7.25): Schlüssel ist das Interface (cfmByName in lib.rsc)
      :local nd ({"interface"=$ifn;"advertise-dns"="no"})
      :if ([:len $dns] > 0) do={ :set nd ({"interface"=$ifn;"advertise-dns"="yes";"dns"=$dns}) }
      $cfmEnsure m="/ipv6/nd" k=$ifn p=$nd
    }
  }

  # --- Adresslisten IPv6: Freigabelisten (DR2.4, DP3.1, DR2.8) und mtupdate. Hostnamen löst RouterOS in der
  #     IPv6-Liste per AAAA auf, Einträge "*.domain" füllt der FWD-Eintrag aus router.rsc (gleicher Listenname),
  #     IPv4-Adressen/-Netze entfallen. al6 = Listen mit mindestens einem IPv6-tauglichen Eintrag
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

  # "wan" heißt Internet, nicht das Netz am WAN-Interface (DR5.3, wie cfm-private bei IPv4): Steht der Internet-Router in
  # einem VLAN des LANs, erreichte eine Zone mit policy "wan" (Gäste) sonst per IPv6 die Clients dort. Das von DHCPv6-PD
  # vergebene Präfix kennt der Router beim Apply nicht sicher (Admin-Guide 10.6)
  :foreach n in=({"fc00::/7";"fe80::/10";$pfx}) do={
    :if ([:len $n] > 0) do={ $cfmEnsure m="/ipv6/firewall/address-list" k=("al6:priv:" . $n) p=({"list"="cfm-private6";"address"=$n}) }
  }

  # --- Firewall IPv6 (Block fw6r, vor fw6 der Rolle base) ---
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
