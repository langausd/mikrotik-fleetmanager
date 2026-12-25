# ============================================================
# cfm lib/mgr-auto.rsc – Manager-Funktionen: Automatik
#   $cfmTick (Scheduler cfm-mgr-tick, Intervall global.rsc "mgrTick"), $cfmOnbTickRun (Scheduler
#   cfm-mgr-onb-tick, fest 1m), $cfmAutoPromote, $cfmSecretSync, $cfmFollow (Scheduler cfm-mgr-follow,
#   Nachfassen nach einem Push), $cfmHookState, $cfmMirror, $cfmPromoteManager; Benachrichtigungen: lib/mgr-notify.rsc
# ============================================================
# ---------- Automatik (Scheduler cfm-mgr-tick) ----------
:global cfmAutoPromote do={
  :global cfmSt
  :global cfmRings; :global cfmInvLoad; :global cfmJson; :global cfmMB; :global cfmNow; :global cfmPromote
  :global cfmG; :global cfmEnrolled
  :local rg [$cfmRings]
  :local b [$cfmMB]
  :local now [$cfmNow]
  :foreach r in={1;2} do={
    :local prev ($rg->("r" . ($r - 1)))
    :if (($rg->("r" . $r)) != $prev) do={
      :local soak [:tostr [:pick ($cfmG->"ringSoak") ($r - 1)]]
      :if ($soak != "manual" and ($now - [:tonum ($rg->("t" . ($r - 1)))]) > ([:tonsec [:totime $soak]] / 1000000000)) do={
        :local ok true
        # nicht aufgenommene Geräte (Platzhalter) melden nie einen Status und hielten den Ring sonst auf
        :foreach name,d in=[$cfmInvLoad] do={
          :if ([:tonum ($d->"ring")] = ($r - 1) and [$cfmEnrolled $d]) do={
            :local s [$cfmSt $name]
            :if (($s->"v") != $prev or ($s->"res") != "ok" or [:len [:tostr ($s->"pending")]] > 0) do={ :set ok false }
          }
        }
        :if ($ok) do={ $cfmPromote ring=$r; :return true }
      }
    }
  }
  :return false
}

:global cfmSecretSync do={
  :global cfmSt
  :global cfmInvLoad; :global cfmJson; :global cfmMB; :global cfmSecretPush; :global cfmNow; :global cfmSpTry
  :local b [$cfmMB]
  :local vv [:tonum ([$cfmJson ($b . "/meta/vault.dat")]->"ver")]
  :if ($vv = 0) do={ :return 0 }
  :if ([:typeof $cfmSpTry] != "array") do={ :set cfmSpTry ({}) }
  :local now [$cfmNow]
  :foreach name,d in=[$cfmInvLoad] do={
    :local s [$cfmSt $name]
    :local sv [:tostr ($s->"sv")]
    :local p [:find $sv "sv="]
    :if ([:typeof $p] != "nil") do={ :set sv [:pick $sv ($p + 3) [:len $sv]] }
    :if (($s->"res") = "ok" and [:tonum $sv] != $vv and ($now - [:tonum ($cfmSpTry->$name)]) > 900) do={
      :set ($cfmSpTry->$name) $now
      $cfmSecretPush host=$name
    }
  }
}

# Nachfassen nach einem Push (Befund 2026-10-28): Legt der Apply auf einem CAPsMAN eine neue Master-SSID
# an, fehlt ihrem Profil die Passphrase - er bleibt aus, bis der Secret-Push kommt ($cfmPskMissing meldet
# SV 0), mit dem allgemeinen Tick bis zu mgrTick ohne WLAN. $cfmPush trägt angestoßene CAPsMAN-Geräte
# deshalb in meta/follow.dat ein (Name -> Zeitpunkt), der Scheduler cfm-mgr-follow holt alle 30 s ihren
# Status ab. Meldet einer einen Lauf seit dem Push mit veraltetem SV, pusht er die Secrets sofort. Nach
# 10 min ohne Meldung übernimmt wieder der allgemeine Tick ($cfmSecretSync); leer, entfernt er sich.
:global cfmFollowAdd do={
  :global cfmMB; :global cfmJson; :global cfmWrite
  :local f ([$cfmMB] . "/meta/follow.dat")
  :local q [$cfmJson $f]
  :foreach n,t in=$1 do={ :set ($q->$n) $t }
  $cfmWrite $f [:serialize to=json $q]
  :if ([:len [/system/scheduler/find where name="cfm-mgr-follow"]] = 0) do={
    /system/scheduler/add name="cfm-mgr-follow" interval=30s comment="cfm-sys:follow" on-event=(":if ([:len [/system/script/job/find where script=\"cfm-mgr-follow\"]] < 2) do={ :global cfmTickBusy; :if (\$cfmTickBusy != true) do={ :onerror e in={ /system script run cfm-mgr; :global cfmFollow; \$cfmFollow } do={ :log warning (\"" . {%MGR057%} . "\" . \$e) } } }")
  }
}

