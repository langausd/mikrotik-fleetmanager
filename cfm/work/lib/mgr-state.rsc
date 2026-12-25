# ============================================================
# cfm lib/mgr-state.rsc – manager functions: push devices, fetch and show their status, audit
#   $cfmPush [host=<n>|ring=<r>] [force=yes], $cfmStatus [color=no], $cfmCollect [host=<n>],
#   $cfmAudit host=<n> [op=report|mark|purge] [sel=…]
#   The status itself is in $cfmSt/$cfmStPut (lib/mgr-core.rsc). Overview of all commands: there as well
# ============================================================

# ---------- Push-Trigger ----------
:global cfmPush do={
  :global cfmInvLoad; :global cfmExec; :global cfmEnrolled; :global cfmCapsmen; :global cfmNow; :global cfmFollowAdd; :global cfmHostName
  :global cfmStColT
  :local hn [$cfmHostName $host]; :local host $hn
  :if ([:typeof $cfmStColT] != "array") do={ :set cfmStColT ({}) }
  :local c ":execute \"/system script run cfm-agent\""
  :if ($force = "yes") do={ :set c ":execute \":global cfmArg \\\"force\\\"; /system script run cfm-agent\"" }
  # never push devices that are not adopted: there may be a foreign device at the planned address
  :local skip ""
  :local inv [$cfmInvLoad]
  :local cms ({})
  :foreach cm in=[$cfmCapsmen $inv] do={ :set ($cms->($cm->"n")) 1 }
  :local fq ({})
  :foreach name,d in=$inv do={
    :if (([:len $host] = 0 or $host = $name) and ([:len [:tostr $ring]] = 0 or [:tostr $ring] = [:tostr ($d->"ring")])) do={
      :if ([$cfmEnrolled $d]) do={
        :local t [$cfmNow]
        :local r [$cfmExec ip=($d->"ip") cmd=$c]
        :if (($r->"exit-code") = 0) do={
          :put ("Push -> " . $name)
          # $cfmStatus may fetch the new state itself again right away (reset the lock per device)
          :set ($cfmStColT->$name) 0
          # CAPsMAN: check after the apply whether it needs secrets ($cfmFollow)
          :if ([:typeof ($cms->$name)] != "nothing") do={ :set ($fq->$name) $t }
        } else={ :put ({%MGR065 name=$name o=($r->"output")%}) }
      } else={ :set skip ($skip . " " . $name) }
    }
  }
  :if ([:len $skip] > 0) do={ :put ({%MGR025 skip=$skip%}) }
  :if ([:len $fq] > 0) do={ $cfmFollowAdd $fq }
}

