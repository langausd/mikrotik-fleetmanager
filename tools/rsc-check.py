#!/usr/bin/env python3
"""rsc-check – check RouterOS scripts (.rsc) statically for known pitfalls.

The rules come from the RouterOS peculiarities verified in the CHR lab (docs/en/ROUTEROS-QUIRKS.md).
They complement the syntax check (:parse in $cfmRelease) by errors that only show up with the real /import
or only on certain devices.

Usage:
  tools/rsc-check.py              all .rsc files tracked by Git and cfm/work/
  tools/rsc-check.py <path> …     files or directories, e.g. site/
  tools/rsc-check.py --staged     staged files, state in the index (pre-commit hook)
  tools/rsc-check.py --rules      list the rules

Exception for a line: comment in the line above or at the end of the line (;#)
  # rsc-check: allow <rule>[,<rule>]
Exit code 1 with errors; notes do not change it.
"""
import argparse
import glob
import os
import re
import subprocess
import sys
from collections import namedtuple

Finding = namedtuple("Finding", "path line level rule text")
FEHLER, HINWEIS = "FEHLER", "HINWEIS"
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import i18n  # noqa: E402
T = i18n.translator(i18n.tool_lang(i18n.argv_opt("--lang")))
LEVEL = {FEHLER: "TRC015", HINWEIS: "TRC016"}  # level in the output (language), FEHLER/HINWEIS stay the codes

REGELN = {'bracket-start': T('TRC001'), 'escape-argument': T('TRC002'), 'return-onerror': T('TRC003'), 'device-menu': T('TRC004'), 'array-parentheses': T('TRC005'), 'empty-array': T('TRC006'), 'comment-in-array': T('TRC007'), 'import-verbose': T('TRC008'), 'syntax': T('TRC009'), 'file-size': T('TRC010'), 'dotfile': T('TRC011'), 'json-type': T('TRC012'), 'log-ascii': T('TRC013'), 'feature-module': T('TRC014'), 'missing-global': T('TRC026'), 'missing-function': T('TRC027')}

# Menus that only exist on certain devices, with additional packages or from a certain RouterOS version on
# (ip/ssh/known-hosts: from 7.25 on, on 7.24.5 a syntax error when parsing lib.rsc, DS1.5.1)
GERAETEMENUES = re.compile(r"^/(system/routerboard|system/gps|interface/ethernet/switch|"
                           r"interface/ethernet/poe|interface/wireless|interface/lte|interface/w60g|"
                           r"ip/ssh/known-hosts)(/|$)")
# Sources whose text :deserialize reinterprets (version -> IP, date/time -> time value)
JSON_QUELLE = (r"\[\s*/system[/ ](?:resource[/ ]get\s+version|routerboard[/ ]get\s+[\w-]*firmware"
               r"|clock[/ ]get\s+(?:date|time)|package[/ ](?:update[/ ])?get\s+[\w-]*version)\s*\]")
