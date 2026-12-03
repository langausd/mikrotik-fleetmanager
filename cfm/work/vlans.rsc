# ============================================================
# cfm – VLAN-Tabelle (Key = VLAN-ID als String)
#  name   Anzeigename (Kommentar); Interfaces heißen vlan<VID> / vrrp<VID>
#  zone   Firewall-Zone (mgmt|lan|iot|guest|… siehe policy in global.rsc)
#  net    Subnetz; Default 192.168.<VID>.0/24 (nur VID <= 255)
#  gw     Host-Anteil des Gateways/VRRP-VIP (Default 1)
#  vrid   VRRP-ID (1-255) - nur nötig bei VRRP (routerId) und VID > 255; sonst gilt die VID
#  dhcp   "a-b" Host-Bereich des DHCP-Pools oder "no" (Default "no")
#  dns    DNS-Server für DHCP-Clients (Default = Gateway)
#  dhcpGw Host-Anteil des Gateways, das DHCP-Clients bekommen, wenn es nicht der Router sein soll -
#         z.B. der Internet-Router im selben Netz (DN1.2): "dhcpGw"=1; der Router bleibt Gateway (gw) für
#         die übrigen VLANs und DNS-Server, sofern dns nichts anderes sagt
#  asymRouting "internet" und/oder Netze, als Wert oder Liste - nur für das WAN-VLAN, wenn der Internet-Router
#         im selben Netz steht: Clients mit Gateway VIP (statt dhcpGw) erreichen das Internet ("internet") bzw.
#         private Netze hinter dem Internet-Router, z.B. dessen VPN zu einem anderen Standort ("a.b.c.d/nn") -
#         Hinweg über den Router ohne conntrack, Antwort direkt vom Internet-Router. Übergangslösung bis zum
#         Transfernetz (DR3.2, DR3.2.1); Default aus. Beispiel: "asymRouting"={"internet";"192.168.99.0/24"}
#  lease  DHCP-Lease-Zeit (Default 30m)
#  ntp    "redirect" = NTP (udp/123) an jedes Ziel außer dem Router landet beim Router - für Geräte mit
#         fest eingebautem NTP-Server (DN2.2)
#  limit  Bandbreite des ganzen Netzes "Download/Upload" aus Sicht der Clients, z.B. "50M/10M" (k/M/G, ohne
#         Komma); die Clients teilen sie gleich auf (PCQ). Gilt für allen gerouteten Verkehr des Netzes (DR2.7)
#  limitClient  Obergrenze je Client, z.B. "10M/2M" - mit oder ohne limit
#  l3     "no" = Router legt kein Interface/IP an (reines L2-VLAN)
#  onboard "yes" = Onboarding-VLAN (genau eins, siehe unten)
#  isolate "yes" = Clients erreichen nur Gateway und Broadcast, nicht einander - auch nicht über
#         verschiedene APs oder Switches (DP3.1)
#  ipv6   "yes" = IPv6 im VLAN (DR5.1): Router-Adresse ::1 aus global.rsc ipv6.prefix bzw. DHCPv6-PD und ipv6.ula,
#         Clients per SLAAC, Subnetz-ID = VID als Hex-Ziffern (VLAN 20 -> <Präfix>:20::/64); "<1-4 Hex-Ziffern>" =
#         eigene Subnetz-ID (nötig, wenn die VID nicht ins Präfix passt, z.B. bei einem /56). Nicht mit isolate.
#  isolateAllow  Ausnahmen der Isolation: Namen aus leases.rsc oder MACs, z.B. "drucker,02:00:00:00:00:30"
# VLAN entfernen = Zeile löschen -> Reconciler räumt überall auf.
# ============================================================
:global cfmVlans {
  "10"={"name"="MGMT";"zone"="mgmt"};
  "30"={"name"="IOT";"zone"="iot";"dhcp"="50-200";"lease"="45m"};
  "40"={"name"="GAST";"zone"="guest";"dhcp"="100-200"};
  "20"={"name"="LAN";"zone"="lan";"gw"=66;"dns"="192.168.20.1"};
  "88"={"name"="ONBOARD";"zone"="onboard";"gw"=250;"dhcp"="100-199";"lease"="10m";"onboard"="yes"}
}
# VLAN 88 = Onboarding-Netz (siehe README "Onboarding"): passt zur Werks-IP 192.168.88.1
# neuer Geräte, Gateway .250 (Router, nur MikroTik-Update-Server erreichbar), DHCP vom
# Primary-Manager. Nie dauerhaft untagged an einem Port – nur per $cfmOnboard.
# Bereiche lassen sich per Schleife anlegen (Zone ggf. anpassen):
:for i from=101 to=119 do={
  :set ($cfmVlans->[:tostr $i]) {"name"=("V" . $i);"zone"="lan"}
}
