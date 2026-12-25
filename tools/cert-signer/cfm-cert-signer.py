#!/usr/bin/env python3
"""cfm-cert-signer – signiert die CSRs der cfm-Geräte (DS3.6) und stößt die Manager an.

Läuft auf einem Linux-Host (z.B. dem acme-dns-Server), per systemd-Timer alle paar Minuten:

  1. Je Manager per SSH als User cfm-cert (nur ssh,read) alle state/<gerät>/tls.csr lesen.
  2. Jeden neuen CSR prüfen (Signatur, CN unter einer erlaubten Domain, SAN nur DNS:<CN> und Namen aus
     extra_names, z.B. der Name der DNS-Selbstbedienung auf den Routern, TODO 69) und signieren:
     mode "certbot" = Let's Encrypt per DNS-01 (certbot --csr mit acme-dns-Hook), mode "testca" = eigene
     Test-CA mit openssl (Labor). Das Ergebnis (Zertifikat + Kette) liegt in <outdir>/<CN>.pem; ein
     HTTP-Dienst liefert outdir aus (nur für die Manager freigeben).
  3. Gab es neue Zertifikate, auf dem Manager /system script run cfm-cert-pull starten.

Schlüssel sieht der Signer nie: Die Geräte erzeugen sie selbst. Ein CSR, der schon signiert wurde (gleicher
öffentlicher Schlüssel), wird nicht noch einmal signiert; die Geräte erneuern selbst rechtzeitig (tls.renew).

  cfm-cert-signer.py -c /etc/cfm-cert-signer.json [--dry-run] [--force <CN>]
  cfm-cert-signer.py -c … --cnames     # CNAME-Zeilen für alle bekannten CNs (für die DNS-Zone)

Konfiguration (JSON):
  {"managers": [{"host": "192.0.2.1", "user": "cfm-cert", "key": "/root/.ssh/cfm-cert", "path": "cfm"}],
   "domains": ["site.example"],            # erlaubte Suffixe (CN = <name>.<domain>)
   "extra_names": {"dns.site.example": ["rtr1", "rtr2"]},    # weitere Namen und welche Geräte sie anfordern dürfen
                                           # (dns.rsc self.name, DN3.2.1); als Liste ["dns.site.example"]: jedes Gerät
   "outdir": "/srv/cfm-certs", "state": "/var/lib/cfm-cert-signer/state.json",
   "mode": "certbot",
   "certbot": {"hook": "/etc/letsencrypt/acme-dns/acme-dns-auth.py", "account": "cfm-mikrotik",
               "staging": false, "cname_target": "<uuid>.acme-dns.example"},
   "testca": {"cert": "ca/int.pem", "key": "ca/int.key", "chain": "ca/int.pem", "days": 20}}
"""
import argparse
import base64
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
import time

