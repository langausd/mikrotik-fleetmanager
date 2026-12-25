#!/usr/bin/env bash
# Lädt die Vorlage (cfm/work + cfm/meta) auf den Primary-Manager.
# Danach ist der Manager die Source of Truth – dieses Verzeichnis nur noch Referenz (DG1.2). Die
# Site-Daten (global.rsc, vlans.rsc, … , hosts/, authorized_keys.<user>) pflegt der Manager selbst
# (z.B. im WebFig-Terminal per /file/edit); ein normaler Upload bringt nur den Framework-Code
# (lib/, roles/), tools/pull-site.sh holt die Site-Daten als Sicherung ins Overlay (DT2.2).
#   tools/upload-seed.sh admin@192.168.10.2 [--port 22] [--overlay DIR] [--base cfm] [--site]
#                        [--seed-inventory [--force]] [--bootstrap DATEI] [--all-features] [--lang de|en]
#                        [--keep-comments]
# --lang:   language of the framework texts on the devices (DG1.7.2). The code contains only message IDs; this
#           script builds the language variant in its staging directory (tools/i18n.py). Order: --lang, the
#           environment variable CFM_LANG, the file "lang" in the overlay (one line: de or en, tools/new-site.py
#           writes it). Without any of them the script stops. In a release archive (tools/release-build.py) the
#           texts are already built: its file release-lang is the default, another language is refused.
# --site:   auch die Site-Daten hochladen und damit die auf dem Manager ersetzen (vorher werden die
#           Dateien genannt, die dort anders sind). Ohne --site bleiben sie auf dem Manager unberührt.
# --overlay: Dateien aus DIR (gleiche Struktur wie cfm/work, plus meta/) überschreiben
#            die Vorlage, z.B. site/ (eigene Standortdaten, von Git ignoriert, anlegen mit
#            tools/new-site.py) oder tools/chr-lab/seed für das Testlabor. Hochgeladen werden
#            nur *.rsc (außer bootstrap*.rsc), authorized_keys.<user> und die Verzeichnisse
#            hosts/ roles/ lib/ meta/; Notizen wie STAND.md, BEFUNDE.md oder CSV-Listen bleiben lokal.
# --bootstrap: zusätzlich diese Bootstrap-Datei ins Wurzelverzeichnis des Geräts legen (nicht nach
#            work/ - dort landet nur, was an die Flotte verteilt wird). Ohne Pfad wird
#            <overlay>/bootstrap-manager.rsc genommen. Danach auf dem Gerät: /import <datei>.
# --seed-inventory: meta/inventory.rsc mit hochladen (nur beim allerersten Aufsetzen sinnvoll,
#            schließt --site ein).
#            Enthält das Inventar auf dem Gerät schon echte Seriennummern (also aufgenommene
#            Geräte), bricht das Skript ab - mit --force trotzdem überschreiben.
#            Ohne dieses Flag bleibt inventory.rsc auf dem Gerät unangetastet, weil es laut
#            eigenem Kopfkommentar "nicht versioniert, wirkt sofort" ist und von $cfmRegister/
#            $cfmEnroll live gepflegt wird – ein erneuter Upload würde echte Seriennummern/
#            Ringe wieder auf die lokale Vorlage zurücksetzen.
# Feature-Module (DG4.6, lib/<rolle>.<feature>.rsc): nur die hochladen, deren Feature die Site-Daten nutzen
#            (tools/feature-module.py); nicht gebrauchte entfernt das Skript auch auf dem Manager, sonst gingen sie
#            mit jedem Release an die Geräte. Maßgeblich sind die Site-Daten, die nach dem Upload dort gelten: die
#            des Managers, mit --site darüber die hochgeladenen. Schaltet die Site ein Feature später ein (z.B. im
#            cfm-Editor), lehnt $cfmCheck das Release ab, bis das Modul hochgeladen ist.
# --all-features: alle Feature-Module hochladen (Testlabor: es schaltet Features auf dem Manager ein).
# Vor dem Upload prüft tools/rsc-check.py alle hochzuladenden .rsc (auch die Bootstrap-Datei); bei einem
#            Fehler (z.B. Kommentar in einem Array-Literal) bricht das Skript ab, ohne etwas hochzuladen.
# --no-check: diese Prüfung überspringen.
# --keep-comments: Kommentare im Framework-Code behalten. Ohne die Option entfernt tools/rsc-strip.py in lib/ und
#            roles/ Kommentare und Einrückung (DG1.9, rund ein Drittel weniger auf jedem Gerät); die Zeilennummern
#            bleiben, Site-Daten behalten ihre Kommentare. Mit Kommentaren zum Debuggen direkt auf einem Gerät.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
# Output language (DG1.7.2): CFM_LANG, otherwise the locale; once the site language is known, that one
. "$root/tools/i18n.sh"
[ $# -ge 1 ] || { t TOL001 >&2; exit 1; }
dest=$1; shift
port=22; overlay=""; base=cfm; seed_inventory=""; bootstrap=""; force=""; site=""; all_features=""; no_check=""; lang=""
keep_comments=""
while [ $# -gt 0 ]; do case $1 in
  --port) port=$2; shift 2;; --overlay) overlay=$2; shift 2;; --base) base=$2; shift 2;;
  --seed-inventory) seed_inventory=1; site=1; shift;;
  --site) site=1; shift;;
  --force) force=1; shift;;
  --all-features) all_features=1; shift;;
  --no-check) no_check=1; shift;;
  --keep-comments) keep_comments=1; shift;;
  --lang) lang=$2; shift 2;;
  # --bootstrap ohne Pfad: Datei aus dem Overlay nehmen (erst nach dem Parsen auflösbar)
  --bootstrap) if [ $# -ge 2 ] && [ -f "$2" ]; then bootstrap=$2; shift 2; else bootstrap="-"; shift; fi;;
  *) t TOL002 a="$1"; exit 1;; esac; done
