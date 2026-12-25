#!/usr/bin/env bash
# ------------------------------------------------------------------
# Probe des Router-Umzugs (Variante C) im CHR-Labor: drei Router mit VRRP hinter einem Internet-Router,
# der wie im Zielbild im LAN-VLAN steht (LAN-Gateway der Router = VIP .2, der Internet-Router behält .1).
#   vm1 = cm1   Primary-Manager, zentraler Switch der Stern-Topologie und dritter Router (routerId 3)
#   vm2 = r1    routerId 1 (VRRP-Master)        vm3 = r2   routerId 2
#   vm4 = inet  nicht verwaltet: Internet-Router 192.168.20.1 an cm1/ether4 (LAN ungetaggt), dazu je
#               eine VRF als Client in IoT (192.168.30.77) und Gast (192.168.40.77) und ein DHCP-Client
#               im LAN (macvlan mv20 in der VRF lanc, feste Lease labpc .20.42). "Internet" ist
#               198.51.100.1 auf inet (TEST-NET-2, also nicht in cfm-private).
#   vm5 = sw1   Switch ohne Rolle router an cm1/ether5, eigener Ausgang über den Internet-Router (gw)
# Geprüft: VIPs und DHCP nur auf dem Master, Zonen-Policy (LAN -> IoT/Gast ja, IoT -> LAN/Internet nein,
# Gast -> Internet mit fester NAT-Adresse, Gast -> LAN nein, mgmtExtra -> MGMT ja, DR2.6), DHCP und DNS der
# Router im LAN, das zugleich ihr WAN ist (DR3.1), TCP ins Internet und zu einem privaten Netz hinter dem Internet-Router
# (dessen "VPN" 192.168.99.0/24) über die VIP mit asymRouting (DR3.2, DR3.2.1), WireGuard über die
# VIP mit gemeinsamem Schlüssel (DR4.2, Client auf inet, auch zu sw1 mit eigenem Ausgang), Ausfall und Rückkehr des Masters
# (Preemption: VIP danach erreichbar?), kurzer Master-Ausflug eines Backups ohne DHCP/WG (DR1.5), Neustart des
# Masters, Ausfall von zwei Routern. Standortkopplung (DR4.3): Gegenstelle "site2" auf inet (WireGuard wgs in einer
# VRF mit 192.168.77.0/24), erst ohne pubkey nur vorbereitet (DR4.3.1), dann Tunnel am Master, Routen über die MGMT-VIP
# auf den Backups, Zone site2 in der Policy, DNS-Weiterleitung, asymRouting für sein Netz ausgelassen (DR3.2.1);
# DynDNS (DR4.4) gegen fake-ddns.py auf dem Host.
# Daten: seed-vrrp/ (Overlay über cfm/work).
#   ./e2e-vrrp.sh [fresh]      fresh = VM-Disks neu aus dem CHR-Image (Standard: immer neu)
# ------------------------------------------------------------------
set -uo pipefail
cd "$(dirname "$0")"
ROOT=$(cd ../.. && pwd)
# Sprache der Ausgaben (DG1.7.2): CFM_LANG, sonst lang im Overlay. tx = Text einer ID, txr/txe = grep-Muster
# (BRE/ERE) aus ID und Werten, fehlende Werte als ".*"
LANGX=${CFM_LANG:-$(cat seed-vrrp/lang)}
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
get()  { echo "get $2 $3" | put "$1"; }
mgr()  { r 1 "/system script run cfm-mgr; $1"; }
waitssh() { for _ in $(seq 1 60); do r "$1" ':put up' | grep -q up && return 0; sleep 2; done; return 1; }
expect() { if r "$1" ":put ($2)" | grep -q true; then ok "$3"; else bad "$3"; fi; }
stat() { mgr ':global cfmSt; :put [:tostr ([$cfmSt "'"$1"'"]->"'"$2"'")]' | tail -1; }
# statw: vorher den Stand vom Gerät holen, statt auf den nächsten Tick zu warten
statw() { mgr ':global cfmCollect; $cfmCollect host="'"$1"'"; :global cfmSt; :put [:tostr ([$cfmSt "'"$1"'"]->"'"$2"'")]' | tail -1; }
agentwait() { for _ in $(seq 1 90); do [ "$(statw "$3" v)" = "$2" ] && return 0; sleep 2; done; return 1; }
# Antworten eines Pings (letzte Zeile = Anzahl): pings <vm> '<Ziel und Optionen>'
pings() { r "$1" ":put [/ping $2 count=5 interval=200ms]" | tail -1 | tr -dc 0-9; }
# VRRP-Master in allen vier VLANs? vrrp: running = Master
ismaster() { r "$1" ':local n 0; :foreach v in={"vrrp10";"vrrp20";"vrrp30";"vrrp40"} do={ :if ([/interface/vrrp/get [find name=$v] running]) do={ :set n ($n + 1) } }; :put ("M=" . $n)' | grep -o 'M=[0-9]' | tr -dc 0-9; }
dhcpon() { r "$1" ':put ("D=" . [:len [/ip/dhcp-server/find where comment~"^cfm:dhcp" and !disabled]])' | grep -o 'D=[0-9]' | tr -dc 0-9; }
invdrop() { r "$1" ':put ("I=" . [/ip/firewall/filter/get [find where chain=forward and action=drop and connection-state~"invalid" and comment~"^cfm:fw:"] packets])' | grep -o 'I=[0-9]*' | tr -dc 0-9; }
natcnt() { r 4 ':put ("N=" . [/ip/firewall/filter/get [find comment=gastnat] packets])' | grep -o 'N=[0-9]*' | tr -dc 0-9; }
# WireGuard (DR4.2): wgstate <vm> -> "an/aus" für wg-admin und rt:wg; wgpub <vm>; tunnel <Ziel>: Ping über den
# Tunnel des Clients auf inet (/32-Routen über wgc), bis zu 40 s für einen neuen Handshake nach dem Umschalten
wgstate() { r "$1" ':local s "an"; :if ([/interface/wireguard/get [find name=wg-admin] disabled]) do={ :set s "aus" }; :local t "-"; :foreach i in=[/ip/route/find where comment="cfm:rt:wg"] do={ :set t "an"; :if ([/ip/route/get $i disabled]) do={ :set t "aus" } }; :put ("WG=" . $s . "/" . $t)' | grep -o 'WG=.*' | cut -d= -f2; }
wgpub() { r "$1" ':put ("K=" . [/interface/wireguard/get [find name=wg-admin] public-key])' | grep -o 'K=.*' | cut -d= -f2-; }
tunnel() { local i; for i in $(seq 1 8); do [ "$(pings 4 "$1")" -ge 4 ] && return 0; sleep 3; done; return 1; }
wgep() { r 4 ':put ("E=" . [/interface/wireguard/peers/get [find interface=wgc] current-endpoint-address])' | grep -o 'E=.*' | cut -d= -f2; }
# Standortkopplung (DR4.3): sitestate <vm> -> "an/aus" für wg-site-site2 und welche Route zu 192.168.77.0/24 aktiv ist
# (tun = über den Tunnel, vip = über die MGMT-VIP); sitepub <vm>; sitetunnel <Ziel>: Ping aus der VRF site2 auf inet
sitestate() { r "$1" ':local s "an"; :if ([/interface/wireguard/get [find name=wg-site-site2] disabled]) do={ :set s "aus" }; :local t "-"; :foreach i in=[/ip/route/find where dst-address="192.168.77.0/24" and comment~"^cfm:rt[sb]:" and active] do={ :if ([/ip/route/get $i comment] ~ "^cfm:rts:") do={ :set t "tun" } else={ :set t "vip" } }; :put ("S=" . $s . "/" . $t)' | grep -o 'S=.*' | cut -d= -f2; }
sitepub() { r "$1" ':put ("K=" . [/interface/wireguard/get [find name=wg-site-site2] public-key])' | grep -o 'K=.*' | cut -d= -f2-; }
sitetunnel() { local i; for i in $(seq 1 20); do [ "$(pings 4 "$1 vrf=site2 src-address=192.168.77.1")" -ge 4 ] && return 0; sleep 3; done; return 1; }
# LAN-Client (DR3.1): lanc -> "Status Adresse Gateway DNS Server" des DHCP-Clients mv20 auf inet; lanlease
# <Host-Teil des Servers>: neu anfragen lassen und bis 30 s auf die feste Lease vom erwarteten Router warten;
# dnsq <Name>: Antwort der VIP .20.2 auf eine Anfrage aus dem LAN (Absender .20.1)
lanc() { r 4 ':local d [/ip/dhcp-client/get [find interface=mv20]]; :put ("C=" . ($d->"status") . " " . ($d->"address") . " " . ($d->"gateway") . " " . ($d->"primary-dns") . " " . ($d->"dhcp-server"))' | grep -o 'C=.*' | cut -d= -f2-; }
lanlease() { local i; r 4 '/ip/dhcp-client/release [find interface=mv20]' >/dev/null; for i in $(seq 1 15); do [ "$(lanc)" = "bound 192.168.20.42/24 192.168.20.1 192.168.20.2 192.168.20.$1" ] && return 0; sleep 2; done; return 1; }
dnsq() { r 4 ':onerror e in={ :put ("R=" . [:resolve domain-name="'"$1"'" server=192.168.20.2]) } do={ :put "R=-" }' | grep -o 'R=.*' | cut -d= -f2; }
# Asymmetrisches Routing (DR3.2): sw1 (.20.240) holt per TCP eine Seite vom "Internet" 198.51.100.1 über die
# VIP .20.2 (Route lab-asym); die Antwort kommt vom Internet-Router direkt. asymtcp [Ziel] -> ok|err. Zweites Ziel
# 192.168.99.1 (lo auf inet, Route lab-asym2) steht für ein privates Netz hinter dem Internet-Router, z.B. sein
# VPN zu einem anderen Standort (DR3.2.1)
asymtcp() { r 5 ':onerror e in={ /tool/fetch url="http://'"${1:-198.51.100.1}"'/" output=none idle-timeout=5s; :put "F=ok" } do={ :put "F=err" }' | grep -o 'F=[a-z]*' | cut -d= -f2; }
# Lage aus Sicht der Clients: VIPs, Policy, NAT. Erwartet: $1 = Name des Masters
policy() {
  local m=$1 n0 n1
  [ "$(pings 4 '192.168.20.2')" -ge 4 ] && ok "$m: VIP 192.168.20.2 reachable from the LAN" || bad "$m: VIP .20.2 not reachable"
  [ "$(pings 4 '192.168.30.1 vrf=iot')" -ge 4 ] && ok "$m: IoT client reaches its gateway .30.1" || bad "$m: IoT gateway not reachable"
  [ "$(pings 4 '192.168.30.77 src-address=192.168.20.1')" -ge 4 ] && ok "$m: LAN -> IoT erlaubt" || bad "$m: LAN -> IoT blocked"
  [ "$(pings 4 '192.168.40.77 src-address=192.168.20.1')" -ge 4 ] && ok "$m: LAN -> guest allowed" || bad "$m: LAN -> guest blocked"
  [ "$(pings 4 '192.168.20.1 vrf=iot')" = 0 ] && ok "$m: IoT -> LAN blocked" || bad "$m: IoT -> LAN open"
  [ "$(pings 4 '198.51.100.1 vrf=iot')" = 0 ] && ok "$m: IoT -> internet blocked" || bad "$m: IoT -> internet open"
  [ "$(pings 4 '192.168.20.1 vrf=guest')" = 0 ] && ok "$m: guest -> LAN blocked (private destination via the WAN VLAN)" || bad "$m: guest -> LAN open"
  n0=$(natcnt)
  [ "$(pings 4 '198.51.100.1 vrf=guest')" -ge 4 ] && ok "$m: guest -> internet" || bad "$m: guest -> internet does not work"
  n1=$(natcnt)
  [ "${n1:-0}" -gt "${n0:-0}" ] && ok "$m: guests arrive at the internet router as 192.168.20.199" || bad "$m: fixed NAT address not seen ($n0 -> $n1)"
  # LAN = WAN-VLAN (DR3.1): Lease vom Master (Server = seine Adresse .250+routerId), DNS über die VIP
  local s; case $m in r1) s=251;; r2) s=252;; cm1) s=253;; esac
  lanlease $s && ok "$m: LAN client gets its static lease .20.42 (gateway .1, DNS VIP .2)" || bad "$m: LAN-DHCP: $(lanc)"
  [ "$(dnsq labpc.internal)" = "192.168.20.42" ] && ok "$m: DNS at the VIP from the LAN (name of the static lease)" || bad "$m: DNS at the VIP from the LAN: $(dnsq labpc.internal)"
  if [ "${ASYM:-0}" = 1 ]; then
    [ "$(asymtcp)" = ok ] && ok "$m: client with gateway VIP reaches the internet via TCP (asymRouting, DR3.2)" || bad "$m: TCP via the VIP into the internet does not work (asymRouting)"
    [ "$(asymtcp 192.168.99.1)" = ok ] && ok "$m: client with gateway VIP reaches the network behind the internet router via TCP (DR3.2.1)" || bad "$m: TCP via the VIP to 192.168.99.1 does not work (asymRouting network)"
  fi
}
state() { # state <master-vm> <name> [abgetrennte VMs]: genau dieser Router ist Master in allen VLANs und
  # vergibt DHCP; abgetrennte Router (Uplink aus) hören niemanden und zählen nicht mit
  local m=$1 nm=$2 i c=0 n=0; shift 2
  for i in 1 2 3; do
    [ "$i" = "$m" ] && continue; [[ " $* " == *" $i "* ]] && continue
    n=$((n+1)); [ "$(ismaster $i)" = 0 ] && [ "$(dhcpon $i)" = 0 ] && c=$((c+1))
  done
  [ "$(ismaster "$m")" = 4 ] && ok "$nm is master in all 4 VLANs" || bad "$nm Master in $(ismaster "$m")/4 VLANs"
  [ "$(dhcpon "$m")" = 3 ] && [ $c = $n ] && ok "DHCP (LAN, IoT, guest) only on $nm" || bad "DHCP: $nm $(dhcpon "$m"), others without DHCP: $c/$n"
}

