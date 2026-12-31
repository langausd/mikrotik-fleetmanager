# ============================================================
# Role base – applies to ALL devices, is always applied first
#  Identity, bridge + VLAN filtering, port profiles, management access, hardening of services, time/logging, admin
#  users, cfm agent.
# ============================================================
:global cfmG; :global cfmVlans; :global cfmHost; :global cfmMf; :global cfmDl; :global cfmWg
:global cfmEnsure; :global cfmSet; :global cfmProfile; :global cfmNet; :global cfmKeys
:global cfmHas; :global cfmLog; :global cfmBlock; :global cfmDry
:global cfmRun; :global cfmIndex; :global cfmIdx; :global cfmVids; :global cfmMlagOf
:global cfmVlanKey; :global cfmFeat; :global cfmCtx; :global cfmBkSsh

:local br "bridge"
:local mv [:tostr ($cfmG->"mgmtVlan")]
:local mif ("vlan" . $mv)
:local isRouter [$cfmHas "router"]
:local isMgr ([$cfmHas "manager"] or [$cfmHas "manager-backup"])

# --- Identity ---
$cfmSet m="/system/identity" p=({"name"=($cfmMf->"name")})

# --- Bridge (VLAN filtering is only switched on at the end) ---
# stp="none" (host file) switches RSTP off. Meant for routers/managers in a VM with one card per VLAN: all their ports
# lead to the same network, RSTP would take that for a loop and block ports; besides, the VM would spread BPDUs into
# each of these VLANs. There VLAN filtering does the separation. $cfmCheck warns if two ports of the same device are in
# the same VLAN - then the loop would be real (DP1.2).
# MLAG pair of this device (mlag.rsc, DP2.2): both nodes need the same STP priority, so stpPrio of the pair takes
# precedence over that of the host file
:local ml [$cfmMlagOf ($cfmMf->"name")]
:local stp [:tostr ($cfmHost->"stpPrio")]
:if ([:len [:tostr ($ml->"stp")]] > 0) do={ :set stp ($ml->"stp") }
:if ([:len $stp] = 0) do={ :set stp "0x8000" }
:local proto "rstp"
:if ([:tostr ($cfmHost->"stp")] = "none") do={ :set proto "none" }
# Without RSTP RouterOS returns no priority (nil) – setting it would show up as a change with every apply (TODO 27); the
# priority does not count then anyway
:local brp ({"name"=$br;"protocol-mode"=$proto;"priority"=$stp})
:if ($proto = "none") do={ :set brp ({"name"=$br;"protocol-mode"=$proto}) }
$cfmEnsure m="/interface/bridge" k="br" n=({"name"=$br}) p=$brp a=({"vlan-filtering"="no"})

# --- Bonds (DP2.1) and MLAG (DP2.2): feature module lib/base.bond.rsc (DG4.6), only with bonds in the host file or as a
# node of a pair in mlag.rsc. The role itself removes bonds that should no longer exist, and already here, so that their
# slaves are free again below at the ports - also without the module (tools/upload-seed.sh only uploads it for sites
# with bonds or MLAG) ---
:local brc ({})
:onerror e in={ :set brc [/interface/bridge/get [find where name=$br and !dynamic]] } do={}
:local hasMl ([:typeof ($brc->"mlag-peer-port")] != "nothing")
:if ([:len $ml] > 0 and !$hasMl) do={ :error {%SYS005%} }
:if ($hasMl and [:len $ml] = 0 and [:tostr ($brc->"mlag-peer-port")] != "none") do={ $cfmSet m="/interface/bridge" n=({"name"=$br}) p=({"mlag-peer-port"="none"}) }
# wanted bonds: from the host file, plus peer and MLAG bonds of the pair
:local bw ({})
:foreach bn,b in=($cfmHost->"bonds") do={ :set ($bw->$bn) 1 }
:if ([:len $ml] > 0) do={
  :set ($bw->($ml->"peer")) 1
  :foreach bn,b in=($ml->"bonds") do={ :set ($bw->$bn) 1 }
}
$cfmIndex "/interface/bonding"
$cfmIndex "/interface/bridge/port"
:foreach k,id in=($cfmIdx->"/interface/bonding") do={
  :local bn [:pick $k 5 [:len $k]]
  :if ([:pick $k 0 5] = "bond:" and [:typeof ($bw->$bn)] = "nothing") do={
    :local bpid ($cfmIdx->"/interface/bridge/port"->("bp:" . $bn))
    :if ($cfmDry != true) do={
      :if ([:typeof $bpid] != "nothing") do={ /interface/bridge/port/remove $bpid }
      /interface/bonding/remove $id
    }
    :set ($cfmIdx->"/interface/bridge/port"->("bp:" . $bn))
    :set ($cfmIdx->"/interface/bonding"->$k)
    $cfmLog ({%SYS006 bn=$bn%})
  }
}
:local slv ({})
:local bspec ({})
:if ([:len $bw] > 0) do={
  :set cfmCtx ({"ml"=$ml}); $cfmFeat "base.bond"
  :set slv ($cfmCtx->"slv"); :set bspec ($cfmCtx->"bspec")
}

# --- Ports by profile (portDefault applies to all Ethernet ports not named, not to slaves) ---
:local ports ({})
:local def [:tostr ($cfmHost->"portDefault")]
:if ([:len $def] > 0) do={
  :foreach i in=[/interface/ethernet/find] do={
    :local en [/interface/ethernet/get $i name]
    :if ([:typeof ($slv->$en)] = "nothing") do={ :set ($ports->$en) $def }
  }
}
:if ([:typeof ($cfmHost->"ports")] = "array") do={
  :foreach p,spec in=($cfmHost->"ports") do={
    :if ([:typeof ($slv->$p)] = "nothing") do={ :set ($ports->$p) $spec } else={ $cfmLog ({%SYS007 p=$p p2=($slv->$p) spec=$spec%}) }
  }
}
:foreach bn,sp in=$bspec do={ :set ($ports->$bn) $sp }
# Switchable ports (DP1.4): host file portSwitch={"<name>"={"port"=…;"alt"=<profile>;"button"="mode"|"reset"}}. If
# <cfm>/port-<name>.txt says "alt" (written by the scripts cfm-port-<name>-*), the alt profile applies - a release does
# not switch back. Without a file or with "normal" the profile from ports/portDefault
:global cfmDir; :global cfmWarn; :global cfmBody; :global cfmFGet
:local psw ({})
:if ([:typeof ($cfmHost->"portSwitch")] = "array") do={
  :foreach nm,x in=($cfmHost->"portSwitch") do={
    :local p [:tostr ($x->"port")]
    :if ([:typeof ($ports->$p)] = "nothing") do={ $cfmWarn ({%SYS008 nm=$nm p=$p%}) } else={
      :local st "normal"
      :onerror e in={ :if ([:tostr [$cfmFGet ($cfmDir . "/port-" . $nm . ".txt")]] = "alt") do={ :set st "alt" } } do={}
      :set ($psw->$nm) ({"port"=$p;"normal"=($ports->$p);"alt"=[:tostr ($x->"alt")];"st"=$st;"button"=[:tostr ($x->"button")]})
      :if ($st = "alt") do={ :set ($ports->$p) [:tostr ($x->"alt")] }
    }
  }
}
# for later roles (switch: DHCP snooping trusts the trunks)
:global cfmPortMap; :set cfmPortMap $ports

