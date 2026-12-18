#!/usr/bin/env python3
"""Build the repo's own (pure QML, noarch) apps from apps/<name>/ into RPMs.

Reads catalog/apps.yaml (the build section); for every app with
build.type == noarch-qml it assembles the sailfish-qml layout and calls rpmbuild.
Output goes to the out dir (default: build/rpms).

Usage:    python3 tools/build_apps.py [--out build/rpms]
Requires: rpmbuild (env RPMBUILD overrides the binary), python3-yaml.
"""
import argparse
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
/usr/share/@NAME@
/usr/share/applications/@NAME@.desktop
/usr/share/icons/hicolor/*/apps/@NAME@.png
"""


def render_spec(name, version, summary, license, requires, stage):
    s = SPEC
    for k, v in (("@NAME@", name), ("@VERSION@", version), ("@SUMMARY@", summary),
                 ("@LICENSE@", license), ("@REQUIRES@", requires), ("@STAGE@", stage)):
        s = s.replace(k, v)
    return s


def stage_app(appdir, name, stage, version):
    """Assemble the sailfish-qml layout into stage/."""
    share = os.path.join(stage, "usr", "share", name)
    os.makedirs(share, exist_ok=True)
    shutil.copytree(os.path.join(appdir, "qml"), os.path.join(share, "qml"))
    appsdir = os.path.join(stage, "usr", "share", "applications")
    os.makedirs(appsdir, exist_ok=True)
    # copy the .desktop, injecting X-CallRack-Version into [Desktop Entry]
    # so the client can detect the installed version from the system .desktop
    with open(os.path.join(appdir, "%s.desktop" % name)) as fh:
        lines = fh.read().splitlines()
    out, injected = [], False
    for ln in lines:
        out.append(ln)
        if ln.strip() == "[Desktop Entry]" and not injected:
            out.append("X-CallRack-Version=%s" % version)
            injected = True
    with open(os.path.join(appsdir, "%s.desktop" % name), "w") as fh:
        fh.write("\n".join(out) + "\n")
    for size in ("86x86", "108x108", "128x128", "172x172"):
        src = os.path.join(appdir, "icons", size, "%s.png" % name)
        if os.path.isfile(src):
            dst = os.path.join(stage, "usr", "share", "icons", "hicolor", size, "apps")
            os.makedirs(dst, exist_ok=True)
            shutil.copy(src, dst)


def build_one(name, meta, outdir):
    appdir = os.path.join(ROOT, "apps", name)
    if not os.path.isdir(appdir):
        print("  skipping %s: apps/%s is missing" % (name, name)); return None
    build = meta.get("build") or {}
    stage = tempfile.mkdtemp()
    top = tempfile.mkdtemp()
    for d in ("SPECS", "BUILD", "RPMS", "SOURCES", "SRPMS", "BUILDROOT"):
        os.makedirs(os.path.join(top, d), exist_ok=True)
    version = str(build.get("version", "0.1"))
    stage_app(appdir, name, stage, version)
    reqs = "\n".join("Requires:       %s" % r for r in build.get("requires", []))
    spec = render_spec(name, version,
                       meta.get("summary", name), meta.get("license", "MIT"), reqs, stage)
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
    for dirpath, _dn, files in os.walk(os.path.join(top, "RPMS")):
        for f in files:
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
        if (meta.get("build") or {}).get("type") == "noarch-qml":
            if build_one(name, meta, args.out):
                n += 1
    print("Done: %d RPM(s) in %s" % (n, args.out))


if __name__ == "__main__":
    main()
