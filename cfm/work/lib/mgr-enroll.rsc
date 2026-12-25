# ============================================================
# cfm lib/mgr-enroll.rsc – Manager-Funktionen: Geräte aufnehmen
#   $cfmEnroll, $cfmBootstrap, $cfmTrust, $cfmDevUser, $cfmDevUserSync, $cfmRekeySsh
#   (Übersicht aller Befehle: lib/mgr-core.rsc)
# ============================================================
# ---------- Vertrauen: alle Manager-Schlüssel auf Geräte verteilen ----------
# (nötig, damit ein später enrollter Backup-Manager im DR-Fall steuern kann)
:global cfmTrust do={
  :global cfmLower
  :global cfmInvLoad; :global cfmMB; :global cfmRead; :global cfmExec; :global cfmEnrolled; :global cfmPemEsc; :global cfmHostName
  :local hn [$cfmHostName $host]; :local host $hn
  :local b [$cfmMB]
  :local inv [$cfmInvLoad]
  :local c ":local old [/user/ssh-keys/find where user=cfm]; :local ok true;"
  :local i 0
  :foreach n,d in=$inv do={
    :if (("," . ($d->"role") . ",") ~ ",manager") do={
      :local k [$cfmRead ($b . "/meta/keys/" . [$cfmLower $n] . ".pem")]
      :if ([:len $k] > 0) do={
        :set i ($i + 1)
        :set c ($c . "/file/add name=cfm-trust" . $i . ".pem contents=\"" . [$cfmPemEsc $k] . "\"; :delay 300ms; :onerror x in={ /user/ssh-keys/import user=cfm public-key-file=cfm-trust" . $i . ".pem } do={ :set ok false };")
      }
    }
  }
  :set c ($c . ":if (\$ok) do={ /user/ssh-keys/remove \$old }; :put \$ok")
  :local cnt 0
  :foreach n,d in=$inv do={
    :if (([:len $host] = 0 or $host = $n) and [$cfmEnrolled $d]) do={
      :local r [$cfmExec ip=($d->"ip") cmd=$c]
      :if (($r->"output") ~ "true") do={ :set cnt ($cnt + 1) } else={ :log warning ({%ONB006 n=$n output=[:pick ($r->"output") 0 120]%}) }
    }
  }
  # sshHostKeys=pin (DS1.5.1): Host-Keys der Manager gleich mit
  :global cfmKhPush; :if ([:typeof $cfmKhPush] != "nothing") do={ $cfmKhPush host=$host }
  :return $cnt
}


# ---------- SFTP-User eines Geräts (cfmd-<name>) aus meta/keys/<name>.pem (DS2.5) ----------
# Primary: bei $cfmEnroll und $cfmRekey sftp=yes. Backup-Manager: nach jedem Spiegel - ohne die User
# könnten die Geräte im Ernstfall nicht von ihm ziehen. Der Kommentar trägt einen Hash des Schlüssels;
# stimmt er und hat der User genau einen Schlüssel, bleibt alles stehen. pem= statt der Datei,
# add=yes: Schlüssel zusätzlich aufnehmen, die vorhandenen bleiben (Rotation, Phase 2).
# dis=yes (Backup-Manager): User gesperrt - ein unbeförderter Backup lieferte sonst seinen älteren Spiegel
# aus, sobald der Primary kurz nicht antwortet (Labor: ein Gerät wandte v6 statt v12 an). Frei schaltet
# sie erst $cfmPromoteManager ($cfmDevUsersOn).
:global cfmDevUser do={
  :global cfmLower
  :global cfmMB; :global cfmRead
  :local k [:tostr $pem]
  :if ([:len $k] = 0) do={ :set k [$cfmRead ([$cfmMB] . "/meta/keys/" . [$cfmLower $name] . ".pem")] }
  :if (!($k ~ "BEGIN PUBLIC KEY")) do={ :return false }
  :local du ("cfmd-" . $name)
  :local cm ("cfm-sys:dev " . $serial . " k=" . [:pick [:convert $k transform=md5 to=hex] 0 12])
  :local dv ($dis = "yes")
  :local uid [/user/find where name=$du]
  :if ([:len $uid] = 0) do={
    /user/add name=$du group=cfm-dev password=[:rndstr length=40 from="abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"] comment=$cm disabled=$dv
  } else={
    :local u0 [:pick $uid 0]
    :if ([/user/get $u0 disabled] != $dv) do={ /user/set $u0 disabled=$dv }
    :if ($add != "yes" and [/user/get $u0 comment] = $cm and [:len [/user/ssh-keys/find where user=$du]] = 1) do={ :return true }
    /user/set $u0 comment=$cm
  }
  :local old [/user/ssh-keys/find where user=$du]
  :local fn ("cfm-import-" . $name . ".pem")
  /file/add name=$fn contents=$k
  :delay 500ms
  :local ok false
  :onerror e in={ /user/ssh-keys/import user=$du public-key-file=$fn; :set ok true } do={ :log warning ({%ONB007 du=$du e=$e%}) }
  :onerror e in={ /file/remove $fn } do={}
  :if ($ok and $add != "yes") do={ :foreach i in=$old do={ :onerror e in={ /user/ssh-keys/remove $i } do={} } }
  :return $ok
}

# Beförderung eines Backup-Managers: alle Geräte-User freischalten, den eigenen anlegen
:global cfmDevUsersOn do={
  :global cfmInvLoad; :global cfmDevUser
  :local n 0
  :foreach name,d in=[$cfmInvLoad] do={ :if ([$cfmDevUser name=$name serial=($d->"serial")]) do={ :set n ($n + 1) } }
  # SSH der Geräte nicht mehr abweisen (DS2.5.1): sofort, nicht erst beim nächsten Apply. Fehlt meta/PROMOTED
  # (von Hand freigeschaltet), setzt der nächste Apply die Regel wieder
  :onerror e in={ /ip/firewall/filter/remove [find where src-address-list="cfm-bkssh"] } do={ :log warning ({%ONB008 e=$e%}) }
  :return $n
}

