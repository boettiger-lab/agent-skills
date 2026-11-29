---
name: github-rulesets
description: "Use when setting up a new GitHub repo, applying branch protection or rulesets, or configuring merge settings (squash-only, delete branch on merge). Applies the lab's standard (no approval) or strict (1 approval) profile with one script."
license: Apache-2.0
compatibility: "Requires gh CLI authenticated with admin access to the target repo."
metadata:
  author: boettiger-lab
  version: "1.1"
---

# GitHub Repository Rulesets

Apply branch-protection rulesets and merge settings to repos. Two profiles available:

| Profile | Approvals | Dismiss stale reviews | Use for |
|---|---|---|---|
| `standard` | 0 | no | smaller / solo projects |
| `strict` | 1 | yes | larger / team projects |

Both profiles enforce: require PR, block deletion, block force push, squash-merge-only, delete branch on merge.

## How to apply

```bash
bash <this skill's directory>/apply-ruleset.sh OWNER/REPO [standard|strict]
```

The script sets the repo to squash-merge only with delete-branch-on-merge, then creates or
updates the `default-branch-protection` ruleset from `ruleset-standard.json` or
`ruleset-strict.json`. It is idempotent.

## What each ruleset does

The JSON payloads at `ruleset-standard.json` and `ruleset-strict.json` create a ruleset named `default-branch-protection` targeting `~DEFAULT_BRANCH` with these rules:

- **`deletion`** — prevents branch deletion
- **`non_fast_forward`** — blocks force pushes
- **`pull_request`** — requires a PR to merge (approval count and stale-review settings vary by profile)

## Notes

- Rulesets require the caller to have admin access to the repo.
- The `~DEFAULT_BRANCH` ref pattern automatically targets whatever the repo's default branch is (main, master, etc.).
- Repo-level merge settings (squash-only) are separate from rulesets and set via `PATCH repos/OWNER/REPO`.
