# ============================================================
#de cfm – feste DHCP-Leases je VLAN: "<VID>"={"<name>"={"mac"="AA:BB:CC:DD:EE:FF";"ip"=<Host-Teil>}}
#de Alle Schlüssel und Beispiel: Admin-Guide 4.6, von außen eintragen 11.8
#de Doku: docs/de/admin-guide.md im Release-Archiv, github.com/langausd/mikrotik-fleetmanager
#de Leer bleibt es bei ({}) - ein leeres {} liest RouterOS als Codeblock (Syntaxfehler beim /import).
#en cfm – static DHCP leases per VLAN: "<VID>"={"<name>"={"mac"="AA:BB:CC:DD:EE:FF";"ip"=<host part>}}
#en All keys and an example: admin guide 4.6, entering them from outside 11.8
#en Docs: docs/en/admin-guide.md in the release archive, github.com/langausd/mikrotik-fleetmanager
#en Leave ({}) if it is empty - RouterOS reads an empty {} as a code block (syntax error with /import).
# ============================================================
:global cfmLeases ({})
