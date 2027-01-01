#!/usr/bin/env python3
"""Propose one discovered app, audited and filled in, as a catalog PR.

Given a repo from a discovered.json (see discover.py), download its release RPM,
audit it (app_audit.py) and, if it passes the FOSS-licence gate, write BOTH:
  - external-sources.yaml  (the fetch source, keyed by the real package name)
  - catalog/apps.yaml      (title, category incl. an automatic Risky verdict,
                            summary, a polished description, author, homepage)
The PR body carries the full audit (licence, permissions, scriptlets, systemd,
risky reasons) so merging stays a human decision — especially for Risky apps.

If the RPM cannot be audited (no `rpm` tool / download failed) it falls back to
the old behaviour: add only external-sources.yaml and suggest metadata in the
body. If the licence is not clearly FOSS, it proposes nothing (add it by hand).

Usage:  python3 tools/propose.py --from build/public/discovered.json \
                --repo owner/name [--sources external-sources.yaml]
                [--catalog catalog/apps.yaml] [--body-out body.md] [--no-ai]
"""
import argparse
import base64
import json
import os
import re
import sys
import tempfile
import textwrap
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import app_audit  # noqa: E402
try:
    import describe  # noqa: E402
except Exception:  # noqa: BLE001
    describe = None

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def asset_glob(asset):
    """A glob that keeps matching across releases, mirroring the file's convention."""
    low = asset.lower()
    if "aarch64" in low or "arm64" in low:
        return "*aarch64.rpm"
    if "noarch" in low:
        return "*noarch.rpm"
    return asset


def pkg_from_asset(asset, repo):
    """Best-guess package name from an RPM asset filename (fallback label only)."""
    base = asset[:-4] if asset.endswith(".rpm") else asset
    for suf in (".aarch64", ".noarch", ".armv7hl", ".x86_64", ".i486"):
        base = base.replace(suf, "")
    keep = []
    for p in base.split("-"):
        if p and p[0].isdigit():
            break
        keep.append(p)
    return "-".join(keep).strip("-") or repo.split("/")[-1]


def github_readme(repo, token=None):
    token = token or os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN")
    headers = {"User-Agent": "CallRack-propose", "Accept": "application/vnd.github+json"}
    if token:
        headers["Authorization"] = "Bearer " + token
    try:
        req = urllib.request.Request("https://api.github.com/repos/%s/readme" % repo, headers=headers)
        with urllib.request.urlopen(req, timeout=60) as r:
            data = json.load(r)
        return base64.b64decode(data.get("content", "")).decode("utf-8", "replace")
    except Exception:  # noqa: BLE001
        return ""


def _yq(s):
    """A double-quoted YAML scalar (safe for titles/summaries with punctuation)."""
    return '"' + str(s).replace("\\", "\\\\").replace('"', '\\"') + '"'


def render_catalog_entry(name, category, title, summary, description, author, repo):
    desc = " ".join((description or summary or title or name).split())
    wrapped = textwrap.wrap(desc, 74) or [desc]
    lines = [
        "%s:" % name,
        "  category: %s" % category,
        "  title: %s" % _yq(title or name),
        "  summary: %s" % _yq(summary or title or name),
        "  description: >",
    ]
    lines += ["    " + ln for ln in wrapped]
    lines += [
        "  author: %s" % _yq(author or repo.split("/")[0]),
        "  homepage: https://github.com/%s" % repo,
    ]
    return "\n".join(lines) + "\n"


def catalog_has_key(catalog_text, name):
    return re.search(r"(?m)^%s:\s*$" % re.escape(name), catalog_text) is not None


def _slug(name):
    return re.sub(r"[^A-Za-z0-9._-]+", "-", name).strip("-") or "app"


def _frag_texts(ddir):
    if not os.path.isdir(ddir):
        return []
    return [open(os.path.join(ddir, f)).read() for f in sorted(os.listdir(ddir))
            if f.endswith((".yaml", ".yml"))]


def repo_listed(sources_file, sources_d, repo):
    """True if the repo is already in external-sources.yaml or a drop-in fragment."""
    needle = "repo: %s" % repo
    texts = [open(sources_file).read()] if os.path.exists(sources_file) else []
    texts += _frag_texts(sources_d)
    return any(needle in t for t in texts)


