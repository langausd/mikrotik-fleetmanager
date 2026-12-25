# ============================================================
# cfm lib/router.limit.rsc – feature module of the role router (DG4.6); router.rsc only loads it with $cfmFeat if a VLAN
# has limit or limitClient. Without it the GC removes queues and queue types.
# Bandwidth limit per VLAN (DR2.7): "limit" for the whole network, "limitClient" per client (download/upload from the
# point of view of the clients). One simple queue per VLAN with the network as the target (all traffic of the network);
# PCQ shares evenly among the clients, with limitClient through queue types of its own with pcq-rate (without comment,
# key = name). RouterOS returns max-limit as upload/download and in its own notation. Fasttrack bypasses the queues:
# cfmCtx->"limNets" (networks with a limit) goes back to the role, whose firewall block excludes them from the fasttrack
# ============================================================
:global cfmVlans; :global cfmCtx
:global cfmEnsure; :global cfmNet; :global cfmLimit
# bit/s in the notation that RouterOS returns (largest unit that divides evenly: 1500000 = "1500k")
:local rateFmt do={
  :local n [:tonum $1]
  :if ($n = 0) do={ :return "0" }
  :foreach de in={{1000000000000;"T"};{1000000000;"G"};{1000000;"M"};{1000;"k"}} do={
    :if ($n % ($de->0) = 0) do={ :return ([:tostr ($n / ($de->0))] . ($de->1)) }
  }
  :return [:tostr $n]
}
:local limNets ({})
:foreach vid,v in=$cfmVlans do={
  :local lt [$cfmLimit ($v->"limit")]
  :local lc [$cfmLimit ($v->"limitClient")]
  :local nn [$cfmNet $vid]
  :if ([:tostr ($v->"l3")] != "no" and [:len ($nn->"net")] > 0 and ([:typeof $lt] = "array" or [:typeof $lc] = "array")) do={
    :local qd "pcq-download-default"
    :local qu "pcq-upload-default"
    :if ([:typeof $lc] = "array") do={
      :set qd ("cfm-pcq" . $vid . "-down")
      :set qu ("cfm-pcq" . $vid . "-up")
      $cfmEnsure m="/queue/type" k=$qd p=({"name"=$qd;"kind"="pcq";"pcq-classifier"="dst-address";"pcq-rate"=($lc->"d")})
      $cfmEnsure m="/queue/type" k=$qu p=({"name"=$qu;"kind"="pcq";"pcq-classifier"="src-address";"pcq-rate"=($lc->"u")})
    }
    :local ml "0/0"
    :if ([:typeof $lt] = "array") do={ :set ml ([$rateFmt ($lt->"u")] . "/" . [$rateFmt ($lt->"d")]) }
    :local qn ("vlan" . $vid)
    $cfmEnsure m="/queue/simple" k=("q:" . $vid) n=({"name"=$qn}) p=({"name"=$qn;"target"=($nn->"net");"max-limit"=$ml;"queue"=($qu . "/" . $qd)}) x=($v->"name")
    :set ($limNets->[:len $limNets]) ($nn->"net")
  }
}
:set ($cfmCtx->"limNets") $limNets
