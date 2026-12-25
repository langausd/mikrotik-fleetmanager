# LAB sw2 (vm3), phase MLAG: ether2/ether3 (peer) and ether4 (srv1) are in mlag.rsc
:global cfmHost {"ports"={"ether5"="access:30"};"stpPrio"="0x4000"}
:global cfmG; :set ($cfmG->"mgmtExtra") ({"10.0.2.0/24"})
# Lab: admin stays active (SSH access from the host through lab.sh)
:set ($cfmG->"adminUser") "keep"
