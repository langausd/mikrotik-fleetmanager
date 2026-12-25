# ============================================================
# Rolle manager – Config-Manager (Primary)
#  * installiert/aktualisiert die Manager-Funktionen (Module lib/mgr-*.rsc, Lader cfm-mgr)
#  * SFTP-Gruppe für Geräte, Verzeichnisstruktur
#  * CAPsMAN nur übergangsweise, solange kein Gerät die Rolle capsman hat (DW1.5)
# Wird von manager-backup.rsc mit cfmIsBackup=true wiederverwendet.
# ============================================================
:global cfmG; :global cfmMf; :global cfmDl
:global cfmEnsure; :global cfmLog; :global cfmDry; :global cfmHas; :global cfmVlanKey
:global cfmIsBackup

:local backup ($cfmIsBackup = true)
:local mv [:tostr ($cfmG->"mgmtVlan")]
:local base ($cfmG->"mgrPath")

# --- Manager-Funktionen: je Modul lib/mgr-*.rsc aus dem Manifest ein Skript cfm-mgr-<modul>,
#     das Skript cfm-mgr lädt alle (danach abweichende aus work/lib/, DM1.4). Fehlen die Module, bricht der Apply ab (-> Rollback),
#     statt einen Manager ohne Funktionen zu hinterlassen ---
:local pol "ftp,reboot,read,write,policy,test,password,sensitive"
# Erst alle Modultexte lesen, dann die Skripte setzen; jede Datei bis zu fünf Versuche (DM1.1.1). Auf einem
# Backup-Manager (hAP be³ Media, Flash, 7.25.1) fand "/file get <Name> contents" im Apply zweimal ein Modul nicht,
# jeweils gleich nach dem Ersetzen eines anderen Skripts - Rollback mit Neustart; von Hand nicht nachgestellt.
# Bleibt eine Datei unlesbar, steht ihr Name mit dem Fehler im Log.
:local msrc ({})
:foreach f in=($cfmMf->"files") do={
  :local p [:tostr ($f->0)]
  :if ($p ~ "^lib/mgr-") do={
    :local fn ($cfmDl . "/" . $p)
    :local c ""; :local ok false; :local le ""; :local n 0
    :while (!$ok and $n < 5) do={
      :if ($n > 0) do={ :delay 1s }
      :set n ($n + 1)
      :onerror e in={ :set c [/file get $fn contents]; :set ok true } do={ :set le $e }
    }
    :if (!$ok) do={
      :log error ({%MGR035 p=$p le=$le%})
      :error ({%MGR036 p=$p le=$le%})
    }
    :if ($n > 1) do={ :log warning ({%MGR037 p=$p n=$n le=$le%}) }
    :set ($msrc->$p) $c
  }
}
:local nmod 0
:foreach p,c in=$msrc do={
  :local mn [:pick $p 8 ([:len $p] - 4)]
  :local s ("cfm-mgr-" . $mn)
  $cfmEnsure m="/system/script" k=("sys:mgr-" . $mn) n=({"name"=$s}) p=({"name"=$s;"source"=$c;"policy"=$pol})
  :set nmod ($nmod + 1)
}
:if ($nmod = 0) do={ :error {%MGR038%} }
# Lader: erst die installierten Module, dann die abweichenden aus work/lib/ ($cfmMgrFromWork, DM1.4; fehlt die
# Funktion, liefert der Aufruf still nichts)
:local ld (":foreach s in=[/system/script/find where name~\"^cfm-mgr-\"] do={ /system/script/run \$s }; :global cfmMgrFromWork; :onerror e in={ \$cfmMgrFromWork } do={ :log warning (\"" . {%MGR058%} . "\" . \$e) }")
$cfmEnsure m="/system/script" k="sys:mgr" n=({"name"="cfm-mgr"}) p=({"name"="cfm-mgr";"source"=$ld;"policy"=$pol})
# Allgemeiner Tick (Status, Ring-Aufstieg, Secret-Sync, Updates, Netzplan, Hook, Vault-Backup):
# Intervall aus global.rsc "mgrTick" (Default 10m, falls nicht gesetzt). Das Onboarding braucht
# einen eigenen, schnellen Tick (siehe unten) - sonst würde eine laufende Sitzung proportional
# langsamer voranschreiten, sobald "mgrTick" größer als 1m ist.
:local mgrTick [:tostr ($cfmG->"mgrTick")]
:if ([:len $mgrTick] = 0) do={ :set mgrTick "10m" }
# Beide Ticks starten zur selben Sekunde (start-time=startup) und dürfen nicht gleichzeitig arbeiten:
# Der allgemeine Tick wartet bis zu 60 s auf einen laufenden Onboarding-Tick (danach läuft er mit
# Warnung trotzdem) und setzt während seiner Arbeit cfmTickBusy. Der Onboarding-Tick wartet bis zu
# 30 s, solange cfmTickBusy gesetzt ist, und lässt danach seine Minute aus. Er wartet nie auf einen
# allgemeinen Tick, der selbst noch wartet (sonst warteten beide aufeinander), und kommt auch bei
# mgrTick=1m (Labor) zum Zug. Jeder überspringt sich außerdem, solange sein Vorlauf läuft (DM2.1).
$cfmEnsure m="/system/scheduler" k="sys:mgr-tick" n=({"name"="cfm-mgr-tick"}) p=({"name"="cfm-mgr-tick";"start-time"="startup";"interval"=$mgrTick;"on-event"=(":if ([:len [/system/script/job/find where script=\"cfm-mgr-tick\"]] < 2) do={ :local w 0; :while ([:len [/system/script/job/find where script=\"cfm-mgr-onb-tick\"]] > 0 and \$w < 30) do={ :delay 2s; :set w (\$w + 1) }; :if (\$w >= 30) do={ :log warning \"" . {%MGR060%} . "\" }; :global cfmTickBusy; :set cfmTickBusy true; :onerror e in={ /system script run cfm-mgr; :global cfmTick; \$cfmTick } do={ :log warning (\"" . {%MGR056%} . "\" . \$e) }; :set cfmTickBusy false } else={ :log warning \"" . {%MGR061%} . "\" }")})
# Nach dem Start die Manager-Funktionen gleich laden: Ein Scheduler mit start-time=startup und Intervall läuft
# zum ersten Mal erst nach Ablauf des Intervalls, nicht beim Booten (Labor 7.25.1, ROUTEROS-QUIRKS) - bis zum
# ersten Tick fehlten sonst alle $cfm*-Befehle (DM2.1.1)
$cfmEnsure m="/system/scheduler" k="sys:mgr-boot" n=({"name"="cfm-mgr-boot"}) p=({"name"="cfm-mgr-boot";"start-time"="startup";"interval"="0s";"on-event"=(":delay 10s; :onerror e in={ /system script run cfm-mgr } do={ :log warning (\"" . {%MGR059%} . "\" . \$e) }")})
# Aufträge in meta/onboard.dat? Über den Namen statt /file/find (TODO 21: eine Suche über alle
# Dateien kostete auf Hardware jede Minute über 100 ms). Ablage wie $cfmMB.
# Falle beim on-event: Der String wird zweimal geparst (beim Erzeugen und bei jedem Lauf). Ein
# wörtliches "$" direkt vor einem schließenden Anführungszeichen (Regex-Endanker) braucht hier
# deshalb \\\$, sonst "syntax error" bei jedem Lauf (Hardware, 2026-09-22).
:local mb "cfm"
:onerror e in={ :if ([/file/get "flash" type] ~ "^(directory|disk)\$") do={ :set mb "flash/cfm" } } do={}
$cfmEnsure m="/system/scheduler" k="sys:mgr-onb-tick" n=({"name"="cfm-mgr-onb-tick"}) p=({"name"="cfm-mgr-onb-tick";"start-time"="startup";"interval"="1m";"on-event"=(":if ([:len [/system/script/job/find where script=\"cfm-mgr-onb-tick\"]] < 2) do={ :local s 0; :onerror e in={ :set s [/file/get \"" . $mb . "/meta/onboard.dat\" size] } do={}; :if (\$s > 2) do={ :global cfmTickBusy; :local w 0; :while (\$cfmTickBusy = true and [:len [/system/script/job/find where script=\"cfm-mgr-tick\"]] > 0 and \$w < 15) do={ :delay 2s; :set w (\$w + 1) }; :if (\$w < 15) do={ /system script run cfm-mgr; :global cfmOnbTickRun; \$cfmOnbTickRun } } } else={ :log warning \"" . {%MGR062%} . "\" }")})

