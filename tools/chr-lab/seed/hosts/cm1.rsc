# LAB cm1 (vm1): ether1 = QEMU user net (SSH from the host), ether2/ether3 = trunks to vm2/vm3 (star)
:global cfmHost {"ports"={"ether2"="trunk";"ether3"="trunk"}}
:global cfmG; :set ($cfmG->"mgmtExtra") ({"10.0.2.0/24"})
# Lab: admin stays active (SSH access from the host through lab.sh)
:set ($cfmG->"adminUser") "keep"
# Lab: manager tick every minute (default 10m), otherwise the tests wait minutes for feedback
:set ($cfmG->"mgrTick") "1m"