step "Set up VMs from scratch (5)"
./lab.sh stop >/dev/null; rm -f "$LAB"/vm*.qcow2; ./lab.sh start 5 || exit 1
for i in 1 2 3 4 5; do waitssh $i || { echo "vm$i not reachable"; exit 1; }; done

step "1. Internet router inet (vm4, by hand)"
# Die Routing-Tabelle einer neuen VRF steht erst kurz danach bereit: Routen in einem zweiten Aufruf
r 4 '/interface/vlan/add name=v30 vlan-id=30 interface=ether2; /interface/vlan/add name=v40 vlan-id=40 interface=ether2; /ip/vrf/add name=iot interfaces=v30; /ip/vrf/add name=guest interfaces=v40; /ip/address/add address=192.168.20.1/24 interface=ether2; /ip/address/add address=192.168.30.77/24 interface=v30; /ip/address/add address=192.168.40.77/24 interface=v40; /ip/address/add address=198.51.100.1/32 interface=lo' >/dev/null
sleep 3
r 4 '/ip/route/add dst-address=0.0.0.0/0 gateway=192.168.30.1@iot routing-table=iot; /ip/route/add dst-address=0.0.0.0/0 gateway=192.168.40.1@guest routing-table=guest; :foreach n in={"192.168.10.0/24";"192.168.30.0/24";"192.168.40.0/24"} do={ /ip/route/add dst-address=$n gateway=192.168.20.2 }; /ip/firewall/filter/add chain=input src-address=192.168.20.199 action=accept comment=gastnat; /system/identity/set name=inet' >/dev/null
# LAN-Client (DR3.1): eigene MAC (feste Lease labpc) in eigener VRF, damit seine Adresse nicht mit .20.1 konkurriert
r 4 '/interface/macvlan/add name=mv20 interface=ether2 mac-address=02:00:00:00:20:42; /ip/vrf/add name=lanc interfaces=mv20; :delay 2s; /ip/dhcp-client/add interface=mv20 add-default-route=no use-peer-dns=no use-peer-ntp=no' >/dev/null
expect 4 '[:len [/ip/route/find where dst-address="0.0.0.0/0" and routing-table="guest" and active]] = 1 and [:len [/ip/route/find where gateway="192.168.20.2"]] = 3 and [:len [/ip/address/find where address="198.51.100.1/32"]] = 1 and [:len [/ip/dhcp-client/find where interface=mv20]] = 1' "inet: LAN .1, VRF clients IoT/guest/LAN, internet address 198.51.100.1"

step "2. Seed on cm1 + manager bootstrap"
SFTP_OPTS="-i $LAB/lab_key ${O[*]}" SSH_ASKPASS="$LAB/askpass" SSH_ASKPASS_REQUIRE=force \
  "$ROOT/tools/upload-seed.sh" admin@127.0.0.1 --port $((LABPORT+10)) --overlay "$PWD/seed-vrrp" --seed-inventory --all-features >/dev/null && ok "seed uploaded" || bad "seed upload failed"
sed -e 's/^:local uplink "ether1"/:local uplink "ether2"/' \
    -e 's|^:local post ""|:local post ":if ([:len [/ip/dhcp-client/find where interface=ether1]] = 0) do={ /ip/dhcp-client/add interface=ether1 disabled=no add-default-route=no }"|' \
    <(python3 "$ROOT/tools/i18n.py" expand --lang "$LANGX" "$ROOT/bootstrap/bootstrap-manager.rsc") > "$LAB/bm-vrrp.rsc"
echo "put $LAB/bm-vrrp.rsc bootstrap-manager.rsc" | put 1
timeout 90 ./lab.sh ssh 1 '/import bootstrap-manager.rsc verbose=no' >/dev/null 2>&1
sleep 15; waitssh 1
for _ in $(seq 1 60); do r 1 ':put [:len [/log/find where message~"^cfm-BST025 "]]' | tail -1 | grep -qx 1 && break; sleep 5; done
r 1 ':put [:len [/log/find where message~"^cfm-BST025 "]]' | tail -1 | grep -qx 1 && ok "manager bootstrap" || bad "manager bootstrap"
agentwait 1 1 cm1 && ok "cm1 applied v1" || bad "cm1 Apply v1"

step "3. r1, r2, sw1: Bootstrap + Enroll"
mgr '$cfmBootstrap' >/dev/null
get 1 cfm/cfm-bootstrap.rsc "$LAB/bs-vrrp.rsc"
for i in 2 3 5; do
  n=r$((i-1)); ip=192.168.10.$((19+i))
  [ $i = 5 ] && { n=sw1; ip=192.168.10.30; }
  sed -e 's|^:local ip ".*"|:local ip "'"$ip"'/24"|' -e 's/^:local uplink "ether1"/:local uplink "ether2"/' "$LAB/bs-vrrp.rsc" > "$LAB/bs-$n.rsc"
  echo "put $LAB/bs-$n.rsc cfm-bootstrap.rsc" | put $i
  r $i '/import cfm-bootstrap.rsc verbose=no' | grep -q "$(txr ONB001)" && ok "Bootstrap $n" || bad "Bootstrap $n"
  mgr "\$cfmEnroll name=$n ip=$ip role=switch ring=0" | grep -q "Enrolled" && ok "Enroll $n" || bad "Enroll $n"
done
agentwait 2 1 r1 && ok "r1 applied v1" || bad "r1 Apply v1"
agentwait 3 1 r2 && ok "r2 applied v1" || bad "r2 Apply v1"
agentwait 5 1 sw1 && ok "sw1 applied v1" || bad "sw1 Apply v1"
expect 5 '[:len [/ip/route/find where dst-address="0.0.0.0/0" and gateway="192.168.20.1" and comment~"^cfm:" and active]] = 1' "sw1: default route via the internet router (own exit)"
# Labor: Default-Route über den Host-Zugang (ether1, QEMU) abschalten, sonst ECMP mit dem WAN-Weg
for i in 1 2 3 5; do r $i '/ip/dhcp-client/set [find where interface=ether1] add-default-route=no' >/dev/null; done

