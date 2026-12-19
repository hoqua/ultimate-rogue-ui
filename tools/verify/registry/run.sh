#!/bin/sh
# Model-checks the feature registry (FeatureRegistry.tla) with TLC: every order of a few toggles, settings changes,
# combats, gate events and OnEnable/OnDisable failures, for a protected feature with a secure button (weapons,
# lockpick) and for a plain one (every other feature). Each property runs on its own, so one finding does not hide
# the others. Prints one line per check and exits non-zero on a failure that is not a known finding.
# Usage: tools/verify/registry/run.sh            the real code
#        tools/verify/registry/run.sh --mutants  each broken variant must be caught; exits non-zero if one is not
# Needs Java 11 or later. The first run downloads tla2tools.jar v1.7.4 into ~/.cache/rogueui-verify and checks its hash.
set -u
here=$(cd "$(dirname "$0")" && pwd)

VERSION=1.7.4
SHA256=936a262061c914694dfd669a543be24573c45d5aa0ff20a8b96b23d01e050e88
cache="${XDG_CACHE_HOME:-$HOME/.cache}/rogueui-verify/tla-$VERSION"
jar="$cache/tla2tools.jar"

command -v java >/dev/null || { echo "verify: java not found, install it with: brew install openjdk" >&2; exit 2; }
if [ ! -f "$jar" ]; then
    mkdir -p "$cache"
    curl -sSfL -o "$jar.part" "https://github.com/tlaplus/tlaplus/releases/download/v$VERSION/tla2tools.jar" ||
        { echo "verify: could not download tla2tools.jar v$VERSION" >&2; exit 2; }
    mv "$jar.part" "$jar"
fi
got=$(shasum -a 256 "$jar" | cut -d' ' -f1)
[ "$got" = "$SHA256" ] || { echo "verify: $jar has hash $got, expected $SHA256; delete it to fetch again" >&2; exit 2; }

work=$(mktemp -d) || exit 2
trap 'rm -rf "$work"' EXIT
cp "$here/FeatureRegistry.tla" "$work/"
(cd "$work" && java -cp "$jar" pcal.trans -nocfg FeatureRegistry.tla >translate.log 2>&1) ||
    { echo "verify: the PlusCal in FeatureRegistry.tla does not translate:" >&2; tail -5 "$work/translate.log" >&2; exit 2; }

# The bound: every behavior with at most this many of each event. About 0.5 million states for the protected config.
BOUND='MaxToggles = 3 MaxSettings = 1 MaxCombats = 2 MaxGateEvents = 2 MaxFailures = 2'

# Properties that fail on the real code and are reported, not hidden: name and one line on what it found.
KNOWN='OneStepPerDrain'

# check <config name> <Protected> <HasButton> <Mutant> <invariant>; prints PASS, FINDING or FAIL and keeps the trace.
check() {
    name=$1 protected=$2 button=$3 mutant=$4 inv=$5
    cfg="$work/$name-$inv.cfg"
    printf 'SPECIFICATION Spec\nCONSTANTS defaultInitValue = defaultInitValue Protected = %s HasButton = %s %s Mutant = "%s"\nINVARIANT %s\n' \
        "$protected" "$button" "$BOUND" "$mutant" "$inv" >"$cfg"
    out="$work/$name-$inv.out"
    (cd "$work" && java -XX:+UseParallelGC -cp "$jar" tlc2.TLC -deadlock -workers auto -config "$cfg" \
        -metadir "$work/meta-$name-$inv" FeatureRegistry.tla >"$out" 2>&1)
    states=$(grep -o '[0-9]* distinct states found' "$out" | tail -1 | cut -d' ' -f1)
    if grep -q 'No error has been found' "$out"; then
        echo "PASS     $name $inv ($states states)"
        return 0
    elif grep -q "Invariant $inv is violated" "$out"; then
        mkdir -p "$here/traces"
        cp "$out" "$here/traces/$name-$inv.txt"
        echo "VIOLATED $name $inv: trace in tools/verify/registry/traces/$name-$inv.txt"
        return 1
    else
        echo "ERROR    $name $inv: TLC did not finish, see below" >&2
        tail -20 "$out" >&2
        return 2
    fi
}

rm -rf "$here/traces"
failed=0
if [ "${1:-}" = "--mutants" ]; then
    # Each broken variant of the Lua, and the property that must catch it.
    for pair in start-over-leftovers:NoStartOverLeftovers protected-runs-in-combat:ProtectedNeverInCombat \
        stop-keeps-button-armed:ButtonDeadWhenStopped no-retry:NeverStuck; do
        mutant=${pair%%:*} inv=${pair#*:}
        if check "mutant-$mutant" TRUE TRUE "$mutant" "$inv" >/dev/null; then
            echo "MISSED   mutant $mutant: $inv still holds, the check has no teeth here"
            failed=1
        else
            echo "CAUGHT   mutant $mutant by $inv"
        fi
    done
    exit $failed
fi

for inv in ProtectedNeverInCombat NoStartOverLeftovers NoStartAsleep ButtonDeadWhenStopped NeverStuck OneStepPerDrain; do
    check protected TRUE TRUE none "$inv"
    status=$?
    case " $KNOWN " in *" $inv "*) [ $status -eq 1 ] && { echo "         (known finding, see the skill)"; continue; } ;; esac
    [ $status -eq 0 ] || failed=1
done
for inv in NoStartOverLeftovers NoStartAsleep NeverStuck OneStepPerDrain; do
    check plain FALSE FALSE none "$inv" || failed=1
done
exit $failed
