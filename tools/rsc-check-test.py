#!/usr/bin/env python3
"""Tests for tools/rsc-check.py: per rule one finding and the cases that must not be findings."""
import importlib.util
import os
import pathlib
import subprocess
import tempfile
import unittest

_spec = importlib.util.spec_from_file_location("rsc_check", pathlib.Path(__file__).with_name("rsc-check.py"))
rc = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(rc)


def rules(text, path="x.rsc", ohne=("missing-global",)):
    """Rules with a finding; missing-global only on request (the snippets here do not declare their globals)"""
    return sorted({f.rule for f in rc.check_file(path, text.encode())} - set(ohne))


def lines(text, path="x.rsc"):
    return [(f.line, f.rule) for f in rc.check_file(path, text.encode())]


class KlammerAnfang(unittest.TestCase):
    def test_fund(self):
        self.assertEqual(lines(':global f\n[$f x=1]\n'), [(2, "bracket-start")])
        self.assertEqual(rules('  [/system/identity/get name]\n'), ["bracket-start"])

    def test_kein_fund(self):
        self.assertEqual(rules(':local a [$f x=1]\n$f x=1\n'), [])
        self.assertEqual(rules(':local a ($x .\n  [$f])\n'), [])       # Fortsetzung in Klammern
        self.assertEqual(rules(':if (true) do={ [$f] }\n'), [])        # not at the start of the line
        self.assertEqual(rules('# [$f] im Kommentar\n'), [])


class LeeresArray(unittest.TestCase):
    def test_fund(self):
        self.assertEqual(lines(':global a {}\n'), [(1, "empty-array")])
        self.assertEqual(lines('# x\n:global a {\n}\n'), [(2, "empty-array")])
        self.assertEqual(rules(':local a {}\n'), ["empty-array"])

    def test_kein_fund(self):
        self.assertEqual(rules(':global a ({})\n'), [])
        self.assertEqual(rules(':global a {\n  "x"=1\n}\n'), [])
        self.assertEqual(rules(':global p {\n  "peers"={\n  }\n}\n'), [])   # nested allowed
        self.assertEqual(rules(':global f do={}\n'), [])                     # empty function
        self.assertEqual(rules('$f p=({})\n'), [])


class KommentarImArray(unittest.TestCase):
    def test_fund(self):
        self.assertEqual(lines(':global p {\n  "a"={"x"=1};\n  # Kommentar\n  "b"={"x"=2}\n}\n'),
                         [(3, "comment-in-array")])
        self.assertEqual(rules(':local v {\n  "a"=1;\n  # dazu\n  "b"=2\n}\n'), ["comment-in-array"])

    def test_kein_fund(self):
        self.assertEqual(rules('# davor\n:global p {\n  "a"=1\n}\n# danach\n'), [])
        self.assertEqual(rules(':global f do={\n  # im Funktionsrumpf\n  :return 1\n}\n'), [])
        self.assertEqual(rules(':onerror e in={\n  # im Fehlerblock\n  :put 1\n} do={ :put 2 }\n'), [])
        self.assertEqual(rules(':if (true) do={\n  :put 1\n} else={\n  # im else-Zweig\n  :put 2\n}\n'), [])
        self.assertEqual(rules(':foreach a in={"x";"y"} do={\n  # im Schleifenrumpf\n  :put $a\n}\n'), [])


class EscapeArgument(unittest.TestCase):
    def test_fund(self):
        self.assertEqual(rules('$cfmLog msg="a \\"b\\""\n'), ["escape-argument"])
        self.assertEqual(rules('$cfmLog "a \\"b\\""\n'), ["escape-argument"])
        self.assertEqual(rules(':local r [$f cmd="x \\"y\\""]\n'), ["escape-argument"])

    def test_kein_fund(self):
        self.assertEqual(rules(':local m "a \\"b\\""\n$cfmLog msg=$m\n'), [])
        self.assertEqual(rules('$f cmd=("a \\"" . $x . "\\"")\n'), [])  # Ausdruck in Klammern
        self.assertEqual(rules(':put "a \\"b\\""\n'), [])               # not a function call
        self.assertEqual(rules('$f cmd=":put \\$x"\n'), [])             # \$ is not \"