# ---------- Status ----------
:global cfmStatus do={
  :global cfmSt
  :global cfmInvLoad; :global cfmRings; :global cfmJson; :global cfmMB; :global cfmPad; :global cfmNow
  :global cfmEnrolled; :global cfmCollect; :global cfmStColT
  :local b [$cfmMB]
  :local rg [$cfmRings]
  :local vj [$cfmJson ($b . "/meta/vault.dat")]
  :local now [$cfmNow]
  :local inv [$cfmInvLoad]
  # Fetch outdated states itself: if actual and target differ or an apply is pending, the table would otherwise show the
  # old state until the next manager tick (mgrTick), e.g. right after a release. Every 15 s per device at most (an apply
  # takes ~3-5 s), after $cfmPush right away again; one that cannot be reached only costs the ping ($cfmCollect)
  :if ([:typeof $cfmStColT] != "array") do={ :set cfmStColT ({}) }
  :local fr ""
  :foreach name,d in=$inv do={
    :if ([$cfmEnrolled $d]) do={
      :local s [$cfmSt $name]
      :local want [:tostr ($rg->("r" . [:tostr ($d->"ring")]))]
      :if (([:tostr ($s->"v")] != $want or [:len [:tostr ($s->"pending")]] > 0) and ($now - [:tonum ($cfmStColT->$name)]) > 15) do={
        :set ($cfmStColT->$name) $now
        :if ([$cfmCollect host=$name] > 0) do={ :set fr ($fr . " " . $name) }
      }
    }
  }
  :global cfmVersion
  :put ({%MGR026 version=[:tostr $cfmVersion] latest=($rg->"latest") r0=($rg->"r0") r1=($rg->"r1") r2=($rg->"r2") ver=[:tonum ($vj->"ver")]%})
  :if ([:len $fr] > 0) do={ :put ({%MGR027 fr=$fr%}) }
  :local ord [$cfmJson ($b . "/meta/upgrade.dat")]
  # NAME column as wide as the longest name (at least 10)
  :local nw 10
  :foreach n,x in=$inv do={ :if ([:len $n] >= $nw) do={ :set nw ([:len $n] + 1) } }
  :local bw ({})
  :global cfmHead
  :put [$cfmHead ({({{%MGR050%};$nw});({{%MGR051%};5});({{%MGR052%};7});({{%MGR053%};7});({{%MGR054%};26});({"SV";4});({"RouterOS";16});({{%MGR055%};0})}) color=$color]
  :foreach name,d in=$inv do={
    :local s [$cfmSt $name]
    :local ros [:tostr ($s->"ros")]
    :set ros [:pick $ros 0 [:find ($ros . " ") " "]]
    :if ([:typeof ($ord->$name)] = "array") do={ :set ros ($ros . "->" . [:pick [:tostr ($ord->$name->"rv")] 1 99]) }
    :local sv [:tostr ($s->"sv")]
    :local p [:find $sv "sv="]
    :if ([:typeof $p] != "nil") do={ :set sv [:pick $sv ($p + 3) [:len $sv]] }
    :local age "-"
    :if ([:len [:tostr ($s->"seen")]] > 0) do={ :set age (($now - [:tonum ($s->"seen")]) / 60 . " min") }
    :local res [:tostr ($s->"res")]
    :if ([:len [:tostr ($s->"pending")]] > 0) do={ :set res ($res . " pend v" . ($s->"pending")) }
    # bad = last version that failed (the agent does not apply it again). If a newer one is ok already, it is history -
    # only show it while it is not older than ACTUAL or is TARGET. In front because the column ends after 25 characters
    # (the error text in res is usually longer)
    :local bv [:tonum ($s->"bad")]
    :local iv [:tonum ($s->"v")]; :if ([:typeof $iv] != "num") do={ :set iv 0 }
    :local sv0 [:tonum ($rg->("r" . ($d->"ring")))]; :if ([:typeof $sv0] != "num") do={ :set sv0 0 }
    :if ([:typeof $bv] = "num" and ($bv >= $iv or $bv = $sv0)) do={ :set res ("bad v" . $bv . " " . $res) }
    :if ([:len [:tostr ($s->"fwe")]] > 0) do={ :set res ($res . " fw " . ($s->"fwe") . "!") }
    :if ([:tostr ($s->"wfb")] = "1") do={ :set res ({%MGR028 res=$res%}) }
    # ports blocked by BPDU guard (TODO 100): short in the column, in detail below the table
    :if ([:len ($s->"bpdu")] > 0) do={
      :set res ("BPDU! " . $res)
      :set ($bw->[:len $bw]) ($name . ": " . [:tostr ($s->"bpdu")])
    }
    :if (![$cfmEnrolled $d]) do={ :set res {%MGR029%} }
    # Actual without a state (entered, not adopted): "-" as in the column for the last report, no lone "v" (TODO 111)
    :local ist "-"; :if ([:len [:tostr ($s->"v")]] > 0) do={ :set ist ("v" . [:tostr ($s->"v")]) }
    :put ([$cfmPad $name $nw] . [$cfmPad ($d->"ring") 5] . [$cfmPad ("v" . ($rg->("r" . ($d->"ring")))) 7] . [$cfmPad $ist 7] . [$cfmPad [:pick $res 0 25] 26] . [$cfmPad $sv 4] . [$cfmPad $ros 16] . $age)
  }
  :foreach x in=$bw do={ :put ({%MGR030 x=$x%}) }
}