step "4. Roles router (r1, r2) and switch,router,manager (cm1)"
# Admin-PC im LAN (inet mit zweiter Adresse .20.10, in mgmtExtra der Hostfiles): erreicht r2 im MGMT-VLAN über den Master (DR2.6)
r 4 '/ip/address/add address=192.168.20.10/24 interface=[/ip/address/get [find where address~"^192.168.20.1/"] interface]; /ip/route/set [find where dst-address="192.168.10.0/24"] pref-src=192.168.20.10' >/dev/null
mgr ':global cfmInvLoad; :global cfmInvSave; :local i [$cfmInvLoad]; :set ($i->"r1"->"role") "switch,router"; :set ($i->"r2"->"role") "switch,router"; :set ($i->"cm1"->"role") "switch,router,manager"; $cfmInvSave $i; :global cfmManifests; $cfmManifests; $cfmPush' >/dev/null
for n in r1 r2 cm1; do
  for _ in $(seq 1 60); do [[ "$(statw $n role)" == *router* ]] && [ "$(statw $n res)" = ok ] && break; sleep 4; done
  [[ "$(stat $n role)" == *router* ]] && [ "$(stat $n res)" = ok ] && ok "$n applied as $(stat $n role)" || bad "$n: $(stat $n role) $(stat $n res)"
done
sleep 5
expect 2 '[:len [/ip/address/find where address="192.168.20.199/32" and comment~"^cfm:"]] = 1' "r1: fixed NAT address is on the VRRP interface of the WAN"
expect 2 '[:len [/ip/firewall/nat/find where comment~"^cfm:nat" and action="masquerade" and src-address-list!="cfm-z-onboard"]] = 0' "r1: masquerade only for onboarding (LAN and MGMT are routed)"
# Verkehr an die VIP kommt über vrrp<VID> herein (Laborbefund 2026-10-01): VRRP-Interfaces in den Zonen, WAN-VRRP im WAN
expect 2 '[:len [/interface/list/member/find where interface="vrrp40" and list="Z-guest"]] = 1 and [:len [/interface/list/member/find where interface="vrrp20" and list="Z-lan"]] = 1 and [:len [/interface/list/member/find where interface="vrrp20" and list="WAN"]] = 1' "r1: VRRP interfaces in the zone lists (vrrp20 also in the WAN)"
# NTP der Router (TODO 59): r2 mit wan.ntp als Liste, r1 aus wan.dns
expect 3 '[:tostr [/system/ntp/client/get servers]] = "192.168.20.1;198.51.100.1"' "r2: NTP servers from wan.ntp (list)"
expect 2 '[:tostr [/system/ntp/client/get servers]] = "192.168.20.1"' "r1: NTP servers from wan.dns"

step "5. Normal operation: r1 is master"
state 2 r1
policy r1
[ "$(pings 4 '192.168.10.22 src-address=192.168.20.10')" -ge 4 ] && ok "r1: admin PC from mgmtExtra (LAN) reaches r2 in the MGMT VLAN" || bad "r1: mgmtExtra -> MGMT blocked (DR2.6)"
# TCP: r2 antwortet über seine eigene LAN-Adresse direkt, der Master r1 sieht nur eine Richtung; die
# Folgepakete dürfen bei ihm nicht als invalid verworfen werden (Befund am Standort, ssh hing im Banner)
i0=$(invdrop 2)
r 4 ':onerror e in={ /tool/fetch url="http://192.168.10.22:22/" output=none } do={}' >/dev/null
i1=$(invdrop 2)
[ "${i1:-x}" = "${i0:-y}" ] && ok "r1: TCP from the admin PC to r2 (asymmetric answer) without invalid drop" || bad "r1: TCP to r2 dropped as invalid ($i0 -> $i1)"
[ "$(pings 4 '192.168.10.22 src-address=192.168.20.1')" = 0 ] && ok "r1: the rest of the LAN does not reach the MGMT VLAN" || bad "r1: LAN -> MGMT open"

step "5b. WireGuard with VRRP (DR4.2): shared key, tunnel on the master"
# Bestehende Installation nachgestellt: r1 hat wg-admin schon mit eigenem Schlüssel -> den übernimmt der Manager
r 2 '/interface/wireguard/add name=wg-admin listen-port=13231' >/dev/null
k0=$(wgpub 2)
r 4 '/interface/wireguard/add name=wgc listen-port=51820' >/dev/null
cpub=$(r 4 ':put ("K=" . [/interface/wireguard/get [find name=wgc] public-key])' | grep -o 'K=.*' | cut -d= -f2-)
printf ':global cfmWg {"listenPort"=13231;"net"="192.168.250.0/24";"peers"={"adm"={"pubkey"="%s";"addr"=2}}}\n' "$cpub" > "$LAB/wg-vrrp.rsc"
echo "put $LAB/wg-vrrp.rsc cfm/work/wireguard.rsc" | put 1
mgr '$cfmRelease all=yes' >/dev/null
for n in r1 r2 cm1 sw1; do case $n in r1) vm=2;; r2) vm=3;; cm1) vm=1;; sw1) vm=5;; esac; agentwait $vm 2 $n || bad "$n: v2 not applied"; done
mgr '$cfmSecretPush' >/dev/null; sleep 3
[ -n "$k0" ] && [ "$(mgr ':global cfmJson; :put ("K=" . [:tostr ([$cfmJson "cfm/meta/vault.dat"]->"wgpub")])' | grep -o 'K=.*' | cut -d= -f2-)" = "$k0" ] && ok "manager takes over the key of the existing wg-admin (r1)" || bad "key not taken over"
[ "$(wgpub 3)" = "$k0" ] && [ "$(wgpub 1)" = "$k0" ] && ok "r2 and cm1 have the same key after the secret push" || bad "keys differ: r2 $(wgpub 3) cm1 $(wgpub 1)"
[ "$(wgstate 2)" = "an/aus" ] && [ "$(wgstate 3)" = "aus/an" ] && [ "$(wgstate 1)" = "aus/an" ] && ok "wg-admin on only on the master, backups with a route into the WG network" || bad "WG state r1 $(wgstate 2), r2 $(wgstate 3), cm1 $(wgstate 1)"
r 4 "/interface/wireguard/peers/add interface=wgc public-key=\"$k0\" endpoint-address=192.168.20.2 endpoint-port=13231 allowed-address=192.168.250.0/24,192.168.10.0/24 persistent-keepalive=5s; /ip/address/add address=192.168.250.2/24 interface=wgc; :foreach a in={\"192.168.10.2\";\"192.168.10.21\";\"192.168.10.22\";\"192.168.10.30\"} do={ /ip/route/add dst-address=(\$a . \"/32\") gateway=wgc }" >/dev/null
tunnel 192.168.10.21 && ok "tunnel: client reaches the master r1" || bad "tunnel to r1 does not work"
tunnel 192.168.10.22 && ok "tunnel: client reaches the backup r2 (answer via the MGMT VIP)" || bad "tunnel to r2 does not work"
tunnel 192.168.10.2 && ok "tunnel: client reaches the manager cm1 (backup)" || bad "tunnel to cm1 does not work"
# sw1 hat einen eigenen Ausgang (gw = Internet-Router), der das WG-Netz nicht kennt. inet ist zugleich der
# Client und nähme Antworten über das LAN an - die Regel wgleak verwirft sie wie ein fremder Internet-Router
r 4 '/ip/firewall/filter/add chain=input in-interface=ether2 dst-address=192.168.250.0/24 action=drop comment=wgleak' >/dev/null
expect 5 '[:len [/ip/route/find where comment="cfm:rt:wg" and dst-address="192.168.250.0/24" and gateway="192.168.10.1" and !disabled]] = 1' "sw1 (own exit): route into the WG network via the MGMT VIP"
tunnel 192.168.10.30 && ok "tunnel: client reaches sw1 (answer via the MGMT VIP instead of its own exit)" || bad "tunnel to sw1 does not work"
wgleak() { r 4 ':put ("P=" . [/ip/firewall/filter/get [find comment=wgleak] packets])' | grep -o 'P=[0-9]*' | tr -dc 0-9; }
[ "$(wgleak)" = 0 ] && ok "no answer to the WG network via the internet router" || bad "wgleak: $(wgleak) packets via the internet router"
[ "$(wgep)" = "192.168.20.2" ] && ok "endpoint of the client stays the VIP .20.2" || bad "endpoint of the client: $(wgep)"
# Selbstheilung: r2 bekommt von Hand einen anderen Schlüssel -> der Apply fordert den Secret-Push an (sv=0;
# geprüft am Log von r2, den Status könnte der Manager-Tick schon wieder überholt haben)
wglog() { r 3 ':put ("L=" . [:len [/log/find where message~"^cfm-XWG001 "]])' | grep -o 'L=[0-9]*' | tr -dc 0-9; }
xk=$(r 4 ':local i [/interface/wireguard/add name=wgx listen-port=51821]; :put ("K=" . [/interface/wireguard/get $i private-key]); /interface/wireguard/remove $i' | grep -o 'K=.*' | cut -d= -f2-)
r 3 "/interface/wireguard/set [find name=wg-admin] private-key=\"$xk\"" >/dev/null
for _ in $(seq 1 40); do r 3 ':put [:len [/system/script/job/find where script="cfm-agent"]]' | tail -1 | grep -qx 0 && break; sleep 3; done
l0=$(wglog); t0=$(stat r2 t); mgr '$cfmPush host=r2 force=yes' >/dev/null
for _ in $(seq 1 60); do [ "$(statw r2 t)" != "$t0" ] && break; sleep 4; done
[ "$(wglog)" -gt "${l0:-0}" ] && ok "r2 with a foreign key: apply requests the secret push" || bad "r2: no request in the log ($l0 -> $(wglog))"
mgr '$cfmSecretPush host=r2' >/dev/null; sleep 2
[ "$(wgpub 3)" = "$k0" ] && ok "r2 has the shared key again after the secret push" || bad "r2 key $(wgpub 3)"

