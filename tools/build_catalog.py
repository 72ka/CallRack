#!/usr/bin/env python3
"""Assemble the publishable feed: catalog.json + rpms/ + icons/ + screenshots/.

Walks the RPMs in --rpms, reads name/version/arch/size/summary from their headers
(plus each RPM's on-disk download size),
merges them with the metadata from catalog/apps.yaml (title, category, description,
author, homepage, screenshots) and writes build/public/ with catalog.json and copies
of the files.

Usage:    python3 tools/build_catalog.py [--rpms build/rpms] [--out build/public]
Requires: rpm (env RPM overrides), python3-yaml; optionally rpm2cpio+cpio for third-party
icons, and pyaxmlparser to read APK package ids for installed-detection.
"""
import argparse
import datetime
import hashlib
import json
import os
import shutil
import subprocess
import sys

try:
    import yaml
except ImportError:
    sys.exit("python3-yaml is missing")

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RPM = os.environ.get("RPM", "rpm")


def rpm_header(path):
    fmt = "%{NAME}|%{VERSION}-%{RELEASE}|%{ARCH}|%{LONGSIZE}|%{SIZE}|%{SUMMARY}"
    try:
        r = subprocess.run([RPM, "-qp", "--qf", fmt, "--nosignature", path],
                           capture_output=True, text=True, timeout=60)
    except subprocess.TimeoutExpired:
        print("  warn: reading %s timed out" % os.path.basename(path), file=sys.stderr); return None
    if r.returncode != 0:
        print(r.stderr, file=sys.stderr); return None
    name, ver, arch, longsize, size, summary = r.stdout.split("|", 5)
    sz = next((int(s) for s in (longsize.strip(), size.strip()) if s.isdigit()), 0)
    return {"name": name, "version": ver, "arch": arch, "size": sz,
            "summary": summary.strip()}


def rpm_caps(path):
    """(provides, requires) capability-name lists for an RPM, or ([], []).
    Used to work out which other RPMs *in the feed* an app depends on, so they can
    be installed together. rpmlib() and file (/path) requires are dropped."""
    def q(flag):
        try:
            r = subprocess.run([RPM, "-qp", flag, "--nosignature", path],
                               capture_output=True, text=True, timeout=60)
        except subprocess.TimeoutExpired:
            return []
        if r.returncode != 0:
            return []
        out = []
        for line in r.stdout.splitlines():
            cap = line.strip().split()[0] if line.strip() else ""
            if cap and not cap.startswith("rpmlib(") and not cap.startswith("/"):
                out.append(cap)
        return out
    return q("--provides"), q("--requires")


def detect_paths(path, name):
    """Installed-detection paths derived from the RPM's own file list, for a headless app
    (a service/helper with no launcher .desktop) so the client recognises it as installed
    WITHOUT a hand-written 'detect:' in apps.yaml. Returns [] for a normal app that ships
    /usr/share/applications/<name>.desktop — the client already finds that by itself.

    Picks stable, sandbox-readable files (binaries, launchers, units), never version-named
    ones, so the path keeps matching across updates. The client treats any that exists as
    'installed'."""
    try:
        r = subprocess.run([RPM, "-qlp", "--nosignature", path], capture_output=True, text=True, timeout=60)
    except Exception:
        return []
    if r.returncode != 0:
        return []
    files = [ln.strip() for ln in r.stdout.splitlines() if ln.startswith("/")]
    if ("/usr/share/applications/%s.desktop" % name) in files:
        return []  # a normal launcher app: the client's default .desktop check handles it
    # Stable, readable locations, most reliable first. A versioned basename (libfoo.so.1.2)
    # would break on the next release, so skip any whose name has a digit after the stem.
    def stable(f):
        stem = os.path.basename(f).split(".")[0]
        return f and not f.endswith("/") and not any(c.isdigit() for c in os.path.basename(f)[len(stem):])
    picks = []
    for pref in ("/usr/bin/", "/usr/libexec/", "/usr/share/applications/", "/usr/lib/systemd/"):
        picks += [f for f in files if f.startswith(pref) and stable(f)]
    if not picks:  # last resort: any stable file under a readable tree
        picks = [f for f in files if f.startswith(("/usr/share/", "/usr/lib/")) and stable(f)]
    seen, out = set(), []
    for f in picks:
        if f not in seen:
            seen.add(f); out.append(f)
    return out[:3]


