# ============================================================
# cfm lib/mgr-core.rsc – Manager-Funktionen: Kern
# Die Manager-Funktionen liegen in lib/mgr-*.rsc (je Datei < 60 KB, Grenze von /file get).
# Jede Datei wird als Skript cfm-mgr-<modul> installiert; das Skript cfm-mgr lädt alle, danach jedes Modul aus
# work/lib/, das davon abweicht oder neu ist ($cfmMgrFromWork, DM1.4; nicht nach einem Rollback auf dem Manager).
#   mgr-core     Hilfsfunktionen, Daten, Release/Ringe, Archiv, Push, Status, Audit
#   mgr-vault    Vault, Secrets und Secret-Push, Identitätsprüfung, Geräteschlüssel ($cfmRekey)
#   mgr-check    inhaltliche Prüfung von work/ ($cfmCheck)
#   mgr-checkw   WLAN-Teil der Prüfung ($cfmCheckWifi, lädt $cfmCheck aus demselben Stand nach)
#   mgr-show     effektive Konfiguration ($cfmShow), Probelauf ($cfmPlan), Unterschiede zweier Stände ($cfmDiff), Messwerte je Gerät ($cfmPerf)
#   mgr-enroll   Geräte aufnehmen, Bootstrap-Datei, Manager-Schlüssel verteilen
#   mgr-onboard  Onboarding per Push in die Werks-Config
#   mgr-ros      RouterOS-Pakete und -Updates ($cfmUpgrade)
#   mgr-net      Verkabelung per LLDP ($cfmLinks, Netzplan), WLAN-Kanäle ($cfmChannels), Gerätesuche
#   mgr-scan     Kanal-Scan der APs mit Pin-Vorschlag ($cfmWifiScan; 2,4 GHz)
#   mgr-scan5    Vorschlag 5/6 GHz mit Breite ($cfmScanPlan), DFS beim Scan (CAC abwarten, TODO 104)
#   mgr-sniff    Mitschnitt einzelner Geräte auf einem Router, Abholung im Tick ($cfmSniff, DU2.3)
#   mgr-auto     Automatik (Scheduler cfm-mgr-tick), Spiegel des Backups, Beförderung
#   mgr-notify   Benachrichtigungen per HTTP-POST bei Zustandswechseln (DU4.1)
#   mgr-netbox   Soll-Daten als JSON für den NetBox-Abgleich ($cfmNetbox, TODO 55)
#   mgr-lease    feste Leases von außen eintragen ($cfmLease, Skript cfm-lease, DN1.3)
#   mgr-version  Version des Frameworks ($cfmVersion, von tools/upload-seed.sh ergänzt)
#   mgr-mf       Manifest-Regeln (welche Dateien ein Gerät bekommt); lädt $cfmManifests aus der
#                jeweiligen Version (DG2.5)
# Die Module hängen nur beim Aufruf voneinander ab (:global in den Funktionen), die
# Ladereihenfolge ist daher egal.
#
# Laden im Terminal des Managers:  /system script run cfm-mgr
#
#   $cfmRelease [msg="..."] [force=yes]  work/ prüfen -> archive/v<N> -> Ring 0 -> Push
#                                      (force=yes: trotz Fehlern der inhaltlichen Prüfung)
#   $cfmCheck [quiet=yes]              inhaltliche Prüfung von work/ (läuft auch beim Release), gibt
#                                      Warnungen, Fehler und "N Fehler, M Warnungen" aus
#   $cfmPlan host=<n>                  Probelauf: was würde ein Release von work/ ändern?
#   $cfmPlan host=<n> from=<verz> role=<rollen>   dasselbe für einen anderen Stand (<mgrPath>/<verz>/)
#                                      und/oder andere Rollen, z.B. das Zielbild eines Umbaus
#   $cfmPromote [ring=1|2]             Version des vorigen Rings freigeben
#   $cfmRollback ver=<N> [all=yes]     alten Stand als neue Version freigeben
#   $cfmStatus [color=no]              Flottenübersicht (Kopfzeile fett; color=no ohne ANSI-Escapes, DU1.6)
#                                      erste Zeile: Version des Frameworks ($cfmVersion), Releases, Vault
#   $cfmEnroll name=<n> ip=<ip> [role=<r>] [ring=<0-2>] [rekey=yes]
#                                      Gerät aufnehmen / Ersatzgerät übernehmen
#   $cfmPush [host=<n>|ring=<r>] [force=yes]   sofortigen Pull auslösen (nur aufgenommene Geräte)
#   $cfmAudit host=<n> [op=report|mark|purge] [sel=all|A1,A3]
#   $cfmSecret key=<k> value=<v>       Vault: user.<name>, psk.<ssid-key>, ppsk.<ssid-key>.<name>,
#                                      vaultpw, wg.admin (DR4.2), wg.site (DR4.3), ddns.auth (DR4.4)
#   $cfmSecretPush [host=<n>]          Secrets per SSH direkt in die Geräte schreiben
#   $cfmVaultBackup                    verschlüsseltes Backup (inkl. Vault) nach vault/
#   $cfmRekey host=<n>|all=yes         Geräteschlüssel (Manifest-Signatur) erneuern
#   $cfmRekey host=<n>|all=yes sftp=yes  SFTP-/Host-Schlüssel erneuern (Manager: zweiphasig, DS2.5)
#   $cfmNotify test=yes                Probemeldung an global.rsc notify (DU4.1)
#   $cfmArchivePrune [keep=<n>]        alte Versionen löschen (läuft nach jedem Release)
#   $cfmUpgrade ver=<x.y.z> host=<n>|ring=<r>|all=yes [at="YYYY-MM-DD HH:MM"]
#                                      RouterOS-Update/-Downgrade, Pakete kommen vom Manager
#   $cfmUpgrade ver=<x.y.z> host=..|ring=..|all=yes check=yes   Probe: Pakete, fehlende Dateien, Platz
#   $cfmUpgrade cancel=yes host=..|ring=..|all=yes   Auftrag zurückziehen; ohne ver: Übersicht
#   $cfmLinks [accept=yes] [export=yes]   Verkabelung (LLDP) prüfen, Netzplan state/topology.md
#   $cfmChannels                       Kanäle und Sendeleistung (EIRP) der APs, Warnung bei gleichem Kanal an einem Switch
#   $cfmFind [text] [host=<n>] [port=<p>] [ap=<ap>] [ssid=<s>] [vlan=<vid>] [signal=<dBm>]
#                                      Gerät suchen (MAC, IP, Name, Port, AP/SSID/Signal), live
#   $cfmWifiScan [host=<ap>] [band=2|5|6] [duration=10s] [data=yes] [all=yes]
#                                      Kanal-Scan aller APs nacheinander, Pin-Vorschlag für 2,4 GHz
#   $cfmSniff host=<router> mac=<MAC,..>|lease=<Name,..> [duration=2h] [max=20] [iface=..] [mirror=<Port>]
#                                      Mitschnitt nur dieser Geräte, der Tick holt ihn nach sniff/ (DU2.3)
#   $cfmSniff host=<n> stop=yes | $cfmSniff   vorzeitig beenden | Übersicht
#   $cfmBootstrap                      bootstrap.rsc für neue Geräte erzeugen
#   $cfmPromoteManager                 (auf dem Backup) zum Primary befördern
#   Onboarding (Push in die Werks-Config):
#   $cfmRegister name=<n> serial=<s> ip=<ip> [role=..] [ring=..] [pw=<Aufkleber-Passwort>]
#   $cfmOnboard sw=<switch> port=<port> [name=<n>]   Port temporär ins Onboarding-VLAN
#   $cfmOnboard manual=yes [name=<n>] [sw=.. port=..]  Switch nicht verwaltet: Port schaltet der Admin
#   $cfmOnboardStatus | $cfmOnboardAbort | $cfmPending | $cfmApprove serial=.. name=.. ip=..
#   $cfmOnboardQueue [add name=<n> sw=.. port=.. | add file=<csv> | start | stop | skip | clear]   mehrere Geräte nacheinander
# Automatisch: $cfmTick (Scheduler cfm-mgr-tick, Intervall global.rsc "mgrTick", Default 10m),
# $cfmOnbTickRun (Scheduler cfm-mgr-onb-tick, fest 1m, nur fürs Onboarding), $cfmFollow (Scheduler
# cfm-mgr-follow, 30 s, nur nach einem Push an einen CAPsMAN, bis er gemeldet hat); der Tick holt beendete
# Mitschnitte ab ($cfmSniffTick)
# ============================================================

