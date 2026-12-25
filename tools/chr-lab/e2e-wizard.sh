#!/usr/bin/env bash
# ------------------------------------------------------------------
# Test of the configuration wizard in the CHR lab (TODO 113, DT2.10, DO2.3): the site is created from wizard-lab.json
# with tools/new-site.py --from (the same generator as the HTML page, parity test tools/wizard/wizard-test.py). Then the
# test works through the generated onboarding plan – in its order and with the commands from ONBOARDING.md.
#   vm1 = cm1 (primary manager, switch,manager), uplink ether2 to vm2
#   vm2 = core (outside cfm, only the other side and a neighbor)
#   vm3 = ob1 (new, factory state 192.168.88.1, switch,router with WAN ether1 by DHCP – so it stays reachable through
#         the QEMU net after the reset, as in e2e-onboard.sh) on cm1:ether3 -> $cfmOnboard sw=cm1 port=ether3
# Lab adjustments of the generated site (like seed/): adminUser keep and mgrTick 1m in the host files, bootstrap with
# clean="no" (e2e.sh checks the reset); mgmtExtra 10.0.2.0/24 (QEMU net) is already in wizard-lab.json.
#   ./e2e-wizard.sh [fresh]
# ------------------------------------------------------------------
set -uo pipefail
cd "$(dirname "$0")"
ROOT=$(cd ../.. && pwd)
LANGX=${CFM_LANG:-de}
tx() { python3 "$ROOT/tools/i18n.py" text --lang "$LANGX" "$@"; }
txr() { python3 "$ROOT/tools/i18n.py" text --lang "$LANGX" --re "$@"; }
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
stat() { mgr ':global cfmSt; :put [:tostr ([$cfmSt "'"$1"'"]->"'"$2"'")]' | tail -1; }
# statw: fetch the state from the device first instead of waiting for the next tick
statw() { mgr ':global cfmCollect; $cfmCollect host="'"$1"'"; :global cfmSt; :put [:tostr ([$cfmSt "'"$1"'"]->"'"$2"'")]' | tail -1; }
SITE="$LAB/site-lab-wizard"
# Lines of all code blocks in the onboarding plan (in order, indentation removed)
plan() { python3 - "$SITE/ONBOARDING.md" <<'EOF'
import sys
inb = False
for l in open(sys.argv[1], encoding="utf-8"):
    s = l.strip()
    if s.startswith("```"):
        inb = not inb
        continue
    if inb:
        print(s)
EOF
}

fresh=0
for a in "$@"; do case $a in fresh) fresh=1;; esac; done

step "1. Create the site from wizard-lab.json (new-site.py --from)"
rm -rf "$SITE"
python3 "$ROOT/tools/new-site.py" --from wizard-lab.json "$SITE" >/dev/null 2>&1 && ok "site created, rsc-check without errors" || bad "new-site.py --from failed"
for f in global.rsc vlans.rsc wifi.rsc meta/inventory.rsc hosts/cm1.rsc hosts/ob1.rsc bootstrap-manager.rsc STAND.md ONBOARDING.md wizard.json; do
  [ -f "$SITE/$f" ] || bad "missing: $f"
done
[ -f "$SITE/hosts/core.rsc" ] && bad "hostfile for core (outside cfm)" || ok "no hostfile for core"
grep -q '"ports"={"ether2"="trunk";"ether3"="trunk"}' "$SITE/hosts/cm1.rsc" && grep -q '"links"={"ether3"="ob1:ether2"}' "$SITE/hosts/cm1.rsc" \
  && ok "cm1: uplink and cable to ob1 as trunk, links" || bad "cm1: Hostfile $(tr '\n' ' ' < "$SITE/hosts/cm1.rsc")"
grep -q '"lan"="guest,\*wan"' "$SITE/global.rsc" && grep -q '"trunk-ap"={"tag"="mgmt,lan,guest"}' "$SITE/profiles.rsc" \
  && ok "policy and trunk-ap only with the zones of the site" || bad "Zonen in policy/trunk-ap"
grep -q '"ports"={"ether2"="trunk";"ether1"="wan"}' "$SITE/hosts/ob1.rsc" && grep -q '"wan"={"if"="ether1";"dhcp"="yes"}' "$SITE/hosts/ob1.rsc" \
  && ok "ob1: WAN port and wan in the hostfile" || bad "ob1: Hostfile $(tr '\n' ' ' < "$SITE/hosts/ob1.rsc")"
