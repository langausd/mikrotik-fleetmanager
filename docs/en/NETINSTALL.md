# Netinstall station and branding package – plan (DO1.8, DT3.3, TODO 79)

*Deutsch: [../de/NETINSTALL.md](../de/NETINSTALL.md)*

State 2026-11-11, decided by the user in the round of questions for the night to 11.11. *2026-12-09 (plan 1.0):*
`tools/branding/build.py` puts the package together, ready to build (stub with key, login page with "cfm" button, logo,
instructions per field; tests also in the browser). *2026-12-18:* O3 decided (variant A2, DO1.8.1 in DECISIONS) and
implemented on the manager side. Open: building in the Branding Maker and everything on hardware. Files are in [`tools/branding/`](../../tools/branding/README.md). Background: [TODO.md](../de/TODO.md)
"Onboarding: further ways", [DECISIONS.md](../de/DECISIONS.md) DO1.1 (push into the factory config), DO1.8, DT3.3;
both German.

## 1. Goal

1. **Reset-proof onboarding:** a device that was reset (reset button, `reset-configuration`, reinstallation) ends up
   by itself in a state in which the manager takes it over without the sticker password.
2. **Zero-touch reinstallation:** a new or messed-up device is reinstalled at the onboarding port via Netinstall with a
   fixed RouterOS version including packages and branding – without a PC.
3. **cfm in the GUI:** editor, monitor and DNS self-service can be reached on every device via the WebFig login page,
   without bookmarks (DT3.3).

## 2. Building blocks

### 2.1 Branding package (`.dpk`, one package for all sites)

Built in the mikrotik.com account ("Branding maker"); according to the MikroTik documentation installable for every
RouterOS version and architecture (to check: one package per architecture is **not** needed – open question O1).
Content:

| Part | File in the prototype | Purpose |
|---|---|---|
| Router name `cfm` | – | platform name/identity until onboarding (the stub sets `cfm-new`) |
| Default configuration | `cfm-stub.rsc` | the **cfm stub**: runs after every reset (section 2.2) |
| CAPs mode script | `caps-mode.rsc` (generated from `cfm-stub.rsc`) | the same stub if the reset button puts the device into CAP mode (PoE devices, DO1.6) |
| WebFig login page | `webfig/index2.html`, `webfig/cfm.js`, `webfig/cfm.css` | login plus button "cfm" (section 2.4) |
| Skin | `skins/cfm-dns.json` (not created yet) | WebFig skin for the group `cfm-dns` (only logout and the REST login needed) |
| Logo, ASCII logo, manual URL | `logo/cfm-logo.png`, `logo/ascii-logo.txt` | `mikrotik_logo.png` → cfm logo, console banner, link to the admin guide |
| Options | – | "Hide Default configuration prompt", "Hide default caps-mode-script" (7.15+), "Do not run script on install" **off** (the stub should run right away) – *probably wrong for existing devices, see O8* |

Read the terms of use of the Branding Maker before the first build (O2).

### 2.2 The cfm stub (default config after every reset)

Minimal and in under 2 minutes (limit of RouterOS):

* Identity `cfm-new`, all Ethernet ports in one bridge (like the factory config), **DHCP client** on the bridge
  (onboarding VLAN 88 assigns `.100–.199`, DO1.4) and additionally the fixed factory address `192.168.88.1/24`, so
  that the manager finds the device both ways (DO1.6).
* **Onboarding key pair:** public key for `admin` via `/user/ssh-keys/import`; the factory password
  (`$defconfPassword`) stays but is no longer needed. No fixed password in the package.
* Services: SSH on, everything else off; no firewall (the onboarding VLAN is isolated, DO1.4).
* No Wi-Fi, no CAPsMAN – the device-specific bootstrap (stage 2, DO1.5) clears everything anyway
  (`reset-configuration no-defaults=yes` skips the branding default config, `run-after-reset` runs the bootstrap; a
  later press of the reset button runs the stub again – exactly the desired circle).

**Whose key?** Today the manager addresses factory devices via SFTP with `admin` + sticker password
(`mgr-onboard.rsc`, `/tool/fetch sftp://…`). With a key only `ssh-exec` works, and that uses the private key of the
executing user (`cfm`) – a separate one per manager. For **one** generic package all managers must have the same key.
Ways (question O3, **decided 2026-12-18: A2**):

* **A2 (chosen, DO1.8.1):** a separate local user `cfm-onb` on each manager is the only one with the private onboarding
  key (vault `onboard.key`). Stages 1 and 2 run via `ssh-exec` as `cfm-onb` to the manager's own MGMT IP, from there
  via SFTP as `admin` without a password. The `cfm` keys stay separate per manager; no change to bootstrap, rekey or
  `$cfmTrust`. Setup:

  ```bash
  openssl genpkey -algorithm ed25519 -out onboard.key      # private: keep it safe
  ssh-keygen -y -f onboard.key > onboard.pub               # public: build.py --key onboard.pub
  sed -n 2p onboard.key                                    # the base64 line for the vault
  ```

  On each manager `$cfmSecret key=onboard.key value="<base64 line>"`, then apply the manager (`$cfmRelease` or
  `$cfmPush host=<manager> force=yes`): the role creates `cfm-onb`. `$cfmOnbKey` checks the way (returns the own MGMT
  IP or `err: …`); every onboarding session sets up the keys of `cfm-onb` again.
