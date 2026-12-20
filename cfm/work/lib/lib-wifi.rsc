# ============================================================
# cfm lib/lib-wifi.rsc – WLAN-Teil der Reconciler-Bibliothek (Geräteseite, DG4.3)
# Nur im Manifest der Rollen ap, capsman und manager ($cfmManifests); der Agent importiert sie
# direkt nach lib/lib.rsc. Switches, Router und der Backup-Manager laden sie nicht. Die Bausteine
# ($cfmEnsure, $cfmBlock, $cfmSet …) und $cfmIsCapsman (braucht auch base) stehen in lib/lib.rsc;
# deren Syntaxfallen gelten hier ebenso.
# ============================================================

:global cfmDfsSkip do={
  # dfs (DW3.10, höchste erlaubte CAC) -> skip-dfs-channels von RouterOS (meidet, was darüber liegt);
  # ohne Angabe RouterOS-Standard (alle DFS-Kanäle)
  :local v [:tostr $1]
  :if ($v = "no-cac") do={ :return "all" }
  :if ($v = "1min-cac") do={ :return "10min-cac" }
  :return "disabled"
}
# MLO je SSID (DW2.3.1): {"<SSID-Schlüssel>"=true|false} aus "mlo" im ssids-Eintrag ("enabled"/"disabled"), sonst aus
# dem globalen "mlo" (Standard disabled): Master an bei master/all/auto, weitere SSIDs nur bei all/auto. RouterOS kann je
# Provisioning-Regel nur die Master-SSID (multi-link-mode=master) oder alle (all) ins MLD nehmen - welche Kombination
# erlaubt ist, prüft $cfmCheck; $cfmMloMode liefert den Wert für eine Regel mit diesen Slave-Schlüsseln.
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
  # gemischt: nur die Master-SSID ($cfmCheck meldet den Fehler); alle: auto, wenn global so gewünscht
  :if ($en < [:len $sk]) do={ :return "master" }
  :if ([:tostr ($w->"mlo")] = "auto") do={ :return "auto" }
  :return "all"
}

