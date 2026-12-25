# ============================================================
# cfm lib/lib.rsc – reconciler library (device side)
# The agent imports it first with every apply. It defines the global functions for the role templates. The Wi-Fi part
# (CAPsMAN, local Wi-Fi profiles of the APs) is in lib/lib-wifi.rsc and only goes to the roles ap, capsman and manager
# (DG4.3). Code that only sites with a certain feature need is in feature modules lib/<role>.<feature>.rsc; the role
# loads them with $cfmFeat only when they are used (DG4.6).
#
# Comment convention on RouterOS objects:
#   "cfm:<key> [text]"  managed: created/adjusted, orphaned -> removed
#   "cfm-override .."   manual and kept on purpose (marked by the audit)
#   "cfm-sys:<key>"     internal to the framework (onboarding), no GC, not in the audit
#   (no prefix)         created locally/by hand: never touched, listed in the audit
#
# Dry run ($cfmPlan on the manager): the agent sets :global cfmDry true. cfmRun then does not run any add/set/remove,
# cfmLog/cfmWarn collect the messages in cfmPlanOut (= the plan). Direct commands in roles/host files therefore only
# with  :if ($cfmDry != true) do={ ... }
#
# RouterOS syntax traps (verified on 7.24) – important for your own templates:
#  * Call functions as statements WITHOUT square brackets. RouterOS may read a line that starts with "[" as a
#    continuation of the previous statement ("expected end of command"):
#      $cfmEnsure m="/interface/bridge" k="br" p=({"name"="bridge"})
#  * Put array literals in calls into parentheses: p=({...})
#  * RouterOS reads an empty array directly after :global/:local ({} or {\n}) as a code block - syntax error with
#    /import. Write ({}) (tools/rsc-check.py: leeres-array).
#  * A string literal with an escape (\n, \", \$) directly as an argument of your own function is a syntax error
#    (positional and k="…", console as well as /import, 7.24.5; built-in commands such as :pick are not affected). Put
#    it into parentheses or into a local first:
#      $cfmWrite "x.json" ("{\"a\":1}")      (tools/rsc-check.py: escape-argument)
#  * /import ... verbose=yes runs lines one by one -> locals get lost.
#  * :return inside :onerror ... in={} does not leave the function – write the result into a flag and return it at the
#    end.
#  * Never compare error texts from :onerror with =: RouterOS 7.24.4 appends " (:error; line N)" to :error "x" -> check
#    with ~ "^x".
#  * There is no operator !~ ("cannot invert string") -> write !($x ~ "re").
#  * :parse does not check parameter names. Whether a version knows a parameter shows in a set on an ID that does not
#    exist: "no such item" = known, "bad parameter" = unknown.
#  * Better detect new fields in the property array of get ([:typeof ($a->"field")] = "nothing" means unknown) than by
#    the version number. get on [find name=..] fails if the name also exists as dynamic (e.g. /ip/service ssh) -> "and
#    !dynamic" or [:pick .. 0].
#  * Do not reuse global names from mgr-*.rsc here: the manager imports this file as well and would overwrite manager
#    commands of the same name.
#  * More peculiarities (file extensions, comparisons): docs/en/ROUTEROS-QUIRKS.md
# ============================================================

# Managed menus in order of dependency (GC runs backwards)
:global cfmMenus {
  "/interface/bonding";"/interface/bridge";"/interface/bridge/port";"/interface/vlan";"/interface/bridge/vlan";
  "/interface/vrrp";"/interface/wireguard";"/interface/wireguard/peers";"/interface/list";"/interface/list/member";
  "/ip/address";"/routing/table";"/ip/route";"/ip/pool";"/ip/dhcp-server";"/ip/dhcp-server/network";
  "/ip/dhcp-server/lease";"/ip/dhcp-client";"/ipv6/dhcp-client";"/ipv6/address";"/ipv6/nd";"/ipv6/route";
  "/interface/bridge/filter";"/ip/firewall/address-list";"/ip/firewall/filter";"/ip/firewall/mangle";"/ip/firewall/nat";"/ip/firewall/raw";"/ipv6/firewall/address-list";"/ipv6/firewall/filter";"/ip/dns/forwarders";"/ip/dns/adlist";"/ip/dns/static";
  "/queue/type";"/queue/simple";
  "/interface/wifi/channel";"/interface/wifi/security";"/interface/wifi/security/multi-passphrase";
  "/interface/wifi/datapath";
  "/interface/wifi/steering";"/interface/wifi/access-list";"/interface/wifi/configuration";"/interface/wifi/provisioning";
  "/system/logging/action";"/system/logging";"/snmp/community";"/user/group";"/user";
  "/system/script";"/system/scheduler";"/tool/netwatch"
}
# Menus without "comment" (DR2.7, DR5.1): {field; pattern} - the key is the value of the field, cfm owns the objects
# whose field matches the pattern. /queue/type: name "cfm-…"; /ipv6/nd: interface "vlan<VID>" (the VLAN interfaces
# belong to cfm; the default entry "all" stays untouched)
:global cfmByName {"/queue/type"={"name";"^cfm-"};"/ipv6/nd"={"interface";"^vlan[0-9]"}}
# Menus in which cfm only counts comments with this pattern as its own: under /interface/wifi RouterOS shows the comment
# of the datapath as the comment of every interface without one (radios, slaves of the CAPsMAN: "cfm:wdp:…", hardware
# 2026-11-17) - without the pattern the index would have removed them as duplicate cfm objects. DNS entries carry the
# name in front of the comment ("<host>#cfm:dns:<host>", TODO 118)
:global cfmIdxPat {"/interface/wifi"="^cfm:wfb:";"/ip/dns/static"="^cfm:|^[^ #]+#cfm:"}

# Menus with many objects: $cfmIndex reads them in one go (print as-value) into cfmObj, $cfmEnsure compares against that
# and saves one get per unchanged object (DG4.8). as-value omits some properties, the values are the same otherwise - if
# one is missing or differs, the get decides as usual. Not for /system/script (source texts)
:global cfmPre {"/ip/dhcp-server/lease"=1;"/ip/dns/static"=1;"/ip/firewall/address-list"=1;"/interface/list/member"=1}

