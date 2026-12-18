#!/usr/bin/env python3
"""Assemble the publishable feed: catalog.json + rpms/ + icons/ + screenshots/.

Walks the RPMs in --rpms, reads name/version/arch/size/summary from their headers,
merges them with the metadata from catalog/apps.yaml (title, category, description,
author, homepage, screenshots) and writes build/public/ with catalog.json and copies
of the files.

Usage:    python3 tools/build_catalog.py [--rpms build/rpms] [--out build/public]
Requires: rpm (env RPM overrides), python3-yaml; optionally rpm2cpio+cpio for third-party icons.
"""
import argparse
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
    r = subprocess.run([RPM, "-qp", "--qf", fmt, "--nosignature", path],
                       capture_output=True, text=True)
    if r.returncode != 0:
        print(r.stderr, file=sys.stderr); return None
    name, ver, arch, longsize, size, summary = r.stdout.split("|", 5)
    sz = next((int(s) for s in (longsize.strip(), size.strip()) if s.isdigit()), 0)
    return {"name": name, "version": ver, "arch": arch, "size": sz,
            "summary": summary.strip()}


def extract_icon(rpm_path, name, dst):
    # try to pull a 128x128 icon from the RPM (usr/share/icons/hicolor/128x128/apps/<name>.png)
    try:
        import tempfile
        tmp = tempfile.mkdtemp()
        cpio = subprocess.run("rpm2cpio '%s' | cpio -idmu --quiet" % rpm_path,
                              shell=True, cwd=tmp, capture_output=True)
        for size in ("128x128", "108x108", "86x86", "172x172"):
            p = os.path.join(tmp, "usr/share/icons/hicolor", size, "apps", name + ".png")
            if os.path.isfile(p):
                shutil.copy(p, dst); shutil.rmtree(tmp, ignore_errors=True); return True
        shutil.rmtree(tmp, ignore_errors=True)
    except Exception:
        pass
    return False


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--rpms", default=os.path.join(ROOT, "build", "rpms"))
    ap.add_argument("--out", default=os.path.join(ROOT, "build", "public"))
    args = ap.parse_args()

    meta_all = yaml.safe_load(open(os.path.join(ROOT, "catalog", "apps.yaml"))) or {}
    out_rpms = os.path.join(args.out, "rpms")
    out_icons = os.path.join(args.out, "icons")
    out_shots = os.path.join(args.out, "screenshots")
    for d in (out_rpms, out_icons, out_shots):
        os.makedirs(d, exist_ok=True)

    catalog = []
    for f in sorted(os.listdir(args.rpms)):
        if not f.endswith(".rpm"):
            continue
        path = os.path.join(args.rpms, f)
        h = rpm_header(path)
        if not h:
            continue
        name = h["name"]
        m = meta_all.get(name, {})
        shutil.copy(path, os.path.join(out_rpms, f))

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

        catalog.append({
            "name": name,
            "title": m.get("title", name),
            "version": h["version"],
            "arch": h["arch"],
            "size": h["size"],
            "category": m.get("category", "Other"),
            "summary": m.get("summary", h["summary"]),
            "description": (m.get("description") or m.get("summary") or h["summary"]).strip(),
            "author": m.get("author", ""),
            "homepage": m.get("homepage", ""),
            "icon": icon_rel,
            "screenshots": shots_rel,
            "rpm": "rpms/%s" % f,
            "source": "own" if (m.get("build")) else "external",
        })

    catalog.sort(key=lambda a: (a["category"].lower(), a["title"].lower()))
    with open(os.path.join(args.out, "catalog.json"), "w") as fh:
        json.dump({"version": 1, "apps": catalog}, fh, ensure_ascii=False, indent=2)
    print("catalog.json: %d app(s) -> %s" % (len(catalog), args.out))


if __name__ == "__main__":
    main()
