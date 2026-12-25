# cfm onboarding stage 1 (probe) – uploaded by the manager as cfm-probe.auto.rsc and executed at once. Reports serial
# number/model/version in cfm-probe.txt, checks the update channel and installs an update (the device then reboots and
# is checked again). Plus device-mode (TODO 101): devmiss names what cfm needs and the mode blocks (fetch, scheduler;
# flagged) - empty without the menu (before 7.17). The manager replaces the placeholders @GW@ (gateway in the onboarding
# VLAN) and @CH@ (channel).
:onerror e in={ /file/remove [find where name="cfm-probe.txt"] } do={}
# Clock from the manager (@DATE@ @TIME@): devices without a real-time clock start with an old date (hEX S 7.23.1:
# 2026-06-01), then the update check rejects the certificate of upgrade.mikrotik.com ("cert not valid before") and the
# device stays on the old version (hardware 2026-12-07). Only set it if the date differs; the time zone does not matter.
:onerror e in={ :if ([/system/clock/get date] != "@DATE@") do={ /system/clock/set date="@DATE@" time="@TIME@" } } do={}
:local s
:onerror e in={ :set s [/system routerboard get serial-number] } do={}
:if ([:len $s] = 0) do={ :onerror e in={ :set s [/system/license/get system-id] } do={} }
:if ([:len $s] = 0) do={ :onerror e in={ :set s [/system/license/get software-id] } do={} }
:local fl "no"
:if ([:len [/file/find where name="flash" and (type="directory" or type="disk")]] > 0) do={ :set fl "yes" }
:if ([:len [/ip/route/find where dst-address="0.0.0.0/0"]] = 0) do={ :onerror e in={ /ip/route/add gateway="@GW@" comment="cfm-onboard" } do={} }
:onerror e in={ /ip/dns/set servers="@GW@" } do={}
:local dm ""; :local dmx ""
:onerror e in={
  :local d [/system/device-mode/get]
  :set dm [:tostr ($d->"mode")]
  :foreach k in={"fetch";"scheduler"} do={ :if (($d->$k) = false) do={ :set dmx ($dmx . " " . $k) } }
  :if (($d->"flagged") = true) do={ :set dmx ($dmx . " flagged") }
} do={}
:local up "none"
:onerror e in={
  /system/package/update/set channel="@CH@"
  /system/package/update/check-for-updates once as-value
  :delay 5s
  :local u [/system/package/update/get]
  :if ([:len [:tostr ($u->"latest-version")]] > 0 and ($u->"latest-version") != ($u->"installed-version")) do={ :set up ($u->"latest-version") }
  :if (($u->"status") ~ "ERROR") do={ :set up ("error " . ($u->"status")) }
} do={ :set up ("error " . $e) }
/file/add name=cfm-probe.txt contents=("serial=" . $s . "\nmodel=" . [/system/resource/get board-name] . "\nver=" . [/system/resource/get version] . "\nflash=" . $fl . "\nupdate=" . $up . "\ndevmode=" . $dm . "\ndevmiss=" . $dmx . "\n")
:if ($up ~ "^[0-9]") do={ :delay 2s; /system/package/update/install }
