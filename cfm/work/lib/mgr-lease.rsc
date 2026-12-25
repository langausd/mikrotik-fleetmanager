# ============================================================
# cfm lib/mgr-lease.rsc – manager: enter static leases from outside (TODO 102, DN1.3)
#   $cfmLease add name=<n> vlan=<vid> [mac=<MAC>] [ip=<host part>] [wifi=yes] [allow=<list>,..] [acme=yes] [release=no]
#     enters the lease in work/leases.rsc, checks ($cfmCheck) and makes a release (only if work/ otherwise matches the
#     last release). Without mac: random locally administered MAC (02:…); without ip: first free address above the
#     DHCP pool, otherwise below it (without gateway, dhcpGw, .251-.254 and existing leases). Name, MAC or IP already
#     taken -> abort; the same lease (name, VLAN and MAC equal) once more -> "exists", nothing changed.
#     acme=yes: prints the CNAME for acme-dns (target from global.rsc lease.acme), changes nothing there.
#   $cfmLease del name=<n> [mac=<MAC>] [release=no]  remove a lease (same rules for the release); with mac only
#                                           if the lease has this MAC (sweep of deleted guests, TODO 102)
#   $cfmLease list [vlan=<vid>]             leases from work/leases.rsc
#   $cfmLeaseRun "<command> k=v …"          for the script cfm-lease (global.rsc lease): arguments as text from
#                                           $cfmLeaseArg (SSH or REST /execute), none of it is executed
#   $cfmCheckLease                          check of global.rsc lease (from $cfmCheck)
# Output for tools: one line each "LEASE <ok|exists|removed> vlan=… name=… mac=… ip=…", "RELEASE v<N>" or "RELEASE no
# (<reason>)", "CNAME …" and at the end "RESULT ok" or "RESULT error: …". Keywords always English, reasons in the
# language of the build.
# leases.rsc is edited as text (comments and order stay): entry in the block of the VLAN as a new last line, without a
# matching block as a line ":set ($cfmLeases->…)" at the end. The result is loaded and checked before it is written.
# ============================================================

# Text of the lease without the name: {"mac"=…;"ip"=…[;"wifi"="yes"][;"allow"={…}]}
:global cfmLeaseTxt do={
  :local t ("{\"mac\"=\"" . $mac . "\";\"ip\"=" . $ip)
  :if ($wifi = "yes") do={ :set t ($t . ";\"wifi\"=\"yes\"") }
  :if ([:len $allow] > 0) do={
    :local l ""
    :foreach a in=$allow do={ :if ([:len $l] > 0) do={ :set l ($l . ";") }; :set l ($l . "\"" . $a . "\"") }
    :set t ($t . ";\"allow\"={" . $l . "}")
  }
  :return ($t . "}")
}

# evaluate leases.rsc without touching cfmLeases (an apply on the manager may be reading it) -> array of the leases or
# an error text (str)
:global cfmLeaseEval do={
  :global cfmParseVar
  :local r ""
  :onerror e in={ :set r [$cfmParseVar $1 "cfmLeases"] } do={ :set r ({%LEA001 e=$e%}) }
  :return $r
}

