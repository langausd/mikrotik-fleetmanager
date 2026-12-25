# cfm onboarding stage 2 – uploaded by the manager as cfm-go.auto.rsc and executed at once: empty the configuration
# completely (no leftovers of factory firewall/DHCP) and after the reboot run exactly the bootstrap for this device. The
# manager replaces @PATH@.
/system/reset-configuration no-defaults=yes skip-backup=yes run-after-reset="@PATH@"
