# ============================================================
# cfm lib/mgr-core.rsc – manager functions: core
# The manager functions are in lib/mgr-*.rsc (< 60 KB per file, limit of /file get). Every file is installed as script
# cfm-mgr-<module>; the script cfm-mgr loads all of them, then every module from work/lib/ that differs or is new
# ($cfmMgrFromWork, DM1.4; not after a rollback on the manager).
#   mgr-core     helper functions, data, releases/rings, manifests, archive
#   mgr-state    push devices ($cfmPush), fetch and show their status ($cfmCollect, $cfmStatus), audit ($cfmAudit)
#   mgr-vault    vault, secrets and secret push, identity check, device keys ($cfmRekey)
#   mgr-check    check of the contents of work/ ($cfmCheck)
#   mgr-checkw   Wi-Fi part of the check ($cfmCheckWifi, loaded by $cfmCheck from the same state)
#   mgr-show     effective configuration ($cfmShow), dry run ($cfmPlan), differences of two states ($cfmDiff), measurements per device ($cfmPerf)
#   mgr-enroll   adopt devices, bootstrap file, distribute manager keys
#   mgr-onboard  onboarding by push into the factory config
#   mgr-ros      RouterOS packages and updates ($cfmUpgrade)
#   mgr-net      cabling by LLDP ($cfmLinks, network map), Wi-Fi channels ($cfmChannels), device search
#   mgr-scan     channel scan of the APs with a pin proposal ($cfmWifiScan; 2.4 GHz)
#   mgr-scan5    proposal for 5/6 GHz with width ($cfmScanPlan), DFS during the scan (wait for the CAC, TODO 104)
#   mgr-sniff    capture of single devices on a router, collected in the tick ($cfmSniff, DU2.3)
#   mgr-auto     automation (scheduler cfm-mgr-tick), mirror of the backup, promotion
#   mgr-notify   notifications by HTTP POST when states change (DU4.1)
#   mgr-netbox   target data as JSON for the NetBox comparison ($cfmNetbox, TODO 55)
#   mgr-lease    enter static leases from outside ($cfmLease, script cfm-lease, DN1.3)
#   mgr-version  version of the framework ($cfmVersion, completed by tools/upload-seed.sh)
#   mgr-mf       manifest rules (which files a device gets); $cfmManifests loads it from the version concerned (DG2.5)
# The modules only depend on each other when called (:global in the functions), the loading order does not matter.
# Loading in the terminal of the manager: /system script run cfm-mgr. Commands: admin guide 16 (command reference).
# Automatic: $cfmTick (scheduler cfm-mgr-tick, global.rsc mgrTick), $cfmOnbTickRun (cfm-mgr-onb-tick, fixed 1m,
# onboarding), $cfmFollow (cfm-mgr-follow, 30 s, after a push to a CAPsMAN until it has reported)
# ============================================================

