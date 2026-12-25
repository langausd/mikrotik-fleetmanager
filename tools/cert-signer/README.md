# Signer for device certificates (`tools/cert-signer/`, DS3.6)

*Deutsch: [README_de.md](README_de.md)*

The signer has the CSRs of the cfm devices signed by a public CA (Let's Encrypt via DNS-01 through
[acme-dns](https://github.com/joohoi/acme-dns)) and triggers the managers. It runs on a Linux host, most easily on the
acme-dns server itself. It never sees a private key – every device creates its own. Background:
DS3.6 in [DECISIONS](../../docs/de/DECISIONS.md) (German), admin guide 11.9.

| File | Purpose |
|---|---|
| `cfm-cert-signer.py` | reads `state/<device>/tls.csr` from each manager (SSH as `cfm-cert`), checks and signs new CSRs, stores `<outdir>/<name>.<domain>.pem`, starts `cfm-cert-pull` |
| `acme-dns-auth.py` | certbot hook for acme-dns; `--register <key> [cidr …]` creates an account, `ACMEDNS_ACCOUNT` selects it for all names |
| `cfm-cert-signer.example.json` | example configuration (`/etc/cfm-cert-signer.json`) |
| `cfm-cert-signer.service`, `.timer` | run every 10 minutes |
| `cfm-cert-http.service` | serves `/srv/cfm-certs` via HTTP on port 8080 (public certificates only) |

## Setup (Debian, certbot and acme-dns already running)

```bash
apt install certbot openssh-client python3
install -m 755 cfm-cert-signer.py /usr/local/sbin/
install -d -m 700 /etc/letsencrypt/acme-dns /etc/cfm-cert-signer
install -m 700 acme-dns-auth.py /etc/letsencrypt/acme-dns/
install -d -m 755 /srv/cfm-certs; install -d -m 700 /var/lib/cfm-cert-signer

# one acme-dns account for all devices (updates only from here) - prints the CNAME target
/etc/letsencrypt/acme-dns/acme-dns-auth.py --register cfm-mikrotik 127.0.0.1/32

# SSH key for read access on the manager; the public part goes to work/authorized_keys.cfm-cert
ssh-keygen -t ed25519 -N "" -C cfm-cert-signer -f /etc/cfm-cert-signer/id_ed25519

cp cfm-cert-signer.example.json /etc/cfm-cert-signer.json   # adjust managers, domains, cname_target
install -m 644 cfm-cert-*.service cfm-cert-signer.timer /etc/systemd/system/
systemctl daemon-reload; systemctl enable --now cfm-cert-http.service cfm-cert-signer.timer
```

Then:

* **DNS:** for each device `_acme-challenge.<name>.<domain> CNAME <cname_target>` (the same target for all). A device
  added later only needs this record – no new registration. `cfm-cert-signer.py -c … --cnames` prints the lines for
  all known names, including those from `extra_names`.
* **Additional names (`extra_names`):** apart from its CN, a CSR may only carry names from this list, e.g. the name of
  the DNS self-service (`dns.rsc` `self.name`, admin guide 10.1, DN3.2.1), which every router also takes into its
  certificate: `"extra_names": {"dns.site.example.org": ["rtr1", "rtr2"]}`. The devices that may request the name
  follow it. As a plain list (`["dns.site.example.org"]`) every device may. Each of these names needs the CNAME
  `_acme-challenge.<name>` to the same target as well.
* **Firewall of the signer:** open port 8080 only for the managers; the acme-dns API only for localhost or the hosts
  with their own client.
* **Manager:** `tls` in `global.rsc` (admin guide 11.9), `authorized_keys.cfm-cert`, release.
* **First test:** `cfm-cert-signer.py -c /etc/cfm-cert-signer.json --dry-run` reads the CSRs and lists what it would
  sign. With `"staging": true`, first against the Let's Encrypt staging environment (browsers do not trust these
  certificates, the devices accept them anyway – good for checking the procedure).

## What the signer checks

* CSR signature valid, CN = `<device>.<domain>` of the device that reported the CSR (no device gets a certificate for
  another name), nothing but the CN in the subject, in the SAN apart from it only names from `extra_names` that this
  device may request.
* A CSR whose public key was already signed is not signed again (`state`); `--force <CN>` forces it. Renewal is
  triggered by the device (new key, `tls.renew` in `global.rsc`).
* The issued certificate must match the public key of the CSR, otherwise it is discarded.

Let's Encrypt limits new certificates per registered domain (50 per week) and per identical set of names (5 per
week) – plenty for a fleet of 5–20 devices, but no reason to run `--force` in a loop.

## Lab

`tools/chr-lab/e2e.sh` step 14n uses `"mode": "testca"`: a test CA with an intermediate certificate (openssl) instead
of certbot, otherwise the same procedure (SSH via the forward of cm1, HTTP on the host).
