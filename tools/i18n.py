#!/usr/bin/env python3
"""cfm i18n – create language variants from message IDs (DG1.7, DG1.7.2, TODO 108).

The code (cfm/work/lib, roles, web, bootstrap) contains no message texts but markers

    {%APL012 host=$h err=$e%}

The texts are per language in cfm/i18n/<language>.tsv (lines "ID<TAB>flags<TAB>text"). The generator replaces
every marker by the concatenation for the target language, in .rsc e.g.

    "cfm-APL012 Apply on " . $h . " failed: " . $e

Flags: "L" = log message, the generator puts "cfm-<ID> " in front (text that starts with ":" follows directly:
"cfm-WIF666:{n} …" – machine values, the same in all languages); "-" = without an ID (console, web interface).
In the text: {name} = placeholder, {{ and }} = brace, \\n = line break, \\t = tab, \\\\ = backslash.

Feature modules (lib/<role>.<feature>.rsc, DG4.6) bring their texts next to the module:
lib/<role>.<feature>.<language>.tsv, IDs starting with X (e.g. XFB001 for ap.fbwatch). The generator reads them
in addition to the main table and removes them while building (build), only the generated texts go to the device.

Comments in the templates that users edit (cfm/work/*.rsc, hosts/, meta/, head of the bootstrap) are bilingual (DG1.7.4):
lines "#de …" and "#en …", at the end of a code line ";#de … ;#en …". The generator keeps those of the target language
as normal comments and drops the others.

Usage:
    i18n.py build --lang en DIR      replace markers in all .rsc/.js/.html below DIR (in place, e.g. staging)
    i18n.py expand --lang de FILE    print one file with the markers replaced
    i18n.py text --lang de ID k=v    plain text of an ID (tests, scripts); with --re/--ere as a grep pattern
    i18n.py check                    check tables and all markers in the repo (exit 1 on errors)
    i18n.py embed [FILE ...]         renew the text block in tools that run as a single file (without FILE: all)
    i18n.py catalog [--check]        write (check) the message catalog docs/<language>/messages.md per language
    i18n.py langs                    available languages

The ID <area>000 (e.g. APL000) is the name of the area in the catalog.

Tools that are installed as a single file (NetBox, PVE, Home Assistant, certificate server) cannot read the
tables. Between EMBED_START and EMBED_END they carry a generated block: the texts of their IDs in all
languages, the choice of the language (CFM_LANG, release-lang, locale) and T(ID, name=value). `embed` writes it,
`check` reports an outdated block.
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TABLE_DIR = os.path.join(ROOT, "cfm", "i18n")
LIB_DIR = os.path.join(ROOT, "cfm", "work", "lib")
MOD_TABLE_RE = re.compile(r"^([a-z0-9-]+\.[a-z0-9-]+)\.([a-z]{2})\.tsv$")
SRC_DIRS = ["cfm/work/lib", "cfm/work/roles", "cfm/work/web", "bootstrap", "tools/editor", "tools/branding"]
SRC_EXT = (".rsc", ".js", ".html")
ID_RE = re.compile(r"^[A-Z]{3}[0-9]{3}$")
MARK_START = "{%"
MARK_END = "%}"
PH_RE = re.compile(r"\{\{|\}\}|\{([a-zA-Z_][a-zA-Z0-9_]*)\}|[{}]")


class I18nError(Exception):
    pass


# ---------------------------------------------------------------- Tables
def load_table(lang, table_dir=TABLE_DIR, lib_dir=LIB_DIR):
    """Main table of the language plus the tables of the feature modules in lib_dir (None: without)."""
    tab = load_table_file(os.path.join(table_dir, lang + ".tsv"))
    for mid in tab:
        if mid.startswith("X"):
            raise I18nError(_t("TIN002", f=tab[mid]['file'], n=tab[mid]['line'], id=mid))
    if lib_dir:
        merge_modules(tab, module_tables(lib_dir, lang))
    return tab


def module_tables(lib_dir, lang):
    """Paths lib/<role>.<feature>.<lang>.tsv in lib_dir (without subdirectories)."""
    if not os.path.isdir(lib_dir):
        return []
    return sorted(os.path.join(lib_dir, f) for f in os.listdir(lib_dir)
                  if (m := MOD_TABLE_RE.match(f)) and m.group(2) == lang)


def merge_modules(tab, paths):
    for path in paths:
        for mid, ent in load_table_file(path).items():
            if not mid.startswith("X"):
                raise I18nError(_t("TIN003", f=path, n=ent['line'], id=mid))
            if mid in tab:
                raise I18nError(_t("TIN004", f=path, n=ent['line'], id=mid, g=tab[mid]['file']))
            tab[mid] = ent
    return tab


def load_table_file(path):
    tab = {}
    with open(path, encoding="utf-8") as fh:
        for n, line in enumerate(fh, 1):
            line = line.rstrip("\n")
            if not line.strip() or line.startswith("#"):
                continue
            parts = line.split("\t", 2)
            if len(parts) != 3:
                raise I18nError(_t("TIN005", f=path, n=n))
            mid, flags, text = parts
            if not ID_RE.match(mid):
                raise I18nError(_t("TIN006", f=path, n=n, id=repr(mid)))
            if mid in tab:
                raise I18nError(_t("TIN007", f=path, n=n, id=mid))
            if flags not in ("L", "-"):
                raise I18nError(_t("TIN008", f=path, n=n, v=repr(flags)))
            tab[mid] = {"log": flags == "L", "text": text, "line": n, "file": path}
    return tab


def langs(table_dir=TABLE_DIR):
    return sorted(f[:-4] for f in os.listdir(table_dir) if f.endswith(".tsv"))


def unescape(text):
    out, i = [], 0
    while i < len(text):
        c = text[i]
        if c == "\\" and i + 1 < len(text):
            d = text[i + 1]
            out.append({"n": "\n", "t": "\t", "\\": "\\"}.get(d, "\\" + d))
            i += 2
            continue
        out.append(c)
        i += 1
    return "".join(out)


def parse_text(text):
    """Text -> list of ("lit", str) and ("ph", name)."""
    segs, pos = [], 0
    lit = []
    for m in PH_RE.finditer(text):
        lit.append(text[pos:m.start()])
        tok = m.group(0)
        if tok == "{{":
            lit.append("{")
        elif tok == "}}":
            lit.append("}")
        elif m.group(1):
            segs.append(("lit", unescape("".join(lit))))
            lit = []
            segs.append(("ph", m.group(1)))
        else:
            raise I18nError(_t("TIN009", k=repr(tok), t=repr(text)))
        pos = m.end()
    lit.append(text[pos:])
    segs.append(("lit", unescape("".join(lit))))
    return [s for s in segs if not (s[0] == "lit" and s[1] == "")]


def placeholders(text):
    return [s[1] for s in parse_text(text) if s[0] == "ph"]


def machine_prefix(text):
    """':{n}:{m} rest' -> ':{n}:{m}' (machine values directly at the ID)."""
    if not text.startswith(":"):
        return ""
    return text.split(" ", 1)[0]


# ---------------------------------------------------------------- Markers
def _scan_expr(s, i):
    """Expression from s[i] to the next space or end of the marker at bracket level 0."""
    depth, j, q = 0, i, None
    while j < len(s):
        c = s[j]
        if q:
            if c == "\\":
                j += 2
                continue
            if c == q:
                q = None
        elif c in "\"'":
            q = c
        elif c in "([{":
            depth += 1
        elif c in ")]}":
            depth -= 1
        elif depth == 0 and (c.isspace() or s.startswith(MARK_END, j)):
            break
        j += 1
    if depth != 0 or q:
        raise I18nError(_t("TIN010", s=repr(s[i:i + 60])))
    return j


def find_markers(src):
    """Returns (start, end, id, [(name, expr)])."""
    res, i = [], 0
    while True:
        a = src.find(MARK_START, i)
        if a < 0:
            return res
        j = a + 2
        m = re.match(r"[A-Z]{3}[0-9]{3}", src[j:])
        if not m:
            raise I18nError(_t("TIN011", a=a, s=repr(src[a:a + 30])))
        mid = m.group(0)
        j += len(mid)
        args = []
        while True:
            while j < len(src) and src[j] in " \t":
                j += 1
            if src.startswith(MARK_END, j):
                j += 2
                break
            am = re.match(r"([a-zA-Z_][a-zA-Z0-9_]*)=", src[j:])
            if not am:
                raise I18nError(_t("TIN012", id=mid, s=repr(src[j:j + 40])))
            j += len(am.group(0))
            e = _scan_expr(src, j)
            args.append((am.group(1), src[j:e]))
            j = e
        res.append((a, j, mid, args))
        i = j


def esc_rsc(s):
    return (s.replace("\\", "\\\\").replace('"', '\\"').replace("$", "\\$")
            .replace("\n", "\\n").replace("\t", "\\t").replace("\r", "\\r"))


def esc_js(s):
    return (s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\t", "\\t")
            .replace("\r", "\\r").replace("</", "<\\/"))


# Remote syslog turns every non-ASCII byte into "?" (ROUTEROS-QUIRKS, DU3.4): the generator converts texts that go to
# the log to ASCII (DG1.7.2); the tables use umlauts.
ASCII_MAP = {"ä": "ae", "ö": "oe", "ü": "ue", "Ä": "Ae", "Ö": "Oe", "Ü": "Ue", "ß": "ss", "–": "-", "—": "-",
             "…": "...", "→": "->", "←": "<-", "„": '"', "“": '"', "”": '"', "‚": "'", "‘": "'", "’": "'",
             "×": "x", "≥": ">=", "≤": "<=", "°": " Grad", "·": "-", "\u00a0": " "}
# Context in .rsc in which a text goes to the log: :log <level>, :error (ends up in the log from scheduler/SSH). $cfmLog
# and $cfmWarn (lib.rsc) convert at run time themselves ($cfmAsc, the same table as ASCII_MAP) and print the text in the
# dry run - there the umlauts stay in the code, checked nevertheless (TODO 111).
LOG_CTX = re.compile(r"(:log\s+\w+|:error)\b[^;]*$")
WRAP_CTX = re.compile(r"(\$cfmLog|\$cfmWarn)\b[^;]*$")


def to_ascii(s):
    out = "".join(ASCII_MAP.get(c, c) for c in s)
    bad = sorted({c for c in out if ord(c) > 127})
    if bad:
        raise I18nError(_t("TIN013", c=bad, s=repr(s)))
    return out


def log_context(src, pos):
    """True if the marker at pos is in a statement whose text goes to the log (only .rsc); "check" for
    $cfmLog/$cfmWarn: conversion only at run time, when building just check."""
    line = src[src.rfind("\n", 0, pos) + 1:pos]
    m = LOG_CTX.search(line)
    w = WRAP_CTX.search(line)
    if m and (not w or m.start() > w.start()):
        return True
    return "check" if w else False


def render(mid, args, tab, kind, ascii_out=False):
    if mid not in tab:
        raise I18nError(_t("TIN014", id=mid))
    ent = tab[mid]
    text = ent["text"]
    if ent["log"]:
        text = ("cfm-" + mid + text) if text.startswith(":") else ("cfm-" + mid + " " + text)
    if ascii_out == "check":
        to_ascii(text)  # characters without a conversion stay an error; the conversion happens at run time ($cfmAsc)
    elif ascii_out:
        text = to_ascii(text)
    segs = parse_text(text)
    # Replace markers in arguments first (e.g. JS: (a ? {%X%} : ''))
    amap = {n: (expand(e, tab, kind, ascii_out) if MARK_START in e else e) for n, e in args}
    names = [s[1] for s in segs if s[0] == "ph"]
    missing = [n for n in names if n not in amap]
    extra = [n for n in amap if n not in names]
    if missing or extra:
        raise I18nError(_t("TIN015", id=mid, a=missing, b=extra))
    esc, op = (esc_rsc, " . ") if kind == "rsc" else (esc_js, " + ")
    parts = []
    for t, v in segs:
        parts.append('"' + esc(v) + '"' if t == "lit" else (amap[v] if kind == "rsc" else "(" + amap[v] + ")"))
    if not parts:
        return '""'
    if len(parts) == 1 and segs[0][0] == "ph":
        parts.insert(0, '""')
    return op.join(parts)


def kind_of(path):
    return "rsc" if path.endswith(".rsc") else "js"


def expand(src, tab, kind, ascii_out=False):
    out, pos = [], 0
    for a, e, mid, args in find_markers(src):
        out.append(src[pos:a])
        out.append(render(mid, args, tab, kind, ascii_out or (kind == "rsc" and log_context(src, a))))
        pos = e
    out.append(src[pos:])
    return "".join(out)


# Comments of the templates that users edit are bilingual (DG1.7.4): "#de …"/"#en …" as a line of its own, ";#de … ;#en …"
# at the end of a code line. Everywhere else comments are English only.
LANG_MARK = "(?:^|(?<=;))#(%s)(?= |$)"


def lang_lines(src, lang, have=None):
    """Comments in several languages -> only those of lang, as normal comments; everything else unchanged."""
    have = have or langs()
    mark = re.compile(LANG_MARK % "|".join(have))
    if not re.search(r"(?m)^[ \t;]*#(?:%s)(?: |$)|;#(?:%s) " % ("|".join(have), "|".join(have)), src):
        return src
    out = []
    for line in src.split("\n"):
        body = line.lstrip()
        m = mark.match(body)
        if m:
            if m.group(1) == lang:
                out.append(line[:len(line) - len(body)] + "#" + body[m.end():])
            continue
        parts = re.split(r";#(%s) " % "|".join(have), line)
        if len(parts) > 1:
            texts = dict(zip(parts[1::2], (x.strip() for x in parts[2::2])))
            if lang in texts:
                line = parts[0] + ";# " + texts[lang]
            elif not parts[0].strip():
                continue
            else:
                line = parts[0].rstrip()
        out.append(line)
    return "\n".join(out)


def lang_gaps(src, have=None):
    """Line numbers of comments in one language without the other ones: every block of #de/#en lines and every line with
    ;#de/;#en has to name all languages."""
    have = have or langs()
    mark = re.compile(LANG_MARK % "|".join(have))
    gaps, block, start = [], set(), 0
    for i, line in enumerate(src.split("\n") + [""], 1):
        m = mark.match(line.lstrip())
        if m:
            start = start if block else i
            block.add(m.group(1))
            continue
        if block and block != set(have):
            gaps.append(start)
        block = set()
        tail = set(re.findall(r";#(%s) " % "|".join(have), line))
        if tail and tail != set(have):
            gaps.append(i)
    return gaps


