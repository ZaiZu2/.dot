# Claude Code Skills

Custom skills for Claude Code. A skill is a directory with a `SKILL.md`; its instructions drive Claude's built-in tools,
CLIs already on the machine (`gh`, `zk`, `git`) and tools from [MCP servers](#mcp-servers).

To reach an external system, use an MCP server: it brings the client and the authentication, and the skill keeps only
the conventions.

## Available Skills

| Skill         | Purpose                                                            | Mode     | Invoked by | Uses                   |
| ------------- | ------------------------------------------------------------------ | -------- | ---------- | ---------------------- |
| `/doc`        | Docstrings for files or code objects, matching the project's style | `[auto]` | model      | -                      |
| `/mkdoc`      | Markdown documentation for a part of a project                     | `[auto]` | model      | -                      |
| `/note`       | Zettelkasten note from the conversation                            | `[auto]` | user       | `zk`                   |
| `/remember`   | Knowledge as an OKF concept in one of my context bundles           | `[hitl]` | model      | -                      |
| `/commit`     | Commit staged or named changes with a Conventional Commits message | `[auto]` | model      | `git`                  |
| `/pr`         | Create or update the GitHub or Azure DevOps PR for the branch      | `[auto]` | model      | `gh`, `azure-devops`   |
| `/review`     | Review a PR, commits or changes, with a markdown report            | `[auto]` | model      | `gh`                   |
| `/copilot-review` | `/review` run by Copilot CLI on a non-Claude model, `/review` as fallback | `[auto]` | model | `copilot`, `gh` |
| `/copilot-run` | A task or skill run by Copilot CLI read-only in the background, results through a file interface | `[auto]` | model | `copilot` |
| `/test`       | Unit tests for files, code objects or changes                      | `[auto]` | model      | -                      |
| `/implement`  | Implement a ticket, spec or described change                       | `[auto]` | model      | `atlassian` MCP server |
| `/blueprint`  | Living plan of a functionality built as many features, rerunnable  | `[hitl]` | user       | `gh` (+ `atlassian`)   |
| `/spec`       | Interview-driven feature spec in a feature's `spec.md`             | `[hitl]` | user       | -                      |
| `/scope`      | Split a spec into part files, optionally mirrored as Jira issues   | `[hitl]` | user       | `gh` (+ `atlassian`)   |
| `/feature`    | Implement a scoped spec in each of its repositories, resumable     | `[auto]` | user       | `gh`                   |
| `/ticket`     | Create, update, search, comment on and transition Jira issues      | `[hitl]` | user       | `atlassian` MCP server |
| `/confluence` | Get, search, create and update Confluence pages                    | `[hitl]` | user       | `atlassian` MCP server |

`/blueprint`, `/spec`, `/scope` and `/feature` run in sequence, each started by the user. Their artifacts are local
working files in the main checkout's `context/`, ignored by the global git ignore; ids and paths are in
`spec/brief.md` (`Ids and paths`):

- `/blueprint` keeps the plan of a functionality that grows over many features, in
  `context/blueprints/B<n>-<slug>/blueprint.md` (requirements, architecture, contracts, a feature map with `F<n>` ids)
  and `history.md` (what was built). It runs again whenever the functionality changes, and can start from existing code
  (retrospective). It never writes Jira or Confluence; its report lists the `/ticket` and `/confluence` requests.
- `/spec` writes a feature's `spec.md`: nested in its blueprint (`.../features/F<n>-<slug>/`) for a feature in a
  blueprint's map, whose settled points it takes as found, or standalone in `context/features/F<n>-<slug>/`.
- `/scope` splits the spec into part files beside it (`<no>_<name>.md`, each a standalone brief with id `F<n>/<no>`),
  lists them in the spec's `Parts` section, then creates a worktree per repository.
- `/feature <spec>`, typed in a Claude session started in that worktree, implements it with one PR per repository,
  handing each part to an `implement` subagent on Sonnet, independent parts at the same time, and writes a review report
  per repository to `review.md` in the feature directory of its main checkout, through `copilot-review`.

Every artifact links upward with a `Parents` line. The part files carry all the context between the stages, so none
of them needs Jira: `/scope` mirrors the parts as Jira issues only on request, and `/feature` never reads Jira.
`/feature` runs forked in the `commit-agent` agent (`~/.claude/agents/commit-agent.md`).

Every commit goes through `/commit`. `settings.json` allows `git commit -m *`, and the `PreToolUse` hook
`~/.claude/hooks/commit-gate.sh` asks the user before every `git commit`, except in the `commit-agent` agent or what
`CLAUDE_ALLOW_COMMIT` allows at launch. A forked skill commits unattended by setting `agent: commit-agent`; a skill's
`allowed-tools` can't lift an `ask`. See the personal concept `caller-scoped-permission-gate.md`. A project defines its
commit scopes with a `Commit scopes` list in its `AGENTS.md` or `CLAUDE.md` (or commitlint's `scope-enum`); without one,
scopes are free-form.

See [Invocation and Mode](#invocation-and-mode) for the `Mode` and `Invoked by` columns.

## Invocation and Mode

**Mode**, the prefix of the `description`, is whether the run needs the user:

- `[auto]`: runs to completion on its own. It never asks for confirmation or clarification mid-run; it resolves
  ambiguity with a stated default, and stops only on a stop condition named under `Target`.
- `[hitl]`: only works under the user's scrutiny, for an interview or a confirmation before writing to a shared system.

**Invoked by** is who can reach it:

- `model` (the default): Claude starts it on its own when a request matches the `description`, so the description is
  model-facing. The user can also type `/<name>`.
- `user` (`disable-model-invocation: true`): only the user starts it, by typing `/<name>`. Claude never runs it
  unprompted and no other skill can reach it, so the description is human-facing: a one-line summary for someone
  browsing slash commands.

A `[hitl]` skill is `user`-invoked, since it can't run without the user, unless every write it makes waits at a
`Confirm` stop and the model should reach for it on its own (`remember`); it then stays `model`-invoked. An `[auto]`
skill is `model`-invoked when the model could usefully reach for it on its own (`review`, `pr`), and `user`-invoked when
only the user decides it should run (`note`).

## Directory Structure

```
~/.claude/skills/
├── README.md
├── delegation.md   # how a skill without context: fork runs inline or delegates to a subagent
└── blueprint/, commit/, confluence/, copilot-review/, copilot-run/, doc/, feature/, implement/, mkdoc/, note/, pr/, remember/, review/, scope/, spec/, test/, ticket/   # one SKILL.md each
```

Skills are discovered exactly one level deep (`skills/<name>/SKILL.md`); grouping them in subfolders does not work.

## Adding a Skill

To add one, create `<name>/SKILL.md` and follow [Writing SKILL.md Instructions](#writing-skillmd-instructions). In this
repo, run `dot link` afterwards so the new file is symlinked into `~/.claude/skills/`.

### Cross-file References

Skills can point Claude at other files: "Before X, read `${CLAUDE_SKILL_DIR}/file.md`". Name the trigger, keep it one
hop deep, and use resolvable paths. `@file` imports are documented for `CLAUDE.md`; don't rely on them in skills.
Copilot CLI also loads these skills but doesn't expand `${CLAUDE_SKILL_DIR}`, so a skill it runs (`review`, for
`copilot-review`) names other files by `~/.claude/skills/<name>/...` instead.

To run another skill from a step, name the tool: "Call the Skill tool with `review`", one skill per call. A bare
`/review` in prose is easily read as a label. This only works for a model-invoked skill; for a user-invoked one, write
"tell the user to run `/<name>`". A skill that needs the conventions of a user-invoked skill reads its `SKILL.md` by
path instead (`scope` reads `ticket/SKILL.md`).

A forked skill runs as a subagent, which can't ask the user anything, so a skill with a `Confirm` or `Interview` stop
must be inline (`scope`). A skill that should run either in the session or delegated also stays inline; the caller
delegates by starting a subagent told to read its `SKILL.md` (`feature` does this with `implement`).

## MCP Servers

Claude Code keeps user-scope MCP servers in `~/.claude.json`, mixed with its own state, so that file can't be tracked.
The servers are declared in `~/.claude/mcp.json` instead (tracked in the dotfiles repo, same `mcpServers` format as a
project `.mcp.json`) and registered with:

```bash
dot claude mcp          # register new or changed servers in user scope; unchanged ones are skipped
dot claude mcp <path>   # same, from the mcp.json of another repo (e.g. a work repo)
/mcp                    # inside Claude Code: sign in to servers that use OAuth
```

Servers from another repo's file are added next to the tracked ones; a server with the same name as an already
registered one is replaced by the config registered last.

Claude Code does not read `~/.claude/mcp.json` itself, so re-run `dot claude mcp` after editing it. Servers registered
by hand (`claude mcp add`) are left alone, and removing an entry from the file does not unregister it; use
`claude mcp remove <name> -s user`. Keep secrets out of the file: use OAuth or `${VAR}` expansion.

In a skill, refer to the server's tools as `mcp__<server>__*` and tell Claude what to do when they are missing (see
`ticket/SKILL.md`).

## Work Skills

To use skills from another repo (e.g. work), link them in with a prefix to keep the namespaces apart:

```bash
dot claude skills <path-to-.claude-dir> --prefix ps
```

This creates one symlink per skill, `~/.claude/skills/ps-<name>` -> `<path>/skills/<name>`; the prefix is one lowercase
word, joined to the skill name with `-`. Files added to a linked skill show up on their own, so re-run it only for new
skills. `--force` repoints a symlink that leads elsewhere; a real directory is never replaced. To unlink them again:

```bash
dot claude skills <path-to-.claude-dir> --prefix ps --clean
```

Only symlinks pointing into that repo are removed, so personal skills and other prefixes are untouched.

## Writing SKILL.md Instructions

Read this list before creating or editing a skill. Whenever a writing preference is stated while refining one, add it
here without being asked, so later skills don't repeat a mistake that was already fixed.

- **Mode prefix.** Start every `description` with `[hitl]` or `[auto]` (see
  [Invocation and Mode](#invocation-and-mode)). Quote the description, since a leading `[` is otherwise parsed by YAML
  as a list.
- **`[hitl]` is user-invoked.** Every `[hitl]` skill sets `disable-model-invocation: true`, unless every write waits at
  a `Confirm` stop and the model should start it on its own (`remember`). An `[auto]` skill sets it only when the user
  alone decides it should run (`note`).
- **`[auto]` never asks.** No "confirm before X", "ask if unsure" or "wait for approval" in an `[auto]` skill. Give each
  such point a safe default instead, and have `Report` list the assumptions made. A skill that can't work without asking
  is `[hitl]`.
- **`[hitl]` names its stops.** Say exactly where the skill asks or waits (an `Interview`, a `Confirm` step), so the
  rest runs without interruption.
- **Side effects.** An `[auto]` skill may write to a shared system without confirming only when that write is the
  request itself (`pr`), and its trigger phrases must be narrow enough that it fires on nothing else.
- **Lean descriptions.** Say what the skill does. On a model-invoked skill, add trigger phrases ("Use when the user asks
  to review a PR") only when auto-triggering needs them. On a user-invoked skill, never: nothing triggers it but its
  name. Never "Use when the user invokes /x", since invoking by name always works.
- **Fork `[auto]` skills** with `context: fork` when their input is the repo, files or arguments alone. A forked skill
  runs in a background subagent without the conversation history, so keep skills that rely on the chat (summaries,
  selected code) inline. Always fork skills that judge work (reviews), so they aren't biased by the conversation that
  produced it. Unless its target is fixed (e.g. `pr` always works on the current branch), a forked skill must require an
  explicit target in the request (PR, commits, files) and stop if none is given, since it can't see the chat or ask;
  state this under `Target`. It also can't confirm mid-run, so replace any "confirm before X" step with a safe default.
- **Delegate instead of forking** when the skill is also called from inside a subagent (`review`, called by
  `copilot-review`) or only sometimes needs a fresh agent (`doc`, `mkdoc`, `test`): leave out `context: fork` and add a
  `Where it runs` section after the purpose, which points to `~/.claude/skills/delegation.md` and states only the
  skill's condition for delegating and its model. The mechanism lives in that file, not in the skill.
- **Model choice.** Set `model` on forked skills and routine inline ones (API wrappers, note-taking): `sonnet` for
  routine work, `opus` where judgment matters (reviews). Use the aliases, which track the latest version, not pinned
  model IDs. Leave it unset on skills that need the session's model, like `spec`.
- **Supported frontmatter only.** Unknown keys such as `title` or `permissions` are ignored locally and rejected by
  claude.ai. See https://code.claude.com/docs/en/skills for the valid fields.
- **Be concise.** State each rule once, in as few words as carry it. Cut restatements, explanations of the obvious, and
  filler intros.
- **Short, plain headers.** A few straightforward words (`Interview`, `Report results`), no sentence-style titles or
  parenthetical asides. Number only the `###` steps under `Actions`; see [Structure](#structure).
- **Language rules under `Rules`.** Rules that apply to one language go in an unnumbered `### <Language>` subsection of
  `## Rules` (`### Python`), after the general rules, never in a top-level section.
- **No Capabilities sections.** They repeat the frontmatter description.
- **No personas.** Don't open with "You are a senior engineer…" or similar role-play. State the skill's purpose (what
  it's for and what a good result looks like) and give concrete rules for the behavior you want. Specific rules and a
  clear goal guide judgment better than a role label.
- **No usage-example sections or argument syntax.** Skills take a free-form request. State the default behavior and let
  the request override it ("review against `master` unless the request names other changes"), instead of documenting
  positional arguments or flags.

### Structure

Every skill uses these sections, in this order. Leave out a section that doesn't apply, but never reorder them. The
names `Target`, `Tools`, `Actions`, `Rules` and `Report` are fixed.

```markdown
---
name: <name>
description: '[hitl|auto] <what it does>. <trigger phrases, if needed>'
context: fork # see Fork
model: <sonnet | opus> # see Model choice
disable-model-invocation: true # user-invoked: every [hitl], some [auto]
---

# <Title>

<Purpose: what the skill is for and what a good result looks like, in 1-3 sentences. Constraints that hold for the whole
run go here too ("Read-only: don't modify files").>

## Target

<What it works on: the default, how the request overrides it, and every stop condition (nothing named, ambiguous match,
wrong branch). Forked skills stop with a one-line reason; inline skills ask.>

## Tools

<Only when an MCP server or CLI needs non-obvious handling: how to pick tools, what to do when they are missing.>

## Actions

<What the skill does. One numbered `###` header per step when the steps are distinct and run in a strict order:>

### 1. <Step>

### 2. <Step>

<A short paragraph instead, when the skill is too simple for steps (`doc`) or its flow depends on the request
(`ticket`).>

## Rules

<Rules that aren't tied to one step.>

### <Language>

<Rules for one language (`Python`), after the general ones.>

## <Topic>

<Reference sections (`Project tags`, `Notebooks`). An output template lives in the step or topic that produces it.>

## Report

<What the final message contains. Always last.>
```
