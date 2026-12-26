#!/bin/sh
# Checks the code rules from docs/ARCHITECTURE.md, then runs the smoke scenarios and the violation self-test.
# Prints every broken rule and exits non-zero if there is one.
# Usage: tools/check.sh [--static]   With --static it checks the code rules only; tools/violations/run.sh uses it.
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root" || exit 1
static=
[ "${1:-}" = --static ] && static=1

# Globals the addon may assign, one per line: the name, then why it must be global.
allowed_globals='
UltimateRogueUIDB       SavedVariables in UltimateRogueUI.toc
SLASH_ULTIMATEROGUEUI1  the client finds /uri through it
SLASH_ULTIMATEROGUEUI2  the client finds /rui, the old command, through it
'

# What a file may reach through ns, by layer: ns.<part> for the parts at or below its own layer. The longest
# matching path wins. shared/Seal.lua seals ns, so it alone handles ns as a whole.
ns_parts='
shared/data/      data
shared/platform/  data,platform
shared/ui/        data,platform,ui
shared/Seal.lua   *
features/         data,platform,ui
dev/              data,platform,ui
app/              data,platform,ui
'

# Names no file may use as a global, a field or a string. Each reaches globals or ns around the rules below:
# _G and getfenv reach any global, rawset writes past the seal, load and loadstring run code no rule has read.
escapes='_G getfenv setfenv getglobal setglobal rawset loadstring load loadfile dofile debug'

command -v luac >/dev/null || { echo "check.sh: luac not found, install it with: brew install lua" >&2; exit 1; }
command -v lua >/dev/null || { echo "check.sh: lua not found, install it with: brew install lua" >&2; exit 1; }

failures=0
fail() {
    echo "check.sh: $*" >&2
    failures=$((failures + 1))
}
nl='
'

# Files git knows or would add, so ignored folders such as agent worktrees under .claude/ stay out. Outside git, as in
# the copies tools/violations/run.sh checks, every .lua file counts.
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    lua_files=$(git ls-files --cached --others --exclude-standard -- '*.lua' | grep -v '^tools/' | sort)
else
    lua_files=$(find . -name '*.lua' | sed 's|^\./||' | grep -v '^tools/' | sort)
fi
toc_files=$(grep -v '^#' UltimateRogueUI.toc | tr -d '\r' | tr '\\' '/' | sed 's/[[:space:]]*$//' | grep -v '^$')

# Rule: every file compiles. One luac run for all of them; if it fails, one per file names every broken file.
if luac -p $lua_files 2>/dev/null; then
    compiled=$lua_files
else
    compiled=
    for f in $lua_files; do
        if out=$(luac -p "$f" 2>&1); then
            compiled="$compiled $f"
        else
            fail "[compile] $out"
        fi
    done
fi

# Rule: UltimateRogueUI.toc lists every .lua file, and every file it lists exists.
for f in $(printf '%s\n' "$lua_files" | grep -vxF "$toc_files"); do
    fail "[toc] $f is not listed in UltimateRogueUI.toc"
done
for f in $toc_files; do
    [ -f "$f" ] || fail "[toc] UltimateRogueUI.toc lists $f, which does not exist"
done