_CACHE = {}


def table(lang, table_dir=TABLE_DIR):
    key = (lang, table_dir)
    if key not in _CACHE:
        _CACHE[key] = load_table(lang, table_dir)
    return _CACHE[key]


def expand_lang(src, lang, kind="js", table_dir=TABLE_DIR):
    """Source with markers and bilingual comments for one language (new-site.py, sitewizard.py, build.py, tests)."""
    if kind == "rsc":
        src = lang_lines(src, lang, langs(table_dir))
    return expand(src, table(lang, table_dir), kind)


def text(mid, lang, table_dir=TABLE_DIR, **kw):
    """Plain text of an ID (without code escaping), placeholders from kw - for Python tools and HTML."""
    ent = table(lang, table_dir)[mid]
    t = ent["text"]
    if ent["log"]:
        t = ("cfm-" + mid + t) if t.startswith(":") else ("cfm-" + mid + " " + t)
    out = []
    for k, v in parse_text(t):
        out.append(v if k == "lit" else str(kw[v]))
    return "".join(out)


_T_BUSY = False


def _t(mid, **kw):
    """Own texts of i18n.py (TIN...) in the output language (CFM_LANG, release-lang, locale - --lang of build/expand/text
    is the target language, not this one). The tables are what this tool checks: if they cannot be read, the ID with
    its values is shown instead, after trying the other languages (the guard stops the recursion while a broken table
    is being loaded)."""
    global _T_BUSY
    if not _T_BUSY:
        _T_BUSY = True
        try:
            first = tool_lang()
            for lg in [first] + [x for x in langs() if x != first]:
                try:
                    return text(mid, lg, **kw)
                except Exception:  # noqa: BLE001 - table missing or broken: next language
                    pass
        finally:
            _T_BUSY = False
    return mid + "".join(f" {k}={v}" for k, v in kw.items())