# Geräte-User mit dem Inventar abgleichen (DS2.5.2), in jedem Tick: Ein Gerät, das nicht mehr im Inventar steht, verliert
# seinen Lesezugang. Der User enthält nichts Eigenes: Schlüssel (meta/keys/<name>.pem) und mac.<Seriennummer> im Vault
# bleiben, steht die Zeile wieder da, legt der Primary ihn neu an. Gelöscht wird erst, wenn auch der vorige Abgleich das
# Gerät vermisste (cfmDevGone): $cfmEnroll legt den User kurz vor dem Eintrag im Inventar an. Umbenannt (Seriennummer
# noch im Inventar): bleibt. Eine offene Sitzung überlebt das Löschen und liest weiter (Labor 7.25.3), deshalb danach
# Sitzung und Jobs beenden. Inventar leer oder nicht lesbar: nichts anfassen. del=yes (Backup-Manager): nur löschen,
# anlegen tut der Spiegel
:global cfmDevUserSync do={
  :global cfmInvLoad; :global cfmDevUser; :global cfmEnrolled; :global cfmDevGone
  :local inv [$cfmInvLoad]
  :if ([:len $inv] = 0) do={ :return false }
  :local keep ({})
  :foreach n,d in=$inv do={
    :set ($keep->("cfmd-" . $n)) 1
    :set ($keep->("serial " . [:tostr ($d->"serial")])) 1
    :if ($del != "yes") do={
      :if ([:len [/user/find where name=("cfmd-" . $n)]] = 0 and [$cfmEnrolled $d]) do={
        :if ([$cfmDevUser name=$n serial=($d->"serial")]) do={ :log info ({%ONB141 du=("cfmd-" . $n)%}) }
      }
    }
  }
  :local gone ({})
  :foreach i in=[/user/find where name~"^cfmd-" and comment~"^cfm-sys:dev "] do={
    :local du [/user/get $i name]
    :local s [:pick [/user/get $i comment] 12 200]
    :set s [:pick $s 0 [:find ($s . " ") " "]]
    :if ([:typeof ($keep->$du)] = "nothing" and [:typeof ($keep->("serial " . $s))] = "nothing") do={
      :if ([:typeof $cfmDevGone] = "array" and [:typeof ($cfmDevGone->$du)] != "nothing") do={
        :onerror e in={ /user/remove $i; :log info ({%ONB140 du=$du%}) } do={ :log warning ({%ONB142 du=$du e=$e%}) }
        :onerror e in={ /user/active/remove [find where name=$du] } do={}
        :foreach j in=[/system/script/job/find where owner=$du] do={ :onerror e in={ /system/script/job/remove $j } do={} }
      } else={ :set ($gone->$du) 1 }
    }
  }
  :set cfmDevGone $gone
  :return true
}

# PEM für einen RouterOS-String in einem ssh-exec-Befehl: Zeilenumbrüche als \n, ohne \r
:global cfmPemEsc do={
  :local k [:tostr $1]
  :local e ""
  :for j from=0 to=([:len $k] - 1) do={ :local ch [:pick $k $j]; :if ($ch = "\n") do={ :set e ($e . "\\n") } else={ :if ($ch != "\r") do={ :set e ($e . $ch) } } }
  :return $e
}
# Text zwischen zwei Marken der ssh-exec-Ausgabe, \r entfernt
:global cfmBetween do={
  :local s [:tostr $1]
  :local a [:find $s $2]
  :if ([:typeof $a] = "nil") do={ :return "" }
  :set a ($a + [:len $2])
  :local z [:find $s $3 $a]
  :if ([:typeof $z] = "nil") do={ :return "" }
  :local r ""
  :for j from=$a to=($z - 1) do={ :local ch [:pick $s $j]; :if ($ch != "\r") do={ :set r ($r . $ch) } }
  :while ([:pick $r 0] = "\n") do={ :set r [:pick $r 1 [:len $r]] }
  :return $r
}

# ---------- Private Schlüssel als Datei (DS2.6) ----------
# RouterOS gibt private SSH-Schlüssel nur als Datei her und nimmt sie nur aus einer Datei. In dieser Zeit liest sie jeder
# User mit: cfmd-<gerät>, cfm-lease, der API-User … (Labor 7.25.3: 10 von 10 Exporten). Ein anderer Dateiname oder eine
# RAM-Disk hilft nicht (Dateiliste), sperren allein auch nicht (offene Sitzungen lesen weiter). $cfmKeyGuard liefert Code
# als Text, für :parse hier oder ssh-exec auf einem anderen Gerät (dort ohne Bibliothek):
#   "on"   alle User ohne Recht "policy" sperren, ihre Sitzungen und Jobs beenden. Bleibt eine offen: Fehler, kein Export
#   "off"  wieder freigeben
#   "cmd"  mit c=<Code>: on, Code, off; ein Fehler darin erscheint als "key-fail …" in der Ausgabe
# Der Scheduler cfm-keyguard ist Sperre gegen einen zweiten Export, merkt sich die User und gibt sie nach 2 min frei, falls
# der Lauf abbricht. Vorher höchstens 20 s auf cfm-lease, cfm-netbox-run und cfm-cert-pull warten: Sie laufen in einer
# Sitzung, die gleich getrennt wird. Alles zusammen unter 60 s, dann bricht ssh-exec ab
:global cfmKeyGuard do={
  :local off ":local ge [/system/scheduler/find where name=\"cfm-keyguard\"]; :if ([:len \$ge] > 0) do={ :local gx [:parse [/system/scheduler/get \$ge on-event]]; \$gx }"
  :local on ":local gw 0; :while ([:len [/system/scheduler/find where name=\"cfm-keyguard\"]] > 0 and \$gw < 20) do={ :delay 1s; :set gw (\$gw + 1) }; "
  :set on ($on . ":if (\$gw >= 20) do={ :error \"" . {%SEC035%} . "\" }; ")
  :set on ($on . ":set gw 0; :while ([:len [/system/script/job/find where script~\"^cfm-(lease|netbox-run|cert-pull)\\\$\"]] > 0 and \$gw < 20) do={ :delay 1s; :set gw (\$gw + 1) }; ")
  :set on ($on . ":local gu \"\"; :foreach i in=[/user/find where !disabled] do={ :local gg [/user/get \$i group]; :local gp \"\"; :onerror e in={ :set gp (\";\" . [:tostr [/user/group/get [find where name=\$gg] policy]] . \";\") } do={}; ")
  :set on ($on . ":if ([:typeof [:find \$gp \";policy;\"]] = \"nil\") do={ :set gu (\$gu . \",\" . [/user/get \$i name]) } }; :set gu [:pick \$gu 1 [:len \$gu]]; ")
  :set on ($on . "/system/scheduler/add name=cfm-keyguard interval=2m comment=\"cfm-sys:keyguard\" on-event=(\":foreach n in=[:toarray \\\"\" . \$gu . \"\\\"] do={ :local u [:tostr \\\$n]; /user/set [find where name=\\\$u] disabled=no }; /system/scheduler/remove [find where name=\\\"cfm-keyguard\\\"]\"); ")
  :set on ($on . ":foreach n in=[:toarray \$gu] do={ :local u [:tostr \$n]; /user/set [find where name=\$u] disabled=yes }; ")
  :set on ($on . ":set gw 1; :local gr 0; :while (\$gw > 0 and \$gr < 15) do={ :set gw 0; :set gr (\$gr + 1); :foreach n in=[:toarray \$gu] do={ :local u [:tostr \$n]; ")
  :set on ($on . ":foreach a in=[/user/active/find where name=\$u] do={ :set gw (\$gw + 1); :onerror e in={ /user/active/remove \$a } do={} }; ")
  :set on ($on . ":foreach j in=[/system/script/job/find where owner=\$u] do={ :set gw (\$gw + 1); :onerror e in={ /system/script/job/remove \$j } do={} } }; :if (\$gw > 0) do={ :delay 200ms } }; ")
  :set on ($on . ":if (\$gw > 0) do={ " . $off . "; :error \"" . {%SEC036%} . "\" }")
  :return ({"on"=$on;"off"=$off;"cmd"=($on . "; :onerror ke in={ " . $c . " } do={ :put (\"key-fail \" . \$ke) }; " . $off)})
}
# Schlüssel $2 (PEM) als Datei <$1>.txt ablegen, nur unter $cfmKeyGuard. Nicht mit /file/add: RouterOS protokolliert den
# Inhalt vollständig (system,info), mit Syslog ginge er übers Netz (TODO 71)
:global cfmKeyFile do={
  :local f ($1 . ".txt")
  :global cfmHkPem $2
  :onerror e in={ /file/remove [find where name=$f] } do={}
  :execute script=":global cfmHkPem; :put \$cfmHkPem" file=$f
  :local w 0
  :while ([:len [/file/find where name=$f]] = 0 and $w < 20) do={ :delay 500ms; :set w ($w + 1) }
  :delay 1s
  :set cfmHkPem
  :return $f
}

