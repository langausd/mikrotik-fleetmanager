# ============================================================
# cfm lib/mgr-ros.rsc – Manager-Funktionen: RouterOS-Pakete und -Updates (DV1.2)
#   $cfmUpgrade ver=<x.y.z> host=<n>|ring=<r>|all=yes [at="YYYY-MM-DD HH:MM"]
#   $cfmUpgrade ver=<x.y.z> host=..|ring=..|all=yes check=yes   Probe ohne Auftrag und ohne Download:
#                     Pakete, fehlende Dateien, Bedarf und freier Platz je Gerät
#   $cfmUpgrade cancel=yes host=..|ring=..|all=yes        $cfmUpgrade   (offene Aufträge)
#   $cfmPkgPrune      nicht mehr genutzte Paketversionen löschen (läuft automatisch)
#   (Übersicht aller Befehle: lib/mgr-core.rsc)
#
# Ablauf: Vor dem Rollout lädt der Manager alle Pakete (routeros + Zusatzpakete) für alle
# betroffenen Architekturen von download.mikrotik.com nach <pkgPath>/<ver>/ (ohne Internet: von Hand
# ablegen, $cfmUpgrade nennt alle fehlenden) und prüft die NPK-Kennung. Geräte, deren gemeldeter
# freier Platz nicht reicht, bekommen keinen Auftrag (TODO 38). Erst wenn alle Pakete da
# sind, landet der Auftrag im signierten Manifest der Geräte (Feld "ros"). Der Agent prüft den Platz
# erneut, holt die Pakete per SFTP vom Manager, prüft die Größe und startet sofort oder zum Zeitpunkt at neu
# (bei älterer Zielversion per /system/package/downgrade). Die Echtheit der Pakete prüft
# RouterOS beim Installieren selbst (signierte npk). Erledigte Aufträge trägt $cfmUpgTick aus.
# Auftragswerte tragen ein Präfix ("rv"="v7.25", "at"="@2026-10-01 02:00", "id"="i…"), weil
# :deserialize Strings wie "7.25.1" in IP-Adressen und Datumsangaben in Zeitwerte umwandelt.
# ============================================================

# "YYYY-MM-DD HH:MM" -> Zahl JJJJMMTTHHMM (Strings lassen sich nicht mit < / > vergleichen)
:global cfmDtNum do={
  :local s [:tostr $1]
  :return [:tonum ([:pick $s 0 4] . [:pick $s 5 7] . [:pick $s 8 10] . [:pick $s 11 13] . [:pick $s 14 16])]
}

# Paketablage: pkgPath aus global.rsc (z.B. USB/NVMe bei kleinem Flash), sonst <cfm>/pkg
:global cfmPkgDir do={
  :global cfmG; :global cfmMB
  :local p [:tostr ($cfmG->"pkgPath")]
  :if ([:len $p] = 0) do={ :set p ([$cfmMB] . "/pkg") }
  :return $p
}

# Echtes RouterOS-Paket? NPK-Kennung in den ersten vier Bytes (1e f1 d0 ba) statt einer Mindestgröße
# (TODO 37: ups-<ver>-arm.npk hat nur ~45 KB, eine Fehlerseite kann größer sein). Ohne /file/read
# (ältere RouterOS-Versionen) bleibt die Größe als grobe Prüfung.
:global cfmPkgOk do={
  :local ok false
  :local rd false
  :onerror e in={
    :local r [/file/read file=$1 chunk-size=4 as-value]
    :set rd true
    :set ok ([:convert ($r->"data") to=hex] = "1ef1d0ba")
  } do={}
  :if (!$rd) do={ :set ok ([/file/get [find where name=$1] size] >= 20000) }
  :return $ok
}

