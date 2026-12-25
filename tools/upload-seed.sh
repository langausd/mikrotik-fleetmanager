#!/usr/bin/env bash
# Uploads the template (cfm/work + cfm/meta) to the primary manager.
# Afterwards the manager is the source of truth – this directory is only a reference (DG1.2). The
# site data (global.rsc, vlans.rsc, … , hosts/, authorized_keys.<user>) are maintained on the manager itself
# (e.g. in the WebFig terminal with /file/edit); a normal upload only brings the framework code
# (lib/, roles/), tools/pull-site.sh fetches the site data as a backup into the overlay (DT2.2).
#   tools/upload-seed.sh admin@192.168.10.2 [--port 22] [--overlay DIR] [--base cfm] [--site]
#                        [--seed-inventory [--force]] [--bootstrap FILE] [--all-features] [--lang de|en]
#                        [--keep-comments]
# --lang:   language of the framework texts on the devices (DG1.7.2). The code contains only message IDs; this
#           script builds the language variant in its staging directory (tools/i18n.py). Order: --lang, the
#           environment variable CFM_LANG, the file "lang" in the overlay (one line: de or en, tools/new-site.py
#           writes it). Without any of them the script stops. In a release archive (tools/release-build.py) the
#           texts are already built: its file release-lang is the default, another language is refused.
# --site:   upload the site data as well and so replace those on the manager (the files that differ
#           there are listed first). Without --site they stay untouched on the manager.
# --overlay: files from DIR (same structure as cfm/work, plus meta/) override the template, e.g.
#            site/ (your own site data, ignored by Git, create it with tools/new-site.py) or
#            tools/chr-lab/seed for the test lab. Only *.rsc (except bootstrap*.rsc),
#            authorized_keys.<user> and the directories hosts/ roles/ lib/ meta/ are uploaded;
#            notes and CSV lists stay local.
# --bootstrap: additionally put this bootstrap file into the root directory of the device (not into
#            work/ - only what is distributed to the fleet ends up there). Without a path
#            <overlay>/bootstrap-manager.rsc is used. Then on the device: /import <file>.
# --seed-inventory: upload meta/inventory.rsc too (only useful for the very first setup,
#            includes --site).
#            If the inventory on the device already contains real serial numbers (that is, adopted
#            devices), the script stops - with --force it overwrites them nevertheless.
#            Without this flag inventory.rsc on the device stays untouched, because according to
#            its own header it is "not versioned, takes effect at once" and $cfmRegister/
#            $cfmEnroll maintain it live – another upload would reset real serial numbers/
#            rings to the local template.
# Feature modules (DG4.6, lib/<role>.<feature>.rsc): only upload those whose feature the site data use
#            (tools/feature-module.py); the script also removes unused ones from the manager, otherwise they would
#            go to the devices with every release. What counts are the site data valid there after the upload:
#            those of the manager, with --site the uploaded ones on top. If the site switches on a feature later
#            (e.g. in the cfm editor), $cfmCheck refuses the release until the module has been uploaded.
# --all-features: upload all feature modules (test lab: it switches on features on the manager).
# Before the upload tools/rsc-check.py checks all .rsc to be uploaded (the bootstrap file too); on an
#            error (e.g. a comment in an array literal) the script stops without uploading anything.
# --no-check: skip this check.
# --keep-comments: keep the comments in the framework code. Without the option tools/rsc-strip.py removes comments
#            and indentation in lib/ and roles/ (DG1.9, about a third less on every device); the line numbers
#            stay, site data keep their comments. With comments for debugging directly on a device.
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
  # --bootstrap without a path: take the file from the overlay (can only be resolved after the parsing)
  --bootstrap) if [ $# -ge 2 ] && [ -f "$2" ]; then bootstrap=$2; shift 2; else bootstrap="-"; shift; fi;;
  *) t TOL002 a="$1"; exit 1;; esac; done
if [ "$bootstrap" = "-" ]; then
  [ -n "$overlay" ] || { t TUP003; exit 1; }
  bootstrap="$overlay/bootstrap-manager.rsc"
