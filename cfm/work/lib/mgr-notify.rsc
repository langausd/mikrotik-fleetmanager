# ============================================================
# cfm lib/mgr-notify.rsc – Manager-Funktionen: Benachrichtigungen (DU4.1)
#   $cfmNotify ev=<art> host=<n> st=on|off|once msg=<text> [key=<k>] [ver=<v>]   eine Meldung per HTTP-POST (JSON)
#   $cfmNotify test=yes                                       Probemeldung an notify.url
#   $cfmNotifyTick                                            Zustände prüfen, Wechsel melden
#                                                             (aus $cfmTick, nur auf dem Primary)
#   $cfmFleet cur= fl= b= now= lic= chr=                      Skript cfm-fleet schreiben (aus $cfmNotifyTick,
#                                                             auch ohne notify.url; TODO 99, Home Assistant)
#   $cfmNotifyBackupTick                                      auf dem Backup: Primary stumm? (ev primary)
#   (Übersicht aller Befehle: lib/mgr-core.rsc)
# Ziel: global.rsc "notify"={"url"=…;"stale"="30m";"licWarn"="14d"}, url leer = aus.
# Der Body ist JSON: {"site","host","ev","state","msg","text","time","key"} - z.B. für einen
# Webhook-Trigger von Home Assistant (docs/de/home-assistant.md), ntfy o.ä. mit derselben URL-Form.
# Dazu level/device/message für einen einfachen Empfänger: level error (apply, onboard, silent), warning
# (wlan, bpdu, tls, "wieder ok"), action (update, license, ros = Admin-Eingriff nötig), info (Probe); device = das
# betroffene Gerät, message = text. key ordnet "on" und "off" ohne Textvergleich zu (TODO 64): "<ev>:<host>",
# bei ros "ros:<Version>" und zusätzlich das Feld ver.
# Neue RouterOS-Version (ros): einmal am Tag NEWESTa7.<rosChannel> bei upgrade.mikrotik.com. Ist ein
# aufgenommenes Gerät älter, "on" (offen in notify.dat roso); sobald keins mehr älter ist, "off" (in jedem
# Tick geprüft, also kurz nach dem letzten $cfmUpgrade). Kommt eine neuere Version, während eine ältere
# offen ist: erst "off" für die alte (überholt), dann "on" für die neue. Absichtlich ausgelassene Geräte
# halten die Meldung offen - abhaken beim Empfänger (Nutzer 2026-10-27).
# Gemeldet wird nur ein Wechsel: einmal beim Eintreten ("on"), einmal bei "wieder ok" ("off"),
# gemerkt in meta/notify.dat. Scheitert die Zustellung, bleibt der Zustand offen und der nächste
# Tick versucht es erneut (pro Tick nach dem ersten Fehler keine weiteren Versuche).
# ============================================================

# JSON-String selbst bauen: Umlaute bleiben UTF-8 (nur " \ und Steuerzeichen werden maskiert)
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

