---
name: external-issue-templates
description: >
  Use BEFORE any `gh issue create`, `gh api .../issues` or issue draft for a repo outside
  Carl's own accounts and orgs (cboettig, boettiger-lab, espm-157, ...).
metadata:
  author: boettiger-lab
  version: "2.0"
---

`gh` skips issue forms, so before filing, read the repo's `.github/ISSUE_TEMPLATE/` (or the
owner's `.github` repo if it has none) and write the body with the template's exact headings,
required fields and labels.