# --- Isolated VLANs (DP3.1): isolate="yes" in vlans.rsc ---
# Clients of an isolated VLAN only reach the gateway (addresses of the routers in the VLAN and everything outside their
# own network), broadcast (ARP, DHCP) and the exceptions from isolateAllow (names from leases.rsc or MAC addresses); no
# multicast between clients. Filtering happens at the ingress of the client ports (list cfm-iso): pure access ports of
# the VLAN - with hw=no, otherwise the bridge filter would not see the traffic in the switch chip - and Wi-Fi interfaces
# of isolated SSIDs (datapath interface-list, role ap). So a frame from client to client already ends at the device of
# the sender.
:local iso ({})
:foreach vid,v in=$cfmVlans do={ :if ([:tostr ($v->"isolate")] = "yes") do={ :set ($iso->$vid) 1 } }
# Ports that were isolated last (undo hw=no when they no longer are)
:local wasIso ({})
$cfmIndex "/interface/list/member"
:foreach k,id in=($cfmIdx->"/interface/list/member") do={ :if ([:pick $k 0 8] = "ilm:ISO:") do={ :set ($wasIso->[:pick $k 8 [:len $k]]) 1 } }
:if ([:len $iso] > 0) do={ $cfmEnsure m="/interface/list" k="il:ISO" n=({"name"="cfm-iso"}) p=({"name"="cfm-iso"}) }
:local hasHw false
:onerror e in={ :set hasHw ([:typeof ([/interface/bridge/port/get [:pick [/interface/bridge/port/find where !dynamic] 0]]->"hw")] != "nothing") } do={}
:local nIso 0
:local tagged ({}); :local untagged ({})
:local flap ({})
# Neighbor discovery (LLDP/MNDP/CDP) on all bridge ports + management VLAN: basis for $cfmLinks (DU1.1)
$cfmEnsure m="/interface/list" k="il:DISC" n=({"name"="DISC"}) p=({"name"="DISC"})
# Resolve profiles only once and read the Ethernet ports in one go (DG4.8): a switch has many ports with few different
# profiles
:local prC ({})
:local ethD ({})
:foreach e in=[/interface/ethernet/print as-value] do={ :set ($ethD->[:tostr ($e->"name")]) [:tostr ($e->"disabled")] }
:global cfmShowAll
:foreach p,spec in=$ports do={
  :local pr ($prC->[:tostr $spec])
  :if ([:typeof $pr] = "nothing") do={
    # Peer bond of an MLAG pair: all VLANs tagged, no untagged frames (MikroTik docs)
    :if ($spec = "*mlag-peer") do={ :set pr ({"tag"=[$cfmVids "*"];"untag"="";"bridge"=true;"edge"="auto";"disabled"=false;"frame"="admit-only-vlan-tagged"}) } else={ :set pr [$cfmProfile $spec] }
    :set ($prC->[:tostr $spec]) $pr
  }
  :if ($pr->"bridge") do={
    $cfmEnsure m="/interface/list/member" k=("ilm:DISC:" . $p) n=({"list"="DISC";"interface"=$p}) p=({"list"="DISC";"interface"=$p})
    :local pv 1
    :if ([:len ($pr->"untag")] > 0) do={ :set pv [:tonum ($pr->"untag")] }
    :local bpdu "no"
    :if (($pr->"edge") = "yes") do={ :set bpdu "yes" }
    :local bpp ({"bridge"=$br;"interface"=$p;"pvid"=$pv;"frame-types"=($pr->"frame");"ingress-filtering"="yes";"edge"=($pr->"edge");"bpdu-guard"=$bpdu})
    # pure access port of an isolated VLAN (DP3.1): client port, traffic through the CPU (bridge filter)
    :local isoP ([:len ($pr->"untag")] > 0 and [:typeof ($iso->[:tostr ($pr->"untag")])] != "nothing" and [:len [$cfmKeys ($pr->"tag")]] = 0)
    :if ($isoP) do={
      :set nIso ($nIso + 1)
      $cfmEnsure m="/interface/list/member" k=("ilm:ISO:" . $p) n=({"list"="cfm-iso";"interface"=$p}) p=({"list"="cfm-iso";"interface"=$p})
      :if ($hasHw) do={ :set ($bpp->"hw") "no" }
    } else={ :if ($hasHw and [:typeof ($wasIso->$p)] != "nothing") do={ :set ($bpp->"hw") "yes" } }
    # TODO 109: changes pvid or frame-types on a port with hw=yes, the switch chip may keep the old state (tagged
    # frames dropped, hAP be3 Media 7.25.2) - remember the port, it is restarted after the VLAN table
    :if ([:tostr ($bpp->"hw")] != "no") do={
      # only ports cfm already manages (in the index): the first apply after the takeover changes almost every port
      :local ob ($cfmIdx->"/interface/bridge/port"->("bp:" . $p))
      :if ([:typeof $ob] != "nothing") do={
        :onerror e in={
          :local og [/interface/bridge/port/get $ob]
          :local w ""
          :if ([:tonum ($og->"pvid")] != $pv) do={ :set w ("pvid " . ($og->"pvid") . "->" . $pv) }
          :if ([:tostr ($og->"frame-types")] != [:tostr ($pr->"frame")]) do={ :set w ($w . " frame-types " . ($og->"frame-types") . "->" . ($pr->"frame")) }
          :if ([:len $w] > 0 and [:tostr ($og->"hw")] ~ "^(true|yes)\$" and !($og->"disabled")) do={ :set ($flap->$p) $w }
        } do={}
      }
    }
    $cfmEnsure m="/interface/bridge/port" k=("bp:" . $p) n=({"interface"=$p}) p=$bpp
    :foreach vid,m in=($pr->"tag") do={
      :if ($m = 1) do={
        :if ([:typeof ($tagged->$vid)] != "array") do={ :set ($tagged->$vid) ({}) }
        :set ($tagged->$vid->$p) 1
      }
    }
    :local u ($pr->"untag")
    :if ([:len $u] > 0) do={
      :if ([:typeof ($untagged->$u)] != "array") do={ :set ($untagged->$u) ({}) }
      :set ($untagged->$u->$p) 1
    }
  } else={
    # Port explicitly NOT in the bridge (wan/off): remove foreign entries
    :foreach bid in=[/interface/bridge/port/find where interface=$p and !dynamic] do={
      :if (!([:tostr [/interface/bridge/port/get $bid comment]] ~ "^cfm")) do={
        :if ($cfmDry != true) do={ /interface/bridge/port/remove $bid }
        $cfmLog ({%SYS009 p=$p spec=$spec%})
      }
    }
  }
  :if ([:typeof ($ethD->$p)] != "nothing") do={
    :local dis "no"
    :if ($pr->"disabled") do={ :set dis "yes" }
    :if ($cfmShowAll = true or (($ethD->$p) = "true") != ($pr->"disabled")) do={ $cfmSet m="/interface/ethernet" n=({"name"=$p}) p=({"disabled"=$dis}) }
  }
}

# Filters of the isolated VLANs (DP3.1): feature module lib/base.iso.rsc (DG4.6), only where there can be client ports
# (access ports, Wi-Fi); otherwise an empty block (removes old rules)
:if ([:len $iso] > 0 and ($nIso > 0 or [$cfmHas "ap"] or [$cfmHas "capsman"] or [$cfmHas "manager"])) do={
  :set cfmCtx ({"iso"=$iso}); $cfmFeat "base.iso"
} else={ $cfmBlock m="/interface/bridge/filter" k="iso" l=({}) }