# Address files by name instead of /file/find (TODO 21): find evaluates every file (hardware ~0.2 ms per file, CHR with
# 600 files 8 ms per search), /file/get <name> takes 0.05 ms. Only search by regex where several files are really meant.
:global cfmFileEx do={
  # /file/get may keep returning a deleted file permanently - as an entry without a name (only .id, lab 7.24.5,
  # 2026-10-04); /file/find does not see it. So check for the name
  :local r false
  :onerror e in={ :if ([:len [/file/get $1 name]] > 0) do={ :set r true } } do={}
  :return $r
}
# Determine the storage once per session (the flash/ directory does not come and go during operation)
:global cfmMB do={
  :global cfmMBv
  :if ([:typeof $cfmMBv] = "str") do={ :return $cfmMBv }
  :local r "cfm"
  # RouterOS reports flash/ as "directory" or "disk" depending on the version (hardware 2026-12-07); both are the flash,
  # cfm/ next to it is in RAM. Same rule in cfmBkSsh (lib.rsc) and roles/manager.rsc.
  :onerror e in={ :if ([/file/get "flash" type] ~ "^(directory|disk)\$") do={ :set r "flash/cfm" } } do={}
  :set cfmMBv $r
  :return $r
}
# RAM disk "cfm-ram" for short-lived data (DG4.7.1): on devices whose root is the flash (hAP, cAP, CRS with NAND, CHR)
# every run would otherwise write manifest and status to the flash. Creates it if missing; returns "cfm-ram" or "" if
# RouterOS does not create one. Same version in lib/agent.rsc and lib/mgr-core.rsc
# The file type alone is not enough: a device that has lost its configuration keeps the mount point as a read-only
# shell, still of type "disk", until the next reboot (TODO 137). Creating the disk again mounts it there
:global cfmRamD do={
  :local up do={
    :local r false
    :onerror e in={ :set r ([:tostr [/file/get "cfm-ram" type]] = "disk" and [:len [/disk/find where slot="cfm-ram" and mounted]] > 0) } do={}
    :return $r
  }
  :local ok [$up]
  :if (!$ok) do={
    :onerror e in={
      :local f [:parse "/disk/add type=tmpfs slot=cfm-ram tmpfs-max-size=32M"]
      $f
      # it is only mounted a moment later
      :local w 0
      :while (!$ok and $w < 10) do={ :delay 300ms; :set w ($w + 1); :set ok [$up] }
    } do={}
  }
  :if ($ok) do={ :return "cfm-ram" }
  :return ""
}
# Storage in RAM (DG4.7.1): RAM disk, on managers with flash/ the root (RAM there); without either the normal storage
:global cfmRamB do={
  :global cfmRamBv; :global cfmMB; :global cfmRamD
  :if ([:typeof $cfmRamBv] = "str") do={ :return $cfmRamBv }
  :local r [$cfmMB]
  :if ($r != "cfm") do={ :set r "cfm" } else={ :local d [$cfmRamD]; :if ([:len $d] > 0) do={ :set r $d } }
  :set cfmRamBv $r
  :return $r
}
:global cfmWrite do={
  :global cfmFileEx
  # same content: do not write (flash, DG4.7.1)
  :local eq false
  :onerror e in={ :set eq ([:len [/file/get $1 name]] > 0 and [/file/get $1 contents] = $2) } do={}
  :if ($eq) do={ :return true }
  # /file/get may still report a deleted file, /file/set then fails with "no such item" (hardware 2026-10-03: $cfmPlan
  # twice in a row, the second one empties plan/ and writes it anew)
  :if ([$cfmFileEx $1]) do={ :onerror e in={ /file/set $1 contents=$2 } do={ /file/add name=$1 contents=$2 } } else={ /file/add name=$1 contents=$2 }
  # What the backup manager mirrors (keys, inventory, rings) goes into the index right away, not only with the next tick
  # (DM3.4)
  :if ($1 ~ "/meta/((rings|vault)\\.dat|inventory\\.rsc|(host)?keys/.*)\$") do={
    :global cfmMirIdx
    :if ([:typeof $cfmMirIdx] != "nothing") do={ :onerror e in={ $cfmMirIdx } do={} }
  }
}
:global cfmRead do={
  :local r ""
  :onerror e in={ :set r [/file/get $1 contents] } do={}
  :return $r
}
# Text from a variable for a log line in ASCII (DG1.7.2, DU3.4: remote syslog turns every non-ASCII byte into "?"). The
# generator only converts table texts that are directly in the log call; a text that ends up in a variable first (e.g.
# the reason for a failed onboarding) arrived with umlauts (hardware 2026-12-07: "best??tigt"). Same transliteration as
# ASCII_MAP in tools/i18n.py (extract).
:global cfmAsc do={
  :local s [:tostr $1]
  :if ([:typeof [:find $s "\C3"]] = "nil" and [:typeof [:find $s "\E2"]] = "nil" and [:typeof [:find $s "\C2"]] = "nil") do={ :return $s }
  # Pairs instead of keys: RouterOS garbles array keys made of escape bytes ("\C3\A4"="ae" becomes length 1, value
  # false)
  :local m {{"\C3\A4";"ae"};{"\C3\B6";"oe"};{"\C3\BC";"ue"};{"\C3\84";"Ae"};{"\C3\96";"Oe"};{"\C3\9C";"Ue"};{"\C3\9F";"ss"};{"\E2\80\93";"-"};{"\E2\80\94";"-"};{"\E2\80\A6";"..."};{"\E2\86\92";"->"};{"\E2\86\90";"<-"};{"\E2\80\9E";"\""};{"\E2\80\9C";"\""};{"\E2\80\9D";"\""};{"\E2\80\9A";"'"};{"\E2\80\98";"'"};{"\E2\80\99";"'"};{"\C3\97";"x"};{"\E2\89\A5";">="};{"\E2\89\A4";"<="};{"\C2\B0";" Grad"};{"\C2\B7";"-"};{"\C2\A0";" "}}
  :foreach p in=$m do={
    :local k ($p->0)
    :local i [:find $s $k]
    :while ([:typeof $i] = "num") do={
      :set s ([:pick $s 0 $i] . ($p->1) . [:pick $s ($i + [:len $k]) [:len $s]])
      :set i [:find $s $k]
    }
  }
  :return $s
}
:global cfmJson do={
  :global cfmRead
  :local r ({})
  :local c [$cfmRead $1]
  :if ([:len $c] > 0) do={ :onerror e in={ :set r [:deserialize from=json $c] } do={} }
  :return $r
}
:global cfmNow do={ :return ([:tonsec [:timestamp]] / 1000000000) }
# Status of the devices (DG4.7.1): every fetch ($cfmCollect) goes to RAM (<cfmRamB>/state/<name>/status.dat). It only
# goes to the storage (<cfm>/state/<name>/status.dat) if more has changed than time, free space, channels or the order
# of the neighbors - with a cycle of 15 min and many devices the manager would otherwise write to the flash all the
# time. After a reboot the storage applies until the first tick fetches again. Always read it with $cfmSt <name>.
:global cfmSt do={
  :global cfmJson; :global cfmRamB; :global cfmMB; :global cfmLower
  :local p ("/state/" . [$cfmLower $1] . "/status.dat")
  :local r [$cfmJson ([$cfmRamB] . $p)]
  :if ([:len $r] = 0) do={ :set r [$cfmJson ([$cfmMB] . $p)] }
  :return $r
}
# Value of a status for comparisons, without the fields that change with every run
:global cfmStSig do={
  :local s $1
  :foreach k in={"seen";"fs";"radios"} do={ :set ($s->$k) }
  :local nb ({})
  :foreach e in=($s->"nb") do={ :set ($nb->[:tostr $e]) 1 }
  :set ($s->"nb") $nb
  :return [:serialize to=json $s]
}
# Take over a new status: name= c=<JSON text> -> true if readable
:global cfmStPut do={
  :global cfmJson; :global cfmRamB; :global cfmMB; :global cfmLower; :global cfmWrite; :global cfmStSig
  :local j
  :onerror e in={ :set j [:deserialize from=json $c] } do={}
  :if ([:typeof $j] != "array" or [:len $j] = 0) do={ :return false }
  :local p ("/state/" . [$cfmLower $name] . "/status.dat")
  :local rb [$cfmRamB]
  :local b [$cfmMB]
  :if ($rb = $b) do={ $cfmWrite ($b . $p) $c; :return true }
  $cfmWrite ($rb . $p) $c
  :if ([$cfmStSig $j] != [$cfmStSig [$cfmJson ($b . $p)]]) do={ $cfmWrite ($b . $p) $c }
  :return true
}
# State from RAM to the storage, for tools that read state/ over SFTP (NetBox comparison, $cfmNetbox)
:global cfmStFlush do={
  :global cfmInvLoad; :global cfmRamB; :global cfmMB; :global cfmLower; :global cfmRead; :global cfmWrite
  :local rb [$cfmRamB]
  :local b [$cfmMB]
  :if ($rb = $b) do={ :return 0 }
  :local n 0
  :foreach nm,d in=[$cfmInvLoad] do={
    :local p ("/state/" . [$cfmLower $nm] . "/status.dat")
    :local c [$cfmRead ($rb . $p)]
    :if ([:len $c] > 0) do={ $cfmWrite ($b . $p) $c; :set n ($n + 1) }
  }
  :return $n
}
:global cfmEsc do={
  :local s [:tostr $1]
  :local o ""
  :if ([:len $s] = 0) do={ :return "" }
  :for i from=0 to=([:len $s] - 1) do={
    :local ch [:pick $s $i]
    :if ($ch = "\"" or $ch = "\\" or $ch = "\$") do={ :set o ($o . "\\" . $ch) } else={ :set o ($o . $ch) }
  }
  :return $o
}
:global cfmPad do={
  # at least one space as a separator, even if the value fills the column
  :local s ([:tostr $1] . " ")
  :while ([:len $s] < $2) do={ :set s ($s . " ") }
  :return $s
}
# Header of a table (TODO 105): $cfmHead ({({"Device";12});({"Name";28});({"Error";0})}) [color=no]. Columns
# {text;width} in characters (umlauts count as one, width 0 = last column without padding), bold with ANSI like the
# tables of RouterOS. color=no without escapes - for callers without a terminal (cfm-Editor, scripts, logs).
:global cfmHead do={
  :local o ""
  :foreach c in=$1 do={
    :local t [:tostr ($c->0)]
    :local w [:tonum ($c->1)]
    :local n [:len $t]
    :for i from=0 to=([:len $t] - 2) do={
      :local u [:pick $t $i ($i + 2)]
      :if ($u = "ä" or $u = "ö" or $u = "ü" or $u = "Ä" or $u = "Ö" or $u = "Ü" or $u = "ß") do={ :set n ($n - 1) }
    }
    :if ($w > 0) do={
      :set t ($t . " ")
      :set n ($n + 1)
      :while ($n < $w) do={ :set t ($t . " "); :set n ($n + 1) }
    }
    :set o ($o . $t)
  }
  :if ([:tostr $color] = "no") do={ :return $o }
  :return ("\1B[1m" . $o . "\1B[0m")
}
# print a text with several lines line by line: in an SSH terminal a :put with "\n" in the text only breaks with a line
# feed (without carriage return), the following lines are then shifted like stairs
:global cfmPutLines do={
  :local t [:tostr $1]
  :while ([:len $t] > 0) do={
    :local p [:find $t "\n"]
    :local l $t
    :if ([:typeof $p] = "nil") do={ :set t "" } else={ :set l [:pick $t 0 $p]; :set t [:pick $t ($p + 1) [:len $t]] }
    :if ([:len $l] > 0 and [:pick $l ([:len $l] - 1) [:len $l]] = "\r") do={ :set l [:pick $l 0 ([:len $l] - 1)] }
    :put $l
  }
}

