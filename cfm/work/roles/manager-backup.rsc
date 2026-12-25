# ============================================================
# Role manager-backup – backup config manager
#  Identical to the role manager, but:
#   * no CAPsMAN (DW1.5: own role capsman, move it to another device in case of a failure)
#   * cfm-mgr mirrors the primary (live/, archive/, meta/, state/) and refuses releases until it has been promoted with
#     $cfmPromoteManager.
# ============================================================
:global cfmDl
:global cfmIsBackup true
/import file-name=($cfmDl . "/roles/manager.rsc") verbose=no
:set cfmIsBackup false