# Dateien über den Namen ansprechen statt per /file/find (TODO 21): find wertet jede Datei aus
# (Hardware ~0,2 ms je Datei, CHR mit 600 Dateien 8 ms je Suche), /file/get <Name> braucht
# 0,05 ms. Suchen per Regex nur noch dort, wo wirklich mehrere Dateien gemeint sind.
:global cfmFileEx do={
  # Eine gelöschte Datei liefert /file/get u.U. dauerhaft weiter - als Eintrag ohne Namen (nur .id,
  # Labor 7.24.5, 2026-10-04); /file/find sieht sie nicht. Deshalb auf den Namen prüfen
  :local r false
  :onerror e in={ :if ([:len [/file/get $1 name]] > 0) do={ :set r true } } do={}
  :return $r
}
# Ablage einmal je Sitzung bestimmen (das flash/-Verzeichnis kommt und geht nicht im Betrieb)
:global cfmMB do={
  :global cfmMBv
  :if ([:typeof $cfmMBv] = "str") do={ :return $cfmMBv }
  :local r "cfm"
  # flash/ meldet RouterOS je nach Version als "directory" oder "disk" (Hardware 2026-12-07); beides ist der
  # Flash, cfm/ daneben liegt im RAM. Gleiche Regel in cfmBkSsh (lib.rsc) und roles/manager.rsc.
  :onerror e in={ :if ([/file/get "flash" type] ~ "^(directory|disk)\$") do={ :set r "flash/cfm" } } do={}
  # Altbestand (vor 0.9.1 bei flash/ als "disk"): Ablage noch unter cfm/ im RAM. Dort bleiben - die Geräte holen
  # über den beim Enroll gespeicherten Pfad -, aber laut warnen: nach einem Neustart ist alles weg (Admin-Guide 14)
  :if ($r != "cfm") do={
    :onerror e in={
      :if ([:len [/file/find where name="cfm/meta/inventory.rsc"]] > 0 and [:len [/file/find where name=($r . "/meta/inventory.rsc")]] = 0) do={
        :set r "cfm"
        :log warning {%MGR068%}
      }
    } do={}
  }
  :set cfmMBv $r
  :return $r
}
:global cfmWrite do={
  :global cfmFileEx
  # Eine gelöschte Datei meldet /file/get u.U. noch, /file/set scheitert dann mit "no such item"
  # (Hardware 2026-10-03: zweimal $cfmPlan hintereinander, der zweite leert plan/ und schreibt neu)
  :if ([$cfmFileEx $1]) do={ :onerror e in={ /file/set $1 contents=$2 } do={ /file/add name=$1 contents=$2 } } else={ /file/add name=$1 contents=$2 }
}
:global cfmRead do={
  :local r ""
  :onerror e in={ :set r [/file/get $1 contents] } do={}
  :return $r
}
# Text aus einer Variablen für eine Log-Zeile in ASCII (DG1.7.2, DU3.4: Remote-Syslog macht aus jedem Nicht-ASCII-
# Byte "?"). Der Generator schreibt nur Tabellentexte um, die direkt im Log-Aufruf stehen; ein Text, der erst in einer
# Variablen landet (z.B. der Fehlergrund des Onboardings), kam mit Umlauten an (Hardware 2026-12-07: "best??tigt").
# Gleiche Umschrift wie ASCII_MAP in tools/i18n.py (Auszug).
:global cfmAsc do={
  :local s [:tostr $1]
  :if ([:typeof [:find $s "\C3"]] = "nil" and [:typeof [:find $s "\E2"]] = "nil" and [:typeof [:find $s "\C2"]] = "nil") do={ :return $s }
  # Paare statt Schlüssel: RouterOS verstümmelt Array-Schlüssel aus Escape-Bytes ("\C3\A4"="ae" wird Länge 1, Wert false)
  :local m {{"\C3\A4";"ae"};{"\C3\B6";"oe"};{"\C3\BC";"ue"};{"\C3\84";"Ae"};{"\C3\96";"Oe"};{"\C3\9C";"Ue"};{"\C3\9F";"ss"};{"\E2\80\93";"-"};{"\E2\80\94";"-"};{"\E2\80\A6";"..."};{"\E2\86\92";"->"};{"\E2\86\90";"<-"};{"\E2\80\9E";"\""};{"\E2\80\9C";"\""};{"\E2\80\9D";"\""};{"\E2\80\9A";"'"};{"\E2\80\98";"'"};{"\E2\80\99";"'"};{"\C3\97";"x"};{"\E2\89\A5";">="};{"\E2\89\A4";"<="};{"\C2\B0";" Grad"};{"\C2\B7";"-"};{"\C2\A0";" "}}
  :foreach p in=$m do={
    :local k ($p->0)
    :local i [:find $s $k]
    :while ([:typeof $i] = "num") do={
      :set s ([:pick $s 0 $i] . ($p->1) . [:pick $s ($i + [:len $k]) [:len $s]])
      :set i [:find $s $k]
    }
  }
  :return $s
}
:global cfmJson do={
  :global cfmRead
  :local r ({})
  :local c [$cfmRead $1]
  :if ([:len $c] > 0) do={ :onerror e in={ :set r [:deserialize from=json $c] } do={} }
  :return $r
}
:global cfmNow do={ :return ([:tonsec [:timestamp]] / 1000000000) }
:global cfmEsc do={
  :local s [:tostr $1]
  :local o ""
  :for i from=0 to=([:len $s] - 1) do={
    :local ch [:pick $s $i]
    :if ($ch = "\"" or $ch = "\\" or $ch = "\$") do={ :set o ($o . "\\" . $ch) } else={ :set o ($o . $ch) }
  }
  :return $o
}
:global cfmPad do={
  # mindestens ein Leerzeichen als Trenner, auch wenn der Wert die Spalte füllt
  :local s ([:tostr $1] . " ")
  :while ([:len $s] < $2) do={ :set s ($s . " ") }
  :return $s
}
# Kopfzeile einer Tabelle (TODO 105): $cfmHead ({({"Gerät";12});({"Name";28});({"Fehler";0})}) [color=no]
# Spalten {Text;Breite} in Zeichen (Umlaute zählen als eins, Breite 0 = letzte Spalte ohne Auffüllen), fett per ANSI
# wie die Tabellen von RouterOS. color=no ohne Escapes - für Aufrufer ohne Terminal (cfm-Editor, Skripte, Logs).
:global cfmHead do={
  :local o ""
  :foreach c in=$1 do={
    :local t [:tostr ($c->0)]
    :local w [:tonum ($c->1)]
    :local n [:len $t]
    :for i from=0 to=([:len $t] - 2) do={
      :local u [:pick $t $i ($i + 2)]
      :if ($u = "ä" or $u = "ö" or $u = "ü" or $u = "Ä" or $u = "Ö" or $u = "Ü" or $u = "ß") do={ :set n ($n - 1) }
    }
    :if ($w > 0) do={
      :set t ($t . " ")
      :set n ($n + 1)
      :while ($n < $w) do={ :set t ($t . " "); :set n ($n + 1) }
    }
    :set o ($o . $t)
  }
  :if ([:tostr $color] = "no") do={ :return $o }
  :return ("\1B[1m" . $o . "\1B[0m")
}
# mehrzeiligen Text zeilenweise ausgeben: Ein :put mit "\n" im Text bricht im SSH-Terminal nur mit
# Linefeed um (ohne Wagenrücklauf), die Folgezeilen stehen dann treppenförmig versetzt
:global cfmPutLines do={
  :local t [:tostr $1]
  :while ([:len $t] > 0) do={
    :local p [:find $t "\n"]
    :local l $t
    :if ([:typeof $p] = "nil") do={ :set t "" } else={ :set l [:pick $t 0 $p]; :set t [:pick $t ($p + 1) [:len $t]] }
    :if ([:len $l] > 0 and [:pick $l ([:len $l] - 1) [:len $l]] = "\r") do={ :set l [:pick $l 0 ([:len $l] - 1)] }
    :put $l
  }
}