def tool_lang(cli=None, site=None, table_dir=TABLE_DIR):
    """Output language of the tools (DG1.7.2): --lang, then CFM_LANG, then the file lang of the site (overlay
    directory), then the language of a release archive (file release-lang), then the locale (de_* -> de, otherwise
    en). Unknown values fall through to the next source."""
    have = langs(table_dir)
    cands = [cli, os.environ.get("CFM_LANG")]
    if site:
        try:
            with open(os.path.join(site, "lang"), encoding="utf-8") as fh:
                cands.append(fh.read().strip())
        except OSError:
            pass
    try:
        with open(os.path.join(ROOT, "release-lang"), encoding="utf-8") as fh:
            cands.append(fh.read().strip())
    except OSError:
        pass
    loc = os.environ.get("LC_ALL") or os.environ.get("LC_MESSAGES") or os.environ.get("LANG") or ""
    cands.append("de" if loc.startswith("de") else "en")
    for c in cands:
        if c and c in have:
            return c
    return "en"


def argv_opt(name, argv=None):
    """Value of an option in the command line before argparse runs (to pick the language for --help)."""
    argv = sys.argv if argv is None else argv
    return next((argv[i + 1] for i, x in enumerate(argv[:-1]) if x == name), None)


def translator(lang, table_dir=TABLE_DIR):
    """t(ID, name=value ...) for a tool, bound to one language."""
    return lambda mid, **kw: text(mid, lang, table_dir, **kw)


