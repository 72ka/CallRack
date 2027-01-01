#!/usr/bin/env python3
"""Deterministic audit of a third-party app RPM for auto-onboarding.

Given a downloaded RPM (and its repo), read what CallRack needs to file it
without a human reading the package: the real package name, title, version,
summary, a category guess, the Sailjail permissions, install scriptlets and
systemd units, the licence, and from all that a RISKY verdict and a FOSS-licence
gate.

The decision functions (classify_risky / is_foss / guess_category) are pure and
unit-tested; audit_rpm() just gathers the facts (via `rpm` + bsdtar/rpm2cpio) and
feeds them in. Everything degrades gracefully: if a tool or the network is
missing, the unknown fields come back empty rather than raising, and the caller
can fall back to a manual proposal.
"""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.request

RPM = os.environ.get("RPM", "rpm")

# Permissions that expose personal data or the phone stack. Their presence alone
# puts the app in the Risky category (hidden until the user opts in). Common,
# low-stakes ones (Audio, Microphone, Camera, Pictures, MediaIndexing, Internet,
# Documents, Downloads, Music, Videos, UserDirs) are deliberately NOT here.
SENSITIVE_PERMS = {
    "CommunicationHistory", "Contacts", "Phone", "Calls", "Messages", "Telephony",
    "Location", "Accounts", "Calendar", "Secrets", "Ambience", "Sharing",
    "Sync", "RemovableMedia", "Bluetooth", "NFC",
}

# SPDX ids we accept as redistributable FOSS. Anything else (NOASSERTION, None,
# a proprietary id) does not pass the gate and is left for a manual decision.
FOSS_LICENSES = {
    "GPL-2.0", "GPL-2.0-only", "GPL-2.0-or-later",
    "GPL-3.0", "GPL-3.0-only", "GPL-3.0-or-later",
    "LGPL-2.1-only", "LGPL-2.1-or-later", "LGPL-3.0-only", "LGPL-3.0-or-later",
    "AGPL-3.0-only", "AGPL-3.0-or-later",
    "Apache-2.0", "MIT", "BSD-2-Clause", "BSD-3-Clause", "0BSD",
    "MPL-2.0", "ISC", "Zlib", "Unlicense", "CC0-1.0",
    "EPL-2.0", "EUPL-1.2", "Artistic-2.0", "BSL-1.0",
    "CC-BY-4.0", "CC-BY-SA-4.0",
}

# freedesktop .desktop Categories -> CallRack category. First match wins.
_CATEGORY_MAP = [
    ("Game", "Games"),
    ("AudioVideo", "Multimedia"), ("Audio", "Multimedia"), ("Video", "Multimedia"),
    ("Graphics", "Graphics"),
    ("Office", "Productivity"), ("TextEditor", "Productivity"),
    ("Network", "Internet"),
    ("Development", "Development"),
    ("System", "System"), ("Settings", "System"),
    ("Utility", "Utilities"),
]


def is_foss(spdx):
    """True if the SPDX licence id is a known redistributable FOSS licence."""
    if not spdx:
        return False
    return spdx.strip() in FOSS_LICENSES


def guess_category(desktop_categories, risky):
    """A CallRack category from the .desktop Categories= string. Risky wins."""
    if risky:
        return "Risky"
    cats = [c.strip() for c in (desktop_categories or "").split(";") if c.strip()]
    for token, callrack in _CATEGORY_MAP:
        if token in cats:
            return callrack
    return "Other"


def classify_risky(permissions, sandboxing_disabled, scriptlets_text, systemd_units):
    """(risky, reasons). Deliberately conservative: it would rather flag a clean
    app for a second look than let a system-touching one through as normal. A
    human can downgrade it in review."""
    reasons = []
    sens = sorted(set(permissions) & SENSITIVE_PERMS)
    if sens:
        reasons.append("sensitive permissions: " + ", ".join(sens))
    if sandboxing_disabled:
        reasons.append("Sandboxing=Disabled (no sandbox)")
    if (scriptlets_text or "").strip():
        # A harbour-clean app has no install scriptlets; one that does can touch
        # the system as root, so flag it (callback-fonts / callback-compact style).
        hint = ""
        low = scriptlets_text.lower()
        for needle in ("devel-su", "systemctl", "/usr/share/", "/etc/", "ln -", "cp ", "sed -i"):
            if needle in low:
                hint = " (touches the system)"
                break
        reasons.append("install scriptlets present" + hint)
    autostart = [u for u in (systemd_units or []) if ".wants/" in u]
    if autostart:
        reasons.append("auto-started background service(s)")
    elif systemd_units:
        reasons.append("ships a systemd service")
    return (bool(reasons), reasons)


# ---- fact gathering (needs `rpm`; .desktop needs bsdtar or rpm2cpio) ----------

def _run(cmd, shell=False):
    try:
        r = subprocess.run(cmd, shell=shell, capture_output=True, text=True, timeout=120)
        return r.stdout if r.returncode == 0 else ""
    except Exception:  # noqa: BLE001 - tool missing / timeout -> unknown, not fatal
        return ""