# ---------- SFTP-/Host-Schlüssel erneuern ($cfmRekey sftp=yes, DS2.5) ----------
# Der SFTP-Schlüssel eines Geräts ist sein exportierter ed25519-Host-Key (DS1.4): Die Erneuerung ändert
# deshalb auch den Host-Key (SSH-Clients melden ihn einmal als geändert). Ablauf ohne Lücke:
#  1. Gerät: neuen Host-Key erzeugen, exportieren, öffentlichen Teil ausgeben, Dateien sofort löschen. Ein Manager
#     gibt auch den privaten Teil aus, er lebt danach nur in dieser Funktion. Jeder Export unter $cfmKeyGuard (DS2.6).
#  2. Manager: neuen Schlüssel zusätzlich bei cfmd-<name>. Bei einem Manager-Gerät zusätzlich beim
#     User cfm ALLER aufgenommenen Geräte (er ist dort der Trust-Key, DS3.2); fehlt auch nur eines,
#     Abbruch: $cfmTrust stellt den alten Stand her, der alte Schlüssel gilt weiter.
#  3. Gerät: neuen privaten Schlüssel importieren (cfm; bei Managern jeder User mit privatem Schlüssel,
#     das sind alles Kopien des Host-Keys), die alten entfernen. Das Gerät exportiert dafür seinen
#     Host-Key je User neu (der Import verbraucht die Datei) - nie /file/add mit dem Schlüssel: RouterOS
#     protokolliert Dateiinhalte vollständig (system,info), mit Syslog ginge er übers Netz (TODO 71).
#  4. meta/keys/<name>.pem, cfmd-<name> nur noch mit dem neuen Schlüssel; Manager: $cfmTrust (alter
#     Schlüssel überall weg), Bootstrap-Datei neu. Der Backup-Manager zieht mit seinem nächsten Spiegel nach.
:global cfmRekeySsh do={
  :global cfmLower
  :global cfmInvLoad; :global cfmChallenge; :global cfmExec; :global cfmEnrolled; :global cfmDevUser
  :global cfmPemEsc; :global cfmBetween; :global cfmTrust; :global cfmMB; :global cfmWrite; :global cfmFileEx
  :global cfmBootstrap; :global cfmG; :global cfmLoadData; :global cfmKeyGuard
  :local inv [$cfmInvLoad]
  :local d ($inv->$host)
  :if ([:typeof $d] != "array" or ![$cfmEnrolled $d]) do={ :put ({%ONB009 host=$host%}); :return false }
  :local mgr ((("," . ($d->"role") . ",") ~ ",manager"))
  :if (![$cfmChallenge ip=($d->"ip") serial=($d->"serial")]) do={ :put ({%ONB010 host=$host%}); :return false }
  # 1) neuer Host-Key
  :local c ":if ([:len [/system/scheduler/find where name=\"cfm-watchdog\"]] = 0 and [:len [/system/script/job/find where script=\"cfm-agent\"]] = 0) do={ /ip/ssh/set host-key-type=ed25519; /ip/ssh/regenerate-host-key; :delay 1s; /file/remove [find where name~\"^cfm-rk\"]; /ip/ssh/export-host-key key-file-prefix=cfm-rk; :delay 1s; :put \"<<PUB\"; :put [/file/get cfm-rk_ed25519_pub.pem contents]; :put \"PUB>>\";"
  :if ($mgr) do={ :set c ($c . " :put \"<<PRV\"; :put [/file/get cfm-rk_ed25519.pem contents]; :put \"PRV>>\";") }
  :set c ($c . " /file/remove [find where name~\"^cfm-rk\"] } else={ :put busy }")
  :local r [$cfmExec ip=($d->"ip") cmd=([$cfmKeyGuard c=$c]->"cmd")]
  :local pub [$cfmBetween ($r->"output") "<<PUB" "PUB>>"]
  :local prv ""
  :if ($mgr) do={ :set prv [$cfmBetween ($r->"output") "<<PRV" "PRV>>"] }
  :if (!($pub ~ "BEGIN PUBLIC KEY") or ($mgr and !($prv ~ "PRIVATE KEY"))) do={
    :put ({%ONB012 host=$host output=[:pick ($r->"output") 0 80]%})
    :return false
  }
  :set pub [:pick $pub [:find $pub "-----BEGIN"] [:len $pub]]
  # Host-Key ist ab jetzt der neue, egal wie es weitergeht (DS1.5.1): festhalten, im Vault sichern und mit pin
  # sofort bekannt machen - beim Manager allen Geräten, sonst dem Manager selbst
  :global cfmHostKeySet; :global cfmHostKeyVault; :global cfmKhPin; :global cfmKhPush; :global cfmKhLocal
  $cfmHostKeySet name=$host pem=$pub
  :if ($mgr) do={ $cfmHostKeyVault name=$host prv=$prv }
  :if ([$cfmKhPin]) do={
    # erst hier selbst (ssh-exec zur eigenen Adresse prüfte sonst schon gegen den alten Schlüssel), dann alle Geräte
    :if ($mgr) do={ :global cfmKhApply; :global cfmKhMgr; $cfmKhApply m=[$cfmKhMgr] t="m"; :local kn [$cfmKhPush]; :log info ({%SEC033 n=$kn host=$host%}) }
    $cfmKhLocal
  }
  # 2) neuen Schlüssel zusätzlich hinterlegen
  :if (![$cfmDevUser name=$host serial=($d->"serial") pem=$pub add=yes]) do={ :put ({%ONB013 host=$host host2=$host%}); :return false }
  :if ($mgr) do={
    :local ac ("/file/add name=cfm-rk.pem contents=\"" . [$cfmPemEsc $pub] . "\"; :delay 300ms; :onerror x in={ /user/ssh-keys/import user=cfm public-key-file=cfm-rk.pem; :put rk-ok } do={ :put (\"rk-fail \" . \$x) }; :onerror x in={ /file/remove cfm-rk.pem } do={}")
    :local miss ""
    :foreach n,x in=$inv do={
      :if ([$cfmEnrolled $x]) do={
        :local ar [$cfmExec ip=($x->"ip") cmd=$ac]
        :if (!(($ar->"output") ~ "rk-ok")) do={ :set miss ($miss . " " . $n) }
      }
    }
    :if ([:len $miss] > 0) do={
      :put ({%ONB015 host=$host miss=$miss%})
      $cfmTrust
      $cfmDevUser name=$host serial=($d->"serial")
      :log warning ({%ONB016 host=$host miss=$miss%})
      :return false
    }
  }
  # 3) Gerät stellt um
  :local sc ":local us ({\"cfm\"=1});"
  :if ($mgr) do={ :set sc ":local us ({}); :foreach i in=[/user/ssh-keys/private/find] do={ :set (\$us->[/user/ssh-keys/private/get \$i user]) 1 };" }
  :set sc ($sc . " :local ok true; :foreach u,x in=\$us do={ :local old [/user/ssh-keys/private/find where user=\$u]; :onerror e in={ /file/remove [find where name~\"^cfm-rk\"] } do={}; /ip/ssh/export-host-key key-file-prefix=cfm-rk; :delay 1s; :onerror e in={ /user/ssh-keys/private/import user=\$u private-key-file=cfm-rk_ed25519.pem; :foreach i in=\$old do={ /user/ssh-keys/private/remove \$i } } do={ :set ok false; :put (\"rk-fail \" . \$e) }; :onerror e in={ /file/remove [find where name~\"^cfm-rk\"] } do={} }; :if (\$ok) do={ :put rk-ok }")
  :set prv ""
  :set r [$cfmExec ip=($d->"ip") cmd=([$cfmKeyGuard c=$sc]->"cmd")]
  :if (!(($r->"output") ~ "rk-ok")) do={
    :put ({%ONB017 host=$host output=[:pick ($r->"output") 0 80]%})
    $cfmDevUser name=$host serial=($d->"serial")
    :if ($mgr) do={ $cfmTrust }
    :return false
  }
  # 4) neuer Schlüssel ist maßgeblich
  $cfmWrite ([$cfmMB] . "/meta/keys/" . [$cfmLower $host] . ".pem") $pub
  $cfmDevUser name=$host serial=($d->"serial")
  :if ($mgr) do={
    :local tc [$cfmTrust]
    :put ({%ONB018 host=$host tc=$tc%})
    :if ([$cfmFileEx ([$cfmMB] . "/cfm-bootstrap.rsc")]) do={ $cfmBootstrap }
    :if ([:typeof $cfmG] != "array") do={ $cfmLoadData }
    :if ([:len [:tostr ($cfmG->"hook"->"host")]] > 0) do={ :put ({%ONB019 host=($cfmG->"hook"->"host") host2=[$cfmLower $host]%}) }
  }
  :put ({%ONB020 host=$host%})
  :log info ({%ONB021 host=$host%})
  :return true
}

