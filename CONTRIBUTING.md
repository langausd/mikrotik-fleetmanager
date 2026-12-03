# Contributing

*[Deutsch](CONTRIBUTING_de.md)*

cfm is licensed under the [Mozilla Public License 2.0](LICENSE). You may use it for anything, including commercial
use and alongside your own code under a different license. If you distribute modified cfm files, you must make those
changes available under the same license. New files of your own (site data, your own roles, feature modules) remain
yours.

**Please contribute extensions and fixes back**, even if you only use them internally and the license does not
require it. Every site running cfm benefits.

* **Bugs and ideas:** open an issue on GitHub with the RouterOS version, device model and the message from the log
  (`/log print where message~"cfm"`). Please leave out site data (names, addresses, MACs, keys).
* **Changes:** open a pull request against `main`. What it needs is described in the admin guide (chapters on custom
  templates and feature modules): `tools/rsc-check.py` without errors, tests in the CHR lab (`tools/chr-lab/`), and an
  entry in `docs/DECISIONS.md` if behaviour changes. Breaking changes follow the rules in DG1.6.
* **Language:** Until 1.0 most documentation and code comments are German; by 1.0 documentation and framework will be
  bilingual (English/German, DG1.7). New documents start in English with a German `_de` variant. Issues and pull
  requests are welcome in English or German.
