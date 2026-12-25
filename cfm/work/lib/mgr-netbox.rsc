# ============================================================
# cfm lib/mgr-netbox.rsc – manager: target data for the NetBox comparison (TODO 55)
#   $cfmNetbox [ver=<N>]
#     evaluates the site data (default: last release, ver=0: work/) and writes them as JSON:
#     state/netbox.json         state, global (domain, mgmtVlan), VLANs with network and gateway, static leases with
#                               address, WireGuard (network, routers, peers, sites), inventory
#     state/<name>/netbox.json  per device the host file (without ports), the ports with the resolved profile
#                               (untagged, tagged, bridge, disabled; "*" = portDefault), bond slaves, MLAG
#     Returns: number of devices. tools/netbox-compare.py reads these files together with state/<name>/status.dat
#     and state/<name>/export.rsc (actual) and compares them with NetBox. Nothing changes the site data themselves.
#     The data are loaded anew per device: a host file may override central data (admin guide 4).
#   $cfmNetboxOut   for the script cfm-netbox-run (global.rsc netbox): $cfmNetbox, then "CFMNB=<n>" and the files
#                   for the comparison as text (state/netbox.json, per device netbox.json, status.dat, export.rsc; per file
#                   "##CFMF <path>" or "##CFMF <path> NONE", per piece "##CFMC <offset>" and the data). The user
#                   cfm-netbox (ssh,read) may not run /file/read itself, the script runs with the rights of its owner
#   $cfmCheckNetbox w=<work>   check of global.rsc netbox (from $cfmCheck): from, authorized_keys.cfm-netbox
# ============================================================

