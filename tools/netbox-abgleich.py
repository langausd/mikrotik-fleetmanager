#!/usr/bin/env python3
"""Alter Name von netbox-compare.py (bis cfm 0.9.0, DG1.7.2): leitet bis 1.0.0 weiter, mit Warnung beim Aufruf.

Lädt ein anderes Skript diese Datei (z.B. das NetBox-Custom-Script über /etc/cfm-netbox.json), bekommt es dieselben
Funktionen wie aus netbox-compare.py.
"""
import importlib.util
import os
import sys

_spec = importlib.util.spec_from_file_location("netbox_compare", os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                                                          "netbox-compare.py"))
_mod = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_mod)
globals().update({k: v for k, v in vars(_mod).items() if not k.startswith("__")})

if __name__ == "__main__":
    print("Warnung: netbox-abgleich.py heißt jetzt netbox-compare.py (der alte Name geht bis cfm 1.0.0)", file=sys.stderr)
    sys.exit(_mod.main())