fi
if [ -n "$bootstrap" ] && [ ! -f "$bootstrap" ]; then t TUP004 f="$bootstrap"; exit 1; fi
# Language (DG1.7.2): --lang, otherwise CFM_LANG, otherwise <overlay>/lang - no upload without one of them
[ -z "$lang" ] && lang=${CFM_LANG:-}
[ -z "$lang" ] && [ -n "$overlay" ] && [ -f "$overlay/lang" ] && lang=$(tr -d ' \r\n' < "$overlay/lang")
# Release archive (tools/release-build.py): texts already inserted, only this language is possible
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
# Check the login first: batch SFTP (-b) does not ask for a password and without a matching SSH key only reports
# "Connection closed" (TODO 29)
probe_err=$(echo "pwd" | sftp -q -b - -P "$port" ${SFTP_OPTS:-} "$dest" 2>&1 >/dev/null) || {
  t TUP008 dest="$dest" port="$port" err="$(printf '%s' "$probe_err" | tail -1)" port2="$port" dest2="$dest" >&2
  exit 1
}
# Update only from 0.9.2 on (DG1.10): 1.0 no longer contains the transitions from older states. What counts is what the
# devices got - the versions the rings use (archive/v<N>/lib/mgr-version.rsc); without rings.dat the manager is new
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
      # the file chosen with --bootstrap goes separately into the root directory, not into work/
      bootstrap*.rsc) { [ -n "$bootstrap" ] && cmp -s "$d" "$bootstrap"; } || skipped="$skipped $n" ;;
      # Editor-Sicherungen (z.B. authorized_keys.alice~) nie hochladen
      *~|\#*\#) skipped="$skipped $n" ;;
      # the shared authorized_keys is no longer valid since DS3.3 ($cfmCheck refuses it)
      authorized_keys) skipped="$skipped $n"; t TUP009 >&2 ;;
      *.rsc|authorized_keys.*) [ -f "$d" ] && cp "$d" "$stage/work/" ;;
      *) skipped="$skipped $n" ;;
    esac
  done
  [ -n "$skipped" ] && t TUP010 l="$skipped"
fi
# never upload editor backups, also in hosts/, roles/, lib/ (e.g. sw1.rsc~ from tools/pull-site.sh)
find "$stage" -type f \( -name '*~' -o -name '#*#' -o -name '.#*' \) -delete
# Directly in work/ there are only data and SSH keys - everything else (e.g. a leftover *.pid) stays here
find "$stage/work" -maxdepth 1 -type f ! -name '*.rsc' ! -name 'authorized_keys.*' -delete
# Build the language variant (DG1.7.2): replace message IDs {%ID …%} by the texts of the language, also in a bootstrap
# file with markers (template bootstrap/; copies in old overlays have none)
python3 "$root/tools/i18n.py" build --lang "$lang" "$stage" >/dev/null || { t TUP011 l="$lang" >&2; exit 1; }
if [ -n "$bootstrap" ] && grep -q '{%' "$bootstrap"; then
  mkdir -p "$stage/bootstrap"; cp "$bootstrap" "$stage/bootstrap/"; bootstrap="$stage/bootstrap/$(basename "$bootstrap")"
  python3 "$root/tools/i18n.py" build --lang "$lang" "$stage/bootstrap" >/dev/null || { t TUP012 >&2; exit 1; }
fi
t TUP013 l="$lang"
# Version of the framework (TODO 106): append the Git state to $cfmVersion, so that $cfmStatus shows what is running.
# "modified" = uncommitted changes to the framework code (lib/, roles/, web/); without Git (e.g. from a release archive)
# the version from the file stays
vf="$stage/work/lib/mgr-version.rsc"
if [ -f "$vf" ] && git -C "$root" rev-parse --git-dir >/dev/null 2>&1; then
  gv=$(git -C "$root" describe --tags --match 'v[0-9]*' 2>/dev/null || git -C "$root" rev-parse --short HEAD)
  [ -n "$(git -C "$root" status --porcelain -- cfm/work/lib cfm/work/roles cfm/work/web 2>/dev/null)" ] && gv="$gv, modified"
  sed -i -E 's/^(:global cfmVersion "[^"(]*[^" (])( \([^)]*\))?"$/\1 ('"$gv"')"/' "$vf"
  echo "Framework $(sed -nE 's/^:global cfmVersion "(.*)"$/\1/p' "$vf")"
fi
# Putting the template over a maintained inventory throws real serial numbers away; the devices then no longer find
# their manifest (it is stored under the serial number).
if [ -n "$seed_inventory" ] && [ -z "$force" ]; then
  remote=$(mktemp)
  if printf 'get %s/meta/inventory.rsc %s\n' "$base" "$remote" | sftp -P "$port" ${SFTP_OPTS:-} "$dest" >/dev/null 2>&1 && [ -s "$remote" ]; then
    # "|| true": without a match grep returns 1, and set -e/pipefail would otherwise stop the script
    echte=$(grep -o '"serial"="[^"]*"' "$remote" | sed 's/.*="\(.*\)"/\1/' | grep -vE '^(SERIAL-.*)?$' | head -3 | tr '\n' ' ' || true)
    if [ -n "$echte" ]; then
      rm -f "$remote"
      t TUP014 d="$dest" b="$base" e="$echte" >&2
      exit 1
    fi
  fi
  rm -f "$remote"
