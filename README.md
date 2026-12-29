<p align="center">
  <img src="icon.png" alt="CallRack" width="200">
</p>

# CallRack

**A community app store for the Commodore Callback 8020** (the Sailfish OS keypad phone).
Free and open apps, installed with a tap — no account, no fees, no gatekeeping.

CallRack is a small store app you run on the phone: it browses a catalog of apps and
installs them for you. It needs **no root** — it works like tapping a downloaded file,
you just confirm the system prompt.

It's **optimized for the Callback 8020's D-pad and small display**: you drive it with the
arrow keys and the select button, and everything is laid out in large, legible rows — no
precise tapping needed.

<p align="center">
  <img src="screenshot.png" alt="CallRack on the phone" width="260">
</p>

---

## Install CallRack on your phone (one-time setup)

The phone can't install directly from a web link, so the **first** install is manual —
you only do this once.

1. **Allow untrusted software** on the phone (Settings → Untrusted software / Apps).
   CallRack and its apps are community packages, not from the official store.
2. **Download the CallRack package** on your computer:

   **https://72ka.github.io/CallRack/harbour-callrack.rpm**

3. **Connect the phone with a USB cable** and copy that `.rpm` file onto the phone
   (for example into *Downloads*).
4. On the phone, open the **Files** app, tap the `.rpm`, and confirm the installation.
5. **Open CallRack**, browse apps by category, and tap **Install** on anything you like
   (it downloads the app and the system installer finishes it — just confirm).

**After this, CallRack updates itself.** CallRack and every app appear in its own
catalog, so new versions — **including CallRack's own** — are installed from inside the
app. No cable needed again.

**Removing:** long-press an app on the home screen, like any other app.

**Troubleshooting CallRack itself:** if the app misbehaves — especially right after
an update — **uninstall it and install it fresh**. Long-press CallRack on the home
screen to remove it, then repeat the one-time setup above (steps 2–4). A clean
reinstall clears up most issues.

---

## Features

- **No root, no account, no fees.** Installs the way tapping a downloaded file does —
  you just confirm the system prompt ("untrusted software" enabled once).
- **One-tap install** of Sailfish RPMs *and* Android APKs (via Android App Support).
- **Self-updating** — CallRack updates itself and every installed app from inside the
  app. It checks for updates across **everything you have installed** (one catalog fetch
  + a cheap local version read), with an **Update all**. No cable after the first setup.
