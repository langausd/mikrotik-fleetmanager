# Proxmox → cfm: guests as a static lease (`tools/pve/`)

*Deutsch: [README_de.md](README_de.md)*

`cfm-lease-pve.py` adds guests of a Proxmox host to cfm as a static DHCP lease (TODO 102, DN1.3, admin guide 11.8). It
runs on the PVE host as root and calls the script `cfm-lease` on the primary manager (user `cfm-lease`, key only,
only from the address of the PVE host). The manager picks the address, writes `leases.rsc` and creates a release.

* **Which guests:** only those with the PVE tag `cfm` (`TAG`). Name = VM name or hostname of the container, as a DNS
  label (`web_01` → `web-01`). MAC and VLAN from `net0` (`tag=`); without a tag from `VLAN_MAP` (`vmbr1=40`) or
  `DEFAULT_VLAN`. Containers with a fixed address in `net0` are skipped.
* **When:** systemd timer every 2 minutes (`sweep`). The tool remembers what it added in `STATE`; a guest is only
  asked about again when its name, MAC or VLAN changes (`--force` asks about all). If a registered guest no longer
  exists anywhere in the cluster (`pvesh get /cluster/resources`), the sweep removes the lease (`del` with the MAC –
  the manager refuses if the lease has a different MAC by now). Migrated guests stay, `DEL_GONE=no` turns removal
  off.
* **Community scripts:** Proxmox itself has no hook for creating a guest. After creating a container, the Proxmox
  community scripts call `var_post_install` on the host (environment `CTID`, `HN`, …); `cfm-lease-hook.sh` then sets
  the tag and adds the container right away. VMs have no such hook – the timer picks them up once they have the tag.

## Setup

On the manager (`global.rsc`): `"lease"={"from"={"<IP of the PVE host>"}}`, then store the key as
`work/authorized_keys.cfm-lease` and run `$cfmRelease`.

On the PVE host:

```bash
install -d -m 700 /etc/cfm-lease-pve
ssh-keygen -t ed25519 -N "" -C cfm-lease-pve -f /etc/cfm-lease-pve/id_ed25519   # .pub -> authorized_keys.cfm-lease
install -m 755 cfm-lease-pve.py cfm-lease-hook.sh /usr/local/sbin/
install -m 600 cfm-lease-pve.conf.example /etc/cfm-lease-pve.conf               # adjust MANAGER, PORT, VLAN_MAP
install -m 644 cfm-lease-pve.service cfm-lease-pve.timer /etc/systemd/system/
systemctl daemon-reload

cfm-lease-pve.py sweep --probe      # shows what it would add (does not call the manager)
cfm-lease-pve.py add <vmid>         # one guest to try it out
systemctl enable --now cfm-lease-pve.timer

# community scripts (optional):
echo 'var_post_install=/usr/local/sbin/cfm-lease-hook.sh' >> /usr/local/community-scripts/default.vars
```

The first connection stores the manager's host key in `/etc/cfm-lease-pve/known_hosts` (`accept-new`).
Output per guest: `<vmid>: LEASE ok … ip=…`, `<vmid>: RELEASE v<N>`; errors (`RESULT error: …`, e.g. name already
taken) in the journal (`journalctl -u cfm-lease-pve`), the timer then asks again on its next run.

**Limits:** The first DHCP request of the new guest may still get a pool address (release and apply take about a
minute) – then renew the lease in the guest. Without the tag (guest stays) the lease stays too. Only `net0` counts.

Tests: `python3 tools/pve/cfm-lease-pve-test.py`.