# ---------- Load data (written by the manager itself -> trusted) ----------
:global cfmRings do={
  :global cfmJson; :global cfmMB
  :local f ([$cfmMB] . "/meta/rings.dat")
  :local r [$cfmJson $f]
  :if ([:typeof ($r->"latest")] = "nothing") do={
    # File exists but is not readable (DG4.4.1) or damaged: error after three attempts. With latest 0 the next release
    # would start at v1 again
    :local n 0
    :while ([:typeof ($r->"latest")] = "nothing" and [:len [/file/find where name=$f]] > 0) do={
      :if ($n >= 3) do={ :error ({%MGR069 f=$f%}) }
      :set n ($n + 1)
      :delay 500ms
      :set r [$cfmJson $f]
    }
    :if ([:typeof ($r->"latest")] = "nothing") do={ :set ($r->"latest") 0 }
  }
  :return $r
}
# Read the value of a data file without touching its global: $1 = text with ":global <name> …", $2 = name. If a second
# call ran in between, the first one saw its empty initial value (lab 2026-12-25: 3 scripts at once, 53 of 1200 calls of
# $cfmInvLoad without devices - the next save would have lost all the others)
:global cfmParseVar do={
  :local t ("\n" . $1)
  :local k ("\n:global " . $2)
  :local p [:find $t $k]
  :if ([:typeof $p] != "num") do={ :error (":global " . $2 . "?") }
  :return [[:parse ([:pick $t 0 $p] . "\n:local " . $2 . [:pick $t ($p + [:len $k]) [:len $t]] . "\n:return \$" . $2)]]
}
# cfmInvBad = true: file exists but is not readable or broken - $cfmInvSave would then write an inventory in which all
# other devices are missing, and refuses
:global cfmInvLoad do={
  :global cfmMB; :global cfmInvBad; :global cfmParseVar
  :local f ([$cfmMB] . "/meta/inventory.rsc")
  :local inv ({})
  :local ok false
  :local n 0
  :local le ""
  :while (!$ok and $n < 3) do={
    :if ($n > 0) do={ :delay 500ms }
    :set n ($n + 1)
    :onerror e in={ :set inv [$cfmParseVar [/file/get $f contents] "cfmInv"]; :set ok ([:typeof $inv] = "array") } do={ :set le $e }
    :if (!$ok and [:len [/file/find where name=$f]] = 0) do={ :set n 9 }
  }
  :set cfmInvBad (!$ok and $n < 9)
  :if (!$ok) do={ :set inv ({}); :log warning ({%MGR001 e=$le%}) }
  :return $inv
}
# Lower case (only A-Z; RouterOS has no tolower). Empty stays empty - ":for … to=-1" would run backwards.
:global cfmLower do={
  :local lo "abcdefghijklmnopqrstuvwxyz"; :local up "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
  :local s [:tostr $1]; :local r ""
  :if ([:len $s] = 0) do={ :return "" }
  :for i from=0 to=([:len $s] - 1) do={
    :local c [:pick $s $i]; :local p [:find $up $c]
    :if ([:typeof $p] = "num") do={ :set c [:pick $lo $p] }
    :set r ($r . $c)
  }
  :return $r
}
# host=/name= regardless of upper/lower case (TODO 77): $1 = input, $2 = inventory (optional, otherwise loaded) -> name
# as in the inventory. Exact match first; unknown -> input unchanged (the command then reports "unknown host" as
# before); empty -> "". From then on only the inventory name counts (paths state/<host>, host file, messages). In the
# commands: ":local hn [$cfmHostName $host]; :local host $hn" - an argument cannot be changed with :set, and in ":local
# host [… $host]" $host would already be the new, empty variable.
:global cfmHostName do={
  :global cfmInvLoad; :global cfmLower
  :local h [:tostr $1]
  :if ([:len $h] = 0) do={ :return "" }
  :local inv $2
  :if ([:typeof $inv] != "array") do={ :set inv [$cfmInvLoad] }
  :if ([:typeof ($inv->$h)] = "array") do={ :return $h }
  :local l [$cfmLower $h]
  :foreach n,d in=$inv do={ :if ([$cfmLower $n] = $l) do={ :return $n } }
  :return $h
}
# The manager executes inventory.rsc (:parse): escape values, the serial number is reported by the device itself
:global cfmInvSave do={
  :global cfmWrite; :global cfmMB; :global cfmEsc; :global cfmInvBad; :global cfmInvLoad; :global cfmRead
  # Devices are only added: if one that is in the file is missing (entered by another run in the meantime, or not
  # readable), do not save. A device is only removed by hand in the file
  :local cur [$cfmInvLoad]
  :local bad ($cfmInvBad = true or ([:len $cur] = 0 and [:typeof [:find [$cfmRead ([$cfmMB] . "/meta/inventory.rsc")] "\"serial\""]] = "num"))
  :foreach n,d in=$cur do={ :if ([:typeof ($1->$n)] != "array") do={ :set bad true } }
  :if ($bad) do={ :error {%MGR070%} }
  :local s ({%MGR046%} . ":global cfmInv {\n")
  :local sep ""
  :foreach n,d in=$1 do={
    :local rg [:tonum ($d->"ring")]
    :if ([:typeof $rg] != "num") do={ :set rg 2 }
    :set s ($s . $sep . "  \"" . [$cfmEsc $n] . "\"={\"serial\"=\"" . [$cfmEsc ($d->"serial")] . "\";\"role\"=\"" . [$cfmEsc ($d->"role")] . "\";\"ring\"=" . $rg . ";\"ip\"=\"" . [$cfmEsc ($d->"ip")] . "\"}")
    :set sep ";\n"
  }
  $cfmWrite ([$cfmMB] . "/meta/inventory.rsc") ($s . "\n}\n")
}
# Adopted = device key in the vault (as for the manifests). Placeholders (SERIAL-…) and devices entered with
# $cfmRegister but not adopted yet have none: push, secret push, trust, rekey, collect, automatic promotion and upgrade
# leave them out (TODO 28). $1 = inventory entry
:global cfmEnrolled do={
  :global cfmVaultGet
  :local s [:tostr ($1->"serial")]
  :return ([:len $s] > 0 and [:len [$cfmVaultGet ("mac." . $s)]] > 0)
}
# CAPsMAN devices (DW1.5): all with role capsman -> list {"n"=name;"ip"=management IP}. Is in every manifest as field
# cm: the role ap sets caps-man-addresses/-names from it.
:global cfmCapsmen do={
  :local r ({})
  :foreach n,d in=$1 do={
    :if ((("," . [:tostr ($d->"role")] . ",") ~ ",capsman,") and [:len [:tostr ($d->"ip")]] > 0) do={ :set ($r->[:len $r]) ({"n"=$n;"ip"=[:tostr ($d->"ip")]}) }
  }
  :return $r
}
# Hold the global data (DM2.4): cfmG, cfmVlans, cfmHost … and the library exist only once on the device; apply, tick and
# commands by hand share them. $cfmDataLock waits until nobody else works with them and sets cfmMgrData (time stamp in
# s; 0 = free, older than 30 s = left behind, e.g. after Ctrl-C):
# - another manager command: otherwise the tick loaded the latest version in the middle of a release check, which then
#   worked half with work/ and half with that version (lab 2026-12-25). cfmMgrId decides if two access it at once
# - an apply of the agent on this device, it would lose the values from the host file (lab 2026-10-11). Other direction:
#   an apply that starts now waits for cfmMgrData. Both first set their own flag and then check the other one; if this
#   command sees the apply, it takes its flag back and waits while the apply runs (lock set and job present)
# 120 s each at most. Whoever holds it longer (hold=yes) refreshes cfmMgrData itself and sets it to 0 at the end
:global cfmDataLock do={
  :global cfmMgrData; :global cfmMgrId; :global cfmApplyBusy
  :local aw 0
  :local fw 0
  :local go false
  :while (!$go) do={
    :while ([:typeof $cfmMgrData] = "num" and $cfmMgrData > 0 and (([:tonsec [:timestamp]] / 1000000000) - $cfmMgrData) < 30 and $fw < 120) do={ :delay 1s; :set fw ($fw + 1) }
    :local id [:tonsec [:timestamp]]
    :set cfmMgrId $id
    :set cfmMgrData ($id / 1000000000)
    :delay 20ms
    :if ($cfmMgrId = $id or $fw >= 120) do={
      :if ($cfmApplyBusy = true and [:len [/system/script/job/find where script="cfm-agent"]] > 0 and $aw < 120) do={
        :set cfmMgrData 0
        :delay 1s
        :set aw ($aw + 1)
      } else={ :set go true }
    }
  }
  :if ($aw >= 120) do={ :log warning {%MGR002%} }
}
# global data (cfmG, cfmVlans, cfmWifi …) of version ver (default: latest; 0 = work/). hold=yes: do not release it
# afterwards, the caller still imports host files ($cfmCheck, $cfmShow). own=yes: the caller already holds the data
:global cfmLoadData do={
  :global cfmMB; :global cfmRings; :global cfmMgrData; :global cfmDataLock
  :if ($own = "yes") do={ :set cfmMgrData ([:tonsec [:timestamp]] / 1000000000) } else={ $cfmDataLock }
  :local b [$cfmMB]
  :local v $ver
  :if ([:len [:tostr $v]] = 0) do={ :set v ([$cfmRings]->"latest") }
  :local d ($b . "/archive/v" . $v)
  # ver=0: working state work/ or dir=<directory> ($cfmPlan from=)
  :if ($v = 0) do={ :set d ($b . "/work"); :if ([:len [:tostr $dir]] > 0) do={ :set d ($b . "/" . $dir) } }
  # Also load the device library that belongs to the version: manager functions use its helpers ($cfmNet, $cfmTarget).
  # Otherwise they are only global after an apply of the agent - right after bootstrap or reboot they are missing, and
  # RouterOS does not report calling an unknown function but silently returns "nothing" (see
  # docs/en/ROUTEROS-QUIRKS.md). Load with :parse instead of /import: /import writes "Script file loaded and executed
  # successfully" to the terminal for every file (dozens of lines with $cfmCheck/$cfmPlan); /file/get reads up to ~60 KB
  # - $cfmRelease does not allow more
  :onerror e in={ [[:parse [/file/get ($d . "/lib/lib.rsc") contents]]] } do={}
  :foreach f in={"global.rsc";"vlans.rsc";"profiles.rsc";"wifi.rsc";"wireguard.rsc"} do={ [[:parse [/file/get ($d . "/" . $f) contents]]] }
  # leases.rsc (DN1.1) is optional
  :global cfmLeases; :set cfmLeases ({})
  :onerror e in={ [[:parse [/file/get ($d . "/leases.rsc") contents]]] } do={}
  # mlag.rsc (DP2.2) is optional as well
  :global cfmMlag; :set cfmMlag ({})
  :onerror e in={ [[:parse [/file/get ($d . "/mlag.rsc") contents]]] } do={}
  # dns.rsc (DN3.1) is optional as well
  :global cfmDns; :set cfmDns ({})
  :onerror e in={ [[:parse [/file/get ($d . "/dns.rsc") contents]]] } do={}
  :if ($hold != "yes") do={ :set cfmMgrData 0 }
  :return $v
}

