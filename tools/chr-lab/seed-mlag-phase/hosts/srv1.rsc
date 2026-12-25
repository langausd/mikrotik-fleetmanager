# LAB srv1 (vm4), phase MLAG: LACP bond over both switches (DP2.1)
:global cfmHost {"bonds"={"bond1"={"slaves"="ether2,ether3"}};"ports"={"bond1"="trunk"}}
:global cfmG; :set ($cfmG->"mgmtExtra") ({"10.0.2.0/24"})
# Lab: admin stays active (SSH access from the host through lab.sh)
:set ($cfmG->"adminUser") "keep"