fi
# Host files in lower case (TODO 103): the manager looks for hosts/<name>.rsc in lower case; an overlay with
# hosts/AP-Floor.rsc is uploaded as hosts/ap-floor.rsc (tools/pull-site.sh fetches it back that way)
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
# Site data (DT2.2): files directly in work/ and hosts/. Without --site they stay on the manager as they are; with
# --site list which ones differ there and are replaced.
if [ -z "$site" ]; then
  find "$stage/work" -maxdepth 1 -type f -delete
  rm -rf "$stage/work/hosts"
  t TUP016
elif [ -z "$seed_inventory" ]; then
  # With an overlay the host files of the template (lab: hosts/ap1.rsc, cm1.rsc …) are never site data - they would
  # otherwise end up on the manager and in every release (found 2026-11-08 at a site). Files directly in work/ that the
  # overlay does not have are still added from the template (mostly empty defaults like mlag.rsc) - and listed.
  if [ -n "$overlay" ]; then
    for f in "$stage/work/hosts"/*; do
      [ -f "$f" ] && [ ! -f "$overlay/hosts/$(basename "$f")" ] && rm -f "$f"
    done
    ergaenzt=""
    for f in "$stage/work"/*; do
      [ -f "$f" ] && [ ! -f "$overlay/$(basename "$f")" ] && ergaenzt="$ergaenzt $(basename "$f")"
    done
    [ -n "$ergaenzt" ] && t TUP017 l="$ergaenzt"
    # Port profiles (TODO 100): the profiles.rsc of the overlay replaces that of the template completely. If it does not
    # know a profile of the template (e.g. vport, new since DP1.2), the site lacks it - only a note, no stop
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
# Feature modules (DG4.6): fetch the site data of the manager (like tools/pull-site.sh), with --site put the uploaded
# ones on top, then tools/feature-module.py decides. In case of doubt (no site data, no python3) all.
feat_unused=""; feat_weg=""
if [ -z "$all_features" ]; then
  sd=$(mktemp -d); trap 'rm -rf "$stage" "$sd"' EXIT
  sf() { sftp -q -b - -P "$port" ${SFTP_OPTS:-} "$dest"; }
  mkdir -p "$sd/work/hosts"
  # "-ls": a missing directory does not abort the batch; RouterOS lists the path including the directory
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
# Static check (tools/rsc-check.py) of the state to be uploaded: otherwise errors like a comment in an array literal
# would only show up with $cfmCheck on the manager (host file, 2026-11-06). Notes do not stop the upload.
if [ -z "$no_check" ]; then
  bs=""; [ -n "$bootstrap" ] && bs=$(cd "$(dirname "$bootstrap")" && pwd)/$(basename "$bootstrap")
  if ! rc_out=$(cd "$stage" && python3 "$root/tools/rsc-check.py" work meta ${bs:+"$bs"} 2>&1); then
    printf '%s\n' "$rc_out" | grep -vE ' (HINWEIS|NOTE) ' >&2 || true
    t TUP025 >&2
    exit 1
  fi
fi
# Framework code without comments (DG1.9): line numbers stay, rsc-strip.py checks that the code stays the same. After
# rsc-check: its exceptions are in comments, and the size limit applies with comments as well.
if [ -z "$keep_comments" ]; then
  python3 "$root/tools/rsc-strip.py" "$stage/work" || { t TUP042 >&2; exit 1; }
fi
# Create the directories in one batch (idempotent). For an existing directory the SFTP server of RouterOS reports
# 'remote mkdir "…": Unknown status' (with CR at the line end) instead of "already exists" - hide these lines, other
# messages stay visible.
mkbatch=$(mktemp); trap 'rm -rf "$stage" "$mkbatch"' EXIT
echo "-mkdir $base" > "$mkbatch"
# bootstrap/ = built bootstrap file (--bootstrap), goes separately into the root directory
(cd "$stage" && find . -mindepth 1 -path ./bootstrap -prune -o -type d -print | sed "s|^\./|-mkdir $base/|") >> "$mkbatch"
{ sftp -q -b "$mkbatch" -P "$port" ${SFTP_OPTS:-} "$dest" 2>&1 >/dev/null | tr -d '\r' | grep -v '^remote mkdir ".*": Unknown status$' >&2; } || true

# Upload the files one by one (not as one big batch command): a batch `put` occasionally fails silently here (the file
# on the device stays at the old state, sftp reports success nevertheless) - a session of its own per file with retries
# is more reliable. Read from a file instead of a pipe, so that the loop does not run in a subshell (n/failed would
# otherwise keep their initial values after the loop).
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
# remove unused feature modules from the manager as well (only after a complete upload)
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