JSON_VAR = re.compile(r":(?:local|set)\s+(\w+)\s+" + JSON_QUELLE)
# also through :parse (menus that do not exist everywhere): :local f [:parse ":return [/system/…]"] … [$f]
JSON_FN = re.compile(r':(?:local|set)\s+(\w+)\s+\[\s*:parse\s+"[^"]*?' + JSON_QUELLE.replace(r"\[", r"\[", 1))
# Value of an array field: :set ($a->"k") <value> or "k"=<value> in an array literal
JSON_FELD = re.compile(r':set\s+\(\$\w+->"[^"]*"\)\s+|(?<!\\)"[\w.-]+"=')
# Log calls (TODO 70): :log <topic> - their texts go to the syslog. $cfmLog/$cfmWarn convert umlauts at run time
# themselves ($cfmAsc) and show the text in the dry run (TODO 111), so they are excepted.
LOGRUF = re.compile(r":log\s+(?:info|warning|error|debug)\b")
STRING = re.compile(r'"((?:[^"\\]|\\.)*)"')
# Feature modules (DG4.6): $cfmFeat "<role>.<feature>" loads cfm/work/lib/<role>.<feature>.rsc, $cfmBody reads a script
# body of the same form
FEATRUF = re.compile(r'\$cfmFeat\s+"([^"]*)"|\[\s*\$cfmBody\s+"([^"]*)"')
FEATNAME = re.compile(r"[a-z-]+\.[a-z0-9-]+")
GROESSE_MAX = 60000        # like cfmParseWork in cfm/work/lib/mgr-core.rsc
GROESSE_HINWEIS = 50000
ALLOW = re.compile(r"rsc-check:\s*(?:allow|erlaubt)\s+([\w,-]+)")  # erlaubt: name until 0.9.2
# Rule names until 0.9.2: still valid in exceptions (site data keep their comments)
OLD_NAMES = {"klammer-anfang": "bracket-start", "geraetemenue": "device-menu", "array-klammern": "array-parentheses",
             "leeres-array": "empty-array", "kommentar-im-array": "comment-in-array", "dateigroesse": "file-size",
             "json-typ": "json-type", "feature-modul": "feature-module", "global-fehlt": "missing-global",
             "funktion-fehlt": "missing-function"}
IMPORT = ("/import", ":import", "import")
# Subdirectories of an overlay that tools/upload-seed.sh uploads (plus files at the top level)
UPLOAD_DIRS = ("hosts", "roles", "lib", "meta")


def tokenize(text):
    """Splits a script into tokens (kind, value, line, string contains \\").

    Kinds: W (word), STR, NL (line end), ; [ ] ( ) { }. Comments (# at the start of a statement)
    are returned separately as (line, text), strings that are not closed as line numbers."""
    toks, comments, unclosed = [], [], []
    i, n, line = 0, len(text), 1
    stmt_pos = True                          # a comment may start here
    while i < n:
        c = text[i]
        if c == "\\" and text.startswith("\n", i + 1):      # line continuation
            i, line = i + 2, line + 1
            continue
        if c == "\\" and text.startswith("\r\n", i + 1):
            i, line = i + 3, line + 1
            continue
        if c in " \t\r":
            i += 1
            continue
        if c == "\n":
            toks.append(("NL", c, line, False))
            i, line, stmt_pos = i + 1, line + 1, True
            continue
        if c == "#" and stmt_pos:
            j = text.find("\n", i)
            j = n if j < 0 else j
            comments.append((line, text[i:j]))
            i = j
            continue
        if c == '"':
            start, j, esc = line, i + 1, False
            while j < n and text[j] != '"':
                if text[j] == "\\" and j + 1 < n:
                    esc = esc or text[j + 1] == '"'
                    line += text[j + 1] == "\n"
                    j += 2
                    continue
                line += text[j] == "\n"
                j += 1
            if j >= n:
                unclosed.append(start)
                break
            toks.append(("STR", text[i + 1:j], start, esc))
            i, stmt_pos = j + 1, False
            continue
        if c in "[](){};":
            toks.append((c, c, line, False))
            i, stmt_pos = i + 1, c in ";{"
            continue
        j = i + 1
        while j < n and text[j] not in " \t\r\n[](){};\"":
            if text[j] == "\\" and text.startswith("\n", j + 1):
                break
            j += 1
        toks.append(("W", text[i:j], line, False))
        i, stmt_pos = j, False
    return toks, comments, unclosed


class Frame:
    """Eine offene Klammer: block {…} (Anweisungen), paren (…), bracket […]."""

    def __init__(self, kind, line, onerr, data=False):
        self.kind, self.line = kind, line
        self.onerr = onerr     # is in :onerror … in={} (up to a function body)
        self.data = data       # array literal (expression), not a statement block
        self.call = False      # bracket: [$f …]
        self.ntok = 0          # tokens within this bracket (without line ends)
        self.assign = False    # block directly after :global/:local <name>
        self.new_stmt()

    def new_stmt(self):
        self.first = True      # next token starts the statement or the content of the bracket
        self.prev = None       # previous token on this level
        self.words = []        # words of the current statement (block)
        self.stmt_call = False  # statement is a function call $f …


