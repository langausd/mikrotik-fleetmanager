# LAB sw1 (vm2), phase MLAG: ether3/ether4 (peer) and ether5 (srv1) are in mlag.rsc
:global cfmHost {"ports"={"ether2"="trunk";"ether6"="access:30";"ether7"="access:30"};"stpPrio"="0x4000"}
:global cfmG; :set ($cfmG->"mgmtExtra") ({"10.0.2.0/24"})
# Lab: admin stays active (SSH access from the host through lab.sh)
:set ($cfmG->"adminUser") "keep"
