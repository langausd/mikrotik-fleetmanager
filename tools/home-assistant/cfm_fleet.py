#!/usr/bin/env python3
"""Flottenzustand von cfm (TODO 99) für Home Assistant: Skript cfm-fleet des Primary-Managers per API lesen.

Der Primary-Manager schreibt den Zustand als JSON in den Quelltext des Skripts cfm-fleet (nie ausgeführt; eine Datei
liefert /file/print über die API nur bis 4 KB) im Manager-Tick, wenn sich etwas ändert: je Gerät erreichbar oder stumm,
Release (Ring, Soll, Ist), Ergebnis des letzten Apply, RouterOS-Version, neuere Version und Zustand eines Updates,
beim Manager als CHR die Lizenz; dazu die offenen Meldungen (dieselben Zustände wie die Benachrichtigungen, DU4.1).
Spricht die RouterOS-API (Port 8728, unverschlüsselt) mit demselben Lese-User wie cfm_ssid.py (capsmanApi, Gruppe
read,api,test; den legt cfm auch auf den Managern an). Nutzt dessen API-Client und Zugangsdatei; beide Dateien liegen
nebeneinander. Nur Python-Standardbibliothek. Anleitung: docs/de/home-assistant.md, Abschnitt 9.

  cfm_fleet.py 192.168.10.2,192.168.10.3    # Manager der Reihe nach (Primary zuerst, wie managers in global.rsc)
  cfm_fleet.py                              # Manager aus "managers" in cfm_ssid.json

Es gibt keine gemeinsame Adresse der Manager: Das Skript fragt alle genannten und nimmt den neuesten Stand (Feld t),
damit ein alter Stand (z.B. eines früheren Primary) nicht gewinnt. Nicht erreichbare Manager überspringt es; erst wenn
keiner antwortet, endet es mit Fehler.

Ausgabe (eine Zeile JSON, für einen command_line-Sensor mit json_attributes):
  {"count": <offene Meldungen>, "updated": "<ISO 8601>", "manager": "<Name>", "source": "<Adresse>",
   "devices": {"ap1": {"silent": false, "ring": 1, "intended": 42, "live": 42, "apply": "ok", "ros": "7.25.2", …}, …},
   "messages": [{"key": "apply:ap1", "text": "…", "since": "<ISO 8601>"}, …]}
Zeiten sind die Uhr des Managers (Unixzeit, wie $cfmStatus), hier als ISO 8601 in UTC. Die Schlüssel sind seit
cfm 0.9.0 englisch (DG1.7.2); Manager mit älterem Stand (geraete, stumm, soll, ist …) liest das Skript ebenso und
gibt auch dann die englischen Namen aus.

Exit-Code 0 bei Erfolg, sonst 1 mit Meldung auf stderr (Home Assistant protokolliert sie).
"""
import argparse
import datetime
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cfm_ssid import Api, ApiError  # noqa: E402

