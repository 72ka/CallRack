# vendor/

Prebuilt third-party RPMs that CallRack hosts itself, for data packages that
have nowhere else to live (no upstream GitHub release). CI copies `vendor/*.rpm`
into the feed. Metadata for each lives in `catalog/apps.yaml` (key = package name).

- `tt9-dictionary-cs-cz-*.noarch.rpm` — Czech T9 keypad dictionary
  (`/usr/share/keypad/cs-CZ.sqlite`, Requires tt9-layouts; GPL-2.0-or-later AND
  CC-BY-SA-4.0). Source project: /workspace Callback commodore-cs-CZ-t9.
