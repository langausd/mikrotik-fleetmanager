# ============================================================
# cfm lib/mgr-version.rsc – Version des Frameworks (TODO 106, DG1.5)
# Im Repo steht hier die Version des nächsten Releases mit "-dev" (SemVer MAJOR.MINOR.PATCH, DG1.6, docs/de/RELEASE.md).
# tools/upload-seed.sh hängt beim Hochladen den Git-Stand an, z.B. "0.9.0-dev (a1b2c3d)", "(a1b2c3d, geändert)"
# bei nicht committeten Änderungen, nach einem Tag "v0.9.0" bzw. "(v0.9.0-3-ga1b2c3d)". $cfmStatus zeigt
# den Wert in der ersten Zeile. Nicht von Hand auf dem Manager ändern.
# ============================================================
:global cfmVersion "0.9.0-dev"
