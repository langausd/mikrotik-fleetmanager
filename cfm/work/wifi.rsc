# ============================================================
# cfm – WLAN (gerendert vom CAPsMAN – Rolle capsman, DW1.5 – und als lokaler Fallback auf den APs, DW1.6)
#  ssids     Key = interner Name. vlan = Datapath-VLAN, bands = "2,5",
#            sec/ft/ftOverDs/pmf/isolation überschreiben die defaults, mlo = "enabled"|"disabled" (siehe mlo).
#            Passphrase NUR im Vault: cfm:psk.<key> - <key> ist der SSID-Schlüssel unten in
#            "ssids" (in dieser Vorlage z.B. "main", "guest" …), NICHT der SSID-Name selbst:
#            $cfmSecret key=psk.main value=...   (bei eigenen Sites den eigenen Schlüssel nehmen!)
#  master    SSID, die das physische Radio trägt (die übrigen werden virtuelle APs)
#  channels  Kanal-Pools je Band; RouterOS wählt daraus den passendsten Kanal.
#            dfs (nur 5 GHz, DW3.10) = höchste erlaubte Wartezeit vor dem Senden (CAC) auf DFS-Kanälen:
#              "no-cac" (keine DFS-Kanäle) | "1min-cac" (DFS ohne Wetterradar 5600-5650) | "10min-cac" (alle);
#              ohne Angabe wie "10min-cac" (RouterOS-Standard). Je AP abweichend: siehe dfs unten
#            sec/ft/ftOverDs/pmf überschreiben die Security aller SSIDs auf diesem Band (eigenes
#            Profil cfm-<SSID>-<Band>g, gleiche Passphrase). 6 GHz verlangt WPA3 mit PMF:
#              "6"={"band"="6ghz-ax";"freq"="5955,5975,...";"width"="20/40/80/160mhz";"sec"="wpa3-psk";"pmf"="required"}
#            Die Master-SSID sendet auf allen Bändern aus channels, weitere SSIDs laut "bands".
#  mlo       Wi-Fi 7 Multi-Link (multi-link-mode der Provisioning-Regeln): "disabled" (Standard) |
#            "auto" | "all" | "master" (nur die Master-SSID). Je SSID (DW2.3.1) besser im ssids-Eintrag:
#            "main"={...;"mlo"="enabled"} - nur die Master-SSID oder alle SSIDs einer Regel, nur im VLAN der
#            Master-SSID (ein mld-datapath je CAP), $cfmCheck prüft das. FT am MLD erst ab RouterOS 7.25.
#            Echtes MLO braucht be an den Wi-Fi-7-APs (be). Nach dem Umschalten am CAPsMAN
#            /system/script/run cfm-reprov-alle (~3 s ohne WLAN je AP).
#  reselect  Uhrzeit der nächtlichen Kanal-Neuwahl (reselect-time), leer = nur beim Start
#  ppsk      mehrere Passphrasen mit eigenem VLAN je SSID (RouterOS ≥ 7.17, nur WPA2-PSK,
#            VLAN nur mit wifi-qcom). Beispiel für die IoT-SSID:
#              "ppsk"={"iot"={"kameras"={"vlan"=31;"isolation"="yes"};"gast"={"vlan"=40}}}
#            optional "expires"="2026-12-31 23:59:59". Passphrasen NUR im Vault:
#            $cfmSecret key=ppsk.iot.kameras value=...
#            Die normale Passphrase der SSID gilt weiter (VLAN der SSID, DW2.2.1); nur PPSK:
#            "ppskOnly"="yes" an der SSID (nicht an der Master-SSID)
#  radios    optional je AP-Identity und Band (DW3.1, DW3.7): eine Frequenz (Pin), eine Liste (Pool nur für
#            diesen AP, RouterOS wählt daraus) oder "off" (Band an diesem AP aus, auch im Fallback); Frequenz oder
#            Liste optional mit höchster Kanalbreite "/20", "/40", "/80" oder "/160" (DW3.8, sonst width aus channels):
#              {"ap1"={"5"="5180";"2"="2412"};"cm1"={"5"="5500/80"};"ap2"={"5"="5660/40"};"ap3"={"5"="off"}}
#            Drei APs, die sich hören, brauchen drei getrennte Blöcke - mit 80 MHz gibt es in der EU ohne
#            Wetterradar nur zwei (36-48, 100-112); $cfmCheck lehnt Pins ab, deren Block über 5725 MHz reicht.
#            (ohne Eintrag wählt der CAPsMAN bei jeder Neuverbindung aus dem Pool unter channels; gilt auch für den Fallback)
#  dfs       optional je AP-Identity (nur 5 GHz, DW3.10): höchste erlaubte CAC, Werte wie dfs unter channels, z.B.
#            {"cm1"="10min-cac";"ap2"="no-cac"} - am CAPsMAN selbst (ohne Fallback) kostet Wetterradar nur beim
#            Start 10 min; an einem AP mit Fallback bei jedem Neuprovisionieren und im Fallback ($cfmCheck warnt)
#  be        optional Wi-Fi 7 je AP-Identity (DW3.11): Bänder mit 802.11be statt band aus channels, z.B.
#            {"ap1"="5,6"} (hAP be³). Abwärtskompatibel zu a/n/ac/ax; Voraussetzung für echtes MLO (mlo). Ein AP
#            ohne be-Radio fällt auf die normale Regel zurück. Neue Regeln erst mit cfm-reprov-alle an den CAPs.
#  txPower   optional Sendeleistung je AP-Identity und Band in dBm am Anschluss (TODO 72, DW3.7), z.B. bei externen
#            Antennen: {"cm1"={"2"=14;"5"=17}}. antenna-gain wirkt nicht (CRS418, 2026-11-16) - die EIRP-Grenze
#            (Sendeleistung + Antennengewinn - Kabeldämpfung) selbst einhalten. Ohne Eintrag: Landeslimit.
#  steer     Steering je Band (RouterOS >= 7.21, DW2.4): Liegt ein Client länger als "after" unter
#            "threshold" (dBm), schlägt ihm der AP per 802.11v die Nachbar-APs vor; "kick" trennt ihn,
#            wenn er danach noch bleibt (leer = nie trennen). Optional "count"/"period" der Vorschläge
#            (Standard 3 alle 30s). Schwellen vor Ort ermitteln, z.B.:
#              "steer"={"2"={"threshold"=-78;"after"="10s";"kick"="5m"};"5"={"threshold"=-75;"after"="10s"}}
#            Clients mit FT trennt "kick" nicht. Trennschwelle je Band (DW2.5), auch mit FT: "drop" (dBm),
#            optional "join" (Anmeldung erst ab diesem Pegel, Standard = drop; einige dB darüber, sonst
#            pendelt ein Client am Rand) und "hold" (so lange darf er unter drop liegen, Standard 0s):
#              "6"={"threshold"=-72;"after"="5s";"drop"=-74;"join"=-68;"hold"="30s"}
#            Nicht für SSIDs in isolierten VLANs (DP3.1).
#  minSignal Mindestsignal bei der Anmeldung (dBm): schwächere Clients weist der AP ab; eine laufende
#            Verbindung trennt er deshalb nicht (dafür drop in steer). Gilt nur auf Bändern ohne drop -
#            mit Trennschwelle entscheidet dort join (TODO 96)
#  fallback  an einer weiteren SSID: "fallback"="yes" -> sendet auch im lokalen Fallback der APs über einen eigenen
#            lokalen virtuellen AP je Radio, den das Skript cfm-fallback ~20 s nach dem Verlust des CAPsMAN einschaltet
#            (DW1.12; die Master-SSID sendet im Fallback immer, DW1.6). Nicht zusammen mit switch (im Fallback ohne Schalter)
#  switch    an einer weiteren SSID: "switch"="off"|"on" -> per Skript schaltbar (DW4.1), Wert =
#            Grundzustand. Der CAPsMAN bekommt cfm-ssid-<key>-on/-off (z.B. für Home Assistant über
#            capsmanApi), :global cfmSsid<key> zeigt den Zustand; Schlüssel nur a-z0-9
#  autoOff   zu switch: nach dieser Dauer wieder aus, z.B. "autoOff"="50h"
#  others    andere Funknetze im 2,4-GHz-Band für den Kanal-Vorschlag von $cfmWifiScan (DW3.5):
#            "type" zigbee|thread (dazu "ch" 11-26 oder "auto" = Kanal vorschlagen) | milight-rgbw |
#            milight-cct | milight-rgbcct | ble | bt; optional "near" (APs neben dem Sender, z.B.
#            "ap1,ap2" - dort zählt das Netz dreifach) und "w" (Gewicht dort, Standard je Typ):
#              "others"={"zha"={"type"="zigbee";"ch"=25;"near"="ap1"};"otbr"={"type"="thread";"ch"="auto"}}
#            $cfmCheck warnt, wenn ein Pin in radios einen festen Zigbee-/Thread-Kanal überdeckt.
#            Optional "energy"={"11"=-82;"12"=-75;...}: am Koordinator gemessene Energie je Kanal (dBm negativ,
#            sonst Prozent, ganze Zahlen) - lauter Kanal kostet beim Vorschlag für "auto" mehr (DW3.5.1). Werte
#            finden: Admin-Guide 8.7, tools/rf-others.py
# Eigene Radios des CAPsMAN-Geräts: Hostfile capsmanRadios="yes" (DW1.7)
# 5 GHz (TODO 87, Befund 2026-11-16): In DE gelten auf 5150-5350 und 5470-5725 bis 23 bzw. 30 dBm EIRP, auf
#            5745-5825 nur 14 dBm (SRD-Band) - aus einem gemischten Pool wählte RouterOS den oberen Bereich, 9 dB
#            weniger. Die Vorlage nimmt drei 80-MHz-Blöcke: 5180-5240 (36-48), DFS 5260-5320 (52-64, 23 dBm wie 36-48;
#            seit 2026-12-01, TODO 104 - mit vier APs, die sich hören, fehlte sonst ein Block) und DFS 5500-5560
#            (100-112, 30 dBm). Nicht im
#            Pool (DW3.8, 2026-11-17): 5580 (Block 116-128 enthält Wetterradar, 10 min CAC, je AP über dfs) und 5660-5700 (80 MHz auf
#            132-144 = 5650-5730, über dem Ende des Bands 5470-5725) - je AP mit Breite nutzbar, z.B. "5660/40".
#            Preis von DFS: Nach jedem Start eines Radios auf einem DFS-Kanal ist 5 GHz mindestens 60 s still
#            (CAC), bei Radar wechselt der Kanal - auch im lokalen Fallback der APs. Variante ohne DFS: unter dem Block.
# ============================================================
:global cfmWifi {
  "country"="Germany";
  "master"="main";
  "defaults"={"sec"="wpa2-psk,wpa3-psk";"ft"="yes";"ftOverDs"="yes";"pmf"="allowed";"rrm"="yes";"wnm"="yes";"isolation"="no"};
  "ssids"={
    "main"={"ssid"="Demo";"vlan"=20;"bands"="2,5"};
    "guest"={"ssid"="Demo-Gast";"vlan"=40;"bands"="2,5";"isolation"="yes"};
    "event"={"ssid"="Demo-Event";"vlan"=40;"bands"="2,5";"isolation"="yes"};
    "iot"={"ssid"="Demo-IoT";"vlan"=30;"bands"="2";"sec"="wpa2-psk";"ft"="no";"pmf"="disabled"}
  };
  "channels"={
    "2"={"band"="2ghz-ax";"freq"="2412,2437,2462";"width"="20mhz"};
    "5"={"band"="5ghz-ax";"freq"="5180,5200,5220,5240,5260,5280,5300,5320,5500,5520,5540,5560";"width"="20/40/80mhz";"dfs"="1min-cac"}
  };
  "reselect"="03:00";
  "ppsk"={};
  "radios"={};
  "dfs"={};
  "txPower"={};
  "steer"={};
  "others"={}
}
# Variante ohne DFS (TODO 87): keine CAC, aber nur ein 80-MHz-Block - alle APs im selben Kanal. Zum Umschalten einkommentieren:
# :set ($cfmWifi->"channels"->"5") {"band"="5ghz-ax";"freq"="5180,5200,5220,5240";"width"="20/40/80mhz";"dfs"="no-cac"}