# "YYYY-MM-DD[ …]" -> Tage seit 1970-01-01, -1 wenn unlesbar (Datumsformat ab RouterOS 7.10)
:global cfmDays do={
  :local s [:tostr $1]
  :if (!($s ~ "^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]")) do={ :return -1 }
  # führende Null selbst entfernen (":tonum" mit führender Null nicht verlassen)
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

# CHR-Lizenz: now= renew= (next-renewal-at) deadline= (deadline-at) warn=<Tage> -> Meldung oder ""
# Überfällig heißt: next-renewal-at liegt mindestens einen Tag zurück (die Erneuerung scheiterte).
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

# neueste RouterOS-Version im Kanal (global.rsc rosChannel) bei MikroTik, "" wenn nicht erreichbar.
# Labor: :global cfmRosFake "<version>" ersetzt die Abfrage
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

# Abgleich: cur = aktuelle Probleme ("<art>:<gerät>" -> Text), a0 = gemeldete (aus der Zustandsdatei).
# Meldet Neues (on) und Erledigtes (off); nach dem ersten Zustellfehler keine weiteren Versuche.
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

# ---------- Backup-Manager: Primary überwachen (DU4.1, Nutzer 2026-10-11) ----------
# Zwei Meldungen (ev primary, level error): Der Spiegel-Abruf per SFTP scheitert seit notify.stale, oder
# der Primary ist erreichbar, aber sein Tick steht - der neueste gespiegelte Gerätestatus ist älter als
# notify.stale (der Primary holt die Status in jedem Tick ab). Zustand in meta/notify-b.dat (meta/notify.dat
# gehört dem Primary). cfmMirLast setzt $cfmMirror nach jedem erfolgreichen Abruf; nach einem Neustart des
# Backups gilt der Start als letzter Erfolg. skew= (Sekunden) nur fürs Labor.
:global cfmNotifyBackupTick do={
  :global cfmLower
  :global cfmG; :global cfmLoadData; :global cfmInvLoad; :global cfmJson; :global cfmMB; :global cfmNow
  :global cfmEnrolled; :global cfmWrite; :global cfmNotifySync; :global cfmMirLast
  # Spiegel noch unvollständig (neueste Version fehlt): mit den zuletzt geladenen Daten weiter, sonst ohne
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
    :local nw 0
    :foreach name,d in=$inv do={
      :if ([$cfmEnrolled $d]) do={
        :local sn [:tonum ([$cfmJson ($b . "/state/" . [$cfmLower $name] . "/status.dat")]->"seen")]
        :if ([:typeof $sn] = "num" and $sn > $nw) do={ :set nw $sn }
      }
    }
    :if ($nw > 0 and ($now - $nw) > $stale) do={ :set ($cur->("primary-tick:" . $pn)) ({%NTF012 nw=(($now - $nw) / 60)%}) }
  }
  :local f ($b . "/meta/notify-b.dat")
  :local nj [$cfmJson $f]
  :local sr [$cfmNotifySync cur=$cur a0=($nj->"act") now=$now]
  :if ($sr->"chg") do={ :set ($nj->"act") ($sr->"act"); $cfmWrite $f [:serialize to=json $nj] }
  :return ($sr->"n")
}

