# ============================================================
# cfm lib/mgr-notify.rsc – manager functions: notifications (DU4.1)
#   $cfmNotify ev=<kind> host=<n> st=on|off|once msg=<text> [key=<k>] [ver=<v>]   one message by HTTP POST (JSON)
#   $cfmNotify test=yes                                       test message to notify.url
#   $cfmNotifyTick                                            check states, report changes
#                                                             (from $cfmTick, only on the primary)
#   $cfmFleet cur= fl= b= now= lic= chr=                      write the script cfm-fleet (from $cfmNotifyTick,
#                                                             also without notify.url; TODO 99, Home Assistant)
#   $cfmNotifyBackupTick                                      on the backup: primary silent? (ev primary)
#   (overview of all commands: lib/mgr-core.rsc)
# Target: global.rsc "notify"={"url"=…;"stale"="30m";"licWarn"="14d"}, url empty = off. The body is JSON:
# {"site","host","ev","state","msg","text","time","key"} - e.g. for a webhook trigger of Home Assistant
# (docs/en/home-assistant.md), ntfy or similar with the same form of URL.
# Plus level/device/message for a simple receiver: level error (apply, onboard, silent), warning (wlan, bpdu, tls, "ok
# again"), action (update, license, ros = the admin has to act), info (test); device = the device concerned, message =
# text. key matches "on" and "off" without comparing texts (TODO 64): "<ev>:<host>", for ros "ros:<version>" and
# additionally the field ver.
# New RouterOS version (ros): once a day NEWESTa7.<rosChannel> at upgrade.mikrotik.com. If an adopted device is older,
# "on" (open in notify.dat roso); as soon as none is older any more, "off" (checked in every tick, so shortly after the
# last $cfmUpgrade). If a newer version arrives while an older one is open: first "off" for the old one (superseded),
# then "on" for the new one. Devices left out on purpose keep the message open - tick it off at the receiver.
# Only a change is reported: once when it starts ("on"), once when it is "ok again" ("off"), remembered in
# meta/notify.dat. If the delivery fails, the state stays open and the next tick tries again (no further attempts within
# a tick after the first error).
# ============================================================

# Build the JSON string here: umlauts stay UTF-8 (only " \ and control characters are escaped)
:global cfmJStr do={
  :local s [:tostr $1]
  :local o ""
  :for i from=0 to=([:len $s] - 1) do={
    :local ch [:pick $s $i]
    :if ($ch = "\"" or $ch = "\\") do={ :set ch ("\\" . $ch) }
    :if ($ch = "\n") do={ :set ch "\\n" }
    :if ($ch = "\r") do={ :set ch "" }
    :if ($ch = "\t") do={ :set ch " " }
    :set o ($o . $ch)
  }
  :return ("\"" . $o . "\"")
}

:global cfmNotify do={
  :global cfmG; :global cfmLoadData; :global cfmJStr
  :if ([:typeof $cfmG] != "array") do={ $cfmLoadData }
  :local nc ($cfmG->"notify")
  :local u [:tostr ($nc->"url")]
  :if ([:len $u] = 0) do={
    :if ($test = "yes") do={ :put {%NTF001%} }
    :return false
  }
  :local e [:tostr $ev]; :local s [:tostr $st]; :local m [:tostr $msg]; :local h [:tostr $host]
  :if ($test = "yes") do={ :set e "test"; :set s "once"; :set m {%NTF002%} }
  :local k [:tostr $key]
  :if ([:len $k] = 0) do={ :set k ($e . ":" . $h) }
  :if ([:len $s] = 0) do={ :set s "once" }
  :local site [:tostr ($nc->"site")]
  :if ([:len $site] = 0) do={ :set site [/system/identity/get name] }
  :local t ($site . ": ")
  :if ([:len $h] > 0) do={ :set t ($t . $h . " - ") }
  :set t ($t . $m)
  :local tm ([/system/clock/get date] . " " . [/system/clock/get time])
  :local lv "warning"
  :if ($e ~ "^(apply|onboard|silent|primary|primary-tick)\$") do={ :set lv "error" }
  :if ($e ~ "^(update|license|ros)\$") do={ :set lv "action" }
  :if ($s = "off") do={ :set lv "warning" }
  :if ($e = "test") do={ :set lv "info" }
  :local dv $h
  :if ([:len $dv] = 0) do={ :set dv [/system/identity/get name] }
  :local j ("{\"site\":" . [$cfmJStr $site] . ",\"host\":" . [$cfmJStr $h] . ",\"ev\":" . [$cfmJStr $e] . ",\"state\":" . [$cfmJStr $s] . ",\"msg\":" . [$cfmJStr $m] . ",\"text\":" . [$cfmJStr $t] . ",\"time\":" . [$cfmJStr $tm] . ",\"level\":" . [$cfmJStr $lv] . ",\"device\":" . [$cfmJStr $dv] . ",\"message\":" . [$cfmJStr $t] . ",\"key\":" . [$cfmJStr $k])
  :if ([:len [:tostr $ver]] > 0) do={ :set j ($j . ",\"ver\":" . [$cfmJStr $ver]) }
  :set j ($j . "}")
  :local ok false
  :onerror x in={
    /tool/fetch url=$u http-method=post http-header-field="Content-Type: application/json" http-data=$j output=none as-value
    :set ok true
  } do={ :log warning ({%NTF003 e=$e h=$h x=$x%}) }
  :if ($ok) do={ :global cfmAsc; :log info ({%NTF004%} . $e . "/" . $s . " " . $h . ": " . [:pick [$cfmAsc $m] 0 120]) }
  :if ($test = "yes") do={ :if ($ok) do={ :put ({%NTF006 u=$u%}) } else={ :put ({%NTF005 u=$u%}) } }
  :return $ok
}