:global cfmNetbox do={
  :global cfmLower
  :global cfmInvLoad; :global cfmLoadData; :global cfmMB; :global cfmRings; :global cfmFileEx; :global cfmG
  :global cfmVlans; :global cfmHost; :global cfmProfile; :global cfmLeases; :global cfmNet; :global cfmMlagOf
  :global cfmVids; :global cfmWg; :global cfmWrite; :global cfmEnrolled; :global cfmNow; :global cfmStFlush
  :local b [$cfmMB]
  # The tools read state/<name>/status.dat next to the files from here: store the current state
  $cfmStFlush
  :local v [:tonum ([$cfmRings]->"latest")]
  :if ([:len [:tostr $ver]] > 0) do={ :set v [:tonum $ver] }
  :local dir ($b . "/work")
  :if ($v > 0) do={ :set dir ($b . "/archive/v" . $v) }
  :if (![$cfmFileEx ($dir . "/global.rsc")]) do={ :error ({%NBX001 dir=$dir%}) }
  :local inv [$cfmInvLoad]
  # hold=yes: an apply on this device waits until all host files have been read (cfmMgrData, $cfmLoadData)
  $cfmLoadData ver=$v hold="yes"
  # --- VLANs with network and gateway (with VRRP the VIP) ---
  :local vl ({})
  :foreach vid,vv in=$cfmVlans do={
    :local e ({"name"=[:tostr ($vv->"name")];"zone"=[:tostr ($vv->"zone")];"l3"=([:tostr ($vv->"l3")] != "no");"dhcp"=[:tostr ($vv->"dhcp")];"isolate"=([:tostr ($vv->"isolate")] = "yes")})
    :local nn [$cfmNet $vid]
    :if ([:len ($nn->"net")] > 0) do={ :set ($e->"net") ($nn->"net"); :set ($e->"gw") [:tostr ($nn->"gw")] }
    :set ($vl->$vid) $e
  }
  # --- static leases (DN1.1) with the full address ---
  :local ls ({})
  :foreach vid,l in=$cfmLeases do={
    :local nn [$cfmNet $vid]
    :foreach ln,ld in=$l do={
      :local a ""
      :if ([:len ($nn->"net")] > 0) do={ :set a [:tostr (($nn->"addr") + [:tonum ($ld->"ip")])] }
      :set ($ls->[:len $ls]) ({"vlan"=$vid;"name"=$ln;"mac"=[:tostr ($ld->"mac")];"ip"=$a})
    }
  }
  # --- WireGuard (DR4.1-DR4.3): router .1 in the network, peers, sites; not the keys ---
  :local wg ({})
  :if ([:typeof $cfmWg] = "array") do={
    :local wn [:tostr ($cfmWg->"net")]
    :local pe ({})
    :if ([:len $wn] > 0) do={
      :set ($wg->"net") $wn
      :local wa [:toip [:pick $wn 0 [:find $wn "/"]]]
      :set ($wg->"router") [:tostr ($wa + 1)]
      :foreach pn,pd in=($cfmWg->"peers") do={ :set ($pe->$pn) [:tostr ($wa + [:tonum ($pd->"addr")])] }
    }
    :set ($wg->"peers") $pe
    :local st ({})
    :foreach sn,sd in=($cfmWg->"sites") do={
      :local sp [:tostr ($sd->"port")]
      :if ([:len $sp] = 0) do={ :set sp "13232" }
      :set ($st->$sn) ({"endpoint"=[:tostr ($sd->"endpoint")];"port"=$sp;"nets"=[:tostr ($sd->"nets")];"domain"=[:tostr ($sd->"domain")];"prepared"=([:len [:tostr ($sd->"pubkey")]] = 0)})
    }
    :set ($wg->"sites") $st
  }
  :local hl ({})
  :foreach hn,hd in=$inv do={
    :set ($hl->$hn) ({"serial"=[:tostr ($hd->"serial")];"role"=[:tostr ($hd->"role")];"ring"=[:tostr ($hd->"ring")];"ip"=[:tostr ($hd->"ip")];"enrolled"=[$cfmEnrolled $hd]})
  }
  :local g ({"domain"=[:tostr ($cfmG->"domain")];"mgmtVlan"=[:tostr ($cfmG->"mgmtVlan")]})
  $cfmWrite ($b . "/state/netbox.json") [:serialize to=json ({"v"=$v;"t"=[$cfmNow];"g"=$g;"vlans"=$vl;"leases"=$ls;"wg"=$wg;"inv"=$hl})]
  # --- per device: host file and ports with the resolved profile ---
  :local n 0
  :foreach hn,hd in=$inv do={
    :if ($n > 0) do={ $cfmLoadData ver=$v hold="yes" own="yes" }
    :set cfmHost ({})
    :local hf ($dir . "/hosts/" . [$cfmLower $hn] . ".rsc")
    :local hasHf [$cfmFileEx $hf]
    :if ($hasHf) do={ [[:parse [/file/get $hf contents]]] }
    :local h ({"hostfile"=$hasHf})
    :foreach k,x in=$cfmHost do={ :if ($k != "ports") do={ :set ($h->$k) $x } }
    :local pl ({})
    :foreach p,spec in=($cfmHost->"ports") do={ :set ($pl->$p) [:tostr $spec] }
    :local def [:tostr ($cfmHost->"portDefault")]
    :if ([:len $def] > 0) do={ :set ($pl->"*") $def }
    # Slaves of a bond (DP2.1) or of MLAG bonds/peers (DP2.2) -> name of the bond; ports/portDefault do not apply to
    # them
    :local slv ({})
    :foreach bn,bd in=($cfmHost->"bonds") do={ :foreach s in=[:toarray ($bd->"slaves")] do={ :set ($slv->[:tostr $s]) $bn } }
    :local hm [$cfmMlagOf $hn]
    :if ([:len $hm] > 0) do={
      :set ($pl->($hm->"peer")) "*mlag-peer"
      :foreach s in=[:toarray ($hm->"peerSlaves")] do={ :set ($slv->[:tostr $s]) ($hm->"peer") }
      :foreach bn,bd in=($hm->"bonds") do={
        :set ($pl->$bn) [:tostr ($bd->"profile")]
        :foreach s in=[:toarray ($bd->"slaves")] do={ :set ($slv->[:tostr $s]) $bn }
      }
      :set ($h->"mlag") ({"pair"=($hm->"pair");"partner"=($hm->"partner");"peer"=($hm->"peer")})
    }
    :local po ({})
    :foreach p,spec in=$pl do={
      :local e ({"spec"=$spec})
      :onerror err in={
        :local pr
        :if ($spec = "*mlag-peer") do={ :set pr ({"tag"=[$cfmVids "*"];"untag"="";"bridge"=true;"disabled"=false}) } else={ :set pr [$cfmProfile $spec] }
        :local tl ""
        :foreach vid,m in=($pr->"tag") do={ :if ($m = 1) do={ :set tl ($tl . "," . $vid) } }
        :if ([:len $tl] > 0) do={ :set tl [:pick $tl 1 [:len $tl]] }
        :set ($e->"untag") [:tostr ($pr->"untag")]
        :set ($e->"tag") $tl
        :set ($e->"bridge") ($pr->"bridge")
        :set ($e->"disabled") ($pr->"disabled")
      } do={ :set ($e->"err") $err }
      :set ($po->$p) $e
    }
    :set ($h->"ports") $po
    # switchable ports (DP1.4, TODO 112): the alt profile resolved, so that the comparison recognizes a switched port
    # instead of reporting "release not applied yet?"
    :local pa ({})
    :if ([:typeof ($cfmHost->"portSwitch")] = "array") do={
      :foreach nm,x in=($cfmHost->"portSwitch") do={
        :local ap [:tostr ($x->"port")]; :local as [:tostr ($x->"alt")]
        :if ([:len $ap] > 0 and [:len $as] > 0) do={
          :local e ({"spec"=$as;"name"=$nm})
          :onerror err in={
            :local pr [$cfmProfile $as]
            :local tl ""
            :foreach vid,m in=($pr->"tag") do={ :if ($m = 1) do={ :set tl ($tl . "," . $vid) } }
            :if ([:len $tl] > 0) do={ :set tl [:pick $tl 1 [:len $tl]] }
            :set ($e->"untag") [:tostr ($pr->"untag")]
            :set ($e->"tag") $tl
            :set ($e->"bridge") ($pr->"bridge")
            :set ($e->"disabled") ($pr->"disabled")
          } do={ :set ($e->"err") $err }
          :set ($pa->$ap) $e
        }
      }
    }
    :set ($h->"portAlt") $pa
    :set ($h->"slaves") $slv
    $cfmWrite ($b . "/state/" . [$cfmLower $hn] . "/netbox.json") [:serialize to=json $h]
    :set n ($n + 1)
  }
  :global cfmMgrData; :set cfmMgrData 0
  :return $n
}

