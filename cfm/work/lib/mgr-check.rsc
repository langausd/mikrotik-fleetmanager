# ============================================================
# cfm lib/mgr-check.rsc – Manager-Funktionen: inhaltliche Prüfung
#   $cfmCheck            prüft die Daten in work/ und gibt das Ergebnis aus (läuft auch bei jedem $cfmRelease, DG2.4)
#   (Übersicht aller Befehle: lib/mgr-core.rsc)
# ============================================================

# ---------- Inhaltliche Prüfung von work/ -> {"err"={..};"warn"={..}} ----------
# Fehler: VLANs/Zonen, die Profile, WLAN, policy, mgmtAccess oder Hostfiles nennen, aber nicht
# existieren; unbekannte Port-Profile; doppelte MGMT-IPs; Rollen ohne Datei; unbekannte IP-Dienste
# oder doppelte Ports in services; Gerätenamen, die sich nur in der Schreibweise unterscheiden.
# Warnungen: Inventar-Eintrag ohne Hostfile. Hinweise ("note", z.B. DFS-Kanäle im 5-GHz-Pool, TODO 87): gewollte
# Einstellungen mit Nebenwirkung - ausgegeben, aber nicht gezählt, im Release nicht wiederholt.
# $cfmCheck [dir=<verz>] [quiet=yes] gibt Warnungen, Fehler und die Zusammenfassung selbst aus (TODO 83: im
# Terminal erschien sonst nichts, auch bei Fehlern) und liefert das Ergebnis zurück; quiet=yes nur zurückgeben
# (interne Aufrufer mit eigener Ausgabe: $cfmRelease, $cfmPlan, Editor „Prüfen“). Die Prüfung selbst steckt in
# $cfmCheckRun - so greift die Ausgabe auch beim vorzeitigen Ende (Daten nicht ladbar).
:global cfmCheck do={
  :global cfmCheckRun
  :local ck [$cfmCheckRun dir=$dir]
  :if ($quiet != "yes") do={
    :foreach w in=($ck->"warn") do={ :put ({%CHK062 w=$w%}) }
    :foreach x in=($ck->"err") do={ :put ({%CHK063 x=$x%}) }
    :foreach x in=($ck->"note") do={ :put ({%CHK064 x=$x%}) }
    :put ({%CHK065 err=[:len ($ck->"err")] warn=[:len ($ck->"warn")]%})
  }
  :return $ck
}
:global cfmCheckRun do={
  :global cfmMB; :global cfmLoadData; :global cfmG; :global cfmVlans; :global cfmProfiles
  :global cfmWifi; :global cfmInvLoad; :global cfmHost; :global cfmVaultGet; :global cfmWg
  :global cfmNet; :global cfmTarget; :global cfmLeases; :global cfmMacUp; :global cfmMgrData; :global cfmLimit
  :global cfmMlag; :global cfmMlagOf; :global cfmDns; :global cfmKib; :global cfmLower
  :local b [$cfmMB]
  # dir=<verzeichnis>: statt work/ prüfen ($cfmPlan from=)
  :local w ($b . "/work")
  :if ([:len [:tostr $dir]] > 0) do={ :set w ($b . "/" . $dir) }
  :local err ({}); :local warn ({}); :local note ({})
  :local le ""
  # Datei vorhanden? Über den Namen statt /file/find (TODO 21). Lokal statt $cfmFileEx, weil
  # $cfmRelease diesen Prüfer aus work/ lädt, während noch die alten Manager-Module laufen
  :local fex do={ :local r false; :onerror e in={ :if ([:len [/file/get $1 name]] > 0) do={ :set r true } } do={}; :return $r }
  # hold=yes: Ein Apply auf diesem Gerät wartet, bis die Prüfung durch ist - sie importiert gleich alle
  # Hostfiles in cfmHost, den der Apply liest (cfmMgrData, Gegenstück zu cfmApplyBusy)
  :onerror e in={ $cfmLoadData ver=0 dir=$dir hold="yes" } do={ :set le $e }
  # Helfer aus lib/lib.rsc (lädt $cfmLoadData mit): fehlen sie, liefern Aufrufe stillschweigend
  # nichts und die Prüfung liefe halb blind
  :if ([:typeof $cfmNet] = "nothing" or [:typeof $cfmTarget] = "nothing") do={
    :set ($err->[:len $err]) {%CHK066%}
  }
  :if ([:len $le] > 0) do={ :set cfmMgrData 0; :set ($err->0) ({%CHK067 le=$le%}); :return ({"err"=$err;"warn"=$warn}) }
  # mlag.rsc (DP2.2) selbst laden: $cfmLoadData des installierten Managers kennt sie vor DP2.2 nicht
  :set cfmMlag ({})
  :if ([$fex ($w . "/mlag.rsc")]) do={ :onerror e in={ [[:parse [/file/get ($w . "/mlag.rsc") contents]]] } do={ :set ($err->[:len $err]) ("mlag.rsc: " . $e) } }
  # dns.rsc (DN3.1) ebenso
  :set cfmDns ({})
  :if ([$fex ($w . "/dns.rsc")]) do={ :onerror e in={ [[:parse [/file/get ($w . "/dns.rsc") contents]]] } do={ :set ($err->[:len $err]) ("dns.rsc: " . $e) } }
  # Profil gültig? -> "" oder Fehlertext (Hostfile-Ports, Bonds, MLAG-Bonds)
  :local profOk do={
    :global cfmProfiles; :global cfmVlans
    :local sp [:tostr $1]; :local pn $sp; :local arg ""
    :local c [:find $sp ":"]
    :if ([:typeof $c] != "nil") do={ :set pn [:pick $sp 0 $c]; :set arg [:pick $sp ($c + 1) [:len $sp]] }
    :local pr ($cfmProfiles->$pn)
    :if ([:typeof $pr] != "array") do={ :return ({%CHK068 sp=$sp%}) }
    :if ([:tostr ($pr->"untag")] = "arg" and [:typeof ($cfmVlans->$arg)] != "array") do={ :return ({%CHK069 arg=$arg%}) }
    :return ""
  }
  # MLAG-Knoten: wirksame STP-Priorität je Knoten (Vergleich unten)
  :local mstp ({})
  :local zones ({})
  :foreach vid,v in=$cfmVlans do={ :set ($zones->[:tostr ($v->"zone")]) 1 }
  # VLAN-Spezifikation ("*", Zonen, VIDs, "!x") -> unbekannte Einträge
  :local badSpec do={
    :global cfmVlans
    :local r ""
    :foreach t in=[:toarray $1] do={
      :local x [:tostr $t]
      :if ([:pick $x 0 1] = "!") do={ :set x [:pick $x 1 [:len $x]] }
      :if ($x != "*" and [:typeof ($cfmVlans->$x)] != "array" and [:typeof ($z->$x)] = "nothing") do={ :set r ($r . " " . $x) }
    }
    :return $r
  }
  # Liegt VLAN v in der Spezifikation ("*", Zonen, VIDs, "!x")?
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

  # Port-Profile
  :foreach pn,pr in=$cfmProfiles do={
    :local u [:tostr ($pr->"untag")]
    :if ([:len $u] > 0 and $u != "arg" and [:typeof ($cfmVlans->$u)] != "array") do={ :set ($err->[:len $err]) ({%CHK070 pn=$pn u=$u%}) }
    :local bs [$badSpec ($pr->"tag") z=$zones]
    :if ([:len $bs] > 0) do={ :set ($err->[:len $err]) ({%CHK071 pn=$pn bs=$bs%}) }
  }
  # VLANs der AP-Uplinks (Client-VLAN je MAC unten; WLAN und PPSK prüft lib/mgr-checkw.rsc)
  :local apTag [:tostr ($cfmProfiles->"trunk-ap"->"tag")]
  # dhcpGw (DN1.2): Host-Anteil, nur mit dhcp, nicht im Pool, nicht das Gateway selbst
  :foreach vid,v in=$cfmVlans do={
    :local dg [:tostr ($v->"dhcpGw")]
    :if ([:len $dg] > 0) do={
      :local w ({%CHK072 vid=$vid dg=$dg%})
      :local h [:tonum $dg]
      :local dh [:tostr ($v->"dhcp")]
      :if ([:typeof $h] != "num" or $h < 1 or $h > 254) do={ :set ($err->[:len $err]) ({%CHK073 w=$w%}) } else={
        :if ([:len $dh] = 0 or $dh = "no") do={ :set ($warn->[:len $warn]) ({%CHK074 w=$w%}) } else={
          :local s [:find $dh "-"]
          :if ([:typeof $s] = "num") do={
            :if ($h >= [:tonum [:pick $dh 0 $s]] and $h <= [:tonum [:pick $dh ($s + 1) [:len $dh]]]) do={ :set ($err->[:len $err]) ({%CHK075 w=$w dh=$dh%}) }
          }
        }
        :local gwh [:tonum ($v->"gw")]
        :if ([:typeof $gwh] != "num") do={ :set gwh 1 }
        :if ($h = $gwh) do={ :set ($warn->[:len $warn]) ({%CHK076 w=$w%}) }
      }
    }
  }
  # Feste Leases (DN1.1): VLAN mit DHCP der Router, Name als DNS-Label (eindeutig, kein Gerätename),
  # MAC und Adresse je VLAN eindeutig, Adresse im Netz und nicht die des Gateways
  :local lName ({}); :local lWifi ({})
  :foreach vid,ls in=$cfmLeases do={
    :local v ($cfmVlans->[:tostr $vid])
    :if ([:typeof $v] != "array") do={ :set ($err->[:len $err]) ({%CHK077 vid=$vid%}) } else={
      :local dh [:tostr ($v->"dhcp")]
      :if ([:len $dh] = 0 or $dh = "no" or [:tostr ($v->"onboard")] = "yes") do={ :set ($warn->[:len $warn]) ({%CHK078 vid=$vid%}) }
      :local nn [$cfmNet $vid]
      :local hmax 254
      :if ([:len [:tostr ($nn->"pfx")]] > 0) do={
        :set hmax 1
        :for i from=1 to=(32 - [:tonum ($nn->"pfx")]) do={ :set hmax ($hmax * 2) }
        :set hmax ($hmax - 2)
      }
      :local gwh [:tonum ($v->"gw")]
      :if ([:typeof $gwh] != "num") do={ :set gwh 1 }
      :local lMac ({}); :local lIp ({})
      :foreach ln,ld in=$ls do={
        :local w ({%CHK079 vid=$vid ln=$ln%})
        :if (!($ln ~ "^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?\$")) do={ :set ($err->[:len $err]) ({%CHK080 w=$w%}) }
        :if ([:typeof ($lName->$ln)] != "nothing") do={ :set ($err->[:len $err]) ({%CHK081 w=$w ln=($lName->$ln)%}) }
        :set ($lName->$ln) $vid
        :local mac [$cfmMacUp ($ld->"mac")]
        :if (!($mac ~ "^([0-9A-F][0-9A-F]:){5}[0-9A-F][0-9A-F]\$")) do={ :set ($err->[:len $err]) ({%CHK082 w=$w%}) } else={
          :if ([:typeof ($lMac->$mac)] != "nothing") do={ :set ($err->[:len $err]) ({%CHK083 w=$w mac=($lMac->$mac)%}) }
          :set ($lMac->$mac) $ln
          # Client-VLAN je MAC (DW2.6): ein Gerät mit zufälliger MAC je SSID landet nach einem Wechsel wieder im
          # VLAN der SSID; das VLAN muss auf den AP-Uplinks liegen (wie bei PPSK)
          :if ([:tostr ($ld->"wifi")] = "yes") do={
            :if ([:typeof ($lWifi->$mac)] != "nothing") do={ :set ($err->[:len $err]) ({%CHK084 w=$w mac=($lWifi->$mac)%}) }
            :set ($lWifi->$mac) $vid
            :if ([:typeof [:find "26AE" [:pick $mac 1 2]]] = "num") do={ :set ($warn->[:len $warn]) ({%CHK085 w=$w%}) }
            :if ([:len $apTag] > 0 and ![$inSpec $apTag v=[:tostr $vid]]) do={ :set ($warn->[:len $warn]) ({%CHK086 w=$w vid=$vid%}) }
          }
        }
        :local wf [:tostr ($ld->"wifi")]
        :if ([:len $wf] > 0 and $wf != "yes" and $wf != "no") do={ :set ($err->[:len $err]) ({%CHK087 w=$w%}) }
        # Freigaben je Client (DR2.9): Listen aus global.rsc allow, NAT-Kennzeichen wie in der Policy
        :if ([:len ($ld->"allow")] > 0) do={
          :if ([:typeof ($ld->"allow")] != "array") do={ :set ($err->[:len $err]) ({%CHK088 w=$w%}) } else={
            :foreach t0 in=($ld->"allow") do={
              :local pt [$cfmTarget $t0]
              :if ([:typeof ($cfmG->"allow"->($pt->"t"))] != "array") do={ :set ($err->[:len $err]) ({%CHK089 w=$w t0=$t0 t=($pt->"t")%}) }
              :local nat [:tostr ($pt->"nat")]
              :if ([:len $nat] > 0 and $nat != "masq" and [:typeof [:toip $nat]] != "ip") do={ :set ($err->[:len $err]) ({%CHK090 w=$w t0=$t0%}) }
            }
            :if ([:tostr ($v->"l3")] = "no") do={ :set ($warn->[:len $warn]) ({%CHK091 w=$w%}) }
          }
        }
        :local h [:tonum ($ld->"ip")]
        :if ([:typeof $h] != "num" or $h < 1 or $h > $hmax) do={ :set ($err->[:len $err]) ({%CHK219 w=$w hmax=$hmax%}) } else={
          :if ($h = $gwh) do={ :set ($err->[:len $err]) ({%CHK092 w=$w%}) }
          :if ([:tostr $h] = [:tostr ($v->"dhcpGw")]) do={ :set ($err->[:len $err]) ({%CHK093 w=$w%}) }
          :if ([:typeof ($lIp->[:tostr $h])] != "nothing") do={ :set ($err->[:len $err]) ({%CHK094 w=$w h=($lIp->[:tostr $h])%}) }
          :set ($lIp->[:tostr $h]) $ln
          :if ($h >= 251 and $h <= 254) do={ :set ($warn->[:len $warn]) ({%CHK095 w=$w%}) }
        }
      }
    }
  }
  :foreach hn,hd in=[$cfmInvLoad] do={
    :if ([:typeof ($lName->$hn)] != "nothing") do={ :set ($err->[:len $err]) ({%CHK096 hn=$hn%}) }
  }
  # NTP-Umleitung (DN2.2): nur "redirect", braucht ein Router-Interface
  :foreach vid,v in=$cfmVlans do={
    :local nt [:tostr ($v->"ntp")]
    :if ([:len $nt] > 0 and $nt != "redirect") do={ :set ($err->[:len $err]) ({%CHK097 vid=$vid nt=$nt%}) }
    :if ($nt = "redirect" and [:tostr ($v->"l3")] = "no") do={ :set ($warn->[:len $warn]) ({%CHK098 vid=$vid%}) }
  }
  # DNS der Router (DN3.1): Adressen gültig, Größe lesbar, Adlisten per https, Domains ohne Leerzeichen,
  # Log-Schalter; unbekannte Schlüssel (Tippfehler) als Warnung
  :local dn "dns.rsc: "
  :local dnOk do={ :return ([:tostr $1] ~ "^[A-Za-z0-9_-]+(\\.[A-Za-z0-9_-]+)+\\.?\$") }
  :foreach k,v in=$cfmDns do={
    :if (!($k ~ "^(servers|cache|adlists|allow|forward|log|self|records)\$")) do={ :set ($warn->[:len $warn]) ({%CHK099 dn=$dn k=$k%}) }
  }
  :foreach a in=($cfmDns->"servers") do={ :if ([:typeof [:toip $a]] != "ip") do={ :set ($err->[:len $err]) ({%CHK100 dn=$dn a=$a%}) } }
  :local dc [:tostr ($cfmDns->"cache")]
  :if ([:len $dc] > 0 and [:typeof [$cfmKib $dc]] != "num") do={ :set ($err->[:len $err]) ({%CHK101 dn=$dn dc=$dc%}) }
  :if ([:len ($cfmDns->"adlists")] > 0 and [:len $dc] = 0) do={ :set ($warn->[:len $warn]) ({%CHK102 dn=$dn%}) }
  :foreach u in=($cfmDns->"adlists") do={
    :local us [:tostr $u]
    :if ([:pick $us 0 8] != "https://") do={
      :if ([:pick $us 0 7] = "http://") do={ :set ($warn->[:len $warn]) ({%CHK103 dn=$dn us=$us%}) } else={ :set ($err->[:len $err]) ({%CHK104 dn=$dn us=$us%}) }
    }
  }
  :foreach a in=($cfmDns->"allow") do={ :if (![$dnOk $a]) do={ :set ($err->[:len $err]) ({%CHK105 dn=$dn a=$a%}) } }
  :foreach fd,fs in=($cfmDns->"forward") do={
    :if (![$dnOk $fd]) do={ :set ($err->[:len $err]) ({%CHK106 dn=$dn fd=$fd%}) }
    :foreach a in=[:toarray $fs] do={ :if ([:typeof [:toip $a]] != "ip") do={ :set ($err->[:len $err]) ({%CHK107 dn=$dn fd=$fd a=$a%}) } }
  }
  :local dlm ($cfmDns->"log"->"memory")
  :if ([:len [:tostr $dlm]] > 0 and !([:tostr $dlm] ~ "^[0-9]+\$")) do={ :set ($err->[:len $err]) ({%CHK108 dn=$dn dlm=$dlm%}) }
  :local dls [:tostr ($cfmDns->"log"->"syslog")]
  :if ([:len $dls] > 0 and $dls != "yes" and $dls != "no") do={ :set ($err->[:len $err]) ({%CHK109 dn=$dn dls=$dls%}) }
  :if ($dls = "yes" and [:len [:tostr ($cfmG->"syslog")]] = 0) do={ :set ($warn->[:len $warn]) ({%CHK110 dn=$dn%}) }
  # DNS-Selbstbedienung (DN3.2): Zonen vorhanden, deny als Domainnamen, hours 1..168, User-Name, RAM-Log nötig
  :local ds ($cfmDns->"self")
  :if ([:typeof $ds] = "array") do={
    :foreach k,v in=$ds do={ :if (!($k ~ "^(zones|deny|hours|user|name|addr)\$")) do={ :set ($warn->[:len $warn]) ({%CHK111 dn=$dn k=$k%}) } }
    :if ([:len ($ds->"zones")] = 0) do={ :set ($warn->[:len $warn]) ({%CHK112 dn=$dn%}) }
    :foreach z in=($ds->"zones") do={
      :local zf false
      :foreach vid,v in=$cfmVlans do={ :if ([:tostr ($v->"zone")] = $z and [:tostr ($v->"l3")] != "no") do={ :set zf true } }
      :if (!$zf) do={ :set ($err->[:len $err]) ({%CHK113 dn=$dn z=$z%}) }
    }
    :foreach a in=($ds->"deny") do={ :if (![$dnOk $a] or [:tostr $a] ~ "[A-Z]") do={ :set ($err->[:len $err]) ({%CHK114 dn=$dn a=$a%}) } }
    :local sh [:tostr ($ds->"hours")]
    :if ([:len $sh] > 0 and (!($sh ~ "^[0-9]+\$") or [:tonum $sh] < 1 or [:tonum $sh] > 168)) do={ :set ($err->[:len $err]) ({%CHK115 dn=$dn sh=$sh%}) }
    :local su [:tostr ($ds->"user")]
    :if ([:len $su] = 0) do={ :set su "dns" }
    :if (!($su ~ "^[a-z][a-z0-9_-]*\$") or [:typeof ($cfmG->"users"->$su)] != "nothing" or $su = [:tostr ($cfmG->"capsmanApi"->"user")]) do={ :set ($err->[:len $err]) ({%CHK116 dn=$dn su=$su%}) }
    :if ([:len ($ds->"zones")] > 0) do={
      :if ([:len [$cfmVaultGet ("user." . $su)]] = 0) do={ :set ($warn->[:len $warn]) ({%CHK117 dn=$dn su=$su%}) }
      :if ([:tonum $dlm] = 0 or [:len [:tostr $dlm]] = 0) do={ :set ($err->[:len $err]) ({%CHK118 dn=$dn%}) }
      :if ([:len [:tostr ($cfmG->"notify"->"url")]] = 0) do={ :set ($warn->[:len $warn]) ({%CHK119 dn=$dn%}) }
      :if ([:len ($cfmDns->"servers")] = 0) do={ :set ($warn->[:len $warn]) ({%CHK120 dn=$dn%}) }
    }
    # Name für https (TODO 69, DN3.2.1): Label oder voller Name, feste IPv4-Adresse dazu; ohne tls nur http
    :local sn [:tostr ($ds->"name")]
    :local sa [:tostr ($ds->"addr")]
    :if ([:len $sn] > 0 and ((![$dnOk $sn] and !($sn ~ "^[a-z0-9]([a-z0-9-]*[a-z0-9])?\$")) or $sn ~ "[A-Z]")) do={ :set ($err->[:len $err]) ({%CHK235 dn=$dn sn=$sn%}) }
    :if (([:len $sn] > 0) != ([:len $sa] > 0) or ([:len $sa] > 0 and [:typeof [:toip $sa]] != "ip")) do={ :set ($err->[:len $err]) ({%CHK236 dn=$dn sn=$sn sa=$sa%}) }
    :if ([:len $sn] > 0 and ([:len [:tostr ($cfmG->"tls"->"signer")]] = 0 or [:len [:tostr ($cfmG->"services"->"www-ssl")]] = 0)) do={ :set ($warn->[:len $warn]) ({%CHK237 dn=$dn sn=$sn%}) }
  }
  # Asymmetrisches Routing (DR3.2, DR3.2.1): in lib/mgr-checkn.rsc ($cfmCheckNet), neben den Standort-Netzen
  # Bandbreitenlimit (DR2.7): "Download/Upload" mit k/M/G, wirkt nur mit Router-Interface und Subnetz
  :foreach vid,v in=$cfmVlans do={
    :local any false
    :foreach f in={"limit";"limitClient"} do={
      :local lv [:tostr ($v->$f)]
      :if ([:len $lv] > 0) do={
        :set any true
        :if ([:typeof [$cfmLimit $lv]] != "array") do={ :set ($err->[:len $err]) ({%CHK121 vid=$vid f=$f lv=$lv%}) }
      }
    }
    :if ($any and ([:tostr ($v->"l3")] = "no" or [:len ([$cfmNet $vid]->"net")] = 0)) do={ :set ($warn->[:len $warn]) ({%CHK122 vid=$vid%}) }
  }
  # Isolierte VLANs (DP3.1): isolate yes/no, Ausnahmen auflösbar (Name mit MAC in leases.rsc oder MAC),
  # nicht das Onboarding-VLAN, ohne Router nur Broadcast und Ausnahmen
  :foreach vid,v in=$cfmVlans do={
    :local is [:tostr ($v->"isolate")]
    :local vw ({%CHK045 vid=$vid%})
    :if ([:len $is] > 0 and $is != "yes" and $is != "no") do={ :set ($err->[:len $err]) ({%CHK123 vw=$vw is=$is%}) }
    :if ($is = "yes") do={
      :if ([:tostr ($v->"onboard")] = "yes") do={ :set ($err->[:len $err]) ({%CHK124 vw=$vw%}) }
      :if ([:tostr ($v->"l3")] = "no") do={ :set ($warn->[:len $warn]) ({%CHK125 vw=$vw%}) }
      :foreach a in=[:toarray ($v->"isolateAllow")] do={
        :local mac [:tostr $a]
        :local ok ([:len $mac] = 17 and $mac ~ "^[0-9A-Fa-f][0-9A-Fa-f](:[0-9A-Fa-f][0-9A-Fa-f])+\$")
        :if (!$ok and [:len [:tostr ($cfmLeases->$vid->$a->"mac")]] = 0) do={ :set ($err->[:len $err]) ({%CHK126 vw=$vw a=$a vid=$vid%}) }
      }
    } else={
      :if ([:len [:tostr ($v->"isolateAllow")]] > 0) do={ :set ($warn->[:len $warn]) ({%CHK127 vw=$vw%}) }
    }
  }
  # IP-Dienste: nur RouterOS-Namen (http/https blieben stillschweigend wirkungslos), jeder Port nur
  # einmal (www-ssl und reverse-proxy stehen ab Werk beide auf 443)
  :local svp ({})
  :foreach sn,sp in=($cfmG->"services") do={
    :if (!($sn ~ "^(telnet|ftp|www|www-ssl|reverse-proxy|api|api-ssl|ssh|winbox)\$")) do={ :set ($err->[:len $err]) ({%CHK128 sn=$sn%}) }
    :local pk [:tostr $sp]
    :if ([:typeof ($svp->$pk)] != "nothing") do={ :set ($err->[:len $err]) ({%CHK129 pk=$pk pk2=($svp->$pk) sn=$sn%}) }
    :set ($svp->$pk) $sn
  }
  # Zonen-Matrix, Management-Zugang, MGMT-VLAN; gekoppelte Standorte (DR4.3) sind Zonen
  :local pz ({})
  :foreach z,x in=$zones do={ :set ($pz->$z) 1 }
  :foreach sn,sd in=($cfmWg->"sites") do={ :set ($pz->$sn) 1 }
  :foreach z,to in=($cfmG->"policy") do={
    :if ([:typeof ($pz->$z)] = "nothing") do={ :set ($err->[:len $err]) ({%CHK130 z=$z%}) }
    :foreach t0 in=[:toarray $to] do={
      :local pt [$cfmTarget $t0]
      :local t ($pt->"t")
      :local al ([:pick $t 0 6] = "allow:")
      :if ($al) do={
        :if ([:typeof ($cfmG->"allow"->[:pick $t 6 [:len $t]])] != "array") do={ :set ($err->[:len $err]) ({%CHK131 z=$z t0=$t0%}) }
      } else={
        :if ($t != "*" and $t != "wan" and $t != "mtupdate" and [:typeof ($pz->$t)] = "nothing") do={ :set ($err->[:len $err]) ({%CHK132 z=$z t=$t%}) }
      }
      # NAT-Kennzeichen (DR2.3): nur für Ziele ins Internet bzw. Freigabelisten, Adresse gültig
      :local nat [:tostr ($pt->"nat")]
      :if ([:len $nat] > 0) do={
        :if ($t != "wan" and $t != "mtupdate" and !$al) do={ :set ($err->[:len $err]) ({%CHK133 z=$z t0=$t0%}) }
        :if ($nat != "masq" and [:typeof [:toip $nat]] != "ip") do={ :set ($err->[:len $err]) ({%CHK134 z=$z t0=$t0%}) }
      }
    }
  }
  :foreach ln,lst in=($cfmG->"allow") do={
    :if ([:typeof $lst] != "array") do={ :set ($err->[:len $err]) ({%CHK135 ln=$ln%}) } else={
      # Ports je Eintrag (DP3.1): "ziel:tcp/443,8883" bzw. "ziel:udp/123"; ein anderer Zusatz nach ":" ist ein
      # Tippfehler (sonst würde er als Hostname aufgelöst)
      :foreach h in=$lst do={
        :local e [:tostr $h]
        :local c [:find $e ":"]
        :local hh $e
        :if ([:typeof $c] != "nil") do={
          :local sp [:pick $e ($c + 1) [:len $e]]
          :set hh [:pick $e 0 $c]
          :if (!($sp ~ "^(tcp|udp)/[0-9]+(-[0-9]+)?(,[0-9]+(-[0-9]+)?)*\$") or [:typeof [:find $sp ":"]] != "nil") do={ :set ($err->[:len $err]) ({%CHK136 ln=$ln e=$e%}) }
        }
        # "*.domain" (DR2.8): nur als Präfix, Rest ein Domainname
        :if ([:typeof [:find $hh "*"]] != "nil") do={
          :if ([:pick $hh 0 2] != "*." or !([:pick $hh 2 [:len $hh]] ~ "^[A-Za-z0-9_-]+(\\.[A-Za-z0-9_-]+)+\\.?\$")) do={ :set ($err->[:len $err]) ({%CHK137 ln=$ln e=$e%}) }
        }
      }
    }
  }
  :foreach z in=[:toarray ($cfmG->"mgmtAccess")] do={
    :if ([:typeof ($zones->$z)] = "nothing") do={ :set ($err->[:len $err]) ({%CHK138 z=$z%}) }
  }
  :if ([:typeof ($cfmVlans->[:tostr ($cfmG->"mgmtVlan")])] != "array") do={ :set ($err->[:len $err]) ({%CHK139 mgmtVlan=($cfmG->"mgmtVlan")%}) }

  # Inventar + Hostfiles
  :local ips ({})
  :local inv [$cfmInvLoad]
  # Gerätenamen auch ohne Rücksicht auf die Schreibweise eindeutig: host= sucht so (TODO 77, $cfmHostName).
  # $cfmLower steht in mgr-core: Ist von Hand nur ein neues mgr-check importiert, fehlt sie - dann auslassen
  :local lcn ({})
  :foreach n,d in=$inv do={
    :local l [$cfmLower $n]
    :if ([:len $l] > 0 and [:typeof ($lcn->$l)] != "nothing") do={ :set ($err->[:len $err]) ({%CHK140 l=($lcn->$l) n=$n%}) }
    :set ($lcn->$l) $n
  }
  # Feature-Module (DG4.6): tools/upload-seed.sh lädt nur die hoch, die die Site-Daten nutzen. Schaltet eine Site ein
  # Feature danach ein (cfm-Editor, /file edit), fehlt sein Modul in work/ - die Geräte bekämen es nicht, ihr Apply
  # bräche ab (Rollback). Bedingungen wie in den Rollen (vor den Hostfiles: die ändern cfmG u.U.)
  :local fneed ({})
  :local rtr false
  :foreach n,d in=$inv do={ :if (("," . [:tostr ($d->"role")] . ",") ~ ",router,") do={ :set rtr true } }
  # Router mit VRRP (routerId im Hostfile): Name des ersten, für die Prüfung der VRRP-IDs ($cfmCheckNet, DR1.6)
  :local vrr ""
  :if ($rtr and [:len $cfmDns] > 0) do={ :set ($fneed->"router.dns") "dns.rsc" }
  :if ($rtr and [:len ($cfmDns->"self"->"zones")] > 0) do={ :set ($fneed->"router.dnsreq") {%CHK141%} }
  :if ($rtr and [:len ($cfmWg->"peers")] > 0) do={ :set ($fneed->"router.wg") {%CHK142%} }
  :if ($rtr and [:len ($cfmWg->"sites")] > 0) do={ :set ($fneed->"router.site") {%CHK143%} }
  :if ($rtr and [:tostr ($cfmWg->"self"->"ddns"->"type")] = "dyndns2") do={ :set ($fneed->"router.ddns") {%CHK144%} }
  :if ([:typeof ($cfmG->"snmp")] = "array") do={ :if ([:len ($cfmG->"snmp"->"from")] > 0) do={ :set ($fneed->"base.snmp") {%CHK145%} } }
  :if ([:len [:tostr ($cfmG->"tls"->"signer")]] > 0) do={ :set ($fneed->"base.tls") {%CHK146%} }
  :if ([:len ($cfmDns->"records")] > 0) do={ :set ($fneed->"base.dnsrec") {%CHK231%} }
  :foreach vid,v in=$cfmVlans do={ :if ([:tostr ($v->"isolate")] = "yes") do={ :set ($fneed->"base.iso") ({%CHK147 vid=$vid%}) } }
  :foreach u,g in=($cfmG->"users") do={ :if ([$fex ($w . "/authorized_keys." . $u)]) do={ :set ($fneed->"base.sshkeys") ("authorized_keys." . $u) } }
  :foreach vid,v in=$cfmVlans do={ :if ($rtr and ([:len [:tostr ($v->"limit")]] > 0 or [:len [:tostr ($v->"limitClient")]] > 0)) do={ :set ($fneed->"router.limit") ({%CHK148 vid=$vid%}) } }
  :foreach vid,v in=$cfmVlans do={ :local i6 [:tostr ($v->"ipv6")]; :if ($rtr and [:len $i6] > 0 and $i6 != "no" and [:tostr ($v->"l3")] != "no") do={ :set ($fneed->"router.ipv6") ({%CHK149 vid=$vid%}) } }
  :if ([:len $cfmMlag] > 0) do={ :set ($fneed->"base.bond") "mlag.rsc" }
  # schaltbare SSIDs (DW4.1): Rümpfe der Skripte auf dem CAPsMAN; cfm-reprov braucht er immer
  :foreach k,s in=($cfmWifi->"ssids") do={
    :if ($k != [:tostr ($cfmWifi->"master")] and [:len [:tostr ($s->"switch")]] > 0) do={
      :set ($fneed->"capsman.ssid") ({%CHK150 k=$k%}); :set ($fneed->"capsman.ssidcheck") ({%CHK150 k=$k%})
    }
  }
  :set ($fneed->"capsman.reprov") "CAPsMAN"
  # lokaler Fallback weiterer SSIDs und cfm-iso nach dem Verbinden (DW1.12): Rumpf von cfm-fallback auf den APs
  :foreach k,s in=($cfmWifi->"ssids") do={ :if ([:tostr ($s->"fallback")] = "yes") do={ :set ($fneed->"ap.fbwatch") ({%CHK151 k=$k%}) } }
  :foreach vid,v in=$cfmVlans do={ :if ([:tostr ($v->"isolate")] = "yes") do={ :set ($fneed->"ap.fbwatch") ({%CHK147 vid=$vid%}) } }
  # bonds im Hostfile: unten beim Import der Hostfiles, geprüft am Ende
  :foreach n,d in=$inv do={
    :local ip [:tostr ($d->"ip")]
    :if ([:len $ip] > 0) do={
      :if ([:typeof ($ips->$ip)] != "nothing") do={ :set ($err->[:len $err]) ({%CHK152 ip=$ip ip2=($ips->$ip) n=$n%}) }
      :set ($ips->$ip) $n
    }
    :foreach r in=[:toarray ($d->"role")] do={
      :if (![$fex ($w . "/roles/" . $r . ".rsc")]) do={ :set ($err->[:len $err]) ({%CHK153 n=$n r=$r r2=$r%}) }
    }
    # AP mit wifi-qcom-ac (TODO 23): übernimmt vlan-id nicht vom CAPsMAN - Pakete aus dem letzten Status
    :if (("," . [:tostr ($d->"role")] . ",") ~ ",ap,") do={
      :local sp ""
      :onerror e in={ :set sp [:tostr ([:deserialize from=json [/file/get ($b . "/state/" . [$cfmLower $n] . "/status.dat") contents]]->"pkgs")] } do={}
      :if ($sp ~ "wifi-qcom-ac") do={ :set ($warn->[:len $warn]) ({%CHK154 n=$n%}) }
    }
    :local hf ($w . "/hosts/" . [$cfmLower $n] . ".rsc")
    :if (![$fex $hf]) do={ :set ($warn->[:len $warn]) ({%CHK155 n=$n n2=[$cfmLower $n]%}) } else={
      :set cfmMgrData ([:tonsec [:timestamp]] / 1000000000)
      :set cfmHost ({})
      :local he ""
      :onerror e in={ [[:parse [/file/get $hf contents]]] } do={ :set he $e }
      :if ([:len $he] > 0) do={ :set ($err->[:len $err]) ("hosts/" . [$cfmLower $n] . ".rsc: " . $he) } else={
        :if ([:len $vrr] = 0 and (("," . [:tostr ($d->"role")] . ",") ~ ",router,") and [:len [:tostr ($cfmHost->"routerId")]] > 0) do={ :set vrr $n }
        :if ([:len ($cfmHost->"bonds")] > 0) do={ :set ($fneed->"base.bond") ({%CHK156 n=[$cfmLower $n]%}) }
        # umschaltbare Ports (DP1.4): Name a-z0-9, Port mit Profil, alt-Profil gültig (unten mit den übrigen)
        :local psx ({})
        :if ([:typeof ($cfmHost->"portSwitch")] = "array") do={ :set psx ($cfmHost->"portSwitch") }
        :if ([:len $psx] > 0) do={ :set ($fneed->"base.portsw") ({%CHK157 n=[$cfmLower $n]%}) }
        :local nbt 0
        :foreach nm,x in=$psx do={
          :local pw ({%CHK158 n=[$cfmLower $n] nm=$nm%})
          :if (!($nm ~ "^[a-z0-9]+\$")) do={ :set ($err->[:len $err]) ({%CHK159 pw=$pw%}) }
          :local pp [:tostr ($x->"port")]
          :if ([:len $pp] = 0) do={ :set ($err->[:len $err]) ({%CHK160 pw=$pw%}) } else={
            :if ([:typeof ($cfmHost->"ports"->$pp)] = "nothing" and [:len [:tostr ($cfmHost->"portDefault")]] = 0) do={ :set ($err->[:len $err]) ({%CHK161 pw=$pw pp=$pp%}) }
          }
          :if ([:len [:tostr ($x->"alt")]] = 0) do={ :set ($err->[:len $err]) ({%CHK162 pw=$pw%}) }
          :local bt [:tostr ($x->"button")]
          :if ([:len $bt] > 0 and $bt != "mode" and $bt != "reset" and $bt != "no") do={ :set ($err->[:len $err]) ({%CHK163 pw=$pw%}) }
          :if ($bt = "mode" or $bt = "reset") do={ :set nbt ($nbt + 1) }
        }
        :if ($nbt > 1) do={ :set ($err->[:len $err]) ({%CHK164 n=[$cfmLower $n]%}) }
        # stp="none" (Bridge ohne RSTP, DP1.2): Dann faengt niemand eine Schleife ab. Zwei Ports im
        # selben VLAN oder mehrere Trunks sind dort ein Fehler - auf einem normalen Switch dagegen
        # ueblich, deshalb nur bei stp="none" pruefen.
        :local nostp ([:tostr ($cfmHost->"stp")] = "none")
        :local uvid ({})
        :local trunks ({})
        :local specs ({})
        :foreach p,sp in=($cfmHost->"ports") do={ :set ($specs->[:len $specs]) ({$p;$sp}) }
        :if ([:len [:tostr ($cfmHost->"portDefault")]] > 0) do={ :set ($specs->[:len $specs]) ({"portDefault";($cfmHost->"portDefault")}) }
        :foreach nm,x in=$psx do={ :if ([:len [:tostr ($x->"alt")]] > 0) do={ :set ($specs->[:len $specs]) ({("portSwitch " . $nm);($x->"alt")}) } }
        :foreach ps in=$specs do={
          :local sp [:tostr ($ps->1)]
          :local pn $sp; :local arg ""
          :local c [:find $sp ":"]
          :if ([:typeof $c] != "nil") do={ :set pn [:pick $sp 0 $c]; :set arg [:pick $sp ($c + 1) [:len $sp]] }
          :local pr ($cfmProfiles->$pn)
          :if ([:typeof $pr] != "array") do={ :set ($err->[:len $err]) ({%CHK165 n=[$cfmLower $n] ps=($ps->0) sp=$sp%}) } else={
            :if ([:tostr ($pr->"untag")] = "arg" and [:typeof ($cfmVlans->$arg)] != "array") do={ :set ($err->[:len $err]) ({%CHK166 n=[$cfmLower $n] ps=($ps->0) arg=$arg%}) }
            # isoliertes VLAN ungetaggt an einem Port mit weiteren getaggten VLANs: kein Client-Port (DP3.1)
            :if ([:tostr ($pr->"untag")] = "arg" and [:tostr ($cfmVlans->$arg->"isolate")] = "yes" and [:len [:tostr ($pr->"tag")]] > 0) do={ :set ($warn->[:len $warn]) ({%CHK167 n=[$cfmLower $n] ps=($ps->0) arg=$arg%}) }
            :if ($nostp) do={
              :if ([:tostr ($pr->"untag")] = "arg") do={
                :if ([:typeof ($uvid->$arg)] != "nothing") do={
                  :set ($warn->[:len $warn]) ({%CHK168 n=[$cfmLower $n] arg=($uvid->$arg) ps=($ps->0) arg2=$arg%})
                } else={ :set ($uvid->$arg) ($ps->0) }
              }
              :if ([:len [:tostr ($pr->"tag")]] > 0) do={ :set ($trunks->($ps->0)) 1 }
            }
          }
        }
        :if ([:len $trunks] > 1) do={
          :set ($warn->[:len $warn]) ({%CHK169 n=[$cfmLower $n]%})
        }
        # Bonds (DP2.1): Modus, Slaves (nicht doppelt, nicht zugleich unter ports), Profil unter ports
        :local hsl ({})
        :foreach bn,bd in=($cfmHost->"bonds") do={
          :local bw ({%CHK170 n=[$cfmLower $n] bn=$bn%})
          :local md [:tostr ($bd->"mode")]
          :if ([:len $md] > 0 and $md != "802.3ad" and $md != "active-backup") do={ :set ($err->[:len $err]) ({%CHK171 bw=$bw md=$md%}) }
          :if ([:len [:tostr ($bd->"slaves")]] = 0) do={ :set ($err->[:len $err]) ({%CHK172 bw=$bw%}) }
          :foreach x in=[:toarray ($bd->"slaves")] do={
            :if ([:typeof ($hsl->$x)] != "nothing") do={ :set ($err->[:len $err]) ({%CHK173 bw=$bw x=$x x2=($hsl->$x)%}) }
            :set ($hsl->$x) $bn
            :if ([:typeof ($cfmHost->"ports"->$x)] != "nothing") do={ :set ($warn->[:len $warn]) ({%CHK174 bw=$bw x=$x%}) }
          }
          :local pp [:tostr ($bd->"primary")]
          :if ([:len $pp] > 0 and [:typeof ($hsl->$pp)] = "nothing") do={ :set ($err->[:len $err]) ({%CHK175 bw=$bw pp=$pp%}) }
          :if ([:typeof ($cfmHost->"ports"->$bn)] = "nothing") do={ :set ($warn->[:len $warn]) ({%CHK176 bw=$bw%}) }
        }
        # MLAG (DP2.2): Ports aus mlag.rsc nicht zugleich im Hostfile, kein stp=none
        :local hm [$cfmMlagOf $n]
        :if ([:len $hm] > 0) do={
          :local mw ("mlag.rsc: " . ($hm->"pair") . ": " . $n . ": ")
          :local mps ({})
          :foreach x in=[:toarray ($hm->"peerSlaves")] do={ :set ($mps->$x) ($hm->"peer") }
          :foreach bn,bd in=($hm->"bonds") do={
            :foreach x in=[:toarray ($bd->"slaves")] do={
              :if ([:typeof ($mps->$x)] != "nothing") do={ :set ($err->[:len $err]) ({%CHK177 mw=$mw x=$x x2=($mps->$x) bn=$bn%}) }
              :set ($mps->$x) $bn
            }
            :if ([:typeof ($cfmHost->"bonds"->$bn)] != "nothing" or [:typeof ($cfmHost->"ports"->$bn)] != "nothing") do={ :set ($err->[:len $err]) ({%CHK178 mw=$mw bn=$bn%}) }
          }
          :foreach x,bn in=$mps do={
            :if ([:typeof ($hsl->$x)] != "nothing" or [:typeof ($cfmHost->"ports"->$x)] != "nothing") do={ :set ($err->[:len $err]) ({%CHK179 mw=$mw x=$x bn=$bn%}) }
          }
          :if ([:tostr ($cfmHost->"stp")] = "none") do={ :set ($err->[:len $err]) ({%CHK217 mw=$mw%}) }
          :local sp [:tostr ($hm->"stp")]
          :if ([:len $sp] = 0) do={ :set sp [:tostr ($cfmHost->"stpPrio")] }
          :if ([:len $sp] = 0) do={ :set sp "0x8000" }
          :set ($mstp->$n) [:tonum $sp]
        }
        # erwartete Verkabelung ("links", DU1.1): Gegenstelle sollte im Inventar stehen
        :foreach lp,lw in=($cfmHost->"links") do={
          :local pe [:tostr $lw]
          :local c2 [:find $pe ":"]
          :if ([:typeof $c2] != "nil") do={ :set pe [:pick $pe 0 $c2] }
          :if ($pe != "-" and [:typeof ($inv->$pe)] != "array") do={ :set ($warn->[:len $warn]) ({%CHK180 n=[$cfmLower $n] lp=$lp pe=$pe%}) }
        }
        # eigene Radios des CAPsMAN (TODO 24): wirken nur auf dem CAPsMAN
        :if ([:tostr ($cfmHost->"capsmanRadios")] = "yes") do={
          :local rl ("," . [:tostr ($d->"role")] . ",")
          :if (!($rl ~ ",capsman,") and !($rl ~ ",manager,")) do={ :set ($warn->[:len $warn]) ({%CHK181 n=[$cfmLower $n]%}) }
        }
      }
    }
  }
  # MLAG-Paare (DP2.2): zwei Knoten aus dem Inventar im selben Ring, Primary einer davon, Peer- und
  # Bond-Ports je Knoten, mlag-id eindeutig, gleiche STP-Priorität, Knoten nur in einem Paar
  :local mnode ({})
  :foreach pn,p in=$cfmMlag do={
    :local mw ("mlag.rsc: " . $pn . ": ")
    :local pk do={ :if ([:typeof $1] = "array") do={ :return [:tostr ($1->$2)] }; :return [:tostr $1] }
    :local nodes [:toarray ($p->"nodes")]
    :if ([:len $nodes] != 2) do={ :set ($err->[:len $err]) ({%CHK182 mw=$mw%}) } else={
      :foreach x in=$nodes do={
        :if ([:typeof ($inv->$x)] != "array") do={ :set ($err->[:len $err]) ({%CHK183 mw=$mw x=$x%}) }
        :if ([:typeof ($mnode->$x)] != "nothing") do={ :set ($err->[:len $err]) ({%CHK184 mw=$mw x=$x x2=($mnode->$x)%}) }
        :set ($mnode->$x) $pn
        :if ([:len [$pk ($p->"peer") $x]] = 0) do={ :set ($err->[:len $err]) ({%CHK185 mw=$mw x=$x%}) }
      }
      :local n0 [:pick $nodes 0]; :local n1 [:pick $nodes 1]
      :local r0 [:tostr ($inv->$n0->"ring")]; :local r1 [:tostr ($inv->$n1->"ring")]
      :if ([:len $r0] = 0) do={ :set r0 "2" }
      :if ([:len $r1] = 0) do={ :set r1 "2" }
      :if ($r0 != $r1) do={ :set ($err->[:len $err]) ({%CHK186 mw=$mw n0=$n0 r0=$r0 n1=$n1 r1=$r1%}) }
      :if ([:typeof [:find $nodes [:tostr ($p->"primary")]]] = "nil") do={ :set ($err->[:len $err]) ({%CHK187 mw=$mw n0=$n0 n1=$n1%}) }
      :if ([:typeof ($mstp->$n0)] = "num" and [:typeof ($mstp->$n1)] = "num" and ($mstp->$n0) != ($mstp->$n1)) do={ :set ($err->[:len $err]) ({%CHK188 mw=$mw n0=$n0 n1=$n1%}) }
      :local ids ({})
      :foreach bn,bd in=($p->"bonds") do={
        :local id [:tonum ($bd->"id")]
        :if ([:typeof $id] != "num" or $id < 1) do={ :set ($err->[:len $err]) ({%CHK189 mw=$mw bn=$bn%}) } else={
          :if ([:typeof ($ids->[:tostr $id])] != "nothing") do={ :set ($err->[:len $err]) ({%CHK220 mw=$mw id=$id a=($ids->[:tostr $id]) bn=$bn%}) }
          :set ($ids->[:tostr $id]) $bn
        }
        :foreach x in=$nodes do={ :if ([:len [$pk ($bd->"ports") $x]] = 0) do={ :set ($err->[:len $err]) ({%CHK190 mw=$mw bn=$bn x=$x%}) } }
        :local pe [$profOk ($bd->"profile")]
        :if ([:len $pe] > 0) do={ :set ($err->[:len $err]) ($mw . "bonds " . $bn . ": " . $pe) }
      }
    }
  }
  # CAPsMAN (DW1.5): höchstens ein Gerät mit Rolle capsman (kein Standby: ein zweiter aktiver CAPsMAN
  # verteilt eine zweite CA, CAPs hängen dann am falschen). Ohne übernimmt übergangsweise der Primary.
  :if ([:len ($cfmWifi->"ssids")] > 0) do={
    :local cmn ({})
    :foreach n,d in=$inv do={ :if (("," . [:tostr ($d->"role")] . ",") ~ ",capsman,") do={ :set ($cmn->[:len $cmn]) $n } }
    :if ([:len $cmn] = 0) do={ :set ($warn->[:len $warn]) {%CHK191%} }
    :if ([:len $cmn] > 1) do={ :set ($err->[:len $err]) ({%CHK192 cmn=[:tostr $cmn]%}) }
  }
  # Benachrichtigungen (DU4.1): URL mit http(s)://, Zeiten lesbar
  :local nfy ($cfmG->"notify")
  :if ([:typeof $nfy] = "array") do={
    :local nu [:tostr ($nfy->"url")]
    :if ([:len $nu] > 0 and !($nu ~ "^https?://[^/]+")) do={ :set ($err->[:len $err]) ({%CHK193 nu=$nu%}) }
    :foreach nk in={"stale";"licWarn";"tlsWarn"} do={
      :local nv [:tostr ($nfy->$nk)]
      :local tok false
      :onerror x in={ :if ([:typeof [:totime $nv]] = "time") do={ :set tok true } } do={}
      :if ([:len $nv] > 0 and !$tok) do={ :set ($err->[:len $err]) ({%CHK194 nk=$nk nv=$nv%}) }
    }
  } else={ :if ([:typeof $nfy] != "nothing") do={ :set ($err->[:len $err]) {%CHK195%} } }
  # API-Zugang auf dem CAPsMAN (DU2.1): Adressen gültig, Passwort im Vault
  :local capi ($cfmG->"capsmanApi")
  :if ([:typeof $capi] = "array") do={
    :if ([:len ($capi->"from")] > 0) do={
      :foreach a in=($capi->"from") do={
        :local ip [:tostr $a]
        :if ([:typeof [:find $ip "/"]] != "nil") do={ :set ip [:pick $ip 0 [:find $ip "/"]] }
        :if ([:typeof [:toip $ip]] != "ip") do={ :set ($err->[:len $err]) ({%CHK196 a=$a%}) }
      }
      :local au [:tostr ($capi->"user")]
      :if ([:len $au] = 0) do={ :set au "homeassistant" }
      :if ([:typeof ($cfmG->"users"->$au)] != "nothing") do={ :set ($err->[:len $err]) ({%CHK197 au=$au%}) }
      :if ([:len [$cfmVaultGet ("user." . $au)]] = 0) do={ :set ($warn->[:len $warn]) ({%CHK198 au=$au%}) }
    }
  }
  # SNMPv3 für LibreNMS (TODO 54): Adressen, Protokoll, Passwörter im Vault (RouterOS: mindestens 8 Zeichen)
  :local snmp ($cfmG->"snmp")
  :if ([:typeof $snmp] = "array") do={
    :if ([:len ($snmp->"from")] > 0) do={
      :foreach a in=($snmp->"from") do={
        :local ip [:tostr $a]
        :if ([:typeof [:find $ip "/"]] != "nil") do={ :set ip [:pick $ip 0 [:find $ip "/"]] }
        :if ([:typeof [:toip $ip]] != "ip") do={ :set ($err->[:len $err]) ({%CHK199 a=$a%}) }
      }
      :local sa [:tostr ($snmp->"auth")]
      :if ([:len $sa] > 0 and !($sa ~ "^(SHA1|SHA256|SHA384|SHA512)\$")) do={ :set ($err->[:len $err]) ({%CHK200 sa=$sa%}) }
      :foreach k in={"snmp.auth";"snmp.priv"} do={
        :local pw [$cfmVaultGet $k]
        :if ([:len $pw] = 0) do={ :set ($warn->[:len $warn]) ({%CHK201 k=$k%}) } else={
          :if ([:len $pw] < 8) do={ :set ($err->[:len $err]) ({%CHK202 k=$k%}) }
        }
      }
    }
  } else={ :if ([:typeof $snmp] != "nothing") do={ :set ($err->[:len $err]) {%CHK203%} } }
  # Zertifikate (DS3.6) und NetBox-Zugang (DT2.3): Prüfung in lib/mgr-tls.rsc bzw. lib/mgr-netbox.rsc
  :global cfmCheckTls; :global cfmCheckNetbox
  :if ([:typeof $cfmCheckTls] != "nothing") do={
    :local ct [$cfmCheckTls w=$w]
    :foreach e in=($ct->"err") do={ :set ($err->[:len $err]) $e }
    :foreach e in=($ct->"warn") do={ :set ($warn->[:len $warn]) $e }
  }
  :if ([:typeof $cfmCheckNetbox] != "nothing") do={
    :local ct [$cfmCheckNetbox w=$w]
    :foreach e in=($ct->"err") do={ :set ($err->[:len $err]) $e }
    :foreach e in=($ct->"warn") do={ :set ($warn->[:len $warn]) $e }
  }
  # Leases von außen (TODO 102, DN1.3): Prüfung in lib/mgr-lease.rsc
  :global cfmCheckLease
  :if ([:typeof $cfmCheckLease] != "nothing") do={
    :local ct [$cfmCheckLease w=$w]
    :foreach e in=($ct->"err") do={ :set ($err->[:len $err]) $e }
    :foreach e in=($ct->"warn") do={ :set ($warn->[:len $warn]) $e }
  }
  :local slf [:tostr ($cfmG->"syslogFormat")]
  :if ([:len $slf] > 0 and $slf != "syslog" and $slf != "default") do={ :set ($err->[:len $err]) ({%CHK204 slf=$slf%}) }
  # WLAN-Debug-Log (DU3.5): {"<Gerät>"=<RAM-Zeilen>}; der Name muss genau so im Inventar stehen (die Rolle vergleicht
  # mit dem eigenen Namen)
  :local wdg ($cfmG->"wifiDebug")
  :if ([:typeof $wdg] = "array") do={
    :foreach dn,ln in=$wdg do={
      :if ([:typeof ($inv->$dn)] != "array") do={ :set ($warn->[:len $warn]) ({%CHK205 dn=$dn%}) }
      :local n [:tonum $ln]
      :if ([:typeof $n] != "num" or $n < 1000 or $n > 100000) do={ :set ($err->[:len $err]) ({%CHK206 dn=$dn ln=[:tostr $ln]%}) }
    }
    :if ([:len $wdg] > 0) do={ :set ($note->[:len $note]) ({%CHK207 wdg=[:len $wdg]%}) }
  } else={ :if ([:typeof $wdg] != "nothing" and [:len [:tostr $wdg]] > 0) do={ :set ($err->[:len $err]) {%CHK208%} } }
  # WLAN (lib/mgr-checkw.rsc, TODO 73): aus demselben Stand wie die Daten laden - $cfmRelease importiert
  # nur diese Datei aus work/, die installierte WLAN-Prüfung wäre nach einem Framework-Update veraltet.
  # Fehlt die Datei im Stand (Probelauf aus einem alten Verzeichnis), prüft die installierte.
  :if ([$fex ($w . "/lib/mgr-checkw.rsc")]) do={ :onerror e in={ [[:parse [/file/get ($w . "/lib/mgr-checkw.rsc") contents]]] } do={ :set ($err->[:len $err]) ("lib/mgr-checkw.rsc: " . $e) } }
  :global cfmCheckWifi
  :if ([:typeof $cfmCheckWifi] = "nothing") do={ :set ($err->[:len $err]) {%CHK209%} } else={
    :local cw [$cfmCheckWifi inv=$inv]
    :foreach x in=($cw->"err") do={ :set ($err->[:len $err]) $x }
    :foreach x in=($cw->"warn") do={ :set ($warn->[:len $warn]) $x }
    :foreach x in=($cw->"note") do={ :set ($note->[:len $note]) $x }
  }
  # WireGuard (lib/mgr-checkn.rsc: Admin-Peers, Standortkopplung, DynDNS), aus demselben Stand wie oben
  :if ([$fex ($w . "/lib/mgr-checkn.rsc")]) do={ :onerror e in={ [[:parse [/file/get ($w . "/lib/mgr-checkn.rsc") contents]]] } do={ :set ($err->[:len $err]) ("lib/mgr-checkn.rsc: " . $e) } }
  :global cfmCheckNet
  :if ([:typeof $cfmCheckNet] = "nothing") do={ :set ($err->[:len $err]) {%CHK210%} } else={
    :local cn [$cfmCheckNet z=$zones vrr=$vrr]
    :foreach x in=($cn->"err") do={ :set ($err->[:len $err]) $x }
    :foreach x in=($cn->"warn") do={ :set ($warn->[:len $warn]) $x }
    :global cfmCheckLower
    :foreach x in=[$cfmCheckLower b=$b w=$w] do={ :set ($err->[:len $err]) $x }
    :global cfmCheckDnsRec
    :local cd [$cfmCheckDnsRec w=$w]
    :foreach x in=($cd->"err") do={ :set ($err->[:len $err]) $x }
    :foreach x in=($cd->"warn") do={ :set ($warn->[:len $warn]) $x }
  }
  # Persönliche Admin-SSH-Keys je User (work/authorized_keys.<user>, OpenSSH-Format, DS3.3): optional,
  # grobe Zeilenprüfung (kein RouterOS-Skript, daher kein :parse möglich). RouterOS kennt nur
  # rsa, ed25519 und ed25519-sk.
  :foreach f in=[/file/find where name~("^" . $w . "/authorized_keys\\.") and type!="directory"] do={
    :local fn [/file/get $f name]
    :local rel [:pick $fn ([:len $w] + 1) [:len $fn]]
    :local u [:pick $rel 16 [:len $rel]]
    :if ([:typeof ($cfmG->"users"->$u)] = "nothing" and $u != "cfm-cert" and $u != "cfm-netbox" and $u != "cfm-lease") do={ :set ($warn->[:len $warn]) ({%CHK211 rel=$rel u=$u%}) }
    :if ($u = "cfm-cert" and [:typeof ($cfmG->"users"->$u)] != "nothing") do={ :set ($err->[:len $err]) {%CHK212%} }
    :if ($u = "cfm-lease" and [:typeof ($cfmG->"users"->$u)] != "nothing") do={ :set ($err->[:len $err]) {%CHK213%} }
    :if ($u = "cfm-netbox" and [:typeof ($cfmG->"users"->$u)] != "nothing") do={ :set ($err->[:len $err]) {%CHK214%} }
    :local ln 0
    :local t ([/file/get $f contents] . "\n")
    :while ([:len $t] > 0) do={
      :set ln ($ln + 1)
      :local p [:find $t "\n"]
      :local l [:pick $t 0 $p]
      :set t [:pick $t ($p + 1) [:len $t]]
      :if ([:len $l] > 0 and [:pick $l ([:len $l] - 1) [:len $l]] = "\r") do={ :set l [:pick $l 0 ([:len $l] - 1)] }
      :if ([:len $l] > 0 and [:pick $l 0 1] != "#") do={
        :local ok false
        :if ($l ~ "^(ssh-ed25519|ssh-rsa|sk-ssh-ed25519@openssh\\.com) [A-Za-z0-9+/]+=*( |\$)") do={ :set ok true }
        :if (!$ok) do={ :set ($err->[:len $err]) ({%CHK215 rel=$rel ln=$ln%}) }
      }
    }
  }

  :foreach m,why in=$fneed do={
    :if (![$fex ($w . "/lib/" . $m . ".rsc")]) do={ :set ($err->[:len $err]) ({%CHK216 m=$m why=$why%}) }
  }

  # Hostfiles setzen u.U. Overrides in cfmG -> Daten neu laden
  :onerror e in={ $cfmLoadData ver=0 dir=$dir } do={}
  :return ({"err"=$err;"warn"=$warn;"note"=$note})
}
