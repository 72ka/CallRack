#!/usr/bin/env python3
"""Maintain changelog.json for the feed: which apps were added, removed or updated.

Compares the freshly built catalog.json against the previous one (fetched from the
live feed), prepends dated entries, and writes build/public/changelog.json. The
log accumulates on the feed across builds (the previous changelog.json is fetched
forward), so there's no need to commit it to git. The CallRack app reads it.

Usage: python3 tools/build_changelog.py --catalog build/public/catalog.json \\
                 --feed https://72ka.github.io/CallRack --out build/public/changelog.json
"""
import argparse
import datetime
import json
import os
import sys
import urllib.request

MAX_ENTRIES = 1000


def fetch_json(url):
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "CallRack"})
        with urllib.request.urlopen(req, timeout=60) as r:
            return json.load(r)
    except Exception:
        return None


def apps_by_name(catalog):
    return {a["name"]: a for a in (catalog.get("apps") or [])} if catalog else {}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--catalog", required=True)   # the newly built catalog.json
    ap.add_argument("--feed", required=True)       # live feed base URL
    ap.add_argument("--out", required=True)
    args = ap.parse_args()

    new = apps_by_name(json.load(open(args.catalog)))
    prev = fetch_json(args.feed.rstrip("/") + "/catalog.json")
    log = fetch_json(args.feed.rstrip("/") + "/changelog.json") or {"version": 1, "entries": []}
    entries = log.get("entries") or []

    if prev is None:
        # First run (no previous catalog on the feed): start tracking from now,
        # don't flood the log by marking every existing app as "added".
        print("changelog: no previous catalog, seeding empty history")
        json.dump({"version": 1, "entries": entries}, open(args.out, "w"),
                  ensure_ascii=False, indent=2)
        return

    old = apps_by_name(prev)
    today = datetime.datetime.utcnow().strftime("%Y-%m-%d")
    fresh = []

    for name in sorted(set(new) - set(old)):
        a = new[name]
        fresh.append({"date": today, "change": "added", "name": name,
                      "title": a.get("title", name), "version": str(a.get("version", "")),
                      "category": a.get("category", "")})
    for name in sorted(set(old) - set(new)):
        a = old[name]
        fresh.append({"date": today, "change": "removed", "name": name,
                      "title": a.get("title", name), "version": str(a.get("version", ""))})
    for name in sorted(set(new) & set(old)):
        ov, nv = str(old[name].get("version", "")), str(new[name].get("version", ""))
        if ov and nv and ov != nv:
            fresh.append({"date": today, "change": "updated", "name": name,
                          "title": new[name].get("title", name), "from": ov, "to": nv,
                          "category": new[name].get("category", "")})

    if fresh:
        entries = fresh + entries           # newest first
        entries = entries[:MAX_ENTRIES]
        print("changelog: +%d entries (%d total)" % (len(fresh), len(entries)))
    else:
        print("changelog: no changes")

    json.dump({"version": 1, "entries": entries}, open(args.out, "w"),
              ensure_ascii=False, indent=2)


if __name__ == "__main__":
    main()