# Skripte mit dont-require-permissions darf jeder User mit Lesezugriff starten, auch der einer anderen Aufgabe (z.B. dns der
# DNS-Selbstbedienung auf einem Router, der zugleich Manager ist). cfm-lease und cfm-netbox-run laufen deshalb nur,
# solange ihr eigener User angemeldet ist (DS3.7); den Aufrufer selbst verrät RouterOS dem Skript nicht
:local onlyU ":if ([:len [/user/active/find where name=\""

# --- Signer der Zertifikate (DS3.6, global.rsc tls): User cfm-cert nur mit ssh,read (liest state/<name>/tls.csr),
#     nur von tls.from, nur per Key (authorized_keys.cfm-cert; ohne Datei kann er sich nicht anmelden), und das Skript
#     cfm-cert-pull, das er starten darf (dont-require-permissions, wie cfm-dnsreq) - es holt die Zertifikate
#     vom Signer ($cfmTlsPull) und stößt die Geräte an. SSH-Freigabe für tls.from setzt base. Ohne tls räumt die GC auf ---
:local tls ($cfmG->"tls")
:if (!$backup and [:typeof $tls] = "array" and [:len [:tostr ($tls->"signer")]] > 0 and [:len ($tls->"from")] > 0) do={
  :local fa ""
  :foreach x in=($tls->"from") do={ :local a [:tostr $x]; :if (!($a ~ "/")) do={ :set a ($a . "/32") }; :if ([:len $fa] > 0) do={ :set fa ($fa . ",") }; :set fa ($fa . $a) }
  $cfmEnsure m="/user/group" k="grp:cert" n=({"name"="cfm-cert"}) p=({"name"="cfm-cert";"policy"="ssh,read"})
  $cfmEnsure m="/user" k="user:cfm-cert" n=({"name"="cfm-cert"}) p=({"name"="cfm-cert";"group"="cfm-cert";"address"=$fa;"disabled"="no"}) a=({"password"=[:rndstr length=40 from="abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"]})
  :local src (":if ([:len [/system/script/job/find where script=\"cfm-cert-pull\"]] > 1) do={ :put \"" . {%MGR066 job="cfm-cert-pull"%} . "\"; :error \"cfm-done\" }; /system script run cfm-mgr; :global cfmTlsPull; :put (\"" . {%TLS031%} . "\" . [\$cfmTlsPull])")
  $cfmEnsure m="/system/script" k="sys:cert-pull" n=({"name"="cfm-cert-pull"}) p=({"name"="cfm-cert-pull";"source"=$src;"policy"=$pol;"dont-require-permissions"="yes"})
  # Key des Signers: dieselbe Logik wie die Admin-Keys (Sollzustand aus der Datei), nur für diesen User
  :local akx false
  :onerror e in={ :set akx ([:len [/file/get ($cfmDl . "/authorized_keys.cfm-cert") name]] > 0) } do={}
  :if ($akx) do={
    :global cfmCtx; :global cfmFeat
    :set cfmCtx ({"users"={"cfm-cert"="cfm-cert"}})
    $cfmFeat "base.sshkeys"
    :set cfmCtx ({})
  } else={ $cfmLog {%MGR039%} }
}

