#!/usr/bin/env python3
"""Tests für tools/git-host/cfm-git-sync mit einem nachgemachten sftp: Commit, unveränderter Stand, Ausfall des Primary,
unvollständig geholter Stand, abgelehnte Argumente."""
import os
import pathlib
import shutil
import subprocess
import tempfile
import unittest

HERE = pathlib.Path(__file__).resolve().parent
# kopiert "-get -r <pfad> <ziel>" aus $FAKE/<host>/<pfad>; ohne das Verzeichnis des Hosts keine Verbindung
SFTP = """#!/usr/bin/env bash
while [ $# -gt 1 ]; do [ "$1" = -b ] && batch=$2; shift; done
src="$FAKE/${1#*@}"
[ -d "$src" ] || { echo "Connection refused" >&2; exit 255; }
while read -r _ _ from to; do [ -d "$src/$from" ] && cp -r "$src/$from" "$to"; done < "$batch"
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
        # in work/ gelöscht -> auch im Repo; meta/ fehlt ganz -> der letzte Stand bleibt
        self.assertEqual(self.git("ls-files").split(), [".gitattributes", "meta/inventory.rsc", "work/vlans.rsc"])
        self.assertIn("meta kam nicht von m1", r.stderr)

    def test_backup_manager_ohne_work(self):
        self.sync()
        shutil.rmtree(self.d / "m1")
        shutil.rmtree(self.d / "m2/cfm/work")
        self.put("m2", "meta/inventory.rsc", "zwei\n")
        r = self.sync()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("work/global.rsc", self.git("ls-files"))
        self.assertIn("Quelle: m2", self.git("log", "-1", "--format=%b"))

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
