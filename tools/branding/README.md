# `tools/branding/` – cfm branding package (DO1.8, DT3.3, TODO 79)

*Deutsch: [README_de.md](README_de.md)*

Plan and open questions: [docs/en/NETINSTALL.md](../../docs/en/NETINSTALL.md). The branding package (`.dpk`) is built by
MikroTik's "Branding maker" in your mikrotik.com account. `build.py` puts everything together, ready to build. No package
has run on hardware yet.

## What the package does

* **Back to onboarding after every reset:** the default configuration is the cfm stub. The device is called `cfm-new`,
  gets an address via DHCP in onboarding VLAN 88 (plus `192.168.88.1`) and lets the manager in with the onboarding key,
  without the sticker password.
* **cfm on the WebFig login page:** next to "Login" there is a "cfm" button. It logs in to the REST API with the user
  and password from the form and starts cfm-Editor, cfm-Monitor or cfm-DNS from the device, no bookmark needed.
* **cfm logo** on the login page and as an ASCII logo in the terminal.

## Building

```bash
tools/branding/build.py --key onboard.pub --index2 index2.html
```

* `--key`: the public onboarding key (one line `ssh-ed25519 …`). One pair for all sites; each manager gets the private
  part in its vault (user `cfm-onb`, NETINSTALL.md 2.2, DO1.8.1):

  ```bash
  openssl genpkey -algorithm ed25519 -out onboard.key      # private: keep it safe, not in the repo
  ssh-keygen -y -f onboard.key > onboard.pub               # for --key
  sed -n 2p onboard.key                                    # manager: $cfmSecret key=onboard.key value="<line>"
  ```
* `--index2`: MikroTik's default `index2.html`, downloaded from the Branding Maker. The script checks the required
  elements of the login page and includes `cfm.css` and `cfm.js`. Without the option, the snippet to paste by hand is
  included instead.
* `--lang de|en` picks the language (otherwise as for the other tools). Result in `dist/branding-<lang>/`: `default-config.rsc`, `caps-mode.rsc`, `webfig/`, `logo/` and an `INSTRUCTIONS.md`
  that says field by field what goes where, including the options.

Then fill in the fields in the Branding Maker, press MAKE, download the `.dpk` and install it like a package (file onto
the device, reboot). Check it on a spare device first (NETINSTALL.md, step 2 and O8).

## Files

| File | Content |
|---|---|
| `cfm-stub.rsc` | source for the default configuration and the CAPs mode script (blocks `@CAPS-…@` and `@DEFAULT-…@`), texts as IDs `BRDnnn` |
| `webfig/cfm.js`, `webfig/cfm.css` | "cfm" button and menu on the login page; deliberately close to `tools/editor/cfm-loader.js` (DT3.2), changes there belong here too |
| `webfig/index2.fragment.html` | the two lines to paste by hand |
| `logo/cfm-logo.png`, `logo/ascii-logo.txt` | logo for WebFig and the terminal; `logo/make-logo.py` redraws the PNG (needs Pillow) |
| `skins/` | skin for the group `cfm-dns`, no file yet (see there) |
| `build.py`, `build-test.py` | putting it together and tests, also in the browser against a mock REST API (GitHub Action) |