# --- NetBox-Abgleich (DT2.3, global.rsc netbox): User cfm-netbox nur mit ssh,read, nur
#     von netbox.from, nur per Key (authorized_keys.cfm-netbox), und das Skript cfm-netbox-run, das er starten darf
#     (dont-require-permissions) - es wertet die Site-Daten aus und gibt Soll und Ist als Text aus ($cfmNetboxOut, letztes
#     Release; /file/read darf der User selbst nicht). SSH-Freigabe setzt base.
#     Nur auf dem Primary (dort liegt der Status der Geräte). Ohne netbox räumt die GC auf ---
# Adressen ohne Präfix mit /32: RouterOS speichert sie beim User so, sonst meldet jeder Apply eine Änderung
:local nbc ($cfmG->"netbox")
:if (!$backup and [:typeof $nbc] = "array" and [:len ($nbc->"from")] > 0) do={
  :local fa ""
  :foreach x in=($nbc->"from") do={ :local a [:tostr $x]; :if (!($a ~ "/")) do={ :set a ($a . "/32") }; :if ([:len $fa] > 0) do={ :set fa ($fa . ",") }; :set fa ($fa . $a) }
  $cfmEnsure m="/user/group" k="grp:netbox" n=({"name"="cfm-netbox"}) p=({"name"="cfm-netbox";"policy"="ssh,read"})
  $cfmEnsure m="/user" k="user:cfm-netbox" n=({"name"="cfm-netbox"}) p=({"name"="cfm-netbox";"group"="cfm-netbox";"address"=$fa;"disabled"="no"}) a=({"password"=[:rndstr length=40 from="abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"]})
  :local src ($onlyU . "cfm-netbox\"]] = 0) do={ :put \"" . {%MGR071 job="cfm-netbox-run" u="cfm-netbox"%} . "\"; :log warning \"" . {%MGR071 job="cfm-netbox-run" u="cfm-netbox"%} . "\"; :error \"cfm-done\" }; ")
  :set src ($src . ":if ([:len [/system/script/job/find where script=\"cfm-netbox-run\"]] > 1) do={ :put \"" . {%MGR066 job="cfm-netbox-run"%} . "\"; :error \"cfm-done\" }; /system script run cfm-mgr; :global cfmNetboxOut; \$cfmNetboxOut")
  $cfmEnsure m="/system/script" k="sys:netbox-run" n=({"name"="cfm-netbox-run"}) p=({"name"="cfm-netbox-run";"source"=$src;"policy"=$pol;"dont-require-permissions"="yes"})
  :local akx false
  :onerror e in={ :set akx ([:len [/file/get ($cfmDl . "/authorized_keys.cfm-netbox") name]] > 0) } do={}
  :if ($akx) do={
    :global cfmCtx; :global cfmFeat
    :set cfmCtx ({"users"={"cfm-netbox"="cfm-netbox"}})
    $cfmFeat "base.sshkeys"
    :set cfmCtx ({})
  } else={ $cfmLog {%MGR040%} }
}