# "YYYY-MM-DD[ …]" -> days since 1970-01-01, -1 if not readable (date format since RouterOS 7.10)
:global cfmDays do={
  :local s [:tostr $1]
  :if (!($s ~ "^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]")) do={ :return -1 }
  # remove a leading zero here (do not rely on ":tonum" with a leading zero)
  :local n2 do={ :local x [:pick $1 0 2]; :if ([:pick $x 0] = "0") do={ :set x [:pick $x 1] }; :return [:tonum $x] }
  :local y [:tonum [:pick $s 0 4]]
  :local m [$n2 [:pick $s 5 7]]
  :local d [$n2 [:pick $s 8 10]]
  :if ($m <= 2) do={ :set y ($y - 1) }
  :local era ($y / 400)
  :local yoe ($y - $era * 400)
  :local mp ($m + 9)
  :if ($m > 2) do={ :set mp ($m - 3) }
  :local doy ((153 * $mp + 2) / 5 + $d - 1)
  :local doe ($yoe * 365 + $yoe / 4 - $yoe / 100 + $doy)
  :return ($era * 146097 + $doe - 719468)
}

# CHR license: now= renew= (next-renewal-at) deadline= (deadline-at) warn=<days> -> message or "". Overdue means:
# next-renewal-at is at least one day in the past (the renewal failed).
:global cfmNotifyLic do={
  :global cfmDays
  :local today [$cfmDays $now]
  :local r ""
  :local rn [:tostr $renew]
  :if ([:len $rn] > 0) do={
    :local rd [$cfmDays $rn]
    :if ($rd < 0) do={ :set r ({%NTF007 rn=$rn%}) } else={
      :if ($rd < $today) do={ :set r ({%NTF008 rn=[:pick $rn 0 10]%}) }
    }
  }
  :local dl [:tostr $deadline]
  :if ([:len $dl] > 0) do={
    :local dd [$cfmDays $dl]
    :if ($dd >= 0 and ($dd - $today) <= [:tonum $warn]) do={
      :if ([:len $r] > 0) do={ :set r ($r . "; ") }
      :set r ({%NTF009 r=$r dl=[:pick $dl 0 10] today=($dd - $today)%})
    }
  }
  :return $r
}

# latest RouterOS version in the channel (global.rsc rosChannel) at MikroTik, "" if it cannot be reached. Lab: :global
# cfmRosFake "<version>" replaces the query
:global cfmRosLatest do={
  :global cfmG; :global cfmRosFake
  :if ([:len [:tostr $cfmRosFake]] > 0) do={ :return [:tostr $cfmRosFake] }
  :local ch [:tostr ($cfmG->"rosChannel")]
  :if ([:len $ch] = 0) do={ :set ch "stable" }
  :local v ""
  :onerror x in={
    :local r [/tool/fetch url=("https://upgrade.mikrotik.com/routeros/NEWESTa7." . $ch) output=user idle-timeout=15s as-value]
    :local d [:tostr ($r->"data")]
    :local p [:find $d " "]
    :if ([:typeof $p] = "nil") do={ :set v $d } else={ :set v [:pick $d 0 $p] }
  } do={ :log warning ({%NTF010 x=$x%}) }
  :if (!($v ~ "^[0-9]+\\.[0-9]+")) do={ :set v "" }
  :return $v
}