step "5c. Asymmetric routing into the internet (DR3.2)"
# Ausgangslage ohne Schalter: Hinweg über die VIP, Antwort direkt vom Internet-Router -> r1 sieht nur
# eine Richtung und verwirft die Folgepakete als invalid (Befund am Standort 2026-10-31)
r 5 '/ip/route/add dst-address=198.51.100.1/32 gateway=192.168.20.2 comment=lab-asym; /ip/route/add dst-address=192.168.99.1/32 gateway=192.168.20.2 comment=lab-asym2' >/dev/null
r 4 '/ip/address/add address=192.168.99.1/32 interface=lo' >/dev/null
i0=$(invdrop 2); a=$(asymtcp); i1=$(invdrop 2)
[ "$a" = err ] && [ "${i1:-0}" -gt "${i0:-0}" ] && ok "without asymRouting: TCP via the VIP into the internet dropped as invalid" || bad "Ausgangslage: fetch $a, invalid $i0 -> $i1"
i0=$(invdrop 2); a=$(asymtcp 192.168.99.1); i1=$(invdrop 2)
[ "$a" = err ] && [ "${i1:-0}" -gt "${i0:-0}" ] && ok "without asymRouting: TCP via the VIP to the network behind the internet router dropped as invalid (finding 2026-11-12)" || bad "Ausgangslage 192.168.99.1: fetch $a, invalid $i0 -> $i1"
expect 2 '[:len [/ip/firewall/raw/find where comment~"^cfm:"]] = 0' "r1: no raw rule of cfm without the switch"
# als Liste (DR3.2.1): Internet, das "VPN-Netz" des Internet-Routers und das Netz von site2 (Schritt 5d: bekommt
# einen Standort-Tunnel, dann lassen die Router es aus)
mgr ':local f [/file/find name="cfm/work/vlans.rsc"]; /file/set $f contents=([/file/get $f contents] . ":set (\$cfmVlans->\"20\"->\"asymRouting\") {\"internet\";\"192.168.99.0/24\";\"192.168.77.0/24\"}\n")' >/dev/null
mgr '$cfmRelease all=yes' >/dev/null
for n in r1 r2 cm1 sw1; do case $n in r1) vm=2;; r2) vm=3;; cm1) vm=1;; sw1) vm=5;; esac; agentwait $vm 3 $n || bad "$n: v3 not applied"; done
for i in 2 3 1; do
  expect $i '[:len [/ip/firewall/raw/find where comment~"^cfm:raw:" and action=notrack and src-address="192.168.20.0/24" and dst-address-list="!cfm-private" and in-interface-list="WAN"]] = 1' "vm$i: notrack rule for LAN -> internet"
  expect $i '[:len [/ip/firewall/raw/find where comment~"^cfm:raw:" and action=notrack and src-address="192.168.20.0/24" and in-interface-list="WAN" and (dst-address="192.168.99.0/24" or dst-address="192.168.77.0/24")]] = 2' "vm$i: notrack rules for LAN -> 192.168.99.0/24 and 192.168.77.0/24 (DR3.2.1)"
done
expect 5 '[:len [/ip/firewall/raw/find where comment~"^cfm:"]] = 0' "sw1 (without role router): no raw rule"
i0=$(invdrop 2)
[ "$(asymtcp)" = ok ] && ok "with asymRouting: TCP via the VIP into the internet" || bad "with asymRouting: TCP via the VIP does not work"
[ "$(asymtcp 192.168.99.1)" = ok ] && ok "with asymRouting network: TCP via the VIP to the network behind the internet router (DR3.2.1)" || bad "with asymRouting network: TCP to 192.168.99.1 does not work"
[ "$(invdrop 2)" = "$i0" ] && ok "with asymRouting: no invalid drop on the master" || bad "invalid-Drop am Master: $i0 -> $(invdrop 2)"
[ "$(pings 4 '192.168.30.77 src-address=192.168.20.1')" -ge 4 ] && [ "$(pings 4 '198.51.100.1 vrf=guest')" -ge 4 ] && ok "with asymRouting: LAN -> IoT and guest -> internet (NAT) unchanged" || bad "asymRouting disturbs LAN -> IoT or guest NAT"
ASYM=1

step "5d. Site coupling (DR4.3) and DynDNS (DR4.4)"
# Gegenstelle "site2" auf inet: wgs in der VRF site2 mit 192.168.77.1/24, lauscht auf 13232 (für die Router
# erreichbar als 198.51.100.1 = Name site2.lab aus dem DNS von inet). Der Endpoint der Gegenstelle ist die VIP
# .20.2:13232 (dst-nat auf den Master). inet bekommt die "Fritz!Box-Route" 192.168.77.0/24 -> VIP für Antworten aus dem LAN
r 4 '/interface/wireguard/add name=wgs listen-port=13232; /ip/vrf/add name=site2 interfaces=wgs; /ip/dns/set allow-remote-requests=yes; /ip/dns/static/add name=site2.lab address=198.51.100.1; /ip/route/add dst-address=192.168.77.0/24 gateway=192.168.20.2' >/dev/null
sleep 3
r 4 '/ip/address/add address=192.168.77.1/24 interface=wgs' >/dev/null
spub=$(r 4 ':put ("K=" . [/interface/wireguard/get [find name=wgs] public-key])' | grep -o 'K=.*' | cut -d= -f2-)
rm -f "$LAB/ddns.jsonl"; python3 ./fake-ddns.py $((LABPORT+92)) "$LAB/ddns.jsonl" "lab:geheim" & dpid=$!
# erst vorbereitet ohne pubkey (DR4.3.1, wie am Standort: der Schlüssel der Gegenseite kommt mit deren erstem Release)
wgsite() { printf ':global cfmWg {"listenPort"=13231;"net"="192.168.250.0/24";"peers"={"adm"={"pubkey"="%s";"addr"=2}};"self"={"name"="lab";"ddns"={"type"="dyndns2";"url"="http://10.0.2.2:%s/nic/update";"name"="lab.dyn.example";"ipUrl"="http://10.0.2.2:%s/ip";"interval"="1m"}};"sites"={"site2"={"pubkey"="%s";"endpoint"="site2.lab:13232";"nets"={"192.168.77.0/24"};"domain"="site2.lab";"dns"="192.168.77.1"%s}}}\n' "$cpub" $((LABPORT+92)) $((LABPORT+92)) "$1" "${2:+;\"via\"=\"$2\"}" > "$LAB/wg-site.rsc"
  echo "put $LAB/wg-site.rsc cfm/work/wireguard.rsc" | put 1; }
wgsite ""
for n in r1 r2 cm1; do mgr ':local f [/file/find name="cfm/work/hosts/'$n'.rsc"]; /file/set $f contents=([/file/get $f contents] . ":set (\$cfmG->\"policy\"->\"site2\") \"lan,iot\"; :set (\$cfmG->\"policy\"->\"lan\") \"iot,guest,wan,site2\"\n")' >/dev/null; done
# Prüfung: Standort als Zone in der Policy, Warnung ohne Zugang im Vault; Fehlerfälle
out=$(mgr ':global cfmCheck; :local c [$cfmCheck]; :put ("E=" . [:len ($c->"err")]); :foreach e in=($c->"err") do={ :put ("ERR " . $e) }; :foreach e in=($c->"warn") do={ :put ("W " . $e) }')
echo "$out" | grep -q "^E=0" && echo "$out" | grep -q "W cfm-CHK031 " && ok "check: zone site2 in the policy ok, note on ddns.auth" || { bad "check site coupling"; echo "$out" | head -6; }
out=$(mgr ':global e2eW5d [/file/get [/file/find name="cfm/work/wireguard.rsc"] contents]; :global cfmCheck; /file/set [/file/find name="cfm/work/wireguard.rsc"] contents=($e2eW5d . ":set (\$cfmWg->\"sites\"->\"Lan\") {\"nets\"={\"192.168.20.0/24\";\"x\"};\"port\"=13231;\"endpoint\"=\"a b:x\";\"domain\"=\"q.example\";\"via\"=\"fritz\"}\n:set (\$cfmWg->\"self\"->\"ddns\"->\"type\") \"ftp\"\n"); :local c [$cfmCheck]; :foreach e in=($c->"err") do={ :put ("ERR " . $e) }; :foreach e in=($c->"warn") do={ :put ("W " . $e) }')
n=0; for m in "$(txr CHK007 sw='.*sites Lan: ')" "$(txr CHK013 sw='.*sites Lan: ' n=192.168.20.0/24 vid=20)" "$(txr CHK012 sw='.*sites Lan: ' n=x)" "$(txr CHK016 sw='.*sites Lan: ' sp=13231 sp2=listenPort)" "$(txr CHK018 sw='.*sites Lan: ' ep='a b:x')" "$(txr CHK022 sw='.*sites Lan: ')" "W cfm-CHK010 .*Lan" "$(txr CHK028 dw='.*self.ddns: ' dt=ftp)" "$(txr CHK233 sw='.*sites Lan: ' via=fritz)"; do echo "$out" | grep -q "$m" && n=$((n+1)); done
[ $n = 9 ] && ok "check: site name, networks, port, endpoint, domain without dns, pubkey, ddns type, via (9 messages)" || { bad "check site error cases: $n/9"; echo "$out" | grep -E "Lan|ddns" | head -9; }
mgr ':global e2eW5d; /file/set [/file/find name="cfm/work/wireguard.rsc"] contents=$e2eW5d' >/dev/null
mgr '$cfmSecret key=ddns.auth value="lab:geheim"' >/dev/null
mgr '$cfmRelease all=yes' >/dev/null
for n in r1 r2 cm1 sw1; do case $n in r1) vm=2;; r2) vm=3;; cm1) vm=1;; sw1) vm=5;; esac; agentwait $vm 4 $n || bad "$n: v4 not applied ($(stat $n res))"; done
mgr '$cfmSecretPush' >/dev/null; sleep 3
k1=$(mgr ':global cfmJson; :put ("K=" . [:tostr ([$cfmJson "cfm/meta/vault.dat"]->"wgsitepub")])' | grep -o 'K=.*' | cut -d= -f2-)
[ -n "$k1" ] && [ "$(sitepub 2)" = "$k1" ] && [ "$(sitepub 3)" = "$k1" ] && [ "$(sitepub 1)" = "$k1" ] && ok "wg.site created (wgsitepub), the same key on r1, r2, cm1 after the secret push" || bad "site key: vault $k1, r1 $(sitepub 2), r2 $(sitepub 3), cm1 $(sitepub 1)"
# vorbereitet (DR4.3.1): Interface, Zone und Port ja; keine Routen, keine DNS-Weiterleitung, asymRouting für 77 bleibt
for i in 2 3 1; do
  expect $i '[:len [/interface/wireguard/find where name="wg-site-site2"]] = 1 and [:len [/interface/wireguard/peers/find where comment~"^cfm:wgp:site:"]] = 0 and [:len [/ip/route/find where comment~"^cfm:rt[sb]:site2"]] = 0 and [:len [/ip/dns/static/find where comment~"^cfm:dnssite:"]] = 0 and [:len [/interface/list/member/find where list="Z-site2"]] = 1' "vm$i: site2 without pubkey only prepared - interface and zone, no routes, no DNS forwarding (DR4.3.1)"
