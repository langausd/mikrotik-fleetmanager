#!/usr/bin/env python3
"""Builds the release archives of the framework, one per language (DG1.7.2, docs/de/RELEASE.md).

Usage: tools/release-build.py [--ref REF | --worktree] [--version X.Y.Z] [--lang de,en] [--out DIR]

The source contains only message IDs ({%APL012 host=$h%}, tools/i18n.py). Each archive is fully built for one
language: cfm/, bootstrap/ and tools/editor/install.html carry the texts of that language, no marker is left. The
tools keep all tables (cfm/i18n/), they choose the language at runtime. The documentation is included in all
languages (docs/de, docs/en). The file release-lang in the archive root names the language; tools/upload-seed.sh
takes it as default and refuses a different --lang (the texts are already built).

  --ref REF     build from git archive REF (default HEAD): only committed, tracked files
  --worktree    build from the tracked files of the working tree instead (test runs before a commit)
  --version     version for $cfmVersion and the file names (default: lib/mgr-version.rsc without "-dev")
  --lang        languages, comma-separated (default: all tables in cfm/i18n/)
  --out         output directory (default dist/), gets cfm-<version>-<lang>.tar.gz and SHA256SUMS

Checks per archive: no "{%" left in cfm/, bootstrap/ and install.html, .rsc files under work/ below the read limit
of RouterOS (tools/rsc-check.py), no site-* directory. Exit 1 on any error; nothing is uploaded or tagged.
"""
import argparse
import hashlib
import io
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import i18n  # noqa: E402

READ_LIMIT = 60000  # RouterOS reads about 60 KB per /file get ($cfmRelease rejects larger files under work/)
VERSION_RE = re.compile(r'^(:global cfmVersion ")([^"]*)(")$', re.M)


def fail(msg):
    print("ERROR: " + msg, file=sys.stderr)
    sys.exit(1)


def export_tree(dest, ref, worktree):
    """Files of REF (git archive) or of the working tree (tracked and new, not ignored) into dest."""
    if worktree:
        files = subprocess.run(["git", "-C", str(ROOT), "ls-files", "-z", "--cached", "--others", "--exclude-standard"], check=True,
                               capture_output=True).stdout.decode().split("\0")
        for f in filter(None, files):
            src = ROOT / f
            if not src.is_file():
                continue  # deleted but not committed
            (dest / f).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src, dest / f)
        return subprocess.run(["git", "-C", str(ROOT), "rev-parse", "--short", "HEAD"], check=True,
                              capture_output=True, text=True).stdout.strip() + "+worktree"
    data = subprocess.run(["git", "-C", str(ROOT), "archive", "--format=tar", ref], check=True,
                          capture_output=True).stdout
    with tarfile.open(fileobj=io.BytesIO(data)) as tf:
        tf.extractall(dest, filter="data")
    return subprocess.run(["git", "-C", str(ROOT), "rev-parse", "--short", ref], check=True,
                          capture_output=True, text=True).stdout.strip()


def build_lang(tree, lang, version, stage):
    """Copy of tree, built for lang, in stage/cfm-<version>-<lang>/."""
    top = stage / f"cfm-{version}-{lang}"
    shutil.copytree(tree, top)
    for d in ("site", ".claude"):
        shutil.rmtree(top / d, ignore_errors=True)
    for p in top.glob("site-*"):
        shutil.rmtree(p)
    # texts of the language into device code, web and bootstrap
    for d in ("cfm", "bootstrap"):
        i18n.build_dir(str(top / d), lang, table_dir=str(tree / "cfm/i18n"))
    # install.html with the bookmarklets of the language (tools/editor/build.py of this tree)
    # -B: no __pycache__ in the archive tree (build.py imports tools/i18n.py)
    r = subprocess.run([sys.executable, "-B", str(top / "tools/editor/build.py"), "--lang", lang, "--html",
                        str(top / "tools/editor/install.html")], capture_output=True, text=True)
    if r.returncode:
        fail(f"[{lang}] build.py: {r.stdout}{r.stderr}")
    # build.py wrote cfm/work/web/ again (with markers): build these once more
    i18n.build_dir(str(top / "cfm/work/web"), lang, table_dir=str(tree / "cfm/i18n"))
    vf = top / "cfm/work/lib/mgr-version.rsc"
    src = vf.read_text(encoding="utf-8")
    if not VERSION_RE.search(src):
        fail(f"{vf}: no line :global cfmVersion \"…\"")
    vf.write_text(VERSION_RE.sub(lambda m: m.group(1) + version + m.group(3), src), encoding="utf-8")
    (top / "release-lang").write_text(lang + "\n", encoding="utf-8")
    check_tree(top, lang)
    return top