if [ "$bootstrap" = "-" ]; then
  [ -n "$overlay" ] || { t TUP003; exit 1; }
  bootstrap="$overlay/bootstrap-manager.rsc"
fi
if [ -n "$bootstrap" ] && [ ! -f "$bootstrap" ]; then t TUP004 f="$bootstrap"; exit 1; fi
# Sprache (DG1.7.2): --lang, sonst CFM_LANG, sonst <overlay>/lang - ohne Angabe kein Upload
[ -z "$lang" ] && lang=${CFM_LANG:-}
[ -z "$lang" ] && [ -n "$overlay" ] && [ -f "$overlay/lang" ] && lang=$(tr -d ' \r\n' < "$overlay/lang")
# Release-Archiv (tools/release-build.py): Texte schon eingesetzt, nur diese Sprache möglich
if [ -f "$root/release-lang" ]; then
  rl=$(tr -d ' \r\n' < "$root/release-lang")
  [ -z "$lang" ] && lang=$rl
  if [ "$lang" != "$rl" ]; then
    t TUP005 l="$lang" rl="$rl" l2="$lang" >&2
    exit 1
  fi
fi
langs=$(python3 "$root/tools/i18n.py" langs)
if [ -z "$lang" ]; then
  t TUP006 ls="$(echo $langs | tr ' ' '|')" >&2
  exit 1
