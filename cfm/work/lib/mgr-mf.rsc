# ============================================================
# cfm lib/mgr-mf.rsc – manifest rules: which files a device gets (DG2.5)
# Belongs to the version: $cfmManifests loads this file from the version a device gets (archive/vN, in the dry run
# plan/). So a new file that a role needs takes effect exactly from the version that brings it along – even while the
# installed manager code is older (TODO 47). Keep the rules backward compatible: files that older versions do not have
# are optional.
#   $cfmMfWant name=<host> role=<roles, separated by commas> fx=<file index of the version>
#   -> list {path; import 1/0; required 1/0} in import order
# Feature modules lib/<role>.<feature>.rsc (DG4.6) go to all devices with this role without a rule of their own.
# ============================================================

:global cfmMfWant do={
  :global cfmLower
  :local rl ("," . [:tostr $role] . ",")
  :local want ({})
  :set ($want->[:len $want]) ({"lib/lib.rsc";1;1})
  # Wi-Fi part of the library (DG4.3) only for devices that render Wi-Fi (the CAPsMAN from cm has one of these roles)
  :if ($rl ~ ",(ap|capsman|manager),") do={ :set ($want->[:len $want]) ({"lib/lib-wifi.rsc";1;1}) }
  :set ($want->[:len $want]) ({"lib/agent.rsc";0;1})
  # Manager functions: all modules lib/mgr-*.rsc of the version (installed by the role manager)
  :if ($rl ~ ",manager") do={
    :foreach p,h in=$fx do={ :if ($p ~ "^lib/mgr-") do={ :set ($want->[:len $want]) ({$p;0;1}) } }
  }
  :foreach f in={"global.rsc";"vlans.rsc";"profiles.rsc";"wifi.rsc";"wireguard.rsc"} do={ :set ($want->[:len $want]) ({$f;1;1}) }
  # optional (DN1.1): static leases
  :set ($want->[:len $want]) ({"leases.rsc";1;0})
  # optional (DP2.2): MLAG pairs
  :set ($want->[:len $want]) ({"mlag.rsc";1;0})
  # optional (DN3.1): DNS of the routers (upstreams, ad lists, exceptions, forwarding, query log)
  :set ($want->[:len $want]) ({"dns.rsc";1;0})
  # authorized_keys.<user> (DS3.3, personal admin SSH keys per user): optional, no /import (not a RouterOS script); base
  # only reads the files of the users from users
  :foreach p,h in=$fx do={ :if ($p ~ "^authorized_keys\\.") do={ :set ($want->[:len $want]) ({$p;0;0}) } }
  # Bookmarks for WebFig (DT3.2): the loader bookmark "cfm" starts them from the device - the editor only on the
  # manager, the monitor also on the CAPsMAN, cfm-DNS on the routers; optional, no /import
  :if ($rl ~ ",manager") do={ :set ($want->[:len $want]) ({"web/cfm-editor.js";0;0}) }
  :if ($rl ~ ",(capsman|manager)") do={ :set ($want->[:len $want]) ({"web/cfm-monitor.js";0;0}) }
  # DNS self-service (DN3.2) on the routers
  :if ($rl ~ ",router,") do={ :set ($want->[:len $want]) ({"web/cfm-dns.js";0;0}) }
  # Feature modules (DG4.6): lib/<role>.<feature>.rsc for every role of the device and base, without importing them -
  # the role only loads a module with $cfmFeat if the device uses the feature (or reads a script body with $cfmBody).
  # Optional (upload-seed.sh only uploads those needed). capsman.* also to the role manager: without a device with role
  # capsman the primary manager is the CAPsMAN (DW1.5, like lib-wifi.rsc). The admin SSH keys only if the version
  # contains an authorized_keys.<user>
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