BRE_META = set("\\.[]*^$")
ERE_META = BRE_META | set("+?(){}|")


def _re_char(c, meta, ere):
    if c in meta:
        return "\\" + c
    if c in ASCII_MAP:
        # the log has the ASCII conversion (to_ascii), otherwise the character itself: match both
        alt = "".join("\\" + x if x in meta else x for x in ASCII_MAP[c])
        return f"({c}|{alt})" if ere else f"\\({c}\\|{alt}\\)"
    return c


def text_re(mid, lang, ere=False, table_dir=TABLE_DIR, **kw):
    """Search pattern for grep (BRE, ERE with ere=True) from the text of an ID: literals escaped, values from kw
    unchanged (may be patterns themselves), missing placeholders as ".*" - for tests in every language.
    Several IDs "A|B": alternative (variants of the same message), values per ID only for its placeholders."""
    if "|" in mid:
        alts = [text_re(m, lang, ere, table_dir, **kw) for m in mid.split("|")]
        return "(" + "|".join(alts) + ")" if ere else "\\(" + "\\|".join(alts) + "\\)"
    ent = table(lang, table_dir)[mid]
    t = ent["text"]
    if ent["log"]:
        t = ("cfm-" + mid + t) if t.startswith(":") else ("cfm-" + mid + " " + t)
    meta = ERE_META if ere else BRE_META
    out = []
    for k, v in parse_text(t):
        if k == "lit":
            out.append("".join(_re_char(c, meta, ere) for c in v))
        else:
            out.append(str(kw[v]) if v in kw else ".*")
    # grep searches line by line and reads a pattern with a line break as several patterns: only the longest line
    return max("".join(out).split("\n"), key=len)


def build_dir(d, lang, table_dir=TABLE_DIR):
    """Replace markers below d; read the tables of the feature modules from d (lib/*.tsv) and remove them afterwards."""
    tab = load_table(lang, table_dir, lib_dir=None)
    mods = []
    for base, _, files in os.walk(d):
        mods += [os.path.join(base, f) for f in sorted(files) if MOD_TABLE_RE.match(f)]
    merge_modules(tab, [p for p in mods if MOD_TABLE_RE.match(os.path.basename(p)).group(2) == lang])
    n = 0
    for base, _, files in os.walk(d):
        for f in files:
            if not f.endswith(SRC_EXT):
                continue
            p = os.path.join(base, f)
            with open(p, encoding="utf-8") as fh:
                src = fh.read()
            try:
                new = lang_lines(src, lang, langs(table_dir)) if f.endswith(".rsc") else src
                if MARK_START in new:
                    new = expand(new, tab, kind_of(p))
            except I18nError as ex:
                raise I18nError(f"{p}: {ex}")
            if new == src:
                continue
            with open(p, "w", encoding="utf-8") as fh:
                fh.write(new)
            n += 1
    for p in mods:
        os.remove(p)
    return n


