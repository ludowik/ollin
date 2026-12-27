#!/bin/bash
# DEBUGGER guard: drives the debug engine without a browser (src/debugger.h) through its standard input.
#   1. breakpoints, steps, the variables and the call stack, on tests/debugger_program.ol;
#   2. the language suite gives the same result in that engine: its extra instructions change nothing a program sees.
# It builds in the directory of the binary under test.
set -u
OLLIN=${OLLIN:-./build/ollin}
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root" || exit 2
. tests/lib.sh
build=$(dirname "$OLLIN")
log=$(mktemp)
trap 'rm -f "$log"' EXIT
if ! cmake --build "$build" --target ollin_debug >"$log" 2>&1; then
    echo "FAIL the debug engine does not build"
    tail -15 "$log"
    exit 1
fi
fails=0
python3 tests/debugger_scenarios.py "$build/ollin_debug" || fails=1
for f in $(pass_suite_files); do
    if ! out=$(echo run | "$build/ollin_debug" "$f" 2>&1); then
        echo "FAIL $f in the debug engine: $(echo "$out" | tail -1)"
        fails=1
    fi
done
[ $fails -eq 0 ] && echo "OK   debugger"
exit $fails
