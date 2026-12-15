# ============================================================
# cfm – feste DHCP-Leases je VLAN: "<VID>"={"<name>"={"mac"="AA:BB:CC:DD:EE:FF";"ip"=<Host-Teil>}}
# Alle Schlüssel und Beispiel: Admin-Guide 4.6, von außen eintragen 8.22
# Doku: docs/{de,en}/admin-guide.md im Release-Archiv, github.com/langausd/mikrotik-fleetmanager
# Leer bleibt es bei ({}) - ein leeres {} liest RouterOS als Codeblock (Syntaxfehler beim /import).
# ============================================================
:global cfmLeases ({})
