# Umfrage: Was soll ein Config-Manager für MikroTik-Flotten können?

*[English](../en/SURVEY.md)*

cfm geht auf Version 1.0 zu. Bevor wir festlegen, was noch hineinkommt, möchten wir wissen, was Admins kleiner bis
mittlerer MikroTik-Flotten wirklich brauchen. Ausfüllen dauert etwa 5 Minuten. Alle Fragen sind freiwillig.

**So geht's:** Mit GitHub-Konto über [Issue → „Umfrage 1.0“](https://github.com/langausd/mikrotik-fleetmanager/issues/new?template=umfrage-de.yml).
Ohne Konto: diese Datei kopieren, ankreuzen (`[x]`) und per Mail zurückschicken.

## A. Deine Umgebung

1. **Wie viele MikroTik-Geräte verwaltest du?**
   [ ] 1–4  [ ] 5–10  [ ] 11–20  [ ] 21–50  [ ] mehr als 50
2. **An wie vielen Standorten?**
   [ ] 1  [ ] 2–3  [ ] 4–10  [ ] mehr als 10
3. **Welche Gerätetypen?**
   [ ] Router (hEX, RB5009, CCR, L009 …)  [ ] Switches (CRS, CSS)  [ ] APs mit `wifi` (ax/be)
   [ ] APs mit altem `wireless`  [ ] LTE/5G  [ ] CHR in VMs
4. **Kleinstes Gerät in der Flotte** (Modell): ____
5. **RouterOS-Versionen:**
   [ ] nur aktuelle 7.x  [ ] ältere 7.x dabei  [ ] auch noch 6.x
6. **Wie verwaltest du die Geräte heute?**
   [ ] Winbox/WebFig von Hand  [ ] eigene Skripte/.rsc-Dateien  [ ] Ansible o.ä.
   [ ] Backup-Werkzeug (Oxidized, Unimus …)  [ ] The Dude  [ ] anderes: ____
7. **Deine Erfahrung mit RouterOS:**
   [ ] Einsteiger  [ ] fortgeschritten  [ ] Profi (CLI, Skripte)

## B. Einstieg und Bedienung

8. **Wo soll der Manager laufen?**
   [ ] auf einem MikroTik der Flotte  [ ] als CHR in einer VM  [ ] egal
9. **Womit möchtest du hauptsächlich arbeiten?**
   [ ] Browser (WebFig bzw. Weboberfläche)  [ ] Winbox  [ ] SSH/CLI  [ ] Dateien im Editor  [ ] Git
10. **Welche Werkzeuge außerhalb der MikroTiks sind für dich in Ordnung?**
    [ ] nur ein Browser  [ ] Python am PC  [ ] Shell/Bash  [ ] Container/Docker  [ ] ein eigener Server
11. **Wie lange darf die Ersteinrichtung bis zum ersten verwalteten Gerät dauern?**
    [ ] unter 30 Minuten  [ ] etwa 1 Stunde  [ ] ein halber Tag  [ ] egal, wenn es danach läuft
12. **Was hat dich bisher von Config-Management bei MikroTik abgehalten?** ____

## C. Funktionen

13. **Was ist dir wichtig?** (beliebig viele; einige gibt es schon, einige sind geplant)
    * [ ] Wizard für einen neuen Standort (Netze, VLANs, WLAN in wenigen Schritten)
    * [ ] neue Geräte per Knopfdruck aufnehmen (Onboarding-Warteschlange am Manager)
    * [ ] Branding-Paket: nach Reset landet ein Gerät automatisch wieder im Onboarding
    * [ ] Netinstall-Station: Neuinstallation in fester RouterOS-Version ohne Handarbeit
    * [ ] VLANs und Port-Profile zentral pflegen
    * [ ] WLAN zentral (CAPsMAN, Gastnetz, PPSK)
    * [ ] WPA2/WPA3-Enterprise
    * [ ] zentrale Admin-Anmeldung per RADIUS
    * [ ] IPv6 vollständig (auch mit VRRP, Freigaben je Client)
    * [ ] Redundanz: VRRP-Router, Backup-Manager
    * [ ] Standorte per WireGuard koppeln
    * [ ] RouterOS-Updates zentral und gestaffelt
    * [ ] Backup vor jeder Änderung, automatischer Rollback
    * [ ] Handänderungen an Geräten erkennen (Audit)
    * [ ] Benachrichtigungen (Mail, Telegram o.ä.)
    * [ ] Home-Assistant-Anbindung
    * [ ] NetBox-Anbindung
    * [ ] Git als Arbeitsort mit Review vor dem Release
    * [ ] Übersicht/Monitoring der Flotte im Browser
    * [ ] eigene DNS-Einträge zentral
    * [ ] mehrere Admins mit unterschiedlichen Rechten
14. **Deine drei wichtigsten aus der Liste:** 1. ____ 2. ____ 3. ____
15. **Was fehlt in der Liste?** ____
16. **Was wäre für dich ein Ausschlussgrund?** (z.B. „braucht einen Server“, „zu viel Speicher auf dem hEX“) ____

## D. Mitmachen

17. **Würdest du eine Vorabversion von 1.0 testen?**
    [ ] ja, im Labor/CHR  [ ] ja, auf echten Geräten  [ ] nein
18. **Kontakt** (optional, nur wenn du testen magst): ____

Danke!
