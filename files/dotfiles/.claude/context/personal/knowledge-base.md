---
type: feedback
title: Knowledge base rules
description: >-
    My rules for where agent knowledge and planning artifacts live: the personal, mounted and project OKF bundles, a
    project's harness-neutral `context/` directory, what is committed, and Jira as the lasting record at work.
tags: [okf, context, knowledge-base, workflow, jira]
status: stable
generated: { by: claude-code/claude-opus-5-5, at: 2026-12-06T16:30:00Z }
sources:
    - id: conversation
      resource: Conversation of 2026-12-06 on the feature development flow
      author: human:jakub
    - id: git-ignore
      resource: ~/.dot/files/dotfiles/.config/git/ignore
      author: human:jakub
---

# Knowledge base rules

## Two kinds of content

- **Knowledge**: lasting facts a later session acts on (preferences, project facts, designs). Stored as OKF concepts,
  written through the `remember` skill, never in Claude Code's `memory/` directory.
- **Planning artifacts**: the working files of the feature flow (blueprints, specs, part files, review reports,
  decisions). They exist to hand work between skills and to resume runs, not to be kept.

## Where each lives

| What               | Path                                                                            | Committed            |
| ------------------ | ------------------------------------------------------------------------------- | -------------------- |
| Personal knowledge | `~/.claude/context/personal/` (tracked in the dot repo)                         | yes, in the dot repo |
| Mounted knowledge  | `~/.claude/context/<prefix>/`, a symlink to another repo's `context/concepts/` | in that repo         |
| Project knowledge  | `<repo>/context/concepts/`                                                      | yes                  |
| Blueprints         | `<main checkout>/context/blueprints/`                                           | no                   |
| Features           | `<main checkout>/context/features/`, or nested in their blueprint               | no                   |

- A project's agent context lives in `<repo>/context/`, not under `.claude/`: nothing in it is tied to one harness. Its
  instructions are in `AGENTS.md`, which imports `@context/concepts/index.md`.
- `context/blueprints/` and `context/features/` are ignored in every repo by the global git ignore
  (`~/.config/git/ignore`, tracked in the dot repo)[^git-ignore]; `context/concepts/` is never ignored.
- Planning artifacts are written in the main checkout (first entry of `git worktree list`), never in a worktree.
- A project whose bundle is still in the legacy `.claude/context/` keeps it there until I say otherwise.

## Lasting record

Planning artifacts are disposable. What must outlive a checkout goes to the ticketing system[^conversation]:

- At work, Jira (and Confluence) is the lasting record. Agents write to it only through the `ticket`, `confluence` and
  `scope` skills.
- In personal repos the local files are the only copy, and they live as long as the checkout.
- A fact worth keeping beyond the work item is a concept in `context/concepts/`, not a planning artifact.

[^conversation]: Conversation of 2026-12-06 on the feature development flow

[^git-ignore]: `~/.dot/files/dotfiles/.config/git/ignore`
