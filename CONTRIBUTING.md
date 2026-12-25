# Contributing

*[Deutsch](CONTRIBUTING_de.md)*

`mikrotik-fleetmanager` is the whole project: **cfm** ("config manager"), the configuration management running on
the MikroTik devices, plus the tools and interfaces around it (`tools/`). `cfm:<key>` on an object means
"config-managed".

cfm is licensed under the [Mozilla Public License 2.0](LICENSE). You may use it for anything, including commercial
use and alongside your own code under a different license. If you distribute modified cfm files, you must make those
changes available under the same license. New files of your own (site data, your own roles, feature modules) remain
yours.

**Please contribute extensions and fixes back**, even if you only use them internally and the license does not
require it. Every site running cfm benefits.

* **Bugs and ideas:** open an issue on GitHub with the RouterOS version, device model and the message from the log
  (`/log print where message~"cfm"`). Please leave out site data (names, addresses, MACs, keys). Issues are fixed on
  a best-effort basis, without guaranteed response times. Breaking changes are avoided where possible; if one is
  unavoidable, the release notes explain the migration under "Umstellung nötig" (DG1.8).
* **Changes:** open a pull request against `main`. What it needs is described in the admin guide (chapters on custom
  templates and feature modules): `tools/rsc-check.py` without errors, tests in the CHR lab (`tools/chr-lab/`), and an
  entry in `docs/de/DECISIONS.md` if behavior changes. Breaking changes follow the rules in DG1.6.
* **Language:** Documentation and messages exist in English and German (DG1.7), code comments are English, commit messages,
  `DECISIONS.md` and `TODO.md` German. In the templates (`cfm/work/*.rsc`, `hosts/`, `cfm/meta/`) every comment is in both
  languages, as `#de …` and `#en …` (DG1.7.4). New documents start in English with a German `_de` variant. Issues and pull
  requests are welcome in English or German.
