#!/usr/bin/env bash
# Hook for the Proxmox community scripts (var_post_install, runs as root on the PVE host after a container has been
# created, environment CTID, HN, …): set the tag and enter the lease at once (cfm-lease-pve.py hook).
# In /usr/local/community-scripts/default.vars:  var_post_install=/usr/local/sbin/cfm-lease-hook.sh
# An error does not abort anything: the container stays, the timer tries again with the next run.
/usr/local/sbin/cfm-lease-pve.py hook || echo "cfm-lease: Eintrag fehlgeschlagen - der Timer versucht es wieder"
exit 0