# ---------- Daten laden (vom Manager selbst geschrieben -> vertrauenswürdig) ----------
:global cfmRings do={
  :global cfmJson; :global cfmMB
  :local r [$cfmJson ([$cfmMB] . "/meta/rings.dat")]
  :if ([:typeof ($r->"latest")] = "nothing") do={ :set ($r->"latest") 0 }
  :return $r
}
:global cfmInvLoad do={
  :global cfmMB; :global cfmInv
  :set cfmInv ({})
  :onerror e in={ [[:parse [/file/get ([$cfmMB] . "/meta/inventory.rsc") contents]]] } do={ :log warning ({%MGR001 e=$e%}) }
  :return $cfmInv
}
# Kleinschreibung (nur A-Z; RouterOS kennt kein tolower). Leer bleibt leer - ":for … to=-1" liefe rückwärts.
:global cfmLower do={
  :local lo "abcdefghijklmnopqrstuvwxyz"; :local up "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
  :local s [:tostr $1]; :local r ""
  :if ([:len $s] = 0) do={ :return "" }
  :for i from=0 to=([:len $s] - 1) do={
    :local c [:pick $s $i]; :local p [:find $up $c]
    :if ([:typeof $p] = "num") do={ :set c [:pick $lo $p] }
    :set r ($r . $c)
  }
  :return $r
}
# host=/name= ohne Rücksicht auf Groß-/Kleinschreibung (TODO 77): $1 = Eingabe, $2 = Inventar (optional, sonst
# geladen) -> Name, wie er im Inventar steht. Exakter Treffer zuerst; unbekannt -> Eingabe unverändert (der Befehl
# meldet dann wie bisher „unbekannter Host“); leer -> "". Danach gilt nur der Inventarname (Pfade state/<host>,
# Hostfile, Meldungen). In den Befehlen: ":local hn [$cfmHostName $host]; :local host $hn" - ein Argument lässt
# sich nicht per :set ändern, und in ":local host [… $host]" wäre $host schon die neue, leere Variable.
:global cfmHostName do={
  :global cfmInvLoad; :global cfmLower
  :local h [:tostr $1]
  :if ([:len $h] = 0) do={ :return "" }
  :local inv $2
  :if ([:typeof $inv] != "array") do={ :set inv [$cfmInvLoad] }
  :if ([:typeof ($inv->$h)] = "array") do={ :return $h }
  :local l [$cfmLower $h]
  :foreach n,d in=$inv do={ :if ([$cfmLower $n] = $l) do={ :return $n } }
  :return $h
}
:global cfmInvSave do={
  :global cfmWrite; :global cfmMB
  :local s ({%MGR046%} . ":global cfmInv {\n")
  :local sep ""
  :foreach n,d in=$1 do={
    :set s ($s . $sep . "  \"" . $n . "\"={\"serial\"=\"" . ($d->"serial") . "\";\"role\"=\"" . ($d->"role") . "\";\"ring\"=" . ($d->"ring") . ";\"ip\"=\"" . ($d->"ip") . "\"}")
    :set sep ";\n"
  }
  $cfmWrite ([$cfmMB] . "/meta/inventory.rsc") ($s . "\n}\n")
}
# Aufgenommen = Geräteschlüssel im Vault (wie bei den Manifesten). Platzhalter (SERIAL-…) und per
# $cfmRegister eingetragene, noch nicht aufgenommene Geräte haben keinen: Push, Secret-Push, Trust,
# Rekey, Collect, Auto-Promote und Upgrade lassen sie aus (TODO 28). $1 = Inventar-Eintrag
:global cfmEnrolled do={
  :global cfmVaultGet
  :local s [:tostr ($1->"serial")]
  :return ([:len $s] > 0 and [:len [$cfmVaultGet ("mac." . $s)]] > 0)
}
# CAPsMAN-Geräte (DW1.5): alle mit Rolle capsman, ohne solche übergangsweise der Primary-Manager
# (Rolle manager) -> Liste {"n"=Name;"ip"=MGMT-IP}. Steht als Feld cm in jedem Manifest: Die Rolle
# ap setzt daraus caps-man-addresses/-names, cfmIsCapsman entscheidet damit über den Dienst.
:global cfmCapsmen do={
  :local r ({})
  :foreach rr in={",capsman,";",manager,"} do={
    :if ([:len $r] = 0) do={
      :foreach n,d in=$1 do={
        :if ((("," . [:tostr ($d->"role")] . ",") ~ $rr) and [:len [:tostr ($d->"ip")]] > 0) do={ :set ($r->[:len $r]) ({"n"=$n;"ip"=[:tostr ($d->"ip")]}) }
      }
    }
  }
  :return $r
}
# globale Daten (cfmG, cfmVlans, cfmWifi …) der Version ver (Default: neueste; 0 = work/)
:global cfmLoadData do={
  :global cfmMB; :global cfmRings; :global cfmApplyBusy
  # Nicht mitten in einen Apply des Agents auf diesem Gerät importieren: beide nutzen cfmG und die
  # Bibliothek global, der Apply verlöre die Werte aus dem Hostfile (Labor 2026-10-11). Warten,
  # solange er läuft (Sperre gesetzt und Job vorhanden), höchstens 120 s
  :local aw 0
  :while ($cfmApplyBusy = true and [:len [/system/script/job/find where script="cfm-agent"]] > 0 and $aw < 120) do={ :delay 1s; :set aw ($aw + 1) }
  :if ($aw >= 120) do={ :log warning {%MGR002%} }
  # Gegenrichtung: Ein Apply, der jetzt startet, wartet, solange cfmMgrData jünger als 30 s ist (der
  # Agent liest dieselben globalen Variablen). hold=yes: nicht freigeben, der Aufrufer importiert
  # danach noch Hostfiles und frischt den Zeitstempel selbst auf ($cfmCheck, $cfmShow)
  :global cfmMgrData; :set cfmMgrData ([:tonsec [:timestamp]] / 1000000000)
  :local b [$cfmMB]
  :local v $ver
  :if ([:len [:tostr $v]] = 0) do={ :set v ([$cfmRings]->"latest") }
  :local d ($b . "/archive/v" . $v)
  # ver=0: Arbeitsstand work/ bzw. dir=<verzeichnis> ($cfmPlan from=)
  :if ($v = 0) do={ :set d ($b . "/work"); :if ([:len [:tostr $dir]] > 0) do={ :set d ($b . "/" . $dir) } }
  # Zur Version gehörende Gerätebibliothek mitladen: Manager-Funktionen nutzen ihre Helfer
  # ($cfmNet, $cfmTarget). Global sind sie sonst erst nach einem Apply des Agents - direkt nach
  # Bootstrap oder Neustart fehlen sie, und RouterOS meldet den Aufruf einer unbekannten Funktion
  # nicht, sondern liefert stillschweigend "nothing" (siehe docs/de/ROUTEROS-QUIRKS.md).
  # Laden per :parse statt /import: /import schreibt je Datei "Script file loaded and executed successfully" ins
  # Terminal (bei $cfmCheck/$cfmPlan Dutzende Zeilen); /file/get liest bis ~60 KB - mehr lässt $cfmRelease nicht zu
  :onerror e in={ [[:parse [/file/get ($d . "/lib/lib.rsc") contents]]] } do={}
  :foreach f in={"global.rsc";"vlans.rsc";"profiles.rsc";"wifi.rsc";"wireguard.rsc"} do={ [[:parse [/file/get ($d . "/" . $f) contents]]] }
  # leases.rsc (DN1.1) ist optional: ältere Versionen im Archiv haben sie nicht
  :global cfmLeases; :set cfmLeases ({})
  :onerror e in={ [[:parse [/file/get ($d . "/leases.rsc") contents]]] } do={}
  # mlag.rsc (DP2.2) ebenso optional
  :global cfmMlag; :set cfmMlag ({})
  :onerror e in={ [[:parse [/file/get ($d . "/mlag.rsc") contents]]] } do={}
  # dns.rsc (DN3.1) ebenso optional
  :global cfmDns; :set cfmDns ({})
  :onerror e in={ [[:parse [/file/get ($d . "/dns.rsc") contents]]] } do={}
  :if ($hold != "yes") do={ :set cfmMgrData 0 }
  :return $v
}

