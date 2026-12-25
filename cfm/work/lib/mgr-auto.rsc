# ============================================================
# cfm lib/mgr-auto.rsc – manager functions: automation
#   $cfmTick (scheduler cfm-mgr-tick, interval global.rsc "mgrTick"), $cfmOnbTickRun (scheduler cfm-mgr-onb-tick, fixed
#   1m), $cfmAutoPromote, $cfmSecretSync, $cfmFollow (scheduler cfm-mgr-follow, checking after a push), $cfmHookState,
#   $cfmMirror, $cfmPromoteManager; notifications: lib/mgr-notify.rsc
# ============================================================
# ---------- Automation (scheduler cfm-mgr-tick) ----------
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
        # devices that are not adopted (placeholders) never report a status and would hold up the ring otherwise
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

# Checking after a push (found 2026-10-28): if the apply on a CAPsMAN creates a new master SSID, its profile has no
# passphrase - it stays off until the secret push arrives ($cfmPskMissing reports SV 0), with the general tick up to
# mgrTick without Wi-Fi. So $cfmPush enters CAPsMAN devices it has pushed into meta/follow.dat (name -> time), and the
# scheduler cfm-mgr-follow fetches their status every 30 s. If one reports a run since the push with an outdated SV, it
# pushes the secrets at once. After 10 min without a report the general tick takes over again ($cfmSecretSync); when
# empty, it removes itself.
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
      # seen = start of the run that wrote the status: only a run after the push counts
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
  # Signature over name + modification time of all exports/audits (strings cannot be compared with < / > in RouterOS)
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

