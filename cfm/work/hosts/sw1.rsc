#de sw1 – Access-Switch (Beispiel: CRS326-24G-2S+)
#de Alle nicht genannten Ports: access im LAN-VLAN 20.
#de Uplink aus zwei Kabeln (LACP, DP2.1): "bonds"={"bond1"={"slaves"="sfp-sfpplus1,sfp-sfpplus2"}} und
#de "bond1"="trunk" unter ports. Redundant über zwei Switches (MLAG): mlag.rsc.
#en sw1 – access switch (example: CRS326-24G-2S+)
#en All ports not listed: access in the LAN VLAN 20.
#en Uplink of two cables (LACP, DP2.1): "bonds"={"bond1"={"slaves"="sfp-sfpplus1,sfp-sfpplus2"}} and
#en "bond1"="trunk" under ports. Redundant over two switches (MLAG): mlag.rsc.
:global cfmHost {
  "portDefault"="access:20";
  "ports"={
    "sfp-sfpplus1"="trunk";
    "ether1"="trunk";
    "ether2"="trunk-ap";
    "ether3"="trunk-ap";
    "ether8"="access:30";
    "ether24"="access:10"
  };
  "stpPrio"="0x4000";
  "igmp"="yes"
}