def check_tree(top, lang):
    errs = []
    paths = [p for d in ("cfm", "bootstrap") for p in (top / d).rglob("*") if p.suffix in i18n.SRC_EXT]
    paths.append(top / "tools/editor/install.html")
    for p in paths:
        if i18n.MARK_START in p.read_text(encoding="utf-8"):
            errs.append(f"marker left in {p.relative_to(top)}")
    for p in (top / "cfm/work").rglob("*"):
        if p.is_file() and p.suffix in (".rsc", ".js") and p.stat().st_size > READ_LIMIT:
            errs.append(f"{p.relative_to(top)}: {p.stat().st_size} bytes (RouterOS reads about {READ_LIMIT})")
    if any(top.glob("site-*")):
        errs.append("site-* in the archive")
    for p in top.rglob("__pycache__"):
        errs.append(f"{p.relative_to(top)} in the archive")
    if errs:
        fail(f"[{lang}] " + "; ".join(errs))


def sha256(p):
    h = hashlib.sha256()
    with open(p, "rb") as fh:
        for b in iter(lambda: fh.read(1 << 16), b""):
            h.update(b)
    return h.hexdigest()


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    g = ap.add_mutually_exclusive_group()
    g.add_argument("--ref", default="HEAD")
    g.add_argument("--worktree", action="store_true")
    ap.add_argument("--version")
    ap.add_argument("--lang")
    ap.add_argument("--out", default=str(ROOT / "dist"))
    a = ap.parse_args()

    langs = a.lang.split(",") if a.lang else i18n.langs()
    for lg in langs:
        if lg not in i18n.langs():
            fail(f"language {lg!r} unknown (tables: {' '.join(i18n.langs())})")
    out = pathlib.Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="cfm-release-") as tmp:
        tmp = pathlib.Path(tmp)
        tree = tmp / "tree"
        tree.mkdir()
        rev = export_tree(tree, a.ref, a.worktree)
        r = subprocess.run([sys.executable, str(tree / "tools/i18n.py"), "check"], capture_output=True, text=True)
        if r.returncode:
            fail("i18n check:\n" + r.stdout + r.stderr)
        version = a.version
        if not version:
            m = VERSION_RE.search((tree / "cfm/work/lib/mgr-version.rsc").read_text(encoding="utf-8"))
            version = m.group(2).removesuffix("-dev")
        if not re.fullmatch(r"\d+\.\d+\.\d+(-[0-9A-Za-z.-]+)?", version):
            fail(f"version {version!r} is not SemVer")
        stage = tmp / "stage"
        stage.mkdir()
        names = []
        for lg in langs:
            top = build_lang(tree, lg, version, stage)
            name = f"{top.name}.tar.gz"
            with tarfile.open(out / name, "w:gz") as tf:
                tf.add(top, arcname=top.name, filter=lambda ti: (setattr(ti, "uid", 0), setattr(ti, "gid", 0),
                                                                  setattr(ti, "uname", ""), setattr(ti, "gname", ""),
                                                                  ti)[-1])
            names.append(name)
            print(f"{name}: {(out / name).stat().st_size // 1024} KiB")
    sums = out / "SHA256SUMS"
    old = {}
    if sums.exists():
        for line in sums.read_text().splitlines():
            h, _, n = line.partition("  ")
            old[n] = h
    for n in names:
        old[n] = sha256(out / n)
    sums.write_text("".join(f"{h}  {n}\n" for n, h in sorted(old.items())))
    print(f"version {version} from {rev}, SHA256SUMS in {out}")


if __name__ == "__main__":
    main()
