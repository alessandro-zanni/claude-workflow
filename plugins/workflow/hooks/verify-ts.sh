#!/bin/bash
# Stop hook: typecheck + ESLint on .ts/.tsx files changed since the last turn.
# On failure, exit 2: Claude gets the error and fixes it before stopping.
# Exits 0 (no block) if the project has no "typecheck" script, nothing changed,
# or the tools can't run. With "start" as first argument (SessionStart), it only
# sets the baseline, so work left uncommitted before the session isn't checked.
set -u

input=$(cat)
cwd=$(printf '%s' "$input" | jq -r '.cwd // empty')
sid=$(printf '%s' "$input" | jq -r '.session_id // "nosession"')

state="${TMPDIR:-/tmp}/verify-ts-$sid"
marker="$state.mark"

# No baseline yet (session start, or plugin installed mid-session): set it, check nothing.
if [ "${1:-}" = start ] || [ ! -f "$marker" ]; then touch "$marker"; exit 0; fi

cd "$cwd" 2>/dev/null || exit 0
jq -e '.scripts.typecheck' package.json >/dev/null 2>&1 || exit 0

# Taken before scanning, becomes the marker only once the checks finish:
# files edited during a check (or a check killed by the timeout) are seen next turn.
touch "$state.next"

# Modified, staged or new TS files (deleted excluded) touched after the previous turn.
# --relative: paths relative to cwd, also when cwd is a subdirectory of the repo.
changed=()
while IFS= read -r f; do
  [ -f "$f" ] || continue
  [ "$f" -nt "$marker" ] && changed+=("$f")
done < <({
  git -c core.quotePath=false diff --relative --name-only --diff-filter=d HEAD
  git -c core.quotePath=false ls-files --others --exclude-standard
} 2>/dev/null | grep -E '\.(ts|tsx)$' | sort -u)

pass() { mv -f "$state.next" "$marker"; rm -f "$state.count"; exit 0; }
[ ${#changed[@]} -gt 0 ] || pass

pm=npm
[ -f bun.lock ] || [ -f bun.lockb ] && pm=bun
[ -f pnpm-lock.yaml ] && pm=pnpm
[ -f yarn.lock ] && pm=yarn
command -v "$pm" >/dev/null || pass

msg=
out=$("$pm" run typecheck 2>&1)
status=$?
# ponytail: typecheck covers the whole project; block only when the output names a
# changed file, so pre-existing errors elsewhere don't send Claude editing unrelated code.
if [ $status -ne 0 ] && [ $status -ne 127 ] && printf '%s' "$out" | grep -qF -- "$(printf '%s\n' "${changed[@]}")"; then
  msg="Typecheck reports errors in files you changed: fix those before ending the turn (leave errors in other files alone)."
elif [ -x node_modules/.bin/eslint ]; then
  out=$(node_modules/.bin/eslint --no-warn-ignored "${changed[@]}" 2>&1)
  # Exit 2 = ESLint can't run (config error, ESLint 8 without --no-warn-ignored): not Claude's to fix.
  [ $? -eq 1 ] && msg="ESLint failed on files you changed: fix before ending the turn."
fi
mv -f "$state.next" "$marker"
[ -n "$msg" ] || pass

# At most 3 consecutive blocks: then let Claude stop (no endless fix loop),
# but checks still run, so the counter resets as soon as they pass.
blocks=$(cat "$state.count" 2>/dev/null || echo 0)
[ "$blocks" -ge 3 ] && exit 0
echo $((blocks + 1)) > "$state.count"
{
  echo "$msg"
  printf '%s\n' "$out" | tail -40
} >&2
exit 2
