# agent-skills

Context and knowledge our agents need to succeed.

[Agent skills](https://agentskills.io/home)

## Install the rules globally; keep the knowledge with its repo

A skill's `description` is loaded into **every session in every repo** so the
model can decide whether to trigger it. That is a standing cost, and a standing
chance of firing when it is not wanted. So the default is not "clone
everything" — it is:

**Globally, in `~/.claude/skills/` — rule-shaped skills only.** Things that must
hold everywhere, that no single repo would own, and that go stale slowly:

| Skill | Why global |
|-------|------------|
| `disclose-tool-use` | Authorship policy: Claude is a tool, never credited; disclose in `DISCLOSURE.md`. Applies to every repo. |
| `external-issue-templates` | Check a repo's issue templates before filing there. Applies to every repo. |
| `stacked-pr-squash-merge` | Merging stacked or dependent PRs without losing commits. |
| `python-env` | Which interpreter and venv to use; never the system Python. |
| `pod-resources` | Real CPUs, memory and fast disk in the Jupyter pod; `nproc` lies. |
| `jupyter-preview-links` | Links and text Carl's tmux-in-Jupyter terminal can use. |
| `repo-peers` | Each Claude session works only in its own repo; other repos' changes go to their peer or an issue. |
| `cirrus-armada` | Batch jobs on the lab's cirrus Armada queue, and telling cirrus from NRP. Install it wherever jobs are submitted: the lab Jupyter pod and the cirrus host. |

`cirrus-armada` is about using a shared service, so the agents that need it work in other
repos (the ones submitting jobs), not in boettiger-lab/k8s. It stays thin: the facts live in
the cluster's published docs, which it links, and it keeps only what an agent needs on top.

`pod-resources` and `jupyter-preview-links` describe the lab Jupyter pod (JuiceFS home,
tmux terminal behind the hub proxy). On a laptop or the cirrus host itself, leave them out.

Where you write for Carl, also install `writing-voice`, `reproducible-reports` and
`html-figures`.

**Per repo, in `<repo>/.claude/skills/` — everything else.** Domain knowledge
belongs beside the code it describes, where it is version-matched, reviewed in
the same PR as the change it documents, and only loaded when someone is working
in that repo:

```bash
mkdir -p .claude/skills
cp -r /path/to/agent-skills/nrp-s3 .claude/skills/
git add .claude/skills && git commit -m "Add nrp-s3 skill to the repo"
```

The path matters: **`.claude/skills/<name>/SKILL.md`**. A bare `skills/` at the
repo root is not a discovery location — skills there are never indexed and
never load, however good they are.

This repo stays the library those copies come from, and the place to send a fix
that is not repo-specific.

### Why not just clone it all

We ran a full week of work on `boettiger-lab/datasets` — CLI changes, k8s
workflow generators, Armada, GDAL, DuckDB, H3 — with none of the domain skills
installed, and did not miss them: `AGENTS.md`, `docs/` and the issue threads
carried it, and carried it *current*, while the `cng-datasets` skill here (since deleted) had
drifted five months behind the CLI. Knowledge duplicated away from the code
goes stale in exactly the way the code does not.

### Setup

```bash
mkdir -p ~/.claude/skills
git clone https://github.com/boettiger-lab/agent-skills /tmp/agent-skills
for s in disclose-tool-use external-issue-templates stacked-pr-squash-merge \
         python-env pod-resources jupyter-preview-links repo-peers; do
  cp -r /tmp/agent-skills/$s ~/.claude/skills/
done
```

Clone the whole thing into `~/.claude/skills` only if you genuinely want every
skill live in every session. Note `git clone` refuses a non-empty target, so on
a machine that already has skills, move them aside first rather than deleting
them — and open a PR here for any worth keeping.

An old full clone is worse than none: skills deleted here keep loading there. A March
2026 clone on the cirrus host still carried `cng-datasets`, whose bare `kubectl apply`
for NRP would have run against cirrus, the only cluster kubectl reaches on that host.

### These skills are not the whole configuration

A skill loads **on demand**, when its description matches. That is right for
knowledge and wrong for standing rules, which must be in force before anything
triggers them. Two files carry those, and neither lives here:

- `~/.claude/CLAUDE.md` — injected into every session unconditionally.
- `~/.claude/settings.json` — mechanical enforcement (`includeCoAuthoredBy`),
  plus the environment description and soft-deny list.

The attribution policy is deliberately carried in all three: always-on prose, a
triggered skill, and a setting. Cloning this repo alone does not move it. Do
not copy `~/.claude/.credentials.json` between machines — re-authenticate.

### When working with devcontainers

symlink the skills dir, e.g.

```bash
{
  // ... your existing devcontainer config ...

  "mounts": [
    "source=${localEnv:HOME}${localEnv:USERPROFILE}/.claude/skills,target=/home/vscode/.claude/skills,type=bind,consistency=cached"
  ]
}
```

## The library

Install globally (see the table above):
`disclose-tool-use`, `external-issue-templates`, `stacked-pr-squash-merge`, `python-env`,
`pod-resources`, `jupyter-preview-links`, `repo-peers`; `cirrus-armada` where jobs are
submitted to cirrus.

Carl's writing and figure conventions, install globally where you write for him:

| Skill | For |
|-------|-----|
| `writing-voice` | Titles, headings, labels and prose in Carl's voice |
| `reproducible-reports` | Reports as pandoc + LaTeX PDF from markdown, scripts in the repo |
| `html-figures` | Conceptual figures authored in HTML/CSS and rendered to PNG and PDF |

Domain knowledge, copy into the repo it serves:

| Skill | Belongs with |
|-------|--------------|
| `nrp-kubernetes` | any repo running jobs or deployments on Nautilus (not cirrus: that is `cirrus-armada`); the lab's practice layered on NRP's official skills (below) |
| `nrp-s3` | any repo reading or writing NRP Ceph S3 |
| `stac-navigation` | `geo-workflows`, `geo-query` |
| `glen-ecosystem` | any GLEN app repo, `glen-ops`, and the GLEN library and backend repos: which repo owns a problem and where to file it |
| `jupyterhub-user-config` | `k8s`, `nautilus` and the rocker images: per-user hub settings such as git identity |
| `github-rulesets` | wherever branch protection is applied |

Data pipelines (`datasets`, `geo-workflows`) and the app fleet (`glen-ops`) document
themselves in their own `AGENTS.md` and `.claude/skills/`; this library does not duplicate them.
`glen-ecosystem` is only the map between those repos and the routing of issues; the detail stays
in each repo.

Skills that live in the repo they describe:

| Skill | Repo |
|-------|------|
| `app-auth-patterns` | `SchmidtDSE/glen-template` |
| `github-app-auth` | `boettiger-lab/gh-agent-auth` |

## NRP's official skills

NRP maintains its own `nrp` and `kubernetes` skills in
[nrp-nautilus/sdsc-marketplace](https://github.com/nrp-nautilus/sdsc-marketplace). Install
them as plain skill folders, which Claude Code and OpenCode both read:

```bash
git clone https://github.com/nrp-nautilus/sdsc-marketplace.git ~/.local/share/sdsc-marketplace
for s in ~/.local/share/sdsc-marketplace/plugins/nrp-nautilus/skills/*/; do
  ln -s "$s" ~/.claude/skills/"$(basename "$s")"
done
```

`nrp-kubernetes` records only what is specific to the lab, including the three places where
NRP's skill wording does not describe the practice NRP's admins agreed with us.

## Adding a skill

A skill earns its place by recording something specific to our work that an agent would not
find in a tool's own documentation: our cluster practice, our repos and settings, Carl's
conventions, or a mistake agents keep making with our setup. Generic usage of DuckDB, GDAL,
GitHub or any other tool does not belong here.

Every skill is a directory with a `SKILL.md` whose YAML frontmatter carries at
least `name` and `description`. **Without frontmatter a skill cannot be indexed
and will never load** — two skills here had shipped that way. Write the
description as the conditions that should trigger it, not as a summary of the
contents.
