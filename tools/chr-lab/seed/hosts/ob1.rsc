# LAB ob1 (vm3): test device for the onboarding push. ether2 = trunk to cm1/ether3, ether1 = QEMU user net as WAN (after
# the no-defaults reset the router role restores the DHCP client and with it the SSH access from the host)
:global cfmHost {"ports"={"ether2"="trunk";"ether1"="wan"};"wan"={"if"="ether1";"dhcp"="yes"}}
:global cfmG; :set ($cfmG->"mgmtExtra") ({"10.0.2.0/24"})
# Lab: admin stays active (SSH access from the host through lab.sh)
:set ($cfmG->"adminUser") "keep"
