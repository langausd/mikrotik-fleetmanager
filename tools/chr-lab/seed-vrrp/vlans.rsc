# ============================================================
# LAB (router test, e2e-vrrp.sh): VLANs as in the target setup of a site whose internet router is in the LAN (variant
# C): LAN gateway of the routers is the VIP .2, the internet router keeps .1 and stays the default gateway of the LAN
# clients (dhcpGw, DN1.2); LAN, IoT and guest with DHCP from the VRRP master, DNS of the LAN clients is the VIP (DR3.1).
# ============================================================
:global cfmVlans {
  "10"={"name"="MGMT";"zone"="mgmt"};
  "20"={"name"="LAN";"zone"="lan";"gw"=2;"dhcp"="100-150";"dhcpGw"=1;"lease"="10d"};
  "30"={"name"="IOT";"zone"="iot";"dhcp"="50-200";"lease"="45m"};
  "40"={"name"="GAST";"zone"="guest";"dhcp"="100-200"};
  "88"={"name"="ONBOARD";"zone"="onboard";"gw"=250;"dhcp"="100-199";"lease"="10m";"onboard"="yes"}
}
