# ============================================================
# cfm lib/mgr-scan.rsc – manager functions: channel scan of the APs and pin proposal (DW3.2, DW3.3, DW3.5)
#   $cfmWifiScan [host=<ap>] [band=2|5|6] [duration=10s] [data=yes] [all=yes]
#   (overview of all commands: lib/mgr-core.rsc; channels of the APs: $cfmChannels in lib/mgr-net.rsc;
#   proposal 5/6 GHz and DFS helpers: lib/mgr-scan5.rsc)
# ============================================================

# ---------- Channel plan by scan (TODO 41, DW3.2) ----------
# $cfmWifiScan [host=<AP>] [band=2|5|6] [duration=10s] [data=yes] [all=yes]
# Every AP (role ap, adopted) scans on its radios of the band one after the other (default 2.4 GHz), and so does the
# CAPsMAN if it transmits as well (capsmanRadios, TODO 46) (/interface/wifi/scan … as-value). A radio controlled by a
# CAPsMAN rejects the scan on the CAP ("not allowed") - so the scan runs on the CAPsMAN on the interface <AP>-<band>g
# (DU2.1, DW3.3), where results only arrive from a duration of ~10 s on (5 s returned none, hardware 2026-10-03). Radios
# without a CAPsMAN scan directly on the AP. The radio leaves its channel for that, connected clients briefly switch to
# a neighbor. The CAPsMAN knows the BSSIDs of its own APs (interface names <AP>-<band>g). Result in state/wifiscan.json
# (a measurement without any networks does not overwrite it); data=yes only computes with the last measurement, host=
# only replaces this AP in it (same band).
# Proposal (only 2.4 GHz): try the channel sets 1/6/11, 1/5/9/13 and 1/5/9, cost per AP = sum over the networks heard:
# weight (signal + 95 dB) times overlap of the channels (same 4/4, one channel off 3/4 … 0 from a distance of 4 channels
# on); own APs that hear each other count twice. Plus the other radio networks from wifi.rsc "others" (TODO 51,
# $cfmOthCost; working state work/), for Zigbee/Thread with channel "auto" a channel proposal per set. Up to 6 APs all
# combinations, above that step by step. wifi.rsc stays unchanged - the line "radios" to take over is in the output.
# Band 5/6 (TODO 93, DW3.9): channel and width per AP with $cfmScanPlan (above), networks with their block (index 4/5),
# channel and transmit power per AP from monitor under "pw" in the measurement; all=yes: all EU channels instead of the
# pool.
:global cfmScanW do={ :local w ([:tonum $1] + 95); :if ($w < 0) do={ :set w 0 }; :return $w }
:global cfmScanOv do={
  # Overlap of two 2.4 GHz frequencies in quarters (20 MHz wide, 5 MHz grid)
  :local d (([:tonum $1] - [:tonum $2]) / 5)
  :if ($d < 0) do={ :set d (0 - $d) }
  :if ($d >= 4) do={ :return 0 }
  :return (4 - $d)
}
# Other radio networks in the 2.4 GHz band (TODO 51): wifi.rsc "others", per entry "type" (zigbee, thread, milight-rgbw,
# milight-cct, milight-rgbcct, ble, bt), for Zigbee/Thread "ch" (11-26 or "auto"), optionally "near" (APs next to the
# transmitter, e.g. "ap1,ap2") and "w" (weight there, default per type).
# $cfmOthSig <entry> -> {{frequency;weight on near APs;weight otherwise};...}, empty with channel auto.
# Weights like a foreign Wi-Fi with signal + 95 dB: Zigbee/Thread 60 (i.e. like -35 dBm), Milight and BLE 30 and 20 per
# frequency (commands and advertising run on all three), Bluetooth classic 2 per 1 MHz channel (hops over all 79 -
# almost the same cost on every Wi-Fi channel); otherwise a third.
:global cfmOthSig do={
  :local e $1
  :local t [:tostr ($e->"type")]
  :local fl ({})
  :local wn 60
  :if ($t = "zigbee" or $t = "thread") do={
    :local k [:tonum ($e->"ch")]
    :if ([:typeof $k] = "num") do={ :if ($k >= 11 and $k <= 26) do={ :set ($fl->0) (2405 + (5 * ($k - 11))) } }
  }
  :if ($t = "milight-rgbw") do={ :set fl {2411;2442;2473}; :set wn 30 }
  :if ($t = "milight-cct") do={ :set fl {2406;2441;2476}; :set wn 30 }
  :if ($t = "milight-rgbcct") do={ :set fl {2410;2441;2472}; :set wn 30 }
  :if ($t = "ble") do={ :set fl {2402;2426;2480}; :set wn 20 }
  :if ($t = "bt") do={ :for i from=2402 to=2480 do={ :set ($fl->[:len $fl]) $i }; :set wn 2 }
  :local w [:tonum ($e->"w")]
  :if ([:typeof $w] = "num") do={ :set wn $w }
  :local wf ($wn / 3)
  :if ($wf < 1) do={ :set wf 1 }
  :local r ({})
  :foreach f in=$fl do={ :set ($r->[:len $r]) ({$f;$wn;$wf}) }
  :return $r
}
# Overlap of a narrow transmitter (frequency $2) with a 20 MHz Wi-Fi channel (center $1) in quarters: in the channel (up
# to 9 MHz off the center) 4, just beside it (up to 13 MHz, sideband) 1, otherwise 0
:global cfmOthOv do={
  :local d ([:tonum $1] - [:tonum $2])
  :if ($d < 0) do={ :set d (0 - $d) }
  :if ($d <= 9) do={ :return 4 }
  :if ($d <= 13) do={ :return 1 }
  :return 0
}
# is AP $2 in near of the entry $1?
:global cfmOthNear do={ :return ([:typeof [:find ("," . [:tostr ($1->"near")] . ",") ("," . $2 . ",")]] != "nil") }
# Cost of the other networks $oth for AP $ap on the Wi-Fi frequency $f
:global cfmOthCost do={
  :global cfmOthSig; :global cfmOthOv; :global cfmOthNear
  :local c 0
  :foreach k,e in=$oth do={
    :local nr [$cfmOthNear $e $ap]
    :foreach s in=[$cfmOthSig $e] do={
      :local w ($s->2)
      :if ($nr) do={ :set w ($s->1) }
      :set c ($c + ($w * [$cfmOthOv $f ($s->0)]))
    }
  }
  :return $c
}
:global cfmWifiScan do={
  :global cfmSt
  :global cfmInvLoad; :global cfmJson; :global cfmMB; :global cfmPad; :global cfmExec; :global cfmEnrolled
  :global cfmWrite; :global cfmCapsmen; :global cfmLoadData; :global cfmWifi; :global cfmScanW; :global cfmScanOv
  :global cfmOthCost; :global cfmOthSig; :global cfmOthOv; :global cfmOthNear; :global cfmHostName; :global cfmScanBlk
  :global cfmScanMon; :global cfmScanDfs; :global cfmScanWait; :global cfmScanZero
  :local hn [$cfmHostName $host]; :local host $hn
  :local b [$cfmMB]
  :local f ($b . "/state/wifiscan.json")
  :local inv [$cfmInvLoad]
  :local bd [:tostr $band]
  # without band=: 2.4 GHz, with a note (TODO 120: a typo like and=5 silently started a 2.4 GHz scan)
  :if ([:len $bd] = 0) do={ :set bd "2"; :if ($data != "yes") do={ :put {%SCN053%} } }
  :local dur [:tostr $duration]
  :if ([:len $dur] = 0) do={ :set dur "10s" }
  :local sc ({})
  # Channel and transmit power before the scan (TODO 95): during and shortly after the scan monitor reports the scan
  # channels or nothing
  :local lv0 ({})
  :if ($data = "yes") do={
    :set sc [$cfmJson $f]
    :local tn 0
    :foreach ap,nets in=($sc->"aps") do={ :set tn ($tn + [:len $nets]) }
    :set bd [:tostr ($sc->"band")]
    :if ($tn = 0 and ($bd = "2" or [:len ($sc->"aps")] = 0)) do={ :put {%SCN023%}; :return false }
  } else={
    # rsc-check: allow json-typ (t only for humans, cfm does not read it back)
    :set sc ({"band"=$bd;"t"=([/system/clock/get date] . " " . [/system/clock/get time]);"own"=({});"aps"=({});"pw"=({})})
    # host=: insert into the last measurement of the same band (the other APs do not have to scan again)
    :if ([:len $host] > 0) do={
      :local old [$cfmJson $f]
      :if ([:tostr ($old->"band")] = $bd and [:typeof ($old->"aps")] = "array") do={
        :set ($sc->"aps") ($old->"aps")
        :if ([:typeof ($old->"own")] = "array") do={ :set ($sc->"own") ($old->"own") }
        :if ([:typeof ($old->"pw")] = "array") do={ :set ($sc->"pw") ($old->"pw") }
        :put {%SCN024%}
      }
    }
    # own BSSIDs from the CAPsMAN: interface name <AP>-<band>g[n], MAC = BSSID
    :local oc ":local o ({}); :foreach i in=[/interface/wifi/find] do={ :set (\$o->(\"m\" . [:tostr [/interface/wifi/get \$i mac-address]])) [/interface/wifi/get \$i name] }; :put [:serialize to=json \$o]"
    :foreach c in=[$cfmCapsmen $inv] do={
      :local r [$cfmExec ip=($c->"ip") cmd=$oc]
      :local oj ({})
      :onerror e in={ :set oj [:deserialize from=json ($r->"output")] } do={}
      :foreach m,nm in=$oj do={
        # last "-<band>g" in the name (identities may contain "-" themselves, virtual APs append a number)
        :local p -1
        :for i from=0 to=([:len $nm] - 3) do={ :if ([:pick $nm $i ($i + 3)] ~ "^-[256]g\$") do={ :set p $i } }
        :if ($p > 0) do={ :set ($sc->"own"->$m) [:pick $nm 0 $p] }
      }
    }
    :local bre ($bd . "ghz")
    :if ([:totime $dur] < 10s) do={ :put ({%SCN025 dur=$dur%}); :set dur "10s" }
    :local cml [$cfmCapsmen $inv]
    :if ($bd != "2") do={ :global cfmChLive; :set lv0 [$cfmChLive inv=$inv] }
    # the CAPsMAN itself if it transmits as well (capsmanRadios, TODO 46): its radios are called <name>-<band>g like
    # those of the CAPs and can be scanned there; without this interface it does not transmit
    :local cmSet ({})
    :foreach c in=$cml do={ :set ($cmSet->[:tostr ($c->"n")]) 1 }
    # Order (TODO 104): a radio on DFS restarts after its scan and is silent during the CAC (60 s, weather radar 10 min)
    # - the APs scanning after it would not hear it. So first the radios without DFS, then DFS, weather radar last;
    # channel before the scan from the CAPsMAN (lv0), otherwise with monitor on the AP.
    :local ord ({})
    :local dfsOf ({})
    :foreach name,d in=$inv do={
      :local isAp (("," . [:tostr ($d->"role")] . ",") ~ ",ap,")
      :local isCm ([:typeof ($cmSet->$name)] != "nothing")
      :if (([:len $host] = 0 or $host = $name) and ($isAp or $isCm) and [$cfmEnrolled $d]) do={
        :local k 0
        :if ($bd = "5") do={
          :local c0 [:tostr ($lv0->($name . "-5g"))]
          :if ([:len $c0] = 0 and $isAp) do={ :set c0 [:tostr ([$cfmScanMon ip=($d->"ip") bd="5"]->"ch")] }
          :if ([:len $c0] > 0) do={ :set k [$cfmScanDfs $c0] }
        }
        :set ($dfsOf->$name) $k
        :set ($ord->[:len $ord]) $name
      }
    }
    :local ord2 ({})
    :foreach k in={0;1;2} do={ :foreach name in=$ord do={ :if (($dfsOf->$name) = $k) do={ :set ($ord2->[:len $ord2]) $name } } }
    :local nOrd [:len $ord2]
    :local iOrd 0
    :foreach name in=$ord2 do={
      :local d ($inv->$name)
      :set iOrd ($iOrd + 1)
      :local isAp (("," . [:tostr ($d->"role")] . ",") ~ ",ap,")
      :local isCm ([:typeof ($cmSet->$name)] != "nothing")
      :local dk ($dfsOf->$name)
      :local mx 90
      :if ($dk = 2) do={ :set mx 660 }
      :local ips ({})
      :foreach c in=$cml do={ :set ($ips->[:len $ips]) ($c->"ip") }
      :local wn ($name . "-5g")
      :if ([:len [:tostr ($lv0->$wn)]] = 0) do={ :set ips ({($d->"ip")}); :set wn "" }
      # still in the CAC (e.g. after the scan of another AP or after provisioning again): wait for it first - on
      # 2026-12-01 a radio in the CAC returned 0 networks in the scan
      :if ($dk > 0) do={
        :local w0 [$cfmScanWait ips=$ips n=$wn bd=$bd max=$mx first=0 ap=$name]
        :if ($w0 > 0) do={ :put ({%SCN026 name=$name w0=$w0%}) }
      }
      :if (true) do={
        :put ({%SCN027 name=$name bd=$bd dur=$dur%})
        # first on the CAPsMAN on the interface <AP>-<band>g; only return the four fields needed
        :local lst ({})
        :local via ""
        :local sel (":foreach x in=[/interface/wifi/scan \$i duration=" . $dur . " as-value] do={ :set (\$r->[:len \$r]) ({\"address\"=(\$x->\"address\");\"channel\"=(\$x->\"channel\");\"signal\"=(\$x->\"signal\");\"ssid\"=(\$x->\"ssid\")}) }")
        :foreach c in=$cml do={
          :if ($via = "") do={
            :local cc (":local r ({}); :local i [/interface/wifi/find where name=\"" . $name . "-" . $bd . "g\"]; :if ([:len \$i] = 0) do={ :put \"none\" } else={ :onerror e in={ " . $sel . " } do={ :set (\$r->[:len \$r]) ({\"err\"=\$e}) }; :put [:serialize to=json \$r] }")
            :local r [$cfmExec ip=($c->"ip") cmd=$cc]
            :local out [:tostr ($r->"output")]
            :if ([:pick $out 0 4] != "none") do={
              :onerror e in={ :set lst [:deserialize from=json $out]; :set via ($c->"n") } do={ :put ({%SCN028 name=$name n=($c->"n") out=[:pick $out 0 120]%}) }
            }
          }
        }
        # Radios without a CAPsMAN: directly on the AP (not on the CAPsMAN: without an interface of its own it does not
        # transmit)
        :if ($via = "" and $isAp) do={
          :local cmd (":local r ({}); :local hit 0; :foreach i in=[/interface/wifi/find where default-name~\"^wifi\"] do={ :local n [/interface/wifi/get \$i name]; :local bs \"\"; :onerror e in={ :set bs [:tostr [/interface/wifi/radio/get [find where interface=\$n] bands]] } do={}; :if (\$bs ~ \"" . $bre . "\") do={ :set hit 1; :onerror e in={ " . $sel . " } do={ :set (\$r->[:len \$r]) ({\"err\"=\$e}) } } }; :if (\$hit = 0) do={ :put \"none\" } else={ :put [:serialize to=json \$r] }")
          :local r [$cfmExec ip=($d->"ip") cmd=$cmd]
          # no radio in the band (e.g. 6 GHz on an ax AP): not into the measurement, otherwise it would get a proposal
          :if ([:pick [:tostr ($r->"output")] 0 4] = "none") do={ :set via "-" } else={
            :onerror e in={ :set lst [:deserialize from=json ($r->"output")]; :set via "AP" } do={ :put ({%NET019 name=$name output=[:pick ($r->"output") 0 120]%}) }
          }
        }
        :local nets ({})
        :foreach x in=$lst do={
          :if ([:len [:tostr ($x->"err")]] > 0) do={ :put ({%SCN048 name=$name e=($x->"err")%}) } else={
            # Field names on hardware (hAP ax³, 7.24.4): address, channel ("2437/ax"), signal, ssid, security, active -
            # the alternatives stay for other versions
            :local bss [:tostr ($x->"address")]; :if ([:len $bss] = 0) do={ :set bss [:tostr ($x->"bssid")] }
            :local ch [:tostr ($x->"channel")]; :if ([:len $ch] = 0) do={ :set ch [:tostr ($x->"frequency")] }
            :local sg [:tostr ($x->"sig")]; :if ([:len $sg] = 0) do={ :set sg [:tostr ($x->"signal")] }
            :local fq [:tonum [:pick $ch 0 [:find ($ch . "/") "/"]]]
            # occupied block (TODO 93) from the letters behind the frequency ("5700/ax/eeCe" -> 5650-5730)
            :local bl [$cfmScanBlk $ch]
            :if ([:typeof $fq] = "num" and [:len $sg] > 0) do={ :set ($nets->[:len $nets]) ({("m" . $bss);[:tostr ($x->"ssid")];$fq;[:tonum $sg];($bl->0);($bl->1)}) }
          }
        }
        :if ($via = "-") do={ :put ({%SCN030 name=$name bd=$bd%}) }
        :if ($via = "" and !$isAp) do={
          :put ({%SCN031 name=$name%})
        }
        # without data (scan error) not into the measurement: an empty entry would mean "free spectrum"
        :if ($via != "-" and $via != "") do={
          :set ($sc->"aps"->$name) $nets
          :put ({%SCN032 nets=[:len $nets] via=$via%})
          # after a scan on DFS: wait until the radio transmits again before the next AP scans (TODO 104)
          :if ($dk > 0 and $iOrd < $nOrd) do={
            :put ({%SCN033 name=$name mx=$mx%})
            :local w1 [$cfmScanWait ips=$ips n=$wn bd=$bd max=$mx first=5 ap=$name]
            :if ($w1 < 0) do={ :put ({%SCN034 name=$name mx=$mx%}) } else={ :put ({%SCN035 name=$name w1=$w1%}) }
          }
        }
      }
    }
    :local tn 0
    :foreach ap,nets in=($sc->"aps") do={ :set tn ($tn + [:len $nets]) }
    # 5/6 GHz (TODO 96): measured but nothing heard = free spectrum - the proposal is valid nevertheless (full width);
    # 2.4 GHz and without any measurement no proposal, as before
    :if ($tn = 0 and ($bd = "2" or [:len ($sc->"aps")] = 0)) do={ :put {%SCN036%}; :return false }
    :if ($tn = 0) do={ :put {%SCN037%} }
    # Channel and transmit power (monitor on the CAPsMAN, read before the scan) for band 5/6: current state and power
    # limit (TODO 93, 95); APs from an older measurement (host=) keep their values
    :if ($bd != "2") do={
      :local lv $lv0
      :foreach ap,x in=($sc->"aps") do={
        :local c [:tostr ($lv->($ap . "-" . $bd . "g"))]
        :if ([:len $c] > 0) do={
          :local e ({"ch"=$c;"f"=[:tonum [:pick $c 0 [:find ($c . "/") "/"]]]})
          # Numbers may come from JSON as "24.000000" - only the integer part
          :foreach fk,lk in={"tx"="|tx";"g"="|g"} do={
            :local v [:tostr ($lv->($ap . "-" . $bd . "g" . $lk))]
            :local n [:tonum [:pick $v 0 [:find ($v . ".") "."]]]
            :if ([:len $v] > 0 and [:typeof $n] = "num") do={ :set ($e->$fk) $n }
          }
          :set ($sc->"pw"->$ap) $e
        }
      }
    }
    $cfmWrite $f [:serialize to=json $sc]
  }
  # --- Evaluation: per AP foreign networks by channel, own neighbors ---
  # Measuring points without networks get the networks of the neighbors (TODO 104)
  :set sc [$cfmScanZero $sc]
  :local own ($sc->"own")
  :local aps ({})
  :local nb ({})
  :foreach ap,nets in=($sc->"aps") do={
    :local byf ({})
    :foreach n in=$nets do={
      :local o [:tostr ($own->[:tostr ($n->0)])]
      :if ([:len $o] > 0) do={
        :if ($o != $ap) do={
          :local k ($ap . "|" . $o)
          :if ([:typeof ($nb->$k)] = "nothing" or ($n->3) > ($nb->$k)) do={ :set ($nb->$k) ($n->3) }
        }
      } else={
        :local fk [:tostr ($n->2)]
        :if ([:typeof ($byf->$fk)] != "array") do={ :set ($byf->$fk) ({0;-120}) }
        :set ($byf->$fk->0) (($byf->$fk->0) + 1)
        :if (($n->3) > ($byf->$fk->1)) do={ :set ($byf->$fk->1) ($n->3) }
      }
    }
    :set ($aps->[:len $aps]) $ap
    :local row ""
    :foreach fk,v in=$byf do={ :set row ($row . " " . $fk . ":" . ($v->0) . "/" . ($v->1)) }
    :put ({%SCN038 ap=[$cfmPad $ap 12] row=$row%})
  }
  :foreach k,sg in=$nb do={ :put ({%SCN039 k=$k sg=$sg%}) }
  # 5 and 6 GHz: channel and width per AP (TODO 93, DW3.9)
  :if ($bd != "2") do={ :global cfmScanPlan; :return [$cfmScanPlan sc=$sc nb=$nb aps=$aps bd=$bd inv=$inv all=$all pre=$lv0] }
  :local na [:len $aps]
  :if ($na = 0) do={ :put {%SCN040%}; :return false }
  # other radio networks (TODO 51) from the working state
  :onerror e in={ $cfmLoadData ver=0 } do={ :global cfmMgrData; :set cfmMgrData 0; :put ({%SCN041 e=$e%}) }
  :local oth ($cfmWifi->"others")
  :if ([:typeof $oth] != "array") do={ :set oth ({}) }
  :foreach k,e in=$oth do={
    :local t [:tostr ($e->"type")]
    :local fs ""
    :foreach x in=[$cfmOthSig $e] do={ :if ([:len $fs] < 40) do={ :set fs ($fs . "," . ($x->0)) } }
    :local ch [:tostr ($e->"ch")]
    :local nr [:tostr ($e->"near")]
    :local d $t
    :if ($t = "zigbee" or $t = "thread") do={ :set d ({%SCN042 d=$d ch=$ch%}); :if ([:len $ch] = 0) do={ :set d ($d . "auto") } }
    :if ($t = "bt") do={ :set fs ",2402-2480" }
    :if ([:len $fs] > 0) do={ :set d ($d . ", " . [:pick $fs 1 [:len $fs]] . " MHz") }
    :if ([:len $nr] > 0) do={ :set d ($d . {%SCN049 nr=$nr%}) }
    :if ([:typeof ($e->"energy")] = "array") do={ :set d ($d . {%SCN054 n=[:len ($e->"energy")]%}) }
    :put ({%SCN043 k=$k d=$d%})
  }
  # current state (status field radios: "c2412/ax/…")
  :local cur ({})
  :local curOk true
  # Current: live from the CAPsMAN (TODO 91), otherwise from the status of the last agent run
  :global cfmChLive
  :local live [$cfmChLive inv=$inv]
  :for i from=0 to=($na - 1) do={
    :local st [$cfmSt ($aps->$i)]
    :local cq ""
    :foreach r in=($st->"radios") do={
      :local ch [:pick [:tostr ($r->1)] 1 99]
      :local fq [:tonum [:pick $ch 0 [:find ($ch . "/") "/"]]]
      :if ([:typeof $fq] = "num" and $fq < 2500) do={ :set cq $fq }
    }
    :local lv [:tostr ($live->(($aps->$i) . "-2g"))]
    :if ([:len $lv] > 0) do={
      :local lq [:tonum [:pick $lv 0 [:find ($lv . "/") "/"]]]
      :if ([:typeof $lq] = "num") do={ :set cq $lq }
    }
    :if ([:len [:tostr $cq]] = 0) do={ :set curOk false } else={ :set ($cur->$i) $cq }
  }
  # Cost per AP and frequency (foreign and other networks) in advance, for the grid and the current state
  :local fc ({})
  :local fl {2412;2432;2437;2452;2462;2472}
  :foreach i,cq in=$cur do={ :if ([:typeof [:find $fl $cq]] = "nil") do={ :set ($fl->[:len $fl]) $cq } }
  :foreach ap,nets in=($sc->"aps") do={
    :foreach cf in=$fl do={
      :local c [$cfmOthCost oth=$oth ap=$ap f=$cf]
      :foreach n in=$nets do={
        :if ([:len [:tostr ($own->[:tostr ($n->0)])]] = 0) do={ :set c ($c + ([$cfmScanW ($n->3)] * [$cfmScanOv $cf ($n->2)])) }
      }
      :set ($fc->($ap . "|" . $cf)) $c
    }
  }
  # Kosten eines Plans {AP-Index -> Frequenz}
  :local cost do={
    :global cfmScanW; :global cfmScanOv
    :local t 0
    :for i from=0 to=([:len $aps] - 1) do={
      :local a ($aps->$i)
      :set t ($t + ($fc->($a . "|" . ($pl->$i))))
      :for j from=0 to=([:len $aps] - 1) do={
        :if ($j != $i) do={
          :local s ($nb->($a . "|" . ($aps->$j)))
          :if ([:typeof $s] = "num") do={ :set t ($t + (2 * [$cfmScanW $s] * [$cfmScanOv ($pl->$i) ($pl->$j)])) }
        }
      }
    }
    :return $t
  }
  # Channel for Zigbee/Thread with "auto" for a plan: covered least by its Wi-Fi channels (APs from near three times),
  # not on or next to another 802.15.4 network, 26 only as a last choice (some devices cannot use it or only with less
  # power); if equal, the channel with the greatest distance to the next Wi-Fi channel, then the lowest one
  :local auto do={
    :global cfmOthOv; :global cfmOthNear
    :local out ""
    :local used ({})
    :foreach k,e in=$oth do={
      :local t [:tostr ($e->"type")]
      :local c [:tonum ($e->"ch")]
      :if (($t = "zigbee" or $t = "thread") and [:typeof $c] = "num") do={ :set ($used->[:len $used]) $c }
    }
    :foreach k,e in=$oth do={
      :local t [:tostr ($e->"type")]
      :if (($t = "zigbee" or $t = "thread") and [:typeof [:tonum ($e->"ch")]] != "num") do={
        :local bk 0
        :local bs 0
        :for z from=11 to=26 do={
          :local fz (2405 + (5 * ($z - 11)))
          :local sc 0
          :local md 99
          :for i from=0 to=([:len $aps] - 1) do={
            :local m 1
            :if ([$cfmOthNear $e ($aps->$i)]) do={ :set m 3 }
            :set sc ($sc + ($m * [$cfmOthOv ($pl->$i) $fz]))
            :local d (($pl->$i) - $fz)
            :if ($d < 0) do={ :set d (0 - $d) }
            :if ($d < $md) do={ :set md $d }
          }
          :foreach u in=$used do={
            :local d ($u - $z)
            :if ($d < 0) do={ :set d (0 - $d) }
            :if ($d = 0) do={ :set sc ($sc + 100) }
            :if ($d = 1) do={ :set sc ($sc + 2) }
          }
          # energy measured at the coordinator (TODO 51, wifi.rsc energy): dBm like a Wi-Fi with this signal ((dBm + 95)
          # / 5, -60 = 7 = almost two fully overlapping APs), percent (ZHA) * 0.12 (100 % = 12)
          :local ev [:tonum ($e->"energy"->[:tostr $z])]
          :if ([:typeof $ev] = "num") do={
            :local ew (($ev * 12) / 100)
            :if ($ev < 0) do={ :set ew (($ev + 95) / 5) }
            :if ($ew > 0) do={ :set sc ($sc + $ew) }
          }
          # 26 only loses if the cost is equal (half a point), the distance only decides after that
          :set sc ($sc * 2)
          :if ($z = 26) do={ :set sc ($sc + 1) }
          :local v (($sc * 100) - $md)
          # v becomes negative (distance subtracted) - first channel through bk = 0, not through bs < 0
          :if ($bk = 0 or $v < $bs) do={ :set bs $v; :set bk $z }
        }
        :set ($used->[:len $used]) $bk
        :set out ($out . {%SCN050 k=$k t=$t bk=$bk mhz=(2405 + (5 * ($bk - 11)))%})
      }
    }
    :return $out
  }
  :if ($curOk) do={
    :local s ""
    :for i from=0 to=($na - 1) do={ :set s ($s . " " . ($aps->$i) . "=" . ($cur->$i)) }
    :put ({%SCN044 cur=[$cost aps=$aps fc=$fc nb=$nb pl=$cur] s=$s%})
  }
  :foreach cs in={{"1/6/11";{2412;2437;2462}};{"1/5/9/13";{2412;2432;2452;2472}};{"1/5/9";{2412;2432;2452}}} do={
    :local fr ($cs->1)
    :local nk [:len $fr]
    :local best ({})
    :local bc -1
    :if ($na <= 6) do={
      :local tot 1
      :for i from=1 to=$na do={ :set tot ($tot * $nk) }
      :for x from=0 to=($tot - 1) do={
        :local pl ({})
        :local y $x
        :for i from=0 to=($na - 1) do={ :set ($pl->$i) ($fr->($y % $nk)); :set y ($y / $nk) }
        :local c [$cost aps=$aps fc=$fc nb=$nb pl=$pl]
        :if ($bc < 0 or $c < $bc) do={ :set bc $c; :set best $pl }
      }
    } else={
      # step by step: the best channel per AP with the others fixed, three rounds
      :for i from=0 to=($na - 1) do={ :set ($best->$i) ($fr->0) }
      :for rd from=1 to=3 do={
        :for i from=0 to=($na - 1) do={
          :foreach cf in=$fr do={
            :local pl ({})
            :for k from=0 to=($na - 1) do={ :set ($pl->$k) ($best->$k) }
            :set ($pl->$i) $cf
            :local c [$cost aps=$aps fc=$fc nb=$nb pl=$pl]
            :if ($bc < 0 or $c < $bc) do={ :set bc $c; :set best $pl }
          }
        }
      }
    }
    :local s ""
    :local wr ""
    :for i from=0 to=($na - 1) do={
      :set s ($s . " " . ($aps->$i) . "=" . ($best->$i))
      :set wr ($wr . ";\"" . ($aps->$i) . "\"={\"2\"=\"" . ($best->$i) . "\"}")
    }
    :put ({%SCN045 cs=[$cfmPad ($cs->0) 9] bc=$bc s=$s%})
    :put ("  wifi.rsc: \"radios\"={" . [:pick $wr 1 [:len $wr]] . "}")
    :local ao [$auto aps=$aps pl=$best oth=$oth]
    :if ([:len $ao] > 0) do={ :global cfmPutLines; :put {%SCN046%}; $cfmPutLines $ao }
  }
  :put {%SCN047%}
  :return true
}