# Paket <pkg>-<ver>[-<arch>].npk bereitstellen (laden, falls es fehlt; dl=no: nur nachsehen)
# -> {"fn"=Dateiname;"sz"=Größe;"err"=""|Grund}. Kein :error, damit $cfmUpgrade alle fehlenden
# Pakete auf einmal nennen kann (Manager ohne Internet: Dateien von Hand ablegen, TODO 37)
:global cfmPkgFetch do={
  :global cfmPkgDir; :global cfmPkgOk
  :local sfx ("-" . $arch)
  :if ($arch ~ "^x86") do={ :set sfx "" }
  :local fn ($pkg . "-" . $ver . $sfx . ".npk")
  :local lp ([$cfmPkgDir] . "/" . $ver . "/" . $fn)
  :local r ({"fn"=$fn;"sz"=0;"err"=""})
  :global cfmFileEx
  :if (![$cfmFileEx $lp]) do={
    :if ($dl = "no") do={ :set ($r->"err") {%ROS036%}; :return $r }
    :local url ("https://download.mikrotik.com/routeros/" . $ver . "/" . $fn)
    # Bis zu drei Versuche (5 s, 20 s Pause): Einzelne Abbrüche ("Bad message") kamen im Labor wiederholt vor,
    # der nächste Versuch gelang jeweils. Auch eine Datei ohne NPK-Kennung (abgeschnitten) lädt neu.
    :local fe ""
    :local n 0
    :local done false
    :while (!$done and $n < 3) do={
      :set n ($n + 1)
      :set fe ""
      :if ($n = 1) do={ :put ({%ROS037 url=$url%}) } else={ :put ({%ROS038 url=$url n=$n%}) }
      :onerror e in={ /tool/fetch url=$url dst-path=$lp as-value } do={ :set fe $e }
      :if ([:len $fe] = 0) do={
        :delay 1s
        :if ([$cfmPkgOk $lp]) do={ :set done true } else={ :set fe {%ROS001%} }
      }
      :if (!$done) do={
        :onerror e in={ /file/remove [find where name=$lp] } do={}
        :if ($n < 3) do={
          :local w 5
          :if ($n = 2) do={ :set w 20 }
          :log warning ({%ROS002 fn=$fn n=$n fe=$fe w=$w%})
          :delay ([:totime ($w . "s")])
        }
      }
    }
    :if (!$done) do={
      :set ($r->"err") ({%ROS003 n=$n fe=$fe%})
      :return $r
    }
  }
  :if (![$cfmPkgOk $lp]) do={
    # Probe (dl=no) ändert nichts; sonst weg damit, der nächste Auftrag lädt neu
    :if ($dl = "no") do={ :set ($r->"err") {%ROS004%}; :return $r }
    /file/remove [find where name=$lp]
    :set ($r->"err") {%ROS005%}
    :return $r
  }
  :set ($r->"sz") [/file/get [find where name=$lp] size]
  :return $r
}

# Bytes -> "12,3 MB"
:global cfmMiB do={
  :local b [:tonum $1]
  :return (($b / 1048576) . "," . (($b % 1048576) * 10 / 1048576) . " MB")
}

# Paketversionen löschen, die kein Gerät installiert hat und kein offener Auftrag nennt
:global cfmPkgPrune do={
  :global cfmSt
  :global cfmPkgDir; :global cfmInvLoad; :global cfmJson; :global cfmMB
  :local b [$cfmMB]
  :local pd [$cfmPkgDir]
  :local used ({})
  :foreach name,d in=[$cfmInvLoad] do={
    :local r [:tostr ([$cfmSt $name]->"ros")]
    :set ($used->[:pick $r 0 [:find ($r . " ") " "]]) 1
  }
  :foreach name,o in=[$cfmJson ($b . "/meta/upgrade.dat")] do={ :set ($used->[:pick [:tostr ($o->"rv")] 1 99]) 1 }
  :local n 0
  :foreach f in=[/file/find where name~("^" . $pd . "/[^/]+\$") and type="directory"] do={
    :local vd [/file/get $f name]
    :local ver [:pick $vd ([:len $pd] + 1) [:len $vd]]
    :if ([:typeof ($used->$ver)] = "nothing") do={
      :foreach x in=[/file/find where name~("^" . $vd . "/")] do={ /file/remove $x }
      :onerror e in={ /file/remove [find where name=$vd] } do={}
      :set n ($n + 1)
      :log info ({%ROS006 ver=$ver%})
    }
  }
  :return $n
}