# ---------- Manager-Module aus work/ (TODO 78, DM1.4) ----------
# Rollback auf diesem Manager? Liefert die zurückgerollte Version oder "". Aus dem Zustand des eigenen Agents
# (state.json): "bad" neuer als die angewendete Version "v" heißt, der letzte Apply scheiterte bzw. der
# Watchdog rollte zurück. Das Flag löscht sich selbst - mit dem nächsten Apply, der durchläuft (v > bad), oder
# einem erzwungenen der markierten Version (DG2.6).
:global cfmMgrRollback do={
  :global cfmMB
  :local r ""
  :onerror e in={
    :local st [:deserialize from=json [/file/get ([$cfmMB] . "/state.json") contents]]
    :if ([:len [:tostr ($st->"bad")]] > 0 and [:tonum ($st->"bad")] > [:tonum ($st->"v")]) do={ :set r [:tostr ($st->"bad")] }
  } do={}
  :return $r
}
# Ruft der Lader cfm-mgr nach den installierten Skripten cfm-mgr-* auf: Jedes Modul work/lib/mgr-<m>.rsc, das vom
# installierten Skript abweicht oder neu ist, wird darübergeladen - nach einem Framework-Update (upload-seed.sh)
# laufen $cfmCheck, $cfmPlan, $cfmRelease und der Tick also gleich mit dem neuen Code, nicht erst nach dem
# ersten Release (Falle aus Admin-Guide 8.1). Die Funktionen sind global: getrennt für Tick und Admin geht es
# nicht, der Tick lädt cfm-mgr alle mgrTick neu. Nach dem Release (die Rolle manager installiert die Module der
# Version) sind beide gleich. Rollback auf diesem Manager ($cfmMgrRollback): nichts aus work/, es gilt der Code
# des letzten angewendeten Release - sonst lüde der Lader den Code, der den Rollback ausgelöst hat, gleich wieder.
# Merkt sich cfmMgrWork (geladene Module) und cfmMgrRb (Version des Rollbacks); Ausgabe nur, wenn etwas gilt.
:global cfmMgrFromWork do={
  :global cfmMB; :global cfmMgrRollback; :global cfmMgrWork; :global cfmMgrRb
  :local b [$cfmMB]
  :set cfmMgrWork ({})
  :set cfmMgrRb [$cfmMgrRollback]
  :if ([:len $cfmMgrRb] > 0) do={
    :put ({%MGR003 mgrRb=$cfmMgrRb%})
    :return 0
  }
  :local ld ""
  :foreach f in=[/file/find where name~("^" . $b . "/work/lib/mgr-[a-z0-9]+\\.rsc\$") and type!="directory"] do={
    :local fn [/file/get $f name]
    :local m [:pick $fn ([:len $b] + 10) ([:len $fn] - 4)]
    :local c [/file/get $f contents]
    :local inst ""
    :onerror e in={ :set inst [/system/script/get ("cfm-" . $m) source] } do={}
    :if ($c != $inst) do={
      :onerror e in={
        :local pc [:parse $c]
        $pc
        :set ($cfmMgrWork->[:len $cfmMgrWork]) $m
        :set ld ($ld . ", " . $m)
      } do={
        :put ({%MGR004 m=$m e=$e%})
        :log warning ({%MGR005 m=$m e=$e%})
        :onerror e2 in={ /system/script/run ("cfm-" . $m) } do={}
      }
    }
  }
  :if ([:len $ld] > 0) do={ :put ({%MGR006 ld=[:pick $ld 2 [:len $ld]]%}) }
  :return [:len $cfmMgrWork]
}

# ---------- SSH zu Geräten ----------
:global cfmExec do={
  :local r ({"exit-code"=255;"output"=""})
  :onerror e in={ :set r [/system/ssh-exec address=$ip user="cfm" command=$cmd as-value] } do={ :set ($r->"output") ("ssh-exec: " . $e) }
  :return $r
}

# ---------- Rolle / Primary ----------
# Lädt die Daten, falls noch nicht geschehen (Aufrufer wie $cfmTick nutzen cfmG danach). Scheitert das - auf
# einem Backup gibt es kein work/, und solange rings.dat oder die neueste Version noch nicht gespiegelt ist,
# fehlen auch die Daten (Labor 2026-11-08: "no such item (/file/get)", der Tick und damit der Spiegel fielen
# aus) -, kommt die Managerliste aus cfm-conf, das die Rolle base auf jedem Gerät anlegt.
:global cfmIsPrimary do={
  :global cfmMB; :global cfmG; :global cfmLoadData; :global cfmFileEx
  :if ([$cfmFileEx ([$cfmMB] . "/meta/PROMOTED")]) do={ :return true }
  :if ([:typeof $cfmG] != "array") do={ :onerror e in={ $cfmLoadData } do={ :global cfmMgrData; :set cfmMgrData 0 } }
  :local p [:tostr [:pick ($cfmG->"managers") 0]]
  :if ([:len $p] = 0) do={ :onerror e in={ /system/script/run cfm-conf; :global cfmConf; :set p [:tostr [:pick ($cfmConf->"mgrs") 0]] } do={} }
  :if ([:len $p] = 0) do={ :return false }
  :return ([:len [/ip/address/find where address~("^" . $p . "/")]] > 0)
}

# ---------- Externe Sicherung (Git-Host per ssh-exec) ----------
:global cfmHook do={
  :global cfmG; :global cfmLoadData
  :if ([:typeof $cfmG] != "array") do={ $cfmLoadData }
  :local h ($cfmG->"hook")
  :if ([:len [:tostr ($h->"host")]] = 0) do={ :return "" }
  :local hv "-"; :if ([:len [:tostr $ver]] > 0) do={ :set hv ("v" . $ver) }
  :local hh "-"; :if ([:len [:tostr $host]] > 0) do={ :set hh $host }
  :onerror e in={
    :local r [/system/ssh-exec address=($h->"host") user=($h->"user") command=($ev . " " . $hv . " " . $hh) as-value]
    :log info ({%MGR007 ev=$ev output=[:pick ($r->"output") 0 200]%})
  } do={ :log warning ({%MGR008 ev=$ev e=$e%}) }
  :return ""
}