def check_rsc(path, text):
    toks, comments, unclosed = tokenize(text)
    out = []

    def add(line, rule, level=FEHLER):
        out.append(Finding(path, line, level, rule, REGELN[rule]))

    for line in unclosed:
        add(line, "syntax")
    stack = [Frame("block", 1, False)]
    daten = []                 # line ranges of open array literals
    line_start = True
    for kind, val, line, esc in toks:
        fr = stack[-1]
        if kind == "NL":
            if fr.kind == "block":
                fr.new_stmt()
            line_start = True
            continue
        at_line_start, line_start = line_start, False
        if kind not in ")]}":
            fr.ntok += 1
        if kind == ";":
            if fr.kind == "block":
                fr.new_stmt()
            continue
        direct = (fr.kind == "bracket" and fr.call) or (fr.kind == "block" and fr.stmt_call)
        if kind == "STR":
            if direct and esc:
                add(line, "escape-argument")
        elif kind == "W":
            if fr.first:
                if fr.kind == "block":
                    fr.stmt_call = val.startswith("$")
                    if val == ":return" and fr.onerr:
                        add(line, "return-onerror")
                elif fr.kind == "bracket":
                    fr.call = val.startswith("$")
            if fr.kind == "block":
                fr.words.append(val)
            if GERAETEMENUES.match(val):
                add(line, "device-menu")
            if val.lower() == "verbose=yes" and any(w in IMPORT for w in fr.words):
                add(line, "import-verbose")
        elif kind in "([{":
            if kind == "[" and fr.kind == "block" and fr.first and at_line_start:
                add(line, "bracket-start")
            onerr = fr.onerr
            data = False
            if kind == "{":
                pw = fr.prev[1] if fr.prev and fr.prev[0] == "W" else ""
                if direct and pw.endswith("="):
                    add(line, "array-parentheses")
                if pw == "in=" and fr.words[:1] == [":onerror"]:
                    onerr = True
                elif pw == "do=" and fr.words[:1] in ([":global"], [":local"]):
                    onerr = False                   # function body
                # Statements are in do={…}, else={…}, :onerror … in={…} and in a block at the start of a statement;
                # everything else is an array literal, and RouterOS does not tolerate comment lines in there.
                stmt = pw in ("do=", "else=") or (pw == "in=" and fr.words[:1] == [":onerror"])
                data = not (stmt or (fr.kind == "block" and fr.first))
            assign = kind == "{" and fr.kind == "block" and fr.words[:1] in ([":global"], [":local"]) \
                and len(fr.words) == 2
            fr.first, fr.prev = False, (kind, val)
            stack.append(Frame({"(": "paren", "[": "bracket", "{": "block"}[kind], line, onerr, data))
            stack[-1].assign = assign
            continue
        else:                                   # ) ] }
            want = {")": "paren", "]": "bracket", "}": "block"}[kind]
            if len(stack) == 1 or fr.kind != want:
                add(line, "syntax")
                if not any(f.kind == want for f in stack[1:]):
                    continue                    # ignore a surplus bracket
                while stack[-1].kind != want:
                    stack.pop()
            if stack[-1].data:
                daten.append((stack[-1].line, line))
            if stack[-1].assign and stack[-1].ntok == 0:
                add(stack[-1].line, "empty-array")
            stack.pop()
            fr = stack[-1]
        fr.first, fr.prev = False, (kind, val)
    letzte = toks[-1][2] if toks else 1
    for fr in stack[1:]:
        add(fr.line, "syntax")
        if fr.data:
            daten.append((fr.line, letzte))
    for line, _txt in comments:
        if any(a <= line < e for a, e in daten):
            add(line, "comment-in-array")

    # json-type: only in files that write JSON; variables per section (function :global … do={ up to the "}" at the start
    # of a line), so that locals of the same name elsewhere do not count
    if ":serialize" in text:
        quelle = re.compile(JSON_QUELLE)
        zeilen = text.split("\n")
        start = sorted({i for i, z in enumerate(zeilen) if re.match(r":global\s+\w+\s+do=", z)}
                       | {i + 1 for i, z in enumerate(zeilen) if re.match(r"\}\s*$", z)})
        for a, e in zip([0] + start, start + [len(zeilen)]):
            abschnitt = "\n".join(zeilen[a:e])
            names = set(JSON_VAR.findall(abschnitt))
            for fn in set(JSON_FN.findall(abschnitt)):
                names |= set(re.findall(r":(?:local|set)\s+(\w+)\s+\[\s*\$" + re.escape(fn) + r"\s*\]", abschnitt))
            var = re.compile(r"\$(" + "|".join(map(re.escape, sorted(names))) + r")\b") if names else None
            for no in range(a, e):
                zeile = zeilen[no]
                if zeile.lstrip().startswith("#"):
                    continue
                for m in JSON_FELD.finditer(zeile):
                    wert = zeile[m.end():].lstrip()
                    wert = wert[1:].lstrip() if wert.startswith("(") else wert
                    if quelle.match(wert) or (var and var.match(wert)):
                        add(no + 1, "json-type")

    stufe = FEHLER if "/cfm/work/" in "/" + path.replace(os.sep, "/") else HINWEIS
    for no, zeile in enumerate(text.split("\n"), 1):
        if zeile.lstrip().startswith("#") or not LOGRUF.search(zeile):
            continue
        if any(re.search(r"[^\x00-\x7f]", t) for t in STRING.findall(zeile)):
            add(no, "log-ascii", stufe)

    # Feature modules (DG4.6): name as in $cfmMfWant, role base or that of the file (roles/<r>.rsc, lib/<r>.<f>.rsc),
    # file exists (can only be checked if cfm/work/ is reachable)
    q = path.replace(os.sep, "/")
    m = re.search(r"(?:^|/)(?:roles/([a-z-]+)|lib/([a-z-]+)\.[a-z0-9-]+)\.rsc$", q)
    eigen = (m.group(1) or m.group(2)) if m else None
    i = ("/" + q).find("/cfm/work/")
    work = q[:i] + "cfm/work" if i >= 0 else None
    for no, zeile in enumerate(text.split("\n"), 1):
        if zeile.lstrip().startswith("#"):
            continue
        for fm in FEATRUF.finditer(zeile):
            name = fm.group(1) if fm.group(1) is not None else fm.group(2)
            ok = FEATNAME.fullmatch(name) is not None
            if ok and eigen is not None:
                ok = name.split(".")[0] in ("base", eigen)
            if ok and work is not None and os.path.isdir(os.path.join(work, "lib")):
                ok = os.path.isfile(os.path.join(work, "lib", name + ".rsc"))
            if not ok:
                add(no, "feature-module")

    if FRAMEWORK.search(q):
        for name, no in ohne_deklaration(toks):
            out.append(Finding(path, no, FEHLER, "missing-global", REGELN["missing-global"] + " (" + name + ")"))

    erlaubt = {}
    for line, txt in comments:
        m = ALLOW.search(txt)
        if m:
            erlaubt.setdefault(line, set()).update(OLD_NAMES.get(x, x) for x in m.group(1).split(","))
    out = [f for f in out if f.rule not in erlaubt.get(f.line, set()) | erlaubt.get(f.line - 1, set())]
    return sorted(set(out), key=lambda f: (f.line, f.rule))


