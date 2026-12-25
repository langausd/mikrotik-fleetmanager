#de ap1 – Access Point (Beispiel: cAP ax), Uplink ether1, ether2 für ein Endgerät
#de Ein fester WLAN-Kanal für diesen AP gehört nach wifi.rsc -> radios (der CAPsMAN setzt ihn).
#en ap1 – access point (example: cAP ax), uplink ether1, ether2 for an end device
#en A fixed Wi-Fi channel for this AP belongs into wifi.rsc -> radios (the CAPsMAN sets it).
:global cfmHost {
  "ports"={"ether1"="trunk-ap";"ether2"="access:20"}
}