# ---------- Manager modules from work/ (TODO 78, DM1.4) ----------
# Rollback on this manager? Returns the version rolled back or "". From the state of its own agent (state.json): "bad"
# newer than the applied version "v" means that the last apply failed or the watchdog rolled back. The flag clears
# itself - with the next apply that succeeds (v > bad) or a forced one of the marked version (DG2.6).
:global cfmMgrRollback do={
  :global cfmMB
  :local r ""
  :onerror e in={
    :local st [:deserialize from=json [/file/get ([$cfmMB] . "/state.json") contents]]
    :if ([:len [:tostr ($st->"bad")]] > 0 and [:tonum ($st->"bad")] > [:tonum ($st->"v")]) do={ :set r [:tostr ($st->"bad")] }
  } do={}
  :return $r
}
# Called by the loader cfm-mgr after the installed scripts cfm-mgr-*: every module work/lib/mgr-<m>.rsc that differs
# from the installed script or is new is loaded on top - so after a framework update (upload-seed.sh) $cfmCheck,
# $cfmPlan, $cfmRelease and the tick run with the new code right away, not only after the first release (trap from admin
# guide 8.1). The functions are global: separating them for tick and admin is not possible, the tick loads cfm-mgr anew
# every mgrTick. After the release (the role manager installs the modules of the version) both are the same. Rollback on
# this manager ($cfmMgrRollback): nothing from work/, the code of the last applied release is valid - otherwise the
# loader would load the code that caused the rollback right again. Remembers cfmMgrWork (loaded modules) and cfmMgrRb
# (version of the rollback); output only if something applies.
:global cfmMgrFromWork do={
  :global cfmMB; :global cfmMgrRollback; :global cfmMgrWork; :global cfmMgrRb
  :local b [$cfmMB]
  :set cfmMgrWork ({})
  :set cfmMgrRb [$cfmMgrRollback]
  :if ([:len $cfmMgrRb] > 0) do={
    :put ({%MGR003 mgrRb=$cfmMgrRb%})
    :return 0
  }
  :local ld ""
  :foreach f in=[/file/find where name~("^" . $b . "/work/lib/mgr-[a-z0-9]+\\.rsc\$") and type!="directory"] do={
    :local fn [/file/get $f name]
    :local m [:pick $fn ([:len $b] + 10) ([:len $fn] - 4)]
    :local c [/file/get $f contents]
    :local inst ""
    :onerror e in={ :set inst [/system/script/get ("cfm-" . $m) source] } do={}
    :if ($c != $inst) do={
      :onerror e in={
        :local pc [:parse $c]
        $pc
        :set ($cfmMgrWork->[:len $cfmMgrWork]) $m
        :set ld ($ld . ", " . $m)
      } do={
        :put ({%MGR004 m=$m e=$e%})
        :log warning ({%MGR005 m=$m e=$e%})
        :onerror e2 in={ /system/script/run ("cfm-" . $m) } do={}
      }
    }
  }
  :if ([:len $ld] > 0) do={ :put ({%MGR006 ld=[:pick $ld 2 [:len $ld]]%}) }
  :return [:len $cfmMgrWork]
}

