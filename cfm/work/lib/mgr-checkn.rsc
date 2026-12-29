# ============================================================
# cfm lib/mgr-checkn.rsc – manager functions: network part of the check of the contents (WireGuard, VLANs)
#   $cfmCheckNet z=<zones>   checks wireguard.rsc (admin peers DR4.1/DR4.2, site coupling DR4.3, DynDNS DR4.4)
#                            and asymRouting in vlans.rsc (DR3.2, DR3.2.1 - networks compared with the sites)
#              [vrr=<router>]  VRRP IDs of the VLANs (DR1.6), vrr = a router with routerId (empty: without VRRP);
#                            capsmanApi (DU2.1, api-ssl DU2.1.1): addresses, user, password in the vault, ssl/plain/sslPort;
#                            IPv6 (DR5.1): global.rsc ipv6, vlans.rsc ipv6 (subnet IDs, isolate, VRRP)
#                            -> {"err"={..};"warn"={..}}
#   $cfmCheckDnsRec w=<work>  checks dns.rsc records (DN3.3): values (IPv4/IPv6/name), long form, names that
#                            leases.rsc, a device or a post.rsc already provides (RouterOS: "entry already exists")
#                            -> {"err"={..};"warn"={..}}
#   Only called from $cfmCheck (lib/mgr-check.rsc) after it has loaded the data. A file of its own because /file get
#   only reads ~60 KB (like lib/mgr-checkw.rsc, DM1.1); $cfmCheck loads it from the same state.
# ============================================================

