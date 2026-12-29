# ============================================================
# cfm lib/agent.rsc – device agent (installed as script "cfm-agent")
# Runs at boot, every <interval> and when the manager pushes.
#
#  1. Fetch manifest live/m/<serial>.mf from the first manager that can be reached
#  2. Check the MAC with the device key (cfm:key) – otherwise discard it
#  3. New/changed (or reapply due)? -> load files, check SHA-512
#  4. /system backup save, arm the watchdog
#  5. Import lib + data + host + roles, remove orphaned objects
#     Error -> remember the version as "bad", roll back with /system backup load
#  6. Confirm that the manager is reachable -> watchdog off; otherwise rollback after the timeout
#  7. RouterOS order in the manifest ("ros", $cfmUpgrade)? -> load the packages from the manager,
#     reboot at once or at the time in at (scheduler cfm-upgrade)
#  8. AP with isolated VLANs: add newly created Wi-Fi interfaces to cfm-iso (DP3.1.1)
#  9. Status (JSON) + export (without secrets) to cfm/out/ – the manager collects them
#
# Mode through :global cfmArg (set by the caller, deleted here):
#   ""  normal | "force" forces the apply ("bad" versions too) | "wd" watchdog
#   {"mode"="audit";"op"="report|mark|purge";"sel"="all|A1,A3"}
#   {"mode"="plan"}  dry run with plan/m/<serial>.mf: shows changes, applies nothing
# ============================================================
:global cfmConf; :global cfmArg; :global cfmMf; :global cfmDl; :global cfmDir; :global cfmTmp

:local arg $cfmArg
:set cfmArg

# Read a file robustly (DG4.4.1): by name, otherwise through the file list; must=yes up to 5 attempts. $1=file,
# p=property (contents). Reasons and the same version in lib/lib.rsc (there for roles, here before they are imported)
:global cfmFGet do={
  :local pp [:tostr $p]
  :if ([:len $pp] = 0) do={ :set pp "contents" }
  :local n 1
  :if ([:tostr $must] = "yes") do={ :set n 5 }
  :local r ""
  :local ok false
  :for t from=1 to=$n do={
    :if (!$ok) do={
      :if ($t > 1) do={ :delay 1s }
      :onerror e in={ :set r [/file/get $1 $pp]; :set ok true } do={}
      :if (!$ok) do={
        :onerror e in={
          :local id [/file/find where name=$1]
          :if ([:len $id] > 0) do={ :set r [/file/get ($id->0) $pp]; :set ok true }
        } do={}
        :if ($ok) do={ :if ($t > 1) do={ :log warning ({%APL075 f=$1 t=$t%}) } else={ :log info ({%APL075 f=$1 t=$t%}) } }
      }
    }
  }
  :if (!$ok) do={ :error ({%APL076 f=$1 n=$n%}) }
  :return $r
}

