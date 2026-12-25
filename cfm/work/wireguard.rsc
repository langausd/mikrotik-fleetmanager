# ============================================================
# cfm – WireGuard: Fernzugang für Admins (peers), Standortkopplung (sites), DynDNS (self)
# Alle Schlüssel: Admin-Guide 4.5, Fernzugang 10.4, Standorte koppeln 10.5
# Doku: docs/{de,en}/admin-guide.md im Release-Archiv, github.com/langausd/mikrotik-fleetmanager
# Ohne Peers (peers={}) bleibt das Interface aus; Schlüssel nur im Vault (wg.admin, wg.site, ddns.auth).
# ============================================================
:global cfmWg {
  "listenPort"=13231;
  "net"="192.168.250.0/24";
  "peers"={
  }
}