:global cfmFollow do={
  :global cfmSt
  :global cfmMB; :global cfmJson; :global cfmWrite; :global cfmNow; :global cfmCollect; :global cfmSecretPush
  :global cfmSpTry; :global cfmFileEx
  :local b [$cfmMB]
  :local f ($b . "/meta/follow.dat")
  :local vv [:tonum ([$cfmJson ($b . "/meta/vault.dat")]->"ver")]
  :if ([:typeof $vv] != "num") do={ :set vv 0 }
  :local now [$cfmNow]
  :local rest ({})
  :foreach name,t in=[$cfmJson $f] do={
    :local done (($now - [:tonum $t]) > 600)
    :if (!$done) do={
      $cfmCollect host=$name
      :local s [$cfmSt $name]
      # seen = Start des Laufs, der den Status geschrieben hat: erst ein Lauf nach dem Push zählt
      :if ([:tonum ($s->"seen")] >= [:tonum $t]) do={
        :set done true
        :local sv [:tostr ($s->"sv")]
        :local p [:find $sv "sv="]
        :if ([:typeof $p] != "nil") do={ :set sv [:pick $sv ($p + 3) [:len $sv]] }
        :if (($s->"res") = "ok" and $vv > 0 and [:tonum $sv] != $vv) do={
          :log info ({%AUT001 name=$name sv=$sv vv=$vv%})
          :if ([:typeof $cfmSpTry] != "array") do={ :set cfmSpTry ({}) }
          :set ($cfmSpTry->$name) $now
          $cfmSecretPush host=$name
        }
      }
    }
    :if (!$done) do={ :set ($rest->$name) $t }
  }
  :if ([:len $rest] > 0) do={ $cfmWrite $f [:serialize to=json $rest] } else={
    :if ([$cfmFileEx $f]) do={ /file/remove $f }
    /system/scheduler/remove [find where name="cfm-mgr-follow"]
  }
}

:global cfmHookState do={
  :global cfmMB; :global cfmJson; :global cfmWrite; :global cfmHook
  :local b [$cfmMB]
  # Signatur über Name + Änderungszeit aller Exporte/Audits (Strings lassen sich
  # in RouterOS nicht mit < / > vergleichen)
  :local all ""
  :foreach f in=[/file/find where name~("^" . $b . "/state/(.*/(export.rsc|audit.txt)|topology.md)\$")] do={
    :set all ($all . [/file/get $f name] . "@" . [:tostr [/file/get $f last-modified]] . ";")
  }
  :local sig [:convert $all transform=md5 to=hex]
  :local hf ($b . "/meta/hook.dat")
  :local hj [$cfmJson $hf]
  :if ([:len $all] > 0 and $sig != ($hj->"state")) do={
    :set ($hj->"state") $sig
    $cfmWrite $hf [:serialize to=json $hj]
    $cfmHook ev="state"
  }
}

