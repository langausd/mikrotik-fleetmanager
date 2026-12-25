# ============================================================
# Role switch – base already takes care of ports/VLANs. Only switch specifics here (deliberately slim).
#  Host file parameters: igmp="yes"   IGMP snooping
#                        dhcpSnoop="yes"  DHCP snooping; trunks (tagged, without a PVID) = trusted
# ============================================================
:global cfmHost; :global cfmSet; :global cfmProfile

:local igmp [:tostr ($cfmHost->"igmp")]
:if ([:len $igmp] = 0) do={ :set igmp "no" }
:local snoop [:tostr ($cfmHost->"dhcpSnoop")]
:if ([:len $snoop] = 0) do={ :set snoop "no" }
$cfmSet m="/interface/bridge" n=({"name"="bridge"}) p=({"igmp-snooping"=$igmp;"dhcp-snooping"=$snoop})

# Ports including bonds and MLAG peer from the role base (cfmPortMap, DP2.1/DP2.2)
:global cfmPortMap
:if ($snoop = "yes" and [:typeof $cfmPortMap] = "array") do={
  :foreach p,spec in=$cfmPortMap do={
    :local pr ({"bridge"=true;"untag"=""})
    :if ($spec != "*mlag-peer") do={ :set pr [$cfmProfile $spec] }
    :if ($pr->"bridge") do={
      :local tr "no"
      :if ([:len ($pr->"untag")] = 0) do={ :set tr "yes" }
      $cfmSet m="/interface/bridge/port" n=({"interface"=$p}) p=({"trusted"=$tr})
    }
  }
}
