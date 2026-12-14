#!/bin/sh
# Runs in a floating Rex pane opened by the dot_claude_picker action: fzf over every Claude, with a preview of its
# screen. Enter focuses the block, f1..f4 pin the row, f12 unpins it.
#
# The rows are built by the dot_claude_rows action (one Lua call, no process per row): `snapshot` for the first frame,
# from the table of the last build, then `fresh` through an fzf reload, which also asks `claude agents`. A pin reload
# uses the snapshot. `rex do` prints the action's result as JSON, decoded here with one jq.
#
# Internal modes, run by fzf:
#   --list <source>                print the rows
#   --key <n> <key> <sid>          print the fzf actions of f<n> (n is 0 for f12)
#   --preview <key>                print the preview of a row
#
# Environment: DOT_REX_CLIENT (the client of the key that opened the pane), DOT_STATE_DIR, DOT_PICKER_TIMING=1 to
# append timestamps to $DOT_STATE_DIR/rex/picker.log (DOT_PICKER_KEY_MS, set by the action, is the key press).
set -eu

self=$0
state="${DOT_STATE_DIR:-${TMPDIR:-/tmp}/dot-state}/rex"
client_arg=
[ -z "${DOT_REX_CLIENT:-}" ] || client_arg="client=$DOT_REX_CLIENT"

# Kanagawa (wave) colors for fzf, as in the older pickers.
fzf_colors="--color=fg:#dcd7ba,bg:#1f1f28,hl:#7e9cd8\
,fg+:#dcd7ba,bg+:#2d4f67,hl+:#7fb4ca,gutter:#1f1f28\
,info:#727169,prompt:#957fb8,pointer:#e6c384,marker:#98bb6c\
,spinner:#957fb8,header:#727169,border:#54546d,preview-bg:#1f1f28"

# `rex do`, with the subcommand quoted so that shellcheck does not read it as the keyword.
rex_do() { rex "do" "$@"; }

# stamp <what>: one line in the timing log; milliseconds from perl, as sh has no clock finer than a second.
stamp() {
  [ "${DOT_PICKER_TIMING:-}" = 1 ] || return 0
  mkdir -p "$state"
  printf '%s %s\n' "$(perl -MTime::HiRes=time -e 'printf "%.0f", time * 1000')" "$1" >>"$state/picker.log"
}

# rows <source>: the fzf lines; an error row in place of them when the action fails.
rows() {
  if out=$(rex_do --json dot_claude_rows "source=$1" 2>/dev/null) &&
    text=$(printf '%s' "$out" | jq -r '.text // empty' 2>/dev/null); then
    [ -z "$text" ] || printf '%s\n' "$text"
  else
    printf -- '-\t-\tCould not list the Claudes (rex do dot_claude_rows failed)\n'
  fi
}

case "${1:-}" in
--list)
  stamp "list $2 start"
  rows "$2"
  stamp "list $2 done"
  exit 0
  ;;
--key)
  n=$2 key=$3 sid=$4
  case "$key" in
  -) echo "change-header()" ;;
  *)
    if [ "$n" = 0 ]; then
      target=$key
      case "$key" in bg:*) target=$sid ;; esac
      out=$(rex_do --json dot_claude_unpin "target=$target" 2>/dev/null) || true
    else
      case "$key" in
      bg:*)
        echo "change-header(pin: no block, can't pin)"
        exit 0
        ;;
      esac
      out=$(rex_do --json dot_claude_pin "slot=$n" "block=$key" source=snapshot 2>/dev/null) || true
    fi
    message=$(printf '%s' "$out" | jq -r '.message // empty' 2>/dev/null | tr -d "()'" || true)
    stamp "pin $n done"
    echo "change-header($message)+reload('$self' --list snapshot)"
    ;;
  esac
  exit 0
  ;;
--preview)
  key=$2
  case "$key" in
  bg:*)
    short=${key#bg:}
    jq -r --arg short "$short" '
      .[] | select(.id == $short) |
      "\(.name // "")\n\n  id:      \(.id)\n  session: \(.sessionId)\n  cwd:     \(.cwd)\n\n  Runs in the background; no block found.\n  Open it with: claude attach \(.id)"' \
      "$state/agents.json" 2>/dev/null || echo "No details of this session"
    ;;
  -) ;;
  *)
    # Screen and scrollback; only the end of it fits.
    rex capture -b "$key" --trim 2>/dev/null | tail -n "${FZF_PREVIEW_LINES:-40}" || echo "No screen"
    ;;
  esac
  exit 0
  ;;
esac

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
stamp "start"
if [ "${DOT_PICKER_TIMING:-}" = 1 ] && [ -n "${DOT_PICKER_KEY_MS:-}" ]; then
  mkdir -p "$state"
  printf '%s key\n' "$DOT_PICKER_KEY_MS" >>"$state/picker.log"
fi

# --track keeps the cursor at its row across a reload; any key clears the message a pin key left in the header.
set -- --ansi --reverse --header-lines=1 --delimiter='\t' --with-nth=3.. --track \
  --preview-window=right,50%,border-bold --preview "'$self' --preview {1}" \
  --bind 'focus:change-header()' --bind 'change:change-header()' \
  --bind "load:unbind(load)+reload-sync('$self' --list fresh)"
for n in 1 2 3 4; do
  set -- "$@" --bind "f$n:transform:'$self' --key $n {1} {2}"
done
set -- "$@" --bind "f12:transform:'$self' --key 0 {1} {2}"

# The snapshot is the first frame, kept until all fresh rows are there: start:reload drops the input before it is drawn,
# and a plain reload shows an empty list while `claude agents` runs.
export FZF_DEFAULT_OPTS="$fzf_colors"
{
  rows snapshot
  stamp "first rows"
} | fzf "$@" >"$tmp/sel" || true

[ -s "$tmp/sel" ] || exit 0
key=$(cut -f1 <"$tmp/sel")
case "$key" in bg:* | -) exit 0 ;; esac

# The pane's `rex do` has no client of its own: the one that pressed the key is named.
if [ -n "$client_arg" ]; then
  rex_do dot_claude_focus "block=$key" "$client_arg" >/dev/null
else
  rex_do dot_claude_focus "block=$key" >/dev/null
fi
