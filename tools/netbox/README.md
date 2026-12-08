# NetBox Custom Scripts „cfm-Abgleich“, „cfm-Ist“ und „cfm-Export“

Startet den Abgleich (TODO 55, DT2.3, Admin-Guide 8.21) aus NetBox heraus: *Anpassen → Skripte → cfm-Abgleich*,
Site wählen, ausführen. Das Ergebnis steht im Job-Log (je Befund eine Zeile: Fehler = Abweichung, Warnung = Hinweis)
und als Bericht in der Ausgabe. Es ändert nichts, weder in NetBox noch in cfm.

So arbeitet es:

* Den **Plan** liest das Skript direkt aus der Datenbank (ORM), es braucht kein API-Token.
* **Soll und Ist** holt `netbox-compare.py` per SSH vom Primary-Manager, als User `cfm-netbox`. Der darf nur lesen
  (Gruppe `ssh,read`) und genau ein Skript starten: `cfm-netbox-run`. Das wertet die Site-Daten aus (`$cfmNetbox`,
  letztes Release) und gibt die Dateien als Text aus. Der User selbst darf weder SFTP (Policy `ftp` = Schreibrecht)
  noch `/file/read`; das Skript läuft mit den Rechten seines Eigentümers.
* Läuft unter NetBox 3.7 bis 4.6. Der SSH-Client (`ssh`) muss im Container vorhanden sein.

## Einrichten

**1. Im NetBox-Container** (als root; der Worker läuft als User `netbox`, bei Docker-Images oft `unit`):

```bash
mkdir -p /opt/cfm
cp netbox-compare.py netbox-import.py netbox-export.py /opt/cfm/   # aus tools/ dieses Repos, bei jedem Update erneuern
ssh-keygen -t ed25519 -N "" -C cfm-netbox@netbox -f /opt/cfm/cfm-netbox.key
touch /opt/cfm/known_hosts
chown -R netbox:netbox /opt/cfm && chmod 600 /opt/cfm/cfm-netbox.key
cat /opt/cfm/cfm-netbox.key.pub              # -> authorized_keys.cfm-netbox (Schritt 2)
```

`/etc/cfm-netbox.json`, ein Eintrag je Site (Slug in NetBox) mit ihrem Primary-Manager:

```json
{"tool": "/opt/cfm/netbox-compare.py", "import_tool": "/opt/cfm/netbox-import.py",
 "key": "/opt/cfm/cfm-netbox.key", "known_hosts": "/opt/cfm/known_hosts",
 "sites": {"<slug>": {"manager": "cfm-netbox@192.168.10.2", "port": 22, "vlan_group": null}},
 "lang": "de"}
```

`lang` (optional, seit 0.9.1) wählt die Sprache der Meldungen in NetBox (`de` oder `en`); ohne gilt `CFM_LANG` bzw.
die Locale des NetBox-Dienstes, meist englisch.

Bei `manager` trägst du die Adresse ein, unter der der Container den Manager erreicht. Liegt der Manager an einem
anderen Standort, ist das z.B. die Adresse auf der Kopplung. Die Ablage (`cfm` oder `flash/cfm`) kennt der Manager.
`vlan_group` gibst du an, wenn die VLANs in NetBox in einer VLAN-Gruppe statt an der Site hängen.

**2. In cfm** (Site-Daten, z.B. im cfm-Editor):

* `global.rsc`: `"netbox"={"from"={"<IP des Containers>/32"}}`
* Den öffentlichen Schlüssel aus Schritt 1 als Datei `authorized_keys.cfm-netbox` nach `work/` legen
  (`upload-seed.sh --site` lädt sie aus dem Overlay mit hoch).
* `$cfmCheck`, dann `$cfmRelease`. Hat der Primary-Manager die Version angewendet, gibt es dort den User `cfm-netbox`,
  das Skript `cfm-netbox-run` und die SSH-Freigabe für die Adresse.

**3. Von Hand testen** (im Container, als der User des Workers):