# ---------------------------------------------------------------- Catalog
CATALOG = {
    "de": ("Meldungen von cfm", "Erzeugt von `tools/i18n.py catalog` aus `cfm/i18n/de.tsv` und den Tabellen der "
           "Feature-Module (`cfm/work/lib/*.de.tsv`), nicht von Hand ändern. Jede Meldung beginnt mit ihrer ID "
           "`cfm-XXXnnn` (DG1.7.2). Werte für Auswertungen stehen direkt nach der ID mit Doppelpunkt "
           "(`cfm-WIF033:3 …`), `{name}` steht für einen eingesetzten Wert. Im Log stehen Umlaute als ae/oe/ue/ss "
           "(der Remote-Syslog von RouterOS kann kein UTF-8), in Ausgaben der Befehle wie hier. Die ID bleibt in allen Sprachen gleich: "
           "die englische Fassung steht in [../en/messages.md](../en/messages.md).",
           "Feature-Modul", "Meldung"),
    "en": ("cfm messages", "Generated by `tools/i18n.py catalog` from `cfm/i18n/en.tsv` and the tables of the "
           "feature modules (`cfm/work/lib/*.en.tsv`), do not edit. Every message starts with its ID `cfm-XXXnnn` "
           "(DG1.7.2). Values for evaluation follow the ID directly after a colon (`cfm-WIF033:3 …`), `{name}` "
           "stands for an inserted value. The ID is the same in all languages: the German version is in "
           "[../de/messages.md](../de/messages.md).",
           "Feature module", "Message"),
}


def _code(t):
    t = t.replace("\\n", "⏎").replace("|", "\\|")
    return "``" + t + "``" if "`" in t else "`" + t + "`"


def catalog(lang, root=ROOT, table_dir=TABLE_DIR):
    """Markdown of the message catalog: only messages with a visible ID (flag L), by area."""
    title, intro, feat, msgs = CATALOG.get(lang, CATALOG["en"])
    main = load_table(lang, table_dir, lib_dir=None)
    out = [f"# {title}", "", intro, ""]
    groups = []
    for area in sorted({m[:3] for m in main}):
        rows = [(m, e) for m, e in sorted(main.items()) if m[:3] == area and e["log"]]
        if rows:
            name = main.get(area + "000", {}).get("text", area)
            groups.append((f"{area} – {name}", rows))
    lib = os.path.join(root, "cfm", "work", "lib")
    for path in module_tables(lib, lang):
        tab = load_table_file(path)
        rows = [(m, e) for m, e in sorted(tab.items()) if e["log"]]
        if rows:
            mod = os.path.basename(path).rsplit(".", 2)[0]
            groups.append((f"{rows[0][0][:3]} – {feat} `lib/{mod}.rsc`", rows))
    out.append(" · ".join(f"[{g.split(' – ')[0]}](#{g.split(' – ')[0].lower()})" for g, _ in groups))
    for head, rows in groups:
        out += ["", f'<a id="{head[:3].lower()}"></a>', f"## {head}", "", f"| ID | {msgs[0].upper() + msgs[1:]} |",
                "|---|---|"]
        out += [f"| `cfm-{m}` | {_code(e['text'])} |" for m, e in rows]
    return "\n".join(out) + "\n"


def write_catalogs(check_only=False, root=ROOT):
    stale = []
    for lg in langs():
        path = os.path.join(root, "docs", lg, "messages.md")
        new = catalog(lg, root)
        old = open(path, encoding="utf-8").read() if os.path.exists(path) else None
        if old != new:
            stale.append(os.path.relpath(path, root))
            if not check_only:
                os.makedirs(os.path.dirname(path), exist_ok=True)
                with open(path, "w", encoding="utf-8") as fh:
                    fh.write(new)
    return stale


# ---------------------------------------------------------------- Check
EMBED_START = "# --- cfm-i18n: generated by tools/i18n.py embed from cfm/i18n/*.tsv, do not edit by hand ---"
EMBED_END = "# --- cfm-i18n end ---"
EMBED_ID_RE = re.compile(r"[\"']([A-Z]{3}[0-9]{3})[\"']")

EMBED_CODE = '''
import os as _i18n_os  # noqa: E402

def _i18n_lang(cli=None):
    """--lang, CFM_LANG, release-lang next to tools/, locale (de_* -> de, otherwise en)"""
    loc = _i18n_os.environ.get("LC_ALL") or _i18n_os.environ.get("LC_MESSAGES") or _i18n_os.environ.get("LANG") or ""
    cands = [cli, _i18n_os.environ.get("CFM_LANG")]
    try:
        with open(_i18n_os.path.join(_i18n_os.path.dirname(_i18n_os.path.dirname(_i18n_os.path.abspath(__file__))), "release-lang"),
                  encoding="utf-8") as fh:
            cands.append(fh.read().strip())
    except OSError:
        pass
    cands.append("de" if loc.startswith("de") else "en")
    return next((c for c in cands if c in _I18N), "en")


LANG = _i18n_lang()


def set_lang(lang):
    """Switch the language (e.g. --lang or a setting of the caller); unknown ones have no effect."""
    global LANG
    LANG = _i18n_lang(lang)


def T(mid, **kw):
    return _I18N[LANG][mid].format(**kw)
'''