* **A1 (rejected):** one shared manager key pair for `ssh-exec` at all sites: `$cfmSecret
  key=onboard.key value=<private key>` in the vault, the bootstrap of the manager imports it for `cfm` instead of
  generating its own (existing managers: `$cfmTrust` distributes the new public key to the devices, then import). The
  public part is in the stub. One key for all sites, but only one package.
* **B:** the package contains the public keys of **all** managers (list in the stub). Every new manager = new package
  on all devices.

Manager side (TODO 79): stage 1 of the push (`onboard-probe.rsc`) runs with the key (A2: SFTP via `cfm-onb`); only if
that fails,
as before via SFTP with the sticker password (existing devices without branding). `$cfmRegister` without `pw=` thus
becomes the normal case.

### 2.3 Netinstall station: container on a MikroTik

Chosen: **container on the backup manager of a site**, which already has a memory card installed and runs a container
(Companion Satellite) – that must not be affected; later possibly a move to the VRRP master. Second site: open, for now
the same container on the CRS418 (ARM64, needs USB storage) or the laptop.

Tool: [tikoci/netinstall](https://github.com/tikoci/netinstall) (CC0): OCI image `ammo74/netinstall` (arm64, arm,
amd64), runs `netinstall-cli` via QEMU emulation, downloads packages from MikroTik itself (`ARCH`, `PKGS`, `CHANNEL`
or `VER`), `make service` = endless loop, `tools/container-manager.sh` sets up VETH, bridge port and container via
REST (RouterOS ≥ 7.20).

Setup on the backup manager:

* `container.npk`, `/system/device-mode` with `container=yes` (reboot with a button press – on site), storage location
  `disk1/netinstall` (memory card, **not** the directory of the Companion container).
* Own VETH `veth-netinstall` **without IP** as a bridge port with `pvid=88` (onboarding VLAN, untagged) – Netinstall
  works on layer 2 (BOOTP/TFTP). The container itself sets a link-local address on the interface
  (`netinstall-cli -i`). cfm hostfile: port profile `access:88` for the VETH? The bridge port of the VETH is an object
  without a cfm tag (audit) – either mark it as `cfm-override` or a hostfile key `container` (TODO 79, O4). The
  Companion VETH stays as it is.
* Environment (`/container/envs list=NETINSTALL`): `ARCH="arm64 arm"` (hAP ax², hAP be³, CRS418 = arm64; hAP ac² =
  arm), `PKGS="wifi-qcom wifi-qcom-ac"` (tikoci loads per architecture what exists), `VER=7.25.1` (fixed version like
  the fleet, `rosMin`), `OPTS="-b -r"` → **`-r` is wrong for us:** we want the branding default config, so
  `OPTS="-r"` without `-b` (`-b` = remove branding), and the `.dpk` is in the package directory (Netinstall installs
  all packages there; check whether tikoci takes foreign files in the download directory along – O5).
  Leave `MODESCRIPT` empty (device-mode stays default; only the manager needs containers).
* Packages offline: fill the download directory of the container from the cache of `tools/upgrade-mirror.py`
  (`~/.cache/cfm-upgrade-mirror/routeros/<ver>/`), then the container needs no internet (the onboarding VLAN reaches
  only the MikroTik servers, DO1.4 – that would also be enough for the download by the container if its VETH had an
  address; without an address: fill it beforehand).
* Operation: start the container only when needed (`/container/start`), otherwise stopped – a running Netinstall
  server reinstalls **every** device in etherboot in VLAN 88. Manager commands (TODO 79):
  `$cfmNetinstall start|stop|status` (via `ssh-exec` on the container host), message `ev=netinstall` to `notify.url`.
* Trigger on the device: hold the reset button while powering on (etherboot), or for a running cfm device
  `$cfmReinstall host=<n>` (TODO 79): `/system/routerboard/settings/set boot-device=try-ethernet-once-then-nand` and
  reboot – the device fetches the installation and boots from NAND again afterwards. Restrict to exactly one device
  with `--mac`/`CLIENTIP` if several are attached to the VLAN.

Sequence afterwards: Netinstall installs RouterOS + packages + `.dpk` → reboot → stub runs (default config) → DHCP in
VLAN 88 → onboarding tick finds the lease → stage 1 via key → stage 2 (device-specific bootstrap) → `$cfmEnroll` →
apply. For the registration, serial number + name as before (`$cfmRegister` without `pw=`).

### 2.4 cfm on the WebFig login page (DT3.3)