# ---------- Manifeste (pro Gerät, mit MAC) ----------
# plan=<host>: nur für diesen Host ein Plan-Manifest aus dem Schnappschuss plan/ ($cfmPlan);
# role=<rollen>: dabei statt der Rollen aus dem Inventar (Probe eines Rollenwechsels)
# Welche Dateien ein Gerät bekommt, regelt $cfmMfWant aus lib/mgr-mf.rsc der Version, die es bekommt
# (DG2.5): je Version einmal geladen. Versionen ohne die Datei baut die installierte Fassung (Skript
# cfm-mgr-mf), fehlt auch die, die der neuesten Version (Übergang vom Manager-Code vor DG2.5).
:global cfmManifests do={
  :global cfmLower
  :global cfmMB; :global cfmRings; :global cfmInvLoad; :global cfmVaultGet; :global cfmWrite
  :global cfmJson; :global cfmG; :global cfmLoadData; :global cfmCapsmen; :global cfmFileEx
  :local b [$cfmMB]
  :local rg [$cfmRings]
  :local pl [:len $plan]
  :if ($pl > 0) do={ $cfmLoadData ver=0 } else={ $cfmLoadData }
  # Gemeinsamer WireGuard-Schlüssel der Router (DR4.2): öffentlicher Schlüssel in die Manifeste der Router;
  # erzeugt bzw. übernommen wird er nur beim echten Release, nicht im Probelauf
  :global cfmWg
  :local wgpub ""
  :if ([:typeof $cfmWg] = "array" and [:len ($cfmWg->"peers")] > 0) do={
    :if ($pl = 0) do={ :global cfmWgKey; :set wgpub [$cfmWgKey] } else={ :set wgpub [:tostr ([$cfmJson ($b . "/meta/vault.dat")]->"wgpub")] }
  }
  # Schlüssel der Standortkopplung (DR4.3) ebenso: wg.site, öffentlich "wgsitepub"
  :local wgsp ""
  :if ([:typeof $cfmWg] = "array" and [:len ($cfmWg->"sites")] > 0) do={
    :if ($pl = 0) do={ :global cfmWgKey; :set wgsp [$cfmWgKey k="site"] } else={ :set wgsp [:tostr ([$cfmJson ($b . "/meta/vault.dat")]->"wgsitepub")] }
  }
  :local reap ([:tonsec [:totime ($cfmG->"reapply")]] / 1000000000)
  :local inv [$cfmInvLoad]
  :local cms [$cfmCapsmen $inv]
  # DNS-Namen der Geräte für die Router (DN1.1): aufgenommene Geräte mit Namen aus Buchstaben, Ziffern, "-"
  :global cfmEnrolled
  :local dnsH ({})
  :foreach hn,hd in=$inv do={
    :if ([$cfmEnrolled $hd] and [:len [:tostr ($hd->"ip")]] > 0 and $hn ~ "^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?\$") do={ :set ($dnsH->$hn) [:tostr ($hd->"ip")] }
  }
  :local ord [$cfmJson ($b . "/meta/upgrade.dat")]
  :local cnt 0
  # DNS-Selbstbedienung per https (TODO 69, DN3.2.1): Name aus dns.rsc self.name als zweiter Name im Zertifikat der
  # Router (tls "a"), dazu je Router die MGMT-Adressen der anderen ("rpeer") - befristete Freischaltungen gehen per
  # REST an sie weiter
  :global cfmDns
  :local selfFq ""
  :local rtrIp ({})
  :if ([:len ($cfmDns->"self"->"zones")] > 0) do={
    :local sn [:tostr ($cfmDns->"self"->"name")]
    :if ([:len $sn] > 0) do={
      :set selfFq $sn
      :if ([:typeof [:find $sn "."]] != "num") do={ :set selfFq ($sn . "." . [:tostr ($cfmG->"domain")]) }
      :set selfFq [:convert $selfFq transform=lc]
    }
    :foreach rn,rd in=$inv do={ :if ((("," . [:tostr ($rd->"role")] . ",") ~ ",router,") and [:len [:tostr ($rd->"ip")]] > 0 and [$cfmEnrolled $rd]) do={ :set ($rtrIp->$rn) [:tostr ($rd->"ip")] } }
  }
  # MACs der Router (DP3.1): Die Filter isolierter VLANs erkennen das Gateway an ihnen (ein Bridge-Filter
  # kann IP-Adressen nicht zuverlässig prüfen). Nur, wenn ein VLAN isoliert ist - sonst bliebe jedes
  # Manifest gleich
  :global cfmVlans
  :local rmac ({})
  :local anyIso false
  :foreach vid,vv in=$cfmVlans do={ :if ([:tostr ($vv->"isolate")] = "yes") do={ :set anyIso true } }
  :if ($anyIso) do={
    :foreach rn,rd in=$inv do={
      :if (("," . [:tostr ($rd->"role")] . ",") ~ ",router,") do={
        :local rm ""
        :onerror e in={ :set rm [:tostr ([$cfmJson ($b . "/state/" . [$cfmLower $rn] . "/status.dat")]->"mac")] } do={}
        :if ([:len $rm] > 0) do={ :set ($rmac->[:len $rmac]) $rm } else={ :log warning ({%MGR009 rn=$rn%}) }
      }
    }
  }
  # APs im Inventar (TODO 58, DW4.2.1): Der CAPsMAN entfernt feste WLAN-Interfaces von Identities, die hier
  # fehlen (AP abgebaut, Hostfile weg). Nur im Manifest der CAPsMAN-Geräte
  :local apl ({})
  :local cmset ({})
  :foreach an,ad in=$inv do={ :if (("," . [:tostr ($ad->"role")] . ",") ~ ",ap,") do={ :set ($apl->[:len $apl]) $an } }
  :foreach c in=$cms do={ :set ($cmset->($c->"n")) 1 }
  # Version je Gerät, Quellen sammeln (archive/vN bzw. plan)
  :local dv ({})
  :local srcs ({})
  :foreach name,d in=$inv do={
   :if ($pl = 0 or $plan = $name) do={
    :local ring [:tostr ($d->"ring")]
    :if ([:len $ring] = 0) do={ :set ring "2" }
    :local v ($rg->("r" . $ring))
    :if ($pl > 0) do={ :set v 0 }
    :if ([:len [:tostr $v]] > 0) do={
      :set ($dv->$name) ({$v;$ring})
      :if ($pl > 0) do={ :set ($srcs->"plan") 1 } else={ :set ($srcs->("archive/v" . $v)) 1 }
    }
   }
  }
  :foreach src,x in=$srcs do={
    # Manifest-Regeln dieser Version laden (DG2.5)
    :local how ""
    :local mf ($b . "/" . $src . "/lib/mgr-mf.rsc")
    :if ([$cfmFileEx $mf]) do={
      :onerror e in={ [[:parse [/file/get $mf contents]]]; :set how $src } do={ :log warning ({%MGR010 src=$src e=$e%}) }
    }
    :if ([:len $how] = 0 and [:len [/system/script/find where name="cfm-mgr-mf"]] > 0) do={
      :onerror e in={ /system/script/run cfm-mgr-mf; :set how {%MGR063%} } do={}
    }
    :if ([:len $how] = 0) do={
      :local lf ($b . "/archive/v" . ($rg->"latest") . "/lib/mgr-mf.rsc")
      :if ([$cfmFileEx $lf]) do={ :onerror e in={ [[:parse [/file/get $lf contents]]]; :set how {%MGR064%} } do={} }
    }
    :global cfmMfWant
    :if ([:len $how] = 0 or [:typeof $cfmMfWant] = "nothing") do={
      :log warning ({%MGR011 src=$src%})
    } else={
     :local fx ([$cfmJson ($b . "/" . $src . "/index.dat")]->"files")
     :foreach name,vr in=$dv do={
      :local d ($inv->$name)
      :local v ($vr->0)
      :local ring ($vr->1)
      :local isrc ("archive/v" . $v)
      :if ($pl > 0) do={ :set isrc "plan" }
      :if ($isrc = $src) do={
       # Dateiname aus der Seriennummer: Die System-ID einer CHR kann "/" enthalten (TODO 42)
       :local sfn ""
       :for i from=0 to=([:len ($d->"serial")] - 1) do={ :local c [:pick ($d->"serial") $i]; :if ($c = "/") do={ :set c "_" }; :set sfn ($sfn . $c) }
       :local out ($b . "/live/m/" . $sfn . ".mf")
       :if ($pl > 0) do={ :set out ($b . "/plan/m/" . $sfn . ".mf") }
       :local key [$cfmVaultGet ("mac." . ($d->"serial"))]
       :if ([:len $key] > 0) do={
        :local rol [:tostr ($d->"role")]
        :if ($pl > 0 and [:len $role] > 0) do={ :set rol $role }
        :local want ({})
        :onerror e in={ :set want [$cfmMfWant name=$name role=$rol fx=$fx] } do={ :log warning ({%MGR012 name=$name how=$how e=$e%}) }
        :local fl ({})
        :local ok ([:len $want] > 0)
        :foreach w in=$want do={
          :local h ($fx->($w->0))
          :if ([:len $h] > 0) do={ :set ($fl->[:len $fl]) ({($w->0);$h;($w->1)}) } else={
            :if (($w->2) = 1) do={ :set ok false; :log warning ({%MGR013 name=$name src=$src w=($w->0)%}) }
          }
        }
        :if ($ok) do={
          :local m ({"v"=$v;"src"=$src;"name"=$name;"role"=$rol;"ring"=[:tonum $ring];"ip"=($d->"ip");"serial"=($d->"serial");"reapply"=$reap;"watchdog"=($cfmG->"watchdog");"cm"=$cms;"files"=$fl})
          :local rl ("," . $rol . ",")
          :if ($rl ~ ",router,") do={ :set ($m->"dns") $dnsH }
          :if ($rl ~ ",router," and [:len $wgpub] > 0) do={ :set ($m->"wgpub") $wgpub }
          :if ($rl ~ ",router," and [:len $wgsp] > 0) do={ :set ($m->"wgsitepub") $wgsp }
          :if ($rl ~ ",router," and [:len $rtrIp] > 1) do={
            :local rp ({})
            :foreach rn,ri in=$rtrIp do={ :if ($rn != $name) do={ :set ($rp->[:len $rp]) $ri } }
            :set ($m->"rpeer") $rp
          }
          :if ([:len $rmac] > 0) do={ :set ($m->"rmac") $rmac }
          :if ([:typeof ($cmset->$name)] != "nothing" or $rl ~ ",capsman,") do={ :set ($m->"aps") $apl }
          # Zertifikat (DS3.6, lib/mgr-tls.rsc): Name, bereitliegendes Zertifikat mit Hash; ändert den Manifest-Hash
          # des Agents nicht (ein neues Zertifikat ist kein Apply)
          :if ([:len [:tostr ($cfmG->"tls"->"signer")]] > 0) do={
            :global cfmTlsCn
            :local tf ("live/c/" . $sfn . ".pem")
            :local th ""
            :if ([$cfmFileEx ($b . "/" . $tf)]) do={ :onerror e in={ :set th [:convert [/file/get ($b . "/" . $tf) contents] transform=sha512 to=hex] } do={} }
            :local tsv ($cfmG->"tls"->"services")
            :if ([:typeof $tsv] = "nothing") do={ :set tsv {"www-ssl";"api-ssl"} }
            :set ($m->"tls") ({"cn"=[$cfmTlsCn $name];"f"=$tf;"h"=$th;"r"=[:tonum ($cfmG->"tls"->"renew")];"s"=$tsv})
            :if ($rl ~ ",router," and [:len $selfFq] > 0) do={ :set ($m->"tls"->"a") ({$selfFq}) }
          }
          # offener RouterOS-Auftrag ($cfmUpgrade); ändert den Manifest-Hash des Agents nicht
          :if ($pl = 0 and [:typeof ($ord->$name)] = "array") do={ :set ($m->"ros") ($ord->$name) }
          :local body [:serialize to=json $m]
          :local mac [:convert ($key . [:convert $body transform=sha512 to=hex]) transform=sha512 to=hex]
          $cfmWrite $out ($body . "\n# mac=" . $mac . "\n")
          :set cnt ($cnt + 1)
        }
       }
      }
     }
    }
  }
  :return $cnt
}

