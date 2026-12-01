# ============================================================
# cfm lib/mgr-scan5.rsc – Manager-Funktionen: Kanalvorschlag für 5 und 6 GHz (DW3.9) und DFS beim Scan (DW3.9.3)
#   $cfmScanPlan … (aufgerufen von $cfmWifiScan in lib/mgr-scan.rsc), Helfer $cfmScanBlk, $cfmScanGrid, $cfmScanOv5,
#   $cfmScanDfs, $cfmScanMon, $cfmScanWait, $cfmScanZero
#   Aus mgr-scan.rsc ausgelagert (2026-12-01, TODO 104): /file get liest nur ca. 60 KB (DM1.1).
#   (Übersicht aller Befehle: lib/mgr-core.rsc)
# ============================================================

# ---------- Vorschlag 5/6 GHz (TODO 93, DW3.9) ----------
# Block eines Kanals aus Scan oder monitor ("5700/ax/eeCe": je 20 MHz ein Buchstabe, C = Primärkanal) -> {unten;oben}
# in MHz; maßgeblich ist das Segment nur aus C/e - Zusätze wie "/D" (DFS) oder "/I" dahinter zählen nicht (TODO 95);
# ohne solches Segment 20 MHz um die Frequenz
:global cfmScanBlk do={
  # Zeichenweise statt :find mit Startposition (leere Segmente wie in "2412/ax/" liefen sonst endlos, Labor 19.11.)
  :local ch [:tostr $1]
  :local n [:len $ch]
  :local fq [:tonum [:pick $ch 0 [:find ($ch . "/") "/"]]]
  :local s ""
  :local g ""
  :local sn false
  :for i from=0 to=$n do={
    :local c "/"
    :if ($i < $n) do={ :set c [:pick $ch $i ($i + 1)] }
    :if ($c = "/") do={
      :if ($sn and $s = "" and [:len $g] > 0 and [:typeof [:find $g "C"]] = "num" and !($g ~ "[^Ce]")) do={ :set s $g }
      :set sn true
      :set g ""
    } else={ :set g ($g . $c) }
  }
  :if ([:len $s] = 0) do={ :return ({($fq - 10);($fq + 10)}) }
  :local ci [:find $s "C"]
  :local lo ($fq - 10 - (20 * $ci))
  :return ({$lo;($lo + (20 * [:len $s]))})
}
# Block zu Primärfrequenz $1 und Breite $2 (MHz) im Raster des Bands: 5 GHz ab Kanal 36 bzw. 149 (wie $cfmCheck),
# 6 GHz ab Kanal 1 (80 MHz: 1-13, 17-29 …; 160 MHz: 1-29, 33-61, 65-93)
:global cfmScanGrid do={
  :local f [:tonum $1]; :local w [:tonum $2]
  :if ($w <= 20) do={ :return ({($f - 10);($f + 10)}) }
  :local g ($w / 5)
  :if ($f >= 5925) do={
    :local c6 (($f - 5950) / 5)
    :local s6 (1 + ((($c6 - 1) / $g) * $g))
    :local l6 (5950 + (5 * $s6) - 10)
    :return ({$l6;($l6 + $w)})
  }
  :local ch (($f - 5000) / 5)
  :local base 36
  :if ($ch >= 149) do={ :set base 149 }
  :local st ($base + ((($ch - $base) / $g) * $g))
  :local lo (5000 + (5 * $st) - 10)
  :return ({$lo;($lo + $w)})
}
# Störanteil in Hundertsteln (Entscheidung A, 2026-11-17): ein Block nlo-nhi, der unseren Primärkanal (f ± 10 MHz)
# überdeckt, zählt voll (100), sonst die Hälfte des Anteils der überlappten MHz an unserem Block lo-hi
:global cfmScanOv5 do={
  :local pf [:tonum $f]; :local l1 [:tonum $lo]; :local h1 [:tonum $hi]; :local l2 [:tonum $nlo]; :local h2 [:tonum $nhi]
  :if ($l2 < ($pf + 10) and $h2 > ($pf - 10)) do={ :return 100 }
  :local a $l1
  :if ($l2 > $a) do={ :set a $l2 }
  :local z $h1
  :if ($h2 < $z) do={ :set z $h2 }
  :if ($z <= $a) do={ :return 0 }
  :return ((50 * ($z - $a)) / ($h1 - $l1))
}
# $cfmScanPlan sc= nb= aps= bd= inv= [all=yes] [pre=<cfmChLive vor dem Scan>] - aufgerufen von $cfmWifiScan für Band 5 und 6.
# Kandidaten je AP: (Primärfrequenz, Breite) - Primärfrequenzen aus dem Pool (channels), eine Liste in radios ersetzt
# ihn für diesen AP (ihr "/<Breite>" begrenzt die Breite), ein einzelner Pin kommt dazu; all=yes nimmt alle
# EU-Kanäle (5 GHz 36-64 und 100-140, 6 GHz die PSC-Kanäle) dazu. Breiten bis zur höchsten aus width. Zulässig nur
# ganze Blöcke in 5150-5350, 5470-5725 (EU, DW3.8) oder 5725-5850 (nur Pool-Kanäle), 6 GHz 5945-6425; dfs (DW3.10,
# je AP oder unter channels) 1min-cac lässt das Wetterradar (5600-5650) aus, no-cac alle DFS-Kanäle.
# Kosten in Hundertsteln eines fremden Netzes mit Gewicht 1 (Signal + 95 dB, wie bei 2,4 GHz):
#   fremde Netze  Gewicht x Störanteil ($cfmScanOv5) mit ihrem Block aus dem Scan
#   eigene APs    doppeltes Gewicht, die sich hören (in beiden Richtungen gezählt)
#   DFS           nur an APs mit lokalem Fallback (Rolle ap; der CAPsMAN funkt ohne Fallback): 20, Wetterradar 60
#   Leistung      3 je dB unter der besten Möglichkeit des AP; EU-Grenze je Teilband (23/30/14 dBm, 6 GHz 23),
#                 begrenzt durch txPower oder die gemessene Leistung, wenn sie unter der Grenze ihres Teilbands lag
#                 (dann ist das die Grenze des Radios)
#   Breite        Plan "breit": 20 je fehlender Verdopplung bis zur höchsten Breite (≈ ein fremdes Netz mit -75 dBm
#                 voll überlappend); Plan "robust": keine eigenen APs überlappend, Breite nur bei Gleichstand
# Suche (TODO 96): Start beim laufenden Plan, dann alle Kombinationen der je AP besten K Kandidaten aus verschiedenen
# Blöcken (höchstens ~2000 Pläne), dann Runden je AP über alle Kandidaten und je zwei APs über ihre 6 besten Blöcke.
:global cfmScanPlan do={
  :global cfmLoadData; :global cfmWifi; :global cfmScanW; :global cfmScanBlk; :global cfmScanGrid; :global cfmScanOv5
  :global cfmPad; :global cfmChLive
  :local own ($sc->"own")
  :onerror e in={ $cfmLoadData ver=0 } do={ :put ("wifi.rsc nicht ladbar - kein Vorschlag: " . $e); :return false }
  :local chs ($cfmWifi->"channels"->$bd)
  :if ([:typeof $chs] != "array") do={ :put ("kein Vorschlag: channels \"" . $bd . "\" fehlt in wifi.rsc"); :return true }
  :local wdt [:tostr ($chs->"width")]
  :local mw 20
  :foreach x in={40;80;160} do={ :if ($wdt ~ [:tostr $x]) do={ :set mw $x } }
  :local dbl do={ :local w [:tonum $1]; :if ($w >= 160) do={ :return 3 }; :if ($w >= 80) do={ :return 2 }; :if ($w >= 40) do={ :return 1 }; :return 0 }
  :local dmx [$dbl $mw]
  :local has do={ :foreach p in=$2 do={ :if ($p = [:tonum $1]) do={ :return true } }; :return false }
  :local tab do={ :local f [:tonum $1]; :if ($f >= 5925) do={ :return 23 }; :if ($f > 5725) do={ :return 14 }; :if ($f > 5400) do={ :return 30 }; :return 23 }
  :local sk [:tostr ($chs->"dfs")]
  :local pool ({})
  :foreach x in=[:toarray [:tostr ($chs->"freq")]] do={ :local n [:tonum $x]; :if ([:typeof $n] = "num") do={ :set ($pool->[:len $pool]) $n } }
  :local base ({})
  :foreach x in=$pool do={ :set ($base->[:len $base]) $x }
  :if ($all = "yes" or [:len $pool] = 0) do={
    :local eu ({})
    :if ($bd = "6") do={ :set eu {5975;6055;6135;6215;6295;6375} } else={
      :for c from=36 to=64 step=4 do={ :set ($eu->[:len $eu]) (5000 + (5 * $c)) }
      :for c from=100 to=140 step=4 do={ :set ($eu->[:len $eu]) (5000 + (5 * $c)) }
    }
    :foreach x in=$eu do={ :if (!([$has $x $base])) do={ :set ($base->[:len $base]) $x } }
  }
  # Kandidaten je AP: {f;w;unten;oben;fremd;dBm;dfs(0/1/2);DFS-Malus;Leistungs-Malus;Kosten breit;Kosten robust}
  :local apl ({})
  :local pwl ""
  :local cand ({})
  :foreach ap in=$aps do={
    :local rv [:tostr ($cfmWifi->"radios"->$ap->$bd)]
    :if ($rv = "off") do={ :put ("  " . $ap . ": radios \"" . $bd . "\"=off - nicht im Vorschlag") } else={
      :local rf $rv
      :local amw $mw
      # höchste erlaubte CAC (DW3.10): je AP, sonst unter channels
      :local ask [:tostr ($cfmWifi->"dfs"->$ap)]
      :if ([:len $ask] = 0) do={ :set ask $sk }
      :local sl [:find $rv "/"]
      :if ([:typeof $sl] = "num") do={ :set rf [:pick $rv 0 $sl] }
      :local pr ({})
      :if ([:typeof [:find $rf ","]] = "num") do={
        :foreach x in=[:toarray $rf] do={ :local n [:tonum $x]; :if ([:typeof $n] = "num") do={ :set ($pr->[:len $pr]) $n } }
        :if ([:typeof $sl] = "num") do={
          :local wn [:tonum [:pick $rv ($sl + 1) [:len $rv]]]
          :if ([:typeof $wn] = "num" and $wn < $amw) do={ :set amw $wn }
        }
      } else={
        :foreach x in=$base do={ :set ($pr->[:len $pr]) $x }
        :local n [:tonum $rf]
        :if ([:typeof $n] = "num") do={ :if (!([$has $n $pr])) do={ :set ($pr->[:len $pr]) $n } }
      }
      # Fallback: Rolle ap; ein AP, den das Inventar nicht kennt, zählt als AP
      :local isFb true
      :local d ($inv->$ap)
      :if ([:typeof $d] = "array") do={ :set isFb (("," . [:tostr ($d->"role")] . ",") ~ ",ap,") }
      # Leistungsgrenze des Radios als EIRP (TODO 96): monitor meldet tx-power am Anschluss, RouterOS hält
      # tx + Antennengewinn (g) unter der Grenze des Teilbands - auf 5745 z.B. 8 + 6 = 14. Grenze des Radios ist
      # tx + g nur, wenn das unter der EU-Grenze seines Teilbands lag; txPower (am Anschluss) + g begrenzt immer.
      # Ohne g (ältere Messung, 6 GHz) wie bisher tx allein - das unterschätzt Radios mit Antennengewinn
      :local cap 999
      :local mg [:tonum ($sc->"pw"->$ap->"g")]
      :if ([:typeof $mg] != "num") do={ :set mg 0 }
      :local tp [:tostr ($cfmWifi->"txPower"->$ap->$bd)]
      :local mt [:tonum ($sc->"pw"->$ap->"tx")]
      :local mf [:tonum ($sc->"pw"->$ap->"f")]
      :if ([:len $tp] > 0) do={ :set cap ([:tonum $tp] + $mg) } else={
        :if ([:typeof $mt] = "num" and [:typeof $mf] = "num") do={ :if (($mt + $mg) < ([$tab $mf] - 1)) do={ :set cap ($mt + $mg) } }
      }
      :local pl0 ""
      :if ([:typeof $mt] = "num" and [:typeof $mf] = "num") do={
        :set pl0 ($mf . ": " . $mt)
        :if ([:typeof [:tonum ($sc->"pw"->$ap->"g")]] = "num") do={ :set pl0 ($pl0 . "+" . $mg . "=" . ($mt + $mg) . " dBm") } else={ :set pl0 ($pl0 . " dBm ohne Antennengewinn") }
        :set pl0 ($pl0 . " (Grenze " . [$tab $mf] . ")")
      }
      :if ([:len $tp] > 0) do={ :set pl0 ($pl0 . ", txPower " . $tp) }
      :if ($cap < 999) do={ :set pl0 ($pl0 . " -> Radio höchstens " . $cap) }
      # an der Grenze gemessen: ob das Radio auf 5470-5725 (30 dBm) mehr kann, verrät RouterOS nicht (keine
      # Höchstleistung des Geräts) - angenommen ja; ein schwächeres Radio (hAP ax²: 18 dBm überall) per txPower begrenzen
      :if ($cap = 999 and $bd = "5" and [:typeof $mf] = "num") do={ :if ([$tab $mf] < 30) do={ :set pl0 ($pl0 . " - Reserve bis 30 angenommen, zählt 1 je dB (sonst txPower)") } }
      # gemessene (bewiesene) Leistung: Verlust darunter 3 je dB, nur angenommene Reserve darüber 1 je dB - sonst
      # schöbe jede Messung an der 23-dBm-Grenze alle APs auf DFS (7 dB x 3 = 21 > DFS 20, Labor 2026-11-20).
      # Ohne Messung zählt alles voll (wie bisher)
      :local pv 999
      :if ([:typeof $mt] = "num" and [:typeof $mf] = "num") do={ :set pv ($mt + $mg) }
      :if ($cap < 999) do={ :set pv $cap }
      :if ([:len $pl0] > 0) do={ :set pwl ($pwl . "\n  " . $ap . " " . $pl0) }
      :local cl ({})
      :local pmax 0
      :foreach f in=$pr do={
        :foreach w in={20;40;80;160} do={
          :if ($w <= $amw) do={
            :local bl [$cfmScanGrid $f $w]
            :local lo ($bl->0)
            :local hi ($bl->1)
            :local v false
            :if ($bd = "6") do={ :set v ($lo >= 5945 and $hi <= 6425) } else={
              :if (($lo >= 5150 and $hi <= 5350) or ($lo >= 5470 and $hi <= 5725)) do={ :set v true }
              :if ($lo >= 5725 and $hi <= 5850 and [$has $f $pool]) do={ :set v true }
            }
            :local dfs 0
            :if ($bd != "6" and $hi > 5250 and $lo < 5725) do={ :set dfs 1 }
            :if ($dfs = 1 and $lo < 5650 and $hi > 5600) do={ :set dfs 2 }
            :if ($ask = "no-cac" and $dfs > 0) do={ :set v false }
            :if ($ask = "1min-cac" and $dfs = 2) do={ :set v false }
            :if ($v) do={
              :local pw [$tab $f]
              :if ($cap < $pw) do={ :set pw $cap }
              :if ($pw > $pmax) do={ :set pmax $pw }
              :set ($cl->[:len $cl]) ({$f;$w;$lo;$hi;0;$pw;$dfs;0;0;0;0})
            }
          }
        }
      }
      :if ([:len $cl] = 0) do={ :put ("  " . $ap . ": keine zulässigen Kanäle (Pool/radios, dfs, EU-Grenzen) - nicht im Vorschlag") } else={
        :local nets ($sc->"aps"->$ap)
        :local c2 ({})
        :foreach c in=$cl do={
          :local fo 0
          :foreach n in=$nets do={
            :if ([:len [:tostr ($own->[:tostr ($n->0)])]] = 0) do={
              :local nl ($n->4)
              :local nh ($n->5)
              :if ([:typeof $nl] != "num" or [:typeof $nh] != "num") do={ :set nl (($n->2) - 10); :set nh (($n->2) + 10) }
              :set fo ($fo + ([$cfmScanW ($n->3)] * [$cfmScanOv5 f=($c->0) lo=($c->2) hi=($c->3) nlo=$nl nhi=$nh]))
            }
          }
          :local dm 0
          :if ($isFb and ($c->6) = 1) do={ :set dm 2000 }
          :if ($isFb and ($c->6) = 2) do={ :set dm 6000 }
          :local lp ($pmax - ($c->5))
          :local la 0
          :if ($pv < $pmax) do={
            :local hi $pv
            :if (($c->5) > $pv) do={ :set hi ($c->5) }
            :set la ($pmax - $hi)
            :set lp ($lp - $la)
          }
          :local pwc ((300 * $lp) + (100 * $la))
          :local dl ($dmx - [$dbl ($c->1)])
          :set ($c2->[:len $c2]) ({($c->0);($c->1);($c->2);($c->3);$fo;($c->5);($c->6);$dm;$pwc;($fo + $dm + $pwc + (2000 * $dl));($fo + $dm + $pwc + $dl)})
        }
        :set ($cand->[:len $apl]) $c2
        :set ($apl->[:len $apl]) $ap
      }
    }
  }
  :local na [:len $apl]
  :if ($na = 0) do={ :put "kein AP mit zulässigen Kanälen - kein Vorschlag"; :return true }
  # eigene APs, die sich hören: {i;j;doppeltes Gewicht}
  :local prs ({})
  :for i from=0 to=($na - 1) do={
    :for j from=0 to=($na - 1) do={
      :if ($i != $j) do={
        :local s ($nb->(($apl->$i) . "|" . ($apl->$j)))
        :if ([:typeof $s] = "num") do={ :set ($prs->[:len $prs]) ({$i;$j;(2 * [$cfmScanW $s])}) }
      }
    }
  }
  # Kosten eines Plans {AP-Index -> Kandidaten-Index} mit Spalte mi (9 breit, 10 robust) -> {Kosten;eigene überlappen}
  :local pcost do={
    :global cfmScanOv5
    # benannte Argumente kommen als Text an ("mi=9"), Listenindex braucht eine Zahl
    :local m [:tonum $mi]
    :local t 0
    :local ov false
    :for i from=0 to=([:len $pl] - 1) do={
      :local cl ($cand->$i)
      :local c ($cl->($pl->$i))
      :set t ($t + ($c->$m))
    }
    :foreach p in=$prs do={
      :local ca ($cand->($p->0))
      :local a ($ca->($pl->($p->0)))
      :local cc ($cand->($p->1))
      :local c ($cc->($pl->($p->1)))
      :if (($a->2) < ($c->3) and ($c->2) < ($a->3)) do={
        :set ov true
        :set t ($t + (($p->2) * [$cfmScanOv5 f=($a->0) lo=($a->2) hi=($a->3) nlo=($c->2) nhi=($c->3)]))
      }
    }
    :return ({$t;$ov})
  }
  :local srch do={
    :local na [:len $cand]
    :local m [:tonum $mi]
    :local rbb ([:tostr $rb] = "true")
    # je AP die k besten Kandidaten aus verschiedenen Blöcken (TODO 96: die besten waren oft derselbe Block mit
    # anderem Primärkanal - die Kombinationen sahen dann je AP nur einen Block und blieben im lokalen Minimum)
    :local topk do={
      :local m [:tonum $mi]
      :local us ({})
      :local ub ({})
      :local tl ({})
      :for t from=1 to=[:tonum $k] do={
        :local bi -1
        :local bv 0
        :foreach x,c in=$cl do={
          :if ([:typeof ($us->("k" . $x))] = "nothing" and [:typeof ($ub->("b" . ($c->2) . "-" . ($c->3)))] = "nothing") do={
            :if ($bi < 0 or ($c->$m) < $bv) do={ :set bi $x; :set bv ($c->$m) }
          }
        }
        :if ($bi >= 0) do={
          :local cb ($cl->$bi)
          :set ($us->("k" . $bi)) 1
          :set ($ub->("b" . ($cb->2) . "-" . ($cb->3))) 1
          :set ($tl->[:len $tl]) $bi
        }
      }
      :return $tl
    }
    :local K 1
    :local go true
    :while ($go) do={
      :local p 1
      :for i from=1 to=$na do={ :set p ($p * ($K + 1)) }
      :if ($p <= 2000 and $K < 99) do={ :set K ($K + 1) } else={ :set go false }
    }
    :local tops ({})
    :for i from=0 to=($na - 1) do={ :set ($tops->$i) [$topk cl=($cand->$i) mi=$mi k=$K] }
    :local tot 1
    :for i from=0 to=($na - 1) do={ :set tot ($tot * [:len ($tops->$i)]) }
    :local best ({})
    :local bt 0
    :local bo true
    :local have false
    # Startpunkt: der laufende Plan (st, Kandidaten-Index je AP) - der Vorschlag ist nie schlechter als er
    # (nur vollständig: ein AP ohne Kandidat fiele sonst als Lücke mit "nothing" hinein, Labor 2026-11-20)
    :if ([:typeof $st] = "array" and [:len $st] = $na) do={
      :local pl ({})
      :local ok true
      :for i from=0 to=($na - 1) do={
        :local v [:tonum ($st->$i)]
        :if ([:typeof $v] != "num") do={ :set ok false } else={ :if ([:typeof (($cand->$i)->$v)] != "array") do={ :set ok false } }
        :set ($pl->$i) $v
      }
      :if ($ok) do={
        :local r [$pc cand=$cand pl=$pl prs=$prs mi=$mi]
        :set have true; :set best $pl; :set bt ($r->0); :set bo ($r->1)
      }
    }
    :for x from=0 to=($tot - 1) do={
      :local pl ({})
      :local y $x
      :for i from=0 to=($na - 1) do={
        :local tl ($tops->$i)
        :local n [:len $tl]
        :set ($pl->$i) ($tl->($y % $n))
        :set y ($y / $n)
      }
      :local r [$pc cand=$cand pl=$pl prs=$prs mi=$mi]
      :local bet true
      :if ($have) do={
        :if ($rbb and (($r->1) != $bo)) do={ :set bet (!($r->1)) } else={ :set bet (($r->0) < $bt) }
      }
      :if ($bet) do={ :set have true; :set best $pl; :set bt ($r->0); :set bo ($r->1) }
    }
    # dann je AP alle Kandidaten bei festen übrigen (d), dazwischen je zwei APs zugleich ihre 6 besten Blöcke (p) -
    # ein Paar, das nur gemeinsam den Block tauscht, findet die Runde je AP nicht
    :local tp2 ({})
    :for i from=0 to=($na - 1) do={ :set ($tp2->$i) [$topk cl=($cand->$i) mi=$mi k=6] }
    :foreach ph in={"d";"d";"p";"d"} do={
      :if ($ph = "d") do={
        :for i from=0 to=($na - 1) do={
          :foreach k,c in=($cand->$i) do={
            :local pl ({})
            :foreach q,v in=$best do={ :set ($pl->$q) $v }
            :set ($pl->$i) $k
            :local r [$pc cand=$cand pl=$pl prs=$prs mi=$mi]
            :local bet false
            :if ($rbb and (($r->1) != $bo)) do={ :set bet (!($r->1)) } else={ :set bet (($r->0) < $bt) }
            :if ($bet) do={ :set best $pl; :set bt ($r->0); :set bo ($r->1) }
          }
        }
      }
      :if ($ph = "p" and $na > 1) do={
        :for i from=0 to=($na - 2) do={
          :for j from=($i + 1) to=($na - 1) do={
            :foreach a in=($tp2->$i) do={
              :foreach b in=($tp2->$j) do={
                :local pl ({})
                :foreach q,v in=$best do={ :set ($pl->$q) $v }
                :set ($pl->$i) $a
                :set ($pl->$j) $b
                :local r [$pc cand=$cand pl=$pl prs=$prs mi=$mi]
                :local bet false
                :if ($rbb and (($r->1) != $bo)) do={ :set bet (!($r->1)) } else={ :set bet (($r->0) < $bt) }
                :if ($bet) do={ :set best $pl; :set bt ($r->0); :set bo ($r->1) }
              }
            }
          }
        }
      }
    }
    :return ({$best;$bt;$bo})
  }
  :local ns ""
  :for i from=0 to=($na - 1) do={ :set ns ($ns . " " . ($apl->$i) . " " . [:len ($cand->$i)]) }
  :local dfo ""
  :if ($bd = "5") do={
    :set dfo $sk
    :if ([:len $dfo] = 0) do={ :set dfo "10min-cac (ohne Angabe)" }
    :foreach ap in=$aps do={ :local x [:tostr ($cfmWifi->"dfs"->$ap)]; :if ([:len $x] > 0 and $x != $sk) do={ :set dfo ($dfo . ", " . $ap . " " . $x) } }
    :set dfo (", dfs " . $dfo)
  }
  :put ("Kandidaten (Kanal/Breite) je AP:" . $ns . " - bis " . $mw . " MHz, Pool " . [:tostr ($chs->"freq")] . $dfo)
  :if ([:len $pwl] > 0) do={ :put ("Leistung vor dem Scan (am Anschluss + Antennengewinn = EIRP, dBm):" . $pwl) }
  # aktueller Stand: vom CAPsMAN vor dem Scan (pre=, TODO 95) bzw. live (data=yes), sonst monitor-Werte der Messung
  :local live $pre
  :if ([:typeof $live] != "array" or [:len $live] = 0) do={ :set live [$cfmChLive inv=$inv] }
  :local cur ({})
  :local cs ""
  :local cok true
  :for i from=0 to=($na - 1) do={
    :local ap ($apl->$i)
    :local c [:tostr ($live->($ap . "-" . $bd . "g"))]
    :if ([:len $c] = 0) do={ :set c [:tostr ($sc->"pw"->$ap->"ch")] }
    :if ([:len $c] = 0) do={ :set cok false; :set cs ($cs . " " . $ap . "=?") } else={
      :local f [:tonum [:pick $c 0 [:find ($c . "/") "/"]]]
      :local bl [$cfmScanBlk $c]
      :local w (($bl->1) - ($bl->0))
      :set cs ($cs . " " . $ap . "=" . $f . "/" . $w)
      :local hit -1
      :foreach k,x in=($cand->$i) do={ :if (($x->0) = $f and ($x->1) = $w) do={ :set hit $k } }
      :if ($hit < 0) do={ :set cok false; :set cs ($cs . " (kein Kandidat)") } else={ :set ($cur->$i) $hit }
    }
  }
  :if ($cok) do={
    :local r [$pcost cand=$cand pl=$cur prs=$prs mi=9]
    :put ("Aktuell:          Kosten " . (($r->0) / 100) . $cs)
  } else={ :put ("Aktuell:" . $cs) }
  :foreach md in={{"breit";9;0};{"robust";10;1}} do={
    :local rb (($md->2) = 1)
    :local st ({})
    :if ($cok) do={ :set st $cur }
    :local r [$srch cand=$cand prs=$prs mi=($md->1) rb=$rb pc=$pcost st=$st]
    :local pl ($r->0)
    :local s ""
    :local fo 0
    :local dm 0
    :local pw 0
    :local ind 0
    :local rad ({})
    :foreach a,m in=($cfmWifi->"radios") do={ :set ($rad->$a) $m }
    :for i from=0 to=($na - 1) do={
      :local cl ($cand->$i)
      :local c ($cl->($pl->$i))
      :local pin (($c->0) . "/" . ($c->1))
      :set s ($s . " " . ($apl->$i) . "=" . $pin)
      :set fo ($fo + ($c->4))
      :set dm ($dm + ($c->7))
      :set pw ($pw + ($c->8))
      :set ind ($ind + ($c->($md->1)))
      :local m ($rad->($apl->$i))
      :if ([:typeof $m] != "array") do={ :set m ({}) }
      :set ($m->$bd) $pin
      :set ($rad->($apl->$i)) $m
    }
    :local ln ("Vorschlag " . [$cfmPad ($md->0) 7] . "Kosten " . (($r->1) / 100) . " " . $s)
    :if ($rb and ($r->2)) do={ :set ln ($ln . "  (ohne Überlappung eigener APs nicht möglich)") }
    :put $ln
    :put ("  Anteile: fremde Netze " . ($fo / 100) . ", eigene APs " . ((($r->1) - $ind) / 100) . ", DFS " . ($dm / 100) . ", Leistung " . ($pw / 100) . ", Breite " . (($ind - $fo - $dm - $pw) / 100))
    :local wr ""
    :foreach a,m in=$rad do={
      :local e ""
      :if ([:typeof $m] = "array") do={ :foreach bb,v in=$m do={ :set e ($e . ";\"" . $bb . "\"=\"" . $v . "\"") } }
      :if ([:len $e] > 0) do={ :set wr ($wr . ";\"" . $a . "\"={" . [:pick $e 1 [:len $e]] . "}") }
    }
    :put ("  wifi.rsc: \"radios\"={" . [:pick $wr 1 [:len $wr]] . "}")
  }
  :put "Pins mit Breite (DW3.8); Pins anderer Bänder und APs stammen aus wifi.rsc (Arbeitsstand)."
  :return true
}
# ---------- DFS beim Scan (TODO 104, DW3.9.3) ----------
# DFS-Klasse eines Kanals ("5500/ax/Ceee/D" aus monitor oder Scan): 0 ohne DFS (auch 2,4/6 GHz), 1 DFS (5250-5725),
# 2 Wetterradar (Block berührt 5600-5650, CAC 10 min)
:global cfmScanDfs do={
  :global cfmScanBlk
  :local ch [:tostr $1]
  :local fq [:tonum [:pick $ch 0 [:find ($ch . "/") "/"]]]
  :if ([:typeof $fq] != "num") do={ :return 0 }
  :if ($fq < 5000 or $fq >= 5925) do={ :return 0 }
  :local bl [$cfmScanBlk $ch]
  :if (($bl->1) <= 5250 or ($bl->0) >= 5725) do={ :return 0 }
  :if (($bl->0) < 5650 and ($bl->1) > 5600) do={ :return 2 }
  :return 1
}
# Kanal und Sendeleistung eines Radios jetzt (monitor): $cfmScanMon ip=<Gerät> n=<Interface> | bd=<Band>
# -> {"ch"=…;"tx"=…} (leer, wenn das Interface fehlt oder nicht antwortet). Ohne n das erste lokale Radio im Band.
# tx-power fehlt, solange das Radio nicht sendet (CAC, Scan).
:global cfmScanMon do={
  :global cfmExec
  :local mon ":local m ({}); :onerror e in={ :set m [/interface/wifi/monitor \$i once as-value] } do={}; :put (\"MON \" . [:serialize to=json {\"ch\"=[:tostr (\$m->\"channel\")];\"tx\"=[:tostr (\$m->\"tx-power\")]}])"
  :local cmd ""
  :if ([:len [:tostr $n]] > 0) do={
    :set cmd (":local i [/interface/wifi/find where name=\"" . $n . "\"]; :if ([:len \$i] = 0) do={ :put \"none\" } else={ :set i [:pick \$i 0]; " . $mon . " }")
  } else={
    :set cmd (":local i \"\"; :foreach x in=[/interface/wifi/find where default-name~\"^wifi\"] do={ :if ([:len \$i] = 0) do={ :local bs \"\"; :onerror e in={ :set bs [:tostr [/interface/wifi/radio/get [find where interface=[/interface/wifi/get \$x name]] bands]] } do={}; :if (\$bs ~ \"" . $bd . "ghz\") do={ :set i \$x } } }; :if ([:len \$i] = 0) do={ :put \"none\" } else={ " . $mon . " }")
  }
  :local r ({})
  :onerror e in={
    :local o [:tostr ([$cfmExec ip=$ip cmd=$cmd]->"output")]
    :local p [:find $o "MON "]
    :if ([:typeof $p] = "num") do={ :set r [:deserialize from=json [:pick $o ($p + 4) [:len $o]]] }
  } do={}
  :return $r
}
# Warten, bis ein Radio wieder sendet (tx-power in monitor): $cfmScanWait ips={…} n=<Interface>|"" bd= max=<s>
# first=<s> ap=<Name für die Ausgabe> -> Sekunden bis dahin, 0 = sofort, -1 = nach max noch stumm. ips: die
# CAPsMAN (n = <AP>-<Band>g) bzw. der AP selbst (n leer). first: Wartezeit vor der ersten Abfrage - direkt nach dem
# Scan meldet monitor u.U. noch den alten Stand. Alle 60 s eine Zeile Fortschritt.
:global cfmScanWait do={
  :global cfmScanMon
  :local mx [:tonum $max]
  :local t [:tonum $first]
  :if ([:typeof $t] != "num") do={ :set t 0 }
  :if ($t > 0) do={ :delay ([:totime $t]) }
  :local nx 60
  :while ($t <= $mx) do={
    :local any false
    :foreach ip in=$ips do={
      :if (!$any) do={
        :local m [$cfmScanMon ip=$ip n=$n bd=$bd]
        :if ([:typeof $m] = "array" and [:len [:tostr ($m->"ch")]] > 0) do={
          :set any true
          :if ([:len [:tostr ($m->"tx")]] > 0) do={ :return $t }
        }
      }
    }
    # Interface nicht gefunden (kein Radio, anderer CAPsMAN): nicht warten
    :if (!$any and $t = [:tonum $first]) do={ :return 0 }
    :delay 5s
    :set t ($t + 5)
    :if ($t >= $nx and $t <= $mx) do={ :put ("    " . $ap . ": noch stumm nach " . $t . " s ..."); :set nx ($nx + 60) }
  }
  :return -1
}
# Messpunkt ohne Netze (TODO 104): Ein Radio in der CAC (oder ein eigenes Radio des CAPsMAN auf DFS, 2026-12-01)
# meldet 0 Netze, auch keine fremden - im Vorschlag sähe der Platz frei aus. Hören andere APs fremde Netze, rechnet
# der AP mit denen seiner eigenen Nachbarn (APs, die ihn hören oder die er hört), ohne solche mit denen aller
# übrigen APs, je BSSID das stärkste Signal. Nur für die Auswertung, die Messdatei bleibt wie gemessen.
# $cfmScanZero <sc> -> sc (aps ersetzt), Hinweise per :put
:global cfmScanZero do={
  :local sc $1
  :local own ($sc->"own")
  :local fr ({})
  :local tf 0
  :foreach ap,nets in=($sc->"aps") do={
    :local l ({})
    :foreach n in=$nets do={ :if ([:len [:tostr ($own->[:tostr ($n->0)])]] = 0) do={ :set ($l->[:len $l]) $n } }
    :set ($fr->$ap) $l
    :set tf ($tf + [:len $l])
  }
  :if ($tf = 0) do={ :return $sc }
  :local na ({})
  :foreach ap,nets in=($sc->"aps") do={
    :if ([:len $nets] = 0) do={
      :local nbs ({})
      :foreach k,nk in=($sc->"aps") do={
        :if ($k != $ap) do={ :foreach n in=$nk do={ :if ([:tostr ($own->[:tostr ($n->0)])] = $ap) do={ :set ($nbs->$k) 1 } } }
      }
      :local wie "Nachbarn"
      :if ([:len $nbs] = 0) do={ :set wie "übrigen APs"; :foreach k,nk in=($sc->"aps") do={ :if ($k != $ap) do={ :set ($nbs->$k) 1 } } }
      :local by ({})
      :local nm ""
      :foreach k,x in=$nbs do={
        :set nm ($nm . ", " . $k)
        :foreach n in=($fr->$k) do={
          :local bk [:tostr ($n->0)]
          :if ([:typeof ($by->$bk)] != "array") do={ :set ($by->$bk) $n } else={ :if (($n->3) > (($by->$bk)->3)) do={ :set ($by->$bk) $n } }
        }
      }
      :local l ({})
      :foreach bk,n in=$by do={ :set ($l->[:len $l]) $n }
      :if ([:len $l] > 0) do={
        :set ($na->$ap) $l
        :put ("Hinweis: " . $ap . " hat beim Scan 0 Netze gemeldet (Radio in der CAC oder auf DFS?) - im Vorschlag mit " . [:len $l] . " fremden Netzen der " . $wie . " gerechnet (" . [:pick $nm 2 [:len $nm]] . ")")
      }
    }
  }
  :foreach ap,l in=$na do={ :set ($sc->"aps"->$ap) $l }
  :return $sc
}
