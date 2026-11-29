---
name: external-issue-templates
description: >
  Use BEFORE any `gh issue create`, `gh api .../issues` or issue draft, in any repo.
metadata:
  author: boettiger-lab
  version: "2.1"
---

`gh` skips issue forms, so before filing in any repo, read the repo's `.github/ISSUE_TEMPLATE/` (or the
owner's `.github` repo if it has none) and write the body with the template's exact headings,
required fields and labels.

A PreToolUse hook (`~/.claude/hooks/issue-template-guard.py`) blocks a filing in a repo that
has templates until the command is rerun with `ISSUE_TEMPLATES_CHECKED=1` in front.
