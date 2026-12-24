#!/bin/bash
# DISASSEMBLER guard: `ollin --dump` must read every program of the suite, name every opcode, and say what an
# operand stands for.
#
# Why this guard exists: the dump is the instrument that shows what the compiler made of a script, and an instrument
# that nothing runs rots in silence — a new opcode printed as a number, an operand form read wrong. Three checks:
#   1. every script of the language suite dumps without an error and without an unresolved operand;
#   2. EVERY opcode of opcode.h appears in those dumps — so an opcode that the compiler no longer emits, or that no
#      test exercises, is reported here instead of living on as dead code in the dispatch loop;
#   3. on a small program, the annotations name the right constant, global, function and method, and the program is
#      compiled but NOT run (it ends on a failing assert).
set -u
here=$(dirname "$0")
root=$(cd "$here/.." && pwd)
cd "$root" || exit 2
. tests/lib.sh
require_binary

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fails=0
fail() {
    echo "FAIL $1"
    fails=$((fails + 1))
}

for f in $(pass_suite_files); do
    if ! "$OLLIN" --dump "$f" >>"$work/all.txt" 2>"$work/err.txt"; then
        fail "$f does not dump: $(head -1 "$work/err.txt")"
    fi
done
if grep -q "<no \|<opcode " "$work/all.txt"; then
    fail "unresolved operands: $(grep -m1 "<no \|<opcode " "$work/all.txt")"
fi

# The opcode is the third column of an instruction line: address, [line], opcode.
awk '$1 ~ /^[0-9]+$/ && NF >= 3 {print $3}' "$work/all.txt" | sort -u >"$work/seen.txt"
"$OLLIN" --opcodes | sort >"$work/all_ops.txt"
missing=$(comm -23 "$work/all_ops.txt" "$work/seen.txt" | tr '\n' ' ')
if [ -n "$missing" ]; then
    fail "opcodes that no test script makes the compiler emit: $missing"
fi
count=$(wc -l <"$work/all_ops.txt")

cat >"$work/sample.ol" <<'EOF'
class Point
    func init(x)
        self.x = x
    end
    func getX()
        return self.x
    end
end
func twice(n)
    var r = n * 2 ## two statements: a single `return` would be inlined, and no CALL_FUNC would name it
    return r
end
var handlers = {}
func handlers.key(k)
    return k
end
func down(n)
    if n > 0 then
        down(n - 1)
    end
end
var p = Point(1)
var answer = twice(p.x) + 40
switch answer
    case 1
        answer = 2
    case 2
        answer = 3
end
const CASE_LOW = 5
const CASE_HIGH = 6
func named(k)
    switch k
        case CASE_LOW
            return CASE_HIGH
        case CASE_HIGH
            return CASE_LOW
    end
end
assert(false, "the dump must not run the program")
EOF
if ! "$OLLIN" --dump "$work/sample.ol" >"$work/sample.txt" 2>&1; then
    fail "the sample program does not dump (or was run): $(head -1 "$work/sample.txt")"
fi
expect() {
    grep -qE "$2" "$work/sample.txt" || fail "$1: no line matches /$2/"
}
expect "function header" '^function [0-9]+ twice  \(1 parameter, '
expect "method header" '^function [0-9]+ Point\.getX  \(1 parameter, '
expect "constant of an ADDK" 'ADDK .*; 40$'
expect "field name of a GET_INDEXK" 'GET_INDEXK .*; "x"$'
expect "global of a LOAD_GLOBAL" 'LOAD_GLOBAL .*; assert$'
expect "callee of a CALL_FUNC" 'CALL_FUNC .*; function [0-9]+ twice$'
# A recursive function declared after a top-level var, naming none of them: its own calls are direct.
expect "recursion after a top-level var" 'CALL_FUNC .*; function [0-9]+ down$'
expect "class of a NEW_CLASS" 'NEW_CLASS .*; class "Point"$'
expect "function defined on a field" '^function [0-9]+ handlers\.key  \(1 parameter, '
expect "jump over a body" 'JUMP .*; skips function [0-9]+ twice$'
# Constants are values, not variables to capture: the switch gets its table and the function no upvalue.
expect "constants of an enclosing scope" '^function [0-9]+ named  \(1 parameter, .* 0 upvalues\)'
expect "switch table on constants" 'SWITCH .*: 5\.\.6 -> '
expect "switch table" 'SWITCH .*; table 0: 1\.\.2 -> [0-9]+ [0-9]+, else ->[0-9]+, not a number ->[0-9]+$'

if [ $fails -eq 0 ]; then
    echo "OK  $count opcodes, all emitted by the suite; annotations checked"
    exit 0
fi
exit 1
