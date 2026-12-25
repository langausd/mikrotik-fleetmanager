# LAB cm2 (vm3): backup manager. stp="none" checks the option from DP1.2 (only one uplink, no loop).
:global cfmHost {"ports"={"ether2"="trunk"};"stp"="none"}
:global cfmG; :set ($cfmG->"mgmtExtra") ({"10.0.2.0/24"})
# Lab: admin stays active (SSH access from the host through lab.sh)
:set ($cfmG->"adminUser") "keep"
# Lab: manager tick every minute (default 10m), otherwise the tests wait minutes for feedback
:set ($cfmG->"mgrTick") "1m"