# Dry run: cfmDry=true (set by the agent), messages then go to cfmPlanOut instead of the log
:global cfmDry
:global cfmPlanOut
# Show target objects ($cfmShow objects=yes, DU1.2): in the dry run additionally cfmShowAll=true - every object that
# $cfmEnsure/$cfmBlock/$cfmSet requires goes to cfmShowOut (values shortened)
:global cfmShowAll
:global cfmShowOut
:global cfmShowObj do={
  :global cfmShowOut; :global cfmShort
  :local s ""
  :foreach kk,vv in=$p do={ :if ($kk != "comment") do={ :set s ($s . " " . $kk . "=" . [$cfmShort $vv]) } }
  :if ([:len $s] > 200) do={ :set s ([:pick $s 0 200] . " …") }
  :set cfmShowOut ($cfmShowOut . $m . " " . $k . ":" . $s . "\n")
}
:global cfmLog do={
  :global cfmDry; :global cfmPlanOut; :global cfmMsgId; :global cfmAsc
  :if ($cfmDry = true) do={ :set cfmPlanOut ($cfmPlanOut . [$cfmMsgId $1] . "\n") } else={
    # Umlauts from values (texts in variables) to ASCII at runtime; $cfmAsc is defined in agent.rsc
    :local t [$cfmMsgId $1]
    :if ([:typeof $cfmAsc] != "nothing") do={ :set t [$cfmAsc $t] }
    :log info $t
  }
}
:global cfmWarn do={
  :global cfmDry; :global cfmPlanOut; :global cfmMsgId; :global cfmAsc
  :if ($cfmDry = true) do={ :set cfmPlanOut ($cfmPlanOut . {%APL900%} . [$cfmMsgId $1] . "\n") } else={
    # Umlauts from values (texts in variables) to ASCII at runtime; $cfmAsc is defined in agent.rsc
    :local t [$cfmMsgId $1]
    :if ([:typeof $cfmAsc] != "nothing") do={ :set t [$cfmAsc $t] }
    :log warning $t
  }
}
# Every message starts with its ID cfm-XXXnnn (DG1.7.2); text without one (e.g. a RouterOS error passed through)
# gets the generic ID cfm-APL000, so a filter on "^cfm-" still finds every line of cfm
:global cfmMsgId do={
  :local m [:tostr $1]
  :if ($m ~ "^cfm-[A-Z][A-Z][A-Z][0-9][0-9][0-9]") do={ :return $m }
  :return ("cfm-APL000 " . $m)
}

# Shorten a value for the dry run output: script sources (e.g. new manager modules) would blow up plan.txt – /file/set
# fails with "maximum message size exceeded"
:global cfmShort do={
  :local v [:tostr $1]
  :if ([:len $v] > 120) do={ :return ([:pick $v 0 80] . {%APL071 n=[:len $v]%}) }
  :return $v
}

# Run a command on a menu path. $1="/menu/verb", P=props array, I=item ID. Values are passed as variables -> no
# quoting/escaping needed. A value of type bool is a switch without a value (e.g. /routing/table fib): true -> "fib",
# false -> "!fib" (RouterOS does not know fib=yes there, 7.25.2)
:global cfmRun do={
  # Dry run: change nothing, only read
  :global cfmDry
  :if ($cfmDry = true and $1 ~ "/(add|set|remove)\$") do={ :return "*dry" }
  :local c ""
  :if ([:typeof $P] = "array") do={
    :foreach k,v in=$P do={
      :if ([:typeof $v] = "bool") do={
        :if ($v) do={ :set c ($c . " " . $k) } else={ :set c ($c . " !" . $k) }
      } else={ :set c ($c . " " . $k . "=(\$P->\"" . $k . "\")") }
    }
  }
  :local code (":return [" . $1)
  :if ([:typeof $I] != "nothing") do={ :set code ($code . " \$I") }
  :set code ($code . $c . "]")
  :local f
  :onerror e in={ :set f [:parse $code] } do={ :error ($e . " IN: " . $code) }
  :local r
  :onerror e in={ :set r [$f P=$P I=$I] } do={ :error ($e . " IN: " . $code . " P=" . [:pick [:tostr $P] 0 200]) }
  :return $r
}

# Find IDs by natural key. $1=menu, N={"prop"=value;...}. !dynamic is mandatory: $cfmEnsure must never take over dynamic
# objects (e.g. /interface/bridge/vlan entries learned by the switch chip as soon as many ports get a new PVID at once)
# - a "set" on them fails with the RouterOS error "can not change dynamic".
:global cfmIds do={
  :local w ""
  :foreach k,v in=$N do={ :set w ($w . " and " . $k . "=(\$N->\"" . $k . "\")") }
  :local code (":return [" . $1 . "/find where !dynamic" . $w . "]")
  :local f
  :onerror e in={ :set f [:parse $code] } do={ :error ($e . " IN: " . $code) }
  :return [$f N=$N]
}

# Compare actual value ($1) and target value ($2) according to their type
:global cfmSame do={
  :local t [:typeof $1]
  :if ($t = "bool") do={
    :local d false
    :if ([:typeof $2] = "bool") do={ :set d $2 } else={ :set d ($2 = "yes" or $2 = "true") }
    :return ($1 = $d)
  }
  :if ($t = "time" and [:len $2] > 0) do={ :return ($1 = [:totime $2]) }
  # RouterOS omits switches that are off in get (e.g. /ip/dns/static match-subdomain, CHR 7.25.2): if the value is
  # missing and "no" is wanted, that is equal - otherwise every apply would set the entry again
  :if (($t = "nothing" or $t = "nil") and ($2 = "no" or $2 = "false" or ([:typeof $2] = "bool" and $2 = false))) do={ :return true }
  # RouterOS returns "unlimited" as 2^32-1 (e.g. /interface/wifi/steering transition-request-count)
  :if ($t = "num" and $2 = "unlimited") do={ :return ($1 = 4294967295) }
  :if ($t = "num" and [:len $2] > 0) do={ :return ($1 = [:tonum $2]) }
  :if ($t = "array" or [:typeof $2] = "array" or ([:typeof $2] = "str" and $2 ~ ",")) do={
    # compare as sets; ignore negated entries ("!local" in policies)
    :local a ({}); :local b ({})
    :foreach e in=[:toarray $1] do={ :if ([:pick [:tostr $e] 0 1] != "!") do={ :set ($a->[:tostr $e]) 1 } }
    :foreach e in=[:toarray $2] do={ :if ([:pick [:tostr $e] 0 1] != "!") do={ :set ($b->[:tostr $e]) 1 } }
    :return ([:tostr $a] = [:tostr $b])
  }
  :local a [:tostr $1]
  :local b [:tostr $2]
  # Host address: address lists and firewall rules store x.x.x.x/32 (IPv6 /128) without the prefix
  :if ($a != $b and [:typeof [:find $a "/"]] = "nil" and $b ~ "/(32|128)\$") do={ :set b [:pick $b 0 [:find $b "/"]] }
  # Number as text: RouterOS returns e.g. the bridge priority as "0xe000" - "0xE000" or 57344 in the host file are the
  # same value (TODO 27)
  :local nre "^(0[xX][0-9a-fA-F]+|[0-9]+)\$"
  :if ($a != $b and $a ~ $nre and $b ~ $nre) do={ :return ([:tonum $a] = [:tonum $b]) }
  # Duration as text: some menus (e.g. /interface/wifi/steering transition-time) return "1m30s" for "90s"
  :local tre "^([0-9]+[wdhms])+\$"
  :if ($a != $b and $a ~ $tre and $b ~ $tre) do={ :return ([:totime $a] = [:totime $b]) }
  :return ($a = $b)
}

