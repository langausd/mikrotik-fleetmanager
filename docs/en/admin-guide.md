# cfm – Admin Guide

*[Deutsch](../de/admin-guide.md)*

This guide is for everyone who wants to manage a network of about 5 to 20 MikroTik devices with RouterOS 7 from one
place. It explains how cfm works, how you set it up and what daily work with it looks like.

**How to read it:**

* **Get going quickly:** [QUICKSTART.md](QUICKSTART.md) takes you from an empty device to the first release. After that,
  come back here for chapters 2 and 8.
* **You know RouterOS, cfm is new to you:** chapters 1 to 3, then 6 and 7. Chapter 4 is for looking things up.
* **RouterOS or VLANs are still new to you:** chapter [19 Basics](#19-basics) explains the terms everything else builds
  on: VLANs, zones and NAT, VRRP, link bundles, Wi-Fi channels, roaming. The text points there where it helps. If you
  know all that, skip it.

Why something is built the way it is, is recorded in [DECISIONS.md](../de/DECISIONS.md) (German). Codes like DG4.7 point
there, you do not need them for your work. RouterOS peculiarities are collected in
[ROUTEROS-QUIRKS.md](ROUTEROS-QUIRKS.md), open items in [TODO.md](../de/TODO.md) (German).

> **Test status:** All tests run in the CHR lab with RouterOS 7.25.2 and 7.25.3, except for radio. On hardware, cfm runs at two
> sites with 14 devices in total. What has been checked there and what is still open is listed in
> [TEST-STATUS.md](TEST-STATUS.md). Start small with every new device type: one test device, ring 0.

**Contents**

| | |
|---|---|
| **Understand** | [1 What cfm does](#1-what-cfm-does) · [2 Concepts](#2-concepts) · [3 Planning](#3-planning) |
| **Look up: data** | [4 Data model](#4-data-model) · [5 Roles](#5-roles) |
| **Set up** | [6 Getting started](#6-getting-started) · [7 Adopting devices](#7-adopting-devices) |
| **Operate** | [8 Daily work](#8-daily-work) · [9 Planning and running Wi-Fi](#9-planning-and-running-wi-fi) · [10 Network services and remote access](#10-network-services-and-remote-access) · [11 Integrations](#11-integrations) |
| **When something is stuck** | [12 Safety nets and emergencies](#12-safety-nets-and-emergencies) · [18 Troubleshooting](#18-troubleshooting) |
| **Background** | [13 Security](#13-security) · [14 Your own templates](#14-your-own-templates) · [15 Test lab](#15-test-lab) · [19 Basics](#19-basics) |
| **Look up: technical** | [16 Command reference](#16-command-reference) · [17 Files and objects](#17-files-and-objects) · [messages.md](messages.md) (all messages) |

---

## 1. What cfm does

One MikroTik device of your choice becomes the **manager**. It holds the target configuration of the whole network:
VLANs, ports, firewall zones, Wi-Fi, users and everything that concerns only a single device. Every device fetches its
own part and regularly brings itself in line with it. You change a file in one place, and the network follows.

**What you get out of it**

* **One change, all devices.** A new VLAN is one line. Delete it, and the VLAN disappears everywhere.
* **See beforehand what will happen.** A dry run shows for every device which objects would change.
* **Mistakes stay small.** New states first go to a few devices (ring 0), then to the rest. Every device takes a backup
  first and returns to it by itself if it can no longer reach the manager afterwards.
* **New devices with hardly any manual work.** Plugging them in where they belong is enough, the manager adopts them.
* **Wi-Fi as a whole.** One device controls all APs (CAPsMAN), with WPA2/WPA3 and fast roaming. If it fails, the APs
  keep the most important SSID on the air by themselves.
* **Passwords stay on the manager.** It distributes them encrypted over SSH, they never lie around as files.

**What else is possible**

* RouterOS updates for many devices, right away or in a maintenance window (8.6)
* Checking the cabling and drawing a network map (8.7), finding devices in the network (8.8)
* Notifications when something fails, by webhook to Home Assistant or others (8.9)
* DNS with blocklists and self-service for users (10.1), WireGuard remote access (10.4), linking two sites (10.5), IPv6
  (10.6)
* Integration with Home Assistant, LibreNMS, Graylog, NetBox and Proxmox, certificates from a public CA (chapter 11)

**What cfm does not do**

* No monitoring with measurements and history. It shows the current state and reports changes. History comes from
  LibreNMS (11.5), logs from Graylog (11.6).
* No user interface of its own. You work in the manager's terminal or with a bookmark in WebFig: cfm-Editor (8.1),
  cfm-Monitor (9.7) and cfm-DNS (10.1).
* No RouterOS updates without your command.
* It does not touch what it does not know. Objects made by hand stay until you say otherwise (2.3).

---

## 2. Concepts

### 2.1 Manager, working state and versions

Everything that makes up your network is stored as files on the manager under `cfm/work/`. This is the **working
state**. As long as you only change things there, nothing happens on the devices.

`$cfmRelease` turns it into a **version**: the manager checks syntax and content, freezes the state under
`archive/v<N>/` and releases it to the first devices. What will change is shown beforehand by `$cfmDiff` (files) and
`$cfmPlan` (objects on a device). Old versions stay in the archive, `$cfmRollback` makes one of them current again.

So the manager is the source of truth. The Git repository you installed cfm from only provides the code and the
templates. You get a copy of your data outside the manager with `tools/pull-site.sh` (8.1) or automatically in a Git
repository (11.10).

### 2.2 The agent on every device

Every device runs the script `cfm-agent`: 20 seconds after booting, every 15 minutes and immediately when the manager
triggers it. One run:

1. **Look.** The device fetches its *manifest* from the first manager it can reach, a list with the version, its roles
   and the checksums of its files. It verifies the signature with its own key.
2. **Work only when needed.** If nothing has changed, the run ends here. Otherwise it downloads the changed files,
   checks them, backs up its configuration and starts a watchdog.
3. **Apply.** It creates what is missing, changes what differs and removes what is no longer in the data. It leaves
   alone what is already right.
4. **Confirm the connection.** If it can still reach the manager afterwards, the version counts. Otherwise the watchdog
   restores the backup, and the version is marked as faulty (`bad`) on this device.
5. **Report.** It puts its status and configuration out for collection. The manager picks them up in its *tick*, every
   10 minutes by default.

Once a day (`reapply`) the device also checks without a new version whether everything is still right. It reverts manual
changes to managed objects. If nothing differs, it does not write anything either.

**How long a rollback takes:** the watchdog fires after 5 minutes (`watchdog`) and then keeps trying to reach the
manager for a few more minutes. In the lab the device was back after about 10 minutes. If the apply is still running
when it first fires, because the device is slow or the configuration large, it skips once (`cfm-APL074`). Then it takes
about 16 minutes.

### 2.3 What cfm manages and what it does not

cfm recognizes its objects by their comment:

| Comment | Meaning |
|---|---|
| `cfm:<key> …` | belongs to cfm: created, adjusted and removed when it is no longer in the data |
| `cfm-override …` | deliberately stays as it is on the device. cfm does not create a duplicate |
| `cfm-sys:…` | belongs to the framework itself (agent, keys) |
| anything else or nothing | made by hand: cfm never touches it, but shows it in the audit |

`$cfmAudit host=<device>` lists everything made by hand on a device. You can keep it there (`op=mark`) or have it
removed (`op=purge`). Be careful with `op=purge sel=all`: especially devices taken over from an existing network often
have static leases, bonds or filter rules there that are still needed.

Which menus cfm cleans up is listed in `cfmMenus` at the top of `lib/lib.rsc`. Queue types have no comment in RouterOS,
there the types named `cfm-…` belong to cfm.

### 2.4 Roles, host file and inventory

Three things decide what a device gets:

* **Roles** say what it does: `base` always applies, plus `switch`, `ap`, `capsman`, `router`, `manager` or
  `manager-backup`, also combined (`"router,manager"`). Chapter 5 lists what each role sets up.
* **The host file** `hosts/<name>.rsc` holds what concerns only this device: ports, WAN, router number. If that is not
  enough, put your own commands into `hosts/<name>.post.rsc`. They run after all roles.
* **The inventory** `meta/inventory.rsc` connects name, serial number, roles, ring and management address. Changes there
  take effect immediately, without a release.

Write device names any way you like (`hAP-Hall`). In file names cfm uses lowercase: `hosts/hap-hall.rsc`,
`state/hap-hall/`. Commands accept any spelling.

### 2.5 Rings

Every device belongs to ring 0, 1 or 2. A release first goes to ring 0. Once all devices there report success and the
waiting time is over (`ringSoak`, 30 minutes and 2 hours by default), the version moves on to the next ring.
`$cfmPromote` moves it on right away, `all=yes` with the release sends it to all devices at once.

A proven setup:

* **Ring 0:** one device of each type whose failure does not hurt, and the backup manager
* **Ring 1:** the rest
* **Ring 2:** primary manager and routers

### 2.6 Secrets

Passwords, Wi-Fi passphrases and private keys are kept in the manager's **vault**: disabled `/ppp secret` entries named
`cfm:<key>`. They appear in no export there, but are part of the encrypted backup. You set them with `$cfmSecret`. The
manager writes them straight into the configuration of the devices over SSH, after the device has proven that it is the
right one (chapter 13).

### 2.7 Overview

```text
          ┌───────────────────── cm1 (primary manager) ────────────────┐
 admin ─▶ │ work/ ─$cfmRelease─▶ archive/vN + manifests    vault       │ ─ssh─▶ Git host
          │ meta/ (inventory, rings)   state/<device>/ (status, export) │
          └───▲ fetch files (SFTP)       │ trigger, secrets, status ────┘
              │                           ▼
        rtr1 · sw1 · ap1 …  (cfm-agent)          cm2 (backup manager, mirrors cm1)
```

The devices fetch everything themselves and may only read on the manager. The manager only contacts them to trigger
them, to set secrets and to collect their status.

### 2.8 Language and messages

cfm is available in German and English, one release archive per language. A site uses one language, the one the code was
uploaded with. Your data does not depend on it: the keys in the files are always English.

* **Choosing the language:** take the archive `cfm-<version>-en.tar.gz`, or from the Git clone `tools/upload-seed.sh
  --lang en`. Without `--lang`, `CFM_LANG` applies, then the file `lang` in the overlay. To switch, upload again and
  release.
* **Every message has an ID**, e.g. `cfm-APL033 Not enough space: 69608 KB free, 879930 KB needed`. It is the same in
  both languages and never changes its meaning. So build filters in Graylog, Home Assistant or your own scripts on the
  ID, not on the text. Values for processing follow directly after a colon (`cfm-DNS010:allowed:…`). All messages with
  their meaning: [messages.md](messages.md).
* **Tools on your computer** answer in the language from `--lang`, otherwise `CFM_LANG`, otherwise that of the overlay
  or the release archive, finally that of the locale.
* **If you change the code:** the Git tree contains markers instead of texts (`{%APL033 free=$f req=$r%}`). Only
  `upload-seed.sh` inserts the texts, so do not copy files from the Git tree directly to `cfm/work/`. More in
  [tools/README.md](../../tools/README.md#i18npy).

---

## 3. Planning

### 3.1 What to settle first

| Question | Where it goes |
|---|---|
| Which VLAN is for management, which addresses do the managers have? | `global.rsc`: `mgmtVlan`, `managers` (primary first); `vlans.rsc` |
| Who is gateway, DNS and time server there? | a cfm router, otherwise `dns` and `ntp` in `global.rsc` |
| Which VLANs are there, and what may go where? | `vlans.rsc` (`zone`), `global.rsc` (`policy`) |
| One router or two with failover (VRRP)? | host file: `routerId`, without it = single router |
| **From where do you administer?** | `global.rsc`: `mgmtAccess`, `mgmtExtra`, see warning |
| Who may log in? | `global.rsc`: `users`, passwords with `$cfmSecret` |
| Which SSIDs in which VLAN? | `wifi.rsc` |
| What is connected to which port? | host files |
| Bundle cables, connect devices to two switches at once? | host file `bonds`, `mlag.rsc` |
| Should devices in a VLAN not see each other (IoT)? | `vlans.rsc`: `isolate` |
| Which device in which ring? | inventory |
| Where to store the RouterOS packages (about 20 MB per architecture)? | `global.rsc`: `pkgPath`, empty = storage of the manager |

> **Warning: do not lock yourself out.** After the first apply, all devices accept SSH and Winbox only from the
> management VLAN and from the networks in `mgmtExtra`. Telnet, FTP, WebFig and the API are off, Winbox by MAC address
> only works in the management VLAN. If your computer is somewhere else, add it to `mgmtExtra` first. cfm routers then
> also forward it into the management VLAN.

### 3.2 Conventions

cfm derives a lot from the VLAN ID. If you stick to this, you have less to enter:

* **Subnet:** VLAN 30 is `192.168.30.0/24` with gateway `.1`. Use `net` and `gw` for exceptions.
* **Routers with VRRP:** the real addresses are `.251`, `.252` … (250 + `routerId`), the gateway moves with the active
  router. Router 1 is preferred.
* **Names:** VLAN interfaces are called `vlan30`, VRRP interfaces `vrrp30`, the bridge is called `bridge`.
* **VLAN 88 is reserved for onboarding.** `192.168.88.0/24` matches the factory address of new devices. Do not use it
  for anything else.

### 3.3 Hardware and software

* **RouterOS** 7.22 or later (`rosMin`), 7.25.3 recommended. That version closes three security holes, and functions such
  as checking SSH host keys need 7.25 or later.
* **Manager:** any MikroTik device with enough storage for a few versions and, if it distributes updates, for the
  RouterOS packages. It needs internet access for that, or you place the packages by hand (8.6). A small router or a CHR
  as a VM is enough.
* **CAPsMAN:** the device can use its own radios as well (`capsmanRadios`), it does not need the role `ap` for that.
* **APs** need the new Wi-Fi driver: `wifi-qcom` (Wi-Fi 6) or `wifi-qcom-be` (Wi-Fi 7). Devices with the old `wireless`
  driver do not work. Devices with `wifi-qcom-ac` (hAP ac², cAP ac) do not take over the VLAN of an SSID from the
  CAPsMAN, `$cfmCheck` warns about that.

---
## 4. Data model

This chapter is for looking things up. All files are in `cfm/work/` and are RouterOS scripts that fill an array. You can
edit them in the cfm-Editor (8.1). `$cfmRelease` finds typos before anything is rolled out.

Two rules for all files:

* Comments (`#`) only between statements, never inside an array.
* Write an empty array as `({})`, not `{}`.

### 4.1 `global.rsc`

**Management and managers**

| Key | Meaning | Default |
|---|---|---|
| `mgmtVlan` | management VLAN | `10` |
| `managers` | addresses of the managers, primary first. The devices ask them in this order | |
| `mgmtAccess`, `mgmtExtra` | zones and individual addresses or networks from which SSH and Winbox work. In `mgmtExtra`, prefer single computers to whole networks (chapter 13) | `mgmt` / `{}` |
| `users` | admin users → group. Passwords: `$cfmSecret key=user.<name>` | |
| `adminUser` | `disable`: switch off the factory user `admin` as soon as a user of your own is active. `keep`: leave it alone | `disable` |
| `services` | enabled IP services with port, cfm switches off all others. Names as in RouterOS: `ssh`, `winbox`, `www` (not `http`), `www-ssl`, `api`, `api-ssl`, `telnet`, `ftp`, `reverse-proxy` | `ssh`, `winbox` |
| `sshHostKeys` | `pin`: devices and managers check each other's SSH host keys (RouterOS 7.25 or later, chapter 13). Recommended. `off`: off on purpose. Empty is off as well, but `$cfmCheck` warns | empty (off) |
| `mgrPath` | directory on the manager | `cfm` |

**Network and services**

| Key | Meaning | Default |
|---|---|---|
| `domain` | domain for DHCP and DNS names (`<name>.<domain>`). Not `.local`, that belongs to mDNS | `internal` |
| `policy` | who may go where: `"zone"="target,target"`, see below | |
| `allow` | allow lists for the policy, see below | `{}` |
| `dns`, `ntp`, `tz` | DNS and time servers for all devices that are not routers, and the time zone. Routers: `wan` in the host file | |
| `ipv6` | `prefix` = fixed prefix, empty = from the provider by DHCPv6-PD; `ula` = your own internal /48. Enabled per VLAN (10.6) | empty |

**How updates run**

| Key | Meaning | Default |
|---|---|---|
| `interval` / `reapply` / `watchdog` | interval of the agent / daily check without a new version / time until the rollback (2.2) | `15m` / `1d` / `5m` |
| `mgrTick` | how often the manager collects status, moves rings on, distributes secrets and sends notifications. Onboarding has its own interval of one minute | `10m` |
| `ringSoak` | waiting time ring 0→1 and 1→2. `"manual"` = only with `$cfmPromote` | `{"30m";"2h"}` |
| `archiveKeep` | how many versions stay in the archive, plus all that are still needed | `5` |
| `pkgPath` | storage of the RouterOS packages, e.g. `"usb1/cfm-pkg"` | empty = `<cfm>/pkg` |
| `rosChannel`, `rosMin` | update channel and minimum version for onboarding | `stable`, `7.22` |
| `onboard` | `timeout` of a session, `mtHosts` = MikroTik's update servers | `60m` |

**Logs and integrations**

| Key | Meaning | Default |
|---|---|---|
| `syslog`, `syslogFormat` | address of a syslog server (11.5, 11.6) and format: `syslog` for LibreNMS and Graylog, `default` = RouterOS's own format | empty, `syslog` |
| `logMemory` | what goes into the RAM log. The default leaves out configuration changes, they would push out everything else. The syslog server gets them anyway | `info,!system` |
| `wifiDebug` | detailed Wi-Fi log for measurements, `{"<device>"=<lines>}`, e.g. `{"cm1"=50000}` on the CAPsMAN (9.6). Empty it again afterwards | `{}` |
| `snmp` | SNMPv3, read-only: `{"from"={"192.168.10.31"};"user"="librenms";"auth"="SHA256";"contact"=…;"location"=…}` (11.5) | `{}` |
| `notify` | notifications (8.9): `url` = webhook, `stale` = when a device counts as silent, `licWarn` and `tlsWarn` = lead time for license and certificate, `site` = name in the message | empty, `30m`, `14d`, `14d` |
| `capsmanApi` | read access through the API for Home Assistant (11.1) | off |
| `tls` | certificates from a public CA (11.9) | `{}` |
| `netbox` | comparison started from NetBox (11.7) | `{}` |
| `lease` | static leases from outside (11.8) | `{}` |
| `hook` | Git host for the backup (11.10): `host`, `user`, with `sshHostKeys` also `hostKey` | empty |

**The policy.** The left side says where traffic comes from, the right side where it may go. Everything else is blocked:

```
"policy"={
  "mgmt"="*";
  "lan"="*wan,iot";
  "iot"="*allow:iot-cloud";
  "guest"="wan@192.168.20.250"
}
```

Here management may go anywhere, the LAN reaches the internet with NAT and the zone `iot`. IoT devices only reach the
targets of a list, guests reach the internet with a fixed NAT address.

* **Targets:** a zone, `wan` (the internet, without private networks), `mtupdate` (only MikroTik's update servers),
  `allow:<list>` or just `*` (everything).
* **NAT only when marked.** A `*` in front of the target means masquerade, `@<address>` behind it a fixed NAT address.
  Without either, traffic is only routed. The internet router then needs a route back into your network.
* Zones without internet access automatically ask the router's DNS, even if a device has a foreign DNS server built in.

**Allow lists (`allow`).** A list contains names, addresses or networks:
`"iot-cloud"={"cloud.example.com";"203.0.113.10"}`.

* Only certain ports: `"cloud.example.com:tcp/443,8883"` or `":udp/123"`.
* A domain with all subdomains: `"*.example.com:tcp/443"`. This suits clouds with changing addresses: the router
  remembers every address it has answered itself for this domain. The device has to use the router as its DNS for that.
* Access for a single device only: `allow` in `leases.rsc` (4.6). How to find out the targets: 10.2.

### 4.2 `vlans.rsc`

The key is the VLAN ID as text: `"30"={"name"="IoT";"zone"="iot";"dhcp"="100-200"}`.

| Field | Meaning |
|---|---|
| `name`, `zone` | display name and firewall zone |
| `net`, `gw` | your own subnet and host part of the gateway, otherwise `192.168.<VID>.0/24` and `.1` |
| `dhcp`, `lease`, `dns` | DHCP range as host parts (`"100-200"`), lease time, DNS server for the clients |
| `dhcpGw` | a different gateway for the DHCP clients, e.g. the internet router in the same network (`"dhcpGw"=1`, 10.3) |
| `ntp` | `"redirect"`: the router always answers time requests from the VLAN. For devices with a built-in time server |
| `limit`, `limitClient` | bandwidth `"download/upload"` for the whole network or per client, e.g. `"50M/10M"`. Units `k`, `M`, `G`, no decimals. Applies to all routed traffic of the network, also into other zones. Under `limit` the clients share the bandwidth evenly |
| `l3` | `"no"`: the router has no address in this VLAN |
| `isolate`, `isolateAllow` | separate clients, with exceptions, see below |
| `ipv6` | `"yes"` or a subnet ID of your own (10.6) |
| `asymRouting` | only with the internet router in the LAN (10.3) |
| `onboard` | `"yes"`: the onboarding VLAN, exactly one |
| `vrid` | VRRP ID, only needed with VRRP and a VLAN ID above 255. Such VLANs also need `net` |

**Separating clients (`isolate="yes"`).** Devices in this VLAN only reach the gateway, not each other, not even through
different APs or switches. This suits IoT and guests. What they may do on the internet or in other zones is still
decided by the policy.

* **Exceptions:** `"isolateAllow"="zigbee-hub,printer"` with names from `leases.rsc` or MAC addresses. These devices
  reach all others and vice versa.
* **Limits:** only ports with a pure access profile for the VLAN and its SSIDs are separated. `$cfmCheck` warns about
  hybrid ports. IPv6 does not work there.
* **Multicast does not pass either.** Devices that look for each other (streaming, printers) do not find each other there.
* **PPSK:** a passphrase that leads into a separated VLAN needs an SSID whose VLAN is separated as well. Otherwise
  `$cfmCheck` warns.
* **Cost:** traffic of these ports goes through the CPU instead of the switch chip.
* **After replacing a router,** make a release so that its new MAC address reaches the devices.

### 4.3 `profiles.rsc` – port profiles

A port gets its behavior from a profile in the host file, e.g. `"ether5"="access:40"`.

| Profile | Effect | Use |
|---|---|---|
| `trunk` | all VLANs tagged | between cfm devices |
| `trunk-ap` | management and the Wi-Fi VLANs tagged | to an AP |
| `access:<vid>` | one VLAN untagged, blocked as soon as a switch appears there (BPDU guard) | end devices |
| `vport:<vid>` | like `access`, but without this block | virtual machines, ports with a switch behind them |
| `hybrid:<vid>` | one VLAN untagged, all others tagged | phones with a PC, existing switches |
| `wan` | not in the bridge | internet connection of a router |
| `off` | switched off | unused ports |

You create your own profiles with `tag` (`"*"`, zones, VLAN IDs, `"!x"` excludes), `untag` (`"arg"` = the value after
the colon), `edge`, `bridge` and `disabled`.

If a new cfm version brings a profile, it is missing from your `profiles.rsc` until you add it. `tools/upload-seed.sh
--site` names such profiles, and `$cfmCheck` reports when a host file uses an unknown one.

### 4.4 `wifi.rsc`

The whole Wi-Fi configuration in one file. This overview lists all keys. Chapter 9 explains how you plan channels, get
clients to the right AP and switch SSIDs.

```
:global cfmWifi {
  "master"="main";
  "ssids"={
    "main"={"ssid"="Home";"vlan"=20;"bands"="2,5,6"};
    "iot"={"ssid"="Home-IoT";"vlan"=30;"bands"="2";"sec"="wpa2-psk";"ft"="no";"pmf"="disabled"};
    "guest"={"ssid"="Guest";"vlan"=40;"bands"="2,5";"switch"="off";"autoOff"="50h"}
  };
  ...
}
```

**SSIDs**

| Key | Meaning |
|---|---|
| `ssids` | per SSID a short key (only `a-z`, `0-9`) with `ssid`, `vlan` and `bands`. Passphrase: `$cfmSecret key=psk.<key>`, for WPA2 with 8 to 63 characters |
| `master` | the most important SSID. It is on the air on all bands and keeps running when the CAPsMAN fails (9.1) |
| `defaults` | defaults for all SSIDs: `sec`, `ft`, `ftOverDs` (fast roaming), `pmf`, `isolation`, `rrm`, `wnm` |
| `fallback="yes"` | on an SSID: this one also keeps running when the CAPsMAN fails (9.1) |
| `switch`, `autoOff` | on an SSID: can be switched on and off, optionally with a time limit (9.8) |
| `ppsk`, `ppskOnly` | several passphrases with their own VLAN on one SSID, see below |
| `mlo` | Wi-Fi 7 on several bands at once, globally or per SSID, see below |

**Channels and power**

| Key | Meaning |
|---|---|
| `channels` | per band `"2"`, `"5"`, `"6"` the allowed channels (`freq`), width (`width`) and technology (`band`). The CAPsMAN picks from them |
| `radios` | per AP and band a fixed channel, a selection of its own or `"off"`: `"radios"={"ap1"={"5"="5180/80"};"ap2"={"2"="off"}}`. Width optional with `/20`, `/40`, `/80`, `/160` |
| `txPower` | per AP and band the transmit power at the antenna port in dBm: `"txPower"={"cm1"={"2"=14;"5"=17}}`. Without an entry the country limit. With external antennas do the math yourself: at most limit − antenna gain + cable loss |
| `dfs` | how long an AP may listen for radar before transmitting: `no-cac`, `1min-cac` (template) or `10min-cac`, under `channels` → `"5"` for all, in the map `dfs` per AP (9.2) |
| `reselect` | time of day when the CAPsMAN picks channels again |
| `be` | Wi-Fi 7 per AP and band: `"be"={"ap1"="5,6"}`. Without an entry even a Wi-Fi 7 AP only uses Wi-Fi 6 |
| `others` | other radio networks (Zigbee, Thread …) the channel proposal should consider (9.5) |

**Steering clients**

| Key | Meaning |
|---|---|
| `steer` | per band: the signal below which a client gets suggestions for a better AP, is rejected or disconnected (9.6) |
| `minSignal` | minimum signal for joining, on bands without `join`/`drop` (9.6) |

`$cfmCheck` checks frequencies and widths against the EU rules, warns about DFS on APs that transmit on their own when
the CAPsMAN fails, and about channels that cover a fixed Zigbee channel.

**6 GHz** only allows WPA3 with protected management frames. Put this at the channel, then it applies to all SSIDs on
this band: `"6"={"band"="6ghz-ax";"sec"="wpa3-psk";"pmf"="required";…}`.

**Several passphrases on one SSID (PPSK).** Each passphrase leads into its own VLAN:

```
"ppsk"={"iot"={"cameras"={"vlan"=31;"isolation"="yes"}}}
```

The passphrase goes into the vault: `$cfmSecret key=ppsk.iot.cameras value=…`. The normal passphrase of the SSID stays
valid and leads into the SSID's VLAN. With `"ppskOnly"="yes"` on the SSID only the PPSK passphrases are valid (not on
the `master` SSID). This only works with `sec="wpa2-psk"` and with APs using `wifi-qcom`. Changing or removing a
passphrase disconnects the devices using it. With `"expires"` a passphrase runs out, e.g. for guests.

**Wi-Fi 7 (MLO)** is off by default. RouterOS can only carry one VLAN across several bands per AP, that of the `master`
SSID, and up to 7.24 it does not support fast roaming with it. To try it: `"mlo"="enabled"` on the `master` SSID, set
`be` for the Wi-Fi 7 APs, release and run `cfm-reprov-all` on the CAPsMAN (9.8). The CAPsMAN's own radios stay without
MLO.

**Less range on 5745–5825 MHz.** In Germany an AP may only use 14 dBm there, 23 on 5180–5240 and 30 dBm on 5500–5700
(DFS). So the template avoids the upper range. More in 9.2.

### 4.5 `wireguard.rsc`

Remote access for admins (10.4), linking two sites and dynamic DNS (10.5).

| Key | Meaning |
|---|---|
| `listenPort`, `net` | UDP port and a subnet of its own for the admin tunnels. The subnet must not appear in any VLAN |
| `peers` | per admin `"<name>"={"pubkey"=…;"addr"=<host part>}`. Empty = remote access off |
| `self` | `name` = short name of this site, `ddns` = dynamic DNS: `type` (`dyndns2` or `cloud`), `url`, `name`, optionally `ipUrl` and `interval` |
| `sites` | per remote site `pubkey`, `endpoint`, `port`, `nets`, `domain`, `dns`, if needed `via` (10.5) |

All routers of a site share one private key per purpose from the vault (`wg.admin`, `wg.site`). You set the login for
the dynamic DNS provider with `$cfmSecret key=ddns.auth value="user:password"`.

### 4.6 `leases.rsc`

Fixed addresses per VLAN. The name also becomes a DNS name (`printer.<domain>`):

```
:global cfmLeases {
  "30"={"printer"={"mac"="02:00:00:00:00:30";"ip"=20};"camera-yard"={"mac"="02:00:00:00:00:31";"ip"=21}}
}
```

* `ip` is the host part, here `192.168.30.20`. Use addresses outside the DHCP range and not `.251` to `.254`, those
  belong to the routers.
* **`"wifi"="yes"`:** on every SSID the device ends up in the VLAN of this lease, e.g. a company laptop with the normal
  passphrase in the guest VLAN. Its MAC has to be fixed for that. Many phones and laptops change it per SSID, this can
  be switched off per network.
* **`"allow"={"*pv-cloud"}`:** access for this device only, with the lists from `global.rsc` (4.1). A `*` in front means
  with NAT. The rules of the zone stay as they are.
* **Moving to another VLAN:** the MAC may appear in several VLANs, the name may not. Give the old entry another name in
  the meantime (`printer-old`) and delete it afterwards.
* **Device already on the network:** it keeps its previous address, often even after a reboot, while the name already points
  to the new one. After the release, remove the old lease on the router that currently serves DHCP (with VRRP the master):
  `/ip/dhcp-server/lease/remove [find where dynamic and address=192.168.30.57]`. Then reconnect or reboot the device.

Without entries the file says `:global cfmLeases ({})`. Leases can also be added from outside, e.g. from Proxmox (11.8).

### 4.7 `mlag.rsc`

Two switches to which servers or other switches connect with one cable each and which behave like one. If one fails,
everything continues over the other (basics: 19.5).

```
:global cfmMlag {
  "core"={"nodes"="sw1,sw2";"primary"="sw1";"peer"="sfp-sfpplus3,sfp-sfpplus4";"stpPrio"="0x4000";
    "bonds"={"pve1"={"id"=11;"ports"="ether1";"profile"="trunk"};
             "nas"={"id"=12;"ports"={"sw1"="ether2";"sw2"="ether5"};"profile"="access:177"}}}
}
```

* `nodes` are the two switches, both in the same ring. `peer` are the ports of the direct link between them.
* `bonds`: per dual-connected device one entry with its own `id`. Ports as text apply on both switches.
* The ports from `mlag.rsc` must no longer be in the host file. The device at the other end needs an LACP bond.
* **Roll out** with `all=yes`, both switches and the connected cfm devices together, ideally in a maintenance window.
* Routing in the switch chip does not work with MLAG, cfm switches it off.
* From RouterOS 7.25 on there are also `lacpFallback` and `initDelay`.

### 4.8 `dns.rsc`

DNS of the routers: upstreams, blocklists, exceptions, forwarding, your own names and the query log. Daily use: 10.1.

```
:global cfmDns {
  "servers"={"9.9.9.9";"149.112.112.112"};
  "cache"="64M";
  "adlists"={"https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts"};
  "allow"={"example.com"};
  "forward"={"site2.example"="192.168.99.2"};
  "records"={"iot-hub"="192.168.10.60";"wiki"="nas"};
  "log"={"memory"=20000;"syslog"="no"};
  "self"={"zones"={"lan"};"deny"={"tracker.example"};"hours"=2}
}
```

| Key | Meaning |
|---|---|
| `servers` | upstream servers. Without an entry the router asks the servers from `wan.dns` in the host file |
| `cache` | size of the DNS cache. Needed with blocklists, a good 7 MB per 100,000 names |
| `adlists` | blocklists in hosts format. RouterOS reloads them every 4 hours |
| `allow` | exceptions, always including subdomains |
| `forward` | forward a domain to another DNS server, e.g. that of another site |
| `records` | your own entries, see below |
| `log` | record queries: `memory` = lines in RAM, `syslog="yes"` = also to the syslog server |
| `self` | clients see their blocked queries and unblock them for a while (10.1): `zones`, `hours`, `deny`, `user`, for https `name` and `addr` |

**Your own entries (`records`)** go to all routers and to devices that answer DNS themselves:

```
"records"={
  "iot-hub"="192.168.10.60";
  "nas"={"192.168.10.5";"fd00:10::5"};
  "wiki"="nas";
  "dev.example"={"a"="192.168.10.7";"sub"="yes";"ttl"="1h"}
}
```

An IPv4 address becomes an A record, an IPv6 address an AAAA record, a name a CNAME. Names without a dot get the domain
from `global.rsc`. The long form knows `a`, `aaaa`, `cname`, `sub="yes"` (also all subdomains) and `ttl`. `$cfmCheck`
rejects names that already exist as a lease or device. Blocking does not work here, use `adlists` for that.

### 4.9 `authorized_keys.<user>`

Optional: SSH keys of the admins, one file per person, e.g. `authorized_keys.alice` for the user `alice` from `users`.
Format as with OpenSSH, one line per key. RouterOS accepts `ssh-ed25519`, `ssh-rsa` and `sk-ssh-ed25519@openssh.com`,
but no options in front of the key.

* The file is meant to be complete: cfm removes everything not in it on all devices, including keys of this user added
  by hand.
* **Revoking a key:** delete the line, release. **Revoking all keys:** empty the file, release. Do not delete it:
  without a file cfm does not touch the user's keys.
* Once a user has a key, RouterOS refuses SSH logins with a password for them. Winbox and WebFig still work with the
  password.

### 4.10 `meta/inventory.rsc`

`"<name>"={"serial"=…;"role"=…;"ring"=0|1|2;"ip"=<management address>}`. The manager adds devices itself when it adopts
them, but you can edit the file too. Changes take effect immediately.

### 4.11 `hosts/<name>.rsc`

**For all devices**

| Key | Meaning |
|---|---|
| `ports` | port → profile (4.3) |
| `portDefault` | profile for all Ethernet ports not listed |
| `bonds` | bundle cables: `{"bond1"={"slaves"="sfp-sfpplus1,sfp-sfpplus2"}}`, LACP by default. With `"mode"="active-backup"` and `"primary"` only one cable is active at a time. `"hash"` decides how traffic is distributed (default `layer-2-and-3`). The bond's profile goes under `ports` |
| `stpPrio` | priority in the spanning tree, e.g. `"0x4000"` for the central switch |
| `stp` | `"none"` switches spanning tree off, for a manager in a VM with one card per VLAN |
| `links` | expected cabling for `$cfmLinks`: `{"ether1"="rtr1:ether2";"ether8"="-"}`, `-` = nothing may be connected here |
| `location` | location for SNMP |
| `portSwitch` | a switchable port, see below |

**For routers**

| Key | Meaning |
|---|---|
| `routerId` | 1 to 4, switches VRRP on. The lowest number is the preferred router |
| `wan` | internet connection: `{"if"="ether1";"dhcp"="yes"}` or `{"if"="vlan20";"gw"=…;"dns"=…}`, optionally `addr`, `ntp`; for IPv6 `dhcp6="yes"` or `gw6` (10.6) |

**For all others**

| Key | Meaning |
|---|---|
| `gw`, `dns`, `ntp` | gateway, DNS and time server of its own instead of the defaults from `global.rsc` |
| `cpuVlans` | VLANs in which the device has an address itself, e.g. `{165;175}`. For devices that still route themselves (7.3) |
| `bridgeFrames` | `"admit-all"`: the bridge still accepts untagged packets, for an address in VLAN 1 |
| `igmp`, `dhcpSnoop` | role `switch` only: IGMP snooping, DHCP snooping |
| `capsmanRadios` | CAPsMAN only: `"yes"` = its own radios are used as well |

**A switchable port (`portSwitch`)** changes its VLAN at the push of a button, e.g. at a docking station used by both a
private and a company laptop:

```
"portSwitch"={"dock"={"port"="ether5";"alt"="access:175";"button"="reset"}}
```

Normally the profile from `ports` applies. You switch with the script `cfm-port-dock-toggle` (or `-alt`, `-normal`),
from Home Assistant (11.3) or with the device's mode or reset button. The port then goes down briefly so that the laptop
gets a new address. If an apply is running, the switch waits until it is done. A release does not change the
switch state. While switched, the port only carries the other profile: an admin laptop there no longer reaches the
management VLAN. On some devices the button is unreliable, whereas Home Assistant shows the state.

**Changing central values for one device** works directly in the host file, e.g. `:global cfmVlans; :set
($cfmVlans->"119"->"l3") "no"`.

---

## 5. Roles

`base` applies to every device. The other roles come on top, several at once if needed.

| Role | What it sets up |
|---|---|
| `base` | name, bridge with VLANs, ports by profile, management address, route, DNS and time · services only from management · small firewall (on routers the role `router` does this) · users and SSH keys, factory user `admin` off · syslog, SNMP, neighbor discovery (LLDP) · bonds, MLAG, separated VLANs, switchable ports · RouterBOARD firmware matching RouterOS, with one reboot · certificates |
| `switch` | IGMP snooping and DHCP snooping. `base` handles the ports |
| `router` | addresses in all VLANs, redundant with VRRP if wanted · firewall by policy, NAT, allow lists · DHCP with static leases · DNS including blocklists and self-service · time server · bandwidth limits · WireGuard, dynamic DNS, IPv6. It switches off routing in the switch chip, which would bypass the firewall |
| `ap` | connects the AP to the CAPsMAN and sets up the copy of the most important SSID in case it fails |
| `capsman` | the whole Wi-Fi configuration from `wifi.rsc` for all APs. Exactly one device as soon as there are APs, the manager if you like |
| `manager` | the commands of this guide, distribution, onboarding, notifications. To let it control the Wi-Fi as well, give it the role `capsman` too |
| `manager-backup` | mirrors the primary, does not release anything itself. After a promotion it takes over (chapter 12) |

**Your own firewall rules** belong in the chain `local-input` on all devices, on routers also in `local-forward`, best
in `hosts/<name>.post.rsc`. They apply before the last rule, which drops everything else.

---
## 6. Getting started

You need a computer with Linux or macOS. The tools from `tools/` run there, only RouterOS runs on the devices.

| What | What for |
|---|---|
| bash, OpenSSH (`ssh`, `sftp`) | uploading and saving. Access to the manager needs an SSH key, the script cannot ask for a password |
| Python 3 (no extra packages) | creating the template, checks before the upload |
| Git or the release archive | the code of cfm |

All tools are described in [tools/README.md](../../tools/README.md).

### 6.1 Adapting the template

Your data lives separately from the code in a directory of its own, the **overlay** (`site/` or `site-<name>/`). Git
ignores it, new cfm versions do not overwrite it.

**With the wizard (recommended):** open `tools/wizard/site-wizard.html` in the browser, enter network, devices, cabling
and Wi-Fi, download the ZIP and unpack it in the main directory of cfm. You get all files and, with `ONBOARDING.md`, a
plan that lists steps 6.2 to 7.3 for your devices in the right order. Details: 6.5.

**By hand:** the script copies the example data and fills in the most important values:

```bash
tools/new-site.py site --name cm1 --uplink ether1 --user <your-user> --mgmt-extra <admin-pc>/32
```

The example network is made up. So go through the steps in the `STAND.md` that comes with it: addresses, inventory, host
files, Wi-Fi. Afterwards the file also serves as a logbook for your site. Notes and lists in the overlay stay on your
computer, only the configuration files are uploaded.

### 6.2 Primary manager

1. **Connect it.** One port of the manager is connected to a trunk that carries the management VLAN tagged.

2. **Upload the template**, the first time together with the inventory:
   ```bash
   tools/upload-seed.sh admin@<current-address> --overlay site --seed-inventory --bootstrap
   ```
   The script checks all files first. `--bootstrap` adds the `bootstrap-manager.rsc` from the overlay. It contains the
   manager's name, address and uplink. Have another look at it before the next step.

   If the device has a directory `flash` under Files, everything outside it is lost on reboot. Then add `--base
   flash/cfm` and set `"mgrPath"="flash/cfm"` in `global.rsc`.

3. **Start the bootstrap** in the device's terminal:
   ```
   /import bootstrap-manager.rsc
   ```
   The device resets itself to an empty configuration and reboots. This ends your SSH session. Files, users, passwords
   and SSH keys are kept. It then sets itself up as manager, creates version v1 and adopts itself as the first device.

4. **Done?** The manager is now reachable at its management address on the uplink. At the end the log shows `cfm-BST025
   Primary manager ready`:
   ```
   /log print where message~"^cfm-"
   ```
   If it shows `cfm-BST023 Bootstrap failed: …` instead, fix the cause and import once more with `clean="no"` at the top
   of the file, then without a reset.

Two special cases:

* **Manager in a VM:** one network card per VLAN, profile `vport:<vid>` and `stp="none"` in the host file. RouterOS
  renumbers the cards after the reset, check the assignment by MAC address. The manager is only reachable at its
  management address after the first apply, until then through the console.
* **Device powered only through ether1 (PoE, e.g. hAP ax³):** start it in CAPs mode: hold the reset button while
  plugging it in until the LED stays lit after about 10 seconds. Then ether1 is reachable without a firewall.

> **From now on, upload without `--seed-inventory`.** The manager maintains the inventory itself from here on. The
> script stops if it already contains real serial numbers. A normal upload only brings new code, the manager keeps your
> data (8.1).

### 6.3 Setting secrets

Load the cfm commands in the manager's terminal. You will also do this at the start of every later session:

```
/system script run cfm-mgr
```

Then the passwords:

```
$cfmSecret key=user.<name> value="…"     # per user from global.rsc users
$cfmSecret key=psk.<ssid> value="…"      # per SSID from wifi.rsc
$cfmSecret key=vaultpw value="…"         # password for the encrypted backup of the vault
```

Use a long random password for `vaultpw` and keep it outside the manager, ideally in a password manager. Every adopted
device may read the encrypted backup, only this password protects its content. Without it the backup is worthless in an
emergency.

The manager distributes the secrets as soon as a device has applied successfully. The CAPsMAN stays off until the
passphrase of the `master` SSID is there.

**From now on, work with your own user.** As soon as it is active on a device, cfm switches off the factory user `admin`
there.

### 6.4 Order of the devices

1. **Router**, because it provides gateway, DNS, time and internet access for updates during adoption.
2. **Switches** on the way outwards, so that the management and onboarding VLANs arrive everywhere.
3. **Backup manager**, e.g. with the roles `switch,manager-backup`.
4. **CAPsMAN**, ideally a device that does not run as a VM. Without a device of its own, give the role to the primary
   manager as well, e.g. `switch,capsman,manager`.
5. **APs.**

A device never comes before the device it is connected to. The wizard's plan takes care of that.

### 6.5 Configuration wizard

`tools/wizard/site-wizard.html` is a single file and runs in the browser without a network. Nothing leaves your
computer. The state stays saved in the browser and can be stored as `wizard.json`.

**Where the devices come from**

* **New setup:** enter everything in the dialog.
* **Taking over a running network:** the wizard reads the exports of your devices and takes model, serial number, ports,
  VLANs and cabling from them. The fastest way is to collect everything over SSH in one file:
  ```bash
  for d in 10.0.99.1 10.0.99.21; do echo "### cfm-device $d"; ssh admin@$d /export terse
    ssh admin@$d /ip/neighbor/print terse; done > all.rsc
  ```
  Check the port profiles in particular afterwards. A port that may have a switch behind it needs `vport` instead of
  `access`, an export does not show that.
* **From NetBox** or from a saved `wizard.json` (11.7).

**The steps:** network (management, VLANs, your access), devices (roles, ring, uplink and remote end), Wi-Fi (SSIDs,
country), extras (syslog, notifications, SNMP), check and download. Simple networks get by with the defaults, "All
options" shows the rest. The first SSID becomes the `master` SSID.

**The result** is a ZIP with the overlay and `ONBOARDING.md`. This plan gives the ready-made commands for every device,
also for devices you take over with or without a reset, and warns about pitfalls, e.g. when a new device sits between
the manager and the existing network.

The wizard does not cover bonds, MLAG, WireGuard, allow lists and static leases, you add those later. If your input
changes, `tools/new-site.py --from <site>/wizard.json --force` creates the overlay again.

---

## 7. Adopting devices

### 7.1 Automatically (recommended)

You plug in a device in factory state where it belongs, the manager does the rest. Requirement: all switches on the way
there already belong to cfm.

1. **Register it**, with serial number and password from the label (leave out `pw` if there is no password on the
   label):
   ```
   $cfmRegister name=ap3 serial=HG1234567 role=ap ring=1 ip=192.168.10.33 pw="…"
   ```
   Also create the host file `hosts/ap3.rsc` with the uplink port and make a release.

   > **Tip:** scan the data matrix code on the label with your phone instead of typing the serial number. Otherwise you
   > only notice a typo late: the device simply gets no configuration.
2. **Open the port:**
   ```
   $cfmOnboard sw=sw1 port=ether5 name=ap3
   ```
3. **Plug it in and switch it on.** The manager checks the serial number, updates RouterOS if needed, resets the device
   to an empty configuration, adopts it and sets the port back to its profile. This takes 5 to 15 minutes.
   `$cfmOnboardStatus` shows the progress, `$cfmOnboardAbort` cancels.

**What matters**

* **The target port needs a trunk profile** (`trunk`, `trunk-ap`). Afterwards the device talks in the tagged management
  VLAN, on an access port it would be gone. `$cfmOnboard` checks this first.
* **Connect routers through a LAN port.** In factory state `ether1` is the internet connection with a firewall.
  If the router is to be connected through `ether1` later (e.g. because of PoE), enter the LAN port as `trunk` in the
  host file for the time being. After the adoption, move the cable and remove the entry again.
* **Start devices powered only through ether1** (e.g. hAP) **in CAPs mode:** hold the reset button, plug in the cable,
  only let go when the LED stays lit after about 10 seconds. At 5 seconds it blinks, that would be the normal reset. On
  a running device use `/system reset-configuration caps-mode=yes`.
* **If the session waits in `devmode`,** the device blocks functions cfm needs in factory state. You can only release
  this at the device: in the terminal (WebFig or SSH) `/system/device-mode/update mode=advanced`, then within 5 minutes
  briefly press the mode or reset button or switch the power off and on. Then it continues by itself.
* **Only one device at a time.** Use the queue for several (7.5). Releases during a session are no problem.
* **Unknown devices** in the onboarding VLAN are shown by `$cfmPending`, `$cfmApprove` releases them.
* **If something hangs,** the session ends after `onboard.timeout` (60 minutes), and the port goes back.

**The switch at the target location does not belong to cfm yet,** for example with the first device behind an existing
switch. Then you switch the port yourself:

```
$cfmOnboard manual=yes name=ap3 sw=core port=ether7
```

Put the port into the onboarding VLAN by hand first (untagged, PVID = onboarding VLAN, `frame-types=admit-all`) and to the right profile after
the end. The manager reminds you of this in the log. `sw` and `port` are only notes here.

### 7.2 Manually with a bootstrap file

For special cases or when there is no onboarding VLAN yet:

1. `$cfmBootstrap` creates `cfm/cfm-bootstrap.rsc` on the manager.
2. Put the file on the device, adjust `ip` and `uplink` at the top and start it: `/import cfm-bootstrap.rsc`.
3. On the manager: `$cfmEnroll name=sw3 ip=192.168.10.23 role=switch ring=1`.

The uplink must have a trunk profile in the host file. Otherwise the device loses its connection with the first apply,
and the watchdog rolls back.

### 7.3 Taking over devices from a running network

Save the device first (`/export terse`, `/system/backup/save`) and build the host file from its real export. Pay
particular attention to the ports: the uplink gets the profile the other side provides today, e.g. `hybrid:20`. Ports
that may have a switch behind them get `vport` instead of `access`. Start with one device in ring 0.

**With a reset,** if nothing of its own has to stay:

1. `$cfmBootstrap name=<device>` creates a bootstrap file for exactly this device. Put it on the device.
2. `/system/reset-configuration no-defaults=yes keep-users=yes skip-backup=yes run-after-reset=<device>-bootstrap.rsc`
3. On the manager `$cfmEnroll …` as in 7.2.

Functions of its own that should stay belong into `hosts/<device>.post.rsc` first.

**Without a reset,** if scripts or services should stay. cfm leaves everything alone that does not come from it:

1. Create by hand what the bootstrap does otherwise: the user `cfm` (group `full`) with the manager's key (it is
   under `keys` in the file from `$cfmBootstrap`), the interface `vlan<MGMT-VID>` on the bridge and the management
   address. The bridge must be called `bridge`. cfm takes over VLAN interfaces with other names and renames them. If the
   management interface has several addresses, give the right one the comment `cfm:ip:mgmt` first, otherwise cfm takes
   the first one.
2. Adopt without applying right away: `$cfmEnroll name=<device> ip=<ip> role=<role> ring=<0-2> noapply=yes`
3. See what would change: `$cfmPlan host=<device>`. Objects from the `post.rsc` are missing there.
4. Apply: `$cfmPush host=<device> force=yes`
5. Clean up: `$cfmAudit host=<device>` shows what cfm does not know. Remove what is not needed with `op=purge`, mark
   what should stay with `op=mark`. Look in particular at bridge VLAN entries with several VLAN IDs, they interfere with
   cfm's.

**The device still routes itself,** e.g. a central switch before the new router takes over? Then the role `switch` is
enough, its addresses and routes stay. In the host file set `cpuVlans` (all VLANs in which it has an address) and its
own values for `gw`, `dns` and `ntp`. Services for others, such as DHCP or DNS, you allow in the `post.rsc` in the chain
`local-input`, otherwise cfm's firewall blocks them.

### 7.4 Replacing, resetting and removing devices

* **Replacement:** register it under the same name with the new serial number and adopt it as in 7.1. The old serial
  number and its key are replaced. A replaced AP gets the same interfaces on the CAPsMAN.
* **Device was reset:** `$cfmOnboard … name=<name>` once more. The manager has stored the password from the label.
* **Device removed:** delete its line from `meta/inventory.rsc` and its host file, then release. After two runs of its
  automation (`mgrTick`) the manager also deletes the read access `cfmd-<name>`. It keeps the keys: if the device comes
  back, add both again and release. It then carries on without a new adoption.
* **AP removed:** the CAPsMAN then also removes the interfaces of the AP. An AP that is only switched off keeps them.

### 7.5 Several devices: the queue

The manager adopts registered devices one after the other and only opens the next port when the previous device is done.
So an AP can be connected to a switch that is itself only adopted in the same queue:

```
$cfmRegister name=sw2 serial=HG2345678 role=switch ring=1 ip=192.168.10.22 pw="…"
$cfmRegister name=ap3 serial=HG1234567 role=ap ring=1 ip=192.168.10.33 pw="…"
$cfmOnboardQueue add name=sw2 sw=sw1 port=sfp1
$cfmOnboardQueue add name=ap3 sw=sw2 port=ether5
$cfmOnboardQueue start
```

Connect all devices beforehand, they wait until it is their turn. `$cfmOnboardQueue` alone shows the list.

**Easier with a file:** the wizard puts an `onboarding-queue.csv` into the ZIP. Add serial numbers and passwords, upload
it to the manager and read it in. The manager registers the devices at the same time and deletes the file afterwards if
it contains passwords:

```text
name;sw;port;serial;ip;role;ring;pw
sw2;sw1;sfp1;HG2345678;192.168.10.22;switch;1;…
ap3;sw2;ether5;HG1234567;192.168.10.33;ap;1;…
```
```
$cfmOnboardQueue add file=onboarding-queue.csv
```

**If something goes wrong,** the queue stops, because the next devices often depend on the failed one. Fix the cause,
then `start` for another attempt or `skip` to leave the device out. `stop` pauses after the current device, `clear`
empties the list.

---
## 8. Daily work

The commands in this guide run in the terminal of the primary manager. Load them once at the start of every session:

```
/system script run cfm-mgr
```

The usual sequence is always the same: **change a file → `$cfmDiff` → `$cfmPlan` → `$cfmRelease` → `$cfmStatus`.**

### 8.1 Editing files

**In the browser with the cfm-Editor** is the most convenient way. Set it up once:

1. Open `tools/editor/install.html` on your computer and drag the button "cfm" into the bookmarks bar.
2. Open the manager's WebFig, click the bookmark and log in with a user of the group `full`.
3. Choose "cfm-Editor".

This needs the service `www` or `www-ssl` in `services`. The bookmark loads nothing from the internet, the code comes
from the manager.

Choose the file on the left, Ctrl+S saves and checks the syntax. The buttons at the top cover the whole sequence: check,
diff against the release, dry run, release, promote, status. In addition there are "Channels" and "Wi-Fi scan" for
channel planning (9.2) and "Wi-Fi sign", which prints an A4 sheet with a QR code for guests. If someone has changed the
open file in the meantime, for example an automation that adds a lease, the editor shows it and lets you see the
differences.

**Other ways:**

* in the terminal: `/file edit cfm/work/vlans.rsc contents`, Ctrl+O saves. You cannot type new umlauts or accents there.
* in Winbox under Files or by SFTP. Caution: RouterOS immediately runs files ending in `.auto.rsc` when they are
  uploaded.

**Backup on your computer.** The manager keeps your data, the overlay is a copy:

```bash
tools/pull-site.sh admin@<manager> --overlay site      # fetch from the manager into the overlay
tools/upload-seed.sh admin@<manager>                    # upload new cfm code, your data stays
tools/upload-seed.sh admin@<manager> --overlay site --site   # also upload your data and replace it there
```

With `--site` the script first names every file that differs on the manager. Automatic backup to a Git repository:
11.10.

**Updating cfm:** unpack the new archive, `tools/upload-seed.sh admin@<manager>`, on the manager `/system script run
cfm-mgr`, `$cfmDiff`, `$cfmRelease`. The new code of the manager commands applies immediately, that of the devices with
the release. The script first checks whether your state is recent enough for this update, and otherwise tells you which
version you need first. Read the release notes, especially "Changes required".

### 8.2 Release and rollout

```
$cfmRelease msg="VLAN 180 for cameras"
$cfmStatus
$cfmPromote                # optional: do not wait for the next ring
```

First `$cfmRelease` checks everything that can be checked without the devices: syntax, unknown VLANs, zones and
profiles, duplicate addresses, wrong services and much more. If it finds errors, it stops before anything is rolled out.
With `force=yes` you deliberately release anyway.

Then ring 0 gets the new version. The manager only triggers the devices and does not wait for them. An apply takes a few
seconds on small devices and up to half a minute on large routers with many leases, longer the first time after an
update of cfm. The status shows the new version as soon as a device is done. Without `$cfmPromote` the rings move on by
themselves (2.5).

There are never two releases at once. If one is already running, for example from an automation, the second one waits up
to 2 minutes. Other commands also wait while the manager is checking something. If you aborted a command with Ctrl-C, the
next one can therefore take up to 30 seconds longer.

If you aborted `$cfmRelease`, `$cfmPromote` or `$cfmRollback` itself, the manager regards it as still running for up to
10 minutes, because a large release may take that long. Until then the next one stops with `cfm-MGR072`. If you are
sure that none is running any more, release the lock right away:

```
:global cfmRelBusy; :set cfmRelBusy
```

> Write the note without umlauts or accents if you pass the command as an argument to `ssh`. RouterOS loses them
> otherwise.

### 8.3 Seeing beforehand what changes

```
$cfmDiff                       # latest release against the working state
$cfmDiff ver=40 to=41          # compare two releases
```

`$cfmDiff` names changed files, the devices affected and the changed lines.

```
$cfmPlan host=sw1
```

`$cfmPlan` goes one step further: the device plays through the working state without changing anything and reports every
change (`new`, `changed`, `removed`). It skips commands from `hosts/<device>.post.rsc`, because anything may be in
there. The result is also stored in `cfm/state/<device>/plan.txt`.

```
$cfmShow host=sw1              # what applies to this device: ports, VLANs, Wi-Fi, leases …
$cfmShow host=sw1 ver=41       # the same from release 41
$cfmShow host=sw1 objects=yes  # every object with its target values, live from the device
```

**Preparing a larger change:** put a complete state like `work/` into a directory of its own, e.g. `cfm/move/`, and try
it with other roles: `$cfmPlan host=sw1 from=move role=switch,router`. The working state and the inventory stay
untouched.

### 8.4 Recipes

| Task | How to do it |
|---|---|
| Add a VLAN | line in `vlans.rsc`, `policy` if needed → release. Trunks carry it automatically |
| Remove a VLAN | delete the line → release. It disappears everywhere |
| Change a port | profile in the host file → release |
| Fixed address with a name | entry in `leases.rsc` → release |
| New SSID | `wifi.rsc`, `$cfmSecret key=psk.<ssid> value=…` → release, then `$cfmSecretPush` and `cfm-reprov` on the CAPsMAN (9.8) |
| Change a passphrase | `$cfmSecret key=psk.<ssid> value=…`, no release needed |
| Put a device into another VLAN by Wi-Fi | lease in the target VLAN with `"wifi"="yes"` → release |
| Guest Wi-Fi only when needed | `"switch"="off"` on the SSID → release (9.8) |
| Limit the guest Wi-Fi | `"limit"` and `"limitClient"` on the VLAN → release |
| Separate the devices of a VLAN | `"isolate"="yes"` on the VLAN → release (4.2) |
| Let a zone reach the internet | `policy` in `global.rsc`: `*wan` with NAT, `wan` without → release |
| Allow only certain targets | list in `allow`, in the policy `*allow:<list>` → release. Finding the targets: 10.2 |
| A service in the LAN for an IoT device | `"broker"={"192.168.20.30:tcp/1883"}` in `allow`, policy `"iot"="allow:broker"` → release |
| A firewall rule of your own | chain `local-input` or `local-forward` in `hosts/<router>.post.rsc` |
| Block ads, add an exception | `dns.rsc`: `adlists`, `allow` → release (10.1) |
| Bundle cables (LACP) | `bonds` in the host file of both devices, the profile under `ports` → release for both at once |
| New admin | `users` in `global.rsc` → release, then `$cfmSecret key=user.<name> value=…` |
| Add or revoke an SSH key | line in `authorized_keys.<user>` → release (4.9) |
| Trigger a device now | `$cfmPush host=<device>`, with `force=yes` also without a new version |
| Change a device's ring | edit the inventory, takes effect immediately |
| Back to an old state | `$cfmRollback ver=<N>`. Caution: overwrites the working state |
| Find what was made by hand | `$cfmAudit host=<device>` (2.3) |
| Plan channels anew | 9.2 |
| Renew keys | `$cfmRekey host=<device>` or `all=yes`, those for SSH too with `sftp=yes` (chapter 13) |

### 8.5 State of the devices

`$cfmStatus` is the overall view. At the top it shows the version of cfm, the releases per ring and the state of the
vault, below one line per device: ring, target and actual version, result, secrets state, RouterOS version and the age
of the last report.

| Result | Meaning |
|---|---|
| `ok` | everything applied |
| `failed …` | error while applying, the device has rolled back |
| `bad vN` | version N failed on this device and will not be tried again. Release a new version or `$cfmPush host=<device> force=yes` |
| `pend vN` | version N is running or waiting for confirmation |
| `Wi-Fi local` | the AP cannot reach the CAPsMAN and only transmits what is set up locally (9.1) |
| `BPDU!` | a port is blocked because a switch is connected there (chapter 18) |
| `fw X!` | the RouterBOARD firmware could not be updated (chapter 18) |
| `not adopted` | only in the inventory, not adopted yet |

If a device differs from its target, `$cfmStatus` first fetches its fresh state. All other lines come from the last
tick. `$cfmCollect` fetches everything right away.

The current configuration of every device is stored as an export under `cfm/state/<device>/export.rsc`, the last audit
next to it. `$cfmPerf` shows how long an apply takes per device and how much storage is free. You filter the log of a
device with `/log print where message~"cfm"`.

### 8.6 RouterOS updates

cfm updates RouterOS only on command:

```
$cfmUpgrade ver=7.25.3 all=yes check=yes                # only check: packages, space
$cfmUpgrade ver=7.25.3 ring=0                           # ring 0 now
$cfmUpgrade ver=7.25.3 ring=1 at="2027-01-10 02:00"     # ring 1 in the maintenance window
$cfmUpgrade                                             # state of the jobs
$cfmUpgrade cancel=yes ring=1                           # withdraw a job
```

The manager downloads all packages needed from MikroTik, checks the free space on every device and distributes them. The
devices reboot and then report the result. Only the manager needs internet access. If the packages do not fit on a
device, it gets no job, the others do. Go ring by ring, and watch the network for a day or two after ring 0.
Before updating a central switch: create the emergency kit again (chapter 12), have a laptop and a console cable ready.

* **Older version = downgrade.** The configuration is kept. From RouterOS 7.25.3 on, however, a device only accepts
  versions from 7.24.4 on, plus the last ones of 7.23 and 6.49. cfm knows these limits and issues no job otherwise.
* **Pre-releases** (`7.26beta3`, `7.26rc1`) work the same way.
* **Window missed** or **failed:** the device does not try again by itself. Read the log on the device, issue a new job.
* **The backup manager** mirrors open jobs including the packages. After a promotion the devices continue there.
* **The manager last.** If less than 20 MB would stay free during its own update, it first deletes the packages of its
  current version, unless another device still has it. If the new packages are already there, `check=yes` announces this.

**Devices with 16 MB of storage** (hEX, CRS328 …) usually have too little space for the packages. They use the built-in
RouterOS update, which loads straight into memory:

* `$cfmUpgrade ver=7.25.3 host=sw1 via=internet` if the device itself has internet access. It only installs if MikroTik
  currently offers exactly this version.
* `$cfmUpgrade ver=7.25.3 host=sw1 via=mirror mirror=192.168.10.50` for devices without internet access. Meanwhile `sudo
  tools/upgrade-mirror.py 7.25.3` runs on the computer `192.168.10.50`. It fetches the files from MikroTik, checks them
  and passes them on to the device. If a web server already uses port 80 there, `--export <directory>` puts the files
  there instead.

**Manager without internet access:** `check=yes` lists all missing files. Put them into `<pkgPath>/<version>/` and check
them against MikroTik's checksums first with `tools/npk-verify.py`.

### 8.7 Cabling and network map

All devices discover their neighbors by LLDP, MNDP and CDP and report them to the manager.

```
$cfmLinks                  # links and deviations
$cfmLinks accept=yes       # record the current state as correct
$cfmLinks export=yes       # additionally as Graphviz and CSV
```

* Run `accept=yes` once after the first setup. From then on the manager reports in the log when a cable is missing or
  added (`cfm-NET014`). It compares whenever something about the cabling has changed.
* Fixed expectations go into the host file under `links` (4.11).
* The command writes the network map to `cfm/state/topology.md`, with a Mermaid diagram that GitHub, Gitea and many
  editors display.
* State of a link: `ok`, `one-way` (only one side reports), `external` (device outside cfm), `new`, `missing`.

### 8.8 Finding devices

"Which port is the printer on?" `$cfmFind` asks all devices live, this takes about a second per device:

```
$cfmFind printer                # name from lease or DHCP
$cfmFind 3a:f0                  # part of a MAC, any spelling
$cfmFind 192.168.30.5           # part of an IP
$cfmFind host=sw1 port=ether7   # what is connected to this port?
$cfmFind ap=ap2 ssid=guest      # clients of an AP
$cfmFind signal=-75             # Wi-Fi clients with a weak signal
$cfmFind vlan=40                # everything in one VLAN
```

```text
MAC               IP              Name           Location     VLAN Info
3A:00:00:00:0A:01 192.168.30.120  phone-guest    ap2 2g       30   guest -60 dBm 154 Mbit/s since 02:27:52
02:00:00:00:0C:01 192.168.30.50   printer        sw1 ether7   30
```

**Location** is the port the device is really connected to, not every trunk on the way. "N MACs on the port" means there
is another switch or hypervisor. "only ARP/lease" means the device is known but has been silent recently.

In the browser the same works with the **Search** tab in the cfm-Monitor: open the manager's WebFig, bookmark "cfm" →
"cfm-Monitor" (user of the group `full`). There, a click on a port, AP or VLAN leads straight to the next search.

### 8.9 Notifications

If you enter an address in `global.rsc` under `notify` (`url`), the manager reports problems by HTTP POST. It reports
every problem once when it starts and once when it is over. If a message does not arrive, it tries again with the next
tick. Test: `$cfmNotify test=yes`.

| `ev` | When |
|---|---|
| `apply` | a device could not apply a version or has rolled back |
| `silent` | a device has not reported since `notify.stale` |
| `wlan` | an AP cannot reach the CAPsMAN |
| `bpdu` | a port is blocked because a switch is connected there |
| `update` | a RouterOS update failed or missed its window |
| `ros` | there is a newer RouterOS version, and at least one device does not have it yet |
| `tls` | a certificate expires soon or could not be renewed |
| `license` | the manager's license (CHR) expires |
| `onboard` | an adoption failed or is waiting for you |
| `primary`, `primary-tick` | only from the backup manager: the primary is unreachable or no longer working |
| `dnsreq` | a client has unblocked a domain for itself (10.1), directly from the router |

The content is JSON:

```json
{"site":"Home","host":"ap1","device":"ap1","ev":"apply","state":"on","level":"error","key":"apply:ap1",
 "text":"Home: ap1 - cfm-NTF092 Apply error: failed …","time":"2027-01-10 12:00:00"}
```

`text` (also as `message`) is ready for display, `state` is `on`, `off` or `once`. `level` is `error`, `warning`,
`action` (you have to do something) or `info`. With `key` you match the `off` to the `on`, for example to close a task.

* `stale` must be longer than `interval`, otherwise devices count as silent between two runs.
* The values in `ev` never change. `dnsreq` additionally carries `domain`, `client`, `result` (`allowed`, `extended`,
  `denied`) and `until` (end as Unix time), `ros` the version in `ver`.
* The manager has to reach the address. For `ros` it also needs access to `upgrade.mikrotik.com`.
* Setup in Home Assistant: [home-assistant.md](home-assistant.md#7-notifications-from-cfm). To try it out,
  `tools/chr-lab/notify-sink.py <port> <file> --bind 0.0.0.0` records everything.

---
## 9. Planning and running Wi-Fi

This chapter leads from the structure through channel planning to daily use. All keys in `wifi.rsc` are listed in 4.4.
Terms such as band, channel width, DFS or roaming are explained in [19.6](#196-wi-fi-bands-channels-roaming) for
everyone who is new to them.

### 9.1 How the Wi-Fi is built

**One device controls all APs.** It has the role `capsman`. The APs get SSIDs, passphrases, channels and transmit power
from there. Clients enter the right VLAN directly at the AP, their traffic does not pass through the controlling device.
If that device has radios of its own, they join in with `capsmanRadios="yes"` in the host file.

**Every SSID leads into its VLAN.** The `master` SSID is on the air on all bands, other SSIDs only on those you list
under `bands`. With PPSK, several passphrases on one SSID lead into different VLANs (4.4).

**If the CAPsMAN fails, the most important SSID keeps running.** Every AP has a local copy of the `master` SSID and puts
it into operation by itself after about 10 seconds. Further SSIDs with `fallback="yes"` follow after about 30 seconds,
e.g. the Wi-Fi for IoT devices. When the CAPsMAN is back, it takes over by itself. During that time there is no fast
roaming between the APs, and on a DFS channel 5 GHz stays silent for at least a minute. `$cfmStatus` shows `Wi-Fi
local`.

**The CAPsMAN picks channels** from the pool under `channels` as soon as an AP connects, and again at the time in
`reselect`. For a calm network it is better to fix them per AP (`radios`), as described in the next section.

**After changes on the CAPsMAN:** if an SSID is added or a fixed channel changes, the APs keep the old state until the
CAPsMAN sets up their radios again. It then reports them as outdated (`CAP radio … outdated`). Run the script
`cfm-reprov` there at a quiet time. It goes through the affected APs one after the other, each is gone for about 3
seconds:

```
/system/script/run cfm-reprov         # only outdated APs
/system/script/run cfm-reprov-all     # all, e.g. after switching MLO
```

### 9.2 Planning channels

A good channel plan balances four things:

* **Range:** on some channels an AP may transmit much louder than on others.
* **Speed:** a wide channel carries more, but also takes up more of the band.
* **Interference** from other networks and from your own APs if they hear each other.
* **DFS:** on many 5 GHz channels an AP has to listen for radar before transmitting and leave the channel if it finds
  any.

**The 5 GHz ranges in the EU** (`country=Germany`)

| Channels | Frequency (MHz) | at most (EIRP) | DFS | Suitable for |
|---|---|---|---|---|
| 36–48 | 5180–5240 | 23 dBm | no | the simple normal case, one channel with 80 MHz |
| 52–64 | 5260–5320 | 23 dBm | yes, 1 min | another channel with 80 MHz indoors |
| 100–112 | 5500–5560 | 30 dBm | yes, 1 min | long range, e.g. at the edge or outdoors |
| 116–128 | 5580–5640 | 30 dBm | yes, 10 min (weather radar) | better avoided |
| 132–140 | 5660–5700 | 30 dBm | yes, 1 min | narrow channels (up to 40 MHz) |
| 149–165 | 5745–5825 | 14 dBm | no | only where an AP should deliberately be quiet |

6 GHz allows 23 dBm without DFS, requires WPA3 and hardly passes through walls. On 2.4 GHz, channels 1, 6 and 11 with 20
MHz are the safe choice.

**How to proceed:**

1. **Look at the starting point.** `$cfmChannels` shows channel and power per AP, live from the CAPsMAN (`*`). The
   column `dBm` does the math for you: `24+6=30` means 24 dBm at the connector, 6 dB antenna gain, 30 dBm radiated.
   Switch off old networks that are to go anyway, and wait about 5 minutes after the last Wi-Fi release.
2. **Measure.** `$cfmWifiScan band=5` lets every AP listen in turn. It leaves its channel for that, the clients briefly
   switch to a neighbor, so not at peak time. With DFS channels it takes a few minutes longer, because the scan waits
   until every AP transmits again.
3. **Decide.** The proposal comes in two versions, "wide" and "robust" (9.4).
4. **Take it over.** In the cfm-Editor with a button: it only changes the measured band and keeps the old entry as a
   comment. Otherwise copy the line `"radios"=…` into `wifi.rsc` by hand. Then release, let the rings run through,
   `cfm-reprov` on the CAPsMAN.
   If the proposal names a channel that is not in `channels` (with `all=yes`), add it there under `freq`.
5. **Check.** `$cfmChannels` should show all APs on the new plan and not warn about identical channels. DFS channels
   only transmit after the waiting time. Then walk through the edges once with your phone.
6. **Watch.** If an AP leaves its channel in the following days, it has detected radar. If that happens often, give it
   channels 36–48.

**Rules of thumb**

* An AP at the edge (garden, driveway, garage) belongs on 100–112 or 36–48, never on 149–165.
* At most one AP per area on DFS, then its neighbors take over its clients while it listens.
* Three APs that hear each other do not get three separate channels at 80 MHz without weather radar. One gets 40 MHz.
  Different widths do not disturb roaming.
* More power at the AP improves reception at the phone, not the other way round: the phone still transmits quietly. You
  see the success in the rate from the AP to the client (`tx-rate`), hardly in the signal the AP reports.
* If a radio can do less than allowed (e.g. hAP ax²: 18 dBm), enter that as `txPower`. Otherwise the proposal counts on
  reserves that do not exist.

### 9.3 Reading scan and proposal

```
$cfmWifiScan band=5                # measure and propose for 5 GHz, without band= 2.4 GHz
$cfmWifiScan band=5 host=ap2       # measure only one AP again
$cfmWifiScan data=yes              # evaluate the last measurement again, without scanning
$cfmWifiScan band=5 all=yes        # allow all channels permitted in the EU, not only those in channels
```

Per AP the output names the other networks with the strongest signal, which of your own APs hear each other, and the
power before the scan. Below are the current plan and the proposals with their **cost**. This is a score for
interference and drawbacks, the lower the better. The unit does not matter, you can only compare plans from the same
measurement.

```text
Current:          cost 200 ap1=5180/80 ap2=5200/80 cm1=5500/80
Proposal wide     cost 40  ap1=5220/40 ap2=5180/40 cm1=5500/80
  Shares: foreign networks 0, own APs 0, DFS 0, power 0, width 40
  wifi.rsc: "radios"={"ap1"={"2"="2462";"5"="5220/40"};"ap2"={…};"cm1"={…}}
Proposal robust   cost 0   …
```

Here ap1 and ap2 use the same range today. The proposal separates them, but at half the width.

* For 2.4 GHz there are three proposals for the channel sets 1/6/11, 1/5/9/13 and 1/5/9.
* If an AP hears nothing at all but its neighbors do, cfm uses their measurement and points it out. Measure that AP once
  more on its own then.
* It is measured at the AP, not at the client, and how busy other networks are is not known. Take the proposal as a good
  starting point and compare after a few days.
* How the cost comes about: 9.10.

### 9.4 Wide or robust?

Both proposals calculate the same way, they only value the channel width differently:

| | "wide" | "robust" |
|---|---|---|
| Goal | high speed per AP | your own APs do not disturb each other |
| Width | as wide as possible | only if it costs nothing otherwise |
| Your own APs that hear each other | may overlap if the width is worth it | never overlap, if possible |
| Typical result | 80 MHz where there is room | narrower channels, DFS more often |

* **If "wide" shows more than 0 under "own APs",** your APs share airtime. If they hear each other louder than about −70
  dBm, choose "robust". At −85 dBm it hardly matters.
* **Many clients, calls, video conferences:** "robust". **Few clients with large amounts of data:** "wide".
* **If "robust" shows clearly more under "DFS",** that is the price for separate channels.
* **If both are the same,** there is enough room for full width without overlap.

Compare the shares without "width", not the totals: only "wide" counts the width. If in doubt, take "robust", switching
costs just one release.

### 9.5 Other radio networks on 2.4 GHz

Zigbee, Thread, Bluetooth and some lamps use the same band, but the scan does not see them. Enter them in `wifi.rsc`,
then the proposal takes them into account. You do not need a release for that:

```
"others"={
  "zha"={"type"="zigbee";"ch"=25;"near"="ap1"};
  "thread"={"type"="thread";"ch"="auto";"near"="ap2,ap3"};
  "lamps"={"type"="milight-rgbw"}
}
```

* **`type`:** `zigbee`, `thread`, `milight-rgbw`, `milight-cct`, `milight-rgbcct`, `ble` (Bluetooth Low Energy) or `bt`
  (classic Bluetooth).
* **`ch`:** channel 11 to 26 or `"auto"`, then cfm suggests the matching Zigbee or Thread channel for every Wi-Fi plan.
* **`near`:** the APs close to the transmitter, up to about 5 m or in the same room. This means the coordinator, not the
  individual lamps and sensors.
* **`energy`** (optional): how busy each channel is, measured by the coordinator, `"energy"={"11"=-82;"12"=-75}` in dBm
  or percent.
* **`w`** (optional): a weight of your own from 1 to 200 instead of the default from 9.10, if a network disturbs more or
  less.

`$cfmCheck` warns if a fixed Wi-Fi channel covers a fixed Zigbee channel.

**Where to find the values.** `tools/rf-others.py` and the wizard ("All options") read them and build the ready-made
line:

| System | Channel | Busyness per channel | `rf-others.py` |
|---|---|---|---|
| Zigbee2MQTT | Settings → Advanced, or `configuration.yaml` | – | `--z2m configuration.yaml` |
| ZHA (Home Assistant) | Zigbee → Configure | in the downloaded diagnostics | `--zha <diagnostics>.json` |
| OpenThread Border Router | `ot-ctl channel` | `ot-ctl scan energy 300` | `--ot <output>.txt` |
| Hue, IKEA, deCONZ … | in their app | – | by hand |

* **Changing a Zigbee channel is tedious,** many devices have to be paired again afterwards. Rather adapt the Wi-Fi to
  it. For Zigbee on 24 to 26 the Wi-Fi channels 1, 5 and 9 fit, for 25 and 26 also 1, 6 and 11.
* **Keep 1 to 2 m distance** between coordinator and AP. Otherwise the AP drowns it out even on a free channel.

### 9.6 Getting clients to the right AP

The phone decides when it changes the AP. Many stick to a distant AP for too long, and then the Wi-Fi is slow there
although a good AP is right next to it. cfm has three means, adjustable per band:

| Means | What happens | Keys |
|---|---|---|
| **Suggest** | if a client stays below the threshold for a while, the AP sends it a list of better APs. Many clients follow, some ignore it | `threshold`, `after`, `count`, `period` |
| **Reject** | a client that is too weak may not join in the first place | `join`, on bands without `join`/`drop` `minSignal` |
| **Disconnect** | if it stays too weak for too long, the AP disconnects it | `drop`, `hold` |

```
"steer"={
  "2"={"threshold"=-78;"after"="10s";"join"=-86;"drop"=-90;"hold"="2m"};
  "5"={"threshold"=-74;"after"="10s"};
  "6"={"threshold"=-72;"after"="10s";"join"=-65;"drop"=-74;"hold"="60s"}
};
"minSignal"=-80
```

This works well in a house with five APs and is a usable start for your own attempts.

* **Start carefully:** first only suggestions, then rejecting at the edge, disconnecting last.
* **`join` a few dB above `drop`,** otherwise a client at the edge keeps joining and leaving.
* **2.4 GHz is the edge:** be generous here, otherwise devices drop out that have no better AP. Below about −90 dBm
  hardly any data gets through anyway.
* **Bundle changes.** Every new threshold checks all connections of the band again, all clients are briefly gone.
* `kick` disconnects after suggestions in vain, but does not work with clients using fast roaming. Use `drop` for that.
* SSIDs in a VLAN with `isolate` are exempt from `join` and `drop`, `minSignal` applies there.

**Checking what happens.** Switch on the detailed Wi-Fi log on the CAPsMAN (`global.rsc`
`"wifiDebug"={"<capsman>"=50000}`, release) and filter it:

```
/log/print where buffer=cfmwdebug and message~"transition"
```

`all 3 transition requests sent` means: three suggestions sent, the client stayed. Set `count` to a number for tests.
Switch the log off again afterwards.

**Known cases**

* **Samsung phones ignore suggestions:** after many suggestions in vain, One UI switches them off for this SSID. You
  find it under Wi-Fi → Intelligent Wi-Fi → Connectivity Labs → "Enhanced Wi-Fi compatibility". Switch it off there and
  reconnect. So keep `count` limited.
* **Switching to pure WPA3** (`"sec"="wpa3-psk";"pmf"="required"`): first check on the CAPsMAN under
  `/interface/wifi/registration-table print detail` who already uses WPA3 (`auth-type`). Devices that only know WPA2
  disappear afterwards without a log entry. Linux asks for the password once.
* **Very old devices at the edge:** current MikroTik APs no longer support the old 802.11b. An old router with it seemed
  to reach a few dB further at the edge.

**Measuring at the edge:** measure both directions. The AP shows in its table how well it hears the client, an app on
the phone how well it hears the AP. Only together do they show where the connection breaks. Measure on several days
before you loosen thresholds: wet leaves or people in the way change a lot.

### 9.7 Watching clients and roaming

The **cfm-Monitor** shows in the browser who is connected to which AP and how someone moves between the APs:

1. Set up the bookmark "cfm" as for the editor (8.1).
2. Open the CAPsMAN's WebFig, click the bookmark, log in (read permission is enough), choose "cfm-Monitor".

At the top there is one tile per AP with its clients, below a timeline with one row per client: the color is the AP, the
line the signal, ▼ a change. It records while the page is open and keeps up to 24 hours in the browser. For a roaming
test, leave it open while you walk through the house, querying every 5 seconds. A click on a name lets you assign your
own.

### 9.8 Switching SSIDs on and off

An SSID that is rarely needed costs airtime on every channel, even if nobody uses it. With `switch` it can be switched:

```
"guest"={"ssid"="Guest";"vlan"=40;"bands"="2,5";"switch"="off";"autoOff"="50h"}
```

`"off"` is the basic state. The CAPsMAN then has two scripts per SSID, other SSIDs do not notice the switching:

```
/system/script/run cfm-ssid-guest-on
/system/script/run cfm-ssid-guest-off
```

* `autoOff` switches it off again by itself after this time, at most 10 minutes later.
* The state survives releases and reboots. New APs transmit the SSID for up to 10 minutes at first, even if it is off.
* In local operation without the CAPsMAN an SSID with `fallback="yes"` is on the air regardless of the switch.
* From Home Assistant: 11.2.

### 9.9 Moving the CAPsMAN

Control of the Wi-Fi can move to any device the managers can reach. The APs learn the new place from their manifest and
bridge the change with their local `master` SSID:

1. Move the role: `/file/edit cfm/meta/inventory.rsc contents`. Give the role `capsman` to the new device and take it from
   the old one, both in one step, then run `$cfmManifests`. Exactly one device may have it, otherwise `$cfmCheck` refuses.
   If none has it, all devices keep their current manifest (`cfm-MGR073`).
2. Let the new CAPsMAN apply and give it the passphrases: `$cfmPush host=<device>`, `$cfmSecretPush host=<device>`.
3. Trigger the APs and the old device: `$cfmPush ring=<n>`.
4. Check: `$cfmChannels`, and on the AP `/interface/wifi/cap/print` shows the new name under
   `current-caps-man-identity`.

`capsmanRadios` does not move along: remove the setting on the old device and set it on the new one.

### 9.10 How the proposal calculates

For everyone who wants to follow a proposal in detail.

**Weight of a signal:** dBm + 95, at least 0. A network at −60 dBm counts 35, one at −95 dBm nothing.

**2.4 GHz.** For every AP and every channel cfm adds up the networks it hears: weight times overlap. On the same channel
the overlap counts 4, one less per channel of distance, 0 from four channels on. Your own APs that hear each other count
double. The networks from `others` are added, in full at the APs in `near`, otherwise a third (Zigbee and Thread 60,
Milight 30 per frequency, BLE 20). Up to 6 APs cfm checks all combinations, above that it searches step by step.

*Example:* ap1 hears another network on channel 6 at −60 dBm, that is weight 35. On channel 5 it disturbs with 35 × 3 =
105, on channel 1 not at all.

**5 and 6 GHz.** Here channel and width count together as a block:

| Share | Cost |
|---|---|
| Other networks | their weight if they cover our primary channel, otherwise half and only for the overlapping part |
| Your own APs | like others, but double |
| DFS | 20 per block, 60 with weather radar. Only at APs that transmit on their own when the CAPsMAN fails, because the waiting time matters there |
| Power | 3 per dB an AP stays below its best option. If it is unclear whether it can do more, only 1 per dB |
| Width | only with "wide": 20 per halving compared to the largest width |

The search starts with today's plan. So a proposal is never worse than that. The measurements are stored in
`cfm/state/wifiscan.json`.

---
## 10. Network services and remote access

### 10.1 DNS: viewing and unblocking

With `adlists` in `dns.rsc` (4.8) the routers block ads and trackers for the whole network. If a page does not work
because of that, there are three ways:

* **Permanently for everyone:** add the domain in `dns.rsc` under `allow` and release.
* **See what is blocked:** in the bookmark cfm-DNS with your admin user. Or in the router's terminal with `/log/print
  where buffer=cfmdns`: if only the name follows `done query`, without an answer, the query was blocked.
* **The user themselves, for a few hours,** with the self-service.

**Setting up the self-service**

1. In `dns.rsc`: `"self"={"zones"={"lan"};"hours"=2;"deny"={"tracker.example"}}`. `zones` are the zones whose users may
   unblock, `deny` the domains nobody may ever unblock.
2. `$cfmRelease`.
3. `$cfmSecret key=user.dns value="…"`, one shared password for all users. With `$cfmSecretPush` it applies right away.

**Better with https.** Without further steps the password crosses the network unencrypted. If you have set up
certificates (11.9), add `"name"="dns";"addr"="192.168.20.1"` to `self`. `addr` is the router's address in the users'
network, with VRRP the gateway. Add the name `dns.<domain>` with your routers to `extra_names` at the signer and create
its CNAME at your DNS provider. As soon as the new certificate is there, the routers switch to https.

**What you give your users:**

1. Open the file `tools/editor/install.html` once and drag the button "cfm" into the bookmarks bar.
2. Open `https://dns.<domain>/` (without https the address of the gateway), click the bookmark, choose "cfm-DNS", log in
   as `dns`.
3. **Blocked** shows what was blocked for your own device recently. "Request unblock" works immediately, for two hours.
   Shorten the name to the main domain (`ads.example.com` → `example.com`) if everything below it should be free. Then
   reload the page.

**Good to know**

* Unblocking applies to everyone in the network, with VRRP on the other routers too.
* You get every one as a notification (`dnsreq`, 8.9). As an admin you can make it permanent in the bookmark or delete
  it. Permanent ones only apply on this router, move them to `allow`. Every apply reminds you.
* Browsers with "DNS over HTTPS" bypass the router. Neither the block nor the unblocking works there.
* The shared user can read more than the bookmark shows. Only give the password to people you trust with that, and do
  not include a guest zone (chapter 13).

### 10.2 Finding out what a cloud device needs

An IoT device is to go into the separated VLAN, but it needs its cloud. Instead of opening the internet for the whole
zone, you find out where it wants to go and allow exactly that:

1. **Capture.** Reboot the device once while doing so and use it, including the login in the app:
   ```
   $cfmSniff host=<router> lease=<name> duration=2h
   ```
   Afterwards the file is in `cfm/sniff/` on the manager.
2. **Evaluate** on your computer. The tool shows names and connections and suggests a list:
   ```bash
   tools/pcap-targets.py <file> --mac <MAC> --leases site/leases.rsc --list pv-cloud
   ```
   Combine many names of one domain: `"*.example.com:tcp/443,8883"`.
3. **Enter it:** the list in `global.rsc` under `allow`, then `"allow"={"*pv-cloud"}` at the device's lease. Release.
4. **Check:** the list under `/ip/firewall/address-list/print where list~"cfm-allow-pv-cloud"` fills as soon as the
   device asks for names. If it stays empty, the device asks another DNS server. Then only fixed addresses help.

`$cfmSniff` only sees traffic passing through the router. Traffic within a VLAN that the switch chip forwards directly
is added with `mirror=<port>`.

### 10.3 The internet router is in the LAN

In many homes the internet router (e.g. a Fritz!Box) is in the same network as the clients. This works with cfm, but has
a peculiarity.

**Normal case:** the clients keep it as their gateway. Set `"dhcpGw"=1` on the VLAN (host part of the internet router).
It needs static routes to your other VLANs with the cfm router as the next hop, with VRRP its shared address. If it
fails, however, the ways to the internal networks are gone as well.

**Alternative:** the clients use the cfm router as their gateway. This does not work without further ado:

```text
there: client → cfm router → internet router → internet
back:  internet → internet router → client            (directly, past the cfm router)
```

The cfm router only sees one direction, considers the connection broken and drops it. So set on the VLAN:

```
"20"={"name"="LAN";"zone"="lan";"gw"=2;"dhcpGw"=1;"asymRouting"="internet"}
```

Then the router no longer checks traffic to the internet for consistency, but still checks everything else. Without the
internet router these clients still reach the internal networks.

* **Networks behind the internet router,** e.g. its VPN to another site, are added to the list:
  `"asymRouting"={"internet";"192.168.99.0/24"}`.
* **No NAT** to the internet for this zone, the two do not work together here. `$cfmCheck` warns.
* **Which clients use it** is decided by their gateway. Leave out `dhcpGw`, then all DHCP clients get the cfm router. Or
  keep it and switch individual devices by hand.
* **The router does not inspect this traffic:** redirecting time queries (`ntp`) has no effect towards the internet, and
  `limit` only slows down the upload.
* Port forwarding and parental controls on the internet router keep working, it sees the real addresses.
* In the long run, a small VLAN of its own just for the internet router is **cleaner**. Then the cfm router is the
  gateway for everyone, and this setting goes away.

### 10.4 Remote access for admins with WireGuard

A tunnel from your laptop to the cfm router. You get the same rights as a device in the management VLAN.

1. **Laptop** (Linux with NetworkManager): `tools/wg-client-setup.sh genkey` prints your public key.
2. **`wireguard.rsc`:** a subnet of its own that does not appear in any VLAN, and you as a peer:
   `"net"="192.168.250.0/24";"peers"={"laptop"={"pubkey"="…";"addr"=10}}`. Release until the router has it.
3. **Port forwarding:** if there is an internet router in front, forward the UDP port `listenPort` to the cfm router
   there, with VRRP to its shared address.
4. **Connect:**
   ```bash
   tools/wg-client-setup.sh connect --name cfm-mgmt --endpoint <public-address>:<listenPort> \
     --server-pubkey <key-of-the-router> --address 192.168.250.10/32 \
     --allowed-ips 192.168.250.0/24,192.168.10.0/24
   nmcli connection up cfm-mgmt
   ```
   `/interface/wireguard/print` on the router shows its public key.

* `--allowed-ips` are the tunnel network and the networks you want to reach. Keep them narrow, otherwise the laptop also
  sends your local network into the tunnel.
* All routers of a site have the same key. If the active router changes with VRRP, the tunnel is back after about 15
  seconds.
* Set your own key instead of the generated one with `$cfmSecret key=wg.admin value=…`.

### 10.5 Linking two sites

Two networks, each with its own manager, connect through a WireGuard tunnel between their routers. The VLANs of the two
sites must not overlap, and each needs a public name.

At site A, `wireguard.rsc` contains this, at B it is mirrored:

```
"self"={"name"="a";"ddns"={"type"="dyndns2";"url"="https://update.dedyn.io/nic/update";"name"="a-wan.example.net"}};
"sites"={"b"={"pubkey"="<public key of B>";"endpoint"="b-wan.example.net:13232";
              "nets"={"192.168.99.0/24"};"domain"="b.example.net";"dns"="192.168.99.2"}}
```

The other site is thus a zone like any other. In the policy you decide what it may do here (`"b"="lan"`) and where your
networks may go (`"lan"="*wan,b"`).

**Step by step, at both sites:**

1. Enter **dynamic DNS** under `self.ddns`. `type="cloud"` uses MikroTik's free service without a login, `dyndns2` a
   provider of your own with `$cfmSecret key=ddns.auth value="user:password"`. On the internet router forward UDP port
   13232 to the cfm router.
2. **Enter the other site without `pubkey`,** extend the policy, release. cfm creates everything but does not redirect
   anything yet. `$cfmShow host=<router>` now shows your own public key (`wgsitepub`).
3. **Exchange keys:** enter that of the other side as `pubkey`, release. The tunnel is up as soon as both sides are
   ready, after two minutes at the latest.
4. **Clients whose gateway is the internet router** need a route to the networks of the other site there. `$cfmShow`
   gives it ready-made.

**If there is already a VPN between the internet routers,** add `"via"="wan"` for the time being. Then the names of the
other site work even before the move. After step 3, switch the old VPN off right away.

**Domains:** the two sites need different domains, one may lie below the other (`b.example.net` below `example.net`).
Whatever a site then does not know in its own domain, it asks its internet DNS.

**Checking:** `/interface/wireguard/peers/print` shows under `last-handshake` whether the tunnel is alive. The routers
resolve names of the other site through the tunnel. Its management (management VLAN) is deliberately not reachable.

### 10.6 Enabling IPv6

cfm gives selected VLANs IPv6 and protects them by the same policy as IPv4.

1. **Prefix.** If you have a fixed one, enter it in `global.rsc`: `"ipv6"={"prefix"="2001:db8:5::/48"}`. The
   internet router then needs a route for this prefix to the cfm router, the cfm router `gw6` in its host file for the
   way back. If you get it from your provider, leave `prefix` empty, and the router's host file gets `"wan"={…;"dhcp6"="yes"}`. The internet
   router then has to pass prefixes on to other routers (Fritz!Box: IPv6 settings in the home network, DHCPv6 server,
   "IA_PD").
2. **Internal addresses** (recommended): a random /48 under `"ula"`:
   ```bash
   printf 'fd%s:%s%s:%s%s::/48\n' $(openssl rand -hex 5 | sed 's/../& /g')
   ```
   This gives the routers fixed internal addresses, and the clients also ask their DNS over IPv6.
3. **Enable VLANs:** `"ipv6"="yes"` in `vlans.rsc`. The network gets the VLAN ID as its number, VLAN 20 becomes
   `…:20::/64`. If the prefix is small (e.g. `/56`), assign numbers of your own: `"ipv6"="3a"`.
4. `$cfmCheck`, `$cfmRelease`.

**Firewall.** The same policy applies. `wan` means only the internet here too, not private networks behind the internet
router. In allow lists names count, IPv4 addresses only apply to IPv4.

**Limits**

* With VRRP only router 1 does IPv6. If it fails, IPv4 remains.
* VLANs with `isolate` cannot do IPv6. Static leases, names and access per device exist only for IPv4.
* **Guests and an internet router in the LAN:** if the prefix comes from the provider, cfm does not know it when setting
  up. Devices in the internet router's network with a public IPv6 address are then reachable from a zone with `wan` if
  someone knows the address. Put the internet router into a VLAN of its own without clients, or do not enable IPv6 for
  guests.

---
## 11. Integrations

### 11.1 Home Assistant: access and clients per AP

For Home Assistant (HA), cfm opens the RouterOS API on the CAPsMAN, read-only and only for HA's address. This lets HA
see all Wi-Fi clients of all APs, and the switches from 11.2 to 11.4 use the same access.

1. `global.rsc`: `"capsmanApi"={"from"={"<ip-of-HA>/32"};"user"="homeassistant";"ssl"="yes"}`
2. `$cfmSecret key=user.homeassistant value="…"`, then `$cfmRelease`.
3. In HA set up the integration "Mikrotik Router": host = management address of the CAPsMAN, port 8729 with SSL, plus
   user and password.

**Certificate:** if you have certificates as in 11.9 and use the name `<device>.<domain>` as the host, enable
verification in HA. Otherwise every device creates a certificate of its own, then verification has to stay off.

* Without `"ssl"="yes"` the password would cross the network in plain text. For the transition, `"plain"="yes"` keeps
  both ways open.
* If HA is not in the management VLAN, cfm routers allow the way there by themselves. If a device
  outside cfm still does the routing, allow TCP 8729 from HA to the management VLAN there.
* If the CAPsMAN moves, change the address in HA.

The detailed instructions for all four: [home-assistant.md](home-assistant.md).

### 11.2 Home Assistant: switching Wi-Fi

Switchable SSIDs (9.8) get a switch with feedback in HA and, if you like, the list of connected guests. The helper
script `tools/home-assistant/cfm_ssid.py` goes into HA's configuration. Every query is a login on the CAPsMAN with a log
entry, so do not query more often than every 5 minutes.

### 11.3 Home Assistant: switching a port

A port with `portSwitch` (4.11) can be switched the same way, with `cfm_port.py`. The host here is the device with the
port. Every change also arrives as a `port` notification, even if someone presses the button on the device.

### 11.4 Home Assistant: state of all devices

`cfm_fleet.py` gives HA the overview from `$cfmStatus`: per device reachable or silent, version, last result, available
RouterOS updates and open notifications. HA asks both managers and takes the more recent state. If the primary fails,
the sensor becomes unavailable, and the backup manager reports the failure (8.9).

### 11.5 LibreNMS

LibreNMS records measurements and history and knows the cabling. cfm sets up SNMPv3 on all devices, read-only and only
for the server. Give the server a second interface in the management VLAN with a fixed address and without a gateway.

```
"syslog"="192.168.10.31";
"snmp"={"from"={"192.168.10.31"};"user"="librenms";"auth"="SHA256";"contact"="admin@example.org";"location"="Home"};
```
```
$cfmSecret key=snmp.auth value="…"      # at least 8 characters each
$cfmSecret key=snmp.priv value="…"
```

Release, then add every device in LibreNMS with its management address: SNMP v3, `authPriv`, SHA256, AES (128 bit), user
`librenms`. You add many devices on the command line once the credentials are stored centrally: `lnms device:add --v3 -d
'{{ $sysName_fallback }}' <address>`.

SHA256 only works from RouterOS 7.25 on. Older devices get no SNMP until you update them (`cfm-XSN002` in the log).

### 11.6 Graylog

Graylog collects the logs of all devices, searches them and keeps them for different lengths of time. LibreNMS then
shows them at the respective device. This server also gets an interface in the management VLAN.

```
"syslog"="192.168.10.32";                        # global.rsc
"log"={"memory"=20000;"syslog"="yes"};           # dns.rsc, if the DNS log should go along
```

**In Graylog, once:**

1. **Input:** System → Inputs → "Syslog UDP", address in the management VLAN, port 514, "Store full message" on, time
   zone as in `global.rsc`. Then "Setup Input" and "Start Input" until it says "Running".
2. **User for LibreNMS:** `librenms`, as a "Service Account". The normal role `Reader` may not search. The right role
   only exists through the API, on the server:
   ```
   curl -u admin -H 'Content-Type: application/json' -H 'X-Requested-By: cli' \
     -X POST http://127.0.0.1:9000/api/roles \
     -d '{"name":"LibreNMS-Read","description":"Search for LibreNMS","permissions":["searches:relative","searches:absolute","searches:keyword"],"read_only":false}'
   ```
   Give it to the user and share the "Default Stream" with them.
3. **Keeping the DNS log separately (optional):** an index set of its own with 7 days and a stream with the rule
   `message` matches `^\S+ (query from |done query: |local query: |\[adlist\])`, "Remove matches from Default Stream"
   on.
   Do not share this stream with `librenms`, otherwise it fills the log pages of the routers there.

**In LibreNMS** (on the server, as user `librenms`), then the password in the web interface under Global Settings →
External → Graylog:

```
lnms config:set graylog.server http://<graylog>
lnms config:set graylog.port 9000
lnms config:set graylog.username librenms
lnms config:set graylog.version 2.1
lnms config:set graylog.timezone Europe/Berlin
lnms config:set graylog.match-any-address true
```

**Test:** `:log warning "Test Graylog"` on a device. After a few seconds the line appears in both interfaces. It is best
to filter by the message IDs (2.8).

### 11.7 NetBox

Do you plan devices, cables, VLANs and addresses in NetBox (3.7 or later, checked up to 4.6)? Then cfm compares this
plan with its data and with the devices. **NetBox never changes anything in cfm.** You take changes over deliberately,
like any other.

| Tool | What it does | Writes |
|---|---|---|
| `netbox-import.py` | transfers the state of cfm to NetBox, once at the start | NetBox, only new objects |
| `netbox-import.py --live` | keeps up to date in NetBox what the devices report | only its own fields `cfm_live_*` |
| `netbox-compare.py` | compares plan, cfm data and devices | nothing |
| `netbox-adopt.py` | suggests changes from NetBox for your cfm data | only with `--write`, into your overlay |
| Script in NetBox | the comparison at the push of a button in NetBox | nothing |

**Setting up**

1. Import **device types** of your MikroTik devices from the Device Type Library into NetBox.
2. **Access tokens:** in NetBox under "API Tokens" one with write permission for the import and one without for
   everything else. From NetBox 4.5 on, `API_TOKEN_PEPPERS` has to be set in `configuration.py` first. Store the tokens
   in files only you can read:
   ```bash
   install -m 600 /dev/null ~/.netbox-token && nano ~/.netbox-token
   ```
3. **Import**, first without `--write` (only shows), then with it:
   ```bash
   tools/netbox-import.py --site <slug> --manager admin@<manager> --netbox https://netbox.example \
     --token-file ~/.netbox-token-rw --write
   ```
   A second run creates nothing more. Delete the token with write permission afterwards unless you use `--live`.
4. **Compare**, at any time:
   ```bash
   tools/netbox-compare.py --site <slug> --manager admin@<manager> --netbox https://netbox.example \
     --token-file ~/.netbox-token
   ```
   `✘` is a deviation, `!` a note, e.g. a ready-made line for `links` in the host file.

**From now on you plan in NetBox.** `tools/netbox-adopt.py --overlay site …` shows what would change in your files,
`--write` enters it. Then as always `git diff`, `upload-seed.sh --site`, `$cfmCheck`, `$cfmRelease`.

**How cfm maps to NetBox**

* Three custom fields: `cfm_role` and `cfm_port_default` on the device, `cfm_port` on the interface, with the same
  values as in the cfm files. The import creates them. Bonds are LAG interfaces, a linked site is a tunnel.
* You create **servers, NAS and internet routers** in NetBox yourself, without `cfm_role`. The import adds cables to
  them if name or MAC address match unambiguously.
* **Networks that several sites use in the same way** (onboarding VLAN 88, WireGuard admin) go into a VRF of their own
  with `--vrf <site> --vrf-net 192.168.88.0/24`.
* **If a value differs,** the one from NetBox stays, because planning belongs to NetBox. Only `--overwrite` replaces it
  with the one from cfm.
* The comparison does not see cables to devices without LLDP and addresses from someone else's DHCP.

**Regularly and at the push of a button:** `--live` runs best as a timer or as a script in NetBox. Both read the manager
through a user of their own that may not change anything: `"netbox"={"from"={"<ip>/32"}}` in `global.rsc` and the SSH
key as `authorized_keys.cfm-netbox`. Instructions: [tools/netbox/README.md](../../tools/netbox/README.md).

### 11.8 Static leases from outside, e.g. from Proxmox

A new VM or container gets its fixed address by itself: the caller names name, VLAN and MAC, the manager enters the
lease, checks it and makes a release.

**Setting up**

1. `global.rsc`: `"lease"={"from"={"<address-of-the-caller>"}}`
2. Create an SSH key, store the public part as `work/authorized_keys.cfm-lease`, release.
3. Call it:
   ```bash
   tools/cfm-lease.sh -k <key> cfm-lease@<manager> add name=web1 vlan=30
   ```

**What happens:** without `ip` the manager takes the first free address outside the DHCP range, without `mac` it creates
one that you set on the guest. Name, MAC or address already taken? Then it stops and changes nothing. If the working
state contains other changes, it enters the lease but leaves the release to you. There are also `del name=web1` and
`list`.

**Proxmox:** the tool in `tools/pve/` runs as a timer on the host and enters every guest with the tag `cfm`. When the
guest is gone, it removes the lease. Instructions: [tools/pve/README.md](../../tools/pve/README.md).

**Certificate for the guest:** with `"acme"="<acme-dns-subdomain>"` under `lease` and `acme=yes` in the call, cfm names
the CNAME you create at the DNS provider for `_acme-challenge.<name>.<domain>`.

**From Home Assistant or other programs** it also works over https: `"rest"="yes"`, password with `$cfmSecret
key=user.cfm-lease`, call with `cfm-lease.sh -r`.

It takes about a minute until the lease is on the routers. If the guest gets an address before that, restart its network
once.

### 11.9 Certificates for WebFig and API

Every device gets a certificate from a public CA (e.g. Let's Encrypt) for `<device>.<domain>`. Browsers and Home
Assistant then trust it without a warning, as long as you use the name and not the address.

**How it works:** the device creates its key itself and never hands it out. It only provides a request. A small Linux
service, the **signer**, picks it up at the manager, has it confirmed by the CA and provides the certificate. The
manager distributes it. 30 days before it expires (`renew` in `tls`), this starts over,
entirely without you.

**Setting up**

1. Set up the signer: [tools/cert-signer/README.md](../../tools/cert-signer/README.md). Create a CNAME for every device
   at your DNS provider. `cfm-cert-signer.py --cnames` lists them.
2. Store its public SSH key as `work/authorized_keys.cfm-cert`.
3. `global.rsc`, including the services in `services`:
   ```
   "services"={…;"www-ssl"=443;"api-ssl"=8729};
   "tls"={"signer"="http://<signer>:8080";"from"={"<signer-ip>"};"services"={"www-ssl";"api-ssl"}}
   ```
4. `$cfmRelease`. After the signer's next run the certificates are there.

`$cfmTlsStatus` shows name, days left and state per device. If one expires soon or renewal fails, the manager notifies
you (`tls`, 8.9).

**What the signer may do:** read what the devices request and trigger the distribution, nothing else. Every device only
gets a certificate for its own name. You can switch off unencrypted `www` when all devices report `ok`.

### 11.10 Backup to a Git repository

With every release, with new devices and with changes, a Linux computer fetches the complete state from the manager and
stores it as a commit: data, versions, the configuration of every device and the encrypted backup of the vault. This
gives you a history and, in an emergency, everything for a new manager.

The instructions are at the top of `tools/git-host/cfm-git-sync`. In short: a user `cfm` on the Linux computer that may
only start this script, a read-only user `cfm-git` on the manager, in `global.rsc` `"hook"={"host"=…;"user"="cfm"}` (with
`sshHostKeys` also `hostKey`) and the computer's address in `mgmtExtra`. This lets it reach the management of all devices, so
do not use a computer that runs a lot of other things.

The computer's answer is in the manager's log: `cfm-MGR007` with the commit or the note that the run goes on in the
background, `cfm-MGR008` as a warning if something failed. A release goes on in any case. If the computer cannot be reached,
it takes up to one minute longer.

---
## 12. Safety nets and emergencies

| What happens | What cfm does | What you do |
|---|---|---|
| **A version has an error** | the device rolls back, reports `failed …` and does not touch this version again (`bad`) | fix the error, release again |
| **A device is unreachable after the apply** | the watchdog restores the backup after about 10 minutes, after about 16 with a long apply (2.2) | check ports and VLANs in the host file |
| **An error is already in ring 0** | rings 1 and 2 do not get it | repair it or `$cfmRollback ver=<N>` |
| **Back to an old state** | – | `$cfmRollback ver=<N>`, with `all=yes` for all rings. This replaces the working state |
| **The CAPsMAN fails** | the APs keep the most important SSIDs on the air by themselves (9.1) | if it takes longer, move the role (9.9) |
| **A switch of an MLAG pair fails** | dual-connected devices continue over the other one | replace the device (7.4) |
| **An adoption hangs** | it ends after 60 minutes, the port goes back | read `$cfmOnboardStatus` and the log, `$cfmOnboardAbort` |
| **A RouterOS update fails** | the device stays on the old version | read the log on the device, issue a new job |
| **A device has lost its configuration** | – | bring it back with the emergency kit, see below |
| **The inventory is gone or overwritten** | the devices keep running with their state | get it back from the overlay or Git. Otherwise `$cfmEnroll name=<n> ip=<ip> role=<role> ring=<r>` per device, which reads the serial number again |

**A device has lost its configuration,** e.g. through a reset or an error during a RouterOS update: it runs, but it is
called `MikroTik` and has no address. If this happens to the central switch, the whole network is down, and you cannot reach the
manager either. The **emergency kit** is made for this. Create it while everything is running:

```bash
tools/rescue-kit.py --manager admin@192.168.10.2 --out site/rescue-kit --to-devices
```

It consists of a page for the browser or a printout (`index.html`) with the addresses, VLANs and ports of all devices, and one
script per device. In an emergency the page guides you through two steps:

1. **On the device,** at the serial console or with WinBox: one line or the pasted script restores ports, VLANs and
   management. From then on the network works again, and the manager reaches the device.
2. **On the manager:** two commands to copy load the last backup of the device and apply the current version. The manager
   takes the key of the backup from its vault, you do not have to type anything.

The kit contains no passwords. It belongs on the laptop you take to the rack in an emergency. Create it again when ports,
VLANs or devices have changed, and before every RouterOS update. With `--to-devices` the script is also on the devices
themselves. More in [tools/README.md](../../tools/README.md#rescue-kitpy).

Do not adopt such a device again with `$cfmEnroll` right away: it gets a new key then, and its backup can no longer be
opened. If there is no backup any more, this is the right way. The device then applies everything like a new one.

**If it is your only manager,** its vault is gone too. It comes back with its own backup, which you can only open with
`vaultpw`. You find the commands in the kit at this device. For this, the name of the file has to end in `.backup`, not in `.bak`.

**You do not get in as `admin`?** After a press of the reset button the factory password applies again. You find it on the
sticker of the device, on the box and in the quick guide. If you do not have it, install RouterOS again with Netinstall and an empty
configuration, after that `admin` has no password. The steps and the command for every device are in the kit (step 4).
Netinstall erases all files on the device. So put these on the laptop beforehand:

* Netinstall and the RouterOS packages listed in the kit at the device.
* With only one manager, a copy of its files: `scp -r admin@<manager>:cfm .`, a new one before every RouterOS update. It also
  contains the backup of the vault, so you need `vaultpw` as well.

**The primary manager fails.** All devices continue with their state, only changes are impossible. The backup manager
reports the failure. If it takes longer, it takes over:

1. On the backup manager: `$cfmPromoteManager`. From now on the devices fetch their state from there.
2. In `global.rsc` move its address to the front in `managers`, release. If the failed manager also had the role `capsman`,
   move that to another device first (9.9).
3. When the old primary comes back, set it up anew as a backup manager. Do not let it run as a second primary.

**Both managers are lost.** Everything you need is in the Git repository (11.10), if you have set it up: `work/`,
`meta/`, `archive/` and the backup of the vault under `vault/`. Set up a new manager and restore it. You open the backup
of the vault with `vaultpw`, most reliably on a device of the same model. Whether all keys come back on another
device that way has not been tested. If you lack them, adopt the devices again (chapter 7), their configuration comes from
the archive.

**The manager was replaced, and the devices reject it** ("host key not trusted"). This only happens with
`"sshHostKeys"="pin"`. `$cfmHostKeyRestore name=<old-name>` imports the old key from the vault.

---

## 13. Security

**Whoever has the manager has the network.** Protect it accordingly: few admins, access only from the management VLAN,
not placed where anyone can reach it.

**How managers and devices trust each other**

* Devices may only read on the manager. It treats what they report as data and never executes it.
* Every manifest is signed with the key of the respective device, every file is protected by a checksum.
* Before the manager sends secrets, the device has to prove that it knows its key. A device that has only taken over its
  address gets nothing.
* Suspicious? `$cfmRekey host=<device>` gives it a new key.

**Checking SSH host keys** (`"sshHostKeys"="pin"`, RouterOS 7.25 or later). Without this setting, someone in the
management VLAN could pose as a manager or as a device. They still cannot forge manifests, at most deliver an old one
once more. Secrets are protected as well, unless someone sits right between the two and alters the traffic, only `pin`
protects against that. We recommend the setting. On hardware
it runs at two sites with 15 devices; adopting new devices with it has only been checked in the lab. To enable: set the value, `$cfmCheck`, release. Back: set `"off"`, release.
`pin` becomes the default in a later release; without an entry `$cfmCheck` therefore warns (`cfm-CHK248`), with `pin` or `off` it does not.
The vault keeps the managers' keys in case one is replaced.

**Renewing SSH keys** with `$cfmRekey host=<device> sftp=yes`, the managers last. Your own SSH then reports a changed
key once (`ssh-keygen -R <address>`). With the Git backup the Git host also needs the manager's new key
(`meta/hostkeys/<manager>.pub`).

**Locked out for a moment:** RouterOS only hands out private keys as files. When cfm has to touch one (renewing or saving
keys, storing them for a new admin, adopting with the onboarding key), it locks and disconnects all users without full
rights on that device for the time being. This takes a few seconds. Devices and Home Assistant reconnect by themselves. If
the process is aborted, they are free again after 2 minutes.

**Firewall**

* Switches, APs and managers only accept connections from management, plus ICMP. Routers have their zone firewall.
  Everything else is dropped and logged in moderation (`cfm-drop`).
* `mgmtExtra` only checks the sender address. So enter single computers instead of whole networks. Your admin PC is safest in
  the management VLAN: in a VLAN with other people's devices, one of them could take over its address.
* On older models the factory user `admin` has no password after a reset. cfm switches it off as soon as a user of your
  own is active, never before.
* The onboarding VLAN is only on a port during an adoption and only reaches MikroTik's update servers. Do not connect
  any other device there during that time.

**Passwords and secrets**

* **`vaultpw` is the most important password.** Every adopted device can read the encrypted backup of the vault. Use at
  least 20 random characters and keep it outside the manager.
* What you write into a file ends up with its content in the log and on the syslog server when it is created. This
  applies to `/file/add … contents=` and `/system/script set source=`. So passwords in your own commands or `.post.rsc`
  files belong in the vault. RouterOS itself redacts passwords in other menus.
* Syslog crosses the management VLAN unencrypted.
* **PPSK:** whoever knows a passphrase ends up in its VLAN. Hand it out like a key.
* **DNS self-service:** through the API, the shared user can read the router configuration without passwords and the DNS
  log of all users. Only for zones you trust with that, and better with https (10.1).

**Users for integrations** (`cfm-lease`, `cfm-netbox`, `cfm-cert`, `homeassistant`) may only do what they need, and only
from the address entered. The scripts behind them only run while their own user is logged in.

**Neighbor discovery (LLDP)** also runs on ports for end devices. Whoever is connected there sees the name, model and
version of the switch.

---

## 14. Your own templates

If cfm is not enough, add your own logic: for a single device in `hosts/<name>.post.rsc`, for several as a new role
`roles/<name>.rsc`. You need experience with RouterOS scripting for that. Test in the lab (chapter 15) before you
release.

### 14.1 Building blocks

| Function | Purpose |
|---|---|
| `$cfmEnsure m=<menu> k=<key> p=({…}) [n=({…})] [a=({…})]` | manage an object: create, adjust, remove when it is gone from the data. `n` = how an existing object is recognized, `a` = values only when creating |
| `$cfmSet m=<menu> p=({…}) [n=({…})]` | set values of settings that exist only once |
| `$cfmBlock m=<menu> k=<key> l=<list>` | lists where the order matters: firewall, NAT |
| `$cfmNet <vid>`, `$cfmVids <spec>`, `$cfmProfile <spec>`, `$cfmHas <role>` | addresses of a VLAN, sets of VLANs, port profile, check a role |

```
:global cfmEnsure
$cfmEnsure m="/ip/dns/static" k="post:dns:nas" p=({"name"="nas.internal";"address"="192.168.20.20"})
```

* Give your keys a prefix of their own (here `post:`). If a role uses the same one, the two fight with every apply.
* **Nothing may happen in the dry run.** `$cfmEnsure`, `$cfmSet` and `$cfmBlock` take care of that themselves, your own
  commands do not. Write them as `:if ($cfmDry != true) do={ … }`, with `:global cfmDry` before.
* If cfm does not clean up a menu yet, add it to `cfmMenus` at the top of `lib/lib.rsc`. If it has no `comment`, also
  add it to `cfmByName`.

**Feature modules.** Code only some sites need goes into `lib/<role>.<feature>.rsc`. The role loads it with `$cfmFeat
"<role>.<feature>"` only when the data uses the feature. `tools/upload-seed.sh` also uploads it only then, the rule for
that is in `tools/feature-module.py`. The import does not see the local variables of the role, pass values through
`:global cfmCtx`. Scripts that a role creates on the device are kept in files of their own as well and read with
`$cfmBody`.

### 14.2 Pitfalls in RouterOS scripts

These errors only show when running, not in the syntax check:

* Call functions without square brackets: `$cfmEnsure …`. RouterOS reads a line starting with `[` as part of the
  previous one.
* Arrays in calls in round brackets: `p=({…})`. An empty array is `({})`.
* Texts with `\n`, `\"` or `\$` as an argument also in round brackets: `("{\"a\":1}")`.
* `:global X` belongs in every function that uses `X`. Without it the value is empty, without an error message.
* `:return` in `:onerror … in={}` does not end the function.
* `:for i from=5 to=4` runs backwards instead of not at all.
* There is no `!~`. Write `!($x ~ "…")`.
* Never compare error texts with `=`, RouterOS appends line numbers.
* Device-dependent menus with spaces (`/system routerboard`), otherwise the whole script aborts on devices without this
  menu.

All known peculiarities: [ROUTEROS-QUIRKS.md](ROUTEROS-QUIRKS.md). `tools/rsc-check.py` finds most of them without a
device, before every commit too if you set up the hook:

```bash
tools/rsc-check.py site/                    # check your overlay
tools/rsc-check.py --rules                  # all rules
git config core.hooksPath tools/git-hooks   # before every commit
```

If a finding is intended, write `# rsc-check: allow <rule>` in the line above.

---

## 15. Test lab

`tools/chr-lab/` starts RouterOS as virtual machines (CHR) on your Linux computer: one manager and two devices. There
you test your own templates and new states before they go into the real network. Radio cannot be tested there.

```bash
cd tools/chr-lab
./e2e.sh parallel          # everything, in several labs side by side
./e2e.sh base              # only the basic steps, then a snapshot
./e2e.sh only "14f 14g"    # individual steps from the snapshot
./e2e.sh list              # what there is
./e2e-onboard.sh fresh     # automatic adoption
./e2e-vrrp.sh              # three routers with VRRP behind an internet router
./e2e-mlag.sh              # bonds, MLAG, separated VLANs
```

Setup, image, reading the output and several labs at once: [tools/chr-lab/README.md](../../tools/chr-lab/README.md).
Results so far: [TEST-STATUS.md](TEST-STATUS.md).

---
## 16. Command reference

All commands run in the terminal of the primary manager after `/system script run cfm-mgr`. You may spell device names
any way you like. Tables have a bold header line, `color=no` leaves out the control characters for it.

**Changing and rolling out**

| Command | Effect |
|---|---|
| `$cfmCheck [quiet=yes]` | check the working state without releasing anything |
| `$cfmDiff [ver=<A>] [to=<B>\|work]` | differences: files, devices, lines (8.3) |
| `$cfmPlan host=<n> [from=<dir>] [role=<roles>]` | dry run on the device (8.3) |
| `$cfmShow host=<n> [ver=<N>] [objects=yes]` | what applies to a device (8.3) |
| `$cfmRelease [msg="…"] [all=yes] [force=yes]` | release a version: to ring 0, with `all=yes` to all, with `force=yes` despite check errors |
| `$cfmPromote [ring=1\|2]` | release to the next ring right away |
| `$cfmRollback ver=<N> [all=yes]` | release an old state as a new version. Overwrites the working state |
| `$cfmArchivePrune [keep=<n>]` | delete old versions, otherwise automatic |

**Keeping an eye on the devices**

| Command | Effect |
|---|---|
| `$cfmStatus [color=no]` | state of all devices (8.5) |
| `$cfmPush [host=<n>\|ring=<r>] [force=yes]` | trigger devices, with `force=yes` apply even without a new version |
| `$cfmCollect [host=<n>]` | fetch status and export right away |
| `$cfmAudit host=<n> [op=report\|mark\|purge] [sel=all\|A1,A3]` | show, keep, remove what was made by hand (2.3) |
| `$cfmFind [text] [host=] [port=] [ap=] [ssid=] [vlan=] [signal=]` | search a device in the network (8.8) |
| `$cfmLinks [accept=yes] [export=yes]` | cabling and network map (8.7) |
| `$cfmPerf` | duration of the last apply, free storage |
| `$cfmTlsStatus` | certificates per device (11.9) |
| `$cfmNotify test=yes` | test notification (8.9) |

**Wi-Fi**

| Command | Effect |
|---|---|
| `$cfmChannels` | channel and power per AP |
| `$cfmWifiScan [band=2\|5\|6] [host=<ap>] [data=yes] [all=yes] [duration=10s]` | measure and propose channels (9.3) |

**Adopting**

| Command | Effect |
|---|---|
| `$cfmRegister name= serial= ip= [role=] [ring=] [pw=]` | note down a device |
| `$cfmOnboard sw= port= [name=]` · `manual=yes` | adopt automatically, with `manual=yes` behind a foreign switch (7.1) |
| `$cfmOnboardStatus` · `$cfmOnboardAbort` | progress, cancel |
| `$cfmOnboardQueue [add …\|start\|stop\|skip\|clear]` | queue (7.5) |
| `$cfmPending` · `$cfmApprove serial= name= ip= …` | view and release unknown devices |
| `$cfmBootstrap [name=<n>]` | create a bootstrap file (7.2) |
| `$cfmEnroll name= ip= [role=] [ring=] [rekey=yes] [noapply=yes]` | adopt manually (7.2, 7.3) |

**Secrets and keys**

| Command | Effect |
|---|---|
| `$cfmSecret key=<k> value=<v>` | store in the vault: `user.<name>`, `psk.<ssid>`, `ppsk.<ssid>.<name>`, `vaultpw`, `snmp.auth`, `snmp.priv`, `wg.admin`, `wg.site`, `ddns.auth`, `onboard.key` |
| `$cfmSecretPush [host=<n>]` | distribute secrets right away |
| `$cfmVaultBackup` | write an encrypted backup of the manager, otherwise automatic |
| `$cfmRekey host=<n>\|all=yes [sftp=yes]` | renew device keys, with `sftp=yes` SSH keys (chapter 13) |
| `$cfmTrust [host=<n>]` | distribute the managers' keys to devices |
| `$cfmHostKeySave` · `$cfmHostKeyRestore name=<manager>` | save or import a manager's host key |
| `$cfmPromoteManager` | on the backup manager: make it the primary (chapter 12) |

**RouterOS, network services, integrations**

| Command | Effect |
|---|---|
| `$cfmUpgrade ver=<v> host=\|ring=\|all=yes [at="…"] [check=yes] [via=internet\|mirror] [mirror=<ip>]` | update RouterOS (8.6), without arguments state of the jobs, `cancel=yes` withdraws |
| `$cfmPkgPrune` | delete packages no longer needed, otherwise automatic |
| `$cfmSniff host=<router> mac=\|lease= [duration=2h] [max=20] [iface=] [mirror=<port>] [stop=yes]` | capture a device's traffic (10.2) |
| `$cfmLease add name= vlan= [mac=] [ip=] [wifi=yes] [allow=] [acme=yes] [release=no]` · `del name=` · `list` | enter a static lease (11.8) |
| `$cfmTlsPull [host=<n>] [all=yes]` | fetch certificates from the signer (11.9) |
| `$cfmNetbox [ver=<N>]` | provide data for the comparison with NetBox (11.7) |

---

## 17. Files and objects

### On the manager

Everything is in `cfm/`, on devices with a directory `flash` in `flash/cfm/`.

| Path | Content |
|---|---|
| `work/` | working state: your data, roles, library |
| `archive/v<N>/` | released versions |
| `live/m/`, `live/c/` | manifests and certificates of the devices |
| `plan/` | snapshot for the dry run |
| `meta/` | inventory, rings, vault state, keys, current jobs and open notifications |
| `state/<device>/` | last reported status, export, audit, dry run |
| `state/topology.md`, `state/wifiscan.json` | network map, last Wi-Fi measurement |
| `vault/<manager>-vault.bak` | encrypted backup |
| `pkg/` (or `pkgPath`) | RouterOS packages |
| `sniff/` | captures |
| `cfm-ram/` | RAM disk: current status reports and intermediate states. Empty after a reboot, this is intended |

Files end in `.dat` instead of `.json`, because RouterOS refuses `.json` to read-only users.

### On every device

| Path | Content |
|---|---|
| `cfm/state.json` | state of the agent, only written when it changes |
| `cfm/pre.backup` | backup for the rollback |
| `cfm/dl/` | the downloaded files of the current version |
| `cfm-ram/` | RAM disk: manifest, dry run, status and export for collection |
| `cfm/port-<name>.txt`, `cfm/ssid-<key>.txt` | state of switchable ports and SSIDs |

**Devices with a directory `flash`** (e.g. hEX, CRS328): there, everything outside `flash/` is already memory, so there
is no RAM disk. Lasting data (state, backup, switch states, TLS key) is in `flash/cfm/`, the rest in `cfm/`. After a
reboot the device downloads its files once more. If there is too little storage for the backup, it does not apply and
reports `cfm-APL078`.

Leave the RAM disk `cfm-ram` under `/disk` in place. If it is missing, the agent creates it again with the next run.

### Scripts, users and entries of cfm

You recognize them by the name `cfm-…` or by the comment `cfm:…` or `cfm-sys:…` (2.3).

| Name | Where | Purpose |
|---|---|---|
| scripts and schedulers `cfm-agent`, `cfm-agent-boot` | everywhere | the agent |
| script `cfm-conf`, user `cfm`, `/ppp secret` `cfm:key` | everywhere | access for the manager, device key |
| schedulers `cfm-watchdog`, `cfm-agent-retry`, `cfm-upgrade` | everywhere, temporary | rollback, retry, planned update |
| `cfm:fwb`, `cfm:fw6` in the firewall | everywhere | small firewall for IPv4 and IPv6 |
| scripts `cfm-mgr`, `cfm-mgr-…`, schedulers `cfm-mgr-tick`, `cfm-mgr-onb-tick`, `cfm-mgr-boot` | managers | commands, tick, onboarding |
| users `cfmd-<device>` | managers | read access of every device, disabled on the backup manager |
| scheduler `cfm-keyguard` | devices, mostly managers, temporary | enables users again that are locked during a key export (chapter 13) |
| users `cfm-cert`, `cfm-netbox`, `cfm-lease`, `cfm-git` | primary, depending on the settings | integrations (chapter 11) |
| script `cfm-fleet` | primary | state of all devices for Home Assistant, never executed |
| scripts `cfm-reprov`, `cfm-reprov-all`, `cfm-ssid-…` | CAPsMAN | set up radios again, switch SSIDs (chapter 9) |
| Wi-Fi interfaces `<device>-2g`, `-5g`, `-6g` | CAPsMAN | the radios of the APs |
| script `cfm-fallback`, interfaces `fb-…` | APs | further SSIDs without the CAPsMAN |
| scripts `cfm-port-<name>-…` | devices with `portSwitch` | switch the port |
| scripts `cfm-dnsreq`, `cfm-wgsite`, `cfm-ddns`, user `dns` | routers | self-service, site link, dynamic DNS |
| `dnsui:tmp:…`, `dnsui:perm …` in the DNS | routers | domains unblocked by users |
| interface lists `Z-<zone>`, `DISC`, `cfm-iso` | depending on the role | zones, neighbor discovery, separated VLANs |

---
## 18. Troubleshooting

Always start with `$cfmStatus` and the log of the device concerned: `/log print where message~"cfm"`. Every message has
an ID, [messages.md](messages.md) explains them all.

### Releasing and applying

| Symptom | Cause | Remedy |
|---|---|---|
| The release stops with check errors | error in the data | read the message, fix it. Deliberately anyway: `force=yes` |
| "Another release … is still running" (`cfm-MGR072`) | an automation or a second admin is releasing right now, or you aborted a release with Ctrl-C | try again in a moment, after Ctrl-C see 8.2 |
| Device reports `failed <file>: …` and `bad` | error in data or template, the device has rolled back | fix it, release again |
| `failed … entry already exists` | the same object already exists, made by hand | delete what was made by hand, `$cfmPush host=<n> force=yes` |
| `rollback-watchdog` | the manager was no longer reachable after the apply | check ports and VLANs in the host file |
| `cfm-SYS019`: port not restarted | the port leads to the manager, cfm does not switch it off and on by itself | if tagged traffic does not arrive, switch the port off and on by hand |
| no manager reachable | connection, route or firewall to the manager | ping from the device, check `managers`. The agent handles short outages itself |
| … but only after starting it by hand | `cfm-agent` from an admin session does not have the right key | `$cfmPush host=<n>` on the manager |
| manifest MAC invalid | the device key does not match, e.g. after a reset | `$cfmEnroll name=<n> ip=<ip> rekey=yes` |
| "host key not trusted" | with `sshHostKeys` `pin`: the manager has a new key | `$cfmHostKeyRestore` (chapter 12) |
| Secrets state stays old | device not reachable by SSH | `$cfmSecretPush host=<n>` and read the output |
| "key not exported" (`cfm-SEC035`, `cfm-SEC036`) | a second export was running, or a session with read access could not be closed | try again after 2 minutes. If it stays that way, look at `/user/active/print` and end the session |
| identity check failed | wrong device key, or another device answers at the address | check the device, after a reset `$cfmEnroll … rekey=yes` |
| `cfm-APL078`, no apply | too little free storage for the backup | clean up under Files |
| `cfm-mgr` reports modules from `work/lib/` | normal after uploading a new cfm version | settles with the release |
| `cfm-mgr` reports a rollback of vN | the last apply on the manager itself failed | find the cause in the log, fix it, release |
| `lib/….rsc` missing, a feature uses it | a feature enabled only after the last upload | `tools/upload-seed.sh` once more, then release |

### Access

| Symptom | Cause | Remedy |
|---|---|---|
| No SSH or Winbox from your own computer any more | only management and `mgmtExtra` may | computer into `mgmtExtra`, release. If necessary through a port in the management VLAN |
| `admin` no longer works | intended, your own user is active | log in with that one |
| SSH with a password refused, Winbox works | the user has an SSH key | log in with the key (4.9) |
| WebFig stays off | wrong service name, e.g. `http` instead of `www` | names as in 4.1 |
| `upload-seed.sh`: no SFTP login with an SSH key | no key stored for this user | store the key, load `ssh-agent` or set `SFTP_OPTS="-i <key>"` |
| `upload-seed.sh`: "still runs an older state" | the manager or a ring is older than 0.9.2 | install 0.9.2 first, as the message says |
| No SSH through WireGuard | peer not rolled out yet, or `allowed-ips` without the tunnel network | `$cfmCheck`, settings on the laptop (10.4) |
| Your own service unreachable, log `cfm-drop` | the small firewall blocks it | rule in `local-input` (chapter 5) |

### Wi-Fi

| Symptom | Cause | Remedy |
|---|---|---|
| `Wi-Fi local` in the status | the AP cannot reach the CAPsMAN | on the CAPsMAN `/interface/wifi/capsman/print`, on the AP `/interface/wifi/cap/print` and the log |
| An SSID with `fallback` is missing during the outage | script `cfm-fallback` is not running | on the AP `/interface/wifi/print where comment~"cfm:wfb"`, log `cfm-XFB002` |
| A new SSID does not appear | radios of the APs still in the old state | `cfm-reprov` on the CAPsMAN (9.1) |
| Wrong password with PPSK shortly after the release | the passphrase only comes with the next tick | `$cfmSecretPush` |
| PPSK client in the wrong VLAN | VLAN missing in `trunk-ap` | heed the warning of `$cfmCheck` |
| Device has new Wi-Fi data but stays in the old network | some IoT modules only use them after a reboot | reboot the device |
| IoT device reconnects every few minutes | old Wi-Fi still stored as a second network | delete it in the device |
| Warning about `wifi-qcom-ac` | old driver, does not take over VLANs from the CAPsMAN | do not use it as `ap` |

### Network and DNS

| Symptom | Cause | Remedy |
|---|---|---|
| `BPDU!` in the status, port dead | a switch or hypervisor on an `access` port | profile `vport` or `trunk`, switch the port off and on once |
| `cfm-NET014`: link missing | cable unplugged or moved | check, if intended: `$cfmLinks accept=yes` |
| Clients in a VLAN with `isolate` cannot reach the gateway | new MAC of the router unknown | `$cfmCollect`, then release |
| Login to cfm-DNS fails | password not distributed yet or wrong zone | `$cfmSecretPush host=<router>`, check `self.zones` |
| Unblocked, page stays blocked | browser uses DNS over HTTPS, or the cache is old | switch off DNS over HTTPS, restart the browser |
| Log full of `cfm-drop` with broadcasts | the device has an address of its own in this VLAN | drop silently in the `post.rsc`: `{"chain"="local-input";"action"="drop";"in-interface"="vlan<VID>"}` |
| `$cfmFind`: "only ARP/lease" | device has been silent recently | ping it, search again |

### Adoption and updates

| Symptom | Cause | Remedy |
|---|---|---|
| Adoption stays in `wait` | cable, router on `ether1`, wrong password | `$cfmOnboardStatus`, log on the manager |
| Adoption stays in `devmode` | the device blocks functions in factory state | release it at the device (7.1) |
| Serial number does not match | another device on the port, or a typo | check the registration |
| RouterOS older than required | no internet in the onboarding VLAN | check router and policy, otherwise update by hand |
| Device `not adopted` | only noted down | adopt it or delete it from the inventory |
| Too little space for an update | device with little storage | use the built-in update (8.6) |
| Update window missed | packages arrived too late | issue a new job |
| `fw X!` in the status | RouterBOARD firmware not updated | on the device `/system/routerboard/upgrade`, then reboot |
| `cfm-ONB100`: update check failed | no internet or DNS in the onboarding VLAN | the adoption continues with the installed version, run `$cfmUpgrade` afterwards |
| Log `cfm-APL044` about a reboot | intended, new firmware needs a reboot | nothing |

### Integrations

| Symptom | Cause | Remedy |
|---|---|---|
| Graylog: input "Not running" | Graylog first creates inputs in setup mode | "Setup Input" and "Start Input" (11.6) |
| LibreNMS: "403" with Graylog | role `Reader` may not search | create a role of its own (11.6) |
| cfm-Editor: "Login expired" | password changed or mistyped elsewhere | log in again, unsaved changes stay |
| cfm-Editor: Wi-Fi sign blocked | passphrase not in the vault | `$cfmSecret key=psk.<ssid> value=…` |
| `cfm-lease` refused: "user … is not logged in" (`cfm-MGR071`) | called with another user | log in as `cfm-lease` |

---

## 19. Basics

Short explanations for everyone who is new to the terms. If you know VLANs, NAT and roaming, skip this chapter.

### 19.1 VLANs: one cable, several networks

A VLAN splits one network into several without you having to lay more cables. Devices in different VLANs do not see each
other, as if they were connected to different switches. Every VLAN has a number, the VLAN ID.

So that one cable can carry several VLANs, a switch adds this number to every packet. This is called **tagged**. A
printer or laptop does not understand these numbers, for them the switch delivers one VLAN without a number,
**untagged**.

* **Access port:** one VLAN untagged. For end devices.
* **Trunk:** all VLANs tagged. Between switches, to routers and APs.
* **Hybrid:** one untagged, the others tagged. For example a phone with a PC behind it.

In cfm you set this with the port profiles (4.3).

### 19.2 Router, zones and firewall

The only way from one VLAN to another is through a **router**. It decides what may pass. So that you do not have to
write rules for every single VLAN, cfm groups VLANs into **zones**, e.g. all VLANs of the family in `lan`. The
**policy** then says which zone may go where (4.1). What is not listed there is blocked.

Answers always come back. If `lan` may go to `iot`, your phone can switch the lamp, but the lamp cannot open a
connection to your phone.

### 19.3 NAT: many devices, one address

Addresses like `192.168.…` exist millions of times, they do not work on the internet. The router at the internet
replaces them with its own public address and remembers where the answer belongs. This is **NAT**, in RouterOS
"masquerade".

If you have two routers one behind the other, such as a Fritz!Box and a cfm router, it is enough for one of them to do
NAT. In the policy you enable it with a `*` in front of the target. Without NAT the Fritz!Box needs a route back into
your networks, but then it sees every device individually.

### 19.4 VRRP: two routers, one gateway

If the only router fails, everything stops. With VRRP several routers share one address, the gateway. One is active
(master), the others wait. If it fails, the next one takes over within a few seconds, and no device in the network
notices. DHCP and WireGuard always run only on the active router.

In cfm one line per router in the host file is enough: `"routerId"=1`, `2` and so on.

### 19.5 Bundling cables: LACP and MLAG

Simply plugging two cables between two switches creates a loop, and the switch switches one off. With **LACP** they
become a bundle (bond): more speed, and if one cable fails, traffic continues over the other. Both sides have to be set
up that way.

**MLAG** goes one step further: a server is connected to two switches with one cable each, and towards it they behave
like one. So it even survives the failure of a whole switch. The two switches need a direct link between them for that.

### 19.6 Wi-Fi: bands, channels, roaming

**Three bands.** 2.4 GHz reaches far and passes through walls, but is slow and crowded. 5 GHz is fast and reaches less
far. 6 GHz (Wi-Fi 6E and 7) is very fast and almost empty, but often weak behind the first wall already.

**Channels and width.** A band is divided into channels. Two APs on the same channel have to take turns, two on
overlapping channels disturb each other. A wider channel (40, 80 or 160 MHz) carries more, but takes up several normal
channels. On 2.4 GHz only three fit side by side: 1, 6 and 11.

**dBm** measures the strength of the signal, the closer to 0, the better: −50 is very good, −67 is enough for video
calls, below −80 it gets sluggish. 10 dBm more is ten times the power. For transmit power, what counts is what the
antenna radiates (EIRP). There are legal limits for that per channel.

**DFS.** Wi-Fi shares many 5 GHz channels with radar. There an AP has to listen for at least a minute before
transmitting, ten near weather radar, and leave the channel immediately if it detects radar.

**Roaming.** In the house the phone moves from AP to AP. When, is up to the phone alone. Three techniques help it: the
AP names neighbors (**802.11k**), recommends a change (**802.11v**), and the change itself takes milliseconds
(**802.11r**, `ft` in RouterOS). More in 9.6.

**WPA2, WPA3, PPSK.** WPA3 protects better, but old devices cannot do it. Usually both are on at once, and IoT devices
get an SSID of their own with only WPA2. With PPSK one SSID has several passphrases, and each leads into a different
VLAN.

### 19.7 WireGuard: a tunnel through the internet

WireGuard connects two devices through the internet, encrypted, as if there were a cable between them. Each side has a
key pair and knows the other side's public key. There is no password. Only one UDP port is open to the outside, and
without a matching key it does not even answer.
