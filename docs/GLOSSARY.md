# Glossary (English / German)

Fixed terms for the English and German documentation (DG1.7, TODO 108). Translations use exactly these words, so a
reader can switch between the two versions. RouterOS terms follow MikroTik's English documentation (bridge, VLAN
filtering, CAPsMAN, WebFig, Netinstall) and are never translated. Commands, file names, keys of the site data,
decision IDs (DG1.6) and section numbers (8.23) stay the same in both languages. Messages, output and web interfaces
of the framework come from the text tables `cfm/i18n/<language>.tsv` (DG1.7.2) and are quoted with their ID
(`cfm-APL033`); the catalogs [docs/en/messages.md](en/messages.md) and [docs/de/messages.md](de/messages.md) list
every message in both languages. New English texts use the terms below.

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
