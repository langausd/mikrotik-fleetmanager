# ============================================================
# cfm lib/mgr-ros.rsc – manager functions: RouterOS packages and updates (DV1.2)
#   $cfmUpgrade ver=<x.y.z> host=<n>|ring=<r>|all=yes [at="YYYY-MM-DD HH:MM"]
#   $cfmUpgrade ver=<x.y.z> host=..|ring=..|all=yes check=yes   test without an order and without a download:
#                     packages, missing files, space needed and free per device
#   $cfmUpgrade cancel=yes host=..|ring=..|all=yes        $cfmUpgrade   (open orders)
#   $cfmPkgPrune      delete package versions no longer used (runs automatically)
#   (overview of all commands: lib/mgr-core.rsc)
#
# Procedure: before the rollout the manager loads all packages (routeros + additional packages) for all architectures
# concerned from download.mikrotik.com to <pkgPath>/<ver>/ (without internet: put them there by hand, $cfmUpgrade names
# all missing ones) and checks the NPK signature bytes. Devices whose reported free space is not enough get no order
# (TODO 38). Only when all packages are there does the order go into the signed manifest of the devices (field "ros").
# The agent checks the space again, fetches the packages from the manager over SFTP, checks the size and reboots at once
# or at the time in at (with an older target version through /system/package/downgrade). RouterOS itself verifies that
# the packages are genuine when installing them (signed npk). $cfmUpgTick removes finished orders. Values of an order
# carry a prefix ("rv"="v7.25", "at"="@2026-10-01 02:00", "id"="i…") because :deserialize turns strings like "7.25.1"
# into IP addresses and dates into time values.
# ============================================================

# "YYYY-MM-DD HH:MM" -> number YYYYMMDDHHMM (strings cannot be compared with < / >)
:global cfmDtNum do={
  :local s [:tostr $1]
  :return [:tonum ([:pick $s 0 4] . [:pick $s 5 7] . [:pick $s 8 10] . [:pick $s 11 13] . [:pick $s 14 16])]
}

# Package storage: pkgPath from global.rsc (e.g. USB/NVMe with a small flash), otherwise <cfm>/pkg
:global cfmPkgDir do={
  :global cfmG; :global cfmMB
  :local p [:tostr ($cfmG->"pkgPath")]
  :if ([:len $p] = 0) do={ :set p ([$cfmMB] . "/pkg") }
  :return $p
}

# A real RouterOS package? NPK signature in the first four bytes (1e f1 d0 ba) instead of a minimum size (TODO 37:
# ups-<ver>-arm.npk only has ~45 KB, an error page can be larger). Without /file/read (older RouterOS versions) the size
# remains as a rough check.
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

# Provide package <pkg>-<ver>[-<arch>].npk (load it if missing; dl=no: only look) -> {"fn"=file
# name;"sz"=size;"err"=""|reason}. No :error, so that $cfmUpgrade can name all missing packages at once (manager without
# internet: put the files there by hand, TODO 37)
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
    # Up to three attempts (pause of 5 s, 20 s): single aborts ("Bad message") occurred repeatedly in the lab, the next
    # attempt succeeded each time. A file without the NPK signature (cut off) is loaded again as well.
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
    # A test (dl=no) changes nothing; otherwise away with it, the next order loads it again
    :if ($dl = "no") do={ :set ($r->"err") {%ROS004%}; :return $r }
    /file/remove [find where name=$lp]
    :set ($r->"err") {%ROS005%}
    :return $r
  }
  :set ($r->"sz") [/file/get [find where name=$lp] size]
  :return $r
}

# Bytes -> "12.3 MB" (with a comma)
:global cfmMiB do={
  :local b [:tonum $1]
  :return (($b / 1048576) . "," . (($b % 1048576) * 10 / 1048576) . " MB")
}

# Delete package versions that no device has installed and no open order names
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

# The manager itself is usually the last one on the old version: $cfmPkgPrune keeps its packages (its version is still in
# use), and during its own update the old packages, the new ones and their copy in the root lie side by side. If less than
# 20 MB stayed free ($need = bytes of the copy), delete the packages of its running version $ver - unless another device
# still has it or an order names it (DV1.8). dry=yes: only calculate -> {"free"=bytes free (afterwards);"del"=bytes
# deleted;"by"=device that still needs them}. Not with pkgPath (other storage) or a flash/ directory (root in RAM)
:global cfmPkgSelf do={
  :global cfmSt; :global cfmMB; :global cfmPkgDir; :global cfmInvLoad; :global cfmJson; :global cfmG
  :local r ({"free"=[/system/resource/get free-hdd-space];"del"=0;"by"=""})
  :if ([:len [:tostr ($cfmG->"pkgPath")]] > 0 or [$cfmMB] ~ "^flash/") do={ :return $r }
  :if ((($r->"free") - $need) >= 20971520) do={ :return $r }
  :local vd ([$cfmPkgDir] . "/" . $ver)
  :local n 0
  :foreach f in=[/file/find where name~("^" . $vd . "/")] do={ :set n ($n + [:tonum [/file/get $f size]]) }
  :if ($n = 0) do={ :return $r }
  :local me [/system/identity/get name]
  :foreach name,d in=[$cfmInvLoad] do={
    :local v [:tostr ([$cfmSt $name]->"ros")]
    :if ($name != $me and [:pick $v 0 [:find ($v . " ") " "]] = $ver) do={ :set ($r->"by") $name }
  }
  :foreach name,o in=[$cfmJson ([$cfmMB] . "/meta/upgrade.dat")] do={
    :if ($name != $me and [:pick [:tostr ($o->"rv")] 1 99] = $ver) do={ :set ($r->"by") $name }
  }
  :if ([:len ($r->"by")] > 0) do={ :return $r }
  :set ($r->"del") $n
  :if ($dry = "yes") do={ :set ($r->"free") (($r->"free") + $n) } else={
    :foreach f in=[/file/find where name~("^" . $vd . "/")] do={ /file/remove $f }
    :onerror e in={ /file/remove [find where name=$vd] } do={}
    :delay 1s
    :set ($r->"free") [/system/resource/get free-hdd-space]
  }
  :return $r
}

