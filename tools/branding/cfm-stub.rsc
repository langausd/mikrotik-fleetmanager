# cfm stub (DO1.8): default config in the branding package, runs after every reset (reset button, reset-configuration
# without no-defaults, Netinstall with -r). Goal: the device is reachable in the onboarding VLAN 88 (DO1.4) by DHCP and
# at 192.168.88.1, the manager logs in as admin with the onboarding key (ssh-exec) - no sticker password.
# Limit of RouterOS: 2 minutes run time. No Wi-Fi, no firewall (the onboarding VLAN is isolated); stage 2 of the
# push (DO1.5) replaces everything by the device-specific bootstrap (reset-configuration no-defaults=yes skips
# this stub, run-after-reset runs the bootstrap).
# Source: tools/branding/build.py inserts the public onboarding key for @ONBKEY@ and the texts of the language and
# creates both scripts from it: default config without the block @CAPS-START@…@CAPS-END@, CAPs mode script without the
# block @DEFAULT-START@…@DEFAULT-END@.
# The factory password stays ($defconfPassword), it is not needed.
:delay 5s
/system/identity/set name="cfm-new"
# all Ethernet ports in one bridge (like the factory config); without VLAN filtering: VLAN 88 arrives untagged on the
# onboarding port
:if ([:len [/interface/bridge/find where name="bridge"]] = 0) do={ /interface/bridge/add name=bridge }
:foreach i in=[/interface/ethernet/find] do={
  :local n [/interface/ethernet/get $i name]
  :if ([:len [/interface/bridge/port/find where interface=$n]] = 0) do={ :onerror e in={ /interface/bridge/port/add bridge=bridge interface=$n } do={} }
}
# Factory address and DHCP client side by side (DO1.6: the manager finds the device by either)
:if ([:len [/ip/address/find where address="192.168.88.1/24"]] = 0) do={ /ip/address/add address=192.168.88.1/24 interface=bridge }
:if ([:len [/ip/dhcp-client/find where interface=bridge]] = 0) do={ /ip/dhcp-client/add interface=bridge disabled=no add-default-route=yes use-peer-dns=yes }
# Onboarding key for admin (the file has to exist for /user/ssh-keys/import)
:onerror e in={ /file/remove [find where name="cfm-onboard.pub"] } do={}
/file/add name=cfm-onboard.pub contents="@ONBKEY@"
:delay 1s
:onerror e in={ /user/ssh-keys/import public-key-file=cfm-onboard.pub user=admin } do={ :log warning ({%BRD010 e=$e%}) }
# only SSH (and Winbox for an emergency on site); the rest off
/ip/service/set [find where name="ssh"] disabled=no
/ip/service/set [find where name!="ssh" and name!="winbox"] disabled=yes
:onerror e in={ /ip/ssh/set known-hosts-validation=no } do={}
/system/note/set show-at-login=yes note={%BRD011%}
# @CAPS-START@ CAP mode (reset button ~10 s on PoE devices): radios may stay on as a CAP, the bootstrap removes them
:onerror e in={ /interface/wifi/cap/set enabled=yes discovery-interfaces=bridge } do={}
:log info {%BRD013%}
# @CAPS-END@
# @DEFAULT-START@ only in the default config
:log info {%BRD012%}
# @DEFAULT-END@
