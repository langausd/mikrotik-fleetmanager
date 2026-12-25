# ============================================================
# Role capsman – wifi CAPsMAN for all APs (DW1.5)
#  Renders the complete CAPsMAN configuration from wifi.rsc (SSIDs, security, PPSK, channel pools, pinning,
#  provisioning) and switches on the service in the management VLAN. The passphrases come from the vault by secret push.
#  Independent of the config manager: the CAPsMAN belongs on a device that does not depend on a VM. Moving it = move the
#  role in the inventory (e.g. $cfmEnroll … role=), the APs follow through the manifest (addresses, names, certificates
#  – role ap). Without a device with this role the primary manager stays the CAPsMAN (transition, $cfmCheck warns).
# ============================================================
:global cfmCapsmanOn
:if ([:typeof $cfmCapsmanOn] = "nothing") do={ :error {%WIF033%} }
$cfmCapsmanOn
