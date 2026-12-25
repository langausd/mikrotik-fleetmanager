# LAB r1 (vm2): VRRP master (routerId 1). WAN = LAN VLAN with the internet router as the gateway (as in the target
# setup).
:global cfmHost {"ports"={"ether2"="trunk"};"routerId"=1;"wan"={"if"="vlan20";"gw"="192.168.20.1";"dns"="192.168.20.1"}}
:global cfmG; :set ($cfmG->"mgmtExtra") ({"10.0.2.0/24";"192.168.20.10/32"})
# Policy as in the target setup: LAN -> IoT/guest/internet without NAT, IoT without internet, guests with a fixed NAT
# address
:set ($cfmG->"policy") ({"mgmt"="*";"lan"="iot,guest,wan";"iot"="";"guest"="wan@192.168.20.199";"onboard"="*mtupdate"})
# Lab: admin stays active (SSH access from the host through lab.sh)
:set ($cfmG->"adminUser") "keep"