FRAMEWORK = re.compile(r"(^|/)(lib|roles)/[^/]+\.rsc$")
DEFINIERT = re.compile(r":(?:global|set|local)\s+(cfm\w+)\s+(?:do=|\[|\$|\()")


def ohne_deklaration(toks):
    """Globals that a function body uses without declaring them there with :global -> [(name, line)]. RouterOS then sees
    them as empty, without an error. Every body (do={…} after :global/:local/:set <name>) counts on its own."""
    rumpf = [(set(), [])]
    alle, klammern, prev = [rumpf[0]], [], []
    for art, wert, zeile, _ in toks:
        if art == "W":
            decl, use = rumpf[-1]
            vor = prev[-1][1] if prev and prev[-1][0] == "W" else ""
            m = re.match(r"\$(cfm\w+)", wert)
            if m:
                use.append((m.group(1), zeile))
            if vor == ":set" and wert.startswith("cfm"):
                use.append((wert, zeile))
            if vor in (":global", ":local", ":for", ":foreach"):
                decl.update(wert.split(","))
        elif art == "STR":                    # "… $cfmX …" inserts the value, "\\$cfmX" belongs to a foreign script
            rumpf[-1][1].extend((n, zeile) for n in re.findall(r"(?<!\\)\$(cfm\w+)", wert))
        elif art == "{":
            fn = len(prev) >= 3 and prev[-1][1] == "do=" and prev[-3][1] in (":global", ":local", ":set")
            klammern.append(fn)
            if fn:
                rumpf.append((set(), []))
                alle.append(rumpf[-1])
        elif art == "}" and klammern and klammern.pop():
            rumpf.pop()
        prev = (prev + [(art, wert)])[-3:]
    return [(n, z) for decl, use in alle for n, z in use if n not in decl]