# Liegt Version $1 in einem der Bereiche $2 (device-mode allowed-versions, "7.24.4..7.*,7.23.7..7.23.*")? "*" steht für
# jede Fortsetzung, ein Eintrag ohne ".." für genau diese Version. Eine Angabe in anderer Form hält nichts auf (7.25.2
# nennt "7186604..7ffffff,7.23.7+,6.49.22+" und installierte 7.24.1 trotzdem, Labor 2026-12-25)
:global cfmVerIn do={
  :global cfmVerGe
  :local v [:tostr $1]
  :local t ([:tostr $2] . ",")
  :local r false
  :while ([:len $t] > 0) do={
    :local p [:find $t ","]
    :local x [:pick $t 0 $p]
    :set t [:pick $t ($p + 1) [:len $t]]
    :if ([:len $x] > 0 and !($x ~ "^[0-9]+\\.[0-9][0-9.]*(\\.\\.[0-9]+\\.[0-9.]*\\*?)?\$")) do={ :return true }
    :local q [:find $x ".."]
    :local lo $x; :local hi $x
    :if ([:typeof $q] = "num") do={ :set lo [:pick $x 0 $q]; :set hi [:pick $x ($q + 2) [:len $x]] }
    :if ([:len $x] > 0 and [$cfmVerGe $v $lo]) do={
      :local st [:find $hi "*"]
      :if ([:typeof $st] = "num") do={ :if ([:pick ($v . ".") 0 $st] = [:pick $hi 0 $st]) do={ :set r true } } else={ :if ([$cfmVerGe $hi $v]) do={ :set r true } }
    }
  }
  :return $r
}
:global cfmUpgrade do={
  :global cfmSt
  :global cfmMB; :global cfmInvLoad; :global cfmJson; :global cfmWrite; :global cfmManifests
  :global cfmPush; :global cfmVerGe; :global cfmVerIn; :global cfmPkgFetch; :global cfmPkgPrune; :global cfmPkgDir
  :global cfmIsPrimary; :global cfmNow; :global cfmDtNum; :global cfmLoadData; :global cfmPad
  :global cfmEnrolled; :global cfmMiB; :global cfmHostName
  :local hn [$cfmHostName $host]; :local host $hn
  :local b [$cfmMB]
  :local of ($b . "/meta/upgrade.dat")
  :local ord [$cfmJson $of]
  :local inv [$cfmInvLoad]
  # ohne ver/cancel: offene Aufträge anzeigen
  :if ([:len $ver] = 0 and $cancel != "yes") do={
    :if ([:len $ord] = 0) do={ :put {%ROS007%} }
    :foreach name,o in=$ord do={
      :local s [$cfmSt $name]
      :local w {%ROS039%}
      :if ([:len [:tostr ($o->"at")]] > 0) do={ :set w [:pick [:tostr ($o->"at")] 1 99] }
      :put ([$cfmPad $name 10] . [$cfmPad ([:tostr ($s->"ros")] . " -> " . [:pick [:tostr ($o->"rv")] 1 99]) 32] . [$cfmPad $w 18] . [:tostr ($s->"upg")])
    }
    :return ""
  }
  :local chk ($check = "yes")
  :if (!$chk and ![$cfmIsPrimary]) do={ :error {%MGR014%} }
  :if ([:len $host] = 0 and [:len [:tostr $ring]] = 0 and $all != "yes") do={ :error {%ROS008%} }
  # eingebautes Update (TODO 38, DV1.5): das Gerät lädt selbst - aus dem Internet oder von einem Spiegel
  :local vi [:tostr $via]
  :local mip [:tostr $mirror]
  :if ([:len $vi] > 0 and $vi != "internet" and $vi != "mirror") do={ :error ({%ROS035%}) }
  :if ($vi = "mirror" and !($mip ~ "^[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+\$")) do={ :error {%ROS040%} }
  # nur aufgenommene Geräte (TODO 28): Platzhalter melden nie Architektur/Pakete und hielten den Auftrag auf
  :local tg ({})
  :foreach name,d in=$inv do={
    :if ($all = "yes" or $host = $name or ([:len [:tostr $ring]] > 0 and [:tostr $ring] = [:tostr ($d->"ring")])) do={
      :if ([$cfmEnrolled $d]) do={ :set ($tg->$name) $d } else={
        :if ($host = $name) do={ :error ({%ROS009 name=$name%}) }
        :put ({%ROS010 name=$name%})
      }
    }
  }
  :if ([:len $tg] = 0) do={ :error {%ROS011%} }

  # --- Auftrag zurückziehen ---
  :if ($cancel = "yes") do={
    :local no ({})
    :foreach name,o in=$ord do={
      :if ([:typeof ($tg->$name)] = "nothing") do={ :set ($no->$name) $o } else={ :put ({%ROS012 name=$name%}) }
    }
    $cfmWrite $of [:serialize to=json $no]
    $cfmManifests
    :foreach name,d in=$tg do={ $cfmPush host=$name }
    $cfmPkgPrune
    :return ""
  }

  # --- Zeitpunkt prüfen ---
  :local when [:tostr $at]
  :if ([:len $when] > 0) do={
    :if ([:len $when] != 16 or [:pick $when 4 5] != "-" or [:pick $when 10 11] != " " or [:pick $when 13 14] != ":") do={ :error {%ROS041%} }
    :local now ([/system/clock/get date] . " " . [:pick [/system/clock/get time] 0 5])
    :if ([$cfmDtNum $when] <= [$cfmDtNum $now]) do={ :error ({%ROS013 now=$now%}) }
  }

  # --- je Gerät: Architektur + Pakete aus dem Status, Upgrade oder Downgrade ---
  $cfmLoadData
  :local need ({})
  :local plan ({})
  :local err ""
  :foreach name,d in=$tg do={
    :local s [$cfmSt $name]
    :local cur [:tostr ($s->"ros")]
    :set cur [:pick $cur 0 [:find ($cur . " ") " "]]
    :local arch [:tostr ($s->"arch")]
    :local pk ($s->"pkgs")
    :if ([:len $arch] = 0 or [:len $pk] = 0) do={ :set err ({%ROS014 err=$err name=$name%}) } else={
      :if ($cur = $ver) do={ :put ({%ROS015 name=$name ver=$ver%}) } else={
        :local how "upgrade"
        :if (![$cfmVerGe $ver $cur]) do={ :set how "downgrade" }
        # ab 7.25.3 installiert RouterOS nur Versionen aus allowed-versions (device-mode), sonst startet es nur neu
        :local av [:tostr ($s->"av")]
        :if ([:len $av] > 1 and ![$cfmVerIn $ver [:pick $av 1 [:len $av]]]) do={
          :put ({%ROS046 name=$name ver=$ver av=[:pick $av 1 [:len $av]]%})
        } else={
          :set ($plan->$name) ({"arch"=$arch;"pkgs"=$pk;"how"=$how;"cur"=$cur;"fs"=($s->"fs")})
          :foreach p in=$pk do={ :set ($need->($arch . "|" . $p)) 1 }
        }
      }
    }
  }
  :if ([:len $err] > 0) do={ :global cfmAsc; :error ({%ROS016 err=[$cfmAsc $err]%}) }
  :if ([:len $plan] = 0) do={ :put {%ROS017%}; :return "" }

  # --- via=internet|mirror: keine Pakete auf dem Manager, kein Platzbedarf im Flash (das eingebaute
  #     Update lädt bei wenig Flash in den RAM); es kann nur auf die angebotene Version aktualisieren ---
  :if ([:len $vi] > 0) do={
    :local vt $vi
    :if ($vi = "mirror") do={ :set vt ({%ROS018 mip=$mip%}) }
    :local ok ({})
    :foreach name,pl in=$plan do={
      :local t ({%ROS019 vt=$vt%})
      :if (($pl->"how") != "upgrade") do={ :set t {%ROS020%} } else={ :set ($ok->$name) $pl }
      :put ([$cfmPad $name 12] . [$cfmPad (($pl->"cur") . " -> " . $ver) 20] . [$cfmPad ($pl->"arch") 8] . $t)
    }
    :if ($chk) do={ :put {%ROS021%}; :return "" }
    :if ([:len $ok] = 0) do={ :put {%ROS017%}; :return "" }
    :local id ("i" . [$cfmNow])
    :local wat ""
    :if ([:len $when] > 0) do={ :set wat ("@" . $when) }
    # Präfixe wie bei rv: :deserialize machte aus der Adresse sonst einen IP-Wert
    # noch einmal lesen: Der Tick kann seit dem Anfang Aufträge ausgetragen haben
    :set ord [$cfmJson $of]
    :foreach name,pl in=$ok do={ :set ($ord->$name) ({"rv"=("v" . $ver);"at"=$wat;"id"=$id;"how"="upgrade";"via"=$vi;"mirror"=("m" . $mip);"files"=({})}) }
    $cfmWrite $of [:serialize to=json $ord]
    $cfmManifests
    :foreach name,pl in=$ok do={
      :local w {%ROS039%}
      :if ([:len $when] > 0) do={ :set w ("am " . $when) }
      :put ({%ROS022 name=$name ver=$ver vt=$vt w=$w%})
      $cfmPush host=$name
    }
    :log info ({%ROS023 ver=$ver vt=$vt ok=[:len $ok]%})
    :return ""
  }

  # --- alle Pakete vor dem Rollout bereitstellen; check=yes lädt nichts, sieht nur nach ---
  :local dl "yes"; :if ($chk) do={ :set dl "no" }
  :local got ({})
  :local miss ""
  :foreach k,x in=$need do={
    :local p [:find $k "|"]
    :local pf [$cfmPkgFetch ver=$ver arch=[:pick $k 0 $p] pkg=[:pick $k ($p + 1) [:len $k]] dl=$dl]
    :if ([:len ($pf->"err")] > 0) do={ :set miss ($miss . "\n  " . ($pf->"fn") . ": " . ($pf->"err")) } else={ :set ($got->$k) ({($pf->"fn");($pf->"sz")}) }
  }
  :local pdir ([$cfmPkgDir] . "/" . $ver)
  :local mhint ""
  :if ([:len $miss] > 0) do={ :set mhint ({%ROS042 ver=$ver pdir=$pdir miss=$miss%}) }

  # --- freier Platz je Gerät (TODO 38): Die Pakete landen im Flash; 1 MB Reserve für Config, Log und
  #     die Sicherung des Agents. Geräte ohne Angabe (flash/-Verzeichnis, älterer Agent) prüft der Agent ---
  :local nospace ({})
  :foreach name,pl in=$plan do={
    :local sum 0
    :local unk false
    :foreach p in=($pl->"pkgs") do={
      :local g ($got->(($pl->"arch") . "|" . $p))
      :if ([:typeof $g] = "array") do={ :set sum ($sum + [:tonum ($g->1)]) } else={ :set unk true }
    }
    :local fs [:tostr ($pl->"fs")]
    :local vd "ok"
    :local fstxt {%ROS043%}
    :if ([:len $fs] > 0) do={
      :set fstxt ({%ROS044 x=[$cfmMiB $fs]%})
      :if (!$unk and ($sum + 1048576) > [:tonum $fs]) do={ :set vd {%ROS025%}; :set ($nospace->$name) 1 }
    }
    :local ntxt {%ROS045%}
    :if (!$unk) do={ :set ntxt ({%ROS026 sum=[$cfmMiB $sum]%}) }
    :if ($unk) do={ :set vd {%ROS027%} }
    :put ([$cfmPad $name 12] . [$cfmPad (($pl->"cur") . " -> " . $ver) 20] . [$cfmPad ($pl->"how") 10] . [$cfmPad ($pl->"arch") 8] . [$cfmPad $ntxt 18] . [$cfmPad $fstxt 16] . $vd)
  }
  :if ($chk) do={
    :if ([:len $mhint] > 0) do={ :global cfmPutLines; $cfmPutLines $mhint } else={ :put ({%ROS028%} . $pdir . "/") }
    :put {%ROS021%}
    :return ""
  }
  :if ([:len $miss] > 0) do={ :global cfmAsc; :error ({%ROS029 mhint=[$cfmAsc $mhint]%}) }
  :foreach name,x in=$nospace do={
    :put ({%ROS030 name=$name%})
    :set ($plan->$name)
  }
  :if ([:len $plan] = 0) do={ :put {%ROS031%}; :return "" }

  # --- Aufträge schreiben, Manifeste neu signieren, Geräte anstoßen ---
  :local id ("i" . [$cfmNow])
  :local wat ""
  :if ([:len $when] > 0) do={ :set wat ("@" . $when) }
  :local path ([$cfmPkgDir] . "/" . $ver)
  # noch einmal lesen: Das Laden der Pakete dauert, der Tick kann inzwischen Aufträge ausgetragen haben
  :set ord [$cfmJson $of]
  :foreach name,pl in=$plan do={
    :local fl ({})
    :foreach p in=($pl->"pkgs") do={ :set ($fl->[:len $fl]) ($got->(($pl->"arch") . "|" . $p)) }
    :set ($ord->$name) ({"rv"=("v" . $ver);"at"=$wat;"id"=$id;"how"=($pl->"how");"path"=$path;"files"=$fl})
  }
  $cfmWrite $of [:serialize to=json $ord]
  $cfmManifests
  :foreach name,pl in=$plan do={
    :local w {%ROS039%}
    :if ([:len $when] > 0) do={ :set w ("am " . $when) }
    :put ({%ROS032 name=$name how=($pl->"how") ver=$ver w=$w%})
    $cfmPush host=$name
  }
  :log info ({%ROS033 ver=$ver plan=[:len $plan]%})
  :return ""
}

# Erledigte Aufträge (Gerät meldet die Zielversion) austragen, danach Pakete aufräumen
:global cfmUpgTick do={
  :global cfmSt
  :global cfmMB; :global cfmJson; :global cfmWrite; :global cfmManifests; :global cfmPkgPrune
  :local b [$cfmMB]
  :local of ($b . "/meta/upgrade.dat")
  :local ord [$cfmJson $of]
  :if ([:len $ord] = 0) do={ :return 0 }
  :local no ({})
  :local done 0
  :foreach name,o in=$ord do={
    :local r [:tostr ([$cfmSt $name]->"ros")]
    :local tv [:pick [:tostr ($o->"rv")] 1 99]
    :if ([:pick $r 0 [:find ($r . " ") " "]] = $tv) do={
      :set done ($done + 1)
      :log info ({%ROS034 name=$name tv=$tv%})
    } else={ :set ($no->$name) $o }
  }
  :if ($done > 0) do={
    $cfmWrite $of [:serialize to=json $no]
    $cfmManifests
    $cfmPkgPrune
  }
  :return $done
}
