# ============================================================
# Role manager – config manager (primary)
#  * installs/updates the manager functions (modules lib/mgr-*.rsc, loader cfm-mgr)
#  * SFTP group for devices, directory structure
#  * CAPsMAN only for the time being, while no device has the role capsman (DW1.5)
# Used again by manager-backup.rsc with cfmIsBackup=true.
# ============================================================
:global cfmG; :global cfmMf; :global cfmDl
:global cfmEnsure; :global cfmLog; :global cfmDry; :global cfmHas; :global cfmVlanKey
:global cfmIsBackup

:local backup ($cfmIsBackup = true)
:local mv [:tostr ($cfmG->"mgmtVlan")]
:local base ($cfmG->"mgrPath")

# --- Manager functions: per module lib/mgr-*.rsc from the manifest a script cfm-mgr-<module>, the script cfm-mgr loads
# all of them (then differing ones from work/lib/, DM1.4). If the modules are missing, the apply stops (-> rollback)
# instead of leaving behind a manager without functions ---
:local pol "ftp,reboot,read,write,policy,test,password,sensitive"
# First read all module texts, then set the scripts; up to five attempts per file (DM1.1.1). On a backup manager (hAP
# be³ Media, flash, 7.25.1) "/file get <name> contents" did not find a module twice during the apply, each time right
# after replacing another script - rollback with a reboot; not reproduced by hand. If a file stays unreadable, its name
# is in the log with the error.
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
# Loader: first the installed modules, then the differing ones from work/lib/ ($cfmMgrFromWork, DM1.4; if the function
# is missing, the call silently returns nothing)
:local ld (":foreach s in=[/system/script/find where name~\"^cfm-mgr-\"] do={ /system/script/run \$s }; :global cfmMgrFromWork; :onerror e in={ \$cfmMgrFromWork } do={ :log warning (\"" . {%MGR058%} . "\" . \$e) }")
$cfmEnsure m="/system/script" k="sys:mgr" n=({"name"="cfm-mgr"}) p=({"name"="cfm-mgr";"source"=$ld;"policy"=$pol})
# General tick (status, promotion of rings, secret sync, updates, network map, hook, vault backup): interval from
# global.rsc "mgrTick" (default 10m if not set). The onboarding needs a fast tick of its own (see below) - otherwise a
# running session would progress proportionally slower as soon as "mgrTick" is greater than 1m.
:local mgrTick [:tostr ($cfmG->"mgrTick")]
:if ([:len $mgrTick] = 0) do={ :set mgrTick "10m" }
# Both ticks start in the same second (start-time=startup) and must not work at the same time: the general tick waits up
# to 60 s for a running onboarding tick (then it runs nevertheless, with a warning) and sets cfmTickBusy while it works.
# The onboarding tick waits up to 30 s while cfmTickBusy is set and then skips its minute. It never waits for a general
# tick that is still waiting itself (otherwise both would wait for each other) and also gets its turn with mgrTick=1m
# (lab). Besides, each one skips itself while its previous run is still going (DM2.1).
$cfmEnsure m="/system/scheduler" k="sys:mgr-tick" n=({"name"="cfm-mgr-tick"}) p=({"name"="cfm-mgr-tick";"start-time"="startup";"interval"=$mgrTick;"on-event"=(":if ([:len [/system/script/job/find where script=\"cfm-mgr-tick\"]] < 2) do={ :local w 0; :while ([:len [/system/script/job/find where script=\"cfm-mgr-onb-tick\"]] > 0 and \$w < 30) do={ :delay 2s; :set w (\$w + 1) }; :if (\$w >= 30) do={ :log warning \"" . {%MGR060%} . "\" }; :global cfmTickBusy; :set cfmTickBusy true; :onerror e in={ /system script run cfm-mgr; :global cfmTick; \$cfmTick } do={ :log warning (\"" . {%MGR056%} . "\" . \$e) }; :set cfmTickBusy false } else={ :log warning \"" . {%MGR061%} . "\" }")})
# Load the manager functions right after the start: a scheduler with start-time=startup and an interval runs for the
# first time only after the interval, not at boot (lab 7.25.1, ROUTEROS-QUIRKS) - until the first tick all $cfm*
# commands would be missing (DM2.1.1)
$cfmEnsure m="/system/scheduler" k="sys:mgr-boot" n=({"name"="cfm-mgr-boot"}) p=({"name"="cfm-mgr-boot";"start-time"="startup";"interval"="0s";"on-event"=(":delay 10s; :onerror e in={ /system script run cfm-mgr } do={ :log warning (\"" . {%MGR059%} . "\" . \$e) }")})
# Orders in meta/onboard.dat? By name instead of /file/find (TODO 21: a search over all files cost more than 100 ms
# every minute on hardware). Storage as in $cfmMB. Trap with on-event: the string is parsed twice (when created and with
# every run). A literal "$" directly before a closing quotation mark (regex end anchor) therefore needs \\\$ here,
# otherwise "syntax error" with every run (hardware, 2026-09-22).
:local mb "cfm"
:onerror e in={ :if ([/file/get "flash" type] ~ "^(directory|disk)\$") do={ :set mb "flash/cfm" } } do={}
$cfmEnsure m="/system/scheduler" k="sys:mgr-onb-tick" n=({"name"="cfm-mgr-onb-tick"}) p=({"name"="cfm-mgr-onb-tick";"start-time"="startup";"interval"="1m";"on-event"=(":if ([:len [/system/script/job/find where script=\"cfm-mgr-onb-tick\"]] < 2) do={ :local s 0; :onerror e in={ :set s [/file/get \"" . $mb . "/meta/onboard.dat\" size] } do={}; :if (\$s > 2) do={ :global cfmTickBusy; :local w 0; :while (\$cfmTickBusy = true and [:len [/system/script/job/find where script=\"cfm-mgr-tick\"]] > 0 and \$w < 15) do={ :delay 2s; :set w (\$w + 1) }; :if (\$w < 15) do={ /system script run cfm-mgr; :global cfmOnbTickRun; \$cfmOnbTickRun } } } else={ :log warning \"" . {%MGR062%} . "\" }")})

