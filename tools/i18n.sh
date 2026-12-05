# Output language of the shell tools (DG1.7.2). Use: root=<project dir>; . "$root/tools/i18n.sh"
# t_lang [<--lang value>] [<overlay dir>] picks the language: --lang, then CFM_LANG, then the file lang of the
# overlay, then the language of a release archive (file release-lang), then the locale (de_* -> de, otherwise en);
# unknown values fall through to the next source.
# t <ID> [name=value ...] prints the text of an ID from cfm/i18n/<lang>.tsv plus a line break.
t_lang() {
  local c loc
  loc=${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}
  for c in "${1:-}" "${CFM_LANG:-}" "$( [ -n "${2:-}" ] && [ -f "$2/lang" ] && tr -d ' \r\n' < "$2/lang")" \
           "$( [ -f "$root/release-lang" ] && tr -d ' \r\n' < "$root/release-lang")" "$(case $loc in de*) echo de;; *) echo en;; esac)"; do
    if [ -n "$c" ] && [ -f "$root/cfm/i18n/$c.tsv" ]; then tl=$c; return; fi
  done
  tl=en
}
t() { python3 "$root/tools/i18n.py" text --lang "$tl" "$@"; echo; }
t_lang