done
expect 2 '[:len [/ip/firewall/raw/find where comment~"^cfm:raw:" and dst-address="192.168.77.0/24"]] = 1' "r1: notrack for 192.168.77.0/24 stays as long as the tunnel has no pubkey"
expect 5 '[:len [/ip/route/find where comment~"^cfm:rt:site:"]] = 0' "sw1 (own exit): no route to the site without pubkey"
# Probelauf (TODO 111): Router meldet XST003, $cfmCheck schon CHK010 - die Ausgabe zeigt es einmal, mit Umlauten
out=$(mgr '$cfmPlan host=r1')
echo "$out" | grep -q "# Plan r1" && [ "$(echo "$out" | grep -c "cfm-CHK010")" = 1 ] && echo "$out" | grep -q "$(txr CHK010 sw='.*')" && ! echo "$out" | grep -q "cfm-XST003" && expect 1 '[:typeof [:find [/file/get [/file/find name="cfm/state/r1/plan.txt"] contents] "cfm-XST003"]] = "num"' "\$cfmPlan: router warning XST003 in the plan, in the output only CHK010 from the manager (with umlauts)" || { bad "\$cfmPlan: Dublette XST003/CHK010"; echo "$out" | grep -E "CHK010|XST003|Plan r1" | head -4; }
# über den Internet-Router (DR4.3.2, via=wan): DNS-Weiterleitung und DNS aus den Netzen des Standorts am WAN,
# weiter ohne Tunnel und Routen, ohne Warnung. Anfrage vom Internet-Router mit Quelle im Standort-Netz (src-nat)
wgsite "" wan
out=$(mgr ':global cfmCheck; :local c [$cfmCheck]; :put ("E=" . [:len ($c->"err")]); :foreach e in=($c->"warn") do={ :put ("W " . $e) }')
echo "$out" | grep -q "^E=0" && ! echo "$out" | grep -q "W cfm-CHK010 " && ok "check: via=wan without pubkey without warning CHK010 (DR4.3.2)" || { bad "check via=wan"; echo "$out" | grep -E "^E=|CHK010|CHK23" | head -4; }
mgr '$cfmRelease all=yes' >/dev/null
for n in r1 r2 cm1 sw1; do case $n in r1) vm=2;; r2) vm=3;; cm1) vm=1;; sw1) vm=5;; esac; agentwait $vm 5 $n || bad "$n: v5 not applied ($(stat $n res))"; done
for i in 2 3 1; do
  expect $i '[/ip/dns/static/get [find where comment="cfm:dnssite:site2"] forward-to] = "192.168.77.1" and [:len [/ip/route/find where comment~"^cfm:rt[sb]:site2"]] = 0 and [:len [/interface/wireguard/peers/find where comment~"^cfm:wgp:site:"]] = 0 and [:len [/ip/firewall/filter/find where comment~"^cfm:fw" and chain=input and in-interface-list="WAN" and src-address="192.168.77.0/24" and dst-port="53" and action=accept]] = 2' "vm$i: via=wan - DNS forwarding site2.lab and DNS from 192.168.77.0/24 on the WAN (udp+tcp), still without peer and routes (DR4.3.2)"
  # TODO 128: answers of the VIP to the site network via the table cfm-wan (default via the WAN gateway)
  expect $i '[/routing/table/get [find where name="cfm-wan" and comment="cfm:rtab:wan"] fib] and [:len [/ip/route/find where comment="cfm:rtw:wan" and routing-table="cfm-wan" and dst-address="0.0.0.0/0" and gateway="192.168.20.1"]] = 1 and [:len [/ip/firewall/mangle/find where comment~"^cfm:mgl:site:site2:0:" and chain=output and action=mark-routing and new-routing-mark="cfm-wan" and src-port="53" and dst-address="192.168.77.0/24"]] = 2' "vm$i: via=wan - table cfm-wan, route via the WAN gateway, mark-routing for answers from port 53 to 192.168.77.0/24 (udp+tcp, TODO 128)"
done
out=$(mgr '$cfmShow host=r1')
echo "$out" | grep -q "$(txr SHW071 t='.*site2.*')" && ! echo "$out" | grep -q "192.168.77.0/24 -> " && ok "\$cfmShow: site2 via the internet router, no route proposal" || { bad "\$cfmShow via=wan"; echo "$out" | grep -A1 "site2" | head -4; }
dn=$(r 2 ':put [/ip/dns/static/get [:pick [find where comment~"#cfm:dns:" and type="A"] 0] name]' | tail -1)
# query from the internet router with source $1 (src-nat) to the VIP. A new NAT rule only takes effect after a moment (before
# that, queries left without NAT with source .20.1 and were answered - false green, 2026-12-18) -> :delay 2s.
# Also checked: whether the rule rewrote the query (counter); plus the ARP entry on the master:
# without TODO 128, r1 looks for the source on vrrp20 via ARP and the answer is lost
wandnsq() { r 4 "/ip/firewall/nat/remove [find comment=lab-dns]; /ip/firewall/nat/add chain=srcnat dst-address=192.168.20.2 protocol=udp dst-port=53 action=src-nat to-addresses=$1 comment=lab-dns; :delay 2s; /ip/dns/cache/flush; :onerror e in={ :put (\"R=\" . [:resolve domain-name=$dn server=192.168.20.2]) } do={ :put \"R=err\" }; :put (\"N=\" . [/ip/firewall/nat/get [find comment=lab-dns] packets])" | grep -o '[RN]=.*' | tr '\n' ' '; }
a=$(wandnsq 192.168.98.9); b=$(wandnsq 192.168.77.9)
[ -n "$dn" ] && ! echo "$a" | grep -q "R=[0-9]" && echo "$a" | grep -q "N=[1-9]" && echo "$b" | grep -q "R=[0-9]" && echo "$b" | grep -q "N=[1-9]" && ok "DNS via the internet router: $dn answered via the VIP from 192.168.77.9 (TODO 128), not from 192.168.98.9 (no site network)" || { bad "DNS via the internet router: $dn from .98.9 $a, from .77.9 $b"; r 2 '/ip/arp/print terse where address~"192.168.77"' | head -2; }
r 4 '/ip/firewall/nat/remove [find comment=lab-dns]' >/dev/null
# jetzt mit dem Schlüssel der Gegenstelle; via=wan bleibt stehen -> ohne Wirkung, Hinweis in der Prüfung
wgsite "$spub" wan
out=$(mgr ':global cfmCheck; :local c [$cfmCheck]; :put ("E=" . [:len ($c->"err")]); :foreach e in=($c->"warn") do={ :put ("W " . $e) }')
echo "$out" | grep -q "^E=0" && echo "$out" | grep -q "W cfm-CHK040 .*VLAN 20.*192.168.77.0/24.*site2" && ok "check: asymRouting network = network of a site with pubkey -> warning (DR3.2.1)" || { bad "check asymRouting against sites"; echo "$out" | grep -i "asym\|^E=" | head -4; }
echo "$out" | grep -q "$(txr CHK234 sw='.*site2: ')" && ok "check: via=wan with pubkey -> note (DR4.3.2)" || { bad "check via=wan with pubkey"; echo "$out" | grep -E "site2" | head -4; }
mgr '$cfmRelease all=yes' >/dev/null
for n in r1 r2 cm1 sw1; do case $n in r1) vm=2;; r2) vm=3;; cm1) vm=1;; sw1) vm=5;; esac; agentwait $vm 6 $n || bad "$n: v6 not applied ($(stat $n res))"; done
for i in 2 3 1; do expect $i '[:len [/ip/firewall/filter/find where comment~"^cfm:fw" and src-address="192.168.77.0/24"]] = 0 and [:len [/ip/firewall/mangle/find where comment~"^cfm:mgl:"]] = 0 and [:len [/ip/route/find where comment="cfm:rtw:wan"]] = 0 and [:len [/routing/table/find where name="cfm-wan"]] = 0' "vm$i: with pubkey no DNS allow rule on the WAN for 192.168.77.0/24 any more (DR4.3.2), table cfm-wan with route and mark-routing cleaned up (TODO 128)"; done
for i in 2 3 1; do
  expect $i '[:len [/ip/firewall/raw/find where comment~"^cfm:raw:" and dst-address="192.168.77.0/24"]] = 0 and [:len [/ip/firewall/raw/find where comment~"^cfm:raw:" and dst-address="192.168.99.0/24"]] = 1 and [:len [/ip/firewall/raw/find where comment~"^cfm:raw:"]] = 2' "vm$i: notrack for 192.168.77.0/24 goes away with the tunnel, internet and 192.168.99.0/24 stay (DR3.2.1)"
