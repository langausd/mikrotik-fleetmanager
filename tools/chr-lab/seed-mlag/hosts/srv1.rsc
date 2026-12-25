# LAB srv1 (vm4): server on both switches, ether2 = sw1, ether3 = sw2 (two trunks before the bond)
:global cfmHost {"ports"={"ether2"="trunk";"ether3"="trunk"}}
:global cfmG; :set ($cfmG->"mgmtExtra") ({"10.0.2.0/24"})
# Lab: admin stays active (SSH access from the host through lab.sh)
:set ($cfmG->"adminUser") "keep"
