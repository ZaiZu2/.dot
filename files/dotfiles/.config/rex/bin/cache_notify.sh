#!/bin/sh
# Remind that the prompt cache of a Claude session is about to expire: a macOS notification, and a floating Rex pane
# listing every session with a pending reminder, from which one can jump to its block. The Rex counterpart of the tmux
# setup's claude_cache_notify.sh, which stays in charge of tmux.
#
# Started by ~/.claude/statusline.sh next to that script, once per expiry of a 1h cache.
#
# Usage: cache_notify.sh <session_id> <expires_at> [--no-desktop]
#        cache_notify.sh --popup <answer_file> <rows>
#
# It exits at once when `rex` is missing or no Mac app client is connected (a client of kind `app` that is not `lost`;
# the `rex` command line client does not count). Otherwise reminders are kept in $DOT_STATE_DIR/rex/queue/, one file
# per session, and whichever invocation holds the lock directory queue.lock/ presents them all together in one pane; the
# others only add to the directory. A reminder is dropped when its cache was renewed (the expiry file differs) or has
# expired. The Q&A Claude gets none, whether or not it still has DOT_CLAUDE_QA.
#
# --no-desktop leaves out the macOS notification. statusline.sh passes it because claude_cache_notify.sh, started along
# with this script, always sends one, whether or not its own setup has a client.
#
# The second form is the body of the pane, opened by the dot_claude_remind action. It writes to <answer_file>: `shown`
# when it starts (and its pid to <answer_file>.pid), then `reopen`, `jump <block>` or `dismiss`. Up/Down or k/j select,
# Enter focuses the selected Claude's block, Esc dismisses; either way every listed reminder is done with. Other keys
# are ignored.
set -eu

STATE="${DOT_STATE_DIR:-${TMPDIR:-/tmp}/dot-state}/rex"
QUEUE_DIR="$STATE/queue"
# Next to, not inside, queue/, so that the reminder files are the only entries of it.
LOCK="$STATE/queue.lock"
RETRY=5
MAX_ROWS=12
TAB=$(printf '\t')

# `rex do`, with the subcommand quoted so that shellcheck does not read it as the keyword. A background Claude has no
# REX_BLOCK, and without one `rex` refuses to choose between several sessions, so the first one is named; the actions
# used here do not depend on it.
rex_do() {
  _session=$(rex ls --json 2>/dev/null | jq -r '.sessions[0].session_id // empty' 2>/dev/null || true)
  if [ -n "$_session" ]; then
    rex "do" -s "$_session" "$@"
  else
    rex "do" "$@"
  fi
}

# Reminders still worth showing, as "<expires_at> <session id>" lines, the most urgent first. Stale ones are dropped.
pending() {
  _now=$(date +%s)
  for _f in "$QUEUE_DIR"/*; do
    [ -f "$_f" ] || continue
    _id=${_f##*/}
    _exp=$(cat "$_f" 2>/dev/null || true)
    _current=
    if [ -r "$STATE/expiry/$_id" ]; then
      read -r _current _ <"$STATE/expiry/$_id" || true
    fi
    if [ -n "$_exp" ] && [ "$_exp" -gt "$_now" ] && [ "$_current" = "$_exp" ]; then
      printf '%s %s\n' "$_exp" "$_id"
    else
      rm -f "$_f"
    fi
  done | sort -n
}

# describe <session ids, comma-separated>: "id TAB block TAB where TAB title TAB kind" lines (see dot_claude_describe);
# non-zero when the action failed.
describe() {
  _out=$(rex_do --json dot_claude_describe "ids=$1" 2>/dev/null) || return 1
  printf '%s' "$_out" | jq -r '.text // empty' 2>/dev/null
}