The branding login page is the only place where RouterOS serves its own JavaScript under the address of the device
(`index2.html`, `assets/script.js` – mandatory elements `<form id="login">`, `<input id="name">`,
`<input id="password">`, `<div id="error">`; further JS/CSS files allowed, same path as the index file).

Prototype `tools/branding/webfig/`: MikroTik's `index2.html`/`script.js` stay (login as usual), plus `cfm.js` and
`cfm.css` with a button "cfm": form data via XHR to `/rest/system/identity` (like the loader bookmark, DT3.1.1), marker
`cfmRestOk`, then load and start `web/cfm-*.js` from `cfm/dl/web/` or `cfm/work/web/` via `POST /rest/file/get` – the
same logic as `tools/editor/cfm-loader.js` (DT3.2), only without a bookmark. The page stays the login page (no WebFig
behind it); editor, monitor and DNS render their own UI in it. For the DNS self-service: clients open
`http://<gateway>/`, click "cfm", log in as `dns` – done.

Limits: after a framework update the code keeps coming via the release (`web/`), the login page does not change. The
bookmarks stay as a fallback (devices without branding). HTTPS only with TODO 25.

### 2.5 Skin for `cfm-dns`

WebFig skin (JSON from WebFig's "Design Skin") that shows the user of the DNS self-service only logout. Assignment by
the role `router`: `/user/group set cfm-dns skin=cfm-dns` as soon as `skins/cfm-dns.json` is on the device (branding
puts skins under `skins/`). Without the skin the user lands in an almost empty WebFig – convenience only.

## 3. Order of implementation (TODO 79)

1. ~~**Decide the key question O3**~~ (A2, 2026-12-18), manager: `onboard.key` in the vault, user `cfm-onb`, stage 1
   with the key and fallback to the password. Lab: `e2e-onboard.sh fresh key` (factory device with the key for `admin`
   as in the stub and an unknown password).
2. **Build the branding package** (prototype files, logo), onto a spare device (hAP ax², `reset-configuration` → does
   the stub run?, reset button → does the stub run?, CAP mode → stub?; installation onto the device with a running cfm
   config, O8), check the login page in the browser (Firefox/Chrome, password manager). Findings go to
   ROUTEROS-QUIRKS.md.
3. **Onboarding via the stub** on hardware: device with package, reset, `$cfmOnboard` – without the sticker password.
4. **Netinstall container** on the backup manager: device-mode, VETH in VLAN 88, packages from the mirror cache, plus
   the `.dpk`, test installation of the spare device via reset button/etherboot; then `$cfmNetinstall`/`$cfmReinstall`.
5. **Rollout:** package onto the existing devices (upload + reboot per device, via a way similar to `$cfmUpgrade` or
   by hand, O6; only once O8 is clarified), skin assignment in the role, docs (admin guide 7.1, README onboarding,
   DO1.8/DT3.3 to "implemented").

## 4. Open questions

* **O1** One `.dpk` for all architectures? (Documentation: "can be installed in any RouterOS version", architecture
  not mentioned.)
* **O2** Terms of use of the Branding Maker (account, redistribution).
* ~~**O3** Onboarding key: shared manager key pair (A) or list of the manager keys in the package (B)?~~ Decided
  2026-12-18: A2, separate user `cfm-onb` (DO1.8.1).
* **O4** Represent the VETH of the Netinstall container in the hostfile (key `container`?) or as `cfm-override`.
* **O5** Does tikoci/netinstall take a `.dpk` in the download directory along, and how does it run without `-b`?
* **O6** Distribution of the package to existing devices: upload + reboot per device in the maintenance window
  (proposal: extend `$cfmUpgrade` by `dpk=`).
* **O7** Does the login page with `cfm.js` run in all browsers the site uses (password managers fill the form, the
  button reads it)?
* **O8** What exactly does "Do not run script on install" do (question of the user 2026-11-16: bring the package onto
  devices in cfm operation afterwards)? If installing the `.dpk` with the option **off** runs the default config, an
  existing device would fall back to the stub during the rollout (step 5) – identity `cfm-new`, all ports in one
  bridge, DHCP – and would be out of cfm operation; the watchdog does not catch that (no apply). Proposal: option
  **on**. Netinstall with `-r` and the reset button apply the default config anyway, so one package would be enough
  for new and existing devices. Clarify on the spare device (step 2) with a running cfm config **before** a `.dpk`
  goes onto a production device: installation with the option on or off (config unchanged afterwards?), then reset
  button and `reset-configuration` (does the stub run?), Netinstall with `-r` (does the stub run?). Also: does the
  package stay installed during a RouterOS update via `$cfmUpgrade`?
* **O9** Reset device with `cfm/rescue.rsc` (script from the emergency kit, DM3.5, TODO 138): should the stub run it? Then
  the device has its ports, VLANs and management address again after the reset, and a central switch keeps the network
  connected. A reset that is meant to move a device to another place speaks against it: it would come up with the old
  address and not get into onboarding. A possible distinction: the reset button runs the script, a reset into CAP mode
  or after deleting the file leads to onboarding. Check on hardware first whether the files survive a reset by button.
