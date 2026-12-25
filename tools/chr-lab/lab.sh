#!/usr/bin/env bash
# CHR-Testlabor für das cfm-Framework.
#   ./lab.sh start [n]   startet n VMs (default 3: cm1, cm2, dev1)
#   ./lab.sh stop        stoppt alle VMs
#   ./lab.sh ssh <i> [cmd...]   SSH auf VM i (1..n), ohne cmd interaktiv
#   ./lab.sh put <i> <local> [remote]   Datei per SFTP hochladen
#   ./lab.sh save <name>  Schnappschuss aller laufenden VMs samt RAM (in vm<i>.qcow2), danach sind sie aus;
#                         LOADVM=<name> ./lab.sh start [n] macht genau dort weiter
#   ./lab.sh status
#
# Netz: nic0 = QEMU-User-Net (ether1, DHCP 10.0.2.x, SSH-Forward auf 22<i>0; 10.0.2.100:80 führt zu
#       127.0.0.1:LABPORT+90 auf dem Host, dort lauscht im Test tools/upgrade-mirror.py, DV1.5),
#       Stern: vm1 ether2..etherN <-> vm2..vmN ether2 (Trunks), andere Topologien per LABLINKS (topo()).
#       vm1 muss zuerst starten (lauscht), "start" startet in dieser Reihenfolge.
# Voraussetzung: CHR-Image (raw .img) in $CHR_IMG oder im Arbeitsverzeichnis $LAB.
set -euo pipefail
# VM-Disks bewusst NICHT im (evtl. synchronisierten) Projektverzeichnis
LAB=${LAB:-${XDG_CACHE_HOME:-$HOME/.cache}/cfm-chr-lab}
CHR_IMG=${CHR_IMG:-$(ls "$LAB"/chr-*.img 2>/dev/null | sort -V | tail -1 || true)}
KEY="$LAB/lab_key"
MEM=${MEM:-256}
# Port-Basen: SSH-Forward LABPORT + 10*i, Sockets der Stern-Topologie LABSOCK + i. Zwei Labore
# nebeneinander brauchen eigene Werte und ein eigenes LAB-Verzeichnis.
export LABPORT=${LABPORT:-2200} LABSOCK=${LABSOCK:-12000}
mkdir -p "$LAB"

port() { echo $((LABPORT + $1 * 10)); }
# Weiterleitung 10.0.2.100:80 -> Host LABPORT+90 (Spiegel für das eingebaute Update), nur mit nc
gfwd() { command -v nc >/dev/null && echo ",guestfwd=tcp:10.0.2.100:80-cmd:nc 127.0.0.1 $((LABPORT + 90))"; }

# Topologie: Punkt-zu-Punkt-Links (TCP-Socket), Standard Stern: vm1 (Manager) hat ether2..etherN
# zu vm2..vmN (je ether2). LABLINKS="1-2 2-3 2-3 2-4 3-4" legt die Links frei fest (je Link ein
# Paar VM-Nummern, kleinere zuerst; doppelt = zwei Kabel); die Ports zählen je VM in der Reihenfolge
# der Liste ab ether2. Kein Multicast-Hub: der spiegelt jeder VM ihre eigenen Frames zurück, RSTP
# sieht dann eine Schleife und blockiert den Port.
links() { # links <anzahl>
  if [ -n "${LABLINKS:-}" ]; then echo "$LABLINKS"; else local j; for j in $(seq 2 "$1"); do printf '1-%s ' "$j"; done; fi
}
topo() { # topo <vm> <anzahl>
  local i=$1 n=$2 l a b k=0 e=1 m args=""
  for l in $(links "$n"); do
    k=$((k + 1)); a=${l%-*}; b=${l#*-}
    [ "$a" -lt "$b" ] || { echo "LABLINKS: $l - smaller VM first (it listens and starts earlier)" >&2; exit 1; }
    [ "$a" = "$i" ] || [ "$b" = "$i" ] || continue
    e=$((e + 1)); m=connect; [ "$a" = "$i" ] && m=listen
    args="$args -netdev socket,id=t$k,$m=127.0.0.1:$((LABSOCK + k)) -device ${LABNIC:-virtio-net-pci},netdev=t$k,mac=$(printf '52:54:00:00:%02x:%02x' "$i" "$e")"
  done
  echo "$args"
}

askpass() { # leeres Passwort fuer frische CHRs
  printf '#!/bin/sh\necho "%s"\n' "${LAB_PASS:-}" > "$LAB/askpass"; chmod +x "$LAB/askpass"
}

sshopts() {
  echo "-p $(port "$1") -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=5"
}

case "${1:-}" in
start)
  n=${2:-3}
  [ -f "$CHR_IMG" ] || { echo "CHR image missing (CHR_IMG=$CHR_IMG)"; exit 1; }
  [ -f "$KEY" ] || ssh-keygen -q -t ed25519 -N "" -f "$KEY"
  cd "$LAB"   # relative Socket-Pfade (Unix-Sockets max. 108 Zeichen)
  # reicht der Arbeitsspeicher nicht, beendet der Kernel VMs ohne ein Wort - im Test heißt es dann "not reachable"
  free=$(awk '/MemAvailable/ {print int($2 / 1024)}' /proc/meminfo 2>/dev/null || echo 0)
  [ "$free" = 0 ] || [ "$free" -gt $((n * (MEM + 60))) ] || echo "warning: only $free MB of memory free for $n VMs" >&2
  # volle Platte: QEMU hält die VMs mitten im Lauf an, und der Rechner steht
  avail=$(df -Pm "$LAB" | awk 'NR == 2 {print $4}')
  [ "${avail:-9999}" -gt 2000 ] || { echo "only $avail MB free in $LAB - clean up old labs first" >&2; exit 1; }
  for i in $(seq 1 "$n"); do
    disk="$LAB/vm$i.qcow2"
    [ -f "$disk" ] || qemu-img create -q -f qcow2 -b "$CHR_IMG" -F raw "$disk"
    if [ -f "$LAB/vm$i.pid" ] && kill -0 "$(cat "$LAB/vm$i.pid")" 2>/dev/null; then echo "vm$i already running"; continue; fi
    qemu-system-x86_64 -enable-kvm -m "$MEM" -smp 1 -name "cfm-vm$i" \
      -drive file="$disk",format=qcow2,if=virtio \
      -netdev "user,id=n0,hostfwd=tcp:127.0.0.1:$(port "$i")-:22,hostfwd=tcp:127.0.0.1:$(( $(port "$i") + 8 ))-:8728$(gfwd)" \
      -device virtio-net-pci,netdev=n0,mac=52:54:00:00:0$i:01 \
      $(topo "$i" "$n") \
      -serial unix:"vm$i.serial",server,nowait -monitor unix:"vm$i.mon",server,nowait \
      ${LOADVM:+-loadvm "$LOADVM"} -display none -daemonize -pidfile "vm$i.pid" \
      || { echo "vm$i: start failed - LABPORT $LABPORT or LABSOCK $LABSOCK already used by another lab?" >&2; exit 1; }
    echo "vm$i started (ssh port $(port "$i"))"
  done ;;
