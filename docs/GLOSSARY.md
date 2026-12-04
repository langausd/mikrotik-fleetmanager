# Glossary (English / German)

Fixed terms for the English and German documentation (DG1.7, TODO 108). Translations use exactly these words, so a
reader can switch between the two versions. RouterOS terms follow MikroTik's English documentation (bridge, VLAN
filtering, CAPsMAN, WebFig, Netinstall) and are never translated. Commands, file names, keys of the site data,
decision IDs (DG1.6) and section numbers (8.23) stay the same in both languages. Messages, output and web interfaces
of the framework: the English documentation quotes them already in English, although the framework writes them in
German until `1.0.0`; the table [Framework output](#framework-output) lists each pair and is the source for the English
text table of TODO 108.

*Status: approved 2026-12-04 (maintainer). New terms are added here before they are used in a translation.*

## Style

| | English | German |
|---|---|---|
| Address | "you", neutral and direct | „du“, klein geschrieben |
| Project | mikrotik-fleetmanager (project), cfm ("config manager", the part on the devices) | gleich |
| `cfm:<key>` on an object | config-managed | verwaltet |
| Spelling | American (behavior, neighbor), like MikroTik's documentation | |
| Examples in code blocks | unchanged (`drucker`, `beispiel.de`), so that `doc-sync.py` can compare the blocks; examples in running text may be adapted | |

## Terms

| English | German | Note |
|---|---|---|
| fleet | Flotte | |
| site | Standort | also "Site" in German (`site-*`, Site-Daten) |
| site data | Site-Daten | the `.rsc` files describing one site |
| overlay | Overlay | local directory `site-<name>/` with a site's data |
| site template | Vorlage | the shipped example site data in `cfm/work/*.rsc` a new site starts from (`new-site.py`); not "config template" (sounds like the role code) |
| custom template | eigenes Template | own role/feature code (chapter 11) |
| manager | Manager | |
| primary manager, primary | Primary-Manager, Primary | |
| backup manager | Backup-Manager | |
| mirror | Spiegel | backup manager's copy of the primary |
| working copy | Arbeitsstand | `cfm/work/` on the manager |
| archive | Archiv | `archive/v<N>/`, frozen versions |
| manifest | Manifest | `live/m/<serial>.mf` |
| Git backup | Git-Sicherung | `hook` |
| release (of the site data) | Release | `$cfmRelease`: a frozen version of the site data on the manager |
| framework release | Framework-Release | Git tag `vX.Y.Z` with release notes (RELEASE.md) |
| rollout | Rollout | |
| ring | Ring | canary rings 0 → 1 → 2 |
| soak time | Wartezeit (`ringSoak`) | before a version moves up a ring |
| promote | freigeben (`$cfmPromote`) | |
| agent | Agent | runs on every device |
| apply | Apply | one run of the agent that imports the data |
| audit | Audit | `$cfmAudit` |
| device key | Geräteschlüssel | |
| secret push | Secret-Push | |
| maintenance window | Wartungsfenster | |
| role | Rolle | |
| hostfile | Hostfile | `hosts/<name>.rsc`, one word like in German |
| inventory | Inventar | |
| vault | Vault | |
| secret | Secret | |
| passphrase | Passphrase | |
| reconciler | Reconciler | |
| managed / unmanaged | verwaltet / nicht verwaltet | |
| manual change, manual entry | Handänderung, Handeintrag | made on the device outside cfm |
| override | Ausnahme (`cfm-override`) | |
| dry run | Probelauf | `$cfmPlan` |
| safety net | Sicherheitsnetz | |
| watchdog | Watchdog | |
| rollback | Rollback | |
| lock | Sperre | |
| reporting channel | Rückkanal | status and export the manager collects from the devices |
| notification | Benachrichtigung | webhook POST |
| message (log) | Meldung | |
| finding | Befund | result of a check or test |
| check | Prüfung | |
| onboarding | Onboarding | |
| adopt (a device) | (ein Gerät) aufnehmen | |
| existing device | Bestandsgerät | already configured before cfm |
| factory configuration | Werks-Config | |
| device replacement | Gerätetausch | |
| button | Taster | reset/mode button |
| port profile | Port-Profil | |
| switchable port | umschaltbarer Port | `portSwitch` |
| dual-homed | doppelt angebunden | MLAG |
| zone | Zone | firewall zone |
| allow rule | Freigabe | e.g. "allow rules by domain" |
| allow list | Freigabeliste | `global.rsc` `allow` |
| block list, ad list | Sperrliste, Adliste | `dns.rsc` `adlists` |
| unblock | freischalten | DNS self-service |
| self-service | Selbstbedienung | DNS (DN3.2) |
| guest network, guest SSID | Gastnetz, Gast-SSID | |
| site-to-site link | Standortkopplung | |
| local fallback | lokaler Fallback | APs keep sending without CAPsMAN |
| wireless (network) | WLAN | adjective and noun; "Wi-Fi" for the standard (Wi-Fi 7); `wireless` in code = the old RouterOS stack |
| steering | Steering | 802.11k/v |
| reprovision | neu provisionieren | `cfm-reprov` |
| disconnect threshold | Trennschwelle | |
| channel proposal | Kanal-Vorschlag | `$cfmWifiScan` |
| feature module | Feature-Modul | |
| building block | Baustein | `lib/lib.rsc` |
| bookmarklet | Lesezeichen | cfm editor, monitor, DNS in WebFig |
| desired state / actual state | Soll / Ist | NetBox comparison |
| comparison | Abgleich | |
| capture | Mitschnitt | packet capture |
| lab | Labor, Testlabor | CHR lab |
| admin computer | Admin-Rechner | |

## Framework output

Planned English texts of the framework (TODO 108), as quoted in the English documentation. The German column is what
the devices output until `1.0.0`. When the text table is built, it takes these texts; changes go here first.
Command and script names (`cfm-reprov-alle`) stay unchanged until TODO 108 renames them.

| English | German (current output) | Where |
|---|---|---|
| `new: …`, `changed: … field=value`, `removed: …` | `neu: …`, `geändert: … feld=wert`, `entfernt: …` | apply/dry run log (8.2), SSH keys (4.9) |
| `rule block … rebuilt` | `Regelblock … neu aufgebaut` | dry run |
| `… skipped in dry run, N objects from it kept` | `… im Probelauf uebersprungen, N Objekte daraus beibehalten` | dry run, `.post.rsc` |
| `@@ line <old> / <new>` | `@@ Zeile <alt> / <neu>` | `$cfmDiff` |
| `Admin SSH keys alice: 1 new, 0 removed` | `Admin-SSH-Keys alice: 1 neu, 0 entfernt` | dry run, `base` |
| "new" (object in the dry run) | „neu“ | `$cfmPlan` on adoption (7.x) |
| `cfm: primary manager ready` | `cfm: Primary-Manager bereit` | bootstrap |
| `cfm: bootstrap failed: …` | `cfm: Bootstrap fehlgeschlagen: …` | bootstrap |
| "no manager reachable" | „kein Manager erreichbar“ | agent |
| `CAP radio … outdated` | `CAP-Radio … veraltet` | apply on the CAPsMAN (DW4.3) |
| `WARNING` | `WARNUNG` | dry run |
| "no outdated CAPs" | „keine veralteten CAPs“ | `cfm-reprov` |
| `cfm: reprov-alle: <n> CAPs … reprovisioned` | `cfm: reprov-alle: <n> CAPs … neu provisioniert` | `cfm-reprov-alle` |
| `wireless local` | `WLAN lokal` | `$cfmStatus` |
| `not adopted` | `nicht aufgenommen` | `$cfmStatus` |
| "too little space … no job" | „zu wenig Platz … kein Auftrag“ | `$cfmUpgrade` |
| "space missing: … KB free, … KB needed" | „Platz fehlt: … KB frei, … KB nötig“ | `$cfmUpgrade` |
| "window missed" | „Fenster verpasst“ | upgrade job |
| "failed" | „fehlgeschlagen“ | upgrade job |
| "failed: internet offers … instead of …" | „fehlgeschlagen: internet bietet … statt …“ | upgrade via mirror |
| `ok`, `one-sided`, `external`, `new`, `missing` | `ok`, `einseitig`, `extern`, `neu`, `fehlt` | `$cfmLinks` link status |
| `cfm: network:` | `cfm: Netz:` | manager log, network map |
| "multiple" | „mehrfach“ | `$cfmChannels` warning |
| "no radio in band" | „kein Radio im Band“ | `$cfmWifiScan` |
| "Candidates (channel/width) per AP: … up to 80 MHz, pool …" | „Kandidaten (Kanal/Breite) je AP: … bis 80 MHz, Pool …“ | `$cfmWifiScan` 5/6 GHz |
| "Current:", "cost" | „Aktuell:“, „Kosten“ | `$cfmWifiScan` |
| "Proposal wide", "Proposal robust"; plans "wide" / "robust" | „Vorschlag breit“, „Vorschlag robust“; „breit“ / „robust“ | `$cfmWifiScan` |
| "Shares: foreign networks, own APs, DFS, power, width" | „Anteile: fremde Netze, eigene APs, DFS, Leistung, Breite“ | `$cfmWifiScan` |
| "headroom up to 30 assumed, counts 1 per dB" | „Reserve bis 30 angenommen, zählt 1 je dB“ | `$cfmWifiScan` |
| "Power before the scan" | „Leistung vor dem Scan“ | `$cfmWifiScan` |
| "(not possible without overlap of own APs)" | „(ohne Überlappung eigener APs nicht möglich)“ | `$cfmWifiScan` |
| "(no candidate)" | „(kein Kandidat)“ | `$cfmWifiScan` |
| "cfm editor" | „cfm-Editor“ | bookmarklet menu |
| "Differences", "Reload", "Hide" | „Unterschiede“, „Neu laden“, „Ausblenden“ | cfm editor notice |
| "Check", "Diff to release", "Dry run", "Release (Ring 0)", "Promote", "Status" | „Prüfen“, „Diff zum Release“, „Probelauf“, „Release (Ring 0)“, „Promote“, „Status“ | cfm editor buttons |
| "Wireless sign", "Print / save as PDF" | „WLAN-Schild“, „Drucken / als PDF speichern“ | cfm editor |
| "Channels", "Wireless scan", "Apply wide" | „Kanäle“, „WLAN-Scan“, „„breit“ übernehmen“ | cfm editor |
| "Request unblock" | „Freischalten anfragen“ | cfm-DNS self-service |
| "apply error: failed …" | „Apply-Fehler: failed …“ | notification `apply` (8.9) |
| `cfm: notification not delivered` | `cfm: Meldung nicht zugestellt` | notifications |
| `cfm: DNS unblock: notification not delivered: …` | `cfm: DNS-Freischaltung: Meldung nicht zugestellt: …` | DNS self-service |
| "ok again", "superseded by …" | „wieder ok“, „überholt durch …“ | notifications |
| "cfm monitor", tabs "Wireless", "Search" | „cfm-Monitor“, Reiter „WLAN“, „Suche“ | bookmarklet (8.10) |
| column "Location", "since", "neighbor …", "N MACs on port" | Spalte „Ort“, „seit“, „Nachbar …“, „N MACs am Port“ | `$cfmFind` |
| "cfm device, via LLDP", "N links via LLDP", "via uplink to …", "only ARP/lease at …" | „cfm-Gerät, per LLDP“, „N Links per LLDP“, „über Uplink zu …“, „nur ARP/Lease bei …“ | `$cfmFind` |
| "not reachable", "no data" | „nicht erreichbar“, „keine Daten“ | `$cfmFind` |
| "internet asymmetric", "<network> asymmetric" | „Internet asymmetrisch“, „<Netz> asymmetrisch“ | `$cfmShow` (8.13) |
| tabs "Blocked", "Queries", "Unblocks"; "permanent", "delete" | Reiter „Gesperrt“, „Abfragen“, „Freischaltungen“; „dauerhaft“, „löschen“ | cfm-DNS (8.14) |
| "waiting for the end of the CAC", "Note", "0 networks" | „warte auf das Ende der CAC“, „Hinweis“, „0 Netze“ | `$cfmWifiScan` with DFS (8.19) |
| "Apply robust" | „„robust“ übernehmen“ | cfm editor |
| "links missing in host file", "release not yet applied", `no actual state from device`, "blocked by BPDU guard on the device" | „im Hostfile fehlt links“, „Release noch nicht angewendet“, `kein Ist vom Gerät`, „am Gerät von BPDU-Guard gesperrt“ | `netbox-abgleich.py` (8.21) |
| custom scripts "cfm comparison", "cfm actual state" | „cfm-Abgleich“, „cfm-Ist“ | NetBox (8.21) |
| `LEASE …`, `RELEASE …`, `CNAME …`, `ERGEBNIS ok` / `ERGEBNIS fehler: …` | same | `cfm-lease` protocol, parsed by `tools/cfm-lease.sh` and `tools/pve/` – keywords stay until TODO 108 decides (machine-readable) |
| "check: N errors, M warnings" | „Prüfung: N Fehler, M Warnungen“ | `$cfmCheck`, release (9, 13) |
| "manifest not retrievable – retrying" | „Manifest nicht abrufbar – neuer Versuch“ | agent (15) |
| "manifest MAC invalid" | „Manifest-MAC ungueltig“ | agent |
| "release aborted (check)" | „Release abgebrochen (Prüfung)“ | `$cfmRelease` |
| `cfm-mgr: from work/lib/ (differs from the installed state): …` | `cfm-mgr: aus work/lib/ (weicht vom installierten Stand ab): …` | manager loader (DM1.4) |
| `cfm-mgr: rollback of vN on this manager - the installed code applies` | `cfm-mgr: Rollback von vN auf diesem Manager - es gilt der installierte Code` | manager loader |
| `cfm: apply vN failed`, `watchdog` | `cfm: Apply vN fehlgeschlagen`, `Watchdog` | agent log |
| "vault: cfm:psk.<key> missing" | „Vault: cfm:psk.<key> fehlt“ | cfm editor, wireless sign |
| `cfm: authorized_keys.<user>: key N not created …`, "existing keys stay" | `cfm: authorized_keys.<user>: Key N nicht angelegt …`, „vorhandene Keys bleiben stehen“ | `base` |
| "package wifi-qcom-ac" | „Paket wifi-qcom-ac“ | AP log, `$cfmCheck` |
| "identity check failed" | „Identitätsprüfung fehlgeschlagen“ (log „Identitaetspruefung …“) | secret push |
| "permanent unblocks … move to dns.rsc allow" | „dauerhafte Freischaltungen … nach dns.rsc allow uebernehmen“ | apply on routers |
| "no answer" | „keine Antwort“ | dry run |
| "no manager reachable - the agent runs as …" | „kein Manager erreichbar - der Agent laeuft als …“ | agent |
| `cfm: network: missing …` | `cfm: Netz: fehlt …` | network map |
| "via uplink" | „über Uplink“ | `$cfmFind` |
| "error … 401/403", "this manager does not have the search yet" | „Fehler … 401/403“, „Dieser Manager hat die Suche noch nicht“ | cfm monitor, tab Search |
| "hash mismatch", "download failed" | „Hash stimmt nicht“, „Download fehlgeschlagen“ | agent |
| `cfm: wireless in local fallback` | `cfm: WLAN im lokalen Fallback` | AP |
| `no CAPsMAN since` | `kein CAPsMAN seit` | `cfm-fallback` |
| `static virtual AP … removed - leftover from slaves-static` | `statischer virtueller AP … entfernt - Rest aus slaves-static` | AP |
| `cfm: RouterBOARD firmware … flashed … reboot to activate`, `… not active after the reboot` | `cfm: RouterBOARD-Firmware … geflasht … Neustart zum Aktivieren`, `… nach dem Neustart nicht aktiv` | agent |
| "ABORT: … contains real serial numbers", "no SFTP login via SSH key", "seed uploaded incompletely" | „ABBRUCH: … enthält echte Seriennummern“, „keine SFTP-Anmeldung per SSH-Key“, „Seed unvollständig hochgeladen“ | `upload-seed.sh` |
| "warning: <device>: <port> blocked by BPDU guard" | „Warnung: <gerät>: <port> von BPDU-Guard gesperrt“ | `$cfmStatus` |
| "no push (not adopted): …" | „kein Push (nicht aufgenommen): …“ | `$cfmPush` |
| "too little space for the packages … no job", "packages missing or invalid" | „zu wenig Platz für die Pakete … kein Auftrag“, „Pakete fehlen oder sind ungültig“ | `$cfmUpgrade` |
| "lib/<role>.<feature>.rsc missing, … uses the feature (DG4.6)" | „lib/<rolle>.<feature>.rsc fehlt, … nutzt das Feature (DG4.6)“ | `$cfmRelease` |
| "serial number does not match", "agent installation failed: …", "RouterOS … older than …" | „Seriennummer passt nicht“, „Agent-Installation fehlgeschlagen: …“, „RouterOS … älter als …“ | onboarding |
| `cfm: apply waited N s for a manager command` | `cfm: Apply wartete N s auf einen Manager-Befehl` | manager |
| "MLAG (mlag.rsc) needs RouterOS 7.22 or newer" | „MLAG (mlag.rsc) braucht RouterOS 7.22 oder neuer“ | apply |
| `port … is slave of …: profile … does not apply` | `Port … ist Slave von …: Profil … gilt nicht` | apply |
| "no router MACs in manifest", "no MAC of router … in status" | „keine Router-MACs im Manifest“, „keine MAC von Router … im Status“ | isolated VLANs |
| `isolateAllow <name> (VLAN …): no MAC in leases.rsc` | `isolateAllow <name> (VLAN …): keine MAC in leases.rsc` | isolated VLANs |
| "tx-power removed" | „tx-power entfernt“ | apply on the CAPsMAN |