# ---------- SSH to devices ----------
:global cfmExec do={
  :local r ({"exit-code"=255;"output"=""})
  :onerror e in={ :set r [/system/ssh-exec address=$ip user="cfm" command=$cmd as-value] } do={ :set ($r->"output") ("ssh-exec: " . $e) }
  :return $r
}

# ---------- Role / primary ----------
# Loads the data if not done yet (callers such as $cfmTick use cfmG afterwards). If that fails - there is no work/ on a
# backup, and as long as rings.dat or the latest version has not been mirrored yet, the data are missing as well (lab
# 2026-11-08: "no such item (/file/get)", the tick and with it the mirror stopped working) -, the list of managers comes
# from cfm-conf, which the role base creates on every device.
:global cfmIsPrimary do={
  :global cfmMB; :global cfmG; :global cfmLoadData; :global cfmFileEx
  :if ([$cfmFileEx ([$cfmMB] . "/meta/PROMOTED")]) do={ :return true }
  :if ([:typeof $cfmG] != "array") do={ :onerror e in={ $cfmLoadData } do={ :global cfmMgrData; :set cfmMgrData 0 } }
  :local p [:tostr [:pick ($cfmG->"managers") 0]]
  :if ([:len $p] = 0) do={ :onerror e in={ /system/script/run cfm-conf; :global cfmConf; :set p [:tostr [:pick ($cfmConf->"mgrs") 0]] } do={} }
  :if ([:len $p] = 0) do={ :return false }
  :return ([:len [/ip/address/find where address~("^" . $p . "/")]] > 0)
}

# ---------- External backup (Git host with ssh-exec) ----------
:global cfmHook do={
  :global cfmG; :global cfmLoadData
  :if ([:typeof $cfmG] != "array") do={ $cfmLoadData }
  :local h ($cfmG->"hook")
  :if ([:len [:tostr ($h->"host")]] = 0) do={ :return "" }
  :local hv "-"; :if ([:len [:tostr $ver]] > 0) do={ :set hv ("v" . $ver) }
  :local hh "-"; :if ([:len [:tostr $host]] > 0) do={ :set hh $host }
  # a new hook.hostKey counts at once, not only after this release has been applied on the manager (DS1.5.1)
  :global cfmKhLocal; :if ([:len [:tostr ($h->"hostKey")]] > 0) do={ :onerror e in={ $cfmKhLocal } do={} }
  :onerror e in={
    :local r [/system/ssh-exec address=($h->"host") user=($h->"user") command=($ev . " " . $hv . " " . $hh) as-value]
    # an error of the other side comes as an exit code, not as :onerror
    :local ec [:tostr ($r->"exit-code")]
    :if ([:len $ec] = 0 or $ec = "0") do={ :log info ({%MGR007 ev=$ev output=[:pick ($r->"output") 0 200]%}) } else={
      :log warning ({%MGR008 ev=$ev e=[:pick ($r->"output") 0 200]%})
    }
  } do={ :log warning ({%MGR008 ev=$ev e=$e%}) }
  :return ""
}

