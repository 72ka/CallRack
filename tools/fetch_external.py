#!/usr/bin/env python3
"""Download third-party app RPMs listed in external-sources.yaml into the out dir.

Usage:    python3 tools/fetch_external.py [--out build/rpms]
"""
import argparse
import os
import sys
import urllib.request

try:
    import yaml
except ImportError:
    sys.exit("python3-yaml is missing")

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.join(ROOT, "build", "rpms"))
    args = ap.parse_args()
    os.makedirs(args.out, exist_ok=True)
    data = yaml.safe_load(open(os.path.join(ROOT, "external-sources.yaml"))) or {}
    sources = data.get("sources") or []
    print("Fetching third-party RPMs: %d item(s)" % len(sources))
    for s in sources:
        url = s["url"]
        fname = s.get("filename") or os.path.basename(url.split("?")[0])
        dst = os.path.join(args.out, fname)
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "CallRack"})
            with urllib.request.urlopen(req, timeout=60) as r, open(dst, "wb") as f:
                f.write(r.read())
            print("  %s <- %s" % (fname, url))
        except Exception as e:
            print("  ERROR %s: %s" % (url, e), file=sys.stderr)
            sys.exit(1)


if __name__ == "__main__":
    main()
