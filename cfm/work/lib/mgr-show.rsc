# ============================================================
# cfm lib/mgr-show.rsc – Manager: effektive Konfiguration, Probelauf und Unterschiede (TODO 12, DU1.2)
#   $cfmShow host=<n> [ver=<N>] [objects=yes]
#     ohne objects: zusammengeführte Daten des Geräts aus work/ (ver=N: aus Release N) - Inventar,
#     Rollen, Hostfile, Ports mit aufgelösten Profilen, VLANs auf dem Gerät, WLAN-Anteil, Leases
#     objects=yes: Soll-Objekte per Probelauf auf dem Gerät (wie $cfmPlan: Stand work/, ohne post.rsc)
#   $cfmPlan host=<n> [from=<verz>] [role=<rollen>]
#     Probelauf: das Gerät zeigt, was ein Release von work/ ändern würde (DG3.4; aus mgr-check.rsc, 2026-11-30)
#   $cfmDiff [ver=<A>] [to=<B>|work]
#     Dateien, die sich zwischen zwei Ständen unterscheiden (Standard: letztes Release -> work/, also
#     "was ändert das nächste Release"), betroffene Geräte, für Datendateien die geänderten Zeilen
#   $cfmPerf [color=no]
#     je Gerät Messwerte des letzten Applys (Agent, Plan 1.0): Download+Sicherung, Import, freier RAM, cfm-Dateien
# ============================================================

