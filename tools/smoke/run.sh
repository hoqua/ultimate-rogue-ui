#!/bin/sh
# Runs the smoke scenarios: the whole addon, loaded in RogueUI.toc order into the stub client in client.lua, one
# Lua process per scenario. Prints each failure and a summary, and exits non-zero if a scenario failed.
# Usage: tools/smoke/run.sh [scenario ...]   With no names it runs every scenario.
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
command -v lua >/dev/null || { echo "smoke: lua not found, install it with: brew install lua" >&2; exit 1; }

if [ $# -eq 0 ]; then
    names=$(lua "$here/smoke.lua" "$repo") || { echo "smoke: the scenario list does not load" >&2; exit 1; }
    set -- $names
fi
count=0
failed=0
for name in "$@"; do
    count=$((count + 1))
    if ! out=$(lua "$here/smoke.lua" "$repo" "$name" 2>&1); then
        failed=$((failed + 1))
        echo "FAIL $name"
        printf '%s\n' "$out" | sed 's/^/    /'
    fi
done
echo "smoke: $count scenarios, $failed failed"
[ "$failed" -eq 0 ]
