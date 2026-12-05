# Branching strategy

This repo publishes GitHub Actions from one line; consumers pin release tags, so branches exist only to isolate changes until they merge.

_Model: [A scalable Git branching model, Revisited](https://dekrey.net/articles/scalable-git-branching-model-revisited/)_

## Maintained service lines

**Latest version**: `line/v0`
The only line; it carries the newest 0.x release. Each release is a full version tag (`v0.0.1`) plus the floating `v<major>` and `v<major>.<minor>` tags that consumers pin, all on the line. A new major gets its own `line/v<major>`, which depends on the previous line while that one is maintained.
_Avoid_: `main`, `master`, `release/*` branches, branches named `v<major>` (they would clash with the floating tags)

## Release cadence

**Per change**:
Each merged change can be tagged as a release on its own. **Release candidates** are not used.
_Avoid_: scheduled batch releases

## Naming

**Feature**: `feature/<issue>-slug` or `feature/<slug>`
Every change, including fixes, CI and docs. Include the GitHub issue number when an issue exists.
_Avoid_: `bugfix/`, `task/`, `infra/` and other sub-type prefixes; names without the `feature/` prefix

**Integration**: `integrate/<a>-<b>`
Named after the conflicting **Features**, using their issue numbers or slugs.
