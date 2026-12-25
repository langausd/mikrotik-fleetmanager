# LAB cm1 (vm1): primary manager, central switch of the star topology and third router (routerId 3). ether2/ether3 =
# trunks to r1/r2, ether4 = internet router (LAN untagged, IoT/guest tagged for its VRF clients), ether5 = trunk to sw1.
# WAN = LAN VLAN with the internet router as the gateway (as in the target setup).
:global cfmHost {"ports"={"ether2"="trunk";"ether3"="trunk";"ether4"="hybrid:20";"ether5"="trunk"};"routerId"=3;"wan"={"if"="vlan20";"gw"="192.168.20.1";"dns"="192.168.20.1"}}
:global cfmG; :set ($cfmG->"mgmtExtra") ({"10.0.2.0/24";"192.168.20.10/32"})
# Policy as in the target setup: LAN -> IoT/guest/internet without NAT, IoT without internet, guests with a fixed NAT
# address
:set ($cfmG->"policy") ({"mgmt"="*";"lan"="iot,guest,wan";"iot"="";"guest"="wan@192.168.20.199";"onboard"="*mtupdate"})
# Lab: admin stays active (SSH access from the host through lab.sh), manager tick every minute
:set ($cfmG->"adminUser") "keep"
:set ($cfmG->"mgrTick") "1m"
