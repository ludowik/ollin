#!/bin/bash
# What ONE operation costs, in machine instructions — the unit a change to the VM is judged in.
#
#   bash bench/opcost.sh                 ./build/ollin, with Lua beside it when it is installed
#   bash bench/opcost.sh <a>             <a> compared with ./build/ollin
#   bash bench/opcost.sh <a> <b>         <a> compared with <b>
# An engine is a git ref (built in a throwaway worktree, removed at the end) or the path of an engine binary.
# ONLY=<regex> keeps the operations whose name matches; N=<count> sets the turns of each loop (default 100000).
#
# Each operation is one statement, run N times in a loop of a function, among locals that every operation shares.
# Its cost is the instructions the loop executes, minus those of the same loop around a baseline statement — by
# default an empty body —, divided by N. Each program is also run for ZERO turns and that count subtracted: the two
# programs differ in their text, hence in what compiling them costs, and that difference would otherwise be spread
# over the turns. The figure is deterministic (callgrind), so a change of one instruction per operation shows.
#
# What the figure is NOT: a time. It ignores caches and branch prediction, so a cost that drops while the time does
# not move is placement (cf. CLAUDE.md, « Commande perf »). And it is the cost IN THIS CONTEXT: a statement that
# keeps the loop variable from being aliased (an `if` in the body, say) carries the copy of `i` that this costs.
# The Lua column runs the same statements written in Lua: a reference, not a target to match line by line. Its cost
# for an operation that allocates moves a little with N, Lua's collector being paced by allocation.
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root" || exit 2
. bench/lib.sh
bench_init opcost

N=${N:-100000}
ONLY=${ONLY:-}

# name | Ollin statement | baseline (empty: an empty body; @zero: none, the cost of a turn itself) | Lua statement,
# when it is not written as in Ollin. A baseline is written so that it reads the same in both languages.
ops=(
    "loop turn||@zero|"
    "add a constant|x = a + 1||"
    "add two locals|x = a + b||"
    "modulo a constant|x = a % 7||"
    "float multiply|y = f * 1.0001||"
    "compare and branch|if a < b then x = 1 end||"
    "compare strings|if str == s then x = 1 end||"
    "compare strings, <>|if str <> s then x = 1 end||if str ~= s then x = 1 end"
    "copy an object|o2 = o||"
    "read an upvalue|x = TOP||"
    "read a global|x = G||"
    "read an array|x = arr[k]||"
    "write an array|arr[k] = i||"
    "read a field|x = o.x||"
    "read a field, many objects|x = objs[i % 1000 + 1].x|x = objs[i % 1000 + 1]|"
    "write a field|o.x = i||"
    "call a function|x = add1(a)||"
    "call a recursive function|x = rec(1)||"
    "call a closure|x = clo(a)||"
    "call a method|x = o.getX()||x = o:getX()"
    "call a builtin|y = math.sin(f)||"
    "new instance|o2 = Point(i, i)||o2 = Point.new(i, i)"
    "new map|m = {x: i, y: i}||m = {x = i, y = i}"
    "new array|v = [i, i, i]||v = {i, i, i}"
    "string interpolation|s = \"v={i}\"||s = \"v=\" .. i"
    "string concatenation|s = str + \"x\"||s = str .. \"x\""
    "create a closure|clo2 = func(n) return n + c end||clo2 = function(n) return n + c end"
)

# gen_ol / gen_lua <statement> <turns>: the program, on stdout.
gen_ol() {
    cat <<EOF
class Point
    func init(x, y)
        self.x = x
        self.y = y
    end
    func getX()
        return self.x
    end
end
func add1(n)
    return n + 1
end
func rec(n)
    if n == 0 then
        return 0
    end
    return rec(n - 1)
end
global G = 1
var TOP = 1
func bench()
    var a, b, k, x, y, f = 1, 2, 5, 0, 0, 1.5
    var str, s = "abc", ""
    var o = Point(1, 2)
    var o2, m, v, clo2 = o, nil, nil, nil
    var c = 1
    var clo = func(n) return n + c end
    var arr = []
    var objs = []
    for j = 1, 1000 do
        arr.push(j)
        objs.push(Point(j, j))
    end
    for i = 1, $2 do
        $1
    end
end
bench()
EOF
}

gen_lua() {
    cat <<EOF
local Point = {}
Point.__index = Point
function Point.new(x, y) return setmetatable({x = x, y = y}, Point) end
function Point:getX() return self.x end
local function add1(n) return n + 1 end
local function rec(n) if n == 0 then return 0 end return rec(n - 1) end
G = 1
local TOP = 1
local function bench()
    local a, b, k, x, y, f = 1, 2, 5, 0, 0, 1.5
    local str, s = "abc", ""
    local o = Point.new(1, 2)
    local o2, m, v, clo2 = o, nil, nil, nil
    local c = 1
    local clo = function(n) return n + c end
    local arr, objs = {}, {}
    for j = 1, 1000 do
        arr[j] = j
        objs[j] = Point.new(j, j)
    end
    for i = 1, $2 do
        $1
    end
end
bench()
EOF
}

