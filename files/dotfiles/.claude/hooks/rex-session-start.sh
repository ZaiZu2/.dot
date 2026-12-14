#!/bin/sh
# Claude Code SessionStart hook: run Rex's own session hook, but only inside a
# Rex block. Rex's installer would register its hook for every Claude Code
# start; this settings.json is shared with machines without Rex, so a guard
# makes the hook a silent no-op there.
#
# Wired into settings.json:
#   SessionStart -> rex-session-start.sh

# Hook command reported by `rex skill setup --dry-run` on the Mac. It stays
# empty here because Rex's command is undocumented, and an empty value makes
# the script do nothing even inside Rex.
REX_HOOK_CMD=""

# The hook payload goes to Rex's command when it runs, and is discarded
# otherwise so the writer never sees a closed pipe.
if [ -z "${REX_BLOCK:-}" ] || [ -z "$REX_HOOK_CMD" ] || ! command -v rex >/dev/null 2>&1; then
  cat >/dev/null 2>&1 || true
  exit 0
fi

# Run through sh -c so a command with arguments or quoting works; its output
# and exit status are passed on unchanged.
exec sh -c "$REX_HOOK_CMD"