# ---------- Onboarding ----------
:global cfmEnroll do={
  :global cfmLower
  :global cfmMB; :global cfmExec; :global cfmInvLoad; :global cfmInvSave; :global cfmVaultSet
  :global cfmManifests; :global cfmWrite; :global cfmRings; :global cfmG; :global cfmLoadData; :global cfmHostName
  :local nn [$cfmHostName $name]
  :if ([:len $nn] > 0 and $nn != $name) do={ :put ({%ONB022 name=$name nn=$nn%}) }
  :local name $nn
  :if ([:len $name] = 0 or [:len $ip] = 0) do={ :error {%ONB023%} }
  :local b [$cfmMB]
  $cfmLoadData
  # sshHostKeys=pin (DS1.5.1): der Adresse bis zu Schritt 2 vertrauen (erster Kontakt), danach gilt ihr Schlüssel
  :global cfmKhTrust; $cfmKhTrust ip=$ip on=yes
  # 1) Seriennummer
  :local sc ":local s; :onerror e in={:set s [/system routerboard get serial-number]} do={}; :if ([:len \$s]=0) do={:onerror e in={:set s [/system/license/get system-id]} do={}}; :if ([:len \$s]=0) do={:onerror e in={:set s [/system/license/get software-id]} do={}}; :put \$s"
  :local r [$cfmExec ip=$ip cmd=$sc]
  :if (($r->"exit-code") != 0) do={ :error ({%ONB024 output=($r->"output")%}) }
  :local serial [:pick ($r->"output") 0 [:find ($r->"output") "\r"]]
  :if ([:typeof [:find ($r->"output") "\r"]] = "nil") do={ :set serial [:pick ($r->"output") 0 [:find (($r->"output") . "\n") "\n"]] }
  # Das Gerät ist hier noch nicht geprüft: nur Zeichen echter Seriennummern und System-IDs, mit serial= (Onboarding)
  # genau die erwartete
  :if (!($serial ~ "^[A-Za-z0-9+/=_-]+\$") or [:len $serial] > 64) do={ :error ({%ONB137 s=[:pick $serial 0 40]%}) }
  :local xs [:tostr $expect]
  :if ([:len $xs] > 0 and $xs != $serial) do={ :error ({%ONB138 s=$serial x=$xs%}) }
  # 2) Geräteschlüssel (asymmetrisch): Host-Key ed25519 erzeugen/exportieren, Private-Key für User cfm
  :local rk "no"; :if ($rekey = "yes") do={ :set rk "yes" }
  # Manager: privaten Host-Key für den Vault mitgeben (DS1.5.1, $cfmHostKeyRestore); der Import für cfm verbraucht die
  # Datei, also vorher lesen
  :local isM (("," . [:tostr $role] . "," . [:tostr ([$cfmInvLoad]->$name->"role")] . ",") ~ ",manager")
  :local pv ""
  :if ($isM) do={ :set pv ":put \"<<PRV\"; :put [/file/get cfm-id_ed25519.pem contents]; :put \"PRV>>\";" }
  # Manager: seine lesenden User solange aussperren ($cfmKeyGuard). Andere Geräte haben beim Aufnehmen noch keine
  :local kc (":if ([:len [/user/ssh-keys/private/find where user=cfm]] = 0 or \"" . $rk . "\" = \"yes\") do={ /ip/ssh/set host-key-type=ed25519; /ip/ssh/regenerate-host-key; :delay 1s; /ip/ssh/export-host-key key-file-prefix=cfm-id; :delay 1s; " . $pv . " /user/ssh-keys/private/remove [find where user=cfm]; /user/ssh-keys/private/import user=cfm private-key-file=cfm-id_ed25519.pem } else={ /ip/ssh/export-host-key key-file-prefix=cfm-id; :delay 1s; " . $pv . " }; :put [/file/get cfm-id_ed25519_pub.pem contents]; /file/remove [find where name~\"^cfm-id\"]")
  :if ($isM) do={ :global cfmKeyGuard; :set kc ([$cfmKeyGuard c=$kc]->"cmd") }
  :set r [$cfmExec ip=$ip cmd=$kc]
  :local pub ($r->"output")
  :local prv ""
  :if ($isM) do={ :global cfmBetween; :set prv [$cfmBetween $pub "<<PRV" "PRV>>"]; :local z [:find $pub "PRV>>"]; :if ([:typeof $z] = "num") do={ :set pub [:pick $pub ($z + 5) [:len $pub]] } }
  :if (!($pub ~ "BEGIN PUBLIC KEY")) do={ :error ({%ONB025 pub=$pub%}) }
  :local kf ($b . "/meta/keys/" . [$cfmLower $name] . ".pem")
  $cfmWrite $kf [:pick $pub [:find $pub "-----BEGIN"] [:len $pub]]
  # Host-Key festhalten (= dieser Schlüssel), mit pin gleich als known-host statt der vertrauten Adresse
  :global cfmHostKeySet; :global cfmKhLocal; :global cfmHostKeyVault
  $cfmHostKeySet name=$name pem=[:pick $pub [:find $pub "-----BEGIN"] [:len $pub]]
  :if ([:len $prv] > 0) do={ $cfmHostKeyVault name=$name prv=$prv }
  :set prv ""
  :local du ("cfmd-" . $name)
  :global cfmDevUser
  :if (![$cfmDevUser name=$name serial=$serial]) do={ :error ({%ONB026 du=$du%}) }
  # 3) Inventar (Ersatzgerät: alte Seriennummer + MAC-Schlüssel entfernen)
  :local inv [$cfmInvLoad]
  :local d ($inv->$name)
  :if ([:typeof $d] != "array") do={ :set d ({"role"="switch";"ring"=2}) }
  :if ([:len [:tostr ($d->"serial")]] > 0 and ($d->"serial") != $serial) do={
    /ppp/secret/remove [find where name=("cfm:mac." . ($d->"serial"))]
    :put ({%ONB027 serial=($d->"serial") serial2=$serial%})
  }
  :set ($d->"serial") $serial
  :set ($d->"ip") $ip
  :if ([:len $role] > 0) do={ :set ($d->"role") $role }
  :if ([:len [:tostr $ring]] > 0) do={ :set ($d->"ring") [:tonum $ring] }
  :set ($inv->$name) $d
  $cfmInvSave $inv
  # 4) MAC-Schlüssel erzeugen, im Vault ablegen und per SSH ins Gerät schreiben
  :local k [:rndstr length=64 from="abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"]
  $cfmVaultSet ("mac." . $serial) $k
  $cfmManifests
  # ab hier gilt das Gerät als aufgenommen: mit pin seinen Schlüssel eintragen statt der vertrauten Adresse
  $cfmKhLocal
  $cfmKhTrust ip=$ip on=no
  # 5) Agent-Konfiguration + Agent + Scheduler auf dem Gerät
  :local ms ""
  :foreach a in=($cfmG->"managers") do={ :set ms ($ms . ";\\\"" . $a . "\\\"") }
  :local conf (":global cfmConf {\\\"mgrs\\\"={" . [:pick $ms 1 [:len $ms]] . "};\\\"path\\\"=\\\"" . ($cfmG->"mgrPath") . "\\\";\\\"user\\\"=\\\"" . $du . "\\\"}")
  :local v ([$cfmRings]->("r" . ($d->"ring")))
  :local p0 [:pick ($cfmG->"managers") 0]
  # Hash des Agents mitgeben: Das Gerät lädt ihn per SFTP und kennt den Manager noch nicht - ohne Prüfung installierte
  # es, was ihm eine fremde Gegenstelle liefert
  :global cfmJson
  :local ah [:tostr ([$cfmJson ($b . "/archive/v" . $v . "/index.dat")]->"files"->"lib/agent.rsc")]
  :if ([:len $ah] = 0) do={ :error ({%ONB139 v=$v%}) }
  :local c ("/ppp/secret/remove [find where name=\"cfm:key\"]; /ppp/secret/add name=\"cfm:key\" password=\"" . $k . "\" disabled=yes service=any comment=\"cfm-sys:key sv=0\";")
  :set c ($c . "/system/script/remove [find where name=\"cfm-conf\"]; /system/script/add name=cfm-conf policy=read comment=\"cfm-sys:conf\" source=\"" . $conf . "\";")
  :set c ($c . "/tool/fetch url=\"sftp://" . $p0 . "/" . ($cfmG->"mgrPath") . "/archive/v" . $v . "/lib/agent.rsc\" user=" . $du . " dst-path=cfm/agent-init.rsc as-value; :delay 1s; :local ax [/file/get cfm/agent-init.rsc contents]; /file/remove cfm/agent-init.rsc; :if ([:convert \$ax transform=sha512 to=hex] != \"" . $ah . "\") do={ :error \"agent.rsc: hash\" };")
  :set c ($c . "/system/script/remove [find where name=\"cfm-agent\"]; /system/script/add name=cfm-agent comment=\"cfm-sys:agent\" policy=ftp,reboot,read,write,policy,test,password,sensitive source=\$ax;")
  # noapply=yes: Bestandsgerät erst prüfen - Scheduler aus, kein erster Lauf. Danach $cfmPlan host=<n>,
  # anwenden mit $cfmExec ip=<ip> cmd="/system/scheduler/enable [find name=cfm-agent]" + $cfmPush host=<n>
  :local sdis "no"; :if ($noapply = "yes") do={ :set sdis "yes" }
  :set c ($c . "/system/scheduler/remove [find where name=\"cfm-agent\"]; /system/scheduler/add name=cfm-agent comment=\"cfm-sys:agent\" start-time=startup interval=" . ($cfmG->"interval") . " disabled=" . $sdis . " on-event=\"/system script run cfm-agent\"; :put ok")
  :set r [$cfmExec ip=$ip cmd=$c]
  :if (!(($r->"output") ~ "ok")) do={
    # device-mode home sperrt fetch und scheduler (TODO 101): Freigabe nur am Gerät
    :local dh ""
    :if (($r->"output") ~ "device-mode") do={ :set dh {%ONB031%} }
    :global cfmAsc; :error ({%ONB032 output=($r->"output") dh=[$cfmAsc $dh]%})
  }
  # 6) Vertrauen: neues Gerät kennt alle Manager; neuer Manager wird allen Geräten bekannt
  :global cfmTrust
  :if (("," . ($d->"role") . ",") ~ ",manager") do={ $cfmTrust } else={ $cfmTrust host=$name }
  :if ($noapply = "yes") do={
    :put ({%ONB033 name=$name serial=$serial role=($d->"role") ring=($d->"ring") name2=$name%})
    :log info ({%ONB034 name=$name serial=$serial%})
    :return ""
  }
  :local ex ":execute \"/system script run cfm-agent\""
  $cfmExec ip=$ip cmd=$ex
  :put ({%ONB035 name=$name serial=$serial role=($d->"role") ring=($d->"ring")%})
  :log info ({%ONB036 name=$name serial=$serial%})
}

