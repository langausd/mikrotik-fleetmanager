# State – site {site}

> Local working file (ignored by Git, `tools/upload-seed.sh` does not upload it).
> Structure: **1 Current state** · **2 Log** (newest entries on top) · **3 Next steps** ·
> **4 Open points**. Detailed analyses and measurements, if needed, in `BEFUNDE.md` (also local),
> referenced from the log.

---

## 1. Current state ({today})

Not in operation yet: example data created, see next steps.

### Values of this site

| | |
|---|---|
| MGMT VLAN | {mv} (network {net}.0/24, gateway {gw}) |
| Primary manager | {name}, {ip}, uplink `{uplink}` (MGMT VLAN tagged), role `{role}` |
| Admin user | `{user}` (password only by `$cfmSecret key=user.{user} value=…`) |
| mgmtExtra | {extra} |
| Devices in the inventory | {devices} |

### Operation

* Upload: `tools/upload-seed.sh <user>@<manager> --overlay {rel}` (the inventory only the very
  first time with `--seed-inventory`, afterwards it lives on the manager).
* Before changing the role `manager`, run `$cfmPlan host={name}` first (an apply error on the manager
  means a rollback with reboot).
* Manager commands only on the manager after `/system script run cfm-mgr`; `$cfmStatus` shows new
  states after the next tick, immediately with `$cfmCollect`.

---

## 2. Log (newest entries on top)

### {today} – site created
Created with `tools/new-site.py` from the neutral example data: manager `{name}`, uplink
`{uplink}`, admin user `{user}`; `bootstrap-manager.rsc` with a filled-in head.

---

## 3. Next steps

### Before use

- [ ] **Addresses:** does the example network fit? Otherwise change `mgmtVlan`, `managers`, `ntp`, `dns`
      in `global.rsc`, the VLANs in `vlans.rsc` and the `ip` values in `meta/inventory.rsc` (and the
      head of `bootstrap-manager.rsc`).
- [ ] **Syslog** (optional): `syslog` in `global.rsc` is empty (off). Target only a real syslog server,
      e.g. LibreNMS (admin guide 8.12) – RouterOS does not receive syslog, not even the manager.
- [ ] **Access:** `mgmtExtra` in `global.rsc` contains your admin PC or its network. Non-routers
      drop everything else.
- [ ] **Gateway** {gw} present in the MGMT VLAN (default route, DNS and NTP of the devices) until a
      cfm router takes it over.
- [ ] **Inventory:** keep only the devices of the test, adapt names, roles, rings and MGMT IPs.
      Adoption fills in the serial numbers.
- [ ] **Hostfiles** in `hosts/`: one per device, uplink always with a trunk profile, only ports that
      exist on the device. `hosts/{name_lower}.rsc` contains only the uplink `{uplink}`.
- [ ] **Wi-Fi** in `wifi.rsc`: country, SSIDs (own names for the test), channels.
- [ ] **Domain** in `global.rsc` (`domain`, default `internal`; not `.local`, that belongs to mDNS).
- [ ] **Optional:** `wireguard.rsc` (remote access, only with role `router`, admin guide 8.8),
      `leases.rsc` (fixed DHCP leases and DNS names, only with role `router`, admin guide chapter 4),
      `mlag.rsc` (MLAG pairs, admin guide chapter 4), `dns.rsc` (DNS of the routers: upstream, adlists,
      exceptions, forwarding, query log, self-service, admin guide chapter 4) and `authorized_keys.<user>`
      (personal SSH keys per person, admin guide chapter 4).
- [ ] **Check:** `tools/rsc-check.py {rel}` without findings.

### Set up the manager

- [ ] Upload seed and bootstrap (the first time with the inventory; `--bootstrap` puts
      `{rel}/bootstrap-manager.rsc` into the manager's root directory):
      `tools/upload-seed.sh admin@<current-IP> --overlay {rel} --seed-inventory --bootstrap`
- [ ] Check the head of `bootstrap-manager.rsc` on the manager, then `/import bootstrap-manager.rsc`
      (reset to an empty config, afterwards in the log `{bst025}`)
- [ ] Secrets: `$cfmSecret key=user.{user} value=…`, `key=psk.<ssid>` per SSID, `key=vaultpw`
- [ ] `$cfmStatus`: {name} ok with v1

### Add devices (admin guide section 7)

- [ ] by hand: `$cfmBootstrap`, file onto the device, `/import cfm-bootstrap.rsc`, then
      `$cfmEnroll name=<n> ip=<MGMT-IP> role=<role> ring=<r>`
- [ ] automatically: `$cfmRegister name=<n> serial=<SN> ip=<MGMT-IP> role=<role> ring=<r> pw="<sticker>"`,
      `$cfmOnboard sw=<switch> port=<port> name=<n>` (switch not adopted yet:
      `$cfmOnboard manual=yes name=<n>`)

Tick off what is done here and carry it into the log as an entry; update the current state above.

---

## 4. Open points

* (none yet)
