# ============================================================
# cfm lib/base.snmp.rsc – Feature-Modul der Rolle base (DG4.6): SNMPv3 nur lesend für LibreNMS (TODO 54, DU4.3)
# base lädt es per $cfmFeat nur mit snmp.from in global.rsc. authPriv, nur von snmp.from (die MGMT-Adresse
# des Servers; der input-Block lässt das MGMT-Netz ohnehin durch). Passwörter NUR im Vault (snmp.auth,
# snmp.priv), per Secret-Push; bis dahin Zufallswerte. Die Standard-Community public (v1/v2c ohne Passwort, von
# überall) lässt sich nicht löschen, sie wird abgeschaltet. Ohne snmp räumt die GC die Community weg, /snmp
# selbst bleibt unangetastet.
# ============================================================
:global cfmG; :global cfmHost; :global cfmDry
:global cfmEnsure; :global cfmSet; :global cfmLog; :global cfmWarn
:local snmp ($cfmG->"snmp")
:local su [:tostr ($snmp->"user")]
:if ([:len $su] = 0) do={ :set su "librenms" }
:local sa [:tostr ($snmp->"auth")]
:if ([:len $sa] = 0) do={ :set sa "SHA256" }
# RouterOS liest Hostadressen als x.x.x.x/32 zurück
:local sf ({})
:foreach a in=($snmp->"from") do={
  :local x [:tostr $a]
  :if ([:typeof [:find $x "/"]] = "nil") do={ :set x ($x . "/32") }
  :set ($sf->[:len $sf]) $x
}
:local loc [:tostr ($cfmHost->"location")]
:if ([:len $loc] = 0) do={ :set loc [:tostr ($snmp->"location")] }
:local rc "abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"
# SHA256/SHA384/SHA512 kennt /snmp/community erst ab RouterOS 7.25 (Labor 2026-12-07: 7.23.1, 7.24, 7.24.2 nur MD5
# und SHA1). Älter: Community weglassen statt Apply-Fehler und Rollback (Hardware 2026-12-07, hEX S mit 7.23.1 in einer
# Neustart-Schleife); SNMP fehlt dann bis zum RouterOS-Update, die Standard-Community bleibt trotzdem aus.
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
  # 7.25rc1 → "25rc1": nur die Ziffern vorn
  :local k 0
  :while ($k < [:len $mn] and [:pick $mn $k ($k + 1)] ~ "[0-9]") do={ :set k ($k + 1) }
  :set mn [:tonum [:pick $mn 0 $k]]
  :if ($mj < 7 or ($mj = 7 and $mn < 25)) do={
    :set ok false
    $cfmWarn ({%XSN002 sa=$sa rv=$rv%})
  }
}
# Neu angelegt (erster Rollout, anderer user) trägt sie Zufallspasswörter: Secret-Push anfordern (SV 0)
:if ($ok and [:len [/snmp/community/find where name=$su]] = 0 and $cfmDry != true) do={
  :onerror e in={ /ppp/secret/set [find where name="cfm:key"] comment="cfm-sys:key sv=0" } do={}
  $cfmLog ({%XSN001 su=$su%})
}
:if ($ok) do={
  $cfmEnsure m="/snmp/community" k=("snmp:" . $su) n=({"name"=$su}) p=({"name"=$su;"addresses"=$sf;"security"="private";"authentication-protocol"=$sa;"encryption-protocol"="AES";"read-access"="yes";"write-access"="no"}) a=({"authentication-password"=[:rndstr length=32 from=$rc];"encryption-password"=[:rndstr length=32 from=$rc]})
}
$cfmSet m="/snmp/community" n=({"default"=true}) p=({"disabled"="yes"})
$cfmSet m="/snmp" p=({"enabled"="yes";"contact"=[:tostr ($snmp->"contact")];"location"=$loc})