# Any user with read access may start scripts with dont-require-permissions, even one meant for another task (e.g. dns
# of the DNS self-service on a router that is also the manager). So cfm-lease and cfm-netbox-run only run while their
# own user is logged in (DS3.7); RouterOS does not tell the script who the caller is
:local onlyU ":if ([:len [/user/active/find where name=\""

# --- Signer of the certificates (DS3.6, global.rsc tls): user cfm-cert only with ssh,read (reads state/<name>/tls.csr),
# only from tls.from, only by key (authorized_keys.cfm-cert; without the file it cannot log in), and the script
# cfm-cert-pull that it may start (dont-require-permissions, like cfm-dnsreq) - it fetches the certificates from the
# signer ($cfmTlsPull) and pushes the devices. base sets the SSH permission for tls.from. Without tls the GC cleans up
# ---
:local tls ($cfmG->"tls")
:if (!$backup and [:typeof $tls] = "array" and [:len [:tostr ($tls->"signer")]] > 0 and [:len ($tls->"from")] > 0) do={
  :local fa ""
  :foreach x in=($tls->"from") do={ :local a [:tostr $x]; :if (!($a ~ "/")) do={ :set a ($a . "/32") }; :if ([:len $fa] > 0) do={ :set fa ($fa . ",") }; :set fa ($fa . $a) }
  $cfmEnsure m="/user/group" k="grp:cert" n=({"name"="cfm-cert"}) p=({"name"="cfm-cert";"policy"="ssh,read"})
  $cfmEnsure m="/user" k="user:cfm-cert" n=({"name"="cfm-cert"}) p=({"name"="cfm-cert";"group"="cfm-cert";"address"=$fa;"disabled"="no"}) a=({"password"=[:rndstr length=40 from="abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"]})
  :local src (":if ([:len [/system/script/job/find where script=\"cfm-cert-pull\"]] > 1) do={ :put \"" . {%MGR066 job="cfm-cert-pull"%} . "\"; :error \"cfm-done\" }; /system script run cfm-mgr; :global cfmTlsPull; :put (\"" . {%TLS031%} . "\" . [\$cfmTlsPull])")
  $cfmEnsure m="/system/script" k="sys:cert-pull" n=({"name"="cfm-cert-pull"}) p=({"name"="cfm-cert-pull";"source"=$src;"policy"=$pol;"dont-require-permissions"="yes"})
  # Key of the signer: the same logic as the admin keys (target state from the file), only for this user
  :local akx false
  :onerror e in={ :set akx ([:len [/file/get ($cfmDl . "/authorized_keys.cfm-cert") name]] > 0) } do={}
  :if ($akx) do={
    :global cfmCtx; :global cfmFeat
    :set cfmCtx ({"users"={"cfm-cert"="cfm-cert"}})
    $cfmFeat "base.sshkeys"
    :set cfmCtx ({})
  } else={ $cfmLog {%MGR039%} }
}