# MAC address in upper case: RouterOS reports it that way and $cfmSame compares text (otherwise a MAC in lower case from
# leases.rsc would show up as a change with every apply, cf. TODO 27)
:global cfmMacUp do={
  :local r ""
  :local s [:tostr $1]
  :for i from=0 to=([:len $s] - 1) do={
    :local c [:pick $s $i]
    :local p [:find "abcdef" $c]
    :if ([:typeof $p] = "num") do={ :set c [:pick "ABCDEF" $p] }
    :set r ($r . $c)
  }
  :return $r
}

# Members of a set {key=1|0} as a list
:global cfmKeys do={
  :local r ({})
  :foreach k,v in=$1 do={ :if ($v = 1) do={ :set ($r->[:len $r]) $k } }
  :return $r
}

# Role active? ($1 = role name, refers to the current manifest)
:global cfmHas do={
  :global cfmMf
  :return ((("," . ($cfmMf->"role") . ",") ~ ("," . $1 . ",")) or ($1 = "base"))
}

# Is this device the CAPsMAN? (DW1.5) Role capsman or named in the manifest field cm – the manager sets it: all devices
# with role capsman, without any the primary manager.
:global cfmIsCapsman do={
  :global cfmMf
  :local rl ("," . [:tostr ($cfmMf->"role")] . ",")
  :if ($rl ~ ",capsman,") do={ :return true }
  :local r false
  :foreach c in=($cfmMf->"cm") do={ :if ([:tostr ($c->"n")] = [:tostr ($cfmMf->"name")]) do={ :set r true } }
  :return $r
}

# DNS self-service over https (TODO 69, DN3.2.1): name from dns.rsc self.name (without a dot + domain, lower case) and
# whether https is ready - certificate cfm-tls valid and with this name, www-ssl in services. Then base and router open
# www-ssl instead of www for the zones. $cfmSelfFqdn -> "" without a name
:global cfmSelfFqdn do={
  :global cfmDns; :global cfmG
  :if ([:len ($cfmDns->"self"->"zones")] = 0) do={ :return "" }
  :local n [:tostr ($cfmDns->"self"->"name")]
  :if ([:len $n] = 0) do={ :return "" }
  :if ([:typeof [:find $n "."]] != "num") do={ :set n ($n . "." . [:tostr ($cfmG->"domain")]) }
  :return [:convert $n transform=lc]
}
:global cfmSelfHttps do={
  :global cfmSelfFqdn; :global cfmG
  :local fq [$cfmSelfFqdn]
  :if ([:len $fq] = 0 or [:len [:tostr ($cfmG->"services"->"www-ssl")]] = 0) do={ :return false }
  :local ok false
  :onerror e in={
    :local c [/certificate/find where name="cfm-tls"]
    :if ([:len $c] > 0) do={
      :local g [/certificate/get ($c->0)]
      :set ok ([:typeof [:find [:convert [:tostr ($g->"subject-alt-name")] transform=lc] ("dns:" . $fq)]] = "num" and ($g->"private-key") = true and [:tonsec ($g->"expires-after")] > 0)
    }
  } do={}
  :return $ok
}

# Index "key -> id" of all objects of a menu tagged by cfm (once per run)
:global cfmIndex do={
  :global cfmIdx; :global cfmSeen; :global cfmMenus; :global cfmDry; :global cfmByName; :global cfmIdxPat
  :global cfmPre; :global cfmObj
  :if ([:typeof ($cfmIdx->$1)] = "array") do={ :return true }
  :local pat "^cfm:"
  :if ([:len ($cfmIdxPat->$1)] > 0) do={ :set pat ($cfmIdxPat->$1) }
  # remove objects tagged twice (in the dry run only skip them: D=true)
  :local code (":local r ({}); :foreach i in=[" . $1 . "/find where comment~\"" . $pat . "\"] do={ :local c [:tostr [" . $1 . "/get \$i comment]]; :set c [:pick \$c ([:find \$c \"cfm:\"] + 4) [:len \$c]]; :local s [:find \$c \" \"]; :if ([:typeof \$s] = \"nil\") do={ :set s [:len \$c] }; :local k [:pick \$c 0 \$s]; :if ([:typeof (\$r->\$k)] = \"nothing\") do={ :set (\$r->\$k) \$i } else={ :if (!\$D) do={ " . $1 . "/remove \$i } } }; :return \$r")
  :if ([:typeof ($cfmPre->$1)] != "nothing") do={
    :global cfmPreO ({})
    :set code (":global cfmPreO; :local r ({}); :foreach a in=[" . $1 . "/print as-value where comment~\"" . $pat . "\"] do={ :local i (\$a->\".id\"); :local c [:tostr (\$a->\"comment\")]; :set c [:pick \$c ([:find \$c \"cfm:\"] + 4) [:len \$c]]; :local s [:find \$c \" \"]; :if ([:typeof \$s] = \"nil\") do={ :set s [:len \$c] }; :local k [:pick \$c 0 \$s]; :if ([:typeof (\$r->\$k)] = \"nothing\") do={ :set (\$r->\$k) \$i; :set (\$cfmPreO->[:tostr \$i]) \$a } else={ :if (!\$D) do={ " . $1 . "/remove \$i } } }; :return \$r")
  }
  :if ([:typeof ($cfmByName->$1)] = "array") do={
    :local bf ($cfmByName->$1->0)
    :set code (":local r ({}); :foreach i in=[" . $1 . "/find where " . $bf . "~\"" . ($cfmByName->$1->1) . "\"] do={ :set (\$r->[:tostr [" . $1 . "/get \$i " . $bf . "]]) \$i }; :return \$r")
  }
  :local f
  :onerror e in={ :set f [:parse $code] } do={ :error ($e . " IN(index): " . $code) }
  :set ($cfmIdx->$1) [$f D=($cfmDry = true)]
  :if ([:typeof ($cfmPre->$1)] != "nothing") do={ :global cfmPreO; :set ($cfmObj->$1) $cfmPreO; :set cfmPreO }
  :set ($cfmSeen->$1) ({})
  :if ([:typeof [:find $cfmMenus $1]] = "nil") do={ :set cfmMenus ($cfmMenus, $1) }
  :return true
}

# Start a new run: build the indexes of all known menus, reset the counters
:global cfmBegin do={
  :global cfmIdx; :global cfmSeen; :global cfmStat; :global cfmMenus; :global cfmIndex; :global cfmObj
  :set cfmIdx ({}); :set cfmSeen ({}); :set cfmObj ({})
  :set cfmStat {"add"=0;"set"=0;"rem"=0;"skip"=0}
  :foreach m in=$cfmMenus do={ :onerror e in={ $cfmIndex $m } do={} }
  :return true
}

