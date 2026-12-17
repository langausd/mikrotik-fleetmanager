# mikrotik-fleetmanager – configuration management for MikroTik fleets (RouterOS 7)

*[Deutsch](README_de.md)*

> **New here?** The [quick start](docs/en/QUICKSTART.md) gets you from zero to a first managed fleet in about an hour.
> Tell us what you need from a tool like this: [short survey](docs/en/SURVEY.md) (5 minutes).

*`mikrotik-fleetmanager` is the whole project: **cfm** ("config manager"), the configuration management on the
MikroTik devices themselves, plus tools and interfaces (`tools/`: editor, NetBox, Home Assistant, certificates, CHR
lab). `cfm:<key>` on an object means "config-managed".*

Minimalist configuration management for 5–20 devices, **hosted on the MikroTiks themselves**. One set of templates
(roles) is kept current on all devices. Device specifics and local exceptions remain possible. No Ansible, no
containers, no external dependency.

* **The config manager is the source of truth** (a MikroTik, e.g. RB5009/hAP ax³, or a CHR in a VM). You edit in
  `cfm/work/` there. `$cfmRelease` freezes a version.
* **Pull plus push trigger:** every device fetches its manifest and, if needed, the files over SFTP (device key, no
  password). The manager triggers it immediately over `ssh-exec`.
* **Reconciler instead of command lists:** managed objects carry `comment="cfm:<key>"`. What is no longer in the
  data is removed (delete a VLAN = delete a line). Objects created by hand stay untouched; the audit lists them, marks
  them as `cfm-override` or removes them.
* **Safety net:** rollout in canary rings 0 → 1 → 2. A backup is taken before every apply, a watchdog rolls back if
  the manager is unreachable afterwards. Faulty versions are remembered per device as `bad`.
* **Secrets never leave the manager as a file:** the vault is a set of disabled `/ppp secret` entries (hidden in the
  export, included in the encrypted backup). They are distributed over SSH directly into the device config.
* **Return channel:** the manager collects status (JSON) and active config (`/export`, without secrets) from every
  device into `state/<name>/`. Devices have read-only access to the manager. A hook triggers an external Git backup.
* **Notifications:** state changes (apply errors, silent devices, APs without CAPsMAN, failed updates and
  onboardings, ports blocked by BPDU guard, CHR license, TLS certificates about to expire) go by HTTP POST to a
  webhook, e.g. of Home Assistant (`notify` in `global.rsc`, DU4.1); Home Assistant also reads the state of all
  devices over the API (DU4.5).
* **Wi-Fi:** a device with the role `capsman` (without it, the primary manager) is the wifi CAPsMAN for all SSIDs
  (local forwarding with VLAN, WPA2/WPA3, 802.11r/k/v, 6 GHz, Wi-Fi 7 per AP and band, MLO per SSID). If it fails,
  the APs keep sending with a local copy of the main SSID, other SSIDs too if wanted.
* **Operation:** `$cfmFind` finds a device live by MAC, IP, name, port, AP, SSID or signal (DU1.4). In the browser a
  bookmark "cfm" in WebFig starts the cfm editor (edit site data, release, promote, status, Wi-Fi sign with QR code
  as A4 PDF) and the cfm monitor (Wi-Fi clients and roaming, device search), on routers cfm DNS (clients see blocked
  domains and unblock them for a while, DN3.2); it loads the code from the device (DT3.2).