# Verzeichnis für den Spiegel (DM3.4): welche Dateien der Backup braucht, je mit Größe und Änderungszeit - als
# <cfmRamB>/mirror.idx im RAM des Primary. Der Backup lädt damit nur, was sich geändert hat, statt alle 5-10 min alles.
# "t" = letzter Tick des Primary (tick=yes setzt ihn): Daran sieht der Backup, dass der Tick noch läuft
:global cfmMirIdx do={
  :global cfmMB; :global cfmRamB; :global cfmWrite; :global cfmNow; :global cfmMirTick
  # nach einem Neustart zählt der erste Aufruf als Tick, sonst meldete der Backup bis zum ersten Tick einen Ausfall
  :if ([:tostr $tick] = "yes" or [:typeof $cfmMirTick] != "num") do={ :set cfmMirTick [$cfmNow] }
  :local b [$cfmMB]
  :local l ({})
  :foreach f in=[/file/print as-value proplist=name,size,last-modified where type!="directory" and name~("^" . $b . "/(meta/(rings\\.dat|inventory\\.rsc|vault\\.dat|(keys|hostkeys)/.*)|live/m/.*|state/[^/]+/(status\\.dat|export\\.rsc|audit\\.txt))\$")] do={
    :local n [:tostr ($f->"name")]
    :set ($l->[:pick $n ([:len $b] + 1) [:len $n]]) ([:tostr ($f->"size")] . "@" . [:tostr ($f->"last-modified")])
  }
  $cfmWrite ([$cfmRamB] . "/mirror.idx") [:serialize to=json ({"t"=("t" . [:tonum $cfmMirTick]);"f"=$l})]
  :return [:len $l]
}

