# ============================================================
# cfm lib/mgr-onboard.rsc – Manager-Funktionen: Onboarding per Push in die Werks-Config
#   $cfmRegister, $cfmOnboard, $cfmOnboardStatus, $cfmOnboardAbort, $cfmPending, $cfmApprove,
#   $cfmOnboardQueue (Warteschlange, TODO 114, DO2.4)
#   Ablauf je Minute: $cfmOnbTick (aus $cfmOnbTickRun, Scheduler cfm-mgr-onb-tick, DM2.2)
#   (Übersicht aller Befehle: lib/mgr-core.rsc)
# ============================================================
# ---------- Onboarding: Push in die Werks-Config ----------
# $cfmRegister -> $cfmOnboard sw=.. port=.. -> Gerät einstecken -> $cfmOnbTick (im Tick)
# Switch nicht verwaltet: $cfmOnboard manual=yes, der Admin schaltet den Port selbst (TODO 31)

# Versionsvergleich: $1 >= $2  (z.B. "7.24.2 (stable)" gegen "7.20", "7.25beta5" gegen "7.24.4").
# Vorabversionen liegen vor der fertigen Version: 7.25beta5 < 7.25rc1 < 7.25 < 7.25.1
:global cfmVerGe do={
  # "7.25beta5" -> {7;25;0;1;5}: drei Zahlen, Stufe (alpha 0, beta 1, rc 2, fertig 3), Vorabnummer
  :local sp do={
    :local s [:tostr $1]
    :set s [:pick $s 0 [:find ($s . " ") " "]]
    # Vorabkennung beginnt beim ersten Zeichen, das weder Ziffer noch Punkt ist
    :local p -1
    :for i from=0 to=([:len $s] - 1) do={ :if ($p < 0 and !([:pick $s $i] ~ "[0-9.]")) do={ :set p $i } }
    :local pre ""
    :if ($p >= 0) do={ :set pre [:pick $s $p [:len $s]]; :set s [:pick $s 0 $p] }
    :local r ({})
    :set s ($s . ".")
    :local st 0
    :for i from=0 to=([:len $s] - 1) do={
      :if ([:pick $s $i] = ".") do={ :set ($r->[:len $r]) [:tonum [:pick $s $st $i]]; :set st ($i + 1) }
    }
    :while ([:len $r] < 3) do={ :set ($r->[:len $r]) 0 }
    :local stg 3
    :local pn 0
    :if ([:len $pre] > 0) do={
      :set stg 0
      :if ($pre ~ "^beta") do={ :set stg 1 }
      :if ($pre ~ "^rc") do={ :set stg 2 }
      :local q 0
      :while ($q < [:len $pre] and !([:pick $pre $q] ~ "[0-9]")) do={ :set q ($q + 1) }
      :set pn [:tonum [:pick $pre $q [:len $pre]]]
    }
    :set ($r->3) $stg
    :set ($r->4) $pn
    :return $r
  }
  :local a [$sp $1]
  :local b [$sp $2]
  :for i from=0 to=4 do={
    :local x ($a->$i)
    :local y ($b->$i)
    :if ([:typeof $x] != "num") do={ :set x 0 }
    :if ([:typeof $y] != "num") do={ :set y 0 }
    :if ($x > $y) do={ :return true }
    :if ($x < $y) do={ :return false }
  }
  :return true
}

# VID des Onboarding-VLANs (vlans.rsc: onboard="yes"), "" wenn keins; cfmVlans muss geladen sein
:global cfmOnbVid do={
  :global cfmVlans
  :foreach vid,v in=$cfmVlans do={ :if ([:tostr ($v->"onboard")] = "yes") do={ :return $vid } }
  :return ""
}

:global cfmRegister do={
  :global cfmLower
  :global cfmInvLoad; :global cfmInvSave; :global cfmVaultSet; :global cfmMB; :global cfmRings; :global cfmHostName
  :local nn [$cfmHostName $name]
  :if ([:len $nn] > 0 and $nn != $name) do={ :put ({%ONB042 name=$name nn=$nn%}) }
  :local name $nn
  :if ([:len $name] = 0 or [:len $serial] = 0 or [:len $ip] = 0) do={ :error {%ONB043%} }
  :if (!($serial ~ "^[A-Za-z0-9+/=_-]+\$") or [:len $serial] > 64) do={ :error ({%ONB137 s=[:pick $serial 0 40]%}) }
  :local inv [$cfmInvLoad]
  :local d ($inv->$name)
  :if ([:typeof $d] != "array") do={ :set d ({"role"="switch";"ring"=2}) }
  :set ($d->"serial") $serial
  :set ($d->"ip") $ip
  :if ([:len $role] > 0) do={ :set ($d->"role") $role }
  :if ([:len [:tostr $ring]] > 0) do={ :set ($d->"ring") [:tonum $ring] }
  :set ($inv->$name) $d
  $cfmInvSave $inv
  :if ([:len $pw] > 0) do={ $cfmVaultSet ("init." . $serial) $pw }
  :local v ([$cfmRings]->"latest")
  :global cfmFileEx
  :if (![$cfmFileEx ([$cfmMB] . "/archive/v" . $v . "/hosts/" . [$cfmLower $name] . ".rsc")]) do={
    :put ({%ONB044 name=[$cfmLower $name] v=$v%})
  }
  :put ({%ONB045 name=$name serial=$serial role=($d->"role") ring=($d->"ring") ip=$ip%})
}

:global cfmPending do={
  :global cfmJson; :global cfmMB
  :local p [$cfmJson ([$cfmMB] . "/meta/pending.dat")]
  :if ([:len $p] = 0) do={ :put {%ONB046%}; :return 0 }
  :foreach s,d in=$p do={ :put ($s . "  " . ($d->"model") . "  RouterOS " . ($d->"ver") . "  an " . ($d->"addr")) }
  :put {%ONB047%}
  :return [:len $p]
}

:global cfmApprove do={
  :global cfmRegister; :global cfmJson; :global cfmWrite; :global cfmMB
  $cfmRegister name=$name serial=$serial ip=$ip role=$role ring=$ring pw=$pw
  :local f ([$cfmMB] . "/meta/pending.dat")
  :local p [$cfmJson $f]
  :set ($p->$serial)
  $cfmWrite $f [:serialize to=json $p]
  :put {%ONB048%}
}

