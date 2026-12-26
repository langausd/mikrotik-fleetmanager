# Survey: what should a config manager for MikroTik fleets do?

*[Deutsch](../de/SURVEY.md)*

With version 1.0 the basic scope of cfm is in place. What comes next should follow what admins of small to medium MikroTik
fleets really need. You do not have to know cfm for this. It takes about 5 minutes, all questions are optional.

**How:** With a GitHub account via [Issue → "Survey"](https://github.com/langausd/mikrotik-fleetmanager/issues/new?template=survey-en.yml).
Without one: copy this file, tick the boxes (`[x]`) and send it back by mail.

## A. Your environment

1. **How many MikroTik devices do you manage?**
   [ ] 1–4  [ ] 5–10  [ ] 11–20  [ ] 21–50  [ ] more than 50
2. **At how many sites?**
   [ ] 1  [ ] 2–3  [ ] 4–10  [ ] more than 10
3. **Which device types?**
   [ ] Routers (hEX, RB5009, CCR, L009 …)  [ ] Switches (CRS, CSS)  [ ] APs with `wifi` (ax/be)
   [ ] APs with legacy `wireless`  [ ] LTE/5G  [ ] CHR in VMs
4. **Smallest device in the fleet** (model): ____
5. **RouterOS versions:**
   [ ] current 7.x only  [ ] older 7.x too  [ ] still 6.x
6. **How do you manage the devices today?**
   [ ] Winbox/WebFig by hand  [ ] own scripts/.rsc files  [ ] Ansible or similar
   [ ] backup tool (Oxidized, Unimus …)  [ ] The Dude  [ ] other: ____
7. **Your RouterOS experience:**
   [ ] beginner  [ ] intermediate  [ ] expert (CLI, scripting)

## B. Getting started and daily use

8. **Where should the manager run?**
   [ ] on a MikroTik of the fleet  [ ] as CHR in a VM  [ ] don't care
9. **What do you mainly want to work with?**
   [ ] browser (WebFig or web UI)  [ ] Winbox  [ ] SSH/CLI  [ ] files in an editor  [ ] Git
10. **Which tools outside the MikroTiks are fine for you?**
    [ ] a browser only  [ ] Python on a PC  [ ] shell/bash  [ ] containers/Docker  [ ] a dedicated server
11. **How long may the initial setup take until the first managed device?**
    [ ] under 30 minutes  [ ] about 1 hour  [ ] half a day  [ ] don't care if it runs afterwards
12. **What has kept you from config management on MikroTik so far?** ____

## C. Features

13. **What matters to you?** (tick any, including what exists already; ✔ means part of 1.0, in brackets partly)
    * [ ] wizard for a new site (networks, VLANs, Wi-Fi in a few steps) ✔
    * [ ] adopt new devices at the push of a button (onboarding queue on the manager) ✔
    * [ ] branding package: after a reset a device returns to onboarding on its own ✔
    * [ ] netinstall station: reinstall with a fixed RouterOS version, hands-off
    * [ ] manage VLANs and port profiles centrally ✔
    * [ ] central Wi-Fi (CAPsMAN, guest network, PPSK) ✔
    * [ ] WPA2/WPA3 Enterprise
    * [ ] central admin login via RADIUS
    * [ ] full IPv6 (including VRRP, per-client rules) (✔)
    * [ ] redundancy: VRRP routers, backup manager ✔
    * [ ] link sites via WireGuard ✔
    * [ ] central, staged RouterOS updates ✔
    * [ ] backup before every change, automatic rollback ✔
    * [ ] detect manual changes on devices (audit) ✔
    * [ ] notifications (mail, Telegram or similar) (✔)
    * [ ] Home Assistant integration ✔
    * [ ] NetBox integration ✔
    * [ ] Git as workspace with review before release
    * [ ] fleet overview/monitoring in the browser (✔)
    * [ ] own DNS records, managed centrally ✔
    * [ ] several admins with different permissions
14. **Your top three from the list:** 1. ____ 2. ____ 3. ____
15. **What is missing from the list?** ____
16. **What would rule it out for you?** (e.g. "needs a server", "too much storage on the hEX") ____

## D. Taking part

17. **Would you test new versions before their release?**
    [ ] yes, in a lab/CHR  [ ] yes, on real devices  [ ] no
18. **Contact** (optional, only if you want to test): ____

## E. Tried it already?

19. **Have you tried cfm already?**
    [ ] no, did not know it  [ ] no, only read about it  [ ] yes, in a lab/CHR  [ ] yes, on real devices
20. **What worked, where did you get stuck?** ____

Thank you!
