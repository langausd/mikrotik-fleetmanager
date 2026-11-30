# ============================================================
# cfm lib/mgr-mf.rsc – Manifest-Regeln: welche Dateien ein Gerät bekommt (DG2.5)
# Gehört zur Version: $cfmManifests lädt diese Datei aus der Version, die ein Gerät bekommt
# (archive/vN, beim Probelauf plan/). Eine neue Datei, die eine Rolle braucht, wirkt damit genau
# ab der Version, die sie mitbringt – auch solange der installierte Manager-Code älter ist (TODO 47).
# Regeln abwärtskompatibel halten: Dateien, die ältere Versionen nicht haben, sind optional.
#   $cfmMfWant name=<Host> role=<Rollen, kommagetrennt> fx=<Dateiindex der Version>
#   -> Liste {Pfad; Import 1/0; Pflicht 1/0} in Importreihenfolge
# Feature-Module lib/<Rolle>.<Feature>.rsc (DG4.6) gehen ohne eigene Regel an alle Geräte mit dieser Rolle.
# ============================================================

:global cfmMfWant do={
  :global cfmLower
  :local rl ("," . [:tostr $role] . ",")
  :local want ({})
  :set ($want->[:len $want]) ({"lib/lib.rsc";1;1})
  # WLAN-Teil der Bibliothek (DG4.3) nur für Geräte, die WLAN rendern (der CAPsMAN aus cm hat eine dieser
  # Rollen); optional: Versionen vor DG4.3 haben ihn noch in lib.rsc
  :if ($rl ~ ",(ap|capsman|manager),") do={ :set ($want->[:len $want]) ({"lib/lib-wifi.rsc";1;0}) }
  :set ($want->[:len $want]) ({"lib/agent.rsc";0;1})
  # Manager-Funktionen: alle Module lib/mgr-*.rsc der Version (installiert die Rolle manager)
  :if ($rl ~ ",manager") do={
    :foreach p,h in=$fx do={ :if ($p ~ "^lib/mgr-") do={ :set ($want->[:len $want]) ({$p;0;1}) } }
  }
  :foreach f in={"global.rsc";"vlans.rsc";"profiles.rsc";"wifi.rsc";"wireguard.rsc"} do={ :set ($want->[:len $want]) ({$f;1;1}) }
  # optional (DN1.1): ältere Versionen haben keine leases.rsc - Ringe auf einer solchen bleiben gültig
  :set ($want->[:len $want]) ({"leases.rsc";1;0})
  # optional (DP2.2): MLAG-Paare; ältere Versionen haben keine mlag.rsc
  :set ($want->[:len $want]) ({"mlag.rsc";1;0})
  # optional (DN3.1): DNS der Router (Upstreams, Adlisten, Ausnahmen, Weiterleitungen, Abfrage-Log)
  :set ($want->[:len $want]) ({"dns.rsc";1;0})
  # authorized_keys.<user> (DS3.3, persönliche Admin-SSH-Keys je User): optional, kein /import (kein
  # RouterOS-Skript); base liest nur die Dateien der User aus users
  :foreach p,h in=$fx do={ :if ($p ~ "^authorized_keys\\.") do={ :set ($want->[:len $want]) ({$p;0;0}) } }
  # Lesezeichen für WebFig (DT3.2): das Lade-Lesezeichen "cfm" startet sie vom Gerät - der Editor nur auf
  # dem Manager, der Monitor auch auf dem CAPsMAN, cfm-DNS auf den Routern; optional, kein /import (ältere Versionen haben kein web/)
  :if ($rl ~ ",manager") do={ :set ($want->[:len $want]) ({"web/cfm-editor.js";0;0}) }
  :if ($rl ~ ",(capsman|manager)") do={ :set ($want->[:len $want]) ({"web/cfm-monitor.js";0;0}) }
  # DNS-Selbstbedienung (DN3.2) auf den Routern
  :if ($rl ~ ",router,") do={ :set ($want->[:len $want]) ({"web/cfm-dns.js";0;0}) }
  # Feature-Module (DG4.6): lib/<Rolle>.<Feature>.rsc für jede Rolle des Geräts und base, ohne Import - die
  # Rolle lädt ein Modul per $cfmFeat nur, wenn das Gerät das Feature nutzt (bzw. liest einen Skript-Rumpf per
  # $cfmBody). Optional (ältere Versionen haben keine). capsman.* auch an die Rolle manager: Ohne Gerät mit
  # Rolle capsman ist der Primary-Manager CAPsMAN (DW1.5, wie lib-wifi.rsc). Die Admin-SSH-Keys nur, wenn die
  # Version eine authorized_keys.<user> enthält
  :local rs (",base" . $rl)
  :if ($rl ~ ",manager,") do={ :set rs ($rs . "capsman,") }
  :local ak false
  :foreach p,h in=$fx do={ :if ($p ~ "^authorized_keys\\.") do={ :set ak true } }
  :foreach p,h in=$fx do={
    :if ($p ~ "^lib/[a-z-]+\\.[a-z0-9-]+\\.rsc\$") do={
      :local r [:pick $p 4 [:find $p "." 4]]
      :if ($rs ~ ("," . $r . ",") and ($p != "lib/base.sshkeys.rsc" or $ak)) do={ :set ($want->[:len $want]) ({$p;0;0}) }
    }
  }
  :set ($want->[:len $want]) ({("hosts/" . [$cfmLower $name] . ".rsc");1;0})
  :set ($want->[:len $want]) ({"roles/base.rsc";1;1})
  :if ($rl ~ ",manager-backup,") do={ :set ($want->[:len $want]) ({"roles/manager.rsc";0;1}) }
  :foreach r in=[:toarray $role] do={ :set ($want->[:len $want]) ({("roles/" . $r . ".rsc");1;1}) }
  :set ($want->[:len $want]) ({("hosts/" . [$cfmLower $name] . ".post.rsc");1;0})
  :return $want
}
