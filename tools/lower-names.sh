#!/usr/bin/env bash
# Dateinamen der Geräte einmal klein schreiben (TODO 103, DM1.3.1): Seit dem Framework vom 2026-11-30 bildet der
# Manager state/<name>/, meta/keys/<name>.pem und work/hosts/<name>.rsc mit Kleinbuchstaben aus dem Inventarnamen
# (Inventar, Identity und Meldungen behalten die Schreibweise). Dieses Skript benennt vorhandene Ordner und Dateien
# per SFTP um. Ablauf an einem Standort: Framework hochladen (upload-seed.sh), dieses Skript am Primary, $cfmRelease;
# hat der Backup-Manager das Release angewendet, das Skript auch dort (sein Spiegel legt sonst Reste nicht weg).
#   tools/lower-names.sh admin@192.168.10.2 [--port 22] [--base cfm] [--dry-run] [--no-reload]
# Vorher lädt es die Manager-Module neu (/system script run cfm-mgr), damit der laufende Manager nicht wieder
# Ordner in alter Schreibweise anlegt; --no-reload lässt das aus. Gibt es Ordner in beiden Schreibweisen (der neue
# Manager hat schon geschrieben), wandern die Dateien, die im kleinen fehlen, dorthin, der Rest des alten wird
# gelöscht (die kleinen sind neuer). Bei Dateien in beiden Schreibweisen: gleicher Inhalt -> alte weg, sonst Abbruch
# für diese Datei mit Meldung. Archive (archive/v*) bleiben, wie sie sind: $cfmRollback schreibt Hostfiles klein.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd); . "$root/tools/i18n.sh"
[ $# -ge 1 ] || { t TOL001 >&2; exit 1; }
dest=$1; shift
port=22; base=cfm; dry=""; reload=1
while [ $# -gt 0 ]; do case $1 in
  --port) port=$2; shift 2;; --base) base=$2; shift 2;; --dry-run) dry=1; shift;; --no-reload) reload=""; shift;;
  *) t TOL002 a="$1" >&2; exit 1;; esac; done
sf() { sftp -q -b - -P "$port" ${SFTP_OPTS:-} "$dest"; }
sshc() { ssh -p "$port" ${SSH_OPTS:-} -o BatchMode=yes "$dest" "$1"; }
lower() { printf '%s' "$1" | tr 'A-Z' 'a-z'; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
if [ -n "$reload" ] && [ -z "$dry" ]; then
  sshc '/system script run cfm-mgr' >/dev/null 2>&1 && t TLN001 || t TLN002 >&2
fi
# ls -l: Typ (d/-) und Name je Zeile; fehlende Verzeichnisse (z.B. work/hosts beim Backup) sind kein Fehler
liste() { printf -- '-ls -l %s\n' "$1" | sf 2>/dev/null | tr -d '\r' | grep -E '^[d-]' | awk '{t=substr($1,1,1); $1=$2=$3=$4=$5=$6=$7=$8=""; sub(/^ +/,""); print t" "$0}' || true; }
ops=""; n=0; konflikt=0
add() { ops="$ops$1"$'\n'; }
hat() { awk -v n="$1" '{ sub(/^[d-] /, ""); if ($0 == n) f = 1 } END { exit !f }' "$2"; }
for dir in state meta/keys work/hosts; do
  liste "$base/$dir" > "$tmp/l"
  while read -r t name; do
    [ -n "$name" ] || continue
    l=$(lower "$name"); [ "$l" = "$name" ] && continue
    n=$((n + 1)); src="$base/$dir/$name"; dst="$base/$dir/$l"
    if ! hat "$l" "$tmp/l"; then
      echo "  $dir/$name -> $l"; add "rename $src $dst"; continue
    fi
    if [ "$t" = d ]; then
      liste "$src" > "$tmp/a"; liste "$dst" > "$tmp/b"
      while read -r t2 f; do
        [ -n "$f" ] || continue
        if hat "$f" "$tmp/b"; then add "-rm $src/$f"; else add "rename $src/$f $dst/$f"; fi
      done < "$tmp/a"
      add "-rmdir $src"; t TLN003 dir="$dir" name="$name" l="$l" l2="$l"
    else
      mkdir -p "$tmp/c"; printf 'get %s %s/c/alt\nget %s %s/c/neu\n' "$src" "$tmp" "$dst" "$tmp" | sf >/dev/null 2>&1 || true
      if cmp -s "$tmp/c/alt" "$tmp/c/neu"; then add "-rm $src"; t TLN004 dir="$dir" name="$name" l="$l"
      else t TLN005 dir="$dir" name="$name" l="$l" >&2; konflikt=$((konflikt + 1)); fi
    fi
  done < "$tmp/l"
done
if [ "$n" = 0 ]; then t TLN006 d="$dest" b="$base"; exit 0; fi
if [ -n "$dry" ]; then t TLN007 n="$n"; exit 0; fi
printf '%s' "$ops" | sf >/dev/null 2>"$tmp/err" || { t TLN008 >&2; cat "$tmp/err" >&2; exit 1; }
: > "$tmp/rest"
for dir in state meta/keys work/hosts; do
  liste "$base/$dir" > "$tmp/l"
  while read -r t name; do
    if [ -n "$name" ] && [ "$(lower "$name")" != "$name" ]; then t TLN009 dir="$dir" name="$name" | tee -a "$tmp/rest"; fi
  done < "$tmp/l"
done
rest=$(grep -c . "$tmp/rest" || true)
t TLN010 n="$((n - konflikt))" r="$rest" k="$konflikt"
[ "$rest" = 0 ] && [ "$konflikt" = 0 ]
