# catalog/apps.d/ — drop-in catalog fragments

Each app may have its own `<package>.yaml` here instead of being added to the big
`catalog/apps.yaml`. `build_catalog.py` reads both (a fragment wins on key clash).

One file per app means the discovery job's parallel PRs never edit the same file,
so they merge in any order without conflicts.

A fragment is a YAML mapping keyed by the real package name (same shape as an
entry in `catalog/apps.yaml`):

```yaml
harbour-example:
  category: Utilities        # or Risky (hidden until the user opts in)
  title: Example
  summary: One line about it
  description: >
    Two or three plain sentences about what it does.
  author: Upstream Author
  homepage: https://github.com/owner/repo
```

The fetch source for the same app goes in `external-sources.d/<package>.yaml`.