# Port auf dem Switch in den Onboarding-Modus schalten (on=yes: PVID = Onboarding-VLAN,
# untagged; die tagged VLANs des Profils bleiben) inkl. Fail-safe-Timer; on=no: Timer weg.
# Zurück aufs Profil setzt anschließend ein erzwungener Apply des Switches ($cfmOnboardEnd).
:global cfmOnbPort do={
  :global cfmInvLoad; :global cfmExec; :global cfmG; :global cfmLoadData; :global cfmOnbVid
  $cfmLoadData
  :local d ([$cfmInvLoad]->$sw)
  :if ([:typeof $d] != "array") do={ :error ({%ONB049 sw=$sw%}) }
  :local c "/system/scheduler/remove [find where name=\"cfm-onboard-revert\"]; :put ok"
  :if ($on = "yes") do={
    :local ov [$cfmOnbVid]
    :if ([:len $ov] = 0) do={ :error {%ONB050%} }
    :local fs ([:totime ($cfmG->"onboard"->"timeout")] + 10m)
    # Reihenfolge: erst Bridge-VLAN-Tabelle (Port aus "tagged" nehmen und in einem Schritt nach
    # "untagged" – ein Trunk ist dort bereits tagged), erst dann die PVID
    :set c (":local p [/interface/bridge/port/find where interface=\"" . $port . "\"]; :if ([:len \$p] = 0) do={ :error \"" . {%ONB093 port=$port%} . "\" }; :local v [/interface/bridge/vlan/find where bridge=bridge and vlan-ids=" . $ov . "]; :if ([:len \$v] = 0) do={ /interface/bridge/vlan/add bridge=bridge vlan-ids=" . $ov . " untagged=" . $port . " comment=\"cfm-sys:onboard\" } else={ :local nt ({}); :foreach x in=[/interface/bridge/vlan/get \$v tagged] do={ :if ([:len \$x] > 0 and \$x != \"" . $port . "\") do={ :set (\$nt->[:len \$nt]) \$x } }; :local nu ({}); :foreach x in=[/interface/bridge/vlan/get \$v untagged] do={ :if ([:len \$x] > 0 and \$x != \"" . $port . "\") do={ :set (\$nu->[:len \$nu]) \$x } }; :set (\$nu->[:len \$nu]) \"" . $port . "\"; /interface/bridge/vlan/set \$v tagged=\$nt untagged=\$nu }; /interface/bridge/port/set \$p pvid=" . $ov . " frame-types=admit-all; /system/scheduler/remove [find where name=\"cfm-onboard-revert\"]; /system/scheduler/add name=cfm-onboard-revert interval=" . $fs . " comment=\"cfm-sys:onboard\" on-event=\":global cfmArg \\\"force\\\"; /system/scheduler/remove [find where name=cfm-onboard-revert]; /system script run cfm-agent\"; :put ok")
  }
  :local r [$cfmExec ip=($d->"ip") cmd=$c]
  :return ($r->"output")
}

:global cfmOnboard do={
  :global cfmJson; :global cfmWrite; :global cfmMB; :global cfmOnbPort; :global cfmNow; :global cfmInvLoad
  :global cfmLoadData; :global cfmOnbVid; :global cfmOnbWhere; :global cfmHostName
  # sw=/name= in beliebiger Schreibweise (TODO 77); ein nicht verwalteter Switch (manual=yes) bleibt, wie er ist
  :local sn [$cfmHostName $sw]; :local sw $sn
  :local nn [$cfmHostName $name]; :local name $nn
  # manual=yes (TODO 31): Der Port hängt an einem Switch, den cfm nicht verwaltet. Der Admin schaltet
  # ihn selbst ins Onboarding-VLAN und zurück; kein Fail-safe, kein Push an den Switch. sw/port sind
  # dann nur eine Notiz für Status und Log.
  :local man ($manual = "yes")
  :if (!$man and ([:len $sw] = 0 or [:len $port] = 0)) do={ :error {%ONB053%} }
  :local f ([$cfmMB] . "/meta/onboard.dat")
  :local ses [$cfmJson $f]
  :if ([:len [:tostr ($ses->"state")]] > 0) do={ :error ({%ONB054 ses=[$cfmOnbWhere $ses] state=($ses->"state")%}) }
  :if ([:len $name] > 0 and [:typeof ([$cfmInvLoad]->$name)] != "array") do={ :error ({%ONB055 name=$name%}) }
  :if ($man) do={
    $cfmLoadData
    :local ov [$cfmOnbVid]
    :if ([:len $ov] = 0) do={ :error {%ONB050%} }
    :local ns ({"sw"=[:tostr $sw];"port"=[:tostr $port];"man"=1;"name"=[:tostr $name];"t0"=[$cfmNow];"state"="wait";"upd"=0;"msg"={%ONB056%}})
    $cfmWrite $f [:serialize to=json $ns]
    :local wo {%ONB057%}
    :if ([:len $sw] > 0 or [:len $port] > 0) do={ :set wo ({%ONB058%} . [:tostr $sw] . "/" . [:tostr $port]) }
    :log info ({%ONB059 wo=$wo%})
    :put ({%ONB060 wo=$wo ov=$ov ov2=$ov%})
    :return ""
  }
  # Zielport prüfen (Hardware 2026-12-06): Das Gerät spricht nach dem Bootstrap MGMT getaggt. Ein Port, der das
  # MGMT-VLAN des Switches nicht getaggt führt (Access-Profil), lässt es unerreichbar - und dessen BPDU-Guard sperrt
  # schon die Werks-Bridge (RSTP). Unklarer Stand (kein Ergebnis) hält nicht auf.
  :global cfmExec
  :local ck (":local r \"\"; :onerror e in={ :local mi [/ip/address/get [find where comment~\"^cfm:ip:mgmt\"] interface]; :local vid [/interface/vlan/get [find where name=\$mi] vlan-id]; :local t \"no\"; :foreach v in=[/interface/bridge/vlan/find where vlan-ids=\$vid] do={ :foreach x in=[/interface/bridge/vlan/get \$v tagged] do={ :if (\$x = \"" . $port . "\") do={ :set t \"yes\" } } }; :set r (\"mgmt=\" . \$vid . \" tagged=\" . \$t) } do={}; :put \$r")
  :local cr [:tostr ([$cfmExec ip=([$cfmInvLoad]->$sw->"ip") cmd=$ck]->"output")]
  :if ($cr ~ "tagged=no") do={
    :local mv [:pick $cr ([:find $cr "mgmt="] + 5) [:find $cr " tagged"]]
    :error ({%ONB101 sw=$sw port=$port mv=$mv%})
  }
  :local r [$cfmOnbPort sw=$sw port=$port on="yes"]
  :if (!($r ~ "(^|\n)ok")) do={
    # nichts halb umgeschaltet zurücklassen: Switch per erzwungenem Apply auf sein Profil
    :global cfmPush
    $cfmPush host=$sw force="yes"
    :error ({%ONB061 r=$r%})
  }
  :local ns ({"sw"=$sw;"port"=$port;"name"=[:tostr $name];"t0"=[$cfmNow];"state"="wait";"upd"=0;"msg"={%ONB056%}})
  $cfmWrite $f [:serialize to=json $ns]
  :log info ({%ONB094 sw=$sw port=$port%})
  :put ("Onboarding-Port " . $sw . "/" . $port . {%ONB063%})
}

# Ort der Sitzung für Status und Log: "sw/port", bei manual=yes "manuell" bzw. "manuell sw/port"
:global cfmOnbWhere do={
  :local w ""
  :if ([:len [:tostr ($1->"sw")]] > 0 or [:len [:tostr ($1->"port")]] > 0) do={ :set w ([:tostr ($1->"sw")] . "/" . [:tostr ($1->"port")]) }
  :if ([:tostr ($1->"man")] = "1") do={
    :if ([:len $w] > 0) do={ :return ({%ONB095 w=$w%}) }
    :return {%ONB096%}
  }
  :return $w
}

