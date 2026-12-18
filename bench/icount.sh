#!/usr/bin/env bash
# Counts the INSTRUCTIONS executed, so as to tell a real cost from an effect of code placement.
#
# Why this tool: bench_all.sh's times vary by about 7 % with the address the compiler gives the
# opcode handlers, which all live in the single run_goto function, dispatching by computed goto.
# A 4 % regression is therefore undetectable there, and "it is the code layout" becomes a claim
# that can be neither checked nor refuted. The number of instructions executed, on the other
# hand, depends neither on the code's address nor on the cache: it measures the WORK. There are
# two readings, and only one calls for a fix:
#
#   instructions up      a real cost: the engine does more work.
#   instructions steady  placement: there is nothing to optimise, and freezing a favourable
#                        layout would be pointless, the next commit undoing it.
#
# Usage:
#   bash bench/icount.sh                        counts for ./build/ollin
#   bash bench/icount.sh <git-ref>              compares ./build/ollin with that commit
#   bash bench/icount.sh <git-ref> <other-ref>  compares two commits with each other
# A ref may also be the path of an engine binary (an experimental build, say), measured as it is.
#
# Sensitivity CHECKED: four comparisons added at the top of op_ADD, which the compiler cannot
# eliminate, come out at +0.61 % on fib — an overhead bench_all.sh's times would have drowned in
# their own noise. Beware when writing such a probe: contradictory tests
# (`v.is_range() && v.is_iterator()`) are removed at compile time and measure NOTHING, which
# would give the illusion of a blind tool.
#
# A commit passed as an argument is built in a throwaway worktree under /tmp, removed at the end.
# The scripts measured are SMALLER than those in bench/: callgrind slows execution about
# fiftyfold, and an instruction count needs no long series — being deterministic, one run is
# enough and gives the same figure every time.
set -uo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root" || exit 1

. bench/lib.sh
bench_init icount

# Three hot paths that stand apart: calls and conditional jumps (fib), a numeric arithmetic loop (loop), and maps
# with iteration (map); then a program shaped like a game (entities, cf. entities_script in lib.sh).
mkdir -p "$work/scripts"
cat > "$work/scripts/fib.ol" <<'EOF'
func fib(n)
    if n <= 1 then
        return n
    end
    return fib(n - 1) + fib(n - 2)
end
print(fib(24))
EOF
cat > "$work/scripts/loop.ol" <<'EOF'
var s = 0
for i = 1, 300000 do
    s += i
end
print(s)
EOF
cat > "$work/scripts/map.ol" <<'EOF'
var m = {}
for i = 1, 20000 do
    m["k" + i] = i
end
var t = 0
for k, v in m do
    t += v
end
print(t)
EOF
entities_script >"$work/scripts/entities.ol" || exit 1
scripts="fib loop map entities"

engines_from_args "$@"

# Every count at once, in parallel: callgrind counts are deterministic, so running them side by side changes nothing.
: >"$work/jobs"
for s in $scripts; do
    echo "$bin_b $work/scripts/$s.ol $work/b-$s.count" >>"$work/jobs"
    [ -n "$bin_a" ] && echo "$bin_a $work/scripts/$s.ol $work/a-$s.count" >>"$work/jobs"
done
count_all "$work/jobs" || exit 1

echo ""
if [ -z "$name_a" ]; then
    printf "  instructions executed — %s\n\n" "$name_b"
    printf "  %-8s %16s\n" "script" "instructions"
    for s in $scripts; do
        printf "  %-8s %16s\n" "$s" "$(cat "$work/b-$s.count")"
    done
    echo ""
    exit 0
fi

printf "  instructions executed — %s to %s\n" "$name_a" "$name_b"
printf "  (up means a real cost; steady means code placement, and nothing to optimise)\n\n"
printf "  %-8s %16s %16s %10s\n" "script" "$name_a" "$name_b" "delta"
for s in $scripts; do
    awk -v s="$s" -v a="$(cat "$work/a-$s.count")" -v b="$(cat "$work/b-$s.count")" \
        'BEGIN { printf "  %-8s %16d %16d %+9.2f%%\n", s, a, b, (b - a) / a * 100 }'
done
echo ""
