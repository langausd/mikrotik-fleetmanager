# --- generic part of cfm-bootstrap.rsc (appended by $cfmBootstrap) ---
# Expects the locals: ip (x.x.x.x/nn), uplink (port or "*" = all Ethernet ports),
#                      mv (management VLAN), gw, keys (list of PEMs)
# Minimal: make the management VLAN reachable + user cfm with the manager keys. VLAN filtering stays off – only the role
# base arms it.
:local br "bridge"
:if ([:len [/interface/bridge/find where name=$br]] = 0) do={ /interface/bridge/add name=$br protocol-mode=rstp vlan-filtering=no }
:if ($uplink = "*") do={
  # Onboarding push: all Ethernet ports into the bridge – no matter where the cable is
  :foreach i in=[/interface/ethernet/find] do={
    :local n [/interface/ethernet/get $i name]
    :if ([:len [/interface/bridge/port/find where interface=$n]] = 0) do={ /interface/bridge/port/add bridge=$br interface=$n }
  }
} else={
  :if ([:len [/interface/bridge/port/find where interface=$uplink]] = 0) do={ /interface/bridge/port/add bridge=$br interface=$uplink }
}
:local vif ("vlan" . $mv)
:if ([:len [/interface/vlan/find where name=$vif]] = 0) do={ /interface/vlan/add name=$vif interface=$br vlan-id=$mv }
:if ($uplink != "*" and [:len [/interface/bridge/vlan/find where vlan-ids=$mv]] = 0) do={ /interface/bridge/vlan/add bridge=$br vlan-ids=$mv tagged=($br . "," . $uplink) }
:if ([:len [/ip/address/find where interface=$vif]] = 0) do={ /ip/address/add address=$ip interface=$vif }
# Comment = cfm tag of the role base: it takes over the route and sets the gateway from the host file if there is one
# (gw=...). Without the tag it would stay next to it – two default routes by ECMP (found on hardware 2026-09-26).
:if ([:len [/ip/route/find where dst-address="0.0.0.0/0" and gateway=$gw]] = 0) do={ /ip/route/add dst-address=0.0.0.0/0 gateway=$gw comment="cfm:rt:default" }
# Factory config of a router: management VLAN into the LAN list, otherwise its firewall blocks the manager
:if ([:len [/interface/list/find where name="LAN"]] > 0 and [:len [/interface/list/member/find where list="LAN" and interface=$vif]] = 0) do={ /interface/list/member/add list=LAN interface=$vif }
# after reset-configuration no-defaults the log rules are missing as well
:if ([:len [/system/logging/find]] = 0) do={ :foreach t in={"info";"warning";"error";"critical"} do={ /system/logging/add topics=$t action=memory } }
:if ([:len [/user/find where name="cfm"]] = 0) do={
  /user/add name=cfm group=full comment="cfm-sys:user" password=[:rndstr length=40 from="abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"]
}
/user/ssh-keys/remove [find where user=cfm]
:local i 0
:foreach k in=$keys do={
  :set i ($i + 1)
  /file/add name=("cfm-mgr" . $i . ".pem") contents=$k
  :delay 500ms
  /user/ssh-keys/import user=cfm public-key-file=("cfm-mgr" . $i . ".pem")
}
/ip/service/set [find where name=ssh and !dynamic] disabled=no
# RouterOS 7.25 checks host keys in the SSH client (on after a reset): otherwise the first pull of the agent from the
# manager would fail with "host key not trusted" (DS1.5); 7.24 does not know the property
:if ([:typeof ([/ip/ssh/get]->"known-hosts-validation")] != "nothing") do={ /ip/ssh/set known-hosts-validation=no }
:local s ""
:onerror e in={ :set s [/system routerboard get serial-number] } do={}
:if ([:len $s] = 0) do={ :onerror e in={ :set s [/system/license/get system-id] } do={} }
:put ({%ONB001 ip=$ip vif=$vif uplink=$uplink s=$s%})
:put {%ONB002%}
