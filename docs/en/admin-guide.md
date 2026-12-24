# cfm – Admin Guide

*[Deutsch](../de/admin-guide.md)*

For network admins who want to run a MikroTik fleet (about 5–20 devices, RouterOS 7) with cfm: concept, planning,
getting started, day-to-day operations, emergencies and custom templates. Why something is built the way it is is explained in
[DECISIONS.md](../de/DECISIONS.md), RouterOS quirks in [ROUTEROS-QUIRKS.md](ROUTEROS-QUIRKS.md), open items in
[TODO.md](../de/TODO.md), completed ones in [DONE.md](../de/DONE.md) (DECISIONS, TODO and DONE are in German for now).

> **Language:** cfm comes in English and German, one release archive per language; every message carries an ID
> `cfm-XXXnnn` that is the same in both (section 2.8, catalog [messages.md](messages.md)). This guide quotes the
> English texts.

> **Test status:** In the CHR lab all tests pass on RouterOS 7.25.1 and 7.25.2 (except the wireless parts). On
> hardware cfm runs at two sites with 14 devices on RouterOS 7.25 and 7.25.2; at one of them four devices route with
> VRRP. What exactly has been tested and what is still open on hardware (among others: backup manager, onboarding
> against factory configurations of routers, MLAG, isolated VLANs) is listed in [TEST-STATUS.md](TEST-STATUS.md). Plan a
> pilot with a test device for every additional device type.

