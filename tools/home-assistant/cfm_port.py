#!/usr/bin/env python3
"""Umschaltbarer Port (DP1.4, DP1.4.1) aus Home Assistant: normal/alt schalten, Zustand abfragen.

Spricht die RouterOS-API des Geräts mit dem Port (Port 8728, unverschlüsselt) mit demselben Lese-User wie
cfm_ssid.py (capsmanApi, Gruppe read,api,test). Nutzt dessen API-Client und Zugangsdatei; beide Dateien liegen
nebeneinander. Nur Python-Standardbibliothek. Anleitung: docs/de/home-assistant.md, Abschnitt 8.

  cfm_port.py <host> <name> normal   # startet cfm-port-<name>-normal auf dem Gerät
  cfm_port.py <host> <name> alt      # startet cfm-port-<name>-alt
  cfm_port.py <host> <name> state    # gibt "normal" oder "alt" aus

<host> ist die MGMT-Adresse des Geräts (z.B. 192.168.10.30), <name> der Name aus portSwitch im Hostfile (z.B.
dock). Zugangsdaten aus cfm_ssid.json neben diesem Skript (sonst --config); dessen "host" gilt hier nicht.

Die Skripte setzen den Zustand fest (kein Umschalten wie -toggle am Taster): Ein wiederholter Aufruf ändert nichts
am Ergebnis, trennt aber den Link erneut für 3 s. Der Zustand kommt aus <cfm>/port-<name>.txt, die die Skripte
nach jedem Wechsel schreiben (fehlt sie, ist der Port nie umgeschaltet worden: normal).

Exit-Code 0 bei Erfolg, sonst 1 mit Meldung auf stderr (Home Assistant protokolliert sie).
"""
import argparse
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cfm_ssid import Api, ApiError, load_config  # noqa: E402

# --- cfm-i18n: erzeugt von tools/i18n.py embed aus cfm/i18n/*.tsv, nicht von Hand ändern ---
_I18N = {
    'de': {
        'THA008': 'Sekunden je Verbindung/Antwort',
        'THA010': 'Skript cfm-port-{n}-{a} fehlt – das Gerät hat keinen umschaltbaren Port "{n}" (portSwitch im Hostfile)',
        'THA011': 'Umschaltbarer Port (DP1.4) per RouterOS-API',
        'THA012': 'MGMT-Adresse des Geräts',
        'THA013': 'Name des Ports aus portSwitch (z.B. dock)',
        'THA015': 'Name nur aus Kleinbuchstaben und Ziffern',
    },
    'en': {
        'THA008': 'seconds per connection/answer',
        'THA010': 'script cfm-port-{n}-{a} missing – the device has no switchable port "{n}" (portSwitch in the hostfile)',
        'THA011': 'switchable port (DP1.4) via the RouterOS API',
        'THA012': 'MGMT address of the device',
        'THA013': 'name of the port from portSwitch (e.g. dock)',
        'THA015': 'name only of lowercase letters and digits',
    },
}
import os as _i18n_os  # noqa: E402

def _i18n_lang(cli=None):
    """--lang, CFM_LANG, release-lang neben tools/, Locale (de_* -> de, sonst en)"""
    loc = _i18n_os.environ.get("LC_ALL") or _i18n_os.environ.get("LC_MESSAGES") or _i18n_os.environ.get("LANG") or ""
    cands = [cli, _i18n_os.environ.get("CFM_LANG")]
    try:
        with open(_i18n_os.path.join(_i18n_os.path.dirname(_i18n_os.path.dirname(_i18n_os.path.abspath(__file__))), "release-lang"),
                  encoding="utf-8") as fh:
            cands.append(fh.read().strip())
    except OSError:
        pass
    cands.append("de" if loc.startswith("de") else "en")
    return next((c for c in cands if c in _I18N), "en")


LANG = _i18n_lang()


def set_lang(lang):
    """Sprache umstellen (z.B. --lang oder Einstellung des Aufrufers); unbekannte bleiben ohne Wirkung."""
    global LANG
    LANG = _i18n_lang(lang)


def T(mid, **kw):
    return _I18N[LANG][mid].format(**kw)
# --- cfm-i18n Ende ---


def require_scripts(api, name):
    names = {r.get("name") for r in api.cmd("/system/script/print", "=.proplist=name")}
    for act in ("normal", "alt"):
        if "cfm-port-%s-%s" % (name, act) not in names:
            raise ApiError(T("THA010", n=name, a=act))


def state(api, name):
    require_scripts(api, name)
    # <cfm> ist cfm oder flash/cfm
    for d in ("cfm", "flash/cfm"):
        rows = api.cmd("/file/print", "?name=%s/port-%s.txt" % (d, name), "=.proplist=contents")
        if rows:
            return "alt" if rows[0].get("contents", "").strip() == "alt" else "normal"
    return "normal"


def main():
    ap = argparse.ArgumentParser(description=T("THA011"))
    ap.add_argument("host", help=T("THA012"))
    ap.add_argument("name", help=T("THA013"))
    ap.add_argument("action", choices=("normal", "alt", "state"))
    ap.add_argument("--config", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), "cfm_ssid.json"))
    ap.add_argument("--timeout", type=float, default=20, help=T("THA008"))
    a = ap.parse_args()
    if not re.match(r"^[a-z0-9]+$", a.name):
        ap.error(T("THA015"))
    try:
        cfg = load_config(a.config)
        api = Api(a.host, int(cfg.get("port", 8728)), cfg["user"], cfg["password"], a.timeout)
        if a.action == "state":
            print(state(api, a.name))
        else:
            require_scripts(api, a.name)
            # .run kehrt erst zurück, wenn das Skript durch ist (Port umgestellt, Link 3 s getrennt, Meldung)
            api.cmd("/system/script/run", number="cfm-port-%s-%s" % (a.name, a.action))
    except (ApiError, OSError) as e:
        print("cfm_port: %s" % e, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
