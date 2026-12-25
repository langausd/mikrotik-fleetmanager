# LAB cm1 (vm1): primary manager, ether2 = trunk to sw1. Later also a router (gateway .1 of the VLANs).
:global cfmHost {"ports"={"ether2"="trunk"}}
:global cfmG; :set ($cfmG->"mgmtExtra") ({"10.0.2.0/24"})
# Lab: admin stays active (SSH access from the host through lab.sh)
:set ($cfmG->"adminUser") "keep"
# Lab: manager tick every minute
:set ($cfmG->"mgrTick") "1m"
