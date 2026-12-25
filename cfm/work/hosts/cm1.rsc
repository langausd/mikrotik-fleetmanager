#de cm1 – Primary Config-Manager + CAPsMAN (Beispiel: RB5009 / hAP ax³)
#de Rollen/IP/Ring stehen in meta/inventory.rsc, hier nur, was dieses Gerät betrifft.
#en cm1 – primary config manager + CAPsMAN (example: RB5009 / hAP ax³)
#en Roles/IP/ring are in meta/inventory.rsc, here only what concerns this device.
:global cfmHost {
  "ports"={"ether1"="trunk";"ether2"="trunk-ap";"ether3"="access:10"}
}
#de Beispiel: gemeinsame Daten nur für dieses Gerät ändern:
#en Example: change shared data only for this device:
# :global cfmVlans; :set ($cfmVlans->"119"->"l3") "no"
