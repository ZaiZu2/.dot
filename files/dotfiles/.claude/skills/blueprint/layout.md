# Blueprint layout

The layout of a blueprint's two files, written only by `blueprint`. `spec` reads `blueprint.md` for a feature in its
map; nothing else writes either file.

A blueprint is the directory `<main checkout>/context/blueprints/B<n>-<slug>/`, holding `blueprint.md`, `history.md`
and the directories of its nested features under `features/`. Ids and paths follow `${CLAUDE_SKILL_DIR}/../spec/brief.md`
(`Ids`).

## Rules for both files

- Nothing is deleted. A changed item is marked `(revised)` with the decision behind it, a dropped one `(dropped)` with
  its reason; numbers (`R`, `C`, `D`, `Q`, `F`) are never reused.
- Reference code with `path:line`, naming the repository when the blueprint spans several.
- Items of a blueprint are named with its id outside it: `B1.R3`, `B1.C2`, `B1.D7`.
- Links inside the blueprint directory are relative, so they survive a move of the checkout.

## blueprint.md

The current state: what `spec` reads. Keep it short enough to read in one go; history goes to `history.md`.

```markdown
# B<n>: <name>

- **Jira**: [<KEY>](https://absa.atlassian.net/browse/<KEY>) (<issue type>)
- **Confluence**: <page URL>
- **Repositories**: `<name>`: `<absolute path of the main checkout>`, ...

<Jira and Confluence only when they exist. One repository per entry; the first holds the blueprint.>

## Summary

<2-3 sentences: what the functionality does and why it exists.>

## Goals

- ...

## Requirements

- **R1** <behavior or quality the functionality must have>. Validation: <observable result>. (D<n>)
- **R2** (revised) ... (D<n>)
- **R3** (dropped) ...: <reason> (D<n>)

## Architecture

<Components and their responsibilities, data flow, where each component lives (`path:line`), patterns to follow.>

## Contracts

- **C1** <producer> → <consumer>: <interface, schema or file format, precise enough to implement against>. (D<n>)

## Features

### F<n>: <name>

- **Status**: idea | specced | scoped | in progress | merged | built | dropped | superseded by F<n> | reverted
- **Jira**: [<KEY>](https://absa.atlassian.net/browse/<KEY>)
- **Intent**: <what it adds, in one or two sentences>
- **Covers**: R<n>, ...
- **Depends on**: F<n> (C<n>), ... or `none`
- **Must honour**: C<n>, R<n>, ...
- **Open for spec**: <what the blueprint leaves to the feature's spec interview>
- **Supersedes**: F<n>
- **Spec**: [spec](features/F<n>-<slug>/spec.md)
- **Code**: <paths and PRs; for a `built` feature, which has no spec>
- **Reason**: <for dropped, superseded or reverted: why, with the decision>

<One entry per feature, in id order, never removed. Leave out lines that don't apply. A linked standalone feature
points to its own directory (`../../features/F<n>-<slug>/spec.md`).>

## Decisions

- **D1** [decided | found | risk] <point>: <reason or evidence>

<Numbered in order of resolution, across runs. `found` is settled by the code, `risk` an accepted risk.>

## Open questions

- **Q1** <question>, raised in <date>
```

## history.md

What happened to the functionality as built, newest first. An entry is added only when the built system changes: a
feature merged, superseded by a merged rewrite, or reverted. It is dated by the merge, not by the run that records it.

```markdown
# B<n>: <name> history

## <YYYY-MM-DD>

- **Merged** F<n>: <name> (<KEY>): <what it added>. PRs: <URLs>. Meets: R<n>, ... Departs from its entry: <how, or
  `nothing`>.
- **Superseded** F<n> by F<m>: <what changed and why> (D<n>).
- **Reverted** F<n>: <why> (D<n>). PR: <URL>.
```
