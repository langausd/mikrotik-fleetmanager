#!/usr/bin/env bash
# CHR test lab for the cfm framework.
#   ./lab.sh start [n]   starts n VMs (default 3: cm1, cm2, dev1)
#   ./lab.sh stop        stops all VMs
#   ./lab.sh ssh <i> [cmd...]   SSH to VM i (1..n), interactive without cmd
#   ./lab.sh put <i> <local> [remote]   upload a file over SFTP
#   ./lab.sh save <name>  snapshot of all running VMs including RAM (in vm<i>.qcow2), they are off afterwards;
#                         LOADVM=<name> ./lab.sh start [n] goes on exactly there
#   ./lab.sh status
#
# Network: nic0 = QEMU user net (ether1, DHCP 10.0.2.x, SSH forward to 22<i>0; 10.0.2.100:80 leads to
#       127.0.0.1:LABPORT+90 on the host, where tools/upgrade-mirror.py listens in the test, DV1.5; 10.0.2.101:22 leads to
#       LABPORT+91, the SSH server that plays the Git host, DS2.4),
#       star: vm1 ether2..etherN <-> vm2..vmN ether2 (trunks), other topologies with LABLINKS (topo()).
#       vm1 has to start first (listens), "start" starts in this order.
# Needs a CHR image (raw .img) in $CHR_IMG or in the working directory $LAB.
set -euo pipefail
# VM disks deliberately NOT in the project directory (which may be synchronized)
LAB=${LAB:-${XDG_CACHE_HOME:-$HOME/.cache}/cfm-chr-lab}
CHR_IMG=${CHR_IMG:-$(ls "$LAB"/chr-*.img 2>/dev/null | sort -V | tail -1 || true)}
KEY="$LAB/lab_key"
MEM=${MEM:-256}
# Port bases: SSH forward LABPORT + 10*i, sockets of the star topology LABSOCK + i. Two labs side by side need values of
# their own and a LAB directory of their own.
export LABPORT=${LABPORT:-2200} LABSOCK=${LABSOCK:-12000}
mkdir -p "$LAB"

port() { echo $((LABPORT + $1 * 10)); }
# Forwarding 10.0.2.100:80 -> host LABPORT+90 (mirror for the built-in update) and 10.0.2.101:22 -> LABPORT+91 (Git host),
# only with nc
gfwd() { command -v nc >/dev/null && echo ",guestfwd=tcp:10.0.2.100:80-cmd:nc 127.0.0.1 $((LABPORT + 90)),guestfwd=tcp:10.0.2.101:22-cmd:nc 127.0.0.1 $((LABPORT + 91))"; }

# Topology: point-to-point links (TCP socket), default star: vm1 (manager) has ether2..etherN to vm2..vmN (ether2 each).
# LABLINKS="1-2 2-3 2-3 2-4 3-4" sets the links freely (per link a pair of VM numbers, smaller one first; twice = two
# cables); per VM the ports count from ether2 on in the order of the list. Not a multicast hub: that mirrors every VM
# its own frames back, RSTP then sees a loop and blocks the port.
links() { # links <number>
  if [ -n "${LABLINKS:-}" ]; then echo "$LABLINKS"; else local j; for j in $(seq 2 "$1"); do printf '1-%s ' "$j"; done; fi
}
topo() { # topo <vm> <number>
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

askpass() { # empty password for fresh CHRs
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
  cd "$LAB"   # relative socket paths (Unix sockets at most 108 characters)
  # if the memory is not enough, the kernel ends VMs without a word - in the test it then says "not reachable"
  free=$(awk '/MemAvailable/ {print int($2 / 1024)}' /proc/meminfo 2>/dev/null || echo 0)
  [ "$free" = 0 ] || [ "$free" -gt $((n * (MEM + 60))) ] || echo "warning: only $free MB of memory free for $n VMs" >&2
  # full disk: QEMU pauses the VMs in the middle of a run, and the computer stands still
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
  # wait for the end of every VM: a "start" right after it would otherwise still find the old VM at the socket ports
  # (vm1 listens) or at the SSH forward
  for p in "$LAB"/vm*.pid; do
    [ -f "$p" ] || continue; pid=$(cat "$p")
    kill "$pid" 2>/dev/null || true
    for _ in $(seq 1 50); do kill -0 "$pid" 2>/dev/null || break; sleep 0.2; done
    kill -9 "$pid" 2>/dev/null || true
    rm -f "$p"
  done; echo stopped ;;
save)
  # first pause all, then save: this way the states of the VMs match each other (open connections, clock)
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
  # Key login preferred, otherwise an empty password with SSH_ASKPASS
  SSH_ASKPASS="$LAB/askpass" SSH_ASKPASS_REQUIRE=force \
    ssh $(sshopts "$i") -i "$KEY" admin@127.0.0.1 "$@" ;;
put)
  i=$2; src=$3; dst=${4:-$(basename "$3")}; askpass
  SSH_ASKPASS="$LAB/askpass" SSH_ASKPASS_REQUIRE=force \
    sftp -q -P "$(port "$i")" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR \
    -i "$KEY" admin@127.0.0.1 <<< "put $src $dst" ;;
*) sed -n '2,14p' "$0"; exit 1 ;;
esac
