# ============================================================
# cfm lib/mgr-checkw.rsc – Manager-Funktionen: WLAN-Teil der inhaltlichen Prüfung
#   $cfmCheckWifi inv=<inventar>   prüft wifi.rsc (SSIDs, 6 GHz, PPSK, Pinning/Pools/txPower, andere Funknetze,
#                                  Steering, Fallback, DFS) -> {"err"={..};"warn"={..};"note"={..}}
#   Aufruf nur aus $cfmCheck (lib/mgr-check.rsc), nachdem der die Daten geladen hat. Eigene Datei,
#   weil /file get nur ca. 60 KB liest (TODO 73, DM1.1); $cfmCheck lädt sie aus demselben Stand nach.
# ============================================================

:global cfmCheckWifi do={
  :global cfmWifi; :global cfmVlans; :global cfmProfiles; :global cfmVaultGet
  :local err ({}); :local warn ({}); :local note ({})
  # Geräte mit Radios im WLAN: Rolle ap oder capsman, dazu die CAPsMAN-Geräte nach $cfmCapsmen (ohne Gerät mit
  # Rolle capsman der Manager, der mit capsmanRadios mitfunkt; TODO 95)
  :global cfmCapsmen
  :local radio ({})
  :foreach n,d in=$inv do={ :if (("," . [:tostr ($d->"role")] . ",") ~ ",(ap|capsman),") do={ :set ($radio->$n) 1 } }
  :foreach c in=[$cfmCapsmen $inv] do={ :set ($radio->[:tostr ($c->"n")]) 1 }
  # Liegt VLAN v in der Spezifikation ("*", Zonen, VIDs, "!x")? (wie in $cfmCheck)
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

  # Kanalangabe je AP (DW3.8): "5500", "5180,5200" oder mit Breite "5500/80" -> Frequenzen ohne Breite
  :local pinF do={
    :local v [:tostr $1]
    :local sl [:find $v "/"]
    :if ([:typeof $sl] = "num") do={ :return [:pick $v 0 $sl] }
    :return $v
  }
  # Breite in MHz: aus "/<Breite>", sonst die größte aus width in channels ("20/40/80mhz" -> 80)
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
  # belegter Block eines 5-GHz-Kanals (Primärfrequenz $1, Breite $2 in MHz) -> {unten;oben} in MHz; Raster der Blöcke
  # ab Kanal 36 bzw. 149 (40 MHz: 36+40, 44+48 …; 80 MHz: 36-48, 52-64, 100-112, 116-128, 132-144, 149-161)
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

  # WLAN
  :foreach k,s in=($cfmWifi->"ssids") do={
    :local vv [:tostr ($s->"vlan")]
    :if ([:len $vv] > 0 and [:typeof ($cfmVlans->$vv)] != "array") do={ :set ($err->[:len $err]) ({%CHW001 k=$k vv=$vv%}) }
    :if ($k = "cap") do={ :set ($err->[:len $err]) {%CHW002%} }
    # schaltbare SSID (DW4.1): nicht die Master-SSID, Schlüssel wird Teil eines Variablennamens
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
    # nur PPSK-Passphrasen (DW2.2): keine gemeinsame Passphrase, also auch kein psk.<SSID>
    :local po [:tostr ($s->"ppskOnly")]
    :if ([:len $po] > 0 and $po != "yes" and $po != "no") do={ :set ($err->[:len $err]) ({%CHW009 k=$k%}) }
    :if ($po = "yes") do={
      :if ([:len ($cfmWifi->"ppsk"->$k)] = 0) do={ :set ($err->[:len $err]) ({%CHW010 k=$k%}) }
      :if ($k = [:tostr ($cfmWifi->"master")]) do={ :set ($err->[:len $err]) ({%CHW011 k=$k%}) }
    } else={
      :if ([:len [$cfmVaultGet ("psk." . $k)]] = 0) do={ :set ($warn->[:len $warn]) ({%CHW012 k=$k%}) }
    }
  }
  # 6 GHz verlangt WPA3 mit PMF (kein WPA2-Übergang): Security je Band im Kanal-Eintrag (sec/pmf)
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
  # MLO je SSID (DW2.3.1): wie $cfmMloOf in lib/lib-wifi.rsc, hier selbst gerechnet (der Prüfer läuft auch vor dem
  # ersten Apply einer neuen lib-wifi). RouterOS nimmt je Provisioning-Regel nur die Master-SSID oder alle SSIDs ins
  # MLD, und es gibt nur ein mld-datapath je CAP (VLAN der Master-SSID)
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
  # PPSK (Multi-Passphrase, DW2.2): nur WPA2-PSK, VLAN vorhanden und auf den AP-Uplinks (trunk-ap)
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
      :if ([:len [$cfmVaultGet ("ppsk." . $k . "." . $e)]] = 0) do={ :set ($warn->[:len $warn]) ({%CHW024 k=$k e=$e%}) }
    }
  }
  # PPSK: Das WLAN-Interface filtert alle Clients einer SSID gleich - Gruppen anders isoliert als die SSID
  :foreach k,ents in=($cfmWifi->"ppsk") do={
    :local sv [:tostr ($cfmWifi->"ssids"->$k->"vlan")]
    :local si ([:tostr ($cfmVlans->$sv->"isolate")] = "yes")
    :foreach e,o in=$ents do={
      :local gv [:tostr ($o->"vlan")]
      :if (([:tostr ($cfmVlans->$gv->"isolate")] = "yes") != $si) do={ :set ($warn->[:len $warn]) ({%CHW025 k=$k e=$e gv=$gv sv=$sv%}) }
    }
  }
  # Kanal-Pinning (radios): bekannte APs, bekannte Bänder
  :foreach apn,pins in=($cfmWifi->"radios") do={
    :if ([:typeof ($inv->$apn)] != "array") do={ :set ($warn->[:len $warn]) ({%CHW026 apn=$apn%}) } else={
      :if ([:typeof ($radio->$apn)] = "nothing") do={ :set ($warn->[:len $warn]) ({%CHW027 apn=$apn%}) }
    }
    # Wert je Band (DW3.7): Frequenz, Liste (Pool dieses AP) oder "off"; Frequenzen im Bereich des Bands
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
                # EU (DW3.8): 5470-5725 MHz - ein Block darf nicht über 5725 reichen (80 MHz auf 132-144 = 5650-5730)
                :if ($bb = "5") do={
                  :local bl [$block5 $n $wn]
                  :if (($bl->0) < 5725 and ($bl->1) > 5725) do={
                    :local t ({%CHW032 apn=$apn fv=$fv n=$n wn=$wn bl=($bl->0) bl2=($bl->1)%})
                    :if ([:typeof [:find $fl ","]] = "num") do={ :set ($warn->[:len $warn]) ({%CHW033 t=$t%}) } else={ :set ($err->[:len $err]) ({%CHW034 t=$t%}) }
                  }
                  # DFS (DW3.10): Block mit mehr CAC als dfs erlaubt - RouterOS meidet ihn (skip-dfs-channels)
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
  # DFS (DW3.10): dfs = höchste erlaubte CAC (no-cac | 1min-cac | 10min-cac), unter channels nur bei 5 GHz, je AP als
  # eigene Map ohne Band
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
  # Wetterradar an APs mit lokalem Fallback (Rolle ap): 10 min CAC bei jedem Neuprovisionieren und im Fallback.
  # Nur bei ausdrücklichem Wert (je AP oder unter channels), nicht beim RouterOS-Standard ohne Angabe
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
  # Wi-Fi 7 je AP (DW3.11): "be"={"<AP>"="5,6"} - bekannte APs, Bänder aus channels und nicht off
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
  # Sendeleistung je AP und Band (TODO 72, DW3.7): bekannte APs, Bänder aus channels, ganze dBm 1-30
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
  # Andere Funknetze im 2,4-GHz-Band (TODO 51): Typ, Kanal, near, Gewicht; ein Pin auf 2,4 GHz, der
  # ein Zigbee-/Thread-Netz mit festem Kanal überdeckt (bis 9 MHz neben der Mitte), an einem AP aus
  # near (ohne near an jedem AP) -> Warnung. Ohne die Helfer aus mgr-scan ($cfmRelease prüft mit den
  # alten Manager-Modulen)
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
      # Energie je Kanal am Koordinator (TODO 51): {"11"=-82;...}, Kanal 11-26, ganze Zahl -100..100 (dBm oder Prozent)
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
      # Pin oder Pool dieses AP (DW3.7): jede Frequenz der Liste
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
  # Steering je Band und Mindestsignal (TODO 39): Schwellen in dBm, Band muss es geben
  :foreach bb,st in=($cfmWifi->"steer") do={
    :if ([:typeof ($cfmWifi->"channels"->$bb)] != "array") do={ :set ($err->[:len $err]) ({%CHW069 bb=$bb%}) }
    :local hasDr ([:len [:tostr ($st->"drop")]] > 0)
    # threshold (Steering) oder drop (Trennschwelle, TODO 61, DW2.5) - eines von beiden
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
      # isolierte VLANs (DP3.1) bleiben ausgenommen: ihr datapath trägt schon in cfm-iso ein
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
    # Die Regeln der Trennschwelle (wcut) stehen vor wacl:min und decken jedes Signal ab: Auf Bändern mit drop gilt
    # bei der Anmeldung join, minSignal erreicht dort nur isolierte SSIDs (DP3.1) - Hardware 2026-11-19 (TODO 96)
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
  # Fallback weiterer SSIDs (TODO 40a): die Master-SSID hat ihn immer
  :foreach k,s in=($cfmWifi->"ssids") do={
    :if ([:tostr ($s->"fallback")] = "yes" and $k = [:tostr ($cfmWifi->"master")]) do={ :set ($warn->[:len $warn]) ({%CHW081 k=$k%}) }
    :if ([:len [:tostr ($s->"fallback")]] > 0 and !([:tostr ($s->"fallback")] ~ "^(yes|no)\$")) do={ :set ($err->[:len $err]) ({%CHW082 k=$k%}) }
    # Der Schalter (DW4.1) lebt auf dem CAPsMAN - im Fallback weiß der AP nichts davon (DW1.12)
    :if ([:tostr ($s->"fallback")] = "yes" and [:len [:tostr ($s->"switch")]] > 0) do={ :set ($warn->[:len $warn]) ({%CHW083 k=$k%}) }
  }
  # Pool 5 GHz (DW3.8, TODO 90): RouterOS wählt die Breite bis zum Höchstwert aus width - ein Block über 5725 MHz
  # (Ende des Bands 5470-5725, EU) ist dann möglich und wurde gewählt (80 MHz auf 132-144, Hardware 2026-11-17)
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
  # DFS (TODO 87): Kanäle 5260-5720 MHz im Pool oder in radios - gewollt, aber mit Nebenwirkung -> Hinweis
  :local dfs do={
    :local r ""
    :foreach f in=[:toarray [:tostr $1]] do={
      :local n [:tonum $f]
      :if ([:typeof $n] = "num" and $n > 5250 and $n < 5730) do={ :set r ($r . "," . $n) }
    }
    :if ([:len $r] > 0) do={ :set r [:pick $r 1 [:len $r]] }
    :return $r
  }
  # dfs=no-cac (DW3.10): RouterOS meidet die DFS-Kanäle, kein Hinweis (Pins dagegen meldet die Prüfung oben)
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