# --- Leases von außen (DN1.3, global.rsc lease): User cfm-lease nur mit ssh,read (rest=yes: dazu api,rest-api),
#     nur von lease.from, per Key (authorized_keys.cfm-lease) bzw. Passwort aus dem Vault (REST, user.cfm-lease,
#     Secret-Push; TODO 102), und das Skript
#     cfm-lease (dont-require-permissions): liest die Argumente als Text aus $cfmLeaseArg (in derselben Sitzung
#     gesetzt) und ruft $cfmLeaseRun. Nur auf dem Primary. Ohne lease räumt die GC auf ---
:local lsc ($cfmG->"lease")
:if (!$backup and [:typeof $lsc] = "array" and [:len ($lsc->"from")] > 0) do={
  :local fa ""
  :foreach x in=($lsc->"from") do={ :local a [:tostr $x]; :if (!($a ~ "/")) do={ :set a ($a . "/32") }; :if ([:len $fa] > 0) do={ :set fa ($fa . ",") }; :set fa ($fa . $a) }
  :local lpol "ssh,read"
  :if ([:tostr ($lsc->"rest")] = "yes") do={ :set lpol "ssh,read,api,rest-api" }
  $cfmEnsure m="/user/group" k="grp:lease" n=({"name"="cfm-lease"}) p=({"name"="cfm-lease";"policy"=$lpol})
  # REST: Neu angelegt trägt der User ein Zufallspasswort - Secret-Push anfordern (SV 0), der setzt user.cfm-lease
  :if ([:tostr ($lsc->"rest")] = "yes" and [:len [/user/find where name="cfm-lease"]] = 0 and $cfmDry != true) do={
    :onerror e in={ /ppp/secret/set [find where name="cfm:key"] comment="cfm-sys:key sv=0" } do={}
    $cfmLog {%MGR041%}
  }
  $cfmEnsure m="/user" k="user:cfm-lease" n=({"name"="cfm-lease"}) p=({"name"="cfm-lease";"group"="cfm-lease";"address"=$fa;"disabled"="no"}) a=({"password"=[:rndstr length=40 from="abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"]})
  # Erst auf einen laufenden Aufruf prüfen, dann das Argument nehmen: Ein abgewiesener Aufruf verbraucht sonst das
  # Argument eines anderen (die Werkzeuge prüfen zusätzlich, ob die Antwort ihren Namen trägt)
  :local src ($onlyU . "cfm-lease\"]] = 0) do={ :put \"RESULT error: " . {%MGR071 job="cfm-lease" u="cfm-lease"%} . "\"; :log warning \"" . {%MGR071 job="cfm-lease" u="cfm-lease"%} . "\"; :error \"cfm-done\" }; :if ([:len [/system/script/job/find where script=\"cfm-lease\"]] > 1) do={ :put \"RESULT error: cfm-lease busy\"; :error \"cfm-done\" }; :global cfmLeaseArg; :local a [:tostr \$cfmLeaseArg]; :set cfmLeaseArg; /system script run cfm-mgr; :global cfmLeaseRun; \$cfmLeaseRun \$a")
  $cfmEnsure m="/system/script" k="sys:lease" n=({"name"="cfm-lease"}) p=({"name"="cfm-lease";"source"=$src;"policy"=$pol;"dont-require-permissions"="yes"})
  :local akx false
  :onerror e in={ :set akx ([:len [/file/get ($cfmDl . "/authorized_keys.cfm-lease") name]] > 0) } do={}
  :if ($akx) do={
    :global cfmCtx; :global cfmFeat
    :set cfmCtx ({"users"={"cfm-lease"="cfm-lease"}})
    $cfmFeat "base.sshkeys"
    :set cfmCtx ({})
  } else={ :if ([:tostr ($lsc->"rest")] != "yes") do={ $cfmLog {%MGR042%} } }
}

