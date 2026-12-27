# Test status

*Deutsch: [../de/TEST-STATUS.md](../de/TEST-STATUS.md)*

What is tested in the CHR lab and on real hardware and what is still open on hardware (as of 2026-12-25). This
English version contains the overview, the devices and the open items; the detailed history of the lab and hardware
runs is in German only ([TEST-STATUS.md](../de/TEST-STATUS.md)). How the lab tests run:
[admin guide chapter 15](admin-guide.md#15-test-lab) and [tools/chr-lab/README.md](../../tools/chr-lab/README.md).
Numbers like DW1.5 refer to [DECISIONS.md](../de/DECISIONS.md), numbers like "TODO 58" to [TODO.md](../de/TODO.md)
(both German), quirks of RouterOS are in [ROUTEROS-QUIRKS.md](ROUTEROS-QUIRKS.md).

New results go into the German version: a lab run under "Läufe je RouterOS-Version", a hardware result with its date
under "Bestanden", what is still missing under "Offen auf Hardware" – and the last one here as well.

## Overview

* **Lab:** all tests run without errors with RouterOS 7.25.2 and 7.25.3, in German and English, most recently on 2026-12-27
  for 1.0 (full test 749 checks, VRRP 255, MLAG 78, adoption 31 to 46 per variant, wizard 24) and
  1.0.1 (full test 753, VRRP 261, the rest as for 1.0). Radio parts cannot be tested on CHR. All earlier runs, also with 7.24.x and 7.26beta1, are listed in
  the German version.
* **Hardware:** cfm runs at two sites with 14 devices, all with RouterOS 7.25.2 (second site since 2026-11-28, first
  since 2026-12-01); at the second site four devices have been routing all VLANs via VRRP behind a Fritz!Box since
  17.10. The bugs found are fixed ([DONE.md](../de/DONE.md#behobene-fehler)) or listed in
  [TODO.md](../de/TODO.md#bekannte-fehler) under "Bekannte Fehler" (known bugs).
* **Not yet on hardware:** promotion and rekey with the backup manager (mirror and failure message passed on
  2026-11-08), onboarding against factory configs of routers and CRS switches, `txPower`/band off per AP (DW3.7),
  LACP bonds, MLAG and isolated VLANs on switches (DP2.1, DP2.2, DP3.1), plus single questions under
  [open on hardware](#open-on-hardware). Plan a pilot operation with a test device for every further device type. New
  since 2026-11-05: `$cfmSniff mirror=` (DU2.3.1), packages on the backup (TODO 7); the switchable port (DP1.4) only on
  a hAP be³ Media, not on a CRS.

## Lab (CHR)

### What the tests cover

German only: [Was die Tests abdecken](../de/TEST-STATUS.md#was-die-tests-abdecken); the tests themselves are described
in [tools/chr-lab/README.md](../../tools/chr-lab/README.md).

### Runs per RouterOS version

German only: [Läufe je RouterOS-Version](../de/TEST-STATUS.md#läufe-je-routeros-version).

## Hardware

### Devices and sites

* **First site (pilot from 2026-09-17):** a CRS418 as router, primary manager and CAPsMAN with its own radios, two
  hAP ax² as APs (since 2026-11-25 a third one, taken over via onboarding) – main, legacy, guest and test SSID, guest
  VLAN with bandwidth limit, WireGuard.
* **Second site (from 2026-09-20/26):** ten devices – the manager as CHR in a VM (PVE, one card per VLAN; this brought
  DP1.2, the name check in the bootstrap, the host key type after a reset and the protection of the inventory), a
  CRS328 as core switch (taken over without a reset, DO2.1), a CRS310 as switch of the servers, a hAP be³ as CAPsMAN
  with its own radios, APs (hAP be³, hAP ax³, cAP ax) with local fallback, hEX and L009 as switches. Since 17.10. four
  devices (hAP be³, CHR, CRS310, CRS328) route all VLANs via VRRP behind a Fritz!Box as internet gateway, with DHCP,
  fixed leases, DNS names, DNS resolver and WireGuard access; LibreNMS and Graylog read along.
* RouterOS: all devices 7.25.2 – at the second site since 2026-11-28, at the first since 2026-12-01 (the third AP
  already came with 7.25.2 out of the onboarding); before that since 7.23.1.

### Runs with RouterOS 7.25

German only: [Läufe mit RouterOS 7.25](../de/TEST-STATUS.md#läufe-mit-routeros-725).

### Passed

German only: [Bestanden](../de/TEST-STATUS.md#bestanden).

## Open on hardware

* **Review for 1.0** (2026-12-25). With the first update of a site from 0.9.2 to 1.0:
  * **Upload:** `tools/upload-seed.sh` runs through. If a ring is still on a version before 0.9.2, it stops.
  * **RAM disk** (DG4.7.1): after the first apply, devices without `flash/` (RB5009, CHR, hAP, cAP) have `cfm-ram` under
    `/disk`, the log shows `cfm-APL077` once. No RAM disk on hEX and CRS328. After a reboot of a device it comes back
    empty, `$cfmStatus` stays `ok`.
  * **Flash** (DG4.7.1): read `write-sect-since-reboot` from `/system/resource/print` on an AP and on the manager twice,
    a day apart, without a release. Expected: only a few sectors.
  * **Duration** (DG4.8): `$cfmPerf` before and after the update. Imports took up to 27 s so far (CRS328), about half is
    expected.
  * **Reapply** (DG2.3.2): the day after, `cfm-APL081` in the log of the devices, `pre.backup` keeps its date. Devices with
    a `post.rsc` still apply.
  * **Mirror** (DM3.4): on the backup manager no new files under `cfm/` after a tick without changes.
  * **Network map** (DU1.1): move a cable, `cfm-NET014` comes with one of the next ticks.
  * **`cfm-lease`** (DS3.7): the timer on the Proxmox host still adds leases. Started by another user, `cfm-MGR071` comes.
  * **Device users** (DS2.5.2): if devices have been removed before, `cfm-ONB140` in the log of both managers after two
    ticks, the users of all other devices stay.
  * **Key guard** (DS2.6): `$cfmHostKeySave` on the primary, afterwards all users are enabled again (`/user/print where
    disabled`), `$cfmStatus` stays `ok`, Home Assistant reconnects.
  * **Signer** (DS3.6.2): new script on the Linux host, one run without `TCS017`.
* **Emergency kit** (DM3.5, 2026-12-26, lab `e2e.sh` 20): not yet used on a real device. Procedure: a device you can spare with a
  serial console, download `pre.backup` first, `/system/reset-configuration no-defaults=yes skip-backup=yes`. Check: are the files
  still there? `/import …/rescue.rsc`, then pasted with 100 ms per line (do characters get lost?), ports and VLANs as
  before, commands from the manager. Also a reset by button (do the files survive? TODO 138).
* **Checking SSH host keys** (DS1.5.1, TODO 126, 2026-12-17, lab `e2e.sh` 14t, `e2e-onboard.sh pin`) – passed on 2026-12-26
  at the second site (1.0.0-rc2, 11 devices, 7.25.2): release ring by ring, push, secret push, the managers' host keys in the
  vault, `$cfmRekey host=<ap> sftp=yes`; a device refuses a key it does not know. TODO 136 was found on the way. Open:
  adopting with `pin`, first site. Procedure: first at the
  second site `"sshHostKeys"="pin"`, `$cfmCheck` (no `cfm-CHK241`), release ring by ring. Expected: `cfm-SYS030` on the
  manager, `/ip/ssh/known-hosts` with `cfm:kh:m` (managers) on every device and `cfm:kh:d` (devices) on the manager,
  `$cfmStatus` all `ok`, `$cfmPush`/`$cfmSecretPush` work. Then `$cfmHostKeySave` (vault), an onboarding or
  `$cfmEnroll` of an existing device, `$cfmRekey host=<ap> sftp=yes`. Back: delete the key, release.
* **Home Assistant over api-ssl** (DU2.1.1, TODO 127, 2026-12-17, lab `e2e.sh`, `cfm_ssid-test.py`) – passed on 2026-12-26 at the
  second site with certificates from `tls`: integration, guest Wi-Fi and dock port over 8729, the scripts also check the name,
  then `"plain"` removed and 8728 closed, Home Assistant without an outage. Open: self-signed `cfm-api` with a fingerprint.
  Procedure for that: at a site with
  `capsmanApi` first `"ssl"="yes";"plain"="yes"`. Expected: `cfm-SYS023` with the fingerprint on the CAPsMAN, the
  managers and devices with `portSwitch` (under 5 s on a hEX), 8728 and 8729 open. Then `cfm_ssid.json` to
  `"ssl": true` with `"fingerprint"` (per host), the HA integration "Mikrotik Router" to 8729 with SSL without
  verification; switch or read guest Wi-Fi, port and fleet state. Finally drop `"plain"`: 8728 closed, `$cfmCheck`
  without `cfm-CHK246`.
* **DNS self-service, rest** (DN3.2.1, TODO 69): passed on 2026-12-24 at the second site (four routers with VRRP:
  certificates with both names, login via https, unblock on all routers without a false `cfm-XDQ010`, temporary unblock
  still active after a VRRP switch and back). Lab only: the router requests a missing `cfm:dnsui` itself
  (`cfm-XDN003`). Still open: https with a single router at the first site (passed in the lab, `e2e.sh` 14n). Does
  not block 0.9.2 (user, 2026-12-24).
* **Energy of other radio networks** (DW3.5.1, TODO 51, 2026-12-20, tool tests): `tools/rf-others.py` with real data
  (Zigbee2MQTT `configuration.yaml`/`bridge/info`, ZHA diagnostics, `ot-ctl`), values into `wifi.rsc` `others`; check
  the UI details in Admin Guide 9.5 on the way (where Home Assistant shows the values, unverified).
  *2026-12-24:* Zigbee2MQTT (2.1.3, second site, not connected to Home Assistant): `bridge/info` read, the channel
  matches `wifi.rsc`. `ot-ctl scan energy` on the Thread radio of a hAP be³ Media (7.25.2, image
  `openthread/border-router` as a container by hand, no Thread network): 16 channels, the four runs alike except for
  single peaks, `--ot` reads them correctly; loud are the channels around its own Wi-Fi (2437 MHz, up to −19 dBm). Still
  open: ZHA diagnostics, the `configuration.yaml` itself, the app `otbr` and the channel proposal with real values. Does
  not block 0.9.2 (user, 2026-12-24).
* **Output from the 0.9.0 checklist** (TODO 111, DR2.5.2, 2026-12-08, lab `e2e.sh`, `e2e-vrrp.sh`):
  * `$cfmPlan` on a router with a warning from the dry run: one prefix "Warning: ", umlauts, no duplicate of
    `$cfmCheck`.
  * `$cfmChannels` shows a radio without a channel as "off".
* **IPv6 basics** (DR5.1, 2026-12-03, lab `e2e.sh` 14r): on the router of a site with DHCPv6-PD from the Fritz!Box
  (prefix arrives, one /64 per VLAN, default route via the DHCPv6 client), ULA and a VLAN with `"ipv6"="yes"`: clients
  (Windows, Android, iOS, Linux) get an address via SLAAC and the ULA of the router as DNS server, reach the internet
  via IPv6, nothing gets in from the internet (`fw6r`), a zone with only permit lists reaches nothing via IPv6. Then at
  the second site with VRRP: only `routerId` 1 does IPv6.
* **Channel scan with DFS** (DW3.9.3, 2026-12-01, lab green; needs a framework upload, the pools in `wifi.rsc` only
  with a release): `$cfmWifiScan band=5` at a site with DFS APs. Expected: order first without DFS, then DFS; after
  every DFS AP "waiting for the end of the CAC" and "transmitting again after ~60–70 s"; every AP hears the DFS APs
  that scanned before it. To clarify: does the CAPsMAN's own radio on DFS (5500) report networks after the CAC has
  been waited out, or does an own radio on DFS never return anything when scanning? With 0 networks expected: the
  "note" with the neighbors. Then the proposal with the pool 36–64/100–112: does "wide" use the block 52–64?
* **Leases from outside** (DN1.3, 2026-11-26, lab `e2e.sh` 14p): `lease.from` = PVE host, `cfm-lease-pve.py add <vmid>`
  for a guest with tag `cfm`; expected `LEASE ok`, release, lease on the DHCP server, entry in the overlay after
  `pull-site.sh` cleanly in the VLAN block; then the timer and a container via the community scripts
  (`var_post_install`). REST via https (`tools/cfm-lease.sh -r`) with `lease.rest="yes"`, password from the vault
  (`user.cfm-lease`, DN1.3.1); delete the guest → the sweep removes its lease (`del` with MAC).
* **NetBox – rest** (DT2.4, DT2.5, DT2.8, DT2.9; initial import and comparison against NetBox 4.6 passed at both
  sites, see the German version): adoption NetBox → site data (`tools/netbox-adopt.py`, since DT2.9 with bonds, MLAG
  and tunnels) and the custom script *cfm-Ist* as a scheduled job against the real NetBox, including the rename of the
  custom fields `cfm_ist_*` → `cfm_live_*` (0.9.1); look at `netbox-import.py --live --adopt-plan --overwrite` first as
  a dry run (without `--adopt-plan`).
* **TLS message** (DS3.6.1, lab `e2e.sh` 14f): with `notify.url` at the site with certificates; expected no message as
  long as all are `ok` and over 14 days. To test, briefly set `notify.tlsWarn` above the remaining days (e.g. `100d`),
  release, after the next tick `ev tls` "on", reset, "off".
* **cfm editor: notice on an outside change** (DT3.1.3, browser test with a mock): open `leases.rsc` in the editor,
  run `tools/cfm-lease.sh add …`; expected after at most 15 s the yellow notice, "differences" shows the new line,
  "reload" takes it over. Also the table headers (DU1.6) in bold in the SSH and Winbox terminal.
* **Port blocked by BPDU guard** (DU4.4, 2026-11-26, lab green): device with STP (switch, bridge of a virtualization
  host) on an `access` port; expected `BPDU!` in `$cfmStatus` with a warning, message `bpdu` at the webhook, a
  deviation in the NetBox comparison; after profile `vport`/`trunk` and port off/on free again.
* **Fleet state in Home Assistant** (DU4.5, 2026-11-26, lab green): sensor according to `home-assistant.md` 9 against
  both managers; API user on the managers after the secret push, permit from the HA network into MGMT, size of the
  script `cfm-fleet` with all devices, change of the attributes on a message.
* **Onboarding in device-mode `home`** (DO1.9, 2026-11-26, lab green): new device with factory mode `home` on the
  onboarding port; expected status `devmode` with instructions and a message `onboard`. Release via
  `/system/device-mode/update mode=advanced` and mode or reset button, then on without restarting the session.
* **Certificates – rest** (DS3.6): `api-ssl` with the name (Home Assistant), renewal after `renew` days without
  intervention (first ~January 2027).
* **Per AP: pool, `txPower`, band off** (DW3.7, 2026-11-16, lab green): does `txPower` on the CAP lower the level as on
  the CRS418 (level at a fixed receiver, not only `monitor`)? Does the CAP take the power from the master
  configuration of the CAPsMAN, also for the virtual APs? `"off"`: rule `action=none` with a real CAP, radio off in
  CAPsMAN operation and in the fallback, undo; own radios of the CAPsMAN device.
* **5 GHz pool with DFS** (DW3.6, template since 2026-11-16, at one site since v39): does RouterOS limit 80 MHz on
  5660–5700 correctly (the 80 MHz block 5660–5720 reaches above 5725 MHz – expected 40 or 20 MHz, `monitor` →
  `channel`)? CAC duration after a restart of the radio, behavior on radar (log `dfs`).
* **Site coupling and DynDNS** (DR4.3, DR4.4, 2026-11-11; lab green 2026-11-12): tunnel between two sites behind
  Fritz!Boxes (port forwards, DynDNS update at the real provider, endpoint resolution after an address change), VRRP
  change with a standing tunnel, Fritz!Box routes for clients with the internet router as gateway, DNS names of the
  other side. *2026-11-13:* both sites prepared without `pubkey`, cloud DDNS reports (see the German version); the
  tunnel itself follows with measurement B (TODO 81).
* **Permits by domain and per client** (DR2.8, DR2.9, 2026-11-11; lab green 2026-11-12): does a real IoT device fill
  the address list via the router DNS (TTL, `address-list-extra-time`)? Rule with address + MAC on a VRRP router;
  `tuya` list at one site switched to domains (*rolled out 2026-11-13*: static entries out, `dnsal:` entries at the
  router DNS present; the list is in no policy, filled only when a Tuya device is paired).
* **Onboarding push against real factory configs:** routers (ether1 = WAN with firewall), CRS switches, devices with
  a `flash/` directory; sticker password (at the only attempt, a hAP ax³ with RouterOS 7.8, it did not fit – the
  device had an empty password, the fallback took over). In CAPs mode the LED behavior per model.
* **Manager bootstrap with reset** on a device with a `flash/` directory.
* **Bridge after reboot/rollback:** on CHR a bridge with VLAN filtering sporadically accepts no tagged frames after
  boot (cfm then restarts the ports). Does that also affect devices with a switch chip? Check on hardware whether the
  log message "Bridge-Ports werden neu gestartet" (bridge ports are restarted) appears (so far two data points without:
  hAP be³ and CRS418).
* **PPSK – rest** (DW2.2): `ppskOnly`; SSIDs with `ppsk` only WPA2 (data or `$cfmCheck` warning, not decided –
  MikroTik: multi-passphrase not with WPA3-PSK); second site passed 2026-11-28 (TODO 74).
* **Backup manager** (`manager-backup`, DM3.1/DM3.2/DS2.5) – so far only in the lab (`e2e.sh`: cm2, also as
  `manager-backup,ap`). *Passed at one site on 2026-11-08:* mirror, locked device users, `primary/on`/`off` at the
  webhook, devices do not pull from the backup. Open: space on the backup over a longer time, two-phase rekey with two
  real managers, SSH lock of the devices on the backup (DS2.5.1) during a failure; `$cfmPromoteManager` only in an
  emergency.
* **Switchable port** (DP1.4): scripts and button on a real device (docking station), bridge port with switch chip
  (`hw`), DHCP of the device on the port after switching. *2026-11-06 at one site (hAP be³ Media, v100): switching
  via script passed – link drop, company laptop on the dock with a pool address in VLAN 175 (MAC of the dock),
  internet yes, LAN no. Reset button: starts scripts only with code in `on-event` and `hold-time` set (checked by hand,
  role adapted). In the evening, release v101 with the fix: the role replaces a differing assignment with its own
  (confirmed on hardware). Switching via button in both directions passed, admin laptop on the dock: normal 177 with
  `dock.42`, alt pool address in 175, the laptop follows every change immediately via DHCP. The reset button is
  mechanically unreliable (normal press 0 out of 5, firm 6 out of 8, without feedback) – switching from Home Assistant
  follows (TODO 76). At every switch a `cfm-drop` for the DHCP discover of the device on the port (TODO, known bugs).
  Open: release in the alt state (must not switch back), bridge port with `hw` on a CRS, message to the webhook on a
  button press (same script body as for switching from HA, which passed on 2026-11-07).*
* **`$cfmSniff mirror=<port>`** (DU2.3.1): property names per switch chip, CPU as mirror target, CPU load, does the
  sniffer see the mirrored frames (TODO 75).
* **Steering 2.4 GHz:** during the walk on 2026-11-08 not a single suggestion, although a client was below `threshold`
  for 25 s (on one day only one on 2.4 GHz). Check specifically: keep a client below the threshold for 2 min, `count`
  as a number, log `wireless,debug`.
* **Packages on the backup manager** (TODO 7): mirror of open jobs and loading after a promotion.
* **Hook manager → Git host** via `ssh-exec` (the pull side `cfm-git-sync` is tested).
* **Role `router` on a CRS with L3 hardware offloading** (DR1.2): does it switch `l3-hw-offloading` off, does VRRP run
  afterwards, and is there a dropout in routed traffic when switching?
* **Fixed NAT address** (`wan@<address>`, DR2.3) with VRRP: does the address move with the master, and does the new
  master take over outgoing traffic without manual intervention (existing connections break, conntrack is not
  synchronized)?
* **Fixed leases** (DN1.1): does a lease of the same MAC that was already assigned dynamically disturb creating the
  fixed one? (At the site deleted by hand beforehand.)
* **Switchable SSID** (DW4.1/DW4.2, TODO 58): do fixed interfaces of the own radios stay when `capsmanRadios` is switched
  off?
* **MLO with FT** under 7.25 ("wifi - add fast transition support for MLD devices", DW2.3, TODO 48). *2026-11-29:* be
  on the Wi-Fi 7 APs passed (DW3.11, see the German version); MLO on the CAPsMAN's own radios aborted (factory MLD
  `mld1`). Open: MLO on CAPs (with `mld-datapath`), then FT with MLO.
* **MLO protection** (DW2.3.2, 2026-11-30, lab green): with `capsmanRadios` and an SSID with MLO the CAPsMAN gets its
  own rules without MLO; expected: own radios run, the CAPs get MLO, `mld-interface` of the own radios empty.
  *Without MLO passed 2026-12-01* (CRS418 as CAPsMAN with its own radios, no factory MLD): after the framework update
  both own radios in operation, clients back.
* **DFS per AP** (DW3.10, TODO 92, 2026-11-21, lab green): at the second site since 2026-11-22 (v119) the channel
  objects per AP and the local copies carry `skip-dfs-channels=10min-cac` (from `"dfs"="1min-cac"`). Open: an AP with
  `10min-cac` on a weather radar channel (pin), the others without.
* **Channel proposal according to DW3.9.2** (TODO 96, 2026-11-20, lab green): *5 GHz passed 2026-12-01* (see the
  German version); open `band=6` with a proposal at a site with 6 GHz radios; the buttons "channels"/"Wi-Fi scan" in
  the cfm editor (DT3.5). `wifiDebug` (DU3.5) runs at the second site since 2026-11-22 on the CAPsMAN (buffer
  `cfmwdebug` instead of a manual entry).
* **New master SSID with own radios** (DW1.11): if the secret push switches the CAPsMAN on, does the forced apply
  provision the own radios with all SSIDs? (CHR has no radios.) At the next release with a new master SSID: outage
  only for the duration of the apply plus at most 30 s, log "reports after the push secrets v0".
* **Foreign device by MAC into another VLAN** (DW2.6): roaming between APs (2026-11-05 tested only on one CAP, see the
  German version), roaming with FT.
* **MLAG** (DP2.2) on CRS3xx: offload in the switch chip, failure of a node (power off, not just the link), rebuilding
  an uplink over which the path to the manager runs (lab: an 802.3ad port without a counterpart forwards),
  `mlag-lacp-fallback` from 7.25. Likewise LACP bonds (DP2.1).
* **Isolated VLANs** (DP3.1) on real APs: the CAPsMAN does not pass `interface-list` on to the CAPs, and client
  isolation does not separate between the radios of an AP (both 2026-11-04). *2026-11-12 (v37):* two guests on
  different radios of the CAPsMAN (CRS418, 2.4 and 5 GHz) no longer reach each other (bridge filter, last rule
  `drop`), gateway and internet work; `cfm-iso` on the APs contains the guest interfaces. *Passed at the second site on
  2026-11-28:* two guests on different APs (see the German version); the final rule `drop` without a protocol applies,
  the question `ip` or `vlan` does not arise for it. Open on switches: `hw=no` on isolated access ports (throughput via
  the CPU).
* **Bandwidth limit** (DR2.7): three clients at the same time (only then does the total limit 50M/10M apply with
  20M/5M per client); counter-check of the assumption from the MikroTik documentation – briefly switch the exception
  off, does the guest then run unthrottled?; CPU load of the CRS418 under full load.
* **`asymRouting`** (DR3.2, TODO 67): failure of the internet router – do the internal paths stay?; VRRP change; port
  forward to a host with gateway VIP. **Networks** (DR3.2.1): passed 2026-11-13 (see the German version); open only
  that the rule with the `pubkey` of the site coupling goes away (TODO 81).
