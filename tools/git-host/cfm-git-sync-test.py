#!/usr/bin/env python3
"""Tests for tools/git-host/cfm-git-sync with a mocked sftp: commit, unchanged state, failure of the primary,
incompletely fetched state, only new versions, long runs in the background, failed push, rejected arguments."""
import hashlib
import json
import os
import pathlib
import shutil
import subprocess
import tempfile
import time
import unittest

HERE = pathlib.Path(__file__).resolve().parent
# understands "-get [-r] <path> <target>" and "-ls -1 <path>" for $FAKE/<host>/<path> and writes them to $FAKE/log; without
# the directory of the host no connection, $FAKE/slow = seconds per connection
SFTP = """#!/usr/bin/env bash
while [ $# -gt 1 ]; do shift; done
src="$FAKE/${1#*@}"
[ -d "$src" ] || { echo "Connection refused" >&2; exit 255; }
[ -f "$FAKE/slow" ] && sleep "$(cat "$FAKE/slow")"
while read -r cmd a b c; do
  echo "sftp> $cmd $a $b $c"; echo "$cmd $a $b" >> "$FAKE/log"
  case "$cmd $a" in
    "-ls -1") [ -d "$src/$b" ] && for x in "$src/$b"/*; do echo "$b/${x##*/}"; done;;
    "-get -r") [ -d "$src/$b" ] && cp -r "$src/$b" "$c";;
    -get*) [ -f "$src/$a" ] && cp "$src/$a" "$b";;
  esac
done
exit 0
"""