# --- SFTP-Zugang der Geräte (User cfmd-<name> legt $cfmEnroll an) ---
$cfmEnsure m="/user/group" k="grp:dev" n=({"name"="cfm-dev"}) p=({"name"="cfm-dev";"policy"="ssh,ftp,read"})

# --- Onboarding-Schlüssel (O3 Variante A2, DO1.8.1): User cfm-onb, sobald der Vault onboard.key hat. Nur von der
#     eigenen MGMT-IP (der Manager ruft ihn per ssh-exec an sich selbst), nur per Key; den privaten
#     Onboarding-Schlüssel und als erlaubten Key den Host-Schlüssel des Managers setzt $cfmOnbKey je Onboarding-Sitzung
#     (lib/mgr-onboard.rsc). fetch (sftp) braucht read,write,test,ftp. Ohne Schlüssel räumt die GC auf ---
:local onbMe ""
:foreach m in=($cfmG->"managers") do={
  :if ([:len $onbMe] = 0 and [:len [/ip/address/find where address~("^" . [:tostr $m] . "/")]] > 0) do={ :set onbMe [:tostr $m] }
}
:if ([:len $onbMe] > 0 and [:len [/ppp/secret/find where name="cfm:onboard.key"]] > 0) do={
  $cfmEnsure m="/user/group" k="grp:onb" n=({"name"="cfm-onb"}) p=({"name"="cfm-onb";"policy"="ssh,ftp,read,write,test"})
  $cfmEnsure m="/user" k="user:cfm-onb" n=({"name"="cfm-onb"}) p=({"name"="cfm-onb";"group"="cfm-onb";"address"=($onbMe . "/32");"disabled"="no"}) a=({"password"=[:rndstr length=40 from="abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"]})
}