class ReturnOnerror(unittest.TestCase):
    def test_fund(self):
        self.assertEqual(rules(':global f do={ :onerror e in={ :return 1 } do={} }\n'), ["return-onerror"])
        self.assertEqual(lines(':onerror e in={\n  :if (true) do={\n    :return 1\n  }\n} do={}\n'),
                         [(3, "return-onerror")])

    def test_kein_fund(self):
        self.assertEqual(rules(':onerror e in={ :set r 1 } do={}\n:return $r\n'), [])
        self.assertEqual(rules(':onerror e in={ :local g do={ :return 1 } } do={}\n'), [])
        self.assertEqual(rules(':onerror e in={ :set r 1 } do={ :return 0 }\n'), [])
        self.assertEqual(rules(':if (true) do={ :return 1 }\n'), [])


class Geraetemenue(unittest.TestCase):
    def test_fund(self):
        self.assertEqual(rules('/system/routerboard/settings/set auto-upgrade=yes\n'), ["device-menu"])
        self.assertEqual(rules(':local s [/interface/ethernet/switch/find]\n'), ["device-menu"])
        self.assertEqual(rules(':local k [/ip/ssh/known-hosts/find]\n'), ["device-menu"])
        self.assertEqual(rules(':local f [:parse "/ip/ssh/known-hosts/remove \\$1"]\n'), [])

    def test_kein_fund(self):
        self.assertEqual(rules('/system routerboard settings set auto-upgrade=yes\n'), [])
        self.assertEqual(rules('$cfmSet m="/system/routerboard/settings" p=({"auto-upgrade"="yes"})\n'), [])
        self.assertEqual(rules('# /system/routerboard\n/system/license/get system-id\n'), [])


class ArrayKlammern(unittest.TestCase):
    def test_fund(self):
        self.assertEqual(rules('$cfmEnsure m="/x" k="y" p={"a"=1}\n'), ["array-parentheses"])

    def test_kein_fund(self):
        self.assertEqual(rules('$cfmEnsure m="/x" k="y" p=({"a"=1})\n'), [])
        self.assertEqual(rules(':if (true) do={ :put 1 } else={ :put 2 }\n'), [])
        self.assertEqual(rules(':foreach u in={"a";$b} do={ :put $u }\n'), [])


class ImportVerbose(unittest.TestCase):
    def test_fund(self):
        self.assertEqual(rules('/import x.rsc verbose=yes\n'), ["import-verbose"])

    def test_kein_fund(self):
        self.assertEqual(rules('/import x.rsc verbose=no\n'), [])
        self.assertEqual(rules('# /import x.rsc verbose=yes\n'), [])


class Syntax(unittest.TestCase):
    def test_fund(self):
        self.assertEqual(lines(':if (true) do={\n:put 1\n'), [(1, "syntax")])
        self.assertEqual(rules(':put "abc\n'), ["syntax"])
        self.assertEqual(rules(':put 1 }\n'), ["syntax"])
        self.assertEqual(rules(':put [:len (1]\n'), ["syntax"])

    def test_kein_fund(self):
        self.assertEqual(rules(':put "a { [ ( # b"\n'), [])
        self.assertEqual(rules(':local x 1 ;# comment with { and "\n'), [])
        self.assertEqual(rules(':put ("a" . \\\n  "b")\n'), [])                # line continuation


class Ausnahme(unittest.TestCase):
    def test_zeile_darueber(self):
        self.assertEqual(rules('# rsc-check: allow bracket-start\n[$f]\n'), [])

    def test_zeilenende(self):
        self.assertEqual(rules('/import x.rsc verbose=yes ;# rsc-check: erlaubt import-verbose\n'), [])

    def test_andere_regel_bleibt(self):
        # names until 0.9.2, in site data
        self.assertEqual(rules('# rsc-check: erlaubt klammer-anfang\n[$f]\n'), [])
        self.assertEqual(set(rc.OLD_NAMES.values()) - set(rc.REGELN), set())
        self.assertEqual(rules('# rsc-check: erlaubt syntax\n[$f]\n'), ["bracket-start"])


