# Switch guest Wi-Fi and ports from Home Assistant, receive messages from cfm

*Deutsch: [../de/home-assistant.md](../de/home-assistant.md)*

Guide for the integration into Home Assistant (HA): sections 1–6 switch the guest Wi-Fi,
[section 7](#7-notifications-from-cfm) receives messages of the network manager (DU4.1),
[section 8](#8-switch-a-switchable-port-docking-station) switches a port, e.g. that of a docking station, between
the normal network and the guest network (DP1.4.1), [section 9](#9-state-of-the-devices-fleet-state) shows the state of all
devices (TODO 99). It assumes no knowledge of cfm or RouterOS. The network admin sets up the network side (admin
guide 11.1 and 9.8, decisions DW4.1 and DW4.2) and gives you the concrete values.

**Result:** a switch `switch.guest_wifi` with its real state and optionally sensors that show when the guest
Wi-Fi switches itself off again and who is connected right now.

The keys and event names (`silent`, `devices` …) are fixed English values, the same in every language (since cfm
0.9.0, DG1.7.2). The helper scripts answer in the language of `CFM_LANG` or the locale.

---

## 1. How it works

```
Home Assistant ──RouterOS API, TCP 8729──▶ CAPsMAN (central Wi-Fi controller)
  command_line switch                        ├─ script cfm-ssid-guest-on   ─┐ switch the Wi-Fi interfaces
  └─ cfm_ssid.py (helper script)             ├─ script cfm-ssid-guest-off  ─┘ of the guest SSID on/off
                                             ├─ Wi-Fi interfaces           ◀── state (on/off)
                                             ├─ file cfm/ssid-guest.txt    ◀── time of the auto-off
                                             └─ registration table,        ◀── connected clients
                                                DHCP leases
```

* The **CAPsMAN** is the MikroTik that controls all access points (APs). On it, cfm creates two scripts for every
  switchable SSID: `cfm-ssid-<key>-on` and `cfm-ssid-<key>-off`. `<key>` is the internal name of the SSID, `guest`
  for the guest Wi-Fi.
* HA logs in over the **RouterOS API** with a **read-only user** (group `read,api,test`). The user may not change
  anything in the configuration, but may start exactly these two scripts. The scripts then change the
  configuration in their own name (`dont-require-permissions`).
* The **helper script** `cfm_ssid.py` (Python standard library only) speaks the API. It starts the scripts and
  reads the state. The state comes from the Wi-Fi interfaces of the CAPsMAN, not from a remembered variable.
* **Auto-off:** if the SSID has an auto-off (e.g. 50 h), the CAPsMAN switches it off itself after that time. It
  checks every 10 minutes. HA does not have to do anything for it.
* The state **persists** across reboots and configuration releases; a release does not change it. Before it was
  ever switched, the default state set by the network admin applies (guest Wi-Fi: off).

**Important for the behavior:** switching turns only the guest SSID on or off, the other SSIDs keep sending
(DW4.2; before, every switch left all APs without any Wi-Fi for about 3 seconds). Once, at the first switch after
this change, the CAPsMAN still reprovisions the APs: then they are without Wi-Fi for about 3 seconds, connected
devices log in again by themselves. A newly adopted AP may send the guest SSID for up to 10 minutes even if it is
off (the CAPsMAN checks every 10 minutes). On real hardware it is still open whether an AP briefly restarts the
whole radio when switching. Therefore still do not switch in short intervals, no automations that may toggle back
and forth, and no "toggle on every state change".

## 2. Values from the network admin

| Value | Example | Meaning |
|---|---|---|
| Host | `192.168.10.2` | MGMT address of the CAPsMAN |
| Port | `8729` | RouterOS API over TLS (api-ssl, `capsmanApi` with `"ssl"="yes"`); without `ssl` `8728`, unencrypted |
| Certificate | fingerprint `3f1c…` | self-signed `cfm-api` per device: SHA-256 from `/certificate print detail where name=cfm-api` (field `fingerprint`); with a certificate from `tls` use the name `<device>.<domain>` as host instead |
| User | `homeassistant` | read-only user from `capsmanApi` |
| Password | – | the same as in the integration "Mikrotik Router", if that is set up already (admin guide 11.1) |
| Key | `guest` | `<key>` of the SSID; the scripts are called `cfm-ssid-guest-on/-off` |
| SSID / auto-off | `Guest` / `50h` | for display only |

The network admin must have entered the address of HA in `capsmanApi.from`, otherwise no connection is possible.
If the integration "Mikrotik Router" is set up for the CAPsMAN already, user and access exist already.

## 3. Installation

### 3.1 Place the files

In the configuration directory of HA (with HA OS and HA Container: `/config`):

```
/config/cfm/cfm_ssid.py     ← from this repo: tools/home-assistant/cfm_ssid.py
/config/cfm/cfm_ssid.json   ← credentials, see below
```

`cfm_ssid.json`:

```json
{"host": "192.168.10.2", "ssl": true, "fingerprint": "3f1c…", "user": "homeassistant", "password": "…"}
```

* `"ssl": true` talks to api-ssl (port 8729, otherwise `"port"`). The certificate is verified: with `"fingerprint"`
  against its SHA-256 (colons and case do not matter; for several devices with their own certificate an object
  `{"192.168.10.2": "3f1c…", "192.168.10.30": "a07b…"}`), without it against the system CAs and the name in `host`
  (certificate from `tls`: `host` is then `<device>.<domain>`; own CA: `"ca": "/config/cfm/ca.pem"`).
  `"verify": false` switches the check off – the connection is then encrypted but not protected against a
  man-in-the-middle.
* Without `"ssl"` (the network admin still has `capsmanApi` without `"ssl"="yes"`): `"port": 8728`, unencrypted.

The password is only in this file, so neither in `configuration.yaml` nor in the process list. Read access for the
owner only: `chmod 600 /config/cfm/cfm_ssid.json`. It ends up in the HA backups.

### 3.2 Test by hand

HA runs `command_line` commands **in the container of Home Assistant** (with HA OS in the container
`homeassistant`, not in the terminal add-on). The test must therefore run there, so that Python version and network
path are right, with HA OS e.g. with `docker exec -it homeassistant sh` (add-on "Advanced SSH & Web Terminal" with
protection mode off):

```sh
python3 /config/cfm/cfm_ssid.py guest state    # → off
python3 /config/cfm/cfm_ssid.py guest on       # no output, exit code 0
python3 /config/cfm/cfm_ssid.py guest state    # → on
python3 /config/cfm/cfm_ssid.py guest until    # → 2026-10-05T21:49:29+02:00 (auto-off)
python3 /config/cfm/cfm_ssid.py guest off
python3 /config/cfm/cfm_ssid.py guest until    # → empty (off or without auto-off)
python3 /config/cfm/cfm_ssid.py guest clients  # → {"clients": []} (off or nobody connected)
```

| Call | Output (stdout) | Exit code |
|---|---|---|
| `<key> on` / `<key> off` | nothing; returns only when the CAPsMAN is done (~1–3 s, at the first switch after the change to DW4.2 ~10 s) | 0, 1 on error |
| `<key> state` | `on` or `off` | 0, 1 on error |
| `<key> until` | time of the auto-off as ISO 8601 with time zone, empty if off or without auto-off | 0, 1 on error |
| `<key> clients` | connected clients of the SSID as JSON in one line: `{"clients": [{"mac", "host", "ip", "interface", "ssid", "band", "signal", "uptime"}, …]}`, host name and IP from the DHCP leases of the CAPsMAN (empty if there is no lease, so also if another device is the DHCP server of the guest VLAN), `signal` in dBm; empty list if off | 0, 1 on error |

Error messages go to stderr, start with `cfm_ssid:` and then also appear in the HA log (section 5). Options:
`--config <file>` (other credentials file), `--timeout <s>` (default 20).

Without access to the container (no `python3` in the terminal add-on, protection mode cannot be switched off): if
the entities from 3.3 exist already, run the action `homeassistant.update_entity` on `switch.guest_wifi` or
`sensor.guest_wifi_auto_off` (developer tools → actions). HA then calls `state` or `until` in the container;
afterwards look at the state of the entity and the HA log (section 5). `command_line` does not rewrite an unchanged
state – no error in the log then means: the call went through.

### 3.3 `configuration.yaml`

```yaml
command_line:
  - switch:
      name: Guest Wi-Fi
      unique_id: cfm_ssid_guest
      icon: mdi:wifi
      command_on: python3 /config/cfm/cfm_ssid.py guest on
      command_off: python3 /config/cfm/cfm_ssid.py guest off
      command_state: python3 /config/cfm/cfm_ssid.py guest state
      value_template: '{{ value == "on" }}'
      # error (router unreachable or similar) → "unavailable" instead of wrongly "off"
      availability: '{{ value in ["on", "off"] }}'
      command_timeout: 30
      scan_interval: 300

  # optional: when the guest Wi-Fi switches itself off
  - sensor:
      name: Guest Wi-Fi auto-off
      unique_id: cfm_ssid_guest_until
      icon: mdi:timer-off-outline
      command: python3 /config/cfm/cfm_ssid.py guest until
      device_class: timestamp
      # empty = off or no auto-off → "unavailable" instead of a warning in the log
      availability: '{{ value is not none and value | length > 0 }}'
      command_timeout: 30
      scan_interval: 3600

  # optional: who is in the guest Wi-Fi right now (count, list in the attribute "clients"), see 3.4
  - sensor:
      name: Guest Wi-Fi clients
      unique_id: cfm_ssid_guest_clients
      icon: mdi:account-multiple
      command: python3 /config/cfm/cfm_ssid.py guest clients
      value_template: '{{ value_json.clients | count }}'
      json_attributes:
        - clients
      availability: '{{ value_json is defined and value_json.clients is defined }}'
      command_timeout: 30
      # practically never by itself, the automation in 3.4 asks only while guest is on
      scan_interval: 86400
```

Then restart HA once. Later changes are taken over by the action `command_line.reload`.

How the switch behaves:

* After flipping it, HA asks for the state again right away. So the switch shows the real state after 1–3 s.
* Changes that do not come from HA (auto-off, switching by hand on the router) HA sees only at the next query,
  i.e. after at most `scan_interval`. For the auto-off, up to 10 min check interval of the CAPsMAN come on top.
* **Do not shorten the query interval:** every query is a separate API login and writes two lines into the log of
  the CAPsMAN ("logged in … via api", "logged out"). With the HA default of 30 s that would be about 5,800 lines a
  day, and the memory log (1,000 lines) would be completely overwritten every few hours. With 300 s and 3600 s it
  is just under 630 lines a day.

### 3.4 Update the sensor after switching (optional)

With `scan_interval: 3600` the auto-off sensor would otherwise show the new time only up to an hour after switching
on. This automation fetches it immediately:

```yaml
automation:
  - alias: Update guest Wi-Fi auto-off
    triggers:
      - trigger: state
        entity_id: switch.guest_wifi
        to: ["on", "off"]
    actions:
      - action: homeassistant.update_entity
        target:
          entity_id: sensor.guest_wifi_auto_off
```

For the client sensor from 3.3: every 5 min, but only while the guest Wi-Fi is on, and right after switching (when
switching off, the list empties). With 50 h of guest Wi-Fi that is at most 600 logins, without guest Wi-Fi none.

```yaml
automation:
  - alias: Update guest Wi-Fi clients
    triggers:
      - trigger: time_pattern
        minutes: "/5"
        id: tick
      - trigger: state
        entity_id: switch.guest_wifi
        to: ["on", "off"]
        id: switched
    conditions:
      - condition: or
        conditions:
          - condition: trigger
            id: switched
          - condition: state
            entity_id: switch.guest_wifi
            state: "on"
    actions:
      - action: homeassistant.update_entity
        target:
          entity_id: sensor.guest_wifi_clients
```

The list contains MACs and host names of the guests. If you do not want that in the HA database, exclude the
sensor in the `recorder` (`exclude: entities: [sensor.guest_wifi_clients]`).

### 3.5 Several switchable SSIDs

Every SSID with a switch has its own scripts. In the helper script only the key changes (`event` instead of
`guest` etc.). Create a separate `switch` block for every SSID, with its own `name` and `unique_id`.

## 4. What does not work and why

* **State from the global variable `cfmSsidguest`** (in the integration "Mikrotik Router" as "Environment variable
  sensors"): the read-only user does not see `/system/script/environment` at all; over the API RouterOS shows
  global variables only to users with `write` **and** `policy` (lab: 7.24.5 and 7.25rc1). Under 7.24.5 a script
  started over the API also does not change the variable, it would follow only after up to 10 min; from 7.25 on it
  sets it right away. More rights for the HA user are no solution, `policy` allows user management.
* **Only the buttons of the integration "Mikrotik Router"** ("Script switches": buttons
  `cfm-ssid-guest-on`/`-off`): switching works with them, but HA does not know the state. Enough for switching
  without display; a switch with state needs section 3.
* **Switching directly in the configuration** (e.g. disabling Wi-Fi interfaces): the user has no write rights.
  The scripts do exactly that in their own name.

## 5. Troubleshooting

A switch or sensor "unavailable" means: the helper script exited with exit code 1. The message is in the HA log
(settings → system → logs, search `command_line` or `cfm_ssid`). More details:

```yaml
logger:
  logs:
    homeassistant.components.command_line: debug
```

| Message | Cause | Remedy |
|---|---|---|
| `Connection refused` / `timed out` | router unreachable or firewall: HA address missing in `capsmanApi.from`, routing between HA network and MGMT network | network admin; check reachability from the HA container |
| `invalid user name or password` | password in `cfm_ssid.json` wrong or user not enabled yet | password from the network admin |
| `Skript cfm-ssid-guest-on fehlt` (script missing) | the host is not (or no longer) the CAPsMAN (device changed) or the SSID is not switchable | new host from the network admin, enter it in `cfm_ssid.json` |
| `not enough permissions` | scripts without `dont-require-permissions` (cfm should never create them like that) | network admin |
| `Zugangsdaten … nicht lesbar` (credentials not readable) | path or JSON syntax of `cfm_ssid.json` | check the file |
| `state` always reports `on` | old helper script (read the state from the provisioning rules, before DW4.2) | copy `cfm_ssid.py` from the repo to `/config/cfm/` again |
| `Timeout for command` (HA) | the answer took longer than `command_timeout` | check the network path; `command_timeout` not below 30 |

If the CAPsMAN moves to another device, cfm keeps user and access up to date. In HA only `host` in
`cfm_ssid.json` has to change then (and in the integration "Mikrotik Router").

**Device names in the integration "Mikrotik Router":** It names a device after the text before `#` in the comment of
a static DNS entry with its address, otherwise after the comment of the lease, then after the DNS name. cfm therefore
writes its DNS entries as `<host>#cfm:dns:<host>` (since 0.9.2, TODO 118; before, the devices were called
`cfm:dns:<host>`). A device with two MAC addresses (LAN and Wi-Fi, private Wi-Fi address) still appears twice: the MAC
with a static lease under its name, the other one under its DHCP name.

## 6. Security

* With `"ssl"="yes"` in `capsmanApi` the API runs over TLS (api-ssl, port 8729, DU2.1.1), the password of the
  read-only user crosses the network encrypted. Without it (state before 1.0) the API is **unencrypted** (port 8728),
  the password goes over the network in plain text – `$cfmCheck` warns. The user can read configuration and clients,
  but change nothing except via the switching scripts (guest Wi-Fi on the CAPsMAN, `cfm-port-*` on devices with a
  switchable port).
* `"verify": false` in `cfm_ssid.json` encrypts but does not check who answers. Better `"fingerprint"` or a
  certificate from `tls` with a name.
* The HA integration "Mikrotik Router" (as of v2.3) checks the certificate against the public CAs, but not whether the name
  in it matches the host. The cfm scripts check both.
* The port is open on the CAPsMAN and on devices with a switchable port only for the addresses from
  `capsmanApi.from`.
* Whoever can read `cfm_ssid.json` can switch the guest Wi-Fi and the ports and read the configuration of these
  devices (without the Wi-Fi passwords).

## 7. Notifications from cfm

The network manager reports problems of the MikroTik devices by HTTP POST to a **webhook** of HA: configuration
errors, silent devices, APs without CAPsMAN, failed updates, the license of the manager. Every message comes once
when it occurs and once when it is fine again. HA forwards it, e.g. to the phone.

**Procedure:** you create the automation and give the network admin the URL; the admin enters it in cfm
(`global.rsc` `notify.url`, admin guide 8.9) and sends a test message (`$cfmNotify test=yes`).

1. Choose a random webhook ID (it works like a password), e.g. `cfm-` plus 24 characters from
   `openssl rand -hex 12`.
2. Create the automation (YAML mode or `automations.yaml`); `notify.mobile_app_…` is the service of your companion
   app:

   ```yaml
   - alias: "cfm: network message"
     mode: queued
     triggers:
       - trigger: webhook
         webhook_id: "cfm-<random-id>"
         allowed_methods: [POST]
         local_only: true
     actions:
       - action: notify.mobile_app_<phone>
         data:
           title: "Network {{ trigger.json.site }}"
           message: >-
             {{ '✅ ' if trigger.json.state == 'off' else '⚠️ ' }}{{ trigger.json.text }}
   ```

3. URL for the network admin: `http://<HA address>:8123/api/webhook/cfm-<random-id>`.

**Fields** (`trigger.json`):

| Field | Content |
|---|---|
| `site` | site (e.g. `Home`) |
| `host` | affected device (empty for the test message) |
| `ev` | `apply`, `silent`, `wlan`, `update`, `license`, `ros`, `onboard`, `primary`, `primary-tick` (from the backup manager: primary gone or stuck), `dnsreq` (from a router: a client unblocked a domain by DNS self-service, DN3.2), `port` (from the device with the port: switched, section 8), `test` |
| `state` | `on` = occurred, `off` = fine again or done (for `ros`: all devices have the version, or it is superseded), `once` = one-off (onboarding, test, `dnsreq`); for `port` the new state `normal` or `alt` |
| `msg` | description without site and device, starts with the ID of the message (`cfm-NTF015 …`, admin guide 2.8) |
| `text` | finished text: `<site>: <host> - <msg>` |
| `time` | time of the manager |
| `level` | `error`, `warning` (also every "ok again"), `action` (admin intervention needed: update failed, license, new RouterOS version), `info` (test) |
| `device` | affected device (for the test and a new RouterOS version the manager) |
| `message` | like `text` |
| `key` | pairs `on` and `off`: `<ev>:<host>` (e.g. `apply:ap1`), for `ros` `ros:<version>` |
| `ver` | only for `ros`: the version (e.g. `7.25.1`) |
| `domain`, `client`, `result`, `until` | only for `dnsreq`: unblocked domain, IP of the client, `allowed`/`extended`/`denied`, expiry (Unix time) |
| `port`, `interface` | only for `port`: name of the port from `portSwitch` (e.g. `dock`), interface on the device (e.g. `ether5`); `key` is `port:<device>:<name>`, `level` `info` |

A receiver that evaluates only `level`, `device` and `message` (say `info` only into the log, `action` as a task)
works without changes. Caution: `dnsreq` has `level` `action` and `state` `once` – an `off` never comes; if you turn
it into tasks, close them by hand when done (or create none for `dnsreq`).

**Closing tasks:** if HA turns messages into entries of a to-do list, the `off` with the same `key` closes the open
entry – also for `ros`: when all devices are on the new version, `off` comes with `RouterOS <version>` on all
devices; if a newer version comes first, first `off` for the old one ("superseded by …"), then `on` for the new one.
If a device deliberately stays on an older version, tick off the entry by hand. `todo.update_item` finds an entry by
title or UID: so put the `key` into the title (e.g. `[apply:ap1] …`) or search the entries yourself
(`todo.get_items`, then by the description).

Only important things to the phone, e.g. without "ok again": put the condition `{{ trigger.json.state != 'off' }}`
before the action. Messages `port` (every switch of a port) also go to this webhook; if you do not want them on the
phone: `{{ trigger.json.ev != 'port' }}` (section 8.3 uses them). `local_only: true` allows only calls from the
local network; the manager sends from the LAN.

**Troubleshooting:** if nothing arrives, the manager's log says `cfm-NTF003 Notification not delivered …`
(network path, port 8123, wrong ID). HA answers an unknown webhook ID with `200` as well – a typo in the ID shows
only in that the automation does not trigger (look at the trace of the automation).

## 8. Switch a switchable port (docking station)

A port with `portSwitch` in the hostfile (DP1.4) has two states: **normal** (its profile, e.g. main VLAN untagged
and all others tagged for the admin laptop) and **alt** (e.g. only the guest network for a company laptop). The
scripts `cfm-port-<name>-normal` and `-alt` on the device set the state, then cut the link for 3 s (the device on
the port gets a new address) and report the change to the webhook from section 7. HA starts the scripts over the
RouterOS API of the device – the same read-only user and the same password as for the guest Wi-Fi, only the
address is that of the device with the port (DP1.4.1).

```
Home Assistant ──RouterOS API, TCP 8729──▶ device with the port (e.g. switch at the desk)
  command_line switch                        ├─ script cfm-port-dock-alt     ─┐ set the port
  └─ cfm_port.py (helper script)             ├─ script cfm-port-dock-normal  ─┘
                                             └─ file cfm/port-dock.txt      ◀── state (normal/alt)
               ◀──webhook (section 7)───────── every change, also from the button on the device
```

### 8.1 Values from the network admin

| Value | Example | Meaning |
|---|---|---|
| Host | `192.168.10.30` | MGMT address of the device with the port |
| Name | `dock` | name from `portSwitch`; the scripts are called `cfm-port-dock-normal/-alt` |
| User/password | – | as for the guest Wi-Fi (`cfm_ssid.json`) |

The network admin needs `capsmanApi` in `global.rsc` for this (address of HA in `from`) and the entry `portSwitch`
in the hostfile; after the release the device opens the API for HA (admin guide, field `portSwitch`).

### 8.2 Place the file and test by hand

`tools/home-assistant/cfm_port.py` to `/config/cfm/cfm_port.py` – **next to** `cfm_ssid.py` (it uses its API
client and credentials file `cfm_ssid.json`; without a guest Wi-Fi switch, still place both files and the JSON
file). In the container of HA (section 3.2):

```sh
python3 /config/cfm/cfm_port.py 192.168.10.30 dock state    # → normal
python3 /config/cfm/cfm_port.py 192.168.10.30 dock alt       # no output, exit code 0 after ~4 s
python3 /config/cfm/cfm_port.py 192.168.10.30 dock state    # → alt
python3 /config/cfm/cfm_port.py 192.168.10.30 dock normal
```

| Call | Output (stdout) | Exit code |
|---|---|---|
| `<host> <name> normal` / `alt` | nothing; returns when the device is done (port switched, link cut for 3 s, message, ~4 s) | 0, 1 on error |
| `<host> <name> state` | `normal` or `alt` | 0, 1 on error |

Errors go to stderr with `cfm_port:` (e.g. "Skript cfm-port-dock-alt fehlt", script missing: no `portSwitch` with
this name on the device). Options as for `cfm_ssid.py`: `--config`, `--timeout`.

### 8.3 `configuration.yaml` and automation

```yaml
command_line:
  - switch:
      name: Dock in guest network
      unique_id: cfm_port_dock
      icon: mdi:laptop
      command_on: python3 /config/cfm/cfm_port.py 192.168.10.30 dock alt
      command_off: python3 /config/cfm/cfm_port.py 192.168.10.30 dock normal
      command_state: python3 /config/cfm/cfm_port.py 192.168.10.30 dock state
      value_template: '{{ value == "alt" }}'
      availability: '{{ value in ["normal", "alt"] }}'
      command_timeout: 30
      # rarely: the device reports a change from the button by webhook (automation below)
      scan_interval: 3600
```

The switch is **on** when the port is in the guest network (alt). So that a change at the button shows right away,
query the switch again in the automation from section 7 (or your own with the same webhook ID) when `ev` = `port`:

```yaml
       - if: "{{ trigger.json.ev == 'port' }}"
         then:
           - action: homeassistant.update_entity
             target:
               entity_id: switch.dock_in_guest_network
         else:
           - action: notify.mobile_app_<phone>
             data:
               title: "Network {{ trigger.json.site }}"
               message: >-
                 {{ '✅ ' if trigger.json.state == 'off' else '⚠️ ' }}{{ trigger.json.text }}
```

**Behavior:** every switch cuts the link for 3 s, even if the port is in the desired state already – no automations
that toggle back and forth. The state persists across reboots and releases. In the state alt the port lacks the
MGMT VLAN: an admin laptop at the dock then reaches the devices only over Wi-Fi; HA keeps switching, it talks to the
device over the network, not over the port.

## 9. State of the devices (fleet state)

The messages from section 7 come only on a change. The current state – which devices are silent, which have not
applied a release yet, where an update is pending – the primary manager writes as JSON into the script
`cfm-fleet` (source only, never executed) as soon as something about it changes. HA reads it over the RouterOS API
of the managers, with the same read-only user as for the guest Wi-Fi (cfm creates it on the managers, too).

```
Home Assistant ──RouterOS API, TCP 8729──▶ primary manager (and backup manager)
  command_line sensor                        └─ script cfm-fleet (manager tick, only on change)
  └─ cfm_fleet.py (helper script)
```

### 9.1 Values from the network admin

| Value | Example | Meaning |
|---|---|---|
| Managers | `192.168.10.2,192.168.10.3` | MGMT addresses of the managers, primary first (like `managers` in `global.rsc`) |
| User/password | – | as for the guest Wi-Fi (`cfm_ssid.json`) |

There is no shared address of the managers. `cfm_fleet.py` asks all of them and takes the newest state. Only the
primary writes it: if the primary fails, the sensor is unavailable (the failure itself comes as the message
`primary` from the backup, section 7); after moving to a new primary, that one writes it.

### 9.2 Place the file and test by hand

`tools/home-assistant/cfm_fleet.py` to `/config/cfm/cfm_fleet.py` – **next to** `cfm_ssid.py` and `cfm_ssid.json`
(as in 8.2). The manager addresses are in the call or as `"managers": ["192.168.10.2", "192.168.10.3"]` in
`cfm_ssid.json`. In the container of HA:

```sh
python3 /config/cfm/cfm_fleet.py 192.168.10.2,192.168.10.3
```

Output, one line of JSON (wrapped here):

```json
{"count": 1, "updated": "2026-11-26T01:10:00+00:00", "manager": "cm1", "source": "192.168.10.2",
 "devices": {"ap1": {"silent": true, "since": "2026-11-26T00:31:00+00:00", "ring": 1, "intended": 42, "live": 42,
                     "apply": "ok", "ros": "7.25.2"},
             "cm1": {"silent": false, "ring": 2, "intended": 42, "live": 42, "apply": "ok", "ros": "7.25.2",
                     "rosNew": "7.25.3", "license": "ok"}},
 "messages": [{"key": "silent:ap1", "text": "cfm-NTF013 silent: no status", "since": "2026-11-26T00:31:00+00:00"}]}
```

Top level: `count` = number of open messages, `updated` = time of the state, `manager` = name of the writing
manager, `source` = address it was read from, `devices` = devices, `messages` = open messages.

| Field per device | Meaning |
|---|---|
| `silent`, `since` | no status for `notify.stale` (default 30 min); `since` = last status, only when `silent` |
| `ring`, `intended`, `live` | ring of the device, release version of its ring (intended) and the applied one (live) |
| `apply` | `ok` or the error of the last apply (as in `$cfmStatus`) |
| `ros`, `rosNew` | RouterOS version; `rosNew` only if there is a newer one (the manager asks once a day, only with `notify.url`) |
| `update` | state of a scheduled or failed RouterOS update (`$cfmUpgrade`), otherwise the field is missing |
| `license` | only for the manager as CHR: `ok` or the warning about the license |

`messages` are the same states as the messages from section 7 (`key` as there), also without a webhook set up.
The keys are English (DG1.7.2). Times are the manager's clock, in UTC. Errors go to stderr with `cfm_fleet:` (e.g. "kein
Skript cfm-fleet", no script: manager state without TODO 99 or backup manager). Options: `--config`, `--timeout`.

### 9.3 `configuration.yaml`

```yaml
command_line:
  - sensor:
      name: cfm network
      unique_id: cfm_fleet
      icon: mdi:lan
      command: python3 /config/cfm/cfm_fleet.py 192.168.10.2,192.168.10.3
      value_template: '{{ value_json.count }}'
      json_attributes:
        - updated
        - manager
        - devices
        - messages
      command_timeout: 30
      scan_interval: 300
```

The state is the number of open messages (0 = everything fine), devices and messages are attributes. A markdown
card shows them:

```yaml
type: markdown
content: >-
  {% set g = state_attr('sensor.cfm_network', 'devices') or {} %}
  {% for n, d in g.items() | sort %}
  {{ '🔴' if d.silent else ('🟠' if d.apply != 'ok' or d.live != d.intended else '🟢') }}
  **{{ n }}** v{{ d.live }}{{ ' (intended v' ~ d.intended ~ ')' if d.live != d.intended }} · {{ d.ros }}
  {{- ' → ' ~ d.rosNew if d.rosNew }}{{ ' · ' ~ d.apply if d.apply != 'ok' }}
  {% endfor %}
  {% for m in state_attr('sensor.cfm_network', 'messages') or [] %}
  ⚠️ {{ m.text }} ({{ as_datetime(m.since) | as_local }})
  {% endfor %}
```

If a device needs its own entity (history, automation), a template sensor derives it:

```yaml
template:
  - binary_sensor:
      - name: ap1 reachable
        unique_id: cfm_ap1_reachable
        device_class: connectivity
        state: "{{ not (state_attr('sensor.cfm_network', 'devices') or {}).get('ap1', {}).get('silent', true) }}"
```

**Behavior:** the manager writes the file only when something changes. So `updated` is the time of the last change,
not of the last check. A query interval of 5 minutes is enough; every query logs in to the manager and out again
(two lines in the log). New devices appear without changing the YAML.
