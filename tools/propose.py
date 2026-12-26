#!/usr/bin/env python3
"""Propose one discovered app as an external-sources.yaml entry.

Given a repo from a discovered.json (see discover.py), append a source entry for
it to external-sources.yaml so that merging the PR lists the app in the feed.
Only external-sources.yaml is edited — `name` there is just a label and the RPM
is fetched by its asset glob, so the change is always well-formed. The catalog
metadata (title/category/description) is only suggested in the PR body, because
its key must be the real package name (read from the RPM), which we do not know
here; the maintainer pastes it after a look.

Usage:  python3 tools/propose.py --from build/public/discovered.json \
                --repo owner/name [--sources external-sources.yaml] [--body-out body.md]

Prints nothing to the files and exits 0 if the repo is already present.
"""
import argparse
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def pkg_from_asset(asset, repo):
    """Best-guess package name from an RPM asset filename (label only)."""
    base = asset[:-4] if asset.endswith(".rpm") else asset
    for suf in (".aarch64", ".noarch", ".armv7hl", ".x86_64", ".i486"):
        base = base.replace(suf, "")
    parts = base.split("-")
    keep = []
    for p in parts:
        if p and p[0].isdigit():  # the version starts here
            break
        keep.append(p)
    name = "-".join(keep).strip("-")
    return name or repo.split("/")[-1]


def asset_glob(asset):
    """A glob that keeps matching across releases, mirroring the file's convention."""
    low = asset.lower()
    if "aarch64" in low or "arm64" in low:
        return "*aarch64.rpm"
    if "noarch" in low:
        return "*noarch.rpm"
    return asset  # fall back to the exact name


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--from", dest="src", default=os.path.join(ROOT, "build", "public", "discovered.json"))
    ap.add_argument("--repo", required=True)
    ap.add_argument("--sources", default=os.path.join(ROOT, "external-sources.yaml"))
    ap.add_argument("--body-out")
    args = ap.parse_args()

    cands = json.load(open(args.src)).get("candidates") or []
    cand = next((c for c in cands if c.get("repo", "").lower() == args.repo.lower()), None)
    if not cand:
        print("propose: %s not among the candidates" % args.repo)
        return

    text = open(args.sources).read()
    if ("repo: %s" % cand["repo"]) in text:
        print("propose: %s already in external-sources.yaml; nothing to add" % cand["repo"])
        return

    name = pkg_from_asset(cand.get("asset", ""), cand["repo"])
    glob = asset_glob(cand.get("asset", ""))
    entry = ("\n  # --- discovered: %s ---\n"
             "  - name: %s\n"
             "    repo: %s\n"
             "    asset: \"%s\"\n") % (cand["repo"], name, cand["repo"], glob)
    # The sources list runs to the end of the file, so appending stays valid YAML.
    with open(args.sources, "a") as fh:
        fh.write(entry)
    print("propose: added %s (%s) to external-sources.yaml" % (cand["repo"], name))

    if args.body_out:
        desc = cand.get("description") or "(no description)"
        body = (
            "Discovered on GitHub: a Commodore Callback app that ships an RPM but was not in "
            "the feed. This draft adds it to `external-sources.yaml`.\n\n"
            "| | |\n|---|---|\n"
            "| **Repo** | [%s](https://github.com/%s) |\n"
            "| **Release** | `%s` (%s) |\n"
            "| **Language** | %s |\n"
            "| **Stars** | %s |\n\n"
            "> %s\n\n"
            "**Before merging, review:** the licence allows redistribution · the RPM's "
            "dependencies resolve on the Callback · the install scriptlets are safe.\n\n"
            "Optionally add catalog metadata — paste into `catalog/apps.yaml`, and set the key "
            "to the **real package name** (the `name` in the RPM, which may differ from `%s`):\n\n"
            "```yaml\n"
            "%s:\n"
            "  title: %s\n"
            "  category: Utilities   # review\n"
            "  summary: %s\n"
            "  author: %s\n"
            "  homepage: https://github.com/%s\n"
            "```\n\n"
            "_Opened automatically by the daily discovery job; merging is the manual review step._\n"
        ) % (
            cand["repo"], cand["repo"], cand.get("version", ""), cand.get("asset", ""),
            cand.get("language", ""), cand.get("stars", 0), desc.replace("\n", " "),
            name, name, name.replace("harbour-", "").replace("-", " ").title() or name,
            desc.replace("\n", " ")[:80], cand["repo"].split("/")[0], cand["repo"],
        )
        with open(args.body_out, "w") as fh:
            fh.write(body)


if __name__ == "__main__":
    main()
