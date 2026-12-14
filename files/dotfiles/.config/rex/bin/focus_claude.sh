#!/bin/sh
# Focus the Claude of the IDE, for nvim's claudecode inside Rex (plugins/claude.lua): the one connected to the websocket
# port given as $1, else a Claude block of this tab, else `c` in an idle shell block of it, else a new block to the
# right running `zsh -ic c`. The Rex counterpart of focus_claude_pane.sh; the work is the
# dot_claude_ide action, which has the Claude table.
set -eu

if [ -z "${REX_BLOCK:-}" ]; then
  echo "Not in a Rex terminal" >&2
  exit 1
fi

# Every process on the connection, not only a `claude` one: the native install names its binary by version number, so
# lsof's -c claude would miss it. The IDE's own end is among them; the action ignores a pid that is no Claude.
pids=
if [ -n "${1:-}" ]; then
  pids=$(lsof -nP -a -iTCP:"$1" -sTCP:ESTABLISHED -t 2>/dev/null | sort -u | paste -sd, - || true)
fi

# -b because `rex do` acts on the focused block by default, and nvim may be in another one by now.
if [ -n "$pids" ]; then
  rex "do" -b "$REX_BLOCK" dot_claude_ide "pids=$pids"
else
  rex "do" -b "$REX_BLOCK" dot_claude_ide
fi
