# Quick start: your first managed MikroTik fleet in about an hour

*[Deutsch](../de/QUICKSTART.md)*

This guide takes the shortest path from nothing to a manager and the first devices managed by cfm. Everything else,
including the reasons behind each step, is in the [admin guide](admin-guide.md).

> **Status 0.9.x:** cfm runs day to day at two sites with 14 devices, but it is not 1.0 yet. Try it with spare
> devices or a CHR in a VM first, not on your production network.

## What you need

* **Devices with RouterOS 7.22 or later.** One of them becomes the **manager**, e.g. an RB5009, hAP ax³, CRS3xx or a
  CHR in a VM. Small devices such as the hEX or CRS328 work fine as managed devices.
* APs need the new `wifi` stack (ax/be). The legacy `wireless` stack is not supported.
* **A Linux or macOS machine** (on Windows: WSL) with bash, `ssh`/`sftp` and a browser. Python 3 helps but is not
  required. The MikroTiks themselves run nothing but RouterOS, no containers.
* **cfm itself:** unpack the [release archive](https://github.com/langausd/mikrotik-fleetmanager/releases) for your
  language (`cfm-<version>-en.tar.gz`) or clone the repository with Git.

## 1. Plan briefly (10 minutes)

Write down:

* The **MGMT VLAN** and its network (e.g. VLAN 10, `192.168.10.0/24`). Manager and devices talk over it.
* The **client networks** (e.g. LAN, guests, IoT) with their VLAN IDs.
* **What each device does:** router, switch, AP, manager. Roles can be combined, e.g. a router that is also the
  manager.
* **Where you administer from.** After the first apply, all devices accept SSH and Winbox only from the MGMT network
  and through the ways you choose in the wizard. If your PC cannot do VLAN tagging, pick one of them or you lock
  yourself out:
  * **Management port** on the manager: one port carries the MGMT VLAN untagged, the PC plugs in there with a fixed
    address (e.g. `192.168.10.240/24`, there is no DHCP in the MGMT VLAN). Easiest for a start.
  * **From the LAN:** only your PC's address (set fixed) or, more conveniently, the whole LAN.
  * **WireGuard** additionally for remote access; set it up after onboarding, the plan lists the steps.

VLAN 88 (`192.168.88.0/24`) is reserved for adopting new devices. Do not use it for anything else.

## 2. Describe the site in the wizard (20 minutes)

Open `tools/wizard/site-wizard.html` in your browser. It works offline and nothing leaves your machine.

**Fastest:** the **quick start** on the start page. Pick the layout (one router that is also the manager, or a switch
as manager with the router behind it), the number of APs, your admin user and the Wi-Fi name, optionally guest Wi-Fi
and an IoT network. The wizard proposes devices, addresses, ports and networks and jumps to "Check and download",
which says in words what will be created. You can adjust everything afterwards in the steps below.

At the top right you switch between **Simple** (only what is needed, roles as a choice, the wizard proposes addresses
and free ports itself) and **All options**. Open points are listed at the top of each step, and the affected field
has a red outline.

1. **Start:** site name, language and "Build from scratch" (for running devices: "Running device fleet" with `/export` files).
2. **Network:** MGMT VLAN, gateway, your admin user, `mgmtExtra`, the client VLANs.
3. **Devices:** per device name, role, model, serial number and what it connects to (uplink port, peer, port there).
4. **Wi-Fi:** country and SSIDs with their VLAN.
5. **Check and download:** fix any errors, then "Download site as ZIP".

Unpack the ZIP in the cfm root directory. You get `site-<name>/` with all data and an **`ONBOARDING.md`**: from now
on that is your roadmap, with the commands for exactly your devices in the right order. Steps 3 to 5 here only
summarise it.

## 3. Set up the manager (15 minutes)

1. Make the manager reachable with an SSH key (`/user ssh-keys import`), as the upload script cannot ask for a
   password. In factory state you reach it at `192.168.88.1`. After the bootstrap it only talks via the MGMT VLAN:
   tagged on its uplink, or untagged on the management port if you chose one in the wizard.
2. Upload the data:
   ```bash
   tools/upload-seed.sh admin@<manager-ip> --overlay site-<name> --seed-inventory --bootstrap
   ```
3. In the manager's terminal:
   ```
   /import bootstrap-manager.rsc
   ```
   The device resets to an empty config, reboots and then sets itself up. The SSH session drops. After a few
   minutes the log shows `cfm-BST025` (primary manager ready; `/log print where message~"^cfm-"`). It is then
   reachable at its MGMT address.

## 4. Set passwords (5 minutes)

In the manager's terminal run `/system script run cfm-mgr` first, then:

```
$cfmSecret key=user.<your-user> value="…"
$cfmSecret key=psk.<ssid> value="…"
$cfmSecret key=vaultpw value="…"
```

The exact keys are listed in your `ONBOARDING.md`. Keep `vaultpw` safe; without it the password backup is useless.

## 5. Adopt devices (5 to 15 minutes each, mostly hands-off)

Order: router, then switches on the way out, then APs. For a new device in factory state:

```
$cfmRegister name=sw1 serial=<serial-number> role=switch ring=1 ip=192.168.10.21 pw="<password-from-sticker>"
$cfmOnboard sw=<upstream-switch> port=<port> name=sw1
```

Plug in, power on, done. The manager checks the serial number, updates RouterOS if needed, configures the device and
switches the port back. `$cfmOnboardStatus` shows the progress, `$cfmStatus` the state of all devices.

Tip: don't type the serial number, scan the Data Matrix code on the sticker with your phone.

## 6. Your first change

From now on you change the configuration in one place and cfm distributes it:

1. Open `tools/editor/install.html` once and drag the "cfm" button to your bookmarks bar.
2. Open the manager's WebFig, click "cfm", log in, choose "cfm-Editor".
3. E.g. add a VLAN in `vlans.rsc`, save, "Dry run" shows what changes, "Release (ring 0)" rolls it out.

A release goes to ring 0 first and to the other rings later. Before every apply each device backs up its config, and
a watchdog rolls back if the manager is unreachable afterwards.

## If something goes wrong

* `$cfmStatus` shows which device is on which version and whether an apply failed.
* Every device's log names errors with an ID such as `cfm-BST023`, explained in the [message catalogue](messages.md).
* Common problems and fixes: [admin guide, troubleshooting](admin-guide.md#15-troubleshooting).
* Try it without hardware: the [CHR test lab](../../tools/chr-lab/README.md) builds a small fleet in QEMU.

## Feedback

What worked, where did you get stuck? The short [survey](SURVEY.md) or an
[issue](https://github.com/langausd/mikrotik-fleetmanager/issues) helps most.