:global cfmOnboardStatus do={
  :global cfmJson; :global cfmMB; :global cfmOnbWhere
  :local s [$cfmJson ([$cfmMB] . "/meta/onboard.dat")]
  :local q [$cfmJson ([$cfmMB] . "/meta/onbqueue.dat")]
  :if ([:len [:tostr ($s->"state")]] = 0) do={ :put {%ONB064%} } else={
    :put ({%ONB065 s=[$cfmOnbWhere $s] state=($s->"state") name=[:tostr ($s->"name")] msg=[:tostr ($s->"msg")]%})
  }
  # Warteschlange (TODO 114): nur ein Hinweis, die Liste zeigt $cfmOnboardQueue
  :if ([:len ($q->"q")] > 0) do={ :put ({%ONB122 n=[:len ($q->"q")]%}) }
  :return [:tostr ($s->"state")]
}

# Sitzung beenden: Fail-safe weg, Port per erzwungenem Apply zurück auf sein Profil.
# manual=yes: nichts am Switch, nur die Erinnerung ins Log, den Port von Hand zurückzustellen.
:global cfmOnboardEnd do={
  :global cfmJson; :global cfmWrite; :global cfmMB; :global cfmOnbPort; :global cfmPush; :global cfmOnbWhere
  :local f ([$cfmMB] . "/meta/onboard.dat")
  :local s [$cfmJson $f]
  :if ([:len [:tostr ($s->"state")]] = 0) do={ :return false }
  :local man ([:tostr ($s->"man")] = "1")
  :if (!$man) do={
    $cfmOnbPort sw=($s->"sw") port=($s->"port") on="no"
    $cfmPush host=($s->"sw") force="yes"
  }
  $cfmWrite $f "{}"
  :global cfmAsc; :log info ({%ONB066 s=[$cfmOnbWhere $s] msg=[$cfmAsc $msg]%})
  :if ($man) do={ :log warning {%ONB067%} }
  :return true
}

:global cfmOnboardAbort do={
  :global cfmOnboardEnd; :global cfmJson; :global cfmMB
  :local s [$cfmJson ([$cfmMB] . "/meta/onboard.dat")]
  :local man ([:tostr ($s->"man")] = "1")
  :if (![$cfmOnboardEnd msg={%ONB097%}]) do={ :put {%ONB064%}; :return "" }
  :global cfmOnbQDone; $cfmOnbQDone nm=[:tostr ($s->"name")] msg={%ONB097%}
  :if ($man) do={ :put {%ONB068%} } else={
    :put {%ONB069%}
  }
}

# Platzhalter ersetzen: $1 Text, $2 Suchtext, $3 Ersatz
:global cfmSub do={
  :local t [:tostr $1]
  :local o ""
  :local p [:find $t $2]
  :while ([:typeof $p] != "nil") do={
    :set o ($o . [:pick $t 0 $p] . $3)
    :set t [:pick $t ($p + [:len $2]) [:len $t]]
    :set p [:find $t $2]
  }
  :return ($o . $t)
}

# Onboarding-Schlüssel (O3 Variante A2, DO1.8.1): Der Stub im Branding-Paket lässt admin mit dem öffentlichen
# Onboarding-Schlüssel herein. Den privaten Teil (Vault onboard.key) hat nur der lokale User cfm-onb des Managers
# (Rolle manager); die Schlüssel von cfm und den Admin-Usern bleiben je Manager eigen. ssh-exec und /tool/fetch nehmen
# den privaten Schlüssel des ausführenden Users - Stufe 1 und 2 laufen deshalb per ssh-exec als cfm-onb an die eigene
# MGMT-IP (dort ist der Host-Schlüssel des Managers hinterlegt, den cfm und die Admin-User als privaten Schlüssel
# haben), und cfm-onb holt bzw. schickt die Dateien per SFTP als admin ohne Passwort.
# Richtet die Schlüssel von cfm-onb ein (je Sitzung neu: Rekey des Managers, neuer Onboarding-Schlüssel) und prüft den
# Weg. Liefert die eigene MGMT-IP, "" ohne Onboarding-Schlüssel im Vault oder "err: <Text>".
# onboard.key: PEM (PKCS#8, openssl genpkey -algorithm ed25519) oder nur dessen Base64-Zeile
:global cfmOnbKey do={
  :global cfmVaultGet; :global cfmG; :global cfmLoadData; :global cfmKeyGuard; :global cfmKeyFile; :global cfmInvLoad; :global cfmRead; :global cfmLower; :global cfmMB
  :local pk [$cfmVaultGet "onboard.key"]
  :if ([:len $pk] = 0) do={ :return "" }
  :if ([:len [/user/find where name="cfm-onb"]] = 0) do={ :return ("err: " . {%ONB130%}) }
  :if ([:typeof $cfmG] != "array") do={ $cfmLoadData }
  :local me ""
  :foreach m in=($cfmG->"managers") do={
    :if ([:len $me] = 0 and [:len [/ip/address/find where address~("^" . [:tostr $m] . "/")]] > 0) do={ :set me [:tostr $m] }
  }
  :if ([:len $me] = 0) do={ :return ("err: " . {%ONB131%}) }
  :if ([:typeof [:find $pk "BEGIN"]] = "nil") do={ :set pk ("-----BEGIN PRIVATE KEY-----\n" . $pk . "\n-----END PRIVATE KEY-----\n") }
  # öffentlicher Schlüssel dieses Managers (cfm und die Admin-User haben den privaten Teil): steht seit seiner Aufnahme in
  # meta/keys, ein Export ist nicht nötig
  :local hp ""
  :foreach n,d in=[$cfmInvLoad] do={ :if ([:tostr ($d->"ip")] = $me) do={ :set hp [$cfmRead ([$cfmMB] . "/meta/keys/" . [$cfmLower $n] . ".pem")] } }
  :if (!($hp ~ "BEGIN PUBLIC KEY")) do={ :return ("err: " . {%ONB132 e="meta/keys"%}) }
  # der Onboarding-Schlüssel liegt kurz als Datei: solange niemand sonst lesen lassen (DS2.6)
  :local kg [$cfmKeyGuard]
  :local ee ""
  :local x
  :onerror e in={ :set x [[:parse ($kg->"on")]] } do={ :return ("err: " . {%ONB132 e=$e%}) }
  :onerror e in={
    :onerror x2 in={ /file/remove [find where name~"^cfm-onb"] } do={}
    :local kf [$cfmKeyFile "cfm-onb" $pk]
    /user/ssh-keys/private/remove [find where user="cfm-onb"]
    /user/ssh-keys/private/import user="cfm-onb" private-key-file=$kf
    /file/add name="cfm-onbh.pem" contents=$hp
    :delay 300ms
    /user/ssh-keys/remove [find where user="cfm-onb"]
    /user/ssh-keys/import user="cfm-onb" public-key-file="cfm-onbh.pem"
  } do={ :set ee $e }
  :onerror x2 in={ /file/remove [find where name~"^cfm-onb"] } do={}
  :set x [[:parse ($kg->"off")]]
  :if ([:len $ee] > 0) do={ :return ("err: " . {%ONB132 e=$ee%}) }
  :local r ({"output"=""})
  :onerror e in={ :set r [/system/ssh-exec address=$me user="cfm-onb" command=":put cfm-onb-ok" as-value] } do={ :set ($r->"output") $e }
  :if (!([:tostr ($r->"output")] ~ "cfm-onb-ok")) do={ :return ("err: " . {%ONB133 me=$me e=[:pick [:tostr ($r->"output")] 0 120]%}) }
  :return $me
}

