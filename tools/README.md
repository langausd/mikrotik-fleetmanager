# Tools (`tools/`)

*Deutsch: [README_de.md](README_de.md)*

The tools run on your admin computer, not on the MikroTik devices. Exceptions: `cfm-git-sync` runs on a Linux
server, the bookmarks in `editor/` in the browser. Call everything from the root directory of the repo (`tools/…`).
Help on the options is in the head of each file.

**You need:** bash, OpenSSH (`ssh`, `sftp`), Python 3 (standard library only) and Git. For upload and pull an
**SSH key** on the manager: both use batch SFTP, which cannot ask for a password. Give a key other than the default
with `SFTP_OPTS="-i ~/.ssh/<key>"` before the call.

**Language of the output** (DG1.7.2): `--lang`, otherwise `CFM_LANG`, otherwise the file `lang` of the overlay,
otherwise the language of the release archive, otherwise the locale (`de_*` → German, otherwise English). Since 0.9.1
all tools are translated (the lab scripts in `chr-lab/` always name their checks in English); for `i18n.py` and the build scripts under `editor/` and `wizard/` `--lang` is the target
language, they answer in `CFM_LANG` or the locale. Single-file tools for other hosts (NetBox script, PVE, Home
Assistant, certificates, `cfm-git-sync`, `cfm-lease.sh`) carry their texts in a generated block (`i18n.py embed`, see
below); there `--lang` or `CFM_LANG` applies, also in their configuration, otherwise the locale.

