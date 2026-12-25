# ============================================================
#de cfm – Port-Profile, im Hostfile: ports={"ether2"="access:40";"ether1"="trunk"}
#de Alle Schlüssel, vport für Karten virtueller Maschinen: Admin-Guide 4.3
#de Doku: docs/de/admin-guide.md im Release-Archiv, github.com/langausd/mikrotik-fleetmanager
#de Kommentare nur im Kopf, nicht zwischen den Zeilen des Arrays (Syntaxfehler beim /import).
#en cfm – port profiles, in the host file: ports={"ether2"="access:40";"ether1"="trunk"}
#en All keys, vport for the cards of virtual machines: admin guide 4.3
#en Docs: docs/en/admin-guide.md in the release archive, github.com/langausd/mikrotik-fleetmanager
#en Comments only in the header, not between the lines of the array (syntax error with /import).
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