# Insert an entry into the text: $1 text, vid, name, lt (lease text) -> new text
:global cfmLeaseIns do={
  :local c [:tostr $1]
  :local ent ("\"" . $name . "\"=" . $lt)
  # at the start of a line: the header comment shows the same line as an example. ("\n" . text): position found = index
  # of the line in the text, even at the very beginning
  :local g [:find ("\n" . $c) "\n:global cfmLeases" -1]
  :if ([:typeof $g] != "num") do={ :return ($c . "\n:global cfmLeases ({})\n:set (\$cfmLeases->\"" . $vid . "\") {" . $ent . "}\n") }
  # empty form: turn it into a block
  :local em ":global cfmLeases ({})"
  :if ([:pick $c $g ($g + [:len $em])] = $em) do={
    :local rest [:pick $c ($g + [:len $em]) [:len $c]]
    :if (!([:tostr $rest] ~ "cfmLeases->")) do={
      :return ([:pick $c 0 $g] . ":global cfmLeases {\n  \"" . $vid . "\"={\n    " . $ent . "\n  }\n}" . $rest)
    }
  }
  # Block of the VLAN ("\n  \"<vid>\"={\n" … "\n  }")
  :local hd ("\n  \"" . $vid . "\"={\n")
  :local s [:find $c $hd ($g - 1)]
  :if ([:typeof $s] = "num") do={
    :local e [:find $c "\n  }" ($s + [:len $hd] - 2)]
    :if ([:typeof $e] = "num") do={
      :local seg [:pick $c ($s + [:len $hd]) $e]
      :local sep ""
      :if ([:len $seg] > 0 and [:typeof [:find $seg "="]] = "num") do={ :set sep ";" }
      # insert before "\n  }"; the line that was last so far gets the semicolon
      :if ([:len $seg] = 0) do={ :return ([:pick $c 0 ($s + [:len $hd])] . "    " . $ent . [:pick $c $e [:len $c]]) }
      :return ([:pick $c 0 $e] . $sep . "\n    " . $ent . [:pick $c $e [:len $c]])
    }
  }
  # no matching block: append a line (as before by hand or in the lab)
  :local nl ""
  :if ([:pick $c ([:len $c] - 1) [:len $c]] != "\n") do={ :set nl "\n" }
  :return ($c . $nl . ":if ([:typeof (\$cfmLeases->\"" . $vid . "\")] != \"array\") do={ :set (\$cfmLeases->\"" . $vid . "\") ({}) }\n:set (\$cfmLeases->\"" . $vid . "\"->\"" . $name . "\") " . $lt . "\n")
}

# Remove an entry: $1 text, vid, name -> new text or "" (not found line by line)
:global cfmLeaseCut do={
  :local c [:tostr $1]
  :local k ("\"" . $name . "\"={\"")
  # only search after the line :global cfmLeases (the header comment contains an example)
  :local g [:find ("\n" . $c) "\n:global cfmLeases" -1]
  :if ([:typeof $g] != "num") do={ :return "" }
  # Line form of $cfmLeaseIns (without a block of the VLAN): :set ($cfmLeases->"<vid>"->"<name>") {...}
  :local sl (":set (\$cfmLeases->\"" . $vid . "\"->\"" . $name . "\") ")
  :local q [:find ("\n" . $c) ("\n" . $sl) ($g - 1)]
  :if ([:typeof $q] = "num") do={
    :local qe [:find $c "\n" $q]
    :if ([:typeof $qe] != "num") do={ :set qe ([:len $c] - 1) }
    # the :if line before it belongs to it if it comes from $cfmLeaseIns exactly like this
    :local il (":if ([:typeof (\$cfmLeases->\"" . $vid . "\")] != \"array\") do={ :set (\$cfmLeases->\"" . $vid . "\") ({}) }\n")
    :local qs $q
    :if ($q >= [:len $il] and [:pick $c ($q - [:len $il]) $q] = $il) do={ :set qs ($q - [:len $il]) }
    :return ([:pick $c 0 $qs] . [:pick $c ($qe + 1) [:len $c]])
  }
  :local p [:find $c $k $g]
  :if ([:typeof $p] != "num") do={ :return "" }
  # only one line in the block: only spaces before it up to the start of the line
  :local ls $p
  :while ($ls > 0 and [:pick $c ($ls - 1) $ls] = " ") do={ :set ls ($ls - 1) }
  :if ($ls = 0 or [:pick $c ($ls - 1) $ls] != "\n") do={ :return "" }
  :local le [:find $c "\n" $p]
  :if ([:typeof $le] != "num") do={ :return "" }
  :local line [:pick $c $ls $le]
  :if ([:pick $line ([:len $line] - 1) [:len $line]] = ";") do={
    :return ([:pick $c 0 ($ls - 1)] . [:pick $c $le [:len $c]])
  }
  # last line in the block: the semicolon of the line before it goes away
  :local a [:pick $c 0 ($ls - 1)]
  :if ([:pick $a ([:len $a] - 1) [:len $a]] = ";") do={ :set a [:pick $a 0 ([:len $a] - 1)] }
  :return ($a . [:pick $c $le [:len $c]])
}

