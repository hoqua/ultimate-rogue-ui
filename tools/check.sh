#!/bin/sh
# Checks the code rules from docs/ARCHITECTURE.md. Prints every broken rule and exits non-zero if there is one.
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root" || exit 1

# Globals the addon may assign, one per line: the name, then why it must be global.
allowed_globals='
RogueUIDB       SavedVariables in RogueUI.toc
SLASH_ROGUEUI1  the client finds /rui through it
'

command -v luac >/dev/null || { echo "check.sh: luac not found, install it with: brew install lua" >&2; exit 1; }

failures=0
fail() {
    echo "check.sh: $*" >&2
    failures=$((failures + 1))
}

# Files git knows or would add, so ignored folders such as agent worktrees under .claude/ stay out.
lua_files=$(git ls-files --cached --others --exclude-standard -- '*.lua' | grep -v '^tools/' | sort)
toc_files=$(grep -v '^#' RogueUI.toc | tr -d '\r' | tr '\\' '/' | sed 's/[[:space:]]*$//' | grep -v '^$')

# Rule: every file compiles.
compiled=
for f in $lua_files; do
    if out=$(luac -p "$f" 2>&1); then
        compiled="$compiled $f"
    else
        fail "[compile] $out"
    fi
done

# Rule: RogueUI.toc lists every .lua file, and every file it lists exists.
for f in $lua_files; do
    printf '%s\n' "$toc_files" | grep -qxF "$f" || fail "[toc] $f is not listed in RogueUI.toc"
done
for f in $toc_files; do
    [ -f "$f" ] || fail "[toc] RogueUI.toc lists $f, which does not exist"
done

# Rule: RogueUI.toc loads the layers bottom up, with the seal between the shared layers and the features.
layer() {
    case $1 in
        shared/data/*) echo 1 ;;
        shared/platform/*) echo 2 ;;
        shared/ui/*) echo 3 ;;
        shared/Seal.lua) echo 4 ;;
        features/*) echo 5 ;;
        dev/*) echo 6 ;;
        app/*) echo 7 ;;
        *) echo 0 ;;
    esac
}
layers="shared/data, shared/platform, shared/ui, shared/Seal.lua, features, dev, app"
prev=0
prev_file=
for f in $toc_files; do
    rank=$(layer "$f")
    if [ "$rank" -eq 0 ]; then
        fail "[order] RogueUI.toc lists $f, which is in none of the layers: $layers"
    elif [ "$rank" -lt "$prev" ]; then
        fail "[order] RogueUI.toc loads $f after $prev_file; the order is $layers"
    else
        prev=$rank
        prev_file=$f
    fi
done

# Rule: a pattern must not appear in any .lua file under the given folders.
forbid() {
    rule=$1
    why=$2
    pattern=$3
    shift 3
    for dir in "$@"; do
        [ -d "$dir" ] || continue
        hits=$(grep -rnE --include='*.lua' "$pattern" "$dir")
        [ -z "$hits" ] || fail "[$rule] $why:
$hits"
    done
}
ns='(^|[^A-Za-z0-9_.])ns'
forbid features "features register through ns.platform.Feature and never assign into ns" \
    "$ns(\.[A-Za-z_][A-Za-z0-9_]*|\[[^]]*\])+[[:space:]]*=([^=]|$)|function[[:space:]]+ns[.:]" features
forbid features "features never reach other features through ns.features" \
    "$ns(\.|\[.)features" features
forbid layers "shared/platform and shared/data sit below shared/ui and never reference ns.ui" \
    "$ns(\.|\[.)ui([^A-Za-z0-9_]|$)" shared/platform shared/data
forbid layers "shared/data sits below shared/platform and never references ns.platform" \
    "$ns(\.|\[.)platform([^A-Za-z0-9_]|$)" shared/data

# Rule: no file assigns a global outside allowed_globals.
allowed_names=$(printf '%s\n' "$allowed_globals" | awk 'NF { print $1 }')
for f in $compiled; do
    sets=$(luac -l -l -p "$f" | sed -n 's/.*\[\([0-9]*\)\][[:space:]]*SETTABUP.*; _ENV "\([^"]*\)".*/\1:\2/p')
    for set in $sets; do
        name=${set#*:}
        printf '%s\n' "$allowed_names" | grep -qxF "$name" ||
            fail "[globals] $f:${set%%:*} assigns the global $name; make it local, or add it to allowed_globals in tools/check.sh with the reason"
    done
done

if [ "$failures" -gt 0 ]; then
    echo "check.sh: $failures problem(s)" >&2
    exit 1
fi

# Rule: every smoke scenario passes with the whole addon loaded into the stub client.
"$root/tools/smoke/run.sh" || { echo "check.sh: a smoke scenario failed" >&2; exit 1; }

set -- $lua_files
echo "check.sh: ok, $# files"