# ---------- Bootstrap-Datei für neue Geräte ----------
:global cfmBootstrap do={
  :global cfmLower
  :global cfmMB; :global cfmWrite; :global cfmInvLoad; :global cfmG; :global cfmLoadData; :global cfmRead
  :global cfmPemEsc
  $cfmLoadData
  :local b [$cfmMB]
  :local keys ""
  :foreach n,d in=[$cfmInvLoad] do={
    :if (("," . ($d->"role") . ",") ~ ",manager") do={
      :local k [$cfmRead ($b . "/meta/keys/" . [$cfmLower $n] . ".pem")]
      :if ([:len $k] > 0) do={ :set keys ($keys . ";\"" . [$cfmPemEsc $k] . "\"") }
    }
  }
  :local mv ($cfmG->"mgmtVlan")
  :global cfmVlans
  :local vv ($cfmVlans->[:tostr $mv])
  :local go 1
  :if ([:len [:tostr ($vv->"gw")]] > 0) do={ :set go [:tonum ($vv->"gw")] }
  :local net ("192.168." . $mv . ".0/24")
  :if ([:len [:tostr ($vv->"net")]] > 0) do={ :set net ($vv->"net") }
  :local na [:toip [:pick $net 0 [:find $net "/"]]]
  :local gwip [:tostr ($na + $go)]
  :local pfx [:pick $net ([:find $net "/"] + 1) [:len $net]]
  :local ipx ([:tostr ($na + 99)] . "/" . $pfx)
  :local up "ether1"
  :local out ($b . "/cfm-bootstrap.rsc")
  :local hint {%ONB037%}
  # name=<n>: gerätespezifisch für den Onboarding-Push (MGMT-IP aus dem Inventar, alle Ports)
  :global cfmHostName
  :local nn [$cfmHostName $name]; :local name $nn
  :if ([:len $name] > 0) do={
    :local d ([$cfmInvLoad]->$name)
    :if ([:typeof $d] != "array") do={ :error ({%ONB038 name=$name%}) }
    :set ipx (($d->"ip") . "/" . $pfx)
    :set up "*"
    :set out ($b . "/onb/" . [$cfmLower $name] . "-bootstrap.rsc")
    :set hint ({%ONB039 name=$name%})
  }
  :local s ({%ONB040%} . [/system/clock/get date] . " von " . [/system/identity/get name] . "\n" . $hint)
  :set s ($s . ":local ip \"" . $ipx . "\"\n:local uplink \"" . $up . "\"\n:local mv " . $mv . "\n:local gw \"" . $gwip . "\"\n")
  :set s ($s . ":local keys {" . [:pick $keys 1 [:len $keys]] . "}\n")
  :global cfmRings
  :local body [$cfmRead ($b . "/archive/v" . ([$cfmRings]->"latest") . "/lib/bootstrap-body.rsc")]
  :if ([:len $body] = 0) do={ :set body [$cfmRead ($b . "/work/lib/bootstrap-body.rsc")] }
  $cfmWrite $out ($s . $body)
  :if ([:len $name] = 0) do={ :put ({%ONB041 out=$out%}) }
  :return $out
}

