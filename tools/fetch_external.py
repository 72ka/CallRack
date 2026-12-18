#!/usr/bin/env python3
"""Download third-party app RPMs listed in external-sources.yaml into the out dir.

Each source is either:
  - a fixed URL:            {name, url}
  - a GitHub repo (latest release, auto-updating): {name, repo, asset?}
    `repo` is "owner/name"; `asset` is an optional glob to pick the asset
    (e.g. "*aarch64.rpm"). When several RPM assets match, aarch64 is preferred,
    then noarch. The GitHub API is called with GITHUB_TOKEN / GH_TOKEN if set
    (recommended in CI to avoid the low anonymous rate limit).

Usage:    python3 tools/fetch_external.py [--out build/rpms]
"""
import argparse
import fnmatch
import json
import os
import sys
import urllib.request

try:
    import yaml
except ImportError:
    sys.exit("python3-yaml is missing")

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def _http(url, headers=None):
    req = urllib.request.Request(url, headers=headers or {"User-Agent": "CallRack"})
    return urllib.request.urlopen(req, timeout=60)


def _api_get(url):
    headers = {"User-Agent": "CallRack", "Accept": "application/vnd.github+json"}
    tok = os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN")
    if tok:
        headers["Authorization"] = "Bearer " + tok
    with _http(url, headers) as r:
        return json.load(r)


def resolve_latest_asset(repo, pattern):
    """Return (filename, download_url) of the best RPM in the repo's latest release."""
    data = _api_get("https://api.github.com/repos/%s/releases/latest" % repo)
    assets = [a for a in (data.get("assets") or []) if a["name"].endswith(".rpm")]
    if pattern:
        assets = [a for a in assets if fnmatch.fnmatch(a["name"], pattern)]
    if not assets:
        raise RuntimeError("no matching .rpm asset in the latest release of %s" % repo)
    def rank(name):
        if "aarch64" in name:
            return 0
        if "noarch" in name:
            return 1
        return 2
    assets.sort(key=lambda a: rank(a["name"]))
    a = assets[0]
    return a["name"], a["browser_download_url"]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.join(ROOT, "build", "rpms"))
    args = ap.parse_args()
    os.makedirs(args.out, exist_ok=True)
    data = yaml.safe_load(open(os.path.join(ROOT, "external-sources.yaml"))) or {}
    sources = data.get("sources") or []
    print("Fetching third-party RPMs: %d item(s)" % len(sources))
    for s in sources:
        try:
            if s.get("repo"):
                fname, url = resolve_latest_asset(s["repo"], s.get("asset"))
            else:
                url = s["url"]
                fname = s.get("filename") or os.path.basename(url.split("?")[0])
            dst = os.path.join(args.out, fname)
            with _http(url) as r, open(dst, "wb") as f:
                f.write(r.read())
            print("  %s <- %s" % (fname, url))
        except Exception as e:
            print("  ERROR %s: %s" % (s.get("repo") or s.get("url"), e), file=sys.stderr)
            sys.exit(1)


if __name__ == "__main__":
    main()
