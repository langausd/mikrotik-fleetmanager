# ============================================================
# cfm lib/base.iso.rsc – feature module of the role base (DG4.6): filters of the isolated VLANs (DP3.1, isolate="yes" in
# vlans.rsc). base only loads it with $cfmFeat if there is an isolated VLAN and only where there can be client ports
# (pure access ports of such a VLAN, roles ap, capsman, manager); without it the block stays empty.
# Clients only reach the gateway (routers in the VLAN, everything outside their own network), broadcast and the
# exceptions from isolateAllow. From the role: cfmCtx->"iso" = {VID=1} of the isolated VLANs
# ============================================================
:global cfmVlans; :global cfmLeases; :global cfmMf; :global cfmCtx
:global cfmNet; :global cfmMacUp; :global cfmLog; :global cfmBlock
:local iso ($cfmCtx->"iso")
:local fl ({})
:local am ({})
:local ipr ({})
:foreach vid,x in=$iso do={
  :local nn [$cfmNet $vid]
  :local net [:tostr ($nn->"net")]
  :if ([:len $net] > 0) do={
    # Routers in the VLAN: VIP or gateway .gw and the real addresses .250+routerId (DR1.1)
    :local rips ({})
    :set ($rips->[:tostr ($nn->"gw")]) 1
    :for r from=1 to=4 do={ :set ($rips->[:tostr (($nn->"addr") + 250 + $r)]) 1 }
    :set ($ipr->[:len $ipr]) ({"chain"="forward";"in-interface-list"="cfm-iso";"mac-protocol"="ip";"src-address"=$net;"dst-address"=("!" . $net);"action"="accept"})
    :foreach ip,y in=$rips do={
      :set ($ipr->[:len $ipr]) ({"chain"="forward";"in-interface-list"="cfm-iso";"mac-protocol"="ip";"src-address"=$net;"dst-address"=($ip . "/32");"action"="accept"})
      :set ($ipr->[:len $ipr]) ({"chain"="forward";"in-interface-list"="cfm-iso";"mac-protocol"="arp";"arp-src-address"=$net;"arp-dst-address"=($ip . "/32");"action"="accept"})
    }
  }
  :foreach a in=[:toarray ($cfmVlans->$vid->"isolateAllow")] do={
    :local mac [:tostr $a]
    :if (!([:len $mac] = 17 and $mac ~ "^[0-9A-Fa-f][0-9A-Fa-f](:[0-9A-Fa-f][0-9A-Fa-f])+\$")) do={ :set mac [:tostr ($cfmLeases->$vid->$a->"mac")] }
    :if ([:len $mac] > 0) do={ :set ($am->[$cfmMacUp $mac]) 1 } else={ $cfmLog ({%XIS001 a=$a vid=$vid%}) }
  }
}
:set ($fl->[:len $fl]) ({"chain"="forward";"in-interface-list"="cfm-iso";"dst-mac-address"="FF:FF:FF:FF:FF:FF/FF:FF:FF:FF:FF:FF";"action"="accept"})
:foreach mac,y in=$am do={
  :set ($fl->[:len $fl]) ({"chain"="forward";"in-interface-list"="cfm-iso";"dst-mac-address"=($mac . "/FF:FF:FF:FF:FF:FF");"action"="accept"})
  :set ($fl->[:len $fl]) ({"chain"="forward";"in-interface-list"="cfm-iso";"src-mac-address"=($mac . "/FF:FF:FF:FF:FF:FF");"action"="accept"})
}
# Multicast before the IP rules: a multicast address is outside the own network
:set ($fl->[:len $fl]) ({"chain"="forward";"in-interface-list"="cfm-iso";"dst-mac-address"="01:00:00:00:00:00/01:00:00:00:00:00";"action"="drop"})
# Gateway: VRRP MAC and the MACs of the routers from the manifest. Depending on the device the bridge filter sees a
# frame that arrived untagged as ip or as vlan (lab: virtio ip, e1000 vlan) - IP matchers do not work then, MAC matchers
# always do. The IP rules after this are only an addition.
:set ($fl->[:len $fl]) ({"chain"="forward";"in-interface-list"="cfm-iso";"dst-mac-address"="00:00:5E:00:01:00/FF:FF:FF:FF:FF:00";"action"="accept"})
:foreach mac in=($cfmMf->"rmac") do={ :set ($fl->[:len $fl]) ({"chain"="forward";"in-interface-list"="cfm-iso";"dst-mac-address"=([$cfmMacUp $mac] . "/FF:FF:FF:FF:FF:FF");"action"="accept"}) }
:if ([:len ($cfmMf->"rmac")] = 0) do={ $cfmLog {%XIS002%} }
:foreach r in=$ipr do={ :set ($fl->[:len $fl]) $r }
:set ($fl->[:len $fl]) ({"chain"="forward";"in-interface-list"="cfm-iso";"action"="drop"})
$cfmBlock m="/interface/bridge/filter" k="iso" l=$fl
