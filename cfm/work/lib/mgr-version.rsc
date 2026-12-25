# ============================================================
# cfm lib/mgr-version.rsc – version of the framework (TODO 106, DG1.5)
# In the repo this is the version of the next release with "-dev" (SemVer MAJOR.MINOR.PATCH, DG1.6, docs/de/RELEASE.md).
# tools/upload-seed.sh appends the Git state when uploading, e.g. "0.9.0-dev (a1b2c3d)", with a note if there are
# uncommitted changes, after a tag "v0.9.0" or "(v0.9.0-3-ga1b2c3d)". $cfmStatus shows the value in its first line. Do
# not change it by hand on the manager.
# ============================================================
:global cfmVersion "1.1.0-dev"
