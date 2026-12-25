# ============================================================
# cfm lib/mgr-sniff.rsc – manager functions: capture of single devices (MACs) on a router
#   $cfmSniff host=<n> mac=<MAC[,MAC…]>|lease=<name[,name…]> [duration=2h] [max=20] [iface=<interface>] [mirror=<port>]
#                                   starts /tool/sniffer on <n> (role router or manager: the traffic of the
#                                   clients to the internet passes there), only packets of these MACs, into a file
#                                   on the device (max MB); after duration the device stops by itself
#                                   mirror=<port>: additionally mirror the traffic of this port to the CPU with the
#                                   switch chip (TODO 75) - otherwise whatever the chip forwards past the router is
#                                   missing (device only bridges, router is e.g. the Fritz!Box); undone at the end
#   $cfmSniff host=<n> stop=yes     end early
#   $cfmSniff                       running and collected captures
#   $cfmSniffTick                   (manager tick) collects finished captures to cfm/sniff/<n>-<time>.pcap
#   Evaluate on the computer: tools/pcap-targets.py (internet targets per device, proposal for allow).
#   (overview of all commands: lib/mgr-core.rsc)
# ============================================================

:global cfmSniff do={
  :global cfmInvLoad; :global cfmExec; :global cfmMB; :global cfmJson; :global cfmWrite; :global cfmNow
  :global cfmLoadData; :global cfmLeases; :global cfmHostName
  :local hn [$cfmHostName $host]; :local host $hn
  :local b [$cfmMB]
  :local jf ($b . "/meta/sniff.dat")
  :local jobs [$cfmJson $jf]
  :if ([:len $host] = 0) do={
    :put {%SNF001%}
    :foreach n,j in=$jobs do={ :put ({%SNF032 n=$n bis=[:tostr ($j->"bis")] mac=[:tostr ($j->"mac")]%}) }
    :foreach f in=[/file/find where name~("^" . $b . "/sniff/.*\\.pcap\$")] do={ :put ({%SNF002 name=[/file/get $f name] size=[/file/get $f size]%}) }
    :return ""
  }
  :local inv [$cfmInvLoad]
  :local d ($inv->$host)
  :if ([:typeof $d] != "array") do={ :error ({%SNF003 host=$host%}) }
  :if (!(("," . [:tostr ($d->"role")] . ",") ~ ",(router|manager),")) do={ :error ({%SNF004 host=$host%}) }
  :local ip [:tostr ($d->"ip")]
  :if ($stop = "yes") do={
    :local um ""
    :if ([:typeof ($jobs->$host)] = "array") do={ :set um [:tostr ($jobs->$host->"um")] }
    :local r [$cfmExec ip=$ip cmd=("/tool/sniffer/stop; /system/scheduler/remove [find where name=\"cfm-sniff-stop\"]; " . $um . "; :put ok")]
    :if (!(($r->"output") ~ "ok")) do={ :error ({%SNF005 host=$host output=[:pick ($r->"output") 0 120]%}) }
    :if ([:typeof ($jobs->$host)] = "array") do={ :set ($jobs->$host->"bis") [$cfmNow]; $cfmWrite $jf [:serialize to=json $jobs] }
    :put ({%SNF006 host=$host%})
    :return ""
  }
  # MACs directly or through the names in leases.rsc (all VLANs)
  :local macs ({})
  :foreach m in=[:toarray $mac] do={ :if ([:len [:tostr $m]] > 0) do={ :set ($macs->[:len $macs]) [:tostr $m] } }
  :if ([:len $lease] > 0) do={
    $cfmLoadData
    :foreach nm in=[:toarray $lease] do={
      :local hit ""
      :foreach vid,ls in=$cfmLeases do={ :if ([:len [:tostr ($ls->[:tostr $nm]->"mac")]] > 0) do={ :set hit [:tostr ($ls->[:tostr $nm]->"mac")] } }
      :if ([:len $hit] = 0) do={ :error ({%SNF007 nm=$nm%}) }
      :set ($macs->[:len $macs]) $hit
    }
  }
  :if ([:len $macs] = 0) do={ :error {%SNF008%} }
  :if ([:len $macs] > 16) do={ :error {%SNF009%} }
  :foreach m in=$macs do={ :if (!($m ~ "^[0-9A-Fa-f]{2}(:[0-9A-Fa-f]{2}){5}\$")) do={ :error ({%SNF010 m=$m%}) } }
  :local du 7200
  :if ([:len $duration] > 0) do={ :set du ([:tonsec [:totime $duration]] / 1000000000) }
  :if ($du < 10) do={ :error ({%SNF011 duration=$duration%}) }
  :local mx 20
  :if ([:len $max] > 0) do={ :set mx [:tonum $max] }
  :if ([:typeof $mx] != "num" or $mx < 1) do={ :error {%SNF012%} }
  # Space: on the device for the file, on the manager for collecting it (5 MB left each). If the capture runs on the
  # manager itself (router and manager in one, e.g. CRS), it writes directly to sniff/ - collecting it would mean
  # doubling the file on the same storage
  :local self ([:len [/ip/address/find where address~("^" . $ip . "/")]] > 0)
  :if (!$self and ([/system/resource/get free-hdd-space] / 1048576) < ($mx + 5)) do={ :error ({%SNF013 mx=($mx + 5)%}) }
  :local fn "sniff.pcap"
  :if ($self) do={
    :onerror e in={ :if ([:len [/file/find where name=($b . "/sniff")]] = 0) do={ /file/add name=($b . "/sniff") type=directory } } do={}
    :local ts [:pick [:tostr [/system/clock/get date]] 0 10]
    :local tm [:tostr [/system/clock/get time]]
    :set fn ($host . "-" . $ts . "-" . [:pick $tm 0 2] . [:pick $tm 3 5] . ".pcap")
  }
  :local ml ""
  :foreach m in=$macs do={ :set ml ($ml . "," . $m) }
  :set ml [:pick $ml 1 [:len $ml]]
  :local fi "all"
  :if ([:len $iface] > 0) do={ :set fi $iface }
  # File below cfm/ on the device: the manager fetches it from there over SFTP. On devices with flash/ that is RAM (no
  # capture would fit on 16 MB of flash), then the free memory counts, with 64 MB in reserve
  :local c (":local o \"cfm\"; :local fr (([/system/resource/get free-hdd-space] / 1048576) - 5); :onerror e in={ :if ([/file/get flash type] ~ \"^(directory|disk)\\\$\") do={ :set fr (([/system/resource/get free-memory] / 1048576) - 64) } } do={}; ")
  :if ($self) do={ :set c (":local o \"" . $b . "/sniff\"; :local fr (([/system/resource/get free-hdd-space] / 1048576) - 5); ") }
  :set c ($c . ":if (\$fr < " . $mx . ") do={ :put \"ERR kein Platz\" } else={ ")
  :set c ($c . "/tool/sniffer/stop; :onerror e in={ /file/remove [find where name=(\$o . \"/" . $fn . "\")] } do={}; ")
  :set c ($c . "/tool/sniffer/set filter-mac-address=" . $ml . " filter-interface=" . $fi . " file-name=(\$o . \"/" . $fn . "\") file-limit=" . ($mx * 1024) . " memory-limit=1024 streaming-enabled=no only-headers=no filter-stream=no; ")
  :set c ($c . "/system/scheduler/remove [find where name=\"cfm-sniff-stop\"]; ")
  :set c ($c . "/system/scheduler/add name=\"cfm-sniff-stop\" interval=" . $du . "s comment=\"cfm-sys:sniff\" on-event=\"/tool/sniffer/stop; /system/scheduler/remove [find where name=\\\"cfm-sniff-stop\\\"]\"; ")
  :set c ($c . "/tool/sniffer/start; :put (\"OK \" . \$o) }")
  # Mirroring to the CPU (TODO 75, not tested on hardware): two variants depending on the switch chip - CRS3xx/5xx from
  # 7.15 on per port (mirror-ingress/-egress, target switch1-cpu with mirror-target), older chips (QCA/Atheros, MT7621)
  # on the switch (mirror-source, mirror-target=cpu). If the menu or the property is missing, the command already fails
  # when it is read in - so try them one after the other. Do not touch mirrors already in use (manual setting)
  :local um ""
  :if ([:len $mirror] > 0) do={
    :local mp [:tostr $mirror]
    :if (!($mp ~ "^[A-Za-z0-9._-]+\$")) do={ :error ({%SNF016 mp=$mp%}) }
    :local v ({
      {"set"=("/interface ethernet switch port set [find where name=\"" . $mp . "\"] mirror-ingress=yes mirror-egress=yes; /interface ethernet switch port set [find where name~\"cpu\"] mirror-target=yes");
       "chk"=(":if ([:len [/interface ethernet switch port find where name=\"" . $mp . "\"]] = 0) do={ :error kein-port }; :if ([:len [/interface ethernet switch port find where mirror-target=yes or mirror-ingress=yes or mirror-egress=yes]] > 0) do={ :error belegt }");
       "um"=("/interface ethernet switch port set [find where name=\"" . $mp . "\"] mirror-ingress=no mirror-egress=no; /interface ethernet switch port set [find where name~\"cpu\"] mirror-target=no")};
      {"set"=("/interface ethernet switch set [find] mirror-source=" . $mp . " mirror-target=cpu");
       "chk"=(":if ([:tostr [/interface ethernet switch get [:pick [find] 0] mirror-source]] != \"none\") do={ :error belegt }");
       "um"="/interface ethernet switch set [find] mirror-source=none mirror-target=none"}
    })
    :local why ""
    :foreach x in=$v do={
      :if ([:len $um] = 0) do={
        :local r [$cfmExec ip=$ip cmd=(($x->"chk") . "; " . ($x->"set") . "; :put MIRROK")]
        :local o [:tostr ($r->"output")]
        :if ($o ~ "MIRROK") do={ :set um ($x->"um") } else={ :set why ($why . " | " . [:pick $o 0 80]) }
        :if ($o ~ "belegt") do={ :error ({%SNF020 host=$host%}) }
      }
    }
    :if ([:len $um] = 0) do={ :error ({%SNF021 mp=$mp host=$host why=$why%}) }
    :log info ({%SNF022 host=$host mp=$mp%})
  }
  :local r [$cfmExec ip=$ip cmd=$c]
  :local out [:tostr ($r->"output")]
  :if (!($out ~ "OK ")) do={
    :if ([:len $um] > 0) do={ $cfmExec ip=$ip cmd=$um }
    :error ({%SNF023 host=$host out=[:pick $out 0 160]%})
  }
  :local p [:find $out "OK "]
  :local od [:pick $out ($p + 3) [:len $out]]
  :foreach t in={"\r";"\n"} do={ :local q [:find $od $t]; :if ([:typeof $q] = "num") do={ :set od [:pick $od 0 $q] } }
  :set ($jobs->$host) ({"bis"=([$cfmNow] + $du);"mac"=$ml;"dir"=$od;"max"=$mx;"self"=$self;"fn"=$fn;"um"=$um})
  $cfmWrite $jf [:serialize to=json $jobs]
  :log info ({%SNF024 host=$host ml=$ml du=($du / 60) mx=$mx%})
  :put ({%SNF034 host=$host min=($du / 60) ml=$ml mx=$mx b=$b%})
  :return ""
}