grep -q '^### 4.1 ob1 ' "$SITE/ONBOARDING.md" && ok "plan: ob1 as the only device after the manager" || bad "plan: order"
plan | grep -qx '\$cfmOnboard sw=cm1 port=ether3 name=ob1' && ok "plan: onboarding via cm1:ether3" || bad "plan: no \$cfmOnboard sw=cm1 port=ether3"
# Lab adjustments
for h in "$SITE"/hosts/*.rsc; do
  printf ':global cfmG; :set ($cfmG->"adminUser") "keep"\n:set ($cfmG->"mgrTick") "1m"\n' >> "$h"
done
sed -i -e 's/^:local clean "yes"/:local clean "no" /' "$SITE/bootstrap-manager.rsc"

if [ $fresh = 1 ]; then
  step "Set up VMs from scratch"
  ./lab.sh stop >/dev/null; rm -f "$LAB"/vm*.qcow2; ./lab.sh start 3 || exit 1
fi
for i in 1 2 3; do waitssh $i || { echo "vm$i not reachable"; exit 1; }; done
r 2 '/system/identity/set name=core' >/dev/null

step "2. Primary manager by plan (upload, bootstrap)"
cmd=$(plan | grep -m1 '^tools/upload-seed.sh ')
[ -n "$cmd" ] && ok "Plan: $cmd" || bad "plan: no upload-seed.sh"
cmd=${cmd/admin@<ip>/admin@127.0.0.1 --port $((LABPORT+10))}
cmd=${cmd/--overlay site-lab-wizard/--overlay $SITE}
SFTP_OPTS="-i $LAB/lab_key ${O[*]}" SSH_ASKPASS="$LAB/askpass" SSH_ASKPASS_REQUIRE=force \
  eval "\"$ROOT/\"$cmd --all-features" >/dev/null && ok "site and bootstrap uploaded" || bad "upload failed"
out=$(r 1 '/import bootstrap-manager.rsc verbose=no')
echo "$out" | grep -q "$(txr "BST025|BST026")" && ok "manager bootstrap" || { bad "manager bootstrap"; echo "$out" | tail -3; mgr '$cfmCheck' | grep -v "^ *$" | tail -8; }
mgr '$cfmCheck' | grep -q "$(txr CHK065 err=0)" && ok "\$cfmCheck: 0 errors" || bad "\$cfmCheck reports errors"
for _ in $(seq 1 45); do [ "$(statw cm1 v)" = 1 ] && break; sleep 4; done
[ "$(stat cm1 v)" = 1 ] && ok "cm1 applied v1" || bad "cm1 Apply v1"
expect 1 '[:len [/ip/dhcp-server/find where name=dhcp88]] = 1' "cm1: DHCP in the onboarding VLAN 88"
expect 1 '[/system/identity/get name] = "cm1"' "cm1: identity from the wizard"

step "3. Secrets by plan"
n=0
# not with while read: ssh in mgr would otherwise read the remaining lines from stdin
mapfile -t secs < <(plan | grep '^\$cfmSecret ')
for c in "${secs[@]}"; do
  c=${c/value=\"…\"/value=\"Lab-Secret-1234\"}
  mgr "$c" < /dev/null | grep -q "$(txr SEC002)" && n=$((n+1)) || bad "$c"
done
[ "$n" = 3 ] && ok "3 secrets set (user.netadmin, psk.main, vaultpw)" || bad "secrets: $n of 3"

step "4. ob1 by plan: factory state, register, onboarding"
r 3 '/ip/address/add address=192.168.88.1/24 interface=ether2' >/dev/null
serial=$(r 3 ':put [/system/license/get system-id]' | tail -1)
grep -q "$(txr WIZ140 gw=192.168.10.1)" "$SITE/ONBOARDING.md" && ok "plan: router note (gateway, WAN)" || bad "plan: no router note"
reg=$(plan | grep -m1 '^\$cfmRegister name=ob1 ')
reg=${reg/serial=<*>/serial=\"$serial\"}; reg=${reg/serial=<$(tx WIZ129)>/serial=\"$serial\"}; reg=${reg% pw=\"…\"}
mgr "$reg" | grep -q "$(txr ONB045)" && ok "ob1 registered ($reg)" || bad "registration: $reg"
onb=$(plan | grep -m1 '^\$cfmOnboard ')
mgr "$onb" | grep -q "$(txr ONB063)" && ok "onboarding port active" || bad "$onb"
last=""
for _ in $(seq 1 90); do
  st=$(mgr '$cfmOnboardStatus' | tail -1)
  [ "$st" != "$last" ] && echo "   $st" && last=$st
  echo "$st" | grep -q "$(txr ONB064)" && break
  sleep 15
done
mgr ':put [:len [/log/find where message~"^cfm-ONB066 .*'"$(tx ONB099 nm=ob1)"'"]]' | tail -1 | grep -qx 1 && ok "onboarding finished successfully" || bad "onboarding not successful"
for _ in $(seq 1 24); do [ "$(statw ob1 res)" = ok ] && break; sleep 5; done
[ "$(stat ob1 res)" = ok ] && ok "ob1 reports apply ok (v$(stat ob1 v))" || bad "ob1 Status: $(stat ob1 res)"
for _ in $(seq 1 24); do r 1 ':put [/interface/bridge/port/get [find interface=ether3] pvid]' | tail -1 | grep -qx 1 && break; sleep 5; done
expect 1 '[/interface/bridge/port/get [find interface=ether3] frame-types] = "admit-only-vlan-tagged"' "cm1/ether3: back to trunk"
waitssh 3 && expect 3 '[/system/identity/get name] = "ob1"' "ob1: identity set, reachable via SSH" || bad "ob1 not reachable"

step "5. Cabling from the wizard (\$cfmLinks against links of the hostfiles)"
# cm1 last reported ob1 with the factory identity (CHR): push until the new neighbor is in the status
for n in 1 2 3; do
  for h in cm1 ob1; do mgr "\$cfmPush host=$h force=yes" >/dev/null; done
  for _ in $(seq 1 12); do out=$(mgr '$cfmLinks'); echo "$out" | grep -qE "^cm1 +ether3 +ob1 " && break 2; sleep 5; done
done
echo "$out" | grep -qE "^(cm1 +ether3 +ob1 +ether2|ob1 +ether2 +cm1 +ether3) +ok" && ok "link cm1:ether3 - ob1:ether2 as planned" || { bad "Link cm1-ob1"; echo "$out" | tail -8; }
echo "$out" | grep -q "$(txr NET033)" && { bad "difference to links"; echo "$out" | grep "$(txr NET033)"; } || ok "no difference to the planned links"

echo; echo "Result: $pass ok, $fail failed"; [ $fail -eq 0 ]
