# LAB sw2 (vm3): ether2/ether3 = to sw1, ether4 = srv1, ether5 = client in the IoT VLAN (vm5, VRF c)
:global cfmHost {"ports"={"ether2"="trunk";"ether3"="trunk";"ether4"="trunk";"ether5"="access:30"};"stpPrio"="0x4000"}
:global cfmG; :set ($cfmG->"mgmtExtra") ({"10.0.2.0/24"})
# Lab: admin stays active (SSH access from the host through lab.sh)
:set ($cfmG->"adminUser") "keep"
