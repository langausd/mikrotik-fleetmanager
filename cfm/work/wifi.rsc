# ============================================================
#de cfm – WLAN: CAPsMAN (Rolle capsman) und lokaler Fallback der APs
#de Alle Schlüssel: Admin-Guide 4.4, Kanäle planen 9.2, Steering 9.6
#de Doku: docs/de/admin-guide.md im Release-Archiv, github.com/langausd/mikrotik-fleetmanager
#de Passphrasen nur im Vault: $cfmSecret key=psk.<Schlüssel unter ssids> value=... (z.B. psk.main)
#de 5 GHz: drei 80-MHz-Blöcke, zwei mit DFS (bis 1 min Pause nach dem Start); Variante ohne DFS unten
#en cfm – Wi-Fi: CAPsMAN (role capsman) and local fallback of the APs
#en All keys: admin guide 4.4, planning channels 9.2, steering 9.6
#en Docs: docs/en/admin-guide.md in the release archive, github.com/langausd/mikrotik-fleetmanager
#en Passphrases only in the vault: $cfmSecret key=psk.<key under ssids> value=... (e.g. psk.main)
#en 5 GHz: three 80 MHz blocks, two with DFS (up to 1 min pause after the start); variant without DFS below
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
#de Variante ohne DFS: keine CAC, aber nur ein 80-MHz-Block - alle APs im selben Kanal. Zum Umschalten Kommentarzeichen weg:
#en Variant without DFS: no CAC, but only one 80 MHz block - all APs on the same channel. Uncomment it to switch over:
# :set ($cfmWifi->"channels"->"5") {"band"="5ghz-ax";"freq"="5180,5200,5220,5240";"width"="20/40/80mhz";"dfs"="no-cac"}