# Comparison: cur = current problems ("<kind>:<device>" -> text), a0 = reported ones (from the state file). Reports new
# ones (on) and finished ones (off); no further attempts after the first delivery error.
# -> {"act";"n";"down";"chg"}
:global cfmNotifySync do={
  :global cfmNotify
  :local act $a0
  :if ([:typeof $act] != "array") do={ :set act ({}) }
  :local down false
  :local n 0
  :local chg false
  :foreach k,m in=$cur do={
    :if (!$down and [:typeof ($act->$k)] != "array") do={
      :local p [:find $k ":"]
      :if ([$cfmNotify ev=[:pick $k 0 $p] host=[:pick $k ($p + 1) [:len $k]] st="on" msg=$m key=$k]) do={
        :set ($act->$k) ({"t"=$now;"m"=$m})
        :set n ($n + 1)
        :set chg true
      } else={ :set down true }
    }
  }
  :local gone ({})
  :foreach k,a in=$act do={
    :if (!$down and [:typeof ($cur->$k)] = "nothing") do={
      :local p [:find $k ":"]
      :if ([$cfmNotify ev=[:pick $k 0 $p] host=[:pick $k ($p + 1) [:len $k]] st="off" msg=({%NTF096 m=[:tostr ($a->"m")]%}) key=$k]) do={
        :set ($gone->$k) 1
        :set n ($n + 1)
      } else={ :set down true }
    }
  }
  :foreach k,x in=$gone do={ :set ($act->$k); :set chg true }
  :return ({"act"=$act;"n"=$n;"down"=$down;"chg"=$chg})
}

# ---------- Backup manager: watch the primary (DU4.1) ----------
# Two messages (ev primary, level error): the mirror fetch over SFTP has been failing since notify.stale, or the primary
# can be reached but its tick is stuck - its last tick (index of the mirror) is longer ago than notify.stale. State in
# meta/notify-b.dat (meta/notify.dat belongs to the primary). $cfmMirror sets cfmMirLast after every successful fetch;
# after a reboot of the backup the start counts as the last success. skew= (seconds) only for the lab.
:global cfmNotifyBackupTick do={
  :global cfmSt
  :global cfmG; :global cfmLoadData; :global cfmInvLoad; :global cfmJson; :global cfmMB; :global cfmNow
  :global cfmEnrolled; :global cfmWrite; :global cfmNotifySync; :global cfmMirLast
  # Mirror still incomplete (latest version missing): go on with the data loaded last, otherwise without
  :onerror e in={ $cfmLoadData } do={ :global cfmMgrData; :set cfmMgrData 0 }
  :if ([:typeof $cfmG] != "array") do={ :return 0 }
  :local nc ($cfmG->"notify")
  :if ([:len [:tostr ($nc->"url")]] = 0) do={ :return 0 }
  :local stale 1800
  :if ([:len [:tostr ($nc->"stale")]] > 0) do={ :set stale ([:tonsec [:totime ($nc->"stale")]] / 1000000000) }
  :local now ([$cfmNow] + [:tonum $skew])
  :if ([:typeof $cfmMirLast] != "num") do={ :set cfmMirLast [$cfmNow] }
  :local b [$cfmMB]
  :local inv [$cfmInvLoad]
  :local pip [:tostr [:pick ($cfmG->"managers") 0]]
  :local pn $pip
  :foreach name,d in=$inv do={ :if ([:tostr ($d->"ip")] = $pip) do={ :set pn $name } }
  :local cur ({})
  :if (($now - $cfmMirLast) > $stale) do={
    :set ($cur->("primary:" . $pn)) ({%NTF011 mirLast=(($now - $cfmMirLast) / 60)%})
  } else={
    # last tick of the primary from its index ($cfmMirIdx); without it (primary on 0.9.2) the latest device status
    :global cfmMirTickP
    :local nw 0
    :if ([:typeof $cfmMirTickP] = "num") do={ :set nw $cfmMirTickP }
    :if ($nw = 0) do={ :foreach name,d in=$inv do={
      :if ([$cfmEnrolled $d]) do={
        :local sn [:tonum ([$cfmSt $name]->"seen")]
        :if ([:typeof $sn] = "num" and $sn > $nw) do={ :set nw $sn }
      }
    } }
    :if ($nw > 0 and ($now - $nw) > $stale) do={ :set ($cur->("primary-tick:" . $pn)) ({%NTF012 nw=(($now - $nw) / 60)%}) }
  }
  :local f ($b . "/meta/notify-b.dat")
  :local nj [$cfmJson $f]
  :local sr [$cfmNotifySync cur=$cur a0=($nj->"act") now=$now]
  :if ($sr->"chg") do={ :set ($nj->"act") ($sr->"act"); $cfmWrite $f [:serialize to=json $nj] }
  :return ($sr->"n")
}

