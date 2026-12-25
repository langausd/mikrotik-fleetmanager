#!/usr/bin/env bash
# ------------------------------------------------------------------
# LACP-Bonds (DP2.1) und MLAG (DP2.2) im CHR-Labor, fünf VMs mit e1000-Karten (virtio meldet keine
# Geschwindigkeit, LACP bündelt damit nur einen Port – docs/de/ROUTEROS-QUIRKS.md):
#   vm1 = cm1   Primary-Manager           ether2 -> sw1
#   vm2 = sw1   MLAG-Knoten (primary)     ether2 cm1, ether3/4 Peer zu sw2, ether5 srv1, ether6/7 Clients
#   vm3 = sw2   MLAG-Knoten               ether2/3 Peer zu sw1, ether4 srv1, ether5 Client
#   vm4 = srv1  LACP-Bond über beide      ether2 sw1, ether3 sw2
#   vm5 = cl    nicht verwaltet: Clients im IoT-VLAN (VRF a, b an sw1; c an sw2)
# Geprüft: Aufnahme ohne Bonds, Prüfungen von $cfmCheck, Umbau auf MLAG per Release (alle Geräte
# gleichzeitig), Zustand (MLAG verbunden, LACP auf allen Ports), Ausfall eines Links, Idempotenz,
# Rückbau; danach isolierte VLANs (DP3.1) mit cm1 als Router. Daten: seed-mlag/ (Overlay),
# seed-mlag-phase/ (Umbau auf MLAG), seed-mlag-iso/ (Isolation).
#   ./e2e-mlag.sh          (setzt die VMs immer neu auf)
# ------------------------------------------------------------------
set -uo pipefail
cd "$(dirname "$0")"
ROOT=$(cd ../.. && pwd)
# Sprache der Ausgaben (DG1.7.2): CFM_LANG, sonst lang im Overlay. tx = Text einer ID, txr/txe = grep-Muster
# (BRE/ERE) aus ID und Werten, fehlende Werte als ".*"
LANGX=${CFM_LANG:-$(cat seed-mlag/lang)}
tx() { python3 "$ROOT/tools/i18n.py" text --lang "$LANGX" "$@"; }
txr() { python3 "$ROOT/tools/i18n.py" text --lang "$LANGX" --re "$@"; }
txe() { python3 "$ROOT/tools/i18n.py" text --lang "$LANGX" --ere "$@"; }
export LAB=${LAB:-${XDG_CACHE_HOME:-$HOME/.cache}/cfm-chr-lab}
export LABPORT=${LABPORT:-2200} LABSOCK=${LABSOCK:-12000}
export LABNIC=e1000 LABLINKS="1-2 2-3 2-3 2-4 3-4 2-5 2-5 3-5"
O=(-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR)
pass=0; fail=0
ok()   { echo "  ✔ $*"; pass=$((pass+1)); }
bad()  { echo "  ✘ $*"; fail=$((fail+1)); }
step() { echo; echo "== $*"; }
r()    { ./lab.sh ssh "$@" 2>&1 | tr -d '\r'; }
put()  { printf '#!/bin/sh\necho ""\n' > "$LAB/askpass"
         SSH_ASKPASS="$LAB/askpass" SSH_ASKPASS_REQUIRE=force sftp -q -b - -P $((LABPORT+$1*10)) "${O[@]}" -i "$LAB/lab_key" admin@127.0.0.1 >/dev/null; }
