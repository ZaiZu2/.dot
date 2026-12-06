---
type: reference
title: Feature development flow
description: >-
    My flow for building software with agents: `/blueprint` for a functionality that grows over many features, `/spec`,
    `/scope` and `/feature` for each feature, and `/implement` building each brief on Sonnet, with the artifacts and ids
    each stage hands down.
tags: [claude-code, skills, workflow, blueprint, spec, feature]
status: stable
generated: { by: claude-code/claude-opus-5-5, at: 2026-12-06T17:30:00Z }
sources:
    - id: skills
      resource: ~/.dot/files/dotfiles/.claude/skills/
      title: blueprint, spec, scope, feature, implement skills, spec/brief.md and blueprint/layout.md
      author: human:jakub
    - id: conversation
      resource: Conversation of 2026-12-06 designing the blueprint level
      author: human:jakub
---

# Feature development flow

A map to orient by. Exact steps and rules are in each skill's `SKILL.md`[^skills]; ids and paths in `spec/brief.md`
(`Ids and paths`). Where the artifacts live and what is committed: [Knowledge base rules](knowledge-base.md).

## Levels

| Level                              | Skill        | Mode                                  | Artifact                                                    |
| ---------------------------------- | ------------ | ------------------------------------- | ----------------------------------------------------------- |
| Functionality (grows over time)    | `/blueprint` | `[hitl]`, Opus, rerun as it changes   | `context/blueprints/B<n>-<slug>/blueprint.md`, `history.md` |
| Feature (planned once, then built) | `/spec`      | `[hitl]`, session model               | `<feature dir>/spec.md`                                     |
|                                    | `/scope`     | `[hitl]`, Sonnet                      | part files, `Parts` section, worktrees                      |
|                                    | `/feature`   | `[auto]`, forked `commit-agent`, Opus | commits, PRs, `review.md`, `decisions.md`                   |
| Part                               | `/implement` | `[auto]`, Sonnet                      | code changes only                                           |

`/blueprint`, `/spec`, `/scope` and `/feature` are user-invoked only: never start one or reproduce its side effects;
tell me to run it. A feature with no blueprint skips the first level.

## How the levels connect

- **Down**: the blueprint pins requirements (`R`), contracts (`C`) and a feature map (`F` entries: intent, covers,
  depends on, must honour, open for spec). `/spec` takes an entry's settled points as `found` and interviews only on
  what is open. The part file is the only brief `/implement` gets; it drives the decisions, which is why `/implement`
  runs on Sonnet. `/feature` always hands parts to Sonnet subagents.
- **Up**: `/spec` never edits the blueprint; a decision that would change it is recorded as a `Blueprint change` in
  the spec. The next `/blueprint` run reconciles: status from specs, commits and PRs, merged features into `history.md`,
  drift and flagged changes into questions.
- Every artifact links upward with a `Parents` line; ids never change or get reused (`B1`, `F3`, part `F3/01`,
  blueprint items `B1.R3`).

## Blueprint modes

- **First run**: interview from goals to architecture to the feature split.
- **Rerun**: reconcile first, then interview on what changed.
- **Retrospective**: for work built without this flow; reconstruct from code, PRs and an Epic's children, mark points
  found / inferred / gap, confirm the inferred ones with me, and link existing standalone features where they are.

## History is kept

- Feature entries are never removed: `dropped`, `superseded by F<n>` or `reverted`, with the reason.
- A rewrite of a built feature is a new feature that supersedes the old one; the old directory stays intact.
- Requirements, contracts and decisions are marked `(revised)` or `(dropped)`, never deleted.
- `history.md` records only changes to the built system (merged, superseded, reverted), dated by the merge.

## Jira

Optional, alongside the ids: the blueprint maps to an Epic (lasting copy on a Confluence page linked from it), a
feature to a Story or Task, a part to a Sub-task through `/scope`. `/blueprint` only reads Jira and records keys; it
ends with ready-made `/ticket` and `/confluence` requests (create issues, update the page, history entries as Epic
comments) for me to run.

[^skills]: `~/.dot/files/dotfiles/.claude/skills/`
