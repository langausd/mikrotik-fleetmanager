# ============================================================
#de cfm – Bootstrap des PRIMARY-Managers (einmalig)
#de Voraussetzung: tools/upload-seed.sh hat cfm/work + cfm/meta hochgeladen, diese Datei liegt als
#de                bootstrap-manager.rsc im Wurzelverzeichnis des Geräts.
#de Ausführen:  /import bootstrap-manager.rsc   (als Admin)
#de   clean="yes": Das Gerät setzt sich zuerst auf eine leere Config zurück (entfernt Werks- oder
#de   CAPs-Config) und führt den Bootstrap nach dem Neustart selbst aus. User, Passwörter und
#de   SSH-Schlüssel bleiben (keep-users). Die SSH-Sitzung bricht dabei ab; Fortschritt danach im
#de   Log: /log print where message~"cfm: "
#de Danach:     Secrets setzen ($cfmSecret ...), weitere Geräte bootstrappen/enrollen.
#en cfm – bootstrap of the PRIMARY manager (once)
#en Requirement: tools/upload-seed.sh has uploaded cfm/work + cfm/meta, this file is in the root
#en              directory of the device as bootstrap-manager.rsc.
#en Run:        /import bootstrap-manager.rsc   (as admin)
#en   clean="yes": the device first resets itself to an empty config (removes the factory or CAPs
#en   config) and runs the bootstrap itself after the reboot. Users, passwords and SSH keys stay
#en   (keep-users). The SSH session breaks off meanwhile; progress afterwards in the log:
#en   /log print where message~"cfm: "
#en Afterwards: set secrets ($cfmSecret ...), bootstrap/enroll further devices.
# ============================================================
#de ---- anpassen ----
#en ---- adjust ----
:local myname "cm1"              ;#de Name dieses Managers im Inventar ;#en name of this manager in the inventory
:local ip "192.168.10.2/24"      ;#de MGMT-IP = managers[0] aus global.rsc ;#en management IP = managers[0] from global.rsc
:local uplink "ether1"           ;#de Port, über den das MGMT-VLAN (tagged) kommt ;#en port on which the management VLAN arrives (tagged)
:local mv 10                     ;#de MGMT-VLAN ;#en management VLAN
:local gw "192.168.10.1"         ;#de Gateway im MGMT-VLAN (= ip bei router,manager: dann keine Route) ;#en gateway in the management VLAN (= ip with router,manager: no route then)
:local admin "admin"             ;#de dein Admin-User (bekommt den Manager-Key für ssh-exec) ;#en your admin user (gets the manager key for ssh-exec)
:local role "manager"            ;#de ggf. "switch,manager" oder "router,manager", als CAPsMAN dazu capsman ;#en if needed "switch,manager" or "router,manager", as the CAPsMAN also capsman
:local clean "yes"               ;#de "yes" = vorher auf leere Config zurücksetzen (empfohlen), ;#en "yes" = reset to an empty config first (recommended),
                                 ;#de "no" = auf der vorhandenen Config aufbauen (Reste: $cfmAudit) ;#en "no" = build on the existing config (remains: $cfmAudit)
:local apply "yes"               ;#de "no" = ohne ersten Apply (laufendes Gerät übernehmen, 7.3): danach ;#en "no" = without a first apply (take over a running device, 7.3): then
                                 ;# $cfmPlan host=<myname>, $cfmPush host=<myname> force=yes