class JsonTyp(unittest.TestCase):
    def test_fund(self):
        self.assertEqual(lines(':local s ({})\n:set ($s->"ros") [/system/resource/get version]\n:put [:serialize to=json $s]\n'),
                         [(2, "json-type")])
        self.assertEqual(lines(':local v [/system routerboard get upgrade-firmware]\n:set ($st->"fw") $v\n'
                               ':put [:serialize to=json $st]\n'), [(2, "json-type")])
        # through a :parse function (menu missing on a CHR) as with the error of the firmware lock
        self.assertEqual(lines(':local fu [:parse ":return [/system/routerboard/get upgrade-firmware]"]\n'
                               ':set u [$fu]\n:set ($st->"fw") $u\n:put [:serialize to=json $st]\n'),
                         [(3, "json-type")])
        self.assertEqual(rules(':local ix ({"d"=([/system/clock/get date] . " x")})\n:put [:serialize to=json $ix]\n'),
                         ["json-type"])

    def test_kein_fund(self):
        # Prefix in front, no JSON in the file, local of the same name in another function
        self.assertEqual(rules(':set ($s->"fw") ("v" . [/system/resource/get version])\n:put [:serialize to=json $s]\n'), [])
        self.assertEqual(rules(':set ($s->"ros") [/system/resource/get version]\n'), [])
        self.assertEqual(rules(':global a do={\n  :local cur [/system/resource/get version]\n}\n'
                               ':global b do={\n  :set ($s->"f") $cur\n  :put [:serialize to=json $s]\n}\n'), [])
        self.assertEqual(rules('# rsc-check: allow json-type\n:set ($s->"ros") [/system/resource/get version]\n'
                               ':put [:serialize to=json $s]\n'), [])

class Dateien(unittest.TestCase):
    def test_groesse(self):
        big = "# " + "x" * (rc.GROESSE_MAX + 10) + "\n"
        self.assertEqual(rc.check_file("cfm/work/lib/a.rsc", big.encode())[0][2:4], (rc.FEHLER, "file-size"))
        mid = "# " + "x" * (rc.GROESSE_HINWEIS + 10) + "\n"
        self.assertEqual(rc.check_file("cfm/work/lib/a.rsc", mid.encode())[0][2:4], (rc.HINWEIS, "file-size"))
        self.assertEqual(rc.check_file("cfm/work/meta/x.dat", big.encode())[0][2:4], (rc.FEHLER, "file-size"))

    def test_groesse_overlay(self):
        # TODO 60: in an overlay the size only counts for files that upload-seed.sh uploads
        big = "# " + "x" * (rc.GROESSE_MAX + 10) + "\n"
        self.assertEqual(rc.check_file("site/ist/export.rsc", big.encode(), upload=False), [])
        self.assertEqual(rc.check_file("site/hosts/sw1.rsc", big.encode())[0][2:4], (rc.FEHLER, "file-size"))
        self.assertEqual([rc.hochgeladen(x) for x in ("vlans.rsc", "hosts/sw1.rsc", "meta/inventory.rsc",
                                                       "ist/export.rsc", "umzug/2026/leases-A.rsc")],
                         [True, True, True, False, False])

    def test_dotfile(self):
        self.assertEqual(rules("", "cfm/work/hosts/.sw1.rsc"), ["dotfile"])
        self.assertEqual(rules("", "tools/.x.rsc"), [])

    def test_git(self):
        # Pre-commit hook (--staged) and default run return per file (path, content, uploaded)
        with tempfile.TemporaryDirectory() as d:
            subprocess.run(["git", "init", "-q", d], check=True)
            os.makedirs(os.path.join(d, "cfm/work/lib"))
            with open(os.path.join(d, "cfm/work/lib/a.rsc"), "w") as fh:
                fh.write(":put 1\n")
            subprocess.run(["git", "-C", d, "add", "cfm/work/lib/a.rsc"], check=True)
            for staged in (True, False):
                self.assertEqual(list(rc.files_from_git(d, staged)), [("cfm/work/lib/a.rsc", b":put 1\n", True)])


