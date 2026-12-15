# ============================================================
# cfm – VLAN-Tabelle (Key = VLAN-ID als String); VLAN entfernen = Zeile löschen, der Reconciler räumt auf
# Alle Schlüssel: Admin-Guide 4.2
# Doku: docs/{de,en}/admin-guide.md im Release-Archiv, github.com/langausd/mikrotik-fleetmanager
# ============================================================
:global cfmVlans {
  "10"={"name"="MGMT";"zone"="mgmt"};
  "30"={"name"="IOT";"zone"="iot";"dhcp"="50-200";"lease"="45m"};
  "40"={"name"="GAST";"zone"="guest";"dhcp"="100-200"};
  "20"={"name"="LAN";"zone"="lan";"gw"=66;"dns"="192.168.20.1"};
  "88"={"name"="ONBOARD";"zone"="onboard";"gw"=250;"dhcp"="100-199";"lease"="10m";"onboard"="yes"}
}
# VLAN 88 = Onboarding-Netz (Admin-Guide 7.1): passt zur Werks-IP 192.168.88.1 neuer Geräte, Gateway .250, DHCP
# vom Primary-Manager. Nie dauerhaft untagged an einem Port – nur per $cfmOnboard.
# Bereiche lassen sich per Schleife anlegen (Zone ggf. anpassen):
:for i from=101 to=119 do={
  :set ($cfmVlans->[:tostr $i]) {"name"=("V" . $i);"zone"="lan"}
}
