#!/usr/bin/env bash
# wg-client-setup.sh – create the WireGuard connection for the cfm admin network with NetworkManager
# (nmcli instead of the GNOME panel). Two steps, because client and server key need each
# other:
#
#   1) Once: create a key pair and print the public key – it goes into
#      site/wireguard.rsc at peers.<name>.pubkey (then $cfmRelease + $cfmPromote):
#        tools/wg-client-setup.sh genkey [--keyfile ~/.config/wireguard/cfm-mgmt.key]
#
#   2) As soon as the router (cm1) has applied the role, get its public key
#      (on cm1: /interface/wireguard/print) and create the NetworkManager connection:
#        tools/wg-client-setup.sh connect --name cfm-mgmt \
#          --endpoint 203.0.113.10:13231 --server-pubkey <PUBKEY-CM1> \
#          --address 192.168.250.2/32 --allowed-ips 192.168.250.0/24,192.168.10.0/24 \
#          [--keyfile ~/.config/wireguard/cfm-mgmt.key] [--keepalive 25]
#
# Choose the address to match peers.<name>.addr in wireguard.rsc (host part in the WireGuard
# subnet "net", e.g. addr=2 -> 192.168.250.2/32); allowed-ips = this subnet plus the networks
# that should be reachable through the router (e.g. the management VLAN). The connection is created
# with `nmcli connection import type wireguard file ...` (standard wg-quick format) and not
# activated (autoconnect no) – activate it with `nmcli connection up <name>`.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd); . "$root/tools/i18n.sh"

[ $# -ge 1 ] || { t TWG001 >&2; exit 1; }
cmd=$1; shift

default_keyfile() { echo "$HOME/.config/wireguard/$1.key"; }

case $cmd in
  genkey)
    keyfile=""
    while [ $# -gt 0 ]; do case $1 in
      --keyfile) keyfile=$2; shift 2;;
      *) t TOL002 a="$1"; exit 1;; esac; done
    [ -n "$keyfile" ] || keyfile=$(default_keyfile cfm-mgmt)
    # Keys with wg from wireguard-tools, otherwise with OpenSSL (TODO 57: without root the package often cannot be
    # installed). Both are X25519: private = the last 32 bytes of the PKCS#8 DER from OpenSSL; public = read the private
    # key with a fixed PKCS#8 header, the last 32 bytes of the public part. connect only needs nmcli.
    if command -v wg >/dev/null; then
      gen() { wg genkey; }
      pub() { wg pubkey; }
    elif command -v openssl >/dev/null; then
      gen() { openssl genpkey -algorithm X25519 -outform DER | tail -c 32 | base64; }
      pub() { { printf '\x30\x2e\x02\x01\x00\x30\x05\x06\x03\x2b\x65\x6e\x04\x22\x04\x20'; base64 -d; } \
                | openssl pkey -inform DER -pubout -outform DER | tail -c 32 | base64; }
    else
      t TWG002 >&2; exit 1
    fi
    mkdir -p "$(dirname "$keyfile")"
    if [ -f "$keyfile" ]; then
      t TWG003 f="$keyfile" >&2
    else
      (umask 077 && gen > "$keyfile")
      t TWG004 f="$keyfile" >&2
    fi
    t TWG005
    pub < "$keyfile"
    ;;
  connect)
    command -v nmcli >/dev/null || { t TWG006 >&2; exit 1; }
    name=""; endpoint=""; server_pubkey=""; address=""; allowed_ips=""; keyfile=""; keepalive=25
    while [ $# -gt 0 ]; do case $1 in
      --name) name=$2; shift 2;;
      --endpoint) endpoint=$2; shift 2;;
      --server-pubkey) server_pubkey=$2; shift 2;;
      --address) address=$2; shift 2;;
      --allowed-ips) allowed_ips=$2; shift 2;;
      --keyfile) keyfile=$2; shift 2;;
      --keepalive) keepalive=$2; shift 2;;
      *) t TOL002 a="$1"; exit 1;; esac; done
    for o in name endpoint server_pubkey address allowed_ips; do
      [ -n "${!o}" ] || { t TWG007 o="--$(echo $o | tr _ -)" >&2; exit 1; }
    done
    [ -n "$keyfile" ] || keyfile=$(default_keyfile "$name")
    [ -f "$keyfile" ] || { t TWG008 f="$keyfile" f2="$keyfile" >&2; exit 1; }

    tmpdir=$(mktemp -d); trap 'rm -rf "$tmpdir"' EXIT
    conf="$tmpdir/$name.conf"
    {
      echo "[Interface]"
      echo "PrivateKey = $(cat "$keyfile")"
      echo "Address = $address"
      echo
      echo "[Peer]"
      echo "PublicKey = $server_pubkey"
      echo "Endpoint = $endpoint"
      echo "AllowedIPs = $allowed_ips"
      echo "PersistentKeepalive = $keepalive"
    } > "$conf"

    if nmcli -t -f NAME connection show | grep -qx "$name"; then
      nmcli connection delete "$name" >/dev/null
      t TWG009 n="$name" >&2
    fi
    nmcli connection import type wireguard file "$conf" >/dev/null
    nmcli connection modify "$name" connection.autoconnect no
    t TWG010 n="$name" n2="$name"
    ;;
  *) t TWG011 c="$cmd"; exit 1;;
esac
