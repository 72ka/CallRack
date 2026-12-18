<p align="center">
  <img src="icon.png" alt="CallRack" width="200">
</p>

# CallRack

**A community app store for the Commodore Callback 8020** (the Sailfish OS keypad phone).
Free and open apps, installed with a tap — no account, no fees, no gatekeeping.

CallRack is a small store app you run on the phone: it browses a catalog of apps and
installs them for you. It needs **no root** — it works like tapping a downloaded file,
you just confirm the system prompt.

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

---

## What's inside

Open the app to browse the current catalog — things like weather, podcasts, a music
player, a tasks/CalDAV client, a forum client, and CallRack itself. The list grows as
developers add their apps.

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