# work/-Dateien auf Größe (/file get liest nur ~60 KB), Syntax (:parse) und nicht eingesetzte Texte prüfen -> "" oder Liste.
# Not inserted texts: a file copied from the source tree instead of an archive of tools/release-build.py or
# tools/upload-seed.sh still holds markers (DG1.7.2); the marker start is written in two parts here, so the
# generator leaves this line alone
# dir=<verzeichnis>: statt work/ ($cfmPlan from=)
:global cfmParseWork do={
  :global cfmMB
  :local b [$cfmMB]
  :local w "work"
  :if ([:len [:tostr $dir]] > 0) do={ :set w $dir }
  :local bad ""
  :foreach f in=[/file/find where name~("^" . $b . "/" . $w . "/") and type!="directory"] do={
    :local n [/file/get $f name]
    :if ([/file/get $f size] > 60000) do={ :set bad ($bad . " " . $n . " (>60KB)") } else={
      :local mk false
      :if ($n ~ "\\.(rsc|js)\$") do={ :if ([:typeof [:find [/file/get $f contents] ("{" . "%")]] = "num") do={ :set mk true; :set bad ($bad . " " . $n . {%MGR067%}) } }
      :if (!$mk and $n ~ "\\.rsc\$") do={ :onerror e in={ :local x [:parse [/file/get $f contents]] } do={ :set bad ($bad . " " . $n . " (" . $e . ")") } }
    }
  }
  :return $bad
}

# ---------- Release / Ringe ----------
:global cfmRelease do={
  :global cfmMB; :global cfmIsPrimary; :global cfmWrite; :global cfmRings; :global cfmManifests
  :global cfmHook; :global cfmPush; :global cfmNow; :global cfmParseWork; :global cfmCheck; :global cfmArchivePrune
  :local b [$cfmMB]
  :if (![$cfmIsPrimary]) do={ :error {%MGR014%} }
  :local bad [$cfmParseWork]
  :if ([:len $bad] > 0) do={ :error ({%MGR015 bad=$bad%}) }
  # inhaltliche Prüfung (mgr-check): Fehler stoppen das Release, force=yes übergeht sie.
  # Der Prüfer kommt aus work/ (TODO 21): Nach einem Framework-Update kennt der installierte die
  # neuen Kennzeichen noch nicht und hielte das erste Release auf. Lädt die neue Fassung nicht,
  # prüft die installierte. Den WLAN-Teil (lib/mgr-checkw.rsc) lädt $cfmCheck selbst aus work/.
  # Rollback auf diesem Manager (DM1.4): Warnung, aber kein Abbruch - der Code des letzten Release gilt, auch für den
  # Prüfer; scheitert der Apply der neuen Version wieder, rollt er zurück und markiert sie als bad wie sonst auch
  :global cfmMgrRollback
  :local rb [$cfmMgrRollback]
  :if ([:len $rb] > 0) do={
    :put ({%MGR016 rb=$rb%})
  } else={
    :onerror e in={ [[:parse [/file/get ($b . "/work/lib/mgr-check.rsc") contents]]] } do={ :put ({%MGR017 e=$e%}) }
  }
  :global cfmCheck
  :local ck [$cfmCheck quiet=yes]
  :foreach w in=($ck->"warn") do={ :put ({%CHK062 w=$w%}) }
  :if ([:len ($ck->"err")] > 0) do={
    :foreach e in=($ck->"err") do={ :put ({%MGR018 e=$e%}) }
    :if ($force != "yes") do={ :error ({%MGR019 err=[:len ($ck->"err")]%}) }
    :put ({%MGR047%})
  }
  :local files [/file/find where name~("^" . $b . "/work/") and type!="directory"]
  :local rg [$cfmRings]
  :local v (($rg->"latest") + 1)
  :local idx ({})
  # Archiv per /file/copy (TODO 71): /file/add|set contents= protokolliert RouterOS samt Inhalt (system,info,
  # mit Syslog ~750 KB je Release übers Netz), /file/copy gar nicht. Ohne /file/copy wie bisher
  :foreach f in=$files do={
    :local n [/file/get $f name]
    :local rel [:pick $n ([:len $b] + 6) [:len $n]]
    :local c [/file/get $f contents]
    :local t ($b . "/archive/v" . $v . "/" . $rel)
    :onerror e in={ /file/remove [find where name=$t] } do={}
    :onerror e in={ /file/copy $f name=$t } do={ $cfmWrite $t $c }
    :set ($idx->$rel) [:convert $c transform=sha512 to=hex]
  }
  # rsc-check: erlaubt json-typ (date nur für Menschen, cfm liest es nicht zurück)
  :local ix ({"v"=$v;"msg"=[:tostr $msg];"date"=([/system/clock/get date] . " " . [/system/clock/get time]);"files"=$idx})
  $cfmWrite ($b . "/archive/v" . $v . "/index.dat") [:serialize to=json $ix]
  :local now [$cfmNow]
  :set ($rg->"latest") $v
  :foreach r in={"0";"1";"2"} do={
    :if ($r = "0" or [:typeof ($rg->("r" . $r))] = "nothing" or $all = "yes") do={ :set ($rg->("r" . $r)) $v; :set ($rg->("t" . $r)) $now }
  }
  $cfmWrite ($b . "/meta/rings.dat") [:serialize to=json $rg]
  :local n [$cfmManifests]
  # Kommentar mit Leerzeichen absetzen (msg="Text" wie msg=" Text")
  :local mt [:tostr $msg]
  :if ([:len $mt] > 0 and [:pick $mt 0 1] != " ") do={ :set mt (" " . $mt) }
  :put ({%MGR048 v=$v f=[:len $idx] n=$n mt=$mt%})
  :log info ({%MGR020 v=$v msg=[:tostr $msg]%})
  :local pr [$cfmArchivePrune]
  :if ($pr > 0) do={ :put ({%MGR021 pr=$pr%}) }
  $cfmHook ev="release" ver=$v
  :if ($all = "yes") do={ $cfmPush } else={ $cfmPush ring=0 }
  :return $v
}

