# Scalable git branching actions

Reusable GitHub Actions for repositories that use the
[scalable git branching tools](https://github.com/darkpatternsdigital/scalable-git-branching-tools)
([model](https://dekrey.net/articles/scalable-git-branching-model-revisited/)).

| Action | Status | What it does |
|---|---|---|
| [`release-cleanup`](#release-cleanup) | Available | After a PR merges, runs `git release <head> <base> -cleanupOnly` |
| [`verify-tracked`](#verify-tracked) | Available | On PR open/update, fails if the head branch is not in the dependency graph |
| `release-integrations` | Planned | After `release-cleanup`, releases integration branches left with a single dependency into that dependency |

All actions run on Linux, Windows and macOS GitHub-hosted runners (they need
PowerShell 7+ and Git 2.41+, which those runners include).

## `release-cleanup`

When a pull request merges, this action:

1. deletes the PR's head branch, plus any of its dependencies that are now
   fully contained in the base branch (branches already deleted, for example
   by GitHub's "Automatically delete head branches", are skipped);
2. rewrites the `$dependencies` tracking branch so that branches that depended
   on the removed branches now depend on the base branch;
3. pushes both changes.

```yaml
name: Clean up merged branches
on:
  pull_request:
    types: [closed]

# The tools push the $dependencies branch; serialize runs so concurrent
# merges do not reject each other's pushes.
concurrency:
  group: scalable-git-branching-dependencies
  cancel-in-progress: false

jobs:
  release-cleanup:
    # Only merged PRs whose head branch lives in this repository.
    if: >-
      github.event.pull_request.merged &&
      github.event.pull_request.head.repo.full_name == github.repository
    runs-on: ubuntu-latest
    permissions:
      contents: write
    steps:
      # Full history is required; the checkout's token is used to push.
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0
      - uses: DarkPatternsDigital/scalable-git-branching-actions/release-cleanup@v0
```

### Notes

- **Use merge commits.** `-cleanupOnly` checks that the base branch contains
  every branch it removes. Squash and rebase merges create new commits, so
  that check fails. Setting `force: 'true'` skips the check; only do so if you
  accept deleting branches whose commits are not in the base branch.
- **Service lines are deleted too** if they are the PR's head branch. Merging a
  service line into another (for example `release/1.x` into `main`) through a
  PR would delete it; list long-lived branches in `preserve`, or skip those PRs
  with the job's `if`.
- **Protected branches.** The token must be allowed to push `$dependencies` and
  delete the cleaned-up branches. If branch rules block `GITHUB_TOKEN`, give
  `actions/checkout` a different `token`.
- **Tool configuration** (`scaled-git.remote`, `scaled-git.dependencyBranch`)
  is read from the checked-out repository's git config. Set it with
  `git config` in an earlier step if the defaults (first remote,
  `$dependencies`) do not fit.
- **Pin the tools.** `tools-ref` defaults to the tools' `main` branch; pin a
  commit SHA for reproducible runs.

### Inputs

| Input | Default | Description |
|---|---|---|
| `source` | PR head branch | Branch that was merged |
| `target` | PR base branch | Branch that received the merge |
| `preserve` | | Comma-separated branches never to delete |
| `comment` | | Commit message for the `$dependencies` update |
| `force` | `false` | Skip the "target contains it" checks |
| `dry-run` | `false` | Report changes without pushing |
| `tools-repository` | `darkpatternsdigital/scalable-git-branching-tools` | Where to fetch the tools from |
| `tools-ref` | `main` | Branch, tag or SHA of the tools |
| `git-user-name` / `git-user-email` | `github-actions[bot]` | Committer of the `$dependencies` update |

## `verify-tracked`

Fails unless the PR's head branch has at least one dependency recorded in the
`$dependencies` graph, so that `release-cleanup` and the tools' currency checks
know where it belongs. Make it a required status check to block merging
untracked branches.

```yaml
name: Verify branch is tracked
on:
  pull_request:
    types: [opened, synchronize, reopened]

jobs:
  verify-tracked:
    # Branches from forks cannot be registered in this repository's graph.
    if: github.event.pull_request.head.repo.full_name == github.repository
    runs-on: ubuntu-latest
    permissions:
      contents: read
    steps:
      - uses: actions/checkout@v4
      - uses: DarkPatternsDigital/scalable-git-branching-actions/verify-tracked@v0
```

When it fails, register the branch (for example `git add-deps <dependency>
-target <branch>`) and re-run the check; registering does not push to the PR
branch, so it does not re-trigger the workflow.

### Inputs and outputs

| Input | Default | Description |
|---|---|---|
| `branch` | PR head branch | Branch that must be tracked |
| `tools-repository` | `darkpatternsdigital/scalable-git-branching-tools` | Where to fetch the tools from |
| `tools-ref` | `main` | Branch, tag or SHA of the tools |

Output `dependencies` is the branch's direct dependencies, comma-separated.

## Development

See [CLAUDE.md](./CLAUDE.md) for the layout and how to run the tests locally.
