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
  version: "1.0"
---

# Check for issue templates before filing outside our orgs

An issue in someone else's repo has to follow their templates. Many projects enforce them:
`gh issue create --body` and the REST API skip issue forms entirely, so a body written from
scratch can be labelled `needs-rewrite`, commented on by a bot, or closed. That happened on
portolan-sdi/portolan-spec#278 (2026-11-20): the body had no form headings and no type
label, and governance automation flagged it within minutes.

This applies to any repo whose owner is not Carl or one of his own orgs (`cboettig`,
`boettiger-lab`, `espm-157`, ...). Check the templates and draft the body in their format.

## 1. Find the templates

Look in the repo first, then in the owner's org-wide `.github` repo, which applies to every
repo in the org that has no templates of its own:

```bash
OWNER=portolan-sdi REPO=portolan-spec
gh api repos/$OWNER/$REPO/contents/.github/ISSUE_TEMPLATE --jq '.[].name'   # repo
gh api repos/$OWNER/.github/contents/.github/ISSUE_TEMPLATE --jq '.[].name' # org default
gh api repos/$OWNER/$REPO/contents/.github/ISSUE_TEMPLATE.md --jq .content | base64 -d  # legacy single template
```

A 404 means none at that level; try the next. Also read:

- `config.yml` in the template folder. `blank_issues_enabled: false` means every issue must
  use a form, and `contact_links` may send questions elsewhere (a forum or mailing list)
  rather than to issues.
- `CONTRIBUTING.md` (repo root, `.github/` or `docs/`, or the org `.github` repo). It may
  require a discussion first, an MRE, a version string, or a search for duplicates.

If there are no templates anywhere, write a normal issue, and still read CONTRIBUTING.md.

## 2. Pick the template and read it in full

```bash
gh api repos/$OWNER/.github/contents/.github/ISSUE_TEMPLATE/feature_request.yml --jq .content | base64 -d
```

Choose by what the issue is: bug, feature or enhancement, documentation, task. Note for an
issue form (`.yml`):

- every field marked `validations: required: true`;
- each field's `attributes.label`, which becomes the heading;
- dropdown fields, whose answer must be one of the listed `options`, copied exactly;
- the form's own `labels:`, which the web UI applies and `gh` does not;
- any repo norms the form links to (priority rubrics, label sets).

## 3. Write the body the way the form renders it

The web UI turns a form into markdown with each field's label as a `###` heading. Write the
same thing when filing with `gh`:

```markdown
### Use case

...

### Priority

P2: Planned. A workaround exists, ...
```

- One `###` heading per field, using the label text exactly, in the form's order.
- Fill every required field with real content. Optional fields may be left out, but use them
  when they help.
- Paste a dropdown answer verbatim from its options.
- For a markdown template (`.md`), keep its headings and replace its placeholder text. Do
  not leave instructions or HTML comments in.
- Real evidence where the form asks for it (commands, output, URLs). Never invent a command
  or output you did not run.

## 4. Apply the form's labels

`gh` skips the form, so pass its labels yourself, along with any the repo's norms require:

```bash
gh issue create -R $OWNER/$REPO --title "..." --body-file body.md --label enhancement
```

Only use labels that exist in the repo (`gh label list -R $OWNER/$REPO`). Some orgs remove
unapproved labels automatically.

Setting labels needs triage permission. Check it first:

```bash
gh api repos/$OWNER/$REPO --jq .permissions.triage
```

If it is `false`, `gh` cannot apply the label, at creation or by edit, but the web form
applies its own labels to anyone. So when the repo requires a type label and Carl has no
triage rights, give him the form's URL
(`https://github.com/$OWNER/$REPO/issues/new?template=<file>.yml`) and the text for each
field, and let him file it in the browser. For an issue already filed, rewrite the body and
ask a maintainer to add the label, or refile through the form and close the old one.

## 5. File, then check for a bot

After filing, check the issue a few minutes later for a governance bot comment or a `needs-rewrite` label, and fix
the body if one appears.

## Editing an issue that was filed without the template

Do the same checks, then rewrite the body into the form's headings, keeping the original
content. Draft it, get Carl's OK, then:

```bash
gh issue edit NUMBER -R $OWNER/$REPO --body-file body.md --add-label enhancement
```
