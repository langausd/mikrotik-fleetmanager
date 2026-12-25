# ============================================================
# cfm lib/lib-wifi.rsc – Wi-Fi part of the reconciler library (device side, DG4.3)
# Only in the manifest of the roles ap, capsman and manager ($cfmManifests); the agent imports it right after
# lib/lib.rsc. Switches, routers and the backup manager do not load it. The building blocks ($cfmEnsure, $cfmBlock,
# $cfmSet …) and $cfmIsCapsman (also needed by base) are in lib/lib.rsc; its syntax traps apply here as well.
# ============================================================

:global cfmDfsSkip do={
  # dfs (DW3.10, highest CAC allowed) -> skip-dfs-channels of RouterOS (avoids whatever is above it); without a value
  # the RouterOS default (all DFS channels)
  :local v [:tostr $1]
  :if ($v = "no-cac") do={ :return "all" }
  :if ($v = "1min-cac") do={ :return "10min-cac" }
  :return "disabled"
}
# MLO per SSID (DW2.3.1): {"<SSID key>"=true|false} from "mlo" in the ssids entry ("enabled"/"disabled"), otherwise from
# the global "mlo" (default disabled): master on with master/all/auto, further SSIDs only with all/auto. Per
# provisioning rule RouterOS can only put the master SSID (multi-link-mode=master) or all of them (all) into the MLD -
# $cfmCheck verifies which combination is allowed; $cfmMloMode returns the value for a rule with these slave keys.
:global cfmMloOf do={
  :local g [:tostr ($w->"mlo")]
  :local mk [:tostr ($w->"master")]
  :local r ({})
  :foreach k,s in=($w->"ssids") do={
    :local v [:tostr ($s->"mlo")]
    :if ([:len $v] > 0) do={ :set ($r->$k) ($v = "enabled") } else={
      :if ($k = $mk) do={ :set ($r->$k) ($g = "master" or $g = "all" or $g = "auto") } else={ :set ($r->$k) ($g = "all" or $g = "auto") }
    }
  }
  :return $r
}
:global cfmMloMode do={
  :local mk [:tostr ($w->"master")]
  :if (($ml->$mk) != true) do={ :return "disabled" }
  :local en 0
  :foreach k in=$sk do={ :if (($ml->$k) = true) do={ :set en ($en + 1) } }
  :if ($en = 0) do={ :return "master" }
  # mixed: only the master SSID ($cfmCheck reports the error); all: auto if wanted globally
  :if ($en < [:len $sk]) do={ :return "master" }
  :if ([:tostr ($w->"mlo")] = "auto") do={ :return "auto" }
  :return "all"
}

# Wi-Fi profiles from wifi.rsc (DW1.5/DW1.6), shared by the CAPsMAN and the local fallback of the APs: steering, channel
# pools, per SSID security (passphrase only by secret push), datapath (bridge + VLAN) and configuration, PPSK entries,
# plus per band the master configuration with the channel.
#  without ap  CAPsMAN: cfm-m<band>, per pinned AP cfm-m<band>-<AP> -> list of provisioning rules
#  ap=<name>   local on the AP: cfm-l<band> with the pin of this AP or the pool -> {band=configuration}
:global cfmSsidState do={
  # Switchable SSID (DW4.1): state "on"/"off" from <cfm>/ssid-<key>.txt on the CAPsMAN (written by the scripts
  # cfm-ssid-<key>-on/-off), without a file the basic state from wifi.rsc ("switch")
  :global cfmDir; :global cfmWifi; :global cfmFGet
  :local st [:tostr ($cfmWifi->"ssids"->$1->"switch")]
  :local c ""
  :onerror e in={ :set c [$cfmFGet ($cfmDir . "/ssid-" . $1 . ".txt")] } do={}
  :if ([:pick $c 0 2] = "on") do={ :set st "on" }
  :if ([:pick $c 0 3] = "off") do={ :set st "off" }
  :return $st
}

