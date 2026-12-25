#!/usr/bin/env python3
"""Tests for tools/rf-others.py (TODO 51): sources Zigbee2MQTT, ZHA, OpenThread, check, output, interactive."""
import importlib.util
import io
import json
import os
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout

HERE = os.path.dirname(os.path.abspath(__file__))
os.environ["CFM_LANG"] = "de"  # messages of the tests in German (DG1.7.2)
spec = importlib.util.spec_from_file_location("rfothers", os.path.join(HERE, "rf-others.py"))
rf = importlib.util.module_from_spec(spec)
spec.loader.exec_module(rf)

Z2M_YAML = "homeassistant: true\nadvanced:\n  pan_id: 6754\n  channel: 20\nserial:\n  channel: 99\n"
Z2M_INFO = json.dumps({"version": "2.1", "network": {"channel": 25, "pan_id": 1}, "coordinator": {"type": "EmberZNet"}})
ZHA_DIAG = json.dumps({"data": {"application_state": {"network_info": {"channel": 15, "pan_id": 7}},
                                "energy_scan": {"11": 4.69, "12": 75.5, "15": 2.0, "26": 0}}})
OT = """> channel
25
Done
> scan energy 300
| Ch | RSSI |
+----+------+
| 11 |  -82 |
| 12 |  -61 |
| 25 |  -95 |
Done
"""


class Sources(unittest.TestCase):
    def test_z2m(self):
        self.assertEqual(rf.from_z2m(Z2M_YAML), {"ch": 20})          # only channel below advanced
        self.assertEqual(rf.from_z2m(Z2M_INFO), {"ch": 25})
        self.assertEqual(rf.from_z2m("advanced:\n  pan_id: 1\n"), {})

    def test_zha(self):
        d = rf.from_zha(ZHA_DIAG)
        self.assertEqual(d["ch"], 15)
        self.assertEqual(d["energy"], {11: 5, 12: 76, 15: 2, 26: 0})

    def test_ot(self):
        self.assertEqual(rf.from_ot(OT), {"ch": 25, "energy": {11: -82, 12: -61, 25: -95}})


class Output(unittest.TestCase):
    def test_literal_like_wizard(self):
        e = {"key": "z2m", "type": "zigbee", "ch": 15, "near": "ap1 , cm1", "energy": {26: -90, 11: -82}}
        self.assertEqual(rf.literal(e), '"z2m"={"type"="zigbee";"ch"=15;"near"="ap1,cm1";"energy"={"11"=-82;"26"=-90}}')
        self.assertEqual(rf.literal({"key": "ot", "type": "thread", "ch": "auto"}), '"ot"={"type"="thread";"ch"="auto"}')
        self.assertEqual(rf.literal({"key": "bt", "type": "bt", "ch": ""}), '"bt"={"type"="bt"}')
        self.assertEqual(rf.wizard_field(e), "11=-82 26=-90")

    def test_check(self):
        self.assertEqual(rf.check({"key": "z", "type": "zigbee", "ch": 15, "energy": {11: -82}}), [])
        self.assertEqual(len(rf.check({"key": "Z", "type": "funk", "ch": 5})), 2)
        self.assertEqual(len(rf.check({"key": "z", "type": "zigbee", "ch": 27})), 1)
        self.assertEqual(len(rf.check({"key": "b", "type": "ble", "ch": "", "energy": {11: 1}})), 1)

    def test_overlay_aps(self):
        d = tempfile.mkdtemp()
        os.makedirs(os.path.join(d, "meta"))
        with open(os.path.join(d, "meta", "inventory.rsc"), "w") as f:
            f.write(':global cfmInv {\n  "cm1"={"serial"="";"role"="manager";"ip"="x"};\n'
                    '  "ap1"={"serial"="";"role"="ap";"ip"="y"};\n  "cm2"={"role"="manager-backup,ap"}\n}\n')
        self.assertEqual(rf.overlay_aps(d), ["ap1", "cm2"])


class Cli(unittest.TestCase):
    def run_main(self, argv, answers=()):
        it = iter(answers)
        out, err = io.StringIO(), io.StringIO()
        with redirect_stdout(out), redirect_stderr(err):
            rc = rf.main(argv, inp=lambda p: next(it))
        return rc, out.getvalue(), err.getvalue()

    def test_files(self):
        d = tempfile.mkdtemp()
        zp, op = os.path.join(d, "zha.json"), os.path.join(d, "ot.txt")
        for p, t in ((zp, ZHA_DIAG), (op, OT)):
            with open(p, "w") as f:
                f.write(t)
        rc, out, _ = self.run_main(["--zha", zp, "--near", "ap2", "--ot", op])
        self.assertEqual(rc, 0)
        self.assertIn('"others"={"zha"={"type"="zigbee";"ch"=15;"near"="ap2";"energy"={"11"=5;"12"=76;"15"=2;"26"=0}};'
                      '"otbr"={"type"="thread";"ch"=25;"near"="ap2";"energy"={"11"=-82;"12"=-61;"25"=-95}}}', out)
        self.assertIn("11=-82 12=-61 25=-95", out)

    def test_interactive(self):
        d = tempfile.mkdtemp()
        zp = os.path.join(d, "configuration.yaml")
        with open(zp, "w") as f:
            f.write(Z2M_YAML)
        # Zigbee from the Z2M file (take over the channel), energy by hand; then a Milight network without a channel
        ans = ["zigbee", "z2m", "1", zp, "", "11=-80 15:-70.4", "ap1", "j",
               "milight-cct", "", "ap2", "n"]
        rc, out, _ = self.run_main([], ans)
        self.assertEqual(rc, 0)
        self.assertIn('"others"={"z2m"={"type"="zigbee";"ch"=20;"near"="ap1";"energy"={"11"=-80;"15"=-70}};'
                      '"milightcct"={"type"="milight-cct";"near"="ap2"}}', out)


if __name__ == "__main__":
    unittest.main()
