# ============================================================
# Rolle base – gilt für ALLE Geräte, wird immer zuerst angewendet
#  Identität, Bridge + VLAN-Filtering, Port-Profile, MGMT-Zugang,
#  Dienste-Härtung, Zeit/Logging, Admin-Benutzer, cfm-Agent.
# ============================================================
:global cfmG; :global cfmVlans; :global cfmHost; :global cfmMf; :global cfmDl; :global cfmWg
:global cfmEnsure; :global cfmSet; :global cfmProfile; :global cfmNet; :global cfmKeys
:global cfmHas; :global cfmLog; :global cfmBlock; :global cfmDry
:global cfmIds; :global cfmRun; :global cfmIndex; :global cfmIdx; :global cfmVids; :global cfmMlagOf
:global cfmLeases; :global cfmMacUp; :global cfmVlanKey; :global cfmFeat; :global cfmCtx; :global cfmBkSsh

:local br "bridge"
:local mv [:tostr ($cfmG->"mgmtVlan")]
:local mif ("vlan" . $mv)
:local isRouter [$cfmHas "router"]
:local isMgr ([$cfmHas "manager"] or [$cfmHas "manager-backup"])

# --- Identität ---
$cfmSet m="/system/identity" p=({"name"=($cfmMf->"name")})

# --- Bridge (VLAN-Filtering wird erst am Ende aktiviert) ---
#     stp="none" (Hostfile) schaltet RSTP ab. Gedacht für Router/Manager in einer VM mit einer Karte
#     je VLAN: Deren Ports führen alle zum selben Netz, RSTP hielte das für eine Schleife und würde
#     Ports blockieren; die VM streute außerdem BPDUs in jedes dieser VLANs. Die Trennung leistet
#     dort das VLAN-Filtering. $cfmCheck warnt, wenn zwei Ports desselben Geräts im selben VLAN
#     liegen - dann wäre die Schleife echt (DP1.2).
# MLAG-Paar dieses Geräts (mlag.rsc, DP2.2): beide Knoten brauchen dieselbe STP-Priorität, stpPrio des
# Paars gilt deshalb vor der aus dem Hostfile
:local ml [$cfmMlagOf ($cfmMf->"name")]
:local stp [:tostr ($cfmHost->"stpPrio")]
:if ([:len [:tostr ($ml->"stp")]] > 0) do={ :set stp ($ml->"stp") }
:if ([:len $stp] = 0) do={ :set stp "0x8000" }
:local proto "rstp"
:if ([:tostr ($cfmHost->"stp")] = "none") do={ :set proto "none" }
# Ohne RSTP liefert RouterOS keine priority (nil) – sie zu setzen, erschiene bei jedem Apply als
# Änderung (TODO 27); die Priorität zählt dann ohnehin nicht
:local brp ({"name"=$br;"protocol-mode"=$proto;"priority"=$stp})
:if ($proto = "none") do={ :set brp ({"name"=$br;"protocol-mode"=$proto}) }
$cfmEnsure m="/interface/bridge" k="br" n=({"name"=$br}) p=$brp a=({"vlan-filtering"="no"})

# --- Bonds (DP2.1) und MLAG (DP2.2): Feature-Modul lib/base.bond.rsc (DG4.6), nur mit bonds im Hostfile oder als
#     Knoten eines Paars in mlag.rsc. Bonds, die es nicht mehr geben soll, entfernt die Rolle selbst und schon
#     hier, damit ihre Slaves unten bei den Ports wieder frei sind - auch ohne Modul (tools/upload-seed.sh lädt
#     es nur für Sites mit Bonds oder MLAG hoch) ---
:local brc ({})
:onerror e in={ :set brc [/interface/bridge/get [find where name=$br and !dynamic]] } do={}
:local hasMl ([:typeof ($brc->"mlag-peer-port")] != "nothing")
:if ([:len $ml] > 0 and !$hasMl) do={ :error {%SYS005%} }
:if ($hasMl and [:len $ml] = 0 and [:tostr ($brc->"mlag-peer-port")] != "none") do={ $cfmSet m="/interface/bridge" n=({"name"=$br}) p=({"mlag-peer-port"="none"}) }
# gewollte Bonds: aus dem Hostfile, dazu Peer- und MLAG-Bonds des Paars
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

# --- Ports nach Profil (portDefault gilt für alle nicht genannten Ethernet-Ports, nicht für Slaves) ---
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
# Umschaltbare Ports (DP1.4): Hostfile portSwitch={"<name>"={"port"=…;"alt"=<Profil>;"button"="mode"|"reset"}}. Steht in
# <cfm>/port-<name>.txt "alt" (schreiben die Skripte cfm-port-<name>-*), gilt das alt-Profil - ein Release
# schaltet nicht zurück. Ohne Datei bzw. mit "normal" das Profil aus ports/portDefault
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
# für spätere Rollen (switch: DHCP-Snooping vertraut den Trunks)
:global cfmPortMap; :set cfmPortMap $ports