# WLAN-Profile aus wifi.rsc (DW1.5/DW1.6), gemeinsam für den CAPsMAN und den lokalen Fallback der APs:
# Steering, Kanal-Pools, je SSID Security (Passphrase nur per Secret-Push), Datapath (Bridge + VLAN)
# und Konfiguration, PPSK-Einträge, dazu je Band die Master-Konfiguration mit dem Kanal.
#  ohne ap    CAPsMAN: cfm-m<Band>, je gepinntem AP cfm-m<Band>-<AP> -> Liste der Provisioning-Regeln
#  ap=<Name>  lokal auf dem AP: cfm-l<Band> mit dem Pin dieses APs bzw. dem Pool -> {Band=Konfiguration}
:global cfmSsidState do={
  # Schaltbare SSID (DW4.1): Zustand "on"/"off" aus <cfm>/ssid-<key>.txt auf dem CAPsMAN (schreiben die
  # Skripte cfm-ssid-<key>-on/-off), ohne Datei der Grundzustand aus wifi.rsc ("switch")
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
  # Steering je Band (TODO 39, DW2.4): Liegt ein Client länger als "after" unter "threshold" (dBm), schickt
  # der AP ihm unaufgefordert BSS-Transition-Requests (802.11v, RouterOS >= 7.21) mit den Nachbar-APs
  # derselben SSID; "kick" trennt ihn, wenn er danach immer noch bleibt (leer = nie trennen).
  # Eigenes Profil cfm-steer-<Band>g, die Konfigurationen dieses Bands zeigen darauf.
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
  # Mindestsignal bei der Anmeldung (TODO 39): schwächere Clients weist der AP ab. Ein Wert für alle
  # Bänder; je Band gibt es die Trennschwelle (unten).
  :local msg [:tostr ($w->"minSignal")]
  :if ([:len $msg] > 0) do={
    $cfmEnsure m="/interface/wifi/access-list" k="wacl:min" p=({"signal-range"=("-120.." . ([:tonum $msg] - 1));"action"="reject"})
  }
  # Trennschwelle je Band (TODO 61, DW2.5): "drop" im steer-Eintrag. Anders als der Kick des Steerings
  # trennt sie auch Clients mit FT (Befund 2026-10-22). Zwei Regeln je Band, in dieser Reihenfolge:
  # Anmeldung unter "join" (Standard = drop) abweisen, sonst annehmen und laufend prüfen - liegt der
  # Client länger als "hold" (Standard 0s) unter "drop", trennt ihn der AP. join über drop = Abstand,
  # sonst pendelt ein Client am Rand (getrennt, Sekunden später wieder angemeldet). Die Regeln zeigen
  # auf die Liste cfm-wifi-<Band>g, nicht auf Interfaces: Ein Verweis auf ein Interface zeigt nach dem
  # Neu-Provisionieren ins Leere, in die Liste trägt RouterOS die Interfaces über den datapath je Band
  # (unten) selbst ein. Isolierte VLANs (DP3.1) haben schon die Liste cfm-iso und bleiben ausgenommen.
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
  # Client-VLAN je MAC (TODO 65a, DW2.6): Eine Lease mit "wifi"="yes" in leases.rsc schickt dieses Gerät an
  # jeder SSID in das VLAN der Lease (z.B. ein Firmen-Laptop mit der Haupt-SSID ins Gäste-VLAN). Die
  # Einträge stehen vorn im Block wcut, vor dessen Regeln und wacl:min (die Access-List nimmt den ersten
  # passenden Eintrag; im selben Block bleibt die Reihenfolge auch, wenn wcut später erst entsteht). Sie
  # bilden die Grenzen je MAC nach und enden mit "annehmen mit VLAN": Fiele das Gerät bei schwachem Signal
  # durch, griffen die allgemeinen Regeln ohne vlan-id - es landete doch im VLAN der SSID.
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
  # Kanal-Pools: RouterOS wählt selbst und prüft nachts neu (reselect, DW2.2), DFS-Kanäle optional meiden
  :foreach b,c in=($w->"channels") do={
    :local cp ({"name"=("cfm-" . $b . "g");"band"=($c->"band");"frequency"=($c->"freq");"width"=($c->"width")})
    # als HH:MM:SS angeben: "03:00" liest RouterOS als 3 Minuten, der Vergleich schlüge jedes Mal fehl
    :local rs [:tostr ($w->"reselect")]
    :if ([:len $rs] = 5) do={ :set rs ($rs . ":00") }
    :if ([:len $rs] > 0) do={ :set ($cp->"reselect-time") $rs }
    # dfs (DW3.10) = höchste erlaubte CAC -> skip-dfs-channels (meidet, was darüber liegt)
    :global cfmDfsSkip
    :if ($b = "5") do={ :set ($cp->"skip-dfs-channels") [$cfmDfsSkip ($c->"dfs")] }
    $cfmEnsure m="/interface/wifi/channel" k=("wch:" . $b) n=({"name"=("cfm-" . $b . "g")}) p=$cp
  }
  # Security je Band (z.B. 6 GHz: nur WPA3 mit PMF required): Ein Kanal-Eintrag mit sec/ft/ftOverDs/pmf
  # überschreibt die Werte der SSIDs auf diesem Band -> eigenes Profil cfm-<SSID>-<Band>g (gleiche
  # Passphrase per Secret-Push), für Slave-SSIDs dazu eine eigene Konfiguration gleichen Namens
  :local bov ({})
  :foreach b,c in=($w->"channels") do={
    :foreach f in={"sec";"ft";"ftOverDs";"pmf"} do={ :if ([:len [:tostr ($c->$f)]] > 0) do={ :set ($bov->$b) 1 } }
  }
  # eigene Konfiguration je Band für weitere SSIDs: bei eigener Security (bov), eigenem Steering oder
  # Trennschwelle (eigener datapath)
  :local bcf ({})
  :foreach b,c in=($w->"channels") do={ :if ([:typeof ($bov->$b)] != "nothing" or ($stn->$b) != "cfm-steer" or [:typeof ($cut->$b)] != "nothing") do={ :set ($bcf->$b) 1 } }
  # datapath je Band der Master-SSID (Trennschwelle), sonst cfm-<Master>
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
    # PPSK (DW2.2): Multi-Passphrase-Gruppe = Name des Profils; entfällt PPSK, wird sie gelöst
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
    # Beim CAPsMAN gehen davon vlan-id und client-isolation an die CAPs; "bridge" gilt nur für
    # eigene Radios, die CAPs hängen ihre Radios selbst an die Bridge (Rolle ap, DW1.3)
    :local dpp ({"name"=$nm;"bridge"="bridge";"vlan-id"=($s->"vlan");"client-isolation"=($o->"isolation")})
    # Isoliertes VLAN (DP3.1): Client-Isolation an, Interfaces in die Liste cfm-iso (dort filtert die Bridge
    # des AP). Der CAPsMAN gibt interface-list nicht an die CAPs weiter (Hardware 2026-11-04): Dort tragen Rolle ap
    # und Agent die Interfaces selbst ein (DP3.1.1), lokale Datapaths (Fallback) haben die Liste ohnehin
    :local isoS ([:tostr ($cfmVlans->[:tostr ($s->"vlan")]->"isolate")] = "yes")
    :if ($isoS) do={ :set ($dpp->"client-isolation") "yes"; :set ($dpp->"interface-list") "cfm-iso" }
    $cfmEnsure m="/interface/wifi/datapath" k=("wdp:" . $k) n=({"name"=$nm}) p=$dpp
    :if (!$isoS and $cfmDry != true) do={
      :onerror e in={
        :local il [:tostr [/interface/wifi/datapath/get [find where name=$nm] interface-list]]
        :if ([:len $il] > 0 and $il != "none") do={ /interface/wifi/datapath/unset [find where name=$nm] interface-list; $cfmLog ({%WIF011 nm=$nm%}) }
      } do={}
    }
    # datapath je Band mit Trennschwelle: wie oben, dazu die Liste des Bands (nicht bei isolierten VLANs)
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
  # PPSK-Einträge: je Passphrase ein VLAN. Angelegt mit Zufallswert, die echte Passphrase kommt per
  # Secret-Push aus dem Vault (ppsk.<ssid>.<name>) – sie steht nie in Daten, Log oder Probelauf.
  :foreach k,ents in=($w->"ppsk") do={
    :foreach e,o in=$ents do={
      :local mp ({"group"=("cfm-" . $k);"vlan-id"=($o->"vlan");"isolation"="no"})
      :if ([:len [:tostr ($o->"isolation")]] > 0) do={ :set ($mp->"isolation") ($o->"isolation") }
      :if ([:len [:tostr ($o->"expires")]] > 0) do={ :set ($mp->"expires") ($o->"expires") }
      # Neuer Eintrag: Secret-Push anfordern (SV 0) - ein Push vor dem Release (Secret wie empfohlen vorher gesetzt)
      # fand den Eintrag noch nicht und wiederholt sich nicht (Hardware 2026-11-28: "wrong pass" bis $cfmSecretPush)
      :if ($cfmDry != true and [:len [/interface/wifi/security/multi-passphrase/find where comment=("cfm:mpp:" . $k . "." . $e)]] = 0) do={
        :onerror err in={ /ppp/secret/set [find where name="cfm:key"] comment="cfm-sys:key sv=0" } do={}
        $cfmLog ({%WIF012 k=$k e=$e%})
      }
      $cfmEnsure m="/interface/wifi/security/multi-passphrase" k=("mpp:" . $k . "." . $e) p=$mp a=({"passphrase"=[:rndstr length=40 from="abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"]})
    }
    # Normale Passphrase der SSID als Eintrag ohne vlan-id (VLAN der SSID): Mit multi-passphrase-group nimmt
    # RouterOS die passphrase des Profils nicht mehr an (Hardware 7.25, 2026-11-04). Wert aus dem Profil (dort
    # setzt ihn der Secret-Push); nur bei Abweichung setzen - jede Änderung trennt die Clients des Eintrags.
    # "ppskOnly"="yes" an der SSID: nur die PPSK-Passphrasen gelten, kein solcher Eintrag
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
  # Master-Konfiguration je Band (trägt den Kanal; Security und datapath des Bands, s.o.)
  :local ms ($w->"ssids"->$mk)
  :local msec ({})
  :foreach b,c in=($w->"channels") do={
    :set ($msec->$b) ("cfm-" . $mk)
    :if ([:typeof ($bov->$b)] != "nothing") do={ :set ($msec->$b) ("cfm-" . $mk . "-" . $b . "g") }
  }
  # Sendeleistung je AP und Band (TODO 72, DW3.7): tx = dBm am Anschluss (configuration.tx-power), leer = RouterOS
  # wählt (Landeslimit). antenna-gain wirkt nicht (CRS418, Pegelmessung 2026-11-16) - die EIRP-Grenze bei externen
  # Antennen hält der Wert selbst ein. Entfällt er, nimmt die Konfiguration ihn wieder heraus
  :local mcfg do={
    :global cfmEnsure; :global cfmDry; :global cfmLog
    :local p ({"name"=$name;"mode"="ap";"ssid"=($s->"ssid");"country"=$country;"security"=$sec;"datapath"=$dp;"steering"=$stg;"channel"=$ch})
    :if ([:len [:tostr $tx]] > 0) do={ :set ($p->"tx-power") [:tonum $tx] }
    $cfmEnsure m="/interface/wifi/configuration" k=("wcf:" . $key) n=({"name"=$name}) p=$p
    :if ([:len [:tostr $tx]] = 0 and $cfmDry != true) do={
      # eigene Variable: in "find where name=$name" läse RouterOS $name als Eigenschaft (träfe alle Einträge)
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
  # Kanal je AP: f = "5500", "5180,5200" oder mit Breite "5500/80" (DW3.8: 20/40/80/160 = höchstens so breit;
  # ohne "/" gilt width aus channels)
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
    # Wi-Fi 7 je AP (DW3.11): be auf den Bändern aus "be" (abwärtskompatibel zu a/n/ac/ax)
    :local bd ($c->"band")
    :if (("," . [:tostr ($w->"be"->$apn)] . ",") ~ ("," . $b . ",")) do={ :set bd ($b . "ghz-be") }
    :local cp ({"name"=$chn;"band"=$bd;"width"=$wd})
    # nur dfs je AP ohne Pin/Liste: Pool aus channels; ohne Pool wählt RouterOS aus allen Kanälen des Bands
    :if ([:len $fq] = 0) do={ :set fq [:tostr ($c->"freq")] }
    :if ([:len $fq] > 0) do={ :set ($cp->"frequency") $fq }
    # DFS je AP (DW3.10): eigener Wert aus dfs, sonst der des Bands - auch für Pins und Listen aus radios
    :if ($b = "5") do={
      :global cfmDfsSkip
      :local dv [:tostr ($w->"dfs"->$apn)]
      :if ([:len $dv] = 0) do={ :set dv [:tostr ($c->"dfs")] }
      :set ($cp->"skip-dfs-channels") [$cfmDfsSkip $dv]
    }
    $cfmEnsure m="/interface/wifi/channel" k=("wch:" . $b . "-" . $apn) n=({"name"=$chn}) p=$cp
    :return $chn
  }
  # radios je AP und Band (DW3.1, DW3.7, DW3.8): eine Frequenz (Pin), eine Liste (Pool dieses AP, RouterOS wählt
  # daraus), je mit "/<Breite>" (DW3.8), oder "off" (Band an diesem AP aus: keine Provisionierung, lokal Radio aus)
  :if ($loc) do={
    # {Band=Konfiguration}, "off" = Radio abschalten (die Konfiguration bleibt, damit sie nicht verwaist, solange
    # das Radio noch darauf zeigt)
    :local cf ({})
    :foreach b,c in=($w->"channels") do={
      :local chn ("cfm-" . $b . "g")
      :local f [:tostr ($w->"radios"->$ap->$b)]
      # dfs je AP ohne Pin (DW3.10): eigenes Kanal-Objekt mit dem Pool des Bands
      :local dv ($b = "5" and [:len [:tostr ($w->"dfs"->$ap)]] > 0)
      :local be (("," . [:tostr ($w->"be"->$ap)] . ",") ~ ("," . $b . ","))
      :if (([:len $f] > 0 and $f != "off") or ([:len $f] = 0 and ($dv or $be))) do={ :set chn [$pinch b=$b apn=$ap c=$c f=$f w=$w] }
      $mcfg key=("l" . $b) name=("cfm-l" . $b) s=$ms mk=$mk country=($w->"country") ch=$chn sec=($msec->$b) stg=($stn->$b) dp=($mdp->$b) tx=[:tostr ($w->"txPower"->$ap->$b)]
      :set ($cf->$b) ("cfm-l" . $b)
      :if ($f = "off") do={ :set ($cf->$b) "off" }
    }
    :return $cf
  }
  # CAPsMAN: APs mit eigener Einstellung (radios, txPower) vor den generischen Regeln - je Band eine eigene
  # Master-Konfiguration cfm-m<Band>-<AP>, bei "off" eine Regel ohne Provisionierung (action=none)
  :local rules ({})
  :local own ({})
  :foreach apn,x in=($w->"radios") do={ :set ($own->$apn) 1 }
  :foreach apn,x in=($w->"txPower") do={ :set ($own->$apn) 1 }
  :foreach apn,x in=($w->"dfs") do={ :set ($own->$apn) 1 }
  :foreach apn,x in=($w->"be") do={ :set ($own->$apn) 1 }
  # MLO-Schutz (TODO 48, Hardware 2026-11-29): Mit multi-link-mode an den eigenen Radios legte der CAPsMAN sie an
  # das statische, abgeschaltete Werks-MLD (mld1), sie blieben aus - für eigene Radios gibt es kein mld-datapath.
  # Bis das gelöst ist: mit MLO und capsmanRadios eigene Regeln für den CAPsMAN selbst, ohne MLO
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
      # Wi-Fi 7 (DW3.11): Regel nur für Radios mit be - ein AP ohne be fällt auf die generische Regel (ax) zurück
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
  # MLO (Wi-Fi 7): Standard aus - ein MLD bot bis 7.24 kein FT an ("MLO does not support Fast Transition"),
  # Clients im FT-Verbund mieden deshalb die Wi-Fi-7-APs; außerdem gibt es nur ein mld-datapath je CAP
  # (VLAN der Master-SSID), weitere SSIDs landeten per MLO dort. Je SSID (DW2.3.1): $cfmMloOf/$cfmMloMode
  # -> multi-link-mode je Regel (disabled, master = nur die Master-SSID, all/auto = alle SSIDs der Regel).
  # multi-link-mode kennt nicht jede RouterOS-Version: Probe gegen eine Regel, die es nicht gibt
  # ("no such item" = Parameter bekannt).
  :global cfmMloOf; :global cfmMloMode
  :local mlx [$cfmMloOf w=$w]
  :local mlOk true
  :onerror e in={
    :local f [:parse "/interface/wifi/provisioning/set *FFFFFF multi-link-mode=disabled"]
    $f
  } do={ :if ($e ~ "bad parameter") do={ :set mlOk false } }
  :local pl ({})
  # Schaltbare SSIDs (DW4.1): stehen seit DW4.2 immer in den Regeln, mit festen Interfaces (create-enabled);
  # geschaltet werden ihre Interfaces am CAPsMAN (Skripte cfm-ssid-<key>-on/-off, $cfmCapsmanOn).
  # cfmSsidSw = Menge der schaltbaren Schlüssel
  :global cfmSsidSw; :set cfmSsidSw ({})
  :foreach k,s in=($w->"ssids") do={
    :if ($k != $mk and [:len [:tostr ($s->"switch")]] > 0) do={ :set ($cfmSsidSw->$k) 1 }
  }
  :foreach r in=$rules do={
    :local b ($r->"b")
    :if (($r->"off") = true) do={
      # Band an diesem AP aus (DW3.7): Die Regel greift vor der generischen und provisioniert nichts
      :set ($pl->[:len $pl]) ({"action"="none";"supported-bands"=($w->"channels"->$b->"band");"identity-regexp"=($r->"re")})
    } else={
    :local sl ({})
    :local slk ({})
    # schaltbare SSIDs immer hinter den festen: so behalten die virtuellen Interfaces der übrigen ihre
    # Nummern (Home Assistant ordnet Clients nach Interfaces zu, Befund 2026-10-14)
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
    # Feste Interfaces (create-enabled, DW4.2): Anders als dynamische lassen sie sich einzeln ab- und
    # anschalten - eine SSID schaltet so, ohne alle Radios neu zu provisionieren. Interface-Namen aus
    # Identity und Band (z.B. ap1-2g) statt cap-wifiN - so ist in Registration-Tabelle und Monitoring der
    # AP erkennbar (DU2.1)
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

# Master-SSID ohne Passphrase (Profil neu angelegt: CAPsMAN nach einem Umzug, lokaler Fallback der
# APs)? Dann die Secrets als veraltet markieren – der Manager schiebt beim nächsten Tick alle PSKs aus
# dem Vault nach ($cfmSecretSync vergleicht die gemeldete Vault-Version). Nur die Master-SSID zählt:
# Fehlt für eine andere SSID die PSK im Vault, meldet das $cfmCheck. Liefert true, wenn sie fehlt.
:global cfmPskMissing do={
  :global cfmDry; :global cfmLog; :global cfmWifi
  :if ($cfmDry = true) do={ :return false }
  :local nm ("cfm-" . [:tostr ($cfmWifi->"master")])
  :local miss false
  :onerror e in={
    # samt der Profile je Band (cfm-<SSID>-<Band>g, z.B. 6 GHz)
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

# CAPsMAN rendern und einschalten (Rolle capsman bzw. übergangsweise der Primary-Manager, DW1.5).
# Ohne Passphrasen bliebe der Dienst an, die APs verteilten aber SSIDs, an denen sich niemand anmelden
# kann – deshalb erst einschalten, wenn der Secret-Push sie gesetzt hat (er schaltet ihn dann selbst
# ein). Bis dahin senden die APs mit ihrer lokalen Kopie weiter (DW1.6).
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
  # Schaltbare SSIDs (DW4.1, DW4.2): Jede SSID mit "switch" hat feste Interfaces (Regeln mit create-enabled).
  # Die Skripte cfm-ssid-<key>-on/-off schalten nur deren Interfaces ab bzw. an - an allen CAPs und den
  # eigenen Radios; neu provisioniert wird dabei nichts. Zustand in <cfm>/ssid-<key>.txt, den jeder Apply
  # und cfm-ssid-check (alle 10 min, auch Auto-Aus) an den Interfaces durchsetzen - auch an denen eines neu
  # verbundenen CAP, die eingeschaltet entstehen. dont-require-permissions: der API-User aus capsmanApi
  # (Gruppe read,api,test) darf die Skripte starten, ohne selbst schreiben zu dürfen. :global
  # cfmSsid<key> ("on"/"off") gilt für die Konsole, HA liest Interfaces und Datei
  # (tools/home-assistant/cfm_ssid.py). Übergang von den dynamischen Interfaces vor DW4.2: Gibt es noch
  # welche, provisioniert das erste Schalten die CAP-Radios einmal neu (~3 s ohne WLAN, früher jedes Mal).
  # Die Skripte selbst stehen als Rumpf in lib/capsman.ssid.rsc und lib/capsman.ssidcheck.rsc (DG4.6); hier
  # kommen nur die Werte als Locals davor und der Aufruf dahinter.
  :global cfmSsidSw; :global cfmSsidState; :global cfmDir; :global cfmWifi; :global cfmDry; :global cfmLog; :global cfmFGet
  :global cfmStat; :global cfmBody
  # Wert als RouterOS-String-Literal samt Anführungszeichen: Backslash, Anführungszeichen und $ escapen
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
    # Interfaces der SSID: Konfiguration cfm-<key> bzw. je Band cfm-<key>-<Band>g (Schlüssel nur a-z0-9)
    :local sel ({%WIF018 k=$k k2=$k%})
    :local aos 0
    :if ([:len [:tostr ($s->"autoOff")]] > 0) do={ :set aos ([:tonsec [:totime ($s->"autoOff")]] / 1000000000) }
    :foreach act in={"on";"off"} do={
      :local src ({%WIF019 ssid=($s->"ssid") act=$act%})
      :set src ($src . ":local st \"" . $act . "\"\n:local k \"" . $k . "\"\n:local ssid " . [$esc [:tostr ($s->"ssid")]] . "\n:local sf " . [$esc $sf] . "\n:local aos " . $aos . "\n")
      :set src ($src . $bsw . "\n\$ssidsw st=\$st k=\$k ssid=\$ssid sf=\$sf aos=\$aos\n")
      $cfmEnsure m="/system/script" k=("sys:ssid-" . $k . "-" . $act) n=({"name"=("cfm-ssid-" . $k . "-" . $act)}) p=({"name"=("cfm-ssid-" . $k . "-" . $act);"source"=$src;"policy"="ftp,read,write,test";"dont-require-permissions"="yes"})
    }
    # Prüfung: Zustand aus der Datei (ohne Datei der Grundzustand), Auto-Aus nach autoOff, dann den Zustand an
    # den Interfaces durchsetzen
    :if ([:len $ck] > 0) do={ :set ck ($ck . ";") }
    :set ck ($ck . "{\"k\"=\"" . $k . "\";\"f\"=" . [$esc $sf] . ";\"d\"=" . [$esc [:tostr ($s->"switch")]] . ";\"a\"=" . $aos . "}")
    # Zustand gleich jetzt setzen: Variable für die Konsole und die Interfaces (Probelauf: nur melden)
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
  # Nicht mehr schaltbar ("switch" entfernt), Zustandsdatei noch da: Die SSID gilt wieder fest - abgeschaltete
  # Interfaces einschalten, Datei weg (sonst blieben die festen Interfaces einer zuletzt ausgeschalteten aus)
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
  # Veraltete CAP-Interfaces (Hardware 2026-10-26): Ändern sich die Konfigurationen in den Regeln (neue
  # SSID, Aufteilung nach Band), behalten die festen Interfaces der CAPs ihre alten, bis ihr Radio neu
  # provisioniert wird - der Apply provisioniert nur die eigenen Radios. Je CAP-Radio die erste passende
  # Regel (Identity, Band) gegen die Konfigurationen von Master und Slaves (nach Namen, also in der Folge
  # aus slave-configurations bis 9 Slaves); dynamische Interfaces (vor DW4.2) gelten auch als veraltet. Nur
  # melden und cfm-reprov mit den betroffenen APs schreiben: Wann die ~3 s je AP passen, entscheidet der
  # Mensch (Nutzer 2026-10-26). Neuprovisionieren legt die festen Interfaces neu an, eingeschaltet - das
  # Skript setzt danach gleich den Schaltzustand durch.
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
          # Band an diesem AP aus (action=none, DW3.7): nichts zu vergleichen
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
  # Abgebaute APs (TODO 58, DW4.2.1): Feste Interfaces (DW4.2) bleiben am CAPsMAN stehen, wenn ein AP abgebaut
  # wird. Der Manager nennt im Manifest alle Geräte mit Rolle ap ("aps"); feste cfm-Interfaces (Konfiguration
  # cfm-*, ohne default-name) einer Identity, die dort fehlt, fliegen raus - aber nicht, solange ein Radio sie
  # nutzt (CAP verbunden) und nie die eigenen Radios. Ein AP, der nur offline ist, behält sie. Fehlt "aps"
  # (Manifest eines älteren Managers), räumt der Apply nichts. Name = <Identity>-<Band>g[n] (name-format %I-<Band>g)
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
        # erst die Slaves (mit master-interface), dann die Master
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
  # Eigene Radios (TODO 24, DW1.7): Ein CAPsMAN verwaltet sich laut MikroTik nicht selbst als CAP, kann
  # seine Radios aber über /interface/wifi/radio/provision mit denselben Regeln provisionieren
  # (Profile, Pins, virtuelle APs; der Datapath trägt "bridge" für genau diesen Fall). Hostfile
  # capsmanRadios="yes". Neu provisioniert wird nur, wenn sich WLAN-Daten oder Regeln geändert haben
  # (kurzer Aussetzer nur der eigenen Radios); der Stand steht in <cfm>/wifi-local.txt. Schalter
  # wieder aus: cfm-Regeln kurz abschalten und neu provisionieren -> Radios unkonfiguriert (Doku).
  :global cfmHost
  :local lr ([:tostr ($cfmHost->"capsmanRadios")] = "yes")
  # cfm-reprov-alle: alle CAPs und (mit capsmanRadios) die eigenen Radios - für Änderungen, die die Prüfung
  # oben nicht sieht (multi-link-mode beim Umschalten von MLO), selten, vom Menschen gestartet
  :local ow "no"
  :if ($lr) do={ :set ow "yes" }
  :local rpa ({%WIF046%} . ":local aps ({})\n")
  :set rpa ($rpa . [$cfmBody "capsman.reprov"] . "\n\$reprov aps=\$aps alle=\"yes\" own=\"" . $ow . "\"\n")
  $cfmEnsure m="/system/script" k="sys:reprov-alle" n=({"name"="cfm-reprov-alle"}) p=({"name"="cfm-reprov-alle";"source"=$rpa;"policy"="read,write,test"})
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
          # Wi-Fi 7 (hAP be³): ab Werk hängen die Radios am statischen, abgeschalteten MLD - so blieben sie aus
          # ("mld-interface not enabled"), wie bei den APs (DW1.6) lösen. Seit 2026-11-29 immer, auch mit MLO:
          # die eigenen Radios bleiben ohne MLO (MLO-Schutz in $cfmWifiRender, TODO 48)
          :local smld false
          :foreach x in=[/interface/wifi/find where !dynamic] do={ :if ([:len [:tostr ([/interface/wifi/get $x]->"mld-name")]] > 0) do={ :set smld true } }
          :if ($smld) do={ :foreach i in=[/interface/wifi/find where default-name~"^wifi" and !dynamic] do={ :onerror e in={ /interface/wifi/unset $i value-name=mld-interface } do={} } }
          /interface/wifi/radio/provision [find where local]
          :if ([:len $old] = 0) do={ /file/add name=$sf contents=$h } else={ /file/set $sf contents=$h }
          $cfmLog ({%WIF028 nr=$nr%})
          # Schaltbare SSIDs (DW4.2): Die eigenen Radios haben jetzt neue feste Interfaces, alle eingeschaltet -
          # den Schaltzustand gleich durchsetzen, nicht erst mit dem nächsten cfm-ssid-check (bis zu 10 min)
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
  # Band aus an den eigenen Radios (radios "off" mit der eigenen Identity, DW3.7): Die Regel mit action=none
  # provisioniert nichts, das Interface bliebe im alten Zustand an - abschalten; ohne "off" (Band in channels)
  # wieder einschalten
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
  # Lese-Zugang per API (DU2.1): User, Gruppe und Freigabe legt die Rolle base an (auch für umschaltbare Ports)
  :return true
}
