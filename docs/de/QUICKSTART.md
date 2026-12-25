# Kurzanleitung: in einer Stunde zur ersten verwalteten MikroTik-Flotte

*[English](../en/QUICKSTART.md)*

Diese Anleitung führt dich auf dem kürzesten Weg von null zu einem Manager und den ersten Geräten, die cfm
verwaltet. Alles Weitere, auch die Gründe hinter jedem Schritt, steht im [Admin-Guide](admin-guide.md).

> cfm läuft an zwei Standorten mit 14 Geräten im Alltag. Probiere es trotzdem zuerst mit Testgeräten oder einem CHR in
> einer VM aus, nicht gleich am produktiven Netz.

## Was du brauchst

* **Geräte mit RouterOS 7.22 oder neuer.** Einer davon wird der **Manager**, z.B. ein RB5009, hAP ax³, CRS3xx oder ein
  CHR in einer VM. Kleine Geräte wie hEX oder CRS328 laufen als verwaltete Geräte problemlos mit.
* APs brauchen den neuen `wifi`-Stack (ax/be). Der alte `wireless`-Stack wird nicht unterstützt.
* **Einen Rechner mit Linux oder macOS** (unter Windows: WSL) mit bash, `ssh`/`sftp`, Python 3 und einem Browser.
  Auf den MikroTiks selbst läuft nur RouterOS, kein Container.
