#!/bin/bash
# Guards what an error nothing catches prints: its line, then the calls that led there (src/call_trace.cpp), through what hides
# them: a call written in place by the compiler, a native function, a coroutine, a constructor, an operator.
set -u
cd "$(dirname "$0")/.." || exit 2
OLLIN=$(realpath "${OLLIN:-./build/ollin}")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work" || exit 2
mkdir lib
cat > lib/tools.ol <<'EOP'
func half(x) return x / 2 end
func twice(x) return half(x) * 2 end
func run(f)
    f()
end
EOP
cat > base.ol <<'EOP'
import "lib/tools.ol"
class Ship
    func init(x)
        self.x = twice(x)
    end
    func __str()
        return self.name.len()
    end
    func __add(other)
        return self.nope.x
    end
end
func build(x)
    return Ship(x)
end
func down(n)
    if n == 0 then
        throw "bottom"
    end
    down(n - 1)
end
EOP
fails=0
# $1 what it shows, $2 the lines that follow base.ol (the first is line 22), $3 the whole output expected.
check() {
    { cat base.ol; echo "$2"; } > p.ol
    local got
    got=$("$OLLIN" p.ol 2>&1)
    if [ "$got" != "$3" ]; then
        echo "FAIL $1"
        diff <(echo "$3") <(echo "$got") | sed 's/^/     /'
        fails=$((fails + 1))
    fi
}

check "no call, no trace" 'nope()' 'p.ol:22: undefined: nope'

check "calls written in place, a constructor, another file" 'run(func() build(nil) end)' \
'lib/tools.ol:1: runtime: expected number, got nil
    in half, called at lib/tools.ol:2
    in twice, called at p.ol:4
    in Ship.init, called at p.ol:14
    in build, called at p.ol:22
    in <lambda>, called at lib/tools.ol:4
    in run, called at p.ol:22'

check "a call written in place at the top level" 'print(half(nil))' \
'lib/tools.ol:1: runtime: expected number, got nil
    in half, called at p.ol:22'

check "native functions in between" 'var list = [1]
func each()
    list.map(func(v) print("{Ship(v)}") end)
end
each()' \
"p.ol:7: cannot index nil with field 'len'
    in Ship.__str, called at p.ol:24
    in <lambda>, called at p.ol:24
    in each, called at p.ol:26"

check "an operator" 'var s = Ship(1)
s += s' \
"p.ol:10: cannot index nil with field 'x'
    in Ship.__add, called at p.ol:23"

check "a coroutine resumed by another" 'var inner = coroutine.create(func()
    yield 1
    build(nil)
end)
var outer = coroutine.create(func()
    coroutine.resume(inner)
    coroutine.resume(inner)
end)
run(func() coroutine.resume(outer) end)' \
'lib/tools.ol:1: runtime: expected number, got nil
    in half, called at lib/tools.ol:2
    in twice, called at p.ol:4
    in Ship.init, called at p.ol:14
    in build, called at p.ol:24
    in <lambda>, called at p.ol:28
    in <lambda>, called at p.ol:30
    in <lambda>, called at lib/tools.ol:4
    in run, called at p.ol:30'

ten=$(yes '    in down, called at p.ol:20' | head -10)
check "a long recursion is cut in the middle" 'down(20)' \
"p.ol:18: unhandled exception: bottom
$ten
    ... 8 more calls
    in down, called at p.ol:20
    in down, called at p.ol:20
    in down, called at p.ol:22"

check "a caught error is its message alone" 'try run(func() build(nil) end) catch e print(e) end
var list = [1]
try list.map(func(v) build(nil) end) catch e print(e) end' \
'runtime: expected number, got nil
runtime: expected number, got nil'

[ "$fails" -eq 0 ] && echo "call trace OK"
exit "$fails"
