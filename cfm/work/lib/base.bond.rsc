# ============================================================
# cfm lib/base.bond.rsc – feature module of the role base (DG4.6): bonds (DP2.1) and MLAG (DP2.2). base only loads it
# with $cfmFeat if there are bonds in the host file or the device is a node of a pair in mlag.rsc. base itself removes
# bonds that should no longer exist beforehand (also without the module); MLAG on the bridge is set by base at the end.
#  Host file bonds={"bond1"={"slaves"="sfp1,sfp2";"mode"="802.3ad"|"active-backup";"hash"=…;"primary"=…}}, the profile
#  is under ports as for every port ("bond1"="trunk"). If the device is a node of a pair in mlag.rsc, the peer bond
#  peer-<pair> (all VLANs tagged) and the MLAG bonds (mlag-id, profile from mlag.rsc) are added. The slaves leave the
#  bridge: otherwise they would be in use below at the ports.
# From the role: cfmCtx->"ml" = MLAG pair of this device ($cfmMlagOf); back: cfmCtx->"slv" = {slave=bond},
# cfmCtx->"bspec" = {bond=port profile} of the MLAG bonds
# ============================================================
:global cfmHost; :global cfmCtx; :global cfmIdx; :global cfmDry
:global cfmEnsure; :global cfmSet; :global cfmLog; :global cfmIds; :global cfmRun
:local ml ($cfmCtx->"ml")
:local bonds ({})
:local bspec ({})
:foreach bn,b in=($cfmHost->"bonds") do={
  :local md [:tostr ($b->"mode")]
  :if ([:len $md] = 0) do={ :set md "802.3ad" }
  :local hs [:tostr ($b->"hash")]
  :if ([:len $hs] = 0) do={ :set hs "layer-2-and-3" }
  :local bp ({"name"=$bn;"slaves"=[:toarray ($b->"slaves")];"mode"=$md;"lacp-rate"="1sec";"transmit-hash-policy"=$hs})
  :if ([:len [:tostr ($b->"primary")]] > 0) do={ :set ($bp->"primary") [:tostr ($b->"primary")] }
  :set ($bonds->$bn) $bp
}
:if ([:len $ml] > 0) do={
  :set ($bonds->($ml->"peer")) ({"name"=($ml->"peer");"slaves"=[:toarray ($ml->"peerSlaves")];"mode"="802.3ad";"lacp-rate"="1sec";"transmit-hash-policy"="layer-2-and-3"})
  :set ($bspec->($ml->"peer")) "*mlag-peer"
  :foreach bn,b in=($ml->"bonds") do={
    :set ($bonds->$bn) ({"name"=$bn;"slaves"=[:toarray ($b->"slaves")];"mode"="802.3ad";"lacp-rate"="1sec";"transmit-hash-policy"="layer-2-and-3";"mlag-id"=($b->"id")})
    :set ($bspec->$bn) ($b->"profile")
  }
}
:local slv ({})
:foreach bn,b in=$bonds do={ :foreach x in=($b->"slaves") do={ :set ($slv->[:tostr $x]) $bn } }
:foreach x,bn in=$slv do={
  :foreach pid in=[/interface/bridge/port/find where interface=$x and !dynamic] do={
    :if ($cfmDry != true) do={ /interface/bridge/port/remove $pid }
    $cfmLog ({%XBD001 x=$x bn=$bn%})
  }
  :set ($cfmIdx->"/interface/bridge/port"->("bp:" . $x))
  :if ([:len [/interface/ethernet/find where name=$x]] > 0) do={ $cfmSet m="/interface/ethernet" n=({"name"=$x}) p=({"disabled"="no"}) }
}
:foreach bn,b in=$bonds do={ $cfmEnsure m="/interface/bonding" k=("bond:" . $bn) n=({"name"=$bn}) p=$b }
# MLAG does not get along with L3 hardware offloading (MikroTik docs): off, as in the role router (DR1.2)
:if ([:len $ml] > 0) do={
  :local sws ({})
  :onerror e in={ :set sws [$cfmIds "/interface/ethernet/switch" N=({})] } do={ :set sws ({}) }
  :foreach sw in=$sws do={
    :local sc [$cfmRun "/interface/ethernet/switch/get" I=$sw]
    :if ([:typeof ($sc->"l3-hw-offloading")] != "nothing") do={ $cfmSet m="/interface/ethernet/switch" n=({"name"=($sc->"name")}) p=({"l3-hw-offloading"="no"}) }
  }
}
:set ($cfmCtx->"slv") $slv
:set ($cfmCtx->"bspec") $bspec
