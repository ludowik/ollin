# Shared by the benchmark tools (bench_all.sh, icount.sh, opcost.sh): finding the engines and interpreters, building a
# commit in a throwaway worktree, counting the instructions a run executes. Sourced, not run.

# The engine of the working tree.
current_engine() {
    [ -x "./build/ollin" ] && echo "./build/ollin" || echo "./build/ollin.exe"
}

# The interpreters compared against are looked up in the PATH over an EXPLICIT list of names. No glob on binary names:
# `python3.[0-9]*` caught `python3.13-config`, which runs nothing, and the table came out empty.
first_present() {
    local name
    for name in "$@"; do
        if command -v "$name" >/dev/null 2>&1; then
            echo "$name"
            return 0
        fi
    done
    return 1
}

# The Lua interpreter, or nothing.
find_lua() {
    first_present lua5.4 lua5.3 lua54 lua || { [ -x "/c/Tools/lua/lua55.exe" ] && echo "/c/Tools/lua/lua55.exe"; } || true
}

# "Lua 5.4.6" for the interpreter given. The version is READ from it, never written by hand: the header of
# bench_all.sh announced "Lua 5.5" whatever version was measured.
lua_label() {
    echo "Lua $("$1" -v 2>&1 | head -1 | grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?' | head -1)"
}

parallel_jobs() {
    nproc 2>/dev/null || echo 4
}

# The tools below count instructions under valgrind; bench_all.sh, which only times, never calls them.
#   bench_init <tool name>   checks valgrind, sets $work (a scratch directory) and the cleanup of both, on exit.
# THIS run's worktrees carry the tool's name and the PID, and the cleanup removes only those: a prefix shared by every
# run would let a second run, started in parallel, destroy the first one's binaries in mid-measurement. The name
# cannot come from a variable filled by build_ref, which is called inside a command substitution, hence in a subshell
# — a list accumulated there would never reach this cleanup, and a worktree was indeed left behind.
bench_init() {
    if ! command -v valgrind >/dev/null 2>&1; then
        echo "valgrind is missing: sudo apt-get install -y valgrind"
        exit 1
    fi
    work=$(mktemp -d)
    prefix="/tmp/$1-$$-"
    trap bench_cleanup EXIT
}
bench_cleanup() {
    local w
    for w in $(git worktree list --porcelain | sed -n "s|^worktree $prefix|$prefix|p"); do
        git worktree remove --force "$w" >/dev/null 2>&1
    done
    rm -rf "$work"
}

# Builds a git ref in a throwaway worktree and prints the path of the binary.
build_ref() {
    local ref="$1"
    local sha
    sha=$(git rev-parse --short "$ref" 2>/dev/null) || {
        echo "unknown git ref: $ref" >&2
        return 1
    }
    local dir="$prefix$sha"
    # An `rm -rf` alone would leave git's own record behind, should a run be interrupted before
    # the trap, and `git worktree add` would then refuse a path it already knows, with a message
    # that explains nothing. So we unregister first, then wipe what is left.
    git worktree remove --force "$dir" >/dev/null 2>&1
    rm -rf "$dir"
    git worktree prune >/dev/null 2>&1
    git worktree add -q "$dir" "$sha" || return 1
    cmake -S "$dir" -B "$dir/build" -DCMAKE_BUILD_TYPE=Release -Wno-dev --log-level=ERROR >/dev/null 2>&1
    cmake --build "$dir/build" -j"$(parallel_jobs)" --target ollin >/dev/null 2>&1 || {
        echo "cannot build $ref" >&2
        return 1
    }
    echo "$dir/build/ollin"
}

# The engine an argument names: an executable file as it is (an experimental build, say), otherwise a git ref, built.
engine_for() {
    if [ -f "$1" ] && [ -x "$1" ]; then
        echo "$1"
    else
        build_ref "$1"
    fi
}

# What the arguments of a counting tool mean, the same for all of them:
#   (none)      the working tree's engine alone
#   <a>         <a> compared with the working tree's engine
#   <a> <b>     <a> compared with <b>
# Sets name_a and bin_a (both empty when there is nothing to compare with), name_b and bin_b.
engines_from_args() {
    name_a=""
    bin_a=""
    name_b="build/ollin"
    bin_b=$(current_engine)
    if [ $# -ge 1 ]; then
        name_a="$1"
        bin_a=$(engine_for "$1") || exit 1
    fi
    if [ $# -ge 2 ]; then
        name_b="$2"
        bin_b=$(engine_for "$2") || exit 1
    fi
}

# bench_entities.ol shrunk for counting: fewer objects and frames, and no clock, whose value printed would make the
# count vary from one run to the next. The SAME script is measured on every milestone of icount-history.json, past
# engines included. A reduction that no longer matches the file fails, rather than counting the whole benchmark,
# fifty times longer and no longer comparable.
entities_script() {
    local out line
    out=$(sed -e 's/^var COUNT = .*/var COUNT = 1000/' -e 's/^var FRAMES = .*/var FRAMES = 50/' -e '/cpuTime()/d' \
        -e 's/^printf(.*/print(acc)/' bench/bench_entities.ol)
    for line in 'var COUNT = 1000' 'var FRAMES = 50' 'print(acc)'; do
        if ! grep -qxF "$line" <<<"$out" || grep -q cpuTime <<<"$out"; then
            echo "bench/bench_entities.ol no longer has the lines entities_script shrinks" >&2
            return 1
        fi
    done
    echo "$out"
}

# The number of instructions <program> executes on <script>. Deterministic. A script that FAILS has no meaningful
# count: then nothing is printed on stdout, the program's last line of output goes to stderr, and the status is 1.
count_insns() {
    local out status
    out=$(valgrind --tool=callgrind --callgrind-out-file=/dev/null "$1" "$2" 2>&1)
    status=$?
    if [ $status -ne 0 ]; then
        echo "$2: $(echo "$out" | grep -v '^==' | tail -1)" >&2
        return 1
    fi
    echo "$out" | grep -oE "refs: *[0-9,]+" | tr -d ' ,' | sed 's/refs://'
}

# Runs, in parallel, the counts a file lists one per line as "<program> <script> <file the count goes to>". Fails,
# naming each script that failed, when any did.
count_all() {
    export -f count_insns
    xargs -P "$(parallel_jobs)" -L1 bash -c 'count_insns "$0" "$1" >"$2"' <"$1" 2>"$work/count_errors"
    if [ -s "$work/count_errors" ]; then
        echo "these programs fail, so their count would mean nothing:"
        sed 's/^/  /' "$work/count_errors"
        return 1
    fi
}