# Manager tick: collect finished captures (one minute later, so that the sniffer has written the file), delete them on
# the device. Not reachable: again with the next tick, give up after a day.
:global cfmSniffTick do={
  :global cfmInvLoad; :global cfmExec; :global cfmMB; :global cfmJson; :global cfmWrite; :global cfmNow
  :local b [$cfmMB]
  :local jf ($b . "/meta/sniff.dat")
  :if ([:len [/file/find where name=$jf]] = 0) do={ :return 0 }
  :local jobs [$cfmJson $jf]
  :local now [$cfmNow]
  :local inv [$cfmInvLoad]
  :local n 0
  :local fertig ({})
  :onerror e in={ :if ([:len [/file/find where name=($b . "/sniff")]] = 0) do={ /file/add name=($b . "/sniff") type=directory } } do={}
  :foreach h,j in=$jobs do={
    :if ($now > ([:tonum ($j->"bis")] + 60)) do={
      :local ip [:tostr ($inv->$h->"ip")]
      :local od [:tostr ($j->"dir")]
      :if ([:len $od] = 0) do={ :set od "cfm" }
      :local ts [:pick [:tostr [/system/clock/get date]] 0 10]
      :local tm [:tostr [/system/clock/get time]]
      :local dst ($b . "/sniff/" . $h . "-" . $ts . "-" . [:pick $tm 0 2] . [:pick $tm 3 5] . ".pcap")
      :local ok false
      :if (($j->"self") = true) do={
        # on the manager itself: the file is already below sniff/, only stop (and undo the mirror)
        /tool/sniffer/stop
        /system/scheduler/remove [find where name="cfm-sniff-stop"]
        :if ([:len [:tostr ($j->"um")]] > 0) do={ $cfmExec ip=$ip cmd=[:tostr ($j->"um")] }
        :log info ({%SNF035 h=$h od=$od fn=[:tostr ($j->"fn")]%})
        :set n ($n + 1)
        :set ($fertig->[:len $fertig]) $h
      } else={
      :if ([:len $ip] > 0) do={
        # Stop the sniffer safely (it finishes writing the file then), then collect it and delete it there
        $cfmExec ip=$ip cmd=("/tool/sniffer/stop; /system/scheduler/remove [find where name=\"cfm-sniff-stop\"]; " . [:tostr ($j->"um")])
        :onerror e in={ /tool/fetch url=("sftp://" . $ip . "/" . $od . "/sniff.pcap") user="cfm" dst-path=$dst as-value; :set ok true } do={ :log warning ({%SNF030 h=$h e=$e%}) }
      }
      :if ($ok) do={
        $cfmExec ip=$ip cmd=(":onerror e in={ /file/remove [find where name=\"" . $od . "/sniff.pcap\"] } do={}")
        :log info ({%SNF031 h=$h dst=$dst%})
        :set n ($n + 1)
      }
      :if ($ok or $now > ([:tonum ($j->"bis")] + 86400)) do={ :set ($fertig->[:len $fertig]) $h }
      }
    }
  }
  :foreach h in=$fertig do={ :set ($jobs->$h) }
  :if ([:len $fertig] > 0) do={
    :if ([:len $jobs] = 0) do={ /file/remove [find where name=$jf] } else={ $cfmWrite $jf [:serialize to=json $jobs] }
  }
  :return $n
}