def check_calls(files, root):
    """Calls of cfm functions in lib/ and roles/ that do not exist anywhere (e.g. removed with a rebuild). RouterOS runs
    such a call without an error and returns nothing. files: [(path, bytes, …)]; plus the tree below root."""
    da, rufe = set(), []
    baum = [(p, open(p, "rb").read()) for d in ("lib", "roles") for p in glob.glob(os.path.join(root, "cfm/work", d, "*.rsc"))]
    for path, data in [(f[0], f[1]) for f in files] + baum:
        if FRAMEWORK.search(path.replace(os.sep, "/")):
            da.update(DEFINIERT.findall(data.decode("utf-8", "replace")))
    for path, data in [(f[0], f[1]) for f in files]:
        if not FRAMEWORK.search(path.replace(os.sep, "/")):
            continue
        toks = tokenize(data.decode("utf-8", "replace"))[0]
        for k, (art, wert, zeile, _) in enumerate(toks):
            m = re.fullmatch(r"\$(cfm\w+)", wert) if art == "W" else None
            if m and m.group(1) not in da and (k == 0 or toks[k - 1][0] in ("[", "NL", ";", "{")):
                rufe.append(Finding(path, zeile, FEHLER, "missing-function", REGELN["missing-function"] + " (" + m.group(1) + ")"))
    return rufe


def check_file(path, data, upload=True):
    """Checks a file: content (.rsc), size and name (below cfm/work/). upload=False: is at a place in an
    overlay from which tools/upload-seed.sh uploads nothing (e.g. exports as a note) - without the size rule.
    Sources with message IDs ({%ID …%}, DG1.7.2) are checked once per language, as the generator builds them
    (line numbers stay the same, the markers never span lines)."""
    if b"{%" in data and path.endswith(".rsc"):
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        import i18n
        seen, out = set(), []
        for lang in i18n.langs():
            try:
                built = i18n.expand(data.decode("utf-8"), i18n.load_table(lang), "rsc").encode("utf-8")
            except i18n.I18nError as ex:
                out.append(Finding(path, 1, FEHLER, "syntax", f"i18n ({lang}): {ex}"))
                continue
            for f in check_file(path, built, upload):
                if (f.line, f.rule) not in seen:
                    seen.add((f.line, f.rule))
                    out.append(f._replace(text=f.text + f" [{lang}]"))
        return out
    p = path.replace(os.sep, "/")
    work = "/cfm/work/" in "/" + p
    out = []
    if work and os.path.basename(p).startswith("."):
        out.append(Finding(path, 1, FEHLER, "dotfile", REGELN["dotfile"]))
    if work or (p.endswith(".rsc") and upload):
        if len(data) > GROESSE_MAX:
            out.append(Finding(path, 1, FEHLER, "file-size", REGELN["file-size"]))
        elif len(data) > GROESSE_HINWEIS:
            out.append(Finding(path, 1, HINWEIS, "file-size", REGELN["file-size"]))
    if p.endswith(".rsc"):
        out += check_rsc(path, data.decode("utf-8", "replace"))
    return out


