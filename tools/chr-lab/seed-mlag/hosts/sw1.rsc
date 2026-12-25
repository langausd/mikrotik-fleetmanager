# LAB sw1 (vm2): ether2 = cm1, ether3/ether4 = to sw2 (two trunks before MLAG, RSTP blocks one), ether5 = srv1,
# ether6/ether7 = clients in the IoT VLAN (vm5, VRF a and b)
:global cfmHost {"ports"={"ether2"="trunk";"ether3"="trunk";"ether4"="trunk";"ether5"="trunk";"ether6"="access:30";"ether7"="access:30"};"stpPrio"="0x4000"}
:global cfmG; :set ($cfmG->"mgmtExtra") ({"10.0.2.0/24"})
# Lab: admin stays active (SSH access from the host through lab.sh)
:set ($cfmG->"adminUser") "keep"
