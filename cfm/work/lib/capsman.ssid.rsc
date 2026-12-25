# ============================================================
# cfm lib/capsman.ssid.rsc – body of the scripts cfm-ssid-<key>-on/-off (switchable SSID, DW4.1/DW4.2, DG4.6)
# Not imported: $cfmCapsmanOn (lib/lib-wifi.rsc) puts the locals in front and the call behind. As a function, so that
# the file passes :parse on its own ($cfmRelease).
#  st  "on"/"off"   k  key of the SSID in wifi.rsc (a-z0-9)      ssid  name for the log
#  sf  state file <cfm>/ssid-<key>.txt                           aos   automatic switch-off after s (0 = never)
# Only switches the interfaces of the SSID (configuration cfm-<key> or cfm-<key>-<band>g) on all CAPs and its own
# radios, the rules stay. :global cfmSsid<key> is for the console, the file for Home Assistant and the apply.
# ============================================================
:local ssidsw do={
  :local dis "no"
  :if ($st = "off") do={ :set dis "yes" }
  # the file first: an apply or cfm-ssid-check at the same time would otherwise enforce the old state
  :local v $st
  :if ($st = "on" and $aos > 0) do={ :set v ("on " . (([:tonsec [:timestamp]] / 1000000000) + $aos)) }
  :onerror e in={ /file/set $sf contents=$v } do={ /file/add name=$sf contents=$v }
  :foreach i in=[/interface/wifi/find where !dynamic and (configuration=("cfm-" . $k) or configuration~("^cfm-" . $k . "-[0-9]+g"))] do={ /interface/wifi/set $i disabled=$dis }
  :local fs [:parse (":global cfmSsid" . $k . "; :set cfmSsid" . $k . " \"" . $st . "\"")]
  $fs
  :log info ({%XSS001 ssid=$ssid st=$st%})
}
