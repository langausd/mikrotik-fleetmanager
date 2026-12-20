# ============================================================
# cfm lib/agent.rsc – Geräte-Agent (installiert als Skript "cfm-agent")
# Läuft beim Boot, alle <interval> und per Push-Trigger vom Manager.
#
#  1. Manifest live/m/<serial>.mf vom ersten erreichbaren Manager holen
#  2. MAC mit Geräteschlüssel (cfm:key) prüfen – sonst verwerfen
#  3. Neu/geändert (oder Reapply fällig)? -> Dateien laden, SHA-512 prüfen
#  4. /system backup save, Watchdog scharf schalten
#  5. lib + Daten + Host + Rollen importieren, verwaiste Objekte entfernen
#     Fehler -> Version als "bad" merken, Rollback per /system backup load
#  6. Erreichbarkeit bestätigen -> Watchdog aus; sonst Rollback nach Timeout
#  7. RouterOS-Auftrag im Manifest ("ros", $cfmUpgrade)? -> Pakete vom Manager laden,
#     Neustart sofort oder zum Zeitpunkt at (Scheduler cfm-upgrade)
#  8. AP mit isolierten VLANs: neu angelegte WLAN-Interfaces in cfm-iso nachtragen (DP3.1.1)
#  9. Status (JSON) + Export (ohne Secrets) nach cfm/out/ – der Manager holt sie ab
#
# Modus über :global cfmArg (wird vom Aufrufer gesetzt, hier gelöscht):
#   ""  normal | "force" erzwingt Apply (auch "bad") | "wd" Watchdog
#   {"mode"="audit";"op"="report|mark|purge";"sel"="all|A1,A3"}
#   {"mode"="plan"}  Probelauf mit plan/m/<serial>.mf: zeigt Änderungen, wendet nichts an
# ============================================================
:global cfmConf; :global cfmArg; :global cfmMf; :global cfmDl; :global cfmDir; :global cfmTmp

:local arg $cfmArg
:set cfmArg

# Datei robust lesen (DG4.4.1): per Name, sonst über die Dateiliste; must=yes bis zu 5 Versuche. $1=Datei,
# p=Eigenschaft (contents). Begründung und gleiche Fassung in lib/lib.rsc (dort für Rollen, hier vor deren Import)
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
  # über den Namen statt /file/find (TODO 21, auf dem Manager liegen Hunderte Dateien). Eine gelöschte
  # Datei liefert /file/get u.U. weiter als Eintrag ohne Namen - dann neu anlegen
  :local ex false
  :onerror e in={ :if ([:len [/file/get $1 name]] > 0) do={ :set ex true } } do={}
  :if ($ex) do={ :onerror e in={ /file/set $1 contents=$2 } do={ /file/add name=$1 contents=$2 } } else={
    # "file already exists": per Name nicht greifbar (DG4.4.1)
    :onerror e in={ /file/add name=$1 contents=$2 } do={
      :local id [/file/find where name=$1]
      :if ([:len $id] = 0) do={ :error $e }
      /file/set ($id->0) contents=$2
      :log info ({%APL075 f=$1 t=1%})
    }
  }
}