# ---------- Manifests (per device, with MAC) ----------
# plan=<host>: only for this host a plan manifest from the snapshot plan/ ($cfmPlan); role=<roles>: with these instead
# of the roles from the inventory (trying out a change of roles). Which files a device gets is decided by $cfmMfWant
# from lib/mgr-mf.rsc of the version it gets (DG2.5): loaded once per version; if it is missing there, the devices of
# this version get no new manifest.
:global cfmManifests do={
  :global cfmSt
  :global cfmMB; :global cfmRings; :global cfmInvLoad; :global cfmVaultGet; :global cfmWrite
  :global cfmJson; :global cfmG; :global cfmLoadData; :global cfmCapsmen; :global cfmFileEx
  :local b [$cfmMB]
  :local rg [$cfmRings]
  :local pl [:len $plan]
  :if ($pl > 0) do={ $cfmLoadData ver=0 } else={ $cfmLoadData }
  # Shared WireGuard key of the routers (DR4.2): public key into the manifests of the routers; it is only created or
  # taken over with a real release, not in the dry run
  :global cfmWg
  :local wgpub ""
  :if ([:typeof $cfmWg] = "array" and [:len ($cfmWg->"peers")] > 0) do={
    :if ($pl = 0) do={ :global cfmWgKey; :set wgpub [$cfmWgKey] } else={ :set wgpub [:tostr ([$cfmJson ($b . "/meta/vault.dat")]->"wgpub")] }
  }
  # Key of the site coupling (DR4.3) likewise: wg.site, public "wgsitepub"
  :local wgsp ""
  :if ([:typeof $cfmWg] = "array" and [:len ($cfmWg->"sites")] > 0) do={
    :if ($pl = 0) do={ :global cfmWgKey; :set wgsp [$cfmWgKey k="site"] } else={ :set wgsp [:tostr ([$cfmJson ($b . "/meta/vault.dat")]->"wgsitepub")] }
  }
  :local reap ([:tonsec [:totime ($cfmG->"reapply")]] / 1000000000)
  :local inv [$cfmInvLoad]
  :local cms [$cfmCapsmen $inv]
  # DNS names of the devices for the routers (DN1.1): adopted devices with names made of letters, digits, "-"
  :global cfmEnrolled
  :local dnsH ({})
  :foreach hn,hd in=$inv do={
    :if ([$cfmEnrolled $hd] and [:len [:tostr ($hd->"ip")]] > 0 and $hn ~ "^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?\$") do={ :set ($dnsH->$hn) [:tostr ($hd->"ip")] }
  }
  :local ord [$cfmJson ($b . "/meta/upgrade.dat")]
  # Host keys of the managers (DS1.5.1), only with sshHostKeys=pin
  :global cfmKhPin; :global cfmKhMgr; :local mk ({})
  :if ([:typeof $cfmKhPin] != "nothing") do={ :if ([$cfmKhPin]) do={ :set mk [$cfmKhMgr] } }
  :local cnt 0
  # DNS self-service over https (TODO 69, DN3.2.1): name from dns.rsc self.name as the second name in the certificate of
  # the routers (tls "a"), plus per router the management addresses of the others ("rpeer") - temporary permissions are
  # passed on to them over REST
  :global cfmDns
  :local selfFq ""
  :local rtrIp ({})
  :if ([:len ($cfmDns->"self"->"zones")] > 0) do={
    :local sn [:tostr ($cfmDns->"self"->"name")]
    :if ([:len $sn] > 0) do={
      :set selfFq $sn
      :if ([:typeof [:find $sn "."]] != "num") do={ :set selfFq ($sn . "." . [:tostr ($cfmG->"domain")]) }
      :set selfFq [:convert $selfFq transform=lc]
    }
    :foreach rn,rd in=$inv do={ :if ((("," . [:tostr ($rd->"role")] . ",") ~ ",router,") and [:len [:tostr ($rd->"ip")]] > 0 and [$cfmEnrolled $rd]) do={ :set ($rtrIp->$rn) [:tostr ($rd->"ip")] } }
  }
  # MACs of the routers (DP3.1): the filters of isolated VLANs recognize the gateway by them (a bridge filter cannot
  # check IP addresses reliably). Only if a VLAN is isolated - otherwise every manifest would stay the same
  :global cfmVlans
  :local rmac ({})
  :local anyIso false
  :foreach vid,vv in=$cfmVlans do={ :if ([:tostr ($vv->"isolate")] = "yes") do={ :set anyIso true } }
  :if ($anyIso) do={
    :foreach rn,rd in=$inv do={
      :if (("," . [:tostr ($rd->"role")] . ",") ~ ",router,") do={
        :local rm ""
        :onerror e in={ :set rm [:tostr ([$cfmSt $rn]->"mac")] } do={}
        :if ([:len $rm] > 0) do={ :set ($rmac->[:len $rmac]) $rm } else={ :log warning ({%MGR009 rn=$rn%}) }
      }
    }
  }
  # APs in the inventory (TODO 58, DW4.2.1): the CAPsMAN removes fixed Wi-Fi interfaces of identities that are missing
  # here (AP dismantled, host file gone). Only in the manifest of the CAPsMAN devices
  :local apl ({})
  :foreach an,ad in=$inv do={ :if (("," . [:tostr ($ad->"role")] . ",") ~ ",ap,") do={ :set ($apl->[:len $apl]) $an } }
  # Nobody has the role capsman (DW1.5.1): manifests with an empty cm would switch off the CAPsMAN and with it the Wi-Fi
  # of a site whose primary did this without the role up to 0.9.2. The devices keep their manifests until the role is
  # assigned. Without APs only if the primary still transmits as the CAPsMAN itself
  :if ([:len $cms] = 0) do={
    :local nocm ([:len $apl] > 0)
    :if (!$nocm) do={ :onerror e in={ :set nocm ([/interface/wifi/capsman/get enabled] and [:len [/interface/wifi/find where default-name~"^wifi" and !disabled]] > 0) } do={} }
    :if ($nocm) do={
      :log error {%MGR073%}
      :put {%MGR073%}
      :return 0
    }
  }
  # Version per device, collect the sources (archive/vN or plan)
  :local dv ({})
  :local srcs ({})
  :foreach name,d in=$inv do={
   :if ($pl = 0 or $plan = $name) do={
    :local ring [:tostr ($d->"ring")]
    :if ([:len $ring] = 0) do={ :set ring "2" }
    :local v ($rg->("r" . $ring))
    :if ($pl > 0) do={ :set v 0 }
    :if ([:len [:tostr $v]] > 0) do={
      :set ($dv->$name) ({$v;$ring})
      :if ($pl > 0) do={ :set ($srcs->"plan") 1 } else={ :set ($srcs->("archive/v" . $v)) 1 }
    }
   }
  }
  :foreach src,x in=$srcs do={
    # load the manifest rules of this version (DG2.5)
    :local how ""
    :local mf ($b . "/" . $src . "/lib/mgr-mf.rsc")
    :if ([$cfmFileEx $mf]) do={
      :onerror e in={ [[:parse [/file/get $mf contents]]]; :set how $src } do={ :log warning ({%MGR010 src=$src e=$e%}) }
    }
    :global cfmMfWant
    :if ([:len $how] = 0 or [:typeof $cfmMfWant] = "nothing") do={
      :log warning ({%MGR011 src=$src%})
    } else={
     :local fx ([$cfmJson ($b . "/" . $src . "/index.dat")]->"files")
     :foreach name,vr in=$dv do={
      :local d ($inv->$name)
      :local v ($vr->0)
      :local ring ($vr->1)
      :local isrc ("archive/v" . $v)
      :if ($pl > 0) do={ :set isrc "plan" }
      :if ($isrc = $src) do={
       # File name from the serial number: the system ID of a CHR may contain "/" (TODO 42)
       :local sfn ""
       :for i from=0 to=([:len ($d->"serial")] - 1) do={ :local c [:pick ($d->"serial") $i]; :if ($c = "/") do={ :set c "_" }; :set sfn ($sfn . $c) }
       :local out ($b . "/live/m/" . $sfn . ".mf")
       :if ($pl > 0) do={ :set out ($b . "/plan/m/" . $sfn . ".mf") }
       :local key [$cfmVaultGet ("mac." . ($d->"serial"))]
       :if ([:len $key] > 0) do={
        :local rol [:tostr ($d->"role")]
        :if ($pl > 0 and [:len $role] > 0) do={ :set rol $role }
        :local want ({})
        :onerror e in={ :set want [$cfmMfWant name=$name role=$rol fx=$fx] } do={ :log warning ({%MGR012 name=$name how=$how e=$e%}) }
        :local fl ({})
        :local ok ([:len $want] > 0)
        :foreach w in=$want do={
          :local h ($fx->($w->0))
          :if ([:len $h] > 0) do={ :set ($fl->[:len $fl]) ({($w->0);$h;($w->1)}) } else={
            :if (($w->2) = 1) do={ :set ok false; :log warning ({%MGR013 name=$name src=$src w=($w->0)%}) }
          }
        }
        :if ($ok) do={
          :local m ({"v"=$v;"src"=$src;"name"=$name;"role"=$rol;"ring"=[:tonum $ring];"ip"=($d->"ip");"serial"=($d->"serial");"reapply"=$reap;"watchdog"=($cfmG->"watchdog");"cm"=$cms;"files"=$fl})
          :local rl ("," . $rol . ",")
          :if ($rl ~ ",router,") do={ :set ($m->"dns") $dnsH }
          :if ($rl ~ ",router," and [:len $wgpub] > 0) do={ :set ($m->"wgpub") $wgpub }
          :if ($rl ~ ",router," and [:len $wgsp] > 0) do={ :set ($m->"wgsitepub") $wgsp }
          :if ($rl ~ ",router," and [:len $rtrIp] > 1) do={
            :local rp ({})
            :foreach rn,ri in=$rtrIp do={ :if ($rn != $name) do={ :set ($rp->[:len $rp]) $ri } }
            :set ($m->"rpeer") $rp
          }
          :if ([:len $rmac] > 0) do={ :set ($m->"rmac") $rmac }
          :if ([:len $mk] > 0) do={ :set ($m->"mk") $mk }
          :if ($rl ~ ",capsman,") do={ :set ($m->"aps") $apl }
          # Certificate (DS3.6, lib/mgr-tls.rsc): name, available certificate with hash; does not change the manifest
          # hash of the agent (a new certificate is not an apply)
          :if ([:len [:tostr ($cfmG->"tls"->"signer")]] > 0) do={
            :global cfmTlsCn
            :local tf ("live/c/" . $sfn . ".pem")
            :local th ""
            :if ([$cfmFileEx ($b . "/" . $tf)]) do={ :onerror e in={ :set th [:convert [/file/get ($b . "/" . $tf) contents] transform=sha512 to=hex] } do={} }
            :local tsv ($cfmG->"tls"->"services")
            :if ([:typeof $tsv] = "nothing") do={ :set tsv {"www-ssl";"api-ssl"} }
            :set ($m->"tls") ({"cn"=[$cfmTlsCn $name];"f"=$tf;"h"=$th;"r"=[:tonum ($cfmG->"tls"->"renew")];"s"=$tsv})
            :if ($rl ~ ",router," and [:len $selfFq] > 0) do={ :set ($m->"tls"->"a") ({$selfFq}) }
          }
          # open RouterOS order ($cfmUpgrade); does not change the manifest hash of the agent
          :if ($pl = 0 and [:typeof ($ord->$name)] = "array") do={ :set ($m->"ros") ($ord->$name) }
          :local body [:serialize to=json $m]
          :local mac [:convert ($key . [:convert $body transform=sha512 to=hex]) transform=sha512 to=hex]
          $cfmWrite $out ($body . "\n# mac=" . $mac . "\n")
          :set cnt ($cnt + 1)
        }
       }
      }
     }
    }
  }
  # announce new manifests to the backup manager right away (DM3.4)
  :if ($pl = 0) do={ :global cfmMirIdx; :if ([:typeof $cfmMirIdx] != "nothing") do={ :onerror e in={ $cfmMirIdx } do={} } }
  :return $cnt
}