# --- Bridge VLAN table: derived from profiles ---
# Host file cpuVlans={177;...}: the bridge (CPU) stays tagged in these VLANs although the device is not a router - for
# VLAN interfaces of your own from the post.rsc or made by hand (existing device that still routes today). Without the
# entry these interfaces would lose their VLAN with the first apply.
:local cpuV ({})
:foreach x in=($cfmHost->"cpuVlans") do={ :set ($cpuV->[:tostr $x]) 1 }
:foreach vid,v in=$cfmVlans do={
  :local tg ({})
  :if ([:typeof ($tagged->$vid)] = "array") do={ :set tg ($tagged->$vid) }
  :if ($vid = $mv or ($isRouter and [:tostr ($v->"l3")] != "no") or ($isMgr and [:tostr ($v->"onboard")] = "yes") or [:typeof ($cpuV->$vid)] != "nothing") do={ :set ($tg->$br) 1 }
  :local ut ({})
  :if ([:typeof ($untagged->$vid)] = "array") do={ :set ut ($untagged->$vid) }
  :if (([:len $tg] + [:len $ut]) > 0) do={
    $cfmEnsure m="/interface/bridge/vlan" k=("bv:" . $vid) n=({"bridge"=$br;"vlan-ids"=[:tonum $vid]}) p=({"bridge"=$br;"vlan-ids"=[:tonum $vid];"tagged"=[$cfmKeys $tg];"untagged"=[$cfmKeys $ut]})
  }
}

# --- TODO 109: reload bridge ports with a changed pvid/frame-types into the switch chip (disable/enable) ---
#     Not the port of the management connection: the path to the manager and the gateway (MAC from the ARP
#     table, port from the bridge host table) only gets a warning. Unknown path (no entry found, not a manager):
#     warn only, restart nothing.
:if ([:len $flap] > 0) do={
  :local mp ({}); :local known $isMgr
  :local adr ({})
  :foreach a in=($cfmG->"managers") do={ :set ($adr->[:len $adr]) [:tostr $a] }
  :onerror e in={ :foreach r in=[/ip/route/find where dst-address="0.0.0.0/0" and active] do={ :set ($adr->[:len $adr]) [:tostr [/ip/route/get $r immediate-gw]] } } do={}
  :foreach a in=$adr do={
    :local ip $a
    :if ($ip ~ "%") do={ :set ip [:pick $ip 0 [:find $ip "%"]] }
    :onerror e in={
      :foreach i in=[/ip/arp/find where address=$ip and complete] do={
        :local mac [:tostr [/ip/arp/get $i mac-address]]
        :foreach h in=[/interface/bridge/host/find where mac-address=$mac and !local] do={
          :set ($mp->[:tostr [/interface/bridge/host/get $h on-interface]]) 1; :set known true
        }
      }
    } do={}
  }
  :foreach p,w in=$flap do={
    :if (!$known or [:typeof ($mp->$p)] != "nothing") do={
      $cfmWarn ({%SYS019 p=$p w=$w%})
    } else={
      :if ($cfmDry = true) do={ $cfmLog ({%SYS020 p=$p w=$w%}) } else={
        :onerror e in={
          /interface/bridge/port/disable [find where interface=$p and !dynamic]
          :delay 1s
          /interface/bridge/port/enable [find where interface=$p and !dynamic]
          $cfmLog ({%SYS018 p=$p w=$w%})
        } do={ /interface/bridge/port/enable [find where interface=$p and !dynamic]; $cfmWarn ({%SYS021 p=$p e=$e%}) }
      }
    }
  }
}

# --- Switchable ports (DP1.4): scripts cfm-port-<name>-normal/-alt/-toggle, optionally on the mode or reset button ---
# The scripts only switch this port (body lib/base.portsw.rsc, DG4.6), without an apply and without the manager - from
# the button as well. The apply computes the values per state here in advance; every apply writes them anew.
:local btn ""
:local btk ""
:global cfmPortBtn
:if ([:len $psw] > 0) do={
  :local body [$cfmBody "base.portsw"]
  :foreach nm,x in=$psw do={
    :local c ""
    :foreach s in={"normal";"alt"} do={
      :local sp [:tostr ($x->$s)]
      :local pr [$cfmProfile $sp]
      :local tl ""
      :foreach vid,m in=($pr->"tag") do={ :if ($m = 1) do={ :if ([:len $tl] > 0) do={ :set tl ($tl . ",") }; :set tl ($tl . $vid) } }
      :local u [:tostr ($pr->"untag")]
      :local pv 1
      :if ([:len $u] > 0) do={ :set pv [:tonum $u] }
      :local bg "no"
      :if (($pr->"edge") = "yes") do={ :set bg "yes" }
      :local isoP ([:len $u] > 0 and [:typeof ($iso->$u)] != "nothing" and [:len $tl] = 0)
      :if ([:len $c] > 0) do={ :set c ($c . ";") }
      :set c ($c . "\"" . $s . "\"={\"pv\"=" . $pv . ";\"ft\"=\"" . ($pr->"frame") . "\";\"ed\"=\"" . ($pr->"edge") . "\";\"bg\"=\"" . $bg . "\";\"tg\"=\"" . $tl . "\";\"ut\"=\"" . $u . "\";\"iso\"=" . [:tostr $isoP] . ";\"spec\"=\"" . $sp . "\"}")
    }
    :local sf ($cfmDir . "/port-" . $nm . ".txt")
    # Every change goes to the webhook from notify.url (DP1.4.1, e.g. Home Assistant updates the switch); the values end
    # up in the script text, quotation marks, backslash and $ are dropped
    :local san do={ :local o ""; :for i from=0 to=([:len $1] - 1) do={ :local ch [:pick $1 $i]; :if ($ch != "\"" and $ch != "\\" and $ch != "\$") do={ :set o ($o . $ch) } }; :return $o }
    :local nu [$san [:tostr ($cfmG->"notify"->"url")]]
    :local site [:tostr ($cfmG->"notify"->"site")]
    :if ([:len $site] = 0) do={ :set site [:tostr ($cfmG->"domain")] }
    :set site [$san $site]
    :foreach act in={"normal";"alt";"toggle"} do={
      :local src ({%SYS010 port=($x->"port") nm=$nm act=$act%})
      :set src ($src . ":local st \"" . $act . "\"\n:local nm \"" . $nm . "\"\n:local p \"" . ($x->"port") . "\"\n:local br \"" . $br . "\"\n:local sf \"" . $sf . "\"\n:local hw " . [:tostr $hasHw] . "\n:local c {" . $c . "}\n:local nu \"" . $nu . "\"\n:local site \"" . $site . "\"\n")
      :set src ($src . $body . "\n\$portsw st=\$st nm=\$nm p=\$p br=\$br sf=\$sf hw=\$hw c=\$c nu=\$nu site=\$site\n")
      $cfmEnsure m="/system/script" k=("sys:port-" . $nm . "-" . $act) n=({"name"=("cfm-port-" . $nm . "-" . $act)}) p=({"name"=("cfm-port-" . $nm . "-" . $act);"source"=$src;"policy"="ftp,read,write,test";"dont-require-permissions"="yes"})
    }
    :if (($x->"st") = "alt") do={ $cfmLog ({%SYS011 port=($x->"port") nm=$nm alt=($x->"alt")%}) }
    :if (($x->"button") = "mode" or ($x->"button") = "reset") do={ :set btn ("cfm-port-" . $nm . "-toggle"); :set cfmPortBtn ("/system script run " . $btn); :set btk ($x->"button") }
  }
}
# Delete state files of removed entries (their port already has its profile from ports again)
:foreach f in=[/file/find where name~("^" . $cfmDir . "/port-[a-z0-9]+\\.txt\$")] do={
  :local fn [/file/get $f name]
  :local nm [:pick $fn ([:len $cfmDir] + 6) ([:len $fn] - 4)]
  :if ([:typeof ($psw->$nm)] = "nothing") do={
    :if ($cfmDry != true) do={ /file/remove $f }
    $cfmLog ({%SYS012 nm=$nm%})
  }
}
# Button (button="mode" or "reset"): starts the toggle script; release buttons that are not used (any more) and were
# assigned by cfm. The reset button still resets when held while powering on (RouterBOOT), during operation it only
# starts the script. The menus are missing on devices without a button (CHR) - hence :parse, otherwise even loading
# would be a syntax error. on-event is code (not the script name as in the MikroTik docs), and a changed assignment only
# takes effect if hold-time is set along with it (hAP be³ Media, 7.25, 2026-11-06)
:foreach bk in={"mode";"reset"} do={
  :local mn ("/system routerboard " . $bk . "-button")
  :onerror e in={
    :local ev [[:parse (":return [:tostr [" . $mn . " get on-event]]")]]
    :local en [[:parse (":return [" . $mn . " get enabled]")]]
    :if ($btk = $bk and ($ev != $cfmPortBtn or !$en)) do={
      :if ($cfmDry != true) do={ :local f [:parse (":global cfmPortBtn; " . $mn . " set enabled=yes on-event=\$cfmPortBtn hold-time=0s..1m")]; $f }
      $cfmLog ({%SYS013 bk=$bk btn=$btn%})
    }
    :if ($btk != $bk and $ev ~ "cfm-port-") do={
      :if ($cfmDry != true) do={ :local f [:parse ($mn . " set enabled=no on-event=\"\"")]; $f }
      $cfmLog ({%SYS014 bk=$bk%})
    }
  } do={ :if ($btk = $bk) do={ $cfmWarn ({%SYS015 bk=$bk e=$e btn=$btn%}) } }
}

