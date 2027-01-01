#!/usr/bin/env python3
"""Polish a catalog description with GitHub Models (optional, best-effort).

Given an app's title, RPM summary and a README excerpt, ask a small model to
write a 2-3 sentence catalog description in CallRack's house style. This is the
ONE place an LLM is used in onboarding; it only writes prose. Everything else
(risky verdict, licence gate, metadata) is deterministic in app_audit.py.

It is always optional: if Models is not reachable or not enabled for the token,
polish() returns "" and the caller falls back to the RPM summary. Needs a token
with Models access (in Actions add `permissions: models: read` and pass
GITHUB_TOKEN); override the model with CALLRACK_DESCRIBE_MODEL.

Usage (ad-hoc):  echo "<readme>" | python3 tools/describe.py "<title>" "<summary>"
"""
import json
import os
import sys
import urllib.request

ENDPOINT = os.environ.get("CALLRACK_MODELS_ENDPOINT",
                          "https://models.github.ai/inference/chat/completions")
MODEL = os.environ.get("CALLRACK_DESCRIBE_MODEL", "openai/gpt-4o-mini")

SYSTEM = (
    "You write short app descriptions for CallRack, a homebrew app store for the "
    "Commodore Callback 8020 (a Sailfish OS phone with a hardware keypad). "
    "Write 2-3 plain sentences, in English, factual and concrete, no marketing "
    "fluff, no emoji, no headings. Say what the app does and, if clearly relevant, "
    "that it is for the Callback. If it is a fork or based on another project, "
    "credit the original. Do not invent features you are not told about."
)


def polish(title, summary, readme_excerpt="", model=None, token=None, timeout=60):
    """Return a polished description, or "" on any problem (caller should fall back)."""
    token = token or os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN")
    if not token:
        return ""
    user = ("App title: %s\nPackage summary: %s\n\nREADME excerpt:\n%s\n\n"
            "Write the description now." % (title or "", summary or "",
                                            (readme_excerpt or "")[:4000]))
    body = json.dumps({
        "model": model or MODEL,
        "messages": [{"role": "system", "content": SYSTEM},
                     {"role": "user", "content": user}],
        "temperature": 0.3,
    }).encode()
    req = urllib.request.Request(ENDPOINT, data=body, headers={
        "Content-Type": "application/json",
        "Accept": "application/vnd.github+json",
        "Authorization": "Bearer " + token,
        "User-Agent": "CallRack-describe",
    })
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            data = json.load(r)
        text = (data.get("choices") or [{}])[0].get("message", {}).get("content", "")
        return " ".join(text.split()).strip()
    except Exception as e:  # noqa: BLE001 - Models optional; fall back to the summary
        sys.stderr.write("describe: Models unavailable (%s); falling back\n" % str(e)[:120])
        return ""


if __name__ == "__main__":
    t = sys.argv[1] if len(sys.argv) > 1 else ""
    s = sys.argv[2] if len(sys.argv) > 2 else ""
    readme = sys.stdin.read() if not sys.stdin.isatty() else ""
    print(polish(t, s, readme) or "(no description produced)")
