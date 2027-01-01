#!/usr/bin/env python3
"""Download third-party app RPMs listed in external-sources.yaml into the out dir.

Each source is either:
  - a fixed URL:            {name, url}
  - a GitHub repo (latest release, auto-updating): {name, repo, asset?}
    `repo` is "owner/name"; `asset` is an optional glob to pick the asset
    (e.g. "*aarch64.rpm"). When several RPM assets match, aarch64 is preferred,
    then noarch. The GitHub API is called with GITHUB_TOKEN / GH_TOKEN if set
    (recommended in CI to avoid the low anonymous rate limit).
  - a SailfishOS Chum package (auto-finds the newest build in the highest
    target): {name, chum, arch?}. `chum` is the package name; `arch` defaults
    to trying aarch64 then noarch.
  - an itch.io free download: {name, itch, asset?}. `itch` is "user/game-slug";
    the page is scraped (no API key) for a signed download URL at build time.
    Only for pages whose terms allow redistributing the unmodified file.

Usage:    python3 tools/fetch_external.py [--out build/rpms]
"""
import argparse
import fnmatch
import http.cookiejar
import json
import os
import re
import sys
import urllib.parse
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


def _get_json_url(url):
    """Fetch and parse a JSON document, or None on any error (feed may be down
    or not published yet on the very first build)."""
    try:
        with _http(url) as r:
            return json.load(r)
    except Exception:  # noqa: BLE001 - feed missing/unreachable is expected sometimes
        return None


def resolve_latest_asset(repo, pattern, exts=(".rpm",)):
    """Return (filename, download_url) of the best asset in the repo's latest release."""
    data = _api_get("https://api.github.com/repos/%s/releases/latest" % repo)
    assets = [a for a in (data.get("assets") or []) if a["name"].endswith(tuple(exts))]
    if pattern:
        assets = [a for a in assets if fnmatch.fnmatch(a["name"], pattern)]
    if not assets:
        raise RuntimeError("no matching %s asset in the latest release of %s"
                           % ("/".join(exts), repo))
    def rank(name):
        if "aarch64" in name or "arm64" in name:
            return 0
        if "noarch" in name:
            return 1
        return 2
    assets.sort(key=lambda a: rank(a["name"]))
    a = assets[0]
    return a["name"], a["browser_download_url"]


CHUM_BASE = "https://repo.sailfishos.org/obs/sailfishos:/chum/"
_chum_targets = None


_link_cache = {}


def _list_links(url):
    # Chum directory listings are large (1000+ RPMs) and were re-fetched for every chum
    # package, so an occasional CI timeout dropped whatever package was unlucky (e.g.
    # ownKeepass survived but its libs did not, or vice versa). Cache each listing and
    # retry a few times, so one successful fetch serves every package reliably.
    import re
    import time
    if url in _link_cache:
        return _link_cache[url]
    last = None
    for attempt in range(3):
        try:
            with _http(url) as r:
                html = r.read().decode("utf-8", "ignore")
            links = re.findall(r'href="([^"]+)"', html)
            _link_cache[url] = links
            return links
        except Exception as e:  # noqa: BLE001 - transient network/listing error, retry
            last = e
            time.sleep(1 + attempt)
    raise last


def _chum_target_dirs():
    """Return Chum '<ver>_aarch64' target dirs, sorted low -> high by version."""
    global _chum_targets
    if _chum_targets is None:
        dirs = []
        for h in _list_links(CHUM_BASE):
            h = h.strip("/")
            if h.endswith("_aarch64"):
                try:
                    key = tuple(int(x) for x in h[:-len("_aarch64")].split("."))
                except ValueError:
                    continue
                dirs.append((key, h))
        dirs.sort()
        _chum_targets = [h for _, h in dirs]
    return _chum_targets


def resolve_chum(pkg, arch=None):
    """Find the newest RPM for package `pkg` in the highest Chum target.
    Returns (filename, download_url)."""
    import re
    pat = re.compile(re.escape(pkg) + r"-\d")
    subs = [arch, "noarch"] if arch else ["aarch64", "noarch"]
    for tgt in reversed(_chum_target_dirs()):          # highest version first
        for sub in subs:
            url = CHUM_BASE + tgt + "/" + sub + "/"
            try:
                files = _list_links(url)
            except Exception:
                continue
            rpms = [f for f in files if f.endswith(".rpm")
                    and "debuginfo" not in f and "debugsource" not in f
                    and pat.match(f)]
            if rpms:
                rpms.sort()                            # newest version last
                return rpms[-1], url + rpms[-1]
    raise RuntimeError("no Chum RPM found for %s" % pkg)


_ITCH_UA = "Mozilla/5.0 (X11; Linux x86_64; rv:128.0) Gecko/20100101 Firefox/128.0"


