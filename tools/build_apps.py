#!/usr/bin/env python3
"""Build the repo's own noarch apps from apps/<name>/ into RPMs.

Reads catalog/apps.yaml (the build section). Two build types:
  - noarch-qml : a pure-QML Sailfish app (qml/ + .desktop + icons)
  - launcher   : a Type=Link web shortcut (.desktop only, icon embedded as a
                 data: URI) — the same pattern Commodore uses for Sparkasse
Output goes to the out dir (default: build/rpms).

Usage:    python3 tools/build_apps.py [--out build/rpms]
Requires: rpmbuild (env RPMBUILD overrides the binary), python3-yaml.
"""
import argparse
import base64
import os
import shutil
import subprocess
import sys
import tempfile

try:
    import yaml
except ImportError:
    sys.exit("python3-yaml is missing (pip install pyyaml / apt install python3-yaml)")

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RPMBUILD = os.environ.get("RPMBUILD", "rpmbuild")

SPEC = """\
%global debug_package %{nil}
%define __brp_mangle_shebangs %{nil}
%define _build_id_links none
Name:           @NAME@
Version:        @VERSION@
Release:        1
Summary:        @SUMMARY@
License:        @LICENSE@
BuildArch:      noarch
@REQUIRES@
%description
@SUMMARY@

%install
rm -rf %{buildroot}
mkdir -p %{buildroot}
cp -a @STAGE@/* %{buildroot}/

%files
%defattr(-,root,root,-)
@FILES@
"""

FILES_QML = ("/usr/share/@NAME@\n"
             "/usr/share/applications/@NAME@.desktop\n"
             "/usr/share/icons/hicolor/*/apps/@NAME@.png")
FILES_LAUNCHER = "/usr/share/applications/@NAME@.desktop"
FILES_LAUNCHER_ICON = (FILES_LAUNCHER +
                       "\n/usr/share/icons/hicolor/*/apps/@NAME@.png")


def render_spec(name, version, summary, license, requires, stage, files):
    s = SPEC
    # @FILES@ first (it still contains @NAME@), then @NAME@ last so all are replaced
    for k, v in (("@FILES@", files), ("@VERSION@", version), ("@SUMMARY@", summary),
                 ("@LICENSE@", license), ("@REQUIRES@", requires), ("@STAGE@", stage),
                 ("@NAME@", name)):
        s = s.replace(k, v)
    return s


def _write_desktop_with_version(src_desktop, dst_desktop, version):
    """Copy a .desktop, injecting X-CallRack-Version into [Desktop Entry]."""
    with open(src_desktop) as fh:
        lines = fh.read().splitlines()
    out, injected = [], False
    for ln in lines:
        out.append(ln)
        if ln.strip() == "[Desktop Entry]" and not injected:
            out.append("X-CallRack-Version=%s" % version)
            injected = True
    with open(dst_desktop, "w") as fh:
        fh.write("\n".join(out) + "\n")


def _copy_icons(appdir, name, stage):
    for size in ("86x86", "108x108", "128x128", "172x172"):
        src = os.path.join(appdir, "icons", size, "%s.png" % name)
        if os.path.isfile(src):
            dst = os.path.join(stage, "usr", "share", "icons", "hicolor", size, "apps")
            os.makedirs(dst, exist_ok=True)
            shutil.copy(src, dst)


def stage_qml(appdir, name, stage, version):
    """Assemble the sailfish-qml layout into stage/."""
    share = os.path.join(stage, "usr", "share", name)
    os.makedirs(share, exist_ok=True)
    shutil.copytree(os.path.join(appdir, "qml"), os.path.join(share, "qml"))
    appsdir = os.path.join(stage, "usr", "share", "applications")
    os.makedirs(appsdir, exist_ok=True)
    _write_desktop_with_version(os.path.join(appdir, "%s.desktop" % name),
                                os.path.join(appsdir, "%s.desktop" % name), version)
    _copy_icons(appdir, name, stage)