# Ensure an object.
#  m=menu  k=key (-> comment "cfm:<k>")  p=target props
#  n=natural key for taking over existing objects (optional)
#  a=props only on creation (optional)  x=additional comment text (optional)
#  h=name in front of the comment (optional, TODO 118): comment "<h>#cfm:<k>" - the HA integration "Mikrotik Router"
#  takes the text before "#" as the device name; the menu then needs a pattern in cfmIdxPat that also covers "<h>#cfm:"
#  Menus in cfmByName: k is the value of the key field (name "cfm-…" or interface, is in p), no comment
:global cfmEnsure do={
  :global cfmIndex; :global cfmIdx; :global cfmSeen; :global cfmRun; :global cfmIds
  :global cfmSame; :global cfmStat; :global cfmLog; :global cfmDry; :global cfmShort; :global cfmByName; :global cfmObj
  $cfmIndex $m
  :local bn ([:typeof ($cfmByName->$m)] = "array")
  :local tag ("cfm:" . $k)
  :if ([:len $x] > 0) do={ :set tag ($tag . " " . $x) }
  :if ([:len $h] > 0) do={ :set tag ($h . "#" . $tag) }
  :set ($cfmSeen->$m->$k) 1
  :global cfmShowAll
  :if ($cfmShowAll = true) do={ :global cfmShowObj; $cfmShowObj m=$m k=$k p=$p }
  :local id ($cfmIdx->$m->$k)
  :if ([:typeof $id] = "nothing" and [:typeof $n] = "array") do={
    :local ids [$cfmIds $m N=$n]
    :if ([:len $ids] > 0) do={
      :local cid [:pick $ids 0]
      :local cur [$cfmRun ($m . "/get") I=$cid]
      :if ([:tostr ($cur->"comment")] ~ "^cfm-override") do={
        :set ($cfmStat->"skip") (($cfmStat->"skip") + 1)
        $cfmLog ({%APL050 m=$m k=$k%})
        :return $cid
      }
      :set id $cid
      # if it had another cfm key so far (e.g. a renamed lease), take the old one out of the index - otherwise $cfmPrune
      # would remove the same object as orphaned at the end
      :local oc [:tostr ($cur->"comment")]
      :if ($oc ~ "^cfm:" or $oc ~ "^[^ #]+#cfm:") do={
        :set oc [:pick $oc ([:find $oc "cfm:"] + 4) [:len $oc]]
        :local os [:find $oc " "]
        :if ([:typeof $os] = "nil") do={ :set os [:len $oc] }
        :local ok [:pick $oc 0 $os]
        :if ($ok != $k and ($cfmIdx->$m->$ok) = $cid) do={ :set ($cfmIdx->$m->$ok) }
      }
      $cfmLog ({%APL060 m=$m k=$k%})
    }
  }
  :if ([:typeof $id] = "nothing") do={
    :local pp $p
    :if ([:typeof $a] = "array") do={ :foreach kk,vv in=$a do={ :set ($pp->$kk) $vv } }
    :if (!$bn) do={ :set ($pp->"comment") $tag }
    :set id [$cfmRun ($m . "/add") P=$pp]
    :set ($cfmIdx->$m->$k) $id
    :set ($cfmStat->"add") (($cfmStat->"add") + 1)
    $cfmLog ({%APL061 m=$m k=$k%})
    :return $id
  }
  # unchanged according to the prefetched list (cfmPre): done without a get; otherwise the entry counts as outdated from
  # here on
  :local ob ($cfmObj->$m->[:tostr $id])
  :if ([:typeof $ob] = "array") do={
    :local eq ([:tostr ($ob->"comment")] = $tag)
    :foreach kk,vv in=$p do={
      :if ($eq) do={
        :local cv ($ob->$kk)
        :if ([:typeof $cv] = "nothing") do={ :set eq false } else={ :if ([:tostr $cv] != [:tostr $vv]) do={ :set eq [$cfmSame $cv $vv] } }
      }
    }
    :if ($eq) do={ :return $id }
    :set ($cfmObj->$m->[:tostr $id])
  }
  :local cur [$cfmRun ($m . "/get") I=$id]
  :local ch ({})
  :foreach kk,vv in=$p do={ :if (![$cfmSame ($cur->$kk) $vv]) do={ :set ($ch->$kk) $vv } }
  :if (!$bn and [:tostr ($cur->"comment")] != $tag) do={ :set ($ch->"comment") $tag }
  :if ([:len $ch] > 0) do={
    $cfmRun ($m . "/set") I=$id P=$ch
    :set ($cfmStat->"set") (($cfmStat->"set") + 1)
    :local s ""
    :foreach kk,vv in=$ch do={ :set s ($s . " " . $kk); :if ($cfmDry = true) do={ :set s ($s . "=" . [$cfmShort $vv]) } }
    $cfmLog ({%APL062 m=$m k=$k s=$s%})
  }
  :set ($cfmIdx->$m->$k) $id
  :return $id
}

# Set props without tagging: singleton menu (without n) or all matches of n. For built-in objects (identity, DNS, IP
# services, Ethernet ports, ...)
:global cfmSet do={
  :global cfmRun; :global cfmIds; :global cfmSame; :global cfmStat; :global cfmLog; :global cfmDry; :global cfmShort
  :global cfmShowAll
  :if ($cfmShowAll = true) do={
    :global cfmShowObj
    :local sk "(set)"
    :if ([:typeof $n] = "array") do={ :set sk ("(set " . [:tostr $n] . ")") }
    $cfmShowObj m=$m k=$sk p=$p
  }
  :local ids ({"-"})
  :if ([:typeof $n] = "array") do={ :set ids [$cfmIds $m N=$n] }
  :foreach id in=$ids do={
    :local cur
    :if ([:typeof $id] = "str") do={ :set cur [$cfmRun ($m . "/get")] } else={ :set cur [$cfmRun ($m . "/get") I=$id] }
    :local ch ({})
    :foreach kk,vv in=$p do={ :if (![$cfmSame ($cur->$kk) $vv]) do={ :set ($ch->$kk) $vv } }
    :if ([:len $ch] > 0) do={
      :if ([:typeof $id] = "str") do={ $cfmRun ($m . "/set") P=$ch } else={ $cfmRun ($m . "/set") I=$id P=$ch }
      :set ($cfmStat->"set") (($cfmStat->"set") + 1)
      :local s ""
      :foreach kk,vv in=$ch do={ :set s ($s . " " . $kk); :if ($cfmDry = true) do={ :set s ($s . "=" . [$cfmShort $vv]) } }
      $cfmLog ({%APL063 m=$m s=$s%})
    }
  }
  :return [:len $ids]
}

