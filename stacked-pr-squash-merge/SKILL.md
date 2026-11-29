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
  version: "1.1"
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

1. **Prefer not to stack.** Rebase each branch directly onto `main` and open
   independent PRs. Independent PRs squash-merge in any order without interaction.

2. **If PRs are stacked, merge bottom-up, one at a time.** Before merging or
   deleting the base (PR-A), **retarget the dependent PR to `main` first**:
   ```bash
   gh pr edit <B> --base main      # retarget BEFORE deleting PR-A's branch
   ```
   Confirm the retarget, *then* merge PR-A. Then rebase PR-B onto the new `main` so its
   diff shows only its own changes.

3. **Fold late edits into one commit.** If you push a new commit to an
   already-open PR just before merging, either squash locally first or re-verify
   the PR head includes it (`gh pr view <n> --json commits`) before merging.

4. **Verify `main` after every squash-merge.** Don't trust the green "Merged".
   Confirm the merged branch actually landed *all* intended changes:
   ```bash
   git fetch origin -q
   git show origin/main:path/to/file | grep <the-change>
   ```
   Do this even when a deploy/cluster already shows the change — you may have
   applied from a local tree that had commits the squash dropped.

## Recovery

- **Dependent PR ballooned or closed:** reopen it if needed, `gh pr edit <B> --base main`,
  rebase onto `main` (dropping PR-A's commits), and push.
- **Commits dropped from a squash:** land them via a small follow-up PR (a
  "reconcile main" PR) rather than re-opening the merged one.

## Incident

On 2026-07-06 two of twelve squash-merges in a fleet model-config roll captured only the
first of two commits. `main` kept the old default while the pods served the new one, and
only a manual `git show origin/main` sweep found the second case.