stop)
  # auf das Ende jeder VM warten: ein direkt folgendes "start" fände sonst noch die alte
  # VM an den Socket-Ports (vm1 lauscht) bzw. am SSH-Forward
  for p in "$LAB"/vm*.pid; do
    [ -f "$p" ] || continue; pid=$(cat "$p")
    kill "$pid" 2>/dev/null || true
    for _ in $(seq 1 50); do kill -0 "$pid" 2>/dev/null || break; sleep 0.2; done
    kill -9 "$pid" 2>/dev/null || true
    rm -f "$p"
  done; echo stopped ;;
save)
  # erst alle anhalten, dann sichern: So passen die Stände der VMs zueinander (offene Verbindungen, Uhr)
  name=${2:?name}; cd "$LAB"
  python3 - "$name" vm*.pid <<'PY'
import os, socket, sys, time
name, vms = sys.argv[1], []
for p in sys.argv[2:]:
    try:
        os.kill(int(open(p).read()), 0)
    except (OSError, ValueError):
        continue
    c = socket.socket(socket.AF_UNIX); c.connect(p[:-4] + ".mon"); c.settimeout(300)
    vms.append((p[:-4], c))
def cmd(c, t):
    if t:
        c.sendall(t.encode() + b"\n")
    b = b""
    while not b.rstrip().endswith(b"(qemu)"):
        d = c.recv(65536)
        if not d:
            break
        b += d
    return b.decode(errors="replace")
for v, c in vms:
    cmd(c, "")
for v, c in vms:
    cmd(c, "stop")
for v, c in vms:
    o = cmd(c, "savevm " + name)
    if "rror" in o:
        sys.exit("%s: %s" % (v, o))
for v, c in vms:
    c.sendall(b"quit\n")
time.sleep(1)
print("saved %s: %s" % (name, " ".join(v for v, c in vms)))
PY
  rm -f vm*.pid ;;
status)
  for p in "$LAB"/vm*.pid; do [ -f "$p" ] || continue; i=${p##*/vm}; i=${i%.pid}
    kill -0 "$(cat "$p")" 2>/dev/null && echo "vm$i up (port $(port "$i"))" || echo "vm$i down"; done ;;
ssh)
  i=$2; shift 2; askpass
  # Key-Login bevorzugt, sonst leeres Passwort per SSH_ASKPASS
  SSH_ASKPASS="$LAB/askpass" SSH_ASKPASS_REQUIRE=force \
    ssh $(sshopts "$i") -i "$KEY" admin@127.0.0.1 "$@" ;;
put)
  i=$2; src=$3; dst=${4:-$(basename "$3")}; askpass
  SSH_ASKPASS="$LAB/askpass" SSH_ASKPASS_REQUIRE=force \
    sftp -q -P "$(port "$i")" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR \
    -i "$KEY" admin@127.0.0.1 <<< "put $src $dst" ;;
*) sed -n '2,14p' "$0"; exit 1 ;;
esac
