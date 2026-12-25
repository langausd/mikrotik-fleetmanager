#!/usr/bin/env bash
# ------------------------------------------------------------------
# Test of the automatic onboarding (push into the factory config) in the CHR lab.
#   vm1 = cm1 (primary manager, also the "switch" with the onboarding port ether3)
#   vm3 = new device "ob1" on cm1/ether3 (star topology from lab.sh)
# The factory state is simulated on the fresh CHR: 192.168.88.1 on ether2,
# admin without a password (real devices: sticker password with $cfmRegister pw=...).
#   ./e2e-onboard.sh [fresh] [dhcp] [manual] [devmode] [queue] [key] [pin]
#   pin = with global.rsc "sshHostKeys"="pin" (DS1.5.1): the manager checks host keys, first contact through the
#          trusted onboarding VLAN and the address trusted by the enroll
#   dhcp = factory device in CAPs mode: DHCP client on the uplink instead of 192.168.88.1, like a hAP
#          connected by PoE through ether1 (whose normal factory config has a WAN firewall there)
#   manual = the switch counts as not managed ($cfmOnboard manual=yes, TODO 31): the test switches
#          cm1/ether3 "by hand" there and back, cfm must not touch the port
#   devmode = factory device in device-mode home (fetch and scheduler blocked, TODO 101): the onboarding waits in
#          the state devmode; the test releases it (mode=advanced, "power off" = hard restart of the VM), then it finishes
#   queue = through the queue (TODO 114, DO2.4): ob1 on cm1/ether3, then ob2 (registered from a CSV, without a
#          device) on cm1/ether2. After ob1, ob2 starts by itself; the test aborts ob2, the queue stops
#   key = onboarding key (O3 variant A2, DO1.8.1): like the stub of the branding package, vm3 has the public key
#          for admin and an unknown password; the manager adopts it through the user cfm-onb
# ------------------------------------------------------------------
set -uo pipefail
cd "$(dirname "$0")"
ROOT=$(cd ../.. && pwd)
# Language of the outputs (DG1.7.2): CFM_LANG, otherwise lang in the overlay. tx = text of an ID, txr/txe = grep
# patterns (BRE/ERE) from ID and values, missing values as ".*"
LANGX=${CFM_LANG:-$(cat seed/lang)}
tx() { python3 "$ROOT/tools/i18n.py" text --lang "$LANGX" "$@"; }
txr() { python3 "$ROOT/tools/i18n.py" text --lang "$LANGX" --re "$@"; }
txe() { python3 "$ROOT/tools/i18n.py" text --lang "$LANGX" --ere "$@"; }
export LAB=${LAB:-${XDG_CACHE_HOME:-$HOME/.cache}/cfm-chr-lab}
export LABPORT=${LABPORT:-2200} LABSOCK=${LABSOCK:-12000}
O=(-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR)
pass=0; fail=0
ok()   { echo "  ✔ $*"; pass=$((pass+1)); }
bad()  { echo "  ✘ $*"; fail=$((fail+1)); }
step() { echo; echo "== $*"; }
r()    { ./lab.sh ssh "$@" 2>&1 | tr -d '\r'; }
put()  { printf '#!/bin/sh\necho ""\n' > "$LAB/askpass"
         SSH_ASKPASS="$LAB/askpass" SSH_ASKPASS_REQUIRE=force sftp -q -b - -P $((LABPORT+$1*10)) "${O[@]}" -i "$LAB/lab_key" admin@127.0.0.1 >/dev/null; }
mgr()  { r 1 "/system script run cfm-mgr; $1"; }
waitssh() { for _ in $(seq 1 60); do r "$1" ':put up' | grep -q up && return 0; sleep 2; done; return 1; }
expect() { if r "$1" ":put ($2)" | grep -q true; then ok "$3"; else bad "$3"; fi; }
# set device-mode on vm3: RouterOS waits up to 5 min for "power off" - on a CHR a hard restart of the VM
devmode() { (timeout 20 ./lab.sh ssh 3 "/system/device-mode/update mode=$1" >/dev/null 2>&1 &); sleep 6
  kill -9 "$(cat "$LAB/vm3.pid")" 2>/dev/null; sleep 2; ./lab.sh start 3 >/dev/null || exit 1; waitssh 3; }
stat() { mgr ':global cfmSt; :put [:tostr ([$cfmSt "'"$1"'"]->"'"$2"'")]' | tail -1; }
# statw: fetch the state from the device first instead of waiting for the next tick
statw() { mgr ':global cfmCollect; $cfmCollect host="'"$1"'"; :global cfmSt; :put [:tostr ([$cfmSt "'"$1"'"]->"'"$2"'")]' | tail -1; }