# Nie zwei Läufe zugleich (Sperre cfmNotBusy): ein Aufruf von Hand neben dem Scheduler-Tick las sonst dasselbe
# notify.dat und schickte jede Meldung doppelt (Labor 2026-11-06). Wartet bis 60 s, eine Sperre älter als 5 min
# gilt als liegengeblieben
# Flottenzustand für Home Assistant (TODO 99): JSON als Quelltext des Skripts cfm-fleet (nie ausgeführt, policy leer),
# nur bei einer Änderung geschrieben (Flash). HA liest es per API mit dem Lese-User aus capsmanApi
# (tools/home-assistant/cfm_fleet.py). Keine Datei: /file/print liefert über die API den Inhalt nur bis 4 KB, /file/read
# und /system/script/environment brauchen mehr als die Gruppe read (Labor 2026-11-26). Von Hand gebautes JSON wie in $cfmNotify:
# :serialize schriebe Ziffern-Strings als Zahl und Umlaute nicht als UTF-8. Felder je Gerät (englisch seit 0.9.0,
# DG1.7.2): silent (since = letzter Status, nur wenn silent), ring, intended (Release-Version des Rings), live
# (angewendete), apply ("ok" oder der Fehler), ros, rosNew (neuere Version aus dem täglichen Abruf, nur mit
# notify.url), update (Zustand von $cfmUpgrade), license (nur der Manager als CHR); dazu messages
# [{key;text;since}] mit denselben Zuständen wie $cfmNotify. cur/fl/lic/chr aus $cfmNotifyTick0
:global cfmFleet do={
  :global cfmJStr; :global cfmJson; :global cfmVerGe; :global cfmFleetX; :global cfmFleetM
  :local sc [/system/script/find where name="cfm-fleet"]
  # since je Meldung: aus dem letzten Stand (nach einem Neustart des Managers aus dem Skript; vor 0.9.0 deutsch)
  :if ([:typeof $cfmFleetM] != "array") do={
    :set cfmFleetM ({})
    :local o ({})
    :if ([:len $sc] > 0) do={ :onerror e in={ :set o [:deserialize from=json [/system/script/get $sc source]] } do={} }
    :local om ($o->"messages")
    :if ([:typeof $om] != "array") do={ :set om ($o->"meldungen") }
    :foreach m in=$om do={
      :local k [:tostr ($m->"key")]
      :if ($k ~ "^stumm:") do={ :set k ("silent:" . [:pick $k 6 [:len $k]]) }
      :if ($k ~ "^lizenz:") do={ :set k ("license:" . [:pick $k 7 [:len $k]]) }
      :local s [:tonum ($m->"since")]
      :if ([:typeof $s] != "num") do={ :set s [:tonum ($m->"seit")] }
      :set ($cfmFleetM->$k) $s
    }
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
  # silent mit festem Text (der von $cfmNotify nennt die Minuten und änderte sich jede Minute)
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
  :global cfmLower
  :global cfmG; :global cfmLoadData; :global cfmInvLoad; :global cfmJson; :global cfmMB; :global cfmNow
  :global cfmEnrolled; :global cfmRings; :global cfmWrite; :global cfmNotify; :global cfmNotifyLic
  :global cfmRosLatest; :global cfmVerGe; :global cfmNotifySync
  $cfmLoadData
  :local nc ($cfmG->"notify")
  # ohne notify.url nur cfm-fleet (TODO 99), keine Meldungen
  :local nourl ([:len [:tostr ($nc->"url")]] = 0)
  :local stale 1800
  :if ([:len [:tostr ($nc->"stale")]] > 0) do={ :set stale ([:tonsec [:totime ($nc->"stale")]] / 1000000000) }
  :local lw 14
  :if ([:len [:tostr ($nc->"licWarn")]] > 0) do={ :set lw ([:tonsec [:totime ($nc->"licWarn")]] / 86400000000000) }
  # Zertifikate (TODO 25, DS3.6.1): Meldung, wenn eins in weniger als tlsWarn abläuft (Erneuerung hängt)
  :local tw 14
  :if ([:len [:tostr ($nc->"tlsWarn")]] > 0) do={ :set tw ([:tonsec [:totime ($nc->"tlsWarn")]] / 86400000000000) }
  :local b [$cfmMB]
  :local now [$cfmNow]
  :local rg [$cfmRings]
  # aktuelle Probleme: Schlüssel "<art>:<gerät>" -> Text
  :local cur ({})
  # je Gerät für cfm-fleet ($cfmFleet): {silent;since;ring;intended;live;apply;ros;upg}
  :local fl ({})
  :foreach name,d in=[$cfmInvLoad] do={
    :if ([$cfmEnrolled $d]) do={
      :local s [$cfmJson ($b . "/state/" . [$cfmLower $name] . "/status.dat")]
      :local res [:tostr ($s->"res")]
      :local p ""
      :if ([:len $res] > 0 and $res != "ok") do={ :set p $res }
      # bad wie in $cfmStatus: nur solange sie nicht älter ist als IST oder SOLL ist
      :local bv [:tonum ($s->"bad")]
      :local iv [:tonum ($s->"v")]; :if ([:typeof $iv] != "num") do={ :set iv 0 }
      :local sv0 [:tonum ($rg->("r" . ($d->"ring")))]; :if ([:typeof $sv0] != "num") do={ :set sv0 0 }
      :if ([:typeof $bv] = "num" and ($bv >= $iv or $bv = $sv0)) do={ :set p ("bad v" . $bv . " " . $p) }
      :if ([:len $p] > 0) do={ :set ($cur->("apply:" . $name)) ({%NTF092 p=$p%}) }
      :local sn [:tonum ($s->"seen")]
      :if ([:typeof $sn] = "num" and ($now - $sn) > $stale) do={ :set ($cur->("silent:" . $name)) ({%NTF015 sn=(($now - $sn) / 60)%}) }
      :if ([:tostr ($s->"wfb")] = "1") do={ :set ($cur->("wlan:" . $name)) {%NTF016%} }
      # von BPDU-Guard gesperrte Ports (TODO 100): Der Port bleibt aus, bis ihn jemand aus- und einschaltet
      :if ([:len ($s->"bpdu")] > 0) do={ :set ($cur->("bpdu:" . $name)) ({%NTF017 bpdu=[:tostr ($s->"bpdu")]%}) }
      # TLS (TODO 25, DS3.6.1): Fehler des Agents (CSR, Import) oder Ablauf in weniger als tlsWarn Tagen. Ohne
      # Zertifikat (d = -1, z.B. kurz nach dem Einschalten) keine Meldung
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
  # Lizenz des Managers selbst (nur CHR hat next-renewal-at/deadline-at)
  :local lic ({})
  :onerror x in={ :set lic [/system/license/get] } do={}
  :local lm [$cfmNotifyLic now=[/system/clock/get date] renew=($lic->"next-renewal-at") deadline=($lic->"deadline-at") warn=$lw]
  :if ([:len $lm] > 0) do={ :set ($cur->("license:" . [/system/identity/get name])) ({%NTF098 lm=$lm%}) }
  :global cfmFleet
  :onerror e in={ $cfmFleet cur=$cur fl=$fl b=$b now=$now lic=$lm chr=([:len [:tostr ($lic->"deadline-at")]] > 0) } do={ :log warning ({%NTF021 e=$e%}) }
  :if ($nourl) do={ :return 0 }
  # Wechsel gegen meta/notify.dat melden
  :local f ($b . "/meta/notify.dat")
  :local nj [$cfmJson $f]
  # Übergang auf 0.9.0 (DG1.7.2): offene Meldungen mit deutschem Schlüssel umbenennen - sonst gingen ein "off"
  # für stumm:/lizenz: und ein "on" für silent:/license: raus. Gespeichert mit der nächsten Änderung, bis dahin
  # in jedem Tick
  :local a0 ($nj->"act")
  :if ([:typeof $a0] = "array") do={
    :local mv ({})
    :foreach k,a in=$a0 do={
      :if ($k ~ "^stumm:") do={ :set ($mv->$k) ("silent:" . [:pick $k 6 [:len $k]]) }
      :if ($k ~ "^lizenz:") do={ :set ($mv->$k) ("license:" . [:pick $k 7 [:len $k]]) }
    }
    :foreach k,nk in=$mv do={ :set ($a0->$nk) ($a0->$k); :set ($a0->$k) }
    :set ($nj->"act") $a0
  }
  :local sr [$cfmNotifySync cur=$cur a0=($nj->"act") now=$now]
  :local n ($sr->"n")
  :local down ($sr->"down")
  :local chg ($sr->"chg")
  :set ($nj->"act") ($sr->"act")
  # Neue RouterOS-Version (TODO 64). Versionen als Text mit Präfix v gespeichert - :deserialize machte aus
  # "7.24.5" eine IP-Adresse. rosv = zuletzt gesehene, roso = gemeldet und offen ("" = keine).
  # Geräte älter als Version $1 (aufgenommen, mit bekannter Version) -> " name=ver …"
  :local older do={
    :global cfmLower
    :global cfmInvLoad; :global cfmEnrolled; :global cfmJson; :global cfmVerGe
    :local o ""
    :foreach name,d in=[$cfmInvLoad] do={
      :if ([$cfmEnrolled $d]) do={
        :local rv [:tostr ([$cfmJson ($b . "/state/" . [$cfmLower $name] . "/status.dat")]->"ros")]
        :set rv [:pick $rv 0 [:find ($rv . " ") " "]]
        :if ([:len $rv] > 0 and ![$cfmVerGe $rv $1]) do={ :set o ($o . " " . $name . "=" . $rv) }
      }
    }
    :return $o
  }
  # Übergang vom Stand vor TODO 64 (ros nur einmal gemeldet): Die zuletzt gemeldete Version gilt als offen,
  # das "off" kommt, sobald alle Geräte sie haben
  :if ([:typeof ($nj->"roso")] = "nothing") do={ :set ($nj->"roso") [:tostr ($nj->"rosv")]; :set chg true }
  :local ro [:tostr ($nj->"roso")]
  # offene Version erledigt: in jedem Tick, braucht upgrade.mikrotik.com nicht
  :if (!$down and [:len $ro] > 1) do={
    :local ov [:pick $ro 1 [:len $ro]]
    :if ([:len [$older $ov b=$b]] = 0) do={
      :if ([$cfmNotify ev="ros" host="" st="off" msg=({%NTF093 ov=$ov%}) key=("ros:" . $ov) ver=$ov]) do={
        :set ($nj->"roso") ""; :set ro ""; :set n ($n + 1); :set chg true
      } else={ :set down true }
    }
  }
  # Ein später aufgenommenes (oder zurückgestuftes) Gerät ist älter als die zuletzt gesehene Version: Meldung wieder
  # öffnen (TODO 64) - in jedem Tick, ohne upgrade.mikrotik.com; das "off" kommt wie oben, sobald alle sie haben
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
  # einmal am Tag nach einer neuen Version fragen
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
        # eine ältere offene Version zuerst schließen: beim Empfänger bleibt nie mehr als eine offen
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