# SFTP als admin zum Werksgerät: mit Passwort p, oder k=<eigene MGMT-IP> mit dem Onboarding-Schlüssel (über cfm-onb,
# siehe $cfmOnbKey). up=yes: Upload l -> r, sonst Download r -> l
:global cfmOnbSftp do={
  :local ok false
  :if ([:len [:tostr $k]] > 0) do={
    :local c ("/tool/fetch url=\"sftp://" . $a . "/" . $r . "\" user=admin")
    :if ($up = "yes") do={ :set c ($c . " src-path=\"" . $l . "\" upload=yes as-value") } else={ :set c ($c . " dst-path=\"" . $l . "\" as-value") }
    :onerror e in={
      :local x [/system/ssh-exec address=$k user="cfm-onb" command=(":onerror e in={ " . $c . "; :put cfm-sftp-ok } do={ :put (\"cfm-sftp-err \" . \$e) }") as-value]
      :set ok ([:tostr ($x->"output")] ~ "cfm-sftp-ok")
    } do={}
    :return $ok
  }
  :onerror e in={
    :if ($up = "yes") do={
      /tool/fetch url=("sftp://" . $a . "/" . $r) user="admin" password=$p src-path=$l upload=yes as-value
    } else={
      /tool/fetch url=("sftp://" . $a . "/" . $r) user="admin" password=$p dst-path=$l as-value
    }
    :set ok true
  } do={}
  :return $ok
}

