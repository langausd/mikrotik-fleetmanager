# ============================================================
#de cfm – WireGuard: Fernzugang für Admins (peers), Standortkopplung (sites), DynDNS (self)
#de Alle Schlüssel: Admin-Guide 4.5, Fernzugang 10.4, Standorte koppeln 10.5
#de Doku: docs/de/admin-guide.md im Release-Archiv, github.com/langausd/mikrotik-fleetmanager
#de Ohne Peers (peers={}) bleibt das Interface aus; Schlüssel nur im Vault (wg.admin, wg.site, ddns.auth).
#en cfm – WireGuard: remote access for admins (peers), coupling of sites (sites), DynDNS (self)
#en All keys: admin guide 4.5, remote access 10.4, coupling sites 10.5
#en Docs: docs/en/admin-guide.md in the release archive, github.com/langausd/mikrotik-fleetmanager
#en Without peers (peers={}) the interface stays off; keys only in the vault (wg.admin, wg.site, ddns.auth).
# ============================================================
:global cfmWg {
  "listenPort"=13231;
  "net"="192.168.250.0/24";
  "peers"={
  }
}