# Never two runs at once (lock cfmNotBusy): a call by hand next to the scheduler tick would otherwise read the same
# notify.dat and send every message twice (lab 2026-11-06). Waits up to 60 s, a lock older than 5 min counts as left
# behind.
# Fleet state for Home Assistant (TODO 99): JSON as the source of the script cfm-fleet (never executed, policy empty),
# only written on a change (flash). HA reads it through the API with the read user from capsmanApi
# (tools/home-assistant/cfm_fleet.py). Not a file: through the API /file/print only returns the content up to 4 KB,
# /file/read and /system/script/environment need more than the group read (lab 2026-11-26). JSON built by hand as in
# $cfmNotify: :serialize would write strings of digits as numbers and umlauts not as UTF-8. Fields per device (DG1.7.2):
# silent (since = last status, only if silent), ring, intended (release version of the ring), live (applied one), apply
# ("ok" or the error), ros, rosNew (newer version from the daily query, only with notify.url), update (state of
# $cfmUpgrade), license (only the manager as a CHR); plus messages [{key;text;since}] with the same states as
# $cfmNotify. cur/fl/lic/chr from $cfmNotifyTick0
:global cfmFleet do={
  :global cfmJStr; :global cfmJson; :global cfmVerGe; :global cfmFleetX; :global cfmFleetM
  :local sc [/system/script/find where name="cfm-fleet"]
  # since per message: from the last state (after a reboot of the manager from the script)
  :if ([:typeof $cfmFleetM] != "array") do={
    :set cfmFleetM ({})
    :local o ({})
    :if ([:len $sc] > 0) do={ :onerror e in={ :set o [:deserialize from=json [/system/script/get $sc source]] } do={} }
    :foreach m in=($o->"messages") do={ :set ($cfmFleetM->[:tostr ($m->"key")]) [:tonum ($m->"since")] }
  }
  :local rosv [:tostr ([$cfmJson ($b . "/meta/notify.dat")]->"rosv")]
  :if ([:len $rosv] > 1) do={ :set rosv [:pick $rosv 1 [:len $rosv]] } else={ :set rosv "" }
  :local me [/system/identity/get name]
  :local g ""
  :foreach n,x in=$fl do={
    :local j ("\"silent\":" . [:tostr ($x->"silent")])
    :if ($x->"silent") do={ :set j ($j . ",\"since\":" . [:tonum ($x->"since")]) }
    :set j ($j . ",\"ring\":" . [:tonum ($x->"ring")] . ",\"intended\":" . [:tonum ($x->"intended")] . ",\"live\":" . [:tonum ($x->"live")] . ",\"apply\":" . [$cfmJStr ($x->"apply")])
    :local rv [:tostr ($x->"ros")]
    :set j ($j . ",\"ros\":" . [$cfmJStr $rv])
    :if ([:len $rosv] > 0 and [:len $rv] > 0) do={ :if (![$cfmVerGe $rv $rosv]) do={ :set j ($j . ",\"rosNew\":" . [$cfmJStr $rosv]) } }
    :if ([:len [:tostr ($x->"upg")]] > 0) do={ :set j ($j . ",\"update\":" . [$cfmJStr ($x->"upg")]) }
    :if ($n = $me and $chr) do={
      :local lt "ok"
      :if ([:len $lic] > 0) do={ :set lt $lic }
      :set j ($j . ",\"license\":" . [$cfmJStr $lt])
    }
    :if ([:len $g] > 0) do={ :set g ($g . ",") }
    :set g ($g . [$cfmJStr $n] . ":{" . $j . "}")
  }
  # silent with a fixed text (the one from $cfmNotify names the minutes and would change every minute)
  :local ml ""; :local nm ({})
  :foreach k,t in=$cur do={
    :local sk [:tonum ($cfmFleetM->$k)]
    :if ([:typeof $sk] != "num") do={ :set sk $now }
    :local tx [:tostr $t]
    :if ($k ~ "^silent:") do={
      :set tx {%NTF013%}
      :local sn [:tonum ($fl->[:pick $k 7 [:len $k]]->"since")]
      :if ([:typeof $sn] = "num") do={ :set sk $sn }
    }
    :set ($nm->$k) $sk
    :if ([:len $ml] > 0) do={ :set ml ($ml . ",") }
    :set ml ($ml . "{\"key\":" . [$cfmJStr $k] . ",\"text\":" . [$cfmJStr $tx] . ",\"since\":" . $sk . "}")
  }
  :set cfmFleetM $nm
  :local x ("\"devices\":{" . $g . "},\"messages\":[" . $ml . "]")
  :if ($x = $cfmFleetX and [:len $sc] > 0) do={ :return false }
  :local v ("{\"t\":" . $now . ",\"manager\":" . [$cfmJStr $me] . "," . $x . "}")
  :if ([:len $sc] = 0) do={
    /system/script/add name=cfm-fleet policy="" comment=("cfm-sys:fleet " . {%NTF097%}) source=$v
  } else={ /system/script/set $sc source=$v }
  :set cfmFleetX $x
  :return true
}

