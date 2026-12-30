# CHR test lab (`tools/chr-lab/`)

*Deutsch: [README_de.md](README_de.md)*

The lab starts RouterOS as **CHR** (Cloud Hosted Router) in virtual machines (QEMU/KVM) on your Linux machine and
plays through whole procedures of cfm with it: adoption, release, dry run, rollback, backup manager, onboarding,
VRRP, MLAG and more. A run reports every check with ✔ or ✘. CHR has no radios. The lab checks Wi-Fi only for data
and configuration.
Background: DT1.1 in [DECISIONS](../../docs/de/DECISIONS.md) (German), admin guide section 15.

## 1. Requirements

* Linux with KVM: `/dev/kvm` must exist, and your user must be allowed to use it (usually group `kvm`:
  `sudo usermod -aG kvm $USER`, then log in again).
* Packages (Debian/Ubuntu): `qemu-system-x86 qemu-utils openssh-client python3 netcat-openbsd`. For step 21 (Git backup)
  also `openssh-server` and `git`; without `sshd` the test skips it. The service need not run, the test starts its own.
* Memory: 256 MB per VM (`MEM`), 3 to 5 VMs depending on the test, `e2e.sh parallel` starts several labs.
* Space in `~/.cache`: under 1 GB, for `e2e.sh parallel` 2 to 3 GB, because every group copies the snapshot. Groups
  without a failure delete their copy again. Below 2 GB `lab.sh` starts nothing any more.
* Internet: in one step the full test downloads a RouterOS package (about 20 MB) from MikroTik.

## 2. Get the CHR image

The lab takes the newest `chr-*.img` in the lab directory (default `~/.cache/cfm-chr-lab`):

```bash
mkdir -p ~/.cache/cfm-chr-lab && cd ~/.cache/cfm-chr-lab
wget https://download.mikrotik.com/routeros/7.24.5/chr-7.24.5.img.zip   # "Raw disk image" of the download page
unzip chr-7.24.5.img.zip
```

The VMs write only into their own overlay disks (`vm<n>.qcow2`), the image itself stays unchanged. Better keep
further versions (rc, beta) elsewhere, e.g. in `~/.cache/cfm-chr-img/`, and pick them with `CHR_IMG`: in the lab
directory the highest version would otherwise become the default.
Everything is in `~/.cache` on purpose, not in the (possibly synchronized) project directory.

## 3. First steps

```bash
cd tools/chr-lab
./lab.sh start 3      # start three VMs (vm1 first, it is the central "switch")
./lab.sh status       # vm1 up (port 2210) …
./lab.sh ssh 1        # RouterOS terminal of vm1, leave with "quit"
./lab.sh ssh 2 '/system/identity/print'   # single command
./lab.sh stop         # stop all VMs
```

Network: every VM has `ether1` on the QEMU network of the host (SSH forwarding on port 2200 + 10·n, RouterOS API
on 2200 + 10·n + 8). vm1 is connected in a star to the other VMs with `ether2`, `ether3` … The test scripts start
and stop the VMs themselves; you need `lab.sh` only for looking around.

## 4. The test runs

| Call | VMs | Duration | What is checked |
|---|---|---|---|
| `./e2e.sh parallel` | 3 per lab | ~30 min | full test: basic steps (adoption, firewall, dry run, check, rollback, backup manager, router), then groups side by side from a snapshot: archive, key change, RouterOS update, network map, Wi-Fi data, CAPsMAN move, watchdog, admin keys, notifications, SNMPv3, certificates (test CA), NetBox comparison, leases from outside, IPv6, manager modules from `work/` … |
| `./e2e.sh base` | 3 | ~10 min | only the basic steps, then the snapshot is ready |
| `./e2e.sh groups` | 3 per lab | ~20 min | only the groups, from the existing snapshot |
| `./e2e.sh only "14f 14g"` | 3 | a few min | individual steps from the snapshot, the VMs keep running afterwards |
| `./e2e.sh fresh` | 3 | ~1 h | all steps one after the other in one lab |
| `./e2e-onboard.sh fresh` | 3 | ~10 min | automatic onboarding of a "factory device" (192.168.88.1) |
| `./e2e-onboard.sh fresh dhcp` | 3 | ~10 min | the same in CAPs mode (DHCP client, like a hAP on PoE) |
| `./e2e-onboard.sh fresh manual` | 3 | ~10 min | switch that cfm does not manage (`$cfmOnboard manual=yes`) |
| `./e2e-onboard.sh fresh devmode` | 3 | > 10 min | factory device in device-mode `home`: onboarding waits for the confirmation on the device (DO1.9) |
| `./e2e-wizard.sh fresh` | 3 | ~10 min | configuration wizard: site from `wizard-lab.json` (`new-site.py --from`), onboarding plan in its order with the commands from `ONBOARDING.md`, cabling against `links` (TODO 113) |
| `./e2e-vrrp.sh` | 5 | ~15 min | three VRRP routers behind an internet router, plus a switch with its own exit: failover, short master excursion, zones, NAT, DHCP/DNS in LAN = WAN, WireGuard |
| `./e2e-mlag.sh` | 5 | ~15 min | LACP bonds, MLAG pair, failure of a link, isolated VLANs, port reload after a profile change (TODO 109) |