# Text in ASCII für das Log (Remote-Syslog macht aus Nicht-ASCII "?", DU3.4): für Meldungstexte, die erst in einer
# Variablen landen (der Generator schreibt nur Texte direkt im Log-Aufruf um, DG1.7.2). Gleiche Fassung wie in
# lib/mgr-core.rsc (dort für Manager-Sitzungen ohne Agent-Lauf), Abgleich mit ASCII_MAP in tools/i18n-test.py.
:global cfmAsc do={
  :local s [:tostr $1]
  :if ([:typeof [:find $s "\C3"]] = "nil" and [:typeof [:find $s "\E2"]] = "nil" and [:typeof [:find $s "\C2"]] = "nil") do={ :return $s }
  # Paare statt Schlüssel: RouterOS verstümmelt Array-Schlüssel aus Escape-Bytes ("\C3\A4"="ae" wird Länge 1, Wert false)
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

# SFTP zum Manager (Key-Login als cfmd-<name>). r=Pfad auf dem Manager (relativ zu cfm/, mit
# abs="yes" relativ zur Wurzel), l=lokale Datei, up="yes" = Upload, prefer=zuerst zu
# probierender Manager. Rückgabe: benutzter Manager
# Eigene Adressen überspringen, wenn es den Geräte-User hier nicht gibt: Der Agent eines Backup-Managers
# stünde sonst selbst in der Liste und scheiterte an der Anmeldung (TODO 44). Der Primary hat den User
# und holt seine Dateien weiter per SFTP bei sich selbst.
# Backup-Manager: Zieht er gerade seinen Spiegel (Sperre cfmMirBusy, mgr-auto), erst warten (bis 5 min). Der
# SFTP-Server des Primary beantwortet solange keine weiteren Downloads; dauerte der Spiegel länger als die
# Wiederholungen (2 min, z.B. während einer Release auf dem Primary), meldete der Agent "kein Manager
# erreichbar" (Labor-Wackler 14b/14c, 2026-12-03).
:global cfmFetch do={
  :global cfmConf; :global cfmMirBusy
  :local mw 0
  :while ([:typeof $cfmMirBusy] = "num" and $mw < 60) do={ :delay 5s; :set mw ($mw + 1) }
  :local own ({})
  :if ([:len [/user/find where name=($cfmConf->"user")]] = 0) do={
    :foreach i in=[/ip/address/find] do={
      :local a [:tostr [/ip/address/get $i address]]
      :set ($own->[:pick $a 0 [:find $a "/"]]) 1
    }
  }
  :local order ({})
  :if ([:len $prefer] > 0 and [:typeof ($own->$prefer)] = "nothing") do={ :set ($order->0) $prefer }
  :foreach m in=($cfmConf->"mgrs") do={ :if ($m != $prefer and [:typeof ($own->$m)] = "nothing") do={ :set ($order->[:len $order]) $m } }
  # Zweiter Durchgang nur nach einem Timeout: SFTP zur eigenen Adresse (Agent auf dem Manager) bricht vereinzelt mit
  # "connection timeout" ab (CHR 7.25.2, ~2 %, unter Last öfter) - der Probelauf scheiterte daran mit APL015. Fehlende
  # Dateien ("no such file", optionale Dateien) holt er nicht noch einmal.
  :local pass 0
  :local tmo true
  :while ($tmo and $pass < 2) do={
    :set tmo false
    :if ($pass > 0) do={ :delay 2s }
    :set pass ($pass + 1)
    :foreach m in=$order do={
      :local ok false
      :local url ("sftp://" . $m . "/" . ($cfmConf->"path") . "/" . $r)
      :if ($abs = "yes") do={ :set url ("sftp://" . $m . "/" . $r) }
      :onerror e in={
        :if ($up = "yes") do={
          /tool/fetch url=$url user=($cfmConf->"user") src-path=$l upload=yes as-value
        } else={
          /tool/fetch url=$url user=($cfmConf->"user") dst-path=$l as-value
        }
        :set ok true
      } do={ :if ($e ~ "timeout") do={ :set tmo true } }
      :if ($ok) do={ :return $m }
    }
  }
  :return ""
}

# Status + (optional) Export lokal ablegen (<cfmTmp>/out/, TODO 129). Der Manager holt beides per
# SFTP ab ($cfmCollect) – Geräte haben am Manager bewusst nur Lesezugriff.
:global cfmReport do={
  :global cfmWrite; :global cfmTmp
  :local d $cfmTmp
  :local s $st
  :set ($s->"serial") $serial
  :set ($s->"target") $target
  :set ($s->"sv") $sv
  # RouterOS 7.25 meldet die Version ohne Kanal ("7.25.1" statt "7.24.5 (stable)"); :deserialize machte
  # beim Manager daraus eine IP-Adresse (7.25.0.1, "7.25" -> 7.0.0.25). Mit dem Kanal bleibt sie Text,
  # der Manager schneidet beim ersten Leerzeichen ab
  :local ros [/system/resource/get version]
  :if ([:typeof [:find $ros " "]] = "nil") do={
    :local ch "-"
    :onerror e in={ :set ch [/system/package/update/get channel] } do={}
    :set ros ($ros . " (" . $ch . ")")
  }
  # rsc-check: erlaubt json-typ (Kanal dahinter, siehe oben)
  :set ($s->"ros") $ros
  :set ($s->"model") [/system/resource/get board-name]
  # Routerboard-Modell (z.B. C52iG-5HaxD2HaxD statt "hAP ax²"): damit findet der NetBox-Import den Gerätetyp der
  # Device-Type-Library (DT2.3). CHR/x86 kennen /system/routerboard nicht - schon das Einlesen scheitert, daher :parse
  :onerror e in={ :set ($s->"rb") [[:parse ":return [/system/routerboard/get model]"]] } do={}
  # Bridge-MAC (DP3.1): Daran erkennen die Filter isolierter VLANs die Router (der Manager schreibt die MACs
  # der Router ins Manifest). Bleibt bei :deserialize Text (Labor 2026-10-12)
  :onerror e in={ :set ($s->"mac") [:tostr [/interface/bridge/get [find where name="bridge"] mac-address]] } do={}
  :set ($s->"seen") $now
  # Architektur + installierte Pakete: daraus stellt der Manager RouterOS-Pakete bereit
  :set ($s->"arch") [/system/resource/get architecture-name]
  :local pk ({})
  :onerror e in={
    :foreach i in=[/system/package/find where !disabled and !available] do={ :set ($pk->[:len $pk]) [/system/package/get $i name] }
  } do={ :foreach i in=[/system/package/find] do={ :set ($pk->[:len $pk]) [/system/package/get $i name] } }
  :set ($s->"pkgs") $pk
  # freier Platz für RouterOS-Pakete ($cfmUpgrade, TODO 38). Mit flash/-Verzeichnis liegt die Wurzel
  # (Ablage der Pakete) im RAM, free-hdd-space beschreibt sie dann nicht -> keine Angabe
  :if (!($d ~ "^flash/")) do={ :set ($s->"fs") [/system/resource/get free-hdd-space] }
  # Nachbarn je physischem Port ($cfmLinks): {Port;Identität;Port der Gegenseite;"m"MAC;Plattform}
  # (interface ist bei Bridge-Ports eine Liste "ether2;bridge", interface-name z.B. "bridge/ether3")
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
  # Ethernet-Ports des Geräts (NetBox-Abgleich, TODO 55): Der Export nennt nur Ports mit eigener Einstellung
  :local eth ({})
  :onerror e in={ :foreach i in=[/interface/ethernet/find] do={ :set ($eth->[:len $eth]) [/interface/ethernet/get $i name] } } do={}
  :set ($s->"eth") $eth
  # Von BPDU-Guard gesperrte Bridge-Ports (TODO 100): RouterOS setzt die Rolle auf disabled und schreibt den Grund in
  # about; der Port bleibt inaktiv, bis ihn jemand aus- und wieder einschaltet - im Log steht es nur einmal
  :local bg ({})
  :onerror e in={ :foreach i in=[/interface/bridge/port/find where inactive and !disabled and about~"BPDU guard"] do={ :set ($bg->[:len $bg]) [:tostr [/interface/bridge/port/get $i interface]] } } do={}
  :if ([:len $bg] > 0) do={ :set ($s->"bpdu") $bg }
  # APs: aktueller Kanal je Radio ($cfmChannels, $cfmWifiScan), {Radio;"c"Kanal}. Ein CAPsMAN meldet nur
  # seine eigenen Radios, wenn sie senden (capsmanRadios, TODO 46) - seine Interface-Liste enthält
  # auch die aller CAPs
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
       # virtuelle APs (master-interface gesetzt) haben keinen eigenen Kanal (TODO 91: leere Zeilen in $cfmChannels)
       :local mi ""
       :onerror e3 in={ :set mi [:tostr [/interface/wifi/get $i master-interface]] } do={}
       :if ([:len $mi] = 0) do={
        :local ch ""
        # Unter CAPsMAN liefert monitor kein Feld channel, nur about "… channel: 2472/ax"
        # (Hardware 2026-10-03) - dann daraus lesen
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
    # Lokaler Fallback (DW1.6): CAP eingeschaltet, aber mit keinem CAPsMAN verbunden -> die Radios senden
    # mit der lokalen Kopie der Master-SSID, weitere nur mit fallback (DW1.12) ($cfmStatus: "WLAN lokal", TODO 40d)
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
  # status.json zuerst: legt cfm/out/ an (auf frischen Geräten sonst "invalid file name" beim Export)
  $cfmWrite ($d . "/out/status.json") [:serialize to=json $s]
  :if ($exp = true) do={
    :onerror e in={ /export terse file=($d . "/out/export") } do={ :log warning ({%APL002 e=$e%}) }
  }
  :return true
}

# Manifest prüfen: MAC = sha512(Geräteschlüssel . sha512(Body)). $1=Datei, key= -> Manifest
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

# Dateien eines Manifests (mf=) nach d= laden und per SHA-512 prüfen (mgr= bevorzugt). Was dort vom
# letzten Lauf schon mit dem richtigen Hash liegt, bleibt (DG4.4): Jeder SFTP-Abruf dauert mindestens
# 1 s, auch für kleine Dateien - ein Apply lud sonst jedes Mal alle Dateien neu. Dateien, die das
# Manifest nicht nennt, kommen weg (base prüft z.B. nur, ob authorized_keys.<user> da ist).
# Geänderte Dateien überschreibt /tool/fetch an Ort und Stelle: Gelöscht und gleich unter demselben
# Namen neu geladen, fand /file/get sie später im Apply nicht mehr ("no such item" in roles/manager.rsc,
# Hardware 7.25, 2026-10-28; nach dem Neustart des Rollbacks war die Datei wieder lesbar).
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
      # bis zu fünf Versuche: ein Download kann unvollständig gelesen werden; nach einem Fehlschlag
      # exponentiell warten (8/16/32/64 s, zusammen 2 min) - solange ein Backup-Manager seinen Spiegel
      # zieht (~1 min), beantwortet der SFTP-Server des Primary keine weiteren Downloads (TODO 44)
      :local ok false
      :local info ""
      :local w 8s
      :for t from=1 to=5 do={
        :if (!$ok) do={
          :if ($t > 1) do={ :delay $w; :set w ($w * 2) }
          :if ([$cfmFetch r=($src . "/" . ($fe->0)) l=$lp prefer=$mgr] != "") do={
            :delay 300ms
            # nicht lesbar: wie ein unvollständiger Download, neu laden (DG4.4.1)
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

# lib + Daten + Host + Rollen aus d= importieren (Reihenfolge laut Manifest mf=), danach
# verwaiste Objekte entfernen. skip="post": *.post.rsc überspringen (Probelauf).
# Die cfm-Objekte, die eine *.post.rsc anlegt, merkt sich der echte Lauf in <cfm>/post.json.
# Der Probelauf behält genau diese, statt sie als verwaist zu melden (DG3.4).
# Rückgabe: "" oder "<datei>: <fehler>"
# cfmApplyBusy: Auf dem Manager teilen sich Apply und Manager-Funktionen die globalen Variablen
# (cfmG, Bibliothek); $cfmLoadData wartet, solange sie gesetzt ist (Labor 2026-10-11: ein Import
# von global.rsc mitten im Apply nahm cm1 die Werte seines Hostfiles, base sperrte admin)
# cfmMgrData: Gegenrichtung. Ein Manager-Befehl, der gerade Daten oder Hostfiles importiert ($cfmCheck,
# $cfmShow, $cfmLoadData), setzt einen Zeitstempel; der Apply wartet, solange er jünger als 30 s ist
# (höchstens 120 s). Sonst bekäme der Apply z.B. das Hostfile eines anderen Geräts in cfmHost.
:global cfmImportAll do={
  :global cfmMgrData
  :local mw 0
  :while ([:typeof $cfmMgrData] = "num" and $cfmMgrData > 0 and (([:tonsec [:timestamp]] / 1000000000) - $cfmMgrData) < 30 and $mw < 120) do={ :delay 1s; :set mw ($mw + 1) }
  :if ($mw >= 120) do={ :log warning {%APL008%} } else={
    :if ($mw > 0) do={ :log info ({%APL009 mw=$mw%}) }
  }
  :global cfmApplyBusy; :set cfmApplyBusy true
  :global cfmHost; :set cfmHost ({})
  # optionale Datendatei (DN1.1): ohne sie keine alten Werte aus einem früheren Lauf behalten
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
            # Schlüssel, die erst diese Datei gesehen hat = ihre Objekte
            :local keys ({})
            :foreach m,ks in=$cfmSeen do={
              :foreach k,x in=$ks do={
                :if ([:typeof ($pre->($m . "|" . $k))] = "nothing") do={
                  :if ([:typeof ($keys->$m)] = "nothing") do={ :set ($keys->$m) ({}) }
                  :set ($keys->$m->$k) 1
                }
              }
            }
            # nur für den Probelauf: ein Schreibfehler darf den Apply nicht zurückrollen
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
# per Name statt /file/find: die Suche prüft jede Datei (auf dem Manager Hunderte, DG4.1). Geräte mit wenig Flash
# (hEX, hAP ac lite …) halten die Wurzel im RAM, nur flash/ bleibt über einen Neustart. RouterOS meldet flash/ je
# nach Version als "directory" oder "disk" (Hardware 2026-12-07: hEX S 7.23.1 und hEX 7.25.2 "disk") - nur
# "directory" zu prüfen legte die Ablage in den RAM: Nach einem Neustart fehlten state.json und pre.backup.
:onerror e in={ :if ([$cfmFGet "flash" p="type"] ~ "^(directory|disk)\$") do={ :set dir "flash/cfm" } } do={}
:set cfmDir $dir
# Kurzlebiges (Manifeste, Downloads dl/, Probelauf pl/, Ausgaben out/) jeder Lauf neu: auf Geräten mit flash/ in der
# Wurzel = RAM, sonst nutzte es den Flash ab und füllte 16 MB (TODO 129). Auf flash/cfm bleibt nur, was einen Neustart
# überstehen muss: state.json, post.json, Schalterstände, TLS-Schlüssel, pre.backup
:local tmp "cfm"
:set cfmTmp $tmp
:set cfmDl ($tmp . "/dl")
# Umzug aus der RAM-Ablage (Agent bis 0.9.0 auf solchen Geräten): Zustand und Schalterstände übernehmen, die
# Downloads holt der Lauf neu. Danach die alte Ablage leeren - der Manager liest sonst ein veraltetes out/status.json.
:if ($dir != "cfm") do={
  :local mv false
  :onerror e in={ :if ([:len [$cfmFGet ($dir . "/state.json") p="name"]] = 0) do={ :set mv true } } do={ :set mv true }
  :if ($mv) do={ :onerror e in={ :if ([:len [$cfmFGet "cfm/state.json" p="name"]] = 0) do={ :set mv false } } do={ :set mv false } }
  :if ($mv) do={
    :local n 0
    :foreach f in=[/file/find where name~"^cfm/(state\\.json|post\\.json|wifi-local\\.txt|port-[^/]+\\.txt|ssid-[^/]+\\.txt)\$"] do={
      :local fn [/file/get $f name]
      $cfmWrite ($dir . [:pick $fn 3 [:len $fn]]) [/file/get $f contents]
      :set n ($n + 1)
    }
    # nur Dateien des Agents: Ein Backup-Manager auf so einem Gerät hält seine Daten weiter unter cfm/ (meta, archive …)
    :foreach f in=[/file/find where type!="directory" and name~"^cfm/((out|dl)/.*|[^/]+\\.(json|txt|mf|backup))\$"] do={ :onerror e in={ /file/remove $f } do={} }
    :log warning ({%APL073 dir=$dir n=$n%})
  }
  # Kurzlebiges aus flash/cfm (Agent 0.9.1) wegräumen, einmal (TODO 129); ein offener CSR kommt mit nach out/.
  # Nur bekannte Namen: out/ kann Mitschnitte von $cfmSniff enthalten
  :local fl [/file/find where type!="directory" and name~("^" . $dir . "/((dl|pl)/.*|out/(status\\.json|export\\.rsc|plan\\.txt|audit\\.txt|tls\\.csr)|(mf|mf2|plan)\\.mf)\$")]
  :if ([:len $fl] > 0) do={
    :onerror e in={ $cfmWrite ($tmp . "/out/tls.csr") [/file/get [/file/find where name=($dir . "/out/tls.csr")] contents] } do={}
    :foreach f in=$fl do={ :onerror e in={ /file/remove $f } do={} }
    # leere Verzeichnisse dl/, pl/ (samt Unterverzeichnissen) mit; je Durchgang fällt die unterste Ebene
    :for i from=1 to=4 do={ :foreach f in=[/file/find where type="directory" and name~("^" . $dir . "/(dl|pl)(/.*)?\$")] do={ :onerror e in={ /file/remove $f } do={} } }
    :log warning ({%APL077 dir=$dir n=[:len $fl] tmp=$tmp%})
  }
}
:local now ([:tonsec [:timestamp]] / 1000000000)

# Nur ein Lauf gleichzeitig, geprüft über die Job-Liste: gilt unabhängig davon, aus welcher
# Sitzung (Scheduler, Push per SSH) der Lauf kam. Ein übersprungener Lauf, z.B. ein Push
# während eines Applys, wird nach 30 s nachgeholt; ein erzwungener bleibt dabei erzwungen.
:if ([:len [/system/script/job/find where script="cfm-agent"]] > 1 and $arg != "wd") do={
  :log info {%APL012%}
  :put {%APL013%}
  :if ([:len [/system/scheduler/find where name="cfm-agent-retry"]] = 0) do={
    :local ev "/system/scheduler/remove [find where name=cfm-agent-retry]; /system script run cfm-agent"
    :if ($arg = "force") do={ :set ev (":global cfmArg \"force\"; " . $ev) }
    /system/scheduler/add name=cfm-agent-retry interval=30s comment="cfm-sys:retry" on-event=$ev
  }
} else={
:onerror err in={
  :global cfmFetch; :global cfmWrite; :global cfmReport; :global cfmMfRead; :global cfmGetFiles
  :global cfmImportAll; :global cfmDry
  # nie im Trockenlauf-Zustand eines abgebrochenen Probelaufs anwenden
  :set cfmDry false

  # --- Identität & Schlüssel ---
  :local serial ""
  :onerror e in={ :set serial [/system routerboard get serial-number] } do={}
  :if ([:len $serial] = 0) do={ :onerror e in={ :set serial [/system/license/get system-id] } do={} }
  :if ([:len $serial] = 0) do={ :onerror e in={ :set serial [/system/license/get software-id] } do={} }
  # Dateiname des Manifests: "/" (System-ID einer CHR) wie am Manager durch "_" ersetzt (TODO 42)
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
  # must: ohne Zustand wüsste der Lauf nichts von "bad" (DG4.4.1)
  :onerror e in={ :set st [:deserialize from=json [$cfmFGet ($dir . "/state.json") must=yes]] } do={}
  # Stand beim Lesen: state.json am Ende nur schreiben, wenn sich etwas geändert hat (Flash, TODO 129)
  :local sj0 [:serialize to=json $st]

  :if ([:typeof $arg] = "array") do={
    # --- Audit-Modus (vom Manager per $cfmAudit ausgelöst) ---
    :if (($arg->"mode") = "audit") do={
      /import file-name=($cfmDl . "/lib/lib.rsc") verbose=no
      :global cfmAuditDev
      :local rep [$cfmAuditDev op=($arg->"op") sel=($arg->"sel")]
      $cfmWrite ($tmp . "/out/audit.txt") $rep
      :put $rep
      :error "cfm-done"
    }
    # --- Probelauf (vom Manager per $cfmPlan ausgelöst): nichts anwenden, nur berichten ---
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
      # show=yes ($cfmShow objects=yes, DU1.2): alle Soll-Objekte statt nur der Änderungen
      :global cfmShowAll; :global cfmShowOut; :set cfmShowOut ""
      :set cfmShowAll (($arg->"show") = "yes")
      :set cfmDry true
      :local perr [$cfmImportAll mf=$pm d=$pd skip="post"]
      :set cfmDry false
      :set cfmShowAll false
      :set cfmDl $dl0
      :global cfmStat
      # /file/set schreibt höchstens 61 439 Byte, /file/get liest größere Dateien als "" (CHR 7.25.1, TODO 6): langen
      # Plan an einer Zeilengrenze kürzen; die Summe darunter zählt weiter alles. :find mit Start sucht erst danach.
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
        # /file/get liest nur ~60 KB: lange Listen (Manager mit vielen Skripten) kürzen
        :if ([:len $cfmShowOut] > 50000) do={ :set cfmShowOut ([:pick $cfmShowOut 0 50000] . {%APL068%}) }
        :set rep ("# id=" . [:tostr ($arg->"id")] . "\n" . {%APL072%} . " " . ($pm->"name") . {%APL018%} . $cfmShowOut)
      }
      :if ([:len $perr] > 0) do={ :set rep ($rep . {%APL019%} . [:pick $perr 0 2000] . "\n") }
      $cfmWrite ($tmp . "/out/plan.txt") $rep
      :put $rep
      :error "cfm-done"
    }
  }

  # --- Manifest holen ---
  :local mgr [$cfmFetch r=$mfr l=$mfl prefer=($st->"mgr")]
  :if ($mgr = "") do={
    # Von Hand aus einer Admin-Sitzung gestartet (TODO 35): /tool/fetch nimmt den privaten Schlüssel
    # des aufrufenden Users, den nur cfm hat - Wiederholen hilft dann nicht
    :local ow ""
    :onerror e in={
      :foreach j in=[/system/script/job/find where script="cfm-agent"] do={
        :local o [:tostr [/system/script/job/get $j owner]]
        :if ([:len $o] > 0 and $o != "cfm") do={ :set ow $o }
      }
    } do={}
    :if ([:len $ow] > 0) do={
      # :put für das Terminal, aus dem der Agent gestartet wurde; der Fehler selbst landet im Log
      :local m ({%APL020 ow=$ow name=[/system/identity/get name]%})
      :put $m
      :error $m
    }
  }
  # RouterOS-Eigenheit (7.24, im CHR-Labor): Nach einem Neustart – besonders nach /system backup
  # load (Rollback) – nimmt die Bridge getaggte Frames ihrer Ports u.U. erst wieder an, wenn die
  # Ports neu starten. Findet der Boot-Lauf keinen Manager, die Ethernet-Ports der Bridge einmal
  # aus- und einschalten, erneut versuchen.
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
  # Wiederholungen mit exponentieller Pause (8/16/32/64 s, zusammen 2 min, TODO 44): Solange ein
  # Backup-Manager seinen Spiegel zieht (~1 min), beantwortet der SFTP-Server des Primary keine
  # weiteren Downloads. Gilt auch für den Watchdog-Lauf - er rollte sonst fälschlich zurück.
  :local w 8s
  :while ($mgr = "" and $w <= 64s) do={
    :log info ({%APL023 w=[:tostr $w]%})
    :delay $w
    :set w ($w * 2)
    :set mgr [$cfmFetch r=$mfr l=$mfl prefer=($st->"mgr")]
  }

  # --- Watchdog-Lauf: Apply bestätigen oder zurückrollen ---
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

  # --- Manifest prüfen ---
  :local mf [$cfmMfRead $mfl key=$key]
  :set cfmMf $mf
  :local v ($mf->"v")
  # Hash ohne RouterOS-Auftrag und TLS-Zertifikat (DS3.6): ein neuer oder erledigter Auftrag, ein neues Zertifikat
  # lösen keinen Apply aus
  :local m2 ({})
  :foreach k,x in=$mf do={ :if ($k != "ros" and $k != "tls") do={ :set ($m2->$k) $x } }
  :local mfh [:convert [:serialize to=json $m2] transform=md5 to=hex]
  :set ($st->"name") ($mf->"name")
  :set ($st->"ring") ($mf->"ring")
  :set ($st->"role") ($mf->"role")

  :local need (($st->"mfh") != $mfh)
  :if (!$need and ($now - [:tonum ($st->"t")]) > [:tonum ($mf->"reapply")]) do={ :set need true }
  :if ($arg = "force") do={ :set need true }
  :if ($need and ($st->"bad") = $v and $arg != "force") do={
    :set need false
    :log warning ({%APL027 v=$v name=($mf->"name")%})
  }
  # dl/ liegt im RAM (TODO 129): nach einem Neustart fehlen die Dateien der angewendeten Version - der TLS-Teil unten und
  # ein Audit lesen sie aber in jedem Lauf. Nur für die angewendete Version nachladen (nicht für eine übersprungene)
  :if (!$need and [:tostr ($st->"v")] = [:tostr $v] and [:len [/file/find where name=($cfmDl . "/lib/lib.rsc")]] = 0) do={
    :onerror e in={ $cfmGetFiles mf=$mf d=$cfmDl mgr=$mgr; :log info ({%APL079 v=$v%}) } do={ :log warning ({%APL080 e=$e%}) }
  }

  # Platz für die Sicherung auf flash/ (TODO 129): Eine halbe pre.backup füllte einen 16-MB-Flash, Config-Änderungen
  # und der Rollback scheiterten. Die alte Sicherung zählt als frei (sie wird ersetzt); fehlt sie, 1 MB. Reserve 256 KB.
  # Zu wenig: kein Apply, nicht als "bad" markiert - nach dem Aufräumen läuft der nächste Lauf normal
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
    # Messung für $cfmPerf (Kompaktheit auf kleinen Geräten, Plan 1.0): Dauer von Download+Sicherung und Import in ms
    :local pt0 [:tonsec [:timestamp]]
    $cfmGetFiles mf=$mf d=$cfmDl mgr=$mgr
    # Sicherung + Watchdog
    /system/backup/save name=($dir . "/pre") password=$key encryption=aes-sha256
    :set ($st->"pending") $v
    $cfmWrite ($dir . "/state.json") [:serialize to=json $st]
    /system/scheduler/remove [find where name="cfm-watchdog"]
    /system/scheduler/add name="cfm-watchdog" interval=($mf->"watchdog") comment="cfm-sys:watchdog" on-event=":global cfmArg \"wd\"; /system script run cfm-agent"
    # Anwenden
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
    # Eine erzwungene, früher gescheiterte Version ist jetzt angewendet - sonst übersprang der tägliche
    # Reapply sie als fehlerhaft, und $cfmStatus und die Meldung apply:<Gerät> blieben bei "bad"
    :if ([:tostr ($st->"bad")] = [:tostr $v]) do={ :set ($st->"bad") }
    :set ($st->"stats") $cfmStat
    # perf: dl/imp = ms, mf/mt = freier/gesamter RAM nach dem Import (Byte), fb = Byte der geladenen cfm-Dateien
    :local fb 0
    :onerror e in={ :foreach f in=[/file/find where name~("^" . $cfmDl . "/") and type!="directory"] do={ :set fb ($fb + [:tonum [/file/get $f size]]) } } do={}
    :set ($st->"perf") ({"dl"=(($pt1 - $pt0) / 1000000);"imp"=(($pt2 - $pt1) / 1000000);"mf"=[/system/resource/get free-memory];"mt"=[/system/resource/get total-memory];"fb"=$fb})
    # effektiver adminUser-Wert (inkl. Hostfile-Ausnahme), danach richtet sich der Secret-Push
    :global cfmAU
    :set ($st->"au") [:tostr $cfmAU]
    # isolierte VLANs der Rolle ap (DP3.1), für das Nachtragen in cfm-iso zwischen zwei Applys (unten)
    :global cfmIsoV
    :set ($st->"iso")
    :if ([:typeof $cfmIsoV] = "array" and [:len $cfmIsoV] > 0) do={ :set ($st->"iso") $cfmIsoV }
    :set cfmIsoV
    # slaves-static umgestellt (Rolle ap; seit DW1.12 nur noch das Abschalten): zweiter Apply, sobald der CAP wieder
    # am CAPsMAN hängt und seine virtuellen APs neu angelegt hat - er räumt die übrig gebliebenen statischen ab (TODO 85)
    :global cfmApFollow
    :if ($cfmApFollow = true) do={
      /system/scheduler/remove [find where name="cfm-apfollow"]
      /system/scheduler/add name="cfm-apfollow" interval=30s comment="cfm-sys:apfollow" on-event=(":global cfmApN; :if ([:typeof \$cfmApN] != \"num\") do={ :set cfmApN 0 }; :set cfmApN (\$cfmApN + 1); :local c false; :onerror e in={ :set c ([:len [:tostr [/interface/wifi/cap/get current-caps-man-identity]]] > 0) } do={}; :if (\$c or \$cfmApN > 20) do={ /system/scheduler/remove [find where name=\"cfm-apfollow\"]; :set cfmApN; :if (\$c) do={ :delay 20s; :log info \"" . {%APL069%} . "\"; :global cfmArg \"force\"; /system script run cfm-agent } }")
      :log info {%APL030%}
    }
    :set cfmApFollow
    :set applied true
    # Erreichbarkeit direkt bestätigen (sonst entscheidet der Watchdog)
    :if ([$cfmFetch r=$mfr l=($tmp . "/mf2.mf") prefer=$mgr] != "") do={
      :set ($st->"pending")
      /system/scheduler/remove [find where name="cfm-watchdog"]
    }
    :log info ({%APL070 v=$v st=[:tostr $cfmStat]%})
  }

  # --- RouterOS-Auftrag ($cfmUpgrade am Manager) ---
  :local boot ""
  :local ro ($mf->"ros")
  :local cur [/system/resource/get version]
  :set cur [:pick $cur 0 [:find ($cur . " ") " "]]
  :local upn [/system/scheduler/find where name="cfm-upgrade"]
  # Werte tragen ein Präfix (v…, @…, i…): :deserialize macht sonst aus "7.24.1" eine
  # IP-Adresse (7.24.0.1) und aus "2026-10-01 02:00" einen Zeitwert
  :local tv ""
  :if ([:typeof $ro] = "array") do={ :set tv [:pick [:tostr ($ro->"rv")] 1 99] }
  :local clean false
  :if ([:len $tv] > 0 and $tv != $cur) do={
    :local tag ("cfm-sys:upgrade " . $tv . " " . [:tostr ($ro->"id")])
    :local planned false
    :if ([:len $upn] > 0) do={ :if ([/system/scheduler/get $upn comment] = $tag) do={ :set planned true } }
    :if (!$planned) do={
      :if (($st->"upa") = $tag) do={
        # Auftrag schon ausgeführt (Neustart oder Fenster verpasst), Gerät trotzdem nicht auf der
        # Zielversion: nicht endlos wiederholen, der Admin erteilt bei Bedarf einen neuen Auftrag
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
        # eingebautes Update (TODO 38, DV1.5): Das Gerät lädt selbst - aus dem Internet oder von einem
        # Spiegel (befristeter DNS-Eintrag + mode=http, nach dem Update zurück). Kommt auch mit wenig
        # Flash zurecht (lädt dann in den RAM), installiert aber nur die angebotene Version.
        :set ($st->"upa") $tag
        :set ($st->"upf") ({})
        :if ($via = "mirror") do={
          /ip/dns/static/remove [find where comment="cfm-sys:upgrade-mirror"]
          /ip/dns/static/add name="upgrade.mikrotik.com" address=[:pick [:tostr ($ro->"mirror")] 1 99] comment="cfm-sys:upgrade-mirror"
          /ip/dns/cache/flush
          /system/package/update/set mode=http
          # nicht "yes": :deserialize macht daraus beim nächsten Lauf ein Bool
          :set ($st->"upm") "spiegel"
        }
        # Kanal der Zielversion: RCs liegen in testing, Betas in development (2026-10-20: NEWESTa7.testing
        # 7.25rc2, NEWESTa7.development 7.26beta3) - mit testing bot das Internet für eine Beta nur den RC an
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
        # Platz vorab prüfen (TODO 38): Ein voller Flash lässt auch Config und Log scheitern. Der Manager
        # prüft beim Auftrag schon den gemeldeten Wert; 1 MB Reserve wie dort. Kein neuer Versuch - nach
        # dem Aufräumen einen neuen Auftrag erteilen.
        :local req 1048576
        :foreach pf in=($ro->"files") do={ :set req ($req + [:tonum ($pf->1)]) }
        :local free [/system/resource/get free-hdd-space]
        :if (!($dir ~ "^flash/") and $free < $req) do={
         :set ($st->"upa") $tag
         :set ($st->"upf") ({})
         :set ($st->"upg") ({%APL033 free=($free / 1024) req=($req / 1024)%})
         :log error ({%APL034 tv=$tv free=($free / 1024) req=($req / 1024)%})
        } else={
         # Pakete in die Wurzel laden: dort installiert RouterOS sie beim nächsten Start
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
          # Zeitpunkte als Zahl JJJJMMTTHHMM vergleichen (Strings kennen kein < / >)
          :local nw ([/system/clock/get date] . " " . [:pick [/system/clock/get time] 0 5])
          :local an [:tonum ([:pick $at 0 4] . [:pick $at 5 7] . [:pick $at 8 10] . [:pick $at 11 13] . [:pick $at 14 16])]
          :local nn [:tonum ([:pick $nw 0 4] . [:pick $nw 5 7] . [:pick $nw 8 10] . [:pick $nw 11 13] . [:pick $nw 14 16])]
          :if ($an <= $nn) do={
            # Fenster schon vorbei (Gerät war offline oder der Download dauerte zu lange):
            # nicht außerhalb des Fensters neu starten, Pakete verwerfen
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
    # kein offener Auftrag (mehr): geplanten Neustart verwerfen
    :if ([:len $upn] > 0) do={ /system/scheduler/remove $upn; :log info {%APL041%} }
    :set ($st->"upa"); :set ($st->"upg")
    :set clean true
  }
  # Auftrag erledigt, gescheitert oder verworfen: geladene Pakete und den befristeten Spiegel des
  # eingebauten Updates (DV1.5) nicht stehen lassen
  :if ($clean) do={
    :foreach fn in=($st->"upf") do={ :onerror e in={ /file/remove [find where name=$fn] } do={} }
    :set ($st->"upf")
    /ip/dns/static/remove [find where comment="cfm-sys:upgrade-mirror"]
    # mode=https erst als erledigt merken, wenn ein späterer Lauf es vorfindet: direkt nach dem Neustart
    # in die neue Version blieb es auf einem hEX (7.24.5) trotz set auf http (Hardware 2026-10-03)
    :if ([:tostr ($st->"upm")] = "spiegel") do={
      :if ([:tostr [/system/package/update/get mode]] = "https") do={ :set ($st->"upm") } else={ /system/package/update/set mode=https }
    }
  }

  # --- RouterBOARD-Firmware: Nach einem RouterOS-Update passt "current-firmware" nicht mehr zu
  #     "upgrade-firmware"; eine geflashte Firmware wird erst nach einem WEITEREN Neustart aktiv
  #     (RouterOS-Eigenheit). Nur prüfen, wenn nicht schon ein Neustart ansteht (oben).
  :if ([:len $boot] = 0) do={
    :local rbCur ""; :local rbUpg ""
    # /system/routerboard fehlt auf Geräten ohne RouterBOARD (CHR/x86) komplett - in fester
    # Slash-Schreibweise wäre das schon ein Parse-Fehler, den :onerror nicht abfängt. Deshalb per
    # :parse zur Laufzeit auflösen (wie $cfmRun es für alle dynamischen Menüs tut).
    :onerror e in={
      :local fc [:parse ":return [/system/routerboard/get current-firmware]"]
      :set rbCur [$fc]
      :local fu [:parse ":return [/system/routerboard/get upgrade-firmware]"]
      :set rbUpg [$fu]
    } do={}
    # auto-upgrade flasht nur beim Neustart direkt nach einem RouterOS-Update. Lief das Update vor
    # dem ersten Apply (Onboarding), flasht nie etwas, und ein bloßer Neustart dreht sich im Kreis
    # (hAP ax², 2026-09-23: Neustart alle 1-2 min). Deshalb selbst flashen und je Firmware-Version
    # höchstens einmal neu starten; "fw" merkt sich die Version über den Neustart hinweg - mit Präfix
    # "v": :deserialize machte aus "7.24.5" die IP-Adresse 7.24.0.5, der Vergleich schlug dann immer fehl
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

  # --- Isolierte VLANs (DP3.1) an einem AP: Der CAP legt seine WLAN-Interfaces bei jedem Neuverbinden bzw.
  #     Neuprovisionieren neu an; der CAPsMAN gibt interface-list nicht weiter (Hardware 2026-11-04).
  #     Deshalb hier bei jedem Lauf: Interfaces der isolierten VLANs in cfm-iso nachtragen, Verweise auf
  #     verschwundene Interfaces entfernen. Gleiche Schlüssel wie die Rolle ap (ilm:ISO:<Interface>). Gleich nach dem
  #     Wiederverbinden tut das schon das Skript cfm-fallback (DW1.12, lib/ap.fbwatch.rsc).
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
          # Name aus dem Kommentar - das Interface selbst zeigt nur noch *<Nummer>
          :local cm [:tostr [/interface/list/member/get $mi comment]]
          /interface/list/member/remove $mi
          :log info ({%APL046 cm=[:pick $cm 12 [:len $cm]]%})
        }
      }
    } do={ :log warning ({%APL047 e=$e%}) }
  }

  # --- TLS-Zertifikat (DS3.6): bei jedem Lauf, nicht nur beim Apply - Code aus lib/base.tls.rsc der angewendeten Version ---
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

  # --- Bericht ---
  # Vault-Stand neu lesen: Eine Rolle kann beim Apply einen Secret-Push anfordern (sv=0, z.B. neue
  # WLAN-Profile ohne Passphrase, DW1.6) – so sieht der Manager das schon beim nächsten Collect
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
