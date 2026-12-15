#!/usr/bin/env python3
"""rsc-strip – remove comments and indentation from framework code (.rsc) before it goes to the devices.

tools/upload-seed.sh runs it on its staging directory unless --keep-comments is given (DG1.9): in lib/ and
roles/, comment lines become empty and the indentation goes. Line numbers stay the same, so RouterOS errors
("line 123") still point to the right line of the source. Strings spanning lines and continuation lines stay as
they are. Site data (global.rsc, hosts/, …) keeps its comments: it is the admin's own documentation and lives
on the manager as the original.

Safety net: the token sequence of tools/rsc-check.py must be the same before and after; otherwise the file stays
unchanged and the tool reports an error.

Usage:
  tools/rsc-strip.py <work-dir> …   lib/*.rsc and roles/*.rsc below it, in place
Exit 0 ok, 1 if a file could not be stripped, 2 on wrong usage. Standard library only.
"""
import importlib.util
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import i18n  # noqa: E402

T = i18n.translator(i18n.tool_lang(i18n.argv_opt("--lang")))
DIRS = ("lib", "roles")

_spec = importlib.util.spec_from_file_location("rsc_check", os.path.join(HERE, "rsc-check.py"))
_rc = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_rc)


def strip(text):
    """Empty comment lines and drop indentation, outside strings and continuation lines; same number of lines."""
    out, in_str, cont = [], False, False
    for line in text.split("\n"):
        verbatim = in_str or cont
        j, s = 0, in_str
        while j < len(line):                      # string state at the end of this line
            c = line[j]
            if s:
                if c == "\\":
                    j += 2
                    continue
                if c == '"':
                    s = False
            elif c == '"':
                s = True
            elif c == "#" and not line[:j].strip():
                break                             # comment line: quotes in it do not count
            j += 1
        if verbatim:
            out.append(line)
        else:
            t = line.lstrip(" \t")
            out.append("" if t.startswith("#") else t)
        cont = not s and line.endswith("\\") and not line.lstrip().startswith("#")
        in_str = s
    return "\n".join(out)


def tokens(text):
    """Token sequence without line numbers and repeated line ends (what RouterOS parses)."""
    toks, _comments, unclosed = _rc.tokenize(text)
    out = []
    for kind, val, _line, _esc in toks:
        if kind == "NL" and (not out or out[-1][0] == "NL"):
            continue
        out.append((kind, val))
    return out, unclosed


def strip_file(path):
    """Strip one file in place; returns (bytes before, bytes after) or None if the tokens would change."""
    with open(path, encoding="utf-8") as fh:
        src = fh.read()
    new = strip(src)
    if tokens(new) != tokens(src) or new.count("\n") != src.count("\n"):
        return None
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(new)
    return len(src.encode("utf-8")), len(new.encode("utf-8"))


def strip_dir(work):
    """lib/*.rsc and roles/*.rsc below work; returns (files, bytes before, bytes after, failed paths)."""
    n = a = b = 0
    failed = []
    for d in DIRS:
        base = os.path.join(work, d)
        if not os.path.isdir(base):
            continue
        for f in sorted(os.listdir(base)):
            p = os.path.join(base, f)
            if not f.endswith(".rsc") or not os.path.isfile(p):
                continue
            r = strip_file(p)
            if r is None:
                failed.append(p)
                continue
            n, a, b = n + 1, a + r[0], b + r[1]
    return n, a, b, failed


def main(argv):
    dirs, i = [], 0
    while i < len(argv):
        if argv[i] == "--lang":
            i += 2
            continue
        dirs.append(argv[i])
        i += 1
    if not dirs or any(not os.path.isdir(d) for d in dirs):
        print(T("TRS001"), file=sys.stderr)
        return 2
    rc = 0
    for d in dirs:
        n, a, b, failed = strip_dir(d)
        for p in failed:
            print(T("TRS002", f=p), file=sys.stderr)
            rc = 1
        print(T("TRS003", n=n, a=f"{a / 1024:.0f}", b=f"{b / 1024:.0f}"))
    return rc


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
