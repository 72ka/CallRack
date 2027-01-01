# CallRack — instructions for Copilot

CallRack is a homebrew app store (feed) for the **Commodore Callback 8020**, a
Sailfish OS phone with a hardware keypad/D-pad. The feed is built by GitHub
Actions and published to GitHub Pages. When you onboard or edit an app, follow
these rules exactly — they are what a human reviewer checks.

## How an app is listed
Two files describe every third-party app:

- `external-sources.yaml` — where the RPM comes from. One entry:
  ```yaml
  - name: <real-package-name>        # the RPM's %{NAME}, NOT a guess
    repo: <owner>/<repo>             # latest GitHub release is used
    asset: "*aarch64.rpm"            # or "*noarch.rpm"; glob that keeps matching
  ```
  Other source kinds: `{name, chum}` (SailfishOS:Chum), `{name, url}` (fixed URL),
  `{name, itch}` (itch.io). `name` must equal the RPM's package name.

- `catalog/apps.yaml` — the metadata, keyed by the **same real package name**:
  ```yaml
  <real-package-name>:
    category: <Category>
    title: <short human name>        # from the app's .desktop Name=
    summary: <one line, <= ~60 chars>
    description: >
      2-3 plain sentences: what it does, that it is for the Callback if relevant,
      and credit to the upstream project if this is a fork.
    author: <upstream author>
    homepage: https://github.com/<owner>/<repo>
  ```

Own apps live in `apps/<name>/` and have a `build:` section instead of an
external source. Do not invent fields the schema does not use.

**Adding a new third-party app: use one file per app** — write
`external-sources.d/<package>.yaml` (a YAML list with the one source) and
`catalog/apps.d/<package>.yaml` (the mapping keyed by the package name), instead
of appending to the big `external-sources.yaml` / `catalog/apps.yaml`. The build
reads the big file plus every fragment, and one file per app means parallel PRs
never edit the same file, so they merge without conflicts. Only edit the big
files to change an app that already lives there.

## Requisites before listing (hard gate)
- The latest release must ship an **aarch64 or noarch RPM**.
- The licence must be **redistributable FOSS** (GPL/LGPL/AGPL, Apache-2.0, MIT,
  BSD, MPL-2.0, ISC, Zlib, etc.). If the licence is unclear or proprietary, **do
  not list it** — leave a note for a human.
- Keep the upstream credit (author + homepage). Never claim affiliation with
  Commodore, Jolla or Sailfish.

## Risky classification (category: Risky)
Set `category: Risky` (hidden until the user enables “Show risky apps”) when the
app is privileged or system-modifying. Signals, read from the RPM:
- Sailjail `Permissions=` contains sensitive data/telephony permissions:
  `CommunicationHistory, Contacts, Phone, Calls, Messages, Location, Accounts,
  Calendar, Secrets, Bluetooth, NFC, Sharing, RemovableMedia`.
- `Sandboxing=Disabled`.
- Install **scriptlets** (`%pre/%post…`), especially ones that touch `/usr`,
  `/etc`, run `systemctl`/`devel-su`, or patch system files.
- A **systemd user service**, particularly auto-started (`*.wants/`).
Common low-stakes permissions (Audio, Microphone, Camera, Pictures, Internet,
MediaIndexing, Documents) do **not** by themselves make an app Risky.

A Risky app's description must say plainly what makes it risky (e.g. “reads your
SMS/MMS history”, “patches the system keyboard”). Risky apps are never
auto-merged — a human approves them.

## Writing style for descriptions
Plain English, factual, concrete. No marketing fluff, no emoji, no headings.
Say what the app does; mention the Callback only if it matters; credit forks’
originals. Do not invent features.

## Automation already in the repo
`tools/discover.py` finds candidate repos, `tools/app_audit.py` reads the RPM and
produces the deterministic facts + Risky verdict + FOSS gate, `tools/propose.py`
writes both files and opens a draft PR, `tools/describe.py` polishes the prose via
GitHub Models. Reuse `app_audit.py` rather than re-deriving these facts by hand.
Validate YAML after editing (`python3 -c "import yaml,sys; yaml.safe_load(open('catalog/apps.yaml'))"`).