# --- Manager-Schlüssel auch für die Admin-User aus users: $cfm*-Befehle nutzen ssh-exec mit dem
#     Schlüssel des angemeldeten Users – nötig, sobald der Werks-User admin abgeschaltet ist ---
:foreach u,g in=($cfmG->"users") do={
  :if ([:len [/user/find where name=$u]] > 0 and [:len [/user/ssh-keys/private/find where user=$u]] = 0) do={
    :if ($cfmDry = true) do={ $cfmLog ({%MGR043 u=$u%}) } else={
      # lesende User solange aussperren (DS2.6). Beim ersten Apply sind die Manager-Module noch nicht geladen
      :global cfmKeyGuard
      :if ([:typeof $cfmKeyGuard] = "nothing") do={ :local mx [[:parse [/file/get ($cfmDl . "/lib/mgr-enroll.rsc") contents]]] }
      :local kg [$cfmKeyGuard]
      :onerror e in={
        :local x [[:parse ($kg->"on")]]
        :local er ""
        :onerror e2 in={
          /ip/ssh/export-host-key key-file-prefix=cfm-uk
          :delay 1s
          /user/ssh-keys/private/import user=$u private-key-file=cfm-uk_ed25519.pem
        } do={ :set er $e2 }
        :onerror e2 in={ /file/remove [find where name~"^cfm-uk"] } do={}
        :set x [[:parse ($kg->"off")]]
        :if ([:len $er] > 0) do={ :error $er }
        $cfmLog ({%MGR045 u=$u%})
      } do={ $cfmLog ({%MGR044 u=$u e=$e%}) }
    }
  }
}
:if ($cfmDry != true) do={
  :foreach d in={"work";"meta";"live";"live/m";"archive";"state";"vault"} do={
    :local ex false
    :onerror e in={ :if ([:len [/file/get ($base . "/" . $d) name]] > 0) do={ :set ex true } } do={}
    :if (!$ex) do={ :onerror e in={ /file add name=($base . "/" . $d) type=directory } do={} }
  }
}

