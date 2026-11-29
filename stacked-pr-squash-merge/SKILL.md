---
name: stacked-pr-squash-merge
description: >
  Safely merging stacked or dependent pull requests. Read BEFORE squash-merging
  any PR when another open PR is based on its branch, or when merging several
  related PRs in sequence. Squash-merging a base PR retargets the dependent PR
  with a ballooned or conflicting diff, and can silently drop late commits. Use
  whenever you run `gh pr merge`/`--delete-branch` on more than one related PR,
  or after pushing a late commit to an already-open PR.
metadata:
  author: boettiger-lab
  version: "1.2"
---

# Merging stacked / dependent PRs (the squash-drop gotcha)

When PR-B's base branch is PR-A's head branch (a *stacked* PR), or when a late commit is
pushed to an open PR right before merging, a squash-merge of the base goes wrong in two ways:

- **The dependent PR gets a ballooned diff.** When PR-A's branch is deleted after merge,
  GitHub retargets PR-B to PR-A's base (`main`). PR-B still carries PR-A's original
  commits, which `main` now holds only as one squashed commit, so PR-B shows PR-A's
  changes again or conflicts.
- **Squash silently drops commits.** A squash collapses the branch tip at merge time. A
  commit pushed seconds before merging, or one that lives only in the other PR, may never
  reach `main`, even when the cluster was deployed from a local tree that had it.

Lab repos set `delete_branch_on_merge=true` (see `github-rulesets`), so the base branch is
deleted on merge whether or not you pass `--delete-branch`.

## Safe procedure

1. **Prefer not to stack.** Branch each PR from `main`; independent PRs merge in any order.
2. **If PRs are stacked, merge bottom-up.** Retarget the dependent PR first
   (`gh pr edit <B> --base main`), then merge PR-A, then rebase PR-B onto the new `main`,
   dropping PR-A's commits.
3. **Before merging a PR you just pushed to,** check its head has the commit
   (`gh pr view <n> --json commits`).
4. **After every squash-merge, check `main`** (`git fetch -q && git show origin/main:<file>`)
   for the change, even when the cluster already shows it. If a commit was dropped, land it
   in a small follow-up PR.

On 2026-07-06 two of twelve squash-merges in a fleet roll lost their second commit, and only
a manual sweep of `main` found both.