fi
case " $langs " in *" $lang "*) ;; *) t TUP007 l="$lang" ls="$langs" >&2; exit 1;; esac
tl=$lang
# Anmeldung vorab prüfen: Batch-SFTP (-b) fragt kein Passwort ab und meldet ohne passenden SSH-Key nur
# "Connection closed" (TODO 29)
probe_err=$(echo "pwd" | sftp -q -b - -P "$port" ${SFTP_OPTS:-} "$dest" 2>&1 >/dev/null) || {
  t TUP008 dest="$dest" port="$port" err="$(printf '%s' "$probe_err" | tail -1)" port2="$port" dest2="$dest" >&2
  exit 1
}
# Update nur ab 0.9.2 (DG1.10): Übergänge von älteren Ständen enthält 1.0 nicht mehr. Maßgeblich ist, was die Geräte
# bekommen haben - die Versionen, die die Ringe nutzen (archive/v<N>/lib/mgr-version.rsc); ohne rings.dat ist der Manager neu
need_version=0.9.2
vd=$(mktemp -d); trap 'rm -rf "$vd"' EXIT
if printf 'get %s/meta/rings.dat %s/rings\n' "$base" "$vd" | sftp -q -b - -P "$port" ${SFTP_OPTS:-} "$dest" >/dev/null 2>&1 && [ -s "$vd/rings" ]; then
  rv=$(python3 -c 'import json, sys
r = json.load(open(sys.argv[1]))
print(*sorted({int(r[k]) for k in ("r0", "r1", "r2") if str(r.get(k, "")).isdigit()}))' "$vd/rings" 2>/dev/null || true)
  for v in $rv; do printf -- '-get %s/archive/v%s/lib/mgr-version.rsc %s/v%s\n' "$base" "$v" "$vd" "$v"; done | sftp -q -b - -P "$port" ${SFTP_OPTS:-} "$dest" >/dev/null 2>&1 || true
  old=""
  for v in $rv; do
    fv=$(sed -nE 's/^:global cfmVersion "([0-9]+\.[0-9]+\.[0-9]+).*/\1/p' "$vd/v$v" 2>/dev/null || true)
    [ -n "$fv" ] && [ "$(printf '%s\n%s\n' "$need_version" "$fv" | sort -V | head -1)" = "$need_version" ] || old="$old v$v (cfm ${fv:-?})"
  done
  if [ -n "$old" ]; then
    t TUP043 d="$dest" l="$old" n="$need_version" new="$(sed -nE 's/^:global cfmVersion "([^"( ]*).*/\1/p' "$root/cfm/work/lib/mgr-version.rsc")" >&2
    exit 1
  fi
fi
rm -rf "$vd"
stage=$(mktemp -d); trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/work" "$stage/meta"
cp -r "$root/cfm/work/." "$stage/work/"; cp -r "$root/cfm/meta/." "$stage/meta/"
if [ -n "$overlay" ]; then
  [ -d "$overlay/meta" ] && cp -r "$overlay/meta/." "$stage/meta/"
  skipped=""
  for d in "$overlay"/*; do
    n=$(basename "$d")
    case $n in
      meta|lang) ;;
      hosts|roles|lib) [ -d "$d" ] && cp -r "$d" "$stage/work/" ;;
      # die per --bootstrap gewählte Datei geht separat ins Wurzelverzeichnis, nicht nach work/
      bootstrap*.rsc) { [ -n "$bootstrap" ] && cmp -s "$d" "$bootstrap"; } || skipped="$skipped $n" ;;
      # Editor-Sicherungen (z.B. authorized_keys.alice~) nie hochladen
      *~|\#*\#) skipped="$skipped $n" ;;
      # die gemeinsame authorized_keys gilt seit DS3.3 nicht mehr ($cfmCheck lehnt sie ab)
      authorized_keys) skipped="$skipped $n"; t TUP009 >&2 ;;
      *.rsc|authorized_keys.*) [ -f "$d" ] && cp "$d" "$stage/work/" ;;
      *) skipped="$skipped $n" ;;
    esac
  done
  [ -n "$skipped" ] && t TUP010 l="$skipped"
fi
# Editor-Sicherungen auch in hosts/, roles/, lib/ (z.B. sw1.rsc~ von tools/pull-site.sh) nie hochladen
find "$stage" -type f \( -name '*~' -o -name '#*#' -o -name '.#*' \) -delete
# Direkt in work/ liegen nur Daten und SSH-Keys - alles andere (z.B. eine liegen gebliebene *.pid) bleibt hier
find "$stage/work" -maxdepth 1 -type f ! -name '*.rsc' ! -name 'authorized_keys.*' -delete
# Sprachvariante bauen (DG1.7.2): Message-IDs {%ID …%} durch die Texte der Sprache ersetzen, auch in einer
# Bootstrap-Datei mit Markern (Vorlage bootstrap/; Kopien in alten Overlays haben keine)
python3 "$root/tools/i18n.py" build --lang "$lang" "$stage" >/dev/null || { t TUP011 l="$lang" >&2; exit 1; }
if [ -n "$bootstrap" ] && grep -q '{%' "$bootstrap"; then
  mkdir -p "$stage/bootstrap"; cp "$bootstrap" "$stage/bootstrap/"; bootstrap="$stage/bootstrap/$(basename "$bootstrap")"
  python3 "$root/tools/i18n.py" build --lang "$lang" "$stage/bootstrap" >/dev/null || { t TUP012 >&2; exit 1; }
fi
t TUP013 l="$lang"
# Version des Frameworks (TODO 106): Git-Stand an $cfmVersion hängen, damit $cfmStatus zeigt, was läuft.
# "geändert" = nicht committete Änderungen am Framework-Code (lib/, roles/, web/); ohne Git (z.B. aus einem
# Release-Archiv) bleibt die Version aus der Datei
vf="$stage/work/lib/mgr-version.rsc"
if [ -f "$vf" ] && git -C "$root" rev-parse --git-dir >/dev/null 2>&1; then
  gv=$(git -C "$root" describe --tags --match 'v[0-9]*' 2>/dev/null || git -C "$root" rev-parse --short HEAD)
  [ -n "$(git -C "$root" status --porcelain -- cfm/work/lib cfm/work/roles cfm/work/web 2>/dev/null)" ] && gv="$gv, geändert"
  sed -i -E 's/^(:global cfmVersion "[^"(]*[^" (])( \([^)]*\))?"$/\1 ('"$gv"')"/' "$vf"
  echo "Framework $(sed -nE 's/^:global cfmVersion "(.*)"$/\1/p' "$vf")"
fi
# Vorlage über ein gepflegtes Inventar zu legen wirft echte Seriennummern weg; die Geräte finden
# ihr Manifest dann nicht mehr (es liegt unter der Seriennummer).
if [ -n "$seed_inventory" ] && [ -z "$force" ]; then
  remote=$(mktemp)
  if printf 'get %s/meta/inventory.rsc %s\n' "$base" "$remote" | sftp -P "$port" ${SFTP_OPTS:-} "$dest" >/dev/null 2>&1 && [ -s "$remote" ]; then
    # "|| true": ohne Treffer liefert grep 1, und set -e/pipefail bräche das Skript sonst ab
    echte=$(grep -o '"serial"="[^"]*"' "$remote" | sed 's/.*="\(.*\)"/\1/' | grep -vE '^(SERIAL-.*)?$' | head -3 | tr '\n' ' ' || true)
    if [ -n "$echte" ]; then
      rm -f "$remote"
      t TUP014 d="$dest" b="$base" e="$echte" >&2
      exit 1
    fi
  fi
  rm -f "$remote"
fi
# Hostfiles klein (TODO 103): Der Manager sucht hosts/<name>.rsc in Kleinschreibung; ein Overlay mit
# hosts/hAP-Flur.rsc geht als hosts/hap-flur.rsc hoch (tools/pull-site.sh holt es so zurück)
lower_hosts() {
  local f n l gross=""
  for f in "$stage/work/hosts"/*; do
    [ -f "$f" ] || continue
    n=$(basename "$f"); l=$(printf '%s' "$n" | tr 'A-Z' 'a-z')
    if [ "$n" != "$l" ]; then mv "$f" "$stage/work/hosts/$l"; gross="$gross $n"; fi
  done
  [ -n "$gross" ] && t TUP015 l="$gross"
  return 0
}
# Site-Daten (DT2.2): Dateien direkt in work/ und hosts/. Ohne --site bleiben sie auf dem Manager, wie
# sie sind; mit --site nennen, welche dort anders sind und ersetzt werden.
if [ -z "$site" ]; then
  find "$stage/work" -maxdepth 1 -type f -delete
  rm -rf "$stage/work/hosts"
  t TUP016
elif [ -z "$seed_inventory" ]; then
  # Mit Overlay sind die Hostfiles der Vorlage (Labor: hosts/ap1.rsc, cm1.rsc …) nie Site-Daten - sie landeten
  # sonst auf dem Manager und in jedem Release (gefunden 2026-11-08 auf einem Standort). Dateien direkt in work/,
  # die das Overlay nicht hat, ergänzt die Vorlage weiter (meist leere Vorgaben wie mlag.rsc) - genannt.
  if [ -n "$overlay" ]; then
    for f in "$stage/work/hosts"/*; do
      [ -f "$f" ] && [ ! -f "$overlay/hosts/$(basename "$f")" ] && rm -f "$f"
    done
    ergaenzt=""
    for f in "$stage/work"/*; do
      [ -f "$f" ] && [ ! -f "$overlay/$(basename "$f")" ] && ergaenzt="$ergaenzt $(basename "$f")"
    done
    [ -n "$ergaenzt" ] && t TUP017 l="$ergaenzt"
    # Port-Profile (TODO 100): Die profiles.rsc des Overlays ersetzt die der Vorlage ganz. Kennt sie ein Profil
    # der Vorlage nicht (z.B. vport, neu seit DP1.2), fehlt es am Standort - nur ein Hinweis, kein Abbruch
    if [ -f "$overlay/profiles.rsc" ]; then
      profile() { grep -oE '^[[:space:]]*"[A-Za-z0-9_-]+"=\{|\$cfmProfiles->"[A-Za-z0-9_-]+"' "$1" | grep -oE '"[A-Za-z0-9_-]+"' | tr -d '"' | sort -u; }
      fehlt=$(comm -23 <(profile "$root/cfm/work/profiles.rsc") <(profile "$overlay/profiles.rsc") | tr '\n' ' ')
      [ -n "$fehlt" ] && t TUP018 l="${fehlt% }"
    fi
  fi
  lower_hosts
  remote=$(mktemp -d)
  (cd "$stage/work" && { find . -maxdepth 1 -type f; find ./hosts -type f 2>/dev/null; }) | sed 's|^\./||' | sort > "$remote/liste"
  mkdir -p "$remote/hosts"
  sed "s|.*|-get $base/work/& $remote/&|" "$remote/liste" | sftp -q -b - -P "$port" ${SFTP_OPTS:-} "$dest" >/dev/null 2>&1 || true
  anders=""; neu=""
  while IFS= read -r f; do
    if [ ! -f "$remote/$f" ]; then neu="$neu $f"; elif ! cmp -s "$remote/$f" "$stage/work/$f"; then anders="$anders $f"; fi
  done < "$remote/liste"
  rm -rf "$remote"
  if [ -n "$anders" ]; then t TUP019 l="$anders"; fi
  if [ -n "$neu" ]; then t TUP020 l="$neu"; fi
fi
[ -n "$site" ] && [ -n "$seed_inventory" ] && lower_hosts
# Feature-Module (DG4.6): Site-Daten des Managers holen (wie tools/pull-site.sh), mit --site die hochgeladenen
# darüberlegen, dann entscheidet tools/feature-module.py. Im Zweifel (keine Site-Daten, kein python3) alle.
feat_unused=""; feat_weg=""
if [ -z "$all_features" ]; then
  sd=$(mktemp -d); trap 'rm -rf "$stage" "$sd"' EXIT
  sf() { sftp -q -b - -P "$port" ${SFTP_OPTS:-} "$dest"; }
  mkdir -p "$sd/work/hosts"
  # "-ls": ein fehlendes Verzeichnis bricht den Batch nicht ab; RouterOS nennt den Pfad samt Verzeichnis
  printf -- '-ls -1 %s/work\n-ls -1 %s/work/hosts\n-ls -1 %s/work/lib\n' "$base" "$base" "$base" | sf > "$sd/ls" 2>/dev/null || true
  tr -d '\r' < "$sd/ls" | grep -v '^sftp>' | sed "s|^/*$base/work/||" > "$sd/alle" || true
  grep -E '^lib/[a-z-]+\.[a-z0-9-]+\.rsc$' "$sd/alle" | sort > "$sd/lib-remote" || true
  grep -vE '^(hosts|lib|roles|web)$|^lib/|(^|/)\.' "$sd/alle" | grep -vE '/$' | sort > "$sd/liste" || true
  if [ -s "$sd/liste" ]; then sed "s|.*|-get $base/work/& $sd/work/&|" "$sd/liste" | sf >/dev/null 2>&1 || true; fi
  if [ -n "$site" ]; then
    find "$stage/work" -maxdepth 1 -type f -exec cp {} "$sd/work/" \;
    if [ -d "$stage/work/hosts" ]; then cp -r "$stage/work/hosts/." "$sd/work/hosts/"; fi
  fi
  if [ ! -f "$sd/work/global.rsc" ]; then
    t TUP021
  elif ! feat_unused=$(python3 "$root/tools/feature-module.py" "$sd/work" "$stage/work/lib" 2>&1); then
    t TUP022 e="$feat_unused" >&2; feat_unused=""
  fi
  for m in $feat_unused; do
    rm -f "$stage/work/$m"
    if grep -qxF "$m" "$sd/lib-remote"; then feat_weg="$feat_weg $m"; fi
  done
  if [ -n "$feat_unused" ]; then
    t TUP023 l="$(for m in $feat_unused; do m=${m#lib/}; printf ' %s' "${m%.rsc}"; done)"
  fi
  rm -rf "$sd"; trap 'rm -rf "$stage"' EXIT
fi
if [ -z "$seed_inventory" ] && [ -f "$stage/meta/inventory.rsc" ]; then
  rm -f "$stage/meta/inventory.rsc"
  t TUP024
fi
# Statische Prüfung (tools/rsc-check.py) des Stands, der hochgeht: Fehler wie ein Kommentar in einem Array-Literal
# fielen sonst erst bei $cfmCheck auf dem Manager auf (Hostfile, 2026-11-06). Hinweise brechen nicht ab.
if [ -z "$no_check" ]; then
  bs=""; [ -n "$bootstrap" ] && bs=$(cd "$(dirname "$bootstrap")" && pwd)/$(basename "$bootstrap")
  if ! rc_out=$(cd "$stage" && python3 "$root/tools/rsc-check.py" work meta ${bs:+"$bs"} 2>&1); then
    printf '%s\n' "$rc_out" | grep -vE ' (HINWEIS|NOTE) ' >&2 || true
    t TUP025 >&2
    exit 1
  fi
fi
# Framework-Code ohne Kommentare (DG1.9): Zeilennummern bleiben, rsc-strip.py prüft, dass der Code gleich bleibt.
# Nach rsc-check: dessen Ausnahmen stehen in Kommentaren, und die Größengrenze gilt auch mit Kommentaren.
if [ -z "$keep_comments" ]; then
  python3 "$root/tools/rsc-strip.py" "$stage/work" || { t TUP042 >&2; exit 1; }
fi
# Verzeichnisse in einem Batch anlegen (idempotent). Für ein schon vorhandenes Verzeichnis meldet
# der SFTP-Server von RouterOS 'remote mkdir "…": Unknown status' (mit CR am Zeilenende) statt
# "already exists" - diese Zeilen ausblenden, andere Meldungen bleiben sichtbar.
mkbatch=$(mktemp); trap 'rm -rf "$stage" "$mkbatch"' EXIT
echo "-mkdir $base" > "$mkbatch"
# bootstrap/ = gebaute Bootstrap-Datei (--bootstrap), geht separat ins Wurzelverzeichnis
(cd "$stage" && find . -mindepth 1 -path ./bootstrap -prune -o -type d -print | sed "s|^\./|-mkdir $base/|") >> "$mkbatch"
{ sftp -q -b "$mkbatch" -P "$port" ${SFTP_OPTS:-} "$dest" 2>&1 >/dev/null | tr -d '\r' | grep -v '^remote mkdir ".*": Unknown status$' >&2; } || true

# Dateien einzeln hochladen (nicht als ein großes Batch-Kommando): ein Batch-`put` schlägt hier
# gelegentlich lautlos fehl (Datei bleibt auf dem Gerät beim alten Stand, sftp meldet trotzdem
# Erfolg) - pro Datei eine eigene Sitzung mit Wiederholung ist zuverlässiger. Aus einer Datei statt
# einer Pipe gelesen, damit die Schleife nicht in einer Subshell läuft (n/failed blieben sonst
# nach der Schleife auf ihrem Ausgangswert).
filelist=$(mktemp); trap 'rm -rf "$stage" "$mkbatch" "$filelist"' EXIT
(cd "$stage" && find . -path ./bootstrap -prune -o -type f -print | sed 's|^\./||') > "$filelist"
n=0; failed=""
while IFS= read -r f; do
  ok=0
  for attempt in 1 2 3; do
    if printf 'put %s %s\n' "$stage/$f" "$base/$f" | sftp -P "$port" ${SFTP_OPTS:-} "$dest" >/dev/null 2>&1; then
      ok=1; break
    fi
  done
  if [ "$ok" = 1 ]; then
    n=$((n + 1))
  else
    t TUP026 f="$f" >&2
    failed="$failed $f"
  fi
done < "$filelist"
total=$(wc -l < "$filelist")
if [ -n "$failed" ]; then
  t TUP027 d="$dest" b="$base" n="$n" t="$total" >&2
  exit 1
fi
t TUP028 d="$dest" b="$base" t="$total"
# nicht gebrauchte Feature-Module auch auf dem Manager entfernen (erst nach einem vollständigen Upload)
if [ -n "$feat_weg" ]; then
  if for m in $feat_weg; do echo "rm $base/work/$m"; done | sftp -q -b - -P "$port" ${SFTP_OPTS:-} "$dest" >/dev/null 2>&1; then
    t TUP029 l="$(for m in $feat_weg; do m=${m#lib/}; printf ' %s' "${m%.rsc}"; done)"
  else
    t TUP030 l="$feat_weg" >&2
  fi
fi
if [ -n "$bootstrap" ]; then
  bn=$(basename "$bootstrap")
  case $bn in
    *.auto.rsc) t TUP031 f="$bn" >&2; exit 1;;
  esac
  ok=0
  for attempt in 1 2 3; do
    if printf 'put %s %s\n' "$bootstrap" "$bn" | sftp -P "$port" ${SFTP_OPTS:-} "$dest" >/dev/null 2>&1; then
      ok=1; break
    fi
  done
  [ "$ok" = 1 ] || { t TUP026 f="$bn" >&2; exit 1; }
  t TUP032 f="$bn"
  t TUP033 f="$bn"
else
  t TUP036 h="$(t TUP034)"
  t TUP041
fi