def feed_deps(app_path, provider, requires, seen):
    """RPM paths in the feed that `app_path` depends on, dependencies first,
    the app itself excluded. `provider` maps a capability to the feed RPM that
    provides it; `requires` maps an RPM path to its required capabilities."""
    order = []

    def visit(p):
        for cap in requires.get(p, []):
            dep = provider.get(cap)
            if not dep or dep == p or dep in seen:
                continue
            seen.add(dep)
            visit(dep)
            order.append(dep)

    visit(app_path)
    return order


def _extract_icons(rpm_path, dest):
    """Extract ONLY the hicolor app icons from an RPM into dest — not the whole
    payload, which for apps that bundle libraries is tens of MB per build. bsdtar
    (libarchive) reads RPMs directly; rpm2cpio|cpio is the fallback. Patterns are
    given in both stored forms (with and without the leading "./")."""
    pats = ["usr/share/icons/hicolor/*/apps/*.png", "./usr/share/icons/hicolor/*/apps/*.png"]
    try:
        # Return code is ignored: bsdtar flags a pattern that matched nothing, but
        # still extracts the ones that did; we just look for the file afterwards.
        subprocess.run(["bsdtar", "-x", "-f", rpm_path, "-C", dest] + pats,
                       capture_output=True, timeout=120)
        return
    except subprocess.TimeoutExpired:
        print("  warn: icon extraction timed out for %s" % os.path.basename(rpm_path), file=sys.stderr)
        return
    except FileNotFoundError:
        pass
    try:
        subprocess.run("rpm2cpio '%s' | cpio -idmu --quiet '*usr/share/icons/hicolor/*/apps/*.png'" % rpm_path,
                       shell=True, cwd=dest, capture_output=True, timeout=120)
    except Exception:
        pass