def _fmt_text(mid, ent):
    """Tabellentext -> str.format-Vorlage (Klammern verdoppelt, Platzhalter {name}, Log-ID davor)."""
    t = ent["text"]
    if ent["log"]:
        t = ("cfm-" + mid + t) if t.startswith(":") else ("cfm-" + mid + " " + t)
    return "".join(v.replace("{", "{{").replace("}", "}}") if k == "lit" else "{" + v + "}" for k, v in parse_text(t))


def _strip_embed(src):
    a = src.find(EMBED_START)
    b = src.find(EMBED_END, a + 1) if a >= 0 else -1
    if a < 0 or b < 0:
        return None, None
    return src[:a], src[b + len(EMBED_END):]


EMBED_SH = '''
# Language: CFM_LANG (environment or configuration), release-lang next to tools/, locale (de_* -> de, otherwise en)
_cfm_lang() {
  local c rl
  rl="$(dirname "$(dirname "$(readlink -f "$0" 2>/dev/null || echo "$0")")")/release-lang"
  for c in "${1:-}" "${CFM_LANG:-}" "$(cat "$rl" 2>/dev/null || true)" \\
           "$(case "${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}" in de*) echo de;; *) echo en;; esac)"; do
    case " $_CFM_LANGS " in *" $c "*) echo "$c"; return;; esac
  done
  echo en
}
CFM_L=$(_cfm_lang)
# T ID [name=value ...] - text of the ID in $CFM_L, placeholders {name} replaced
T() {
  local id=$1 t kv k
  shift
  t=$(_cfm_text "$CFM_L:$id")
  for kv in "$@"; do k=${kv%%=*}; t=${t//"{$k}"/${kv#*=}}; done
  t=${t//"{{"/"{"}; printf '%s' "${t//"}}"/"}"}"
}
'''


def _sh_quote(s):
    return "'" + s.replace("'", "'\\''") + "'"


def embed(src, table_dir=TABLE_DIR, kind="py"):
    """Source with EMBED_START/EMBED_END -> source with the current block (IDs: all "ABC123" outside the block).
    kind "sh": shell functions T/_cfm_text instead of Python."""
    head, tail = _strip_embed(src)
    if head is None:
        raise I18nError(_t("TIN016", a=repr(EMBED_START), b=repr(EMBED_END)))
    if kind == "sh":
        ids = sorted(set(re.findall(r"\bT\s+([A-Z]{3}[0-9]{3})\b", head + tail)))
        out = [EMBED_START, f"_CFM_LANGS={_sh_quote(' '.join(langs(table_dir)))}", "_cfm_text() {", '  case "$1" in']
        for lg in langs(table_dir):
            tab = table(lg, table_dir)
            miss = [m for m in ids if m not in tab]
            if miss:
                raise I18nError(_t("TIN017", id=" ".join(miss), f=f"{lg}.tsv"))
            for m in ids:
                # Template with {name}; {{ }} stay until T() (replace placeholders first)
                t = tab[m]["text"]
                if tab[m]["log"]:
                    t = ("cfm-" + m + t) if t.startswith(":") else ("cfm-" + m + " " + t)
                out.append(f"    {lg}:{m}) printf '%s' {_sh_quote(unescape(t))};;")
        out += ['    *) printf \'%s\' "${1#*:}";;', "  esac", "}"]
        return head + "\n".join(out) + EMBED_SH + EMBED_END + tail
    ids = sorted(set(EMBED_ID_RE.findall(head + tail)))
    out = [EMBED_START, "_I18N = {"]
    for lg in langs(table_dir):
        tab = table(lg, table_dir)
        miss = [m for m in ids if m not in tab]
        if miss:
            raise I18nError(_t("TIN017", id=" ".join(miss), f=f"{lg}.tsv"))
        out.append(f"    {lg!r}: {{")
        out.extend(f"        {m!r}: {_fmt_text(m, tab[m])!r}," for m in ids)
        out.append("    },")
    out.append("}")
    return head + "\n".join(out) + EMBED_CODE + EMBED_END + tail


def embed_kind(path):
    """py or sh (extension .sh or shebang of a shell)"""
    if path.endswith(".sh"):
        return "sh"
    if path.endswith(".py"):
        return "py"
    with open(path, encoding="utf-8", errors="replace") as fh:
        first = fh.readline()
    return "sh" if re.match(r"#!.*\b(ba|da|)sh\b", first) else "py"


def embed_files(root=ROOT):
    for base, _, files in os.walk(os.path.join(root, "tools")):
        for f in sorted(files):
            if f != "i18n.py" and not f.endswith((".md", ".json", ".tsv", ".service", ".timer", ".example", ".pyc")):
                p = os.path.join(base, f)
                with open(p, encoding="utf-8", errors="replace") as fh:
                    if EMBED_START in fh.read():
                        yield p