* **Certificates:** every device gets a certificate of a public CA (e.g. Let's Encrypt) for WebFig and the API; it
  creates the key itself, signing happens outside RouterOS (`tools/cert-signer/`, DS3.6).
* **NetBox:** plan devices, cables, ports, VLANs and addresses in NetBox and reconcile them with cfm and the devices
  (`tools/netbox-compare.py`, DT2.3), one-time initial import, actual-state fields as a job, plan as a proposal for
  the site data (DT2.4–DT2.8); NetBox writes nothing directly into cfm.
* **Leases from outside:** new containers, VMs or devices get their fixed lease including DNS name over SSH or REST,
  e.g. automatically from Proxmox (`tools/cfm-lease.sh`, `tools/pve/`, DN1.3).
* **Two languages:** messages, help and web interfaces in English or German, one release archive per language;
  every message carries an ID `cfm-XXXnnn`, the same in both languages (catalog
  [docs/en/messages.md](docs/en/messages.md), DG1.7.2).

All design decisions including rejected alternatives are in [docs/de/DECISIONS.md](docs/de/DECISIONS.md) (German).
**For use in your own fleet:** [docs/en/admin-guide.md](docs/en/admin-guide.md) (planning, getting started,
day-to-day operations, emergencies, custom templates, command reference).

## Architecture

```text
                 ┌───────────────────────── cm1 (primary manager) ───────────────────────┐
  Admin ──SSH──▶ │ cfm/work/  ──$cfmRelease──▶ archive/v<N>/  +  live/m/<serial>.mf (MAC)│
                 │ meta/ (inventory, rings, keys)  state/<device>/ (status, export, audit)│
                 │ vault = /ppp secret cfm:*   scheduler cfm-mgr-tick (promote, secrets) │
                 └───────▲──────────────┬──────────────────────┬─────────────┬───────────┘
         SFTP pull (key) │   ssh-exec   │ push trigger/secrets │ mirror      │ ssh-exec hook
                         │              ▼                      ▼             ▼
     ┌──────────┐  ┌──────────┐  ┌──────────┐        ┌──────────────┐  ┌────────────┐
     │ rtr1     │  │ sw1      │  │ ap1..n   │  ...   │ cm2 (backup) │  │ Git host   │
     │ router   │  │ switch   │  │ ap (CAP) │        │ read-only,   │  │ cfm-git-   │
     │ cfm-agent│  │ cfm-agent│  │ cfm-agent│        │ mirror       │  │ sync       │
     └──────────┘  └──────────┘  └──────────┘        └──────────────┘  └────────────┘
```

Flow per device (`cfm-agent`, at boot, every 15 min, on push): fetch manifest (fallback cm1 → cm2) → check MAC →
load new/changed files, check SHA-512 → `backup save` → arm watchdog → import `lib` + data + hostfile + roles →
remove orphaned objects → confirm reachability → status/export to `cfm/out/` (the manager collects them in its
tick, `mgrTick`, default 10 min).

## Directories

| Path (project) | Purpose |
|---|---|
| `cfm/work/global.rsc` | global parameters, zone policy, admin users, hook |
| `cfm/work/vlans.rsc` | VLAN table (zone, subnet, gateway, DHCP) |
| `cfm/work/profiles.rsc` | port profiles (`trunk`, `trunk-ap`, `access:<vid>`, `vport:<vid>`, …) |
| `cfm/work/wifi.rsc` | SSIDs, security defaults, channel pools, AP pinning, other radio networks in the 2.4 GHz band |
| `cfm/work/wireguard.rsc` | optional: WireGuard remote access for admins (subnet, peers), only with role `router` |
| `cfm/work/leases.rsc` | fixed DHCP leases per VLAN (MAC, host part, name = DNS name), only with role `router` |
| `cfm/work/mlag.rsc` | MLAG pairs: two switches, peer ports, dual-attached devices (DP2.2) |
| `cfm/work/dns.rsc` | optional: DNS of the routers – upstream, adlists, exceptions, forwarding per domain, query log (DN3.1), self-service for clients (DN3.2) |
| `cfm/work/authorized_keys.<user>` | optional: personal admin SSH keys per user (OpenSSH format), see security model |
| `cfm/work/roles/*.rsc` | roles `base`, `switch`, `ap`, `capsman`, `router`, `manager`, `manager-backup` |
| `cfm/work/hosts/<name>.rsc` | device specifics (+ optional `<name>.post.rsc`) |
| `cfm/work/lib/` | reconciler (`lib.rsc`, Wi-Fi part `lib-wifi.rsc`), feature modules `<role>.<feature>.rsc` (loaded only when used, DG4.6), agent, manager functions (modules `mgr-*.rsc`, manifest rules per version `mgr-mf.rsc`), bootstrap body, onboarding stages (`onboard-probe.rsc`, `onboard-go.rsc`) |
| `cfm/i18n/<language>.tsv` | message texts per language; the code holds only IDs, `tools/upload-seed.sh` and `tools/release-build.py` insert the texts (DG1.7.2) |
| `cfm/meta/inventory.rsc` | name → serial number, role(s), ring, MGMT IP |
| `site/` (private, ignored by Git) | your own site data as an overlay for `tools/upload-seed.sh --overlay site` |
| `bootstrap/bootstrap-manager.rsc` | initial setup of the primary manager |
| `tools/upload-seed.sh` | upload the template to the manager: everything the first time, afterwards only framework code (`--site` also the site data, DT2.2); feature modules only if the site uses them (`tools/feature-module.py`, DG4.6) |
| `tools/release-build.py`, `tools/i18n.py` | release archives per language; message texts, checks and catalog (DG1.7.2) |
| `tools/pull-site.sh` | fetch site data and inventory from the manager into the overlay (backup, DT2.2) |
| `tools/editor/` | bookmark "cfm" for WebFig (REST API, loads the code from the device, DT3.2): cfm editor – edit site data in the browser, check, dry run, release, promote, status (DT3.1, DT3.1.2), print Wi-Fi sign (DT3.4.1, QR encoder `cfm-qr.js`), channels and Wi-Fi scan with "apply proposal" (DT3.5, `cfm-radios.js`); cfm monitor – clients per AP live and roaming as a timeline (DU2.2), device search (DU1.4); cfm DNS – see blocked domains and unblock them for a while (DN3.2); `build.py` creates `install.html` and `cfm/work/web/` |
| `tools/new-site.py` | create a local site (overlay) from the example data, with `STAND.md` (state, log, next steps) and a filled-in bootstrap |
| `tools/rsc-check.py` | find RouterOS pitfalls in `.rsc` files statically; pre-commit hook `tools/git-hooks/`, GitHub Action `rsc-check` |
| `tools/wg-client-setup.sh` | create the WireGuard connection to the router with NetworkManager (`nmcli`) |
| `tools/pcap-targets.py` | internet destinations of a device from a capture (pcap/pcapng), proposal for an `allow` list |
| `tools/wifi-sign.py` | Wi-Fi sign as A4 PDF with QR code, SSID and passphrase |
| `tools/wlan-btm.py` | evaluate a Wi-Fi capture: does a client report 802.11v/k/r, does it get transition requests (DW2.5) |
| `tools/netbox-compare.py` | reconcile the plan in NetBox with cfm (target) and the devices (actual) (DT2.3) |
| `tools/netbox-import.py` | one-time initial import cfm → NetBox (DT2.3), update actual-state fields (`--live`, DT2.4) |
| `tools/netbox-adopt.py` | plan from NetBox as a proposal (diff) for the site data (DT2.5) |
| `tools/netbox/` | NetBox custom scripts "cfm-Abgleich" and "cfm-Ist" (from within NetBox, DT2.3, DT2.8) |
| `tools/cfm-lease.sh` | add a fixed lease from outside (SSH or REST, DN1.3) |
| `tools/pve/` | Proxmox guests tagged `cfm` automatically as a lease (timer, hook of the community scripts) |
| `tools/lower-names.sh` | once per site: lower-case the device file names on the manager (DM1.3.1) |
| `tools/home-assistant/` | switch the guest SSID and a switchable port from Home Assistant, state of all devices as a sensor ([guide](docs/en/home-assistant.md)) |
| `tools/cert-signer/` | signer for the device certificates: read CSRs from the manager, sign with certbot and acme-dns (DS3.6) |
| `tools/upgrade-mirror.py` | temporary mirror for the built-in RouterOS update (devices without internet, `$cfmUpgrade … via=mirror`) |
| `tools/git-host/cfm-git-sync` | external Git backup (forced command on a Linux host) |
| `tools/chr-lab/` | test lab with RouterOS CHR in QEMU: `lab.sh`, full test `e2e.sh`, onboarding test `e2e-onboard.sh`, router test with three VRRP routers and site-to-site link `e2e-vrrp.sh`, LACP/MLAG and isolated VLANs `e2e-mlag.sh`, lab overlays `seed/`, `seed-vrrp/`, `seed-mlag*/`, notification receiver `notify-sink.py`, dyndns2 dummy `fake-ddns.py` |
| `tools/branding/` | prototype of a branding package (DO1.8, DT3.3): cfm stub as default config (reset-proof into onboarding), CAPs mode script, cfm start on the WebFig login page; plan for the Netinstall station in [docs/en/NETINSTALL.md](docs/en/NETINSTALL.md) |

Guide to each tool: [tools/README.md](tools/README.md) (German for now), to the test lab:
[tools/chr-lab/README.md](tools/chr-lab/README.md).

On the manager (`cfm/` or `flash/cfm/`): `work/`, `meta/`, `archive/v<N>/`, `live/m/`, `state/<name>/`, `vault/`.

## Roles

| Role | Content |
|---|---|
| `base` (always) | identity, bridge + VLAN filtering, port profiles, bridge VLAN table, MGMT VLAN/IP/route, IP services only from MGMT, SSH hardening, time zone/NTP/syslog, SNMPv3 for LibreNMS (`snmp`, DU4.3), RAM log without `system,info` (DU3.2), admin users and optionally their SSH keys (`authorized_keys.<user>`), firmware activation, bonds (`bonds` in the hostfile) and MLAG (`mlag.rsc`), filter of isolated VLANs, certificate for `www-ssl`/`api-ssl` (`tls`, DS3.6), agent |
| `switch` | IGMP snooping, DHCP snooping (trunks = trusted). Deliberately lean. |
| `ap` | CAP of the wifi CAPsMAN (name and address from the manifest), local fallback of the main SSID per radio (`capsman-or-local`), other SSIDs with `fallback="yes"` |
| `capsman` | wifi CAPsMAN from `wifi.rsc` (security, datapath, steering per band, minimum signal, disconnect threshold per band, channels, provisioning, PPSK, Wi-Fi 7 per AP and band, MLO per SSID); exactly one device, own radios optional (`capsmanRadios`); switchable SSIDs (`switch`, scripts e.g. for Home Assistant, auto-off; fixed interfaces, the other SSIDs keep sending while switching); scripts `cfm-reprov`/`cfm-reprov-alle` for reprovisioning |
| `router` | VLAN interfaces, addresses (VRRP optional: `.250+routerId`, VIP `.gw`), IPv6 per VLAN (fixed prefix or by DHCPv6-PD, ULA, SLAAC, firewall by zones, DR5.1), DHCP (with VRRP only on the master) with fixed leases from `leases.rsc`, zone lists, firewall block with hook chains `local-input`/`local-forward`, NAT per policy target, allow lists, DNS with names `<name>.<domain>` for leases and all adopted devices, optionally upstream/adlists/exceptions/forwarding/query log from `dns.rsc` (DN3.1) and DNS self-service for clients (DN3.2), NTP server, WireGuard remote access (optional) |
| `manager` | manager functions, SFTP group, DHCP in the onboarding VLAN, with `tls` the user `cfm-cert` for the certificate signer (read-only), with `netbox` the user `cfm-netbox`, with `lease` the user `cfm-lease`; fleet state for Home Assistant (`cfm-fleet`); CAPsMAN only as long as no device has the role `capsman`; manager tick every `mgrTick`, onboarding every minute |
| `manager-backup` | like `manager`, without CAPsMAN, mirrors the primary, read-only; devices pull from here only after `$cfmPromoteManager` (SFTP users locked until then) |

Roles can be combined (`"switch,manager"`, `"router,manager"`, `"switch,capsman"`).

## Quick start

The easiest way, with the configuration wizard, is in the [quick start](docs/en/QUICKSTART.md); below is the way without the wizard.

1. **Create your own data:** `tools/new-site.py site --lang en --name cm1 --user <admin> --mgmt-extra <admin-pc>/32`
   creates the private overlay `site/` (ignored by Git, same structure as `cfm/work` plus `meta/`), with `STAND.md`
   (what to check, afterwards the site's log) and a filled-in `bootstrap-manager.rsc`. The example data is a
   fictitious network (VLAN 10/20/30/40, 101–119, SSIDs Demo, Demo-Gast, Demo-Event, Demo-IoT). Adapt:
   `global.rsc` (manager IPs, MGMT VLAN, users, domain – default `internal`), `vlans.rsc`, `wifi.rsc`, `hosts/`,
   `meta/inventory.rsc`, optionally `wireguard.rsc`, `leases.rsc`, `mlag.rsc`, `dns.rsc` and
   `authorized_keys.<user>`.
2. **Primary manager:** `tools/upload-seed.sh admin@<cm1> --overlay site --seed-inventory --bootstrap` (the
   inventory only the first time; `--bootstrap` puts `site/bootstrap-manager.rsc` into the root directory), then on
   the device `/import bootstrap-manager.rsc`. The device first resets itself to an empty config (`clean`), then
   creates release v1 and enrolls cm1 itself.
3. **Secrets:**
   `$cfmSecret key=user.netadmin value=…`, `$cfmSecret key=psk.main value=…` (per SSID key), `$cfmSecret key=vaultpw value=…`
4. **More devices:** `$cfmBootstrap` creates `cfm/cfm-bootstrap.rsc`. Copy the file to the new device (Winbox →
   Files), adjust IP/uplink at the top, `/import cfm-bootstrap.rsc`. Then on the manager:
   `$cfmEnroll name=sw1 ip=192.168.10.21 role=switch ring=1`.
5. **Backup manager:** like a device, enroll with `role=switch,manager-backup`.
6. **Git backup (optional):** see the head of `tools/git-host/cfm-git-sync` ([tools/README.md](tools/README.md#git-hostcfm-git-sync)), then set `hook` in `global.rsc`.

## Day-to-day operations (in the manager's terminal, after `/system script run cfm-mgr`)

| Task | How |
|---|---|
| Add/change/delete a VLAN | edit `cfm/work/vlans.rsc` → `$cfmRelease msg="VLAN 180"` |
| See beforehand what changes | `$cfmDiff`: changed files, affected devices and lines (last release → `work/`); `$cfmPlan host=sw1`: dry run against `work/`, the device changes nothing |
| Effective configuration of a device | `$cfmShow host=sw1` (data: roles, ports with profile, VLANs, Wi-Fi, leases); `objects=yes`: all target objects from the device |
| Fixed address + DNS name for a device | `leases.rsc` → `$cfmRelease` (applies on routers) |
| Uplink of two cables (LACP), redundant over two switches (MLAG) | hostfile `bonds` or `mlag.rsc` → `$cfmRelease … all=yes` |
| Time for IoT devices with a hard-coded NTP server | `"ntp"="redirect"` on the VLAN → `$cfmRelease` (DN2.2) |
| Block ads/trackers, exceptions, names of another site | `dns.rsc` (`adlists`, `allow`, `forward`) → `$cfmRelease` (DN3.1) |
| Central syslog (Graylog), DNS log with short retention, messages per device in LibreNMS | `global.rsc` `syslog`, `dns.rsc` `log.syslog` → `$cfmRelease`; set up Graylog/LibreNMS (admin guide 8.15) |
| Clients unblock blocked domains themselves for a while | `dns.rsc` `self` → `$cfmRelease`, `$cfmSecret key=user.dns`; bookmark "cfm" → cfm DNS (admin guide 8.14, DN3.2) |
| Limit the bandwidth of a network (e.g. guest Wi-Fi) | `"limit"="50M/10M"`, optionally `"limitClient"` per client, on the VLAN → `$cfmRelease` (DR2.7) |
| Separate IoT devices from each other, also across several APs | `"isolate"="yes"` on the VLAN (exceptions `isolateAllow`) → `$cfmRelease` |
| Allow the cloud of an IoT device, only for this device | `global.rsc` `allow` with `"*.vendor-cloud.com:tcp/443"` (address list filled by DNS, DR2.8), `leases.rsc` `"allow"={"*list"}` on the lease (DR2.9) → `$cfmRelease`; list by capture: admin guide 8.18 |
| Link a second site (networks, names) | `wireguard.rsc` `sites` (zone per site), `policy` → `$cfmRelease`; public name by `self.ddns` (DynDNS, `$cfmSecret key=ddns.auth`); order: admin guide 8.17 (DR4.3, DR4.4) |
| Check the data | `$cfmCheck` (prints warnings, errors and a summary; runs with every `$cfmRelease`, errors stop the release, `force=yes` overrides them) |
| Sign for the guest Wi-Fi | cfm editor → "Wi-Fi sign" (passphrase from the vault, print dialog → PDF) or `tools/wifi-sign.py` |
| Change SSID/PSK | `wifi.rsc` → `$cfmRelease`; PSK: `$cfmSecret key=psk.<ssid> value=…` |
| SSH key of a person | add/delete a line in `authorized_keys.<user>` → `$cfmRelease` (revoke all: empty the file) |
| Fleet status | `$cfmStatus` (`bad vN` = failed version, as long as it is current; it collects outdated states itself first) |
| Advance a ring | `$cfmPromote` (or automatically after `ringSoak`) |
| Back to an old state | `$cfmRollback ver=12 all=yes` |
| Apply immediately | `$cfmPush` / `$cfmPush host=sw1 force=yes` |
| Collect feedback immediately | `$cfmCollect host=sw1` (otherwise automatically in the manager tick) |
| Redistribute manager keys | `$cfmTrust` (runs automatically on enroll) |
| Find hand-made objects | `$cfmAudit host=sw1` → `$cfmAudit host=sw1 op=mark sel=A2` / `op=purge sel=A5` |
| Replace a device | bootstrap the replacement → `$cfmEnroll name=sw1 ip=…` (the new serial number is taken over) |
| Manager failure | devices pull from cm2 automatically. Permanently: `$cfmPromoteManager` on cm2 |
| Update RouterOS | `$cfmUpgrade ver=7.25 ring=0` (immediately) or `host=sw1 at="2026-10-01 02:00"` (one-time maintenance window). The manager downloads all packages first and checks the space on the devices; an older target version = downgrade. Probe: `check=yes`, overview: `$cfmUpgrade`, withdraw: `cancel=yes`. Devices with 16 MB flash: `via=internet` or `via=mirror mirror=<IP>` (built-in update, mirror `tools/upgrade-mirror.py`) |
| Renew device keys | `$cfmRekey host=sw1` or `all=yes` |
| Shrink the archive | automatically after every release (`archiveKeep`), by hand `$cfmArchivePrune keep=5` |
| Check cabling, network plan | `$cfmLinks` (freeze the target: `accept=yes`; Graphviz/CSV: `export=yes`) → `cfm/state/topology.md` |
| Second passphrase with its own VLAN (PPSK) | `wifi.rsc` → `ppsk`, release, then `$cfmSecret key=ppsk.<ssid>.<name> value=…` |
| Wi-Fi channels of the APs | `$cfmChannels` (live from the CAPsMAN, marked with `*`; also the CAPsMAN's own radios; warning on the same channel at one switch) |
| Find a device (MAC, IP, name, port, AP/SSID) | `$cfmFind <text>`, filters `host=` `port=` `ap=` `ssid=` `vlan=` `signal=-75`; in the browser: cfm monitor in the manager's WebFig, tab search (admin guide 8.11) |
| Clients per AP, follow roaming | bookmark "cfm monitor" in the CAPsMAN's WebFig, tab Wi-Fi (`tools/editor/install.html`, admin guide 8.10) |
| Guest Wi-Fi only when needed | `"switch"="off"` on the SSID → release; on the CAPsMAN `cfm-ssid-guest-on`/`-off` (e.g. from Home Assistant over the API, [guide](docs/en/home-assistant.md)), auto-off with `autoOff` |
| Capture a device (e.g. for an `allow` list) | `$cfmSniff host=<router> lease=<name> duration=12h` → file in `cfm/sniff/`, evaluate with `tools/pcap-targets.py` (DU2.3) |
| Device certificates | `tls` in `global.rsc` and signer (admin guide 8.20); state per device: `$cfmTlsStatus` |
| Reconcile the plan in NetBox | `tools/netbox-compare.py --netbox … --site … --manager …` or custom script "cfm-Abgleich" in NetBox (admin guide 8.21) |
| Fixed lease from outside (container, VM) | `$cfmLease add name=<n> vlan=<vid>` on the manager, from outside `tools/cfm-lease.sh` or from Proxmox `tools/pve/` (admin guide 8.22) |
| Reprovision all APs (e.g. after MLO on/off) | on the CAPsMAN `/system/script/run cfm-reprov-alle` (~3 s interruption per AP, one after the other; DW4.3.1) |
| Channel plan by scan | `$cfmWifiScan` (the CAPsMAN scans over each AP and its own radios in turn, pin proposal for 2.4 GHz by a cost model, admin guide 8.7, for 5/6 GHz channel and width per AP as plans "wide" and "robust", DW3.9; Zigbee, Thread, Milight and Bluetooth from `wifi.rsc` → `others` count too, DW3.5); `host=<ap>` measures only one AP again |

## Automatic onboarding (push into the factory config)

1. **Register** (once per device, serial number and password from the sticker), create
   `cfm/work/hosts/ap3.rsc` and `$cfmRelease`:
   `$cfmRegister name=ap3 serial=HG1234567 role=ap ring=1 ip=192.168.10.33 pw="<sticker password>"`
2. **Open the port at the destination:** `$cfmOnboard sw=sw1 port=ether5` (optionally `name=ap3`). The port gets the
   onboarding VLAN 88 untagged for a while, the normal VLANs stay tagged. If the port is on a switch that cfm does
   not manage (yet): `$cfmOnboard manual=yes name=ap3` and switch the port yourself.
3. **Plug in or power on the device in factory state** (or after a reset) there.

Then everything runs in the onboarding tick (every minute): probe by `*.auto.rsc` with the sticker password → check
serial number → RouterOS update from the internet (the onboarding VLAN reaches only MikroTik's update servers) →
device-specific bootstrap by `reset-configuration no-defaults run-after-reset` → `$cfmEnroll` → first apply → the
port falls back to its normal profile. State: `$cfmOnboardStatus`, abort: `$cfmOnboardAbort`. Several devices
one after the other: `$cfmOnboardQueue` (admin guide 7.1).

* Only one session runs at a time (all factory devices have `192.168.88.1`).
* A fail-safe timer on the switch resets the port at the latest after `onboard.timeout` + 10 min.
* Unknown serial numbers end up in `$cfmPending` and are released with `$cfmApprove`.
* Connect routers with factory config over a LAN port (ether1 is WAN with a firewall there). APs work in CAPs mode
  (DHCP client) or with `192.168.88.1`.
* Devices with a PoE input only on ether1 (hAP): start in **CAPs mode** (hold the reset button while plugging in the
  PoE cable until the LED lights steadily after ~10 s). Then ether1 is reachable by DHCP without a firewall, and
  onboarding runs over the PoE port.
* Run on hardware with APs in CAPs mode (hAP ax³, hAP be³); factory configs of routers and CRS switches are still
  open, see [docs/en/TEST-STATUS.md](docs/en/TEST-STATUS.md#open-on-hardware).

## Security model (summary)

* Devices authenticate to the manager with an **ed25519 host key** (onboarding exports it; the manager imports only
  the public key for the user `cfmd-<name>`, group `ssh,ftp,read`; the backup manager keeps the same users locked
  until it is promoted). Renew: `$cfmRekey … sftp=yes` (changes the host key too; manager key in two phases, DS2.5).
* The manager controls devices through the user `cfm` with **its** key (push, secrets, audit, enroll).
* Devices have **read-only access** to the manager (writing would need `write` and with it the right to configure
  SSH). The manager collects status and export itself.
* Every **manifest is secured by a MAC** with a device-specific key (`cfm:key` / vault `mac.<serial>`) and names the
  SHA-512 of all files. Tampered files (e.g. on a mirror) are discarded.
* `$cfmTrust` distributes the keys of all managers to the devices (runs automatically on enroll), so that a backup
  manager added later can also take control in a disaster.
* Status files of the devices are only read as JSON on the manager, never executed.
* The factory user `admin` is disabled as soon as an own admin user is active on a device (`adminUser` in
  `global.rsc`, exceptions per device in the hostfile).
* **People** log in with a **password** (`$cfmSecret key=user.<name> value=…`, pushed as above, never as a file).
  Optionally also personal SSH keys per person in `cfm/work/authorized_keys.<user>` (OpenSSH format, one line per
  key, DS3.3): if a user's file exists, it is that user's complete target state – keys no longer listed disappear
  on the next apply, also those added by hand; users without a file stay untouched. Revoke = delete the line (all
  keys: empty the file) + `$cfmRelease`. The password then only works for Winbox/WebFig: if a user has a key,
  RouterOS rejects SSH by password.
* Before every secret push the device proves by **challenge-response** that it knows its device key. A device that
  only pretends to have the IP gets no secrets.
* **Minimal firewall** on switches, APs and managers: only replies, ICMP and management networks (MGMT,
  `mgmtAccess`, `mgmtExtra`), MNDP from source `0.0.0.0` dropped silently, the rest logged with a limit (`cfm-drop`)
  and dropped. IPv6 on all devices only ICMPv6 and link-local from the MGMT VLAN. Own rules: chain `local-input`.
* Only the manager downloads RouterOS packages; devices fetch them over SFTP, RouterOS checks the signature. The
  exception is the built-in update (`via=internet|mirror`, for devices with little flash): there the device
  downloads itself, with the mirror temporarily over HTTP through a static DNS entry – RouterOS checks the signature
  then as well.
* Neighbor discovery (LLDP/MNDP/CDP) runs on all bridge ports, also on access ports: end devices see model, version
  and identity of the switch (a deliberate decision for the network plan, DU1.1).

## Limits and notes

* Single files < 60 KB (`/file get` limit); `$cfmRelease` checks this.
* **Existing devices:** run `$cfmAudit` before the first apply. Old bridge VLAN entries with several VIDs otherwise
  collide with the managed entries (remove with `op=purge`).
* RouterOS ≥ 7.22 (`rosMin`); tested in the CHR lab with 7.24.2, 7.24.5, 7.25rc1, 7.25rc2, 7.25, 7.25.1, 7.25.2 and
  7.26beta1 (details: [docs/en/TEST-STATUS.md](docs/en/TEST-STATUS.md)). In use on hardware at two sites
  (since 7.23.1, now all devices on 7.25 or 7.25.2): CRS418 as router and manager, manager as CHR in a VM, CRS328 as
  core switch, CRS310, hAP be³ as CAPsMAN and AP, hAP ax²/ax³, cAP ax, hEX, L009; at one site four of them (hAP be³,
  CHR, CRS310, CRS328) route with VRRP. From 7.24 on, scripts started from Winbox that use `ssh-exec` may need
  `dont-require-permissions=yes`.
* The CHR lab tests everything except real radios (CAPsMAN config yes, radios no).
* `$cfmPlan` skips `hosts/*.post.rsc` (any commands are allowed there). Direct commands in your own roles only with
  `:if ($cfmDry != true) do={ … }`, otherwise the dry run would execute them.
* RouterOS packages need about 20 MB per architecture and version (`pkgPath` for USB/NVMe). They are not mirrored to
  the backup manager; open jobs need the primary.
* **Writing your own templates:** create objects with `$cfmEnsure m=<menu> k=<key> p=({…})` (managed including
  cleanup), singletons/built-ins with `$cfmSet`. Code only some sites need goes into a feature module
  `lib/<role>.<feature>.rsc`, loaded with `$cfmFeat` only when used (DG4.6). Call functions as a statement
  **without** square brackets: RouterOS may read a line starting with `[` as a continuation of the previous
  statement. Put strings with escapes (`\n`, `\"`) as function arguments in parentheses, write an empty array after
  `:global`/`:local` as `({})` – otherwise syntax errors. `tools/rsc-check.py` finds such pitfalls, `$cfmRelease`
  only checks with `:parse`; when in doubt, test in the CHR lab. Details in the head of `cfm/work/lib/lib.rsc`.
  Messages go into the code as markers (`{%APL033 free=$f req=$r%}`), their texts into `cfm/i18n/` (admin guide 2.8).

## License

[Mozilla Public License 2.0](LICENSE). Any use is allowed; if you pass on modified cfm files, you disclose those
changes. Please contribute extensions and fixes back: [CONTRIBUTING.md](CONTRIBUTING.md)
([Deutsch](CONTRIBUTING_de.md)). Versions follow SemVer, first release `0.9.0` (pre-release); rules for breaking
changes: DG1.6 in [docs/de/DECISIONS.md](docs/de/DECISIONS.md#dg1.6) (German). Framework and admin guide are
available in English and German; the remaining documentation follows until `1.0.0` (DG1.7).