# --- Management: VLAN interface, IP, route, DNS ---
:local mn [$cfmNet $mv]
$cfmEnsure m="/interface/vlan" k=("vlan:" . $mv) n=[$cfmVlanKey $mv] p=({"name"=$mif;"interface"=$br;"vlan-id"=[:tonum $mv]}) x=($cfmVlans->$mv->"name")
$cfmEnsure m="/ip/address" k="ip:mgmt" n=({"interface"=$mif}) p=({"address"=(($cfmMf->"ip") . "/" . ($mn->"pfx"));"interface"=$mif})
# Host file gw/dns/ntp replace the management gateway and global values - for devices that are the management gateway
# themselves (otherwise default route, DNS and NTP point to themselves) or need an exit of their own (e.g. a cage
# network that goes to the internet directly through the internet router).
:if (!$isRouter) do={
  :local gw [:tostr ($mn->"gw")]
  :if ([:len [:tostr ($cfmHost->"gw")]] > 0) do={ :set gw [:tostr ($cfmHost->"gw")] }
  :local dns ($cfmG->"dns")
  :if ([:len [:tostr ($cfmHost->"dns")]] > 0) do={ :set dns ($cfmHost->"dns") }
  :local ntp ($cfmG->"ntp")
  :if ([:len [:tostr ($cfmHost->"ntp")]] > 0) do={ :set ntp ($cfmHost->"ntp") }
  $cfmEnsure m="/ip/route" k="rt:default" n=({"dst-address"="0.0.0.0/0";"gateway"=$gw}) p=({"dst-address"="0.0.0.0/0";"gateway"=$gw})
  # Own exit: answers to WireGuard peers (DR4.1) would otherwise go to this gateway, which does not know the WG network
  # -> WG network through the management gateway (with VRRP the VIP, DR4.2)
  :if ($gw != [:tostr ($mn->"gw")] and [:typeof $cfmWg] = "array" and [:len ($cfmWg->"peers")] > 0 and [:len [:tostr ($cfmWg->"net")]] > 0) do={
    $cfmEnsure m="/ip/route" k="rt:wg" p=({"dst-address"=[:tostr ($cfmWg->"net")];"gateway"=[:tostr ($mn->"gw")];"disabled"="no"})
  }
  # likewise the networks of coupled sites (DR4.3): through the management gateway to the routers that hold the tunnel -
  # only with a pubkey, before that the site is only prepared (DR4.3.1)
  :if ($gw != [:tostr ($mn->"gw")] and [:typeof $cfmWg] = "array" and [:len ($cfmWg->"sites")] > 0) do={
    :foreach sn,sd in=($cfmWg->"sites") do={
      :local i 0
      :if ([:len [:tostr ($sd->"pubkey")]] > 0) do={
        :foreach n in=($sd->"nets") do={
          $cfmEnsure m="/ip/route" k=("rt:site:" . $sn . ":" . $i) p=({"dst-address"=[:tostr $n];"gateway"=[:tostr ($mn->"gw")];"disabled"="no"})
          :set i ($i + 1)
        }
      }
    }
  }
  $cfmSet m="/ip/dns" p=({"servers"=$dns})
  $cfmSet m="/system/ntp/client" p=({"enabled"="yes";"servers"=$ntp})
}
$cfmEnsure m="/interface/list" k="il:MGMT" n=({"name"="MGMT"}) p=({"name"="MGMT"})
$cfmEnsure m="/interface/list/member" k="ilm:MGMT" n=({"list"="MGMT";"interface"=$mif}) p=({"list"="MGMT";"interface"=$mif})
$cfmEnsure m="/interface/list/member" k="ilm:DISC:mgmt" n=({"list"="DISC";"interface"=$mif}) p=({"list"="DISC";"interface"=$mif})
# All three protocols on all devices: Winbox only finds devices by MNDP. The input block of the receivers silently drops
# MNDP through bridge ports without an address (source 0.0.0.0) (DR2.5)
$cfmSet m="/ip/neighbor/discovery-settings" p=({"discover-interface-list"="DISC";"protocol"="cdp,lldp,mndp"})
$cfmSet m="/tool/mac-server" p=({"allowed-interface-list"="none"})
$cfmSet m="/tool/mac-server/mac-winbox" p=({"allowed-interface-list"="MGMT"})

