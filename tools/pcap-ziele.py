#!/usr/bin/env python3
"""Alter Name von pcap-targets.py (bis cfm 0.9.1): leitet in 0.9.2 weiter, mit Warnung; entfällt mit cfm 1.0.0."""
import importlib.util
import os
import sys

_spec = importlib.util.spec_from_file_location("pcap_targets", os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                                                        "pcap-targets.py"))
_mod = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_mod)
globals().update({k: v for k, v in vars(_mod).items() if not k.startswith("__")})

if __name__ == "__main__":
    print(_mod.T("TPZ016", o="pcap-ziele.py", n="pcap-targets.py"), file=sys.stderr)
    sys.exit(_mod.main())