def relevant(p):
    return p.endswith(".rsc") or p.startswith("cfm/work/")


def git(root, *args):
    return subprocess.run(["git", "-C", root, *args], capture_output=True, check=True).stdout


def files_from_git(root, staged):
    if staged:
        names = git(root, "diff", "--cached", "--name-only", "--diff-filter=ACMR", "-z").split(b"\0")
    else:
        names = git(root, "ls-files", "-z").split(b"\0")
    for name in filter(None, names):
        p = name.decode()
        if not relevant(p):
            continue
        if staged:
            yield p, git(root, "show", ":" + p), True
        elif os.path.isfile(os.path.join(root, p)):
            with open(os.path.join(root, p), "rb") as fh:
                yield p, fh.read(), True


def hochgeladen(rel):
    """Does upload-seed.sh upload this file of an overlay? rel = path relative to the overlay (TODO 60)"""
    teile = rel.replace(os.sep, "/").split("/")
    return len(teile) == 1 or teile[0] in UPLOAD_DIRS


def files_from_paths(paths):
    def emacs(name):                          # backup, auto-save and lock files
        return name.endswith("~") or name.startswith(".#") or (name.startswith("#") and name.endswith("#"))

    def want(p):
        return p.endswith(".rsc") or "/cfm/work/" in "/" + p.replace(os.sep, "/")

    for arg in paths:
        if os.path.isdir(arg):
            cands = [os.path.join(d, f) for d, _, fs in os.walk(arg) for f in sorted(fs)]
        else:
            cands = [arg]
        for p in cands:
            if emacs(os.path.basename(p)) or not os.path.isfile(p) or not want(p):
                continue
            up = not os.path.isdir(arg) or hochgeladen(os.path.relpath(p, arg))
            with open(p, "rb") as fh:
                yield os.path.relpath(p), fh.read(), up


def main(argv=None):
    ap = argparse.ArgumentParser(description=T("TRC017"),
                                 epilog=T("TRC018"))
    ap.add_argument("pfade", nargs="*", help=T("TRC019"))
    ap.add_argument("--staged", action="store_true", help=T("TRC020"))
    ap.add_argument("--rules", dest="regeln", action="store_true", help=T("TRC021"))
    ap.add_argument("--lang", help=T("TRC025"))
    a = ap.parse_args(argv)
    if a.regeln:
        for rule, text in REGELN.items():
            print(f"{rule:17} {text}")
        return 0
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    if a.pfade:
        files = list(files_from_paths(a.pfade))
    else:
        try:
            files = list(files_from_git(root, a.staged))
        except (OSError, subprocess.CalledProcessError) as e:
            print(T("TRC022", e=e), file=sys.stderr)
            return 2
    findings = [f for p, data, up in files for f in check_file(p, data, up)] + check_calls(files, root)
    for f in sorted(findings, key=lambda f: (f.path, f.line, f.rule)):
        print(f"{f.path}:{f.line}: {T(LEVEL[f.level])} [{f.rule}] {f.text}")
    nf = sum(f.level == FEHLER for f in findings)
    nh = len(findings) - nf
    if files or not a.staged:
        print(T("TRC023", n=len(files), f=nf, h=nh), file=sys.stderr)
    if nf and a.staged:
        print(T("TRC024"), file=sys.stderr)
    return 1 if nf else 0


if __name__ == "__main__":
    sys.exit(main())