# Rule block in which the order matters (firewall, NAT, provisioning).
#  m=menu k=block key l=list of props arrays (order = priority)
# Unchanged signature -> do nothing. Otherwise insert the new block BEFORE the old one and delete the old one afterwards
# (never a moment without rules).
:global cfmBlock do={
  :global cfmIndex; :global cfmIdx; :global cfmSeen; :global cfmRun; :global cfmStat; :global cfmLog
  :global cfmShowAll
  :if ($cfmShowAll = true) do={
    :global cfmShowObj
    :local j 0
    :foreach r in=$l do={ $cfmShowObj m=$m k=($k . ":" . [:pick [:tostr (100 + $j)] 1 3]) p=$r; :set j ($j + 1) }
  }
  $cfmIndex $m
  :local sig [:convert [:tostr $l] transform=md5 to=hex]
  :local pre ($k . ":")
  :local old ({})
  :local oldSig ""
  :foreach kk,id in=($cfmIdx->$m) do={
    :if ([:pick $kk 0 [:len $pre]] = $pre) do={
      :set ($old->$kk) $id
      :if ($kk = ($pre . "00")) do={
        :local c [:tostr ([$cfmRun ($m . "/get") I=$id]->"comment")]
        :local s [:find $c "sig="]
        :if ([:typeof $s] != "nil") do={ :set oldSig [:pick $c ($s + 4) [:len $c]] }
      }
    }
  }
  :if (([:len $old] = [:len $l] and $oldSig = $sig) or ([:len $old] = 0 and [:len $l] = 0)) do={
    :foreach kk,id in=$old do={ :set ($cfmSeen->$m->$kk) 1 }
    :return false
  }
  :local before
  :if ([:len $old] > 0) do={ :set before ($old->($pre . "00")) } else={
    :local all ({})
    :onerror e in={ :local ff [:parse (":return [" . $m . "/find where !dynamic]")]; :set all [$ff] } do={
      :local ff [:parse (":return [" . $m . "/find]")]; :set all [$ff] }
    :if ([:len $all] > 0) do={ :set before [:pick $all 0] }
  }
  :local j 0
  :foreach r in=$l do={
    :local key ($pre . [:pick [:tostr (100 + $j)] 1 3])
    :local pp $r
    :set ($pp->"comment") ("cfm:" . $key)
    :if ($j = 0) do={ :set ($pp->"comment") ("cfm:" . $key . " sig=" . $sig) }
    :if ([:typeof $before] != "nothing") do={ :set ($pp->"place-before") $before }
    :if ([:typeof ($pp->"disabled")] = "nothing") do={ :set ($pp->"disabled") "no" }
    :local nid [$cfmRun ($m . "/add") P=$pp]
    :set ($cfmIdx->$m->$key) $nid
    :set ($cfmSeen->$m->$key) 1
    :set j ($j + 1)
  }
  :foreach kk,id in=$old do={
    $cfmRun ($m . "/remove") I=$id
    :if ([:typeof ($cfmSeen->$m->$kk)] = "nothing") do={ :set ($cfmIdx->$m->$kk) }
  }
  :set ($cfmStat->"add") (($cfmStat->"add") + [:len $l])
  :set ($cfmStat->"rem") (($cfmStat->"rem") + [:len $old])
  $cfmLog ({%APL051 m=$m k=$k l=[:len $l]%})
  :return true
}

# Remove orphaned cfm objects (all known menus, backwards)
:global cfmPrune do={
  :global cfmMenus; :global cfmIdx; :global cfmSeen; :global cfmRun; :global cfmStat
  :global cfmLog; :global cfmWarn
  :for i from=([:len $cfmMenus] - 1) to=0 step=-1 do={
    :local m [:pick $cfmMenus $i]
    :if ([:typeof ($cfmIdx->$m)] = "array") do={
      :foreach k,id in=($cfmIdx->$m) do={
        :if ([:typeof ($cfmSeen->$m->$k)] = "nothing") do={
          :onerror e in={
            $cfmRun ($m . "/remove") I=$id
            :set ($cfmStat->"rem") (($cfmStat->"rem") + 1)
            $cfmLog ({%APL064 m=$m k=$k%})
          } do={ $cfmWarn ({%APL052 m=$m k=$k e=$e%}) }
        }
      }
    }
  }
  :return true
}

# Read a file robustly (DG4.4.1): on flash/ of CRS310/CRS328 (7.25.2, storage flash/cfm since 0.9.1) /file/get by name
# sporadically reports "no such item", even for a file that has been there unchanged for a day - during an apply this
# meant a rollback with a reboot. First by name (fast, TODO 21), otherwise through the file list; must=yes: the file has
# to exist, up to five attempts with a pause of 1 s (like DM1.1.1), then an error. $1=file, p=property (default
# contents). Same version in lib/agent.rsc (needed there before this file is imported); an access through the file list
# is logged as info, as a warning only from the second attempt on (frequent: about every sixth run on the CRS328).
:global cfmFGet do={
  :local pp [:tostr $p]
  :if ([:len $pp] = 0) do={ :set pp "contents" }
  :local n 1
  :if ([:tostr $must] = "yes") do={ :set n 5 }
  :local r ""
  :local ok false
  :for t from=1 to=$n do={
    :if (!$ok) do={
      :if ($t > 1) do={ :delay 1s }
      :onerror e in={ :set r [/file/get $1 $pp]; :set ok true } do={}
      :if (!$ok) do={
        :onerror e in={
          :local id [/file/find where name=$1]
          :if ([:len $id] > 0) do={ :set r [/file/get ($id->0) $pp]; :set ok true }
        } do={}
        :if ($ok) do={ :if ($t > 1) do={ :log warning ({%APL075 f=$1 t=$t%}) } else={ :log info ({%APL075 f=$1 t=$t%}) } }
      }
    }
  }
  :if (!$ok) do={ :error ({%APL076 f=$1 n=$n%}) }
  :return $r
}

# Load a feature module (DG4.6): code that only some sites need is in lib/<role>.<feature>.rsc. The manifest delivers
# the modules of a role to every device with this role, without importing them ($cfmMfWant); the role imports one with
# $cfmFeat "<role>.<feature>" only if the device uses the feature or leftovers of it have to be cleaned up. An import
# does not see the locals of the role - values go in through :global cfmCtx. If the module is missing, the apply stops
# (rollback) instead of the reconciler removing the objects of the feature as orphaned (like DG4.3)
:global cfmFeat do={
  :global cfmDl; :global cfmFGet
  :local f ($cfmDl . "/lib/" . $1 . ".rsc")
  :local ok false
  :onerror e in={ :set ok ([:len [$cfmFGet $f p="name" must=yes]] > 0) } do={}
  :if (!$ok) do={ :error ("lib/" . $1 . {%APL053%}) }
  /import file-name=$f verbose=no
  :return true
}
# Body of a script that a role creates as /system/script (DG4.6): lib/<role>.<name>.rsc, comes through the manifest like
# a feature module but is read as text (the role puts locals in front of it and the call behind it)
:global cfmBody do={
  :global cfmDl; :global cfmFGet
  :local t ""
  :onerror e in={ :set t [$cfmFGet ($cfmDl . "/lib/" . $1 . ".rsc") must=yes] } do={}
  :if ([:len $t] = 0) do={ :error ("lib/" . $1 . {%APL053%}) }
  :return $t
}