:global cfmNotifyTick do={
  :global cfmNotifyTick0; :global cfmNotBusy; :global cfmNow
  :local i 0
  :while ([:typeof $cfmNotBusy] = "num" and ([$cfmNow] - $cfmNotBusy) < 300 and $i < 60) do={ :delay 1s; :set i ($i + 1) }
  :if ([:typeof $cfmNotBusy] = "num" and ([$cfmNow] - $cfmNotBusy) < 300) do={ :return 0 }
  :set cfmNotBusy [$cfmNow]
  :local n 0
  :onerror e in={ :set n [$cfmNotifyTick0] } do={ :log warning ({%NTF014 e=$e%}) }
  :set cfmNotBusy
  :return $n
}
:global cfmNotifyTick0 do={
  :global cfmSt
  :global cfmG; :global cfmLoadData; :global cfmInvLoad; :global cfmJson; :global cfmMB; :global cfmNow
  :global cfmEnrolled; :global cfmRings; :global cfmWrite; :global cfmNotify; :global cfmNotifyLic
  :global cfmRosLatest; :global cfmVerGe; :global cfmNotifySync
  $cfmLoadData
  :local nc ($cfmG->"notify")
  # without notify.url only cfm-fleet (TODO 99), no messages
  :local nourl ([:len [:tostr ($nc->"url")]] = 0)
  :local stale 1800
  :if ([:len [:tostr ($nc->"stale")]] > 0) do={ :set stale ([:tonsec [:totime ($nc->"stale")]] / 1000000000) }
  :local lw 14
  :if ([:len [:tostr ($nc->"licWarn")]] > 0) do={ :set lw ([:tonsec [:totime ($nc->"licWarn")]] / 86400000000000) }
  # Certificates (TODO 25, DS3.6.1): message if one expires in less than tlsWarn (the renewal is stuck)
  :local tw 14
  :if ([:len [:tostr ($nc->"tlsWarn")]] > 0) do={ :set tw ([:tonsec [:totime ($nc->"tlsWarn")]] / 86400000000000) }
  :local b [$cfmMB]
  :local now [$cfmNow]
  :local rg [$cfmRings]
  # current problems: key "<kind>:<device>" -> text
  :local cur ({})
  # per device for cfm-fleet ($cfmFleet): {silent;since;ring;intended;live;apply;ros;upg}
  :local fl ({})
  :foreach name,d in=[$cfmInvLoad] do={
    :if ([$cfmEnrolled $d]) do={
      :local s [$cfmSt $name]
      :local res [:tostr ($s->"res")]
      :local p ""
      :if ([:len $res] > 0 and $res != "ok") do={ :set p $res }
      # bad as in $cfmStatus: only while it is not older than ACTUAL or is TARGET
      :local bv [:tonum ($s->"bad")]
      :local iv [:tonum ($s->"v")]; :if ([:typeof $iv] != "num") do={ :set iv 0 }
      :local sv0 [:tonum ($rg->("r" . ($d->"ring")))]; :if ([:typeof $sv0] != "num") do={ :set sv0 0 }
      :if ([:typeof $bv] = "num" and ($bv >= $iv or $bv = $sv0)) do={ :set p ("bad v" . $bv . " " . $p) }
      :if ([:len $p] > 0) do={ :set ($cur->("apply:" . $name)) ({%NTF092 p=$p%}) }
      :local sn [:tonum ($s->"seen")]
      :if ([:typeof $sn] = "num" and ($now - $sn) > $stale) do={ :set ($cur->("silent:" . $name)) ({%NTF015 sn=(($now - $sn) / 60)%}) }
      :if ([:tostr ($s->"wfb")] = "1") do={ :set ($cur->("wlan:" . $name)) {%NTF016%} }
      # ports blocked by BPDU guard (TODO 100): the port stays off until someone switches it off and on
      :if ([:len ($s->"bpdu")] > 0) do={ :set ($cur->("bpdu:" . $name)) ({%NTF017 bpdu=[:tostr ($s->"bpdu")]%}) }
      # TLS (TODO 25, DS3.6.1): error of the agent (CSR, import) or expiry in less than tlsWarn days. Without a
      # certificate (d = -1, e.g. shortly after switching it on) no message
      :local tl ($s->"tls")
      :if ([:typeof $tl] = "array") do={
        :local te [:tostr ($tl->"e")]
        :local td [:tonum ($tl->"d")]
        :if ([:tostr ($tl->"st")] = "err" or [:len $te] > 0) do={ :set ($cur->("tls:" . $name)) ({%NTF091 te=$te%}) } else={
          :if ([:typeof $td] = "num" and $td >= 0 and $td < $tw) do={
            :local tt ({%NTF018 td=$td%})
            :if ($td = 0) do={ :set tt {%NTF019%} }
            :set ($cur->("tls:" . $name)) ({%NTF020 cn=[:tostr ($tl->"cn")] tt=$tt%})
          }
        }
      }
      :local ug [:tostr ($s->"upg")]
      :if ($ug ~ "^cfm-APL0(33|37|57|58)") do={ :set ($cur->("update:" . $name)) ({%NTF090 ug=$ug%}) }
      :local st0 ([:typeof $sn] = "num" and ($now - $sn) > $stale)
      :local ap "ok"; :if ([:len $p] > 0) do={ :set ap $p }
      :local rv [:tostr ($s->"ros")]
      :set ($fl->$name) ({"silent"=$st0;"since"=$sn;"ring"=[:tonum ($d->"ring")];"intended"=$sv0;"live"=$iv;"apply"=$ap;"ros"=[:pick $rv 0 [:find ($rv . " ") " "]];"upg"=$ug})
    }
  }
  # License of the manager itself (only a CHR has next-renewal-at/deadline-at)
  :local lic ({})
  :onerror x in={ :set lic [/system/license/get] } do={}
  :local lm [$cfmNotifyLic now=[/system/clock/get date] renew=($lic->"next-renewal-at") deadline=($lic->"deadline-at") warn=$lw]
  :if ([:len $lm] > 0) do={ :set ($cur->("license:" . [/system/identity/get name])) ({%NTF098 lm=$lm%}) }
  :global cfmFleet
  :onerror e in={ $cfmFleet cur=$cur fl=$fl b=$b now=$now lic=$lm chr=([:len [:tostr ($lic->"deadline-at")]] > 0) } do={ :log warning ({%NTF021 e=$e%}) }
  :if ($nourl) do={ :return 0 }
  # report changes compared to meta/notify.dat
  :local f ($b . "/meta/notify.dat")
  :local nj [$cfmJson $f]
  :local sr [$cfmNotifySync cur=$cur a0=($nj->"act") now=$now]
  :local n ($sr->"n")
  :local down ($sr->"down")
  :local chg ($sr->"chg")
  :set ($nj->"act") ($sr->"act")
  # New RouterOS version (TODO 64). Versions stored as text with the prefix v - :deserialize would turn "7.24.5" into an
  # IP address. rosv = last one seen, roso = reported and open ("" = none). Devices older than version $1 (adopted, with
  # a known version) -> " name=ver …"
  :local older do={
    :global cfmSt
    :global cfmInvLoad; :global cfmEnrolled; :global cfmJson; :global cfmVerGe
    :local o ""
    :foreach name,d in=[$cfmInvLoad] do={
      :if ([$cfmEnrolled $d]) do={
        :local rv [:tostr ([$cfmSt $name]->"ros")]
        :set rv [:pick $rv 0 [:find ($rv . " ") " "]]
        :if ([:len $rv] > 0 and ![$cfmVerGe $rv $1]) do={ :set o ($o . " " . $name . "=" . $rv) }
      }
    }
    :return $o
  }
  :local ro [:tostr ($nj->"roso")]
  # open version finished: in every tick, does not need upgrade.mikrotik.com
  :if (!$down and [:len $ro] > 1) do={
    :local ov [:pick $ro 1 [:len $ro]]
    :if ([:len [$older $ov b=$b]] = 0) do={
      :if ([$cfmNotify ev="ros" host="" st="off" msg=({%NTF093 ov=$ov%}) key=("ros:" . $ov) ver=$ov]) do={
        :set ($nj->"roso") ""; :set ro ""; :set n ($n + 1); :set chg true
      } else={ :set down true }
    }
  }
  # A device adopted later (or downgraded) is older than the last version seen: open the message again (TODO 64) - in
  # every tick, without upgrade.mikrotik.com; the "off" comes as above as soon as all have it
  :local sv [:tostr ($nj->"rosv")]
  :if (!$down and [:len $ro] <= 1 and [:len $sv] > 1) do={
    :local nv [:pick $sv 1 [:len $sv]]
    :local old [$older $nv b=$b]
    :if ([:len $old] > 0) do={
      :local ch [:tostr ($cfmG->"rosChannel")]; :if ([:len $ch] = 0) do={ :set ch "stable" }
      :if ([$cfmNotify ev="ros" host="" st="on" msg=({%NTF095 nv=$nv ch=$ch old=$old%}) key=("ros:" . $nv) ver=$nv]) do={
        :set ($nj->"roso") $sv; :set ro $sv; :set n ($n + 1); :set chg true
      } else={ :set down true }
    }
  }
  # ask for a new version once a day
  :local rst [:tonum ($nj->"rost")]
  :if ([:typeof $rst] != "num") do={ :set rst 0 }
  :if (!$down and ($now - $rst) > 86400) do={
    :set ($nj->"rost") $now
    :set chg true
    :local nv [$cfmRosLatest]
    :if ([:len $nv] > 0 and ("v" . $nv) != [:tostr ($nj->"rosv")]) do={
      :local old [$older $nv b=$b]
      :if ([:len $old] > 0) do={
        :local ok true
        # close an older open version first: there is never more than one open at the receiver
        :if ([:len $ro] > 1 and $ro != ("v" . $nv)) do={
          :local ov [:pick $ro 1 [:len $ro]]
          :set ok [$cfmNotify ev="ros" host="" st="off" msg=({%NTF094 ov=$ov nv=$nv%}) key=("ros:" . $ov) ver=$ov]
          :if ($ok) do={ :set ($nj->"roso") ""; :set n ($n + 1) }
        }
        :local ch [:tostr ($cfmG->"rosChannel")]; :if ([:len $ch] = 0) do={ :set ch "stable" }
        :if ($ok) do={ :set ok [$cfmNotify ev="ros" host="" st="on" msg=({%NTF095 nv=$nv ch=$ch old=$old%}) key=("ros:" . $nv) ver=$nv] }
        :if ($ok) do={ :set ($nj->"rosv") ("v" . $nv); :set ($nj->"roso") ("v" . $nv); :set n ($n + 1) } else={ :set ($nj->"rost") 0 }
      } else={ :set ($nj->"rosv") ("v" . $nv) }
    }
  }
  :if ($chg) do={ $cfmWrite $f [:serialize to=json $nj] }
  :return $n
}