# --- cfm-i18n: erzeugt von tools/i18n.py embed aus cfm/i18n/*.tsv, nicht von Hand ändern ---
_I18N = {
    'de': {
        'TCS001': 'SSH zu {h}: {e}',
        'TCS002': 'CSR-Signatur ungültig',
        'TCS003': 'CSR ohne CN oder mit weiteren Angaben im Subject',
        'TCS004': 'cfm-cert-signer – signiert die CSRs der cfm-Geräte (DS3.6) und stößt die Manager an.',
        'TCS005': 'nur lesen und prüfen, nichts signieren',
        'TCS006': 'CNAME-Zeilen für alle bekannten CNs ausgeben',
        'TCS007': 'Ausgabesprache (de, en; sonst CFM_LANG bzw. Locale)',
        'TCS008': 'diesen CN neu signieren, auch wenn der CSR bekannt ist',
        'TCS009': 'FEHLER {e}',
        'TCS010': 'CN {c} liegt unter keiner erlaubten Domain {d}',
        'TCS011': 'CSR {c} nennt Namen, die das Gerät laut extra_names nicht anfordern darf: {s}',
        'TCS012': '{d} ({c}): neuer CSR - würde signieren',
        'TCS013': '{d} ({c}): signiere ({m})',
        'TCS014': 'Zertifikat passt nicht zum CSR',
        'TCS015': '{d} ({c}): Zertifikat bereit',
        'TCS016': 'FEHLER {d}: {e}',
        'TCS017': '{c}: Gerät {d} fordert einen fremden Namen an',
    },
    'en': {
        'TCS001': 'SSH to {h}: {e}',
        'TCS002': 'CSR signature invalid',
        'TCS003': 'CSR without CN or with other fields in the subject',
        'TCS004': 'cfm-cert-signer – signs the CSRs of the cfm devices (DS3.6) and triggers the managers.',
        'TCS005': 'only read and check, sign nothing',
        'TCS006': 'print CNAME lines for all known CNs',
        'TCS007': 'output language (de, en; otherwise CFM_LANG or locale)',
        'TCS008': 'sign this CN again, even if the CSR is known',
        'TCS009': 'ERROR {e}',
        'TCS010': 'CN {c} is not below any allowed domain {d}',
        'TCS011': 'CSR {c} contains names that the device may not request according to extra_names: {s}',
        'TCS012': '{d} ({c}): new CSR - would sign',
        'TCS013': '{d} ({c}): signing ({m})',
        'TCS014': 'certificate does not match the CSR',
        'TCS015': '{d} ({c}): certificate ready',
        'TCS016': 'ERROR {d}: {e}',
        'TCS017': '{c}: device {d} requests a name that is not its own',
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

CSR_RE = re.compile(r"-----BEGIN CERTIFICATE REQUEST-----.*?-----END CERTIFICATE REQUEST-----", re.S)


def log(msg):
    print(time.strftime("%Y-%m-%d %H:%M:%S"), msg, flush=True)


def run(cmd, inp=None, env=None, timeout=300):
    return subprocess.run(cmd, input=inp, capture_output=True, text=True, env=env, timeout=timeout)


def ssh(m, command, timeout=120):
    cmd = ["ssh", "-o", "BatchMode=yes", "-o", "ConnectTimeout=10", "-o", "StrictHostKeyChecking=accept-new",
           "-o", "LogLevel=ERROR",
           "-p", str(m.get("port", 22))]
    if m.get("key"):
        cmd += ["-i", m["key"]]
    if m.get("known_hosts"):
        cmd += ["-o", "UserKnownHostsFile=" + m["known_hosts"]]
    cmd += ["%s@%s" % (m.get("user", "cfm-cert"), m["host"]), command]
    return run(cmd, timeout=timeout)


def read_csrs(m):
    """-> {gerät: csr_pem} vom Manager (state/<gerät>/tls.csr). Der Inhalt stammt vom Gerät: base64 in einer Zeile, damit
    er keine eigene Kopfzeile (und so einen anderen Gerätenamen) vortäuschen kann."""
    base = m.get("path", "cfm")
    rx = "^" + base + "/state/[^/]+/tls.csr\\$"
    cmd = (':foreach f in=[/file/find where name~"%s"] do={ :put ("##CFM " . [/file/get $f name] . " " . '
           '[:convert [/file/get $f contents] to=base64]) }' % rx)
    r = ssh(m, cmd)
    if r.returncode != 0:
        raise RuntimeError(T("TCS001", h=m["host"], e=(r.stderr or r.stdout).strip()[:300]))
    return parse_csrs(r.stdout)


def parse_csrs(text):
    out = {}
    for line in text.replace("\r", "").split("\n"):
        mm = re.match(r"^##CFM (?:\S+/)?state/([^/\s]+)/tls\.csr ([A-Za-z0-9+/=]+)$", line)
        if not mm:
            continue
        try:
            pem = CSR_RE.search(base64.b64decode(mm.group(2), validate=True).decode("ascii"))
        except ValueError:
            continue
        if pem:
            out[mm.group(1)] = pem.group(0) + "\n"
    return out


def csr_info(pem):
    """-> (cn, [dns-sans], pubkey_sha256) oder Fehler."""
    with tempfile.NamedTemporaryFile("w", suffix=".csr", delete=False) as f:
        f.write(pem)
        fn = f.name
    try:
        r = run(["openssl", "req", "-in", fn, "-noout", "-verify", "-subject", "-text"])
        if r.returncode != 0 or "verify OK" not in (r.stdout + r.stderr):
            raise ValueError(T("TCS002"))
        # genau ein CN und sonst nichts: Mit einem zweiten CN bekäme das Gerät ein Zertifikat für einen fremden Namen
        m = re.search(r"^subject=\s*/?CN\s*=\s*([A-Za-z0-9.-]+)\s*$", r.stdout, re.M)
        if not m:
            raise ValueError(T("TCS003"))
        cn = m.group(1).strip().lower()
        sans = [s.lower() for s in re.findall(r"DNS:([^,\s]+)", r.stdout)]
        pk = run(["openssl", "req", "-in", fn, "-noout", "-pubkey"]).stdout
        return cn, sans, hashlib.sha256(pk.encode()).hexdigest()
    finally:
        os.unlink(fn)


def cert_pubkey(pem_file):
    r = run(["openssl", "x509", "-in", pem_file, "-noout", "-pubkey"])
    return hashlib.sha256(r.stdout.encode()).hexdigest() if r.returncode == 0 else ""


def sign_testca(cfg, cn, csr_file, out_full, sans=()):
    t = cfg["testca"]
    names = [cn] + [s for s in sans if s != cn]
    with tempfile.TemporaryDirectory() as td:
        ext = os.path.join(td, "ext")
        with open(ext, "w") as f:
            f.write("basicConstraints=CA:FALSE\nkeyUsage=digitalSignature,keyEncipherment\n"
                    "extendedKeyUsage=serverAuth\nsubjectAltName=%s\n" % ",".join("DNS:" + n for n in names))
        crt = os.path.join(td, "crt")
        r = run(["openssl", "x509", "-req", "-in", csr_file, "-CA", t["cert"], "-CAkey", t["key"],
                 "-CAcreateserial", "-CAserial", os.path.join(td, "srl"), "-days", str(t.get("days", 20)),
                 "-out", crt, "-extfile", ext])
        if r.returncode != 0:
            raise RuntimeError("openssl: " + r.stderr.strip()[:300])
        with open(out_full, "w") as o:
            o.write(open(crt).read())
            o.write(open(t.get("chain", t["cert"])).read())


def sign_certbot(cfg, cn, csr_file, out_full, sans=()):
    # certbot --csr nimmt die Namen aus dem CSR; je Name ein _acme-challenge-CNAME auf dasselbe Ziel (--cnames)
    c = cfg["certbot"]
    with tempfile.TemporaryDirectory() as td:
        cmd = ["certbot", "certonly", "--non-interactive", "--agree-tos", "--csr", csr_file,
               "--manual", "--preferred-challenges", "dns", "--manual-auth-hook", c["hook"],
               "--cert-path", os.path.join(td, "cert.pem"), "--chain-path", os.path.join(td, "chain.pem"),
               "--fullchain-path", os.path.join(td, "full.pem")]
        if c.get("staging"):
            cmd.append("--staging")
        if c.get("email"):
            cmd += ["-m", c["email"]]
        env = dict(os.environ)
        if c.get("account"):
            env["ACMEDNS_ACCOUNT"] = c["account"]
        r = run(cmd, env=env, timeout=600)
        full = os.path.join(td, "full.pem")
        if r.returncode != 0 or not os.path.exists(full):
            raise RuntimeError("certbot: " + (r.stderr or r.stdout).strip()[-500:])
        with open(out_full, "w") as o:
            o.write(open(full).read())


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0] if LANG == "de" else T("TCS004"))
    ap.add_argument("-c", "--config", required=True)
    ap.add_argument("--dry-run", action="store_true", help=T("TCS005"))
    ap.add_argument("--cnames", action="store_true", help=T("TCS006"))
    ap.add_argument("--force", metavar="CN", help=T("TCS008"))
    ap.add_argument("--lang", help=T("TCS007"))
    a = ap.parse_args()
    set_lang(a.lang)
    cfg = json.load(open(a.config))
    outdir = cfg.get("outdir", "/srv/cfm-certs")
    stf = cfg.get("state", os.path.join(outdir, ".state.json"))
    try:
        state = json.load(open(stf))
    except (OSError, ValueError):
        state = {}
    domains = [d.lower().strip(".") for d in cfg.get("domains", [])]
    # Liste = jedes Gerät, {"<name>": ["<gerät>", ...]} = nur diese Geräte
    ex = cfg.get("extra_names", [])
    extra = {n.lower().strip("."): ({x.lower() for x in ex[n]} if isinstance(ex, dict) else None) for n in ex}
    sign = sign_certbot if cfg.get("mode", "certbot") == "certbot" else sign_testca

    if a.cnames:
        tgt = cfg.get("certbot", {}).get("cname_target", "<ziel>")
        for cn in sorted(set(state) | set(extra)):
            print("_acme-challenge.%s.  CNAME  %s." % (cn, tgt.strip(".")))
        return 0

    os.makedirs(outdir, exist_ok=True)
    rc = 0
    for m in cfg["managers"]:
        try:
            csrs = read_csrs(m)
        except Exception as e:  # noqa: BLE001 - ein Manager darf die anderen nicht aufhalten
            log(T("TCS009", e=e))
            rc = 1
            continue
        new = 0
        for dev, pem in sorted(csrs.items()):
            try:
                cn, sans, pk = csr_info(pem)
                if not any(cn.endswith("." + d) for d in domains):
                    raise ValueError(T("TCS010", c=cn, d=domains))
                # nur der eigene Name ($cfmTlsCn: <gerät>.<domain>): Ein Gerät bekäme sonst Zertifikate für andere
                if cn not in {dev.lower() + "." + d for d in domains}:
                    raise ValueError(T("TCS017", c=cn, d=dev))
                bad = [s for s in sans if s != cn and (s not in extra or (extra[s] is not None and dev.lower() not in extra[s]))]
                if bad:
                    raise ValueError(T("TCS011", c=cn, s=bad))
                out = os.path.join(outdir, cn + ".pem")
                if state.get(cn, {}).get("pk") == pk and os.path.exists(out) and a.force != cn \
                        and cert_pubkey(out) == pk:
                    continue
                if a.dry_run:
                    log(T("TCS012", d=dev, c=cn))
                    continue
                log(T("TCS013", d=dev, c=cn, m=cfg.get("mode", "certbot")))
                with tempfile.NamedTemporaryFile("w", suffix=".csr", delete=False) as f:
                    f.write(pem)
                    cf = f.name
                tmp = out + ".tmp"
                try:
                    sign(cfg, cn, cf, tmp, sans)
                finally:
                    os.unlink(cf)
                if cert_pubkey(tmp) != pk:
                    os.unlink(tmp)
                    raise RuntimeError(T("TCS014"))
                os.chmod(tmp, 0o644)
                os.replace(tmp, out)
                state[cn] = {"pk": pk, "dev": dev, "mgr": m["host"], "t": int(time.time())}
                new += 1
                log(T("TCS015", d=dev, c=cn))
            except Exception as e:  # noqa: BLE001
                log(T("TCS016", d=dev, e=e))
                rc = 1
        if new and not a.dry_run:
            tmpst = stf + ".tmp"
            os.makedirs(os.path.dirname(stf) or ".", exist_ok=True)
            json.dump(state, open(tmpst, "w"), indent=1, sort_keys=True)
            os.replace(tmpst, stf)
            r = ssh(m, "/system script run cfm-cert-pull", timeout=300)
            out = " | ".join(x.strip() for x in (r.stdout + r.stderr).replace("\r", "").splitlines() if x.strip())
            log("%s: cfm-cert-pull -> %s" % (m["host"], out[-400:]))
            if r.returncode != 0:
                rc = 1
    return rc


if __name__ == "__main__":
    sys.exit(main())
