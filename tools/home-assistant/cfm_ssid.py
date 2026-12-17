#!/usr/bin/env python3
"""Schaltbare SSID (DW4.1) aus Home Assistant: ein- und ausschalten, Zustand und Clients abfragen.

Spricht die RouterOS-API des CAPsMAN (api-ssl 8729 mit "ssl", sonst 8728 unverschlüsselt; DU2.1, DU2.1.1) mit dem Lese-User aus
capsmanApi (Gruppe read,api,test) und braucht nur die Python-Standardbibliothek; es läuft also im
Container von Home Assistant ohne Zusatzpakete. Anleitung: docs/de/home-assistant.md.

  cfm_ssid.py guest on       # startet cfm-ssid-guest-on auf dem CAPsMAN (schaltet die Gast-Interfaces)
  cfm_ssid.py guest off      # startet cfm-ssid-guest-off
  cfm_ssid.py guest state    # gibt "on" oder "off" aus
  cfm_ssid.py guest until    # Zeitpunkt des Auto-Aus (ISO 8601), leer ohne Auto-Aus
  cfm_ssid.py guest clients  # eingebuchte Clients der SSID als JSON: {"clients": [...]}

Zugangsdaten in einer JSON-Datei (Standard: cfm_ssid.json neben diesem Skript, sonst --config):
  {"host": "<MGMT-IP des CAPsMAN>", "user": "homeassistant", "password": "…"}   (optional "port")
Verschlüsselt über api-ssl (capsmanApi "ssl"="yes", DU2.1.1): "ssl": true, Port dann 8729. Geprüft wird das
Zertifikat gegen die System-CAs und den Namen in "host" (bzw. "ca": eigene CA-Datei); ohne passenden Namen
"fingerprint": SHA-256 des Zertifikats (Text oder {"<host>": "<sha256>"} je Gerät), oder "verify": false (nur
verschlüsselt, ohne Schutz gegen einen Mittelsmann).

Der Zustand kommt aus den WLAN-Interfaces des CAPsMAN: "on", solange ein Interface mit der
Konfiguration cfm-<key> bzw. cfm-<key>-<Band>g eingeschaltet ist (DW4.2: feste Interfaces je SSID, die
die Skripte an- und abschalten; vor DW4.2 gab es dynamische Interfaces nur, solange die SSID an war - die
Regel gilt für beide Stände). Der Ablauf kommt aus <cfm>/ssid-<key>.txt. Die globale Variable
cfmSsid<key> taugt dafür nicht: Die API zeigt /system/script/environment nur Usern mit write und
policy, und ein über die API gestartetes Skript ändert sie nicht (Labor 7.24.5).

Exit-Code 0 bei Erfolg, sonst 1 mit Meldung auf stderr (Home Assistant protokolliert sie).
"""
import argparse
import datetime
import json
import os
import re
import hashlib
import socket
import ssl
import sys

