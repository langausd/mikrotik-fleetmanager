#!/usr/bin/env bash
# ------------------------------------------------------------------
# End-to-end test of the cfm framework in the CHR lab.
#   vm1 = cm1 (primary manager)   vm2 = sw1 (test device)   vm3 = cm2 (backup manager)
# Star topology (lab.sh): cm1 ether2/ether3 <-> sw1/cm2 ether2 (trunks, management VLAN 10),
# ether1 is the SSH access from the host (QEMU user net, 10.0.2.0/24 = mgmtExtra).
#
#   ./e2e.sh fresh            all steps one after the other, VM disks new from the CHR image
#   ./e2e.sh parallel         base steps once, then the step groups side by side from a snapshot (fastest)
#   ./e2e.sh only "14n 14p"   only these steps, from the snapshot of the last parallel run (or ./e2e.sh base)
#   ./e2e.sh base             only the base steps and the snapshot
#   ./e2e.sh groups           all step groups side by side from the existing snapshot
#   ./e2e.sh list             steps and groups
# Needs a CHR image in $LAB (see lab.sh). Every step is a function s_<number>; the groups are listed below.
# ------------------------------------------------------------------
set -uo pipefail
cd "$(dirname "$0")"
ROOT=$(cd ../.. && pwd)
# Language of the outputs (DG1.7.2): CFM_LANG, otherwise lang in the overlay seed. The patterns check IDs and values; tx
# gets translated prefixes and whole texts without an ID from the tables, txr/txe build grep patterns from them
# (BRE/ERE, missing values as ".*").
LANGX=${CFM_LANG:-$(cat seed/lang)}
tx() { python3 "$ROOT/tools/i18n.py" text --lang "$LANGX" "$@"; }
txr() { python3 "$ROOT/tools/i18n.py" text --lang "$LANGX" --re "$@"; }
txe() { python3 "$ROOT/tools/i18n.py" text --lang "$LANGX" --ere "$@"; }
# Source file with the texts inserted (as upload-seed.sh uploads it), for files that the test uploads itself
built() { python3 "$ROOT/tools/i18n.py" expand --lang "$LANGX" "$1"; }
FEHLER=$(tx CHK063 x=); WARNUNG=$(tx CHK062 w=); HINWEIS=$(tx CHK064 x=)
# Header line of $cfmStatus (column widths differ per language)
KOSTEN=$(tx SCN013 r= cs= | awk '{print $NF}'); VORSCHLAG=$(tx SCN015 md= r= s= | awk '{print $1}')
STKOPF="$(tx MGR050)  *$(tx MGR051) *$(tx MGR052) *$(tx MGR053) *$(tx MGR054)  *SV  RouterOS  *$(tx MGR055)"
export LAB=${LAB:-${XDG_CACHE_HOME:-$HOME/.cache}/cfm-chr-lab}
export LABPORT=${LABPORT:-2200} LABSOCK=${LABSOCK:-12000}
O=(-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR)
pass=0; fail=0
ok()   { echo "  ✔ $*"; pass=$((pass+1)); }
bad()  { echo "  ✘ $*"; fail=$((fail+1)); }
# E2E_BIS=<start of a step> (e.g. "14d."): stop before this step, the VMs keep running (debugging by hand).
# E2E_DISKLOG=1: cm2 additionally writes cfm messages to the disk from step 9 on (e2elog.*.txt, survives reboots)
step() {
  if [ -n "${E2E_BIS:-}" ] && [[ "$1" == "$E2E_BIS"* ]]; then
    echo; echo "== Stop before: $* (E2E_BIS)"; echo; echo "Result: $pass ok, $fail failed"; exit 0
  fi
  echo; echo "== $*"
  if [ -n "${E2E_DISKLOG:-}" ] && [[ "$1" == "9."* ]]; then
    r 3 '/system/logging/action/add name=e2edisk target=disk disk-file-name=e2elog disk-lines-per-file=10000 disk-file-count=2; /system/logging/add topics=script action=e2edisk; /system/logging/add topics=warning action=e2edisk' >/dev/null
  fi
}
r()    { ./lab.sh ssh "$@" 2>&1 | tr -d '\r'; }        # r <vm> '<ros cmd>'
put()  { printf '#!/bin/sh\necho ""\n' > "$LAB/askpass"
         SSH_ASKPASS="$LAB/askpass" SSH_ASKPASS_REQUIRE=force sftp -q -b - -P $((LABPORT+$1*10)) "${O[@]}" -i "$LAB/lab_key" admin@127.0.0.1 >/dev/null; }
get()  { echo "get $2 $3" | put "$1"; }
mgr()  { r 1 "/system script run cfm-mgr; $1"; }      # manager function on cm1
waitssh() { for _ in $(seq 1 60); do r "$1" ':put up' | grep -q up && return 0; sleep 2; done; return 1; }
expect() { # expect <vm> '<ros expression that returns true>' <description>
  if r "$1" ":put ($2)" | grep -q true; then ok "$3"; else bad "$3"; fi; }
stat() { mgr ':global cfmSt; :put [:tostr ([$cfmSt "'"$1"'"]->"'"$2"'")]' | tail -1; }
# like stat but fetches the status itself first (for waiting: the tick of the manager would only come after up to a
# minute)
statw() { mgr ':global cfmCollect; $cfmCollect host="'"$1"'"; :global cfmSt; :put [:tostr ([$cfmSt "'"$1"'"]->"'"$2"'")]' | tail -1; }
# waitrun <host> <t0> [attempts]: until the agent reports a newer apply than t0
waitrun() { for _ in $(seq 1 "${3:-90}"); do [ "$(statw "$1" t)" != "$2" ] && return 0; sleep 1; done; return 1; }
# waitfor <vm> '<expression>' [seconds]: until the RouterOS expression returns true
waitfor() { local e=$((SECONDS + ${3:-90})); while [ $SECONDS -lt $e ]; do r "$1" ":put ($2)" | tail -1 | grep -qx true && return 0; sleep 1; done; return 1; }
# Take a device out of the inventory. $cfmInvSave refuses a state in which one is missing (DM2.6): remove the file first
invdel() { mgr ':global cfmInvLoad; :global cfmInvSave; :local i [$cfmInvLoad]; :if ([:typeof ($i->"'"$1"'")] = "array" and [:len $i] > 1) do={ :set ($i->"'"$1"'"); /file/remove [find where name="cfm/meta/inventory.rsc"]; :delay 500ms; $cfmInvSave $i }' >/dev/null; }
# Trigger the mirror on cm2 right away: as user cfm (the SFTP fetch needs its key) in the background, ssh-exec itself
# would run into its time limit before; result in e2e-mir.txt on cm2. $1 = attempts of 4 s each (120)
mirror() { local f="e2e-mir-$RANDOM.txt"
  mgr ':global cfmExec; $cfmExec ip=192.168.10.3 cmd=(":execute script=\"/system script run cfm-mgr; :global cfmMirT; :set cfmMirT 0; :global cfmMirror; /file/add name='"$f"' contents=(\\\"MIR=\\\" . [\\\$cfmMirror wait=yes])\"")' >/dev/null
  for _ in $(seq 1 "${1:-120}"); do o=$(r 3 ':onerror e in={ :put ("F=" . [/file/get '"$f"' contents]) } do={ :put none }' | tail -1); [ "${o#F=}" != "$o" ] && { echo "${o#F=}"; r 3 "/file/remove $f" >/dev/null; return; }; sleep 4; done; echo MIR=timeout; }
diag() { # diag <name>: state of cm1 and sw1 to $LAB/diag-<name>.txt (through ether1, independent of the management network)
  { echo "### cm1 -> sw1"; r 1 ':put ("ping: " . [/ping 192.168.10.21 count=3]); /ip/arp/print where address~"192.168.10."; /interface/bridge/port/print; /interface/bridge/host/print where vid=10; /log/print where !(topics~"debug")'
    echo; echo "### sw1"; r 2 ':put ("ping: " . [/ping 192.168.10.2 count=3]); /ip/address/print; /interface/bridge/print; /interface/bridge/port/print; /interface/bridge/vlan/print; /ip/service/print; /system/script/job/print; /system/scheduler/print; /user/print; /log/print'
  } > "$LAB/diag-$1.txt" 2>&1; echo "    (diagnosis: $LAB/diag-$1.txt)"; }
cm2diag() { # cm2diag <name>: flaky backup manager (TODO, known issues): log and agent state of cm2, meta/ of the mirror,
  # status of cm2 on the primary to $LAB/diag-cm2-<name>-<time>.txt - only called if something in the section turned red
  local f="$LAB/diag-cm2-$1-$(date +%H%M%S).txt"
  { echo "### cm2 Log"; r 3 '/log/print'
    echo; echo "### cm2 Jobs/Scheduler"; r 3 '/system/script/job/print; /system/scheduler/print'
    echo; echo "### cm2 meta/ and state.json"; r 3 '/file/print where name~"^cfm/meta"; :put [/file/get cfm/meta/rings.dat contents]; :put [/file/get cfm/state.json contents]'
    echo; echo "### cm2 Disk-Log (E2E_DISKLOG)"; r 3 ':foreach f in=[/file/find where name~"^e2elog"] do={ :put [/file/get $f contents] }'
    echo; echo "### cm1: status of cm2 and rings"; mgr ':global cfmRead; :put [$cfmRead "cfm-ram/state/cm2/status.dat"]; :put [$cfmRead "cfm/meta/rings.dat"]'
    echo; echo "### cm1 Log"; r 1 '/log/print where message~"cm2|Spiegel|mirror|Release"'
  } > "$f" 2>&1; echo "    (Diagnose cm2: $f)"; }
agentwait() { # wait until the agent on vm $1 has reported v$2 ($3 = name); $4 = seconds (default 180)
  local e=$((SECONDS + ${4:-180}))
  while [ $SECONDS -lt $e ]; do [ "$(statw "$3" v)" = "$2" ] && return 0; sleep 1; done; return 1; }
# Vault entries on the backup manager: ssync = secret sync of the tick right away (without its 15 min pause), vver = vault
# version, vh <vm> <key> = hash of the entry
ssync() { mgr ':global cfmSpTry; :set cfmSpTry ({}); :global cfmCollect; $cfmCollect; :global cfmSecretSync; $cfmSecretSync' >/dev/null; }
vver() { mgr ':global cfmJson; :put ("V=" . [:tostr ([$cfmJson "cfm/meta/vault.dat"]->"ver")])' | grep -o 'V=.*'; }
vh() { r "$1" ':put ("H=" . [:convert [/ppp/secret/get [find where name="cfm:'"$2"'"] password] transform=md5 to=hex])' | grep -oE 'H=[0-9a-f]{32}'; }
applied() { # applied <name> [role]: force a run and wait for it, true with res=ok. Before that wait until no
  # agent run is going any more (otherwise "agent already running", the forced run only comes by retry). Up to 3
  # attempts: if cm2 as the backup is synchronizing its mirror right now, the fetch of the agent from the primary
  # occasionally runs into a timeout ("no manager reachable", no report). With a role (after invrole) only a report with
  # this role counts: a late report of the previous run changes t as well, and the forced run did not come then (lab
  # 2026-11-28 and 2026-12-05, cm2 without ap).
  local vm t0 n e want="${2:-}"; case $1 in cm1) vm=1;; sw1) vm=2;; cm2) vm=3;; esac
  for n in 1 2 3; do
    waitfor "$vm" '[:len [/system/script/job/find where script="cfm-agent"]] = 0' 120
    t0=$(stat "$1" t); mgr "\$cfmPush host=$1 force=yes" >/dev/null
    e=$((SECONDS + 240))
    while [ $SECONDS -lt $e ]; do
      [ "$(statw "$1" t)" != "$t0" ] && { [ -z "$want" ] || [ "$(stat "$1" role)" = "$want" ]; } && { [ "$(stat "$1" res)" = ok ]; return; }
      sleep 1
    done
    echo "    ($1: no report${want:+ with role $want} after the push, attempt $n)"
  done
  return 1; }
# Internet for cm1 through ether1: the default route through the management gateway missing here leads nowhere, two half
# routes take precedence (objects made by hand, cfm does not touch them)
inet() { r 1 ':if ([:len [/ip/route/find where comment=e2e]] = 0) do={ /ip/route/add dst-address=0.0.0.0/1 gateway=10.0.2.2 comment=e2e; /ip/route/add dst-address=128.0.0.0/1 gateway=10.0.2.2 comment=e2e }' >/dev/null; }
sink() { python3 "$ROOT/tools/chr-lab/notify-sink.py" "$NP" "$NL" & npid=$!; sleep 1; }
nwait() { for _ in $(seq 1 30); do [ "$(grep -c "$1" "$NL")" -ge "${2:-1}" ] && return 0; sleep 1; done; return 1; }

s_1() {
step "1. Seed on cm1 + manager bootstrap"
SFTP_OPTS="-i $LAB/lab_key ${O[*]}" SSH_ASKPASS="$LAB/askpass" SSH_ASKPASS_REQUIRE=force \
  "$ROOT/tools/upload-seed.sh" admin@127.0.0.1 --port $((LABPORT+10)) --overlay "$PWD/seed" --seed-inventory --all-features >/dev/null && ok "seed uploaded" || bad "seed upload failed"
# clean="yes" (default): reset to an empty config, afterwards the bootstrap goes on by itself. post secures the access
# of the host through ether1 with a DHCP client (CHR usually creates it again itself after the reset, so only if it is
# missing).
sed -e 's/^:local uplink "ether1"/:local uplink "ether2"/' -e 's/^:local role "manager"/:local role "capsman,manager"/' \
    -e 's|^:local post ""|:local post ":if ([:len [/ip/dhcp-client/find where interface=ether1]] = 0) do={ /ip/dhcp-client/add interface=ether1 disabled=no }"|' \
    <(python3 "$ROOT/tools/i18n.py" expand --lang "$LANGX" "$ROOT/bootstrap/bootstrap-manager.rsc") > "$LAB/bm.rsc"
echo "put $LAB/bm.rsc bootstrap-manager.rsc" | put 1
out=$(timeout 90 ./lab.sh ssh 1 '/import bootstrap-manager.rsc verbose=no' 2>&1 | tr -d '\r')   # the session ends with the reset
echo "$out" | grep -q "$(txr "BST008|BST009")" && ok "Manager bootstrap stage 1: reset to empty config" || { bad "manager bootstrap stage 1"; echo "$out" | tail -5; }
sleep 15; waitssh 1
for _ in $(seq 1 60); do r 1 ':put [:len [/log/find where message~"^cfm-BST025 "]]' | tail -1 | grep -qx 1 && break; sleep 5; done
if r 1 ':put [:len [/log/find where message~"^cfm-BST025 "]]' | tail -1 | grep -qx 1; then ok "Manager bootstrap stage 2 after the reset"; else bad "manager bootstrap stage 2"; r 1 '/log/print where message~"^cfm-"' | tail -5; fi
expect 1 '[:len [/interface/bridge/find]] = 1 and [:len [/ip/dhcp-client/find where interface=ether1]] = 1 and [:len [/file/find where name~"bootstrap-(stufe|uebergabe)|cfm-uebergabe"]] = 0 and [:len [/system/scheduler/find where name~"^cfm-bootstrap"]] = 0 and [:len [/log/find where message~"^cfm-BST014 "]] = 1' "cm1: empty config with bootstrap (one bridge, DHCP client, post done, no markers and handover schedulers left)"
expect 1 '[:len [/log/find where message~"^cfm-BST021 "]] = 1' "cm1: bootstrap handed over to cfm after the reset (stage 3 as cfm)"
agentwait 1 1 cm1 && ok "cm1 applied v1" || bad "cm1 Apply v1"
nm=$(ls "$ROOT"/cfm/work/lib/mgr-*.rsc | wc -l)
expect 1 '[:len [/system/script/find where name~"^cfm-mgr-" and comment~"^cfm:sys:mgr-"]] = '"$nm" "cm1: $nm manager modules as scripts (taken over from the role)"
expect 1 '[:len [/file/find where name="cfm/dl/web/cfm-editor.js"]] = 1 and [:len [/file/find where name="cfm/dl/web/cfm-monitor.js"]] = 1' "cm1 (manager): code for the loader bookmark in cfm/dl/web/ (DT3.2)"
expect 1 '[/system/scheduler/get [find name="cfm-mgr-tick"] on-event] ~ "cfm-mgr-onb-tick" and [/system/scheduler/get [find name="cfm-mgr-onb-tick"] on-event] ~ "cfmTickBusy"' "cm1: the two manager ticks lock each other"
expect 1 '[:len [/ip/firewall/filter/find where comment~"^cfm:fwb" and action=accept and dst-port="67"]] = 1' "cm1: minimal firewall allows DHCP in the onboarding VLAN"
expect 1 '(([/ip/ssh/get]->"known-hosts-validation") != true)' "cm1: SSH client without host key check (on after the reset from 7.25, DS1.5)"
mgr '$cfmSecret key=user.netadmin value="Lab-Passw0rd!"; $cfmSecret key=psk.main value="lab-psk-12345"; $cfmSecret key=vaultpw value="vault-lab-pw"' >/dev/null
}

s_2() {
step "2. Device bootstrap sw1 + enroll"
mgr '$cfmBootstrap' >/dev/null
get 1 cfm/cfm-bootstrap.rsc "$LAB/bs.rsc"
sed -e 's|^:local ip ".*"|:local ip "192.168.10.21/24"|' -e 's/^:local uplink "ether1"/:local uplink "ether2"/' "$LAB/bs.rsc" > "$LAB/bs-sw1.rsc"
echo "put $LAB/bs-sw1.rsc cfm-bootstrap.rsc" | put 2
r 2 '/import cfm-bootstrap.rsc verbose=no' | grep -q "$(txr ONB001)" && ok "Bootstrap sw1" || bad "Bootstrap sw1"
mgr '$cfmEnroll name=sw1 ip=192.168.10.21 role=switch ring=0' | grep -q "Enrolled" && ok "Enroll sw1" || bad "Enroll sw1"
agentwait 2 1 sw1 && ok "sw1 applied v1" || bad "sw1 Apply v1"
expect 2 '[/interface/bridge/get bridge vlan-filtering]' "sw1: VLAN-Filtering aktiv"
expect 2 '[:len [/interface/bridge/vlan/find where comment="cfm:bv:119"]] = 1' "sw1: trunk carries VLAN 119"
expect 2 '[:len [/ip/address/find where address="192.168.10.21/24"]] = 1' "sw1: MGMT-IP"
expect 2 '[:len [/ip/firewall/filter/find where comment~"^cfm:fwb"]] = 10 and [/ip/firewall/filter/get [find where comment="cfm:fwb:09"] action] = "drop"' "sw1: minimal firewall IPv4 (10 rules, drop last)"
expect 2 '[:len [/ipv6/firewall/filter/find where comment~"^cfm:fw6"]] = 9 and [:len [/ipv6/firewall/filter/find where comment~"^cfm:fw6:" and chain="input" and action="drop" and dst-address="ff02::/16"]] = 1' "sw1: minimal firewall IPv6 (9 rules, link-scope multicast dropped silently)"
expect 2 '[/ip/neighbor/discovery-settings/get discover-interface-list] = "DISC" and [:len [/interface/list/member/find where list="DISC" and interface="ether2"]] = 1' "sw1: neighbor discovery on the bridge ports (list DISC)"
expect 2 '[/ip/service/get [:pick [find where name="reverse-proxy" and !dynamic] 0] disabled]' "sw1: service reverse-proxy off (open on 443 from the factory, TODO 30)"
r 2 '/system/script/add name=cfm-e2e-x source=":put 1"; /system/script/remove cfm-e2e-x; :log info "cfm-e2e-b"' >/dev/null
expect 2 '[:tostr [/system/logging/get [find where action="memory" and default and topics~"info"] topics]] = "info;!system" and [:len [/log/find where message="cfm-e2e-b"]] = 1 and [:len [/log/find where topics~"system" and message~"cfm-e2e-x"]] = 0' "sw1: RAM log without system,info, script,info arrives (DU3.2)"
expect 2 '(([/ip/ssh/get]->"known-hosts-validation") != true)' "sw1: SSH client without host key check (DS1.5)"
expect 2 '[:len [/file/find where name~"^cfm/dl/web"]] = 0' "sw1 (switch): no bookmark code (DT3.2)"
case "$(stat sw1 ros)" in *" ("*) ok "sw1: RouterOS version reported with channel (stays text on the manager, 7.25)";; *) bad "sw1: ros=$(stat sw1 ros)";; esac
}

s_3() {
step "3. Secret push & idempotence"
waitfor 2 '[/user/get [find name=netadmin] disabled] = false' 100   # by the tick of the manager
expect 2 '[/user/get [find name=netadmin] disabled] = false' "sw1: user netadmin enabled by secret push"
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
waitrun sw1 "$t0"
stat sw1 stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "second apply without changes (idempotent)" || bad "idempotence: $(stat sw1 stats)"
# Measurements of the apply (plan for 1.0, compactness): duration, RAM, size of the cfm files per device
out=$(mgr '$cfmPerf color=no' | grep "^sw1 ")
printf '%s' "$out" | grep -qE '[0-9]+\.[0-9] s +[0-9]+\.[0-9] s +[0-9]+/[0-9]+ MB +[1-9][0-9]+ KB$' && ok "\$cfmPerf: duration, RAM and cfm files of sw1" || bad "\$cfmPerf sw1: $out"
# Placeholder in the inventory (like devices of a site that are not adopted yet, TODO 28): stays until after step 13, so
# that release, trust, mirror, secret push and upgrade have to skip it
mgr '$cfmRegister name=ph1 serial=SERIAL-PH1 ip=192.168.10.98 role=switch ring=0' >/dev/null
out=$(mgr '$cfmPush')
echo "$out" | grep -q "$(txr MGR025 skip=" ph1")" && ! echo "$out" | grep -q "Push -> ph1" && echo "$out" | grep -q "Push -> sw1" && ok "push leaves out the placeholder (TODO 28)" || { bad "push to placeholder"; echo "$out" | tail -3; }
mgr '$cfmStatus' | grep "^ph1" | grep -q "$(txr "MGR025|MGR029")" && ok "\$cfmStatus: ph1 not adopted" || bad "\$cfmStatus without a note on ph1"
# Table headers (TODO 105): bold with ANSI in normal spelling, color=no without escapes (cfm-Editor)
out=$(mgr '$cfmStatus' | grep "$(tx MGR051) *$(tx MGR052)")
printf '%s' "$out" | grep -q $'^\e\[1m'"$STKOPF"$'\e\[0m$' && ok "\$cfmStatus: header bold, normal spelling" || { bad "header bold"; printf '%s\n' "$out" | cat -A; }
# Version of the framework (DG1.5): upload-seed.sh appends the Git state, $cfmStatus shows it in the first line
mgr '$cfmStatus color=no' | grep -qE '^Framework [0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)? \([^)]+\)   Releases: latest v' && ok "\$cfmStatus: framework version with Git state" || { bad "Version in \$cfmStatus"; mgr '$cfmStatus color=no' | head -2; }
out=$(mgr '$cfmStatus color=no' | grep "$(tx MGR051) *$(tx MGR052)")
printf '%s' "$out" | grep -q "^$STKOPF\$" && ok "\$cfmStatus color=no: header without escapes" || { bad "header color=no"; printf '%s\n' "$out" | cat -A; }
out=$(mgr '$cfmTlsStatus color=no' | head -1)
exp=$(python3 -c 'import sys; a = sys.argv[1:]; print(a[0].ljust(12) + "Name".ljust(28) + a[1].ljust(6) + a[2].ljust(9) + a[3])' "$(tx TLS026)" "$(tx TLS027)" "$(tx TLS028)" "$(tx TLS029)")
[ "$out" = "$exp" ] && ok "header with umlaut: width in characters (\$cfmTlsStatus)" || { bad "header umlaut"; printf '%s\n' "$out" | cat -A; }
mgr ':put ("SP=" . [$cfmSecretPush])' >/dev/null
expect 1 '[:len [/log/find where message~"^cfm-SEC0(05|16) .*ph1"]] = 0' "secret push without a warning about the placeholder"
# Agent by hand from an admin session (TODO 35): clear message instead of only "no manager reachable"
for _ in 1 2 3; do out=$(r 2 '/system script run cfm-agent'); echo "$out" | grep -q "$(txr "APL013|ONB054")" || break; sleep 35; done
echo "$out" | grep -q "$(txr APL020 ow="admin")" && ok "agent from an admin session: clear message" || { bad "Agent als admin: $(echo "$out" | tail -1)"; }
}

s_4() {
step "4. Remove a VLAN -> reconciler cleans up"
mgr ':local f [/file/find name="cfm/work/vlans.rsc"]; /file/set $f contents=[:pick [/file/get $f contents] 0 [:find [/file/get $f contents] ":for i from=101"]]; :global cfmRelease; $cfmRelease msg=" ohne 101-119"' >/dev/null
agentwait 2 2 sw1 && ok "sw1 applied v2" || bad "sw1 Apply v2"
expect 2 '[:len [/interface/bridge/vlan/find where comment~"^cfm:bv:1[01][0-9]\$"]] = 0' "sw1: VLANs 101-119 removed"
}

s_5() {
step "5. Audit: show and mark a hand-made object"
r 2 '/ip/dns/static/add name=hand.lan address=192.168.10.99' >/dev/null
mgr '$cfmAudit host=sw1' | grep -q "hand.lan" && ok "audit shows hand.lan" || bad "Audit report"
# $cfmLoadData imports lib/lib.rsc: the manager command $cfmAudit has to survive that
r 1 '/system script run cfm-mgr; :global cfmLoadData; $cfmLoadData; :global cfmAudit; $cfmAudit host=sw1' | grep -q "hand.lan" && ok "audit after \$cfmLoadData (no name conflict with lib.rsc)" || bad "audit after \$cfmLoadData returns nothing"
mgr '$cfmAudit host=sw1' | grep -qE "/user name=admin|action=cfmremote" && bad "audit reports objects managed by base (admin, syslog)" || ok "audit without false alarms (admin, syslog)"
ref=$(mgr '$cfmAudit host=sw1' | grep "hand.lan" | awk '{print $1}')
mgr "\$cfmAudit host=sw1 op=mark sel=$ref" >/dev/null
expect 2 '[/ip/dns/static/get [find name=hand.lan] comment] ~ "^cfm-override"' "Audit mark -> cfm-override"
# purge of a VLAN interface including its address: dynamic follow-up objects (bridge VLAN, connected route) disappear
# along with it, without error lines (found 2026-10-17)
r 2 '/interface/vlan/add name=hand99 interface=bridge vlan-id=99; /ip/address/add address=192.168.99.1/24 interface=hand99' >/dev/null
sleep 2
sel=$(mgr '$cfmAudit host=sw1' | grep -E "^A[0-9]+ .*(name|interface)=hand99" | awk '{print $1}' | paste -sd, -)
out=$(mgr "\$cfmAudit host=sw1 op=purge sel=$sel")
# the address is then left with interface=*N; follow-up objects that had disappeared used to show up as a line without
# fields (and shifted the numbers)
[ "$(echo "$out" | grep -c "$(txr APL066)")" = 2 ] && ! echo "$out" | grep -qE "$(txe 'APL019|APL067')|^A[0-9]+ /[a-z0-9/-]+ *$" && ok "audit purge ($sel): VLAN interface removed with its address, no errors" || { bad "Audit purge ($sel)"; echo "$out" | tail -6; }
expect 2 '[:len [/interface/vlan/find where name=hand99]] = 0 and [:len [/ip/address/find where address="192.168.99.1/24"]] = 0 and [:len [/ip/dns/static/find where name=hand.lan]] = 1' "sw1: hand99 and address gone, marked hand.lan stays"
}

s_6() {
step "6. Dry run (\$cfmPlan): shows changes, applies nothing"
mgr ':global e2eV [/file/get [/file/find name="cfm/work/vlans.rsc"] contents]; /file/set [/file/find name="cfm/work/vlans.rsc"] contents=($e2eV . ":set (\$cfmVlans->\"99\") {\"name\"=\"PLAN\";\"zone\"=\"lan\"}\n")' >/dev/null
v0=$(stat sw1 v)
out=$(mgr '$cfmPlan host=sw1')
echo "$out" | grep -q "bv:99" && ok "plan shows the new bridge VLAN 99" || { bad "plan without bv:99"; echo "$out" | tail -5; }
echo "$out" | grep -q "# Plan sw1" && ok "plan summary from the device" || bad "no plan summary"
expect 2 '[:len [/interface/bridge/vlan/find where comment="cfm:bv:99"]] = 0' "sw1: dry run applied nothing"
[ "$(stat sw1 v)" = "$v0" ] && ok "sw1: version unchanged (v$v0)" || bad "sw1: version changed after the dry run (v$(stat sw1 v), before v$v0)"
# second dry run right after it: plan/ is emptied and written anew ("no such item" on hardware)
out=$(mgr '$cfmPlan host=sw1; $cfmPlan host=sw1')
[ "$(echo "$out" | grep -c '# Plan sw1')" = 2 ] && ! echo "$out" | grep -q "no such item" && ok "two dry runs right after each other" || { bad "two dry runs in a row"; echo "$out" | grep -E "no such|Plan sw1" | head -3; }
mgr ':global e2eV; /file/set [/file/find name="cfm/work/vlans.rsc"] contents=$e2eV' >/dev/null
# Trying out a rebuild (from=, role=): state from cfm/umzug/, role router only for this dry run
mgr ':global cfmWrite; :foreach f in=[/file/find where name~"^cfm/work/" and type!="directory"] do={ :local n [/file/get $f name]; $cfmWrite ("cfm/umzug/" . [:pick $n 9 [:len $n]]) [/file/get $f contents] }; :global e2eV [/file/get [/file/find name="cfm/umzug/vlans.rsc"] contents]; /file/set [/file/find name="cfm/umzug/vlans.rsc"] contents=($e2eV . ":set (\$cfmVlans->\"98\") {\"name\"=\"UMZUG\";\"zone\"=\"lan\";\"dhcp\"=\"100-199\"}\n")' >/dev/null
out=$(mgr '$cfmPlan host=sw1 from=umzug role=switch,router')
# VLAN 98 with DHCP: VRRP interface and DHCP server do not exist in the dry run yet (router.rsc queried the VRRP state
# and stopped, found in the dry run of the router move 2026-10-11)
echo "$out" | grep -q "$(txr SHW067 b="cfm" src="umzug" rr="switch,router")" && echo "$out" | grep -q "bv:98" && echo "$out" | grep -q "il:Z-" && echo "$out" | grep -q "vrrp:98" && echo "$out" | grep -q "dhcp:98" && ! echo "$out" | grep -qE "$(txe 'APL019|APL067')" && ok "dry run from cfm/umzug/ with role router (VLAN 98 with VRRP and DHCP, zone lists, without errors)" || { bad "Probelauf from=/role="; echo "$out" | tail -6; }
expect 1 '[:typeof [:find [/file/get [/file/find name="cfm/work/vlans.rsc"] contents] "UMZUG"]] = "nil"' "work/ stays unchanged during the dry run from cfm/umzug/"
[ "$(stat sw1 v)" = "$v0" ] && expect 2 '[:len [/interface/list/find where comment~"^cfm:il:Z-"]] = 0' "sw1: dry run with role=router applied nothing" || bad "sw1: version changed after the dry run (v$(stat sw1 v), before v$v0)"
out=$(mgr ':onerror e in={ $cfmPlan host=sw1 from=work } do={ :put ("ERR " . $e) }')
echo "$out" | grep -q "ERR from=work" && ok "from=work refused (only own directories)" || { bad "from=work not refused"; echo "$out" | tail -2; }
mgr ':foreach f in=[/file/find where name~"^cfm/umzug"] do={ :onerror e in={ /file/remove $f } do={} }' >/dev/null
# Limit of the report size (TODO 6): /file/set writes 61,439 bytes at most. 1000 MikroTik update hosts in the host file
# result in a plan of ~74 KB with role router - the agent cuts it at a line end, the total counts everything
mgr ':global e2eH [/file/get [/file/find name="cfm/work/hosts/sw1.rsc"] contents]; /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=($e2eH . ":local a ({}); :for i from=1 to=1000 do={ :set a (\$a, (\"e2e-plan-grenze-\" . \$i . \".beispiel.invalid\")) }; :set (\$cfmG->\"onboard\"->\"mtHosts\") \$a\n")' >/dev/null
out=$(mgr '$cfmPlan host=sw1 role=switch,router')
echo "$out" | grep -q "$(txr APL016 n='[0-9]*')" && echo "$out" | grep -Eq "# Plan sw1 .*add=1[0-9]{3}" && ! echo "$out" | grep -q "$(txr "SHW050|SHW051")" && ok "dry run over 60 KB: cut at a line boundary, summary with all entries (TODO 6)" || { bad "dry run over 60 KB"; echo "$out" | grep -E "gekuerzt|# Plan|Antwort|FEHLER" | head -4; }
expect 1 '[/file/get [/file/find name="cfm/state/sw1/plan.txt"] size] < 61440 and [:len [/file/get [/file/find name="cfm/state/sw1/plan.txt"] contents]] > 50000' "plan file on the manager under 60 KB and readable"
mgr ':global e2eH; /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=$e2eH' >/dev/null
# Host names regardless of the case (TODO 77): central search $cfmHostName, collision in the check
out=$(mgr ':global cfmHostName; :put ("H=" . [$cfmHostName "Sw1"] . "/" . [$cfmHostName "cm1"] . "/" . [$cfmHostName "xx9"] . "/[" . [$cfmHostName ""] . "]")')
echo "$out" | grep -qF "H=sw1/cm1/xx9/[]" && ok "\$cfmHostName: Sw1 -> sw1, exact stays, unknown unchanged, empty stays empty" || { bad "\$cfmHostName"; echo "$out" | tail -2; }
out=$(mgr '$cfmPlan host=SW1')
echo "$out" | grep -q "# Plan sw1" && ! echo "$out" | grep -q "cfm-MGR031" && ok "\$cfmPlan host=SW1 runs as sw1" || { bad "\$cfmPlan host=SW1"; echo "$out" | tail -3; }
out=$(mgr '$cfmShow host=Sw1; :onerror e in={ $cfmAudit host=SW1 } do={ :put ("ERR " . $e) }; $cfmPush host=SW1')
echo "$out" | grep -q "^Ports" && ! echo "$out" | grep -q "ERR" && echo "$out" | grep -q "Push -> sw1" && ok "\$cfmShow/\$cfmAudit/\$cfmPush with a differently written name" || { bad "Show/Audit/Push host=SW1"; echo "$out" | grep -E "ERR|Push|unbekannt" | head -3; }
out=$(mgr ':global e2eI [/file/get [/file/find name="cfm/meta/inventory.rsc"] contents]; /file/set [/file/find name="cfm/meta/inventory.rsc"] contents=($e2eI . ":set (\$cfmInv->\"SW1\") {\"serial\"=\"SERIAL-E2E\";\"role\"=\"switch\";\"ring\"=2;\"ip\"=\"192.168.10.99\"}\n"); :global cfmCheck; :foreach e in=([$cfmCheck]->"err") do={ :put ("ERR " . $e) }; /file/set [/file/find name="cfm/meta/inventory.rsc"] contents=$e2eI')
echo "$out" | grep -qE "ERR cfm-CHK140 .*(SW1.*sw1|sw1.*SW1)" && ok "check: sw1 and SW1 in the inventory refused" || { bad "collision sw1/SW1 not detected"; echo "$out" | grep ERR | head -3; }
expect 1 '[:typeof [:find [/file/get [/file/find name="cfm/meta/inventory.rsc"] contents] "SERIAL-E2E"]] = "nil"' "inventory restored after the collision test"

# The serial number comes from the device, the manager executes inventory.rsc (DS1.3.1): values escaped, an unreadable
# inventory is never overwritten
out=$(mgr ':global cfmInvLoad; :global cfmInvSave; :global e2eI [/file/get "cfm/meta/inventory.rsc" contents]; :local i [$cfmInvLoad]; :set ($i->"evil") ({"serial"="x\"}; :global e2ePwn 1; :put {\"\$a";"role"="switch";"ring"=2;"ip"="192.168.10.97"}); $cfmInvSave $i; :global e2ePwn; :local j [$cfmInvLoad]; :put ("INJ=" . [:len ($j->"evil"->"serial")] . "/" . [:typeof $e2ePwn] . "/" . ([:len $j] - [:len $i])); /file/set "cfm/meta/inventory.rsc" contents=":global cfmInv {broken"; :local k [$cfmInvLoad]; :onerror e in={ $cfmInvSave $k; :put "INV=written" } do={ :put ("INV=" . $e) }; /file/set "cfm/meta/inventory.rsc" contents=$e2eI; :onerror e in={ :global cfmRegister; $cfmRegister name=evil serial=("a b\"") ip=192.168.10.97 } do={ :put ("REG=" . $e) }')
echo "$out" | grep -q "^INJ=32/nothing/0" && echo "$out" | grep -q "^INV=cfm-MGR070" && echo "$out" | grep -q "^REG=cfm-ONB137" && ok "inventory: values escaped, unreadable file not overwritten, serial number checked (DS1.3.1)" || { bad "inventory hardening"; echo "$out" | tail -4; }
}

s_7() {
step "7. Broken version -> check stops, with force: rollback + bad"
# an unknown service name and a duplicate port (www-ssl and reverse-proxy on 443) are errors (TODO 30)
out=$(mgr ':global e2eG [/file/get [/file/find name="cfm/work/global.rsc"] contents]; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG . ":set (\$cfmG->\"services\"->\"http\") 80\n:set (\$cfmG->\"services\"->\"www-ssl\") 443\n:set (\$cfmG->\"services\"->\"reverse-proxy\") 443\n"); :global cfmCheck; :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eG')
echo "$out" | grep -q "ERR cfm-CHK128.*http" && echo "$out" | grep -q "ERR cfm-CHK129.*443" && ok "\$cfmCheck: unknown service and duplicate port" || { bad "\$cfmCheck services"; echo "$out" | tail -3; }
# TODO 83: $cfmCheck without :put prints errors and summary itself, quiet=yes only the result
out=$(mgr ':global e2eG [/file/get [/file/find name="cfm/work/global.rsc"] contents]; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG . ":set (\$cfmG->\"services\"->\"http\") 80\n"); :global cfmCheck; $cfmCheck; :local q [$cfmCheck quiet=yes]; :put ("Q=" . [:len ($q->"err")]); /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eG')
echo "$out" | grep -q "^${FEHLER}cfm-CHK128.*http" && echo "$out" | grep -qE "^$(txe CHK065 err="1" warn="[0-9]+")" && [ "$(echo "$out" | grep -c "^$(txr CHK065)")" = 1 ] && echo "$out" | grep -q "^Q=1" && ok "\$cfmCheck in the terminal: errors and summary, quiet=yes silent (TODO 83)" || { bad "output of \$cfmCheck"; echo "$out" | tail -4; }
out=$(mgr ':local f [/file/find name="cfm/work/hosts/sw1.rsc"]; /file/set $f contents=":global cfmHost {\"ports\"={\"ether2\"=\"gibtsnicht\"}}"; :global cfmRelease; $cfmRelease msg=" kaputt"')
echo "$out" | grep -q "$(txr CHK068 sp="gibtsnicht")" && ok "content check stops the release" || { bad "check did not stop"; echo "$out" | tail -3; }
mgr '$cfmRelease msg=" kaputt" force=yes' >/dev/null
for _ in $(seq 1 60); do [ "$(statw sw1 bad)" = 3 ] && break; sleep 2; done
if [ "$(stat sw1 bad)" = 3 ]; then ok "v3 reported as bad ($(stat sw1 res | cut -c1-60))"; else bad "Rollback/bad: $(stat sw1 res)"; diag step7; fi
waitssh 2; sleep 20
expect 2 '[:len [/ip/address/find where address="192.168.10.21/24"]] = 1' "sw1 configured reachable after the rollback"
mgr '$cfmStatus' | grep "^sw1" | grep -q "bad v3" && ok "\$cfmStatus shows bad v3 (newer than LIVE)" || bad "\$cfmStatus without bad v3"
mgr '$cfmRollback ver=2 all=yes' >/dev/null
# force on a version marked as bad that works now: bad is gone afterwards (found 2026-10-28) - v4 as bad by hand
agentwait 2 4 sw1 || bad "sw1 Apply v4 (Rollback)"
r 2 ':local f "cfm/state.json"; :local s [:deserialize from=json [/file/get $f contents]]; :set ($s->"bad") 4; /file/set $f contents=[:serialize to=json $s]' >/dev/null
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
waitrun sw1 "$t0"
[ "$(stat sw1 res)" = ok ] && [ -z "$(stat sw1 bad)" ] && ! mgr '$cfmStatus' | grep "^sw1" | grep -q "bad v" && ok "force on bad v4: applied, bad cleared" || bad "force after bad: res=$(stat sw1 res) bad=$(stat sw1 bad)"
# restore bad v3: step 11 needs it (the archive keeps reported bad versions)
r 2 ':local f "cfm/state.json"; :local s [:deserialize from=json [/file/get $f contents]]; :set ($s->"bad") 3; /file/set $f contents=[:serialize to=json $s]' >/dev/null
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
waitrun sw1 "$t0"
[ "$(stat sw1 bad)" = 3 ] || bad "sw1: bad v3 not restored ($(stat sw1 bad))"
}

s_8() {
step "8. Backup manager cm2"
echo "put $LAB/bs.rsc cfm-bootstrap.rsc" | put 3
sed -e 's|^:local ip ".*"|:local ip "192.168.10.3/24"|' -e 's/^:local uplink "ether1"/:local uplink "ether2"/' "$LAB/bs.rsc" > "$LAB/bs-cm2.rsc"
echo "put $LAB/bs-cm2.rsc cfm-bootstrap.rsc" | put 3
r 3 '/import cfm-bootstrap.rsc verbose=no' >/dev/null
mgr '$cfmEnroll name=cm2 ip=192.168.10.3 role=manager-backup ring=0' | grep -q Enrolled && ok "Enroll cm2" || bad "Enroll cm2"
agentwait 3 4 cm2 && ok "cm2 applied v4" || bad "cm2 Apply"
expect 3 '[:tostr [/interface/wifi/capsman/get enabled]] ~ "no|false"' "cm2: no CAPsMAN (backup without CAPsMAN, DW1.5)"
expect 3 '[:len [/tool/netwatch/find where comment~"^cfm:nw:primary"]] = 0' "cm2: no netwatch takeover any more (DW1.5)"
expect 2 '[:len [/ip/firewall/filter/find where comment~"^cfm:fwb" and action=drop and src-address="0.0.0.0" and dst-port="67"]] = 1' "sw1: DHCP discover with source 0.0.0.0 dropped silently (DR2.5.1)"
expect 3 '[:tostr [/interface/bridge/get bridge protocol-mode]] = "none"' "cm2: bridge without RSTP (stp=none)"
expect 2 '[:tostr [/interface/bridge/get bridge protocol-mode]] = "rstp"' "sw1: bridge still with RSTP"
expect 1 '[:tostr [/interface/wifi/capsman/get enabled]] ~ "yes|true"' "cm1: CAPsMAN active"
expect 1 '[:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov"]] >= 2' "cm1: provisioning rules rendered"
}

s_9() {
step "9. Role router on sw1 (via the real agent path)"
# Existing VLAN interface with a foreign name (TODO 56): GAST with VID 40 and the later router address .251 (routerId 1)
# - the role takes it over by bridge + VLAN ID and renames it instead of creating a second one
r 2 '/interface/vlan/add name=GAST interface=bridge vlan-id=40; /ip/address/add address=192.168.40.251/24 interface=GAST' >/dev/null
out=$(mgr '$cfmPlan host=sw1 role=switch,router')
echo "$out" | grep -q "$(txr APL060 m="/interface/vlan" k="vlan:40.*")" && ! echo "$out" | grep -q "$(txr APL061 m="/interface/vlan" k="vlan:40")" && ok "dry run: existing VLAN interface GAST (VID 40) is taken over" || { bad "dry run without taking over GAST"; echo "$out" | grep "vlan:40" | head -3; }
# sw1 specifically (the placeholder ph1 from step 3 comes before it alphabetically and has "switch" as well)
mgr ':global cfmInvLoad; :global cfmInvSave; :local i [$cfmInvLoad]; :set ($i->"sw1"->"role") "switch,router"; $cfmInvSave $i; :global cfmManifests; $cfmManifests' >/dev/null
mgr '$cfmPush host=sw1' >/dev/null
for _ in $(seq 1 60); do [ "$(statw sw1 role)" = "switch,router" ] && [ "$(stat sw1 res)" = ok ] && break; sleep 2; done
[ "$(stat sw1 role)" = "switch,router" ] && [ "$(stat sw1 res)" = ok ] && ok "sw1 applied as switch,router" || bad "router apply: $(stat sw1 role) $(stat sw1 res)"
expect 2 '[:len [/ip/firewall/filter/find where comment~"^cfm:fw"]] > 15' "sw1: zone firewall block"
expect 2 '[:len [/interface/vrrp/find where comment~"^cfm:vrrp"]] >= 4' "sw1: VRRP per VLAN"
expect 2 '[:len [/ip/dhcp-server/find where comment~"^cfm:dhcp"]] = 2' "sw1: DHCP for IoT + guest"
expect 2 '[:len [/interface/vlan/find where vlan-id=40]] = 1 and [/interface/vlan/get [find where vlan-id=40] name] = "vlan40" and [/interface/vlan/get [find where vlan-id=40] comment] ~ "^cfm:vlan:40"' "sw1: GAST taken over as vlan40, no second VLAN interface (TODO 56)"
expect 2 '[:len [/ip/address/find where address="192.168.40.251/24" and interface="vlan40" and comment~"^cfm:ip:40"]] = 1' "sw1: address of the taken-over interface stays (ip:40)"
expect 2 '[:len [/ip/firewall/filter/find where comment~"^cfm:fwb"]] = 0' "sw1: minimal firewall replaced by the router firewall"
# NAT per policy target (DR2.3): sample policy mgmt/lan/iot/onboard with *, guests by host file wan@10.0.2.99. The allow
# list iot-cloud has two address lists (with and without ports, DP3.1) - one NAT rule each
expect 2 '[:len [/ip/firewall/nat/find where comment~"^cfm:nat" and action="masquerade"]] = 5' "sw1: masquerade only for marked destinations (5)"
expect 2 '[:len [/ip/firewall/nat/find where comment~"^cfm:nat" and action="src-nat" and src-address-list="cfm-z-guest"]] = 1 and [:tostr [/ip/firewall/nat/get [find where comment~"^cfm:nat" and action="src-nat"] to-addresses]] = "10.0.2.99"' "sw1: fixed NAT address for guests (wan@)"
expect 2 '[:len [/ip/address/find where address="10.0.2.99/32" and interface="ether1" and comment~"^cfm:"]] = 1' "sw1: NAT address on the WAN"
expect 2 '[:len [/ip/firewall/address-list/find where list="cfm-z-guest" and address="192.168.40.0/24"]] = 1' "sw1: source network list of the NAT zone"
# Allow list (DR2.4) and DNS redirect for zones without internet (iot, onboard: udp+tcp each)
expect 2 '[:len [/ip/firewall/filter/find where comment~"^cfm:fw" and dst-address-list="cfm-allow-iot-cloud"]] = 1 and [:len [/ip/firewall/address-list/find where list="cfm-allow-iot-cloud" and comment~"^cfm:"]] = 2' "sw1: allow list as policy target"
# Entry with ports (DP3.1): list of its own, rule only for tcp 443 and 8883
expect 2 '[:len [/ip/firewall/address-list/find where list="cfm-allow-iot-cloud-tcp443_8883" and address=203.0.113.20]] = 1 and [:len [/ip/firewall/filter/find where comment~"^cfm:fw" and dst-address-list="cfm-allow-iot-cloud-tcp443_8883" and protocol="tcp" and dst-port="443,8883"]] = 1' "sw1: allow rule with ports (own list, tcp 443,8883)"
expect 2 '[:len [/ip/firewall/nat/find where comment~"^cfm:nat" and action="redirect" and dst-port="53"]] = 4' "sw1: DNS redirect for zones without internet"
# NTP of the routers (TODO 59): WAN by DHCP without dns -> pool.ntp.org, plus the NTP server of the DHCP answer
expect 2 '[:tostr [/system/ntp/client/get servers]] = "0.pool.ntp.org;1.pool.ntp.org" and [/ip/dhcp-client/get [find where comment="cfm:dc:wan"] use-peer-ntp]' "sw1: NTP without wan.dns from pool.ntp.org, plus the DHCP server (use-peer-ntp)"
# A new VRRP master only switches DHCP on after 5 s (DR1.5) - before that the second apply set it
waitfor 2 '[:len [/ip/dhcp-server/find where disabled and comment~"^cfm:"]] = 0' 30
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
waitrun sw1 "$t0"
stat sw1 stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "router role idempotent" || bad "Router idempotent: $(stat sw1 stats)"
# Static leases and DNS names (DN1.1), $cfmDiff and $cfmShow (DU1.2)
mgr ':global e2eL [/file/get [/file/find name="cfm/work/leases.rsc"] contents]; /file/set [/file/find name="cfm/work/leases.rsc"] contents=($e2eL . ":set (\$cfmLeases->\"30\") {\"drucker\"={\"mac\"=\"02:00:00:00:00:aa\";\"ip\"=20}}\n")' >/dev/null
# dhcpGw (DN1.2): clients in VLAN 30 get .5 as their gateway, DNS stays the router (.1); plus NTP redirect (DN2.2) and
# bandwidth limit for the guests (DR2.7)
mgr ':local f [/file/find name="cfm/work/vlans.rsc"]; /file/set $f contents=([/file/get $f contents] . ":set (\$cfmVlans->\"30\"->\"dhcpGw\") 5\n:set (\$cfmVlans->\"30\"->\"ntp\") \"redirect\"\n:set (\$cfmVlans->\"40\"->\"limit\") \"50M/10M\"\n:set (\$cfmVlans->\"40\"->\"limitClient\") \"10M/1500k\"\n")' >/dev/null
out=$(mgr '$cfmDiff')
echo "$out" | grep -q "$(txr SHW036): leases.rsc" && echo "$out" | grep -q "$(txr SHW038)" && echo "$out" | grep -qF '+ :set ($cfmLeases->"30")' && ok "\$cfmDiff: work/ against the last release with the new line" || { bad "\$cfmDiff work/"; echo "$out" | tail -8; }
rv=$(mgr '$cfmRelease msg=" Lease" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && ok "sw1 applied v$rv (lease)" || bad "sw1 Apply v$rv"
expect 2 '[:len [/ip/dhcp-server/lease/find where comment="cfm:lease:30:drucker" and mac-address="02:00:00:00:00:AA" and address="192.168.30.20" and server="dhcp30"]] = 1' "sw1: static lease (MAC in upper case, address from the host part)"
expect 2 '[/ip/dhcp-server/network/get [find where comment="cfm:dn:30"] gateway] = "192.168.30.5" and [/ip/dhcp-server/network/get [find where comment="cfm:dn:30"] dns-server] = "192.168.30.1"' "sw1: dhcpGw - clients in VLAN 30 with gateway .5, DNS still the router (DN1.2)"
expect 2 '[:len [/ip/firewall/nat/find where comment~"^cfm:nat" and action="redirect" and protocol="udp" and dst-port="123" and to-ports="123" and src-address="192.168.30.0/24" and dst-address-type="!local"]] = 1 and [:len [/ip/firewall/nat/find where comment~"^cfm:nat" and dst-port="123"]] = 1' "sw1: NTP redirect only for VLAN 30 (DN2.2)"
# Bandwidth limit (DR2.7): simple queue with max-limit upload/download in RouterOS notation, PCQ types per direction
# (without comment, key = name), fasttrack exception for the network before the fasttrack rule
expect 2 '[:len [/queue/simple/find where comment~"^cfm:q:40" and name="vlan40" and max-limit="10M/50M" and queue="cfm-pcq40-up/cfm-pcq40-down"]] = 1 and [:len [/queue/simple/find]] = 1' "sw1: simple queue for VLAN 40 (limit 50M/10M)"
expect 2 '[/queue/type/get [find name="cfm-pcq40-down"] pcq-rate] = 10000000 and [/queue/type/get [find name="cfm-pcq40-down"] pcq-classifier] = "dst-address" and [/queue/type/get [find name="cfm-pcq40-up"] pcq-rate] = 1500000 and [/queue/type/get [find name="cfm-pcq40-up"] pcq-classifier] = "src-address"' "sw1: PCQ types per client (10M/1500k)"
r 2 ':local l [/ip/firewall/filter/find where chain="forward" and comment~"^cfm:fw"]; :local f [:find $l [:pick [/ip/firewall/filter/find where comment~"^cfm:fw" and action="fasttrack-connection"] 0]]; :local s [:find $l [:pick [/ip/firewall/filter/find where comment~"^cfm:fw" and action="accept" and src-address="192.168.40.0/24"] 0]]; :local d [:find $l [:pick [/ip/firewall/filter/find where comment~"^cfm:fw" and action="accept" and dst-address="192.168.40.0/24"] 0]]; :put ("FT " . ($s < $f and $d < $f) . " " . [:len [/ip/firewall/filter/find where comment~"^cfm:fw" and (src-address~"^192.168" or dst-address~"^192.168")]])' | grep -q "FT true 2" && ok "sw1: VLAN 40 exempted before the fasttrack rule (one rule per direction)" || bad "sw1: fasttrack exemption VLAN 40"
expect 2 '[:len [/ip/dns/static/find where name="drucker.internal" and address="192.168.30.20"]] = 1 and [:len [/ip/dns/static/find where name="sw1.internal" and address="192.168.10.21"]] = 1 and [:len [/ip/dns/static/find where name="cm1.internal"]] = 1' "sw1: DNS names for lease and devices (.internal)"
# TODO 118: name before the comment (Home Assistant takes the text before "#"), nothing left with the old "cfm:dns:"
expect 2 '[/ip/dns/static/get [find where name="drucker.internal"] comment] = "drucker#cfm:dns:drucker" and [:len [/ip/dns/static/find where comment~"^cfm:dns:"]] = 0' "sw1: DNS comment <host>#cfm:dns:<host> (TODO 118)"
mgr '$cfmAudit host=sw1' | grep -q "drucker.internal" && bad "\$cfmAudit reports <host>#cfm:dns: entries as unmanaged" || ok "\$cfmAudit: <host>#cfm:dns: entries count as cfm's own"
mgr '$cfmDiff' | grep -q "$(txr SHW037)" && ok "\$cfmDiff after the release: no differences" || bad "\$cfmDiff after the release"
out=$(mgr "\$cfmDiff ver=$((rv-1)) to=$rv")
echo "$out" | grep -q "$(txr SHW036): leases.rsc" && ok "\$cfmDiff between two releases" || { bad "\$cfmDiff ver/to"; echo "$out" | tail -5; }
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
waitrun sw1 "$t0"
stat sw1 stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "leases, DNS names and limit idempotent" || bad "Leases idempotent: $(stat sw1 stats)"
# Removing the limit (DR2.7), in the dry run: without limitClient the PCQ types go away, without limit also queue and
# exception
mgr ':global e2eV4 [/file/get [/file/find name="cfm/work/vlans.rsc"] contents]; /file/set [/file/find name="cfm/work/vlans.rsc"] contents=($e2eV4 . ":set (\$cfmVlans->\"40\"->\"limitClient\")\n")' >/dev/null
out=$(mgr '$cfmPlan host=sw1')
echo "$out" | grep -q "$(txr APL064 m="/queue/type" k="cfm-pcq40-down.*")" && echo "$out" | grep -q "$(txr APL064 m="/queue/type" k="cfm-pcq40-up.*")" && echo "$out" | grep -q "$(txr APL062 m="/queue/simple" k="q" s="40: queue=pcq-upload-default/pcq-download-default.*")" && ok "dry run without limitClient: default PCQ, own types removed" || { bad "dry run without limitClient"; echo "$out" | grep -E "queue|Plan sw1"; }
mgr ':global e2eV4; /file/set [/file/find name="cfm/work/vlans.rsc"] contents=($e2eV4 . ":set (\$cfmVlans->\"40\"->\"limitClient\")\n:set (\$cfmVlans->\"40\"->\"limit\")\n")' >/dev/null
out=$(mgr '$cfmPlan host=sw1')
echo "$out" | grep -q "$(txr APL064 m="/queue/simple" k="q:40.*")" && echo "$out" | grep -q "cfm-APL051.*/ip/firewall/filter.*fw" && ok "dry run without limit: queue removed, firewall block without exemption" || { bad "dry run without limit"; echo "$out" | grep -E "queue|fw|Plan sw1"; }
mgr ':global e2eV4; /file/set [/file/find name="cfm/work/vlans.rsc"] contents=$e2eV4' >/dev/null
# Rename a lease (same MAC and address): taken over, the old key must not be removed as orphaned - it is the same object
# (found 2026-10-18: lease missing until the second apply)
mgr ':global e2eL3 [/file/get [/file/find name="cfm/work/leases.rsc"] contents]; /file/set [/file/find name="cfm/work/leases.rsc"] contents=($e2eL3 . ":set (\$cfmLeases->\"30\") {\"drucker-neu\"={\"mac\"=\"02:00:00:00:00:aa\";\"ip\"=20}}\n")' >/dev/null
out=$(mgr '$cfmPlan host=sw1')
echo "$out" | grep -q "$(txr APL060 m="/ip/dhcp-server/lease" k="lease:30:drucker-neu")" && ! echo "$out" | grep -q "$(txr APL064 m="/ip/dhcp-server/lease" k="lease:30:drucker.*")" && ok "lease renamed: taken over, not removed at the same time" || { bad "rename lease"; echo "$out" | grep -E "lease:30|Plan sw1"; }
mgr ':global e2eL3; /file/set [/file/find name="cfm/work/leases.rsc"] contents=$e2eL3' >/dev/null
# Duration as text (transition-time of the steering profiles returns 1m30s for 90s)
mgr ':global cfmSame; :put ("S=" . [$cfmSame "1m30s" "90s"] . "/" . [$cfmSame "1m30s" "80s"] . "/" . [$cfmSame "10d" "1w3d"])' | grep -q "S=true/false/true" && ok "\$cfmSame: duration as text (1m30s = 90s)" || bad "\$cfmSame duration: $(mgr ':global cfmSame; :put ("S=" . [$cfmSame "1m30s" "90s"])' | tail -1)"
mgr ':global cfmSame; :put ("U=" . [$cfmSame [:tonum 4294967295] "unlimited"] . "/" . [$cfmSame [:tonum 3] "unlimited"])' | grep -q "U=true/false" && ok "\$cfmSame: unlimited = 4294967295 (Steering count)" || bad "\$cfmSame unlimited: $(mgr ':global cfmSame; :put ("U=" . [$cfmSame [:tonum 4294967295] "unlimited"])' | tail -1)"
out=$(mgr '$cfmShow host=sw1')
echo "$out" | grep -q "^Ports" && echo "$out" | grep -q "ether2 .*trunk" && echo "$out" | grep -q "drucker" && echo "$out" | grep -q "$(txr SHW018 domain="internal")" && echo "$out" | grep -q "DHCP 50-200$(txr SHW012 t='' dhcpGw=5)$(txr SHW013 t='')" && echo "$out" | grep -q "Limit 50M/10M, je Client 10M/1500k" && ok "\$cfmShow: Ports, VLANs, Leases, DNS-Namen, dhcpGw, ntp, limit" || { bad "\$cfmShow"; echo "$out" | tail -12; }
out=$(mgr '$cfmShow host=sw1 objects=yes')
echo "$out" | grep -q "$(txr APL072) sw1" && echo "$out" | grep -q "^/ip/dhcp-server/lease lease:30:drucker:" && echo "$out" | grep -q "^/interface/bridge br:" && ok "\$cfmShow objects=yes: intended objects from the device" || { bad "\$cfmShow objects=yes"; echo "$out" | grep -v '^Warnung\|^Warning' | head -15; }
out=$(mgr ':global e2eL2 [/file/get [/file/find name="cfm/work/leases.rsc"] contents]; :global cfmCheck; /file/set [/file/find name="cfm/work/leases.rsc"] contents=($e2eL2 . ":set (\$cfmLeases->\"40\") {\"x1\"={\"mac\"=\"zz\";\"ip\"=5};\"cm1\"={\"mac\"=\"02:00:00:00:00:bb\";\"ip\"=1}}\n"); :foreach e in=([$cfmCheck]->"err") do={ :put $e }')
echo "$out" | grep -q "cfm-CHK082.*x1:" && echo "$out" | grep -q "cfm-CHK096.*cm1" && echo "$out" | grep -q "cfm-CHK092.*cm1:" && ok "check: leases (MAC, device name, gateway)" || { bad "check leases"; echo "$out" | tail -4; }
mgr ':global e2eL2; /file/set [/file/find name="cfm/work/leases.rsc"] contents=$e2eL2' >/dev/null
out=$(mgr ':global e2eV2 [/file/get [/file/find name="cfm/work/vlans.rsc"] contents]; :global cfmCheck; /file/set [/file/find name="cfm/work/vlans.rsc"] contents=($e2eV2 . ":set (\$cfmVlans->\"30\"->\"dhcpGw\") 60\n:set (\$cfmVlans->\"20\"->\"dhcpGw\") 1\n:set (\$cfmVlans->\"40\"->\"ntp\") \"yes\"\n:set (\$cfmVlans->\"40\"->\"limit\") \"1.5M/1M\"\n:set (\$cfmVlans->\"30\"->\"limitClient\") \"2M/1M\"\n:set (\$cfmVlans->\"30\"->\"l3\") \"no\"\n"); :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; :foreach e in=($ck->"warn") do={ :put ("W " . $e) }')
echo "$out" | grep -q "ERR cfm-CHK075 .*VLAN 30.*dhcpGw 60.*50-200" && echo "$out" | grep -q "W cfm-CHK074 .*VLAN 20.*dhcpGw 1" && echo "$out" | grep -q "ERR cfm-CHK097.*40.*yes" && echo "$out" | grep -q "ERR cfm-CHK121.*40.*limit.*1.5M/1M" && echo "$out" | grep -q "W cfm-CHK122.*30" && ok "check: dhcpGw in the pool or without dhcp, ntp only redirect, limit" || { bad "check dhcpGw/ntp"; echo "$out" | grep -i "dhcpgw\|ntp"; }
mgr ':global e2eV2; /file/set [/file/find name="cfm/work/vlans.rsc"] contents=$e2eV2' >/dev/null
# VRRP IDs (DR1.6, TODO 98): sw1 has routerId 1 - a VID above 255 needs vrid and net, the ID unique
out=$(mgr ':global e2eV9 [/file/get [/file/find name="cfm/work/vlans.rsc"] contents]; :global cfmCheck; /file/set [/file/find name="cfm/work/vlans.rsc"] contents=($e2eV9 . ":set (\$cfmVlans->\"300\") {\"name\"=\"X\";\"zone\"=\"lan\";\"net\"=\"10.30.0.0/24\"}\n:set (\$cfmVlans->\"301\") {\"name\"=\"Y\";\"zone\"=\"lan\";\"net\"=\"10.31.0.0/24\";\"vrid\"=20}\n:set (\$cfmVlans->\"302\") {\"name\"=\"Z\";\"zone\"=\"lan\"}\n:set (\$cfmVlans->\"303\") {\"name\"=\"W\";\"zone\"=\"lan\";\"net\"=\"10.33.0.0/24\";\"vrid\"=300}\n:set (\$cfmVlans->\"304\") {\"name\"=\"V\";\"l3\"=\"no\"}\n:set (\$cfmVlans->\"30\"->\"vrid\") 5\n"); :local ck [$cfmCheck quiet=yes]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; :foreach e in=($ck->"warn") do={ :put ("W " . $e) }; /file/set [/file/find name="cfm/work/vlans.rsc"] contents=$e2eV9')
echo "$out" | grep -q "ERR cfm-CHK048.*vlans.rsc: VLAN 300:.*sw1" && echo "$out" | grep -q "ERR cfm-CHK049 .*VLAN 301.*20.*20" && echo "$out" | grep -q "ERR cfm-CHK046 .*VLAN 302" && echo "$out" | grep -q "ERR vlans.rsc: VLAN 303: vrid 300 (1-255)" && echo "$out" | grep -q "W cfm-CHK047.*vlans.rsc: VLAN 30:" && ! echo "$out" | grep -q "VLAN 304" && ok "check: VRRP ID over 255 missing, duplicate, invalid, VLAN without net (DR1.6)" || { bad "check vrid"; echo "$out" | grep -i "vrid\|VRRP\|VLAN 30"; }
# asymRouting (DR3.2, DR3.2.1): "internet" and/or networks as a list; with NAT of the zone to the internet (lan "*wan"
# in the lab) only a warning; a network must not be an own VLAN
out=$(mgr ':global e2eV3 [/file/get [/file/find name="cfm/work/vlans.rsc"] contents]; :global cfmCheck; /file/set [/file/find name="cfm/work/vlans.rsc"] contents=($e2eV3 . ":set (\$cfmVlans->\"20\"->\"asymRouting\") {\"internet\";\"10.9.0.0/16\";\"192.168.30.0/24\"}\n:set (\$cfmVlans->\"30\"->\"asymRouting\") \"ja\"\n"); :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; :foreach e in=($ck->"warn") do={ :put ("W " . $e) }')
echo "$out" | grep -q "ERR cfm-CHK037.*v.*lans.rsc: VLAN 30: asymRouting ja" && echo "$out" | grep -q "W cfm-CHK044.*vlans.rsc: VLAN 20: asymRouting.*lan" && echo "$out" | grep -q "ERR cfm-CHK038 .*VLAN 20.*192.168.30.0/24.*30" && ! echo "$out" | grep -q "asymRouting 10.9.0.0/16" && ok "check: asymRouting internet or network (list), no own VLAN, warning with NAT of the zone (DR3.2, DR3.2.1)" || { bad "check asymRouting"; echo "$out" | grep -i asym; }
mgr ':global e2eV3; /file/set [/file/find name="cfm/work/vlans.rsc"] contents=$e2eV3' >/dev/null
}

s_10() {
step "10. Backup mirror & vault backup"
for _ in $(seq 1 50); do r 3 ':put ([:len [/file/find where name="cfm/meta/rings.dat"]] + [:len [/file/find where name="cfm/archive/v4/index.dat"]])' | grep -qx 2 && break; sleep 8; done
expect 3 '[:len [/file/find where name="cfm/archive/v4/lib/agent.rsc"]] = 1' "cm2: archive v4 mirrored"
expect 3 '[:len [/file/find where name="cfm/meta/rings.dat"]] = 1' "cm2: rings mirrored"
# Tick of the backup without loaded data (known issue 2026-11-08): latest version not mirrored yet -> $cfmIsPrimary
# takes the list of managers from cfm-conf instead of stopping (the tick failed along with the mirror)
out=$(r 3 '/system script run cfm-mgr; :global cfmG; :set cfmG; :local f "cfm/meta/rings.dat"; :local c [/file/get $f contents]; /file/set $f contents="{\"latest\":99}"; :global cfmIsPrimary; :local p "x"; :onerror e in={ :set p [$cfmIsPrimary] } do={ :set p ("ERR " . $e) }; /file/set $f contents=$c; :put ("P=" . $p)')
echo "$out" | grep -qx "P=false" && ok "cm2: \$cfmIsPrimary without loadable data -> false (manager list from cfm-conf)" || { bad "\$cfmIsPrimary on cm2 without data"; echo "$out" | tail -2; }
out=$(mgr ':global cfmG; :set cfmG; :global cfmIsPrimary; :put ("P=" . [$cfmIsPrimary] . " G=" . [:typeof $cfmG])')
echo "$out" | grep -qx "P=true G=array" && ok "cm1: \$cfmIsPrimary still loads the data itself (primary)" || { bad "\$cfmIsPrimary on cm1"; echo "$out" | tail -2; }
expect 1 '[:len [/file/find where name~"^cfm/vault/.*-vault.bak"]] = 1' "cm1: encrypted vault backup (.bak)"
}

s_11() {
step "11. Clean up the archive"
# cm1 and cm2 to v5 first - a version that a device still reports stays in the archive
mgr '$cfmPush' >/dev/null; agentwait 1 5 cm1; agentwait 3 5 cm2
out=$(mgr ':global cfmArchivePrune; :put ("AP=" . [$cfmArchivePrune keep=1])')
# v1-v5: v3 is broken (step 7), v5 the lease release from step 9 on all rings
echo "$out" | grep -q "AP=3" && ok "3 old versions deleted" || bad "archive: $(echo "$out" | tail -1)"
expect 1 '[:len [/file/find where name~"^cfm/archive/v[124](/|\$)"]] = 0' "v1, v2 and v4 removed with their directory"
expect 1 '[:len [/file/find where name="cfm/archive/v3/index.dat"]] = 1' "v3 stays (sw1 reports it as bad)"
mgr '$cfmStatus' | grep "^sw1" | grep -q "bad v" && bad "\$cfmStatus shows the old bad v3 after a newer ok" || ok "\$cfmStatus: old bad v3 hidden after a newer ok"
expect 1 '[:len [/file/find where name="cfm/archive/v5/index.dat"]] = 1' "v5 stays (used by the rings)"
# $cfmStatus fetches outdated states itself (target ≠ actual): status of sw1 on the manager artificially set to v0. The
# tick itself fetches for some seconds every minute and would take the work away from $cfmStatus: off meanwhile
r 1 '/system/scheduler/disable [find name="cfm-mgr-tick"]' >/dev/null; waitfor 1 '[:len [/system/script/job/find where script="cfm-mgr-tick"]] = 0' 60
v0=$(stat sw1 v)
out=$(mgr ':global cfmJson; :global cfmWrite; :global cfmStColT; :set cfmStColT ({}); :local s [$cfmJson "cfm-ram/state/sw1/status.dat"]; :set ($s->"v") 0; $cfmWrite "cfm-ram/state/sw1/status.dat" [:serialize to=json $s]; :global cfmStatus; $cfmStatus')
echo "$out" | grep -q "^$(txr MGR027 fr=".* sw1.*")" && ! echo "$out" | grep "^sw1" | grep -q " v0 " && [ "$(stat sw1 v)" = "$v0" ] && ok "\$cfmStatus fetches the outdated state of sw1 itself (v$v0)" || { bad "\$cfmStatus without a fresh state"; echo "$out" | head -4; }
# Lock per device 15 s, $cfmPush releases the device right away again (DU1.5 addendum)
out=$(mgr ':global cfmJson; :global cfmWrite; :global cfmNow; :global cfmStColT; :set ($cfmStColT->"sw1") [$cfmNow]; :local s [$cfmJson "cfm-ram/state/sw1/status.dat"]; :set ($s->"v") 0; $cfmWrite "cfm-ram/state/sw1/status.dat" [:serialize to=json $s]; :global cfmStatus; $cfmStatus')
echo "$out" | grep -q "^$(txr MGR027 fr=".* sw1.*")" && bad "\$cfmStatus: fetched sw1 again within 15 s" || ok "\$cfmStatus: no second fetch of sw1 within 15 s"
out=$(mgr ':global cfmJson; :global cfmWrite; :global cfmPush; $cfmPush host=sw1; :local s [$cfmJson "cfm-ram/state/sw1/status.dat"]; :set ($s->"v") 0; $cfmWrite "cfm-ram/state/sw1/status.dat" [:serialize to=json $s]; :global cfmStatus; $cfmStatus')
echo "$out" | grep -q "^$(txr MGR027 fr=".* sw1.*")" && [ "$(stat sw1 v)" = "$v0" ] && ok "\$cfmStatus: fetches sw1 right after \$cfmPush" || { bad "\$cfmStatus after \$cfmPush without fresh state"; echo "$out" | head -4; }
r 1 '/system/scheduler/enable [find name="cfm-mgr-tick"]' >/dev/null
}

s_12() {
step "12. Identity check before the secret push, renew device keys"
ser=$(stat sw1 serial)
out=$(mgr ':global cfmVaultGet; :global cfmVaultSet; :global e2eK [$cfmVaultGet "mac.'"$ser"'"]; $cfmVaultSet "mac.'"$ser"'" "falsch"; :put ("SP=" . [$cfmSecretPush host=sw1]); $cfmVaultSet "mac.'"$ser"'" $e2eK')
echo "$out" | grep -q "SP=0" && ok "secret push without proof of identity refused" || bad "secret push despite a wrong key ($(echo "$out" | tail -1))"
mgr ':put ("SP=" . [$cfmSecretPush host=sw1])' | grep -q "SP=1" && ok "secret push with proof of identity" || bad "secret push with the right key failed"
k0=$(mgr ':global cfmVaultGet; :put [$cfmVaultGet "mac.'"$ser"'"]' | tail -1)
out=$(mgr '$cfmRekey host=sw1')
echo "$out" | grep -q "$(txr SEC022)" && ok "Rekey sw1" || { bad "Rekey sw1"; echo "$out" | tail -3; }
k1=$(mgr ':global cfmVaultGet; :put [$cfmVaultGet "mac.'"$ser"'"]' | tail -1)
[ -n "$k1" ] && [ "$k0" != "$k1" ] && ok "vault has the new key" || bad "vault key unchanged"
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
waitrun sw1 "$t0"
[ "$(stat sw1 t)" != "$t0" ] && [ "$(stat sw1 res)" = ok ] && ok "sw1 accepts the newly signed manifest" || bad "sw1 after rekey: $(stat sw1 res)"
}

s_13() {
step "13. RouterOS update by command (packages from the manager; in the lab: downgrade to 7.24.5)"
inet
# Test without an order (TODO 37): names the missing package with its location, loads nothing, skips ph1
out=$(mgr '$cfmUpgrade ver=7.24.5 all=yes check=yes')
echo "$out" | grep -q "$(txr "ONB009|ROS010" host=".*ph1" name=".*ph1")" && echo "$out" | grep -q "routeros-7.24.5.npk: $(txr ROS036)" && echo "$out" | grep -q "$(txr ROS042 ver='7.24.5' pdir='cfm/pkg/7.24.5')" && echo "$out" | grep -q "$(txr ROS021)" && ok "check=yes: missing package reported, placeholder skipped" || { bad "check=yes"; echo "$out" | tail -6; }
# upgrade.dat does not exist before the first order: $cfmJson then returns an empty array
mgr ':global cfmJson; :put ("C=" . [:len [/file/find where name="cfm/pkg/7.24.5/routeros-7.24.5.npk"]] . "/" . [:len [$cfmJson "cfm/meta/upgrade.dat"]])' | grep -q "C=0/0" && ok "check=yes: nothing downloaded, no job" || bad "check=yes downloaded or created a job"
echo "$out" | grep "^sw1 " | grep -q "$(txr ROS044 x="[0-9].*")" && ok "sw1 reports the free space (fs)" || bad "sw1 without free space info: $(echo "$out" | grep '^sw1')"
# Pre-releases (TODO 36): alpha < beta < rc < final, additions like " (stable)" do not count
out=$(mgr ':global cfmVerGe; :local n 0; :foreach c in={{"7.25beta5";"7.24.4";true};{"7.24.4";"7.25beta5";false};{"7.25rc1";"7.25beta5";true};{"7.25";"7.25rc2";true};{"7.25rc2";"7.25";false};{"7.25.1";"7.25";true};{"7.25beta10";"7.25beta9";true};{"7.25alpha1";"7.25beta1";false};{"7.24.5 (stable)";"7.24.5";true};{"7.24";"7.24.0";true};{"7.9";"7.24.5";false};{"7.25beta5";"7.25beta5";true}} do={ :if ([$cfmVerGe ($c->0) ($c->1)] = ($c->2)) do={ :set n ($n + 1) } else={ :put ("FALSCH " . ($c->0) . " >= " . ($c->1)) } }; :put ("VG=" . $n)')
echo "$out" | grep -q "VG=12" && ok "\$cfmVerGe: 12 cases with pre-release versions" || { bad "\$cfmVerGe"; echo "$out" | grep FALSCH; }
# allowed versions according to device-mode (readable from 7.25.3 on): ranges with and without an asterisk; a forbidden
# target gives no order
out=$(mgr ':global cfmVerIn; :local n 0; :local av "7.24.4..7.*,7.23.7..7.23.*,6.49.22..6.49.*,7.1.5"; :foreach c in={{"7.24.4";true};{"7.24.3";false};{"7.25.3";true};{"7.26beta5";true};{"7.23.7";true};{"7.23.6";false};{"7.22.1";false};{"6.49.30";true};{"6.50";false};{"8.0";false};{"7.1.5";true};{"7.1.6";false}} do={ :if ([$cfmVerIn ($c->0) $av] = ($c->1)) do={ :set n ($n + 1) } else={ :put ("FALSCH " . ($c->0)) } }; :if ([$cfmVerIn "7.24.1" "7186604..7ffffff,7.23.7+,6.49.22+"]) do={ :set n ($n + 1) }; :put ("VI=" . $n)')
echo "$out" | grep -q "VI=13" && ok "\$cfmVerIn: 13 cases with ranges" || { bad "\$cfmVerIn"; echo "$out" | grep FALSCH; }
if stat sw1 av | grep -q '[.][.]7[.][*]'; then
  mgr '$cfmUpgrade ver=7.20.1 host=sw1 check=yes' | grep -q "$(txr ROS046 name=sw1 ver=7.20.1 av='.*')" && ok "check=yes: version outside allowed-versions refused" || bad "7.20.1 not refused, av=$(stat sw1 av)"
fi
# Beta of the next minor version of the image (7.24.x -> 7.25beta5, 7.25rc1 -> 7.26beta5)
mi=$(r 2 ':put [/system/resource/get version]' | head -1 | sed -E 's/^7\.([0-9]+).*/\1/')
nb="7.$((mi + 1))beta5"
out=$(mgr "\$cfmUpgrade ver=$nb host=sw1 check=yes")
echo "$out" | grep "^sw1 " | grep -q "upgrade" && ok "check=yes: beta of the next version ($nb) is an upgrade, not a downgrade" || { bad "direction at $nb"; echo "$out" | grep "^sw1"; }
# (a) sw1: maintenance window in an hour -> package is loaded at once, reboot scheduled
now=$(r 1 ':put ([/system/clock/get date] . " " . [/system/clock/get time])' | head -1)
at=$(date -d "@$(( $(date -d "$now" +%s) + 3600 ))" '+%Y-%m-%d %H:%M')
out=$(mgr '$cfmUpgrade ver=7.24.5 host=sw1 at="'"$at"'"')
echo "$out" | grep -q "$(txr ROS032 name="sw1" how="downgrade" ver="7.24.5" w="am $at")" && ok "job sw1 for the maintenance window $at" || { bad "job sw1"; echo "$out" | tail -3; }
expect 1 '[/file/get [find where name="cfm/pkg/7.24.5/routeros-7.24.5.npk"] size] > 1000000' "cm1: package 7.24.5 (x86) downloaded before the rollout"
# SFTP between CHRs is slow (~100 KB/s): the 20 MB package takes some minutes
for _ in $(seq 1 100); do r 2 ':put [:len [/system/scheduler/find where name="cfm-upgrade"]]' | grep -qx 1 && break; sleep 6; done
expect 2 '[:tostr [/system/scheduler/get [find where name="cfm-upgrade"] start-time]] = "'"${at#* }"':00" and [/file/get [find where name="routeros-7.24.5.npk"] size] > 1000000' "sw1: package downloaded, reboot planned for $at"
mgr '$cfmUpgrade ver=7.24.5 host=sw1 check=yes' | grep -q "$(txr ROS028)cfm/pkg/7.24.5/" && ok "check=yes: package present" || bad "check=yes after the download"
mgr ':global cfmPkgOk; :put ("NPK=" . [$cfmPkgOk "cfm/pkg/7.24.5/routeros-7.24.5.npk"])' | grep -q "NPK=true" && ok "NPK signature of the real package detected" || bad "NPK signature not detected"
# too little space (TODO 38): set the reported value of cm2 to 5 MB for a moment -> no order, status back
out=$(mgr ':global cfmJson; :global cfmWrite; :global cfmRead; :local f "cfm-ram/state/cm2/status.dat"; :local raw [$cfmRead $f]; :local s [$cfmJson $f]; :set ($s->"fs") 5000000; $cfmWrite $f [:serialize to=json $s]; :onerror e in={ $cfmUpgrade ver=7.24.5 host=cm2 check=yes; $cfmUpgrade ver=7.24.5 host=cm2 } do={ :put ("ERR " . $e) }; $cfmWrite $f $raw')
echo "$out" | grep "^cm2 " | grep -q "$(txr ROS025)" && echo "$out" | grep -q "$(txr ROS030 name="cm2")" && echo "$out" | grep -q "$(txr ROS031)" && ok "manager: no job with too little space" || { bad "space check on the manager"; echo "$out" | tail -4; }
mgr ':global cfmJson; :put ("N=" . [:len [$cfmJson "cfm/meta/upgrade.dat"]])' | grep -q "N=1" && ok "only the job for sw1 open" || bad "jobs after the space check: $(mgr ':global cfmJson; :put [:tostr [$cfmJson "cfm/meta/upgrade.dat"]]' | tail -1 | cut -c1-80)"
# Mirror packages of open orders to the backup (TODO 7): after a promotion the devices load them there
psz=$(r 1 ':put [/file/get [find where name="cfm/pkg/7.24.5/routeros-7.24.5.npk"] size]' | tail -1 | tr -dc 0-9)
mirror 150 | grep -q MIR=true || echo "    (mirror run on cm2 without answer)"
for _ in $(seq 1 60); do [ "$(r 3 ':onerror e in={ :put [/file/get [find where name="cfm/pkg/7.24.5/routeros-7.24.5.npk"] size] } do={ :put 0 }' | tail -1 | tr -dc 0-9)" = "$psz" ] && break; sleep 5; done
expect 3 '[/file/get [find where name="cfm/pkg/7.24.5/routeros-7.24.5.npk"] size] = '"$psz"' and [:tostr ([:deserialize from=json [/file/get cfm/meta/upgrade.dat contents]]->"sw1"->"path")] = "cfm/pkg/7.24.5"' "cm2 (backup): package of the open job mirrored, job with its own storage"
# (b) cm2: at once -> download, reboot, downgrade, report
out=$(mgr '$cfmUpgrade ver=7.24.5 host=cm2')
echo "$out" | grep -q "$(txr ROS032 name="cm2" how="downgrade" ver="7.24.5" w="$(txr ROS039)")" && ok "job cm2 (immediately)" || { bad "job cm2"; echo "$out" | tail -3; }
for _ in $(seq 1 100); do [ "$(statw cm2 ros | cut -d' ' -f1)" = 7.24.5 ] && break; sleep 2; done
[ "$(stat cm2 ros | cut -d' ' -f1)" = 7.24.5 ] && ok "cm2 runs 7.24.5 (downgrade immediately)" || bad "cm2: $(stat cm2 ros) $(stat cm2 upg)"
# (c) sw1: cancel the order -> scheduled reboot and package disappear
mgr '$cfmUpgrade cancel=yes host=sw1' >/dev/null
for _ in $(seq 1 30); do r 2 ':put [:len [/system/scheduler/find where name="cfm-upgrade"]]' | grep -qx 0 && break; sleep 3; done
expect 2 '[:len [/system/scheduler/find where name="cfm-upgrade"]] = 0 and [:len [/file/find where name="routeros-7.24.5.npk"]] = 0' "sw1: withdrawn job - reboot and package removed"
for _ in $(seq 1 30); do mgr ':global cfmJson; :put ("N=" . [:len [$cfmJson "cfm/meta/upgrade.dat"]])' | grep -q "N=0" && break; sleep 4; done
mgr ':global cfmJson; :put ("N=" . [:len [$cfmJson "cfm/meta/upgrade.dat"]])' | grep -q "N=0" && ok "finished jobs removed" || bad "jobs still open"
# (d) the agent checks the space itself (TODO 38): order with an oversized package value directly in upgrade.dat
mgr ':global cfmJson; :global cfmWrite; :global cfmManifests; :global cfmNow; :local o [$cfmJson "cfm/meta/upgrade.dat"]; :set ($o->"sw1") ({"rv"="v7.24.5";"at"="";"id"=("i" . [$cfmNow]);"how"="downgrade";"path"="cfm/pkg/7.24.5";"files"={{"routeros-7.24.5.npk";900000000}}}); $cfmWrite "cfm/meta/upgrade.dat" [:serialize to=json $o]; $cfmManifests; $cfmPush host=sw1' >/dev/null
for _ in $(seq 1 30); do statw sw1 upg | grep -q "^$(txr APL033)" && break; sleep 2; done
stat sw1 upg | grep -q "^$(txr APL033)" && ok "sw1: agent downloads nothing with too little space ($(stat sw1 upg))" || bad "sw1 space check: '$(stat sw1 upg)'"
expect 2 '[:len [/file/find where name="routeros-7.24.5.npk"]] = 0 and [:len [/system/scheduler/find where name="cfm-upgrade"]] = 0' "sw1: no package downloaded, no reboot planned"
mgr '$cfmUpgrade cancel=yes host=sw1' >/dev/null
for _ in $(seq 1 30); do [ -z "$(statw sw1 upg)" ] && break; sleep 2; done
[ -z "$(stat sw1 upg)" ] && ok "sw1: job withdrawn, message gone" || bad "sw1 after the withdrawal: $(stat sw1 upg)"
r 1 '/file/add name="cfm/pkg/7.0.0/routeros-7.0.0.npk" contents="x"' >/dev/null
# no NPK signature: the test reports it without touching the file (TODO 37)
mgr ':global cfmPkgFetch; :put ("E=" . ([$cfmPkgFetch ver=7.0.0 arch=x86_64 pkg=routeros dl=no]->"err"))' | grep -q "E=$(txr 'ROS004|ROS005')" && ok "file without NPK signature detected" || bad "NPK check of the fake"
expect 1 '[:len [/file/find where name="cfm/pkg/7.0.0/routeros-7.0.0.npk"]] = 1' "probe leaves the file in place"
# Download with retries (aborts "Bad message" in the lab): a version that does not exist (404), tried three times
out=$(mgr ':global cfmPkgFetch; :put ("E=" . ([$cfmPkgFetch ver=7.0.1 arch=x86_64 pkg=routeros]->"err"))')
echo "$out" | grep -q "E=$(txr ROS003 n=3)" && echo "$out" | grep -q "$(txr ROS038 n=3)" && ok "package download: three attempts, then error" || { bad "package download with retry"; echo "$out" | tail -4; }
expect 1 '[:len [/log/find where message~"^cfm-ROS002 .*routeros-7.0.1.npk.* 2 "]] = 1 and [:len [/file/find where name~"7.0.1"]] <= 1 and [:len [/file/find where name="cfm/pkg/7.0.1/routeros-7.0.1.npk"]] = 0' "package download: warning per failed attempt, no leftovers"
mgr '$cfmPkgPrune' >/dev/null
expect 1 '[:len [/file/find where name~"^cfm/pkg/7.0.0"]] = 0 and [:len [/file/find where name="cfm/pkg/7.24.5/routeros-7.24.5.npk"]] = 1' "package version without use deleted, 7.24.5 stays"

# (e) built-in update through a mirror (TODO 38, DV1.5): cm2 from 7.24.5 back to the version of the image;
# tools/upgrade-mirror.py listens on LABPORT+90, the VMs reach it as 10.0.2.100
tv=$(r 1 ':put [/system/resource/get version]' | head -1 | cut -d' ' -f1)
mkdir -p "$LAB/mirror"
python3 "$ROOT/tools/upgrade-mirror.py" "$tv" --port $((LABPORT + 90)) --bind 127.0.0.1 --dir "$LAB/mirror" > "$LAB/mirror.log" 2>&1 &
mpid=$!
sleep 3
out=$(mgr "\$cfmUpgrade ver=$tv host=cm2 via=mirror mirror=10.0.2.100 check=yes")
echo "$out" | grep "^cm2 " | grep -q "$(txr ROS019 vt="$(txr ROS018 mip=10.0.2.100)")" && echo "$out" | grep -q "$(txr ROS021)" && ok "check=yes with via=mirror" || { bad "check=yes via=mirror"; echo "$out" | tail -3; }
mgr '$cfmUpgrade ver=7.24.5 host=sw1 via=internet check=yes' | grep "^sw1 " | grep -q "$(txr ROS020)" && ok "via=internet: downgrade refused" || bad "via=internet with downgrade"
out=$(mgr ':onerror e in={ $cfmUpgrade ver=7.24.9 host=cm2 via=mirror } do={ :put ("ERR " . $e) }')
echo "$out" | grep -q "ERR $(txr ROS040)" && ok "via=mirror without address refused" || { bad "via=mirror without address"; echo "$out" | tail -3; }
out=$(mgr "\$cfmUpgrade ver=$tv host=cm2 via=mirror mirror=10.0.2.100")
echo "$out" | grep -q "$(txr ROS022 name=cm2 ver="$tv" vt="$(txr ROS018 mip=10.0.2.100)" w="$(txr ROS039)")" && ok "job cm2 via the mirror" || { bad "job cm2 via=mirror"; echo "$out" | tail -3; }
for _ in $(seq 1 100); do [ "$(statw cm2 ros | cut -d' ' -f1)" = "$tv" ] && break; sleep 2; done
[ "$(stat cm2 ros | cut -d' ' -f1)" = "$tv" ] && ok "cm2 runs $tv (built-in update from the mirror)" || { bad "cm2 via=mirror: $(stat cm2 ros) $(stat cm2 upg)"; tail -5 "$LAB/mirror.log"; }
grep -q "GET /routeros/$tv/routeros-$tv.npk" "$LAB/mirror.log" && ok "package came from the mirror" || bad "no package fetch at the mirror"
for _ in $(seq 1 40); do r 3 ':put ("M=" . [:len [/ip/dns/static/find where comment="cfm-sys:upgrade-mirror"]] . [/system/package/update/get mode])' | grep -q "M=0https" && break; sleep 5; done
if r 3 ':put ([:len [/ip/dns/static/find where comment="cfm-sys:upgrade-mirror"]] = 0 and [/system/package/update/get mode] = "https")' | grep -q true; then ok "cm2: mirror entry removed, update via https again"; else
  bad "cm2: mirror entry or mode=http stayed"; r 3 ':put ("DNS=" . [:len [/ip/dns/static/find where comment="cfm-sys:upgrade-mirror"]] . " mode=" . [/system/package/update/get mode] . " state=" . [/file/get cfm/state.json contents])' | tail -1; fi
kill $mpid 2>/dev/null

invdel ph1
}

s_14() {
step "14. Cabling (LLDP, network map) and Wi-Fi (PPSK, channels)"
# all devices report their neighbors with the next run
for h in sw1 cm2 cm1; do mgr "\$cfmPush host=$h force=yes" >/dev/null; done
# until both links are there: LLDP only reports every 30 s, and cm1 may still have a state in which cm2 was called "CHR"
for _ in $(seq 1 30); do
  out=$(mgr '$cfmLinks')
  echo "$out" | grep -qE "^(cm1 +ether2 +sw1 +ether2|sw1 +ether2 +cm1 +ether2) +ok" && echo "$out" | grep -qE "^(cm1 +ether3 +cm2 +ether2|cm2 +ether2 +cm1 +ether3) +ok" && break
  sleep 3
done
echo "$out" | grep -qE "^(cm1 +ether2 +sw1 +ether2|sw1 +ether2 +cm1 +ether2) +ok" && ok "link cm1:ether2 - sw1:ether2 (both sides report)" || { bad "link cm1-sw1 missing"; echo "$out" | tail -8; }
echo "$out" | grep -qE "^(cm1 +ether3 +cm2 +ether2|cm2 +ether2 +cm1 +ether3) +ok" && ok "link cm1:ether3 - cm2:ether2 (both sides report)" || bad "link cm1-cm2 missing"
# MNDP through a bridge port without an address has the source 0.0.0.0. Behind an access port (PVE in front of the cards
# of a VM, DP1.2) it ends up in the VLAN: reproduced with pvid=10 on cm1:ether3. cm1 drops it silently (DR2.5)
expect 3 '[:typeof [:find [/ip/neighbor/discovery-settings/get protocol] "mndp"]] = "num"' "cm2 (stp=none): neighbor discovery with MNDP"
n0=$(r 1 ':put [:len [/log/find where message~"0.0.0.0:5678"]]' | tail -1 | tr -dc 0-9)
# Counter in front in raw/prerouting (rule made by hand, cm1 has no raw block as a non-router): did any MNDP with source
# 0.0.0.0 arrive at all? Distinguishes "cm2 did not send" (flaky lab, TODO) from "filter does not work"
r 1 '/ip/firewall/raw/add chain=prerouting protocol=udp dst-port=5678 src-address=0.0.0.0 action=passthrough comment=e2e-mndp' >/dev/null
r 1 '/interface/bridge/port/set [find interface=ether3] pvid=10 frame-types=admit-all' >/dev/null
# Trigger sending: MNDP on cm2 off and on again for a moment. Otherwise the first packet occasionally only came after
# more than 70 s instead of discover-interval (30 s). Reproduced with two VMs (2026-11-21) it came after 3 s in 11 of 11
# cases; in the full lab not always -> a second trigger after 60 s, up to 120 s in total
nudge() { r 3 ':local p [/ip/neighbor/discovery-settings/get protocol]; /ip/neighbor/discovery-settings/set protocol=lldp; :delay 2s; /ip/neighbor/discovery-settings/set protocol=$p' >/dev/null; }
nudge
for k in $(seq 1 24); do sleep 5; [ "$(r 1 ':put [/ip/firewall/filter/get [find comment~"cfm:fwb" and src-address="0.0.0.0" and dst-port="5678"] packets]' | tail -1 | tr -dc 0-9)" -gt 0 ] 2>/dev/null && break; [ "$k" = 12 ] && nudge; done
r 1 '/interface/bridge/port/set [find interface=ether3] pvid=1 frame-types=admit-only-vlan-tagged' >/dev/null
n1=$(r 1 ':put [:len [/log/find where message~"0.0.0.0:5678"]]' | tail -1 | tr -dc 0-9)
mraw=$(r 1 ':put [/ip/firewall/raw/get [find comment=e2e-mndp] packets]' | tail -1 | tr -dc 0-9)
mflt=$(r 1 ':put [/ip/firewall/filter/get [find comment~"cfm:fwb" and src-address="0.0.0.0" and dst-port="5678"] packets]' | tail -1 | tr -dc 0-9)
r 1 '/ip/firewall/raw/remove [find comment=e2e-mndp]' >/dev/null
if [ "${mraw:-0}" = 0 ]; then
  # nothing arrived: the drop rule cannot be checked this way (flaky lab, cm2 does not send), not an error of cm1
  echo "  – skipped: cm1 received no MNDP with source 0.0.0.0 within 120 s (raw 0, filter ${mflt:-?}; cm2 does not send, TODO)"
else
  [ "${mflt:-0}" -gt 0 ] && ok "cm1: MNDP with source 0.0.0.0 dropped silently (DR2.5)" || bad "cm1: MNDP with source 0.0.0.0 arrived (raw $mraw), drop rule does not count (filter ${mflt:-?})"
fi
[ -n "$n0" ] && [ -n "$n1" ] && [ "$n1" -le "$n0" ] && ok "cm1: no cfm-drop for MNDP with source 0.0.0.0" || bad "cm1: cfm-drop for 0.0.0.0:5678 in the log ($n0 -> $n1)"
expect 1 '[/file/get [find where name="cfm/state/topology.md"] contents] ~ "graph LR"' "topology.md with Mermaid diagram"
mgr '$cfmLinks accept=yes' | grep -q "$(txr NET001 ks="2")" && ok "baseline with 2 links frozen" || bad "Baseline"
mgr ':global e2eH [/file/get [/file/find name="cfm/work/hosts/sw1.rsc"] contents]; /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=($e2eH . ":set (\$cfmHost->\"links\") {\"ether2\"=\"cm1:ether3\"}\n")' >/dev/null
out=$(mgr '$cfmLinks export=yes')
echo "$out" | grep -q "$(txr NET033 name=".*sw1" pt="ether2" w="cm1:ether3" got="cm1:ether2.*")" && ok "hostfile entry links is checked" || { bad "expectation not checked"; echo "$out" | tail -4; }
expect 1 '[:len [/file/find where name="cfm/state/topology.dot"]] = 1 and [/file/get [find where name="cfm/state/topology.csv"] contents] ~ "device_a;port_a"' "export: topology.dot and topology.csv"
mgr ':global e2eH; /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=$e2eH' >/dev/null
# NetBox comparison (TODO 55): $cfmNetbox writes the target, the agent reports its Ethernet ports, the tool compares
# with a small plan (one cable cm1:ether2 - sw1:ether2, no ports, no addresses)
stat cm1 eth | grep -q "ether3" && ok "agent reports the Ethernet ports (status eth)" || bad "status eth missing: $(stat cm1 eth)"
nbn=$(mgr ':global cfmNetbox; :put ("NB=" . [$cfmNetbox])' | grep -o "NB=[0-9]*")
[ "$nbn" = "NB=3" ] && ok "\$cfmNetbox: intended state written for 3 devices" || bad "\$cfmNetbox ($nbn)"
rm -rf "$LAB/nb-state"; mkdir -p "$LAB/nb-state"
{ echo "get cfm/state/netbox.json $LAB/nb-state/netbox.json"
  for h in cm1 sw1 cm2; do mkdir -p "$LAB/nb-state/$h"; for f in netbox.json status.dat export.rsc; do echo "-get cfm/state/$h/$f $LAB/nb-state/$h/$f"; done; done; } | put 1
cat > "$LAB/nb-plan.json" <<'NBEOF'
{"site": "labor", "devices": {
 "cm1": {"serial": "", "model": "", "part": "", "nbrole": "", "role": null, "port_default": null, "ip": "192.168.10.2", "status": "active"},
 "sw1": {"serial": "", "model": "", "part": "", "nbrole": "", "role": null, "port_default": null, "ip": "192.168.10.21", "status": "active"},
 "cm2": {"serial": "", "model": "", "part": "", "nbrole": "", "role": null, "port_default": null, "ip": "192.168.10.3", "status": "active"}},
 "interfaces": {"cm1": {}, "sw1": {}, "cm2": {}}, "cables": [["cm1", "ether2", "sw1", "ether2"]],
 "vlans": {}, "prefixes": {}, "ips": [], "tunnels": {}}
NBEOF
# Tools in the language of the lab (0.9.1: netbox-* translated, TNC/TNI), patterns from the IDs
out=$(CFM_LANG=$LANGX python3 "$ROOT/tools/netbox-compare.py" --plan "$LAB/nb-plan.json" --state "$LAB/nb-state" 2>&1)
echo "$out" | grep -qE "✘ cm1 ether3 +$(txe TNC049 s=cm2:ether2)" && ! echo "$out" | grep -qE "✘ (cm1|sw1) ether2 +(NetBox|LLDP)" \
  && ok "NetBox comparison: planned cable matches LLDP, unplanned one reported" || { bad "NetBox comparison cables"; echo "$out" | grep -A6 "^Kabel"; }
echo "$out" | grep -qE "✘ cm1 ether1 +$(txe TNC026)" && echo "$out" | grep -qE "✘ 192\.168\.10\.21 +$(txe TNC059 c=MGMT a=' \(.*sw1 vlan10\)')" \
  && echo "$out" | grep -qE "✘ 88 +$(txe TNC053 c=ONBOARD)" \
  && ok "NetBox comparison: ports (status eth), addresses (intended + export) and VLANs" || { bad "NetBox comparison ports/addresses/VLANs"; echo "$out" | tail -12; }
# Initial import (part 2): the plan that netbox-import.py builds from cfm matches the comparison without a deviation
python3 "$ROOT/tools/netbox-import.py" --site labor --state "$LAB/nb-state" --save-plan "$LAB/nb-import.json" >/dev/null 2>&1
out=$(CFM_LANG=$LANGX python3 "$ROOT/tools/netbox-compare.py" --plan "$LAB/nb-import.json" --state "$LAB/nb-state" 2>&1)
echo "$out" | grep -qE "^($(txe TNC073 a=0)|$(txe TNC074))" && ok "NetBox import: plan from cfm without differences" || { bad "NetBox import: plan differs"; echo "$out" | tail -8; }
# Device search (TODO 53): live over the three VMs; in the lab there are only the devices themselves – LLDP provides
# their location
mgr '$cfmFind' | grep -q "$(txr NET016)" && ok "\$cfmFind without arguments: usage" || bad "\$cfmFind without arguments"
swm=$(stat sw1 mac)
out=$(mgr '$cfmFind sw1')
echo "$out" | grep -qE "^$swm +192\.168\.10\.21\+? +sw1 +cm1 ether2 +10 +$(txe NET021 | cut -d, -f1)" && echo "$out" | grep -q "$(txr NET027)" && ok "\$cfmFind sw1: own device where LLDP sees it (cm1:ether2)" || { bad "\$cfmFind sw1"; echo "$out" | tail -4; }
swl=$(echo "$swm" | tr 'A-F' 'a-f' | tr -d ':')
mgr ':global e2eL [/file/get [/file/find name="cfm/work/leases.rsc"] contents]; /file/set [/file/find name="cfm/work/leases.rsc"] contents=($e2eL . ":set (\$cfmLeases->\"10\") {\"e2e-gast\"={\"mac\"=\"'"$(echo "$swm" | tr 'A-F' 'a-f')"'\";\"ip\"=99}}\n")' >/dev/null
mgr '$cfmFind E2E-GAST' | grep -q "^$swm " && mgr ':put [:serialize to=json [$cfmFind E2E-GAST quiet=yes]]' | grep -q '"192.168.10.99"' && ok "\$cfmFind: name and fixed IP from leases.rsc, case does not matter" || bad "\$cfmFind: name/IP from leases.rsc"
mgr ':global e2eL; /file/set [/file/find name="cfm/work/leases.rsc"] contents=$e2eL' >/dev/null
mgr "\$cfmFind $swl" | grep -q "^$swm " && ok "\$cfmFind: MAC without separators in lower case" || bad "\$cfmFind: MAC without separators"
# Evaluation with made-up answers (data=): end point = port with the fewest MACs, Wi-Fi from the CAPsMAN
mgr ':global cfmWrite; $cfmWrite "cfm/state/find-e2e.json" ("{\"swY\":{\"f\":[[\"02:00:00:00:0C:01\",\"ether7\",\"30\"],[\"02:00:00:00:0C:01\",\"ether9\",\"30\"],[\"02:00:00:00:0C:02\",\"ether9\",\"30\"],[\"02:00:00:00:0C:03\",\"ether9\",\"30\"],[\"02:00:00:00:0A:01\",\"ether1\",\"30\"]],\"n\":{\"ether9\":\",fremd-sw\",\"ether1\":\",apX\"},\"b\":[],\"a\":[[\"192.168.30.50\",\"02:00:00:00:0C:01\",\"vlan30\"]],\"l\":[[\"192.168.30.51\",\"02:00:00:00:0A:01\",\"handy-e2e\",\"bound\",\"\"]],\"w\":[]},\"apX\":{\"f\":[[\"02:00:00:00:0A:01\",\"wifi1\",\"30\"]],\"n\":{\"ether1\":\",swY\"},\"b\":[],\"a\":[],\"l\":[],\"w\":[[\"02:00:00:00:0A:01\",\"apX-5g\",\"E2E-SSID\",\"-80\",\"5ghz-ax\",\"00:12:00\",\"30\",\"433000000\"]]}}")' | grep -i "error"
mgr '$cfmFind 192.168.30.50 data=state/find-e2e.json' | grep -qE "^02:00:00:00:0C:01 +192\.168\.30\.50 +swY ether7 +30" && ok "\$cfmFind: endpoint is the port with the fewest MACs" || { bad "\$cfmFind: endpoint"; mgr '$cfmFind 192.168.30.50 data=state/find-e2e.json' | tail -3; }
mgr '$cfmFind handy data=state/find-e2e.json' | grep -qE "^02:00:00:00:0A:01 +192\.168\.30\.51 +handy-e2e +apX 5g +30 +E2E-SSID -80 dBm 433 Mbit/s" && ok "\$cfmFind: Wi-Fi client with AP, band, SSID and signal" || { bad "\$cfmFind: WLAN-Client"; mgr '$cfmFind handy data=state/find-e2e.json' | tail -3; }
out=$(mgr '$cfmFind signal=-75 data=state/find-e2e.json')
echo "$out" | grep -q "^$(txr NET027 res="1")" && echo "$out" | grep -q "^02:00:00:00:0A:01 " && ok "\$cfmFind signal=-75: only the weak Wi-Fi client" || { bad "\$cfmFind signal="; echo "$out" | tail -3; }
out=$(mgr '$cfmFind host=swY port=ether9 data=state/find-e2e.json')
echo "$out" | grep -q "^$(txr NET027 res="2")" && ! echo "$out" | grep -q "^02:00:00:00:0C:01 " && echo "$out" | grep -q "$(txr NET025 inf="$(txr NET024 bl=fremd-sw), " bl=3)" && ok "\$cfmFind host= port=: what hangs on a port" || { bad "\$cfmFind host= port="; echo "$out" | tail -4; }
r 1 '/file/remove [find where name="cfm/state/find-e2e.json"]' >/dev/null
mgr '$cfmChannels' | grep -q "$(txr NET012)" && ok "channel report (lab without radios)" || bad "channel report"
# Channel scan (DW3.2/DW3.3): without APs no proposal and no measurement file; evaluation with made-up data
out=$(mgr '$cfmWifiScan')
echo "$out" | grep -q "$(txr "SCN036|SCN037")" && ! echo "$out" | grep -q "^$(txr 'SCN015|SCN045')" && ok "Wi-Fi scan without measurements: no proposal" || { bad "Wi-Fi scan without measurements"; echo "$out" | tail -3; }
expect 1 '[:len [/file/find where name="cfm/state/wifiscan.json"]] = 0' "Wi-Fi scan without networks writes no measurement file"
echo "$out" | grep -q "^$(txr SCN053)\$" && ok "Wi-Fi scan without band=: note on 2.4 GHz as default (TODO 120)" || { bad "note band= missing"; echo "$out" | head -3; }
mgr '$cfmWifiScan band=5' | grep -q "^$(txr SCN053)\$" && bad "note band= despite band=5" || ok "Wi-Fi scan band=5: no note on the default"
# JSON as a function argument only in parentheses (otherwise a syntax error, see lib.rsc)
mgr ':global cfmWrite; $cfmWrite "cfm/state/wifiscan.json" ("{\"band\":\"2\",\"t\":\"e2e\",\"own\":{},\"aps\":{\"apA\":[[\"m00:00:00:00:00:01\",\"X\",2412,-40]],\"apB\":[[\"m00:00:00:00:00:02\",\"Y\",2462,-45]]}}")' | grep -i "error" 
out=$(mgr '$cfmWifiScan data=yes')
l=$(echo "$out" | grep "^$(txr "SCN015|SCN045" md="1/6/11.*" cs="1/6/11.*")")
echo "$l" | grep -q "$KOSTEN 0" && ! echo "$l" | grep -q "apA=2412" && ! echo "$l" | grep -q "apB=2462" && ok "Wi-Fi scan data=yes: proposal avoids the occupied channels" || { bad "WLAN-Scan data=yes"; echo "$out" | tail -6; }
echo "$out" | grep -q "^$(txr "SCN015|SCN045" md="1/5/9 .*" cs="1/5/9 .*")" && ok "Wi-Fi scan: channel set 1/5/9 (TODO 51)" || bad "channel set 1/5/9 missing"
# Other radio networks (TODO 51, DW3.5): Zigbee 18 (2440 MHz) at apA pushes apA away from channel 6, Thread "auto" at
# apB gets channel 16 (2430 MHz: far away from apA on 11 and apB on 1, not next to 18)
mgr ':global e2eW [/file/get [/file/find name="cfm/work/wifi.rsc"] contents]; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW . ":set (\$cfmWifi->\"others\") {\"zb\"={\"type\"=\"zigbee\";\"ch\"=18;\"near\"=\"apA\"};\"ot\"={\"type\"=\"thread\";\"ch\"=\"auto\";\"near\"=\"apB\"};\"ml\"={\"type\"=\"milight-rgbw\"}}\n")' >/dev/null
out=$(mgr '$cfmWifiScan data=yes')
l=$(echo "$out" | grep "^$(txr "SCN015|SCN045" md="1/6/11.*" cs="1/6/11.*")")
echo "$out" | grep -q "$(txr SCN043 k=zb d="$(txr SCN042 d=zigbee ch=18), 2440 MHz.*apA")" && echo "$out" | grep -q "$(txr SCN043 k="ml" d="milight-rgbw, 2411,2442,2473 MHz.*")" && ok "Wi-Fi scan names the other wireless networks" || { bad "other wireless networks missing in the output"; echo "$out" | grep -i netz; }
echo "$l" | grep -q "apA=2462" && echo "$l" | grep -q "apB=2412" && ok "Wi-Fi scan: Zigbee at apA moves its channel" || { bad "Zigbee not taken into account"; echo "$out" | tail -12; }
echo "$out" | grep -A3 "^$(txr 'SCN015|SCN045' md='1/6/11.*' cs='1/6/11.*')" | grep -q "$(txr SCN050 k=ot t=thread bk=16 mhz=2430)" && ok "Wi-Fi scan: channel proposal for Thread with auto" || { bad "channel proposal Thread"; echo "$out" | tail -12; }
# energy at the coordinator (TODO 51): Thread measures a lot on 15 and 16 (-40 dBm) -> the proposal moves away; check
mgr '/file/set [/file/find name="cfm/work/wifi.rsc"] contents=([/file/get [/file/find name="cfm/work/wifi.rsc"] contents] . ":set (\$cfmWifi->\"others\"->\"ot\"->\"energy\") {\"15\"=-40;\"16\"=-40;\"20\"=-90}\n")' >/dev/null
out=$(mgr '$cfmWifiScan data=yes')
bk=$(echo "$out" | grep -A3 "^$(txr 'SCN015|SCN045' md='1/6/11.*' cs='1/6/11.*')" | sed -n 's/.*ot (thread)[^0-9]*\([0-9][0-9]*\).*/\1/p' | head -1)
echo "$out" | grep -q "$(txr SCN054 n=3)" && [ -n "$bk" ] && [ "$bk" != 15 ] && [ "$bk" != 16 ] && ok "Wi-Fi scan: energy at the coordinator moves the Thread channel away from 15/16 to $bk (TODO 51)" || { bad "energy not taken into account"; echo "$out" | grep -i "thread\|energ" | tail -4; }
out=$(mgr ':global cfmCheck; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=([/file/get [/file/find name="cfm/work/wifi.rsc"] contents] . ":set (\$cfmWifi->\"others\"->\"ot\"->\"energy\") {\"10\"=-40}\n:set (\$cfmWifi->\"others\"->\"ml\"->\"energy\") {\"11\"=5}\n"); :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; :foreach e in=($ck->"warn") do={ :put ("W " . $e) }')
echo "$out" | grep -q "ERR cfm-CHW089.*ot" && echo "$out" | grep -q "W cfm-CHW088.*ml.*milight" && ok "\$cfmCheck: energy with a wrong channel, energy with Milight" || { bad "energy check"; echo "$out" | grep -i "CHW08" | tail -3; }
mgr ':global e2eW; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW . ":set (\$cfmWifi->\"others\") {\"zb\"={\"type\"=\"zigbee\";\"ch\"=18;\"near\"=\"apA\"};\"ot\"={\"type\"=\"thread\";\"ch\"=\"auto\";\"near\"=\"apB\"};\"ml\"={\"type\"=\"milight-rgbw\"}}\n")' >/dev/null
out=$(mgr ':global cfmCheck; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=([/file/get [/file/find name="cfm/work/wifi.rsc"] contents] . ":set (\$cfmWifi->\"radios\") {\"cm1\"={\"2\"=\"2437\"}}\n:set (\$cfmWifi->\"others\"->\"zb\"->\"near\") \"cm1\"\n:set (\$cfmWifi->\"others\"->\"x\") {\"type\"=\"wlan\"}\n:set (\$cfmWifi->\"others\"->\"y\") {\"type\"=\"thread\";\"ch\"=27}\n"); :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; :foreach e in=($ck->"warn") do={ :put ("W " . $e) }')
echo "$out" | grep -q "W cfm-CHW068.*cm1.*2437.*zb.*zigbee.*18.*2440" && ok "\$cfmCheck: pin covers the Zigbee channel" || { bad "warning pin/Zigbee missing"; echo "$out" | grep -i others; }
echo "$out" | grep -q "ERR cfm-CHW060.*x.*wlan" && echo "$out" | grep -q "ERR cfm-CHW061.*y.*27" && ok "\$cfmCheck: others with wrong type and channel" || { bad "check others"; echo "$out" | grep -i others; }
mgr ':global e2eW; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eW' >/dev/null
# minSignal next to the disconnect threshold (TODO 96): on bands with drop, join applies, minSignal only on the others
out=$(mgr ':global cfmCheck; :global e2eW [/file/get [/file/find name="cfm/work/wifi.rsc"] contents]; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW . ":set (\$cfmWifi->\"steer\") {\"2\"={\"threshold\"=-75;\"drop\"=-92;\"join\"=-88}}\n:set (\$cfmWifi->\"minSignal\") -80\n"); :foreach e in=([$cfmCheck quiet=yes]->"note") do={ :put ("N " . $e) }; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eW')
echo "$out" | grep -q "N cfm-CHW080.*-80.*5.*2 join -88" && ok "\$cfmCheck: minSignal has no effect on bands with a split threshold (note)" || { bad "note minSignal"; echo "$out" | grep "^N" | tail -4; }
# MLO per SSID (DW2.3.1): only with the master SSID, only in its VLAN, per band all or no further SSID
out=$(mgr ':global cfmCheck; :global e2eW [/file/get [/file/find name="cfm/work/wifi.rsc"] contents]; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW . ":set (\$cfmWifi->\"ssids\"->\"guest\"->\"mlo\") \"enabled\"\n:set (\$cfmWifi->\"ssids\"->\"iot\"->\"mlo\") \"ja\"\n"); :foreach e in=([$cfmCheck quiet=yes]->"err") do={ :put ("ERR " . $e) }; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eW')
echo "$out" | grep -q "ERR cfm-CHW016.*guest.*main" && echo "$out" | grep -q "ERR cfm-CHW017.*guest.*20" && echo "$out" | grep -q "ERR cfm-CHW015.*iot" && ok "\$cfmCheck: MLO on an SSID without master, in another VLAN, wrong value" || { bad "check MLO per SSID"; echo "$out" | grep ERR | tail -4; }
out=$(mgr ':global cfmCheck; :global e2eW [/file/get [/file/find name="cfm/work/wifi.rsc"] contents]; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW . ":set (\$cfmWifi->\"ssids\"->\"main\"->\"mlo\") \"enabled\"\n:set (\$cfmWifi->\"ssids\"->\"x\") {\"ssid\"=\"Demo-X\";\"vlan\"=20;\"bands\"=\"2\";\"mlo\"=\"enabled\"}\n"); :local ck [$cfmCheck quiet=yes]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; :foreach e in=($ck->"note") do={ :put ("N " . $e) }; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eW')
echo "$out" | grep -q "ERR cfm-CHW018.*2.*x.*event guest iot" && echo "$out" | grep -q "N cfm-CHW019.*main" && ! echo "$out" | grep -q "$(txr CHW018 b="5.*")" && ok "\$cfmCheck: mixed MLO on one band is an error, note with MLO on the master SSID" || { bad "check mixed MLO"; echo "$out" | grep "ERR\|^N" | tail -5; }
# wifiDebug (DU3.5): name as in the inventory, number of lines
out=$(mgr ':global cfmCheck; :global e2eG [/file/get [/file/find name="cfm/work/global.rsc"] contents]; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG . ":set (\$cfmG->\"wifiDebug\") {\"CM1\"=5000;\"cm2\"=50}\n"); :local ck [$cfmCheck quiet=yes]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; :foreach e in=($ck->"warn") do={ :put ("W " . $e) }; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eG')
echo "$out" | grep -q "W cfm-CHK205.*CM1" && echo "$out" | grep -q "ERR cfm-CHK206.*cm2.*50" && ok "\$cfmCheck: wifiDebug with unknown device and too few lines" || { bad "check wifiDebug"; echo "$out" | grep "ERR\|^W" | grep -i wifiDebug; }
# Proposal 5/6 GHz (TODO 93, DW3.9): channel and width per AP. apA, apB, apC hear each other with -50 dBm, at apC a
# foreign 80 MHz network on 36-48; apA/apB measure 20 dBm (below 23: limit of the radio, no power bonus), apC without a
# measurement (30 dBm possible on 100-112). Wide: two 80 MHz blocks for three APs -> apC 100-112 with 80 (DFS 20),
# apA/apB 40 each on 36-48 (width 2 x 20) = 60; currently all with 80, apA/apB in the same block (2 x 90) + DFS 20 = 200
mgr ':global cfmScanBlk; :put ("BL=" . [:tostr [$cfmScanBlk "5700/ax/eeCe"]] . "|" . [:tostr [$cfmScanBlk "2412/ax/"]] . "|" . [:tostr [$cfmScanBlk "5200/ax/eCee"]])' | grep -q "BL=5650;5730|2402;2422|5170;5250" && ok "block of a channel from the scan (5700/ax/eeCe -> 5650-5730)" || bad "cfmScanBlk"
# Additions behind the letters (monitor on hardware: "5500/ax/Ceee/D" DFS, "/I") do not count (TODO 95)
out=$(mgr ':global cfmScanBlk; :put ("BL=" . [:tostr [$cfmScanBlk "5500/ax/Ceee/D"]] . "|" . [:tostr [$cfmScanBlk "5660/ax/Ce/I"]] . "|" . [:tostr [$cfmScanBlk "5180/ax/D"]])')
echo "$out" | grep -q "BL=5490;5570|5650;5690|5170;5190" && ok "block of a channel with suffix /D or /I (5500/ax/Ceee/D -> 5490-5570, TODO 95)" || { bad "cfmScanBlk with /D"; echo "$out"; }
mgr ':global cfmWrite; $cfmWrite "cfm/state/wifiscan.json" ("{\"band\":\"5\",\"t\":\"e2e\",\"own\":{\"m00:00:00:00:0A:01\":\"apA\",\"m00:00:00:00:0B:01\":\"apB\",\"m00:00:00:00:0C:01\":\"apC\"},\"pw\":{\"apA\":{\"ch\":\"5180/ax/Ceee\",\"f\":5180,\"tx\":20},\"apB\":{\"ch\":\"5200/ax/eCee\",\"f\":5200,\"tx\":20},\"apC\":{\"ch\":\"5500/ax/Ceee\",\"f\":5500}},\"aps\":{\"apA\":[[\"m00:00:00:00:0B:01\",\"E\",5200,-50],[\"m00:00:00:00:0C:01\",\"E\",5500,-50]],\"apB\":[[\"m00:00:00:00:0A:01\",\"E\",5180,-50],[\"m00:00:00:00:0C:01\",\"E\",5500,-50]],\"apC\":[[\"m00:00:00:00:0A:01\",\"E\",5180,-50],[\"m00:00:00:00:0B:01\",\"E\",5200,-50],[\"m00:00:00:00:00:99\",\"Nachbar\",5180,-60,5170,5250]]}}")' | grep -i "error"
out=$(mgr '$cfmWifiScan data=yes')
l=$(echo "$out" | grep "^$(txr "SCN015|SCN045" md="wide.*" cs="wide.*")")
echo "$out" | grep -q "^$(txr 'SCN013|SCN044' r=200 cur=200 cs=' *apA=5180/80 apB=5200/80 apC=5500/80.*' s=' *apA=5180/80 apB=5200/80 apC=5500/80.*')" && ok "Wi-Fi scan 5 GHz: current state with width and cost" || { bad "WLAN-Scan 5 GHz Aktuell"; echo "$out" | tail -9; }
# Channel before the scan (pre=, TODO 95) takes precedence over monitor values of the measurement; apC with the addition
# /D stays 80 MHz wide
o95=$(mgr ':global cfmJson; :global cfmScanPlan; :global cfmInvLoad; :local sc [$cfmJson "cfm/state/wifiscan.json"]; $cfmScanPlan sc=$sc nb=({}) aps=({"apA";"apB";"apC"}) bd="5" inv=[$cfmInvLoad] pre=({"apA-5g"="5240/ax/eeeC/D";"apC-5g"="5500/ax/Ceee/D"})')
echo "$o95" | grep -q "^$(txr SCN014 cs=" .*apA=5240/80 apB=5200/80 apC=5500/80.*")" && ok "Wi-Fi scan 5 GHz: current channel from the reading before the scan (pre=), /D does not count for the width" || { bad "cfmScanPlan pre="; echo "$o95" | grep -i "aktuell\|error"; }
# Pool of the template with three 80 MHz blocks (36-48, 52-64, 100-112; TODO 104): every AP gets its own
echo "$l" | grep -q "$KOSTEN 40 " && echo "$l" | grep -q "apC=55[0-6]0/80" && echo "$l" | grep -Eq "apA=5[123][0-9]0/80" && echo "$l" | grep -Eq "apB=5[123][0-9]0/80" && ok "Wi-Fi scan 5 GHz wide: apC 80 MHz on 100-112, apA/apB 80 MHz each on 36-48 and 52-64" || { bad "WLAN-Scan 5 GHz breit"; echo "$out" | tail -9; }
ba=$(echo "$l" | grep -o "apA=5[0-9]*" | cut -d= -f2); bb=$(echo "$l" | grep -o "apB=5[0-9]*" | cut -d= -f2)
[ -n "$ba" ] && [ -n "$bb" ] && [ $(( (ba - 5180) / 80 )) != $(( (bb - 5180) / 80 )) ] && ok "Wi-Fi scan 5 GHz wide: apA and apB in separate 80 MHz blocks" || bad "apA/apB overlap ($ba/$bb)"
echo "$out" | grep -q "^$(txr "SCN015|SCN045" md="robust " r="20" cs="robust " bc="20")" && echo "$out" | grep -A2 "^$VORSCHLAG wide" | grep -Eq 'wifi.rsc: "radios"=\{"apA"=\{"5"="5[123][0-9]0/(40|80)"\};"apB"' && ok "Wi-Fi scan 5 GHz: plan robust and radios line with width" || { bad "WLAN-Scan 5 GHz robust/radios"; echo "$out" | tail -9; }
# A list per AP replaces the pool (5640 weather radar is dropped with dfs 1min-cac, 5660/80 reaches beyond 5725), band
# off, pins of other bands stay in the line; all=yes adds all EU channels
mgr ':global e2eW [/file/get [/file/find name="cfm/work/wifi.rsc"] contents]; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW . ":set (\$cfmWifi->\"radios\") {\"apB\"={\"5\"=\"5640,5660,5680\";\"2\"=\"2437\"};\"apX\"={\"5\"=\"off\"}}\n")' >/dev/null
out=$(mgr '$cfmWifiScan data=yes')
echo "$out" | grep -q "^$(txr SCN010 ns=" apA 36 apB 4 apC 36")" && echo "$out" | grep -q "^$(txr "SCN015|SCN045" md="wide   " r="60" s=" apA=5[12][0-9]0/80 apB=56[68]0/40 apC=55[0-6]0/80.*" cs="wide   " bc="60")" && ok "Wi-Fi scan 5 GHz: list per AP, no block above 5725 MHz, no weather radar" || { bad "Wi-Fi scan 5 GHz list per AP"; echo "$out" | tail -9; }
echo "$out" | grep -q "^$(txr SCN014 cs=" apA=5180/80 $(txr SCN012 cs=apB=5200/80) apC=5500/80")" && echo "$out" | grep -A2 "^$(txr 'SCN015|SCN045' md='wide.*' cs='wide.*')" | grep -q '"apB"={"2"="2437";"5"="56[68]0/40"};"apC"={"5"="55[0-6]0/80"};"apX"={"5"="off"}}' && ok "Wi-Fi scan 5 GHz: current channel outside the list, radios line keeps the 2.4 GHz pin and band off" || { bad "current/radios line"; echo "$out" | grep "wifi.rsc\|Aktuell"; }
mgr '$cfmWifiScan data=yes all=yes' | grep -q "^$(txr SCN010 ns=" apA 42 apB 4 apC 42")" && ok "Wi-Fi scan 5 GHz all=yes: all EU channels" || bad "WLAN-Scan all=yes"
# dfs per AP (TODO 92): apB may use weather radar -> 5640 with 20, 40 and 80 MHz is added (4 -> 7), the line names the
# difference
mgr ':global e2eW; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW . ":set (\$cfmWifi->\"radios\") {\"apB\"={\"5\"=\"5640,5660,5680\"}}\n:set (\$cfmWifi->\"dfs\") {\"apB\"=\"10min-cac\"}\n")' >/dev/null
mgr '$cfmWifiScan data=yes' | grep -q "^$(txr SCN010 ns=" apA 36 apB 7 apC 36" dfo=", dfs 1min-cac, apB 10min-cac")" && ok "Wi-Fi scan 5 GHz: dfs per AP allows weather radar only for apB" || { bad "Wi-Fi scan dfs per AP"; mgr '$cfmWifiScan data=yes' | grep "^$(txr SCN010)"; }
mgr ':global e2eW; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eW' >/dev/null
# own APs heard weakly (-88 dBm): wide accepts the overlap for 80 MHz, robust does not - with the earlier pool (two 80
# MHz blocks for three APs; since TODO 104 the template has three)
mgr ':global e2eW; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW . ":set (\$cfmWifi->\"channels\"->\"5\"->\"freq\") \"5180,5200,5220,5240,5500,5520,5540,5560\"\n")' >/dev/null
mgr ':global cfmWrite; $cfmWrite "cfm/state/wifiscan.json" ("{\"band\":\"5\",\"t\":\"e2e\",\"own\":{\"m00:00:00:00:0A:01\":\"apA\",\"m00:00:00:00:0B:01\":\"apB\",\"m00:00:00:00:0C:01\":\"apC\"},\"pw\":{\"apA\":{\"f\":5180,\"tx\":20},\"apB\":{\"f\":5180,\"tx\":20},\"apC\":{\"f\":5180,\"tx\":20}},\"aps\":{\"apA\":[[\"m00:00:00:00:0B:01\",\"E\",5200,-88],[\"m00:00:00:00:0C:01\",\"E\",5500,-88]],\"apB\":[[\"m00:00:00:00:0A:01\",\"E\",5180,-88],[\"m00:00:00:00:0C:01\",\"E\",5500,-88]],\"apC\":[[\"m00:00:00:00:0A:01\",\"E\",5180,-88],[\"m00:00:00:00:0B:01\",\"E\",5200,-88]]}}")' | grep -i "error"
out=$(mgr '$cfmWifiScan data=yes')
echo "$out" | grep -q "^$(txr "SCN015|SCN045" md="wide   " r="48" cs="wide   " bc="48")" && echo "$out" | grep -q "$(txr SCN017 fo="0" ind="28" dm="20")" && echo "$out" | grep -q "^$(txr "SCN015|SCN045" md="robust " r="0" cs="robust " bc="0")" && ok "Wi-Fi scan 5 GHz: wide with, robust without overlap of own APs" || { bad "wide/robust"; echo "$out" | tail -7; }
mgr ':global e2eW; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eW' >/dev/null
# Power as EIRP (TODO 96): tx at the connector + antenna gain g. apA 17+6 = 23 = limit -> reserve up to 30 only assumed
# (1 per dB: 7 < DFS 20, apA stays on 36-48); apB 15+0 and apC 17 without g stay the limit of the radio. Without
# networks on 5 GHz a proposal nevertheless (free spectrum)
mgr ':global cfmWrite; $cfmWrite "cfm/state/wifiscan.json" ("{\"band\":\"5\",\"t\":\"e2e\",\"own\":{},\"pw\":{\"apA\":{\"ch\":\"5180/ax/Ceee\",\"f\":5180,\"tx\":17,\"g\":6},\"apB\":{\"ch\":\"5180/ax/Ceee\",\"f\":5180,\"tx\":15,\"g\":0},\"apC\":{\"ch\":\"5180/ax/Ceee\",\"f\":5180,\"tx\":17}},\"aps\":{\"apA\":[],\"apB\":[],\"apC\":[]}}")' | grep -i "error"
out=$(mgr '$cfmWifiScan data=yes')
echo "$out" | grep -q "^  $(txr SCN006 pl0="apA 5180: 17+6=23 dBm$(txr SCN051 x=23)")\$" && echo "$out" | grep -q "^  $(txr SCN005 pl0="apB 5180: 15+0=15 dBm$(txr SCN051 x=23)" cap=15)\$" && echo "$out" | grep -q "^  $(txr SCN005 pl0="$(txr SCN004 pl0='apC 5180: 17')$(txr SCN051 x=23)" cap=17)\$" && ok "Wi-Fi scan 5 GHz: power before the scan as EIRP with antenna gain (TODO 96)" || { bad "power EIRP"; echo "$out" | grep -A4 "^Leistung"; }
echo "$out" | grep -Eq "^$(txe "SCN015|SCN045" md="wide   " r="7" s=" apA=5[12][0-9]0/80 apB=5[12][0-9]0/80 apC=5[12][0-9]0/80.*" cs="wide   " bc="7")" && ok "Wi-Fi scan 5 GHz: without networks one proposal, assumed reserve (7 dB) does not outweigh the DFS penalty" || { bad "proposal free spectrum/EIRP"; echo "$out" | tail -7; }
# Search (TODO 96): five APs as at a real site (K = 4 per AP) - proposal never worse than the running plan
mgr ':global cfmWrite; $cfmWrite "cfm/state/wifiscan.json" ("{\"band\":\"5\",\"t\":\"e2e\",\"own\":{\"m00:00:00:00:0A:01\":\"apA\",\"m00:00:00:00:0B:01\":\"apB\",\"m00:00:00:00:0C:01\":\"apC\",\"m00:00:00:00:0D:01\":\"apD\",\"m00:00:00:00:0E:01\":\"apE\"},\"pw\":{\"apA\":{\"ch\":\"5500/ax/Ceee/D\",\"f\":5500,\"tx\":24,\"g\":6},\"apB\":{\"ch\":\"5180/ax/Ceee\",\"f\":5180,\"tx\":15,\"g\":8},\"apC\":{\"ch\":\"5180/ax/Ceee\",\"f\":5180,\"tx\":15,\"g\":8},\"apD\":{\"ch\":\"5180/ax/Ceee\",\"f\":5180,\"tx\":17,\"g\":6},\"apE\":{\"ch\":\"5500/ax/Ceee/D\",\"f\":5500,\"tx\":24,\"g\":6}},\"aps\":{\"apA\":[[\"m00:00:00:00:0C:01\",\"E\",5180,-53],[\"mAA:00:00:00:00:01\",\"X\",5220,-76]],\"apB\":[],\"apC\":[[\"m00:00:00:00:0A:01\",\"E\",5500,-53],[\"m00:00:00:00:0E:01\",\"E\",5500,-74],[\"mAA:00:00:00:00:02\",\"X\",5220,-78],[\"mAA:00:00:00:00:03\",\"Y\",5220,-78]],\"apD\":[],\"apE\":[[\"m00:00:00:00:0C:01\",\"E\",5180,-74],[\"m00:00:00:00:0B:01\",\"E\",5180,-93],[\"mAA:00:00:00:00:04\",\"Z\",5500,-83]]}}")' | grep -i "error"
out=$(mgr '$cfmWifiScan data=yes')
ka=$(echo "$out" | grep "^$(txr "SCN013|SCN014|SCN044")" | grep -o "$KOSTEN [0-9]*" | tr -dc 0-9); kb=$(echo "$out" | grep "^$(txr "SCN015|SCN045" md="wide.*" cs="wide.*")" | grep -o "$KOSTEN [0-9]*" | tr -dc 0-9)
[ -n "$ka" ] && [ -n "$kb" ] && [ "$kb" -le "$ka" ] && ok "Wi-Fi scan 5 GHz: five APs, wide ($kb) not worse than the running plan ($ka)" || { bad "search worse than current ($kb > $ka)"; echo "$out" | tail -8; }
echo "$out" | grep -A1 "^$(txr 'SCN015|SCN045' md='robust.*' cs='robust.*')" | grep -q "$(txr SCN017 fo="[0-9]*" ind="0")" && ! echo "$out" | grep "^$(txr "SCN015|SCN045" md="robust.*" cs="robust.*")" | grep -q "$(txr SCN016)" && ok "Wi-Fi scan 5 GHz robust: five APs without overlap of own APs" || { bad "robust five APs"; echo "$out" | grep -A1 "^$(txr 'SCN015|SCN045' md='robust.*' cs='robust.*')"; }
nd=$(echo "$out" | grep "^$(txr 'SCN015|SCN045')" | grep -o "=55[0-9]0/" | wc -l); [ "$nd" -le 6 ] && ok "Wi-Fi scan 5 GHz: not all APs on DFS ($nd of 10 pins in wide/robust)" || { bad "too much DFS ($nd)"; echo "$out" | grep "^$(txr 'SCN015|SCN045')"; }
# Radio at the SRD limit (TODO 124): apA measures 8+6=14 dBm on 5745 (limit 14), hears apB/apC on 5180 with -58. Up to
# 23 dBm the distance counts as measured - apA goes to 52-64 (DFS, 23 dBm) instead of staying on 5745
mgr ':global e2eW; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW . ":set (\$cfmWifi->\"channels\"->\"5\"->\"freq\") \"5180,5200,5220,5240,5260,5280,5300,5320,5745,5765,5785,5805\"\n")' >/dev/null
mgr ':global cfmWrite; $cfmWrite "cfm/state/wifiscan.json" ("{\"band\":\"5\",\"t\":\"e2e\",\"own\":{\"m00:00:00:00:0A:01\":\"apA\",\"m00:00:00:00:0B:01\":\"apB\",\"m00:00:00:00:0C:01\":\"apC\"},\"pw\":{\"apA\":{\"ch\":\"5745/ax/Ceee\",\"f\":5745,\"tx\":8,\"g\":6},\"apB\":{\"ch\":\"5180/ax/Ceee\",\"f\":5180,\"tx\":15,\"g\":8},\"apC\":{\"ch\":\"5180/ax/Ceee\",\"f\":5180,\"tx\":15,\"g\":8}},\"aps\":{\"apA\":[[\"m00:00:00:00:0B:01\",\"E\",5180,-58],[\"m00:00:00:00:0C:01\",\"E\",5180,-58],[\"mAA:00:00:00:00:01\",\"X\",5220,-72]],\"apB\":[[\"m00:00:00:00:0A:01\",\"E\",5745,-65]],\"apC\":[[\"m00:00:00:00:0A:01\",\"E\",5745,-65]]}}")' | grep -i "error"
out=$(mgr '$cfmWifiScan data=yes')
echo "$out" | grep -q "^  $(txr SCN052 pl0="apA 5745: 8+6=14 dBm$(txr SCN051 x=14)")\$" && ok "Wi-Fi scan 5 GHz: radio at the SRD limit - up to 23 dBm as measured (TODO 124)" || { bad "power line SRD limit"; echo "$out" | grep -A4 "^$(txr SCN011 pwl=)"; }
echo "$out" | grep -Eq "^$(txe "SCN015|SCN045" md="wide   " r="[0-9]+" s=" apA=5[23][0-9]0/80 .*" cs="wide   " bc="[0-9]+")" && ok "Wi-Fi scan 5 GHz: apA leaves 5745 (14 dBm) for 52-64 (23 dBm, DFS)" || { bad "apA stays on SRD"; echo "$out" | tail -7; }
mgr ':global e2eW; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eW' >/dev/null
# DFS during the scan (TODO 104, DW3.9.3): class per channel (0 without, 1 DFS, 2 weather radar), order without DFS
# first; a radio without an interface (CHR) does not wait; a measuring point with 0 networks is computed with the
# foreign networks of its neighbors
out=$(mgr ':global cfmScanDfs; :local o ""; :foreach c in={"5180/ax/Ceee";"5500/ax/Ceee/D";"5620/ax/Ce";"5660/ax/Ce";"5240/ax/eeeC";"5260/ax";"5975/ax";"2412/ax"} do={ :set o ($o . [$cfmScanDfs $c]) }; :put ("DFS=" . $o)')
echo "$out" | grep -q "DFS=01210100" && ok "Wi-Fi scan: DFS class per channel (5500 DFS, 5620/40 weather radar, 5240/80 none, TODO 104)" || { bad "cfmScanDfs"; echo "$out"; }
out=$(mgr ':global cfmScanWait; :put ("W=" . [$cfmScanWait ips=({"127.0.0.1"}) n="apQ-5g" bd="5" max=90 first=0 ap="apQ"])')
echo "$out" | grep -q "W=0" && ok "Wi-Fi scan: no radio under that name - no waiting for the CAC" || { bad "cfmScanWait without interface"; echo "$out"; }
mgr ':global cfmWrite; $cfmWrite "cfm/state/wifiscan.json" ("{\"band\":\"5\",\"t\":\"e2e\",\"own\":{\"m00:00:00:00:0A:01\":\"apA\",\"m00:00:00:00:0B:01\":\"apB\",\"m00:00:00:00:0C:01\":\"apC\"},\"pw\":{},\"aps\":{\"apA\":[],\"apB\":[[\"m00:00:00:00:0A:01\",\"E\",5500,-60],[\"mAA:00:00:00:00:01\",\"X\",5180,-50],[\"mAA:00:00:00:00:02\",\"Z\",5180,-70]],\"apC\":[[\"mAA:00:00:00:00:03\",\"Y\",5500,-50],[\"mAA:00:00:00:00:02\",\"Z\",5180,-60]]}}")' | grep -i "error"
out=$(mgr '$cfmWifiScan data=yes')
echo "$out" | grep -q "^$(tx SCN022 ap=apA l=2 wie="$(tx SCN020)" nm=apB | sed "s/ ([^)]*) - / .* - /")$" && echo "$out" | grep -q "^$(txr SCN038 ap=".*apA  *" row=" 5180:2/-50.*")" && ok "Wi-Fi scan: measuring point without networks counts the foreign networks of the neighbor that hears it (TODO 104)" || { bad "measuring point without networks"; echo "$out" | head -5; }
mgr ':global cfmJson; :local s [$cfmJson "cfm/state/wifiscan.json"]; :put ("N=" . [:len ($s->"aps"->"apA")])' | grep -q "N=0" && ok "Wi-Fi scan: measurement file stays as measured (apA without networks)" || bad "measurement file changed"
# 6 GHz (PSC, no DFS): without channels 6 no proposal; with pool 5975,6055,6135 two 160 MHz blocks for two APs, apB
# avoids the foreign network on 6135
mgr ':global cfmWrite; $cfmWrite "cfm/state/wifiscan.json" ("{\"band\":\"6\",\"t\":\"e2e\",\"own\":{\"m00:00:00:00:0A:02\":\"apA\",\"m00:00:00:00:0B:02\":\"apB\"},\"aps\":{\"apA\":[[\"m00:00:00:00:0B:02\",\"E\",6135,-55]],\"apB\":[[\"m00:00:00:00:0A:02\",\"E\",5975,-55],[\"m00:00:00:00:00:98\",\"N\",6135,-70,6105,6185]]}}")' | grep -i "error"
mgr '$cfmWifiScan data=yes' | grep -q "$(txr SCN002 bd='6')" && ok "Wi-Fi scan 6 GHz without channels 6: no proposal" || bad "Wi-Fi scan 6 GHz without channels"
mgr ':global e2eW [/file/get [/file/find name="cfm/work/wifi.rsc"] contents]; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW . ":set (\$cfmWifi->\"channels\"->\"6\") {\"band\"=\"6ghz-ax\";\"freq\"=\"5975,6055,6135\";\"width\"=\"20/40/80/160mhz\";\"sec\"=\"wpa3-psk\";\"pmf\"=\"required\"}\n")' >/dev/null
out=$(mgr '$cfmWifiScan data=yes')
echo "$out" | grep -q "^$(txr 'SCN015|SCN045' md='wide   ' cs='wide   ' r=0 bc=0 s=' *apA=6135/160 apB=\(5975\|6055\)/160.*')" && ok "Wi-Fi scan 6 GHz: two 160 MHz blocks, apB avoids the foreign network" || { bad "WLAN-Scan 6 GHz"; echo "$out" | tail -6; }
# 6 GHz without measured networks (TODO 96, hardware: two APs heard nothing): proposal with full width
mgr ':global cfmWrite; $cfmWrite "cfm/state/wifiscan.json" ("{\"band\":\"6\",\"t\":\"e2e\",\"own\":{},\"aps\":{\"apA\":[],\"apB\":[]}}")' | grep -i "error"
mgr '$cfmWifiScan data=yes' | grep -Eq "^$(txe "SCN015|SCN045" md="wide   " r="0" s=" apA=[0-9]+/160 apB=[0-9]+/160.*" cs="wide   " bc="0")" && ok "Wi-Fi scan 6 GHz: free spectrum, proposal with 160 MHz" || { bad "WLAN-Scan 6 GHz leer"; mgr '$cfmWifiScan data=yes' | tail -4; }
mgr ':global e2eW; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eW' >/dev/null
mgr ':global cfmWrite; $cfmWrite "cfm/state/wifiscan.json" ("{\"band\":\"2\",\"t\":\"e2e\",\"own\":{},\"aps\":{\"apA\":[],\"apB\":[]}}")' | grep -i "error" 
mgr '$cfmWifiScan data=yes' | grep -q "$(txr SCN023)" && ok "Wi-Fi scan data=yes without networks: no proposal" || bad "Wi-Fi scan data=yes without networks"
r 1 '/file/remove [find where name="cfm/state/wifiscan.json"]' >/dev/null
expect 1 '[:tostr [/interface/wifi/channel/get [find name="cfm-5g"] reselect-time]] = "03:00:00" and [/interface/wifi/channel/get [find name="cfm-5g"] skip-dfs-channels] = "10min-cac"' "cm1: channel profile 5 GHz with nightly reselection, dfs 1min-cac (without weather radar)"
# Per AP (TODO 72, DW3.7): pool per AP (list in radios), txPower, band off ("off" -> rule action=none)
mgr ':global e2eW7 [/file/get [/file/find name="cfm/work/wifi.rsc"] contents]; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW7 . ":set (\$cfmWifi->\"radios\") {\"cm1\"={\"5\"=\"5180,5200,5220\";\"2\"=\"off\"}}\n:set (\$cfmWifi->\"txPower\") {\"cm1\"={\"5\"=17}}\n:set (\$cfmWifi->\"dfs\") {\"cm1\"=\"no-cac\"}\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" radios/txPower" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 applied v$rv (pool per AP, txPower, band off)" || { bad "cm1 Apply v$rv"; r 1 '/log/print where message~"^cfm-"' | tail -6; }
expect 1 '[:tostr [/interface/wifi/channel/get [find name="cfm-5g-cm1"] frequency]] = "5180;5200;5220" and [/interface/wifi/configuration/get [find name="cfm-m5-cm1"] channel] = "cfm-5g-cm1" and [/interface/wifi/configuration/get [find name="cfm-m5-cm1"] tx-power] = 17' "cm1: pool per AP and txPower in its own master configuration"
expect 1 '[/interface/wifi/channel/get [find name="cfm-5g-cm1"] skip-dfs-channels] = "all" and [/interface/wifi/channel/get [find name="cfm-5g"] skip-dfs-channels] = "10min-cac"' "cm1: dfs per AP no-cac -> skip-dfs-channels all on its own channel, band stays 1min-cac (DW3.10)"
expect 1 '[:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov" and action=none and identity-regexp="^cm1\$" and supported-bands=2ghz-ax]] = 1 and [:len [/interface/wifi/configuration/find where name="cfm-m2-cm1"]] = 0' "cm1: band 2 off - rule without provisioning, no own configuration"
expect 1 '[:pick [/interface/wifi/provisioning/find where comment~"^cfm:wprov"] 0] = [:pick [/interface/wifi/provisioning/find where comment~"^cfm:wprov" and action=none] 0]' "cm1: band-off rule first, before the general rules"
n0=$(r 1 ':put [:len [/log/find where message~"^cfm-APL062 .*/interface/wifi/(channel|configuration|provisioning)"]]' | tail -1 | tr -dc 0-9)
applied cm1 && ok "cm1 applied again (pool per AP)" || bad "cm1: $(stat cm1 res)"
n1=$(r 1 ':put [:len [/log/find where message~"^cfm-APL062 .*/interface/wifi/(channel|configuration|provisioning)"]]' | tail -1 | tr -dc 0-9)
[ -n "$n0" ] && [ "$n0" = "$n1" ] && ok "cm1: pool per AP, txPower and band off stay unchanged on the second apply" || { bad "cm1: second apply changes Wi-Fi objects ($n0 -> $n1)"; r 1 '/log/print where message~"^cfm-APL062 .*/interface/wifi"' | tail -4; }
mgr ':global e2eW7; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW7 . ":set (\$cfmWifi->\"radios\") {\"cm1\"={\"5\"=\"5500/40\"}}\n:set (\$cfmWifi->\"be\") {\"cm1\"=\"5\"}\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" ohne txPower" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 applied v$rv (txPower removed)" || bad "cm1 Apply v$rv"
expect 1 '[:len [:tostr [/interface/wifi/configuration/get [find name="cfm-m5-cm1"] tx-power]]] = 0 and [:len [/log/find where message~"^cfm-WIF015 .*cfm-m5-cm1"]] >= 1 and [:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov" and action=none]] = 0' "cm1: txPower and band off removed again"
expect 1 '[:tostr [/interface/wifi/channel/get [find name="cfm-5g-cm1"] frequency]] = "5500" and [/interface/wifi/channel/get [find name="cfm-5g-cm1"] width] = "20/40mhz"' "cm1: pin with width 5500/40 -> channel 5500, width 20/40mhz (DW3.8)"
expect 1 '[/interface/wifi/channel/get [find name="cfm-5g-cm1"] skip-dfs-channels] = "10min-cac"' "cm1: pin without dfs per AP inherits dfs of the band (1min-cac -> skip-dfs-channels 10min-cac)"
# Wi-Fi 7 per AP (DW3.11): be on its own channel and in the rule of the AP, the generic ones stay ax
expect 1 '[/interface/wifi/channel/get [find name="cfm-5g-cm1"] band] = "5ghz-be" and [/interface/wifi/channel/get [find name="cfm-5g"] band] = "5ghz-ax" and [:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov" and identity-regexp="^cm1\$" and supported-bands=5ghz-be and master-configuration="cfm-m5-cm1"]] = 1 and [:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov" and !identity-regexp and supported-bands=5ghz-ax]] = 1' "cm1: be per AP -> channel 5ghz-be and rule supported-bands=5ghz-be, generic rule 5ghz-ax (DW3.11)"
# MLO protection (TODO 48): with capsmanRadios and MLO own rules of the CAPsMAN without MLO, the others with it (dry run
# render)
out=$(r 1 ':global cfmHost; :global cfmWifi; :global cfmDry; :global cfmWifiRender; :local h $cfmHost; :local w $cfmWifi; :local d $cfmDry; :set ($cfmHost->"capsmanRadios") "yes"; :set ($cfmWifi->"ssids"->($cfmWifi->"master")->"mlo") "enabled"; :set cfmDry true; :local pl [$cfmWifiRender]; :set cfmDry $d; :set cfmHost $h; :set cfmWifi $w; :local me [/system/identity/get name]; :local a 0; :local b 0; :local c 0; :foreach p in=$pl do={ :if (($p->"identity-regexp") = ("^" . $me . "\$")) do={ :if (($p->"multi-link-mode") = "disabled") do={ :set a ($a + 1) } else={ :set c ($c + 1) } } else={ :if (($p->"multi-link-mode") = "master") do={ :set b ($b + 1) } } }; :put ("NOMLO " . $a . " MLO " . $b . " FALSCH " . $c)' | tr -d '\r' | grep "^NOMLO")
echo "$out" | grep -Eq "^NOMLO [1-9][0-9]* MLO [1-9][0-9]* FALSCH 0$" && ok "MLO protection: with capsmanRadios own rules of the CAPsMAN without MLO, other master ($out)" || bad "MLO protection: $out"
out=$(mgr ':global cfmCheck; :global e2eW7; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW7 . ":set (\$cfmWifi->\"radios\") {\"cm1\"={\"2\"=\"off\";\"5\"=\"off\"};\"sw1\"={\"5\"=\"2412\";\"2\"=\"kanal1\"}}\n:set (\$cfmWifi->\"txPower\") {\"cm1\"={\"5\"=40;\"2\"=10}}\n:set (\$cfmWifi->\"others\") {\"zb\"={\"type\"=\"zigbee\";\"ch\"=18}}\n:set (\$cfmWifi->\"radios\"->\"cm2\") {\"2\"=\"2412,2437\";\"5\"=\"5660/80\"}\n:set (\$cfmWifi->\"radios\"->\"ph1\") {\"5\"=\"5660/40\";\"2\"=\"2437/80\"}\n:set (\$cfmWifi->\"channels\"->\"5\"->\"freq\") \"5180,5500,5660\"\n:set (\$cfmWifi->\"be\") {\"cm1\"=\"5\";\"sw1\"=\"5,7\";\"cm2\"={\"5\"=\"yes\"}}\n"); :local ck [$cfmCheck]')
echo "$out" | grep -q "${FEHLER}cfm-CHW052 .*sw1.*7" && echo "$out" | grep -q "${FEHLER}cfm-CHW051.*cm2" && echo "$out" | grep -q "${WARNUNG}cfm-CHW053 .*cm1 5" && echo "$out" | grep -q "${WARNUNG}cfm-CHW050.*sw1" && ok "\$cfmCheck: be per AP - band missing, no text, band off, AP without role (DW3.11)" || { bad "check be"; echo "$out" | grep -i " be "; }
echo "$out" | grep -q "${FEHLER}cfm-CHW031.*sw1.*5.*2412" && echo "$out" | grep -q "${FEHLER}cfm-CHW029.*sw1.*2.*kanal1" && ok "\$cfmCheck: radios with wrong frequency and wrong value" || { bad "check radios"; echo "$out" | grep -i radios; }
echo "$out" | grep -q "${FEHLER}cfm-CHW058.*cm1.*5.*40" && echo "$out" | grep -q "${WARNUNG}cfm-CHW059 .*cm1 2" && echo "$out" | grep -q "${WARNUNG}cfm-CHW040.*cm1" && ok "\$cfmCheck: txPower outside 1-30, txPower on band off, all bands off" || { bad "check txPower/off"; echo "$out" | grep -i "txPower\|off"; }
# radios/txPower for the CAPsMAN without a role warning, for sw1 with one (TODO 95)
! echo "$out" | grep -q "$(txr 'CHW027|CHW044|CHW050|CHW055' apn=cm1)" && echo "$out" | grep -q "${WARNUNG}cfm-CHW027 .*sw1" && ok "\$cfmCheck: radios/txPower on the CAPsMAN without role warning, on sw1 with" || { bad "role warning radios/txPower"; echo "$out" | grep -i "ohne Rolle"; }
echo "$out" | grep -q "${WARNUNG}cfm-CHW068.*cm2.*2437.*zb" && ! echo "$out" | grep -q "cfm-CHW068.*cm2.*2412" && ok "\$cfmCheck: pool per AP covers the Zigbee channel (only the affected frequency)" || { bad "pool/Zigbee"; echo "$out" | grep -i "zb"; }
echo "$out" | grep -q "^${HINWEIS}cfm-CHW087 .*(.*5500,5660; .*cm2 5660, ph1 5660)" && ! echo "$out" | grep -q "$(tx CHK065 err= warn= | awk '{print $NF}').*DFS" && ok "\$cfmCheck: DFS in the pool and in radios (with width) as a note (DW3.6)" || { bad "note DFS missing"; echo "$out" | grep -i "dfs\|Prüfung:"; }
echo "$out" | grep -q "${FEHLER}cfm-CHW034 .*cm2 5=5660/80: 5660 MHz.*80 MHz.*5650-5730 MHz" && ! echo "$out" | grep -q "radios ph1 5=5660/40:" && echo "$out" | grep -q "${FEHLER}cfm-CHW030.*ph1.*2437/80" && ok "\$cfmCheck: pin above 5725 MHz refused, 5660/40 allowed, 2.4 GHz at most 40 MHz (DW3.8)" || { bad "check width per AP"; echo "$out" | grep -i "radios\|5725"; }
echo "$out" | grep -q "${WARNUNG}cfm-CHW084.*5660.*80" && ok "\$cfmCheck: pool with block above 5725 MHz as warning (DW3.8)" || { bad "warning pool 5725 missing"; echo "$out" | grep -i "channels\|5725"; }
# DFS per AP (TODO 92, DW3.10): dfs only for 5 GHz, dfs per AP without a band, pin on weather radar rejected with
# 1min-cac, 10min-cac on an AP with a fallback (role ap, device only in the inventory) as a warning
out=$(mgr ':global cfmCheck; :global e2eW7; :global e2eI [/file/get [/file/find name="cfm/meta/inventory.rsc"] contents]; /file/set [/file/find name="cfm/meta/inventory.rsc"] contents=($e2eI . ":set (\$cfmInv->\"ap9\") {\"serial\"=\"SERIAL-AP9\";\"role\"=\"ap\";\"ring\"=2;\"ip\"=\"192.168.10.98\"}\n"); /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW7 . ":set (\$cfmWifi->\"channels\"->\"2\"->\"dfs\") \"no-cac\"\n:set (\$cfmWifi->\"radios\") {\"cm2\"={\"5\"=\"5620\"};\"ph1\"={\"5\"=\"5620,5500\"};\"ap9\"={\"5\"=\"5620/20\"}}\n:set (\$cfmWifi->\"dfs\") {\"cm1\"={\"5\"=\"no-cac\"};\"sw1\"=\"5min\";\"ap9\"=\"10min-cac\"}\n"); :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; :foreach e in=($ck->"warn") do={ :put ("WARN " . $e) }; /file/set [/file/find name="cfm/meta/inventory.rsc"] contents=$e2eI')
echo "$out" | grep -q "ERR cfm-CHW041.*2" && ok "\$cfmCheck: dfs only at 5 GHz" || { bad "check dfs only 5 GHz"; echo "$out" | grep -i "dfs"; }
echo "$out" | grep -q "ERR cfm-CHW045 .*cm1" && echo "$out" | grep -q "ERR cfm-CHW046 .*sw1=5min" && ok "\$cfmCheck: dfs per AP without band, unknown value" || { bad "check dfs per AP"; echo "$out" | grep -i "dfs"; }
echo "$out" | grep -q "ERR cfm-CHW038 .*cm2 5=5620: 5620 MHz.*80 MHz.*5570-5650 MHz.*10 min CAC.*dfs=1min-cac" && echo "$out" | grep -q "WARN cfm-CHW039 .*ph1 5=5620,5500: 5620 MHz" && ! echo "$out" | grep -q "radios ap9 5=" && ok "\$cfmCheck: pin on weather radar with 1min-cac an error, in a list a warning, allowed with dfs per AP" || { bad "check pin/weather radar"; echo "$out" | grep -i "radios"; }
echo "$out" | grep -q "WARN cfm-CHW048.*ap9" && ok "\$cfmCheck: weather radar on an AP with fallback as warning" || { bad "warning 10min-cac/fallback"; echo "$out" | grep -i "fallback\|dfs"; }
expect 1 '[:typeof [:find [/file/get [/file/find name="cfm/meta/inventory.rsc"] contents] "SERIAL-AP9"]] = "nil"' "inventory restored after the DFS check"
mgr ':global e2eW7; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eW7' >/dev/null
# PPSK: second passphrase on the IoT SSID leads into VLAN 40
mgr ':global e2eW [/file/get [/file/find name="cfm/work/wifi.rsc"] contents]; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW . ":set (\$cfmWifi->\"ppsk\") {\"iot\"={\"gast\"={\"vlan\"=40;\"isolation\"=\"yes\"}}}\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" PPSK" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 applied v$rv (PPSK)" || { bad "cm1 Apply v$rv"; r 1 '/log/print where message~"^cfm-"' | tail -6; }
expect 1 '[:len [/interface/wifi/security/multi-passphrase/find where comment="cfm:mpp:iot.gast" and vlan-id=40]] = 1 and [/interface/wifi/security/get [find name="cfm-iot"] multi-passphrase-group] = "cfm-iot"' "cm1: multi-passphrase for VLAN 40 on the IoT SSID"
# A new PPSK entry requests the secret push (hardware 2026-11-28: a secret set before the release never arrived
# otherwise)
expect 1 '[:len [/log/find where message~"^cfm-WIF012 .*iot.gast"]] >= 1' "cm1: new PPSK entry requests the secret push"
mgr '$cfmSecret key=ppsk.iot.gast value="PPSK-Gast-2026"; :global cfmSecretPush; $cfmSecretPush host=cm1' >/dev/null
expect 1 '[/interface/wifi/security/multi-passphrase/get [find comment="cfm:mpp:iot.gast"] passphrase] = "PPSK-Gast-2026"' "PPSK passphrase set by secret push"
# Normal passphrase of the SSID as a group entry without a VLAN (DW2.2.1): otherwise RouterOS ignores the one of the
# profile
expect 1 '[:len [/interface/wifi/security/multi-passphrase/find where comment="cfm:mpp:iot" and group="cfm-iot"]] = 1 and [:len [:tostr [/interface/wifi/security/multi-passphrase/get [find comment="cfm:mpp:iot"] vlan-id]]] = 0' "cm1: PPSK group contains the normal passphrase (entry without vlan-id)"
mgr '$cfmSecret key=psk.iot value="lab-iot-psk-1"; :global cfmSecretPush; $cfmSecretPush host=cm1' >/dev/null
expect 1 '[/interface/wifi/security/multi-passphrase/get [find comment="cfm:mpp:iot"] passphrase] = "lab-iot-psk-1" and [/interface/wifi/security/get [find name="cfm-iot"] passphrase] = "lab-iot-psk-1"' "secret push sets the normal passphrase in profile and group entry"
# The role aligns a differing entry with the profile; a second run changes nothing any more. First wait for the
# follow-up apply of the secret push: its late report made applied return before the forced run, and the entry still had
# the wrong value (lab 2026-12-07, 1 of 16 runs)
for _ in $(seq 1 40); do r 1 ':put ([:len [/system/script/job/find where script="cfm-agent"]] + [:len [/system/scheduler/find where name~"^cfm-mgr-follow"]])' | tail -1 | grep -qx 0 && break; sleep 3; done
r 1 '/interface/wifi/security/multi-passphrase/set [find comment="cfm:mpp:iot"] passphrase="falsch-12345"' >/dev/null
applied cm1 && ok "cm1 applied again (entry differed)" || bad "cm1: $(stat cm1 res)"
expect 1 '[/interface/wifi/security/multi-passphrase/get [find comment="cfm:mpp:iot"] passphrase] = "lab-iot-psk-1" and [:len [/log/find where message~"^cfm-WIF013 .*iot"]] >= 1' "cm1: role aligns the group entry with the profile"
# Length of the passphrases (TODO 49, DW2.2.2): on an SSID with PPSK RouterOS refuses anything outside 8-64 (error), for
# WPA2 without PPSK a warning, for WPA3 alone nothing. The values only go into the vault (same version, no secret push)
r 1 '/file/remove [find where name="e2e-pw.rsc"]; :onerror e in={ /interface/wifi/security/multi-passphrase/add group="e2epw" passphrase="kurz123" } do={ :put ("PPSK7 " . $e) }; /interface/wifi/security/multi-passphrase/remove [find where group="e2epw"]' 2>/dev/null | grep -q "PPSK7 .*shorter than 8" && ok "RouterOS refuses a PPSK passphrase with 7 characters" || bad "RouterOS takes a PPSK passphrase with 7 characters - check DW2.2.2"
pwck() { # pwck <psk.main> <psk.iot> <ppsk.iot.gast> [sec of main] -> CHW090/CHW091 with vault key, one per line
  mgr ':global cfmVaultSet; :global cfmVaultGet; :global cfmCheck; :local o ({}); :foreach k in={"psk.main";"psk.iot";"ppsk.iot.gast"} do={ :set ($o->$k) [$cfmVaultGet $k] }; :local f [/file/find name="cfm/work/wifi.rsc"]; :local w [/file/get $f contents]; :if ("'"${4:-}"'" != "") do={ /file/set $f contents=($w . ":set (\$cfmWifi->\"ssids\"->\"main\"->\"sec\") \"'"${4:-}"'\"\n") }; $cfmVaultSet "psk.main" "'"$1"'"; $cfmVaultSet "psk.iot" "'"$2"'"; $cfmVaultSet "ppsk.iot.gast" "'"$3"'"; :local c [$cfmCheck]; :foreach k,v in=$o do={ $cfmVaultSet $k $v }; /file/set $f contents=$w; :foreach e in=($c->"err") do={ :put ("ERR " . $e) }; :foreach e in=($c->"warn") do={ :put ("W " . $e) }' | grep -E '^(ERR|W) cfm-CHW09|kurz123' | grep -oE '^(ERR|W) cfm-CHW09[01]|(psk|ppsk)\.[a-z.]+:|kurz123' | tr -d ':' | paste -sd' ' | sed 's/ \(ERR\|W\) /\n\1 /g' | sort; }
c63=$(printf 'a%.0s' $(seq 1 63))
out=$(pwck kurz123 kurz123 kurz123)
[ "$out" = "$(printf 'ERR cfm-CHW091 ppsk.iot.gast\nERR cfm-CHW091 psk.iot\nW cfm-CHW090 psk.main')" ] && ok "\$cfmCheck: 7 characters: error with PPSK, warning for WPA2, no passphrase in the text" || { bad "passphrase length 7"; echo "$out"; }
out=$(pwck "${c63}b" "${c63}b" "${c63}b")
[ "$out" = "$(printf 'W cfm-CHW090 ppsk.iot.gast\nW cfm-CHW090 psk.iot\nW cfm-CHW090 psk.main')" ] && ok "\$cfmCheck: 64 characters: warning, also with PPSK" || { bad "passphrase length 64"; echo "$out"; }
out=$(pwck "${c63}bc" "${c63}bc" "${c63}bc" wpa3-psk)
[ "$out" = "$(printf 'ERR cfm-CHW091 ppsk.iot.gast\nERR cfm-CHW091 psk.iot')" ] && ok "\$cfmCheck: 65 characters: error with PPSK, nothing for WPA3 alone" || { bad "passphrase length 65 / WPA3"; echo "$out"; }
[ -z "$(pwck acht8888 "$c63" acht8888)" ] && ok "\$cfmCheck: 8 and 63 characters without a message" || bad "message at 8 or 63 characters: $(pwck acht8888 "$c63" acht8888)"
expect 1 '[/ppp/secret/get [find name="cfm:psk.iot"] password] = "lab-iot-psk-1" and [/ppp/secret/get [find name="cfm:ppsk.iot.gast"] password] = "PPSK-Gast-2026"' "vault restored after the length checks"
# Diagnosis for the rare failure "no answer from the dry run" (7.25.2, 2 of ~7 runs, APL015 from agent.rsc): cfm log
# with time, jobs, agent configuration and per manager a fetch of the plan manifest by hand. E2E_DIAG_MARK: file that
# the failure creates (a repeat loop then stops the VMs)
ppskdiag() {
  echo "--- Diagnose ppskOnly $(date +%T)"
  r 1 '/log/print where topics~"script" and message~"^cfm-(APL|AUT0[01]|SHW|MGR)"' | tail -40
  r 1 '/system/script/job/print; :foreach x in=[/system/scheduler/find where name~"^cfm-"] do={ :put ("sched " . [/system/scheduler/get $x name] . " " . [/system/scheduler/get $x interval] . " next=" . [/system/scheduler/get $x next-run]) }; :global cfmConf; :put ("conf " . [:tostr $cfmConf])'
  r 1 ':global cfmConf; :foreach f in=[/file/find where name~"/plan/m/.*\\.mf\$"] do={ :local n [/file/get $f name]; :local rel [:pick $n ([:find $n "/plan/"] + 1) [:len $n]]; :foreach m in=($cfmConf->"mgrs") do={ :onerror e in={ /tool/fetch url=("sftp://" . $m . "/" . ($cfmConf->"path") . "/" . $rel) user=($cfmConf->"user") dst-path="e2e-diag.mf" as-value; :put ("fetch " . $m . " " . $rel . " ok") } do={ :put ("fetch " . $m . " " . $rel . " ERR " . $e) } } }; /file/remove [find name="e2e-diag.mf"]'
  [ -n "$E2E_DIAG_MARK" ] && date +%T > "$E2E_DIAG_MARK"
  echo "--- end of diagnosis"
}
# ppskOnly: no entry for the normal passphrase (the dry run shows the removal); checks
mgr ':global e2eWp [/file/get [/file/find name="cfm/work/wifi.rsc"] contents]; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eWp . ":set (\$cfmWifi->\"ssids\"->\"iot\"->\"ppskOnly\") \"yes\"\n")' >/dev/null
# First let the agent on cm1 finish (follow-up apply/secret push after the apply): otherwise "no answer from the dry
# run"
for _ in $(seq 1 40); do r 1 ':put ([:len [/system/script/job/find where script="cfm-agent"]] + [:len [/system/scheduler/find where name~"^cfm-mgr-follow"]])' | tail -1 | grep -qx 0 && break; sleep 3; done
out=$(mgr '$cfmPlan host=cm1')
echo "$out" | grep -q "$(txr APL064 m="/interface/wifi/security/multi-passphrase" k="mpp:iot.*")" && ! echo "$out" | grep -q "mpp:iot.gast$" && ok "ppskOnly: dry run removes only the entry of the normal passphrase" || { bad "ppskOnly in the dry run"; echo "$out" | grep -i "mpp\|Plan\|Probelauf\|Fehler\|failure" | tail -5; echo "$out" | tail -3; mgr ':foreach f in=[/file/find where name~"/plan/m/"] do={ :put ("MF " . [/file/get $f name]) }' | head -5; ppskdiag; }
out=$(mgr ':global cfmCheck; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=([/file/get [/file/find name="cfm/work/wifi.rsc"] contents] . ":set (\$cfmWifi->\"ssids\"->\"main\"->\"ppskOnly\") \"yes\"\n:set (\$cfmWifi->\"ssids\"->\"guest\"->\"ppskOnly\") \"ja\"\n"); :foreach e in=([$cfmCheck]->"err") do={ :put ("ERR " . $e) }')
echo "$out" | grep -q "ERR cfm-CHW010.*main" && echo "$out" | grep -q "ERR cfm-CHW011.*main" && echo "$out" | grep -q "ERR cfm-CHW009.*guest" && ok "\$cfmCheck: ppskOnly on master, without ppsk, wrong value" || { bad "check ppskOnly"; echo "$out" | grep ERR | tail -4; }
mgr ':global e2eWp; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eWp' >/dev/null
# 6 GHz: security per band (only WPA3, PMF required) for master and slave SSID, MLO off (TODO 32)
mgr '/file/set [/file/find name="cfm/work/wifi.rsc"] contents=([/file/get [/file/find name="cfm/work/wifi.rsc"] contents] . ":set (\$cfmWifi->\"channels\"->\"6\") {\"band\"=\"6ghz-ax\";\"freq\"=\"5955,5975\";\"width\"=\"20/40/80mhz\";\"sec\"=\"wpa3-psk\";\"pmf\"=\"required\"}\n:set (\$cfmWifi->\"ssids\"->\"guest\"->\"bands\") \"2,5,6\"\n")' >/dev/null
# New band profile without a passphrase: the apply switches the CAPsMAN off and reports SV 0, $cfmFollow (scheduler
# cfm-mgr-follow after the push) pushes the secrets at once (found 2026-10-28). Block the tick for that (cfmSpTry)
mgr ':global cfmSpTry; :if ([:typeof $cfmSpTry] != "array") do={ :set cfmSpTry ({}) }; :set ($cfmSpTry->"cm1") [$cfmNow]' >/dev/null
rv=$(mgr '$cfmRelease msg=" 6 GHz" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 applied v$rv (6 GHz)" || { bad "cm1 Apply v$rv"; r 1 '/log/print where message~"^cfm-"' | tail -6; }
expect 1 '[:tostr [/interface/wifi/security/get [find name="cfm-main-6g"] authentication-types]] = "wpa3-psk" and [/interface/wifi/security/get [find name="cfm-main-6g"] management-protection] = "required" and [:tostr [/interface/wifi/security/get [find name="cfm-main"] authentication-types]] ~ "wpa2-psk"' "cm1: own security profile for 6 GHz (WPA3, PMF required), 2.4/5 GHz unchanged"
expect 1 '[/interface/wifi/configuration/get [find name="cfm-m6"] security] = "cfm-main-6g" and [/interface/wifi/configuration/get [find name="cfm-guest-6g"] security] = "cfm-guest-6g" and [:tostr [/interface/wifi/provisioning/get [find where supported-bands=6ghz-ax] slave-configurations]] ~ "cfm-guest-6g"' "cm1: master and slave configuration on 6 GHz with the band profile"
expect 1 '[:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov" and multi-link-mode=disabled]] = [:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov"]]' "cm1: MLO off in all provisioning rules"
for _ in $(seq 1 30); do r 1 ':put [:len [/interface/wifi/security/get [find name="cfm-main-6g"] passphrase]]' | tail -1 | grep -qx 0 || break; sleep 4; done
expect 1 '[/interface/wifi/security/get [find name="cfm-main-6g"] passphrase] = [/interface/wifi/security/get [find name="cfm-main"] passphrase] and [:len [/interface/wifi/security/get [find name="cfm-main"] passphrase]] > 0' "cm1: secret push sets the passphrase in the 6 GHz profile too"
expect 1 '[:len [/log/find where message~"^cfm-AUT001 cm1 .*v0"]] > 0 and [:tostr [/interface/wifi/capsman/get enabled]] ~ "yes|true"' "cm1: secret push right after the apply (\$cfmFollow), CAPsMAN on again"
for _ in $(seq 1 20); do r 1 ':put [:len [/system/scheduler/find where name="cfm-mgr-follow"]]' | tail -1 | grep -qx 0 && break; sleep 3; done
expect 1 '[:len [/system/scheduler/find where name="cfm-mgr-follow"]] = 0 and [:len [/file/find where name="cfm/meta/follow.dat"]] = 0' "cm1: cfm-mgr-follow removes itself after the message"
# MLO only on the master SSID (DW2.3.1) and Wi-Fi debug log (DU3.5) by release; afterwards both back
mgr ':global e2eWm [/file/get [/file/find name="cfm/work/wifi.rsc"] contents]; :global e2eGm [/file/get [/file/find name="cfm/work/global.rsc"] contents]; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eWm . ":set (\$cfmWifi->\"ssids\"->\"main\"->\"mlo\") \"enabled\"\n"); /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eGm . ":set (\$cfmG->\"wifiDebug\") {\"cm1\"=2000}\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" MLO Master, wifiDebug" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 applied v$rv (MLO on the master SSID, wifiDebug)" || { bad "cm1 Apply v$rv"; r 1 '/log/print where message~"^cfm-"' | tail -6; }
expect 1 '[:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov" and multi-link-mode=master]] = [:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov"]] and [:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov"]] > 0' "cm1: mlo on main -> multi-link-mode=master in all rules (DW2.3.1)"
expect 1 '[/system/logging/action/get [find name="cfmwdebug"] memory-lines] = 2000 and [/system/logging/action/get [find name="cfmwdebug"] target] = "memory" and [:len [/system/logging/find where action="cfmwdebug" and topics~"wireless" and topics~"debug"]] = 1' "cm1: wifiDebug creates buffer cfmwdebug (2000 lines) and rule wireless,debug (DU3.5)"
mgr ':global e2eWm; :global e2eGm; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eWm; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eGm' >/dev/null
rv=$(mgr '$cfmRelease msg=" MLO aus, wifiDebug aus" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 applied v$rv (MLO and wifiDebug off again)" || { bad "cm1 Apply v$rv"; r 1 '/log/print where message~"^cfm-"' | tail -6; }
# Look for the rule by topic: without the action, find action="cfmwdebug" resolves to the default action memory
# (RouterOS 7.25)
expect 1 '[:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov" and multi-link-mode=disabled]] = [:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov"]] and [:len [/system/logging/action/find where name="cfmwdebug"]] = 0 and [:len [/system/logging/find where !default and topics~"wireless"]] = 0 and [:len [/system/logging/find where invalid]] = 0' "cm1: MLO off again, buffer cfmwdebug and rule removed"
# Disconnect threshold per band (TODO 61, DW2.5): list cfm-wifi-5g, datapath per band with interface-list, two
# access-list rules (reject below join, accept down to drop with hold) in this order; without drop everything is gone
# again. The CHR has no radios - the objects are checked, not the disconnecting
mgr ':global e2eW2 [/file/get [/file/find name="cfm/work/wifi.rsc"] contents]; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW2 . ":set (\$cfmWifi->\"steer\") {\"5\"={\"threshold\"=-75;\"drop\"=-78;\"join\"=-72;\"hold\"=\"30s\"}}\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" Trennschwelle" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 applied v$rv (split threshold 5 GHz)" || { bad "cm1 Apply v$rv"; r 1 '/log/print where message~"^cfm-"' | tail -6; }
expect 1 '[:len [/interface/list/find where name="cfm-wifi-5g"]] = 1 and [/interface/wifi/datapath/get [find name="cfm-main-5g"] interface-list] = "cfm-wifi-5g" and [/interface/wifi/datapath/get [find name="cfm-main-5g"] vlan-id] = 20 and [/interface/wifi/datapath/get [find name="cfm-guest-5g"] interface-list] = "cfm-wifi-5g" and [:len [/interface/wifi/datapath/find where name="cfm-main-2g"]] = 0' "cm1: list cfm-wifi-5g, datapath per band with interface-list (DW2.5)"
expect 1 '[/interface/wifi/configuration/get [find name="cfm-m5"] datapath] = "cfm-main-5g" and [/interface/wifi/configuration/get [find name="cfm-guest-5g"] datapath] = "cfm-guest-5g" and [/interface/wifi/configuration/get [find name="cfm-m2"] datapath] = "cfm-main"' "cm1: 5 GHz configurations on the datapath of the band, 2.4 GHz unchanged"
out=$(r 1 ':local a [:pick [/interface/wifi/access-list/find where comment~"^cfm:wcut:00"] 0]; :local b [:pick [/interface/wifi/access-list/find where comment="cfm:wcut:01"] 0]; :local l [/interface/wifi/access-list/find]; :put ("A=" . [/interface/wifi/access-list/get $a action] . "/" . [/interface/wifi/access-list/get $a signal-range] . "/" . [/interface/wifi/access-list/get $a interface] . " B=" . [/interface/wifi/access-list/get $b action] . "/" . [/interface/wifi/access-list/get $b signal-range] . "/" . [:totime [/interface/wifi/access-list/get $b allow-signal-out-of-range]] . " O=" . ([:find $l $a] < [:find $l $b]))')
echo "$out" | grep -q "A=reject/-120..-73/cfm-wifi-5g B=accept/-78..0/00:00:30 O=true" && ok "cm1: access-list reject below join (-72), then accept down to drop (-78, 30 s)" || { bad "access-list of the split threshold"; echo "$out" | tail -2; }
out=$(mgr '$cfmPlan host=cm1')
echo "$out" | grep -qE "wcut|wdp:|il:wifi|cfm-APL051 " && { bad "split threshold shows up again in the dry run"; echo "$out" | grep -E "wcut|wdp:|il:wifi|cfm-APL051 "; } || ok "split threshold without a phantom change in the dry run"
# Client VLAN per MAC (TODO 65a, DW2.6): lease with "wifi"="yes" -> at the front of the block wcut the limits per MAC
# with the vlan-id of the lease, last "accept with VLAN", then the general rules. Plus minSignal (rule per MAC)
mgr ':global e2eLw [/file/get [/file/find name="cfm/work/leases.rsc"] contents]; :global e2eWw [/file/get [/file/find name="cfm/work/wifi.rsc"] contents]; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eWw . ":set (\$cfmWifi->\"minSignal\") -80\n"); /file/set [/file/find name="cfm/work/leases.rsc"] contents=($e2eLw . ":set (\$cfmLeases->\"40\") {\"firma\"={\"mac\"=\"F4:00:00:00:00:41\";\"ip\"=41;\"wifi\"=\"yes\"};\"zufall\"={\"mac\"=\"02:00:00:00:00:42\";\"ip\"=42;\"wifi\"=\"yes\"};\"falsch\"={\"mac\"=\"F4:00:00:00:00:43\";\"ip\"=43;\"wifi\"=\"ja\"}}\n:set (\$cfmLeases->\"30\") {\"firma-alt\"={\"mac\"=\"F4:00:00:00:00:41\";\"ip\"=41;\"wifi\"=\"yes\"}}\n")' >/dev/null
out=$(mgr ':global cfmCheck; :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; :foreach e in=($ck->"warn") do={ :put ("W " . $e) }')
echo "$out" | grep -q "W cfm-CHK085.*leases.rsc: VLAN 40 zufall:" && echo "$out" | grep -q "ERR cfm-CHK087 .*VLAN 40" && echo "$out" | grep -q "ERR cfm-CHK084.*leases.rsc: VLAN 40 firma:.*30" && ok "\$cfmCheck: wifi lease with random MAC (note), wrong value, MAC in two VLANs (error)" || { bad "\$cfmCheck wifi-Lease"; echo "$out" | grep -i "leases"; }
mgr ':global e2eLw; /file/set [/file/find name="cfm/work/leases.rsc"] contents=($e2eLw . ":set (\$cfmLeases->\"40\") {\"firma\"={\"mac\"=\"F4:00:00:00:00:41\";\"ip\"=41;\"wifi\"=\"yes\"}}\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" Client-VLAN je MAC" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 applied v$rv (client VLAN per MAC)" || { bad "cm1 Apply v$rv"; r 1 '/log/print where message~"^cfm-"' | tail -6; }
out=$(r 1 ':foreach i in=[/interface/wifi/access-list/find where comment~"^cfm:wcut"] do={ :local g [/interface/wifi/access-list/get $i]; :put ([:tostr ($g->"mac-address")] . "|" . ($g->"action") . "|" . [:tostr ($g->"signal-range")] . "|" . [:tostr ($g->"vlan-id")] . "|" . [:tostr ($g->"interface")]) }' | tr -d '\r' | paste -sd' ' -)
exp="F4:00:00:00:00:41|reject|-120..-73||cfm-wifi-5g F4:00:00:00:00:41|accept|-78..0|40|cfm-wifi-5g F4:00:00:00:00:41|reject|-120..-81|| F4:00:00:00:00:41|accept||40| |reject|-120..-73||cfm-wifi-5g |accept|-78..0||cfm-wifi-5g"
[ "$(echo $out)" = "$exp" ] && ok "cm1: access-list per MAC before the general rules, ends with accept + VLAN 40" || { bad "access-list per MAC"; echo "  is:   $out"; echo "  want: $exp"; }
out=$(mgr '$cfmPlan host=cm1')
echo "$out" | grep -qE "wcut|cfm-APL051 " && { bad "access-list per MAC shows up again in the dry run"; echo "$out" | grep -E "wcut|cfm-APL051 "; } || ok "access-list per MAC without a phantom change in the dry run"
mgr ':global e2eLw; :global e2eWw; /file/set [/file/find name="cfm/work/leases.rsc"] contents=$e2eLw; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eWw' >/dev/null
out=$(mgr ':global cfmCheck; :global e2eV3 [/file/get [/file/find name="cfm/work/vlans.rsc"] contents]; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=([/file/get [/file/find name="cfm/work/wifi.rsc"] contents] . ":set (\$cfmWifi->\"steer\"->\"2\") {\"drop\"=-70;\"join\"=-75}\n:set (\$cfmWifi->\"steer\"->\"5\"->\"join\")\n"); /file/set [/file/find name="cfm/work/vlans.rsc"] contents=($e2eV3 . ":set (\$cfmVlans->\"40\"->\"isolate\") \"yes\"\n"); :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; :foreach e in=($ck->"warn") do={ :put ("W " . $e) }')
echo "$out" | grep -q "ERR cfm-CHW074.*2.*-75.*-70" && ok "\$cfmCheck: join unter drop" || { bad "join below drop not detected"; echo "$out" | grep -i steer; }
echo "$out" | grep -q "W cfm-CHW075 .*steer 5" && echo "$out" | grep -q "W cfm-CHW076.*5.*guest.*40" && ok "\$cfmCheck: join = drop and isolated SSID as note" || { bad "notes of the split threshold missing"; echo "$out" | grep -i steer; }
mgr ':global e2eW2; :global e2eV3; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eW2; /file/set [/file/find name="cfm/work/vlans.rsc"] contents=$e2eV3' >/dev/null
rv=$(mgr '$cfmRelease msg=" ohne Trennschwelle" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 applied v$rv (without split threshold)" || bad "cm1 Apply v$rv"
expect 1 '[:len [/interface/list/find where name="cfm-wifi-5g"]] = 0 and [:len [/interface/wifi/datapath/find where name~"^cfm-.*-5g\$"]] = 0 and [:len [/interface/wifi/access-list/find where comment~"^cfm:wcut"]] = 0 and [/interface/wifi/configuration/get [find name="cfm-m5"] datapath] = "cfm-main"' "cm1: without drop the list, datapaths and rules are gone"
# stpPrio in upper case: RouterOS reports "0xa000" - not set again with every apply (TODO 27)
mgr ':global e2eP [/file/get [/file/find name="cfm/work/hosts/sw1.rsc"] contents]; /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=($e2eP . ":set (\$cfmHost->\"stpPrio\") \"0xA000\"\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" stpPrio" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && ok "sw1 applied v$rv (stpPrio 0xA000)" || bad "sw1 Apply v$rv"
expect 2 '[/interface/bridge/get [find comment~"^cfm:br( |\$)"] priority] = "0xa000"' "sw1: bridge priority 0xa000"
out=$(mgr '$cfmPlan host=sw1')
echo "$out" | grep -q "priority" && { bad "stpPrio 0xA000 shows up as a change in the dry run"; echo "$out" | grep priority; } || ok "stpPrio in upper case without a phantom change"
mgr ':global e2eP; /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=$e2eP' >/dev/null
# Switchable port (DP1.4): substitute port "dock" (EoIP, CHR has no free ports), normal hybrid:20, alt access:40;
# scripts switch without an apply, the next apply takes over the state, button=reset warns on a CHR (no button)
r 2 '/interface/eoip/add name=dock remote-address=127.0.0.2 tunnel-id=77 local-address=127.0.0.1' >/dev/null
mgr ':global e2eP [/file/get [/file/find name="cfm/work/hosts/sw1.rsc"] contents]; /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=($e2eP . ":set (\$cfmHost->\"ports\"->\"dock\") \"hybrid:20\"\n:set (\$cfmHost->\"portSwitch\") {\"dock\"={\"port\"=\"dock\";\"alt\"=\"access:40\";\"button\"=\"reset\"}}\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" portSwitch" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && ok "sw1 applied v$rv (portSwitch dock)" || { bad "sw1 apply v$rv (portSwitch)"; r 2 '/log/print where message~"^cfm-"' | tail -5; }
expect 2 '[/interface/bridge/port/get [find interface=dock] pvid] = 20 and [:len [/system/script/find where name~"^cfm-port-dock-(normal|alt|toggle)\$"]] = 3 and [:len [/log/find where message~"^cfm-SYS015 reset"]] >= 1' "sw1: dock port normal (PVID 20), three scripts, warning without reset button (DP1.4)"
expect 2 '[/ip/service/get [find name=api] disabled] and [:len [/user/find where name~"^(hatest|homeassistant)\$"]] = 0' "sw1: portSwitch without capsmanApi opens no API (DP1.4.1)"
r 2 '/system script run cfm-port-dock-toggle' >/dev/null
expect 2 '[/interface/bridge/port/get [find interface=dock] pvid] = 40 and [/interface/bridge/port/get [find interface=dock] frame-types] = "admit-only-untagged-and-priority-tagged" and [:tostr [/interface/bridge/vlan/get [find comment="cfm:bv:40"] untagged]] ~ "dock" and !([:tostr [/interface/bridge/vlan/get [find comment="cfm:bv:30"] tagged]] ~ "dock") and [/file/get cfm/port-dock.txt contents] = "alt"' "sw1: toggle switches to access:40 (PVID, VLAN table, state file)"
applied sw1 && expect 2 '[/interface/bridge/port/get [find interface=dock] pvid] = 40' "sw1: apply keeps the state alt" || bad "sw1 apply with the port on alt"
stat sw1 stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "apply after switching without changes" || bad "portSwitch not idempotent: $(stat sw1 stats)"
r 2 '/system script run cfm-port-dock-normal' >/dev/null
expect 2 '[/interface/bridge/port/get [find interface=dock] pvid] = 20 and [:tostr [/interface/bridge/vlan/get [find comment="cfm:bv:30"] tagged]] ~ "dock" and !([:tostr [/interface/bridge/vlan/get [find comment="cfm:bv:40"] untagged]] ~ "dock") and [/file/get cfm/port-dock.txt contents] = "normal"' "sw1: normal restores hybrid:20"
applied sw1 && stat sw1 stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "apply after switching back without changes" || bad "portSwitch normal not idempotent: $(stat sw1 stats)"
# TODO 109 (DP1.5): ether2 on cm1 and sw1 by release trunk -> hybrid:40 and back (both sides the same, the path stays).
# Both ports are protected: behind cm1/ether2 is the gateway (sw1 has been a router since step 9, VRRP .1), sw1/ether2
# is the path to the manager. Expected: dry run and apply only warn (SYS019), no off/on (SYS018/020); an apply without a
# change does not warn. The off/on itself is checked by e2e-mlag.sh (client port on sw2).
lc() { r "$1" ':put [:len [/log/find where message~"^cfm-'"$2"' .*ether2"]]' | tail -1 | tr -dc 0-9; }
mgr ':global e2eC109 [/file/get [/file/find name="cfm/work/hosts/cm1.rsc"] contents]; :global e2eS109 [/file/get [/file/find name="cfm/work/hosts/sw1.rsc"] contents]; /file/set [/file/find name="cfm/work/hosts/cm1.rsc"] contents=($e2eC109 . ":set (\$cfmHost->\"ports\"->\"ether2\") \"hybrid:40\"\n"); /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=($e2eS109 . ":set (\$cfmHost->\"ports\"->\"ether2\") \"hybrid:40\"\n")' >/dev/null
for h in cm1 sw1; do
  out=$(mgr "\$cfmPlan host=$h")
  echo "$out" | grep -q "$(txr SYS019 p=ether2 w='.*')" && ! echo "$out" | grep -q "cfm-SYS020" && ok "dry run $h: ether2 (gateway/manager) only a warning (SYS019, TODO 109)" || { bad "dry run $h without SYS019 (TODO 109)"; echo "$out" | grep -i 'ether2\|SYS0' | head -4; }
done
c18=$(lc 1 SYS018); c19=$(lc 1 SYS019); s18=$(lc 2 SYS018); s19=$(lc 2 SYS019)
rv=$(mgr '$cfmRelease msg=" TODO 109" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && agentwait 2 "$rv" sw1 && ok "cm1 and sw1 applied v$rv (ether2 hybrid:40)" || bad "Apply v$rv (TODO 109)"
[ "$(lc 1 SYS019)" = "$((c19+1))" ] && [ "$(lc 1 SYS018)" = "$c18" ] && [ "$(lc 2 SYS019)" = "$((s19+1))" ] && [ "$(lc 2 SYS018)" = "$s18" ] && expect 1 '[/interface/bridge/port/get [find interface=ether2] pvid] = 40' "cm1 and sw1: ether2 changed, only a warning, not switched (SYS019, TODO 109)" || { bad "TODO 109: cm1 SYS018/019 $(lc 1 SYS018)/$(lc 1 SYS019), sw1 $(lc 2 SYS018)/$(lc 2 SYS019)"; r 1 '/log/print where message~"^cfm-SYS0"' | tail -3; }
mgr ':global e2eC109; :global e2eS109; /file/set [/file/find name="cfm/work/hosts/cm1.rsc"] contents=$e2eC109; /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=$e2eS109' >/dev/null
rv=$(mgr '$cfmRelease msg=" TODO 109 zurück" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && agentwait 2 "$rv" sw1 && [ "$(lc 1 SYS019)" = "$((c19+2))" ] && [ "$(lc 2 SYS019)" = "$((s19+2))" ] && ok "back to trunk: again only a warning (TODO 109)" || bad "back to trunk (TODO 109): cm1 SYS019 $(lc 1 SYS019), sw1 SYS019 $(lc 2 SYS019)"
applied cm1; applied sw1
[ "$(lc 1 SYS019)" = "$((c19+2))" ] && [ "$(lc 2 SYS019)" = "$((s19+2))" ] && [ "$(lc 1 SYS018)" = "$c18" ] && [ "$(lc 2 SYS018)" = "$s18" ] && ok "apply without profile change: no off/on, no warning (TODO 109)" || bad "apply without change switches/warns (TODO 109): cm1 $(lc 1 SYS018)/$(lc 1 SYS019), sw1 $(lc 2 SYS018)/$(lc 2 SYS019)"
out=$(mgr ':global cfmCheck; /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=($e2eP . ":set (\$cfmHost->\"portSwitch\") {\"Dock\"={\"port\"=\"ether9\";\"alt\"=\"nix:1\";\"button\"=\"ja\"}}\n"); :foreach e in=([$cfmCheck]->"err") do={ :put $e }')
echo "$out" | grep -q "$(txr CHK159 pw='.*portSwitch Dock: ')" && echo "$out" | grep -q "$(txr CHK161 pp=ether9)" && echo "$out" | grep -q "$(txr CHK163)" && echo "$out" | grep -q "portSwitch Dock: $(txr CHK068 sp=nix:1)" && ok "check: portSwitch (name, port, profile, button)" || { bad "check portSwitch"; echo "$out" | tail -5; }
mgr ':global e2eP; /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=$e2eP' >/dev/null
rv=$(mgr '$cfmRelease msg=" ohne portSwitch" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && ok "sw1 applied v$rv (without portSwitch)" || bad "sw1 apply v$rv (without portSwitch)"
expect 2 '[:len [/system/script/find where name~"^cfm-port-"]] = 0 and [:len [/file/find where name="cfm/port-dock.txt"]] = 0 and [:len [/interface/bridge/port/find where interface=dock]] = 0' "sw1: without portSwitch the scripts, state file and port are gone"
r 2 '/interface/eoip/remove [find name=dock]' >/dev/null
out=$(mgr ':global cfmCheck; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=([/file/get [/file/find name="cfm/work/wifi.rsc"] contents] . ":set (\$cfmWifi->\"ppsk\"->\"main\") {\"x\"={\"vlan\"=20}}\n:set (\$cfmWifi->\"ssids\"->\"cap\") {\"ssid\"=\"x\";\"vlan\"=20}\n:set (\$cfmWifi->\"channels\"->\"6\") {\"band\"=\"6ghz-ax\";\"freq\"=\"5955\";\"width\"=\"20mhz\"}\n"); :delay 2s; :foreach e in=([$cfmCheck]->"err") do={ :put $e }')
echo "$out" | grep -q "cfm-CHW021.*main" && ok "check: PPSK only with WPA2-PSK" || { bad "PPSK/WPA3 not detected"; echo "$out" | tail -3; }
echo "$out" | grep -q "cfm-CHW002" && ok "check: SSID key cap reserved (DW1.3)" || { bad "SSID key cap not detected"; echo "$out" | tail -3; }
echo "$out" | grep -q "$(txr CHW013)" && ok "check: 6 GHz only with WPA3 and PMF required" || { bad "6 GHz with WPA2 not detected"; echo "$out" | tail -3; }
mgr ':global e2eW; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eW' >/dev/null
# Switchable SSIDs (DW4.1, DW4.2): guest and event with switch=off are fixed in the rules nevertheless (fixed
# interfaces, create-enabled); their interfaces are switched, the rules stay. The CHR has no radios and so no interfaces
# - rules, scripts, state, automatic switch-off and apply are checked
cnt=':local n 0; :foreach i in=[/interface/wifi/provisioning/find where comment~"^cfm:wprov"] do={ :if ([:tostr [/interface/wifi/provisioning/get $i slave-configurations]] ~ "cfm-guest") do={ :set n ($n + 1) } }; :put ("G=" . $n)'
sig=':put ("S=" . [/interface/wifi/provisioning/get [find where comment~"^cfm:wprov:00"] comment])'
mgr ':global e2eW; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW . ":set (\$cfmWifi->\"ssids\"->\"guest\"->\"switch\") \"off\"\n:set (\$cfmWifi->\"ssids\"->\"guest\"->\"autoOff\") \"50h\"\n:set (\$cfmWifi->\"ssids\"->\"event\"->\"switch\") \"off\"\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" SSID schaltbar" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 applied v$rv (guest switchable)" || { bad "cm1 Apply v$rv"; r 1 '/log/print where message~"^cfm-"' | tail -6; }
r 1 "$cnt" | grep -q "G=0" && bad "guest SSID missing in the rules: $(r 1 "$cnt" | tail -1)" || ok "guest SSID is also fixed in the rules in the off state ($(r 1 "$cnt" | tail -1))"
expect 1 '[:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov"]] > 0 and [:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov" and action!="create-enabled"]] = 0' "provisioning with fixed interfaces (create-enabled, DW4.2)"
expect 1 '[/system/script/get [find name="cfm-ssid-guest-on"] dont-require-permissions] = true and [:len [/system/script/find where name~"^cfm-ssid-(guest|event)-(on|off)\$"]] = 4 and [:len [/system/scheduler/find where name="cfm-ssid-check" and interval=10m]] = 1' "cm1: switch scripts (dont-require-permissions) and check every 10 min"
expect 1 '[:typeof [:find [:tostr [/system/script/get [find name="cfm-ssid-guest-on"] source]] ":local k \"guest\""]] = "num" and [:typeof [:find [:tostr [/system/script/get [find name="cfm-ssid-guest-on"] source]] "configuration=(\"cfm-\" . \$k)"]] = "num" and [:typeof [:find [:tostr [/system/script/get [find name="cfm-ssid-guest-on"] source]] "provisioning/set"]] = "nil"' "switch script (body capsman.ssid, DG4.6) switches the interfaces of the guest SSID, not the rules"
expect 1 '[:typeof [:find [:tostr [/system/script/get [find name="cfm-ssid-check"] source]] "\"k\"=\"guest\""]] = "num" and [:typeof [:find [:tostr [/system/script/get [find name="cfm-ssid-check"] source]] "\$ssidcheck ssids="]] = "num"' "cfm-ssid-check (body capsman.ssidcheck) enforces the state on the interfaces too"
# Outdated CAP interfaces (hardware 2026-10-26): the CHR has no CAP radios, cfm-reprov exists with an empty list
expect 1 '[:typeof [:find [:tostr [/system/script/get [find name="cfm-reprov"] source]] ":local aps ({})"]] = "num"' "cm1: cfm-reprov without outdated CAPs"
r 1 '/system/script/run cfm-reprov' >/dev/null
expect 1 '[:len [/log/find where message~"^cfm-XRP001 "]] > 0' "cfm-reprov runs and reports: nothing to do"
# DW4.3.1: cfm-reprov-all (all CAPs, no own radios without capsmanRadios)
expect 1 '[:typeof [:find [:tostr [/system/script/get [find name="cfm-reprov-all"] source]] "all=\"yes\" own=\"no\""]] = "num"' "cm1: cfm-reprov-all created (own=no without capsmanRadios)"
r 1 '/system/script/run cfm-reprov-all' >/dev/null
expect 1 '[:len [/log/find where message~"^cfm-XRP005:0 "]] > 0' "cfm-reprov-all runs (CHR: 0 CAPs)"
r 1 ':global cfmSsidguest; :put ("S=" . $cfmSsidguest)' | grep -q "S=off" && ok "state for the console: cfmSsidguest=off" || bad "cfmSsidguest: $(r 1 ':global cfmSsidguest; :put $cfmSsidguest' | tail -1)"
s0=$(r 1 "$sig" | tail -1)
r 1 '/system/script/run cfm-ssid-guest-on' >/dev/null
expect 1 '[:pick [/file/get cfm/ssid-guest.txt contents] 0 3] = "on " and [:tonum [:pick [/file/get cfm/ssid-guest.txt contents] 3 99]] > ([:tonsec [:timestamp]] / 1000000000 + 170000)' "state on with expiry in 50 h"
[ -n "$s0" ] && [ "$(r 1 "$sig" | tail -1)" = "$s0" ] && ok "switching leaves the rules unchanged (wprov as before)" || bad "rules changed after switching: $(r 1 "$sig" | tail -1)"
t0=$(stat cm1 t); mgr '$cfmPush host=cm1 force=yes' >/dev/null
waitrun cm1 "$t0"
r 1 ':global cfmSsidguest; :put ("S=" . $cfmSsidguest)' | grep -q "S=on" && expect 1 '[:pick [/file/get cfm/ssid-guest.txt contents] 0 3] = "on "' "apply keeps the state on" || bad "apply lost the state on"
expect 1 '[:find [:tostr [/interface/wifi/provisioning/get [find where comment~"^cfm:wprov" and supported-bands=2ghz-ax] slave-configurations]] "cfm-iot"] < [:find [:tostr [/interface/wifi/provisioning/get [find where comment~"^cfm:wprov" and supported-bands=2ghz-ax] slave-configurations]] "cfm-guest"]' "rules: switchable guest SSID behind the fixed IoT SSID"
r 1 '/system/script/run cfm-ssid-guest-off' >/dev/null
expect 1 '[/file/get cfm/ssid-guest.txt contents] = "off"' "cfm-ssid-guest-off: state off"
r 1 '/system/script/run cfm-ssid-guest-on; /file/set cfm/ssid-guest.txt contents="on 1000"; /system/script/run cfm-ssid-check' >/dev/null
expect 1 '[/file/get cfm/ssid-guest.txt contents] = "off"' "auto-off after expiry (cfm-ssid-check starts cfm-ssid-guest-off)"
r 1 ':global cfmSsidguest; :put ("S=" . $cfmSsidguest)' | grep -q "S=off" && ok "auto-off: cfmSsidguest=off" || bad "auto-off: cfmSsidguest $(r 1 ':global cfmSsidguest; :put $cfmSsidguest' | tail -1)"
# Switching does not count as a change with the next apply (found 2026-10-19 with the method before DW4.2)
out=$(mgr '$cfmPlan host=cm1')
echo "$out" | grep -q "$(txr APL051 m="/interface/wifi/provisioning.*")" && { bad "after switching the plan rebuilds wprov"; echo "$out" | grep -E "Regelblock|Plan cm1"; } || ok "after switching no rebuild of wprov"
mgr ':global e2eW; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eW' >/dev/null

# Capture of single devices (DU2.3): only on router/manager, file on the device, the manager collects it
out=$(mgr '$cfmSniff host=cm2 mac=02:00:00:00:00:01')
echo "$out" | grep -q "$(txr SNF004)" && ok "\$cfmSniff: not on a device without role router/manager" || { bad "\$cfmSniff without router role"; echo "$out" | tail -2; }
smac=$(r 2 ':put [/interface/bridge/get [find name="bridge"] mac-address]' | tail -1 | tr -d '\r ')
out=$(mgr '$cfmSniff host=sw1 mac='"$smac"' duration=10s max=2')
echo "$out" | grep -q "$(txr "SNF006|SNF024|SNF034" host="sw1.*")" && ok "\$cfmSniff starts on sw1 ($smac, 10 s)" || { bad "\$cfmSniff Start"; echo "$out" | tail -3; }
expect 2 '[/tool/sniffer/get running] and [:len [/system/scheduler/find where name="cfm-sniff-stop"]] = 1 and [/tool/sniffer/get file-name] = "cfm/sniff.pcap"' "sw1: sniffer runs with MAC filter, file under cfm/, stop by scheduler"
r 1 '/ping 192.168.10.21 count=10 interval=200ms' >/dev/null
sleep 72
mgr '$cfmSniffTick' >/dev/null
expect 1 '[:len [/file/find where name~"^cfm/sniff/sw1-.*\\.pcap\$" and size>24]] = 1 and [:len [/file/find where name="cfm/meta/sniff.dat"]] = 0' "cm1: capture fetched after expiry (cfm/sniff/sw1-…pcap), job done"
expect 2 '![/tool/sniffer/get running] and [:len [/file/find where name="cfm/sniff.pcap"]] = 0 and [:len [/system/scheduler/find where name="cfm-sniff-stop"]] = 0' "sw1: sniffer stopped, file and scheduler gone"
mgr '$cfmSniff' | grep -q "cfm/sniff/sw1-" && ok "\$cfmSniff without host: overview names the capture" || bad "\$cfmSniff overview"
# On the manager itself (router and manager in one): file directly below cfm/sniff/, nothing to collect
out=$(mgr '$cfmSniff host=cm1 mac='"$smac"' duration=10s max=1')
expect 1 '[/tool/sniffer/get running] and [/tool/sniffer/get file-name] ~ "^cfm/sniff/cm1-.*\\.pcap\$"' "cm1 (manager): sniffer writes directly to cfm/sniff/"
r 1 '/ping 192.168.10.21 count=5 interval=200ms' >/dev/null
sleep 72
mgr '$cfmSniffTick' >/dev/null
expect 1 '![/tool/sniffer/get running] and [:len [/file/find where name~"^cfm/sniff/cm1-.*\\.pcap\$"]] = 1 and [:len [/file/find where name="cfm/meta/sniff.dat"]] = 0 and [:len [/system/scheduler/find where name="cfm-sniff-stop"]] = 0' "cm1: capture on the manager itself finished, file in cfm/sniff/, job done"
r 1 '/file/remove [find where name~"^cfm/sniff/"]' >/dev/null
# mirror= (TODO 75): a CHR has no switch chip - both variants fail, nothing starts
out=$(mgr ':onerror e in={ $cfmSniff host=sw1 mac='"$smac"' duration=15s max=1 mirror=ether2 } do={ :put ("ERR " . $e) }')
echo "$out" | grep -q "cfm-SNF021.*ether2.*sw1" && ok "\$cfmSniff mirror=: clear message without switch chip" || { bad "\$cfmSniff mirror without switch chip"; echo "$out" | tail -3; }
expect 2 '![/tool/sniffer/get running] and [:len [/system/scheduler/find where name="cfm-sniff-stop"]] = 0' "sw1: no capture started without mirror"
expect 1 '[:len [/file/find where name="cfm/meta/sniff.dat"]] = 0' "cm1: no job without mirror"
}

s_14b() {
step "14b. Existing devices: hostfile gw/dns/ntp/cpuVlans/bridgeFrames (cm2), enroll without apply (sw1)"
f14=$fail
# cm2 is not a router and adopted by bootstrap: also checks that the role base takes over the bootstrap route (tag
# cfm:rt:default) instead of creating a second default route
mgr ':global e2eC [/file/get [/file/find name="cfm/work/hosts/cm2.rsc"] contents]; /file/set [/file/find name="cfm/work/hosts/cm2.rsc"] contents=($e2eC . ":global cfmHost; :set (\$cfmHost->\"gw\") \"192.168.10.254\"; :set (\$cfmHost->\"dns\") \"192.168.10.253\"; :set (\$cfmHost->\"ntp\") {\"192.168.10.252\"}; :set (\$cfmHost->\"cpuVlans\") {20}; :set (\$cfmHost->\"bridgeFrames\") \"admit-all\"\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" Hostfile-Overrides" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
# cm2 is the backup manager: if its apply falls into its own mirror sync, its agent waits for the SFTP of the primary
# (retries up to 2 min, DM3.2) - so up to 6 min
agentwait 3 "$rv" cm2 360 && [ "$(stat cm2 res)" = ok ] && ok "cm2 applied v$rv (hostfile overrides)" || bad "cm2 Apply v$rv: $(stat cm2 res)"
expect 3 '[:len [/ip/route/find where dst-address="0.0.0.0/0" and static]] = 1 and [:tostr [/ip/route/get [find where comment="cfm:rt:default"] gateway]] = "192.168.10.254"' "cm2: exactly one default route, gateway from the hostfile (bootstrap route taken over)"
expect 3 '[:tostr [/ip/dns/get servers]] = "192.168.10.253" and [:tostr [/system/ntp/client/get servers]] ~ "192.168.10.252"' "cm2: DNS and NTP from the hostfile"
expect 3 '[:tostr [/interface/bridge/vlan/get [find where comment="cfm:bv:20"] tagged]] ~ "bridge" and [/interface/bridge/get bridge frame-types] = "admit-all"' "cm2: cpuVlans (bridge tagged in VLAN 20) and bridgeFrames"
mgr ':global e2eC; /file/set [/file/find name="cfm/work/hosts/cm2.rsc"] contents=$e2eC' >/dev/null
rv=$(mgr '$cfmRelease msg=" Overrides zurück" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 3 "$rv" cm2 360 && ok "cm2 applied v$rv (without overrides)" || bad "cm2 Apply v$rv"
agentwait 2 "$rv" sw1 || true   # sw1 gets the release as well (all=yes): wait for it first, otherwise its run falls into the measurement below
expect 3 '[:len [/ip/route/find where dst-address="0.0.0.0/0" and static]] = 1 and [:tostr [/ip/route/get [find where comment="cfm:rt:default"] gateway]] = "192.168.10.1" and [/interface/bridge/get bridge frame-types] = "admit-only-vlan-tagged" and !([:tostr [/interface/bridge/vlan/get [find where comment="cfm:bv:20"] tagged]] ~ "bridge")' "cm2: without overrides the MGMT gateway again, tagged only, VLAN 20 without bridge"
# Enroll without a first apply: scheduler off, no agent run, dry run possible; an apply switches it on
t0=$(stat sw1 t)
vv0=$(vver)
mgr '$cfmEnroll name=sw1 ip=192.168.10.21 noapply=yes' | grep -q "$(txr ONB033)" && ok "sw1: enroll with noapply" || bad "sw1: enroll with noapply"
expect 2 '[/system/scheduler/get [find name="cfm-agent"] disabled]' "sw1: agent scheduler off after noapply"
sleep 20
[ "$(stat sw1 t)" = "$t0" ] && ok "sw1: no agent run after noapply" || bad "sw1: agent ran despite noapply"
mgr '$cfmPlan host=sw1' | grep -q "# Plan sw1" && ok "sw1: dry run after noapply" || bad "sw1: dry run after noapply"
t1=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
waitrun sw1 "$t1"
expect 2 '![/system/scheduler/get [find name="cfm-agent"] disabled]' "sw1: apply switches the agent scheduler on again"
# The new device key also has to reach the backup manager, without another change of a secret (DS2.3.1, second site
# 2026-12-26: a device adopted after the backup was missing there, it could not have managed it)
[ "$(vver)" != "$vv0" ] && ok "enroll counts up the vault version" || bad "enroll: vault version still $vv0"
ssync; sn=$(mgr ':global cfmInvLoad; :put ("S=" . ([$cfmInvLoad]->"sw1"->"serial"))' | grep -o 'S=.*' | cut -d= -f2-)
[ -n "$(vh 1 "mac.$sn")" ] && [ "$(vh 3 "mac.$sn")" = "$(vh 1 "mac.$sn")" ] && ok "cm2 has the new device key of sw1" || bad "cm2: device key of sw1 $(vh 3 "mac.$sn") != $(vh 1 "mac.$sn")"

[ "$fail" != "$f14" ] && cm2diag 14b
}

s_14c() {
step "14c. CAPsMAN as its own role (DW1.5), AP with local fallback without radios (DW1.6)"
f14=$fail
invrole() { # invrole <old> <new> [<old> <new> ...]: replace roles in the inventory (values have to be unique), then build
  # the manifests anew once - moving the role capsman without a state in between with none or two
  local c=':local f [/file/find name="cfm/meta/inventory.rsc"]; :local c [/file/get $f contents]; :local p; ' o n l
  while [ $# -ge 2 ]; do
    o="\\\"role\\\"=\\\"$1\\\""; n="\\\"role\\\"=\\\"$2\\\""; l=$(( ${#1} + 9 )); shift 2
    c="$c:set p [:find \$c \"$o\"]; :set c ([:pick \$c 0 \$p] . \"$n\" . [:pick \$c (\$p + $l) [:len \$c]]); "
  done
  mgr "$c"'/file/set $f contents=$c; :global cfmManifests; $cfmManifests' >/dev/null; }
# An AP but no device with the role capsman (DW1.5.1): the check refuses, the manifests stay as they are - otherwise cm1
# would switch off its CAPsMAN. Without an AP that is no error (site without Wi-Fi)
out=$(mgr ':global cfmCheck; :global cfmManifests; :global cfmInvLoad; :local f [/file/find name="cfm/meta/inventory.rsc"]; :local c [/file/get $f contents]; :local mfh do={ :local h ""; :foreach x in=[/file/find where name~"^cfm/live/m/.*mf\$"] do={ :set h ($h . [:convert [/file/get $x contents] transform=sha512 to=hex]) }; :return $h }; $cfmManifests; :local a [$mfh]; :local nr ($c . ":set (\$cfmInv->\"cm1\"->\"role\") \"manager\"\n"); /file/set $f contents=$nr; :foreach e in=([$cfmCheck]->"err") do={ :put ("NOAP " . $e) }; /file/set $f contents=($nr . ":set (\$cfmInv->\"ap9\") {\"serial\"=\"SERIAL-AP9\";\"role\"=\"ap\";\"ring\"=2;\"ip\"=\"192.168.10.98\"}\n"); :foreach e in=([$cfmCheck]->"err") do={ :put ("ERR " . $e) }; :put ("MF=" . [$cfmManifests]); :put ("SAME=" . ([$mfh] = $a and [:len $a] > 100)); /file/set $f contents=$c')
echo "$out" | grep -q "ERR cfm-CHK191" && ! echo "$out" | grep -q "NOAP cfm-CHK191" && ok "check: AP without a device with role capsman refused, without an AP accepted (DW1.5.1)" || { bad "check without role capsman"; echo "$out" | tail -4; }
echo "$out" | grep -q "^MF=0" && echo "$out" | grep -q "^SAME=true" && ok "manifests stay as they are without role capsman (cfm-MGR073)" || { bad "manifests without role capsman"; echo "$out" | tail -4; }
expect 1 '[:typeof [:find [/file/get [/file/find name="cfm/meta/inventory.rsc"] contents] "SERIAL-AP9"]] = "nil" and [:len [/log/find where message~"^cfm-MGR073 "]] >= 1' "inventory restored, MGR073 in the log"
# API read access on the CAPsMAN (DU2.1): first on cm1, moves with the role capsman
mgr ':global e2eG [/file/get [/file/find name="cfm/work/global.rsc"] contents]; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG . ":set (\$cfmG->\"capsmanApi\") {\"from\"={\"10.0.2.2/32\"};\"user\"=\"hatest\"}\n")' >/dev/null
mgr '$cfmSecret key=user.hatest value="Api-Lab-2026"' >/dev/null
rv=$(mgr '$cfmRelease msg=" capsmanApi" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 applied v$rv (capsmanApi)" || bad "cm1 Apply v$rv"
agentwait 2 "$rv" sw1 || true; agentwait 3 "$rv" cm2 || true
expect 1 '![/ip/service/get [find name=api] disabled] and [:tostr [/ip/service/get [find name=api] available-from]] ~ "10.0.2.2" and [/user/get [find name=hatest] group] = "cfm-api" and [:len [/ip/firewall/filter/find where comment~"^cfm:capi" and dst-port="8728" and src-address~"10.0.2.2"]] = 1' "cm1: API only for capsmanApi.from, user hatest (cfm-api), allow rule in local-input"
expect 2 '[/ip/service/get [find name=api] disabled]' "sw1: API off (no CAPsMAN)"
expect 2 '[:len [/ip/firewall/filter/find where comment~"^cfm:fw:" and chain=forward and out-interface-list="Z-mgmt" and dst-port="8728" and src-address~"10.0.2.2"]] = 1' "sw1 (router): forward rule to the API into the MGMT zone (CAPsMAN cm1, DP1.4.1)"
expect 1 '[/interface/wifi/provisioning/get [find where comment~"^cfm:wprov:00"] name-format] = "%I-2g"' "cm1: interface names from identity and band (name-format)"
# CAPsMAN on sw1, cm2 additionally an AP (CHR without radios: CAP settings, profiles, passphrases)
invrole "capsman,manager" "manager" "switch,router" "switch,router,capsman" "manager-backup" "manager-backup,ap"
out=$(mgr ':global cfmCheck; /file/add name="cfm/meta/inv2.rsc" contents=[/file/get [/file/find name="cfm/meta/inventory.rsc"] contents]; :local f [/file/find name="cfm/meta/inventory.rsc"]; :local c [/file/get $f contents]; :local p [:find $c "\"role\"=\"manager\""]; /file/set $f contents=([:pick $c 0 $p] . "\"role\"=\"manager,capsman\"" . [:pick $c ($p + 16) [:len $c]]); :foreach e in=([$cfmCheck]->"err") do={ :put $e }; /file/set $f contents=[/file/get [/file/find name="cfm/meta/inv2.rsc"] contents]; /file/remove [/file/find name="cfm/meta/inv2.rsc"]')
echo "$out" | grep -q "cfm-CHK192" && ok "check: only one CAPsMAN (role capsman twice = error)" || { bad "duplicate role capsman not detected"; echo "$out" | tail -3; }
applied sw1 switch,router,capsman && ok "sw1 applied as switch,router,capsman" || bad "sw1 capsman: $(stat sw1 res)"
expect 2 '[:len [/file/find where name="cfm/dl/lib/lib-wifi.rsc"]] = 1' "sw1 (capsman): WLAN-Teil lib/lib-wifi.rsc geladen (DG4.3)"
expect 2 '[:len [/file/find where name="cfm/dl/web/cfm-monitor.js"]] = 1 and [:len [/file/find where name="cfm/dl/web/cfm-editor.js"]] = 0' "sw1 (capsman): only cfm monitor for the loader bookmark (DT3.2)"
# If the secret sync of the manager tick (1 min) already came in between (slow lab), the CAPsMAN is already on with a
# PSK
expect 2 '[:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov"]] >= 2 and (([:tostr [/interface/wifi/capsman/get enabled]] ~ "no|false" and [/ppp/secret/get [find name="cfm:key"] comment] ~ "sv=0\$") or ([:tostr [/interface/wifi/capsman/get enabled]] ~ "yes|true" and [:len [/interface/wifi/security/get [find name="cfm-main"] passphrase]] > 0))' "sw1: CAPsMAN rendered, stays off until the PSK (secret push requested)"
mgr '$cfmSecretPush host=sw1' >/dev/null
expect 2 '[:tostr [/interface/wifi/capsman/get enabled]] ~ "yes|true" and [/interface/wifi/security/get [find name="cfm-main"] passphrase] = "lab-psk-12345"' "sw1: secret push sets the PSK and switches the CAPsMAN on"
applied cm1 manager && ok "cm1 applied after the move" || bad "cm1: $(stat cm1 res)"
expect 1 '[:len [/file/find where name="cfm/dl/lib/lib-wifi.rsc"]] = 0 and [:len [/file/find where name~"^cfm/dl/lib/capsman[.]"]] = 0' "cm1 (only manager): no Wi-Fi library, no modules of the role capsman (DW1.5.1)"
expect 1 '[:tostr [/interface/wifi/capsman/get enabled]] ~ "no|false" and [:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov"]] = 0 and [:len [/interface/wifi/security/find where comment~"^cfm:wsec"]] = 0' "cm1: CAPsMAN off, profiles cleaned up"
# Managers keep the read user (fleet state cfm-fleet for Home Assistant, TODO 99)
expect 1 '![/ip/service/get [find name=api] disabled] and [/user/get [find name=hatest] group] = "cfm-api" and [:len [/ip/firewall/filter/find where comment~"^cfm:capi"]] >= 1' "cm1: as manager keeps API, user and allow rule after the CAPsMAN moved (TODO 99)"
expect 2 '![/ip/service/get [find name=api] disabled] and [/user/get [find name=hatest] group] = "cfm-api" and ![/user/get [find name=hatest] disabled]' "sw1: API access moved, user active after the secret push"
expect 2 '[:len [/ip/firewall/filter/find where comment~"^cfm:fw:" and chain=forward and out-interface-list="Z-mgmt" and dst-port="8728"]] = 1' "sw1: as CAPsMAN still a forward rule into the MGMT zone (for further API devices), itself via local-input"
applied cm2 manager-backup,ap && ok "cm2 applied as manager-backup,ap" || bad "cm2 ap: $(stat cm2 res)"
# removed APs (TODO 58, DW4.2.1): the CAPsMAN (sw1) removes fixed cfm interfaces of an identity without the role ap in the
# inventory (ap9, slave first); cm2 (role ap) and interfaces with a foreign configuration stay. CHR: created statically
r 2 '/interface/wifi/configuration/add name=cfm-e2e58 ssid=e2e58; /interface/wifi/configuration/add name=fremd58 ssid=f58; /interface/wifi/add name=ap9-2g radio-mac=02:00:00:00:58:09 configuration=cfm-e2e58; /interface/wifi/add name=ap9-2g1 master-interface=ap9-2g configuration=cfm-e2e58; /interface/wifi/add name=cm2-5g radio-mac=02:00:00:00:58:02 configuration=cfm-e2e58; /interface/wifi/add name=foo-2g radio-mac=02:00:00:00:58:0f configuration=fremd58' >/dev/null
out=$(mgr '$cfmPlan host=sw1')
echo "$out" | grep -qF "$(tx WIF049 id=ap9 l=)" && ! echo "$out" | grep -qF "$(tx WIF049 id=cm2 l=)" && ok "dry run sw1: fixed interfaces of ap9 would be removed, cm2 not (TODO 58)" || { bad "dry run sw1 without a note on ap9"; echo "$out" | grep -i "wif04\|wif05" | tail -3; }
expect 2 '[:len [/interface/wifi/find where name~"^ap9-"]] = 2' "sw1: the dry run removed nothing"
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
waitrun sw1 "$t0"
expect 2 '[:len [/interface/wifi/find where name~"^ap9-"]] = 0 and [:len [/interface/wifi/find where name="cm2-5g"]] = 1 and [:len [/interface/wifi/find where name="foo-2g"]] = 1 and [:len [/log/find where message~"^cfm-WIF050 .*ap9-2g1 ap9-2g"]] = 1' "sw1 (CAPsMAN): interfaces of the removed AP ap9 removed, cm2 and foreign ones stay (TODO 58)"
r 2 '/interface/wifi/remove [find name~"^(cm2-5g|foo-2g)\$"]; /interface/wifi/configuration/remove [find name~"^(cfm-e2e58|fremd58)\$"]' >/dev/null
expect 3 '[:tostr [/interface/wifi/cap/get caps-man-addresses]] = "192.168.10.21" and [:tostr [/interface/wifi/cap/get caps-man-names]] = "sw1" and [/interface/wifi/datapath/get [find name="cfm-cap"] comment] = "cfm:wdp-cap cm=sw1"' "cm2: CAP points to sw1 (address and name from the manifest, remembered in the datapath)"
expect 3 '[:len [/interface/wifi/configuration/find where comment~"^cfm:wcf:l"]] = 2 and [/interface/wifi/datapath/get [find name="cfm-main"] vlan-id] = 20 and [:tostr [/interface/wifi/capsman/get enabled]] ~ "no|false"' "cm2: local fallback configuration per band, datapath with VLAN, no CAPsMAN"
mgr '$cfmSecretPush host=cm2' >/dev/null
expect 3 '[/interface/wifi/security/get [find name="cfm-main"] passphrase] = "lab-psk-12345"' "cm2: PSK for the local fallback by secret push"
expect 3 '![/ip/service/get [find name=api] disabled] and [/user/get [find name=hatest] group] = "cfm-api" and ![/user/get [find name=hatest] disabled]' "cm2 (manager-backup): API user active after the secret push (TODO 99)"
# Fleet state (TODO 99): HA reads the script cfm-fleet through the API from both managers (API forwarding of the lab)
printf '{"user":"hatest","password":"Api-Lab-2026"}' > "$LAB/fleet-ha.json"
out=$(python3 "$ROOT/tools/home-assistant/cfm_fleet.py" --config "$LAB/fleet-ha.json" "127.0.0.1:$((LABPORT+18)),127.0.0.1:$((LABPORT+38))" 2>&1)
echo "$out" | python3 -c 'import json,sys; j=json.load(sys.stdin); g=j["devices"]; assert j["manager"]=="cm1" and set(g)>={"cm1","sw1","cm2"} and g["sw1"]["apply"]=="ok" and isinstance(g["sw1"]["live"],int) and isinstance(g["sw1"]["intended"],int) and g["sw1"]["silent"] is False and j["updated"], j' 2>/dev/null && ok "cfm_fleet.py: script cfm-fleet via the API of the managers (cm1, sw1, cm2)" || { bad "cfm_fleet.py"; echo "$out" | tail -3; }
# api-ssl (DU2.1.1): capsmanApi with "ssl"="yes"; sslPort 8728 because the lab only forwards this port
mgr ':global cfmCheck; :foreach e in=([$cfmCheck]->"warn") do={ :put $e }' | grep -q "cfm-CHK246" && ok "\$cfmCheck: capsmanApi without ssl warns (CHK246)" || bad "\$cfmCheck: CHK246 missing"
mgr ':global e2eGs [/file/get [/file/find name="cfm/work/global.rsc"] contents]; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eGs . ":set (\$cfmG->\"capsmanApi\") {\"from\"={\"10.0.2.2/32\"};\"user\"=\"hatest\";\"ssl\"=\"yes\";\"sslPort\"=8728}\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" capsmanApi ssl" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 applied v$rv (capsmanApi ssl)" || bad "cm1 apply v$rv (ssl)"
agentwait 3 "$rv" cm2 || true
expect 1 '[/ip/service/get [find name=api] disabled] and ![/ip/service/get [find name=api-ssl] disabled] and [/ip/service/get [find name=api-ssl] port] = 8728 and [/ip/service/get [find name=api-ssl] certificate] = "cfm-api" and [:tostr [/ip/service/get [find name=api-ssl] available-from]] ~ "10.0.2.2"' "cm1: only api-ssl with the self-signed cfm-api, only for capsmanApi.from"
expect 1 '[:len [/certificate/find where name="cfm-api" and private-key and !trusted]] = 1 and [:len [/log/find where message~"^cfm-SYS023 "]] >= 1' "cm1: cfm-api with private key, not trusted, fingerprint in the log (SYS023)"
fp1=$(r 1 ':put [/certificate/get cfm-api fingerprint]' | tail -1 | tr -dc 0-9a-f)
fp3=$(r 3 ':put [/certificate/get cfm-api fingerprint]' | tail -1 | tr -dc 0-9a-f)
printf '{"user":"hatest","password":"Api-Lab-2026","ssl":true,"fingerprint":{"127.0.0.1":"%s"}}' "$fp1" > "$LAB/fleet-ha-ssl.json"
out=$(python3 "$ROOT/tools/home-assistant/cfm_fleet.py" --config "$LAB/fleet-ha-ssl.json" "127.0.0.1:$((LABPORT+18))" 2>&1)
echo "$out" | grep -q '"manager": "cm1"' && ok "cfm_fleet.py over api-ssl with fingerprint (cm1)" || { bad "cfm_fleet.py api-ssl"; echo "$out" | tail -3; }
printf '{"user":"hatest","password":"Api-Lab-2026","ssl":true,"verify":false}' > "$LAB/fleet-ha-ssl2.json"
out=$(python3 "$ROOT/tools/home-assistant/cfm_fleet.py" --config "$LAB/fleet-ha-ssl2.json" "127.0.0.1:$((LABPORT+38))" 2>&1)
# cm2 is the backup: it does not write cfm-fleet (only the primary does) - the message THA023 proves the TLS login
echo "$out" | grep -q "127.0.0.1:$((LABPORT+38)): .*cfm-fleet" && [ -n "$fp3" ] && [ "$fp3" != "$fp1" ] && ok "cfm_fleet.py over api-ssl without verification (cm2, own certificate, login ok; backup has no cfm-fleet)" || { bad "cfm_fleet.py api-ssl cm2"; echo "$out" | tail -3; }
printf '{"user":"hatest","password":"Api-Lab-2026","ssl":true,"fingerprint":"%s"}' "$(printf '0%.0s' $(seq 64))" > "$LAB/fleet-ha-ssl3.json"
out=$(python3 "$ROOT/tools/home-assistant/cfm_fleet.py" --config "$LAB/fleet-ha-ssl3.json" "127.0.0.1:$((LABPORT+18))" 2>&1)
echo "$out" | grep -q "$fp1" && ok "cfm_fleet.py: wrong fingerprint rejected" || { bad "cfm_fleet.py accepted a wrong fingerprint"; echo "$out" | tail -3; }
mgr ':global e2eGs; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eGs' >/dev/null
rv=$(mgr '$cfmRelease msg=" capsmanApi ohne ssl" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 applied v$rv (capsmanApi without ssl again)" || bad "cm1 apply v$rv (without ssl)"
agentwait 3 "$rv" cm2 || true
expect 1 '![/ip/service/get [find name=api] disabled] and [/ip/service/get [find name=api-ssl] disabled] and [:len [/certificate/find where name="cfm-api"]] = 0' "cm1: back on 8728, cfm-api removed (SYS025)"
# Fallback display (TODO 40d): status field wfb matches the CAP state (CHR without radios: connected or not)
conn=$(r 3 ':put [:len [:tostr [/interface/wifi/cap/get current-caps-man-identity]]]' | tail -1 | tr -dc 0-9)
t0=$(stat cm2 t); mgr '$cfmPush host=cm2 force=yes' >/dev/null
waitrun cm2 "$t0"
w=$(stat cm2 wfb | tr -dc 0-9)
if [ "${conn:-0}" = 0 ]; then
  [ "$w" = 1 ] && mgr '$cfmStatus' | grep -q "$(txr NTF016)" && ok "cm2 without CAPsMAN connection: \$cfmStatus shows Wi-Fi local" || bad "fallback display missing (wfb=$w)"
else
  [ -z "$w" ] && ok "cm2 connected to the CAPsMAN: no fallback display" || bad "fallback display despite connection (wfb=$w)"
fi
applied cm2 || true
stat cm2 stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "role ap idempotent" || bad "ap idempotent: $(stat cm2 stats)"
# Guest SSID with fallback, guest VLAN isolated (DW1.12, DP3.1.1). Local virtual APs only exist on radios (CHR has
# none); the script cfm-fallback (every 10 s) comes because of fallback/isolate and after connecting adds to cfm-iso or
# removes references to interfaces that have disappeared - like the agent in every run
mgr ':global e2eWf [/file/get [/file/find name="cfm/work/wifi.rsc"] contents]; :global e2eVf [/file/get [/file/find name="cfm/work/vlans.rsc"] contents]; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eWf . ":set (\$cfmWifi->\"ssids\"->\"guest\"->\"fallback\") \"yes\"\n"); /file/set [/file/find name="cfm/work/vlans.rsc"] contents=($e2eVf . ":set (\$cfmVlans->\"40\"->\"isolate\") \"yes\"\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" Gast fallback+isolate" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 3 "$rv" cm2 && ok "cm2 (ap) applied v$rv (guest fallback, VLAN 40 isolated)" || { bad "cm2 Apply v$rv"; r 3 '/log/print where message~"^cfm-"' | tail -6; }
agentwait 1 "$rv" cm1 || true; agentwait 2 "$rv" sw1 || true
expect 3 '[:len [/file/find where name="cfm/dl/lib/ap.fbwatch.rsc"]] = 1 and [:len [/system/script/find where name="cfm-fallback" and source~"fbwatch iso="]] = 1 and [/system/scheduler/get [find name="cfm-fallback"] interval] = 00:00:10' "cm2: script cfm-fallback (body ap.fbwatch) every 10 s"
expect 3 '[:typeof [:find [/system/script/get [find name="cfm-fallback"] source] ":local iso ({\"40\"=1})"]] = "num" and [:len [/interface/wifi/find where comment~"^cfm:wfb:"]] = 0' "cm2: cfm-fallback knows the isolated VLAN 40; without radios no local fallback APs"
expect 3 '[:typeof ([:deserialize from=json [/file/get cfm/state.json contents]]->"iso"->"40")] != "nothing" and [:len [/interface/list/find where name="cfm-iso"]] = 1' "cm2: agent remembers the isolated VLAN 40 (DP3.1.1)"
if [ "${conn:-0}" = 0 ]; then
  r 3 ':global cfmFbN 0; /system/script/run cfm-fallback; /system/script/run cfm-fallback' >/dev/null
  r 3 ':global cfmFbN; :put ($cfmFbN >= 2)' | grep -q true && ok "cm2: cfm-fallback counts the ticks without CAPsMAN" || bad "cm2: cfm-fallback does not count"
fi
# cfm-fallback reconciles cfm-iso with every cycle, connected as well as in the fallback (DW1.12.2; hardware 2026-11-18:
# the 5 GHz guest slave only appeared after the CAC and stayed open until the agent run): one cycle is enough
for _ in $(seq 1 30); do r 3 ':put [:len [/system/script/job/find where script="cfm-agent"]]' | tail -1 | grep -qx 0 && break; sleep 3; done
r 3 '/system/scheduler/disable [find name="cfm-fallback"]; /interface/bridge/add name=isotmp; /interface/list/member/add list=cfm-iso interface=isotmp comment="cfm:ilm:ISO:isotmp"; /interface/bridge/remove [find name=isotmp]; /system/script/run cfm-fallback' >/dev/null
expect 3 '[:len [/interface/list/member/find where comment="cfm:ilm:ISO:isotmp"]] = 0 and [:len [/log/find where message~"^cfm-APL046 .*isotmp "]] >= 1' "cm2: cfm-fallback cleans up cfm-iso already in the first tick (DW1.12.2)"
r 3 '/system/scheduler/enable [find name="cfm-fallback"]' >/dev/null
# agent reconciliation (DP3.1.1) stays
for _ in $(seq 1 60); do r 3 ':put [:len [/system/script/job/find where script="cfm-agent"]]' | tail -1 | grep -qx 0 && break; sleep 3; done
r 3 '/system/scheduler/disable [find name="cfm-fallback"]; /interface/bridge/add name=isotmp2; /interface/list/member/add list=cfm-iso interface=isotmp2 comment="cfm:ilm:ISO:isotmp2"; /interface/bridge/remove [find name=isotmp2]' >/dev/null
# Agent run by $cfmPush: as admin (SSH) it gets no manifest and stops before the reconciliation (lab 2026-11-05)
for _ in 1 2 3; do
  for _ in $(seq 1 30); do r 3 ':put [:len [/system/script/job/find where script="cfm-agent"]]' | tail -1 | grep -qx 0 && break; sleep 3; done
  mgr '$cfmPush host=cm2' >/dev/null
  for _ in $(seq 1 12); do r 3 ':put [:len [/interface/list/member/find where comment="cfm:ilm:ISO:isotmp2"]]' | tail -1 | grep -qx 0 && break 2; sleep 5; done
done
expect 3 '[:len [/interface/list/member/find where comment="cfm:ilm:ISO:isotmp2"]] = 0 and [:len [/log/find where message~"^cfm-APL046 .*isotmp2 "]] >= 1' "cm2: agent removes the cfm-iso entry of a vanished interface (DP3.1.1)"
r 3 '/system/scheduler/enable [find name="cfm-fallback"]' >/dev/null
mgr ':global e2eWf; :global e2eVf; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eWf; /file/set [/file/find name="cfm/work/vlans.rsc"] contents=$e2eVf' >/dev/null
rv=$(mgr '$cfmRelease msg=" Gast fallback+isolate aus" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 3 "$rv" cm2 && ok "cm2 applied v$rv (without fallback/isolate)" || bad "cm2 Apply v$rv"
agentwait 1 "$rv" cm1 || true; agentwait 2 "$rv" sw1 || true
expect 3 '[:len [/interface/list/find where name="cfm-iso"]] = 0 and [:len [/system/script/find where name="cfm-fallback"]] = 0 and [:len [/system/scheduler/find where name="cfm-fallback"]] = 0' "cm2: cfm-iso and cfm-fallback cleaned up"
# AP with wifi-qcom-ac (TODO 23): \$cfmCheck warns based on the reported packages (status changed for a moment)
out=$(mgr ':local f [/file/find name="cfm-ram/state/cm2/status.dat"]; :local c [/file/get $f contents]; :local j [:deserialize from=json $c]; :set ($j->"pkgs") ({"routeros";"wifi-qcom-ac"}); /file/set $f contents=[:serialize to=json $j]; :global cfmCheck; :foreach e in=([$cfmCheck]->"warn") do={ :put ("W " . $e) }; /file/set $f contents=$c')
echo "$out" | grep -q "W cfm-CHK154.*cm2" && ok "\$cfmCheck warns about wifi-qcom-ac on the AP (TODO 23)" || { bad "warning wifi-qcom-ac missing"; echo "$out" | tail -3; }
# CAPsMAN back to cm1: cm2 follows, renews certificates
nc=$(r 3 ':put [:len [/certificate/find where trust-store=capsman]]' | tail -1 | tr -dc 0-9)
invrole "manager" "capsman,manager" "switch,router,capsman" "switch,router"
applied sw1 && ok "sw1 applied without role capsman" || bad "sw1: $(stat sw1 res)"
expect 2 '[:len [/file/find where name="cfm/dl/lib/lib-wifi.rsc"]] = 0 and [:len [/file/find where name="cfm/dl/lib/lib.rsc"]] = 1' "sw1 without Wi-Fi role: lib-wifi.rsc no longer in the manifest, removed from dl/ (DG4.3, DG4.4)"
expect 2 '[:tostr [/interface/wifi/capsman/get enabled]] ~ "no|false" and [:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov"]] = 0' "sw1: CAPsMAN off and cleaned up"
applied cm1 capsman,manager && ok "cm1 CAPsMAN again (role capsman back)" || bad "cm1: $(stat cm1 res)"
mgr '$cfmSecretPush host=cm1' >/dev/null
expect 1 '[:tostr [/interface/wifi/capsman/get enabled]] ~ "yes|true" and [:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov"]] >= 2' "cm1: CAPsMAN active again after the secret push"
applied cm2 && ok "cm2 follows the CAPsMAN" || bad "cm2: $(stat cm2 res)"
expect 3 '[:tostr [/interface/wifi/cap/get caps-man-names]] = "cm1" and [/interface/wifi/datapath/get [find name="cfm-cap"] comment] = "cfm:wdp-cap cm=cm1"' "cm2: CAP points to cm1"
if [ "${nc:-0}" -gt 0 ]; then
  expect 3 '[:len [/log/find where message~"^cfm-WIF036 "]] >= 1' "cm2: certificates of the old CAPsMAN renewed ($nc before)"
else echo "  - cm2 had no CAPsMAN certificates (CAP without radios), renewal not checkable"; fi
invrole "manager-backup,ap" "manager-backup"
applied cm2 manager-backup && ok "cm2 only manager-backup again" || bad "cm2: $(stat cm2 res)"
mgr ':global e2eG; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eG' >/dev/null
rv=$(mgr '$cfmRelease msg=" capsmanApi aus" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 applied v$rv (without capsmanApi)" || bad "cm1 Apply v$rv"
agentwait 2 "$rv" sw1 || true; agentwait 3 "$rv" cm2 || true
expect 1 '[/ip/service/get [find name=api] disabled] and [:len [/user/find where name=hatest]] = 0' "cm1: no API access without capsmanApi"
expect 2 '[:len [/ip/firewall/filter/find where comment~"^cfm:fw:" and dst-port="8728"]] = 0' "sw1 (router): no forward rule without capsmanApi"
expect 3 '[:len [/interface/wifi/configuration/find where comment~"^cfm:wcf"]] = 0 and [:len [/interface/wifi/security/find where comment~"^cfm:wsec"]] = 0' "cm2: Wi-Fi profiles cleaned up without role ap"
r 3 '/interface/wifi/cap/set enabled=no' >/dev/null

expect 3 '[:len [/log/find where message~"login failure for user cfmd-cm2 from 192.168.10.3"]] = 0' "cm2: agent never asks itself (TODO 44)"
expect 2 '[:len [/log/find where message~"deprecation warning"]] = 0' "sw1: no deprecation warning (/ip/service available-from, TODO 43)"

[ "$fail" != "$f14" ] && cm2diag 14c
}

s_14d() {
step "14d. Watchdog: apply cuts the path to the manager -> rollback after expiry"
# sw1.post.rsc switches off the management address: the apply succeeds, the confirmation fails. Only the scheduler
# cfm-watchdog rolls back (default watchdog=5m, created without start-time - RouterOS 7.24 to 7.24.4: "scheduler scripts
# with the default start date and time not being triggered"), whose run tries to fetch the manifest repeatedly for
# another 2 min (TODO 44). Interval for the test 90 s instead of 5 min (global.rsc, the manager writes it into the
# manifest)
rv=$(mgr ':global e2eGw [/file/get "cfm/work/global.rsc" contents]; /file/set "cfm/work/global.rsc" contents=($e2eGw . ":set (\$cfmG->\"watchdog\") \"90s\"\n"); /file/add name="cfm/work/hosts/sw1.post.rsc" contents=":global cfmDry; :if (\$cfmDry != true) do={ /ip/address/disable [find where address=\"192.168.10.21/24\"] }"; $cfmRelease msg=" Watchdog-Test"' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
for _ in $(seq 1 45); do r 2 ':put [:len [/ip/address/find where address="192.168.10.21/24" and disabled]]' | grep -qx 1 && break; sleep 4; done
expect 2 '[:len [/ip/address/find where address="192.168.10.21/24" and disabled]] = 1 and [:len [/system/scheduler/find where name="cfm-watchdog"]] = 1' "sw1: v$rv applied, MGMT address off, watchdog armed"
r 2 '/system/scheduler/print detail where name="cfm-watchdog"' | grep -o 'start-date=[^ ]* start-time=[^ ]*' | head -1 | sed 's/^/    /'
# Watchdog + retries (fetches from both managers with a timeout, ~5 min in the lab) + reboot; if an agent is still
# running at the first time, the watchdog pauses once (APL074), budget ~20 min
for _ in $(seq 1 200); do r 2 ':put [:len [/ip/address/find where address="192.168.10.21/24" and !disabled]]' 2>/dev/null | grep -qx 1 && break; sleep 6; done
waitssh 2
for _ in $(seq 1 45); do [ "$(statw sw1 bad)" = "$rv" ] && break; sleep 2; done
[ "$(stat sw1 bad)" = "$rv" ] && [ "$(stat sw1 res)" = rollback-watchdog ] && ok "sw1: watchdog rolled back (res=rollback-watchdog, v$rv as bad)" || { bad "Watchdog: res=$(stat sw1 res) bad=$(stat sw1 bad)"; diag step14d; }
expect 2 '[:len [/ip/address/find where address="192.168.10.21/24" and !disabled]] = 1 and [:len [/system/scheduler/find where name="cfm-watchdog"]] = 0' "sw1: MGMT address on again, no watchdog any more"
rv=$(mgr ':global e2eGw; /file/set "cfm/work/global.rsc" contents=$e2eGw; /file/remove [find name="cfm/work/hosts/sw1.post.rsc"]; $cfmRelease msg=" Watchdog-Test zurück"' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && [ "$(stat sw1 res)" = ok ] && ok "sw1 applied v$rv without post.rsc" || bad "sw1 Apply v$rv: $(stat sw1 res)"
# Watchdog next to a running agent (DG2.3.1): pause once (APL074), act the next time. A run hangs in cfmFetch while
# cfmMirBusy is set (waiting point for the mirror of the backup manager)
r 2 ':global cfmMirBusy; :set cfmMirBusy 1; :execute script="/system script run cfm-agent"' >/dev/null; sleep 3
r 2 ':global cfmArg "wd"; /system script run cfm-agent' >/dev/null
expect 2 '[:len [/log/find where message~"^cfm-APL074 "]] = 1 and [:len [/system/script/job/find where script="cfm-agent"]] = 1' "watchdog next to a running agent: skipped once (APL074), the agent keeps running"
r 2 ':global cfmMirBusy; :set cfmMirBusy' >/dev/null
r 2 ':global cfmArg "wd"; /system script run cfm-agent' >/dev/null
expect 2 '[:len [/log/find where message~"^cfm-APL074 "]] = 1 and [:len [/system/scheduler/find where name="cfm-watchdog"]] = 0' "watchdog without skipping the second time"
}

s_14e() {
step "14e. Admin SSH keys per user (DS3.3)"
# A file of an unknown user is warned about, a broken line is an error
out=$(mgr '/file/add name="cfm/work/authorized_keys.niemand" contents="ssh-ed25519 AAAA== x\nkaputt\n"; :delay 200ms; :global cfmCheck; :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; :foreach e in=($ck->"warn") do={ :put ("W " . $e) }; /file/remove [find name="cfm/work/authorized_keys.niemand"]')
echo "$out" | grep -q "W cfm-CHK211" && echo "$out" | grep -q "ERR cfm-CHK215 authorized_keys.niemand: [^ ]* 2:" && ! echo "$out" | grep -q "$(txr CHK215 rel='authorized_keys.niemand' ln=1)" && ok "\$cfmCheck: unknown user warned, broken line 2 an error" || { bad "check authorized_keys.<user>"; echo "$out" | grep niemand; }
# netadmin: lab key + second key; a key added by hand on sw1 is removed, the login by key works
rm -f "$LAB/e2e_k2" "$LAB/e2e_k2.pub" "$LAB/e2e_k3" "$LAB/e2e_k3.pub"
ssh-keygen -q -t ed25519 -N "" -C "e2e@zwei" -f "$LAB/e2e_k2"; ssh-keygen -q -t ed25519 -N "" -C "e2e@hand" -f "$LAB/e2e_k3"
printf '# Testkeys\n%s\n\n%s\n' "$(cat "$LAB/lab_key.pub")" "$(cat "$LAB/e2e_k2.pub")" > "$LAB/ak.netadmin"
echo "put $LAB/ak.netadmin cfm/work/authorized_keys.netadmin" | put 1
r 2 "/user/ssh-keys/add user=netadmin key=\"$(cat "$LAB/e2e_k3.pub")\"" >/dev/null
v0=$(stat sw1 v)
out=$(mgr '$cfmPlan host=sw1')
echo "$out" | grep -q "cfm-XSK001.*netadmin.*2.*1" && ok "plan: 2 keys new, hand-made key removed" || { bad "plan: admin SSH keys"; echo "$out" | tail -5; }
rv=$(mgr '$cfmRelease msg=" Admin-Keys" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && ok "sw1 applied v$rv (admin keys)" || bad "sw1 Apply v$rv"
agentwait 1 "$rv" cm1 || true; agentwait 3 "$rv" cm2 || true
mgr "\$cfmDiff ver=$v0 to=$rv" | grep -q "$(txr SHW038)" && ok "\$cfmDiff: key file affects all devices" || bad "\$cfmDiff without all devices"
expect 2 '[:len [/user/ssh-keys/find where user=netadmin]] = 2 and [:len [/user/ssh-keys/find where user=netadmin and info="e2e@hand"]] = 0 and [:len [/user/ssh-keys/find where user=netadmin and info="e2e@zwei"]] = 1' "sw1: netadmin has exactly the two keys of the file, hand-made key removed"
expect 2 '[:len [/user/ssh-keys/find where user!=netadmin and info~"e2e@"]] = 0' "sw1: other users without a file untouched"
expect 2 '[:len [/file/find where name="cfm/dl/lib/base.sshkeys.rsc"]] = 1' "sw1: feature module base.sshkeys in the manifest as long as there is an authorized_keys.<user> (DG4.6)"
out=$(ssh -p $((LABPORT+20)) "${O[@]}" -o BatchMode=yes -i "$LAB/e2e_k2" netadmin@127.0.0.1 ':put keyok' 2>&1 | tr -d '\r')
echo "$out" | grep -q keyok && ok "sw1: login as netadmin with the second key" || bad "key login netadmin: $(echo "$out" | tail -1)"
lm0=$(r 2 ':put [/file/get cfm/dl/roles/base.rsc last-modified]' | tail -1)
applied sw1 || true
stat sw1 stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "keys idempotent (second apply without change)" || bad "Keys idempotent: $(stat sw1 stats)"
lm1=$(r 2 ':put [/file/get cfm/dl/roles/base.rsc last-modified]' | tail -1)
[ -n "$lm0" ] && [ "$lm0" = "$lm1" ] && ok "reapply does not reload unchanged files (DG4.4)" || bad "reapply reloaded roles/base.rsc ($lm0 -> $lm1)"
expect 1 '[:len [/file/find where name="cfm/dl/lib/lib-wifi.rsc"]] = 1' "cm1 (manager): Wi-Fi part lib/lib-wifi.rsc in the manifest (DG4.3)"
# revoke all keys of a person = empty the file; then remove the file (step 15 logs in as netadmin by password)
echo "# entzogen" > "$LAB/ak.netadmin"; echo "put $LAB/ak.netadmin cfm/work/authorized_keys.netadmin" | put 1
rv=$(mgr '$cfmRelease msg=" Admin-Keys entzogen" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 || true; agentwait 1 "$rv" cm1 || true; agentwait 3 "$rv" cm2 || true
expect 2 '[:len [/user/ssh-keys/find where user=netadmin]] = 0' "sw1: empty file revokes all keys of netadmin"
expect 1 '[:len [/user/ssh-keys/find where user=netadmin]] = 0' "cm1: empty file revokes all keys of netadmin"
mgr '/file/remove [find name="cfm/work/authorized_keys.netadmin"]' >/dev/null
}

s_14f() {
step "14f. Notifications (DU4.1)"
# Receiver on the host; the VMs reach it through the QEMU user net as 10.0.2.2
NP=$((LABPORT + 91)); NL="$LAB/notify.log"; : > "$NL"
sink
out=$(mgr ':global cfmDays; :global cfmNotifyLic; :put ("D=" . [$cfmDays "1970-01-01"] . "," . [$cfmDays "2000-02-29"] . "," . [$cfmDays "2000-03-01"] . "," . [$cfmDays "2024-02-29 10:00:00"] . "," . [$cfmDays "2026-10-08"] . "," . [$cfmDays "oct/08/2026"]); :put ("L1=" . [$cfmNotifyLic now="2026-10-08" renew="2026-10-07 23:00:00" deadline="2026-11-18 00:00:00" warn=14]); :put ("L2=" . [$cfmNotifyLic now="2026-10-08" renew="2026-10-08 01:00:00" deadline="2026-11-18" warn=14]); :put ("L3=" . [$cfmNotifyLic now="2026-11-05" renew="2026-12-01" deadline="2026-11-18" warn=14]); :put ("L4=" . [$cfmNotifyLic now="2026-10-08" renew="" deadline="" warn=14])')
echo "$out" | grep -q "^D=0,11016,11017,19782,20734,-1$" && ok "\$cfmDays: days since 1970 (leap years, time of day, unreadable = -1)" || { bad "\$cfmDays"; echo "$out" | grep "^D="; }
echo "$out" | grep -q "^L1=$(txr NTF008 rn=2026-10-07)" && echo "$out" | grep -qx "L2=" && echo "$out" | grep -q "^L3=$(txr NTF009 r='' dl="2026-11-18" today="13")" && echo "$out" | grep -qx "L4=" && ok "license: overdue, in time, expiry in 13 days, without data" || { bad "license check"; echo "$out" | grep "^L"; }
out=$(mgr '$cfmNotify test=yes')
echo "$out" | grep -q "$(txr NTF001)" && ok "off without notify.url" || { bad "notify without URL"; echo "$out" | tail -2; }
mgr ':global e2eG [/file/get [/file/find name="cfm/work/global.rsc"] contents]; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG . ":set (\$cfmG->\"notify\"->\"url\") \"http://10.0.2.2:'"$NP"'/hook\"\n:set (\$cfmG->\"notify\"->\"site\") \"Labor\"\n")' >/dev/null
out=$(mgr ':global cfmCheck; :global e2eG; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG . ":set (\$cfmG->\"notify\") {\"url\"=\"ftp://x\";\"stale\"=\"bald\";\"tlsWarn\"=\"zwei Wochen\"}\n"); :foreach e in=([$cfmCheck]->"err") do={ :put ("ERR " . $e) }; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG . ":set (\$cfmG->\"notify\"->\"url\") \"http://10.0.2.2:'"$NP"'/hook\"\n:set (\$cfmG->\"notify\"->\"site\") \"Labor\"\n")')
echo "$out" | grep -q "ERR cfm-CHK193.*ftp://x" && echo "$out" | grep -q "ERR cfm-CHK194.*stale.*bald" && echo "$out" | grep -q "ERR cfm-CHK194.*tlsWarn" && ok "\$cfmCheck: notify URL and time value checked" || { bad "\$cfmCheck notify"; echo "$out" | tail -3; }
rv=$(mgr '$cfmRelease msg=" notify" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 || true; agentwait 1 "$rv" cm1 || true; agentwait 3 "$rv" cm2 || true
# 14e deleted authorized_keys.netadmin from work/: the file must not stay in dl/ (DG4.4)
expect 2 '[:len [/file/find where name="cfm/dl/authorized_keys.netadmin"]] = 0 and [:len [/file/find where name="cfm/dl/roles/base.rsc"]] = 1' "sw1: deleted authorized_keys.netadmin also removed from dl/ (DS3.3, DG4.4)"
expect 2 '[:len [/file/find where name="cfm/dl/lib/base.sshkeys.rsc"]] = 0' "sw1: without authorized_keys.<user> also no feature module base.sshkeys (DG4.6)"
out=$(mgr '$cfmNotify test=yes; $cfmNotify ev="e2e" host="sw1" st="once" msg=("Pr\C3\BCfung \C3\A4\C3\B6\C3\BC \"x\"")')
echo "$out" | grep -q "$(txr "NTF005|NTF006" u="http://10.0.2.2:$NP/hook.*")" && nwait '"ev": "test"' && ok "probe message delivered" || { bad "probe message"; echo "$out" | tail -2; }
nwait '"ev": "e2e"' && grep '"ev": "e2e"' "$NL" | grep -q '"site": "Labor", "host": "sw1", "ev": "e2e", "state": "once", "msg": "Prüfung äöü \\"x\\"", "text": "Labor: sw1 - Prüfung äöü \\"x\\""' && grep '"ev": "e2e"' "$NL" | grep -q '"_ct": "application/json"' && ok "JSON with umlauts and quotes, Content-Type application/json" || { bad "JSON of the message"; tail -1 "$NL"; }
grep '"ev": "test"' "$NL" | grep -q '"level": "info", "device": "cm1", "message": "Labor: '"$(txr NTF002)"'"' && grep '"ev": "e2e"' "$NL" | grep -q '"level": "warning", "device": "sw1"' && ok "level/device/message (probe info, device instead of sender)" || { bad "level/device/message"; grep '"ev": "test"' "$NL" | tail -1; }
# Switchable port from Home Assistant (DP1.4.1): API also on a device with portSwitch (sw1 is not the CAPsMAN here, that
# is cm1), password by secret push, every change as a message to the webhook
r 2 '/interface/eoip/add name=dock remote-address=127.0.0.2 tunnel-id=77 local-address=127.0.0.1' >/dev/null
mgr ':global e2eP15 [/file/get [/file/find name="cfm/work/hosts/sw1.rsc"] contents]; /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=($e2eP15 . ":set (\$cfmHost->\"ports\"->\"dock\") \"hybrid:20\"\n:set (\$cfmHost->\"portSwitch\") {\"dock\"={\"port\"=\"dock\";\"alt\"=\"access:40\"}}\n"); :global e2eG15 [/file/get [/file/find name="cfm/work/global.rsc"] contents]; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG15 . ":set (\$cfmG->\"capsmanApi\") {\"from\"={\"10.0.2.2/32\"};\"user\"=\"hatest\"}\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" portSwitch mit API" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && ok "sw1 applied v$rv (portSwitch, capsmanApi)" || { bad "sw1 apply v$rv (portSwitch with API)"; r 2 '/log/print where message~"^cfm-"' | tail -5; }
agentwait 1 "$rv" cm1 || true
expect 2 '![/ip/service/get [find name=api] disabled] and [:tostr [/ip/service/get [find name=api] available-from]] ~ "10.0.2.2" and [/user/get [find name=hatest] group] = "cfm-api" and [:len [/ip/firewall/filter/find where comment~"^cfm:capi" and dst-port="8728" and src-address~"10.0.2.2"]] = 1' "sw1 (portSwitch, no CAPsMAN): API only for capsmanApi.from, user hatest, allow rule in local-input (DP1.4.1)"
expect 2 '[:len [/ip/firewall/filter/find where comment~"^cfm:fw:" and chain=forward and out-interface-list="Z-mgmt" and dst-port="8728" and src-address~"10.0.2.2"]] = 1' "sw1 (router): forward rule to the API into the MGMT zone"
mgr '$cfmSecret key=user.hatest value="Lab-Api-12345"; $cfmSecretPush host=sw1' >/dev/null
expect 2 '![/user/get [find name=hatest] disabled]' "sw1: API user active after the secret push (portSwitch)"
r 2 '/system script run cfm-port-dock-alt' >/dev/null
nwait '"ev": "port"' && grep '"ev": "port"' "$NL" | grep -q '"site": "Labor", "host": "sw1", "ev": "port", "state": "alt", "msg": "'"$(txr XPS005 p=dock nm=dock s=alt)"'"' && grep '"ev": "port"' "$NL" | grep -q '"level": "info", "device": "sw1", "message": "Labor: sw1 - '"$(txr XPS005 p=dock nm=dock s=alt)"'", "key": "port:sw1:dock", "port": "dock", "interface": "dock"' && ok "webhook message on switching (ev port, state alt, key port:sw1:dock)" || { bad "webhook message of the port"; grep '"ev": "port"' "$NL" | tail -1; r 2 '/log/print where message~"Port dock"' | tail -3; }
r 2 '/system script run cfm-port-dock-normal' >/dev/null
nwait '"ev": "port", "state": "normal"' && ok "back to normal reported as well" || bad "message normal missing"
mgr ':global e2eP15; :global e2eG15; /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=$e2eP15; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eG15; :set e2eP15; :set e2eG15' >/dev/null
rv=$(mgr '$cfmRelease msg=" ohne portSwitch/API" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && ok "sw1 applied v$rv (without portSwitch/API)" || bad "sw1 apply v$rv (without portSwitch/API)"
agentwait 1 "$rv" cm1 || true
expect 2 '[/ip/service/get [find name=api] disabled] and [:len [/user/find where name=hatest]] = 0 and [:len [/ip/firewall/filter/find where comment~"^cfm:capi"]] = 0 and [:len [/system/script/find where name~"^cfm-port-"]] = 0' "sw1: without portSwitch and capsmanApi the API, user, allow rule and scripts are gone"
r 2 '/interface/eoip/remove [find name=dock]' >/dev/null
# Umlauts above as bytes (\C3\BC): the console discards multi-byte characters from the ssh command line. Fake states of
# sw1 in the collected status: silent (no status), apply error, Wi-Fi local, update failed
setst() { mgr ':global cfmJson; :global cfmWrite; :global cfmRead; :global cfmNow; :global e2eS; :if ([:typeof $e2eS] != "str") do={ :set e2eS [$cfmRead "cfm-ram/state/sw1/status.dat"] }; :local s [$cfmJson "cfm-ram/state/sw1/status.dat"]; :set ($s->"seen") ([$cfmNow] - 3600); :set ($s->"res") "failed e2e"; :set ($s->"wfb") 1; :set ($s->"upg") "'"$(tx APL057 tv=7.0.0)"'"; $cfmWrite "cfm-ram/state/sw1/status.dat" [:serialize to=json $s]; :global cfmNotifyTick; :put ("NT=" . [$cfmNotifyTick])'; }
rest() { mgr ':global cfmWrite; :global e2eS; $cfmWrite "cfm-ram/state/sw1/status.dat" $e2eS; :set e2eS; :global cfmNotifyTick; :put ("NT=" . [$cfmNotifyTick])'; }
# Counts only for sw1: since TODO 64 ros reports "on" as well (host empty)
ON='"host": "sw1", "ev": "[a-z]*", "state": "on"'; OFF='"host": "sw1", "ev": "[a-z]*", "state": "off"'
setst >/dev/null
nwait "$ON" 4 && for e in silent apply wlan update; do grep -q "\"host\": \"sw1\", \"ev\": \"$e\", \"state\": \"on\"" "$NL" || bad "no message $e"; done && ok "four messages on entering (silent, apply, wlan, update)" || { bad "messages on entering: $(grep -c "$ON" "$NL")"; grep "$ON" "$NL" | cut -c1-160; }
grep '"ev": "apply", "state": "on"' "$NL" | grep -q '"level": "error"' && grep '"ev": "silent", "state": "on"' "$NL" | grep -q '"level": "error"' && grep '"ev": "wlan", "state": "on"' "$NL" | grep -q '"level": "warning"' && grep '"ev": "update", "state": "on"' "$NL" | grep -q '"level": "action"' && ok "level: apply/stumm error, wlan warning, update action" || bad "level on entering: $(grep '"state": "on"' "$NL" | grep -o '"ev": "[a-z]*".*"level": "[a-z]*"' | sed 's/"state.*"level"/ level/' | tr '\n' ' ')"
grep '"ev": "apply", "state": "on"' "$NL" | grep -q '"msg": "'"$(txr NTF092 p='failed e2e')"'"' && grep '"ev": "silent", "state": "on"' "$NL" | grep -q '"msg": "'"$(txr NTF015 sn='6[0-9]')"'"' && ok "texts: apply error, silent for 60 min" || bad "message texts: $(grep '"state": "on"' "$NL" | cut -c1-200 | head -2)"
setst >/dev/null; sleep 2
[ "$(grep -c "$ON" "$NL")" = 4 ] && ok "not a second time as long as the state stays" || bad "repetition: $(grep -c "$ON" "$NL") messages"
rest >/dev/null
nwait "$OFF" 4 && grep '"ev": "apply", "state": "off"' "$NL" | grep -q '"msg": "'"$(txr NTF096 m="$(txr NTF092 p='failed e2e')")"'"' && ok "four messages \"ok again\"" || { bad "messages ok again: $(grep -c "$OFF" "$NL")"; }
[ "$(grep "$OFF" "$NL" | grep -c '"level": "warning"')" = 4 ] && ok "\"ok again\" with level warning" || bad "level of ok again"
# TLS (TODO 25, DS3.6.1): expiry in less than tlsWarn (14 days), error of the agent; silent without a certificate (d -1)
tlsst() { mgr ':global cfmJson; :global cfmWrite; :global cfmRead; :global e2eS; :if ([:typeof $e2eS] != "str") do={ :set e2eS [$cfmRead "cfm-ram/state/sw1/status.dat"] }; :local s [$cfmJson "cfm-ram/state/sw1/status.dat"]; :set ($s->"tls") {"cn"="sw1.e2e.example";"d"='"$1"';"st"="'"$2"'";"e"="'"$3"'"}; $cfmWrite "cfm-ram/state/sw1/status.dat" [:serialize to=json $s]; :global cfmNotifyTick; :put ("NT=" . [$cfmNotifyTick])'; }
tlsst 20 ok "" >/dev/null; sleep 2
! grep -q '"ev": "tls"' "$NL" && ok "TLS: 20 days left - no message" || bad "TLS message at 20 days"
tlsst 5 csr "" >/dev/null
nwait '"ev": "tls", "state": "on"' && grep '"ev": "tls", "state": "on"' "$NL" | grep -q '"msg": "'"$(txr NTF020 cn=sw1.e2e.example tt="$(txr NTF018 td=5)")"'".*"level": "warning".*"key": "tls:sw1"' && ok "TLS: expiry in 5 days reported (ev tls, key tls:sw1)" || { bad "TLS expiry not reported"; grep '"ev": "tls"' "$NL" | tail -1 | cut -c1-250; }
tlsst -1 csr "" >/dev/null
nwait '"ev": "tls", "state": "off"' && ok "TLS: without a certificate (d -1) no open message, ok again" || bad "TLS off missing"
tlsst 60 err "CSR: e2e" >/dev/null
nwait '"ev": "tls", "state": "on"' 2 && grep '"ev": "tls", "state": "on"' "$NL" | tail -1 | grep -q '"msg": "'"$(txr NTF091 te='CSR: e2e')"'"' && ok "TLS: error of the agent reported" || { bad "TLS error not reported"; grep '"ev": "tls"' "$NL" | tail -1 | cut -c1-250; }
rest >/dev/null; nwait '"ev": "tls", "state": "off"' 2 && ok "TLS: ok again after the error" || bad "TLS off after the error missing"
# new RouterOS version (level action): real query at MikroTik, then with a faked version; only once per version, even if
# asked again
inet
mgr ':global cfmRosLatest; :put ("RL=" . [$cfmRosLatest])' | grep -qE '^RL=7\.[0-9]+' && ok "newest RouterOS version queried at MikroTik" || bad "NEWESTa7 not fetchable: $(mgr ':global cfmRosLatest; :put ("RL=" . [$cfmRosLatest])' | tail -1)"
rost() { mgr ':global cfmJson; :global cfmWrite; :local j [$cfmJson "cfm/meta/notify.dat"]; :set ($j->"rost") 0; $cfmWrite "cfm/meta/notify.dat" [:serialize to=json $j]; :global cfmRosFake "'"${1:-7.99.1}"'"; :global cfmNotifyTick; :put ("NT=" . [$cfmNotifyTick]); :set cfmRosFake'; }
rost >/dev/null
nwait 'RouterOS 7.99.1' && grep 'RouterOS 7.99.1' "$NL" | grep -q '"state": "on", "msg": "'"$(txr NTF095 nv=7.99.1 ch=stable old='.*sw1=7\.[0-9.]*.*')"'.*"level": "action".*"key": "ros:7.99.1", "ver": "7.99.1"' && ok "new version reported (on, level action, older devices named, key ros:7.99.1, ver)" || { bad "message new version"; grep '"ev": "ros"' "$NL" | tail -1 | cut -c1-250; }
rost >/dev/null; sleep 2
[ "$(grep -c 'RouterOS 7.99.1' "$NL")" = 1 ] && ok "the same version not a second time" || bad "version reported several times: $(grep -c 'RouterOS 7.99.1' "$NL")"
expect 1 '[:len ([:deserialize from=json [/file/get cfm/meta/notify.dat contents]]->"act")] = 0' "notify.dat: no open states"
# ros as a state (TODO 64): open in roso; a newer version closes the old one (superseded) before the new "on"; if all
# devices are up to date, "off" in every tick
grep '"ev": "apply", "state": "on"' "$NL" | grep -q '"key": "apply:sw1"' && grep '"ev": "test"' "$NL" | grep -q '"key": "test:"' && ok "key <ev>:<host> on all messages (TODO 64)" || bad "key missing: $(grep '"ev": "apply", "state": "on"' "$NL" | head -1 | cut -c1-200)"
expect 1 '[:tostr ([:deserialize from=json [/file/get cfm/meta/notify.dat contents]]->"roso")] = "v7.99.1"' "notify.dat: roso v7.99.1 open"
rost 7.99.2 >/dev/null
nwait 'RouterOS 7.99.2 (stable)' && grep -n '"ev": "ros"' "$NL" | grep -A1 "\"msg\": \"$(txr NTF094 ov=7.99.1 nv=7.99.2)\"" | grep -q '"state": "on", "msg": "'"$(txr NTF095 nv=7.99.2)" && grep "$(txr NTF094 nv=7.99.2)" "$NL" | grep -q '"state": "off".*"key": "ros:7.99.1", "ver": "7.99.1"' && ok "newer version: first off for 7.99.1 (superseded), then on for 7.99.2" || { bad "superseded version"; grep '"ev": "ros"' "$NL" | tail -3 | cut -c1-200; }
mgr ':global cfmJson; :global cfmWrite; :local j [$cfmJson "cfm/meta/notify.dat"]; :set ($j->"roso") "v7.0"; :set ($j->"rosv") "v7.0"; $cfmWrite "cfm/meta/notify.dat" [:serialize to=json $j]; :global cfmNotifyTick; :put ("NT=" . [$cfmNotifyTick])' >/dev/null
nwait "$(txr NTF093 ov=7.0)" && grep "$(txr NTF093 ov='7.0')" "$NL" | grep -q '"state": "off".*"key": "ros:7.0", "ver": "7.0"' && ok "all devices up to date: off with key ros:7.0 in the next tick" || { bad "off for a finished version"; grep '"ev": "ros"' "$NL" | tail -2 | cut -c1-200; }
expect 1 '[:tostr ([:deserialize from=json [/file/get cfm/meta/notify.dat contents]]->"roso")] = ""' "notify.dat: roso empty afterwards"
n1=$(grep -c '"ev": "ros"' "$NL"); mgr ':global cfmNotifyTick; :put ("NT=" . [$cfmNotifyTick])' >/dev/null; sleep 2
[ "$(grep -c '"ev": "ros"' "$NL")" = "$n1" ] && ok "no further ros message afterwards" || bad "further ros message: $(grep '"ev": "ros"' "$NL" | tail -1 | cut -c1-160)"
# device adopted later with an older version (TODO 64): last version seen 7.99.3 without an open message, devices older
# -> "on" in the next tick, without upgrade.mikrotik.com; then back to 7.1 (all up to date)
mgr ':global cfmJson; :global cfmWrite; :local j [$cfmJson "cfm/meta/notify.dat"]; :set ($j->"roso") ""; :set ($j->"rosv") "v7.99.3"; $cfmWrite "cfm/meta/notify.dat" [:serialize to=json $j]; :global cfmNotifyTick; :put ("NT=" . [$cfmNotifyTick])' >/dev/null
nwait 'RouterOS 7.99.3 (stable)' && grep 'RouterOS 7.99.3' "$NL" | grep -q '"state": "on", "msg": "'"$(txr NTF095 nv=7.99.3 ch=stable)"'.*"key": "ros:7.99.3"' && ok "older device after the off: message open again (TODO 64)" || { bad "no repeated ros message"; grep '"ev": "ros"' "$NL" | tail -1 | cut -c1-200; }
expect 1 '[:tostr ([:deserialize from=json [/file/get cfm/meta/notify.dat contents]]->"roso")] = "v7.99.3"' "notify.dat: roso v7.99.3 open again"
mgr ':global cfmJson; :global cfmWrite; :local j [$cfmJson "cfm/meta/notify.dat"]; :set ($j->"roso") ""; :set ($j->"rosv") "v7.1"; $cfmWrite "cfm/meta/notify.dat" [:serialize to=json $j]' >/dev/null
# Receiver gone: nothing counts as reported, the next tick makes up for it
kill $npid 2>/dev/null; wait $npid 2>/dev/null; n0=$(grep -c . "$NL")
setst >/dev/null
expect 1 '[:len [/log/find where message~"^cfm-NTF003 "]] >= 1 and [:len ([:deserialize from=json [/file/get cfm/meta/notify.dat contents]]->"act")] = 0' "receiver off: warning in the log, nothing marked as reported"
sink; setst >/dev/null
nwait "$ON" 8 && ok "receiver back: messages caught up" || bad "not caught up: $(grep -c "$ON" "$NL")"
rest >/dev/null; nwait "$OFF" 8 || bad "ok again after catching up missing"
# The backup watches the primary (ev primary, level error): on cm2 as user cfm, last mirror fetch or clock shifted
# artificially; the real tick of cm2 may interfere, so only check the content
bk() { mgr ':global cfmExec; :local r [$cfmExec ip=192.168.10.3 cmd=("/system script run cfm-mgr; :global cfmMirLast; :set cfmMirLast ([:tonsec [:timestamp]] / 1000000000 + '"$1"'); :global cfmNotifyBackupTick; :put (\"NB=\" . [\$cfmNotifyBackupTick skew='"$2"'])")]; :put ($r->"output")' | grep -o 'NB=[0-9]*'; }
mirror | grep -q MIR=true || bad "mirror on cm2 before the primary monitoring"   # cm2 needs the release with notify
# Stop the real tick of cm2 meanwhile: it sets cfmMirLast anew with a mirror fetch and writes the same state file - if
# it ran between two bk calls, the all-clear did not come (lab 2026-11-04)
r 3 '/system/scheduler/disable [find name="cfm-mgr-tick"]' >/dev/null
for _ in $(seq 1 40); do r 3 ':put [:len [/system/script/job/find where script="cfm-mgr-tick"]]' | tail -1 | grep -qx 0 && break; sleep 3; done
bk -7200 0 >/dev/null
nwait '"ev": "primary", "state": "on"' && grep '"ev": "primary", "state": "on"' "$NL" | grep -q '"host": "cm1".*"msg": "'"$(txr NTF011 mirLast=120)"'.*"level": "error", "device": "cm1"' && ok "backup: primary not reachable via SFTP reported (error)" || { bad "message primary not reachable"; grep '"ev": "primary' "$NL" | tail -2 | cut -c1-220; }
bk 3600 3600 >/dev/null
nwait '"ev": "primary-tick", "state": "on"' && grep '"ev": "primary-tick", "state": "on"' "$NL" | grep -q '"msg": "'"$(txr NTF012 nw='[0-9]*')" && grep -q '"ev": "primary", "state": "off"' "$NL" && ok "backup: tick of the primary stalled (status too old), SFTP ok again" || { bad "message tick stalled"; grep '"ev": "primary' "$NL" | tail -3 | cut -c1-220; }
bk 0 0 >/dev/null
nwait '"ev": "primary-tick", "state": "off"' && expect 3 '[:len ([:deserialize from=json [/file/get cfm/meta/notify-b.dat contents]]->"act")] = 0' "backup: tick ok again, no open states" || bad "backup: all-clear tick missing"
expect 1 '[:len [/file/find where name="cfm/meta/notify-b.dat"]] = 0' "primary: no state file of the backup"
r 3 '/system/scheduler/enable [find name="cfm-mgr-tick"]' >/dev/null
mgr ':global e2eG; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eG' >/dev/null
}

s_14g() {
step "14g. SFTP users on the backup, emergency, renew keys (DS2.5)"
fp() { r "$1" ":put [/user/ssh-keys/get [:pick [find where user=\"$2\"] 0] fingerprint]" | head -1; }
mirror | grep -q MIR=true && ok "mirror on cm2 triggered" || bad "mirror on cm2"
expect 3 '[:len [/user/find where name~"^cfmd-(cm1|sw1)\$" and group="cfm-dev" and comment~" k=" and disabled]] = 2 and [:len [/user/ssh-keys/find where user="cfmd-sw1"]] = 1 and [:len [/user/find where name="cfmd-cm2"]] = 0' "cm2: SFTP users of cm1 and sw1 locked, one key each, none for itself"
[ "$(fp 3 cfmd-sw1)" = "$(fp 1 cfmd-sw1)" ] && ok "cm2: key of sw1 as on the primary" || bad "cm2: key of sw1 differs"
# A backup that has not been promoted rejects SSH of the devices before they log in (DS2.5.1): no "login failure" in the
# log of the backup. List from the mirrored inventory - apply once after the mirroring above
applied cm2 || bad "cm2 apply before the SSH block: $(stat cm2 res)"
expect 3 '[:len [/ip/firewall/filter/find where comment~"^cfm:fwb" and action=reject and src-address-list="cfm-bkssh"]] = 1 and [:len [/ip/firewall/address-list/find where list="cfm-bkssh" and address="192.168.10.21"]] = 1 and [:len [/ip/firewall/address-list/find where list="cfm-bkssh" and (address="192.168.10.2" or address="192.168.10.3")]] = 0' "cm2: SSH block for devices (sw1 in cfm-bkssh, managers not)"
expect 1 '[:len [/ip/firewall/filter/find where src-address-list="cfm-bkssh"]] = 0 and [:len [/ip/firewall/address-list/find where list="cfm-bkssh"]] = 0' "cm1 (primary): no SSH block"
lf0=$(r 3 ':put [:len [/log/find where message~"login failure"]]' | tail -1 | tr -dc 0-9)
r 2 ':onerror e in={ /tool/fetch url="sftp://192.168.10.3/cfm/live/index.dat" user=cfmd-sw1 dst-path=e2e-bk.txt as-value } do={ :put "ERR" }' >/dev/null
sleep 2
lf1=$(r 3 ':put [:len [/log/find where message~"login failure"]]' | tail -1 | tr -dc 0-9)
expect 3 '[/ip/firewall/filter/get [find where src-address-list="cfm-bkssh"] packets] > 0' "cm2: SSH von sw1 per TCP-Reset abgewiesen"
[ -n "$lf0" ] && [ "$lf0" = "$lf1" ] && ok "cm2: no login failure for the attempt of sw1" || bad "cm2: login failure in the log ($lf0 -> $lf1)"
r 2 '/file/remove [find where name="e2e-bk.txt"]' >/dev/null
# Emergency after the promotion: $cfmDevUsersOn (part of $cfmPromoteManager) enables the users; sw1 no longer reaches
# cm1 over SFTP (its own connections to cm1:22 rejected; the push from cm1 and collecting the status go on as
# connections from cm1)
mgr ':global cfmExec; :local r [$cfmExec ip=192.168.10.3 cmd=("/system script run cfm-mgr; :global cfmDevUsersOn; :put [\$cfmDevUsersOn]")]; :put ($r->"output")' >/dev/null
expect 3 '[:len [/user/find where name~"^cfmd-(cm1|sw1|cm2)\$" and !disabled]] = 3' "cm2: \$cfmDevUsersOn unlocks the users and creates its own"
expect 3 '[:len [/ip/firewall/filter/find where src-address-list="cfm-bkssh"]] = 0' "cm2: \$cfmDevUsersOn lifts the SSH block at once"
# First wait until no agent is running on sw1 any more: a run that fetched from cm1 before the test rule would otherwise
# report mgr=.2 as a new status (flaky on Dec 7)
for _ in $(seq 1 40); do r 2 ':put ([:len [/system/script/job/find where script="cfm-agent"]] + [:len [/system/scheduler/find where name~"^cfm-mgr-follow"]])' | tail -1 | grep -qx 0 && break; sleep 3; done
r 2 '/ip/firewall/filter/add chain=output protocol=tcp dst-address=192.168.10.2 dst-port=22 action=reject reject-with=tcp-reset comment=e2e-dr' >/dev/null
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
# wait for a report via cm2: the first change of t can still be a late status of an earlier run via cm1 (mgr=.2, flake 18.12.)
for _ in $(seq 1 40); do [ "$(statw sw1 t)" != "$t0" ] && [ "$(stat sw1 mgr)" = 192.168.10.3 ] && break; sleep 2; done
[ "$(stat sw1 mgr)" = 192.168.10.3 ] && [ "$(stat sw1 res)" = ok ] && ok "sw1 pulls from the backup manager cm2 (res=ok)" || { bad "sw1 from the backup: mgr=$(stat sw1 mgr) res=$(stat sw1 res)"; r 3 '/log/print where message~"login failure"' | tail -3; }
r 2 '/ip/firewall/filter/remove [find where comment=e2e-dr]' >/dev/null
expect 2 '[:len [/ip/firewall/filter/find where comment="e2e-dr"]] = 0' "sw1: test rule removed"
# back to the backup that has not been promoted: remove its own user, the next mirroring locks the others again
r 3 '/user/remove [find where name="cfmd-cm2"]' >/dev/null
mirror >/dev/null
expect 3 '[:len [/user/find where name~"^cfmd-" and !disabled]] = 0 and [:len [/user/find where name="cfmd-cm2"]] = 0' "cm2: mirror locks the device users again"
# Renew the SFTP key of a device
f0=$(fp 1 cfmd-sw1)
out=$(mgr '$cfmRekey host=sw1 sftp=yes')
echo "$out" | grep -q "$(txr ONB020 host="sw1")" && ok "Rekey SFTP sw1" || { bad "Rekey SFTP sw1"; echo "$out" | tail -3; }
f1=$(fp 1 cfmd-sw1)
[ -n "$f1" ] && [ "$f0" != "$f1" ] && expect 1 '[:len [/user/ssh-keys/find where user="cfmd-sw1"]] = 1' "cm1: cfmd-sw1 has exactly the new key" || bad "cfmd-sw1 unchanged"
expect 2 '[:len [/user/ssh-keys/private/find where user=cfm]] = 1 and [:len [/file/find where name~"^cfm-rk"]] = 0' "sw1: one private key, no files left"
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
waitrun sw1 "$t0"
[ "$(stat sw1 t)" != "$t0" ] && [ "$(stat sw1 res)" = ok ] && [ "$(stat sw1 mgr)" = 192.168.10.2 ] && ok "sw1 pulls from the primary with the new key" || bad "sw1 after rekey SFTP: mgr=$(stat sw1 mgr) res=$(stat sw1 res)"
mirror >/dev/null
[ "$(fp 3 cfmd-sw1)" = "$f1" ] && expect 3 '[:len [/user/ssh-keys/find where user="cfmd-sw1"]] = 1' "cm2: new key of sw1 after the mirror" || bad "cm2 does not have the new key of sw1"
# Manager key: a device that is adopted but cannot be reached aborts the rotation
k2a=$(fp 2 cfm); n2a=$(r 2 ':put [:len [/user/ssh-keys/find where user=cfm]]' | head -1)
mgr ':global cfmVaultSet; $cfmVaultSet "mac.SERIAL-PH2" "x"; $cfmRegister name=ph2 serial=SERIAL-PH2 ip=192.168.10.97 role=switch ring=0' >/dev/null
out=$(mgr '$cfmRekey host=cm2 sftp=yes')
echo "$out" | grep -q "$(txr ONB015 host="cm2" miss=" ph2")" && ok "rotation cm2 aborted (ph2 unreachable)" || { bad "abort of the rotation"; echo "$out" | tail -3; }
[ "$(r 2 ':put [:len [/user/ssh-keys/find where user=cfm]]' | head -1)" = "$n2a" ] && ok "sw1: trust keys as before ($n2a)" || bad "sw1: trust keys after the abort: $(r 2 ':put [:len [/user/ssh-keys/find where user=cfm]]' | head -1)"
mirror | grep -q MIR=true && ok "cm2 keeps mirroring after the abort (old key)" || bad "cm2 does not mirror after the abort"
invdel ph2; r 1 '/ppp/secret/remove [find where name="cfm:mac.SERIAL-PH2"]' >/dev/null
# Backup manager cm2: in two phases. If the agent is running on cm2 right now (or cfm-watchdog is there), the rekey
# refuses on purpose (busy) - wait before, with busy try again once after a pause (occasional failure, TODO)
idle3() { for _ in $(seq 1 60); do [ "$(r 3 ':put ([:len [/system/scheduler/find where name="cfm-watchdog"]] + [:len [/system/script/job/find where script="cfm-agent"]])' | tail -1 | tr -dc 0-9)" = 0 ] && return 0; sleep 5; done; return 1; }
# TODO 71: RouterOS logs /file/add|set contents= including the content (system,info, with syslog over the network) - the
# private key (rekey) and the release archive must never show up there. system,info additionally to the RAM log of
# cm1/cm2 until after the release below (without comment - peculiarity of logging/add -, recognizable by the prefix)
for v in 1 3; do r $v '/system/logging/add topics=system,info action=memory prefix=e2e71' >/dev/null; done
c0=$(fp 1 cfmd-cm2)
idle3
out=$(mgr '$cfmRekey host=cm2 sftp=yes')
echo "$out" | grep -q "$(txr 'ONB012|SEC024')" && { echo "  (rekey cm2: not possible right now, new attempt)"; sleep 10; idle3; out=$(mgr '$cfmRekey host=cm2 sftp=yes'); }
echo "$out" | grep -q "$(txr ONB018 host="cm2" tc="3")" && echo "$out" | grep -q "$(txr ONB020 host="cm2")" && ok "Rekey SFTP cm2 (Manager, zweiphasig)" || { bad "Rekey SFTP cm2"; echo "$out" | tail -4; }
c1=$(fp 1 cfmd-cm2)
[ -n "$c1" ] && [ "$c0" != "$c1" ] && ok "cm1: cfmd-cm2 with the new key" || bad "cfmd-cm2 unchanged"
expect 2 '[:len [/user/ssh-keys/find where user=cfm]] = 2 and [:len [/user/ssh-keys/find where user=cfm and fingerprint="'"$c1"'"]] = 1' "sw1: trust keys cm1 + new cm2, old one gone"
expect 3 '[:len [/user/ssh-keys/private/find where user=cfm]] = 1 and [:len [/file/find where name~"^cfm-rk"]] = 0' "cm2: one private key for cfm, no key files"
mirror | grep -q MIR=true && ok "cm2 mirrors with the new key" || bad "cm2 does not mirror after the rotation"
t0=$(stat cm2 t); mgr '$cfmPush host=cm2 force=yes' >/dev/null
# if the run falls into its own mirror sync, it takes a good 3 min (DM3.2)
waitrun cm2 "$t0"
[ "$(stat cm2 t)" != "$t0" ] && [ "$(stat cm2 res)" = ok ] && ok "cm2: agent pulls with the new key" || bad "cm2 after rekey SFTP: $(stat cm2 res)"
# Primary cm1 itself: afterwards every push has to work with the new key (step 15: as netadmin as well)
p0=$(fp 1 cfmd-cm1)
out=$(mgr '$cfmBootstrap; $cfmRekey host=cm1 sftp=yes')
echo "$out" | grep -q "$(txr ONB018 host="cm1" tc="3")" && ok "Rekey SFTP cm1 (Primary)" || { bad "Rekey SFTP cm1"; echo "$out" | tail -4; }
p1=$(fp 1 cfmd-cm1)
[ -n "$p1" ] && [ "$p0" != "$p1" ] && expect 2 '[:len [/user/ssh-keys/find where user=cfm]] = 2 and [:len [/user/ssh-keys/find where user=cfm and fingerprint="'"$p1"'"]] = 1 and [:len [/user/ssh-keys/find where user=cfm and fingerprint="'"$p0"'"]] = 0' "sw1: new key of cm1, old one gone" || bad "cfmd-cm1 unchanged"
expect 1 '[:len [/user/ssh-keys/private/find where user=netadmin]] = 1 and [:len [/user/ssh-keys/private/find where user=cfm]] = 1' "cm1: netadmin and cfm one private key each"
expect 1 '[:typeof [:find [/file/get cfm/cfm-bootstrap.rsc contents] [:pick [/file/get cfm/meta/keys/cm1.pem contents] 27 70]]] = "num"' "cm1: bootstrap file with the new key"
for h in sw1 cm1; do
  t0=$(stat $h t); mgr "\$cfmPush host=$h force=yes" >/dev/null
  waitrun $h "$t0"
  [ "$(stat $h t)" != "$t0" ] && [ "$(stat $h res)" = ok ] && ok "$h: push and apply after the rotation of cm1" || bad "$h after rekey cm1: $(stat $h res)"
done
mirror | grep -q MIR=true && ok "cm2 mirrors after the rotation of cm1" || bad "cm2 does not mirror after the rotation of cm1"
kill $npid 2>/dev/null
# Private key as a file (DS2.6): a user with read access can read an unprotected export (cross-check) but not under
# $cfmKeyGuard - neither in its open session nor with a background job; afterwards it is enabled again
rm -f "$LAB"/ro1*; ssh-keygen -q -t ed25519 -N "" -f "$LAB/ro1"; echo "put $LAB/ro1.pub e2e-ro.pub" | put 1
r 1 '/user/add name=e2e-ro group=cfm-dev password=Lab-Ro-12345; /user/ssh-keys/import user=e2e-ro public-key-file=e2e-ro.pub' >/dev/null
rod() { ssh -n -i "$LAB/ro1" -p $((LABPORT+10)) "${O[@]}" e2e-ro@127.0.0.1 "$1" 2>&1 | tr -d '\r'; }
roloop() { # roloop <mark>: background job and open session read along for 25 s
  rod ':execute script=":for i from=1 to=250 do={ :onerror e in={ :if ([/file/get cfm-hv_ed25519.pem contents] ~ \"PRIVATE\") do={ :log warning \"'"$1"'\"; :error \"x\" } } do={ :if (\$e ~ \"^x\") do={ :error \"cfm-done\" } }; :delay 100ms }"' >/dev/null
  rod ':for i from=1 to=250 do={ :onerror e in={ :if ([/file/get cfm-hv_ed25519.pem contents] ~ "PRIVATE") do={ :put GELESEN } } do={}; :delay 100ms }' > "$LAB/ro1.out" & ropid=$!; sleep 2; }
roloop e2e-ro-a; r 1 '/ip/ssh/export-host-key key-file-prefix=cfm-hv; :delay 2s; /file/remove [find where name~"^cfm-hv"]; :foreach j in=[/system/script/job/find where owner=e2e-ro] do={ /system/script/job/remove $j }' >/dev/null; kill $ropid 2>/dev/null; wait $ropid 2>/dev/null
grep -q GELESEN "$LAB/ro1.out" && expect 1 '[:len [/log/find where message="e2e-ro-a"]] > 0' "cm1: a plain key export can be read by a user with read access (cross-check)" || bad "cross-check of the key export read nothing"
roloop e2e-ro-b; out=$(mgr '$cfmHostKeySave host=cm1'); sleep 1
expect 1 '[:len [/system/script/job/find where owner=e2e-ro]] = 0 and [:len [/user/active/find where name=e2e-ro]] = 0' "cm1: \$cfmHostKeySave ends sessions and jobs of users with read access"
kill $ropid 2>/dev/null; wait $ropid 2>/dev/null
echo "$out" | grep -q "$(txr SEC027 nm=cm1)" && ! grep -q GELESEN "$LAB/ro1.out" && expect 1 '[:len [/log/find where message="e2e-ro-b"]] = 0' "cm1: key saved, nobody read it" || { bad "key export under the guard"; echo "$out" | tail -2; tail -2 "$LAB/ro1.out"; }
expect 1 '[:len [/user/find where disabled and (name="e2e-ro" or name~"^cfmd-")]] = 0 and [:len [/system/scheduler/find where name=cfm-keyguard]] = 0 and [:len [/file/find where name~"^cfm-hv"]] = 0' "cm1: users enabled again, nothing left behind"
r 1 ':global cfmKeyGuard; /system/script/run cfm-mgr; :local g [$cfmKeyGuard]; :local x [[:parse ($g->"on")]]' >/dev/null
expect 1 '[/user/get [find where name=e2e-ro] disabled]' "cm1: export aborted -> users locked for now"
out=$(mgr '$cfmHostKeySave host=cm1'); echo "$out" | grep -q "$(txr SEC028 nm=cm1)" && ok "cm1: no second export meanwhile" || bad "second export: $(echo "$out" | tail -1)"
waitfor 1 '[:len [/user/find where disabled and (name="e2e-ro" or name~"^cfmd-")]] = 0 and [:len [/system/scheduler/find where name=cfm-keyguard]] = 0' 150 && ok "cm1: the scheduler enables them again after 2 min" || bad "cm1: users stay locked"
r 1 '/user/remove [find where name=e2e-ro]' >/dev/null
# Device users follow the inventory (DS2.5.2): sw1 out of the inventory - gone on both managers after two ticks, the key
# stays; line back - user created again, sw1 pulls without a new adoption
rm -f "$LAB"/gone1*; openssl genpkey -algorithm ed25519 -out "$LAB/gone1" 2>/dev/null; chmod 600 "$LAB/gone1"; gp=$(openssl pkey -in "$LAB/gone1" -pubout | awk '{printf "%s\\n", $0}')
mgr ':global cfmDevUser; :global cfmDevGone; :set cfmDevGone; :global cfmDevUserSync; $cfmDevUser name=gone1 serial=GONE1 pem=("'"$gp"'"); $cfmDevUserSync; :put ("G1=" . [:len [/user/find where name="cfmd-gone1"]])' | grep -q 'G1=1' && ok "cm1: unknown device user survives the first comparison (an adoption may be running)" || bad "cm1: cfmd-gone1 gone at once"
timeout 400 ssh -n -i "$LAB/gone1" -p $((LABPORT+10)) "${O[@]}" cfmd-gone1@127.0.0.1 ':delay 390s' >/dev/null 2>&1 & gpid=$!
waitfor 1 '[:len [/user/active/find where name="cfmd-gone1"]] > 0' 20 && s0=1 || s0=0
waitfor 1 '[:len [/user/find where name="cfmd-gone1"]] = 0' 200; sleep 2
[ $s0 = 1 ] && expect 1 '[:len [/user/active/find where name="cfmd-gone1"]] = 0 and [:len [/system/script/job/find where owner="cfmd-gone1"]] = 0' "cm1: its open session ends as well" || bad "cm1: no session of cfmd-gone1 to test"
kill $gpid 2>/dev/null
waitfor 1 '[:len [/user/find where name="cfmd-gone1"]] = 0' 5 && ok "cm1: tick deletes the user of a device outside the inventory" || bad "cm1: cfmd-gone1 still there"
r 1 '/file/remove [find where name="e2e-inv.txt"]; /file/add name=e2e-inv.txt contents=[/file/get "cfm/meta/inventory.rsc" contents]' >/dev/null
invdel sw1; mirror >/dev/null
waitfor 1 '[:len [/user/find where name="cfmd-sw1"]] = 0' 200 && expect 1 '[:len [/user/ssh-keys/find where user="cfmd-sw1"]] = 0 and [:len [/file/find where name="cfm/meta/keys/sw1.pem"]] = 1 and [:len [/user/find where name="cfmd-cm1"]] = 1 and [:len [/user/find where name="cfmd-cm2"]] = 1' "cm1: sw1 removed from the inventory -> user gone, key file and the other users stay" || bad "cm1: cfmd-sw1 still there"
waitfor 3 '[:len [/user/find where name="cfmd-sw1"]] = 0' 400 && expect 3 '[:len [/user/find where name="cfmd-cm1"]] = 1' "cm2: user of sw1 gone as well" || bad "cm2: cfmd-sw1 still there"
r 1 '/file/set [find where name="cfm/meta/inventory.rsc"] contents=[/file/get "e2e-inv.txt" contents]; /file/remove e2e-inv.txt' >/dev/null
waitfor 1 '[:len [/user/ssh-keys/find where user="cfmd-sw1"]] = 1' 200 && ok "cm1: sw1 back in the inventory -> user created again" || bad "cm1: cfmd-sw1 not created"
applied sw1 && ok "sw1 pulls again without a new adoption" || bad "sw1 after its return: $(stat sw1 res)"
mirror >/dev/null; expect 3 '[:len [/user/find where name="cfmd-sw1" and disabled]] = 1' "cm2: user of sw1 back, locked"
}

s_14h() {
step "14h. Manifest rules per version (DG2.5)"
# A rule that only the new version knows: ring 0 gets it with the release, ring 2 only with the promotion - even if
# $cfmPromote runs in a new session with the installed (older) code
mfhas() { # mfhas <host> <text>: true/false whether the manifest of the host contains the text
  mgr ':local r "kein Manifest"; :foreach f in=[/file/find where name~"^cfm/live/m/.*\\.mf\$"] do={ :local c [/file/get $f contents]; :local j [:deserialize from=json [:pick $c 0 [:find $c "\n# mac="]]]; :if (($j->"name") = "'"$1"'") do={ :set r ([:typeof [:find $c "'"$2"'"]] = "num") } }; :put ("MF=" . $r)' | sed -n 's/^MF=//p' | head -1; }
built "$ROOT/cfm/work/lib/mgr-mf.rsc" | sed 's|^  :return \$want$|  :set ($want->[:len $want]) ({"e2e-mark.txt";0;0})\n  :return $want|' > "$LAB/mgr-mf-e2e.rsc"
echo "DG2.5" > "$LAB/e2e-mark.txt"
printf 'put %s cfm/work/lib/mgr-mf.rsc\nput %s cfm/work/e2e-mark.txt\n' "$LAB/mgr-mf-e2e.rsc" "$LAB/e2e-mark.txt" | put 1
rv=$(mgr '$cfmRelease msg=" e2e DG2.5"' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
[ -n "$rv" ] && ok "release v$rv with a rule only in this version" || bad "release with new rule"
for v in 1 3; do
  h=cm1; [ $v = 3 ] && h=cm2
  expect $v '[:len [/log/find where message~"PRIVATE KEY"]] = 0 and [:len [/log/find where message~"reconciler library"]] = 0 and [:len [/log/find where message~"^e2e71"]] > 0' "$h: neither private key (rekey) nor archive content (release) in the log, system,info recorded (TODO 71)"
  r $v '/system/logging/remove [find where prefix="e2e71"]' >/dev/null
done
a=$(mfhas sw1 e2e-mark); [ "$a" = true ] && ok "sw1 (ring 0): manifest by the rules of v$rv" || bad "sw1 (ring 0): rule of the new version missing ($a)"
a=$(mfhas cm1 e2e-mark); [ "$a" = false ] && ok "cm1 (ring 2): manifest by the rules of its version" || bad "cm1 (ring 2): rule before the promotion ($a)"
expect 1 '[:typeof [:find [/system/script/get cfm-mgr-mf source] "e2e-mark"]] = "nil"' "cm1: installed rules still without the new one"
mgr '$cfmPromote ring=1' >/dev/null; mgr '$cfmPromote ring=2' >/dev/null
a=$(mfhas cm1 e2e-mark); [ "$a" = true ] && ok "cm1 after \$cfmPromote from a new session: rule from v$rv (not from the installed code)" || bad "cm1 after \$cfmPromote: rule missing ($a)"
a=$(mfhas sw1 e2e-mark); [ "$a" = true ] && ok "sw1: rule stays on the rebuild by \$cfmPromote" || bad "sw1 after \$cfmPromote: rule missing ($a)"
agentwait 2 "$rv" sw1 && expect 2 '[:len [/file/find where name="cfm/dl/e2e-mark.txt"]] = 1' "sw1: file of the new rule loaded" || bad "sw1 Apply v$rv: $(stat sw1 res)"
agentwait 1 "$rv" cm1 240 && expect 1 '[:typeof [:find [/system/script/get cfm-mgr-mf source] "e2e-mark"]] = "num"' "cm1: rules of v$rv installed after the apply" || bad "cm1 Apply v$rv: $(stat cm1 res)"
built "$ROOT/cfm/work/lib/mgr-mf.rsc" > "$LAB/mgr-mf.rsc"; echo "put $LAB/mgr-mf.rsc cfm/work/lib/mgr-mf.rsc" | put 1
rv=$(mgr '/file/remove cfm/work/e2e-mark.txt; $cfmRelease all=yes msg=" e2e DG2.5 zurück"' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && expect 2 '[:len [/file/find where name="cfm/dl/e2e-mark.txt"]] = 0' "sw1: file removed after the rule was taken back (DG4.4)" || bad "sw1 Apply v$rv: $(stat sw1 res)"
agentwait 1 "$rv" cm1 240 && [ "$(stat cm1 res)" = ok ] && ok "cm1 back on the rules from the seed (v$rv)" || bad "cm1 Apply v$rv: $(stat cm1 res)"
}

s_14i() {
step "14i. Apply on the manager in parallel with manager commands (lock cfmApplyBusy)"
# Without the lock $cfmLoadData (almost every manager command, the tick) imported global.rsc anew in the middle of the
# apply of cm1: cm1 lost the values of its host file (adminUser keep, mgmtExtra), lab 2026-10-11
for round in 1 2; do
  mgr ':global cfmAU; :set cfmAU "x"; $cfmPush host=cm1 force=yes' >/dev/null
  for i in $(seq 1 12); do mgr ':global cfmLoadData; $cfmLoadData' >/dev/null; done
  a=""; for _ in $(seq 1 30); do a=$(mgr ':global cfmAU; :put ("AU=" . $cfmAU)' | grep -o 'AU=.*'); [ "$a" != "AU=x" ] && break; sleep 3; done
  [ "$a" = "AU=keep" ] && ok "cm1: hostfile applies during the whole apply despite parallel manager commands (round $round)" || { bad "cm1: apply with parallel \$cfmLoadData: '$a'"; break; }
done
}

s_14j() {
step "14j. Manager command already running, then the apply starts on the manager (lock cfmMgrData)"
# Other direction than 14i: $cfmCheck and $cfmShow import the host files of all devices into cfmHost, which a running
# apply reads. Without the lock cm1 would get e.g. the ports of sw1 (ether3 to cm2 would leave the bridge) or stp="none"
# of cm2
brz() { r 1 ':local b [/interface/bridge/find where name=bridge]; :put ("P=" . [:len [/interface/bridge/port/find where !dynamic]] . " M=" . [/interface/bridge/get $b protocol-mode] . " I=" . [/interface/bridge/get $b igmp-snooping])' | grep -o 'P=.*'; }
b0=$(brz)
r 1 ':global cfmT14j; :set cfmT14j "busy"; :execute script="/system script run cfm-mgr; :global cfmCheck; :global cfmShow; :global cfmT14j; :for i from=1 to=6 do={ :local x [\$cfmCheck]; \$cfmShow host=sw1; \$cfmShow host=cm2 }; :set cfmT14j \"fertig\""' >/dev/null
sleep 4
mgr ':global cfmAU; :set cfmAU "x"; $cfmPush host=cm1 force=yes' >/dev/null
a=""; for _ in $(seq 1 60); do a=$(mgr ':global cfmAU; :put ("AU=" . $cfmAU)' | grep -o 'AU=.*'); [ "$a" != "AU=x" ] && break; sleep 3; done
for _ in $(seq 1 60); do [ "$(r 1 ':put [:len [/system/script/job/find where script="cfm-agent"]]' | tail -1)" = 0 ] && break; sleep 2; done
for _ in $(seq 1 90); do r 1 ':global cfmT14j; :put $cfmT14j' | grep -q fertig && break; sleep 2; done
b1=$(brz)
[ -n "$b0" ] && [ "$b0" = "$b1" ] && [ "$a" = "AU=keep" ] && [ "$(stat cm1 res)" = ok ] \
  && ok "cm1: apply during \$cfmCheck/\$cfmShow with its own hostfile ($b1)" \
  || { bad "cm1: apply during \$cfmCheck/\$cfmShow: before '$b0', after '$b1', $a, res $(stat cm1 res)"; diag step14j; }
w=$(r 1 ':foreach i in=[/log/find where message~"^cfm-APL009 "] do={ :put [/log/get $i message] }' | tail -1)
[ -n "$w" ] && echo "    ($w)" || echo "    (apply fell into a gap between two commands, no waiting there)"
# Tick against a command by hand: $cfmLinkExpect (tick) reads all host files and loads the latest version, while a check
# works with work/ (DM2.4). Without the lock cfmHost and cfmG held something else in the middle of the check
r 1 ':execute script="/system script run cfm-mgr; :global cfmLinkExpect; :global cfmT14j; :set cfmT14j 0; :for i from=1 to=8 do={ :local x [\$cfmLinkExpect]; :set cfmT14j \$i }"' >/dev/null
out=$(mgr ':global cfmT14j; :global cfmHost; :global cfmG; :global cfmMgrData; :global cfmLoadData; :local bad 0; :for i from=1 to=4 do={ $cfmLoadData ver=0 hold="yes"; :set cfmHost ({"t14j"=$i}); :set ($cfmG->"t14j") $i; :delay 3s; :if (($cfmHost->"t14j") != $i or ($cfmG->"t14j") != $i) do={ :set bad ($bad + 1) }; $cfmLoadData ver=0 own="yes"; :delay 500ms }; :put ("T14J bad=" . $bad . " n=" . $cfmT14j . " free=" . $cfmMgrData)')
echo "$out" | grep -q '^T14J bad=0 n=[1-9].* free=[0-9]' && ok "manager command keeps its data while the tick reads the host files (DM2.4)" || { bad "data changed under a manager command"; echo "$out" | tail -3; }
# Inventory: several readers at once (tick, command by hand) do not disturb each other, an outdated state overwrites
# none (DM2.6)
out=$(mgr ':global cfmInvLoad; :global cfmInvSave; :global t14i 0; :global t14n 0; :local alt [$cfmInvLoad]; :for j from=1 to=3 do={ :execute script=":global cfmInvLoad; :global t14i; :global t14n; :for i from=1 to=150 do={ :if ([:len [\$cfmInvLoad]] < 3) do={ :set t14i (\$t14i + 1) } }; :set t14n (\$t14n + 1)" }; :local w 0; :while ($t14n < 3 and $w < 60) do={ :delay 1s; :set w ($w + 1) }; :set ($alt->"sw1"); :local r "saved"; :onerror e in={ $cfmInvSave $alt } do={ :set r "refused" }; :put ("T14I n=" . $t14n . " bad=" . $t14i . " " . $r . " " . [:len [$cfmInvLoad]])')
echo "$out" | grep -q '^T14I n=3 bad=0 refused [3-9]' && ok "inventory: three readers at once, an outdated copy is refused (DM2.6)" || { bad "inventory with several readers"; echo "$out" | tail -3; }
}

s_14k() {
step "14k. SNMPv3 and syslog format for LibreNMS (TODO 54)"
out=$(mgr ':global e2eG14k [/file/get [/file/find name="cfm/work/global.rsc"] contents]; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG14k . ":set (\$cfmG->\"snmp\") {\"from\"={\"127.0.0.1\";\"10.0.2.2\"};\"auth\"=\"MD5\"}\n"); $cfmSecret key=snmp.auth value="kurz"; :global cfmCheck; :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; :foreach e in=($ck->"warn") do={ :put ("W " . $e) }')
echo "$out" | grep -q "ERR cfm-CHK200.*MD5" && echo "$out" | grep -q "ERR cfm-CHK202.*snmp.auth" && echo "$out" | grep -q "W cfm-CHK201 .*snmp.priv" && ok "check: snmp auth, password length, missing password" || { bad "check snmp"; echo "$out" | grep -i snmp; }
# from with 127.0.0.1: the query with /tool/snmp-get runs on the device itself
mgr ':global e2eG14k; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG14k . ":set (\$cfmG->\"snmp\") {\"from\"={\"127.0.0.1\";\"10.0.2.2\"};\"auth\"=\"SHA512\";\"contact\"=\"lab@example.org\";\"location\"=\"Labor\"}\n"); $cfmSecret key=snmp.auth value="snmp-auth-lab1"; $cfmSecret key=snmp.priv value="snmp-priv-lab1"' >/dev/null
mgr ':local f [/file/find name="cfm/work/hosts/sw1.rsc"]; /file/set $f contents=([/file/get $f contents] . ":set (\$cfmHost->\"location\") \"Rack 1\"\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" SNMP" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && agentwait 1 "$rv" cm1 && ok "sw1 and cm1 applied v$rv (SNMP)" || bad "Apply v$rv (SNMP): sw1 $(stat sw1 res), cm1 $(stat cm1 res)"
expect 2 '[/snmp/get enabled] and [/snmp/get location] = "Rack 1" and [/snmp/get contact] = "lab@example.org" and [/snmp/community/get [find default] disabled]' "sw1: SNMP on, location from the hostfile, public switched off"
expect 1 '[/snmp/get location] = "Labor"' "cm1: location from global.rsc"
expect 1 '[:len [/file/find where name="cfm/dl/lib/base.snmp.rsc"]] = 1 and [:len [/file/find where name~"^cfm/dl/lib/router[.]"]] = 0' "cm1 (manager, no router): no feature modules of the role router (DG4.6)"
# upload-seed.sh only uploads the modules needed: if one is missing whose feature the data use, $cfmCheck stops the
# release
out=$(mgr '/file/remove [find name="cfm/work/lib/base.snmp.rsc"]; :delay 200ms; :global cfmCheck; :foreach e in=([$cfmCheck]->"err") do={ :put ("ERR " . $e) }')
echo "$out" | grep -q "ERR cfm-CHK216.*base.snmp.*global.rsc snmp" && ok "\$cfmCheck: missing feature module base.snmp reported (DG4.6)" || { bad "\$cfmCheck without message on base.snmp"; echo "$out" | grep ERR | head -3; }
built "$ROOT/cfm/work/lib/base.snmp.rsc" > "$LAB/base.snmp.rsc"; echo "put $LAB/base.snmp.rsc cfm/work/lib/base.snmp.rsc" | put 1
expect 2 '[/system/logging/action/get [find name="cfmremote"] remote-log-format] = "syslog"' "sw1: syslog in RFC format (syslogFormat)"
# RouterOS only knows SHA256/384/512 from 7.25 on (quirk): before that base.snmp leaves out the community and warns
# (cfm-XSN002, TODO 115)
rv2=$(r 2 ':put [/system/resource/get version]' | tail -1 | cut -d' ' -f1 | tr -d '\r')
if [ "$(printf '%s\n' 7.25 "$rv2" | sort -V | head -1)" = 7.25 ]; then
expect 2 '[:len [/snmp/community/find where name="librenms" and comment~"^cfm:snmp:librenms" and security="private" and authentication-protocol="SHA512" and encryption-protocol="AES" and read-access and !write-access]] = 1 and [:tostr [/snmp/community/get [find name="librenms"] addresses]] = "127.0.0.1/32;10.0.2.2/32"' "sw1: community librenms (authPriv SHA512/AES, read-only, only from)"
mgr ':put ("SP=" . [$cfmSecretPush host=sw1])' | grep -q "SP=1" && ok "secret push with the SNMP passwords" || bad "secret push SNMP"
q='/tool/snmp-get address=127.0.0.1 oid=1.3.6.1.2.1.1.6.0 version=3 community=librenms security=private authentication-protocol=SHA512 encryption-protocol=AES encryption-password=snmp-priv-lab1 authentication-password='
r 2 "${q}snmp-auth-lab1" | grep -q "Rack 1" && ! r 2 "${q}falsch-12345" | grep -q "Rack 1" && ok "sw1: SNMPv3 query with the passwords from the vault, wrong password refused" || bad "sw1: SNMPv3 query"
else
expect 2 '[:len [/snmp/community/find where name="librenms"]] = 0 and [:len [/log/find where message~"cfm-XSN002"]] > 0' "sw1 ($rv2 < 7.25): no community with SHA512, warning cfm-XSN002"
fi
r 2 '/tool/snmp-get address=127.0.0.1 oid=1.3.6.1.2.1.1.6.0 version=2c community=public' | grep -q "Rack 1" && bad "sw1: public (v2c) still answers" || ok "sw1: public (v2c) does not answer"
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
waitrun sw1 "$t0"
stat sw1 stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "SNMP idempotent" || bad "SNMP idempotent: $(stat sw1 stats)"
}

s_14l() {
step "14l. DNS of the routers from dns.rsc (DN3.1): upstream, adlist, exception, forwarding, query log; self-service (DN3.2)"
# Ad list from the host (QEMU: 10.0.2.2 = host), upstream is the DNS of the QEMU environment (10.0.2.3). Real names, no
# example.*: some resolvers behind the host block those (NXDOMAIN)
mkdir -p "$LAB/adlist"; printf '0.0.0.0 www.mikrotik.com\n0.0.0.0 www.wikipedia.org\n0.0.0.0 ads.debian.org\n0.0.0.0 www.heise.de\n' > "$LAB/adlist/lab-hosts.txt"
python3 -m http.server $((LABPORT + 91)) --bind 127.0.0.1 --directory "$LAB/adlist" > "$LAB/adlist.log" 2>&1 & apid=$!
out=$(mgr ':global e2eD14l [/file/get [/file/find name="cfm/work/dns.rsc"] contents]; :global cfmCheck; /file/set [/file/find name="cfm/work/dns.rsc"] contents=($e2eD14l . ":set cfmDns {\"servers\"={\"10.0.2.3\";\"x\"};\"cache\"=\"64X\";\"adlists\"={\"ftp://a\"};\"allow\"={\"kein name\"};\"forward\"={\"lab.example\"=\"y\"};\"log\"={\"memory\"=\"viel\";\"syslog\"=\"ja\"};\"servrs\"=1}\n"); :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; :foreach e in=($ck->"warn") do={ :put ("W " . $e) }')
n=0; for m in "ERR cfm-CHK100 .*servers: x " "ERR cfm-CHK101 .*cache 64X" "ERR cfm-CHK104 .*adlists: ftp://a" "ERR cfm-CHK105 .*allow: kein name" "ERR cfm-CHK107 .*forward lab.example: y" "ERR cfm-CHK108 .*log memory viel" "ERR cfm-CHK109 .*log syslog ja" "W cfm-CHK099 .*servrs"; do echo "$out" | grep -q "$m" && n=$((n+1)); done
[ $n = 8 ] && ok "check dns.rsc: addresses, size, URL, domain names, log switch, typos" || { bad "check dns.rsc ($n/8)"; echo "$out" | grep -i dns; }
mgr ':global e2eD14l; /file/set [/file/find name="cfm/work/dns.rsc"] contents=($e2eD14l . ":set cfmDns {\"servers\"={\"10.0.2.3\"};\"cache\"=\"16M\";\"adlists\"={\"http://10.0.2.2:'$((LABPORT + 91))'/lab-hosts.txt\"};\"allow\"={\"wikipedia.org\"};\"forward\"={\"debian.org\"=\"10.0.2.3\";\"tot.example\"={\"192.0.2.1\";\"192.0.2.2\"}};\"log\"={\"memory\"=500;\"syslog\"=\"yes\"}}\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" DNS" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && ok "sw1 applied v$rv (dns.rsc)" || bad "Apply v$rv (dns.rsc): sw1 $(stat sw1 res)"
expect 2 '[:len [/file/find where name="cfm/dl/lib/router.dns.rsc"]] = 1 and [:len [/file/find where name="cfm/dl/lib/router.dnsreq.rsc"]] = 1' "sw1 (router): feature modules router.dns and router.dnsreq in the manifest (DG4.6)"
mgr '$cfmShow host=sw1' | grep -q "$(txr SHW019 servers=10.0.2.3 adlists=1 allow=1), debian.org -> 10.0.2.3" && ok "\$cfmShow names the DNS settings" || bad "\$cfmShow without DNS line"
expect 2 '[:tostr [/ip/dns/get servers]] = "10.0.2.3" and [/ip/dns/get cache-size] = 16384' "sw1: upstream and cache from dns.rsc"
expect 2 '[:len [/ip/dns/adlist/find where comment~"^cfm:dnsal:" and url~"lab-hosts.txt"]] = 1 and [:len [/ip/dns/forwarders/find where name="cfm-upstream" and comment~"^cfm:dnsfw:"]] = 1' "sw1: adlist and forwarder cfm-upstream"
expect 2 '[/ip/dns/static/get [find where comment~"^cfm:dnsallow:wikipedia.org"] forward-to] = "cfm-upstream" and [/ip/dns/static/get [find where comment~"^cfm:dnsfwd:tot.example"] forward-to] = "192.0.2.1,192.0.2.2" and [/ip/dns/static/get [find where comment~"^cfm:dnsfwd:debian.org"] match-subdomain]' "sw1: exception and forwardings as FWD with match-subdomain"
expect 2 '[:len [/system/logging/find where action="cfmdns"]] = 1 and [/system/logging/action/get [find name="cfmdns"] memory-lines] = 500 and [:len [/system/logging/find where action="cfmremote" and topics~"dns"]] = 1' "sw1: query log in RAM (500 lines) and to the syslog server"
for _ in $(seq 1 20); do r 2 ':put ("N=" . [/ip/dns/adlist/get [find where comment~"^cfm:dnsal:"] name-count])' | grep -q "N=4" && break; sleep 3; done
q() { r 1 ':onerror e in={ :put ("R=" . [:resolve domain-name="'"$1"'" server=192.168.10.21]) } do={ :put "R=err" }' | grep -o 'R=.*' | cut -d= -f2; }
a1=$(q www.mikrotik.com); a2=$(q www.wikipedia.org); a3=$(q www.debian.org); a4=$(q a.tot.example)
[ "$a1" = "0.0.0.0" ] && ok "adlist blocks www.mikrotik.com (0.0.0.0)" || bad "adlist: www.mikrotik.com -> $a1"
[ -n "$a2" ] && [ "$a2" != "0.0.0.0" ] && [ "$a2" != err ] && ok "exception wikipedia.org lifts the block for www.wikipedia.org ($a2)" || bad "exception: www.wikipedia.org -> $a2"
[ "$a3" != "0.0.0.0" ] && [ "$a3" != err ] && [ "$a4" = err ] && ok "forwarding: debian.org via 10.0.2.3, tot.example fails at dead servers" || bad "forwarding: www.debian.org -> $a3, a.tot.example -> $a4"
r 2 ':foreach i in=[/log/find where buffer=cfmdns] do={ :put [/log/get $i message] }' | grep -q "query from 192.168.10.2: .* www.mikrotik.com" && ok "query log names the client (cm1) and the name" || bad "query log without client line"
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
waitrun sw1 "$t0"
stat sw1 stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "DNS idempotent" || bad "DNS idempotent: $(stat sw1 stats)"
# --- DNS self-service (DN3.2): as user dns from cm1 (192.168.10.2, zone mgmt) over REST to sw1 ---
NP=$((LABPORT + 92)); NL="$LAB/notify-dns.log"; : > "$NL"; sink
mgr ':global e2eG14m [/file/get [/file/find name="cfm/work/global.rsc"] contents]; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG14m . ":set (\$cfmG->\"notify\"->\"url\") \"http://10.0.2.2:'"$NP"'/hook\"\n:set (\$cfmG->\"notify\"->\"site\") \"Labor\"\n")' >/dev/null
out=$(mgr ':global e2eD14m [/file/get [/file/find name="cfm/work/dns.rsc"] contents]; :global cfmCheck; /file/set [/file/find name="cfm/work/dns.rsc"] contents=($e2eD14m . ":set (\$cfmDns->\"self\") {\"zones\"={\"nope\"};\"deny\"={\"Kein Name\"};\"hours\"=0;\"user\"=\"netadmin\";\"x\"=1}\n"); :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; :foreach e in=($ck->"warn") do={ :put ("W " . $e) }; /file/set [/file/find name="cfm/work/dns.rsc"] contents=($e2eD14m . ":set (\$cfmDns->\"self\") {\"zones\"={\"mgmt\";\"lan\"};\"deny\"={\"mikrotik.com\"};\"hours\"=1}\n"); :set ck [$cfmCheck]; :foreach e in=($ck->"warn") do={ :put ("W " . $e) }')
n=0; for m in "ERR cfm-CHK113 .*nope" "ERR cfm-CHK114 .*Kein Name" "ERR cfm-CHK115 .*hours 0" "ERR cfm-CHK116 .*user netadmin" "W cfm-CHK111 .*self: .* x " "W cfm-CHK117 "; do echo "$out" | grep -q "$m" && n=$((n+1)); done
[ $n = 6 ] && ok "check self: zones, deny, hours, user, typos, password missing" || { bad "check self ($n/6)"; echo "$out" | grep -i self; }
mgr '$cfmSecret key=user.dns value="Dns-Lab-2026"' >/dev/null
rv=$(mgr '$cfmRelease msg=" DNS-Selbstbedienung" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && ok "sw1 applied v$rv (self)" || bad "Apply v$rv (self): sw1 $(stat sw1 res)"
mgr ':put ("SP=" . [$cfmSecretPush host=sw1])' >/dev/null
# Secret push and apply may overtake each other (red once in the lab): look for up to 20 s
ok14=no; for _ in 1 2 3 4 5; do r 2 ':put ([:tostr [/user/group/get [find name=cfm-dns] policy]] ~ "^read;api;rest-api" and ![/user/get [find name=dns] disabled] and [/system/script/get [find name=cfm-dnsreq] dont-require-permissions] and [/system/scheduler/get [find name=cfm-dnsreq] interval] = 1m)' | grep -q true && { ok14=yes; break; }; sleep 4; done
[ $ok14 = yes ] && ok "sw1: group cfm-dns, user dns (secret push), script and scheduler" || bad "sw1: group cfm-dns, user dns (secret push), script and scheduler"
expect 2 '![/ip/service/get [find name=www] disabled] and [:tostr [/ip/service/get [find name=www] available-from]] ~ "192.168.20.0/24" and [:len [/ip/firewall/filter/find where comment~"^cfm:fw" and in-interface-list="Z-lan" and dst-port="80"]] = 1' "sw1: WebFig/REST for self.zones (www, firewall Z-lan)"
mgr '$cfmShow host=sw1' | grep -q "$(txr SHW022 zones="mgmt;lan" su="dns" sh="1" deny="1")" && ok "\$cfmShow names the self-service" || bad "\$cfmShow without self-service"
rq() { r 1 ':onerror e in={ :put ("B=" . ([/tool/fetch url="http://192.168.10.21/rest'"$1"'" user=dns password="Dns-Lab-2026" output=user as-value]->"data")) } do={ :put ("B=FEHLER " . $e) }' | sed -n 's/^B=//p'; }
rp() { r 1 ':onerror e in={ :put ("B=" . ([/tool/fetch url="http://192.168.10.21/rest'"$1"'" http-method=post http-header-field="Content-Type: application/json" http-data="'"$2"'" user=dns password="Dns-Lab-2026" output=user as-value]->"data")) } do={ :put ("B=FEHLER " . $e) }' | sed -n 's/^B=//p'; }
dreq() { rp /execute '{\"script\":\":log info \\\"cfm-dnsreq: '"$1"' 192.168.10.2\\\"; /system/script/run cfm-dnsreq\",\"as-string\":\"yes\"}'; }
q www.heise.de >/dev/null
rq '/log?buffer=cfmdns&.proplist=message' | grep -q 'query from 192.168.10.2: #[0-9]* www.heise.de' && rq '/user/active' | grep -q '"address":"192.168.10.2","group":"cfm-dns","name":"dns".*"via":"rest-api"' && ok "user dns reads the query log and its own address (REST)" || bad "User dns: Log/user/active per REST"
a=$(rp /ip/dns/static/add '{\"name\":\"x.example\",\"type\":\"FWD\",\"forward-to\":\"cfm-upstream\"}'); b=$(rp /password '{\"old-password\":\"Dns-Lab-2026\",\"new-password\":\"x1234567\",\"confirm-new-password\":\"x1234567\"}')
case "$a$b" in FEHLER*FEHLER*) ok "user dns may not write and not change its password";; *) bad "user dns writes: '$a' / '$b'";; esac
a1=$(q www.heise.de); dreq heise.de >/dev/null; a2=$(q www.heise.de)
[ "$a1" = "0.0.0.0" ] && [ -n "$a2" ] && [ "$a2" != "0.0.0.0" ] && [ "$a2" != err ] && ok "request heise.de unlocks www.heise.de at once ($a1 -> $a2)" || bad "unlock heise.de: $a1 -> $a2"
expect 2 '[/ip/dns/static/get [find where name="heise.de"] comment] ~ "^dnsui:tmp:[0-9]+ 192.168.10.2\$" and [/ip/dns/static/get [find where name="heise.de"] forward-to] = "cfm-upstream" and [/ip/dns/static/get [find where name="heise.de"] match-subdomain]' "FWD heise.de with dnsui:tmp:<expiry> <IP>"
dreq www.mikrotik.com >/dev/null; dreq 'Kein_Name!' >/dev/null; dreq heise.de >/dev/null
expect 2 '[:len [/ip/dns/static/find where name="www.mikrotik.com"]] = 0 and [:len [/log/find where message~"^cfm-DNS010:denied:www.mikrotik.com:"]] = 1 and [:len [/log/find where message~"^cfm-DNS010:invalid:"]] = 1 and [:len [/log/find where message~"^cfm-DNS010:[a-z]+:heise.de:"]] = 2' "deny and invalid name refused, every request handled exactly once"
r 2 '/system/script/run cfm-dnsreq' >/dev/null
expect 2 '[:len [/log/find where message~"^cfm-DNS010:"]] = 4' "second run (scheduler) handles nothing twice"
nwait '"result": "allowed"' && grep '"result": "allowed"' "$NL" | grep -q '"site": "Labor", "host": "sw1", "ev": "dnsreq".*"domain": "heise.de", "client": "192.168.10.2"' && nwait '"result": "denied"' && nwait '"result": "extended"' && ! grep -q '"result": "invalid"' "$NL" && ok "messages to notify.url: allowed, extended, denied (JSON as DU4.1)" || { bad "messages dnsreq"; tail -3 "$NL" | cut -c1-200; }
r 2 '/ip/dns/static/set [find where name="heise.de"] comment="dnsui:tmp:1 192.168.10.2"; /system/script/run cfm-dnsreq' >/dev/null
expect 2 '[:len [/ip/dns/static/find where name="heise.de"]] = 0' "expired unlock removed"
dreq heise.de >/dev/null; r 2 '/ip/dns/static/set [find where name="heise.de"] comment="dnsui:perm 192.168.10.2 2026-10-31"' >/dev/null
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
waitrun sw1 "$t0"
expect 2 '[:len [/ip/dns/static/find where name="heise.de" and comment~"^dnsui:perm"]] = 1 and [:len [/log/find where message~"dnsui:perm.* heise.de"]] > 0' "dnsui:perm stays on apply, warning to move it to allow"
stat sw1 stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "self-service idempotent" || bad "self-service idempotent: $(stat sw1 stats)"
# remove self: user, group, script, scheduler, temporary entries and www go, dnsui:perm and the forwarder stay
r 2 '/ip/dns/static/add name=tmp.example type=FWD forward-to=cfm-upstream comment="dnsui:tmp:9999999999 x"' >/dev/null
mgr ':global e2eG14m; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eG14m; :global e2eD14m; /file/set [/file/find name="cfm/work/dns.rsc"] contents=$e2eD14m' >/dev/null
rv=$(mgr '$cfmRelease msg=" ohne Selbstbedienung" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 || bad "sw1 apply v$rv (without self): $(stat sw1 res)"
expect 2 '[:len [/user/find where name=dns]] = 0 and [:len [/user/group/find where name=cfm-dns]] = 0 and [:len [/system/script/find where name=cfm-dnsreq]] = 0 and [:len [/system/scheduler/find where name=cfm-dnsreq]] = 0 and [:len [/ip/dns/static/find where comment~"^dnsui:tmp:"]] = 0 and [:len [/ip/dns/static/find where comment~"^dnsui:perm"]] = 1 and [:len [/ip/dns/forwarders/find where name=cfm-upstream]] = 1 and [/ip/service/get [find name=www] disabled]' "sw1: without self the user, group, script, scheduler, temporary entries and www are gone, dnsui:perm and forwarder stay"
r 2 '/ip/dns/static/remove [find where comment~"^dnsui:"]' >/dev/null
kill $npid 2>/dev/null
mgr ':global e2eD14l; /file/set [/file/find name="cfm/work/dns.rsc"] contents=$e2eD14l' >/dev/null
rv=$(mgr '$cfmRelease msg=" ohne DNS" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 || bad "sw1 apply v$rv (without dns.rsc): $(stat sw1 res)"
expect 2 '[:len [/ip/dns/adlist/find where comment~"^cfm:"]] = 0 and [:len [/ip/dns/forwarders/find where comment~"^cfm:"]] = 0 and [:len [/ip/dns/static/find where comment~"^cfm:dns(allow|fwd):"]] = 0 and [:len [/system/logging/action/find where name="cfmdns"]] = 0 and [:len [/system/logging/find where topics~"dns"]] = 0 and [:len [/system/logging/find where invalid]] = 0' "sw1: empty dns.rsc cleans up adlist, forwarder, FWD entries and log rules"
kill $apid 2>/dev/null

# syslog empty: action and entries disappear, no invalid entries stay (RouterOS leaves them otherwise)
mgr ':local f [/file/find name="cfm/work/global.rsc"]; /file/set $f contents=([/file/get $f contents] . ":set (\$cfmG->\"syslog\") \"\"\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" ohne Syslog" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 || bad "sw1 apply v$rv (without syslog): $(stat sw1 res)"
expect 2 '[:len [/system/logging/action/find where name="cfmremote"]] = 0 and [:len [/system/logging/find where invalid]] = 0 and [:len [/system/logging/find where !default]] = 0' "sw1: empty syslog removes action cfmremote and its entries"
}

s_14m() {
step "14m. Allow rules by domain (DR2.8) and per client (DR2.9)"
# "*.example.com:tcp/443" in the list iot-cloud: static DNS entry FWD with address-list; without dns.rsc and with WAN by
# DHCP (sw1) it goes to the dynamic servers. Lease "sensor" in VLAN 30 with allow {"*iot-cloud"}: rules only for address
# + MAC of the device, NAT by "*"
out=$(mgr ':global e2eG14m [/file/get [/file/find name="cfm/work/global.rsc"] contents]; :global e2eL14m [/file/get [/file/find name="cfm/work/leases.rsc"] contents]; :global cfmCheck; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG14m . ":set (\$cfmG->\"allow\"->\"iot-cloud\") {\"cloud.example.com\";\"203.0.113.10\";\"203.0.113.20:tcp/443,8883\";\"*.example.com:tcp/443\";\"a*b.example\"}\n"); /file/set [/file/find name="cfm/work/leases.rsc"] contents=($e2eL14m . ":set (\$cfmLeases->\"30\") {\"sensor\"={\"mac\"=\"02:00:00:00:00:ab\";\"ip\"=21;\"allow\"={\"*iot-cloud\";\"gibtsnicht\";\"iot-cloud@x\"}}}\n"); :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }')
echo "$out" | grep -q "ERR cfm-CHK137 .*allow iot-cloud: a\*b.example" && echo "$out" | grep -q "ERR cfm-CHK089 .*VLAN 30 sensor: allow gibtsnicht: .*gibtsnicht" && echo "$out" | grep -q "ERR cfm-CHK090.*leases.rsc: VLAN 30 sensor:.*iot-cloud@x" && ok "check: domain only as *.domain, lease allow with missing list and wrong NAT marker" || { bad "check domain/lease allow"; echo "$out" | grep ERR | head -5; }
mgr ':global e2eG14m; :global e2eL14m; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG14m . ":set (\$cfmG->\"allow\"->\"iot-cloud\") {\"cloud.example.com\";\"203.0.113.10\";\"203.0.113.20:tcp/443,8883\";\"*.example.com:tcp/443\"}\n"); /file/set [/file/find name="cfm/work/leases.rsc"] contents=($e2eL14m . ":set (\$cfmLeases->\"30\") {\"sensor\"={\"mac\"=\"02:00:00:00:00:ab\";\"ip\"=21;\"allow\"={\"*iot-cloud\"}}}\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" Domain/Lease-allow" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && [ "$(stat sw1 res)" = ok ] && ok "sw1 applied v$rv (domain and lease allow)" || { bad "sw1 Apply v$rv: $(stat sw1 res)"; r 2 '/log/print where message~"^cfm-"' | tail -5; }
expect 2 '[:len [/ip/dns/static/find where name="example.com" and type="FWD" and match-subdomain and address-list="cfm-allow-iot-cloud-tcp443" and comment~"^cfm:dnsal:iot-cloud:"]] = 1 and [:len [/ip/dns/static/get [find where name="example.com" and type="FWD"] forward-to]] > 0 and [:tostr [/ip/dns/static/get [find where name="example.com" and type="FWD"] forward-to]] != "cfm-upstream"' "sw1: *.example.com as FWD with match-subdomain and address-list, target the dynamic DNS servers (WAN via DHCP)"
expect 2 '[:len [/ip/firewall/address-list/find where list="cfm-allow-iot-cloud-tcp443" and address="*.example.com"]] = 0 and [:tostr [/ip/dns/get address-list-extra-time]] = "00:30:00"' "sw1: no address list entry *.example.com, address-list-extra-time 30 min"
# Resolving through the router fills the list (the lab has internet); request to its own VIP .30.1
r 2 ':onerror e in={ :put [:resolve domain-name="www.example.com" server=192.168.30.1] } do={ :put ("R=" . $e) }' | tail -1
for _ in $(seq 1 5); do r 2 ':put [:len [/ip/firewall/address-list/find where list="cfm-allow-iot-cloud-tcp443" and dynamic]]' | tail -1 | grep -qv '^0$' && break; sleep 2; done
expect 2 '[:len [/ip/firewall/address-list/find where list="cfm-allow-iot-cloud-tcp443" and dynamic]] > 0' "sw1: answer for www.example.com is in cfm-allow-iot-cloud-tcp443 dynamically"
expect 2 '[:len [/ip/firewall/filter/find where comment~"^cfm:fw" and chain=forward and src-address="192.168.30.21" and src-mac-address="02:00:00:00:00:AB" and dst-address-list="cfm-allow-iot-cloud" and action=accept]] = 1 and [:len [/ip/firewall/filter/find where comment~"^cfm:fw" and src-address="192.168.30.21" and dst-address-list="cfm-allow-iot-cloud-tcp443_8883" and protocol="tcp" and dst-port="443,8883"]] = 1 and [:len [/ip/firewall/filter/find where comment~"^cfm:fw" and src-address="192.168.30.21" and dst-address-list="cfm-allow-iot-cloud-tcp443" and dst-port="443"]] = 1' "sw1: lease sensor: forward rules per address list with address + MAC (without ports, tcp 443,8883, tcp 443)"
expect 2 '[:len [/ip/firewall/nat/find where comment~"^cfm:nat" and chain=srcnat and action=masquerade and src-address="192.168.30.21" and out-interface-list="WAN"]] = 3' "sw1: lease sensor: masquerade per address list (\"*iot-cloud\")"
mgr ':global e2eG14m; :global e2eL14m; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eG14m; /file/set [/file/find name="cfm/work/leases.rsc"] contents=$e2eL14m' >/dev/null
rv=$(mgr '$cfmRelease msg=" ohne Domain/Lease-allow" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 || bad "sw1 apply v$rv (without domain/lease allow): $(stat sw1 res)"
expect 2 '[:len [/ip/dns/static/find where comment~"^cfm:dnsal:"]] = 0 and [:len [/ip/firewall/filter/find where comment~"^cfm:fw" and src-address="192.168.30.21"]] = 0 and [:len [/ip/firewall/nat/find where src-address="192.168.30.21"]] = 0' "sw1: FWD entry and client rules gone again"
}

s_14n() {
step "14n. Certificates (DS3.6): CSR from the device, signer (test CA) reads read-only via SSH, manager fetches and distributes"
# Test CA with an intermediate certificate on the host; the signer (tools/cert-signer) reads the CSRs through the SSH
# forward of cm1 (source there 10.0.2.2 = tls.from), puts the certificates into $LAB/tls/out, an HTTP service delivers
# them (VMs: 10.0.2.2)
T="$LAB/tls"; rm -rf "$T"; mkdir -p "$T/out"
openssl req -x509 -newkey rsa:2048 -nodes -keyout "$T/ca.key" -out "$T/ca.pem" -days 30 -subj "/CN=cfm Labor-CA" 2>/dev/null
openssl req -newkey rsa:2048 -nodes -keyout "$T/int.key" -out "$T/int.csr" -subj "/CN=cfm Labor-Zwischen-CA" 2>/dev/null
printf "basicConstraints=critical,CA:TRUE\nkeyUsage=keyCertSign,cRLSign\n" > "$T/int.ext"
openssl x509 -req -in "$T/int.csr" -CA "$T/ca.pem" -CAkey "$T/ca.key" -CAcreateserial -out "$T/int.pem" -days 30 -extfile "$T/int.ext" 2>/dev/null
ssh-keygen -q -t ed25519 -N "" -C signer@lab -f "$T/signer_key"
TP=$((LABPORT + 95))
python3 -m http.server $TP --bind 127.0.0.1 --directory "$T/out" > "$T/http.log" 2>&1 & tpid=$!
cat > "$T/signer.json" <<EOT
{"managers": [{"host": "127.0.0.1", "port": $((LABPORT + 10)), "user": "cfm-cert", "key": "$T/signer_key", "known_hosts": "/dev/null", "path": "cfm"}],
 "domains": ["internal"], "outdir": "$T/out", "state": "$T/state.json", "mode": "testca",
 "testca": {"cert": "$T/int.pem", "key": "$T/int.key", "chain": "$T/int.pem", "days": 20}}
EOT
echo "put $T/signer_key.pub cfm/work/authorized_keys.cfm-cert" | put 1
mgr ':global e2eG14n [/file/get [/file/find name="cfm/work/global.rsc"] contents]; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG14n . ":set (\$cfmG->\"tls\") {\"signer\"=\"http://10.0.2.2:'$TP'/\";\"from\"={\"10.0.2.2\"};\"services\"={\"www-ssl\";\"api-ssl\"};\"renew\"=10}\n:set (\$cfmG->\"services\"->\"www-ssl\") 443\n:set (\$cfmG->\"services\"->\"api-ssl\") 8729\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" TLS" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && agentwait 1 "$rv" cm1 && ok "sw1 and cm1 applied v$rv (tls)" || bad "Apply v$rv (tls): sw1 $(stat sw1 res), cm1 $(stat cm1 res)"
expect 2 '[:len [/file/find where name="cfm-ram/out/tls.csr"]] = 1 and [:len [/file/find where name="cfm/tls.key"]] = 1 and [:len [/certificate/find where name="cfm-tls-req"]] = 0 and [:len [/file/find where name~"^certificate-request"]] = 0' "sw1: key and CSR created, template and raw files gone"
expect 2 '[/ip/service/get [find name="www-ssl" and !dynamic] disabled] = false and [:tostr [/ip/service/get [find name="www-ssl" and !dynamic] certificate]] = "none"' "sw1: www-ssl on, without certificate (certificate=none)"
expect 1 '[:len [/user/find where name="cfm-cert" and group="cfm-cert" and !disabled]] = 1 and [/user/group/get [find name="cfm-cert"] policy] ~ "ssh" and !([/user/group/get [find name="cfm-cert"] policy] ~ "(^|,)(write|ftp)") and [:len [/user/ssh-keys/find where user="cfm-cert"]] = 1 and [:len [/system/script/find where name="cfm-cert-pull" and dont-require-permissions]] = 1' "cm1: User cfm-cert (ssh,read, Key), Skript cfm-cert-pull"
mgr ':global cfmCollect; $cfmCollect' >/dev/null
expect 1 '[:len [/file/find where name="cfm/state/sw1/tls.csr"]] = 1' "cm1: CSR von sw1 abgeholt (state/sw1/tls.csr)"
# The signer user must not write anything
SK=(ssh -p $((LABPORT + 10)) "${O[@]}" -o BatchMode=yes -i "$T/signer_key" cfm-cert@127.0.0.1)
o=$("${SK[@]}" '/file/add name=e2e-cert.txt contents=x; /system/identity/set name=boese; :put ende' 2>&1 | tr -d '\r')
expect 1 '[:len [/file/find where name="e2e-cert.txt"]] = 0 and [/system/identity/get name] != "boese"' "cfm-cert: no write access (file, identity)"
o=$(python3 "$ROOT/tools/cert-signer/cfm-cert-signer.py" -c "$T/signer.json" 2>&1)
echo "$o" | grep -q "$(txr TCS015 d=sw1 c=sw1.internal)" && echo "$o" | grep -q "cfm-cert-pull -> .*$(txr TLS031)[1-9]" && ok "signer: CSR of sw1 signed, cfm-cert-pull fetched" || { bad "Signer"; echo "$o" | tail -8; }
for _ in $(seq 1 45); do r 2 ':put [:len [/certificate/find where name="cfm-tls"]]' | tail -1 | grep -qx 1 && break; sleep 4; done
expect 2 '[:len [/certificate/find where name="cfm-tls" and common-name="sw1.internal" and private-key and !trusted]] = 1 and [:len [/certificate/find where name~"^cfm-tls-ca-"]] = 1 and [:tostr [/ip/service/get [find name="www-ssl" and !dynamic] certificate]] = "cfm-tls" and [:tostr [/ip/service/get [find name="api-ssl" and !dynamic] certificate]] = "cfm-tls"' "sw1: certificate with key and chain, on www-ssl and api-ssl"
expect 2 '[:len [/file/find where name="cfm-ram/out/tls.csr"]] = 0 and [:len [/file/find where name="cfm/tls.key"]] = 0' "sw1: CSR and key file gone after the import"
# second run: nothing new, no push
o=$(python3 "$ROOT/tools/cert-signer/cfm-cert-signer.py" -c "$T/signer.json" 2>&1)
echo "$o" | grep -q "$(txr TCS013)" && bad "signer signs without a new CSR: $o" || ok "signer: nothing to do without a new CSR"
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
waitrun sw1 "$t0"
stat sw1 stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "tls idempotent" || bad "tls idempotent: $(stat sw1 stats)"
# Renewal: renew greater than the validity (20 days) -> new key, new CSR, new certificate replaces the old one
fp0=$(r 2 ':put [/certificate/get [find name="cfm-tls"] fingerprint]' | tail -1)
mgr ':global e2eG14n; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG14n . ":set (\$cfmG->\"tls\") {\"signer\"=\"http://10.0.2.2:'$TP'/\";\"from\"={\"10.0.2.2\"};\"services\"={\"www-ssl\";\"api-ssl\"};\"renew\"=25}\n:set (\$cfmG->\"services\"->\"www-ssl\") 443\n:set (\$cfmG->\"services\"->\"api-ssl\") 8729\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" TLS erneuern" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 || bad "sw1 Apply v$rv (renew 25): $(stat sw1 res)"
mgr ':global cfmCollect; $cfmCollect' >/dev/null
o=$(python3 "$ROOT/tools/cert-signer/cfm-cert-signer.py" -c "$T/signer.json" 2>&1)
for _ in $(seq 1 45); do f=$(r 2 ':put [/certificate/get [find name="cfm-tls"] fingerprint]' | tail -1); [ -n "$f" ] && [ "$f" != "$fp0" ] && break; sleep 4; done
[ -n "$f" ] && [ "$f" != "$fp0" ] && ok "sw1: new certificate after renew (new key)" || { bad "sw1: no new certificate after renew"; echo "$o" | tail -5; }
expect 2 '[:len [/certificate/find where common-name="sw1.internal"]] = 1 and [:len [/certificate/find where name~"^cfm-tls-ca-"]] = 1' "sw1: old certificate and duplicate chain removed"
mgr ':global cfmTlsStatus; $cfmTlsStatus' | grep -q "sw1 .*sw1.internal" && ok "\$cfmTlsStatus shows sw1" || bad "\$cfmTlsStatus"
# DNS self-service via https (TODO 69, DN3.2.1): self.name "dns" + addr -> second name in the CSR of sw1, A record;
# the signer rejects it without extra_names; after the import sw1 applies by itself: www-ssl instead of www for the zones
mgr ':global e2eD14u [/file/get [/file/find name="cfm/work/dns.rsc"] contents]; /file/set [/file/find name="cfm/work/dns.rsc"] contents=($e2eD14u . ":set cfmDns {\"servers\"={\"10.0.2.3\"};\"log\"={\"memory\"=500};\"self\"={\"zones\"={\"mgmt\";\"lan\"};\"hours\"=1;\"name\"=\"dns\";\"addr\"=\"192.168.10.21\"}}\n")' >/dev/null
out=$(mgr ':global cfmCheck; :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }')
echo "$out" | grep -q "ERR" && { bad "check self.name/addr reports errors"; echo "$out" | grep ERR | tail -3; } || ok "check: self name and addr without errors"
rv=$(mgr '$cfmRelease msg=" self.name" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && ok "sw1 applied v$rv (self.name)" || bad "Apply v$rv (self.name): sw1 $(stat sw1 res)"
mgr '$cfmSecretPush host=sw1' >/dev/null
expect 2 '[/ip/dns/static/get [find where name="dns.internal" and type="A"] address] = 192.168.10.21 and [:tostr [/ip/service/get [find name="www" and !dynamic] available-from]] ~ "192.168.20.0/24"' "sw1: A record dns.internal, www for the zones until the certificate is there"
# with renew=25 and 20 days from the test CA there is always a CSR already, first still the old one: wait for the new names
for _ in $(seq 1 45); do
  mgr ':global cfmCollect; $cfmCollect' >/dev/null; get 1 cfm/state/sw1/tls.csr "$T/csr-sw1.pem"
  openssl req -in "$T/csr-sw1.pem" -noout -text 2>/dev/null | grep -q "DNS:sw1.internal, DNS:dns.internal" && break; sleep 4
done
openssl req -in "$T/csr-sw1.pem" -noout -text 2>/dev/null | grep -q "DNS:sw1.internal, DNS:dns.internal" && ok "CSR of sw1 names sw1.internal and dns.internal" || { bad "CSR without dns.internal"; openssl req -in "$T/csr-sw1.pem" -noout -text 2>&1 | grep -A1 "Alternative" | tail -2; }
o=$(python3 "$ROOT/tools/cert-signer/cfm-cert-signer.py" -c "$T/signer.json" 2>&1)
echo "$o" | grep -q "dns.internal" && ! echo "$o" | grep -q "$(txr TCS015 d=sw1 c=sw1.internal)" && ok "signer without extra_names rejects the additional name" || { bad "signer signs without extra_names"; echo "$o" | tail -3; }
python3 - "$T/signer.json" <<'EOP'
import json, sys
c = json.load(open(sys.argv[1])); c["extra_names"] = ["dns.internal"]; json.dump(c, open(sys.argv[1], "w"))
EOP
o=$(python3 "$ROOT/tools/cert-signer/cfm-cert-signer.py" -c "$T/signer.json" 2>&1)
echo "$o" | grep -q "$(txr TCS015 d=sw1 c=sw1.internal)" && ok "signer with extra_names signs sw1.internal + dns.internal" || { bad "signer with extra_names"; echo "$o" | tail -5; }
python3 "$ROOT/tools/cert-signer/cfm-cert-signer.py" -c "$T/signer.json" --cnames | grep -q "^_acme-challenge.dns.internal. " && ok "signer --cnames also names dns.internal" || bad "--cnames without dns.internal"
# first the certificate (push after cfm-cert-pull), then the follow-up run after XTL009 (cfm-agent-retry, 30 s); www without
# its own port in services is only disabled (available-from stays)
for _ in $(seq 1 60); do r 2 ':put [:len [/log/find where message~"^cfm-XTL009 "]]' | tail -1 | grep -q '^[1-9]' && break; sleep 4; done
for _ in $(seq 1 45); do r 2 ':put [:len [/ip/firewall/filter/find where comment~"^cfm:fw" and in-interface-list="Z-lan" and dst-port="443"]]' | tail -1 | grep -qx 1 && break; sleep 4; done
r 2 ':put ([:typeof [:find [:tostr [/certificate/get [find name="cfm-tls"] subject-alt-name]] "dns.internal"]] = "num" and [:len [/log/find where message~"^cfm-XTL009 .*dns.internal"]] >= 1)' | grep -q true && ok "sw1: certificate with dns.internal installed, follow-up run triggered (XTL009)" || {
  bad "sw1: certificate with dns.internal installed, follow-up run triggered (XTL009)"
  r 2 ':put ("SAN " . [/certificate/get [find name="cfm-tls"] subject-alt-name]); /log/print where message~"^cfm-(XTL|APL070)"; /system/scheduler/print where name~"retry"' | tail -12; }
expect 2 '[:tostr [/ip/service/get [find name="www-ssl" and !dynamic] available-from]] ~ "192.168.20.0/24" and ([/ip/service/get [find name="www" and !dynamic] disabled] or !([:tostr [/ip/service/get [find name="www" and !dynamic] available-from]] ~ "192.168.20.0/24")) and [:len [/ip/firewall/filter/find where comment~"^cfm:fw" and in-interface-list="Z-lan" and dst-port="443"]] = 1 and [:len [/ip/firewall/filter/find where comment~"^cfm:fw" and in-interface-list="Z-lan" and dst-port="80"]] = 0' "sw1: zones get www-ssl instead of www, firewall on 443 (TODO 69)"
mgr '$cfmSecret key=user.dns value="Dns-Lab-2026"; $cfmSecretPush host=sw1' >/dev/null
# up to 3 attempts: right after the switch to www-ssl the first request once ran into "timeout waiting data"
for v in 1 2 3; do
  r 1 ':onerror e in={ :put ("B=" . ([/tool/fetch url="https://192.168.10.21/rest/system/identity" user=dns password="Dns-Lab-2026" check-certificate=no output=user as-value]->"data")) } do={ :put ("B=ERROR " . $e) }' > "$T/https.out"
  grep -q 'B=.*"name":"sw1"' "$T/https.out" && break; grep -a "B=" "$T/https.out" | tail -1 | sed "s/^/  (attempt $v) /"; sleep 10
done
grep -q 'B=.*"name":"sw1"' "$T/https.out" && ok "cm1 reaches the self-service via https as user dns (attempt $v)" || { bad "https to the self-service"; grep -a "B=" "$T/https.out" | tail -2
  r 2 '/ip/service/print detail where name~"www"; /user/print where name=dns; /ip/firewall/filter/print where dst-port~"443"' | tail -20; }
mgr ':global e2eD14u; /file/set [/file/find name="cfm/work/dns.rsc"] contents=$e2eD14u' >/dev/null
# clean up: tls off -> GC removes user cfm-cert and script; the certificate stays (not a cfm object), services as in
# services
mgr ':global e2eG14n; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eG14n; /file/remove [find name="cfm/work/authorized_keys.cfm-cert"]' >/dev/null
rv=$(mgr '$cfmRelease msg=" ohne TLS" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && agentwait 1 "$rv" cm1 || bad "apply v$rv (without tls): sw1 $(stat sw1 res), cm1 $(stat cm1 res)"
expect 1 '[:len [/user/find where name="cfm-cert"]] = 0 and [:len [/system/script/find where name="cfm-cert-pull"]] = 0' "cm1: without tls the user cfm-cert and cfm-cert-pull are gone"
kill $tpid 2>/dev/null
}

s_14o() {
step "14o. NetBox comparison from NetBox (DT2.3): user cfm-netbox read-only, cfm-netbox-run outputs the files"
# Like the custom script (tools/netbox/cfm_abgleich.py): SSH as cfm-netbox (source 10.0.2.2 = netbox.from), read
# target/actual without SFTP, compare with the plan from the initial import; plus the same state over SFTP as admin for
# comparison
N="$LAB/nbro"; rm -rf "$N"; mkdir -p "$N/ro" "$N/sftp"
ssh-keygen -q -t ed25519 -N "" -C cfm-netbox@lab -f "$N/key"
echo "put $N/key.pub cfm/work/authorized_keys.cfm-netbox" | put 1
mgr ':global e2eG14o [/file/get [/file/find name="cfm/work/global.rsc"] contents]; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG14o . ":set (\$cfmG->\"netbox\") {\"from\"={\"10.0.2.2\"}}\n")' >/dev/null
mgr '$cfmCheck' | grep -qiE "netbox|cfm-netbox" && { bad "\$cfmCheck reports something about netbox"; mgr '$cfmCheck' | grep -i netbox; } || ok "\$cfmCheck: netbox with from and key without message"
rv=$(mgr '$cfmRelease msg=" NetBox lesend" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 applied v$rv (netbox)" || bad "Apply v$rv (netbox): cm1 $(stat cm1 res)"
expect 1 '[:len [/user/find where name="cfm-netbox" and group="cfm-netbox" and !disabled]] = 1 and [/user/group/get [find name="cfm-netbox"] policy] ~ "ssh" and !([/user/group/get [find name="cfm-netbox"] policy] ~ "(^|,)(write|ftp)") and [:len [/user/ssh-keys/find where user="cfm-netbox"]] = 1 and [:len [/system/script/find where name="cfm-netbox-run" and dont-require-permissions]] = 1' "cm1: User cfm-netbox (ssh,read, Key), Skript cfm-netbox-run"
expect 1 '[:len [/ip/firewall/filter/find where comment~"nbread" and src-address~"^10.0.2.2"]] = 1' "cm1: SSH allow rule for netbox.from"
NK=(ssh -p $((LABPORT + 10)) "${O[@]}" -o BatchMode=yes -i "$N/key" cfm-netbox@127.0.0.1)
o=$("${NK[@]}" '/file/add name=e2e-nb.txt contents=x; /system/identity/set name=boese; :put ende' 2>&1 | tr -d '\r')
expect 1 '[:len [/file/find where name="e2e-nb.txt"]] = 0 and [/system/identity/get name] != "boese"' "cfm-netbox: no write access (file, identity)"
# Comparison with SFTP (without CR: the output comes with LF); if a new export arrives in between, once more
for try in 1 2 3; do
  rm -rf "$N/ro" "$N/sftp"; mkdir -p "$N/ro" "$N/sftp"
  o=$(cd "$ROOT/tools" && python3 -c "
import importlib.util,sys
s=importlib.util.spec_from_file_location('a','netbox-compare.py'); a=importlib.util.module_from_spec(s); s.loader.exec_module(a)
print('NB=%d' % a.fetch_state_lesend('cfm-netbox@127.0.0.1', $((LABPORT + 10)), '$N/ro', '$N/key', '/dev/null'))" 2>&1)
  { for h in cm1 sw1 cm2; do mkdir -p "$N/sftp/$h"; for f in netbox.json export.rsc; do echo "-get cfm/state/$h/$f $N/sftp/$h/$f"; done; done; } | put 1
  same=1; for h in cm1 sw1 cm2; do for f in netbox.json export.rsc; do cmp -s <(tr -d '\r' < "$N/ro/$h/$f" 2>/dev/null) <(tr -d '\r' < "$N/sftp/$h/$f") || same=0; done; done
  [ $same = 1 ] && break; sleep 20
done
echo "$o" | grep -q "NB=3" && ok "cfm-netbox: cfm-netbox-run starts \$cfmNetbox (3 devices)" || { bad "cfm-netbox-run"; echo "$o" | tail -4; }
sz=$(command stat -c %s "$N/sftp/cm1/export.rsc" 2>/dev/null)
[ $same = 1 ] && ok "cfm-netbox-run (/file/read in chunks): netbox.json and export.rsc of all devices same as via SFTP (cm1 $sz bytes, attempt $try)" \
  || bad "output of cfm-netbox-run differs from SFTP (3 attempts)"
python3 "$ROOT/tools/netbox-import.py" --site labor --state "$N/ro" --save-plan "$N/plan.json" >/dev/null 2>&1
out=$(CFM_LANG=$LANGX python3 "$ROOT/tools/netbox-compare.py" --plan "$N/plan.json" --manager cfm-netbox@127.0.0.1 --port $((LABPORT + 10)) --read-only --key "$N/key" --known-hosts /dev/null 2>&1)
echo "$out" | grep -qE "^($(txe TNC073 a=0)|$(txe TNC074))" && ok "netbox-compare --lesend: plan from the import without differences" || { bad "netbox-compare --lesend"; echo "$out" | tail -8; }
# clean up: netbox off -> GC removes user, script and permission
mgr ':global e2eG14o; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eG14o; /file/remove [find name="cfm/work/authorized_keys.cfm-netbox"]' >/dev/null
rv=$(mgr '$cfmRelease msg=" ohne NetBox" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 || bad "apply v$rv (without netbox): cm1 $(stat cm1 res)"
expect 1 '[:len [/user/find where name="cfm-netbox"]] = 0 and [:len [/user/group/find where name="cfm-netbox"]] = 0 and [:len [/system/script/find where name="cfm-netbox-run"]] = 0 and [:len [/ip/firewall/filter/find where comment~"nbread"]] = 0' "cm1: without netbox the user, group, script and allow rule are gone"
}

s_14p() {
step "14p. Leases from outside (DN1.3): user cfm-lease, script cfm-lease writes leases.rsc and issues a release"
# Like tools/pve/cfm-lease-pve.py: SSH as cfm-lease (source 10.0.2.2 = lease.from), arguments as text in $cfmLeaseArg
L="$LAB/lease"; rm -rf "$L"; mkdir -p "$L"
ssh-keygen -q -t ed25519 -N "" -C cfm-lease@lab -f "$L/key"
echo "put $L/key.pub cfm/work/authorized_keys.cfm-lease" | put 1
mgr ':global e2eG14p [/file/get [/file/find name="cfm/work/global.rsc"] contents]; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG14p . ":set (\$cfmG->\"lease\") {\"from\"={\"10.0.2.2\"};\"acme\"=\"abc.auth.example.net\"}\n")' >/dev/null
mgr '$cfmCheck' | grep -qiE "lease:|cfm-lease" && { bad "\$cfmCheck reports something about lease"; mgr '$cfmCheck' | grep -i lease; } || ok "\$cfmCheck: lease with from and key without message"
rv=$(mgr '$cfmRelease msg=" Leases von aussen" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 applied v$rv (lease)" || bad "Apply v$rv (lease): cm1 $(stat cm1 res)"
expect 1 '[:len [/user/find where name="cfm-lease" and group="cfm-lease" and !disabled]] = 1 and !([/user/group/get [find name="cfm-lease"] policy] ~ "(^|,)(write|ftp)") and [:len [/user/ssh-keys/find where user="cfm-lease"]] = 1 and [:len [/system/script/find where name="cfm-lease" and dont-require-permissions]] = 1 and [:len [/ip/firewall/filter/find where comment~"lsext" and src-address~"^10.0.2.2"]] = 1' "cm1: user cfm-lease (ssh,read, key), script cfm-lease, SSH allow rule"
LK=(ssh -p $((LABPORT + 10)) "${O[@]}" -o BatchMode=yes -i "$L/key" cfm-lease@127.0.0.1)
"${LK[@]}" '/file/add name=e2e-le.txt contents=x' >/dev/null 2>&1
expect 1 '[:len [/file/find where name="e2e-le.txt"]] = 0' "cfm-lease: no write access without the script"
o=$("${LK[@]}" ':global cfmLeaseArg "add name=e2e-ct vlan=30 acme=yes"; /system script run cfm-lease' 2>&1 | tr -d '\r')
mac=$(echo "$o" | sed -n 's/^LEASE ok .*mac=\([0-9A-F:]*\) .*/\1/p')
rl=$(echo "$o" | sed -n 's/^RELEASE v\([0-9]*\).*/\1/p')
echo "$o" | grep -q "^LEASE ok vlan=30 name=e2e-ct mac=02:.* ip=192.168.30.201" && echo "$o" | grep -q "^RESULT ok" && [ -n "$rl" ] \
  && ok "cfm-lease add: MAC $mac, first free address above the pool (.201), release v$rl" || { bad "cfm-lease add"; echo "$o" | tail -8; }
echo "$o" | grep -q "^CNAME _acme-challenge.e2e-ct.internal. CNAME abc.auth.example.net." && ok "acme=yes: CNAME line from lease.acme" || bad "acme=yes: CNAME missing"
agentwait 2 "$rl" sw1 && expect 2 "[:len [/ip/dhcp-server/lease/find where comment=\"cfm:lease:30:e2e-ct\" and mac-address=\"$mac\" and address=\"192.168.30.201\"]] = 1" "sw1: lease e2e-ct on the DHCP server after the release" || bad "Apply v$rl (Lease): sw1 $(stat sw1 res)"
o=$("${LK[@]}" ':global cfmLeaseArg "add name=e2e-ct vlan=30"; /system script run cfm-lease' 2>&1 | tr -d '\r')
echo "$o" | grep -q "^LEASE exists" && echo "$o" | grep -q "^RELEASE no ($(txr LEA032))" && ok "second call: exists, no release" || { bad "second call"; echo "$o" | tail -4; }
o=$("${LK[@]}" ":global cfmLeaseArg \"add name=e2e-x vlan=30 mac=$mac\"; /system script run cfm-lease" 2>&1 | tr -d '\r')
echo "$o" | grep -q "^RESULT error: $(txr LEA035 m='.*' o=e2e-ct)" && ok "duplicate MAC: abort" || { bad "duplicate MAC"; echo "$o" | tail -3; }
o=$("${LK[@]}" ':global cfmLeaseArg "add name=e2e-y vlan=30 ip=201"; /system script run cfm-lease' 2>&1 | tr -d '\r')
echo "$o" | grep -q "^RESULT error: $(txr LEA038 h=201 o=e2e-ct)" && ok "duplicate IP: abort" || { bad "duplicate IP"; echo "$o" | tail -3; }
o=$("${LK[@]}" ':global cfmLeaseArg "add name=e2e-z vlan=30 ip=1;/system/identity/set name=boese"; /system script run cfm-lease' 2>&1 | tr -d '\r')
expect 1 '[/system/identity/get name] != "boese"' "arguments are not executed"
# del with mac (sweep of deleted guests, TODO 102): another MAC -> nothing removed
o=$("${LK[@]}" ':global cfmLeaseArg "del name=e2e-ct mac=02:00:00:00:00:99 release=no"; /system script run cfm-lease' 2>&1 | tr -d '\r')
echo "$o" | grep -q "^RESULT error: $(txr LEA025 n=e2e-ct)" && ok "cfm-lease del with a foreign MAC: refused" || { bad "cfm-lease del with a foreign MAC"; echo "$o" | tail -3; }
# like REST: /execute in one call (the :global is valid in the same session), with the right MAC
o=$("${LK[@]}" ":put [/execute script=\":global cfmLeaseArg \\\"del name=e2e-ct mac=$mac release=no\\\"; /system script run cfm-lease\" as-string]" 2>&1 | tr -d '\r')
echo "$o" | grep -q "LEASE removed vlan=30 name=e2e-ct" && ok "cfm-lease del with MAC via /execute (path of REST)" || { bad "cfm-lease del per /execute"; echo "$o" | tail -4; }
# clean up: lease off -> GC removes user, script and permission
mgr ':global e2eG14p; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eG14p; /file/remove [find name="cfm/work/authorized_keys.cfm-lease"]' >/dev/null
rv=$(mgr '$cfmRelease msg=" ohne Leases von aussen" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 || bad "apply v$rv (without lease): cm1 $(stat cm1 res)"
expect 1 '[:len [/user/find where name="cfm-lease"]] = 0 and [:len [/system/script/find where name="cfm-lease"]] = 0 and [:len [/ip/firewall/filter/find where comment~"lsext"]] = 0' "cm1: without lease the user, script and allow rule are gone"
# REST password from the vault (TODO 102): rest=yes without user.cfm-lease -> warning
out=$(mgr ':global e2eG14p; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG14p . ":set (\$cfmG->\"lease\") {\"from\"={\"10.0.2.2\"};\"rest\"=\"yes\"}\n"); :global cfmCheck; :foreach e in=([$cfmCheck]->"warn") do={ :put ("WARN " . $e) }; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eG14p')
echo "$out" | grep -q "WARN cfm-LEA015" && ok "\$cfmCheck: lease rest=yes without user.cfm-lease in the vault warned" || { bad "warning REST password missing"; echo "$out" | grep -i lease; }
}

s_14r() {
step "14r. IPv6 framework (TODO 13, DR5.1): prefix fixed and via DHCPv6-PD, ULA, SLAAC with DNS, firewall by zones"
# Check: ULA not a /48 from fd00::/8, subnet ID does not fit into the prefix, duplicate ID, isolate, VRRP warning (sw1
# routerId 1)
out=$(mgr ':global e2eV14r [/file/get [/file/find name="cfm/work/vlans.rsc"] contents]; :global e2eG14r [/file/get [/file/find name="cfm/work/global.rsc"] contents]; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG14r . ":set (\$cfmG->\"ipv6\") {\"prefix\"=\"2001:db8:cf::/60\";\"ula\"=\"fc00:1::/56\"}\n"); /file/set [/file/find name="cfm/work/vlans.rsc"] contents=($e2eV14r . ":set (\$cfmVlans->\"20\"->\"ipv6\") \"yes\"\n:set (\$cfmVlans->\"30\"->\"ipv6\") \"2\"\n:set (\$cfmVlans->\"40\"->\"ipv6\") \"x1\"\n:set (\$cfmVlans->\"101\"->\"ipv6\") \"02\"\n:set (\$cfmVlans->\"102\"->\"ipv6\") \"3\"\n:set (\$cfmVlans->\"102\"->\"isolate\") \"yes\"\n"); :global cfmCheck; :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; :foreach e in=($ck->"warn") do={ :put ("W " . $e) }')
echo "$out" | grep -q "ERR cfm-CHK051.*fc00:1::/56" && echo "$out" | grep -q "ERR cfm-CHK055.*vlans.rsc: VLAN 20: ipv6.*20.*2001:db8:cf::/60.*4" \
  && echo "$out" | grep -q "ERR cfm-CHK054 .*VLAN 40: ipv6 x1 " && echo "$out" | grep -q "ERR cfm-CHK057 .*VLAN 30: ipv6 .* 2 .*101\|ERR cfm-CHK057 .*VLAN 101: ipv6 .* 02 .*30" \
  && echo "$out" | grep -q "ERR cfm-CHK058 .*VLAN 102: ipv6" && echo "$out" | grep -q "W cfm-CHK060.*sw1" \
  && ok "check IPv6: ULA, subnet ID too large/invalid/duplicate, isolate, warning VRRP" || { bad "check IPv6"; echo "$out" | grep -i "ipv6\|IPv6"; }
# fixed prefix and ULA: VLAN 10 (management, cm1 as a client) and 20 with the VID, VLAN 30 with its own ID 3a
mgr ':global e2eV14r; :global e2eG14r; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG14r . ":set (\$cfmG->\"ipv6\") {\"prefix\"=\"2001:db8:cf::/48\";\"ula\"=\"fdcf:e2e0:1::/48\"}\n"); /file/set [/file/find name="cfm/work/vlans.rsc"] contents=($e2eV14r . ":set (\$cfmVlans->\"10\"->\"ipv6\") \"yes\"\n:set (\$cfmVlans->\"20\"->\"ipv6\") \"yes\"\n:set (\$cfmVlans->\"30\"->\"ipv6\") \"3a\"\n")' >/dev/null
out=$(mgr ':global cfmCheck; :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }')
! echo "$out" | grep -q "ERR" && ok "check IPv6 without errors (prefix /48, ULA, IDs)" || { bad "check IPv6 valid"; echo "$out" | head -3; }
rv=$(mgr '$cfmRelease msg=" IPv6" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && ok "sw1 applied v$rv (IPv6)" || bad "Apply v$rv (IPv6): sw1 $(stat sw1 res)"
expect 2 '[:len [/ipv6/address/find where interface="vlan20" and address="2001:db8:cf:20::1/64" and advertise and comment~"^cfm:ip6:20"]] = 1 and [:len [/ipv6/address/find where interface="vlan20" and address="fdcf:e2e0:1:20::1/64" and advertise]] = 1 and [:len [/ipv6/address/find where interface="vlan30" and address="2001:db8:cf:3a::1/64"]] = 1' "sw1: addresses from prefix and ULA per VLAN (VID or own ID 3a)"
expect 2 '[:len [/ipv6/nd/find where interface="vlan20" and advertise-dns=yes and dns="fdcf:e2e0:1:20::1"]] = 1 and [:len [/ipv6/nd/find where default and advertise-dns=yes]] = 0' "sw1: RA in VLAN 20 with its own ULA as DNS server (default entry untouched)"
expect 2 '[:len [/ipv6/firewall/filter/find where comment~"^cfm:fw6r:" and chain="forward" and in-interface-list="Z-lan" and out-interface-list="WAN" and dst-address-list="!cfm-private6" and action="accept"]] = 1 and [:len [/ipv6/firewall/filter/find where comment~"^cfm:fw6r:" and chain="forward" and in-interface-list="Z-lan" and out-interface-list="Z-iot"]] = 1 and [:len [/ipv6/firewall/address-list/find where !dynamic and list="cfm-private6" and comment~"^cfm:al6:priv:"]] = 3' "sw1: IPv6 forward by the policy (lan -> WAN without private targets, lan -> iot)"
# Allow lists for IPv6 (DR5.2): IPv6 list of its own with the host name (IPv4 addresses are dropped), rule iot -> list;
# the list made of IPv4 addresses only (tcp/443,8883) gets no rule; mtupdate list with the mtHosts
expect 2 '[:len [/ipv6/firewall/address-list/find where !dynamic and list="cfm-allow-iot-cloud" and address="cloud.example.com" and comment~"^cfm:al6:allow:iot-cloud:"]] = 1 and [:len [/ipv6/firewall/address-list/find where !dynamic and address~"^203\\."]] = 0 and [:len [/ipv6/firewall/address-list/find where !dynamic and list="cfm-mtupdate" and comment~"^cfm:al6:mt:"]] = 3' "sw1: IPv6 address lists (allow list with host name, mtupdate), without IPv4 addresses"
expect 2 '[:len [/ipv6/firewall/filter/find where comment~"^cfm:fw6r:" and chain="forward" and in-interface-list="Z-iot" and dst-address-list="cfm-allow-iot-cloud" and action="accept"]] = 1 and [:len [/ipv6/firewall/filter/find where comment~"^cfm:fw6r:" and dst-address-list~"tcp443"]] = 0' "sw1: IPv6 rule iot -> allow list, none for the list of IPv4 addresses only"
r 2 ':local l [/ipv6/firewall/filter/find]; :put ("ORD=" . ([:find $l [:pick [/ipv6/firewall/filter/find where comment~"^cfm:fw6r:00"] 0]] < [:find $l [:pick [/ipv6/firewall/filter/find where comment~"^cfm:fw6:00"] 0]]))' | grep -q "ORD=true" && ok "sw1: block fw6r before fw6 of the role base" || bad "sw1: fw6r not before fw6"
# SLAAC client: cm1 accepts RAs (otherwise off as a router), gets addresses in VLAN 10 and the DNS server. RAs otherwise
# only come every 200-600 s: ra-interval on sw1 short (cfm does not manage it, disappears with the entry)
r 2 '/ipv6/nd/set [find interface=vlan10] ra-interval=3s-10s' >/dev/null
r 1 '/ipv6/settings/set accept-router-advertisements=yes' >/dev/null
ok6=""; for _ in $(seq 1 20); do r 1 ':put [:len [/ipv6/address/find where dynamic and address~"^2001:db8:cf:10:"]]' | grep -qx "[1-9]" && { ok6=1; break; }; sleep 3; done
[ -n "$ok6" ] && ok "cm1: SLAAC address from 2001:db8:cf:10::/64 (RA from sw1)" || { bad "cm1 without SLAAC address"; r 1 '/ipv6/address/print terse'; }
r 1 ':put [/ping fdcf:e2e0:1:10::1 count=3]' | tail -1 | grep -qx "[1-3]" && ok "cm1 -> sw1 via IPv6 (ULA, ICMPv6)" || bad "cm1 -> sw1 via IPv6"
r 1 ':put [:resolve server=fdcf:e2e0:1:10::1 domain-name=sw1.internal]' | grep -q "^192\.168\.\|^fd\|^2001" && ok "cm1: DNS query to the ULA of sw1 (input udp/53 from the zones)" || bad "DNS over IPv6 to sw1"
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
waitrun sw1 "$t0"
stat sw1 stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "IPv6 idempotent" || bad "IPv6 idempotent: $(stat sw1 stats)"
# DHCPv6-PD (without a server in the lab: the client searches, the addresses wait for the pool) instead of the fixed
# prefix
mgr ':global e2eG14r; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG14r . ":set (\$cfmG->\"ipv6\") {\"ula\"=\"fdcf:e2e0:1::/48\"}\n"); :global e2eH14r [/file/get [/file/find name="cfm/work/hosts/sw1.rsc"] contents]; /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=($e2eH14r . ":set (\$cfmHost->\"wan\"->\"dhcp6\") \"yes\"\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" IPv6 PD" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && ok "sw1 applied v$rv (DHCPv6-PD)" || bad "Apply v$rv (DHCPv6-PD): sw1 $(stat sw1 res)"
expect 2 '[:len [/ipv6/dhcp-client/find where interface="ether1" and pool-name="cfm-pd6" and request~"prefix" and comment~"^cfm:dc6:wan"]] = 1 and [:len [/ipv6/address/find where interface="vlan20" and from-pool="cfm-pd6" and comment~"^cfm:pd6:20"]] = 1 and [:len [/ipv6/address/find where address~"^2001:db8:cf:"]] = 0' "sw1: DHCPv6 client on the WAN, addresses from the pool, fixed prefix removed"
expect 2 '[:len [/ipv6/firewall/filter/find where comment~"^cfm:fw6r:" and chain="input" and protocol="udp" and dst-port="546"]] = 1' "sw1: DHCPv6 answers allowed on the WAN"
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
waitrun sw1 "$t0"
stat sw1 stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "DHCPv6-PD idempotent (address from the pool only on creation)" || bad "DHCPv6-PD idempotent: $(stat sw1 stats)"
# off again: GC removes everything
mgr ':global e2eV14r; :global e2eG14r; :global e2eH14r; /file/set [/file/find name="cfm/work/vlans.rsc"] contents=$e2eV14r; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eG14r; /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=$e2eH14r' >/dev/null
r 1 '/ipv6/settings/set accept-router-advertisements=yes-if-forwarding-disabled' >/dev/null
rv=$(mgr '$cfmRelease msg=" ohne IPv6" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && ok "sw1 applied v$rv (without IPv6)" || bad "apply v$rv (without IPv6): sw1 $(stat sw1 res)"
expect 2 '[:len [/ipv6/address/find where comment~"^cfm:"]] = 0 and [:len [/ipv6/nd/find where interface~"^vlan"]] = 0 and [:len [/ipv6/dhcp-client/find where comment~"^cfm:"]] = 0 and [:len [/ipv6/firewall/filter/find where comment~"^cfm:fw6r:"]] = 0 and [:len [/ipv6/firewall/address-list/find where comment~"^cfm:"]] = 0 and [:len [/ipv6/firewall/filter/find where comment~"^cfm:fw6:"]] > 0' "sw1: IPv6 off again (addresses, RA, DHCPv6 client, address lists, fw6r removed; fw6 stays)"
}

s_14s() {
step "14s. Own DNS records (dns.rsc records, DN3.3): routers always, other devices only with their own DNS server"
# sw1 has switch,router; cm1 only manager (no DNS server until it is switched on here). Before 15: afterwards no admin
# SSH on sw1
mgr ':global e2eD19 [/file/get [/file/find name="cfm/work/dns.rsc"] contents]; /file/set [/file/find name="cfm/work/dns.rsc"] contents=($e2eD19 . ":set (\$cfmDns->\"records\") {\"nas.example\"={\"192.168.10.5\";\"fd00:10::5\"};\"alias.example\"=\"nas.example\"}\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" dnsrec" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && agentwait 2 "$rv" sw1 && ok "cm1 and sw1 applied v$rv (records)" || bad "Apply v$rv: cm1 $(stat cm1 res), sw1 $(stat sw1 res)"
expect 2 '[:len [/ip/dns/static/find where comment~"^nas#cfm:dnsrec:" and name="nas.example"]] = 2 and [:len [/ip/dns/static/find where comment~"^cfm:dnsrec:" and name="alias.example"]] = 1' "sw1: A/AAAA with name before the comment, CNAME without (TODO 118)"
expect 2 '[:len [/ip/dns/static/find where comment~"cfm:dnsrec:" and name="nas.example"]] = 2 and [/ip/dns/static/get [find where name="alias.example"] cname] = "nas.example"' "sw1 (Router): A, AAAA, CNAME"
expect 1 '[:len [/ip/dns/static/find where comment~"cfm:dnsrec:"]] = 0' "cm1 (manager without DNS server): no entries"
r 1 '/ip/dns/set allow-remote-requests=yes' >/dev/null
applied cm1 && ok "cm1 applied again (DNS server on)" || bad "cm1: $(stat cm1 res)"
expect 1 '[:len [/ip/dns/static/find where comment~"cfm:dnsrec:"]] = 3 and [:tostr [:resolve "alias.example"]] = "192.168.10.5"' "cm1 (DNS server on): entries there, CNAME resolves"
r 1 '/ip/dns/set allow-remote-requests=no' >/dev/null
applied cm1 && ok "cm1 applied again (DNS server off)" || bad "cm1: $(stat cm1 res)"
expect 1 '[:len [/ip/dns/static/find where comment~"cfm:dnsrec:"]] = 0' "cm1 (DNS server off): entries cleaned up"
mgr ':global e2eD19; /file/set [/file/find name="cfm/work/dns.rsc"] contents=$e2eD19' >/dev/null
rv=$(mgr '$cfmRelease msg=" dnsrec zurück" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && expect 2 '[:len [/ip/dns/static/find where comment~"cfm:dnsrec:"]] = 0' "sw1: records removed -> entries cleaned up" || bad "sw1 apply v$rv (back)"
agentwait 1 "$rv" cm1 || true
}

s_14t() {
step "14t. SSH host keys (DS1.5.1): sshHostKeys=pin, wrong key, rekey, vault and restore, back to off"
khfp() { r "$1" ":put [/ip/ssh/known-hosts/get [find where host=\"$2\"] fingerprint]" | tail -1 | tr -d ' =\r'; }
hkfp() { r "$1" ':put [/ip/ssh/get host-key-fingerprint]' | tail -1 | tr -d ' =\r'; }
# khfetch: fetch sw1 -> cm1 as cfm with $cfmExec from cm1 (from the admin console /tool/fetch would use the key of the
# admin, only cfm has it - TODO 35); fetches a file of the download (names of manifests are obfuscated)
khfetch() { mgr ':global cfmExec; :local c ":onerror e in={ /tool/fetch url=\"sftp://192.168.10.2/cfm/dl/vlans.rsc\" user=cfmd-sw1 dst-path=e2e-kh.txt as-value; :put FETCH-OK } do={ :put (\"FETCH-ERR \" . \$e) }; /file/remove [find where name=\"e2e-kh.txt\"]"; :put ("KF=" . ([$cfmExec ip=192.168.10.21 cmd=$c]->"output"))' | sed -n 's/^KF=//p'; }
# not set: warning that pin becomes the default (TODO 130, DS1.5.2); "off" is a decision, pin needs none
hkw() { mgr ':global e2eGk [/file/get [/file/find name="cfm/work/global.rsc"] contents]; :global cfmCheck; :local f [/file/find name="cfm/work/global.rsc"]; /file/set $f contents=($e2eGk . ":set (\$cfmG->\"sshHostKeys\") \"'"$1"'\"\n"); :local c [$cfmCheck]; /file/set $f contents=$e2eGk; :local n 0; :foreach e in=($c->"warn") do={ :if ($e ~ "^cfm-CHK248 ") do={ :set n ($n + 1) } }; :local x 0; :foreach e in=($c->"err") do={ :if ($e ~ "sshHostKeys") do={ :set x ($x + 1) } }; :put ("HK=" . $n . "/" . $x)' | tr -d '\r' | sed -n 's/^HK=//p'; }
[ "$(hkw "") $(hkw off) $(hkw pin) $(hkw nein)" = "1/0 0/0 0/0 0/1" ] && ok "\$cfmCheck: sshHostKeys not set warns (CHK248), off and pin do not, anything else is an error" || bad "CHK248: empty $(hkw ""), off $(hkw off), pin $(hkw pin), other $(hkw nein)"
mgr ':global e2eGk [/file/get [/file/find name="cfm/work/global.rsc"] contents]; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eGk . ":set (\$cfmG->\"sshHostKeys\") \"pin\"\n")' >/dev/null
out=$(mgr ':global cfmCheck; :foreach e in=([$cfmCheck]->"err") do={ :put ("ERR " . $e) }')
echo "$out" | grep -q "^ERR" && { bad "\$cfmCheck with pin"; echo "$out" | grep "^ERR" | head -3; } || ok "\$cfmCheck: pin without errors (every manager address has a host key)"
rv=$(mgr '$cfmRelease msg=" sshHostKeys pin" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && agentwait 2 "$rv" sw1 && ok "cm1 and sw1 applied v$rv (pin)" || bad "apply v$rv (pin): cm1 $(stat cm1 res), sw1 $(stat sw1 res)"
agentwait 3 "$rv" cm2 || true
sleep 15
expect 2 '([/ip/ssh/get]->"known-hosts-validation") = true and [:len [/ip/ssh/known-hosts/find where comment="cfm:kh:m" and (host="192.168.10.2" or host="192.168.10.3")]] = 2' "sw1: checks host keys, knows cm1 and cm2"
expect 1 '([/ip/ssh/get]->"known-hosts-validation") = true and [:len [/ip/ssh/known-hosts/find where comment="cfm:kh:m"]] = 2 and [:len [/ip/ssh/known-hosts/find where comment="cfm:kh:d" and host="192.168.10.21"]] = 1 and [:len [/log/find where message~"^cfm-SYS030 "]] >= 1' "cm1: managers and sw1 pinned, onboarding VLAN trusted"
[ -n "$(hkfp 1)" ] && [ "$(khfp 2 192.168.10.2)" = "$(hkfp 1)" ] && ok "sw1 has the current host key of cm1" || bad "sw1: key of cm1 $(khfp 2 192.168.10.2) != $(hkfp 1)"
[ "$(khfp 1 192.168.10.21)" = "$(hkfp 2)" ] && ok "cm1 has the current host key of sw1" || bad "cm1: key of sw1 $(khfp 1 192.168.10.21) != $(hkfp 2)"
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
waitrun sw1 "$t0"
[ "$(stat sw1 t)" != "$t0" ] && [ "$(stat sw1 res)" = ok ] && ok "push cm1 -> sw1, pull sw1 -> cm1 and status back with host key checks" || bad "push/pull with pin: $(stat sw1 res)"
mgr ':put ("SP=" . [$cfmSecretPush host=sw1])' | grep -q "SP=1" && ok "secret push with host key check" || bad "secret push with pin"
mgr ':put ("HS=" . [$cfmHostKeySave])' | grep -q "HS=2" && expect 1 '[:len [/ppp/secret/find where name="cfm:hostkey.cm1"]] = 1 and [:len [/ppp/secret/find where name="cfm:hostkey.cm2"]] = 1' "vault: private host keys of cm1 and cm2" || bad "\$cfmHostKeySave"
ssync; [ -n "$(vh 1 hostkey.cm1)" ] && [ "$(vh 3 hostkey.cm1)" = "$(vh 1 hostkey.cm1)" ] && ok "backup manager has the private host key of cm1 (DS2.3.1)" || bad "cm2: hostkey.cm1 $(vh 3 hostkey.cm1) != $(vh 1 hostkey.cm1)"
vv0=$(vver); mgr '$cfmHostKeySave' >/dev/null; [ "$(vver)" = "$vv0" ] && ok "\$cfmHostKeySave without a change: same vault version" || bad "\$cfmHostKeySave counts up without a change: $vv0 -> $(vver)"
# wrong key on sw1: SFTP to cm1 refused, $cfmTrust repairs it
r 2 '/ip/ssh/known-hosts/remove [find where host="192.168.10.2" or host="::ffff:192.168.10.2"]; /ip/ssh/known-hosts/add host=192.168.10.2 key="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKnHlTziq2QWwz0S2P2tHaqqLbnz0gWdehAafAPv5ukf" comment="cfm:kh:m"' >/dev/null
khfetch | grep -q "host key not trusted" && ok "sw1 refuses cm1 with a wrong host key" || bad "sw1 accepted a wrong host key of cm1"
mgr ':global cfmTrust; :put ("T=" . [$cfmTrust host=sw1])' | grep -q "T=1" && khfetch | grep -q "FETCH-OK" && ok "\$cfmTrust host=sw1 sets the right key again" || bad "\$cfmTrust did not repair the key"
# rekey of sw1: cm1 learns the new key at once
out=$(mgr '$cfmRekey host=sw1 sftp=yes')
echo "$out" | grep -q "$(txr ONB020 host="sw1")" && [ "$(khfp 1 192.168.10.21)" = "$(hkfp 2)" ] && ok "rekey sw1: cm1 pins the new host key" || { bad "rekey sw1 with pin: $(khfp 1 192.168.10.21) / $(hkfp 2)"; echo "$out" | tail -3; }
mgr ':global cfmExec; :put ("X=" . ([$cfmExec ip=192.168.10.21 cmd=":put e2e"]->"output"))' | grep -q "X=e2e" && ok "cm1 -> sw1 after the rekey" || bad "cm1 -> sw1 after the rekey"
# rekey of the primary itself: devices learn its new host key at once
fpo=$(hkfp 1)
out=$(mgr '$cfmRekey host=cm1 sftp=yes')
fpn=$(hkfp 1)
echo "$out" | grep -q "$(txr ONB020 host="cm1")" && [ "$fpn" != "$fpo" ] && [ "$(khfp 2 192.168.10.2)" = "$fpn" ] && [ "$(khfp 3 192.168.10.2)" = "$fpn" ] && ok "rekey cm1: sw1 and cm2 know the new host key of cm1" || { bad "rekey cm1 with pin: $fpo -> $fpn, sw1 $(khfp 2 192.168.10.2), cm2 $(khfp 3 192.168.10.2)"; echo "$out" | tail -4; }
khfetch | grep -q "FETCH-OK" && ok "sw1 pulls from cm1 after its rekey" || bad "sw1 -> cm1 after the rekey of cm1"
# replacement manager: new host key, then $cfmHostKeyRestore from the vault
mgr ':global cfmHostKeyVault; :put ("HV=" . [$cfmHostKeyVault name=cm1])' | grep -q "HV=true" || bad "vault after the rekey of cm1"
r 1 '/ip/ssh/regenerate-host-key' >/dev/null; sleep 2
khfetch | grep -q "host key not trusted" && ok "new host key on cm1 (replacement): sw1 refuses it" || bad "sw1 accepted the new host key of cm1"
out=$(mgr '$cfmHostKeyRestore')
[ "$(hkfp 1)" = "$fpn" ] && khfetch | grep -q "FETCH-OK" && ok "\$cfmHostKeyRestore: host key from the vault, sw1 pulls again" || { bad "\$cfmHostKeyRestore: $(hkfp 1) != $fpn"; echo "$out" | tail -3; }
mgr ':global cfmExec; :put ("X=" . ([$cfmExec ip=192.168.10.21 cmd=":put e2e"]->"output"))' | grep -q "X=e2e" && ok "cm1 -> sw1 after the restore (user key cfm)" || bad "cm1 -> sw1 after the restore"
expect 1 '[:len [/log/find where message~"MC4CAQ|BEGIN PRIVATE"]] = 0' "cm1: no private key in the log"
# back to off
mgr ':global e2eGk; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eGk' >/dev/null
rv=$(mgr '$cfmRelease msg=" sshHostKeys off" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && agentwait 2 "$rv" sw1 && ok "cm1 and sw1 applied v$rv (off)" || bad "apply v$rv (off): cm1 $(stat cm1 res), sw1 $(stat sw1 res)"
agentwait 3 "$rv" cm2 || true
sleep 15
expect 2 '([/ip/ssh/get]->"known-hosts-validation") != true and [:len [/ip/ssh/known-hosts/find where comment~"^cfm:kh"]] = 0' "sw1: no host key check, cfm entries removed"
expect 1 '([/ip/ssh/get]->"known-hosts-validation") != true and [:len [/ip/ssh/known-hosts/find where comment~"^cfm:kh"]] = 0' "cm1: no host key check, cfm entries removed"
}

s_15() {
step "15. Disable the factory user admin (last: no admin SSH on sw1 afterwards)"
# Answer with a mark because the ssh-exec output ends with a line break (tail -1 would be empty)
chk() { mgr ':global cfmExec; :local r [$cfmExec ip=192.168.10.21 cmd="'"$1"'"]; :put ("RES=" . ($r->"output"))' | sed -n 's/^RES=//p' | head -1; }
# wait for exactly this version (an earlier release with all=yes may reach sw1 shortly before)
rv=$(mgr ':local f [/file/find name="cfm/work/hosts/sw1.rsc"]; :local c [/file/get $f contents]; :local p [:find $c "\"keep\""]; /file/set $f contents=([:pick $c 0 $p] . "\"disable\"" . [:pick $c ($p + 6) [:len $c]]); $cfmRelease msg=" admin aus auf sw1"' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && [ "$(stat sw1 res)" = ok ] && ok "sw1 applied v$rv" || bad "sw1 Apply v$rv: $(stat sw1 res)"
a=$(chk ':put [/user/get [find name=admin] disabled]')
if [ "$a" = true ]; then ok "sw1: admin disabled"; else bad "sw1: admin still active (answer: '$a')"; diag step15; fi
a=$(chk ':put [/user/get [find name=netadmin] disabled]')
[ "$a" = false ] && ok "sw1: own user netadmin active" || bad "sw1: netadmin not active (answer: '$a')"
printf '#!/bin/sh\necho "Lab-Passw0rd!"\n' > "$LAB/askpass-netadmin"; chmod +x "$LAB/askpass-netadmin"
out=$(SSH_ASKPASS="$LAB/askpass-netadmin" SSH_ASKPASS_REQUIRE=force ssh -p $((LABPORT+10)) "${O[@]}" -o PubkeyAuthentication=no netadmin@127.0.0.1 '/system script run cfm-mgr; $cfmPush host=sw1' 2>&1 | tr -d '\r')
echo "$out" | grep -q "Push -> sw1" && ! echo "$out" | grep -q FEHLER && ok "cm1: manager commands under its own user (netadmin)" || bad "netadmin: $(echo "$out" | tail -1)"
}

s_16() {
step "16. Manager after a reboot (DM2.1.1)"
# Schedulers with start-time=startup and an interval only run after the interval (lab: mgrTick 1m) - the functions have
# to be there before that, without /system script run cfm-mgr in the session
expect 1 '[:len [/system/scheduler/find where name="cfm-mgr-boot" and interval=0s]] = 1' "cm1: Scheduler cfm-mgr-boot"
r 1 '/system/reboot' >/dev/null 2>&1
sleep 15; waitssh 1 || bad "cm1 not reachable after the reboot"
up=""; for _ in $(seq 1 20); do
  o=$(r 1 ':global cfmStatus; :put ("T=" . [:typeof $cfmStatus] . " U=" . [:tonum [/system/resource/get uptime]])' | grep -o 'T=.*' | head -1)
  case "$o" in "T=nothing"*|"") sleep 2;; *) up=${o#*U=}; break;; esac
done
[ -n "$up" ] && [ "$up" -lt 55 ] && ok "cm1: manager functions present ${up} s after the start (before the first tick)" || bad "cm1: manager functions after the start: ${o:-no answer}"
}

s_17() {
step "17. Manager modules from work/ (DM1.4, TODO 78) and lock after a rollback"
r 1 ':global e2eMs [/file/get "cfm/work/lib/mgr-show.rsc" contents]; /file/set [/file/find name="cfm/work/lib/mgr-show.rsc"] contents=($e2eMs . "\n:global cfmE2eWork do={ :return \"neu\" }\n")' >/dev/null
out=$(r 1 ':global cfmE2eWork; :set cfmE2eWork; /system script run cfm-mgr; :global cfmE2eWork; :put ("E=" . [$cfmE2eWork])')
echo "$out" | grep -q "$(txr MGR006 ld='.*mgr-show.*')" && echo "$out" | grep -qx "E=neu" && ok "cm1: cfm-mgr loads the changed module from work/lib/ and names it" || { bad "cm1: changed module from work/"; echo "$out" | tail -3; }
# Reproduce a rollback on the manager: bad = applied version, v one below it (as after watchdog or apply error)
V=$(r 1 ':local f "cfm/state.json"; :local st [:deserialize from=json [/file/get $f contents]]; :local v [:tonum ($st->"v")]; :set ($st->"bad") $v; :set ($st->"v") ($v - 1); /file/set [/file/find name=$f] contents=[:serialize to=json $st]; :put ("V=" . $v)' | grep -o 'V=[0-9]*' | cut -d= -f2)
out=$(r 1 ':global cfmE2eWork; :set cfmE2eWork; /system script run cfm-mgr; :global cfmE2eWork; :global cfmMgrRb; :put ("T=" . [:typeof $cfmE2eWork] . " RB=" . $cfmMgrRb)')
echo "$out" | grep -q "$(txr MGR003 mgrRb="$V")" && echo "$out" | grep -qx "T=nothing RB=$V" && ok "cm1: after a rollback (v$V) the installed code applies, work/lib/ stays unused" || { bad "cm1: lock after rollback"; echo "$out" | tail -3; }
r 1 ':global e2eMs; /file/set [/file/find name="cfm/work/lib/mgr-show.rsc"] contents=$e2eMs' >/dev/null
out=$(mgr '$cfmRelease msg=" e2e Rollback-Flag" all=yes')
N=$(echo "$out" | grep "$(txr MGR048)" | grep -o 'Release v[0-9]*' | grep -o '[0-9][0-9]*')
echo "$out" | grep -q "$(tx MGR016 rb=$V | cut -c1-30)" && [ -n "$N" ] && ok "release with rollback flag: warning, runs anyway (v$N)" || { bad "release with rollback flag"; echo "$out" | tail -4; }
[ -n "$N" ] && agentwait 1 "$N" cm1 && ok "cm1 applied v$N" || bad "cm1 Apply v${N:-?}"
out=$(r 1 '/system script run cfm-mgr; :global cfmMgrWork; :global cfmMgrRb; :put ("W=" . [:len $cfmMgrWork] . " RB=[" . $cfmMgrRb . "]")')
echo "$out" | grep -qx 'W=0 RB=\[\]' && ! echo "$out" | grep -q "$(txr MGR003)" && ok "cm1: flag off after the apply, installed modules equal work/lib/ (nothing loaded twice)" || { bad "cm1: loader after the apply"; echo "$out" | tail -3; }
}

s_18() {
step "18. Port blocked by BPDU guard (TODO 100) and fleet state (TODO 99)"
# cm1/ether2 as access (edge, BPDU guard): sw1 behind it speaks RSTP, RouterOS blocks the port. Last, because sw1 cannot
# be reached afterwards until it is set back
mgr ':global e2eH18 [/file/get [/file/find name="cfm/work/hosts/cm1.rsc"] contents]; /file/set [/file/find name="cfm/work/hosts/cm1.rsc"] contents=($e2eH18 . ":set (\$cfmHost->\"ports\"->\"ether2\") \"access:10\"\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" BPDU-Guard" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 applied v$rv (ether2 access)" || bad "cm1 Apply v$rv"
agentwait 3 "$rv" cm2 || true   # otherwise its apply changes cfm-fleet in the middle of the check below
for _ in $(seq 1 20); do r 1 ':put [/interface/bridge/port/get [find interface=ether2] about]' | grep -q "BPDU guard" && break; sleep 3; done
expect 1 '[/interface/bridge/port/get [find interface=ether2] inactive] and [/interface/bridge/port/get [find interface=ether2] about] ~ "BPDU guard"' "cm1/ether2: blocked by BPDU guard (RouterOS)"
r 1 '/system script run cfm-agent' >/dev/null
for _ in $(seq 1 20); do [ "$(statw cm1 bpdu)" = ether2 ] && break; sleep 2; done
[ "$(stat cm1 bpdu)" = ether2 ] && ok "cm1: agent reports bpdu=ether2 in the status" || bad "cm1: bpdu in the status: '$(stat cm1 bpdu)'"
out=$(mgr '$cfmStatus')
echo "$out" | grep -q "^cm1 .*BPDU!" && echo "$out" | grep -q "^$(tx MGR030 x="cm1: ether2" | cut -c1-30)" && ok "\$cfmStatus: BPDU! in the table, warning below" || { bad "\$cfmStatus without BPDU warning"; echo "$out" | tail -4; }
mgr ':global cfmNotifyTick; $cfmNotifyTick' >/dev/null
out=$(r 1 ':put [/system/script/get cfm-fleet source]')
echo "$out" | grep -q '"key":"bpdu:cm1","text":"'"$(txr NTF017 bpdu=ether2)" && ok "cfm-fleet: message bpdu:cm1 (TODO 99/100)" || { bad "cfm-fleet without bpdu:cm1"; echo "$out" | tail -2; }
s1=$(r 1 ':put [/system/script/get cfm-fleet source]' | md5sum); mgr ':global cfmNotifyTick; $cfmNotifyTick' >/dev/null
[ "$(r 1 ':put [/system/script/get cfm-fleet source]' | md5sum)" = "$s1" ] && ok "cfm-fleet: not rewritten without a change" || bad "cfm-fleet changes without a reason"
# back: trunk, port off and on once (RouterOS does not release it otherwise)
mgr ':global e2eH18; /file/set [/file/find name="cfm/work/hosts/cm1.rsc"] contents=$e2eH18' >/dev/null
rv=$(mgr '$cfmRelease msg=" BPDU-Guard zurück" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 || bad "cm1 apply v$rv (back)"
r 1 '/interface/bridge/port/disable [find interface=ether2]; :delay 1s; /interface/bridge/port/enable [find interface=ether2]' >/dev/null
for _ in $(seq 1 20); do r 1 ':put [/ping 192.168.10.21 count=1]' | tail -1 | grep -qx 1 && break; sleep 3; done
r 1 '/system script run cfm-agent' >/dev/null
for _ in $(seq 1 20); do [ -z "$(statw cm1 bpdu)" ] && break; sleep 2; done
[ -z "$(stat cm1 bpdu)" ] && r 1 ':put [/ping 192.168.10.21 count=2]' | tail -1 | grep -q '[12]' && ok "cm1/ether2 free again: no bpdu in the status, sw1 reachable" || bad "cm1/ether2 after resetting: bpdu='$(stat cm1 bpdu)'"
}

s_19() {
step "19. RAM disk (DG4.7.1), dry reapply (DG2.3.2), mirror by index (DM3.4), one release at a time (DM2.5)"
expect 2 '[:len [/disk/find where slot="cfm-ram"]] = 1 and [:len [/file/find where name="cfm-ram/out/status.json"]] = 1 and [:len [/file/find where name~"^cfm/(out|pl)(/|\$)|^cfm/[^/]+\\.mf\$"]] = 0' "sw1: manifest, status and export on the RAM disk, none of it under cfm/"
# Run without a change: writes (almost) nothing to the disk; on the manager the storage state/ stays untouched if only
# the time is new
mgr '$cfmPush host=sw1' >/dev/null; sleep 5
m0=$(r 1 ':put [:tostr [/file/get cfm/state/sw1/status.dat last-modified]]' | tail -1); t0=$(stat sw1 seen); w0=$(r 2 ':put [/system/resource/get write-sect-since-reboot]' | tail -1)
sleep 2; mgr '$cfmPush host=sw1' >/dev/null; for _ in $(seq 1 20); do [ "$(statw sw1 seen)" != "$t0" ] && break; sleep 1; done
w1=$(r 2 ':put [/system/resource/get write-sect-since-reboot]' | tail -1); m1=$(r 1 ':put [:tostr [/file/get cfm/state/sw1/status.dat last-modified]]' | tail -1)
[ "$(stat sw1 seen)" != "$t0" ] && [ $((w1 - w0)) -lt 300 ] && ok "sw1: run without a change writes $((w1 - w0)) sectors" || bad "sw1: run without a change: seen $t0 -> $(stat sw1 seen), $((w1 - w0)) sectors"
[ -n "$m0" ] && [ "$m0" = "$m1" ] && ok "cm1: state/sw1/status.dat not rewritten for a new time only" || bad "cm1: status.dat $m0 -> $m1"
# reapply due (t in the state reset): without a deviation only a dry run, the backup stays
old() { r 2 ':local s [:deserialize from=json [/file/get cfm/state.json contents]]; :set ($s->"t") 1; /file/set cfm/state.json contents=[:serialize to=json $s]' >/dev/null; }
b0=$(r 2 ':put [:tostr [/file/get cfm/pre.backup last-modified]]' | tail -1); n0=$(r 2 ':put [:len [/log/find where message~"^cfm-APL081 "]]' | tail -1)
sleep 2; old; mgr '$cfmPush host=sw1' >/dev/null; waitfor 2 "[:len [/log/find where message~\"^cfm-APL081 \"]] > $n0" 60
[ "$(r 2 ':put [:tostr [/file/get cfm/pre.backup last-modified]]' | tail -1)" = "$b0" ] && expect 2 "[:len [/log/find where message~\"^cfm-APL081 \"]] = $((n0 + 1))" "sw1: due reapply without a deviation only as a dry run, no new backup (APL081)" || bad "sw1: due reapply took a backup or did not run"
# with a deviation: the real apply undoes the manual change
r 2 '/system/identity/set name=e2e-hand' >/dev/null; old; mgr '$cfmPush host=sw1' >/dev/null
waitfor 2 '[/system/identity/get name] = "sw1"' 60 && ok "sw1: due reapply with a deviation applies (name back)" || bad "sw1: deviation not corrected: $(r 2 ':put [/system/identity/get name]' | tail -1)"
# Mirror: twice in a row, the second one fetches nothing; a new key comes along right away
mirror >/dev/null
# up to three times: if a device reports a new state in between, the mirror rightly fetches its files
for _ in 1 2 3; do
  f0=$(r 3 ':put [:len [/log/find where topics~"fetch" and message~"FINISHED"]]' | tail -1); mirror >/dev/null
  f1=$(r 3 ':put [:len [/log/find where topics~"fetch" and message~"FINISHED"]]' | tail -1)
  [ $((f1 - f0)) -le 2 ] && break
done
[ $((f1 - f0)) -le 2 ] && ok "cm2: mirror without changes fetches the index only ($((f1 - f0)) downloads)" || bad "cm2: mirror without changes: $((f1 - f0)) downloads"
# Clear the lock of a release aborted with Ctrl-C by hand (admin guide 8.2)
out=$(mgr ':global cfmRelBusy; :global cfmRelLock; :set cfmRelBusy [:tonsec [:timestamp]]; :set cfmRelBusy; :local l [$cfmRelLock]; :put ("L=" . ($l > 0)); $cfmRelLock free=$l' | tail -1)
[ "$out" = "L=true" ] && ok "cm1: release lock cleared by hand" || bad "release lock by hand: $out"
# two releases at once: one after the other, every version once
v0=$(mgr ':global cfmRings; :put ([$cfmRings]->"latest")' | tail -1)
mgr ':execute script="/system script run cfm-mgr; :global cfmRelease; \$cfmRelease msg=\" e2e-A\""; :delay 300ms; :global cfmRelease; $cfmRelease msg=" e2e-B"' >/dev/null
for _ in $(seq 1 60); do [ "$(mgr ':global cfmRings; :put ([$cfmRings]->"latest")' | tail -1)" = $((v0 + 2)) ] && break; sleep 2; done
out=$(mgr ":foreach v in={$((v0 + 1));$((v0 + 2))} do={ :put (\"M=\" . ([:deserialize from=json [/file/get (\"cfm/archive/v\" . \$v . \"/index.dat\") contents]]->\"msg\")) }")
echo "$out" | grep -q "e2e-A" && echo "$out" | grep -q "e2e-B" && ok "cm1: two releases at the same time -> v$((v0 + 1)) and v$((v0 + 2)), none lost" || { bad "two releases at the same time"; echo "$out" | tail -3; }
}

s_20() {
step "20. Emergency kit (tools/rescue-kit.py): sw1 without a configuration, back through the console"
local k="$LAB/kit" v0 h0 o
rm -rf "$k"; SFTP_OPTS="-i $LAB/lab_key ${O[*]}" CFM_LANG=$LANGX python3 "$ROOT/tools/rescue-kit.py" --manager admin@127.0.0.1 --port $((LABPORT+10)) --out "$k" >"$LAB/kit.log" 2>&1
[ -s "$k/sw1.rsc" ] && [ -s "$k/cm1.rsc" ] && [ -s "$k/cm2.rsc" ] && [ -s "$k/index.html" ] && ok "kit from state/ on cm1: page and three scripts" || { bad "kit incomplete"; cat "$LAB/kit.log"; }
# commands from the page as somebody would copy them; $1 = device, $2 = which block of its section
kitcmd() { python3 - "$k/index.html" "$1" "$2" <<'PY'
import html, re, sys
t = open(sys.argv[1], encoding="utf-8").read()
sec = t[t.index('<section class="dev" id="%s">' % sys.argv[2]):]
print(html.unescape(re.findall(r"<pre id=[^>]*>(.*?)</pre>", sec[:sec.index("</section>")], re.S)[int(sys.argv[3])]))
PY
}
shape() { r 2 ':foreach i in=[/interface/bridge/port/find] do={ :put ([/interface/bridge/port/get $i interface] . " " . [/interface/bridge/port/get $i pvid] . " " . [/interface/bridge/port/get $i frame-types]) }; :foreach i in=[/interface/bridge/vlan/find where !dynamic] do={ :put ([:tostr [/interface/bridge/vlan/get $i vlan-ids]] . " " . [:tostr [/interface/bridge/vlan/get $i tagged]]) }; :put [/interface/bridge/get bridge vlan-filtering]' | sort; }
wipe() { timeout 20 ./lab.sh ssh 2 '/system/reset-configuration no-defaults=yes skip-backup=yes' >/dev/null 2>&1; sleep 15; }
back() { waitfor 1 "[/ping 192.168.10.21 count=2] = 2" "${1:-120}"; }
echo "put $k/sw1.rsc cfm/rescue.rsc" | put 2
out=$(r 2 '/import cfm/rescue.rsc'); echo "$out" | grep -q "$(txr TRK012)" && ok "running device: script stops without a change" || { bad "script on a running device"; echo "$out" | tail -3; }
v0=$(stat sw1 v); h0=$(shape); wipe
python3 console.py "$LAB/vm2.serial" < "$k/sw1.rsc" > "$LAB/kit-console.txt"
grep -q "^$(txr TRK013) sw1, " "$LAB/kit-console.txt" && ok "script pasted into the serial console" || { bad "serial console"; tail -20 "$LAB/kit-console.txt"; }
back && ok "cm1 reaches sw1 again" || bad "sw1 not reachable after the script"
o=$(shape); [ "$o" = "$h0" ] && ok "ports and VLANs as before" || { bad "ports and VLANs differ"; diff <(echo "$h0") <(echo "$o"); }
expect 2 '[:len [/file/find where name="cfm/pre.backup" or name="cfm/rescue.rsc"]] = 2' "files of sw1 have survived the reset"
r 1 "$(kitcmd sw1 1)" > "$LAB/kit-restore.txt"; sleep 20
waitfor 2 '[:len [/system/scheduler/find where name="cfm-agent"]] = 1' 120 && ok "backup loaded from the manager, the key stays in the vault" || { bad "backup not loaded"; cat "$LAB/kit-restore.txt"; }
back; mgr "$(kitcmd sw1 2)" >/dev/null; waitfor 2 "[:len [/log/find where message~\"^cfm-APL070:$v0 \"]] > 0" 180 && [ "$(statw sw1 v)" = "$v0" ] && [ "$(stat sw1 res)" = ok ] && ok "last version v$v0 applied again" || bad "sw1: v$(stat sw1 v) $(stat sw1 res)"
# without a backup: file on the device, then adopt again
r 2 '/file/remove cfm/pre.backup' >/dev/null
out=$(r 1 "$(kitcmd sw1 1)"); echo "$out" | grep -q "$(txr TRK016)" && ok "without a backup: clear message, nothing changed" || bad "without a backup: $(echo "$out" | tail -1)"
# here without the line for the RAM disk: the agent has to cope with the empty shell cfm-ram by itself (TODO 137)
grep -v 'slot=cfm-ram' "$k/sw1.rsc" > "$LAB/kit-noram.rsc"; echo "put $LAB/kit-noram.rsc cfm/rescue.rsc" | put 2
wipe
printf '/import cfm/rescue.rsc\n' | python3 console.py "$LAB/vm2.serial" | grep -q "^$(txr TRK013) sw1, " && back && ok "one line at the console: script from the device" || bad "import at the console"
expect 2 '[:tostr [/file/get "cfm-ram" type]] = "disk" and [:len [/disk/find]] = 0' "cfm-ram is only the shell of the RAM disk"
mgr '$cfmEnroll name=sw1 ip=192.168.10.21' | grep -q "Enrolled" && ok "adopted again under the same name" || bad "Enroll sw1"
# its state file survived and says v$v0 is applied - $cfmEnroll makes the device forget that, no force needed (TODO 137)
waitfor 2 "[:len [/log/find where message~\"^cfm-APL070:$v0 \"]] > 0" 240 && [ "$(statw sw1 res)" = ok ] && expect 2 '[:len [/ip/firewall/filter/find]] > 5 and [:len [/ip/route/find where comment="cfm:rt:default"]] < 2' "everything of cfm back (v$v0)" || bad "sw1 after enroll: v$(stat sw1 v) $(stat sw1 res)"
o=$(shape); [ "$o" = "$h0" ] && ok "ports and VLANs as before (adopted)" || { bad "ports and VLANs differ (adopted)"; diff <(echo "$h0") <(echo "$o"); }
# the only manager without a configuration: back with its own vault backup, the password is asked for at the console
mgr '$cfmVaultBackup' >/dev/null
timeout 20 ./lab.sh ssh 1 '/system/reset-configuration no-defaults=yes skip-backup=yes' >/dev/null 2>&1; sleep 15; waitssh 1
r 1 "$(kitcmd cm1 3 | head -1)" >/dev/null; r 1 "$(kitcmd cm1 3 | tail -1) password=vault-lab-pw" | tail -1; sleep 20; waitssh 1
waitfor 1 '[:len [/system/script/find where name~"^cfm-mgr-"]] > 10' 60 && [ "$(mgr ':global cfmVaultGet; :put [$cfmVaultGet "vaultpw"]' | tail -1)" = vault-lab-pw ] && ok "cm1 restored from its own vault backup" || bad "cm1 not restored from the vault backup"
mgr "$(kitcmd cm1 2)" >/dev/null; sleep 5; waitfor 1 '[:len [/system/script/job/find where script="cfm-agent"]] = 0' 120
[ "$(statw cm1 res)" = ok ] && [ "$(statw sw1 res)" = ok ] && [ "$(statw cm2 res)" = ok ] && ok "cm1 collects the status of all devices again" || bad "status after the restore: cm1 $(stat cm1 res), sw1 $(stat sw1 res), cm2 $(stat cm2 res)"
# after Netinstall its files are gone as well: copy of cfm/ from before (scp -r as in the kit), then the vault backup
local c="$LAB/kit-copy" hk n
cpy() { printf '#!/bin/sh\necho ""\n' > "$LAB/askpass"; SSH_ASKPASS="$LAB/askpass" SSH_ASKPASS_REQUIRE=force timeout 120 scp -q -r "${O[@]}" -i "$LAB/lab_key" -P $((LABPORT+10)) "$@"; }
hkey() { ssh-keyscan -t ed25519 -p $((LABPORT+10)) 127.0.0.1 2>/dev/null | cut -d' ' -f3; }
rm -rf "$c"; mkdir -p "$c"; mgr '$cfmVaultBackup' >/dev/null; v0=$(mgr ':global cfmRings; :put ([$cfmRings]->"latest")' | tail -1); hk=$(hkey)
cpy admin@127.0.0.1:cfm "$c/" && [ -s "$c/cfm/meta/rings.dat" ] && [ -s "$c/cfm/vault/cm1-vault.bak" ] && ok "copy of cfm/ on the PC ($(find "$c" -type f | wc -l) files)" || bad "copy of cfm/ incomplete"
timeout 20 ./lab.sh ssh 1 '/system/reset-configuration no-defaults=yes skip-backup=yes' >/dev/null 2>&1; sleep 15; waitssh 1
r 1 '/file/remove [find where name~"^cfm"]; :delay 1s' >/dev/null; expect 1 '[:len [/file/find where name~"^cfm" and name!="cfm-ram"]] = 0 and [:len [/file/find where name~"^cfm-ram/"]] = 0 and [:len [/system/script/find]] = 0' "cm1 like after Netinstall: no configuration, no files (only the empty shell cfm-ram stays, RouterOS does not remove it)"
cpy "$c/cfm" admin@127.0.0.1: && ok "copy back on cm1 as admin without a password" || bad "copy not back on cm1"
r 1 "$(kitcmd cm1 3 | head -1)" >/dev/null; r 1 "$(kitcmd cm1 3 | tail -1) password=vault-lab-pw" | tail -1; sleep 20; waitssh 1
waitfor 1 '[:len [/system/script/find where name~"^cfm-mgr-"]] > 10' 60; mgr "$(kitcmd cm1 2)" >/dev/null; sleep 5; waitfor 1 '[:len [/system/script/job/find where script="cfm-agent"]] = 0' 120
[ "$(statw cm1 res)" = ok ] && [ "$(statw sw1 res)" = ok ] && [ "$(statw cm2 res)" = ok ] && [ "$(hkey)" = "$hk" ] && ok "cm1 is back with its data and the same host key" || bad "after Netinstall: cm1 $(stat cm1 res), sw1 $(stat sw1 res), cm2 $(stat cm2 res), host key $([ "$(hkey)" = "$hk" ] && echo same || echo different)"
n=$(mgr '$cfmRelease msg=" kit" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
[ "$n" = $((v0 + 1)) ] && for _ in $(seq 1 40); do [ "$(statw sw1 v)" = "$n" ] && break; sleep 3; done; [ "$(stat sw1 v)" = "$n" ] && [ "$(stat sw1 res)" = ok ] && ok "next release goes on with v$n, sw1 applies it" || bad "release after Netinstall: v$n instead of v$((v0 + 1)), sw1 v$(stat sw1 v) $(stat sw1 res)"
}

s_21() {
step "21. Git host (DS2.4): the manager calls cfm-git-sync over SSH, it fetches the state, commits and pushes"
local g="$LAB/git" gp=$((LABPORT + 91)) S="$ROOT/tools/git-host/cfm-git-sync" sd n v v0 t w b0 out
sd=$(command -v sshd || echo /usr/sbin/sshd); [ -x "$sd" ] || { echo "  (skipped: no sshd on this computer)"; return; }
gsshd() { "$sd" -f "$g/sshd_config" -E "$g/sshd.log"; }
gstop() { [ -f "$g/sshd.pid" ] && kill "$(cat "$g/sshd.pid")" 2>/dev/null; rm -f "$g/sshd.pid"; }
glog() { r 1 ':foreach l in=[/log/find where message~"^cfm-MGR00[78] "] do={ :put [/log/get $l message] }'; }   # MGR007 answer, MGR008 failed
gwait() { local e=$((SECONDS + ${2:-40})); while [ $SECONDS -lt $e ]; do glog | grep -qE "$1" && return 0; sleep 1; done; return 1; }
gwarn() { glog | grep -c '^cfm-MGR008 '; }
gcom() { local e=$((SECONDS + ${2:-150})); while [ $SECONDS -lt $e ]; do git -C "$g/remote.git" log --format=%s main 2>/dev/null | grep -q "^cfm: $1" && return 0; sleep 1; done; return 1; }
gset() { mgr ':global e2eGg; :if ([:typeof $e2eGg] != "str") do={ :set e2eGg [/file/get [/file/find name="cfm/work/global.rsc"] contents] }; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eGg . "'"$1"'")' >/dev/null; }
gcheck() { mgr ':global cfmCheck; :local c [$cfmCheck]; :foreach e in=($c->"err") do={ :put ("ERR " . $e) }; :foreach e in=($c->"warn") do={ :put ("WARN " . $e) }' | grep -E '^(ERR|WARN) '; }
gstop; rm -rf "$g"; mkdir -p "$g"; ssh-keygen -q -t ed25519 -N "" -f "$g/host"; ssh-keygen -q -t ed25519 -N "" -f "$g/id"; git init -q --bare -b main "$g/remote.git"
printf 'Port %s\nListenAddress 127.0.0.1\nHostKey %s/host\nAuthorizedKeysFile %s/authorized_keys\nPasswordAuthentication no\nKbdInteractiveAuthentication no\nUsePAM no\nStrictModes no\nPidFile %s/sshd.pid\n' "$gp" "$g" "$g" "$g" > "$g/sshd_config"
printf 'MGR_HOSTS="127.0.0.1"\nMGR_PORT=%s\nREPO=%s/repo\nSSH_KEY=%s/id\nSSH_OPTS="%s"\nGIT_REMOTE=%s/remote.git\nCFM_LANG=%s\n' $((LABPORT + 10)) "$g" "$g" "-o UserKnownHostsFile=$g/known_hosts -o StrictHostKeyChecking=yes" "$g" "$LANGX" > "$g/conf"
# set up as in the head of cfm-git-sync: key line from the manager, read user on the manager
# the key the manager logs in with is its host key (DS1.4): the same line serves known_hosts of the Git host
n=$(mgr ':global cfmHostKey; :put [$cfmHostKey name=cm1]' | grep '^ssh-ed25519 ')
echo "[127.0.0.1]:$((LABPORT + 10)) $n" > "$g/known_hosts"
echo "command=\"echo \\\"\$SSH_ORIGINAL_COMMAND\\\" >> $g/events; env CFM_GIT_CONF=$g/conf $S\",no-pty,no-port-forwarding,no-agent-forwarding $n cfm-manager" > "$g/authorized_keys"
ssh-keygen -lf "$g/authorized_keys" >/dev/null 2>&1 && [ -n "$n" ] && ok "key line for authorized_keys from the manager" || bad "\$cfmHostKey: $n"
echo "put $g/id.pub e2e-git.pub" | put 1
r 1 '/user/add name=cfm-git group=cfm-dev password=[:rndstr length=40] comment="cfm-sys:git"; /user/ssh-keys/import user=cfm-git public-key-file=e2e-git.pub' >/dev/null
gsshd; sleep 1
gset ':set (\$cfmG->\"hook\") {\"host\"=\"10.0.2.101\";\"user\"=\"'"$USER"'\"}\n'
out=$(gcheck); echo "$out" | grep -q '^ERR' && { bad "\$cfmCheck with hook"; echo "$out" | head -3; } || ok "\$cfmCheck: hook without errors"
t=$SECONDS; v=$(mgr '$cfmRelease msg=" git host" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9); t=$((SECONDS - t))
gwait "^cfm-MGR007 .*release: OK " && ok "release v$v: the Git host has answered ($t s for \$cfmRelease)" || { bad "hook release"; glog | tail -3; tail -3 "$g/sshd.log"; }
# SFTP from a CHR is slow: the first run takes longer than the manager waits and goes on in the background
gcom "release v$v -" && ok "commit pushed to the remote" || bad "remote: $(git -C "$g/remote.git" log --oneline --all 2>&1 | head -3)"
git -C "$g/remote.git" show main:work/global.rsc 2>/dev/null | grep -q '10.0.2.101' && [ -n "$(git -C "$g/remote.git" ls-tree -r --name-only main -- "archive/v$v" meta/inventory.rsc meta/keys state | sed 's#/.*##' | sort -u | paste -sd ' ' | grep -x 'archive meta state')" ] && ok "site data, archive, inventory and device exports are in the repo" || bad "contents: $(git -C "$g/remote.git" ls-tree --name-only main | paste -sd ' ')"
[ -z "$(git -C "$g/remote.git" ls-tree -r --name-only main | grep -E '^(live|plan|pkg)/')" ] && ok "no derived files (live/, plan/, pkg/) in the repo" || bad "derived files in the repo"
# further events: vault backup, new device exports, promote and rollback
# gev <command> <event> '<check>' [seconds]: the command brings this call to the Git host, and after that the check is true (a
# run that is going on already may take the new state along, so there is not always a commit with this name)
gev() { local n0 e; n0=$(wc -l < "$g/events"); mgr "$1" >/dev/null; e=$((SECONDS + ${4:-150})); while [ $SECONDS -lt $e ]; do tail -n +$((n0 + 1)) "$g/events" | grep -q "^$2" && eval "$3" && return 0; sleep 1; done; return 1; }
gsee() { echo "calls: $(tail -4 "$g/events" | paste -sd'|')  commits: $(git -C "$g/remote.git" log -4 --format=%s main | paste -sd'|')"; }
blob() { git -C "$g/remote.git" rev-parse "main:$1" 2>/dev/null; }
b0=$(blob vault)
gev '$cfmVaultBackup' "vault " '[ -n "$(blob vault)" ] && [ "$(blob vault)" != "$b0" ]' && ok "event vault: encrypted backup committed" || bad "event vault: $(gsee)"
[ -d "$g/repo/archive/v$v" ] && [ ! -e "$g/repo.err" ] && ok "released versions kept in the repo, no error left behind" || bad "repo after the second run: $(cat "$g/repo.err" 2>&1)"
v0=$v; mgr '$cfmRelease msg=" git ring0"' >/dev/null; v=$(mgr ':global cfmRings; :put ([$cfmRings]->"latest")' | tail -1 | tr -dc 0-9)
gev '$cfmPromote ring=1' "promote v$v ring1" 'git -C "$g/remote.git" show main:meta/rings.dat | grep -qE "\"r1\":\"?v?$v[,\"}]"' && ok "event promote: ring 1 on v$v" || bad "event promote: $(gsee)"
gev '$cfmRollback ver='"$v0"' all=yes' "rollback v$((v + 1)) from-v$v0" '[ -n "$(blob "archive/v$((v + 1))/index.dat")" ]' && ok "event rollback to v$v0: v$((v + 1)) is in the repo" || bad "event rollback: $(gsee)"
v=$((v + 1)); agentwait 1 "$v" cm1 && agentwait 2 "$v" sw1 && ok "cm1 and sw1 applied v$v" || bad "apply v$v: cm1 $(stat cm1 res), sw1 $(stat sw1 res)"
expect 1 '[:len [/user/find where name="cfm-git" and group="cfm-dev"]] = 1 and [:len [/user/ssh-keys/find where user="cfm-git"]] = 1' "cm1: read user cfm-git survives the apply"
# Git host switched off: release goes on, warning in the log
gstop; sleep 1; w=$(gwarn); t=$SECONDS; n=$(mgr '$cfmRelease msg=" without git host" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9); t=$((SECONDS - t))
[ "$n" = $((v + 1)) ] && [ "$(gwarn)" = $((w + 1)) ] && ok "Git host off: release v$n all the same, warning in the log ($t s)" || { bad "release without the Git host: v$n"; glog | tail -2; }
gsshd; sleep 1
# host keys pinned: wrong key of the Git host refused, right one accepted (DS1.5.1)
gset ':set (\$cfmG->\"sshHostKeys\") \"pin\"\n:set (\$cfmG->\"hook\") {\"host\"=\"10.0.2.101\";\"user\"=\"'"$USER"'\"}\n'
gcheck | grep -q '^WARN cfm-CHK243 ' && ok "\$cfmCheck: pin without hook.hostKey reported" || bad "pin without hook.hostKey: $(gcheck | head -2)"
hkey21() { gset ':set (\$cfmG->\"sshHostKeys\") \"pin\"\n:set (\$cfmG->\"hook\") {\"host\"=\"10.0.2.101\";\"user\"=\"'"$USER"'\";\"hostKey\"=\"'"$1"'\"}\n'; }
hkey21 "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKnHlTziq2QWwz0S2P2tHaqqLbnz0gWdehAafAPv5ukf"
n=$(mgr '$cfmRelease msg=" pin, wrong key" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9); agentwait 1 "$n" cm1; agentwait 2 "$n" sw1; sleep 5
w=$(gwarn); gev '$cfmVaultBackup' "vault " true 10 && bad "wrong host key of the Git host accepted" || { [ "$(gwarn)" -gt "$w" ] && ok "wrong host key of the Git host refused" || { bad "wrong host key: no warning"; glog | tail -2; }; }
hkey21 "$(cut -d' ' -f1,2 "$g/host.pub")"
n=$(mgr '$cfmRelease msg=" pin, right key" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
grep -q "^release v$n " "$g/events" && ok "right host key: counts for this very release" || { bad "release v$n with the right host key"; glog | tail -2; }
agentwait 1 "$n" cm1; agentwait 2 "$n" sw1; sleep 5
echo "WAIT=50" >> "$g/conf"   # now without a background run: enough for the few files that have changed
b0=$(blob vault); gev '$cfmVaultBackup' "vault " '[ "$(blob vault)" != "$b0" ]' && ok "right host key: event arrives with pin" || { bad "pin with the right host key: $(gsee)"; glog | tail -2; }
gwait "^cfm-MGR007 .*vault: OK [0-9a-f]{7,} vault" 5 && ok "run within the waiting time: answer with the commit" || { bad "no answer with a commit"; glog | tail -4; }
# back
mgr ':global e2eGg; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eGg' >/dev/null
n=$(mgr '$cfmRelease msg=" git host off" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9); agentwait 1 "$n" cm1 && agentwait 2 "$n" sw1 || bad "apply v$n: cm1 $(stat cm1 res), sw1 $(stat sw1 res)"
r 1 '/user/remove [find where name="cfm-git"]' >/dev/null; gstop
}

s_22() {
step "22. RouterOS update of the manager itself (DV1.8): the packages of its running version go when space gets tight"
local cur S so f k st n p="cfm/pkg/7.24.5/routeros-7.24.5.npk" op
cur=$(r 1 ':put [/system/resource/get version]' | head -1 | cut -d' ' -f1); op="cfm/pkg/$cur/routeros-$cur.npk"
has() { expect 1 "[:len [/file/find where name=\"$1\"]] = $2" "$3"; }
ups() { mgr ':onerror e in={ $cfmUpgrade ver=7.24.5 host=cm1 '"$1"' } do={ :put ("ERR " . $e) }'; }
# fake packages (only the NPK signature is right): the new one 16 MB, the old one so large that 15 MB would stay free
S=$((16 * 1048576)); npk() { { printf '\x1e\xf1\xd0\xba'; head -c $(($1 - 4)) /dev/zero; } > "$LAB/npk"; echo "put $LAB/npk $2" | put 1; }
r 1 ':foreach d in={"cfm/pkg/7.24.5";"cfm/pkg/'"$cur"'"} do={ :onerror e in={ /file/add name=$d type=directory } do={} }' >/dev/null
f=$(r 1 ':put [/system/resource/get free-hdd-space]' | tail -1 | tr -dc 0-9); so=$((f - 2 * S - 15 * 1048576))
[ "$so" -gt 1048576 ] || { bad "lab disk too full for the test: $f bytes free"; return; }
npk "$S" "$p"; ups check=yes > "$LAB/ups0.txt"
grep "^cm1 " "$LAB/ups0.txt" | grep -q ' ok$' && ! grep -q "$(txr "ROS048|ROS049" name=cm1)" "$LAB/ups0.txt" && ok "enough space: no word about old packages" || { bad "check with enough space"; cat "$LAB/ups0.txt"; }
npk "$so" "$op"
ups check=yes > "$LAB/ups1.txt"; grep -q "$(txr ROS049 name=cm1 ver="$cur" by='.*')" "$LAB/ups1.txt" && ok "tight, but another device still runs $cur: packages stay, note" || { bad "note on a device with the old version"; cat "$LAB/ups1.txt"; }
# the other devices are on the new version already (reported version set for a moment)
k=':global cfmRead; :global cfmJson; :global cfmWrite; :foreach h in={"sw1";"cm2"} do={ :local f ("cfm-ram/state/" . $h . "/status.dat"); :local s [$cfmJson $f]; :set ($s->"ros") "7.24.5 (stable)"; $cfmWrite $f [:serialize to=json $s] }; '
mgr "$k"'$cfmUpgrade ver=7.24.5 host=cm1 check=yes' > "$LAB/ups2.txt"
grep -q "$(txr ROS048 name=cm1 ver="$cur" del='.*')" "$LAB/ups2.txt" && grep "^cm1 " "$LAB/ups2.txt" | grep -q ' ok$' && ok "check=yes announces the deletion" || { bad "announcement"; cat "$LAB/ups2.txt"; }
has "$op" 1 "check=yes leaves the packages in place"
st=$(date -d "$(r 1 ':put ([/system/clock/get date] . " " . [/system/clock/get time])' | head -1) 1 hour" '+%Y-%m-%d %H:%M')
mgr "$k"'$cfmUpgrade ver=7.24.5 host=cm1 at="'"$st"'"' > "$LAB/ups3.txt"
grep -q "$(txr ROS047 name=cm1 ver="$cur" del='.*')" "$LAB/ups3.txt" && grep -q "$(txr ROS032 name=cm1 how=downgrade ver=7.24.5 w="am $st")" "$LAB/ups3.txt" && ok "order: old packages deleted first, order placed" || { bad "order with little space"; cat "$LAB/ups3.txt"; }
has "$op" 0 "packages of $cur are gone"; has "$p" 1 "packages of the new version are there"
expect 1 '[:len [/log/find where message~"^cfm-ROS047 "]] = 1' "deletion is in the log"
waitfor 1 '[:len [/file/find where name="routeros-7.24.5.npk"]] = 1 and [:len [/system/scheduler/find where name="cfm-upgrade"]] = 1' 240 && ok "agent of cm1 has loaded the package, reboot planned" || bad "agent of cm1: $(stat cm1 upg)"
n=$(r 1 ':put [/system/resource/get free-hdd-space]' | tail -1 | tr -dc 0-9); [ "$n" -gt 20971520 ] && ok "more than 20 MB free before the reboot ($((n / 1048576)) MB)" || bad "only $((n / 1048576)) MB free"
mgr '$cfmUpgrade cancel=yes host=cm1' >/dev/null
waitfor 1 '[:len [/system/scheduler/find where name="cfm-upgrade"]] = 0 and [:len [/file/find where name="routeros-7.24.5.npk"]] = 0' 120 && ok "order withdrawn: package and reboot gone" || bad "order of cm1 not withdrawn"
mgr '$cfmPkgPrune' >/dev/null
}

# ------------------------------------------------------------------ Procedure
# Base steps: afterwards cm1, sw1 (switch,router) and cm2 (backup manager) are up. Every group only requires them;
# within a group the steps build on each other
BASE="1 2 3 4 5 6 7 8 9"
GROUPS_=("10 11 12 13"
         "14 14b"
         "14c"
         "14d 14e"
         "14f 14g 14h"
         "14i 14j 14k 14l 14m 19"
         "14n 14o 14p"
         "14r 14s 14t"
         "15 16 17 18"
         "20"
         "21 22")
startvms() { ./lab.sh start 3 || exit 1; for i in 1 2 3; do waitssh $i || { echo "vm$i not reachable"; exit 1; }; done; }
runsteps() { local id; for id in "$@"; do declare -F "s_$id" >/dev/null || { echo "unknown step $id (./e2e.sh list)"; exit 2; }; done; for id in "$@"; do "s_$id"; done; }
result() { echo; echo "Result: $pass ok, $fail failed   ($((SECONDS / 60)) min)"; [ $fail -eq 0 ]; }
fresh() { step "Set up VMs from scratch"; ./lab.sh stop >/dev/null; rm -f "$LAB"/vm*.qcow2; startvms; }
# Snapshot after the base steps: $LAB/snap (disks including RAM and the files of the lab)
snapshot() {
  ./lab.sh save base && rm -rf "$LAB/snap" && mkdir -p "$LAB/snap" && cp --sparse=always "$LAB"/vm[123].qcow2 "$LAB/snap/" || { echo "snapshot failed"; exit 1; }
  find "$LAB" -maxdepth 1 -type f ! -name 'vm*' ! -name '*.img*' ! -name '*.log' -exec cp -p {} "$LAB/snap/" \;; }
# go on from the snapshot in $LAB: set the clock (it stands at the time of the snapshot), remove placeholder ph1 from
# step 3 (only step 13 needs it)
restore() { # restore <directory of the snapshot> <steps>
  ./lab.sh stop >/dev/null; rm -f "$LAB"/vm*.qcow2; cp --sparse=always "$1"/* "$LAB/" || exit 1
  LOADVM=base ./lab.sh start 3 >/dev/null || exit 1; local i; for i in 1 2 3; do waitssh $i || { echo "vm$i not reachable"; exit 1; }; r $i "/system/clock/set date=$(date +%F) time=$(date +%T)" >/dev/null; done
  case " $2 " in *" 13 "*) ;; *) invdel ph1;; esac; newstates; }
# The collected states are as old as the snapshot. A group that starts more than 30 min later (JOBS=1) would report the
# devices as silent (14f, lab 2026-12-25): let all of them report first
newstates() { local h e a; mgr '$cfmPush' >/dev/null
  for h in cm1 sw1 cm2; do e=$((SECONDS + 120))
    while [ $SECONDS -lt $e ]; do
      a=$(mgr ':global cfmCollect; $cfmCollect host="'"$h"'"; :global cfmNow; :global cfmSt; :put ("AGE=" . ([$cfmNow] - ([$cfmSt "'"$h"'"]->"seen")))' | grep -o 'AGE=[0-9]*' | tail -1 | tr -dc 0-9)
      [ -n "$a" ] && [ "$a" -lt 300 ] && break; sleep 3
    done; done; }
base() { fresh; runsteps $BASE; echo; echo "== Snapshot"; snapshot; }
# Groups in labs of their own next to this one: $LAB/g<n>, ports LABPORT + 100*n and LABSOCK + 100*n. JOBS = how many at
# once (default: number of cores; 3 VMs per lab, about 0.6 GB of RAM)
parallel() {
  local jobs=${JOBS:-$(nproc)} n=0 g d
  for g in "${GROUPS_[@]}"; do
    n=$((n + 1)); while [ "$(jobs -rp | wc -l)" -ge "$jobs" ]; do sleep 2; done
    d="$LAB/g$n"; mkdir -p "$d"; echo "== Group $n: steps $g -> $d/e2e.log"
    ( export LAB="$d" LABPORT=$((LABPORT + 100 * n)) LABSOCK=$((LABSOCK + 100 * n)) E2E_SNAP="$LAB/snap"; ./e2e.sh group "$g" > "$d/e2e.log" 2>&1 ) &
  done; wait
  echo; n=0
  for g in "${GROUPS_[@]}"; do
    n=$((n + 1)); d="$LAB/g$n"; cat "$d/e2e.log"; grep -q '^Result: ' "$d/e2e.log" || { bad "group $n ($g) ended without a result"; }
    pass=$((pass + $(grep -c '^  ✔' "$d/e2e.log"))); fail=$((fail + $(grep -c '^  ✘' "$d/e2e.log")))
  done
  echo; echo "== Summary"; n=0
  for g in "${GROUPS_[@]}"; do n=$((n + 1)); echo "  group $n ($g): $(grep '^Result: ' "$LAB/g$n/e2e.log" || echo 'no result')"; grep '^  ✘' "$LAB/g$n/e2e.log"; done
  result; }

case "${1:-}" in
fresh)    fresh; runsteps $BASE ${GROUPS_[*]}; result ;;
base)     base; result ;;
parallel) base; result; parallel ;;
groups)   [ -f "$LAB/snap/vm1.qcow2" ] || { echo "no snapshot in $LAB/snap - first ./e2e.sh base"; exit 1; }; parallel ;;
# only: in a directory of its own next to the snapshot, the VMs keep running afterwards (./lab.sh ssh with LAB and
# LABPORT from there)
only)     snap="$LAB/snap"; [ -f "$snap/vm1.qcow2" ] || { echo "no snapshot in $snap - first ./e2e.sh base"; exit 1; }
          export LAB="$LAB/only" LABPORT=$((LABPORT + 90 * 10)) LABSOCK=$((LABSOCK + 900)); mkdir -p "$LAB"
          echo "(lab: LAB=$LAB LABPORT=$LABPORT LABSOCK=$LABSOCK)"; restore "$snap" "$2"; runsteps $2; result ;;
group)    restore "$E2E_SNAP" "$2"; runsteps $2; result; rc=$?
          # clean up without a failure: every copy of the snapshot takes about 500 MB including the memory
          [ $rc = 0 ] && { ./lab.sh stop >/dev/null; rm -f "$LAB"/vm*.qcow2; }; exit $rc ;;
list)     echo "base: $BASE"; n=0; for g in "${GROUPS_[@]}"; do n=$((n + 1)); echo "group $n: $g"; done; grep -oE '^step "[^"]*"' "$0" | sed 's/^step "/  /; s/"$//; s/\\\$/$/g' ;;
*)        sed -n '3,17p' "$0"; exit 1 ;;
esac
