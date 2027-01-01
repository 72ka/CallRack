#!/usr/bin/env python3
"""Discover candidate Callback apps on GitHub.

Searches for repositories whose description mentions the Commodore Callback and
whose latest release ships an aarch64/noarch RPM, and writes a *candidates*
list. It does NOT add anything to the feed — a human reviews the list and adds
wanted entries to external-sources.yaml. (Auto-installing arbitrary third-party
RPMs into a store would be a supply-chain risk.)

Each repo is reported only once: the ones found are remembered in a seen-list
(discovered-seen.yaml) and skipped on later runs, so an app that is discovered
but not yet filed does not reappear every day. The feed (external-sources.yaml)
is skipped too. Delete a repo from the seen-list to have it surface afresh.

Usage:  python3 tools/discover.py [--out build/public/discovered.json]
                                   [--seen discovered-seen.yaml] [--no-remember]
Uses GITHUB_TOKEN / GH_TOKEN if set (recommended for the search rate limit).
"""
import argparse
import datetime
import json
import os
import sys
import time
import urllib.parse
import urllib.request

try:
    import yaml
except ImportError:
    yaml = None

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def api(url):
    headers = {"User-Agent": "CallRack-discover", "Accept": "application/vnd.github+json"}
    tok = os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN")
    if tok:
        headers["Authorization"] = "Bearer " + tok
    req = urllib.request.Request(url, headers=headers)
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.load(r)


def existing_repos():
    """Repos already in external-sources.yaml or its drop-in fragments
    (external-sources.d/), so a filed app is not rediscovered."""
    repos = set()
    if not yaml:
        return repos
    srcs = []
    try:
        data = yaml.safe_load(open(os.path.join(ROOT, "external-sources.yaml"))) or {}
        srcs += list(data.get("sources") or [])
    except Exception:
        pass
    ddir = os.path.join(ROOT, "external-sources.d")
    if os.path.isdir(ddir):
        for fn in sorted(os.listdir(ddir)):
            if not fn.endswith((".yaml", ".yml")):
                continue
            try:
                frag = yaml.safe_load(open(os.path.join(ddir, fn))) or []
            except Exception:
                continue
            if isinstance(frag, dict):
                frag = frag.get("sources") or [frag]
            if isinstance(frag, list):
                srcs += [s for s in frag if isinstance(s, dict)]
    for s in srcs:
        if s.get("repo"):
            repos.add(s["repo"].lower())
    return repos


def load_seen(path):
    """The repos discovery has already surfaced, as a list of entries."""
    if not yaml or not os.path.exists(path):
        return []
    try:
        data = yaml.safe_load(open(path)) or {}
        return list(data.get("seen") or [])
    except Exception:
        return []


def save_seen(path, entries):
    """Write the seen-list back, one entry per repo, sorted and de-duplicated."""
    if not yaml:
        print("PyYAML missing: not remembering discovered apps", file=sys.stderr)
        return
    uniq = {}
    for e in entries:
        repo = (e.get("repo") or "").strip()
        if repo and repo.lower() not in uniq:
            uniq[repo.lower()] = e
    ordered = [uniq[k] for k in sorted(uniq)]
    header = ("# Repos that discovery has already surfaced, so they are not reported again\n"
              "# even before they are added to external-sources.yaml. Delete an entry to let\n"
              "# that repo be discovered (and notified) afresh.\n")
    with open(path, "w") as fh:
        fh.write(header)
        yaml.safe_dump({"seen": ordered}, fh, sort_keys=False, allow_unicode=True)


def pick_rpm(assets):
    rpms = [a for a in assets if a["name"].endswith(".rpm")
            and "debuginfo" not in a["name"] and "debugsource" not in a["name"]]
    for a in rpms:
        if "aarch64" in a["name"]:
            return a
    for a in rpms:
        if "noarch" in a["name"]:
            return a
    return rpms[0] if rpms else None