:local post ""                   ;#de optional: Befehle direkt nach dem Reset (zusätzlicher Zugang) ;#en optional: commands right after the reset (additional access)
# -------------------
:local b "cfm"
# RouterOS reports flash/ as "directory" or "disk" depending on the version (hEX 7.25.2): both are the flash, like $cfmMB
:onerror e in={ :if ([/file/get "flash" type] ~ "^(directory|disk)\$") do={ :set b "flash/cfm" } } do={}
:if ([:len [/file/find where name=($b . "/work/lib/mgr-core.rsc")]] = 0) do={ :error ({%BST030 b=$b%}) }
# Check myname against the inventory supplied: a typo - even only in upper/lower case - creates a second entry
# with the self-enroll, and the host file hosts/<myname>.rsc does not apply (a missing host file is only a warning,
# the apply runs through).
:local invf ($b . "/meta/inventory.rsc")
:if ([:len [/file/find where name=$invf]] > 0) do={
  :global cfmInv
  :set cfmInv ({})
  :onerror e in={ /import file-name=$invf verbose=no } do={ :error ({%BST002 e=$e%}) }
  :if ([:typeof ($cfmInv->$myname)] != "array") do={
    :local known ""
    :foreach n,d in=$cfmInv do={ :set known ($known . " " . $n) }
    :error ({%BST003 myname=$myname invf=$invf known=$known%})
  }
}
# File names in lower case (TODO 103): hosts/<name>.rsc and meta/keys/<name>.pem like $cfmLower (lib/mgr-core.rsc)
:local myfile ""
:local lo "abcdefghijklmnopqrstuvwxyz"; :local up "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
:for i from=0 to=([:len $myname] - 1) do={ :local c [:pick $myname $i]; :local p [:find $up $c]; :if ([:typeof $p] = "num") do={ :set c [:pick $lo $p] }; :set myfile ($myfile . $c) }
:if ([:len [/file/find where name=($b . "/work/hosts/" . $myfile . ".rsc")]] = 0) do={
  :put ({%BST031 b=$b f=$myfile%})
}

# Procedure with clean="yes" in stages, recognized by marker files below cfm/:
#   1 (you, with /import): checks, reset with run-after-reset=this file.
#   2 (after the reboot, as system user *sys): post, management access, user cfm with a one-time password.
#     *sys has no SSH key, ssh-exec and SFTP for the self-enroll fail; besides, the services only start
#     after the run-after-reset script. Hence the handover to cfm:
#   u (scheduler cfm-bootstrap-2, as *sys, after booting): uploads an .auto.rsc to 127.0.0.1 over SFTP
#     with the one-time password. RouterOS runs it as cfm; it creates the marker for stage 3 and the
#     scheduler cfm-bootstrap-3, which belongs to cfm.
#   3 (scheduler cfm-bootstrap-3, as cfm): the bootstrap below, as with clean="no" ("0").
:local me "bootstrap-manager.rsc"
:local m2 ($b . "/bootstrap-stufe2.txt")
:local mu ($b . "/bootstrap-uebergabe.txt")       ;# contains the one-time password of cfm
:local m3 ($b . "/bootstrap-stufe3.txt")
:local pwc "abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"
:local stage "0"
:if ($clean = "yes") do={ :set stage "1" }
:if ([:len [/file/find where name=$m2]] > 0) do={ :set stage "2" }
:if ([:len [/file/find where name=$mu]] > 0) do={ :set stage "u" }
:if ([:len [/file/find where name=$m3]] > 0) do={ :set stage "3" }

# RouterOS 7.25: the SSH client checks host keys, on by default after a reset and a new installation – otherwise the
# handover to itself over SFTP and later every pull would fail ("host key not trusted"). cfm secures manifests itself
# (DS1.5); 7.24 does not know the property
:if ([:typeof ([/ip/ssh/get]->"known-hosts-validation")] != "nothing") do={ /ip/ssh/set known-hosts-validation=no }

# Make management reachable (as on every device): in stage 2 and in the bootstrap
:local mgmt do={
  :local br "bridge"
  :if ([:len [/interface/bridge/find where name=$br]] = 0) do={
    # running device (clean=no): rename a bridge with another name first (7.3), otherwise a second one would be created
    :foreach x in=[/interface/bridge/find] do={ :local bn [/interface/bridge/get $x name]; :error ({%BST032 br=$bn%}) }
    /interface/bridge/add name=$br protocol-mode=rstp vlan-filtering=no
  }
  :if ([:len [/interface/bridge/port/find where interface=$uplink]] = 0) do={ /interface/bridge/port/add bridge=$br interface=$uplink }
  # Find the management interface by the VLAN ID: cfm renames an existing one (e.g. "MGMT") later itself (DP1.3)
  :local vif ("vlan" . $mv)
  :local vi [/interface/vlan/find where interface=$br and vlan-id=$mv]
  :if ([:len $vi] = 0) do={ /interface/vlan/add name=$vif interface=$br vlan-id=$mv } else={ :set vif [/interface/vlan/get [:pick $vi 0] name] }
  :local hv 0
  :foreach e in=[/interface/bridge/vlan/find where bridge=$br] do={ :foreach v in=[/interface/bridge/vlan/get $e vlan-ids] do={ :if ([:tostr $v] = [:tostr $mv]) do={ :set hv 1 } } }
  :if ($hv = 0) do={ /interface/bridge/vlan/add bridge=$br vlan-ids=$mv tagged=($br . "," . $uplink) }
  :if ([:len [/ip/address/find where interface=$vif]] = 0) do={ /ip/address/add address=$ip interface=$vif }
  # If the manager is the gateway itself (role router,manager), the route would point to itself
  :if ($gw != [:pick $ip 0 [:find $ip "/"]] and [:len [/ip/route/find where dst-address="0.0.0.0/0" and gateway=$gw]] = 0) do={ /ip/route/add dst-address=0.0.0.0/0 gateway=$gw }
}

