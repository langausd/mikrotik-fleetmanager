#!/usr/bin/env bash
# ------------------------------------------------------------------
# Test des automatischen Onboardings (Push in die Werks-Config) im CHR-Labor.
#   vm1 = cm1 (Primary-Manager, zugleich "Switch" mit dem Onboarding-Port ether3)
#   vm3 = neues Gerät "ob1" an cm1/ether3 (Stern-Topologie aus lab.sh)
# Der Werkszustand wird auf dem frischen CHR simuliert: 192.168.88.1 auf ether2,
# admin ohne Passwort (echte Geräte: Aufkleber-Passwort per $cfmRegister pw=...).
#   ./e2e-onboard.sh [fresh] [dhcp] [manual] [devmode] [queue] [key] [pin]
#   pin = with global.rsc "sshHostKeys"="pin" (DS1.5.1): the manager checks host keys, first contact through the
#          trusted onboarding VLAN and the address trusted by the enroll
#   dhcp = Werksgerät im CAPs-Modus: DHCP-Client auf dem Uplink statt 192.168.88.1, wie ein hAP,
#          der per PoE an ether1 hängt (dessen normale Werks-Config dort eine WAN-Firewall hat)
#   manual = Switch gilt als nicht verwaltet ($cfmOnboard manual=yes, TODO 31): der Test schaltet
#          cm1/ether3 "von Hand" um und zurück, cfm darf den Port nicht anfassen
#   devmode = Werksgerät im device-mode home (fetch und scheduler gesperrt, TODO 101): das Onboarding wartet im
#          Zustand devmode; der Test gibt frei (mode=advanced, "Strom aus" = VM hart neu starten), danach läuft es durch
#   queue = über die Warteschlange (TODO 114, DO2.4): ob1 an cm1/ether3, danach ob2 (aus einer CSV registriert, ohne
#          Gerät) an cm1/ether2. Nach ob1 startet ob2 von selbst; der Test bricht ob2 ab, die Warteschlange hält an
#   key = Onboarding-Schlüssel (O3 Variante A2, DO1.8.1): vm3 hat wie der Stub des Branding-Pakets den öffentlichen
#          Schlüssel für admin und ein unbekanntes Passwort; der Manager nimmt es über den User cfm-onb auf
# ------------------------------------------------------------------
set -uo pipefail
cd "$(dirname "$0")"
ROOT=$(cd ../.. && pwd)
# Sprache der Ausgaben (DG1.7.2): CFM_LANG, sonst lang im Overlay. tx = Text einer ID, txr/txe = grep-Muster
# (BRE/ERE) aus ID und Werten, fehlende Werte als ".*"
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
# device-mode auf vm3 setzen: RouterOS wartet bis 5 min auf "Strom aus" - auf CHR ein harter Neustart der VM
devmode() { (timeout 20 ./lab.sh ssh 3 "/system/device-mode/update mode=$1" >/dev/null 2>&1 &); sleep 6
  kill -9 "$(cat "$LAB/vm3.pid")" 2>/dev/null; sleep 2; ./lab.sh start 3 >/dev/null; waitssh 3; }
stat() { mgr ':global cfmJson; :put [:tostr ([$cfmJson "cfm/state/'"$1"'/status.dat"]->"'"$2"'")]' | tail -1; }

fresh=0; mode=static; man=0; dm=0; q=0; key=0; pin=0
for a in "$@"; do case $a in fresh) fresh=1;; dhcp) mode=dhcp;; manual) man=1;; devmode) dm=1;; queue) q=1;; key) key=1;; pin) pin=1;; esac; done
if [ $fresh = 1 ]; then
  step "Set up VMs from scratch"
  ./lab.sh stop >/dev/null; rm -f "$LAB"/vm*.qcow2; ./lab.sh start 3
fi
for i in 1 3; do waitssh $i || { echo "vm$i not reachable"; exit 1; }; done

