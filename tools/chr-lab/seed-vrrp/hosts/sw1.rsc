# LAB sw1 (vm5): switch without role router on cm1/ether5 with an exit of its own like a cage network at a site: address
# in the LAN VLAN (sw1.post.rsc), default route through the internet router instead of the management VIP. Answers to
# WireGuard peers have to go through the management VIP nevertheless (rt:wg, DR4.2).
:global cfmHost {"ports"={"ether2"="trunk"};"cpuVlans"={20};"gw"="192.168.20.1";"dns"="192.168.20.1"}
:global cfmG; :set ($cfmG->"mgmtExtra") ({"10.0.2.0/24";"192.168.20.10/32"})
# Lab: admin stays active (SSH access from the host through lab.sh)
:set ($cfmG->"adminUser") "keep"
