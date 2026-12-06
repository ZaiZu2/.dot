# Brief layout

The layout of a work brief: a spec file written by `spec`, and a part file written by `scope`. A brief must stand
alone for an implementer (the user, a fresh session or a subagent) who has no other context.

- Include only what was decided or found, and omit empty sections.
- Keep requirements concrete, and reference code with `path:line`.
- The `Base repositories` and `Parts` sections are for a spec file. `Parts` is added by `scope` and read by `feature`.
- When the spec spans several repositories, name the repository with every file reference and every change.
- `Verification` is required, and every requirement is covered by at least one entry. An entry names the check and its
  expected result, concrete enough to pass or fail without judgment. A check the user does by hand is marked
  `(manual)`; `feature` runs the other entries and leaves those to the user.

## Ids and paths

All planning artifacts live in the main checkout (the first entry of `git worktree list`), never in a worktree:

- A blueprint is `context/blueprints/B<n>-<slug>/`, written by `blueprint`.
- A feature directory is `context/blueprints/B<n>-<slug>/features/F<n>-<slug>/` for a feature in a blueprint's map,
  and `context/features/F<n>-<slug>/` for a standalone one. It holds the spec file `spec.md`, its part files, and
  `review.md` and `decisions.md` from `feature`.
- `B<n>` and `F<n>` are counted per repository, `F` across every blueprint and standalone feature. The next id is one
  more than the highest in use: in the directory names under `context/blueprints/` and `context/features/`, and in the
  `### F<n>:` entries of every `blueprint.md` (an entry may have no directory yet). An id is never reused or changed,
  also when its feature is dropped, superseded or reverted.
- `<slug>` is one to three kebab-case words, unique in the repository.
- A feature directory from before ids (no `F<n>-` prefix) keeps its name; its id, once it has one, is in its title.

A part file is `<feature dir>/<no>_<name>.md`: `<no>` a two-digit number counted across the whole spec in the order
the parts can be built, `<name>` one or two kebab-case words. Its id is `F<n>/<no>` (`<feature>/<no>`, the directory's
name, for a feature without an id), and its title `# F<n>/<no>: <what it covers>`. It names its repository in
`Summary`, and the parts it comes after go under `Notes`.

Every brief starts with a `Parents` line under its title, linking upward with paths relative to the file: a spec to its
blueprint entry (`../../blueprint.md#f<n>-<slug>`), a part file to its spec and, in a blueprint, to the blueprint. A
standalone feature linked from a blueprint links the same way
(`../../blueprints/B<n>-<slug>/blueprint.md#f<n>-<slug>`); one in no blueprint has none. A spec's title is
`# F<n>: <feature name>`.

A spec in a blueprint records in `Notes`, under `Blueprint changes`, every decision that would change a blueprint
requirement, contract or feature boundary, for the next `blueprint` run; `spec` never edits the blueprint.

## Layout

```markdown
# F<n>: <Feature name>

- **Parents**: [B<n>: <blueprint name>, F<n>](../../blueprint.md#f<n>-<slug>)

<Only in a blueprint. A part file links its spec instead: `[F<n>: <feature name>](spec.md)`, plus the blueprint.>

## Summary

<2-3 sentences: what changes and why.>

## Context

<How the affected area works today, with file references. Patterns and constraints to follow.>

## Scope

- **In**: ...
- **Out**: ...

## Requirements

1. ...

## Edge Cases

- <case> → <expected behavior>

## Implementation

- **Approach**: ...
- **Changes**: `path/to/file` → what changes
- **Rejected alternatives**: <option> → why

## Verification

- <command or check> → <expected result> (requirements <n>, ...)

## Notes

<Accepted risks, dependencies on other work. In a blueprint, `Blueprint changes`: each decision that changes a
blueprint item, naming the item (`B<n>.C<n>`).>

## Base repositories

<The starting points `scope` distributes the work from; its `Parts` blocks hold the final values.>

- `<name>`: `<absolute path of the main checkout>`, base `<branch the PR targets>`, test suite `<command>` or `none`
  - Known failure on the base: `<test id>`: <cause, with the commit that introduced it>

<One line per repository, in the order its PRs must merge. The first is where the spec lives.>

- **Parallel**: <which changes can be built at the same time, or `all`>
- **Sequential**: <change> after <change>: <the code it needs>, or `none`

- **Jira**: [<KEY>](https://absa.atlassian.net/browse/<KEY>) (<issue type>), <implement under it | update it | extend
  it>

<Only when the feature has a Jira issue: the key of its blueprint entry, or one the user names.>

## Parts

- **Jira**: [<KEY>](https://absa.atlassian.net/browse/<KEY>)

<Only when `scope` wrote Jira issues: the parent issue.>

### <repository>

<One block per repository, in the order of `Base repositories`. Every value is final: `feature` uses it as written.>

- **Checkout**: `<absolute path of the main checkout>`
- **Base**: `<branch the PR targets>`
- **Branch**: `<slug>`, or `<PARENT-KEY>-<slug>` with a Jira parent (`<slug>`: the short 2-3-word kebab-case description
  `scope` picked, not the spec's file name)
- **Worktree**: `<checkout>/<branch>` (created by `scope`; the `feature` session runs in it)
- **Test suite**: `<command>`, or `none` (its parts' `Verification` stands in)
- **Parts**, in dependency order:
  1. `F<n>/<no>`: `<absolute path of the part file>`: <what it covers> <`(after F<n>/<no>, ...)` when it
     needs the code of other parts, of any repository> <`(files: <paths>)`, the files it changes>
     <`(Jira: [<KEY>](https://absa.atlassian.net/browse/<KEY>))`, the issue that covers it>
```