# Zustandsmaschine der Onboarding-Sitzung (Tick, jede Minute):
#   update -> wait -> probe -> eval -> (update | pending | devmode | push) -> enroll -> Ende
#   devmode -> wait (erneute Probe, bis device-mode fetch und scheduler erlaubt, TODO 101)
:global cfmOnbTick do={
  :global cfmLower; :global cfmSt
  :global cfmJson; :global cfmWrite; :global cfmMB; :global cfmNow; :global cfmG; :global cfmLoadData
  :global cfmInvLoad; :global cfmVaultGet; :global cfmOnbVid; :global cfmNet; :global cfmOnboardEnd
  :global cfmVerGe; :global cfmExec; :global cfmEnroll; :global cfmBootstrap; :global cfmRings
  :global cfmRead; :global cfmSub; :global cfmOnbSftp; :global cfmOnbPort; :global cfmHook; :global cfmOnbBusy
  :local b [$cfmMB]
  :local f ($b . "/meta/onboard.dat")
  :local s [$cfmJson $f]
  :local st [:tostr ($s->"state")]
  :if ([:len $st] = 0) do={ :return "" }
  :local t00 [:tostr ($s->"t0")]
  :local now [$cfmNow]
  :if ([:typeof $cfmOnbBusy] = "num" and ($now - $cfmOnbBusy) < 300) do={ :return "busy" }
  :set cfmOnbBusy $now
  $cfmLoadData
  :local to ([:tonsec [:totime ($cfmG->"onboard"->"timeout")]] / 1000000000)
  :if (($now - [:tonum ($s->"t0")]) > $to) do={
    :set cfmOnbBusy; $cfmOnboardEnd msg=({%ONB070 st=$st%})
    :global cfmNotify; $cfmNotify ev="onboard" host=[:tostr ($s->"name")] st="once" msg=({%ONB071 st=$st%})
    :global cfmOnbQDone; $cfmOnbQDone nm=[:tostr ($s->"name")] msg=({%ONB070 st=$st%})
    :return "timeout"
  }
  # Port neu umschalten, solange das Werksgerät im Onboarding-VLAN erreichbar sein muss: Ein Apply des Switches (z.B.
  # nach einem Release) setzt ihn auf sein Profil zurück (Nutzer 2026-12-09, DO2.4). wait schaltet selbst.
  :if ([:tostr ($s->"man")] != "1" and ($st ~ "^(probe|eval|pending|devmode)\$" or ($st = "push" and [:len [:tostr ($s->"tp")]] = 0))) do={
    $cfmOnbPort sw=($s->"sw") port=($s->"port") on="yes"
  }
  :local ov [$cfmOnbVid]
  :local onet [$cfmNet $ov]
  :local gw [:tostr ($onet->"gw")]
  :local inv [$cfmInvLoad]
  :local rv ([$cfmRings]->"latest")
  :local fail ""
  :local pw ""
  :if ([:len [:tostr ($s->"pwk")]] > 0 and ($s->"pwk") != "-" and ($s->"pwk") != "key") do={ :set pw [$cfmVaultGet ($s->"pwk")] }
  # Onboarding-Schlüssel (O3): eigene MGMT-IP für $cfmOnbSftp k=, sobald die Probe mit dem Schlüssel durchkam
  :local kk ""
  :if ([:tostr ($s->"pwk")] = "key") do={ :set kk [:tostr ($s->"kip")] }

  # update: nach dem Update-Neustart erneut prüfen
  :if ($st = "update") do={
    :if (($now - [:tonum ($s->"tu")]) > 150) do={ :set st "wait"; :set ($s->"msg") {%ONB072%} }
  }

  # devmode: nach 2 min erneut proben (TODO 101); über wait, das auch den Fail-safe des Ports erneuert
  :if ($st = "devmode") do={
    :if (($now - [:tonum ($s->"tdm")]) > 110) do={ :set st "wait" }
  }

  # wait: Gerät suchen (Werks-IP .1 oder DHCP-Lease) und Probe hochladen
  :if ($st = "wait") do={
    :if ([:tostr ($s->"man")] != "1") do={ $cfmOnbPort sw=($s->"sw") port=($s->"port") on="yes" }
    :local probe [$cfmRead ($b . "/archive/v" . $rv . "/lib/onboard-probe.rsc")]
    :if ([:len $probe] = 0) do={ :set fail ({%ONB073 rv=$rv%}) } else={
      :set probe [$cfmSub [$cfmSub $probe "@GW@" $gw] "@CH@" [:tostr ($cfmG->"rosChannel")]]
      :set probe [$cfmSub [$cfmSub $probe "@DATE@" [/system/clock/get date]] "@TIME@" [:tostr [/system/clock/get time]]]
      $cfmWrite ($b . "/onb/probe.rsc") $probe
      :local cands ({})
      :local dip [:tostr (($onet->"addr") + 1)]
      :if ([/ping $dip count=1] > 0) do={ :set ($cands->[:len $cands]) $dip }
      :foreach l in=[/ip/dhcp-server/lease/find where server=("dhcp" . $ov) and status="bound"] do={
        :set ($cands->[:len $cands]) [:tostr [/ip/dhcp-server/lease/get $l address]]
      }
      :local pks ({})
      # zuerst der Onboarding-Schlüssel (Geräte mit dem Stub aus dem Branding-Paket), einmal je Sitzung eingerichtet
      :if ([:typeof ($s->"kip")] = "nothing") do={
        :global cfmOnbKey
        :local ki [$cfmOnbKey]
        :if ($ki ~ "^err: ") do={
          :global cfmAsc; :log warning ({%ONB134 e=[$cfmAsc [:pick $ki 5 [:len $ki]]]%})
          :set ki ""
        }
        :set ($s->"kip") $ki
      }
      :if ([:len [:tostr ($s->"kip")]] > 0) do={ :set ($pks->[:len $pks]) "key" }
      :foreach n,d in=$inv do={
        :local ser [:tostr ($d->"serial")]
        :if ([:len $ser] > 0) do={
          :if (($s->"name") = $n or ([:len [:tostr ($s->"name")]] = 0 and [:len [$cfmVaultGet ("mac." . $ser)]] = 0)) do={ :set ($pks->[:len $pks]) ("init." . $ser) }
        }
      }
      :set ($pks->[:len $pks]) "-"
      :local done false
      :foreach a in=$cands do={
        :foreach k in=$pks do={
          :local kp ""
          :local ki ""
          :if ($k = "key") do={ :set ki [:tostr ($s->"kip")] }
          :if ($k != "-" and $k != "key") do={ :set kp [$cfmVaultGet $k] }
          :if (!$done and ($k = "-" or $k = "key" or [:len $kp] > 0)) do={
            :if ([$cfmOnbSftp a=$a p=$kp k=$ki r="cfm-probe.auto.rsc" l=($b . "/onb/probe.rsc") up="yes"]) do={
              :set done true
              :set pw $kp
              :set kk $ki
              :set ($s->"addr") $a
              :set ($s->"pwk") $k
              :set st "probe"
              :set ($s->"msg") ({%ONB074 a=$a%})
              :if ($k = "key") do={
                :set ($s->"msg") ({%ONB135 a=$a%})
                :log info ({%ONB136 a=$a name=[:tostr ($s->"name")]%})
              }
            }
          }
        }
      }
      :if ($done) do={ :delay 20s }
    }
  }

  # probe: Ergebnis (cfm-probe.txt) holen und zerlegen
  :if ($st = "probe") do={
    :if ([$cfmOnbSftp a=($s->"addr") p=$pw k=$kk r="cfm-probe.txt" l=($b . "/onb/probe.txt")]) do={
      :local t ([$cfmRead ($b . "/onb/probe.txt")] . "\n")
      :while ([:len $t] > 0) do={
        :local n [:find $t "\n"]
        :local ln [:pick $t 0 $n]
        :set t [:pick $t ($n + 1) [:len $t]]
        :local e [:find $ln "="]
        :if ([:typeof $e] != "nil") do={ :set ($s->("p-" . [:pick $ln 0 $e])) [:pick $ln ($e + 1) [:len $ln]] }
      }
      :set st "eval"
    } else={ :set ($s->"msg") {%ONB075%} }
  }

  # eval: Seriennummer gegen die Registrierung, Update-Entscheidung
  :if ($st = "eval") do={
    :local ser [:tostr ($s->"p-serial")]
    :local nm ""
    :foreach n,d in=$inv do={ :if ([:tostr ($d->"serial")] = $ser) do={ :set nm $n } }
    :if ([:len [:tostr ($s->"name")]] > 0 and $nm != ($s->"name")) do={
      :set fail ({%ONB076 ser=$ser name=($s->"name")%})
    } else={
      :if ([:len $nm] = 0) do={
        :local pf ($b . "/meta/pending.dat")
        :local pd [$cfmJson $pf]
        :set ($pd->$ser) ({"model"=($s->"p-model");"ver"=($s->"p-ver");"addr"=($s->"addr");"t"=$now})
        $cfmWrite $pf [:serialize to=json $pd]
        :set ($s->"msg") ({%ONB077 ser=$ser%})
        :set st "pending"
      } else={
        :set ($s->"dev") $nm
        # device-mode (TODO 101): sperrt der Modus fetch/scheduler, scheiterte erst der Enroll. Warten, bis der Admin am
        # Gerät freigibt (Taster oder Strom aus), alle 2 min erneut proben; Meldung und neues Zeitfenster einmal
        :local dmx [:tostr ($s->"p-devmiss")]
        :if ([:len $dmx] > 0) do={
          :set st "devmode"
          :set ($s->"tdm") $now
          :set ($s->"msg") ({%ONB078 devmode=($s->"p-devmode") dmx=$dmx%})
          :if ([:tostr ($s->"dmn")] != "1") do={
            :set ($s->"dmn") "1"
            :set ($s->"t0") $now
            :global cfmAsc; :log warning ({%ONB079 nm=$nm msg=[$cfmAsc ($s->"msg")]%})
            :global cfmNotify; $cfmNotify ev="onboard" host=$nm st="once" msg=({%ONB080 msg=($s->"msg")%})
          }
        } else={
          :if ([:tostr ($s->"dmn")] = "1") do={ :set ($s->"dmn") "2"; :log info ({%ONB081 nm=$nm devmode=($s->"p-devmode")%}) }
          :local up [:tostr ($s->"p-update")]
          :if ($up ~ "^[0-9]") do={
            :set ($s->"upd") ([:tonum ($s->"upd")] + 1)
            :if (($s->"upd") > 2) do={ :set fail {%ONB082%} } else={
              :set st "update"
              :set ($s->"tu") $now
              :set ($s->"msg") ({%ONB083 up=$up%})
            }
          } else={
            # Update-Prüfung gescheitert (kein Internet, Zertifikat, DNS): weiter mit der installierten Version, aber sichtbar
            # (Hardware 2026-12-07: bisher still - der hEX blieb auf 7.23.1 und scheiterte erst im Apply)
            :if ($up ~ "^error") do={ :log warning ({%ONB100 nm=$nm ver=($s->"p-ver") up=[:pick $up 6 [:len $up]]%}) }
            :if (![$cfmVerGe ($s->"p-ver") ($cfmG->"rosMin")]) do={
              :set fail ({%ONB084 ver=($s->"p-ver") rosMin=($cfmG->"rosMin") up=$up%})
            } else={ :set st "push" }
          }
        }
      }
    }
  }

  # pending: weiter, sobald die Seriennummer registriert ist
  :if ($st = "pending") do={
    :foreach n,d in=$inv do={ :if ([:tostr ($d->"serial")] = [:tostr ($s->"p-serial")]) do={ :set st "eval" } }
  }

  # push: gerätespezifischen Bootstrap + Reset hochladen, dann auf die MGMT-IP warten und enrollen
  :if ($st = "push") do={
    :local nm ($s->"dev")
    :local fip [:tostr ($inv->$nm->"ip")]
    :if ([:len [:tostr ($s->"tp")]] = 0) do={
      :local bf [$cfmBootstrap name=$nm]
      :local rp "cfm-bootstrap.rsc"
      :if (($s->"p-flash") = "yes") do={ :set rp "flash/cfm-bootstrap.rsc" }
      $cfmWrite ($b . "/onb/go.rsc") [$cfmSub [$cfmRead ($b . "/archive/v" . $rv . "/lib/onboard-go.rsc")] "@PATH@" $rp]
      :local u1 [$cfmOnbSftp a=($s->"addr") p=$pw k=$kk r=$rp l=$bf up="yes"]
      :local u2 false
      :if ($u1) do={ :set u2 [$cfmOnbSftp a=($s->"addr") p=$pw k=$kk r="cfm-go.auto.rsc" l=($b . "/onb/go.rsc") up="yes"] }
      :if ($u2) do={
        :set ($s->"tp") $now
        :set ($s->"msg") ({%ONB085 nm=$nm%})
      } else={ :set fail {%ONB086%} }
    } else={
      # sshHostKeys=pin (DS1.5.1): das Gerät meldet sich mit seinem Werks-Host-Key unter der MGMT-Adresse
      :global cfmKhTrust; $cfmKhTrust ip=$fip on=yes
      :local r [$cfmExec ip=$fip cmd=":put ok"]
      :if (($r->"output") ~ "ok") do={
        # Status eines früheren Geräts gleichen Namens in RAM und Ablage vergessen
        :global cfmRamB
        :foreach x in={[$cfmRamB];$b} do={ :onerror e in={ /file/remove [find where name=($x . "/state/" . [$cfmLower $nm] . "/status.dat")] } do={} }
        :local ee ""
        :onerror e in={ $cfmEnroll name=$nm ip=$fip expect=[:tostr ($s->"p-serial")] } do={ :set ee $e }
        :if ([:len $ee] > 0) do={ :set fail ({%ONB087 ee=$ee%}) } else={
          :set st "enroll"
          :set ($s->"te") $now
          :set ($s->"msg") {%ONB088%}
        }
      } else={
        :if (($now - [:tonum ($s->"tp")]) > 600) do={ :set fail ({%ONB089 nm=$nm fip=$fip%}) }
      }
    }
  }

  # enroll: erster Apply bestätigt -> Port zurück aufs Profil, fertig
  :if ($st = "enroll") do={
    :local nm ($s->"dev")
    # selbst abholen: Der allgemeine Tick käme erst nach bis zu mgrTick (Standard 10 min)
    :global cfmCollect; $cfmCollect host=$nm
    :local sd [$cfmSt $nm]
    :local want ([$cfmRings]->("r" . [:tostr ($inv->$nm->"ring")]))
    :if (($sd->"res") = "ok" and [:tostr ($sd->"v")] = [:tostr $want]) do={
      :set cfmOnbBusy
      $cfmOnboardEnd msg=({%ONB099 nm=$nm%})
      $cfmHook ev="onboard" host=$nm
      :global cfmOnbQDone; $cfmOnbQDone nm=[:tostr ($s->"name")] res="ok"
      :return "done"
    }
    :if ([:tostr ($sd->"res")] ~ "^failed") do={ :set fail ({%ONB090 nm=$nm res=($sd->"res")%}) }
    :if (($now - [:tonum ($s->"te")]) > 900) do={ :set fail ({%ONB091 nm=$nm%}) }
  }

  :set cfmOnbBusy
  :if ([:len $fail] > 0) do={
    :global cfmAsc; :log warning ({%ONB092 fail=[$cfmAsc $fail]%})
    $cfmOnboardEnd msg=({%ONB098 fail=$fail%})
    :global cfmNotify; $cfmNotify ev="onboard" host=[:tostr ($s->"name")] st="once" msg=({%ONB092 fail=$fail%})
    :global cfmOnbQDone; $cfmOnbQDone nm=[:tostr ($s->"name")] msg=$fail
    :return "fail"
  }
  # Inzwischen von Hand beendet ($cfmOnboardAbort) oder neu gestartet: nicht wiederbeleben
  :if ([:tostr ([$cfmJson $f]->"t0")] != $t00) do={ :return "" }
  :set ($s->"state") $st
  $cfmWrite $f [:serialize to=json $s]
  :return $st
}

