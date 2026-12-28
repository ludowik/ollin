"""The scenarios of tests/check_debugger.sh: a list of commands, and what each stop must be."""
import json
import os
import subprocess
import sys

NAME = "debugger_program.ol"


def drive(breakpoints, commands, before=(), name=NAME):
    """The messages of the debugger, and the end of what the program did."""
    by_file = breakpoints if isinstance(breakpoints, dict) else {name: breakpoints}
    lines = ["breakpoints " + json.dumps(by_file), *before, "run", *commands]
    run = subprocess.run([os.path.abspath(sys.argv[1]), name], input="\n".join(lines) + "\n", capture_output=True, text=True,
                         cwd="tests", timeout=20)
    assert run.returncode == 0, run.stderr
    return [json.loads(line) for line in run.stdout.splitlines() if line.startswith("{")]


def where(message):
    """`function:line` of each call, innermost first."""
    return " ".join("%s:%d" % (f["name"], f["line"]) for f in message["frames"])


def variables(message, title):
    for scope in message["scopes"]:
        if scope["title"] == title:
            return {v["name"]: v["text"] for v in scope["variables"]}
    return {}


fails = 0


def check(what, got, wanted):
    global fails
    if got != wanted:
        fails += 1
        print("FAIL %s\n     got    %r\n     wanted %r" % (what, got, wanted))


def stops(what, breakpoints, commands, wanted, before=()):
    got = drive(breakpoints, commands, before)
    check(what, [where(m) for m in got if "frames" in m], wanted)
    return got


m = stops("a breakpoint, at each call, and the way out", [12], ["continue", "out", "over", "into", "breakpoints {}", "continue"],
          ["add:12 program:16", "add:12 program:16", "program:16", "add:12 program:16", "add:13 program:16"])
check("the reason of a stop", [s["reason"] for s in m if "frames" in s],
      ["breakpoint", "breakpoint", "step", "breakpoint", "step"])
check("the variables of a function, before its first line", variables(m[0], "Function"), {"a": "1", "b": "10"})
check("a variable declared since", variables(m[4], "Function"), {"a": "3", "b": "10", "sum": "13"})
check("the program's variables seen from a function", variables(m[1], "Program"),
      {"list": "of 3", "total": "11", "ball": "Ball", "co": "nil"})
check("the globals, without what the engine declares", variables(m[0], "Globals")["score"], "3")

stops("a line without a statement stops at the next", [11], ["breakpoints {}", "continue"], ["add:12 program:16"])
stops("a pause asked before the start", [], ["over", "into", "into", "into", "over", "over", "continue"],
          ["program:2", "program:3", "program:4", "program:10", "Ball.init:7 program:10", "program:15", "program:16"], ["pause"])
stops("a function that a native one calls", [19], ["breakpoints {}", "out", "over"],
      ["<lambda>:19 program:18", "program:25", "program:26"])
stops("a coroutine, and what follows its yield", [22], ["over", "into", "breakpoints {}", "continue"], ["count:22", "program:27", "count:23"])
stops("a loop written on one line", [28], ["over", "over", "breakpoints {}", "continue"],
          ["program:28", "program:28", "program:28"])
stops("a breakpoint on it stops once a turn", [28], ["continue"] * 3, ["program:28"] * 3)
stops("line after line, without entering a function nor a coroutine", [16], ["breakpoints {}"] + ["over"] * 11 + ["continue"],
      ["program:%d" % n for n in (16, 16, 16, 18, 25, 26, 27, 28, 28, 28, 32, 33)])
stops("an error caught", [30], ["over", "over", "continue"], ["fails:30 program:33", "program:35", "setup:38"])
m = stops("a function called after the top level", [38], ["over", "over", "over", "continue"],
          ["setup:38", "setup:39", "setup:40", "setup:41"])
check("a captured variable the program ended with", variables(m[0], "Function"), {"ball": "Ball", "list": "of 3", "total": "34"})
check("the same once it is written", variables(m[3], "Function"), {"ball": "Ball", "inner": "34", "list": "of 3", "total": "100"})
check("and the variable of the top level it is", variables(m[3], "Program")["total"], "100")

m = drive([38], ["over"] * 6 + ["continue"])
check("what each step has changed", [variables(s, "Changed") for s in m],
      [{}, {"inner": "34"}, {"score": "38"}, {"total": "100"}, {"score": "100"}, {"ball.x": "8"}, {"list[2]": "5"}])
check("a captured variable is told once", len([s for s in m[3]["scopes"] if s["title"] == "Changed"][0]["variables"]), 1)
m = drive([12, 16], ["continue", "over", "into", "into"])
check("nothing after a run, and the locals of a new call are not changes",
      [variables(s, "Changed") for s in m[:5]],
      [{}, {}, {"sum": "11"}, {"i": "2", "total": "11"}, {}])
m = drive([12], ["expand 0", "expand 1", "frame 1", "frame 9", "breakpoints {}", "continue"])
check("the elements of a list", [(v["name"], v["text"]) for v in m[2]["variables"]], [("[1]", "3"), ("[2]", "1"), ("[3]", "2")])
check("the fields of an object", [(v["name"], v["text"]) for v in m[1]["variables"]], [("x", "7")])
check("the variables of the caller", variables(m[3], "Program")["i"], "1")
got = drive({"debugger_library.ol": [2]}, ["over", "continue"], name="debugger_import.ol")
check("a line outside the functions of an imported file", [where(m) for m in got], ["program:2", "program:3"])
got = drive([], ["over", "continue"], ["entry"], "debugger_import.ol")
check("the entry: the first line of the program itself, and `func box.open` is no step",
      [(m["reason"], where(m)) for m in got], [("pause", "program:2"), ("step", "program:6")])
got = drive([12], ["into", "out"] + ["over"] * 4 + ["continue"], name="debugger_import.ol")
check("what was assigned the value it had, once the function called has returned",
      [[(v["name"], v["text"]) for s in m["scopes"] if s["title"] == "Changed" for v in s["variables"]] for m in got],
      [[], [], [("kept", "0")], [("sides[1]", "1")], [("opened", "8")], [("none", "nil")], [("box", "of 2"), ("box.size", "3"), ("kept", "0")]])
sys.exit(1 if fails else 0)