@unittest.skipUnless(shutil.which("git") and shutil.which("flock"), "git oder flock fehlt")
class Sync(unittest.TestCase):
    def setUp(self):
        self.d = pathlib.Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.d)
        (self.d / "bin").mkdir()
        f = self.d / "bin/sftp"
        f.write_text(SFTP, encoding="utf-8")
        f.chmod(0o755)
        (self.d / "conf").write_text(f'MGR_HOSTS="m1 m2"\nREPO={self.d}/repo\nSSH_KEY=/dev/null\n', encoding="utf-8")
        for h in ("m1", "m2"):
            for x in ("work/global.rsc", "meta/inventory.rsc"):
                self.put(h, x, "eins\n")

    def put(self, host, path, text):
        p = self.d / host / "cfm" / path
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text, encoding="utf-8")

    def version(self, host, n, text, files=("dns.rsc", "lib/a.rsc")):
        for f in files:
            self.put(host, f"archive/v{n}/{f}", text)
        idx = {"date": text, "files": {f: hashlib.sha512(text.encode()).hexdigest() for f in files}}
        self.put(host, f"archive/v{n}/index.dat", json.dumps(idx, separators=(",", ":")))

    def fetched(self):
        """What has been fetched since the last call"""
        t = (self.d / "log").read_text(encoding="utf-8").split("\n")
        (self.d / "log").unlink()
        return [x.removeprefix("-get -r cfm/") for x in t if x.startswith("-get -r ")]

    def sync(self, cmd="release 7 cm1"):
        env = {**os.environ, "PATH": f"{self.d}/bin:{os.environ['PATH']}", "FAKE": str(self.d), "CFM_LANG": "de",
               "CFM_GIT_CONF": f"{self.d}/conf", "SSH_ORIGINAL_COMMAND": cmd, "HOME": str(self.d)}
        return subprocess.run([str(HERE / "cfm-git-sync")], env=env, capture_output=True, encoding="utf-8")

    def git(self, *a):
        return subprocess.run(["git", "-C", f"{self.d}/repo", *a], capture_output=True, encoding="utf-8").stdout

    def test_commit_und_unveraendert(self):
        r = self.sync()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("release 7 cm1", self.git("log", "--format=%s"))
        self.assertIn("work/global.rsc", self.git("ls-files"))
        self.assertIn("keine Änderung", self.sync().stdout)
        shutil.rmtree(self.d / "m1/cfm/meta")
        (self.d / "m1/cfm/work/global.rsc").unlink()
        self.put("m1", "work/vlans.rsc", "zwei\n")
        r = self.sync()
        # deleted in work/ -> in the repo as well; meta/ missing completely -> the last state stays
        self.assertEqual(self.git("ls-files").split(), [".gitattributes", "meta/inventory.rsc", "work/vlans.rsc"])
        self.assertIn("meta kam nicht von m1", r.stdout)

    def test_backup_manager_ohne_work(self):
        self.sync()
        shutil.rmtree(self.d / "m1")
        shutil.rmtree(self.d / "m2/cfm/work")
        self.put("m2", "meta/inventory.rsc", "zwei\n")
        r = self.sync()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("work/global.rsc", self.git("ls-files"))
        self.assertIn("Quelle: m2", self.git("log", "-1", "--format=%b"))

    def test_push_wird_nachgeholt(self):
        with (self.d / "conf").open("a", encoding="utf-8") as f:
            f.write(f"GIT_REMOTE={self.d}/remote.git\n")
        r = self.sync()
        self.assertEqual(r.returncode, 5, r.stdout)
        self.assertIn("ERR", r.stdout)
        self.assertIn("release 7 cm1", self.git("log", "--format=%s"))
        # the remote is back: the next run without a change pushes the commit
        subprocess.run(["git", "init", "-q", "--bare", "-b", "main", f"{self.d}/remote.git"], check=True)
        r = self.sync()
        self.assertEqual(r.returncode, 0, r.stdout)
        self.assertIn("keine Änderung", r.stdout)
        o = subprocess.run(["git", "-C", f"{self.d}/remote.git", "log", "--format=%s", "main"],
                           capture_output=True, encoding="utf-8").stdout
        self.assertIn("release 7 cm1", o)

    def test_archiv_nur_neue_versionen(self):
        self.version("m1", 1, "eins")
        self.version("m1", 2, "zwei")
        self.assertEqual(self.sync().returncode, 0)
        self.assertIn("archive/v1", self.fetched())
        self.version("m1", 3, "drei")
        shutil.rmtree(self.d / "m1/cfm/archive/v1")
        self.assertEqual(self.sync().returncode, 0)
        a = [x for x in self.fetched() if x.startswith("archive")]
        self.assertEqual(a, ["archive/v3"])
        files = self.git("ls-files", "archive").split()
        self.assertNotIn("archive/v1/dns.rsc", files)
        self.assertEqual([x for x in files if "/v2/" in x],
                         ["archive/v2/dns.rsc", "archive/v2/index.dat", "archive/v2/lib/a.rsc"])
        # same number with other contents (manager set up again) and a version that is incomplete in the repo
        self.version("m1", 2, "neu")
        (self.d / "repo/archive/v3/dns.rsc").unlink()
        self.assertEqual(self.sync().returncode, 0)
        self.assertEqual([x for x in self.fetched() if x.startswith("archive")], ["archive/v2", "archive/v3"])
        self.assertEqual(self.git("show", "HEAD:archive/v2/dns.rsc"), "neu")
        self.assertEqual(self.git("show", "HEAD:archive/v3/dns.rsc"), "drei")

    def test_langer_lauf_im_hintergrund(self):
        with (self.d / "conf").open("a", encoding="utf-8") as f:
            f.write("WAIT=1\n")
        (self.d / "slow").write_text("1", encoding="utf-8")
        t = time.monotonic()
        r = self.sync("release v8 -")
        self.assertLess(time.monotonic() - t, 2)
        self.assertEqual(r.returncode, 0)
        self.assertIn("Hintergrund", r.stdout)
        self.wait(lambda: "release v8" in self.git("log", "--format=%s"))
        # failure in the background: the next call reports it, a run that succeeds clears it
        (self.d / "m1").rename(self.d / "weg1")
        (self.d / "m2").rename(self.d / "weg2")
        self.assertEqual(self.sync().returncode, 4)
        (self.d / "weg1").rename(self.d / "m1")
        r = self.sync("state - -")
        self.assertEqual(r.returncode, 6)
        self.assertIn("Connection refused", r.stdout)
        self.wait(lambda: not (self.d / "repo.err").exists())
        self.assertEqual(self.sync("state - -").returncode, 0)
        self.wait(lambda: not list(self.d.glob("repo.out.*")))

    def wait(self, cond):
        for _ in range(100):
            if cond():
                return
            time.sleep(0.1)
        self.fail("timeout")

    def test_kein_manager_und_argumente(self):
        self.assertEqual(self.sync("x; rm -rf /").returncode, 2)
        self.assertEqual(self.sync("release ../x cm1").returncode, 2)
        shutil.rmtree(self.d / "m1")
        shutil.rmtree(self.d / "m2")
        r = self.sync()
        self.assertEqual(r.returncode, 4)
        self.assertIn("Connection refused", r.stdout)


if __name__ == "__main__":
    unittest.main()