def resolve_itch(game, pattern, exts=(".rpm",)):
    """Return (filename, download_url) for the best matching upload on an itch.io
    page. `game` is "user/slug". Works for free downloads with no API key. The
    signed URL is short-lived (~60 s), so the caller must download it right away.

    itch no longer inlines the upload list on the game page; it is now on a
    tokenised download page reached via POST /download_url. We handle both."""
    if "/" not in game:
        raise RuntimeError("itch source must be 'user/game', got %r" % game)
    user, slug = game.split("/", 1)
    base = "https://%s.itch.io/%s" % (user, slug)
    cj = http.cookiejar.CookieJar()
    opener = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(cj))
    opener.addheaders = [("User-Agent", _ITCH_UA)]

    def get(url):
        with opener.open(url, timeout=60) as r:
            return r.read().decode("utf-8", "ignore")

    def post(url, csrf):
        body = urllib.parse.urlencode({"csrf_token": csrf}).encode()
        req = urllib.request.Request(url, data=body, headers={
            "User-Agent": _ITCH_UA, "Accept": "application/json",
            "X-Requested-With": "XMLHttpRequest"})
        with opener.open(req, timeout=60) as r:
            return json.load(r)

    def csrf_of(html):
        m = re.search(r'csrf_token"\s+value="([^"]+)"', html)
        return m.group(1) if m else None

    def uploads_of(html):
        out = []
        for mm in re.finditer(r'data-upload_id="(\d+)"', html):
            seg = html[mm.start():mm.start() + 400]
            fn = re.search(r'title="([^"]+)"', seg)
            out.append((mm.group(1), fn.group(1) if fn else ""))
        return out

    html = get(base)
    csrf = csrf_of(html)
    if not csrf:
        raise RuntimeError("no csrf_token on %s" % base)
    uploads = uploads_of(html)
    if not uploads:                                   # new flow: tokenised download page
        dl = post(base + "/download_url", csrf).get("url")
        if not dl:
            raise RuntimeError("itch gave no download_url for %s" % game)
        html2 = get(dl)
        csrf = csrf_of(html2) or csrf
        uploads = uploads_of(html2)

    def ok(name):
        return name.endswith(tuple(exts)) and (not pattern or fnmatch.fnmatch(name, pattern))
    cand = [(uid, fn) for uid, fn in uploads if ok(fn)]
    if not cand:
        raise RuntimeError("no matching upload on %s (pattern %s)" % (base, pattern))

    def rank(n):
        return 0 if ("aarch64" in n or "arm64" in n) else (1 if "noarch" in n else 2)
    cand.sort(key=lambda x: rank(x[1]))
    uid, fname = cand[0]

    url = post(base + "/file/" + uid + "?source=game_download", csrf).get("url")
    if not url:
        raise RuntimeError("itch returned no url for %s upload %s" % (game, uid))
    return fname, url


def _src_name(s):
    """The package name a source maps to in the catalog (what build_catalog keys
    the entry by). We set `name` for every source in external-sources.yaml."""
    return (s.get("name") or s.get("chum")
            or (s.get("repo") or "").split("/")[-1]
            or (s.get("itch") or "").split("/")[-1]
            or s.get("url") or "")