:global cfmShow do={
  :global cfmLower
  :global cfmInvLoad; :global cfmLoadData; :global cfmMB; :global cfmRings; :global cfmEnrolled
  :global cfmFileEx; :global cfmG; :global cfmVlans; :global cfmHost; :global cfmProfile; :global cfmWifi
  :global cfmLeases; :global cfmNet; :global cfmPlan; :global cfmPad; :global cfmMlagOf; :global cfmVids; :global cfmHostName
  :if ([:len $host] = 0) do={ :error {%SHW001%} }
  :local hn [$cfmHostName $host]; :local host $hn
  :local d ([$cfmInvLoad]->$host)
  :if ([:typeof $d] != "array") do={ :error ({%MGR031 host=$host%}) }
  :if ($objects = "yes") do={ $cfmPlan host=$host show="yes"; :return "" }
  :local b [$cfmMB]
  :local v 0
  :if ([:len [:tostr $ver]] > 0) do={ :set v [:tonum $ver] }
  :local dir ($b . "/work")
  :if ($v > 0) do={ :set dir ($b . "/archive/v" . $v) }
  :if (![$cfmFileEx ($dir . "/global.rsc")]) do={ :error ({%NBX001 dir=$dir%}) }
  # hold=yes: Ein Apply auf diesem Gerät wartet, bis das Hostfile gelesen ist (cfmMgrData, $cfmLoadData)
  $cfmLoadData ver=$v hold="yes"
  :set cfmHost ({})
  :local hasHf [$cfmFileEx ($dir . "/hosts/" . [$cfmLower $host] . ".rsc")]
  :if ($hasHf) do={ [[:parse [/file/get ($dir . "/hosts/" . [$cfmLower $host] . ".rsc") contents]]] }
  :local rl ("," . [:tostr ($d->"role")] . ",")
  :local ring [:tostr ($d->"ring")]
  :if ([:len $ring] = 0) do={ :set ring "2" }
  :local en {%SHW057%}
  :if ([$cfmEnrolled $d]) do={ :set en {%SHW070%} }
  :local src "work/"
  :if ($v > 0) do={ :set src ("v" . $v) }
  :put ({%SHW002 host=$host src=$src role=[:tostr ($d->"role")] ring=$ring ring2=([$cfmRings]->("r" . $ring)) ip=[:tostr ($d->"ip")] serial=[:tostr ($d->"serial")] en=$en%})
  :if (!$hasHf) do={ :put {%SHW003%} }
  :foreach k,x in=$cfmHost do={ :if ($k != "ports" and $k != "portDefault") do={ :put ("  " . [$cfmPad $k 14] . [:tostr $x]) } }
  # --- Ports mit aufgelösten Profilen; VLANs sammeln ---
  :local vl ({})
  :local pl ({})
  :local def [:tostr ($cfmHost->"portDefault")]
  :if ([:len $def] > 0) do={ :set ($pl->{%SHW053%}) $def }
  :foreach p,spec in=($cfmHost->"ports") do={ :set ($pl->$p) $spec }
  # Bonds (DP2.1) und MLAG (DP2.2)
  :local hm [$cfmMlagOf $host]
  :if ([:len ($cfmHost->"bonds")] > 0 or [:len $hm] > 0) do={
    :put {%SHW004%}
    :foreach bn,bd in=($cfmHost->"bonds") do={
      :local md [:tostr ($bd->"mode")]
      :if ([:len $md] = 0) do={ :set md "802.3ad" }
      :put ("  " . [$cfmPad $bn 12] . {%SHW058 md=$md sl=[:tostr ($bd->"slaves")]%})
    }
    :if ([:len $hm] > 0) do={
      :local pri "secondary"
      :if ($hm->"primary") do={ :set pri "primary" }
      :put ({%SHW005 peer=[$cfmPad ($hm->"peer") 12] partner=($hm->"partner") pri=$pri peerSlaves=($hm->"peerSlaves")%})
      :set ($pl->($hm->"peer")) "*mlag-peer"
      :foreach bn,bd in=($hm->"bonds") do={
        :put ({%SHW006 bn=[$cfmPad $bn 12] id=($bd->"id") slaves=($bd->"slaves")%})
        :set ($pl->$bn) ($bd->"profile")
      }
    }
  }
  :put {%SHW007%}
  :foreach p,spec in=$pl do={
    :local t ""
    :onerror e in={
      :local pr
      :if ($spec = "*mlag-peer") do={ :set pr ({"tag"=[$cfmVids "*"];"untag"="";"bridge"=true;"edge"="auto";"disabled"=false;"frame"="admit-only-vlan-tagged"}) } else={ :set pr [$cfmProfile $spec] }
      :if (!($pr->"bridge")) do={ :set t {%SHW008%} } else={
        :local u [:tostr ($pr->"untag")]
        :if ([:len $u] > 0) do={ :set t ("untagged " . $u); :set ($vl->$u) {%ONB057%} }
        :local tl ""
        :foreach vid,m in=($pr->"tag") do={ :if ($m = 1) do={ :set tl ($tl . "," . $vid); :set ($vl->$vid) {%ONB057%} } }
        :if ([:len $tl] > 0) do={ :set t ($t . " tagged " . [:pick $tl 1 [:len $tl]]) }
        :set t ($t . " (" . ($pr->"frame") . ", edge " . ($pr->"edge") . ")")
      }
      :if ($pr->"disabled") do={ :set t ($t . {%SHW059%}) }
    } do={ :set t ({%SHW060 e=$e%}) }
    :put ("  " . [$cfmPad $p 12] . [$cfmPad $spec 14] . $t)
  }
  # --- VLANs auf dem Gerät (wie die Rolle base die Bridge-VLAN-Tabelle bildet) ---
  :local mv [:tostr ($cfmG->"mgmtVlan")]
  :set ($vl->$mv) "MGMT"
  :foreach x in=($cfmHost->"cpuVlans") do={ :set ($vl->[:tostr $x]) "cpuVlans" }
  :foreach vid,vv in=$cfmVlans do={
    :if ($rl ~ ",router," and [:tostr ($vv->"l3")] != "no") do={ :set ($vl->$vid) "router" }
    :if ($rl ~ ",manager" and [:tostr ($vv->"onboard")] = "yes") do={ :set ($vl->$vid) {%SHW009%} }
  }
  :put "VLANs"
  :foreach vid,why in=$vl do={
    :local vv ($cfmVlans->$vid)
    :local t ([$cfmPad $vid 6] . [$cfmPad [:tostr ($vv->"name")] 12] . [$cfmPad ({%SHW061 z=[:tostr ($vv->"zone")]%}) 16] . "(" . $why . ")")
    :if ([:tostr ($vv->"isolate")] = "yes") do={ :set t ({%SHW010 t=$t%}) }
    :if ($rl ~ ",router," and [:tostr ($vv->"l3")] != "no") do={
      :local nn [$cfmNet $vid]
      :if ([:len ($nn->"net")] > 0) do={ :set t ({%SHW011 t=$t net=($nn->"net") gw=[:tostr ($nn->"gw")]%}) }
      :if ([:len [:tostr ($vv->"dhcp")]] > 0) do={ :set t ($t . " DHCP " . ($vv->"dhcp")) }
      :if ([:len [:tostr ($vv->"dhcpGw")]] > 0) do={ :set t ({%SHW012 t=$t dhcpGw=($vv->"dhcpGw")%}) }
      :if ([:tostr ($vv->"ntp")] = "redirect") do={ :set t ({%SHW013 t=$t%}) }
      :local ar ($vv->"asymRouting")
      :if ([:typeof $ar] != "array") do={ :local a1 [:tostr $ar]; :set ar ({}); :if ([:len $a1] > 0) do={ :set ($ar->0) $a1 } }
      :foreach a in=$ar do={ :if ([:tostr $a] = "internet") do={ :set t ({%SHW015 t=$t%}) } else={ :set t ({%SHW014 t=$t a=[:tostr $a]%}) } }
      :if ([:len [:tostr ($vv->"limit")]] > 0) do={ :set t ($t . ", Limit " . ($vv->"limit")) }
      :if ([:len [:tostr ($vv->"limitClient")]] > 0) do={ :set t ($t . ", je Client " . ($vv->"limitClient")) }
    }
    :if ([:typeof $vv] != "array") do={ :set t ({%SHW016 t=$t%}) }
    :put ("  " . $t)
  }
  # --- Router: feste Leases, DNS-Namen (DN1.1) ---
  :if ($rl ~ ",router,") do={
    :local nl 0
    :foreach vid,ls in=$cfmLeases do={
      :local nn [$cfmNet $vid]
      :foreach ln,ld in=$ls do={
        :if ($nl = 0) do={ :put {%SHW017%} }
        :set nl ($nl + 1)
        :put ("  " . [$cfmPad $vid 6] . [$cfmPad $ln 20] . [$cfmPad [:tostr ($ld->"mac")] 19] . [:tostr (($nn->"addr") + [:tonum ($ld->"ip")])])
      }
    }
    :local nd 0
    :foreach hn,hd in=[$cfmInvLoad] do={ :if ([$cfmEnrolled $hd] and [:len [:tostr ($hd->"ip")]] > 0) do={ :set nd ($nd + 1) } }
    :put ({%SHW018 domain=[:tostr ($cfmG->"domain")] nd=$nd nl=$nl%})
    # dns.rsc (DN3.1)
    :global cfmDns
    :if ([:len $cfmDns] > 0) do={
      :local t ({%SHW019 servers=[:tostr ($cfmDns->"servers")] adlists=[:len ($cfmDns->"adlists")] allow=[:len ($cfmDns->"allow")]%})
      :foreach fd,fs in=($cfmDns->"forward") do={ :set t ($t . ", " . $fd . " -> " . [:tostr $fs]) }
      :local lm [:tonum ($cfmDns->"log"->"memory")]
      :if ([:typeof $lm] = "num" and $lm > 0) do={ :set t ({%SHW020 t=$t lm=$lm%}) }
      :if ([:tostr ($cfmDns->"log"->"syslog")] = "yes") do={ :set t ({%SHW021 t=$t%}) }
      :put $t
      # Selbstbedienung (DN3.2)
      :local ds ($cfmDns->"self")
      :if ([:len ($ds->"zones")] > 0) do={
        :local sh [:tostr ($ds->"hours")]; :if ([:len $sh] = 0) do={ :set sh "2" }
        :local su [:tostr ($ds->"user")]; :if ([:len $su] = 0) do={ :set su "dns" }
        :put ({%SHW022 zones=[:tostr ($ds->"zones")] su=$su sh=$sh deny=[:len ($ds->"deny")]%})
      }
    }
  }
  # --- Standortkopplung (DR4.3) und DynDNS (DR4.4), nur Router ---
  :global cfmWg; :global cfmJson
  :if ($rl ~ ",router," and [:typeof $cfmWg] = "array") do={
    :local sf ($cfmWg->"self")
    :local dd ($sf->"ddns")
    :if ([:len [:tostr ($dd->"type")]] > 0) do={
      :local t ("DynDNS (" . [:tostr ($dd->"type")] . "): " . [:tostr ($dd->"name")])
      :if ([:tostr ($dd->"type")] = "cloud") do={ :set t ({%SHW023 t=$t%}) }
      :put $t
    }
    :if ([:len ($cfmWg->"sites")] > 0) do={
      :local sp [:tostr ([$cfmJson ($b . "/meta/vault.dat")]->"wgsitepub")]
      :if ([:len $sp] = 0) do={ :set sp {%SHW024%} }
      :put ({%SHW025 sp=$sp%})
      :local wv ""
      :local wi [:tostr ($cfmHost->"wan"->"if")]
      :if ([:len [:tostr ($cfmHost->"routerId")]] > 0 and $wi ~ "^vlan[0-9]+\$") do={ :set wv [:pick $wi 4 [:len $wi]] }
      :local me ""
      :if ([:len $wv] > 0) do={ :set me [:tostr ([$cfmNet $wv]->"gw")] } else={
        :foreach vid,v in=$cfmVlans do={ :if (("vlan" . $vid) = $wi) do={ :set me [:tostr ([$cfmNet $vid]->"gw")] } }
        :if ([:len $me] = 0) do={ :set me [:tostr ($d->"ip")] }
      }
      :foreach sn,sd in=($cfmWg->"sites") do={
        :local sp2 [:tostr ($sd->"port")]; :if ([:len $sp2] = 0) do={ :set sp2 "13232" }
        :local t ({%SHW026 sn=[$cfmPad $sn 8] sn2=$sn sn3=$sn sp2=$sp2 endpoint=[:tostr ($sd->"endpoint")] nets=[:tostr ($sd->"nets")]%})
        :if ([:len [:tostr ($sd->"domain")]] > 0) do={ :set t ($t . {%SHW062 d=[:tostr ($sd->"domain")] dns=[:tostr ($sd->"dns")]%}) }
        :local viaWan ([:len [:tostr ($sd->"pubkey")]] = 0 and [:tostr ($sd->"via")] = "wan")
        :if ([:len [:tostr ($sd->"pubkey")]] = 0) do={ :if ($viaWan) do={ :set t ({%SHW071 t=$t%}) } else={ :set t ({%SHW027 t=$t%}) } }
        :put $t
        # Clients, deren Gateway der Internet-Router ist, brauchen dort Routen zu den Netzen des Standorts (Vorschlag);
        # nicht bei via=wan (DR4.3.2): Dort führt der Internet-Router die Netze noch selbst
        :if (!$viaWan) do={ :put ({%SHW028 nets=[:tostr ($sd->"nets")] me=$me sp2=$sp2 me2=$me%}) }
      }
    }
  }
  # --- WLAN ---
  :if ($rl ~ ",ap," or $rl ~ ",capsman,") do={
    :put "WLAN"
    :foreach k,s in=($cfmWifi->"ssids") do={
      :local t ({%SHW029 k=[$cfmPad $k 10] ssid=[$cfmPad [:tostr ($s->"ssid")] 18] vlan=[:tostr ($s->"vlan")] bands=[:tostr ($s->"bands")]%})
      :if ([:tostr ($s->"fallback")] = "yes") do={ :set t ($t . {%SHW063%}) }
      :put ("  " . $t)
    }
    :local pin ($cfmWifi->"radios"->$host)
    :if ([:typeof $pin] = "array") do={ :put ({%SHW030 pin=[:tostr $pin]%}) }
    :local tp ($cfmWifi->"txPower"->$host)
    :if ([:typeof $tp] = "array") do={ :put ({%SHW031 tp=[:tostr $tp]%}) }
  }
  :if ([$cfmFileEx ($dir . "/hosts/" . [$cfmLower $host] . ".post.rsc")]) do={ :put ({%SHW032 host=[$cfmLower $host]%}) }
  :global cfmMgrData; :set cfmMgrData 0
  :return ""
}