# Does work/ (except leases.rsc) differ from the last release? -> "" or a list of the files
:global cfmLeaseWorkDiff do={
  :global cfmMB; :global cfmRings; :global cfmJson
  :local b [$cfmMB]
  :local v ([$cfmRings]->"latest")
  :if ([:tonum $v] = 0) do={ :return {%LEA002%} }
  :local ix ([$cfmJson ($b . "/archive/v" . $v . "/index.dat")]->"files")
  :if ([:typeof $ix] != "array") do={ :return ({%MGR024 ver=$v%}) }
  :local d ""; :local seen ({})
  :foreach f in=[/file/find where name~("^" . $b . "/work/") and type!="directory"] do={
    :local n [/file/get $f name]
    :local rel [:pick $n ([:len $b] + 6) [:len $n]]
    :set ($seen->$rel) 1
    :if ($rel != "leases.rsc") do={
      :if ([:typeof ($ix->$rel)] = "nothing") do={ :set d ($d . " " . $rel) } else={
        :if ([:convert [/file/get $f contents] transform=sha512 to=hex] != ($ix->$rel)) do={ :set d ($d . " " . $rel) }
      }
    }
  }
  :foreach rel,h in=$ix do={ :if ($rel != "leases.rsc" and [:typeof ($seen->$rel)] = "nothing") do={ :set d ($d . " -" . $rel) } }
  :return $d
}

# Release after a change to leases.rsc; returns "v<N>" or "no (<reason>)"
:global cfmLeaseRelease do={
  :global cfmLeaseWorkDiff; :global cfmRelease; :global cfmRings
  :if ($1 = "no") do={ :return ("no (" . {%LEA003%} . ")") }
  :local d [$cfmLeaseWorkDiff]
  :if ([:len $d] > 0) do={ :return ("no (" . {%LEA004 d=$d%} . ")") }
  # Rings at the same state: to all (the lease is the only change), otherwise only ring 0
  :local rg [$cfmRings]
  :local all "no"
  :if ([:tostr ($rg->"r0")] = [:tostr ($rg->"latest")] and [:tostr ($rg->"r1")] = [:tostr ($rg->"latest")] and [:tostr ($rg->"r2")] = [:tostr ($rg->"latest")]) do={ :set all "yes" }
  :local v ""
  :onerror e in={ :set v [$cfmRelease msg=$2 all=$all] } do={ :return ("no (" . $e . ")") }
  :if ($all = "yes") do={ :return ("v" . $v) }
  :return ({%LEA005 v=$v%})
}