* **cfm selbst:** das [Release-Archiv](https://github.com/langausd/mikrotik-fleetmanager/releases) deiner Sprache
  (`cfm-<version>-de.tar.gz`) entpacken oder das Repo mit Git klonen.

## 1. Kurz planen (10 Minuten)

Schreib dir auf:

* **MGMT-VLAN** und sein Netz (z.B. VLAN 10, `192.168.10.0/24`). Darüber sprechen Manager und Geräte miteinander.
* Die **Netze für Clients** (z.B. LAN, Gäste, IoT) mit ihren VLAN-Nummern.
* **Welches Gerät was macht:** Router, Switch, AP, Manager. Rollen lassen sich kombinieren, z.B. ein Router, der
  auch Manager ist.
* **Von wo du administrierst.** Nach dem ersten Apply lassen alle Geräte SSH und Winbox nur noch aus dem MGMT-Netz
  und aus den Wegen zu, die du im Wizard wählst. Kann dein PC kein VLAN-Tagging, nimm einen davon, sonst sperrst du
  dich aus:
  * **Management-Port** am Manager: ein Port führt das MGMT-VLAN ohne Tagging, der PC steckt dort mit fester Adresse
    (z.B. `192.168.10.240/24`, im MGMT-VLAN gibt es kein DHCP). Am einfachsten für den Anfang.
  * **Aus dem LAN:** nur die Adresse deines PCs (fest eingestellt) oder bequemer das ganze LAN.
  * **WireGuard** zusätzlich für unterwegs; einrichten nach dem Onboarding, der Plan nennt die Schritte.

VLAN 88 (`192.168.88.0/24`) ist für das Aufnehmen neuer Geräte reserviert. Benutze es nicht anderweitig.

## 2. Standort im Wizard beschreiben (20 Minuten)

Öffne `tools/wizard/site-wizard.html` im Browser. Die Datei läuft ohne Internet, nichts verlässt deinen Rechner.

**Am schnellsten:** Auf der Startseite der **Schnellstart**. Du wählst den Aufbau (ein Router, der auch Manager ist,
oder ein Switch als Manager mit Router dahinter), die Zahl der APs, deinen Admin-Benutzer und den WLAN-Namen, auf
Wunsch Gäste-WLAN und IoT-Netz. Der Wizard schlägt Geräte, Adressen, Ports und Netze vor und springt zu „Prüfen und
Download“; dort steht in Worten, was entsteht. Anpassen kannst du danach alles in den Schritten unten.

Oben rechts schaltest du zwischen **Einfach** (nur das Nötige, Rollen als Auswahl, Adressen und freie Ports schlägt der
Wizard selbst vor) und **Alle Optionen** um. Offene Punkte stehen in jedem Schritt oben, das betroffene Feld ist rot
umrandet.

1. **Start:** Name des Standorts, Sprache und „Neu aufbauen“ (für laufende Geräte: „Laufender Gerätepark“ mit
   `/export`-Dateien).
2. **Netz:** MGMT-VLAN, Gateway, dein Admin-Benutzer, `mgmtExtra`, die Client-VLANs.
3. **Geräte:** je Gerät Name, Rolle, Modell, Seriennummer und woran es hängt (Uplink-Port, Gegenstelle, Port dort).
4. **WLAN:** Land und SSIDs mit ihrem VLAN.
5. **Prüfen und Download:** Fehler beheben, dann „Site als ZIP herunterladen“.

Pack das ZIP im Wurzelverzeichnis von cfm aus. Es entsteht `site-<name>/` mit allen Daten und einer
**`ONBOARDING.md`**: Das ist ab jetzt dein Fahrplan mit den Befehlen für genau deine Geräte, in der richtigen
Reihenfolge. Die Schritte 3 bis 5 hier fassen ihn nur zusammen.

## 3. Manager einrichten (15 Minuten)

1. Den Manager per SSH-Key erreichbar machen (`/user ssh-keys import`), denn das Upload-Skript kann kein Passwort
   abfragen. Neu im Werkszustand erreichst du ihn unter `192.168.88.1`. Nach dem Bootstrap spricht er nur noch über
   das MGMT-VLAN: getaggt an seinem Uplink oder ohne Tagging am Management-Port, wenn du ihn im Wizard gewählt hast.
2. Daten hochladen:
   ```bash
   tools/upload-seed.sh admin@<ip-des-managers> --overlay site-<name> --seed-inventory --bootstrap
   ```
3. Im Terminal des Managers:
   ```
   /import bootstrap-manager.rsc
   ```
   Das Gerät setzt sich auf eine leere Config zurück, startet neu und richtet sich danach selbst ein. Die
   SSH-Sitzung bricht dabei ab. Nach einigen Minuten steht im Log `cfm-BST025 Primary-Manager bereit`
   (`/log print where message~"^cfm-"`). Erreichbar ist er dann unter seiner MGMT-Adresse.

## 4. Passwörter setzen (5 Minuten)

Im Terminal des Managers zuerst `/system script run cfm-mgr`, dann:

```
$cfmSecret key=user.<dein-user> value="…"
$cfmSecret key=psk.<ssid> value="…"
$cfmSecret key=vaultpw value="…"
```

Die genauen Schlüssel stehen in deiner `ONBOARDING.md`. Nimm für `vaultpw` ein langes, zufälliges Passwort und
bewahre es außerhalb des Managers auf. Ohne es ist das Backup der Passwörter wertlos.

## 5. Geräte aufnehmen (je Gerät 5 bis 15 Minuten, meist ohne Zutun)

Reihenfolge: Router, dann Switches auf dem Weg nach außen, dann APs. Für ein neues Gerät im Werkszustand:

```
$cfmRegister name=sw1 serial=<seriennummer> role=switch ring=1 ip=192.168.10.21 pw="<passwort-vom-aufkleber>"
$cfmOnboard sw=<switch-davor> port=<port> name=sw1
```

Gerät einstecken, einschalten, fertig. Der Manager prüft die Seriennummer, aktualisiert bei Bedarf RouterOS,
richtet das Gerät ein und stellt den Port wieder um. Den Fortschritt zeigt `$cfmOnboardStatus`, den Zustand aller
Geräte `$cfmStatus`.

Tipp: Die Seriennummer nicht abtippen, sondern den Datamatrix-Code auf dem Aufkleber mit dem Handy scannen.

## 6. Die erste Änderung

Ab jetzt änderst du die Konfiguration an einer Stelle, und cfm verteilt sie:

1. Einmal `tools/editor/install.html` öffnen und den Knopf „cfm“ in die Lesezeichen-Leiste ziehen.
2. WebFig des Managers öffnen, auf „cfm“ klicken, anmelden, „cfm-Editor“ wählen.
3. Z.B. in `vlans.rsc` ein VLAN ergänzen, speichern, „Probelauf“ zeigt, was sich ändert, „Release (Ring 0)“ rollt es aus.

Das Release geht zuerst an Ring 0, später an die übrigen Ringe. Vor jedem Apply sichert jedes Gerät seine Config,
ein Watchdog rollt zurück, wenn der Manager danach nicht mehr erreichbar ist.

## Wenn etwas hakt

* `$cfmStatus` zeigt, welches Gerät auf welchem Stand ist und ob ein Apply gescheitert ist.
* Das Log jedes Geräts nennt Fehler mit einer ID wie `cfm-BST023`, erklärt im [Meldungskatalog](messages.md).
* Häufige Probleme und Lösungen: [Admin-Guide, Fehlersuche](admin-guide.md#18-fehlersuche).
* Ohne Hardware ausprobieren: das [CHR-Testlabor](../../tools/chr-lab/README_de.md) baut eine kleine Flotte in QEMU.

## Rückmeldung

Was hat geklappt, wo bist du hängen geblieben? Am meisten hilft der kurze [Fragebogen](SURVEY.md) oder ein
[Issue](https://github.com/langausd/mikrotik-fleetmanager/issues).