get()  { echo "get $2 $3" | put "$1"; }
mgr()  { r 1 "/system script run cfm-mgr; $1"; }
waitssh() { for _ in $(seq 1 60); do r "$1" ':put up' | grep -q up && return 0; sleep 2; done; return 1; }
expect() { if r "$1" ":put ($2)" | grep -q true; then ok "$3"; else bad "$3"; fi; }
stat() { mgr ':global cfmSt; :put [:tostr ([$cfmSt "'"$1"'"]->"'"$2"'")]' | tail -1; }
# statw: vorher den Stand vom Gerät holen, statt auf den nächsten Tick zu warten
statw() { mgr ':global cfmCollect; $cfmCollect host="'"$1"'"; :global cfmSt; :put [:tostr ([$cfmSt "'"$1"'"]->"'"$2"'")]' | tail -1; }
agentwait() { for _ in $(seq 1 "${4:-45}"); do [ "$(statw "$3" v)" = "$2" ] && return 0; sleep 4; done; return 1; }
pings() { r "$1" ":put [/ping $2 count=5 interval=200ms]" | tail -1 | tr -dc 0-9; }
# LACP je Slave (monitor-slaves läuft nur interaktiv weiter: im Hintergrund in eine Datei)
# -> "ether2:S ether3:S" (S = synchron und aktiv, - = nicht)
lacp() { r "$1" ':local j [:execute script="/interface/bonding/monitor-slaves bond='"$2"'" file=cfm-ms.txt]; :delay 2500ms; :onerror e in={ /system/script/job/remove $j } do={}; :delay 500ms; :local c [/file/get cfm-ms.txt contents]; /file/remove cfm-ms.txt; :local o ""; :local p 0; :while ([:typeof [:find $c "port=" $p]] = "num") do={ :local a ([:find $c "port=" $p] + 5); :local e [:find $c " " $a]; :local f [:find $c "flags=\"" $e]; :local fl [:pick $c ($f + 7) ($f + 15)]; :local s "-"; :if ([:pick $fl 3 4] = "S") do={ :set s "S" }; :local n ([:pick $c $a $e] . ":" . $s); :if ([:typeof [:find $o $n]] = "nil") do={ :set o ($o . " " . $n) }; :set p $e }; :put ("L=" . $o)' | grep -o 'L=.*' | cut -c3- | xargs; }
mstate() { r "$1" '/interface/bridge/monitor bridge once' | grep -o 'mlag-state: [a-z]*' | awk '{print $2}'; }
pushwait() { # pushwait <name> <vm>: Apply anstoßen und das Ende abwarten (Status t ändert sich)
  local t0; t0=$(stat "$1" t)
  for _ in $(seq 1 40); do r "$2" ':put [:len [/system/script/job/find where script="cfm-agent"]]' | tail -1 | grep -qx 0 && break; sleep 3; done
  mgr "\$cfmPush host=$1 force=yes" >/dev/null
  for _ in $(seq 1 60); do [ "$(statw "$1" t)" != "$t0" ] && break; sleep 4; done; }

step "Set up VMs from scratch (5, e1000)"
./lab.sh stop >/dev/null; rm -f "$LAB"/vm*.qcow2; ./lab.sh start 5 || exit 1
for i in 1 2 3 4 5; do waitssh $i || { echo "vm$i not reachable"; exit 1; }; done

step "1. Clients cl (vm5, by hand): VRF a/b on sw1, c on sw2, IoT VLAN untagged"
r 5 '/ip/vrf/add name=a interfaces=ether2; /ip/vrf/add name=b interfaces=ether3; /ip/vrf/add name=c interfaces=ether4; /ip/address/add address=192.168.30.71/24 interface=ether2; /ip/address/add address=192.168.30.72/24 interface=ether3; /ip/address/add address=192.168.30.73/24 interface=ether4; /system/identity/set name=cl' >/dev/null
expect 5 '[:len [/ip/address/find where address~"^192.168.30.7"]] = 3' "cl: three clients .71 (a), .72 (b), .73 (c)"

step "2. Seed on cm1 + manager bootstrap"
SFTP_OPTS="-i $LAB/lab_key ${O[*]}" SSH_ASKPASS="$LAB/askpass" SSH_ASKPASS_REQUIRE=force \
  "$ROOT/tools/upload-seed.sh" admin@127.0.0.1 --port $((LABPORT+10)) --overlay "$PWD/seed-mlag" --seed-inventory --all-features >/dev/null && ok "seed uploaded" || bad "seed upload failed"
