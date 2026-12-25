# ============================================================
#de cfm – globale Parameter (alle Geräte); auf dem Manager in cfm/work/ bearbeiten, wirksam nach $cfmRelease
#de Alle Schlüssel: Admin-Guide 4.1
#de Doku: docs/de/admin-guide.md im Release-Archiv, github.com/langausd/mikrotik-fleetmanager
#de Passwörter nie hier, nur im Vault ($cfmSecret, Admin-Guide 6.3). Kommentare nur außerhalb des Arrays.
#en cfm – global parameters (all devices); edit on the manager in cfm/work/, takes effect after $cfmRelease
#en All keys: admin guide 4.1
#en Docs: docs/en/admin-guide.md in the release archive, github.com/langausd/mikrotik-fleetmanager
#en Never put passwords here, only in the vault ($cfmSecret, admin guide 6.3). Comments only outside the array.
# ============================================================
:global cfmG {
  "mgmtVlan"=10;
  "managers"={"192.168.10.2";"192.168.10.3"};
  "mgrPath"="cfm";
  "domain"="internal";
  "tz"="Europe/Berlin";
  "ntp"="192.168.10.1";
  "dns"="192.168.10.1";
  "syslog"="192.168.10.2";
  "syslogFormat"="syslog";
  "snmp"={};
  "logMemory"="info,!system";
  "wifiDebug"={};
  "interval"="15m";
  "reapply"="1d";
  "watchdog"="5m";
  "mgrTick"="10m";
  "ringSoak"={"30m";"2h"};
  "archiveKeep"=5;
  "pkgPath"="";
  "mgmtAccess"="mgmt";
  "mgmtExtra"={};
  "policy"={
    "mgmt"="*,*wan";
    "lan"="iot,guest,*wan";
    "iot"="*allow:iot-cloud";
    "guest"="*wan";
    "onboard"="*mtupdate"
  };
  "allow"={"iot-cloud"={"cloud.example.com";"203.0.113.10";"203.0.113.20:tcp/443,8883"}};
  "rosChannel"="stable";
  "rosMin"="7.22";
  "onboard"={"timeout"="60m";"mtHosts"={"upgrade.mikrotik.com";"download.mikrotik.com";"cdn.mikrotik.com"}};
  "users"={"netadmin"="full"};
  "adminUser"="disable";
  "sshHostKeys"="";
  "services"={"ssh"=22;"winbox"=8291};
  "capsmanApi"={"from"={};"ssl"="yes";"plain"="no"};
  "tls"={};
  "netbox"={};
  "lease"={};
  "hook"={"host"="";"user"="cfm"};
  "notify"={"url"="";"stale"="30m";"licWarn"="14d";"tlsWarn"="14d"};
  "ipv6"={"prefix"="";"ula"=""}
}