# Check work/ files for size (/file get only reads ~60 KB), syntax (:parse) and texts not inserted -> "" or a list.
# Not inserted texts: a file copied from the source tree instead of an archive of tools/release-build.py or
# tools/upload-seed.sh still holds markers (DG1.7.2); the marker start is written in two parts here, so the generator
# leaves this line alone.
# dir=<directory>: instead of work/ ($cfmPlan from=)
:global cfmParseWork do={
  :global cfmMB
  :local b [$cfmMB]
  :local w "work"
  :if ([:len [:tostr $dir]] > 0) do={ :set w $dir }
  :local bad ""
  :foreach f in=[/file/find where name~("^" . $b . "/" . $w . "/") and type!="directory"] do={
    :local n [/file/get $f name]
    :if ([/file/get $f size] > 60000) do={ :set bad ($bad . " " . $n . " (>60KB)") } else={
      :local mk false
      :if ($n ~ "\\.(rsc|js)\$") do={ :if ([:typeof [:find [/file/get $f contents] ("{" . "%")]] = "num") do={ :set mk true; :set bad ($bad . " " . $n . {%MGR067%}) } }
      :if (!$mk and $n ~ "\\.rsc\$") do={ :onerror e in={ :local x [:parse [/file/get $f contents]] } do={ :set bad ($bad . " " . $n . " (" . $e . ")") } }
    }
  }
  :return $bad
}

# ---------- Releases / rings ----------
# Never two releases or promotions at once (DM2.5): admin, cfm-lease and the tick ($cfmAutoPromote) read rings.dat,
# compute and write it back - in between, a release copies the archive for seconds. $cfmRelLock waits up to 120 s for a
# running operation (older than 10 min = left behind) and returns the ID of the lock, 0 = the other one is still
# running. $cfmRelLock free=<ID> only releases one's own: a release does so before hook and push, after that the next
# operation may already hold the lock
:global cfmRelLock do={
  :global cfmRelBusy
  :if ([:typeof $free] != "nothing") do={ :if ([:tostr $cfmRelBusy] = [:tostr $free]) do={ :set cfmRelBusy }; :return 0 }
  :local busy do={ :global cfmRelBusy; :return ([:typeof $cfmRelBusy] = "num" and ([:tonsec [:timestamp]] - $cfmRelBusy) < 600000000000) }
  :local w 0
  :while ($w < 120) do={
    :if (![$busy]) do={
      :local t [:tonsec [:timestamp]]
      :set cfmRelBusy $t
      # if two accessed it at once, the later entry counts
      :delay 50ms
      :if ($cfmRelBusy = $t) do={ :return $t }
    }
    :delay 1s
    :set w ($w + 1)
  }
  :return 0
}
# Error text without the addition " (:error; line N)" that RouterOS appends - for passing an error on
:global cfmErrTxt do={
  :local t [:tostr $1]
  :local p [:find $t " (:error"]
  :if ([:typeof $p] = "num") do={ :set t [:pick $t 0 $p] }
  :return $t
}
:global cfmRelease do={
  :global cfmReleaseDo; :global cfmRelLock; :global cfmErrTxt
  :local lk [$cfmRelLock]
  :if ($lk = 0) do={ :error {%MGR072%} }
  :local v ""
  :local er ""
  :onerror e in={ :set v [$cfmReleaseDo msg=$msg all=$all force=$force lk=$lk] } do={ :set er [$cfmErrTxt $e] }
  $cfmRelLock free=$lk
  :if ([:len $er] > 0) do={ :error $er }
  :return $v
}
:global cfmReleaseDo do={
  :global cfmRelLock
  :global cfmMB; :global cfmIsPrimary; :global cfmWrite; :global cfmRings; :global cfmManifests
  :global cfmHook; :global cfmPush; :global cfmNow; :global cfmParseWork; :global cfmCheck; :global cfmArchivePrune
  :local b [$cfmMB]
  :if (![$cfmIsPrimary]) do={ :error {%MGR014%} }
  :local bad [$cfmParseWork]
  :if ([:len $bad] > 0) do={ :error ({%MGR015 bad=$bad%}) }
  # check of the contents (mgr-check): errors stop the release, force=yes ignores them. The checker comes from work/
  # (TODO 21): after a framework update the installed one does not know the new settings yet and would hold up the first
  # release. If the new version does not load, the installed one checks. $cfmCheck itself loads the Wi-Fi part
  # (lib/mgr-checkw.rsc) from work/. Rollback on this manager (DM1.4): warning but no abort - the code of the last
  # release is valid, for the checker as well; if the apply of the new version fails again, it rolls back and marks it
  # as bad as usual
  :global cfmMgrRollback
  :local rb [$cfmMgrRollback]
  :if ([:len $rb] > 0) do={
    :put ({%MGR016 rb=$rb%})
  } else={
    :onerror e in={ [[:parse [/file/get ($b . "/work/lib/mgr-check.rsc") contents]]] } do={ :put ({%MGR017 e=$e%}) }
  }
  :global cfmCheck
  :local ck [$cfmCheck quiet=yes]
  :foreach w in=($ck->"warn") do={ :put ({%CHK062 w=$w%}) }
  :if ([:len ($ck->"err")] > 0) do={
    :foreach e in=($ck->"err") do={ :put ({%MGR018 e=$e%}) }
    :if ($force != "yes") do={ :error ({%MGR019 err=[:len ($ck->"err")]%}) }
    :put ({%MGR047%})
  }
  :local files [/file/find where name~("^" . $b . "/work/") and type!="directory"]
  :local rg [$cfmRings]
  :local v (($rg->"latest") + 1)
  :local idx ({})
  # Archive with /file/copy (TODO 71): RouterOS logs /file/add|set contents= including the content (system,info, with
  # syslog ~750 KB per release over the network), /file/copy not at all. Without /file/copy as before
  :foreach f in=$files do={
    :local n [/file/get $f name]
    :local rel [:pick $n ([:len $b] + 6) [:len $n]]
    :local c [/file/get $f contents]
    :local t ($b . "/archive/v" . $v . "/" . $rel)
    :onerror e in={ /file/remove [find where name=$t] } do={}
    :onerror e in={ /file/copy $f name=$t } do={ $cfmWrite $t $c }
    :set ($idx->$rel) [:convert $c transform=sha512 to=hex]
  }
  # rsc-check: allow json-type (date only for humans, cfm does not read it back)
  :local ix ({"v"=$v;"msg"=[:tostr $msg];"date"=([/system/clock/get date] . " " . [/system/clock/get time]);"files"=$idx})
  $cfmWrite ($b . "/archive/v" . $v . "/index.dat") [:serialize to=json $ix]
  :local now [$cfmNow]
  :set ($rg->"latest") $v
  :foreach r in={"0";"1";"2"} do={
    :if ($r = "0" or [:typeof ($rg->("r" . $r))] = "nothing" or $all = "yes") do={ :set ($rg->("r" . $r)) $v; :set ($rg->("t" . $r)) $now }
  }
  $cfmWrite ($b . "/meta/rings.dat") [:serialize to=json $rg]
  :local n [$cfmManifests]
  # Rings and manifests are done: release the lock, hook and push can take long if devices cannot be reached
  $cfmRelLock free=$lk
  # Separate the comment with a space (msg="text" like msg=" text")
  :local mt [:tostr $msg]
  :if ([:len $mt] > 0 and [:pick $mt 0 1] != " ") do={ :set mt (" " . $mt) }
  :put ({%MGR048 v=$v f=[:len $idx] n=$n mt=$mt%})
  :log info ({%MGR020 v=$v msg=[:tostr $msg]%})
  :local pr [$cfmArchivePrune]
  :if ($pr > 0) do={ :put ({%MGR021 pr=$pr%}) }
  $cfmHook ev="release" ver=$v
  :if ($all = "yes") do={ $cfmPush } else={ $cfmPush ring=0 }
  :return $v
}