done
expect 2 '[:len [/log/find where message~"^cfm-RTR005 .*192.168.77.0/24.*site2"]] >= 1' "r1: warning in the log (asymRouting network through the tunnel)"
[ "$(sitestate 2)" = "an/tun" ] && [ "$(sitestate 3)" = "aus/vip" ] && [ "$(sitestate 1)" = "aus/vip" ] && ok "wg-site-site2 on only on the master r1 (route through the tunnel), backups route via the MGMT VIP (distance 10)" || bad "site state r1 $(sitestate 2), r2 $(sitestate 3), cm1 $(sitestate 1)"
expect 2 '[:tostr [/interface/wireguard/peers/get [find where comment~"^cfm:wgp:site:site2"] endpoint-address]] = "198.51.100.1" and [/interface/wireguard/peers/get [find where comment~"^cfm:wgp:site:site2"] endpoint-port] = 13232 and [:tostr [/interface/wireguard/peers/get [find where comment~"^cfm:wgp:site:site2"] allowed-address]] = "192.168.77.0/24"' "r1: peer with endpoint site2.lab resolved via the upstream (198.51.100.1:13232), allowed-address = networks of the site"
expect 2 '[:len [/ip/firewall/nat/find where comment~"^cfm:nat" and action=dst-nat and dst-address="192.168.20.2" and dst-port="13232" and to-addresses="192.168.20.251"]] = 1' "r1: dst-nat VIP:13232 to its own address (the remote side stays on the VIP)"
expect 2 '[:len [/system/scheduler/find where name="cfm-wgsite" and comment~"^cfm:"]] = 1 and [:len [/system/script/find where name="cfm-wgsite" and source~"site2.lab"]] = 1 and [:len [/interface/list/member/find where list="Z-site2" and interface="wg-site-site2"]] = 1 and [:len [/ip/firewall/filter/find where comment~"^cfm:fw" and chain=input and protocol="udp" and dst-port="13232" and action=accept]] = 1' "r1: script cfm-wgsite (resolve names again), wg-site-site2 in Z-site2, UDP 13232 open"
expect 2 '[/ip/dns/static/get [find where name="site2.lab" and type="FWD"] forward-to] = "192.168.77.1" and [/ip/dns/static/get [find where name="site2.lab" and type="FWD"] match-subdomain]' "r1: names *.site2.lab go to 192.168.77.1 through the tunnel"
expect 5 '[:len [/ip/route/find where comment="cfm:rt:site:site2:0" and dst-address="192.168.77.0/24" and gateway="192.168.10.1" and !disabled]] = 1' "sw1 (own exit): route to the site via the MGMT VIP"
r 4 "/interface/wireguard/peers/add interface=wgs public-key=\"$k1\" endpoint-address=192.168.20.2 endpoint-port=13232 allowed-address=192.168.20.0/24,192.168.30.0/24,192.168.40.0/24,192.168.10.0/24 persistent-keepalive=5s; :foreach a in={\"192.168.20.0/24\";\"192.168.30.0/24\";\"192.168.40.0/24\";\"192.168.10.0/24\"} do={ /ip/route/add dst-address=\$a gateway=wgs@site2 routing-table=site2 }" >/dev/null
sitetunnel 192.168.30.77 && ok "tunnel: site2 reaches the IoT client (policy site2 -> iot)" || bad "tunnel site2 -> IoT does not work"
sitetunnel 192.168.20.1 && ok "tunnel: site2 reaches the LAN (answer via the route on the internet router to the VIP)" || bad "tunnel site2 -> LAN does not work"
[ "$(pings 4 '192.168.40.77 vrf=site2 src-address=192.168.77.1')" = 0 ] && ok "site2 -> guest blocked (not in the policy)" || bad "site2 -> guest open"
[ "$(pings 4 '192.168.77.1 src-address=192.168.20.1')" -ge 4 ] && ok "LAN -> site2 allowed (destination through the tunnel)" || bad "LAN -> site2 does not work"
[ "$(pings 4 '192.168.77.1 vrf=iot')" = 0 ] && ok "IoT -> site2 blocked" || bad "IoT -> site2 open"
# Ziel sw1 (Forward), nicht die MGMT-Adresse des Routers selbst (input nimmt ICMP immer an)
[ "$(pings 4 '192.168.10.30 vrf=site2 src-address=192.168.77.1')" = 0 ] && ok "site2 -> MGMT blocked (sw1)" || bad "site2 -> MGMT open"
# DynDNS: Skript und Scheduler auf allen Routern, Update nur vom Master (r1) - der Name löst nicht auf, also jede Minute
expect 2 '[:len [/system/scheduler/find where name="cfm-ddns" and interval=1m]] = 1 and [:len [/system/script/find where name="cfm-ddns" and source~"lab.dyn.example"]] = 1 and [/ppp/secret/get [find where name="cfm:ddns"] password] = "lab:geheim"' "r1: script cfm-ddns, access from the vault (cfm:ddns)"
r 2 '/system/script/run cfm-ddns' >/dev/null; sleep 2
grep -q '"hostname": "lab.dyn.example", "myip": "127.0.0.1", "auth": "lab:geheim", "ua": "cfm-ddns/1"' "$LAB/ddns.jsonl" 2>/dev/null && ok "DynDNS: update with hostname, myip (from ipUrl) and HTTP basic arrived at the provider" || { bad "DynDNS update missing"; cat "$LAB/ddns.jsonl" 2>/dev/null | tail -2; r 2 '/log/print where message~"^cfm-XDD"' | tail -3; }
n0=$(wc -l < "$LAB/ddns.jsonl" 2>/dev/null || echo 0); r 3 '/system/script/run cfm-ddns' >/dev/null; sleep 2
[ "$(wc -l < "$LAB/ddns.jsonl")" = "$n0" ] && ok "DynDNS: the backup r2 sends no update" || bad "r2 sent a DynDNS update"
expect 2 '[:len [/log/find where message~"^cfm-XDD006 .*lab.dyn.example -> 127.0.0.1"]] >= 1' "r1: log line on the DynDNS update"

step "6. Failure: r1 loses the uplink -> r2 takes over"
# DHCP/WG schaltet on-master erst nach 5 s ein (DR1.5)
r 2 '/interface/ethernet/disable ether2' >/dev/null; sleep 10
state 3 r2 2
policy r2
[ "$(wgstate 3)" = "an/aus" ] && ok "r2 now holds the tunnel (wg-admin on, route off)" || bad "WG state r2 $(wgstate 3)"
tunnel 192.168.10.22 && tunnel 192.168.10.2 && ok "tunnel after the switchover: client reaches r2 and cm1 via the same VIP" || bad "tunnel dead after the switchover"
tunnel 192.168.10.30 && ok "tunnel after the switchover: client reaches sw1 (via the MGMT VIP, now r2)" || bad "tunnel to sw1 dead after the switchover"
[ "$(sitestate 3)" = "an/tun" ] && [ "$(sitestate 1)" = "aus/vip" ] && ok "site coupling: r2 now holds the tunnel wg-site-site2, cm1 keeps routing via the VIP" || bad "site state r2 $(sitestate 3), cm1 $(sitestate 1)"
sitetunnel 192.168.30.77 && ok "site coupling after the switchover: site2 reaches the IoT client via r2" || bad "site tunnel dead after the switchover"

step "7. Return: r1 back online -> preemption, VIPs reachable afterwards"
r 2 '/interface/ethernet/enable ether2' >/dev/null; sleep 10
state 2 r1
# Forum-Befund (7.24.4, CCR2004): VIP nach Preemption nicht erreichbar - hier 10 Pings über 2 s
[ "$(r 4 ':put [/ping 192.168.20.2 count=10 interval=200ms]' | tail -1 | tr -dc 0-9)" = 10 ] && ok "VIP .20.2 after preemption without loss" || bad "VIP .20.2 after preemption with loss"
policy r1
[ "$(wgstate 2)" = "an/aus" ] && [ "$(wgstate 3)" = "aus/an" ] && ok "after the return: tunnel on r1 again, r2 with route" || bad "WG state r1 $(wgstate 2), r2 $(wgstate 3)"
tunnel 192.168.10.22 && tunnel 192.168.10.21 && ok "tunnel after the preemption: client reaches r1 and r2" || bad "tunnel dead after the preemption"
[ "$(sitestate 2)" = "an/tun" ] && [ "$(sitestate 3)" = "aus/vip" ] && ok "site coupling after the preemption: tunnel on r1 again, r2 via the VIP" || bad "site state r1 $(sitestate 2), r2 $(sitestate 3)"
# neuer Handshake nach dem Rückwechsel: bis zu 80 s (Keepalive der Gegenstelle 5 s, der Router 25 s)
sitetunnel 192.168.30.77 && ok "site coupling after the preemption: site2 reaches the IoT client via r1" || bad "site tunnel dead after the preemption"

step "7b. Short master excursion of a backup (DR1.5)"
# Wie beim Start eines Backups am Standort: r2 hört den Master 3 s nicht (VRRP-Werbung in raw verworfen),
# wird selbst Master und hört ihn dann wieder. DHCP und WG dürfen dabei nicht angehen.
x=$(r 3 '/ip/firewall/raw/add chain=prerouting protocol=vrrp action=drop comment=lab-split; :delay 3s; :local n 0; :foreach v in={"vrrp10";"vrrp20";"vrrp30";"vrrp40"} do={ :if ([/interface/vrrp/get [find name=$v] running]) do={ :set n ($n + 1) } }; :put ("M=" . $n . " D=" . [:len [/ip/dhcp-server/find where comment~"^cfm:dhcp" and !disabled]]); /ip/firewall/raw/remove [find comment=lab-split]')
echo "$x" | grep -q "M=4 D=0" && ok "r2 briefly master (advertisements dropped), DHCP still off meanwhile" || bad "r2 during the excursion: $(echo "$x" | grep -o 'M=.*')"
sleep 8
[ "$(dhcpon 3)" = 0 ] && [ "$(wgstate 3)" = "aus/an" ] && ok "after the excursion: r2 without DHCP and tunnel (on-master checks again after 5 s)" || bad "r2 after the excursion: DHCP $(dhcpon 3), WG $(wgstate 3)"
state 2 "r1 (nach dem Ausflug von r2)"

