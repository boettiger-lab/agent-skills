---
name: repo-peers
description: >
  How Carl's Claude sessions (peers) divide work: each runs in one repo, is usually named for
  it, and changes only that repo. Use BEFORE editing, committing, opening a PR, merging,
  applying manifests or restarting anything outside your session's working repo; when a
  task seems to need a change in another repo or a shared service (an LLM proxy, an MCP
  server, a shared library, cluster infrastructure); and when deciding whether to message a
  peer session or file an issue.
metadata:
  author: boettiger-lab
  version: "1.0"
---

# Peer sessions and repo boundaries

Carl runs several Claude sessions at once, called peers. Each peer runs in one GitHub repo
checkout and works only inside that repo. A peer is usually named for its repo: the session
in `open-llm-proxy/` is `open-llm-proxy`, the one in `wyoming/` is `wyoming`. Names are set
by hand, so one can be stale or wrong, but the repo a peer runs in is what it owns.

## Your boundary is your working repo

Change only the repo your session started in. Edits, commits, branches, PRs, merges,
issue triage, `kubectl apply`, rollouts and restarts for that repo's own deployment are
yours. Everything else belongs to the peer that runs in that repo, even when you have
the clone on disk, the GitHub rights and the cluster access to do it yourself.

This holds most strongly for shared infrastructure that many apps use, such as an LLM
proxy, an MCP server or a shared library. A change there reaches every app that depends on
it, and only its owner knows what else relies on it. An app peer never edits that config,
never merges there, and never restarts that service.

When your task needs a change on the other side of the line:

1. Do your own repo's part.
2. Say exactly what the other repo needs and why, as a request: the outcome you need, not a
   patch you have already written.
3. Send it to the owning peer, or file an issue there (see below).
4. Tell Carl what you sent and to whom.

If you have already crossed the line, stop. Tell Carl what you changed, then ask the owning
peer to review it or revert it. Do not fix it yourself in the other repo.

## Cross-repo peers

A few repos are set up to work across repos on purpose. `glen-ops` is one: its own
`AGENTS.md` says what it may touch in other repos. Only a repo whose own instructions grant
that has it. Being an infrastructure-looking task does not grant it.

## Several peers in one repo

A repo can have more than one peer, each working on its own task in its own git worktree.
Do not build on another peer's branch or uncommitted work, and do not commit in a
checkout that holds someone else's changes. Start your own worktree from fresh
`origin/main`. Before you merge or deploy something in your repo that another peer may be
working on, check with it.

## Peer message or issue

Use a **peer message** (`ListAgents`, then `SendMessage` to the peer named for the repo)
for coordination, a quick question, or a small request that the owner can act on now.

File an **issue** in the owning repo when:

- the change is significant and a durable record is worth having: a decision, a policy
  change, a new tier or service, anything a later reader will want to find;
- no peer is running in that repo; or
- the work will outlast this session.

You can do both: file the issue, then message the peer with its link.

Before filing, read the repo's issue templates (the `external-issue-templates` skill). For
GLEN repos, the `glen-ecosystem` skill says which repo a problem belongs to.

## Finding the right peer

`ListAgents` lists the running peers. Pick the one named for the repo that owns the change.
If none matches, do not guess from a topic-style name or send to the nearest-sounding
session. File an issue, or ask Carl which session owns the repo.

## Use what Carl names

When Carl names something that exists ("the DSE tier", "the staging bucket"), use that thing
as it is. Do not make a variant of it in another repo so that it fits your task better, and
do not ask about readings its name already rules out.
