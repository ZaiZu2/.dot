---
name: copilot-run
description:
    "[auto] Run a task or a skill with GitHub Copilot CLI on a non-Claude model, read-only and in the background, and
    return its result through a fixed file interface. Use when the user asks to run, offload or hand something to
    Copilot."
model: sonnet
allowed-tools:
    - Bash(~/.claude/skills/copilot-run/run.sh *)
---

# Copilot Run

Offload a task, or the run of a skill, to Copilot CLI, so the work runs outside this session. Copilot works read-only in
the background and returns its result through files in a run directory; this skill writes the task, starts the run and,
once it ends, checks and returns the result. Don't do the task yourself, before, during or after the run.

## Target

A task in the request: what to do, or a skill to run and on what. Stop if there is none. Stop as well when the named
skill is `[hitl]` or user-invoked, since Copilot can't ask anyone, or when its result is a write Copilot is denied (a
commit, a PR, a Jira issue). The directory to run in is the one the request names (a worktree), else the current one;
`<dir>` is its absolute path. Model and reasoning effort are `gpt-6.1-sol` and `high` unless the request names others.

## Actions

### 1. Write the task

Compose the task as markdown with these sections, leaving out `Skill` and `Context` when empty:

- `## Task`: what to do and what a good result looks like.
- `## Skill`: the skill to follow, by name.
- `## Context`: what Copilot can't read off the code and needs: the goal, the ticket or spec, decisions made and why.
  Facts and intent only, never a hint at the answer. Copilot treats them as claims to check.
- `## Inputs`: what to work on, as absolute paths, commits or a PR.
- `## Output`: what the report must contain, and in what layout.

Copilot sees only this text and `<dir>`, never the conversation, so the task must stand on its own.

### 2. Start the run

Run with the Bash tool and `run_in_background: true`:

```sh
~/.claude/skills/copilot-run/run.sh --dir <dir> --slug <slug> --model <model> --effort <effort> <<'TASK'
<task>
TASK
```

`<slug>` is a few lowercase words joined by `-` that name the task. The quoted heredoc passes the task verbatim, with
no escaping; only a line holding just `TASK` would end it early. Start the command with the script path, which
`allowed-tools` allows: no `cd` or variables before it. The first line of output is the run directory. Tell the user
the run started and where, then go on or end the turn; you are notified when it ends.

In a subagent, which ends before a background command can, run it in the foreground instead, with a Bash timeout of
600000 ms and `--timeout 9`.

If the permission system denies the command, stop and report the denial.

### 3. Check

Exit 0 means Copilot finished and the run directory holds:

| File                                         | Written by | Content                                                                                      |
| -------------------------------------------- | ---------- | -------------------------------------------------------------------------------------------- |
| `task.md`                                    | `run.sh`   | The task as given                                                                            |
| `report.md`                                  | Copilot    | The result, in the layout the task's `Output` asked for                                      |
| `result.json`                                | Copilot    | `status` (`done`, `partial`, `failed`), `summary`, `denied`, `assumptions`, `open_questions` |
| `meta.json`                                  | `run.sh`   | Model, effort, exit code, duration in seconds                                                |
| `git-changes.txt`                            | `run.sh`   | Only when the working tree changed during the run                                            |
| `response.md`, `transcript.md`, `stderr.log` | `run.sh`   | Copilot's raw response, session transcript and stderr                                        |

Read `result.json` and `report.md`. Copilot can't write files, but it could through a script (`python -c`); a
`git-changes.txt` flags a change to the tree, by Copilot or by work done meanwhile, so report it without judging which.

Exit 2 is a setup error (no `copilot`, bad arguments), 3 a Copilot failure or timeout, 4 a response without a valid
result block; the reason is on stderr. Fail loudly on any of them: report it and stop. Never retry, fall back to
another tool or do the task yourself.

## Report

When the run starts: the run directory. When it ends: one line naming the run (`Copilot (<model>, <effort>)`, status,
duration), the summary, the complete `report.md` (not a summary of it), then the denied commands, assumptions and open
questions from `result.json`, a warning when `git-changes.txt` exists, and the run directory's path. On a failure: the
exit code, the reason, and the last lines of `stderr.log`.