# --- IP services: only those named in global.rsc, only from management networks ---
:local an ({})
:foreach vid,v in=$cfmVlans do={
  :if ((("," . ($cfmG->"mgmtAccess") . ",") ~ ("," . ($v->"zone") . ","))) do={
    :local nn [$cfmNet $vid]
    :if ([:len ($nn->"net")] > 0) do={ :set ($an->($nn->"net")) 1 }
  }
}
:foreach x in=($cfmG->"mgmtExtra") do={ :set ($an->$x) 1 }
# WireGuard peers (DR4.1) count as mgmt everywhere, not only when forwarded by the router - otherwise the firewall lets
# SSH/Winbox packets pass, but the service itself (own address list, independent of the firewall) rejects them.
:if ([:typeof $cfmWg] = "array" and [:len ($cfmWg->"peers")] > 0 and [:len [:tostr ($cfmWg->"net")]] > 0) do={
  :set ($an->[:tostr ($cfmWg->"net")]) 1
}
# Read access through the RouterOS API only on the CAPsMAN, on devices with a switchable port and on the managers
# (primary and backup: fleet state cfm-fleet, TODO 99), only for capsmanApi.from (DU2.1, e.g. Home Assistant: which
# client on which AP, switching a port DP1.4.1) - independent of services and the management networks. Group
# read,api,test, user (password by secret push from the vault, user.<name>; disabled until then), permission in
# local-input. If both go away (CAPsMAN moves, portSwitch removed), the GC cleans up.
:global cfmIsCapsman
:local capi ($cfmG->"capsmanApi")
:local capiOn false
:if ([:typeof $capi] = "array") do={ :if ([:len ($capi->"from")] > 0 and ([$cfmIsCapsman] or [:len $psw] > 0 or $isMgr)) do={ :set capiOn true } }
# "ssl"="yes" (DU2.1.1): api-ssl on sslPort (8729), 8728 only with "plain"="yes"; without ssl only 8728 as before.
# Certificate from tls, otherwise a self-signed cfm-api (below at the services)
:local capiSsl false
:local capiPlain true
:local capiSP ""
:if ($capiOn) do={
  :if ([:tostr ($capi->"ssl")] = "yes") do={
    :set capiSsl true
    :set capiPlain ([:tostr ($capi->"plain")] = "yes")
    :set capiSP [:tostr ($capi->"sslPort")]
    :if ([:len $capiSP] = 0) do={ :set capiSP "8729" }
  }
}
:if ($capiOn) do={
  :local au [:tostr ($capi->"user")]
  :if ([:len $au] = 0) do={ :set au "homeassistant" }
  :local ap ""
  :if ($capiPlain) do={
    :set ap [:tostr ($capi->"port")]
    :if ([:len $ap] = 0) do={ :set ap "8728" }
  }
  :if ($capiSsl) do={ :if ([:len $ap] > 0) do={ :set ap ($ap . "," . $capiSP) } else={ :set ap $capiSP } }
  $cfmEnsure m="/user/group" k="grp:api" n=({"name"="cfm-api"}) p=({"name"="cfm-api";"policy"="read,api,test"})
  # Newly created, the user has a random password and is off: request a secret push (SV 0, like SNMP)
  :if ([:len [/user/find where name=$au]] = 0 and $cfmDry != true) do={
    :onerror e in={ /ppp/secret/set [find where name="cfm:key"] comment="cfm-sys:key sv=0" } do={}
    $cfmLog ({%SYS016 au=$au%})
  }
  $cfmEnsure m="/user" k=("user:" . $au) n=({"name"=$au}) p=({"name"=$au;"group"="cfm-api"}) a=({"password"=[:rndstr length=40 from="abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"];"disabled"="yes"})
  :local fl ({})
  :foreach a in=($capi->"from") do={ :set ($fl->[:len $fl]) ({"chain"="local-input";"action"="accept";"protocol"="tcp";"dst-port"=$ap;"src-address"=$a}) }
  $cfmBlock m="/ip/firewall/filter" k="capi" l=$fl
}
# From RouterOS 7.24 on the field is called available-from, address is deprecated (warning when setting it, TODO 43);
# older versions only know address -> field name from the property array (ssh also exists as dynamic)
:local saf "address"
:onerror e in={
  :if ([:typeof ([/ip/service/get [:pick [find where name="ssh" and !dynamic] 0]]->"available-from")] != "nothing") do={ :set saf "available-from" }
} do={}
# reverse-proxy (RouterOS 7.2x) is on from the factory, port 443 without an address restriction (TODO 30); older
# versions do not know the service, $cfmSet then finds nothing.
# DNS self-service (DN3.2): on routers the networks of the zones from dns.rsc self.zones reach WebFig/REST in addition
# to the management networks (service www, without an entry in services on port 80) - for the bookmark cfm-DNS on their
# own gateway
:global cfmDns
:local selfN ({})
:if ($isRouter and [:typeof ($cfmDns->"self")] = "array") do={
  :foreach vid,v in=$cfmVlans do={
    :if ([:tostr ($v->"l3")] != "no" and [:len [:tostr ($v->"zone")]] > 0) do={
      :foreach z in=($cfmDns->"self"->"zones") do={
        :if ($z = ($v->"zone")) do={
          :local nn [$cfmNet $vid]
          :if ([:len ($nn->"net")] > 0) do={ :set ($selfN->($nn->"net")) 1 }
        }
      }
    }
  }
}
# over https (TODO 69, DN3.2.1): if the certificate carries the name from self.name, the zones get www-ssl instead of
# www
:global cfmSelfHttps
:local selfS false
:if ([:len $selfN] > 0) do={ :set selfS [$cfmSelfHttps] }
# Certificates (DS3.6): services with a certificate from tls, signer addresses (only on managers, SSH)
:local tls ($cfmG->"tls")
:local tlsSvc ({})
:local tlsFrom ({})
:if ([:typeof $tls] = "array" and [:len [:tostr ($tls->"signer")]] > 0) do={
  :local sl ($tls->"services")
  :if ([:typeof $sl] = "nothing") do={ :set sl {"www-ssl";"api-ssl"} }
  :foreach x in=$sl do={ :if ($x = "www-ssl" or $x = "api-ssl") do={ :set ($tlsSvc->$x) 1 } }
  :foreach x in=($tls->"from") do={
    :local a [:tostr $x]
    :if ([:typeof [:find $a "/"]] = "nil") do={ :set a ($a . "/32") }
    :set ($tlsFrom->[:len $tlsFrom]) $a
  }
}
:if ($isMgr and [:len $tlsFrom] > 0) do={
  :local fl ({})
  :foreach a in=$tlsFrom do={ :set ($fl->[:len $fl]) ({"chain"="local-input";"action"="accept";"protocol"="tcp";"dst-port"=[:tostr ($cfmG->"services"->"ssh")];"src-address"=$a}) }
  $cfmBlock m="/ip/firewall/filter" k="tlssign" l=$fl
}
# Leases from outside (DN1.3): SSH (rest=yes: www-ssl too) to the manager from lease.from (user cfm-lease,
# roles/manager.rsc)
:local leFrom ({})
:local leRest false
:if ([:typeof ($cfmG->"lease")] = "array") do={
  :set leRest ([:tostr ($cfmG->"lease"->"rest")] = "yes")
  :foreach x in=($cfmG->"lease"->"from") do={
    :local a [:tostr $x]
    :if ([:typeof [:find $a "/"]] = "nil") do={ :set a ($a . "/32") }
    :set ($leFrom->[:len $leFrom]) $a
  }
}
:if ($isMgr and [:len $leFrom] > 0) do={
  :local fl ({})
  :foreach a in=$leFrom do={
    :set ($fl->[:len $fl]) ({"chain"="local-input";"action"="accept";"protocol"="tcp";"dst-port"=[:tostr ($cfmG->"services"->"ssh")];"src-address"=$a})
    :if ($leRest and [:len [:tostr ($cfmG->"services"->"www-ssl")]] > 0) do={ :set ($fl->[:len $fl]) ({"chain"="local-input";"action"="accept";"protocol"="tcp";"dst-port"=[:tostr ($cfmG->"services"->"www-ssl")];"src-address"=$a}) }
  }
  $cfmBlock m="/ip/firewall/filter" k="lsext" l=$fl
}
# NetBox comparison (DT2.3): SSH to the manager from netbox.from as well (user cfm-netbox, roles/manager.rsc)
:local nbFrom ({})
:if ([:typeof ($cfmG->"netbox")] = "array") do={
  :foreach x in=($cfmG->"netbox"->"from") do={
    :local a [:tostr $x]
    :if ([:typeof [:find $a "/"]] = "nil") do={ :set a ($a . "/32") }
    :set ($nbFrom->[:len $nbFrom]) $a
  }
}
:if ($isMgr and [:len $nbFrom] > 0) do={
  :local fl ({})
  :foreach a in=$nbFrom do={ :set ($fl->[:len $fl]) ({"chain"="local-input";"action"="accept";"protocol"="tcp";"dst-port"=[:tostr ($cfmG->"services"->"ssh")];"src-address"=$a}) }
  $cfmBlock m="/ip/firewall/filter" k="nbread" l=$fl
}
# Self-signed certificate for api-ssl (DU2.1.1) as long as tls does not cover api-ssl: EC P-256 (~1 s even on small
# devices), 10 years, name = identity; Home Assistant checks it by fingerprint or not at all. Removed when not needed
:local caNeed ($capiSsl and [:typeof ($tlsSvc->"api-ssl")] = "nothing")
:local caId [/certificate/find where name="cfm-api"]
:if ($caNeed and [:len $caId] = 0) do={
  :if ($cfmDry = true) do={ $cfmLog ({%SYS022%}) } else={
    :onerror e in={
      # 7.26 calls the curve secp256r1 and warns about prime256v1, 7.25 only knows prime256v1. As a variable: a value that
      # RouterOS does not know would otherwise stop the import of the whole file
      :local cadd false
      :foreach cv in={"secp256r1";"prime256v1"} do={
        :if (!$cadd) do={
          :onerror e1 in={
            /certificate/add name="cfm-api" common-name=[/system/identity/get name] key-size=$cv days-valid=3650 key-usage=digital-signature,key-agreement,key-cert-sign,tls-server
            :set cadd true
          } do={ :if ($cv = "prime256v1") do={ :error $e1 } }
        }
      }
      /certificate/sign cfm-api
      /certificate/set cfm-api trusted=no
      $cfmLog ({%SYS023 fp=[/certificate/get cfm-api fingerprint]%})
    } do={
      $cfmLog ({%SYS024 e=$e%})
      :onerror e2 in={ /certificate/remove [find where name="cfm-api"] } do={}
    }
  }
}
:if (!$caNeed and [:len $caId] > 0 and $cfmDry != true) do={
  # detach the service first, otherwise RouterOS refuses to remove it
  :onerror e in={ /ip/service/set [find where name="api-ssl" and certificate="cfm-api"] certificate=none } do={}
  :onerror e in={ /certificate/remove $caId; $cfmLog ({%SYS025%}) } do={}
}
:foreach s in={"telnet";"ftp";"www";"www-ssl";"reverse-proxy";"api";"api-ssl";"ssh";"winbox"} do={
  :local port ($cfmG->"services"->$s)
  :local addr [$cfmKeys $an]
  :if ($s = "api" and $capiOn and $capiPlain and [:len $port] = 0) do={
    :set port ($capi->"port")
    :if ([:len [:tostr $port]] = 0) do={ :set port 8728 }
    :set addr ($capi->"from")
  }
  :if ($s = "api-ssl" and $capiSsl) do={
    :if ([:len $port] = 0) do={ :set port $capiSP; :set addr ({}) }
    :local aa ({}); :foreach x in=$addr do={ :set ($aa->$x) 1 }; :foreach x in=($capi->"from") do={ :set ($aa->$x) 1 }
    :set addr [$cfmKeys $aa]
  }
  :if (($s = "www" and [:len $selfN] > 0 and !$selfS) or ($s = "www-ssl" and $selfS)) do={
    :if ([:len $port] = 0) do={ :set port 80 }
    :local aa ({}); :foreach x in=$addr do={ :set ($aa->$x) 1 }; :foreach x,y in=$selfN do={ :set ($aa->$x) 1 }
    :set addr [$cfmKeys $aa]
  }
  # Signer of the certificates (DS3.6): SSH to the manager only from tls.from (user cfm-cert, roles/manager.rsc)
  :if ($s = "ssh" and $isMgr and ([:len $tlsFrom] + [:len $nbFrom] + [:len $leFrom]) > 0) do={
    :local aa ({}); :foreach x in=$addr do={ :set ($aa->$x) 1 }; :foreach x in=$tlsFrom do={ :set ($aa->$x) 1 }
    :foreach x in=$nbFrom do={ :set ($aa->$x) 1 }
    :foreach x in=$leFrom do={ :set ($aa->$x) 1 }
    :set addr [$cfmKeys $aa]
  }
  # Leases over REST (DN1.3): www-ssl on the manager also for lease.from
  :if ($s = "www-ssl" and $isMgr and $leRest and [:len $leFrom] > 0 and [:len $port] > 0) do={
    :local aa ({}); :foreach x in=$addr do={ :set ($aa->$x) 1 }; :foreach x in=$leFrom do={ :set ($aa->$x) 1 }
    :set addr [$cfmKeys $aa]
  }
  :if ([:len $port] > 0) do={
    :local sp ({"disabled"="no";"port"=$port})
    :set ($sp->$saf) $addr
    # Certificate from tls (DS3.6, lib/base.tls.rsc); none until it is there (the service does not listen then)
    :if ([:typeof ($tlsSvc->$s)] != "nothing") do={
      :if ([:len [/certificate/find where name="cfm-tls"]] > 0) do={ :set ($sp->"certificate") "cfm-tls" } else={ :set ($sp->"certificate") "none" }
    } else={
      :if ($s = "api-ssl" and $capiSsl) do={ :set ($sp->"certificate") "cfm-api" }
    }
    $cfmSet m="/ip/service" n=({"name"=$s;"dynamic"=false}) p=$sp
  } else={
    $cfmSet m="/ip/service" n=({"name"=$s;"dynamic"=false}) p=({"disabled"="yes"})
  }
}
$cfmSet m="/ip/ssh" p=({"strong-crypto"="yes";"host-key-type"="ed25519"})
# Host key check of the SSH client (RouterOS 7.25, on after a reset). Default: off as after an update - manifests are
# signed, the secret push checks the identity (DS1.4, DS1.5). With "sshHostKeys"="pin" (DS1.5.1): known-hosts for the
# addresses of the managers from the manifest ("mk"), check on; managers additionally trust the onboarding VLAN (first
# contact) and maintain the keys of the devices themselves ($cfmKhLocal, role manager)
:if ([:typeof ([/ip/ssh/get]->"known-hosts-validation")] != "nothing") do={
  :global cfmKhApply; :global cfmKhTrusted; :global cfmKhTsSet
  :local mk ($cfmMf->"mk")
  :if ([:tostr ($cfmG->"sshHostKeys")] = "pin" and [:typeof $mk] = "array" and [:len $mk] > 0) do={
    $cfmKhApply m=$mk t="m"
    :local ts ""
    :if ($isMgr) do={ :set ts [$cfmKhTrusted] }
    :if ([$cfmKhTsSet $ts]) do={ $cfmLog ({%SYS030 ts=$ts%}) }
    $cfmSet m="/ip/ssh" p=({"known-hosts-validation"="yes"})
  } else={
    :if ([:tostr ($cfmG->"sshHostKeys")] = "pin") do={ $cfmLog ({%SYS029%}) }
    $cfmSet m="/ip/ssh" p=({"known-hosts-validation"="no"})
    $cfmKhApply m=({}) t="m"
    :if ($isMgr) do={ $cfmKhApply m=({}) t="d"; $cfmKhTsSet "" }
  }
}

