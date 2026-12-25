# ============================================================
# Role ap – Wi-Fi access point as a CAP of the (wifi) CAPsMAN
#  The CAPsMAN renders SSIDs/channels/security (role capsman, DW1.5). Which devices these are is in the manifest field
#  cm (name + management IP) – caps-man-addresses/-names are set from it.
#  Local fallback (DW1.6): every radio additionally carries a local copy of the master SSID
#  (configuration.manager=capsman-or-local). If the connection to the CAPsMAN breaks, the AP goes on transmitting with
#  the local configuration after ~10 s instead of switching off the radios; when the CAPsMAN is back, it takes over
#  again. Passphrases from the vault by secret push (as for the CAPsMAN). Further SSIDs with fallback="yes" through
#  local virtual APs of their own, switched by the script cfm-fallback (DW1.12).
#  Local forwarding: SSIDs get into their VLAN by datapath vlan-id, so the uplink needs the profile "trunk-ap".
# ============================================================
:global cfmG; :global cfmMf; :global cfmEnsure; :global cfmSet; :global cfmLog; :global cfmDry
:global cfmWifi; :global cfmWifiRender
:if ([:typeof $cfmWifiRender] = "nothing") do={ :error {%WIF033%} }

:local mv [:tostr ($cfmG->"mgmtVlan")]

# Radios with wifi-qcom-ac (hAP ac², cAP ac …) do not take over vlan-id from the CAPsMAN (TODO 23) - the SSIDs then do
# not end up in their VLAN. cfm does not support the package yet, only a warning
:global cfmWarn
:local qac 0
:onerror e in={ :set qac [:len [/system/package/find where name="wifi-qcom-ac" and !disabled and !available]] } do={ :set qac [:len [/system/package/find where name="wifi-qcom-ac" and !disabled]] }
:if ($qac > 0) do={ $cfmWarn {%WIF034%} }

# CAPsMAN devices from the manifest
:local cmA ({}); :local cmN ({})
:foreach c in=($cfmMf->"cm") do={
  :set ($cmA->[:len $cmA]) [:tostr ($c->"ip")]
  :set ($cmN->[:len $cmN]) [:tostr ($c->"n")]
}
:local cmS ""
:foreach n in=$cmN do={ :set cmS ($cmS . "," . $n) }
:if ([:len $cmS] > 0) do={ :set cmS [:pick $cmS 1 [:len $cmS]] }

# Local datapath (DW1.3): with the wifi CAPsMAN the bridge is a setting of the CAP. The CAPsMAN sends vlan-id and
# client-isolation but never "bridge" (it does not know the interfaces of the CAP). Without this datapath no radio
# becomes a bridge port: clients log in but do not reach any VLAN. Virtual APs (slaves-datapath) point to it, vlan-id
# stays empty. In its comment it remembers the CAPsMAN names of the last apply (change of certificates, see below).
:local dp "cfm-cap"
:local oldCm ""
:onerror e in={
  :local c [:tostr [/interface/wifi/datapath/get [find where comment~"^cfm:wdp-cap"] comment]]
  :local p [:find $c "cm="]
  :if ([:typeof $p] != "nil") do={ :set oldCm [:pick $c ($p + 3) [:len $c]] }
} do={}
:local dpx ""
:if ([:len $cmS] > 0) do={ :set dpx ("cm=" . $cmS) }
$cfmEnsure m="/interface/wifi/datapath" k="wdp-cap" n=({"name"=$dp}) p=({"name"=$dp;"bridge"="bridge"}) x=$dpx

# Certificates of another CAPsMAN (TODO 26): a CAP only trusts the CA of the CAPsMAN from which it requested its
# certificate. If it is connected to a CAPsMAN that is not in cm, or if cm has changed since the last apply (role
# capsman moved), delete the CAPsMAN certificates and request them again – the local fallback bridges the short
# interruption.
:if ([:len $cmS] > 0) do={
  :local cur ""
  :onerror e in={ :set cur [:tostr [/interface/wifi/cap/get current-caps-man-identity]] } do={}
  :local foreign ([:len $cur] > 0 and [:typeof [:find $cmN $cur]] = "nil")
  :local moved ([:len $oldCm] > 0 and $oldCm != $cmS)
  :if (($foreign or $moved) and [:len [/certificate/find where trust-store=capsman]] > 0) do={
    :if ($cfmDry = true) do={ $cfmLog ({%WIF035 cur=$cur oldCm=$oldCm cmS=$cmS%}) } else={
      /interface/wifi/cap/set certificate=none
      /certificate/remove [find where trust-store=capsman]
      /interface/wifi/cap/set certificate=request
      $cfmLog ({%WIF036 cur=$cur oldCm=$oldCm cmS=$cmS%})
    }
  }
}

:local cp ({"enabled"="yes";"caps-man-addresses"=$cmA;"discovery-interfaces"=("vlan" . $mv);"lock-to-caps-man"="no";"certificate"="request";"slaves-datapath"=$dp})
:if ([:len $cmN] > 0) do={ :set ($cp->"caps-man-names") $cmN }
$cfmSet m="/interface/wifi/cap" p=$cp