:if ($stage = "1") do={
  :if ([:len [/system/script/find where name="cfm-mgr"]] > 0) do={ :error {%BST005%} }
  :if ([:len [/file/find where name=$me]] = 0) do={ :error ({%BST006 me=$me%}) }
  :if ([:len [/user/find where name=$admin]] = 0) do={ :error ({%BST007 admin=$admin%}) }
  # Remains of an aborted bootstrap: afterwards the keys of cfm no longer match the host key for sure, stage 2
  # creates the user and the bootstrap the keys anew
  /user/ssh-keys/private/remove [find where user=cfm]
  /user/remove [find where name=cfm]
  /file/add name=$m2 contents="cfm: Bootstrap Stufe 2 nach dem Reset"
  :log warning {%BST008%}
  :put {%BST009%}
  :put ({%BST010 ip=$ip uplink=$uplink%})
  :delay 2s
  # keep-users: users, passwords and SSH keys stay, the access is not lost
  /system/reset-configuration no-defaults=yes skip-backup=yes keep-users=yes run-after-reset=$me
  :error {%BST011%}
}

:if ($stage = "2") do={
  /file/remove [find where name=$m2]
  :log info {%BST012%}
  :delay 10s
  # An error aborts a run-after-reset script (log: "error while running run-after-reset script"), so everything is
  # protected; an error in post only gives a warning
  :if ([:len $post] > 0) do={
    :onerror e in={ :local pf [:parse $post]; $pf; :log info {%BST014%} } do={ :log warning ({%BST013 e=$e%}) }
  }
  :onerror e in={
    $mgmt uplink=$uplink mv=$mv ip=$ip gw=$gw
    :local pw [:rndstr length=40 from=$pwc]
    /user/add name=cfm group=full comment="cfm-sys:user" password=$pw
    /file/add name=$mu contents=$pw
    /system/scheduler/add name=cfm-bootstrap-2 interval=15s on-event=("/import " . $me)
    :log info {%BST015%}
  } do={ :log error ({%BST016 e=$e%}) }
}

:if ($stage = "u") do={
  :local pw [/file/get [find where name=$mu] contents]
  /file/add name="cfm-uebergabe.rsc" contents=("/file/add name=\"" . $m3 . "\" contents=\"cfm: Bootstrap Stufe 3\"\n/system/scheduler/add name=cfm-bootstrap-3 interval=10s on-event=\"/import " . $me . "\"\n")
  :delay 1s
  :onerror e in={
    /tool/fetch upload=yes url="sftp://127.0.0.1/cfm-uebergabe.auto.rsc" src-path="cfm-uebergabe.rsc" user=cfm password=$pw
    :delay 2s
    :if ([:len [/system/scheduler/find where name="cfm-bootstrap-3"]] = 0) do={ :error {%BST018%} }
    /file/remove [find where name=$mu]
    /system/scheduler/remove [find where name="cfm-bootstrap-2"]
    :log info {%BST019%}
  } do={ :log info ({%BST020 e=$e%}) }
  /file/remove [find where name~"^cfm-uebergabe"]
}

:if ($stage = "3") do={
  /file/remove [find where name=$m3]
  /system/scheduler/remove [find where name="cfm-bootstrap-3"]
  /user/set [find where name=cfm] password=[:rndstr length=40 from=$pwc]
  :log info {%BST021%}
}

