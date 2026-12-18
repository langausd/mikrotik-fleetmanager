# `tools/branding/` – cfm-Branding-Paket (DO1.8, DT3.3, TODO 79)

*English: [README.md](README.md)*

Plan und offene Fragen: [docs/de/NETINSTALL.md](../../docs/de/NETINSTALL.md). Das Branding-Paket (`.dpk`) baut MikroTiks
„Branding maker“ im mikrotik.com-Konto. `build.py` stellt alles dafür baufertig zusammen. Noch ist kein Paket auf
Hardware gelaufen.

## Was das Paket bewirkt

* **Nach jedem Reset ins Onboarding:** Die Default-Config ist der cfm-Stub. Das Gerät heißt `cfm-new`, holt sich im
  Onboarding-VLAN 88 per DHCP eine Adresse (zusätzlich `192.168.88.1`) und lässt den Manager mit dem
  Onboarding-Schlüssel herein, ohne Aufkleber-Passwort.
* **cfm auf der WebFig-Login-Seite:** Neben „Login“ steht ein Knopf „cfm“. Er meldet sich mit Benutzer und Passwort aus
  dem Formular an der REST-API an und startet cfm-Editor, cfm-Monitor oder cfm-DNS vom Gerät, ganz ohne Lesezeichen.
* **cfm-Logo** auf der Login-Seite und als ASCII-Logo im Terminal.

## Bauen

```bash
tools/branding/build.py --key onboard.pub --index2 index2.html
```

* `--key`: der öffentliche Onboarding-Schlüssel (eine Zeile `ssh-ed25519 …`). Ein Paar für alle Standorte; den
  privaten Teil bekommt jeder Manager in den Vault (User `cfm-onb`, NETINSTALL.md 2.2, DO1.8.1):

  ```bash
  openssl genpkey -algorithm ed25519 -out onboard.key      # privat: sicher aufbewahren, nicht ins Repo
  ssh-keygen -y -f onboard.key > onboard.pub               # für --key
  sed -n 2p onboard.key                                    # Manager: $cfmSecret key=onboard.key value="<Zeile>"
  ```
* `--index2`: MikroTiks Standard-`index2.html`, im Branding Maker herunterladen. Das Skript prüft die Pflichtelemente
  der Login-Seite und bindet `cfm.css` und `cfm.js` ein. Ohne die Option liegt der Ausschnitt zum Einfügen von Hand bei.
* `--lang de|en` wählt die Sprache (sonst wie die anderen Werkzeuge). Ergebnis in `dist/branding-<lang>/`: `default-config.rsc`, `caps-mode.rsc`, `webfig/`, `logo/` und eine `ANLEITUNG.md`,
  die Feld für Feld sagt, was wohin gehört, samt Optionen.

Dann im Branding Maker die Felder füllen, MAKE, `.dpk` herunterladen und wie ein Paket installieren (Datei aufs Gerät,
Neustart). Erst an einem Ersatzgerät prüfen (NETINSTALL.md, Schritt 2 und O8).

## Dateien

| Datei | Inhalt |
|---|---|
| `cfm-stub.rsc` | Quelle für Default-Config und CAPs-Mode-Skript (Blöcke `@CAPS-…@` und `@DEFAULT-…@`), Texte als IDs `BRDnnn` |
| `webfig/cfm.js`, `webfig/cfm.css` | Knopf „cfm“ und Menü auf der Login-Seite; bewusst nahe an `tools/editor/cfm-loader.js` (DT3.2), Änderungen dort gehören auch hierher |
| `webfig/index2.fragment.html` | die zwei Zeilen zum Einfügen von Hand |
| `logo/cfm-logo.png`, `logo/ascii-logo.txt` | Logo für WebFig und Terminal; `logo/make-logo.py` zeichnet das PNG neu (braucht Pillow) |
| `skins/` | Skin für die Gruppe `cfm-dns`, noch ohne Datei (siehe dort) |
| `build.py`, `build-test.py` | Zusammenstellen und Tests, auch im Browser gegen eine nachgebildete REST-API (GitHub Action) |
