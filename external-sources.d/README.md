# external-sources.d/ — drop-in source fragments

Each app may have its own `<package>.yaml` here instead of being appended to the
big `external-sources.yaml`. `fetch_external.py` and `discover.py` read both.

One file per app means the discovery job's parallel PRs never edit the same file,
so they merge in any order without conflicts.

A fragment is a YAML list of sources (same shape as entries under `sources:` in
`external-sources.yaml`):

```yaml
# discovered: owner/repo
- name: harbour-example        # the RPM's real %{NAME}
  repo: owner/repo
  asset: "*aarch64.rpm"
```

The catalog metadata for the same app goes in `catalog/apps.d/<package>.yaml`.