fresh=0; mode=static; man=0; dm=0; q=0; key=0; pin=0
for a in "$@"; do case $a in fresh) fresh=1;; dhcp) mode=dhcp;; manual) man=1;; devmode) dm=1;; queue) q=1;; key) key=1;; pin) pin=1;; esac; done
if [ $fresh = 1 ]; then
  step "Set up VMs from scratch"
  ./lab.sh stop >/dev/null; rm -f "$LAB"/vm*.qcow2; ./lab.sh start 3 || exit 1
fi
for i in 1 3; do waitssh $i || { echo "vm$i not reachable"; exit 1; }; done

step "1. Primary manager cm1"
SFTP_OPTS="-i $LAB/lab_key ${O[*]}" SSH_ASKPASS="$LAB/askpass" SSH_ASKPASS_REQUIRE=force \
  "$ROOT/tools/upload-seed.sh" admin@127.0.0.1 --port $((LABPORT+10)) --overlay "$PWD/seed" --seed-inventory --all-features >/dev/null && ok "seed uploaded" || bad "seed upload failed"
# here the way without a reset (clean="no"), e2e.sh tests the reset
sed -e 's/^:local uplink "ether1"/:local uplink "ether2"/' -e 's/^:local clean "yes"/:local clean "no" /' \
    <(python3 "$ROOT/tools/i18n.py" expand --lang "$LANGX" "$ROOT/bootstrap/bootstrap-manager.rsc") > "$LAB/bm.rsc"
echo "put $LAB/bm.rsc bootstrap-manager.rsc" | put 1
r 1 '/import bootstrap-manager.rsc verbose=no' | grep -q "$(txr "BST025|BST026")" && ok "manager bootstrap" || bad "manager bootstrap"
for _ in $(seq 1 45); do [ "$(statw cm1 v)" = 1 ] && break; sleep 4; done
[ "$(stat cm1 v)" = 1 ] && ok "cm1 applied v1" || bad "cm1 Apply v1"
expect 1 '[:len [/ip/dhcp-server/find where name=dhcp88]] = 1' "cm1: DHCP in the onboarding VLAN 88"
# Log lines from variables in ASCII (hardware 2026-12-07: "best??tigt" in Graylog). (Bytes as escapes: the RouterOS
# console discards non-ASCII characters in the input)
asc=':global cfmAsc; :local s "best\C3\A4tigt \E2\80\93 f\C3\BCr Gr\C3\B6\C3\9Fe"; :local p "plain"; :put ("A=" . [$cfmAsc $s] . "|" . [$cfmAsc $p])'
mgr "$asc" | grep -q "A=bestaetigt - fuer Groesse|plain" && ok "\$cfmAsc: umlauts and dash in ASCII" || bad "\$cfmAsc: $(mgr "$asc" | tail -1)"