:global cfmLease do={
  :global cfmMB; :global cfmIsPrimary; :global cfmLoadData; :global cfmVlans; :global cfmG; :global cfmNet
  :global cfmMacUp; :global cfmInvLoad; :global cfmRead; :global cfmWrite; :global cfmCheck; :global cfmLower
  :global cfmLeaseTxt; :global cfmLeaseEval; :global cfmLeaseIns; :global cfmLeaseCut; :global cfmLeaseRelease
  :local fail do={ :put ("RESULT error: " . $1); :return false }
  :local cmd [:tostr $1]
  :if ($cmd != "add" and $cmd != "del" and $cmd != "list") do={ :return [$fail ({%LEA019%})] }
  :if (![$cfmIsPrimary]) do={ :return [$fail ({%LEA020%})] }
  :local b [$cfmMB]
  :local fn ($b . "/work/leases.rsc")
  :local c [$cfmRead $fn]
  :if ([:len $c] = 0) do={ :return [$fail ({%LEA021%})] }
  :local cur [$cfmLeaseEval $c]
  :if ([:typeof $cur] != "array") do={ :return [$fail ("work/leases.rsc " . $cur)] }
  :onerror e in={ $cfmLoadData ver=0 } do={ :global cfmMgrData; :set cfmMgrData 0; :return [$fail ({%LEA022 e=$e%})] }
  :local nm [:tostr $name]

  :if ($cmd = "list") do={
    :foreach vid,ls in=$cur do={
      :if ([:len [:tostr $vlan]] = 0 or [:tostr $vlan] = $vid) do={
        :local nn [$cfmNet $vid]
        :foreach n,d in=$ls do={ :put ("LEASE vlan=" . $vid . " name=" . $n . " mac=" . ($d->"mac") . " ip=" . (($nn->"addr") + [:tonum ($d->"ip")])) }
      }
    }
    :put "RESULT ok"
    :return true
  }

  :if (!($nm ~ "^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?\$") or [:len $nm] > 63) do={ :return [$fail ({%LEA023%})] }
  # where does the name exist already?
  :local hasV ""
  :foreach vid,ls in=$cur do={ :if ([:typeof ($ls->$nm)] = "array") do={ :set hasV $vid } }

  :if ($cmd = "del") do={
    :if ([:len $hasV] = 0) do={ :return [$fail ({%LEA024 n=$nm%})] }
    :if ([:len [:tostr $mac]] > 0) do={
      # $cfmMacUp with an empty text would run backwards (:for … to=-1)
      :local lm [:tostr ($cur->$hasV->$nm->"mac")]
      :if ([:len $lm] = 0 or [$cfmMacUp $lm] != [$cfmMacUp [:tostr $mac]]) do={ :return [$fail ({%LEA025 n=$nm%})] }
    }
    :local nc [$cfmLeaseCut $c vid=$hasV name=$nm]
    :if ([:len $nc] = 0) do={ :return [$fail ({%LEA026 n=$nm%})] }
    :local chk [$cfmLeaseEval $nc]
    :if ([:typeof $chk] != "array" or [:typeof ($chk->$hasV->$nm)] != "nothing") do={ :return [$fail ({%LEA027%})] }
    :if ([$cfmRead $fn] != $c) do={ :return [$fail ({%LEA047%})] }
    $cfmWrite $fn $nc
    :put ("LEASE removed vlan=" . $hasV . " name=" . $nm)
    :put ("RELEASE " . [$cfmLeaseRelease [:tostr $release] ({%LEA028 n=$nm%})])
    :put "RESULT ok"
    :return true
  }

  # --- add ---
  :local vid [:tostr $vlan]
  :local v ($cfmVlans->$vid)
  :if ([:typeof $v] != "array") do={ :return [$fail ({%LEA029 v=$vid%})] }
  :local dh [:tostr ($v->"dhcp")]
  :if ([:len $dh] = 0 or $dh = "no" or [:tostr ($v->"onboard")] = "yes") do={ :return [$fail ({%LEA030 v=$vid%})] }
  # $cfmMacUp with an empty text would run backwards (:for … to=-1)
  :local mc ""
  :if ([:len [:tostr $mac]] > 0) do={ :set mc [$cfmMacUp [:tostr $mac]] }
  :if ([:len $mc] > 0 and !($mc ~ "^([0-9A-F][0-9A-F]:){5}[0-9A-F][0-9A-F]\$")) do={ :return [$fail ({%LEA031%})] }
  :local nn [$cfmNet $vid]
  # already there?
  :if ([:len $hasV] > 0) do={
    :local o ($cur->$hasV->$nm)
    :if ($hasV = $vid and ([:len $mc] = 0 or [$cfmMacUp ($o->"mac")] = $mc) and ([:len [:tostr $ip]] = 0 or [:tonum $ip] = [:tonum ($o->"ip")])) do={
      :put ("LEASE exists vlan=" . $vid . " name=" . $nm . " mac=" . ($o->"mac") . " ip=" . (($nn->"addr") + [:tonum ($o->"ip")]))
      :put ("RELEASE no (" . {%LEA032%} . ")")
      :put "RESULT ok"
      :return true
    }
    :return [$fail ({%LEA033 n=$nm v=$hasV m=($o->"mac")%})]
  }
  :foreach hn,hd in=[$cfmInvLoad] do={ :if ([$cfmLower $hn] = [$cfmLower $nm]) do={ :return [$fail ({%LEA034 n=$nm%})] } }
  # MACs and addresses of the leases
  :local usedM ({}); :local usedIp ({})
  :foreach lv,ls in=$cur do={
    :foreach n,d in=$ls do={
      :set ($usedM->[$cfmMacUp ($d->"mac")]) ($n . " (VLAN " . $lv . ")")
      :if ($lv = $vid) do={ :set ($usedIp->[:tostr [:tonum ($d->"ip")]]) $n }
    }
  }
  :if ([:len $mc] > 0 and [:typeof ($usedM->$mc)] != "nothing") do={ :return [$fail ({%LEA035 m=$mc o=($usedM->$mc)%})] }
  :if ([:len $mc] = 0) do={
    :local tries 0
    :while ([:len $mc] = 0 and $tries < 20) do={
      :local r [:rndstr length=10 from="0123456789ABCDEF"]
      :local m ("02:" . [:pick $r 0 2] . ":" . [:pick $r 2 4] . ":" . [:pick $r 4 6] . ":" . [:pick $r 6 8] . ":" . [:pick $r 8 10])
      :if ([:typeof ($usedM->$m)] = "nothing") do={ :set mc $m }
      :set tries ($tries + 1)
    }
  }
  # Network size, gateway, pool
  :local hmax 254
  :if ([:len [:tostr ($nn->"pfx")]] > 0) do={
    :set hmax 1
    :for i from=1 to=(32 - [:tonum ($nn->"pfx")]) do={ :set hmax ($hmax * 2) }
    :set hmax ($hmax - 2)
  }
  :local gwh [:tonum ($v->"gw")]
  :if ([:typeof $gwh] != "num") do={ :set gwh 1 }
  :local dgw [:tonum ($v->"dhcpGw")]
  :local pool ({}); :local plo 0; :local phi 0
  :foreach rg in=[:toarray $dh] do={
    :local m [:find $rg "-"]
    :if ([:typeof $m] = "num") do={
      :local lo [:tonum [:pick $rg 0 $m]]; :local hi [:tonum [:pick $rg ($m + 1) [:len $rg]]]
      :if ([:typeof $lo] = "num" and [:typeof $hi] = "num") do={
        :set ($pool->[:len $pool]) ({$lo;$hi})
        :if ($plo = 0 or $lo < $plo) do={ :set plo $lo }
        :if ($hi > $phi) do={ :set phi $hi }
      }
    }
  }
  :local inPool do={ :local r false; :foreach p in=$2 do={ :if ($1 >= ($p->0) and $1 <= ($p->1)) do={ :set r true } }; :return $r }
  :local h 0
  :if ([:len [:tostr $ip]] > 0) do={
    :set h [:tonum $ip]
    :if ([:typeof $h] != "num" or $h < 1 or $h > $hmax) do={ :return [$fail ({%LEA036 x=$hmax%})] }
    :if ($h = $gwh or $h = $dgw) do={ :return [$fail ({%LEA037%})] }
    :if ([:typeof ($usedIp->[:tostr $h])] != "nothing") do={ :return [$fail ({%LEA038 h=$h o=($usedIp->[:tostr $h])%})] }
    :if ([$inPool $h $pool]) do={ :put ({%LEA006 h=$h dh=$dh%}) }
  } else={
    :local top $hmax
    :if ($top > 250) do={ :set top 250 }
    :for i from=($phi + 1) to=$top do={
      :if ($h = 0 and $i != $gwh and $i != $dgw and [:typeof ($usedIp->[:tostr $i])] = "nothing" and ![$inPool $i $pool]) do={ :set h $i }
    }
    :if ($h = 0 and $plo > 2) do={
      :for i from=($plo - 1) to=2 step=-1 do={
        :if ($h = 0 and $i != $gwh and $i != $dgw and [:typeof ($usedIp->[:tostr $i])] = "nothing" and ![$inPool $i $pool]) do={ :set h $i }
      }
    }
    :if ($h = 0) do={ :return [$fail ({%LEA039 v=$vid%})] }
  }
  # Permissions (lists from global.rsc allow, checked by $cfmCheck)
  :local al ({})
  :foreach a in=[:toarray [:tostr $allow]] do={
    :if (!([:tostr $a] ~ "^[*A-Za-z0-9._@-]+\$")) do={ :return [$fail ({%LEA040 a=$a%})] }
    :set ($al->[:len $al]) [:tostr $a]
  }
  :local wf ""
  :if ([:tostr $wifi] = "yes") do={ :set wf "yes" }
  :local lt [$cfmLeaseTxt mac=$mc ip=$h wifi=$wf allow=$al]
  :local nc [$cfmLeaseIns $c vid=$vid name=$nm lt=$lt]
  :local chk [$cfmLeaseEval $nc]
  :if ([:typeof $chk] != "array") do={ :return [$fail ({%LEA041 c=$chk%})] }
  :if ([$cfmMacUp ($chk->$vid->$nm->"mac")] != $mc or [:tonum ($chk->$vid->$nm->"ip")] != $h) do={ :return [$fail ({%LEA042%})] }
  # changed in the editor or by a second call in the meantime: overwrite nothing
  :if ([$cfmRead $fn] != $c) do={ :return [$fail ({%LEA047%})] }
  $cfmWrite $fn $nc
  # check of the contents: errors about the new lease -> undo; other errors -> the lease stays, no release
  :local ck [$cfmCheck quiet=yes]
  :local mine ""; :local other 0
  :foreach x in=($ck->"err") do={
    :if ([:typeof [:find $x ("leases.rsc: VLAN " . $vid . " " . $nm . ":")]] = "num" or [:typeof [:find $x ("Name " . $nm . " ")]] = "num") do={ :set mine ($mine . " " . $x) } else={ :set other ($other + 1) }
  }
  :if ([:len $mine] > 0) do={
    :if ([$cfmRead $fn] = $nc) do={ $cfmWrite $fn $c } else={
      :local now [$cfmLeaseCut [$cfmRead $fn] vid=$vid name=$nm]
      :if ([:len $now] > 0) do={ $cfmWrite $fn $now }
    }
    :return [$fail ({%LEA043 m=$mine%})]
  }
  :put ("LEASE ok vlan=" . $vid . " name=" . $nm . " mac=" . $mc . " ip=" . (($nn->"addr") + $h))
  :foreach x in=($ck->"warn") do={ :if ([:typeof [:find $x (" " . $nm . ":")]] = "num") do={ :put ({%LEA007 x=$x%}) } }
  :if ($other > 0) do={
    :put ("RELEASE no (" . $other . {%LEA008%})
  } else={
    :put ("RELEASE " . [$cfmLeaseRelease [:tostr $release] ("lease: " . $nm . " (VLAN " . $vid . ")")])
  }
  :if ([:tostr $acme] = "yes") do={
    :local dom [:tostr ($cfmG->"domain")]
    :local tg [:tostr ($cfmG->"lease"->"acme")]
    :local fq ([$cfmLower $nm] . "." . $dom)
    :if ([:len $tg] > 0) do={
      :put ("CNAME _acme-challenge." . $fq . ". CNAME " . $tg . ".")
    } else={
      :put ("CNAME _acme-challenge." . $fq . {%LEA009%})
    }
  }
  :put "RESULT ok"
  :return true
}