# --- Onboarding-VLAN (vlans.rsc: onboard="yes"): Adresse = Host-Anteil der MGMT-IP, außer .1 - das ist die
#     Werks-IP neuer Geräte, die $cfmOnboard dort sucht (Manager mit MGMT-IP .1, z.B. router,manager als Gateway):
#     dann .249, und keine eigene, wenn die Rolle router im VLAN schon eine Adresse hat (Labor 2026-12-10)
#     DHCP nur auf dem Primary (für Werksgeräte mit DHCP-Client, z.B. APs im CAPs-Modus)
:global cfmVlans; :global cfmNet
:foreach vid,v in=$cfmVlans do={
  :if ([:tostr ($v->"onboard")] = "yes") do={
    :local nn [$cfmNet $vid]
    :local ifn ("vlan" . $vid)
    :local hp ([:toip ($cfmMf->"ip")] & 0.0.0.255)
    :local oip (($nn->"addr") | $hp)
    :if ($hp = 0.0.0.1) do={ :set oip (($nn->"addr") + 249) }
    :local oad ([:tostr $oip] . "/" . ($nn->"pfx"))
    $cfmEnsure m="/interface/vlan" k=("vlan:" . $vid) n=[$cfmVlanKey $vid] p=({"name"=$ifn;"interface"="bridge";"vlan-id"=[:tonum $vid]}) x=($v->"name")
    # Legt die Rolle router hier dieselbe Adresse an (ip:<VID>: .250+routerId bzw. das Gateway), gehört sie
    # ihr - sonst übernähmen beide Rollen das Objekt bei jedem Apply abwechselnd (Kommentarwechsel)
    :local rad ""
    :if ([$cfmHas "router"] and [:tostr ($v->"l3")] != "no") do={
      :global cfmHost
      :set rad ([:tostr ($nn->"gw")] . "/" . ($nn->"pfx"))
      :if ([:len [:tostr ($cfmHost->"routerId")]] > 0) do={ :set rad ([:tostr (($nn->"addr") + 250 + [:tonum ($cfmHost->"routerId")])] . "/" . ($nn->"pfx")) }
    }
    :if ($hp = 0.0.0.1 and [:len $rad] > 0) do={ :set oad $rad }
    :if ($rad != $oad) do={
      $cfmEnsure m="/ip/address" k=("obip:" . $vid) n=({"interface"=$ifn;"address"=$oad}) p=({"address"=$oad;"interface"=$ifn})
    }
    :local dh [:tostr ($v->"dhcp")]
    :if (!$backup and [:len $dh] > 0 and $dh != "no") do={
      :local s [:find $dh "-"]
      :local ra (($nn->"addr") + [:tonum [:pick $dh 0 $s]])
      :local rb (($nn->"addr") + [:tonum [:pick $dh ($s + 1) [:len $dh]]])
      :local lt [:tostr ($v->"lease")]
      :if ([:len $lt] = 0) do={ :set lt "10m" }
      $cfmEnsure m="/ip/pool" k=("obpool:" . $vid) n=({"name"=("pool" . $vid)}) p=({"name"=("pool" . $vid);"ranges"=([:tostr $ra] . "-" . [:tostr $rb])})
      $cfmEnsure m="/ip/dhcp-server" k=("obdhcp:" . $vid) n=({"name"=("dhcp" . $vid)}) p=({"name"=("dhcp" . $vid);"interface"=$ifn;"address-pool"=("pool" . $vid);"lease-time"=$lt;"disabled"="no"})
      $cfmEnsure m="/ip/dhcp-server/network" k=("obdn:" . $vid) n=({"address"=($nn->"net")}) p=({"address"=($nn->"net");"gateway"=[:tostr ($nn->"gw")];"dns-server"=[:tostr ($nn->"gw")]})
    }
  }
}

# --- Host-Keys der Geräte (DS1.5.1, sshHostKeys=pin): known-hosts "cfm:kh:d" aus dem Inventar, nach dem Apply in
#     eigenem Lauf (braucht die Manager-Funktionen); ohne pin räumt er sie weg. Der Primary sichert dabei fehlende
#     private Host-Keys der Manager im Vault ($cfmHostKeySave) ---
:if ($cfmDry != true and [:typeof ([/ip/ssh/get]->"known-hosts-validation")] != "nothing") do={
  :local hs ""
  :if (!$backup and [:tostr ($cfmG->"sshHostKeys")] = "pin") do={ :set hs ":global cfmInvLoad; :global cfmVaultGet; :global cfmHostKeySave; :foreach n,d in=[\$cfmInvLoad] do={ :if ((\",\" . [:tostr (\$d->\"role\")] . \",\") ~ \",manager\" and [:len [\$cfmVaultGet (\"hostkey.\" . \$n)]] = 0) do={ \$cfmHostKeySave host=\$n } };" }
  :execute (":delay 5s; :onerror e in={ /system script run cfm-mgr; :global cfmKhLocal; \$cfmKhLocal; " . $hs . " } do={ :log warning (\"cfm-kh: \" . \$e) }")
}

# --- CAPsMAN (DW1.5): eigene Rolle capsman. Hat im Inventar noch kein Gerät diese Rolle, bleibt der
#     Primary übergangsweise CAPsMAN (der Manager nennt ihn dann im Manifest-Feld cm). Der Backup
#     rendert keinen CAPsMAN mehr – bei einem Ausfall zieht die Rolle capsman auf ein anderes Gerät ---
:global cfmIsCapsman; :global cfmCapsmanOn
:if (!$backup and [$cfmIsCapsman] and ![$cfmHas "capsman"]) do={
  :if ([:typeof $cfmCapsmanOn] = "nothing") do={ :error {%WIF033%} }
  $cfmCapsmanOn
}