if [ $pin = 1 ]; then
  step "1b. sshHostKeys=pin on cm1 (DS1.5.1)"
  mgr '/file/set [/file/find name="cfm/work/global.rsc"] contents=([/file/get [/file/find name="cfm/work/global.rsc"] contents] . ":set (\$cfmG->\"sshHostKeys\") \"pin\"\n")' >/dev/null
  rv=$(mgr '$cfmRelease all=yes msg=" pin"' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
  for _ in $(seq 1 45); do [ "$(statw cm1 v)" = "$rv" ] && break; sleep 4; done
  [ "$(stat cm1 res)" = ok ] && [ "$(stat cm1 v)" = "$rv" ] && ok "cm1 applied v$rv (pin)" || bad "cm1 apply v$rv (pin): $(stat cm1 res)"
  expect 1 '([/ip/ssh/get]->"known-hosts-validation") = true and [:len [/ip/ssh/known-hosts/find where comment="cfm:kh:m"]] = 1 and [:len [/log/find where message~"^cfm-SYS030 .*192.168.88.0/24"]] >= 1' "cm1: checks host keys, knows its own key, trusts the onboarding VLAN"
fi
if [ $key = 1 ]; then
  step "1k. onboarding key (O3 A2): vault onboard.key, user cfm-onb"
  rm -f "$LAB/onb.key"; openssl genpkey -algorithm ed25519 -out "$LAB/onb.key" 2>/dev/null; chmod 600 "$LAB/onb.key"
  onbpub=$(ssh-keygen -y -f "$LAB/onb.key" | cut -d' ' -f1-2)
  onbb64=$(sed -n 2p "$LAB/onb.key")
  mgr "\$cfmSecret key=onboard.key value=\"$onbb64\"" >/dev/null
  mgr '$cfmPush host=cm1 force=yes' >/dev/null
  for _ in $(seq 1 30); do r 1 ':put [:len [/user/find where name=cfm-onb]]' | tail -1 | grep -qx 1 && break; sleep 4; done
  expect 1 '[/user/get [find where name=cfm-onb] group] = "cfm-onb"' "cm1: user cfm-onb after the apply"
  # the private key must not get into the log (/file/add contents= logs the content, DS2.6)
  r 1 '/system/logging/add topics=system,info action=memory prefix=e2ek' >/dev/null
  ko=$(mgr ':global cfmOnbKey; :put ("K=" . [$cfmOnbKey])' | tail -1)
  echo "$ko" | grep -q "^K=192\.168\.10\." && ok "\$cfmOnbKey: key set up, ssh-exec as cfm-onb ($ko)" || bad "\$cfmOnbKey: $ko"
  expect 1 '[:len [/user/ssh-keys/private/find where user=cfm-onb]] = 1 and [:len [/user/ssh-keys/find where user=cfm-onb]] = 1' "cm1: cfm-onb with one private and one authorized key"
  expect 1 '[:len [/file/find where name~"^cfm-onb"]] = 0 and [:len [/system/scheduler/find where name=cfm-keyguard]] = 0' "cm1: no key files left behind"
  expect 1 '[:len [/log/find where message~"^e2ek"]] > 0 and [:len [/log/find where message~"PRIVATE KEY"]] = 0 and [:len [/log/find where message~"'"$onbb64"'"]] = 0' "cm1: onboarding key not in the log"
  r 1 '/system/logging/remove [find where prefix="e2ek"]' >/dev/null
fi

serial=$(r 3 ':put [/system/license/get system-id]' | tail -1)
if [ $mode = dhcp ]; then
  step "2. Simulate the factory state on vm3: CAPs mode (DHCP client on the uplink, no 192.168.88.1)"
  # without a default route: in the lab the onboarding router .250 does not exist, the update check keeps using ether1
  # (QEMU net); a real device uses the router of the onboarding VLAN
  r 3 '/ip/dhcp-client/add interface=ether2 add-default-route=no use-peer-dns=no disabled=no' >/dev/null
else
  step "2. Simulate the factory state on vm3: factory bridge (RSTP) with 192.168.88.1, clock without RTC"
  # like a real router: a bridge with RSTP sends BPDUs (on an access port BPDU guard blocked it, hardware 2026-12-06);
  # old date like a hEX S after the start (the update check then rejected the certificate, hardware 2026-12-07).
  # RouterOS does not set the clock before the build time of the package: so to the build time (like the hEX S after the
  # start)
  r 3 '/interface/bridge/add name=bridge protocol-mode=rstp; /interface/bridge/port/add bridge=bridge interface=ether2; /ip/address/add address=192.168.88.1/24 interface=bridge' >/dev/null
  bd=$(r 3 ':put [:pick [/system/resource/get build-time] 0 10]' | tail -1)
  [ "$bd" != "$(date +%Y-%m-%d)" ] && r 3 "/system/clock/set date=$bd time=09:25:00" >/dev/null
  r 3 ':put [/system/clock/get date]' | tail -1 | grep -q "$bd" && ok "vm3: factory bridge, clock set to the build time $bd" || bad "vm3: clock not set back"
fi
if [ $key = 1 ]; then
  # like the stub (tools/branding/cfm-stub.rsc): public key for admin; a password the manager does not know.
  # With a key RouterOS refuses SSH by password for admin - the lab then needs its own (lab_key)
  r 3 "/file/add name=cfm-lab.pub contents=\"$(cut -d' ' -f1-2 "$LAB/lab_key.pub") cfm-lab\"; /file/add name=cfm-onboard.pub contents=\"$onbpub cfm-onboard\"; :delay 1s; /user/ssh-keys/import public-key-file=cfm-lab.pub user=admin; /user/ssh-keys/import public-key-file=cfm-onboard.pub user=admin" >/dev/null
  r 3 "/user/set admin password=\"$(openssl rand -hex 16)\"" >/dev/null
  expect 3 '[:len [/user/ssh-keys/find where user=admin and info~"cfm-onboard"]] = 1' "vm3: onboarding key for admin as in the stub, password unknown"
fi
echo "   serial number vm3: $serial"
if [ $dm = 1 ]; then
  devmode home
  [ "$(r 3 ':put [/system/device-mode/get mode]' | tail -1)" = home ] && ok "vm3: device-mode home (fetch, scheduler blocked)" || bad "vm3: device-mode home not set"
fi

step "3. Register + onboarding port cm1/ether3"
mgr "\$cfmRegister name=ob1 serial=\"$serial\" role=switch,router ring=0 ip=192.168.10.23" | grep -q "$(txr ONB045)" && ok "ob1 registered" || bad "registration"
if [ $man = 1 ]; then
  # "by hand": the same switching as cfm, but without its fail-safe timer
  mgr '$cfmOnbPort sw=cm1 port=ether3 on=yes' >/dev/null
  r 1 '/system/scheduler/remove [find where name=cfm-onboard-revert]' >/dev/null
  mgr '$cfmOnboard manual=yes name=ob1 sw=cm1 port=ether3' | grep -q "$(txr ONB060)" && ok "onboarding started manually" || bad "cfmOnboard manual=yes"
  mgr '$cfmOnboardStatus' | grep -q "$(txr ONB065 s="$(txr ONB095 w=cm1/ether3)")" && ok "status shows the manual session" || bad "status of the manual session"
else
  # Target port without tagged management (like an access port, hardware 2026-12-06): take ether2 out of the management
  # VLAN line in the lab
  mgvlan=':local mi [/ip/address/get [find where comment~"^cfm:ip:mgmt"] interface]; :local vid [/interface/vlan/get [find name=$mi] vlan-id]; :local v [/interface/bridge/vlan/find where vlan-ids=$vid]'
  r 1 "$mgvlan"'; :local nt ({}); :foreach x in=[/interface/bridge/vlan/get $v tagged] do={ :if ($x != "ether2") do={ :set ($nt->[:len $nt]) $x } }; /interface/bridge/vlan/set $v tagged=$nt' >/dev/null
  out=$(mgr '$cfmOnboard sw=cm1 port=ether2 name=ob1')
  echo "$out" | grep -q "$(txr ONB101 sw=cm1 port=ether2)" && mgr '$cfmOnboardStatus' | grep -q "$(txr ONB064)" && expect 1 '[/interface/bridge/port/get [find interface=ether2] pvid] != 88' "onboarding on a port without tagged MGMT refused, port unchanged" || { bad "target port without MGMT not refused"; echo "$out" | tail -2; }
  r 1 "$mgvlan"'; /interface/bridge/vlan/set $v tagged=([/interface/bridge/vlan/get $v tagged], "ether2")' >/dev/null
  if [ $q = 1 ]; then
    mgr '$cfmOnboardQueue add name=ob9 sw=cm1 port=ether2' | grep -q "$(txr ONB102 name=ob9)" && ok "queue: unregistered device refused" || bad "queue: ob9 not refused"
    mgr '$cfmOnboardQueue add name=OB1 sw=cm1 port=ether3' | grep -q "$(txr ONB105 n=1 name=ob1 w=cm1/ether3)" && ok "queue: ob1 entered (name as in the inventory)" || bad "queue: add ob1"
    mgr '$cfmOnboardQueue add name=ob1 sw=cm1 port=ether3' | grep -q "$(txr ONB104 name=ob1)" && ok "queue: duplicate refused" || bad "queue: duplicate entry"
    # ob2 from a CSV: ; as the separator, quotation marks, comment, CRLF, password -> file deleted. First a broken file:
    # line 3 without a port -> nothing entered, nothing registered
    printf 'name;sw;port;serial;ip;role;ring;pw\r\n# Kommentar\r\n"ob2";cm1;ether2;LABQ2;192.168.10.24;switch;0;geheim\r\nob3;cm1;;LABQ3;192.168.10.25;ap;0;\r\n' > "$LAB/q.csv"
    echo "put $LAB/q.csv q.csv" | put 1
    mgr '$cfmOnboardQueue add file=q.csv' | grep -q "$(txr ONB125 f=q.csv i=3)" && mgr ':global cfmInvLoad; :put [:typeof ([$cfmInvLoad]->"ob2")]' | tail -1 | grep -qx nothing && ok "CSV: faulty line 3, nothing entered or registered" || bad "CSV: error in line 3 not reported"
    printf 'name;sw;port;serial;ip;role;ring;pw\r\n# Kommentar\r\n"ob2";cm1;ether2;LABQ2;192.168.10.24;switch;0;geheim\r\n' > "$LAB/q.csv"
    echo "put $LAB/q.csv q.csv" | put 1
    out=$(mgr '$cfmOnboardQueue add file=q.csv')
    echo "$out" | grep -q "$(txr ONB129 n=1 f=q.csv)" && echo "$out" | grep -q "$(txr ONB128 f=q.csv)" && ok "CSV: ob2 registered and entered, file with password deleted" || { bad "CSV: add file"; echo "$out" | tail -3; }
    expect 1 '[:len [/file/find where name="q.csv"]] = 0' "CSV: q.csv deleted"
    mgr ':global cfmInvLoad; :put ([$cfmInvLoad]->"ob2"->"serial")' | tail -1 | grep -qx LABQ2 && ok "CSV: ob2 in the inventory with serial number" || bad "CSV: ob2 not registered"
    mgr '$cfmOnboardQueue' | grep -q "2\. ob2  cm1/ether2" && ok "queue: ob2 in second place" || bad "queue: ob2 missing"
    mgr '$cfmOnboardQueue' | grep -q "$(txr ONB113 st="$(tx ONB115)")" && ok "queue: stopped until start" || bad "queue: overview"
    mgr '$cfmOnboardQueue start' | grep -q "$(txr ONB063)" && ok "queue started, onboarding port active" || bad "cfmOnboardQueue start"
    mgr '$cfmOnboardQueue' | grep -q "1\. ob1  cm1/ether3$(txr ONB120)" && ok "queue: ob1 in progress" || bad "queue: ob1 not in progress"
  else
    mgr '$cfmOnboard sw=cm1 port=ether3 name=ob1' | grep -q "$(txr ONB063)" && ok "onboarding port active" || bad "cfmOnboard"
  fi
fi
expect 1 '[/interface/bridge/port/get [find interface=ether3] pvid] = 88' "cm1/ether3: PVID = Onboarding-VLAN"

step "4. Automatic flow (probe -> update check -> bootstrap/reset -> enroll -> apply)"
last=""; fs=0; dmw=0
for _ in $(seq 1 90); do
  # without the line about the queue at the end (ONB122), otherwise the run with queue would never see the session
  st=$(mgr '$cfmOnboardStatus' | grep -v "$(txr ONB122 n='.*')" | tail -1)
  [ "$st" != "$last" ] && echo "   $st" && last=$st
  if [ $dm = 1 ] && [ $dmw = 0 ] && echo "$st" | grep -q "$(txr ONB065 state=devmode)device-mode home"; then
    dmw=1; ok "onboarding waits in state devmode with instructions"
    mgr ':put [:len [/log/find where message~"^cfm-ONB079 .*ob1.*home"]]' | tail -1 | grep -qx 1 && ok "warning in the log (once)" || bad "warning about device-mode in the log"
    sleep 150   # second probe: stays in the state, no second warning
    mgr ':put [:len [/log/find where message~"^cfm-ONB079 .*ob1.*home"]]' | tail -1 | grep -qx 1 && mgr '$cfmOnboardStatus' | tail -1 | grep -q "Status: devmode\|Status: wait\|Status: probe" && ok "after another probe still devmode, no second warning" || bad "repeated probe with device-mode home"
    devmode advanced
    [ "$(r 3 ':put [/system/device-mode/get mode]' | tail -1)" = advanced ] && ok "vm3: device-mode advanced (approval on the device)" || bad "vm3: approve device-mode"
  fi
  [ $man = 1 ] && r 1 ':put [:len [/system/scheduler/find where name=cfm-onboard-revert]]' | tail -1 | grep -qx 1 && fs=1
  echo "$st" | grep -q "$(txr ONB064)" && break
  # Queue: after ob1 the session for ob2 runs right away
  [ $q = 1 ] && echo "$st" | grep -q "$(txr ONB065 s=cm1/ether2)" && break
  sleep 15
done
[ $dm = 1 ] && [ $dmw = 0 ] && bad "onboarding did not detect device-mode home"
[ $man = 1 ] && { [ $fs = 0 ] && ok "manual: no fail-safe timer on the switch" || bad "manual: fail-safe timer created"; }
if [ $key = 1 ]; then
  # the status "probe" is short (the test asks every 15 s): the log line counts
  # after the update reboot the manager probes again: one line per probe
  mgr ':put ([:len [/log/find where message~"^cfm-ONB136 .*ob1"]] > 0)' | tail -1 | grep -qx true && ok "probe transferred with the onboarding key (without password, log ONB136)" || bad "probe not via the onboarding key"
  mgr ':put [:len [/log/find where message~"^cfm-ONB134 "]]' | tail -1 | grep -qx 0 && ok "no warning ONB134" || bad "ONB134: $(mgr ':foreach l in=[/log/find where message~"^cfm-ONB134 "] do={:put [/log/get $l message]}' | tail -1)"
fi
mgr ':foreach l in=[/log/find where message~"^cfm-ONB"] do={:put [/log/get $l message]}' | tail -3 | sed 's/^/   log: /'
mgr ':put [:len [/log/find where message~"^cfm-ONB066 .*'"$(tx ONB099 nm=ob1)"'"]]' | tail -1 | grep -qx 1 && ok "onboarding finished successfully" || bad "onboarding not successful"
[ $dm = 1 ] && { mgr ':put [:len [/log/find where message~"^cfm-ONB081 .*ob1.*advanced"]]' | tail -1 | grep -qx 1 && ok "continues after the approval (log)" || bad "no log line after the approval"; }
if [ $mode = static ] && [ $man = 0 ]; then
  d=$(r 1 ':put [/system/clock/get date]' | tail -1)
  mgr ':local c [/file/get cfm/onb/probe.rsc contents]; :put ("P=" . [:typeof [:find $c "@DATE@"]] . "/" . [:typeof [:find $c "date=\"'"$d"'\""]])' | grep -q "P=nil/num" && ok "probe carries the manager's date ($d)" || bad "probe without the manager's date"
  # the probe alone on vm2 (without the update at the end): does it set the old clock to the date of the manager?
  bd2=$(r 2 ':put [:pick [/system/resource/get build-time] 0 10]' | tail -1)
  r 2 "/system/clock/set date=$bd2 time=09:25:00" >/dev/null
  # only the clock line of the probe (the whole probe reports to the manager and installs updates)
  tm=$(r 1 ':put [/system/clock/get time]' | tail -1)
  cl=$(grep -m1 '^:onerror e in={ :if (\[/system/clock/get date\]' ../../cfm/work/lib/onboard-probe.rsc | sed "s/@DATE@/$d/g; s/@TIME@/$tm/g")
  r 2 "$cl" >/dev/null
  [ "$bd2" = "$d" ] && ok "probe sets the clock (build time = today, nothing to check)" || { r 2 ':put [/system/clock/get date]' | tail -1 | grep -qx "$d" && ok "probe sets the clock from $bd2 to the manager's date" || bad "probe did not set the clock: $(r 2 ':put [/system/clock/get date]' | tail -1)"; }
  mgr ':put [:len [/log/find where message~"^cfm-ONB100 "]]' | tail -1 | grep -qx 0 && ok "update check despite an old date without errors (no ONB100)" || bad "update check failed: $(mgr ':foreach l in=[/log/find where message~"^cfm-ONB100 "] do={:put [/log/get $l message]}' | tail -1)"
fi
# the general manager tick, which runs in parallel to the onboarding tick, fetches the status: wait a moment
for _ in $(seq 1 24); do [ "$(statw ob1 res)" = ok ] && break; sleep 5; done
[ "$(stat ob1 res)" = ok ] && ok "ob1 reports apply ok (v$(stat ob1 v))" || bad "ob1 Status: $(stat ob1 res)"
[ $mode = dhcp ] && expect 1 '[:len [/ip/dhcp-server/lease/find where server=dhcp88 and mac-address="52:54:00:00:03:02"]] = 1' "cm1: ob1 got its address via DHCP in the onboarding VLAN (CAPs mode)"
if [ $q = 1 ]; then
  step "4q. Queue: ob2 started by itself, abort stops it"
  mgr ':put [:len [/log/find where message~"^cfm-ONB119 .*ob2"]]' | tail -1 | grep -qx 1 && ok "queue: ob2 started after ob1 (log)" || bad "queue: ob2 not started"
  for _ in $(seq 1 30); do r 1 ':put [/interface/bridge/port/get [find interface=ether2] pvid]' | tail -1 | grep -qx 88 && break; sleep 2; done
  expect 1 '[/interface/bridge/port/get [find interface=ether2] pvid] = 88' "cm1/ether2: PVID = Onboarding-VLAN (ob2)"
  mgr '$cfmOnboardQueue skip' | grep -q "$(txr ONB109 name=ob2)" && ok "queue: skip refused during the session" || bad "queue: skip not refused"
  mgr '$cfmOnboardAbort' >/dev/null
  mgr '$cfmOnboardQueue' | grep -q "$(txr ONB116 err="$(tx ONB097)")" && ok "queue: stopped after the abort" || bad "queue: $(mgr '$cfmOnboardQueue' | grep -v '^ ' | tail -1)"
  mgr ':put [:len [/log/find where message~"^cfm-ONB118 .*ob2"]]' | tail -1 | grep -qx 1 && ok "queue: stop in the log (ONB118)" || bad "queue: no ONB118"
  mgr '$cfmOnboardQueue skip' | grep -q "$(txr ONB110 name=ob2)" && mgr '$cfmOnboardQueue' | grep -q "$(txr ONB106)" && ok "queue: skip takes ob2 out, empty" || bad "queue: skip"
  mgr '$cfmOnboardStatus' | grep -q "$(txr ONB064)" && ok "no session any more" || bad "session still running"
  for _ in $(seq 1 24); do r 1 ':put [/interface/bridge/port/get [find interface=ether2] pvid]' | tail -1 | grep -qx 1 && break; sleep 5; done
  expect 1 '[/interface/bridge/port/get [find interface=ether2] pvid] = 1' "cm1/ether2: PVID 1 again"
fi

step "5. Port back to its profile, device fully adopted"
if [ $man = 1 ]; then
  sleep 30
  expect 1 '[/interface/bridge/port/get [find interface=ether3] pvid] = 88' "manual: cfm leaves the port as it is"
  # only the warning line itself (RouterOS also logs file contents that contain the text)
  mgr ':put [:len [/log/find where message~"^cfm-ONB067 "]]' | tail -1 | grep -qx 1 && ok "manual: log reminds to switch back" || bad "manual: no reminder in the log"
  # the admin sets it back - here with a forced apply of cm1 (managed in the lab after all)
  mgr '$cfmPush host=cm1 force=yes' >/dev/null
fi
# the port is set back with the triggered apply on cm1 (about 25 s in the lab): wait up to 2 min
for _ in $(seq 1 24); do r 1 ':put [/interface/bridge/port/get [find interface=ether3] pvid]' | tail -1 | grep -qx 1 && break; sleep 5; done
expect 1 '[/interface/bridge/port/get [find interface=ether3] pvid] = 1' "cm1/ether3: PVID 1 again"
expect 1 '[/interface/bridge/port/get [find interface=ether3] frame-types] = "admit-only-vlan-tagged"' "cm1/ether3: plain trunk again"
expect 1 '[:len [/system/scheduler/find where name=cfm-onboard-revert]] = 0' "cm1: fail-safe timer removed"
waitssh 3 && expect 3 '[/system/identity/get name] = "ob1"' "ob1: identity set, reachable via SSH" || bad "ob1 not reachable via SSH"
expect 3 '[/interface/bridge/get bridge vlan-filtering]' "ob1: VLAN-Filtering aktiv"

if [ $pin = 1 ]; then
  step "5b. Host keys after the onboarding (DS1.5.1)"
  sleep 10
  fp3=$(r 3 ':put [/ip/ssh/get host-key-fingerprint]' | tail -1 | tr -d ' =')
  fp1=$(r 1 ':put [/ip/ssh/known-hosts/get [find where host="192.168.10.23"] fingerprint]' | tail -1 | tr -d ' =')
  [ -n "$fp3" ] && [ "$fp3" = "$fp1" ] && ok "cm1 knows the host key of ob1 ($fp3)" || bad "host key of ob1 on cm1: $fp1 != $fp3"
  expect 3 '([/ip/ssh/get]->"known-hosts-validation") = true and [:len [/ip/ssh/known-hosts/find where comment="cfm:kh:m" and host="192.168.10.2"]] = 1' "ob1: checks host keys, knows cm1"
  mgr ':global cfmKhTmp; :put ("TMP=" . [:len $cfmKhTmp])' | grep -q "TMP=0" && ok "cm1: no address trusted any more after the enroll" || bad "cm1: address still trusted after the enroll"
fi

step "6. Storage under flash/ when RouterOS reports flash/ as disk (hardware 2026-12-07)"
# CHR has no flash/: a tmpfs disk with the name flash shows up as type disk like on the hEX. The agent then stores state
# and backup below flash/cfm, short-lived data below cfm/ (RAM there, no RAM disk)
v0=$(stat ob1 v)
r 3 '/disk/add type=tmpfs tmpfs-max-size=30M slot=flash; :delay 2s; :put [/file/get flash type]' | tail -1 | grep -qx disk && ok "ob1: flash/ as disk (tmpfs)" || bad "ob1: tmpfs disk flash missing"
t0=$(stat ob1 t); mgr '$cfmPush host=ob1 force=yes' >/dev/null
for _ in $(seq 1 45); do [ "$(statw ob1 t)" != "$t0" ] && break; sleep 4; done
expect 3 '[:len [/file/find where name="flash/cfm/state.json"]] = 1 and [:len [/file/find where name="flash/cfm/pre.backup"]] = 1' "ob1: state and backup under flash/cfm"
[ "$(stat ob1 res)" = ok ] && [ "$(stat ob1 v)" = "$v0" ] && [ "$(stat ob1 t)" != "$t0" ] && ok "manager reads the new status (v$v0 ok)" || bad "status on a device with flash/: $(stat ob1 res) v$(stat ob1 v)"
# TODO 129: short-lived files (manifests, dl/, pl/, out/) under cfm/ (RAM on real hardware), not on flash/cfm
expect 3 '[:len [/file/find where name~"^flash/cfm/(dl|pl|out)/"]] = 0 and [:len [/file/find where name~"^flash/cfm/[^/]+\\.mf\$"]] = 0 and [:len [/file/find where name="cfm/out/status.json"]] = 1 and [:len [/file/find where name="cfm/dl/lib/agent.rsc"]] = 1 and [:len [/file/find where name="cfm/mf.mf"]] = 1' "ob1: manifests, downloads and output under cfm/, on flash/cfm only state and backup"
# state.json only on a change: a run without an apply writes the status (cfm/out), but not state.json
lm0=$(r 3 ':put [/file/get flash/cfm/state.json last-modified]' | tail -1); so0=$(r 3 ':put [/file/get cfm/out/status.json last-modified]' | tail -1)
sleep 2; mgr '$cfmPush host=ob1' >/dev/null
for _ in $(seq 1 30); do [ "$(r 3 ':put [/file/get cfm/out/status.json last-modified]' | tail -1)" != "$so0" ] && break; sleep 3; done
so1=$(r 3 ':put [/file/get cfm/out/status.json last-modified]' | tail -1); lm1=$(r 3 ':put [/file/get flash/cfm/state.json last-modified]' | tail -1)
[ "$so1" != "$so0" ] && [ "$lm1" = "$lm0" ] && ok "ob1: run without a change does not write state.json ($lm0)" || bad "ob1: state.json $lm0 -> $lm1, status $so0 -> $so1"
# dl/ in RAM is empty after a reboot: the next run without an apply reloads the files of the applied version
r 3 '/file/remove [find where name~"^cfm/dl/"]' >/dev/null
mgr '$cfmPush host=ob1' >/dev/null
for _ in $(seq 1 30); do r 3 ':put [:len [/log/find where message~"^cfm-APL079 "]]' | tail -1 | grep -qx 1 && break; sleep 3; done
expect 3 '[:len [/log/find where message~"^cfm-APL079 "]] = 1 and [:len [/file/find where name="cfm/dl/lib/lib.rsc"]] = 1' "ob1: files reloaded after an empty dl/ (APL079)"

step "7. SNMP with SHA256 only from RouterOS 7.25 (hardware 2026-12-07: apply error and rollback on 7.23.1)"
mgr ':local f [/file/find name="cfm/work/hosts/cm1.rsc"]; /file/set $f contents=([/file/get $f contents] . ":set (\$cfmG->\"snmp\") {\"from\"={\"10.0.2.2\"};\"contact\"=\"lab\"}\n")' >/dev/null
rv=$(mgr '$cfmRelease all=yes msg=" snmp"' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
for _ in $(seq 1 45); do [ "$(statw cm1 v)" = "$rv" ] && break; sleep 4; done
mn=$(r 1 ':put [/system/resource/get version]' | tail -1 | cut -d. -f2 | tr -dc 0-9)
if [ "${mn:-0}" -ge 25 ]; then
  [ "$(stat cm1 res)" = ok ] && expect 1 '[:len [/snmp/community/find where name=librenms and authentication-protocol=SHA256]] = 1' "cm1 (7.$mn): SNMP community with SHA256" || bad "cm1 (7.$mn): SNMP $(stat cm1 res)"
else
  [ "$(stat cm1 v)" = "$rv" ] && [ "$(stat cm1 res)" = ok ] && ok "cm1 (7.$mn): v$rv without apply error" || bad "cm1 (7.$mn): v$rv $(stat cm1 res)"
  expect 1 '[:len [/snmp/community/find where name=librenms]] = 0 and [:len [/log/find where message~"^cfm-XSN002 "]] > 0' "cm1 (7.$mn): no community, warning XSN002"
fi


step "8. Umlauts from values in the log, manager storage with flash/ as disk (TODO 115)"
# $cfmWarn (lib.rsc, on every device) writes a value with umlauts to the log in ASCII (escapes: the console discards
# non-ASCII in the input)
r 3 ':global cfmWarn; :local v "f\C3\BCr Gr\C3\B6\C3\9Fe \E2\80\93 ok"; $cfmWarn ("cfm-TST115 " . $v)' >/dev/null
expect 3 '[:len [/log/find where message="cfm-TST115 fuer Groesse - ok"]] = 1' "ob1: \$cfmWarn writes umlauts from values in ASCII"
# Manager: flash/ as disk -> flash/cfm. cfmMBv is stored per session (global variable): reset it before every try. No
# agent run on cm1 while the tmpfs disk exists.
mb() { mgr ':global cfmMBv; :set cfmMBv 0; :global cfmMB; :put ("MB=" . [$cfmMB])' | grep -o 'MB=[a-z/]*' | tail -1; }
r 1 '/disk/add type=tmpfs tmpfs-max-size=10M slot=flash; :delay 2s' >/dev/null
[ "$(mb)" = "MB=flash/cfm" ] && ok "cm1: storage flash/cfm with flash/ as disk" || bad "cm1: storage $(mb) instead of flash/cfm"
r 1 '/disk/remove [find slot=flash]; :delay 2s' >/dev/null
[ "$(mb)" = "MB=cfm" ] && [ "$(mgr '$cfmStatus' | sed 's/\x1b\[[0-9;]*m//g' | grep -c '^ob1 ')" = 1 ] && ok "cm1: without flash/ back to cfm/, \$cfmStatus ok" || bad "cm1: after the removal $(mb)"


step "9. Own DNS records on a router (dns.rsc records, DN3.3; device without role router: e2e.sh 14s)"
mgr ':local f [/file/find name="cfm/work/dns.rsc"]; :if ([:len $f] = 0) do={ /file/add name="cfm/work/dns.rsc" contents=""; :delay 1s; :set f [/file/find name="cfm/work/dns.rsc"] }; /file/set $f contents=":global cfmDns {\"records\"={\"nas.example\"={\"192.168.10.5\";\"fd00:10::5\"};\"alias.example\"=\"nas.example\"}}\n"' >/dev/null
rv=$(mgr '$cfmRelease all=yes msg=" dnsrec"' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
for _ in $(seq 1 45); do [ "$(statw ob1 v)" = "$rv" ] && break; sleep 4; done
[ "$(stat ob1 res)" = ok ] && expect 3 '[:len [/ip/dns/static/find where name="nas.example" and comment~"cfm:dnsrec:"]] = 2 and [/ip/dns/static/get [find where name="alias.example"] cname] = "nas.example"' "ob1 (switch,router): A, AAAA and CNAME created" || bad "ob1: v$rv $(stat ob1 res)"

echo; echo "Result: $pass ok, $fail failed"; [ $fail -eq 0 ]