# --- Minimal firewall (DR2.2). Non-routers get an input block, routers have the zone firewall of the role router.
# Allowed: answers, ICMP, management networks (management network, mgmtAccess zones, mgmtExtra), on managers DHCP in the
# onboarding VLAN. Rules of your own belong into the chain local-input; the rest is logged with a limit (cfm-drop) and
# dropped. ---
:if (!$isRouter) do={
  :local fa $an
  :set ($fa->($mn->"net")) 1
  :foreach n,x in=$fa do={ $cfmEnsure m="/ip/firewall/address-list" k=("al:mgmt:" . $n) p=({"list"="cfm-mgmt";"address"=$n}) }
  :local r ({})
  :set ($r->[:len $r]) ({"chain"="input";"action"="accept";"connection-state"="established,related,untracked"})
  :set ($r->[:len $r]) ({"chain"="input";"action"="drop";"connection-state"="invalid"})
  :set ($r->[:len $r]) ({"chain"="input";"action"="accept";"protocol"="icmp"})
  # backup manager that has not been promoted: reject SSH of the devices (DS2.5.1), before the permission for the
  # management network
  :foreach x in=[$cfmBkSsh] do={ :set ($r->[:len $r]) $x }
  :set ($r->[:len $r]) ({"chain"="input";"action"="accept";"src-address-list"="cfm-mgmt"})
  # Manager: DHCP requests of the factory devices (broadcast). Not bound to an interface because only the role manager
  # creates the onboarding VLAN interface; the DHCP server only runs there.
  :if ($isMgr) do={
    :local ob false
    :foreach vid,v in=$cfmVlans do={ :if ([:tostr ($v->"onboard")] = "yes") do={ :set ob true } }
    :if ($ob) do={ :set ($r->[:len $r]) ({"chain"="input";"action"="accept";"protocol"="udp";"dst-port"="67"}) }
  }
  :set ($r->[:len $r]) ({"chain"="input";"action"="accept";"dst-address"="127.0.0.1"})
  :set ($r->[:len $r]) ({"chain"="input";"action"="jump";"jump-target"="local-input"})
  # Silently drop MNDP through bridge ports without an address (source 0.0.0.0), otherwise it fills the log: behind an
  # access port (e.g. the cards of a VM, DP1.2) it reaches every device in the VLAN (DR2.5)
  :set ($r->[:len $r]) ({"chain"="input";"action"="drop";"protocol"="udp";"dst-port"="5678";"src-address"="0.0.0.0"})
  # Likewise the DHCP discover of a client in the VLAN (source 0.0.0.0, broadcast): non-routers without a DHCP server
  # see it as soon as a device is plugged into a port with the management VLAN or a port switches over (DP1.4); managers
  # with onboarding already accept udp/67 above (DR2.5.1)
  :set ($r->[:len $r]) ({"chain"="input";"action"="drop";"protocol"="udp";"src-port"="68";"dst-port"="67";"src-address"="0.0.0.0"})
  :set ($r->[:len $r]) ({"chain"="input";"action"="log";"log-prefix"="cfm-drop";"limit"="10/1m,5:packet"})
  :set ($r->[:len $r]) ({"chain"="input";"action"="drop"})
  $cfmBlock m="/ip/firewall/filter" k="fwb" l=$r
}
# IPv6 on all devices: answers, ICMPv6, link-local from the management VLAN
:local r6 ({})
:set ($r6->[:len $r6]) ({"chain"="input";"action"="accept";"connection-state"="established,related,untracked"})
:set ($r6->[:len $r6]) ({"chain"="input";"action"="drop";"connection-state"="invalid"})
:set ($r6->[:len $r6]) ({"chain"="input";"action"="accept";"protocol"="icmpv6"})
:set ($r6->[:len $r6]) ({"chain"="input";"action"="accept";"src-address"="fe80::/10";"in-interface-list"="MGMT"})
:set ($r6->[:len $r6]) ({"chain"="input";"action"="jump";"jump-target"="local-input"})
# Silently drop MNDP neighbor discovery (UDP 5678 to ff02::1) from other VLANs, otherwise it fills the log
:set ($r6->[:len $r6]) ({"chain"="input";"action"="drop";"protocol"="udp";"dst-port"="5678"})
# other multicast with link scope (ff02::/16, e.g. UDP to ff02::1 every 10 min from a client) silently as well - ICMPv6
# (ND, MLD) is already accepted above, DHCPv6 of the router in fw6r before this (TODO 111)
:set ($r6->[:len $r6]) ({"chain"="input";"action"="drop";"dst-address"="ff02::/16"})
:set ($r6->[:len $r6]) ({"chain"="input";"action"="log";"log-prefix"="cfm-drop6";"limit"="10/1m,5:packet"})
:set ($r6->[:len $r6]) ({"chain"="input";"action"="drop"})
$cfmBlock m="/ipv6/firewall/filter" k="fw6" l=$r6