# Arguments as text ("add name=x vlan=177 …") -> $cfmLease. Only known keys, values without spaces; none of it is parsed
# or executed
:global cfmLeaseRun do={
  :global cfmLease
  :local s [:tostr $1]
  :local w ({}); :local cur ""
  :for i from=0 to=([:len $s] - 1) do={
    :local ch [:pick $s $i]
    :if ($ch = " " or $ch = "\t" or $ch = "\n" or $ch = "\r") do={ :if ([:len $cur] > 0) do={ :set ($w->[:len $w]) $cur; :set cur "" } } else={ :set cur ($cur . $ch) }
  }
  :if ([:len $cur] > 0) do={ :set ($w->[:len $w]) $cur }
  :if ([:len $w] = 0) do={ :put ("RESULT error: " . {%LEA044%}); :return false }
  :local a ({})
  :local keys ",name,vlan,mac,ip,wifi,allow,acme,release,"
  :for i from=1 to=([:len $w] - 1) do={
    :local t ($w->$i)
    :local p [:find $t "="]
    :if ([:typeof $p] != "num") do={ :put ("RESULT error: " . {%LEA045 t=$t%}); :return false }
    :local k [:pick $t 0 $p]; :local v [:pick $t ($p + 1) [:len $t]]
    :if (!($keys ~ ("," . $k . ","))) do={ :put ("RESULT error: " . {%LEA046 k=$k%}); :return false }
    :if (!($v ~ "^[A-Za-z0-9:._@*,-]*\$")) do={ :put ("RESULT error: " . $k . {%LEA010%}); :return false }
    :set ($a->$k) $v
  }
  :return [$cfmLease ($w->0) name=($a->"name") vlan=($a->"vlan") mac=($a->"mac") ip=($a->"ip") wifi=($a->"wifi") allow=($a->"allow") acme=($a->"acme") release=($a->"release")]
}

