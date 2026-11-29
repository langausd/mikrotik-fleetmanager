# ============================================================
# cfm lib/capsman.reprov.rsc – Rumpf der Skripte cfm-reprov und cfm-reprov-alle (DG4.6)
# Kein Import: $cfmCapsmanOn (lib/lib-wifi.rsc) setzt davor ":local aps" (Identities der CAPs mit veralteten
# Interfaces, jeder Apply neu) und dahinter den Aufruf. Als Funktion, damit die Datei allein :parse besteht.
# Startet der Mensch, wann die ~3 s ohne WLAN je AP passen: neu provisionieren, danach den Schaltzustand der
# SSIDs durchsetzen (Neuprovisionieren legt die festen Interfaces eingeschaltet neu an).
# cfm-reprov-alle (alle="yes"): alle CAPs, die gerade Radios am CAPsMAN haben, und mit own="yes"
# (capsmanRadios) zuletzt die eigenen Radios - für Änderungen, die die Prüfung auf veraltete Interfaces nicht
# sieht (z.B. multi-link-mode beim Umschalten von MLO).
# ============================================================
:local reprov do={
  :local l $aps
  :if ([:tostr $alle] = "yes") do={
    :set l ({})
    :local seen ({})
    :foreach r in=[/interface/wifi/radio/find where !local] do={
      :local c [:tostr [/interface/wifi/radio/get $r cap]]
      :local id [:pick $c 0 [:find $c "@"]]
      :if ([:len $id] > 0 and [:typeof ($seen->$id)] = "nothing") do={ :set ($seen->$id) 1; :set ($l->[:len $l]) $id }
    }
  }
  :if ([:len $l] = 0 and [:tostr $alle] != "yes") do={ :log info "cfm: reprov: keine veralteten CAPs" }
  :foreach a in=$l do={
    :foreach r in=[/interface/wifi/radio/find where !local] do={
      :local c [:tostr [/interface/wifi/radio/get $r cap]]
      :if ([:pick $c 0 [:find $c "@"]] = $a) do={ /interface/wifi/radio/provision $r }
    }
    :log info ("cfm: reprov: " . $a . " neu provisioniert")
    :delay 8s
    :if ([:len [/system/script/find where name="cfm-ssid-check"]] > 0) do={ /system/script/run cfm-ssid-check }
    :delay 20s
  }
  # eigene Radios nur mit capsmanRadios: ohne würden die Regeln ohne identity-regexp sie als AP einschalten
  :if ([:tostr $own] = "yes" and [:len [/interface/wifi/radio/find where local]] > 0) do={
    /interface/wifi/radio/provision [find where local]
    :log info "cfm: reprov: eigene Radios neu provisioniert"
    :delay 8s
    :if ([:len [/system/script/find where name="cfm-ssid-check"]] > 0) do={ /system/script/run cfm-ssid-check }
  }
  :if ([:tostr $alle] = "yes") do={
    :local t ""
    :if ([:tostr $own] = "yes") do={ :set t " und eigene Radios" }
    :log info ("cfm: reprov-alle: " . [:len $l] . " CAPs" . $t . " neu provisioniert")
  }
}