def load_external_sources(root):
    """Sources from external-sources.yaml PLUS every drop-in file in
    external-sources.d/. Each drop-in is a YAML list of sources, a
    {sources: [...]} mapping, or a single source mapping. One file per app means
    the discovery job's parallel PRs never edit the same file, so they merge in
    any order without conflicts."""
    data = yaml.safe_load(open(os.path.join(root, "external-sources.yaml"))) or {}
    sources = list(data.get("sources") or [])
    ddir = os.path.join(root, "external-sources.d")
    if os.path.isdir(ddir):
        for fn in sorted(os.listdir(ddir)):
            if not fn.endswith((".yaml", ".yml")):
                continue
            try:
                frag = yaml.safe_load(open(os.path.join(ddir, fn))) or []
            except Exception as e:  # noqa: BLE001 - one bad fragment must not sink the feed
                print("  warn: bad source fragment %s: %s" % (fn, e), file=sys.stderr)
                continue
            if isinstance(frag, dict):
                frag = frag.get("sources") or ([frag] if any(
                    frag.get(k) for k in ("name", "repo", "chum", "url", "itch")) else [])
            if isinstance(frag, list):
                sources.extend(s for s in frag if isinstance(s, dict))
    return sources


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.join(ROOT, "build", "rpms"))
    # Base URL of the published feed, used to fall back on the last good RPM when a
    # source fails transiently (e.g. a Chum listing timeout). Also where grace.json lives.
    ap.add_argument("--feed", default=os.environ.get("CALLRACK_FEED",
                                                      "https://72ka.github.io/CallRack"))
    # Keep a failing source's last good build for this many consecutive failed
    # builds before letting it drop from the catalog (avoids remove/re-add churn
    # from a one-off outage). Drops on failure number GRACE+1.
    ap.add_argument("--grace", type=int,
                    default=int(os.environ.get("CALLRACK_GRACE_BUILDS", "5")))
    args = ap.parse_args()
    os.makedirs(args.out, exist_ok=True)
    sources = load_external_sources(ROOT)
    print("Fetching third-party RPMs: %d item(s)" % len(sources))
    ok = 0
    failed = []          # (source dict, who) for the grace fallback below
    manifest = {}  # downloaded filename -> where it came from, for build_catalog (author/homepage)
    for s in sources:
        who = s.get("name") or s.get("repo") or s.get("chum") or s.get("itch") or s.get("url")
        try:
            if s.get("repo"):
                fname, url = resolve_latest_asset(s["repo"], s.get("asset"))
            elif s.get("chum"):
                fname, url = resolve_chum(s["chum"], s.get("arch"))
            elif s.get("itch"):
                fname, url = resolve_itch(s["itch"], s.get("asset"))
            else:
                url = s["url"]
                fname = s.get("filename") or os.path.basename(url.split("?")[0])
            dst = os.path.join(args.out, fname)
            with _http(url) as r, open(dst, "wb") as f:
                f.write(r.read())
            print("  %s <- %s" % (fname, url))
            manifest[fname] = {"repo": s.get("repo") or "", "itch": s.get("itch") or "",
                               "chum": s.get("chum") or "", "url": s.get("url") or ""}
            ok += 1
        except Exception as e:
            # One flaky third-party source (an itch page change, a rate limit, a
            # yanked release, a Chum listing timeout) must not sink the whole feed.
            print("  SKIP %s: %s" % (who, e), file=sys.stderr)
            failed.append((s, who))

    # Grace fallback: for each source that failed this run, keep its last good RPM
    # (and any feed RPMs it depends on) from the currently published feed, so a
    # transient outage doesn't remove the app and then re-add it next build. A
    # per-app consecutive-failure counter is kept in grace.json on the feed; once a
    # source has failed more than --grace builds in a row we stop falling back and
    # let it drop. A successful fetch resets the counter (absent = 0).
    feed = args.feed.rstrip("/")
    prev_apps = ((_get_json_url(feed + "/catalog.json") or {}).get("apps")) or []
    prev_by_name = {a.get("name"): a for a in prev_apps}
    grace_prev = _get_json_url(feed + "/grace.json") or {}
    grace_now = {}
    kept, dropped = [], []
    for s, who in failed:
        nm = _src_name(s)
        entry = prev_by_name.get(nm)
        streak = int(grace_prev.get(nm, 0)) + 1
        if not entry:
            print("  no previous feed build of %s to fall back on; it drops" % nm,
                  file=sys.stderr)
            dropped.append(nm)
            continue
        if streak > args.grace:
            print("  GIVING UP on %s after %d consecutive failed builds; dropping"
                  % (nm, streak), file=sys.stderr)
            dropped.append(nm)
            continue
        rels, got = [], True
        if str(entry.get("rpm", "")).startswith("rpms/"):
            rels.append(entry["rpm"])
        for d in (entry.get("deps") or []):
            if str(d.get("rpm", "")).startswith("rpms/"):
                rels.append(d["rpm"])
        for rel in rels:
            dst = os.path.join(args.out, os.path.basename(rel))
            if os.path.exists(dst):
                continue          # already provided by another (successful) source
            try:
                with _http(feed + "/" + rel) as r, open(dst, "wb") as f:
                    f.write(r.read())
            except Exception as e:  # noqa: BLE001 - can't recover this one, let it drop
                print("  could not re-fetch %s for %s: %s" % (rel, nm, e), file=sys.stderr)
                got = False
                break
        if not got:
            dropped.append(nm)
            continue
        main_fn = os.path.basename(entry.get("rpm", ""))
        if main_fn:
            manifest.setdefault(main_fn, {"repo": s.get("repo") or "", "itch": s.get("itch") or "",
                                          "chum": s.get("chum") or "", "url": s.get("url") or ""})
        grace_now[nm] = streak
        kept.append("%s(%d/%d)" % (nm, streak, args.grace))

    with open(os.path.join(args.out, "sources.json"), "w") as fh:
        json.dump({"by_file": manifest}, fh, ensure_ascii=False, indent=2)
    # Persist the streaks for the next build (published by build_catalog).
    with open(os.path.join(args.out, "grace.json"), "w") as fh:
        json.dump(grace_now, fh, ensure_ascii=False, indent=2)
    print("Fetched %d/%d; %d failed%s"
          % (ok, len(sources), len(failed),
             (" (%s)" % ", ".join(w for _, w in failed)) if failed else ""))
    if kept:
        print("  kept from last good build: %s" % ", ".join(kept))
    if dropped:
        print("  dropped: %s" % ", ".join(dropped))


if __name__ == "__main__":
    main()