**Contents:** [1 What cfm does](#1-what-cfm-does) · [2 Concepts](#2-concepts) ·
[3 Planning](#3-planning) · [4 Data model](#4-data-model) · [5 Roles](#5-roles) ·
[6 Getting started](#6-getting-started) (6.8 SSID from Home Assistant) · [7 Adopting devices](#7-adopting-devices) ·
[8 Day-to-day operations](#8-day-to-day-operations) · [9 Emergencies](#9-safety-nets-and-emergencies) ·
[10 Security](#10-security) · [11 Custom templates](#11-custom-templates) ·
[12 Test lab](#12-test-lab) · [13 Commands](#13-command-reference) ·
[14 Files and objects](#14-files-and-objects) · [15 Troubleshooting](#15-troubleshooting)

---

## 1. What cfm does

* A **config manager** (a MikroTik) holds the desired configuration of the whole fleet: VLANs, port profiles, link
  bundles (LACP, MLAG across two switches), firewall zones, wireless, users, device specifics.
* Every device regularly reconciles itself against this desired configuration. Changes go out in **canary rings**;
  every device takes a backup first and rolls itself back if something goes wrong.
* A device with the role `capsman` is the **wifi CAPsMAN** for all APs (several SSIDs, WPA2/WPA3, 802.11r/k/v);
  without this role the manager takes over for the time being. If the CAPsMAN fails, the APs keep sending with a
  local copy of the main SSID (DW1.5/DW1.6).
* Secrets (passwords, PSKs) live only in the manager's **vault** and are distributed via SSH.
* The active configuration of every device is kept centrally on the manager and optionally in a **Git repository**.
* **New devices** in factory state are adopted at their destination largely automatically.
* **RouterOS updates** on command: the manager downloads the packages and distributes them, immediately or in a
  maintenance window.
* Every device gets a **minimal firewall** that only allows management access.
* The routers resolve **DNS** according to `dns.rsc`: own upstreams, ad/tracker block lists, exceptions, forwarding
  per domain, query log per client (DN3.1). Clients see their blocked queries in the browser and unblock a domain
  themselves for a few hours (bookmarklet cfm-DNS, DN3.2, 8.14).
* **Cabling** is recorded via LLDP and checked against a desired state; a network map is built from it.
* **State changes** (apply errors, silent devices, APs without CAPsMAN, failed updates …) are reported by the
  manager via webhook, e.g. to Home Assistant (8.9).
* **Finding devices:** `$cfmFind` shows live on which port or AP a MAC, IP or name is connected, with SSID and
  signal for wireless clients (8.11).
* **Certificates:** WebFig and API of every device get a certificate from a public CA; the device generates the key
  itself, signing happens outside RouterOS (8.20).
* **NetBox:** If you plan devices, cables, ports and addresses in NetBox, you can compare the plan with cfm and the
  devices (8.21); NetBox never writes into cfm.
* **Leases from outside:** New containers, VMs or devices get their static lease via SSH or REST, e.g.
  automatically from Proxmox (8.22).

**What cfm does not do:** no monitoring with metrics and history (there are status, logs, syslog and the
notifications on state changes; metrics and history come from LibreNMS via SNMPv3, 8.12; syslog is collected e.g.
by Graylog, 8.15), no graphical interface of its own (terminal commands on the manager, plus cfm editor, cfm monitor
and cfm-DNS in WebFig via the bookmarklet "cfm", 8.1, 8.10, 8.14), no RouterOS updates without your command, and it
only configures what the supplied roles cover. Everything else stays untouched or is added through custom templates.

---

## 2. Concepts



### 2.1 Manager, working copy and versions

The **source of truth is the manager**. It holds the working copy in `cfm/work/`. As long as you edit there,
nothing happens on the devices. Only `$cfmRelease` checks syntax and content, freezes the state as version
`archive/v<N>/` and releases it to ring 0. The dry run `$cfmPlan` shows beforehand what a release would change on a
device. Once set up, this project directory is only a starting point and reference; the history comes from the
archive and the Git backup. The archive keeps the last `archiveKeep` versions and all versions still in use.

### 2.2 Agent on every device

The script `cfm-agent` runs 20 seconds after every boot, every 15 minutes (`interval`) and immediately on a push from
the manager:

1. Fetch the manifest `live/m/<serial number>.mf` via SFTP from the first reachable manager (fallback list
   `managers`) and verify its MAC with the device key.
2. Only if something has changed (or once a day, `reapply`): download files, verify SHA-512, take an encrypted
   backup, arm the watchdog. Only files that are not already in `cfm/dl/` with this hash are downloaded (DG4.4):
   every SFTP fetch takes at least 1 s.
3. Import library, data, hostfile and roles; remove orphaned objects.
4. Confirm that the manager is reachable. Otherwise the watchdog rolls back after 5 minutes (`watchdog`) via
   `/system backup load`. If the apply is still running then (slow device, large configuration), the watchdog
   skips once (`cfm-APL074` in the log) and checks again one interval later, then in any case: if an apply hangs,
   the rollback comes after up to twice the time, with the default after 10 instead of 5 minutes (DG2.3.1). Before
   rolling back, the watchdog run keeps trying to reach the manager for a few minutes (pauses 8/16/32/64 s, every
   download to all managers with a timeout): in the lab the rollback came after about 10 minutes, with a skip after
   about 16 minutes, plus the reboot.
5. If the manifest contains a RouterOS job (`$cfmUpgrade`): download the packages from the manager and reboot
   immediately or in the maintenance window.
6. Write status and export to `cfm/out/`. The manager collects both in its tick (`mgrTick`, every 10 minutes by
   default).

### 2.3 What cfm manages and what it doesn't

cfm recognizes "its" objects by their comment:

| Comment | Meaning |
|---|---|
| `cfm:<key> …` | config-managed: created, aligned and removed once it no longer appears in the data |
| `cfm-override …` | deliberately kept local (marked via audit); cfm does not create a duplicate |
| `cfm-sys:…` | framework-internal (agent, keys, vault); neither cleaned up nor part of the audit |
| no prefix | created by hand: never touched, but visible in the audit |

Consequence: **deleting a line from the data is enough** to make the object disappear from all devices, a VLAN for
example. Manual changes to managed objects are reset on the next apply.

Cleanup and audit cover the menus listed in `cfmMenus` at the top of `lib/lib.rsc` (bonds, bridge including bridge
filters, VLANs, addresses, routes and routing tables, DHCP including static leases, firewall including mangle, DNS,
queues, wireless, users, scripts, scheduler …). Queue types have no comment in RouterOS: there cfm owns the types
named `cfm-…` (DR2.7). Since DN1.1 this includes static DHCP leases, mangle rules and routing tables, since
DP2.1/DP3.1 bonds and bridge filters: on an existing device, `$cfmAudit` therefore shows static leases, bonds or
filter rules created by hand (e.g. a DHCP block on the uplink) as unmanaged – they stay until you remove them with
`op=purge`. Be careful with `op=purge sel=all`.

### 2.4 Roles, hostfile and inventory

* **Roles** (`roles/*.rsc`) are the templates. `base` always applies, plus `switch`, `ap`, `capsman`, `router`,
  `manager` or `manager-backup`, also combined (`"router,manager"`).
* The **hostfile** `hosts/<name>.rsc` holds the device specifics (ports, router ID, WAN …). Optionally,
  `hosts/<name>.post.rsc` adds free-form commands that run after all roles.
* **Lowercase file names** (TODO 103, DM1.3.1): `<name>` in paths is the inventory name in lowercase (`hAP-Hall` →
  `hosts/hap-hall.rsc`, `state/hap-hall/`, `meta/keys/hap-hall.pem`); inventory, identity and messages keep your
  spelling. `upload-seed.sh` and `pull-site.sh` write the overlay's hostfiles in lowercase, the cfm editor creates
  new ones in lowercase. Switching a site from an older framework: see 8.23.
* The **inventory** `meta/inventory.rsc` maps name ↔ serial number, role, ring and MGMT IP. It is metadata and takes
  effect immediately, without a release.

### 2.5 Rings

Every device belongs to ring 0, 1 or 2. A release goes to ring 0 first. Once all devices of a ring report success,
the version moves up to the next ring after the soak time (`ringSoak`, default 30 min and 2 h), or immediately with
`$cfmPromote`. Recommendation: ring 0 = one non-critical device per type plus the backup manager, ring 2 = primary
manager and core routers.

### 2.6 Secrets

Central secrets (admin passwords, wireless PSKs, vault password) are stored on the manager as disabled `/ppp secret`
entries named `cfm:<key>`. They do not appear in the export, but they are part of the encrypted backup. The manager
writes them directly into the device configuration via SSH; they never exist as a file. Device keys are created when
a device is adopted.

### 2.7 Overview

```text
          ┌───────────────────── cm1 (primary manager) ────────────────┐
 Admin ─▶ │ work/ ─$cfmRelease─▶ archive/vN + manifests    Vault       │ ─ssh-exec─▶ Git host
          │ meta/ (inventory, rings)  state/<device>/ (status, export)  │
          └───▲ SFTP pull (read-only)     │ push, secrets, collect ─────┘
              │                           ▼
        rtr1 · sw1 · ap1 …  (cfm-agent)          cm2 (backup manager, mirrors cm1)
```

### 2.8 Language and messages (DG1.7.2)

cfm comes in English and German. One language applies at a site: log messages, output and help of the commands
and the web interfaces (cfm editor, cfm monitor, cfm DNS) appear in the language the code was uploaded with.

* **Choosing the language:** take the release archive of the language (`cfm-<version>-en.tar.gz`) or, from a Git
  clone, `tools/upload-seed.sh --lang en|de`; without `--lang`, `CFM_LANG` applies, then the file `lang` in the
  overlay (`tools/new-site.py --lang` creates it). To switch: change the language, `upload-seed.sh` (without
  `--site`), `$cfmRelease`. The site data stay the same: their keys are English, names such as those of the zones
  are free.
* **Message IDs:** every message starts with an ID `cfm-XXXnnn` (area of three letters, number), the same in both
  languages, e.g. `cfm-APL033 Not enough space: 69608 KB free, 879930 KB needed`. Values for evaluation follow
  directly after a colon (`cfm-DNS010:allowed:…`). Filters in Graylog, Home Assistant or scripts build on the ID,
  not on the text: an ID keeps its meaning; if the meaning changes, there is a new ID. Feature modules have IDs
  starting with X (`cfm-XFB001`). All messages with their meaning: [messages.md](messages.md). Tables, help and web
  interfaces carry no ID.
* **Changing the code:** the code holds markers instead of texts (`{%APL033 free=$f req=$r%}`), `upload-seed.sh`
  inserts the texts while uploading. So do not copy a file from the Git tree directly into `cfm/work/`:
  `$cfmRelease` rejects it ("texts not inserted"). New texts go in with `tools/i18n.py`
  ([tools/README.md](../../tools/README.md#i18npy)).
* **Tools** on your computer answer in the language from `--lang`, otherwise `CFM_LANG`, otherwise `lang` in the
  overlay, otherwise that of the release archive, otherwise the locale. Since 0.9.1 all are translated (the lab scripts still name their checks in German); for `tools/i18n.py` and the build
  scripts under `tools/editor/` and `tools/wizard/` `--lang` is the target language, they answer in `CFM_LANG` or the locale. Tools that run as a single file on another host (NetBox script, `cfm-lease-pve.py`,
  `cfm-git-sync`, `cfm-lease.sh`, certificate and Home Assistant scripts) carry their texts in a generated block
  (`tools/i18n.py embed`); there `--lang` or `CFM_LANG` applies (also in their configuration file, NetBox:
  `"lang"` in `/etc/cfm-netbox.json`), otherwise the locale.

---

## 3. Planning

Before you deploy anything, settle these points:

| Question | Where to enter it |
|---|---|
| MGMT VLAN and subnet, IPs of the two managers (primary first) | `global.rsc`: `mgmtVlan`, `managers`; `vlans.rsc` |
| Who is gateway, DNS and NTP in the MGMT network? | router role (VRRP VIP `.gw`) or external gateway; `global.rsc`: `dns`, `ntp` |
| VLANs and their firewall zones, what may go where? | `vlans.rsc` (`zone`), `global.rsc` (`policy`) |
| Single router or VRRP? | the router's hostfile: `routerId` (omit = single router) |
| Where do you administer from? | `global.rsc`: `mgmtAccess`, `mgmtExtra` (see warning) |
| Admin users | `global.rsc`: `users`; passwords via `$cfmSecret` |
| SSIDs, VLANs of the SSIDs, channels | `wifi.rsc` |
| Which ports get which profile? | hostfiles |
| Uplinks over several cables, devices connected redundantly to two switches? | hostfile `bonds`, `mlag.rsc` |
| Which VLANs separate their clients from each other (IoT)? | `vlans.rsc`: `isolate`, `isolateAllow` |
| Ring per device, name per device | inventory |
| Git backup wanted? | `global.rsc`: `hook`; set up a Git host |
| Space for RouterOS packages (about 20 MB per architecture and version) | `global.rsc`: `pkgPath` (empty = the manager's flash) |

> **Warning about management access:** After the first apply, all devices allow SSH and Winbox only from the zones
> in `mgmtAccess` (default: `mgmt`) and from `mgmtExtra`. All other services (Telnet, FTP, WebFig, API) are off, MAC
> Winbox is only available in the MGMT VLAN. In addition, the minimal firewall on switches, APs and managers drops
> everything that does not come from these networks. Add your admin computer to `mgmtExtra` if it is not in the MGMT
> VLAN. Behind cfm routers, they also forward it into the MGMT VLAN (DR2.6), but not the rest of its zone's network.

**Conventions:**
* The subnet of a VLAN is `192.168.<VID>.0/24`, gateway `.1` (change with `gw`, own network with `net`).
* VRRP: real router IP `.250 + routerId`, VIP = gateway, priority `210 − 10 · routerId` (routerId 1 is the preferred
  master). A new master enables DHCP and WireGuard only after 5 s, if it is still master then (DR1.5); the backup
  disables them immediately and once more after 7 s if it is not master then (DR1.5.1).
* Interfaces are named `vlan<VID>` or `vrrp<VID>`, the bridge is named `bridge`.
* **VLAN 88 (`192.168.88.0/24`) is reserved for onboarding** and must not be used otherwise; it deliberately matches
  the factory IP `192.168.88.1` of new devices.

**Hardware and software:**
* RouterOS ≥ `rosMin` (7.22); tested in the CHR lab with 7.24.2, 7.24.5, 7.25rc1, 7.25rc2, 7.25 and 7.26beta1, on
  hardware since 7.23.1, now 7.25 (see [TEST-STATUS.md](TEST-STATUS.md)).
* Manager: any MikroTik with enough flash (the archive holds `archiveKeep` versions; RouterOS packages need about
  20 MB per architecture and version, on USB/NVMe via `pkgPath` if necessary) and with internet access for the
  package downloads (without internet: place the packages by hand, 8.6).
* The CAPsMAN can also transmit with its own radios (hostfile `capsmanRadios`, DW1.7); it does not need a separate
  device with the role `ap` for that.
* APs need the **new wifi stack** with `wifi-qcom` (ax) or `wifi-qcom-be` (Wi-Fi 7). The old `wireless` stack is not
  supported; APs with `wifi-qcom-ac` (hAP ac², cAP ac) do not take over an SSID's VLAN from the CAPsMAN – the role
  `ap` and `$cfmCheck` warn about this (TODO 23).

---

## 4. Data model

All files are RouterOS scripts with arrays. Tip: `$cfmRelease` finds syntax errors before anything is rolled out.

### 4.1 `global.rsc`

| Key | Meaning | Default |
|---|---|---|
| `mgmtVlan` | MGMT VLAN | `10` |
| `managers` | manager IPs, primary first (the devices' fallback order) | |
| `mgrPath` | base directory on the manager | `cfm` |
| `domain` | domain for DHCP and the DNS names of the routers (`<name>.<domain>`, DN1.1). Not `.local` – that belongs to mDNS (RFC 6762), unicast entries there disturb Bonjour/Avahi | `internal` (ICANN reservation for private networks) |
| `tz`, `ntp`, `dns` | time zone, NTP/DNS for non-routers (routers: `wan` in the hostfile) | |
| `syslog` | address of a syslog server, e.g. LibreNMS (8.12) or Graylog (8.15); empty = off. RouterOS itself does not accept syslog, the manager neither. If it is emptied, the next apply removes the action `cfmremote` and its entries | empty (`new-site.py`) |
| `syslogFormat` | format sent to the syslog server: `syslog` = RFC header with facility `daemon` and severity from the topic (LibreNMS sorts by it), `default` = RouterOS's own format (TODO 54). Time without time zone (`bsd-syslog`), the topic itself is not part of the message. Older RouterOS versions without `remote-log-format` keep their own format | `syslog` |
| `snmp` | read-only SNMPv3 for LibreNMS (8.12): `{"from"={"192.168.10.31"};"user"="librenms";"auth"="SHA256";"contact"=…;"location"=…}`. Without `from`, `/snmp` stays untouched | `{}` |
| `logMemory` | topics of the log rule `info` → RAM buffer (starts with `info`). The default leaves out `system,info`: otherwise configuration changes (for scripts including their source) and logins would push out half of the buffer after every framework update (DU3.2). `"info"` = RouterOS default, e.g. once a syslog server records everything; syslog (`syslog`) always gets everything | `info,!system` |
| `wifiDebug` | wireless debug log for measurements (DU3.5): `{"<device>"=<lines>}`, e.g. `{"cm1"=50000}` on the CAPsMAN – RAM buffer `cfmwdebug` (1000–100000 lines) with `wireless,debug`: logins, rejections by the access list, disconnects, 802.11v. Read it with `/log/print where buffer=cfmwdebug`. Replaces the manual entry of earlier measurements (a release leaves that one in place). Emptying and releasing switches it off, the role removes rule and buffer. `$cfmCheck`: name as in the inventory, a hint as long as it is on | `{}` (off) |
| `interval` / `reapply` / `watchdog` | agent cycle / daily full apply / rollback timeout (if the apply is still running: up to twice that, DG2.3.1) | `15m` / `1d` / `5m` |
| `mgrTick` | interval of the general manager tick (status, ring promotion, secret sync, updates, network map, hook, vault backup). Onboarding has its own fixed 1m tick, independent of it; the two lock each other out (DM2.2) | `10m` |
| `ringSoak` | soak time ring 0→1 and 1→2; `"manual"` = only via `$cfmPromote` | `{"30m";"2h"}` |
| `archiveKeep` | this many versions stay in the archive (plus all that rings or devices use) | `5` |
| `pkgPath` | storage for the RouterOS packages for `$cfmUpgrade`, empty = `<cfm>/pkg`; with small flash on USB/NVMe, e.g. `"usb1/cfm-pkg"` (about 20 MB per architecture and version) | empty |
| `mgmtAccess`, `mgmtExtra` | zones or networks with management access | `mgmt` / `{}` |
| `policy` | zone matrix: `from = targets` with zones, `wan` (internet), `*` (everything), `mtupdate` (only MikroTik's update servers), `allow:<list>` (only the targets of the list). **NAT only when marked:** `*wan` = masquerade, `wan@<address>` = fixed NAT address (with VRRP it moves with the master); also applies to `mtupdate` and `allow:…`. `wan` without a mark is routed, the upstream needs a route back. Zones without `*`/`wan`: DNS to external servers is redirected to the router | |
| `allow` | allow lists: `{"name"={"host.example.com";"203.0.113.10";"198.51.100.0/24"}}`; only certain ports with `":tcp/443,8883"` or `":udp/123"` on the entry (DP3.1), e.g. `"cloud.example.com:tcp/443"` – each port combination gets its own address list `cfm-allow-<list>-tcp443` with its own rule, entries without ports apply to all ports as before. **`"*.domain.example[:tcp/443]"`** (DR2.8): the domain including subdomains – not an address list entry but a static DNS entry (FWD, `match-subdomain`, `address-list`): every answer of the router's DNS to a client lands in the address list for its TTL plus 30 min. For devices whose cloud addresses change; the zone must use the router as DNS (DNS redirection exists for zones without internet), DoH clients bypass it. Allow rules for single devices only: `leases.rsc` `allow` (DR2.9); building a list: 8.18 | `{}` |
| `rosChannel`, `rosMin` | update channel and minimum version during onboarding | `stable`, `7.22` |
| `onboard` | `timeout` of an onboarding session, `mtHosts` (update servers) | `60m` |
| `users` | admin users → group | |
| `adminUser` | `disable` = disable the factory user `admin` as soon as a user from `users` is active on the device; `keep` = leave it alone | `disable` |
| `sshHostKeys` | `pin` = the SSH clients of devices and managers check host keys (RouterOS 7.25 and later, DS1.5.1, section 10): devices know the managers, managers all adopted devices, first contact via the onboarding VLAN. Recommended, but not yet tried on hardware in 1.0; becomes the default in a later release. Empty = no check (as before) | empty |
| `services` | active IP services with port (RouterOS names: `telnet`, `ftp`, `www`, `www-ssl`, `reverse-proxy`, `api`, `api-ssl`, `ssh`, `winbox` – **not** `http`/`https`), all others are disabled – including `reverse-proxy`, which RouterOS 7.2x enables from the factory on port 443 without address restriction. `$cfmCheck` reports unknown names and duplicate ports as errors | `ssh`, `winbox` |
| `tls` | certificates from a public CA for `www-ssl`/`api-ssl` (DS3.6, 8.20): `{"signer"="http://…:8080";"from"={"<signer IP>"};"services"={"www-ssl";"api-ssl"};"renew"=30}` – name per device `<name>.<domain>`; empty = off | `{}` |
| `capsmanApi` | read access via the RouterOS API on the CAPsMAN and on devices with `portSwitch`, e.g. for Home Assistant (DU2.1, DP1.4.1, 6.7): `{"from"={"192.168.10.50/32"};"user"="homeassistant";"ssl"="yes"}`, password `$cfmSecret key=user.<user>`; `"ssl"="yes"` = api-ssl only (`"sslPort"`, default 8729; certificate from `tls`, otherwise self-signed), `"plain"="yes"` additionally the API without TLS (`"port"`, 8728); without `ssl` only 8728 (DU2.1.1); empty or without `from` = off | `{"from"={};"ssl"="yes";"plain"="no"}` |
| `netbox` | comparison from within NetBox (DT2.3, 8.21): `{"from"={"192.168.10.60/32"}}` = address of the NetBox container; the primary manager gets the user `cfm-netbox` (only `ssh,read`, key from `authorized_keys.cfm-netbox`) and the script `cfm-netbox-run`; empty = off | `{}` |
| `lease` | leases from outside (DN1.3, 8.22): `{"from"={"192.168.10.70/32"};"rest"="no";"acme"="<acme-dns subdomain>"}`; the primary manager gets the user `cfm-lease` (`ssh,read`, key from `authorized_keys.cfm-lease`; `rest="yes"`: plus `api,rest-api` and `www-ssl` for `from`) and the script `cfm-lease`; empty = off | `{}` |
| `hook` | Git host (`host`, `user`; with `sshHostKeys` `pin` also `hostKey`: `"ssh-ed25519 AAAA…"`, e.g. from `ssh-keyscan -t ed25519 <host>`), empty = off | |
| `notify` | notifications (DU4.1, 8.9): `url` (HTTP POST with JSON, empty = off), `stale` (a device counts as silent), `licWarn` (lead time before a CHR license expires), `tlsWarn` (lead time before a certificate expires, DS3.6.1), optional `site` (name in the message, default: the manager's identity) | `{"url"="";"stale"="30m";"licWarn"="14d";"tlsWarn"="14d"}` |
| `ipv6` | IPv6 basics of the role `router` (DR5.1, 8.24): `prefix` = fixed prefix (`"2001:db8:5::/48"`, length 16–64; empty = via DHCPv6-PD, hostfile `wan.dhcp6`), `ula` = a /48 from `fd00::/8` for stable internal addresses and the DNS server in the RA. Enabled per VLAN (`vlans.rsc` `ipv6`) | `{"prefix"="";"ula"=""}` |

### 4.2 `vlans.rsc`

The key is the VLAN ID as a string.

| Field | Meaning |
|---|---|
| `name` | display name (ends up in the comment) |
| `zone` | firewall zone |
| `net`, `gw` | own subnet or host part of the gateway (default `192.168.<VID>.0/24`, `.1`) |
| `dhcp`, `lease`, `dns` | DHCP range as host parts (`"100-200"`), lease time, DNS for clients |
| `dhcpGw` | gateway of the DHCP clients as host part, if it should not be the router, e.g. the internet router in the same network (`"dhcpGw"=1`, DN1.2). The cfm routers stay reachable via `gw` (routes of the clients or of the internet router to the other VLANs) and remain DNS servers unless `dns` says otherwise. If the VLAN is also the routers' WAN (internet router in the LAN), they still accept DNS, DHCP and NTP from this network (DR3.1) |
| `ntp` | `"redirect"`: NTP (`udp/123`) from the VLAN to any destination other than the router ends up at the routers' NTP server – for devices with a hard-coded NTP server, e.g. OpenBeken (DN2.2). Another NTP server in the building is then unreachable from the VLAN |
| `asymRouting` | `"internet"` and/or networks, as a value or list (`{"internet";"192.168.99.0/24"}`): only on the WAN VLAN, if the internet router is in the same network. Hosts that use the VIP (`gw`) as gateway then reach the internet or private networks behind the internet router (e.g. its VPN to another site) – outbound via the routers without connection tracking, the reply comes directly from the internet router. A stopgap until there is a transfer network, off by default (8.13, DR3.2, DR3.2.1) |
| `limit`, `limitClient` | bandwidth `"download/upload"` from the clients' point of view, units `k`/`M`/`G` without decimals (`"1500k"` instead of `"1.5M"`). `limit` applies to the whole network, the clients share it equally; `limitClient` is the cap per client, with or without `limit`. For this the routers create a simple queue `vlan<VID>` (with `limitClient` also the PCQ types `cfm-pcq<VID>-down/-up`) and exclude the network from fasttrack. The limit applies to all routed traffic of the network, including traffic between zones (DR2.7) |
| `l3` | `"no"` = pure L2 VLAN without a router interface |
| `vrid` | VRRP ID (1–255), only needed with VRRP (`routerId`) for a VID above 255 – otherwise the VID is the VRRP ID. Such VLANs also need `net` (or `l3=no`). `$cfmCheck` reports a missing or invalid `vrid`, a duplicate VRRP ID (also against the VIDs up to 255) and `net` as errors (DR1.6) |
| `onboard` | `"yes"` marks the onboarding VLAN (exactly one) |
| `ipv6` | `"yes"`: IPv6 in the VLAN (DR5.1, 8.24) – router address `::1` from `ipv6.prefix` or DHCPv6-PD and from `ipv6.ula`, clients via SLAAC; subnet ID = VID as hex digits (VLAN 20 → `<prefix>:20::/64`). `"<1–4 hex digits>"` = own subnet ID, needed if the VID does not fit into the prefix (e.g. `/56`: at most `ff`). Not together with `isolate` |
| `isolate` | `"yes"`: clients of the VLAN reach only the gateway and broadcast, not each other – not even across different APs or switches (DP3.1). The client isolation of an SSID alone only separates clients on the same radio. The agent adds newly created wireless interfaces of the APs on every run (DP3.1.1) |
| `isolateAllow` | exceptions to the isolation: names from `leases.rsc` (of the same VLAN) or MAC addresses, e.g. `"zigbee-hub,drucker"`; these devices reach all clients and vice versa |

**Isolated VLANs (DP3.1).** Filtering happens at the ingress of every client port: pure access ports of the VLAN
(profile with only this VLAN untagged; they get `hw=no`, their traffic runs through the CPU, otherwise the bridge
filter would not see it in the switch chip) and the wireless interfaces of the SSIDs in this VLAN (client isolation
is switched on there as well, datapath with `interface-list=cfm-iso`). Allowed are broadcast (ARP, DHCP), frames to
the VRRP MAC and to the routers (the agent reports their bridge MACs, the manager writes them into the manifest), IP
from the own network to outside and to the router addresses, and the exceptions; multicast between clients is not
allowed, neither is IPv6 (cfm does not route IPv6 yet). What the clients may reach on the internet or in other zones
is still governed by `policy`. Hybrid ports with the isolated VLAN untagged are not isolated (`$cfmCheck` warns),
neither are PPSK groups whose isolation differs from their SSID. After replacing a router, make a release so that
its new MAC gets into the manifests. Open on hardware: whether the CAPsMAN passes the interface list on to the CAPs
(otherwise the role `ap` adds the wireless interfaces itself during the apply).

### 4.3 `profiles.rsc` – port profiles

In the hostfile as `"<port>"="<profile>[:<arg>]"`, for example `"ether5"="access:40"`.

| Profile | Effect |
|---|---|
| `trunk` | all VLANs tagged (including the onboarding VLAN for transport) |
| `trunk-ap` | only MGMT and the wireless zones tagged – for AP uplinks |
| `access:<vid>` | one VLAN untagged, edge port with BPDU guard |
| `vport:<vid>` | like `access`, but without edge and BPDU guard – for network cards of virtual machines |
| `hybrid:<vid>` | one VLAN untagged, all others tagged |
| `wan` | not in the bridge (WAN of a router) |
| `off` | not in the bridge and disabled |

Custom profiles: `tag` (`"*"`, zones, VIDs, `"!x"` excludes), `untag` (`"arg"` = argument), `edge`, `bridge`,
`disabled`.

A site's `profiles.rsc` replaces the one from the site template completely. If a profile is added to the site
template (e.g. `vport`), it is missing at the site until you add it there: in the cfm editor or in the overlay.
`tools/upload-seed.sh --site` lists the site template's profiles that are missing in the overlay ("Profile der
Vorlage fehlen in profiles.rsc des Overlays: …", only a hint). If a hostfile uses an unknown profile, `$cfmCheck`
reports an error that refers to this section.

### 4.4 `wifi.rsc`

* `ssids`: internal key → `ssid`, `vlan`, `bands` (`"2,5"`, with 6 GHz `"2,5,6"`); optionally `sec`, `ft`,
  `ftOverDs`, `pmf`, `isolation` as a deviation from `defaults`. The passphrase comes **only** from the vault:
  `$cfmSecret key=psk.<key> value=…`.
* `defaults`: default for all SSIDs – `sec`, `ft`, `ftOverDs`, `pmf`, `isolation`, plus `rrm` (802.11k) and `wnm`
  (802.11v) for the steering profiles (DW2.4, DW2.5).
* `master`: the SSID that carries the physical radio; all others become virtual APs.
* `channels`: channel pools per band; `radios`: optionally per AP and band a fixed channel (`{"ap1"={"5"="5180"}}`),
  a pool of its own just for this AP (`{"cm1"={"5"="5180,5200,5220,5240"}}`, RouterOS picks from it) or `"off"`
  (`{"ap2"={"5"="off"}}`: the band does not transmit on this AP – on the CAPsMAN a rule without provisioning,
  `action=none`, before the general one; on the AP the radio is disabled, also in fallback; for the CAPsMAN device's
  own radios the apply disables or re-enables the interface, DW3.7). Without an entry the CAPsMAN picks the channel
  anew from the pool under `channels` every time an AP reconnects; the entry also applies to the APs' local fallback
  (DW1.6). `$cfmCheck` checks frequencies against the band and warns if all bands of an AP are `off` or if a pin/pool
  covers a fixed Zigbee/Thread channel.
  **Width per AP** (DW3.8): pin or list with `/20`, `/40`, `/80` or `/160` – e.g.
  `"radios"={"cm1"={"5"="5500/80"};"ap1"={"5"="5180/80"};"ap2"={"5"="5660/40"}}`; without it, `width` from
  `channels` applies. A pin whose block reaches beyond 5725 MHz (80 MHz on 5660–5700 = 5650–5730) is an error, in a
  pool a warning. Three APs that hear each other do not get three separate blocks with 80 MHz (EU without weather
  radar: 36–48 and 100–112) – one of them with 40 MHz, e.g. 132+136 (`5660/40`). Different widths do not disturb
  roaming.
* `txPower`: optional transmit power per AP and band in dBm at the antenna connector (TODO 72, DW3.7), e.g.
  `"txPower"={"cm1"={"2"=14;"5"=17}}` – integers 1–30, without an entry the country limit. Takes effect on the CAPsMAN
  (own master configuration `cfm-m<band>-<AP>`, applies to all SSIDs of the radio) and in local fallback.
  **`antenna-gain` in the configuration has no effect** (CRS418, level measurement 2026-11-16: level and displayed
  `tx-power` unchanged). Without `txPower`, RouterOS itself keeps `tx-power` + built-in antenna gain
  (`min-antenna-gain` of the radio, hAP ax³ 6 dB, hAP be³ 8 dB on 5 GHz) below the limit – so `monitor` shows the
  power at the connector, not the EIRP (hardware 2026-11-19: hAP ax³ 8 dBm on 5745 = 14 EIRP, 24 dBm on 5500 =
  30 EIRP). With external antennas, keep to the EIRP limit yourself: `txPower` ≤ limit − antenna gain + cable loss
  (limits in Germany: 20 dBm on 2.4 GHz, 23 dBm on 5150–5350, 30 dBm on 5470–5725, 14 dBm on 5745–5825). Removing it
  takes `tx-power` out of the configuration again (log `cfm-WIF015 … tx-power removed`). A new value restarts the radio (clients
  briefly gone).
* `reselect`: time of the nightly channel reselection (`03:00` in the site template; empty = only at startup).
* `dfs` (DW3.10, 5 GHz only): the **longest allowed wait before transmitting** (CAC) on DFS channels – under
  `channels` → `"5"` for all APs, in the map `dfs` per AP as an exception (without band):
  `"no-cac"` (no DFS channels), `"1min-cac"` (DFS without weather radar 5600–5650, site template), `"10min-cac"`
  (all; this is how RouterOS behaves without a setting). Example: `"dfs"={"cm1"="10min-cac";"ap2"="no-cac"}` – the
  CAPsMAN transmits without fallback and only waits at startup, ap2 stays entirely without DFS. The value also
  applies to pins and lists from `radios` (channel object `cfm-5g-<AP>`). `$cfmCheck`: error for a pin that `dfs`
  excludes (in a list a warning: RouterOS skips the channel), warning for `10min-cac` on APs with fallback (role
  `ap`: up to 10 min without 5 GHz after every reprovisioning and in fallback). The former `skipDfs` no longer
  exists (cfm ignores the key): `10min-cac` → `dfs` `1min-cac`, `all` → `no-cac`, `disabled` → `10min-cac`.
* **Choose the 5 GHz pool deliberately** (TODO 87): with `country=Germany` a radio transmits on 5745–5825 MHz with only
  14 dBm, on 5180–5240 with 23 dBm and in the DFS range 5470–5725 with up to 30 dBm EIRP (level measurement
  2026-11-16: −70 → −51 dBm at the neighboring AP after switching from 5745 to DFS). From a mixed pool, RouterOS twice
  chose the upper range. The site template therefore uses three 80 MHz blocks: 5180–5240, DFS 5260–5320 (23 dBm,
  since 2026-12-01, DW3.9.3) and DFS 5500–5560 (30 dBm). `dfs="1min-cac"` leaves out the weather radar. **DFS has a
  cost:** after every start of a radio on a DFS channel, 5 GHz is silent for at least 60 s (CAC); on radar the
  channel changes – this also applies in an AP's local fallback. The variant without DFS is in the site template,
  commented out (no CAC, but only one 80 MHz block, all APs on the same channel). `$cfmCheck` points out DFS
  channels in pool or pins. Use 5745–5825 only where the range is sufficient or an AP is meant to transmit quietly.
* 6 GHz: channel entry `"6"` with `band="6ghz-ax"` and the security of the band, e.g.
  `"sec"="wpa3-psk";"pmf"="required"` (6 GHz does not allow WPA2, `$cfmCheck` reports it). Such settings in the
  channel entry (`sec`, `ft`, `ftOverDs`, `pmf`) apply to all SSIDs on the band and result in a profile of their own,
  `cfm-<key>-6g`, with the same passphrase (DW2.3). The `master` SSID transmits on all bands from `channels`, other
  SSIDs only according to `bands` (e.g. `"2,5,6"`).
* `be` (DW3.11): Wi-Fi 7 (802.11be) per AP and band, e.g. `"be"={"ap1"="5,6"}` for a hAP be³. Without an entry every
  AP transmits with `band` from `channels` (usually `…-ax`), a Wi-Fi 7 AP too – then without 802.11be and without real
  MLO. With an entry, the AP gets a channel object of its own on these bands (`cfm-<band>g-<AP>`,
  `band=<band>ghz-be`) and a rule of its own with `supported-bands=<band>ghz-be`; be is backward compatible
  (a/n/ac/ax). An AP without a be radio does not match this rule and gets the normal one (ax). Afterwards reprovision
  existing CAP radios with `cfm-reprov-all` (6.8). Better keep 2.4 GHz with WPA2 SSIDs (IoT, PPSK) on ax until this
  has been tested. `$cfmCheck`: error if the band is not in `channels` or the value is not text, warning for a band
  that is `off` or an AP without a role.
* `mlo`: Wi-Fi 7 multi-link, default `"disabled"` (DW2.3). Up to RouterOS 7.24 an MLD did not offer FT, so clients
  in an FT group avoided the AP (7.25: "add fast transition support for MLD devices", still to be verified on
  hardware, TODO 48). In addition there is only one `mld-datapath` per CAP (`cfm-mld`, VLAN of the `master` SSID,
  DW1.4) – SSIDs in other VLANs must never join the MLD. **Per SSID** (DW2.3.1): `"mlo"="enabled"` or `"disabled"`
  in the entry under `ssids`, e.g. `"main"={"ssid"="Demo";"vlan"=20;"bands"="2,5,6";"mlo"="enabled"}`; without it
  the global `mlo` applies (`master` = only the master SSID, `all`/`auto` = all). Per provisioning rule, RouterOS
  can put either only the master SSID (`multi-link-mode=master`) or all SSIDs of the rule (`all`) into the MLD;
  `$cfmCheck` reports an error if another SSID has MLO without the master SSID, is in a different VLAN, or if only
  some SSIDs on a band have MLO, and a hint as soon as MLO is on. After switching, run `cfm-reprov-all` on the
  CAPsMAN (reprovision all radios, 6.8; `cfm-reprov` does not see `multi-link-mode`). For a test: start with only
  the master SSID. Real MLO needs `be` on the Wi-Fi 7 APs.
  The CAPsMAN's own radios (`capsmanRadios`) stay without MLO for now (DW2.3.2): with MLO they were attached to the
  disabled factory MLD and stayed off; with the MLD enabled as a bridge port they run, but no data reaches the client
  (hardware 2026-12-04, TODO 48).
* Interface names on the CAPsMAN: `<identity>-2g` or `<identity>-5g` (provisioning `name-format`, DU2.1) instead of
  `cap-wifiN`; assigned anew only at the next provisioning of a radio (`cfm-reprov`, see 6.8, or
  `/interface/wifi/radio/provision [find where !local]` on the CAPsMAN, all APs gone for ~3 s). Only the CAPs'
  radios: `[find]` would also hit the CAPsMAN's own radios (flag `L`), and the rules without `identity-regexp` would
  switch them on as APs. The MLD of a Wi-Fi 7 CAP is then named `mld-<identity>-2g` (only with MLO); radios without a
  matching rule (band not in `channels`) keep `cap-wifiN`.
* `steer`: steering per band (RouterOS ≥ 7.21, DW2.4), e.g.
  `"steer"={"2"={"threshold"=-78;"after"="10s";"kick"="5m"};"5"={"threshold"=-75;"after"="10s"}}`.
  If a client stays below `threshold` (dBm) for longer than `after`, the AP suggests the neighboring APs of the same
  SSID via 802.11v (`count` suggestions every `period`, default 3 every 30 s); `kick` disconnects it if it still
  stays afterwards (omit = never disconnect). RouterOS does not check whether another AP hears it better – determine
  the thresholds on site and switch steering on cautiously at first (without `kick`).
  **`kick` does not disconnect clients with FT** (finding 2026-10-18/22, 7.24.5), and some clients ignore the
  suggestions. For these there is the **disconnect threshold** per band (DW2.5): `drop` (dBm), plus `join` and `hold`,
  e.g. `"6"={"threshold"=-72;"after"="5s";"drop"=-74;"join"=-68;"hold"="30s"}`. The AP rejects a login below `join`
  (default: same as `drop`); if a connected client stays below `drop` for longer than `hold` (default 0 s), the AP
  disconnects it – hard, without a suggestion, also after a switch via FT; the client is then gone for a few
  seconds. Set `join` a few dB above `drop`, otherwise a client at the edge flips between being disconnected and
  logging in again (`$cfmCheck` points this out). Technically: two access list rules per band for the interface
  list `cfm-wifi-<band>g`, into which RouterOS itself enters the interfaces via a datapath of their own per band
  (`cfm-<SSID>-<band>g`) – also after reprovisioning. SSIDs in an isolated VLAN (DP3.1) are excluded. **Every change
  to `join`/`drop`/`hold` disconnects all clients of the band once during the apply** (RouterOS re-checks all
  connections on every change to the access list; a phone was gone for up to 31 s afterwards) – change values in
  one go.
* `minSignal`: minimum signal at login (dBm), e.g. `-82`. The AP rejects weaker clients (access list).
  **Only applies on bands without a disconnect threshold**: the rules of `drop`/`join` come first and cover every
  signal – there `join` decides (hardware 2026-11-19: 2.4 GHz with `join` −88 accepted logins down to −88,
  `minSignal` −80 only took effect on 5 GHz). For SSIDs in isolated VLANs (without a disconnect threshold),
  `minSignal` applies on all bands. `$cfmCheck` mentions this as a hint. Be careful in edge areas without a second
  AP. It never disconnects a running connection, even if the signal drops afterwards (the access list only keeps
  checking connections accepted by a rule – that is what the disconnect threshold above is for). On 2026-10-18 a
  client switched via FT at -83 dBm despite a threshold of -80; the rejection of the disconnect threshold, on the
  other hand, also worked for FT switches on 2026-10-23 (cause of the difference unknown).
* `others`: other radio networks in the 2.4 GHz band (Zigbee, Thread, Milight, Bluetooth) for the channel proposal
  of `$cfmWifiScan` (DW3.5), e.g. `"others"={"zha"={"type"="zigbee";"ch"=25;"near"="ap1"}}`. Only affects the
  proposal and the check, not the devices; types and weights in 8.7.
  Optional `"energy"={"11"=-82;"12"=-75}`: energy per channel measured at the coordinator (DW3.5.1, 8.7).
* `fallback="yes"` on another SSID (e.g. guest): it keeps transmitting in the APs' local fallback as well (DW1.12).
  The `master` SSID always does (DW1.6). For this the role `ap` creates a local virtual AP of its own per radio,
  `fb-<key>-<radio>` (comment `cfm:wfb:…`), normally disabled. The script `cfm-fallback` (every 10 s) enables it if
  the AP has had no CAPsMAN for ~20 s and disables it again as soon as it is connected – in the log "kein CAPsMAN
  seit ~20 s - lokale Fallback-SSIDs an: …" or "CAPsMAN wieder verbunden - lokale Fallback-SSIDs aus: …". In
  fallback, the channel from pool or pin applies; on a DFS channel 5 GHz is then silent for at least 60 s (CAC). A
  switchable SSID (`switch`) transmits in fallback regardless of the switch (`$cfmCheck` warns). The earlier
  solution via `slaves-static` (DW1.8) did not hold: RouterOS takes the CAPsMAN's virtual APs out of service in
  fallback. cfm therefore disables `slaves-static` (once, briefly disconnects every AP) and then cleans up the
  static virtual APs left over from it (log `cfm-WIF043 static virtual AP … removed`; your own ones made by hand stay
  if their comment starts with `cfm`, e.g. `cfm-override`). Passed on hardware 2026-11-18 (TEST-STATUS); fallback
  test: troubleshooting, chapter 15. Isolated VLANs (DP3.1): `cfm-fallback` adds the wireless interfaces of
  isolated VLANs to `cfm-iso` on every cycle – the `fb-…` in fallback and the slaves that the CAP creates anew after
  reconnecting (on the DFS radio only after the CAC), log `cfm-XFB003 … added to cfm-iso (cfm-fallback)` (DW1.12.2).
* `switch="off"|"on"` on another SSID: switchable by script, the value is the initial state (DW4.1, see 6.8); plus
  optionally `autoOff` (e.g. `"50h"`): this long after being switched on, the CAPsMAN switches it off again by
  itself. The SSID's key may only contain lowercase letters and digits. Switchable SSIDs are always in the
  provisioning rules, even when switched off (their fixed interfaces are switched, DW4.2), and always after the fixed
  SSIDs: this way the virtual interfaces of the others keep their numbers (Home Assistant, monitoring).
* `ppsk`: several passphrases with a VLAN of their own per SSID, e.g.
  `"ppsk"={"iot"={"kameras"={"vlan"=31;"isolation"="yes"}}}` (optionally `expires`). Only works with
  `sec="wpa2-psk"`, the VLAN assignment only on wifi-qcom APs (RouterOS ≥ 7.17). Passphrase:
  `$cfmSecret key=ppsk.iot.kameras value=…` (before or after the release: if an apply creates a new entry, it
  requests the secret push – until then, for at most one manager tick, a random value applies). The SSID's normal
  passphrase (`psk.<ssid>`) keeps working and leads into the SSID's VLAN: cfm puts it into the group as an entry of
  its own, because otherwise RouterOS ignores the profile's passphrase with PPSK (DW2.2.1). If an SSID should accept
  **only** PPSK passphrases: `"ppskOnly"="yes"` on the SSID (not on the master SSID; `psk.<ssid>` is then not
  needed).
  Caution: changing or removing a PPSK passphrase disconnects the clients that use it.

### 4.5 `wireguard.rsc`

Remote admin access on the router (see 8.8), peers count as zone `mgmt`; site-to-site links and DynDNS (8.17).

* `listenPort`: the router's UDP port (open on the WAN interface, source not restricted).
* `net`: own subnet for the router (host `.1`) and the peers; must not overlap with a VLAN from `vlans.rsc`
  (`$cfmCheck` checks this) – this way RouterOS automatically creates the route for the whole subnet via the
  WireGuard interface, without proxy ARP tricks.
* `peers`: key = name; `pubkey` = the peer's public key; `addr` = host part of the tunnel IP in `net`. Empty
  `peers={}` = the WireGuard interface stays off. All routers have the same private key from the vault (`wg.admin`,
  DR4.2); it is not in the data.
* **`sites`** (DR4.3, optional): per remote site `"<name>"={"pubkey"=…;"endpoint"="<name>:<port>";"port"=13232;
  "nets"={…};"domain"="…";"dns"="…"}`. The site becomes a **zone** with this name (interface `wg-site-<name>`), allow
  rules are in `policy` as for any zone. `pubkey` = `wgsitepub` of the other side (`$cfmShow` there); `endpoint` =
  its public name/address including port (if missing, this site waits for the other side to set up the tunnel);
  `port` = own UDP port for this tunnel (default 13232, unique per site; forward it on the internet router to the
  VIP of the WAN VLAN); `nets` = networks of the site (routes, `allowed-address`); `domain`/`dns` = its DNS names
  including subdomains go to its resolver through the tunnel. All routers have the same key `wg.site` (vault,
  created with the first release with `sites`).
* **`self`** (DR4.4, optional): `"name"` (short name of the site) and `"ddns"` = `{"type"="dyndns2";"url"=
  "https://update.dedyn.io/nic/update";"name"="s1.example";"ipUrl"=…;"interval"="5m"}`. `type` `dyndns2` = the
  provider's update URL (hostname/myip, HTTP basic; credentials `$cfmSecret key=ddns.auth value="user:password"`),
  `cloud` = MikroTik cloud (`<SN>.sn.mynetname.net` per device), `api` = planned (TODO 80). `ipUrl` returns the own
  public address as text (default `https://api.ipify.org`), `interval` is the check interval (default `5m`); an update
  is sent only for a new address, otherwise once a day. With VRRP only the master of the WAN VLAN updates.

### 4.6 `leases.rsc`

Static DHCP leases per VLAN (DN1.1), effective on devices with the role `router` in VLANs with `dhcp` (with VRRP on
all routers; the DHCP server only runs on the master):

```
:global cfmLeases {
  "30"={"drucker"={"mac"="02:00:00:00:00:30";"ip"=20};"kamera-hof"={"mac"="02:00:00:00:00:31";"ip"=21}}
}
```

* `ip` is the host part in the VLAN's network (like `gw`/`dhcp` in `vlans.rsc`), here `.20`.
* The name is the lease's comment (`cfm:lease:<VID>:<name>`) and the DNS name `<name>.<domain>` on the routers. The
  routers also hold the names of all adopted devices with their MGMT address (`sw1.<domain>`).
* `$cfmCheck` checks: VLAN exists (warning without DHCP), name made of letters, digits and `-`, unique across all
  VLANs (it is a DNS name) and not a device name, MAC valid and unique per VLAN, address in the network, unique and
  not the gateway's (warning for .251–.254, where the VRRP routers' own addresses are).
* Moving a device to another VLAN: the MAC may appear in several VLANs. If the old address should stay reserved
  until the move, the old entry gets a name of its own (e.g. `drucker-alt`) and is removed after the move. The apply
  takes over a renamed lease (same MAC and address) under the new name; it stays in place.
* The MAC may be written in lowercase; the role writes it in uppercase like RouterOS.
* **`"wifi"="yes"`** (DW2.6): the device ends up on wireless in the VLAN of this lease on every SSID, e.g. a company
  laptop on the main SSID in the guest VLAN: `"40"={"firma-laptop"={"mac"="…";"ip"=30;"wifi"="yes"}}`. For this the
  CAPsMAN (and the APs' local fallback) creates entries per MAC with `vlan-id` at the top of the access list, with the
  same signal limits as for everyone (`minSignal`, disconnect threshold per band). The MAC must be fixed: many
  devices use a random one per SSID, which stays the same per network on Windows and usually on Android/iOS too (can
  be switched off per network). `$cfmCheck` points out locally administered MACs, requires `yes`/`no`, only one VLAN
  with `wifi` per MAC, and warns if the VLAN is not in `trunk-ap`. It has no effect on cable (TODO 65).
* **`"allow"={"*liste";"liste2"}`** (DR2.9): allow rules for this device only – forward rules with the lease's address
  **and** MAC for the targets of the lists from `global.rsc` `allow` (with ports as there), `*` = masquerade,
  `liste@address` = fixed NAT address (like `allow:` in the policy, DR2.3). The zone stays untouched; only effective
  in routed VLANs. Example: `"wr-pv"={"mac"="…";"ip"=50;"allow"={"*pv-cloud"}}` with
  `"pv-cloud"={"*.sma.de:tcp/443"}` in `allow`.
* Without entries the file contains `:global cfmLeases ({})` – an empty `{}` would be a syntax error.
* Older releases without this file stay valid (the file is optional in the manifest).

### 4.7 `mlag.rsc`

MLAG pairs (DP2.2): two switches to which devices are connected via LACP over both. If one switch fails, the traffic
keeps flowing over the other.

```
:global cfmMlag {
  "core"={"nodes"="sw1,sw2";"primary"="sw1";"peer"="sfp-sfpplus3,sfp-sfpplus4";"stpPrio"="0x4000";
    "bonds"={"pve1"={"id"=11;"ports"="ether1";"profile"="trunk"};
             "nas"={"id"=12;"ports"={"sw1"="ether2";"sw2"="ether5"};"profile"="access:177"}}}
}
```

* `nodes`: the two nodes (inventory, **same ring**); `primary` gets `mlag-priority` 50.
* `peer`: ports of the direct connection between both nodes. cfm bundles them into the bond `peer-<pair>` (LACP),
  which carries all VLANs tagged and only accepts tagged frames.
* `bonds`: per dual-homed device a bond with the same `id` (mlag-id) on both nodes, profile as under `ports`. Ports
  given as text apply on both nodes, otherwise per node.
* optionally `stpPrio` (applies on both nodes instead of the hostfile), from RouterOS 7.25 `lacpFallback`
  (`mlag-lacp-fallback`) and `initDelay` (`mlag-init-delay`).
* The ports from `mlag.rsc` no longer belong in the hostfile. The other end (server, switch) needs an LACP bond over
  both links, for a cfm device in its hostfile under `bonds`.
* Requirements: RouterOS 7.22 or newer (MLAG on the bridge), no L3 hardware offloading (`base` disables it – a core
  that routes in the switch chip today routes in the CPU afterwards).
* Rollout: both nodes and the dual-homed cfm devices in the same release, preferably with `all=yes` in the
  maintenance window. An 802.3ad port without an LACP partner keeps forwarding, so the path to the manager does not
  break while only one side has been switched over (lab; to be confirmed on hardware).
* `$cfmCheck` checks ring, primary, unique mlag-ids, ports not also in the hostfile, equal STP priority and no
  `stp="none"`; `$cfmShow host=<node>` shows peer and MLAG bonds.
* Without pairs the file contains `:global cfmMlag ({})`. Older releases without the file stay valid.

### 4.8 `dns.rsc`

DNS of the routers (DN3.1, role `router` only): upstream servers, ad blocking, exceptions, forwarding per domain and
a query log per client. Without entries (`:global cfmDns ({})`) the previous behavior stays: the routers ask
`wan.dns` from the hostfile and only answer the names from DN1.1 themselves.

```
:global cfmDns {
  "servers"={"9.9.9.9";"149.112.112.112";"86.54.11.100";"86.54.11.200"};
  "cache"="64M";
  "adlists"={"https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts"};
  "allow"={"beispiel.de";"cdn.beispiel.com"};
  "forward"={"standort2.example"="192.168.20.2";"vpn.example"={"10.8.0.1";"10.8.0.2"}};
  "log"={"memory"=20000;"syslog"="no"};
  "self"={"zones"={"lan"};"deny"={"tracker.example"};"hours"=2};
  "records"={"iot-hub"="192.168.10.60";"nas"={"192.168.10.5";"fd00:10::5"};"wiki"="nas"}
}
```

* `servers`: upstream instead of `wan.dns`, in this order. Name resolution then no longer depends on the internet
  router or on a resolver in the building.
* `cache`: DNS cache (`k`/`M`/`G` or KiB as a number, RouterOS default 2 MB). The ad lists live in the cache, a good
  7 MB per 100,000 names (hardware: 79,315 names ≈ 5.7 MB). Without `cache` but with ad lists, `$cfmCheck` warns. If
  `cache` is dropped, the last value set stays in place.
* `adlists`: block lists in hosts format (`0.0.0.0 name`). The router answers blocked names with `0.0.0.0`; RouterOS
  reloads the lists every 4 hours and checks the certificate against its built-in store (`ssl-verify` stays at the
  default `yes`, no certificate of your own needed, lab 7.25). `http://` works, `$cfmCheck` warns.
* `allow`: exceptions – the domain **including subdomains** goes as a static `FWD` entry to the forwarder
  `cfm-upstream` (all upstreams, so a failure of the first one does not take the exception down with it). A list
  with exceptions needs `servers` or `wan.dns`.
* `forward`: domain including subdomains to another DNS server (address or list), e.g. the names of another site via
  a VPN. The server must accept queries from the routers.
* `log`: query log per client via the topic `dns` (without `packet`): `query from <client>: #<n> <name> <type>` and
  `done query: #<n> <name> <answer>` (blocked: only the name; for PTR the answer is shown there instead). `memory` =
  lines in the RAM buffer `cfmdns` (0 = off, nothing on disk; view with `/log/print where buffer=cfmdns`),
  `syslog="yes"` additionally sends the same lines to the syslog server from `global.rsc` (Graylog: a stream of its
  own with short retention, 8.15). Next to these you see `local query: #<n> <name> <type>` (queries of the router
  itself, e.g. ad list download, update check) and `[adlist] …` (loading the ad lists). With `packet` the log would
  be about ten times as long, hence not.
* Several routers with VRRP get the same settings; each one loads the ad lists itself.
* `$cfmCheck` checks addresses, size, URLs, domain names and the log switches and warns about unknown keys.
  `$cfmShow host=<router>` shows a summary. If the entries are missing, the next apply cleans up ad lists,
  forwarders, FWD entries and log rules.
* `self`: DNS self-service (DN3.2), see below.
* `records`: own entries (A, AAAA, CNAME, DN3.3), see below – also on devices with their own DNS server.
* Not included: DNSSEC validation in the router (choose an upstream that validates, e.g. Quad9), rules per client
  (RouterOS has none), statistics beyond the RAM log (use `syslog` for that).

**DNS self-service (`self`, DN3.2).** Clients see their own DNS queries and unblock a blocked domain themselves for a
few hours – without an additional service, everything on the router:

* `zones`: zones whose clients can reach WebFig/REST of their gateway (service `www`, on port 80 without an entry in
  `services`, in addition to the management networks; firewall `input` per zone). Without `zones` off.
* `user` (default `dns`): shared user of the group `cfm-dns` (`read,api,rest-api` – read only, no password change).
  Password via `$cfmSecret key=user.dns value=...`; the secret push sets it on the routers, until then the user is
  disabled.
* `name` and `addr` (only together, DN3.2.1): login via https at `<name>.<domain>`, `addr` is its address (e.g. the
  VIP). The name becomes the second name in the certificate of the routers (`tls`, `www-ssl` in `services`,
  `extra_names` at the signer); as soon as the certificate carries it, the zones get `www-ssl` instead of `www`.
* `hours` (default 2, 1–168): duration of an unblock. `deny`: domains (including subdomains) that can never be
  unblocked via self-service – only via `allow`.
* How it works: the client opens WebFig of its gateway (`http://<gateway>/`) and the bookmarklet `cfm` → cfm-DNS
  (`tools/editor/install.html`), logs in as `dns` and sees only the queries of its own IP: blocked names of the last
  minutes, most frequent queries, unblocks. "Request unblock" (the name can be shortened,
  e.g. to the main domain) writes the log entry `cfm-dnsreq: <domain> <IP>` via `/execute` and starts the script
  `cfm-dnsreq` (`dont-require-permissions`). It creates an `FWD` entry to `cfm-upstream` with the comment
  `dnsui:tmp:<expiry> <IP>`, effective immediately, and reports `ev=dnsreq` to `notify.url` (like DU4.1, plus
  `domain`, `client`, `result`, `until`). A scheduler (1 min) cleans up expired entries and catches up on missed
  requests.
* An admin (user with write permission) sees all clients in the bookmarklet and makes a temporary unblock permanent
  (`dnsui:perm`) or removes it. Permanent ones stay in place (garbage collection only touches `cfm:`); every apply
  warns until they are in `allow`.
* Several routers: the router forwards a temporary unblock to the other routers right away (DN3.2.1), so it is still
  active after a VRRP switch. A permanent one belongs into `allow`.
* Limits: an unblock applies to **all** clients. The visibility restriction only works in the browser – via REST the
  user could read the whole log. Without `name`/`addr` the login uses `http`, so unencrypted within the VLAN. Browsers with "DNS over HTTPS" bypass the router (then it sees
  nothing). The bookmarklet loads the whole log (RouterOS does not filter REST queries of the log), 20,000 lines
  ≈ 2 s on a CHR, 2.3 s on a hAP ax³ (hardware 2026-10-31, measured without REST); by default every 30 s, only while
  the tab is visible.
* If `self` is dropped, the next apply cleans up user, group, script, scheduler and the temporary entries.
* Everyday use, step-by-step setup: 8.14.

**Own entries (`records`, DN3.3).** Names that come neither from `leases.rsc` nor from the inventory – a server with a
fixed address, an alias, a name including subdomains – are listed here once instead of in every router's
`post.rsc`. cfm adds them on all routers and on every other device that answers DNS itself
(`/ip/dns allow-remote-requests=yes`, e.g. a cage from a `post.rsc`; there from the apply after switching it on).

```
"records"={
  "iot-hub"="192.168.10.60";                            # A
  "nas"={"192.168.10.5";"fd00:10::5"};                    # A and AAAA (list: one entry per value)
  "wiki"="nas";                                          # CNAME to nas.<domain>
  "dev.example"={"a"="192.168.10.7";"sub"="yes";"ttl"="1h"}  # long form
}
```

* The type follows from the value: IPv4 address → A, IPv6 address → AAAA, otherwise CNAME. A CNAME stands alone,
  without further entries of the same name.
* Names and CNAME targets without a dot get the domain from `global.rsc` (`iot-hub` → `iot-hub.<domain>`); with a
  dot they stay as they are.
* Long form: `a`, `aaaa`, `cname` (value or list), `sub="yes"` also applies to all subdomains (`match-subdomain`),
  `ttl` as a time (default `1d`).
* Blocking does not work: RouterOS does not accept `0.0.0.0` and `::` as an entry (`bad A data`), `$cfmCheck` reports
  them as an error. That is what `adlists` are for.
* RouterOS rejects duplicate entries (`entry already exists`). A name that `leases.rsc` or a device already provides
  is therefore an error in `$cfmCheck`, as is an entry of the same name in a `post.rsc`. **Moving from `post.rsc`:**
  delete the entry there in the same release that adds it to `records` – cfm takes over the existing object.
* If an entry is dropped or a device switches its DNS server off, the next apply removes it there.

### 4.9 `authorized_keys.<user>` (optional)

Personal admin SSH keys **per user** (DS3.3), one file per person: `authorized_keys.alice` only applies to the user
`alice` from `global.rsc` `users`. Format as in OpenSSH: one line per key, `<type> <base64> [comment]`, e.g.
`ssh-ed25519 AAAAC3... alice@laptop`. RouterOS only knows `ssh-ed25519`, `ssh-rsa` and `sk-ssh-ed25519@openssh.com`;
OpenSSH options before the type (`command=...`, `no-port-forwarding`, …) do not work; `#` lines and empty lines do
not count.

On **every** device the role `base` reconciles the keys of every user for whom a file exists:

* The file is the **complete desired state** of this user: `base` creates missing keys and removes all other keys of
  the user – including keys added by hand.
* **Revoking** a key: delete the line + `$cfmRelease`. **Revoking all keys of a person:** empty the file (leave only
  comments) + `$cfmRelease`.
* **Without a file, a user's keys stay untouched.** So deleting a file revokes nothing – empty it first, roll it out,
  then delete it.
* Comparison by **fingerprint**: every key is created and removed again immediately if the user already has it.
  There is never a moment without a key, and log/status only count real changes (`new: /user/ssh-keys alice …`,
  `removed: …`). If a key fails (e.g. a type RouterOS does not know), `base` removes nothing for this user and
  warns.
* In the dry run (`$cfmPlan`), RouterOS cannot compute a fingerprint without creating the key – there `base`
  compares approximately by comment (`Admin SSH keys alice: 1 new, 0 removed`).

The former shared file `authorized_keys` for all users (DS3.2) no longer applies; `tools/upload-seed.sh` does not
upload it and the manager does not read it. Switching over: move the keys per person to `authorized_keys.<user>`,
upload, delete the old file on the manager (`/file/remove cfm/work/authorized_keys`), then `$cfmRelease`. The keys
already on the devices stay in place (same fingerprint).

This is an **additional option**, not a replacement for the password: `$cfmSecret key=user.<name> value=…` keeps
applying independently. But: if a user has a key, RouterOS rejects **SSH** logins of this user with a password
(`/ip/ssh always-allow-password-login=no`, factory setting) – only Winbox and WebFig still work with the password.
Also not a replacement for the device keys of the role `manager` (`cfm`/`cfmd-<name>`) – those are machine
identities for push/pull; this is about human admins.

`$cfmCheck` checks the line format (type, Base64 part) and warns about a file for a user who is not in `users`.
`tools/upload-seed.sh` does not upload editor backups (`authorized_keys.alice~`).

### 4.10 `meta/inventory.rsc`

`"<name>"={"serial"=…;"role"=…;"ring"=0|1|2;"ip"=<MGMT IP>}`. `$cfmEnroll` and `$cfmRegister` maintain the file
themselves, but you can also edit it directly (takes effect immediately).

### 4.11 `hosts/<name>.rsc`

| Key | Meaning |
|---|---|
| `ports` | port → profile. If a release changes `pvid` or `frame-types` of a bridge port with `hw=yes`, the apply briefly disables and enables it afterwards so that the switch chip takes over the new state (DP1.5); on the port to the manager or gateway only a warning (`cfm-SYS019`) – then disable/enable it by hand |
| `portDefault` | profile for all Ethernet ports not listed |
| `bonds` | link bundles (DP2.1): `{"bond1"={"slaves"="sfp-sfpplus1,sfp-sfpplus2"}}`, optionally `"mode"` (`802.3ad` = LACP, default, or `active-backup` with `"primary"=<slave>`) and `"hash"` (default `layer-2-and-3`); LACP with `lacp-rate=1sec`. The bond's profile is under `ports` (`"bond1"="trunk"`); entries for the slaves under `ports`/`portDefault` do not apply. MLAG across two switches: `mlag.rsc` |
| `stpPrio` | RSTP priority of the bridge (e.g. `"0x4000"` for the core) |
| `portSwitch` | switchable port (DP1.4), e.g. a docking station: `{"dock"={"port"="ether5";"alt"="access:175";"button"="reset"}}`. Normally the profile from `ports`/`portDefault` applies; the scripts `cfm-port-dock-alt`, `-normal` and `-toggle` (terminal: `/system script run cfm-port-dock-toggle`) switch only this port within seconds, without a release, and then take the link down for 3 s (the device on the port gets a new address); every apply keeps the state (`<cfm>/port-dock.txt`). `button="mode"` or `"reset"`: the device's mode or reset button starts `-toggle` on a firm press – a normal press does nothing on the hAP be³ Media, a firm one not always either, and there is no feedback; to switch with feedback from Home Assistant: 6.9 (one entry per device; held during power-on, the reset button still resets). Change the button assignment by hand only together with `hold-time`, otherwise it has no effect (ROUTEROS-QUIRKS). In the alt state the port lacks the other VLANs – e.g. MGMT for the admin laptop on the dock (fallback: wireless/console). Removing: delete the entry, release |
| `stp` | `"none"` switches off RSTP on the bridge – for routers/managers in a VM with one network card per VLAN (see DP1.2). `$cfmCheck` then warns about two ports in the same VLAN or several trunks. |
| `igmp`, `dhcpSnoop` | role `switch` only: IGMP snooping, DHCP snooping (trunks = trusted) |
| `routerId` | role `router` only: 1–4, enables VRRP (smaller number = higher priority) |
| `wan` | role `router` only: `{"if"="vlan20";"gw"=…;"dns"=…}` or `{"if"="ether1";"dhcp"="yes"}`, optionally `"addr"` and `"ntp"` (the router's time source, text or list, DN2.1). Without `ntp`, `dns` also serves as NTP server, without both `0.pool.ntp.org`/`1.pool.ntp.org`; with `dhcp` the NTP server from the DHCP reply is added. IPv6 (DR5.1, 8.24): `"dhcp6"="yes"` gets a prefix via DHCPv6-PD from the upstream, `"gw6"` = IPv6 gateway for the route `2000::/3` (with a fixed prefix) |
| `links` | expected cabling for `$cfmLinks`: `{"ether1"="rtr1:ether2";"ether8"="-"}` (device:port, device only, or `-` for "nothing connected here") |
| `cpuVlans` | non-routers only: VLANs in which the bridge (CPU) stays tagged, e.g. `{165;175;177}` – for VLAN interfaces of your own from the `post.rsc`, or of an existing device that still routes itself (7.3). MGMT is always included |
| `gw`, `dns`, `ntp` | non-routers only: default route, DNS and NTP servers instead of the MGMT gateway or `dns`/`ntp` from `global.rsc` – for a device that is itself the MGMT gateway, or for an exit of its own (e.g. a NAT cage directly via the internet router). `ntp` also as a list. With an own `gw` and WireGuard peers, additionally the route into the WG network via the MGMT gateway (DR4.2) |
| `bridgeFrames` | `"admit-all"`: the bridge (CPU) keeps accepting untagged frames instead of only tagged ones – for an address directly on the bridge (VLAN 1) that should be kept |
| `location` | SNMP location of this device (sysLocation, e.g. `"Basement, rack 1"`), otherwise `snmp.location` from `global.rsc` |
| `capsmanRadios` | on the CAPsMAN only: `"yes"` provisions its own radios via its own CAPsMAN – the same SSIDs, pins (`radios` with the CAPsMAN's identity) and names as for the APs (DW1.7). Reprovisioned only when the wireless data changes (brief dropout of its own radios); setting `"no"` again or omitting it resets the radios. When the device restarts, RouterOS provisions its own radios again by itself, without the cfm agent (in the log before the agent's first SSH connection, DW1.7) – no difference to real CAPs. Client test and FT roaming to the CAPs passed (hAP be³ and CRS418, DW1.7) |

In the hostfile you may also override central data selectively, e.g.
`:global cfmVlans; :set ($cfmVlans->"119"->"l3") "no"`.

---

## 5. Roles

| Role | Configures |
|---|---|
| `base` (always) | identity; bridge with VLAN filtering; ports by profile; bridge VLAN table; MGMT VLAN, IP, route, DNS, NTP; IP services only from MGMT, `mgmtExtra` and the WireGuard subnet; SSH hardening; time zone, syslog (`syslogFormat`), read-only SNMPv3 for LibreNMS (`snmp`, DU4.3), RAM log without `system,info` (`logMemory`, DU3.2); admin users (disabled until the secret push); disabling the factory user `admin`; minimal firewall (non-routers) and IPv6 input firewall (all devices); neighbor discovery (LLDP) on all bridge ports; firmware auto-upgrade (if the RouterBOARD firmware does not match the RouterOS version, the agent flashes it and reboots once); personal admin SSH keys from `authorized_keys.<user>` (optional); bonds from the hostfile (DP2.1), MLAG from `mlag.rsc` (DP2.2); filters of isolated VLANs on the client ports (DP3.1); switchable ports (`portSwitch`, scripts `cfm-port-<name>-…`, DP1.4); certificate for `www-ssl`/`api-ssl` (`tls`, DS3.6, 8.20); read-only user for the API (`capsmanApi`, group `cfm-api`) on CAPsMAN, managers and devices with `portSwitch` (6.7, 6.10); agent |
| `switch` | IGMP snooping, DHCP snooping (trunks, bonds and MLAG peer = trusted; deliberately lean, `base` takes care of the ports) |
| `ap` | CAP of the CAPsMAN (address and name from the manifest, DW1.5); renews the CAPsMAN certificates after a move or with a foreign CAPsMAN; local fallback: every radio carries a copy of the `master` SSID (`capsman-or-local`, PSK via secret push, DW1.6); local datapaths `cfm-cap` (virtual APs), `cfm-<master>` (radios) and `cfm-mld` (MLO with Wi-Fi 7); wireless interfaces of isolated VLANs in the list `cfm-iso` (DP3.1); other SSIDs with `fallback="yes"` also in fallback (local virtual APs of their own, `fb-<key>-<radio>`, switched by the script `cfm-fallback` every 10 s, which also reconciles `cfm-iso` on every cycle, DW1.12/DW1.12.2); disables `slaves-static` and cleans up its leftovers (TODO 85); band off per AP (`radios` `"off"`, DW3.7); warning for `wifi-qcom-ac` |
| `capsman` | complete CAPsMAN configuration from `wifi.rsc` including PPSK, channel pools, pinning and channel reselection; service in the MGMT VLAN – enabled only once the PSK of the `master` SSID is set (DW1.5). Exactly one device; without one, the primary manager takes over; with hostfile `capsmanRadios="yes"` also its own radios (DW1.7); provisioning with fixed interfaces (DW4.2); switching scripts for SSIDs with `switch` (DW4.1, 6.8); scripts `cfm-reprov` (outdated CAPs) and `cfm-reprov-all` (all radios) for reprovisioning (DW4.3, DW4.3.1); Wi-Fi 7 per AP and band (`be`, DW3.11) and MLO per SSID (DW2.3.1; the CAPsMAN's own radios without it for now, DW2.3.2); wireless debug log (`wifiDebug`, DU3.5) |
| `router` | VLAN interfaces and addresses; VRRP (optional) with DHCP only on the master, the VRRP interfaces in the zone lists; zone lists; firewall as an ordered block with the chains `local-input`/`local-forward` for rules of your own (DNS, DHCP and NTP of the routers from all zones, with a WAN in a cfm VLAN also from its network, DR3.1); DNS (upstream, ad lists, exceptions, forwarding and query log from `dns.rsc`, DN3.1; self-service with user, script `cfm-dnsreq` and WebFig access from `self.zones`, DN3.2); NTP server for all zones (its own time from `wan`: `ntp`, otherwise `dns`, otherwise pool.ntp.org, DN2.1); NAT only for marked policy targets; `notrack` for traffic to the internet with `asymRouting` (DR3.2); allow lists (`allow`); static DHCP leases from `leases.rsc` and DNS names `<name>.<domain>` for leases and adopted devices (DN1.1); DNS redirection for zones without internet; address list of the update servers; on switches with L3 hardware offloading (CRS3xx/5xx) it disables routing in the switch chip (otherwise that would bypass the firewall, and VRRP would not work); WireGuard remote access for admins from `wireguard.rsc` (optional, 8.8) |
| `manager` | manager functions (scripts `cfm-mgr` and `cfm-mgr-<module>`, loaded after startup by `cfm-mgr-boot`, DM2.1.1); SFTP group of the devices; address and DHCP in the onboarding VLAN; CAPsMAN only as long as no device has the role `capsman`; schedulers `cfm-mgr-tick` (every `mgrTick`) and `cfm-mgr-onb-tick` (onboarding, every minute), which never work at the same time (DM2.2); on the primary, depending on `global.rsc`, the users `cfm-cert` (`tls`, script `cfm-cert-pull`, 8.20), `cfm-netbox` (`netbox`, script `cfm-netbox-run`, 8.21) and `cfm-lease` (`lease`, script `cfm-lease`, 8.22), and on the primary the fleet state in the script `cfm-fleet` (DU4.5, 6.10) |
| `manager-backup` | like `manager`, but without CAPsMAN; mirrors the primary, releases locked; the devices' SFTP users are prepared but locked (devices only pull from here after `$cfmPromoteManager`, DS2.5); until then it rejects SSH from device addresses with a TCP reset, so that a failure of the primary does not cause a `login failure` per agent run (list `cfm-bkssh`, DS2.5.1) |

Firewall rules of your own belong in the chain `local-input` on all devices, on routers additionally in
`local-forward`, for example via `hosts/<name>.post.rsc`. They take effect before the final drop.

---

## 6. Getting started

**On your admin computer** (Linux or macOS; the tools in `tools/` run there, not on the devices) you need:

| Software | for |
|---|---|
| bash | `upload-seed.sh`, `pull-site.sh` |
| OpenSSH (`ssh`, `sftp`) and an SSH key on the manager | upload and pull via batch SFTP, which cannot ask for a password (6.2) |
| Python 3, standard library only | `new-site.py` (6.1), `rsc-check.py`; `upload-seed.sh` uses it to pick the feature modules the site needs (`feature-module.py`, DG4.6) – without Python it uploads all of them |
| Git | getting and updating the repo |

No tool needs Python packages outside the standard library. Only optional tools have requirements of their own:
`wg-client-setup.sh` needs NetworkManager (`nmcli`, 8.8), the test lab needs QEMU (12). The devices and the manager
run only RouterOS. Details on every tool: [tools/README.md](../../tools/README.md).

### 6.1 Adapt the site template

Create your site data as a private overlay; Git ignores the directories `site/` and `site-*/`. The easiest way is the
**configuration wizard** (6.11): open `tools/wizard/site-wizard.html` in the browser, enter network, devices, cabling
and Wi-Fi, download the ZIP and unpack it in the root directory of the repo. It writes the whole site including host
files and an onboarding plan (`ONBOARDING.md`) that sums up sections 6.2 to 7.3 for your devices in the right order;
it needs no Python. Without the wizard, `tools/new-site.py`
creates the overlay from the example data, fills in manager name, uplink, admin user and management access, and also writes
a `STAND.md` and a `bootstrap-manager.rsc` with a filled-in header:

```bash
tools/new-site.py site --name cm1 --uplink ether1 --user <your-user> --mgmt-extra <admin-pc>/32
```

The supplied examples are a fictitious network (VLAN 10, 192.168.10.0/24), not a ready-made configuration: work
through the next steps in `STAND.md` (addresses, inventory, hostfiles, wireless). This keeps your data out of the
repo, and new versions of the framework are easy to take over. `STAND.md` then stays with the site: at the top the
current state, then a logbook (newest entries first), the next steps and open items; detailed analyses belong in a
`BEFUNDE.md` next to it. `tools/upload-seed.sh` uploads only the data from the overlay (`*.rsc`,
`authorized_keys.<user>`, `hosts/`, `meta/` …); notes like these or CSV lists of your own stay local. It uploads the
site data only during the first setup (`--seed-inventory`) or with `--site`; after that the manager holds them, and a
normal upload only brings new framework code (DT2.2, 8.1). The bootstrap file does not belong in `work/` (that is
distributed to the fleet) but in the root directory of the device – `--bootstrap <file>` takes it along in the same
call, without a path the `bootstrap-manager.rsc` from the overlay.

### 6.2 Primary manager

1. Connect the manager with one port to a trunk that carries the MGMT VLAN tagged.

   **Manager in a VM:** one network card per VLAN (`vport:<vid>`) and `stp="none"` in the hostfile (DP1.2). The reset
   in the bootstrap renumbers the cards – afterwards check the assignment by MAC address, not by order. The MGMT VLAN
   arrives untagged on such a card, but the bootstrap puts it tagged on the uplink: the manager is therefore only
   reachable via its MGMT IP after the first apply, until then via the host's console.
2. Upload the site template, the first time with the inventory:
   ```bash
   tools/upload-seed.sh admin@<current-manager-ip> --overlay site --seed-inventory
   ```
   After that the inventory lives on the manager (`$cfmRegister` and `$cfmEnroll` maintain it). Later uploads
   without `--seed-inventory` leave it untouched, so that real serial numbers and rings do not fall back to the local
   template; with `--seed-inventory` the script aborts as soon as the device holds real serial numbers (`--force`
   overwrites anyway). If the inventory does get lost, `$cfmEnroll name=<name> ip=<ip> role=<role> ring=<n>` fetches
   the serial number back from the device – otherwise the device no longer finds its manifest, which is stored under
   the serial number. Every file is transferred individually with up to three attempts; if one fails, the script
   aborts with a message. The script needs an SSH key (batch SFTP does not ask for a password).
3. Adjust the header in `bootstrap/bootstrap-manager.rsc` (`myname`, `ip` = `managers[0]`, `uplink`, `mv`, `gw`,
   `admin`, `role`), upload the file as `bootstrap-manager.rsc` to the root directory (or together with the seed: a
   copy in the overlay and `tools/upload-seed.sh … --bootstrap`) and run it in the terminal:
   ```
   /import bootstrap-manager.rsc
   ```
   With `clean="yes"` (default) the device first resets itself to an empty configuration, so that no leftovers of
   the factory or CAPs configuration remain, reboots and then runs the bootstrap by itself. The uploaded files,
   users, passwords and SSH keys are kept (`keep-users`); the SSH session drops. After the reboot the manager is
   reachable via its MGMT IP on the uplink; the bootstrap does the rest as user cfm once RouterOS is up. Progress is
   shown by `/log print where message~"^cfm-"`, at the end it says `cfm-BST025 Primary manager ready`. If the bootstrap
   fails, the reason is there (`cfm-BST023 Bootstrap failed: …`); after fixing it, import again with
   `clean="no"`. In `post` you can enter commands that run right after the reset, e.g. an additional access; an
   error in them only causes a warning in the log. On a device that is already a manager, the bootstrap refuses the
   reset; `clean="no"` builds on the existing configuration. The bootstrap sets up MGMT access and the manager key,
   creates release v1 and adopts the manager itself as a device. After a few minutes `$cfmStatus` reports it with v1.
4. **Manager with PoE input only on ether1** (e.g. hAP ax³): start it in CAPs mode (hold the reset button while
   plugging in the PoE cable until the LED stays lit after about 10 s). Then ether1 is reachable without a firewall,
   via DHCP from your network or with Winbox via the MAC address. Upload seed and bootstrap, leave `uplink "ether1"`
   and import; the reset removes the CAPs configuration again.

### 6.3 Set secrets

In the manager's terminal, load the commands with `/system script run cfm-mgr`. Then:

```
$cfmSecret key=user.netadmin value="…"      # for every user from global.rsc users
$cfmSecret key=psk.main value="…"        # for every SSID from wifi.rsc
$cfmSecret key=vaultpw value="…"         # password of the encrypted vault backup
$cfmSecret key=snmp.auth value="…"       # only with snmp in global.rsc: SNMPv3 passwords (at least 8 characters each)
$cfmSecret key=snmp.priv value="…"
```

Keep `vaultpw` separate and safe (password manager). Without it the vault backup is worthless in an emergency. The
manager distributes the secrets automatically as soon as a device reports "ok". A CAPsMAN triggered by `$cfmPush`
(including the push of a release) is then polled every 30 s (scheduler `cfm-mgr-follow`, at most 10 min): if the
apply creates a new master SSID, it switches the CAPsMAN off until its passphrase is there – the secret push then
follows right away, not only with the next manager tick. If the push switches the CAPsMAN back on and it has radios
of its own, the manager triggers a forced apply there, which provisions them with all SSIDs.

As soon as your user is active on a device, cfm disables the factory user `admin` there (`adminUser`). So work on
the manager with your own user: the role `manager` also stores the manager key for the users from `users`, so all
`$cfm…` commands work unchanged.

### 6.4 Order of the devices

1. **Router/core first.** It provides gateway, DNS and NTP in the MGMT network and the internet access for RouterOS
   updates during onboarding.
2. **Switches along the path**, so that the MGMT and onboarding VLANs arrive everywhere.
3. **Backup manager** (role e.g. `switch,manager-backup`), then check `managers` in `global.rsc` and release.
4. **CAPsMAN** (role `capsman`, e.g. `switch,capsman`) – preferably a device without a VM underneath; without one the
   primary manager takes over (6.6).
5. **APs.**

The onboarding plan of the wizard (6.11) follows this order and takes the cabling into account: a device never comes
before the device it is connected to.

### 6.5 Git backup (optional)

Instructions are in the header of `tools/git-host/cfm-git-sync`. In short: a Linux host with user `cfm`, a forced
command for the manager key, on the manager a read-only user `cfm-git` with the Git host's key, set `hook` in
`global.rsc` and add the host IP to `mgmtExtra`. Backed up are the working copy, metadata, archive, device exports
and the encrypted vault backup (`vault/*.bak`), on every release, rollback, onboarding and with new exports.

### 6.6 Move CAPsMAN to a device of its own

The CAPsMAN is a service of its own (role `capsman`, DW1.5), independent of the config manager. The APs learn from
their manifest (field `cm`) where it runs; if the role moves, they follow on their next run, renew their CAPsMAN
certificates and reconnect. They bridge the short interruption with their local copy of the `master` SSID (DW1.6).

1. All devices on a version with DW1.5/DW1.6 (release, all rings). Remove `caps-man-names` entries from
   `hosts/*.post.rsc`; they would override the names from the manifest.
2. Assign the role: `$cfmEnroll name=<device> ip=<mgmt-ip> role=<previous>,capsman`. This re-adopts the device with
   the new role (new device key, agent reinstalled, first run) and rebuilds the manifests of all devices – from then
   on they point to the new CAPsMAN. `$cfmCheck` rejects two CAPsMAN devices.
3. Let the new CAPsMAN apply first: `$cfmPush host=<device>`. It stays off until the passphrases are there – push
   them right away: `$cfmSecretPush host=<device>` (otherwise in the next tick).
4. Trigger the APs and the previous CAPsMAN: `$cfmPush host=<ap>` or `$cfmPush ring=…`. The old CAPsMAN switches
   itself off and cleans up its wireless profiles.
5. Check: on the new CAPsMAN `/interface/wifi/print` (dynamic interfaces `<AP>-2g`/`-5g` per AP, DU2.1; before the
   first provisioning `cap-wifiN`), on an AP `/interface/wifi/cap/print` (`current-caps-man-identity`).

If the CAPsMAN fails for a longer time, move it to another device the same way.

If the CAPsMAN device has radios of its own, they transmit too with `capsmanRadios="yes"` in its hostfile (DW1.7).
If the CAPsMAN moves, remove the switch from the old device's hostfile (resets its radios) and set it on the new one.

### 6.7 Clients per AP in Home Assistant (DU2.1)

The CAPsMAN's registration table shows all clients of all APs. For a monitoring host (e.g. Home Assistant) cfm opens
the RouterOS API there, read-only and only for that host's address (without Home Assistant: bookmarklet "cfm-Monitor",
8.10):

1. `global.rsc`: `"capsmanApi"={"from"={"<HA-ip>/32"};"user"="homeassistant";"ssl"="yes"}`, password into the
   vault: `$cfmSecret key=user.homeassistant value=…`, `$cfmRelease` (or let the rings run through). The CAPsMAN gets
   the service `api-ssl` (8729, only this address), the group `cfm-api` (`read,api,test`), the user and an allow rule
   in `local-input`; the secret push sets the password and enables the user.
   **Encryption (DU2.1.1):** with `"ssl"="yes"` the login runs over TLS. The certificate comes from `tls` (8.20) if
   `api-ssl` is listed under `services` there; otherwise every device creates a self-signed `cfm-api` (EC P-256,
   10 years, fingerprint in the log `cfm-SYS023` and under `/certificate print detail where name=cfm-api`). Without
   `ssl` (state before 1.0) cfm opens the API without TLS on 8728 as before – the password then crosses the network in
   clear text at login, `$cfmCheck` warns (`cfm-CHK246`). Transition: `"plain"="yes"` keeps 8728 open next to
   api-ssl until all HA accesses are switched over; the template sets `"plain"="no"`. Devices with `portSwitch` in their
   hostfile get the same, so that HA can switch the port (DP1.4.1, 6.9).
2. If HA is outside the MGMT VLAN, the role `router` opens the path from `capsmanApi.from` into the MGMT zone on the
   API port (firewall block; there only the CAPsMAN and devices with `portSwitch` open the API). A router without
   the role `router` (an existing device that still routes itself) needs the allow rule in its `post.rsc`:
   ```
   :global cfmG; :global cfmNet; :global cfmBlock
   :local capi ($cfmG->"capsmanApi")
   :local fl ({})
   :if ([:typeof $capi] = "array") do={
     :local port [:tostr ($capi->"port")]
     :if ([:len $port] = 0) do={ :set port "8728" }
     :if ([:tostr ($capi->"ssl")] = "yes") do={ :set port "8729"; :if ([:tostr ($capi->"plain")] = "yes") do={ :set port "8728,8729" } }
     :local mn ([$cfmNet [:tostr ($cfmG->"mgmtVlan")]]->"net")
     :foreach a in=($capi->"from") do={
       :set ($fl->[:len $fl]) ({"chain"="forward";"action"="accept";"protocol"="tcp";"src-address"=$a;"dst-address"=$mn;"dst-port"=$port}) }
   }
   $cfmBlock m="/ip/firewall/filter" k="capifwd" l=$fl
   ```
   A new rule block goes to the very top of `/ip/firewall/filter`, i.e. before your own blocking rules.
3. Set up the integration in HA: host = MGMT IP of the CAPsMAN, port 8729 with SSL (without `ssl`: 8728 without SSL),
   user/password as above. "Verify SSL certificate" only with a certificate from `tls` and the name `<name>.<domain>`
   as host; off with the self-signed `cfm-api`. If
   the CAPsMAN moves, change the address there (the allow rules move along by themselves).

### 6.8 Switch an SSID from Home Assistant (DW4.1, DW4.2)

A rarely used SSID (e.g. guest) costs airtime for its beacons on every channel. With `"switch"="off"` on the SSID in
`wifi.rsc` (optionally `"autoOff"="50h"`) the CAPsMAN gets:

* fixed wireless interfaces: the provisioning rules create the APs' interfaces as fixed ones
  (`action=create-enabled`, DW4.2; with `capsmanRadios` also those of its own radios), and the switchable SSID is
  always included. Unlike dynamic interfaces, fixed ones can be switched off and on individually;
* the scripts `cfm-ssid-<key>-on` and `cfm-ssid-<key>-off`: they switch only the SSID's interfaces on or off
  (configuration `cfm-<key>` or `cfm-<key>-<band>g`); the other SSIDs keep transmitting, nothing is reprovisioned.
  `dont-require-permissions` is set: the API user from 6.7 (group `read,api,test`) may start them without having
  write permission itself;
* the state in `<cfm>/ssid-<key>.txt` (`on <expiry>` or `off`). Every apply takes it over and enforces it on the
  interfaces (the dry run reports `SSID …: Interface … wuerde geschaltet`), so a release does not switch the SSID
  back; without the file the initial state from `switch` applies. The rules do not change when switching, so the
  next apply sees no change in them;
* the script `cfm-ssid-check` (scheduler every 10 min): it switches off after `autoOff`, enforces the state on the
  interfaces – including those of a newly adopted AP, which are created switched on; there a switched-off SSID
  transmits for up to 10 min – and keeps the variable `:global cfmSsid<key>` (`on`/`off`) for the console. It is of
  no use for HA: the API shows `/system/script/environment` only to users with `write` and `policy` (also with
  7.25rc1). Under 7.24.5 a script started via the API does not change it, then it only follows with the next
  `cfm-ssid-check`; from 7.25 the script sets it right away.

If `switch` is removed from an SSID, the next apply switches its interfaces on and deletes the state file.

**Reprovision the CAPs after a rule change (DW4.3):** if the configurations in the rules change (new SSID, split by
band, new pin), the CAPs' fixed interfaces keep the old ones until their radio is reprovisioned. The apply only
reprovisions the CAPsMAN's own radios. It detects outdated CAP radios and warns (`CAP radio … outdated`, in the dry
run as `WARNING`). Then, at a quiet time, run `/system/script/run cfm-reprov` on the CAPsMAN. The script
reprovisions the affected APs one after another (each about 3 s without wireless, 30 s apart) and then enforces the
switching state right away: newly provisioned fixed interfaces are created switched on, including those of a
switched-off SSID.

**Reprovision all (DW4.3.1):** some things the check does not see, above all switching MLO (`multi-link-mode` of the
rules; `cfm-reprov` then reports "no outdated CAPs"). For this use `/system/script/run cfm-reprov-all`: all
CAPs currently connected to the CAPsMAN, one after another as above, with `capsmanRadios` finally also its own
radios. In the log: `cfm-XRP005:<n> reprov-all: … CAPs … reprovisioned`.

In HA: **instructions in [home-assistant.md](home-assistant.md)**, a `command_line`
switch with the helper script `tools/home-assistant/cfm_ssid.py` (Python standard library only). It starts the
scripts via the API (`/system/script/run` with `number=cfm-ssid-guest-on`) and reads the state with the permissions
from 6.7 from the wireless interfaces (`on` as long as an interface with the SSID's configuration is enabled), the
expiry from the file, and on request the connected clients (registration table, host name and IP from the CAPsMAN's
DHCP leases). The buttons of the "Mikrotik Router" integration can switch too, but know no state. Every query is an
API login with two log lines on the CAPsMAN – do not set the polling interval below 5 min.
By hand on the CAPsMAN: `/system/script/run cfm-ssid-guest-on`.

**Switching over from the state before DW4.2:** the first release reprovisions the CAPsMAN's own radios (with
`capsmanRadios`; this device is without wireless for about 3 s). The APs keep their dynamic interfaces until the
first switching. That reprovisions their radios once (all APs gone for about 3 s, as previously with every
switching; the script then takes about 10 s); after that there are only fixed interfaces. In HA, use the helper
script from this version: the old one read the state from the provisioning rules and always reports `on` with
DW4.2. The new one also works with the state before DW4.2.

**Back to the state before DW4.2:** upload the previous framework version and release it, then on the CAPsMAN remove
the fixed interfaces and reprovision the radios (all APs gone for about 3 s; the third line only with
`capsmanRadios`):

```
/interface/wifi/remove [find where !dynamic and default-name="" and configuration~"^cfm-"]
/interface/wifi/radio/provision [find where !local]
/interface/wifi/radio/provision [find where local]
```

---

### 6.9 Switch a switchable port from Home Assistant (DP1.4.1)

A port with `portSwitch` (field in the hostfile) can be switched from HA, with feedback – the button on the device is
too unreliable for that (hAP be³ Media). It requires `capsmanApi` as in 6.7. After the release, the device with the
port opens the API for `capsmanApi.from` (user, group, allow rule as on the CAPsMAN); the secret push sets the
password (`$cfmSecretPush host=<device>` speeds this up). HA uses `tools/home-assistant/cfm_port.py` (instructions in
`home-assistant.md`, section 8): host = MGMT IP of the device, name from `portSwitch`. Every switch – also from the
button – is sent as message `ev` `port` to `notify.url`. If you remove `portSwitch`, the next apply cleans up API,
user and allow rule there again (except on the CAPsMAN).

### 6.10 Device state in Home Assistant (TODO 99)

In the manager tick, the primary manager writes the fleet state as JSON into the source of the script `cfm-fleet`
(which is never run), only when something changes: per device silent or reachable, ring, desired and actual version,
result of the last apply, RouterOS version, a newer version (`rosNew`, with `notify.url`) and the state of an
update, for a manager running as CHR the license; plus the open messages with the same states and keys as `notify`
(8.9), also without `notify.url`. With `capsmanApi`, cfm also creates the read-only user on the managers (primary
and backup, same allow rule for `capsmanApi.from`). HA reads the script with `tools/home-assistant/cfm_fleet.py`
(instructions in `home-assistant.md`, section 9) from all managers and takes the newest state. A script instead of a
file, because the API does not deliver files over 4 KB (ROUTEROS-QUIRKS). Only the primary writes it: if it fails,
`cfm_fleet.py` reports an error (sensor unavailable in HA), and the backup reports the failure as usual (`primary`,
8.9). The script replaces nothing: `$cfmStatus` and the messages stay as they are.

### 6.11 Configuration wizard: site and onboarding plan (DT2.10, DT2.11, DO2.3)

`tools/wizard/site-wizard.html` is a single HTML file that runs in the browser without network and without Python
(also from the unpacked release). The state stays stored in the browser; nothing leaves the computer. The steps:

1. **Start:** name of the site (`site-<name>`) and its language. Where the devices come from:
   * *Build from scratch* – everything in the dialog.
   * *Running device fleet* – on each device `/export terse file=<name>`, download the files and select them
     (several at once). Faster with SSH: one **bundle file** of all devices including neighbours in seconds,
     ```
     for d in 10.0.99.1 10.0.99.21 10.0.99.31; do echo "### cfm-device $d"; ssh admin@$d /export terse
       ssh admin@$d /ip/neighbor/print terse; done > gesamt.rsc
     ```
     (adjust MGMT addresses and user; the wizard splits the file at the separator lines, without them at the header
     line of `/export`). The wizard takes over identity, model, serial number, MGMT address, a profile per bridge
     port (`trunk` with tagged VLANs, `hybrid:<pvid>` with its own PVID, otherwise `access:<pvid>`) and the VLANs
     with their network; the device is then set to "existing". If at least two ports share a profile and no bridge
     port is without one, it suggests the most frequent one as `portDefault` and lists only the others. A VLAN
     interface named `mgmt`/`management` (any case) becomes the MGMT VLAN if the configured one is missing on the
     device. Found VLANs can be mapped to a VLAN of the template (LAN, GUEST …: ID and name stay, zone, DHCP and
     isolation come from the template, SSIDs and profiles then point to it). With the neighbours (LLDP/MNDP) it
     prefills uplink and peer as soon as a router or the manager is set – from there outwards, only for devices
     without a peer; port names from export and neighbours are offered in the port fields. A recognised profile at
     the uplink or at the port on the other side is kept as the uplink profile. A port that may have a switch behind
     it needs `vport:<vid>` instead of `access:<vid>` – the export does not show this, please change it by hand
     (7.3). If the primary manager is "existing", the plan takes it over **without reset**: `bootstrap-manager.rsc`
     with `clean="no"` and `apply="no"` (the bridge has to be named `bridge`), after the secrets `$cfmPlan`,
     `$cfmPush … force=yes` and `$cfmAudit` as for any existing device. If the manager is a router itself, it creates
     the MGMT VLAN instead of expecting it tagged.
   * *NetBox or saved session* – a `wizard.json` from earlier or the NetBox export: custom script *cfm-Export* in
     NetBox (`tools/netbox/README.md`) or `tools/netbox-export.py --netbox … --token-file … --site <slug> -o
     wizard.json`. Devices with `cfm_role`, port profiles, cables (as uplink and peer), VLANs and the MGMT network
     then come from NetBox; devices without `cfm_role` in front of the cfm devices become "outside of cfm".
2. **Network:** MGMT VLAN and network, gateway, your admin user, management access (`mgmtExtra`), VLANs with zone,
   DHCP range and isolation. The wizard adds MGMT and the onboarding VLAN 88 itself; `policy` and the profile
   `trunk-ap` name only the zones that exist in the site.
3. **Devices:** per device name, state, roles, ring, MGMT IP (button "Suggest"), model, serial number and the
   cabling: **uplink port** (towards the manager or the existing network), **connected to** (device or existing
   network) and the **port there**. From this come both ends of the cable in the host files (`trunk`, to a pure AP
   `trunk-ap`) and, between two cfm devices, `links` for `$cfmLinks`. An existing device keeps on its uplink the profile the other side
   delivers today ("uplink profile", e.g. `hybrid:20`). Routers get the WAN (port or `vlan<VID>`, DHCP or a fixed
   gateway); from two routers on the wizard assigns `routerId` 1, 2 … (VRRP), the MGMT IP is then `.250 + routerId`,
   for a single router the gateway. More ports as `port=profile`, plus `portDefault`. Peers that cfm does not manage
   (internet router, existing switch) you add as "outside of cfm".
4. **Wi-Fi:** country and SSIDs (the first one is the master SSID), per SSID VLAN, bands, isolation and "old
   devices" (WPA2 without FT and PMF, like the IoT SSID of the template). Channels and everything else come from the
   template.
5. **Extras:** syslog server, notification URL, SNMPv3 (server, user, location) and the list of further functions
   with their chapters here in the admin guide.
6. **Check and download:** errors with a jump to the step; without errors a preview of each file, "Download site as
   ZIP" and "Save wizard.json".

The ZIP contains `site-<name>/` with `global.rsc`, `vlans.rsc`, `wifi.rsc`, the other templates, `meta/inventory.rsc`,
`hosts/<device>.rsc`, `lang`, `bootstrap-manager.rsc`, `STAND.md`, `ONBOARDING.md` and `wizard.json`. The comments of
the example files are kept. **`ONBOARDING.md`** is the plan to tick off: preparation (check, path of the MGMT VLAN to
the manager, gateway, backup of existing devices), the primary manager (6.2), the secrets with all keys (6.3), then
the commands per device – `$cfmRegister` and `$cfmOnboard sw=<peer> port=<port>` for new devices, `manual=yes` as
long as cfm does not manage the peer (DO1.7), adoption with or without reset for existing devices (7.3). The order:
routers together with the devices on the way there first, then from the manager outwards, within one level switch,
backup manager, CAPsMAN, AP. If a new device sits between manager and existing network, the plan warns: it has to
pass the MGMT VLAN before the bootstrap of the manager.

With Python, `tools/new-site.py --from <site>/wizard.json --force` regenerates the site at any time – the same files
as the wizard (a test keeps both generators equal). Deliberately not in the wizard: bonds and MLAG, WireGuard, release
lists, leases and everything from section 8; add them to the site data after the onboarding as usual.

## 7. Adopting devices



### 7.1 Automatic: push into the factory configuration (recommended)

Requirement: routers and switches up to the target port have already been adopted (otherwise `manual=yes`, see the
end of this section).

1. **Register** with serial number and password from the label (devices without a label password: omit `pw`):
   ```
   $cfmRegister name=ap3 serial=HG1234567 role=ap ring=1 ip=192.168.10.33 pw="…"
   ```
   Also create `cfm/work/hosts/ap3.rsc` with the uplink port and run `$cfmRelease`.

   > **Tip:** Do not type the serial number; scan the **Data Matrix code** on the label with your phone and paste it.
   > Otherwise a swapped digit or letter is noticed only late: the key `mac.<serial number>` then does not match,
   > the framework creates no manifest for the device, and it stays silent without a configuration.
2. **Enable the port at the destination:**
   ```
   $cfmOnboard sw=sw1 port=ether5 name=ap3
   ```
3. **Plug in the device in factory state and power it on.** The manager's onboarding tick (every minute) does the
   rest: probe → check serial number → RouterOS update from the internet if needed → device-specific bootstrap with
   a reset to an empty configuration → enroll → first apply → port back to its profile. `$cfmOnboardStatus` shows the
   progress, `$cfmOnboardAbort` aborts.

Depending on the update this takes 5–15 minutes. Keep in mind:
* only **one** device at a time. Releasing during a session is fine: if the switch's apply resets the port, the
  onboarding tick switches it again within a minute as long as the factory device has to be reachable;
* **target port with a trunk profile** (`trunk`, `trunk-ap`): after the bootstrap the device talks MGMT tagged. A port
  with an access profile does not carry the MGMT VLAN, so the device would be unreachable afterwards; on top of that
  its BPDU guard already blocks a router's factory bridge (RSTP). `$cfmOnboard` checks the port on the switch and
  then refuses it ("does not carry MGMT VLAN … tagged");
* connect **routers** with factory configuration via a **LAN port**; `ether1` is the WAN with firewall there. If the
  router runs on `ether1` later (e.g. PoE input), add the LAN port as a trunk to the host file for the time being
  (`"ether2"="trunk"`), re-plug after onboarding and remove the entry again;
* **clock and update check:** the probe sets the device clock to the manager's date. Devices without a real-time
  clock (e.g. hEX S) start with an old date, and the update check then rejected the update server's certificate. If
  the check still fails (no internet in the onboarding VLAN, DNS), the log says so (`cfm-ONB100`); onboarding goes on
  with the installed version as long as it reaches `rosMin`. Older versions cannot do every part of the
  configuration (e.g. SNMP with SHA256 only from 7.25, 8.12) – update such a device later with `$cfmUpgrade`;
* **APs** in factory state must get an address via DHCP (CAPs mode) or have `192.168.88.1`;
* **devices with PoE input only on ether1** (e.g. hAP): their normal factory configuration makes ether1 the WAN port
  with firewall, and onboarding cannot work through it. Instead, start them in **CAPs mode**: hold the reset button,
  plug in the PoE cable and only let go when the LED stays lit after about 10 s (after about 5 s it flashes, that
  would be the normal reset). In CAPs mode ether1 is a management port with a DHCP client and no firewall; the
  manager finds the device via its DHCP lease in the onboarding VLAN, and the rest runs as usual. You can put a
  running device into this state with `/system reset-configuration caps-mode=yes`;
* **device-mode:** new devices from RouterOS 7.17 often come in mode `home`, which among other things locks
  `/tool/fetch` and the scheduler; without both the agent does not run. The probe reads the mode. If it locks
  something, the session waits in status `devmode` (message in the log and via `notify`, `$cfmOnboardStatus` lists
  the steps) and probes again every 2 minutes. Unlocking only works on the device: via WebFig or SSH (factory IP or
  lease in the onboarding VLAN, label password) `/system/device-mode/update mode=advanced`, then within 5 minutes
  **briefly press the mode or reset button** or **switch the power off and on again**. After that, onboarding
  continues by itself; on entering `devmode`, `onboard.timeout` starts over once (TODO 101, DO1.9). When adopting an
  existing device (7.3), `$cfmEnroll` aborts with the same hint;
* a fail-safe timer on the switch resets the port after `onboard.timeout` + 10 min at the latest;
* without `name=`, the manager searches among all registered devices not yet adopted; unknown serial numbers appear
  in `$cfmPending` and are approved with `$cfmApprove`.

**Switch at the target port not yet adopted** (e.g. the first device behind an existing switch, DO1.7): you switch
the port yourself, the manager does the rest as above.
```
$cfmOnboard manual=yes name=ap3 sw=core port=ether7     # sw/port only as a note
```
1. Before that, switch the port on the switch **by hand** into the onboarding VLAN: untagged, PVID = VID of the
   onboarding VLAN (the message names it), `frame-types=admit-all`.
2. Plug in the device; progress with `$cfmOnboardStatus` ("Sitzung manuell …").
3. After the end (success, error, timeout or `$cfmOnboardAbort`) the manager's log says "Port jetzt von Hand
   zurueck auf sein Profil stellen" (now set the port back to its profile by hand) – cfm never touches the port, and
   there is no fail-safe timer either.

**Several devices one after the other: queue** (TODO 114, DO2.4). The manager adopts registered devices in order and
only switches the next port once the previous device has reported "ok" with its first apply. So a device can hang off
a port of a switch that is itself adopted earlier in the same queue. Order and ports are in the wizard's onboarding
plan (`ONBOARDING.md`, 6.11) as soon as it has two such devices.
```
$cfmRegister name=sw2 serial=HG2345678 role=switch ring=1 ip=192.168.10.22 pw="…"
$cfmRegister name=ap3 serial=HG1234567 role=ap ring=1 ip=192.168.10.33 pw="…"
$cfmOnboardQueue add name=sw2 sw=sw1 port=sfp1
$cfmOnboardQueue add name=ap3 sw=sw2 port=ether5
$cfmOnboardQueue start
```
Plug in and power on the devices in factory state; they may be plugged in beforehand, their port only carries the
onboarding VLAN when it is their turn.
* `$cfmOnboardQueue` shows the list and the state (running, stopped, stopped after an error); `$cfmOnboardStatus`
  names the number of open devices.
* **With a list:** `$cfmOnboardQueue add file=<file>` reads a CSV uploaded to the manager beforehand (WebFig > Files
  or SFTP). Header line with column names in any order: `name`, `sw`, `port` (or `manual` with `yes`), optionally
  `serial`, `ip`, `role`, `ring`, `pw`; separator `;` or `,`, lines with `#` do not count. If a serial number is
  given, the manager registers the device as well (`$cfmRegister`). It checks all lines first: if one is wrong, it
  names it and adds nothing. If the file contains passwords, it deletes it afterwards. The wizard puts the list into
  the ZIP as `onboarding-queue.csv`; you add serial numbers and passwords:
```text
name;sw;port;serial;ip;role;ring;pw
sw2;sw1;sfp1;HG2345678;192.168.10.22;switch;1;…
ap3;sw2;ether5;HG1234567;192.168.10.33;ap;1;…
```
* `add` only accepts registered devices that are not adopted yet. With `manual=yes` (switch without cfm, see below)
  the session waits until you switch the port by hand – for a queue that should run on its own, better do those by
  hand before or after.
* `start` starts or resumes, `stop` stops after the running device, `skip` removes the first device (not during its
  session), `clear` empties the list.
* **An error, a timeout or `$cfmOnboardAbort`** stop the queue (log `cfm-ONB118`, `notify`), because the following
  devices often hang off the failed one. The same if starting a session already fails (peer not adopted yet, target
  port without MGMT tagged). Fix the cause, then `start` (the same device again) or `skip` and `start`.
* **Releases** during the queue are fine (see above). Each device gets the state that is the latest when its session
  starts.
* A session started by hand (`$cfmOnboard`) takes precedence; the queue continues after it ends.

### 7.2 Manual: bootstrap file

For special cases or if the onboarding VLAN is not available (yet):

1. `$cfmBootstrap` creates `cfm/cfm-bootstrap.rsc` (with the manager keys).
2. Copy the file to the device (Winbox → Files), adjust `ip` and `uplink` in the header, `/import cfm-bootstrap.rsc`.
3. On the manager: `$cfmEnroll name=sw3 ip=192.168.10.23 role=switch ring=1`.

The hostfile must list the uplink port with a trunk profile, otherwise the device loses its MGMT access on the first
apply (the watchdog then rolls back).

### 7.3 Adopt existing devices

First back up (`/export terse`, `/system/backup/save`) and build the hostfile from the real export – above all the
ports: uplinks with the profile the other side delivers today (e.g. `hybrid:<vid>`), ports behind which a switch may
be connected with `vport:<vid>` instead of `access:<vid>` (without BPDU guard, as before).
Switching to VLAN filtering is an intervention; preferably start with one device in ring 0.

**With reset** (nothing of your own needs to stay): device-specific bootstrap (`$cfmBootstrap name=<n>`) onto the
device, `/system/reset-configuration no-defaults=yes keep-users=yes skip-backup=yes
run-after-reset=<n>-bootstrap.rsc`, then `$cfmEnroll`. Move functions of your own (e.g. a NAT cage, allow rules) to
`hosts/<n>.post.rsc` beforehand, otherwise they are gone.

**Without reset** (scripts, services etc. should stay – cfm leaves objects without a cfm tag in place):

1. By hand on the device, what the bootstrap would otherwise do: user `cfm` (group `full`) with the manager key
   (content like `keys` in the bootstrap file), the MGMT VLAN interface `vlan<mgmtVlan>` on the bridge `bridge` and
   the MGMT address. The bridge must be named `bridge` (rename it beforehand). cfm takes over VLAN interfaces on it
   with other names (e.g. `GAST`) via the VLAN ID and renames them to `vlan<VID>`; addresses and DHCP stay attached
   (DP1.3); in the dry run, objects on such an interface still appear as "new".
   If several objects match the same search pattern – say two addresses on the MGMT interface –, tag the right one
   beforehand (`comment="cfm:ip:mgmt"`), otherwise the role takes over the first one it finds.
2. `$cfmEnroll name=<n> ip=<ip> role=<role> ring=<0-2> noapply=yes` – agent and key are installed, the agent
   scheduler stays off.
3. `$cfmPlan host=<n>` shows every change of the first apply. The objects from `hosts/<n>.post.rsc` are missing
   there (the dry run skips them).
4. Apply with `$cfmPush host=<n> force=yes`; the apply enables the scheduler. **Do not** run
   `/system script run cfm-agent` from an admin session: the download runs with the key of the calling user, which
   only `cfm` has ("no manager reachable").
5. `$cfmAudit host=<n>` shows what cfm does not manage: remove factory leftovers (`op=purge`), mark what should stay
   as override (`op=mark`) – above all **bridge VLAN entries with several VLAN IDs** (collision).

**Device still routes itself** (e.g. a core switch with L3 in the switch chip before the routers move): the role
`switch` is enough, the L3 objects stay unmanaged. So that the first apply does not damage them (DO2.1): in the
hostfile `cpuVlans` (the bridge stays tagged in the VLANs of its own VLAN interfaces), `gw`/`dns`/`ntp` (otherwise
route, DNS and NTP point to the device itself), possibly `bridgeFrames="admit-all"`; in the `post.rsc` allow rules
in `local-input` for the services the device provides for others (DHCP UDP 67, NTP 123, SNMP 161, DNS …) – otherwise
the input block of the role `base` drops everything except MGMT.

### 7.4 Device replacement and reset

* **Replacement:** register the new device under the same name (new serial number, new label password) and adopt it
  with `$cfmOnboard … name=<name>`, or manually via bootstrap and `$cfmEnroll`. The old serial number and its key
  are replaced.
* **Device that was reset:** simply run `$cfmOnboard … name=<name>` again. The label password stays stored in the
  vault for this.
* **AP removed:** take the device out of the inventory (its line in `meta/inventory.rsc`, or take the role `ap` away
  from it there), delete its host file and release – the host file alone is not enough, without it `$cfmCheck` only
  warns (`cfm-CHK155`). The next apply on the CAPsMAN then removes its fixed wireless interfaces (DW4.2, `<identity>-2g`,
  `<identity>-5g1` …): `cfm-WIF050` in the log, the dry run names them beforehand (`cfm-WIF049`). An AP that is only
  offline keeps its interfaces; as long as a CAP with this name is connected, they stay as well (DW4.2.1). With a
  manager older than this version the apply cleans up nothing – then by hand:
  `/interface/wifi/remove [find where !dynamic and name~"^<identity>-"]`. If the AP comes back: inventory line and host
  file back in, release, switch the AP on – its access to the manager (`cfmd-<name>`, key) stays when it is taken
  out, it fetches the release itself, and the CAPsMAN creates the fixed interfaces under the same names again when it
  connects. A `radios` entry in `wifi.rsc` may stay in between (`cfm-CHW026` is only a warning).
* **AP replaced** (same name): when provisioned, the replacement device gets the interfaces under the same name anew
  (DW4.3), nothing is left behind.

---

## 8. Day-to-day operations



### 8.1 Editing files

All commands run in the primary manager's terminal after `/system script run cfm-mgr`.
The manager holds the site data under `cfm/work/` (`global.rsc`, `vlans.rsc`, …, `hosts/`,
`authorized_keys.<user>`) (DT2.2). You edit them in one of these ways:
* **in the browser with the cfm editor** (DT3.1): open `tools/editor/install.html` once and drag the button "cfm"
  into the bookmarks bar (DT3.2). Then open WebFig of the manager, click "cfm", log in with a RouterOS user of the
  group full and choose "cfm editor" (the browser remembers the login until it is closed, also for cfm monitor and
  cfm-DNS). Pick the file on the left, edit, Ctrl+S (saves via REST, then checks the syntax; if the file was changed
  elsewhere in the meantime, it asks). If the open file changes on the manager, e.g. because `cfm-lease` enters a
  lease into `leases.rsc` (8.22), a yellow notice appears after at most 15 s with "Differences" (diff in
  the output pane), "Reload" (your own unsaved changes then appear as a diff in the output pane) and
  "Hide" (DT3.1.3). The buttons at the top: "Check" (`$cfmParseWork`, `$cfmCheck`), "Diff to
  release" (`$cfmDiff`), "Dry run" (`$cfmPlan host=`), "Release (Ring 0)" (`$cfmRelease`; a note with
  umlauts works; without a note it asks for one), "Promote" (`$cfmPromote`, ring selectable, with confirmation),
  "Status" (`$cfmStatus`), "Wireless sign" (A4 sign with QR code, SSID and passphrase from the vault –
  also for a PPSK entry; "Print / save as PDF" opens the print dialog, choose A4, no margins, 100 % there;
  DT3.4.1), "Channels" (`$cfmChannels`, channel and power per AP) and "Wireless scan" (DT3.5: band, all EU
  channels, last measurement or one AP; after the run, each proposal gets a button "Apply wide", which replaces only the scanned band per AP in `wifi.rsc` in the editor and leaves the old entry as a
  comment to go back to – it is saved only with Ctrl+S, 8.19). `lib/`, `roles/` and `web/` are shown read-only.
  Requirement: service `www` or `www-ssl` in `services`; the bookmarklet loads nothing from the internet, it loads
  the code from the manager (`cfm/dl/web/`, comes with the framework update). After a new version of
  `cfm-editor.js`: `tools/editor/build.py`, upload, release – the bookmarklet stays;
* in the terminal (also in the WebFig terminal): `/file edit cfm/work/vlans.rsc contents` (Ctrl+O saves). Existing
  umlauts are kept, new ones cannot be typed there;
* in Winbox under Files;
* via SFTP from the admin computer (`sftp admin@<manager>`: `get`, edit locally, `put`).
  Caution: RouterOS runs files ending in `.auto.rsc` immediately on upload.

The local overlay (`site-…/`) is backup and reference: `tools/pull-site.sh admin@<manager> --overlay site-…` fetches
site data and inventory from the manager (changed local versions stay as `file~`, `--dry-run` only shows the
differences). Without `--site`, `tools/upload-seed.sh` uploads only the framework code (`lib/`, `roles/`); `--site`
replaces the site data on the manager and first lists which files differ there. Before that it checks everything with
`tools/rsc-check.py` and aborts on an error (`--no-check` skips this). Then it removes comments and indentation from
the framework code (DG1.9, about a third less on every device); line numbers in RouterOS errors still match the source
in the repo. To debug directly on a device, `--keep-comments` uploads the code with comments. Site data always keeps
its comments.

**Changed manager library (`lib/mgr-*.rsc`):** `/system script run cfm-mgr` first loads the scripts `cfm-mgr-*` that
the manager last applied itself, then every module from `work/lib/` that differs from them or is new (DM1.4). After
`tools/upload-seed.sh`, `$cfmCheck`, `$cfmPlan`, `$cfmRelease` – and the tick – therefore run with the new code right
away; `cfm-mgr` lists the modules in one line ("aus work/lib/ …"). After the release, the installed version and
`work/` are the same again. A separate `/import cfm/work/lib/<module>.rsc` is no longer needed.

* **Rollback on the manager:** if the last apply on the manager itself failed or the watchdog rolled back (in the
  agent state, `bad` is newer than the applied version), `work/lib/` stays unused – otherwise `cfm-mgr` would
  immediately load the code that caused the rollback again. `cfm-mgr` reports "Rollback von vN … es gilt der
  installierte Code", `$cfmRelease` warns and runs anyway; if the new version fails on the manager again, it rolls
  back and marks it as `bad` like any device. The flag disappears by itself as soon as a newer version runs through
  on the manager (or the marked one via `$cfmPush host=<manager> force=yes`).
* **Transition:** the new loader is only installed by the release that brings DM1.4. Until then `cfm-mgr` loads only
  the installed scripts; if you need new manager code already in this release, import it directly before
  `$cfmRelease` as before (`/import cfm/work/lib/<module>.rsc verbose=no`, then no more `cfm-mgr`).
  `tools/upload-seed.sh` checks via `ssh` whether the installed `cfm-mgr` already calls `cfmMgrFromWork` and names
  the right next step.

### 8.2 Release and rollout

```
$cfmRelease msg=" VLAN 180 für Kameras"
$cfmStatus                 # ring 0 gets the version first
$cfmPromote                # optional: release the next ring immediately
```

If you pass the command as an argument to `ssh` (`ssh admin@<manager> '…; $cfmRelease msg="…"'`), umlauts in the
note get lost ("hängt" becomes "hngt"). Write without umlauts there; the cfm editor keeps them.

`$cfmRelease` aborts on syntax errors or files over 60 KB before anything is rolled out, and likewise on content
errors (`$cfmCheck`): unknown VLANs, zones or port profiles, duplicate MGMT IPs, roles without a file, unknown IP
services or duplicate ports in `services`. With `force=yes` you deliberately release anyway.
Without `$cfmPromote` the rings move up automatically as soon as all devices of the previous ring report "ok" and
`ringSoak` has expired.

The push only triggers each device and returns immediately. At a small site (4 devices) an apply takes about 3 s
on an AP and about 5 s on the manager (router, manager, CAPsMAN; values per device: `$cfmPerf`). With a new
framework the first apply takes clearly longer – on the manager about 40 s in the test: the old agent still installs
the new code, including the manager scripts and the agent. `$cfmStatus` shows the new version only once the apply
has finished. If a device differs from its target, `$cfmStatus` fetches its state itself ("freshly fetched"), at
most every 15 s per device, right after a push immediately – if the apply had not finished at the first call, a second
`$cfmStatus` a few seconds later shows the new state. To fetch again immediately: `$cfmCollect; $cfmStatus`. Repeating
`$cfmStatus` does not delay the apply: manager commands and the
apply only lock each other while one of them is importing data, and release the lock right afterwards
(`cfmMgrData`; the 30 s are only the limit for a stale lock, waiting is capped at 120 s, log `cfm-APL009`).
Progress: `/log print where message~"cfm-APL"` – `APL028` at the start, `APL070` at the end.

### 8.3 Dry run

```
$cfmPlan host=sw1
```

shows what a release of the current `work/` would change on this device, without applying anything: one line per
change (`new: …`, `changed: … field=value`, `removed: …`, `rule block … rebuilt`), the total at the end.
Errors of the content check appear first. The dry run skips `hosts/*.post.rsc`, because any commands may be in
there. It still keeps the cfm objects that this file created during the last real apply
(`… skipped in dry run, N objects from it kept`); it does not show changes to the `.post.rsc` itself.

`$cfmPlan host=<n> from=<directory> role=<roles>` rehearses a rebuild: it takes the state from `cfm/<directory>/`
instead of `work/` (a complete state like `work/`, e.g. a target design, uploaded via SFTP) and for this device the
given roles instead of those from the inventory, e.g. `$cfmPlan host=sw1 from=umzug role=switch,router`. `work/`,
inventory and releases stay untouched; the content check runs against the directory, but role-dependent checks use
the roles from the inventory.
The result is also stored in `cfm/state/<name>/plan.txt`.

**Effective configuration of a device** (DU1.2):

```
$cfmShow host=sw1              # data: roles, ring, hostfile, ports with profile, bonds, VLANs, wireless, leases
$cfmShow host=sw1 ver=41       # the same from release 41 instead of work/
$cfmShow host=sw1 objects=yes  # desired objects: every object cfm requires there (dry run)
```

Without `objects` the manager computes on its own, also for devices that are currently unreachable. `objects=yes`
makes the device go through its roles as in the dry run and lists all required objects with key and desired values
(long values shortened, without `post.rsc`); an agent older than this version delivers the normal plan instead.

**Differences between two states** (DU1.2):

```
$cfmDiff                       # last release -> work/: what does the next release change?
$cfmDiff ver=40 to=41          # between two releases (to=work is the default)
```

Output: changed, new and removed files, the affected devices (for shared files such as `global.rsc` or
`lib/lib.rsc` all, for `lib/lib-wifi.rsc` those with role `ap`, `capsman` or `manager`, for feature modules
`lib/<role>.<feature>.rsc` those with this role, for `base.*` all), for data files (`global`, `vlans`, `profiles`,
`wifi`, `wireguard`, `leases`, `mlag`, `dns`, `hosts/*`, `authorized_keys.*`) the changed lines
(`@@ line <old> / <new>`, `-` old, `+` new). Long lines show 150 characters; a changed line starts shortly before
its first difference from the old one, `…` marks what is cut. `lib/` and `roles/` only appear as files.

### 8.4 Recipes

| Task | Procedure |
|---|---|
| Add a VLAN | line in `vlans.rsc` with `zone`; extend `policy` if needed → release. Trunks carry it automatically |
| Remove a VLAN | delete the line → release. Interfaces, addresses, DHCP, bridge entries disappear everywhere |
| Reconfigure a port | change the profile in the hostfile → release |
| Change/add an SSID | `wifi.rsc` → release; new SSID: `$cfmSecret key=psk.<key> value=…` before the release, **afterwards** immediately `$cfmSecretPush` (the release only creates the profile; until the push the CAPsMAN stays off), with `capsmanRadios` then `$cfmPush host=<capsman> force=yes`, finally `cfm-reprov` (TODO, "Bekannte Fehler" – known bugs) |
| Change a PSK | `$cfmSecret key=psk.<key> value=…` (no release needed) |
| Admin users | `users` in `global.rsc` → release, then `$cfmSecret key=user.<name> value=…` |
| Add/revoke a person's SSH key | add or delete the line in `authorized_keys.<user>` → release; revoke all keys: empty the file, do not delete it (chapter 4) |
| Firewall allow rule between zones | `policy` in `global.rsc` → release |
| Internet for a zone | `policy`: `wan` (routed, the upstream knows the network), `*wan` (masquerade) or `wan@<address>` (fixed NAT address in the WAN network) → release |
| Zone only to certain internet destinations (e.g. IoT cloud) | capture the devices' traffic on the router: `$cfmSniff host=<router> lease=<name> duration=12h` (DU2.3), fetch the file from `sniff/` via scp, determine the destinations with `tools/pcap-targets.py`, create the list in `allow`, `policy` e.g. `"iot"="allow:tuya"` (with NAT `*allow:tuya`) → release. Finer than per zone works via smaller zones (own VLAN per device group) |
| Firewall rule of your own | chain `local-input`/`local-forward` via `hosts/<router>.post.rsc` |
| Update a device immediately | `$cfmPush host=<name>`; full apply despite the same version: `force=yes` |
| Change a device's ring | edit the inventory (takes effect immediately) |
| Find objects made by hand | `$cfmAudit host=<name>` → `op=mark|purge sel=…` |
| See beforehand what changes | `$cfmDiff` (files and lines), `$cfmPlan host=<name>` (objects on the device) |
| Effective configuration of a device | `$cfmShow host=<name>` or `objects=yes` |
| Fixed address and DNS name for a device in the VLAN | `leases.rsc` → release (only with role `router`) |
| Uplink over two cables (LACP) | hostfile `bonds` and profile under `ports` on both sides → release both devices together (DP2.1) |
| Server or switch connected redundantly to two switches | pair in `mlag.rsc`, take the ports out of the hostfiles, LACP bond on the other end → release with `all=yes` in the maintenance window (DP2.2) |
| Block ads/trackers, add an exception, names of another site | `dns.rsc` (`adlists`, `allow`, `forward`) → release (DN3.1) |
| Clients should see and unblock blocked domains themselves | `dns.rsc` `self` (zones, `deny`), `$cfmSecret key=user.dns`, release, secret push; bookmarklet `cfm` → cfm-DNS (DN3.2) |
| Collect syslog of all devices centrally, keep the DNS log for a week, view it per device in LibreNMS | set up Graylog (8.15), `global.rsc` `syslog`, if needed `dns.rsc` `log.syslog=yes` → release |
| Separate IoT devices from each other | `"isolate"="yes"` on the VLAN, exceptions via `isolateAllow` (names from `leases.rsc`) → release (DP3.1) |
| Allow rule only for certain ports | entry in `allow` with `":tcp/443"` or `":udp/123"` → release (DP3.1) |
| IoT device should reach a service in the LAN itself (e.g. MQTT broker) | list in `allow` with address and port, e.g. `"broker"={"192.168.20.30:tcp/1883"}`, `policy` `"iot"="allow:broker"` without NAT mark → release. Queries from the LAN into the IoT network need no allow rule (`lan` → `iot`) |
| Limit the guest wireless | `"limit"="50M/10M"` (whole network) and/or `"limitClient"="10M/2M"` (per client) on the VLAN line → release (DR2.7). Affects new connections; check: `/queue/simple/print stats` on the router |
| Guest wireless only when needed | `"switch"="off"` (+ `autoOff`) on the SSID → release; switch with `cfm-ssid-<key>-on/-off` on the CAPsMAN (only this SSID, the others keep transmitting, DW4.2), e.g. from Home Assistant (6.8) |
| Update RouterOS | `$cfmUpgrade ver=<x.y.z> ring=0`, later the other rings (see 8.6) |
| Renew device keys | `$cfmRekey host=<name>` or `all=yes` |
| Renew SFTP/host keys | `$cfmRekey host=<name> sftp=yes` or `all=yes sftp=yes` (10, DS2.5) |
| Shrink the archive | `$cfmArchivePrune keep=5` (otherwise automatically with `archiveKeep`) |
| Check cabling, network map | `$cfmLinks`; freeze the desired state with `accept=yes`, Graphviz/CSV with `export=yes` (see 8.7) |
| Second passphrase with its own VLAN | `ppsk` in `wifi.rsc` → release → `$cfmSecret key=ppsk.<ssid>.<name> value=…` |
| Put one wireless device into another VLAN (by MAC) | lease in `leases.rsc` in the target VLAN with `"wifi"="yes"` → release (DW2.6) |
| View wireless channels | `$cfmChannels` |
| Follow clients per AP and roaming | bookmarklet "cfm-Monitor" in WebFig of the CAPsMAN, tab WLAN (8.10) |
| Find a device: where is a MAC, IP or name connected? | `$cfmFind <text>` or cfm monitor, tab Suche (search); what is connected to a port: `$cfmFind host=<device> port=<port>`; weak wireless clients: `$cfmFind signal=-75` (8.11) |
| Redetermine the channel plan for 2.4 GHz | `$cfmWifiScan` (clients switch briefly), check the proposal, take over the `radios` line into `wifi.rsc` → release (8.7) |
| Redetermine channel and width for 5/6 GHz | `$cfmWifiScan band=5` (or `6`), choose the plan "wide" or "robust", take over the `radios` line → release (8.7, DW3.9) |

### 8.5 Overview

* The first line of `$cfmStatus` shows the framework version on the manager (`$cfmVersion`, e.g.
  `0.9.0-dev (a1b2c3d)`: release version according to SemVer, followed by the Git state of `upload-seed.sh`, DG1.5),
  the releases per ring and the vault version. Below that, per device: ring, desired and actual version, result
  (`ok`, `failed …`, `bad vN` = version N failed, the agent does not apply it again (at the front of the column;
  hidden as soon as a newer version runs ok; `$cfmPush host=<n> force=yes` applies it anyway and clears `bad` if it
  works), `pend vN`, `fw X!` = firmware X not active despite a reboot, `wireless local` = AP without a connection to the
  CAPsMAN, transmits only the local copy of the `master` SSID, DW1.6; `not adopted` = inventory entry without a
  device key, e.g. a placeholder or registered in advance via `$cfmRegister` – the manager does not trigger such
  devices, DO2.2), secrets version, RouterOS version (with an open job, with the target version) and the age of the
  last report. If actual differs from desired on a device or an apply is pending, the command fetches its status
  itself first ("frisch abgeholt: …", at most every 15 s per device, after `$cfmPush` immediately, DU1.5); all other lines come from the last
  manager tick.
* The active configuration of every device is in `cfm/state/<name>/export.rsc`, the last audit in `audit.txt`, both
  also in Git.
* Logs: on every device `/log print where message~"cfm"`, centrally via syslog (`syslog`) if a syslog server records
  them. Configuration changes and logins (`system,info`) are only there, not in the RAM buffer (`logMemory`,
  DU3.2) – without a syslog server they are lost (`"logMemory"="info"` brings them back).
* `$cfmCollect host=<name>` fetches status and export immediately instead of at the next tick.

### 8.6 RouterOS updates

Updates only run on command:

```
$cfmUpgrade ver=7.25.1 host=sw1                         # immediately
$cfmUpgrade ver=7.25.1 ring=1 at="2026-10-01 02:00"     # one-off maintenance window
$cfmUpgrade ver=7.25.1 all=yes check=yes                # probe: packages, space - no job
$cfmUpgrade                                             # open jobs and their state
$cfmUpgrade cancel=yes ring=1                           # withdraw a job
$cfmUpgrade ver=7.25.1 host=sw1 via=mirror mirror=192.168.10.50   # built-in update from the mirror
$cfmUpgrade ver=7.25.1 host=core via=internet           # built-in update, device has internet
```

* Beforehand the manager downloads all required packages (`routeros` and extra packages such as `wifi-qcom`) for all
  architectures of the affected devices from download.mikrotik.com to `pkgPath` and checks the NPK identifier at the
  start of the file. If one is missing or invalid, nothing starts; the message lists all missing files at once.
  Every device reports architecture, packages and free space in its status. `ring=`/`all=yes` skips inventory
  entries that have not been adopted (DO2.2).
* Before the job, a table shows version, architecture, requirement, free space and verdict per device. `check=yes`
  only shows this table and the missing packages (with download URL and storage location) – without download and
  without a job, also on the backup manager (DV1.4).
* **Space:** if the packages plus 1 MB reserve do not fit into the reported free space, the device gets no job ("too
  little space … no job"), the others do. The agent checks again before the download and then downloads nothing
  ("space missing: … KB free, … KB needed" in `$cfmUpgrade`); after cleaning up, issue a new job (DV1.3). Devices with a
  `flash/` directory report no value (their root is in RAM) and are not checked.
* The devices fetch the packages from the manager via SFTP, check the size and reboot immediately or at the time
  `at`. RouterOS checks the packages' signature during installation.
* An older target version means a **downgrade** (`/system/package/downgrade`); the configuration is kept.
* Pre-release versions work the same way (`ver=7.25beta5`, `ver=7.25rc1`). They count as older than the final
  version: 7.25beta5 < 7.25rc1 < 7.25 < 7.25.1. So going from 7.24.4 to 7.25beta5 is an update, from 7.25beta5 back
  to 7.24.4 a downgrade.
* The devices download the packages immediately; only the reboot waits for the window. If the window has already
  passed when the packages are there (device was offline, download too slow), the device does not reboot and reports
  "window missed". Then issue a new job.
* If a device does not run the target version after the reboot, it reports "failed" and does not
  try again.
* The manager removes completed jobs itself and deletes package versions that are no longer in use.
* Use the rings: ring 0 first, check, then the others.
* The manager needs internet access, the devices do not. The packages are not mirrored to the backup manager; open
  jobs need the primary.
* **Manager without internet:** place all installed packages of the affected devices (per architecture, e.g.
  `routeros`, `wifi-qcom`, `container`, `iot` …) in `<pkgPath>/<ver>/` beforehand (`<package>-<ver>-<arch>.npk`, for
  x86 without architecture). Which ones a device has is in its status (`pkgs`); the easiest way is to run
  `$cfmUpgrade ver=… all=yes check=yes` beforehand, which lists all missing files. Mind the space on the manager;
  you may delete packages of a running version that are no longer needed by hand. Check the files before uploading
  with `tools/npk-verify.py <files|directory>` (DV1.4.1): NPK signature and SHA-256 against the checksum MikroTik
  places next to every package (`<package>.npk.sha256`). The manager itself only checks the NPK signature – RouterOS
  cannot compute SHA-256 in a script.
* **Devices with 16 MB flash** (hEX, CRS328 …) often have only 2–3 MB free, `routeros` needs ~12 MB: there
  `$cfmUpgrade` rejects the normal job (TODO 38). For them there is the **built-in update** (DV1.5, `via=`): the
  device downloads by itself and copes with little flash (RouterOS then downloads into RAM). The manager needs no
  packages for this and checks no space.
  * `via=internet`: the device itself needs internet (and DNS).
  * `via=mirror mirror=<IP>`: for devices without internet. On a computer the devices can reach, run
    `sudo tools/upgrade-mirror.py <ver>` (port 80; it fetches the files from MikroTik when needed and caches them;
    without internet, place them under `<dir>/routeros/<ver>/` beforehand). If a web server is already running on
    port 80 there, `--export <DocumentRoot>` writes the files into it statically (e.g.
    `sudo tools/upgrade-mirror.py 7.24.5 --dir ~/.cache/cfm-upgrade-mirror --offline --export /var/www/html`;
    download beforehand without sudo using `--prefetch`, delete `routeros/` again afterwards). The agent redirects
    `upgrade.mikrotik.com` to the mirror with a static DNS entry (`cfm-sys:upgrade-mirror`) and switches the built-in
    update to HTTP; after the update it reverts both. The packages are signed by MikroTik, and RouterOS checks this
    during installation; before that the mirror checks MikroTik's SHA-256 checksum (DV1.4.1) and does not deliver a
    package with a wrong checksum. With a maintenance window (`at=`) the mirror must be running at that time.
  * Upgrades only, and only to the version the internet or the mirror offers: if the internet offers a newer version
    by now, the agent installs nothing and reports "failed: internet offers … instead of …". It fetches
    pre-release versions via the channel in which MikroTik offers them: RCs (`7.25rc2`) via `testing`, betas
    (`7.26beta3`) via `development` (`tools/upgrade-mirror.py` offers them in the same channel).

### 8.7 Cabling and network map

All devices run neighbor discovery (LLDP, MNDP, CDP) on their bridge ports and report their neighbors per port with
every agent run.

```
$cfmLinks                  # show links and deviations, writes cfm/state/topology.md
$cfmLinks accept=yes       # freeze the current state as the target (baseline)
$cfmLinks export=yes       # additionally topology.dot (Graphviz) and topology.csv
```

* Status per link: `ok` (both sides report), `one-sided`, `external` (device outside cfm, e.g. a phone with LLDP),
  `new` (not in the baseline) and `missing` (in the baseline, but no longer reported).
* Fixed expectations in the host file: `"links"={"ether1"="rtr1:ether2";"ether8"="-"}` (device:port, device only, or
  `-` for "nothing is connected here"). They apply immediately from `work/`, without a release.
* `topology.md` contains a Mermaid diagram (renders in Gitea, GitHub, GitLab and many editors) and the link table; new
  links are drawn thick, missing ones dashed. The file is only rewritten when something changes and ends up in the
  repo with the Git backup.
* The manager checks on its own every 15 minutes and writes new deviations to the log (`cfm-NET014 Network: …`).
* `$cfmChannels` shows the channels of the APs (and those of the CAPsMAN if it has radios of its own –
  `capsmanRadios`), queried live from the CAPsMAN (`*`; otherwise the state of the last agent run, TODO 91), plus the
  transmit power in the column `dBm` as `at the connector+antenna gain=EIRP` (TODO 96, e.g. `8+6=14` on 5745, `24+6=30`
  on 5500), and warns when two APs on the same switch use the same channel. The CAPsMAN picks the channels from the
  pools in `wifi.rsc` (new choice: `reselect`), fixed channels per AP via `radios`.
* `$cfmWifiScan [host=<ap>] [band=2|5|6] [duration=10s] [data=yes] [all=yes]` has all APs scan one after the other on
  their radios of the band (DW3.2); without `band=` 2.4 GHz, which a line before the scan says. A radio under CAPsMAN control refuses the scan on the AP; cfm therefore scans on the
  CAPsMAN on the interface `<AP>-<band>g` (DW3.3), radios without CAPsMAN directly on the AP.
  If the CAPsMAN has radios of its own (`capsmanRadios`), it scans along via its interface `<name>-<band>g` and is part
  of the proposal; without this interface (radios off) it is left out.
  Below 10 s duration the CAPsMAN returns no results; the command raises shorter values to 10 s. **During the scan the
  radio leaves its channel, connected clients briefly move to a neighbor** – so not at peak usage time. Output per AP:
  foreign networks by frequency (count/strongest signal), which of our own APs hear each other (BSSIDs from the
  CAPsMAN), the cost of the current state and one proposal each for 1/6/11, 1/5/9/13 and 1/5/9, including a ready-made
  line for `radios` in `wifi.rsc` (copy it there by hand, add existing 5/6 GHz pins, release).
  With `band=5`/`6` it proposes channel **and width** per AP, as the plans "wide" and "robust" (DW3.9,
  [cost model 5/6 GHz](#cost-model-for-5-and-6-ghz-dw39)); the `radios` line then contains all pins from `wifi.rsc`
  with the new 5/6 GHz pins.
  The scan skips APs without a radio in the band (e.g. 6 GHz on a Wi-Fi 6 AP: "no radio in band"). If the APs hear
  nothing at all on 5/6 GHz – not even each other –, there is still a proposal (free spectrum: full width); on 2.4 GHz
  and without any measurement there is none (TODO 96).
  Guide with procedure and trade-offs: [8.19](#819-planning-wireless-channels-dw392-dw393).
  The measurement is stored in `state/wifiscan.json`; `data=yes` calculates without a new scan, `host=<AP>` scans only
  this AP and replaces it in the last measurement of the same band (the others keep their values and do not have to
  leave their channel again). If that file holds a measurement of another band, `host=` replaces it entirely – copy
  away measurements you want to keep first.

#### Cost model of the channel proposal (DW3.2)

This section applies to 2.4 GHz (5 and 6 GHz: [separate section](#cost-model-for-5-and-6-ghz-dw39)). The proposal rates
every possible plan – one frequency per AP – with a cost figure and names the cheapest. The figure has no unit; only
plans from **the same measurement** can be compared.

1. **Measurement per AP:** every network heard, with BSSID, frequency of the primary channel (MHz) and signal (dBm).
   The CAPsMAN supplies the BSSIDs of our own transmitters (interface `<name>-<band>g` → MAC); a network recognized
   this way counts as an **own neighbor** (per pair "A hears B" the strongest signal), all others as **foreign**. The
   scanning AP's own SSIDs (virtual APs) do not count at all.
2. **Weight** of a signal: `w(s) = s + 95`, at least 0. −95 dBm and weaker do not count, −75 dBm weighs 20, −45 dBm 50.
3. **Overlap** of two frequencies in quarters, at 20 MHz channel width and a 5 MHz grid: `d = |f1 − f2| / 5` (distance
   in channels), `o = 4 − d` for `d < 4`, otherwise 0. Same channel 4, adjacent channel 3, two channels apart 2, three
   apart 1, from four channels on (1 and 5, 1 and 6) 0.
4. **Cost of an AP `a` on frequency `f`** from foreign networks: sum over all foreign networks that `a` hears of
   `w(signal) × o(f, frequency of the network)`, plus the other radio networks from `wifi.rsc` → `others` (see below).
5. **Cost of a plan `P`:** sum of the foreign costs of all APs on their plan frequency, plus for each own neighbor heard
   `2 × w(signal) × o(P(a), P(b))`. Own neighbors count double – they carry our own traffic, and the plan itself
   determines their channel. If two APs hear each other, each direction counts separately.
6. **Search:** per channel set 1/6/11 (2412/2437/2462 MHz), 1/5/9/13 (2412/2432/2452/2472 MHz) and 1/5/9
   (2412/2432/2452 MHz, leaves room above 2462 MHz for Zigbee/Thread 24–26). Up to 6 APs the command checks all
   combinations (4096 with 4 channels and 6 APs), above that step by step: all APs on the first channel, then three
   rounds of the best channel for each AP in turn with the others fixed. With equal costs, the plan found first wins.
7. **"Current"** calculates the same formula with the channels the APs currently report (status field
   `radios`), also off the grid. The line is missing as long as an AP reports no 2.4 GHz channel.

Example: AP A hears a foreign network on channel 6 (2437) at −60 dBm (`w` = 35) and our own AP B at −70 dBm (`w` = 25).
A on channel 5 (2432, `d` = 1, `o` = 3) and B on 9 (2452, `d` = 4 to A): foreign cost 35 × 3 = 105, neighbor cost
2 × 25 × 0 = 0, total 105. With A on channel 1 (`d` = 5 to the foreign network), the foreign cost drops to 0.

Limits: the measurement is taken at the AP, not at the clients. Foreign networks with 40 MHz count only with their
primary channel, and foreign APs with automatic channel selection may change later. The costs do not reflect the load
of the foreign networks, only their strength. So take the proposal as a guide and compare in operation (packet loss and
disconnects on 2.4 GHz). The formula rates a foreign AP on the same channel as the strongest interference; in practice,
networks on the same channel share the airtime in an orderly way, half-overlapping ones interfere more.

#### Cost model for 5 and 6 GHz (DW3.9)

With `band=5` and `band=6`, the proposal picks a primary frequency and a width per AP. Unit of the costs: one foreign
network with weight 1 (weight as for 2.4 GHz: `w(s) = s + 95`); the output rounds down to whole numbers.

1. **Candidates per AP:** primary frequencies from the pool in `channels`; a list in `radios` replaces it for this AP
   (`"5640,5660,5680/40"`: the width is also at most 40), a single pin is added. `all=yes` adds all EU channels
   (5 GHz 36–64 and 100–140, 6 GHz the PSC channels 5975, 6055 … 6375). Widths 20/40/80/160 up to the highest from
   `width`. Only whole blocks within 5150–5350, 5470–5725 and (pool channels only) 5725–5850 MHz, 6 GHz 5945–6425 are
   allowed; `dfs` (per AP, otherwise under `channels`) `1min-cac` leaves out blocks with weather radar (5600–5650),
   `no-cac` all DFS blocks.
   `radios` `"off"` takes the AP out.
2. **Blocks on the grid:** 40/80/160 MHz from channel 36 or 149 (5 GHz) and channel 1 (6 GHz), as RouterOS allocates
   them – e.g. 5500/80 → 5490–5570, 5660/40 → 5650–5690, 6135/160 → 6105–6265. Foreign networks bring their block
   from the scan: `5700/ax/eeCe` (four letters = 80 MHz, `C` in third place = primary channel) → 5650–5730.
3. **Interference** of a block `B` (foreign or own neighbor) on our channel: if `B` covers our primary channel
   (±10 MHz), it counts in full, otherwise half times the share of overlapping MHz in our width. Foreign: `w(s) ×`
   share; own AP that we hear: `2 × w(s) ×` share, each direction separately.
4. **DFS:** on APs with a local fallback (role `ap`; an AP the inventory does not know counts as an AP) 20 per DFS block
   (5250–5725), 60 with weather radar – in the fallback the AP would be silent for 60 s or 10 min after every start.
   The CAPsMAN with radios of its own has no fallback: no penalty.
5. **Power** (EIRP, TODO 96): 3 per dB below the AP's best option, as far as the measurement proves it; only assumed
   headroom above the measured power counts 1 per dB. Limit per sub-band (EU): 5150–5350 23 dBm, 5470–5725 30,
   5725–5850 14, 6 GHz 23. It is read **before** the scan on the CAPsMAN: `tx-power` from `monitor` (at the connector)
   and the antenna gain (`antenna-gain` of the configuration, otherwise `min-antenna-gain` of the radio), stored under
   `pw` in `state/wifiscan.json` (`tx`, `g`); EIRP = `tx + g`. If it is more than 1 dB below the limit of its sub-band,
   that is the radio's limit (100–140 then gains nothing); `txPower` (+ `g`) always limits. If it is at the limit,
   RouterOS does not reveal whether the radio can do more on 5470–5725 (it reports no maximum power) – assumed yes, but
   only at 1 per dB ("headroom up to 30 assumed, counts 1 per dB"): 7 dB of
   headroom do not outweigh the DFS penalty (20), so an AP measured on 5180 stays on 36–48 without another reason. With
   full weighting (7 × 3 = 21), the lab pushed all five APs of a plan onto DFS. If a radio is measured at a limit
   below 23 dBm (5725–5850: 14), the gap up to 23 counts as measured and only the part above it as headroom ("counted
   as measured up to 23 …", DW3.9.4): every radio reaches 23 dBm; otherwise an AP would stay on 5745 with 9 dB less
   because DFS costs more. An AP without a measurement counts in full (as before). Then limit a weaker radio (hAP ax²: 18 dBm at the connector on all 5 GHz channels) to its maximum
   with `txPower`. Without `g` (older measurement; 6 GHz radios report none), `tx` alone applies – that underestimates
   radios with antenna gain. Until DW3.9.2, the proposal took `tx` as EIRP: 5745–5825 therefore cost almost nothing
   (hardware 2026-11-19: "robust" proposed 5825/20 instead of 5180/80, 9 dB less power). The output line "Power before
   the scan" shows the values per AP.
6. **Plans:** "wide" adds 20 per missing doubling up to the highest width (80 instead of 40: ≈ one foreign
   network at −75 dBm overlapping in full). "robust" does not let our own APs that hear each other overlap and counts
   the width only as a tie-breaker; if that is not possible, "(not possible without
   overlap of own APs)" follows.
7. **Search** (DW3.9.2): the starting point is the running plan ("Current") – no proposal is worse than it. Then all
   combinations of the best K candidates per AP from **different blocks** (at most ~2000 plans, K = 12 with three APs,
   K = 4 with five), after that two rounds of all candidates for each AP in turn with the others fixed, two APs at a
   time with their six best blocks, and one more round per AP. Before, the best K were often the same block with a
   different primary channel; with five APs the search got stuck in a local minimum that way (hardware 2026-11-19:
   "wide" cost 52, the running plan 27).
8. **"Current"** with channel and width from the CAPsMAN, read **before** the scan (during the scan the radio
   reports the scan channels; with `data=yes` live, otherwise from the measurement); suffixes such as `/D` (DFS) in
   `5500/ax/Ceee/D` do not count toward the width (DW3.9.1). If a channel lies outside the candidates (e.g. 5660/80,
   above 5725), "(no candidate)" follows, and the costs are missing.

Output (shortened, three APs that hear each other at −50 dBm, two 80 MHz blocks):

```text
Candidates (channel/width) per AP: ap1 24 ap2 24 cm1 24 - up to 80 MHz, pool 5180,…,5560, dfs 1min-cac
Current:          cost 200 ap1=5180/80 ap2=5200/80 cm1=5500/80
Proposal wide   cost 40  ap1=5220/40 ap2=5180/40 cm1=5500/80
  Shares: foreign networks 0, own APs 0, DFS 0, power 0, width 40
  wifi.rsc: "radios"={"ap1"={"2"="2462";"5"="5220/40"};"ap2"={"2"="2437";"5"="5180/40"};"cm1"={"2"="2412";"5"="5500/80"}}
Proposal robust cost 0   …
```

Limits as for 2.4 GHz: measured at the AP, load of the foreign networks unknown. In addition: the scan sees foreign
networks only on channels the radio listens on, and the measured power applies to the channel at the time of the scan.

##### Wide or robust?

Both plans calculate the same shares – foreign networks, own APs, DFS, power –; they differ only in the width:

| | "wide" | "robust" |
|---|---|---|
| Goal | throughput per AP | no mutual interference between our own APs |
| Width | 20 per missing doubling up to the highest width | only when the costs are otherwise equal |
| Own APs that hear each other | may overlap if the width makes up for it | never overlap (if that is impossible, the output says so) |
| Typical result | 80 MHz where there is room; overlap with weakly heard APs | narrower, more often DFS, because more blocks are needed |

**The costs of the two plans are not directly comparable**: "wide" contains the share "width", "robust" does
not. The shares without "width" can be compared – and the channels themselves.

What to base the choice on:

* **"own APs" above 0 in the plan "wide"** – wide lets our own APs overlap. If they hear each other
  strongly (above about −70 dBm), they share the airtime there, and clients at the edge see both; then "robust". At
  −85 dBm and weaker the overlap costs hardly anything, and the width pays off.
* **Many clients, roaming, telephony and video** (even latency matters more than peak rate): "robust".
  **Few clients with large transfers** (backups, high-resolution streaming): "wide".
* **DFS:** "robust" needs more separate blocks and therefore lands on DFS channels more often. On APs with a local
  fallback this means: no 5 GHz for 60 s (weather radar 10 min) after every start, a channel change on radar. If the
  share "DFS" of "robust" is clearly higher than with "wide", that is the price.
* **If both plans are the same**, there is no conflict of goals: there is enough room for the full width without
  overlap.
* The calculation does not know the load. When in doubt, take "robust" and compare after a few days with `$cfmChannels`
  and the users' experience – a change is just a release.

Example (one site, 18.11., three APs; ap1 hears ap2 at −74 dBm, ap1/cm1 −57, ap2/cm1 −52):

```text
Proposal wide   cost 61  ap1=5660/40 ap2=5180/80 cm1=5500/80
  Shares: foreign networks 0, own APs 0, DFS 20, power 21, width 20
Proposal robust cost 40  ap1=5700/20 ap2=5660/40 cm1=5500/80
  Shares: foreign networks 0, own APs 0, DFS 40, power 0, width 0
```

Without the share "width", both are equal (41 to 40), and neither lets our own APs overlap. "wide" gives ap2 80
instead of 40 MHz and ap1 40 instead of 20 MHz and needs only one DFS channel for it (ap1) instead of two – "wide" was
chosen (release v41). The share "power 21" (ap2 on 5180: 7 dB below 30 dBm) was a bug: the power was read
after the scan and was unreliable there; the radio can only do 18 dBm anyway (`monitor` 19.11.). Since DW3.9.1 the
command reads it before the scan, and the share disappears there. Since DW3.9.2 (power as EIRP with antenna gain) it
can come back as "headroom up to 30 assumed" – RouterOS does not reveal whether a radio
can do more; for such a hAP ax², set `txPower` `"5"=18`.

**Applying a proposal** (procedure at one site 2026-11-18): insert the line `"radios"=…` into `wifi.rsc` – in the cfm
editor after a wireless scan with a button, e.g. "Apply wide" (8.19) –, `$cfmCheck`,
`$cfmRelease`, through the rings (`$cfmPromote`; on the APs only the fallback channel changes, the CAPsMAN applies the
pins). The apply on the CAPsMAN reprovisions only its own radios and reports the others as "CAP radio … outdated" – only **`/system/script/run cfm-reprov`** on the CAPsMAN moves the APs to the new channels
(~3 s without wireless each, DW4.3). Then `$cfmChannels` (all with `*`, no warning "multiple"); DFS
channels only transmit after the CAC (≥ 60 s). With isolated VLANs before DW1.12.2, then run `$cfmPush host=<AP>` per
AP so that the newly created virtual APs are in `cfm-iso` right away.
`radios`/`txPower` for a manager that is itself the CAPsMAN without a device with role `capsman` and has radios of its
own with `capsmanRadios` are allowed – `$cfmCheck` does not warn there (DW3.9.1).

#### Other radio networks in the 2.4 GHz band (DW3.5)

Zigbee, Thread, Bluetooth and radio bridges such as Milight are invisible to the scan – the MikroTik radios measure only
Wi-Fi. You enter them in `wifi.rsc` under `others`, and `$cfmWifiScan` includes them in the costs (also with
`data=yes`; it reads the working copy in `work/`, no release needed):

```
"others"={
  "zha"={"type"="zigbee";"ch"=25;"near"="ap1"};
  "otbr"={"type"="thread";"ch"="auto";"near"="ap2,ap3"};
  "milight"={"type"="milight-rgbw"};
  "bt"={"type"="ble"}
}
```

| `type` | Frequencies | Weight at `near` APs (others: one third) |
|---|---|---|
| `zigbee`, `thread` | `ch` 11–26: 2405 + 5 · (ch − 11) MHz; `"auto"` = propose a channel | 60 |
| `milight-rgbw` / `-cct` / `-rgbcct` | 2411/2442/2473, 2406/2441/2476, 2410/2441/2472 MHz | 30 per frequency |
| `ble` | advertising 2402/2426/2480 MHz | 20 per frequency |
| `bt` (classic) | all 79 channels 2402–2480 MHz | 2 per channel |

* **Weight:** like a foreign Wi-Fi network with `w(s)`; 60 corresponds to −35 dBm. `near` names the APs standing next to
  the transmitter (coordinator, bridge), separated by commas; there the network counts with the full weight, at all
  other APs with one third. Without `near`, one third everywhere. `"w"=<1–200>` replaces the weight at the `near` APs.
* **Overlap** of a narrow transmitter with a Wi-Fi channel (center `f`), `d` = distance in MHz: `d ≤ 9` → 4 (in the
  channel), `d ≤ 13` → 1 (sideband), otherwise 0. Zigbee 25 (2475) is 13 MHz above Wi-Fi 11 → 1; Thread 24 (2470) lies
  in Wi-Fi 11 → 4.
* **Bluetooth classic** hops across the whole band and costs almost the same on every Wi-Fi channel: it raises the
  numbers but hardly changes the proposal. AFH avoids busy channels by itself.
* **Channel proposal:** for every Zigbee/Thread network with `"ch"="auto"`, the command names under each proposal the
  802.15.4 channel that its Wi-Fi channels cover least (APs from `near` count triple). A channel on which another
  802.15.4 network already transmits costs 100, a directly adjacent channel 2. If the coordinator measured the energy
  per channel (`energy`, below), a loud channel costs more: dBm like a Wi-Fi with this signal (`(dBm + 95) / 5`,
  −60 dBm = 7), percent times 0.12 (100 % = 12) – for comparison: a fully overlapping AP costs 4, at a `near` AP 12.
  Channel 26 loses every tie (some devices
  cannot use it, or only with less power); after that, the larger distance to the nearest Wi-Fi channel wins.
* **`$cfmCheck`** checks type, channel and weight, and warns about unknown `near` APs, about two 802.15.4 networks on the
  same channel, and when a pin in `radios` (2.4 GHz) covers a fixed Zigbee/Thread channel – at an AP from `near`,
  without `near` at every AP.
* Changing a Zigbee channel takes effort (sleeping end devices follow only when they wake up, some not at all); Thread
  changes via the pending dataset without re-pairing. The 1/5/9/13 grid covers the whole band; for a network on 24–26,
  1/6/11 (25/26) or 1/5/9 are suitable.
* Even on a free channel, an AP right next to a coordinator can overload its receiver: keep 1–2 m distance.


#### Finding the values: channel, energy, `near` (DW3.5.1)

You maintain the entries by hand. `tools/rf-others.py` helps to put them together (asks or reads the files below, prints
the line `"others"={…}`), and so does the section "Other radio networks" in the configuration wizard (Wi-Fi, under "All
options"). `"energy"={"11"=-82;"12"=-75;…}` is optional, only for `zigbee`/`thread`: integers, negative = dBm, otherwise
percent; `$cfmCheck` checks channel 11–26 and value −100…100. The measurement applies at the coordinator's location –
it tells which 802.15.4 channels are loud there anyway (neighbors' Wi-Fi, microwave) and helps with `"ch"="auto"`.

| Source | Channel | Energy per channel | with `rf-others.py` |
|---|---|---|---|
| **Zigbee2MQTT** | frontend under Settings (Advanced); `configuration.yaml` → `advanced: channel:`; MQTT `zigbee2mqtt/bridge/info` → `network.channel` | no measurement of its own | `--z2m configuration.yaml` or the saved `bridge/info` (`mosquitto_sub -t zigbee2mqtt/bridge/info -C 1 > info.json`) |
| **ZHA** (Home Assistant) | Settings → Devices & services → Zigbee → Configure: channel; in the diagnostics under `network_info.channel` | "Download diagnostics" of the ZHA integration: `energy_scan` (percent per channel, measured when ZHA starts) | `--zha config_entry-zha-….json` |
| **OpenThread Border Router** (OTBR, also the add-on in HA, Matter over Thread) | `ot-ctl channel`; in HA: Thread integration → network | `ot-ctl scan energy 300` (RSSI in dBm per channel, measure without load shortly before) | output of both commands into one file, `--ot file.txt` |
| **Other coordinators** (deCONZ/Phoscon, vendor bridges such as Hue or IKEA) | in their interface or app, usually under gateway/network | rarely available | by hand |
| **Milight/MiBoxer**, **BLE**, **Bluetooth classic** | fixed (table above), no channel | – | only type and `near` |

* **`near`:** the APs closer than about 5 m to the transmitter or in the same room – at the coordinator (USB stick on the
  server, bridge), not at the end devices. Several with commas; the names as in the inventory.
* **Several Zigbee/Thread networks:** one entry each; `$cfmCheck` reports two on the same channel.
* **hAP be³ Media as a measuring device:** its Thread radio also measures without a Thread network, the OpenThread Border
  Router runs as a container (app `otbr`, needs storage at the USB port). Without a network run `ot-ctl ifconfig up`
  first; `ot-ctl channel` then only shows the default 11 – enter `"ch"="auto"`, not 11. Around its own 2.4 GHz channel
  the device mostly measures its own Wi-Fi.
* **Values age:** a new neighbor or a re-tuned AP changes the energy. After a Wi-Fi channel change a new scan at the
  coordinator is worthwhile before you touch the 802.15.4 channel.

### 8.8 WireGuard remote access

For admins who need to reach devices without direct laptop access (the RouterOS SSH client has no agent forwarding, so
jumping via a manager is not possible): a WireGuard tunnel to the router (role `router`) whose peers count as zone
`mgmt` – full rights like a device in the MGMT VLAN. See `wireguard.rsc`.

**Server (once per peer):**

1. Get the public key of the admin laptop (see client below, step 1).
2. Once, define a separate subnet in `wireguard.rsc` → `net` (must not be one from `vlans.rsc`; `$cfmCheck` checks
   this). Then enter each peer: `"peers"={"<name>"={"pubkey"="<PUBKEY>";"addr"=<free host part in net>}}` →
   `$cfmRelease` + `$cfmPromote` up to the router's ring.
3. The router's key (DR4.2): all routers have the same one, vault entry `wg.admin`. On the first release with peers the
   manager takes over the key of a router that already has `wg-admin` (existing clients keep the server key), otherwise
   it creates one; it is distributed via secret push. A router with a different key (newly created, changed by hand)
   requests a secret push itself during the apply. Get the public key: `/interface/wireguard/print` on a router. Set
   your own key: `$cfmSecret key=wg.admin value=<private>`.
   Updating to this version takes two releases: `$cfmRelease` runs with the manager library that the manager last
   applied to itself. The first release brings the new one, only the second takes over or creates the key; then
   `$cfmSecretPush`.
   **With VRRP:** the endpoint is the VIP of the WAN VLAN (`wan.if` = `vlan<VID>`), e.g. via port forwarding on the
   internet router to this VIP. `wg-admin` runs only on the master of this VLAN (switched over like DHCP); the backups
   route the WG network via the MGMT VIP to the master (`rt:wg`), so peers also reach the backup routers. So that the
   replies come from the VIP (otherwise the client switches to the master's own address), a `dst-nat` rule redirects
   VIP:`listenPort` to the own address. After a master change, the client rebuilds the tunnel with the next handshake
   (set `persistent-keepalive`; measured about 15 s interruption per change, because the new master does not know the
   session).
4. Firewall and routing follow automatically: own address (host `.1`) on the WireGuard interface (the connected route
   for the whole subnet results from it by itself – no proxy ARP, no route per peer needed), the subnet in `cfm-mgmt`
   (access to the router's own services) and an open input rule for the `listenPort` (UDP, from anywhere – security
   comes from the cryptography, not from a source IP restriction). Devices without role `router` with their own exit
   (host file `gw`) get the route into the WG network via the MGMT gateway (`rt:wg`); otherwise their replies would go
   to the internet router.

**Client (Linux with NetworkManager, `tools/wg-client-setup.sh` instead of the GNOME panel):**

```
# 1) Once: create a key pair, print the public key for wireguard.rsc
tools/wg-client-setup.sh genkey

# 2) As soon as the router knows the peer (see above) and its public key is known:
tools/wg-client-setup.sh connect --name cfm-mgmt \
  --endpoint <router-WAN-address-or-VIP>:<listenPort> --server-pubkey <ROUTER-PUBKEY> \
  --address <peer-addr-from-wireguard.rsc>/32 --allowed-ips <WG-subnet from wireguard.rsc "net", e.g. 192.168.250.0/24>,<MGMT-network, e.g. 192.168.10.0/24>
nmcli connection up cfm-mgmt
```

With VRRP the endpoint is the VIP of the WAN VLAN (or the internet router's port forwarding to it); the public key is
the same for all routers (`wgpub` in `meta/vault.dat`). The script sets `PersistentKeepalive` to 25 s by default
(`--keepalive`): after a master change the tunnel is back with the next handshake.

`allowed-ips` needs both the WG subnet itself (to reach the router at its `.1` address) and the networks you want to
route via the router (e.g. the MGMT VLAN, to reach other devices).

Keep `--allowed-ips` deliberately narrow to the subnets actually needed (not `192.168.0.0/16` or similar) – otherwise
the route overlays the laptop's own local network if it happens to be in the `192.168.0.0/16` range as well, and breaks
the normal internet connection while the tunnel is up. With several WireGuard connections (e.g. further sites), make
sure the `allowed-ips` do not overlap.

### 8.9 Notifications (DU4.1)

The primary manager reports state changes via HTTP POST to `global.rsc` `notify.url`, at the end of every manager tick
(`mgrTick`). Each is reported once when it occurs (`"state":"on"`) and once when the state is fine again (`"off"`);
open notifications are kept in `meta/notify.dat`.

| `ev` | when |
|---|---|
| `apply` | a device reports an apply error, a rollback (`failed …`, `rollback-watchdog`) or a still current `bad` version |
| `silent` | no new status since `notify.stale` (default 30 min; device clock as with `$cfmStatus`) |
| `wlan` | AP runs in the local fallback (no CAPsMAN connected, DW1.6) |
| `bpdu` | a bridge port is blocked by BPDU guard (role disabled, inactive until switched off and on; the text names the ports, TODO 100) |
| `update` | RouterOS update failed, window missed or too little space |
| `tls` | a device's certificate (DS3.6.1): error in the CSR or import (`st` `err` in the agent status), or it expires in less than `notify.tlsWarn` (default 14 days; renewal starts 30 days before, so the notification means: it is stuck). Without a certificate (just enabled, remaining days `-` in `$cfmTlsStatus`) no notification |
| `license` | the manager's CHR license: `next-renewal-at` at least one day overdue, or `deadline-at` closer than `notify.licWarn` (default 14 days) |
| `onboard` | onboarding failed or expired, or it waits for the device-mode confirmation on the device (`"state":"once"`, no "ok again"; DO1.9) |
| `primary` | only from the **backup manager**: fetching the mirror via SFTP from the primary has been failing since `notify.stale` (`device` = primary) |
| `primary-tick` | only from the backup manager: primary reachable, but the newest mirrored device status is older than `notify.stale` – its manager tick is stuck |
| `dnsreq` | only from a **router** with DNS self-service (DN3.2, 8.14), directly and immediately, not via the manager tick: a client has unblocked a domain (`result` `allowed`), extended it (`extended`) or was rejected because of `self.deny` (`denied`); `"state":"once"`, `level` `action`, plus `domain`, `client`, `result`, `until` (expiry, Unix time), `key` `dnsreq:<domain>`. Not repeated: if it does not arrive, only the router's log says `cfm-XDQ002 DNS unblock: notification not delivered: …` |
| `ros` | new RouterOS version in the channel `rosChannel` (asked once a day at `upgrade.mikrotik.com`) while an adopted device is older (`"on"`, open in `meta/notify.dat` `roso`). `"off"` as soon as no device is older any more (checked in every tick, so shortly after the last `$cfmUpgrade`), or `"off"` with "superseded by …" if a newer version arrives before all are updated – then the `"on"` of the new one only after that. Devices left out on purpose keep the notification open: tick it off at the receiver (TODO 64) |

The event names (`ev`) are fixed values for receivers, the same in every language (DG1.7.2).
In addition, every notification carries `level`, `device` and `message` for simple receivers: `level` is `error`
(`apply`, `onboard`, `silent`, `primary`, `primary-tick`), `warning` (`wlan`, `bpdu`, `tls` and every "ok again"),
`action` (admin intervention needed: `update`, `license`, `ros`) or `info` (test notification); `device` is the affected
device (for `ros` the manager), `message` equals `text`. `key` matches `"on"` and `"off"` without comparing texts:
`<ev>:<host>` (e.g. `apply:ap1`), for `ros` `ros:<version>` with the field `ver` (TODO 64); a receiver that turns
notifications into tasks closes the task with the same `key` on `"off"`. For `ros` the manager needs a path to
`upgrade.mikrotik.com` (HTTPS). The backup manager reports only `primary`/`primary-tick` (state in
`meta/notify-b.dat`) and needs a path to `notify.url` for this as well. `stale` must be greater than the agent interval
`interval`, otherwise devices count as silent between two runs.

Body (UTF-8):
`{"site":"Home","host":"ap1","ev":"apply","state":"on","msg":"cfm-NTF092 Apply error: failed …","text":"Home: ap1 - cfm-NTF092 Apply error: failed …","time":"2026-10-08 12:00:00","level":"error","device":"ap1","message":"Home: ap1 - cfm-NTF092 Apply error: failed …","key":"apply:ap1"}`.
`text` is ready for display. If a notification does not arrive (log `cfm-NTF003 Notification not delivered …`), it stays open
and the next tick tries again. Test: `$cfmNotify test=yes`. The manager must be able to reach the receiver's address
(route, gateway firewall); the MGMT VLAN does not need internet for this. Setup in Home Assistant:
[home-assistant.md](home-assistant.md#7-notifications-from-cfm).
To try it without Home Assistant: `tools/chr-lab/notify-sink.py <port> <file> --bind 0.0.0.0` writes every
notification as a JSON line.

### 8.10 Viewing wireless clients and roaming (DU2.2)

Without Home Assistant (6.7), the bookmarklet **cfm monitor** (until 2026-10-16 "cfm-WLAN") shows the clients of all APs
in the tab **Wireless**, directly in WebFig of the CAPsMAN. The tab **Search** belongs to 8.11.

1. Once, open `tools/editor/install.html` in the browser and drag the button "cfm" into the bookmarks bar (the same
   bookmarklet as for the cfm editor, 8.1, DT3.2).
2. Open WebFig of the **CAPsMAN** (device with role `capsman`, without one the primary manager), click "cfm" and log
   in – a user with read rights is enough; on the manager choose "cfm monitor". On another device the tab Wireless
   names the CAPsMAN (from the device's manifest) with a link to its WebFig. The service `www` in `services` is
   required.
3. At the top, one tile per AP with frequencies and the connected clients (band, signal in dBm, since when; after a
   change briefly yellow with the previous AP). Below, the timeline: one row per client, color = AP (strong 5/6 GHz,
   pale 2.4 GHz), line = signal from −90 to −30 dBm, ▼ = change; the tooltip names interface, period and signal
   range. At the very bottom the events (change, connected, disconnected).

Polling every 5, 10 or 30 s, period 15 min to 24 h. The bookmarklet changes nothing on the device. It records only while
the view is open; what was recorded stays in the browser for 24 h (`localStorage`), also across a reload. What happened
before opening it reads from the CAPsMAN's log (narrow sections); that only goes back as far as its RAM buffer (1000
lines). Names come from the device's DHCP leases (name from `leases.rsc`, otherwise the client's hostname), otherwise
the MAC is shown; a click on the name assigns your own (only in the browser). For a roaming test, keep the view open
while walking through the building, polling every 5 s.

### 8.11 Finding devices (DU1.4)

`$cfmFind` answers "where is this device connected?". For this the manager queries all adopted devices live via SSH:
the bridge's learned MACs, the ARP tables, the DHCP leases and, on the CAPsMAN and the APs, the connected wireless
clients. This takes about one second per device and changes nothing.

```
$cfmFind 3a:f0                  # part of a MAC (also 3af040cebd27 or 3A-F0-…)
$cfmFind 192.168.30.5           # part of an IP
$cfmFind drucker                # name from leases.rsc or from a DHCP lease, case-insensitive
$cfmFind host=sw1 port=ether7   # what is connected to this port?
$cfmFind ap=ap2 ssid=gast       # clients of one AP in one SSID
$cfmFind signal=-75             # wireless clients at -75 dBm or weaker
$cfmFind vlan=40                # everything in VLAN 40
```

The text is searched in MAC, IP, name, device:port, the neighbor on the port, AP and SSID. Filters and text can be
combined; for wireless clients `host=` means the AP. One line per hit:

```text
MAC               IP              Name                 Location                   VLAN Info
3A:00:00:00:0A:01 192.168.30.120  handy-gast           ap2 2g                     30   gast -60 dBm 154 Mbit/s since 02:27:52
02:00:00:00:0C:01 192.168.30.50   drucker              sw1 ether7                 30
02:00:00:00:0C:02                                      sw1 ether9                 30   neighbor mini-switch, 3 MACs on port
```

* **Location** is the port the device is really connected to: a port without a managed neighbor (LLDP/MNDP). If a MAC
  is seen on several such ports, the one with the fewest MACs counts. A port to a foreign switch or hypervisor sees
  many, the device's own port few. "neighbor …" names a foreign device with LLDP on this port, "N MACs on port" shows
  that more is connected there.
* **cfm device, via LLDP**: one of our own devices; its location is the port on which another device sees it via
  LLDP/MNDP, its VLAN the MGMT VLAN. A central switch has many such links ("N links via LLDP").
* **via uplink to …**: the MAC was only seen on ports to managed devices, e.g. a device behind a port where a managed
  device is connected as well. **only ARP/lease at …**: the device knows the IP, but no bridge has currently learned
  the MAC (device silent or off).
* **Name** comes from `leases.rsc`, from the devices' DHCP leases and, for our own devices, from the inventory; the
  fixed address from `leases.rsc` counts as IP even when no device currently knows it. In networks with a foreign DHCP
  server (e.g. a Fritz!Box), cfm knows IPs only from the ARP table of one of its own routers with an address in the
  VLAN, and names only from `leases.rsc`.
* A device that does not answer is listed with "not reachable" or "no data" before the table.
* No history: the search only sees what the devices know right now (bridge entries expire after a few minutes of
  silence). The history is meant to come from monitoring such as LibreNMS (TODO 54).
* `quiet=yes` leaves out the table and returns the hits as a list (for scripts and the bookmarklet). `data=<file>`
  evaluates saved answers instead of querying the devices (lab).

**In the browser:** the bookmarklet **cfm monitor** (8.10) has a tab **Search**. It works only in WebFig of the manager
(on another device it names the manager's address) and needs a user of the group full, because it starts `$cfmFind`
on the manager. Fields for text, device, port, AP, SSID, VLAN and signal; the hits appear in a table, sortable by
clicking the column. A click on device, port, AP, SSID, VLAN or MAC searches for it, e.g. "what else is connected to
this port?". Your own names from the tab Wireless apply here too.

### 8.12 LibreNMS: SNMPv3 and syslog (DU4.3)

LibreNMS takes care of history and measurements (port graphs, FDB/ARP with search, LLDP map, alerts) and collects the
syslog. If the server is in a client VLAN, it gets a **second interface in the MGMT VLAN** (fixed address, no gateway,
no IP forwarding); SNMP and syslog run only via this address. The input block lets the MGMT network through anyway; the
SNMP community itself is restricted to exactly this address – not `mgmtExtra`, which would give full management access.

```
# global.rsc
"syslog"="192.168.10.31";
"snmp"={"from"={"192.168.10.31"};"user"="librenms";"auth"="SHA256";"contact"="admin@example.org";"location"="Haus"};
# on the manager (at least 8 characters each), then release
$cfmSecret key=snmp.auth value="…"
$cfmSecret key=snmp.priv value="…"
```

The role `base` creates the community `librenms` on every device (authPriv, `auth` SHA256 or SHA1/SHA384/SHA512 –
SHA256 to SHA512 only from RouterOS 7.25; older devices get no community, the log warns with `cfm-XSN002`, and SNMP is
missing there until the update –, encryption AES – 128 bit, RouterOS cannot do more –, read-only, only from `from`), switches off the default community
`public` (v1/v2c without password; RouterOS does not allow deleting it) and switches SNMP on, with `contact` and
`location` (overridable per device via host file `location`). Until the secret push brings the passwords, the community
carries random values; if the apply creates it anew, it requests the push (SV 0), and the manager sends the passwords
with its next tick (immediately: `$cfmSecretPush`).
In LibreNMS: device by its address from the MGMT VLAN, SNMP v3, `authPriv`, user `librenms`, the same protocols. If you
store the v3 data centrally once (up to 26.x Global Settings → Poller → SNMP → "SNMP v3 Authentication" or `snmp.v3`,
newer versions: Secrets and `snmp.default_credentials`), `lnms device:add --v3 -d '{{ $sysName_fallback }}' <address>`
adds the devices without a password on the command line.
If `snmp` is removed, the next apply removes the community; SNMP itself stays switched on but no longer answers anyone
(`public` stays off). Syslog: `syslog` to the server's MGMT address, `syslogFormat` `syslog` (default). With Graylog as
syslog server, LibreNMS shows its messages per device (8.15).

### 8.13 Internet router in the LAN: VIP as gateway with `asymRouting` (DR3.2)

**Starting point.** If the internet router (e.g. a DSL or cable router) is in the same network as the clients and this
network is also the WAN of the cfm routers (DR3.1), the clients keep it as their gateway (`dhcpGw`, DN1.2). The internet
router passes traffic into the other VLANs via static routes to the VIP. If it fails, the paths to the internal
networks are gone too – it is a single point of failure for the whole building.

**Why the VIP as gateway does not work without the switch.** A host with gateway VIP sends internet traffic to the
router, which passes it on into the same network to the internet router. The reply comes from the internet router
directly to the host (same network). The router sees only one direction; with TCP the second packet is `invalid` for
it, and the firewall drops it (`drop invalid`). Ping works, TCP does not.

```text
out:  host → VIP (cfm router, without conntrack) → internet router → internet
back: internet → internet router → host            (directly, bypassing the router)
```

**What `"asymRouting"="internet"` does.** Set on the WAN VLAN in `vlans.rsc`, the role `router` creates a rule in
`/ip/firewall/raw`: `prerouting`, in via the list `WAN`, source = the VLAN's network, destination outside `cfm-private`
→ `notrack`. Untracked traffic has no state and is never `invalid`; the forward block accepts it with
`established,related,untracked`. Traffic between the VLANs stays tracked, and the zone policy applies there unchanged.

```
:global cfmVlans {
  "20"={"name"="LAN";"zone"="lan";"gw"=2;"dhcp"="20-150";"dhcpGw"=1;"lease"="10d";"asymRouting"="internet"};
  ...
}
```

**Consequences**
* Hosts with gateway VIP always reach the internal networks via the routers – even without the internet router. Which
  hosts this applies to you decide via their gateway: a fixed address by hand, or remove `dhcpGw` for all DHCP clients
  (then they get `gw`). Hosts with the internet router as gateway notice nothing of the switch.
* The internet router still sees the real source addresses (no NAT): parental controls, counters and port forwarding
  per device remain. Port forwarding to a host with gateway VIP should work too: the request comes in directly, the
  reply goes via the router without conntrack (not tested).
* If the VRRP master fails, existing connections keep running – there is no state that could be lost.
* Only the upload passes through the VRRP master's CPU; downloads come directly from the internet router.
* The routers send such hosts ICMP redirects ("use the internet router directly"), because packets go back into the
  same network (`/ip/settings send-redirects=yes`, the RouterOS default). If a host follows – Linux does –, its
  traffic to that destination goes directly, also to the networks from DR3.2.1; the counter of the `raw` rule then
  stays at 0. That does no harm, both paths work and the router carries less load; the rule applies to hosts that
  ignore redirects. cfm therefore keeps the default (TODO 118). If all traffic is to pass the router (firewall and
  counters see everything), set `send-redirects=no` in the routers' host files.
* The routers' firewall does not inspect this traffic. The policy has to let the zone into the internet anyway
  (`lan` → `wan`); incoming traffic from the internet still passes only through the internet router.
* Cannot be combined with NAT of the zone into the internet (`*wan`, `wan@…`, NAT on allow lists): untracked traffic is
  not translated. If the zone has NAT, the routers do not set the rule and warn in the log; `$cfmCheck` warns as well.
  An NTP redirect (`ntp`) of the VLAN does not apply to destinations on the internet, and a `limit` only throttles the
  upload to the internet (`$cfmCheck` warns).

**Networks behind the internet router (DR3.2.1).** The same problem occurs with private destinations that the internet
router reaches itself – typically a VPN to another site (Fritz!Box LAN-to-LAN WireGuard). From there the request comes
directly to the host; if it replies via the VIP, the router sees only this direction. Hosts with the internet router as
gateway are reachable, hosts with the VIP are not. Remedy: add the network to the list; each network creates another
`notrack` rule with this destination:

```
  "20"={…;"dhcpGw"=1;"asymRouting"={"internet";"192.168.99.0/24"}};
```

* A network needs no policy (the traffic passes uninspected, as with `internet`) and tolerates NAT of the zone into the
  internet. It must not be one of our own VLANs or the WG network of the admin peers (`$cfmCheck`: error).
* If a site link (8.17) carries the same network and its entry has a `pubkey`, the routers leave out the rule and warn:
  then both directions run via the router, and an untracked outbound path would break the connections from the tunnel.
  When moving from the internet router's VPN to the site link, the `pubkey` is therefore enough; clean up the list
  entry afterwards (`$cfmCheck` reminds you).

**Check.** `/ip/firewall/raw/print stats where comment~"cfm:raw"` – the counter rises with the upload of the hosts with
gateway VIP that do not follow a redirect (see above); `/ip/firewall/filter/print stats where connection-state~"invalid"` no longer rises with their traffic.
`$cfmShow` names the switch on the VLAN ("internet asymmetric", per network "<network> asymmetric").

**Going back.** Remove the key and release: the rule disappears, and hosts with gateway VIP no longer reach the
internet (switch them back to the internet router first). The clean end state is a separate transfer network for the
internet router (then the VIP is the gateway for everyone, also for a second internet connection); there the switch is
not needed.

### 8.14 DNS: view blocked queries and unblock (DN3.1, DN3.2, DN3.2.1)

The routers block ads and trackers according to `dns.rsc` (`adlists`, chapter 4). If a page breaks because of this,
there are three ways:

* **You as admin, permanently:** enter the domain in `dns.rsc` `allow`, `$cfmRelease` – applies on all routers.
* **You as admin, to look it up:** on the router `/log/print where buffer=cfmdns` (blocked: `done query: #<n> <name>`
  with no answer after it), or more conveniently the bookmarklet cfm-DNS with your admin user: it shows all clients.
* **The client itself, for a limited time:** with `self` in `dns.rsc` (setup below).

**Setup (once):**
1. In `dns.rsc` `"self"={"zones"={"lan"};"hours"=2}` (zones whose clients may do this; optionally `deny`: domains that
   never become free via self-service). `$cfmCheck` warns as long as the password is missing.
2. `$cfmRelease`. Afterwards the routers have the group `cfm-dns`, the user `dns` (still off), the script `cfm-dnsreq`
   and WebFig/REST from the zones.
3. `$cfmSecret key=user.dns value="…"` – one password shared by all clients. The manager distributes it in the next
   tick (`mgrTick`, after the routers' next status report), immediately with `$cfmSecretPush host=<router>` per
   router. Only then is the user `dns` enabled. If the password was already in the vault before, or a router lacks the
   password for passing on to the others after an update, the router requests it itself (`cfm-XDN003`) and the next tick
   delivers it.

**Login via https (optional, DN3.2.1):** By default the clients log in via http, the password crosses the VLAN
unencrypted. With certificates (8.20) it works via https under a name of its own:
1. In `self` additionally `"name"="dns";"addr"="192.168.20.2"` – a `name` without a dot gets the domain
   (`dns.<domain>`), `addr` is a fixed address all clients of the zones reach (with VRRP the VIP of their network). The
   routers create the A entry `dns.<domain>` → `addr`. Requirement: `tls` in `global.rsc` and `www-ssl` in `services`
   (otherwise `$cfmCheck` warns and it stays on http).
2. Enter the name in `extra_names` of the signer (`tools/cert-signer/`, README) and at the DNS provider
   `_acme-challenge.dns.<domain>` as a CNAME to the same target as the devices (`cfm-cert-signer.py --cnames` names
   the line).
3. `$cfmRelease`. Every router creates a new CSR with both names; its previous certificate stays active until then.
   Once the new certificate carries the name, the router applies about half a minute later (`cfm-XTL009`, follow-up run): the zones get
   `www-ssl` instead of `www`, the firewall opens the https port instead of port 80.

The clients then open `https://dns.<domain>/` instead of `http://<gateway>/`.

**For the clients** (to pass on):
1. Once, open `install.html` (from the admin, it is in `tools/editor/`) and drag the button "cfm" into the bookmarks
   bar.
2. Open `http://<gateway>/` – the router's address in your own network, with VRRP the VIP; with https
   `https://dns.<domain>/` – and click the bookmarklet
   "cfm", choose "cfm-DNS", log in as `dns`.
3. Tab **Blocked**: blocked names of the last minutes; tab **Queries**: the most frequent names; tab **Unblocks**: what
   is currently free and until when. The view shows only your own IP.
4. For a blocked name, "Request unblock"; shorten the name to the main domain if needed (`ads.example.com` →
   `example.com` unblocks all subdomains). The unblock takes effect immediately for `hours` hours; then reload the page
   (the browser may still have the block in its cache).

**What you see of it:** every unblock as a notification `ev=dnsreq` to `notify.url` (8.9), so in Home Assistant as a
notification. With your admin user you see all entries in the tab Unblocks and can make a temporary one **permanent**
(stays on this router; every apply reminds you to move it to `allow`) or **delete** it. Hardware test 2026-10-31
(hAP ax³ as VRRP master): unblock effective after 3 s, making permanent and deleting ok.

**Several routers (VRRP):** the router that accepts a temporary unblock passes it on to the other routers via REST
immediately (MGMT addresses from the inventory, user `dns`, http or https as for the clients; DN3.2.1): `cfm-XDQ011` on
it, `cfm-XDQ008` on the others, with the same expiry and without a second notification. A router that is unreachable
at that moment does not get it later (`cfm-XDQ010`). If it says `401`, the password in `/ppp/secret` `cfm:dnsui` does
not match: `$cfmSecretPush host=<router>`. The neighbor takes it over in the background, on a CRS3xx with a large query
log after about 10 s. Permanent ones (`dnsui:perm`) still apply only on the one router
– that is what `allow` is for.

**Important:** an unblock applies to all clients of the router. Clients with "DNS over HTTPS" in the browser bypass the router – it does not see their
queries, but does not block them either. Security: 10.

### 8.15 Graylog: central syslog, LibreNMS reads along (DU4.3, DU3.4)

Graylog collects the syslog of all devices, searches it and keeps it for different periods per stream – for example the
DNS query log (chapter 4, `dns.rsc` `log`) for only one week. LibreNMS shows the messages per device (device → Logs
→ Graylog). Tested with Graylog 7.0 (Data Node, MongoDB in the same container) and LibreNMS. As with LibreNMS, the
server gets a **second interface in the MGMT VLAN** (fixed address, no gateway); the syslog arrives only through it.

```
# global.rsc, then release
"syslog"="192.168.10.32";
# dns.rsc, if the query log should be included
"log"={"memory"=20000;"syslog"="yes"};
```

**Graylog, once in the web interface (port 9000):**

1. *Input:* System → Inputs → "Syslog UDP" → "Launch new input". Bind address = the server's MGMT address, port `514`
   (the package's systemd unit has `CAP_NET_BIND_SERVICE`), "Store full message" on, Time Zone as `tz` in
   `global.rsc` – RouterOS sends local time without a zone. Graylog 7 creates the input in setup mode: "Setup Input" →
   Default Stream → "Start Input"; afterwards it must show "Running".
2. *Read user for LibreNMS:* System → Users and Teams → "Create user", e.g. `librenms`, tick **Service Account** (no
   login to the web interface; basic auth on the API still works), role `Reader` (every user gets it automatically).
   In Graylog 7 `Reader` may not search (403) – the role for that exists only via the API, on the server (asks for the
   admin password):
   ```
   curl -u admin -H 'Content-Type: application/json' -H 'X-Requested-By: cli' \
     -X POST http://127.0.0.1:9000/api/roles \
     -d '{"name":"LibreNMS-Read","description":"Suche für LibreNMS","permissions":["searches:relative","searches:absolute","searches:keyword"],"read_only":false}'
   ```
   Then give the user the role `LibreNMS-Read` and share the Default Stream with it (Streams → "Share", Viewer).
3. *DNS log (optional):* System → Indices → "Create index set" (prefix e.g. `dns`, Data Tiering max. 7 days), then
   Streams → "Create stream" with this index set and "Remove matches from Default Stream". Rule (Streams → More →
   Manage Rules → "1: Intake" → "Create Rule"): field `message`, "match regular expression",
   `^\S+ (query from |done query: |local query: |\[adlist\])`. Do **not** share this stream with `librenms`, otherwise
   the DNS lines fill the routers' log pages. Volume: a router with many clients writes a few lines per second
   (measured ~4.6/s, ~270 MB index per day).

**LibreNMS** (on the server, as user `librenms`):

```
lnms config:set graylog.server http://<Graylog-Adresse>
lnms config:set graylog.port 9000
lnms config:set graylog.username librenms
lnms config:set graylog.version 2.1        # choice 2.0/2.1/other; 2.1 = "2.1 or newer"
lnms config:set graylog.timezone Europe/Berlin
lnms config:set graylog.match-any-address true
```

Enter the password in the web interface (Global Settings → External → Graylog), not on the command line.

**What arrives:** `source` is the device's identity, `level` the severity from the topic (warning = 4, info = 6),
facility `daemon`; the message starts with the identity. RouterOS does not transmit the topic itself – streams
therefore distinguish by text. RouterOS replaces umlauts and other non-ASCII characters with `?` when sending; cfm
therefore writes its log messages in ASCII (DU3.4). Configuration changes appear in the syslog with user and command;
RouterOS blacks out passwords and keys in them (10). LibreNMS assigns the messages via the sysName (case-insensitive).
**Test:** on a device `:log warning "Test Graylog"`; after a few seconds the line appears in LibreNMS at the device
(Logs → Graylog) and in Graylog under Search.

---

### 8.16 Setting up and checking wireless steering (DW2.4, DW2.5)

What `steer` and `minSignal` mean is described in chapter 4 (`wifi.rsc`). This section is about tuning on site and what
a test at one site showed (2026-11-08).

**Suggestions alone are not enough.** 802.11v only suggests neighbor APs to a client. Many clients ignore this: in the
test a laptop stayed at −84 on a 6 GHz AP for over 10 h, although the AP sent suggestions every 5 s. Without a join
threshold, clients also connect at −80…−87, even to an AP two floors down. So set `join`/`drop` per band (5/6 GHz) or
`minSignal`. `kick` has no effect on clients with FT.

**Proven values** (residential building, five APs, 2.4/5/6 GHz): 6 GHz `threshold` −72, `join` −65, `drop` −74, `hold`
60 s; 5 GHz `threshold` −74; `minSignal` −80 for 5/6 GHz; 2.4 GHz as the fringe with `join` −86…−88, `drop` −90…−92,
`hold` 2–3 min. Below about −80 dBm hardly any traffic was possible on 2.4 GHz. Setting looser values then brings no
connection, only longer sticking to the distant AP.

**Checking whether the suggestions go out:** log `wireless,debug` into a RAM buffer (on the CAPsMAN) – since DU3.5 via
`global.rsc` `"wifiDebug"={"<CAPsMAN>"=50000}` and a release (before, a manual entry), then:
```
/log/print where buffer=cfmwdebug and message~"transition"
```
`all 3 transition requests sent` means: three suggestions sent, the client stayed. **With `count=unlimited` it only says
`0 transition requests sent`**, even when suggestions go out – for tests set `count` to a number (e.g. 15). Whether the
client receives them and why it declines is shown only by a log on the client (e.g. wpa_supplicant in debug mode); on
the air the suggestions are encrypted with PMF, and with WPA3 (SAE) they cannot be decrypted from the passphrase.
Afterwards empty `wifiDebug` again and release.

**If a Samsung phone never gets suggestions** (no line `transition requests`, no kick, although it stays below
`threshold` for a long time): One UI switches off 802.11v per SSID by itself if it suspects a compatibility problem.
You can see this under Settings → Connections → Wi-Fi → Intelligent Wi-Fi → Connectivity Labs (hidden, appears after
tapping the version number several times) → "Enhanced Wi-Fi compatibility": "BTM option changed" for the SSID. Switch
it off and reconnect the wireless – after that, suggestions arrived in the test and the phone followed them via FT. It
was probably triggered by a night with `count=unlimited` (suggestions every 5 s, all ignored); so limit `count`.

**Range at the fringe:** the radios with wifi-qcom cannot do 802.11b. Their beacons go out at 6 Mbit/s or more, so an
old AP with 802.11b (1 Mbit/s) remains visible at the fringe for a few dB longer. This cannot be configured.

**WPA3-only** (`"sec"="wpa3-psk";"pmf"="required"`): in the test no client failed permanently. Linux with
NetworkManager asks for the password again after the change, because the stored profile is still set to WPA2. After
entering it, it connects. Check beforehand which clients already connect via WPA3 (`auth-type` in
`/interface/wifi/registration-table print detail` on the CAPsMAN, e.g. `ft-wpa3-psk`): a device that can only do WPA2
no longer even tries afterwards and does not show up in any log.

### 8.17 Linking sites: WireGuard site-to-site link and DynDNS (DR4.3, DR4.4)

Two sites with their own manager, both behind an internet router (e.g. a Fritz!Box), reach each other through a
WireGuard tunnel between their routers. Requirements: VLAN IDs (networks `192.168.<VID>.0/24`) that do not overlap, one
public name per site (DynDNS) and a UDP port forwarding to the VIP of the WAN VLAN or to the router.

**Data** (`wireguard.rsc`, both sites mirror-inverted; here A = `a`, B = `b`):

```
"self"={"name"="a";"ddns"={"type"="dyndns2";"url"="https://update.dedyn.io/nic/update";"name"="a-wan.example.net"}};
"sites"={"b"={"pubkey"="<wgsitepub of B>";"endpoint"="b-wan.example.net:13232";
                "nets"={"192.168.99.0/24"};"domain"="b.example.net";"dns"="192.168.99.2"}}
```

and in `global.rsc` the policy: `"b"="lan,iot"` (what B reaches here) and `"lan"="…,b"` (where your own LAN may go).
`mgmt`↔`mgmt` deliberately not (decision 2026-11-11); router↔router (DNS forwarding, keepalive) always works.

**Order:**

1. DynDNS: enter `self.ddns` – `type="cloud"` (MikroTik cloud, no account: every router registers
   `<serial number in lowercase>.sn.mynetname.net`, needs UDP 15252 to cloud2.mikrotik.com; if all routers of a site
   are behind the same internet router, each of these names points to the same public address, and the other side
   uses that of the usual master) or `type="dyndns2"` with `$cfmSecret key=ddns.auth value="user:password"`; UDP port
   forwarding of `port` (default 13232) on the internet router to the VIP of the WAN VLAN (or the router).
2. `sites` with `nets`, `endpoint`, `domain`/`dns` of the other side, **`pubkey` empty at first** (warning, not an
   error), extend the policy → `$cfmRelease … all=yes`. Without `pubkey` the site is only prepared (DR4.3.1):
   interface, key, zone and port forwarding are created, routes and DNS forwarding are not – an existing path to these
   networks (e.g. a VPN of the internet router, 8.13) stays untouched until step 3. The first release creates `wg.site`
   and shows `wgsitepub` in `$cfmShow host=<router>` (or `meta/vault.dat`). As with `wg.admin`, after a framework
   update it takes two releases (the first brings the manager library), then `$cfmSecretPush`.
   **If the path runs via a VPN of the internet router until then** (e.g. the LAN-to-LAN VPN of the Fritz!Boxes), add
   `"via"="wan"` at both sites (DR4.3.2): the routers then already forward `domain` to `dns` (via their default route,
   i.e. the internet router) and accept DNS (port 53) from `nets` on the WAN too – otherwise they drop queries from the
   other site, because the internet router's LAN is their WAN. With VRRP and a fixed WAN gateway, the table `cfm-wan`
   and mangle rules in `output` come with it: they send the VIP's answers to `nets` out via the WAN gateway (otherwise
   RouterOS loses them, TODO 128). No warning; `$cfmShow` names the state and leaves out the route suggestion of
   step 4. From the `pubkey` on (step 3) `via` has no effect any more (note in `$cfmCheck`) and can go.
3. Enter the other side's `wgsitepub` as `pubkey` → release. Same on both sides: the tunnel is up as soon as both peers
   have resolved their endpoints (`cfm-wgsite` every 2 min; `/interface/wireguard/peers/print` shows
   `last-handshake`). From now on the routers route the other side's networks through the tunnel. If the path used to
   run via a VPN of the internet router, switch that off in the same step (otherwise the outbound and return paths use
   separate tunnels); an `asymRouting` entry for the same networks then has no effect (8.13) and can go. Going back:
   VPN on again, empty `pubkey`, release.
4. Clients that use the internet router as gateway (Fritz!Box LAN): static routes there to the other side's `nets` via
   the VIP/the router – `$cfmShow` names the suggestion. Without them such clients do not answer; cfm deliberately does
   not set these routes (only on its own routers, devices with their own exit included).

**What happens:** interface `wg-site-<name>` in `Z-<name>`, peer with `allowed-address` = `nets`, keepalive 25 s; routes
to `nets` via the interface (distance 1) and with VRRP via the MGMT VIP (distance 10) – on backups the tunnel is off
(on-master/on-backup like `wg-admin`), and the VIP route applies there; `dst-nat` VIP:port to the master's own address;
FWD entry `domain` → `dns`; the router resolves endpoint names via the first upstream (not via its own DNS, which sends
the other side's domain into the tunnel). The script `cfm-ddns` (scheduler) reports its own address only when it
changes, log `cfm-XDD006 DynDNS: <name> -> <ip>`; warnings on `badauth` or similar.

**Check:** `$cfmCheck` (names, networks, ports, endpoint, `domain`/`dns`), `/interface/wireguard/peers/print`
(handshake, `current-endpoint-address`), `/ip/route/print where dst-address=<network>` (active via tunnel or VIP), ping
from the LAN, `:resolve <name>.<domain of the other side>` on the router. Lab: `e2e-vrrp.sh` steps 5d, 6, 7, 12.

### 8.18 Allow rules for cloud devices: build the list from a capture (DR2.8, DR2.9)

An IoT device should go into the isolated VLAN but needs its cloud. Instead of opening the whole zone, the device gets
its own list on its lease:

1. **Capture:** `$cfmSniff host=<router> lease=<name> duration=2h` (DU2.3; restart and operate the device once during
   this, app login included). When the time is up, the file is in `sniff/` on the manager (`scp`). Without a cfm router,
   the Fritz!Box capture works too (`http://fritz.box/html/capture.html`).
2. **Evaluate:** `tools/pcap-targets.py <file> --mac <MAC> --leases site/leases.rsc --list <name>` shows per device DNS
   queries, TLS server names (SNI), HTTP hosts and connections and proposes an `allow` list. Many names under one
   domain (`a3-eu.lifeaiot.com`, `m3-eu.lifeaiot.com`, …) → combine them as a domain: `"*.lifeaiot.com:tcp/443,8883"`.
   Fixed addresses or networks as before.
3. **Enter:** `global.rsc` `allow` → `"<name>"={…}`; `leases.rsc` → `"allow"={"*<name>"}` on the lease (`*` =
   masquerade into the internet). The zone itself keeps its policy (e.g. `iot` without internet). `$cfmRelease`.
4. **Check:** `/ip/firewall/address-list/print where list~"cfm-allow-<name>"` fills up as soon as the device resolves
   names of the domain (dynamic entries with expiry); `/ip/firewall/filter/print where src-address=<IP>` counts. If the
   device does not resolve via the router (its own DNS, DoH), the list stays empty – then only a fixed entry or the
   zone helps.

Notes: a `*.domain` entry applies to all list users of the same domain; the DNS answers bypass the ad lists (the domain
is allowed). `address-list-extra-time` is set to 30 min because devices keep addresses longer than the TTL. If the
device later changes zone or address, the rule moves with the lease.

### 8.19 Planning wireless channels (DW3.9.2, DW3.9.3)

A good channel plan weighs four things: **power** (how far an AP reaches), **width** (throughput per AP),
**interference** (foreign networks and our own APs that hear each other) and **DFS** (waiting time and channel changes
on radar). Tools: `$cfmChannels` (channel and power per AP, live), `$cfmWifiScan` (measurement and proposal), in the
cfm editor the buttons "Channels" and "Wireless scan" (apply the proposal into `wifi.rsc`) and, for measurements at the
fringe, `wifiDebug` (`global.rsc`, chapter 4).

#### The 5 GHz sub-bands (EU, `country=Germany`)

| Range (MHz) | Channels | Maximum (EIRP) | DFS | Note |
|---|---|---|---|---|
| 5150–5250 | 36–48 | 23 dBm | no | indoors only; the only 80 MHz block without DFS at full power |
| 5250–5350 | 52–64 | 23 dBm | yes, CAC 60 s | indoors only |
| 5470–5725 | 100–140 | 30 dBm | yes, CAC 60 s; 5600–5650 (120–128, weather radar) 10 min | 80 MHz: 100–112, (116–128 weather radar); 132–136 only up to 40 MHz, 140 only 20 MHz |
| 5725–5850 | 149–165 | 14 dBm | no | 9 dB less than 36–48, 16 dB less than 100–140 |
| 5945–6425 (6 GHz) | 1–93 | 23 dBm | no | WPA3 with PMF only; hardly gets through walls |

RouterOS sets the limits itself (`country`). `$cfmCheck` rejects blocks above 5725 MHz (DW3.8).

#### Power: at the connector, antenna gain, EIRP

* `monitor` shows `tx-power` **at the antenna connector**. RouterOS keeps `tx-power` + built-in antenna gain
  (`min-antenna-gain` of the radio: hAP ax³ 6 dB, hAP be³ 8 dB on 5 GHz) below the limit of the sub-band. A hAP ax³ on
  5745 therefore shows 8 dBm (= 14 EIRP), on 5500 24 dBm (= 30 EIRP). `$cfmChannels` shows the calculation in the
  column `dBm` (`8+6=14`), `$cfmWifiScan` in the line "Power before the scan".
* **More power at the AP mainly helps in one direction.** The phone still transmits quietly; the signal the AP reports
  from the client (registration table, `$cfmFind`) hardly changes. What improves is reception and rate at the client:
  at one site (19.11.), after the change from 14 to 30 dBm EIRP, the AP still heard a phone at the front door at
  −77 to −82 dBm, but sent to it at 69–103 Mbit/s instead of letting it drop to 2.4 GHz; the connection only broke at
  −87 dBm. So judge success by the rate AP → client (`tx-rate`) or by a measurement on the client.
* **Rule of thumb:** an AP at the edge of coverage (driveway, garden, garage) belongs in a block with plenty of power –
  100–112 (DFS, 30 dBm) or 36–48 (23 dBm) –, not on 149–165. Put only APs there that are meant to transmit quietly, or
  when the other blocks are already taken by our own APs that hear each other.
* A radio that can do less than the limit (hAP ax²: 18 dBm at the connector on all 5 GHz channels) is only visible to
  the proposal if it was already measured below a limit; otherwise the proposal assumes headroom, but weights it only
  at 1 per dB ("headroom up to 30 assumed, counts 1 per dB"). It is proven only by a measurement in the sub-band (e.g.
  24 + 6 = 30 on 5500). For radios that can do less, set `txPower` to their maximum.
* An AP on 149–165 is measured there at the limit of 14 dBm. Up to 23 dBm the proposal counts this as measured
  (DW3.9.4), so it proposes a block with 23 or 30 dBm, DFS included. At one site (13.12.) a client in the next room did
  not see a cAP on 5745 (8 dBm at the connector) at all, but did on 5260/80 (16 dBm) with 70 %.

#### DFS: waiting time and radar

* **CAC** (Channel Availability Check): after every start of the radio on a DFS channel – reboot, `cfm-reprov`, new
  channel, in the local fallback – it listens for at least 60 s (weather radar 10 min) before it transmits. During that
  time 5 GHz is silent on this AP, and the clients move to 2.4 GHz or other APs. `monitor` shows `/D` meanwhile.
* **Radar:** if the radio detects radar, it leaves the channel and avoids it for 30 min. You can tell by `$cfmChannels`
  showing a channel other than the pin (or a new warning "multiple"); search the syslog (Graylog) for `radar`. Airport
  surveillance radars mostly transmit in the S band (2.7–2.9 GHz), not at 5 GHz; on 5 GHz DFS mainly protects weather
  radar (5600–5650, `dfs` `1min-cac` leaves it out) and some other radars. False alarms happen. If an AP jumps often,
  put it on 36–48.
* **When DFS pays off:** when an AP has to reach far (fringe, outdoors) or more separate 80 MHz blocks are needed than
  36–48 offers. Not for every AP: a CAC or radar then hits many at once. Well distributed: at most one DFS AP per area;
  its neighbors without DFS catch the clients during the CAC.
* The proposal charges DFS at APs with a local fallback with 20 (weather radar 60) – about as much as 7 dB of measured
  power (3 per dB), but much more than 7 dB of merely assumed headroom (1 per dB). The line "Shares" shows what tipped
  the balance.

#### Procedure

1. **Before:** foreign wireless networks that are meant to stay are running; old networks that were switched off are
   off. After the last release with a wireless change, wait ~5 min (right after connecting, `monitor` reports
   unreliably).
2. **`$cfmChannels`** (editor: "Channels"): is every AP live (`*`) on its pin? Is the power plausible (e.g. not 14 dBm
   EIRP on a fringe AP)?
3. **`$cfmWifiScan band=5`** (editor: "Wireless scan", band 5 GHz). Per AP ~10 s without 5 GHz – not at peak time.
   Read: foreign networks per frequency, own neighbors, "Power before the scan", "Current", the plans "wide" and
   "robust" with their shares. For comparison without a new scan: `data=yes all=yes` (all EU channels, also DFS outside
   the pool).
   **With DFS the scan takes longer (DW3.9.3):** first the APs without DFS scan, then those on DFS, last those on
   weather radar. After each DFS AP the scan waits until the radio transmits again (line "waiting for the end of the
   CAC", at most 90 s, on weather radar 11 min), otherwise the following APs would not hear it. With three DFS APs,
   that is about 3–4 minutes more. If an AP reports **0 networks** although other APs hear foreign networks, a "Note"
   says so. The proposal then calculates for it with its neighbors' foreign networks instead of free spectrum. Measure
   that AP again on its own afterwards: `$cfmWifiScan band=5 host=<AP>`.
   Then `band=6`; 2.4 GHz only once no legacy devices need a network of their own any more.
4. **Decide:** "wide" or "robust" (8.7), DFS or not (above), fringe APs with full power. A pin outside the pool (from
   `all=yes`): add the channel in `channels` → `"5"` → `freq`.
5. **Apply:** in the editor the button "Apply wide" or "Apply robust": replaces only the scanned band per AP in
   `wifi.rsc`, the other pins stay, and the old entry remains as a comment below the array to go back to. Save,
   "Check", "Dry run" for the CAPsMAN, "Release (Ring 0)", on through the rings. If the CAPsMAN reports "CAP radio …
   outdated", run `/system/script/run cfm-reprov` there. Without the editor: insert the line `"radios"=…` by hand.
6. **Check:** `$cfmChannels` (all on the new plan, no warning "multiple"), DFS channels after the CAC; a walk with the
   phone through the fringe areas. For rejections and disconnects at the fringe: switch on `wifiDebug` on the CAPsMAN.
7. **Observe:** `$cfmChannels` for a few days (radar), feedback from the users. Going back: insert the fallback line,
   release, `cfm-reprov`.

#### Measuring at the edge of coverage

* Connecting at the fringe: bands with a disconnect threshold accept clients down to `join`; `minSignal` does not apply
  there (chapter 4, `wifi.rsc`). RouterOS logs rejections only under `wireless,debug` – so switch on `wifiDebug`, then
  `/log/print where buffer=cfmwdebug`.
* Measure both directions: the AP side from the registration table (signal = uplink, `tx-rate` = downlink rate), the
  client side with an app or a script on the device (received signal strength, link rate). Only both together show
  whether a drop is due to the AP (uplink) or the client.
* Measure on several days before loosening `join`/`minSignal`: humidity itself hardly attenuates over a few dozen
  meters, but wet foliage, fogged or wet windows and people in the way do, and clients behave differently depending on
  battery and power-saving state.

### 8.20 Certificates for WebFig and API (DS3.6)

With `tls` in `global.rsc`, every device gets a certificate from a public CA (e.g. Let's Encrypt) for `<name>.<domain>`
(name in lowercase) and attaches it to `www-ssl` and `api-ssl`. Browsers and Home Assistant trust it without an
exception – provided the name is used (`https://ap1.site.example.org`), not the IP address: no public CA issues
certificates for private addresses.

**Procedure.** The device creates key and CSR itself; the key never leaves it. The manager fetches the CSR with the
status (`state/<name>/tls.csr`). A **signer** outside RouterOS – a Linux host with certbot and acme-dns, template in
`tools/cert-signer/` – reads the CSRs via SSH as user `cfm-cert`, has them signed via DNS-01, provides the certificates
via HTTP and starts `cfm-cert-pull` on the manager. The manager fetches them, rewrites the manifests and triggers the
devices; each device takes its certificate only if it matches its key. When it is valid for only `renew` more days
(default 30), the device creates a new key and CSR – the renewal then runs by itself.

**Setup.**

1. Set up the signer (`tools/cert-signer/README.md`): hook, configuration, SSH key, HTTP service, timer. For every
   device name, create a CNAME `_acme-challenge.<name>.<domain>` to the signer's acme-dns subdomain (one shared account
   for all devices; `cfm-cert-signer.py --cnames` lists the known names).
2. Store the signer's public key as `work/authorized_keys.cfm-cert`.
3. `global.rsc`: `"tls"={"signer"="http://<signer>:8080";"from"={"<signer-ip>"};"services"={"www-ssl";"api-ssl"}}` and
   add the services to `services`, e.g. `"www-ssl"=443;"api-ssl"=8729`. The signer needs a path to the manager (SSH)
   and the manager one to the signer (HTTP); `base` opens SSH on the manager only for `tls.from`.
4. `$cfmRelease`. After the apply, every device creates its CSR; after the next manager tick at the latest it is on the
   manager (`$cfmCollect` fetches immediately), and the signer fetches it on its next run.
5. `$cfmTlsStatus` shows name, remaining days and state per device; `ok` = certificate active. With `notify.url` the
   manager reports a TLS error or a certificate that expires in less than `notify.tlsWarn` (14 days) (`ev` `tls`, 8.9,
   DS3.6.1).

**What the signer may do.** `cfm-cert` has only `ssh,read` (no `write`, no `ftp` – that would be write access to all
files), logs in only with a key and only from `tls.from`. It can read CSRs and start the script `cfm-cert-pull`, which
with `dont-require-permissions` fetches only from the fixed address `tls.signer`. The device rejects a wrong or foreign
certificate (no matching key), the old one stays active; `$cfmTlsStatus` and the log name the reason.

**Limits.** `www` (HTTP) stays as long as it is in `services` – switch it off only when all devices report `ok` (on
routers `www` also serves DNS self-service, DN3.2). The names must resolve internally: the routers answer
`<name>.<domain>` themselves (DN1.1). Only the next CSR renews the key; after a reset the device creates a new one by
itself.

### 8.21 NetBox: planning and comparing (DT2.3)

You plan devices, cabling, ports, VLANs, prefixes and addresses in NetBox (from 3.7, also 4.x up to 4.6).
`tools/netbox-compare.py` compares this plan with the desired state in cfm and the actual state on the devices and
names the differences. You apply them yourself: in the cfm editor or in the site data, like any other change. NetBox
writes nothing into cfm (DT2.2).

**How it fits together.** There are three states: the **plan** in NetBox (what should be, from the planning point of
view), the **desired state** in cfm (site data or the last release) and the **actual state** on the devices (status and
export that the agent reports to the manager). The tools run on a computer with access to NetBox (REST API, token) and
to the primary manager (SSH); none of them changes anything on the devices themselves.

| Tool | Direction | Writes | Token |
|---|---|---|---|
| `netbox-import.py` | cfm → NetBox, once at the start | NetBox (only new objects and empty fields) | with write permission |
| `netbox-import.py --live` | actual state → NetBox, regularly | only the actual-state fields `cfm_live_*` | with write permission |
| `netbox-compare.py` | compares plan, desired and actual state | nothing | read-only |
| `netbox-adopt.py` | NetBox → site data | only with `--write`, into the local overlay | read-only |
| custom script `cfm_abgleich.py` | like the comparison, from NetBox | nothing | none (database), SSH as `cfm-netbox` |

The options are English since cfm 0.9.0 (DG1.7.2): `--write`, `--live`, `--adopt-plan`, `--overwrite`,
`--read-only`, `--insecure`, `--save-plan`, `--all`, `--type-yaml`, `--vrf-net`, `--diff-file`. The old German ones
(`--schreiben`, `--ist`, `--plan-uebernehmen` …) worked with a warning up to 0.9.x, no longer since 1.0.0. Since 0.9.1
the names are English too: `netbox-compare.py` (up to 0.9.0 `netbox-abgleich.py`) and `netbox-adopt.py`
(`netbox-uebernahme.py`); the old files are gone since 1.0.0 – switch timers, scripts and `"tool"` in
`/etc/cfm-netbox.json` to the new names. The actual-state fields are named `cfm_live_*`, `--json` returns English keys (`area`, `kind`, `object`, `text`).

**Introduction at a site**, step by step (run this way at the second site against NetBox 4.6, TEST-STATUS):

1. NetBox: from 4.5 set `API_TOKEN_PEPPERS` (see *Creating a token*). Import the device types of the MikroTik devices
   from the Device-Type-Library; the import creates the site, custom fields and missing types (slug = `--site`). The
   media folder (`/opt/netbox/netbox/media`, a volume in the Docker image) must belong to the user of the NetBox
   process, otherwise types with a photo can no longer be deleted (`Permission denied`).
2. Create a token **with** write permission, read a dry run of `netbox-import.py` without `--write`, then run it
   with `--write`. If another site already uses the same networks (onboarding, WireGuard admin), the dry run says
   so: then use `--vrf`/`--vrf-net` (see *Initial import*). A second run shows nothing new.
3. Block or delete the write token, unless `--live` is meant to run regularly (then a separate token for it).
4. `netbox-compare.py` with the read-only token: right after the import 0 deviations. Read the notes (`!`): missing
   `links` (ready-made line for the host file), disabled ports, devices outside cfm, devices without an actual state,
   cables at a patch panel (rear/front port: the path behind it is not compared). The comparison matches neighbors
   regardless of upper/lower case, a DNS name also by its first label (`host.example.org:LAN` = device `host`,
   interface `lan`); a neighbor without a name (a PC, say) matches by its MAC if the interface at the other cable end
   carries it in NetBox – the import matches it the same way. If a switchable port (`portSwitch`) is in its `alt` profile right now, that is no pending
   release: `--all` shows it as info "switched"; NetBox keeps the intended state.
5. From now on you plan in NetBox. Changes always go through the site data: `netbox-adopt.py` shows the proposal,
   `--write` writes it into the overlay, then `git diff`, `upload-seed.sh --site`, `$cfmCheck`, `$cfmRelease`.
   Then compare again. The other way round: what you change directly in cfm shows up in the comparison as a deviation
   until it is added in NetBox (or `--live --adopt-plan` creates it).
6. Optional: comparison at the push of a button in NetBox (*Triggering from NetBox*, `tools/netbox/README.md`), `--live`
   via a timer.

**Preparing NetBox.** One site per cfm site. Device names as in the inventory. Three custom fields (type text):

| Object | Field | Content |
|---|---|---|
| Device | `cfm_role` | roles as in the inventory, e.g. `switch,manager` (without `base`) |
| Device | `cfm_port_default` | profile like `portDefault` in the host file, e.g. `access:20` |
| Interface | `cfm_port` | profile as under `ports`, e.g. `trunk`, `trunk-ap`, `access:30`, `hybrid:177`, `wan`, `off` |

An Ethernet port without `cfm_port` inherits `cfm_port_default` (as in cfm, not for bond slaves). Bonds are interfaces
of type LAG; the slaves point to them with `lag`. Ideally you also maintain the 802.1Q mode (access, tagged, tagged-all
with untagged/tagged VLANs) – the comparison checks whether it matches the profile. Cables between interfaces; the site
link as a tunnel with the name of the site from `wireguard.rsc` (`sites`); `wg-site-<name>` also works. Plan the
addresses completely: MGMT (primary IPv4), gateways and VIPs (role VIP or VRRP if they are on several routers), the
routers' real addresses (`.250+routerId`), onboarding, fixed leases with DNS names (`<name>` or `<name>.<domain>`) and
the WireGuard addresses.

**Creating a token.** The tool only reads; a token without write permission is enough. In NetBox, in the user menu at
the top right, "API Tokens" → "Add a Token" (4.x; in 3.7 under "Profile"), "Write enabled" off, optionally an expiry
date and "Allowed IPs" (the computer the tool runs on). From 4.5 the token starts with `nbt_` and is visible only when
it is created – copy it right away. If NetBox reports that no peppers are defined, `API_TOKEN_PEPPERS = {1: '<at least
50 characters>'}` is missing in `configuration.py` (value e.g. from `generate_secret_key.py`, not `SECRET_KEY`; keep it
safe, without it the tokens are invalid); then restart NetBox. If you create a separate user for this (e.g.
`cfm-abgleich`), give it read permissions (view) on sites, devices, device types, interfaces, cables, VLANs, prefixes,
IP addresses and tunnels. Store it readable only by you:

```bash
install -m 600 /dev/null ~/.netbox-token && nano ~/.netbox-token      # only the token, one line
```

**Comparing.**

```bash
tools/netbox-compare.py --netbox https://netbox.example --token-file ~/.netbox-token --site <slug> --manager admin@<manager>
```

Instead of `--token-file`, `NETBOX_TOKEN=…` also works. If NetBox has its own or a self-signed certificate (the Docker
image brings one for `localhost`), pass the CA with `--ca <pem>`; `--insecure` switches the check off (only in your own
network). To read only NetBox, without the manager: `--save-plan plan.json` without `--manager`.

The tool starts `$cfmNetbox` on the manager: the manager evaluates its site data (default: the last release;
`--ver 0` = `work/`, i.e. including changes not yet released) and stores them under `state/`. The tool fetches them
together with the status and the export of each device and compares. `✘` is a deviation between NetBox and cfm or the
device, `!` a note, e.g. "links missing in host file" with a ready-made line, or "release not yet applied" when a
device deviates from the desired state. A device that has not reported anything yet is missing in the actual state
(`no actual state from device`). A port that BPDU guard has blocked is named by the comparison as the deviation "blocked
by BPDU guard on the device" (TODO 100). Devices without `cfm_role` (servers, NAS …) are only a note; ports without an
Ethernet type that cfm does not report (e.g. USB from the Device-Type-Library) are left out of the comparison (DT2.7).

**Initial import.** Once at the start, `tools/netbox-import.py` transfers the state of cfm to NetBox; after that you
maintain it there. It reads the same data as the comparison and creates what is missing: the three custom fields, site,
manufacturer MikroTik, device types (the model the device reports) and device roles (router, switch, access point,
manager), VLANs, prefixes, devices with serial number and `cfm_role`/`cfm_port_default`, interfaces (Ethernet ports,
bonds as LAG, VLAN, VRRP and WireGuard interfaces with addresses) with `cfm_port` and 802.1Q mode, cables (from `links`,
otherwise from LLDP/MNDP), all addresses (on the interface, MGMT as primary IPv4 with DNS name, VIPs of several routers
unassigned with role VRRP, fixed leases with DNS names) and the site link as a tunnel. It neither changes nor deletes
anything that exists, it only fills empty fields; a second run creates nothing more. Ports that inherit `portDefault`
get no `cfm_port`, so that they keep following `cfm_port_default`.

**Cables to devices outside of cfm** (servers, NAS, internet router; TODO 112): The import does not create devices
without `cfm_role`; that stays with you (type, role, site). If they already exist in NetBox, it creates the cable when
the neighbor matches unambiguously: via `links` (`"ether7"="pve1:lan"`) or LLDP/MNDP with the name of the device (full
or first label of the DNS name) and exactly one interface of that name (upper/lower case ignored); without a match, or
if the neighbor reports no name (PC), via its MAC on the NetBox interface. Both ends must be free. If a port reports
several neighbors (a switch without cfm behind it) or nothing matches unambiguously, the import says so with `!` and
creates no cable.

```bash
tools/netbox-import.py --site <slug> --manager admin@<manager>                                  # only the plan from cfm
tools/netbox-import.py --site <slug> --manager admin@<manager> --netbox https://netbox.example \
  --token-file ~/.netbox-token-rw                                                                # dry run
tools/netbox-import.py … --write                                                             # create
```

Without `--write` the tool only reads NetBox and shows with `+` what it would create and with `~` what it would
add. To write you need a separate token **with** write permission. Delete it again after the import; the comparison
gets by with the read-only one. Ideally create the device types from the NetBox Device-Type-Library (with interface
templates) beforehand: the tool takes an existing MikroTik type with the same model or part number, otherwise one whose
model starts with the device's name. It compares with `board-name` and the RouterBOARD model that the agent has also
reported since 2026-11-25 (`rb`, e.g. `C52iG-5HaxD2HaxD` for the hAP ax², `C52iG-5HaxD2HaxD-TC` in the library). If
several match (e.g. `…RM` and `…IN`), it takes the first and says so; a match via `rb` takes precedence. If a type is
missing (e.g. hAP be³, CHR), it creates it, with interface templates from the physical ports of the first device (type
guessed from the name: `ether` = 1000base-t). `--type-yaml <directory>` additionally writes a draft per new type in the
library's format – a basis for a pull request, to be completed from the data sheet (speed, PoE, wifi, power supply). A
device that has not reported anything yet arrives only with its MGMT address on `vlan<mgmtVlan>`.

**Networks that several sites use identically** (e.g. onboarding VLAN 88, WireGuard admin, DT2.6): if the prefix
already exists globally at another site, the import skips it together with its addresses and names the option. With
`--vrf <site> --vrf-net 192.168.88.0/24 --vrf-net 192.168.250.0/24` it creates these networks and their addresses in
a separate VRF; everything else stays global. The comparison finds the VRF itself via the site's prefixes.

Then `tools/netbox-compare.py`: right after the import it should report no deviation.

**Regular update (`--live`, DT2.4).** After the initial import, `netbox-import.py --live` keeps the actual-state fields in
NetBox current, e.g. via a timer in the NetBox container (token with write permission):

```bash
tools/netbox-import.py --site <slug> --manager cfm-netbox@<manager> --read-only --key <key> \
  --netbox https://netbox.example --token-file ~/.netbox-token-rw --live                # maintain actual state, show the rest
tools/netbox-import.py … --live --adopt-plan                                      # also create new objects
```

* Actual-state fields (separate custom fields, only cfm writes them): `cfm_live_ros` (RouterOS) and `cfm_live_seen` (last
  status report, UTC) on the device, `cfm_live_neighbor` (LLDP/MNDP: `<device>:<port>`) on the interface; an empty serial
  number is filled in, a different one only reported. Only what has changed is written.
* The run shows new objects (device, port, cable, address …) like the dry run with `+`; `--adopt-plan` creates
  them and fills empty plan fields. Different plan values (e.g. another `cfm_port`) stay in NetBox and then appear in
  the comparison's report – the planning belongs to NetBox. Only when cfm is right (e.g. after a rebuild you made in the
  site data first) does `--overwrite` replace them with the values from cfm: `cfm_role`, `cfm_port_default`,
  `cfm_port`, 802.1Q mode including VLANs, LAG, DNS name, role and interface of an address, primary IPv4 (DT2.9). Each
  line `≠ … old -> new` names the old value; without `--adopt-plan` or `--write` it is only shown. The serial
  number always stays.
* Exit code 1 if the plan deviates.
* It also works inside NetBox without timer and token: the custom script *cfm actual state* (`tools/netbox/cfm_abgleich.py`,
  DT2.8) as a recurring job (*Recurs every*), set up like the comparison in `tools/netbox/README.md`.

**Applying the plan (NetBox → cfm, DT2.5).** What is planned in NetBox arrives in the site data as a proposal:
`tools/netbox-adopt.py` shows a unified diff against the site overlay, `--write` writes it there. NetBox itself
never writes into cfm – the change is applied only with `upload-seed.sh --site` and a release.

```bash
tools/netbox-adopt.py --overlay site-a --netbox https://netbox.example --token-file ~/.netbox-token --site <slug>
tools/netbox-adopt.py … --diff-file vorschlag.diff     # as a file (patch -p1 -d site-a < vorschlag.diff)
tools/netbox-adopt.py … --write                     # change the overlay, then git diff, upload-seed.sh --site
```

* `hosts/<device>.rsc`: `ports` from `cfm_port` of the interfaces, `portDefault` from `cfm_port_default`, `links` from
  cables between two devices with a host file. A LAG with members becomes a bond (DP2.1):
  `"bonds"={"<LAG>"={"slaves"="<members>"}}`; an existing entry keeps `mode`, `hash` and `primary`; its profile
  (`cfm_port` of the LAG) goes under `ports`. Members of a LAG do not belong under `ports` (note, DT2.9).
* `mlag.rsc`: a LAG with the same name on both nodes of a pair is an MLAG bond (DP2.2). New or changed ones are appended
  as a line `:set ($cfmMlag->"<pair>"->"bonds"->"<LAG>") {"id"=…;"ports"=…;"profile"=…}`; a new `id` is the highest of
  the pair plus one (comment above it: check). `peer-<pair>` is only compared.
* `wireguard.rsc`: a tunnel `wg-site-<site>` that exists only in NetBox as a commented-out proposal for `sites` (DR4.3),
  with `endpoint` from the termination's outside IP if maintained. You enter `pubkey` and `nets`.
* `leases.rsc`: addresses with DNS names in a prefix with a VLAN that belong to no cfm device and have a MAC (on the
  interface of the device or VM, otherwise `cfm-Lease <MAC>` in the description as after the initial import). Name =
  first label of the DNS name, address as host part; new leases go at the end of the VLAN block, a changed MAC/address
  in the line.
* `vlans.rsc`: VLANs that exist only in NetBox, as a comment proposal at the end – you decide zone, DHCP etc.
* Nothing is deleted; what exists only in cfm the tool names as a note. Comments and order stay. New devices (without a
  host file) you adopt as usual. Exit code 1 = proposal present.

**Triggering from NetBox.** The custom script `tools/netbox/cfm_abgleich.py` starts the comparison at the push of a
button in NetBox (*Customization → Scripts → cfm comparison*, choose the site). It reads the plan via the database, the
desired and actual state as user `cfm-netbox` from the primary manager. That user may only read and start
`cfm-netbox-run`; the script outputs desired and actual state as text (no SFTP). For this, put
`"netbox"={"from"={"<IP of the container>/32"}}` into `global.rsc` and the container's key as
`authorized_keys.cfm-netbox`; setup in the container: `tools/netbox/README.md`. The same from the command line:
`netbox-compare.py … --manager cfm-netbox@<manager> --read-only --key <file>`.

**Limits.** Cables to devices without LLDP/MNDP are seen only by NetBox and the host file. Addresses from DHCP (e.g. a
WAN with `dhcp`) are missing in the export. The path via `cfm-netbox` always evaluates the last release (no `--ver`).
Proposals for the site data come from `netbox-adopt.py` (see above).

### 8.22 Adding leases from outside (DN1.3)

A new container, a VM or an IoT device gets its fixed lease without anyone opening the cfm editor: a script on the
primary manager enters it in `work/leases.rsc`, checks it and issues a release.

**What the command does** (`$cfmLease add …`, from outside via the script `cfm-lease`):

* Without `mac` it picks a random, locally administered MAC (`02:…`) – you then set it on the guest. Without `ip` it
  takes the first free address above the DHCP pool, otherwise below it, never the gateway, `dhcpGw` or .251–.254.
* Name, MAC or IP already taken → abort, nothing changed. The same lease again (same name, VLAN, MAC) →
  `LEASE exists`, no release. An error from `$cfmCheck` about the new lease takes it out again.
* Release only if `work/` otherwise matches the last release – if there are other changes pending in the editor, the
  lease stays in `work/` and the admin makes the release (`RELEASE no (…)`). If `leases.rsc` is open in
  the cfm editor at that moment, it shows a notice with "Differences" and "Reload" (DT3.1.3). If all rings are on the
  newest version, the release goes to all of them, otherwise only to ring 0.
* `acme=yes` outputs the CNAME `_acme-challenge.<name>.<domain>` for acme-dns (target from `lease.acme`); you have to
  create it at the DNS provider yourself.
* `del name=<n>` removes a lease that is on a line of its own in `leases.rsc` (that is how `add` creates it: in the
  VLAN's block or, without a block, as an appended `:set` line); several leases on one line are deleted in the editor.
  `list [vlan=<vid>]` shows the leases. Afterwards run `pull-site.sh` so that the site overlay gets the current state.

The lines `LEASE …`, `RELEASE …`, `CNAME …` and `RESULT …` are a protocol that `tools/cfm-lease.sh` and the Proxmox
sweep evaluate: keywords (`ok`, `exists`, `removed`, `no`, `error`) are fixed English, reasons and errors are in the
language of the build.

**Setup.**

1. `global.rsc`: `"lease"={"from"={"<address of the caller>"}}`, for acme-dns additionally `"acme"="<fulldomain>"`.
2. Create the caller's key (`ssh-keygen -t ed25519 -N "" -f …`), store the public part as
   `work/authorized_keys.cfm-lease`, `$cfmRelease`.
3. Call: `tools/cfm-lease.sh -k <key> cfm-lease@<manager> add name=web1 vlan=30` or directly
   `ssh cfm-lease@<manager> ':global cfmLeaseArg "add name=web1 vlan=30"; /system script run cfm-lease'`.
   The output names `LEASE ok … ip=…`, `RELEASE v<N>` and at the end `RESULT ok` or
   `RESULT error: …`.
4. REST (e.g. Home Assistant): `"rest"="yes"` and `www-ssl` in `services`; password into the vault
   (`$cfmSecret key=user.cfm-lease value=…`); the secret push sets it on the primary (also after the user has been
   created anew; `$cfmCheck` warns as long as it is missing), then `CFM_LEASE_PW=… tools/cfm-lease.sh -r
   cfm-lease@<manager> add …` (POST `/rest/execute` with the same command).
5. Removing: `del name=<n>`; with `mac=<MAC>` only if the lease still has this MAC (that is how the Proxmox sweep works).

**Proxmox** (`tools/pve/`, instructions in `tools/pve/README.md`): `cfm-lease-pve.py` runs as a systemd timer every two
minutes and enters every guest with the tag `cfm` – name = VM name or the container's hostname, MAC and VLAN (`tag=`)
from `net0`, without a tag the VLAN from `VLAN_MAP`/`DEFAULT_VLAN`. It leaves out containers with a fixed address in
`net0`. For the Proxmox community scripts there is also the hook `cfm-lease-hook.sh` (`var_post_install` in
`/usr/local/community-scripts/default.vars`): it sets the tag on a new container and enters it immediately. If a guest
the tool has entered no longer exists anywhere in the cluster, the sweep removes its lease again (`del` with its MAC; a
migrated guest stays, a new guest with the same name keeps the lease; `DEL_GONE=no` switches this off).

**Limits.** The first DHCP request of a new guest may still get an address from the pool (release and apply take about
a minute); then renew the lease in the guest or restart it. If you only remove the tag from a guest, its lease stays
(`del` by hand). Only `net0` counts.

### 8.23 Lowercase file names: switching a site over (TODO 103, DM1.3.1)

Since the framework of 2026-11-30, the manager looks for `state/<name>/`, `meta/keys/<name>.pem` and
`work/hosts/<name>.rsc` only in lowercase. A site with names like `hAP-Flur` needs `tools/lower-names.sh` once during
the update, otherwise the manager would not find status, keys and host files. `$cfmCheck` reports an error (and the
release aborts) as long as these paths contain uppercase letters.

```bash
tools/upload-seed.sh admin@<primary> --overlay site --site     # host files are uploaded in lowercase (note)
tools/lower-names.sh admin@<primary> --dry-run                 # shows what will be renamed
tools/lower-names.sh admin@<primary>                           # reloads the manager modules, renames
# on the manager: $cfmCheck (no message about the spelling), $cfmRelease ...
tools/lower-names.sh admin@<backup>                            # once the backup manager has the release
tools/pull-site.sh admin@<primary> --overlay site              # overlay: hosts/ in lowercase (old names renamed)
```

* The script renames via SFTP (user with `ftp` permission, like `upload-seed.sh`). If a folder already exists in both
  spellings (the new manager has already written), the missing files move into the lowercase one and the old one
  disappears; two key files or host files with different content are reported as a conflict (exit code 1).
* `archive/v*` stays as it is: `$cfmRollback` to a version before that writes its host files into `work/` in lowercase.
* The users `cfmd-<name>` on the manager and the manifests (`live/m/<serial>.mf`) do not change; the devices notice
  nothing. A Git export of `state/` (hook) sees the folders in lowercase afterwards.

### 8.24 Enabling IPv6 (DR5.1, TODO 13)

Basic framework: the role `router` gives selected VLANs IPv6 with SLAAC, announces itself via router advertisement and
filters IPv6 like IPv4 according to the `policy`. No NAT, no DHCPv6 server.

1. **Choose the prefix.** Static: `global.rsc` `"ipv6"={"prefix"="2001:db8:5::/48";…}` (permanently assigned by the
   provider; the upstream must route the prefix to the router, `gw6` in the host file is the opposite direction).
   Dynamic: leave `prefix` empty and set `"wan"={…;"dhcp6"="yes"}` in the router's host file. The router obtains a
   prefix via DHCPv6-PD (Fritz!Box: in the IPv6 settings of the home network, let the DHCPv6 server assign prefixes to
   other routers, IA_PD; the wording depends on the FRITZ!OS version), pool `cfm-pd6`, and gives each VLAN a /64 from
   it, in the order in which RouterOS assigns them.
2. **Choose a ULA** (recommended): once, a random /48 from `fd00::/8`, e.g. with
   `printf 'fd%s:%s%s:%s%s::/48\n' $(openssl rand -hex 5 | sed 's/../& /g')`, entered as `"ula"`. Then every VLAN has
   a fixed internal address of the router (`<ULA>:<ID>::1`), and the RA names it as the DNS server; the clients then
   query the router's DNS (ad lists, DN3.1) over IPv6 as well.
3. **Enable VLANs:** `vlans.rsc` `"ipv6"="yes"` (subnet ID = VID as hex digits: VLAN 20 → `…:20::/64`) or your own ID
   (`"ipv6"="3a"`). With a `/56` only IDs up to `ff` fit, with a `/60` up to `f`; `$cfmCheck` reports what does not
   fit.
4. `$cfmCheck`, `$cfmRelease`. On the router: `/ipv6/address/print`, `/ipv6/nd/print`; on a client, the address from
   the prefix and the router's ULA as DNS server.

**Firewall:** block `fw6r` before `fw6` of the role `base`. Input: DNS and NTP from all zones, everything from the
`mgmtAccess` zones, with DHCPv6-PD the replies on the WAN (`udp/546` from `fe80::/10`). Forward: replies, ICMPv6, then
the `policy` – `"*"` (everything), `"wan"` (into the internet), zones, `mtupdate` and allow lists (`allow:…`, DR5.2).
Each allow list also gets its own IPv6 address list of the same name: RouterOS resolves host names there via AAAA,
entries `*.domain` are filled by the router's DNS with its answers. IPv4 addresses and networks in a list apply only
to IPv4; a list of IPv4 addresses only gets no IPv6 rule (the zone does not reach its targets over IPv6).
Then `local-forward` (your own rules) and a drop with log `cfm-drop6f`.

**Limits of the basic framework:** with VRRP (`routerId`) only the router with `routerId` 1 does IPv6, without
failover: if it fails, the clients have no IPv6 any more, IPv4 keeps running (`$cfmCheck` warns). Isolated VLANs
(`isolate`) cannot do IPv6 (the filter knows only IPv4). With only DHCPv6-PD and no ULA, the RA announces no DNS server
(the address from the pool can change); the clients then query via IPv4. Fixed leases, DNS names and allow lists per
client (DR2.9: address and MAC of the lease) exist only for IPv4.

## 9. Safety nets and emergencies

| Situation | Automatic | Your task |
|---|---|---|
| Error in a template | device aborts, rolls back via backup, reports `failed …` and marks the version as `bad` | fix the error, release again (the new version is not `bad`) |
| Device unreachable after the apply | watchdog rolls back after 5 min plus a few minutes of retries (in the lab ~10 min; if the apply is still running or hangs: one interval later, ~16 min, `cfm-APL074`), result `rollback-watchdog` | fix the cause (ports/VLANs) in the host file |
| Faulty version already in ring 0 | rings 1 and 2 do not get it | repair or `$cfmRollback ver=<N>` |
| Back to an old state | – | `$cfmRollback ver=<N> [all=yes]`. **Caution:** overwrites `work/` with the old state |
| Primary manager fails | devices keep running with their state; the backup keeps their SFTP users ready but locked (DS2.5), rejects their SSH attempts without a log entry (DS2.5.1) and delivers only after the promotion; if the primary is also the CAPsMAN, the APs keep transmitting in the local fallback (without FT between the APs) | for a longer outage `$cfmPromoteManager` on cm2 (unlocks the SFTP users and lifts the SSH block; the devices pull from cm2 immediately), then swap `managers` and release |
| Primary comes back | – | after a promotion, set up the old primary again as backup |
| One switch of an MLAG pair fails | dual-homed devices keep running via the other node (LACP, DP2.2; not yet checked on hardware) | replace or adopt the device (7.4), keep both nodes in the same ring |
| CAPsMAN fails | after ~10 s the APs keep transmitting with the local copy of the `master` SSID (further SSIDs only with `fallback="yes"`, DW1.12, checked on hardware); when it comes back, it takes over again | for a longer outage move the role `capsman` to another device (6.6) |
| Onboarding hangs | the session ends after `onboard.timeout`, the port falls back | `$cfmOnboardStatus`, log, if necessary `$cfmOnboardAbort` |
| Release stops with "check" | nothing was rolled out | fix the errors or deliberately use `force=yes` |
| RouterOS update fails | device stays on the old version, status `failed`, no further reboot | read the log on the device, `$cfmUpgrade cancel=yes host=<name>`, issue a new job |
| Both managers lost | – | Git copy (`work/`, `meta/`, `archive/`) onto a new manager, vault from `vault/*.bak` (with `vaultpw`); with `sshHostKeys` `pin` then `$cfmHostKeyRestore name=<old name>` |
| Primary replaced, devices check host keys (`pin`) | devices reject the new manager ("host key not trusted") but keep running with their state | on the new manager (vault from the backup manager or `vault/*.bak`) `$cfmHostKeyRestore name=<old name>`: old host key and user keys, the devices pull again |

On total loss: the vault backup is a complete, encrypted RouterOS backup of the manager. It is safest to restore it on
**identical** hardware. Whether all keys are carried over in the process has not been tested. Otherwise you have to
adopt the devices again (bootstrap or onboarding); their configuration then comes back from the archive.

---

## 10. Security

* **Trust model:** managers control devices via the user `cfm` with their key. Devices have only read access on the
  manager (group `cfm-dev`). Every manifest is signed with a device-specific key, files are checked via SHA-512. The
  manager reads the devices' reports only as data and never executes them.
* **Identity check:** before every secret push the device proves via challenge-response that it knows its device key
  (`ssh-exec` does not check host keys without `sshHostKeys`). A device that only pretends to have the IP gets no
  secrets. `$cfmRekey` renews device keys, for example on suspicion of a compromise.
* **Checking host keys (DS1.5.1, `"sshHostKeys"="pin"`, RouterOS 7.25 and later):** without it, anyone in the MGMT
  network can pose as a manager (downloads then fail at the signature) or as a device (`ssh-exec` of the manager
  without secrets). With `pin` the devices enter the host keys of the manager addresses from `managers` into
  `/ip/ssh/known-hosts` (comment `cfm:kh:m`, from the manifest), the managers additionally those of all adopted
  devices (`cfm:kh:d`, after every apply, enroll and key change) and of the Git host (`hook.hostKey`); then they
  switch the check on. Managers make first contact via the onboarding VLAN (`known-hosts-trusted-subnets`) and, at
  `$cfmEnroll`, with the given address until the device's key is settled (at most 30 min). `$cfmRekey … sftp=yes` and
  `$cfmTrust` pass new keys on at once. The vault holds the private host key of every manager (`hostkey.<name>`, at
  enroll and key change, otherwise `$cfmHostKeySave`); `$cfmHostKeyRestore` imports it on a replacement device
  (section 9). `$cfmCheck` refuses a release if no address from `managers` belongs to a manager with a host key
  (`cfm-CHK241`) – otherwise the devices would be cut off afterwards; if only one address lacks the key (e.g. a backup
  manager not adopted yet), it warns (`cfm-CHK244`) and the devices skip it. After a reset the check is on again on the
  device, the bootstrap switches it off until the first apply. Own entries in `known-hosts` under the addresses of the
  managers or devices are replaced by cfm. Introduction: set `pin`, `$cfmCheck`, release; back: delete the key and
  release (the entries `cfm:kh:*` disappear again).
* **Renewing SFTP/host keys (DS2.5):** `$cfmRekey host=<n> sftp=yes` (or `all=yes sftp=yes`, manager last) creates a
  new ed25519 host key on the device – it is also its SFTP key on the manager. Your SSH clients then report the host
  key as changed once (`ssh-keygen -R <ip>`). For a manager, the new key first goes to **all** adopted devices (user
  `cfm`); if one is unreachable, the command aborts and the old one remains valid. Afterwards `cfm` and the admin
  users from `users` have the new key, `$cfmTrust` removes the old one, and an existing `cfm-bootstrap.rsc` is
  rewritten. A Git host (`hook`) needs the new manager key by hand (`meta/keys/<manager>.pem`, convert with
  `ssh-keygen -i -m PKCS8 -f <file>`; with `sshHostKeys` `pin` it is already converted in
  `meta/hostkeys/<manager>.pub`). The backup manager takes over new device keys with its next mirror (after
  about 10 min at the latest); its device users stay locked until a promotion. It mirrors open RouterOS jobs
  (`$cfmUpgrade`) including the packages into its own storage – after a promotion the devices download there (space:
  as much as the packages of the open jobs).
* **Minimal firewall:** switches, APs and managers only allow replies, ICMP and connections from the management
  networks (MGMT, `mgmtAccess`, `mgmtExtra`), managers additionally DHCP for onboarding. MNDP with source `0.0.0.0`
  (bridge ports without an address, e.g. behind the NICs of a VM) is dropped silently (DR2.5), the rest is logged with
  a rate limit (`cfm-drop`) and dropped. For IPv6 on all devices: only replies, ICMPv6 and link-local from the MGMT
  VLAN. Routers keep their zone firewall.
* **Syslog (DU3.4):** it goes via UDP in plain text over the MGMT VLAN (8.15). Configuration changes appear in it with
  user and command; RouterOS blacks out passwords, passphrases, SNMP passwords and WireGuard keys. **Not file
  contents:** `/file/add`/`/file/set` with `contents=` end up in the log in full. cfm therefore never transfers keys as
  file contents (the rekey of a manager exports the host key anew) and copies the release archive via `/file/copy`.
  Your own `.post.rsc` and templates: no secrets via `/file/add`. If a release changes scripts (agent, manager library,
  SSID switch), `/system script set` with the whole source code also appears in the log; cfm scripts contain no
  secrets, and your own scripts should not either.
* **Neighbor discovery:** LLDP/MNDP/CDP also runs on access ports; end devices see model, version and identity of the
  switch (a deliberate decision for the network map).
* **PPSK:** passphrases are only in the vault and arrive via secret push. Whoever knows a passphrase lands in its VLAN;
  hand them out like keys and limit guest passphrases with `expires`.
* **Protect the manager:** whoever controls the manager controls the fleet. Physical protection, few admins, access
  only from the MGMT network.
* **Factory user `admin`:** after the onboarding reset it has the sticker password again, on older models an **empty
  password**. With `adminUser="disable"` (default) cfm disables it as soon as one of your own users from `users` is
  active on the device, never before. After a secret push this happens immediately, and an `admin` re-enabled by hand
  is disabled again on the next apply. Exception for individual devices in the host file:
  `:global cfmG; :set ($cfmG->"adminUser") "keep"`.
* **Onboarding:** the onboarding VLAN is untagged on exactly one port only during a session and reaches only the
  MikroTik update servers. RouterOS does not check host keys with `ssh-exec`/`fetch`. So make sure that nobody else is
  in the onboarding VLAN.
* **DNS self-service (DN3.2):** the shared user `dns` may not change anything, but may read via REST everything the
  group `read` shows: the router's configuration without passwords and keys (`!sensitive`) and the whole DNS log of
  all clients – only the bookmarklet restricts it to your own IP. Login via `http`, i.e. in plain text in the VLAN. So
  give the password only to people you trust with this, and restrict `self.zones` to trustworthy zones (no guests).
  Changing it: `$cfmSecret key=user.dns value=…`, then `$cfmSecretPush host=<router>`.
* **`vaultpw`** belongs offline in a password manager, not on the manager alone.
* **Git host:** only a forced command for the manager key, the read user `cfm-git` on the manager.
* **Personal admin SSH keys:** optional via `authorized_keys.<user>` per person (see data model, DS3.3). The password
  then applies only to Winbox/WebFig; SSH requires the key. If a user's file exists, every apply removes that user's
  keys that are not in it – including ones added by hand. Revoking per person: delete the line or empty the file, then
  `$cfmRelease`.

---

## 11. Custom templates

Your own logic belongs in a new role (`roles/<name>.rsc`) or in `hosts/<name>.post.rsc`.

### 11.1 Building blocks from `lib/lib.rsc`

| Function | Purpose |
|---|---|
| `$cfmEnsure m=<menu> k=<key> p=({…}) [n=({…})] [a=({…})] [x="text"]` | manage an object: create, align, remove when dropped. `n` = natural key for taking over existing objects, `a` = values only on creation |
| `$cfmSet m=<menu> p=({…}) [n=({…})]` | set values on singletons or built-in objects (without tag, without cleanup) |
| `$cfmBlock m=<menu> k=<key> l=<list>` | order-sensitive lists (firewall, NAT, provisioning) as a block |
| `$cfmNet <vid>`, `$cfmVids <spec>`, `$cfmProfile <spec>`, `$cfmHas <role>` | address data of a VLAN, VLAN sets, port profile, role check |

Example:

```
:global cfmEnsure
$cfmEnsure m="/ip/dns/static" k="post:dns:nas" p=({"name"="nas.internal";"address"="192.168.20.20"})
```

Use your own keys with your own prefix (here `post:`): a key that a role also assigns (e.g. `dns:<name>` for the leases
of the role `router`) means the same object, and both set their values on every apply.

New menus that are to be cleaned up belong in the list `cfmMenus` in `lib/lib.rsc`. If a menu has no `comment` (e.g.
`/queue/type`, `/ipv6/nd`), it additionally goes into `cfmByName` with a key field and pattern: there `k` is the value of
this field, and cfm owns the objects the pattern matches (`/queue/type`: name `cfm-…`, DR2.7; `/ipv6/nd`: interface
`vlan<VID>`, DR5.1).
The wireless part (`$cfmWifiRender`, `$cfmCapsmanOn` …) is in `lib/lib-wifi.rsc` and is loaded only on devices with the
role `ap`, `capsman` or `manager` (DG4.3).

**Feature modules (DG4.6):** code that only sites with a particular feature need belongs in a separate file
`lib/<role>.<feature>.rsc` (name only from `a-z`, `0-9`, `-`). The manifest delivers it to every device with this role
(`base.*` to all) without importing it; the role loads it via `$cfmFeat "<role>.<feature>"` only if the device uses the
feature – or as long as there are leftovers to clean up that the reconciliation does not know (objects without a
`cfm:` comment). An import does not see the role's locals: pass values via `:global cfmCtx`. Example from
`roles/base.rsc`:

```
:local snmp ($cfmG->"snmp")
:if ([:typeof $snmp] = "array") do={ :if ([:len ($snmp->"from")] > 0) do={ $cfmFeat "base.snmp" } }
```

If a role creates a script (`/system/script`), its code likewise belongs in a file `lib/<role>.<name>.rsc` instead of
strings with escapes: as a function (`:local f do={ … }`, so that the file passes `:parse` on its own), read via
`[$cfmBody "<role>.<name>"]`; the role puts the values as locals before it and the call after it (examples:
`router.dnsreq`, `capsman.ssid`). Delivery works the same as for modules; `capsman.*` also goes to the role `manager`
(without a device with role `capsman`, the manager is the CAPsMAN).

Objects that only the module creates are cleaned up by the reconciliation as soon as the module is no longer loaded.
What the reconciliation does not know (objects without a `cfm:` comment, e.g. log rules) the role removes itself, not
the module: `tools/upload-seed.sh` uploads a module only if the site uses the feature, and otherwise removes it from
the manager. The rule for this belongs in `tools/feature-module.py` (without a rule the module is always uploaded), the
same condition in `$cfmCheck` (`lib/mgr-check.rsc`, section feature modules). `tools/rsc-check.py` checks name, role and
file (rule `feature-modul`).

**Mind the dry run:** `$cfmPlan` runs the roles with `cfmDry=true`. `$cfmEnsure`, `$cfmSet` and `$cfmBlock` then change
nothing, but direct commands do. So write them as `:if ($cfmDry != true) do={ … }` (with `:global cfmDry` before).

### 11.2 RouterOS syntax pitfalls

These traps only show up when actually loading via `/import`, not in the syntax check:

* Call functions **without square brackets** (`$cfmEnsure …`). RouterOS may read a line starting with `[` as a
  continuation of the previous line.
* Array literals in calls in parentheses: `p=({…})`.
* An empty array directly after `:global`/`:local` (`{}`, also across two lines) is a code block and a syntax error on
  `/import` – write `({})`.
* No string literal with an escape (`\n`, `\"`, `\$`) directly as an argument of your own function – positional as
  well as `k="…"` is a syntax error, on the console as on `/import`. Put it in parentheses
  (`$cfmWrite "x.json" ("{\"a\":1}")`) or into a local first. Built-in commands (`:pick`, `/file/set …`) are not
  affected.
* `:for i from=5 to=4` runs backwards (twice) – guard loops over a possibly empty range with `:if` first.
* No operator `!~` ("cannot invert string"); use `!($x ~ "re")` instead.
* Never compare error texts from `:onerror` with `=`: RouterOS 7.24.4 appends " (:error; line N)", so check with
  `~ "^text"`.
* `:return` inside `:onerror … in={}` does not leave the function; use a flag.
* Write device-dependent menus (e.g. `/system routerboard`) with spaces, otherwise their absence on CHR/x86 is a syntax
  error that cannot be caught.

The complete list is in the header of `cfm/work/lib/lib.rsc` and in
[ROUTEROS-QUIRKS.md](ROUTEROS-QUIRKS.md#routeros-quirks-verified-in-the-chr-lab-from-7242), the quirks found on
hardware (e.g. `find` also returns dynamic entries)
[right below](ROUTEROS-QUIRKS.md#routeros-quirks-verified-on-hardware).

**Check script:** `tools/rsc-check.py` finds these traps without a device, plus unbalanced brackets, files that are too
large and dotfiles under `work/`:

```bash
tools/rsc-check.py                          # all .rsc files in the repo
tools/rsc-check.py site/                    # your overlay
tools/rsc-check.py --rules                  # rules with explanation
git config core.hooksPath tools/git-hooks   # pre-commit hook: blocks commits with errors
```

If a finding is intended, exempt the line with `# rsc-check: erlaubt <regel>` on the line above. On GitHub the action
`rsc-check` checks every push. The script replaces neither `:parse` (`$cfmRelease`) nor the lab test: **test new
templates in the lab** before you release them.

---

## 12. Test lab

`tools/chr-lab/` runs RouterOS CHR VMs in QEMU/KVM (star topology: vm1 is manager and "switch", vm2/vm3 hang off its
`ether2`/`ether3`). Step by step for getting started (requirements, image, reading the result, troubleshooting):
[tools/chr-lab/README.md](../../tools/chr-lab/README.md). Results of the runs per RouterOS version:
[TEST-STATUS.md](../de/TEST-STATUS.md#läufe-je-routeros-version) (in German for now).

```bash
cd tools/chr-lab
./lab.sh start 3          # CHR image chr-<version>.img in ~/.cache/cfm-chr-lab
./e2e.sh fresh            # full test: adoption, firewall, dry run, check, rollback, backup manager,
                          # router, leases/DNS, bandwidth limit, $cfmShow/$cfmDiff, archive, key change,
                          # RouterOS downgrade and update from the mirror, network map, PPSK, wireless scan,
                          # existing devices (host file gw/dns/ntp/cpuVlans/bridgeFrames, enroll without apply),
                          # CAPsMAN move, watchdog rollback, admin keys per user, device search, SNMPv3,
                          # certificates (test CA), NetBox comparison, leases from outside, lowercase file names …
./e2e-onboard.sh fresh    # automatic onboarding of a "factory device" (factory IP 192.168.88.1)
./e2e-onboard.sh fresh dhcp   # the same in CAPs mode (DHCP client, like a hAP on PoE/ether1)
./e2e-onboard.sh fresh manual # switch counts as unmanaged ($cfmOnboard manual=yes)
./e2e-onboard.sh fresh devmode # factory device in device-mode home: onboarding waits for the confirmation (DO1.9)
./e2e-vrrp.sh             # router move: three VRRP routers behind an internet router in the LAN (5 VMs)
./e2e-mlag.sh             # LACP bonds, MLAG pair and isolated VLANs (5 VMs, e1000 NICs)
./lab.sh stop
```

`e2e-vrrp.sh` starts five VMs: cm1 (manager, central switch, third router), r1 and r2 as routers, vm4 as an unmanaged
internet router with one VRF each as a client in IoT and guest, vm5 as a switch with its own exit via the internet
router (data in `seed-vrrp/`). It checks VIPs and DHCP only on the master, DHCP and DNS of the routers in the LAN that
is also their WAN (DR3.1, DHCP client on vm4), the zone policy including the guests' fixed NAT address, `mgmtExtra`
into the MGMT VLAN, WireGuard via the VIP, failure and return of the master, a short master excursion of a backup
without DHCP/WireGuard (DR1.5), the reboot of the master and the failure of two routers.
`e2e-mlag.sh` connects five VMs freely via `LABLINKS` (pairs of VM numbers, one pair per cable; without it a star) and
uses e1000 NICs (`LABNIC=e1000`): with virtio RouterOS reports no speed, and LACP then bundles only one port. sw1/sw2
form the MLAG pair, srv1 is connected to both via LACP, vm5 carries three clients (VRFs) in the IoT VLAN. It checks
`$cfmCheck`, rebuild, state, failure of a link (switched off at both ends in the lab: socket connections report no
link failure), idempotence and teardown, then the isolation (data in `seed-mlag*/`).
`lab.sh` takes the newest `chr-*.img` in the lab directory; another version via
`CHR_IMG=…/chr-7.24.2.img ./e2e.sh fresh`. Two labs at the same time need their own directory and their own port bases,
e.g. `LAB=~/.cache/cfm-chr-lab-b LABPORT=2300 LABSOCK=13000 ./e2e.sh fresh` (default 2200/12000). Never edit a running
`e2e*.sh` – bash reads it piece by piece; start longer runs from a copy of the tree.

Download the CHR image from download.mikrotik.com (`chr-<version>.img.zip`, unpack it). `./lab.sh ssh <n>` takes you to
the console of a VM. Wireless parts cannot be tested on CHR. The lab host files set `adminUser="keep"` because `lab.sh`
logs in as `admin`. The update step downloads a RouterOS package (about 20 MB) from the internet; for this the test
creates two routes via `ether1` on cm1. SFTP between the CHRs is slow (about 100 KB/s), so the step takes a few minutes.
Then cm2 updates itself with the built-in update via `tools/upgrade-mirror.py` (DV1.5): the VMs reach the mirror as
`10.0.2.100:80`, and `lab.sh` forwards that via QEMU to `127.0.0.1:LABPORT+90` on the host (needs `nc`); the cache is in
`$LAB/mirror`.

---

## 13. Command reference

After `/system script run cfm-mgr` in the terminal of the primary manager (after a reboot the scheduler `cfm-mgr-boot`
loads the commands itself 10 s after the start, DM2.1.1). Device names in `host=`, `name=`, `sw=` and `ap=` may be
written differently than in the inventory (`host=hap-flur` finds `hAP-Flur`, DM1.3); the output uses the inventory name.

| Command | Effect |
|---|---|
| `$cfmRelease [msg="…"] [all=yes] [force=yes]` | check `work/` and release it as a new version to ring 0 (or all); `force=yes` despite content check errors |
| `$cfmCheck [quiet=yes]` | content check of `work/` (runs with every release): outputs warnings, errors and "check: N errors, M warnings" and returns `{"err"=…;"warn"=…}`; `quiet=yes` only returns (DG2.4.1) |
| `$cfmPlan host=<n>` | dry run: what a release of `work/` would change on the device (the agent shortens long reports at ~56,000 characters; the total counts everything; TODO 6) |
| `$cfmPlan host=<n> from=<dir> role=<roles>` | dry run of another state (`cfm/<dir>/`) or with other roles, without changing `work/` and the inventory |
| `$cfmShow host=<n> [ver=<N>] [objects=yes]` | effective configuration: merged data or desired objects from the device (8.3) |
| `$cfmDiff [ver=<A>] [to=<B>\|work]` | differences between two states: files, affected devices, lines of the data files (8.3) |
| `$cfmTlsStatus [color=no]` | certificates per device: name, remaining days, state (`ok`/`csr`/`err`), open CSR on the manager, errors (DS3.6) |
| `$cfmTlsPull [host=<n>] [all=yes]` | fetch certificates from the signer (otherwise only for devices with an open CSR), rewrite manifests, trigger devices; the signer starts the same via the script `cfm-cert-pull` |
| `$cfmArchivePrune [keep=<n>]` | delete old versions (automatically after every release) |
| `$cfmPromote [ring=1\|2]` | release the previous ring's version |
| `$cfmRollback ver=<N> [all=yes]` | release an old state as a new version (overwrites `work/`) |
| `$cfmStatus [color=no]` | fleet overview, first line with the framework version (DG1.5); fetches outdated states itself first (DU1.5). As with all tables (`$cfmChannels`, `$cfmLinks`, `$cfmFind`, `$cfmTlsStatus`) the header line is bold; `color=no` leaves out the ANSI escapes, for scripts and logs (DU1.6) |
| `$cfmPerf [color=no]` | measurements of the last apply per device: duration of download including backup and of the import, free and total RAM, size of the cfm files on the device (compactness on small devices such as hEX and CRS328; `tools/footprint.py` works out the size beforehand) |
| `$cfmPush [host=<n>\|ring=<r>] [force=yes]` | trigger an immediate pull (adopted devices only, DO2.2) |
| `$cfmCollect [host=<n>]` | fetch status and export immediately |
| `$cfmAudit host=<n> [op=report\|mark\|purge] [sel=all\|A1,A3]` | show, mark, remove unmanaged objects |
| `$cfmSecret key=<k> value=<v>` | set a vault entry (`user.<name>`, `psk.<ssid>`, `ppsk.<ssid>.<name>`, `vaultpw`, `wg.admin`, `wg.site`, `ddns.auth`) |
| `$cfmSecretPush [host=<n>]` | distribute secrets immediately |
| `$cfmVaultBackup` | encrypted manager backup to `vault/` |
| `$cfmRekey host=<n>\|all=yes` | renew device keys |
| `$cfmRekey host=<n>\|all=yes sftp=yes` | renew SFTP/host keys (manager in two phases, DS2.5) |
| `$cfmNotify test=yes` | test notification to `notify.url` (DU4.1) |
| `$cfmUpgrade ver=<x.y.z> host=<n>\|ring=<r>\|all=yes [at="YYYY-MM-DD HH:MM"]` | RouterOS update or downgrade, immediately or in the maintenance window |
| `$cfmUpgrade ver=<x.y.z> host=…\|ring=…\|all=yes check=yes` | test without download and job: need, free space, missing packages |
| `$cfmUpgrade ver=<x.y.z> host=…\|ring=… via=internet\|via=mirror mirror=<IP>` | the device's built-in update, also with 16 MB flash (DV1.5, mirror: `tools/upgrade-mirror.py`) |
| `$cfmUpgrade` · `$cfmUpgrade cancel=yes host=…\|ring=…\|all=yes` | show or withdraw open jobs |
| `$cfmPkgPrune` | delete package versions not in use (runs automatically) |
| `$cfmLinks [accept=yes] [export=yes] [color=no]` | check cabling, write the network map; freeze the baseline or Graphviz/CSV |
| `$cfmLease add name=<n> vlan=<vid> [mac=..] [ip=..] [wifi=yes] [allow=..] [acme=yes] [release=no]` / `del name=<n>` / `list [vlan=<vid>]` | enter or remove a fixed lease in `work/leases.rsc`, check, release (8.22) |
| `$cfmNetbox [ver=<N>]` | desired-state data as JSON to `state/netbox.json` and `state/<name>/netbox.json` for the NetBox comparison (8.21); default last release, `ver=0` = `work/` |
| `$cfmFind [text] [host=<n>] [port=<p>] [ap=<ap>] [ssid=<s>] [vlan=<vid>] [signal=<dBm>]` | find a device: live across all devices, end port or AP with band, SSID and signal (8.11, DU1.4) |
| `$cfmChannels` | channels of the APs (and of the CAPsMAN if it has radios) live from the CAPsMAN, transmit power at the connector + antenna gain = EIRP (column `dBm`), warning on the same channel at one switch |
| `$cfmSniff host=<router> mac=<MAC,…>\|lease=<name,…> [duration=2h] [max=20] [iface=…] [mirror=<port>]` | capture of only these devices on a device with role `router`/`manager` (DU2.3); after `dauer` (duration) the manager tick fetches the file into `sniff/` (fetch via scp, evaluate with `tools/pcap-targets.py`); `stop=yes` ends early, without arguments an overview. Sees only traffic via the CPU (routed or own radios); `mirror=<port>` adds traffic bridged by the switch chip (mirror the port to the CPU, DU2.3.1, untested on hardware; load on the CPU, removed at the end) |
| `$cfmWifiScan [host=<ap>] [band=2\|5\|6] [duration=10s] [data=yes] [all=yes]` | channel scan of all APs (and of the CAPsMAN if it has radios) one after another via the CAPsMAN (clients switch briefly), pin proposal for 2.4 GHz (cost model 8.7, with the other radio networks from `others` and a channel proposal for new Zigbee/Thread networks), for 5/6 GHz channel and width per AP as the plans "wide" and "robust" (DW3.9, DW3.9.2: power as EIRP, start from the running plan, proposal also with free spectrum, APs without a radio in the band skipped; `all=yes`: all EU channels instead of the pool); `host=` replaces only this AP in the last measurement; guide 8.19 |
| `$cfmRegister name= serial= ip= [role=] [ring=] [pw=]` | register a device for onboarding |
| `$cfmOnboard sw= port= [name=]` · `$cfmOnboardStatus` · `$cfmOnboardAbort` | automatic onboarding |
| `$cfmOnboard manual=yes [name=] [sw= port=]` | onboarding behind an unmanaged switch; the admin switches the port (DO1.7) |
| `$cfmPending` · `$cfmApprove serial= name= ip= [role=] [ring=] [pw=]` | unknown devices |
| `$cfmBootstrap [name=<n>]` | bootstrap file for manual adoption; `name=`: device-specific for a device from the inventory (`cfm/onb/<n>-bootstrap.rsc`, all ports, 7.3) |
| `$cfmEnroll name= ip= [role=] [ring=] [rekey=yes] [noapply=yes]` | adopt a device (manually); `noapply=yes`: without first apply, scheduler off (7.3) |
| `$cfmTrust [host=<n>]` | distribute manager keys to devices (with `sshHostKeys` `pin` also as known hosts) |
| `$cfmHostKeySave [host=<manager>]` | save the managers' private host keys in the vault (DS1.5.1) |
| `$cfmHostKeyRestore [name=<manager>]` | import a manager's host key from the vault (replacement device, DS1.5.1) |
| `$cfmPromoteManager` | on the backup: promote to primary, unlocks the devices' SFTP users (DS2.5) |

---

## 14. Files and objects

**On the manager** (`cfm/`, on devices with `flash/` – RouterOS reports it as a directory or as a disk depending on
the version – `flash/cfm/`; upload the seed with `tools/upload-seed.sh … --base flash/cfm` then).

| Path | Content |
|---|---|
| `work/` | working copy (data, roles, host files, library, `web/` with the code for the bookmarklet "cfm", DT3.2) |
| `archive/v<N>/` | released versions with `index.dat` (files + SHA-512) |
| `live/m/<serial>.mf` | signed manifests per device |
| `live/c/<serial>.pem` | certificate with chain per device (public, DS3.6; the hash is in the manifest) |
| `plan/` | snapshot of `work/` for the dry run, with plan manifests `plan/m/` |
| `pkg/<ver>/` | RouterOS packages for `$cfmUpgrade` (or under `pkgPath`) |
| `meta/` | `inventory.rsc`, `rings.dat`, `vault.dat`, `keys/`, `onboard.dat`, `pending.dat`, `upgrade.dat`, `links.dat` (baseline), `netcheck.dat`, `notify.dat` (open notifications, DU4.1), `hook.dat` (state of the Git backup), `sniff.dat` (running captures, DU2.3), after a push to a CAPsMAN `follow.dat` (follow-up, scheduler `cfm-mgr-follow`); on the backup manager `notify-b.dat`, `upgrade-mirror.dat` (mirrored update jobs, TODO 7) and after the promotion `PROMOTED` |
| `onb/` | working files of onboarding (`probe.rsc`, `probe.txt`, `go.rsc`, `<name>-bootstrap.rsc`) |
| `cfm-bootstrap.rsc` | bootstrap file for new devices (`$cfmBootstrap`) |
| `state/<name>/` | `status.dat`, `export.rsc`, `audit.txt`, `plan.txt` per device, open CSR `tls.csr` (DS3.6); `<name>` in lowercase (DM1.3.1) |
| `state/topology.md` | network map (Mermaid + table), on request `topology.dot` and `topology.csv` |
| `state/wifiscan.json` | last measurement of `$cfmWifiScan` (one band; only with measured networks) |
| `state/netbox.json`, `state/<name>/netbox.json` | evaluated site data for the NetBox comparison (`$cfmNetbox`, 8.21), only on request |
| `sniff/` | fetched captures from `$cfmSniff` (`<name>-<time>.pcap`, DU2.3) |
| `vault/<name>-vault.bak` | encrypted manager backup |

`.dat` instead of `.json` because RouterOS refuses `.json` and `.backup` files to read-only SFTP users.

**Objects on the manager** (role `manager`/`manager-backup`): script `cfm-mgr` (loader) and per module
`cfm-mgr-<module>` (DM1.1, DM1.4), scheduler `cfm-mgr-boot` (loads the commands 10 s after the start, DM2.1.1),
`cfm-mgr-tick` and `cfm-mgr-onb-tick`, temporarily `cfm-mgr-follow`; group `cfm-dev` and per device the SFTP user
`cfmd-<name>` (locked on the backup, DS2.5), there additionally the address list `cfm-bkssh` (DS2.5.1). On the primary,
depending on `global.rsc`: `tls` → group and user `cfm-cert`, script `cfm-cert-pull` (DS3.6); `netbox` → group and user
`cfm-netbox`, script `cfm-netbox-run` (DT2.3); `lease` → group and user `cfm-lease`, script `cfm-lease` (DN1.3). On the
primary the script `cfm-fleet` with the fleet state as JSON (never executed; Home Assistant reads it with the API user
from `capsmanApi`, DU4.5).

**On every device:** user `cfm` (manager key), scripts `cfm-agent` and `cfm-conf`, schedulers `cfm-agent` (interval)
and `cfm-agent-boot` (20 s after every reboot), device key as `/ppp secret` `cfm:key`, files `cfm/state.json`,
`cfm/out/`, `cfm/dl/` (on manager and CAPsMAN with `web/` for the bookmarklet "cfm", DT3.2; on routers
`web/cfm-dns.js`), `cfm/pre.backup`, with `hosts/<name>.post.rsc` `cfm/post.json` (its cfm objects, for the dry run),
during the dry run `cfm/pl/` and `cfm/out/plan.txt` – on devices with `flash/` (directory or disk, e.g. hEX, CRS328)
`state.json`, `post.json`, `pre.backup`, switch positions and the TLS key are under `flash/cfm/` (survives a reboot),
manifests, `dl/`, `pl/` and `out/` under `cfm/` in RAM (every run writes them anew; spares the flash, TODO 129). The
agent writes `state.json` only when something changed. Before the backup it checks the space on the flash (old backup
+ 256 KB, without one 1.25 MB); if it is not enough, it does not apply (`cfm-APL078`). An agent 0.9.1 put
everything under `flash/cfm/`, the first run from 0.9.2 removes the short-lived files there (`cfm-APL077`); firewall blocks `cfm:fwb…` (non-routers) and `cfm:fw6…` (IPv6);
interface list `DISC` (neighbor discovery); bonds `cfm:bond:<name>` (peer bond of an MLAG pair `peer-<pair>`); with
isolated VLANs the interface list `cfm-iso` and the bridge filter block `cfm:iso…`; with `syslog` the log action
`cfmremote` with its rules, with `wifiDebug` the action `cfmwdebug` (RAM buffer, DU3.5); with `capsmanApi` (CAPsMAN,
manager, `portSwitch`) group `cfm-api` and the read user; with `portSwitch` the scripts
`cfm-port-<name>-normal/-alt/-toggle` and the state in `cfm/port-<name>.txt` (DP1.4); during an apply the scheduler
`cfm-watchdog`, after a skipped run `cfm-agent-retry`, during onboarding on the switch `cfm-onboard-revert`, with a
scheduled RouterOS update `cfm-upgrade` and the packages in the root directory, with the built-in update via a mirror
the DNS entry `cfm-sys:upgrade-mirror`. On APs with further fallback SSIDs or isolated VLANs the script `cfm-fallback`
with its scheduler, with fallback SSIDs the local virtual APs `fb-<key>-<radio>` (DW1.12), after switching off
`slaves-static` briefly the scheduler `cfm-apfollow`.
On the CAPsMAN fixed wireless interfaces per radio of the APs (`<identity>-<band>g` including virtual APs, provisioning
`create-enabled`, DW4.2; they remain after an AP is removed), with switchable SSIDs (DW4.1) scripts
`cfm-ssid-<key>-on/-off` and `cfm-ssid-check` with scheduler, state in `cfm/ssid-<key>.txt`; with its own radios
(`capsmanRadios`, DW1.7) the marker `cfm/wifi-local.txt`; always the scripts `cfm-reprov` and `cfm-reprov-all` (DW4.3,
DW4.3.1). With `snmp` (TODO 54) the community `cfm:snmp:<user>`. On routers with `dns.rsc` (DN3.1) the ad lists, the
forwarder `cfm-upstream`, `FWD` entries `cfm:dnsallow:`/`cfm:dnsfwd:`, the log action `cfmdns` with its rules; with
`self` (DN3.2) group `cfm-dns`, user `dns`, script and scheduler `cfm-dnsreq` as well as the unblocks
`dnsui:tmp:<expiry> <IP>` and `dnsui:perm <IP> <date>` (cfm does not touch the latter); with `wireguard.rsc` `sites` the
script `cfm-wgsite` with scheduler (DR4.3), with `self.ddns` type `dyndns2` the script `cfm-ddns` with scheduler
(DR4.4). After an audit the report is in `cfm/out/audit.txt`.

---

## 15. Troubleshooting

| Symptom | Cause | Remedy |
|---|---|---|
| Device reports "no manager reachable" | route/gateway in the MGMT network, firewall, manager services only from MGMT | ping the manager from the device, check `managers`. The agent has already retried for 2 min by then (8/16/32/64 s, log `cfm-APL023 Manifest not available - next attempt in …`, DM3.2); this covers short outages, e.g. while a backup manager mirrors |
| "manifest MAC invalid" | device key no longer matches (reset, restore); briefly normal right after `$cfmRekey` | `$cfmEnroll name=<n> ip=<ip> rekey=yes` |
| "release aborted (check)" | content error in `work/` | read the message and fix it; deliberately: `force=yes` |
| `cfm-mgr: from work/lib/ (differs from the installed state): …` | after a framework upload: new manager code in `work/`, not yet released (DM1.4) | normal; with the next release both are the same. If the line stays after the apply on the manager, `work/lib/` was changed afterwards |
| `cfm-mgr: rollback of vN on this manager - the installed code applies`, or a warning on release | the last apply on the manager itself failed or the watchdog rolled back (DM1.4) | look for the cause in the manager's log (`cfm: apply vN failed` or `watchdog`), fix it, release – the flag disappears as soon as a newer version goes through (or `$cfmPush host=<manager> force=yes`) |
| cfm editor "Wireless sign": "vault: cfm:psk.<key> missing", printing blocked | passphrase not in this manager's vault | `$cfmSecret key=psk.<key> value=…` (or `ppsk.<key>.<name>`), reopen the sign |
| cfm editor: "Login expired - please log in again" over the view, or "Not logged in" in red | the credentials the browser stored are no longer valid: password changed, user disabled, or a typo in the login of another cfm bookmark (replaces the stored credentials) | log in again; unsaved changes are kept, the call continues afterwards (TODO 116) |
| Log `cfm-XSK002 authorized_keys.<user>: key N not created …`, then "existing keys stay" | the line is not a key RouterOS accepts (only rsa, ed25519, ed25519-sk) | correct the line, release; until then cfm removes no keys for this user |
| Warning "package wifi-qcom-ac" (AP's log or `$cfmCheck`) | AP with the old driver does not take over an SSID's VLAN from the CAPsMAN (TODO 23) | do not run the device as `ap` under cfm |
| Secret push: "identity check failed" | device key does not match, or another device answers under the IP | check the device; after a reset `$cfmEnroll … rekey=yes` |
| Graylog: input "Not running", nothing listens on UDP 514 (`ss -ulnp`) | Graylog 7 creates inputs in setup mode | Inputs → click through "Setup Input", "Start Input" (8.15) |
| LibreNMS → Graylog: "HTTP 403 Not authorized" when searching | in Graylog 7 the role `Reader` may not search | create a role with `searches:*` via the API and assign it, share the stream as viewer (8.15) |
| Release: a device `bad vN failed …: entry already exists`, then a reboot | object created by hand (e.g. a test) that the release now creates via `$cfmEnsure`; the agent rolls back with `pre.backup`, which reboots the device | delete the manual object, `$cfmPush host=<name> force=yes`. In future remove manual objects before the release |
| cfm-DNS: login as `dns` fails | user still off (password not distributed), client not in `self.zones`, or the gateway's `http://` not reachable | `$cfmSecretPush host=<router>` (otherwise only in the next tick); `/user/print where name=dns`; `/ip/service/print` (`www`, `available-from`) |
| Unblock in the bookmarklet ok, page stays blocked | browser uses "DNS over HTTPS" or another DNS server; client cache; another router holds the VIP | DoH off in the browser; `ipconfig /flushdns` or restart the browser; `/ip/dns/static/print where comment~"dnsui"` on the master |
| Every apply warns "permanent unblocks … move to dns.rsc allow" | `dnsui:perm` entries from the bookmarklet | domain into `dns.rsc` `allow`, release, delete the entry in the bookmarklet – or just delete it |
| Dry run: "no answer" | agent was busy at the moment | try again later |
| Update: `window missed` / `failed` | packages arrived too late or installation failed | `$cfmUpgrade` shows the state, log on the device, issue a new job |
| Own service on the device not reachable, log `cfm-drop` | minimal firewall | rule in the chain `local-input` or network in `mgmtExtra` |
| Log full of `cfm-drop input: in:vlan<VID> … 0.0.0.0:5678->255.255.255.255:5678` | MNDP via a bridge port without an address behind an access port, e.g. the NICs of a VM (DP1.2); the device has a framework version before DR2.5 | framework update with release: the input block then drops it silently (DR2.5) |
| Log full of `cfm-drop input: in:vlan<VID>` with broadcasts from a client VLAN | the device has its own address there (e.g. the exit of a NAT cage via `post.rsc`) and receives every broadcast | in the `post.rsc` `{"chain"="local-input";"action"="drop";"in-interface"="vlan<VID>"}` (silent, after the allow rules, DR2.5) |
| Agent reports "no manager reachable - the agent runs as …" (or only "no manager reachable" and SFTP "authentication failure") after starting it by hand | `/system script run cfm-agent` from an admin session: the download uses the calling user's key, only `cfm` has it | `$cfmPush host=<n>` on the manager (runs as `cfm`) |
| Two default routes (ECMP), one without a cfm tag | bootstrap route of a device adopted before the fix (TODO 34) next to a route with `gw=` from the host file | delete the route without a tag |
| `$cfmLinks`: link `one-sided` | the other end does not report neighbors (yet) | wait for the next agent run or `$cfmPush host=<n>` |
| Log `cfm-NET014 Network: missing …` | cable pulled, replugged or device off | check the cabling; intended change: `$cfmLinks accept=yes` |
| `$cfmFind <text>` reports `… IN: :return [<text>/find where !dynamic]` | the old helper with the same name is still loaded on the manager (device library before DU1.4, e.g. after an apply of the old version on the manager) | `/system script run cfm-mgr`, then again; permanent once the manager itself has the new version |
| `$cfmFind`: device "not reachable" or "no data" | device off, no ping in the MGMT network or ssh-exec as `cfm` fails | `$cfmStatus`; the other devices are still evaluated, MACs behind the silent device then show "via uplink" |
| `$cfmFind`: device listed under "only ARP/lease" | no bridge has currently learned the MAC (device silent, entry expired after a few minutes) | address the device (ping), search again |
| cfm monitor, tab Search: "error … 401/403" or no result | user without group `full` (the search starts `$cfmFind` via `:execute`) or WebFig not that of the manager | log in to the manager's WebFig with a user of the group `full` |
| cfm monitor, tab Search: "this manager does not have the search yet" | the manager modules on the manager are older than DU1.4 (framework uploaded, but the manager's ring has not applied the new version yet) | finish the framework update: `$cfmRelease`, promote the rings until the manager applies it itself |
| PPSK client: "wrong password" (log `key handshake timeout (wrong pass)`) shortly after the release | new entry still carries the random value; the requested secret push comes with the next manager tick | wait or `$cfmSecretPush`; if `ppsk.<ssid>.<name>` is missing in the vault, `$cfmCheck` reports it |
| PPSK client does not land in the right VLAN | VLAN missing on the AP uplink (`trunk-ap`) or AP without wifi-qcom | heed the warning from `$cfmCheck`, extend the profile |
| "hash mismatch" / "download failed" | incomplete archive (e.g. on the backup) | check the primary, release again |
| Result `failed <file>: …`, version `bad` | error in data/template, the device has rolled back | read the message, fix, release |
| `rollback-watchdog` | the device lost the manager after the apply | check ports/VLANs in the host file |
| `expected end of command` / `syntax error` | RouterOS syntax trap (chapter 11) | correct the template, test in the lab |
| Secrets version (SV) stays old | device not reachable via SSH or object still missing | `$cfmSecretPush host=<n>`, check the output |
| No more Winbox/SSH from the admin PC | services only from `mgmtAccess`/`mgmtExtra` | admin PC into `mgmtExtra`, release |
| Login as `admin` no longer works | intended: `adminUser="disable"`, one of your own users is active | log in with your own user; exception via `adminUser="keep"` in the host file |
| Apply: "can not change dynamic" | your own search via `find` without `!dynamic` hits a dynamic entry (e.g. bridge VLANs created by the switch chip) | use `$cfmEnsure`/`$cfmIds` or add `!dynamic` to the search |
| Log `cfm-APL001 Wi-Fi in local fallback`, in `$cfmStatus` `wireless local` | AP does not reach the CAPsMAN (CAPsMAN off, MGMT connection, certificate) – only the `master` SSID and SSIDs with `fallback` keep running | on the CAPsMAN `/interface/wifi/capsman/print`, on the AP `/interface/wifi/cap/print` (`current-caps-man-identity`) and the log (`caps`) |
| SSID with `fallback` missing in the fallback | script `cfm-fallback` not running or the local virtual APs are missing (DW1.12) | on the AP `/system/scheduler/print where name=cfm-fallback`, `/interface/wifi/print where comment~"cfm:wfb"` (in the fallback without `X`), log `cfm-XFB002 no CAPsMAN for`. **Fallback test:** on the AP set a bridge filter on the CAPsMAN's MAC (DW1.6) or on the CAPsMAN `/interface/wifi/capsman/set enabled=no` (affects all APs), after ~30 s connect a client to the SSID, then undo. Diagnose only with individual fields into the log, never `[:tostr [/interface/wifi/get …]]` (contains the passphrase) |
| Log `cfm-WIF043 static virtual AP … removed - leftover from slaves-static` | one-time cleanup after switching off `slaves-static` (DW1.12, TODO 85) | normal; a virtual AP created by hand only stays with a comment starting with `cfm` |
| Log `cfm-APL044 RouterBOARD firmware … flashed … reboot to activate` | intended: new firmware becomes active only with a further reboot after a RouterOS update | nothing to do, the agent reboots once |
| Log `cfm-APL042 RouterBOARD firmware … not active after the reboot`, in `$cfmStatus` `fw X!` | flashing did not take effect; the agent reboots for it only once | check `/system/routerboard/print` on the device, `/system/routerboard/upgrade`, then `/system/reboot` |
| `upload-seed.sh`: "ABORT: … contains real serial numbers" | `--seed-inventory` to a manager with adopted devices | upload without `--seed-inventory`; only with `--force` if the inventory really is to be replaced |
| `$cfmStatus` `BPDU!` and "warning: <device>: <port> blocked by BPDU guard", notification `bpdu`; bridge port inactive, log "BPDU guard changed port role to disabled" | edge port (`access`) receives BPDUs, e.g. from the bridge of a virtualization host or a switch | use the profile `vport:<vid>` (or `trunk` for a switch), set the port to `disabled=yes` once and back to `no`. The agent reports the block on every run (`bpdu` in the status, TODO 100) until the port is free again |
| `$cfmPush`: "no push (not adopted): …", `$cfmStatus`: `not adopted` | inventory entry without device key (placeholder or registered in advance via `$cfmRegister`) | intended; adopt the device (chapter 7) or delete the entry from `meta/inventory.rsc` |
| `$cfmUpgrade`: "too little space for the packages … no job", agent: "space missing" | packages + 1 MB reserve do not fit into the free memory (16 MB devices) | clean up (`/file`), then a new job; otherwise the built-in update with internet on the device (TODO 38) |
| `$cfmUpgrade`: "packages missing or invalid" | manager without internet or package without NPK signature (e.g. an error page) | put the named files from download.mikrotik.com into `<pkgPath>/<ver>/`; beforehand `check=yes` |
| Onboarding `manual=yes` finished, device still in the onboarding VLAN | intended: with `manual=yes` cfm does not touch the port | set the port on the switch back to its profile by hand (log note) |
| `$cfmRelease`: "lib/<role>.<feature>.rsc missing, … uses the feature (DG4.6)" | feature switched on only after the last framework upload (e.g. in the cfm editor); `upload-seed.sh` uploads only modules the site uses | run `tools/upload-seed.sh <user>@<manager> --overlay site` again, then release |
| `upload-seed.sh`: "no SFTP login via SSH key" (formerly just "Connection closed") | the script uses batch SFTP, which does not ask for a password | store a public key for the user on the device, load `ssh-agent` or set `SFTP_OPTS="-i <key>"` |
| SSH login with password is rejected, Winbox works | the user has an SSH key (e.g. from `authorized_keys.<user>`); RouterOS then allows only the key via SSH | log in with the key; check the key file (chapter 4, `authorized_keys.<user>`) |
| `upload-seed.sh`: "seed uploaded incompletely" | individual files not transferred even after three attempts | run it again; check the connection and free space on the manager |
| No SSH/Winbox via WireGuard | peer missing in `wireguard.rsc` or not yet rolled out; client `allowed-ips` without the WireGuard subnet | `$cfmCheck`, on the router `/interface/wireguard/peers/print`, check the client configuration |
| WebFig or similar stays off although entered in `services` | wrong service name (`http` instead of `www`) | use the RouterOS names (chapter 4, `services`) |
| Onboarding stays in `wait` | device not reachable: cable, router on `ether1`, wrong sticker password | `$cfmOnboardStatus`, log on the manager, check the registration |
| Onboarding: "serial number does not match" | another device on the port | check the registration or the device |
| Onboarding in `devmode`, or `$cfmEnroll`: "agent installation failed: not allowed by device-mode" | device in device-mode `home` (default of many new devices), `fetch` and scheduler blocked | on the device `/system/device-mode/update mode=advanced`, within 5 min press the mode/reset button briefly or switch the power off and on; onboarding then continues by itself, otherwise repeat `$cfmEnroll` (7.1) |
| Onboarding: "RouterOS … older than …" | no update possible (internet via the router?) | router role/`policy` `onboard`, update by hand if necessary |
| Log `cfm-APL009 Apply waited N s for a manager command` (manager) | intended: a manager command (`$cfmCheck`, `$cfmShow` …) was importing data, and the apply waits for it (`cfmMgrData`, at most 120 s) | nothing to do; with "waited 120 s" check the command that ran so long |
| Apply: "MLAG (mlag.rsc) needs RouterOS 7.22 or newer" | node of an MLAG pair with older RouterOS | update the node; until then take the pair out of `mlag.rsc` |
| Log `cfm-SYS007 Port … is a slave of …: profile … does not apply` | port is listed under `ports` but belongs to a bond | take the entry out of `ports`; the profile applies on the bond |
| Isolated clients do not reach the gateway | manifest without router MAC (log on the device "no router MACs in manifest", on the manager "no MAC of router … in status"), e.g. after replacing a router | `$cfmCollect`, then release (the MAC comes from the router's status) |
| Log `cfm-XIS001 isolateAllow <name> (VLAN …): no MAC in leases.rsc` | exception without a lease with a MAC | create a lease in `leases.rsc` or give the MAC directly |
| IoT device after moving to a new wireless network "connection lost" every ~5 min, back seconds later | observed with ESP firmware (ESPurna, Tasmota) with the old network as second network: the device regularly looks for the better one or falls back to the old one | delete the old network in the device as soon as it answers at the new address |
| Device has stored new wireless credentials but stays in the old network | some radio modules (e.g. HF-LPB100 in milight bridges) only take them over after a reboot | reboot the device (power or `AT+Z` via UDP 48899) |

Useful on the device: `/log print where message~"cfm"` and `:put [/file get cfm/state.json contents]`.
On the manager: `$cfmStatus`, `$cfmOnboardStatus` and `/log print where message~"cfm"`.
