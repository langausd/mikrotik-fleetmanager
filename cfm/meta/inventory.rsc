# ============================================================
#de cfm – Inventar (Manager-Metadaten, NICHT versioniert, wirkt sofort)
#de Key = Identity (= Name des Hostfiles hosts/<name>.rsc)
#de  serial  RouterBoard-Seriennummer (CHR/x86: Software-ID). Gerätetausch = hier ändern
#de          + $cfmEnroll name=<name> ip=<aktuelle IP> auf dem Manager.
#de  role    base ist immer aktiv; weitere: router, switch, ap, capsman, manager, manager-backup
#de          (Kombinationen per Komma, z.B. "router,manager"). Mit APs braucht genau ein Gerät capsman
#de  ring    Rollout-Ring 0 (Canary) .. 2
#de  ip      MGMT-IP (VLAN mgmtVlan), /24
#de Wird von $cfmEnroll automatisch ergänzt/aktualisiert.
#en cfm – inventory (metadata of the manager, NOT versioned, takes effect at once)
#en Key = identity (= name of the host file hosts/<name>.rsc)
#en  serial  RouterBoard serial number (CHR/x86: software ID). Device replaced = change it here
#en          + $cfmEnroll name=<name> ip=<current IP> on the manager.
#en  role    base is always active; others: router, switch, ap, capsman, manager, manager-backup
#en          (combinations with commas, e.g. "router,manager"). With APs exactly one device needs capsman
#en  ring    rollout ring 0 (canary) .. 2
#en  ip      management IP (VLAN mgmtVlan), /24
#en $cfmEnroll adds and updates entries automatically.
# ============================================================
:global cfmInv {
  "cm1"={"serial"="SERIAL-CM1";"role"="switch,capsman,manager";"ring"=2;"ip"="192.168.10.2"};
  "cm2"={"serial"="SERIAL-CM2";"role"="switch,manager-backup";"ring"=0;"ip"="192.168.10.3"};
  "rtr1"={"serial"="SERIAL-RTR1";"role"="router";"ring"=2;"ip"="192.168.10.251"};
  "sw1"={"serial"="SERIAL-SW1";"role"="switch";"ring"=1;"ip"="192.168.10.21"};
  "ap1"={"serial"="SERIAL-AP1";"role"="ap";"ring"=0;"ip"="192.168.10.31"};
  "ap2"={"serial"="SERIAL-AP2";"role"="ap";"ring"=1;"ip"="192.168.10.32"}
}
