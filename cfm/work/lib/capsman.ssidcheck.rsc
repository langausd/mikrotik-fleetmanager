# ============================================================
# cfm lib/capsman.ssidcheck.rsc – body of the script cfm-ssid-check (switchable SSIDs, DW4.1/DW4.2, DG4.6)
# Not imported: $cfmCapsmanOn (lib/lib-wifi.rsc) puts ":local ssids" in front and the call behind. As a function, so
# that the file passes :parse on its own ($cfmRelease). Runs every 10 min (scheduler cfm-ssid-check).
#  ssids  per switchable SSID {"k"=key;"f"=state file;"d"=basic state from wifi.rsc;"a"=automatic switch-off in s}
# State from the file (without a file the basic state), automatic switch-off after the expiry ("on <Unix time>" ->
# script cfm-ssid-<key>-off), then set :global cfmSsid<key> and enforce the state on the interfaces - including those of
# a newly connected CAP, which are created enabled.
# ============================================================
:local ssidcheck do={
  :local now ([:tonsec [:timestamp]] / 1000000000)
  :foreach s in=$ssids do={
    :local k ($s->"k")
    :local c ""
    :onerror e in={ :set c [/file/get ($s->"f") contents] } do={}
    :local st ($s->"d")
    :if ([:pick $c 0 2] = "on") do={ :set st "on" }
    :if ([:pick $c 0 3] = "off") do={ :set st "off" }
    :local p [:find $c " "]
    :if (($s->"a") > 0 and [:pick $c 0 2] = "on" and [:typeof $p] = "num") do={
      :if ([:tonum [:pick $c ($p + 1) [:len $c]]] <= $now) do={ /system/script/run [find where name=("cfm-ssid-" . $k . "-off")]; :set st "off" }
    }
    :local fs [:parse (":global cfmSsid" . $k . "; :set cfmSsid" . $k . " \"" . $st . "\"")]
    $fs
    :local w "no"
    :if ($st = "off") do={ :set w "yes" }
    :foreach i in=[/interface/wifi/find where !dynamic and (configuration=("cfm-" . $k) or configuration~("^cfm-" . $k . "-[0-9]+g"))] do={
      :if ([/interface/wifi/get $i disabled] != ($st = "off")) do={ /interface/wifi/set $i disabled=$w }
    }
  }
}