step "8. Reboot of the master r1"
r 2 '/system/reboot' >/dev/null 2>&1; sleep 10
state 3 "r2 (während r1 startet)" 2
waitssh 2; sleep 20
state 2 "r1 (nach dem Start)"
policy r1

step "9. Two routers fail -> cm1 (routerId 3) takes over"
r 2 '/interface/ethernet/disable ether2' >/dev/null; r 3 '/interface/ethernet/disable ether2' >/dev/null; sleep 10
state 1 cm1 2 3
policy cm1
r 2 '/interface/ethernet/enable ether2' >/dev/null; r 3 '/interface/ethernet/enable ether2' >/dev/null; sleep 10
state 2 "r1 (wieder)"

step "10. Idempotence of the routers and of sw1"
for n in r1 r2 cm1 sw1; do
  case $n in r1) vm=2;; r2) vm=3;; cm1) vm=1;; sw1) vm=5;; esac
  for _ in $(seq 1 40); do r $vm ':put [:len [/system/script/job/find where script="cfm-agent"]]' | tail -1 | grep -qx 0 && break; sleep 3; done
  t0=$(stat $n t); mgr "\$cfmPush host=$n force=yes" >/dev/null
  for _ in $(seq 1 60); do [ "$(statw $n t)" != "$t0" ] && break; sleep 4; done
  stat $n stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "$n: second apply without changes" || bad "$n idempotent: $(stat $n stats)"
done

step "11. asymRouting off again (DR3.2): raw rule disappears"
mgr ':local f [/file/find name="cfm/work/vlans.rsc"]; /file/set $f contents=([/file/get $f contents] . ":set (\$cfmVlans->\"20\"->\"asymRouting\") \"\"\n")' >/dev/null
mgr '$cfmRelease all=yes' >/dev/null
for n in r1 r2 cm1; do case $n in r1) vm=2;; r2) vm=3;; cm1) vm=1;; esac; agentwait $vm 7 $n || bad "$n: v7 not applied"; done
for i in 2 3 1; do expect $i '[:len [/ip/firewall/raw/find where comment~"^cfm:"]] = 0' "vm$i: notrack rule removed"; done
[ "$(asymtcp)" = err ] && ok "without asymRouting again: TCP via the VIP into the internet dropped (previous behavior)" || bad "TCP via the VIP still works after switching off"
[ "$(asymtcp 192.168.99.1)" = err ] && ok "without asymRouting again: TCP via the VIP to 192.168.99.1 dropped" || bad "TCP to 192.168.99.1 still works after switching off"

step "12. Site coupling off again: tunnel, routes, zone and scripts disappear"
printf ':global cfmWg {"listenPort"=13231;"net"="192.168.250.0/24";"peers"={"adm"={"pubkey"="%s";"addr"=2}}}\n' "$cpub" > "$LAB/wg-off.rsc"
echo "put $LAB/wg-off.rsc cfm/work/wireguard.rsc" | put 1
for n in r1 r2 cm1; do mgr ':local f [/file/find name="cfm/work/hosts/'$n'.rsc"]; /file/set $f contents=([/file/get $f contents] . ":set (\$cfmG->\"policy\"->\"site2\"); :set (\$cfmG->\"policy\"->\"lan\") \"iot,guest,wan\"\n")' >/dev/null; done
mgr '$cfmRelease all=yes' >/dev/null
for n in r1 r2 cm1 sw1; do case $n in r1) vm=2;; r2) vm=3;; cm1) vm=1;; sw1) vm=5;; esac; agentwait $vm 8 $n || bad "$n: v8 not applied ($(stat $n res))"; done
for i in 2 3 1; do expect $i '[:len [/interface/wireguard/find where name~"^wg-site-"]] = 0 and [:len [/interface/wireguard/peers/find where comment~"^cfm:wgp:site:"]] = 0 and [:len [/ip/route/find where comment~"^cfm:rt[sb]:"]] = 0 and [:len [/interface/list/find where name="Z-site2"]] = 0 and [:len [/ip/dns/static/find where comment~"^cfm:dnssite:"]] = 0 and [:len [/system/script/find where name~"^cfm-(wgsite|ddns)\$"]] = 0 and [:len [/system/scheduler/find where name~"^cfm-(wgsite|ddns)\$"]] = 0 and [:len [/interface/wireguard/find where name="wg-admin"]] = 1' "vm$i: site coupling and DynDNS removed, wg-admin stays"; done
expect 5 '[:len [/ip/route/find where comment~"^cfm:rt:site:"]] = 0' "sw1: route to the site removed"

step "13. Static lease: address to another MAC under a new name (hardware 2026-12-07, no rollback)"
# wie am Standort: Lease alt .114 -> neu .114 mit anderer MAC - das Anlegen scheiterte an der alten Lease
mgr ':local f [/file/find name="cfm/work/leases.rsc"]; /file/set $f contents=([/file/get $f contents] . ":set (\$cfmLeases->\"20\") {\"labpc2\"={\"mac\"=\"02:00:00:00:20:43\";\"ip\"=42}}\n")' >/dev/null
mgr '$cfmRelease all=yes' >/dev/null
for n in r1 r2 cm1; do case $n in r1) vm=2;; r2) vm=3;; cm1) vm=1;; esac
  agentwait $vm 9 $n && [ "$(stat $n res)" = ok ] && ok "$n: v9 applied (ok)" || bad "$n: v9 not applied ($(stat $n res))"
done
for i in 2 3 1; do expect $i '[:len [/ip/dhcp-server/lease/find where comment="cfm:lease:20:labpc2" and mac-address="02:00:00:00:20:43" and address="192.168.20.42"]] = 1 and [:len [/ip/dhcp-server/lease/find where comment="cfm:lease:20:labpc"]] = 0' "vm$i: lease labpc2 with new MAC on .42, labpc removed"; done
r 2 ':put [:len [/log/find where message~"^cfm-RTR006 "]]' | tail -1 | grep -qE "^[1-9]" && ok "r1: log names the removed lease (RTR006)" || bad "r1: no log line RTR006"
kill $dpid 2>/dev/null

step "14. Own DNS records (dns.rsc records, DN3.3): A, AAAA, CNAME, name with subdomains, move from post.rsc"
dom=$(r 2 ':put [/ip/dns/static/get [find comment="labpc2#cfm:dns:labpc2"] name]' | tail -1 | sed 's/^labpc2\.//')
[ -n "$dom" ] && ok "domain of the lab: $dom" || bad "domain not readable (entry dns:labpc2 missing)"
wf() { mgr ':local f [/file/find name="cfm/work/'"$1"'"]; :if ([:len $f] = 0) do={ /file/add name="cfm/work/'"$1"'" contents="" ; :delay 1s; :set f [/file/find name="cfm/work/'"$1"'"] }; /file/set $f contents="'"$2"'"' >/dev/null; }
rel() { mgr '$cfmRelease all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9; }
post='\$cfmEnsure m=\"/ip/dns/static\" k=\"post:dns:mosq\" p=({\"name\"=\"mosq.'"$dom"'\";\"address\"=\"192.168.20.60\";\"ttl\"=\"1d\"})\n'
# a) Prüfung: Name aus leases.rsc und Eintrag in einer post.rsc sind Fehler (RouterOS: "entry already exists")
wf dns.rsc ':global cfmDns {\"records\"={\"labpc2\"=\"10.0.0.9\";\"mosq\"=\"192.168.20.60\";\"bad\"={\"a\"=\"nas\"};\"null\"=\"0.0.0.0\"}}\n'
wf hosts/r1.post.rsc "$post"
ck=$(mgr '$cfmCheck')
echo "$ck" | grep -q "cfm-CHK223 .*labpc2" && ok "\$cfmCheck: name from leases.rsc (CHK223)" || bad "\$cfmCheck without CHK223"
echo "$ck" | grep -q "cfm-CHK230 .*mosq.*r1.post.rsc" && ok "\$cfmCheck: derselbe Name in hosts/r1.post.rsc (CHK230)" || bad "\$cfmCheck without CHK230"
echo "$ck" | grep -q "cfm-CHK228 .*bad" && ok "\$cfmCheck: a= with a name (CHK228)" || bad "\$cfmCheck without CHK228"
echo "$ck" | grep -q "cfm-CHK232 .*null" && ok "\$cfmCheck: 0.0.0.0 (RouterOS: bad A data, CHK232)" || bad "\$cfmCheck without CHK232"
# b) erst nur post.rsc, dann Umzug nach records im selben Release (cfm übernimmt den Eintrag)
wf dns.rsc ':global cfmDns ({})\n'
v=$(rel); for n in r1; do agentwait 2 "$v" r1 && [ "$(stat r1 res)" = ok ] && ok "r1: v$v with post entry ok" || bad "r1: v$v $(stat r1 res)"; done
expect 2 '[:len [/ip/dns/static/find where name="mosq.'"$dom"'" and comment="cfm:post:dns:mosq"]] = 1' "r1: mosq from post.rsc"
wf hosts/r1.post.rsc '# leer\n'
wf dns.rsc ':global cfmDns {\"records\"={\"mosq\"=\"192.168.20.60\";\"nas\"={\"192.168.20.5\";\"fd00:20::5\"};\"wiki\"=\"nas\";\"wild.example\"={\"a\"=\"192.168.20.7\";\"sub\"=\"yes\";\"ttl\"=\"1h\"}}}\n'
ck=$(mgr '$cfmCheck'); echo "$ck" | grep -q "^Prüfung: 0 Fehler\|^Check: 0 errors" && ok "\$cfmCheck: records without errors" || bad "\$cfmCheck: $(echo "$ck" | grep -m2 'CHK2[23]')"
v=$(rel)
for n in r1 r2 cm1; do case $n in r1) vm=2;; r2) vm=3;; cm1) vm=1;; esac
  agentwait $vm "$v" $n && [ "$(stat $n res)" = ok ] && ok "$n: v$v with records ok" || bad "$n: v$v $(stat $n res)"