sed -e 's/^:local uplink "ether1"/:local uplink "ether2"/' \
    -e 's|^:local post ""|:local post ":if ([:len [/ip/dhcp-client/find where interface=ether1]] = 0) do={ /ip/dhcp-client/add interface=ether1 disabled=no add-default-route=no }"|' \
    <(python3 "$ROOT/tools/i18n.py" expand --lang "$LANGX" "$ROOT/bootstrap/bootstrap-manager.rsc") > "$LAB/bm-mlag.rsc"
echo "put $LAB/bm-mlag.rsc bootstrap-manager.rsc" | put 1
timeout 90 ./lab.sh ssh 1 '/import bootstrap-manager.rsc verbose=no' >/dev/null 2>&1
sleep 15; waitssh 1
for _ in $(seq 1 60); do r 1 ':put [:len [/log/find where message~"^cfm-BST025 "]]' | tail -1 | grep -qx 1 && break; sleep 5; done
r 1 ':put [:len [/log/find where message~"^cfm-BST025 "]]' | tail -1 | grep -qx 1 && ok "manager bootstrap" || bad "manager bootstrap"
agentwait 1 1 cm1 && ok "cm1 applied v1" || bad "cm1 Apply v1"

step "3. sw1, sw2, srv1: bootstrap + enroll (ring 0, still without bonds)"
mgr '$cfmBootstrap' >/dev/null
get 1 cfm/cfm-bootstrap.rsc "$LAB/bs-mlag.rsc"
for i in 2 3 4; do
  case $i in 2) n=sw1;; 3) n=sw2;; 4) n=srv1;; esac
  ip=192.168.10.$((19+i))
  sed -e 's|^:local ip ".*"|:local ip "'"$ip"'/24"|' -e 's/^:local uplink "ether1"/:local uplink "ether2"/' "$LAB/bs-mlag.rsc" > "$LAB/bs-$n.rsc"
  echo "put $LAB/bs-$n.rsc cfm-bootstrap.rsc" | put $i
  r $i '/import cfm-bootstrap.rsc verbose=no' | grep -q "$(txr ONB001)" && ok "Bootstrap $n" || bad "Bootstrap $n"
  mgr "\$cfmEnroll name=$n ip=$ip role=switch ring=0" | grep -q "Enrolled" && ok "Enroll $n" || bad "Enroll $n"
  agentwait $i 1 $n && ok "$n applied v1" || bad "$n Apply v1"
done
for i in 1 2 3 4; do r $i '/ip/dhcp-client/set [find where interface=ether1] add-default-route=no' >/dev/null; done

