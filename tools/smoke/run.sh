#!/bin/sh
# Runs the smoke scenarios: the whole addon, loaded in RogueUI.toc order into the stub client in client.lua, one
# Lua process per scenario. Prints each failure and a summary, and exits non-zero if a scenario failed.
# Usage: tools/smoke/run.sh [scenario ...]   With no names it runs every scenario.
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
command -v lua >/dev/null || { echo "smoke: lua not found, install it with: brew install lua" >&2; exit 1; }
# Every scenario file, listed once here for each smoke.lua process.
SMOKE_FILES=
for file in "$here"/scenarios/*.lua; do
    [ -f "$file" ] && SMOKE_FILES="$SMOKE_FILES$file
"
done
export SMOKE_FILES

if [ $# -eq 0 ]; then
    names=$(lua "$here/smoke.lua" "$repo") || { echo "smoke: the scenario list does not load" >&2; exit 1; }
    set -- $names
fi
# Scenarios run SMOKE_JOBS at a time, by default one per CPU; each writes its output to a file of its own and a .done
# mark once its Lua process ends, with a .failed mark too if it failed. A scenario with no .done mark counts as failed,
# so a runner that never started a scenario cannot pass. Failures print in the order of the list.
jobs=${SMOKE_JOBS:-$(sysctl -n hw.ncpu 2>/dev/null || nproc 2>/dev/null || echo 4)}
case $jobs in
    ''|*[!0-9]*|0) echo "smoke: SMOKE_JOBS must be a positive number, got '$jobs'" >&2; exit 1 ;;
esac
results=$(mktemp -d) || { echo "smoke: no temporary folder" >&2; exit 1; }
trap 'rm -rf "$results"' EXIT
printf '%s\n' "$@" | xargs -P "$jobs" -I{} sh -c '
    lua "$1/smoke.lua" "$2" "$3" >"$4/$3.out" 2>&1 || touch "$4/$3.failed"
    touch "$4/$3.done"
' sh "$here" "$repo" {} "$results" || echo "smoke: the runner stopped early" >&2
count=0
failed=0
for name in "$@"; do
    count=$((count + 1))
    if [ ! -e "$results/$name.done" ]; then
        failed=$((failed + 1))
        echo "FAIL $name"
        echo "    never ran"
    elif [ -e "$results/$name.failed" ]; then
        failed=$((failed + 1))
        echo "FAIL $name"
        sed 's/^/    /' "$results/$name.out"
    fi
done
echo "smoke: $count scenarios, $failed failed"
[ "$failed" -eq 0 ]