class LogAscii(unittest.TestCase):
    def test_fund(self):
        self.assertEqual(lines(':log info "cfm: läuft"\n', "cfm/work/lib/a.rsc"), [(1, "log-ascii")])
        # $cfmLog/$cfmWarn convert at run time (TODO 111)
        self.assertEqual(rules('$cfmLog ("geändert: " . $k)\n', "cfm/work/lib/a.rsc"), [])
        self.assertEqual(rules(':log warning ("cfm: a – b")\n', "cfm/work/roles/r.rsc"), ["log-ascii"])
        # outside cfm/work/ (overlay, bootstrap) only a note
        f = rc.check_file("site/hosts/sw1.post.rsc", ':log warning "Prüfung"\n'.encode())
        self.assertEqual([(x.rule, x.level) for x in f], [("log-ascii", rc.HINWEIS)])

    def test_kein_fund(self):
        p = "cfm/work/lib/a.rsc"
        self.assertEqual(rules(':log info "cfm: laeuft"\n', p), [])
        self.assertEqual(rules(':put "läuft"\n', p), [])                 # terminal, not log
        self.assertEqual(rules('# :log info "läuft"\n', p), [])          # comment
        self.assertEqual(rules(':log info "x"; # läuft\n', p), [])       # umlaut only in the comment
        self.assertEqual(rules('# rsc-check: erlaubt log-ascii\n:log info "ä"\n', p), [])


class FeatureModul(unittest.TestCase):
    def test_fund(self):
        self.assertEqual(rules('$cfmFeat "Base.SNMP"\n'), ["feature-module"])                  # Name
        self.assertEqual(rules('$cfmFeat "snmp"\n'), ["feature-module"])                       # without the role
        self.assertEqual(rules('$cfmFeat "router.dns"\n', "site/roles/base.rsc"), ["feature-module"])  # foreign role
        self.assertEqual(rules(':local b [$cfmBody "Router.DnsReq"]\n'), ["feature-module"])             # script body
        with tempfile.TemporaryDirectory() as d:
            os.makedirs(os.path.join(d, "cfm/work/lib"))
            self.assertEqual(rules('$cfmFeat "base.fehlt"\n', os.path.join(d, "cfm/work/roles/base.rsc")),
                             ["feature-module"])

    def test_kein_fund(self):
        self.assertEqual(rules('$cfmFeat "base.snmp"\n', "site/roles/router.rsc"), [])
        self.assertEqual(rules('$cfmFeat "router.dns"\n', "site/roles/router.rsc"), [])
        self.assertEqual(rules('$cfmFeat "router.dns-self"\n', "site/lib/router.dns.rsc"), [])
        self.assertEqual(rules('$cfmFeat $n\n'), [])                                           # variable
        self.assertEqual(rules(':local b [$cfmBody "capsman.ssid"]\n', "site/lib/lib-wifi.rsc"), [])
        self.assertEqual(rules('# $cfmFeat "x"\n'), [])                                        # comment
        with tempfile.TemporaryDirectory() as d:
            os.makedirs(os.path.join(d, "cfm/work/lib"))
            open(os.path.join(d, "cfm/work/lib/base.snmp.rsc"), "w").close()
            self.assertEqual(rules('$cfmFeat "base.snmp"\n', os.path.join(d, "cfm/work/roles/base.rsc")), [])


class Framework(unittest.TestCase):
    def test_global_fehlt(self):
        fund = ':global cfmF do={\n  :global cfmMB\n  :local g do={ :put $cfmMB }\n  :return ([$cfmMB] . $cfmG)\n}\n'
        self.assertEqual(lines(fund, "x/lib/mgr-x.rsc"), [(3, "missing-global"), (4, "missing-global")])   # each body on its own
        self.assertEqual(lines(':global cfmF do={\n  :put "a $cfmX"\n}\n', "x/roles/a.rsc"), [(2, "missing-global")])
        self.assertEqual(lines(fund, "x/hosts/sw1.rsc"), [])                                    # only lib/ and roles/
        self.assertEqual(lines(':global cfmF do={\n  :global cfmG; :set cfmG 1; :put "\\$cfmX"\n}\n', "x/lib/a.rsc"), [])

    def test_funktion_fehlt(self):
        with tempfile.TemporaryDirectory() as d:
            os.makedirs(os.path.join(d, "cfm/work/lib"))
            with open(os.path.join(d, "cfm/work/lib/a.rsc"), "w") as fh:
                fh.write(":global cfmDa do={ :return 1 }\n")
            f = rc.check_calls([("work/lib/b.rsc", b":put [$cfmDa]\n:put [$cfmWeg 1]\n$cfmWeg\n:put $cfmWert\n")], d)
        self.assertEqual([(x.line, x.rule) for x in f], [(2, "missing-function"), (3, "missing-function")])


if __name__ == "__main__":
    unittest.main()
