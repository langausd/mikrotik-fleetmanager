# ============================================================
# cfm lib/capsman.reprov.rsc – body of the scripts cfm-reprov and cfm-reprov-all (DG4.6)
# Not imported: $cfmCapsmanOn (lib/lib-wifi.rsc) puts ":local aps" (identities of the CAPs with outdated interfaces,
# anew with every apply) in front and the call behind. As a function, so that the file passes :parse on its own. A human
# starts it when the ~3 s without Wi-Fi per AP are convenient: provision again, then enforce the switch state of the
# SSIDs (provisioning again creates the fixed interfaces anew, enabled). cfm-reprov-all (all="yes"): all CAPs that have
# radios on the CAPsMAN right now, and with own="yes" (capsmanRadios) its own radios last - for changes that the check
# for outdated interfaces does not see (e.g. multi-link-mode when switching MLO).
# ============================================================
:local reprov do={
  :local l $aps
  :if ([:tostr $all] = "yes") do={
    :set l ({})
    :local seen ({})
    :foreach r in=[/interface/wifi/radio/find where !local] do={
      :local c [:tostr [/interface/wifi/radio/get $r cap]]
      :local id [:pick $c 0 [:find $c "@"]]
      :if ([:len $id] > 0 and [:typeof ($seen->$id)] = "nothing") do={ :set ($seen->$id) 1; :set ($l->[:len $l]) $id }
    }
  }
  :if ([:len $l] = 0 and [:tostr $all] != "yes") do={ :log info {%XRP001%} }
  :foreach a in=$l do={
    :foreach r in=[/interface/wifi/radio/find where !local] do={
      :local c [:tostr [/interface/wifi/radio/get $r cap]]
      :if ([:pick $c 0 [:find $c "@"]] = $a) do={ /interface/wifi/radio/provision $r }
    }
    :log info ({%XRP002 a=$a%})
    :delay 8s
    :if ([:len [/system/script/find where name="cfm-ssid-check"]] > 0) do={ /system/script/run cfm-ssid-check }
    :delay 20s
  }
  # own radios only with capsmanRadios: without it the rules without identity-regexp would switch them on as an AP
  :if ([:tostr $own] = "yes" and [:len [/interface/wifi/radio/find where local]] > 0) do={
    /interface/wifi/radio/provision [find where local]
    :log info {%XRP003%}
    :delay 8s
    :if ([:len [/system/script/find where name="cfm-ssid-check"]] > 0) do={ /system/script/run cfm-ssid-check }
  }
  :if ([:tostr $all] = "yes") do={
    :local t ""
    :if ([:tostr $own] = "yes") do={ :set t {%XRP004%} }
    :log info ({%XRP005 n=[:len $l] l=[:len $l] t=$t%})
  }
}