:global cfmPromote do={
  :global cfmMB; :global cfmRings; :global cfmWrite; :global cfmManifests; :global cfmHook
  :global cfmPush; :global cfmNow
  :local r [:tonum $ring]
  :if ($r < 1 or $r > 2) do={
    :local rg [$cfmRings]
    :set r 1
    :if (($rg->"r1") = ($rg->"r0")) do={ :set r 2 }
  }
  :local rg [$cfmRings]
  :local v ($rg->("r" . ($r - 1)))
  :set ($rg->("r" . $r)) $v
  :set ($rg->("t" . $r)) [$cfmNow]
  $cfmWrite ([$cfmMB] . "/meta/rings.dat") [:serialize to=json $rg]
  $cfmManifests
  :put ({%MGR022 r=$r v=$v%})
  :log info ({%MGR023 r=$r v=$v%})
  $cfmHook ev="promote" ver=$v host=("ring" . $r)
  $cfmPush ring=$r
}

:global cfmRollback do={
  :global cfmMB; :global cfmRelease; :global cfmWrite; :global cfmHook; :global cfmFileEx; :global cfmLower
  :local b [$cfmMB]
  :if (![$cfmFileEx ($b . "/archive/v" . $ver . "/index.dat")]) do={ :error ({%MGR024 ver=$ver%}) }
  # work/ sichern und durch den alten Stand ersetzen, dann normal releasen
  :foreach f in=[/file/find where name~("^" . $b . "/work/") and type!="directory"] do={ /file/remove $f }
  :foreach f in=[/file/find where name~("^" . $b . "/archive/v" . $ver . "/") and type!="directory"] do={
    :local n [/file/get $f name]
    :local rel [:pick $n ([:len ($b . "/archive/v" . $ver)] + 1) [:len $n]]
    # Hostfiles aus Versionen vor TODO 103 tragen noch Großbuchstaben: in work/ klein (das Archiv bleibt, wie es ist)
    :if ([:pick $rel 0 6] = "hosts/") do={ :set rel ("hosts/" . [$cfmLower [:pick $rel 6 [:len $rel]]]) }
    :if ($rel != "index.dat") do={ :onerror e in={ /file/copy $f name=($b . "/work/" . $rel) } do={ $cfmWrite ($b . "/work/" . $rel) [/file/get $f contents] } }
  }
  # force: ein alter, bewährter Stand soll nicht an neueren Prüfregeln scheitern
  :local v [$cfmRelease msg=({%MGR049 ver=$ver%}) all=$all force="yes"]
  $cfmHook ev="rollback" ver=$v host=("from-v" . $ver)
}

# ---------- Push-Trigger ----------
:global cfmPush do={
  :global cfmInvLoad; :global cfmExec; :global cfmEnrolled; :global cfmCapsmen; :global cfmNow; :global cfmFollowAdd; :global cfmHostName
  :local hn [$cfmHostName $host]; :local host $hn
  :local c ":execute \"/system script run cfm-agent\""
  :if ($force = "yes") do={ :set c ":execute \":global cfmArg \\\"force\\\"; /system script run cfm-agent\"" }
  # nicht aufgenommene Geräte nie anstoßen: Unter der geplanten Adresse kann ein fremdes Gerät stehen
  :local skip ""
  :local inv [$cfmInvLoad]
  :local cms ({})
  :foreach cm in=[$cfmCapsmen $inv] do={ :set ($cms->($cm->"n")) 1 }
  :local fq ({})
  :foreach name,d in=$inv do={
    :if (([:len $host] = 0 or $host = $name) and ([:len [:tostr $ring]] = 0 or [:tostr $ring] = [:tostr ($d->"ring")])) do={
      :if ([$cfmEnrolled $d]) do={
        :local t [$cfmNow]
        :local r [$cfmExec ip=($d->"ip") cmd=$c]
        :if (($r->"exit-code") = 0) do={
          :put ("Push -> " . $name)
          # CAPsMAN: nach dem Apply nachfassen, ob er Secrets braucht ($cfmFollow)
          :if ([:typeof ($cms->$name)] != "nothing") do={ :set ($fq->$name) $t }
        } else={ :put ({%MGR065 name=$name o=($r->"output")%}) }
      } else={ :set skip ($skip . " " . $name) }
    }
  }
  :if ([:len $skip] > 0) do={ :put ({%MGR025 skip=$skip%}) }
  :if ([:len $fq] > 0) do={ $cfmFollowAdd $fq }
}

# ---------- Status ----------
:global cfmStatus do={
  :global cfmLower
  :global cfmInvLoad; :global cfmRings; :global cfmJson; :global cfmMB; :global cfmPad; :global cfmNow
  :global cfmEnrolled; :global cfmCollect; :global cfmStColT
  :local b [$cfmMB]
  :local rg [$cfmRings]
  :local vj [$cfmJson ($b . "/meta/vault.dat")]
  :local now [$cfmNow]
  :local inv [$cfmInvLoad]
  # Veraltete Stände selbst abholen: Weicht Ist von Soll ab oder steht ein Apply aus, zeigte die Tabelle
  # sonst bis zum nächsten Manager-Tick (mgrTick) den alten Stand, z.B. direkt nach einem Release. Je
  # Gerät höchstens einmal in der Minute; ein nicht erreichbares kostet nur den Ping ($cfmCollect)
  :if ([:typeof $cfmStColT] != "array") do={ :set cfmStColT ({}) }
  :local fr ""
  :foreach name,d in=$inv do={
    :if ([$cfmEnrolled $d]) do={
      :local s [$cfmJson ($b . "/state/" . [$cfmLower $name] . "/status.dat")]
      :local want [:tostr ($rg->("r" . [:tostr ($d->"ring")]))]
      :if (([:tostr ($s->"v")] != $want or [:len [:tostr ($s->"pending")]] > 0) and ($now - [:tonum ($cfmStColT->$name)]) > 60) do={
        :set ($cfmStColT->$name) $now
        :if ([$cfmCollect host=$name] > 0) do={ :set fr ($fr . " " . $name) }
      }
    }
  }
  :global cfmVersion
  :put ({%MGR026 version=[:tostr $cfmVersion] latest=($rg->"latest") r0=($rg->"r0") r1=($rg->"r1") r2=($rg->"r2") ver=[:tonum ($vj->"ver")]%})
  :if ([:len $fr] > 0) do={ :put ({%MGR027 fr=$fr%}) }
  :local ord [$cfmJson ($b . "/meta/upgrade.dat")]
  # NAME-Spalte so breit wie der längste Name (mindestens 10)
  :local nw 10
  :foreach n,x in=$inv do={ :if ([:len $n] >= $nw) do={ :set nw ([:len $n] + 1) } }
  :local bw ({})
  :global cfmHead
  :put [$cfmHead ({({{%MGR050%};$nw});({{%MGR051%};5});({{%MGR052%};7});({{%MGR053%};7});({{%MGR054%};26});({"SV";4});({"RouterOS";16});({{%MGR055%};0})}) color=$color]
  :foreach name,d in=$inv do={
    :local s [$cfmJson ($b . "/state/" . [$cfmLower $name] . "/status.dat")]
    :local ros [:tostr ($s->"ros")]
    :set ros [:pick $ros 0 [:find ($ros . " ") " "]]
    :if ([:typeof ($ord->$name)] = "array") do={ :set ros ($ros . "->" . [:pick [:tostr ($ord->$name->"rv")] 1 99]) }
    :local sv [:tostr ($s->"sv")]
    :local p [:find $sv "sv="]
    :if ([:typeof $p] != "nil") do={ :set sv [:pick $sv ($p + 3) [:len $sv]] }
    :local age "-"
    :if ([:len [:tostr ($s->"seen")]] > 0) do={ :set age (($now - [:tonum ($s->"seen")]) / 60 . " min") }
    :local res [:tostr ($s->"res")]
    :if ([:len [:tostr ($s->"pending")]] > 0) do={ :set res ($res . " pend v" . ($s->"pending")) }
    # bad = zuletzt gescheiterte Version (der Agent wendet sie nicht erneut an). Liegt danach schon eine
    # neuere ok vor, ist sie Geschichte - nur anzeigen, solange sie nicht älter ist als IST oder SOLL ist.
    # Vorn, weil die Spalte nach 25 Zeichen endet (der Fehlertext in res ist meist länger)
    :local bv [:tonum ($s->"bad")]
    :local iv [:tonum ($s->"v")]; :if ([:typeof $iv] != "num") do={ :set iv 0 }
    :local sv0 [:tonum ($rg->("r" . ($d->"ring")))]; :if ([:typeof $sv0] != "num") do={ :set sv0 0 }
    :if ([:typeof $bv] = "num" and ($bv >= $iv or $bv = $sv0)) do={ :set res ("bad v" . $bv . " " . $res) }
    :if ([:len [:tostr ($s->"fwe")]] > 0) do={ :set res ($res . " fw " . ($s->"fwe") . "!") }
    :if ([:tostr ($s->"wfb")] = "1") do={ :set res ({%MGR028 res=$res%}) }
    # von BPDU-Guard gesperrte Ports (TODO 100): kurz in der Spalte, ausführlich unter der Tabelle
    :if ([:len ($s->"bpdu")] > 0) do={
      :set res ("BPDU! " . $res)
      :set ($bw->[:len $bw]) ($name . ": " . [:tostr ($s->"bpdu")])
    }
    :if (![$cfmEnrolled $d]) do={ :set res {%MGR029%} }
    # Ist ohne Stand (eingetragen, nicht aufgenommen): "-" wie in der Spalte Zuletzt, kein einzelnes "v" (TODO 111)
    :local ist "-"; :if ([:len [:tostr ($s->"v")]] > 0) do={ :set ist ("v" . [:tostr ($s->"v")]) }
    :put ([$cfmPad $name $nw] . [$cfmPad ($d->"ring") 5] . [$cfmPad ("v" . ($rg->("r" . ($d->"ring")))) 7] . [$cfmPad $ist 7] . [$cfmPad [:pick $res 0 25] 26] . [$cfmPad $sv 4] . [$cfmPad $ros 16] . $age)
  }
  :foreach x in=$bw do={ :put ({%MGR030 x=$x%}) }
}