:global cfmCheckNet do={
  :global cfmWg; :global cfmVlans; :global cfmG; :global cfmNet; :global cfmVaultGet; :global cfmTarget
  :local err ({}); :local warn ({})
  # WireGuard (peers count as zone mgmt): public key required, tunnel addresses unique, the own subnet must not overlap
  # with a VLAN from vlans.rsc (otherwise trouble with proxy ARP again)
  :local wgAddrs ({})
  :if ([:len ($cfmWg->"peers")] > 0 and [:len [:tostr ($cfmWg->"net")]] = 0) do={
    :set ($err->[:len $err]) ({%CHK001%})
  }
  :foreach vid,v in=$cfmVlans do={
    :local vn [:tostr (([$cfmNet $vid])->"net")]
    :if ([:len $vn] > 0 and $vn = [:tostr ($cfmWg->"net")]) do={ :set ($err->[:len $err]) ({%CHK002 vn=$vn vid=$vid%}) }
  }
  :foreach k,p in=($cfmWg->"peers") do={
    :if ([:len [:tostr ($p->"pubkey")]] = 0) do={ :set ($err->[:len $err]) ({%CHK003 k=$k%}) }
    :local ad [:tostr ($p->"addr")]
    :if ([:len $ad] = 0) do={ :set ($err->[:len $err]) ({%CHK004 k=$k%}) } else={
      :if ([:typeof ($wgAddrs->$ad)] != "nothing") do={ :set ($err->[:len $err]) ({%CHK005 k=$k ad=$ad ad2=($wgAddrs->$ad)%}) }
      :set ($wgAddrs->$ad) $k
    }
  }
  # Site coupling (DR4.3): name = zone name (lower case, not an existing zone), networks valid and foreign, port unique
  # per site (against listenPort as well), endpoint as name:port or IP:port, domain only with dns within the networks;
  # without pubkey only a warning (other side not set up yet), with via=wan none (DR4.3.2: through the internet router);
  # via only "wan", without effect once there is a pubkey (note: clean up the entry)
  :local sPorts ({})
  :local lp [:tostr ($cfmWg->"listenPort")]
  :if ([:len ($cfmWg->"peers")] > 0 and [:len $lp] > 0) do={ :set ($sPorts->$lp) "listenPort" }
  :local cidrOk do={ :local x [:tostr $1]; :local sl [:find $x "/"]; :if ([:typeof $sl] = "nil") do={ :return false }; :local pf [:tonum [:pick $x ($sl + 1) [:len $x]]]; :return ([:typeof [:toip [:pick $x 0 $sl]]] = "ip" and [:typeof $pf] = "num" and $pf >= 0 and $pf <= 32) }
  :foreach sn,sd in=($cfmWg->"sites") do={
    :local sw ({%CHK006 sn=$sn%})
    :if (!($sn ~ "^[a-z0-9]([a-z0-9-]*[a-z0-9])?\$")) do={ :set ($err->[:len $err]) ({%CHK007 sw=$sw%}) }
    :if ([:typeof ($z->$sn)] != "nothing" or $sn = "wan" or $sn = "mtupdate") do={ :set ($err->[:len $err]) ({%CHK008 sw=$sw%}) }
    :foreach k,v in=$sd do={ :if (!($k ~ "^(pubkey|endpoint|port|nets|domain|dns|via)\$")) do={ :set ($warn->[:len $warn]) ({%CHK009 sw=$sw k=$k%}) } }
    :local via [:tostr ($sd->"via")]
    :if ([:len $via] > 0 and $via != "wan") do={ :set ($err->[:len $err]) ({%CHK233 sw=$sw via=$via%}) }
    :if ([:len [:tostr ($sd->"pubkey")]] = 0) do={
      :if ($via != "wan") do={ :set ($warn->[:len $warn]) ({%CHK010 sw=$sw%}) }
    } else={
      :if ($via = "wan") do={ :set ($warn->[:len $warn]) ({%CHK234 sw=$sw%}) }
    }
    :if ([:len ($sd->"nets")] = 0) do={ :set ($err->[:len $err]) ({%CHK011 sw=$sw%}) }
    :foreach n in=($sd->"nets") do={
      :if (![$cidrOk $n]) do={ :set ($err->[:len $err]) ({%CHK012 sw=$sw n=$n%}) } else={
        :foreach vid,v in=$cfmVlans do={ :if ([:tostr (([$cfmNet $vid])->"net")] = [:tostr $n]) do={ :set ($err->[:len $err]) ({%CHK013 sw=$sw n=$n vid=$vid%}) } }
        :if ([:tostr $n] = [:tostr ($cfmWg->"net")]) do={ :set ($err->[:len $err]) ({%CHK014 sw=$sw n=$n%}) }
      }
    }
    :local sp [:tostr ($sd->"port")]
    :if ([:len $sp] = 0) do={ :set sp "13232" }
    :if (!($sp ~ "^[0-9]+\$")) do={ :set ($err->[:len $err]) ({%CHK015 sw=$sw sp=$sp%}) } else={
      :if ([:typeof ($sPorts->$sp)] != "nothing") do={ :set ($err->[:len $err]) ({%CHK016 sw=$sw sp=$sp sp2=($sPorts->$sp)%}) }
      :set ($sPorts->$sp) $sn
    }
    :local ep [:tostr ($sd->"endpoint")]
    :if ([:len $ep] > 0) do={
      :local c [:find $ep ":"]
      :if ([:typeof $c] = "nil") do={ :set ($warn->[:len $warn]) ({%CHK017 sw=$sw%}) } else={
        :local eh [:pick $ep 0 $c]
        :if (!([:pick $ep ($c + 1) [:len $ep]] ~ "^[0-9]+\$")) do={ :set ($err->[:len $err]) ({%CHK018 sw=$sw ep=$ep%}) }
        :if ([:typeof [:toip $eh]] != "ip" and !($eh ~ "^[A-Za-z0-9_-]+(\\.[A-Za-z0-9_-]+)+\\.?\$")) do={ :set ($err->[:len $err]) ({%CHK019 sw=$sw ep=$ep%}) }
      }
    } else={ :set ($warn->[:len $warn]) ({%CHK020 sw=$sw%}) }
    :local sdom [:tostr ($sd->"domain")]
    :local sdns [:tostr ($sd->"dns")]
    :if ([:len $sdom] > 0) do={
      :if (!($sdom ~ "^[A-Za-z0-9_-]+(\\.[A-Za-z0-9_-]+)+\\.?\$")) do={ :set ($err->[:len $err]) ({%CHK021 sw=$sw sdom=$sdom%}) }
      :if ([:len $sdns] = 0) do={ :set ($err->[:len $err]) ({%CHK022 sw=$sw%}) }
      :if ($sdom = [:tostr ($cfmG->"domain")]) do={ :set ($err->[:len $err]) ({%CHK023 sw=$sw%}) }
    }
    :if ([:len $sdns] > 0 and [:typeof [:toip $sdns]] != "ip") do={ :set ($err->[:len $err]) ({%CHK024 sw=$sw sdns=$sdns%}) }
  }
  # DynDNS (DR4.4): self.ddns type dyndns2 (url, name), cloud or api (reserved)
  :local sf ($cfmWg->"self")
  :if ([:typeof $sf] = "array") do={
    :foreach k,v in=$sf do={ :if (!($k ~ "^(name|ddns)\$")) do={ :set ($warn->[:len $warn]) ({%CHK025 k=$k%}) } }
    :local dd ($sf->"ddns")
    :if ([:typeof $dd] = "array") do={
      :local dw {%CHK026%}
      :foreach k,v in=$dd do={ :if (!($k ~ "^(type|url|name|ipUrl|interval)\$")) do={ :set ($warn->[:len $warn]) ({%CHK027 dw=$dw k=$k%}) } }
      :local dt [:tostr ($dd->"type")]
      :if ([:len $dt] > 0 and !($dt ~ "^(dyndns2|cloud|api)\$")) do={ :set ($err->[:len $err]) ({%CHK028 dw=$dw dt=$dt%}) }
      :if ($dt = "dyndns2") do={
        :if (!([:tostr ($dd->"url")] ~ "^https?://")) do={ :set ($err->[:len $err]) ({%CHK029 dw=$dw%}) }
        :if ([:len [:tostr ($dd->"name")]] = 0) do={ :set ($err->[:len $err]) ({%CHK030 dw=$dw%}) }
        :if ([:len [$cfmVaultGet "ddns.auth"]] = 0) do={ :set ($warn->[:len $warn]) ({%CHK031 dw=$dw%}) }
        :local iu [:tostr ($dd->"ipUrl")]
        :if ([:len $iu] > 0 and !($iu ~ "^https?://")) do={ :set ($err->[:len $err]) ({%CHK032 dw=$dw%}) }
        :local di [:tostr ($dd->"interval")]
        :if ([:len $di] > 0 and [:typeof [:totime $di]] != "time") do={ :set ($err->[:len $err]) ({%CHK033 dw=$dw di=$di%}) }
      }
      :if ($dt = "api") do={ :set ($warn->[:len $warn]) ({%CHK034 dw=$dw%}) }
      :if ($dt = "cloud" and [:len ($cfmWg->"sites")] > 0 and [:len [:tostr $vrr]] > 0) do={ :set ($warn->[:len $warn]) ({%CHK035 dw=$dw%}) }
    }
  }
  # Asymmetric routing (DR3.2, DR3.2.1): "internet" and/or networks behind the internet router, as a value or a list.
  # "internet" runs without conntrack - with NAT for the zone the routers do not set notrack (warning, host files may
  # override the policy), NTP redirect and limit have no effect on it or only on the upload. The routers leave out a
  # network that a site tunnel with a pubkey carries (warning: clean up the entry)
  :foreach vid,v in=$cfmVlans do={
    :local ar ($v->"asymRouting")
    :if ([:typeof $ar] != "array") do={ :local a1 [:tostr $ar]; :set ar ({}); :if ([:len $a1] > 0) do={ :set ($ar->0) $a1 } }
    :if ([:len $ar] > 0) do={
      :local vw ({%CHK036 vid=$vid%})
      :local inet false
      :foreach a in=$ar do={
        :local as [:tostr $a]
        :if ($as = "internet") do={ :set inet true } else={
          :if (![$cidrOk $as]) do={ :set ($err->[:len $err]) ({%CHK037 vw=$vw as=$as%}) } else={
            :foreach vid2,v2 in=$cfmVlans do={ :if ([:tostr (([$cfmNet $vid2])->"net")] = $as) do={ :set ($err->[:len $err]) ({%CHK038 vw=$vw as=$as vid2=$vid2%}) } }
            :if ($as = [:tostr ($cfmWg->"net")]) do={ :set ($err->[:len $err]) ({%CHK039 vw=$vw as=$as%}) }
            :foreach sn,sd in=($cfmWg->"sites") do={
              :foreach n in=($sd->"nets") do={
                :if ([:tostr $n] = $as and [:len [:tostr ($sd->"pubkey")]] > 0) do={ :set ($warn->[:len $warn]) ({%CHK040 vw=$vw as=$as sn=$sn%}) }
              }
            }
          }
        }
      }
      :if ([:tostr ($v->"l3")] = "no") do={ :set ($warn->[:len $warn]) ({%CHK041 vw=$vw%}) }
      :if ([:len [:tostr ($v->"limit")]] > 0 or [:len [:tostr ($v->"limitClient")]] > 0) do={ :set ($warn->[:len $warn]) ({%CHK042 vw=$vw%}) }
      :if ($inet) do={
        :if ([:tostr ($v->"ntp")] = "redirect") do={ :set ($warn->[:len $warn]) ({%CHK043 vw=$vw%}) }
        :local z [:tostr ($v->"zone")]
        :foreach t0 in=[:toarray ($cfmG->"policy"->$z)] do={
          :local pt [$cfmTarget $t0]
          :if ([:len [:tostr ($pt->"nat")]] > 0) do={ :set ($warn->[:len $warn]) ({%CHK044 vw=$vw z=$z t0=$t0%}) }
        }
      }
    }
  }
  # VRRP IDs (TODO 98): with routerId the role router takes the VID as VRRP ID, above 255 the key vrid - if it is
  # missing, the apply fails (rollback). Unique so that the virtual MAC (00:00:5E:00:01:<vrid>) stays different per VLAN
  # on the shared bridge. Above 255 there is no default network: without net neither address nor VRRP
  :local vids ({})
  :local vrN [:tostr $vrr]
  :foreach vid,v in=$cfmVlans do={
    :if ([:tostr ($v->"l3")] != "no") do={
      :local vw ({%CHK045 vid=$vid%})
      :local big ([:tonum $vid] > 255)
      :if ($big and [:len [:tostr ($v->"net")]] = 0) do={ :set ($err->[:len $err]) ({%CHK046 vw=$vw%}) }
      :local vr [:tostr ($v->"vrid")]
      :local id [:tonum $vid]
      :if ([:len $vr] > 0) do={
        :local x [:tonum $vr]
        :if ([:typeof $x] != "num" or $x < 1 or $x > 255) do={ :set ($err->[:len $err]) ($vw . "vrid " . $vr . " (1-255)"); :set x "" }
        :if ($big) do={ :set id $x } else={ :set ($warn->[:len $warn]) ({%CHK047 vw=$vw%}) }
      } else={ :if ($big) do={ :set id "" } }
      :if ([:len $vrN] > 0 and [:len ([$cfmNet $vid]->"net")] > 0) do={
        :if ($big and [:len $vr] = 0) do={ :set ($err->[:len $err]) ({%CHK048 vw=$vw vrN=$vrN%}) }
        :if ([:typeof $id] = "num") do={
          :if ([:typeof ($vids->[:tostr $id])] != "nothing") do={ :set ($err->[:len $err]) ({%CHK049 vw=$vw id=$id id2=($vids->[:tostr $id])%}) }
          :set ($vids->[:tostr $id]) $vid
        }
      }
    }
  }
  # IPv6 (TODO 13, DR5.1): global.rsc ipv6.prefix/ula, vlans.rsc ipv6 = "yes" (subnet ID = VID) or 1-4 hex digits
  :local p6 [:tostr ($cfmG->"ipv6"->"prefix")]
  :local u6 [:tostr ($cfmG->"ipv6"->"ula")]
  :local pl 64
  :if ([:len $p6] > 0) do={
    :local sl [:find $p6 "/"]
    :if ([:typeof $sl] = "nil") do={ :set pl "" } else={
      :set pl [:tonum [:pick $p6 ($sl + 1) [:len $p6]]]
      :if ([:typeof [:toip6 [:pick $p6 0 $sl]]] != "ip6") do={ :set pl "" }
    }
    :if ([:typeof $pl] != "num" or $pl < 16 or $pl > 64) do={ :set ($err->[:len $err]) ({%CHK050 p6=$p6%}); :set pl 64 }
  }
  :if ([:len $u6] > 0) do={
    :local sl [:find $u6 "/"]
    :local ok ([:typeof $sl] != "nil")
    :if ($ok) do={ :set ok ([:typeof [:toip6 [:pick $u6 0 $sl]]] = "ip6" and [:pick $u6 ($sl + 1) [:len $u6]] = "48" and [:pick $u6 0 2] ~ "^[fF][dD]") }
    :if (!$ok) do={ :set ($err->[:len $err]) ({%CHK051 u6=$u6%}) }
  }
  :local sids ({})
  :local v6 false
  :foreach vid,v in=$cfmVlans do={
    :local i6 [:tostr ($v->"ipv6")]
    :if ([:len $i6] > 0 and $i6 != "no") do={
      :local vw ({%CHK052 vid=$vid%})
      :local sid $i6
      :if ($i6 = "yes") do={ :set sid $vid }
      :if ([:tostr ($v->"l3")] = "no") do={ :set ($warn->[:len $warn]) ({%CHK053 vw=$vw%}) } else={
        :set v6 true
        :if (!($sid ~ "^[0-9a-fA-F]{1,4}\$")) do={ :set ($err->[:len $err]) ({%CHK054 vw=$vw i6=$i6%}) } else={
          :local n [:tonum ("0x" . $sid)]
          :if ($pl < 64 and $n >= (1 << (64 - $pl))) do={ :set ($err->[:len $err]) ({%CHK055 vw=$vw sid=$sid p6=$p6 pl=(64 - $pl)%}) }
          :if ($pl = 64 and $n > 0 and [:len $p6] > 0) do={ :set ($err->[:len $err]) ({%CHK056 vw=$vw%}) }
          :if ([:typeof ($sids->[:tostr $n])] != "nothing") do={ :set ($err->[:len $err]) ({%CHK057 vw=$vw sid=$sid n=($sids->[:tostr $n])%}) }
          :set ($sids->[:tostr $n]) $vid
        }
        :if ([:tostr ($v->"isolate")] = "yes") do={ :set ($err->[:len $err]) ({%CHK058 vw=$vw%}) }
      }
    }
  }
  :if ($v6 and [:len $p6] = 0 and [:len $u6] = 0) do={ :set ($warn->[:len $warn]) {%CHK059%} }
  :if ($v6 and [:len $vrN] > 0) do={ :set ($warn->[:len $warn]) ({%CHK060 vrN=$vrN%}) }
  # Host keys (DS1.5.1): "sshHostKeys"="pin" needs a manager with a host key for every address in managers - otherwise
  # the release would cut the devices off from the manager
  :local shk [:tostr ($cfmG->"sshHostKeys")]
  # "pin" becomes the default in a later release (DS1.5.2, TODO 130): warn until the site decides, "off" is a decision
  :if ([:len $shk] = 0) do={ :set ($warn->[:len $warn]) {%CHK248%} }
  :if ([:len $shk] > 0 and $shk != "pin" and $shk != "off") do={ :set ($err->[:len $err]) ({%CHK239 shk=$shk%}) }
  :local hhk [:tostr ($cfmG->"hook"->"hostKey")]
  :if ([:len $hhk] > 0 and !($hhk ~ "^ssh-[a-z0-9-]+ [A-Za-z0-9+/=]+\$")) do={ :set ($err->[:len $err]) {%CHK240%} }
  :if ($shk = "pin") do={
    :global cfmInvLoad; :global cfmHostKey
    :local inv [$cfmInvLoad]
    # without a key only this address is unusable (e.g. backup manager not adopted yet); the devices would only be cut
    # off without any
    :local kn 0
    :foreach ip in=($cfmG->"managers") do={
      :local k ""
      :foreach n,d in=$inv do={ :if ([:tostr ($d->"ip")] = [:tostr $ip] and ("," . [:tostr ($d->"role")] . ",") ~ ",manager") do={ :set k [$cfmHostKey name=$n] } }
      :if ([:len $k] = 0) do={ :set ($warn->[:len $warn]) ({%CHK244 ip=$ip%}) } else={ :set kn ($kn + 1) }
    }
    :if ($kn = 0) do={ :set ($err->[:len $err]) {%CHK241%} }
    :foreach n,d in=$inv do={ :if (("," . [:tostr ($d->"role")] . ",") ~ ",manager" and [:len [$cfmVaultGet ("hostkey." . $n)]] = 0) do={ :set ($warn->[:len $warn]) ({%CHK242 n=$n%}) } }
    :if ([:len [:tostr ($cfmG->"hook"->"host")]] > 0 and [:len $hhk] = 0) do={ :set ($warn->[:len $warn]) {%CHK243%} }
  }
  # API access on the CAPsMAN (DU2.1): addresses valid, password in the vault
  :local capi ($cfmG->"capsmanApi")
  :if ([:typeof $capi] = "array") do={
    :if ([:len ($capi->"from")] > 0) do={
      :foreach a in=($capi->"from") do={
        :local ip [:tostr $a]
        :if ([:typeof [:find $ip "/"]] != "nil") do={ :set ip [:pick $ip 0 [:find $ip "/"]] }
        :if ([:typeof [:toip $ip]] != "ip") do={ :set ($err->[:len $err]) ({%CHK196 a=$a%}) }
      }
      :local au [:tostr ($capi->"user")]
      :if ([:len $au] = 0) do={ :set au "homeassistant" }
      :if ([:typeof ($cfmG->"users"->$au)] != "nothing") do={ :set ($err->[:len $err]) ({%CHK197 au=$au%}) }
      :if ([:len [$cfmVaultGet ("user." . $au)]] = 0) do={ :set ($warn->[:len $warn]) ({%CHK198 au=$au%}) }
      # api-ssl (DU2.1.1): without ssl the password goes over the network unencrypted at login
      :local cs [:tostr ($capi->"ssl")]
      :if ([:len $cs] > 0 and !($cs ~ "^(yes|no)\$")) do={ :set ($err->[:len $err]) ({%CHK245 cs=$cs%}) }
      :if ($cs != "yes") do={
        :set ($warn->[:len $warn]) {%CHK246%}
        :if ([:len [:tostr ($capi->"plain")]] > 0) do={ :set ($warn->[:len $warn]) {%CHK247%} }
      }
      :local csp [:tostr ($capi->"sslPort")]
      :if ([:len $csp] > 0 and !($csp ~ "^[0-9]+\$")) do={ :set ($err->[:len $err]) ({%CHK238 csp=$csp%}) }
    }
  }
  :return ({"err"=$err;"warn"=$warn})
}