# Is version $1 in one of the ranges $2 (device-mode allowed-versions, "7.24.4..7.*,7.23.7..7.23.*")? "*" stands for any
# continuation, an entry without ".." for exactly this version. A value in another form holds nothing up (7.25.2 names
# "7186604..7ffffff,7.23.7+,6.49.22+" and installed 7.24.1 nevertheless, lab 2026-12-25)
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
  # without ver/cancel: show open orders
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
  # built-in update (TODO 38, DV1.5): the device downloads by itself - from the internet or from a mirror
  :local vi [:tostr $via]
  :local mip [:tostr $mirror]
  :if ([:len $vi] > 0 and $vi != "internet" and $vi != "mirror") do={ :error ({%ROS035%}) }
  :if ($vi = "mirror" and !($mip ~ "^[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+\$")) do={ :error {%ROS040%} }
  # only adopted devices (TODO 28): placeholders never report architecture/packages and would hold up the order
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

  # --- Cancel an order ---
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

  # --- Check the time ---
  :local when [:tostr $at]
  :if ([:len $when] > 0) do={
    :if ([:len $when] != 16 or [:pick $when 4 5] != "-" or [:pick $when 10 11] != " " or [:pick $when 13 14] != ":") do={ :error {%ROS041%} }
    :local now ([/system/clock/get date] . " " . [:pick [/system/clock/get time] 0 5])
    :if ([$cfmDtNum $when] <= [$cfmDtNum $now]) do={ :error ({%ROS013 now=$now%}) }
  }

  # --- per device: architecture + packages from the status, upgrade or downgrade ---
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
        # from 7.25.3 on RouterOS only installs versions from allowed-versions (device-mode), otherwise it just reboots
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

  # --- via=internet|mirror: no packages on the manager, no space needed in the flash (with little flash the built-in
  # update loads into RAM); it can only update to the version on offer ---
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
    # Prefixes as for rv: :deserialize would otherwise turn the address into an IP value
    # read again: the tick may have removed orders since the start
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

  # --- provide all packages before the rollout; check=yes loads nothing, only looks ---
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

  # --- free space per device (TODO 38): the packages go to the flash; 1 MB reserve for config, log and the backup of
  # the agent. The agent checks devices without a value (flash/ directory, older agent) ---
  :local nospace ({})
  :foreach name,pl in=$plan do={
    :local sum 0
    :local unk false
    :foreach p in=($pl->"pkgs") do={
      :local g ($got->(($pl->"arch") . "|" . $p))
      :if ([:typeof $g] = "array") do={ :set sum ($sum + [:tonum ($g->1)]) } else={ :set unk true }
    }
    :local fs [:tostr ($pl->"fs")]
    # the manager itself: its value of now, and make room if it gets tight (DV1.8)
    :local note ""
    :if ($name = [/system/identity/get name] and !$unk and [:len $fs] > 0) do={
      :global cfmPkgSelf
      :local ps [$cfmPkgSelf ver=($pl->"cur") need=$sum dry=$check]
      :set fs [:tostr ($ps->"free")]
      :if (($ps->"del") > 0) do={
        :if ($chk) do={ :set note ({%ROS048 name=$name ver=($pl->"cur") del=[$cfmMiB ($ps->"del")]%}) } else={
          :set note ({%ROS047 name=$name ver=($pl->"cur") del=[$cfmMiB ($ps->"del")]%})
          :log info $note
        }
      }
      :if ([:len ($ps->"by")] > 0) do={ :set note ({%ROS049 name=$name ver=($pl->"cur") by=($ps->"by")%}) }
    }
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
    :if ([:len $note] > 0) do={ :put $note }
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

  # --- Write the orders, sign the manifests again, push the devices ---
  :local id ("i" . [$cfmNow])
  :local wat ""
  :if ([:len $when] > 0) do={ :set wat ("@" . $when) }
  :local path ([$cfmPkgDir] . "/" . $ver)
  # read again: loading the packages takes time, the tick may have removed orders meanwhile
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

# Remove finished orders (device reports the target version), then clean up packages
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
