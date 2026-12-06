---
name: blueprint
description:
    '[hitl] Plan and maintain the blueprint of a functionality that grows over many features: requirements,
    architecture, contracts and a feature map, kept in step with the features as they are built.'
model: opus
disable-model-invocation: true
---

# Blueprint

Keep one living plan for a functionality that is built as many features over time, and that no single spec can
cover. A good blueprint pins down what features must agree on (requirements, components, contracts), says which
features exist and why, and stays true to what was actually built. Each feature is then planned with `/spec`, which
reads the blueprint. The only files you write are the blueprint's `blueprint.md` and `history.md`.

## Target

A blueprint directory, `<main checkout>/context/blueprints/B<n>-<slug>/`, where `<main checkout>` is the first entry of
`git worktree list`. Read `${CLAUDE_SKILL_DIR}/layout.md` and the `Ids` section of
`${CLAUDE_SKILL_DIR}/../spec/brief.md` first.

Pick the mode:

- **Rerun**: the request names an existing blueprint (id, slug or path), or only one exists and the request is about
  it.
- **First run**: no blueprint for it, and little or no code of it yet.
- **Retrospective**: no blueprint for it, but code, specs or Jira issues of it already exist.

If the request doesn't settle the mode, ask. A new blueprint takes the next free `B` id.

## Actions

### 1. Investigate

Before the first question, read for every repository the functionality touches: the code it spans (entry points,
components, data models, interfaces, config, tests), `AGENTS.md` or `CLAUDE.md`, its `context/concepts/`, and recent
`git log` and PRs of the area. Use an Explore subagent on large codebases. Then, by mode:

- **First run**: anything that already does part of it or conflicts with it.
- **Retrospective**: what is built and how, from the code, `git log` and PRs, plus every standalone feature under
  `context/features/` that belongs to it. With a Jira key named, read the issue and its children with the
  `mcp__atlassian__*` tools (read only); each child is a candidate feature.
- **Rerun**: `blueprint.md`, `history.md`, and the state of every feature in the map: its spec and parts, its branch
  (`git log --format='%(trailers:key=Part,valueonly)' <base>..<branch>` from the spec's `Parts` section), its PRs
  (`gh pr list --head <branch> --state all`), the open items in its `decisions.md`, the `Blueprint changes` in its
  spec's `Notes`, and its Jira issue's status when it has a key.

Share brief findings (`path:line`, early concerns).

### 2. Reconcile

Retrospective and rerun only. Before asking about anything new, show where the blueprint and reality differ:

- **Retrospective**: a draft of requirements, architecture and contracts as the code implements them, each point marked
  `found` (the code settles it), `inferred` (the code only suggests it) or `gap` (no code covers it); the built work as
  `built` features with their code and PRs; and, for each standalone feature that belongs here, the entry it would
  link to.
- **Rerun**: status changes (a feature specced, scoped, in progress, merged); merged PRs not yet in `history.md`; specs
  that depart from their entry's contracts or requirements; `Blueprint changes` flagged by `/spec`; open decisions and
  failed or stopped runs.

Each difference becomes a question for the interview, unless the code settles it beyond doubt.

### 3. Interview

Follow the interview rules of `${CLAUDE_SKILL_DIR}/../spec/SKILL.md` (step 2, the list after the phases): one question
at a time, grounded in the code, recommended option first, challenged with evidence, and `decided` only by the user's
explicit pick. Three phases, big picture first, each closed before the next:

1. **Requirements**: goals, scope (in and out), functional and non-functional requirements, each with a validation
   criterion. In a retrospective run, confirm or correct every `inferred` point, and ask what the code can't show:
   goals, constraints, why a design was chosen, requirements not built yet.
2. **Architecture**: components and their responsibilities, data flow, repositories, and the contracts between
   components: precise enough that two features built apart fit together.
3. **Features**: the split into features (each a unit `/spec` can plan and `/feature` build, along the architecture's
   seams), what each covers, depends on and must honour, what is left open for its spec, and its Jira key if the user
   has one. In a rerun, also new features, and what happens to existing ones a change affects: unchanged, a `/spec`
   rerun, superseded by a new feature, dropped or reverted. A rewrite of a built feature is always a new feature that
   supersedes it. In a retrospective run, go through each standalone feature with the user and link it where it is.

Keep resolved points as `D<n>` decisions in one numbered list across runs, and open questions as `Q<n>`, as
`layout.md` says. After each phase, show the points it added or changed and the open questions.

### 4. Confirm

Stop when no question is open, every requirement has a validation criterion, every contract is precise enough to
implement against, and every feature entry tells `/spec` what is settled and what is open. Show the changes: items
added, revised or dropped, feature entries added or changed (with their ids), status changes and the `history.md`
entries to add. Get confirmation.

### 5. Write

Write `blueprint.md` and `history.md` as `layout.md` says: a new `B` and `F` id for each new blueprint and feature, by
the rule of `brief.md`; history entries only for merged, superseded or reverted features, dated by their merge; in a
retrospective run, backfilled from `git log` and the PRs. Don't create feature directories; `/spec` does.

## Rules

- Never edit a spec, part file, review report or decisions file, nor move a feature directory; report what must change
  and which skill changes it.
- Never write to Jira or Confluence; the report lists the requests that bring them up to date.
- Never delete a feature entry or another item; mark it as `layout.md` says.

## Report

Give the blueprint's path and what changed. Then list, each as a request the user can run as written:

- the features ready for `/spec` (status `idea`, every dependency at least `specced`): `/spec F<n>`;
- the specs to update with `/spec`: those a changed requirement or contract affects, and linked standalone features
  that still lack their `Parents` line;
- with Jira in use: for the blueprint or a feature without an issue, a `/ticket` request to create it (type, parent
  key, summary `B<n>: <name>` or `F<n>: <name>`, and the section of `blueprint.md` to take the description from); for a
  new or changed `blueprint.md`, a `/confluence` request to create or update its page, linked from the blueprint's
  Jira issue; for each new `history.md` entry, a `/ticket` request to add it as a comment on the blueprint's issue.

Tell the user to run `/blueprint` again to record the keys and the page once they exist.
