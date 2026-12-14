# Rex skill

This directory receives the skill files that `rex skill setup` writes for Claude Code on the Mac (it installs them to
`~/.claude/skills/rex`). They are copied here by hand because Rex is not installed on every machine.

To refresh them:

1. Run `rex skill setup --dry-run` and read what it would change.
2. Copy the skill files it reports into this directory.
3. Run `dot link`, then `rex skill status`: the Claude Code skill must report `current`.

The SessionStart hook is not part of the skill files: it is `../../hooks/rex-session-start.sh`, with Rex's hook command
in its `REX_HOOK_CMD` variable.