# ---------- Data helpers for roles ----------

# Address data of a VLAN: {"net";"addr";"pfx";"gw"} (empty without a subnet)
:global cfmNet do={
  :global cfmVlans
  :local v ($cfmVlans->[:tostr $1])
  :local net [:tostr ($v->"net")]
  :if ([:len $net] = 0) do={
    :if ([:tonum $1] > 255) do={ :return ({}) }
    :set net ("192.168." . $1 . ".0/24")
  }
  :local s [:find $net "/"]
  :local a [:toip [:pick $net 0 $s]]
  :local g ($v->"gw")
  :if ([:len $g] = 0) do={ :set g 1 }
  :return {"net"=$net;"addr"=$a;"pfx"=[:pick $net ($s + 1) [:len $net]];"gw"=($a + [:tonum $g])}
}

# Backup manager before its promotion (DS2.5.1): reject SSH from the devices with a TCP reset before they log in. If the
# primary fails, their agents try the backup and would fail at the locked users cfmd-* - "login failure"
# (system,error,critical) several times a minute, indistinguishable from that of an admin. Devices = management
# addresses from the mirrored inventory without managers (list cfm-bkssh); admins from other networks or through a
# tagged management VLAN and the managers stay free. Returns the rule for the input block (empty without role
# manager-backup, after $cfmPromoteManager, without an inventory); $cfmDevUsersOn removes it at once.
:global cfmBkSsh do={
  :global cfmHas; :global cfmG; :global cfmEnsure; :global cfmFGet
  :local r ({})
  :if (![$cfmHas "manager-backup"]) do={ :return $r }
  :local mb "cfm"
  :onerror e in={ :if ([$cfmFGet "flash" p="type"] ~ "^(directory|disk)\$") do={ :set mb "flash/cfm" } } do={}
  :local prom false
  :onerror e in={ :if ([:len [$cfmFGet ($mb . "/meta/PROMOTED") p="name"]] > 0) do={ :set prom true } } do={}
  :if ($prom) do={ :return $r }
  :global cfmInv
  :local inv ({})
  :onerror e in={ [[:parse [$cfmFGet ($mb . "/meta/inventory.rsc")]]]; :set inv $cfmInv } do={}
  :local skip ({})
  :foreach m in=($cfmG->"managers") do={ :set ($skip->[:tostr $m]) 1 }
  :foreach i in=[/ip/address/find] do={
    :local a [:tostr [/ip/address/get $i address]]
    :set ($skip->[:pick $a 0 [:find $a "/"]]) 1
  }
  :local n 0
  :foreach name,d in=$inv do={
    :local ip [:tostr ($d->"ip")]
    :if ([:len $ip] > 0 and !([:tostr ($d->"role")] ~ "manager") and [:typeof ($skip->$ip)] = "nothing") do={
      $cfmEnsure m="/ip/firewall/address-list" k=("al:bkssh:" . $ip) p=({"list"="cfm-bkssh";"address"=$ip})
      :set n ($n + 1)
    }
  }
  :if ($n = 0) do={ :return $r }
  :local p [:tostr ($cfmG->"services"->"ssh")]
  :if ([:len $p] = 0) do={ :set p "22" }
  :set ($r->0) ({"chain"="input";"action"="reject";"reject-with"="tcp-reset";"protocol"="tcp";"dst-port"=$p;"src-address-list"="cfm-bkssh"})
  :return $r
}

# Size in KiB (DN3.1, DNS cache): "64M", "1G", "512k" or a number (KiB); invalid -> ""
:global cfmKib do={
  :local t [:tostr $1]
  :local m 1
  :local e [:pick $t ([:len $t] - 1)]
  :if ($e = "k" or $e = "K") do={ :set t [:pick $t 0 ([:len $t] - 1)] }
  :if ($e = "M") do={ :set m 1024; :set t [:pick $t 0 ([:len $t] - 1)] }
  :if ($e = "G") do={ :set m 1048576; :set t [:pick $t 0 ([:len $t] - 1)] }
  :if (!($t ~ "^[0-9]+\$")) do={ :return "" }
  :return ([:tonum $t] * $m)
}

# Bandwidth "download/upload" ($1, e.g. "50M/10M", units k/M/G without decimals, DR2.7) -> {"d";"u"} in bit/s, "" if
# invalid or empty
:global cfmLimit do={
  :local s [:tostr $1]
  :local p [:find $s "/"]
  :if ([:typeof $p] = "nil") do={ :return "" }
  :local r ({})
  :foreach k,t in={"d"=[:pick $s 0 $p];"u"=[:pick $s ($p + 1) [:len $s]]} do={
    :local m 1
    :local e [:pick $t ([:len $t] - 1)]
    :if ($e = "k") do={ :set m 1000 }
    :if ($e = "M") do={ :set m 1000000 }
    :if ($e = "G") do={ :set m 1000000000 }
    :if ($m > 1) do={ :set t [:pick $t 0 ([:len $t] - 1)] }
    :if (!($t ~ "^[0-9]+\$")) do={ :return "" }
    :set ($r->$k) ([:tonum $t] * $m)
  }
  :return $r
}

# Natural key of the VLAN interface vlan<VID> ($1 = VID, TODO 56): the interface with this name, otherwise one on the
# bridge with this VLAN ID (e.g. "GUEST" from a manual configuration). $cfmEnsure then takes it over and renames it to
# vlan<VID>; addresses, DHCP and firewall refer to it by ID in RouterOS and stay attached. In the dry run the renaming
# does not happen - objects on the interface still show up as new there
:global cfmVlanKey do={
  :local n ("vlan" . $1)
  :if ([:len [/interface/vlan/find where name=$n]] > 0) do={ :return ({"name"=$n}) }
  :return ({"interface"="bridge";"vlan-id"=[:tonum $1]})
}

# Split a policy target (DR2.3): "*wan" = with masquerade, "wan@192.0.2.5" = src-nat to a fixed address, "wan" = routed
# without NAT -> {"t"=target;"nat"=""|"masq"|address|"invalid" (both given)}
:global cfmTarget do={
  :local t [:tostr $1]
  :local nat ""
  :if ([:len $t] > 1 and [:pick $t 0 1] = "*") do={ :set nat "masq"; :set t [:pick $t 1 [:len $t]] }
  :local at [:find $t "@"]
  :if ([:typeof $at] != "nil") do={
    :if ($nat = "masq") do={ :set nat "invalid" } else={ :set nat [:pick $t ($at + 1) [:len $t]] }
    :set t [:pick $t 0 $at]
  }
  :return {"t"=$t;"nat"=$nat}
}

