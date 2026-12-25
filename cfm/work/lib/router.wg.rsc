# ============================================================
# cfm lib/router.wg.rsc – feature module of the role router (DG4.6); router.rsc only loads it with $cfmFeat if there are
# peers in wireguard.rsc. Without peers the GC removes interface, peers, address, route and list entries.
# WireGuard remote access (DR4.1): a subnet of its own that does not overlap (wireguard.rsc "net") - otherwise RouterOS
# does not create a route for "allowed-address" if it is within a subnet already connected (e.g. management), and
# without a subnet of its own proxy ARP would be needed as well. Peers count as zone mgmt nevertheless (full management
# rights) through the interface list, independent of the subnet. Private key: all routers the same one from the vault
# (DR4.2, secret push); on creation RouterOS first creates one of its own, and if it differs from the manifest
# ("wgpub"), the role requests the secret push. Get the public key: /interface/wireguard/print. Empty list of peers =
# the interface stays off.
# From the role: cfmCtx->"wgV" = VLAN of the WAN with VRRP (empty = single router), cfmCtx->"mv" = management VLAN
# ============================================================
:global cfmWg; :global cfmMf; :global cfmCtx; :global cfmDry
:global cfmEnsure; :global cfmNet; :global cfmLog
:local wgIf "wg-admin"
:local wgV [:tostr ($cfmCtx->"wgV")]
:local mv [:tostr ($cfmCtx->"mv")]
:local wnet [:tostr ($cfmWg->"net")]
:local wslash [:find $wnet "/"]
:local wbase [:toip [:pick $wnet 0 $wslash]]
:local wpfx [:pick $wnet ($wslash + 1) [:len $wnet]]
# with VRRP only on on the master of the WAN VLAN (like DHCP; afterwards on-master/on-backup switch it)
:local wgDis "no"
:if ([:len $wgV] > 0) do={
  :set wgDis "yes"
  :local vi [/interface/vrrp/find where name=("vrrp" . $wgV)]
  :if ([:len $vi] > 0) do={ :if ([:tostr [/interface/vrrp/get [:pick $vi 0] running]] = "true") do={ :set wgDis "no" } }
}
$cfmEnsure m="/interface/wireguard" k="wg:admin" n=({"name"=$wgIf}) p=({"name"=$wgIf;"listen-port"=[:tonum ($cfmWg->"listenPort")];"disabled"=$wgDis})
:local wpub [:tostr ($cfmMf->"wgpub")]
:if ([:len $wpub] > 0) do={
  :local cur ""
  :onerror e in={ :set cur [:tostr [/interface/wireguard/get [find where name=$wgIf] public-key]] } do={}
  :if ($cur != $wpub) do={
    :if ($cfmDry != true) do={ :onerror e in={ /ppp/secret/set [find where name="cfm:key"] comment="cfm-sys:key sv=0" } do={} }
    $cfmLog {%XWG001%}
  }
}
# Backups: answers to the WG network through the management VIP to the master, which holds the tunnel
:if ([:len $wgV] > 0) do={
  :local wrd "no"
  :if ($wgDis = "no") do={ :set wrd "yes" }
  $cfmEnsure m="/ip/route" k="rt:wg" p=({"dst-address"=$wnet;"gateway"=[:tostr ([$cfmNet $mv]->"gw")];"disabled"=$wrd})
}
$cfmEnsure m="/interface/list/member" k="ilm:wg-mgmt" n=({"list"="Z-mgmt";"interface"=$wgIf}) p=({"list"="Z-mgmt";"interface"=$wgIf})
# Own address on wg-admin: the connected route for the whole WG subnet results from it by itself (no proxy ARP, no route
# per peer needed).
$cfmEnsure m="/ip/address" k="ip:wg" n=({"interface"=$wgIf}) p=({"address"=([:tostr ($wbase + 1)] . "/" . $wpfx);"interface"=$wgIf})
# WG subnet to cfm-mgmt: otherwise peers reach other devices (by zone) but not the own services of the router
# (SSH/Winbox) - those go by cfm-mgmt, not by the zone list.
$cfmEnsure m="/ip/firewall/address-list" k="al:mgmt:wg" p=({"list"="cfm-mgmt";"address"=$wnet})
:foreach pname,pd in=($cfmWg->"peers") do={
  :local pk [:tostr ($pd->"pubkey")]
  :if ([:len $pk] > 0) do={
    :local paddr ([:tostr ($wbase + [:tonum ($pd->"addr")])] . "/32")
    $cfmEnsure m="/interface/wireguard/peers" k=("wgp:" . $pname) n=({"interface"=$wgIf;"public-key"=$pk}) p=({"interface"=$wgIf;"public-key"=$pk;"allowed-address"=$paddr})
  }
}
