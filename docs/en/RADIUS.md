# 802.1X on the wired port with RADIUS – concept (TODO 65b, basis for 14 and 16)

*Deutsch: [../de/RADIUS.md](../de/RADIUS.md)*

State 2026-11-22, draft from the night shift, **not yet decided and not implemented**. Assignment by the user:
compare the User Manager of RouterOS and PacketFence in an external container, plan the User Manager in more detail,
first goal 802.1X on the shared dock port (65b). Open questions to the user: [section 7](#7-open-questions).
Background: [TODO.md](../de/TODO.md) 14, 16, 65; [DECISIONS.md](../de/DECISIONS.md) DP1.4 (switchable port as
fallback); both German.

## 1. Goal and starting point

Two laptops are attached to a docking station at times: the admin laptop (untagged main VLAN, tagged the other
VLANs, including MGMT) and a company laptop that may only enter the guest VLAN. Without MAC passthrough the dock sends
with **its own MAC** for both – a distinction by MAC (switch rule, `mac-auth`) therefore does not work. Today the
port switches via script, button or Home Assistant (DP1.4); this should happen by itself.

With 802.1X the device logs in with an account name (EAP), not with its MAC: after login the admin laptop gets its
VLAN, everything else ends up in the guest or reject VLAN.

## 2. Comparison: User Manager or PacketFence

| | User Manager (RouterOS package `user-manager`) | PacketFence (external service) |
|---|---|---|
| Operation | additional package on the cfm manager (also CHR), 0.4 MB; data in SQLite on the flash | according to the vendor its own VM: 4 cores, **16 GB RAM**, 200 GB, Debian 12 or RHEL 8 (AppArmor off); uses Docker internally, but no single container to take along |
| Management from cfm | via RouterOS commands like everything else (`$cfmEnsure` under `/user-manager`); secrets from the vault | its own UI/REST API, its own database – a second source of truth next to cfm |
| EAP | PEAP-MSCHAPv2, EAP-TTLS (PAP/CHAP/MSCHAP), EAP-TLS; MAC auth via PAP | everything, plus portal, device detection (fingerprinting), quarantine, registration |
| VLAN per login | group attributes `Tunnel-Type:13,Tunnel-Medium-Type:6,Tunnel-Private-Group-ID:<vid>` | yes, rule-based |
| Failure | runs on the manager; the backup manager can run a second User Manager | its own service, its own high availability |
| Fits cfm | well: same tools, same check (`$cfmCheck`), lab on CHR possible | poorly: size and operation exceed the purpose (one dock port, later WPA Enterprise) |

**Recommendation: User Manager.** PacketFence only pays off with hundreds of ports, guest portal and device detection.

## 3. Lab findings (CHR 7.25.1, 2026-11-22)

Setup: vm1 with User Manager (certificate from its own CA) and `/interface/dot1x/server` on `ether2` (bridge with
`vlan-filtering=yes`, RSTP, PVID 99, VLAN 30 statically tagged on the port), vm2 as supplicant
(`/interface/dot1x/client`). Groups: `haupt` → VLAN 10 (PEAP/TTLS), `gast` → VLAN 20 (MAC auth); reject VLAN 40.

| Case | Result |
|---|---|
| A Without Dot1X server | only the tagged VLAN 30 reachable (PVID 99 empty) |
| B Server on, no login yet | **everything blocked**, also the tagged VLAN 30 |
| B MAC unknown (no supplicant, fallback after 3 × `retrans-timeout`) | Access-Reject → reject VLAN 40 untagged, **VLAN 30 tagged open again** |
| C MAC in the User Manager (group `gast`) | `mac-auth`, VLAN 20 |
| D PEAP `admin1` (supplicant trusts the CA) | VLAN 10 untagged, VLAN 30 tagged |
| E PEAP with a wrong password | reject VLAN 40, VLAN 30 open |
| F Supplicant does not trust the CA (e.g. company laptop with its own 802.1X profile) | TLS aborts, **no** Access-Reject: the port stays completely blocked – no reject, guest or MAC fallback as long as the device answers EAPOL |
| G Logged-in supplicant disappears, link stays up, `reauth-timeout=30s` | re-auth without an answer → fallback `mac-auth` (VLAN 20); at the next re-auth the User Manager counted the MAC as a **second session** (`shared-users=1`) → reject VLAN |

Further observations: the RouterOS supplicant checks the server certificate (without an imported CA: `ssl: no trusted
CA certificate found`). At the start of every EAP login the User Manager rejects "PAP auth not allowed" once, then PEAP
runs normally. To disconnect via CoA the User Manager did not reach the authenticator ("NAS not responding") – for
that the device needs `/radius/incoming accept=yes`.

**Consequences for the design:**

1. **No statically tagged VLANs on the Dot1X port**, otherwise every rejected device gets in via the tag (B, E). At
   the dock the admin laptop gets only its untagged VLAN from RADIUS; it reaches MGMT routed (firewall rule for its
   address) or via Wi-Fi/console as today in the alt state of DP1.4. → question 1.
2. **Company laptop with its own 802.1X profile** blocks the port (F). If it has none, the fallback applies after
   ~3 × `retrans-timeout`. → question 2; otherwise the switch DP1.4 stays as a fallback.
3. **Does the link stay up when switching at the dock?** Then the old login stays valid until `reauth-timeout`
   expires (G) – the company laptop would sit in the main VLAN for that long. Short `reauth-timeout` (60 s) or a
   hardware test whether the dock drops the link when unplugging. → question 3.
4. MAC entries in the User Manager with `shared-users` > 1 (or unlimited), otherwise reject at re-auth (G).

## 4. Design for cfm

### 4.1 Data

* **`global.rsc`** (draft):

```
"radius"={"server"="manager";"dot1x"={"dock"={"guest"="guest";"reject"="guest";"reauth"="60s";"macAuth"="no"}}};
```

  `server`: `"manager"` = User Manager on the primary (backup as second server, 4.4) or an address.
  `dot1x.<profile>`: VLANs as zone or VID as in `ports`; `guest` = no supplicant, `reject` = rejected,
  `macAuth` = try MAC auth before the guest VLAN.
* **`profiles.rsc`**: new port profile `"dot1x"={"dot1x"="arg";"edge"="yes"}` – in the hostfile
  `ports={"ether5"="dot1x:dock"}`. Without `tag` (consequence 1); PVID does not matter, the port is blocked until login.
* **`radius.rsc`** (new site file, manager only): users and groups.

```
:global cfmRadius {
  "groups"={"admin"={"vlan"="lan";"eap"="peap"};"gast"={"vlan"="guest";"mac"="yes"}};
  "users"={"admin-laptop"={"group"="admin"};"02:00:00:00:00:aa"={"group"="gast"}}
}
```

  Passwords only in the vault (`radius.<user>`, `$cfmSecret`), the shared RADIUS secret as `radius.secret`.

### 4.2 Roles

* **Manager** (feature module, only if `radius.rsc` has users): package `user-manager` required (`$cfmCheck`
  reports it, `$cfmUpgrade` knows additional packages), `/user-manager set enabled=yes certificate=cfm-radius`, one
  entry under `/user-manager/router` per device with a Dot1X port (address from the inventory, secret from the vault),
  groups with the VLAN attributes, users; MAC users with password = MAC and `shared-users=unlimited`. Users that cfm
  does not know stay (manual entries, as elsewhere, only in the audit).
* **Switch/router with Dot1X port** (`base`, feature module): `/radius add service=dot1x address=<manager> secret=…`
  (comment `cfm:rad`), `/radius/incoming set accept=yes` (CoA), `/interface/dot1x/server` per port with
  `auth-types=dot1x` (plus `mac-auth` with `macAuth`), `guest-vlan-id`, `reject-vlan-id`, `reauth-timeout`,
  `interim-update=5m`. The VLANs must exist on the bridge (statically only `tagged=<bridge>`/uplinks, RouterOS adds
  the untagged member dynamically).
* **Firewall**: UDP 1812/1813 from the devices to the manager, 3799 from the manager to the devices (MGMT zone).
* **`$cfmCheck`**: profile `dot1x:<x>` only with an entry in `radius.dot1x`; no `tag` on the same port;
  `guest`/`reject` are known VLANs; users with an unknown group; missing package; bridge without STP (according to
  MikroTik required, otherwise EAP frames do not arrive – reject `stp=none` devices).

### 4.3 Certificates

Own CA on the manager (`/certificate add … key-usage=key-cert-sign,crl-sign`, `sign`), from it the server certificate
`cfm-radius` (10 years, `days-valid=3650`). The CA as `.crt` for download (`cfm/out/radius-ca.crt`) – the laptop needs
it (NetworkManager: "PEAP, MSCHAPv2, CA certificate"). Renewal: warning in `$cfmCheck` 60 days before expiry.
Alternative EAP-TLS with a client certificate (more secure, no password, but create and export a certificate per
laptop) → question 4.

### 4.4 Backup manager

The User Manager data can be completely rebuilt from `radius.rsc` and the vault; the backup manager runs the same role
(its own copy, same CA from the vault) and is the second `/radius` entry in the devices. Sessions and accounting stay
separate per manager (statistics only).

### 4.5 Hardware

The switch chip applies dynamic VLANs on the port only with hardware-offloaded VLAN filtering, otherwise the CPU does.
Whether the dock port (hAP be³ Media) can do this in the chip is open → hardware test. Dot1X is missing only on SMIPS
devices (hAP lite, hAP mini).

## 5. Implementation steps (proposal)

1. Decisions (section 7), then a DECISIONS entry.
2. Code: manager module `manager.radius`, device module `base.dot1x`, profile `dot1x`, `$cfmCheck`, admin guide chapter.
3. Lab: `e2e.sh` with User Manager on cm1 (package in `tools/chr-lab/` like the other packages), Dot1X port on sw1,
   supplicant on another VM – cases A–G from section 3 as checks.
4. Hardware: dock port at one site, both laptops, switching at the dock (link up?), re-auth; the switch DP1.4 stays
   until then.
5. Then WPA Enterprise (16) with the same users and groups (`Mikrotik-Wireless-VLANID` or tunnel attributes on the
   CAPsMAN) and admin login via RADIUS (14).

## 6. Removal

Remove profile `dot1x` from the hostfiles, `radius` from `global.rsc`, delete `radius.rsc`, release: the roles remove
`/interface/dot1x/server`, `/radius` with a `cfm:` comment and the User Manager entries; the package stays installed.

## 7. Open questions

1. **MGMT for the admin laptop at the dock:** there are no tagged VLANs on the Dot1X port (consequence 1). Is MGMT
   routed from the main VLAN enough (firewall permit for the address of the admin laptop), or should the admin laptop
   log into its own admin VLAN?
2. **Does the company laptop have its own 802.1X profile for wired?** Then it blocks the port (case F) – the switch
   DP1.4 would stay necessary for it. Check: Windows service "Wired AutoConfig" / `netsh lan show profiles`.
3. **Does the dock drop the link when a laptop is unplugged?** Otherwise the old login stays valid until the re-auth
   (proposal 60 s). Test on site: `/interface/ethernet/monitor ether5` while unplugging.
4. **PEAP with a password or EAP-TLS with a client certificate** for the admin laptop?
5. **Guest VLAN for devices without a supplicant** (`guest`) equal to the reject VLAN, or block devices without 802.1X
   completely?