def stage_launcher(appdir, name, stage, version, build, meta):
    """Generate a Type=Link web-shortcut .desktop. Install the icon as a normal
    hicolor PNG and reference it by name (Icon=<name>) — lipstick does not show
    a data: URI icon reliably. Returns True if an icon was installed."""
    appsdir = os.path.join(stage, "usr", "share", "applications")
    os.makedirs(appsdir, exist_ok=True)
    url = build.get("url")
    if not url:
        sys.exit("launcher %s: missing build.url" % name)
    icon_png = os.path.join(appdir, "icons", "128x128", "%s.png" % name)
    has_icon = os.path.isfile(icon_png)
    if has_icon:
        dst = os.path.join(stage, "usr", "share", "icons", "hicolor", "128x128", "apps")
        os.makedirs(dst, exist_ok=True)
        shutil.copy(icon_png, os.path.join(dst, "%s.png" % name))
        icon = name
    else:
        icon = build.get("icon", "icon-launcher-browser")
    lines = [
        "[Desktop Entry]",
        "X-CallRack-Version=%s" % version,
        "Type=Link",
        "Name=%s" % meta.get("title", name),
        "Icon=%s" % icon,
        "URL=%s" % url,
    ]
    with open(os.path.join(appsdir, "%s.desktop" % name), "w") as fh:
        fh.write("\n".join(lines) + "\n")
    return has_icon


def build_one(name, meta, outdir):
    build = meta.get("build") or {}
    btype = build.get("type")
    appdir = os.path.join(ROOT, "apps", name)
    if btype != "launcher" and not os.path.isdir(appdir):
        print("  skipping %s: apps/%s is missing" % (name, name)); return None

    version = str(build.get("version", "0.1"))
    stage = tempfile.mkdtemp()
    top = tempfile.mkdtemp()
    for d in ("SPECS", "BUILD", "RPMS", "SOURCES", "SRPMS", "BUILDROOT"):
        os.makedirs(os.path.join(top, d), exist_ok=True)

    if btype == "launcher":
        has_icon = stage_launcher(appdir, name, stage, version, build, meta)
        files = FILES_LAUNCHER_ICON if has_icon else FILES_LAUNCHER
    else:
        stage_qml(appdir, name, stage, version)
        files = FILES_QML

    reqs = "\n".join("Requires:       %s" % r for r in build.get("requires", []))
    spec = render_spec(name, version, meta.get("summary", name),
                       meta.get("license", "MIT"), reqs, stage, files)
    specpath = os.path.join(top, "SPECS", "%s.spec" % name)
    open(specpath, "w").write(spec)
    cmd = [RPMBUILD, "-bb",
           "--define", "_topdir %s" % top,
           "--define", "_binary_payload w6.xzdio",
           "--define", "_rpmdir %s/RPMS" % top, specpath]
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0:
        print(r.stdout[-2000:]); print(r.stderr[-2000:], file=sys.stderr)
        sys.exit("rpmbuild failed for %s" % name)
    built = None
    for dirpath, _dn, files_ in os.walk(os.path.join(top, "RPMS")):
        for f in files_:
            if f.endswith(".rpm"):
                built = os.path.join(dirpath, f)
    os.makedirs(outdir, exist_ok=True)
    dst = os.path.join(outdir, os.path.basename(built))
    shutil.copy(built, dst)
    shutil.rmtree(stage, ignore_errors=True); shutil.rmtree(top, ignore_errors=True)
    print("  %s -> %s" % (name, os.path.basename(dst)))
    return dst


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.join(ROOT, "build", "rpms"))
    args = ap.parse_args()
    apps = yaml.safe_load(open(os.path.join(ROOT, "catalog", "apps.yaml")))
    print("Building own apps:")
    n = 0
    for name, meta in (apps or {}).items():
        if (meta.get("build") or {}).get("type") in ("noarch-qml", "launcher"):
            if build_one(name, meta, args.out):
                n += 1
    print("Done: %d RPM(s) in %s" % (n, args.out))


if __name__ == "__main__":
    main()