# --- cfm-i18n: erzeugt von tools/i18n.py embed aus cfm/i18n/*.tsv, nicht von Hand ändern ---
_I18N = {
    'de': {
        'THA003': 'Zugangsdaten {p} nicht lesbar: {e}',
        'THA004': '{p}: "{k}" fehlt',
        'THA008': 'Sekunden je Verbindung/Antwort',
        'THA018': 'Skript cfm-fleet ist kein JSON: {e}',
        'THA019': 'Flottenzustand von cfm (Skript cfm-fleet) per RouterOS-API',
        'THA020': 'MGMT-Adressen der Manager (Adresse[:Port]), durch Komma getrennt, Primary zuerst',
        'THA022': 'keine Manager: als Argument oder "managers" in {c}',
        'THA023': '{h}: kein Skript cfm-fleet',
    },
    'en': {
        'THA003': 'credentials {p} not readable: {e}',
        'THA004': '{p}: "{k}" missing',
        'THA008': 'seconds per connection/answer',
        'THA018': 'script cfm-fleet is not JSON: {e}',
        'THA019': 'fleet state of cfm (script cfm-fleet) via the RouterOS API',
        'THA020': 'MGMT addresses of the managers (address[:port]), comma-separated, primary first',
        'THA022': 'no managers: as argument or "managers" in {c}',
        'THA023': '{h}: no script cfm-fleet',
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


def iso(t):
    try:
        return datetime.datetime.fromtimestamp(int(t), datetime.timezone.utc).isoformat()
    except (TypeError, ValueError, OverflowError, OSError):
        return None


def load_config(path):
    """Wie cfm_ssid.load_config, aber ohne Pflichtfeld host (das ist der CAPsMAN)."""
    try:
        with open(path, encoding="utf-8") as f:
            cfg = json.load(f)
    except (OSError, ValueError) as e:
        raise ApiError(T("THA003", p=path, e=e))
    for k in ("user", "password"):
        if not cfg.get(k):
            raise ApiError(T("THA004", p=path, k=k))
    return cfg


def read_fleet(api):
    """Quelltext des Skripts cfm-fleet -> dict oder None, wenn es fehlt."""
    rows = api.cmd("/system/script/print", "?name=cfm-fleet", "=.proplist=source")
    if not rows:
        return None
    try:
        return json.loads(rows[0].get("source", ""))
    except ValueError as e:
        raise ApiError(T("THA018", e=e))


# Schlüssel der Manager vor cfm 0.9.0 -> englisch (DG1.7.2)
OLD_DEV = {"stumm": "silent", "seit": "since", "soll": "intended", "ist": "live", "rosNeu": "rosNew", "lizenz": "license"}
OLD_KEY = {"stumm": "silent", "lizenz": "license"}


def new_key(k):
    p, sep, rest = str(k).partition(":")
    return OLD_KEY.get(p, p) + sep + rest


def output(fleet, source):
    dev = {}
    for n, g in (fleet.get("devices") or fleet.get("geraete") or {}).items():
        g = {OLD_DEV.get(k, k): v for k, v in g.items()}
        if "since" in g:
            g["since"] = iso(g["since"])
        dev[n] = g
    msgs = []
    for m in fleet.get("messages") or fleet.get("meldungen") or []:
        m = dict(m)
        m["since"] = iso(m.pop("since", m.pop("seit", None)))
        m["key"] = new_key(m.get("key", ""))
        msgs.append(m)
    return {"count": len(msgs), "updated": iso(fleet.get("t")), "manager": fleet.get("manager"), "source": source,
            "devices": dev, "messages": msgs}


def main():
    ap = argparse.ArgumentParser(description=T("THA019"))
    ap.add_argument("hosts", nargs="?", help=T("THA020"))
    ap.add_argument("--config", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), "cfm_ssid.json"))
    ap.add_argument("--timeout", type=float, default=10, help=T("THA008"))
    a = ap.parse_args()
    try:
        cfg = load_config(a.config)
        hosts = [h.strip() for h in (a.hosts or ",".join(cfg.get("managers") or [])).split(",") if h.strip()]
        if not hosts:
            raise ApiError(T("THA022", c=a.config))
        best, quelle, fehler = None, None, []
        for h in hosts:
            addr, _, port = h.partition(":")
            try:
                f = read_fleet(Api(addr, int(port or cfg.get("port", 8728)), cfg["user"], cfg["password"], a.timeout))
            except (ApiError, OSError) as e:
                fehler.append("%s: %s" % (h, e))
                continue
            if f is None:
                fehler.append(T("THA023", h=h))
            elif best is None or int(f.get("t") or 0) > int(best.get("t") or 0):
                best, quelle = f, h
        if best is None:
            raise ApiError("; ".join(fehler))
        print(json.dumps(output(best, quelle), ensure_ascii=False))
    except (ApiError, OSError) as e:
        print("cfm_fleet: %s" % e, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