# Spiegel des Backup-Managers. Höchstens alle 5 min; nie zwei Läufe zugleich (Sperre cfmMirBusy: zwei Abrufe in
# dieselbe Datei - z.B. ein großes Paket - löschen sich gegenseitig die Teildatei, Labor 2026-11-05). Der Tick
# überspringt den Lauf dann, wait=yes (Aufruf von Hand) wartet; eine Sperre älter als 30 min gilt als liegengeblieben.
# Mit dem Verzeichnis des Primary ($cfmMirIdx) kommen nur geänderte Dateien (cfmMirHave = Stand je Datei, nur im RAM:
# nach einem Neustart einmal alle, geschrieben wird auch dann nur, was anders ist). Ohne Verzeichnis (Primary noch auf
# 0.9.2) wie dort alles
:global cfmMirror do={
  :global cfmLower
  :global cfmFileEx; :global cfmMB; :global cfmConf; :global cfmJson; :global cfmInvLoad; :global cfmNow; :global cfmMirT; :global cfmRings
  :global cfmDevUser; :global cfmMirBusy; :global cfmRamB; :global cfmWrite; :global cfmMirHave; :global cfmMirTickP
  :local now [$cfmNow]
  :if (($now - [:tonum $cfmMirT]) < 300) do={ :return false }
  :if ([:typeof $cfmMirBusy] = "num" and ($now - $cfmMirBusy) < 1800) do={
    :if ($wait != "yes") do={ :return false }
    :while ([:typeof $cfmMirBusy] = "num" and ([$cfmNow] - $cfmMirBusy) < 1800) do={ :delay 5s }
    :set now [$cfmNow]
  }
  :set cfmMirBusy $now
  :set cfmMirT $now
  :local ok true
  :onerror me in={
  /system/script/run cfm-conf
  :local b [$cfmMB]
  :local root ("sftp://" . [:pick ($cfmConf->"mgrs") 0] . "/")
  :local src ($root . ($cfmConf->"path") . "/")
  :local u ($cfmConf->"user")
  # Flag statt :return im :onerror-Block (dort verlässt :return die Funktion nicht)
  :local get do={ :local ok false; :onerror e in={ /tool/fetch url=($s . $r) user=$u dst-path=$l as-value; :set ok true } do={}; :return $ok }
  :global cfmMirLast
  :if ([:typeof $cfmMirHave] != "array") do={ :set cfmMirHave ({}) }
  # Verzeichnis: auf der RAM-Disk des Primary, bei einem Primary mit flash/ in cfm/ (dort RAM)
  :local tf ([$cfmRamB] . "/mirror.new")
  :local ix ({})
  :foreach p in={"cfm-ram/mirror.idx";"cfm/mirror.idx"} do={
    :if ([:len $ix] = 0) do={ :if ([$get s=$root u=$u r=$p l=$tf]) do={ :set ix [$cfmJson $tf] } }
  }
  :local fx ($ix->"f")
  :local hasIx ([:len $fx] > 0)
  :if ($hasIx) do={ :set cfmMirLast $now; :set cfmMirTickP [:tonum [:pick [:tostr ($ix->"t")] 1 99]] }
  # eine Datei spiegeln: r= Pfad unter der Ablage. Über den RAM, in die Ablage nur bei anderem Inhalt; größer als ~60 KB
  # (/file/get liest sie nicht) direkt. true = Datei ist da und auf dem Stand des Primary
  :local mir do={
    :global cfmMirHave; :global cfmFileEx; :global cfmWrite; :global cfmRead
    :local sg ""
    :if ($hx) do={
      :set sg [:tostr ($fx->$r)]
      :if ([:len $sg] = 0) do={ :return false }
      :if ([:tostr ($cfmMirHave->$r)] = $sg and [$cfmFileEx ($b . "/" . $r)]) do={ :return true }
    }
    :local ok false
    :if ($hx and [:tonum [:pick $sg 0 [:find $sg "@"]]] > 60000) do={
      :onerror e in={ /tool/fetch url=($s . $r) user=$u dst-path=($b . "/" . $r) as-value; :set ok true } do={}
    } else={
      :onerror e in={
        /tool/fetch url=($s . $r) user=$u dst-path=$t as-value
        :local c [$cfmRead $t]
        :if ([:len $c] > 0) do={ $cfmWrite ($b . "/" . $r) $c; :set ok true }
      } do={}
    }
    :if ($ok and $hx) do={ :set ($cfmMirHave->$r) $sg }
    :return $ok
  }
  # erfolgreicher Abruf = Primary erreichbar (Überwachung durch den Backup, $cfmNotifyBackupTick)
  :if ([$mir s=$src u=$u r="meta/rings.dat" b=$b t=$tf fx=$fx hx=$hasIx]) do={ :set cfmMirLast $now }
  :foreach f in={"meta/inventory.rsc";"meta/vault.dat"} do={ $mir s=$src u=$u r=$f b=$b t=$tf fx=$fx hx=$hasIx }
  :local rg [$cfmRings]
  :foreach r in={"r0";"r1";"r2";"latest"} do={
    :local v ($rg->$r)
    :if ([:len [:tostr $v]] > 0 and ![$cfmFileEx ($b . "/archive/v" . $v . "/index.dat")]) do={
      :local ip ("archive/v" . $v . "/")
      # Hilfsdatei ohne führenden Punkt (RouterOS listet Dotfiles nicht in /file).
      # index.dat erst schreiben, wenn ALLE Dateien da sind – sonst beim nächsten Lauf erneut.
      :if ([$get s=$src u=$u r=($ip . "index.dat") l=$tf]) do={
        :local ax ([$cfmJson $tf]->"files")
        :local okAll ([:len $ax] > 0)
        :foreach rel,h in=$ax do={
          # in der vorigen Version unverändert: kopieren statt laden
          :local lp ($b . "/" . $ip . $rel)
          :local pv ($b . "/archive/v" . ([:tonum $v] - 1) . "/" . $rel)
          :local done false
          :onerror e in={
            :if ([$cfmFileEx $pv]) do={
              :if ([:convert [/file/get $pv contents] transform=sha512 to=hex] = $h) do={
                :onerror e2 in={ /file/remove [find where name=$lp] } do={}
                /file/copy $pv name=$lp
                :set done true
              }
            }
          } do={}
          :if (!$done) do={ :if (![$get s=$src u=$u r=($ip . $rel) l=$lp]) do={ :set okAll false } }
        }
        :if ($okAll) do={ $get s=$src u=$u r=($ip . "index.dat") l=($b . "/" . $ip . "index.dat") } else={ :log warning ({%AUT002 v=$v%}) }
      }
    }
  }
  :global cfmKhPin; :local khp false; :onerror e in={ :set khp [$cfmKhPin] } do={}
  :foreach name,d in=[$cfmInvLoad] do={
    # Dateiname aus der Seriennummer: Die System-ID einer CHR kann "/" enthalten (TODO 42)
    :local sfn ""
    :for i from=0 to=([:len ($d->"serial")] - 1) do={ :local c [:pick ($d->"serial") $i]; :if ($c = "/") do={ :set c "_" }; :set sfn ($sfn . $c) }
    $mir s=$src u=$u r=("live/m/" . $sfn . ".mf") b=$b t=$tf fx=$fx hx=$hasIx
    # SFTP-User der Geräte (DS2.5), gesperrt bis zur Beförderung: Der Spiegel kann älter sein als der
    # Primary, ein Gerät darf daraus nur nach $cfmPromoteManager ziehen. Nicht für dieses Gerät selbst -
    # sein Agent überspringt die eigenen Adressen, solange der User fehlt (TODO 44)
    :local own ([:len [/ip/address/find where address~("^" . [:tostr ($d->"ip")] . "/")]] > 0)
    :if ([$mir s=$src u=$u r=("meta/keys/" . [$cfmLower $name] . ".pem") b=$b t=$tf fx=$fx hx=$hasIx] and !$own) do={ $cfmDevUser name=$name serial=($d->"serial") dis=yes }
    :foreach f in={"status.dat";"export.rsc";"audit.txt"} do={ $mir s=$src u=$u r=("state/" . [$cfmLower $name] . "/" . $f) b=$b t=$tf fx=$fx hx=$hasIx }
    # Host-Keys (DS1.5.1): auch der Backup prüft sie mit sshHostKeys=pin
    :if ($khp) do={ $mir s=$src u=$u r=("meta/hostkeys/" . [$cfmLower $name] . ".pub") b=$b t=$tf fx=$fx hx=$hasIx }
  }
  :onerror e in={ /file/remove $tf } do={}
  :global cfmKhLocal; :if ($khp) do={ :onerror e in={ $cfmKhLocal } do={} }
  # RouterOS-Aufträge und ihre Pakete (TODO 7): Nach einer Beförderung bauen die Manifeste auf meta/upgrade.dat
  # auf, die Geräte laden die Pakete dann hier. Pfad im Auftrag auf die eigene Ablage umschreiben (pkgPath kann
  # abweichen). Nur Pakete offener Aufträge, je Datei nur einmal (Größe stimmt); zu wenig Platz: Warnung, der
  # Auftrag selbst wird trotzdem gespiegelt (die Geräte melden dann den fehlenden Download)
  :global cfmPkgDir; :global cfmWrite
  :local uf ([$cfmRamB] . "/upgrade.new")
  :local got [$get s=$src u=$u r="meta/upgrade.dat" l=$uf]
  # Primary erreichbar (rings.dat kam eben), aber keine Auftragsdatei: keine offenen Aufträge
  :if ($got or $cfmMirLast = $now) do={
    :local ord ({})
    :if ($got) do={ :set ord [$cfmJson $uf] }
    :local pd [$cfmPkgDir]
    :local need ({})
    :foreach name,o in=$ord do={
      :local rp [:tostr ($o->"path")]
      :if ([:len $rp] > 0 and [:typeof ($o->"files")] = "array") do={
        :local ver [:pick [:tostr ($o->"rv")] 1 99]
        :local lp ($pd . "/" . $ver)
        :set ($need->$ver) 1
        :foreach pf in=($o->"files") do={
          :local fn [:tostr ($pf->0)]
          :local sz [:tonum ($pf->1)]
          :local have 0
          :onerror e in={ :set have [/file/get [find where name=($lp . "/" . $fn)] size] } do={}
          :if ($have != $sz) do={
            :if (([/system/resource/get free-hdd-space] - $sz) < 10485760) do={
              :log warning ({%AUT003 fn=$fn sz=($sz / 1048576)%})
            } else={
              :if (![$get s=("sftp://" . [:pick ($cfmConf->"mgrs") 0] . "/") u=$u r=($rp . "/" . $fn) l=($lp . "/" . $fn)]) do={ :log warning ({%AUT004 fn=$fn%}) }
            }
          }
        }
        :set ($o->"path") $lp
        :set ($ord->$name) $o
      }
    }
    :if ([:len $ord] > 0) do={ $cfmWrite ($b . "/meta/upgrade.dat") [:serialize to=json $ord] } else={ :onerror e in={ /file/remove [find where name=($b . "/meta/upgrade.dat")] } do={} }
    :onerror e in={ /file/remove [find where name=$uf] } do={}
    # Paketversionen ohne offenen Auftrag löschen (der Primary räumt seine eigene Ablage selbst auf)
    :foreach f in=[/file/find where name~("^" . $pd . "/[^/]+\$") and type="directory"] do={
      :local fv [:pick [/file/get $f name] ([:len $pd] + 1) 99]
      :if ([:typeof ($need->$fv)] = "nothing") do={ /file/remove $f; :log info ({%AUT005 fv=$fv%}) }
    }
  }
  # der Spiegel wächst sonst unbegrenzt (gleiche Regel wie auf dem Primary)
  :global cfmArchivePrune; $cfmArchivePrune
  } do={ :set ok false; :log warning ({%AUT006 me=$me%}) }
  :set cfmMirBusy
  :return $ok
}