# --- NetBox comparison (DT2.3, global.rsc netbox): user cfm-netbox only with ssh,read, only from netbox.from, only by
# key (authorized_keys.cfm-netbox), and the script cfm-netbox-run that it may start (dont-require-permissions) - it
# evaluates the site data and prints target and actual state as text ($cfmNetboxOut, last release; the user may not run
# /file/read itself). base sets the SSH permission. Only on the primary (the status of the devices is there). Without
# netbox the GC cleans up ---
# Addresses without a prefix get /32: RouterOS stores them with the user that way, otherwise every apply reports a
# change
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

# --- Leases from outside (DN1.3, global.rsc lease): user cfm-lease only with ssh,read (rest=yes: plus api,rest-api),
# only from lease.from, by key (authorized_keys.cfm-lease) or password from the vault (REST, user.cfm-lease, secret
# push; TODO 102), and the script cfm-lease (dont-require-permissions): reads the arguments as text from $cfmLeaseArg
# (set in the same session) and calls $cfmLeaseRun. Only on the primary. Without lease the GC cleans up ---
:local lsc ($cfmG->"lease")
:if (!$backup and [:typeof $lsc] = "array" and [:len ($lsc->"from")] > 0) do={
  :local fa ""
  :foreach x in=($lsc->"from") do={ :local a [:tostr $x]; :if (!($a ~ "/")) do={ :set a ($a . "/32") }; :if ([:len $fa] > 0) do={ :set fa ($fa . ",") }; :set fa ($fa . $a) }
  :local lpol "ssh,read"
  :if ([:tostr ($lsc->"rest")] = "yes") do={ :set lpol "ssh,read,api,rest-api" }
  $cfmEnsure m="/user/group" k="grp:lease" n=({"name"="cfm-lease"}) p=({"name"="cfm-lease";"policy"=$lpol})
  # REST: newly created, the user has a random password - request a secret push (SV 0), which sets user.cfm-lease
  :if ([:tostr ($lsc->"rest")] = "yes" and [:len [/user/find where name="cfm-lease"]] = 0 and $cfmDry != true) do={
    :onerror e in={ /ppp/secret/set [find where name="cfm:key"] comment="cfm-sys:key sv=0" } do={}
    $cfmLog {%MGR041%}
  }
  $cfmEnsure m="/user" k="user:cfm-lease" n=({"name"="cfm-lease"}) p=({"name"="cfm-lease";"group"="cfm-lease";"address"=$fa;"disabled"="no"}) a=({"password"=[:rndstr length=40 from="abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"]})
  # First check for a running call, then take the argument: otherwise a rejected call would use up the argument of
  # another one (the tools additionally check whether the answer carries their name)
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

# --- SFTP access of the devices (user cfmd-<name> is created by $cfmEnroll) ---
$cfmEnsure m="/user/group" k="grp:dev" n=({"name"="cfm-dev"}) p=({"name"="cfm-dev";"policy"="ssh,ftp,read"})

# --- Onboarding key (O3 variant A2, DO1.8.1): user cfm-onb as soon as the vault has onboard.key. Only from its own
# management IP (the manager calls it with ssh-exec to itself), only by key; $cfmOnbKey sets the private onboarding key
# and, as the allowed key, the host key of the manager per onboarding session (lib/mgr-onboard.rsc). fetch (sftp) needs
# read,write,test,ftp. Without a key the GC cleans up ---
:local onbMe ""
:foreach m in=($cfmG->"managers") do={
  :if ([:len $onbMe] = 0 and [:len [/ip/address/find where address~("^" . [:tostr $m] . "/")]] > 0) do={ :set onbMe [:tostr $m] }
}
:if ([:len $onbMe] > 0 and [:len [/ppp/secret/find where name="cfm:onboard.key"]] > 0) do={
  $cfmEnsure m="/user/group" k="grp:onb" n=({"name"="cfm-onb"}) p=({"name"="cfm-onb";"policy"="ssh,ftp,read,write,test"})
  $cfmEnsure m="/user" k="user:cfm-onb" n=({"name"="cfm-onb"}) p=({"name"="cfm-onb";"group"="cfm-onb";"address"=($onbMe . "/32");"disabled"="no"}) a=({"password"=[:rndstr length=40 from="abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"]})
}

# --- Manager key also for the admin users from users: $cfm* commands use ssh-exec with the key of the user logged in –
# needed as soon as the factory user admin is switched off ---
:foreach u,g in=($cfmG->"users") do={
  :if ([:len [/user/find where name=$u]] > 0 and [:len [/user/ssh-keys/private/find where user=$u]] = 0) do={
    :if ($cfmDry = true) do={ $cfmLog ({%MGR043 u=$u%}) } else={
      # lock out users with read access meanwhile (DS2.6). With the first apply the manager modules are not loaded yet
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

# --- Onboarding VLAN (vlans.rsc: onboard="yes"): address = host part of the management IP, except .1 - that is the
# factory IP of new devices, which $cfmOnboard looks for there (manager with management IP .1, e.g. router,manager as
# the gateway): then .249, and none of its own if the role router already has an address in the VLAN (lab 2026-12-10).
# DHCP only on the primary (for factory devices with a DHCP client, e.g. APs in CAPs mode)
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
    # If the role router creates the same address here (ip:<VID>: .250+routerId or the gateway), it belongs to that role
    # - otherwise both roles would take over the object alternately with every apply (comment changes)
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

# --- Host keys of the devices (DS1.5.1, sshHostKeys=pin): known-hosts "cfm:kh:d" from the inventory, after the apply in
# a run of its own (needs the manager functions); without pin it removes them. The primary also saves missing private
# host keys of the managers in the vault ($cfmHostKeySave) ---
:if ($cfmDry != true and [:typeof ([/ip/ssh/get]->"known-hosts-validation")] != "nothing") do={
  :local hs ""
  :if (!$backup and [:tostr ($cfmG->"sshHostKeys")] = "pin") do={ :set hs ":global cfmInvLoad; :global cfmVaultGet; :global cfmHostKeySave; :foreach n,d in=[\$cfmInvLoad] do={ :if ((\",\" . [:tostr (\$d->\"role\")] . \",\") ~ \",manager\" and [:len [\$cfmVaultGet (\"hostkey.\" . \$n)]] = 0) do={ \$cfmHostKeySave host=\$n } };" }
  :execute (":delay 5s; :onerror e in={ /system script run cfm-mgr; :global cfmKhLocal; \$cfmKhLocal; " . $hs . " } do={ :log warning (\"cfm-kh: \" . \$e) }")
}

# --- CAPsMAN (DW1.5): role capsman of its own. If no device in the inventory has this role yet, the primary stays the
# CAPsMAN for the time being (the manager then names it in the manifest field cm). The backup no longer renders a
# CAPsMAN – in case of a failure the role capsman moves to another device ---
:global cfmIsCapsman; :global cfmCapsmanOn
:if (!$backup and [$cfmIsCapsman] and ![$cfmHas "capsman"]) do={
  :if ([:typeof $cfmCapsmanOn] = "nothing") do={ :error {%WIF033%} }
  $cfmCapsmanOn
}