step "1. Primary manager cm1"
SFTP_OPTS="-i $LAB/lab_key ${O[*]}" SSH_ASKPASS="$LAB/askpass" SSH_ASKPASS_REQUIRE=force \
  "$ROOT/tools/upload-seed.sh" admin@127.0.0.1 --port $((LABPORT+10)) --overlay "$PWD/seed" --seed-inventory --all-features >/dev/null && ok "seed uploaded" || bad "seed upload failed"
# hier der Weg ohne Reset (clean="no"), den Reset testet e2e.sh
sed -e 's/^:local uplink "ether1"/:local uplink "ether2"/' -e 's/^:local clean "yes"/:local clean "no" /' \
    <(python3 "$ROOT/tools/i18n.py" expand --lang "$LANGX" "$ROOT/bootstrap/bootstrap-manager.rsc") > "$LAB/bm.rsc"
echo "put $LAB/bm.rsc bootstrap-manager.rsc" | put 1
r 1 '/import bootstrap-manager.rsc verbose=no' | grep -q "$(txr "BST025|BST026")" && ok "manager bootstrap" || bad "manager bootstrap"
for _ in $(seq 1 45); do [ "$(stat cm1 v)" = 1 ] && break; sleep 4; done
[ "$(stat cm1 v)" = 1 ] && ok "cm1 applied v1" || bad "cm1 Apply v1"
expect 1 '[:len [/ip/dhcp-server/find where name=dhcp88]] = 1' "cm1: DHCP in the onboarding VLAN 88"
# Log-Zeilen aus Variablen in ASCII (Hardware 2026-12-07: "best??tigt" in Graylog)
# (Bytes als Escapes: die Konsole von RouterOS verwirft Nicht-ASCII-Zeichen in der Eingabe)
asc=':global cfmAsc; :local s "best\C3\A4tigt \E2\80\93 f\C3\BCr Gr\C3\B6\C3\9Fe"; :local p "plain"; :put ("A=" . [$cfmAsc $s] . "|" . [$cfmAsc $p])'
mgr "$asc" | grep -q "A=bestaetigt - fuer Groesse|plain" && ok "\$cfmAsc: umlauts and dash in ASCII" || bad "\$cfmAsc: $(mgr "$asc" | tail -1)"