:global cfmPromoteManager do={
  :global cfmMB; :global cfmWrite; :global cfmRings
  :local b [$cfmMB]
  :local v ([$cfmRings]->"latest")
  $cfmWrite ($b . "/meta/PROMOTED") ("promoted " . [/system/clock/get date])
  :foreach f in=[/file/find where name~("^" . $b . "/archive/v" . $v . "/") and type!="directory"] do={
    :local n [/file/get $f name]
    :local rel [:pick $n ([:len ($b . "/archive/v" . $v)] + 1) [:len $n]]
    :if ($rel != "index.dat") do={ $cfmWrite ($b . "/work/" . $rel) [/file/get $f contents] }
  }
  # Geräte-User freischalten, den eigenen anlegen (DS2.5): ab hier ziehen die Geräte - und der eigene
  # Agent - bei diesem Manager
  :global cfmDevUsersOn
  :put ({%AUT007 devUsersOn=[$cfmDevUsersOn]%})
  :put ({%AUT008 v=$v%})
}

:global cfmTick do={
  :global cfmIsPrimary; :global cfmMirror; :global cfmAutoPromote; :global cfmSecretSync
  :global cfmHookState; :global cfmVaultBackup; :global cfmJson; :global cfmMB; :global cfmVaultGet
  :onerror e in={
    :if ([$cfmIsPrimary]) do={
      # Schrittmarken im Log: bleibt ein Lauf hängen, zeigt die letzte Zeile, wo
      :log info {%AUT009%}
      :global cfmCollect; $cfmCollect
      :log info {%AUT010%}
      $cfmAutoPromote
      :log info {%AUT011%}
      $cfmSecretSync
      :log info {%AUT012%}
      :global cfmUpgTick; $cfmUpgTick
      :log info {%AUT013%}
      :global cfmNetTick; $cfmNetTick
      :log info {%AUT014%}
      $cfmHookState
      :log info {%AUT015%}
      :global cfmNotifyTick; $cfmNotifyTick
      # beendete Mitschnitte abholen ($cfmSniff, lib/mgr-sniff.rsc)
      :global cfmSniffTick; $cfmSniffTick
      :global cfmDevUserSync; $cfmDevUserSync
      :global cfmMirIdx; $cfmMirIdx tick=yes
      :local vj [$cfmJson ([$cfmMB] . "/meta/vault.dat")]
      # als String vergleichen: [:tonum nothing] ist nil, und "3 != nil" ist weder wahr noch falsch
      :if ([:tostr ($vj->"ver")] != [:tostr ($vj->"bver")] and [:len [$cfmVaultGet "vaultpw"]] > 0) do={ $cfmVaultBackup }
      :log info {%AUT016%}
    } else={
      $cfmMirror
      :global cfmDevUserSync; $cfmDevUserSync del=yes
      :global cfmNotifyBackupTick; $cfmNotifyBackupTick
    }
  } do={ :log warning ({%AUT017 e=$e%}) }
}

# Eigener, schneller Tick nur fürs Onboarding (Scheduler cfm-mgr-onb-tick, fest 1m): der
# allgemeine Tick (cfm-mgr-tick) ist über global.rsc "mgrTick" konfigurierbar und meist deutlich
# langsamer (Default 10m) - eine laufende Onboarding-Sitzung (DHCP-Warten, Probe, Fail-safe-Timer)
# würde sonst proportional langsamer voranschreiten.
:global cfmOnbTickRun do={
  :global cfmIsPrimary; :global cfmOnbTick
  :onerror e in={ :if ([$cfmIsPrimary]) do={ $cfmOnbTick } } do={ :log warning ({%AUT018 e=$e%}) }
}