# ---------- Audit (objects created by hand on a device) ----------
:global cfmAudit do={
  :global cfmLower
  :global cfmInvLoad; :global cfmExec; :global cfmHook; :global cfmHostName
  :local hn [$cfmHostName $host]; :local host $hn
  :local d ([$cfmInvLoad]->$host)
  :if ([:typeof $d] != "array") do={ :error ({%MGR031 host=$host%}) }
  :local o $op; :if ([:len $o] = 0) do={ :set o "report" }
  :local s $sel; :if ([:len $s] = 0) do={ :set s "all" }
  :if ($o != "report" and [:len $sel] = 0) do={ :error {%MGR032%} }
  :local r [$cfmExec ip=($d->"ip") cmd=(":global cfmArg {\"mode\"=\"audit\";\"op\"=\"" . $o . "\";\"sel\"=\"" . $s . "\"}; /system script run cfm-agent")]
  :put ($r->"output")
  :global cfmWrite; :global cfmMB
  $cfmWrite ([$cfmMB] . "/state/" . [$cfmLower $host] . "/audit.txt") ($r->"output")
  $cfmHook ev="audit" host=$host
}

# ---------- Return channel: fetch status + export from the devices ----------
# Devices only have read access on the manager; the manager (user cfm on the device) fetches out/status.json and - if
# new - out/export.rsc to state/<name>/. out/ is on the RAM disk of the device (cfm-ram/out), on devices with flash/ in
# cfm/out (RAM there), likewise until the first run after the update from 0.9.2. The last location per device is in
# cfmOutP: a failed attempt over SFTP costs about a second
:global cfmCollect do={
  :global cfmLower; :global cfmSt; :global cfmStPut; :global cfmRamB; :global cfmRead; :global cfmOutP
  :global cfmInvLoad; :global cfmMB; :global cfmEnrolled; :global cfmFileEx; :global cfmHostName
  :local hn [$cfmHostName $host]; :local host $hn
  :local b [$cfmMB]
  :local rb [$cfmRamB]
  :if ([:typeof $cfmOutP] != "array") do={ :set cfmOutP ({}) }
  :local n 0
  :foreach name,d in=[$cfmInvLoad] do={
    :if (([:len $host] = 0 or $host = $name) and [:len [:tostr ($d->"ip")]] > 0 and [$cfmEnrolled $d]) do={
      :if ([:typeof ([/ping ($d->"ip") count=1 as-value]->"time")] = "time") do={
        :local sd ($b . "/state/" . [$cfmLower $name])
        # an intermediate file of its own per device: tick and commands by hand fetch at the same time
        :local tmp ($rb . "/state/" . [$cfmLower $name] . "/status.new")
        :local old [$cfmSt $name]
        :local got ""
        :local ps ({"cfm-ram/out";"cfm/out"})
        :if ([:tostr ($cfmOutP->$name)] = "cfm/out") do={ :set ps ({"cfm/out";"cfm-ram/out"}) }
        :foreach p in=$ps do={
          :if ($got = "") do={
            :onerror e in={
              /tool/fetch url=("sftp://" . ($d->"ip") . "/" . $p . "/status.json") user="cfm" dst-path=$tmp as-value
              :if ([$cfmStPut name=$name c=[$cfmRead $tmp]]) do={ :set got $p }
            } do={}
          }
        }
        :onerror e in={ /file/remove $tmp } do={}
        :if ($got != "") do={
          :set ($cfmOutP->$name) $got
          :set n ($n + 1)
          :local new [$cfmSt $name]
          :if ([:tostr ($new->"et")] != [:tostr ($old->"et")] or ![$cfmFileEx ($sd . "/export.rsc")]) do={
            :onerror e in={ /tool/fetch url=("sftp://" . ($d->"ip") . "/" . $got . "/export.rsc") user="cfm" dst-path=($sd . "/export.rsc") as-value } do={}
          }
          # open CSR (DS3.6): fetch if new; done -> gone (the signer reads state/<name>/tls.csr)
          :local nc [:tostr ($new->"csr")]
          :if ([:len $nc] > 0) do={
            :if ($nc != [:tostr ($old->"csr")] or ![$cfmFileEx ($sd . "/tls.csr")]) do={
              :onerror e in={ /tool/fetch url=("sftp://" . ($d->"ip") . "/" . $got . "/tls.csr") user="cfm" dst-path=($sd . "/tls.csr") as-value } do={ :log warning ({%MGR033 name=$name e=$e%}) }
            }
          } else={
            :if ([$cfmFileEx ($sd . "/tls.csr")]) do={ :onerror e in={ /file/remove ($sd . "/tls.csr") } do={} }
          }
        }
      }
    }
  }
  :return $n
}
