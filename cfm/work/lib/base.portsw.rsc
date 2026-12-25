# ============================================================
# cfm lib/base.portsw.rsc – body of the scripts cfm-port-<name>-normal/-alt/-toggle (switchable port, DP1.4)
# Not imported: roles/base.rsc puts the locals in front and the call behind (like lib/capsman.ssid.rsc). As a function,
# so that the file passes :parse on its own ($cfmRelease).
#  st  "normal" | "alt" | "toggle"   nm  name from portSwitch (a-z0-9)   p  port   br  bridge
#  sf  state file <cfm>/port-<name>.txt   hw  bridge ports know "hw" (switch chip)
#  c   {"normal"={...};"alt"={...}} per state: pv (PVID), ft (frame-types), ed (edge), bg (bpdu-guard),
#      tg (tagged VIDs, comma list), ut (untagged VID or ""), iso (pure access port of an isolated
#      VLAN, DP3.1), spec (profile for the log)
#  nu  notify.url (empty = no message)   site  name of the site for the message (DP1.4.1)
# Only changes this port: bridge port, its entries in the bridge VLANs (cfm:bv:<VID>) and cfm-iso if needed, then drops
# the link for 3 s (new DHCP address on the device). The next apply takes the state from the file (a release does not
# switch back).
# ============================================================
:local portsw do={
  # Wait for a running apply, otherwise it would set the port back to its old state
  :local w 0
  :while ([:len [/system/script/job/find where script="cfm-agent"]] > 0 and $w < 60) do={ :delay 1s; :set w ($w + 1) }
  :local s $st
  :if ($s = "toggle") do={
    :local cur ""
    :onerror e in={ :set cur [:tostr [/file/get $sf contents]] } do={}
    :set s "alt"
    :if ($cur = "alt") do={ :set s "normal" }
  }
  :local x ($c->$s)
  :local bp [/interface/bridge/port/find where interface=$p and !dynamic]
  :if ([:len $bp] = 0) do={ :log warning ({%XPS001 p=$p%}); :return false }
  # the file first: an apply that starts now takes the new state
  :onerror e in={ /file/set $sf contents=$s } do={ /file/add name=$sf contents=$s }
  # first frames/edge, then the VLAN table, the new PVID last
  /interface/bridge/port/set $bp frame-types=($x->"ft") edge=($x->"ed") bpdu-guard=($x->"bg")
  :local tg ({})
  :foreach v in=[:toarray ($x->"tg")] do={ :set ($tg->[:tostr $v]) 1 }
  :local ut [:tostr ($x->"ut")]
  :local seen ({})
  :foreach bv in=[/interface/bridge/vlan/find where bridge=$br and !dynamic and comment~"^cfm:bv:"] do={
    :local cm [:tostr [/interface/bridge/vlan/get $bv comment]]
    :local vid [:pick $cm 7 [:len $cm]]
    :set ($seen->$vid) 1
    :local ot [/interface/bridge/vlan/get $bv tagged]
    :local ou [/interface/bridge/vlan/get $bv untagged]
    :local nt ({}); :local nu ({})
    :foreach i in=$ot do={ :if ([:tostr $i] != $p) do={ :set nt ($nt , [:tostr $i]) } }
    :foreach i in=$ou do={ :if ([:tostr $i] != $p) do={ :set nu ($nu , [:tostr $i]) } }
    :if ([:typeof ($tg->$vid)] != "nothing") do={ :set nt ($nt , $p) }
    :if ($vid = $ut) do={ :set nu ($nu , $p) }
    :if ([:len $nt] != [:len $ot] or [:len $nu] != [:len $ou]) do={ /interface/bridge/vlan/set $bv tagged=$nt untagged=$nu }
  }
  # VLAN without an entry on this device (only needed on the port): create it, the next apply takes it over
  :foreach vid,m in=$tg do={ :if ([:typeof ($seen->$vid)] = "nothing") do={ /interface/bridge/vlan/add bridge=$br vlan-ids=[:tonum $vid] tagged=$p comment=("cfm:bv:" . $vid) } }
  :if ([:len $ut] > 0 and [:typeof ($seen->$ut)] = "nothing") do={ /interface/bridge/vlan/add bridge=$br vlan-ids=[:tonum $ut] untagged=$p comment=("cfm:bv:" . $ut) }
  :local pv 1
  :if ([:len $ut] > 0) do={ :set pv [:tonum $ut] }
  /interface/bridge/port/set $bp pvid=$pv
  # isolated VLAN (DP3.1): client port into cfm-iso, traffic through the CPU (hw=no); otherwise out again
  :local mi [/interface/list/member/find where list="cfm-iso" and interface=$p and !dynamic]
  :if ($x->"iso") do={
    :if ([:len $mi] = 0 and [:len [/interface/list/find where name="cfm-iso"]] > 0) do={ /interface/list/member/add list="cfm-iso" interface=$p comment=("cfm:ilm:ISO:" . $p) }
    :if ($hw) do={ /interface/bridge/port/set $bp hw=no }
  } else={
    :if ([:len $mi] > 0) do={
      /interface/list/member/remove $mi
      :if ($hw) do={ /interface/bridge/port/set $bp hw=yes }
    }
  }
  # Drop the link for a moment: the device on the port notices the change and gets an address in the new VLAN by DHCP
  # (otherwise it would keep the old one until the lease expires); also visible feedback (port LED, network icon)
  :onerror e in={ /interface/disable [find where name=$p]; :delay 3s; /interface/enable [find where name=$p] } do={}
  :log info ({%XPS002 p=$p nm=$nm s=$s spec=($x->"spec")%})
  # Message to the webhook (DP1.4.1): ev "port", state = new state; HA then queries the switch again
  :if ([:len $nu] > 0) do={
    :local id [/system/identity/get name]
    :local m ({%XPS005 p=$p nm=$nm s=$s%})
    :local t ($site . ": " . $id . " - " . $m)
    :local j ("{\"site\":\"" . $site . "\",\"host\":\"" . $id . "\",\"ev\":\"port\",\"state\":\"" . $s . "\",\"msg\":\"" . $m . "\",\"text\":\"" . $t . "\",\"time\":\"" . [/system/clock/get date] . " " . [/system/clock/get time] . "\",\"level\":\"info\",\"device\":\"" . $id . "\",\"message\":\"" . $t . "\",\"key\":\"port:" . $id . ":" . $nm . "\",\"port\":\"" . $nm . "\",\"interface\":\"" . $p . "\"}")
    :onerror e in={ /tool/fetch url=$nu http-method=post http-header-field="Content-Type: application/json" http-data=$j output=none } do={ :log warning ({%XPS003 p=$p e=$e%}) }
  }
  :return true
}