# Check of global.rsc lease (from $cfmCheck) -> {"err"=…;"warn"=…}
:global cfmCheckLease do={
  :global cfmG
  :local err ({}); :local warn ({})
  :local lc ($cfmG->"lease")
  :if ([:typeof $lc] = "array" and [:len $lc] > 0) do={
    :foreach k,x in=$lc do={ :if ($k != "from" and $k != "rest" and $k != "acme") do={ :set ($warn->[:len $warn]) ({%LEA011 k=$k%}) } }
    :if ([:len ($lc->"from")] = 0) do={ :set ($warn->[:len $warn]) {%LEA012%} }
    :foreach a in=($lc->"from") do={
      :local s [:tostr $a]; :local p [:find $s "/"]
      :if ([:typeof $p] = "num") do={ :set s [:pick $s 0 $p] }
      :if ([:typeof [:toip $s]] != "ip") do={ :set ($err->[:len $err]) ({%LEA013 a=$a%}) }
    }
    :local r [:tostr ($lc->"rest")]
    :if ([:len $r] > 0 and $r != "yes" and $r != "no") do={ :set ($err->[:len $err]) {%LEA014%} }
    :global cfmVaultGet
    :if ($r = "yes" and [:len [$cfmVaultGet "user.cfm-lease"]] = 0) do={ :set ($warn->[:len $warn]) {%LEA015%} }
    :if ($r = "yes" and [:len [:tostr ($cfmG->"services"->"www-ssl")]] = 0) do={ :set ($warn->[:len $warn]) {%LEA016%} }
    :local ok false
    :onerror e in={ :set ok ([:len [/file/get ($w . "/authorized_keys.cfm-lease") name]] > 0) } do={}
    :if (!$ok and $r != "yes") do={ :set ($warn->[:len $warn]) {%LEA017%} }
    :local tg [:tostr ($lc->"acme")]
    :if ([:len $tg] > 0 and !($tg ~ "^[A-Za-z0-9_.-]+\$")) do={ :set ($err->[:len $err]) {%LEA018%} }
  }
  :return ({"err"=$err;"warn"=$warn})
}