# --- Isolierte VLANs (DP3.1): isolate="yes" in vlans.rsc ---
#     Clients eines isolierten VLANs erreichen nur das Gateway (Adressen der Router im VLAN und alles
#     außerhalb des eigenen Netzes), Broadcast (ARP, DHCP) und die Ausnahmen aus isolateAllow (Namen aus
#     leases.rsc oder MAC-Adressen); Multicast zwischen Clients nicht. Gefiltert wird am Eingang der
#     Client-Ports (Liste cfm-iso): reine Access-Ports des VLANs - mit hw=no, sonst sähe der Bridge-Filter
#     den Verkehr im Switch-Chip nicht - und WLAN-Interfaces isolierter SSIDs (Datapath interface-list,
#     Rolle ap). Ein Frame von Client zu Client endet damit schon am Gerät des Absenders.
:local iso ({})
:foreach vid,v in=$cfmVlans do={ :if ([:tostr ($v->"isolate")] = "yes") do={ :set ($iso->$vid) 1 } }
# Ports, die zuletzt isoliert waren (hw=no zurücknehmen, wenn sie es nicht mehr sind)
:local wasIso ({})
$cfmIndex "/interface/list/member"
:foreach k,id in=($cfmIdx->"/interface/list/member") do={ :if ([:pick $k 0 8] = "ilm:ISO:") do={ :set ($wasIso->[:pick $k 8 [:len $k]]) 1 } }
:if ([:len $iso] > 0) do={ $cfmEnsure m="/interface/list" k="il:ISO" n=({"name"="cfm-iso"}) p=({"name"="cfm-iso"}) }
:local hasHw false
:onerror e in={ :set hasHw ([:typeof ([/interface/bridge/port/get [:pick [/interface/bridge/port/find where !dynamic] 0]]->"hw")] != "nothing") } do={}
:local nIso 0
:local tagged ({}); :local untagged ({})
:local flap ({})
# Nachbarsuche (LLDP/MNDP/CDP) auf allen Bridge-Ports + MGMT-VLAN: Grundlage für $cfmLinks (DU1.1)
$cfmEnsure m="/interface/list" k="il:DISC" n=({"name"="DISC"}) p=({"name"="DISC"})
# Profile nur einmal auflösen und die Ethernet-Ports in einem Zug lesen (DG4.8): Ein Switch hat viele Ports mit
# wenigen verschiedenen Profilen
:local prC ({})
:local ethD ({})
:foreach e in=[/interface/ethernet/print as-value] do={ :set ($ethD->[:tostr ($e->"name")]) [:tostr ($e->"disabled")] }
:global cfmShowAll
:foreach p,spec in=$ports do={
  :local pr ($prC->[:tostr $spec])
  :if ([:typeof $pr] = "nothing") do={
    # Peer-Bond eines MLAG-Paars: alle VLANs getaggt, keine ungetaggten Frames (MikroTik-Doku)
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
    # reiner Access-Port eines isolierten VLANs (DP3.1): Client-Port, Verkehr über die CPU (Bridge-Filter)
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
    # Port ausdrücklich NICHT in der Bridge (wan/off): fremde Einträge entfernen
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

# Filter der isolierten VLANs (DP3.1): Feature-Modul lib/base.iso.rsc (DG4.6), nur wo Client-Ports sein können
# (Access-Ports, WLAN); sonst leerer Block (räumt alte Regeln weg)
:if ([:len $iso] > 0 and ($nIso > 0 or [$cfmHas "ap"] or [$cfmHas "capsman"] or [$cfmHas "manager"])) do={
  :set cfmCtx ({"iso"=$iso}); $cfmFeat "base.iso"
} else={ $cfmBlock m="/interface/bridge/filter" k="iso" l=({}) }

# --- Bridge-VLAN-Tabelle: aus Profilen abgeleitet ---
#     Hostfile cpuVlans={177;...}: die Bridge (CPU) bleibt in diesen VLANs getaggt, obwohl das Gerät
#     kein Router ist - für eigene VLAN-Interfaces aus der post.rsc oder von Hand (Bestandsgerät,
#     das heute noch routet). Ohne den Eintrag verlören diese Interfaces beim ersten Apply ihr VLAN.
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

# --- Umschaltbare Ports (DP1.4): Skripte cfm-port-<name>-normal/-alt/-toggle, optional am Mode- oder Reset-Taster ---
#     Die Skripte schalten nur diesen Port um (Rumpf lib/base.portsw.rsc, DG4.6), ohne Apply und ohne Manager -
#     auch vom Taster aus. Die Werte je Zustand rechnet der Apply hier vor; jeder Apply schreibt sie neu.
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
    # Jeder Wechsel geht an den Webhook aus notify.url (DP1.4.1, z.B. Home Assistant aktualisiert den Schalter);
    # die Werte landen im Skripttext, Anführungszeichen, Backslash und $ fallen weg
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
# Zustandsdateien entfernter Einträge löschen (ihr Port hat schon wieder sein Profil aus ports)
:foreach f in=[/file/find where name~("^" . $cfmDir . "/port-[a-z0-9]+\\.txt\$")] do={
  :local fn [/file/get $f name]
  :local nm [:pick $fn ([:len $cfmDir] + 6) ([:len $fn] - 4)]
  :if ([:typeof ($psw->$nm)] = "nothing") do={
    :if ($cfmDry != true) do={ /file/remove $f }
    $cfmLog ({%SYS012 nm=$nm%})
  }
}
# Taster (button="mode" bzw. "reset"): startet das toggle-Skript; nicht (mehr) belegte Taster mit cfm-Belegung wieder
# lösen. Der Reset-Taster setzt beim Einschalten weiter zurück (RouterBOOT), im Betrieb startet er nur das Skript.
# Die Menüs fehlen auf Geräten ohne Taster (CHR) - deshalb per :parse, sonst wäre schon das Laden ein Syntaxfehler.
# on-event ist Code (nicht der Skriptname wie in der MikroTik-Doku), und eine geänderte Belegung wirkt erst, wenn
# hold-time mitgesetzt wird (hAP be³ Media, 7.25, 2026-11-06)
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

# --- Management: VLAN-Interface, IP, Route, DNS ---
:local mn [$cfmNet $mv]
$cfmEnsure m="/interface/vlan" k=("vlan:" . $mv) n=[$cfmVlanKey $mv] p=({"name"=$mif;"interface"=$br;"vlan-id"=[:tonum $mv]}) x=($cfmVlans->$mv->"name")
$cfmEnsure m="/ip/address" k="ip:mgmt" n=({"interface"=$mif}) p=({"address"=(($cfmMf->"ip") . "/" . ($mn->"pfx"));"interface"=$mif})
# Hostfile gw/dns/ntp ersetzen MGMT-Gateway bzw. globale Werte - für Geräte, die selbst das
# MGMT-Gateway sind (sonst Default-Route, DNS und NTP auf sich selbst) oder einen eigenen Ausgang
# brauchen (z.B. ein Käfig-Netz, das direkt über den Internet-Router ins Internet geht).
:if (!$isRouter) do={
  :local gw [:tostr ($mn->"gw")]
  :if ([:len [:tostr ($cfmHost->"gw")]] > 0) do={ :set gw [:tostr ($cfmHost->"gw")] }
  :local dns ($cfmG->"dns")
  :if ([:len [:tostr ($cfmHost->"dns")]] > 0) do={ :set dns ($cfmHost->"dns") }
  :local ntp ($cfmG->"ntp")
  :if ([:len [:tostr ($cfmHost->"ntp")]] > 0) do={ :set ntp ($cfmHost->"ntp") }
  $cfmEnsure m="/ip/route" k="rt:default" n=({"dst-address"="0.0.0.0/0";"gateway"=$gw}) p=({"dst-address"="0.0.0.0/0";"gateway"=$gw})
  # Eigener Ausgang: Antworten an WireGuard-Peers (DR4.1) gingen sonst an diesen Gateway, der das
  # WG-Netz nicht kennt -> WG-Netz über das MGMT-Gateway (bei VRRP die VIP, DR4.2)
  :if ($gw != [:tostr ($mn->"gw")] and [:typeof $cfmWg] = "array" and [:len ($cfmWg->"peers")] > 0 and [:len [:tostr ($cfmWg->"net")]] > 0) do={
    $cfmEnsure m="/ip/route" k="rt:wg" p=({"dst-address"=[:tostr ($cfmWg->"net")];"gateway"=[:tostr ($mn->"gw")];"disabled"="no"})
  }
  # ebenso die Netze gekoppelter Standorte (DR4.3): über das MGMT-Gateway zu den Routern, die den Tunnel halten -
  # erst mit pubkey, vorher ist der Standort nur vorbereitet (DR4.3.1)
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
# Alle drei Protokolle auf allen Geräten: Winbox findet Geräte nur per MNDP. MNDP über Bridge-Ports
# ohne Adresse (Quelle 0.0.0.0) verwirft der input-Block der Empfänger still (DR2.5)
$cfmSet m="/ip/neighbor/discovery-settings" p=({"discover-interface-list"="DISC";"protocol"="cdp,lldp,mndp"})
$cfmSet m="/tool/mac-server" p=({"allowed-interface-list"="none"})
$cfmSet m="/tool/mac-server/mac-winbox" p=({"allowed-interface-list"="MGMT"})

# --- IP-Services: nur die in global.rsc genannten, nur aus Management-Netzen ---
:local an ({})
:foreach vid,v in=$cfmVlans do={
  :if ((("," . ($cfmG->"mgmtAccess") . ",") ~ ("," . ($v->"zone") . ","))) do={
    :local nn [$cfmNet $vid]
    :if ([:len ($nn->"net")] > 0) do={ :set ($an->($nn->"net")) 1 }
  }
}
:foreach x in=($cfmG->"mgmtExtra") do={ :set ($an->$x) 1 }
# WireGuard-Peers (DR4.1) zählen überall als mgmt, nicht nur beim Forwarding über den Router -
# sonst lässt zwar die Firewall SSH/Winbox-Pakete durch, aber der Dienst selbst (eigene
# Adressliste, unabhängig von der Firewall) weist sie zurück.
:if ([:typeof $cfmWg] = "array" and [:len ($cfmWg->"peers")] > 0 and [:len [:tostr ($cfmWg->"net")]] > 0) do={
  :set ($an->[:tostr ($cfmWg->"net")]) 1
}
# Lese-Zugang per RouterOS-API nur auf dem CAPsMAN, auf Geräten mit umschaltbarem Port und auf den Managern (Primary und
# Backup: Flottenzustand cfm-fleet, TODO 99), nur für capsmanApi.from
# (DU2.1, z.B. Home Assistant: welcher Client an welchem AP, Port umschalten DP1.4.1) - unabhängig von services und
# den Management-Netzen. Gruppe read,api,test, User (Passwort per Secret-Push aus dem Vault, user.<name>; bis dahin
# abgeschaltet), Freigabe in local-input. Entfällt beides (CAPsMAN zieht um, portSwitch entfernt), räumt die GC auf.
:global cfmIsCapsman
:local capi ($cfmG->"capsmanApi")
:local capiOn false
:if ([:typeof $capi] = "array") do={ :if ([:len ($capi->"from")] > 0 and ([$cfmIsCapsman] or [:len $psw] > 0 or $isMgr)) do={ :set capiOn true } }
# "ssl"="yes" (DU2.1.1): api-ssl auf sslPort (8729), 8728 nur noch mit "plain"="yes"; ohne ssl wie bisher nur 8728.
# Zertifikat aus tls, sonst ein selbstsigniertes cfm-api (unten bei den Diensten)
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
  # Neu angelegt trägt der User ein Zufallspasswort und ist aus: Secret-Push anfordern (SV 0, wie SNMP)
  :if ([:len [/user/find where name=$au]] = 0 and $cfmDry != true) do={
    :onerror e in={ /ppp/secret/set [find where name="cfm:key"] comment="cfm-sys:key sv=0" } do={}
    $cfmLog ({%SYS016 au=$au%})
  }
  $cfmEnsure m="/user" k=("user:" . $au) n=({"name"=$au}) p=({"name"=$au;"group"="cfm-api"}) a=({"password"=[:rndstr length=40 from="abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"];"disabled"="yes"})
  :local fl ({})
  :foreach a in=($capi->"from") do={ :set ($fl->[:len $fl]) ({"chain"="local-input";"action"="accept";"protocol"="tcp";"dst-port"=$ap;"src-address"=$a}) }
  $cfmBlock m="/ip/firewall/filter" k="capi" l=$fl
}
# Ab RouterOS 7.24 heißt das Feld available-from, address ist veraltet (Warnung beim Setzen, TODO 43);
# ältere Versionen kennen nur address -> Feldname aus dem Eigenschafts-Array (ssh gibt es auch dynamisch)
:local saf "address"
:onerror e in={
  :if ([:typeof ([/ip/service/get [:pick [find where name="ssh" and !dynamic] 0]]->"available-from")] != "nothing") do={ :set saf "available-from" }
} do={}
# reverse-proxy (RouterOS 7.2x) ist ab Werk an, Port 443 ohne Adressbeschränkung (TODO 30); ältere
# Versionen kennen den Dienst nicht, $cfmSet findet dann nichts
# DNS-Selbstbedienung (DN3.2): Auf Routern erreichen die Netze der Zonen aus dns.rsc self.zones WebFig/REST
# zusätzlich zu den Management-Netzen (Dienst www, ohne Eintrag in services auf Port 80) - für das Lesezeichen
# cfm-DNS am eigenen Gateway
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
# per https (TODO 69, DN3.2.1): trägt das Zertifikat den Namen aus self.name, bekommen die Zonen www-ssl statt www
:global cfmSelfHttps
:local selfS false
:if ([:len $selfN] > 0) do={ :set selfS [$cfmSelfHttps] }
# Zertifikate (DS3.6): Dienste mit Zertifikat aus tls, Signer-Adressen (nur auf Managern, SSH)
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
# Leases von außen (DN1.3): SSH (rest=yes: auch www-ssl) zum Manager von lease.from (User cfm-lease, roles/manager.rsc)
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
# NetBox-Abgleich (DT2.3): SSH zum Manager auch von netbox.from (User cfm-netbox, roles/manager.rsc)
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
# Selbstsigniertes Zertifikat für api-ssl (DU2.1.1), solange tls api-ssl nicht abdeckt: EC P-256 (~1 s auch auf
# kleinen Geräten), 10 Jahre, Name = Identity; Home Assistant prüft es per Fingerprint oder gar nicht. Ohne Bedarf weg
:local caNeed ($capiSsl and [:typeof ($tlsSvc->"api-ssl")] = "nothing")
:local caId [/certificate/find where name="cfm-api"]
:if ($caNeed and [:len $caId] = 0) do={
  :if ($cfmDry = true) do={ $cfmLog ({%SYS022%}) } else={
    :onerror e in={
      /certificate/add name="cfm-api" common-name=[/system/identity/get name] key-size=prime256v1 days-valid=3650 key-usage=digital-signature,key-agreement,key-cert-sign,tls-server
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
  # erst den Dienst lösen, sonst verweigert RouterOS das Entfernen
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
  # Signer der Zertifikate (DS3.6): SSH zum Manager nur von tls.from (User cfm-cert, roles/manager.rsc)
  :if ($s = "ssh" and $isMgr and ([:len $tlsFrom] + [:len $nbFrom] + [:len $leFrom]) > 0) do={
    :local aa ({}); :foreach x in=$addr do={ :set ($aa->$x) 1 }; :foreach x in=$tlsFrom do={ :set ($aa->$x) 1 }
    :foreach x in=$nbFrom do={ :set ($aa->$x) 1 }
    :foreach x in=$leFrom do={ :set ($aa->$x) 1 }
    :set addr [$cfmKeys $aa]
  }
  # Leases per REST (DN1.3): www-ssl am Manager auch für lease.from
  :if ($s = "www-ssl" and $isMgr and $leRest and [:len $leFrom] > 0 and [:len $port] > 0) do={
    :local aa ({}); :foreach x in=$addr do={ :set ($aa->$x) 1 }; :foreach x in=$leFrom do={ :set ($aa->$x) 1 }
    :set addr [$cfmKeys $aa]
  }
  :if ([:len $port] > 0) do={
    :local sp ({"disabled"="no";"port"=$port})
    :set ($sp->$saf) $addr
    # Zertifikat aus tls (DS3.6, lib/base.tls.rsc); bis es da ist, none (der Dienst lauscht dann nicht)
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
# Host-Key-Prüfung des SSH-Clients (RouterOS 7.25, nach Reset an). Standard: aus wie nach einem Update -
# Manifeste sind signiert, der Secret-Push prüft die Identität (DS1.4, DS1.5). Mit "sshHostKeys"="pin" (DS1.5.1):
# known-hosts für die Adressen der Manager aus dem Manifest ("mk"), Prüfung an; Manager vertrauen zusätzlich dem
# Onboarding-VLAN (erster Kontakt) und pflegen die Schlüssel der Geräte selbst ($cfmKhLocal, Rolle manager)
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

# --- Minimale Firewall (DR2.2). Nicht-Router bekommen einen input-Block, Router haben die
#     Zonen-Firewall der Rolle router. Erlaubt: Antworten, ICMP, Management-Netze (MGMT-Netz,
#     mgmtAccess-Zonen, mgmtExtra), auf Managern DHCP im Onboarding-VLAN. Eigene Regeln gehören
#     in die Chain local-input; der Rest wird begrenzt geloggt (cfm-drop) und verworfen. ---
:if (!$isRouter) do={
  :local fa $an
  :set ($fa->($mn->"net")) 1
  :foreach n,x in=$fa do={ $cfmEnsure m="/ip/firewall/address-list" k=("al:mgmt:" . $n) p=({"list"="cfm-mgmt";"address"=$n}) }
  :local r ({})
  :set ($r->[:len $r]) ({"chain"="input";"action"="accept";"connection-state"="established,related,untracked"})
  :set ($r->[:len $r]) ({"chain"="input";"action"="drop";"connection-state"="invalid"})
  :set ($r->[:len $r]) ({"chain"="input";"action"="accept";"protocol"="icmp"})
  # unbeförderter Backup-Manager: SSH der Geräte abweisen (DS2.5.1), vor der Freigabe des MGMT-Netzes
  :foreach x in=[$cfmBkSsh] do={ :set ($r->[:len $r]) $x }
  :set ($r->[:len $r]) ({"chain"="input";"action"="accept";"src-address-list"="cfm-mgmt"})
  # Manager: DHCP-Anfragen der Werksgeräte (Broadcast). Ohne Interface-Bindung, weil das
  # Onboarding-VLAN-Interface erst die Rolle manager anlegt; der DHCP-Server läuft nur dort.
  :if ($isMgr) do={
    :local ob false
    :foreach vid,v in=$cfmVlans do={ :if ([:tostr ($v->"onboard")] = "yes") do={ :set ob true } }
    :if ($ob) do={ :set ($r->[:len $r]) ({"chain"="input";"action"="accept";"protocol"="udp";"dst-port"="67"}) }
  }
  :set ($r->[:len $r]) ({"chain"="input";"action"="accept";"dst-address"="127.0.0.1"})
  :set ($r->[:len $r]) ({"chain"="input";"action"="jump";"jump-target"="local-input"})
  # MNDP über Bridge-Ports ohne Adresse (Quelle 0.0.0.0) still verwerfen, sonst füllt es das Log: Hinter
  # einem Access-Port (z.B. die Karten einer VM, DP1.2) erreicht es jedes Gerät im VLAN (DR2.5)
  :set ($r->[:len $r]) ({"chain"="input";"action"="drop";"protocol"="udp";"dst-port"="5678";"src-address"="0.0.0.0"})
  # DHCP-Discover eines Clients im VLAN (Quelle 0.0.0.0, Broadcast) ebenso: Nicht-Router ohne DHCP-Server sehen
  # ihn, sobald ein Gerät an einem Port mit MGMT-VLAN steckt oder ein Port umschaltet (DP1.4); Manager mit
  # Onboarding nehmen udp/67 schon oben an (DR2.5.1)
  :set ($r->[:len $r]) ({"chain"="input";"action"="drop";"protocol"="udp";"src-port"="68";"dst-port"="67";"src-address"="0.0.0.0"})
  :set ($r->[:len $r]) ({"chain"="input";"action"="log";"log-prefix"="cfm-drop";"limit"="10/1m,5:packet"})
  :set ($r->[:len $r]) ({"chain"="input";"action"="drop"})
  $cfmBlock m="/ip/firewall/filter" k="fwb" l=$r
}
# IPv6 auf allen Geräten (bis zum IPv6-Konzept): Antworten, ICMPv6, Link-Local aus dem MGMT-VLAN
:local r6 ({})
:set ($r6->[:len $r6]) ({"chain"="input";"action"="accept";"connection-state"="established,related,untracked"})
:set ($r6->[:len $r6]) ({"chain"="input";"action"="drop";"connection-state"="invalid"})
:set ($r6->[:len $r6]) ({"chain"="input";"action"="accept";"protocol"="icmpv6"})
:set ($r6->[:len $r6]) ({"chain"="input";"action"="accept";"src-address"="fe80::/10";"in-interface-list"="MGMT"})
:set ($r6->[:len $r6]) ({"chain"="input";"action"="jump";"jump-target"="local-input"})
# MNDP-Nachbarsuche (UDP 5678 an ff02::1) aus anderen VLANs still verwerfen, sonst füllt sie das Log
:set ($r6->[:len $r6]) ({"chain"="input";"action"="drop";"protocol"="udp";"dst-port"="5678"})
# übriger Multicast mit Link-Scope (ff02::/16, z.B. UDP an ff02::1 alle 10 min von einem Client) ebenso still -
# ICMPv6 (ND, MLD) ist oben schon angenommen, DHCPv6 des Routers in fw6r davor (TODO 111, Nutzer 2026-12-08)
:set ($r6->[:len $r6]) ({"chain"="input";"action"="drop";"dst-address"="ff02::/16"})
:set ($r6->[:len $r6]) ({"chain"="input";"action"="log";"log-prefix"="cfm-drop6";"limit"="10/1m,5:packet"})
:set ($r6->[:len $r6]) ({"chain"="input";"action"="drop"})
$cfmBlock m="/ipv6/firewall/filter" k="fw6" l=$r6

# --- Zeit & Logging ---
$cfmSet m="/system/clock" p=({"time-zone-autodetect"="no";"time-zone-name"=($cfmG->"tz")})
:local sl [:tostr ($cfmG->"syslog")]
:if ([:len $sl] > 0) do={
  :local slp ({"name"="cfmremote";"target"="remote";"remote"=$sl})
  # Format (TODO 54): "syslog" = RFC-Kopf mit Facility daemon und Schwere aus dem Topic (LibreNMS sortiert
  # danach), "default" = RouterOS-eigenes Format. remote-log-format kennen erst neuere Versionen
  :local slf [:tostr ($cfmG->"syslogFormat")]
  :if ([:len $slf] = 0) do={ :set slf "syslog" }
  :onerror e in={ :if ([:typeof ([/system/logging/action/get [find where name="remote" and default]]->"remote-log-format")] != "nothing") do={ :set ($slp->"remote-log-format") $slf } } do={}
  $cfmEnsure m="/system/logging/action" k="log:remote" n=({"name"="cfmremote"}) p=$slp
  # ohne $cfmEnsure (kein "comment"): manche RouterOS-Builds (beobachtet auf hAP AX²,
  # wifiwave2) lehnen /system/logging/add mit "comment" ab ("expected end of command"),
  # obwohl derselbe Aufruf auf anderer Hardware (z.B. CRS418) funktioniert.
  :foreach t in={"info";"warning";"error";"critical"} do={
    :local lid [/system/logging/find where action="cfmremote" and topics=$t]
    :if ([:len $lid] = 0 and $cfmDry != true) do={ /system/logging/add action="cfmremote" topics=$t }
  }
} else={
  # syslog leer: die Einträge entfernen, solange es cfmremote noch gibt - die Aktion selbst entfernt die GC.
  # Löscht man nur die Aktion, bleiben die Einträge ungültig stehen, und find action="cfmremote" trifft
  # danach auch die Standardregeln (RouterOS 7.25)
  :if ([:len [/system/logging/action/find where name="cfmremote"]] > 0 and $cfmDry != true) do={
    /system/logging/remove [find where action="cfmremote"]
  }
}
# WLAN-Debug-Log für Messungen (DU3.5, TODO 96): global.rsc "wifiDebug"={"<Gerät>"=<RAM-Zeilen>} - Aktion cfmwdebug
# (RAM) und Regel wireless,debug -> cfmwdebug, z.B. am CAPsMAN: Anmeldungen, Abweisungen (access-list), Abbrüche,
# 802.11v. Ersetzt den Handeintrag der Dauermessung. Entfällt der Eintrag, entfernt die Rolle die Regel, solange es
# die Aktion noch gibt (wie bei cfmremote), und die GC die Aktion; die Zeilen im RAM sind dann weg
:local wdl [:tostr ($cfmG->"wifiDebug"->[:tostr ($cfmMf->"name")])]
:if ([:len $wdl] > 0) do={
  $cfmEnsure m="/system/logging/action" k="log:wdebug" n=({"name"="cfmwdebug"}) p=({"name"="cfmwdebug";"target"="memory";"memory-lines"=[:tonum $wdl]})
  :if ([:len [/system/logging/find where action="cfmwdebug"]] = 0 and $cfmDry != true) do={ /system/logging/add action="cfmwdebug" topics="wireless,debug" }
} else={
  :if ([:len [/system/logging/action/find where name="cfmwdebug"]] > 0 and $cfmDry != true) do={
    /system/logging/remove [find where action="cfmwdebug"]
  }
}
# --- SNMPv3 nur lesend für LibreNMS (TODO 54, DU4.3): Feature-Modul lib/base.snmp.rsc (DG4.6), nur mit snmp.from.
#     Ohne snmp räumt die GC die Community weg, /snmp selbst bleibt unangetastet ---
:local snmp ($cfmG->"snmp")
:if ([:typeof $snmp] = "array") do={ :if ([:len ($snmp->"from")] > 0) do={ $cfmFeat "base.snmp" } }
# --- Eigene DNS-Einträge (DN3.3, dns.rsc records): Feature-Modul lib/base.dnsrec.rsc auf Routern und auf jedem
#     Gerät mit eigenem DNS-Server (allow-remote-requests, z.B. Käfig aus post.rsc). Ohne sie räumt die GC weg ---
:if ([:len ($cfmDns->"records")] > 0) do={
  :local dsrv $isRouter
  :onerror e in={ :if ([/ip/dns/get allow-remote-requests]) do={ :set dsrv true } } do={}
  :if ($dsrv) do={ $cfmFeat "base.dnsrec" }
}

# RAM-Log ohne system,info (DU3.2): RouterOS loggt jede Konfig-Änderung (bei Skripten samt Quelltext) und
# jede Anmeldung als system,info - ein Framework-Update verdrängte so die Hälfte der 1000 Zeilen des
# Managers. logMemory = Topics der Regel info -> memory (RouterOS-Standard "info"); Syslog bekommt alles.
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

# --- Admin-Benutzer (Passwort + Aktivierung kommen per Secret-Push) ---
:foreach u,grp in=($cfmG->"users") do={
  $cfmEnsure m="/user" k=("user:" . $u) n=({"name"=$u}) p=({"name"=$u;"group"=$grp}) a=({"password"=[:rndstr length=40 from="abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"];"disabled"="yes"})
}

# --- Persönliche Admin-SSH-Keys je User (TODO 19, DS3.3): work/authorized_keys.<user> im OpenSSH-Format ist der
#     vollständige Sollzustand der Keys dieses Users. Feature-Modul lib/base.sshkeys.rsc (DG4.6), nur wenn es
#     die Datei für einen User aus users gibt - ohne Datei bleiben die Keys eines Users unangetastet ---
:local akn 0
:foreach u,grp in=($cfmG->"users") do={ :onerror e in={ :if ([:len [$cfmFGet ($cfmDl . "/authorized_keys." . $u) p="name"]] > 0) do={ :set akn ($akn + 1) } } do={} }
:if ($akn > 0) do={ $cfmFeat "base.sshkeys" }

# --- cfm-Agent, Konfiguration und Scheduler aktuell halten ---
:local ms ""
:foreach a in=($cfmG->"managers") do={ :set ms ($ms . ";\"" . $a . "\"") }
:local conf (":global cfmConf {\"mgrs\"={" . [:pick $ms 1 [:len $ms]] . "};\"path\"=\"" . ($cfmG->"mgrPath") . "\";\"user\"=\"cfmd-" . ($cfmMf->"name") . "\"}")
$cfmEnsure m="/system/script" k="sys:conf" n=({"name"="cfm-conf"}) p=({"name"="cfm-conf";"source"=$conf;"policy"="read"})
$cfmEnsure m="/system/script" k="sys:agent" n=({"name"="cfm-agent"}) p=({"name"="cfm-agent";"source"=[$cfmFGet ($cfmDl . "/lib/agent.rsc") must=yes];"policy"="ftp,reboot,read,write,policy,test,password,sensitive"})
$cfmEnsure m="/system/scheduler" k="sys:agent" n=({"name"="cfm-agent"}) p=({"name"="cfm-agent";"start-time"="startup";"interval"=($cfmG->"interval");"on-event"="/system script run cfm-agent";"disabled"="no"})
# Mit Intervall läuft "startup" erst nach dem ersten Intervall (7.24). Eigener Boot-Scheduler,
# damit ein Gerät nach jedem Neustart (Update, Rollback, Stromausfall) gleich Status meldet.
# Der Boot-Lauf ist als "boot" gekennzeichnet: findet er keinen Manager, startet der Agent
# die Bridge-Ports neu (RouterOS-Eigenheit nach einem Neustart, siehe agent.rsc)
:local bev ":delay 20s; :global cfmArg \"boot\"; /system script run cfm-agent"
$cfmEnsure m="/system/scheduler" k="sys:agent-boot" n=({"name"="cfm-agent-boot"}) p=({"name"="cfm-agent-boot";"start-time"="startup";"interval"="0s";"on-event"=$bev})

# --- Werks-User admin abschalten (global adminUser="disable"), sobald hier mindestens ein
#     eigener Admin-User aus users aktiv ist – vorher nie, sonst droht Aussperren ---
:global cfmAU; :set cfmAU [:tostr ($cfmG->"adminUser")]
:if ([:tostr ($cfmG->"adminUser")] = "disable" and [:typeof ($cfmG->"users"->"admin")] = "nothing") do={
  :local act 0
  :foreach u,g in=($cfmG->"users") do={
    :if ([:len [/user/find where name=$u and !disabled]] > 0) do={ :set act ($act + 1) }
  }
  :if ($act > 0) do={ $cfmSet m="/user" n=({"name"="admin"}) p=({"disabled"="yes"}) }
}

# --- Nur der cfm-CAPsMAN darf im MGMT-VLAN antworten (DW1.5, TODO 26): Ein zweiter CAPsMAN lockt
#     frische CAPs per Discovery an und verteilt eine fremde CA. Auf Geräten, die nicht CAPsMAN sind
#     (Manifest-Feld cm), den Dienst abschalten – auch nach einem Umzug der Rolle capsman ---
:if (![$cfmIsCapsman]) do={
  :onerror e in={ $cfmSet m="/interface/wifi/capsman" p=({"enabled"="no"}) } do={}
}

# --- RouterBOOT-Firmware nach RouterOS-Updates automatisch nachziehen (fehlt auf CHR/x86) ---
:onerror e in={ $cfmSet m="/system/routerboard/settings" p=({"auto-upgrade"="yes"}) } do={}

# --- zuletzt: VLAN-Filtering scharf schalten ---
#     Hostfile bridgeFrames="admit-all": die Bridge (CPU) nimmt weiter ungetaggte Frames an - nur für
#     Bestandsgeräte mit einer Adresse direkt auf der Bridge (VLAN 1), die erhalten bleiben soll.
:local bfr "admit-only-vlan-tagged"
:if ([:len [:tostr ($cfmHost->"bridgeFrames")]] > 0) do={ :set bfr [:tostr ($cfmHost->"bridgeFrames")] }
$cfmSet m="/interface/bridge" n=({"name"=$br}) p=({"vlan-filtering"="yes";"frame-types"=$bfr})
# MLAG erst mit VLAN-Filtering (Peer-Port im Bridge-Menü seit 7.22); Primary = mlag-priority 50
:if ([:len $ml] > 0) do={
  :local mp ({"mlag-peer-port"=($ml->"peer");"mlag-priority"=128})
  :if ($ml->"primary") do={ :set ($mp->"mlag-priority") 50 }
  # ab 7.25: LACP-Fallback und Startverzögerung, nur wenn in mlag.rsc gesetzt
  :if ([:len ($ml->"fallback")] > 0 and [:typeof ($brc->"mlag-lacp-fallback")] != "nothing") do={ :set ($mp->"mlag-lacp-fallback") ($ml->"fallback") }
  :if ([:len ($ml->"initDelay")] > 0 and [:typeof ($brc->"mlag-init-delay")] != "nothing") do={ :set ($mp->"mlag-init-delay") ($ml->"initDelay") }
  $cfmSet m="/interface/bridge" n=({"name"=$br}) p=$mp
}