# Set of VLANs from a specification ("*", zones, VIDs, "!x" = without) -> {vid=1|0}
:global cfmVids do={
  :global cfmVlans
  :local r ({})
  :foreach t in=[:toarray $1] do={
    :local val 1
    :if ([:pick $t 0 1] = "!") do={ :set val 0; :set t [:pick $t 1 [:len $t]] }
    :foreach vid,v in=$cfmVlans do={
      :if ($t = "*" or $t = $vid or $t = ($v->"zone")) do={ :set ($r->$vid) $val }
    }
  }
  :return $r
}

# Resolve a port profile: "name[:arg]" -> {"tag";"untag";"bridge";"edge";"disabled";"frame"}
:global cfmProfile do={
  :global cfmProfiles; :global cfmVids
  :local name $1; :local arg ""
  :local s [:find $1 ":"]
  :if ([:typeof $s] != "nil") do={ :set name [:pick $1 0 $s]; :set arg [:pick $1 ($s + 1) [:len $1]] }
  :local pr ($cfmProfiles->$name)
  :if ([:typeof $pr] != "array") do={ :error ({%APL054%} . $1 . {%APL055%}) }
  :local u [:tostr ($pr->"untag")]
  :if ($u = "arg") do={ :set u $arg }
  :local tg ({})
  :if ([:len ($pr->"tag")] > 0) do={ :set tg [$cfmVids ($pr->"tag")] }
  :if ([:len $u] > 0) do={ :set ($tg->$u) 0 }
  :local fr "admit-all"
  :if ([:len $u] = 0) do={ :set fr "admit-only-vlan-tagged" }
  :if ([:len $u] > 0 and [:len ($pr->"tag")] = 0) do={ :set fr "admit-only-untagged-and-priority-tagged" }
  :local br ([:tostr ($pr->"bridge")] != "no")
  :local dis ([:tostr ($pr->"disabled")] = "yes")
  :local ed [:tostr ($pr->"edge")]
  :if ([:len $ed] = 0) do={ :set ed "auto" }
  :return {"tag"=$tg;"untag"=$u;"bridge"=$br;"edge"=$ed;"disabled"=$dis;"frame"=$fr}
}

# Split an entry of an allow list (global.rsc allow, DR2.4): "target" or "target:tcp/443,8883" (ports per entry, DP3.1)
# -> {"h"=target;"p"=protocol|"";"d"=ports|"";"l"=address list;"w"=domain|""}. $1 = list name, $2 = entry. Entries
# without ports stay in cfm-allow-<list>, with ports there is a separate list per combination. "*.domain" (DR2.8): w =
# domain - not an address list entry but a DNS entry (FWD, match-subdomain) that writes the answers of the router DNS
# into the address list
:global cfmAllowEntry do={
  :local e [:tostr $2]
  :local r ({"h"=$e;"p"="";"d"="";"l"=("cfm-allow-" . $1);"w"=""})
  :local c -1
  :for i from=0 to=([:len $e] - 1) do={ :if ([:pick $e $i] = ":") do={ :set c $i } }
  :if ($c > 0) do={
    :local sp [:pick $e ($c + 1) [:len $e]]
    :if ($sp ~ "^(tcp|udp)/[0-9][0-9,-]*\$") do={
      :local sl [:find $sp "/"]
      :local pr [:pick $sp 0 $sl]
      :local pt [:pick $sp ($sl + 1) [:len $sp]]
      :local tag ""
      :for i from=0 to=([:len $pt] - 1) do={ :local ch [:pick $pt $i]; :if ($ch = ",") do={ :set ch "_" }; :set tag ($tag . $ch) }
      :set r ({"h"=[:pick $e 0 $c];"p"=$pr;"d"=$pt;"l"=("cfm-allow-" . $1 . "-" . $pr . $tag);"w"=""})
    }
  }
  :if ([:pick ($r->"h") 0 2] = "*.") do={ :set ($r->"w") [:pick ($r->"h") 2 [:len ($r->"h")]] }
  :return $r
}

# MLAG pair of a device ($1 = name) from mlag.rsc (DP2.2): ({}) or {"pair";"partner";"primary" (bool); "peer" (name of
# the peer bond);"peerSlaves";"stp";"fallback";"initDelay";"bonds"={name={"id";"slaves";"profile"}}}. Ports: text = the
# same on both nodes, array = per node ({"sw1"="ether1";"sw2"="ether3"})
:global cfmMlagOf do={
  :global cfmMlag
  :local r ({})
  :local pk do={ :if ([:typeof $1] = "array") do={ :return [:tostr ($1->$2)] }; :return [:tostr $1] }
  :if ([:typeof $cfmMlag] != "array") do={ :return $r }
  :foreach pn,p in=$cfmMlag do={
    :local nodes [:toarray ($p->"nodes")]
    :if ([:typeof [:find $nodes $1]] != "nil") do={
      :local other ""
      :foreach n in=$nodes do={ :if ($n != $1) do={ :set other $n } }
      :local bs ({})
      :foreach bn,b in=($p->"bonds") do={ :set ($bs->$bn) ({"id"=[:tonum ($b->"id")];"slaves"=[$pk ($b->"ports") $1];"profile"=[:tostr ($b->"profile")]}) }
      :set r ({"pair"=$pn;"partner"=$other;"primary"=([:tostr ($p->"primary")] = $1);"peer"=("peer-" . $pn);"peerSlaves"=[$pk ($p->"peer") $1];"stp"=[:tostr ($p->"stpPrio")];"fallback"=[:tostr ($p->"lacpFallback")];"initDelay"=[:tostr ($p->"initDelay")];"bonds"=$bs})
    }
  }
  :return $r
}

