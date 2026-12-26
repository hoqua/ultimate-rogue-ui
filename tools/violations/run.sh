#!/bin/sh
# Proves the checks still catch every known way around the boundaries in docs/ARCHITECTURE.md. Each .lua file here
# is one violation, most of them from the reviews. Its header says where it goes in the addon, which check.sh rules
# must report it, and, when the seal also stops it at run time, what the smoke scenario seal_reads must fail with:
#   -- at: features/violation/Violation.lua
#   -- expect: [features]
#   -- smoke: sealed: ns.ui.SapSlots cannot be set
# Each violation goes into its own copy of the addon, so the working tree is never touched; the copies run at once.
# Prints every violation that got through and a summary, and exits non-zero if one did.
# Usage: tools/violations/run.sh [-v] [violation.lua ...]   -v also shows what caught each one.
set -f
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
verbose=
[ "${1:-}" = -v ] && { verbose=1; shift; }
[ $# -eq 0 ] && { set +f; set -- "$here"/*.lua; set -f; }
unset SMOKE_FILES
work=$(mktemp -d "${TMPDIR:-/tmp}/rogueui-violations.XXXXXX") || exit 1
trap 'rm -rf "$work"' EXIT

# Copies the addon into copy with the violation in place, listed in UltimateRogueUI.toc after the last file of its folder.
# Prints "caught" and what caught it, or why it got through.
try() {
    fixture=$1
    copy=$2
    at=$(sed -n 's/^-- at: //p' "$fixture")
    expect=$(sed -n 's/^-- expect: //p' "$fixture")
    needle=$(sed -n 's/^-- smoke: //p' "$fixture")
    mkdir -p "$copy"
    (cd "$repo" && cp -R UltimateRogueUI.toc shared features dev app tools "$copy/")
    mkdir -p "$copy/$(dirname "$at")"
    cp "$fixture" "$copy/$at"
    case $at in
        features/*) folder='features\' ;;
        *) folder="$(dirname "$at" | tr / '\\')\\" ;;
    esac
    FOLDER=$folder LINE=$(printf '%s' "$at" | tr / '\\') awk '
        { lines[NR] = $0; if (index($0, ENVIRON["FOLDER"]) == 1) last = NR }
        END { for (i = 1; i <= NR; i++) { print lines[i]; if (i == last) print ENVIRON["LINE"] } }
    ' "$repo/UltimateRogueUI.toc" > "$copy/UltimateRogueUI.toc"

    if out=$(sh "$copy/tools/check.sh" --static 2>&1); then
        echo "check.sh --static passed:"
        printf '%s\n' "$out"
        return
    fi
    found=
    for tag in $expect; do
        hit=$(printf '%s\n' "$out" | grep -F "check.sh: $tag" | head -n 1)
        if [ -z "$hit" ]; then
            echo "check.sh did not report $tag:"
            printf '%s\n' "$out"
            return
        fi
        found="$found
    $hit"
    done
    if [ -n "$needle" ]; then
        if smoke=$(lua "$copy/tools/smoke/smoke.lua" "$copy" seal_reads 2>&1); then
            echo "seal_reads passed, the seal did not stop it"
            return
        fi
        hit=$(printf '%s\n' "$smoke" | grep -F "$needle" | head -n 1)
        if [ -z "$hit" ]; then
            echo "seal_reads failed without \"$needle\":"
            printf '%s\n' "$smoke"
            return
        fi
        found="$found
    seal_reads: $(printf '%s' "$hit" | sed 's/^.*\(sealed: \)/\1/')"
    fi
    echo "caught$found"
}

n=0
for fixture in "$@"; do
    n=$((n + 1))
    try "$fixture" "$work/$n" > "$work/$n.out" 2>&1 &
done
wait

missed=0
n=0
for fixture in "$@"; do
    n=$((n + 1))
    name=$(basename "$fixture" .lua)
    if [ "$(head -n 1 "$work/$n.out")" = caught ]; then
        [ -n "$verbose" ] && { echo "caught $name"; tail -n +2 "$work/$n.out"; }
    else
        missed=$((missed + 1))
        echo "MISSED $name"
        sed 's/^/    /' "$work/$n.out"
    fi
done
echo "violations: $# tried, $(($# - missed)) caught"
[ "$missed" -eq 0 ]