def iter_sources(root=ROOT):
    for d in SRC_DIRS:
        for base, _, files in os.walk(os.path.join(root, d)):
            for f in sorted(files):
                if f.endswith(SRC_EXT):
                    yield os.path.join(base, f)


def template_files(root=ROOT):
    """Files that users edit or fill in, with comments in all languages (DG1.7.4)."""
    out = []
    for d in ("cfm/work", "cfm/work/hosts", "cfm/meta", "bootstrap"):
        d = os.path.join(root, *d.split("/"))
        if os.path.isdir(d):
            out += [os.path.join(d, f) for f in sorted(os.listdir(d)) if f.endswith(".rsc")]
    return out


def check(root=ROOT, table_dir=TABLE_DIR):
    errs, warns = [], []
    tabs = {}
    for lg in langs(table_dir):
        try:
            tabs[lg] = load_table(lg, table_dir, lib_dir=os.path.join(root, "cfm", "work", "lib"))
        except I18nError as ex:
            errs.append(str(ex))
    if errs:
        return errs, warns
    ref = tabs.get("de") or next(iter(tabs.values()))
    for lg, tab in tabs.items():
        for mid, ent in tab.items():
            try:
                ph = placeholders(ent["text"])
            except I18nError as ex:
                errs.append(f"{os.path.basename(ent['file'])}:{ent['line']} {mid}: {ex}")
                continue
            r = ref.get(mid)
            if r is None:
                errs.append(_t("TIN018", w=f"{os.path.basename(ent['file'])}:{ent['line']}", id=mid))
                continue
            if r is ent:
                continue
            if set(placeholders(r["text"])) != set(ph):
                errs.append(_t("TIN019", w=f"{os.path.basename(ent['file'])}:{ent['line']}", id=mid, a=placeholders(r['text']), b=ph))
            if r["log"] != ent["log"]:
                errs.append(_t("TIN020", w=f"{os.path.basename(ent['file'])}:{ent['line']}", id=mid))
            if machine_prefix(r["text"]) != machine_prefix(ent["text"]):
                errs.append(_t("TIN021", w=f"{os.path.basename(ent['file'])}:{ent['line']}", id=mid))
        for mid in ref:
            if mid not in tab:
                errs.append(_t("TIN022", f=f"{os.path.basename(ref[mid]['file'])[:-6]}{lg}.tsv", id=mid))
    lib = os.path.join(root, "cfm", "work", "lib")
    if os.path.isdir(lib):
        mods = {}
        for f in os.listdir(lib):
            m = MOD_TABLE_RE.match(f)
            if m:
                mods.setdefault(m.group(1), set()).add(m.group(2))
        for mod, have in sorted(mods.items()):
            if not os.path.exists(os.path.join(lib, mod + ".rsc")):
                errs.append(_t("TIN023", m=mod))
            for lg in set(tabs) - have:
                errs.append(_t("TIN024", m=mod, l=lg))
    for p in template_files(root):
        with open(p, encoding="utf-8") as fh:
            for line in lang_gaps(fh.read(), sorted(tabs)):
                errs.append(_t("TIN042", w=f"{os.path.relpath(p, root)}:{line}", l="/".join("#" + x for x in sorted(tabs))))
    used = {}
    for p in iter_sources(root):
        with open(p, encoding="utf-8") as fh:
            src = fh.read()
        if MARK_START not in src:
            continue
        rel = os.path.relpath(p, root)
        try:
            marks = find_markers(src)
        except I18nError as ex:
            errs.append(f"{rel}: {ex}")
            continue
        # markers in arguments of other markers count as well
        for m in re.finditer(r"\{%([A-Z]{3}[0-9]{3})", src):
            used.setdefault(m.group(1), []).append(f"{rel}:{src.count(chr(10), 0, m.start()) + 1}")
        for a, e, mid, args in marks:
            line = src.count("\n", 0, a) + 1
            ent = ref.get(mid)
            if ent and mid.startswith("X"):
                own = os.path.basename(ent["file"]).rsplit(".", 2)[0] + ".rsc"
                if os.path.basename(p) != own:
                    errs.append(_t("TIN025", w=f"{rel}:{line}", id=mid, o=own))
            for lg, tab in tabs.items():
                try:
                    render(mid, args, tab, kind_of(p))
                except I18nError as ex:
                    errs.append(f"{rel}:{line} [{lg}] {ex}")
    # IDs that tools use at run time: Python with i18n.text("ABC001"), shell with t/tx ABC001; an unknown ID of an
    # existing area is an error (otherwise the check would have no effect in the lab)
    areas = {m[:3] for m in ref}
    for base, _, files in os.walk(os.path.join(root, "tools")):
        for f in files:
            # .py, .sh and scripts without an extension with a shell shebang (e.g. tools/git-host/cfm-git-sync)
            noext = "." not in f and embed_kind(os.path.join(base, f)) == "sh"
            # .js of the configuration wizard (tools/wizard/, texts at run time from the embedded table)
            wiz = f.endswith(".js") and os.path.basename(base) == "wizard"
            if f.endswith(".py") or f.endswith(".sh") or noext or wiz:
                pat = r"[\"']([A-Z]{3}[0-9]{3})[\"']" if f.endswith((".py", ".js")) else r"\b([A-Z]{3}[0-9]{3})\b"
                with open(os.path.join(base, f), encoding="utf-8", errors="replace") as fh:
                    src = fh.read()
                head, tail = _strip_embed(src) if f != "i18n.py" else (None, None)
                if head is not None:
                    rel = os.path.relpath(os.path.join(base, f), root)
                    try:
                        if embed(src, table_dir, embed_kind(os.path.join(base, f))) != src:
                            errs.append(_t("TIN026", f=rel))
                    except I18nError as ex:
                        errs.append(f"{rel}: {ex}")
                    # Do not count the block as usage, line numbers after it stay
                    src = head + "\n" * src[len(head):len(src) - len(tail)].count("\n") + tail
                for m in re.finditer(pat, src):
                    used.setdefault(m.group(1), []).append(f)
                    if m.group(1) not in ref and m.group(1)[:3] in areas:
                        rel = os.path.relpath(os.path.join(base, f), root)
                        errs.append(f"{rel}:{src.count(chr(10), 0, m.start()) + 1}: " + _t("TIN014", id=m.group(1)))
    for area in sorted({m[:3] for m in ref if not m.startswith("X")}):
        if area + "000" not in ref:
            warns.append(_t("TIN027", a=area))
    for mid in ref:
        if mid not in used and not mid.endswith("000"):
            warns.append(_t("TIN028", id=mid))
    return errs, warns