# Text -> Liste der Zeilen (ohne \r)
:global cfmDiffLines do={
  :local r ({})
  :local t [:tostr $1]
  :while ([:len $t] > 0) do={
    :local p [:find $t "\n"]
    :local l $t
    :if ([:typeof $p] = "nil") do={ :set t "" } else={ :set l [:pick $t 0 $p]; :set t [:pick $t ($p + 1) [:len $t]] }
    :if ([:len $l] > 0 and [:pick $l ([:len $l] - 1) [:len $l]] = "\r") do={ :set l [:pick $l 0 ([:len $l] - 1)] }
    :set ($r->[:len $r]) $l
  }
  :return $r
}

# Einen Abschnitt des Zeilenunterschieds ausgeben: $1 = Liste ({"-";Zeile}) / ({"+";Zeile}), a/b = erste Zeile alt/neu.
# Lange Zeilen zeigen 150 Zeichen; die k-te entfernte und die k-te neue Zeile beginnen gemeinsam ~30 Zeichen vor
# ihrer ersten Abweichung (sonst wäre eine Änderung hinten in der Zeile unsichtbar), "…" markiert Gekürztes
:global cfmDiffHunk do={
  :put ({%SHW054 a=$a b=$b%})
  :local h $1
  :local dl ({})
  :local al ({})
  :foreach x in=$h do={ :if (($x->0) = "-") do={ :set ($dl->[:len $dl]) ($x->1) } else={ :set ($al->[:len $al]) ($x->1) } }
  # Anfang je Paar: längster gemeinsamer Anfang per Halbierung
  :local off ({})
  :local np [:len $dl]
  :if ([:len $al] < $np) do={ :set np [:len $al] }
  :if ($np > 0) do={
    :for k from=0 to=($np - 1) do={
      :local x [:tostr ($dl->$k)]
      :local y [:tostr ($al->$k)]
      :local lo 0
      :local hi [:len $x]
      :if ([:len $y] < $hi) do={ :set hi [:len $y] }
      :while ($lo < $hi) do={
        :local m (($lo + $hi + 1) / 2)
        :if ([:pick $x 0 $m] = [:pick $y 0 $m]) do={ :set lo $m } else={ :set hi ($m - 1) }
      }
      :local o 0
      :if ($lo > 120 and ([:len $x] > 150 or [:len $y] > 150)) do={ :set o ($lo - 30) }
      :set ($off->$k) $o
    }
  }
  :local id 0
  :local ia 0
  :foreach x in=$h do={
    :local o 0
    :local t [:tostr ($x->1)]
    :if (($x->0) = "-") do={ :if ($id < $np) do={ :set o ($off->$id) }; :set id ($id + 1) } else={ :if ($ia < $np) do={ :set o ($off->$ia) }; :set ia ($ia + 1) }
    :local v [:pick $t $o ($o + 150)]
    :if ($o > 0) do={ :set v ("… " . $v) }
    :if ([:len $t] > ($o + 150)) do={ :set v ($v . " …") }
    :put ("  " . ($x->0) . " " . $v)
  }
}