# MLO (Wi-Fi 7, e.g. hAP be³): the CAPsMAN combines radios with the same SSID into an MLD interface that carries the
# traffic. Bridge and vlan-id do not arrive from the CAPsMAN for it either (found on hardware: MLD without a datapath is
# not a bridge port -> no DHCP; with the profile cfm-cap PVID 1). Own datapath with the VLAN of the master SSID; one
# mld-datapath applies to all MLDs of the CAP, further SSIDs with MLO would need VLANs of their own (TODO 32). No effect
# without Wi-Fi 7.
:local mdp "cfm-mld"
:local mdpp ({"name"=$mdp;"bridge"="bridge"})
:local mvl [:tostr ($cfmWifi->"ssids"->[:tostr ($cfmWifi->"master")]->"vlan")]
:if ([:len $mvl] > 0) do={ :set ($mdpp->"vlan-id") [:tonum $mvl] }
$cfmEnsure m="/interface/wifi/datapath" k="wdp-mld" n=({"name"=$mdp}) p=$mdpp
:onerror e in={ $cfmSet m="/interface/wifi/cap" p=({"mld-datapath"=$mdp}) } do={ $cfmLog ({%WIF037 e=$e%}) }

# Local fallback (DW1.6): profiles as on the CAPsMAN, master configuration cfm-l<band> per band
:local lcf [$cfmWifiRender ap=[:tostr ($cfmMf->"name")]]
# Passphrases missing (new profiles): request a secret push
:global cfmPskMissing
$cfmPskMissing

# Local radios: CAPsMAN with local fallback. Band through /interface/wifi/radio; radios without a band in wifi.rsc stay
# pure CAPs. Datapath of the radios = datapath of the master SSID (bridge + VLAN), valid both under the CAPsMAN (the
# same vlan-id) and in the fallback.
:local mdpn ("cfm-" . [:tostr ($cfmWifi->"master")])
# Wi-Fi 7 (hAP be³): from the factory the radios are attached to the static, disabled MLD mld1. Under the CAPsMAN that
# does not matter (it creates its MLD dynamically), but in the fallback the radios would stay off ("mld-interface not
# enabled"). So detach them – locally they then transmit without MLO. Under the CAPsMAN mld-interface shows the dynamic
# MLD, the static value cannot be read; the unset empties it nevertheless and does not disturb the dynamic MLD (hardware
# test) -> silently with every apply if the device has a static MLD. Through the property array: radios without MLO do
# not know mld-name.
:local smld false
:foreach x in=[/interface/wifi/find where !dynamic] do={
  :if ([:len [:tostr ([/interface/wifi/get $x]->"mld-name")]] > 0) do={ :set smld true }
}
# Radios with a local configuration {name=band} - for the local virtual APs of the fallback SSIDs (DW1.12)
:local rads ({})
:foreach i in=[/interface/wifi/find where default-name~"^wifi"] do={
  :local rn [/interface/wifi/get $i name]
  :local b ""
  :onerror e in={
    :local bs [:tostr [/interface/wifi/radio/get [find where interface=$rn] bands]]
    :if ($bs ~ "2ghz") do={ :set b "2" }
    :if ($bs ~ "5ghz") do={ :set b "5" }
    :if ($bs ~ "6ghz") do={ :set b "6" }
  } do={}
  :local cfg [:tostr ($lcf->$b)]
  :local curM [:tostr [/interface/wifi/get $i configuration.manager]]
  :local curC [:tostr [/interface/wifi/get $i configuration]]
  :local curD [:tostr [/interface/wifi/get $i datapath]]
  :local curX [/interface/wifi/get $i disabled]
  # Band off on this AP (radios "off", DW3.7): switch the radio off - under the CAPsMAN as well as in the fallback
  :if ($cfg = "off") do={
    :if (!$curX) do={
      :if ($cfmDry != true) do={ /interface/wifi/set $i disabled=yes }
      $cfmLog ({%WIF038 rn=$rn b=$b%})
    }
  } else={
  :if ([:len $cfg] > 0) do={
    :set ($rads->$rn) $b
    :if ($curM != "capsman-or-local" or $curC != $cfg or $curD != $mdpn or $curX = true) do={
      :if ($cfmDry != true) do={ /interface/wifi/set $i configuration=$cfg configuration.manager=capsman-or-local datapath=$mdpn disabled=no }
      $cfmLog ({%WIF039 rn=$rn cfg=$cfg mdpn=$mdpn%})
    }
    :if ($smld and $cfmDry != true) do={ /interface/wifi/unset $i value-name=mld-interface }
  } else={
    :if ($curM != "capsman" or $curD != $dp) do={
      :if ($cfmDry != true) do={ /interface/wifi/set $i configuration.manager=capsman datapath=$dp }
      $cfmLog ({%WIF040 rn=$rn dp=$dp%})
    }
  }
  }
}