- **A real, browsable store** — a curated catalog you can explore:
  - **Categories** (localized), collapsible on the web page.
  - **Full-text search** across name, summary, category and author — tuned for the T9
    keypad (debounced so multi-tap isn't eaten; focus lands in the field).
  - **Favorites** and an **Installed** view.
  - **Screenshots** and a **"What's new"** changelog on each app's page.
- **Many sources, one place.** CallRack lists apps *wherever they already live* and
  mirrors them into one feed:
  - **GitHub releases** (auto-updating — a new release reaches users automatically),
  - **SailfishOS Chum**, **itch.io** free downloads, **Android APKs**, and
    self-hosted packages.
- **Integrity checked.** Every mirrored package is **SHA-256 verified** before it's
  handed to the installer. Apps are labelled **Android** vs **Sailfish**.
- **Installs dependencies too.** When an app needs extra packages from the feed (e.g.
  **Pure Maps** and its map libraries), CallRack downloads the whole set and installs it
  **in one go** via its helper — dependencies first — instead of making you find and
  install each library by hand.
- **Made for the Callback 8020.** Keypad/D-pad navigation, and a **Czech / German /
  Polish** UI with localized category names.
- **Serverless feed.** A static feed on GitHub Pages (`catalog.json` + a standard zypper
  `repodata/` + the RPMs/icons), rebuilt nightly so new upstream releases show up on
  their own. A bot also **discovers new Callback apps** on GitHub daily and opens a
  **draft PR** for each (adding it to `external-sources.yaml`); you review and merge the
  ones you want. Each repo is proposed only once — it remembers what it has surfaced in
  `discovered-seen.yaml` — so a found-but-unmerged app does not reappear every day;
  delete a line there to have it resurface.
- **Curated & community-driven.** Anyone can submit via pull request; each submission is
  **vetted** (dependencies, install scriptlets, license) before it's listed. There's also
  a **web storefront** at the Pages URL.

---

## How CallRack compares

Different tools for different jobs — here's where CallRack fits next to the other ways to
get apps on a Sailfish phone.

### vs SailfishOS Chum
Chum is a community **OBS repository** you enable on the phone; apps must be **built and
published on Chum's OBS**, and its client is touch-oriented and general-Sailfish.
CallRack needs **no repo to enable and no OBS** — it lists apps from wherever they already
are (GitHub, itch.io, **Android APKs**, and even **Chum itself**), curated and localized
**for the Callback**, keypad-first, one-tap, no root.
*(Chum's strength: it's a true zypper repo with dependency resolution and a large
catalog. CallRack installs packages directly, but when an app needs other feed packages
— e.g. Pure Maps and its map libraries — CallRack fetches the whole set and installs it
in one go through its helper, so you don't have to hunt down dependencies.)*

### vs [Harpoon](https://github.com/JuhaniLehtimaeki/Harpoon)
Harpoon is a **personal installer/updater**: you add **each app yourself** by its repo
URL, link or QR code, and it keeps them updated (even in the background). There is **no
catalog to browse** — you have to already know the app you want.
CallRack is a **curated storefront**: you **browse and discover** a vetted collection of
Callback apps by category, search, favorites and screenshots — **without knowing any
URLs** — and it also installs **Android APKs** and **itch.io** apps and marks Android vs
Sailfish.
*(Harpoon's strengths worth knowing: background auto-update when the app is closed,
subscribing to any repo without waiting for curation, QR/link adding, list
export/import, and signed-provenance checks. CallRack checks for updates when you open it
or on demand, and its catalog is curated rather than open-ended.)*

### vs Store8020
Store8020 is another community store app for the Callback, with a similar idea — a
catalog, GitHub-release and Chum sources, `pkcon` install. The difference is in the
**safety trade-offs** (based on its published source and README at the time of writing):

- **Sandboxing.** CallRack's app runs **inside the Sailfish (Sailjail) sandbox**.
  Store8020 runs **unsandboxed** (`Sandboxing=Disabled`). For an app that downloads
  packages off the internet, the sandbox is a real containment boundary — without it, a
  bug or a hostile download has the run of your account.
- **Download integrity.** CallRack **SHA-256-verifies every package** it serves (the sums
  are baked into the feed when it is built) before the installer ever sees it. Store8020
  checks Chum packages against Chum's own metadata, but **does not checksum
  GitHub-release downloads at all** — only their size and the RPM magic bytes — so a
  tampered or corrupted release asset is not caught.
- **Least-privilege installs.** CallRack keeps privileged work in a **separate, optional
  helper** that only ever acts on packages **in the CallRack feed** (checked against the
  live catalog) and only for the install/remove you ask for; remove the helper and that
  power is gone. Store8020 installs from the app's own unsandboxed process, with no such
  feed allowlist.

None of this means Store8020 is malicious — it's an open project — but an **unsandboxed
installer with unverified GitHub downloads is a wider attack surface** than CallRack's.
Either way, both install RPMs that run with full rights once on the device, so install
only what you trust.

In short: **Chum** = build-on-OBS repo, **Harpoon** = bring-your-own-URL updater,
**Store8020** = an unsandboxed store, **CallRack** = a curated, multi-source, sandboxed
**store** made for the Callback 8020.

---

## Developers — add your app!

**This is meant to be a community repository of free apps for the Callback 8020.**
If you make something for this phone, **please add it here** so everyone can find and
install it in one place.

- It's for **free and open apps**, available to users **at no cost**.
- **No rules about how you built it.** We don't care if you used an IDE, a template, or
  an LLM — **fully "vibecoded" apps are welcome**, as long as they're actually good and
  useful on the device.
- Keep it a normal Sailfish `harbour-` app and publish an RPM — that's it.

### How to add your app
Open a pull request (or an issue with the link) adding your app. Two ways:

**A) You already publish an RPM in your GitHub Releases** (recommended — it auto-updates):
add it to [`external-sources.yaml`](external-sources.yaml):
```yaml
sources:
  - name: harbour-yourapp          # your package name
    repo: youruser/yourapp         # your GitHub repo
    asset: "*.rpm"                 # which release asset to take
```
CallRack's CI then always pulls your **latest release** — cut a new release and users
get the update automatically.

**B) Your app is a pure-QML app whose source lives here:** drop the sources in
`apps/harbour-yourapp/` and add a `build:` section in [`catalog/apps.yaml`](catalog/apps.yaml).
CI builds the RPM for you.