# ---------- Onboarding-Warteschlange (TODO 114, DO2.4) ----------
# Der Manager nimmt registrierte Geräte nacheinander auf: Er startet die nächste Sitzung ($cfmOnboard) erst, wenn die
# vorige mit dem ersten Apply „ok“ gemeldet hat (Ende im Tick, $cfmOnbQDone). Scheitert ein Gerät (Fehler, Timeout,
# $cfmOnboardAbort), hält die Warteschlange an: Folgegeräte hängen oft an ihm. start versucht es erneut, skip lässt
# das Gerät aus. Reihenfolge und Ports kommen aus dem Onboarding-Plan des Wizards (ONBOARDING.md, DO2.3).
# meta/onbqueue.dat: {"st"="run"|"stop"|"halt";"err"=<Text>;"q"={"<name> <sw|-> <port|-> <0|1>";…}}
# Einträge als Text mit Leerzeichen: :deserialize deutet ihn nicht um (ROUTEROS-QUIRKS).

# Eintrag zerlegen: $1 -> {"name";"sw";"port";"man"} (passt zu $cfmOnbWhere)
:global cfmOnbQSplit do={
  :local r ({})
  :local t ([:tostr $1] . " ")
  :while ([:len $t] > 0) do={
    :local p [:find $t " "]
    :local x [:pick $t 0 $p]
    :if ($x = "-") do={ :set x "" }
    :set ($r->[:len $r]) $x
    :set t [:pick $t ($p + 1) [:len $t]]
  }
  :return ({"name"=[:tostr ($r->0)];"sw"=[:tostr ($r->1)];"port"=[:tostr ($r->2)];"man"=[:tostr ($r->3)]})
}

# Warteschlange anhalten: Grund ins Log und an notify
:global cfmOnbQHalt do={
  :global cfmJson; :global cfmWrite; :global cfmMB; :global cfmAsc; :global cfmNotify
  :local f ([$cfmMB] . "/meta/onbqueue.dat")
  :local q [$cfmJson $f]
  :set ($q->"st") "halt"
  :set ($q->"err") [:tostr $msg]
  $cfmWrite $f [:serialize to=json $q]
  :log warning ({%ONB118 name=$nm err=[$cfmAsc $msg]%})
  $cfmNotify ev="onboard" host=$nm st="once" msg=({%ONB118 name=$nm err=$msg%})
}