# Zeilenunterschied zweier Texte ($1 alt, $2 neu) mit :put. Gemeinsamer Anfang und gemeinsames Ende
# fallen weg, dazwischen kürzeste Änderungsfolge per LCS (bis 40 000 Zellen), sonst ein Block alt/neu.
# "@@ Zeile A / B" = erste betroffene Zeile im alten / neuen Stand.
:global cfmDiffText do={
  :global cfmDiffLines; :global cfmDiffHunk
  :local a [$cfmDiffLines $1]
  :local b [$cfmDiffLines $2]
  :local na [:len $a]
  :local nb [:len $b]
  :local s 0
  :while ($s < $na and $s < $nb and ($a->$s) = ($b->$s)) do={ :set s ($s + 1) }
  :local ea $na
  :local eb $nb
  :while ($ea > $s and $eb > $s and ($a->($ea - 1)) = ($b->($eb - 1))) do={ :set ea ($ea - 1); :set eb ($eb - 1) }
  :local ma ($ea - $s)
  :local mb ($eb - $s)
  :if ($ma = 0 and $mb = 0) do={ :return false }
  :if ($ma = 0 or $mb = 0 or ($ma * $mb) > 40000) do={
    :local h ({})
    # :for mit from > to zählte rückwärts - nur laufen lassen, wenn es Zeilen gibt
    :if ($ea > $s) do={ :for i from=$s to=($ea - 1) do={ :set ($h->[:len $h]) ({"-";($a->$i)}) } }
    :if ($eb > $s) do={ :for j from=$s to=($eb - 1) do={ :set ($h->[:len $h]) ({"+";($b->$j)}) } }
    $cfmDiffHunk $h a=($s + 1) b=($s + 1)
    :return true
  }
  # L(i,j) = Länge der längsten gemeinsamen Folge von a[s+i..ea) und b[s+j..eb)
  :local L ({})
  :local zero ({})
  :for j from=0 to=$mb do={ :set ($zero->$j) 0 }
  :set ($L->$ma) $zero
  :for i from=($ma - 1) to=0 step=-1 do={
    :local row ({})
    :set ($row->$mb) 0
    :local nx ($L->($i + 1))
    :for j from=($mb - 1) to=0 step=-1 do={
      :if (($a->($s + $i)) = ($b->($s + $j))) do={ :set ($row->$j) (($nx->($j + 1)) + 1) } else={
        :local x ($nx->$j)
        :local y ($row->($j + 1))
        :if ($x >= $y) do={ :set ($row->$j) $x } else={ :set ($row->$j) $y }
      }
    }
    :set ($L->$i) $row
  }
  :local i 0
  :local j 0
  :local hl ({})
  :local ha 0
  :local hb 0
  :while ($i < $ma or $j < $mb) do={
    :local same false
    :if ($i < $ma and $j < $mb) do={ :if (($a->($s + $i)) = ($b->($s + $j))) do={ :set same true } }
    :if ($same) do={
      :if ([:len $hl] > 0) do={ $cfmDiffHunk $hl a=($ha + 1) b=($hb + 1); :set hl ({}) }
      :set i ($i + 1)
      :set j ($j + 1)
    } else={
      :if ([:len $hl] = 0) do={ :set ha ($s + $i); :set hb ($s + $j) }
      :local del false
      :if ($j >= $mb) do={ :set del true } else={
        :if ($i < $ma) do={ :if ((($L->($i + 1))->$j) >= (($L->$i)->($j + 1))) do={ :set del true } }
      }
      :if ($del) do={
        :set ($hl->[:len $hl]) ({"-";($a->($s + $i))})
        :set i ($i + 1)
      } else={
        :set ($hl->[:len $hl]) ({"+";($b->($s + $j))})
        :set j ($j + 1)
      }
    }
  }
  :if ([:len $hl] > 0) do={ $cfmDiffHunk $hl a=($ha + 1) b=($hb + 1) }
  :return true
}