| Tool | Purpose |
|---|---|
| [`upload-seed.sh`](#upload-seedsh) | load framework code (and the first time the site data) onto the manager |
| [`pull-site.sh`](#pull-sitesh) | fetch site data from the manager into the local overlay as a backup |
| [`wizard/`](#wizard) | configuration wizard in the browser: new site with onboarding plan, without Python |
| [`new-site.py`](#new-sitepy) | create a new site (overlay) from the example data, or from a `wizard.json` |
| [`rsc-check.py`](#rsc-checkpy) | find RouterOS pitfalls in `.rsc` files, without a device |
| [`feature-module.py`](#feature-modulepy) | which feature modules a site needs (used by `upload-seed.sh`) |
| [`footprint.py`](#footprintpy) | how much cfm ends up on each device, `/file get` limit per file, budget per device |
| [`rsc-strip.py`](#rsc-strippy) | remove comments from the framework code before the upload (used by `upload-seed.sh`) |
| [`git-hooks/pre-commit`](#git-hookspre-commit) | `rsc-check.py` before every commit, warning on open translations |
| [`release-check.py`](#release-checkpy) | before a push or release: no site data in the public part of the repo |
| [`i18n.py`](#i18npy) | message texts per language: replace markers in the code with texts, check tables, message catalog |
| [`release-build.py`](#release-buildpy) | build release archives, one per language (`cfm-<version>-<language>.tar.gz`) |
| [`doc-sync.py`](#doc-syncpy) | track translations of the docs per section: what needs updating in a language? |
| [`editor/`](#editor) | cfm-Editor, cfm-Monitor and cfm-DNS as bookmarks for WebFig |
| [`rescue-kit.py`](#rescue-kitpy) | emergency kit: overview of the site and one console script per device, in case it loses its configuration |
| [`upgrade-mirror.py`](#upgrade-mirrorpy) | RouterOS update for devices without internet |
| [`rf-others.py`](#rf-otherspy) | other radio networks (Zigbee, Thread …) for `wifi.rsc` `others`: channel and energy from Zigbee2MQTT, ZHA, OpenThread |
| [`npk-verify.py`](#npk-verifypy) | check RouterOS packages before uploading (NPK signature, SHA-256 from MikroTik) |
| [`pcap-targets.py`](#pcap-targetspy) | internet targets of a device from a capture, proposal for `allow` |
| [`wlan-btm.py`](#wlan-btmpy) | Wi-Fi capture: can a client do transition suggestions (802.11v), does it get any? |
| [`wifi-sign.py`](#wifi-signpy) | Wi-Fi sign as an A4 PDF: QR code, SSID, passphrase (de/en) |
| [`netbox-compare.py`](#netbox-comparepy) | compare the planning in NetBox with cfm (intended) and the devices (live) |
| [`netbox-import.py`](#netbox-importpy) | one-time initial import cfm → NetBox |
| [`netbox-adopt.py`](#netbox-adoptpy) | plan from NetBox as a proposal (diff) for the site data |
| [`netbox-export.py`](#netbox-exportpy) | planning of a site from NetBox as `wizard.json` for the configuration wizard |
| [`netbox/`](netbox/README.md) | NetBox custom scripts "cfm-Abgleich", "cfm-Ist" (live fields as a job) and "cfm-Export": from within NetBox (own guide) |
| [`cfm-lease.sh`](#cfm-leasesh) | register a fixed lease from outside (SSH or REST, DN1.3) |
| [`pve/`](pve/README.md) | Proxmox guests with tag `cfm` automatically as a lease (timer, hook of the community scripts) |
| [`wg-client-setup.sh`](#wg-client-setupsh) | set up WireGuard access on the Linux laptop |
| [`git-host/cfm-git-sync`](#git-hostcfm-git-sync) | backup of the manager into a Git repo |
| [`home-assistant/cfm_ssid.py`](#home-assistantcfm_ssidpy) | switch the guest SSID from Home Assistant |
| [`home-assistant/cfm_port.py`](#home-assistantcfm_portpy) | switch a switchable port (docking station) from Home Assistant |
| [`home-assistant/cfm_fleet.py`](#home-assistantcfm_fleetpy) | state of all devices (script `cfm-fleet` of the manager) for Home Assistant |
| [`cert-signer/`](cert-signer/README.md) | signer for device certificates (Let's Encrypt via acme-dns, DS3.6): read CSRs from the manager, sign, trigger the manager |
| [`chr-lab/`](chr-lab/README.md) | test lab with RouterOS CHR in QEMU (own guide); `fake-ddns.py` = dyndns2 dummy for the DynDNS test |
| [`branding/`](branding/README.md) | put the cfm branding package together, ready to build (`build.py`): stub after every reset, "cfm" button on the WebFig login page, logo (plan: [docs/en/NETINSTALL.md](../docs/en/NETINSTALL.md), not on hardware yet) |

**Typical workflow:** `wizard/site-wizard.html` (or `new-site.py`) → adapt the data, `rsc-check.py site/` → `upload-seed.sh … --seed-inventory
--bootstrap` (first setup, admin guide 6.2). Later with a new framework version: `git pull`,
`upload-seed.sh … --overlay site`, on the manager `$cfmDiff` and `$cfmRelease`. In between `pull-site.sh`, so that
your local copy of the site data stays current.

---

## `upload-seed.sh`

Loads the template from `cfm/` (plus your overlay) via SFTP onto the primary manager. Since DT2.2 the manager keeps
the site data itself. A normal upload therefore only brings new framework code (`lib/`, `roles/`) and leaves your data
on the manager untouched.

```bash
tools/upload-seed.sh admin@192.168.10.2 --overlay site            # framework update (the normal case)
tools/upload-seed.sh admin@192.168.10.2 --overlay site --site     # additionally replace the site data
tools/upload-seed.sh admin@192.168.10.2 --overlay site --seed-inventory --bootstrap   # first setup
```

* `--site` names beforehand which files on the manager differ. If you changed something there (e.g. in the
  cfm-Editor), fetch it first with `pull-site.sh`, otherwise it is gone. Hostfiles come only from the overlay; if the
  overlay lacks a file directly in `work/` (e.g. `mlag.rsc`), the script takes the template and names it. It likewise
  names port profiles of the template that are missing in the `profiles.rsc` of the overlay (only a note, TODO 100).
* Hostfiles you deleted in the overlay stay on the manager and thus in the next release. Delete them there by hand:
  `/file/remove cfm/work/hosts/<name>.post.rsc`. `$cfmDiff` then lists them under "removed".
* `--seed-inventory` also loads `meta/inventory.rsc`. That only makes sense the very first time and aborts as soon as
  real serial numbers are on the manager (`--force` overwrites anyway).
* `--bootstrap [file]` puts the bootstrap file into the root directory of the device (without a value:
  `bootstrap-manager.rsc` from the overlay). Further options: `--port`, `--base flash/cfm`.
* Feature modules (`lib/<role>.<feature>.rsc`, DG4.6) go over only if the site uses the feature (SNMP, isolated
  VLANs, admin SSH keys, bonds/MLAG, DNS from `dns.rsc`, DNS self-service, bandwidth limit, WireGuard, switchable
  SSIDs, IPv6); the script removes unneeded ones on the manager and names them.
  What counts are the site data on the manager, with `--site` the uploaded ones. If you switch a feature on later
  (e.g. in the cfm-Editor), `$cfmCheck` stops the release with "lib/… missing" – then call the script again.
  `--all-features` uploads all (test lab).
* Before the upload `rsc-check.py` checks everything that goes over (including the bootstrap file). On an error, e.g.
  a comment in an array literal, the script aborts without uploading anything; `--no-check` skips the check.
* After the check `rsc-strip.py` removes comments and indentation from `lib/` and `roles/` (DG1.9): about a third
  less on every device, line numbers stay. Site data keeps its comments. `--keep-comments` uploads the framework code
  with comments, e.g. to debug directly on a larger router.
* Language (DG1.7.2): instead of texts the code contains only markers (`i18n.py`); the script inserts the texts of
  one language when uploading. Which one: `--lang de|en`, otherwise `CFM_LANG`, otherwise the file `lang` in the
  overlay (created by `new-site.py`), otherwise abort. From a release archive its language applies (`release-lang`),
  the script rejects another one.
* Version (DG1.5): the script appends the Git revision to `$cfmVersion` in `lib/mgr-version.rsc` and names it
  ("Framework 0.9.0-dev (a1b2c3d)", with "modified" for uncommitted changes to `lib/`, `roles/`, `web/`).
  `$cfmStatus` shows it on the manager in the first line.
* Notes (`STAND.md`, `BEFUNDE.md`, CSV lists) stay local. Every file goes over individually with up to three attempts.
  At the end it says `seed uploaded to … (N files)`.
* Then on the manager: `/system script run cfm-mgr`, then `$cfmDiff` (what is new?) and `$cfmRelease msg="…"`. If
  the manager still runs code from before DG2.5 (before 2026-10-11), the manual step from
  [TODO 47](../docs/de/DONE.md#erledigte-punkte) (German) applies until its own update.

## `feature-module.py`

Says which feature modules (`cfm/work/lib/<role>.<feature>.rsc`, DG4.6) a site needs, from its site data
(`global.rsc`, `vlans.rsc`, `wifi.rsc`, `wireguard.rsc`, `dns.rsc`, `mlag.rsc`, `hosts/`, `authorized_keys.<user>`).
`upload-seed.sh` calls it; by hand to look it up:

```bash
tools/feature-module.py site cfm/work/lib --all     # per module yes/no and the reason
```

The data is not executed, only searched for the keys. In case of doubt (value set via `:set`, unknown module) a
module counts as needed. Tests: `tools/feature-module-test.py`, `tools/upload-seed-test.py` (against a simulated SFTP
server, both in the GitHub Action).

## `footprint.py`

Works out, for each device in the inventory, which files it gets from the manager (rules as in `$cfmMfWant` in
`lib/mgr-mf.rsc`, feature modules only if the site uses them) and how large they are once the message texts are
filled in. Totals count as `upload-seed.sh` uploads: `lib/` and `roles/` without comments (`--keep-comments`: with
them). This keeps cfm manageable on small devices such as the hEX or CRS328:

```bash
tools/footprint.py site --files            # per device total, largest file and all files
tools/footprint.py --budget 200000         # example data, error above 200,000 bytes per device
```

A file above 60,000 bytes is an error (`/file get` no longer reads it, `$cfmRelease` rejects it); from `--warn`
(default 52,000) on there is a warning. Both are measured with comments, so an upload with `--keep-comments` fits too. Without a site, the example data with all feature modules is used.
Tests: `tools/footprint-test.py` (GitHub Action, which also checks both languages).

## `rsc-strip.py`

Removes comments and indentation from `lib/*.rsc` and `roles/*.rsc` below a `work` directory, in place (DG1.9).
`upload-seed.sh` calls it on its staging directory after `rsc-check.py` (whose exceptions are comments);
`--keep-comments` skips it. Comment lines become empty lines, so RouterOS errors ("line 123") still match the source;
strings spanning lines and continuation lines stay as they are. Safety net: if the token sequence of `rsc-check.py`
would change, the file stays unchanged and the tool exits with 1 (`upload-seed.sh` then uploads nothing).

```bash
tools/rsc-strip.py /tmp/stage/work     # what upload-seed.sh does
```

Tests: `tools/rsc-strip-test.py` (GitHub Action; checks all framework files in both languages).

## `pull-site.sh`

Fetches the site data (`global.rsc`, `vlans.rsc`, …, `hosts/`, `authorized_keys.<user>`) and `meta/inventory.rsc`
from the manager into your overlay. `lib/` and `roles/` stay untouched.

```bash
tools/pull-site.sh admin@192.168.10.2 --overlay site --dry-run    # only show what differs
tools/pull-site.sh admin@192.168.10.2 --overlay site              # fetch
```

* A local file that was different stays as `file~`. `upload-seed.sh` never uploads such files, you can compare them
  and then delete them.
* Files that exist only in the overlay are named by the script but not deleted.
* Hostfiles with uppercase letters in the overlay (`hosts/hAP-Flur.rsc`) are renamed to lowercase if the manager keeps
  them in lowercase (TODO 103); `upload-seed.sh` uploads them in lowercase anyway.
* `--port` (SSH) and `--base flash/cfm` as with `upload-seed.sh`.
* When: after changes on the manager, before an upload with `--site` and regularly as a backup. `site/` and `site-*/`
  are excluded from Git. Back them up yourself, e.g. in a private repo.

## `new-site.py`

Creates a new overlay from the example data (a fictitious network, MGMT VLAN 10 with 192.168.10.0/24) and fills in
the manager name, uplink, admin user and your management access.

```bash
tools/new-site.py site --name cm1 --uplink ether1 --user <your-user> --mgmt-extra <admin-pc>/32
```

* Result: the directory `site/` with all data files, a `STAND.md` with the next steps (what you have to adapt before
  use) and a `bootstrap-manager.rsc` with a filled-in head.
* `--mgmt-extra` may occur several times. `--force` also writes into a non-empty directory.
* `--lang de|en` chooses the language of the messages (without: `CFM_LANG`, otherwise German with a German locale,
  otherwise English); it is stored in `site/lang` and applies to `upload-seed.sh`.
* Continue with the `STAND.md` and the admin guide, section 6.1.
* `--from <dir>/wizard.json` creates the site from the answers of the configuration wizard ([`wizard/`](#wizard)):
  the same files as its ZIP, plus `ONBOARDING.md`. Language and date come from the file; without a directory it is
  named like the site. The generator lives in `tools/sitewizard.py` (tests: `tools/sitewizard-test.py`).

## `rsc-check.py`

Finds known RouterOS pitfalls in scripts, without a device: `[` at the beginning of a line, escapes in function
arguments, `:return` in `:onerror`, empty arrays after `:global`, values that `:deserialize` reinterprets, files over
60 KB, log messages with umlauts (arrive in the syslog as `?`) and more.

```bash
tools/rsc-check.py              # all .rsc files in the repo
tools/rsc-check.py site/        # your overlay
tools/rsc-check.py --rules      # all rules with an explanation
python3 tools/rsc-check-test.py # tests of the check script
```

* Output per finding: `file:line: ERROR [rule] explanation` (or `NOTE`; German `FEHLER`/`HINWEIS`), at the end a
  summary. With errors the return value is 1.
* If a finding is intended, write `# rsc-check: erlaubt <rule>` in the line above.
* In an overlay the 60 KB limit applies only to files that `upload-seed.sh` uploads (top level, `hosts/`, `roles/`,
  `lib/`, `meta/`); exports as a note, e.g. under `ist/`, are checked only against the other rules.
* The script replaces neither `:parse` nor the lab: it does not see whether a command exists on the device.

## `release-check.py`

Checks before a push or release whether site data is in the public part of the repo (DG1.5). It reads the patterns
from the local overlays `site-*`: MAC addresses, serial numbers, device names (inventory, hostfiles), domains, webhook
IDs, WireGuard keys, private networks and the site names themselves.

```bash
tools/release-check.py                    # tracked files + commits since the last tag (without a tag: since origin/main)
tools/release-check.py --since v0.9.0     # commits from another revision
tools/release-check.py --tree-only        # only the tracked files
python3 tools/release-check-test.py       # tests with an invented overlay
```

* Output per match: file and line (or commit and file) and the kind, e.g. `docs/x.md:12: network (Overlay 2)`. It
  never names the value found or the name of the overlay: the output may go into a ticket. With matches the return
  value is 1.
* General values do not count: what is in the template `cfm/work/*.rsc` or in the lab, factory networks
  (192.168.88.0/24 etc.), examples, domains of vendors and services. Further general values go into
  `tools/release-check.allow` (public, so never real site data).
* It deliberately does not check older history (two old finds are classified as uncritical).
* `--release` additionally checks the translations (`doc-sync.py check --release`) and prints the list for "Known
  issues".

## `i18n.py`

The code under `cfm/work/` and `bootstrap/` contains no message texts but markers like `{%APL012 host=$h%}`
(DG1.7.2). The texts are per language in `cfm/i18n/<language>.tsv` (`ID`, flag `L` = log message with `cfm-<ID> `
in front, text with `{placeholders}`); feature modules bring their own tables (`lib/<role>.<feature>.<language>.tsv`,
IDs with X).

```bash
tools/i18n.py check                        # check tables and all markers (also CI and pre-commit)
tools/i18n.py text --lang en APL033 free=1 req=2   # text of an ID; --re/--ere as a grep pattern (lab)
tools/i18n.py expand --lang de cfm/work/lib/agent.rsc   # one file with the texts inserted
tools/i18n.py catalog                      # rewrite docs/<language>/messages.md (--check: current?)
tools/i18n.py embed                        # renew the text blocks of the single-file tools (0.9.1)
python3 tools/i18n-test.py                 # tests of the generator (also in the GitHub Action)
```

* New message: enter the ID in both tables (next free number of the area, never reuse an old one), set the marker in
  the code, call `check` and `catalog`.
* Copying a file from the source tree directly onto the manager no longer works: `$cfmRelease` rejects files with
  markers. Upload with `upload-seed.sh`, single files with `expand`.
* Tools use the same tables (areas `T..`, shared texts `TOL`): shell scripts with `. tools/i18n.sh` and
  `t <ID> name=value`, Python with `i18n.translator(i18n.tool_lang(...))`. Longer templates are per language in
  `tools/templates/` (e.g. `STAND.<language>.md` for `new-site.py`).
* Tools that run as a single file on another host (NetBox script, PVE, Home Assistant, certificates, `cfm-git-sync`,
  `cfm-lease.sh`) do not find the tables there. Between `# --- cfm-i18n:` and `# --- cfm-i18n end ---` they carry a
  generated block with the texts of their IDs in all languages and `T(ID, name=value)` (shell: `$(T ID name=value)`).
  After a change to the tables or new IDs call `tools/i18n.py embed`; `check` reports an outdated block.
* Comments in the code are English. In the templates (`cfm/work/*.rsc`, `hosts/`, `cfm/meta/`, head of the bootstrap) they are
  in both languages: whole lines `#de …` and `#en …`, behind code `;#de … ;#en …`. The generator only keeps the language of
  the site, `check` reports missing ones (DG1.7.4).

## `release-build.py`

Builds the release archives (DG1.7.2), one per language: `dist/cfm-<version>-<language>.tar.gz` plus `SHA256SUMS`.
The archive contains code and bootstrap with the texts inserted, `install.html` of the bookmarks in the language, the
tools with all tables and the docs in all languages; never a `site-*`.

```bash
tools/release-build.py --ref v0.9.0        # from the tag (git archive), version from lib/mgr-version.rsc
tools/release-build.py --worktree --version 0.9.0-test   # trial from the working tree, before the commit
```

* Checks per archive: no marker left, no file under `work/` over 60 KB, no `site-*`. On an error exit 1, no archive is
  created. It uploads nothing and sets no tag.
* Release procedure: [RELEASE.md](../docs/de/RELEASE.md) (German).

## `doc-sync.py`

Tracks bilingual documents per section (DG1.7.1): if a section changes in one language, it reports that the other
version needs updating. Which documents belong to it and the state of the last confirmation per section are kept in
`docs/i18n-sync.json`. Both versions need the same headings (level, number, order).

```bash
tools/doc-sync.py check                    # what is open? (also: skeleton differs, broken links, code blocks)
tools/doc-sync.py status                   # per document: equal / open / marked
tools/doc-sync.py ok admin-guide 8.7      # section updated or only corrected: confirm
tools/doc-sync.py ok admin-guide 8.7 --only de  # confirm only the German correction, translation pending
tools/doc-sync.py mark admin-guide 8.7 en # English "Possibly outdated" with a link to the German version
tools/doc-sync.py stub admin-guide en docs/en/admin-guide.md   # create a new language as a skeleton
python3 tools/doc-sync-test.py             # tests
```

* Section number = number of the heading; without a number the parent number and position (`8.6/2`).
* Whitespace, line breaks and pure renumbering do not count as a change.
* Code blocks should be the same in all languages except for comments. The script names differences until you confirm
  them with `ok`, translated example names are fine; mark diagrams and example output as
  ` ```text `, those are translated.
* An open section with a notice (`mark`, `stub`) is allowed for a release and is listed under "Known issues"; `ok`
  removes the notice again.
* `test-status`: the English version contains only the overview, the devices and the open items; the other
  sections only link to the German version. If they change in German, confirm with `ok test-status <nr>`.

## `git-hooks/pre-commit`

Checks the staged `.rsc` files with `rsc-check.py --staged` before every commit and blocks the commit on errors. For
changed `.md` files it reports open translations (`doc-sync.py check --hook`) but lets the commit through.

```bash
git config core.hooksPath tools/git-hooks    # once per clone
git commit --no-verify                       # in exceptional cases without the check
```

On GitHub the action `rsc-check` (`.github/workflows/rsc-check.yml`) additionally checks every push – besides
`rsc-check.py` also the tests of the other tools (`wifi-sign.py`, QR encoder, `upload-seed.sh`, `wlan-btm.py`,
`new-site.py`). An error aborts the following steps; look at the first red step in the log of the action.

## `editor/`

Three tools for WebFig that work via the REST API of the same address. They are started via a fixed bookmark "cfm"
(DT3.2) that loads their code from the device. Nothing is loaded from the internet.

* **cfm-Editor** (DT3.1): edit site data on the manager, check, diff to the release, dry run, release to ring 0
  (without a note only after confirmation), promote, status, print the Wi-Fi sign (DT3.4.1, passphrase from the
  vault), channels and transmit power of the APs, Wi-Fi scan with "apply proposal" in `wifi.rsc` (DT3.5). Log in with
  a user of the group `full`.
* **cfm-Monitor** (DU2.2, DU1.4; formerly cfm-WLAN): tab Wi-Fi with the clients per AP live and roaming as a timeline
  (in WebFig of the CAPsMAN, read permission is enough); tab search finds devices by MAC, IP, name, port, AP or SSID
  (`$cfmFind`, in WebFig of the manager, group `full`).
* **cfm-DNS** (DN3.2): DNS self-service in WebFig of a router with `self` in `dns.rsc` – blocked names of the last
  minutes, most frequent queries, "request unblocking". The user `dns` sees only its own device, an admin all and
  makes unblockings permanent. For the clients: pass on `install.html`, drag "cfm", open WebFig of their own gateway.

How to set them up:

1. Open `tools/editor/install.html` in the browser (as a local file) and drag the button "cfm" into the bookmarks bar
   once.
2. Open WebFig (`http://<IP>/webfig/` of the manager or the CAPsMAN), click "cfm" and log in (the password manager
   fills in the WebFig credentials). On the manager you choose editor or monitor, on the CAPsMAN the monitor starts
   right away, on a router cfm-DNS. The browser remembers the login until it is closed. Requirement: service `www`
   (or `www-ssl`) in `services`.

`tools/editor/build.py` puts the code into `cfm/work/web/` (and builds `install.html`). After a change to
`cfm-editor.js`, `cfm-qr.js` (QR encoder of the Wi-Fi sign, test: `tools/editor/cfm-qr-test.py` with gjs and libzbar),
`cfm-radios.js` (apply a channel proposal in `wifi.rsc`, test: `tools/editor/cfm-radios-test.py` with node),
`cfm-diff.js` (line diff for the notice "changed on the manager", test: `tools/editor/cfm-diff-test.py` with gjs or
node; browser test of the notice: `tools/editor/cfm-editor-browser-test.py` with Firefox headless), `cfm-monitor.js`
or `cfm-dns.js`: `build.py`, upload with `upload-seed.sh`, release – the bookmark stays. Never change the files in
`cfm/work/web/` by hand: `build.py --check` reports if they do not match the source (also runs in the pre-commit
hook). For devices with a framework version without `web/`, `install.html` still contains the complete bookmarks of
cfm-Monitor and cfm-DNS (code in the bookmark, drag again after every version); the cfm-Editor is only available via
"cfm" (DT3.1.4). You can delete old bookmarks "cfm-Editor", "cfm-Monitor" and "cfm-WLAN" afterwards. More in the
admin guide, 8.1, 9.7, 8.8.

## `wizard/`

The configuration wizard (TODO 113, admin guide 6.5): open `site-wizard.html` in the browser, enter network,
devices, cabling and Wi-Fi, download the site as a ZIP. Existing devices come from `/export terse` of the devices or
as a NetBox export ([`netbox-export.py`](#netbox-exportpy)). The page runs without network and without Python.

* `site-wizard.html` is built: `build.py` combines `wizard.html` (frame, CSS), `wizard-core.js` (checks, generator,
  plan, ZIP, export reader) and `wizard-ui.js` (interface) with the templates of the repo – example data from
  `cfm/work`, inventory header, `templates/STAND.<lang>.md`, `bootstrap-manager.rsc` per language and the texts
  `WIZnnn`. After changes to one of these sources run `tools/wizard/build.py` and commit the built file as well;
  `build.py --check` verifies this (pre-commit hook, CI).
* Beginner path (1.0): quick start on the start page (`quickstart()` in `wizard-core.js`, UI only, no Python
  counterpart) and the "Simple" mode (switch at the top right, remembered in the browser). Anyone who already has a
  state in the browser starts with "All options". Values you have set stay visible in "Simple" mode as well.
* `wizard-core.js` and `tools/sitewizard.py` (for `new-site.py --from`) are two versions of the same generator.
  `wizard-test.py` checks that they produce byte-identical files from the same `wizard.json` (in node, otherwise
  Firefox or Chromium headless), plus the operation of the page including the quick start, the ZIP and reading exports (Firefox, otherwise Chromium). In the lab:
  `chr-lab/e2e-wizard.sh`.

## `rescue-kit.py`

Builds the emergency kit for the case that a device loses its configuration and the network is down (admin guide 12). The data
is already there: after every apply the manager collects the status and export of every device under `state/`.

```bash
tools/rescue-kit.py --manager <user>@<manager> --out site/rescue-kit                 # only the folder on the PC
tools/rescue-kit.py --manager <user>@<manager> --out site/rescue-kit --to-devices    # also the script on every device
tools/rescue-kit.py --state <dir> --out site/rescue-kit                              # from a copy, e.g. cfm-git-sync
```

* **`index.html`:** instructions, devices, VLANs and ports with what is connected to them. Works without a network and can be
  printed. In case you do not get in as `admin`, every device also has the command for Netinstall with its packages, a CHR does not.
* **`<device>.rsc`:** name, ports, bridge with VLANs, management address and the user `cfm` with the public keys of the
  managers. It changes nothing if a configuration of cfm is still running on the device. Router functions and Wi-Fi are
  missing, they come back with the backup.
* **`--to-devices`** puts the script on every device as `cfm/rescue.rsc`, on devices with a folder `flash` as
  `flash/cfm/rescue.rsc`. For this you need a user with an SSH key and group `full` on every device (`--device-user`,
  otherwise the same as with `--manager`).

Only ports, bridge, VLANs, management address and public keys go from the export into the kit, no passwords. It does show the
structure of your network though, so do not store it publicly. The tool ends with 0 if everything worked; if a device is missing,
it names it and ends with 1. More options: `--title`, `--port`, `--base`, `--lang`. Tests: `tools/rescue-kit-test.py`, in
the lab step 20 of `e2e.sh`.

## `upgrade-mirror.py`

A mirror for the built-in RouterOS update (DV1.5). With it devices that have no internet themselves (e.g. in the MGMT
VLAN) update from your computer.

```bash
sudo tools/upgrade-mirror.py 7.24.5     # listens on port 80, fetches files from MikroTik when needed
```

Then on the manager `$cfmUpgrade ver=7.24.5 host=<device> via=mirror mirror=<IP of your computer>`. Once the update
is through, stop the mirror with Ctrl+C.

* `--prefetch arm64:routeros,wifi-qcom mmips:routeros` loads in advance (e.g. while you still have internet),
  `--offline` then takes only the cache (`--dir`, default `~/.cache/cfm-upgrade-mirror`).
* Port 80 already in use (e.g. Apache)? `--export /var/www/html` writes the files statically into it. Delete
  `routeros/` there again afterwards.
* Without root: `--port 8080` and a forward from port 80 to it; `--bind <IP>` listens only on one address.
* The devices must reach your computer on port 80 (firewall of the computer). The packages are signed by MikroTik,
  RouterOS checks that when installing.
* Checksums (DV1.4.1): for every package the mirror also fetches `<package>.npk.sha256` from MikroTik and discards a
  package whose SHA-256 does not match. Without a checksum (offline, not in the cache) it warns and checks only the
  NPK signature; so put it next to packages you place by hand (`npk-verify.py --save`).

## `npk-verify.py`

Checks RouterOS packages before you put them on the manager (`cfm/pkg/<ver>/`, manager without internet) or into the
mirror's cache (TODO 37, DV1.4.1): NPK signature (for `all_packages-*.zip` the zip header) and SHA-256 against the
checksum MikroTik places next to every package.

```bash
tools/npk-verify.py ~/Downloads/routeros-7.25.2-arm64.npk ~/Downloads/wifi-qcom-7.25.2-arm64.npk
tools/npk-verify.py --save pkg/7.25.2/          # directory; store fetched checksums next to the files as .sha256
tools/npk-verify.py --offline --strict pkg/     # only checksums next to the files; no checksum = error
```

* The checksum comes from `<file>.sha256` next to the file, otherwise from `download.mikrotik.com/routeros/<ver>/`
  (version from the file name); `--offline` fetches nothing.
* Per file `ok`, `WRONG`, `no NPK signature` or `unchecked`; exit code 1 on `WRONG` or a missing signature, with
  `--strict` also on `unchecked`.
* The manager itself only checks the NPK signature when downloading: RouterOS cannot compute SHA-256 in a script
  (`:convert transform=` only knows `md5` and `sha512`).

## `rf-others.py`

Puts together the entries for `wifi.rsc` `others` (TODO 51, DW3.5.1): other radio networks in the 2.4 GHz band that
`$cfmWifiScan` takes into account for the channel proposal. Without a file it asks per network (type, channel,
energy, next to which AP); with a file it reads channel and energy itself:

```bash
tools/rf-others.py --overlay site-x                         # interactive, APs of the site to choose from
tools/rf-others.py --z2m configuration.yaml --near ap1      # Zigbee2MQTT (also bridge/info as JSON)
tools/rf-others.py --zha config_entry-zha.json --near ap2   # ZHA diagnostics from Home Assistant: channel, energy in %
tools/rf-others.py --ot ot-ctl.txt --key otbr               # output of "ot-ctl channel" and "ot-ctl scan energy"
```

The output is the line `"others"={…}` for `wifi.rsc` and per network the value for the energy field of the wizard.
Where the values are in Zigbee2MQTT, ZHA and OpenThread: admin guide 9.5 ("Finding the values").

## `pcap-targets.py`

*Called `pcap-ziele.py` up to 0.9.1; old name and option `--liste` (now `--list`) are gone since 1.0.*

A device is to go into a zone without internet (e.g. IoT), but needs its cloud. You can permit it with an `allow` list
in `global.rsc` (admin guide, `policy`/`allow`) – before that you have to know which names and ports the device
talks to. The script reads a capture for that.

1. Record a capture while the device works (operate the app, start a program), preferably for a few hours: on a
   Fritz!Box under `http://fritz.box/html/capture.html` the interface the device is attached to (Wi-Fi or LAN) – the
   capture is a download in the browser and breaks off as soon as the computer changes networks. Better on the cfm
   router: `$cfmSniff host=<router> lease=<name> duration=12h` on the manager (admin guide, DU2.3) captures only this
   device, the manager stores the file under `sniff/` (`scp <user>@<manager>:cfm/sniff/<file>.pcap .`).
2. Evaluate:

```bash
tools/pcap-targets.py mitschnitt.eth --leases site/leases.rsc        # which devices are in it?
tools/pcap-targets.py mitschnitt.eth --mac 02:00:00:00:00:AA --list iot-geraet
```

Per device you see the DNS queries, the connections to the internet (port, address, name from DNS, TLS or HTTP) and
in the LAN, at the end a proposal like `"iot-geraet"={"api.example.com:tcp/443"}`. Check it: entries with an IP
instead of a name can change. Reads pcap (also the "modified" one of the Fritz!Box) and pcapng, also aborted `.part`
files, without third-party packages. Encrypted QUIC (`udp/443`) shows only the address, the name then from the DNS
queries.

## `wlan-btm.py`

A client sticks to a weak AP although `steer` (DW2.4) should make it change. The AP sends suggestions to change (BSS
Transition, 802.11v) only to clients that report this in their association. The script reads a capture from the air
and shows it per client – plus 802.11k, FT, the AKMs and the sequence (association, disconnect with reason,
transition suggestions with answer).

1. Capture on a free radio in the channel of the AP (it does not transmit as an AP meanwhile):
   `/interface/wifi/sniffer wifi1 pcap-file=btm pcap-size-limit=20000000 duration=4m filter="type == 0 && subtype != 8"`
   (only management frames without beacons), fetch the file via `scp`. Or as a stream: `stream-address=<computer>` and
   on the computer `tcpdump -i <if> -w btm.pcap udp port 37008`. On a radio managed by the CAPsMAN, RouterOS rejects
   the sniffer (`failure: not allowed`, 7.25.1); first `/interface/wifi/cap/set enabled=no` – the radio then also hears
   foreign frames on its channel in monitor mode, but only within radio range: put the device close to the client.
2. During the recording switch Wi-Fi off and on again on the client – only the association request shows the
   capabilities.
3. Evaluate:

```bash
tools/wlan-btm.py btm.pcap --mac 02:00:00:00:00:AA     # one client
tools/wlan-btm.py btm.pcap                              # all that associate in the capture
```

The summary shows every version of the capabilities separately – per source (association request, directed probe
request, wildcard probe) and SSID, with count and time. Phones send different extended capabilities depending on the
probe (an Android phone: directed probes without the BTM bit, wildcard probes with it); the verdict ("→ …") is
therefore based only on the (re)association request per SSID. The script names FT and AKM only there – probe requests
carry no mobility domain. If the association request is missing, the last line says so. If it says "reports NO
BSS Transition", only a disconnect threshold (`drop`/`join`/`hold`) helps for this client.
`--all` shows every management frame of the clients (otherwise probe requests only summarized), `--probe` the
capabilities from probe requests also without `--mac` (random MACs of the phones then appear individually).
With PMF (WPA3) the transition suggestions themselves are encrypted – the script then shows only time, direction and
length. Reads pcap/pcapng with 802.11, radiotap (with signal) or TZSP; standard library only.

## `wifi-sign.py`

A sign to put up, e.g. for the guest Wi-Fi: A4 PDF with a heading (German and English), QR code (about 12 cm, the usual
format `WIFI:T:…;S:…;P:…;;` – iOS and Android connect directly from the camera), below it SSID and passphrase for
typing (monospace, `0/O` and `l/1` distinguishable). The SSID comes from `wifi.rsc` of the overlay, the passphrase from
the vault of the manager (`cfm:psk.<key>`, via SSH) or hidden from the keyboard:

```bash
tools/wifi-sign.py --overlay site --ssid guest --manager <user>@<manager> -o ~/gast-wlan.pdf
tools/wifi-sign.py --overlay site --ssid guest                    # ask for the passphrase
tools/wifi-sign.py --name Cafe --sec none                         # open network, without a passphrase
```

Options: `--title "Gäste-WLAN|Guest Wi-Fi"` (two lines), `--hint "…"` (line at the bottom), `--hidden` (SSID not
broadcast), `--passphrase-stdin` (passphrase from a pipe), `--port` (SSH port of the manager). Type in the QR code:
`WPA` for WPA2 and mixed WPA2/WPA3, `SAE` only for pure WPA3. The PDF contains the passphrase and is created with
permissions `0600` – do not put it into the repo, create it anew after a password change. Needs `python3-segno` and
`python3-cairo` (Debian/Ubuntu). Tests: `tools/wifi-sign-test.py`. The same sign without Python: button "Wi-Fi sign"
in the cfm-Editor (DT3.4.1).

## `netbox-compare.py`

Compares the planning in NetBox with cfm and the devices (TODO 55, DT2.3, admin guide 11.7). NetBox is the planning
state, cfm stays in charge: the tool changes nothing, neither in NetBox nor in the site data, it only reports. Up to
0.9.0 it was named `netbox-abgleich.py` (forwarding up to 0.9.x, removed in 1.0.0).

```bash
NETBOX_TOKEN=… tools/netbox-compare.py --netbox https://netbox.example --site <slug> --manager admin@192.168.10.2
tools/netbox-compare.py --netbox … --site … --token-file ~/.netbox-token --state <verz>   # state/ is local
tools/netbox-compare.py --plan plan.json --state <verz>                                  # without NetBox
```

* With `--manager` the tool starts `$cfmNetbox` on the manager (evaluates the site data, default: last release,
  `--ver 0` = `work/`) and fetches via SFTP `state/netbox.json` and per device `state/<name>/netbox.json`,
  `status.dat` and `export.rsc`. For that you need an SSH key on the manager as with `pull-site.sh`.
* Compared are devices (serial number, model, `cfm_role`, MGMT IP), ports (present, profile `cfm_port` or
  `cfm_port_default`, 802.1Q mode, bond), cables (NetBox ↔ `links` in the hostfile ↔ LLDP/MNDP), VLANs, prefixes,
  IP addresses (MGMT, gateways/VIPs, fixed leases, WireGuard and all addresses on the devices) and tunnels of the site
  coupling.
* Output per area: `✘` deviation, `!` note, with `--all` also `·` info (e.g. addresses that exist only in NetBox).
  `--json` prints the findings as JSON (per finding `area` = `devices`/`ports`/`cables`/`vlans`/`prefixes`/`ips`/
  `tunnels`, `kind` = `deviation`/`note`/`info`, `object`, `text`; up to 0.9.0 German keys), `--save-plan <file>`
  stores the plan read. Exit code 0 without a deviation, 1 with, 2 on an error.
* `--port` (SSH) and `--base flash/cfm` as with `upload-seed.sh`.
* `--save-plan <file>` without `--state`/`--manager`: only read NetBox and save the plan (test of token and access,
  also before `$cfmNetbox` is on the manager).
* `--read-only [--key <file>] [--known-hosts <file>]`: fetch intended and live state as user `cfm-netbox` (read only,
  `global.rsc` `netbox`; the script `cfm-netbox-run` outputs the files, no SFTP; always the last release, the manager
  knows the location). This is how the custom script in `tools/netbox/` calls it.
* Create the token (read-only) and store it: admin guide 11.7. `--ca <pem>` for a NetBox with its own certificate,
  `--insecure` does not check the certificate.
* `--vlan-group <slug>`: VLANs from a VLAN group instead of the site. Tokens with `nbt_` (NetBox 4.5) go as Bearer,
  older ones as `Token`. Standard library only; tests: `tools/netbox-compare-test.py`.

## `netbox-import.py`

One-time initial import cfm → NetBox (TODO 55 building block 2, DT2.3, admin guide 11.7): creates in NetBox what is
missing there, so that planning can then happen there and be compared with `netbox-compare.py`.

```bash
tools/netbox-import.py --site <slug> --manager admin@192.168.10.2 --save-plan plan.json   # only the plan
tools/netbox-import.py --site <slug> --state <verz> --netbox https://netbox.example --token-file <rw-token>   # dry run
tools/netbox-import.py … --write                                                          # create
```

* Sources as with the comparison (`--manager` starts `$cfmNetbox`, or `--state`; `--ver`, `--port`, `--base`).
* Without `--netbox`: only the plan from cfm (summary, notes on what was skipped, with `--save-plan` as a file in the
  format of the comparison). With `--netbox` without `--write`: dry run, NetBox is only read, `+` = would be created,
  `~` = would be completed. `--write` needs a token with write permission.
* Existing data stays, only empty fields are filled; a second run creates nothing. The site is created if it is
  missing. NetBox 3.7 to 4.6 (`device_role`/`role`, `content_types`/`object_types`, prefix `site`/`scope` from 4.2,
  tunnels with encapsulation WireGuard from 4.0, before that `ip-ip`).
* `--vlan-group`, `--ca`, `--insecure` as with the comparison. Tests: `tools/netbox-import-test.py` (NetBox in memory,
  round trip import → comparison without deviation).
* Networks used by several sites: `--vrf <name> --vrf-net <cidr>` (several times) puts them including addresses into a
  VRF (DT2.6); without the option a prefix of another site stays untouched.
* Regularly (DT2.4): `--live` maintains only live fields (`cfm_live_ros`, `cfm_live_seen`, `cfm_live_neighbor`;
  empty serial number), shows new objects and the
  deviations of the plan; `--live --adopt-plan` creates new objects and fills empty plan fields; `--overwrite` (with
  `--write` or `--live --adopt-plan`) also replaces differing plan values with those from cfm (DT2.9, lines `≠`).
  `--read-only --key … --known-hosts …` as with the comparison (user `cfm-netbox`). Exit code 1 on deviations.

* If a device type is missing in NetBox, the import creates it with interface templates from the ports of the first
  device. `--type-yaml <directory>` writes a draft for the device type library per new type (also in the dry run).

## `wg-client-setup.sh`

Creates the WireGuard connection to the admin network as a NetworkManager connection (Linux, needs `nmcli`; `genkey`
creates the key with `wg` from `wireguard-tools`, without the package with OpenSSL). This takes two steps, because
each side needs the public key of the other:

```bash
tools/wg-client-setup.sh genkey      # 1. create the key, public key into wireguard.rsc (peers)
                                     #    then $cfmRelease; /interface/wireguard/print shows the router's key
tools/wg-client-setup.sh connect --name cfm-mgmt --endpoint <öffentliche-IP>:13231 \
  --server-pubkey <KEY-DES-ROUTERS> --address 192.168.250.2/32 \
  --allowed-ips 192.168.250.0/24,192.168.10.0/24     # 2. create the connection
nmcli connection up cfm-mgmt                         # connect
```

`genkey` stores the key under `~/.config/wireguard/<name>.key` (`--keyfile` changes that, likewise with `connect`);
`--keepalive 25` keeps the connection open behind NAT. The address matches `peers.<name>.addr` in `wireguard.rsc`.
With VRRP the endpoint is the VIP of the WAN VLAN, the key is the same on all routers. More in the admin guide,
section 10.4.

## `git-host/cfm-git-sync`

External backup (DS2.4): after release, rollback, promote, audit, onboarding, vault backup and new device exports the
manager calls this script on a Linux server via SSH. It fetches the state via SFTP and commits it into a Git repo,
optionally with `git push`.

* Setup once, step by step in the head of the script: user `cfm` on the server, key of the manager as a forced command
  in `~cfm/.ssh/authorized_keys`, an SFTP user `cfm-git` on the managers, `/etc/cfm-git-sync.conf`, in `global.rsc`
  `"hook"={"host"=…;"user"="cfm"}`.
* It only fetches versions under `archive/` that are missing in the repo or have changed.
* RouterOS waits 60 s at most for an answer. If a run takes longer than `WAIT` (20 s), it goes on in the background. If it
  fails there, the next call reports it; the last error is in `<REPO>.err`. A failed `git push` is made up for by the next
  run.
* By hand on the server: `cfm-git-sync manual`. Admin guide, section 11.10.

## `home-assistant/cfm_ssid.py`

Switches a switchable SSID (DW4.1, DW4.2, e.g. the guest Wi-Fi) from Home Assistant and queries its state (on the
Wi-Fi interfaces) and the connected clients. It talks directly to the RouterOS API of the CAPsMAN.

```bash
cfm_ssid.py guest on | off | state | until | clients
```

The credentials are in `cfm_ssid.json` next to the script. Integration into Home Assistant, test and troubleshooting:
[docs/en/home-assistant.md](../docs/en/home-assistant.md).

## `home-assistant/cfm_port.py`

Switches a switchable port (`portSwitch` in the hostfile, DP1.4.1, e.g. the docking station) from Home Assistant
between `normal` and `alt` and queries the state. It talks to the RouterOS API of the device with the port, with the
same user as `cfm_ssid.py`.

```bash
cfm_port.py 192.168.10.30 dock normal | alt | state
```

Sits next to `cfm_ssid.py` (uses its API client and `cfm_ssid.json`). Integration into Home Assistant:
[docs/en/home-assistant.md](../docs/en/home-assistant.md), section 8.

## `home-assistant/cfm_fleet.py`

Reads the fleet state from the script `cfm-fleet` (TODO 99, DU4.5) via the RouterOS API from the managers and prints
it as one line of JSON for a `command_line` sensor: per device silent, release, apply, RouterOS version, update,
license, plus the open messages. Queries all managers given and takes the newest state.

```bash
cfm_fleet.py 192.168.10.2,192.168.10.3        # or "managers" in cfm_ssid.json
```

Sits next to `cfm_ssid.py` (uses its API client and `cfm_ssid.json`). Tests: `cfm_fleet-test.py`. Integration into
Home Assistant: [docs/en/home-assistant.md](../docs/en/home-assistant.md), section 9.

## `chr-lab/`

The test lab starts RouterOS as virtual machines and plays through whole sequences (enrollment, release, rollback,
onboarding, VRRP, MLAG …). Guide: [chr-lab/README.md](chr-lab/README.md).

## `cfm-lease.sh`

Register a fixed lease from outside (TODO 102, DN1.3, admin guide 11.8): calls the script `cfm-lease` on the primary
manager, via SSH as user `cfm-lease` (key, `global.rsc lease.from`) or with `-r` via REST (`/rest/execute`, password
in `CFM_LEASE_PW`, `lease.rest="yes"`).

```bash
tools/cfm-lease.sh -k ~/.ssh/cfm-lease cfm-lease@192.168.10.2 add name=web1 vlan=30        # the manager chooses MAC and IP
tools/cfm-lease.sh -k ~/.ssh/cfm-lease cfm-lease@192.168.10.2 add name=cam2 vlan=40 mac=02:00:00:00:00:41 ip=60 acme=yes
tools/cfm-lease.sh -k ~/.ssh/cfm-lease cfm-lease@192.168.10.2 del name=web1
CFM_LEASE_PW=… tools/cfm-lease.sh -r -c ca.pem cfm-lease@manager.example.net list vlan=30
```

Output: `LEASE ok vlan=… name=… mac=… ip=…`, `RELEASE v<N>` or `RELEASE no (<reason>)`, possibly `CNAME …`, at the end
`RESULT ok` (exit code 0) or `RESULT error: …` (1). For
Proxmox: `tools/pve/`.

## `netbox-adopt.py`

Up to 0.9.0 `netbox-uebernahme.py` (forwarding up to 0.9.x, removed in 1.0.0). Opposite direction to `netbox-import.py`
(TODO 55, DT2.5, admin guide 11.7): plan from NetBox as a unified diff against a site overlay –
`ports`/`portDefault`/`links` of the hostfiles, leases with DNS names and MAC, new VLANs as a comment, LAGs as `bonds`
in the hostfile or as an MLAG bond in `mlag.rsc`, tunnels `wg-site-*` as a comment in `wireguard.rsc` (DT2.9).

```bash
tools/netbox-adopt.py --overlay site-a --netbox https://netbox.example --token-file <ro-token> --site <slug>
tools/netbox-adopt.py --overlay site-a --plan plan.json        # plan from netbox-compare.py --save-plan (without leases)
tools/netbox-adopt.py … --diff-file vorschlag.diff | --write
```

Nothing is deleted, comments and order stay; exit code 0 = nothing to do, 1 = proposal, 2 = error.
Tests: `tools/netbox-adopt-test.py`.

## `netbox-export.py`

Outputs the planning of a site from NetBox as `wizard.json` for the configuration wizard (DT2.11): devices with
`cfm_role`, port profiles, cables as uplink and peer, VLANs, MGMT network. The same as custom script *cfm-Export* in
NetBox ([netbox/README.md](netbox/README.md)).

```bash
tools/netbox-export.py --netbox https://netbox.example --token-file <ro-token> --site <slug> -o wizard.json
tools/netbox-export.py --plan plan.json -o wizard.json     # plan from netbox-compare.py --save-plan
```

Cables count only on trunk-like ports (not `wan`, not `access`); the root is the existing network (devices without
`cfm_role`), otherwise the primary manager. The wizard does not take over LAGs (note, afterwards `netbox-adopt.py`).
Tests: `tools/netbox-export-test.py`.
