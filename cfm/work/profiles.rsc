# ============================================================
# cfm – Port-Profile, im Hostfile: ports={"ether2"="access:40";"ether1"="trunk"}
# Alle Schlüssel, vport für Karten virtueller Maschinen: Admin-Guide 4.3
# Doku: docs/{de,en}/admin-guide.md im Release-Archiv, github.com/langausd/mikrotik-fleetmanager
# Kommentare nur im Kopf, nicht zwischen den Zeilen des Arrays (Syntaxfehler beim /import).
# ============================================================
:global cfmProfiles {
  "trunk"={"tag"="*"};
  "trunk-ap"={"tag"="mgmt,lan,iot,guest"};
  "access"={"untag"="arg";"edge"="yes"};
  "vport"={"untag"="arg"};
  "hybrid"={"untag"="arg";"tag"="*"};
  "wan"={"bridge"="no"};
  "off"={"bridge"="no";"disabled"="yes"}
}