:global cfmDiff do={
  :global cfmLower
  :global cfmMB; :global cfmRings; :global cfmJson; :global cfmInvLoad; :global cfmRead; :global cfmDiffText
  :local b [$cfmMB]
  :local va [:tostr $ver]
  :if ([:len $va] = 0) do={ :set va [:tostr ([$cfmRings]->"latest")] }
  :local vb [:tostr $to]
  :if ([:len $vb] = 0) do={ :set vb "work" }
  # Dateien eines Stands {Pfad=SHA-512}: Release aus index.dat, work/ frisch berechnet
  :local idx do={
    :global cfmJson
    :if ($v = "work") do={
      :local r ({})
      :foreach f in=[/file/find where name~("^" . $b . "/work/") and type!="directory"] do={
        :local n [/file/get $f name]
        :set ($r->[:pick $n ([:len $b] + 6) [:len $n]]) [:convert [/file/get $f contents] transform=sha512 to=hex]
      }
      :return $r
    }
    :return ([$cfmJson ($b . "/archive/v" . $v . "/index.dat")]->"files")
  }
  :local fa [$idx v=$va b=$b]
  :local fb [$idx v=$vb b=$b]
  :if ([:len $fa] = 0) do={ :error ({%SHW033 va=$va%}) }
  :if ([:len $fb] = 0) do={ :error ({%SHW034 vb=$vb%}) }
  :local pa ($b . "/archive/v" . $va)
  :if ($va = "work") do={ :set pa ($b . "/work") }
  :local pb ($b . "/archive/v" . $vb)
  :if ($vb = "work") do={ :set pb ($b . "/work") }
  :local la ("v" . $va)
  :if ($va = "work") do={ :set la "work/" }
  :local lb ("v" . $vb)
  :if ($vb = "work") do={ :set lb "work/" }
  :put ({%SHW035 la=$la lb=$lb%})
  :local ch ({})
  :foreach rel,h in=$fb do={
    :if ([:typeof ($fa->$rel)] = "nothing") do={ :set ($ch->$rel) {%SHW069%} } else={ :if (($fa->$rel) != $h) do={ :set ($ch->$rel) {%SHW036%} } }
  }
  :foreach rel,h in=$fa do={ :if ([:typeof ($fb->$rel)] = "nothing") do={ :set ($ch->$rel) {%SHW056%} } }
  :if ([:len $ch] = 0) do={ :put {%SHW037%}; :return false }
  :foreach rel,t in=$ch do={ :put ("  " . $t . ": " . $rel) }
  # betroffene Geräte - wie die Manifeste die Dateien zuordnen
  :local common {"global.rsc"=1;"vlans.rsc"=1;"profiles.rsc"=1;"wifi.rsc"=1;"wireguard.rsc"=1;"leases.rsc"=1;"mlag.rsc"=1;"dns.rsc"=1;"lib/lib.rsc"=1;"lib/agent.rsc"=1;"roles/base.rsc"=1}
  :local all false
  # authorized_keys.<user> (DS3.3): jedes Gerät mit diesem User; Feature-Module von base (DG4.6) alle
  :foreach rel,t in=$ch do={ :if ([:typeof ($common->$rel)] != "nothing" or $rel ~ "^authorized_keys\\." or $rel ~ "^lib/base\\.") do={ :set all true } }
  :if ($all) do={ :put {%SHW038%} } else={
    :local aff ""
    :foreach name,d in=[$cfmInvLoad] do={
      :local rl ("," . [:tostr ($d->"role")] . ",")
      :local hit false
      :foreach rel,t in=$ch do={
        :if ($rel = ("hosts/" . [$cfmLower $name] . ".rsc") or $rel = ("hosts/" . [$cfmLower $name] . ".post.rsc")) do={ :set hit true }
        :if ($rel ~ "^roles/") do={
          :local r [:pick $rel 6 ([:len $rel] - 4)]
          :if ($rl ~ ("," . $r . ",") or ($r = "manager" and $rl ~ ",manager-backup,")) do={ :set hit true }
        }
        :if ($rel ~ "^lib/mgr-" and $rl ~ ",manager") do={ :set hit true }
        :if ($rel = "lib/lib-wifi.rsc" and $rl ~ ",(ap|capsman|manager),") do={ :set hit true }
        # Feature-Module einer Rolle (DG4.6): lib/<Rolle>.<Feature>.rsc
        :if ($rel ~ "^lib/[a-z-]+\\.[a-z0-9-]+\\.rsc\$") do={
          :local fr [:pick $rel 4 [:find $rel "." 4]]
          :if ($rl ~ ("," . $fr . ",") or ($fr = "capsman" and $rl ~ ",manager,")) do={ :set hit true }
        }
        :if (($rel = "web/cfm-editor.js" and $rl ~ ",manager") or ($rel = "web/cfm-monitor.js" and $rl ~ ",(capsman|manager)") or ($rel = "web/cfm-dns.js" and $rl ~ ",router,")) do={ :set hit true }
      }
      :if ($hit) do={ :set aff ($aff . " " . $name) }
    }
    :if ([:len $aff] = 0) do={ :set aff {%SHW055%} }
    :put ({%SHW064 aff=$aff%})
  }
  # geänderte Zeilen der Datendateien (lib/ und roles/ nur als Datei)
  :foreach rel,t in=$ch do={
    :if ($rel ~ "^(global|vlans|profiles|wifi|wireguard|leases|mlag|dns)\\.rsc\$" or $rel ~ "^hosts/" or $rel ~ "^authorized_keys\\.") do={
      :put ""
      :put ($rel . ":")
      :local ta ""
      :local tb ""
      :if ($t != {%SHW069%}) do={ :set ta [$cfmRead ($pa . "/" . $rel)] }
      :if ($t != {%SHW056%}) do={ :set tb [$cfmRead ($pb . "/" . $rel)] }
      $cfmDiffText $ta $tb
    }
  }
  :return true
}

