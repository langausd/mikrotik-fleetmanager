# ============================================================
# cfm – WLAN: CAPsMAN (Rolle capsman) und lokaler Fallback der APs
# Alle Schlüssel: Admin-Guide 4.4, Kanäle planen 8.19, Steering 8.16
# Doku: docs/{de,en}/admin-guide.md im Release-Archiv, github.com/langausd/mikrotik-fleetmanager
# Passphrasen nur im Vault: $cfmSecret key=psk.<Schlüssel unter ssids> value=... (z.B. psk.main)
# 5 GHz: drei 80-MHz-Blöcke, zwei mit DFS (bis 1 min Pause nach dem Start); Variante ohne DFS unten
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
# Variante ohne DFS: keine CAC, aber nur ein 80-MHz-Block - alle APs im selben Kanal. Zum Umschalten einkommentieren:
# :set ($cfmWifi->"channels"->"5") {"band"="5ghz-ax";"freq"="5180,5200,5220,5240";"width"="20/40/80mhz";"dfs"="no-cac"}