def write_markdown(path, cands):
    """Issue body: a stable marker + a table of candidates (empty-safe)."""
    out = ["<!-- callrack-discover -->", ""]
    if not cands:
        out.append("No new Commodore Callback apps were found in the latest run.")
    else:
        out.append("These Commodore Callback apps ship an RPM release on GitHub and "
                   "are **not in the feed yet**. Review each and, for the ones you "
                   "want, add an entry to `external-sources.yaml` + `catalog/apps.yaml`.")
        out.append("")
        out.append("| Repo | Asset | Version | Lang | Description |")
        out.append("|---|---|---|---|---|")
        for c in cands:
            desc = (c.get("description") or "").replace("|", "\\|").replace("\n", " ")
            out.append("| [%s](https://github.com/%s) | `%s` | %s | %s | %s |" % (
                c["repo"], c["repo"], c["asset"], c.get("version", ""),
                c.get("language", ""), desc[:120]))
    out += ["", "_Opened/updated automatically by the daily discovery job. "
            "Adding apps is a manual review step (supply-chain safety)._"]
    with open(path, "w") as fh:
        fh.write("\n".join(out) + "\n")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.join(ROOT, "build", "public", "discovered.json"))
    ap.add_argument("--seen", default=os.path.join(ROOT, "discovered-seen.yaml"),
                    help="file remembering repos already surfaced, so they are not reported twice")
    ap.add_argument("--no-remember", action="store_true",
                    help="do not add the newly found repos to the seen-list")
    ap.add_argument("--remember", metavar="DISCOVERED_JSON",
                    help="do not search; just merge the candidates from this discovered.json "
                         "into the seen-list and exit (used after PRs are opened)")
    args = ap.parse_args()

    if args.remember:
        try:
            cands = json.load(open(args.remember)).get("candidates") or []
        except Exception as e:
            print("remember: cannot read %s: %s" % (args.remember, e), file=sys.stderr)
            return
        entries = load_seen(args.seen)
        today = datetime.date.today().isoformat()
        for c in cands:
            entries.append({"repo": c["repo"], "asset": c.get("asset", ""),
                            "version": c.get("version", ""), "first_seen": today})
        save_seen(args.seen, entries)
        print("remembered %d repo(s) in %s" % (len(cands), args.seen))
        return

    known = existing_repos()
    self_repo = os.environ.get("GITHUB_REPOSITORY", "").lower()
    if self_repo:
        known.add(self_repo)
    # Repos already surfaced before: skip them too, so they do not reappear each day.
    seen_entries = load_seen(args.seen)
    known |= {(e.get("repo") or "").lower() for e in seen_entries if e.get("repo")}
    queries = ['"Commodore Callback" in:description,readme',
               '"Callback 8020" in:description,readme']
    found = {}
    for q in queries:
        try:
            d = api("https://api.github.com/search/repositories?per_page=50&q=" +
                    urllib.parse.quote(q))
        except Exception as e:
            print("search failed (%s): %s" % (q, e), file=sys.stderr)
            continue
        for r in d.get("items", []):
            full = r["full_name"]
            if full.lower() in known or full in found:
                continue
            try:
                rel = api("https://api.github.com/repos/%s/releases/latest" % full)
            except Exception:
                continue
            a = pick_rpm(rel.get("assets") or [])
            if not a:
                continue
            found[full] = {
                "repo": full,
                "asset": a["name"],
                "url": a["browser_download_url"],
                "version": rel.get("tag_name", ""),
                "description": r.get("description") or "",
                "language": r.get("language") or "",
                "stars": r.get("stargazers_count", 0),
            }
            time.sleep(0.2)

    cands = sorted(found.values(), key=lambda c: c["repo"].lower())
    os.makedirs(os.path.dirname(args.out), exist_ok=True)
    with open(args.out, "w") as fh:
        json.dump({"generated": int(time.time()), "candidates": cands}, fh,
                  ensure_ascii=False, indent=2)
    write_markdown(os.path.splitext(args.out)[0] + ".md", cands)

    # Remember the ones found now, so a later run ignores them even if still unfiled.
    if cands and not args.no_remember:
        today = datetime.date.today().isoformat()
        for c in cands:
            seen_entries.append({"repo": c["repo"], "asset": c["asset"],
                                 "version": c.get("version", ""), "first_seen": today})
        save_seen(args.seen, seen_entries)

    print("discovered %d new candidate(s) (not in the feed or seen before):" % len(cands))
    for c in cands:
        print("  %-40s %s  [%s]" % (c["repo"], c["asset"], c["language"]))


if __name__ == "__main__":
    main()