:global cfmWifiRender do={
  :global cfmWifi; :global cfmEnsure; :global cfmBlock; :global cfmLog; :global cfmDry; :global cfmVlans
  :local w $cfmWifi
  :local d ($w->"defaults")
  :local mk ($w->"master")
  :local loc ([:len $ap] > 0)
  $cfmEnsure m="/interface/wifi/steering" k="wst" n=({"name"="cfm-steer"}) p=({"name"="cfm-steer";"rrm"=($d->"rrm");"wnm"=($d->"wnm")})
  # Steering per band (TODO 39, DW2.4): if a client stays below "threshold" (dBm) for longer than "after", the AP sends
  # it unsolicited BSS transition requests (802.11v, RouterOS >= 7.21) with the neighbor APs of the same SSID; "kick"
  # disconnects it if it still stays after that (empty = never disconnect). Own profile cfm-steer-<band>g, the
  # configurations of this band point to it.
  :local stn ({})
  :foreach b,c in=($w->"channels") do={
    :local st ($w->"steer"->$b)
    :set ($stn->$b) "cfm-steer"
    :if ([:typeof $st] = "array" and [:len [:tostr ($st->"threshold")]] > 0) do={
      :local sn ("cfm-steer-" . $b . "g")
      :local sp ({"name"=$sn;"rrm"=($d->"rrm");"wnm"=($d->"wnm");"transition-threshold"=[:tonum ($st->"threshold")];"transition-time"="unlimited"})
      :if ([:len [:tostr ($st->"after")]] > 0) do={ :set ($sp->"transition-threshold-time") ($st->"after") }
      :if ([:len [:tostr ($st->"kick")]] > 0) do={ :set ($sp->"transition-time") [:tostr ($st->"kick")] }
      :if ([:len [:tostr ($st->"count")]] > 0) do={ :set ($sp->"transition-request-count") [:tostr ($st->"count")] }
      :if ([:len [:tostr ($st->"period")]] > 0) do={ :set ($sp->"transition-request-period") ($st->"period") }
      $cfmEnsure m="/interface/wifi/steering" k=("wst:" . $b) n=({"name"=$sn}) p=$sp
      :set ($stn->$b) $sn
    }
  }
  # Minimum signal when logging in (TODO 39): the AP rejects weaker clients. One value for all bands; per band there is
  # the disconnect threshold (below).
  :local msg [:tostr ($w->"minSignal")]
  :if ([:len $msg] > 0) do={
    $cfmEnsure m="/interface/wifi/access-list" k="wacl:min" p=({"signal-range"=("-120.." . ([:tonum $msg] - 1));"action"="reject"})
  }
  # Disconnect threshold per band (TODO 61, DW2.5): "drop" in the steer entry. Unlike the kick of the steering it also
  # disconnects clients with FT (found 2026-10-22). Two rules per band, in this order: reject logins below "join"
  # (default = drop), otherwise accept and keep checking - if the client stays below "drop" for longer than "hold"
  # (default 0s), the AP disconnects it. join above drop = distance, otherwise a client at the edge oscillates
  # (disconnected, logged in again seconds later). The rules point to the list cfm-wifi-<band>g, not to interfaces: a
  # reference to an interface points nowhere after provisioning again, whereas RouterOS adds the interfaces to the list
  # itself through the datapath per band (below). Isolated VLANs (DP3.1) already have the list cfm-iso and stay
  # excluded.
  :local cut ({})
  :local acl ({})
  :foreach b,c in=($w->"channels") do={
    :local st ($w->"steer"->$b)
    :if ([:typeof $st] = "array" and [:len [:tostr ($st->"drop")]] > 0) do={
      :local dr [:tonum ($st->"drop")]
      :local jn $dr
      :if ([:len [:tostr ($st->"join")]] > 0) do={ :set jn [:tonum ($st->"join")] }
      :local ln ("cfm-wifi-" . $b . "g")
      :set ($cut->$b) $ln
      $cfmEnsure m="/interface/list" k=("il:wifi-" . $b) n=({"name"=$ln}) p=({"name"=$ln})
      :set ($acl->[:len $acl]) ({"interface"=$ln;"signal-range"=("-120.." . ($jn - 1));"action"="reject"})
      :local ra ({"interface"=$ln;"signal-range"=($dr . "..0");"action"="accept"})
      :if ([:len [:tostr ($st->"hold")]] > 0) do={ :set ($ra->"allow-signal-out-of-range") ($st->"hold") }
      :set ($acl->[:len $acl]) $ra
    }
  }
  # Client VLAN per MAC (TODO 65a, DW2.6): a lease with "wifi"="yes" in leases.rsc sends this device into the VLAN of
  # the lease on every SSID (e.g. a company laptop on the main SSID into the guest VLAN). The entries are at the front
  # of the block wcut, before its rules and wacl:min (the access list takes the first matching entry; within the same
  # block the order also holds if wcut is only created later). They copy the limits per MAC and end with "accept with
  # VLAN": if the device fell through because of a weak signal, the general rules without vlan-id would apply - and it
  # would end up in the VLAN of the SSID after all.
  :global cfmLeases
  :local mac ({})
  :if ([:typeof $cfmLeases] = "array") do={
    :foreach vid,ls in=$cfmLeases do={
      :foreach n,l in=$ls do={
        :if ([:tostr ($l->"wifi")] = "yes" and [:len [:tostr ($l->"mac")]] = 17) do={
          :local ma [:tostr ($l->"mac")]
          :foreach b,ln in=$cut do={
            :local st ($w->"steer"->$b)
            :local dr [:tonum ($st->"drop")]
            :local jn $dr
            :if ([:len [:tostr ($st->"join")]] > 0) do={ :set jn [:tonum ($st->"join")] }
            :set ($mac->[:len $mac]) ({"mac-address"=$ma;"interface"=$ln;"signal-range"=("-120.." . ($jn - 1));"action"="reject"})
            :local ra ({"mac-address"=$ma;"interface"=$ln;"signal-range"=($dr . "..0");"action"="accept";"vlan-id"=[:tonum $vid]})
            :if ([:len [:tostr ($st->"hold")]] > 0) do={ :set ($ra->"allow-signal-out-of-range") ($st->"hold") }
            :set ($mac->[:len $mac]) $ra
          }
          :if ([:len $msg] > 0) do={ :set ($mac->[:len $mac]) ({"mac-address"=$ma;"signal-range"=("-120.." . ([:tonum $msg] - 1));"action"="reject"}) }
          :set ($mac->[:len $mac]) ({"mac-address"=$ma;"action"="accept";"vlan-id"=[:tonum $vid]})
        }
      }
    }
  }
  :foreach r in=$acl do={ :set ($mac->[:len $mac]) $r }
  $cfmBlock m="/interface/wifi/access-list" k="wcut" l=$mac
  # Channel pools: RouterOS chooses by itself and checks again at night (reselect, DW2.2), optionally avoid DFS channels
  :foreach b,c in=($w->"channels") do={
    :local cp ({"name"=("cfm-" . $b . "g");"band"=($c->"band");"frequency"=($c->"freq");"width"=($c->"width")})
    # give it as HH:MM:SS: RouterOS reads "03:00" as 3 minutes, and the comparison would fail every time
    :local rs [:tostr ($w->"reselect")]
    :if ([:len $rs] = 5) do={ :set rs ($rs . ":00") }
    :if ([:len $rs] > 0) do={ :set ($cp->"reselect-time") $rs }
    # dfs (DW3.10) = highest CAC allowed -> skip-dfs-channels (avoids whatever is above it)
    :global cfmDfsSkip
    :if ($b = "5") do={ :set ($cp->"skip-dfs-channels") [$cfmDfsSkip ($c->"dfs")] }
    $cfmEnsure m="/interface/wifi/channel" k=("wch:" . $b) n=({"name"=("cfm-" . $b . "g")}) p=$cp
  }
  # Security per band (e.g. 6 GHz: only WPA3 with PMF required): a channel entry with sec/ft/ftOverDs/pmf overrides the
  # values of the SSIDs on this band -> own profile cfm-<SSID>-<band>g (same passphrase by secret push), for slave SSIDs
  # also a configuration of the same name
  :local bov ({})
  :foreach b,c in=($w->"channels") do={
    :foreach f in={"sec";"ft";"ftOverDs";"pmf"} do={ :if ([:len [:tostr ($c->$f)]] > 0) do={ :set ($bov->$b) 1 } }
  }
  # own configuration per band for further SSIDs: with their own security (bov), their own steering or a disconnect
  # threshold (own datapath)
  :local bcf ({})
  :foreach b,c in=($w->"channels") do={ :if ([:typeof ($bov->$b)] != "nothing" or ($stn->$b) != "cfm-steer" or [:typeof ($cut->$b)] != "nothing") do={ :set ($bcf->$b) 1 } }
  # datapath per band of the master SSID (disconnect threshold), otherwise cfm-<master>
  :local mdp ({})
  :foreach b,c in=($w->"channels") do={ :set ($mdp->$b) ("cfm-" . $mk) }
  :foreach k,s in=($w->"ssids") do={
    :local o ({})
    :foreach f in={"sec";"ft";"ftOverDs";"pmf";"isolation"} do={
      :set ($o->$f) ($d->$f)
      :if ([:len [:tostr ($s->$f)]] > 0) do={ :set ($o->$f) ($s->$f) }
    }
    :local nm ("cfm-" . $k)
    :local sp ({"name"=$nm;"authentication-types"=($o->"sec");"ft"=($o->"ft");"ft-over-ds"=($o->"ftOverDs");"management-protection"=($o->"pmf")})
    # PPSK (DW2.2): multi-passphrase group = name of the profile; if PPSK is dropped, it is detached
    :local pp ([:typeof ($w->"ppsk"->$k)] = "array")
    :if ($pp) do={ :set ($sp->"multi-passphrase-group") $nm }
    $cfmEnsure m="/interface/wifi/security" k=("wsec:" . $k) n=({"name"=$nm}) p=$sp
    :if (!$pp and $cfmDry != true) do={
      :onerror e in={
        :if ([:len [:tostr [/interface/wifi/security/get [find where name=$nm] multi-passphrase-group]]] > 0) do={
          /interface/wifi/security/unset [find where name=$nm] multi-passphrase-group
          $cfmLog ({%WIF010 nm=$nm%})
        }
      } do={}
    }
    # Of these, the CAPsMAN passes vlan-id and client-isolation on to the CAPs; "bridge" only applies to its own radios,
    # the CAPs attach their radios to the bridge themselves (role ap, DW1.3)
    :local dpp ({"name"=$nm;"bridge"="bridge";"vlan-id"=($s->"vlan");"client-isolation"=($o->"isolation")})
    # Isolated VLAN (DP3.1): client isolation on, interfaces into the list cfm-iso (the bridge of the AP filters there).
    # The CAPsMAN does not pass interface-list on to the CAPs (hardware 2026-11-04): there the role ap and the agent
    # enter the interfaces themselves (DP3.1.1), local datapaths (fallback) have the list anyway
    :local isoS ([:tostr ($cfmVlans->[:tostr ($s->"vlan")]->"isolate")] = "yes")
    :if ($isoS) do={ :set ($dpp->"client-isolation") "yes"; :set ($dpp->"interface-list") "cfm-iso" }
    $cfmEnsure m="/interface/wifi/datapath" k=("wdp:" . $k) n=({"name"=$nm}) p=$dpp
    :if (!$isoS and $cfmDry != true) do={
      :onerror e in={
        :local il [:tostr [/interface/wifi/datapath/get [find where name=$nm] interface-list]]
        :if ([:len $il] > 0 and $il != "none") do={ /interface/wifi/datapath/unset [find where name=$nm] interface-list; $cfmLog ({%WIF011 nm=$nm%}) }
      } do={}
    }
    # datapath per band with a disconnect threshold: as above, plus the list of the band (not for isolated VLANs)
    :local dpb ({})
    :foreach b,ln in=$cut do={
      :if (!$isoS and ($k = $mk or (("," . ($s->"bands") . ",") ~ ("," . $b . ",")))) do={
        :local dn ($nm . "-" . $b . "g")
        :local bdp $dpp
        :set ($bdp->"name") $dn
        :set ($bdp->"interface-list") $ln
        $cfmEnsure m="/interface/wifi/datapath" k=("wdp:" . $k . "-" . $b) n=({"name"=$dn}) p=$bdp
        :set ($dpb->$b) $dn
        :if ($k = $mk) do={ :set ($mdp->$b) $dn }
      }
    }
    $cfmEnsure m="/interface/wifi/configuration" k=("wcf:" . $k) n=({"name"=$nm}) p=({"name"=$nm;"mode"="ap";"ssid"=($s->"ssid");"country"=($w->"country");"security"=$nm;"datapath"=$nm;"steering"="cfm-steer"})
    :foreach b,c in=($w->"channels") do={
      :if ([:typeof ($bcf->$b)] != "nothing" and ($k = $mk or (("," . ($s->"bands") . ",") ~ ("," . $b . ",")))) do={
        :local bn ($nm . "-" . $b . "g")
        :local bsec $nm
        :if ([:typeof ($bov->$b)] != "nothing") do={
          :set bsec $bn
          :local bp ({"name"=$bn;"authentication-types"=($o->"sec");"ft"=($o->"ft");"ft-over-ds"=($o->"ftOverDs");"management-protection"=($o->"pmf")})
          :foreach f,pn in={"sec"="authentication-types";"ft"="ft";"ftOverDs"="ft-over-ds";"pmf"="management-protection"} do={
            :if ([:len [:tostr ($c->$f)]] > 0) do={ :set ($bp->$pn) ($c->$f) }
          }
          $cfmEnsure m="/interface/wifi/security" k=("wsec:" . $k . "-" . $b) n=({"name"=$bn}) p=$bp
        }
        :if ($k != $mk) do={
          :local bd $nm
          :if ([:typeof ($dpb->$b)] != "nothing") do={ :set bd ($dpb->$b) }
          $cfmEnsure m="/interface/wifi/configuration" k=("wcf:" . $k . "-" . $b) n=({"name"=$bn}) p=({"name"=$bn;"mode"="ap";"ssid"=($s->"ssid");"country"=($w->"country");"security"=$bsec;"datapath"=$bd;"steering"=($stn->$b)})
        }
      }
    }
  }
  # PPSK entries: one VLAN per passphrase. Created with a random value, the real passphrase comes from the vault by
  # secret push (ppsk.<ssid>.<name>) – it never appears in data, log or dry run.
  :foreach k,ents in=($w->"ppsk") do={
    :foreach e,o in=$ents do={
      :local mp ({"group"=("cfm-" . $k);"vlan-id"=($o->"vlan");"isolation"="no"})
      :if ([:len [:tostr ($o->"isolation")]] > 0) do={ :set ($mp->"isolation") ($o->"isolation") }
      :if ([:len [:tostr ($o->"expires")]] > 0) do={ :set ($mp->"expires") ($o->"expires") }
      # New entry: request a secret push (SV 0) - a push before the release (secret set beforehand as recommended) did
      # not find the entry yet and does not repeat itself (hardware 2026-11-28: "wrong pass" until $cfmSecretPush)
      :if ($cfmDry != true and [:len [/interface/wifi/security/multi-passphrase/find where comment=("cfm:mpp:" . $k . "." . $e)]] = 0) do={
        :onerror err in={ /ppp/secret/set [find where name="cfm:key"] comment="cfm-sys:key sv=0" } do={}
        $cfmLog ({%WIF012 k=$k e=$e%})
      }
      $cfmEnsure m="/interface/wifi/security/multi-passphrase" k=("mpp:" . $k . "." . $e) p=$mp a=({"passphrase"=[:rndstr length=40 from="abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"]})
    }
    # Normal passphrase of the SSID as an entry without vlan-id (VLAN of the SSID): with multi-passphrase-group RouterOS
    # no longer accepts the passphrase of the profile (hardware 7.25, 2026-11-04). Value from the profile (set there by
    # the secret push); only set it if it differs - every change disconnects the clients of the entry. "ppskOnly"="yes"
    # on the SSID: only the PPSK passphrases are valid, no such entry
    :local ss ($w->"ssids"->$k)
    :if ([:typeof $ss] = "array" and [:tostr ($ss->"ppskOnly")] != "yes") do={
      :local iso [:tostr ($d->"isolation")]
      :if ([:len [:tostr ($ss->"isolation")]] > 0) do={ :set iso [:tostr ($ss->"isolation")] }
      :if ([:tostr ($cfmVlans->[:tostr ($ss->"vlan")]->"isolate")] = "yes") do={ :set iso "yes" }
      :if ($iso != "yes") do={ :set iso "no" }
      :local ppw ""
      :onerror e in={ :set ppw [:tostr [/interface/wifi/security/get [find where name=("cfm-" . $k)] passphrase]] } do={}
      :local ini $ppw
      :if ([:len $ini] = 0) do={ :set ini [:rndstr length=40 from="abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"] }
      :local mid [$cfmEnsure m="/interface/wifi/security/multi-passphrase" k=("mpp:" . $k) p=({"group"=("cfm-" . $k);"isolation"=$iso}) a=({"passphrase"=$ini})]
      :if ($cfmDry != true and [:len $ppw] > 0 and [:typeof $mid] = "id") do={
        :onerror e in={
          :if ([:tostr [/interface/wifi/security/multi-passphrase/get $mid passphrase]] != $ppw) do={
            /interface/wifi/security/multi-passphrase/set $mid passphrase=$ppw
            $cfmLog ({%WIF013 k=$k%})
          }
        } do={ $cfmLog ({%WIF014 k=$k e=$e%}) }
      }
    }
  }
  # Master configuration per band (carries the channel; security and datapath of the band, see above)
  :local ms ($w->"ssids"->$mk)
  :local msec ({})
  :foreach b,c in=($w->"channels") do={
    :set ($msec->$b) ("cfm-" . $mk)
    :if ([:typeof ($bov->$b)] != "nothing") do={ :set ($msec->$b) ("cfm-" . $mk . "-" . $b . "g") }
  }
  # Transmit power per AP and band (TODO 72, DW3.7): tx = dBm at the connector (configuration.tx-power), empty =
  # RouterOS chooses (country limit). antenna-gain has no effect (CRS418, level measurement 2026-11-16) - with external
  # antennas the value itself has to respect the EIRP limit. If it is dropped, the configuration takes it out again
  :local mcfg do={
    :global cfmEnsure; :global cfmDry; :global cfmLog
    :local p ({"name"=$name;"mode"="ap";"ssid"=($s->"ssid");"country"=$country;"security"=$sec;"datapath"=$dp;"steering"=$stg;"channel"=$ch})
    :if ([:len [:tostr $tx]] > 0) do={ :set ($p->"tx-power") [:tonum $tx] }
    $cfmEnsure m="/interface/wifi/configuration" k=("wcf:" . $key) n=({"name"=$name}) p=$p
    :if ([:len [:tostr $tx]] = 0 and $cfmDry != true) do={
      # own variable: in "find where name=$name" RouterOS would read $name as the property (would match all entries)
      :local cn $name
      :onerror e in={
        :local i [/interface/wifi/configuration/find where name=$cn]
        :if ([:len $i] > 0 and [:len [:tostr [/interface/wifi/configuration/get $i tx-power]]] > 0) do={
          /interface/wifi/configuration/unset $i tx-power
          $cfmLog ({%WIF015 name=$name%})
        }
      } do={}
    }
  }
  # Channel per AP: f = "5500", "5180,5200" or with a width "5500/80" (DW3.8: 20/40/80/160 = this wide at most; without
  # "/" the width from channels applies)
  :local pinch do={
    :global cfmEnsure
    :local chn ("cfm-" . $b . "g-" . $apn)
    :local fq $f
    :local wd ($c->"width")
    :local sl [:find $f "/"]
    :if ([:typeof $sl] = "num") do={
      :set fq [:pick $f 0 $sl]
      :local wn [:pick $f ($sl + 1) [:len $f]]
      :if ($wn = "20") do={ :set wd "20mhz" }
      :if ($wn = "40") do={ :set wd "20/40mhz" }
      :if ($wn = "80") do={ :set wd "20/40/80mhz" }
      :if ($wn = "160") do={ :set wd "20/40/80/160mhz" }
    }
    # Wi-Fi 7 per AP (DW3.11): be on the bands from "be" (backward compatible with a/n/ac/ax)
    :local bd ($c->"band")
    :if (("," . [:tostr ($w->"be"->$apn)] . ",") ~ ("," . $b . ",")) do={ :set bd ($b . "ghz-be") }
    :local cp ({"name"=$chn;"band"=$bd;"width"=$wd})
    # only dfs per AP without a pin/list: pool from channels; without a pool RouterOS chooses from all channels of the
    # band
    :if ([:len $fq] = 0) do={ :set fq [:tostr ($c->"freq")] }
    :if ([:len $fq] > 0) do={ :set ($cp->"frequency") $fq }
    # DFS per AP (DW3.10): own value from dfs, otherwise that of the band - for pins and lists from radios as well
    :if ($b = "5") do={
      :global cfmDfsSkip
      :local dv [:tostr ($w->"dfs"->$apn)]
      :if ([:len $dv] = 0) do={ :set dv [:tostr ($c->"dfs")] }
      :set ($cp->"skip-dfs-channels") [$cfmDfsSkip $dv]
    }
    $cfmEnsure m="/interface/wifi/channel" k=("wch:" . $b . "-" . $apn) n=({"name"=$chn}) p=$cp
    :return $chn
  }
  # radios per AP and band (DW3.1, DW3.7, DW3.8): a frequency (pin), a list (pool of this AP, RouterOS chooses from it),
  # each with "/<width>" (DW3.8), or "off" (band off on this AP: no provisioning, radio off locally)
  :if ($loc) do={
    # {band=configuration}, "off" = switch the radio off (the configuration stays so that it does not become orphaned
    # while the radio still points to it)
    :local cf ({})
    :foreach b,c in=($w->"channels") do={
      :local chn ("cfm-" . $b . "g")
      :local f [:tostr ($w->"radios"->$ap->$b)]
      # dfs per AP without a pin (DW3.10): own channel object with the pool of the band
      :local dv ($b = "5" and [:len [:tostr ($w->"dfs"->$ap)]] > 0)
      :local be (("," . [:tostr ($w->"be"->$ap)] . ",") ~ ("," . $b . ","))
      :if (([:len $f] > 0 and $f != "off") or ([:len $f] = 0 and ($dv or $be))) do={ :set chn [$pinch b=$b apn=$ap c=$c f=$f w=$w] }
      $mcfg key=("l" . $b) name=("cfm-l" . $b) s=$ms mk=$mk country=($w->"country") ch=$chn sec=($msec->$b) stg=($stn->$b) dp=($mdp->$b) tx=[:tostr ($w->"txPower"->$ap->$b)]
      :set ($cf->$b) ("cfm-l" . $b)
      :if ($f = "off") do={ :set ($cf->$b) "off" }
    }
    :return $cf
  }
  # CAPsMAN: APs with their own settings (radios, txPower) before the generic rules - per band an own master
  # configuration cfm-m<band>-<AP>, with "off" a rule without provisioning (action=none)
  :local rules ({})
  :local own ({})
  :foreach apn,x in=($w->"radios") do={ :set ($own->$apn) 1 }
  :foreach apn,x in=($w->"txPower") do={ :set ($own->$apn) 1 }
  :foreach apn,x in=($w->"dfs") do={ :set ($own->$apn) 1 }
  :foreach apn,x in=($w->"be") do={ :set ($own->$apn) 1 }
  # MLO protection (TODO 48, hardware 2026-11-29): with multi-link-mode on its own radios the CAPsMAN attached them to
  # the static, disabled factory MLD (mld1), and they stayed off - there is no mld-datapath for own radios. Until that
  # is solved: with MLO and capsmanRadios, own rules for the CAPsMAN itself, without MLO
  :local nomlo ""
  :if (!$loc) do={
    :global cfmHost; :global cfmMloOf
    :if ([:tostr ($cfmHost->"capsmanRadios")] = "yes") do={
      :local any false
      :foreach k,v in=[$cfmMloOf w=$w] do={ :if ($v = true) do={ :set any true } }
      :if ($any) do={
        :onerror e in={ :set nomlo [/system/identity/get name] } do={}
        :if ([:len $nomlo] > 0) do={ :set ($own->$nomlo) 1 }
      }
    }
  }
  :foreach apn,x in=$own do={
    :foreach b,c in=($w->"channels") do={
      :local f [:tostr ($w->"radios"->$apn->$b)]
      :local tx [:tostr ($w->"txPower"->$apn->$b)]
      :local dv ($b = "5" and [:len [:tostr ($w->"dfs"->$apn)]] > 0)
      # Wi-Fi 7 (DW3.11): rule only for radios with be - an AP without be falls back to the generic rule (ax)
      :local be (("," . [:tostr ($w->"be"->$apn)] . ",") ~ ("," . $b . ","))
      :local nm ($apn = $nomlo)
      :if ($f = "off") do={
        :set ($rules->[:len $rules]) ({"b"=$b;"cfg"="";"re"=("^" . $apn . "\$");"off"=true})
      } else={
        :if ([:len $f] > 0 or [:len $tx] > 0 or $dv or $be or $nm) do={
          :local chn ("cfm-" . $b . "g")
          :if ([:len $f] > 0 or $dv or $be) do={ :set chn [$pinch b=$b apn=$apn c=$c f=$f w=$w] }
          $mcfg key=("m" . $b . "-" . $apn) name=("cfm-m" . $b . "-" . $apn) s=$ms mk=$mk country=($w->"country") ch=$chn sec=($msec->$b) stg=($stn->$b) dp=($mdp->$b) tx=$tx
          :local sb ($w->"channels"->$b->"band")
          :if ($be) do={ :set sb ($b . "ghz-be") }
          :set ($rules->[:len $rules]) ({"b"=$b;"cfg"=("cfm-m" . $b . "-" . $apn);"re"=("^" . $apn . "\$");"sb"=$sb;"nomlo"=$nm})
        }
      }
    }
  }
  :foreach b,c in=($w->"channels") do={
    $mcfg key=("m" . $b) name=("cfm-m" . $b) s=$ms mk=$mk country=($w->"country") ch=("cfm-" . $b . "g") sec=($msec->$b) stg=($stn->$b) dp=($mdp->$b)
    :set ($rules->[:len $rules]) ({"b"=$b;"cfg"=("cfm-m" . $b);"re"=""})
  }
  # MLO (Wi-Fi 7): off by default - up to 7.24 an MLD did not offer FT ("MLO does not support Fast Transition"), so
  # clients in the FT group avoided the Wi-Fi 7 APs; besides, there is only one mld-datapath per CAP (VLAN of the master
  # SSID), and further SSIDs would end up there through MLO. Per SSID (DW2.3.1): $cfmMloOf/$cfmMloMode ->
  # multi-link-mode per rule (disabled, master = only the master SSID, all/auto = all SSIDs of the rule). Not every
  # RouterOS version knows multi-link-mode: test it against a rule that does not exist ("no such item" = parameter
  # known).
  :global cfmMloOf; :global cfmMloMode
  :local mlx [$cfmMloOf w=$w]
  :local mlOk true
  :onerror e in={
    :local f [:parse "/interface/wifi/provisioning/set *FFFFFF multi-link-mode=disabled"]
    $f
  } do={ :if ($e ~ "bad parameter") do={ :set mlOk false } }
  :local pl ({})
  # Switchable SSIDs (DW4.1): since DW4.2 they are always in the rules, with fixed interfaces (create-enabled); their
  # interfaces are switched on the CAPsMAN (scripts cfm-ssid-<key>-on/-off, $cfmCapsmanOn). cfmSsidSw = set of the
  # switchable keys
  :global cfmSsidSw; :set cfmSsidSw ({})
  :foreach k,s in=($w->"ssids") do={
    :if ($k != $mk and [:len [:tostr ($s->"switch")]] > 0) do={ :set ($cfmSsidSw->$k) 1 }
  }
  :foreach r in=$rules do={
    :local b ($r->"b")
    :if (($r->"off") = true) do={
      # Band off on this AP (DW3.7): the rule matches before the generic one and provisions nothing
      :set ($pl->[:len $pl]) ({"action"="none";"supported-bands"=($w->"channels"->$b->"band");"identity-regexp"=($r->"re")})
    } else={
    :local sl ({})
    :local slk ({})
    # switchable SSIDs always after the fixed ones: this way the virtual interfaces of the others keep their numbers
    # (Home Assistant assigns clients by interface, found 2026-10-14)
    :foreach sw in={false;true} do={
      :foreach k,s in=($w->"ssids") do={
        :if ($k != $mk and ([:typeof ($cfmSsidSw->$k)] != "nothing") = $sw and (("," . ($s->"bands") . ",") ~ ("," . $b . ","))) do={
          :local cn ("cfm-" . $k)
          :if ([:typeof ($bcf->$b)] != "nothing") do={ :set cn ("cfm-" . $k . "-" . $b . "g") }
          :set ($sl->[:len $sl]) $cn
          :set ($slk->[:len $slk]) $k
        }
      }
    }
    # Fixed interfaces (create-enabled, DW4.2): unlike dynamic ones they can be switched off and on individually - so an
    # SSID switches without provisioning all radios again. Interface names from identity and band (e.g. ap1-2g) instead
    # of cap-wifiN - this makes the AP recognizable in the registration table and in monitoring (DU2.1)
    :local sb ($w->"channels"->$b->"band")
    :if ([:len [:tostr ($r->"sb")]] > 0) do={ :set sb ($r->"sb") }
    :local pr ({"action"="create-enabled";"supported-bands"=$sb;"master-configuration"=($r->"cfg");"slave-configurations"=$sl;"name-format"=("%I-" . $b . "g")})
    :if ($mlOk) do={
      :set ($pr->"multi-link-mode") [$cfmMloMode w=$w ml=$mlx sk=$slk]
      :if (($r->"nomlo") = true) do={ :set ($pr->"multi-link-mode") "disabled" }
    }
    :if ([:len ($r->"re")] > 0) do={ :set ($pr->"identity-regexp") ($r->"re") }
    :set ($pl->[:len $pl]) $pr
    }
  }
  :return $pl
}

