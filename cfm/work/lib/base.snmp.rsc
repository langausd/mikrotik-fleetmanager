# ============================================================
# cfm lib/base.snmp.rsc – feature module of the role base (DG4.6): SNMPv3, read-only, for LibreNMS (TODO 54, DU4.3)
# base only loads it with $cfmFeat if snmp.from is set in global.rsc. authPriv, only from snmp.from (the management
# address of the server; the input block lets the management network pass anyway). Passwords ONLY in the vault
# (snmp.auth, snmp.priv), by secret push; random values until then. The default community public (v1/v2c without a
# password, from everywhere) cannot be deleted, it is disabled. Without snmp the GC removes the community, /snmp itself
# stays untouched.
# ============================================================
:global cfmG; :global cfmHost; :global cfmDry
:global cfmEnsure; :global cfmSet; :global cfmLog; :global cfmWarn
:local snmp ($cfmG->"snmp")
:local su [:tostr ($snmp->"user")]
:if ([:len $su] = 0) do={ :set su "librenms" }
:local sa [:tostr ($snmp->"auth")]
:if ([:len $sa] = 0) do={ :set sa "SHA256" }
# RouterOS returns host addresses as x.x.x.x/32
:local sf ({})
:foreach a in=($snmp->"from") do={
  :local x [:tostr $a]
  :if ([:typeof [:find $x "/"]] = "nil") do={ :set x ($x . "/32") }
  :set ($sf->[:len $sf]) $x
}
:local loc [:tostr ($cfmHost->"location")]
:if ([:len $loc] = 0) do={ :set loc [:tostr ($snmp->"location")] }
:local rc "abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"
# /snmp/community only knows SHA256/SHA384/SHA512 from RouterOS 7.25 on (lab 2026-12-07: 7.23.1, 7.24, 7.24.2 only MD5
# and SHA1). Older: leave out the community instead of an apply error and a rollback (hardware 2026-12-07, hEX S with
# 7.23.1 in a reboot loop); SNMP is then missing until the RouterOS update, the default community stays off
# nevertheless.
:local ok true
:if ($sa ~ "^SHA(256|384|512)\$") do={
  :local rv [/system/resource/get version]
  :local d1 [:find $rv "."]
  :local mj [:tonum [:pick $rv 0 $d1]]
  :local mn [:pick $rv ($d1 + 1) [:len $rv]]
  :local d2 [:find $mn "."]
  :if ([:typeof $d2] = "nil") do={ :set d2 [:find $mn " "] }
  :if ([:typeof $d2] = "nil") do={ :set d2 [:len $mn] }
  :set mn [:pick $mn 0 $d2]
  # 7.25rc1 → "25rc1": only the digits at the front
  :local k 0
  :while ($k < [:len $mn] and [:pick $mn $k ($k + 1)] ~ "[0-9]") do={ :set k ($k + 1) }
  :set mn [:tonum [:pick $mn 0 $k]]
  :if ($mj < 7 or ($mj = 7 and $mn < 25)) do={
    :set ok false
    $cfmWarn ({%XSN002 sa=$sa rv=$rv%})
  }
}
# Newly created (first rollout, another user) it has random passwords: request a secret push (SV 0)
:if ($ok and [:len [/snmp/community/find where name=$su]] = 0 and $cfmDry != true) do={
  :onerror e in={ /ppp/secret/set [find where name="cfm:key"] comment="cfm-sys:key sv=0" } do={}
  $cfmLog ({%XSN001 su=$su%})
}
:if ($ok) do={
  $cfmEnsure m="/snmp/community" k=("snmp:" . $su) n=({"name"=$su}) p=({"name"=$su;"addresses"=$sf;"security"="private";"authentication-protocol"=$sa;"encryption-protocol"="AES";"read-access"="yes";"write-access"="no"}) a=({"authentication-password"=[:rndstr length=32 from=$rc];"encryption-password"=[:rndstr length=32 from=$rc]})
}
$cfmSet m="/snmp/community" n=({"default"=true}) p=({"disabled"="yes"})
$cfmSet m="/snmp" p=({"enabled"="yes";"contact"=[:tostr ($snmp->"contact")];"location"=$loc})