# ---------- Probelauf (DG3.4) ----------
# Schnappschuss von work/ nach plan/, signiertes Plan-Manifest für den Host; das Gerät führt
# die Rollen im Trockenlauf aus (cfmDry, *.post.rsc übersprungen) und schreibt die Änderungen
# nach cfm/out/plan.txt. Gestartet per :execute (ssh-exec bricht lange Befehle ab), das
# Ergebnis holt der Manager per SFTP ab und erkennt es an einer Kennung (id).
# from=<verzeichnis>: Schnappschuss aus <mgrPath>/<verzeichnis>/ statt work/ (ein vollständiger
# Stand wie work/, z.B. das Zielbild eines Umbaus), role=<rollen>: statt der Rollen aus dem Inventar.
# Beides wirkt nur auf diesen Probelauf; work/ und das Inventar bleiben unberührt.
:global cfmPlan do={
  :global cfmLower
  :global cfmMB; :global cfmInvLoad; :global cfmWrite; :global cfmExec; :global cfmManifests
  :global cfmCheck; :global cfmParseWork; :global cfmFileEx; :global cfmHostName
  :if ([:len $host] = 0) do={ :error {%SHW039%} }
  :local hn [$cfmHostName $host]; :local host $hn
  :local d ([$cfmInvLoad]->$host)
  :if ([:typeof $d] != "array") do={ :error ({%MGR031 host=$host%}) }
  :local b [$cfmMB]
  :local src "work"
  :if ([:len $from] > 0) do={
    :if (!($from ~ "^[A-Za-z0-9_-]+\$") or $from ~ "^(work|plan|archive|live|meta|state|pkg|out|dl)\$") do={ :error ({%SHW065 from=$from b=$b%}) }
    :if (![$cfmFileEx ($b . "/" . $from . "/lib/mgr-core.rsc")] or ![$cfmFileEx ($b . "/" . $from . "/global.rsc")]) do={ :error ({%SHW066 b=$b from=$from%}) }
    :set src $from
  }
  :if ([:len $role] > 0 and !($role ~ "^[a-z-]+(,[a-z-]+)*\$")) do={ :error ({%SHW068 role=$role%}) }
  :if ($src != "work" or [:len $role] > 0) do={
    :local rr [:tostr ($d->"role")]
    :if ([:len $role] > 0) do={ :set rr $role }
    :put ({%SHW067 b=$b src=$src rr=$rr%})
  }
  :local bad [$cfmParseWork dir=$src]
  :if ([:len $bad] > 0) do={ :error ({%SHW044 bad=$bad%}) }
  :local ck [$cfmCheck dir=$src quiet=yes]
  :foreach e in=($ck->"err") do={ :put ({%SHW045 e=$e%}) }
  :foreach w in=($ck->"warn") do={ :put ({%CHK062 w=$w%}) }
  # Schnappschuss work/ (bzw. from=) -> plan/: nur Geändertes schreiben (Flash), per /file/copy - das protokolliert im
  # Gegensatz zu /file/add den Inhalt nicht (TODO 71). Was es in der Quelle nicht mehr gibt, kommt weg
  :local have ({})
  :foreach f in=[/file/find where name~("^" . $b . "/plan/") and type!="directory"] do={ :set ($have->[/file/get $f name]) $f }
  :local idx ({})
  :foreach f in=[/file/find where name~("^" . $b . "/" . $src . "/") and type!="directory"] do={
    :local n [/file/get $f name]
    :local rel [:pick $n ([:len $b] + [:len $src] + 2) [:len $n]]
    :local c [/file/get $f contents]
    :local t ($b . "/plan/" . $rel)
    :local eq false
    :if ([:typeof ($have->$t)] != "nothing") do={ :onerror e in={ :set eq ([/file/get $t contents] = $c) } do={} }
    :if (!$eq) do={
      :onerror e in={ /file/remove [find where name=$t] } do={}
      :onerror e in={ /file/copy $f name=$t } do={ $cfmWrite $t $c }
    }
    :set ($have->$t)
    :set ($idx->$rel) [:convert $c transform=sha512 to=hex]
  }
  :foreach n,x in=$have do={ :if ($n != ($b . "/plan/index.dat") and !($n ~ "/plan/m/")) do={ :onerror e in={ /file/remove [find where name=$n] } do={} } }
  $cfmWrite ($b . "/plan/index.dat") [:serialize to=json ({"v"=0;"msg"="plan";"files"=$idx})]
  :if ([$cfmManifests plan=$host role=$role] = 0) do={ :error ({%SHW046 host=$host%}) }
  :local id [:rndstr length=12 from="0123456789abcdef"]
  # show=yes: alle Soll-Objekte statt der Änderungen ($cfmShow objects=yes, DU1.2)
  :local sh ""
  :if ($show = "yes") do={ :set sh ";\\\"show\\\"=\\\"yes\\\"" }
  # Läuft der Agent dort gerade (Takt, Apply), erst sein Ende abwarten: Ein zweiter Start bliebe ohne Ergebnis
  :local c (":execute \":local w 0; :while ([:len [/system/script/job/find where script=\\\"cfm-agent\\\"]] > 0 and \\\$w < 60) do={ :delay 1s; :set w (\\\$w + 1) }; :global cfmArg {\\\"mode\\\"=\\\"plan\\\";\\\"id\\\"=\\\"" . $id . "\\\"" . $sh . "}; /system script run cfm-agent\"")
  :local r [$cfmExec ip=($d->"ip") cmd=$c]
  :if (($r->"exit-code") != 0) do={ :error ({%SHW047 output=($r->"output")%}) }
  :put ({%SHW048 host=$host%})
  :local lf ($b . "/state/" . [$cfmLower $host] . "/plan.txt")
  :local got false
  :local i 0
  # zuerst dort, wo zuletzt der Status lag ($cfmCollect)
  :global cfmOutP
  :local ps ({"cfm-ram/out";"cfm/out"})
  :if ([:tostr ($cfmOutP->$host)] = "cfm/out") do={ :set ps ({"cfm/out";"cfm-ram/out"}) }
  :while (!$got and $i < 60) do={
    :delay 2s
    :set i ($i + 1)
    :foreach p in=$ps do={
      :if (!$got) do={
        :onerror e in={
          /tool/fetch url=("sftp://" . ($d->"ip") . "/" . $p . "/plan.txt") user="cfm" dst-path=$lf as-value
          :if ([:pick [/file/get [find where name=$lf] contents] 0 17] = ("# id=" . $id)) do={ :set got true }
        } do={}
      }
    }
  }
  :if (!$got) do={
    # Grund aus dem Log des Geräts
    :local le ""
    :onerror e in={
      :local r2 [$cfmExec ip=($d->"ip") cmd=(":local l [/log/find where topics~\"error\" and message~\"^cfm-\"]; :if ([:len \$l] > 0) do={ :put [/log/get [:pick \$l ([:len \$l] - 1)] message] }")]
      :set le [:tostr ($r2->"output")]
      :while ([:len $le] > 0 and [:pick $le ([:len $le] - 1)] ~ "[\r\n]") do={ :set le [:pick $le 0 ([:len $le] - 1)] }
    } do={}
    :if ([:len $le] > 0) do={ :error ({%SHW050 host=$host le=[:pick $le 0 200]%}) }
    :error {%SHW051%}
  }
  :local pc [/file/get [find where name=$lf] contents]
  # Warnungen des Routers, die $cfmCheck oben schon gemeldet hat, nicht noch einmal (TODO 111): Router-ID = Prüf-ID
  :local dup {"XST003"="CHK010";"RTR003"="CHK034";"RTR004"="CHK044";"RTR005"="CHK040";"WIF034"="CHK154"}
  :local seen ({})
  :foreach w in=($ck->"warn") do={ :if ([:tostr $w] ~ "^cfm-CHK[0-9][0-9][0-9]") do={ :set ($seen->[:pick $w 4 10]) true } }
  :local wp {%APL900%}
  :if ([:len $seen] > 0 and [:typeof [:find $pc $wp]] = "num") do={
    :local t $pc
    :set pc ""
    :while ([:len $t] > 0) do={
      :local p [:find $t "\n"]
      :local l $t
      :if ([:typeof $p] = "nil") do={ :set t "" } else={ :set l [:pick $t 0 $p]; :set t [:pick $t ($p + 1) [:len $t]] }
      :local keep true
      :if ([:pick $l 0 [:len $wp]] = $wp) do={
        :local cid ($dup->[:pick $l ([:len $wp] + 4) ([:len $wp] + 10)])
        :if ([:typeof $cid] = "str" and ($seen->$cid) = true) do={ :set keep false }
      }
      :if ($keep) do={ :set pc ($pc . $l . "\n") }
    }
  }
  :global cfmPutLines; $cfmPutLines $pc
  :if ($show = "yes" and [:typeof [:find $pc {%APL072%}]] = "nil") do={ :put ({%SHW052 host=$host%}) }
  :return ""
}