# Master SSID without a passphrase (profile newly created: CAPsMAN after a move, local fallback of the APs)? Then mark
# the secrets as outdated – with the next tick the manager pushes all PSKs from the vault ($cfmSecretSync compares the
# reported vault version). Only the master SSID counts: if the PSK for another SSID is missing in the vault, $cfmCheck
# reports it. Returns true if it is missing.
:global cfmPskMissing do={
  :global cfmDry; :global cfmLog; :global cfmWifi
  :if ($cfmDry = true) do={ :return false }
  :local nm ("cfm-" . [:tostr ($cfmWifi->"master")])
  :local miss false
  :onerror e in={
    # including the profiles per band (cfm-<SSID>-<band>g, e.g. 6 GHz)
    :foreach i in=[/interface/wifi/security/find where (name=$nm or name~("^" . $nm . "-[0-9]+g\$"))] do={
      :if ([:len [:tostr [/interface/wifi/security/get $i passphrase]]] = 0) do={ :set miss true }
    }
  } do={}
  :if ($miss) do={
    :onerror e in={ /ppp/secret/set [find where name="cfm:key"] comment="cfm-sys:key sv=0" } do={}
    $cfmLog ({%WIF016 nm=$nm%})
  }
  :return $miss
}

# Render the CAPsMAN and switch it on (role capsman or, for the time being, the primary manager, DW1.5). Without
# passphrases the service would stay on but the APs would announce SSIDs nobody can log in to – so only switch it on
# once the secret push has set them (it then switches it on itself). Until then the APs keep transmitting with their
# local copy (DW1.6).
:global cfmCapsmanOn do={
  :global cfmG; :global cfmWifiRender; :global cfmBlock; :global cfmSet; :global cfmPskMissing; :global cfmWarn; :global cfmEnsure
  :local pl [$cfmWifiRender]
  $cfmBlock m="/interface/wifi/provisioning" k="wprov" l=$pl
  :local en "yes"
  :if ([$cfmPskMissing]) do={
    :set en "no"
    $cfmWarn {%WIF017%}
  }
  $cfmSet m="/interface/wifi/capsman" p=({"enabled"=$en;"interfaces"=("vlan" . [:tostr ($cfmG->"mgmtVlan")]);"certificate"="auto";"ca-certificate"="auto";"require-peer-certificate"="no";"upgrade-policy"="none"})
  # Switchable SSIDs (DW4.1, DW4.2): every SSID with "switch" has fixed interfaces (rules with create-enabled). The
  # scripts cfm-ssid-<key>-on/-off only switch these off and on - on all CAPs and on its own radios; nothing is
  # provisioned again. State in <cfm>/ssid-<key>.txt, which every apply and cfm-ssid-check (every 10 min, automatic
  # switch-off too) enforce on the interfaces - including those of a newly connected CAP, which are created enabled.
  # dont-require-permissions: the API user from capsmanApi (group read,api,test) may start the scripts without being
  # allowed to write itself. :global cfmSsid<key> ("on"/"off") is for the console, HA reads interfaces and file
  # (tools/home-assistant/cfm_ssid.py).
  # The scripts themselves are bodies in lib/capsman.ssid.rsc and lib/capsman.ssidcheck.rsc (DG4.6); here only the
  # values are put in front as locals and the call behind.
  :global cfmSsidSw; :global cfmSsidState; :global cfmDir; :global cfmWifi; :global cfmDry; :global cfmLog; :global cfmFGet
  :global cfmStat; :global cfmBody
  # Value as a RouterOS string literal including quotation marks: escape backslash, quotation marks and $
  :local esc do={
    :local o ""
    :if ([:len $1] = 0) do={ :return "\"\"" }
    :for i from=0 to=([:len $1] - 1) do={ :local ch [:pick $1 $i]; :if ($ch = "\"" or $ch = "\\" or $ch = "\$") do={ :set o ($o . "\\") }; :set o ($o . $ch) }
    :return ("\"" . $o . "\"")
  }
  :local bsw ""
  :local ck ""
  :if ([:len $cfmSsidSw] > 0) do={ :set bsw [$cfmBody "capsman.ssid"] }
  :foreach k,x in=$cfmSsidSw do={
    :local s ($cfmWifi->"ssids"->$k)
    :local sf ($cfmDir . "/ssid-" . $k . ".txt")
    # Interfaces of the SSID: configuration cfm-<key> or per band cfm-<key>-<band>g (keys only a-z0-9)
    :local sel ({%WIF018 k=$k k2=$k%})
    :local aos 0
    :if ([:len [:tostr ($s->"autoOff")]] > 0) do={ :set aos ([:tonsec [:totime ($s->"autoOff")]] / 1000000000) }
    :foreach act in={"on";"off"} do={
      :local src ({%WIF019 ssid=($s->"ssid") act=$act%})
      :set src ($src . ":local st \"" . $act . "\"\n:local k \"" . $k . "\"\n:local ssid " . [$esc [:tostr ($s->"ssid")]] . "\n:local sf " . [$esc $sf] . "\n:local aos " . $aos . "\n")
      :set src ($src . $bsw . "\n\$ssidsw st=\$st k=\$k ssid=\$ssid sf=\$sf aos=\$aos\n")
      $cfmEnsure m="/system/script" k=("sys:ssid-" . $k . "-" . $act) n=({"name"=("cfm-ssid-" . $k . "-" . $act)}) p=({"name"=("cfm-ssid-" . $k . "-" . $act);"source"=$src;"policy"="ftp,read,write,test";"dont-require-permissions"="yes"})
    }
    # Check: state from the file (without a file the basic state), automatic switch-off after autoOff, then enforce the
    # state on the interfaces
    :if ([:len $ck] > 0) do={ :set ck ($ck . ";") }
    :set ck ($ck . "{\"k\"=\"" . $k . "\";\"f\"=" . [$esc $sf] . ";\"d\"=" . [$esc [:tostr ($s->"switch")]] . ";\"a\"=" . $aos . "}")
    # Set the state right now: variable for the console and the interfaces (dry run: only report)
    :local st [$cfmSsidState $k]
    :local fs [:parse (":global cfmSsid" . $k . "; :set cfmSsid" . $k . " \"" . $st . "\"")]
    $fs
    :local dis "no"
    :if ($st = "off") do={ :set dis "yes" }
    :local ff [:parse (":return [/interface/wifi/find where " . $sel . "]")]
    :foreach i in=[$ff] do={
      :if ([/interface/wifi/get $i disabled] != ($st = "off")) do={
        :local nm [/interface/wifi/get $i name]
        :if ($cfmDry = true) do={ $cfmLog ({%WIF020 ssid=($s->"ssid") st=$st nm=$nm%}) } else={
          /interface/wifi/set $i disabled=$dis
          $cfmLog ({%WIF044 ssid=($s->"ssid") st=$st nm=$nm%})
        }
        :set ($cfmStat->"set") (($cfmStat->"set") + 1)
      }
    }
  }
  # No longer switchable ("switch" removed) but the state file is still there: the SSID is fixed again - switch on
  # disabled interfaces, remove the file (otherwise the fixed interfaces of one that was off last would stay off)
  :foreach k,s in=($cfmWifi->"ssids") do={
    :local sf ($cfmDir . "/ssid-" . $k . ".txt")
    :local ex false
    :if ([:typeof ($cfmSsidSw->$k)] = "nothing") do={ :onerror e in={ :set ex ([:len [$cfmFGet $sf p="name"]] > 0) } do={} }
    :if ($ex) do={
      :local ff [:parse (":return [/interface/wifi/find where !dynamic and disabled and (configuration=\"cfm-" . $k . "\" or configuration~\"^cfm-" . $k . "-[0-9]+g\")]")]
      :local n 0
      :foreach i in=[$ff] do={
        :if ($cfmDry != true) do={ /interface/wifi/set $i disabled=no }
        :set n ($n + 1)
      }
      :if ($cfmDry != true) do={ /file/remove $sf }
      $cfmLog ({%WIF021 ssid=[:tostr ($s->"ssid")] n=$n%})
    }
  }
  :if ([:len $ck] > 0) do={
    :set ck ({%WIF047%} . ":local ssids ({" . $ck . "})\n" . [$cfmBody "capsman.ssidcheck"] . "\n\$ssidcheck ssids=\$ssids\n")
    $cfmEnsure m="/system/script" k="sys:ssid-check" n=({"name"="cfm-ssid-check"}) p=({"name"="cfm-ssid-check";"source"=$ck;"policy"="ftp,read,write,test"})
    $cfmEnsure m="/system/scheduler" k="sys:ssid-check" n=({"name"="cfm-ssid-check"}) p=({"name"="cfm-ssid-check";"interval"="10m";"start-time"="startup";"on-event"="/system/script/run cfm-ssid-check";"disabled"="no"})
  }
  # Outdated CAP interfaces (hardware 2026-10-26): if the configurations in the rules change (new SSID, split by band),
  # the fixed interfaces of the CAPs keep their old ones until their radio is provisioned again - the apply only
  # provisions its own radios. Per CAP radio, compare the first matching rule (identity, band) with the configurations
  # of master and slaves (by name, so in the order of slave-configurations up to 9 slaves); dynamic interfaces (before
  # DW4.2) count as outdated as well. Only report it and write cfm-reprov with the APs concerned: a human decides when
  # the ~3 s per AP are convenient. Provisioning again creates the fixed interfaces anew, enabled - the script then
  # enforces the switch state right away.
  :local stale ({})
  :onerror e in={
    :foreach r in=[/interface/wifi/radio/find where !local] do={
      :local rd [/interface/wifi/radio/get $r]
      :local cap [:tostr ($rd->"cap")]
      :local id [:pick $cap 0 [:find $cap "@"]]
      :local bs [:tostr ($rd->"bands")]
      :local want ""
      :foreach p in=$pl do={
        :local re [:tostr ($p->"identity-regexp")]
        :if ([:len $want] = 0 and ([:len $re] = 0 or $id ~ $re) and $bs ~ (($p->"supported-bands") . ":")) do={
          :set want (($p->"master-configuration") . ";" . [:tostr ($p->"slave-configurations")])
          # Band off on this AP (action=none, DW3.7): nothing to compare
          :if ([:tostr ($p->"action")] = "none") do={ :set want "-" }
        }
      }
      :local mi [:tostr ($rd->"interface")]
      :if ([:len $want] > 0 and $want != "-" and [:len $mi] > 0) do={
        :local dyn false
        :local sl ({})
        :foreach i in=[/interface/wifi/find where master-interface=$mi] do={
          :if ([/interface/wifi/get $i dynamic]) do={ :set dyn true }
          :set ($sl->[/interface/wifi/get $i name]) [/interface/wifi/get $i configuration]
        }
        :local m [/interface/wifi/find where name=$mi]
        :local have ([/interface/wifi/get $m configuration] . ";")
        :local j ""
        :foreach n,c in=$sl do={
          :if ([:len $j] > 0) do={ :set j ($j . ";") }
          :set j ($j . $c)
        }
        :set have ($have . $j)
        :if ([/interface/wifi/get $m dynamic]) do={ :set dyn true }
        :if ($have != $want or $dyn) do={
          :set ($stale->$id) 1
          :local why ({%WIF022 have=$have want=$want%})
          :if ($dyn) do={ :set why {%WIF023%} }
          $cfmWarn ({%WIF024 mi=$mi why=$why%})
        }
      }
    }
  } do={ $cfmWarn ({%WIF025 e=$e%}) }
  :local al ""
  :foreach a,x in=$stale do={
    :if ([:len $al] > 0) do={ :set al ($al . ";") }
    :set al ($al . [$esc $a])
  }
  # Rumpf: lib/capsman.reprov.rsc (DG4.6)
  :local rp ({%WIF045%} . ":local aps ({" . $al . "})\n")
  :set rp ($rp . [$cfmBody "capsman.reprov"] . "\n\$reprov aps=\$aps\n")
  $cfmEnsure m="/system/script" k="sys:reprov" n=({"name"="cfm-reprov"}) p=({"name"="cfm-reprov";"source"=$rp;"policy"="read,write,test"})
  # Dismantled APs (TODO 58, DW4.2.1): fixed interfaces (DW4.2) stay on the CAPsMAN when an AP is dismantled. The
  # manager names all devices with role ap in the manifest ("aps"); fixed cfm interfaces (configuration cfm-*, without
  # default-name) of an identity missing there are removed - but not while a radio uses them (CAP connected) and never
  # its own radios. An AP that is only offline keeps them. Name = <identity>-<band>g[n] (name-format %I-<band>g)
  :global cfmMf
  :if ([:typeof ($cfmMf->"aps")] = "array") do={
    :local known ({})
    :foreach a in=($cfmMf->"aps") do={ :set ($known->[:convert [:tostr $a] transform=lc]) 1 }
    :set ($known->[:convert [/system/identity/get name] transform=lc]) 1
    :local busy ({})
    :onerror e in={ :foreach r in=[/interface/wifi/radio/find] do={ :local x [:tostr [/interface/wifi/radio/get $r interface]]; :if ([:len $x] > 0) do={ :set ($busy->$x) 1 } } } do={}
    :local gone ({})
    :local gid ({})
    :foreach pass in={true;false} do={
      :foreach i in=[/interface/wifi/find where !dynamic and configuration~"^cfm-"] do={
        :local d [/interface/wifi/get $i]
        :local nm [:tostr ($d->"name")]
        :local mi [:tostr ($d->"master-interface")]
        # first the slaves (with master-interface), then the masters
        :if ([:len [:tostr ($d->"default-name")]] = 0 and ([:len $mi] > 0) = $pass) do={
          :local p -1
          :for k from=0 to=([:len $nm] - 1) do={ :if ([:pick $nm $k] = "-") do={ :set p $k } }
          :if ($p > 0 and [:pick $nm ($p + 1) [:len $nm]] ~ "^[0-9]+g[0-9]*\$") do={
            :local id [:pick $nm 0 $p]
            :if ([:typeof ($known->[:convert $id transform=lc])] = "nothing" and [:typeof ($busy->$nm)] = "nothing" and ([:len $mi] = 0 or [:typeof ($busy->$mi)] = "nothing")) do={
              :set ($gone->[:len $gone]) $i
              :set ($gid->$id) ([:tostr ($gid->$id)] . " " . $nm)
            }
          }
        }
      }
    }
    :foreach id,l in=$gid do={
      :if ($cfmDry = true) do={ $cfmLog ({%WIF049 id=$id l=$l%}) } else={ $cfmLog ({%WIF050 id=$id l=$l%}) }
    }
    :if ($cfmDry != true) do={ :foreach i in=$gone do={ :onerror e in={ /interface/wifi/remove $i } do={ $cfmWarn ({%WIF051 e=$e%}) } } }
    :set ($cfmStat->"rem") (($cfmStat->"rem") + [:len $gone])
  }
  # Own radios (TODO 24, DW1.7): according to MikroTik a CAPsMAN does not manage itself as a CAP but can provision its
  # radios through /interface/wifi/radio/provision with the same rules (profiles, pins, virtual APs; the datapath
  # carries "bridge" for exactly this case). Host file capsmanRadios="yes". Provisioned again only when Wi-Fi data or
  # rules have changed (short interruption of its own radios only); the state is in <cfm>/wifi-local.txt. Switched off
  # again: briefly disable the cfm rules and provision again -> radios unconfigured (docs).
  :global cfmHost
  :local lr ([:tostr ($cfmHost->"capsmanRadios")] = "yes")
  # cfm-reprov-all: all CAPs and (with capsmanRadios) its own radios - for changes that the check above does not see
  # (multi-link-mode when switching MLO), rare, started by a human
  :local ow "no"
  :if ($lr) do={ :set ow "yes" }
  :local rpa ({%WIF046%} . ":local aps ({})\n")
  :set rpa ($rpa . [$cfmBody "capsman.reprov"] . "\n\$reprov aps=\$aps all=\"yes\" own=\"" . $ow . "\"\n")
  $cfmEnsure m="/system/script" k="sys:reprov-all" n=({"name"="cfm-reprov-all"}) p=({"name"="cfm-reprov-all";"source"=$rpa;"policy"="read,write,test"})
  :local sf ($cfmDir . "/wifi-local.txt")
  :local old ""
  :onerror e in={ :set old [$cfmFGet $sf] } do={}
  :local nr 0
  :onerror e in={ :set nr [:len [/interface/wifi/radio/find where local]] } do={}
  :if ($nr > 0 and ($lr or [:len $old] > 0)) do={
    :local h ""
    :if ($lr and $en = "yes") do={ :set h [:convert ([:serialize to=json $cfmWifi] . [:serialize to=json $pl]) transform=md5 to=hex] }
    :if ($lr and $en != "yes") do={ :set h $old }
    :if ($h != $old) do={
      :if ($cfmDry = true) do={
        :if ($lr) do={ $cfmLog ({%WIF026 nr=$nr%}) } else={ $cfmLog ({%WIF027 nr=$nr%}) }
      } else={
        :if ($lr) do={
          # Wi-Fi 7 (hAP be³): from the factory the radios are attached to the static, disabled MLD - they would stay
          # off that way ("mld-interface not enabled"), so detach them as on the APs (DW1.6). Always since 2026-11-29,
          # with MLO too: its own radios stay without MLO (MLO protection in $cfmWifiRender, TODO 48)
          :local smld false
          :foreach x in=[/interface/wifi/find where !dynamic] do={ :if ([:len [:tostr ([/interface/wifi/get $x]->"mld-name")]] > 0) do={ :set smld true } }
          :if ($smld) do={ :foreach i in=[/interface/wifi/find where default-name~"^wifi" and !dynamic] do={ :onerror e in={ /interface/wifi/unset $i value-name=mld-interface } do={} } }
          /interface/wifi/radio/provision [find where local]
          :if ([:len $old] = 0) do={ /file/add name=$sf contents=$h } else={ /file/set $sf contents=$h }
          $cfmLog ({%WIF028 nr=$nr%})
          # Switchable SSIDs (DW4.2): its own radios now have new fixed interfaces, all enabled - enforce the switch
          # state right away, not only with the next cfm-ssid-check (up to 10 min)
          :if ([:len $cfmSsidSw] > 0) do={ :delay 3s; :onerror e in={ /system/script/run [find name="cfm-ssid-check"] } do={} }
        } else={
          :local on [/interface/wifi/provisioning/find where comment~"^cfm:" and !disabled]
          /interface/wifi/provisioning/disable $on
          :delay 1s
          /interface/wifi/radio/provision [find where local]
          :delay 1s
          /interface/wifi/provisioning/enable $on
          /file/remove $sf
          $cfmLog ({%WIF029 nr=$nr%})
        }
      }
    }
  }
  # Band off on its own radios (radios "off" with its own identity, DW3.7): the rule with action=none provisions
  # nothing, the interface would stay on in its old state - switch it off; without "off" (band in channels) switch it on
  # again
  :if ($lr and $nr > 0) do={
    :local me [/system/identity/get name]
    :onerror e in={
      :foreach r in=[/interface/wifi/radio/find where local] do={
        :local bs [:tostr [/interface/wifi/radio/get $r bands]]
        :local b ""
        :if ($bs ~ "2ghz") do={ :set b "2" }
        :if ($bs ~ "5ghz") do={ :set b "5" }
        :if ($bs ~ "6ghz") do={ :set b "6" }
        :local mi [:tostr [/interface/wifi/radio/get $r interface]]
        :local i [/interface/wifi/find where name=$mi]
        :if ([:len $b] > 0 and [:typeof ($cfmWifi->"channels"->$b)] = "array" and [:len $i] > 0) do={
          :local off ([:tostr ($cfmWifi->"radios"->$me->$b)] = "off")
          :if ([/interface/wifi/get $i disabled] != $off) do={
            :local dis "no"
            :if ($off) do={ :set dis "yes" }
            :if ($cfmDry != true) do={ /interface/wifi/set $i disabled=$dis }
            :if ($off) do={ $cfmLog ({%WIF030 mi=$mi b=$b%}) } else={ $cfmLog ({%WIF031 mi=$mi b=$b%}) }
          }
        }
      }
    } do={ $cfmWarn ({%WIF032 e=$e%}) }
  }
  # Read access through the API (DU2.1): the role base creates user, group and permission (for switchable ports as well)
  :return true
}
