# 802.1X on the wired port with RADIUS – concept (TODO 65b, basis for 14 and 16)

*Deutsch: [../de/RADIUS.md](../de/RADIUS.md)*

Draft of 2026-11-22, **decided in outline** since 2026-12-28 ([section 7](#7-decisions-and-open-points)), not implemented. Assignment by the user:
compare the User Manager of RouterOS and PacketFence in an external container, plan the User Manager in more detail,
first goal 802.1X on the shared dock port (65b).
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

**Addendum, second attempt (CHR 7.25.3, 2026-12-28):** two VMs again, login via EAP-TLS with certificates of an own CA on the
manager. Guest and reject VLAN are the same VLAN (40).

| Case | Result |
|---|---|
| H EAP-TLS, certificate from our CA, name = user | VLAN 10 after 4 s |
| I Certificate from our CA with the name of another user | refused ("name verification failed"), the port stays closed |
| J Foreign EAP-TLS certificate, or user unknown | 5 of 5 times in the guest VLAN after 4 s |
| K Foreign PEAP or TTLS profile that does not trust our CA | **mixed:** 23 of 35 times in the guest VLAN after 3 to 6 s, 12 times the port stayed closed for 40 to 60 s and longer |
| L User disabled | new login → guest VLAN; a running session stays until `/user-manager/session/close-session` disconnects it (gone after 2 s, in the guest VLAN at most 8 s later) |
| M Certificate revoked (`issued-revoke`), user enabled | **accepted nevertheless** |
| N `reauth-timeout=1m` | no disturbance over three re-authentications |
| O Client logs off, link stays up | in the guest VLAN after at most 35 s |

About K: it depends on the client. If it reports that it aborted the TLS login ("unknown CA certificate"), the User Manager
sends a reject. If it falls silent, the login runs into a timeout without a reject, which is case F above. Neither allowing
only EAP-TLS in all groups nor `server-fail-vlan-id` helped, and whether the user is known makes no difference. `close-session` needs
`/radius/incoming accept=yes` on the device. RouterOS issues certificates until 2038-01-18 at most, even with a larger `days-valid`.

**Consequences for the design:**

1. **No statically tagged VLANs on the Dot1X port**, otherwise every rejected device gets in via the tag (B, E). At
   the dock the admin laptop gets only its untagged VLAN from RADIUS; it reaches MGMT routed (firewall rule for its
   address) or via Wi-Fi/console as today in the alt state of DP1.4. → decided: WireGuard.
2. **Company laptop with its own 802.1X profile:** with EAP-TLS it ends up in the guest VLAN (J), with PEAP it can block
   the port (F, K). It has a profile of its own (user). Which one, and whether it falls silent, only a test with it can
   show. Until then the switch DP1.4 stays as a fallback.
3. **The link stays up when unplugging at the dock** (hardware 2026-12-28, `ether5` of the hAP be³ Media, 1 Gbit/s): nine minutes
   without a laptop, no link down, the dock did not send a single byte. So the old login stays valid until `reauth-timeout`
   expires (G) – another laptop would sit in the VLAN of the previous one for that long. Hence a short `reauth-timeout` (60 s, N
   and O). If the VLAN changes without the link going down, the laptop may keep its old address. → test with both laptops.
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
  "groups"={"admin"={"vlan"="lan";"eap"="tls"};"gast"={"vlan"="guest";"mac"="yes"}};
  "users"={"admin-laptop"={"group"="admin"};"02:00:00:00:00:aa"={"group"="gast"}}
}
```

  With `"eap"="tls"` there is no password, the name of the user is the name in the certificate (4.3). `"disabled"="yes"`
  locks it. Passwords for other methods are only in the vault (`radius.<user>`, `$cfmSecret`), the shared RADIUS secret
  as `radius.secret`.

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

Own CA on the manager (`/certificate/add … key-usage=key-cert-sign,crl-sign`, `sign`), from it the server certificate
`cfm-radius` and one client certificate per user. All of them run as long as RouterOS allows (until 2038-01-18). So a
renewal is normally not needed, `$cfmCheck` warns one year before.

* **Issuing:** a command on the manager (working name `$cfmRadiusCert user=<name>`) creates the certificate and stores it as
  `.p12` with a one-time password for download. It also contains the CA, the laptop needs nothing else (NetworkManager:
  "TLS", identity = name of the user).
* **Locking:** a command (working name `$cfmRadiusLock user=<name>`) disables the user at once and disconnects its sessions
  (L), `"disabled"="yes"` in `radius.rsc` makes it permanent. Revoking the certificate is not enough (M). A stolen
  certificate only works under the name it contains (I).
* **Proposal, not yet decided:** issue and lock on the manager instead of with an external tool. It needs the CA for the
  server certificate anyway, and locking always happens where the user is. The price: the private key of the CA is on the
  manager. But whoever takes over the manager could create users without it as well.

### 4.4 Backup manager

The User Manager data can be completely rebuilt from `radius.rsc` and the vault; the backup manager runs the same role
(its own copy, same CA from the vault) and is the second `/radius` entry in the devices. Sessions and accounting stay
separate per manager (statistics only).

### 4.5 Hardware

The switch chip applies dynamic VLANs on the port only with hardware-offloaded VLAN filtering, otherwise the CPU does.
Whether the dock port (hAP be³ Media) can do this in the chip is open → hardware test. Dot1X is missing only on SMIPS
devices (hAP lite, hAP mini).

## 5. Implementation steps (proposal)

1. Test with the company laptop (section 7), then a DECISIONS entry.
2. Code: manager module `manager.radius`, device module `base.dot1x`, profile `dot1x`, `$cfmCheck`, admin guide chapter.
3. Lab: `e2e.sh` with User Manager on cm1 (package in `tools/chr-lab/` like the other packages), Dot1X port on sw1,
   supplicant on another VM – cases A–G from section 3 as checks.
4. Hardware: dock port at one site, both laptops, switching at the dock (the link stays up), new address after the switch, re-auth; the switch DP1.4 stays
   until then.
5. Then WPA Enterprise (16) with the same users and groups (`Mikrotik-Wireless-VLANID` or tunnel attributes on the
   CAPsMAN) and admin login via RADIUS (14).

## 6. Removal

Remove profile `dot1x` from the hostfiles, `radius` from `global.rsc`, delete `radius.rsc`, release: the roles remove
`/interface/dot1x/server`, `/radius` with a `cfm:` comment and the User Manager entries; the package stays installed.

## 7. Decisions and open points

**Decided (user, 2026-12-28):**

1. **MGMT for the admin laptop at the dock** goes through WireGuard, without a permit of its own. For emergencies a site always
   keeps one port with the management VLAN, tagged or untagged; any trunk or hybrid port will do.
2. **EAP-TLS with a certificate** and a long validity, without regular renewal, but with a lock for emergencies.
3. **Devices without a login or with a wrong one** go into the guest VLAN (`guest` = `reject`).
4. **The company laptop has its own 802.1X profile** for wired. As long as the test below is pending, DP1.4 stays.

**Open:**

1. **Test with the company laptop** before any code is written: which method does its profile use (`netsh lan show profiles`,
   "EAP type")? Does it end up in the guest VLAN on a port with `/interface/dot1x/server`, also after replugging several
   times? A spare test device with the package `user-manager` is enough. If it gets stuck, either stay with DP1.4 or have
   a script put the port into the guest VLAN after about 30 s without a login. The way back could not use the link going down,
   which does not happen at the dock (section 3, consequence 3), but `rx-byte` standing still.
2. **Plugging in and switching at the dock:** the link stays up when unplugged. Not measured yet: whether it drops briefly when
   plugging in, whether both laptops show the same MAC address and whether they fetch a new address after a change of the VLAN.
3. **Issuing and locking** on the manager or with an external tool (proposal in 4.3)?
