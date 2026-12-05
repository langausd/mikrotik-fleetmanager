# Stand – Site {site}

> Lokale Arbeitsdatei (von Git ignoriert, `tools/upload-seed.sh` lädt sie nicht hoch).
> Aufbau: **1 Aktueller Stand** · **2 Logbuch** (neueste Einträge oben) · **3 Nächste Schritte** ·
> **4 Offene Punkte**. Ausführliche Analysen und Messungen bei Bedarf in `BEFUNDE.md` (ebenfalls
> lokal), im Logbuch darauf verweisen.

---

## 1. Aktueller Stand ({today})

Noch nicht in Betrieb: Beispieldaten angelegt, siehe Nächste Schritte.

### Werte dieser Site

| | |
|---|---|
| MGMT-VLAN | {mv} (Netz {net}.0/24, Gateway {gw}) |
| Primary-Manager | {name}, {ip}, Uplink `{uplink}` (MGMT-VLAN getaggt), Rolle `{role}` |
| Admin-Benutzer | `{user}` (Passwort nur per `$cfmSecret key=user.{user} value=…`) |
| mgmtExtra | {extra} |
| Geräte im Inventar | {devices} |

### Betrieb und Bedienung

* Hochladen: `tools/upload-seed.sh <user>@<manager> --overlay {rel}` (das Inventar nur beim
  allerersten Mal mit `--seed-inventory`, danach lebt es auf dem Manager).
* Vor Änderungen an der Rolle `manager` erst `$cfmPlan host={name}` (ein Apply-Fehler auf dem Manager
  heißt Rollback mit Neustart).
* Manager-Befehle nur auf dem Manager nach `/system script run cfm-mgr`; `$cfmStatus` zeigt neue
  Stände nach dem nächsten Tick, sofort mit `$cfmCollect`.

---

## 2. Logbuch (neueste Einträge oben)

### {today} – Site angelegt
Mit `tools/new-site.py` aus den neutralen Beispieldaten angelegt: Manager `{name}`, Uplink
`{uplink}`, Admin-Benutzer `{user}`; `bootstrap-manager.rsc` mit ausgefülltem Kopf.

---

## 3. Nächste Schritte

### Vor dem Einsatz

- [ ] **Adressen:** Passt das Beispielnetz? Sonst in `global.rsc` `mgmtVlan`, `managers`, `ntp`, `dns`,
      in `vlans.rsc` die VLANs und in `meta/inventory.rsc` die `ip`-Werte ändern (und den
      Kopf von `bootstrap-manager.rsc`).
- [ ] **Syslog** (optional): `syslog` in `global.rsc` ist leer (aus). Ziel nur ein echter Syslog-Server,
      z.B. LibreNMS (Admin-Guide 8.12) – RouterOS nimmt keinen Syslog entgegen, auch der Manager nicht.
- [ ] **Zugang:** `mgmtExtra` in `global.rsc` enthält deinen Admin-PC oder dessen Netz. Nicht-Router
      verwerfen alles andere.
- [ ] **Gateway** {gw} im MGMT-VLAN vorhanden (Default-Route, DNS und NTP der Geräte), bis ein
      cfm-Router es übernimmt.
- [ ] **Inventar:** nur die Geräte des Tests behalten, Namen, Rollen, Ringe und MGMT-IPs anpassen.
      Seriennummern trägt die Aufnahme ein.
- [ ] **Hostfiles** in `hosts/`: je Gerät eins, Uplink immer mit Trunk-Profil, nur Ports, die es auf
      dem Gerät gibt. `hosts/{name_lower}.rsc` enthält nur den Uplink `{uplink}`.
- [ ] **WLAN** in `wifi.rsc`: Land, SSIDs (im Test eigene Namen), Kanäle.
- [ ] **Domain** in `global.rsc` (`domain`, Standard `internal`; nicht `.local`, das gehört mDNS).
- [ ] **Optional:** `wireguard.rsc` (Fernzugang, nur mit Rolle `router`, Admin-Guide 8.8),
      `leases.rsc` (feste DHCP-Leases und DNS-Namen, nur mit Rolle `router`, Admin-Guide Kapitel 4),
      `mlag.rsc` (MLAG-Paare, Admin-Guide Kapitel 4), `dns.rsc` (DNS der Router: Upstream, Adlisten,
      Ausnahmen, Weiterleitungen, Abfrage-Log, Selbstbedienung, Admin-Guide Kapitel 4) und `authorized_keys.<user>` (persönliche
      SSH-Keys je Person, Admin-Guide Kapitel 4).
- [ ] **Prüfen:** `tools/rsc-check.py {rel}` ohne Fund.

### Manager aufsetzen

- [ ] Seed und Bootstrap hochladen (beim ersten Mal mit Inventar; `--bootstrap` legt
      `{rel}/bootstrap-manager.rsc` ins Wurzelverzeichnis des Managers):
      `tools/upload-seed.sh admin@<aktuelle-IP> --overlay {rel} --seed-inventory --bootstrap`
- [ ] Kopf von `bootstrap-manager.rsc` auf dem Manager kontrollieren, dann `/import bootstrap-manager.rsc`
      (Reset auf leere Config, danach im Log `{bst025}`)
- [ ] Secrets: `$cfmSecret key=user.{user} value=…`, `key=psk.<ssid>` je SSID, `key=vaultpw`
- [ ] `$cfmStatus`: {name} ok mit v1

### Geräte aufnehmen (Admin-Guide Abschnitt 7)

- [ ] manuell: `$cfmBootstrap`, Datei aufs Gerät, `/import cfm-bootstrap.rsc`, dann
      `$cfmEnroll name=<n> ip=<MGMT-IP> role=<rolle> ring=<r>`
- [ ] automatisch: `$cfmRegister name=<n> serial=<SN> ip=<MGMT-IP> role=<rolle> ring=<r> pw="<Aufkleber>"`,
      `$cfmOnboard sw=<switch> port=<port> name=<n>` (Switch noch nicht aufgenommen:
      `$cfmOnboard manual=yes name=<n>`)

Erledigtes hier abhaken und als Eintrag ins Logbuch übernehmen; den aktuellen Stand oben nachziehen.

---

## 4. Offene Punkte

* (noch keine)
