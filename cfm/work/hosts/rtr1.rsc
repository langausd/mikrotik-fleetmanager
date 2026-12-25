#de rtr1 – Core-Router (VRRP routerId 1 = Master), Uplink zum Internet-Router im VLAN 20
#en rtr1 – core router (VRRP routerId 1 = master), uplink to the internet router in VLAN 20
:global cfmHost {
  "routerId"=1;
  "ports"={"ether1"="trunk";"ether2"="trunk"};
  "wan"={"if"="vlan20";"gw"="192.168.20.1";"dns"="192.168.20.1"}
}
#de Zweiter Router: Hostfile rtr2.rsc mit "routerId"=2, sonst identisch.
#en Second router: host file rtr2.rsc with "routerId"=2, otherwise identical.