step "4. \$cfmCheck: errors in mlag.rsc and bonds are detected"
for f in mlag.rsc hosts/sw1.rsc hosts/sw2.rsc hosts/srv1.rsc; do echo "put $PWD/seed-mlag-phase/$f cfm/work/$f" | put 1; done
ck() { mgr ':global cfmCheck; :local c [$cfmCheck]; :foreach e in=($c->"err") do={ :put ("ERR " . $e) }; :foreach w in=($c->"warn") do={ :put ("WARN " . $w) }'; }
out=$(ck); echo "$out" | grep -q '^ERR' && bad "rebuild data with errors: $(echo "$out" | grep '^ERR' | head -3)" || ok "rebuild data without errors"
# gezielt kaputt machen: Port doppelt (Hostfile und mlag.rsc), Bond-Modus falsch, Knoten in anderem Ring
mgr ':local f [/file/find name="cfm/work/hosts/sw2.rsc"]; :local c [/file/get $f contents]; :local p [:find $c "\"ether5\"="]; /file/set $f contents=([:pick $c 0 $p] . "\"ether4\"=\"trunk\";" . [:pick $c $p [:len $c]])' >/dev/null
mgr ':local f [/file/find name="cfm/work/hosts/srv1.rsc"]; :local c [/file/get $f contents]; :local p [:find $c "\"slaves\""]; /file/set $f contents=([:pick $c 0 $p] . "\"mode\"=\"balance-rr\";" . [:pick $c $p [:len $c]])' >/dev/null
mgr ':global cfmInvLoad; :global cfmInvSave; :local i [$cfmInvLoad]; :set ($i->"sw2"->"ring") 1; $cfmInvSave $i' >/dev/null
out=$(ck)
echo "$out" | grep -q 'ERR cfm-CHK179.*mlag.rsc: core: sw2:.*ether4.*srv1' && ok "check: port in mlag.rsc and hostfile" || bad "duplicate port not detected: $(echo "$out" | grep ERR | head -3)"
echo "$out" | grep -q "ERR $(txr CHK171 bw='hosts/srv1.rsc: bonds bond1: ' md=balance-rr)" && ok "check: unknown bond mode" || bad "bond mode not detected"
echo "$out" | grep -q "ERR $(txr CHK186 mw='mlag.rsc: core: ')" && ok "check: MLAG nodes in different rings" || bad "ring difference not detected"
for f in hosts/sw2.rsc hosts/srv1.rsc; do echo "put $PWD/seed-mlag-phase/$f cfm/work/$f" | put 1; done
mgr ':global cfmInvLoad; :global cfmInvSave; :local i [$cfmInvLoad]; :set ($i->"sw2"->"ring") 0; $cfmInvSave $i' >/dev/null
out=$(ck); echo "$out" | grep -q '^ERR' && bad "still errors after resetting: $(echo "$out" | grep '^ERR' | head -2)" || ok "reset: no errors"
a=$(mgr '$cfmShow host=sw1'); echo "$a" | grep -q "$(txr SHW005 peer='.*peer-core *' partner='sw2' pri='primary' peerSlaves='ether3,ether4.*')" && echo "$a" | grep -q "$(txr SHW006 bn='srv1 *' id=10)" && ok "\$cfmShow sw1: peer bond and MLAG bond" || bad "\$cfmShow sw1: $(echo "$a" | grep -A3 Bonds | tr '\n' '|')"
# mlag.rsc ist eine gemeinsame Datendatei: alle Geräte betroffen, Zeilen sichtbar (nicht nur die Hostfiles)
a=$(mgr '$cfmDiff'); echo "$a" | grep -qE "$(txe 'SHW036|SHW069'): mlag.rsc" && echo "$a" | grep -q "$(txr SHW038)" && echo "$a" | grep -q '^mlag.rsc:' && ok "\$cfmDiff: mlag.rsc affects all devices, lines visible" || bad "\$cfmDiff mlag.rsc: $(echo "$a" | head -8 | tr '\n' '|')"

step "5. Rebuild to MLAG: release to all (sw1, sw2, srv1 at the same time)"
rv=$(mgr '$cfmRelease msg=" MLAG" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
for n in sw1 sw2 srv1; do
  case $n in sw1) i=2;; sw2) i=3;; srv1) i=4;; esac
  agentwait $i "$rv" $n 75 && [ "$(stat $n res)" = ok ] && ok "$n applied v$rv" || bad "$n Apply v$rv: $(stat $n res)"
done
sleep 20
for i in 2 3; do [ "$(mstate $i)" = connected ] && ok "vm$i: MLAG connected" || bad "vm$i: MLAG $(mstate $i)"; done
expect 2 '[/interface/bridge/get [find name=bridge] mlag-peer-port] = "peer-core" and [/interface/bridge/get [find name=bridge] mlag-priority] = 50' "sw1: peer port peer-core, mlag-priority 50 (primary)"
expect 3 '[/interface/bonding/get [find name=srv1] mlag-id] = 10 and [:len [/interface/bridge/port/find where interface=srv1]] = 1' "sw2: bond srv1 with mlag-id 10 in the bridge"
expect 2 '[:typeof [:find [/interface/bridge/vlan/get [find where vlan-ids=30] tagged] "peer-core"]] = "num" and [/interface/bridge/port/get [find interface=peer-core] frame-types] = "admit-only-vlan-tagged"' "sw1: peer bond carries VLAN 30 tagged, tagged frames only"
[ "$(lacp 2 peer-core)" = "ether3:S ether4:S" ] && ok "peer bond: both links active via LACP" || bad "peer bond LACP: $(lacp 2 peer-core)"
[ "$(lacp 4 bond1)" = "ether2:S ether3:S" ] && ok "srv1: bond via sw1 and sw2, both links active" || bad "srv1 LACP: $(lacp 4 bond1)"
[ "$(pings 4 '192.168.10.2')" -ge 4 ] && ok "srv1 reaches cm1 via the bond" || bad "srv1 -> cm1"
[ "$(pings 1 '192.168.10.22')" -ge 4 ] && ok "cm1 reaches sw2 via sw1 and the peer bond" || bad "cm1 -> sw2"