def extract_icon(rpm_path, name, dst):
    # pull the app icon from the RPM (usr/share/icons/hicolor/<size>/apps/<name>.png)
    import glob
    import tempfile
    tmp = tempfile.mkdtemp()
    try:
        _extract_icons(rpm_path, tmp)
        base = os.path.join(tmp, "usr/share/icons/hicolor")
        for size in ("128x128", "108x108", "172x172", "256x256", "86x86"):
            p = os.path.join(base, size, "apps", name + ".png")
            if os.path.isfile(p):
                shutil.copy(p, dst); return True
        hits = glob.glob(os.path.join(base, "*", "apps", name + ".png"))
        if hits:
            shutil.copy(hits[0], dst); return True
        # Name mismatch: the icon is named after the app, not the package (e.g. PocketTama
        # ships harbour-tamaemu.png but the package is harbour-pockettama). Fall back to any
        # hicolor app icon, preferring a larger size.
        for size in ("256x256", "172x172", "128x128", "108x108", "86x86"):
            cand = sorted(glob.glob(os.path.join(base, size, "apps", "*.png")))
            if cand:
                shutil.copy(cand[0], dst); return True
        cand = sorted(glob.glob(os.path.join(base, "*", "apps", "*.png")))
        if cand:
            shutil.copy(cand[0], dst); return True
        print("  warn: no icon for %s in the RPM" % name, file=sys.stderr)
        return False
    except Exception as e:
        print("  warn: icon extraction failed for %s: %s" % (name, e), file=sys.stderr)
        return False
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def desktop_name(rpm_path, name):
    """The app's human-readable name from its .desktop (Name=), or "". Used as the catalog
    title when apps.yaml gives none, so a discovered app shows e.g. "Maps" instead of its
    package name "harbour-maps8020". Prefers <name>.desktop, else any .desktop in the RPM."""
    import glob
    import tempfile
    pats = ["usr/share/applications/*.desktop", "./usr/share/applications/*.desktop"]
    tmp = tempfile.mkdtemp()
    try:
        try:
            subprocess.run(["bsdtar", "-x", "-f", rpm_path, "-C", tmp] + pats,
                           capture_output=True, timeout=120)
        except FileNotFoundError:
            subprocess.run("rpm2cpio '%s' | cpio -idmu --quiet '*usr/share/applications/*.desktop'" % rpm_path,
                           shell=True, cwd=tmp, capture_output=True, timeout=120)
        base = os.path.join(tmp, "usr/share/applications")
        cand = os.path.join(base, name + ".desktop")
        files = [cand] if os.path.isfile(cand) else sorted(glob.glob(os.path.join(base, "*.desktop")))
        for p in files:
            if not os.path.isfile(p):
                continue
            in_entry = False
            for raw in open(p, encoding="utf-8", errors="replace"):
                line = raw.strip()
                if line.startswith("["):
                    in_entry = line == "[Desktop Entry]"
                elif in_entry and line.startswith("Name=") and line[5:].strip():
                    return line[5:].strip()  # a plain Name=, not a localized Name[xx]=
        return ""
    except subprocess.TimeoutExpired:
        print("  warn: .desktop read timed out for %s" % name, file=sys.stderr)
        return ""
    except Exception as e:
        print("  warn: .desktop name read failed for %s: %s" % (name, e), file=sys.stderr)
        return ""
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def apk_info(url):
    """(package, version_name) read from the APK at `url`, each or None. The
    package is matched against the apkd launcher's Exec= line (installed-detection)
    and the version lets the client offer updates — both with no per-app config.
    Any failure is non-fatal: the client then falls back to the display name and no
    version."""
    if not url:
        return None, None
    try:
        import tempfile
        import urllib.request
        from pyaxmlparser import APK
    except Exception as e:
        sys.stderr.write("  warn: cannot read APK info (%s); install pyaxmlparser\n" % e)
        return None, None
    tmp = None
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "callrack-build"})
        with urllib.request.urlopen(req, timeout=120) as r:
            fd, tmp = tempfile.mkstemp(suffix=".apk")
            with os.fdopen(fd, "wb") as out:
                shutil.copyfileobj(r, out)
        a = APK(tmp)
        return (a.package or None), (a.version_name or None)
    except Exception as e:
        sys.stderr.write("  warn: could not read APK info from %s: %s\n" % (url, e))
        return None, None
    finally:
        if tmp:
            os.unlink(tmp)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--rpms", default=os.path.join(ROOT, "build", "rpms"))
    ap.add_argument("--out", default=os.path.join(ROOT, "build", "public"))
    args = ap.parse_args()

    meta_all = yaml.safe_load(open(os.path.join(ROOT, "catalog", "apps.yaml"))) or {}
    # Drop-in metadata fragments (one file per app, added by the discovery job so
    # parallel PRs never touch the same file). Each is a mapping {pkgname: {...}}.
    meta_dir = os.path.join(ROOT, "catalog", "apps.d")
    if os.path.isdir(meta_dir):
        for fn in sorted(os.listdir(meta_dir)):
            if not fn.endswith((".yaml", ".yml")):
                continue
            try:
                frag = yaml.safe_load(open(os.path.join(meta_dir, fn))) or {}
                if isinstance(frag, dict):
                    meta_all.update(frag)
            except Exception as e:
                print("  warn: bad catalog fragment %s: %s" % (fn, e), file=sys.stderr)
    out_rpms = os.path.join(args.out, "rpms")
    out_icons = os.path.join(args.out, "icons")
    out_shots = os.path.join(args.out, "screenshots")
    for d in (out_rpms, out_icons, out_shots):
        os.makedirs(d, exist_ok=True)

    # Category fallback icons: copy the client's monochrome line icons into the feed so
    # the website can stand in a category icon for any app that has none of its own.
    cat_src = os.path.join(ROOT, "apps", "harbour-callrack", "qml", "icons", "cat")
    if os.path.isdir(cat_src):
        cat_dst = os.path.join(out_icons, "cat")
        os.makedirs(cat_dst, exist_ok=True)
        for fn in os.listdir(cat_src):
            if fn.endswith(".png"):
                shutil.copy(os.path.join(cat_src, fn), os.path.join(cat_dst, fn))

    # Dependency index over every RPM in the feed: which capability each provides
    # and what each requires, so an app can be shipped with the feed RPMs it needs
    # (e.g. Pure Maps with its map libraries) and installed together.
    rpm_files = [f for f in sorted(os.listdir(args.rpms)) if f.endswith(".rpm")]
    # Where each fetched RPM came from (written by fetch_external), so a discovered app with
    # no catalog/apps.yaml metadata still gets an author (the repo owner) and a homepage.
    src_by_file = {}
    try:
        sp = os.path.join(args.rpms, "sources.json")
        if os.path.isfile(sp):
            src_by_file = (json.load(open(sp)) or {}).get("by_file", {})
    except Exception as e:
        print("  warn: cannot read sources.json: %s" % e, file=sys.stderr)
    provider = {}            # capability -> rpm path (first provider wins)
    requires_by_path = {}    # rpm path -> [required capabilities]
    for f in rpm_files:
        p = os.path.join(args.rpms, f)
        provs, reqs = rpm_caps(p)
        requires_by_path[p] = reqs
        for cap in provs:
            provider.setdefault(cap, p)
    relbypath = {}           # rpm path -> "rpms/<file>" (feed-relative)
    shabypath = {}           # rpm path -> sha256
    namebypath = {}          # rpm path -> package name (for dependency removal)

    catalog = []
    for f in rpm_files:
        path = os.path.join(args.rpms, f)
        h = rpm_header(path)
        if not h:
            continue
        name = h["name"]
        m = meta_all.get(name, {})
        src = src_by_file.get(f, {})
        owner = (src.get("repo") or src.get("itch") or "").split("/")[0]  # author fallback
        repo_url = ("https://github.com/" + src["repo"]) if src.get("repo") else ""
        shutil.copy(path, os.path.join(out_rpms, f))
        sha = hashlib.sha256(open(path, "rb").read()).hexdigest()
        relbypath[path] = "rpms/%s" % f
        shabypath[path] = sha
        namebypath[path] = name

        # icon: prefer the app's own source, otherwise extract from the RPM
        icon_rel = ""
        own_icon = os.path.join(ROOT, "apps", name, "icons", "128x128", name + ".png")
        icon_dst = os.path.join(out_icons, name + ".png")
        if os.path.isfile(own_icon):
            shutil.copy(own_icon, icon_dst); icon_rel = "icons/%s.png" % name
        elif extract_icon(path, name, icon_dst):
            icon_rel = "icons/%s.png" % name

        # screenshots
        shots_rel = []
        for sc in (m.get("screenshots") or []):
            src = os.path.join(ROOT, "screenshots", sc)
            if os.path.isfile(src):
                shutil.copy(src, os.path.join(out_shots, sc))
                shots_rel.append("screenshots/%s" % sc)

        entry = {
            "name": name,
            # apps.yaml title wins; else the app's own .desktop Name; else the package name
            "title": m.get("title") or desktop_name(path, name) or name,
            "version": h["version"],
            "arch": h["arch"],
            "size": h["size"],                 # installed (uncompressed) size
            "download": os.path.getsize(path),  # RPM download size (bytes)
            "category": m.get("category", "Other"),
            "summary": m.get("summary", h["summary"]),
            "description": (m.get("description") or m.get("summary") or h["summary"]).strip(),
            "author": m.get("author") or owner,
            "homepage": m.get("homepage") or repo_url,
            "requires": m.get("requires") or [],
            "icon": icon_rel,
            "screenshots": shots_rel,
            "changelog": (m.get("changelog") or "").strip(),
            "rpm": "rpms/%s" % f,
            "sha256": sha,
            "source": "own" if (m.get("build")) else "external",
        }
        # how the client recognises it as installed: an explicit apps.yaml "detect:" wins,
        # otherwise derive one from the RPM for a headless app (none for a normal launcher app)
        detect = m.get("detect") or detect_paths(path, name)
        if detect:
            entry["detect"] = detect
        entry["_path"] = path   # temporary, for the dependency pass below
        catalog.append(entry)

    # Dependencies each app needs from the feed, ordered dependencies-first, so the
    # client can download them and install the whole set in one go (the app itself
    # is not listed — the client already has its rpm/sha256).
    for entry in catalog:
        p = entry.pop("_path", None)
        if not p:
            continue
        deps = feed_deps(p, provider, requires_by_path, set())
        if deps:
            entry["deps"] = [{"rpm": relbypath[d], "sha256": shabypath[d], "name": namebypath[d],
                              "download": os.path.getsize(d)}
                             for d in deps]

    # APK apps: catalog/apps.yaml entries with an `apk:` URL (Android apps
    # installed via Android App Support). We only link the APK (don't mirror it);
    # the client downloads it and opens it so apkd installs it. No RPM involved.
    seen = set(a["name"] for a in catalog)
    for name, m in (meta_all or {}).items():
        apk = m.get("apk")
        # or resolve the newest .apk from a GitHub release (auto-updating)
        if not apk and m.get("apk_repo"):
            try:
                import fetch_external as fe
                _, apk = fe.resolve_latest_asset(
                    m["apk_repo"], m.get("apk_asset", "*.apk"), exts=(".apk",))
            except Exception as e:
                sys.stderr.write("APK resolve failed for %s (%s): %s\n"
                                 % (name, m.get("apk_repo"), e))
                apk = None
        if not apk or name in seen:
            continue
        # Read the APK once for both its package id and version (zero config).
        apk_pkg, apk_ver = apk_info(apk)
        icon_rel = ""
        own_icon = os.path.join(ROOT, "apps", name, "icons", "128x128", name + ".png")
        if os.path.isfile(own_icon):
            shutil.copy(own_icon, os.path.join(out_icons, name + ".png"))
            icon_rel = "icons/%s.png" % name
        shots_rel = []
        for sc in (m.get("screenshots") or []):
            src = os.path.join(ROOT, "screenshots", sc)
            if os.path.isfile(src):
                shutil.copy(src, os.path.join(out_shots, sc))
                shots_rel.append("screenshots/%s" % sc)
        entry = {
            "name": name,
            "title": m.get("title", name),
            # explicit catalog "version" wins; else the APK's own versionName
            "version": str(m.get("version") or apk_ver or ""),
            "arch": "android",
            "size": 0,
            "download": 0,   # APKs are linked, not mirrored: size unknown up front
            "category": m.get("category", "Other"),
            "summary": m.get("summary", ""),
            "description": (m.get("description") or m.get("summary") or "").strip(),
            "author": m.get("author") or (m.get("apk_repo") or "").split("/")[0],
            "homepage": m.get("homepage") or (("https://github.com/" + m["apk_repo"]) if m.get("apk_repo") else ""),
            "requires": m.get("requires") or [],
            "icon": icon_rel,
            "screenshots": shots_rel,
            "changelog": (m.get("changelog") or "").strip(),
            "rpm": apk,              # absolute APK URL; the client downloads & opens it
            "source": "apk",
        }
        if m.get("detect"):   # how the client recognises it as installed
            entry["detect"] = m["detect"]
        # Android package for installed-detection: an explicit "android:" in the
        # catalog wins; otherwise the one read from the APK (zero config).
        android = m.get("android") or apk_pkg
        if android:
            entry["android"] = str(android)
        catalog.append(entry)

    catalog.sort(key=lambda a: (a["category"].lower(), a["title"].lower()))
    with open(os.path.join(args.out, "catalog.json"), "w") as fh:
        json.dump({"version": 1, "apps": catalog}, fh, ensure_ascii=False, indent=2)
    print("catalog.json: %d app(s) -> %s" % (len(catalog), args.out))

    # A small status file the client reads before the catalog. Set CALLRACK_MAINTENANCE=1
    # (optionally CALLRACK_MAINTENANCE_MSG) to show a maintenance notice in the app.
    maint = os.environ.get("CALLRACK_MAINTENANCE", "").strip().lower() in ("1", "true", "yes", "on")
    status = {
        "maintenance": maint,
        "message": os.environ.get("CALLRACK_MAINTENANCE_MSG", ""),
        "updatedAt": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    }
    with open(os.path.join(args.out, "status.json"), "w") as fh:
        json.dump(status, fh, ensure_ascii=False, indent=2)
    print("status.json: maintenance=%s -> %s" % (maint, args.out))

    # Carry the grace/failure-streak state (written by fetch_external) into the
    # published feed, so the next build knows how long each source has been failing.
    grace_src = os.path.join(args.rpms, "grace.json")
    if os.path.isfile(grace_src):
        shutil.copy(grace_src, os.path.join(args.out, "grace.json"))
        print("grace.json -> %s" % args.out)


if __name__ == "__main__":
    main()