# Own DNS entries (DN3.3): interpreted the same way as in lib/base.dnsrec.rsc. A name that the router role (lease,
# device) or a post.rsc already creates would make the apply fail with "entry already exists" -> error.
:global cfmCheckDnsRec do={
  :global cfmDns; :global cfmG; :global cfmLeases; :global cfmInvLoad; :global cfmLower
  :local err ({}); :local warn ({})
  :local dn "dns.rsc records: "
  :local dom [:tostr ($cfmG->"domain")]
  :local hOk do={ :return ([:tostr $1] ~ "^[A-Za-z0-9_*]([A-Za-z0-9_-]*[A-Za-z0-9_])?(\\.[A-Za-z0-9_-]+)*\\.?\$") }
  :local recs ($cfmDns->"records")
  :if ([:typeof $recs] != "array") do={
    :if ([:typeof $recs] != "nothing") do={ :set ($err->[:len $err]) ({%CHK221 dn=$dn%}) }
    :return ({"err"=$err;"warn"=$warn})
  }
  # Names that the router role already creates (leases.rsc, devices) - lower case, with domain
  :local taken ({})
  :foreach vid,lv in=$cfmLeases do={ :foreach ln,ld in=$lv do={ :set ($taken->[$cfmLower ($ln . "." . $dom)]) ({%CHK224 ln=$ln%}) } }
  :foreach hn,hd in=[$cfmInvLoad] do={ :set ($taken->[$cfmLower ($hn . "." . $dom)]) ({%CHK225 hn=$hn%}) }
  :foreach nm,x in=$recs do={
    :local name [:tostr $nm]
    :if (![$hOk $name]) do={ :set ($err->[:len $err]) ({%CHK222 dn=$dn v=$name%}) }
    :if ([:typeof [:find $name "."]] = "nil" and [:len $dom] > 0) do={ :set name ($name . "." . $dom) }
    :if ([:typeof ($taken->[$cfmLower $name])] != "nothing") do={ :set ($err->[:len $err]) ({%CHK223 dn=$dn name=$name src=($taken->[$cfmLower $name])%}) }
    :local vals ({})
    :local long false
    :if ([:typeof $x] = "array") do={ :foreach f in={"a";"aaaa";"cname"} do={ :if ([:typeof ($x->$f)] != "nothing") do={ :set long true } } }
    :if ($long) do={
      :foreach k,v in=$x do={ :if (!($k ~ "^(a|aaaa|cname|ttl|sub)\$")) do={ :set ($warn->[:len $warn]) ({%CHK226 dn=$dn name=$name k=$k%}) } }
      :foreach f in={"a";"aaaa";"cname"} do={
        :local y ($x->$f)
        :if ([:typeof $y] = "array") do={ :foreach z in=$y do={ :set ($vals->[:len $vals]) ({$f;[:tostr $z]}) } } else={ :if ([:len [:tostr $y]] > 0) do={ :set ($vals->[:len $vals]) ({$f;[:tostr $y]}) } }
      }
      :local tt [:tostr ($x->"ttl")]
      :if ([:len $tt] > 0 and [:typeof [:totime $tt]] != "time") do={ :set ($err->[:len $err]) ({%CHK227 dn=$dn name=$name v=$tt%}) }
      :local sb [:tostr ($x->"sub")]
      :if ([:len $sb] > 0 and $sb != "yes" and $sb != "no") do={ :set ($err->[:len $err]) ({%CHK227 dn=$dn name=$name v=$sb%}) }
    } else={
      :if ([:typeof $x] = "array") do={ :foreach z in=$x do={ :set ($vals->[:len $vals]) ({"";[:tostr $z]}) } } else={ :set ($vals->[:len $vals]) ({"";[:tostr $x]}) }
    }
    :if ([:len $vals] = 0) do={ :set ($err->[:len $err]) ({%CHK221 dn=$dn%}) }
    :local hasC false; :local hasA false
    :foreach e in=$vals do={
      :local f ($e->0); :local v ($e->1)
      :local t "CNAME"
      :if ([:typeof [:toip $v]] = "ip") do={ :set t "A" } else={ :if ([:typeof [:toip6 $v]] = "ip6") do={ :set t "AAAA" } }
      :if ($t = "CNAME") do={ :set hasC true; :if (![$hOk $v] or [:typeof [:find $v "*"]] != "nil") do={ :set ($err->[:len $err]) ({%CHK222 dn=$dn v=$v%}) } } else={ :set hasA true }
      # RouterOS does not accept 0.0.0.0 and :: ("bad A data", lab 7.24.5/7.25.2): the apply would fail
      :if ([:tostr [:toip $v]] = "0.0.0.0" or [:tostr [:toip6 $v]] = "::") do={ :set ($err->[:len $err]) ({%CHK232 dn=$dn name=$name v=$v%}) }
      :if ([:len $f] > 0 and $f != [$cfmLower $t]) do={ :set ($err->[:len $err]) ({%CHK228 dn=$dn name=$name f=$f v=$v%}) }
    }
    # a CNAME excludes other entries of the same name (RFC 1034)
    :if ($hasC and ($hasA or [:len $vals] > 1)) do={ :set ($err->[:len $err]) ({%CHK229 dn=$dn name=$name%}) }
    # post.rsc with an entry of its own for this name
    :foreach f in=[/file/find where name~("^" . $w . "/hosts/[^/]+\\.post\\.rsc\$")] do={
      :local c [/file/get $f contents]
      :if ([:typeof [:find $c "/ip/dns/static"]] != "nil" and [:typeof [:find $c ("\"name\"=\"" . $name . "\"")]] != "nil") do={
        :local fn [/file/get $f name]
        :set ($err->[:len $err]) ({%CHK230 dn=$dn name=$name f=[:pick $fn ([:len $w] + 1) [:len $fn]]%})
      }
    }
  }
  :return ({"err"=$err;"warn"=$warn})
}
