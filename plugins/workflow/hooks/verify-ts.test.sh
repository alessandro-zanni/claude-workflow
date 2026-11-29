#!/bin/bash
# Self-check for verify-ts.sh on a fake repo: simulated typecheck, no ESLint.
# Usage: bash hooks/verify-ts.test.sh
set -u
hook="$(cd "$(dirname "$0")" && pwd)/verify-ts.sh"
repo=$(mktemp -d)
TMPDIR=$(mktemp -d)
export TMPDIR
trap 'rm -rf "$repo" "$TMPDIR"' EXIT
mark="$TMPDIR/verify-ts-t.mark"

run() { printf '{"cwd":"%s","session_id":"t"}' "$1" | bash "$hook" ${2:+"$2"} 2>/dev/null; echo $?; }
check() { [ "$2" = "$3" ] && echo "ok   $1" || { echo "FAIL $1: expected $3, got $2"; exit 1; }; }
old() { touch -t 202601010000 "$mark"; }
typecheck() { printf '{"scripts":{"typecheck":"%s"}}' "$1" > package.json; }

cd "$repo" && git init -q && typecheck 'echo a.ts: type error && exit 1'
echo 'export const a = 1' > a.ts
git add -A && git -c user.email=t@t -c user.name=t commit -qm init
echo 'export const a = 2' > a.ts
check "session start: no block, baseline set" "$(run "$repo" start)" 0
[ -f "$mark" ] || { echo "FAIL session start: no marker"; exit 1; }
rm -f "$mark"
check "first Stop without baseline: no block" "$(run "$repo")" 0
[ -f "$mark" ] || { echo "FAIL first Stop: no marker"; exit 1; }

typecheck 'exit 0'; old
check "typecheck ok" "$(run "$repo")" 0
git checkout -q a.ts; old
check "no TS file changed" "$(run "$repo")" 0

echo 'export const a = 3' > a.ts
typecheck 'echo a.ts: type error && exit 1'; old
check "failed typecheck blocks" "$(run "$repo")" 2
check "files untouched since last turn: no block" "$(run "$repo")" 0

typecheck 'echo other.ts: type error && exit 1'; old
check "typecheck error only in unchanged files: no block" "$(run "$repo")" 0

typecheck 'echo a.ts: type error && exit 1'
for _ in 1 2 3; do old; run "$repo" >/dev/null; done
old
check "stops blocking after 3 blocks" "$(run "$repo")" 0
check "no changes resets the counter" "$(run "$repo")" 0
old
check "blocks again after the reset" "$(run "$repo")" 2

typecheck 'exit 0'; old
check "check passes" "$(run "$repo")" 0

# Typecheck creates c.ts while running: it postdates the baseline, so next turn checks it.
typecheck 'if [ -f c.ts ]; then echo c.ts: error; exit 1; fi; sleep 1; echo x > c.ts'; old
check "file written during the check passes this turn" "$(run "$repo")" 0
check "and is checked next turn" "$(run "$repo")" 2
rm c.ts

echo 'export const e = 1' > è.ts
typecheck 'echo è.ts: type error && exit 1'; old
check "non-ASCII path checked" "$(run "$repo")" 2
rm è.ts

mkdir -p pkg && cd pkg && typecheck 'echo b.ts: type error && exit 1'
echo 'export const b = 1' > b.ts && git add -A && git -c user.email=t@t -c user.name=t commit -qm pkg
echo 'export const b = 2' > b.ts; old
check "session in a subdirectory: changed file checked" "$(run "$repo/pkg")" 2
echo "all checks passed"