step "6. Failure: link sw1-srv1 gone (switched off at both ends, socket links report no failure)"
r 2 '/interface/ethernet/disable ether5' >/dev/null; r 4 '/interface/ethernet/disable ether2' >/dev/null; sleep 5
[ "$(pings 4 '192.168.10.2')" -ge 4 ] && ok "srv1 reaches cm1 via sw2 and the peer bond" || bad "srv1 -> cm1 without link to sw1"
r 2 '/interface/ethernet/enable ether5' >/dev/null; r 4 '/interface/ethernet/enable ether2' >/dev/null; sleep 8
[ "$(lacp 4 bond1)" = "ether2:S ether3:S" ] && ok "srv1: both links active again after the return" || bad "srv1 LACP after return: $(lacp 4 bond1)"

step "7. Idempotence"
for n in sw1 sw2 srv1; do
  case $n in sw1) i=2;; sw2) i=3;; srv1) i=4;; esac
  pushwait $n $i
  stat $n stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "$n: second apply without changes" || bad "$n idempotent: $(stat $n stats)"
done

step "8. Rollback: mlag.rsc empty, hostfiles as before"
mgr ':local f [/file/find name="cfm/work/mlag.rsc"]; /file/set $f contents=":global cfmMlag ({})\n"' >/dev/null
for f in sw1 sw2 srv1; do echo "put $PWD/seed-mlag/hosts/$f.rsc cfm/work/hosts/$f.rsc" | put 1; done
rv=$(mgr '$cfmRelease msg=" ohne MLAG" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
for n in sw1 sw2 srv1; do
  case $n in sw1) i=2;; sw2) i=3;; srv1) i=4;; esac
  agentwait $i "$rv" $n 75 && [ "$(stat $n res)" = ok ] && ok "$n applied v$rv" || bad "$n Apply v$rv: $(stat $n res)"
done
expect 2 '[:len [/interface/bonding/find]] = 0 and [/interface/bridge/get [find name=bridge] mlag-peer-port] = "none" and [:len [/interface/bridge/port/find where interface~"^ether[345]\$"]] = 3' "sw1: bonds gone, no peer port, ether3-5 bridge ports again"
expect 4 '[:len [/interface/bonding/find]] = 0 and [:len [/interface/bridge/port/find where interface~"^ether[23]\$"]] = 2' "srv1: bond gone, ether2/3 trunks again"
sleep 5
[ "$(pings 1 '192.168.10.23')" -ge 4 ] && ok "cm1 reaches srv1 after the rollback" || bad "cm1 -> srv1 after rollback"

step "9. cm1 becomes router (gateway .1), still without isolation: clients reach each other"
cping() { r 5 ":put [/ping $2 vrf=$1 count=4 interval=200ms]" | tail -1 | tr -dc 0-9; }  # cping <vrf> <ziel>
mgr ':global cfmInvLoad; :global cfmInvSave; :local i [$cfmInvLoad]; :set ($i->"cm1"->"role") "switch,router,manager"; $cfmInvSave $i' >/dev/null
echo "put $PWD/seed-mlag-iso/leases.rsc cfm/work/leases.rsc" | put 1
rv=$(mgr '$cfmRelease msg=" Router" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
for n in cm1 sw1 sw2 srv1; do
  case $n in cm1) i=1;; sw1) i=2;; sw2) i=3;; srv1) i=4;; esac
  agentwait $i "$rv" $n 75 && [ "$(stat $n res)" = ok ] && ok "$n applied v$rv" || bad "$n Apply v$rv: $(stat $n res)"
