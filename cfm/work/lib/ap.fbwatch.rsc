# ============================================================
# cfm lib/ap.fbwatch.rsc – body of the script cfm-fallback (role ap, DW1.12, DG4.6)
# Not imported: roles/ap.rsc puts the locals in front and the call behind (like lib/base.portsw.rsc). As a function, so
# that the file passes :parse on its own ($cfmRelease). Runs every 10 s (scheduler cfm-fallback).
#  iso  isolated VLANs {"<VID>"=1} (DP3.1), empty = add nothing
# Local fallback of further SSIDs (TODO 84): if the CAP is not connected to any CAPsMAN twice in a row (~20 s), it
# switches on the local virtual APs of the fallback SSIDs (comment cfm:wfb:…, created by the role, normally off); when
# it is connected again, off at once. In the fallback RouterOS takes the virtual APs created by the CAPsMAN out of
# service (hardware 2026-11-16), the master SSID transmits through the local configuration of the radios (DW1.6).
# Isolated VLANs (DP3.1.1, DW1.12.2): the CAP creates its virtual APs anew with every connection, and the static members
# in cfm-iso then point nowhere; it only creates the slave on the DFS radio after the CAC (>= 60 s), and the local fb-…
# only get their bridge port when they are switched on in the fallback. So it reconciles with every cycle - connected as
# well as in the fallback: add Wi-Fi interfaces of isolated VLANs, remove references to ones that have disappeared (like
# the agent, without waiting for its next run; hardware 2026-11-18: 5 GHz guest open for up to 15 min). Keys as in role
# and agent (ilm:ISO:<interface>). Cost: two short lists per cycle.
# State in globals: cfmFbN (cycles without a CAPsMAN), cfmFbC (last connected), cfmFbIsoE (error already reported). Log
# only on a change.
# ============================================================
:local fbwatch do={
  :global cfmFbN; :global cfmFbC; :global cfmFbIsoE
  :if ([:typeof $cfmFbN] != "num") do={ :set cfmFbN 0 }
  :local c false
  :onerror e in={ :set c ([:len [:tostr [/interface/wifi/cap/get current-caps-man-identity]]] > 0) } do={}
  :local fb [/interface/wifi/find where comment~"^cfm:wfb:"]
  :if ($c) do={
    :set cfmFbN 0
    :local s ""
    :foreach i in=$fb do={
      :if (![/interface/wifi/get $i disabled]) do={ /interface/wifi/set $i disabled=yes; :set s ($s . " " . [/interface/wifi/get $i name]) }
    }
    :if ([:len $s] > 0) do={ :log info ({%XFB001 s=$s%}) }
    :set cfmFbC true
  } else={
    :set cfmFbN ($cfmFbN + 1)
    :set cfmFbC false
    :if ($cfmFbN >= 2) do={
      :local s ""
      :foreach i in=$fb do={
        :if ([/interface/wifi/get $i disabled]) do={ /interface/wifi/set $i disabled=no; :set s ($s . " " . [/interface/wifi/get $i name]) }
      }
      :if ([:len $s] > 0) do={ :log warning ({%XFB002 fbN=($cfmFbN * 10) s=$s%}) }
    }
  }
  :if ([:len $iso] > 0 and [:len [/interface/list/find where name="cfm-iso"]] > 0) do={
    :onerror e in={
      :foreach bp in=[/interface/bridge/port/find where dynamic] do={
        :local nm [:tostr [/interface/bridge/port/get $bp interface]]
        :local pv [:tostr [/interface/bridge/port/get $bp pvid]]
        :if ([:typeof ($iso->$pv)] != "nothing" and [:len [/interface/wifi/find where name=$nm]] > 0) do={
          :if ([:len [/interface/list/member/find where list="cfm-iso" and interface=$nm]] = 0) do={
            /interface/list/member/add list="cfm-iso" interface=$nm comment=("cfm:ilm:ISO:" . $nm)
            :log info ({%XFB003 nm=$nm pv=$pv%})
          }
        }
      }
      :foreach mi in=[/interface/list/member/find where list="cfm-iso" and comment~"^cfm:ilm:ISO:" and !dynamic] do={
        :local inm [:tostr [/interface/list/member/get $mi interface]]
        :if ([:len [/interface/find where name=$inm]] = 0) do={
          :local cm [:tostr [/interface/list/member/get $mi comment]]
          /interface/list/member/remove $mi
          :log info ({%APL046 cm=[:pick $cm 12 [:len $cm]]%})
        }
      }
      :set cfmFbIsoE
    } do={
      :if ($cfmFbIsoE != true) do={ :log warning ({%APL047 e=$e%}); :set cfmFbIsoE true }
    }
  }
}