# The columns, as "id|label|program|language", and what the third column says: the change from the first engine to
# the second (delta), how many times Lua's cost (ratio), or nothing (single).
engines_from_args "$@"
if [ -n "$bin_a" ]; then
    engines=("a|$name_a|$bin_a|ol" "b|$name_b|$bin_b|ol")
    mode=delta
else
    engines=("b|$name_b|$bin_b|ol")
    mode=single
    lua=$(find_lua)
    if [ -n "$lua" ]; then
        engines+=("l|$(lua_label "$lua")|$lua|lua")
        mode=ratio
    fi
fi

# program <id> <program> <language> <statement> <turns>: writes the script, under a name taken from its content, and
# queues its count once — a baseline shared by many operations is counted once. Prints the file of the count.
program() {
    local text key
    text=$("gen_$3" "$4" "$5")
    key="$1-$(echo "$text" | md5sum | cut -c1-16)"
    if [ ! -f "$work/$key.$3" ]; then
        echo "$text" >"$work/$key.$3"
        echo "$2 $work/$key.$3 $work/$key.count" >>"$work/jobs"
    fi
    echo "$work/$key.count"
}

# For each operation and engine, the four counts its cost is made of: statement over N turns and over none, then the
# same for its baseline ("-" when there is none).
: >"$work/jobs"
: >"$work/plan"
selected=()
for idx in "${!ops[@]}"; do
    IFS='|' read -r name ol_stmt base lua_stmt <<<"${ops[$idx]}"
    if [ -n "$ONLY" ] && ! [[ $name =~ $ONLY ]]; then
        continue
    fi
    selected+=("$idx")
    for e in "${engines[@]}"; do
        IFS='|' read -r id _ bin lang <<<"$e"
        stmt=$ol_stmt
        [ "$lang" = lua ] && [ -n "$lua_stmt" ] && stmt=$lua_stmt
        counts="$(program "$id" "$bin" "$lang" "$stmt" "$N") $(program "$id" "$bin" "$lang" "$stmt" 0)"
        if [ "$base" = "@zero" ]; then
            counts+=" - -"
        else
            counts+=" $(program "$id" "$bin" "$lang" "$base" "$N") $(program "$id" "$bin" "$lang" "$base" 0)"
        fi
        echo "$id $idx $counts" >>"$work/plan"
    done
done
if [ ${#selected[@]} -eq 0 ]; then
    echo "no operation matches ONLY=$ONLY"
    exit 1
fi
count_all "$work/jobs" || exit 1

# cost <id> <idx>: instructions per operation, one decimal.
cost() {
    local s_n s_0 b_n b_0
    read -r s_n s_0 b_n b_0 < <(grep "^$1 $2 " "$work/plan" | cut -d' ' -f3-)
    awk -v sn="$(cat "$s_n")" -v s0="$(cat "$s_0")" \
        -v bn="$([ "$b_n" = - ] && echo 0 || cat "$b_n")" -v b0="$([ "$b_0" = - ] && echo 0 || cat "$b_0")" \
        -v n="$N" 'BEGIN { printf "%.1f", ((sn - s0) - (bn - b0)) / n }'
}

ids=()
labels=()
for e in "${engines[@]}"; do
    IFS='|' read -r id label _ _ <<<"$e"
    ids+=("$id")
    labels+=("$label")
done
echo ""
printf "  instructions per operation (%s turns)\n\n" "$N"
if [ $mode = single ]; then
    printf "  %-28s %12s\n" "operation" "${labels[0]}"
else
    printf "  %-28s %14s %14s %9s\n" "operation" "${labels[0]}" "${labels[1]}" "$mode"
fi
for idx in "${selected[@]}"; do
    IFS='|' read -r name _ <<<"${ops[$idx]}"
    first=$(cost "${ids[0]}" "$idx")
    if [ $mode = single ]; then
        printf "  %-28s %12s\n" "$name" "$first"
        continue
    fi
    second=$(cost "${ids[1]}" "$idx")
    if [ $mode = delta ]; then
        third=$(awk -v a="$first" -v b="$second" 'BEGIN { printf "%+.1f", b - a }')
    else
        third=$(awk -v a="$first" -v b="$second" 'BEGIN { if (b > 0) printf "x%.2f", a / b; else printf "-" }')
    fi
    printf "  %-28s %14s %14s %9s\n" "$name" "$first" "$second" "$third"
done
echo ""
