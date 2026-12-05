# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Purpose

Reusable GitHub composite actions wrapping the
[scalable git branching tools](https://github.com/darkpatternsdigital/scalable-git-branching-tools)
(PowerShell scripts, normally exposed as git aliases such as `git release`, `git show-deps`).
Consumers reference them as `DarkPatternsDigital/scalable-git-branching-actions/<action-dir>@<ref>`.

- `release-cleanup/`: after a PR merges, `git-release.ps1 <head> <base> -cleanupOnly`.
- `verify-tracked/`: planned. On PR open, fail unless the head branch is registered in the
  `$dependencies` graph (likely `git-show-deps.ps1 -target <head>`, which returns nothing for an
  untracked branch).
- `release-integrations/`: planned. Runs after `release-cleanup` in the same job. Kept separate
  because it pushes to feature branches and needs naming policy (branch types are a naming
  convention from the consumer's `BRANCHING.md`; the tools do not know them).
  - Inputs: `integration-pattern` (no default; fail if empty) and `service-lines-pattern`
    (default `${{ github.event.repository.default_branch }}`). Both are comma-separated
    PowerShell `-like` wildcards, e.g. `integrate/*` and `main,release/*`. A branch matching both
    counts as a service line.
  - For each integration branch with exactly one dependency: if the dependency is a service line,
    never push to it. Run `git-release.ps1 <integration> <dependency> -cleanupOnly` if the dependency
    already contains the integration branch, otherwise skip with a warning. Otherwise run
    `git-release.ps1 <integration> <dependency>` (fast-forwards the dependency, deletes the
    integration branch, re-points its dependants).
  - Loop until no change, since releases can cascade. Read the graph from the `$dependencies` tree
    (`git ls-tree`), since no tool command lists it.
  - Likely also takes the `preserve`, `dry-run`, `tools-*` and `git-user-*` inputs of
    `release-cleanup`.

## Design conventions

Keep actions minimal. Each `action.yml` is `using: composite` with `shell: pwsh` steps:

1. Fetch the tools into `${{ runner.temp }}/scalable-git-branching-tools` at `tools-ref`
   (`git init` + `fetch --depth 1` + `checkout FETCH_HEAD`, so the ref can be a branch, tag or SHA).
2. Call the needed tool script directly (`& "$env:TOOLS_PATH/git-<cmd>.ps1" ...`), inline in the
   step: no `init.ps1`, no git aliases, no helper script files.

- **The caller checks out the repo**, with `fetch-depth: 0` and a token that can push. Actions do
  not wrap `actions/checkout`, set git config, or take a working directory; they run in the
  workspace.
- Git identity for the tools' `commit-tree` onto `$dependencies` comes from `GIT_AUTHOR_*` /
  `GIT_COMMITTER_*` step env vars, so the caller's git config is not changed.
- Pass inputs to `run:` through `env:`, never by interpolating `${{ inputs.* }}` into the script.
  Calling the script directly (not through the alias, which goes via `sh`) also means `$dependencies`
  needs no escaping, and array parameters such as `-preserve` receive a real array.
- Tool settings (`scaled-git.remote`, `scaled-git.dependencyBranch`) come from the repo's git config.

## Upstream tool gotchas

- **Working directory:** the tools start some git processes (`mktree`, `hash-object`, `cat-file
  --batch`) through `System.Diagnostics.ProcessStartInfo` without setting `WorkingDirectory`, so they
  run in the .NET process's current directory, not PowerShell's location. A fresh `pwsh` started in
  the repo (a GitHub step, or the git alias) is fine. A script that does `Push-Location` and then
  calls the tools must also set `[Environment]::CurrentDirectory`; otherwise `git commit-tree`
  fails with exit 128. The test scripts do this.
- `git-release.ps1 -cleanupOnly` asserts the target contains every branch it removes, so
  squash/rebase merges fail unless `-force`. Branches already deleted on the remote are skipped. It
  removes the source plus its recursive dependencies that are not the target, the target's own
  dependencies, or `-preserve`d, and re-points their dependants at the target.
- Pushes are `--atomic`; concurrent runs race on `$dependencies` (the README's example uses a
  `concurrency` group).
- `git-tool-config.ps1 -defaultServiceLine X` fails unless `origin/X` exists.
- Upstream releases are `vX.Y.Z` tags on its `line/v0`, with floating `vX.Y` and `vX` tags.
  `tools-ref` defaults to `v0`. CI clones the tools at `v0` as well, so the sandbox and the action
  run the same tools. Upstream's `main` is frozen; don't reference it.

## Releasing

Branching follows `BRANCHING.md` (the service line is `line/v0`, not `main`). To release, push an
annotated `vX.Y.Z` tag on the line. `.github/workflows/update-version-tags.yml` then points the
floating `vX.Y` and `vX` tags (which consumers pin) at the highest release in each group. Don't move
them by hand; to resync, run that workflow manually with the release tag.

`.github/workflows/release-cleanup.yml` dogfoods `./release-cleanup` (the copy just merged into the
base branch) when a PR merges. It deletes the head branch and updates `$dependencies`, so PRs must
use merge commits; the repo only allows merge commits.

## Pull requests

When you open a pull request, add the `needs-owner-review` label (`gh pr create --label
needs-owner-review`, or `gh pr edit <number> --add-label needs-owner-review`). The repo owner
removes it after review. This label is for PRs only; it is not a triage role.

## Agent skills

### Issue tracker

Issues live in GitHub Issues for darkpatternsdigital/scalable-git-branching-actions (via `gh`). See
`docs/agents/issue-tracker.md`.

### Triage labels

Default vocabulary: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`.
See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: `GLOSSARY.md` at the repo root, ADRs in `docs/adr/` (neither exists yet). See
`docs/agents/domain.md`.

## Testing

`tests/release-cleanup/New-Sandbox.ps1` builds a repo against a local bare remote with merged
branches; `Assert-Cleanup.ps1` checks the result. CI (`.github/workflows/test.yml`, on
ubuntu/windows/macos) checks this repo out to `actions/`, builds the sandbox at the workspace root
(`git init` in place, so the untracked `actions/` folder is ignored), runs `uses:
./actions/release-cleanup`, then asserts. An `actionlint` job lints the workflows.

To build and inspect a sandbox locally (PowerShell 7+, Git 2.41+; needs network):

```powershell
$t = Join-Path ([IO.Path]::GetTempPath()) "sgba-$(Get-Random)"
git clone -q --depth 1 --branch v0 https://github.com/darkpatternsdigital/scalable-git-branching-tools.git "$t/tools"
./tests/release-cleanup/New-Sandbox.ps1 -Path "$t/ws" -RemotePath "$t/remote.git" -ToolsPath "$t/tools"
# then run each action step's script from "$t/ws" with its env vars set, or push a branch and let CI run it
./tests/release-cleanup/Assert-Cleanup.ps1 -Path "$t/ws" -ToolsPath "$t/tools"
```