# ---------- Messwerte des letzten Applys je Gerät (Kompaktheit auf kleinen Geräten, Plan 1.0) ----------
:global cfmPerf do={
  :global cfmSt; :global cfmInvLoad; :global cfmJson; :global cfmMB; :global cfmPad; :global cfmHead; :global cfmEnrolled
  :local b [$cfmMB]
  :local inv [$cfmInvLoad]
  :local nw 10
  :foreach n,x in=$inv do={ :if ([:len $n] >= $nw) do={ :set nw ([:len $n] + 1) } }
  :put [$cfmHead ({({{%MGR050%};$nw});({{%SHW072%};22});({{%SHW073%};10});({{%SHW074%};10});({{%SHW075%};16});({{%SHW076%};0})}) color=$color]
  :foreach name,d in=$inv do={
    :if ([$cfmEnrolled $d]) do={
      :local s [$cfmSt $name]
      :local p ($s->"perf")
      :local m [:tostr ($s->"rb")]; :if ([:len $m] = 0) do={ :set m [:tostr ($s->"model")] }
      :if ([:typeof $p] = "array") do={
        :local ms do={ :local x [:tonum $1]; :return (($x / 1000) . "." . (($x % 1000) / 100) . " s") }
        :put ([$cfmPad $name $nw] . [$cfmPad [:pick $m 0 21] 22] . [$cfmPad [$ms ($p->"dl")] 10] . [$cfmPad [$ms ($p->"imp")] 10] . [$cfmPad (([:tonum ($p->"mf")] / 1048576) . "/" . ([:tonum ($p->"mt")] / 1048576) . " MB") 16] . ([:tonum ($p->"fb")] / 1024) . " KB")
      } else={ :put ([$cfmPad $name $nw] . [$cfmPad [:pick $m 0 21] 22] . {%SHW077%}) }
    }
  }
}
