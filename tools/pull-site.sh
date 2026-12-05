#!/usr/bin/env bash
# Holt die Site-Daten vom Manager ins Overlay (DT2.2): Der Manager führt sie (bearbeitet mit dem
# cfm-Editor, tools/editor/, oder per /file edit), das Overlay ist Sicherung und Referenz. Geholt werden die Dateien
# direkt in work/ (global.rsc, vlans.rsc, …, authorized_keys.<user>), work/hosts/ und
# meta/inventory.rsc; lib/, roles/ und web/ (Framework-Code) bleiben, wie sie sind.
#   tools/pull-site.sh admin@192.168.10.2 --overlay site [--port 22] [--base cfm] [--dry-run]
# Geänderte lokale Dateien bleiben als <datei>~ liegen (upload-seed.sh lädt sie nie hoch), Dateien
# nur im Overlay werden genannt, nicht gelöscht. --dry-run zeigt nur die Unterschiede.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd); . "$root/tools/i18n.sh"
[ $# -ge 1 ] || { t TOL001 >&2; exit 1; }
dest=$1; shift
port=22; overlay=""; base=cfm; dry=""
while [ $# -gt 0 ]; do case $1 in
  --port) port=$2; shift 2;; --overlay) overlay=$2; shift 2;; --base) base=$2; shift 2;;
  --dry-run) dry=1; shift;;
  *) t TOL002 a="$1"; exit 1;; esac; done
[ -n "$overlay" ] || { t TPS001; exit 1; }
[ -d "$overlay" ] || { t TPS002 d="$overlay"; exit 1; }
t_lang "" "$overlay"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
sf() { sftp -q -b - -P "$port" ${SFTP_OPTS:-} "$dest"; }
# Liste: RouterOS nennt bei "ls -1" den Pfad samt Verzeichnis; hosts/, lib/, roles/, web/ sind Verzeichnisse
if ! printf 'ls -1 %s/work\nls -1 %s/work/hosts\n' "$base" "$base" | sf > "$tmp/ls" 2>/dev/null; then
  t TOL003 dest="$dest" port="$port" >&2
  exit 1
fi
tr -d '\r' < "$tmp/ls" | grep -v '^sftp>' | sed "s|^/*$base/work/||" \
  | grep -vE '^(hosts|lib|roles|web)$' | grep -vE '(^|/)\.' | sort > "$tmp/liste" || true
[ -s "$tmp/liste" ] || { t TPS003 dest="$dest" b="$base" >&2; exit 1; }
mkdir -p "$tmp/work/hosts" "$tmp/meta"
{ sed "s|.*|get $base/work/& $tmp/work/&|" "$tmp/liste"; echo "-get $base/meta/inventory.rsc $tmp/meta/inventory.rsc"; } \
  | sf >/dev/null 2>&1 || { t TPS004 >&2; exit 1; }
neu=""; anders=""; gleich=0; klein=""
while IFS= read -r f; do
  case $f in meta/*) src="$tmp/$f";; *) src="$tmp/work/$f";; esac
  [ -f "$src" ] || continue
  dst="$overlay/$f"
  # Hostfiles klein (TODO 103): liegt im Overlay noch hosts/hAP-Flur.rsc, wird es zu hosts/hap-flur.rsc
  case $f in hosts/*)
    if [ ! -f "$dst" ]; then
      for o in "$overlay"/hosts/*; do
        [ -f "$o" ] || continue
        if [ "$(basename "$o" | tr 'A-Z' 'a-z')" = "${f#hosts/}" ]; then
          klein="$klein ${o#"$overlay"/}"; [ -n "$dry" ] || mv "$o" "$dst"; [ -n "$dry" ] && dst="$o"; break
        fi
      done
    fi;;
  esac
  if [ ! -f "$dst" ]; then neu="$neu $f"
  elif cmp -s "$src" "$dst"; then gleich=$((gleich + 1)); continue
  else anders="$anders $f"; [ -n "$dry" ] || cp -p "$dst" "$dst~"
  fi
  [ -n "$dry" ] || { mkdir -p "$(dirname "$dst")"; cp "$src" "$dst"; }
done < <(cat "$tmp/liste"; echo "meta/inventory.rsc")
# nur im Overlay (auf dem Manager gelöscht oder nie hochgeladen)
nurlokal=""
for d in "$overlay"/*.rsc "$overlay"/authorized_keys.* "$overlay"/hosts/*; do
  [ -f "$d" ] || continue
  f=${d#"$overlay"/}
  case $f in *~|bootstrap*.rsc) continue;; esac
  case $f in hosts/*) fl="hosts/$(printf '%s' "${f#hosts/}" | tr 'A-Z' 'a-z')";; *) fl=$f;; esac
  grep -qxF "$fl" "$tmp/liste" || nurlokal="$nurlokal $f"
done
pre=""; [ -n "$dry" ] && pre="(--dry-run) "
t TPS006 p="$pre" n="$gleich"
if [ -n "$anders" ]; then t TPS007 p="$pre" l="$anders"; [ -n "$dry" ] || t TPS008; fi
if [ -n "$klein" ]; then t TPS009 p="$pre" l="$klein"; fi
if [ -n "$neu" ]; then t TPS010 p="$pre" l="$neu"; fi
if [ -n "$nurlokal" ]; then t TPS011 l="$nurlokal"; fi