:global cfmNetboxOut do={
  :global cfmLower
  :global cfmNetbox; :global cfmMB; :global cfmInvLoad
  :local n [$cfmNetbox]
  :put ("CFMNB=" . $n)
  :local b [$cfmMB]
  :local fl ({($b . "/state/netbox.json")})
  :foreach hn,hd in=[$cfmInvLoad] do={
    :foreach f in={"netbox.json";"status.dat";"export.rsc"} do={ :set ($fl->[:len $fl]) ($b . "/state/" . [$cfmLower $hn] . "/" . $f) }
  }
  :foreach f in=$fl do={
    :local sz -1
    :onerror e in={ :set sz [/file/get $f size] } do={}
    :if ($sz < 0) do={ :put ("##CFMF " . $f . " NONE") } else={
      :put ("##CFMF " . $f)
      :local o 0
      :while ($o < $sz) do={
        :put ("##CFMC " . $o)
        :put ([/file/read file=$f offset=$o chunk-size=30000 as-value]->"data")
        :set o ($o + 30000)
      }
    }
  }
}

:global cfmCheckNetbox do={
  :global cfmG
  :local err ({}); :local warn ({})
  :local nb ($cfmG->"netbox")
  :if ([:typeof $nb] = "nothing") do={ :return ({"err"=$err;"warn"=$warn}) }
  :if ([:typeof $nb] != "array") do={ :set ($err->0) {%NBX002%}; :return ({"err"=$err;"warn"=$warn}) }
  :if ([:len $nb] = 0) do={ :return ({"err"=$err;"warn"=$warn}) }
  :if ([:len ($nb->"from")] = 0) do={ :set ($warn->[:len $warn]) {%NBX003%} }
  :foreach a in=($nb->"from") do={
    :local ip [:tostr $a]
    :if ([:typeof [:find $ip "/"]] != "nil") do={ :set ip [:pick $ip 0 [:find $ip "/"]] }
    :if ([:typeof [:toip $ip]] != "ip") do={ :set ($err->[:len $err]) ({%NBX004 a=$a%}) }
  }
  :local ok false
  :onerror e in={ :set ok ([:len [/file/get ($w . "/authorized_keys.cfm-netbox") name]] > 0) } do={}
  :if (!$ok and [:len ($nb->"from")] > 0) do={ :set ($warn->[:len $warn]) {%NBX005%} }
  :return ({"err"=$err;"warn"=$warn})
}
