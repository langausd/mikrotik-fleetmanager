#!/usr/bin/env python3
"""Tests for tools/upload-seed.sh against a replica of an SFTP server (a local directory as the manager):
only upload feature modules (DG4.6) if the site data use them, remove unused ones from the manager;
rsc-check before the upload."""
import os
import pathlib
import shutil
import subprocess
import sys
import tarfile
import tempfile
import textwrap
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
MODULE = sorted(f for f in os.listdir(ROOT / "cfm/work/lib") if f.count(".") == 2 and f.endswith(".rsc"))

# Replica of sftp: commands from -b <file>, -b - or stdin; paths relative to FAKE_SFTP_ROOT. In a batch an error aborts
# (except with "-" in front), "ls -1 <dir>" lists the path including the directory like RouterOS.
FAKE_SFTP = textwrap.dedent('''\
    #!/usr/bin/env python3
    import os, shutil, sys
    root = os.environ["FAKE_SFTP_ROOT"]
    args, batch, i = sys.argv[1:], None, 0
    while i < len(args):
        if args[i] in ("-b", "-P", "-i", "-o"):
            if args[i] == "-b":
                batch = args[i + 1]
            i += 2
        else:
            i += 1
    text = sys.stdin.read() if batch in (None, "-") else open(batch).read()
    log = open(os.environ["FAKE_SFTP_LOG"], "a")
    def rp(p):
        return os.path.join(root, p.lstrip("/"))
    rc = 0
    for line in text.splitlines():
        line = line.strip()
        if not line:
            continue
        print("sftp> " + line)
        log.write(line + "\\n")
        ign = line.startswith("-")
        cmd, *a = line.lstrip("-").split()
        try:
            if cmd == "pwd":
                print("Remote working directory: /")
            elif cmd == "ls":
                d = a[-1]
                for n in sorted(os.listdir(rp(d))):
                    print(d.rstrip("/") + "/" + n)
            elif cmd == "get":
                shutil.copy(rp(a[0]), a[1])
            elif cmd == "put":
                os.makedirs(os.path.dirname(rp(a[1])), exist_ok=True)
                shutil.copy(a[0], rp(a[1]))
            elif cmd == "mkdir":
                if os.path.isdir(rp(a[0])):   # wie RouterOS (upload-seed.sh blendet genau das aus)
                    print('remote mkdir "' + a[0] + '": Unknown status', file=sys.stderr)
                    rc = 0 if ign else 1
                    continue
                os.mkdir(rp(a[0]))
            elif cmd == "rm":
                os.remove(rp(a[0]))
            else:
                raise OSError("unbekannt: " + cmd)
        except OSError as e:
            print(line + ": " + str(e), file=sys.stderr)
            if not ign:
                rc = 1
                if batch is not None:
                    break
    sys.exit(rc)
''')


