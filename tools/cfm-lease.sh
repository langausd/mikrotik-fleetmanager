#!/usr/bin/env bash
# cfm-lease.sh – feste Lease von außen eintragen (TODO 102, DN1.3; global.rsc lease am Manager)
#   cfm-lease.sh [-r] [-k <key>] [-p <port>] <user@manager> add name=<n> vlan=<vid> [mac=..] [ip=..] [wifi=yes] [allow=a,b] [acme=yes] [release=no]
#   cfm-lease.sh … del name=<n> | list [vlan=<vid>]
#   -r   per REST (https://<manager>[:port]/rest/execute, Passwort aus CFM_LEASE_PW) statt SSH; -k = SSH-Schlüssel
#   -c <ca.pem>  CA für das Zertifikat des Managers (REST), -i = Zertifikat nicht prüfen
# Ausgabe: die Zeilen des Managers (LEASE …, RELEASE …, CNAME …, RESULT …; vor cfm 0.9.0 ERGEBNIS). Exit-Code 0 bei "RESULT ok", sonst 1.
# --- cfm-i18n: erzeugt von tools/i18n.py embed aus cfm/i18n/*.tsv, nicht von Hand ändern ---
_CFM_LANGS='de en'
_cfm_text() {
  case "$1" in
    de:TLC001) printf '%s' 'unzulässige Zeichen in den Argumenten';;
    de:TLC002) printf '%s' 'CFM_LEASE_PW fehlt (Passwort des Users)';;
    de:TLC003) printf '%s' 'Antwort gehört zu einem anderen Aufruf (zwei Aufrufe gleichzeitig) – später noch einmal';;
    en:TLC001) printf '%s' 'invalid characters in the arguments';;
    en:TLC002) printf '%s' 'CFM_LEASE_PW missing (password of the user)';;
    en:TLC003) printf '%s' 'answer belongs to another call (two calls at the same time) – try again later';;
    *) printf '%s' "${1#*:}";;
  esac
}
# Sprache: CFM_LANG (Umgebung oder Konfiguration), release-lang neben tools/, Locale (de_* -> de, sonst en)
_cfm_lang() {
  local c rl
  rl="$(dirname "$(dirname "$(readlink -f "$0" 2>/dev/null || echo "$0")")")/release-lang"
  for c in "${1:-}" "${CFM_LANG:-}" "$(cat "$rl" 2>/dev/null || true)" \
           "$(case "${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}" in de*) echo de;; *) echo en;; esac)"; do
    case " $_CFM_LANGS " in *" $c "*) echo "$c"; return;; esac
  done
  echo en
}
CFM_L=$(_cfm_lang)
# T ID [name=wert ...] - Text der ID in $CFM_L, Platzhalter {name} ersetzt
T() {
  local id=$1 t kv k
  shift
  t=$(_cfm_text "$CFM_L:$id")
  for kv in "$@"; do k=${kv%%=*}; t=${t//"{$k}"/${kv#*=}}; done
  t=${t//"{{"/"{"}; printf '%s' "${t//"}}"/"}"}"
}
# --- cfm-i18n Ende ---
set -uo pipefail
rest=0; key=""; port=""; ca=""; ins=0
while getopts "rk:p:c:i" o; do case $o in r) rest=1;; k) key=$OPTARG;; p) port=$OPTARG;; c) ca=$OPTARG;; i) ins=1;; *) exit 2;; esac; done
shift $((OPTIND - 1))
[ $# -ge 2 ] || { sed -n '2,7p' "$0"; exit 2; }
dest=$1; shift
args="$*"
# nur Zeichen, die auch der Manager annimmt (er prüft selbst noch einmal)
[[ "$args" =~ ^[A-Za-z0-9:._@*,=\ -]+$ ]] || { echo "RESULT error: $(T TLC001)"; exit 2; }
cmd=":global cfmLeaseArg \"$args\"; /system script run cfm-lease"
if [ $rest = 1 ]; then
  [ -n "${CFM_LEASE_PW:-}" ] || { echo "RESULT error: $(T TLC002)"; exit 2; }
  user=${dest%@*}; host=${dest#*@}; [ -n "$port" ] && host="$host:$port"
  # Zugangsdaten per curl-Konfiguration auf stdin, nicht als Argument (sonst in der Prozessliste sichtbar)
  pw=${CFM_LEASE_PW//\\/\\\\}; pw=${pw//\"/\\\"}; u=${user//\\/\\\\}; u=${u//\"/\\\"}
  opt=(-sS --max-time 120 -K - -H "content-type: application/json")
  [ -n "$ca" ] && opt+=(--cacert "$ca"); [ $ins = 1 ] && opt+=(-k)
  body=$(python3 -c 'import json,sys; print(json.dumps({"script": sys.argv[1], "as-string": ""}))' "$cmd")
  out=$(printf 'user = "%s:%s"\n' "$u" "$pw" | curl "${opt[@]}" -d "$body" "https://$host/rest/execute" | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d.get("ret", d.get("message", d)) if isinstance(d, dict) else d)')
else
  opt=(-o BatchMode=yes -o ConnectTimeout=10)
  [ -n "$key" ] && opt+=(-i "$key"); [ -n "$port" ] && opt+=(-p "$port")
  out=$(ssh "${opt[@]}" "$dest" "$cmd" 2>&1)
fi
out=$(printf '%s\n' "$out" | tr -d '\r')
printf '%s\n' "$out"
grep -Eq "^(RESULT|ERGEBNIS) ok" <<<"$out" || exit 1
# Zwei Aufrufe zugleich teilen sich am Manager die Übergabe (cfmLeaseArg): add/del nur gelten lassen, wenn die
# Antwort den angefragten Namen trägt
n=$(sed -n 's/.*\bname=\([^ ]*\).*/\1/p' <<<"$args")
case "$1" in add|del)
  [ -z "$n" ] || grep -Eq "^LEASE [a-z]+ .*name=$n( |$)" <<<"$out" || { echo "RESULT error: $(T TLC003)"; exit 1; } ;;
esac