done
sleep 5
[ "$(cping a 192.168.30.1)" -ge 3 ] && [ "$(cping c 192.168.30.1)" -ge 3 ] && ok "a and c reach the gateway" || bad "gateway: a $(cping a 192.168.30.1), c $(cping c 192.168.30.1)"
[ "$(cping a 192.168.30.72)" -ge 3 ] && ok "without isolation: a -> b (same switch)" || bad "a -> b without isolation"
[ "$(cping a 192.168.30.73)" -ge 3 ] && ok "without isolation: a -> c (other switch)" || bad "a -> c without isolation"

step "10. IoT VLAN isolated (DP3.1), exception cl-c"
echo "put $PWD/seed-mlag-iso/vlans.rsc cfm/work/vlans.rsc" | put 1
out=$(ck); echo "$out" | grep -q '^ERR' && bad "isolation: check reports errors: $(echo "$out" | grep '^ERR' | head -2)" || ok "isolation: check without errors"
rv=$(mgr '$cfmRelease msg=" Isolation" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
for n in cm1 sw1 sw2 srv1; do
  case $n in cm1) i=1;; sw1) i=2;; sw2) i=3;; srv1) i=4;; esac
  agentwait $i "$rv" $n 75 && [ "$(stat $n res)" = ok ] && ok "$n applied v$rv" || bad "$n Apply v$rv: $(stat $n res)"
done
expect 2 '[/interface/bridge/port/get [find interface=ether6] hw] = false and [:len [/interface/list/member/find where list=cfm-iso and interface~"^ether[67]\$"]] = 2' "sw1: ether6/7 in cfm-iso, hw=no"
expect 2 '[/interface/bridge/port/get [find interface=ether2] hw] = true' "sw1: trunk ether2 stays in the switch chip (hw=yes)"
expect 4 '[:len [/interface/bridge/filter/find where comment~"^cfm:iso"]] = 0' "srv1 (no client ports, no Wi-Fi): no filter rules"
# Gateway an der MAC des Routers (cm1, Bridge-MAC aus dessen Status, Manifest-Feld rmac)
cmac=$(r 1 ':put [/interface/bridge/get [find where name="bridge"] mac-address]' | tail -1)
expect 2 '[:len [/interface/bridge/filter/find where comment~"^cfm:iso" and dst-mac-address~"^'"$cmac"'/"]] = 1' "sw1: filter allows the MAC of the router cm1 ($cmac)"
sleep 3
[ "$(cping a 192.168.30.1)" -ge 3 ] && ok "isolated: a reaches the gateway" || bad "isolated: a -> gateway"
[ "$(cping b 192.168.30.1)" -ge 3 ] && ok "isolated: b reaches the gateway" || bad "isolated: b -> gateway"
[ "$(cping c 192.168.30.1)" -ge 3 ] && ok "isolated: c (on sw2) reaches the gateway" || bad "isolated: c -> gateway"
r 5 '/ip/arp/remove [find]' >/dev/null
[ "$(cping a 192.168.30.72)" = 0 ] && ok "isolated: a -> b blocked (same switch)" || bad "isolated: a -> b open"
[ "$(cping b 192.168.30.71)" = 0 ] && ok "isolated: b -> a blocked" || bad "isolated: b -> a open"
[ "$(cping a 192.168.30.73)" -ge 3 ] && ok "exception: a -> c (cl-c from leases.rsc)" || bad "exception a -> c does not work"
[ "$(cping c 192.168.30.72)" -ge 3 ] && ok "exception: c -> b" || bad "exception c -> b does not work"
pushwait sw1 2
stat sw1 stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "sw1: second apply with isolation without changes" || bad "sw1 idempotent with isolation: $(stat sw1 stats)"
a=$(mgr '$cfmShow host=sw1'); echo "$a" | grep -qE "^ *30 $(txe SHW010)" && ok "\$cfmShow: VLAN 30 isolated" || bad "\$cfmShow without note on isolation"

