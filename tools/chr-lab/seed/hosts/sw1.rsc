# LAB sw1 (vm2): switch/router test device
:global cfmHost {"ports"={"ether2"="trunk"};"igmp"="yes";"routerId"=1;"wan"={"if"="ether1";"dhcp"="yes"}}
:global cfmG; :set ($cfmG->"mgmtExtra") ({"10.0.2.0/24"})
# Lab: check a fixed NAT address (DR2.3) on the WAN ether1 (the sample data use *wan)
:set ($cfmG->"policy"->"guest") "wan@10.0.2.99"
# Lab: admin stays active (SSH access from the host through lab.sh)
:set ($cfmG->"adminUser") "keep"
