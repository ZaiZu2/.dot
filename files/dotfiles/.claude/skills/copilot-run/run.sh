#!/bin/sh
# Run a task with GitHub Copilot CLI for the copilot-run skill. The task
# (markdown) comes on stdin; the run gets a new directory under
# <dir>/.claude/copilot/, printed as the first line of output.
#
# Usage: run.sh --dir <dir> --slug <slug> [--model <m>] [--effort <e>] [--timeout <minutes>] < task.md
#
# Exit codes: 0 done, 2 usage or setup error, 3 Copilot failed or timed out,
# 4 no valid result block in its response.

set -eu

dir= slug= model=gpt-6.1-sol effort=high minutes=30
while [ $# -gt 0 ]; do
  case $1 in
    --dir) dir=$2 ;;
    --slug) slug=$2 ;;
    --model) model=$2 ;;
    --effort) effort=$2 ;;
    --timeout) minutes=$2 ;;
    *) echo "copilot-run: unknown argument: $1" >&2; exit 2 ;;
  esac
  shift 2
done

fail() { code=$1; shift; echo "copilot-run: $*" >&2; exit "$code"; }

case $dir in /*) ;; *) fail 2 "--dir must be an absolute path" ;; esac
[ -d "$dir" ] || fail 2 "no such directory: $dir"
case $slug in '' | *[!a-z0-9-]*) fail 2 "--slug must be lowercase letters, digits and dashes" ;; esac
command -v copilot >/dev/null || fail 2 "copilot CLI not found"
command -v jq >/dev/null || fail 2 "jq not found"
if command -v timeout >/dev/null; then to=timeout
elif command -v gtimeout >/dev/null; then to=gtimeout
else fail 2 "timeout (coreutils) not found"; fi

run="$dir/.claude/copilot/$(date +%Y%m%d-%H%M%S)-$slug"
mkdir -p "$run"
echo "$run"
cat >"$run/task.md"
[ -s "$run/task.md" ] || fail 2 "empty task on stdin"

# The status lists changed paths; the diff checksum also catches a further
# change to an already modified file.
tree_state() {
  git -C "$dir" status --porcelain 2>/dev/null || true
  git -C "$dir" diff HEAD 2>/dev/null | cksum
}
tree_state >"$run/git-before.txt"

prompt="Read $run/task.md and do the task it describes. You run in $dir already: write git commands as they are, never with git -C or cd. Before you start, read every file the AGENTS.md in $dir, if there is one, imports with @. You can't write files: the file-writing tools and write commands are denied, so everything you produce goes into your final response. Run each command on its own, never chained or batched, so one denied command doesn't take the others with it. If a command is denied, don't retry it in another form: carry on and list it in denied. If the task names a skill, read ~/.claude/skills/<name>/SKILL.md and follow it as the one doing the work: skip its 'Where it runs' section, delegate to no one, and where it says to write a file, put the content in your response instead. Make your final response the report the task's Output section asks for, followed by one fenced json block with exactly these keys: status (done, partial or failed), summary (2 to 5 sentences), denied (a list of objects with command and message), assumptions and open_questions (lists of strings). Put nothing after that block."

start=$(date +%s)
set +e
"$to" "${minutes}m" copilot -p "$prompt" \
  -C "$dir" -s --no-ask-user --model "$model" --reasoning-effort "$effort" \
  --allow-all-tools --allow-all-paths --share "$run/transcript.md" \
  --deny-tool 'write' \
  --deny-tool 'read(~/.claude/projects/**)' 'read(~/.claude/settings*.json)' 'read(~/.claude/.credentials.json)' \
    'read(~/.claude/history.jsonl)' \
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
    'shell(kubectl delete:*)' \
  >"$run/response.md" 2>"$run/stderr.log"
code=$?
set -e

tree_state >"$run/git-after.txt"
jq -n --arg model "$model" --arg effort "$effort" --argjson exit "$code" \
  --argjson seconds "$(($(date +%s) - start))" \
  '{model: $model, effort: $effort, exit: $exit, seconds: $seconds}' >"$run/meta.json"

[ "$code" -ne 124 ] || fail 3 "timed out after ${minutes}m"
[ "$code" -eq 0 ] || fail 3 "copilot exited $code: $(tail -n 5 "$run/stderr.log")"

# The result is the last ```json block of the response; the rest is the report.
b=$(awk '/^```json[[:space:]]*$/ { s = NR } END { print s + 0 }' "$run/response.md")
[ "$b" -gt 0 ] || fail 4 "no json result block in response.md"
e=$(awk -v s="$b" 'NR > s && /^```[[:space:]]*$/ { print NR; exit }' "$run/response.md")
[ -n "$e" ] || fail 4 "unterminated json result block in response.md"
sed -n "$((b + 1)),$((e - 1))p" "$run/response.md" >"$run/result.json"
sed "${b},${e}d" "$run/response.md" >"$run/report.md"
jq -e '(.status | IN("done", "partial", "failed")) and (.summary | type == "string")' \
  "$run/result.json" >/dev/null 2>&1 || fail 4 "result.json has no valid status and summary"

# A warning only: other work may change the tree during a background run.
if ! cmp -s "$run/git-before.txt" "$run/git-after.txt"; then
  diff "$run/git-before.txt" "$run/git-after.txt" >"$run/git-changes.txt" || true
  echo "copilot-run: warning: the working tree changed during the run, see git-changes.txt"
fi
echo "copilot-run: $(jq -r .status "$run/result.json")"