# --- Time & logging ---
$cfmSet m="/system/clock" p=({"time-zone-autodetect"="no";"time-zone-name"=($cfmG->"tz")})
:local sl [:tostr ($cfmG->"syslog")]
:if ([:len $sl] > 0) do={
  :local slp ({"name"="cfmremote";"target"="remote";"remote"=$sl})
  # Format (TODO 54): "syslog" = RFC header with facility daemon and severity from the topic (LibreNMS sorts by it),
  # "default" = RouterOS format. Only newer versions know remote-log-format
  :local slf [:tostr ($cfmG->"syslogFormat")]
  :if ([:len $slf] = 0) do={ :set slf "syslog" }
  :onerror e in={ :if ([:typeof ([/system/logging/action/get [find where name="remote" and default]]->"remote-log-format")] != "nothing") do={ :set ($slp->"remote-log-format") $slf } } do={}
  $cfmEnsure m="/system/logging/action" k="log:remote" n=({"name"="cfmremote"}) p=$slp
  # without $cfmEnsure (no "comment"): some RouterOS builds (seen on hAP AX², wifiwave2) reject /system/logging/add with
  # "comment" ("expected end of command") although the same call works on other hardware (e.g. CRS418).
  :foreach t in={"info";"warning";"error";"critical"} do={
    :local lid [/system/logging/find where action="cfmremote" and topics=$t]
    :if ([:len $lid] = 0 and $cfmDry != true) do={ /system/logging/add action="cfmremote" topics=$t }
  }
} else={
  # syslog empty: remove the entries while cfmremote still exists - the GC removes the action itself. If only the action
  # is deleted, the entries stay invalid, and find action="cfmremote" then also matches the default rules (RouterOS
  # 7.25)
  :if ([:len [/system/logging/action/find where name="cfmremote"]] > 0 and $cfmDry != true) do={
    /system/logging/remove [find where action="cfmremote"]
  }
}
# Wi-Fi debug log for measurements (DU3.5, TODO 96): global.rsc "wifiDebug"={"<device>"=<RAM lines>} - action cfmwdebug
# (RAM) and rule wireless,debug -> cfmwdebug, e.g. on the CAPsMAN: logins, rejections (access-list), drops, 802.11v. If
# the entry goes away, the role removes the rule while the action still exists (as with cfmremote) and the GC the
# action; the lines in RAM are gone then
:local wdl [:tostr ($cfmG->"wifiDebug"->[:tostr ($cfmMf->"name")])]
:if ([:len $wdl] > 0) do={
  $cfmEnsure m="/system/logging/action" k="log:wdebug" n=({"name"="cfmwdebug"}) p=({"name"="cfmwdebug";"target"="memory";"memory-lines"=[:tonum $wdl]})
  :if ([:len [/system/logging/find where action="cfmwdebug"]] = 0 and $cfmDry != true) do={ /system/logging/add action="cfmwdebug" topics="wireless,debug" }
} else={
  :if ([:len [/system/logging/action/find where name="cfmwdebug"]] > 0 and $cfmDry != true) do={
    /system/logging/remove [find where action="cfmwdebug"]
  }
}
# --- SNMPv3, read-only, for LibreNMS (TODO 54, DU4.3): feature module lib/base.snmp.rsc (DG4.6), only with snmp.from.
# Without snmp the GC removes the community, /snmp itself stays untouched ---
:local snmp ($cfmG->"snmp")
:if ([:typeof $snmp] = "array") do={ :if ([:len ($snmp->"from")] > 0) do={ $cfmFeat "base.snmp" } }
# --- Own DNS entries (DN3.3, dns.rsc records): feature module lib/base.dnsrec.rsc on routers and on every device with
# its own DNS server (allow-remote-requests, e.g. a cage from a post.rsc). Without them the GC cleans up ---
:if ([:len ($cfmDns->"records")] > 0) do={
  :local dsrv $isRouter
  :onerror e in={ :if ([/ip/dns/get allow-remote-requests]) do={ :set dsrv true } } do={}
  :if ($dsrv) do={ $cfmFeat "base.dnsrec" }
}

