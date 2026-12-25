# ============================================================
#de cfm – DNS der Router (Upstreams, Cache, Adlisten, Weiterleitungen, Log, Selbstbedienung, eigene Einträge)
#de Alle Schlüssel und Beispiel: Admin-Guide 4.8, Sperren freischalten 10.1
#de Doku: docs/de/admin-guide.md im Release-Archiv, github.com/langausd/mikrotik-fleetmanager
#de Leer bleibt es bei ({}) - ein leeres {} liest RouterOS als Codeblock (Syntaxfehler beim /import).
#en cfm – DNS of the routers (upstreams, cache, ad lists, forwarding, log, self-service, own entries)
#en All keys and an example: admin guide 4.8, allowing blocked names 10.1
#en Docs: docs/en/admin-guide.md in the release archive, github.com/langausd/mikrotik-fleetmanager
#en Leave ({}) if it is empty - RouterOS reads an empty {} as a code block (syntax error with /import).
# ============================================================
:global cfmDns ({})