# Rule: UltimateRogueUI.toc loads the layers bottom up, with the seal between the shared layers and the features.
layers="shared/data, shared/platform, shared/ui, shared/Seal.lua, features, dev, app"
prev=0
prev_file=
for f in $toc_files; do
    case $f in
        shared/data/*) rank=1 ;;
        shared/platform/*) rank=2 ;;
        shared/ui/*) rank=3 ;;
        shared/Seal.lua) rank=4 ;;
        features/*) rank=5 ;;
        dev/*) rank=6 ;;
        app/*) rank=7 ;;
        *) rank=0 ;;
    esac
    if [ "$rank" -eq 0 ]; then
        fail "[order] UltimateRogueUI.toc lists $f, which is in none of the layers: $layers"
    elif [ "$rank" -lt "$prev" ]; then
        fail "[order] UltimateRogueUI.toc loads $f after $prev_file; the order is $layers"
    else
        prev=$rank
        prev_file=$f
    fi
done
printf '%s\n' "$toc_files" | grep -qxF shared/Seal.lua || fail "[order] UltimateRogueUI.toc does not load shared/Seal.lua"

# Rule: a file reaches ns only as ns.<part>, for the parts ns_parts gives its layer. ns as a whole, an alias of it,
# ns[...] or ns handed to a function such as rawset or setmetatable would hide what the file reaches.
ns_rules=$(printf '%s\n' "$ns_parts" | awk 'NF == 2 { print $1 "=" $2 }')
out=$(lua tools/ns-uses.lua $ns_rules -- $compiled) ||
    fail "[ns] a file reaches ns other than as ns.<part> for its layer (see ns_parts in tools/check.sh):
$out"

# Rule: features never write into ns or the shared tables they hold. The seal refuses such a write when it runs;
# this catches it in code the smoke scenarios never reach.
hits=$(grep -rnE --include='*.lua' \
    "(^|[^A-Za-z0-9_.:])(ns|ui|platform|data)(\.[A-Za-z_][A-Za-z0-9_]*|\[[^]]*\])+[[:space:]]*=([^=]|$)|function[[:space:]]+(ns|ui|platform|data)[.:]" \
    features)
[ -z "$hits" ] || fail "[features] features never write into ns or the shared tables they hold as ui, platform and data:
$hits"

# The rules below read what luac lists for every compiled file: each global the file assigns, each watched name it
# uses as a global, a field or a string, and each line with a string constant that is not plain ASCII. luac lists
# every such name and string among a function's constants, so an alias or a bracket does not hide one, and comments
# never reach the listing. luac writes each byte above 127 as an escape, \128 to \255, and a backslash as \\.
# Each fact is "set <file> <line> <global>", "use <file> <line> <name>" or "text <file> <line> -".
facts=$(luac -l -l -p $compiled | WATCHED="$escapes UltimateRogueUIDB Store EnableAll" awk '
    BEGIN { n = split(ENVIRON["WATCHED"], w, " "); for (i = 1; i <= n; i++) watched[w[i]] = 1 }
    /^(main|function) </ { file = $0; sub(/^(main|function) </, "", file); sub(/:[0-9]+,[0-9]+>.*$/, "", file); next }
    /^\t[0-9]+\t\[[0-9]+\]\t/ {
        line = $2
        gsub(/[][]/, "", line)
        c = index($0, "; ")
        if (!c) next
        comment = substr($0, c + 2)
        plain = comment
        gsub(/\\\\/, "", plain)
        if (plain ~ /\\(12[89]|1[3-9][0-9]|2[0-5][0-9])/ && !((file, line) in texted)) {
            texted[file, line] = 1
            textFile[file] = 1
            print "text", file, line, "-"
        }
        if ($3 == "SETTABUP" && comment ~ /^_ENV "/) {
            name = comment
            sub(/^_ENV "/, "", name)
            sub(/".*$/, "", name)
            print "set", file, line, name
        }
        while (match(comment, /"[^"]*"/)) {
            s = substr(comment, RSTART + 1, RLENGTH - 2)
            if ((s in watched) && !((file, s) in first)) first[file, s] = line
            comment = substr(comment, RSTART + RLENGTH)
        }
        next
    }
    /^\t[0-9]+\tS\t"/ {
        s = $0; sub(/^\t[0-9]+\tS\t"/, "", s); sub(/"$/, "", s)
        if (s in watched) used[file, s] = 1
        gsub(/\\\\/, "", s)
        if (s ~ /\\(12[89]|1[3-9][0-9]|2[0-5][0-9])/) wide[file] = 1
    }
    END {
        for (k in used) { split(k, p, SUBSEP); print "use", p[1], ((k in first) ? first[k] : "?"), p[2] }
        for (f in wide) if (!(f in textFile)) print "text", f, "?", "-"
    }
' | sort)
allowed_names=" $(printf '%s\n' "$allowed_globals" | awk 'NF { printf "%s ", $1 }')"
old_ifs=$IFS
IFS=$nl
for fact in $facts; do
    IFS=$old_ifs
    set -- $fact
    kind=$1 f=$2 at="$2:$3" name=$4
    case $kind:$name in
        # Rule: no file assigns a global outside allowed_globals.
        set:*)
            case $allowed_names in
                *" $name "*) ;;
                *) fail "[globals] $at assigns the global $name; make it local, or add it to allowed_globals in tools/check.sh with the reason" ;;
            esac
            ;;
        # Rule: UltimateRogueUIDB belongs to shared/platform/Store.lua. dev/Probe.lua keeps its results in UltimateRogueUIDB.probe, dev/Errors.lua
        # Ultimate Rogue UI's errors in UltimateRogueUIDB.errors.
        use:UltimateRogueUIDB)
            case $f in
                shared/platform/Store.lua | dev/*) ;;
                *) fail "[UltimateRogueUIDB] $at uses UltimateRogueUIDB; only shared/platform/Store.lua reads and writes it, and a feature gets its own db" ;;
            esac
            ;;
        # Rule: a feature keeps its settings in its db. Store and EnableAll are for app, the registry, the theme and the anchors.
        use:Store | use:EnableAll)
            case $f in
                features/*) fail "[features] $at uses $name; a feature keeps its settings in db and never calls Store or EnableAll" ;;
            esac
            ;;
        # Rule: every string constant is plain ASCII, so UI text is English. Themes set fonts by file, such as
        # Fonts\ARIALN.TTF, and on an English client those have no Cyrillic glyphs: such text draws as boxes.
        text:*) fail "[ascii] $at has a string that is not plain ASCII; UI text is English, because the fonts themes set by file draw no Cyrillic on an English client" ;;
        # Rule: no file uses an escape hatch. app/Bindings.lua alone writes _G: the Key Bindings window names a binding
        # by the global BINDING_NAME_ and its command, and a click's command holds a space and a colon.
        use:_G)
            case $f in
                app/Bindings.lua) ;;
                *) fail "[escape] $at uses $name, which reaches globals or ns around these rules" ;;
            esac
            ;;
        use:*) fail "[escape] $at uses $name, which reaches globals or ns around these rules" ;;
    esac
    IFS=$nl
done
IFS=$old_ifs

if [ "$failures" -gt 0 ]; then
    echo "check.sh: $failures problem(s)" >&2
    exit 1
fi
set -- $lua_files
[ -n "$static" ] && { echo "check.sh: code rules ok, $# files"; exit 0; }

# Rule: every smoke scenario passes with the whole addon loaded into the stub client.
"$root/tools/smoke/run.sh" || { echo "check.sh: a smoke scenario failed" >&2; exit 1; }

# Rule: every known violation still breaks the check. A rule that stops catching one fails here.
"$root/tools/violations/run.sh" || { echo "check.sh: a known violation got through the checks" >&2; exit 1; }

echo "check.sh: ok, $# files"
