---
name: copilot-review
description:
    "[auto] Review a specified PR, commits or changes with GitHub Copilot CLI on a non-Claude model, following the
    review skill, and fall back to the review skill when Copilot is unavailable or fails."
model: sonnet
allowed-tools:
    - Bash(copilot -p *)
    - Bash(command -v copilot)
---

# Copilot Review

Get the review of the `review` skill from a model of another provider, so the change is judged by a different model
than the one that wrote it. Copilot CLI runs the review itself, following `~/.claude/skills/review/SKILL.md`; this
skill only starts it and returns its report. Don't review the change yourself.

Copilot runs in the invoking agent, a single command, so this skill doesn't fork. Only the fallback may run apart:
`review` decides that itself, by its own `Where it runs` section.

## Target

As in `review`: a PR, commits or a commit range, or files or uncommitted changes; stop if the request names none. The
directory to run in is the one the request names (a worktree), else the current one; `<dir>` is its absolute path.
The report path is the one the request names, else `review`'s default with `-copilot` before `.md`
(`.claude/review/pr-12-copilot.md`).

## Context

`<context>` is what the reviewer can't read off the diff and needs to judge it, taken from the request and the
conversation: what the change is meant to achieve, the ticket or spec it implements, decisions already made and the
reason for them, and facts such as a constraint, an environment quirk or a check known to fail on the base branch. Keep
it to a few plain sentences, facts and intent only: never a verdict on the change, a list of what to ignore or a hint
at what to find. Leave it out, and the `Context:` sentence of the command with it, when there is nothing of the kind.

## Actions

### 1. Run Copilot

If `command -v copilot` finds nothing, go to [Fallback](#fallback). Otherwise run, with a Bash timeout of 600000 ms:

```sh
copilot -p "Use the review skill to review <target>. You are the reviewer already: skip its 'Where it runs' section and delegate to no one. Context from the requester, claims to check against the code, not facts to accept: <context>. Before reviewing, read every file your instructions and the AGENTS.md in <dir>, if there is one, import with @, and the concepts of the imported context indexes that bear on the change. You already run in <dir>: write git commands as they are, never with git -C or cd. Run each command on its own, never chained or batched, so one denied command doesn't take the others with it. If a command is denied, don't retry it in another form: carry on with the rest of the review and list the check you could not run, with the denial, in the report. Write the report to <report path>." \
  -C <dir> -s --no-ask-user --model gpt-6.1-sol --reasoning-effort high \
  --allow-all-tools --allow-all-paths \
  --deny-tool 'read(~/.claude/projects/**)' 'read(~/.claude/settings*.json)' 'read(~/.claude/.credentials.json)' \
    'read(~/.claude/history.jsonl)' 'write(~/.claude/**)' 'write(**/.git/**)' \
  --deny-tool 'shell(git add:*)' 'shell(git commit:*)' 'shell(git push:*)' 'shell(git pull:*)' 'shell(git reset:*)' \
    'shell(git restore:*)' 'shell(git checkout:*)' 'shell(git switch:*)' 'shell(git clean:*)' 'shell(git stash:*)' \
    'shell(git merge:*)' 'shell(git rebase:*)' 'shell(git cherry-pick:*)' 'shell(git apply:*)' 'shell(git am:*)' \
    'shell(git rm:*)' 'shell(git mv:*)' 'shell(git tag -a:*)' 'shell(git tag -s:*)' 'shell(git tag -u:*)' \
    'shell(git tag -f:*)' 'shell(git tag -m:*)' 'shell(git tag -d:*)' 'shell(git tag --delete:*)' \
    'shell(git worktree add:*)' 'shell(git worktree remove:*)' \
  --deny-tool 'shell(gh pr merge:*)' 'shell(gh pr close:*)' 'shell(gh pr create:*)' 'shell(gh pr edit:*)' \
    'shell(gh pr comment:*)' 'shell(gh pr review:*)' 'shell(gh pr ready:*)' 'shell(gh pr checkout:*)' \
    'shell(gh api:*)' 'shell(gh issue:*)' 'shell(gh release:*)' 'shell(gh repo:*)' 'shell(gh workflow:*)' \
  --deny-tool 'shell(rm:*)' 'shell(rmdir:*)' 'shell(mv:*)' 'shell(cp:*)' 'shell(touch:*)' 'shell(mkdir:*)' \
    'shell(chmod:*)' 'shell(chown:*)' 'shell(ln:*)' 'shell(tee:*)' 'shell(dd:*)' 'shell(sudo:*)' 'shell(kill:*)' \
    'shell(curl:*)' 'shell(wget:*)' 'shell(ssh:*)' 'shell(scp:*)' 'shell(pip install:*)' 'shell(npm install:*)' \
    'shell(brew:*)' 'shell(terraform apply:*)' 'shell(terraform destroy:*)' 'shell(kubectl apply:*)' \
    'shell(kubectl delete:*)'
```

Write `<target>` as the request gives it. The prompt is a double-quoted string: escape `"`, `$` and backticks in
`<context>`, and keep it on one line. Copilot may read anywhere and run any tool, so the `--deny-tool` rules are the
only limit; they win over every allow. Write each as `shell(<command>:*)`: without the `:*`, `shell(gh pr merge)` blocks
nothing, since a rule only names the first subcommand. For the same reason a rule on a read-and-write command (`git
tag`) names the write flags only, or it also blocks the reads (`git tag --sort=-v:refname`); `git tag <name>` still
creates a tag. The rules block the obvious writes, not a script that writes: it
can still run `python -c`, a formatter without its check flag or a test suite. The `review` skill tells the reviewer to
use check-only modes, and nothing enforces it. Never `--allow-all-urls`. The command starts with `copilot -p`, which the
skill's `allowed-tools` allows; don't prefix it with `cd` or variables.

If the permission system denies the command, don't ask, stop or retry it in any variant: go to
[Fallback](#fallback) with the denial message as the reason. Falling back is this skill's design, so it doesn't count
as the silent retry the global rules forbid.

### 2. Check

Copilot worked when it exited with 0, its output is a review in the layout of `review` (`## Code Review` through
`### Verdict`) and the report file holds it. Otherwise go to [Fallback](#fallback).

### Fallback

Call the Skill tool with `review`, naming the same target, `<dir>` to run in, the same report path and the same `<context>`, and leave it to
`review` whether to run in an agent of its own. Return its review as this skill's result.

## Report

The complete review, as the report file holds it, not a summary. Above it, one line naming the reviewer: `Copilot
(gpt-6.1-sol)`, or `review (fallback: <reason>)` with what failed (Copilot missing, its exit code and the last lines
of its output, a timeout, a permission denial with its message, output that isn't a review). End with the path of the
report file.