:global cfmWrite do={
  # by name instead of /file/find (TODO 21, there are hundreds of files on the manager). /file/get may still return a
  # deleted file as an entry without a name - then create it again. Same content: do not write (flash, DG4.7.1)
  :local ex false
  :local eq false
  :onerror e in={ :if ([:len [/file/get $1 name]] > 0) do={ :set ex true; :set eq ([/file/get $1 contents] = $2) } } do={}
  :if ($eq) do={ :return true }
  :if ($ex) do={ :onerror e in={ /file/set $1 contents=$2 } do={ /file/add name=$1 contents=$2 } } else={
    # "file already exists": cannot be reached by name (DG4.4.1)
    :onerror e in={ /file/add name=$1 contents=$2 } do={
      :local id [/file/find where name=$1]
      :if ([:len $id] = 0) do={ :error $e }
      /file/set ($id->0) contents=$2
      :log info ({%APL075 f=$1 t=1%})
    }
  }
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

# Text to ASCII for the log (remote syslog turns non-ASCII into "?", DU3.4): for message texts that end up in a variable
# first (the generator only converts texts directly in the log call, DG1.7.2). Same version as in lib/mgr-core.rsc
# (there for manager sessions without an agent run), compared with ASCII_MAP in tools/i18n-test.py.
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

# Fetch a file from the manager (SFTP, key login as cfmd-<name>). r=path on the manager (relative to cfm/, with
# abs="yes" relative to the root), l=local file, prefer=manager to try first. Returns the manager used. Own addresses:
# the primary (which has the user of the devices) copies locally instead of asking itself over SFTP - that only costs
# CPU and on the CHR occasionally only gave up after 40 s. A backup manager skips them (TODO 44). If a backup manager is
# fetching its mirror right now (cfmMirBusy, mgr-auto), wait first (up to 5 min): meanwhile the SFTP server of the
# primary does not answer any further downloads (otherwise "no manager reachable").
:global cfmFetch do={
  :global cfmConf; :global cfmMirBusy
  :local mw 0
  :while ([:typeof $cfmMirBusy] = "num" and $mw < 60) do={ :delay 5s; :set mw ($mw + 1) }
  :local own ({})
  :foreach i in=[/ip/address/find] do={
    :local a [:tostr [/ip/address/get $i address]]
    :set ($own->[:pick $a 0 [:find $a "/"]]) 1
  }
  :local self ([:len [/user/find where name=($cfmConf->"user")]] > 0)
  :local order ({})
  :if ([:len $prefer] > 0) do={ :set ($order->0) $prefer }
  :foreach m in=($cfmConf->"mgrs") do={ :if ($m != $prefer) do={ :set ($order->[:len $order]) $m } }
  :local p (($cfmConf->"path") . "/" . $r)
  :if ($abs = "yes") do={ :set p $r }
  :foreach m in=$order do={
    :local ok false
    :onerror e in={
      :if ([:typeof ($own->$m)] = "nothing") do={
        /tool/fetch url=("sftp://" . $m . "/" . $p) user=($cfmConf->"user") dst-path=$l as-value
        :set ok true
      } else={
        :local f [/file/find where name=$p and type!="directory"]
        :if ($self and [:len $f] = 1 and $p != $l) do={
          /file/remove [find where name=$l]
          /file/copy $f name=$l
          :set ok true
        }
      }
    } do={}
    :if ($ok) do={ :return $m }
  }
  :return ""
}

# Store status + (optional) export locally (<cfmTmp>/out/, TODO 129). The manager collects both over SFTP ($cfmCollect)
# – devices only have read access on the manager on purpose.
:global cfmReport do={
  :global cfmWrite; :global cfmTmp
  :local d $cfmTmp
  :local s $st
  :set ($s->"serial") $serial
  :set ($s->"target") $target
  :set ($s->"sv") $sv
  # RouterOS 7.25 reports the version without the channel ("7.25.1" instead of "7.24.5 (stable)"); :deserialize on the
  # manager turned that into an IP address (7.25.0.1, "7.25" -> 7.0.0.25). With the channel it stays text, the manager
  # cuts it at the first space
  :local ros [/system/resource/get version]
  :if ([:typeof [:find $ros " "]] = "nil") do={
    :local ch "-"
    :onerror e in={ :set ch [/system/package/update/get channel] } do={}
    :set ros ($ros . " (" . $ch . ")")
  }
  # rsc-check: allow json-type (channel behind it, see above)
  :set ($s->"ros") $ros
  :set ($s->"model") [/system/resource/get board-name]
  # RouterBOARD model (e.g. C52iG-5HaxD2HaxD instead of "hAP ax²"): with it the NetBox import finds the device type in
  # the Device Type Library (DT2.3). CHR/x86 do not know /system/routerboard - even reading it in fails, hence :parse
  :onerror e in={ :set ($s->"rb") [[:parse ":return [/system/routerboard/get model]"]] } do={}
  # Bridge MAC (DP3.1): the filters of isolated VLANs recognize the routers by it (the manager writes the MACs of the
  # routers into the manifest). Stays text with :deserialize (lab 2026-10-12)
  :onerror e in={ :set ($s->"mac") [:tostr [/interface/bridge/get [find where name="bridge"] mac-address]] } do={}
  :set ($s->"seen") $now
  # Architecture + installed packages: the manager provides RouterOS packages based on them
  :set ($s->"arch") [/system/resource/get architecture-name]
  :local pk ({})
  :onerror e in={
    :foreach i in=[/system/package/find where !disabled and !available] do={ :set ($pk->[:len $pk]) [/system/package/get $i name] }
  } do={ :foreach i in=[/system/package/find] do={ :set ($pk->[:len $pk]) [/system/package/get $i name] } }
  :set ($s->"pkgs") $pk
  # free space for RouterOS packages ($cfmUpgrade, TODO 38). With a flash/ directory the root (where packages go) is in
  # RAM, and free-hdd-space does not describe it -> no value
  :if (!($d ~ "^flash/")) do={ :set ($s->"fs") [/system/resource/get free-hdd-space] }
  # Versions that RouterOS installs (device-mode, 7.25.3 or later): "7.24.4..7.*,7.23.7..7.23.*,…"; $cfmUpgrade checks
  # them
  :onerror e in={
    :local dm [/system/device-mode/get]
    :local av [:tostr ($dm->"allowed-versions")]
    :if ([:len $av] > 0 and ($dm->"install-any-version") != true) do={ :set ($s->"av") ("v" . $av) }
  } do={}
  # Neighbors per physical port ($cfmLinks): {port;identity;port of the other side;"m"MAC;platform} (for bridge ports,
  # interface is a list "ether2;bridge", interface-name e.g. "bridge/ether3")
  :local nb ({})
  :onerror e in={
    :foreach n in=[/ip/neighbor/find] do={
      :local g [/ip/neighbor/get $n]
      :local iv ($g->"interface")
      :local pt [:tostr $iv]
      :if ([:typeof $iv] = "array") do={ :set pt [:tostr ($iv->0)] }
      :if ([:len [/interface/ethernet/find where name=$pt]] > 0) do={
        :local rp [:tostr ($g->"interface-name")]
        :local sl [:find $rp "/"]
        :if ([:typeof $sl] != "nil") do={ :set rp [:pick $rp ($sl + 1) [:len $rp]] }
        :set ($nb->[:len $nb]) ({$pt;[:tostr ($g->"identity")];$rp;("m" . [:tostr ($g->"mac-address")]);[:tostr ($g->"platform")]})
      }
    }
  } do={}
  :set ($s->"nb") $nb
  # Ethernet ports of the device (NetBox comparison, TODO 55): the export only names ports with a setting of their own
  :local eth ({})
  :onerror e in={ :foreach i in=[/interface/ethernet/find] do={ :set ($eth->[:len $eth]) [/interface/ethernet/get $i name] } } do={}
  :set ($s->"eth") $eth
  # Bridge ports blocked by BPDU guard (TODO 100): RouterOS sets the role to disabled and writes the reason into about;
  # the port stays inactive until someone switches it off and on again - the log only mentions it once
  :local bg ({})
  :onerror e in={ :foreach i in=[/interface/bridge/port/find where inactive and !disabled and about~"BPDU guard"] do={ :set ($bg->[:len $bg]) [:tostr [/interface/bridge/port/get $i interface]] } } do={}
  :if ([:len $bg] > 0) do={ :set ($s->"bpdu") $bg }
  # APs: current channel per radio ($cfmChannels, $cfmWifiScan), {radio;"c"channel}. A CAPsMAN only reports its own
  # radios if they transmit (capsmanRadios, TODO 46) - its interface list also contains those of all CAPs
  :global cfmMf
  :local isAp (("," . [:tostr ($cfmMf->"role")] . ",") ~ ",ap,")
  :local ownR false
  :if (!$isAp) do={ :onerror e in={ :set ownR ([/interface/wifi/capsman/get enabled] and [:len [/interface/wifi/find where default-name~"^wifi" and !disabled]] > 0) } do={} }
  :if ($isAp or $ownR) do={
    :local rd ({})
    :local sel [:toarray ""]
    :onerror e in={
      :if ($isAp) do={ :set sel [/interface/wifi/find] } else={ :set sel [/interface/wifi/find where default-name~"^wifi" and !disabled] }
    } do={}
    :onerror e in={
      :foreach i in=$sel do={
       # virtual APs (master-interface set) have no channel of their own (TODO 91: empty lines in $cfmChannels)
       :local mi ""
       :onerror e3 in={ :set mi [:tostr [/interface/wifi/get $i master-interface]] } do={}
       :if ([:len $mi] = 0) do={
        :local ch ""
        # Under CAPsMAN monitor does not return a field channel, only about "… channel: 2472/ax" (hardware 2026-10-03) -
        # then read it from there
        :onerror e2 in={
          :local mo [/interface/wifi/monitor $i once as-value]
          :set ch [:tostr ($mo->"channel")]
          :if ([:len $ch] = 0) do={
            :local ab [:tostr ($mo->"about")]
            :local p [:find $ab "channel: "]
            :if ([:typeof $p] = "num") do={
              :set ch [:pick $ab ($p + 9) [:len $ab]]
              :foreach t in={";";",";" "} do={ :local q [:find $ch $t]; :if ([:typeof $q] = "num") do={ :set ch [:pick $ch 0 $q] } }
            }
          }
        } do={}
        :set ($rd->[:len $rd]) ({[/interface/wifi/get $i name];("c" . $ch)})
       }
      }
    } do={}
    :set ($s->"radios") $rd
    # Local fallback (DW1.6): CAP enabled but not connected to any CAPsMAN -> the radios transmit with the local copy of
    # the master SSID, further ones only with fallback (DW1.12) ($cfmStatus: "Wi-Fi local", TODO 40d)
    :local fb false
    :if ($isAp) do={
      :onerror e in={
        :if ([/interface/wifi/cap/get enabled] and [:len [:tostr [/interface/wifi/cap/get current-caps-man-identity]]] = 0) do={ :set fb true }
      } do={}
    }
    :if ($fb) do={
      :set ($s->"wfb") 1
      :log warning {%APL001%}
    }
  }
  # status.json first: it creates cfm/out/ (otherwise "invalid file name" for the export on fresh devices)
  $cfmWrite ($d . "/out/status.json") [:serialize to=json $s]
  :if ($exp = true) do={
    :onerror e in={ /export terse file=($d . "/out/export") } do={ :log warning ({%APL002 e=$e%}) }
  }
  :return true
}

# Check a manifest: MAC = sha512(device key . sha512(body)). $1=file, key= -> manifest
:global cfmMfRead do={
  :global cfmFGet
  :local raw [$cfmFGet $1 must=yes]
  :local p [:find $raw "\n# mac="]
  :if ([:typeof $p] = "nil") do={ :error {%APL003%} }
  :local body [:pick $raw 0 $p]
  :local mac [:pick $raw ($p + 7) ($p + 135)]
  :if ([:convert ($key . [:convert $body transform=sha512 to=hex]) transform=sha512 to=hex] != $mac) do={ :error {%APL004%} }
  :return [:deserialize from=json $body]
}

# Load the files of a manifest (mf=) to d= and check them by SHA-512 (mgr= preferred). What is already there with the
# right hash stays (DG4.4, every SFTP fetch takes >= 1 s); what the manifest does not name goes away. /tool/fetch
# overwrites changed files in place: deleted and loaded again right away, /file/get no longer found them during the
# apply (hardware 7.25, ROUTEROS-QUIRKS).
:global cfmGetFiles do={
  :global cfmFetch; :global cfmFGet
  :local need ({})
  :foreach fe in=($mf->"files") do={ :set ($need->($d . "/" . ($fe->0))) ($fe->1) }
  :foreach f in=[/file/find where name~("^" . $d . "/") and type!="directory"] do={
    :local fn [/file/get $f name]
    :if ([:typeof ($need->$fn)] = "nothing") do={ /file/remove $f } else={
      :local ok false
      :onerror e in={ :set ok ([:convert [/file/get $f contents] transform=sha512 to=hex] = ($need->$fn)) } do={}
      :if ($ok) do={ :set ($need->$fn) }
    }
  }
  :local src [:tostr ($mf->"src")]
  :if ([:len $src] = 0) do={ :set src ("archive/v" . ($mf->"v")) }
  :foreach fe in=($mf->"files") do={
    :local lp ($d . "/" . ($fe->0))
    :if ([:typeof ($need->$lp)] != "nothing") do={
      # up to five attempts with 8/16/32/64 s in between (incomplete download, mirroring by the backup, TODO 44)
      :local ok false
      :local info ""
      :local w 8s
      :for t from=1 to=5 do={
        :if (!$ok) do={
          :if ($t > 1) do={ :delay $w; :set w ($w * 2) }
          :if ([$cfmFetch r=($src . "/" . ($fe->0)) l=$lp prefer=$mgr] != "") do={
            :delay 300ms
            # not readable: like an incomplete download, load it again (DG4.4.1)
            :local c ""
            :onerror e in={ :set c [$cfmFGet $lp must=yes] } do={}
            :if ([:convert $c transform=sha512 to=hex] = ($fe->1)) do={ :set ok true } else={ :set info ({%APL005 c=[:len $c] t=$t%}) }
          } else={ :set info ({%APL006 t=$t%}) }
        }
      }
      :if (!$ok) do={ :error ({%APL007 fe=($fe->0) info=$info%}) }
    }
  }
  :return true
}

# Import lib + data + host + roles from d= (order as in the manifest mf=), then remove orphaned objects. skip="post":
# skip *.post.rsc (dry run). The real run remembers the cfm objects that a *.post.rsc creates in <cfm>/post.json. The
# dry run keeps exactly these instead of reporting them as orphaned (DG3.4).
# Returns: "" or "<file>: <error>"
# On the manager, apply and manager commands share the globals (cfmG, cfmHost, library): cfmApplyBusy holds up
# $cfmLoadData, cfmMgrData (time stamp of a manager command, younger than 30 s) the apply, 120 s at most. Both first set
# their own flag, then check the other one.
:global cfmImportAll do={
  # first set the own flag, then wait for a running manager command ($cfmLoadData then steps aside)
  :global cfmMgrData
  :global cfmApplyBusy; :set cfmApplyBusy true
  :local mw 0
  :while ([:typeof $cfmMgrData] = "num" and $cfmMgrData > 0 and (([:tonsec [:timestamp]] / 1000000000) - $cfmMgrData) < 30 and $mw < 120) do={ :delay 1s; :set mw ($mw + 1) }
  :if ($mw >= 120) do={ :log warning {%APL008%} } else={
    :if ($mw > 0) do={ :log info ({%APL009 mw=$mw%}) }
  }
  :global cfmHost; :set cfmHost ({})
  # optional data file (DN1.1): without it, do not keep old values from an earlier run
  :global cfmLeases; :set cfmLeases ({})
  :global cfmMlag; :set cfmMlag ({})
  :global cfmDns; :set cfmDns ({})
  :global cfmSeen; :global cfmDir; :global cfmWrite; :global cfmLog; :global cfmFGet
  :local pf ($cfmDir . "/post.json")
  :local cur ""
  :local err ""
  :onerror e in={
    :foreach fe in=($mf->"files") do={
      :if (($fe->2) = 1) do={
        :set cur ($fe->0)
        :if ($skip = "post" and $cur ~ "\\.post\\.rsc\$") do={
          :local pk ({})
          :onerror e2 in={ :set pk [:deserialize from=json [$cfmFGet $pf]] } do={}
          :local n 0
          :if ([:tostr ($pk->"file")] = $cur) do={
            :foreach m,ks in=($pk->"keys") do={
              :if ([:typeof ($cfmSeen->$m)] = "array") do={
                :foreach k,x in=$ks do={ :set ($cfmSeen->$m->$k) 1; :set n ($n + 1) }
              }
            }
          }
          $cfmLog ({%APL010 cur=$cur n=$n%})
        } else={
          :local pre ({})
          :if ($cur ~ "\\.post\\.rsc\$") do={
            :foreach m,ks in=$cfmSeen do={ :foreach k,x in=$ks do={ :set ($pre->($m . "|" . $k)) 1 } }
          }
          /import file-name=($d . "/" . $cur) verbose=no
          :if ($cur = "lib/lib.rsc") do={ :global cfmBegin; $cfmBegin }
          :if ($cur ~ "\\.post\\.rsc\$") do={
            # keys that only this file has seen = its objects
            :local keys ({})
            :foreach m,ks in=$cfmSeen do={
              :foreach k,x in=$ks do={
                :if ([:typeof ($pre->($m . "|" . $k))] = "nothing") do={
                  :if ([:typeof ($keys->$m)] = "nothing") do={ :set ($keys->$m) ({}) }
                  :set ($keys->$m->$k) 1
                }
              }
            }
            # only for the dry run: a write error must not roll back the apply
            :onerror e3 in={ $cfmWrite $pf [:serialize to=json ({"file"=$cur;"keys"=$keys})] } do={ $cfmLog ({%APL011 e3=$e3%}) }
          }
        }
      }
    }
    :set cur "prune"
    :global cfmPrune; $cfmPrune
  } do={ :set err ($cur . ": " . $e) }
  :set cfmApplyBusy false
  :return $err
}

/system/script/run cfm-conf
:local dir "cfm"
# Devices with little flash (hEX, hAP ac lite …) keep the root in RAM, only flash/ survives a reboot. RouterOS reports
# flash/ as "directory" or "disk" (hEX 7.25.2); by name instead of /file/find (DG4.1)
:onerror e in={ :if ([$cfmFGet "flash" p="type"] ~ "^(directory|disk)\$") do={ :set dir "flash/cfm" } } do={}
:set cfmDir $dir
# /system/backup/save and /export do not create a directory ("invalid file name", 7.25.3) - a freshly adopted device
# with flash/ does not have flash/cfm yet
:local dex false
:onerror e in={ :set dex ([:len [/file/get $dir name]] > 0) } do={}
:if (!$dex) do={ :onerror e in={ /file/add type=directory name=$dir } do={} }
# Every run writes short-lived data anew (manifests, dry run pl/, outputs out/), so it belongs into RAM (DG4.7,
# DG4.7.1): on devices with flash/ into the root (RAM there), otherwise onto the RAM disk cfm-ram. The storage only
# keeps what has to survive a reboot: state.json, post.json, switch states, TLS keys, pre.backup. Downloads (dl/) only
# change with a release: in RAM next to flash/ (16 MB are tight), otherwise in the flash
:local tmp "cfm"
:set cfmDl "cfm/dl"
:if ($dir = "cfm") do={
  :local rd [$cfmRamD]
  :if ([:len $rd] > 0) do={
    :set tmp $rd
    # Transition from 0.9.2, once: short-lived data was in cfm/ there. An open CSR moves along; only known names
    :local old false
    :onerror e in={ :set old ([:len [/file/get "cfm/mf.mf" name]] > 0) } do={}
    :if ($old) do={
      :onerror e in={ $cfmWrite ($tmp . "/out/tls.csr") [/file/get "cfm/out/tls.csr" contents] } do={}
      :local fl [/file/find where type!="directory" and name~"^cfm/(pl/.*|out/(status\\.json|export\\.rsc|plan\\.txt|audit\\.txt|tls\\.csr)|(mf|mf2|plan)\\.mf)\$"]
      :foreach f in=$fl do={ :onerror e in={ /file/remove $f } do={} }
      # empty directories: every pass removes the lowest level
      :for i from=1 to=4 do={ :foreach f in=[/file/find where type="directory" and name~"^cfm/(pl|out)(/.*)?\$"] do={ :onerror e in={ /file/remove $f } do={} } }
      :log info ({%APL077 dir="cfm" n=[:len $fl] tmp=$tmp%})
    }
  }
} else={
  # if this device once had the RAM disk, the manager would keep reading the old status there
  :onerror e in={ /file/remove "cfm-ram/out/status.json" } do={}
}
:set cfmTmp $tmp
:local now ([:tonsec [:timestamp]] / 1000000000)

# Only one run at a time, checked through the job list: applies no matter which session (scheduler, push over SSH) the
# run came from. A skipped run, e.g. a push during an apply, is made up for after 30 s; a forced one stays forced. The
# watchdog also runs next to an apply but then pauses once (cfmWdSkip, DG2.3.1): an apply that hangs is rolled back
# after twice the interval at most.
:global cfmWdSkip
:local wdWait false
:if ($arg = "wd") do={
  :if ([:len [/system/script/job/find where script="cfm-agent"]] > 1 and $cfmWdSkip != true) do={ :set wdWait true }
  :set cfmWdSkip $wdWait
}
:if ($wdWait or ([:len [/system/script/job/find where script="cfm-agent"]] > 1 and $arg != "wd")) do={
  :if ($wdWait) do={ :log warning {%APL074%} } else={
    :log info {%APL012%}
    :put {%APL013%}
    :if ([:len [/system/scheduler/find where name="cfm-agent-retry"]] = 0) do={
      :local ev "/system/scheduler/remove [find where name=cfm-agent-retry]; /system script run cfm-agent"
      :if ($arg = "force") do={ :set ev (":global cfmArg \"force\"; " . $ev) }
      /system/scheduler/add name=cfm-agent-retry interval=30s comment="cfm-sys:retry" on-event=$ev
    }
  }
} else={
:onerror err in={
  :global cfmFetch; :global cfmWrite; :global cfmReport; :global cfmMfRead; :global cfmGetFiles
  :global cfmImportAll; :global cfmDry
  # never apply in the dry run state of an aborted dry run
  :set cfmDry false

  # --- Identity & keys ---
  :local serial ""
  :onerror e in={ :set serial [/system routerboard get serial-number] } do={}
  :if ([:len $serial] = 0) do={ :onerror e in={ :set serial [/system/license/get system-id] } do={} }
  :if ([:len $serial] = 0) do={ :onerror e in={ :set serial [/system/license/get software-id] } do={} }
  # File name of the manifest: "/" (system ID of a CHR) replaced by "_" as on the manager (TODO 42)
  :local sfn ""
  :for i from=0 to=([:len $serial] - 1) do={ :local c [:pick $serial $i]; :if ($c = "/") do={ :set c "_" }; :set sfn ($sfn . $c) }
  :local mfr ("live/m/" . $sfn . ".mf")
  :local mfl ($tmp . "/mf.mf")
  :local key ""
  :local sv ""
  :onerror e in={
    :local kid [/ppp/secret/find where name="cfm:key"]
    :set key [/ppp/secret/get $kid password]
    :set sv [/ppp/secret/get $kid comment]
  } do={ :error {%APL014%} }
  :local st ({})
  # must: without the state the run would know nothing about "bad" (DG4.4.1)
  :onerror e in={ :set st [:deserialize from=json [$cfmFGet ($dir . "/state.json") must=yes]] } do={}
  # State when read: only write state.json at the end if something has changed (flash, TODO 129)
  :local sj0 [:serialize to=json $st]

  :if ([:typeof $arg] = "array") do={
    # --- Audit mode (triggered by the manager with $cfmAudit) ---
    :if (($arg->"mode") = "audit") do={
      /import file-name=($cfmDl . "/lib/lib.rsc") verbose=no
      :global cfmAuditDev
      :local rep [$cfmAuditDev op=($arg->"op") sel=($arg->"sel")]
      $cfmWrite ($tmp . "/out/audit.txt") $rep
      :put $rep
      :error "cfm-done"
    }
    # --- Dry run (triggered by the manager with $cfmPlan): apply nothing, only report ---
    :if (($arg->"mode") = "plan") do={
      :local pmgr [$cfmFetch r=("plan/m/" . $sfn . ".mf") l=($tmp . "/plan.mf") prefer=($st->"mgr")]
      :if ($pmgr = "") do={ :error {%APL015%} }
      :local pm [$cfmMfRead ($tmp . "/plan.mf") key=$key]
      :local pd ($tmp . "/pl")
      $cfmGetFiles mf=$pm d=$pd mgr=$pmgr
      :local dl0 $cfmDl
      :set cfmDl $pd
      :set cfmMf $pm
      :global cfmPlanOut; :set cfmPlanOut ""
      # show=yes ($cfmShow objects=yes, DU1.2): all target objects instead of only the changes
      :global cfmShowAll; :global cfmShowOut; :set cfmShowOut ""
      :set cfmShowAll (($arg->"show") = "yes")
      :set cfmDry true
      :local perr [$cfmImportAll mf=$pm d=$pd skip="post"]
      :set cfmDry false
      :set cfmShowAll false
      :set cfmDl $dl0
      :global cfmStat
      # /file/set writes 61,439 bytes at most, /file/get reads larger files as "" (CHR 7.25.1, TODO 6): cut a long plan
      # at a line end; the total below still counts everything. :find with a start only searches after it.
      :local body $cfmPlanOut
      :local lim 56000
      :if ([:len $body] > $lim) do={
        :local p 0
        :local q [:find $body "\n"]
        :while ([:typeof $q] = "num" and $q < $lim) do={ :set p ($q + 1); :set q [:find $body "\n" $q] }
        :local n 0
        :while ([:typeof $q] = "num") do={ :set n ($n + 1); :set q [:find $body "\n" $q] }
        :set body ({%APL016 p=[:pick $body 0 $p] n=$n p2=([:len $body] - $p)%})
      }
      :local rep ("# id=" . [:tostr ($arg->"id")] . "\n" . $body . "# Plan " . ($pm->"name") . {%APL017%} . [:tostr $cfmStat] . "\n")
      :if (($arg->"show") = "yes") do={
        # /file/get only reads ~60 KB: shorten long lists (managers with many scripts)
        :if ([:len $cfmShowOut] > 50000) do={ :set cfmShowOut ([:pick $cfmShowOut 0 50000] . {%APL068%}) }
        :set rep ("# id=" . [:tostr ($arg->"id")] . "\n" . {%APL072%} . " " . ($pm->"name") . {%APL018%} . $cfmShowOut)
      }
      :if ([:len $perr] > 0) do={ :set rep ($rep . {%APL019%} . [:pick $perr 0 2000] . "\n") }
      $cfmWrite ($tmp . "/out/plan.txt") $rep
      :put $rep
      :error "cfm-done"
    }
  }

  # --- Fetch the manifest ---
  :local mgr [$cfmFetch r=$mfr l=$mfl prefer=($st->"mgr")]
  :if ($mgr = "") do={
    # Started by hand from an admin session (TODO 35): /tool/fetch uses the private key of the calling user, which only
    # cfm has - retrying does not help then
    :local ow ""
    :onerror e in={
      :foreach j in=[/system/script/job/find where script="cfm-agent"] do={
        :local o [:tostr [/system/script/job/get $j owner]]
        :if ([:len $o] > 0 and $o != "cfm") do={ :set ow $o }
      }
    } do={}
    :if ([:len $ow] > 0) do={
      # :put for the terminal from which the agent was started; the error itself goes to the log
      :local m ({%APL020 ow=$ow name=[/system/identity/get name]%})
      :put $m
      :error $m
    }
  }
  # RouterOS peculiarity (7.24, in the CHR lab): after a reboot – especially after /system backup load (rollback) – the
  # bridge may only accept tagged frames of its ports again once the ports restart. If the boot run finds no manager,
  # switch the Ethernet ports of the bridge off and on once and try again.
  :if ($mgr = "" and $arg = "boot") do={
    :log warning {%APL021%}
    :local bp ({})
    :foreach p in=[/interface/bridge/port/find where !disabled] do={
      :local ifn [/interface/bridge/port/get $p interface]
      :if ([:len [/interface/ethernet/find where name=$ifn and !disabled]] > 0) do={ :set ($bp->[:len $bp]) $ifn }
    }
    :foreach ifn in=$bp do={ /interface/ethernet/disable [find where name=$ifn] }
    :delay 2s
    :foreach ifn in=$bp do={ /interface/ethernet/enable [find where name=$ifn] }
    :delay 15s
    :set mgr [$cfmFetch r=$mfr l=$mfl prefer=($st->"mgr")]
    :if ($mgr != "") do={ :log warning {%APL022%} }
  }
  # Retries with a pause of 8/16/32/64 s (TODO 44, mirroring by the backup), for the watchdog run as well
  :local w 8s
  :while ($mgr = "" and $w <= 64s) do={
    :log info ({%APL023 w=[:tostr $w]%})
    :delay $w
    :set w ($w * 2)
    :set mgr [$cfmFetch r=$mfr l=$mfl prefer=($st->"mgr")]
  }

  # --- Watchdog run: confirm the apply or roll back ---
  :if ($arg = "wd") do={
    /system/scheduler/remove [find where name="cfm-watchdog"]
    :if ([:len [:tostr ($st->"pending")]] > 0) do={
      :if ($mgr != "") do={
        :log info ({%APL024 pending=($st->"pending")%})
        :set ($st->"pending")
        $cfmWrite ($dir . "/state.json") [:serialize to=json $st]
      } else={
        :log error ({%APL025 pending=($st->"pending")%})
        :set ($st->"bad") ($st->"pending")
        :set ($st->"pending")
        :set ($st->"res") "rollback-watchdog"
        $cfmWrite ($dir . "/state.json") [:serialize to=json $st]
        :delay 2s
        /system/backup/load name=($dir . "/pre.backup") password=$key
      }
    }
    :error "cfm-done"
  }
  :if ($mgr = "") do={ :error {%APL026%} }
  :set ($st->"mgr") $mgr

  # --- Check the manifest ---
  :local mf [$cfmMfRead $mfl key=$key]
  :set cfmMf $mf
  :local v ($mf->"v")
  # Hash without RouterOS order and TLS certificate (DS3.6): a new or finished order or a new certificate do not trigger
  # an apply
  :local m2 ({})
  :foreach k,x in=$mf do={ :if ($k != "ros" and $k != "tls") do={ :set ($m2->$k) $x } }
  :local mfh [:convert [:serialize to=json $m2] transform=md5 to=hex]
  :set ($st->"name") ($mf->"name")
  :set ($st->"ring") ($mf->"ring")
  :set ($st->"role") ($mf->"role")

  :local need (($st->"mfh") != $mfh)
  # rea: only the regular reapply is due, the manifest is unchanged
  :local rea false
  :if (!$need and ($now - [:tonum ($st->"t")]) > [:tonum ($mf->"reapply")]) do={ :set need true; :set rea ($arg != "force") }
  :if ($arg = "force") do={ :set need true }
  :if ($need and ($st->"bad") = $v and $arg != "force") do={
    :set need false
    :log warning ({%APL027 v=$v name=($mf->"name")%})
  }
  # dl/ is in RAM (TODO 129): after a reboot the files of the applied version are missing - but the TLS part below and
  # an audit read them in every run. Only reload them for the applied version (not for a skipped one)
  :if (!$need and [:tostr ($st->"v")] = [:tostr $v] and [:len [/file/find where name=($cfmDl . "/lib/lib.rsc")]] = 0) do={
    :onerror e in={ $cfmGetFiles mf=$mf d=$cfmDl mgr=$mgr; :log info ({%APL079 v=$v%}) } do={ :log warning ({%APL080 e=$e%}) }
  }

  # Reapply due (DG2.3.2): check it in a dry run first. If nothing differs, it is done - without backup, watchdog and
  # writes. With a post.rsc always apply for real: the dry run does not know its commands
  :if ($need and $rea) do={
    :foreach fe in=($mf->"files") do={ :if (($fe->0) ~ "\\.post\\.rsc\$") do={ :set rea false } }
    :if ($rea) do={
      $cfmGetFiles mf=$mf d=$cfmDl mgr=$mgr
      :global cfmPlanOut; :set cfmPlanOut ""
      :set cfmDry true
      :local de [$cfmImportAll mf=$mf d=$cfmDl skip="post"]
      :set cfmDry false
      :if ([:len $de] = 0 and [:len $cfmPlanOut] = 0) do={
        :set need false
        :set ($st->"t") $now
        :log info ({%APL081 v=$v%})
      }
      :set cfmPlanOut ""
    }
  }

  # Space for the backup on flash/ (TODO 129): half a pre.backup filled a 16 MB flash, config changes and the rollback
  # failed. The old backup counts as free (it gets replaced); if it is missing, 1 MB. Reserve 256 KB. Too little: no
  # apply, not marked as "bad" - after cleaning up, the next run works normally
  :if ($need and $dir ~ "^flash/") do={
    :local bk ($dir . "/pre.backup")
    :local old 0
    :onerror e in={ :set old [:tonum [$cfmFGet $bk p="size"]] } do={}
    :local req 1048576
    :if ($old > 0) do={ :set req $old }
    :set req ($req + 262144)
    :local free ([:tonum [/system/resource/get free-hdd-space]] + $old)
    :if ($free < $req) do={
      :set need false
      :local m ({%APL078 v=$v free=($free / 1024) req=($req / 1024)%})
      :if ([:tostr ($st->"res")] != $m) do={ :log error $m }
      :set ($st->"res") $m
    } else={ :onerror e in={ /file/remove $bk } do={} }
  }

  :local applied false
  :if ($need) do={
    :log info ({%APL028 v=$v role=($mf->"role")%})
    # Measurement for $cfmPerf (compactness on small devices, plan for 1.0): duration of download+backup and import in
    # ms
    :local pt0 [:tonsec [:timestamp]]
    $cfmGetFiles mf=$mf d=$cfmDl mgr=$mgr
    # Backup + watchdog
    /system/backup/save name=($dir . "/pre") password=$key encryption=aes-sha256
    :set ($st->"pending") $v
    $cfmWrite ($dir . "/state.json") [:serialize to=json $st]
    /system/scheduler/remove [find where name="cfm-watchdog"]
    /system/scheduler/add name="cfm-watchdog" interval=($mf->"watchdog") comment="cfm-sys:watchdog" on-event=":global cfmArg \"wd\"; /system script run cfm-agent"
    # Apply
    :local pt1 [:tonsec [:timestamp]]
    :local aerr [$cfmImportAll mf=$mf d=$cfmDl]
    :local pt2 [:tonsec [:timestamp]]
    :if ([:len $aerr] > 0) do={
      :log error ({%APL029 v=$v aerr=$aerr%})
      :set ($st->"bad") $v
      :set ($st->"pending")
      :set ($st->"res") ("failed " . $aerr)
      $cfmWrite ($dir . "/state.json") [:serialize to=json $st]
      $cfmReport st=$st serial=$serial target=$v sv=$sv now=$now exp=false
      /system/scheduler/remove [find where name="cfm-watchdog"]
      :delay 2s
      /system/backup/load name=($dir . "/pre.backup") password=$key
      :error "cfm-done"
    }
    :global cfmStat
    :set ($st->"v") $v
    :set ($st->"mfh") $mfh
    :set ($st->"t") $now
    :set ($st->"res") "ok"
    # A forced version that failed before is now applied - otherwise the daily reapply would skip it as broken, and
    # $cfmStatus and the notification apply:<device> would stay at "bad"
    :if ([:tostr ($st->"bad")] = [:tostr $v]) do={ :set ($st->"bad") }
    :set ($st->"stats") $cfmStat
    # perf: dl/imp = ms, mf/mt = free/total RAM after the import (bytes), fb = bytes of the loaded cfm files
    :local fb 0
    :onerror e in={ :foreach f in=[/file/find where name~("^" . $cfmDl . "/") and type!="directory"] do={ :set fb ($fb + [:tonum [/file/get $f size]]) } } do={}
    :set ($st->"perf") ({"dl"=(($pt1 - $pt0) / 1000000);"imp"=(($pt2 - $pt1) / 1000000);"mf"=[/system/resource/get free-memory];"mt"=[/system/resource/get total-memory];"fb"=$fb})
    # effective adminUser value (including the exception in the host file), the secret push goes by it
    :global cfmAU
    :set ($st->"au") [:tostr $cfmAU]
    # isolated VLANs of the role ap (DP3.1), for adding interfaces to cfm-iso between two applies (below)
    :global cfmIsoV
    :set ($st->"iso")
    :if ([:typeof $cfmIsoV] = "array" and [:len $cfmIsoV] > 0) do={ :set ($st->"iso") $cfmIsoV }
    :set cfmIsoV
    :set applied true
    # Confirm directly that the manager is reachable (otherwise the watchdog decides)
    :if ([$cfmFetch r=$mfr l=($tmp . "/mf2.mf") prefer=$mgr] != "") do={
      :set ($st->"pending")
      /system/scheduler/remove [find where name="cfm-watchdog"]
    }
    :log info ({%APL070 v=$v st=[:tostr $cfmStat]%})
  }

  # --- RouterOS order ($cfmUpgrade on the manager) ---
  :local boot ""
  :local ro ($mf->"ros")
  :local cur [/system/resource/get version]
  :set cur [:pick $cur 0 [:find ($cur . " ") " "]]
  :local upn [/system/scheduler/find where name="cfm-upgrade"]
  # Values carry a prefix (v…, @…, i…): otherwise :deserialize turns "7.24.1" into an IP address (7.24.0.1) and
  # "2026-10-01 02:00" into a time value
  :local tv ""
  :if ([:typeof $ro] = "array") do={ :set tv [:pick [:tostr ($ro->"rv")] 1 99] }
  :local clean false
  :if ([:len $tv] > 0 and $tv != $cur) do={
    :local tag ("cfm-sys:upgrade " . $tv . " " . [:tostr ($ro->"id")])
    :local planned false
    :if ([:len $upn] > 0) do={ :if ([/system/scheduler/get $upn comment] = $tag) do={ :set planned true } }
    :if (!$planned) do={
      :if (($st->"upa") = $tag) do={
        # Order already carried out (reboot, or window missed), but the device is not on the target version: do not
        # repeat it forever, the admin places a new order if needed
        :if (!([:tostr ($st->"upg")] ~ "^cfm-APL0(33|37|57|58)")) do={
          :log error ({%APL031 tv=$tv%})
          :set ($st->"upg") ({%APL057 tv=$tv%})
        }
        :set clean true
      } else={
       :local act ""
       :local fl ({})
       :local via [:tostr ($ro->"via")]
       :if ([:len $via] > 0) do={
        # built-in update (TODO 38, DV1.5): the device downloads by itself - from the internet or from a mirror
        # (temporary DNS entry + mode=http, reverted after the update). Also copes with little flash (then loads into
        # RAM) but only installs the version on offer.
        :set ($st->"upa") $tag
        :set ($st->"upf") ({})
        :if ($via = "mirror") do={
          /ip/dns/static/remove [find where comment="cfm-sys:upgrade-mirror"]
          /ip/dns/static/add name="upgrade.mikrotik.com" address=[:pick [:tostr ($ro->"mirror")] 1 99] comment="cfm-sys:upgrade-mirror"
          /ip/dns/cache/flush
          /system/package/update/set mode=http
          # not "yes": :deserialize turns that into a bool in the next run
          :set ($st->"upm") "spiegel"
        }
        # Channel of the target version: RCs are in testing, betas in development (2026-10-20: NEWESTa7.testing 7.25rc2,
        # NEWESTa7.development 7.26beta3) - with testing the internet only offered the RC for a beta
        :local ch "stable"
        :if ($tv ~ "rc") do={ :set ch "testing" }
        :if ($tv ~ "(alpha|beta)") do={ :set ch "development" }
        /system/package/update/set channel=$ch
        :onerror e in={ /system/package/update/check-for-updates once } do={}
        :local w 0
        :while ($w < 30 and [:tostr [/system/package/update/get status]] ~ "finding|calculating") do={ :delay 1s; :set w ($w + 1) }
        :local lv [:tostr [/system/package/update/get latest-version]]
        :if ($lv = $tv) do={ :set act "/system/package/update/install" } else={
          :set ($st->"upg") ({%APL058 via=$via lv=$lv tv=$tv st=[:tostr [/system/package/update/get status]]%})
          :log error ({%APL032 tv=$tv via=$via lv=$lv%})
        }
       } else={
        # Check the space beforehand (TODO 38): a full flash also makes config and log fail. The manager already checks
        # the reported value when placing the order; 1 MB reserve as there. No new attempt - place a new order after
        # cleaning up.
        :local req 1048576
        :foreach pf in=($ro->"files") do={ :set req ($req + [:tonum ($pf->1)]) }
        :local free [/system/resource/get free-hdd-space]
        :if (!($dir ~ "^flash/") and $free < $req) do={
         :set ($st->"upa") $tag
         :set ($st->"upf") ({})
         :set ($st->"upg") ({%APL033 free=($free / 1024) req=($req / 1024)%})
         :log error ({%APL034 tv=$tv free=($free / 1024) req=($req / 1024)%})
        } else={
         # Load packages into the root: RouterOS installs them from there at the next boot
         :foreach pf in=($ro->"files") do={
           :local fn ($pf->0)
           :if ([$cfmFetch r=(($ro->"path") . "/" . $fn) l=$fn prefer=$mgr abs="yes"] = "") do={ :error ({%APL035 fn=$fn%}) }
           :delay 1s
           :if ([/file/get [find where name=$fn] size] != [:tonum ($pf->1)]) do={ :error ({%APL036 fn=$fn%}) }
           :set ($fl->[:len $fl]) $fn
         }
         :set ($st->"upf") $fl
         :set ($st->"upa") $tag
         :set act "/system/reboot"
         :if (($ro->"how") = "downgrade") do={ :set act "/system/package/downgrade" }
        }
       }
       :if ([:len $act] > 0) do={
        :if ([:len $upn] > 0) do={ /system/scheduler/remove $upn }
        :local at [:tostr ($ro->"at")]
        :if ([:pick $at 0 1] = "@") do={ :set at [:pick $at 1 99] } else={ :set at "" }
        :if ([:len $at] > 0) do={
          # Compare times as a number YYYYMMDDHHMM (strings do not know < / >)
          :local nw ([/system/clock/get date] . " " . [:pick [/system/clock/get time] 0 5])
          :local an [:tonum ([:pick $at 0 4] . [:pick $at 5 7] . [:pick $at 8 10] . [:pick $at 11 13] . [:pick $at 14 16])]
          :local nn [:tonum ([:pick $nw 0 4] . [:pick $nw 5 7] . [:pick $nw 8 10] . [:pick $nw 11 13] . [:pick $nw 14 16])]
          :if ($an <= $nn) do={
            # Window already over (device was offline or the download took too long): do not reboot outside the window,
            # discard the packages
            :foreach fn in=$fl do={ :onerror e in={ /file/remove [find where name=$fn] } do={} }
            :set ($st->"upg") ({%APL037 at=$at%})
            :log warning ({%APL038 tv=$tv at=$at%})
          } else={
            /system/scheduler/add name=cfm-upgrade start-date=[:pick $at 0 10] start-time=([:pick $at 11 16] . ":00") interval=0 comment=$tag on-event=("/system/scheduler/remove [find where name=cfm-upgrade]; " . $act)
            :set ($st->"upg") ({%APL059 tv=$tv at=$at%})
            :log warning ({%APL039 tv=$tv at=$at%})
          }
        } else={
          :set ($st->"upg") ({%APL040 tv=$tv%})
          :set boot $act
        }
       }
      }
    }
  } else={
    # no open order (any more): discard the planned reboot
    :if ([:len $upn] > 0) do={ /system/scheduler/remove $upn; :log info {%APL041%} }
    :set ($st->"upa"); :set ($st->"upg")
    :set clean true
  }
  # Order finished, failed or discarded: do not leave the loaded packages and the temporary mirror of the built-in
  # update (DV1.5) behind
  :if ($clean) do={
    :foreach fn in=($st->"upf") do={ :onerror e in={ /file/remove [find where name=$fn] } do={} }
    :set ($st->"upf")
    /ip/dns/static/remove [find where comment="cfm-sys:upgrade-mirror"]
    # only remember mode=https as done when a later run finds it: directly after the reboot into the new version it
    # stayed at http on a hEX (7.24.5) in spite of the set (hardware 2026-10-03)
    :if ([:tostr ($st->"upm")] = "spiegel") do={
      :if ([:tostr [/system/package/update/get mode]] = "https") do={ :set ($st->"upm") } else={ /system/package/update/set mode=https }
    }
  }

  # --- RouterBOARD firmware: after a RouterOS update "current-firmware" no longer matches "upgrade-firmware"; flashed
  # firmware only becomes active after ANOTHER reboot (RouterOS peculiarity). Only check this if no reboot is pending
  # already (above).
  :if ([:len $boot] = 0) do={
    :local rbCur ""; :local rbUpg ""
    # /system/routerboard is missing completely on devices without a RouterBOARD (CHR/x86) - written with fixed slashes
    # this would be a parse error that :onerror does not catch. So resolve it at runtime with :parse (as $cfmRun does
    # for all dynamic menus).
    :onerror e in={
      :local fc [:parse ":return [/system/routerboard/get current-firmware]"]
      :set rbCur [$fc]
      :local fu [:parse ":return [/system/routerboard/get upgrade-firmware]"]
      :set rbUpg [$fu]
    } do={}
    # auto-upgrade only flashes during the reboot directly after a RouterOS update (if that happened before the first
    # apply, a mere reboot went round in circles). So flash it ourselves, one reboot per firmware at most; "fw" with the
    # prefix "v" (:deserialize would turn "7.24.5" into an IP)
    :local fwv ("v" . $rbUpg)
    :if ([:len $rbUpg] > 0 and $rbUpg != $rbCur) do={
      :if ([:tostr ($st->"fw")] = $fwv) do={
        :if ([:tostr ($st->"fwe")] != $fwv) do={
          :log error ({%APL042 rbUpg=$rbUpg rbCur=$rbCur%})
          :set ($st->"fwe") $fwv
        }
      } else={
        :onerror e in={
          :local fx [:parse "/system/routerboard/upgrade"]
          $fx
          :delay 10s
        } do={ :log error ({%APL043 rbUpg=$rbUpg e=$e%}) }
        :set ($st->"fw") $fwv
        :log warning ({%APL044 rbUpg=$rbUpg rbCur=$rbCur%})
        :set boot "/system/reboot"
      }
    } else={ :set ($st->"fw"); :set ($st->"fwe") }
  }

  # --- Isolated VLANs (DP3.1) on an AP: the CAP creates its Wi-Fi interfaces anew with every connection, and the
  # CAPsMAN does not pass on interface-list. So add them to cfm-iso or clean up in every run (keys as in the role ap,
  # ilm:ISO:<interface>); cfm-fallback does it right after the connection (DW1.12)
  :if (("," . [:tostr ($mf->"role")] . ",") ~ ",ap," and [:typeof ($st->"iso")] = "array" and [:len [/interface/list/find where name="cfm-iso"]] > 0) do={
    :onerror e in={
      :foreach bp in=[/interface/bridge/port/find where dynamic] do={
        :local nm [:tostr [/interface/bridge/port/get $bp interface]]
        :local pv [:tostr [/interface/bridge/port/get $bp pvid]]
        :if ([:typeof (($st->"iso")->$pv)] != "nothing" and [:len [/interface/wifi/find where name=$nm]] > 0) do={
          :if ([:len [/interface/list/member/find where list="cfm-iso" and interface=$nm]] = 0) do={
            /interface/list/member/add list="cfm-iso" interface=$nm comment=("cfm:ilm:ISO:" . $nm)
            :log info ({%APL045 nm=$nm pv=$pv%})
          }
        }
      }
      :foreach mi in=[/interface/list/member/find where list="cfm-iso" and comment~"^cfm:ilm:ISO:" and !dynamic] do={
        :local inm [:tostr [/interface/list/member/get $mi interface]]
        :if ([:len [/interface/find where name=$inm]] = 0) do={
          # Name from the comment - the interface itself only shows *<number> now
          :local cm [:tostr [/interface/list/member/get $mi comment]]
          /interface/list/member/remove $mi
          :log info ({%APL046 cm=[:pick $cm 12 [:len $cm]]%})
        }
      }
    } do={ :log warning ({%APL047 e=$e%}) }
  }

  # --- TLS certificate (DS3.6): with every run, not only with the apply - code from lib/base.tls.rsc of the applied
  # version ---
  :if ([:typeof ($mf->"tls")] = "array" and [:len [:tostr (($mf->"tls")->"cn")]] > 0) do={
    :onerror e in={
      :local tf [:parse [$cfmFGet ($cfmDl . "/lib/base.tls.rsc") must=yes]]
      $tf
      :global cfmTls
      :set st [$cfmTls tls=($mf->"tls") st=$st key=$key mgr=$mgr]
    } do={ :log warning ({%APL048 e=$e%}) }
  } else={
    :if ([:typeof ($st->"tls")] != "nothing") do={ :set ($st->"tls"); :set ($st->"csr") }
  }

  # --- Report ---
  # Read the vault state again: a role can request a secret push during the apply (sv=0, e.g. new Wi-Fi profiles without
  # a passphrase, DW1.6) – this way the manager sees it with the next collect already
  :onerror e in={ :set sv [/ppp/secret/get [find where name="cfm:key"] comment] } do={}
  :local exp ($applied or ($now - [:tonum ($st->"et")]) > 86400)
  :if ($exp) do={ :set ($st->"et") $now }
  :if ([:serialize to=json $st] != $sj0) do={ $cfmWrite ($dir . "/state.json") [:serialize to=json $st] }
  $cfmReport st=$st serial=$serial target=$v sv=$sv now=$now exp=$exp
  :if ([:len $boot] > 0) do={
    :log warning ({%APL049 boot=$boot%})
    :delay 2s
    :execute $boot
  }
} do={ :if (!($err ~ "^cfm-done")) do={ :if ($err ~ "^cfm-[A-Z][A-Z][A-Z][0-9][0-9][0-9]") do={ :global cfmAsc; :local t $err; :onerror x in={ :set t [$cfmAsc $err] } do={}; :log error $t } else={ :log error ("cfm-APL000 " . $err) } } }
}
