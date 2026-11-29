---
name: external-issue-templates
description: >
  Never file a GitHub issue in a repository owned by another user or organization without
  first checking it for issue templates and issue forms. Use BEFORE any `gh issue create`,
  `gh api .../issues`, or issue draft aimed at a repo outside Carl's own accounts and orgs
  (for example portolan-sdi, duckdb, OSGeo, h3, felt), and before editing the body of an
  issue filed there.
metadata:
  author: boettiger-lab
  version: "1.1"
---

# Check for issue templates before filing outside our orgs

`gh issue create --body` and the REST API skip issue forms, so a body written from scratch
can be labelled `needs-rewrite`, flagged by a bot or closed. That happened on
portolan-sdi/portolan-spec#278 (2026-11-20) within minutes. This applies to any repo whose
owner is not Carl or one of his orgs (`cboettig`, `boettiger-lab`, `espm-157`, ...).

## Find the templates

Look in the repo, then in the owner's org-wide `.github` repo, which applies to every repo
without templates of its own. A 404 means none at that level.

```bash
OWNER=portolan-sdi REPO=portolan-spec
gh api repos/$OWNER/$REPO/contents/.github/ISSUE_TEMPLATE --jq '.[].name'
gh api repos/$OWNER/.github/contents/.github/ISSUE_TEMPLATE --jq '.[].name'
gh api repos/$OWNER/$REPO/contents/.github/ISSUE_TEMPLATE/<file> --jq .content | base64 -d
```

Also read `config.yml` in that folder (`blank_issues_enabled: false` means a form is
required; `contact_links` may send questions elsewhere) and `CONTRIBUTING.md`. With no
templates anywhere, write a normal issue that follows CONTRIBUTING.md.

## Write the body as the form renders it

The web form becomes markdown with each field's label as a `###` heading. Write the same:

- one `###` heading per field, with the label text exactly, in the form's order;
- every field marked `validations: required: true` filled with real content;
- dropdown answers copied verbatim from the field's `options`;
- for a markdown template, its headings kept and its placeholder text and comments removed;
- only commands and output you actually ran.

## Apply the form's labels

`gh` does not apply the form's `labels:`, so pass them with `--label`, using only labels
that exist (`gh label list -R $OWNER/$REPO`). Setting labels needs triage permission
(`gh api repos/$OWNER/$REPO --jq .permissions.triage`). Without it, give Carl the form's URL
(`https://github.com/$OWNER/$REPO/issues/new?template=<file>.yml`) and the text for each
field to file in the browser, where the form applies its own labels.

After filing, check a few minutes later for a bot comment or a `needs-rewrite` label. To fix
an issue filed without the template, rewrite its body into the form's headings, get Carl's
OK, and `gh issue edit`.
