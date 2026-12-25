# LAB r2 (vm3): first backup (routerId 2). WAN = LAN VLAN with the internet router as the gateway (as in the target
# setup); own NTP servers as a list (TODO 59).
:global cfmHost {"ports"={"ether2"="trunk"};"routerId"=2;"wan"={"if"="vlan20";"gw"="192.168.20.1";"dns"="192.168.20.1";"ntp"={"192.168.20.1";"198.51.100.1"}}}
:global cfmG; :set ($cfmG->"mgmtExtra") ({"10.0.2.0/24";"192.168.20.10/32"})
# Policy as in the target setup: LAN -> IoT/guest/internet without NAT, IoT without internet, guests with a fixed NAT
# address
:set ($cfmG->"policy") ({"mgmt"="*";"lan"="iot,guest,wan";"iot"="";"guest"="wan@192.168.20.199";"onboard"="*mtupdate"})
# Lab: admin stays active (SSH access from the host through lab.sh)
:set ($cfmG->"adminUser") "keep"