if [ $pin = 1 ]; then
  step "1b. sshHostKeys=pin on cm1 (DS1.5.1)"
  mgr '/file/set [/file/find name="cfm/work/global.rsc"] contents=([/file/get [/file/find name="cfm/work/global.rsc"] contents] . ":set (\$cfmG->\"sshHostKeys\") \"pin\"\n")' >/dev/null
  rv=$(mgr '$cfmRelease all=yes msg=" pin"' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
  for _ in $(seq 1 45); do [ "$(stat cm1 v)" = "$rv" ] && break; sleep 4; done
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
  ko=$(mgr ':global cfmOnbKey; :put ("K=" . [$cfmOnbKey])' | tail -1)
  echo "$ko" | grep -q "^K=192\.168\.10\." && ok "\$cfmOnbKey: key set up, ssh-exec as cfm-onb ($ko)" || bad "\$cfmOnbKey: $ko"
  expect 1 '[:len [/user/ssh-keys/private/find where user=cfm-onb]] = 1 and [:len [/user/ssh-keys/find where user=cfm-onb]] = 1' "cm1: cfm-onb with one private and one authorized key"
  expect 1 '[:len [/file/find where name~"^cfm-onb"]] = 0' "cm1: no key files left behind"
fi

serial=$(r 3 ':put [/system/license/get system-id]' | tail -1)
if [ $mode = dhcp ]; then
  step "2. Simulate the factory state on vm3: CAPs mode (DHCP client on the uplink, no 192.168.88.1)"
  # ohne Default-Route: im Labor gibt es den Onboarding-Router .250 nicht, das Update-Prüfen
  # läuft weiter über ether1 (QEMU-Netz); ein echtes Gerät nutzt den Router des Onboarding-VLANs
  r 3 '/ip/dhcp-client/add interface=ether2 add-default-route=no use-peer-dns=no disabled=no' >/dev/null
else
  step "2. Simulate the factory state on vm3: factory bridge (RSTP) with 192.168.88.1, clock without RTC"
  # wie ein echter Router: Bridge mit RSTP schickt BPDUs (am Access-Port sperrte BPDU-Guard, Hardware 2026-12-06);
  # altes Datum wie ein hEX S nach dem Start (die Update-Prüfung lehnte dann das Zertifikat ab, Hardware 2026-12-07)
  # RouterOS stellt die Uhr nicht vor die Bauzeit des Pakets: also auf die Bauzeit (wie der hEX S nach dem Start)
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
  # "von Hand": dieselbe Umschaltung wie cfm, aber ohne dessen Fail-safe-Timer
  mgr '$cfmOnbPort sw=cm1 port=ether3 on=yes' >/dev/null
  r 1 '/system/scheduler/remove [find where name=cfm-onboard-revert]' >/dev/null
  mgr '$cfmOnboard manual=yes name=ob1 sw=cm1 port=ether3' | grep -q "$(txr ONB060)" && ok "onboarding started manually" || bad "cfmOnboard manual=yes"
  mgr '$cfmOnboardStatus' | grep -q "$(txr ONB065 s="$(txr ONB095 w=cm1/ether3)")" && ok "status shows the manual session" || bad "status of the manual session"
else
  # Zielport ohne MGMT getaggt (wie ein Access-Port, Hardware 2026-12-06): ether2 im Labor aus der MGMT-VLAN-Zeile nehmen
  mgvlan=':local mi [/ip/address/get [find where comment~"^cfm:ip:mgmt"] interface]; :local vid [/interface/vlan/get [find name=$mi] vlan-id]; :local v [/interface/bridge/vlan/find where vlan-ids=$vid]'
  r 1 "$mgvlan"'; :local nt ({}); :foreach x in=[/interface/bridge/vlan/get $v tagged] do={ :if ($x != "ether2") do={ :set ($nt->[:len $nt]) $x } }; /interface/bridge/vlan/set $v tagged=$nt' >/dev/null
  out=$(mgr '$cfmOnboard sw=cm1 port=ether2 name=ob1')
  echo "$out" | grep -q "$(txr ONB101 sw=cm1 port=ether2)" && mgr '$cfmOnboardStatus' | grep -q "$(txr ONB064)" && expect 1 '[/interface/bridge/port/get [find interface=ether2] pvid] != 88' "onboarding on a port without tagged MGMT refused, port unchanged" || { bad "target port without MGMT not refused"; echo "$out" | tail -2; }
  r 1 "$mgvlan"'; /interface/bridge/vlan/set $v tagged=([/interface/bridge/vlan/get $v tagged], "ether2")' >/dev/null
  if [ $q = 1 ]; then
    mgr '$cfmOnboardQueue add name=ob9 sw=cm1 port=ether2' | grep -q "$(txr ONB102 name=ob9)" && ok "queue: unregistered device refused" || bad "queue: ob9 not refused"
    mgr '$cfmOnboardQueue add name=OB1 sw=cm1 port=ether3' | grep -q "$(txr ONB105 n=1 name=ob1 w=cm1/ether3)" && ok "queue: ob1 entered (name as in the inventory)" || bad "queue: add ob1"
    mgr '$cfmOnboardQueue add name=ob1 sw=cm1 port=ether3' | grep -q "$(txr ONB104 name=ob1)" && ok "queue: duplicate refused" || bad "queue: duplicate entry"
    # ob2 aus einer CSV (Nutzer 2026-12-09): ; als Trenner, Anführungszeichen, Kommentar, CRLF, Passwort -> Datei gelöscht.
    # Erst eine kaputte Datei: Zeile 3 ohne Port -> nichts eingetragen, nichts registriert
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
  st=$(mgr '$cfmOnboardStatus' | tail -1)
  [ "$st" != "$last" ] && echo "   $st" && last=$st
  if [ $dm = 1 ] && [ $dmw = 0 ] && echo "$st" | grep -q "$(txr ONB065 state=devmode)device-mode home"; then
    dmw=1; ok "onboarding waits in state devmode with instructions"
    mgr ':put [:len [/log/find where message~"^cfm-ONB079 .*ob1.*home"]]' | tail -1 | grep -qx 1 && ok "warning in the log (once)" || bad "warning about device-mode in the log"
    sleep 150   # zweite Probe: bleibt im Zustand, keine zweite Warnung
    mgr ':put [:len [/log/find where message~"^cfm-ONB079 .*ob1.*home"]]' | tail -1 | grep -qx 1 && mgr '$cfmOnboardStatus' | tail -1 | grep -q "Status: devmode\|Status: wait\|Status: probe" && ok "after another probe still devmode, no second warning" || bad "repeated probe with device-mode home"
    devmode advanced
    [ "$(r 3 ':put [/system/device-mode/get mode]' | tail -1)" = advanced ] && ok "vm3: device-mode advanced (approval on the device)" || bad "vm3: approve device-mode"
  fi
  [ $man = 1 ] && r 1 ':put [:len [/system/scheduler/find where name=cfm-onboard-revert]]' | tail -1 | grep -qx 1 && fs=1
  echo "$st" | grep -q "$(txr ONB064)" && break
  # Warteschlange: nach ob1 läuft gleich die Sitzung für ob2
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
  # die Probe allein auf vm2 (ohne Update am Ende): stellt sie die alte Uhr auf das Datum des Managers?
  bd2=$(r 2 ':put [:pick [/system/resource/get build-time] 0 10]' | tail -1)
  r 2 "/system/clock/set date=$bd2 time=09:25:00" >/dev/null
  # nur die Uhr-Zeile der Probe (die ganze Probe meldet sich am Manager und installiert Updates)
  tm=$(r 1 ':put [/system/clock/get time]' | tail -1)
  cl=$(grep -m1 '^:onerror e in={ :if (\[/system/clock/get date\]' ../../cfm/work/lib/onboard-probe.rsc | sed "s/@DATE@/$d/g; s/@TIME@/$tm/g")
  r 2 "$cl" >/dev/null
  [ "$bd2" = "$d" ] && ok "probe sets the clock (build time = today, nothing to check)" || { r 2 ':put [/system/clock/get date]' | tail -1 | grep -qx "$d" && ok "probe sets the clock from $bd2 to the manager's date" || bad "probe did not set the clock: $(r 2 ':put [/system/clock/get date]' | tail -1)"; }
  mgr ':put [:len [/log/find where message~"^cfm-ONB100 "]]' | tail -1 | grep -qx 0 && ok "update check despite an old date without errors (no ONB100)" || bad "update check failed: $(mgr ':foreach l in=[/log/find where message~"^cfm-ONB100 "] do={:put [/log/get $l message]}' | tail -1)"
fi
# den Status holt der allgemeine Manager-Tick ab, der parallel zum Onboarding-Tick läuft: kurz warten
for _ in $(seq 1 24); do [ "$(stat ob1 res)" = ok ] && break; sleep 5; done
[ "$(stat ob1 res)" = ok ] && ok "ob1 reports apply ok (v$(stat ob1 v))" || bad "ob1 Status: $(stat ob1 res)"
[ $mode = dhcp ] && expect 1 '[:len [/ip/dhcp-server/lease/find where server=dhcp88 and mac-address="52:54:00:00:03:02"]] = 1' "cm1: ob1 got its address via DHCP in the onboarding VLAN (CAPs mode)"
if [ $q = 1 ]; then
  step "4q. Queue: ob2 started by itself, abort stops it"
  mgr ':put [:len [/log/find where message~"^cfm-ONB119 .*ob2"]]' | tail -1 | grep -qx 1 && ok "queue: ob2 started after ob1 (log)" || bad "queue: ob2 not started"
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
  # nur die Warnzeile selbst (RouterOS protokolliert auch Datei-Inhalte, die den Text enthalten)
  mgr ':put [:len [/log/find where message~"^cfm-ONB067 "]]' | tail -1 | grep -qx 1 && ok "manual: log reminds to switch back" || bad "manual: no reminder in the log"
  # der Admin stellt zurück - hier per erzwungenem Apply des (im Labor doch verwalteten) cm1
  mgr '$cfmPush host=cm1 force=yes' >/dev/null
fi
# die Rückstellung kommt mit dem angestoßenen Apply auf cm1 (im Labor ca. 25 s): bis 2 min warten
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
# CHR hat kein flash/: eine tmpfs-Disk mit dem Namen flash zeigt sich wie beim hEX als Typ disk. Der Agent legt Zustand
# und Sicherung dann unter flash/cfm ab, der Manager liest den Status aus flash/cfm/out (seit 1.0 ohne Umzug aus cfm/)
v0=$(stat ob1 v)
r 3 '/disk/add type=tmpfs tmpfs-max-size=30M slot=flash; :delay 2s; :put [/file/get flash type]' | tail -1 | grep -qx disk && ok "ob1: flash/ as disk (tmpfs)" || bad "ob1: tmpfs disk flash missing"
t0=$(stat ob1 t); mgr '$cfmPush host=ob1 force=yes' >/dev/null
for _ in $(seq 1 45); do [ "$(stat ob1 t)" != "$t0" ] && break; sleep 4; done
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
# transition from 0.9.1 (everything under flash/cfm): clean up once (APL077), captures in out/ stay, an open CSR moves along
r 3 ':foreach f in={"flash/cfm/dl/lib/alt.rsc";"flash/cfm/pl/x.rsc";"flash/cfm/mf.mf";"flash/cfm/mf2.mf";"flash/cfm/out/status.json";"flash/cfm/out/export.rsc";"flash/cfm/out/tls.csr";"flash/cfm/out/lab.pcap"} do={ /file/add name=$f contents="alt" }; :delay 1s' >/dev/null
t2=$(stat ob1 t); mgr '$cfmPush host=ob1 force=yes' >/dev/null
for _ in $(seq 1 45); do [ "$(stat ob1 t)" != "$t2" ] && break; sleep 4; done
# directories dl/, pl/ count as well (left empty = leftover); show the leftovers on failure
expect 3 '[:len [/file/find where name~"^flash/cfm/((dl|pl)(/|\$)|out/(status|export|tls)|mf)"]] = 0 and [:len [/file/find where name="flash/cfm/out/lab.pcap"]] = 1 and [:len [/file/find where name="flash/cfm/state.json"]] = 1' "ob1: old files removed from flash/cfm, capture stays"
lo=$(r 3 ':foreach f in=[/file/find where name~"^flash/cfm/((dl|pl)(/|\$)|out/(status|export|tls)|mf)"] do={ :put [/file/get $f name] }' | tr -d '\r' | grep -v '^$'); [ -n "$lo" ] && echo "    leftovers: $(echo $lo)"
r 3 ':put [:len [/log/find where message~"^cfm-APL077 "]]' | tail -1 | grep -qx 1 && [ "$(stat ob1 res)" = ok ] && ok "ob1: transition in the log (APL077), apply ok" || bad "ob1: APL077/status after the transition ($(stat ob1 res))"
r 3 '/file/remove [find where name="flash/cfm/out/lab.pcap"]; :onerror e in={ /file/remove [find where name="cfm/out/tls.csr"] } do={}' >/dev/null

step "7. SNMP with SHA256 only from RouterOS 7.25 (hardware 2026-12-07: apply error and rollback on 7.23.1)"
mgr ':local f [/file/find name="cfm/work/hosts/cm1.rsc"]; /file/set $f contents=([/file/get $f contents] . ":set (\$cfmG->\"snmp\") {\"from\"={\"10.0.2.2\"};\"contact\"=\"lab\"}\n")' >/dev/null
rv=$(mgr '$cfmRelease all=yes msg=" snmp"' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
for _ in $(seq 1 45); do [ "$(stat cm1 v)" = "$rv" ] && break; sleep 4; done
mn=$(r 1 ':put [/system/resource/get version]' | tail -1 | cut -d. -f2 | tr -dc 0-9)
if [ "${mn:-0}" -ge 25 ]; then
  [ "$(stat cm1 res)" = ok ] && expect 1 '[:len [/snmp/community/find where name=librenms and authentication-protocol=SHA256]] = 1' "cm1 (7.$mn): SNMP community with SHA256" || bad "cm1 (7.$mn): SNMP $(stat cm1 res)"
else
  [ "$(stat cm1 v)" = "$rv" ] && [ "$(stat cm1 res)" = ok ] && ok "cm1 (7.$mn): v$rv without apply error" || bad "cm1 (7.$mn): v$rv $(stat cm1 res)"
  expect 1 '[:len [/snmp/community/find where name=librenms]] = 0 and [:len [/log/find where message~"^cfm-XSN002 "]] > 0' "cm1 (7.$mn): no community, warning XSN002"
fi


step "8. Umlauts from values in the log, manager storage with flash/ as disk (TODO 115)"
# $cfmWarn (lib.rsc, auf jedem Gerät) schreibt einen Wert mit Umlauten in ASCII ins Log (Escapes: die Konsole verwirft
# Nicht-ASCII in der Eingabe)
r 3 ':global cfmWarn; :local v "f\C3\BCr Gr\C3\B6\C3\9Fe \E2\80\93 ok"; $cfmWarn ("cfm-TST115 " . $v)' >/dev/null
expect 3 '[:len [/log/find where message="cfm-TST115 fuer Groesse - ok"]] = 1' "ob1: \$cfmWarn writes umlauts from values in ASCII"
# Manager: flash/ als disk -> flash/cfm. cfmMBv ist je Sitzung gespeichert (globale Variable): vor jeder Probe
# zurücksetzen. Kein Agent-Lauf auf cm1, solange die tmpfs-Disk da ist.
mb() { mgr ':global cfmMBv; :set cfmMBv 0; :global cfmMB; :put ("MB=" . [$cfmMB])' | grep -o 'MB=[a-z/]*' | tail -1; }
r 1 '/disk/add type=tmpfs tmpfs-max-size=10M slot=flash; :delay 2s' >/dev/null
[ "$(mb)" = "MB=flash/cfm" ] && ok "cm1: storage flash/cfm with flash/ as disk" || bad "cm1: storage $(mb) instead of flash/cfm"
r 1 '/disk/remove [find slot=flash]; :delay 2s' >/dev/null
[ "$(mb)" = "MB=cfm" ] && [ "$(mgr '$cfmStatus' | sed 's/\x1b\[[0-9;]*m//g' | grep -c '^ob1 ')" = 1 ] && ok "cm1: without flash/ back to cfm/, \$cfmStatus ok" || bad "cm1: after the removal $(mb)"


step "9. Own DNS records on a router (dns.rsc records, DN3.3; device without role router: e2e.sh 14s)"
mgr ':local f [/file/find name="cfm/work/dns.rsc"]; :if ([:len $f] = 0) do={ /file/add name="cfm/work/dns.rsc" contents=""; :delay 1s; :set f [/file/find name="cfm/work/dns.rsc"] }; /file/set $f contents=":global cfmDns {\"records\"={\"nas.example\"={\"192.168.10.5\";\"fd00:10::5\"};\"alias.example\"=\"nas.example\"}}\n"' >/dev/null
rv=$(mgr '$cfmRelease all=yes msg=" dnsrec"' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
for _ in $(seq 1 45); do [ "$(stat ob1 v)" = "$rv" ] && break; sleep 4; done
[ "$(stat ob1 res)" = ok ] && expect 3 '[:len [/ip/dns/static/find where name="nas.example" and comment~"cfm:dnsrec:"]] = 2 and [/ip/dns/static/get [find where name="alias.example"] cname] = "nas.example"' "ob1 (switch,router): A, AAAA and CNAME created" || bad "ob1: v$rv $(stat ob1 res)"

echo; echo "Result: $pass ok, $fail failed"; [ $fail -eq 0 ]