:if ($stage = "0" or $stage = "3") do={
  :onerror err in={
    # 0) RAM log without system,info like the role base later (DU3.2): release and enroll are about to write dozens
    #    of files, RouterOS logs each of them including the content - otherwise the messages of the bootstrap would
    #    drop out of the buffer (lab 2026-10-20). base sets logMemory from global.rsc with the first apply
    :local tp "info,!system"
    :foreach id in=[/system/logging/find where action="memory"] do={
      :if ([:pick [/system/logging/get $id topics] 0] = "info") do={ /system/logging/set $id topics=$tp }
    }
    # 1) Make management reachable
    $mgmt uplink=$uplink mv=$mv ip=$ip gw=$gw

    # 2) User cfm + manager key (ed25519 host key = identity of the manager)
    :if ([:len [/user/find where name="cfm"]] = 0) do={
      /user/add name=cfm group=full comment="cfm-sys:user" password=[:rndstr length=40 from=$pwc]
    }
    :if ([:len [/user/group/find where name="cfm-dev"]] = 0) do={ /user/group/add name=cfm-dev policy=ssh,ftp,read comment="cfm-sys:grp" }
    # The manager key is the ed25519 host key. After a reset the type is rsa again. If the change depended on the
    # existence of private user keys (which a reset with keep-users keeps), RouterOS would export the rsa key, the
    # expected ed25519 file would be missing and the next access would fail with "no such item" (happened 2026-09-20
    # with clean="no"). So check the type first; a new host key makes old private keys worthless anyway, they are
    # replaced then.
    :local newkey false
    :if ([:tostr [/ip/ssh/get host-key-type]] != "ed25519") do={
      /ip/ssh/set host-key-type=ed25519
      /ip/ssh/regenerate-host-key
      :delay 1s
      :set newkey true
    }
    :if ($newkey or [:len [/user/ssh-keys/private/find where user=cfm]] = 0) do={
      :foreach u in={"cfm";$admin} do={
        /ip/ssh/export-host-key key-file-prefix=cfm-id
        :delay 1s
        /user/ssh-keys/private/remove [find where user=$u]
        /user/ssh-keys/private/import user=$u private-key-file=cfm-id_ed25519.pem
        :delay 500ms
      }
    }
    /ip/ssh/export-host-key key-file-prefix=cfm-id
    :delay 1s
    :if ([:len [/file/find where name="cfm-id_ed25519_pub.pem"]] = 0) do={
      :error {%BST022%}
    }
    :local pub [/file/get cfm-id_ed25519_pub.pem contents]
    /user/ssh-keys/remove [find where user=cfm]
    /user/ssh-keys/import user=cfm public-key-file=cfm-id_ed25519_pub.pem
    /file/remove [find where name~"^cfm-id"]
    :foreach d in={"work";"meta";"meta/keys";"live";"live/m";"archive";"state";"vault"} do={
      :if ([:len [/file/find where name=($b . "/" . $d)]] = 0) do={ /file/add name=($b . "/" . $d) type=directory }
    }
    /file/add name=($b . "/meta/keys/" . $myfile . ".pem") contents=$pub

    # 3) Load the manager functions (a script cfm-mgr-<module> per module lib/mgr-*.rsc, the script cfm-mgr loads
    #    all, from the first release on also differing ones from work/lib/, DM1.4), first release, enroll itself
    :foreach f in=[/file/find where name~("^" . $b . "/work/lib/mgr-.*[.]rsc\$")] do={
      :local fn [/file/get $f name]
      :local s ("cfm-mgr-" . [:pick $fn ([:find $fn "lib/mgr-"] + 8) ([:len $fn] - 4)])
      :if ([:len [/system/script/find where name=$s]] = 0) do={ /system/script/add name=$s comment="cfm-sys:mgr" policy=ftp,reboot,read,write,policy,test,password,sensitive source="" }
      /system/script/set [find where name=$s] source=[/file/get $f contents]
    }
    :if ([:len [/system/script/find where name="cfm-mgr"]] = 0) do={ /system/script/add name=cfm-mgr comment="cfm-sys:mgr" policy=ftp,reboot,read,write,policy,test,password,sensitive source="" }
    /system/script/set [find where name="cfm-mgr"] source=":foreach s in=[/system/script/find where name~\"^cfm-mgr-\"] do={ /system/script/run \$s }"
    /system/script/run cfm-mgr
    :global cfmRelease; :global cfmEnroll
    $cfmRelease msg=" initial"
    :local na ""; :if ($apply = "no") do={ :set na "yes" }
    $cfmEnroll name=$myname ip=[:pick $ip 0 [:find $ip "/"]] role=$role ring=2 noapply=$na
  } do={
    :log error ({%BST023 err=$err%})
    :error ({%BST024 err=$err%})
  }
  :log info {%BST025%}
  :put {%BST026%}
  :put {%BST027%}
  :put {%BST028%}
  :if ($apply = "no") do={ :put ({%BST033 n=$myname%}) }
}