# The Mac app client that connected last: `rex client ls --json` also lists command line clients and clients that
# are `lost`, and gives no activity time. Empty when there is none.
active_client() {
  command -v rex >/dev/null 2>&1 || return 0
  rex client ls --json 2>/dev/null | jq -r '
    [.. | objects | select(has("client_id"))
      | select((.info.kind // .kind // "") == "app")
      | select((.connection_state // "") != "lost")]
    | (max_by(.connected_at // "") // empty) | .client_id' 2>/dev/null || true
}

if [ "${1:-}" = --popup ]; then
  answer=$2 rows=$3
  # Tells the presenter the pane did open, and which process to wait for.
  echo $$ >"$answer.pid"
  echo shown >"$answer"
  client=${DOT_REX_CLIENT:-}

  # One byte of input as two hex digits; empty when none came within the timeout set with stty.
  read_key() {
    head -c 1 | od -An -tx1 | tr -d ' \n'
  }

  table="$answer.table"
  saved=$(stty -g)
  trap 'stty "$saved"; printf "\033[?25h"; rm -f "$table"' EXIT
  stty -icanon -echo min 0 time 10
  printf '\033[?25l'
  width=$(stty size 2>/dev/null | cut -d' ' -f2 || true)
  [ -n "$width" ] && [ "$width" -gt 10 ] 2>/dev/null || width=72

  selected=
  frame=
  described=
  while :; do
    list=$(pending | head -n "$MAX_ROWS")
    [ -n "$list" ] || exit 0
    count=$(printf '%s\n' "$list" | wc -l | tr -d ' ')
    # More reminders than the pane has rows for: have it opened again, taller.
    if [ "$count" -gt "$rows" ]; then
      echo reopen >"$answer"
      exit 0
    fi

    ids=$(printf '%s\n' "$list" | cut -d' ' -f2)
    printf '%s\n' "$ids" >"$answer.ids"
    case "$TAB$(printf '%s' "$ids" | tr '\n' "$TAB")$TAB" in
    *"$TAB$selected$TAB"*) ;;
    *) selected=$(printf '%s\n' "$ids" | head -n 1) ;;
    esac

    # Looking sessions up costs a `claude agents` call: only when the listed reminders change. The Q&A Claude is
    # dropped here, whatever queued it.
    if [ "$ids" != "$described" ]; then
      describe "$(printf '%s' "$ids" | tr '\n' ',')" >"$table" || : >"$table"
      awk -F"$TAB" '$5 == "qa" { print $1 }' "$table" | while read -r id; do
        rm -f "$QUEUE_DIR/$id"
      done
      described=$ids
      continue
    fi

    now=$(date +%s)
    new=$(
      printf '%s\n' "$list" | while read -r exp id; do
        desc=$(awk -F"$TAB" -v id="$id" '$1 == id { print $3 "\t" $4; exit }' "$table")
        printf '%s\t%sm\t%s\n' "$id" $(((exp - now + 59) / 60)) "${desc:-◌ bg ${id%%-*}	${id%%-*}}"
      done | awk -F'\t' -v sel="$selected" -v width="$((width - 6))" '
        {
          id[NR] = $1; left[NR] = $2; where[NR] = $3; title[NR] = $4
          if (length($3) > ww) ww = length($3)
        }
        END {
          printf "\n  Claude cache about to expire:\n\n"
          for (i = 1; i <= NR; i++) {
            row = sprintf("%-3s  %-*s  %s", left[i], ww, where[i], title[i])
            row = substr(row, 1, width - 2)
            if (id[i] == sel) printf "  \033[1m> %s\033[0m\n", row
            else printf "    %s\n", row
          }
          printf "\n  Enter: jump to the Claude   Esc: dismiss"
        }'
    )
    if [ "$new" != "$frame" ]; then
      frame=$new
      printf '\033[H\033[J%s' "$frame"
    fi

    key=$(read_key)
    move=
    case "$key" in
    0a | 0d)
      # A session without a block has nowhere to jump to.
      to=$(awk -F"$TAB" -v id="$selected" '$1 == id { print $2; exit }' "$table")
      if [ -n "$to" ]; then
        echo "jump $to" >"$answer"
        exit 0
      fi
      ;;
    6b) move=up ;;
    6a) move=down ;;
    1b)
      # Esc on its own, or the start of an arrow key sequence.
      stty min 0 time 1
      key=$(read_key)
      if [ "$key" = 5b ] || [ "$key" = 4f ]; then
        case "$(read_key)" in
        41) move=up ;;
        42) move=down ;;
        esac
        stty min 0 time 10
      else
        echo dismiss >"$answer"
        exit 0
      fi
      ;;
    esac
    if [ -n "$move" ]; then
      selected=$(printf '%s\n' "$ids" | awk -v sel="$selected" -v move="$move" '
        { id[NR] = $0; if ($0 == sel) at = NR }
        END {
          at += (move == "up") ? -1 : 1
          if (at < 1) at = 1
          if (at > NR) at = NR
          print id[at]
        }')
    fi
  done
fi

session=${1:?session id}
expires=${2:?expiry in epoch seconds}
desktop=${3:-}

command -v rex >/dev/null 2>&1 || exit 0
[ -n "$(active_client)" ] || exit 0

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# The Q&A Claude, which the Rex session `qa` or its directory give away, gets no reminder. When `claude agents` fails
# nothing is known of the session and it is reminded.
desc=$(describe "$session" || true)
[ "$(printf '%s' "$desc" | cut -f5)" != qa ] || exit 0
where=$(printf '%s' "$desc" | cut -f3,4 | tr '\t' ' ')
[ -n "$where" ] || where="◌ bg ${session%%-*}"
left=$((expires - $(date +%s)))
[ "$left" -gt 0 ] || left=0
msg="Claude cache expires in $(((left + 59) / 60))m: $where"

if [ "$desktop" != --no-desktop ] && command -v osascript >/dev/null 2>&1; then
  osascript -e 'on run argv' -e 'display notification (item 1 of argv) with title "Claude" sound name "Ping"' \
    -e 'end run' "$msg" >/dev/null 2>&1 || true
fi

mkdir -p "$QUEUE_DIR"
printf '%s\n' "$expires" >"$QUEUE_DIR/$session"

# Shows the pending reminders on the most recently connected app client and acts on the answer. Non-zero when the pane
# could not open.
present() {
  client=$(active_client)
  [ -n "$client" ] || return 1
  rows=$(pending | wc -l | tr -d ' ')
  [ "$rows" -le "$MAX_ROWS" ] || rows=$MAX_ROWS
  [ "$rows" -gt 0 ] || return 0
  answer="$tmp/answer"
  rm -f "$answer" "$answer.pid" "$answer.ids"
  rex_do dot_claude_remind "rows=$rows" "answer=$answer" "client=$client" >/dev/null 2>&1 || return 1
  # The pane writes its answer file when it starts; without it, it did not open (or not yet).
  waited=0
  while [ ! -s "$answer" ] && [ "$waited" -lt 50 ]; do
    sleep 0.2
    waited=$((waited + 1))
  done
  [ -s "$answer" ] || return 1
  # The pane ends with its process, whether it answered or was closed.
  pane_pid=$(cat "$answer.pid" 2>/dev/null || true)
  while [ -n "$pane_pid" ] && kill -0 "$pane_pid" 2>/dev/null; do
    sleep 0.5
  done

  read -r action jump_to <"$answer" || true
  [ "$action" != reopen ] || return 0
  # Answered: everything that was listed is done with.
  if [ -r "$answer.ids" ]; then
    while read -r id; do
      rm -f "$QUEUE_DIR/$id"
    done <"$answer.ids"
  fi
  if [ "$action" = jump ] && [ -n "$jump_to" ]; then
    rex_do dot_claude_focus "block=$jump_to" "client=$client" >/dev/null 2>&1 || true
  fi
}

lock_holder() { cat "$LOCK/pid" 2>/dev/null || true; }

# Only ever removes a lock of this process.
unlock() {
  if [ "$(lock_holder)" = $$ ]; then rm -rf "$LOCK"; fi
}

# A reminder added just as the presenter was leaving would be stranded, hence the look at the directory again after
# the lock is released.
while [ -n "$(pending)" ]; do
  if ! mkdir "$LOCK" 2>/dev/null; then
    holder=$(lock_holder)
    if [ -z "$holder" ]; then
      # A lock without a pid is most likely one being taken right now: its owner gets a second to write it.
      sleep 1
      holder=$(lock_holder)
    fi
    if [ -n "$holder" ] && kill -0 "$holder" 2>/dev/null; then
      exit 0
    fi
    # Left behind by a presenter that was killed. Renamed instead of removed, so only one of several notifiers that find
    # it takes it away, and none of them removes the lock the winner then creates.
    stale="$LOCK.stale.$$"
    mv "$LOCK" "$stale" 2>/dev/null || continue
    if [ "$(cat "$stale/pid" 2>/dev/null || true)" != "$holder" ]; then
      # Another notifier took the stale lock first and this is its new one: given back.
      mv "$stale" "$LOCK" 2>/dev/null || true
    fi
    rm -rf "$stale"
    continue
  fi
  echo $$ >"$LOCK/pid"
  trap 'unlock; rm -rf "$tmp"' EXIT

  while [ -n "$(pending)" ]; do
    present || sleep "$RETRY"
  done

  unlock
  trap 'rm -rf "$tmp"' EXIT
done