def main(argv):
    if len(argv) < 2 or argv[1] in ("-h", "--help"):
        print(_t("TIN001"))
        return 0 if len(argv) >= 2 else 1
    cmd = argv[1]
    try:
        if cmd == "langs":
            print(" ".join(langs()))
            return 0
        if cmd in ("build", "expand"):
            if len(argv) != 5 or argv[2] != "--lang":
                print(_t("TIN029", c=cmd), file=sys.stderr)
                return 1
            lang, path = argv[3], argv[4]
            if lang not in langs():
                print(_t("TIN030", l=repr(lang), v=" ".join(langs())), file=sys.stderr)
                return 1
            if cmd == "build":
                n = build_dir(path, lang)
                print(_t("TIN031", n=n, l=lang))
            else:
                tab = load_table(lang)
                d = os.path.dirname(os.path.abspath(path))
                if os.path.abspath(d) != os.path.abspath(LIB_DIR):
                    merge_modules(tab, module_tables(d, lang))
                with open(path, encoding="utf-8") as fh:
                    src = fh.read()
                if path.endswith(".rsc"):
                    src = lang_lines(src, lang)
                sys.stdout.write(expand(src, tab, kind_of(path)))
            return 0
        if cmd == "text":
            # i18n.py text --lang <sprache> [--re|--ere] <ID> [name=wert ...]  Klartext bzw. grep-Muster (Tests)
            rest = argv[4:]
            mode = rest.pop(0) if rest and rest[0] in ("--re", "--ere") else None
            if len(argv) < 5 or argv[2] != "--lang" or not rest:
                print(_t("TIN032"), file=sys.stderr)
                return 1
            kw = dict(a.split("=", 1) for a in rest[1:])
            tab = table(argv[3])
            unknown = [m for m in rest[0].split("|") if m not in tab]
            if unknown:
                # never an empty pattern: grep -q "" would make every lab check pass
                sys.stdout.write("!!unknown-ID-" + "-".join(unknown) + "!!")
                print("\ni18n.py: " + _t("TIN014", id=" ".join(unknown)) + f" ({argv[3]})", file=sys.stderr)
                return 1
            if mode:
                sys.stdout.write(text_re(rest[0], argv[3], ere=mode == "--ere", **kw))
            else:
                sys.stdout.write(text(rest[0], argv[3], **kw))
            return 0
        if cmd == "catalog":
            stale = write_catalogs(check_only="--check" in argv)
            if "--check" in argv:
                if stale:
                    print(_t("TIN033", f=", ".join(stale)))
                    return 1
                print(_t("TIN034"))
            else:
                print(_t("TIN035", f=", ".join(stale) or _t("TIN036")))
            return 0
        if cmd == "embed":
            files = argv[2:] or list(embed_files())
            for p in files:
                with open(p, encoding="utf-8") as fh:
                    src = fh.read()
                new = embed(src, kind=embed_kind(p))
                if new != src:
                    with open(p, "w", encoding="utf-8") as fh:
                        fh.write(new)
                    print(_t("TIN037", f=os.path.relpath(p)))
            return 0
        if cmd == "check":
            errs, warns = check()
            for w in warns:
                print(_t("TIN038", w=w))
            for e in errs:
                print(_t("TIN039", e=e))
            print(_t("TIN040", e=len(errs), w=len(warns)))
            return 1 if errs else 0
    except I18nError as ex:
        print(_t("TIN039", e=ex), file=sys.stderr)
        return 1
    print(_t("TIN041", c=repr(cmd)), file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
