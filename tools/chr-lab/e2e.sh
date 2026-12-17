#!/usr/bin/env bash
# ------------------------------------------------------------------
# Ende-zu-Ende-Test des cfm-Frameworks im CHR-Labor.
#   vm1 = cm1 (Primary-Manager)   vm2 = sw1 (Testgerät)   vm3 = cm2 (Backup-Manager)
# Stern-Topologie (lab.sh): cm1 ether2/ether3 <-> sw1/cm2 ether2 (Trunks, MGMT-VLAN 10),
# ether1 ist der SSH-Zugang vom Host (QEMU-User-Net, 10.0.2.0/24 = mgmtExtra).
#
#   ./e2e.sh [fresh]      fresh = VM-Disks neu aus dem CHR-Image
# Voraussetzung: CHR-Image in $LAB (siehe lab.sh).
# ------------------------------------------------------------------
set -uo pipefail
cd "$(dirname "$0")"
ROOT=$(cd ../.. && pwd)
# Sprache der Ausgaben (DG1.7.2): CFM_LANG, sonst lang im Overlay seed. Die Muster prüfen IDs und Werte;
# übersetzte Präfixe und ganze Texte ohne ID holt tx aus den Tabellen, txr/txe bauen daraus grep-Muster (BRE/ERE,
# fehlende Werte als ".*").
LANGX=${CFM_LANG:-$(cat seed/lang)}
tx() { python3 "$ROOT/tools/i18n.py" text --lang "$LANGX" "$@"; }
txr() { python3 "$ROOT/tools/i18n.py" text --lang "$LANGX" --re "$@"; }
txe() { python3 "$ROOT/tools/i18n.py" text --lang "$LANGX" --ere "$@"; }
# Quelldatei mit eingesetzten Texten (wie upload-seed.sh sie hochlädt), für Dateien, die der Test selbst hochlädt
built() { python3 "$ROOT/tools/i18n.py" expand --lang "$LANGX" "$1"; }
FEHLER=$(tx CHK063 x=); WARNUNG=$(tx CHK062 w=); HINWEIS=$(tx CHK064 x=)
# Kopfzeile von $cfmStatus (Spaltenbreiten je Sprache verschieden)
KOSTEN=$(tx SCN013 r= cs= | awk '{print $NF}'); VORSCHLAG=$(tx SCN015 md= r= s= | awk '{print $1}')
STKOPF="$(tx MGR050)  *$(tx MGR051) *$(tx MGR052) *$(tx MGR053) *$(tx MGR054)  *SV  RouterOS  *$(tx MGR055)"
export LAB=${LAB:-${XDG_CACHE_HOME:-$HOME/.cache}/cfm-chr-lab}
export LABPORT=${LABPORT:-2200} LABSOCK=${LABSOCK:-12000}
O=(-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR)
pass=0; fail=0
ok()   { echo "  ✔ $*"; pass=$((pass+1)); }
bad()  { echo "  ✘ $*"; fail=$((fail+1)); }
# E2E_BIS=<Schrittanfang> (z.B. "14d."): vor diesem Schritt anhalten, VMs laufen weiter (Fehlersuche von Hand).
# E2E_DISKLOG=1: cm2 schreibt cfm-Meldungen ab Schritt 9 zusätzlich auf die Disk (e2elog.*.txt, übersteht Neustarts)
step() {
  if [ -n "${E2E_BIS:-}" ] && [[ "$1" == "$E2E_BIS"* ]]; then
    echo; echo "== Halt vor: $* (E2E_BIS)"; echo; echo "Ergebnis: $pass ok, $fail fehlgeschlagen"; exit 0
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
mgr()  { r 1 "/system script run cfm-mgr; $1"; }      # Manager-Funktion auf cm1
waitssh() { for _ in $(seq 1 60); do r "$1" ':put up' | grep -q up && return 0; sleep 2; done; return 1; }
expect() { # expect <vm> '<ros-ausdruck, der true liefert>' <beschreibung>
  if r "$1" ":put ($2)" | grep -q true; then ok "$3"; else bad "$3"; fi; }
stat() { mgr ':global cfmJson; :put [:tostr ([$cfmJson "cfm/state/'"$1"'/status.dat"]->"'"$2"'")]' | tail -1; }
# Spiegel auf cm2 sofort anstoßen: als User cfm (dessen Schlüssel braucht der SFTP-Abruf) im Hintergrund,
# ssh-exec selbst liefe vorher in seine Zeitgrenze; Ergebnis in e2e-mir.txt auf cm2. $1 = Versuche à 4 s (120)
mirror() { local f="e2e-mir-$RANDOM.txt"
  mgr ':global cfmExec; $cfmExec ip=192.168.10.3 cmd=(":execute script=\"/system script run cfm-mgr; :global cfmMirT; :set cfmMirT 0; :global cfmMirror; /file/add name='"$f"' contents=(\\\"MIR=\\\" . [\\\$cfmMirror wait=yes])\"")' >/dev/null
  for _ in $(seq 1 "${1:-120}"); do o=$(r 3 ':onerror e in={ :put ("F=" . [/file/get '"$f"' contents]) } do={ :put none }' | tail -1); [ "${o#F=}" != "$o" ] && { echo "${o#F=}"; r 3 "/file/remove $f" >/dev/null; return; }; sleep 4; done; echo MIR=timeout; }
diag() { # diag <name>: Zustand von cm1 und sw1 nach $LAB/diag-<name>.txt (über ether1, unabhängig vom MGMT-Netz)
  { echo "### cm1 -> sw1"; r 1 ':put ("ping: " . [/ping 192.168.10.21 count=3]); /ip/arp/print where address~"192.168.10."; /interface/bridge/port/print; /interface/bridge/host/print where vid=10; /log/print where !(topics~"debug")'
    echo; echo "### sw1"; r 2 ':put ("ping: " . [/ping 192.168.10.2 count=3]); /ip/address/print; /interface/bridge/print; /interface/bridge/port/print; /interface/bridge/vlan/print; /ip/service/print; /system/script/job/print; /system/scheduler/print; /user/print; /log/print'
  } > "$LAB/diag-$1.txt" 2>&1; echo "    (Diagnose: $LAB/diag-$1.txt)"; }
cm2diag() { # cm2diag <name>: Wackler Backup-Manager (TODO, Bekannte Fehler): Log und Agent-Stand von cm2, meta/ des Spiegels,
  # Status von cm2 am Primary nach $LAB/diag-cm2-<name>-<zeit>.txt - nur aufgerufen, wenn im Abschnitt etwas rot wurde
  local f="$LAB/diag-cm2-$1-$(date +%H%M%S).txt"
  { echo "### cm2 Log"; r 3 '/log/print'
    echo; echo "### cm2 Jobs/Scheduler"; r 3 '/system/script/job/print; /system/scheduler/print'
    echo; echo "### cm2 meta/ und state.json"; r 3 '/file/print where name~"^cfm/meta"; :put [/file/get cfm/meta/rings.dat contents]; :put [/file/get cfm/state.json contents]'
    echo; echo "### cm2 Disk-Log (E2E_DISKLOG)"; r 3 ':foreach f in=[/file/find where name~"^e2elog"] do={ :put [/file/get $f contents] }'
    echo; echo "### cm1: Status von cm2 und Ringe"; mgr ':global cfmRead; :put [$cfmRead "cfm/state/cm2/status.dat"]; :put [$cfmRead "cfm/meta/rings.dat"]'
    echo; echo "### cm1 Log"; r 1 '/log/print where message~"cm2|Spiegel|mirror|Release"'
  } > "$f" 2>&1; echo "    (Diagnose cm2: $f)"; }
agentwait() { # warten bis Agent auf vm $1 v$2 gemeldet hat; $4 = Anzahl Versuche à 4 s (Standard 45 = 3 min)
  for _ in $(seq 1 "${4:-45}"); do mgr ':global cfmJson; :put [:tostr ([$cfmJson "cfm/state/'"$3"'/status.dat"]->"v")]' | grep -qx "$2" && return 0; sleep 4; done; return 1; }

if [ "${1:-}" = fresh ]; then
  step "VMs neu aufsetzen"
  ./lab.sh stop >/dev/null; rm -f "$LAB"/vm*.qcow2; ./lab.sh start 3
fi
for i in 1 2 3; do waitssh $i || { echo "vm$i nicht erreichbar"; exit 1; }; done

step "1. Seed auf cm1 + Manager-Bootstrap"
SFTP_OPTS="-i $LAB/lab_key ${O[*]}" SSH_ASKPASS="$LAB/askpass" SSH_ASKPASS_REQUIRE=force \
  "$ROOT/tools/upload-seed.sh" admin@127.0.0.1 --port $((LABPORT+10)) --overlay "$PWD/seed" --seed-inventory --all-features >/dev/null && ok "Seed hochgeladen" || bad "Seed hochladen fehlgeschlagen"
# clean="yes" (Standard): Reset auf leere Config, danach läuft der Bootstrap selbst weiter.
# post sichert den Host-Zugang über ether1 per DHCP-Client (CHR legt ihn nach dem Reset meist
# selbst wieder an, deshalb nur, wenn er fehlt).
sed -e 's/^:local uplink "ether1"/:local uplink "ether2"/' \
    -e 's|^:local post ""|:local post ":if ([:len [/ip/dhcp-client/find where interface=ether1]] = 0) do={ /ip/dhcp-client/add interface=ether1 disabled=no }"|' \
    <(python3 "$ROOT/tools/i18n.py" expand --lang "$LANGX" "$ROOT/bootstrap/bootstrap-manager.rsc") > "$LAB/bm.rsc"
echo "put $LAB/bm.rsc bootstrap-manager.rsc" | put 1
out=$(timeout 90 ./lab.sh ssh 1 '/import bootstrap-manager.rsc verbose=no' 2>&1 | tr -d '\r')   # Sitzung endet mit dem Reset
echo "$out" | grep -q "$(txr "BST008|BST009")" && ok "Manager-Bootstrap Stufe 1: Reset auf leere Config" || { bad "Manager-Bootstrap Stufe 1"; echo "$out" | tail -5; }
sleep 15; waitssh 1
for _ in $(seq 1 60); do r 1 ':put [:len [/log/find where message~"^cfm-BST025 "]]' | tail -1 | grep -qx 1 && break; sleep 5; done
if r 1 ':put [:len [/log/find where message~"^cfm-BST025 "]]' | tail -1 | grep -qx 1; then ok "Manager-Bootstrap Stufe 2 nach dem Reset"; else bad "Manager-Bootstrap Stufe 2"; r 1 '/log/print where message~"^cfm-"' | tail -5; fi
expect 1 '[:len [/interface/bridge/find]] = 1 and [:len [/ip/dhcp-client/find where interface=ether1]] = 1 and [:len [/file/find where name~"bootstrap-(stufe|uebergabe)|cfm-uebergabe"]] = 0 and [:len [/system/scheduler/find where name~"^cfm-bootstrap"]] = 0 and [:len [/log/find where message~"^cfm-BST014 "]] = 1' "cm1: leere Config mit Bootstrap (eine Bridge, DHCP-Client, post erledigt, keine Markierungen und Übergabe-Scheduler mehr)"
expect 1 '[:len [/log/find where message~"^cfm-BST021 "]] = 1' "cm1: Bootstrap nach dem Reset an cfm übergeben (Stufe 3 als cfm)"
agentwait 1 1 cm1 && ok "cm1 hat v1 angewendet" || bad "cm1 Apply v1"
nm=$(ls "$ROOT"/cfm/work/lib/mgr-*.rsc | wc -l)
expect 1 '[:len [/system/script/find where name~"^cfm-mgr-" and comment~"^cfm:sys:mgr-"]] = '"$nm" "cm1: $nm Manager-Module als Skripte (von der Rolle übernommen)"
expect 1 '[:len [/file/find where name="cfm/dl/web/cfm-editor.js"]] = 1 and [:len [/file/find where name="cfm/dl/web/cfm-monitor.js"]] = 1' "cm1 (manager): Code für das Lade-Lesezeichen in cfm/dl/web/ (DT3.2)"
expect 1 '[/system/scheduler/get [find name="cfm-mgr-tick"] on-event] ~ "cfm-mgr-onb-tick" and [/system/scheduler/get [find name="cfm-mgr-onb-tick"] on-event] ~ "cfmTickBusy"' "cm1: die beiden Manager-Ticks sperren sich gegenseitig"
expect 1 '[:len [/ip/firewall/filter/find where comment~"^cfm:fwb" and action=accept and dst-port="67"]] = 1' "cm1: minimale Firewall erlaubt DHCP im Onboarding-VLAN"
expect 1 '(([/ip/ssh/get]->"known-hosts-validation") != true)' "cm1: SSH-Client ohne Host-Key-Prüfung (ab 7.25 nach dem Reset an, DS1.5)"
mgr '$cfmSecret key=user.netadmin value="Lab-Passw0rd!"; $cfmSecret key=psk.main value="lab-psk-12345"; $cfmSecret key=vaultpw value="vault-lab-pw"' >/dev/null

step "2. Geräte-Bootstrap sw1 + Enroll"
mgr '$cfmBootstrap' >/dev/null
get 1 cfm/cfm-bootstrap.rsc "$LAB/bs.rsc"
sed -e 's|^:local ip ".*"|:local ip "192.168.10.21/24"|' -e 's/^:local uplink "ether1"/:local uplink "ether2"/' "$LAB/bs.rsc" > "$LAB/bs-sw1.rsc"
echo "put $LAB/bs-sw1.rsc cfm-bootstrap.rsc" | put 2
r 2 '/import cfm-bootstrap.rsc verbose=no' | grep -q "$(txr ONB001)" && ok "Bootstrap sw1" || bad "Bootstrap sw1"
mgr '$cfmEnroll name=sw1 ip=192.168.10.21 role=switch ring=0' | grep -q "Enrolled" && ok "Enroll sw1" || bad "Enroll sw1"
agentwait 2 1 sw1 && ok "sw1 hat v1 angewendet" || bad "sw1 Apply v1"
expect 2 '[/interface/bridge/get bridge vlan-filtering]' "sw1: VLAN-Filtering aktiv"
expect 2 '[:len [/interface/bridge/vlan/find where comment="cfm:bv:119"]] = 1' "sw1: Trunk trägt VLAN 119"
expect 2 '[:len [/ip/address/find where address="192.168.10.21/24"]] = 1' "sw1: MGMT-IP"
expect 2 '[:len [/ip/firewall/filter/find where comment~"^cfm:fwb"]] = 10 and [/ip/firewall/filter/get [find where comment="cfm:fwb:09"] action] = "drop"' "sw1: minimale Firewall IPv4 (10 Regeln, zuletzt drop)"
expect 2 '[:len [/ipv6/firewall/filter/find where comment~"^cfm:fw6"]] = 9 and [:len [/ipv6/firewall/filter/find where comment~"^cfm:fw6:" and chain="input" and action="drop" and dst-address="ff02::/16"]] = 1' "sw1: minimale Firewall IPv6 (9 Regeln, Link-Scope-Multicast still verworfen)"
expect 2 '[/ip/neighbor/discovery-settings/get discover-interface-list] = "DISC" and [:len [/interface/list/member/find where list="DISC" and interface="ether2"]] = 1' "sw1: Nachbarsuche auf den Bridge-Ports (Liste DISC)"
expect 2 '[/ip/service/get [:pick [find where name="reverse-proxy" and !dynamic] 0] disabled]' "sw1: Dienst reverse-proxy aus (ab Werk offen auf 443, TODO 30)"
r 2 '/system/script/add name=cfm-e2e-x source=":put 1"; /system/script/remove cfm-e2e-x; :log info "cfm-e2e-b"' >/dev/null
expect 2 '[:tostr [/system/logging/get [find where action="memory" and default and topics~"info"] topics]] = "info;!system" and [:len [/log/find where message="cfm-e2e-b"]] = 1 and [:len [/log/find where topics~"system" and message~"cfm-e2e-x"]] = 0' "sw1: RAM-Log ohne system,info, script,info kommt an (DU3.2)"
expect 2 '(([/ip/ssh/get]->"known-hosts-validation") != true)' "sw1: SSH-Client ohne Host-Key-Prüfung (DS1.5)"
expect 2 '[:len [/file/find where name~"^cfm/dl/web"]] = 0' "sw1 (switch): kein Lesezeichen-Code (DT3.2)"
case "$(stat sw1 ros)" in *" ("*) ok "sw1: RouterOS-Version mit Kanal gemeldet (bleibt beim Manager Text, 7.25)";; *) bad "sw1: ros=$(stat sw1 ros)";; esac

step "3. Secrets-Push & Idempotenz"
sleep 70
expect 2 '[/user/get [find name=netadmin] disabled] = false' "sw1: User netadmin per Secret-Push aktiviert"
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
for _ in $(seq 1 40); do [ "$(stat sw1 t)" != "$t0" ] && break; sleep 3; done
stat sw1 stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "zweiter Apply ohne Änderungen (idempotent)" || bad "Idempotenz: $(stat sw1 stats)"
# Messwerte des Applys (Plan 1.0, Kompaktheit): Dauer, RAM, Größe der cfm-Dateien je Gerät
out=$(mgr '$cfmPerf color=no' | grep "^sw1 ")
printf '%s' "$out" | grep -qE '[0-9]+\.[0-9] s +[0-9]+\.[0-9] s +[0-9]+/[0-9]+ MB +[1-9][0-9]+ KB$' && ok "\$cfmPerf: Dauer, RAM und cfm-Dateien von sw1" || bad "\$cfmPerf sw1: $out"
# Platzhalter im Inventar (wie noch nicht aufgenommene Geräte eines Standorts, TODO 28): bleibt bis
# nach Schritt 13 stehen, damit Release, Trust, Spiegel, Secret-Push und Upgrade ihn überspringen müssen
mgr '$cfmRegister name=ph1 serial=SERIAL-PH1 ip=192.168.10.98 role=switch ring=0' >/dev/null
out=$(mgr '$cfmPush')
echo "$out" | grep -q "$(txr MGR025 skip=" ph1")" && ! echo "$out" | grep -q "Push -> ph1" && echo "$out" | grep -q "Push -> sw1" && ok "Push lässt den Platzhalter aus (TODO 28)" || { bad "Push an Platzhalter"; echo "$out" | tail -3; }
mgr '$cfmStatus' | grep "^ph1" | grep -q "$(txr "MGR025|MGR029")" && ok "\$cfmStatus: ph1 nicht aufgenommen" || bad "\$cfmStatus ohne Hinweis auf ph1"
# Tabellenköpfe (TODO 105): fett per ANSI in normaler Schreibweise, color=no ohne Escapes (cfm-Editor)
out=$(mgr '$cfmStatus' | grep "$(tx MGR051) *$(tx MGR052)")
printf '%s' "$out" | grep -q $'^\e\[1m'"$STKOPF"$'\e\[0m$' && ok "\$cfmStatus: Kopfzeile fett, normale Schreibweise" || { bad "Kopfzeile fett"; printf '%s\n' "$out" | cat -A; }
# Version des Frameworks (DG1.5): upload-seed.sh hängt den Git-Stand an, $cfmStatus zeigt ihn in der ersten Zeile
mgr '$cfmStatus color=no' | grep -qE '^Framework [0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)? \([^)]+\)   Releases: latest v' && ok "\$cfmStatus: Version des Frameworks mit Git-Stand" || { bad "Version in \$cfmStatus"; mgr '$cfmStatus color=no' | head -2; }
out=$(mgr '$cfmStatus color=no' | grep "$(tx MGR051) *$(tx MGR052)")
printf '%s' "$out" | grep -q "^$STKOPF\$" && ok "\$cfmStatus color=no: Kopfzeile ohne Escapes" || { bad "Kopfzeile color=no"; printf '%s\n' "$out" | cat -A; }
out=$(mgr '$cfmTlsStatus color=no' | head -1)
exp=$(python3 -c 'import sys; a = sys.argv[1:]; print(a[0].ljust(12) + "Name".ljust(28) + a[1].ljust(6) + a[2].ljust(9) + a[3])' "$(tx TLS026)" "$(tx TLS027)" "$(tx TLS028)" "$(tx TLS029)")
[ "$out" = "$exp" ] && ok "Kopfzeile mit Umlaut: Breite in Zeichen (\$cfmTlsStatus)" || { bad "Kopfzeile Umlaut"; printf '%s\n' "$out" | cat -A; }
mgr ':put ("SP=" . [$cfmSecretPush])' >/dev/null
expect 1 '[:len [/log/find where message~"^cfm-SEC0(05|16) .*ph1"]] = 0' "Secret-Push ohne Warnung zum Platzhalter"
# Agent von Hand aus einer Admin-Sitzung (TODO 35): klare Meldung statt nur "kein Manager erreichbar"
for _ in 1 2 3; do out=$(r 2 '/system script run cfm-agent'); echo "$out" | grep -q "$(txr "APL013|ONB054")" || break; sleep 35; done
echo "$out" | grep -q "$(txr APL020 ow="admin")" && ok "Agent aus einer Admin-Sitzung: klare Meldung" || { bad "Agent als admin: $(echo "$out" | tail -1)"; }

step "4. VLAN entfernen -> Reconciler räumt auf"
mgr ':local f [/file/find name="cfm/work/vlans.rsc"]; /file/set $f contents=[:pick [/file/get $f contents] 0 [:find [/file/get $f contents] ":for i from=101"]]; :global cfmRelease; $cfmRelease msg=" ohne 101-119"' >/dev/null
agentwait 2 2 sw1 && ok "sw1 hat v2 angewendet" || bad "sw1 Apply v2"
expect 2 '[:len [/interface/bridge/vlan/find where comment~"^cfm:bv:1[01][0-9]\$"]] = 0' "sw1: VLANs 101-119 entfernt"

step "5. Audit: Hand-Objekt anzeigen und markieren"
r 2 '/ip/dns/static/add name=hand.lan address=192.168.10.99' >/dev/null
mgr '$cfmAudit host=sw1' | grep -q "hand.lan" && ok "Audit zeigt hand.lan" || bad "Audit report"
# $cfmLoadData importiert lib/lib.rsc: der Manager-Befehl $cfmAudit muss das überstehen
r 1 '/system script run cfm-mgr; :global cfmLoadData; $cfmLoadData; :global cfmAudit; $cfmAudit host=sw1' | grep -q "hand.lan" && ok "Audit nach \$cfmLoadData (kein Namenskonflikt mit lib.rsc)" || bad "Audit nach \$cfmLoadData liefert nichts"
mgr '$cfmAudit host=sw1' | grep -qE "/user name=admin|action=cfmremote" && bad "Audit meldet von base verwaltete Objekte (admin, Syslog)" || ok "Audit ohne Fehlalarme (admin, Syslog)"
ref=$(mgr '$cfmAudit host=sw1' | grep "hand.lan" | awk '{print $1}')
mgr "\$cfmAudit host=sw1 op=mark sel=$ref" >/dev/null
expect 2 '[/ip/dns/static/get [find name=hand.lan] comment] ~ "^cfm-override"' "Audit mark -> cfm-override"
# purge eines VLAN-Interface samt Adresse: dynamische Folgeobjekte (Bridge-VLAN, Connected-Route) verschwinden
# mit, ohne FEHLER-Zeilen (Befund 2026-10-17)
r 2 '/interface/vlan/add name=hand99 interface=bridge vlan-id=99; /ip/address/add address=192.168.99.1/24 interface=hand99' >/dev/null
sleep 2
sel=$(mgr '$cfmAudit host=sw1' | grep -E "^A[0-9]+ .*(name|interface)=hand99" | awk '{print $1}' | paste -sd, -)
out=$(mgr "\$cfmAudit host=sw1 op=purge sel=$sel")
# die Adresse steht danach mit interface=*N da; verschwundene Folgeobjekte erschienen vorher als Zeile ohne Felder (und verschoben die Nummern)
[ "$(echo "$out" | grep -c "$(txr APL066)")" = 2 ] && ! echo "$out" | grep -qE "$(txe 'APL019|APL067')|^A[0-9]+ /[a-z0-9/-]+ *$" && ok "Audit purge ($sel): VLAN-Interface samt Adresse entfernt, keine FEHLER" || { bad "Audit purge ($sel)"; echo "$out" | tail -6; }
expect 2 '[:len [/interface/vlan/find where name=hand99]] = 0 and [:len [/ip/address/find where address="192.168.99.1/24"]] = 0 and [:len [/ip/dns/static/find where name=hand.lan]] = 1' "sw1: hand99 und Adresse weg, markiertes hand.lan bleibt"

step "6. Probelauf (\$cfmPlan): zeigt Änderungen, wendet nichts an"
mgr ':global e2eV [/file/get [/file/find name="cfm/work/vlans.rsc"] contents]; /file/set [/file/find name="cfm/work/vlans.rsc"] contents=($e2eV . ":set (\$cfmVlans->\"99\") {\"name\"=\"PLAN\";\"zone\"=\"lan\"}\n")' >/dev/null
v0=$(stat sw1 v)
out=$(mgr '$cfmPlan host=sw1')
echo "$out" | grep -q "bv:99" && ok "Plan zeigt das neue Bridge-VLAN 99" || { bad "Plan ohne bv:99"; echo "$out" | tail -5; }
echo "$out" | grep -q "# Plan sw1" && ok "Plan-Zusammenfassung vom Gerät" || bad "keine Plan-Zusammenfassung"
expect 2 '[:len [/interface/bridge/vlan/find where comment="cfm:bv:99"]] = 0' "sw1: Probelauf hat nichts angewendet"
[ "$(stat sw1 v)" = "$v0" ] && ok "sw1: Version unverändert (v$v0)" || bad "sw1: Version nach dem Probelauf geändert (v$(stat sw1 v), vorher v$v0)"
# zweiter Probelauf direkt danach: plan/ wird geleert und neu geschrieben ("no such item" auf Hardware)
out=$(mgr '$cfmPlan host=sw1; $cfmPlan host=sw1')
[ "$(echo "$out" | grep -c '# Plan sw1')" = 2 ] && ! echo "$out" | grep -q "no such item" && ok "zwei Probeläufe direkt hintereinander" || { bad "zwei Probeläufe hintereinander"; echo "$out" | grep -E "no such|Plan sw1" | head -3; }
mgr ':global e2eV; /file/set [/file/find name="cfm/work/vlans.rsc"] contents=$e2eV' >/dev/null
# Probe eines Umbaus (from=, role=): Stand aus cfm/umzug/, Rolle router nur für diesen Probelauf
mgr ':global cfmWrite; :foreach f in=[/file/find where name~"^cfm/work/" and type!="directory"] do={ :local n [/file/get $f name]; $cfmWrite ("cfm/umzug/" . [:pick $n 9 [:len $n]]) [/file/get $f contents] }; :global e2eV [/file/get [/file/find name="cfm/umzug/vlans.rsc"] contents]; /file/set [/file/find name="cfm/umzug/vlans.rsc"] contents=($e2eV . ":set (\$cfmVlans->\"98\") {\"name\"=\"UMZUG\";\"zone\"=\"lan\";\"dhcp\"=\"100-199\"}\n")' >/dev/null
out=$(mgr '$cfmPlan host=sw1 from=umzug role=switch,router')
# VLAN 98 mit DHCP: VRRP-Interface und DHCP-Server gibt es im Probelauf noch nicht (router.rsc fragte
# den VRRP-Zustand ab und brach ab, gefunden beim Probelauf des Router-Umzugs 2026-10-11)
echo "$out" | grep -q "$(txr SHW067 b="cfm" src="umzug" rr="switch,router")" && echo "$out" | grep -q "bv:98" && echo "$out" | grep -q "il:Z-" && echo "$out" | grep -q "vrrp:98" && echo "$out" | grep -q "dhcp:98" && ! echo "$out" | grep -qE "$(txe 'APL019|APL067')" && ok "Probelauf aus cfm/umzug/ mit Rolle router (VLAN 98 mit VRRP und DHCP, Zonen-Listen, ohne Fehler)" || { bad "Probelauf from=/role="; echo "$out" | tail -6; }
expect 1 '[:typeof [:find [/file/get [/file/find name="cfm/work/vlans.rsc"] contents] "UMZUG"]] = "nil"' "work/ bleibt beim Probelauf aus cfm/umzug/ unverändert"
[ "$(stat sw1 v)" = "$v0" ] && expect 2 '[:len [/interface/list/find where comment~"^cfm:il:Z-"]] = 0' "sw1: Probelauf mit role=router hat nichts angewendet" || bad "sw1: Version nach dem Probelauf geändert (v$(stat sw1 v), vorher v$v0)"
out=$(mgr ':onerror e in={ $cfmPlan host=sw1 from=work } do={ :put ("ERR " . $e) }')
echo "$out" | grep -q "ERR from=work" && ok "from=work abgelehnt (nur eigene Verzeichnisse)" || { bad "from=work nicht abgelehnt"; echo "$out" | tail -2; }
mgr ':foreach f in=[/file/find where name~"^cfm/umzug"] do={ :onerror e in={ /file/remove $f } do={} }' >/dev/null
# Grenze der Berichtsgröße (TODO 6): /file/set schreibt höchstens 61 439 Byte. 1000 MikroTik-Update-Hosts im Hostfile
# ergeben mit Rolle router ~74 KB Plan - der Agent kürzt an einer Zeilengrenze, die Summe zählt alles
mgr ':global e2eH [/file/get [/file/find name="cfm/work/hosts/sw1.rsc"] contents]; /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=($e2eH . ":local a ({}); :for i from=1 to=1000 do={ :set a (\$a, (\"e2e-plan-grenze-\" . \$i . \".beispiel.invalid\")) }; :set (\$cfmG->\"onboard\"->\"mtHosts\") \$a\n")' >/dev/null
out=$(mgr '$cfmPlan host=sw1 role=switch,router')
echo "$out" | grep -q "$(txr APL016 n='[0-9]*')" && echo "$out" | grep -Eq "# Plan sw1 .*add=1[0-9]{3}" && ! echo "$out" | grep -q "$(txr "SHW050|SHW051")" && ok "Probelauf über 60 KB: an einer Zeilengrenze gekürzt, Summe mit allen Einträgen (TODO 6)" || { bad "Probelauf über 60 KB"; echo "$out" | grep -E "gekuerzt|# Plan|Antwort|FEHLER" | head -4; }
expect 1 '[/file/get [/file/find name="cfm/state/sw1/plan.txt"] size] < 61440 and [:len [/file/get [/file/find name="cfm/state/sw1/plan.txt"] contents]] > 50000' "Plan-Datei auf dem Manager unter 60 KB und lesbar"
mgr ':global e2eH; /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=$e2eH' >/dev/null
# Hostnamen ohne Rücksicht auf die Schreibweise (TODO 77): zentrale Suche $cfmHostName, Kollision im Check
out=$(mgr ':global cfmHostName; :put ("H=" . [$cfmHostName "Sw1"] . "/" . [$cfmHostName "cm1"] . "/" . [$cfmHostName "xx9"] . "/[" . [$cfmHostName ""] . "]")')
echo "$out" | grep -qF "H=sw1/cm1/xx9/[]" && ok "\$cfmHostName: Sw1 -> sw1, exakt bleibt, unbekannt unverändert, leer bleibt leer" || { bad "\$cfmHostName"; echo "$out" | tail -2; }
out=$(mgr '$cfmPlan host=SW1')
echo "$out" | grep -q "# Plan sw1" && ! echo "$out" | grep -q "cfm-MGR031" && ok "\$cfmPlan host=SW1 läuft als sw1" || { bad "\$cfmPlan host=SW1"; echo "$out" | tail -3; }
out=$(mgr '$cfmShow host=Sw1; :onerror e in={ $cfmAudit host=SW1 } do={ :put ("ERR " . $e) }; $cfmPush host=SW1')
echo "$out" | grep -q "^Ports" && ! echo "$out" | grep -q "ERR" && echo "$out" | grep -q "Push -> sw1" && ok "\$cfmShow/\$cfmAudit/\$cfmPush mit anders geschriebenem Namen" || { bad "Show/Audit/Push host=SW1"; echo "$out" | grep -E "ERR|Push|unbekannt" | head -3; }
out=$(mgr ':global e2eI [/file/get [/file/find name="cfm/meta/inventory.rsc"] contents]; /file/set [/file/find name="cfm/meta/inventory.rsc"] contents=($e2eI . ":set (\$cfmInv->\"SW1\") {\"serial\"=\"SERIAL-E2E\";\"role\"=\"switch\";\"ring\"=2;\"ip\"=\"192.168.10.99\"}\n"); :global cfmCheck; :foreach e in=([$cfmCheck]->"err") do={ :put ("ERR " . $e) }; /file/set [/file/find name="cfm/meta/inventory.rsc"] contents=$e2eI')
echo "$out" | grep -qE "ERR cfm-CHK140 .*(SW1.*sw1|sw1.*SW1)" && ok "Prüfung: sw1 und SW1 im Inventar abgelehnt" || { bad "Kollision sw1/SW1 nicht erkannt"; echo "$out" | grep ERR | head -3; }
expect 1 '[:typeof [:find [/file/get [/file/find name="cfm/meta/inventory.rsc"] contents] "SERIAL-E2E"]] = "nil"' "Inventar nach dem Kollisionstest wiederhergestellt"

step "7.Kaputte Version -> Prüfung stoppt, mit force: Rollback + bad"
# unbekannter Dienstname und doppelter Port (www-ssl und reverse-proxy auf 443) sind Fehler (TODO 30)
out=$(mgr ':global e2eG [/file/get [/file/find name="cfm/work/global.rsc"] contents]; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG . ":set (\$cfmG->\"services\"->\"http\") 80\n:set (\$cfmG->\"services\"->\"www-ssl\") 443\n:set (\$cfmG->\"services\"->\"reverse-proxy\") 443\n"); :global cfmCheck; :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eG')
echo "$out" | grep -q "ERR cfm-CHK128.*http" && echo "$out" | grep -q "ERR cfm-CHK129.*443" && ok "\$cfmCheck: unbekannter Dienst und doppelter Port" || { bad "\$cfmCheck services"; echo "$out" | tail -3; }
# TODO 83: $cfmCheck ohne :put gibt Fehler und Zusammenfassung selbst aus, quiet=yes nur das Ergebnis
out=$(mgr ':global e2eG [/file/get [/file/find name="cfm/work/global.rsc"] contents]; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG . ":set (\$cfmG->\"services\"->\"http\") 80\n"); :global cfmCheck; $cfmCheck; :local q [$cfmCheck quiet=yes]; :put ("Q=" . [:len ($q->"err")]); /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eG')
echo "$out" | grep -q "^${FEHLER}cfm-CHK128.*http" && echo "$out" | grep -qE "^$(txe CHK065 err="1" warn="[0-9]+")" && [ "$(echo "$out" | grep -c "^$(txr CHK065)")" = 1 ] && echo "$out" | grep -q "^Q=1" && ok "\$cfmCheck im Terminal: Fehler und Zusammenfassung, quiet=yes still (TODO 83)" || { bad "Ausgabe von \$cfmCheck"; echo "$out" | tail -4; }
out=$(mgr ':local f [/file/find name="cfm/work/hosts/sw1.rsc"]; /file/set $f contents=":global cfmHost {\"ports\"={\"ether2\"=\"gibtsnicht\"}}"; :global cfmRelease; $cfmRelease msg=" kaputt"')
echo "$out" | grep -q "$(txr CHK068 sp="gibtsnicht")" && ok "inhaltliche Prüfung stoppt das Release" || { bad "Prüfung hat nicht gestoppt"; echo "$out" | tail -3; }
mgr '$cfmRelease msg=" kaputt" force=yes' >/dev/null
for _ in $(seq 1 60); do [ "$(stat sw1 bad)" = 3 ] && break; sleep 4; done
if [ "$(stat sw1 bad)" = 3 ]; then ok "v3 als bad gemeldet ($(stat sw1 res | cut -c1-60))"; else bad "Rollback/bad: $(stat sw1 res)"; diag step7; fi
waitssh 2; sleep 20
expect 2 '[:len [/ip/address/find where address="192.168.10.21/24"]] = 1' "sw1 nach Rollback erreichbar konfiguriert"
mgr '$cfmStatus' | grep "^sw1" | grep -q "bad v3" && ok "\$cfmStatus zeigt bad v3 (neuer als IST)" || bad "\$cfmStatus ohne bad v3"
mgr '$cfmRollback ver=2 all=yes' >/dev/null
# force auf eine als bad markierte Version, die jetzt klappt: danach ist bad weg (Befund 2026-10-28) - v4 von Hand als bad
agentwait 2 4 sw1 || bad "sw1 Apply v4 (Rollback)"
r 2 ':local f "cfm/state.json"; :local s [:deserialize from=json [/file/get $f contents]]; :set ($s->"bad") 4; /file/set $f contents=[:serialize to=json $s]' >/dev/null
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
for _ in $(seq 1 60); do [ "$(stat sw1 t)" != "$t0" ] && break; sleep 4; done
[ "$(stat sw1 res)" = ok ] && [ -z "$(stat sw1 bad)" ] && ! mgr '$cfmStatus' | grep "^sw1" | grep -q "bad v" && ok "force auf bad v4: angewendet, bad gelöscht" || bad "force nach bad: res=$(stat sw1 res) bad=$(stat sw1 bad)"
# bad v3 wiederherstellen: Schritt 11 braucht sie (Archiv behält gemeldete bad-Versionen)
r 2 ':local f "cfm/state.json"; :local s [:deserialize from=json [/file/get $f contents]]; :set ($s->"bad") 3; /file/set $f contents=[:serialize to=json $s]' >/dev/null
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
for _ in $(seq 1 60); do [ "$(stat sw1 t)" != "$t0" ] && break; sleep 4; done
[ "$(stat sw1 bad)" = 3 ] || bad "sw1: bad v3 nicht wiederhergestellt ($(stat sw1 bad))"

step "8. Backup-Manager cm2"
echo "put $LAB/bs.rsc cfm-bootstrap.rsc" | put 3
sed -e 's|^:local ip ".*"|:local ip "192.168.10.3/24"|' -e 's/^:local uplink "ether1"/:local uplink "ether2"/' "$LAB/bs.rsc" > "$LAB/bs-cm2.rsc"
echo "put $LAB/bs-cm2.rsc cfm-bootstrap.rsc" | put 3
r 3 '/import cfm-bootstrap.rsc verbose=no' >/dev/null
mgr '$cfmEnroll name=cm2 ip=192.168.10.3 role=manager-backup ring=0' | grep -q Enrolled && ok "Enroll cm2" || bad "Enroll cm2"
agentwait 3 4 cm2 && ok "cm2 hat v4 angewendet" || bad "cm2 Apply"
expect 3 '[:tostr [/interface/wifi/capsman/get enabled]] ~ "no|false"' "cm2: kein CAPsMAN (Backup ohne CAPsMAN, DW1.5)"
expect 3 '[:len [/tool/netwatch/find where comment~"^cfm:nw:primary"]] = 0' "cm2: keine Netwatch-Übernahme mehr (DW1.5)"
expect 2 '[:len [/ip/firewall/filter/find where comment~"^cfm:fwb" and action=drop and src-address="0.0.0.0" and dst-port="67"]] = 1' "sw1: DHCP-Discover mit Quelle 0.0.0.0 still verworfen (DR2.5.1)"
expect 3 '[:tostr [/interface/bridge/get bridge protocol-mode]] = "none"' "cm2: Bridge ohne RSTP (stp=none)"
expect 2 '[:tostr [/interface/bridge/get bridge protocol-mode]] = "rstp"' "sw1: Bridge weiter mit RSTP"
expect 1 '[:tostr [/interface/wifi/capsman/get enabled]] ~ "yes|true"' "cm1: CAPsMAN aktiv"
expect 1 '[:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov"]] >= 2' "cm1: Provisioning-Regeln gerendert"

step "9. Rolle router auf sw1 (über den echten Agent-Pfad)"
# Vorhandenes VLAN-Interface unter fremdem Namen (TODO 56): GAST mit VID 40 und der späteren Router-Adresse
# .251 (routerId 1) - die Rolle übernimmt es über Bridge + VLAN-ID und benennt es um, statt ein zweites anzulegen
r 2 '/interface/vlan/add name=GAST interface=bridge vlan-id=40; /ip/address/add address=192.168.40.251/24 interface=GAST' >/dev/null
out=$(mgr '$cfmPlan host=sw1 role=switch,router')
echo "$out" | grep -q "$(txr APL060 m="/interface/vlan" k="vlan:40.*")" && ! echo "$out" | grep -q "$(txr APL061 m="/interface/vlan" k="vlan:40")" && ok "Probelauf: vorhandenes VLAN-Interface GAST (VID 40) wird übernommen" || { bad "Probelauf ohne Übernahme von GAST"; echo "$out" | grep "vlan:40" | head -3; }
# gezielt sw1 (der Platzhalter ph1 aus Schritt 3 steht alphabetisch davor und hat auch "switch")
mgr ':global cfmInvLoad; :global cfmInvSave; :local i [$cfmInvLoad]; :set ($i->"sw1"->"role") "switch,router"; $cfmInvSave $i; :global cfmManifests; $cfmManifests' >/dev/null
mgr '$cfmPush host=sw1' >/dev/null
for _ in $(seq 1 60); do [ "$(stat sw1 role)" = "switch,router" ] && [ "$(stat sw1 res)" = ok ] && break; sleep 4; done
[ "$(stat sw1 role)" = "switch,router" ] && [ "$(stat sw1 res)" = ok ] && ok "sw1 als switch,router angewendet" || bad "Router-Apply: $(stat sw1 role) $(stat sw1 res)"
expect 2 '[:len [/ip/firewall/filter/find where comment~"^cfm:fw"]] > 15' "sw1: Zonen-Firewall-Block"
expect 2 '[:len [/interface/vrrp/find where comment~"^cfm:vrrp"]] >= 4' "sw1: VRRP je VLAN"
expect 2 '[:len [/ip/dhcp-server/find where comment~"^cfm:dhcp"]] = 2' "sw1: DHCP für IoT + Gast"
expect 2 '[:len [/interface/vlan/find where vlan-id=40]] = 1 and [/interface/vlan/get [find where vlan-id=40] name] = "vlan40" and [/interface/vlan/get [find where vlan-id=40] comment] ~ "^cfm:vlan:40"' "sw1: GAST als vlan40 übernommen, kein zweites VLAN-Interface (TODO 56)"
expect 2 '[:len [/ip/address/find where address="192.168.40.251/24" and interface="vlan40" and comment~"^cfm:ip:40"]] = 1' "sw1: Adresse des übernommenen Interface bleibt (ip:40)"
expect 2 '[:len [/ip/firewall/filter/find where comment~"^cfm:fwb"]] = 0' "sw1: minimale Firewall durch Router-Firewall ersetzt"
# NAT je Policy-Ziel (DR2.3): Beispiel-policy mgmt/lan/iot/onboard mit *, Gäste per Hostfile wan@10.0.2.99
# Die Freigabeliste iot-cloud hat zwei Adresslisten (mit und ohne Ports, DP3.1) - je eine NAT-Regel
expect 2 '[:len [/ip/firewall/nat/find where comment~"^cfm:nat" and action="masquerade"]] = 5' "sw1: masquerade nur für gekennzeichnete Ziele (5)"
expect 2 '[:len [/ip/firewall/nat/find where comment~"^cfm:nat" and action="src-nat" and src-address-list="cfm-z-guest"]] = 1 and [:tostr [/ip/firewall/nat/get [find where comment~"^cfm:nat" and action="src-nat"] to-addresses]] = "10.0.2.99"' "sw1: feste NAT-Adresse für Gäste (wan@)"
expect 2 '[:len [/ip/address/find where address="10.0.2.99/32" and interface="ether1" and comment~"^cfm:"]] = 1' "sw1: NAT-Adresse am WAN"
expect 2 '[:len [/ip/firewall/address-list/find where list="cfm-z-guest" and address="192.168.40.0/24"]] = 1' "sw1: Quellnetz-Liste der NAT-Zone"
# Freigabeliste (DR2.4) und DNS-Umleitung für Zonen ohne Internet (iot, onboard: je udp+tcp)
expect 2 '[:len [/ip/firewall/filter/find where comment~"^cfm:fw" and dst-address-list="cfm-allow-iot-cloud"]] = 1 and [:len [/ip/firewall/address-list/find where list="cfm-allow-iot-cloud" and comment~"^cfm:"]] = 2' "sw1: Freigabeliste als Policy-Ziel"
# Eintrag mit Ports (DP3.1): eigene Liste, Regel nur für tcp 443 und 8883
expect 2 '[:len [/ip/firewall/address-list/find where list="cfm-allow-iot-cloud-tcp443_8883" and address=203.0.113.20]] = 1 and [:len [/ip/firewall/filter/find where comment~"^cfm:fw" and dst-address-list="cfm-allow-iot-cloud-tcp443_8883" and protocol="tcp" and dst-port="443,8883"]] = 1' "sw1: Freigabe mit Ports (eigene Liste, tcp 443,8883)"
expect 2 '[:len [/ip/firewall/nat/find where comment~"^cfm:nat" and action="redirect" and dst-port="53"]] = 4' "sw1: DNS-Umleitung für Zonen ohne Internet"
# NTP der Router (TODO 59): WAN per DHCP ohne dns -> pool.ntp.org, dazu der NTP-Server der DHCP-Antwort
expect 2 '[:tostr [/system/ntp/client/get servers]] = "0.pool.ntp.org;1.pool.ntp.org" and [/ip/dhcp-client/get [find where comment="cfm:dc:wan"] use-peer-ntp]' "sw1: NTP ohne wan.dns aus pool.ntp.org, dazu der DHCP-Server (use-peer-ntp)"
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
for _ in $(seq 1 60); do [ "$(stat sw1 t)" != "$t0" ] && break; sleep 4; done
stat sw1 stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "Router-Rolle idempotent" || bad "Router idempotent: $(stat sw1 stats)"
# Feste Leases und DNS-Namen (DN1.1), $cfmDiff und $cfmShow (DU1.2)
mgr ':global e2eL [/file/get [/file/find name="cfm/work/leases.rsc"] contents]; /file/set [/file/find name="cfm/work/leases.rsc"] contents=($e2eL . ":set (\$cfmLeases->\"30\") {\"drucker\"={\"mac\"=\"02:00:00:00:00:aa\";\"ip\"=20}}\n")' >/dev/null
# dhcpGw (DN1.2): Clients in VLAN 30 bekommen .5 als Gateway, DNS bleibt der Router (.1); dazu NTP-Umleitung (DN2.2)
# und Bandbreitenlimit für die Gäste (DR2.7)
mgr ':local f [/file/find name="cfm/work/vlans.rsc"]; /file/set $f contents=([/file/get $f contents] . ":set (\$cfmVlans->\"30\"->\"dhcpGw\") 5\n:set (\$cfmVlans->\"30\"->\"ntp\") \"redirect\"\n:set (\$cfmVlans->\"40\"->\"limit\") \"50M/10M\"\n:set (\$cfmVlans->\"40\"->\"limitClient\") \"10M/1500k\"\n")' >/dev/null
out=$(mgr '$cfmDiff')
echo "$out" | grep -q "$(txr SHW036): leases.rsc" && echo "$out" | grep -q "$(txr SHW038)" && echo "$out" | grep -qF '+ :set ($cfmLeases->"30")' && ok "\$cfmDiff: work/ gegen das letzte Release mit der neuen Zeile" || { bad "\$cfmDiff work/"; echo "$out" | tail -8; }
rv=$(mgr '$cfmRelease msg=" Lease" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && ok "sw1 hat v$rv (Lease) angewendet" || bad "sw1 Apply v$rv"
expect 2 '[:len [/ip/dhcp-server/lease/find where comment="cfm:lease:30:drucker" and mac-address="02:00:00:00:00:AA" and address="192.168.30.20" and server="dhcp30"]] = 1' "sw1: feste Lease (MAC in Großbuchstaben, Adresse aus dem Host-Anteil)"
expect 2 '[/ip/dhcp-server/network/get [find where comment="cfm:dn:30"] gateway] = "192.168.30.5" and [/ip/dhcp-server/network/get [find where comment="cfm:dn:30"] dns-server] = "192.168.30.1"' "sw1: dhcpGw - Clients in VLAN 30 mit Gateway .5, DNS weiter der Router (DN1.2)"
expect 2 '[:len [/ip/firewall/nat/find where comment~"^cfm:nat" and action="redirect" and protocol="udp" and dst-port="123" and to-ports="123" and src-address="192.168.30.0/24" and dst-address-type="!local"]] = 1 and [:len [/ip/firewall/nat/find where comment~"^cfm:nat" and dst-port="123"]] = 1' "sw1: NTP-Umleitung nur für VLAN 30 (DN2.2)"
# Bandbreitenlimit (DR2.7): Simple Queue mit max-limit Upload/Download in RouterOS-Schreibweise, PCQ-Typen je
# Richtung (ohne comment, Schlüssel = Name), Fasttrack-Ausnahme für das Netz vor der Fasttrack-Regel
expect 2 '[:len [/queue/simple/find where comment~"^cfm:q:40" and name="vlan40" and max-limit="10M/50M" and queue="cfm-pcq40-up/cfm-pcq40-down"]] = 1 and [:len [/queue/simple/find]] = 1' "sw1: Simple Queue für VLAN 40 (Limit 50M/10M)"
expect 2 '[/queue/type/get [find name="cfm-pcq40-down"] pcq-rate] = 10000000 and [/queue/type/get [find name="cfm-pcq40-down"] pcq-classifier] = "dst-address" and [/queue/type/get [find name="cfm-pcq40-up"] pcq-rate] = 1500000 and [/queue/type/get [find name="cfm-pcq40-up"] pcq-classifier] = "src-address"' "sw1: PCQ-Typen je Client (10M/1500k)"
r 2 ':local l [/ip/firewall/filter/find where chain="forward" and comment~"^cfm:fw"]; :local f [:find $l [:pick [/ip/firewall/filter/find where comment~"^cfm:fw" and action="fasttrack-connection"] 0]]; :local s [:find $l [:pick [/ip/firewall/filter/find where comment~"^cfm:fw" and action="accept" and src-address="192.168.40.0/24"] 0]]; :local d [:find $l [:pick [/ip/firewall/filter/find where comment~"^cfm:fw" and action="accept" and dst-address="192.168.40.0/24"] 0]]; :put ("FT " . ($s < $f and $d < $f) . " " . [:len [/ip/firewall/filter/find where comment~"^cfm:fw" and (src-address~"^192.168" or dst-address~"^192.168")]])' | grep -q "FT true 2" && ok "sw1: VLAN 40 vor der Fasttrack-Regel ausgenommen (je Richtung eine Regel)" || bad "sw1: Fasttrack-Ausnahme VLAN 40"
expect 2 '[:len [/ip/dns/static/find where name="drucker.internal" and address="192.168.30.20"]] = 1 and [:len [/ip/dns/static/find where name="sw1.internal" and address="192.168.10.21"]] = 1 and [:len [/ip/dns/static/find where name="cm1.internal"]] = 1' "sw1: DNS-Namen für Lease und Geräte (.internal)"
mgr '$cfmDiff' | grep -q "$(txr SHW037)" && ok "\$cfmDiff nach dem Release: keine Unterschiede" || bad "\$cfmDiff nach dem Release"
out=$(mgr "\$cfmDiff ver=$((rv-1)) to=$rv")
echo "$out" | grep -q "$(txr SHW036): leases.rsc" && ok "\$cfmDiff zwischen zwei Releases" || { bad "\$cfmDiff ver/to"; echo "$out" | tail -5; }
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
for _ in $(seq 1 60); do [ "$(stat sw1 t)" != "$t0" ] && break; sleep 4; done
stat sw1 stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "Leases, DNS-Namen und Limit idempotent" || bad "Leases idempotent: $(stat sw1 stats)"
# Limit abbauen (DR2.7), im Probelauf: ohne limitClient fallen die PCQ-Typen weg, ohne limit auch Queue und Ausnahme
mgr ':global e2eV4 [/file/get [/file/find name="cfm/work/vlans.rsc"] contents]; /file/set [/file/find name="cfm/work/vlans.rsc"] contents=($e2eV4 . ":set (\$cfmVlans->\"40\"->\"limitClient\")\n")' >/dev/null
out=$(mgr '$cfmPlan host=sw1')
echo "$out" | grep -q "$(txr APL064 m="/queue/type" k="cfm-pcq40-down.*")" && echo "$out" | grep -q "$(txr APL064 m="/queue/type" k="cfm-pcq40-up.*")" && echo "$out" | grep -q "$(txr APL062 m="/queue/simple" k="q" s="40: queue=pcq-upload-default/pcq-download-default.*")" && ok "Probelauf ohne limitClient: Standard-PCQ, eigene Typen entfernt" || { bad "Probelauf ohne limitClient"; echo "$out" | grep -E "queue|Plan sw1"; }
mgr ':global e2eV4; /file/set [/file/find name="cfm/work/vlans.rsc"] contents=($e2eV4 . ":set (\$cfmVlans->\"40\"->\"limitClient\")\n:set (\$cfmVlans->\"40\"->\"limit\")\n")' >/dev/null
out=$(mgr '$cfmPlan host=sw1')
echo "$out" | grep -q "$(txr APL064 m="/queue/simple" k="q:40.*")" && echo "$out" | grep -q "cfm-APL051.*/ip/firewall/filter.*fw" && ok "Probelauf ohne limit: Queue entfernt, Firewall-Block ohne Ausnahme" || { bad "Probelauf ohne limit"; echo "$out" | grep -E "queue|fw|Plan sw1"; }
mgr ':global e2eV4; /file/set [/file/find name="cfm/work/vlans.rsc"] contents=$e2eV4' >/dev/null
# Lease umbenennen (gleiche MAC und Adresse): übernommen, der alte Schlüssel darf nicht als verwaist
# entfernt werden - es ist dasselbe Objekt (Befund 2026-10-18: Lease fehlte bis zum zweiten Apply)
mgr ':global e2eL3 [/file/get [/file/find name="cfm/work/leases.rsc"] contents]; /file/set [/file/find name="cfm/work/leases.rsc"] contents=($e2eL3 . ":set (\$cfmLeases->\"30\") {\"drucker-neu\"={\"mac\"=\"02:00:00:00:00:aa\";\"ip\"=20}}\n")' >/dev/null
out=$(mgr '$cfmPlan host=sw1')
echo "$out" | grep -q "$(txr APL060 m="/ip/dhcp-server/lease" k="lease:30:drucker-neu")" && ! echo "$out" | grep -q "$(txr APL064 m="/ip/dhcp-server/lease" k="lease:30:drucker.*")" && ok "Lease umbenannt: übernommen, nicht zugleich entfernt" || { bad "Lease umbenennen"; echo "$out" | grep -E "lease:30|Plan sw1"; }
mgr ':global e2eL3; /file/set [/file/find name="cfm/work/leases.rsc"] contents=$e2eL3' >/dev/null
# Dauer als Text (transition-time der Steering-Profile liefert 1m30s für 90s)
mgr ':global cfmSame; :put ("S=" . [$cfmSame "1m30s" "90s"] . "/" . [$cfmSame "1m30s" "80s"] . "/" . [$cfmSame "10d" "1w3d"])' | grep -q "S=true/false/true" && ok "\$cfmSame: Dauer als Text (1m30s = 90s)" || bad "\$cfmSame Dauer: $(mgr ':global cfmSame; :put ("S=" . [$cfmSame "1m30s" "90s"])' | tail -1)"
mgr ':global cfmSame; :put ("U=" . [$cfmSame [:tonum 4294967295] "unlimited"] . "/" . [$cfmSame [:tonum 3] "unlimited"])' | grep -q "U=true/false" && ok "\$cfmSame: unlimited = 4294967295 (Steering count)" || bad "\$cfmSame unlimited: $(mgr ':global cfmSame; :put ("U=" . [$cfmSame [:tonum 4294967295] "unlimited"])' | tail -1)"
out=$(mgr '$cfmShow host=sw1')
echo "$out" | grep -q "^Ports" && echo "$out" | grep -q "ether2 .*trunk" && echo "$out" | grep -q "drucker" && echo "$out" | grep -q "$(txr SHW018 domain="internal")" && echo "$out" | grep -q "DHCP 50-200$(txr SHW012 t='' dhcpGw=5)$(txr SHW013 t='')" && echo "$out" | grep -q "Limit 50M/10M, je Client 10M/1500k" && ok "\$cfmShow: Ports, VLANs, Leases, DNS-Namen, dhcpGw, ntp, limit" || { bad "\$cfmShow"; echo "$out" | tail -12; }
out=$(mgr '$cfmShow host=sw1 objects=yes')
echo "$out" | grep -q "$(txr APL072) sw1" && echo "$out" | grep -q "^/ip/dhcp-server/lease lease:30:drucker:" && echo "$out" | grep -q "^/interface/bridge br:" && ok "\$cfmShow objects=yes: Soll-Objekte vom Gerät" || { bad "\$cfmShow objects=yes"; echo "$out" | grep -v '^Warnung\|^Warning' | head -15; }
out=$(mgr ':global e2eL2 [/file/get [/file/find name="cfm/work/leases.rsc"] contents]; :global cfmCheck; /file/set [/file/find name="cfm/work/leases.rsc"] contents=($e2eL2 . ":set (\$cfmLeases->\"40\") {\"x1\"={\"mac\"=\"zz\";\"ip\"=5};\"cm1\"={\"mac\"=\"02:00:00:00:00:bb\";\"ip\"=1}}\n"); :foreach e in=([$cfmCheck]->"err") do={ :put $e }')
echo "$out" | grep -q "cfm-CHK082.*x1:" && echo "$out" | grep -q "cfm-CHK096.*cm1" && echo "$out" | grep -q "cfm-CHK092.*cm1:" && ok "Prüfung: Leases (MAC, Gerätename, Gateway)" || { bad "Prüfung Leases"; echo "$out" | tail -4; }
mgr ':global e2eL2; /file/set [/file/find name="cfm/work/leases.rsc"] contents=$e2eL2' >/dev/null
out=$(mgr ':global e2eV2 [/file/get [/file/find name="cfm/work/vlans.rsc"] contents]; :global cfmCheck; /file/set [/file/find name="cfm/work/vlans.rsc"] contents=($e2eV2 . ":set (\$cfmVlans->\"30\"->\"dhcpGw\") 60\n:set (\$cfmVlans->\"20\"->\"dhcpGw\") 1\n:set (\$cfmVlans->\"40\"->\"ntp\") \"yes\"\n:set (\$cfmVlans->\"40\"->\"limit\") \"1.5M/1M\"\n:set (\$cfmVlans->\"30\"->\"limitClient\") \"2M/1M\"\n:set (\$cfmVlans->\"30\"->\"l3\") \"no\"\n"); :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; :foreach e in=($ck->"warn") do={ :put ("W " . $e) }')
echo "$out" | grep -q "ERR cfm-CHK075 .*VLAN 30.*dhcpGw 60.*50-200" && echo "$out" | grep -q "W cfm-CHK074 .*VLAN 20.*dhcpGw 1" && echo "$out" | grep -q "ERR cfm-CHK097.*40.*yes" && echo "$out" | grep -q "ERR cfm-CHK121.*40.*limit.*1.5M/1M" && echo "$out" | grep -q "W cfm-CHK122.*30" && ok "Prüfung: dhcpGw im Pool bzw. ohne dhcp, ntp nur redirect, limit" || { bad "Prüfung dhcpGw/ntp"; echo "$out" | grep -i "dhcpgw\|ntp"; }
mgr ':global e2eV2; /file/set [/file/find name="cfm/work/vlans.rsc"] contents=$e2eV2' >/dev/null
# VRRP-IDs (DR1.6, TODO 98): sw1 hat routerId 1 - VID über 255 braucht vrid und net, die ID eindeutig
out=$(mgr ':global e2eV9 [/file/get [/file/find name="cfm/work/vlans.rsc"] contents]; :global cfmCheck; /file/set [/file/find name="cfm/work/vlans.rsc"] contents=($e2eV9 . ":set (\$cfmVlans->\"300\") {\"name\"=\"X\";\"zone\"=\"lan\";\"net\"=\"10.30.0.0/24\"}\n:set (\$cfmVlans->\"301\") {\"name\"=\"Y\";\"zone\"=\"lan\";\"net\"=\"10.31.0.0/24\";\"vrid\"=20}\n:set (\$cfmVlans->\"302\") {\"name\"=\"Z\";\"zone\"=\"lan\"}\n:set (\$cfmVlans->\"303\") {\"name\"=\"W\";\"zone\"=\"lan\";\"net\"=\"10.33.0.0/24\";\"vrid\"=300}\n:set (\$cfmVlans->\"304\") {\"name\"=\"V\";\"l3\"=\"no\"}\n:set (\$cfmVlans->\"30\"->\"vrid\") 5\n"); :local ck [$cfmCheck quiet=yes]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; :foreach e in=($ck->"warn") do={ :put ("W " . $e) }; /file/set [/file/find name="cfm/work/vlans.rsc"] contents=$e2eV9')
echo "$out" | grep -q "ERR cfm-CHK048.*vlans.rsc: VLAN 300:.*sw1" && echo "$out" | grep -q "ERR cfm-CHK049 .*VLAN 301.*20.*20" && echo "$out" | grep -q "ERR cfm-CHK046 .*VLAN 302" && echo "$out" | grep -q "ERR vlans.rsc: VLAN 303: vrid 300 (1-255)" && echo "$out" | grep -q "W cfm-CHK047.*vlans.rsc: VLAN 30:" && ! echo "$out" | grep -q "VLAN 304" && ok "Prüfung: VRRP-ID über 255 fehlt, doppelt, ungültig, VLAN ohne net (DR1.6)" || { bad "Prüfung vrid"; echo "$out" | grep -i "vrid\|VRRP\|VLAN 30"; }
# asymRouting (DR3.2, DR3.2.1): "internet" und/oder Netze als Liste; mit NAT der Zone ins Internet (lan "*wan" im
# Labor) nur Warnung; ein Netz darf kein eigenes VLAN sein
out=$(mgr ':global e2eV3 [/file/get [/file/find name="cfm/work/vlans.rsc"] contents]; :global cfmCheck; /file/set [/file/find name="cfm/work/vlans.rsc"] contents=($e2eV3 . ":set (\$cfmVlans->\"20\"->\"asymRouting\") {\"internet\";\"10.9.0.0/16\";\"192.168.30.0/24\"}\n:set (\$cfmVlans->\"30\"->\"asymRouting\") \"ja\"\n"); :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; :foreach e in=($ck->"warn") do={ :put ("W " . $e) }')
echo "$out" | grep -q "ERR cfm-CHK037.*v.*lans.rsc: VLAN 30: asymRouting ja" && echo "$out" | grep -q "W cfm-CHK044.*vlans.rsc: VLAN 20: asymRouting.*lan" && echo "$out" | grep -q "ERR cfm-CHK038 .*VLAN 20.*192.168.30.0/24.*30" && ! echo "$out" | grep -q "asymRouting 10.9.0.0/16" && ok "Prüfung: asymRouting internet oder Netz (Liste), kein eigenes VLAN, Warnung bei NAT der Zone (DR3.2, DR3.2.1)" || { bad "Prüfung asymRouting"; echo "$out" | grep -i asym; }
mgr ':global e2eV3; /file/set [/file/find name="cfm/work/vlans.rsc"] contents=$e2eV3' >/dev/null

step "10. Backup-Spiegel & Vault-Backup"
for _ in $(seq 1 50); do r 3 ':put ([:len [/file/find where name="cfm/meta/rings.dat"]] + [:len [/file/find where name="cfm/archive/v4/index.dat"]])' | grep -qx 2 && break; sleep 8; done
expect 3 '[:len [/file/find where name="cfm/archive/v4/lib/agent.rsc"]] = 1' "cm2: Archiv v4 gespiegelt"
expect 3 '[:len [/file/find where name="cfm/meta/rings.dat"]] = 1' "cm2: Ringe gespiegelt"
# Tick des Backups ohne geladene Daten (Bekannter Fehler 2026-11-08): neueste Version noch nicht gespiegelt ->
# $cfmIsPrimary nimmt die Managerliste aus cfm-conf statt abzubrechen (der Tick fiel samt Spiegel aus)
out=$(r 3 '/system script run cfm-mgr; :global cfmG; :set cfmG; :local f "cfm/meta/rings.dat"; :local c [/file/get $f contents]; /file/set $f contents="{\"latest\":99}"; :global cfmIsPrimary; :local p "x"; :onerror e in={ :set p [$cfmIsPrimary] } do={ :set p ("ERR " . $e) }; /file/set $f contents=$c; :put ("P=" . $p)')
echo "$out" | grep -qx "P=false" && ok "cm2: \$cfmIsPrimary ohne ladbare Daten -> false (Managerliste aus cfm-conf)" || { bad "\$cfmIsPrimary auf cm2 ohne Daten"; echo "$out" | tail -2; }
out=$(mgr ':global cfmG; :set cfmG; :global cfmIsPrimary; :put ("P=" . [$cfmIsPrimary] . " G=" . [:typeof $cfmG])')
echo "$out" | grep -qx "P=true G=array" && ok "cm1: \$cfmIsPrimary lädt die Daten weiter selbst (Primary)" || { bad "\$cfmIsPrimary auf cm1"; echo "$out" | tail -2; }
expect 1 '[:len [/file/find where name~"^cfm/vault/.*-vault.bak"]] = 1' "cm1: verschlüsseltes Vault-Backup (.bak)"

step "11. Archiv aufräumen"
out=$(mgr ':global cfmArchivePrune; :put ("AP=" . [$cfmArchivePrune keep=1])')
# v1-v5: v3 ist kaputt (Schritt 7), v5 das Lease-Release aus Schritt 9 auf allen Ringen
echo "$out" | grep -q "AP=3" && ok "3 alte Versionen gelöscht" || bad "Archiv: $(echo "$out" | tail -1)"
expect 1 '[:len [/file/find where name~"^cfm/archive/v[124](/|\$)"]] = 0' "v1, v2 und v4 samt Verzeichnis entfernt"
expect 1 '[:len [/file/find where name="cfm/archive/v3/index.dat"]] = 1' "v3 bleibt (sw1 meldet sie als bad)"
mgr '$cfmStatus' | grep "^sw1" | grep -q "bad v" && bad "\$cfmStatus zeigt die alte bad v3 nach neuerem ok" || ok "\$cfmStatus: alte bad v3 nach neuerem ok ausgeblendet"
expect 1 '[:len [/file/find where name="cfm/archive/v5/index.dat"]] = 1' "v5 bleibt (von den Ringen genutzt)"
# $cfmStatus holt veraltete Stände selbst ab (Soll ≠ Ist): Status von sw1 am Manager künstlich auf v0
v0=$(stat sw1 v)
out=$(mgr ':global cfmJson; :global cfmWrite; :global cfmStColT; :set cfmStColT ({}); :local s [$cfmJson "cfm/state/sw1/status.dat"]; :set ($s->"v") 0; $cfmWrite "cfm/state/sw1/status.dat" [:serialize to=json $s]; :global cfmStatus; $cfmStatus')
echo "$out" | grep -q "^$(txr MGR027 fr=".* sw1.*")" && ! echo "$out" | grep "^sw1" | grep -q " v0 " && [ "$(stat sw1 v)" = "$v0" ] && ok "\$cfmStatus holt den veralteten Stand von sw1 selbst ab (v$v0)" || { bad "\$cfmStatus ohne frischen Stand"; echo "$out" | head -4; }
# Sperre je Gerät 15 s, $cfmPush gibt das Gerät gleich wieder frei (DU1.5 Nachtrag)
out=$(mgr ':global cfmJson; :global cfmWrite; :global cfmNow; :global cfmStColT; :set ($cfmStColT->"sw1") [$cfmNow]; :local s [$cfmJson "cfm/state/sw1/status.dat"]; :set ($s->"v") 0; $cfmWrite "cfm/state/sw1/status.dat" [:serialize to=json $s]; :global cfmStatus; $cfmStatus')
echo "$out" | grep -q "^$(txr MGR027 fr=".* sw1.*")" && bad "\$cfmStatus: fetched sw1 again within 15 s" || ok "\$cfmStatus: no second fetch of sw1 within 15 s"
out=$(mgr ':global cfmPush; $cfmPush host=sw1; :delay 8s; :global cfmStatus; $cfmStatus')
echo "$out" | grep -q "^$(txr MGR027 fr=".* sw1.*")" && [ "$(stat sw1 v)" = "$v0" ] && ok "\$cfmStatus: fetches sw1 right after \$cfmPush" || { bad "\$cfmStatus after \$cfmPush without fresh state"; echo "$out" | head -4; }

step "12. Identitätsprüfung vor dem Secret-Push, Geräteschlüssel erneuern"
ser=$(stat sw1 serial)
out=$(mgr ':global cfmVaultGet; :global cfmVaultSet; :global e2eK [$cfmVaultGet "mac.'"$ser"'"]; $cfmVaultSet "mac.'"$ser"'" "falsch"; :put ("SP=" . [$cfmSecretPush host=sw1]); $cfmVaultSet "mac.'"$ser"'" $e2eK')
echo "$out" | grep -q "SP=0" && ok "Secret-Push ohne Identitätsnachweis verweigert" || bad "Secret-Push trotz falschem Schlüssel ($(echo "$out" | tail -1))"
mgr ':put ("SP=" . [$cfmSecretPush host=sw1])' | grep -q "SP=1" && ok "Secret-Push mit Identitätsnachweis" || bad "Secret-Push mit richtigem Schlüssel fehlgeschlagen"
k0=$(mgr ':global cfmVaultGet; :put [$cfmVaultGet "mac.'"$ser"'"]' | tail -1)
out=$(mgr '$cfmRekey host=sw1')
echo "$out" | grep -q "$(txr SEC022)" && ok "Rekey sw1" || { bad "Rekey sw1"; echo "$out" | tail -3; }
k1=$(mgr ':global cfmVaultGet; :put [$cfmVaultGet "mac.'"$ser"'"]' | tail -1)
[ -n "$k1" ] && [ "$k0" != "$k1" ] && ok "Vault hat den neuen Schlüssel" || bad "Vault-Schlüssel unverändert"
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
for _ in $(seq 1 40); do [ "$(stat sw1 t)" != "$t0" ] && break; sleep 3; done
[ "$(stat sw1 t)" != "$t0" ] && [ "$(stat sw1 res)" = ok ] && ok "sw1 akzeptiert das neu signierte Manifest" || bad "sw1 nach Rekey: $(stat sw1 res)"

step "13. RouterOS-Update per Befehl (Pakete vom Manager; im Labor: Downgrade auf 7.24.1)"
# Labor: cm1 hat zwei gleichwertige Default-Routen, die über das hier fehlende MGMT-Gateway führt
# ins Leere -> Internet für den Paket-Download über ether1 (Handobjekte, cfm fasst sie nicht an)
r 1 '/ip/route/add dst-address=0.0.0.0/1 gateway=10.0.2.2 comment=e2e; /ip/route/add dst-address=128.0.0.0/1 gateway=10.0.2.2 comment=e2e' >/dev/null
# Probe ohne Auftrag (TODO 37): nennt das fehlende Paket samt Ablageort, lädt nichts, überspringt ph1
out=$(mgr '$cfmUpgrade ver=7.24.1 all=yes check=yes')
echo "$out" | grep -q "$(txr "ONB009|ROS010" host=".*ph1" name=".*ph1")" && echo "$out" | grep -q "routeros-7.24.1.npk: $(txr ROS036)" && echo "$out" | grep -q "$(txr ROS042 ver='7.24.1' pdir='cfm/pkg/7.24.1')" && echo "$out" | grep -q "$(txr ROS021)" && ok "check=yes: fehlendes Paket gemeldet, Platzhalter übersprungen" || { bad "check=yes"; echo "$out" | tail -6; }
# upgrade.dat gibt es vor dem ersten Auftrag noch nicht: $cfmJson liefert dann ein leeres Array
mgr ':global cfmJson; :put ("C=" . [:len [/file/find where name="cfm/pkg/7.24.1/routeros-7.24.1.npk"]] . "/" . [:len [$cfmJson "cfm/meta/upgrade.dat"]])' | grep -q "C=0/0" && ok "check=yes: nichts geladen, kein Auftrag" || bad "check=yes hat geladen oder beauftragt"
echo "$out" | grep "^sw1 " | grep -q "$(txr ROS044 x="[0-9].*")" && ok "sw1 meldet den freien Platz (fs)" || bad "sw1 ohne Angabe zum freien Platz: $(echo "$out" | grep '^sw1')"
# Vorabversionen (TODO 36): alpha < beta < rc < fertig, Zusätze wie " (stable)" zählen nicht
out=$(mgr ':global cfmVerGe; :local n 0; :foreach c in={{"7.25beta5";"7.24.4";true};{"7.24.4";"7.25beta5";false};{"7.25rc1";"7.25beta5";true};{"7.25";"7.25rc2";true};{"7.25rc2";"7.25";false};{"7.25.1";"7.25";true};{"7.25beta10";"7.25beta9";true};{"7.25alpha1";"7.25beta1";false};{"7.24.5 (stable)";"7.24.5";true};{"7.24";"7.24.0";true};{"7.9";"7.24.5";false};{"7.25beta5";"7.25beta5";true}} do={ :if ([$cfmVerGe ($c->0) ($c->1)] = ($c->2)) do={ :set n ($n + 1) } else={ :put ("FALSCH " . ($c->0) . " >= " . ($c->1)) } }; :put ("VG=" . $n)')
echo "$out" | grep -q "VG=12" && ok "\$cfmVerGe: 12 Fälle mit Vorabversionen" || { bad "\$cfmVerGe"; echo "$out" | grep FALSCH; }
# Beta der nächsten Unterversion des Images (7.24.x -> 7.25beta5, 7.25rc1 -> 7.26beta5)
mi=$(r 2 ':put [/system/resource/get version]' | head -1 | sed -E 's/^7\.([0-9]+).*/\1/')
nb="7.$((mi + 1))beta5"
out=$(mgr "\$cfmUpgrade ver=$nb host=sw1 check=yes")
echo "$out" | grep "^sw1 " | grep -q "upgrade" && ok "check=yes: Beta der nächsten Version ($nb) ist ein Upgrade, kein Downgrade" || { bad "Richtung bei $nb"; echo "$out" | grep "^sw1"; }
# (a) sw1: Wartungsfenster in einer Stunde -> Paket wird sofort geladen, Neustart geplant
now=$(r 1 ':put ([/system/clock/get date] . " " . [/system/clock/get time])' | head -1)
at=$(date -d "@$(( $(date -d "$now" +%s) + 3600 ))" '+%Y-%m-%d %H:%M')
out=$(mgr '$cfmUpgrade ver=7.24.1 host=sw1 at="'"$at"'"')
echo "$out" | grep -q "$(txr ROS032 name="sw1" how="downgrade" ver="7.24.1" w="am $at")" && ok "Auftrag sw1 für das Wartungsfenster $at" || { bad "Auftrag sw1"; echo "$out" | tail -3; }
expect 1 '[/file/get [find where name="cfm/pkg/7.24.1/routeros-7.24.1.npk"] size] > 1000000' "cm1: Paket 7.24.1 (x86) vor dem Rollout geladen"
# SFTP zwischen CHRs ist langsam (~100 KB/s): das 20-MB-Paket braucht einige Minuten
for _ in $(seq 1 100); do r 2 ':put [:len [/system/scheduler/find where name="cfm-upgrade"]]' | grep -qx 1 && break; sleep 6; done
expect 2 '[:tostr [/system/scheduler/get [find where name="cfm-upgrade"] start-time]] = "'"${at#* }"':00" and [/file/get [find where name="routeros-7.24.1.npk"] size] > 1000000' "sw1: Paket geladen, Neustart für $at geplant"
mgr '$cfmUpgrade ver=7.24.1 host=sw1 check=yes' | grep -q "$(txr ROS028)cfm/pkg/7.24.1/" && ok "check=yes: Paket vorhanden" || bad "check=yes nach dem Download"
mgr ':global cfmPkgOk; :put ("NPK=" . [$cfmPkgOk "cfm/pkg/7.24.1/routeros-7.24.1.npk"])' | grep -q "NPK=true" && ok "NPK-Kennung des echten Pakets erkannt" || bad "NPK-Kennung nicht erkannt"
# zu wenig Platz (TODO 38): gemeldeten Wert von cm2 kurz auf 5 MB setzen -> kein Auftrag, Status zurück
out=$(mgr ':global cfmJson; :global cfmWrite; :global cfmRead; :local f "cfm/state/cm2/status.dat"; :local raw [$cfmRead $f]; :local s [$cfmJson $f]; :set ($s->"fs") 5000000; $cfmWrite $f [:serialize to=json $s]; :onerror e in={ $cfmUpgrade ver=7.24.1 host=cm2 check=yes; $cfmUpgrade ver=7.24.1 host=cm2 } do={ :put ("ERR " . $e) }; $cfmWrite $f $raw')
echo "$out" | grep "^cm2 " | grep -q "$(txr ROS025)" && echo "$out" | grep -q "$(txr ROS030 name="cm2")" && echo "$out" | grep -q "$(txr ROS031)" && ok "Manager: kein Auftrag bei zu wenig Platz" || { bad "Platzprüfung am Manager"; echo "$out" | tail -4; }
mgr ':global cfmJson; :put ("N=" . [:len [$cfmJson "cfm/meta/upgrade.dat"]])' | grep -q "N=1" && ok "nur der Auftrag für sw1 offen" || bad "Aufträge nach der Platzprüfung: $(mgr ':global cfmJson; :put [:tostr [$cfmJson "cfm/meta/upgrade.dat"]]' | tail -1 | cut -c1-80)"
# Pakete offener Aufträge auf den Backup spiegeln (TODO 7): nach einer Beförderung laden die Geräte dort
psz=$(r 1 ':put [/file/get [find where name="cfm/pkg/7.24.1/routeros-7.24.1.npk"] size]' | tail -1 | tr -dc 0-9)
mirror 150 | grep -q MIR=true || echo "    (Spiegel-Lauf auf cm2 ohne Rückmeldung)"
for _ in $(seq 1 60); do [ "$(r 3 ':onerror e in={ :put [/file/get [find where name="cfm/pkg/7.24.1/routeros-7.24.1.npk"] size] } do={ :put 0 }' | tail -1 | tr -dc 0-9)" = "$psz" ] && break; sleep 5; done
expect 3 '[/file/get [find where name="cfm/pkg/7.24.1/routeros-7.24.1.npk"] size] = '"$psz"' and [:tostr ([:deserialize from=json [/file/get cfm/meta/upgrade.dat contents]]->"sw1"->"path")] = "cfm/pkg/7.24.1"' "cm2 (Backup): Paket des offenen Auftrags gespiegelt, Auftrag mit eigener Ablage"
# (b) cm2: sofort -> Download, Neustart, Downgrade, Rückmeldung
out=$(mgr '$cfmUpgrade ver=7.24.1 host=cm2')
echo "$out" | grep -q "$(txr ROS032 name="cm2" how="downgrade" ver="7.24.1" w="$(txr ROS039)")" && ok "Auftrag cm2 (sofort)" || { bad "Auftrag cm2"; echo "$out" | tail -3; }
for _ in $(seq 1 100); do [ "$(stat cm2 ros | cut -d' ' -f1)" = 7.24.1 ] && break; sleep 6; done
[ "$(stat cm2 ros | cut -d' ' -f1)" = 7.24.1 ] && ok "cm2 läuft mit 7.24.1 (Downgrade sofort)" || bad "cm2: $(stat cm2 ros) $(stat cm2 upg)"
# (c) sw1: Auftrag zurückziehen -> geplanter Neustart und Paket verschwinden
mgr '$cfmUpgrade cancel=yes host=sw1' >/dev/null
for _ in $(seq 1 30); do r 2 ':put [:len [/system/scheduler/find where name="cfm-upgrade"]]' | grep -qx 0 && break; sleep 3; done
expect 2 '[:len [/system/scheduler/find where name="cfm-upgrade"]] = 0 and [:len [/file/find where name="routeros-7.24.1.npk"]] = 0' "sw1: zurückgezogener Auftrag - Neustart und Paket entfernt"
for _ in $(seq 1 30); do mgr ':global cfmJson; :put ("N=" . [:len [$cfmJson "cfm/meta/upgrade.dat"]])' | grep -q "N=0" && break; sleep 4; done
mgr ':global cfmJson; :put ("N=" . [:len [$cfmJson "cfm/meta/upgrade.dat"]])' | grep -q "N=0" && ok "erledigte Aufträge ausgetragen" || bad "Aufträge noch offen"
# (d) der Agent prüft den Platz selbst (TODO 38): Auftrag mit übergroßer Paketangabe direkt in upgrade.dat
mgr ':global cfmJson; :global cfmWrite; :global cfmManifests; :global cfmNow; :local o [$cfmJson "cfm/meta/upgrade.dat"]; :set ($o->"sw1") ({"rv"="v7.24.1";"at"="";"id"=("i" . [$cfmNow]);"how"="downgrade";"path"="cfm/pkg/7.24.1";"files"={{"routeros-7.24.1.npk";900000000}}}); $cfmWrite "cfm/meta/upgrade.dat" [:serialize to=json $o]; $cfmManifests; $cfmPush host=sw1' >/dev/null
for _ in $(seq 1 30); do stat sw1 upg | grep -q "^$(txr APL033)" && break; sleep 4; done
stat sw1 upg | grep -q "^$(txr APL033)" && ok "sw1: Agent lädt nichts bei zu wenig Platz ($(stat sw1 upg))" || bad "sw1 Platzprüfung: '$(stat sw1 upg)'"
expect 2 '[:len [/file/find where name="routeros-7.24.1.npk"]] = 0 and [:len [/system/scheduler/find where name="cfm-upgrade"]] = 0' "sw1: kein Paket geladen, kein Neustart geplant"
mgr '$cfmUpgrade cancel=yes host=sw1' >/dev/null
for _ in $(seq 1 30); do [ -z "$(stat sw1 upg)" ] && break; sleep 3; done
[ -z "$(stat sw1 upg)" ] && ok "sw1: Auftrag zurückgezogen, Meldung weg" || bad "sw1 nach dem Zurückziehen: $(stat sw1 upg)"
r 1 '/file/add name="cfm/pkg/7.0.0/routeros-7.0.0.npk" contents="x"' >/dev/null
# keine NPK-Kennung: die Probe meldet das, ohne die Datei anzufassen (TODO 37)
mgr ':global cfmPkgFetch; :put ("E=" . ([$cfmPkgFetch ver=7.0.0 arch=x86_64 pkg=routeros dl=no]->"err"))' | grep -q "E=$(txr 'ROS004|ROS005')" && ok "Datei ohne NPK-Kennung erkannt" || bad "NPK-Prüfung der Fälschung"
expect 1 '[:len [/file/find where name="cfm/pkg/7.0.0/routeros-7.0.0.npk"]] = 1' "Probe lässt die Datei liegen"
# Download mit Wiederholung (Abbrüche „Bad message“ im Labor): eine Version, die es nicht gibt (404), dreimal versucht
out=$(mgr ':global cfmPkgFetch; :put ("E=" . ([$cfmPkgFetch ver=7.0.1 arch=x86_64 pkg=routeros]->"err"))')
echo "$out" | grep -q "E=$(txr ROS003 n=3)" && echo "$out" | grep -q "$(txr ROS038 n=3)" && ok "Paket-Download: drei Versuche, dann Fehler" || { bad "Paket-Download mit Wiederholung"; echo "$out" | tail -4; }
expect 1 '[:len [/log/find where message~"^cfm-ROS002 .*routeros-7.0.1.npk.* 2 "]] = 1 and [:len [/file/find where name~"7.0.1"]] <= 1 and [:len [/file/find where name="cfm/pkg/7.0.1/routeros-7.0.1.npk"]] = 0' "Paket-Download: Warnung je Fehlversuch, keine Reste"
mgr '$cfmPkgPrune' >/dev/null
expect 1 '[:len [/file/find where name~"^cfm/pkg/7.0.0"]] = 0 and [:len [/file/find where name="cfm/pkg/7.24.1/routeros-7.24.1.npk"]] = 1' "Paketversion ohne Einsatz gelöscht, 7.24.1 bleibt"

# (e) eingebautes Update über einen Spiegel (TODO 38, DV1.5): cm2 von 7.24.1 zurück auf die Version
#     des Images; tools/upgrade-mirror.py lauscht auf LABPORT+90, die VMs erreichen ihn als 10.0.2.100
tv=$(r 1 ':put [/system/resource/get version]' | head -1 | cut -d' ' -f1)
mkdir -p "$LAB/mirror"
python3 "$ROOT/tools/upgrade-mirror.py" "$tv" --port $((LABPORT + 90)) --bind 127.0.0.1 --dir "$LAB/mirror" > "$LAB/mirror.log" 2>&1 &
mpid=$!
sleep 3
out=$(mgr "\$cfmUpgrade ver=$tv host=cm2 via=mirror mirror=10.0.2.100 check=yes")
echo "$out" | grep "^cm2 " | grep -q "$(txr ROS019 vt="$(txr ROS018 mip=10.0.2.100)")" && echo "$out" | grep -q "$(txr ROS021)" && ok "check=yes mit via=mirror" || { bad "check=yes via=mirror"; echo "$out" | tail -3; }
mgr '$cfmUpgrade ver=7.24.1 host=sw1 via=internet check=yes' | grep "^sw1 " | grep -q "$(txr ROS020)" && ok "via=internet: Downgrade abgelehnt" || bad "via=internet mit Downgrade"
out=$(mgr ':onerror e in={ $cfmUpgrade ver=7.24.9 host=cm2 via=mirror } do={ :put ("ERR " . $e) }')
echo "$out" | grep -q "ERR $(txr ROS040)" && ok "via=mirror ohne Adresse abgelehnt" || { bad "via=mirror ohne Adresse"; echo "$out" | tail -3; }
out=$(mgr "\$cfmUpgrade ver=$tv host=cm2 via=mirror mirror=10.0.2.100")
echo "$out" | grep -q "$(txr ROS022 name=cm2 ver="$tv" vt="$(txr ROS018 mip=10.0.2.100)" w="$(txr ROS039)")" && ok "Auftrag cm2 über den Spiegel" || { bad "Auftrag cm2 via=mirror"; echo "$out" | tail -3; }
for _ in $(seq 1 100); do [ "$(stat cm2 ros | cut -d' ' -f1)" = "$tv" ] && break; sleep 6; done
[ "$(stat cm2 ros | cut -d' ' -f1)" = "$tv" ] && ok "cm2 läuft mit $tv (eingebautes Update vom Spiegel)" || { bad "cm2 via=mirror: $(stat cm2 ros) $(stat cm2 upg)"; tail -5 "$LAB/mirror.log"; }
grep -q "GET /routeros/$tv/routeros-$tv.npk" "$LAB/mirror.log" && ok "Paket kam vom Spiegel" || bad "kein Paketabruf am Spiegel"
for _ in $(seq 1 40); do r 3 ':put ("M=" . [:len [/ip/dns/static/find where comment="cfm-sys:upgrade-mirror"]] . [/system/package/update/get mode])' | grep -q "M=0https" && break; sleep 5; done
if r 3 ':put ([:len [/ip/dns/static/find where comment="cfm-sys:upgrade-mirror"]] = 0 and [/system/package/update/get mode] = "https")' | grep -q true; then ok "cm2: Spiegel-Eintrag entfernt, Update wieder über https"; else
  bad "cm2: Spiegel-Eintrag oder mode=http geblieben"; r 3 ':put ("DNS=" . [:len [/ip/dns/static/find where comment="cfm-sys:upgrade-mirror"]] . " mode=" . [/system/package/update/get mode] . " state=" . [/file/get cfm/state.json contents])' | tail -1; fi
kill $mpid 2>/dev/null

mgr ':global cfmInvLoad; :global cfmInvSave; :local i [$cfmInvLoad]; :set ($i->"ph1"); $cfmInvSave $i' >/dev/null

step "14. Verkabelung (LLDP, Netzplan) und WLAN (PPSK, Kanäle)"
applied() { # applied <name> [rolle]: Lauf erzwingen und abwarten, true bei res=ok. Vorher warten, bis kein
  # Agent-Lauf mehr läuft (sonst "Agent läuft bereits", der erzwungene Lauf kommt erst per Retry).
  # Bis zu 3 Versuche: Synchronisiert cm2 als Backup gerade seinen Spiegel, läuft der Abruf des
  # Agenten vom Primary gelegentlich in einen Timeout ("kein Manager erreichbar", kein Report).
  # Mit Rolle (nach invrole) zählt nur ein Report mit dieser Rolle: Ein verspäteter Report des vorigen Laufs
  # ändert t ebenso, der erzwungene Lauf kam dann nicht (Lab 2026-11-28 und 2026-12-05, cm2 ohne ap).
  local vm t0 n want="${2:-}"; case $1 in cm1) vm=1;; sw1) vm=2;; cm2) vm=3;; esac
  _ar() { [ "$(stat "$1" t)" != "$t0" ] && { [ -z "$want" ] || [ "$(stat "$1" role)" = "$want" ]; }; }
  for n in 1 2 3; do
    for _ in $(seq 1 40); do r "$vm" ':put [:len [/system/script/job/find where script="cfm-agent"]]' | tail -1 | grep -qx 0 && break; sleep 3; done
    t0=$(stat "$1" t); mgr "\$cfmPush host=$1 force=yes" >/dev/null
    for _ in $(seq 1 60); do _ar "$1" && break; sleep 4; done
    _ar "$1" && break
    echo "    ($1: kein Report${want:+ mit Rolle $want} nach dem Push, Versuch $n)"
  done
  _ar "$1" && [ "$(stat "$1" res)" = ok ]; }
# alle Geräte melden ihre Nachbarn mit dem nächsten Lauf
for h in sw1 cm2 cm1; do mgr "\$cfmPush host=$h force=yes" >/dev/null; done
for _ in $(seq 1 40); do [ -n "$(stat sw1 nb)" ] && [ -n "$(stat cm2 nb)" ] && [ -n "$(stat cm1 nb)" ] && break; sleep 5; done
out=$(mgr '$cfmLinks')
echo "$out" | grep -qE "^(cm1 +ether2 +sw1 +ether2|sw1 +ether2 +cm1 +ether2) +ok" && ok "Link cm1:ether2 - sw1:ether2 (beide Seiten melden)" || { bad "Link cm1-sw1 fehlt"; echo "$out" | tail -8; }
echo "$out" | grep -qE "^(cm1 +ether3 +cm2 +ether2|cm2 +ether2 +cm1 +ether3) +ok" && ok "Link cm1:ether3 - cm2:ether2 (beide Seiten melden)" || bad "Link cm1-cm2 fehlt"
# MNDP über einen Bridge-Port ohne Adresse hat die Quelle 0.0.0.0. Hinter einem Access-Port (PVE vor den
# Karten einer VM, DP1.2) landet es im VLAN: nachgestellt mit pvid=10 an cm1:ether3. cm1 verwirft es still (DR2.5)
expect 3 '[:typeof [:find [/ip/neighbor/discovery-settings/get protocol] "mndp"]] = "num"' "cm2 (stp=none): Nachbarsuche mit MNDP"
n0=$(r 1 ':put [:len [/log/find where message~"0.0.0.0:5678"]]' | tail -1 | tr -dc 0-9)
# Zähler davor in raw/prerouting (Handregel, cm1 hat als Nicht-Router keinen raw-Block): Kam überhaupt MNDP mit
# Quelle 0.0.0.0 an? Unterscheidet „cm2 hat nicht gesendet“ (Labor-Wackler, TODO) von „Filter greift nicht“
r 1 '/ip/firewall/raw/add chain=prerouting protocol=udp dst-port=5678 src-address=0.0.0.0 action=passthrough comment=e2e-mndp' >/dev/null
r 1 '/interface/bridge/port/set [find interface=ether3] pvid=10 frame-types=admit-all' >/dev/null
# Senden anstoßen: MNDP an cm2 kurz aus und wieder an. Sonst kam das erste Paket nach discover-interval (30 s)
# vereinzelt erst nach über 70 s. Mit zwei VMs nachgestellt (2026-11-21) kam es in 11 von 11 Fällen nach 3 s;
# im vollen Labor nicht immer -> nach 60 s ein zweiter Anstoß, insgesamt bis zu 120 s
nudge() { r 3 ':local p [/ip/neighbor/discovery-settings/get protocol]; /ip/neighbor/discovery-settings/set protocol=lldp; :delay 2s; /ip/neighbor/discovery-settings/set protocol=$p' >/dev/null; }
nudge
for k in $(seq 1 24); do sleep 5; [ "$(r 1 ':put [/ip/firewall/filter/get [find comment~"cfm:fwb" and src-address="0.0.0.0" and dst-port="5678"] packets]' | tail -1 | tr -dc 0-9)" -gt 0 ] 2>/dev/null && break; [ "$k" = 12 ] && nudge; done
r 1 '/interface/bridge/port/set [find interface=ether3] pvid=1 frame-types=admit-only-vlan-tagged' >/dev/null
n1=$(r 1 ':put [:len [/log/find where message~"0.0.0.0:5678"]]' | tail -1 | tr -dc 0-9)
mraw=$(r 1 ':put [/ip/firewall/raw/get [find comment=e2e-mndp] packets]' | tail -1 | tr -dc 0-9)
mflt=$(r 1 ':put [/ip/firewall/filter/get [find comment~"cfm:fwb" and src-address="0.0.0.0" and dst-port="5678"] packets]' | tail -1 | tr -dc 0-9)
r 1 '/ip/firewall/raw/remove [find comment=e2e-mndp]' >/dev/null
if [ "${mraw:-0}" = 0 ]; then
  # nichts angekommen: die Drop-Regel ist so nicht prüfbar (Labor-Wackler, cm2 sendet nicht), kein Fehler von cm1
  echo "  – übersprungen: cm1 hat in 120 s kein MNDP mit Quelle 0.0.0.0 empfangen (raw 0, Filter ${mflt:-?}; cm2 sendet nicht, TODO)"
else
  [ "${mflt:-0}" -gt 0 ] && ok "cm1: MNDP mit Quelle 0.0.0.0 still verworfen (DR2.5)" || bad "cm1: MNDP mit Quelle 0.0.0.0 angekommen (raw $mraw), Drop-Regel zählt nicht (Filter ${mflt:-?})"
fi
[ -n "$n0" ] && [ -n "$n1" ] && [ "$n1" -le "$n0" ] && ok "cm1: kein cfm-drop für MNDP mit Quelle 0.0.0.0" || bad "cm1: cfm-drop für 0.0.0.0:5678 im Log ($n0 -> $n1)"
expect 1 '[/file/get [find where name="cfm/state/topology.md"] contents] ~ "graph LR"' "topology.md mit Mermaid-Diagramm"
mgr '$cfmLinks accept=yes' | grep -q "$(txr NET001 ks="2")" && ok "Baseline mit 2 Links eingefroren" || bad "Baseline"
mgr ':global e2eH [/file/get [/file/find name="cfm/work/hosts/sw1.rsc"] contents]; /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=($e2eH . ":set (\$cfmHost->\"links\") {\"ether2\"=\"cm1:ether3\"}\n")' >/dev/null
out=$(mgr '$cfmLinks export=yes')
echo "$out" | grep -q "$(txr NET033 name=".*sw1" pt="ether2" w="cm1:ether3" got="cm1:ether2.*")" && ok "Hostfile-Angabe links wird geprüft" || { bad "Erwartung nicht geprüft"; echo "$out" | tail -4; }
expect 1 '[:len [/file/find where name="cfm/state/topology.dot"]] = 1 and [/file/get [find where name="cfm/state/topology.csv"] contents] ~ "device_a;port_a"' "Export: topology.dot und topology.csv"
mgr ':global e2eH; /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=$e2eH' >/dev/null
# NetBox-Abgleich (TODO 55): $cfmNetbox schreibt das Soll, der Agent meldet seine Ethernet-Ports, das Tool vergleicht
# mit einem kleinen Plan (ein Kabel cm1:ether2 - sw1:ether2, keine Ports, keine Adressen)
stat cm1 eth | grep -q "ether3" && ok "Agent meldet die Ethernet-Ports (status eth)" || bad "status eth fehlt: $(stat cm1 eth)"
nbn=$(mgr ':global cfmNetbox; :put ("NB=" . [$cfmNetbox])' | grep -o "NB=[0-9]*")
[ "$nbn" = "NB=3" ] && ok "\$cfmNetbox: Soll für 3 Geräte geschrieben" || bad "\$cfmNetbox ($nbn)"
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
# Werkzeuge in der Laborsprache (0.9.1: netbox-* übersetzt, TNC/TNI), Muster aus den IDs
out=$(CFM_LANG=$LANGX python3 "$ROOT/tools/netbox-compare.py" --plan "$LAB/nb-plan.json" --state "$LAB/nb-state" 2>&1)
echo "$out" | grep -qE "✘ cm1 ether3 +$(txe TNC049 s=cm2:ether2)" && ! echo "$out" | grep -qE "✘ (cm1|sw1) ether2 +(NetBox|LLDP)" \
  && ok "NetBox-Abgleich: geplantes Kabel passt zu LLDP, ungeplantes gemeldet" || { bad "NetBox-Abgleich Kabel"; echo "$out" | grep -A6 "^Kabel"; }
echo "$out" | grep -qE "✘ cm1 ether1 +$(txe TNC026)" && echo "$out" | grep -qE "✘ 192\.168\.10\.21 +$(txe TNC059 c=MGMT a=' \(.*sw1 vlan10\)')" \
  && echo "$out" | grep -qE "✘ 88 +$(txe TNC053 c=ONBOARD)" \
  && ok "NetBox-Abgleich: Ports (status eth), Adressen (Soll + Export) und VLANs" || { bad "NetBox-Abgleich Ports/Adressen/VLANs"; echo "$out" | tail -12; }
# Start-Import (Baustein 2): der Plan, den netbox-import.py aus cfm baut, passt ohne Abweichung zum Abgleich
python3 "$ROOT/tools/netbox-import.py" --site labor --state "$LAB/nb-state" --save-plan "$LAB/nb-import.json" >/dev/null 2>&1
out=$(CFM_LANG=$LANGX python3 "$ROOT/tools/netbox-compare.py" --plan "$LAB/nb-import.json" --state "$LAB/nb-state" 2>&1)
echo "$out" | grep -qE "^($(txe TNC073 a=0)|$(txe TNC074))" && ok "NetBox-Import: Plan aus cfm ohne Abweichung" || { bad "NetBox-Import: Plan weicht ab"; echo "$out" | tail -8; }
# Gerätesuche (TODO 53): live über die drei VMs; im Labor gibt es nur die Geräte selbst – ihren Ort liefert LLDP
mgr '$cfmFind' | grep -q "$(txr NET016)" && ok "\$cfmFind ohne Angaben: Aufruf" || bad "\$cfmFind ohne Angaben"
swm=$(stat sw1 mac)
out=$(mgr '$cfmFind sw1')
echo "$out" | grep -qE "^$swm +192\.168\.10\.21\+? +sw1 +cm1 ether2 +10 +$(txe NET021 | cut -d, -f1)" && echo "$out" | grep -q "$(txr NET027)" && ok "\$cfmFind sw1: eigenes Gerät dort, wo LLDP es sieht (cm1:ether2)" || { bad "\$cfmFind sw1"; echo "$out" | tail -4; }
swl=$(echo "$swm" | tr 'A-F' 'a-f' | tr -d ':')
mgr ':global e2eL [/file/get [/file/find name="cfm/work/leases.rsc"] contents]; /file/set [/file/find name="cfm/work/leases.rsc"] contents=($e2eL . ":set (\$cfmLeases->\"10\") {\"e2e-gast\"={\"mac\"=\"'"$(echo "$swm" | tr 'A-F' 'a-f')"'\";\"ip\"=99}}\n")' >/dev/null
mgr '$cfmFind E2E-GAST' | grep -q "^$swm " && mgr ':put [:serialize to=json [$cfmFind E2E-GAST quiet=yes]]' | grep -q '"192.168.10.99"' && ok "\$cfmFind: Name und feste IP aus leases.rsc, groß/klein egal" || bad "\$cfmFind: Name/IP aus leases.rsc"
mgr ':global e2eL; /file/set [/file/find name="cfm/work/leases.rsc"] contents=$e2eL' >/dev/null
mgr "\$cfmFind $swl" | grep -q "^$swm " && ok "\$cfmFind: MAC ohne Trenner in Kleinbuchstaben" || bad "\$cfmFind: MAC ohne Trenner"
# Auswertung mit erfundenen Antworten (data=): Endpunkt = Port mit den wenigsten MACs, WLAN vom CAPsMAN
mgr ':global cfmWrite; $cfmWrite "cfm/state/find-e2e.json" ("{\"swY\":{\"f\":[[\"02:00:00:00:0C:01\",\"ether7\",\"30\"],[\"02:00:00:00:0C:01\",\"ether9\",\"30\"],[\"02:00:00:00:0C:02\",\"ether9\",\"30\"],[\"02:00:00:00:0C:03\",\"ether9\",\"30\"],[\"02:00:00:00:0A:01\",\"ether1\",\"30\"]],\"n\":{\"ether9\":\",fremd-sw\",\"ether1\":\",apX\"},\"b\":[],\"a\":[[\"192.168.30.50\",\"02:00:00:00:0C:01\",\"vlan30\"]],\"l\":[[\"192.168.30.51\",\"02:00:00:00:0A:01\",\"handy-e2e\",\"bound\",\"\"]],\"w\":[]},\"apX\":{\"f\":[[\"02:00:00:00:0A:01\",\"wifi1\",\"30\"]],\"n\":{\"ether1\":\",swY\"},\"b\":[],\"a\":[],\"l\":[],\"w\":[[\"02:00:00:00:0A:01\",\"apX-5g\",\"E2E-SSID\",\"-80\",\"5ghz-ax\",\"00:12:00\",\"30\",\"433000000\"]]}}")' | grep -i "error"
mgr '$cfmFind 192.168.30.50 data=state/find-e2e.json' | grep -qE "^02:00:00:00:0C:01 +192\.168\.30\.50 +swY ether7 +30" && ok "\$cfmFind: Endpunkt ist der Port mit den wenigsten MACs" || { bad "\$cfmFind: Endpunkt"; mgr '$cfmFind 192.168.30.50 data=state/find-e2e.json' | tail -3; }
mgr '$cfmFind handy data=state/find-e2e.json' | grep -qE "^02:00:00:00:0A:01 +192\.168\.30\.51 +handy-e2e +apX 5g +30 +E2E-SSID -80 dBm 433 Mbit/s" && ok "\$cfmFind: WLAN-Client mit AP, Band, SSID und Signal" || { bad "\$cfmFind: WLAN-Client"; mgr '$cfmFind handy data=state/find-e2e.json' | tail -3; }
out=$(mgr '$cfmFind signal=-75 data=state/find-e2e.json')
echo "$out" | grep -q "^$(txr NET027 res="1")" && echo "$out" | grep -q "^02:00:00:00:0A:01 " && ok "\$cfmFind signal=-75: nur der schwache WLAN-Client" || { bad "\$cfmFind signal="; echo "$out" | tail -3; }
out=$(mgr '$cfmFind host=swY port=ether9 data=state/find-e2e.json')
echo "$out" | grep -q "^$(txr NET027 res="2")" && ! echo "$out" | grep -q "^02:00:00:00:0C:01 " && echo "$out" | grep -q "$(txr NET025 inf="$(txr NET024 bl=fremd-sw), " bl=3)" && ok "\$cfmFind host= port=: was an einem Port hängt" || { bad "\$cfmFind host= port="; echo "$out" | tail -4; }
r 1 '/file/remove [find where name="cfm/state/find-e2e.json"]' >/dev/null
mgr '$cfmChannels' | grep -q "$(txr NET012)" && ok "Kanalbericht (Labor ohne Radios)" || bad "Kanalbericht"
# Kanal-Scan (DW3.2/DW3.3): ohne APs kein Vorschlag und keine Messdatei; Auswertung mit erfundenen Daten
out=$(mgr '$cfmWifiScan')
echo "$out" | grep -q "$(txr "SCN036|SCN037")" && ! echo "$out" | grep -q "^$(txr 'SCN015|SCN045')" && ok "WLAN-Scan ohne Messdaten: kein Vorschlag" || { bad "WLAN-Scan ohne Messdaten"; echo "$out" | tail -3; }
expect 1 '[:len [/file/find where name="cfm/state/wifiscan.json"]] = 0' "WLAN-Scan ohne Netze schreibt keine Messdatei"
echo "$out" | grep -q "^$(txr SCN053)\$" && ok "WLAN-Scan ohne band=: Hinweis auf 2,4 GHz als Standard (TODO 120)" || { bad "Hinweis band= fehlt"; echo "$out" | head -3; }
mgr '$cfmWifiScan band=5' | grep -q "^$(txr SCN053)\$" && bad "Hinweis band= trotz band=5" || ok "WLAN-Scan band=5: kein Hinweis auf den Standard"
# JSON als Funktionsargument nur in runden Klammern (sonst Syntaxfehler, siehe lib.rsc)
mgr ':global cfmWrite; $cfmWrite "cfm/state/wifiscan.json" ("{\"band\":\"2\",\"t\":\"e2e\",\"own\":{},\"aps\":{\"apA\":[[\"m00:00:00:00:00:01\",\"X\",2412,-40]],\"apB\":[[\"m00:00:00:00:00:02\",\"Y\",2462,-45]]}}")' | grep -i "error" 
out=$(mgr '$cfmWifiScan data=yes')
l=$(echo "$out" | grep "^$(txr "SCN015|SCN045" md="1/6/11.*" cs="1/6/11.*")")
echo "$l" | grep -q "$KOSTEN 0" && ! echo "$l" | grep -q "apA=2412" && ! echo "$l" | grep -q "apB=2462" && ok "WLAN-Scan data=yes: Vorschlag meidet die belegten Kanäle" || { bad "WLAN-Scan data=yes"; echo "$out" | tail -6; }
echo "$out" | grep -q "^$(txr "SCN015|SCN045" md="1/5/9 .*" cs="1/5/9 .*")" && ok "WLAN-Scan: Kanalsatz 1/5/9 (TODO 51)" || bad "Kanalsatz 1/5/9 fehlt"
# Andere Funknetze (TODO 51, DW3.5): Zigbee 18 (2440 MHz) bei apA verdrängt apA von Kanal 6, Thread
# "auto" bei apB bekommt Kanal 16 (2430 MHz: weit weg von apA auf 11 und apB auf 1, nicht neben 18)
mgr ':global e2eW [/file/get [/file/find name="cfm/work/wifi.rsc"] contents]; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW . ":set (\$cfmWifi->\"others\") {\"zb\"={\"type\"=\"zigbee\";\"ch\"=18;\"near\"=\"apA\"};\"ot\"={\"type\"=\"thread\";\"ch\"=\"auto\";\"near\"=\"apB\"};\"ml\"={\"type\"=\"milight-rgbw\"}}\n")' >/dev/null
out=$(mgr '$cfmWifiScan data=yes')
l=$(echo "$out" | grep "^$(txr "SCN015|SCN045" md="1/6/11.*" cs="1/6/11.*")")
echo "$out" | grep -q "$(txr SCN043 k=zb d="$(txr SCN042 d=zigbee ch=18), 2440 MHz.*apA")" && echo "$out" | grep -q "$(txr SCN043 k="ml" d="milight-rgbw, 2411,2442,2473 MHz.*")" && ok "WLAN-Scan nennt die anderen Funknetze" || { bad "andere Funknetze fehlen in der Ausgabe"; echo "$out" | grep -i netz; }
echo "$l" | grep -q "apA=2462" && echo "$l" | grep -q "apB=2412" && ok "WLAN-Scan: Zigbee bei apA verschiebt dessen Kanal" || { bad "Zigbee nicht eingerechnet"; echo "$out" | tail -12; }
echo "$out" | grep -A3 "^$(txr 'SCN015|SCN045' md='1/6/11.*' cs='1/6/11.*')" | grep -q "$(txr SCN050 k=ot t=thread bk=16 mhz=2430)" && ok "WLAN-Scan: Kanalvorschlag für Thread mit auto" || { bad "Kanalvorschlag Thread"; echo "$out" | tail -12; }
out=$(mgr ':global cfmCheck; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=([/file/get [/file/find name="cfm/work/wifi.rsc"] contents] . ":set (\$cfmWifi->\"radios\") {\"cm1\"={\"2\"=\"2437\"}}\n:set (\$cfmWifi->\"others\"->\"zb\"->\"near\") \"cm1\"\n:set (\$cfmWifi->\"others\"->\"x\") {\"type\"=\"wlan\"}\n:set (\$cfmWifi->\"others\"->\"y\") {\"type\"=\"thread\";\"ch\"=27}\n"); :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; :foreach e in=($ck->"warn") do={ :put ("W " . $e) }')
echo "$out" | grep -q "W cfm-CHW068.*cm1.*2437.*zb.*zigbee.*18.*2440" && ok "\$cfmCheck: Pin überdeckt Zigbee-Kanal" || { bad "Warnung Pin/Zigbee fehlt"; echo "$out" | grep -i others; }
echo "$out" | grep -q "ERR cfm-CHW060.*x.*wlan" && echo "$out" | grep -q "ERR cfm-CHW061.*y.*27" && ok "\$cfmCheck: others mit falschem Typ und Kanal" || { bad "Prüfung others"; echo "$out" | grep -i others; }
mgr ':global e2eW; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eW' >/dev/null
# minSignal neben der Trennschwelle (TODO 96): auf Bändern mit drop gilt join, minSignal nur noch auf den übrigen
out=$(mgr ':global cfmCheck; :global e2eW [/file/get [/file/find name="cfm/work/wifi.rsc"] contents]; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW . ":set (\$cfmWifi->\"steer\") {\"2\"={\"threshold\"=-75;\"drop\"=-92;\"join\"=-88}}\n:set (\$cfmWifi->\"minSignal\") -80\n"); :foreach e in=([$cfmCheck quiet=yes]->"note") do={ :put ("N " . $e) }; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eW')
echo "$out" | grep -q "N cfm-CHW080.*-80.*5.*2 join -88" && ok "\$cfmCheck: minSignal wirkt nicht auf Bänder mit Trennschwelle (Hinweis)" || { bad "Hinweis minSignal"; echo "$out" | grep "^N" | tail -4; }
# MLO je SSID (DW2.3.1): nur mit der Master-SSID, nur in deren VLAN, je Band alle oder keine weitere SSID
out=$(mgr ':global cfmCheck; :global e2eW [/file/get [/file/find name="cfm/work/wifi.rsc"] contents]; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW . ":set (\$cfmWifi->\"ssids\"->\"guest\"->\"mlo\") \"enabled\"\n:set (\$cfmWifi->\"ssids\"->\"iot\"->\"mlo\") \"ja\"\n"); :foreach e in=([$cfmCheck quiet=yes]->"err") do={ :put ("ERR " . $e) }; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eW')
echo "$out" | grep -q "ERR cfm-CHW016.*guest.*main" && echo "$out" | grep -q "ERR cfm-CHW017.*guest.*20" && echo "$out" | grep -q "ERR cfm-CHW015.*iot" && ok "\$cfmCheck: MLO an einer SSID ohne Master, in anderem VLAN, falscher Wert" || { bad "Prüfung MLO je SSID"; echo "$out" | grep ERR | tail -4; }
out=$(mgr ':global cfmCheck; :global e2eW [/file/get [/file/find name="cfm/work/wifi.rsc"] contents]; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW . ":set (\$cfmWifi->\"ssids\"->\"main\"->\"mlo\") \"enabled\"\n:set (\$cfmWifi->\"ssids\"->\"x\") {\"ssid\"=\"Demo-X\";\"vlan\"=20;\"bands\"=\"2\";\"mlo\"=\"enabled\"}\n"); :local ck [$cfmCheck quiet=yes]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; :foreach e in=($ck->"note") do={ :put ("N " . $e) }; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eW')
echo "$out" | grep -q "ERR cfm-CHW018.*2.*x.*event guest iot" && echo "$out" | grep -q "N cfm-CHW019.*main" && ! echo "$out" | grep -q "$(txr CHW018 b="5.*")" && ok "\$cfmCheck: MLO gemischt auf einem Band ist ein Fehler, Hinweis bei MLO an der Master-SSID" || { bad "Prüfung MLO gemischt"; echo "$out" | grep "ERR\|^N" | tail -5; }
# wifiDebug (DU3.5): Name wie im Inventar, Zeilenzahl
out=$(mgr ':global cfmCheck; :global e2eG [/file/get [/file/find name="cfm/work/global.rsc"] contents]; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG . ":set (\$cfmG->\"wifiDebug\") {\"CM1\"=5000;\"cm2\"=50}\n"); :local ck [$cfmCheck quiet=yes]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; :foreach e in=($ck->"warn") do={ :put ("W " . $e) }; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eG')
echo "$out" | grep -q "W cfm-CHK205.*CM1" && echo "$out" | grep -q "ERR cfm-CHK206.*cm2.*50" && ok "\$cfmCheck: wifiDebug mit unbekanntem Gerät und zu wenig Zeilen" || { bad "Prüfung wifiDebug"; echo "$out" | grep "ERR\|^W" | grep -i wifiDebug; }
# Vorschlag 5/6 GHz (TODO 93, DW3.9): Kanal und Breite je AP. apA, apB, apC hören sich mit -50 dBm, bei apC ein fremdes
# 80-MHz-Netz auf 36-48; apA/apB messen 20 dBm (unter 23: Grenze des Radios, kein Leistungsbonus), apC ohne Messung
# (30 dBm auf 100-112 möglich). Breit: zwei 80-MHz-Blöcke für drei APs -> apC 100-112 mit 80 (DFS 20), apA/apB je 40
# auf 36-48 (Breite 2 x 20) = 60; aktuell alle mit 80, apA/apB im selben Block (2 x 90) + DFS 20 = 200
mgr ':global cfmScanBlk; :put ("BL=" . [:tostr [$cfmScanBlk "5700/ax/eeCe"]] . "|" . [:tostr [$cfmScanBlk "2412/ax/"]] . "|" . [:tostr [$cfmScanBlk "5200/ax/eCee"]])' | grep -q "BL=5650;5730|2402;2422|5170;5250" && ok "Block eines Kanals aus dem Scan (5700/ax/eeCe -> 5650-5730)" || bad "cfmScanBlk"
# Zusätze hinter den Buchstaben (monitor auf Hardware, 18.11.: "5500/ax/Ceee/D" DFS, "/I") zählen nicht (TODO 95)
out=$(mgr ':global cfmScanBlk; :put ("BL=" . [:tostr [$cfmScanBlk "5500/ax/Ceee/D"]] . "|" . [:tostr [$cfmScanBlk "5660/ax/Ce/I"]] . "|" . [:tostr [$cfmScanBlk "5180/ax/D"]])')
echo "$out" | grep -q "BL=5490;5570|5650;5690|5170;5190" && ok "Block eines Kanals mit Zusatz /D bzw. /I (5500/ax/Ceee/D -> 5490-5570, TODO 95)" || { bad "cfmScanBlk mit /D"; echo "$out"; }
mgr ':global cfmWrite; $cfmWrite "cfm/state/wifiscan.json" ("{\"band\":\"5\",\"t\":\"e2e\",\"own\":{\"m00:00:00:00:0A:01\":\"apA\",\"m00:00:00:00:0B:01\":\"apB\",\"m00:00:00:00:0C:01\":\"apC\"},\"pw\":{\"apA\":{\"ch\":\"5180/ax/Ceee\",\"f\":5180,\"tx\":20},\"apB\":{\"ch\":\"5200/ax/eCee\",\"f\":5200,\"tx\":20},\"apC\":{\"ch\":\"5500/ax/Ceee\",\"f\":5500}},\"aps\":{\"apA\":[[\"m00:00:00:00:0B:01\",\"E\",5200,-50],[\"m00:00:00:00:0C:01\",\"E\",5500,-50]],\"apB\":[[\"m00:00:00:00:0A:01\",\"E\",5180,-50],[\"m00:00:00:00:0C:01\",\"E\",5500,-50]],\"apC\":[[\"m00:00:00:00:0A:01\",\"E\",5180,-50],[\"m00:00:00:00:0B:01\",\"E\",5200,-50],[\"m00:00:00:00:00:99\",\"Nachbar\",5180,-60,5170,5250]]}}")' | grep -i "error"
out=$(mgr '$cfmWifiScan data=yes')
l=$(echo "$out" | grep "^$(txr "SCN015|SCN045" md="wide.*" cs="wide.*")")
echo "$out" | grep -q "^$(txr 'SCN013|SCN044' r=200 cur=200 cs=' *apA=5180/80 apB=5200/80 apC=5500/80.*' s=' *apA=5180/80 apB=5200/80 apC=5500/80.*')" && ok "WLAN-Scan 5 GHz: aktueller Stand mit Breite und Kosten" || { bad "WLAN-Scan 5 GHz Aktuell"; echo "$out" | tail -9; }
# Kanal vor dem Scan (pre=, TODO 95) geht vor monitor-Werte der Messung; apC mit Zusatz /D bleibt 80 MHz breit
o95=$(mgr ':global cfmJson; :global cfmScanPlan; :global cfmInvLoad; :local sc [$cfmJson "cfm/state/wifiscan.json"]; $cfmScanPlan sc=$sc nb=({}) aps=({"apA";"apB";"apC"}) bd="5" inv=[$cfmInvLoad] pre=({"apA-5g"="5240/ax/eeeC/D";"apC-5g"="5500/ax/Ceee/D"})')
echo "$o95" | grep -q "^$(txr SCN014 cs=" .*apA=5240/80 apB=5200/80 apC=5500/80.*")" && ok "WLAN-Scan 5 GHz: aktueller Kanal aus der Lesung vor dem Scan (pre=), /D zählt nicht zur Breite" || { bad "cfmScanPlan pre="; echo "$o95" | grep -i "aktuell\|error"; }
# Pool der Vorlage mit drei 80-MHz-Blöcken (36-48, 52-64, 100-112; TODO 104): jeder AP bekommt einen eigenen
echo "$l" | grep -q "$KOSTEN 40 " && echo "$l" | grep -q "apC=55[0-6]0/80" && echo "$l" | grep -Eq "apA=5[123][0-9]0/80" && echo "$l" | grep -Eq "apB=5[123][0-9]0/80" && ok "WLAN-Scan 5 GHz breit: apC 80 MHz auf 100-112, apA/apB je 80 MHz auf 36-48 bzw. 52-64" || { bad "WLAN-Scan 5 GHz breit"; echo "$out" | tail -9; }
ba=$(echo "$l" | grep -o "apA=5[0-9]*" | cut -d= -f2); bb=$(echo "$l" | grep -o "apB=5[0-9]*" | cut -d= -f2)
[ -n "$ba" ] && [ -n "$bb" ] && [ $(( (ba - 5180) / 80 )) != $(( (bb - 5180) / 80 )) ] && ok "WLAN-Scan 5 GHz breit: apA und apB in getrennten 80-MHz-Blöcken" || bad "apA/apB überlappen ($ba/$bb)"
echo "$out" | grep -q "^$(txr "SCN015|SCN045" md="robust " r="20" cs="robust " bc="20")" && echo "$out" | grep -A2 "^$VORSCHLAG wide" | grep -Eq 'wifi.rsc: "radios"=\{"apA"=\{"5"="5[123][0-9]0/(40|80)"\};"apB"' && ok "WLAN-Scan 5 GHz: Plan robust und Zeile radios mit Breite" || { bad "WLAN-Scan 5 GHz robust/radios"; echo "$out" | tail -9; }
# Liste je AP ersetzt den Pool (5640 Wetterradar fällt bei dfs 1min-cac weg, 5660/80 reicht über 5725),
# Band aus, Pins anderer Bänder bleiben in der Zeile; all=yes nimmt alle EU-Kanäle dazu
mgr ':global e2eW [/file/get [/file/find name="cfm/work/wifi.rsc"] contents]; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW . ":set (\$cfmWifi->\"radios\") {\"apB\"={\"5\"=\"5640,5660,5680\";\"2\"=\"2437\"};\"apX\"={\"5\"=\"off\"}}\n")' >/dev/null
out=$(mgr '$cfmWifiScan data=yes')
echo "$out" | grep -q "^$(txr SCN010 ns=" apA 36 apB 4 apC 36")" && echo "$out" | grep -q "^$(txr "SCN015|SCN045" md="wide   " r="60" s=" apA=5[12][0-9]0/80 apB=56[68]0/40 apC=55[0-6]0/80.*" cs="wide   " bc="60")" && ok "WLAN-Scan 5 GHz: Liste je AP, kein Block über 5725 MHz, kein Wetterradar" || { bad "WLAN-Scan 5 GHz Liste je AP"; echo "$out" | tail -9; }
echo "$out" | grep -q "^$(txr SCN014 cs=" apA=5180/80 $(txr SCN012 cs=apB=5200/80) apC=5500/80")" && echo "$out" | grep -A2 "^$(txr 'SCN015|SCN045' md='wide.*' cs='wide.*')" | grep -q '"apB"={"2"="2437";"5"="56[68]0/40"};"apC"={"5"="55[0-6]0/80"};"apX"={"5"="off"}}' && ok "WLAN-Scan 5 GHz: aktueller Kanal außerhalb der Liste, Zeile radios behält 2,4-GHz-Pin und Band aus" || { bad "Aktuell/Zeile radios"; echo "$out" | grep "wifi.rsc\|Aktuell"; }
mgr '$cfmWifiScan data=yes all=yes' | grep -q "^$(txr SCN010 ns=" apA 42 apB 4 apC 42")" && ok "WLAN-Scan 5 GHz all=yes: alle EU-Kanäle" || bad "WLAN-Scan all=yes"
# dfs je AP (TODO 92): apB darf Wetterradar -> 5640 mit 20, 40 und 80 MHz kommen dazu (4 -> 7), Zeile nennt die Abweichung
mgr ':global e2eW; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW . ":set (\$cfmWifi->\"radios\") {\"apB\"={\"5\"=\"5640,5660,5680\"}}\n:set (\$cfmWifi->\"dfs\") {\"apB\"=\"10min-cac\"}\n")' >/dev/null
mgr '$cfmWifiScan data=yes' | grep -q "^$(txr SCN010 ns=" apA 36 apB 7 apC 36" dfo=", dfs 1min-cac, apB 10min-cac")" && ok "WLAN-Scan 5 GHz: dfs je AP erlaubt Wetterradar nur für apB" || { bad "WLAN-Scan dfs je AP"; mgr '$cfmWifiScan data=yes' | grep "^$(txr SCN010)"; }
mgr ':global e2eW; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eW' >/dev/null
# schwach gehörte eigene APs (-88 dBm): breit nimmt die Überlappung für 80 MHz in Kauf, robust nicht - mit dem
# früheren Pool (zwei 80-MHz-Blöcke für drei APs; die Vorlage hat seit TODO 104 drei)
mgr ':global e2eW; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW . ":set (\$cfmWifi->\"channels\"->\"5\"->\"freq\") \"5180,5200,5220,5240,5500,5520,5540,5560\"\n")' >/dev/null
mgr ':global cfmWrite; $cfmWrite "cfm/state/wifiscan.json" ("{\"band\":\"5\",\"t\":\"e2e\",\"own\":{\"m00:00:00:00:0A:01\":\"apA\",\"m00:00:00:00:0B:01\":\"apB\",\"m00:00:00:00:0C:01\":\"apC\"},\"pw\":{\"apA\":{\"f\":5180,\"tx\":20},\"apB\":{\"f\":5180,\"tx\":20},\"apC\":{\"f\":5180,\"tx\":20}},\"aps\":{\"apA\":[[\"m00:00:00:00:0B:01\",\"E\",5200,-88],[\"m00:00:00:00:0C:01\",\"E\",5500,-88]],\"apB\":[[\"m00:00:00:00:0A:01\",\"E\",5180,-88],[\"m00:00:00:00:0C:01\",\"E\",5500,-88]],\"apC\":[[\"m00:00:00:00:0A:01\",\"E\",5180,-88],[\"m00:00:00:00:0B:01\",\"E\",5200,-88]]}}")' | grep -i "error"
out=$(mgr '$cfmWifiScan data=yes')
echo "$out" | grep -q "^$(txr "SCN015|SCN045" md="wide   " r="48" cs="wide   " bc="48")" && echo "$out" | grep -q "$(txr SCN017 fo="0" ind="28" dm="20")" && echo "$out" | grep -q "^$(txr "SCN015|SCN045" md="robust " r="0" cs="robust " bc="0")" && ok "WLAN-Scan 5 GHz: breit mit, robust ohne Überlappung eigener APs" || { bad "breit/robust"; echo "$out" | tail -7; }
mgr ':global e2eW; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eW' >/dev/null
# Leistung als EIRP (TODO 96): tx am Anschluss + Antennengewinn g. apA 17+6 = 23 = Grenze -> Reserve bis 30 nur
# angenommen (1 je dB: 7 < DFS 20, apA bleibt auf 36-48); apB 15+0 und apC 17 ohne g bleiben Grenze des Radios. Ohne
# Netze auf 5 GHz trotzdem ein Vorschlag (freies Spektrum)
mgr ':global cfmWrite; $cfmWrite "cfm/state/wifiscan.json" ("{\"band\":\"5\",\"t\":\"e2e\",\"own\":{},\"pw\":{\"apA\":{\"ch\":\"5180/ax/Ceee\",\"f\":5180,\"tx\":17,\"g\":6},\"apB\":{\"ch\":\"5180/ax/Ceee\",\"f\":5180,\"tx\":15,\"g\":0},\"apC\":{\"ch\":\"5180/ax/Ceee\",\"f\":5180,\"tx\":17}},\"aps\":{\"apA\":[],\"apB\":[],\"apC\":[]}}")' | grep -i "error"
out=$(mgr '$cfmWifiScan data=yes')
echo "$out" | grep -q "^  $(txr SCN006 pl0="apA 5180: 17+6=23 dBm$(txr SCN051 x=23)")\$" && echo "$out" | grep -q "^  $(txr SCN005 pl0="apB 5180: 15+0=15 dBm$(txr SCN051 x=23)" cap=15)\$" && echo "$out" | grep -q "^  $(txr SCN005 pl0="$(txr SCN004 pl0='apC 5180: 17')$(txr SCN051 x=23)" cap=17)\$" && ok "WLAN-Scan 5 GHz: Leistung vor dem Scan als EIRP mit Antennengewinn (TODO 96)" || { bad "Leistung EIRP"; echo "$out" | grep -A4 "^Leistung"; }
echo "$out" | grep -Eq "^$(txe "SCN015|SCN045" md="wide   " r="7" s=" apA=5[12][0-9]0/80 apB=5[12][0-9]0/80 apC=5[12][0-9]0/80.*" cs="wide   " bc="7")" && ok "WLAN-Scan 5 GHz: ohne Netze ein Vorschlag, angenommene Reserve (7 dB) wiegt den DFS-Malus nicht auf" || { bad "Vorschlag freies Spektrum/EIRP"; echo "$out" | tail -7; }
# Suche (TODO 96): fünf APs wie an einem Standort am 19.11. (K = 4 je AP) - Vorschlag nie schlechter als der laufende Plan
mgr ':global cfmWrite; $cfmWrite "cfm/state/wifiscan.json" ("{\"band\":\"5\",\"t\":\"e2e\",\"own\":{\"m00:00:00:00:0A:01\":\"apA\",\"m00:00:00:00:0B:01\":\"apB\",\"m00:00:00:00:0C:01\":\"apC\",\"m00:00:00:00:0D:01\":\"apD\",\"m00:00:00:00:0E:01\":\"apE\"},\"pw\":{\"apA\":{\"ch\":\"5500/ax/Ceee/D\",\"f\":5500,\"tx\":24,\"g\":6},\"apB\":{\"ch\":\"5180/ax/Ceee\",\"f\":5180,\"tx\":15,\"g\":8},\"apC\":{\"ch\":\"5180/ax/Ceee\",\"f\":5180,\"tx\":15,\"g\":8},\"apD\":{\"ch\":\"5180/ax/Ceee\",\"f\":5180,\"tx\":17,\"g\":6},\"apE\":{\"ch\":\"5500/ax/Ceee/D\",\"f\":5500,\"tx\":24,\"g\":6}},\"aps\":{\"apA\":[[\"m00:00:00:00:0C:01\",\"E\",5180,-53],[\"mAA:00:00:00:00:01\",\"X\",5220,-76]],\"apB\":[],\"apC\":[[\"m00:00:00:00:0A:01\",\"E\",5500,-53],[\"m00:00:00:00:0E:01\",\"E\",5500,-74],[\"mAA:00:00:00:00:02\",\"X\",5220,-78],[\"mAA:00:00:00:00:03\",\"Y\",5220,-78]],\"apD\":[],\"apE\":[[\"m00:00:00:00:0C:01\",\"E\",5180,-74],[\"m00:00:00:00:0B:01\",\"E\",5180,-93],[\"mAA:00:00:00:00:04\",\"Z\",5500,-83]]}}")' | grep -i "error"
out=$(mgr '$cfmWifiScan data=yes')
ka=$(echo "$out" | grep "^$(txr "SCN013|SCN014|SCN044")" | grep -o "$KOSTEN [0-9]*" | tr -dc 0-9); kb=$(echo "$out" | grep "^$(txr "SCN015|SCN045" md="wide.*" cs="wide.*")" | grep -o "$KOSTEN [0-9]*" | tr -dc 0-9)
[ -n "$ka" ] && [ -n "$kb" ] && [ "$kb" -le "$ka" ] && ok "WLAN-Scan 5 GHz: fünf APs, breit ($kb) nicht schlechter als der laufende Plan ($ka)" || { bad "Suche schlechter als Aktuell ($kb > $ka)"; echo "$out" | tail -8; }
echo "$out" | grep -A1 "^$(txr 'SCN015|SCN045' md='robust.*' cs='robust.*')" | grep -q "$(txr SCN017 fo="[0-9]*" ind="0")" && ! echo "$out" | grep "^$(txr "SCN015|SCN045" md="robust.*" cs="robust.*")" | grep -q "$(txr SCN016)" && ok "WLAN-Scan 5 GHz robust: fünf APs ohne Überlappung eigener APs" || { bad "robust fünf APs"; echo "$out" | grep -A1 "^$(txr 'SCN015|SCN045' md='robust.*' cs='robust.*')"; }
nd=$(echo "$out" | grep "^$(txr 'SCN015|SCN045')" | grep -o "=55[0-9]0/" | wc -l); [ "$nd" -le 6 ] && ok "WLAN-Scan 5 GHz: nicht alle APs auf DFS ($nd von 10 Pins in breit/robust)" || { bad "zu viel DFS ($nd)"; echo "$out" | grep "^$(txr 'SCN015|SCN045')"; }
# Radio an der SRD-Grenze (TODO 124, Hardware 13.12.): apA misst auf 5745 8+6=14 dBm (Grenze 14), hört apB/apC auf
# 5180 mit -58. Bis 23 dBm zählt der Abstand wie gemessen - apA geht auf 52-64 (DFS, 23 dBm) statt auf 5745 zu bleiben
mgr ':global e2eW; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW . ":set (\$cfmWifi->\"channels\"->\"5\"->\"freq\") \"5180,5200,5220,5240,5260,5280,5300,5320,5745,5765,5785,5805\"\n")' >/dev/null
mgr ':global cfmWrite; $cfmWrite "cfm/state/wifiscan.json" ("{\"band\":\"5\",\"t\":\"e2e\",\"own\":{\"m00:00:00:00:0A:01\":\"apA\",\"m00:00:00:00:0B:01\":\"apB\",\"m00:00:00:00:0C:01\":\"apC\"},\"pw\":{\"apA\":{\"ch\":\"5745/ax/Ceee\",\"f\":5745,\"tx\":8,\"g\":6},\"apB\":{\"ch\":\"5180/ax/Ceee\",\"f\":5180,\"tx\":15,\"g\":8},\"apC\":{\"ch\":\"5180/ax/Ceee\",\"f\":5180,\"tx\":15,\"g\":8}},\"aps\":{\"apA\":[[\"m00:00:00:00:0B:01\",\"E\",5180,-58],[\"m00:00:00:00:0C:01\",\"E\",5180,-58],[\"mAA:00:00:00:00:01\",\"X\",5220,-72]],\"apB\":[[\"m00:00:00:00:0A:01\",\"E\",5745,-65]],\"apC\":[[\"m00:00:00:00:0A:01\",\"E\",5745,-65]]}}")' | grep -i "error"
out=$(mgr '$cfmWifiScan data=yes')
echo "$out" | grep -q "^  $(txr SCN052 pl0="apA 5745: 8+6=14 dBm$(txr SCN051 x=14)")\$" && ok "WLAN-Scan 5 GHz: Radio an der SRD-Grenze - bis 23 dBm wie gemessen (TODO 124)" || { bad "Leistungszeile SRD-Grenze"; echo "$out" | grep -A4 "^$(txr SCN011 pwl=)"; }
echo "$out" | grep -Eq "^$(txe "SCN015|SCN045" md="wide   " r="[0-9]+" s=" apA=5[23][0-9]0/80 .*" cs="wide   " bc="[0-9]+")" && ok "WLAN-Scan 5 GHz: apA verlässt 5745 (14 dBm) für 52-64 (23 dBm, DFS)" || { bad "apA bleibt auf SRD"; echo "$out" | tail -7; }
mgr ':global e2eW; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eW' >/dev/null
# DFS beim Scan (TODO 104, DW3.9.3): Klasse je Kanal (0 ohne, 1 DFS, 2 Wetterradar), Reihenfolge ohne DFS zuerst;
# ein Radio ohne Interface (CHR) wartet nicht; ein Messpunkt mit 0 Netzen rechnet mit den fremden Netzen seiner Nachbarn
out=$(mgr ':global cfmScanDfs; :local o ""; :foreach c in={"5180/ax/Ceee";"5500/ax/Ceee/D";"5620/ax/Ce";"5660/ax/Ce";"5240/ax/eeeC";"5260/ax";"5975/ax";"2412/ax"} do={ :set o ($o . [$cfmScanDfs $c]) }; :put ("DFS=" . $o)')
echo "$out" | grep -q "DFS=01210100" && ok "WLAN-Scan: DFS-Klasse je Kanal (5500 DFS, 5620/40 Wetterradar, 5240/80 ohne, TODO 104)" || { bad "cfmScanDfs"; echo "$out"; }
out=$(mgr ':global cfmScanWait; :put ("W=" . [$cfmScanWait ips=({"127.0.0.1"}) n="apQ-5g" bd="5" max=90 first=0 ap="apQ"])')
echo "$out" | grep -q "W=0" && ok "WLAN-Scan: kein Radio unter dem Namen - kein Warten auf die CAC" || { bad "cfmScanWait ohne Interface"; echo "$out"; }
mgr ':global cfmWrite; $cfmWrite "cfm/state/wifiscan.json" ("{\"band\":\"5\",\"t\":\"e2e\",\"own\":{\"m00:00:00:00:0A:01\":\"apA\",\"m00:00:00:00:0B:01\":\"apB\",\"m00:00:00:00:0C:01\":\"apC\"},\"pw\":{},\"aps\":{\"apA\":[],\"apB\":[[\"m00:00:00:00:0A:01\",\"E\",5500,-60],[\"mAA:00:00:00:00:01\",\"X\",5180,-50],[\"mAA:00:00:00:00:02\",\"Z\",5180,-70]],\"apC\":[[\"mAA:00:00:00:00:03\",\"Y\",5500,-50],[\"mAA:00:00:00:00:02\",\"Z\",5180,-60]]}}")' | grep -i "error"
out=$(mgr '$cfmWifiScan data=yes')
echo "$out" | grep -q "^$(tx SCN022 ap=apA l=2 wie="$(tx SCN020)" nm=apB | sed "s/ ([^)]*) - / .* - /")$" && echo "$out" | grep -q "^$(txr SCN038 ap=".*apA  *" row=" 5180:2/-50.*")" && ok "WLAN-Scan: Messpunkt ohne Netze rechnet mit den fremden Netzen des Nachbarn, der ihn hört (TODO 104)" || { bad "Messpunkt ohne Netze"; echo "$out" | head -5; }
mgr ':global cfmJson; :local s [$cfmJson "cfm/state/wifiscan.json"]; :put ("N=" . [:len ($s->"aps"->"apA")])' | grep -q "N=0" && ok "WLAN-Scan: Messdatei bleibt wie gemessen (apA ohne Netze)" || bad "Messdatei verändert"
# 6 GHz (PSC, kein DFS): ohne channels 6 kein Vorschlag; mit Pool 5975,6055,6135 zwei 160-MHz-Blöcke für zwei APs,
# apB meidet das fremde Netz auf 6135
mgr ':global cfmWrite; $cfmWrite "cfm/state/wifiscan.json" ("{\"band\":\"6\",\"t\":\"e2e\",\"own\":{\"m00:00:00:00:0A:02\":\"apA\",\"m00:00:00:00:0B:02\":\"apB\"},\"aps\":{\"apA\":[[\"m00:00:00:00:0B:02\",\"E\",6135,-55]],\"apB\":[[\"m00:00:00:00:0A:02\",\"E\",5975,-55],[\"m00:00:00:00:00:98\",\"N\",6135,-70,6105,6185]]}}")' | grep -i "error"
mgr '$cfmWifiScan data=yes' | grep -q "$(txr SCN002 bd='6')" && ok "WLAN-Scan 6 GHz ohne channels 6: kein Vorschlag" || bad "WLAN-Scan 6 GHz ohne channels"
mgr ':global e2eW [/file/get [/file/find name="cfm/work/wifi.rsc"] contents]; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW . ":set (\$cfmWifi->\"channels\"->\"6\") {\"band\"=\"6ghz-ax\";\"freq\"=\"5975,6055,6135\";\"width\"=\"20/40/80/160mhz\";\"sec\"=\"wpa3-psk\";\"pmf\"=\"required\"}\n")' >/dev/null
out=$(mgr '$cfmWifiScan data=yes')
echo "$out" | grep -q "^$(txr 'SCN015|SCN045' md='wide   ' cs='wide   ' r=0 bc=0 s=' *apA=6135/160 apB=\(5975\|6055\)/160.*')" && ok "WLAN-Scan 6 GHz: zwei 160-MHz-Blöcke, apB meidet das fremde Netz" || { bad "WLAN-Scan 6 GHz"; echo "$out" | tail -6; }
# 6 GHz ohne gemessene Netze (TODO 96, Hardware 19.11.: zwei APs hörten nichts): Vorschlag mit voller Breite
mgr ':global cfmWrite; $cfmWrite "cfm/state/wifiscan.json" ("{\"band\":\"6\",\"t\":\"e2e\",\"own\":{},\"aps\":{\"apA\":[],\"apB\":[]}}")' | grep -i "error"
mgr '$cfmWifiScan data=yes' | grep -Eq "^$(txe "SCN015|SCN045" md="wide   " r="0" s=" apA=[0-9]+/160 apB=[0-9]+/160.*" cs="wide   " bc="0")" && ok "WLAN-Scan 6 GHz: freies Spektrum, Vorschlag mit 160 MHz" || { bad "WLAN-Scan 6 GHz leer"; mgr '$cfmWifiScan data=yes' | tail -4; }
mgr ':global e2eW; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eW' >/dev/null
mgr ':global cfmWrite; $cfmWrite "cfm/state/wifiscan.json" ("{\"band\":\"2\",\"t\":\"e2e\",\"own\":{},\"aps\":{\"apA\":[],\"apB\":[]}}")' | grep -i "error" 
mgr '$cfmWifiScan data=yes' | grep -q "$(txr SCN023)" && ok "WLAN-Scan data=yes ohne Netze: kein Vorschlag" || bad "WLAN-Scan data=yes ohne Netze"
r 1 '/file/remove [find where name="cfm/state/wifiscan.json"]' >/dev/null
expect 1 '[:tostr [/interface/wifi/channel/get [find name="cfm-5g"] reselect-time]] = "03:00:00" and [/interface/wifi/channel/get [find name="cfm-5g"] skip-dfs-channels] = "10min-cac"' "cm1: Kanalprofil 5 GHz mit nächtlicher Neuwahl, dfs 1min-cac (ohne Wetterradar)"
# Je AP (TODO 72, DW3.7): Pool je AP (Liste in radios), txPower, Band aus ("off" -> Regel action=none)
mgr ':global e2eW7 [/file/get [/file/find name="cfm/work/wifi.rsc"] contents]; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW7 . ":set (\$cfmWifi->\"radios\") {\"cm1\"={\"5\"=\"5180,5200,5220\";\"2\"=\"off\"}}\n:set (\$cfmWifi->\"txPower\") {\"cm1\"={\"5\"=17}}\n:set (\$cfmWifi->\"dfs\") {\"cm1\"=\"no-cac\"}\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" radios/txPower" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 hat v$rv (Pool je AP, txPower, Band aus) angewendet" || { bad "cm1 Apply v$rv"; r 1 '/log/print where message~"^cfm-"' | tail -6; }
expect 1 '[:tostr [/interface/wifi/channel/get [find name="cfm-5g-cm1"] frequency]] = "5180;5200;5220" and [/interface/wifi/configuration/get [find name="cfm-m5-cm1"] channel] = "cfm-5g-cm1" and [/interface/wifi/configuration/get [find name="cfm-m5-cm1"] tx-power] = 17' "cm1: Pool je AP und txPower in der eigenen Master-Konfiguration"
expect 1 '[/interface/wifi/channel/get [find name="cfm-5g-cm1"] skip-dfs-channels] = "all" and [/interface/wifi/channel/get [find name="cfm-5g"] skip-dfs-channels] = "10min-cac"' "cm1: dfs je AP no-cac -> skip-dfs-channels all am eigenen Kanal, Band bleibt 1min-cac (DW3.10)"
expect 1 '[:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov" and action=none and identity-regexp="^cm1\$" and supported-bands=2ghz-ax]] = 1 and [:len [/interface/wifi/configuration/find where name="cfm-m2-cm1"]] = 0' "cm1: Band 2 aus - Regel ohne Provisionierung, keine eigene Konfiguration"
expect 1 '[:pick [/interface/wifi/provisioning/find where comment~"^cfm:wprov"] 0] = [:pick [/interface/wifi/provisioning/find where comment~"^cfm:wprov" and action=none] 0]' "cm1: Regel Band aus als erste, vor den allgemeinen Regeln"
n0=$(r 1 ':put [:len [/log/find where message~"^cfm-APL062 .*/interface/wifi/(channel|configuration|provisioning)"]]' | tail -1 | tr -dc 0-9)
applied cm1 && ok "cm1 erneut angewendet (Pool je AP)" || bad "cm1: $(stat cm1 res)"
n1=$(r 1 ':put [:len [/log/find where message~"^cfm-APL062 .*/interface/wifi/(channel|configuration|provisioning)"]]' | tail -1 | tr -dc 0-9)
[ -n "$n0" ] && [ "$n0" = "$n1" ] && ok "cm1: Pool je AP, txPower und Band aus bleiben beim zweiten Apply unverändert" || { bad "cm1: zweiter Apply ändert WLAN-Objekte ($n0 -> $n1)"; r 1 '/log/print where message~"^cfm-APL062 .*/interface/wifi"' | tail -4; }
mgr ':global e2eW7; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW7 . ":set (\$cfmWifi->\"radios\") {\"cm1\"={\"5\"=\"5500/40\"}}\n:set (\$cfmWifi->\"be\") {\"cm1\"=\"5\"}\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" ohne txPower" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 hat v$rv (txPower entfernt) angewendet" || bad "cm1 Apply v$rv"
expect 1 '[:len [:tostr [/interface/wifi/configuration/get [find name="cfm-m5-cm1"] tx-power]]] = 0 and [:len [/log/find where message~"^cfm-WIF015 .*cfm-m5-cm1"]] >= 1 and [:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov" and action=none]] = 0' "cm1: txPower und Band aus wieder heraus"
expect 1 '[:tostr [/interface/wifi/channel/get [find name="cfm-5g-cm1"] frequency]] = "5500" and [/interface/wifi/channel/get [find name="cfm-5g-cm1"] width] = "20/40mhz"' "cm1: Pin mit Breite 5500/40 -> Kanal 5500, width 20/40mhz (DW3.8)"
expect 1 '[/interface/wifi/channel/get [find name="cfm-5g-cm1"] skip-dfs-channels] = "10min-cac"' "cm1: Pin ohne dfs je AP erbt dfs des Bands (1min-cac -> skip-dfs-channels 10min-cac)"
# Wi-Fi 7 je AP (DW3.11): be am eigenen Kanal und in der Regel des AP, die generischen bleiben ax
expect 1 '[/interface/wifi/channel/get [find name="cfm-5g-cm1"] band] = "5ghz-be" and [/interface/wifi/channel/get [find name="cfm-5g"] band] = "5ghz-ax" and [:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov" and identity-regexp="^cm1\$" and supported-bands=5ghz-be and master-configuration="cfm-m5-cm1"]] = 1 and [:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov" and !identity-regexp and supported-bands=5ghz-ax]] = 1' "cm1: be je AP -> Kanal 5ghz-be und Regel supported-bands=5ghz-be, generische Regel 5ghz-ax (DW3.11)"
# MLO-Schutz (TODO 48): mit capsmanRadios und MLO eigene Regeln des CAPsMAN ohne MLO, die übrigen mit (Probelauf-Render)
out=$(r 1 ':global cfmHost; :global cfmWifi; :global cfmDry; :global cfmWifiRender; :local h $cfmHost; :local w $cfmWifi; :local d $cfmDry; :set ($cfmHost->"capsmanRadios") "yes"; :set ($cfmWifi->"ssids"->($cfmWifi->"master")->"mlo") "enabled"; :set cfmDry true; :local pl [$cfmWifiRender]; :set cfmDry $d; :set cfmHost $h; :set cfmWifi $w; :local me [/system/identity/get name]; :local a 0; :local b 0; :local c 0; :foreach p in=$pl do={ :if (($p->"identity-regexp") = ("^" . $me . "\$")) do={ :if (($p->"multi-link-mode") = "disabled") do={ :set a ($a + 1) } else={ :set c ($c + 1) } } else={ :if (($p->"multi-link-mode") = "master") do={ :set b ($b + 1) } } }; :put ("NOMLO " . $a . " MLO " . $b . " FALSCH " . $c)' | tr -d '\r' | grep "^NOMLO")
echo "$out" | grep -Eq "^NOMLO [1-9][0-9]* MLO [1-9][0-9]* FALSCH 0$" && ok "MLO-Schutz: mit capsmanRadios eigene Regeln des CAPsMAN ohne MLO, übrige master ($out)" || bad "MLO-Schutz: $out"
out=$(mgr ':global cfmCheck; :global e2eW7; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW7 . ":set (\$cfmWifi->\"radios\") {\"cm1\"={\"2\"=\"off\";\"5\"=\"off\"};\"sw1\"={\"5\"=\"2412\";\"2\"=\"kanal1\"}}\n:set (\$cfmWifi->\"txPower\") {\"cm1\"={\"5\"=40;\"2\"=10}}\n:set (\$cfmWifi->\"others\") {\"zb\"={\"type\"=\"zigbee\";\"ch\"=18}}\n:set (\$cfmWifi->\"radios\"->\"cm2\") {\"2\"=\"2412,2437\";\"5\"=\"5660/80\"}\n:set (\$cfmWifi->\"radios\"->\"ph1\") {\"5\"=\"5660/40\";\"2\"=\"2437/80\"}\n:set (\$cfmWifi->\"channels\"->\"5\"->\"freq\") \"5180,5500,5660\"\n:set (\$cfmWifi->\"be\") {\"cm1\"=\"5\";\"sw1\"=\"5,7\";\"cm2\"={\"5\"=\"yes\"}}\n"); :local ck [$cfmCheck]')
echo "$out" | grep -q "${FEHLER}cfm-CHW052 .*sw1.*7" && echo "$out" | grep -q "${FEHLER}cfm-CHW051.*cm2" && echo "$out" | grep -q "${WARNUNG}cfm-CHW053 .*cm1 5" && echo "$out" | grep -q "${WARNUNG}cfm-CHW050.*sw1" && ok "\$cfmCheck: be je AP - Band fehlt, kein Text, Band off, AP ohne Rolle (DW3.11)" || { bad "Prüfung be"; echo "$out" | grep -i " be "; }
echo "$out" | grep -q "${FEHLER}cfm-CHW031.*sw1.*5.*2412" && echo "$out" | grep -q "${FEHLER}cfm-CHW029.*sw1.*2.*kanal1" && ok "\$cfmCheck: radios mit falscher Frequenz und falschem Wert" || { bad "Prüfung radios"; echo "$out" | grep -i radios; }
echo "$out" | grep -q "${FEHLER}cfm-CHW058.*cm1.*5.*40" && echo "$out" | grep -q "${WARNUNG}cfm-CHW059 .*cm1 2" && echo "$out" | grep -q "${WARNUNG}cfm-CHW040.*cm1" && ok "\$cfmCheck: txPower außerhalb 1-30, txPower an Band aus, alle Bänder aus" || { bad "Prüfung txPower/off"; echo "$out" | grep -i "txPower\|off"; }
# Manager ohne Gerät mit Rolle capsman ist der CAPsMAN ($cfmCapsmen) - radios/txPower für ihn ohne Rollen-Warnung, für sw1
# mit (TODO 95; Standort im Übergang: Manager router,manager mit capsmanRadios)
! echo "$out" | grep -q "$(txr 'CHW027|CHW044|CHW050|CHW055' apn=cm1)" && echo "$out" | grep -q "${WARNUNG}cfm-CHW027 .*sw1" && ok "\$cfmCheck: radios/txPower am Manager als CAPsMAN ohne Rollen-Warnung, an sw1 mit" || { bad "Rollen-Warnung radios/txPower"; echo "$out" | grep -i "ohne Rolle"; }
echo "$out" | grep -q "${WARNUNG}cfm-CHW068.*cm2.*2437.*zb" && ! echo "$out" | grep -q "cfm-CHW068.*cm2.*2412" && ok "\$cfmCheck: Pool je AP überdeckt Zigbee-Kanal (nur die betroffene Frequenz)" || { bad "Pool/Zigbee"; echo "$out" | grep -i "zb"; }
echo "$out" | grep -q "^${HINWEIS}cfm-CHW087 .*(.*5500,5660; .*cm2 5660, ph1 5660)" && ! echo "$out" | grep -q "$(tx CHK065 err= warn= | awk '{print $NF}').*DFS" && ok "\$cfmCheck: DFS im Pool und in radios (mit Breite) als Hinweis (DW3.6)" || { bad "Hinweis DFS fehlt"; echo "$out" | grep -i "dfs\|Prüfung:"; }
echo "$out" | grep -q "${FEHLER}cfm-CHW034 .*cm2 5=5660/80: 5660 MHz.*80 MHz.*5650-5730 MHz" && ! echo "$out" | grep -q "radios ph1 5=5660/40:" && echo "$out" | grep -q "${FEHLER}cfm-CHW030.*ph1.*2437/80" && ok "\$cfmCheck: Pin über 5725 MHz abgelehnt, 5660/40 zulässig, 2,4 GHz höchstens 40 MHz (DW3.8)" || { bad "Prüfung Breite je AP"; echo "$out" | grep -i "radios\|5725"; }
echo "$out" | grep -q "${WARNUNG}cfm-CHW084.*5660.*80" && ok "\$cfmCheck: Pool mit Block über 5725 MHz als Warnung (DW3.8)" || { bad "Warnung Pool 5725 fehlt"; echo "$out" | grep -i "channels\|5725"; }
# DFS je AP (TODO 92, DW3.10): dfs nur bei 5 GHz, dfs je AP ohne Band, Pin auf Wetterradar
# bei 1min-cac abgelehnt, 10min-cac an einem AP mit Fallback (Rolle ap, Gerät nur im Inventar) als Warnung
out=$(mgr ':global cfmCheck; :global e2eW7; :global e2eI [/file/get [/file/find name="cfm/meta/inventory.rsc"] contents]; /file/set [/file/find name="cfm/meta/inventory.rsc"] contents=($e2eI . ":set (\$cfmInv->\"ap9\") {\"serial\"=\"SERIAL-AP9\";\"role\"=\"ap\";\"ring\"=2;\"ip\"=\"192.168.10.98\"}\n"); /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW7 . ":set (\$cfmWifi->\"channels\"->\"2\"->\"dfs\") \"no-cac\"\n:set (\$cfmWifi->\"radios\") {\"cm2\"={\"5\"=\"5620\"};\"ph1\"={\"5\"=\"5620,5500\"};\"ap9\"={\"5\"=\"5620/20\"}}\n:set (\$cfmWifi->\"dfs\") {\"cm1\"={\"5\"=\"no-cac\"};\"sw1\"=\"5min\";\"ap9\"=\"10min-cac\"}\n"); :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; :foreach e in=($ck->"warn") do={ :put ("WARN " . $e) }; /file/set [/file/find name="cfm/meta/inventory.rsc"] contents=$e2eI')
echo "$out" | grep -q "ERR cfm-CHW041.*2" && ok "\$cfmCheck: dfs nur bei 5 GHz" || { bad "Prüfung dfs nur 5 GHz"; echo "$out" | grep -i "dfs"; }
echo "$out" | grep -q "ERR cfm-CHW045 .*cm1" && echo "$out" | grep -q "ERR cfm-CHW046 .*sw1=5min" && ok "\$cfmCheck: dfs je AP ohne Band, unbekannter Wert" || { bad "Prüfung dfs je AP"; echo "$out" | grep -i "dfs"; }
echo "$out" | grep -q "ERR cfm-CHW038 .*cm2 5=5620: 5620 MHz.*80 MHz.*5570-5650 MHz.*10 min CAC.*dfs=1min-cac" && echo "$out" | grep -q "WARN cfm-CHW039 .*ph1 5=5620,5500: 5620 MHz" && ! echo "$out" | grep -q "radios ap9 5=" && ok "\$cfmCheck: Pin auf Wetterradar bei 1min-cac Fehler, in einer Liste Warnung, mit dfs je AP erlaubt" || { bad "Prüfung Pin/Wetterradar"; echo "$out" | grep -i "radios"; }
echo "$out" | grep -q "WARN cfm-CHW048.*ap9" && ok "\$cfmCheck: Wetterradar an einem AP mit Fallback als Warnung" || { bad "Warnung 10min-cac/Fallback"; echo "$out" | grep -i "fallback\|dfs"; }
expect 1 '[:typeof [:find [/file/get [/file/find name="cfm/meta/inventory.rsc"] contents] "SERIAL-AP9"]] = "nil"' "Inventar nach der DFS-Prüfung wiederhergestellt"
mgr ':global e2eW7; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eW7' >/dev/null
# PPSK: zweite Passphrase auf der IoT-SSID landet in VLAN 40
mgr ':global e2eW [/file/get [/file/find name="cfm/work/wifi.rsc"] contents]; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW . ":set (\$cfmWifi->\"ppsk\") {\"iot\"={\"gast\"={\"vlan\"=40;\"isolation\"=\"yes\"}}}\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" PPSK" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 hat v$rv (PPSK) angewendet" || { bad "cm1 Apply v$rv"; r 1 '/log/print where message~"^cfm-"' | tail -6; }
expect 1 '[:len [/interface/wifi/security/multi-passphrase/find where comment="cfm:mpp:iot.gast" and vlan-id=40]] = 1 and [/interface/wifi/security/get [find name="cfm-iot"] multi-passphrase-group] = "cfm-iot"' "cm1: Multi-Passphrase für VLAN 40 an der IoT-SSID"
# Neuer PPSK-Eintrag fordert den Secret-Push an (Hardware 2026-11-28: Secret vor dem Release kam sonst nie an)
expect 1 '[:len [/log/find where message~"^cfm-WIF012 .*iot.gast"]] >= 1' "cm1: neuer PPSK-Eintrag fordert den Secret-Push an"
mgr '$cfmSecret key=ppsk.iot.gast value="PPSK-Gast-2026"; :global cfmSecretPush; $cfmSecretPush host=cm1' >/dev/null
expect 1 '[/interface/wifi/security/multi-passphrase/get [find comment="cfm:mpp:iot.gast"] passphrase] = "PPSK-Gast-2026"' "PPSK-Passphrase per Secret-Push gesetzt"
# Normale Passphrase der SSID als Gruppeneintrag ohne VLAN (DW2.2.1): RouterOS ignoriert sonst die des Profils
expect 1 '[:len [/interface/wifi/security/multi-passphrase/find where comment="cfm:mpp:iot" and group="cfm-iot"]] = 1 and [:len [:tostr [/interface/wifi/security/multi-passphrase/get [find comment="cfm:mpp:iot"] vlan-id]]] = 0' "cm1: PPSK-Gruppe enthält die normale Passphrase (Eintrag ohne vlan-id)"
mgr '$cfmSecret key=psk.iot value="lab-iot-psk-1"; :global cfmSecretPush; $cfmSecretPush host=cm1' >/dev/null
expect 1 '[/interface/wifi/security/multi-passphrase/get [find comment="cfm:mpp:iot"] passphrase] = "lab-iot-psk-1" and [/interface/wifi/security/get [find name="cfm-iot"] passphrase] = "lab-iot-psk-1"' "Secret-Push setzt die normale Passphrase in Profil und Gruppeneintrag"
# Rolle gleicht einen abweichenden Eintrag an das Profil an; ein zweiter Lauf ändert nichts mehr.
# Erst den Folge-Apply des Secret-Push abwarten: sein verspäteter Report ließ applied sonst vor dem erzwungenen Lauf
# zurückkehren, der Eintrag stand noch auf dem falschen Wert (Labor 2026-12-07, 1 von 16 Läufen)
for _ in $(seq 1 40); do r 1 ':put ([:len [/system/script/job/find where script="cfm-agent"]] + [:len [/system/scheduler/find where name~"^cfm-(apfollow|mgr-follow)"]])' | tail -1 | grep -qx 0 && break; sleep 3; done
r 1 '/interface/wifi/security/multi-passphrase/set [find comment="cfm:mpp:iot"] passphrase="falsch-12345"' >/dev/null
applied cm1 && ok "cm1 erneut angewendet (Eintrag abweichend)" || bad "cm1: $(stat cm1 res)"
expect 1 '[/interface/wifi/security/multi-passphrase/get [find comment="cfm:mpp:iot"] passphrase] = "lab-iot-psk-1" and [:len [/log/find where message~"^cfm-WIF013 .*iot"]] >= 1' "cm1: Rolle gleicht den Gruppeneintrag an das Profil an"
# Diagnose für den seltenen Fehlschlag "keine Antwort vom Probelauf" (7.25.2, 2 von ~7 Läufen, APL015 aus agent.rsc):
# cfm-Log mit Zeit, Jobs, Agent-Konfiguration und je Manager ein Abruf des Plan-Manifests von Hand.
# E2E_DIAG_MARK: Datei, die der Fehlschlag anlegt (Wiederholungsschleife hält dann die VMs an)
ppskdiag() {
  echo "--- Diagnose ppskOnly $(date +%T)"
  r 1 '/log/print where topics~"script" and message~"^cfm-(APL|AUT0[01]|SHW|MGR)"' | tail -40
  r 1 '/system/script/job/print; :foreach x in=[/system/scheduler/find where name~"^cfm-"] do={ :put ("sched " . [/system/scheduler/get $x name] . " " . [/system/scheduler/get $x interval] . " next=" . [/system/scheduler/get $x next-run]) }; :global cfmConf; :put ("conf " . [:tostr $cfmConf])'
  r 1 ':global cfmConf; :foreach f in=[/file/find where name~"/plan/m/.*\\.mf\$"] do={ :local n [/file/get $f name]; :local rel [:pick $n ([:find $n "/plan/"] + 1) [:len $n]]; :foreach m in=($cfmConf->"mgrs") do={ :onerror e in={ /tool/fetch url=("sftp://" . $m . "/" . ($cfmConf->"path") . "/" . $rel) user=($cfmConf->"user") dst-path="e2e-diag.mf" as-value; :put ("fetch " . $m . " " . $rel . " ok") } do={ :put ("fetch " . $m . " " . $rel . " ERR " . $e) } } }; /file/remove [find name="e2e-diag.mf"]'
  [ -n "$E2E_DIAG_MARK" ] && date +%T > "$E2E_DIAG_MARK"
  echo "--- Ende Diagnose"
}
# ppskOnly: kein Eintrag für die normale Passphrase (Probelauf zeigt das Entfernen); Prüfungen
mgr ':global e2eWp [/file/get [/file/find name="cfm/work/wifi.rsc"] contents]; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eWp . ":set (\$cfmWifi->\"ssids\"->\"iot\"->\"ppskOnly\") \"yes\"\n")' >/dev/null
# Agent auf cm1 erst frei werden lassen (Folge-Apply/Secret-Push nach dem Apply): sonst "keine Antwort vom Probelauf"
for _ in $(seq 1 40); do r 1 ':put ([:len [/system/script/job/find where script="cfm-agent"]] + [:len [/system/scheduler/find where name~"^cfm-(apfollow|mgr-follow)"]])' | tail -1 | grep -qx 0 && break; sleep 3; done
out=$(mgr '$cfmPlan host=cm1')
echo "$out" | grep -q "$(txr APL064 m="/interface/wifi/security/multi-passphrase" k="mpp:iot.*")" && ! echo "$out" | grep -q "mpp:iot.gast$" && ok "ppskOnly: Probelauf entfernt nur den Eintrag der normalen Passphrase" || { bad "ppskOnly im Probelauf"; echo "$out" | grep -i "mpp\|Plan\|Probelauf\|Fehler\|failure" | tail -5; echo "$out" | tail -3; mgr ':foreach f in=[/file/find where name~"/plan/m/"] do={ :put ("MF " . [/file/get $f name]) }' | head -5; ppskdiag; }
out=$(mgr ':global cfmCheck; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=([/file/get [/file/find name="cfm/work/wifi.rsc"] contents] . ":set (\$cfmWifi->\"ssids\"->\"main\"->\"ppskOnly\") \"yes\"\n:set (\$cfmWifi->\"ssids\"->\"guest\"->\"ppskOnly\") \"ja\"\n"); :foreach e in=([$cfmCheck]->"err") do={ :put ("ERR " . $e) }')
echo "$out" | grep -q "ERR cfm-CHW010.*main" && echo "$out" | grep -q "ERR cfm-CHW011.*main" && echo "$out" | grep -q "ERR cfm-CHW009.*guest" && ok "\$cfmCheck: ppskOnly an Master, ohne ppsk, falscher Wert" || { bad "Prüfung ppskOnly"; echo "$out" | grep ERR | tail -4; }
mgr ':global e2eWp; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eWp' >/dev/null
# 6 GHz: Security je Band (nur WPA3, PMF required) für Master und Slave-SSID, MLO aus (TODO 32)
mgr '/file/set [/file/find name="cfm/work/wifi.rsc"] contents=([/file/get [/file/find name="cfm/work/wifi.rsc"] contents] . ":set (\$cfmWifi->\"channels\"->\"6\") {\"band\"=\"6ghz-ax\";\"freq\"=\"5955,5975\";\"width\"=\"20/40/80mhz\";\"sec\"=\"wpa3-psk\";\"pmf\"=\"required\"}\n:set (\$cfmWifi->\"ssids\"->\"guest\"->\"bands\") \"2,5,6\"\n")' >/dev/null
# Neues Band-Profil ohne Passphrase: Der Apply schaltet den CAPsMAN aus und meldet SV 0, $cfmFollow (Scheduler
# cfm-mgr-follow nach dem Push) pusht die Secrets sofort (Befund 2026-10-28). Den Tick dafür sperren (cfmSpTry)
mgr ':global cfmSpTry; :if ([:typeof $cfmSpTry] != "array") do={ :set cfmSpTry ({}) }; :set ($cfmSpTry->"cm1") [$cfmNow]' >/dev/null
rv=$(mgr '$cfmRelease msg=" 6 GHz" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 hat v$rv (6 GHz) angewendet" || { bad "cm1 Apply v$rv"; r 1 '/log/print where message~"^cfm-"' | tail -6; }
expect 1 '[:tostr [/interface/wifi/security/get [find name="cfm-main-6g"] authentication-types]] = "wpa3-psk" and [/interface/wifi/security/get [find name="cfm-main-6g"] management-protection] = "required" and [:tostr [/interface/wifi/security/get [find name="cfm-main"] authentication-types]] ~ "wpa2-psk"' "cm1: eigenes Security-Profil für 6 GHz (WPA3, PMF required), 2,4/5 GHz unverändert"
expect 1 '[/interface/wifi/configuration/get [find name="cfm-m6"] security] = "cfm-main-6g" and [/interface/wifi/configuration/get [find name="cfm-guest-6g"] security] = "cfm-guest-6g" and [:tostr [/interface/wifi/provisioning/get [find where supported-bands=6ghz-ax] slave-configurations]] ~ "cfm-guest-6g"' "cm1: Master- und Slave-Konfiguration auf 6 GHz mit dem Band-Profil"
expect 1 '[:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov" and multi-link-mode=disabled]] = [:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov"]]' "cm1: MLO in allen Provisioning-Regeln aus"
for _ in $(seq 1 30); do r 1 ':put [:len [/interface/wifi/security/get [find name="cfm-main-6g"] passphrase]]' | tail -1 | grep -qx 0 || break; sleep 4; done
expect 1 '[/interface/wifi/security/get [find name="cfm-main-6g"] passphrase] = [/interface/wifi/security/get [find name="cfm-main"] passphrase] and [:len [/interface/wifi/security/get [find name="cfm-main"] passphrase]] > 0' "cm1: Secret-Push setzt die Passphrase auch im 6-GHz-Profil"
expect 1 '[:len [/log/find where message~"^cfm-AUT001 cm1 .*v0"]] > 0 and [:tostr [/interface/wifi/capsman/get enabled]] ~ "yes|true"' "cm1: Secret-Push gleich nach dem Apply (\$cfmFollow), CAPsMAN wieder an"
for _ in $(seq 1 20); do r 1 ':put [:len [/system/scheduler/find where name="cfm-mgr-follow"]]' | tail -1 | grep -qx 0 && break; sleep 3; done
expect 1 '[:len [/system/scheduler/find where name="cfm-mgr-follow"]] = 0 and [:len [/file/find where name="cfm/meta/follow.dat"]] = 0' "cm1: cfm-mgr-follow räumt sich nach der Meldung weg"
# MLO nur an der Master-SSID (DW2.3.1) und WLAN-Debug-Log (DU3.5) per Release; danach beides zurück
mgr ':global e2eWm [/file/get [/file/find name="cfm/work/wifi.rsc"] contents]; :global e2eGm [/file/get [/file/find name="cfm/work/global.rsc"] contents]; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eWm . ":set (\$cfmWifi->\"ssids\"->\"main\"->\"mlo\") \"enabled\"\n"); /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eGm . ":set (\$cfmG->\"wifiDebug\") {\"cm1\"=2000}\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" MLO Master, wifiDebug" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 hat v$rv (MLO an der Master-SSID, wifiDebug) angewendet" || { bad "cm1 Apply v$rv"; r 1 '/log/print where message~"^cfm-"' | tail -6; }
expect 1 '[:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov" and multi-link-mode=master]] = [:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov"]] and [:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov"]] > 0' "cm1: mlo an main -> multi-link-mode=master in allen Regeln (DW2.3.1)"
expect 1 '[/system/logging/action/get [find name="cfmwdebug"] memory-lines] = 2000 and [/system/logging/action/get [find name="cfmwdebug"] target] = "memory" and [:len [/system/logging/find where action="cfmwdebug" and topics~"wireless" and topics~"debug"]] = 1' "cm1: wifiDebug legt Puffer cfmwdebug (2000 Zeilen) und Regel wireless,debug an (DU3.5)"
mgr ':global e2eWm; :global e2eGm; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eWm; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eGm' >/dev/null
rv=$(mgr '$cfmRelease msg=" MLO aus, wifiDebug aus" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 hat v$rv (MLO und wifiDebug wieder aus) angewendet" || { bad "cm1 Apply v$rv"; r 1 '/log/print where message~"^cfm-"' | tail -6; }
# Regel per Topic suchen: ohne die Aktion löst find action="cfmwdebug" auf die Standardaktion memory auf (RouterOS 7.25)
expect 1 '[:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov" and multi-link-mode=disabled]] = [:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov"]] and [:len [/system/logging/action/find where name="cfmwdebug"]] = 0 and [:len [/system/logging/find where !default and topics~"wireless"]] = 0 and [:len [/system/logging/find where invalid]] = 0' "cm1: MLO wieder aus, Puffer cfmwdebug und Regel entfernt"
# Trennschwelle je Band (TODO 61, DW2.5): Liste cfm-wifi-5g, datapath je Band mit interface-list, zwei
# access-list-Regeln (abweisen unter join, annehmen bis drop mit hold) in dieser Reihenfolge; ohne drop
# ist alles wieder weg. Das CHR hat keine Radios - geprüft werden die Objekte, nicht das Trennen
mgr ':global e2eW2 [/file/get [/file/find name="cfm/work/wifi.rsc"] contents]; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW2 . ":set (\$cfmWifi->\"steer\") {\"5\"={\"threshold\"=-75;\"drop\"=-78;\"join\"=-72;\"hold\"=\"30s\"}}\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" Trennschwelle" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 hat v$rv (Trennschwelle 5 GHz) angewendet" || { bad "cm1 Apply v$rv"; r 1 '/log/print where message~"^cfm-"' | tail -6; }
expect 1 '[:len [/interface/list/find where name="cfm-wifi-5g"]] = 1 and [/interface/wifi/datapath/get [find name="cfm-main-5g"] interface-list] = "cfm-wifi-5g" and [/interface/wifi/datapath/get [find name="cfm-main-5g"] vlan-id] = 20 and [/interface/wifi/datapath/get [find name="cfm-guest-5g"] interface-list] = "cfm-wifi-5g" and [:len [/interface/wifi/datapath/find where name="cfm-main-2g"]] = 0' "cm1: Liste cfm-wifi-5g, datapath je Band mit interface-list (DW2.5)"
expect 1 '[/interface/wifi/configuration/get [find name="cfm-m5"] datapath] = "cfm-main-5g" and [/interface/wifi/configuration/get [find name="cfm-guest-5g"] datapath] = "cfm-guest-5g" and [/interface/wifi/configuration/get [find name="cfm-m2"] datapath] = "cfm-main"' "cm1: 5-GHz-Konfigurationen auf dem datapath des Bands, 2,4 GHz unverändert"
out=$(r 1 ':local a [:pick [/interface/wifi/access-list/find where comment~"^cfm:wcut:00"] 0]; :local b [:pick [/interface/wifi/access-list/find where comment="cfm:wcut:01"] 0]; :local l [/interface/wifi/access-list/find]; :put ("A=" . [/interface/wifi/access-list/get $a action] . "/" . [/interface/wifi/access-list/get $a signal-range] . "/" . [/interface/wifi/access-list/get $a interface] . " B=" . [/interface/wifi/access-list/get $b action] . "/" . [/interface/wifi/access-list/get $b signal-range] . "/" . [:totime [/interface/wifi/access-list/get $b allow-signal-out-of-range]] . " O=" . ([:find $l $a] < [:find $l $b]))')
echo "$out" | grep -q "A=reject/-120..-73/cfm-wifi-5g B=accept/-78..0/00:00:30 O=true" && ok "cm1: access-list abweisen unter join (-72), dann annehmen bis drop (-78, 30 s)" || { bad "access-list der Trennschwelle"; echo "$out" | tail -2; }
out=$(mgr '$cfmPlan host=cm1')
echo "$out" | grep -qE "wcut|wdp:|il:wifi|cfm-APL051 " && { bad "Trennschwelle erscheint im Probelauf erneut"; echo "$out" | grep -E "wcut|wdp:|il:wifi|cfm-APL051 "; } || ok "Trennschwelle ohne Scheinänderung im Probelauf"
# Client-VLAN je MAC (TODO 65a, DW2.6): Lease mit "wifi"="yes" -> vorn im Block wcut die Grenzen je MAC mit
# vlan-id der Lease, zuletzt "annehmen mit VLAN", danach die allgemeinen Regeln. Dazu minSignal (Regel je MAC)
mgr ':global e2eLw [/file/get [/file/find name="cfm/work/leases.rsc"] contents]; :global e2eWw [/file/get [/file/find name="cfm/work/wifi.rsc"] contents]; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eWw . ":set (\$cfmWifi->\"minSignal\") -80\n"); /file/set [/file/find name="cfm/work/leases.rsc"] contents=($e2eLw . ":set (\$cfmLeases->\"40\") {\"firma\"={\"mac\"=\"F4:00:00:00:00:41\";\"ip\"=41;\"wifi\"=\"yes\"};\"zufall\"={\"mac\"=\"02:00:00:00:00:42\";\"ip\"=42;\"wifi\"=\"yes\"};\"falsch\"={\"mac\"=\"F4:00:00:00:00:43\";\"ip\"=43;\"wifi\"=\"ja\"}}\n:set (\$cfmLeases->\"30\") {\"firma-alt\"={\"mac\"=\"F4:00:00:00:00:41\";\"ip\"=41;\"wifi\"=\"yes\"}}\n")' >/dev/null
out=$(mgr ':global cfmCheck; :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; :foreach e in=($ck->"warn") do={ :put ("W " . $e) }')
echo "$out" | grep -q "W cfm-CHK085.*leases.rsc: VLAN 40 zufall:" && echo "$out" | grep -q "ERR cfm-CHK087 .*VLAN 40" && echo "$out" | grep -q "ERR cfm-CHK084.*leases.rsc: VLAN 40 firma:.*30" && ok "\$cfmCheck: wifi-Lease mit zufälliger MAC (Hinweis), falscher Wert, MAC in zwei VLANs (Fehler)" || { bad "\$cfmCheck wifi-Lease"; echo "$out" | grep -i "leases"; }
mgr ':global e2eLw; /file/set [/file/find name="cfm/work/leases.rsc"] contents=($e2eLw . ":set (\$cfmLeases->\"40\") {\"firma\"={\"mac\"=\"F4:00:00:00:00:41\";\"ip\"=41;\"wifi\"=\"yes\"}}\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" Client-VLAN je MAC" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 hat v$rv (Client-VLAN je MAC) angewendet" || { bad "cm1 Apply v$rv"; r 1 '/log/print where message~"^cfm-"' | tail -6; }
out=$(r 1 ':foreach i in=[/interface/wifi/access-list/find where comment~"^cfm:wcut"] do={ :local g [/interface/wifi/access-list/get $i]; :put ([:tostr ($g->"mac-address")] . "|" . ($g->"action") . "|" . [:tostr ($g->"signal-range")] . "|" . [:tostr ($g->"vlan-id")] . "|" . [:tostr ($g->"interface")]) }' | tr -d '\r' | paste -sd' ' -)
exp="F4:00:00:00:00:41|reject|-120..-73||cfm-wifi-5g F4:00:00:00:00:41|accept|-78..0|40|cfm-wifi-5g F4:00:00:00:00:41|reject|-120..-81|| F4:00:00:00:00:41|accept||40| |reject|-120..-73||cfm-wifi-5g |accept|-78..0||cfm-wifi-5g"
[ "$(echo $out)" = "$exp" ] && ok "cm1: access-list je MAC vor den allgemeinen Regeln, endet mit annehmen + VLAN 40" || { bad "access-list je MAC"; echo "  ist:  $out"; echo "  soll: $exp"; }
out=$(mgr '$cfmPlan host=cm1')
echo "$out" | grep -qE "wcut|cfm-APL051 " && { bad "access-list je MAC erscheint im Probelauf erneut"; echo "$out" | grep -E "wcut|cfm-APL051 "; } || ok "access-list je MAC ohne Scheinänderung im Probelauf"
mgr ':global e2eLw; :global e2eWw; /file/set [/file/find name="cfm/work/leases.rsc"] contents=$e2eLw; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eWw' >/dev/null
out=$(mgr ':global cfmCheck; :global e2eV3 [/file/get [/file/find name="cfm/work/vlans.rsc"] contents]; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=([/file/get [/file/find name="cfm/work/wifi.rsc"] contents] . ":set (\$cfmWifi->\"steer\"->\"2\") {\"drop\"=-70;\"join\"=-75}\n:set (\$cfmWifi->\"steer\"->\"5\"->\"join\")\n"); /file/set [/file/find name="cfm/work/vlans.rsc"] contents=($e2eV3 . ":set (\$cfmVlans->\"40\"->\"isolate\") \"yes\"\n"); :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; :foreach e in=($ck->"warn") do={ :put ("W " . $e) }')
echo "$out" | grep -q "ERR cfm-CHW074.*2.*-75.*-70" && ok "\$cfmCheck: join unter drop" || { bad "join unter drop nicht erkannt"; echo "$out" | grep -i steer; }
echo "$out" | grep -q "W cfm-CHW075 .*steer 5" && echo "$out" | grep -q "W cfm-CHW076.*5.*guest.*40" && ok "\$cfmCheck: join = drop und isolierte SSID als Hinweis" || { bad "Hinweise der Trennschwelle fehlen"; echo "$out" | grep -i steer; }
mgr ':global e2eW2; :global e2eV3; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eW2; /file/set [/file/find name="cfm/work/vlans.rsc"] contents=$e2eV3' >/dev/null
rv=$(mgr '$cfmRelease msg=" ohne Trennschwelle" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 hat v$rv (ohne Trennschwelle) angewendet" || bad "cm1 Apply v$rv"
expect 1 '[:len [/interface/list/find where name="cfm-wifi-5g"]] = 0 and [:len [/interface/wifi/datapath/find where name~"^cfm-.*-5g\$"]] = 0 and [:len [/interface/wifi/access-list/find where comment~"^cfm:wcut"]] = 0 and [/interface/wifi/configuration/get [find name="cfm-m5"] datapath] = "cfm-main"' "cm1: ohne drop sind Liste, datapaths und Regeln weg"
# stpPrio in Großbuchstaben: RouterOS meldet "0xa000" - kein erneutes Setzen bei jedem Apply (TODO 27)
mgr ':global e2eP [/file/get [/file/find name="cfm/work/hosts/sw1.rsc"] contents]; /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=($e2eP . ":set (\$cfmHost->\"stpPrio\") \"0xA000\"\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" stpPrio" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && ok "sw1 hat v$rv (stpPrio 0xA000) angewendet" || bad "sw1 Apply v$rv"
expect 2 '[/interface/bridge/get [find comment~"^cfm:br( |\$)"] priority] = "0xa000"' "sw1: Bridge-Priorität 0xa000"
out=$(mgr '$cfmPlan host=sw1')
echo "$out" | grep -q "priority" && { bad "stpPrio 0xA000 erscheint im Probelauf als Änderung"; echo "$out" | grep priority; } || ok "stpPrio in Großbuchstaben ohne Scheinänderung"
mgr ':global e2eP; /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=$e2eP' >/dev/null
# Umschaltbarer Port (DP1.4): Ersatz-Port "dock" (EoIP, CHR hat keine freien Ports), normal hybrid:20, alt access:40;
# Skripte schalten ohne Apply, der nächste Apply übernimmt den Zustand, button=reset warnt auf CHR (kein Taster)
r 2 '/interface/eoip/add name=dock remote-address=127.0.0.2 tunnel-id=77 local-address=127.0.0.1' >/dev/null
mgr ':global e2eP [/file/get [/file/find name="cfm/work/hosts/sw1.rsc"] contents]; /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=($e2eP . ":set (\$cfmHost->\"ports\"->\"dock\") \"hybrid:20\"\n:set (\$cfmHost->\"portSwitch\") {\"dock\"={\"port\"=\"dock\";\"alt\"=\"access:40\";\"button\"=\"reset\"}}\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" portSwitch" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && ok "sw1 hat v$rv (portSwitch dock) angewendet" || { bad "sw1 Apply v$rv (portSwitch)"; r 2 '/log/print where message~"^cfm-"' | tail -5; }
expect 2 '[/interface/bridge/port/get [find interface=dock] pvid] = 20 and [:len [/system/script/find where name~"^cfm-port-dock-(normal|alt|toggle)\$"]] = 3 and [:len [/log/find where message~"^cfm-SYS015 reset"]] >= 1' "sw1: Dock-Port normal (PVID 20), drei Skripte, Warnung ohne Reset-Taster (DP1.4)"
expect 2 '[/ip/service/get [find name=api] disabled] and [:len [/user/find where name~"^(hatest|homeassistant)\$"]] = 0' "sw1: portSwitch ohne capsmanApi öffnet keine API (DP1.4.1)"
r 2 '/system script run cfm-port-dock-toggle' >/dev/null
expect 2 '[/interface/bridge/port/get [find interface=dock] pvid] = 40 and [/interface/bridge/port/get [find interface=dock] frame-types] = "admit-only-untagged-and-priority-tagged" and [:tostr [/interface/bridge/vlan/get [find comment="cfm:bv:40"] untagged]] ~ "dock" and !([:tostr [/interface/bridge/vlan/get [find comment="cfm:bv:30"] tagged]] ~ "dock") and [/file/get cfm/port-dock.txt contents] = "alt"' "sw1: toggle schaltet auf access:40 (PVID, VLAN-Tabelle, Zustandsdatei)"
applied sw1 && expect 2 '[/interface/bridge/port/get [find interface=dock] pvid] = 40' "sw1: Apply behält den Zustand alt bei" || bad "sw1 Apply mit Port auf alt"
stat sw1 stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "Apply nach dem Umschalten ohne Änderungen" || bad "portSwitch nicht idempotent: $(stat sw1 stats)"
r 2 '/system script run cfm-port-dock-normal' >/dev/null
expect 2 '[/interface/bridge/port/get [find interface=dock] pvid] = 20 and [:tostr [/interface/bridge/vlan/get [find comment="cfm:bv:30"] tagged]] ~ "dock" and !([:tostr [/interface/bridge/vlan/get [find comment="cfm:bv:40"] untagged]] ~ "dock") and [/file/get cfm/port-dock.txt contents] = "normal"' "sw1: normal stellt hybrid:20 wieder her"
applied sw1 && stat sw1 stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "Apply nach dem Zurückschalten ohne Änderungen" || bad "portSwitch normal nicht idempotent: $(stat sw1 stats)"
# TODO 109 (DP1.5): ether2 an cm1 und sw1 per Release trunk -> hybrid:40 und zurück (beide Seiten gleich, der Weg
# bleibt). Beide Ports sind geschützt: hinter cm1/ether2 liegt das Gateway (sw1 ist seit Schritt 9 Router, VRRP .1),
# sw1/ether2 ist der Weg zum Manager. Erwartet: Probelauf und Apply nur Warnung (SYS019), kein Aus/Ein (SYS018/020);
# ein Apply ohne Änderung warnt nicht. Das Aus/Ein selbst prüft e2e-mlag.sh (Client-Port an sw2).
lc() { r "$1" ':put [:len [/log/find where message~"^cfm-'"$2"' .*ether2"]]' | tail -1 | tr -dc 0-9; }
mgr ':global e2eC109 [/file/get [/file/find name="cfm/work/hosts/cm1.rsc"] contents]; :global e2eS109 [/file/get [/file/find name="cfm/work/hosts/sw1.rsc"] contents]; /file/set [/file/find name="cfm/work/hosts/cm1.rsc"] contents=($e2eC109 . ":set (\$cfmHost->\"ports\"->\"ether2\") \"hybrid:40\"\n"); /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=($e2eS109 . ":set (\$cfmHost->\"ports\"->\"ether2\") \"hybrid:40\"\n")' >/dev/null
for h in cm1 sw1; do
  out=$(mgr "\$cfmPlan host=$h")
  echo "$out" | grep -q "$(txr SYS019 p=ether2 w='.*')" && ! echo "$out" | grep -q "cfm-SYS020" && ok "Probelauf $h: ether2 (Gateway/Manager) nur Warnung (SYS019, TODO 109)" || { bad "Probelauf $h ohne SYS019 (TODO 109)"; echo "$out" | grep -i 'ether2\|SYS0' | head -4; }
done
c18=$(lc 1 SYS018); c19=$(lc 1 SYS019); s18=$(lc 2 SYS018); s19=$(lc 2 SYS019)
rv=$(mgr '$cfmRelease msg=" TODO 109" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && agentwait 2 "$rv" sw1 && ok "cm1 und sw1 haben v$rv (ether2 hybrid:40) angewendet" || bad "Apply v$rv (TODO 109)"
[ "$(lc 1 SYS019)" = "$((c19+1))" ] && [ "$(lc 1 SYS018)" = "$c18" ] && [ "$(lc 2 SYS019)" = "$((s19+1))" ] && [ "$(lc 2 SYS018)" = "$s18" ] && expect 1 '[/interface/bridge/port/get [find interface=ether2] pvid] = 40' "cm1 und sw1: ether2 umgestellt, nur Warnung, nicht geschaltet (SYS019, TODO 109)" || { bad "TODO 109: cm1 SYS018/019 $(lc 1 SYS018)/$(lc 1 SYS019), sw1 $(lc 2 SYS018)/$(lc 2 SYS019)"; r 1 '/log/print where message~"^cfm-SYS0"' | tail -3; }
mgr ':global e2eC109; :global e2eS109; /file/set [/file/find name="cfm/work/hosts/cm1.rsc"] contents=$e2eC109; /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=$e2eS109' >/dev/null
rv=$(mgr '$cfmRelease msg=" TODO 109 zurück" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && agentwait 2 "$rv" sw1 && [ "$(lc 1 SYS019)" = "$((c19+2))" ] && [ "$(lc 2 SYS019)" = "$((s19+2))" ] && ok "zurück auf trunk: wieder nur Warnung (TODO 109)" || bad "zurück auf trunk (TODO 109): cm1 SYS019 $(lc 1 SYS019), sw1 SYS019 $(lc 2 SYS019)"
applied cm1; applied sw1
[ "$(lc 1 SYS019)" = "$((c19+2))" ] && [ "$(lc 2 SYS019)" = "$((s19+2))" ] && [ "$(lc 1 SYS018)" = "$c18" ] && [ "$(lc 2 SYS018)" = "$s18" ] && ok "Apply ohne Profilwechsel: kein Aus/Ein, keine Warnung (TODO 109)" || bad "Apply ohne Änderung schaltet/warnt (TODO 109): cm1 $(lc 1 SYS018)/$(lc 1 SYS019), sw1 $(lc 2 SYS018)/$(lc 2 SYS019)"
out=$(mgr ':global cfmCheck; /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=($e2eP . ":set (\$cfmHost->\"portSwitch\") {\"Dock\"={\"port\"=\"ether9\";\"alt\"=\"nix:1\";\"button\"=\"ja\"}}\n"); :foreach e in=([$cfmCheck]->"err") do={ :put $e }')
echo "$out" | grep -q "$(txr CHK159 pw='.*portSwitch Dock: ')" && echo "$out" | grep -q "$(txr CHK161 pp=ether9)" && echo "$out" | grep -q "$(txr CHK163)" && echo "$out" | grep -q "portSwitch Dock: $(txr CHK068 sp=nix:1)" && ok "Prüfung: portSwitch (Name, Port, Profil, button)" || { bad "Prüfung portSwitch"; echo "$out" | tail -5; }
mgr ':global e2eP; /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=$e2eP' >/dev/null
rv=$(mgr '$cfmRelease msg=" ohne portSwitch" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && ok "sw1 hat v$rv (ohne portSwitch) angewendet" || bad "sw1 Apply v$rv (ohne portSwitch)"
expect 2 '[:len [/system/script/find where name~"^cfm-port-"]] = 0 and [:len [/file/find where name="cfm/port-dock.txt"]] = 0 and [:len [/interface/bridge/port/find where interface=dock]] = 0' "sw1: ohne portSwitch Skripte, Zustandsdatei und Port weg"
r 2 '/interface/eoip/remove [find name=dock]' >/dev/null
out=$(mgr ':global cfmCheck; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=([/file/get [/file/find name="cfm/work/wifi.rsc"] contents] . ":set (\$cfmWifi->\"ppsk\"->\"main\") {\"x\"={\"vlan\"=20}}\n:set (\$cfmWifi->\"ssids\"->\"cap\") {\"ssid\"=\"x\";\"vlan\"=20}\n:set (\$cfmWifi->\"channels\"->\"6\") {\"band\"=\"6ghz-ax\";\"freq\"=\"5955\";\"width\"=\"20mhz\"}\n"); :delay 2s; :foreach e in=([$cfmCheck]->"err") do={ :put $e }')
echo "$out" | grep -q "cfm-CHW021.*main" && ok "Prüfung: PPSK nur mit WPA2-PSK" || { bad "PPSK/WPA3 nicht erkannt"; echo "$out" | tail -3; }
echo "$out" | grep -q "cfm-CHW002" && ok "Prüfung: SSID-Schlüssel cap reserviert (DW1.3)" || { bad "SSID-Schlüssel cap nicht erkannt"; echo "$out" | tail -3; }
echo "$out" | grep -q "$(txr CHW013)" && ok "Prüfung: 6 GHz nur mit WPA3 und PMF required" || { bad "6 GHz mit WPA2 nicht erkannt"; echo "$out" | tail -3; }
mgr ':global e2eW; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eW' >/dev/null
# Schaltbare SSIDs (DW4.1, DW4.2): guest und event mit switch=off stehen trotzdem fest in den Regeln (feste
# Interfaces, create-enabled); geschaltet werden ihre Interfaces, die Regeln bleiben. Das CHR hat keine
# Radios und damit keine Interfaces - geprüft werden Regeln, Skripte, Zustand, Auto-Aus und Apply
cnt=':local n 0; :foreach i in=[/interface/wifi/provisioning/find where comment~"^cfm:wprov"] do={ :if ([:tostr [/interface/wifi/provisioning/get $i slave-configurations]] ~ "cfm-guest") do={ :set n ($n + 1) } }; :put ("G=" . $n)'
sig=':put ("S=" . [/interface/wifi/provisioning/get [find where comment~"^cfm:wprov:00"] comment])'
mgr ':global e2eW; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eW . ":set (\$cfmWifi->\"ssids\"->\"guest\"->\"switch\") \"off\"\n:set (\$cfmWifi->\"ssids\"->\"guest\"->\"autoOff\") \"50h\"\n:set (\$cfmWifi->\"ssids\"->\"event\"->\"switch\") \"off\"\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" SSID schaltbar" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 hat v$rv (Gast schaltbar) angewendet" || { bad "cm1 Apply v$rv"; r 1 '/log/print where message~"^cfm-"' | tail -6; }
r 1 "$cnt" | grep -q "G=0" && bad "Gast-SSID fehlt in den Regeln: $(r 1 "$cnt" | tail -1)" || ok "Gast-SSID steht auch im Grundzustand aus fest in den Regeln ($(r 1 "$cnt" | tail -1))"
expect 1 '[:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov"]] > 0 and [:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov" and action!="create-enabled"]] = 0' "Provisioning mit festen Interfaces (create-enabled, DW4.2)"
expect 1 '[/system/script/get [find name="cfm-ssid-guest-on"] dont-require-permissions] = true and [:len [/system/script/find where name~"^cfm-ssid-(guest|event)-(on|off)\$"]] = 4 and [:len [/system/scheduler/find where name="cfm-ssid-check" and interval=10m]] = 1' "cm1: Schalt-Skripte (dont-require-permissions) und Prüfung alle 10 min"
expect 1 '[:typeof [:find [:tostr [/system/script/get [find name="cfm-ssid-guest-on"] source]] ":local k \"guest\""]] = "num" and [:typeof [:find [:tostr [/system/script/get [find name="cfm-ssid-guest-on"] source]] "configuration=(\"cfm-\" . \$k)"]] = "num" and [:typeof [:find [:tostr [/system/script/get [find name="cfm-ssid-guest-on"] source]] "provisioning/set"]] = "nil"' "Schalt-Skript (Rumpf capsman.ssid, DG4.6) schaltet die Interfaces der Gast-SSID, nicht die Regeln"
expect 1 '[:typeof [:find [:tostr [/system/script/get [find name="cfm-ssid-check"] source]] "\"k\"=\"guest\""]] = "num" and [:typeof [:find [:tostr [/system/script/get [find name="cfm-ssid-check"] source]] "\$ssidcheck ssids="]] = "num"' "cfm-ssid-check (Rumpf capsman.ssidcheck) setzt den Zustand auch an den Interfaces durch"
# Veraltete CAP-Interfaces (Hardware 2026-10-26): Das CHR hat keine CAP-Radios, cfm-reprov steht mit leerer Liste da
expect 1 '[:typeof [:find [:tostr [/system/script/get [find name="cfm-reprov"] source]] ":local aps ({})"]] = "num"' "cm1: cfm-reprov ohne veraltete CAPs"
r 1 '/system/script/run cfm-reprov' >/dev/null
expect 1 '[:len [/log/find where message~"^cfm-XRP001 "]] > 0' "cfm-reprov läuft und meldet: nichts zu tun"
# DW4.3.1: cfm-reprov-all (alle CAPs, ohne capsmanRadios keine eigenen Radios)
expect 1 '[:typeof [:find [:tostr [/system/script/get [find name="cfm-reprov-all"] source]] "all=\"yes\" own=\"no\""]] = "num"' "cm1: cfm-reprov-all angelegt (own=no ohne capsmanRadios)"
r 1 '/system/script/run cfm-reprov-all' >/dev/null
expect 1 '[:len [/log/find where message~"^cfm-XRP005:0 "]] > 0' "cfm-reprov-all läuft (CHR: 0 CAPs)"
r 1 ':global cfmSsidguest; :put ("S=" . $cfmSsidguest)' | grep -q "S=off" && ok "Zustand für die Konsole: cfmSsidguest=off" || bad "cfmSsidguest: $(r 1 ':global cfmSsidguest; :put $cfmSsidguest' | tail -1)"
s0=$(r 1 "$sig" | tail -1)
r 1 '/system/script/run cfm-ssid-guest-on' >/dev/null
expect 1 '[:pick [/file/get cfm/ssid-guest.txt contents] 0 3] = "on " and [:tonum [:pick [/file/get cfm/ssid-guest.txt contents] 3 99]] > ([:tonsec [:timestamp]] / 1000000000 + 170000)' "Zustand on mit Ablauf in 50 h"
[ -n "$s0" ] && [ "$(r 1 "$sig" | tail -1)" = "$s0" ] && ok "Schalten lässt die Regeln unverändert (wprov wie vorher)" || bad "Regeln nach dem Schalten verändert: $(r 1 "$sig" | tail -1)"
t0=$(stat cm1 t); mgr '$cfmPush host=cm1 force=yes' >/dev/null
for _ in $(seq 1 60); do [ "$(stat cm1 t)" != "$t0" ] && break; sleep 4; done
r 1 ':global cfmSsidguest; :put ("S=" . $cfmSsidguest)' | grep -q "S=on" && expect 1 '[:pick [/file/get cfm/ssid-guest.txt contents] 0 3] = "on "' "Apply behält den Zustand on" || bad "Apply hat den Zustand on verloren"
expect 1 '[:find [:tostr [/interface/wifi/provisioning/get [find where comment~"^cfm:wprov" and supported-bands=2ghz-ax] slave-configurations]] "cfm-iot"] < [:find [:tostr [/interface/wifi/provisioning/get [find where comment~"^cfm:wprov" and supported-bands=2ghz-ax] slave-configurations]] "cfm-guest"]' "Regeln: schaltbare Gast-SSID hinter der festen IoT-SSID"
r 1 '/system/script/run cfm-ssid-guest-off' >/dev/null
expect 1 '[/file/get cfm/ssid-guest.txt contents] = "off"' "cfm-ssid-guest-off: Zustand off"
r 1 '/system/script/run cfm-ssid-guest-on; /file/set cfm/ssid-guest.txt contents="on 1000"; /system/script/run cfm-ssid-check' >/dev/null
expect 1 '[/file/get cfm/ssid-guest.txt contents] = "off"' "Auto-Aus nach Ablauf (cfm-ssid-check startet cfm-ssid-guest-off)"
r 1 ':global cfmSsidguest; :put ("S=" . $cfmSsidguest)' | grep -q "S=off" && ok "Auto-Aus: cfmSsidguest=off" || bad "Auto-Aus: cfmSsidguest $(r 1 ':global cfmSsidguest; :put $cfmSsidguest' | tail -1)"
# Schalten gilt beim nächsten Apply nicht als Änderung (Befund 2026-10-19 mit dem Verfahren vor DW4.2)
out=$(mgr '$cfmPlan host=cm1')
echo "$out" | grep -q "$(txr APL051 m="/interface/wifi/provisioning.*")" && { bad "Nach dem Schalten baut der Plan wprov neu"; echo "$out" | grep -E "Regelblock|Plan cm1"; } || ok "Nach dem Schalten kein Neuaufbau von wprov"
mgr ':global e2eW; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eW' >/dev/null

# Mitschnitt einzelner Geräte (DU2.3): nur auf Router/Manager, Datei auf dem Gerät, der Manager holt sie ab
out=$(mgr '$cfmSniff host=cm2 mac=02:00:00:00:00:01')
echo "$out" | grep -q "$(txr SNF004)" && ok "\$cfmSniff: nicht auf einem Gerät ohne Rolle router/manager" || { bad "\$cfmSniff ohne Router-Rolle"; echo "$out" | tail -2; }
smac=$(r 2 ':put [/interface/bridge/get [find name="bridge"] mac-address]' | tail -1 | tr -d '\r ')
out=$(mgr '$cfmSniff host=sw1 mac='"$smac"' duration=20s max=2')
echo "$out" | grep -q "$(txr "SNF006|SNF024|SNF034" host="sw1.*")" && ok "\$cfmSniff startet auf sw1 ($smac, 20 s)" || { bad "\$cfmSniff Start"; echo "$out" | tail -3; }
expect 2 '[/tool/sniffer/get running] and [:len [/system/scheduler/find where name="cfm-sniff-stop"]] = 1 and [/tool/sniffer/get file-name] = "cfm/out/sniff.pcap"' "sw1: Sniffer läuft mit MAC-Filter, Datei unter cfm/out, Stopp per Scheduler"
r 1 '/ping 192.168.10.21 count=10 interval=200ms' >/dev/null
sleep 85
mgr '$cfmSniffTick' >/dev/null
expect 1 '[:len [/file/find where name~"^cfm/sniff/sw1-.*\\.pcap\$" and size>24]] = 1 and [:len [/file/find where name="cfm/meta/sniff.dat"]] = 0' "cm1: Mitschnitt nach Ablauf abgeholt (cfm/sniff/sw1-…pcap), Auftrag erledigt"
expect 2 '![/tool/sniffer/get running] and [:len [/file/find where name="cfm/out/sniff.pcap"]] = 0 and [:len [/system/scheduler/find where name="cfm-sniff-stop"]] = 0' "sw1: Sniffer gestoppt, Datei und Scheduler weg"
mgr '$cfmSniff' | grep -q "cfm/sniff/sw1-" && ok "\$cfmSniff ohne host: Übersicht nennt den Mitschnitt" || bad "\$cfmSniff Übersicht"
# Auf dem Manager selbst (Router und Manager in einem): Datei gleich unter cfm/sniff/, nichts abzuholen
out=$(mgr '$cfmSniff host=cm1 mac='"$smac"' duration=15s max=1')
expect 1 '[/tool/sniffer/get running] and [/tool/sniffer/get file-name] ~ "^cfm/sniff/cm1-.*\\.pcap\$"' "cm1 (Manager): Sniffer schreibt direkt nach cfm/sniff/"
r 1 '/ping 192.168.10.21 count=5 interval=200ms' >/dev/null
sleep 80
mgr '$cfmSniffTick' >/dev/null
expect 1 '![/tool/sniffer/get running] and [:len [/file/find where name~"^cfm/sniff/cm1-.*\\.pcap\$"]] = 1 and [:len [/file/find where name="cfm/meta/sniff.dat"]] = 0 and [:len [/system/scheduler/find where name="cfm-sniff-stop"]] = 0' "cm1: Mitschnitt auf dem Manager selbst beendet, Datei in cfm/sniff/, Auftrag erledigt"
r 1 '/file/remove [find where name~"^cfm/sniff/"]' >/dev/null
# mirror= (TODO 75): CHR hat keinen Switch-Chip - beide Varianten scheitern, nichts startet
out=$(mgr ':onerror e in={ $cfmSniff host=sw1 mac='"$smac"' duration=15s max=1 mirror=ether2 } do={ :put ("ERR " . $e) }')
echo "$out" | grep -q "cfm-SNF021.*ether2.*sw1" && ok "\$cfmSniff mirror=: ohne Switch-Chip klare Meldung" || { bad "\$cfmSniff mirror ohne Switch-Chip"; echo "$out" | tail -3; }
expect 2 '![/tool/sniffer/get running] and [:len [/system/scheduler/find where name="cfm-sniff-stop"]] = 0' "sw1: ohne Spiegel kein Mitschnitt gestartet"
expect 1 '[:len [/file/find where name="cfm/meta/sniff.dat"]] = 0' "cm1: kein Auftrag ohne Spiegel"

step "14b. Bestandsgeräte: Hostfile gw/dns/ntp/cpuVlans/bridgeFrames (cm2), Enroll ohne Apply (sw1)"
f14=$fail
# cm2 ist kein Router und per Bootstrap aufgenommen: prüft zugleich, dass die Rolle base die
# Bootstrap-Route übernimmt (Tag cfm:rt:default) statt eine zweite Default-Route anzulegen
mgr ':global e2eC [/file/get [/file/find name="cfm/work/hosts/cm2.rsc"] contents]; /file/set [/file/find name="cfm/work/hosts/cm2.rsc"] contents=($e2eC . ":global cfmHost; :set (\$cfmHost->\"gw\") \"192.168.10.254\"; :set (\$cfmHost->\"dns\") \"192.168.10.253\"; :set (\$cfmHost->\"ntp\") {\"192.168.10.252\"}; :set (\$cfmHost->\"cpuVlans\") {20}; :set (\$cfmHost->\"bridgeFrames\") \"admit-all\"\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" Hostfile-Overrides" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
# cm2 ist Backup-Manager: Fällt sein Apply in den eigenen Spiegel-Sync, wartet sein Agent auf den SFTP des
# Primary (Wiederholungen bis 2 min, DM3.2) - deshalb bis zu 6 min
agentwait 3 "$rv" cm2 90 && [ "$(stat cm2 res)" = ok ] && ok "cm2 hat v$rv (Hostfile-Overrides) angewendet" || bad "cm2 Apply v$rv: $(stat cm2 res)"
expect 3 '[:len [/ip/route/find where dst-address="0.0.0.0/0" and static]] = 1 and [:tostr [/ip/route/get [find where comment="cfm:rt:default"] gateway]] = "192.168.10.254"' "cm2: genau eine Default-Route, Gateway aus dem Hostfile (Bootstrap-Route übernommen)"
expect 3 '[:tostr [/ip/dns/get servers]] = "192.168.10.253" and [:tostr [/system/ntp/client/get servers]] ~ "192.168.10.252"' "cm2: DNS und NTP aus dem Hostfile"
expect 3 '[:tostr [/interface/bridge/vlan/get [find where comment="cfm:bv:20"] tagged]] ~ "bridge" and [/interface/bridge/get bridge frame-types] = "admit-all"' "cm2: cpuVlans (Bridge in VLAN 20 getaggt) und bridgeFrames"
mgr ':global e2eC; /file/set [/file/find name="cfm/work/hosts/cm2.rsc"] contents=$e2eC' >/dev/null
rv=$(mgr '$cfmRelease msg=" Overrides zurück" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 3 "$rv" cm2 90 && ok "cm2 hat v$rv (ohne Overrides) angewendet" || bad "cm2 Apply v$rv"
agentwait 2 "$rv" sw1 || true   # sw1 bekommt das Release auch (all=yes): erst abwarten, sonst fällt sein Lauf in die Messung unten
expect 3 '[:len [/ip/route/find where dst-address="0.0.0.0/0" and static]] = 1 and [:tostr [/ip/route/get [find where comment="cfm:rt:default"] gateway]] = "192.168.10.1" and [/interface/bridge/get bridge frame-types] = "admit-only-vlan-tagged" and !([:tostr [/interface/bridge/vlan/get [find where comment="cfm:bv:20"] tagged]] ~ "bridge")' "cm2: ohne Overrides wieder MGMT-Gateway, nur getaggt, VLAN 20 ohne Bridge"
# Enroll ohne ersten Apply: Scheduler aus, kein Agent-Lauf, Probelauf möglich; ein Apply schaltet ihn ein
t0=$(stat sw1 t)
mgr '$cfmEnroll name=sw1 ip=192.168.10.21 noapply=yes' | grep -q "$(txr ONB033)" && ok "sw1: Enroll mit noapply" || bad "sw1: Enroll mit noapply"
expect 2 '[/system/scheduler/get [find name="cfm-agent"] disabled]' "sw1: Agent-Scheduler nach noapply aus"
sleep 20
[ "$(stat sw1 t)" = "$t0" ] && ok "sw1: kein Agent-Lauf nach noapply" || bad "sw1: Agent lief trotz noapply"
mgr '$cfmPlan host=sw1' | grep -q "# Plan sw1" && ok "sw1: Probelauf nach noapply" || bad "sw1: Probelauf nach noapply"
t1=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
for _ in $(seq 1 40); do [ "$(stat sw1 t)" != "$t1" ] && break; sleep 3; done
expect 2 '![/system/scheduler/get [find name="cfm-agent"] disabled]' "sw1: Apply schaltet den Agent-Scheduler wieder ein"

[ "$fail" != "$f14" ] && cm2diag 14b
step "14c. CAPsMAN als eigene Rolle (DW1.5), AP mit lokalem Fallback ohne Radios (DW1.6)"
f14=$fail
invrole() { # invrole <alt> <neu>: Rolle im Inventar ersetzen (Wert muss eindeutig sein), Manifeste neu bauen
  local o="\\\"role\\\"=\\\"$1\\\"" n="\\\"role\\\"=\\\"$2\\\"" l=$(( ${#1} + 9 ))
  mgr ':local f [/file/find name="cfm/meta/inventory.rsc"]; :local c [/file/get $f contents]; :local p [:find $c "'"$o"'"]; /file/set $f contents=([:pick $c 0 $p] . "'"$n"'" . [:pick $c ($p + '"$l"') [:len $c]]); :global cfmManifests; $cfmManifests' >/dev/null; }
mgr ':global cfmCheck; :foreach e in=([$cfmCheck]->"warn") do={ :put $e }' | grep -q "cfm-CHK191" && ok "Prüfung: Übergang ohne Rolle capsman gemeldet (cm1 bleibt CAPsMAN)" || bad "Übergangswarnung fehlt"
# API-Lesezugang auf dem CAPsMAN (DU2.1): erst auf cm1 (Übergangsregel), wandert mit der Rolle capsman
mgr ':global e2eG [/file/get [/file/find name="cfm/work/global.rsc"] contents]; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG . ":set (\$cfmG->\"capsmanApi\") {\"from\"={\"10.0.2.2/32\"};\"user\"=\"hatest\"}\n")' >/dev/null
mgr '$cfmSecret key=user.hatest value="Api-Lab-2026"' >/dev/null
rv=$(mgr '$cfmRelease msg=" capsmanApi" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 hat v$rv (capsmanApi) angewendet" || bad "cm1 Apply v$rv"
agentwait 2 "$rv" sw1 || true; agentwait 3 "$rv" cm2 || true
expect 1 '![/ip/service/get [find name=api] disabled] and [:tostr [/ip/service/get [find name=api] available-from]] ~ "10.0.2.2" and [/user/get [find name=hatest] group] = "cfm-api" and [:len [/ip/firewall/filter/find where comment~"^cfm:capi" and dst-port="8728" and src-address~"10.0.2.2"]] = 1' "cm1: API nur für capsmanApi.from, User hatest (cfm-api), Freigabe in local-input"
expect 2 '[/ip/service/get [find name=api] disabled]' "sw1: API aus (kein CAPsMAN)"
expect 2 '[:len [/ip/firewall/filter/find where comment~"^cfm:fw:" and chain=forward and out-interface-list="Z-mgmt" and dst-port="8728" and src-address~"10.0.2.2"]] = 1' "sw1 (router): Forward-Freigabe zur API in die MGMT-Zone (CAPsMAN cm1, DP1.4.1)"
expect 1 '[/interface/wifi/provisioning/get [find where comment~"^cfm:wprov:00"] name-format] = "%I-2g"' "cm1: Interface-Namen aus Identity und Band (name-format)"
# CAPsMAN auf sw1, cm2 zusätzlich AP (CHR ohne Radios: CAP-Einstellungen, Profile, Passphrasen)
invrole "switch,router" "switch,router,capsman"
invrole "manager-backup" "manager-backup,ap"
out=$(mgr ':global cfmCheck; /file/add name="cfm/meta/inv2.rsc" contents=[/file/get [/file/find name="cfm/meta/inventory.rsc"] contents]; :local f [/file/find name="cfm/meta/inventory.rsc"]; :local c [/file/get $f contents]; :local p [:find $c "\"role\"=\"manager\""]; /file/set $f contents=([:pick $c 0 $p] . "\"role\"=\"manager,capsman\"" . [:pick $c ($p + 16) [:len $c]]); :foreach e in=([$cfmCheck]->"err") do={ :put $e }; /file/set $f contents=[/file/get [/file/find name="cfm/meta/inv2.rsc"] contents]; /file/remove [/file/find name="cfm/meta/inv2.rsc"]')
echo "$out" | grep -q "cfm-CHK192" && ok "Prüfung: nur ein CAPsMAN (Rolle capsman doppelt = Fehler)" || { bad "doppelte Rolle capsman nicht erkannt"; echo "$out" | tail -3; }
applied sw1 switch,router,capsman && ok "sw1 als switch,router,capsman angewendet" || bad "sw1 capsman: $(stat sw1 res)"
expect 2 '[:len [/file/find where name="cfm/dl/lib/lib-wifi.rsc"]] = 1' "sw1 (capsman): WLAN-Teil lib/lib-wifi.rsc geladen (DG4.3)"
expect 2 '[:len [/file/find where name="cfm/dl/web/cfm-monitor.js"]] = 1 and [:len [/file/find where name="cfm/dl/web/cfm-editor.js"]] = 0' "sw1 (capsman): nur cfm-Monitor für das Lade-Lesezeichen (DT3.2)"
# Kam der Secret-Sync des Manager-Ticks (1 min) schon dazwischen (langsames Labor), ist der CAPsMAN bereits mit PSK an
expect 2 '[:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov"]] >= 2 and (([:tostr [/interface/wifi/capsman/get enabled]] ~ "no|false" and [/ppp/secret/get [find name="cfm:key"] comment] ~ "sv=0\$") or ([:tostr [/interface/wifi/capsman/get enabled]] ~ "yes|true" and [:len [/interface/wifi/security/get [find name="cfm-main"] passphrase]] > 0))' "sw1: CAPsMAN gerendert, bleibt aus bis zur PSK (Secret-Push angefordert)"
mgr '$cfmSecretPush host=sw1' >/dev/null
expect 2 '[:tostr [/interface/wifi/capsman/get enabled]] ~ "yes|true" and [/interface/wifi/security/get [find name="cfm-main"] passphrase] = "lab-psk-12345"' "sw1: Secret-Push setzt die PSK und schaltet den CAPsMAN ein"
applied cm1 && ok "cm1 nach dem Umzug angewendet" || bad "cm1: $(stat cm1 res)"
expect 1 '[:tostr [/interface/wifi/capsman/get enabled]] ~ "no|false" and [:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov"]] = 0 and [:len [/interface/wifi/security/find where comment~"^cfm:wsec"]] = 0' "cm1: CAPsMAN aus, Profile abgeräumt"
# Manager behalten den Lese-User (Flottenzustand cfm-fleet für Home Assistant, TODO 99)
expect 1 '![/ip/service/get [find name=api] disabled] and [/user/get [find name=hatest] group] = "cfm-api" and [:len [/ip/firewall/filter/find where comment~"^cfm:capi"]] >= 1' "cm1: als Manager behält API, User und Freigabe nach dem Umzug des CAPsMAN (TODO 99)"
expect 2 '![/ip/service/get [find name=api] disabled] and [/user/get [find name=hatest] group] = "cfm-api" and ![/user/get [find name=hatest] disabled]' "sw1: API-Zugang umgezogen, User nach dem Secret-Push aktiv"
expect 2 '[:len [/ip/firewall/filter/find where comment~"^cfm:fw:" and chain=forward and out-interface-list="Z-mgmt" and dst-port="8728"]] = 1' "sw1: als CAPsMAN weiter Forward-Freigabe in die MGMT-Zone (für weitere API-Geräte), selbst über local-input"
applied cm2 manager-backup,ap && ok "cm2 als manager-backup,ap angewendet" || bad "cm2 ap: $(stat cm2 res)"
expect 3 '[:tostr [/interface/wifi/cap/get caps-man-addresses]] = "192.168.10.21" and [:tostr [/interface/wifi/cap/get caps-man-names]] = "sw1" and [/interface/wifi/datapath/get [find name="cfm-cap"] comment] = "cfm:wdp-cap cm=sw1"' "cm2: CAP zeigt auf sw1 (Adresse und Name aus dem Manifest, im Datapath gemerkt)"
expect 3 '[:len [/interface/wifi/configuration/find where comment~"^cfm:wcf:l"]] = 2 and [/interface/wifi/datapath/get [find name="cfm-main"] vlan-id] = 20 and [:tostr [/interface/wifi/capsman/get enabled]] ~ "no|false"' "cm2: lokale Fallback-Konfiguration je Band, Datapath mit VLAN, kein CAPsMAN"
mgr '$cfmSecretPush host=cm2' >/dev/null
expect 3 '[/interface/wifi/security/get [find name="cfm-main"] passphrase] = "lab-psk-12345"' "cm2: PSK für den lokalen Fallback per Secret-Push"
expect 3 '![/ip/service/get [find name=api] disabled] and [/user/get [find name=hatest] group] = "cfm-api" and ![/user/get [find name=hatest] disabled]' "cm2 (manager-backup): API-User nach dem Secret-Push aktiv (TODO 99)"
# Flottenzustand (TODO 99): HA liest das Skript cfm-fleet per API von beiden Managern (API-Weiterleitung des Labors)
printf '{"user":"hatest","password":"Api-Lab-2026"}' > "$LAB/fleet-ha.json"
out=$(python3 "$ROOT/tools/home-assistant/cfm_fleet.py" --config "$LAB/fleet-ha.json" "127.0.0.1:$((LABPORT+18)),127.0.0.1:$((LABPORT+38))" 2>&1)
echo "$out" | python3 -c 'import json,sys; j=json.load(sys.stdin); g=j["devices"]; assert j["manager"]=="cm1" and set(g)>={"cm1","sw1","cm2"} and g["sw1"]["apply"]=="ok" and isinstance(g["sw1"]["live"],int) and isinstance(g["sw1"]["intended"],int) and g["sw1"]["silent"] is False and j["updated"], j' 2>/dev/null && ok "cfm_fleet.py: Skript cfm-fleet über die API der Manager (cm1, sw1, cm2)" || { bad "cfm_fleet.py"; echo "$out" | tail -3; }
# api-ssl (DU2.1.1): capsmanApi mit "ssl"="yes"; sslPort 8728, weil das Labor nur diesen Port weiterleitet
mgr ':global cfmCheck; :foreach e in=([$cfmCheck]->"warn") do={ :put $e }' | grep -q "cfm-CHK236" && ok "\$cfmCheck: capsmanApi without ssl warns (CHK236)" || bad "\$cfmCheck: CHK236 missing"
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
echo "$out" | grep -q '"manager": "cm1"' && [ -n "$fp3" ] && [ "$fp3" != "$fp1" ] && ok "cfm_fleet.py over api-ssl without verification (cm2, own certificate)" || { bad "cfm_fleet.py api-ssl cm2"; echo "$out" | tail -3; }
printf '{"user":"hatest","password":"Api-Lab-2026","ssl":true,"fingerprint":"%s"}' "$(printf '0%.0s' $(seq 64))" > "$LAB/fleet-ha-ssl3.json"
out=$(python3 "$ROOT/tools/home-assistant/cfm_fleet.py" --config "$LAB/fleet-ha-ssl3.json" "127.0.0.1:$((LABPORT+18))" 2>&1)
echo "$out" | grep -q "$fp1" && ok "cfm_fleet.py: wrong fingerprint rejected" || { bad "cfm_fleet.py accepted a wrong fingerprint"; echo "$out" | tail -3; }
mgr ':global e2eGs; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eGs' >/dev/null
rv=$(mgr '$cfmRelease msg=" capsmanApi ohne ssl" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 applied v$rv (capsmanApi without ssl again)" || bad "cm1 apply v$rv (without ssl)"
agentwait 3 "$rv" cm2 || true
expect 1 '![/ip/service/get [find name=api] disabled] and [/ip/service/get [find name=api-ssl] disabled] and [:len [/certificate/find where name="cfm-api"]] = 0' "cm1: back on 8728, cfm-api removed (SYS025)"
# Fallback-Anzeige (TODO 40d): Status-Feld wfb passt zum CAP-Zustand (CHR ohne Radios: verbunden oder nicht)
conn=$(r 3 ':put [:len [:tostr [/interface/wifi/cap/get current-caps-man-identity]]]' | tail -1 | tr -dc 0-9)
t0=$(stat cm2 t); mgr '$cfmPush host=cm2 force=yes' >/dev/null
for _ in $(seq 1 40); do [ "$(stat cm2 t)" != "$t0" ] && break; sleep 3; done
w=$(stat cm2 wfb | tr -dc 0-9)
if [ "${conn:-0}" = 0 ]; then
  [ "$w" = 1 ] && mgr '$cfmStatus' | grep -q "$(txr NTF016)" && ok "cm2 ohne CAPsMAN-Verbindung: \$cfmStatus zeigt WLAN lokal" || bad "Fallback-Anzeige fehlt (wfb=$w)"
else
  [ -z "$w" ] && ok "cm2 mit CAPsMAN verbunden: keine Fallback-Anzeige" || bad "Fallback-Anzeige trotz Verbindung (wfb=$w)"
fi
applied cm2 || true
stat cm2 stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "Rolle ap idempotent" || bad "ap idempotent: $(stat cm2 stats)"
expect 3 '[:len [/log/find where message~"slaves-static"]] = 0' "cm2: slaves-static ohne fallback nicht gesetzt (kein Abriss zum CAPsMAN, TODO 40)"
# Gast-SSID mit fallback, Gast-VLAN isoliert (DW1.12, DP3.1.1). Übergang von DW1.8: slaves-static noch an (von Hand
# gesetzt) -> die Rolle schaltet es ab und kündigt den zweiten Apply an. Lokale virtuelle APs entstehen nur an Radios
# (CHR hat keine); das Skript cfm-fallback (alle 10 s) kommt wegen fallback/isolate und trägt nach dem Verbinden
# cfm-iso nach bzw. räumt Verweise auf verschwundene Interfaces ab - wie der Agent bei jedem Lauf
r 3 '/interface/wifi/cap/set slaves-static=yes' >/dev/null
mgr ':global e2eWf [/file/get [/file/find name="cfm/work/wifi.rsc"] contents]; :global e2eVf [/file/get [/file/find name="cfm/work/vlans.rsc"] contents]; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=($e2eWf . ":set (\$cfmWifi->\"ssids\"->\"guest\"->\"fallback\") \"yes\"\n"); /file/set [/file/find name="cfm/work/vlans.rsc"] contents=($e2eVf . ":set (\$cfmVlans->\"40\"->\"isolate\") \"yes\"\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" Gast fallback+isolate" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 3 "$rv" cm2 && ok "cm2 (ap) hat v$rv (Gast fallback, VLAN 40 isoliert) angewendet" || { bad "cm2 Apply v$rv"; r 3 '/log/print where message~"^cfm-"' | tail -6; }
agentwait 1 "$rv" cm1 || true; agentwait 2 "$rv" sw1 || true
expect 3 '[:tostr [/interface/wifi/cap/get slaves-static]] ~ "no|false" and [:len [/log/find where message~"^cfm-APL030 "]] >= 1' "cm2: slaves-static aus DW1.8 abgeschaltet, zweiter Apply angekündigt (DW1.12)"
expect 3 '[:len [/file/find where name="cfm/dl/lib/ap.fbwatch.rsc"]] = 1 and [:len [/system/script/find where name="cfm-fallback" and source~"fbwatch iso="]] = 1 and [/system/scheduler/get [find name="cfm-fallback"] interval] = 00:00:10' "cm2: Skript cfm-fallback (Rumpf ap.fbwatch) alle 10 s"
expect 3 '[:typeof [:find [/system/script/get [find name="cfm-fallback"] source] ":local iso ({\"40\"=1})"]] = "num" and [:len [/interface/wifi/find where comment~"^cfm:wfb:"]] = 0' "cm2: cfm-fallback kennt das isolierte VLAN 40; ohne Radios keine lokalen Fallback-APs"
expect 3 '[:typeof ([:deserialize from=json [/file/get cfm/state.json contents]]->"iso"->"40")] != "nothing" and [:len [/interface/list/find where name="cfm-iso"]] = 1' "cm2: Agent merkt sich das isolierte VLAN 40 (DP3.1.1)"
if [ "${conn:-0}" != 0 ]; then
  # cfm-apfollow entfernt sich, wartet 20 s und loggt erst dann - auf die Logzeile warten, nicht nur auf den Scheduler
  for _ in $(seq 1 60); do r 3 ':put (([:len [/system/scheduler/find where name="cfm-apfollow"]] + [:len [/system/script/job/find where script="cfm-agent"]]) . "/" . [:len [/log/find where message~"^cfm-APL069 "]])' | tail -1 | grep -qx '0/[1-9][0-9]*' && break; sleep 4; done
  expect 3 '[:len [/system/scheduler/find where name="cfm-apfollow"]] = 0 and [:len [/log/find where message~"^cfm-APL069 "]] >= 1' "cm2: CAP verbunden -> zweiter Apply von selbst, Scheduler weg"
else
  expect 3 '[:len [/system/scheduler/find where name="cfm-apfollow" and interval=30s]] = 1' "cm2: Scheduler cfm-apfollow wartet auf die CAPsMAN-Verbindung"
  r 3 ':global cfmApN 20; :local f [:parse [/system/scheduler/get [find name="cfm-apfollow"] on-event]]; $f' >/dev/null
  expect 3 '[:len [/system/scheduler/find where name="cfm-apfollow"]] = 0' "cm2: cfm-apfollow gibt nach 20 Versuchen ohne CAPsMAN auf"
  r 3 ':global cfmFbN 0; /system/script/run cfm-fallback; /system/script/run cfm-fallback' >/dev/null
  r 3 ':global cfmFbN; :put ($cfmFbN >= 2)' | grep -q true && ok "cm2: cfm-fallback zählt die Takte ohne CAPsMAN" || bad "cm2: cfm-fallback zählt nicht"
fi
# cfm-fallback gleicht cfm-iso bei jedem Takt ab, verbunden wie im Fallback (DW1.12.2; Hardware 2026-11-18: der
# 5-GHz-Gast-Slave entstand erst nach der CAC und blieb bis zum Agent-Lauf offen): ein Takt genügt
for _ in $(seq 1 30); do r 3 ':put [:len [/system/script/job/find where script="cfm-agent"]]' | tail -1 | grep -qx 0 && break; sleep 3; done
r 3 '/system/scheduler/disable [find name="cfm-fallback"]; /interface/bridge/add name=isotmp; /interface/list/member/add list=cfm-iso interface=isotmp comment="cfm:ilm:ISO:isotmp"; /interface/bridge/remove [find name=isotmp]; /system/script/run cfm-fallback' >/dev/null
expect 3 '[:len [/interface/list/member/find where comment="cfm:ilm:ISO:isotmp"]] = 0 and [:len [/log/find where message~"^cfm-APL046 .*isotmp "]] >= 1' "cm2: cfm-fallback räumt cfm-iso schon im ersten Takt auf (DW1.12.2)"
r 3 '/system/scheduler/enable [find name="cfm-fallback"]' >/dev/null
# Agent-Abgleich (DP3.1.1) bleibt: erst den zweiten Apply abwarten - sonst räumt dessen GC den Testeintrag ab
sleep 30
for _ in $(seq 1 60); do r 3 ':put [:len [/system/script/job/find where script="cfm-agent"]]' | tail -1 | grep -qx 0 && break; sleep 3; done
r 3 '/system/scheduler/disable [find name="cfm-fallback"]; /interface/bridge/add name=isotmp2; /interface/list/member/add list=cfm-iso interface=isotmp2 comment="cfm:ilm:ISO:isotmp2"; /interface/bridge/remove [find name=isotmp2]' >/dev/null
# Agent-Lauf per $cfmPush: Als admin (SSH) holt er kein Manifest und bricht vor dem Abgleich ab (Labor 2026-11-05)
for _ in 1 2 3; do
  for _ in $(seq 1 30); do r 3 ':put [:len [/system/script/job/find where script="cfm-agent"]]' | tail -1 | grep -qx 0 && break; sleep 3; done
  mgr '$cfmPush host=cm2' >/dev/null
  for _ in $(seq 1 12); do r 3 ':put [:len [/interface/list/member/find where comment="cfm:ilm:ISO:isotmp2"]]' | tail -1 | grep -qx 0 && break 2; sleep 5; done
done
expect 3 '[:len [/interface/list/member/find where comment="cfm:ilm:ISO:isotmp2"]] = 0 and [:len [/log/find where message~"^cfm-APL046 .*isotmp2 "]] >= 1' "cm2: Agent entfernt den cfm-iso-Eintrag eines verschwundenen Interface (DP3.1.1)"
r 3 '/system/scheduler/enable [find name="cfm-fallback"]' >/dev/null
mgr ':global e2eWf; :global e2eVf; /file/set [/file/find name="cfm/work/wifi.rsc"] contents=$e2eWf; /file/set [/file/find name="cfm/work/vlans.rsc"] contents=$e2eVf' >/dev/null
rv=$(mgr '$cfmRelease msg=" Gast fallback+isolate aus" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 3 "$rv" cm2 && ok "cm2 hat v$rv (ohne fallback/isolate) angewendet" || bad "cm2 Apply v$rv"
agentwait 1 "$rv" cm1 || true; agentwait 2 "$rv" sw1 || true
expect 3 '[:tostr [/interface/wifi/cap/get slaves-static]] ~ "no|false" and [:len [/interface/list/find where name="cfm-iso"]] = 0 and [:len [/system/script/find where name="cfm-fallback"]] = 0 and [:len [/system/scheduler/find where name="cfm-fallback"]] = 0' "cm2: slaves-static bleibt aus, cfm-iso und cfm-fallback abgeräumt"
r 3 '/system/scheduler/remove [find where name="cfm-apfollow"]' >/dev/null
# AP mit wifi-qcom-ac (TODO 23): \$cfmCheck warnt anhand der gemeldeten Pakete (Status kurz verändert)
out=$(mgr ':local f [/file/find name="cfm/state/cm2/status.dat"]; :local c [/file/get $f contents]; :local j [:deserialize from=json $c]; :set ($j->"pkgs") ({"routeros";"wifi-qcom-ac"}); /file/set $f contents=[:serialize to=json $j]; :global cfmCheck; :foreach e in=([$cfmCheck]->"warn") do={ :put ("W " . $e) }; /file/set $f contents=$c')
echo "$out" | grep -q "W cfm-CHK154.*cm2" && ok "\$cfmCheck warnt vor wifi-qcom-ac am AP (TODO 23)" || { bad "Warnung wifi-qcom-ac fehlt"; echo "$out" | tail -3; }
# CAPsMAN zurück auf cm1 (ohne Rolle capsman übernimmt der Primary): cm2 folgt, erneuert Zertifikate
nc=$(r 3 ':put [:len [/certificate/find where trust-store=capsman]]' | tail -1 | tr -dc 0-9)
invrole "switch,router,capsman" "switch,router"
applied sw1 && ok "sw1 ohne Rolle capsman angewendet" || bad "sw1: $(stat sw1 res)"
expect 2 '[:len [/file/find where name="cfm/dl/lib/lib-wifi.rsc"]] = 0 and [:len [/file/find where name="cfm/dl/lib/lib.rsc"]] = 1' "sw1 ohne WLAN-Rolle: lib-wifi.rsc nicht mehr im Manifest, aus dl/ entfernt (DG4.3, DG4.4)"
expect 2 '[:tostr [/interface/wifi/capsman/get enabled]] ~ "no|false" and [:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov"]] = 0' "sw1: CAPsMAN aus und abgeräumt"
applied cm1 && ok "cm1 wieder CAPsMAN (Übergangsregel)" || bad "cm1: $(stat cm1 res)"
mgr '$cfmSecretPush host=cm1' >/dev/null
expect 1 '[:tostr [/interface/wifi/capsman/get enabled]] ~ "yes|true" and [:len [/interface/wifi/provisioning/find where comment~"^cfm:wprov"]] >= 2' "cm1: CAPsMAN nach dem Secret-Push wieder aktiv"
applied cm2 && ok "cm2 folgt dem CAPsMAN" || bad "cm2: $(stat cm2 res)"
expect 3 '[:tostr [/interface/wifi/cap/get caps-man-names]] = "cm1" and [/interface/wifi/datapath/get [find name="cfm-cap"] comment] = "cfm:wdp-cap cm=cm1"' "cm2: CAP zeigt auf cm1"
if [ "${nc:-0}" -gt 0 ]; then
  expect 3 '[:len [/log/find where message~"^cfm-WIF036 "]] >= 1' "cm2: Zertifikate des alten CAPsMAN erneuert ($nc vorher)"
else echo "  - cm2 hatte keine CAPsMAN-Zertifikate (CAP ohne Radios), Erneuerung nicht prüfbar"; fi
invrole "manager-backup,ap" "manager-backup"
applied cm2 manager-backup && ok "cm2 wieder nur manager-backup" || bad "cm2: $(stat cm2 res)"
mgr ':global e2eG; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eG' >/dev/null
rv=$(mgr '$cfmRelease msg=" capsmanApi aus" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 hat v$rv (ohne capsmanApi) angewendet" || bad "cm1 Apply v$rv"
agentwait 2 "$rv" sw1 || true; agentwait 3 "$rv" cm2 || true
expect 1 '[/ip/service/get [find name=api] disabled] and [:len [/user/find where name=hatest]] = 0' "cm1: ohne capsmanApi kein API-Zugang"
expect 2 '[:len [/ip/firewall/filter/find where comment~"^cfm:fw:" and dst-port="8728"]] = 0' "sw1 (router): ohne capsmanApi keine Forward-Freigabe"
expect 3 '[:len [/interface/wifi/configuration/find where comment~"^cfm:wcf"]] = 0 and [:len [/interface/wifi/security/find where comment~"^cfm:wsec"]] = 0' "cm2: WLAN-Profile ohne Rolle ap abgeräumt"
r 3 '/interface/wifi/cap/set enabled=no' >/dev/null

expect 3 '[:len [/log/find where message~"login failure for user cfmd-cm2 from 192.168.10.3"]] = 0' "cm2: Agent fragt nie sich selbst (TODO 44)"
expect 2 '[:len [/log/find where message~"deprecation warning"]] = 0' "sw1: keine Deprecation-Warnung (/ip/service available-from, TODO 43)"

[ "$fail" != "$f14" ] && cm2diag 14c
step "14d. Watchdog: Apply kappt den Weg zum Manager -> Rollback nach Ablauf"
# sw1.post.rsc schaltet die MGMT-Adresse ab: Der Apply gelingt, die Bestätigung scheitert. Zurück
# rollt erst der Scheduler cfm-watchdog (watchdog=5m, angelegt ohne start-time - RouterOS 7.24 bis
# 7.24.4: "scheduler scripts with the default start date and time not being triggered"), dessen
# Lauf das Manifest noch 2 min lang wiederholt abzurufen versucht (TODO 44).
rv=$(mgr '/file/add name="cfm/work/hosts/sw1.post.rsc" contents=":global cfmDry; :if (\$cfmDry != true) do={ /ip/address/disable [find where address=\"192.168.10.21/24\"] }"; $cfmRelease msg=" Watchdog-Test"' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
for _ in $(seq 1 45); do r 2 ':put [:len [/ip/address/find where address="192.168.10.21/24" and disabled]]' | grep -qx 1 && break; sleep 4; done
expect 2 '[:len [/ip/address/find where address="192.168.10.21/24" and disabled]] = 1 and [:len [/system/scheduler/find where name="cfm-watchdog"]] = 1' "sw1: v$rv angewendet, MGMT-Adresse aus, Watchdog scharf"
r 2 '/system/scheduler/print detail where name="cfm-watchdog"' | grep -o 'start-date=[^ ]* start-time=[^ ]*' | head -1 | sed 's/^/    /'
# 5 min Watchdog + 2 min Wiederholungen + Neustart
for _ in $(seq 1 120); do r 2 ':put [:len [/ip/address/find where address="192.168.10.21/24" and !disabled]]' 2>/dev/null | grep -qx 1 && break; sleep 6; done
waitssh 2
for _ in $(seq 1 45); do [ "$(stat sw1 bad)" = "$rv" ] && break; sleep 4; done
[ "$(stat sw1 bad)" = "$rv" ] && [ "$(stat sw1 res)" = rollback-watchdog ] && ok "sw1: Watchdog hat zurückgerollt (res=rollback-watchdog, v$rv als bad)" || { bad "Watchdog: res=$(stat sw1 res) bad=$(stat sw1 bad)"; diag step14d; }
expect 2 '[:len [/ip/address/find where address="192.168.10.21/24" and !disabled]] = 1 and [:len [/system/scheduler/find where name="cfm-watchdog"]] = 0' "sw1: MGMT-Adresse wieder an, kein Watchdog mehr"
rv=$(mgr '/file/remove [find name="cfm/work/hosts/sw1.post.rsc"]; $cfmRelease msg=" Watchdog-Test zurück"' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && [ "$(stat sw1 res)" = ok ] && ok "sw1 hat v$rv ohne post.rsc angewendet" || bad "sw1 Apply v$rv: $(stat sw1 res)"
# Watchdog neben einem laufenden Agent (DG2.3.1): einmal aussetzen (APL074), beim nächsten Mal handeln. Ein Lauf
# hängt in cfmFetch, solange cfmMirBusy gesetzt ist (Wartestelle für den Spiegel des Backup-Managers)
r 2 ':global cfmMirBusy; :set cfmMirBusy 1; :execute script="/system script run cfm-agent"' >/dev/null; sleep 3
r 2 ':global cfmArg "wd"; /system script run cfm-agent' >/dev/null
expect 2 '[:len [/log/find where message~"^cfm-APL074 "]] = 1 and [:len [/system/script/job/find where script="cfm-agent"]] = 1' "Watchdog neben laufendem Agent: einmal ausgesetzt (APL074), der Agent läuft weiter"
r 2 ':global cfmMirBusy; :set cfmMirBusy' >/dev/null
r 2 ':global cfmArg "wd"; /system script run cfm-agent' >/dev/null
expect 2 '[:len [/log/find where message~"^cfm-APL074 "]] = 1 and [:len [/system/scheduler/find where name="cfm-watchdog"]] = 0' "Watchdog beim zweiten Mal ohne Aussetzen"

step "14e. Admin-SSH-Keys je User (DS3.3)"
# Datei eines unbekannten Users gewarnt, kaputte Zeile ein Fehler
out=$(mgr '/file/add name="cfm/work/authorized_keys.niemand" contents="ssh-ed25519 AAAA== x\nkaputt\n"; :delay 200ms; :global cfmCheck; :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; :foreach e in=($ck->"warn") do={ :put ("W " . $e) }; /file/remove [find name="cfm/work/authorized_keys.niemand"]')
echo "$out" | grep -q "W cfm-CHK211" && echo "$out" | grep -q "ERR cfm-CHK215 authorized_keys.niemand: [^ ]* 2:" && ! echo "$out" | grep -q "$(txr CHK215 rel='authorized_keys.niemand' ln=1)" && ok "\$cfmCheck: unbekannter User gewarnt, kaputte Zeile 2 ein Fehler" || { bad "Prüfung authorized_keys.<user>"; echo "$out" | grep niemand; }
# netadmin: Lab-Key + zweiter Key; ein Hand-Key auf sw1 wird entfernt, der Login per Key klappt
rm -f "$LAB/e2e_k2" "$LAB/e2e_k2.pub" "$LAB/e2e_k3" "$LAB/e2e_k3.pub"
ssh-keygen -q -t ed25519 -N "" -C "e2e@zwei" -f "$LAB/e2e_k2"; ssh-keygen -q -t ed25519 -N "" -C "e2e@hand" -f "$LAB/e2e_k3"
printf '# Testkeys\n%s\n\n%s\n' "$(cat "$LAB/lab_key.pub")" "$(cat "$LAB/e2e_k2.pub")" > "$LAB/ak.netadmin"
echo "put $LAB/ak.netadmin cfm/work/authorized_keys.netadmin" | put 1
r 2 "/user/ssh-keys/add user=netadmin key=\"$(cat "$LAB/e2e_k3.pub")\"" >/dev/null
v0=$(stat sw1 v)
out=$(mgr '$cfmPlan host=sw1')
echo "$out" | grep -q "cfm-XSK001.*netadmin.*2.*1" && ok "Plan: 2 Keys neu, Hand-Key entfernt" || { bad "Plan Admin-SSH-Keys"; echo "$out" | grep -i "keys" | head -3; }
rv=$(mgr '$cfmRelease msg=" Admin-Keys" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && ok "sw1 hat v$rv (Admin-Keys) angewendet" || bad "sw1 Apply v$rv"
agentwait 1 "$rv" cm1 || true; agentwait 3 "$rv" cm2 || true
mgr "\$cfmDiff ver=$v0 to=$rv" | grep -q "$(txr SHW038)" && ok "\$cfmDiff: Key-Datei betrifft alle Geräte" || bad "\$cfmDiff ohne alle Geräte"
expect 2 '[:len [/user/ssh-keys/find where user=netadmin]] = 2 and [:len [/user/ssh-keys/find where user=netadmin and info="e2e@hand"]] = 0 and [:len [/user/ssh-keys/find where user=netadmin and info="e2e@zwei"]] = 1' "sw1: netadmin hat genau die zwei Keys der Datei, Hand-Key entfernt"
expect 2 '[:len [/user/ssh-keys/find where user!=netadmin and info~"e2e@"]] = 0' "sw1: andere User ohne Datei unangetastet"
expect 2 '[:len [/file/find where name="cfm/dl/lib/base.sshkeys.rsc"]] = 1' "sw1: Feature-Modul base.sshkeys im Manifest, solange es eine authorized_keys.<user> gibt (DG4.6)"
out=$(ssh -p $((LABPORT+20)) "${O[@]}" -o BatchMode=yes -i "$LAB/e2e_k2" netadmin@127.0.0.1 ':put keyok' 2>&1 | tr -d '\r')
echo "$out" | grep -q keyok && ok "sw1: Login als netadmin mit dem zweiten Key" || bad "Key-Login netadmin: $(echo "$out" | tail -1)"
lm0=$(r 2 ':put [/file/get cfm/dl/roles/base.rsc last-modified]' | tail -1)
applied sw1 || true
stat sw1 stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "Keys idempotent (zweiter Apply ohne Änderung)" || bad "Keys idempotent: $(stat sw1 stats)"
lm1=$(r 2 ':put [/file/get cfm/dl/roles/base.rsc last-modified]' | tail -1)
[ -n "$lm0" ] && [ "$lm0" = "$lm1" ] && ok "Reapply lädt unveränderte Dateien nicht neu (DG4.4)" || bad "Reapply lud roles/base.rsc neu ($lm0 -> $lm1)"
expect 1 '[:len [/file/find where name="cfm/dl/lib/lib-wifi.rsc"]] = 1' "cm1 (manager): WLAN-Teil lib/lib-wifi.rsc im Manifest (DG4.3)"
# alle Keys einer Person entziehen = Datei leeren; danach Datei weg (Schritt 15 meldet netadmin per Passwort an)
echo "# entzogen" > "$LAB/ak.netadmin"; echo "put $LAB/ak.netadmin cfm/work/authorized_keys.netadmin" | put 1
rv=$(mgr '$cfmRelease msg=" Admin-Keys entzogen" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 || true; agentwait 1 "$rv" cm1 || true; agentwait 3 "$rv" cm2 || true
expect 2 '[:len [/user/ssh-keys/find where user=netadmin]] = 0' "sw1: leere Datei entzieht alle Keys von netadmin"
expect 1 '[:len [/user/ssh-keys/find where user=netadmin]] = 0' "cm1: leere Datei entzieht alle Keys von netadmin"
mgr '/file/remove [find name="cfm/work/authorized_keys.netadmin"]' >/dev/null

step "14f. Benachrichtigungen (DU4.1)"
# Empfänger auf dem Host; die VMs erreichen ihn über das QEMU-User-Net als 10.0.2.2
NP=$((LABPORT + 91)); NL="$LAB/notify.log"; : > "$NL"
sink() { python3 "$ROOT/tools/chr-lab/notify-sink.py" "$NP" "$NL" & npid=$!; sleep 1; }
sink
nwait() { for _ in $(seq 1 15); do [ "$(grep -c "$1" "$NL")" -ge "${2:-1}" ] && return 0; sleep 2; done; return 1; }
out=$(mgr ':global cfmDays; :global cfmNotifyLic; :put ("D=" . [$cfmDays "1970-01-01"] . "," . [$cfmDays "2000-02-29"] . "," . [$cfmDays "2000-03-01"] . "," . [$cfmDays "2024-02-29 10:00:00"] . "," . [$cfmDays "2026-10-08"] . "," . [$cfmDays "oct/08/2026"]); :put ("L1=" . [$cfmNotifyLic now="2026-10-08" renew="2026-10-07 23:00:00" deadline="2026-11-18 00:00:00" warn=14]); :put ("L2=" . [$cfmNotifyLic now="2026-10-08" renew="2026-10-08 01:00:00" deadline="2026-11-18" warn=14]); :put ("L3=" . [$cfmNotifyLic now="2026-11-05" renew="2026-12-01" deadline="2026-11-18" warn=14]); :put ("L4=" . [$cfmNotifyLic now="2026-10-08" renew="" deadline="" warn=14])')
echo "$out" | grep -q "^D=0,11016,11017,19782,20734,-1$" && ok "\$cfmDays: Tage seit 1970 (Schaltjahre, Uhrzeit, unlesbar = -1)" || { bad "\$cfmDays"; echo "$out" | grep "^D="; }
echo "$out" | grep -q "^L1=$(txr NTF008 rn=2026-10-07)" && echo "$out" | grep -qx "L2=" && echo "$out" | grep -q "^L3=$(txr NTF009 r='' dl="2026-11-18" today="13")" && echo "$out" | grep -qx "L4=" && ok "Lizenz: überfällig, rechtzeitig, Ablauf in 13 Tagen, ohne Angaben" || { bad "Lizenzprüfung"; echo "$out" | grep "^L"; }
out=$(mgr '$cfmNotify test=yes')
echo "$out" | grep -q "$(txr NTF001)" && ok "ohne notify.url aus" || { bad "notify ohne URL"; echo "$out" | tail -2; }
mgr ':global e2eG [/file/get [/file/find name="cfm/work/global.rsc"] contents]; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG . ":set (\$cfmG->\"notify\"->\"url\") \"http://10.0.2.2:'"$NP"'/hook\"\n:set (\$cfmG->\"notify\"->\"site\") \"Labor\"\n")' >/dev/null
out=$(mgr ':global cfmCheck; :global e2eG; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG . ":set (\$cfmG->\"notify\") {\"url\"=\"ftp://x\";\"stale\"=\"bald\";\"tlsWarn\"=\"zwei Wochen\"}\n"); :foreach e in=([$cfmCheck]->"err") do={ :put ("ERR " . $e) }; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG . ":set (\$cfmG->\"notify\"->\"url\") \"http://10.0.2.2:'"$NP"'/hook\"\n:set (\$cfmG->\"notify\"->\"site\") \"Labor\"\n")')
echo "$out" | grep -q "ERR cfm-CHK193.*ftp://x" && echo "$out" | grep -q "ERR cfm-CHK194.*stale.*bald" && echo "$out" | grep -q "ERR cfm-CHK194.*tlsWarn" && ok "\$cfmCheck: notify-URL und Zeitangabe geprüft" || { bad "\$cfmCheck notify"; echo "$out" | tail -3; }
rv=$(mgr '$cfmRelease msg=" notify" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 || true; agentwait 1 "$rv" cm1 || true; agentwait 3 "$rv" cm2 || true
# 14e hat authorized_keys.netadmin aus work/ gelöscht: Die Datei darf nicht in dl/ liegen bleiben (DG4.4)
expect 2 '[:len [/file/find where name="cfm/dl/authorized_keys.netadmin"]] = 0 and [:len [/file/find where name="cfm/dl/roles/base.rsc"]] = 1' "sw1: gelöschte authorized_keys.netadmin auch aus dl/ entfernt (DS3.3, DG4.4)"
expect 2 '[:len [/file/find where name="cfm/dl/lib/base.sshkeys.rsc"]] = 0' "sw1: ohne authorized_keys.<user> auch kein Feature-Modul base.sshkeys (DG4.6)"
out=$(mgr '$cfmNotify test=yes; $cfmNotify ev="e2e" host="sw1" st="once" msg=("Pr\C3\BCfung \C3\A4\C3\B6\C3\BC \"x\"")')
echo "$out" | grep -q "$(txr "NTF005|NTF006" u="http://10.0.2.2:$NP/hook.*")" && nwait '"ev": "test"' && ok "Probemeldung zugestellt" || { bad "Probemeldung"; echo "$out" | tail -2; }
nwait '"ev": "e2e"' && grep '"ev": "e2e"' "$NL" | grep -q '"site": "Labor", "host": "sw1", "ev": "e2e", "state": "once", "msg": "Prüfung äöü \\"x\\"", "text": "Labor: sw1 - Prüfung äöü \\"x\\""' && grep '"ev": "e2e"' "$NL" | grep -q '"_ct": "application/json"' && ok "JSON mit Umlauten und Anführungszeichen, Content-Type application/json" || { bad "JSON der Meldung"; tail -1 "$NL"; }
grep '"ev": "test"' "$NL" | grep -q '"level": "info", "device": "cm1", "message": "Labor: '"$(txr NTF002)"'"' && grep '"ev": "e2e"' "$NL" | grep -q '"level": "warning", "device": "sw1"' && ok "level/device/message (Probe info, Gerät statt Absender)" || { bad "level/device/message"; grep '"ev": "test"' "$NL" | tail -1; }
# Umschaltbarer Port aus Home Assistant (DP1.4.1): API auch auf einem Gerät mit portSwitch (sw1 ist hier kein
# CAPsMAN, das ist cm1 nach der Übergangsregel), Passwort per Secret-Push, jeder Wechsel als Meldung an den Webhook
r 2 '/interface/eoip/add name=dock remote-address=127.0.0.2 tunnel-id=77 local-address=127.0.0.1' >/dev/null
mgr ':global e2eP15 [/file/get [/file/find name="cfm/work/hosts/sw1.rsc"] contents]; /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=($e2eP15 . ":set (\$cfmHost->\"ports\"->\"dock\") \"hybrid:20\"\n:set (\$cfmHost->\"portSwitch\") {\"dock\"={\"port\"=\"dock\";\"alt\"=\"access:40\"}}\n"); :global e2eG15 [/file/get [/file/find name="cfm/work/global.rsc"] contents]; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG15 . ":set (\$cfmG->\"capsmanApi\") {\"from\"={\"10.0.2.2/32\"};\"user\"=\"hatest\"}\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" portSwitch mit API" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && ok "sw1 hat v$rv (portSwitch, capsmanApi) angewendet" || { bad "sw1 Apply v$rv (portSwitch mit API)"; r 2 '/log/print where message~"^cfm-"' | tail -5; }
agentwait 1 "$rv" cm1 || true
expect 2 '![/ip/service/get [find name=api] disabled] and [:tostr [/ip/service/get [find name=api] available-from]] ~ "10.0.2.2" and [/user/get [find name=hatest] group] = "cfm-api" and [:len [/ip/firewall/filter/find where comment~"^cfm:capi" and dst-port="8728" and src-address~"10.0.2.2"]] = 1' "sw1 (portSwitch, kein CAPsMAN): API nur für capsmanApi.from, User hatest, Freigabe in local-input (DP1.4.1)"
expect 2 '[:len [/ip/firewall/filter/find where comment~"^cfm:fw:" and chain=forward and out-interface-list="Z-mgmt" and dst-port="8728" and src-address~"10.0.2.2"]] = 1' "sw1 (router): Forward-Freigabe zur API in die MGMT-Zone"
mgr '$cfmSecretPush host=sw1' >/dev/null
expect 2 '![/user/get [find name=hatest] disabled]' "sw1: API-User nach dem Secret-Push aktiv (portSwitch)"
r 2 '/system script run cfm-port-dock-alt' >/dev/null
nwait '"ev": "port"' && grep '"ev": "port"' "$NL" | grep -q '"site": "Labor", "host": "sw1", "ev": "port", "state": "alt", "msg": "'"$(txr XPS005 p=dock nm=dock s=alt)"'"' && grep '"ev": "port"' "$NL" | grep -q '"level": "info", "device": "sw1", "message": "Labor: sw1 - '"$(txr XPS005 p=dock nm=dock s=alt)"'", "key": "port:sw1:dock", "port": "dock", "interface": "dock"' && ok "Webhook-Meldung beim Umschalten (ev port, state alt, key port:sw1:dock)" || { bad "Webhook-Meldung des Ports"; grep '"ev": "port"' "$NL" | tail -1; r 2 '/log/print where message~"Port dock"' | tail -3; }
r 2 '/system script run cfm-port-dock-normal' >/dev/null
nwait '"ev": "port", "state": "normal"' && ok "Zurück auf normal ebenfalls gemeldet" || bad "Meldung normal fehlt"
mgr ':global e2eP15; :global e2eG15; /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=$e2eP15; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eG15; :set e2eP15; :set e2eG15' >/dev/null
rv=$(mgr '$cfmRelease msg=" ohne portSwitch/API" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && ok "sw1 hat v$rv (ohne portSwitch/API) angewendet" || bad "sw1 Apply v$rv (ohne portSwitch/API)"
agentwait 1 "$rv" cm1 || true
expect 2 '[/ip/service/get [find name=api] disabled] and [:len [/user/find where name=hatest]] = 0 and [:len [/ip/firewall/filter/find where comment~"^cfm:capi"]] = 0 and [:len [/system/script/find where name~"^cfm-port-"]] = 0' "sw1: ohne portSwitch und capsmanApi API, User, Freigabe und Skripte weg"
r 2 '/interface/eoip/remove [find name=dock]' >/dev/null
# Umlaute oben als Bytes (\C3\BC): die Konsole verwirft Mehrbyte-Zeichen aus der ssh-Befehlszeile
# Zustände von sw1 im gesammelten Status vortäuschen: silent (kein Status), Apply-Fehler, WLAN lokal, Update fehlgeschlagen
setst() { mgr ':global cfmJson; :global cfmWrite; :global cfmRead; :global cfmNow; :global e2eS; :if ([:typeof $e2eS] != "str") do={ :set e2eS [$cfmRead "cfm/state/sw1/status.dat"] }; :local s [$cfmJson "cfm/state/sw1/status.dat"]; :set ($s->"seen") ([$cfmNow] - 3600); :set ($s->"res") "failed e2e"; :set ($s->"wfb") 1; :set ($s->"upg") "'"$(tx APL057 tv=7.0.0)"'"; $cfmWrite "cfm/state/sw1/status.dat" [:serialize to=json $s]; :global cfmNotifyTick; :put ("NT=" . [$cfmNotifyTick])'; }
rest() { mgr ':global cfmWrite; :global e2eS; $cfmWrite "cfm/state/sw1/status.dat" $e2eS; :set e2eS; :global cfmNotifyTick; :put ("NT=" . [$cfmNotifyTick])'; }
# Zählungen nur für sw1: ros meldet seit TODO 64 auch "on" (host leer)
ON='"host": "sw1", "ev": "[a-z]*", "state": "on"'; OFF='"host": "sw1", "ev": "[a-z]*", "state": "off"'
setst >/dev/null
nwait "$ON" 4 && for e in silent apply wlan update; do grep -q "\"host\": \"sw1\", \"ev\": \"$e\", \"state\": \"on\"" "$NL" || bad "keine Meldung $e"; done && ok "vier Meldungen beim Eintreten (silent, apply, wlan, update)" || { bad "Meldungen beim Eintreten: $(grep -c "$ON" "$NL")"; grep "$ON" "$NL" | cut -c1-160; }
grep '"ev": "apply", "state": "on"' "$NL" | grep -q '"level": "error"' && grep '"ev": "silent", "state": "on"' "$NL" | grep -q '"level": "error"' && grep '"ev": "wlan", "state": "on"' "$NL" | grep -q '"level": "warning"' && grep '"ev": "update", "state": "on"' "$NL" | grep -q '"level": "action"' && ok "level: apply/stumm error, wlan warning, update action" || bad "level beim Eintreten: $(grep '"state": "on"' "$NL" | grep -o '"ev": "[a-z]*".*"level": "[a-z]*"' | sed 's/"state.*"level"/ level/' | tr '\n' ' ')"
grep '"ev": "apply", "state": "on"' "$NL" | grep -q '"msg": "'"$(txr NTF092 p='failed e2e')"'"' && grep '"ev": "silent", "state": "on"' "$NL" | grep -q '"msg": "'"$(txr NTF015 sn='6[0-9]')"'"' && ok "Texte: Apply-Fehler, silent seit 60 min" || bad "Meldungstexte: $(grep '"state": "on"' "$NL" | cut -c1-200 | head -2)"
setst >/dev/null; sleep 2
[ "$(grep -c "$ON" "$NL")" = 4 ] && ok "kein zweites Mal, solange der Zustand bleibt" || bad "Wiederholung: $(grep -c "$ON" "$NL") Meldungen"
rest >/dev/null
nwait "$OFF" 4 && grep '"ev": "apply", "state": "off"' "$NL" | grep -q '"msg": "'"$(txr NTF096 m="$(txr NTF092 p='failed e2e')")"'"' && ok "vier Meldungen \"wieder ok\"" || { bad "Meldungen wieder ok: $(grep -c "$OFF" "$NL")"; }
[ "$(grep "$OFF" "$NL" | grep -c '"level": "warning"')" = 4 ] && ok "\"wieder ok\" mit level warning" || bad "level von wieder ok"
# TLS (TODO 25, DS3.6.1): Ablauf in weniger als tlsWarn (14 Tage), Fehler des Agents; ohne Zertifikat (d -1) still
tlsst() { mgr ':global cfmJson; :global cfmWrite; :global cfmRead; :global e2eS; :if ([:typeof $e2eS] != "str") do={ :set e2eS [$cfmRead "cfm/state/sw1/status.dat"] }; :local s [$cfmJson "cfm/state/sw1/status.dat"]; :set ($s->"tls") {"cn"="sw1.e2e.example";"d"='"$1"';"st"="'"$2"'";"e"="'"$3"'"}; $cfmWrite "cfm/state/sw1/status.dat" [:serialize to=json $s]; :global cfmNotifyTick; :put ("NT=" . [$cfmNotifyTick])'; }
tlsst 20 ok "" >/dev/null; sleep 2
! grep -q '"ev": "tls"' "$NL" && ok "TLS: 20 Tage Rest - keine Meldung" || bad "TLS-Meldung bei 20 Tagen"
tlsst 5 csr "" >/dev/null
nwait '"ev": "tls", "state": "on"' && grep '"ev": "tls", "state": "on"' "$NL" | grep -q '"msg": "'"$(txr NTF020 cn=sw1.e2e.example tt="$(txr NTF018 td=5)")"'".*"level": "warning".*"key": "tls:sw1"' && ok "TLS: Ablauf in 5 Tagen gemeldet (ev tls, key tls:sw1)" || { bad "TLS-Ablauf nicht gemeldet"; grep '"ev": "tls"' "$NL" | tail -1 | cut -c1-250; }
tlsst -1 csr "" >/dev/null
nwait '"ev": "tls", "state": "off"' && ok "TLS: ohne Zertifikat (d -1) keine offene Meldung, wieder ok" || bad "TLS off fehlt"
tlsst 60 err "CSR: e2e" >/dev/null
nwait '"ev": "tls", "state": "on"' 2 && grep '"ev": "tls", "state": "on"' "$NL" | tail -1 | grep -q '"msg": "'"$(txr NTF091 te='CSR: e2e')"'"' && ok "TLS: Fehler des Agents gemeldet" || { bad "TLS-Fehler nicht gemeldet"; grep '"ev": "tls"' "$NL" | tail -1 | cut -c1-250; }
rest >/dev/null; nwait '"ev": "tls", "state": "off"' 2 && ok "TLS: nach dem Fehler wieder ok" || bad "TLS off nach Fehler fehlt"
# neue RouterOS-Version (level action): echte Abfrage bei MikroTik (Internet über ether1 aus Schritt 13),
# dann mit vorgetäuschter Version; je Version nur einmal, auch wenn erneut gefragt wird
mgr ':global cfmRosLatest; :put ("RL=" . [$cfmRosLatest])' | grep -qE '^RL=7\.[0-9]+' && ok "neueste RouterOS-Version bei MikroTik abgefragt" || bad "NEWESTa7 nicht abrufbar: $(mgr ':global cfmRosLatest; :put ("RL=" . [$cfmRosLatest])' | tail -1)"
rost() { mgr ':global cfmJson; :global cfmWrite; :local j [$cfmJson "cfm/meta/notify.dat"]; :set ($j->"rost") 0; $cfmWrite "cfm/meta/notify.dat" [:serialize to=json $j]; :global cfmRosFake "'"${1:-7.99.1}"'"; :global cfmNotifyTick; :put ("NT=" . [$cfmNotifyTick]); :set cfmRosFake'; }
rost >/dev/null
nwait 'RouterOS 7.99.1' && grep 'RouterOS 7.99.1' "$NL" | grep -q '"state": "on", "msg": "'"$(txr NTF095 nv=7.99.1 ch=stable old='.*sw1=7\.[0-9.]*.*')"'.*"level": "action".*"key": "ros:7.99.1", "ver": "7.99.1"' && ok "neue Version gemeldet (on, level action, ältere Geräte genannt, key ros:7.99.1, ver)" || { bad "Meldung neue Version"; grep '"ev": "ros"' "$NL" | tail -1 | cut -c1-250; }
rost >/dev/null; sleep 2
[ "$(grep -c 'RouterOS 7.99.1' "$NL")" = 1 ] && ok "dieselbe Version kein zweites Mal" || bad "Version mehrfach gemeldet: $(grep -c 'RouterOS 7.99.1' "$NL")"
expect 1 '[:len ([:deserialize from=json [/file/get cfm/meta/notify.dat contents]]->"act")] = 0' "notify.dat: keine offenen Zustände"
# ros als Zustand (TODO 64): offen in roso; neuere Version schließt die alte (überholt) vor dem neuen "on";
# sind alle Geräte aktuell, "off" in jedem Tick; Übergang: ohne roso gilt die zuletzt gemeldete als offen
grep '"ev": "apply", "state": "on"' "$NL" | grep -q '"key": "apply:sw1"' && grep '"ev": "test"' "$NL" | grep -q '"key": "test:"' && ok "key <ev>:<host> an allen Meldungen (TODO 64)" || bad "key fehlt: $(grep '"ev": "apply", "state": "on"' "$NL" | head -1 | cut -c1-200)"
expect 1 '[:tostr ([:deserialize from=json [/file/get cfm/meta/notify.dat contents]]->"roso")] = "v7.99.1"' "notify.dat: roso v7.99.1 offen"
rost 7.99.2 >/dev/null
nwait 'RouterOS 7.99.2 (stable)' && grep -n '"ev": "ros"' "$NL" | grep -A1 "\"msg\": \"$(txr NTF094 ov=7.99.1 nv=7.99.2)\"" | grep -q '"state": "on", "msg": "'"$(txr NTF095 nv=7.99.2)" && grep "$(txr NTF094 nv=7.99.2)" "$NL" | grep -q '"state": "off".*"key": "ros:7.99.1", "ver": "7.99.1"' && ok "neuere Version: erst off für 7.99.1 (überholt), dann on für 7.99.2" || { bad "überholte Version"; grep '"ev": "ros"' "$NL" | tail -3 | cut -c1-200; }
mgr ':global cfmJson; :global cfmWrite; :local j [$cfmJson "cfm/meta/notify.dat"]; :set ($j->"roso") "v7.0"; :set ($j->"rosv") "v7.0"; $cfmWrite "cfm/meta/notify.dat" [:serialize to=json $j]; :global cfmNotifyTick; :put ("NT=" . [$cfmNotifyTick])' >/dev/null
nwait "$(txr NTF093 ov=7.0)" && grep "$(txr NTF093 ov='7.0')" "$NL" | grep -q '"state": "off".*"key": "ros:7.0", "ver": "7.0"' && ok "alle Geräte aktuell: off mit key ros:7.0 im nächsten Tick" || { bad "off für erledigte Version"; grep '"ev": "ros"' "$NL" | tail -2 | cut -c1-200; }
expect 1 '[:tostr ([:deserialize from=json [/file/get cfm/meta/notify.dat contents]]->"roso")] = ""' "notify.dat: roso danach leer"
mgr ':global cfmJson; :global cfmWrite; :local j [$cfmJson "cfm/meta/notify.dat"]; :set ($j->"roso"); :set ($j->"rosv") "v7.1"; $cfmWrite "cfm/meta/notify.dat" [:serialize to=json $j]; :global cfmNotifyTick; :put ("NT=" . [$cfmNotifyTick])' >/dev/null
nwait "$(txr NTF093 ov=7.1)" && ok "Übergang vom Stand vor TODO 64: zuletzt gemeldete Version (rosv) gilt als offen, off" || { bad "Übergang rosv -> roso"; grep '"ev": "ros"' "$NL" | tail -2 | cut -c1-200; }
n1=$(grep -c '"ev": "ros"' "$NL"); mgr ':global cfmNotifyTick; :put ("NT=" . [$cfmNotifyTick])' >/dev/null; sleep 2
[ "$(grep -c '"ev": "ros"' "$NL")" = "$n1" ] && ok "danach keine weitere ros-Meldung" || bad "weitere ros-Meldung: $(grep '"ev": "ros"' "$NL" | tail -1 | cut -c1-160)"
# später aufgenommenes Gerät mit älterer Version (TODO 64): zuletzt gesehene Version 7.99.3 ohne offene Meldung,
# Geräte älter -> "on" im nächsten Tick, ohne upgrade.mikrotik.com; danach wieder auf 7.1 (alle aktuell)
mgr ':global cfmJson; :global cfmWrite; :local j [$cfmJson "cfm/meta/notify.dat"]; :set ($j->"roso") ""; :set ($j->"rosv") "v7.99.3"; $cfmWrite "cfm/meta/notify.dat" [:serialize to=json $j]; :global cfmNotifyTick; :put ("NT=" . [$cfmNotifyTick])' >/dev/null
nwait 'RouterOS 7.99.3 (stable)' && grep 'RouterOS 7.99.3' "$NL" | grep -q '"state": "on", "msg": "'"$(txr NTF095 nv=7.99.3 ch=stable)"'.*"key": "ros:7.99.3"' && ok "älteres Gerät nach dem off: Meldung wieder offen (TODO 64)" || { bad "keine erneute ros-Meldung"; grep '"ev": "ros"' "$NL" | tail -1 | cut -c1-200; }
expect 1 '[:tostr ([:deserialize from=json [/file/get cfm/meta/notify.dat contents]]->"roso")] = "v7.99.3"' "notify.dat: roso v7.99.3 wieder offen"
mgr ':global cfmJson; :global cfmWrite; :local j [$cfmJson "cfm/meta/notify.dat"]; :set ($j->"roso") ""; :set ($j->"rosv") "v7.1"; $cfmWrite "cfm/meta/notify.dat" [:serialize to=json $j]' >/dev/null
# Empfänger weg: nichts gilt als gemeldet, der nächste Tick holt es nach
kill $npid 2>/dev/null; wait $npid 2>/dev/null; n0=$(grep -c . "$NL")
setst >/dev/null
expect 1 '[:len [/log/find where message~"^cfm-NTF003 "]] >= 1 and [:len ([:deserialize from=json [/file/get cfm/meta/notify.dat contents]]->"act")] = 0' "Empfänger aus: Warnung im Log, nichts als gemeldet vermerkt"
sink; setst >/dev/null
nwait "$ON" 8 && ok "Empfänger zurück: Meldungen nachgeholt" || bad "nicht nachgeholt: $(grep -c "$ON" "$NL")"
rest >/dev/null; nwait "$OFF" 8 || bad "wieder ok nach dem Nachholen fehlt"
# Backup überwacht den Primary (ev primary, level error): auf cm2 als User cfm, letzter Spiegel-Abruf bzw.
# Uhr künstlich versetzt; der echte Tick von cm2 kann dazwischen funken, deshalb nur auf Inhalte prüfen
bk() { mgr ':global cfmExec; :local r [$cfmExec ip=192.168.10.3 cmd=("/system script run cfm-mgr; :global cfmMirLast; :set cfmMirLast ([:tonsec [:timestamp]] / 1000000000 + '"$1"'); :global cfmNotifyBackupTick; :put (\"NB=\" . [\$cfmNotifyBackupTick skew='"$2"'])")]; :put ($r->"output")' | grep -o 'NB=[0-9]*'; }
mirror | grep -q MIR=true || bad "Spiegel auf cm2 vor der Primary-Überwachung"   # cm2 braucht das Release mit notify
# Den echten Tick von cm2 währenddessen anhalten: Er setzt cfmMirLast per Spiegel-Abruf neu und schreibt dieselbe
# Zustandsdatei - lief er zwischen zwei bk-Aufrufen, blieb die Entwarnung aus (Labor 2026-11-04)
r 3 '/system/scheduler/disable [find name="cfm-mgr-tick"]' >/dev/null
for _ in $(seq 1 40); do r 3 ':put [:len [/system/script/job/find where script="cfm-mgr-tick"]]' | tail -1 | grep -qx 0 && break; sleep 3; done
bk -7200 0 >/dev/null
nwait '"ev": "primary", "state": "on"' && grep '"ev": "primary", "state": "on"' "$NL" | grep -q '"host": "cm1".*"msg": "'"$(txr NTF011 mirLast=120)"'.*"level": "error", "device": "cm1"' && ok "Backup: Primary per SFTP nicht erreichbar gemeldet (error)" || { bad "Meldung Primary nicht erreichbar"; grep '"ev": "primary' "$NL" | tail -2 | cut -c1-220; }
bk 3600 3600 >/dev/null
nwait '"ev": "primary-tick", "state": "on"' && grep '"ev": "primary-tick", "state": "on"' "$NL" | grep -q '"msg": "'"$(txr NTF012 nw='[0-9]*')" && grep -q '"ev": "primary", "state": "off"' "$NL" && ok "Backup: Tick des Primary steht (Status zu alt), SFTP wieder ok" || { bad "Meldung Tick steht"; grep '"ev": "primary' "$NL" | tail -3 | cut -c1-220; }
bk 0 0 >/dev/null
nwait '"ev": "primary-tick", "state": "off"' && expect 3 '[:len ([:deserialize from=json [/file/get cfm/meta/notify-b.dat contents]]->"act")] = 0' "Backup: Tick wieder ok, keine offenen Zustände" || bad "Backup: Entwarnung Tick fehlt"
expect 1 '[:len [/file/find where name="cfm/meta/notify-b.dat"]] = 0' "Primary: keine Zustandsdatei des Backups"
r 3 '/system/scheduler/enable [find name="cfm-mgr-tick"]' >/dev/null
mgr ':global e2eG; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eG' >/dev/null

step "14g. SFTP-User auf dem Backup, Ernstfall, Schlüssel erneuern (DS2.5)"
fp() { r "$1" ":put [/user/ssh-keys/get [:pick [find where user=\"$2\"] 0] fingerprint]" | head -1; }
mirror | grep -q MIR=true && ok "Spiegel auf cm2 angestoßen" || bad "Spiegel auf cm2"
expect 3 '[:len [/user/find where name~"^cfmd-(cm1|sw1)\$" and group="cfm-dev" and comment~" k=" and disabled]] = 2 and [:len [/user/ssh-keys/find where user="cfmd-sw1"]] = 1 and [:len [/user/find where name="cfmd-cm2"]] = 0' "cm2: SFTP-User von cm1 und sw1 gesperrt, je ein Schlüssel, keiner für sich selbst"
[ "$(fp 3 cfmd-sw1)" = "$(fp 1 cfmd-sw1)" ] && ok "cm2: Schlüssel von sw1 wie auf dem Primary" || bad "cm2: Schlüssel von sw1 weicht ab"
# Unbeförderter Backup weist SSH der Geräte ab, bevor sie sich anmelden (DS2.5.1): kein "login failure" im Log
# des Backups. Liste aus dem gespiegelten Inventar - nach dem Spiegel oben einmal anwenden
applied cm2 || bad "cm2 Apply vor der SSH-Sperre: $(stat cm2 res)"
expect 3 '[:len [/ip/firewall/filter/find where comment~"^cfm:fwb" and action=reject and src-address-list="cfm-bkssh"]] = 1 and [:len [/ip/firewall/address-list/find where list="cfm-bkssh" and address="192.168.10.21"]] = 1 and [:len [/ip/firewall/address-list/find where list="cfm-bkssh" and (address="192.168.10.2" or address="192.168.10.3")]] = 0' "cm2: SSH-Sperre für Geräte (sw1 in cfm-bkssh, Manager nicht)"
expect 1 '[:len [/ip/firewall/filter/find where src-address-list="cfm-bkssh"]] = 0 and [:len [/ip/firewall/address-list/find where list="cfm-bkssh"]] = 0' "cm1 (Primary): keine SSH-Sperre"
lf0=$(r 3 ':put [:len [/log/find where message~"login failure"]]' | tail -1 | tr -dc 0-9)
r 2 ':onerror e in={ /tool/fetch url="sftp://192.168.10.3/cfm/live/index.dat" user=cfmd-sw1 dst-path=e2e-bk.txt as-value } do={ :put "ERR" }' >/dev/null
sleep 2
lf1=$(r 3 ':put [:len [/log/find where message~"login failure"]]' | tail -1 | tr -dc 0-9)
expect 3 '[/ip/firewall/filter/get [find where src-address-list="cfm-bkssh"] packets] > 0' "cm2: SSH von sw1 per TCP-Reset abgewiesen"
[ -n "$lf0" ] && [ "$lf0" = "$lf1" ] && ok "cm2: kein login failure für den Versuch von sw1" || bad "cm2: login failure im Log ($lf0 -> $lf1)"
r 2 '/file/remove [find where name="e2e-bk.txt"]' >/dev/null
# Ernstfall nach der Beförderung: $cfmDevUsersOn (Teil von $cfmPromoteManager) schaltet die User frei;
# sw1 erreicht cm1 per SFTP nicht mehr (eigene Verbindungen zu cm1:22 abgewiesen; der Push von cm1 und
# das Abholen des Status laufen als Verbindungen von cm1 weiter)
mgr ':global cfmExec; :local r [$cfmExec ip=192.168.10.3 cmd=("/system script run cfm-mgr; :global cfmDevUsersOn; :put [\$cfmDevUsersOn]")]; :put ($r->"output")' >/dev/null
expect 3 '[:len [/user/find where name~"^cfmd-(cm1|sw1|cm2)\$" and !disabled]] = 3' "cm2: \$cfmDevUsersOn schaltet die User frei und legt den eigenen an"
expect 3 '[:len [/ip/firewall/filter/find where src-address-list="cfm-bkssh"]] = 0' "cm2: \$cfmDevUsersOn hebt die SSH-Sperre sofort auf"
# Erst warten, bis kein Agent auf sw1 mehr läuft: ein Lauf, der vor der Testregel noch von cm1 geholt hat, meldete
# sonst mgr=.2 als neuen Status (Flake 7.12., Lauf r5)
for _ in $(seq 1 40); do r 2 ':put ([:len [/system/script/job/find where script="cfm-agent"]] + [:len [/system/scheduler/find where name~"^cfm-(apfollow|mgr-follow)"]])' | tail -1 | grep -qx 0 && break; sleep 3; done
r 2 '/ip/firewall/filter/add chain=output protocol=tcp dst-address=192.168.10.2 dst-port=22 action=reject reject-with=tcp-reset comment=e2e-dr' >/dev/null
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
for _ in $(seq 1 40); do [ "$(stat sw1 t)" != "$t0" ] && break; sleep 4; done
[ "$(stat sw1 mgr)" = 192.168.10.3 ] && [ "$(stat sw1 res)" = ok ] && ok "sw1 zieht vom Backup-Manager cm2 (res=ok)" || { bad "sw1 vom Backup: mgr=$(stat sw1 mgr) res=$(stat sw1 res)"; r 3 '/log/print where message~"login failure"' | tail -3; }
r 2 '/ip/firewall/filter/remove [find where comment=e2e-dr]' >/dev/null
expect 2 '[:len [/ip/firewall/filter/find where comment="e2e-dr"]] = 0' "sw1: Testregel entfernt"
# zurück zum unbeförderten Backup: eigenen User weg, der nächste Spiegel sperrt die übrigen wieder
r 3 '/user/remove [find where name="cfmd-cm2"]' >/dev/null
mirror >/dev/null
expect 3 '[:len [/user/find where name~"^cfmd-" and !disabled]] = 0 and [:len [/user/find where name="cfmd-cm2"]] = 0' "cm2: Spiegel sperrt die Geräte-User wieder"
# SFTP-Schlüssel eines Geräts erneuern
f0=$(fp 1 cfmd-sw1)
out=$(mgr '$cfmRekey host=sw1 sftp=yes')
echo "$out" | grep -q "$(txr ONB020 host="sw1")" && ok "Rekey SFTP sw1" || { bad "Rekey SFTP sw1"; echo "$out" | tail -3; }
f1=$(fp 1 cfmd-sw1)
[ -n "$f1" ] && [ "$f0" != "$f1" ] && expect 1 '[:len [/user/ssh-keys/find where user="cfmd-sw1"]] = 1' "cm1: cfmd-sw1 hat genau den neuen Schlüssel" || bad "cfmd-sw1 unverändert"
expect 2 '[:len [/user/ssh-keys/private/find where user=cfm]] = 1 and [:len [/file/find where name~"^cfm-rk"]] = 0' "sw1: ein privater Schlüssel, keine Dateien übrig"
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
for _ in $(seq 1 40); do [ "$(stat sw1 t)" != "$t0" ] && break; sleep 4; done
[ "$(stat sw1 t)" != "$t0" ] && [ "$(stat sw1 res)" = ok ] && [ "$(stat sw1 mgr)" = 192.168.10.2 ] && ok "sw1 zieht mit dem neuen Schlüssel vom Primary" || bad "sw1 nach Rekey SFTP: mgr=$(stat sw1 mgr) res=$(stat sw1 res)"
mirror >/dev/null
[ "$(fp 3 cfmd-sw1)" = "$f1" ] && expect 3 '[:len [/user/ssh-keys/find where user="cfmd-sw1"]] = 1' "cm2: neuer Schlüssel von sw1 nach dem Spiegel" || bad "cm2 hat den neuen Schlüssel von sw1 nicht"
# Manager-Schlüssel: ein aufgenommenes, aber unerreichbares Gerät bricht die Rotation ab
k2a=$(fp 2 cfm); n2a=$(r 2 ':put [:len [/user/ssh-keys/find where user=cfm]]' | head -1)
mgr ':global cfmVaultSet; $cfmVaultSet "mac.SERIAL-PH2" "x"; $cfmRegister name=ph2 serial=SERIAL-PH2 ip=192.168.10.97 role=switch ring=0' >/dev/null
out=$(mgr '$cfmRekey host=cm2 sftp=yes')
echo "$out" | grep -q "$(txr ONB015 host="cm2" miss=" ph2")" && ok "Rotation cm2 abgebrochen (ph2 unerreichbar)" || { bad "Abbruch der Rotation"; echo "$out" | tail -3; }
[ "$(r 2 ':put [:len [/user/ssh-keys/find where user=cfm]]' | head -1)" = "$n2a" ] && ok "sw1: Trust-Keys wie vorher ($n2a)" || bad "sw1: Trust-Keys nach dem Abbruch: $(r 2 ':put [:len [/user/ssh-keys/find where user=cfm]]' | head -1)"
mirror | grep -q MIR=true && ok "cm2 spiegelt nach dem Abbruch weiter (alter Schlüssel)" || bad "cm2 spiegelt nach dem Abbruch nicht"
mgr ':global cfmInvLoad; :global cfmInvSave; :local i [$cfmInvLoad]; :set ($i->"ph2"); $cfmInvSave $i; /ppp/secret/remove [find where name="cfm:mac.SERIAL-PH2"]' >/dev/null
# Backup-Manager cm2: zweiphasig. Läuft auf cm2 gerade der Agent (oder steht cfm-watchdog), lehnt der Rekey
# bewusst ab (busy) - vorher warten, bei busy einmal nach Pause wiederholen (vereinzelter Fehlschlag, TODO)
idle3() { for _ in $(seq 1 60); do [ "$(r 3 ':put ([:len [/system/scheduler/find where name="cfm-watchdog"]] + [:len [/system/script/job/find where script="cfm-agent"]])' | tail -1 | tr -dc 0-9)" = 0 ] && return 0; sleep 5; done; return 1; }
# TODO 71: RouterOS protokolliert /file/add|set contents= samt Inhalt (system,info, mit Syslog übers Netz) -
# privater Schlüssel (Rekey) und Release-Archiv dürfen dort nie stehen. system,info bis nach dem Release
# unten zusätzlich ins RAM-Log von cm1/cm2 (ohne comment - Eigenheit von logging/add -, erkennbar am prefix)
for v in 1 3; do r $v '/system/logging/add topics=system,info action=memory prefix=e2e71' >/dev/null; done
c0=$(fp 1 cfmd-cm2)
idle3
out=$(mgr '$cfmRekey host=cm2 sftp=yes')
echo "$out" | grep -q "$(txr 'ONB012|SEC024')" && { echo "  (Rekey cm2: gerade nicht möglich, neuer Versuch)"; sleep 10; idle3; out=$(mgr '$cfmRekey host=cm2 sftp=yes'); }
echo "$out" | grep -q "$(txr ONB018 host="cm2" tc="3")" && echo "$out" | grep -q "$(txr ONB020 host="cm2")" && ok "Rekey SFTP cm2 (Manager, zweiphasig)" || { bad "Rekey SFTP cm2"; echo "$out" | tail -4; }
c1=$(fp 1 cfmd-cm2)
[ -n "$c1" ] && [ "$c0" != "$c1" ] && ok "cm1: cfmd-cm2 mit neuem Schlüssel" || bad "cfmd-cm2 unverändert"
expect 2 '[:len [/user/ssh-keys/find where user=cfm]] = 2 and [:len [/user/ssh-keys/find where user=cfm and fingerprint="'"$c1"'"]] = 1' "sw1: Trust-Keys cm1 + neuer cm2, alter weg"
expect 3 '[:len [/user/ssh-keys/private/find where user=cfm]] = 1 and [:len [/file/find where name~"^cfm-rk"]] = 0' "cm2: ein privater Schlüssel für cfm, keine Schlüsseldateien"
mirror | grep -q MIR=true && ok "cm2 spiegelt mit dem neuen Schlüssel" || bad "cm2 spiegelt nach der Rotation nicht"
t0=$(stat cm2 t); mgr '$cfmPush host=cm2 force=yes' >/dev/null
# fällt der Lauf in den eigenen Spiegel-Sync, dauert er gut 3 min (DM3.2)
for _ in $(seq 1 75); do [ "$(stat cm2 t)" != "$t0" ] && break; sleep 4; done
[ "$(stat cm2 t)" != "$t0" ] && [ "$(stat cm2 res)" = ok ] && ok "cm2: Agent zieht mit dem neuen Schlüssel" || bad "cm2 nach Rekey SFTP: $(stat cm2 res)"
# Primary cm1 selbst: danach muss jeder Push mit dem neuen Schlüssel gehen (Schritt 15: auch als netadmin)
p0=$(fp 1 cfmd-cm1)
out=$(mgr '$cfmBootstrap; $cfmRekey host=cm1 sftp=yes')
echo "$out" | grep -q "$(txr ONB018 host="cm1" tc="3")" && ok "Rekey SFTP cm1 (Primary)" || { bad "Rekey SFTP cm1"; echo "$out" | tail -4; }
p1=$(fp 1 cfmd-cm1)
[ -n "$p1" ] && [ "$p0" != "$p1" ] && expect 2 '[:len [/user/ssh-keys/find where user=cfm]] = 2 and [:len [/user/ssh-keys/find where user=cfm and fingerprint="'"$p1"'"]] = 1 and [:len [/user/ssh-keys/find where user=cfm and fingerprint="'"$p0"'"]] = 0' "sw1: neuer Schlüssel von cm1, alter weg" || bad "cfmd-cm1 unverändert"
expect 1 '[:len [/user/ssh-keys/private/find where user=netadmin]] = 1 and [:len [/user/ssh-keys/private/find where user=cfm]] = 1' "cm1: netadmin und cfm je ein privater Schlüssel"
expect 1 '[:typeof [:find [/file/get cfm/cfm-bootstrap.rsc contents] [:pick [/file/get cfm/meta/keys/cm1.pem contents] 27 70]]] = "num"' "cm1: Bootstrap-Datei mit dem neuen Schlüssel"
for h in sw1 cm1; do
  t0=$(stat $h t); mgr "\$cfmPush host=$h force=yes" >/dev/null
  for _ in $(seq 1 40); do [ "$(stat $h t)" != "$t0" ] && break; sleep 4; done
  [ "$(stat $h t)" != "$t0" ] && [ "$(stat $h res)" = ok ] && ok "$h: Push und Apply nach der Rotation von cm1" || bad "$h nach Rekey cm1: $(stat $h res)"
done
mirror | grep -q MIR=true && ok "cm2 spiegelt nach der Rotation von cm1" || bad "cm2 spiegelt nach der Rotation von cm1 nicht"
kill $npid 2>/dev/null

step "14h. Manifest-Regeln je Version (DG2.5)"
# Eine Regel, die nur die neue Version kennt: Ring 0 bekommt sie mit dem Release, Ring 2 erst mit dem
# Aufstieg - auch wenn $cfmPromote in einer neuen Sitzung mit dem installierten (älteren) Code läuft
mfhas() { # mfhas <host> <text>: true/false, ob das Manifest des Hosts den Text enthält
  mgr ':local r "kein Manifest"; :foreach f in=[/file/find where name~"^cfm/live/m/.*\\.mf\$"] do={ :local c [/file/get $f contents]; :local j [:deserialize from=json [:pick $c 0 [:find $c "\n# mac="]]]; :if (($j->"name") = "'"$1"'") do={ :set r ([:typeof [:find $c "'"$2"'"]] = "num") } }; :put ("MF=" . $r)' | sed -n 's/^MF=//p' | head -1; }
built "$ROOT/cfm/work/lib/mgr-mf.rsc" | sed 's|^  :return \$want$|  :set ($want->[:len $want]) ({"e2e-mark.txt";0;0})\n  :return $want|' > "$LAB/mgr-mf-e2e.rsc"
echo "DG2.5" > "$LAB/e2e-mark.txt"
printf 'put %s cfm/work/lib/mgr-mf.rsc\nput %s cfm/work/e2e-mark.txt\n' "$LAB/mgr-mf-e2e.rsc" "$LAB/e2e-mark.txt" | put 1
rv=$(mgr '$cfmRelease msg=" e2e DG2.5"' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
[ -n "$rv" ] && ok "Release v$rv mit einer Regel nur in dieser Version" || bad "Release mit neuer Regel"
for v in 1 3; do
  h=cm1; [ $v = 3 ] && h=cm2
  expect $v '[:len [/log/find where message~"PRIVATE KEY"]] = 0 and [:len [/log/find where message~"Reconciler-Bibliothek"]] = 0 and [:len [/log/find where message~"^e2e71"]] > 0' "$h: weder privater Schlüssel (Rekey) noch Archivinhalt (Release) im Log, system,info mitgeschrieben (TODO 71)"
  r $v '/system/logging/remove [find where prefix="e2e71"]' >/dev/null
done
a=$(mfhas sw1 e2e-mark); [ "$a" = true ] && ok "sw1 (Ring 0): Manifest nach den Regeln von v$rv" || bad "sw1 (Ring 0): Regel der neuen Version fehlt ($a)"
a=$(mfhas cm1 e2e-mark); [ "$a" = false ] && ok "cm1 (Ring 2): Manifest nach den Regeln seiner Version" || bad "cm1 (Ring 2): Regel vor dem Aufstieg ($a)"
expect 1 '[:typeof [:find [/system/script/get cfm-mgr-mf source] "e2e-mark"]] = "nil"' "cm1: installierte Regeln noch ohne die neue"
mgr '$cfmPromote ring=1' >/dev/null; mgr '$cfmPromote ring=2' >/dev/null
a=$(mfhas cm1 e2e-mark); [ "$a" = true ] && ok "cm1 nach \$cfmPromote aus neuer Sitzung: Regel aus v$rv (nicht aus dem installierten Code)" || bad "cm1 nach \$cfmPromote: Regel fehlt ($a)"
a=$(mfhas sw1 e2e-mark); [ "$a" = true ] && ok "sw1: Regel bleibt beim Neubau durch \$cfmPromote" || bad "sw1 nach \$cfmPromote: Regel fehlt ($a)"
agentwait 2 "$rv" sw1 && expect 2 '[:len [/file/find where name="cfm/dl/e2e-mark.txt"]] = 1' "sw1: Datei der neuen Regel geladen" || bad "sw1 Apply v$rv: $(stat sw1 res)"
agentwait 1 "$rv" cm1 60 && expect 1 '[:typeof [:find [/system/script/get cfm-mgr-mf source] "e2e-mark"]] = "num"' "cm1: nach dem Apply die Regeln von v$rv installiert" || bad "cm1 Apply v$rv: $(stat cm1 res)"
built "$ROOT/cfm/work/lib/mgr-mf.rsc" > "$LAB/mgr-mf.rsc"; echo "put $LAB/mgr-mf.rsc cfm/work/lib/mgr-mf.rsc" | put 1
rv=$(mgr '/file/remove cfm/work/e2e-mark.txt; $cfmRelease all=yes msg=" e2e DG2.5 zurück"' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && expect 2 '[:len [/file/find where name="cfm/dl/e2e-mark.txt"]] = 0' "sw1: Datei nach dem Rückbau der Regel entfernt (DG4.4)" || bad "sw1 Apply v$rv: $(stat sw1 res)"
agentwait 1 "$rv" cm1 60 && [ "$(stat cm1 res)" = ok ] && ok "cm1 wieder auf den Regeln aus dem Seed (v$rv)" || bad "cm1 Apply v$rv: $(stat cm1 res)"

step "14i. Apply auf dem Manager parallel zu Manager-Befehlen (Sperre cfmApplyBusy)"
# Ohne Sperre importierte $cfmLoadData (fast jeder Manager-Befehl, der Tick) mitten im Apply von cm1
# global.rsc neu: cm1 verlor die Werte seines Hostfiles (adminUser keep, mgmtExtra), Labor 2026-10-11
for round in 1 2; do
  mgr ':global cfmAU; :set cfmAU "x"; $cfmPush host=cm1 force=yes' >/dev/null
  for i in $(seq 1 12); do mgr ':global cfmLoadData; $cfmLoadData' >/dev/null; done
  a=""; for _ in $(seq 1 30); do a=$(mgr ':global cfmAU; :put ("AU=" . $cfmAU)' | grep -o 'AU=.*'); [ "$a" != "AU=x" ] && break; sleep 3; done
  [ "$a" = "AU=keep" ] && ok "cm1: Hostfile gilt im ganzen Apply trotz paralleler Manager-Befehle (Runde $round)" || { bad "cm1: Apply mit parallelem \$cfmLoadData: '$a'"; break; }
done

step "14j. Manager-Befehl läuft schon, dann startet der Apply auf dem Manager (Sperre cfmMgrData)"
# Gegenrichtung zu 14i: $cfmCheck und $cfmShow importieren die Hostfiles aller Geräte in cfmHost, den
# ein laufender Apply liest. Ohne Sperre bekäme cm1 z.B. die Ports von sw1 (ether3 zu cm2 fiele aus
# der Bridge) oder stp="none" von cm2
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
  && ok "cm1: Apply während \$cfmCheck/\$cfmShow mit eigenem Hostfile ($b1)" \
  || { bad "cm1: Apply während \$cfmCheck/\$cfmShow: vorher '$b0', nachher '$b1', $a, res $(stat cm1 res)"; diag step14j; }
w=$(r 1 ':foreach i in=[/log/find where message~"^cfm-APL009 "] do={ :put [/log/get $i message] }' | tail -1)
[ -n "$w" ] && echo "    ($w)" || echo "    (Apply fiel in eine Lücke zwischen zwei Befehlen, dort ohne Wartezeit)"

step "14k. SNMPv3 und Syslog-Format für LibreNMS (TODO 54)"
out=$(mgr ':global e2eG14k [/file/get [/file/find name="cfm/work/global.rsc"] contents]; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG14k . ":set (\$cfmG->\"snmp\") {\"from\"={\"127.0.0.1\";\"10.0.2.2\"};\"auth\"=\"MD5\"}\n"); $cfmSecret key=snmp.auth value="kurz"; :global cfmCheck; :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; :foreach e in=($ck->"warn") do={ :put ("W " . $e) }')
echo "$out" | grep -q "ERR cfm-CHK200.*MD5" && echo "$out" | grep -q "ERR cfm-CHK202.*snmp.auth" && echo "$out" | grep -q "W cfm-CHK201 .*snmp.priv" && ok "Prüfung: snmp auth, Passwortlänge, fehlendes Passwort" || { bad "Prüfung snmp"; echo "$out" | grep -i snmp; }
# from mit 127.0.0.1: die Abfrage per /tool/snmp-get läuft auf dem Gerät selbst
mgr ':global e2eG14k; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG14k . ":set (\$cfmG->\"snmp\") {\"from\"={\"127.0.0.1\";\"10.0.2.2\"};\"auth\"=\"SHA512\";\"contact\"=\"lab@example.org\";\"location\"=\"Labor\"}\n"); $cfmSecret key=snmp.auth value="snmp-auth-lab1"; $cfmSecret key=snmp.priv value="snmp-priv-lab1"' >/dev/null
mgr ':local f [/file/find name="cfm/work/hosts/sw1.rsc"]; /file/set $f contents=([/file/get $f contents] . ":set (\$cfmHost->\"location\") \"Rack 1\"\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" SNMP" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && agentwait 1 "$rv" cm1 && ok "sw1 und cm1 haben v$rv (SNMP) angewendet" || bad "Apply v$rv (SNMP): sw1 $(stat sw1 res), cm1 $(stat cm1 res)"
expect 2 '[/snmp/get enabled] and [/snmp/get location] = "Rack 1" and [/snmp/get contact] = "lab@example.org" and [/snmp/community/get [find default] disabled]' "sw1: SNMP an, Ort aus dem Hostfile, public abgeschaltet"
expect 1 '[/snmp/get location] = "Labor"' "cm1: Ort aus global.rsc"
expect 1 '[:len [/file/find where name="cfm/dl/lib/base.snmp.rsc"]] = 1 and [:len [/file/find where name~"^cfm/dl/lib/router[.]"]] = 0' "cm1 (manager, kein router): keine Feature-Module der Rolle router (DG4.6)"
# upload-seed.sh lädt nur gebrauchte Module hoch: Fehlt eins, dessen Feature die Daten nutzen, stoppt $cfmCheck das Release
out=$(mgr '/file/remove [find name="cfm/work/lib/base.snmp.rsc"]; :delay 200ms; :global cfmCheck; :foreach e in=([$cfmCheck]->"err") do={ :put ("ERR " . $e) }')
echo "$out" | grep -q "ERR cfm-CHK216.*base.snmp.*global.rsc snmp" && ok "\$cfmCheck: fehlendes Feature-Modul base.snmp gemeldet (DG4.6)" || { bad "\$cfmCheck ohne Meldung zu base.snmp"; echo "$out" | grep ERR | head -3; }
built "$ROOT/cfm/work/lib/base.snmp.rsc" > "$LAB/base.snmp.rsc"; echo "put $LAB/base.snmp.rsc cfm/work/lib/base.snmp.rsc" | put 1
expect 2 '[/system/logging/action/get [find name="cfmremote"] remote-log-format] = "syslog"' "sw1: Syslog im RFC-Format (syslogFormat)"
# SHA256/384/512 kennt RouterOS erst ab 7.25 (Quirk): davor lässt base.snmp die Community weg und warnt (cfm-XSN002, TODO 115)
rv2=$(r 2 ':put [/system/resource/get version]' | tail -1 | cut -d' ' -f1 | tr -d '\r')
if [ "$(printf '%s\n' 7.25 "$rv2" | sort -V | head -1)" = 7.25 ]; then
expect 2 '[:len [/snmp/community/find where name="librenms" and comment~"^cfm:snmp:librenms" and security="private" and authentication-protocol="SHA512" and encryption-protocol="AES" and read-access and !write-access]] = 1 and [:tostr [/snmp/community/get [find name="librenms"] addresses]] = "127.0.0.1/32;10.0.2.2/32"' "sw1: Community librenms (authPriv SHA512/AES, nur lesend, nur from)"
mgr ':put ("SP=" . [$cfmSecretPush host=sw1])' | grep -q "SP=1" && ok "Secret-Push mit den SNMP-Passwörtern" || bad "Secret-Push SNMP"
q='/tool/snmp-get address=127.0.0.1 oid=1.3.6.1.2.1.1.6.0 version=3 community=librenms security=private authentication-protocol=SHA512 encryption-protocol=AES encryption-password=snmp-priv-lab1 authentication-password='
r 2 "${q}snmp-auth-lab1" | grep -q "Rack 1" && ! r 2 "${q}falsch-12345" | grep -q "Rack 1" && ok "sw1: SNMPv3-Abfrage mit den Passwörtern aus dem Vault, falsches Passwort abgewiesen" || bad "sw1: SNMPv3-Abfrage"
else
expect 2 '[:len [/snmp/community/find where name="librenms"]] = 0 and [:len [/log/find where message~"cfm-XSN002"]] > 0' "sw1 ($rv2 < 7.25): keine Community mit SHA512, Warnung cfm-XSN002"
fi
r 2 '/tool/snmp-get address=127.0.0.1 oid=1.3.6.1.2.1.1.6.0 version=2c community=public' | grep -q "Rack 1" && bad "sw1: public (v2c) antwortet noch" || ok "sw1: public (v2c) antwortet nicht"
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
for _ in $(seq 1 60); do [ "$(stat sw1 t)" != "$t0" ] && break; sleep 4; done
stat sw1 stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "SNMP idempotent" || bad "SNMP idempotent: $(stat sw1 stats)"

step "14l. DNS der Router aus dns.rsc (DN3.1): Upstream, Adliste, Ausnahme, Weiterleitung, Abfrage-Log; Selbstbedienung (DN3.2)"
# Adliste vom Host (QEMU: 10.0.2.2 = Host), Upstream der DNS der QEMU-Umgebung (10.0.2.3). Echte Namen,
# keine example.*: manche Resolver hinter dem Host sperren die (NXDOMAIN)
mkdir -p "$LAB/adlist"; printf '0.0.0.0 www.mikrotik.com\n0.0.0.0 www.wikipedia.org\n0.0.0.0 ads.debian.org\n0.0.0.0 www.heise.de\n' > "$LAB/adlist/lab-hosts.txt"
python3 -m http.server $((LABPORT + 91)) --bind 127.0.0.1 --directory "$LAB/adlist" > "$LAB/adlist.log" 2>&1 & apid=$!
out=$(mgr ':global e2eD14l [/file/get [/file/find name="cfm/work/dns.rsc"] contents]; :global cfmCheck; /file/set [/file/find name="cfm/work/dns.rsc"] contents=($e2eD14l . ":set cfmDns {\"servers\"={\"10.0.2.3\";\"x\"};\"cache\"=\"64X\";\"adlists\"={\"ftp://a\"};\"allow\"={\"kein name\"};\"forward\"={\"lab.example\"=\"y\"};\"log\"={\"memory\"=\"viel\";\"syslog\"=\"ja\"};\"servrs\"=1}\n"); :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; :foreach e in=($ck->"warn") do={ :put ("W " . $e) }')
n=0; for m in "ERR cfm-CHK100 .*servers: x " "ERR cfm-CHK101 .*cache 64X" "ERR cfm-CHK104 .*adlists: ftp://a" "ERR cfm-CHK105 .*allow: kein name" "ERR cfm-CHK107 .*forward lab.example: y" "ERR cfm-CHK108 .*log memory viel" "ERR cfm-CHK109 .*log syslog ja" "W cfm-CHK099 .*servrs"; do echo "$out" | grep -q "$m" && n=$((n+1)); done
[ $n = 8 ] && ok "Prüfung dns.rsc: Adressen, Größe, URL, Domainnamen, Log-Schalter, Tippfehler" || { bad "Prüfung dns.rsc ($n/8)"; echo "$out" | grep -i dns; }
mgr ':global e2eD14l; /file/set [/file/find name="cfm/work/dns.rsc"] contents=($e2eD14l . ":set cfmDns {\"servers\"={\"10.0.2.3\"};\"cache\"=\"16M\";\"adlists\"={\"http://10.0.2.2:'$((LABPORT + 91))'/lab-hosts.txt\"};\"allow\"={\"wikipedia.org\"};\"forward\"={\"debian.org\"=\"10.0.2.3\";\"tot.example\"={\"192.0.2.1\";\"192.0.2.2\"}};\"log\"={\"memory\"=500;\"syslog\"=\"yes\"}}\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" DNS" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && ok "sw1 hat v$rv (dns.rsc) angewendet" || bad "Apply v$rv (dns.rsc): sw1 $(stat sw1 res)"
expect 2 '[:len [/file/find where name="cfm/dl/lib/router.dns.rsc"]] = 1 and [:len [/file/find where name="cfm/dl/lib/router.dnsreq.rsc"]] = 1' "sw1 (router): Feature-Module router.dns und router.dnsreq im Manifest (DG4.6)"
mgr '$cfmShow host=sw1' | grep -q "$(txr SHW019 servers=10.0.2.3 adlists=1 allow=1), debian.org -> 10.0.2.3" && ok "\$cfmShow nennt die DNS-Einstellungen" || bad "\$cfmShow ohne DNS-Zeile"
expect 2 '[:tostr [/ip/dns/get servers]] = "10.0.2.3" and [/ip/dns/get cache-size] = 16384' "sw1: Upstream und Cache aus dns.rsc"
expect 2 '[:len [/ip/dns/adlist/find where comment~"^cfm:dnsal:" and url~"lab-hosts.txt"]] = 1 and [:len [/ip/dns/forwarders/find where name="cfm-upstream" and comment~"^cfm:dnsfw:"]] = 1' "sw1: Adliste und Forwarder cfm-upstream"
expect 2 '[/ip/dns/static/get [find where comment~"^cfm:dnsallow:wikipedia.org"] forward-to] = "cfm-upstream" and [/ip/dns/static/get [find where comment~"^cfm:dnsfwd:tot.example"] forward-to] = "192.0.2.1,192.0.2.2" and [/ip/dns/static/get [find where comment~"^cfm:dnsfwd:debian.org"] match-subdomain]' "sw1: Ausnahme und Weiterleitungen als FWD mit match-subdomain"
expect 2 '[:len [/system/logging/find where action="cfmdns"]] = 1 and [/system/logging/action/get [find name="cfmdns"] memory-lines] = 500 and [:len [/system/logging/find where action="cfmremote" and topics~"dns"]] = 1' "sw1: Abfrage-Log im RAM (500 Zeilen) und an den Syslog-Server"
for _ in $(seq 1 20); do r 2 ':put ("N=" . [/ip/dns/adlist/get [find where comment~"^cfm:dnsal:"] name-count])' | grep -q "N=4" && break; sleep 3; done
q() { r 1 ':onerror e in={ :put ("R=" . [:resolve domain-name="'"$1"'" server=192.168.10.21]) } do={ :put "R=err" }' | grep -o 'R=.*' | cut -d= -f2; }
a1=$(q www.mikrotik.com); a2=$(q www.wikipedia.org); a3=$(q www.debian.org); a4=$(q a.tot.example)
[ "$a1" = "0.0.0.0" ] && ok "Adliste sperrt www.mikrotik.com (0.0.0.0)" || bad "Adliste: www.mikrotik.com -> $a1"
[ -n "$a2" ] && [ "$a2" != "0.0.0.0" ] && [ "$a2" != err ] && ok "Ausnahme wikipedia.org hebt die Sperre für www.wikipedia.org auf ($a2)" || bad "Ausnahme: www.wikipedia.org -> $a2"
[ "$a3" != "0.0.0.0" ] && [ "$a3" != err ] && [ "$a4" = err ] && ok "Weiterleitung: debian.org über 10.0.2.3, tot.example an tote Server scheitert" || bad "Weiterleitung: www.debian.org -> $a3, a.tot.example -> $a4"
r 2 ':foreach i in=[/log/find where buffer=cfmdns] do={ :put [/log/get $i message] }' | grep -q "query from 192.168.10.2: .* www.mikrotik.com" && ok "Abfrage-Log nennt den Client (cm1) und den Namen" || bad "Abfrage-Log ohne Client-Zeile"
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
for _ in $(seq 1 60); do [ "$(stat sw1 t)" != "$t0" ] && break; sleep 4; done
stat sw1 stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "DNS idempotent" || bad "DNS idempotent: $(stat sw1 stats)"
# --- DNS-Selbstbedienung (DN3.2): als User dns von cm1 (192.168.10.2, Zone mgmt) per REST an sw1 ---
NP=$((LABPORT + 92)); NL="$LAB/notify-dns.log"; : > "$NL"; sink
mgr ':global e2eG14m [/file/get [/file/find name="cfm/work/global.rsc"] contents]; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG14m . ":set (\$cfmG->\"notify\"->\"url\") \"http://10.0.2.2:'"$NP"'/hook\"\n:set (\$cfmG->\"notify\"->\"site\") \"Labor\"\n")' >/dev/null
out=$(mgr ':global e2eD14m [/file/get [/file/find name="cfm/work/dns.rsc"] contents]; :global cfmCheck; /file/set [/file/find name="cfm/work/dns.rsc"] contents=($e2eD14m . ":set (\$cfmDns->\"self\") {\"zones\"={\"nope\"};\"deny\"={\"Kein Name\"};\"hours\"=0;\"user\"=\"netadmin\";\"x\"=1}\n"); :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; :foreach e in=($ck->"warn") do={ :put ("W " . $e) }; /file/set [/file/find name="cfm/work/dns.rsc"] contents=($e2eD14m . ":set (\$cfmDns->\"self\") {\"zones\"={\"mgmt\";\"lan\"};\"deny\"={\"mikrotik.com\"};\"hours\"=1}\n"); :set ck [$cfmCheck]; :foreach e in=($ck->"warn") do={ :put ("W " . $e) }')
n=0; for m in "ERR cfm-CHK113 .*nope" "ERR cfm-CHK114 .*Kein Name" "ERR cfm-CHK115 .*hours 0" "ERR cfm-CHK116 .*user netadmin" "W cfm-CHK111 .*self: .* x " "W cfm-CHK117 "; do echo "$out" | grep -q "$m" && n=$((n+1)); done
[ $n = 6 ] && ok "Prüfung self: Zonen, deny, hours, User, Tippfehler, Passwort fehlt" || { bad "Prüfung self ($n/6)"; echo "$out" | grep -i self; }
mgr '$cfmSecret key=user.dns value="Dns-Lab-2026"' >/dev/null
rv=$(mgr '$cfmRelease msg=" DNS-Selbstbedienung" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && ok "sw1 hat v$rv (self) angewendet" || bad "Apply v$rv (self): sw1 $(stat sw1 res)"
mgr ':put ("SP=" . [$cfmSecretPush host=sw1])' >/dev/null
# Secret-Push und Apply können sich überholen (Labor 17.11. einmal rot): bis 20 s nachsehen
ok14=no; for _ in 1 2 3 4 5; do r 2 ':put ([:tostr [/user/group/get [find name=cfm-dns] policy]] ~ "^read;api;rest-api" and ![/user/get [find name=dns] disabled] and [/system/script/get [find name=cfm-dnsreq] dont-require-permissions] and [/system/scheduler/get [find name=cfm-dnsreq] interval] = 1m)' | grep -q true && { ok14=yes; break; }; sleep 4; done
[ $ok14 = yes ] && ok "sw1: Gruppe cfm-dns, User dns (Secret-Push), Skript und Scheduler" || bad "sw1: Gruppe cfm-dns, User dns (Secret-Push), Skript und Scheduler"
expect 2 '![/ip/service/get [find name=www] disabled] and [:tostr [/ip/service/get [find name=www] available-from]] ~ "192.168.20.0/24" and [:len [/ip/firewall/filter/find where comment~"^cfm:fw" and in-interface-list="Z-lan" and dst-port="80"]] = 1' "sw1: WebFig/REST für self.zones (www, Firewall Z-lan)"
mgr '$cfmShow host=sw1' | grep -q "$(txr SHW022 zones="mgmt;lan" su="dns" sh="1" deny="1")" && ok "\$cfmShow nennt die Selbstbedienung" || bad "\$cfmShow ohne Selbstbedienung"
rq() { r 1 ':onerror e in={ :put ("B=" . ([/tool/fetch url="http://192.168.10.21/rest'"$1"'" user=dns password="Dns-Lab-2026" output=user as-value]->"data")) } do={ :put ("B=FEHLER " . $e) }' | sed -n 's/^B=//p'; }
rp() { r 1 ':onerror e in={ :put ("B=" . ([/tool/fetch url="http://192.168.10.21/rest'"$1"'" http-method=post http-header-field="Content-Type: application/json" http-data="'"$2"'" user=dns password="Dns-Lab-2026" output=user as-value]->"data")) } do={ :put ("B=FEHLER " . $e) }' | sed -n 's/^B=//p'; }
dreq() { rp /execute '{\"script\":\":log info \\\"cfm-dnsreq: '"$1"' 192.168.10.2\\\"; /system/script/run cfm-dnsreq\",\"as-string\":\"yes\"}'; }
q www.heise.de >/dev/null
rq '/log?buffer=cfmdns&.proplist=message' | grep -q 'query from 192.168.10.2: #[0-9]* www.heise.de' && rq '/user/active' | grep -q '"address":"192.168.10.2","group":"cfm-dns","name":"dns".*"via":"rest-api"' && ok "User dns liest das Abfrage-Log und seine eigene Adresse (REST)" || bad "User dns: Log/user/active per REST"
a=$(rp /ip/dns/static/add '{\"name\":\"x.example\",\"type\":\"FWD\",\"forward-to\":\"cfm-upstream\"}'); b=$(rp /password '{\"old-password\":\"Dns-Lab-2026\",\"new-password\":\"x1234567\",\"confirm-new-password\":\"x1234567\"}')
case "$a$b" in FEHLER*FEHLER*) ok "User dns darf nicht schreiben und sein Passwort nicht ändern";; *) bad "User dns schreibt: '$a' / '$b'";; esac
a1=$(q www.heise.de); dreq heise.de >/dev/null; a2=$(q www.heise.de)
[ "$a1" = "0.0.0.0" ] && [ -n "$a2" ] && [ "$a2" != "0.0.0.0" ] && [ "$a2" != err ] && ok "Anfrage heise.de schaltet www.heise.de sofort frei ($a1 -> $a2)" || bad "Freischaltung heise.de: $a1 -> $a2"
expect 2 '[/ip/dns/static/get [find where name="heise.de"] comment] ~ "^dnsui:tmp:[0-9]+ 192.168.10.2\$" and [/ip/dns/static/get [find where name="heise.de"] forward-to] = "cfm-upstream" and [/ip/dns/static/get [find where name="heise.de"] match-subdomain]' "FWD heise.de mit dnsui:tmp:<Ablauf> <IP>"
dreq www.mikrotik.com >/dev/null; dreq 'Kein_Name!' >/dev/null; dreq heise.de >/dev/null
expect 2 '[:len [/ip/dns/static/find where name="www.mikrotik.com"]] = 0 and [:len [/log/find where message~"^cfm-DNS010:denied:www.mikrotik.com:"]] = 1 and [:len [/log/find where message~"^cfm-DNS010:invalid:"]] = 1 and [:len [/log/find where message~"^cfm-DNS010:[a-z]+:heise.de:"]] = 2' "deny und ungültiger Name abgelehnt, jede Anfrage genau einmal bearbeitet"
r 2 '/system/script/run cfm-dnsreq' >/dev/null
expect 2 '[:len [/log/find where message~"^cfm-DNS010:"]] = 4' "zweiter Lauf (Scheduler) bearbeitet nichts doppelt"
nwait '"result": "allowed"' && grep '"result": "allowed"' "$NL" | grep -q '"site": "Labor", "host": "sw1", "ev": "dnsreq".*"domain": "heise.de", "client": "192.168.10.2"' && nwait '"result": "denied"' && nwait '"result": "extended"' && ! grep -q '"result": "invalid"' "$NL" && ok "Meldungen an notify.url: allowed, extended, denied (JSON wie DU4.1)" || { bad "Meldungen dnsreq"; tail -3 "$NL" | cut -c1-200; }
r 2 '/ip/dns/static/set [find where name="heise.de"] comment="dnsui:tmp:1 192.168.10.2"; /system/script/run cfm-dnsreq' >/dev/null
expect 2 '[:len [/ip/dns/static/find where name="heise.de"]] = 0' "abgelaufene Freischaltung entfernt"
dreq heise.de >/dev/null; r 2 '/ip/dns/static/set [find where name="heise.de"] comment="dnsui:perm 192.168.10.2 2026-10-31"' >/dev/null
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
for _ in $(seq 1 60); do [ "$(stat sw1 t)" != "$t0" ] && break; sleep 4; done
expect 2 '[:len [/ip/dns/static/find where name="heise.de" and comment~"^dnsui:perm"]] = 1 and [:len [/log/find where message~"dnsui:perm.* heise.de"]] > 0' "dnsui:perm bleibt beim Apply stehen, Warnung zur Übernahme nach allow"
stat sw1 stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "Selbstbedienung idempotent" || bad "Selbstbedienung idempotent: $(stat sw1 stats)"
# self entfernen: User, Gruppe, Skript, Scheduler, befristete Einträge und www gehen, dnsui:perm und der Forwarder bleiben
r 2 '/ip/dns/static/add name=tmp.example type=FWD forward-to=cfm-upstream comment="dnsui:tmp:9999999999 x"' >/dev/null
mgr ':global e2eG14m; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eG14m; :global e2eD14m; /file/set [/file/find name="cfm/work/dns.rsc"] contents=$e2eD14m' >/dev/null
rv=$(mgr '$cfmRelease msg=" ohne Selbstbedienung" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 || bad "sw1 Apply v$rv (ohne self): $(stat sw1 res)"
expect 2 '[:len [/user/find where name=dns]] = 0 and [:len [/user/group/find where name=cfm-dns]] = 0 and [:len [/system/script/find where name=cfm-dnsreq]] = 0 and [:len [/system/scheduler/find where name=cfm-dnsreq]] = 0 and [:len [/ip/dns/static/find where comment~"^dnsui:tmp:"]] = 0 and [:len [/ip/dns/static/find where comment~"^dnsui:perm"]] = 1 and [:len [/ip/dns/forwarders/find where name=cfm-upstream]] = 1 and [/ip/service/get [find name=www] disabled]' "sw1: ohne self User, Gruppe, Skript, Scheduler, befristete Einträge und www weg, dnsui:perm und Forwarder bleiben"
r 2 '/ip/dns/static/remove [find where comment~"^dnsui:"]' >/dev/null
kill $npid 2>/dev/null
mgr ':global e2eD14l; /file/set [/file/find name="cfm/work/dns.rsc"] contents=$e2eD14l' >/dev/null
rv=$(mgr '$cfmRelease msg=" ohne DNS" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 || bad "sw1 Apply v$rv (ohne dns.rsc): $(stat sw1 res)"
expect 2 '[:len [/ip/dns/adlist/find where comment~"^cfm:"]] = 0 and [:len [/ip/dns/forwarders/find where comment~"^cfm:"]] = 0 and [:len [/ip/dns/static/find where comment~"^cfm:dns(allow|fwd):"]] = 0 and [:len [/system/logging/action/find where name="cfmdns"]] = 0 and [:len [/system/logging/find where topics~"dns"]] = 0 and [:len [/system/logging/find where invalid]] = 0' "sw1: leere dns.rsc räumt Adliste, Forwarder, FWD-Einträge und Log-Regeln weg"
kill $apid 2>/dev/null

# syslog leer: Aktion und Einträge verschwinden, keine ungültigen Einträge bleiben (RouterOS lässt sie sonst stehen)
mgr ':local f [/file/find name="cfm/work/global.rsc"]; /file/set $f contents=([/file/get $f contents] . ":set (\$cfmG->\"syslog\") \"\"\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" ohne Syslog" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 || bad "sw1 Apply v$rv (ohne Syslog): $(stat sw1 res)"
expect 2 '[:len [/system/logging/action/find where name="cfmremote"]] = 0 and [:len [/system/logging/find where invalid]] = 0 and [:len [/system/logging/find where !default]] = 0' "sw1: syslog leer entfernt Aktion cfmremote und ihre Einträge"

step "14m. Freigaben nach Domain (DR2.8) und je Client (DR2.9)"
# "*.example.com:tcp/443" in der Liste iot-cloud: statischer DNS-Eintrag FWD mit address-list; ohne dns.rsc und mit
# WAN per DHCP (sw1) geht er an die dynamischen Server. Lease "sensor" in VLAN 30 mit allow {"*iot-cloud"}: Regeln nur
# für Adresse + MAC des Geräts, NAT per "*"
out=$(mgr ':global e2eG14m [/file/get [/file/find name="cfm/work/global.rsc"] contents]; :global e2eL14m [/file/get [/file/find name="cfm/work/leases.rsc"] contents]; :global cfmCheck; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG14m . ":set (\$cfmG->\"allow\"->\"iot-cloud\") {\"cloud.example.com\";\"203.0.113.10\";\"203.0.113.20:tcp/443,8883\";\"*.example.com:tcp/443\";\"a*b.example\"}\n"); /file/set [/file/find name="cfm/work/leases.rsc"] contents=($e2eL14m . ":set (\$cfmLeases->\"30\") {\"sensor\"={\"mac\"=\"02:00:00:00:00:ab\";\"ip\"=21;\"allow\"={\"*iot-cloud\";\"gibtsnicht\";\"iot-cloud@x\"}}}\n"); :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }')
echo "$out" | grep -q "ERR cfm-CHK137 .*allow iot-cloud: a\*b.example" && echo "$out" | grep -q "ERR cfm-CHK089 .*VLAN 30 sensor: allow gibtsnicht: .*gibtsnicht" && echo "$out" | grep -q "ERR cfm-CHK090.*leases.rsc: VLAN 30 sensor:.*iot-cloud@x" && ok "Prüfung: Domain nur als *.domain, Lease-allow mit fehlender Liste und falschem NAT-Kennzeichen" || { bad "Prüfung Domain/Lease-allow"; echo "$out" | grep ERR | head -5; }
mgr ':global e2eG14m; :global e2eL14m; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG14m . ":set (\$cfmG->\"allow\"->\"iot-cloud\") {\"cloud.example.com\";\"203.0.113.10\";\"203.0.113.20:tcp/443,8883\";\"*.example.com:tcp/443\"}\n"); /file/set [/file/find name="cfm/work/leases.rsc"] contents=($e2eL14m . ":set (\$cfmLeases->\"30\") {\"sensor\"={\"mac\"=\"02:00:00:00:00:ab\";\"ip\"=21;\"allow\"={\"*iot-cloud\"}}}\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" Domain/Lease-allow" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && [ "$(stat sw1 res)" = ok ] && ok "sw1 hat v$rv (Domain- und Lease-Freigabe) angewendet" || { bad "sw1 Apply v$rv: $(stat sw1 res)"; r 2 '/log/print where message~"^cfm-"' | tail -5; }
expect 2 '[:len [/ip/dns/static/find where name="example.com" and type="FWD" and match-subdomain and address-list="cfm-allow-iot-cloud-tcp443" and comment~"^cfm:dnsal:iot-cloud:"]] = 1 and [:len [/ip/dns/static/get [find where name="example.com" and type="FWD"] forward-to]] > 0 and [:tostr [/ip/dns/static/get [find where name="example.com" and type="FWD"] forward-to]] != "cfm-upstream"' "sw1: *.example.com als FWD mit match-subdomain und address-list, Ziel die dynamischen DNS-Server (WAN per DHCP)"
expect 2 '[:len [/ip/firewall/address-list/find where list="cfm-allow-iot-cloud-tcp443" and address="*.example.com"]] = 0 and [:tostr [/ip/dns/get address-list-extra-time]] = "00:30:00"' "sw1: kein Adresslisten-Eintrag *.example.com, address-list-extra-time 30 min"
# Auflösung über den Router füllt die Liste (das Labor hat Internet); Anfrage an die eigene VIP .30.1
r 2 ':onerror e in={ :put [:resolve domain-name="www.example.com" server=192.168.30.1] } do={ :put ("R=" . $e) }' | tail -1
for _ in $(seq 1 5); do r 2 ':put [:len [/ip/firewall/address-list/find where list="cfm-allow-iot-cloud-tcp443" and dynamic]]' | tail -1 | grep -qv '^0$' && break; sleep 2; done
expect 2 '[:len [/ip/firewall/address-list/find where list="cfm-allow-iot-cloud-tcp443" and dynamic]] > 0' "sw1: Antwort auf www.example.com steht dynamisch in cfm-allow-iot-cloud-tcp443"
expect 2 '[:len [/ip/firewall/filter/find where comment~"^cfm:fw" and chain=forward and src-address="192.168.30.21" and src-mac-address="02:00:00:00:00:AB" and dst-address-list="cfm-allow-iot-cloud" and action=accept]] = 1 and [:len [/ip/firewall/filter/find where comment~"^cfm:fw" and src-address="192.168.30.21" and dst-address-list="cfm-allow-iot-cloud-tcp443_8883" and protocol="tcp" and dst-port="443,8883"]] = 1 and [:len [/ip/firewall/filter/find where comment~"^cfm:fw" and src-address="192.168.30.21" and dst-address-list="cfm-allow-iot-cloud-tcp443" and dst-port="443"]] = 1' "sw1: Lease sensor: forward-Regeln je Adressliste mit Adresse + MAC (ohne Ports, tcp 443,8883, tcp 443)"
expect 2 '[:len [/ip/firewall/nat/find where comment~"^cfm:nat" and chain=srcnat and action=masquerade and src-address="192.168.30.21" and out-interface-list="WAN"]] = 3' "sw1: Lease sensor: masquerade je Adressliste (\"*iot-cloud\")"
mgr ':global e2eG14m; :global e2eL14m; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eG14m; /file/set [/file/find name="cfm/work/leases.rsc"] contents=$e2eL14m' >/dev/null
rv=$(mgr '$cfmRelease msg=" ohne Domain/Lease-allow" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 || bad "sw1 Apply v$rv (ohne Domain/Lease-allow): $(stat sw1 res)"
expect 2 '[:len [/ip/dns/static/find where comment~"^cfm:dnsal:"]] = 0 and [:len [/ip/firewall/filter/find where comment~"^cfm:fw" and src-address="192.168.30.21"]] = 0 and [:len [/ip/firewall/nat/find where src-address="192.168.30.21"]] = 0' "sw1: FWD-Eintrag und Client-Regeln wieder weg"

step "14n. Zertifikate (DS3.6): CSR vom Gerät, Signer (Test-CA) liest per SSH nur lesend, Manager holt und verteilt"
# Test-CA mit Zwischenzertifikat auf dem Host; der Signer (tools/cert-signer) liest die CSRs über den SSH-Forward von cm1
# (Quelle dort 10.0.2.2 = tls.from), legt die Zertifikate in $LAB/tls/out, ein HTTP-Dienst liefert sie (VMs: 10.0.2.2)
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
agentwait 2 "$rv" sw1 && agentwait 1 "$rv" cm1 && ok "sw1 und cm1 haben v$rv (tls) angewendet" || bad "Apply v$rv (tls): sw1 $(stat sw1 res), cm1 $(stat cm1 res)"
expect 2 '[:len [/file/find where name="cfm/out/tls.csr"]] = 1 and [:len [/file/find where name="cfm/tls.key"]] = 1 and [:len [/certificate/find where name="cfm-tls-req"]] = 0 and [:len [/file/find where name~"^certificate-request"]] = 0' "sw1: Schlüssel und CSR erzeugt, Vorlage und Rohdateien weg"
expect 2 '[/ip/service/get [find name="www-ssl" and !dynamic] disabled] = false and [:tostr [/ip/service/get [find name="www-ssl" and !dynamic] certificate]] = "none"' "sw1: www-ssl an, ohne Zertifikat (certificate=none)"
expect 1 '[:len [/user/find where name="cfm-cert" and group="cfm-cert" and !disabled]] = 1 and [/user/group/get [find name="cfm-cert"] policy] ~ "ssh" and !([/user/group/get [find name="cfm-cert"] policy] ~ "(^|,)(write|ftp)") and [:len [/user/ssh-keys/find where user="cfm-cert"]] = 1 and [:len [/system/script/find where name="cfm-cert-pull" and dont-require-permissions]] = 1' "cm1: User cfm-cert (ssh,read, Key), Skript cfm-cert-pull"
mgr ':global cfmCollect; $cfmCollect' >/dev/null
expect 1 '[:len [/file/find where name="cfm/state/sw1/tls.csr"]] = 1' "cm1: CSR von sw1 abgeholt (state/sw1/tls.csr)"
# Der Signer-User darf nichts schreiben
SK=(ssh -p $((LABPORT + 10)) "${O[@]}" -o BatchMode=yes -i "$T/signer_key" cfm-cert@127.0.0.1)
o=$("${SK[@]}" '/file/add name=e2e-cert.txt contents=x; /system/identity/set name=boese; :put ende' 2>&1 | tr -d '\r')
expect 1 '[:len [/file/find where name="e2e-cert.txt"]] = 0 and [/system/identity/get name] != "boese"' "cfm-cert: kein Schreibzugriff (Datei, Identität)"
o=$(python3 "$ROOT/tools/cert-signer/cfm-cert-signer.py" -c "$T/signer.json" 2>&1)
echo "$o" | grep -q "$(txr TCS015 d=sw1 c=sw1.internal)" && echo "$o" | grep -q "cfm-cert-pull -> .*$(txr TLS031)[1-9]" && ok "Signer: CSR von sw1 signiert, cfm-cert-pull geholt" || { bad "Signer"; echo "$o" | tail -8; }
for _ in $(seq 1 45); do r 2 ':put [:len [/certificate/find where name="cfm-tls"]]' | tail -1 | grep -qx 1 && break; sleep 4; done
expect 2 '[:len [/certificate/find where name="cfm-tls" and common-name="sw1.internal" and private-key and !trusted]] = 1 and [:len [/certificate/find where name~"^cfm-tls-ca-"]] = 1 and [:tostr [/ip/service/get [find name="www-ssl" and !dynamic] certificate]] = "cfm-tls" and [:tostr [/ip/service/get [find name="api-ssl" and !dynamic] certificate]] = "cfm-tls"' "sw1: Zertifikat mit Schlüssel und Kette, an www-ssl und api-ssl"
expect 2 '[:len [/file/find where name="cfm/out/tls.csr"]] = 0 and [:len [/file/find where name="cfm/tls.key"]] = 0' "sw1: CSR und Schlüsseldatei nach dem Import weg"
# zweiter Lauf: nichts Neues, kein Anstoßen
o=$(python3 "$ROOT/tools/cert-signer/cfm-cert-signer.py" -c "$T/signer.json" 2>&1)
echo "$o" | grep -q "$(txr TCS013)" && bad "Signer signiert ohne neuen CSR: $o" || ok "Signer: ohne neuen CSR nichts zu tun"
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
for _ in $(seq 1 60); do [ "$(stat sw1 t)" != "$t0" ] && break; sleep 4; done
stat sw1 stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "tls idempotent" || bad "tls idempotent: $(stat sw1 stats)"
# Erneuern: renew größer als die Laufzeit (20 Tage) -> neuer Schlüssel, neuer CSR, neues Zertifikat ersetzt das alte
fp0=$(r 2 ':put [/certificate/get [find name="cfm-tls"] fingerprint]' | tail -1)
mgr ':global e2eG14n; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG14n . ":set (\$cfmG->\"tls\") {\"signer\"=\"http://10.0.2.2:'$TP'/\";\"from\"={\"10.0.2.2\"};\"services\"={\"www-ssl\";\"api-ssl\"};\"renew\"=25}\n:set (\$cfmG->\"services\"->\"www-ssl\") 443\n:set (\$cfmG->\"services\"->\"api-ssl\") 8729\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" TLS erneuern" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 || bad "sw1 Apply v$rv (renew 25): $(stat sw1 res)"
mgr ':global cfmCollect; $cfmCollect' >/dev/null
o=$(python3 "$ROOT/tools/cert-signer/cfm-cert-signer.py" -c "$T/signer.json" 2>&1)
for _ in $(seq 1 45); do f=$(r 2 ':put [/certificate/get [find name="cfm-tls"] fingerprint]' | tail -1); [ -n "$f" ] && [ "$f" != "$fp0" ] && break; sleep 4; done
[ -n "$f" ] && [ "$f" != "$fp0" ] && ok "sw1: neues Zertifikat nach renew (neuer Schlüssel)" || { bad "sw1: kein neues Zertifikat nach renew"; echo "$o" | tail -5; }
expect 2 '[:len [/certificate/find where common-name="sw1.internal"]] = 1 and [:len [/certificate/find where name~"^cfm-tls-ca-"]] = 1' "sw1: altes Zertifikat und doppelte Kette entfernt"
mgr ':global cfmTlsStatus; $cfmTlsStatus' | grep -q "sw1 .*sw1.internal" && ok "\$cfmTlsStatus zeigt sw1" || bad "\$cfmTlsStatus"
# aufräumen: tls aus -> GC entfernt User cfm-cert und Skript; das Zertifikat bleibt (kein cfm-Objekt), Dienste wie in services
mgr ':global e2eG14n; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eG14n; /file/remove [find name="cfm/work/authorized_keys.cfm-cert"]' >/dev/null
rv=$(mgr '$cfmRelease msg=" ohne TLS" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && agentwait 1 "$rv" cm1 || bad "Apply v$rv (ohne tls): sw1 $(stat sw1 res), cm1 $(stat cm1 res)"
expect 1 '[:len [/user/find where name="cfm-cert"]] = 0 and [:len [/system/script/find where name="cfm-cert-pull"]] = 0' "cm1: ohne tls User cfm-cert und cfm-cert-pull weg"
kill $tpid 2>/dev/null

step "14o. NetBox-Abgleich aus NetBox (DT2.3): User cfm-netbox nur lesend, cfm-netbox-run gibt die Dateien aus"
# Wie das Custom Script (tools/netbox/cfm_abgleich.py): SSH als cfm-netbox (Quelle 10.0.2.2 = netbox.from), Soll/Ist
# ohne SFTP lesen, gegen den Plan aus dem Start-Import abgleichen; dazu derselbe Stand per SFTP als Admin zum Vergleich
N="$LAB/nbro"; rm -rf "$N"; mkdir -p "$N/ro" "$N/sftp"
ssh-keygen -q -t ed25519 -N "" -C cfm-netbox@lab -f "$N/key"
echo "put $N/key.pub cfm/work/authorized_keys.cfm-netbox" | put 1
mgr ':global e2eG14o [/file/get [/file/find name="cfm/work/global.rsc"] contents]; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG14o . ":set (\$cfmG->\"netbox\") {\"from\"={\"10.0.2.2\"}}\n")' >/dev/null
mgr '$cfmCheck' | grep -qiE "netbox|cfm-netbox" && { bad "\$cfmCheck meldet etwas zu netbox"; mgr '$cfmCheck' | grep -i netbox; } || ok "\$cfmCheck: netbox mit from und Key ohne Meldung"
rv=$(mgr '$cfmRelease msg=" NetBox lesend" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 hat v$rv (netbox) angewendet" || bad "Apply v$rv (netbox): cm1 $(stat cm1 res)"
expect 1 '[:len [/user/find where name="cfm-netbox" and group="cfm-netbox" and !disabled]] = 1 and [/user/group/get [find name="cfm-netbox"] policy] ~ "ssh" and !([/user/group/get [find name="cfm-netbox"] policy] ~ "(^|,)(write|ftp)") and [:len [/user/ssh-keys/find where user="cfm-netbox"]] = 1 and [:len [/system/script/find where name="cfm-netbox-run" and dont-require-permissions]] = 1' "cm1: User cfm-netbox (ssh,read, Key), Skript cfm-netbox-run"
expect 1 '[:len [/ip/firewall/filter/find where comment~"nbread" and src-address~"^10.0.2.2"]] = 1' "cm1: SSH-Freigabe für netbox.from"
NK=(ssh -p $((LABPORT + 10)) "${O[@]}" -o BatchMode=yes -i "$N/key" cfm-netbox@127.0.0.1)
o=$("${NK[@]}" '/file/add name=e2e-nb.txt contents=x; /system/identity/set name=boese; :put ende' 2>&1 | tr -d '\r')
expect 1 '[:len [/file/find where name="e2e-nb.txt"]] = 0 and [/system/identity/get name] != "boese"' "cfm-netbox: kein Schreibzugriff (Datei, Identität)"
# Vergleich mit SFTP (ohne CR: die Ausgabe kommt mit LF); trifft dazwischen ein neuer Export ein, noch einmal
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
echo "$o" | grep -q "NB=3" && ok "cfm-netbox: cfm-netbox-run startet \$cfmNetbox (3 Geräte)" || { bad "cfm-netbox-run"; echo "$o" | tail -4; }
sz=$(command stat -c %s "$N/sftp/cm1/export.rsc" 2>/dev/null)
[ $same = 1 ] && ok "cfm-netbox-run (/file/read in Stücken): netbox.json und export.rsc aller Geräte gleich wie per SFTP (cm1 $sz Bytes, Versuch $try)" \
  || bad "Ausgabe von cfm-netbox-run weicht von SFTP ab (3 Versuche)"
python3 "$ROOT/tools/netbox-import.py" --site labor --state "$N/ro" --save-plan "$N/plan.json" >/dev/null 2>&1
out=$(CFM_LANG=$LANGX python3 "$ROOT/tools/netbox-compare.py" --plan "$N/plan.json" --manager cfm-netbox@127.0.0.1 --port $((LABPORT + 10)) --read-only --key "$N/key" --known-hosts /dev/null 2>&1)
echo "$out" | grep -qE "^($(txe TNC073 a=0)|$(txe TNC074))" && ok "netbox-compare --lesend: Plan aus dem Import ohne Abweichung" || { bad "netbox-compare --lesend"; echo "$out" | tail -8; }
# aufräumen: netbox aus -> GC entfernt User, Skript und Freigabe
mgr ':global e2eG14o; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eG14o; /file/remove [find name="cfm/work/authorized_keys.cfm-netbox"]' >/dev/null
rv=$(mgr '$cfmRelease msg=" ohne NetBox" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 || bad "Apply v$rv (ohne netbox): cm1 $(stat cm1 res)"
expect 1 '[:len [/user/find where name="cfm-netbox"]] = 0 and [:len [/user/group/find where name="cfm-netbox"]] = 0 and [:len [/system/script/find where name="cfm-netbox-run"]] = 0 and [:len [/ip/firewall/filter/find where comment~"nbread"]] = 0' "cm1: ohne netbox User, Gruppe, Skript und Freigabe weg"

step "14p. Leases von außen (DN1.3): User cfm-lease, Skript cfm-lease schreibt leases.rsc und gibt ein Release heraus"
# Wie tools/pve/cfm-lease-pve.sh: SSH als cfm-lease (Quelle 10.0.2.2 = lease.from), Argumente als Text in $cfmLeaseArg
L="$LAB/lease"; rm -rf "$L"; mkdir -p "$L"
ssh-keygen -q -t ed25519 -N "" -C cfm-lease@lab -f "$L/key"
echo "put $L/key.pub cfm/work/authorized_keys.cfm-lease" | put 1
mgr ':global e2eG14p [/file/get [/file/find name="cfm/work/global.rsc"] contents]; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG14p . ":set (\$cfmG->\"lease\") {\"from\"={\"10.0.2.2\"};\"acme\"=\"abc.auth.example.net\"}\n")' >/dev/null
mgr '$cfmCheck' | grep -qiE "lease:|cfm-lease" && { bad "\$cfmCheck meldet etwas zu lease"; mgr '$cfmCheck' | grep -i lease; } || ok "\$cfmCheck: lease mit from und Key ohne Meldung"
rv=$(mgr '$cfmRelease msg=" Leases von aussen" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 hat v$rv (lease) angewendet" || bad "Apply v$rv (lease): cm1 $(stat cm1 res)"
expect 1 '[:len [/user/find where name="cfm-lease" and group="cfm-lease" and !disabled]] = 1 and !([/user/group/get [find name="cfm-lease"] policy] ~ "(^|,)(write|ftp)") and [:len [/user/ssh-keys/find where user="cfm-lease"]] = 1 and [:len [/system/script/find where name="cfm-lease" and dont-require-permissions]] = 1 and [:len [/ip/firewall/filter/find where comment~"lsext" and src-address~"^10.0.2.2"]] = 1' "cm1: User cfm-lease (ssh,read, Key), Skript cfm-lease, SSH-Freigabe"
LK=(ssh -p $((LABPORT + 10)) "${O[@]}" -o BatchMode=yes -i "$L/key" cfm-lease@127.0.0.1)
"${LK[@]}" '/file/add name=e2e-le.txt contents=x' >/dev/null 2>&1
expect 1 '[:len [/file/find where name="e2e-le.txt"]] = 0' "cfm-lease: kein Schreibzugriff ohne das Skript"
o=$("${LK[@]}" ':global cfmLeaseArg "add name=e2e-ct vlan=30 acme=yes"; /system script run cfm-lease' 2>&1 | tr -d '\r')
mac=$(echo "$o" | sed -n 's/^LEASE ok .*mac=\([0-9A-F:]*\) .*/\1/p')
rl=$(echo "$o" | sed -n 's/^RELEASE v\([0-9]*\).*/\1/p')
echo "$o" | grep -q "^LEASE ok vlan=30 name=e2e-ct mac=02:.* ip=192.168.30.201" && echo "$o" | grep -q "^RESULT ok" && [ -n "$rl" ] \
  && ok "cfm-lease add: MAC $mac, erste freie Adresse über dem Pool (.201), Release v$rl" || { bad "cfm-lease add"; echo "$o" | tail -8; }
echo "$o" | grep -q "^CNAME _acme-challenge.e2e-ct.internal. CNAME abc.auth.example.net." && ok "acme=yes: CNAME-Zeile aus lease.acme" || bad "acme=yes: CNAME fehlt"
agentwait 2 "$rl" sw1 && expect 2 "[:len [/ip/dhcp-server/lease/find where comment=\"cfm:lease:30:e2e-ct\" and mac-address=\"$mac\" and address=\"192.168.30.201\"]] = 1" "sw1: Lease e2e-ct nach dem Release am DHCP-Server" || bad "Apply v$rl (Lease): sw1 $(stat sw1 res)"
o=$("${LK[@]}" ':global cfmLeaseArg "add name=e2e-ct vlan=30"; /system script run cfm-lease' 2>&1 | tr -d '\r')
echo "$o" | grep -q "^LEASE exists" && echo "$o" | grep -q "^RELEASE no ($(txr LEA032))" && ok "zweiter Aufruf: exists, kein Release" || { bad "zweiter Aufruf"; echo "$o" | tail -4; }
o=$("${LK[@]}" ":global cfmLeaseArg \"add name=e2e-x vlan=30 mac=$mac\"; /system script run cfm-lease" 2>&1 | tr -d '\r')
echo "$o" | grep -q "^RESULT error: $(txr LEA035 m='.*' o=e2e-ct)" && ok "MAC doppelt: Abbruch" || { bad "MAC doppelt"; echo "$o" | tail -3; }
o=$("${LK[@]}" ':global cfmLeaseArg "add name=e2e-y vlan=30 ip=201"; /system script run cfm-lease' 2>&1 | tr -d '\r')
echo "$o" | grep -q "^RESULT error: $(txr LEA038 h=201 o=e2e-ct)" && ok "IP doppelt: Abbruch" || { bad "IP doppelt"; echo "$o" | tail -3; }
o=$("${LK[@]}" ':global cfmLeaseArg "add name=e2e-z vlan=30 ip=1;/system/identity/set name=boese"; /system script run cfm-lease' 2>&1 | tr -d '\r')
expect 1 '[/system/identity/get name] != "boese"' "Argumente werden nicht ausgeführt"
# del mit mac (Sweep gelöschter Gäste, TODO 102): andere MAC -> nichts entfernt
o=$("${LK[@]}" ':global cfmLeaseArg "del name=e2e-ct mac=02:00:00:00:00:99 release=no"; /system script run cfm-lease' 2>&1 | tr -d '\r')
echo "$o" | grep -q "^RESULT error: $(txr LEA025 n=e2e-ct)" && ok "cfm-lease del mit fremder MAC: abgewiesen" || { bad "cfm-lease del mit fremder MAC"; echo "$o" | tail -3; }
# wie REST: /execute in einem Aufruf (die :global gilt in derselben Sitzung), mit der richtigen MAC
o=$("${LK[@]}" ":put [/execute script=\":global cfmLeaseArg \\\"del name=e2e-ct mac=$mac release=no\\\"; /system script run cfm-lease\" as-string]" 2>&1 | tr -d '\r')
echo "$o" | grep -q "LEASE removed vlan=30 name=e2e-ct" && ok "cfm-lease del mit MAC per /execute (Weg von REST)" || { bad "cfm-lease del per /execute"; echo "$o" | tail -4; }
# aufräumen: lease aus -> GC entfernt User, Skript und Freigabe
mgr ':global e2eG14p; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eG14p; /file/remove [find name="cfm/work/authorized_keys.cfm-lease"]' >/dev/null
rv=$(mgr '$cfmRelease msg=" ohne Leases von aussen" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 || bad "Apply v$rv (ohne lease): cm1 $(stat cm1 res)"
expect 1 '[:len [/user/find where name="cfm-lease"]] = 0 and [:len [/system/script/find where name="cfm-lease"]] = 0 and [:len [/ip/firewall/filter/find where comment~"lsext"]] = 0' "cm1: ohne lease User, Skript und Freigabe weg"
# REST-Passwort aus dem Vault (TODO 102): rest=yes ohne user.cfm-lease -> Warnung
out=$(mgr ':global e2eG14p; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG14p . ":set (\$cfmG->\"lease\") {\"from\"={\"10.0.2.2\"};\"rest\"=\"yes\"}\n"); :global cfmCheck; :foreach e in=([$cfmCheck]->"warn") do={ :put ("WARN " . $e) }; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eG14p')
echo "$out" | grep -q "WARN cfm-LEA015" && ok "\$cfmCheck: lease rest=yes ohne user.cfm-lease im Vault gewarnt" || { bad "Warnung REST-Passwort fehlt"; echo "$out" | grep -i lease; }

step "14q. Dateinamen der Geräte klein (TODO 103): \$cfmCheck meldet alte Schreibweise, tools/lower-names.sh benennt um"
# alte Schreibweise nachstellen: state/sw1 -> state/Sw1, meta/keys/sw1.pem -> Sw1.pem
r 1 '/file/set [find name="cfm/state/sw1"] name="cfm/state/Sw1"; /file/set [find name="cfm/meta/keys/sw1.pem"] name="cfm/meta/keys/Sw1.pem"' >/dev/null
out=$(mgr ':global cfmCheck; :foreach e in=([$cfmCheck]->"err") do={ :put ("ERR " . $e) }')
echo "$out" | grep -q "ERR cfm-CHK061 .*state/Sw1" && echo "$out" | grep -q "meta/keys/Sw1.pem" && ok "\$cfmCheck: state/Sw1 und meta/keys/Sw1.pem gemeldet (TODO 103)" || { bad "\$cfmCheck ohne Meldung zur Schreibweise"; echo "$out" | grep -i "ERR" | head -3; }
lo=$(SFTP_OPTS="-i $LAB/lab_key ${O[*]}" SSH_OPTS="-i $LAB/lab_key ${O[*]}" SSH_ASKPASS="$LAB/askpass" SSH_ASKPASS_REQUIRE=force \
  CFM_LANG=$LANGX "$ROOT/tools/lower-names.sh" admin@127.0.0.1 --port $((LABPORT+10)) 2>&1) && echo "$lo" | grep -q "$(txr TLN010 k=0)" && ok "tools/lower-names.sh: $(echo "$lo" | tail -1)" || { bad "tools/lower-names.sh"; echo "$lo" | tail -5; }
out=$(mgr ':global cfmCheck; :foreach e in=([$cfmCheck]->"err") do={ :put ("ERR " . $e) }')
expect 1 '[:len [/file/find where name~"^cfm/(state/Sw1|meta/keys/Sw1[.]pem)\$"]] = 0 and [:len [/file/find where name="cfm/state/sw1/status.dat"]] = 1 and [:len [/file/find where name="cfm/meta/keys/sw1.pem"]] = 1' "cm1: state/sw1 und meta/keys/sw1.pem wieder klein (Inhalt erhalten)"
! echo "$out" | grep -q "$(txr CHK061)" && ok "\$cfmCheck danach ohne Meldung zur Schreibweise" || bad "\$cfmCheck meldet nach lower-names.sh noch Großbuchstaben"
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
for _ in $(seq 1 60); do [ "$(stat sw1 t)" != "$t0" ] && break; sleep 4; done
[ "$(stat sw1 t)" != "$t0" ] && ok "sw1 meldet weiter in state/sw1 (Status nach dem Umbenennen)" || bad "sw1: kein neuer Status in state/sw1"

step "14r. IPv6-Grundgerüst (TODO 13, DR5.1): Präfix fest und per DHCPv6-PD, ULA, SLAAC mit DNS, Firewall nach Zonen"
# Prüfung: ULA kein /48 aus fd00::/8, Subnetz-ID passt nicht ins Präfix, doppelte ID, isolate, VRRP-Warnung (sw1 routerId 1)
out=$(mgr ':global e2eV14r [/file/get [/file/find name="cfm/work/vlans.rsc"] contents]; :global e2eG14r [/file/get [/file/find name="cfm/work/global.rsc"] contents]; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG14r . ":set (\$cfmG->\"ipv6\") {\"prefix\"=\"2001:db8:cf::/60\";\"ula\"=\"fc00:1::/56\"}\n"); /file/set [/file/find name="cfm/work/vlans.rsc"] contents=($e2eV14r . ":set (\$cfmVlans->\"20\"->\"ipv6\") \"yes\"\n:set (\$cfmVlans->\"30\"->\"ipv6\") \"2\"\n:set (\$cfmVlans->\"40\"->\"ipv6\") \"x1\"\n:set (\$cfmVlans->\"101\"->\"ipv6\") \"02\"\n:set (\$cfmVlans->\"102\"->\"ipv6\") \"3\"\n:set (\$cfmVlans->\"102\"->\"isolate\") \"yes\"\n"); :global cfmCheck; :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }; :foreach e in=($ck->"warn") do={ :put ("W " . $e) }')
echo "$out" | grep -q "ERR cfm-CHK051.*fc00:1::/56" && echo "$out" | grep -q "ERR cfm-CHK055.*vlans.rsc: VLAN 20: ipv6.*20.*2001:db8:cf::/60.*4" \
  && echo "$out" | grep -q "ERR cfm-CHK054 .*VLAN 40: ipv6 x1 " && echo "$out" | grep -q "ERR cfm-CHK057 .*VLAN 30: ipv6 .* 2 .*101\|ERR cfm-CHK057 .*VLAN 101: ipv6 .* 02 .*30" \
  && echo "$out" | grep -q "ERR cfm-CHK058 .*VLAN 102: ipv6" && echo "$out" | grep -q "W cfm-CHK060.*sw1" \
  && ok "Prüfung IPv6: ULA, Subnetz-ID zu groß/ungültig/doppelt, isolate, Warnung VRRP" || { bad "Prüfung IPv6"; echo "$out" | grep -i "ipv6\|IPv6"; }
# festes Präfix und ULA: VLAN 10 (MGMT, cm1 als Client) und 20 mit VID, VLAN 30 mit eigener ID 3a
mgr ':global e2eV14r; :global e2eG14r; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG14r . ":set (\$cfmG->\"ipv6\") {\"prefix\"=\"2001:db8:cf::/48\";\"ula\"=\"fdcf:e2e0:1::/48\"}\n"); /file/set [/file/find name="cfm/work/vlans.rsc"] contents=($e2eV14r . ":set (\$cfmVlans->\"10\"->\"ipv6\") \"yes\"\n:set (\$cfmVlans->\"20\"->\"ipv6\") \"yes\"\n:set (\$cfmVlans->\"30\"->\"ipv6\") \"3a\"\n")' >/dev/null
out=$(mgr ':global cfmCheck; :local ck [$cfmCheck]; :foreach e in=($ck->"err") do={ :put ("ERR " . $e) }')
! echo "$out" | grep -q "ERR" && ok "Prüfung IPv6 ohne Fehler (Präfix /48, ULA, IDs)" || { bad "Prüfung IPv6 gültig"; echo "$out" | head -3; }
rv=$(mgr '$cfmRelease msg=" IPv6" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && ok "sw1 hat v$rv (IPv6) angewendet" || bad "Apply v$rv (IPv6): sw1 $(stat sw1 res)"
expect 2 '[:len [/ipv6/address/find where interface="vlan20" and address="2001:db8:cf:20::1/64" and advertise and comment~"^cfm:ip6:20"]] = 1 and [:len [/ipv6/address/find where interface="vlan20" and address="fdcf:e2e0:1:20::1/64" and advertise]] = 1 and [:len [/ipv6/address/find where interface="vlan30" and address="2001:db8:cf:3a::1/64"]] = 1' "sw1: Adressen aus Präfix und ULA je VLAN (VID bzw. eigene ID 3a)"
expect 2 '[:len [/ipv6/nd/find where interface="vlan20" and advertise-dns=yes and dns="fdcf:e2e0:1:20::1"]] = 1 and [:len [/ipv6/nd/find where default and advertise-dns=yes]] = 0' "sw1: RA in VLAN 20 mit der eigenen ULA als DNS-Server (Standardeintrag unberührt)"
expect 2 '[:len [/ipv6/firewall/filter/find where comment~"^cfm:fw6r:" and chain="forward" and in-interface-list="Z-lan" and out-interface-list="WAN" and action="accept"]] = 1 and [:len [/ipv6/firewall/filter/find where comment~"^cfm:fw6r:" and chain="forward" and in-interface-list="Z-lan" and out-interface-list="Z-iot"]] = 1 ' "sw1: IPv6-Forward nach der Policy (lan -> WAN, lan -> iot)"
# Freigabelisten für IPv6 (DR5.2): eigene IPv6-Liste mit dem Hostnamen (IPv4-Adressen entfallen), Regel iot -> Liste;
# die Liste nur aus IPv4-Adressen (tcp/443,8883) bekommt keine Regel; mtupdate-Liste mit den mtHosts
expect 2 '[:len [/ipv6/firewall/address-list/find where !dynamic and list="cfm-allow-iot-cloud" and address="cloud.example.com" and comment~"^cfm:al6:allow:iot-cloud:"]] = 1 and [:len [/ipv6/firewall/address-list/find where !dynamic and address~"^203\\."]] = 0 and [:len [/ipv6/firewall/address-list/find where !dynamic and list="cfm-mtupdate" and comment~"^cfm:al6:mt:"]] = 3' "sw1: IPv6-Adresslisten (Freigabeliste mit Hostname, mtupdate), ohne IPv4-Adressen"
expect 2 '[:len [/ipv6/firewall/filter/find where comment~"^cfm:fw6r:" and chain="forward" and in-interface-list="Z-iot" and dst-address-list="cfm-allow-iot-cloud" and action="accept"]] = 1 and [:len [/ipv6/firewall/filter/find where comment~"^cfm:fw6r:" and dst-address-list~"tcp443"]] = 0' "sw1: IPv6-Regel iot -> Freigabeliste, keine für die Liste nur aus IPv4-Adressen"
r 2 ':local l [/ipv6/firewall/filter/find]; :put ("ORD=" . ([:find $l [:pick [/ipv6/firewall/filter/find where comment~"^cfm:fw6r:00"] 0]] < [:find $l [:pick [/ipv6/firewall/filter/find where comment~"^cfm:fw6:00"] 0]]))' | grep -q "ORD=true" && ok "sw1: Block fw6r vor fw6 der Rolle base" || bad "sw1: fw6r nicht vor fw6"
# SLAAC-Client: cm1 nimmt RAs an (sonst als Router abgeschaltet), bekommt Adressen in VLAN 10 und den DNS-Server.
# RAs kommen sonst nur alle 200-600 s: ra-interval auf sw1 kurz (verwaltet cfm nicht, verschwindet mit dem Eintrag)
r 2 '/ipv6/nd/set [find interface=vlan10] ra-interval=3s-10s' >/dev/null
r 1 '/ipv6/settings/set accept-router-advertisements=yes' >/dev/null
ok6=""; for _ in $(seq 1 20); do r 1 ':put [:len [/ipv6/address/find where dynamic and address~"^2001:db8:cf:10:"]]' | grep -qx "[1-9]" && { ok6=1; break; }; sleep 3; done
[ -n "$ok6" ] && ok "cm1: SLAAC-Adresse aus 2001:db8:cf:10::/64 (RA von sw1)" || { bad "cm1 ohne SLAAC-Adresse"; r 1 '/ipv6/address/print terse'; }
r 1 ':put [/ping fdcf:e2e0:1:10::1 count=3]' | tail -1 | grep -qx "[1-3]" && ok "cm1 -> sw1 per IPv6 (ULA, ICMPv6)" || bad "cm1 -> sw1 per IPv6"
r 1 ':put [:resolve server=fdcf:e2e0:1:10::1 domain-name=sw1.internal]' | grep -q "^192\.168\.\|^fd\|^2001" && ok "cm1: DNS-Abfrage an die ULA von sw1 (input udp/53 aus den Zonen)" || bad "DNS über IPv6 an sw1"
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
for _ in $(seq 1 60); do [ "$(stat sw1 t)" != "$t0" ] && break; sleep 4; done
stat sw1 stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "IPv6 idempotent" || bad "IPv6 idempotent: $(stat sw1 stats)"
# DHCPv6-PD (im Labor ohne Server: Client sucht, die Adressen warten auf den Pool) statt festem Präfix
mgr ':global e2eG14r; /file/set [/file/find name="cfm/work/global.rsc"] contents=($e2eG14r . ":set (\$cfmG->\"ipv6\") {\"ula\"=\"fdcf:e2e0:1::/48\"}\n"); :global e2eH14r [/file/get [/file/find name="cfm/work/hosts/sw1.rsc"] contents]; /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=($e2eH14r . ":set (\$cfmHost->\"wan\"->\"dhcp6\") \"yes\"\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" IPv6 PD" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && ok "sw1 hat v$rv (DHCPv6-PD) angewendet" || bad "Apply v$rv (DHCPv6-PD): sw1 $(stat sw1 res)"
expect 2 '[:len [/ipv6/dhcp-client/find where interface="ether1" and pool-name="cfm-pd6" and request~"prefix" and comment~"^cfm:dc6:wan"]] = 1 and [:len [/ipv6/address/find where interface="vlan20" and from-pool="cfm-pd6" and comment~"^cfm:pd6:20"]] = 1 and [:len [/ipv6/address/find where address~"^2001:db8:cf:"]] = 0' "sw1: DHCPv6-Client am WAN, Adressen aus dem Pool, festes Präfix entfernt"
expect 2 '[:len [/ipv6/firewall/filter/find where comment~"^cfm:fw6r:" and chain="input" and protocol="udp" and dst-port="546"]] = 1' "sw1: DHCPv6-Antworten am WAN erlaubt"
t0=$(stat sw1 t); mgr '$cfmPush host=sw1 force=yes' >/dev/null
for _ in $(seq 1 60); do [ "$(stat sw1 t)" != "$t0" ] && break; sleep 4; done
stat sw1 stats | grep -q "add=0;rem=0;set=0;skip=0" && ok "DHCPv6-PD idempotent (Adresse aus dem Pool nur beim Anlegen)" || bad "DHCPv6-PD idempotent: $(stat sw1 stats)"
# wieder aus: GC räumt alles weg
mgr ':global e2eV14r; :global e2eG14r; :global e2eH14r; /file/set [/file/find name="cfm/work/vlans.rsc"] contents=$e2eV14r; /file/set [/file/find name="cfm/work/global.rsc"] contents=$e2eG14r; /file/set [/file/find name="cfm/work/hosts/sw1.rsc"] contents=$e2eH14r' >/dev/null
r 1 '/ipv6/settings/set accept-router-advertisements=yes-if-forwarding-disabled' >/dev/null
rv=$(mgr '$cfmRelease msg=" ohne IPv6" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && ok "sw1 hat v$rv (ohne IPv6) angewendet" || bad "Apply v$rv (ohne IPv6): sw1 $(stat sw1 res)"
expect 2 '[:len [/ipv6/address/find where comment~"^cfm:"]] = 0 and [:len [/ipv6/nd/find where interface~"^vlan"]] = 0 and [:len [/ipv6/dhcp-client/find where comment~"^cfm:"]] = 0 and [:len [/ipv6/firewall/filter/find where comment~"^cfm:fw6r:"]] = 0 and [:len [/ipv6/firewall/address-list/find where comment~"^cfm:"]] = 0 and [:len [/ipv6/firewall/filter/find where comment~"^cfm:fw6:"]] > 0' "sw1: IPv6 wieder aus (Adressen, RA, DHCPv6-Client, Adresslisten, fw6r entfernt; fw6 bleibt)"

step "14s. Eigene DNS-Einträge (dns.rsc records, DN3.3): Router immer, andere Geräte nur mit eigenem DNS-Server"
# sw1 hat switch,router; cm1 nur manager (kein DNS-Server, bis er hier eingeschaltet wird). Vor 15: danach kein admin-SSH auf sw1
mgr ':global e2eD19 [/file/get [/file/find name="cfm/work/dns.rsc"] contents]; /file/set [/file/find name="cfm/work/dns.rsc"] contents=($e2eD19 . ":set (\$cfmDns->\"records\") {\"nas.example\"={\"192.168.10.5\";\"fd00:10::5\"};\"alias.example\"=\"nas.example\"}\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" dnsrec" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && agentwait 2 "$rv" sw1 && ok "cm1 und sw1 haben v$rv (records) angewendet" || bad "Apply v$rv: cm1 $(stat cm1 res), sw1 $(stat sw1 res)"
expect 2 '[:len [/ip/dns/static/find where comment~"^cfm:dnsrec:" and name="nas.example"]] = 2 and [/ip/dns/static/get [find where name="alias.example"] cname] = "nas.example"' "sw1 (Router): A, AAAA, CNAME"
expect 1 '[:len [/ip/dns/static/find where comment~"^cfm:dnsrec:"]] = 0' "cm1 (Manager ohne DNS-Server): keine Einträge"
r 1 '/ip/dns/set allow-remote-requests=yes' >/dev/null
applied cm1 && ok "cm1 erneut angewendet (DNS-Server an)" || bad "cm1: $(stat cm1 res)"
expect 1 '[:len [/ip/dns/static/find where comment~"^cfm:dnsrec:"]] = 3 and [:tostr [:resolve "alias.example"]] = "192.168.10.5"' "cm1 (DNS-Server an): Einträge da, CNAME löst auf"
r 1 '/ip/dns/set allow-remote-requests=no' >/dev/null
applied cm1 && ok "cm1 erneut angewendet (DNS-Server aus)" || bad "cm1: $(stat cm1 res)"
expect 1 '[:len [/ip/dns/static/find where comment~"^cfm:dnsrec:"]] = 0' "cm1 (DNS-Server aus): Einträge abgeräumt"
mgr ':global e2eD19; /file/set [/file/find name="cfm/work/dns.rsc"] contents=$e2eD19' >/dev/null
rv=$(mgr '$cfmRelease msg=" dnsrec zurück" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && expect 2 '[:len [/ip/dns/static/find where comment~"^cfm:dnsrec:"]] = 0' "sw1: records entfernt -> Einträge abgeräumt" || bad "sw1 Apply v$rv (zurück)"
agentwait 1 "$rv" cm1 || true

step "14t. SSH host keys (DS1.5.1): sshHostKeys=pin, wrong key, rekey, vault and restore, back to off"
khfp() { r "$1" ":put [/ip/ssh/known-hosts/get [find where host=\"$2\"] fingerprint]" | tail -1 | tr -d ' \r'; }
hkfp() { r "$1" ':put [/ip/ssh/get host-key-fingerprint]' | tail -1 | tr -d ' \r'; }
khfetch() { r 2 ':onerror e in={ /tool/fetch url="sftp://192.168.10.2/cfm/live/index.dat" user=cfmd-sw1 dst-path=e2e-kh.txt as-value; :put "FETCH-OK" } do={ :put ("FETCH-ERR " . $e) }; /file/remove [find where name="e2e-kh.txt"]'; }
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
for _ in $(seq 1 40); do [ "$(stat sw1 t)" != "$t0" ] && break; sleep 3; done
[ "$(stat sw1 t)" != "$t0" ] && [ "$(stat sw1 res)" = ok ] && ok "push cm1 -> sw1, pull sw1 -> cm1 and status back with host key checks" || bad "push/pull with pin: $(stat sw1 res)"
mgr ':put ("SP=" . [$cfmSecretPush host=sw1])' | grep -q "SP=1" && ok "secret push with host key check" || bad "secret push with pin"
mgr ':put ("HS=" . [$cfmHostKeySave])' | grep -q "HS=2" && expect 1 '[:len [/ppp/secret/find where name="cfm:hostkey.cm1"]] = 1 and [:len [/ppp/secret/find where name="cfm:hostkey.cm2"]] = 1' "vault: private host keys of cm1 and cm2" || bad "\$cfmHostKeySave"
# wrong key on sw1: SFTP to cm1 refused, $cfmTrust repairs it
r 2 '/ip/ssh/known-hosts/remove [find where host="192.168.10.2"]; /ip/ssh/known-hosts/add host=192.168.10.2 key="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKnHlTziq2QWwz0S2P2tHaqqLbnz0gWdehAafAPv5ukf" comment="cfm:kh:m"' >/dev/null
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

step "15. Werks-User admin abschalten (zuletzt: danach kein admin-SSH mehr auf sw1)"
# Antwort mit Markierung, weil die ssh-exec-Ausgabe mit Zeilenumbruch endet (tail -1 wäre leer)
chk() { mgr ':global cfmExec; :local r [$cfmExec ip=192.168.10.21 cmd="'"$1"'"]; :put ("RES=" . ($r->"output"))' | sed -n 's/^RES=//p' | head -1; }
# auf genau diese Version warten (ein früheres Release mit all=yes kann sw1 kurz vorher erreichen)
rv=$(mgr ':local f [/file/find name="cfm/work/hosts/sw1.rsc"]; :local c [/file/get $f contents]; :local p [:find $c "\"keep\""]; /file/set $f contents=([:pick $c 0 $p] . "\"disable\"" . [:pick $c ($p + 6) [:len $c]]); $cfmRelease msg=" admin aus auf sw1"' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 2 "$rv" sw1 && [ "$(stat sw1 res)" = ok ] && ok "sw1 hat v$rv angewendet" || bad "sw1 Apply v$rv: $(stat sw1 res)"
a=$(chk ':put [/user/get [find name=admin] disabled]')
if [ "$a" = true ]; then ok "sw1: admin deaktiviert"; else bad "sw1: admin noch aktiv (Antwort: '$a')"; diag step15; fi
a=$(chk ':put [/user/get [find name=netadmin] disabled]')
[ "$a" = false ] && ok "sw1: eigener User netadmin aktiv" || bad "sw1: netadmin nicht aktiv (Antwort: '$a')"
printf '#!/bin/sh\necho "Lab-Passw0rd!"\n' > "$LAB/askpass-netadmin"; chmod +x "$LAB/askpass-netadmin"
out=$(SSH_ASKPASS="$LAB/askpass-netadmin" SSH_ASKPASS_REQUIRE=force ssh -p $((LABPORT+10)) "${O[@]}" -o PubkeyAuthentication=no netadmin@127.0.0.1 '/system script run cfm-mgr; $cfmPush host=sw1' 2>&1 | tr -d '\r')
echo "$out" | grep -q "Push -> sw1" && ! echo "$out" | grep -q FEHLER && ok "cm1: Manager-Befehle unter eigenem User (netadmin)" || bad "netadmin: $(echo "$out" | tail -1)"

step "16. Manager nach Neustart (DM2.1.1)"
# Scheduler mit start-time=startup und Intervall laufen erst nach dem Intervall (Labor: mgrTick 1m) - die
# Funktionen müssen vorher da sein, ohne /system script run cfm-mgr in der Sitzung
expect 1 '[:len [/system/scheduler/find where name="cfm-mgr-boot" and interval=0s]] = 1' "cm1: Scheduler cfm-mgr-boot"
r 1 '/system/reboot' >/dev/null 2>&1
sleep 15; waitssh 1 || bad "cm1 nach Neustart nicht erreichbar"
up=""; for _ in $(seq 1 20); do
  o=$(r 1 ':global cfmStatus; :put ("T=" . [:typeof $cfmStatus] . " U=" . [:tonum [/system/resource/get uptime]])' | grep -o 'T=.*' | head -1)
  case "$o" in "T=nothing"*|"") sleep 2;; *) up=${o#*U=}; break;; esac
done
[ -n "$up" ] && [ "$up" -lt 55 ] && ok "cm1: Manager-Funktionen ${up} s nach dem Start da (vor dem ersten Tick)" || bad "cm1: Manager-Funktionen nach dem Start: ${o:-keine Antwort}"

step "17. Manager-Module aus work/ (DM1.4, TODO 78) und Sperre nach einem Rollback"
r 1 ':global e2eMs [/file/get "cfm/work/lib/mgr-show.rsc" contents]; /file/set [/file/find name="cfm/work/lib/mgr-show.rsc"] contents=($e2eMs . "\n:global cfmE2eWork do={ :return \"neu\" }\n")' >/dev/null
out=$(r 1 ':global cfmE2eWork; :set cfmE2eWork; /system script run cfm-mgr; :global cfmE2eWork; :put ("E=" . [$cfmE2eWork])')
echo "$out" | grep -q "$(txr MGR006 ld='.*mgr-show.*')" && echo "$out" | grep -qx "E=neu" && ok "cm1: cfm-mgr lädt das geänderte Modul aus work/lib/ und nennt es" || { bad "cm1: geändertes Modul aus work/"; echo "$out" | tail -3; }
# Rollback auf dem Manager nachstellen: bad = angewendete Version, v eine darunter (wie nach Watchdog oder Apply-Fehler)
V=$(r 1 ':local f "cfm/state.json"; :local st [:deserialize from=json [/file/get $f contents]]; :local v [:tonum ($st->"v")]; :set ($st->"bad") $v; :set ($st->"v") ($v - 1); /file/set [/file/find name=$f] contents=[:serialize to=json $st]; :put ("V=" . $v)' | grep -o 'V=[0-9]*' | cut -d= -f2)
out=$(r 1 ':global cfmE2eWork; :set cfmE2eWork; /system script run cfm-mgr; :global cfmE2eWork; :global cfmMgrRb; :put ("T=" . [:typeof $cfmE2eWork] . " RB=" . $cfmMgrRb)')
echo "$out" | grep -q "$(txr MGR003 mgrRb="$V")" && echo "$out" | grep -qx "T=nothing RB=$V" && ok "cm1: nach einem Rollback (v$V) gilt der installierte Code, work/lib/ bleibt ungenutzt" || { bad "cm1: Sperre nach Rollback"; echo "$out" | tail -3; }
r 1 ':global e2eMs; /file/set [/file/find name="cfm/work/lib/mgr-show.rsc"] contents=$e2eMs' >/dev/null
out=$(mgr '$cfmRelease msg=" e2e Rollback-Flag" all=yes')
N=$(echo "$out" | grep "$(txr MGR048)" | grep -o 'Release v[0-9]*' | grep -o '[0-9][0-9]*')
echo "$out" | grep -q "$(tx MGR016 rb=$V | cut -c1-30)" && [ -n "$N" ] && ok "Release mit Rollback-Flag: Warnung, läuft trotzdem (v$N)" || { bad "Release mit Rollback-Flag"; echo "$out" | tail -4; }
[ -n "$N" ] && agentwait 1 "$N" cm1 && ok "cm1 hat v$N angewendet" || bad "cm1 Apply v${N:-?}"
out=$(r 1 '/system script run cfm-mgr; :global cfmMgrWork; :global cfmMgrRb; :put ("W=" . [:len $cfmMgrWork] . " RB=[" . $cfmMgrRb . "]")')
echo "$out" | grep -qx 'W=0 RB=\[\]' && ! echo "$out" | grep -q "$(txr MGR003)" && ok "cm1: nach dem Apply Flag aus, installierte Module gleich work/lib/ (nichts doppelt geladen)" || { bad "cm1: Lader nach dem Apply"; echo "$out" | tail -3; }

step "18. Von BPDU-Guard gesperrter Port (TODO 100) und Flottenzustand (TODO 99)"
# cm1/ether2 als access (Edge, BPDU-Guard): sw1 dahinter spricht RSTP, RouterOS sperrt den Port. Zuletzt, weil sw1
# danach bis zum Zurückstellen nicht erreichbar ist
mgr ':global e2eH18 [/file/get [/file/find name="cfm/work/hosts/cm1.rsc"] contents]; /file/set [/file/find name="cfm/work/hosts/cm1.rsc"] contents=($e2eH18 . ":set (\$cfmHost->\"ports\"->\"ether2\") \"access:10\"\n")' >/dev/null
rv=$(mgr '$cfmRelease msg=" BPDU-Guard" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 && ok "cm1 hat v$rv (ether2 access) angewendet" || bad "cm1 Apply v$rv"
agentwait 3 "$rv" cm2 || true   # sonst ändert sein Apply cfm-fleet mitten in der Prüfung unten
for _ in $(seq 1 20); do r 1 ':put [/interface/bridge/port/get [find interface=ether2] about]' | grep -q "BPDU guard" && break; sleep 3; done
expect 1 '[/interface/bridge/port/get [find interface=ether2] inactive] and [/interface/bridge/port/get [find interface=ether2] about] ~ "BPDU guard"' "cm1/ether2: von BPDU-Guard gesperrt (RouterOS)"
r 1 '/system script run cfm-agent' >/dev/null
for _ in $(seq 1 20); do [ "$(stat cm1 bpdu)" = ether2 ] && break; sleep 3; done
[ "$(stat cm1 bpdu)" = ether2 ] && ok "cm1: Agent meldet bpdu=ether2 im Status" || bad "cm1: bpdu im Status: '$(stat cm1 bpdu)'"
out=$(mgr '$cfmStatus')
echo "$out" | grep -q "^cm1 .*BPDU!" && echo "$out" | grep -q "^$(tx MGR030 x="cm1: ether2" | cut -c1-30)" && ok "\$cfmStatus: BPDU! in der Tabelle, Warnung darunter" || { bad "\$cfmStatus ohne BPDU-Warnung"; echo "$out" | tail -4; }
mgr ':global cfmNotifyTick; $cfmNotifyTick' >/dev/null
out=$(r 1 ':put [/system/script/get cfm-fleet source]')
echo "$out" | grep -q '"key":"bpdu:cm1","text":"'"$(txr NTF017 bpdu=ether2)" && ok "cfm-fleet: Meldung bpdu:cm1 (TODO 99/100)" || { bad "cfm-fleet ohne bpdu:cm1"; echo "$out" | tail -2; }
s1=$(r 1 ':put [/system/script/get cfm-fleet source]' | md5sum); mgr ':global cfmNotifyTick; $cfmNotifyTick' >/dev/null
[ "$(r 1 ':put [/system/script/get cfm-fleet source]' | md5sum)" = "$s1" ] && ok "cfm-fleet: ohne Änderung nicht neu geschrieben" || bad "cfm-fleet ändert sich ohne Anlass"
# zurück: trunk, Port einmal aus und an (RouterOS gibt ihn sonst nicht frei)
mgr ':global e2eH18; /file/set [/file/find name="cfm/work/hosts/cm1.rsc"] contents=$e2eH18' >/dev/null
rv=$(mgr '$cfmRelease msg=" BPDU-Guard zurück" all=yes' | grep -o 'Release v[0-9]*' | tr -dc 0-9)
agentwait 1 "$rv" cm1 || bad "cm1 Apply v$rv (zurück)"
r 1 '/interface/bridge/port/disable [find interface=ether2]; :delay 1s; /interface/bridge/port/enable [find interface=ether2]' >/dev/null
for _ in $(seq 1 20); do r 1 ':put [/ping 192.168.10.21 count=1]' | tail -1 | grep -qx 1 && break; sleep 3; done
r 1 '/system script run cfm-agent' >/dev/null
for _ in $(seq 1 20); do [ -z "$(stat cm1 bpdu)" ] && break; sleep 3; done
[ -z "$(stat cm1 bpdu)" ] && r 1 ':put [/ping 192.168.10.21 count=2]' | tail -1 | grep -q '[12]' && ok "cm1/ether2 wieder frei: kein bpdu im Status, sw1 erreichbar" || bad "cm1/ether2 nach dem Zurückstellen: bpdu='$(stat cm1 bpdu)'"


echo; echo "Ergebnis: $pass ok, $fail fehlgeschlagen"; [ $fail -eq 0 ]