# Further SSIDs in the local fallback (TODO 84, DW1.12, replaces DW1.8): fallback="yes" on an SSID -> per radio whose
# band the SSID uses, an own local virtual AP fb-<key>-<radio> with the local configuration of the SSID (cfm-<key> or
# cfm-<key>-<band>g; its datapath: bridge + VLAN, cfm-iso for isolated VLANs). Normally off - the script cfm-fallback
# (below) switches it on when the CAP has had no CAPsMAN for ~20 s, and off when it reconnects; the apply does not touch
# the switch state. In the fallback RouterOS takes the virtual APs created by the CAPsMAN out of service (hardware
# 2026-11-16).
# /interface/wifi is not in cfmMenus (otherwise the audit would report every radio and every interface of the CAPsMAN as
# unmanaged): index it here in every run, so that the reconciler also cleans up fb-… after fallback has been removed
:global cfmIndex
$cfmIndex "/interface/wifi"
:local fbs ""
:foreach k,s in=($cfmWifi->"ssids") do={
  :if ($k != [:tostr ($cfmWifi->"master")] and [:tostr ($s->"fallback")] = "yes") do={
    :foreach rn,b in=$rads do={
      :if (("," . [:tostr ($s->"bands")] . ",") ~ ("," . $b . ",")) do={
        :local cfg ("cfm-" . $k)
        :if ([:len [/interface/wifi/configuration/find where name=($cfg . "-" . $b . "g")]] > 0) do={ :set cfg ($cfg . "-" . $b . "g") }
        :local nm ("fb-" . $k . "-" . $rn)
        :local fi [$cfmEnsure m="/interface/wifi" k=("wfb:" . $k . "-" . $rn) n=({"name"=$nm}) p=({"name"=$nm;"master-interface"=$rn;"configuration"=$cfg}) a=({"disabled"="yes";"configuration.manager"="local"})]
        :if ($cfmDry != true and [:typeof $fi] = "id") do={
          :if ([:tostr [/interface/wifi/get $fi configuration.manager]] != "local") do={ /interface/wifi/set $fi configuration.manager=local }
        }
        :set fbs ($fbs . " " . $nm)
      }
    }
  }
}
# Isolated VLANs (DP3.1): Wi-Fi interfaces whose bridge port is in an isolated VLAN go into the list cfm-iso - unless
# the datapath already adds them itself (the CAPsMAN does not pass interface-list on to the CAPs, hardware 2026-11-04).
# Applies to interfaces that exist during the apply.
:global cfmVlans
:local isv ({})
:foreach vid,v in=$cfmVlans do={ :if ([:tostr ($v->"isolate")] = "yes") do={ :set ($isv->$vid) 1 } }
# for the agent: it adds newly created interfaces of these VLANs between two applies as well
:global cfmIsoV
:set cfmIsoV $isv
:if ([:len $isv] > 0) do={
  :foreach bp in=[/interface/bridge/port/find where dynamic] do={
    :local nm [:tostr [/interface/bridge/port/get $bp interface]]
    :local pv [:tostr [/interface/bridge/port/get $bp pvid]]
    :if ([:typeof ($isv->$pv)] != "nothing" and [:len [/interface/wifi/find where name=$nm]] > 0) do={
      :if ([:len [/interface/list/member/find where list="cfm-iso" and interface=$nm and dynamic]] = 0) do={
        $cfmEnsure m="/interface/list/member" k=("ilm:ISO:" . $nm) n=({"list"="cfm-iso";"interface"=$nm}) p=({"list"="cfm-iso";"interface"=$nm})
      }
    }
  }
}

# Script cfm-fallback (DW1.12, body lib/ap.fbwatch.rsc, DG4.6): every 10 s - local fallback SSIDs on/off depending on
# the connection to the CAPsMAN, cfm-iso after reconnecting. Only with fallback SSIDs or isolated VLANs; otherwise the
# apply removes script and scheduler (no longer seen)
:if ([:len $fbs] > 0 or [:len $isv] > 0) do={
  :global cfmBody
  :local isl ""
  :foreach vid,x in=$isv do={ :set isl ($isl . ";\"" . $vid . "\"=1") }
  :if ([:len $isl] > 0) do={ :set isl [:pick $isl 1 [:len $isl]] }
  :local src ({%WIF048%} . ":local iso ({" . $isl . "})\n")
  :set src ($src . [$cfmBody "ap.fbwatch"] . "\n\$fbwatch iso=\$iso\n")
  $cfmEnsure m="/system/script" k="sys:fallback" n=({"name"="cfm-fallback"}) p=({"name"="cfm-fallback";"source"=$src;"policy"="read,write,test"})
  $cfmEnsure m="/system/scheduler" k="sys:fallback" n=({"name"="cfm-fallback"}) p=({"name"="cfm-fallback";"interval"="10s";"start-time"="startup";"on-event"="/system/script/run cfm-fallback";"disabled"="no"})
}