step "11. Isolation off again"
echo "put $PWD/seed-mlag/vlans.rsc cfm/work/vlans.rsc" | put 1
rv=$(mgr '$cfmRelease msg=" ohne Isolation" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
for n in sw1 sw2; do
  case $n in sw1) i=2;; sw2) i=3;; esac
  agentwait $i "$rv" $n 75 && [ "$(stat $n res)" = ok ] && ok "$n applied v$rv" || bad "$n Apply v$rv: $(stat $n res)"
done
expect 2 '[/interface/bridge/port/get [find interface=ether6] hw] = true and [:len [/interface/bridge/filter/find where comment~"^cfm:iso"]] = 0 and [:len [/interface/list/member/find where list=cfm-iso]] = 0' "sw1: hw on again, no filters, list empty"
[ "$(cping a 192.168.30.72)" -ge 3 ] && ok "without isolation: a -> b open again" || bad "a -> b after switching off"

step "12. Profile change reloads the port (TODO 109, DP1.5): sw2/ether5 access:30 -> hybrid:30"
# ether5 führt zum Client c (vm5), weder Manager noch Gateway: der Apply schaltet den Port nach der VLAN-Tabelle einmal
# aus und ein (SYS018), der Probelauf kündigt es an (SYS020), danach erreicht c das Gateway; ohne Änderung nichts
lc() { r "$1" ':put [:len [/log/find where message~"^cfm-'"$2"' .*ether5"]]' | tail -1 | tr -dc 0-9; }
expect 3 '[/interface/bridge/port/get [find interface=ether5] hw] = true' "sw2: ether5 with hw=yes (CHR Ethernet)"
mgr ':global e2eM109 [/file/get [/file/find name="cfm/work/hosts/sw2.rsc"] contents]; /file/set [/file/find name="cfm/work/hosts/sw2.rsc"] contents=($e2eM109 . ":set (\$cfmHost->\"ports\"->\"ether5\") \"hybrid:30\"\n")' >/dev/null
out=$(mgr '$cfmPlan host=sw2')
echo "$out" | grep -q "$(txr SYS020 p=ether5 w='.*')" && ! echo "$out" | grep -q "cfm-SYS019" && ok "dry run sw2: ether5 would be switched off/on (SYS020)" || { bad "dry run sw2 without SYS020"; echo "$out" | grep -i 'ether5\|SYS0' | head -4; }
n18=$(lc 3 SYS018)
rv=$(mgr '$cfmRelease msg=" TODO 109" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 3 "$rv" sw2 75 && [ "$(stat sw2 res)" = ok ] && ok "sw2 applied v$rv (ether5 hybrid:30)" || bad "sw2 Apply v$rv: $(stat sw2 res)"
[ "$(lc 3 SYS018)" = "$((n18+1))" ] && expect 3 '[/interface/bridge/port/get [find interface=ether5] frame-types] = "admit-all" and ![/interface/bridge/port/get [find interface=ether5] disabled] and [:len [/log/find where message~"^cfm-SYS019 .*ether5"]] = 0' "sw2: ether5 off/on once (SYS018), no warning about the uplink" || { bad "sw2: SYS018 $(lc 3 SYS018), expected $((n18+1))"; r 3 '/log/print where message~"^cfm-SYS0"' | tail -3; }
sleep 3
[ "$(cping c 192.168.30.1)" -ge 3 ] && ok "c reaches the gateway after the off/on" || bad "c -> gateway after the off/on"
pushwait sw2 3
[ "$(lc 3 SYS018)" = "$((n18+1))" ] && stat sw2 stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "sw2: apply without change does not switch again" || bad "sw2 after the off/on: SYS018 $(lc 3 SYS018), $(stat sw2 stats)"
mgr ':global e2eM109; /file/set [/file/find name="cfm/work/hosts/sw2.rsc"] contents=$e2eM109' >/dev/null

echo; echo "Result: $pass ok, $fail failed"; [ $fail -eq 0 ]
