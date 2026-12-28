# 802.1X am Kabel-Port mit RADIUS – Konzept (TODO 65b, Grundlage für 14 und 16)

*English: [../en/RADIUS.md](../en/RADIUS.md)*

Entwurf vom 2026-11-22, seit 2026-12-28 **in den Grundzügen entschieden** ([Abschnitt 7](#7-entscheidungen-und-offene-punkte)), nicht umgesetzt. Auftrag des Nutzers:
den User Manager von RouterOS und PacketFence in einem externen Container vergleichen, den User Manager genauer planen,
Ziel zuerst 802.1X am gemeinsamen Dock-Port (65b).
Hintergrund: [TODO.md](TODO.md) 14, 16, 65; [DECISIONS.md](DECISIONS.md) DP1.4 (umschaltbarer Port als Rückfall).

## 1. Ziel und Ausgangslage

An einer Dockingstation hängen zeitweise zwei Laptops: der Admin-Laptop (ungetaggt Haupt-VLAN, getaggt die übrigen
VLANs, auch MGMT) und ein Firmen-Laptop, der nur ins Gäste-VLAN darf. Das Dock sendet ohne MAC-Passthrough für beide mit
**seiner eigenen MAC** – ein Unterschied nach MAC (Switch-Regel, `mac-auth`) trägt deshalb nicht. Heute schaltet der
Port per Skript, Taster oder Home Assistant um (DP1.4); das soll von selbst gehen.

Mit 802.1X meldet sich das Gerät mit einem Zugangsnamen (EAP) an, nicht mit seiner MAC: Der Admin-Laptop bekommt nach
der Anmeldung sein VLAN, alles andere landet im Gast- oder Reject-VLAN.

## 2. Vergleich: User Manager oder PacketFence

| | User Manager (RouterOS-Paket `user-manager`) | PacketFence (externer Dienst) |
|---|---|---|
| Betrieb | Zusatzpaket auf dem cfm-Manager (auch CHR), 0,4 MB; Daten in SQLite auf dem Flash | laut Hersteller eigene VM: 4 Kerne, **16 GB RAM**, 200 GB, Debian 12 oder RHEL 8 (AppArmor aus); nutzt intern Docker, aber kein einzelner Container zum Mitnehmen |
| Verwaltung aus cfm | per RouterOS-Befehlen wie alles andere (`$cfmEnsure` unter `/user-manager`); Secrets aus dem Vault | eigene Oberfläche/REST-API, eigene Datenbank – zweite Quelle der Wahrheit neben cfm |
| EAP | PEAP-MSCHAPv2, EAP-TTLS (PAP/CHAP/MSCHAP), EAP-TLS; MAC-Auth über PAP | alles, dazu Portal, Geräteerkennung (Fingerprinting), Quarantäne, Registrierung |
| VLAN je Anmeldung | Gruppen-Attribute `Tunnel-Type:13,Tunnel-Medium-Type:6,Tunnel-Private-Group-ID:<vid>` | ja, regelbasiert |
| Ausfall | läuft auf dem Manager; Backup-Manager kann einen zweiten User Manager führen | eigener Dienst, eigene Hochverfügbarkeit |
| Passt zu cfm | gut: gleiche Werkzeuge, gleiche Prüfung (`$cfmCheck`), Labor auf CHR möglich | schlecht: Größe und Betrieb übersteigen den Zweck (ein Dock-Port, später WPA-Enterprise) |

**Empfehlung: User Manager.** PacketFence lohnt erst mit Hunderten Ports, Gästeportal und Geräteerkennung.

## 3. Laborbefunde (CHR 7.25.1, 2026-11-22)

Aufbau: vm1 mit User Manager (Zertifikat aus eigener CA) und `/interface/dot1x/server` an `ether2` (Bridge mit
`vlan-filtering=yes`, RSTP, PVID 99, VLAN 30 statisch getaggt am Port), vm2 als Supplicant (`/interface/dot1x/client`).
Gruppen: `haupt` → VLAN 10 (PEAP/TTLS), `gast` → VLAN 20 (MAC-Auth); Reject-VLAN 40.

| Fall | Ergebnis |
|---|---|
| A Ohne Dot1X-Server | nur das getaggte VLAN 30 erreichbar (PVID 99 leer) |
| B Server an, noch keine Anmeldung | **alles gesperrt**, auch das getaggte VLAN 30 |
| B MAC unbekannt (kein Supplicant, Fallback nach 3 × `retrans-timeout`) | Access-Reject → Reject-VLAN 40 ungetaggt, **VLAN 30 getaggt wieder offen** |
| C MAC im User Manager (Gruppe `gast`) | `mac-auth`, VLAN 20 |
| D PEAP `admin1` (Supplicant vertraut der CA) | VLAN 10 ungetaggt, VLAN 30 getaggt |
| E PEAP mit falschem Passwort | Reject-VLAN 40, VLAN 30 offen |
| F Supplicant vertraut der CA nicht (z.B. Firmen-Laptop mit eigenem 802.1X-Profil) | TLS bricht ab, **kein** Access-Reject: Port bleibt ganz gesperrt – kein Reject-, Gast- oder MAC-Fallback, solange das Gerät auf EAPOL antwortet |
| G Angemeldeter Supplicant verschwindet, Link bleibt oben, `reauth-timeout=30s` | Re-Auth ohne Antwort → Fallback `mac-auth` (VLAN 20); beim nächsten Re-Auth zählte der User Manager die MAC als **zweite Sitzung** (`shared-users=1`) → Reject-VLAN |

Weitere Beobachtungen: Der RouterOS-Supplicant prüft das Server-Zertifikat (ohne importierte CA: `ssl: no trusted CA
certificate found`). Zu Beginn jeder EAP-Anmeldung lehnt der User Manager einmal „PAP auth not allowed“ ab, danach läuft
PEAP normal. Zum Trennen per CoA erreichte der User Manager den Authenticator nicht („NAS not responding“) – dafür
braucht das Gerät `/radius/incoming accept=yes`.

**Nachtrag, zweiter Versuch (CHR 7.25.3, 2026-12-28):** wieder zwei VMs, Anmeldung per EAP-TLS mit Zertifikaten einer eigenen CA auf
dem Manager. Gast- und Reject-VLAN sind dasselbe VLAN (40).

| Fall | Ergebnis |
|---|---|
| H EAP-TLS, Zertifikat aus unserer CA, Name = Benutzer | VLAN 10 nach 4 s |
| I Zertifikat aus unserer CA mit dem Namen eines anderen Benutzers | abgelehnt („name verification failed“), der Port bleibt zu |
| J Fremdes EAP-TLS-Zertifikat, oder Benutzer unbekannt | 5 von 5 Mal nach 4 s im Gäste-VLAN |
| K Fremdes PEAP- oder TTLS-Profil, vertraut unserer CA nicht | **uneinheitlich:** 23 von 35 Mal nach 3 bis 6 s im Gäste-VLAN, 12 Mal blieb der Port 40 bis 60 s und länger zu |
| L Benutzer abgeschaltet | neue Anmeldung → Gäste-VLAN; eine laufende Sitzung bleibt, bis `/user-manager/session/close-session` sie trennt (nach 2 s weg, spätestens 8 s danach im Gäste-VLAN) |
| M Zertifikat widerrufen (`issued-revoke`), Benutzer an | **wird trotzdem angenommen** |
| N `reauth-timeout=1m` | über drei Neuanmeldungen keine Störung |
| O Client meldet sich ab, Link bleibt oben | nach höchstens 35 s im Gäste-VLAN |

Zu K: Es hängt am Client. Meldet er den Abbruch der TLS-Anmeldung („unknown CA certificate“), schickt der User Manager eine
Ablehnung. Verstummt er, läuft die Anmeldung in einen Timeout ohne Ablehnung, das ist der Fall F von oben. Weder nur
EAP-TLS in allen Gruppen noch `server-fail-vlan-id` half, und ob der Benutzer bekannt ist, spielt keine Rolle. `close-session` braucht
`/radius/incoming accept=yes` am Gerät. RouterOS stellt Zertifikate höchstens bis 2038-01-18 aus, auch mit größerem `days-valid`.

**Folgen für den Entwurf:**

1. **Am Dot1X-Port keine statisch getaggten VLANs**, sonst kommt jedes abgewiesene Gerät per Tag hinein (B, E). Der
   Admin-Laptop bekommt am Dock nur sein ungetaggtes VLAN vom RADIUS; MGMT erreicht er geroutet (Firewall-Regel für
   seine Adresse) oder über WLAN/Konsole wie heute im alt-Zustand von DP1.4. → entschieden: WireGuard.
2. **Firmen-Laptop mit eigenem 802.1X-Profil:** Mit EAP-TLS landet er im Gäste-VLAN (J), mit PEAP kann er den Port
   sperren (F, K). Er hat ein eigenes Profil (Nutzer). Welches, und ob er dann verstummt, zeigt nur ein Test mit ihm.
   Bis dahin bleibt der Umschalter DP1.4 als Rückfall.
3. **Der Link bleibt beim Abziehen am Dock oben** (Hardware 2026-12-28, `ether5` am hAP be³ Media, 1 Gbit/s): neun Minuten ohne
   Laptop, kein Link-Abbruch, das Dock sendete kein Byte mehr. Die alte Anmeldung gilt also weiter, bis `reauth-timeout`
   abläuft (G) – ein anderer Laptop säße so lange im VLAN des vorigen. Deshalb `reauth-timeout` kurz (60 s, N und O). Wechselt
   dabei das VLAN ohne Link-Abbruch, kann der Laptop seine alte Adresse behalten. → Test mit beiden Laptops.
4. MAC-Einträge im User Manager mit `shared-users` > 1 (oder unbegrenzt), sonst Reject beim Re-Auth (G).

## 4. Entwurf für cfm

### 4.1 Daten

* **`global.rsc`** (Entwurf):

```
"radius"={"server"="manager";"dot1x"={"dock"={"guest"="guest";"reject"="guest";"reauth"="60s";"macAuth"="no"}}};
```

  `server`: `"manager"` = User Manager auf dem Primary (Backup als zweiter Server, 4.4) oder eine Adresse.
  `dot1x.<Profil>`: VLANs als Zone oder VID wie in `ports`; `guest` = kein Supplicant, `reject` = abgewiesen,
  `macAuth` = MAC-Auth vor dem Gast-VLAN versuchen.
* **`profiles.rsc`**: neues Port-Profil `"dot1x"={"dot1x"="arg";"edge"="yes"}` – im Hostfile
  `ports={"ether5"="dot1x:dock"}`. Ohne `tag` (Folge 1); PVID unwichtig, der Port ist bis zur Anmeldung gesperrt.
* **`radius.rsc`** (neue Site-Datei, nur Manager): Benutzer und Gruppen.

```
:global cfmRadius {
  "groups"={"admin"={"vlan"="lan";"eap"="tls"};"gast"={"vlan"="guest";"mac"="yes"}};
  "users"={"admin-laptop"={"group"="admin"};"02:00:00:00:00:aa"={"group"="gast"}}
}
```

  Mit `"eap"="tls"` gibt es kein Passwort, der Name des Benutzers ist der Name im Zertifikat (4.3). `"disabled"="yes"`
  sperrt ihn. Passwörter für andere Verfahren stehen nur im Vault (`radius.<user>`, `$cfmSecret`), das gemeinsame
  RADIUS-Secret als `radius.secret`.

### 4.2 Rollen

* **Manager** (Feature-Modul, nur wenn `radius.rsc` Benutzer hat): Paket `user-manager` vorausgesetzt (`$cfmCheck`
  meldet es, `$cfmUpgrade` kennt Zusatzpakete), `/user-manager set enabled=yes certificate=cfm-radius`, je Gerät mit
  Dot1X-Port ein Eintrag unter `/user-manager/router` (Adresse aus dem Inventar, Secret aus dem Vault), Gruppen mit den
  VLAN-Attributen, Benutzer; MAC-Benutzer mit Passwort = MAC und `shared-users=unlimited`. Benutzer, die cfm nicht
  kennt, bleiben (Handeinträge wie sonst auch nur im Audit).
* **Switch/Router mit Dot1X-Port** (`base`, Feature-Modul): `/radius add service=dot1x address=<Manager> secret=…`
  (Kommentar `cfm:rad`), `/radius/incoming set accept=yes` (CoA), `/interface/dot1x/server` je Port mit
  `auth-types=dot1x` (plus `mac-auth` bei `macAuth`), `guest-vlan-id`, `reject-vlan-id`, `reauth-timeout`,
  `interim-update=5m`. Die VLANs müssen auf der Bridge existieren (statisch nur `tagged=<bridge>`/Uplinks, das
  ungetaggte Mitglied trägt RouterOS dynamisch ein).
* **Firewall**: UDP 1812/1813 von den Geräten zum Manager, 3799 vom Manager zu den Geräten (MGMT-Zone).
* **`$cfmCheck`**: Profil `dot1x:<x>` nur mit Eintrag in `radius.dot1x`; am selben Port keine `tag`; `guest`/`reject`
  sind bekannte VLANs; Benutzer mit unbekannter Gruppe; fehlendes Paket; Bridge ohne STP (laut MikroTik nötig, sonst
  kommen EAP-Frames nicht an – `stp=none`-Geräte ablehnen).

### 4.3 Zertifikate

Eigene CA auf dem Manager (`/certificate/add … key-usage=key-cert-sign,crl-sign`, `sign`), daraus das Server-Zertifikat
`cfm-radius` und je Benutzer ein Client-Zertifikat. Alle laufen so lange, wie RouterOS es zulässt (bis 2038-01-18). Eine
Erneuerung ist damit im Normalfall nicht nötig, `$cfmCheck` warnt ein Jahr vorher.

* **Ausstellen:** ein Befehl am Manager (Arbeitsname `$cfmRadiusCert user=<name>`) erzeugt das Zertifikat und legt es mit
  einem Einmal-Passwort als `.p12` zum Herunterladen ab. Darin steckt auch die CA, der Laptop braucht sonst nichts
  (NetworkManager: „TLS“, Identität = Name des Benutzers).
* **Sperren:** ein Befehl (Arbeitsname `$cfmRadiusLock user=<name>`) schaltet den Benutzer sofort ab und trennt seine
  Sitzungen (L), `"disabled"="yes"` in `radius.rsc` hält das fest. Das Zertifikat zu widerrufen genügt nicht (M). Fremden
  nützt ein gestohlenes Zertifikat nur unter dem Namen, der darin steht (I).
* **Vorschlag, noch nicht entschieden:** Ausstellen und Sperren am Manager statt mit einem externen Werkzeug. Die CA für das
  Server-Zertifikat braucht er ohnehin, und gesperrt wird in jedem Fall dort, wo der Benutzer steht. Der Preis: Der private
  Schlüssel der CA liegt auf dem Manager. Wer den Manager übernimmt, könnte Benutzer aber auch ohne ihn anlegen.

### 4.4 Backup-Manager

Die User-Manager-Daten sind aus `radius.rsc` und dem Vault vollständig herstellbar; der Backup-Manager führt dieselbe
Rolle (eigene Kopie, gleiche CA aus dem Vault) und steht als zweiter `/radius`-Eintrag in den Geräten. Sitzungen und
Accounting bleiben je Manager getrennt (nur Statistik).

### 4.5 Hardware

Dynamische VLANs am Port setzt der Switch-Chip nur bei hardware-offloaded VLAN-Filtering um, sonst die CPU. Ob der
Dock-Port (hAP be³ Media) das im Chip kann, ist offen → Hardware-Test. Dot1X fehlt nur auf SMIPS-Geräten (hAP lite,
hAP mini).

## 5. Umsetzungsschritte (Vorschlag)

1. Test mit dem Firmen-Laptop (Abschnitt 7), dann DECISIONS-Eintrag.
2. Code: Manager-Modul `manager.radius`, Gerätemodul `base.dot1x`, Profil `dot1x`, `$cfmCheck`, Admin-Guide-Kapitel.
3. Labor: `e2e.sh` mit User Manager auf cm1 (Paket in `tools/chr-lab/` wie die übrigen Pakete), Dot1X-Port an sw1,
   Supplicant auf einer weiteren VM – Fälle A–G aus Abschnitt 3 als Prüfungen.
4. Hardware: Dock-Port an einem Standort, beide Laptops, Wechsel am Dock (der Link bleibt oben), neue Adresse nach dem Wechsel, Re-Auth; Umschalter DP1.4
   bleibt bis dahin.
5. Danach WPA-Enterprise (16) mit denselben Benutzern und Gruppen (`Mikrotik-Wireless-VLANID` bzw. Tunnel-Attribute am
   CAPsMAN) und Admin-Anmeldung per RADIUS (14).

## 6. Rückbau

Profil `dot1x` aus den Hostfiles, `radius` aus `global.rsc`, `radius.rsc` löschen, Release: Die Rollen entfernen
`/interface/dot1x/server`, `/radius` mit `cfm:`-Kommentar und die User-Manager-Einträge; das Paket bleibt installiert.

## 7. Entscheidungen und offene Punkte

**Entschieden (Nutzer, 2026-12-28):**

1. **MGMT für den Admin-Laptop am Dock** geht über WireGuard, ohne eigene Freigabe. Für Notfälle bleibt am Standort immer ein
   Port mit dem Management-VLAN, getaggt oder ungetaggt; ein beliebiger Trunk- oder Hybrid-Port genügt.
2. **EAP-TLS mit Zertifikat** und langer Laufzeit, ohne regelmäßige Erneuerung, aber mit Sperre für den Notfall.
3. **Geräte ohne oder mit falscher Anmeldung** kommen ins Gäste-VLAN (`guest` = `reject`).
4. **Der Firmen-Laptop hat ein eigenes 802.1X-Profil** für Kabel. Solange der Test unten aussteht, bleibt DP1.4.

**Offen:**

1. **Test mit dem Firmen-Laptop**, bevor Code entsteht: Welches Verfahren nutzt sein Profil (`netsh lan show profiles`, „EAP
   type“)? Landet er an einem Port mit `/interface/dot1x/server` im Gäste-VLAN, auch nach mehrmaligem Umstecken? Dafür
   genügt ein freies Testgerät mit dem Paket `user-manager`. Bleibt er hängen, entweder bei DP1.4 bleiben oder den Port per
   Skript nach etwa 30 s ohne Anmeldung ins Gäste-VLAN stellen. Zurück ginge es nicht mit dem Link-Abbruch, der kommt am
   Dock nicht (Abschnitt 3, Folge 3), sondern wenn `rx-byte` stehen bleibt.
2. **Anstecken und Wechsel am Dock:** Abgezogen bleibt der Link oben. Noch nicht gemessen: ob er beim Anstecken kurz abfällt,
   ob beide Laptops dieselbe MAC-Adresse zeigen und ob sie nach einem VLAN-Wechsel eine neue Adresse holen.
3. **Ausstellen und Sperren** am Manager oder mit einem externen Werkzeug (Vorschlag in 4.3)?