def _rpm_header(path):
    fmt = "%{NAME}|%{VERSION}-%{RELEASE}|%{ARCH}|%{SUMMARY}"
    out = _run([RPM, "-qp", "--qf", fmt, "--nosignature", path])
    if not out or "|" not in out:
        return {}
    name, ver, arch, summary = out.split("|", 3)
    return {"name": name, "version": ver, "arch": arch, "summary": summary.strip()}


def _rpm_scripts(path):
    return _run([RPM, "-qp", "--scripts", "--nosignature", path])


def _rpm_systemd_units(path):
    out = _run([RPM, "-qlp", "--nosignature", path])
    return [ln.strip() for ln in out.splitlines()
            if "/systemd/" in ln and ln.strip().endswith(".service")]


def _extract_desktop(path):
    """Return the first .desktop file's text from the RPM, or ''."""
    tmp = tempfile.mkdtemp()
    try:
        pats = ["usr/share/applications/*.desktop", "./usr/share/applications/*.desktop"]
        if shutil.which("bsdtar"):
            _run(["bsdtar", "-x", "-f", path, "-C", tmp] + pats)
        else:
            _run("rpm2cpio '%s' | cpio -idmu --quiet '*usr/share/applications/*.desktop'" % path,
                 shell=True)
            # cpio extracts under cwd; move to tmp is awkward, so just read from cwd tree
        base = os.path.join(tmp, "usr/share/applications")
        found = []
        for root in (base, os.path.join(os.getcwd(), "usr/share/applications")):
            if os.path.isdir(root):
                found += [os.path.join(root, f) for f in os.listdir(root) if f.endswith(".desktop")]
        for f in sorted(found):
            try:
                return open(f, encoding="utf-8", errors="replace").read()
            except Exception:
                continue
        return ""
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def _parse_desktop(text):
    """(name, categories, permissions[list], sandboxing_disabled) from .desktop text."""
    name = categories = ""
    perms = []
    sandboxing = ""
    section = ""
    for raw in (text or "").splitlines():
        line = raw.strip()
        if line.startswith("[") and line.endswith("]"):
            section = line[1:-1]
            continue
        if "=" not in line or line.startswith("#"):
            continue
        key, _, val = line.partition("=")
        key, val = key.strip(), val.strip()
        if section == "Desktop Entry" and key == "Name" and val:
            name = val
        elif section == "Desktop Entry" and key == "Categories":
            categories = val
        elif section == "X-Sailjail" and key == "Permissions":
            perms = [p.strip() for p in re.split(r"[;,]", val) if p.strip()]
        elif section == "X-Sailjail" and key == "Sandboxing":
            sandboxing = val
    return name, categories, perms, (sandboxing.lower() == "disabled")


def github_license(repo, token=None):
    """SPDX licence id for a GitHub repo, or '' (network/None tolerated)."""
    token = token or os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN")
    headers = {"User-Agent": "CallRack-audit", "Accept": "application/vnd.github+json"}
    if token:
        headers["Authorization"] = "Bearer " + token
    try:
        req = urllib.request.Request("https://api.github.com/repos/%s" % repo, headers=headers)
        with urllib.request.urlopen(req, timeout=60) as r:
            data = json.load(r)
        spdx = ((data.get("license") or {}).get("spdx_id")) or ""
        return "" if spdx in ("NOASSERTION", "NONE") else spdx
    except Exception:  # noqa: BLE001
        return ""


def audit_rpm(path, repo=""):
    """Full dossier for an RPM at `path` (repo optional, for the licence)."""
    hdr = _rpm_header(path)
    dtext = _extract_desktop(path)
    dname, dcats, perms, sandboxing_off = _parse_desktop(dtext)
    scripts = _rpm_scripts(path)
    units = _rpm_systemd_units(path)
    risky, reasons = classify_risky(perms, sandboxing_off, scripts, units)
    spdx = github_license(repo) if repo else ""
    return {
        "name": hdr.get("name", ""),
        "version": hdr.get("version", ""),
        "arch": hdr.get("arch", ""),
        "summary": hdr.get("summary", ""),
        "title": dname or "",
        "categories": dcats,
        "permissions": perms,
        "sandboxing_disabled": sandboxing_off,
        "systemd_units": units,
        "has_scriptlets": bool((scripts or "").strip()),
        "license": spdx,
        "is_foss": is_foss(spdx),
        "risky": risky,
        "risky_reasons": reasons,
        "category": guess_category(dcats, risky),
    }


def download(url, dst, token=None):
    """Download a (release asset) URL to dst. Raises on failure."""
    headers = {"User-Agent": "CallRack-audit"}
    token = token or os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN")
    # asset browser_download_url does not need auth, but sending it is harmless
    if token and "api.github.com" in url:
        headers["Authorization"] = "Bearer " + token
    req = urllib.request.Request(url, headers=headers)
    with urllib.request.urlopen(req, timeout=120) as r, open(dst, "wb") as f:
        shutil.copyfileobj(r, f)


if __name__ == "__main__":
    # ad-hoc: audit a local RPM, optionally with a repo for the licence
    if len(sys.argv) < 2:
        sys.exit("usage: app_audit.py <file.rpm> [owner/repo]")
    print(json.dumps(audit_rpm(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else ""),
                     ensure_ascii=False, indent=2))