```bash
sudo -u netbox ssh -i /opt/cfm/cfm-netbox.key -o UserKnownHostsFile=/opt/cfm/known_hosts \
  -o StrictHostKeyChecking=accept-new cfm-netbox@<manager> '/system script run cfm-netbox-run'
# -> CFMNB=<Anzahl Geräte>, danach die Dateien (##CFMF …)
sudo -u netbox python3 /opt/cfm/netbox-compare.py --netbox … --site <slug> --token-file … \
  --manager cfm-netbox@<manager> --read-only --key /opt/cfm/cfm-netbox.key    # optional, mit API-Token
```

**4. Skript in NetBox laden:** `cfm_abgleich.py` aus diesem Verzeichnis.

* NetBox 4.x: *Anpassen → Skripte → + Hinzufügen*, Datei hochladen.
* NetBox 3.7: Datei nach `SCRIPTS_ROOT` kopieren, Standard `/opt/netbox/netbox/scripts/`.

Ein anderer Ort für die Einstellungen geht über die Umgebungsvariable `CFM_NETBOX_CONFIG` des Workers.

## Ist-Felder als Job: „cfm-Ist“ (DT2.8)

Dieselbe Datei bringt ein zweites Skript mit: *cfm-Ist* hält die Ist-Felder aktuell wie `netbox-import.py --live`
(`cfm_live_ros`, `cfm_live_seen` am Gerät, `cfm_live_neighbor` am Interface – bis 0.9.0 `cfm_ist_*`, beim ersten Lauf umbenannt –, eine leere Seriennummer), aber über das ORM –
ohne API-Token. Soll und Ist holt es wie der Abgleich als `cfm-netbox`. Den Plan (Ports, Kabel, Adressen …) ändert
es nie; eine abweichende Seriennummer steht nur im Log. Fehlen die Custom Fields, legt es sie an.

* Einmal ausführen: *Anpassen → Skripte → cfm-Ist*, Site wählen; „Commit“ aus = Probelauf.
* Regelmäßig: beim Ausführen *Schedule at* und *Recurs every* (Minuten, z.B. 60) setzen – NetBox legt dann einen
  wiederkehrenden Job an (*Jobs*, ab NetBox 3.5). Je Site ein Job.
* Neue Geräte, Ports oder Adressen legt es nicht an – dafür `netbox-import.py --live --adopt-plan` (Admin-Guide 8.21).

## Planung für den Konfigurations-Wizard: „cfm-Export“ (DT2.11)

Für einen neuen Standort, der schon in NetBox geplant ist: *Anpassen → Skripte → cfm-Export*, Site wählen, ausführen.
Die Ausgabe ist eine `wizard.json` (Geräte mit `cfm_role`, Port-Profile, Verkabelung als Uplink und Gegenstelle, VLANs,
MGMT-Netz); als Datei speichern und im Konfigurations-Wizard (`tools/wizard/site-wizard.html`) unter „NetBox oder
gespeicherte Sitzung“ einlesen. Hinweise (z.B. LAGs, Geräte ohne Kabel zum Manager) stehen im Log des Skripts. Es
braucht weder einen Manager noch einen Eintrag unter `sites`; `netbox-export.py` muss in `/opt/cfm` liegen (anderer Ort:
`"export_tool"` in `/etc/cfm-netbox.json`). Ohne Zugang zum NetBox-Container dasselbe mit lesendem Token:
`tools/netbox-export.py --netbox … --token-file … --site <slug> -o wizard.json`.

## Fehler

| Meldung | Ursache |
|---|---|
| `Site <slug> fehlt in /etc/cfm-netbox.json` | Eintrag unter `sites` fehlt oder der Slug ist anders |
| `cfm-netbox-run auf …: keine Ausgabe` | `global.rsc netbox` fehlt oder das Release ist auf dem Manager noch nicht angewendet |
| `SSH zu …: Permission denied` | `authorized_keys.cfm-netbox` fehlt, falscher Schlüssel, oder die Adresse steht nicht in `netbox.from` |
| `SSH zu …: Connection timed out` | Weg zum Manager (Routing, Firewall außerhalb von cfm) |

Tests: `tools/netbox/cfm_abgleich-test.py`. Sie prüfen, dass die Abbildung der NetBox-Objekte denselben Plan
ergibt wie der REST-Weg. Im Labor: `e2e.sh` Schritt 14o (User, Skript, Ausgabe der Dateien gleich SFTP, Abgleich mit
`--read-only`).