# Index for the mirror (DM3.4): which files the backup needs, each with size and modification time - as
# <cfmRamB>/mirror.idx in the RAM of the primary. With it the backup only loads what has changed instead of everything
# every 5-10 min. "t" = last tick of the primary (set with tick=yes): by this the backup sees that the tick is still
# running
:global cfmMirIdx do={
  :global cfmMB; :global cfmRamB; :global cfmWrite; :global cfmNow; :global cfmMirTick
  # after a reboot the first call counts as a tick, otherwise the backup would report a failure until the first tick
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

# Mirror of the backup manager. Every 5 min at most; never two runs at once (lock cfmMirBusy: two fetches into the same
# file - e.g. a large package - delete each other's partial file, lab 2026-11-05). The tick then skips the run, wait=yes
# (call by hand) waits; a lock older than 30 min counts as left behind. With the index of the primary ($cfmMirIdx) only
# changed files come (cfmMirHave = state per file, only in RAM: after a reboot all of them once, and even then only what
# differs is written). Without an index (primary still on 0.9.2) everything as there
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
  # Flag instead of :return in the :onerror block (:return does not leave the function there)
  :local get do={ :local ok false; :onerror e in={ /tool/fetch url=($s . $r) user=$u dst-path=$l as-value; :set ok true } do={}; :return $ok }
  :global cfmMirLast
  :if ([:typeof $cfmMirHave] != "array") do={ :set cfmMirHave ({}) }
  # Index: on the RAM disk of the primary, with flash/ on the primary in cfm/ (RAM there)
  :local tf ([$cfmRamB] . "/mirror.new")
  :local ix ({})
  :foreach p in={"cfm-ram/mirror.idx";"cfm/mirror.idx"} do={
    :if ([:len $ix] = 0) do={ :if ([$get s=$root u=$u r=$p l=$tf]) do={ :set ix [$cfmJson $tf] } }
  }
  :local fx ($ix->"f")
  :local hasIx ([:len $fx] > 0)
  :if ($hasIx) do={ :set cfmMirLast $now; :set cfmMirTickP [:tonum [:pick [:tostr ($ix->"t")] 1 99]] }
  # mirror a file: r= path below the storage. Through RAM, into the storage only if the content differs; larger than ~60
  # KB (/file/get does not read it) directly. true = file exists and matches the state of the primary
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
  # successful fetch = primary reachable (monitoring by the backup, $cfmNotifyBackupTick)
  :if ([$mir s=$src u=$u r="meta/rings.dat" b=$b t=$tf fx=$fx hx=$hasIx]) do={ :set cfmMirLast $now }
  :foreach f in={"meta/inventory.rsc";"meta/vault.dat"} do={ $mir s=$src u=$u r=$f b=$b t=$tf fx=$fx hx=$hasIx }
  :local rg [$cfmRings]
  :foreach r in={"r0";"r1";"r2";"latest"} do={
    :local v ($rg->$r)
    :if ([:len [:tostr $v]] > 0 and ![$cfmFileEx ($b . "/archive/v" . $v . "/index.dat")]) do={
      :local ip ("archive/v" . $v . "/")
      # Helper file without a leading dot (RouterOS does not list dotfiles in /file). Only write index.dat when ALL
      # files are there – otherwise again with the next run.
      :if ([$get s=$src u=$u r=($ip . "index.dat") l=$tf]) do={
        :local ax ([$cfmJson $tf]->"files")
        :local okAll ([:len $ax] > 0)
        :foreach rel,h in=$ax do={
          # unchanged in the previous version: copy instead of loading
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
    # File name from the serial number: the system ID of a CHR may contain "/" (TODO 42)
    :local sfn ""
    :for i from=0 to=([:len ($d->"serial")] - 1) do={ :local c [:pick ($d->"serial") $i]; :if ($c = "/") do={ :set c "_" }; :set sfn ($sfn . $c) }
    $mir s=$src u=$u r=("live/m/" . $sfn . ".mf") b=$b t=$tf fx=$fx hx=$hasIx
    # SFTP users of the devices (DS2.5), locked until the promotion: the mirror may be older than the primary, and a
    # device may only pull from it after $cfmPromoteManager. Not for this device itself - its agent skips its own
    # addresses while the user is missing (TODO 44)
    :local own ([:len [/ip/address/find where address~("^" . [:tostr ($d->"ip")] . "/")]] > 0)
    :if ([$mir s=$src u=$u r=("meta/keys/" . [$cfmLower $name] . ".pem") b=$b t=$tf fx=$fx hx=$hasIx] and !$own) do={ $cfmDevUser name=$name serial=($d->"serial") dis=yes }
    :foreach f in={"status.dat";"export.rsc";"audit.txt"} do={ $mir s=$src u=$u r=("state/" . [$cfmLower $name] . "/" . $f) b=$b t=$tf fx=$fx hx=$hasIx }
    # Host keys (DS1.5.1): the backup checks them with sshHostKeys=pin as well
    :if ($khp) do={ $mir s=$src u=$u r=("meta/hostkeys/" . [$cfmLower $name] . ".pub") b=$b t=$tf fx=$fx hx=$hasIx }
  }
  :onerror e in={ /file/remove $tf } do={}
  :global cfmKhLocal; :if ($khp) do={ :onerror e in={ $cfmKhLocal } do={} }
  # RouterOS orders and their packages (TODO 7): after a promotion the manifests are based on meta/upgrade.dat, and the
  # devices then load the packages here. Rewrite the path in the order to its own storage (pkgPath may differ). Only
  # packages of open orders, each file only once (size matches); too little space: warning, the order itself is mirrored
  # nevertheless (the devices then report the missing download)
  :global cfmPkgDir; :global cfmWrite
  :local uf ([$cfmRamB] . "/upgrade.new")
  :local got [$get s=$src u=$u r="meta/upgrade.dat" l=$uf]
  # Primary reachable (rings.dat just arrived) but no file with orders: no open orders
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
    # Delete package versions without an open order (the primary cleans up its own storage itself)
    :foreach f in=[/file/find where name~("^" . $pd . "/[^/]+\$") and type="directory"] do={
      :local fv [:pick [/file/get $f name] ([:len $pd] + 1) 99]
      :if ([:typeof ($need->$fv)] = "nothing") do={ /file/remove $f; :log info ({%AUT005 fv=$fv%}) }
    }
  }
  # otherwise the mirror would grow without limit (same rule as on the primary)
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
  # Enable the device users, create its own (DS2.5): from here on the devices - and its own agent - pull from this
  # manager
  :global cfmDevUsersOn
  :put ({%AUT007 devUsersOn=[$cfmDevUsersOn]%})
  :put ({%AUT008 v=$v%})
}

:global cfmTick do={
  :global cfmIsPrimary; :global cfmMirror; :global cfmAutoPromote; :global cfmSecretSync
  :global cfmHookState; :global cfmVaultBackup; :global cfmJson; :global cfmMB; :global cfmVaultGet
  :onerror e in={
    :if ([$cfmIsPrimary]) do={
      # Step marks in the log: if a run hangs, the last line shows where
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
      # compare as strings: [:tonum nothing] is nil, and "3 != nil" is neither true nor false
      :if ([:tostr ($vj->"ver")] != [:tostr ($vj->"bver")] and [:len [$cfmVaultGet "vaultpw"]] > 0) do={ $cfmVaultBackup }
      :log info {%AUT016%}
    } else={
      $cfmMirror
      :global cfmDevUserSync; $cfmDevUserSync del=yes
      :global cfmNotifyBackupTick; $cfmNotifyBackupTick
    }
  } do={ :log warning ({%AUT017 e=$e%}) }
}

# Own, fast tick only for the onboarding (scheduler cfm-mgr-onb-tick, fixed 1m): the general tick (cfm-mgr-tick) can be
# configured in global.rsc "mgrTick" and is usually much slower (default 10m) - a running onboarding session (waiting
# for DHCP, probe, fail-safe timer) would otherwise progress proportionally slower.
:global cfmOnbTickRun do={
  :global cfmIsPrimary; :global cfmOnbTick
  :onerror e in={ :if ([$cfmIsPrimary]) do={ $cfmOnbTick } } do={ :log warning ({%AUT018 e=$e%}) }
}