# RAM log without system,info (DU3.2): RouterOS logs every config change (for scripts including the source) and every
# login as system,info - a framework update would push out half of the 1000 lines of the manager. logMemory = topics of
# the rule info -> memory (RouterOS default "info"); syslog gets everything.
:global cfmStat
:local lm [:tostr ($cfmG->"logMemory")]
:if ([:len $lm] = 0) do={ :set lm "info,!system" }
:foreach id in=[/system/logging/find where action="memory"] do={
  :local t [/system/logging/get $id topics]
  :if ([:pick $t 0] = "info" and [:tostr $t] != [:tostr [:toarray $lm]]) do={
    $cfmRun "/system/logging/set" I=$id P=({"topics"=$lm})
    :set ($cfmStat->"set") (($cfmStat->"set") + 1)
    $cfmLog ({%SYS017 lm=$lm%})
  }
}

# --- Admin users (password + activation come by secret push) ---
:foreach u,grp in=($cfmG->"users") do={
  $cfmEnsure m="/user" k=("user:" . $u) n=({"name"=$u}) p=({"name"=$u;"group"=$grp}) a=({"password"=[:rndstr length=40 from="abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"];"disabled"="yes"})
}

# --- Personal admin SSH keys per user (TODO 19, DS3.3): work/authorized_keys.<user> in OpenSSH format is the complete
# target state of the keys of this user. Feature module lib/base.sshkeys.rsc (DG4.6), only if the file exists for a user
# from users - without a file the keys of a user stay untouched ---
:local akn 0
:foreach u,grp in=($cfmG->"users") do={ :onerror e in={ :if ([:len [$cfmFGet ($cfmDl . "/authorized_keys." . $u) p="name"]] > 0) do={ :set akn ($akn + 1) } } do={} }
:if ($akn > 0) do={ $cfmFeat "base.sshkeys" }

# --- Keep the cfm agent, its configuration and its schedulers up to date ---
:local ms ""
:foreach a in=($cfmG->"managers") do={ :set ms ($ms . ";\"" . $a . "\"") }
:local conf (":global cfmConf {\"mgrs\"={" . [:pick $ms 1 [:len $ms]] . "};\"path\"=\"" . ($cfmG->"mgrPath") . "\";\"user\"=\"cfmd-" . ($cfmMf->"name") . "\"}")
$cfmEnsure m="/system/script" k="sys:conf" n=({"name"="cfm-conf"}) p=({"name"="cfm-conf";"source"=$conf;"policy"="read"})
$cfmEnsure m="/system/script" k="sys:agent" n=({"name"="cfm-agent"}) p=({"name"="cfm-agent";"source"=[$cfmFGet ($cfmDl . "/lib/agent.rsc") must=yes];"policy"="ftp,reboot,read,write,policy,test,password,sensitive"})
$cfmEnsure m="/system/scheduler" k="sys:agent" n=({"name"="cfm-agent"}) p=({"name"="cfm-agent";"start-time"="startup";"interval"=($cfmG->"interval");"on-event"="/system script run cfm-agent";"disabled"="no"})
# With an interval, "startup" only runs after the first interval (7.24). Own boot scheduler, so that a device reports
# its status right after every reboot (update, rollback, power failure). The boot run is marked as "boot": if it finds
# no manager, the agent restarts the bridge ports (RouterOS peculiarity after a reboot, see agent.rsc)
:local bev ":delay 20s; :global cfmArg \"boot\"; /system script run cfm-agent"
$cfmEnsure m="/system/scheduler" k="sys:agent-boot" n=({"name"="cfm-agent-boot"}) p=({"name"="cfm-agent-boot";"start-time"="startup";"interval"="0s";"on-event"=$bev})

# --- Switch off the factory user admin (global adminUser="disable") as soon as at least one admin user of your own from
# users is active here – never before, otherwise you would lock yourself out ---
:global cfmAU; :set cfmAU [:tostr ($cfmG->"adminUser")]
:if ([:tostr ($cfmG->"adminUser")] = "disable" and [:typeof ($cfmG->"users"->"admin")] = "nothing") do={
  :local act 0
  :foreach u,g in=($cfmG->"users") do={
    :if ([:len [/user/find where name=$u and !disabled]] > 0) do={ :set act ($act + 1) }
  }
  :if ($act > 0) do={ $cfmSet m="/user" n=({"name"="admin"}) p=({"disabled"="yes"}) }
}

# --- Only the cfm CAPsMAN may answer in the management VLAN (DW1.5, TODO 26): a second CAPsMAN attracts fresh CAPs by
# discovery and hands out a foreign CA. Switch the service off on devices that are not the CAPsMAN (manifest field cm) –
# also after the role capsman has moved ---
:if (![$cfmIsCapsman]) do={
  :onerror e in={ $cfmSet m="/interface/wifi/capsman" p=({"enabled"="no"}) } do={}
}

# --- Update the RouterBOOT firmware automatically after RouterOS updates (missing on CHR/x86) ---
:onerror e in={ $cfmSet m="/system/routerboard/settings" p=({"auto-upgrade"="yes"}) } do={}

# --- last: arm VLAN filtering ---
# Host file bridgeFrames="admit-all": the bridge (CPU) keeps accepting untagged frames - only for existing devices with
# an address directly on the bridge (VLAN 1) that should stay.
:local bfr "admit-only-vlan-tagged"
:if ([:len [:tostr ($cfmHost->"bridgeFrames")]] > 0) do={ :set bfr [:tostr ($cfmHost->"bridgeFrames")] }
$cfmSet m="/interface/bridge" n=({"name"=$br}) p=({"vlan-filtering"="yes";"frame-types"=$bfr})
# MLAG only with VLAN filtering (peer port in the bridge menu since 7.22); primary = mlag-priority 50
:if ([:len $ml] > 0) do={
  :local mp ({"mlag-peer-port"=($ml->"peer");"mlag-priority"=128})
  :if ($ml->"primary") do={ :set ($mp->"mlag-priority") 50 }
  # from 7.25: LACP fallback and start delay, only if set in mlag.rsc
  :if ([:len ($ml->"fallback")] > 0 and [:typeof ($brc->"mlag-lacp-fallback")] != "nothing") do={ :set ($mp->"mlag-lacp-fallback") ($ml->"fallback") }
  :if ([:len ($ml->"initDelay")] > 0 and [:typeof ($brc->"mlag-init-delay")] != "nothing") do={ :set ($mp->"mlag-init-delay") ($ml->"initDelay") }
  $cfmSet m="/interface/bridge" n=({"name"=$br}) p=$mp
}