# ---------- Audit: objects created by hand ----------
# op=report|mark|purge  sel="all" or "A1,A7"  -> report text
# A name of its own, not $cfmAudit: every import of this file would overwrite the manager command of that name
# (mgr-state), and $cfmLoadData imports it with almost every manager command.
:global cfmAuditDev do={
  :global cfmMenus; :global cfmRun; :global cfmLog; :global cfmByName
  :local sa ({})
  :foreach s in=[:toarray $sel] do={ :set ($sa->$s) 1 }
  :local all ($sel = "all")
  :local out ""; :local n 0
  :local skipNames {"read"=1;"write"=1;"full"=1}
  # managed by base/router but without a cfm tag: log rules for the actions cfmremote, cfmdns, cfmwdebug (the hAP
  # rejects "comment" there) and the factory user admin (switched off or kept on purpose, DS3.1) - no false alarms
  :local skipLog "^cfm(remote|dns|wdebug)\$"
  :foreach m in=$cfmMenus do={
    :onerror e in={
      :local ff [:parse (":return [" . $m . "/find]")]
      # Does the object still exist? Dynamic follow-up objects (connected route of an address, bridge VLAN of a VLAN
      # interface) disappear with an object that was just removed; get then returns only .id and default values without
      # an error - this looked like an unmanaged object, and remove reported an error (found 2026-10-17)
      :local fx [:parse (":return [:len [" . $m . "/find where .id=\$I]]")]
      :foreach id in=[$ff] do={
        :local g [$cfmRun ($m . "/get") I=$id]
        :local c [:tostr ($g->"comment")]
        :if ([:typeof ($cfmByName->$m)] = "array") do={ :if ([:tostr ($g->($cfmByName->$m->0))] ~ ($cfmByName->$m->1)) do={ :set c "cfm" } }
        :if ([$fx I=$id] > 0 and !($c ~ "^cfm" or $c ~ "^[^ #]+#cfm:") and ($g->"dynamic") != true and ($g->"default") != true and ($g->"builtin") != true and !($m = "/user/group" and ($skipNames->($g->"name")) = 1) and !($m = "/system/logging" and [:tostr ($g->"action")] ~ $skipLog) and !($m = "/user" and ($g->"name") = "admin")) do={
          :set n ($n + 1)
          :local ref ("A" . $n)
          :local sum ""
          :foreach key in={"name";"chain";"action";"address";"interface";"bridge";"vlan-ids";"dst-address";"gateway";"list";"ssid";"host";"src-address";"out-interface"} do={
            :if ([:len ($g->$key)] > 0) do={ :set sum ($sum . " " . $key . "=" . [:tostr ($g->$key)]) }
          }
          :local act ""
          :if (($op = "mark" or $op = "purge") and ($all or ($sa->$ref) = 1)) do={
            :onerror e2 in={
              :if ($op = "mark") do={
                :local pc {"comment"=("cfm-override " . $c)}
                $cfmRun ($m . "/set") I=$id P=$pc
                :set act " -> override"
              } else={
                $cfmRun ($m . "/remove") I=$id
                :set act ({%APL066%})
              }
            } do={ :set act ({%APL067 e=$e2%}) }
            $cfmLog ({%APL065 op=$op ref=$ref m=$m sum=$sum%})
          }
          :set out ($out . $ref . " " . $m . $sum . $act . "\n")
        }
      }
    } do={}
  }
  :return ({%APL056 out=$out n=$n%})
}

# ---------- Host keys of the SSH peers (DS1.5.1, global.rsc "sshHostKeys"="pin") ----------
# Bring known-hosts with the comment "cfm:kh:<t>" to the target state m={address=key} (t: m = managers, from the
# manifest; d = devices and hook host, only on managers). RouterOS only knows one entry per address and no set:
# differing ones are replaced, even one without a cfm comment (it then belongs to cfm). Returns the number of changes
:global cfmKhApply do={
  :global cfmLog; :global cfmDry; :global cfmStat
  # RouterOS before 7.25 does not know /ip/ssh/known-hosts - even reading the command would be a syntax error there
  # (7.24.5), and lib.rsc would not load at all. So only at runtime with :parse and only if the check exists
  :if ([:typeof ([/ip/ssh/get]->"known-hosts-validation")] = "nothing") do={ :return 0 }
  :local ls [:parse ":local r ({}); :foreach i in=[/ip/ssh/known-hosts/find] do={ :set (\$r->[:len \$r]) ({\"id\"=\$i;\"h\"=[:tostr [/ip/ssh/known-hosts/get \$i host]];\"k\"=[:tostr [/ip/ssh/known-hosts/get \$i key]];\"c\"=[:tostr [/ip/ssh/known-hosts/get \$i comment]]}) }; :return \$r"]
  :local rm [:parse "/ip/ssh/known-hosts/remove \$1"]
  :local ad [:parse "/ip/ssh/known-hosts/add host=\$h key=\$k comment=\$c"]
  :local w $m
  :if ([:typeof $w] != "array") do={ :set w ({}) }
  :local tag ("cfm:kh:" . $t)
  :local n 0
  # RouterOS returns host as an IPv4-mapped IPv6 address ("::ffff:10.1.1.1", 7.25.2)
  :local cur ({})
  :foreach e in=[$ls] do={
    :local h ($e->"h")
    :if ($h ~ "^::ffff:[0-9]+\\.") do={ :set ($e->"h") [:pick $h 7 [:len $h]] }
    :set ($cur->[:len $cur]) $e
  }
  :foreach e in=$cur do={
    :if (($e->"c") = $tag and [:tostr ($w->($e->"h"))] != ($e->"k")) do={
      $cfmLog ({%SYS026 h=($e->"h")%})
      :if ($cfmDry != true) do={ $rm ($e->"id") }
      :set n ($n + 1)
    }
  }
  :foreach h,k in=$w do={
    :local ok false
    :local old ({})
    :foreach e in=$cur do={
      :if (($e->"h") = $h) do={
        :if (($e->"k") = $k and ($e->"c") = $tag) do={ :set ok true } else={ :if (($e->"c") != $tag) do={ :set ($old->[:len $old]) ($e->"id") } }
      }
    }
    :if (!$ok) do={
      $cfmLog ({%SYS027 h=$h%})
      :if ($cfmDry != true) do={
        :onerror e in={
          :foreach i in=$old do={ $rm $i }
          $ad h=$h k=$k c=$tag
        } do={ $cfmLog ({%SYS028 h=$h e=$e%}) }
      }
      :set n ($n + 1)
    }
  }
  :if ($n > 0 and [:typeof $cfmStat] = "array") do={ :set ($cfmStat->"set") (($cfmStat->"set") + $n) }
  :return $n
}
# Trusted networks of the SSH client on managers: onboarding VLAN(s) (first contact with factory devices) and addresses
# that $cfmEnroll or the onboarding trusts right now (cfmKhTmp {address=expiry in s since the epoch}, 30 min)
:global cfmKhTrusted do={
  :global cfmVlans; :global cfmNet; :global cfmKhTmp
  :local r ({})
  :foreach vid,v in=$cfmVlans do={ :if ([:tostr ($v->"onboard")] = "yes") do={ :local nn [$cfmNet $vid]; :if ([:len [:tostr ($nn->"net")]] > 0) do={ :set ($r->[:len $r]) [:tostr ($nn->"net")] } } }
  :local now ([:tonsec [:timestamp]] / 1000000000)
  :if ([:typeof $cfmKhTmp] = "array") do={ :foreach a,t in=$cfmKhTmp do={ :if ([:tonum $t] > $now) do={ :set ($r->[:len $r]) ($a . "/32") } } }
  :local s ""
  :foreach x in=$r do={ :set s ($s . "," . $x) }
  :return [:pick $s 1 [:len $s]]
}
# set trusted-subnets when they change compared to the last value set (RouterOS returns IPv4 networks there as "::/24",
# so comparing with the device is no use; set once again after a reboot)
:global cfmKhTsSet do={
  :global cfmKhTsLast; :global cfmDry
  :if ($cfmDry = true or [:tostr $cfmKhTsLast] = [:tostr $1]) do={ :return false }
  :local ok false
  :onerror e in={ /ip/ssh/set known-hosts-trusted-subnets=[:tostr $1]; :set cfmKhTsLast [:tostr $1]; :set ok true } do={}
  :return $ok
}