done
expect 2 '[:len [/ip/dns/static/find where name="mosq.'"$dom"'"]] = 1 and [:len [/ip/dns/static/find where name="mosq.'"$dom"'" and comment~"cfm:dnsrec:"]] = 1' "r1: mosq taken over (one entry, now dnsrec)"
for i in 2 3 1; do
  expect $i '[:len [/ip/dns/static/find where name="nas.'"$dom"'" and type="A" and address=192.168.20.5]] = 1 and [:len [/ip/dns/static/find where name="nas.'"$dom"'" and type="AAAA"]] = 1 and [/ip/dns/static/get [find where name="wiki.'"$dom"'"] cname] = "nas.'"$dom"'" and [/ip/dns/static/get [find where name="wild.example"] match-subdomain] and [/ip/dns/static/get [find where name="wild.example"] ttl] = 1h' "vm$i: A, AAAA, CNAME, name with subdomains"
done
r 2 ':put ("R=" . [:resolve "wiki.'"$dom"'"] . "/" . [:resolve "x.wild.example"])' | grep -q "R=192.168.20.5/192.168.20.7" && ok "r1 resolves wiki (CNAME) and a subdomain of wild" || bad "r1: $(r 2 ':put [:resolve "wiki.'"$dom"'"]' | tail -1)"
# c) idempotent: zweiter Apply ohne Änderungen (ttl/match-subdomain kommen anders zurück, vgl. cache-size am Standort)
for _ in $(seq 1 40); do r 2 ':put ([:len [/system/script/job/find where script="cfm-agent"]] + [:len [/system/scheduler/find where name~"^cfm-(apfollow|mgr-follow)"]])' | tail -1 | grep -qx 0 && break; sleep 3; done
t0=$(stat r1 t); mgr '$cfmPush host=r1 force=yes' >/dev/null
for _ in $(seq 1 45); do [ "$(statw r1 t)" != "$t0" ] && break; sleep 4; done
r 2 ':local l [/log/find where message~"^cfm-APL070"]; :put [/log/get [:pick $l ([:len $l] - 1)] message]' | tail -1 | grep -q "add=0;rem=0;set=0" && ok "r1: renewed apply without changes" || bad "r1: erneuter Apply: $(r 2 ':local l [/log/find where message~"^cfm-APL070"]; :put [/log/get [:pick $l ([:len $l] - 1)] message]' | tail -1)"
# d) Eintrag fällt weg -> GC räumt ihn ab
wf dns.rsc ':global cfmDns {\"records\"={\"mosq\"=\"192.168.20.60\";\"nas\"={\"192.168.20.5\";\"fd00:20::5\"};\"wiki\"=\"nas\"}}\n'
v=$(rel); agentwait 2 "$v" r1 && agentwait 3 "$v" r2 >/dev/null
for i in 2 3; do expect $i '[:len [/ip/dns/static/find where name="wild.example"]] = 0 and [:len [/ip/dns/static/find where name="nas.'"$dom"'"]] = 2' "vm$i: removed entry cleaned up, the rest stays"; done

step "15. DNS self-service: a temporary unblock goes to the other routers (TODO 69, DN3.2.1)"
wf dns.rsc ':global cfmDns {\"log\"={\"memory\"=500};\"self\"={\"zones\"={\"lan\"};\"hours\"=1}}\n'
mgr '$cfmSecret key=user.dns value="Dns-Lab-2026"' >/dev/null
v=$(rel)
for n in r1 r2 cm1; do case $n in r1) vm=2;; r2) vm=3;; cm1) vm=1;; esac
  agentwait $vm "$v" $n && [ "$(stat $n res)" = ok ] && ok "$n: v$v with self-service ok" || bad "$n: v$v $(stat $n res)"
done
# The password was in the vault before the release, its version does not change any more: the role requests the
# secret push itself (sv=0, XDN003), the tick does it ($cfmSecretSync, here without waiting for mgrTick).
# dnsui <vm>: true if /ppp/secret cfm:dnsui carries the password from the vault and the user dns is enabled
dnsui() { r "$1" ':put ([:len [/ppp/secret/find where name="cfm:dnsui" and password="Dns-Lab-2026"]] = 1 and [:len [/user/find where name=dns and !disabled]] = 1)' | tail -1; }
ssync() { mgr ':global cfmSpTry ({}); :global cfmCollect; $cfmCollect; :global cfmSecretSync; $cfmSecretSync' >/dev/null; }
for i in 2 3 1; do expect $i '[:len [/log/find where message~"^cfm-XDN003 "]] >= 1' "vm$i: secret push requested (XDN003)"; done
ssync
for i in 2 3 1; do for _ in $(seq 1 10); do dnsui $i | grep -q true && break; sleep 3; done; dnsui $i | grep -q true && ok "vm$i: password there without a manual \$cfmSecretPush" || bad "vm$i: password of the self-service missing"; done
# update from a version without forwarding (second site 2026-12-24): user and SV are right, only cfm:dnsui is missing
r 3 '/ppp/secret/remove [find where name="cfm:dnsui"]' >/dev/null
svz() { r 3 ':put [/ppp/secret/get [find where name="cfm:key"] comment]' | tail -1; }
sv0=$(svz); t0=$(stat r2 t); mgr '$cfmPush host=r2 force=yes' >/dev/null
for _ in $(seq 1 45); do [ "$(statw r2 t)" != "$t0" ] && break; sleep 4; done
[ "$(svz)" != "$sv0" ] && svz | grep -q 'sv=0' && ok "r2: cfm:dnsui missing after the update - secret push requested" || bad "r2: no secret push requested ($sv0 -> $(svz))"
ssync
for _ in $(seq 1 10); do dnsui 3 | grep -q true && break; sleep 3; done
dnsui 3 | grep -q true && [ "$(svz)" = "$sv0" ] && ok "r2: password there after the tick, SV current again" || bad "r2: password after the tick ($(dnsui 3), $(svz))"
expect 2 '[:typeof [:find [/system/script/get [find name=cfm-dnsreq] source] ":local peers ({\"192.168.10.2\";\"192.168.10.22\"})"]] = "num" and [/system/script/get [find name=cfm-dnsreq] policy] ~ "sensitive" and [:len [/ppp/secret/find where name="cfm:dnsui" and comment="cfm-sys:dnsui"]] = 1' "r1: cfm-dnsreq knows cm1 and r2 (rpeer), password in /ppp/secret by secret push"
# request from cm1 to r1 via REST (like the bookmark), client 192.168.20.42
r 1 ':onerror e in={ :put ("B=" . ([/tool/fetch url="http://192.168.10.21/rest/execute" http-method=post http-header-field="Content-Type: application/json" http-data="{\"script\":\":log info \\\"cfm-dnsreq: heise.de 192.168.20.42\\\"; /system/script/run cfm-dnsreq\",\"as-string\":\"yes\"}" user=dns password="Dns-Lab-2026" output=user as-value]->"data")) } do={ :put ("B=ERROR " . $e) }' | grep -q "B=ERROR" && bad "REST request to r1 failed" || ok "REST request to r1 (heise.de)"
expect 2 '[:len [/ip/dns/static/find where name="heise.de" and comment~"^dnsui:tmp:[0-9]+ 192.168.20.42\$"]] = 1 and [:len [/log/find where message~"^cfm-XDQ011 .*heise.de.* 2 "]] = 1' "r1: heise.de unblocked and forwarded to 2 routers"
for i in 3 1; do
  # the neighbour works in the background (without as-string)
  for _ in $(seq 1 15); do r $i ':put [:len [/log/find where message~"^cfm-XDQ008:heise.de:"]]' | tail -1 | grep -qx 1 && break; sleep 1; done
  expect $i '[:len [/ip/dns/static/find where name="heise.de" and forward-to="cfm-upstream" and comment~"^dnsui:tmp:[0-9]+ 192.168.20.42\$"]] = 1 and [:len [/log/find where message~"^cfm-XDQ008:heise.de:"]] = 1 and [:len [/log/find where message~"^cfm-DNS010:"]] = 0' "vm$i: unblock taken over from r1 (same expiry, no notification of its own)"
done
u1=$(r 2 ':put [/ip/dns/static/get [find where name="heise.de"] comment]' | tail -1 | cut -d: -f3 | cut -d' ' -f1)
u2=$(r 3 ':put [/ip/dns/static/get [find where name="heise.de"] comment]' | tail -1 | cut -d: -f3 | cut -d' ' -f1)
[ -n "$u1" ] && [ "$u1" = "$u2" ] && ok "r2 has the same expiry as r1 ($u1)" || bad "expiry r1=$u1 r2=$u2"
# forwarded request that has expired: not taken over
r 3 ':log info "cfm-dnsfwd: alt.example 1 192.168.20.42"; /system/script/run cfm-dnsreq' >/dev/null
expect 3 '[:len [/ip/dns/static/find where name="alt.example"]] = 0 and [:len [/log/find where message~"^cfm-XDQ009:alt.example:"]] = 1' "r2: expired forward not taken over (XDQ009)"
r 3 '/system/script/run cfm-dnsreq' >/dev/null
expect 3 '[:len [/log/find where message~"^cfm-XDQ00[89]:"]] = 2' "r2: second run processes nothing twice"
wf dns.rsc ':global cfmDns ({})\n'
v=$(rel); agentwait 2 "$v" r1 >/dev/null; agentwait 3 "$v" r2 >/dev/null; agentwait 1 "$v" cm1 >/dev/null
for i in 2 3 1; do expect $i '[:len [/ip/dns/static/find where comment~"^dnsui:"]] = 0 and [:len [/ppp/secret/find where name="cfm:dnsui"]] = 0 and [:len [/system/script/find where name=cfm-dnsreq]] = 0' "vm$i: without self-service unblocks, password and script are gone"; done

echo; echo "Result: $pass ok, $fail failed"; [ $fail -eq 0 ]