# ---------- Audit (Hand-Objekte auf einem Gerät) ----------
:global cfmAudit do={
  :global cfmLower
  :global cfmInvLoad; :global cfmExec; :global cfmHook; :global cfmHostName
  :local hn [$cfmHostName $host]; :local host $hn
  :local d ([$cfmInvLoad]->$host)
  :if ([:typeof $d] != "array") do={ :error ({%MGR031 host=$host%}) }
  :local o $op; :if ([:len $o] = 0) do={ :set o "report" }
  :local s $sel; :if ([:len $s] = 0) do={ :set s "all" }
  :if ($o != "report" and [:len $sel] = 0) do={ :error {%MGR032%} }
  :local r [$cfmExec ip=($d->"ip") cmd=(":global cfmArg {\"mode\"=\"audit\";\"op\"=\"" . $o . "\";\"sel\"=\"" . $s . "\"}; /system script run cfm-agent")]
  :put ($r->"output")
  :global cfmWrite; :global cfmMB
  $cfmWrite ([$cfmMB] . "/state/" . [$cfmLower $host] . "/audit.txt") ($r->"output")
  $cfmHook ev="audit" host=$host
}

# ---------- Rückkanal: Status + Export bei den Geräten abholen ----------
# Geräte haben am Manager nur Lesezugriff; der Manager (User cfm auf dem Gerät)
# holt cfm/out/status.json und – wenn neu – cfm/out/export.rsc nach state/<name>/.
:global cfmCollect do={
  :global cfmLower
  :global cfmInvLoad; :global cfmMB; :global cfmJson; :global cfmEnrolled; :global cfmFileEx; :global cfmHostName
  :local hn [$cfmHostName $host]; :local host $hn
  :local b [$cfmMB]
  :local n 0
  :foreach name,d in=[$cfmInvLoad] do={
    :if (([:len $host] = 0 or $host = $name) and [:len [:tostr ($d->"ip")]] > 0 and [$cfmEnrolled $d]) do={
      :if ([:typeof ([/ping ($d->"ip") count=1 as-value]->"time")] = "time") do={
        :local sd ($b . "/state/" . [$cfmLower $name])
        :local old [$cfmJson ($sd . "/status.dat")]
        :local got ""
        # cfm/out zuerst: seit 0.9.2 liegen Status und Export dort, auch auf Geräten mit flash/ (RAM, TODO 129); flash/cfm/out
        # nur noch für Agents 0.9.1 (APL077 räumt es beim ersten Lauf von 0.9.2 weg)
        :foreach p in={"cfm/out";"flash/cfm/out"} do={
          :if ($got = "") do={
            :onerror e in={ /tool/fetch url=("sftp://" . ($d->"ip") . "/" . $p . "/status.json") user="cfm" dst-path=($sd . "/status.dat") as-value; :set got $p } do={}
          }
        }
        :if ($got != "") do={
          :set n ($n + 1)
          :local new [$cfmJson ($sd . "/status.dat")]
          :if ([:tostr ($new->"et")] != [:tostr ($old->"et")] or ![$cfmFileEx ($sd . "/export.rsc")]) do={
            :onerror e in={ /tool/fetch url=("sftp://" . ($d->"ip") . "/" . $got . "/export.rsc") user="cfm" dst-path=($sd . "/export.rsc") as-value } do={}
          }
          # offener CSR (DS3.6): holen, wenn neu; erledigt -> weg (der Signer liest state/<name>/tls.csr)
          :local nc [:tostr ($new->"csr")]
          :if ([:len $nc] > 0) do={
            :if ($nc != [:tostr ($old->"csr")] or ![$cfmFileEx ($sd . "/tls.csr")]) do={
              :onerror e in={ /tool/fetch url=("sftp://" . ($d->"ip") . "/" . $got . "/tls.csr") user="cfm" dst-path=($sd . "/tls.csr") as-value } do={ :log warning ({%MGR033 name=$name e=$e%}) }
            }
          } else={
            :if ([$cfmFileEx ($sd . "/tls.csr")]) do={ :onerror e in={ /file/remove ($sd . "/tls.csr") } do={} }
          }
        }
      }
    }
  }
  :return $n
}

# ---------- Archiv aufräumen (DG2.4) ----------
# Behält die letzten archiveKeep Versionen (global.rsc, Standard 5) und alle Versionen, die ein
# Ring nutzt oder die ein Gerät meldet (angewendet, ausstehend, als fehlerhaft markiert).
:global cfmArchivePrune do={
  :global cfmLower
  :global cfmMB; :global cfmRings; :global cfmInvLoad; :global cfmJson; :global cfmG
  :local b [$cfmMB]
  :local rg [$cfmRings]
  :local k [:tonum $keep]
  :if ([:typeof $k] != "num") do={ :set k [:tonum ($cfmG->"archiveKeep")] }
  :if ([:typeof $k] != "num") do={ :set k 5 }
  :if ($k < 1) do={ :set k 1 }
  :local used ({})
  :foreach r in={"r0";"r1";"r2";"latest"} do={ :set ($used->[:tostr ($rg->$r)]) 1 }
  :foreach name,d in=[$cfmInvLoad] do={
    :local s [$cfmJson ($b . "/state/" . [$cfmLower $name] . "/status.dat")]
    :foreach f in={"v";"pending";"bad";"target"} do={ :if ([:len [:tostr ($s->$f)]] > 0) do={ :set ($used->[:tostr ($s->$f)]) 1 } }
  }
  :local lim ([:tonum ($rg->"latest")] - $k)
  :local pre ($b . "/archive/v")
  :local n 0
  :foreach f in=[/file/find where name~("^" . $pre . "[0-9]+\$") and type="directory"] do={
    :local vs [:pick [/file/get $f name] [:len $pre] 99]
    :if ([:tonum $vs] <= $lim and [:typeof ($used->$vs)] = "nothing") do={
      :local dd ($pre . $vs)
      # index.dat zuerst: eine halb gelöschte Version gilt damit sofort als nicht vorhanden
      :onerror e in={ /file/remove [find where name=($dd . "/index.dat")] } do={}
      :foreach x in=[/file/find where name~("^" . $dd . "/") and type!="directory"] do={ /file/remove $x }
      :local ds [/file/find where name~("^" . $dd . "(/|\$)") and type="directory"]
      :for i from=([:len $ds] - 1) to=0 step=-1 do={ :onerror e in={ /file/remove [:pick $ds $i] } do={} }
      :set n ($n + 1)
    }
  }
  :if ($n > 0) do={ :log info ({%MGR034 n=$n k=$k%}) }
  :return $n
}