# ---------- Host-Keys prüfen (DS1.5.1, global.rsc "sshHostKeys"="pin") ----------
# Geräte kennen die Host-Keys der Manager (Manifest "mk" -> Rolle base, known-hosts "cfm:kh:m"; nach Enroll und
# Schlüsselwechsel sofort per $cfmKhPush), Manager die aller aufgenommenen Geräte ("cfm:kh:d", $cfmKhLocal). Erster
# Kontakt: Onboarding-VLAN vertraut (Rolle base), $cfmEnroll und das Onboarding vertrauen der Adresse des Geräts, bis
# sein Schlüssel feststeht ($cfmKhTrust). Host-Key = meta/hostkeys/<n>.pub (OpenSSH), sonst aus meta/keys/<n>.pem
# (beim Enroll ist beides derselbe Schlüssel). Der private Host-Key jedes Managers liegt im Vault (hostkey.<n>,
# nur der Base64-Teil), $cfmHostKeyRestore spielt ihn auf einem Ersatzgerät ein.
:global cfmKhPin do={
  :global cfmG; :global cfmLoadData
  :if ([:typeof $cfmG] != "array") do={ :onerror e in={ $cfmLoadData } do={ :global cfmMgrData; :set cfmMgrData 0 } }
  :return ([:tostr ($cfmG->"sshHostKeys")] = "pin")
}
# Base64-Teil eines PEM (ohne Kopf, Fuß und Zeilenumbrüche)
:global cfmPemB64 do={
  :local p [:tostr $1]
  :local a [:find $p "-----" 5]
  :if ([:typeof $a] = "nil") do={ :return "" }
  :set a [:find $p "\n" $a]
  :local z [:find $p "-----END"]
  :if ([:typeof $a] = "nil" or [:typeof $z] = "nil") do={ :return "" }
  :local r ""
  :for i from=($a + 1) to=($z - 1) do={ :local c [:pick $p $i]; :if ($c != "\n" and $c != "\r") do={ :set r ($r . $c) } }
  :return $r
}
# öffentlicher ed25519-Schlüssel als PEM -> "ssh-ed25519 AAAA…" (Format von /ip/ssh/known-hosts), sonst ""
:global cfmSshPub do={
  :global cfmPemB64
  :local b [$cfmPemB64 $1]
  :if ([:len $b] = 0) do={ :return "" }
  :local h [:convert from=base64 to=hex $b]
  :if ([:len $h] != 88 or [:pick $h 0 24] != "302a300506032b6570032100") do={ :return "" }
  :return ("ssh-ed25519 " . [:convert from=hex to=base64 ("0000000b7373682d6564323535313900000020" . [:pick $h 24 88])])
}
:global cfmHostKey do={
  :global cfmMB; :global cfmRead; :global cfmLower; :global cfmSshPub
  :local f ([$cfmMB] . "/meta/hostkeys/" . [$cfmLower $name] . ".pub")
  :local k [$cfmRead $f]
  :local z [:find $k "\n"]
  :if ([:typeof $z] = "num") do={ :set k [:pick $k 0 $z] }
  :if ($k ~ "^ssh-") do={ :return $k }
  :return [$cfmSshPub [$cfmRead ([$cfmMB] . "/meta/keys/" . [$cfmLower $name] . ".pem")]]
}
# Host-Key eines Geräts festhalten (pem = öffentlicher Schlüssel als PEM)
:global cfmHostKeySet do={
  :global cfmMB; :global cfmWrite; :global cfmLower; :global cfmSshPub
  :local k [$cfmSshPub $pem]
  :if ([:len $k] > 0) do={ $cfmWrite ([$cfmMB] . "/meta/hostkeys/" . [$cfmLower $name] . ".pub") ($k . "\n") }
  :return $k
}
# {Adresse=Host-Key} der Manager-Adressen aus global.rsc managers (je Adresse der Manager mit dieser IP im
# Inventar); ov/ok: Schlüssel eines Managers vorab ersetzen (Schlüsselwechsel)
:global cfmKhMgr do={
  :global cfmG; :global cfmInvLoad; :global cfmHostKey
  :local inv [$cfmInvLoad]
  :local r ({})
  :foreach ip in=($cfmG->"managers") do={
    :foreach n,d in=$inv do={
      :if ([:tostr ($d->"ip")] = [:tostr $ip] and ("," . [:tostr ($d->"role")] . ",") ~ ",manager") do={
        :local k [$cfmHostKey name=$n]
        :if ([:len $k] > 0) do={ :set ($r->[:tostr $ip]) $k }
      }
    }
  }
  :return $r
}
# Soll der Manager selbst: aufgenommene Geräte (ohne die Manager-Adressen, die pflegt die Rolle base) und der
# Hook-Host (hook.hostKey)
:global cfmKhLocal do={
  :global cfmKhPin; :global cfmInvLoad; :global cfmEnrolled; :global cfmHostKey; :global cfmKhApply; :global cfmG
  # ohne Daten (Backup vor dem ersten Spiegel) nichts ändern
  :if (![$cfmKhPin] and [:typeof $cfmG] != "array") do={ :return 0 }
  :local w ({})
  :if ([$cfmKhPin]) do={
    :local mi ({})
    :foreach ip in=($cfmG->"managers") do={ :set ($mi->[:tostr $ip]) 1 }
    :foreach n,d in=[$cfmInvLoad] do={
      :local ip [:tostr ($d->"ip")]
      :if ([$cfmEnrolled $d] and [:len $ip] > 0 and [:typeof ($mi->$ip)] = "nothing") do={
        :local k [$cfmHostKey name=$n]
        :if ([:len $k] > 0) do={ :set ($w->$ip) $k }
      }
    }
    :local hh [:tostr ($cfmG->"hook"->"host")]
    :local hk [:tostr ($cfmG->"hook"->"hostKey")]
    :if ([:len $hh] > 0 and $hk ~ "^ssh-") do={ :set ($w->$hh) $hk }
  }
  :return [$cfmKhApply m=$w t="d"]
}
# Host-Keys der Manager per ssh-exec auf die Geräte (host= nur eines), wie das Manifest es beim nächsten Apply täte -
# nach Enroll und Schlüsselwechsel eines Managers sofort, sonst zögen die Geräte bis dahin nicht mehr
:global cfmKhPush do={
  :global cfmKhPin; :global cfmKhMgr; :global cfmInvLoad; :global cfmEnrolled; :global cfmExec
  :if (![$cfmKhPin]) do={ :return 0 }
  :local mk [$cfmKhMgr]
  :local c ":if ([:typeof ([/ip/ssh/get]->\"known-hosts-validation\")] != \"nothing\") do={ /ip/ssh/known-hosts/remove [find where comment=\"cfm:kh:m\"];"
  :foreach ip,k in=$mk do={ :set c ($c . " /ip/ssh/known-hosts/remove [find where host=\"" . $ip . "\"]; /ip/ssh/known-hosts/add host=\"" . $ip . "\" key=\"" . $k . "\" comment=\"cfm:kh:m\";") }
  :set c ($c . " }; :put kh-ok")
  :local n 0
  :foreach nm,d in=[$cfmInvLoad] do={
    :if (([:len $host] = 0 or $host = $nm) and [$cfmEnrolled $d]) do={
      :local r [$cfmExec ip=($d->"ip") cmd=$c]
      :if (($r->"output") ~ "kh-ok") do={ :set n ($n + 1) } else={ :log warning ({%SEC026 nm=$nm o=[:pick ($r->"output") 0 120]%}) }
    }
  }
  :return $n
}
# Adresse vorübergehend vertrauen (on=yes, 30 min) bzw. nicht mehr (on=no): erster Kontakt beim Enroll
:global cfmKhTrust do={
  :global cfmKhPin; :global cfmKhTmp; :global cfmKhTrusted; :global cfmKhTsSet
  :if (![$cfmKhPin]) do={ :return false }
  :if ([:typeof $cfmKhTmp] != "array") do={ :set cfmKhTmp ({}) }
  :if ($on = "yes") do={ :set ($cfmKhTmp->[:tostr $ip]) (([:tonsec [:timestamp]] / 1000000000) + 1800) } else={ :set ($cfmKhTmp->[:tostr $ip]) }
  $cfmKhTsSet [$cfmKhTrusted]
  :return true
}
# Privaten Host-Key eines Managers im Vault ablegen (hostkey.<n>): prv = PEM, sonst vom Manager holen (ssh-exec; der
# Primary bei sich selbst ohne SSH). Für $cfmHostKeySave und Enroll/Schlüsselwechsel
:global cfmHostKeyVault do={
  :global cfmVaultSet; :global cfmPemB64; :global cfmExec; :global cfmBetween; :global cfmInvLoad
  :local p [:tostr $prv]
  :if ([:len $p] = 0) do={
    :local d ([$cfmInvLoad]->$name)
    :global cfmKeyGuard
    :local vc ":onerror e in={ /file/remove [find where name~\"^cfm-hv\"] } do={}; /ip/ssh/export-host-key key-file-prefix=cfm-hv; :delay 1s; :put \"<<PRV\"; :put [/file/get cfm-hv_ed25519.pem contents]; :put \"PRV>>\"; /file/remove [find where name~\"^cfm-hv\"]"
    :local kg [$cfmKeyGuard c=$vc]
    :if ($name = [/system/identity/get name]) do={
      :local x
      :onerror e in={ :set x [[:parse ($kg->"on")]] } do={ :put $e; :return false }
      :onerror e in={
        /ip/ssh/export-host-key key-file-prefix=cfm-hv
        :delay 1s
        :set p [/file/get cfm-hv_ed25519.pem contents]
      } do={ :put $e }
      :onerror e in={ /file/remove [find where name~"^cfm-hv"] } do={}
      :set x [[:parse ($kg->"off")]]
    } else={ :set p [$cfmBetween ([$cfmExec ip=($d->"ip") cmd=($kg->"cmd")]->"output") "<<PRV" "PRV>>"] }
  }
  :local b [$cfmPemB64 $p]
  :if ([:len $b] < 40) do={ :return false }
  $cfmVaultSet ("hostkey." . $name) $b
  :return true
}
# $cfmHostKeySave [host=<manager>]: private Host-Keys aller (bzw. eines) Manager im Vault sichern
:global cfmHostKeySave do={
  :global cfmInvLoad; :global cfmEnrolled; :global cfmHostKeyVault; :global cfmHostName
  :local hn [$cfmHostName $host]; :local host $hn
  :local n 0
  :foreach nm,d in=[$cfmInvLoad] do={
    :if (([:len $host] = 0 or $host = $nm) and [$cfmEnrolled $d] and ("," . [:tostr ($d->"role")] . ",") ~ ",manager") do={
      :if ([$cfmHostKeyVault name=$nm]) do={ :set n ($n + 1); :put ({%SEC027 nm=$nm%}) } else={ :put ({%SEC028 nm=$nm%}) }
    }
  }
  :return $n
}
# $cfmHostKeyRestore [name=<manager>]: Host-Key aus dem Vault einspielen (Ersatzgerät für einen Manager, Admin-Guide 12):
# Host-Key und die Kopien als private Schlüssel der User (cfm, Admin-User) - die Geräte kennen den alten Manager
# dann wieder als Host und als User cfm. Datei per :execute file= statt /file/add (das protokolliert den Inhalt)
:global cfmHostKeyRestore do={
  :global cfmVaultGet
  :local nm [:tostr $name]
  :if ([:len $nm] = 0) do={ :set nm [/system/identity/get name] }
  :local b [$cfmVaultGet ("hostkey." . $nm)]
  :if ([:len $b] < 40) do={ :error ({%SEC029 nm=$nm%}) }
  # alles unter $cfmKeyGuard (DS2.6): Auf einem Ersatz mit wiederhergestellten Usern läse sonst jemand mit
  :global cfmKeyGuard; :global cfmKeyFile
  :local kg [$cfmKeyGuard]
  :local x [[:parse ($kg->"on")]]
  :local er ""
  :onerror e in={
    :local kf [$cfmKeyFile "cfm-hr" ("-----BEGIN PRIVATE KEY-----\n" . $b . "\n-----END PRIVATE KEY-----\n")]
    /ip/ssh/import-host-key private-key-file=$kf
    :onerror e2 in={ /file/remove [find where name~"^cfm-hr"] } do={}
    :local us ({})
    :foreach i in=[/user/ssh-keys/private/find] do={ :set ($us->[/user/ssh-keys/private/get $i user]) 1 }
    :set ($us->"cfm") 1
    :foreach u,y in=$us do={
      :local old [/user/ssh-keys/private/find where user=$u]
      /ip/ssh/export-host-key key-file-prefix=cfm-hr
      :delay 1s
      :onerror e2 in={ /user/ssh-keys/private/import user=$u private-key-file=cfm-hr_ed25519.pem; :foreach i in=$old do={ /user/ssh-keys/private/remove $i } } do={ :put ({%SEC030 u=$u e=$e2%}) }
      :onerror e2 in={ /file/remove [find where name~"^cfm-hr"] } do={}
    }
  } do={ :set er $e }
  :onerror e in={ /file/remove [find where name~"^cfm-hr"] } do={}
  :set x [[:parse ($kg->"off")]]
  :if ([:len $er] > 0) do={ :global cfmErrTxt; :error [$cfmErrTxt $er] }
  :put ({%SEC031 nm=$nm fp=[/ip/ssh/get host-key-fingerprint]%})
  :log info ({%SEC032 nm=$nm%})
}