:global cfmPromote do={
  :global cfmMB; :global cfmRings; :global cfmWrite; :global cfmManifests; :global cfmHook
  :global cfmPush; :global cfmNow; :global cfmRelLock; :global cfmErrTxt
  :local lk [$cfmRelLock]
  :if ($lk = 0) do={ :error {%MGR072%} }
  :local r [:tonum $ring]
  :local v ""
  :local er ""
  :onerror e in={
    :local rg [$cfmRings]
    :if ($r < 1 or $r > 2) do={
      :set r 1
      :if (($rg->"r1") = ($rg->"r0")) do={ :set r 2 }
    }
    :set v ($rg->("r" . ($r - 1)))
    :set ($rg->("r" . $r)) $v
    :set ($rg->("t" . $r)) [$cfmNow]
    $cfmWrite ([$cfmMB] . "/meta/rings.dat") [:serialize to=json $rg]
    $cfmManifests
  } do={ :set er [$cfmErrTxt $e] }
  $cfmRelLock free=$lk
  :if ([:len $er] > 0) do={ :error $er }
  :put ({%MGR022 r=$r v=$v%})
  :log info ({%MGR023 r=$r v=$v%})
  $cfmHook ev="promote" ver=$v host=("ring" . $r)
  $cfmPush ring=$r
}

:global cfmRollback do={
  :global cfmMB; :global cfmRelease; :global cfmWrite; :global cfmHook; :global cfmFileEx
  :local b [$cfmMB]
  :if (![$cfmFileEx ($b . "/archive/v" . $ver . "/index.dat")]) do={ :error ({%MGR024 ver=$ver%}) }
  # replace work/ by the old state (not saved, admin guide 12), then release normally. Only touch what differs (flash);
  # copy first, then remove what did not exist in the old version
  :global cfmRelLock; :global cfmErrTxt
  :local lk [$cfmRelLock]
  :if ($lk = 0) do={ :error {%MGR072%} }
  :local er ""
  :onerror e in={
    :local have ({})
    :foreach f in=[/file/find where name~("^" . $b . "/work/") and type!="directory"] do={ :set ($have->[/file/get $f name]) 1 }
    :foreach f in=[/file/find where name~("^" . $b . "/archive/v" . $ver . "/") and type!="directory"] do={
      :local n [/file/get $f name]
      :local rel [:pick $n ([:len ($b . "/archive/v" . $ver)] + 1) [:len $n]]
      :if ($rel != "index.dat") do={
        :local t ($b . "/work/" . $rel)
        :local c [/file/get $f contents]
        :local eq false
        :if ([:typeof ($have->$t)] != "nothing") do={ :onerror e2 in={ :set eq ([/file/get $t contents] = $c) } do={} }
        :if (!$eq) do={
          :onerror e2 in={ /file/remove [find where name=$t] } do={}
          :onerror e2 in={ /file/copy $f name=$t } do={ $cfmWrite $t $c }
        }
        :set ($have->$t)
      }
    }
    :foreach n,x in=$have do={ /file/remove [find where name=$n] }
  } do={ :set er [$cfmErrTxt $e] }
  $cfmRelLock free=$lk
  :if ([:len $er] > 0) do={ :error $er }
  # force: an old, proven state should not fail because of newer check rules
  :local v [$cfmRelease msg=({%MGR049 ver=$ver%}) all=$all force="yes"]
  $cfmHook ev="rollback" ver=$v host=("from-v" . $ver)
}

# ---------- Clean up the archive (DG2.4) ----------
# Keeps the last archiveKeep versions (global.rsc, default 5) and all versions that a ring uses or a device reports
# (applied, pending, marked as broken).
:global cfmArchivePrune do={
  :global cfmSt
  :global cfmMB; :global cfmRings; :global cfmInvLoad; :global cfmJson; :global cfmG
  :local b [$cfmMB]
  :local rg [$cfmRings]
  :local k [:tonum $keep]
  :if ([:typeof $k] != "num") do={ :set k [:tonum ($cfmG->"archiveKeep")] }
  :if ([:typeof $k] != "num") do={ :set k 5 }
  :if ($k < 1) do={ :set k 1 }
  :local used ({})
  :foreach r in={"r0";"r1";"r2";"latest"} do={ :set ($used->[:tostr ($rg->$r)]) 1 }
  :foreach name,d in=[$cfmInvLoad] do={
    :local s [$cfmSt $name]
    :foreach f in={"v";"pending";"bad";"target"} do={ :if ([:len [:tostr ($s->$f)]] > 0) do={ :set ($used->[:tostr ($s->$f)]) 1 } }
  }
  :local lim ([:tonum ($rg->"latest")] - $k)
  :local pre ($b . "/archive/v")
  :local n 0
  :foreach f in=[/file/find where name~("^" . $pre . "[0-9]+\$") and type="directory"] do={
    :local vs [:pick [/file/get $f name] [:len $pre] 99]
    :if ([:tonum $vs] <= $lim and [:typeof ($used->$vs)] = "nothing") do={
      :local dd ($pre . $vs)
      # index.dat first: this way a half deleted version counts as missing right away
      :onerror e in={ /file/remove [find where name=($dd . "/index.dat")] } do={}
      :foreach x in=[/file/find where name~("^" . $dd . "/") and type!="directory"] do={ /file/remove $x }
      :local ds [/file/find where name~("^" . $dd . "(/|\$)") and type="directory"]
      :for i from=([:len $ds] - 1) to=0 step=-1 do={ :onerror e in={ /file/remove [:pick $ds $i] } do={} }
      :set n ($n + 1)
    }
  }
  :if ($n > 0) do={ :log info ({%MGR034 n=$n k=$k%}) }
  :return $n
}
