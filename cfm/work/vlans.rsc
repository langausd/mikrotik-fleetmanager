# ============================================================
#de cfm – VLAN-Tabelle (Key = VLAN-ID als String); VLAN entfernen = Zeile löschen, der Reconciler räumt auf
#de Alle Schlüssel: Admin-Guide 4.2
#de Doku: docs/de/admin-guide.md im Release-Archiv, github.com/langausd/mikrotik-fleetmanager
#en cfm – VLAN table (key = VLAN ID as a string); to remove a VLAN delete its line, the reconciler cleans up
#en All keys: admin guide 4.2
#en Docs: docs/en/admin-guide.md in the release archive, github.com/langausd/mikrotik-fleetmanager
# ============================================================
:global cfmVlans {
  "10"={"name"="MGMT";"zone"="mgmt"};
  "30"={"name"="IOT";"zone"="iot";"dhcp"="50-200";"lease"="45m"};
  "40"={"name"="GAST";"zone"="guest";"dhcp"="100-200"};
  "20"={"name"="LAN";"zone"="lan";"gw"=66;"dns"="192.168.20.1"};
  "88"={"name"="ONBOARD";"zone"="onboard";"gw"=250;"dhcp"="100-199";"lease"="10m";"onboard"="yes"}
}
#de VLAN 88 = Onboarding-Netz (Admin-Guide 7.1): passt zur Werks-IP 192.168.88.1 neuer Geräte, Gateway .250, DHCP
#de vom Primary-Manager. Nie dauerhaft untagged an einem Port – nur per $cfmOnboard.
#de Bereiche lassen sich per Schleife anlegen (Zone ggf. anpassen):
#en VLAN 88 = onboarding network (admin guide 7.1): matches the factory IP 192.168.88.1 of new devices, gateway .250, DHCP
#en from the primary manager. Never permanently untagged on a port – only with $cfmOnboard.
#en Ranges can be created with a loop (adjust the zone if needed):
:for i from=101 to=119 do={
  :set ($cfmVlans->[:tostr $i]) {"name"=("V" . $i);"zone"="lan"}
}
