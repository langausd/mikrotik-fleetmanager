# ============================================================
# cfm lib/mgr-sniff.rsc – Manager-Funktionen: Mitschnitt einzelner Geräte (MACs) auf einem Router
#   $cfmSniff host=<n> mac=<MAC[,MAC…]>|lease=<Name[,Name…]> [duration=2h] [max=20] [iface=<Interface>] [mirror=<Port>]
#                                   startet /tool/sniffer auf <n> (Rolle router oder manager: dort läuft der
#                                   Verkehr der Clients ins Internet durch), nur Pakete dieser MACs, in eine Datei
#                                   auf dem Gerät (max MB); nach duration stoppt das Gerät selbst
#                                   mirror=<Port>: Verkehr dieses Ports zusätzlich per Switch-Chip zur CPU spiegeln
#                                   (TODO 75) - sonst fehlt, was der Chip am Router vorbei vermittelt (Gerät brückt
#                                   nur, Router ist z.B. die Fritz!Box); am Ende zurückgebaut
#   $cfmSniff host=<n> stop=yes     vorzeitig beenden
#   $cfmSniff                       laufende und abgeholte Mitschnitte
#   $cfmSniffTick                   (Manager-Tick) holt beendete Mitschnitte nach cfm/sniff/<n>-<Zeit>.pcap
#   Auswerten am Rechner: tools/pcap-targets.py (Internet-Ziele je Gerät, Vorschlag für allow).
#   (Übersicht aller Befehle: lib/mgr-core.rsc)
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
  # MACs direkt oder über die Namen in leases.rsc (alle VLANs)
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
  # Platz: auf dem Gerät für die Datei, auf dem Manager für die Abholung (je mit 5 MB Rest)
  # Läuft der Mitschnitt auf dem Manager selbst (Router und Manager in einem, z.B. CRS), schreibt er gleich nach
  # sniff/ - Abholen hieße die Datei auf demselben Speicher verdoppeln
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
  # Datei unter cfm/ auf dem Gerät: von dort holt der Manager sie per SFTP. Auf Geräten mit flash/ ist das der RAM (auf 16 MB
  # Flash passte kein Mitschnitt), dann zählt der freie Arbeitsspeicher, mit 64 MB Reserve
  :local c (":local o \"cfm\"; :local fr (([/system/resource/get free-hdd-space] / 1048576) - 5); :onerror e in={ :if ([/file/get flash type] ~ \"^(directory|disk)\\\$\") do={ :set fr (([/system/resource/get free-memory] / 1048576) - 64) } } do={}; ")
  :if ($self) do={ :set c (":local o \"" . $b . "/sniff\"; :local fr (([/system/resource/get free-hdd-space] / 1048576) - 5); ") }
  :set c ($c . ":if (\$fr < " . $mx . ") do={ :put \"ERR kein Platz\" } else={ ")
  :set c ($c . "/tool/sniffer/stop; :onerror e in={ /file/remove [find where name=(\$o . \"/" . $fn . "\")] } do={}; ")
  :set c ($c . "/tool/sniffer/set filter-mac-address=" . $ml . " filter-interface=" . $fi . " file-name=(\$o . \"/" . $fn . "\") file-limit=" . ($mx * 1024) . " memory-limit=1024 streaming-enabled=no only-headers=no filter-stream=no; ")
  :set c ($c . "/system/scheduler/remove [find where name=\"cfm-sniff-stop\"]; ")
  :set c ($c . "/system/scheduler/add name=\"cfm-sniff-stop\" interval=" . $du . "s comment=\"cfm-sys:sniff\" on-event=\"/tool/sniffer/stop; /system/scheduler/remove [find where name=\\\"cfm-sniff-stop\\\"]\"; ")
  :set c ($c . "/tool/sniffer/start; :put (\"OK \" . \$o) }")
  # Spiegeln zur CPU (TODO 75, auf Hardware ungetestet): zwei Varianten je nach Switch-Chip - CRS3xx/5xx ab 7.15
  # je Port (mirror-ingress/-egress, Ziel switch1-cpu mit mirror-target), ältere Chips (QCA/Atheros, MT7621) am
  # Switch (mirror-source, mirror-target=cpu). Fehlt das Menü oder die Eigenschaft, scheitert der Befehl schon beim
  # Einlesen - deshalb nacheinander probieren. Vorher belegte Spiegel nicht anfassen (Handeinstellung)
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

# Manager-Tick: beendete Mitschnitte abholen (eine Minute Nachlauf, damit der Sniffer die Datei geschrieben hat),
# auf dem Gerät löschen. Nicht erreichbar: beim nächsten Tick wieder, nach einem Tag aufgeben.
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
        # auf dem Manager selbst: Datei liegt schon unter sniff/, nur stoppen (und den Spiegel zurückbauen)
        /tool/sniffer/stop
        /system/scheduler/remove [find where name="cfm-sniff-stop"]
        :if ([:len [:tostr ($j->"um")]] > 0) do={ $cfmExec ip=$ip cmd=[:tostr ($j->"um")] }
        :log info ({%SNF035 h=$h od=$od fn=[:tostr ($j->"fn")]%})
        :set n ($n + 1)
        :set ($fertig->[:len $fertig]) $h
      } else={
      :if ([:len $ip] > 0) do={
        # Sniffer sicher stoppen (er schreibt die Datei dabei zu Ende), dann abholen und dort löschen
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