# Nächstes Gerät starten (Kopf der Liste), nur wenn die Warteschlange läuft und keine Sitzung aktiv ist
:global cfmOnbQNext do={
  :global cfmJson; :global cfmWrite; :global cfmMB; :global cfmOnboard; :global cfmOnbQSplit; :global cfmOnbQHalt
  :global cfmOnbWhere
  :local f ([$cfmMB] . "/meta/onbqueue.dat")
  :local q [$cfmJson $f]
  :if ([:tostr ($q->"st")] != "run") do={ :return "" }
  :if ([:len [:tostr ([$cfmJson ([$cfmMB] . "/meta/onboard.dat")]->"state")]] > 0) do={ :return "" }
  :if ([:len ($q->"q")] = 0) do={
    $cfmWrite $f "{}"
    :log info {%ONB117%}
    :return ""
  }
  :local e [$cfmOnbQSplit (($q->"q")->0)]
  :local ee ""
  :onerror x in={
    :if (($e->"man") = "1") do={
      $cfmOnboard manual="yes" name=($e->"name") sw=($e->"sw") port=($e->"port")
    } else={
      $cfmOnboard name=($e->"name") sw=($e->"sw") port=($e->"port")
    }
  } do={ :set ee $x }
  :if ([:len $ee] > 0) do={ $cfmOnbQHalt nm=($e->"name") msg=$ee; :return "" }
  :log info ({%ONB119 name=($e->"name") w=[$cfmOnbWhere $e]%})
  :return ($e->"name")
}

# Ende einer Sitzung (aus dem Tick bzw. $cfmOnboardAbort): nm = Gerät der Sitzung, res="ok" bei Erfolg, sonst msg.
# War es der Kopf der Liste: bei Erfolg raus und weiter, sonst anhalten. Eine fremde Sitzung (von Hand gestartet)
# hält nichts an, danach geht es mit dem Kopf weiter.
:global cfmOnbQDone do={
  :global cfmJson; :global cfmWrite; :global cfmMB; :global cfmOnbQNext; :global cfmOnbQSplit; :global cfmOnbQHalt
  :local f ([$cfmMB] . "/meta/onbqueue.dat")
  :local q [$cfmJson $f]
  :if ([:tostr ($q->"st")] != "run" or [:len ($q->"q")] = 0) do={ :return "" }
  :if (([$cfmOnbQSplit (($q->"q")->0)]->"name") = [:tostr $nm]) do={
    :if ([:tostr $res] != "ok") do={ $cfmOnbQHalt nm=$nm msg=$msg; :return "" }
    :local nq ({})
    :foreach i,x in=($q->"q") do={ :if ($i > 0) do={ :set ($nq->[:len $nq]) $x } }
    :set ($q->"q") $nq
    $cfmWrite $f [:serialize to=json $q]
  }
  $cfmOnbQNext
}

# CSV als Quelle (Nutzer 2026-12-09): $cfmOnboardQueue add file=<datei>. Kopfzeile mit Spaltennamen (name, sw, port,
# manual, serial, ip, role, ring, pw; Reihenfolge frei), Trenner ; oder ,; Zeilen mit # bleiben aus. Erst alle Zeilen
# prüfen, dann registrieren (mit serial) und eintragen - bei einem Fehler bleibt alles, wie es war. Mit Passwörtern
# wird die Datei danach gelöscht. $1 Dateiname (wie in /file oder unter der Manager-Ablage)
:global cfmOnbQCsv do={
  :global cfmRead; :global cfmFileEx; :global cfmMB; :global cfmOnboardQueue; :global cfmRegister; :global cfmInvLoad
  :global cfmHostName; :global cfmVaultGet; :global cfmJson; :global cfmOnbQSplit; :global cfmLower
  :local fn [:tostr $1]
  :if (![$cfmFileEx $fn]) do={ :set fn ([$cfmMB] . "/" . $fn) }
  :if (![$cfmFileEx $fn]) do={ :error ({%ONB123 f=$1%}) }
  # Feld ohne Leerzeichen und Anführungszeichen am Rand
  :local trim do={
    :local x [:tostr $1]
    :while ([:len $x] > 0 and ([:pick $x 0] = " " or [:pick $x 0] = "\"")) do={ :set x [:pick $x 1 [:len $x]] }
    :while ([:len $x] > 0 and ([:pick $x ([:len $x] - 1)] = " " or [:pick $x ([:len $x] - 1)] = "\"")) do={ :set x [:pick $x 0 ([:len $x] - 1)] }
    :return $x
  }
  :local rows ({})
  :local t ([$cfmRead $fn] . "\n")
  :while ([:len $t] > 0) do={
    :local n [:find $t "\n"]
    :local ln [:pick $t 0 $n]
    :set t [:pick $t ($n + 1) [:len $t]]
    :if ([:len $ln] > 0 and [:pick $ln ([:len $ln] - 1)] = "\r") do={ :set ln [:pick $ln 0 ([:len $ln] - 1)] }
    :if ([:len [$trim $ln]] > 0 and [:pick [$trim $ln] 0] != "#") do={ :set ($rows->[:len $rows]) $ln }
  }
  :if ([:len $rows] < 2) do={ :error ({%ONB124 f=$fn%}) }
  :local sep ","
  :if ([:typeof [:find ($rows->0) ";"]] = "num") do={ :set sep ";" }
  # Zeilen in Felder, Spalten über die Kopfzeile
  :local tab ({})
  :foreach r in=$rows do={
    :local f ({})
    :local x ($r . $sep)
    :while ([:len $x] > 0) do={
      :local p [:find $x $sep]
      :set ($f->[:len $f]) [$trim [:pick $x 0 $p]]
      :set x [:pick $x ($p + 1) [:len $x]]
    }
    :set ($tab->[:len $tab]) $f
  }
  :local col ({})
  :foreach i,c in=($tab->0) do={ :set ($col->[$cfmLower $c]) $i }
  :if ([:typeof ($col->"name")] != "num" or (([:typeof ($col->"sw")] != "num" or [:typeof ($col->"port")] != "num") and [:typeof ($col->"manual")] != "num")) do={ :error {%ONB126%} }
  :local inv [$cfmInvLoad]
  :local q [$cfmJson ([$cfmMB] . "/meta/onbqueue.dat")]
  :local seen ({})
  :foreach x in=($q->"q") do={ :set ($seen->([$cfmOnbQSplit $x]->"name")) 1 }
  :local dv ({})
  :local haspw false
  # 1. prüfen
  :foreach i,f in=$tab do={
    :if ($i > 0) do={
      :local d ({})
      :foreach k in=({"name";"sw";"port";"manual";"serial";"ip";"role";"ring";"pw"}) do={
        :local v ""
        :if ([:typeof ($col->$k)] = "num") do={ :set v [:tostr ($f->($col->$k))] }
        :set ($d->$k) $v
      }
      :local e ""
      :local nm [$cfmHostName ($d->"name") $inv]
      :set ($d->"name") $nm
      :local ser ($d->"serial")
      :if ([:len $ser] = 0) do={ :set ser [:tostr ($inv->$nm->"serial")] }
      :if ([:len ($d->"ip")] = 0) do={ :set ($d->"ip") [:tostr ($inv->$nm->"ip")] }
      :if ([:len ($d->"pw")] > 0) do={ :set haspw true }
      :if ([:len $nm] = 0) do={ :set e {%ONB127%} }
      :if ([:len $e] = 0 and [:len $ser] = 0) do={ :set e ({%ONB102 name=$nm%}) }
      :if ([:len $e] = 0 and [:len ($d->"ip")] = 0) do={ :set e ({%ONB102 name=$nm%}) }
      :if ([:len $e] = 0 and [:len [$cfmVaultGet ("mac." . $ser)]] > 0) do={ :set e ({%ONB103 name=$nm%}) }
      :if ([:len $e] = 0 and ($d->"manual") != "yes" and ([:len ($d->"sw")] = 0 or [:len ($d->"port")] = 0)) do={ :set e {%ONB112%} }
      :if ([:len $e] = 0 and (($nm . ($d->"sw") . ($d->"port")) ~ " ")) do={ :set e {%ONB121%} }
      :if ([:len $e] = 0 and [:typeof ($seen->$nm)] = "num") do={ :set e ({%ONB104 name=$nm%}) }
      :if ([:len $e] > 0) do={ :error ({%ONB125 f=$1 i=($i + 1) e=$e%}) }
      :set ($seen->$nm) 1
      :set ($dv->[:len $dv]) $d
    }
  }
  # 2. registrieren (wo eine Seriennummer steht) und eintragen
  :foreach d in=$dv do={
    :if ([:len ($d->"serial")] > 0) do={
      $cfmRegister name=($d->"name") serial=($d->"serial") ip=($d->"ip") role=($d->"role") ring=($d->"ring") pw=($d->"pw")
    }
    $cfmOnboardQueue add name=($d->"name") sw=($d->"sw") port=($d->"port") manual=($d->"manual")
  }
  :if ($haspw) do={ /file/remove $fn; :put ({%ONB128 f=$fn%}) }
  :put ({%ONB129 n=[:len $dv] f=$fn%})
}