**How to work with it:** run `./e2e.sh parallel` once. If there is a ✘ somewhere, repeat only that step with
`./e2e.sh only "<step>"`, that takes minutes instead of an hour. `./e2e.sh list` shows all steps and groups.
`JOBS=2 ./e2e.sh parallel` runs fewer labs at once, allow 0.6 GB of memory per lab. The snapshot contains the code of
`base`: after a change to the framework that already affects the basic steps, run `base` again. The output of every group
is in `$LAB/g<n>/e2e.log`.

`fresh` sets up the VM disks again from the image. Without `fresh` the VMs continue with the state of the last run,
which is only meant for reproducing something. `e2e-vrrp.sh` and `e2e-mlag.sh` always set up anew.

## 5. Read the result

```
== 9. Role router on sw1 (via the real agent path)
  ✔ sw1 applied as switch,router
  ✔ sw1: zone firewall block
  ✘ sw1: VRRP per VLAN
…
Result: 297 ok, 1 failed
```

The output of the test scripts themselves is English (since 1.0, TODO 119), whatever the language of the devices.

* `==` starts a step, every line below it is a check. The last line adds everything up. The exit code is 0 only
  without a failure.
* Save the output and look for failures: `./e2e.sh parallel 2>&1 | tee ~/e2e.log`, then `grep ✘ ~/e2e.log`.
* A single ✘ can be a matter of timing, e.g. if the machine computes a second lab at the same time. Repeat first,
  then investigate.
* After the run the VMs keep running so that you can look around (`./lab.sh ssh 2 '/log/print'`). Then
  `./lab.sh stop`.

## 6. Other RouterOS version, two labs

```bash
CHR_IMG=~/.cache/cfm-chr-img/chr-7.25rc2.img ./e2e.sh fresh        # specific image
LAB=~/.cache/cfm-chr-lab-b LABPORT=2300 LABSOCK=13000 CHR_IMG=~/.cache/cfm-chr-lab/chr-7.24.5.img ./e2e.sh fresh
```

A second lab at the same time needs its own directory (`LAB`) and its own port bases (`LABPORT` for SSH, default
2200; `LABSOCK` for the connections of the VMs, default 12000). It may share the image with the first one.
`./lab.sh stop` and `status` need the same variables.

Language of the devices (DG1.7.2): the file `lang` of the lab overlay (`seed/lang`, German), otherwise with
`CFM_LANG=en ./e2e.sh fresh`. The checks look for IDs and values and take the texts from the tables; the output of
the test scripts themselves is English.

## 7. Important

* **Never edit a running `e2e*.sh`:** bash reads the script piece by piece, a change in the middle of a run leads
  to meaningless errors. Start long runs from a copy, e.g. with the last commit:
  `mkdir -p /tmp/cfm-lauf && git archive HEAD | tar -x -C /tmp/cfm-lauf`, then
  `cd /tmp/cfm-lauf/tools/chr-lab && ./e2e.sh fresh` (with uncommitted changes: `cp -a` of the repo).
  The copy needs `.git` (`git archive` leaves it out): without the Git state, the full test fails the check
  "Version in $cfmStatus".
* **Every lab needs its own ports.** Two with the same `LABPORT` would talk to the same VMs, so `lab.sh start` stops.
* **If memory runs short,** the kernel ends single VMs without a message. The test then says "not reachable". With 8 GB
  about 14 VMs run at once, `lab.sh start` warns beforehand.
* What is tested is the state of the directory you start from, including uncommitted changes.
* Even after an abort (Ctrl+C) the VMs keep running: `./lab.sh stop`.
* The lab data is in `seed/` (full test and onboarding), `seed-vrrp/` and `seed-mlag*/`. It is laid over
  `cfm/work/` like a site overlay. The hostfiles set `adminUser="keep"`, because `lab.sh` logs in as `admin` (key
  `$LAB/lab_key`).

## 8. More settings

| Variable | Effect |
|---|---|
| `MEM` | memory per VM in MB (default 256) |
| `LABNIC` | network card of the VM connections (default `virtio-net-pci`; `e2e-mlag.sh` sets `e1000`, because LACP with virtio bundles only one port) |
| `LABLINKS` | own cabling instead of a star, e.g. `"1-2 2-3 2-3"` (one pair of VM numbers per cable, smaller first) |

`notify-sink.py` is a small receiver for notifications (DU4.1), also for trying things out:
`./notify-sink.py 8099 /tmp/messages.jsonl` writes every message as a JSON line into the file. The VMs reach your
machine as `10.0.2.2`, so `notify.url` = `http://10.0.2.2:8099/`.

`console.py` types a script into the serial console of a VM, like somebody at the rack: `./console.py $LAB/vm2.serial < script.rsc`.
It logs in as `admin` without a password and waits 0.1 s after every line (`PAUSE`). The full test checks the emergency
kit with it (step 20).

## 9. Troubleshooting

| Message | Cause and remedy |
|---|---|
| `CHR-Image fehlt` (image missing) | no `chr-*.img` in `$LAB` and no `CHR_IMG` set (section 2) |
| `Could not access KVM kernel module` / `Permission denied` on `/dev/kvm` | KVM missing or the user is not in the group `kvm` |
| VM does not start, port in use | another lab is still running: `./lab.sh status`, `./lab.sh stop`, or own `LABPORT`/`LABSOCK` |
| update step fails | no internet on the machine (the VMs download through it); a single abort "Bad message" in `/tool/fetch` with follow-up errors: network glitch, repeat the run (2026-11-16) |
| step with the mirror fails | `nc` missing (the VMs reach the mirror through a forwarding with `nc`) |