In both cases, add the app's metadata (title, category, description, screenshots) to
[`catalog/apps.yaml`](catalog/apps.yaml) under your package name. The app icon is taken
from your RPM automatically.

### Add screenshots (shown on the app's page)
Please include a few — they're displayed, swipeable, on your app's page in CallRack.

1. Put the image files in the repo's top-level [`screenshots/`](screenshots/) folder,
   e.g. `screenshots/harbour-yourapp-1.png`.
2. List them under your app in [`catalog/apps.yaml`](catalog/apps.yaml):
   ```yaml
   harbour-yourapp:
     title: Your App
     # …
     screenshots:
       - harbour-yourapp-1.png
       - harbour-yourapp-2.png
   ```

Tips: **PNG or JPG**, real captures from the device (it's **480×640**, portrait), name
them after your package so they don't clash, and keep them a sensible size (a few hundred
KB each). You can list as many as you like; they appear in the order given. A
**`changelog:`** field in the same entry is shown as "What's new".

**Tip — enable update detection:** add an `X-CallRack-Version` key to your app's
`.desktop` (under `[Desktop Entry]`), matching your app version, e.g.:
```ini
[Desktop Entry]
X-CallRack-Version=1.0
```
CallRack reads this from the installed app to tell whether it's up to date. Without it,
the app still installs fine, but CallRack can only show "Installed" (it can't offer
"Update") and warns the user that it can't tell the installed version. (Apps built here
get this key injected automatically.)

### Content / data packs (no launcher) — ambiences, dictionaries, libraries

CallRack isn't only for launchable apps. **Launcher-less packages are welcome** — e.g.
Sailfish **ambience/theme packs** (`.ambience` + wallpapers under `/usr/share/ambience/`,
picked up by the Ambiences switcher and by apps like Callback Scenes), keypad
dictionaries, or shared libraries. They install the same no-root way (the system
installer writes to `/usr/share/…` as root). Put them in a fitting category — e.g.
**`Ambiences`** or **`Libraries`** — in `catalog/apps.yaml`.

Because such a pack ships **no `.desktop`**, CallRack can't read an `X-CallRack-Version`,
so by default it shows **Install** only (no "Update" badge) — which is fine for packs
that rarely change. If you *do* want update detection, ship a tiny **hidden** desktop
marker at `/usr/share/applications/<pkg>.desktop` carrying the version and no launcher:
```ini
[Desktop Entry]
Type=Application
NoDisplay=true
Name=<Your Pack>
X-CallRack-Version=1.0
```
CallRack then detects it as installed, reads the version, and offers updates — without
adding any icon to the home screen.

---

## How it works

On every push, GitHub Actions builds/collects all the RPMs and publishes a **feed** to
GitHub Pages: `catalog.json` + a standard zypper repo (`repodata/`) + the RPMs and icons.
The CallRack app on the phone reads `catalog.json`. The feed lives at
**https://72ka.github.io/CallRack/** and uses the same conventions as the Commodore App
Store (harbour RPMs, PackageKit install), so apps behave the same as store apps.

See the per-file comments and `tools/` for the build scripts. Developer notes:
- `catalog/apps.yaml` — app metadata (+ a `build:` section for apps built here).
- `external-sources.yaml` — third-party apps pulled from GitHub Releases.
- `apps/harbour-callrack/` — the store client (compiled C++/QML, built in CI).

---

## Author

Jan Heřman (72ka) · YouTube: Andrew Tesla · 2hp@seznam.cz

Not affiliated with Commodore or Jolla. Each listed app keeps its own authorship and license.