# --- cfm-i18n: erzeugt von tools/i18n.py embed aus cfm/i18n/*.tsv, nicht von Hand ändern ---
_I18N = {
    'de': {
        'THA001': 'Verbindung vom Router geschlossen',
        'THA002': 'unbekannter Fehler',
        'THA003': 'Zugangsdaten {p} nicht lesbar: {e}',
        'THA004': '{p}: "{k}" fehlt',
        'THA005': 'Skript cfm-ssid-{k}-{a} fehlt – Gerät ist nicht der CAPsMAN oder die SSID hat kein "switch" in wifi.rsc',
        'THA006': 'Schaltbare SSID (DW4.1) per RouterOS-API',
        'THA007': 'Schlüssel der SSID in wifi.rsc (z.B. guest)',
        'THA008': 'Sekunden je Verbindung/Antwort',
        'THA009': 'Schlüssel nur aus Kleinbuchstaben und Ziffern',
        'THA024': '{h}: TLS-Verbindung gescheitert ({e}) – Zertifikat, "ca", "fingerprint" oder "verify" in der Zugangsdatei prüfen',
        'THA025': '{h}: Fingerprint des Zertifikats passt nicht (ist {got})',
    },
    'en': {
        'THA001': 'connection closed by the router',
        'THA002': 'unknown error',
        'THA003': 'credentials {p} not readable: {e}',
        'THA004': '{p}: "{k}" missing',
        'THA005': 'script cfm-ssid-{k}-{a} missing – the device is not the CAPsMAN or the SSID has no "switch" in wifi.rsc',
        'THA006': 'switchable SSID (DW4.1) via the RouterOS API',
        'THA007': 'key of the SSID in wifi.rsc (e.g. guest)',
        'THA008': 'seconds per connection/answer',
        'THA009': 'key only of lowercase letters and digits',
        'THA024': '{h}: TLS connection failed ({e}) – check the certificate, "ca", "fingerprint" or "verify" in the credentials file',
        'THA025': '{h}: certificate fingerprint does not match (is {got})',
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


class ApiError(Exception):
    pass


def _norm_fp(fp):
    return re.sub(r"[^0-9a-f]", "", str(fp).lower())


def tls_options(cfg, host):
    """TLS-Einstellungen aus der Konfiguration: None ohne "ssl", sonst (Kontext, erwarteter SHA-256 oder None)."""
    if not cfg.get("ssl"):
        return None
    fp = cfg.get("fingerprint")
    if isinstance(fp, dict):
        fp = fp.get(host)
    if fp or cfg.get("verify") is False:
        ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
        ctx.check_hostname = False
        ctx.verify_mode = ssl.CERT_NONE
        return ctx, (_norm_fp(fp) if fp else None)
    return ssl.create_default_context(cafile=cfg.get("ca") or None), None


def default_port(cfg):
    return int(cfg.get("port") or (8729 if cfg.get("ssl") else 8728))


def connect(cfg, host, timeout, port=None):
    """Api zu host mit Zugang, Port und TLS aus der Konfiguration (cfm_ssid.json)."""
    return Api(host, int(port or default_port(cfg)), cfg["user"], cfg["password"], timeout, tls=tls_options(cfg, host))


class Api:
    """Minimaler Client für die RouterOS-API (Login ab RouterOS 6.43), optional über TLS (api-ssl)."""

    def __init__(self, host, port, user, password, timeout, tls=None):
        sock = socket.create_connection((host, port), timeout=timeout)
        if tls:
            ctx, fp = tls
            try:
                sock = ctx.wrap_socket(sock, server_hostname=host)
            except (ssl.SSLError, ssl.CertificateError) as e:
                sock.close()
                raise ApiError(T("THA024", h=host, e=e))
            if fp:
                got = hashlib.sha256(sock.getpeercert(binary_form=True)).hexdigest()
                if got != fp:
                    sock.close()
                    raise ApiError(T("THA025", h=host, got=got))
        self.sock = sock
        self.cmd("/login", name=user, password=password)

    @staticmethod
    def _enc_len(n):
        if n < 0x80:
            return bytes([n])
        if n < 0x4000:
            return (n | 0x8000).to_bytes(2, "big")
        if n < 0x200000:
            return (n | 0xC00000).to_bytes(3, "big")
        if n < 0x10000000:
            return (n | 0xE0000000).to_bytes(4, "big")
        return b"\xf0" + n.to_bytes(4, "big")

    def _read(self, n):
        buf = b""
        while len(buf) < n:
            chunk = self.sock.recv(n - len(buf))
            if not chunk:
                raise ApiError(T("THA001"))
            buf += chunk
        return buf

    def _read_word(self):
        c = self._read(1)[0]
        if c < 0x80:
            n = c
        elif c < 0xC0:
            n = ((c & 0x3F) << 8) | self._read(1)[0]
        elif c < 0xE0:
            n = ((c & 0x1F) << 16) | int.from_bytes(self._read(2), "big")
        elif c < 0xF0:
            n = ((c & 0x0F) << 24) | int.from_bytes(self._read(3), "big")
        else:
            n = int.from_bytes(self._read(4), "big")
        return self._read(n).decode("utf-8", "replace")

    def cmd(self, path, *queries, **attrs):
        """Befehl senden; liefert die !re-Zeilen als Dicts, wirft ApiError bei !trap/!fatal."""
        words = [path] + ["=%s=%s" % (k.replace("_", "-"), v) for k, v in attrs.items()]
        words += list(queries)
        for w in words:
            b = w.encode("utf-8")
            self.sock.sendall(self._enc_len(len(b)) + b)
        self.sock.sendall(b"\x00")
        rows, err = [], None
        while True:
            sentence = []
            while True:
                w = self._read_word()
                if w == "":
                    break
                sentence.append(w)
            if not sentence:
                continue
            kind = sentence[0]
            fields = dict(w[1:].split("=", 1) for w in sentence[1:] if w.startswith("=") and "=" in w[1:])
            if kind == "!re":
                rows.append(fields)
            elif kind == "!trap":
                err = fields.get("message", T("THA002"))
            elif kind == "!fatal":
                raise ApiError(" ".join(sentence[1:]) or "fatal")
            elif kind == "!done":
                if err:
                    raise ApiError(err)
                return rows


def load_config(path):
    try:
        with open(path, encoding="utf-8") as f:
            cfg = json.load(f)
    except (OSError, ValueError) as e:
        raise ApiError(T("THA003", p=path, e=e))
    for k in ("host", "user", "password"):
        if not cfg.get(k):
            raise ApiError(T("THA004", p=path, k=k))
    return cfg


def require_scripts(api, key):
    # Fehlen die Skripte, ist das Gerät nicht (mehr) der CAPsMAN oder die SSID nicht schaltbar
    names = {r.get("name") for r in api.cmd("/system/script/print", "=.proplist=name")}
    for act in ("on", "off"):
        if "cfm-ssid-%s-%s" % (key, act) not in names:
            raise ApiError(T("THA005", k=key, a=act))


def state(api, key):
    require_scripts(api, key)
    pat = re.compile(r"^cfm-%s(-[0-9]+g)?$" % re.escape(key))
    for r in api.cmd("/interface/wifi/print", "=.proplist=configuration,disabled"):
        if pat.match(r.get("configuration", "")) and r.get("disabled", "false") != "true":
            return "on"
    return "off"


def until(api, key):
    # Ablauf aus <cfm>/ssid-<key>.txt ("on <Unix-Zeit>"); <cfm> ist cfm oder flash/cfm
    if state(api, key) != "on":
        return ""
    for d in ("cfm", "flash/cfm"):
        rows = api.cmd("/file/print", "?name=%s/ssid-%s.txt" % (d, key), "=.proplist=contents")
        if rows:
            m = re.match(r"^on ([0-9]+)", rows[0].get("contents", ""))
            if m:
                return datetime.datetime.fromtimestamp(int(m.group(1)), datetime.timezone.utc).astimezone().isoformat()
    return ""


def clients(api, key):
    # Clients aus der Registrierungstabelle, beschränkt auf die Interfaces der SSID (wie state());
    # Hostname und IP aus den DHCP-Leases (nur wenn der CAPsMAN auch DHCP-Server ist; bei mehreren
    # Leases einer MAC, z.B. einer festen in einem anderen VLAN, zählt die gebundene). Ist die SSID aus,
    # ist die Liste leer.
    pat = re.compile(r"^cfm-%s(-[0-9]+g)?$" % re.escape(key))
    ifaces = {r.get("name") for r in api.cmd("/interface/wifi/print", "=.proplist=name,configuration")
              if pat.match(r.get("configuration", ""))}
    regs = [r for r in api.cmd("/interface/wifi/registration-table/print",
                               "=.proplist=interface,mac-address,ssid,band,signal,uptime")
            if r.get("interface") in ifaces]
    leases = {}
    if regs:
        for r in api.cmd("/ip/dhcp-server/lease/print",
                         "=.proplist=mac-address,host-name,address,active-address,status"):
            mac = r.get("mac-address", "").upper()
            if mac not in leases or r.get("status") == "bound":
                leases[mac] = r
    out = []
    for r in regs:
        mac = r.get("mac-address", "").upper()
        lease = leases.get(mac, {})
        sig = r.get("signal", "")
        out.append({
            "mac": mac,
            "host": lease.get("host-name", ""),
            "ip": lease.get("active-address") or lease.get("address", ""),
            "interface": r.get("interface", ""),
            "ssid": r.get("ssid", ""),
            "band": r.get("band", ""),
            "signal": int(sig) if re.match(r"^-?[0-9]+$", sig) else None,
            "uptime": r.get("uptime", ""),
        })
    return {"clients": sorted(out, key=lambda c: (c["interface"], c["mac"]))}


def main():
    ap = argparse.ArgumentParser(description=T("THA006"))
    ap.add_argument("key", help=T("THA007"))
    ap.add_argument("action", choices=("on", "off", "state", "until", "clients"))
    ap.add_argument("--config", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), "cfm_ssid.json"))
    ap.add_argument("--timeout", type=float, default=20, help=T("THA008"))
    a = ap.parse_args()
    if not re.match(r"^[a-z0-9]+$", a.key):
        ap.error(T("THA009"))
    try:
        cfg = load_config(a.config)
        api = connect(cfg, cfg["host"], a.timeout)
        if a.action in ("on", "off"):
            require_scripts(api, a.key)
            # .run kehrt erst zurück, wenn das Skript durch ist (Regeln, Zustand, Neuprovisionieren)
            api.cmd("/system/script/run", number="cfm-ssid-%s-%s" % (a.key, a.action))
        elif a.action == "state":
            print(state(api, a.key))
        elif a.action == "clients":
            require_scripts(api, a.key)
            print(json.dumps(clients(api, a.key), ensure_ascii=False))
        else:
            print(until(api, a.key))
    except (ApiError, OSError) as e:
        print("cfm_ssid: %s" % e, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
