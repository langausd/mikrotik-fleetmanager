# ============================================================
# cfm lib/mgr-checkw.rsc – manager functions: Wi-Fi part of the check of the contents
#   $cfmCheckWifi inv=<inventory>   checks wifi.rsc (SSIDs, 6 GHz, PPSK, pinning/pools/txPower, other radio networks,
#                                   steering, fallback, DFS) -> {"err"={..};"warn"={..};"note"={..}}
#   Only called from $cfmCheck (lib/mgr-check.rsc) after it has loaded the data. A file of its own because /file get
#   only reads ~60 KB (TODO 73, DM1.1); $cfmCheck loads it from the same state.
# ============================================================

:global cfmCheckWifi do={
  :global cfmWifi; :global cfmVlans; :global cfmProfiles; :global cfmVaultGet
  :local err ({}); :local warn ({}); :local note ({})
  # Devices with radios in the Wi-Fi: role ap or capsman (TODO 95)
  :local radio ({})
  :foreach n,d in=$inv do={ :if (("," . [:tostr ($d->"role")] . ",") ~ ",(ap|capsman),") do={ :set ($radio->$n) 1 } }
  # Is VLAN v in the specification ("*", zones, VIDs, "!x")? (as in $cfmCheck)
  :local inSpec do={
    :global cfmVlans
    :local z [:tostr ($cfmVlans->$v->"zone")]
    :local r false
    :foreach t in=[:toarray $1] do={
      :local x [:tostr $t]
      :if ($x = "*" or $x = $v or $x = $z) do={ :set r true }
      :if ($x = ("!" . $v) or $x = ("!" . $z)) do={ :set r false }
    }
    :return $r
  }

  # Channel per AP (DW3.8): "5500", "5180,5200" or with a width "5500/80" -> frequencies without the width
  :local pinF do={
    :local v [:tostr $1]
    :local sl [:find $v "/"]
    :if ([:typeof $sl] = "num") do={ :return [:pick $v 0 $sl] }
    :return $v
  }
  # Width in MHz: from "/<width>", otherwise the largest one from width in channels ("20/40/80mhz" -> 80)
  :local pinW do={
    :local v [:tostr $1]
    :local sl [:find $v "/"]
    :if ([:typeof $sl] = "num") do={ :return [:tonum [:pick $v ($sl + 1) [:len $v]]] }
    :local w [:tostr $2]
    :local m [:find $w "mhz"]
    :if ([:typeof $m] = "num") do={ :set w [:pick $w 0 $m] }
    :local r 20
    :local p 0
    :while ([:typeof [:find $w "/" $p]] = "num") do={ :set p ([:find $w "/" $p] + 1) }
    :local n [:tonum [:pick $w $p [:len $w]]]
    :if ([:typeof $n] = "num") do={ :set r $n }
    :return $r
  }
  # occupied block of a 5 GHz channel (primary frequency $1, width $2 in MHz) -> {lower;upper} in MHz; grid of the
  # blocks starting at channel 36 or 149 (40 MHz: 36+40, 44+48 …; 80 MHz: 36-48, 52-64, 100-112, 116-128, 132-144,
  # 149-161)
  :local block5 do={
    :local f [:tonum $1]; :local w [:tonum $2]
    :if ($w <= 20) do={ :return ({($f - 10);($f + 10)}) }
    :local ch (($f - 5000) / 5)
    :local g ($w / 5)
    :local base 36
    :if ($ch >= 149) do={ :set base 149 }
    :local st ($base + ((($ch - $base) / $g) * $g))
    :local lo (5000 + (5 * $st) - 10)
    :return ({$lo;($lo + $w)})
  }

  # Wi-Fi
  :foreach k,s in=($cfmWifi->"ssids") do={
    :local vv [:tostr ($s->"vlan")]
    :if ([:len $vv] > 0 and [:typeof ($cfmVlans->$vv)] != "array") do={ :set ($err->[:len $err]) ({%CHW001 k=$k vv=$vv%}) }
    :if ($k = "cap") do={ :set ($err->[:len $err]) {%CHW002%} }
    # switchable SSID (DW4.1): not the master SSID, the key becomes part of a variable name
    :local sw [:tostr ($s->"switch")]
    :if ([:len $sw] > 0) do={
      :if ($sw != "on" and $sw != "off") do={ :set ($err->[:len $err]) ({%CHW003 k=$k%}) }
      :if ($k = [:tostr ($cfmWifi->"master")]) do={ :set ($err->[:len $err]) ({%CHW004 k=$k%}) }
      :if (!($k ~ "^[a-z0-9]+\$")) do={ :set ($err->[:len $err]) ({%CHW005 k=$k%}) }
      :if ([:tostr ($s->"fallback")] = "yes") do={ :set ($warn->[:len $warn]) ({%CHW006 k=$k%}) }
    }
    :local ao [:tostr ($s->"autoOff")]
    :if ([:len $ao] > 0) do={
      :local ok false
      :onerror e in={ :if ([:totime $ao] > 0s) do={ :set ok true } } do={}
      :if (!$ok) do={ :set ($err->[:len $err]) ({%CHW007 k=$k ao=$ao%}) }
      :if ([:len $sw] = 0) do={ :set ($warn->[:len $warn]) ({%CHW008 k=$k%}) }
    }
    # only PPSK passphrases (DW2.2): no shared passphrase, so no psk.<SSID> either
    :local po [:tostr ($s->"ppskOnly")]
    :if ([:len $po] > 0 and $po != "yes" and $po != "no") do={ :set ($err->[:len $err]) ({%CHW009 k=$k%}) }
    :if ($po = "yes") do={
      :if ([:len ($cfmWifi->"ppsk"->$k)] = 0) do={ :set ($err->[:len $err]) ({%CHW010 k=$k%}) }
      :if ($k = [:tostr ($cfmWifi->"master")]) do={ :set ($err->[:len $err]) ({%CHW011 k=$k%}) }
    } else={
      :local n [:len [$cfmVaultGet ("psk." . $k)]]
      :if ($n = 0) do={ :set ($warn->[:len $warn]) ({%CHW012 k=$k%}) } else={
        # Length (TODO 49, DW2.2.2): WPA2-PSK takes 8 to 63 characters, enforced from RouterOS 7.26 on; WPA3 alone has
        # no such limit. With PPSK the passphrase is a group entry as well, there RouterOS already refuses it outside 8-64
        :local sec [:tostr ($s->"sec")]
        :if ([:len $sec] = 0) do={ :set sec [:tostr ($cfmWifi->"defaults"->"sec")] }
        :foreach b,c in=($cfmWifi->"channels") do={
          :if ([:tostr ($c->"sec")] ~ "wpa2" and ($k = [:tostr ($cfmWifi->"master")] or ("," . ($s->"bands") . ",") ~ ("," . $b . ","))) do={ :set sec "wpa2-psk" }
        }
        :if ([:typeof ($cfmWifi->"ppsk"->$k)] = "array" and ($n < 8 or $n > 64)) do={ :set ($err->[:len $err]) ({%CHW091 key=("psk." . $k)%}) } else={
          :if ($sec ~ "wpa2" and ($n < 8 or $n > 63)) do={ :set ($warn->[:len $warn]) ({%CHW090 key=("psk." . $k)%}) }
        }
      }
    }
  }
  # 6 GHz requires WPA3 with PMF (no WPA2 transition): security per band in the channel entry (sec/pmf)
  :foreach b,c in=($cfmWifi->"channels") do={
    :if ([:tostr ($c->"band")] ~ "^6ghz") do={
      :local sec [:tostr ($c->"sec")]
      :if ([:len $sec] = 0) do={ :set sec [:tostr ($cfmWifi->"defaults"->"sec")] }
      :local pmf [:tostr ($c->"pmf")]
      :if ([:len $pmf] = 0) do={ :set pmf [:tostr ($cfmWifi->"defaults"->"pmf")] }
      :if ($sec ~ "wpa2" or !($sec ~ "wpa3") or $pmf != "required") do={ :set ($err->[:len $err]) ({%CHW013 b=$b%}) }
    }
  }
  :local mlo [:tostr ($cfmWifi->"mlo")]
  :if ([:len $mlo] > 0 and $mlo != "disabled" and $mlo != "auto" and $mlo != "all" and $mlo != "master") do={ :set ($err->[:len $err]) ({%CHW014 mlo=$mlo%}) }
  # MLO per SSID (DW2.3.1): like $cfmMloOf in lib/lib-wifi.rsc, computed here (the checker also runs before the first
  # apply of a new lib-wifi). Per provisioning rule RouterOS only takes the master SSID or all SSIDs into the MLD, and
  # there is only one mld-datapath per CAP (VLAN of the master SSID)
  :local mmk [:tostr ($cfmWifi->"master")]
  :local mlx ({})
  :foreach k,s in=($cfmWifi->"ssids") do={
    :local v [:tostr ($s->"mlo")]
    :if ([:len $v] > 0 and $v != "enabled" and $v != "disabled") do={ :set ($err->[:len $err]) ({%CHW015 k=$k%}) }
    :if ([:len $v] > 0) do={ :set ($mlx->$k) ($v = "enabled") } else={
      :if ($k = $mmk) do={ :set ($mlx->$k) ($mlo = "master" or $mlo = "all" or $mlo = "auto") } else={ :set ($mlx->$k) ($mlo = "all" or $mlo = "auto") }
    }
  }
  :local mlv [:tostr ($cfmWifi->"ssids"->$mmk->"vlan")]
  :foreach k,on in=$mlx do={
    :if ($k != $mmk and $on = true) do={
      :if (($mlx->$mmk) != true) do={ :set ($err->[:len $err]) ({%CHW016 k=$k mmk=$mmk%}) }
      :if ([:tostr ($cfmWifi->"ssids"->$k->"vlan")] != $mlv) do={ :set ($err->[:len $err]) ({%CHW017 k=$k mlv=$mlv%}) }
    }
  }
  :if (($mlx->$mmk) = true) do={
    :foreach b,c in=($cfmWifi->"channels") do={
      :local on ""
      :local off ""
      :foreach k,s in=($cfmWifi->"ssids") do={
        :if ($k != $mmk and (("," . ($s->"bands") . ",") ~ ("," . $b . ","))) do={
          :if (($mlx->$k) = true) do={ :set on ($on . " " . $k) } else={ :set off ($off . " " . $k) }
        }
      }
      :if ([:len $on] > 0 and [:len $off] > 0) do={ :set ($err->[:len $err]) ({%CHW018 b=$b on=$on off=$off%}) }
    }
    :set ($note->[:len $note]) ({%CHW019 mmk=$mmk%})
  }
  # PPSK (multi-passphrase, DW2.2): only WPA2-PSK, VLAN exists and is on the AP uplinks (trunk-ap)
  :local apTag [:tostr ($cfmProfiles->"trunk-ap"->"tag")]
  :foreach k,ents in=($cfmWifi->"ppsk") do={
    :local s ($cfmWifi->"ssids"->$k)
    :if ([:typeof $s] != "array") do={ :set ($err->[:len $err]) ({%CHW020 k=$k%}) } else={
      :local sec [:tostr ($s->"sec")]
      :if ([:len $sec] = 0) do={ :set sec [:tostr ($cfmWifi->"defaults"->"sec")] }
      :if ($sec ~ "wpa3") do={ :set ($err->[:len $err]) ({%CHW021 k=$k%}) }
    }
    :foreach e,o in=$ents do={
      :local vv [:tostr ($o->"vlan")]
      :if ([:typeof ($cfmVlans->$vv)] != "array") do={ :set ($err->[:len $err]) ({%CHW022 k=$k e=$e vv=$vv%}) } else={
        :if ([:len $apTag] > 0 and ![$inSpec $apTag v=$vv]) do={ :set ($warn->[:len $warn]) ({%CHW023 k=$k e=$e vv=$vv%}) }
      }
      :local n [:len [$cfmVaultGet ("ppsk." . $k . "." . $e)]]
      :if ($n = 0) do={ :set ($warn->[:len $warn]) ({%CHW024 k=$k e=$e%}) } else={
        :if ($n < 8 or $n > 64) do={ :set ($err->[:len $err]) ({%CHW091 key=("ppsk." . $k . "." . $e)%}) }
        :if ($n = 64) do={ :set ($warn->[:len $warn]) ({%CHW090 key=("ppsk." . $k . "." . $e)%}) }
      }
    }
  }
  # PPSK: the Wi-Fi interface filters all clients of an SSID the same way - groups isolated differently than the SSID
  :foreach k,ents in=($cfmWifi->"ppsk") do={
    :local sv [:tostr ($cfmWifi->"ssids"->$k->"vlan")]
    :local si ([:tostr ($cfmVlans->$sv->"isolate")] = "yes")
    :foreach e,o in=$ents do={
      :local gv [:tostr ($o->"vlan")]
      :if (([:tostr ($cfmVlans->$gv->"isolate")] = "yes") != $si) do={ :set ($warn->[:len $warn]) ({%CHW025 k=$k e=$e gv=$gv sv=$sv%}) }
    }
  }
  # Channel pinning (radios): known APs, known bands
  :foreach apn,pins in=($cfmWifi->"radios") do={
    :if ([:typeof ($inv->$apn)] != "array") do={ :set ($warn->[:len $warn]) ({%CHW026 apn=$apn%}) } else={
      :if ([:typeof ($radio->$apn)] = "nothing") do={ :set ($warn->[:len $warn]) ({%CHW027 apn=$apn%}) }
    }
    # Value per band (DW3.7): frequency, list (pool of this AP) or "off"; frequencies within the range of the band
    :local noff 0
    :foreach bb,ff in=$pins do={
      :local fv [:tostr $ff]
      :if ([:typeof ($cfmWifi->"channels"->$bb)] != "array") do={ :set ($err->[:len $err]) ({%CHW028 apn=$apn bb=$bb%}) } else={
        :if ($fv = "off") do={ :set noff ($noff + 1) } else={
          :if (!($fv ~ "^[0-9]+(,[0-9]+)*(/(20|40|80|160))?\$")) do={ :set ($err->[:len $err]) ({%CHW029 apn=$apn bb=$bb fv=$fv%}) } else={
            :local lo 2400; :local hi 2500
            :if ($bb = "5") do={ :set lo 5150; :set hi 5900 }
            :if ($bb = "6") do={ :set lo 5925; :set hi 7125 }
            :local fl [$pinF $fv]
            :local wn [$pinW $fv ($cfmWifi->"channels"->$bb->"width")]
            :if ($bb = "2" and $wn > 40) do={ :set ($err->[:len $err]) ({%CHW030 apn=$apn fv=$fv%}) }
            :foreach f in=[:toarray $fl] do={
              :local n [:tonum $f]
              :if ($n < $lo or $n > $hi) do={ :set ($err->[:len $err]) ({%CHW031 apn=$apn bb=$bb n=$n lo=$lo hi=$hi%}) } else={
                # EU (DW3.8): 5470-5725 MHz - a block must not reach beyond 5725 (80 MHz on 132-144 = 5650-5730)
                :if ($bb = "5") do={
                  :local bl [$block5 $n $wn]
                  :if (($bl->0) < 5725 and ($bl->1) > 5725) do={
                    :local t ({%CHW032 apn=$apn fv=$fv n=$n wn=$wn bl=($bl->0) bl2=($bl->1)%})
                    :if ([:typeof [:find $fl ","]] = "num") do={ :set ($warn->[:len $warn]) ({%CHW033 t=$t%}) } else={ :set ($err->[:len $err]) ({%CHW034 t=$t%}) }
                  }
                  # DFS (DW3.10): block with more CAC than dfs allows - RouterOS avoids it (skip-dfs-channels)
                  :local ev [:tostr ($cfmWifi->"dfs"->$apn)]
                  :if ([:len $ev] = 0) do={ :set ev [:tostr ($cfmWifi->"channels"->"5"->"dfs")] }
                  :local cls 0
                  :if (($bl->1) > 5250 and ($bl->0) < 5725) do={ :set cls 1 }
                  :if ($cls = 1 and ($bl->0) < 5650 and ($bl->1) > 5600) do={ :set cls 2 }
                  :if (($ev = "no-cac" and $cls > 0) or ($ev = "1min-cac" and $cls = 2)) do={
                    :local t ({%CHW035 apn=$apn fv=$fv n=$n wn=$wn bl=($bl->0) bl2=($bl->1)%})
                    :if ($cls = 2) do={ :set t ({%CHW036 t=$t%}) } else={ :set t ($t . " (DFS)") }
                    :set t ({%CHW037 t=$t ev=$ev%})
                    :if ([:typeof [:find $fl ","]] = "num") do={ :set ($warn->[:len $warn]) ({%CHW039 t=$t%}) } else={ :set ($err->[:len $err]) ({%CHW038 t=$t apn=$apn%}) }
                  }
                }
              }
            }
          }
        }
      }
    }
    :if ($noff > 0 and $noff >= [:len ($cfmWifi->"channels")]) do={ :set ($warn->[:len $warn]) ({%CHW040 apn=$apn%}) }
  }
  # DFS (DW3.10): dfs = highest CAC allowed (no-cac | 1min-cac | 10min-cac), under channels only for 5 GHz, per AP as a
  # map of its own without a band
  :local dfsV ({"no-cac"=1;"1min-cac"=1;"10min-cac"=1})
  :foreach bb,c in=($cfmWifi->"channels") do={
    :local dv [:tostr ($c->"dfs")]
    :if ([:len $dv] > 0) do={
      :if ($bb != "5") do={ :set ($err->[:len $err]) ({%CHW041 bb=$bb%}) }
      :if ([:typeof ($dfsV->$dv)] = "nothing") do={ :set ($err->[:len $err]) ({%CHW042 bb=$bb dv=$dv%}) }
    }
  }
  :local gdfs [:tostr ($cfmWifi->"channels"->"5"->"dfs")]
  :local has5 ([:typeof ($cfmWifi->"channels"->"5")] = "array")
  :foreach apn,dv in=($cfmWifi->"dfs") do={
    :if ([:typeof ($inv->$apn)] != "array") do={ :set ($warn->[:len $warn]) ({%CHW043 apn=$apn%}) } else={
      :if ([:typeof ($radio->$apn)] = "nothing") do={ :set ($warn->[:len $warn]) ({%CHW044 apn=$apn%}) }
    }
    :if ([:typeof $dv] = "array") do={ :set ($err->[:len $err]) ({%CHW045 apn=$apn apn2=$apn%}) } else={
      :if ([:typeof ($dfsV->[:tostr $dv])] = "nothing") do={ :set ($err->[:len $err]) ({%CHW046 apn=$apn dv=[:tostr $dv]%}) }
    }
    :if (!$has5) do={ :set ($warn->[:len $warn]) ({%CHW047 apn=$apn%}) }
  }
  # Weather radar on APs with local fallback (role ap): 10 min CAC every time they are provisioned again and in the
  # fallback. Only with an explicit value (per AP or under channels), not with the RouterOS default without a value
  :if ($has5) do={
    :local wl ""
    :foreach n,d in=$inv do={
      :if (("," . [:tostr ($d->"role")] . ",") ~ ",ap,") do={
        :local ev [:tostr ($cfmWifi->"dfs"->$n)]
        :if ([:len $ev] = 0) do={ :set ev $gdfs }
        :if ($ev = "10min-cac" and [:tostr ($cfmWifi->"radios"->$n->"5")] != "off") do={ :if ([:len $wl] > 0) do={ :set wl ($wl . ", ") }; :set wl ($wl . $n) }
      }
    }
    :if ([:len $wl] > 0) do={ :set ($warn->[:len $warn]) ({%CHW048 wl=$wl%}) }
  }
  # Wi-Fi 7 per AP (DW3.11): "be"={"<AP>"="5,6"} - known APs, bands from channels and not off
  :foreach apn,bl in=($cfmWifi->"be") do={
    :if ([:typeof ($inv->$apn)] != "array") do={ :set ($warn->[:len $warn]) ({%CHW049 apn=$apn%}) } else={
      :if ([:typeof ($radio->$apn)] = "nothing") do={ :set ($warn->[:len $warn]) ({%CHW050 apn=$apn%}) }
    }
    :if ([:typeof $bl] = "array" or [:len [:tostr $bl]] = 0) do={ :set ($err->[:len $err]) ({%CHW051 apn=$apn apn2=$apn%}) } else={
      :foreach bb in=[:toarray [:tostr $bl]] do={
        :if ([:typeof ($cfmWifi->"channels"->[:tostr $bb])] != "array") do={ :set ($err->[:len $err]) ({%CHW052 apn=$apn bb=[:tostr $bb]%}) } else={
          :if ([:tostr ($cfmWifi->"radios"->$apn->[:tostr $bb])] = "off") do={ :set ($warn->[:len $warn]) ({%CHW053 apn=$apn bb=[:tostr $bb]%}) }
        }
      }
    }
  }
  # Transmit power per AP and band (TODO 72, DW3.7): known APs, bands from channels, whole dBm 1-30
  :foreach apn,tp in=($cfmWifi->"txPower") do={
    :if ([:typeof ($inv->$apn)] != "array") do={ :set ($warn->[:len $warn]) ({%CHW054 apn=$apn%}) } else={
      :if ([:typeof ($radio->$apn)] = "nothing") do={ :set ($warn->[:len $warn]) ({%CHW055 apn=$apn%}) }
    }
    :if ([:typeof $tp] != "array") do={ :set ($err->[:len $err]) ({%CHW056 apn=$apn%}) } else={
      :foreach bb,v in=$tp do={
        :if ([:typeof ($cfmWifi->"channels"->$bb)] != "array") do={ :set ($err->[:len $err]) ({%CHW057 apn=$apn bb=$bb%}) }
        :local n [:tonum $v]
        :if ([:typeof $n] != "num" or $n < 1 or $n > 30 or [:tostr $n] != [:tostr $v]) do={ :set ($err->[:len $err]) ({%CHW058 apn=$apn bb=$bb v=[:tostr $v]%}) }
        :if ([:tostr ($cfmWifi->"radios"->$apn->$bb)] = "off") do={ :set ($warn->[:len $warn]) ({%CHW059 apn=$apn bb=$bb%}) }
      }
    }
  }
  # Other radio networks in the 2.4 GHz band (TODO 51): type, channel, near, weight; a pin on 2.4 GHz that covers a
  # Zigbee/Thread network with a fixed channel (up to 9 MHz off the center) on an AP from near (without near on every
  # AP) -> warning. Without the helpers from mgr-scan ($cfmRelease checks with the old manager modules)
  :local o154 ({})
  :foreach k,e in=($cfmWifi->"others") do={
    :local t [:tostr ($e->"type")]
    :if ([:typeof $e] != "array" or !($t ~ "^(zigbee|thread|milight-rgbw|milight-cct|milight-rgbcct|ble|bt)\$")) do={
      :set ($err->[:len $err]) ({%CHW060 k=$k t=$t%})
    } else={
      :local ch [:tostr ($e->"ch")]
      :if ($t = "zigbee" or $t = "thread") do={
        :local c [:tonum $ch]
        :if ([:typeof $c] = "num") do={
          :if ($c < 11 or $c > 26) do={ :set ($err->[:len $err]) ({%CHW061 k=$k ch=$ch%}) } else={
            :foreach ok,oc in=$o154 do={ :if ($oc = $c) do={ :set ($warn->[:len $warn]) ({%CHW062 k=$k ok=$ok c=$c%}) } }
            :set ($o154->$k) $c
          }
        } else={
          :if ([:len $ch] > 0 and $ch != "auto") do={ :set ($err->[:len $err]) ({%CHW063 k=$k ch=$ch%}) }
        }
      } else={
        :if ([:len $ch] > 0) do={ :set ($warn->[:len $warn]) ({%CHW064 k=$k t=$t%}) }
      }
      # Energy per channel at the coordinator (TODO 51): {"11"=-82;...}, channel 11-26, integer -100..100 (dBm or
      # percent)
      :local en ($e->"energy")
      :if ([:typeof $en] != "nothing") do={
        :if ($t != "zigbee" and $t != "thread") do={ :set ($warn->[:len $warn]) ({%CHW088 k=$k t=$t%}) } else={
          :local bad ([:typeof $en] != "array")
          :if (!$bad) do={
            :foreach ek,ev in=$en do={
              :local ec [:tonum $ek]
              :local vv [:tonum $ev]
              :if ([:typeof $ec] != "num" or [:typeof $vv] != "num") do={ :set bad true } else={
                :if ($ec < 11 or $ec > 26 or $vv < -100 or $vv > 100) do={ :set bad true }
              }
            }
          }
          :if ($bad) do={ :set ($err->[:len $err]) ({%CHW089 k=$k%}) }
        }
      }
      :local w [:tostr ($e->"w")]
      :if ([:len $w] > 0) do={
        :local wn [:tonum $w]
        :if ([:typeof $wn] != "num" or $wn < 1 or $wn > 200) do={ :set ($err->[:len $err]) ({%CHW065 k=$k w=$w%}) }
      }
      :foreach apn in=[:toarray [:tostr ($e->"near")]] do={
        :if ([:typeof ($inv->$apn)] != "array") do={ :set ($warn->[:len $warn]) ({%CHW066 k=$k apn=$apn%}) } else={
          :if ([:typeof ($radio->$apn)] = "nothing") do={ :set ($warn->[:len $warn]) ({%CHW067 k=$k apn=$apn%}) }
        }
      }
    }
  }
  :foreach k,c in=$o154 do={
    :local fz (2405 + (5 * ($c - 11)))
    :local nr [:tostr ($cfmWifi->"others"->$k->"near")]
    :foreach apn,pins in=($cfmWifi->"radios") do={
      # Pin or pool of this AP (DW3.7): every frequency of the list
      :if ([:len $nr] = 0 or [:typeof [:find ("," . $nr . ",") ("," . $apn . ",")]] != "nil") do={
        :foreach f in=[:toarray [$pinF ($pins->"2")]] do={
          :local pf [:tonum $f]
          :if ([:typeof $pf] = "num") do={
            :local d ($pf - $fz)
            :if ($d < 0) do={ :set d (0 - $d) }
            :if ($d <= 9) do={ :set ($warn->[:len $warn]) ({%CHW068 apn=$apn pf=$pf k=$k type=[:tostr ($cfmWifi->"others"->$k->"type")] c=$c fz=$fz%}) }
          }
        }
      }
    }
  }
  # Steering per band and minimum signal (TODO 39): thresholds in dBm, the band has to exist
  :foreach bb,st in=($cfmWifi->"steer") do={
    :if ([:typeof ($cfmWifi->"channels"->$bb)] != "array") do={ :set ($err->[:len $err]) ({%CHW069 bb=$bb%}) }
    :local hasDr ([:len [:tostr ($st->"drop")]] > 0)
    # threshold (steering) or drop (disconnect threshold, TODO 61, DW2.5) - one of the two
    :if ([:len [:tostr ($st->"threshold")]] > 0 or !$hasDr) do={
      :local th [:tonum ($st->"threshold")]
      :if ([:typeof $th] != "num" or $th > -40 or $th < -100) do={ :set ($err->[:len $err]) ({%CHW070 bb=$bb threshold=[:tostr ($st->"threshold")]%}) }
    }
    :foreach f in={"drop";"join"} do={
      :if ([:len [:tostr ($st->$f)]] > 0) do={
        :local v [:tonum ($st->$f)]
        :if ([:typeof $v] != "num" or $v > -40 or $v < -100) do={ :set ($err->[:len $err]) ({%CHW071 bb=$bb f=$f f2=[:tostr ($st->$f)]%}) }
      }
    }
    :if (!$hasDr and ([:len [:tostr ($st->"join")]] > 0 or [:len [:tostr ($st->"hold")]] > 0)) do={ :set ($err->[:len $err]) ({%CHW072 bb=$bb%}) }
    :if ([:len [:tostr ($st->"hold")]] > 0 and !([:tostr ($st->"hold")] ~ "^([0-9]+[wdhms])+\$")) do={ :set ($err->[:len $err]) ({%CHW073 bb=$bb hold=[:tostr ($st->"hold")]%}) }
    :if ($hasDr) do={
      :local dr [:tonum ($st->"drop")]
      :local jn $dr
      :if ([:len [:tostr ($st->"join")]] > 0) do={ :set jn [:tonum ($st->"join")] }
      :if ([:typeof $jn] = "num" and [:typeof $dr] = "num") do={
        :if ($jn < $dr) do={ :set ($err->[:len $err]) ({%CHW074 bb=$bb jn=$jn dr=$dr%}) }
        :if ($jn = $dr) do={ :set ($warn->[:len $warn]) ({%CHW075 bb=$bb%}) }
      }
      # isolated VLANs (DP3.1) stay excluded: their datapath already adds to cfm-iso
      :foreach k,s in=($cfmWifi->"ssids") do={
        :if ([:tostr ($cfmVlans->[:tostr ($s->"vlan")]->"isolate")] = "yes" and ($k = [:tostr ($cfmWifi->"master")] or (("," . ($s->"bands") . ",") ~ ("," . $bb . ",")))) do={
          :set ($warn->[:len $warn]) ({%CHW076 bb=$bb k=$k vlan=[:tostr ($s->"vlan")]%})
        }
      }
    }
  }
  :if ([:len [:tostr ($cfmWifi->"minSignal")]] > 0) do={
    :local ms [:tonum ($cfmWifi->"minSignal")]
    :if ([:typeof $ms] != "num" or $ms > -40 or $ms < -100) do={ :set ($err->[:len $err]) ({%CHW077 minSignal=[:tostr ($cfmWifi->"minSignal")]%}) }
    # The rules of the disconnect threshold (wcut) come before wacl:min and cover every signal: on bands with drop, join
    # applies at login, minSignal only reaches isolated SSIDs there (DP3.1) - hardware 2026-11-19 (TODO 96)
    :local jl ""
    :local fb ""
    :foreach bb,c in=($cfmWifi->"channels") do={
      :local st ($cfmWifi->"steer"->$bb)
      :if ([:typeof $st] = "array" and [:len [:tostr ($st->"drop")]] > 0) do={
        :local jn [:tostr ($st->"join")]
        :if ([:len $jn] = 0) do={ :set jn [:tostr ($st->"drop")] }
        :set jl ($jl . ", " . $bb . " join " . $jn)
      } else={ :set fb ($fb . "," . $bb) }
    }
    :if ([:typeof $ms] = "num" and [:len $jl] > 0) do={
      :local wo {%CHW078%}
      :if ([:len $fb] > 0) do={ :set wo ({%CHW079 fb=[:pick $fb 1 [:len $fb]]%}) }
      :set ($note->[:len $note]) ({%CHW080 ms=$ms wo=$wo jl=[:pick $jl 2 [:len $jl]]%})
    }
  }
  # Fallback of further SSIDs (TODO 40a): the master SSID always has it
  :foreach k,s in=($cfmWifi->"ssids") do={
    :if ([:tostr ($s->"fallback")] = "yes" and $k = [:tostr ($cfmWifi->"master")]) do={ :set ($warn->[:len $warn]) ({%CHW081 k=$k%}) }
    :if ([:len [:tostr ($s->"fallback")]] > 0 and !([:tostr ($s->"fallback")] ~ "^(yes|no)\$")) do={ :set ($err->[:len $err]) ({%CHW082 k=$k%}) }
    # The switch (DW4.1) lives on the CAPsMAN - in the fallback the AP knows nothing about it (DW1.12)
    :if ([:tostr ($s->"fallback")] = "yes" and [:len [:tostr ($s->"switch")]] > 0) do={ :set ($warn->[:len $warn]) ({%CHW083 k=$k%}) }
  }
  # Pool 5 GHz (DW3.8, TODO 90): RouterOS chooses the width up to the maximum from width - a block beyond 5725 MHz (end
  # of the band 5470-5725, EU) is then possible and was chosen (80 MHz on 132-144, hardware 2026-11-17)
  :local c5 ($cfmWifi->"channels"->"5")
  :if ([:typeof $c5] = "array") do={
    :local w5 [$pinW "" ($c5->"width")]
    :local over ""
    :foreach f in=[:toarray [:tostr ($c5->"freq")]] do={
      :local n [:tonum $f]
      :if ([:typeof $n] = "num") do={
        :local bl [$block5 $n $w5]
        :if (($bl->0) < 5725 and ($bl->1) > 5725) do={ :set over ($over . "," . $n) }
      }
    }
    :if ([:len $over] > 0) do={ :set ($warn->[:len $warn]) ({%CHW084 over=[:pick $over 1 [:len $over]] w5=$w5%}) }
  }
  # DFS (TODO 87): channels 5260-5720 MHz in the pool or in radios - intended but with a side effect -> note
  :local dfs do={
    :local r ""
    :foreach f in=[:toarray [:tostr $1]] do={
      :local n [:tonum $f]
      :if ([:typeof $n] = "num" and $n > 5250 and $n < 5730) do={ :set r ($r . "," . $n) }
    }
    :if ([:len $r] > 0) do={ :set r [:pick $r 1 [:len $r]] }
    :return $r
  }
  # dfs=no-cac (DW3.10): RouterOS avoids the DFS channels, no note (pins, however, are reported by the check above)
  :local dc ""
  :if ($gdfs != "no-cac") do={ :set dc [$dfs ($cfmWifi->"channels"->"5"->"freq")] }
  :local da ""
  :foreach apn,pins in=($cfmWifi->"radios") do={
    :local ev [:tostr ($cfmWifi->"dfs"->$apn)]
    :if ([:len $ev] = 0) do={ :set ev $gdfs }
    :if ($ev != "no-cac" and [:typeof $pins] = "array" and [:len [$dfs [$pinF ($pins->"5")]]] > 0) do={ :set da ($da . ", " . $apn . " " . [$dfs [$pinF ($pins->"5")]]) }
  }
  :if ([:len $dc] > 0 or [:len $da] > 0) do={
    :local s {%CHW085%}
    :if ([:len $dc] > 0) do={ :set s ({%CHW086 s=$s dc=$dc%}) }
    :if ([:len $da] > 0) do={ :if ([:len $dc] > 0) do={ :set s ($s . "; ") }; :set s ($s . "radios " . [:pick $da 2 [:len $da]]) }
    :set ($note->[:len $note]) ({%CHW087 s=$s%})
  }
  :return ({"err"=$err;"warn"=$warn;"note"=$note})
}