def catalog_listed(catalog_file, catalog_d, name):
    """True if `name` is already a key in catalog/apps.yaml or a drop-in fragment."""
    if os.path.exists(catalog_file) and catalog_has_key(open(catalog_file).read(), name):
        return True
    return any(catalog_has_key(t, name) for t in _frag_texts(catalog_d))


def write_body(path, repo, cand, aud, name, description, gated_out=False):
    def row(k, v):
        return "| **%s** | %s |\n" % (k, v)
    perms = ", ".join(aud.get("permissions") or []) or "(none declared)"
    lic = aud.get("license") or "(unknown)"
    risky = aud.get("risky")
    reason_list = aud.get("risky_reasons") or []
    reasons = "; ".join(reason_list) or "none"
    head = ""
    if risky:
        # A short, human TL;DR at the very top, so a reviewer sees *why* it is risky
        # at a glance without reading the whole audit table below.
        what = aud.get("title") or name
        bullets = "\n".join("- %s" % r for r in reason_list) or "- (see the audit below)"
        head += ("## ⚠️ Risky — needs your review\n\n"
                 "**TL;DR:** **%s** is flagged **Risky**, so it stays hidden in the store "
                 "until the user turns on “Show risky apps”. It is flagged because:\n\n"
                 "%s\n\n"
                 "Merge only if these are expected for what the app does. "
                 "Risky apps are never auto-merged — this one waits for you.\n\n---\n\n"
                 % (what, bullets))
    head += ("Discovered on GitHub and **audited automatically**. "
             "Merging is the review step.\n\n")
    table = ("| | |\n|---|---|\n"
             + row("Repo", "[%s](https://github.com/%s)" % (repo, repo))
             + row("Package", "`%s`" % name)
             + row("Version", aud.get("version") or cand.get("version", ""))
             + row("Licence", "%s %s" % (lic, "✅ FOSS" if aud.get("is_foss") else "❌ not in allowlist"))
             + row("Category", aud.get("category", ""))
             + row("Permissions", perms)
             + row("Sandboxing", "DISABLED ⚠️" if aud.get("sandboxing_disabled") else "on")
             + row("Install scriptlets", "yes ⚠️" if aud.get("has_scriptlets") else "no")
             + row("systemd units", ", ".join(aud.get("systemd_units") or []) or "none")
             + row("Risky verdict", ("**YES** — %s" % reasons) if risky else "no"))
    prop = render_catalog_entry(name, aud.get("category", "Other"), aud.get("title"),
                                aud.get("summary"), description,
                                cand.get("author") or repo.split("/")[0], repo)
    checklist = ("\n**Check before merge:** the licence really allows redistribution · "
                 "the permissions and any scriptlets are acceptable · dependencies resolve "
                 "on the Callback · the description reads well.\n")
    written = ("\nThis PR added the source to `external-sources.yaml` and the entry below to "
               "`catalog/apps.yaml`:\n\n```yaml\n%s```\n" % prop)
    if gated_out:
        written = ("\n_Not filed automatically — the licence (%s) is not in the FOSS "
                   "allowlist. Add it by hand if it is OK to redistribute._\n" % lic)
    with open(path, "w") as fh:
        fh.write(head + table + written + checklist
                 + "\n_Opened by the discovery job._\n")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--from", dest="src", default=os.path.join(ROOT, "build", "public", "discovered.json"))
    ap.add_argument("--repo", required=True)
    ap.add_argument("--sources", default=os.path.join(ROOT, "external-sources.yaml"))
    ap.add_argument("--catalog", default=os.path.join(ROOT, "catalog", "apps.yaml"))
    # Drop-in dirs: one file per app, so parallel discovery PRs never edit the
    # same file and merge without conflicts.
    ap.add_argument("--sources-d", default=os.path.join(ROOT, "external-sources.d"))
    ap.add_argument("--catalog-d", default=os.path.join(ROOT, "catalog", "apps.d"))
    ap.add_argument("--body-out")
    ap.add_argument("--label-out", help="write 'auto-onboard' (clean) or 'risky' here, "
                                        "for the CI to decide whether to auto-merge")
    ap.add_argument("--no-ai", action="store_true", help="skip the Models description polish")
    args = ap.parse_args()

    def set_label(value):
        if args.label_out:
            with open(args.label_out, "w") as fh:
                fh.write(value)
    # default to the safe side until we know the app is clean
    set_label("risky")

    cands = json.load(open(args.src)).get("candidates") or []
    cand = next((c for c in cands if c.get("repo", "").lower() == args.repo.lower()), None)
    if not cand:
        print("propose: %s not among the candidates" % args.repo)
        return
    repo = cand["repo"]

    if repo_listed(args.sources, args.sources_d, repo):
        print("propose: %s already listed (file or fragment); nothing to add" % repo)
        return

    # --- audit the release RPM ------------------------------------------------
    aud, tmp = {}, None
    try:
        fd, tmp = tempfile.mkstemp(suffix=".rpm")
        os.close(fd)
        app_audit.download(cand.get("url", ""), tmp)
        aud = app_audit.audit_rpm(tmp, repo)
    except Exception as e:  # noqa: BLE001 - audit is best-effort; fall back below
        print("propose: could not audit %s (%s); proposing source only" % (repo, e), file=sys.stderr)
    finally:
        if tmp and os.path.exists(tmp):
            os.unlink(tmp)

    audited = bool(aud.get("name"))
    name = aud.get("name") or pkg_from_asset(cand.get("asset", ""), repo)
    glob = asset_glob(cand.get("asset", ""))

    # --- licence gate ---------------------------------------------------------
    if audited and not aud.get("is_foss"):
        print("propose: skipping %s — licence %r not in the FOSS allowlist; "
              "add by hand if redistribution is OK" % (repo, aud.get("license") or "unknown"))
        if args.body_out:
            write_body(args.body_out, repo, cand, aud, name, "", gated_out=True)
        return

    # --- polished description (Phase 2; OFF by default) -----------------------
    # The description comes from the RPM summary unless GitHub Models is explicitly
    # enabled with CALLRACK_USE_MODELS=1 (and the account has Models access). Off by
    # default so onboarding needs nothing extra to be set up.
    description = aud.get("summary") or cand.get("description") or ""
    use_models = os.environ.get("CALLRACK_USE_MODELS", "").lower() in ("1", "true", "yes", "on")
    if audited and describe and use_models and not args.no_ai:
        readme = github_readme(repo)
        polished = describe.polish(aud.get("title") or name, aud.get("summary") or "", readme)
        if polished:
            description = polished

    # --- write external-sources.d/<name>.yaml (one file per app) --------------
    note = " (RISKY: %s)" % "; ".join(aud.get("risky_reasons") or []) if aud.get("risky") else ""
    os.makedirs(args.sources_d, exist_ok=True)
    sfrag = os.path.join(args.sources_d, _slug(name) + ".yaml")
    with open(sfrag, "w") as fh:
        fh.write("# discovered: %s%s\n- name: %s\n  repo: %s\n  asset: \"%s\"\n"
                 % (repo, note, name, repo, glob))
    print("propose: wrote %s%s" % (os.path.relpath(sfrag, ROOT), note))

    # --- write catalog/apps.d/<name>.yaml (only if audited, not present) -------
    if audited:
        if catalog_listed(args.catalog, args.catalog_d, name):
            print("propose: %s already in catalog (file or fragment); leaving it" % name)
        else:
            os.makedirs(args.catalog_d, exist_ok=True)
            block = render_catalog_entry(name, aud.get("category", "Other"), aud.get("title"),
                                         aud.get("summary"), description,
                                         cand.get("author") or repo.split("/")[0], repo)
            cfrag = os.path.join(args.catalog_d, _slug(name) + ".yaml")
            with open(cfrag, "w") as fh:
                fh.write(block)
            print("propose: wrote %s (category %s)"
                  % (os.path.relpath(cfrag, ROOT), aud.get("category")))

    # Clean = fully audited AND not Risky -> the CI may auto-merge it. Anything
    # unaudited or Risky stays "risky" (the default) and waits for a human.
    if audited and not aud.get("risky"):
        set_label("auto-onboard")

    if args.body_out:
        write_body(args.body_out, repo, cand, aud if audited else {"category": "Other",
                   "permissions": [], "license": ""}, name, description)


if __name__ == "__main__":
    main()
