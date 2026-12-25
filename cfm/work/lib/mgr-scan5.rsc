# ============================================================
# cfm lib/mgr-scan5.rsc – manager functions: channel proposal for 5 and 6 GHz (DW3.9) and DFS during the scan (DW3.9.3)
#   $cfmScanPlan … (called by $cfmWifiScan in lib/mgr-scan.rsc), helpers $cfmScanBlk, $cfmScanGrid, $cfmScanOv5,
#   $cfmScanDfs, $cfmScanMon, $cfmScanWait, $cfmScanZero
#   Moved out of mgr-scan.rsc (2026-12-01, TODO 104): /file get only reads ~60 KB (DM1.1).
#   (overview of all commands: lib/mgr-core.rsc)
# ============================================================

# ---------- Proposal 5/6 GHz (TODO 93, DW3.9) ----------
# Block of a channel from scan or monitor ("5700/ax/eeCe": one letter per 20 MHz, C = primary channel) -> {lower;upper}
# in MHz; what counts is the segment made of C/e only - additions like "/D" (DFS) or "/I" behind it do not count (TODO
# 95); without such a segment 20 MHz around the frequency
:global cfmScanBlk do={
  # Character by character instead of :find with a start position (empty segments as in "2412/ax/" would otherwise loop
  # forever)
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
# Block for primary frequency $1 and width $2 (MHz) in the grid of the band: 5 GHz from channel 36 or 149 on (as in
# $cfmCheck), 6 GHz from channel 1 on (80 MHz: 1-13, 17-29 …; 160 MHz: 1-29, 33-61, 65-93)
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
# Share of interference in hundredths: a block nlo-nhi that covers our primary channel (f ± 10 MHz) counts in full
# (100), otherwise half of the share of the overlapped MHz in our block lo-hi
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
# $cfmScanPlan sc= nb= aps= bd= inv= [all=yes] [pre=<cfmChLive before the scan>] - called by $cfmWifiScan for bands 5 and 6.
# Candidates per AP: (primary frequency, width) - primary frequencies from the pool (channels), a list in radios
# replaces it for this AP (its "/<width>" limits the width), a single pin is added; all=yes adds all EU channels (5 GHz
# 36-64 and 100-140, 6 GHz the PSC channels). Widths up to the largest one from width. Only whole blocks in 5150-5350,
# 5470-5725 (EU, DW3.8) or 5725-5850 (only pool channels) are allowed, 6 GHz 5945-6425; dfs (DW3.10, per AP or under
# channels) 1min-cac leaves out the weather radar (5600-5650), no-cac all DFS channels.
# Cost in hundredths of a foreign network with weight 1 (signal + 95 dB, as with 2.4 GHz):
#   foreign networks  weight x share of interference ($cfmScanOv5) with their block from the scan
#   own APs           double weight if they hear each other (counted in both directions)
#   DFS               only on APs with local fallback (role ap; the CAPsMAN transmits without a fallback): 20, weather radar 60
#   power             3 per dB below the best the AP can do; EU limit per sub-band (23/30/14 dBm, 6 GHz 23),
#                     limited by txPower or by the measured power if that was below the limit of its sub-band
#                     (then it is the limit of the radio)
#   width             plan "wide": 20 per missing doubling up to the largest width (≈ a foreign network with -75 dBm
#                     fully overlapping); plan "robust": no own APs overlapping, width only if otherwise equal
# Search (TODO 96): start with the running plan, then all combinations of the K best candidates per AP from different
# blocks (~2000 plans at most), then rounds per AP over all candidates and for two APs each over their 6 best blocks.
:global cfmScanPlan do={
  :global cfmLoadData; :global cfmWifi; :global cfmScanW; :global cfmScanBlk; :global cfmScanGrid; :global cfmScanOv5
  :global cfmPad; :global cfmChLive
  :local own ($sc->"own")
  :onerror e in={ $cfmLoadData ver=0 } do={ :global cfmMgrData; :set cfmMgrData 0; :put ({%SCN001 e=$e%}); :return false }
  :local chs ($cfmWifi->"channels"->$bd)
  :if ([:typeof $chs] != "array") do={ :put ({%SCN002 bd=$bd%}); :return true }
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
  # Candidates per AP: {f;w;lower;upper;foreign;dBm;dfs(0/1/2);DFS penalty;power penalty;cost wide;cost robust}
  :local apl ({})
  :local pwl ""
  :local cand ({})
  :foreach ap in=$aps do={
    :local rv [:tostr ($cfmWifi->"radios"->$ap->$bd)]
    :if ($rv = "off") do={ :put ({%SCN003 ap=$ap bd=$bd%}) } else={
      :local rf $rv
      :local amw $mw
      # highest CAC allowed (DW3.10): per AP, otherwise under channels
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
      # Fallback: role ap; an AP that the inventory does not know counts as an AP
      :local isFb true
      :local d ($inv->$ap)
      :if ([:typeof $d] = "array") do={ :set isFb (("," . [:tostr ($d->"role")] . ",") ~ ",ap,") }
      # Power limit of the radio as EIRP (TODO 96): monitor reports tx-power at the connector, RouterOS keeps tx +
      # antenna gain (g) below the limit of the sub-band - on 5745 e.g. 8 + 6 = 14. tx + g is the limit of the radio
      # only if it was below the EU limit of its sub-band; txPower (at the connector) + g always limits. Without g
      # (older measurement, 6 GHz) tx alone as before - this underestimates radios with antenna gain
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
        :if ([:typeof [:tonum ($sc->"pw"->$ap->"g")]] = "num") do={ :set pl0 ($pl0 . "+" . $mg . "=" . ($mt + $mg) . " dBm") } else={ :set pl0 ({%SCN004 pl0=$pl0%}) }
        :set pl0 ($pl0 . {%SCN051 x=[$tab $mf]%})
      }
      :if ([:len $tp] > 0) do={ :set pl0 ($pl0 . ", txPower " . $tp) }
      :if ($cap < 999) do={ :set pl0 ({%SCN005 pl0=$pl0 cap=$cap%}) }
      # measured at the limit: RouterOS does not tell whether the radio can do more on 5470-5725 (30 dBm) (no maximum
      # power of the device) - assumed yes; limit a weaker radio (hAP ax²: 18 dBm everywhere) with txPower.
      # Measured below a limit of 23 (SRD 5725-5850: 14 EIRP), the distance up to 23 counts as measured: every 5 GHz
      # radio can do 23 dBm EIRP (weaker ones by txPower), only the part above is uncertain (TODO 124, hardware
      # 2026-12-13: otherwise 5745 with 14 dBm beats a DFS channel with 23)
      :local p23 false
      :if ($cap = 999 and $bd = "5" and [:typeof $mf] = "num") do={
        :if ([$tab $mf] < 23) do={ :set p23 true; :set pl0 ({%SCN052 pl0=$pl0%}) } else={
          :if ([$tab $mf] < 30) do={ :set pl0 ({%SCN006 pl0=$pl0%}) }
        }
      }
      # measured (proven) power: loss below it 3 per dB, only assumed reserve above it 1 per dB - otherwise every
      # measurement at the 23 dBm limit would push all APs to DFS (7 dB x 3 = 21 > DFS 20, lab 2026-11-20). Without a
      # measurement everything counts in full (as before)
      :local pv 999
      :if ([:typeof $mt] = "num" and [:typeof $mf] = "num") do={ :set pv ($mt + $mg) }
      :if ($cap < 999) do={ :set pv $cap }
      :if ($p23 and $pv < 23) do={ :set pv 23 }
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
      :if ([:len $cl] = 0) do={ :put ({%SCN007 ap=$ap%}) } else={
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
  :if ($na = 0) do={ :put {%SCN008%}; :return true }
  # own APs that hear each other: {i;j;double weight}
  :local prs ({})
  :for i from=0 to=($na - 1) do={
    :for j from=0 to=($na - 1) do={
      :if ($i != $j) do={
        :local s ($nb->(($apl->$i) . "|" . ($apl->$j)))
        :if ([:typeof $s] = "num") do={ :set ($prs->[:len $prs]) ({$i;$j;(2 * [$cfmScanW $s])}) }
      }
    }
  }
  # Cost of a plan {AP index -> candidate index} with column mi (9 wide, 10 robust) -> {cost;own ones overlap}
  :local pcost do={
    :global cfmScanOv5
    # named arguments arrive as text ("mi=9"), a list index needs a number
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
    # per AP the k best candidates from different blocks (TODO 96: the best ones were often the same block with a
    # different primary channel - the combinations then only saw one block per AP and stayed in a local minimum)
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
    # Starting point: the running plan (st, candidate index per AP) - the proposal is never worse than it (only if
    # complete: an AP without a candidate would otherwise fall in as a gap with "nothing", lab 2026-11-20)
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
    # then per AP all candidates with the others fixed (d), in between for two APs at once their 6 best blocks (p) - the
    # round per AP does not find a pair that only improves by swapping blocks together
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
    :if ([:len $dfo] = 0) do={ :set dfo {%SCN009%} }
    :foreach ap in=$aps do={ :local x [:tostr ($cfmWifi->"dfs"->$ap)]; :if ([:len $x] > 0 and $x != $sk) do={ :set dfo ($dfo . ", " . $ap . " " . $x) } }
    :set dfo (", dfs " . $dfo)
  }
  :put ({%SCN010 ns=$ns mw=$mw freq=[:tostr ($chs->"freq")] dfo=$dfo%})
  # several lines: $cfmPutLines, otherwise the lines are shifted like stairs in the SSH terminal
  :if ([:len $pwl] > 0) do={ :global cfmPutLines; $cfmPutLines ({%SCN011 pwl=$pwl%}) }
  # current state: from the CAPsMAN before the scan (pre=, TODO 95) or live (data=yes), otherwise monitor values of the
  # measurement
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
      :if ($hit < 0) do={ :set cok false; :set cs ({%SCN012 cs=$cs%}) } else={ :set ($cur->$i) $hit }
    }
  }
  :if ($cok) do={
    :local r [$pcost cand=$cand pl=$cur prs=$prs mi=9]
    :put ({%SCN013 r=(($r->0) / 100) cs=$cs%})
  } else={ :put ({%SCN014 cs=$cs%}) }
  :foreach md in={{"wide";9;0};{"robust";10;1}} do={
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
    :local ln ({%SCN015 md=[$cfmPad ($md->0) 7] r=(($r->1) / 100) s=$s%})
    :if ($rb and ($r->2)) do={ :set ln ({%SCN016 ln=$ln%}) }
    :put $ln
    :put ({%SCN017 fo=($fo / 100) ind=((($r->1) - $ind) / 100) dm=($dm / 100) pw=($pw / 100) pw2=(($ind - $fo - $dm - $pw) / 100)%})
    :local wr ""
    :foreach a,m in=$rad do={
      :local e ""
      :if ([:typeof $m] = "array") do={ :foreach bb,v in=$m do={ :set e ($e . ";\"" . $bb . "\"=\"" . $v . "\"") } }
      :if ([:len $e] > 0) do={ :set wr ($wr . ";\"" . $a . "\"={" . [:pick $e 1 [:len $e]] . "}") }
    }
    :put ("  wifi.rsc: \"radios\"={" . [:pick $wr 1 [:len $wr]] . "}")
  }
  :put {%SCN018%}
  :return true
}
# ---------- DFS during the scan (TODO 104, DW3.9.3) ----------
# DFS class of a channel ("5500/ax/Ceee/D" from monitor or scan): 0 without DFS (also 2.4/6 GHz), 1 DFS (5250-5725), 2
# weather radar (block touches 5600-5650, CAC 10 min)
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
# Channel and transmit power of a radio right now (monitor): $cfmScanMon ip=<device> n=<interface> | bd=<band> ->
# {"ch"=…;"tx"=…} (empty if the interface is missing or does not answer). Without n the first local radio in the band.
# tx-power is missing while the radio does not transmit (CAC, scan).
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
# Wait until a radio transmits again (tx-power in monitor): $cfmScanWait ips={…} n=<interface>|"" bd= max=<s> first=<s>
# ap=<name for the output> -> seconds until then, 0 = at once, -1 = still silent after max. ips: the CAPsMAN (n =
# <AP>-<band>g) or the AP itself (n empty). first: waiting time before the first query - right after the scan monitor
# may still report the old state. A line of progress every 60 s.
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
    # Interface not found (no radio, another CAPsMAN): do not wait
    :if (!$any and $t = [:tonum $first]) do={ :return 0 }
    :delay 5s
    :set t ($t + 5)
    :if ($t >= $nx and $t <= $mx) do={ :put ({%SCN019 ap=$ap t=$t%}); :set nx ($nx + 60) }
  }
  :return -1
}
# Measuring point without networks (TODO 104): a radio in the CAC (or an own radio of the CAPsMAN on DFS, 2026-12-01)
# reports 0 networks, not even foreign ones - in the proposal the place would look free. If other APs hear foreign
# networks, the AP is computed with those of its own neighbors (APs that hear it or that it hears), without any with
# those of all other APs, the strongest signal per BSSID. Only for the evaluation, the measurement file stays as
# measured.
# $cfmScanZero <sc> -> sc (aps replaced), notes with :put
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
      :local wie {%SCN020%}
      :if ([:len $nbs] = 0) do={ :set wie {%SCN021%}; :foreach k,nk in=($sc->"aps") do={ :if ($k != $ap) do={ :set ($nbs->$k) 1 } } }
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
        :put ({%SCN022 ap=$ap l=[:len $l] wie=$wie nm=[:pick $nm 2 [:len $nm]]%})
      }
    }
  }
  :foreach ap,l in=$na do={ :set ($sc->"aps"->$ap) $l }
  :return $sc
}