# $cfmOnboardQueue [add name= sw= port= | add name= manual=yes [sw= port=] | add file=<csv> | start | stop | skip | clear]
# ohne Argument: Liste und Zustand
:global cfmOnboardQueue do={
  :global cfmJson; :global cfmWrite; :global cfmMB; :global cfmOnbQNext; :global cfmOnbQSplit; :global cfmOnbWhere
  :global cfmHostName; :global cfmInvLoad; :global cfmVaultGet
  :local f ([$cfmMB] . "/meta/onbqueue.dat")
  :local q [$cfmJson $f]
  :local l ($q->"q")
  :if ([:typeof $l] != "array") do={ :set l ({}) }
  :local cmd [:tostr $1]
  :local ses [$cfmJson ([$cfmMB] . "/meta/onboard.dat")]
  :local cur ""
  :if ([:len [:tostr ($ses->"state")]] > 0) do={ :set cur [:tostr ($ses->"name")]; :if ([:len $cur] = 0) do={ :set cur "?" } }
  :local hd ""
  :if ([:len $l] > 0) do={ :set hd ([$cfmOnbQSplit ($l->0)]->"name") }
  :if ($cmd = "add" and [:len $file] > 0) do={ :global cfmOnbQCsv; $cfmOnbQCsv $file; :return "" }
  :if ($cmd = "add") do={
    :local nm [$cfmHostName $name]
    :local d ([$cfmInvLoad]->$nm)
    :if ([:typeof $d] != "array" or [:len [:tostr ($d->"serial")]] = 0) do={ :error ({%ONB102 name=$name%}) }
    :if ([:len [$cfmVaultGet ("mac." . ($d->"serial"))]] > 0) do={ :error ({%ONB103 name=$nm%}) }
    :local man "0"
    :local s2 [$cfmHostName $sw]
    :if ($manual = "yes") do={ :set man "1" } else={
      :if ([:len $s2] = 0 or [:len $port] = 0) do={ :error {%ONB112%} }
    }
    :if (($nm . $s2 . [:tostr $port]) ~ " ") do={ :error {%ONB121%} }
    :foreach x in=$l do={ :if (([$cfmOnbQSplit $x]->"name") = $nm) do={ :error ({%ONB104 name=$nm%}) } }
    :local sv $s2
    :local pv [:tostr $port]
    :if ([:len $sv] = 0) do={ :set sv "-" }
    :if ([:len $pv] = 0) do={ :set pv "-" }
    :local e ($nm . " " . $sv . " " . $pv . " " . $man)
    :set ($l->[:len $l]) $e
    :set ($q->"q") $l
    :if ([:len [:tostr ($q->"st")]] = 0) do={ :set ($q->"st") "stop" }
    $cfmWrite $f [:serialize to=json $q]
    :put ({%ONB105 n=[:len $l] name=$nm w=[$cfmOnbWhere [$cfmOnbQSplit $e]]%})
    :return ""
  }
  :if ($cmd = "start") do={
    :if ([:len $l] = 0) do={ :error {%ONB106%} }
    :set ($q->"st") "run"
    :set ($q->"err")
    $cfmWrite $f [:serialize to=json $q]
    :if ([:len $cur] > 0) do={ :put ({%ONB107 ses=$cur%}); :return "" }
    :local r [$cfmOnbQNext]
    :if ([:len $r] = 0) do={ :put ({%ONB116 err=[:tostr ([$cfmJson $f]->"err")]%}) }
    :return ""
  }
  :if ($cmd = "stop") do={
    :if ([:len $l] > 0) do={ :set ($q->"st") "stop"; $cfmWrite $f [:serialize to=json $q] }
    :put {%ONB108%}
    :return ""
  }
  :if ($cmd = "skip") do={
    :if ([:len $l] = 0) do={ :error {%ONB106%} }
    :if ($cur = $hd) do={ :error ({%ONB109 name=$hd%}) }
    :local nq ({})
    :foreach i,x in=$l do={ :if ($i > 0) do={ :set ($nq->[:len $nq]) $x } }
    :set ($q->"q") $nq
    $cfmWrite $f [:serialize to=json $q]
    :put ({%ONB110 name=$hd%})
    :return ""
  }
  :if ($cmd = "clear") do={ $cfmWrite $f "{}"; :put {%ONB111%}; :return "" }
  :if ([:len $cmd] > 0) do={ :error {%ONB112%} }
  :if ([:len $l] = 0) do={ :put {%ONB106%}; :return "" }
  :local st [:tostr ($q->"st")]
  :local sx {%ONB115%}
  :if ($st = "run") do={ :set sx {%ONB114%} }
  :if ($st = "halt") do={ :set sx ({%ONB116 err=[:tostr ($q->"err")]%}) }
  :put ({%ONB113 st=$sx%})
  :foreach i,x in=$l do={
    :local e [$cfmOnbQSplit $x]
    :local a ""
    :if (($e->"name") = $cur) do={ :set a {%ONB120%} }
    :put ("  " . ($i + 1) . ". " . ($e->"name") . "  " . [$cfmOnbWhere $e] . $a)
  }
  :return [:len $l]
}