class UploadSeed(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.mgr = os.path.join(self.tmp, "mgr")
        os.makedirs(self.mgr)
        bin_ = os.path.join(self.tmp, "bin")
        os.makedirs(bin_)
        with open(os.path.join(bin_, "sftp"), "w") as fh:
            fh.write(FAKE_SFTP)
        os.chmod(os.path.join(bin_, "sftp"), 0o755)
        self.log = os.path.join(self.tmp, "sftp.log")
        self.env = dict(os.environ, PATH=bin_ + os.pathsep + os.environ["PATH"], FAKE_SFTP_ROOT=self.mgr,
                        FAKE_SFTP_LOG=self.log, CFM_LANG="de")

    def tearDown(self):
        shutil.rmtree(self.tmp)

    def upload(self, *args):
        r = subprocess.run([str(ROOT / "tools/upload-seed.sh"), "admin@manager", *args], env=self.env,
                           capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        return r.stdout + r.stderr

    def lib(self):
        d = os.path.join(self.mgr, "cfm/work/lib")
        return sorted(f for f in os.listdir(d) if f in MODULE)

    def site(self, name, text):
        p = os.path.join(self.mgr, "cfm/work", name)
        with open(p, "w", encoding="utf-8") as fh:
            fh.write(text)

    def test_erstes_aufsetzen_ohne_site_daten_alle(self):
        # without site data on the manager and without --site: all modules in case of doubt
        out = self.upload()
        self.assertIn("keine Site-Daten auf dem Manager", out)
        self.assertEqual(self.lib(), MODULE)

    def test_vorlage_ohne_features(self):
        out = self.upload("--site")
        self.assertIn("Feature-Module nicht hochgeladen", out)
        self.assertEqual(self.lib(), ["capsman.reprov.rsc"])
        # the framework code comes nevertheless
        self.assertTrue(os.path.isfile(os.path.join(self.mgr, "cfm/work/lib/lib.rsc")))
        self.assertTrue(os.path.isfile(os.path.join(self.mgr, "cfm/work/roles/router.rsc")))

    def read(self, rel):
        with open(os.path.join(self.mgr, "cfm/work", rel), encoding="utf-8") as fh:
            return fh.read()

    def test_ohne_kommentare(self):
        # DG1.9: framework code without comments and indentation, lines as in the source; site data unchanged
        out = self.upload("--site")
        self.assertIn("Kommentare entfernt:", out)
        quelle = (ROOT / "cfm/work/lib/agent.rsc").read_text(encoding="utf-8")
        agent = self.read("lib/agent.rsc")
        self.assertEqual(agent.count("\n"), quelle.count("\n"))
        self.assertFalse([z for z in agent.splitlines() if z.startswith(("#", " "))])
        self.assertTrue(self.read("roles/base.rsc").startswith("\n"))
        vorlage = (ROOT / "cfm/work/global.rsc").read_text(encoding="utf-8")
        self.assertEqual(self.read("global.rsc"), "".join(z.replace("#de ", "# ", 1) for z in vorlage.splitlines(True)
                                                         if not z.startswith("#en ")))  # comments in one language (DG1.7.4)

    def test_keep_comments(self):
        out = self.upload("--site", "--keep-comments")
        self.assertNotIn("Kommentare entfernt:", out)
        self.assertIn("\n# ", self.read("lib/agent.rsc"))

    def test_version_mit_git_stand(self):
        # TODO 106: $cfmVersion gets the Git state, the file in the repo stays unchanged
        out = self.upload("--site")
        kurz = subprocess.run(["git", "-C", str(ROOT), "rev-parse", "--short", "HEAD"], capture_output=True,
                              text=True).stdout.strip()
        with open(os.path.join(self.mgr, "cfm/work/lib/mgr-version.rsc"), encoding="utf-8") as fh:
            zeile = [z for z in fh.read().splitlines() if z.startswith(":global cfmVersion")]
        self.assertEqual(len(zeile), 1)
        self.assertRegex(zeile[0], r'^:global cfmVersion "\d+\.\d+\.\d+(-[0-9A-Za-z.]+)? \((v[^,)]*|' + kurz + r')(, modified)?\)"$')
        self.assertIn("Framework ", out)
        with open(ROOT / "cfm/work/lib/mgr-version.rsc", encoding="utf-8") as fh:
            self.assertNotIn("(", [z for z in fh.read().splitlines() if z.startswith(":global")][0])

    def test_site_daten_des_managers_entscheiden(self):
        self.upload("--all-features", "--site")
        self.assertEqual(self.lib(), MODULE)
        # switched on on the manager (e.g. in the cfm editor): SNMP and DNS with self-service
        self.site("global.rsc", ':global cfmG {"users"={"netadmin"="full"};"snmp"={"from"={"192.168.10.5"}}}\n')
        self.site("dns.rsc", ':global cfmDns {"self"={"zones"={"lan"}}}\n')
        out = self.upload()
        self.assertEqual(self.lib(), ["base.snmp.rsc", "capsman.reprov.rsc", "router.dns.rsc", "router.dnsreq.rsc"])
        self.assertIn("Feature-Module auf dem Manager entfernt:", out)
        self.assertIn(" base.bond", out)
        # the site data themselves stay untouched without --site
        with open(os.path.join(self.mgr, "cfm/work/dns.rsc"), encoding="utf-8") as fh:
            self.assertIn('"self"', fh.read())

    def test_overlay_mit_site(self):
        ov = os.path.join(self.tmp, "site")
        os.makedirs(os.path.join(ov, "hosts"))
        shutil.copy(ROOT / "cfm/work/vlans.rsc", ov)
        with open(os.path.join(ov, "vlans.rsc"), "a", encoding="utf-8") as fh:
            fh.write(':set ($cfmVlans->"30"->"isolate") "yes"\n')
        with open(os.path.join(ov, "authorized_keys.netadmin"), "w") as fh:
            fh.write("ssh-ed25519 AAAA x\n")
        self.upload("--overlay", ov, "--site")
        self.assertEqual(self.lib(), ["ap.fbwatch.rsc", "base.iso.rsc", "base.sshkeys.rsc", "capsman.reprov.rsc"])
        # later without --site: the data of the manager count (that is where they are now)
        self.upload("--overlay", ov)
        self.assertEqual(self.lib(), ["ap.fbwatch.rsc", "base.iso.rsc", "base.sshkeys.rsc", "capsman.reprov.rsc"])

    def _markers(self):
        """Files on the manager that still contain text markers {% %} (DG1.7.2: generator mandatory)."""
        rest = []
        for base, _, files in os.walk(os.path.join(self.mgr, "cfm")):
            for f in files:
                with open(os.path.join(base, f), encoding="utf-8", errors="replace") as fh:
                    if "{%" in fh.read():
                        rest.append(f)
        return rest

    def test_sprache_fehlt_bricht_ab(self):
        env = dict(self.env)
        del env["CFM_LANG"]
        r = subprocess.run([str(ROOT / "tools/upload-seed.sh"), "admin@manager"], env=env, capture_output=True, text=True)
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("--lang", r.stdout + r.stderr)
        self.assertFalse(os.path.exists(os.path.join(self.mgr, "cfm")))

    def test_sprache_en_ohne_marker(self):
        out = self.upload("--lang", "en")
        self.assertIn("en", out)
        self.assertEqual(self._markers(), [])
        with open(os.path.join(self.mgr, "cfm/work/lib/mgr-check.rsc"), encoding="utf-8") as fh:
            self.assertIn("cfm-CHK128 global.rsc: services names unknown service", fh.read())
        # Tables of the feature modules (lib/<role>.<feature>.<language>.tsv) do not go to the device
        self.assertEqual([f for f in os.listdir(os.path.join(self.mgr, "cfm/work/lib")) if f.endswith(".tsv")], [])
        with open(os.path.join(self.mgr, "cfm/work/lib/ap.fbwatch.rsc"), encoding="utf-8") as fh:
            self.assertIn("cfm-XFB001 CAPsMAN", fh.read())

    def test_sprache_aus_overlay_lang_nicht_hochgeladen(self):
        ov = os.path.join(self.tmp, "site")
        os.makedirs(ov)
        with open(os.path.join(ov, "lang"), "w") as fh:
            fh.write("en\n")
        env = dict(self.env)
        del env["CFM_LANG"]
        r = subprocess.run([str(ROOT / "tools/upload-seed.sh"), "admin@manager", "--overlay", ov], env=env,
                           capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(self._markers(), [])
        self.assertFalse(os.path.exists(os.path.join(self.mgr, "cfm/work/lang")))
        with open(os.path.join(self.mgr, "cfm/work/lib/lib.rsc"), encoding="utf-8") as fh:
            self.assertIn("adopted: ", fh.read())

    def test_release_archiv_sprache_fest(self):
        # Release archive (tools/release-build.py): texts already inserted, release-lang is the default, another
        # language is refused
        out = os.path.join(self.tmp, "dist")
        r = subprocess.run([sys.executable, str(ROOT / "tools/release-build.py"), "--worktree", "--lang", "en",
                            "--version", "0.0.1-test", "--out", out], capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        with tarfile.open(os.path.join(out, "cfm-0.0.1-test-en.tar.gz")) as tf:
            tf.extractall(self.tmp, filter="data")
        script = os.path.join(self.tmp, "cfm-0.0.1-test-en", "tools/upload-seed.sh")
        r = subprocess.run([script, "admin@manager", "--lang", "de"], env=self.env, capture_output=True, text=True)
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("Release-Archiv (en)", r.stderr)
        env = dict(self.env)
        del env["CFM_LANG"]
        r = subprocess.run([script, "admin@manager"], env=env, capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(self._markers(), [])
        with open(os.path.join(self.mgr, "cfm/work/lib/mgr-version.rsc"), encoding="utf-8") as fh:
            self.assertIn(':global cfmVersion "0.0.1-test"', fh.read())

    def test_bootstrap_gebaut_nur_im_wurzelverzeichnis(self):
        # --bootstrap with the template (markers): texts inserted, file only in the root directory, not below cfm/
        out = self.upload("--bootstrap", str(ROOT / "bootstrap/bootstrap-manager.rsc"))
        self.assertIn("bootstrap-manager.rsc", out)
        with open(os.path.join(self.mgr, "bootstrap-manager.rsc"), encoding="utf-8") as fh:
            self.assertNotIn("{%", fh.read())
        self.assertFalse(os.path.exists(os.path.join(self.mgr, "cfm/bootstrap")))

    def test_site_ohne_hostfiles_der_vorlage(self):
        # with --site and an overlay: host files only from the overlay, never those of the template (lab: ap1, cm1 …);
        # missing files directly in work/ are still added from the template and listed
        ov = os.path.join(self.tmp, "site")
        os.makedirs(os.path.join(ov, "hosts"))
        for f in ("global.rsc", "vlans.rsc"):
            shutil.copy(ROOT / "cfm/work" / f, ov)
        with open(os.path.join(ov, "hosts", "core1.rsc"), "w", encoding="utf-8") as fh:
            fh.write(':global cfmHost {"ports"={}}\n')
        out = self.upload("--overlay", ov, "--site")
        self.assertEqual(sorted(os.listdir(os.path.join(self.mgr, "cfm/work/hosts"))), ["core1.rsc"])
        self.assertIn("aus der Vorlage ergänzt (nicht im Overlay):", out)
        self.assertIn("mlag.rsc", out.split("aus der Vorlage ergänzt")[1].splitlines()[0])
        self.assertNotIn("vlans.rsc", out.split("aus der Vorlage ergänzt")[1].splitlines()[0])

    def test_profile_der_vorlage_fehlen(self):
        # TODO 100: profiles.rsc of the overlay replaces that of the template; missing profiles only as a note
        ov = os.path.join(self.tmp, "site")
        os.makedirs(os.path.join(ov, "hosts"))
        with open(ROOT / "cfm/work/profiles.rsc", encoding="utf-8") as fh:
            txt = fh.read()
        with open(os.path.join(ov, "profiles.rsc"), "w", encoding="utf-8") as fh:
            fh.write(txt.replace('  "vport"={"untag"="arg"};\n', "") + ':set ($cfmProfiles->"eigen") {"tag"="*"}\n')
        out = self.upload("--overlay", ov, "--site")
        zeile = [z for z in out.splitlines() if "Profile der Vorlage fehlen" in z]
        self.assertEqual(len(zeile), 1, out)
        self.assertIn(": vport (", zeile[0])
        # complete: no line
        shutil.copy(ROOT / "cfm/work/profiles.rsc", ov)
        self.assertNotIn("Profile der Vorlage fehlen", self.upload("--overlay", ov, "--site"))

    def test_all_features(self):
        self.upload("--site")
        out = self.upload("--all-features")
        self.assertNotIn("nicht hochgeladen (die Site", out)
        self.assertEqual(self.lib(), MODULE)

    def stand(self, r0, r2, **versionen):
        """Manager with rings and version files in the archive, e.g. v7="0.9.2 (abc)"; None = without mgr-version.rsc"""
        m = os.path.join(self.mgr, "cfm")
        os.makedirs(os.path.join(m, "meta"), exist_ok=True)
        with open(os.path.join(m, "meta/rings.dat"), "w") as fh:
            fh.write('{"latest":%d,"r0":%d,"r1":%d,"r2":%d}' % (r0, r0, r2, r2))
        for v, text in versionen.items():
            d = os.path.join(m, "archive", v, "lib")
            os.makedirs(d, exist_ok=True)
            if text is not None:
                with open(os.path.join(d, "mgr-version.rsc"), "w") as fh:
                    fh.write('# Kopf\n:global cfmVersion "%s"\n' % text)

    def test_update_nur_ab_0_9_2(self):
        # new manager (without rings.dat) and everything from 0.9.2 on (also -dev, -rc) works
        self.assertIn("Nächster Schritt am Manager: /system script run cfm-mgr", self.upload())
        self.stand(8, 7, v7="0.9.2-dev (57acfae)", v8="0.9.2")
        self.upload()
        self.stand(9, 9, v9="1.0.0")
        self.upload()
        # one ring is still at 0.9.1, 0.9.10 is newer than 0.9.2, without a version file it counts as too old
        for r0, r2, vs, geht in ((8, 6, {"v6": "0.9.1", "v8": "0.9.2"}, False), (5, 5, {"v5": "0.9.10"}, True), (4, 4, {"v4": None}, False)):
            self.stand(r0, r2, **vs)
            open(self.log, "w").close()
            r = subprocess.run([str(ROOT / "tools/upload-seed.sh"), "admin@manager"], env=self.env, capture_output=True, text=True)
            self.assertEqual(r.returncode, 0 if geht else 1, r.stdout + r.stderr)
            with open(self.log) as fh:
                self.assertEqual(any(z.startswith("put ") for z in fh), geht)
            if not geht:
                self.assertIn("nur ab 0.9.2", r.stderr)
                self.assertIn("v%d (cfm " % min(r0, r2), r.stderr)

    def test_rsc_check_bricht_ab(self):
        # Comment in an array literal (host file, 2026-11-06): stop before the first put, --no-check uploads
        ov = os.path.join(self.tmp, "site")
        os.makedirs(os.path.join(ov, "hosts"))
        with open(os.path.join(ov, "hosts", "ap9.rsc"), "w", encoding="utf-8") as fh:
            fh.write(':global cfmHost {\n  "location"="x";\n  # Kommentar\n  "stpPrio"="0xE000"\n}\n')
        r = subprocess.run([str(ROOT / "tools/upload-seed.sh"), "admin@manager", "--overlay", ov, "--site"],
                           env=self.env, capture_output=True, text=True)
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        self.assertIn("kommentar-im-array", r.stderr)
        self.assertIn("nichts hochgeladen", r.stderr)
        with open(self.log) as fh:
            self.assertNotIn("put ", fh.read())
        out = self.upload("--overlay", ov, "--site", "--no-check")
        self.assertIn("Seed hochgeladen", out)
        self.assertTrue(os.path.isfile(os.path.join(self.mgr, "cfm/work/hosts/ap9.rsc")))


if __name__ == "__main__":
    unittest.main()
