#de ap1.post.rsc – freie Befehle NACH allen Rollen, nur für ap1.
#de Idempotent schreiben (wird bei jedem Apply ausgeführt). Mit cfmEnsure
#de angelegte Objekte werden verwaltet (inkl. Aufräumen), direkte Befehle nicht.
#en ap1.post.rsc – free commands AFTER all roles, only for ap1.
#en Write them idempotent (they run with every apply). Objects created with
#en cfmEnsure are managed (including the cleanup), direct commands are not.
:global cfmSet; :global cfmEnsure
$cfmSet m="/system/leds/settings" p=({"all-leds-off"="never"})
#de Beispiel: zusätzlicher statischer DNS-Eintrag nur auf diesem Gerät
#en Example: additional static DNS entry only on this device
# $cfmEnsure m="/ip/dns/static" k="post:dns:printer" p=({"name"="printer.internal";"address"="192.168.20.20"})
