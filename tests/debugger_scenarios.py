"""The scenarios of tests/check_debugger.sh: a list of commands, and what each stop must be."""
import json
import os
import subprocess
import sys
import tempfile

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


def watched(message):
    return [v.get("error", v.get("text")) for v in message["watched"]]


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


def errors(program, commands=("continue",)):
    """Where an uncaught error stops `program`, its message, and how the program ends."""
    with tempfile.TemporaryDirectory() as folder:
        with open(os.path.join(folder, "p.ol"), "w") as f:
            f.write(program)
        run = subprocess.run([os.path.abspath(sys.argv[1]), "p.ol"], input="\n".join(["run", *commands]) + "\n",
                             capture_output=True, text=True, cwd=folder, timeout=20)
    messages = [json.loads(line) for line in run.stdout.splitlines() if line.startswith("{")]
    return messages, [(m["reason"], where(m), m.get("message")) for m in messages], run.stderr.strip()


LOOP = """enum Mode
    ON,
    OFF
end
var ship = {x: 1.5, name: "a", mode: Mode.OFF, hits: [4, 5]}
for i in [1;6] do
    ship.x += 1
end
"""


def when(condition, program=LOOP, line=7, turn=("Program", "i")):
    """The stops of a breakpoint with that condition: the turn of each, or what is told."""
    with tempfile.TemporaryDirectory() as folder:
        with open(os.path.join(folder, "p.ol"), "w") as f:
            f.write(program)
        points = {"p.ol": [{"line": line, "condition": condition}]}
        run = subprocess.run([os.path.abspath(sys.argv[1]), "p.ol"], capture_output=True, text=True, cwd=folder, timeout=20,
                             input="breakpoints " + json.dumps(points) + "\nrun\n" + "continue\n" * 20)
    stops = [json.loads(line) for line in run.stdout.splitlines() if line.startswith("{")]
    assert run.returncode == 0, run.stderr
    said = {m["message"].split(": ", 1)[1] for m in stops if "message" in m}
    return said.pop() if said else "".join(variables(m, turn[0])[turn[1]] for m in stops)


for condition, wanted in [
        ("i == 3", "3"), ("i <> 3 and i < 5", "124"), ("i % 2 == 0 or i == 1", "1246"), ("not (i > 1)", "1"),
        ("2 <= i < 4", "23"), ("ship.x > 5", "56"), ("ship.x // 2 == 2", "45"), ("i - 1 == -(-2) * 1", "3"), ("i / 2 == 1.5", "3"),
        ('ship.name == "a" and i == 2', "2"), ('ship.name >= "b"', ""), ("ship.mode == Mode.OFF and i == 6", "6"),
        ("ship.mode == Mode.ON", ""), ("ship.hits[2] == i", "5"), ("#ship.hits == i", "2"), ("ship.gone == nil and i == 1", "1"),
        ("(ship.gone or 4) == i", "4"), ("true", "123456"), ("nil", ""),
        ('ship.name + i == "a3"', "3"), ("ship.hits[1.0] == i", "4"), ("ship.hits[i / 1] == 5", "an array index must be an integer"),
        ("i = 3", "a comparison is written =="), ("lost > 1", "no variable 'lost' here"), ("ship.gone.x == 1", "cannot index nil with field 'x'"),
        ("ship.name > 1", "a number is needed, not string"), ("print(i)", "a function cannot be called here"), ("i / 0 == 1", "division by zero"),
        ("i ==", None), ("i == 1 then print(1) end if i", "this is not one expression")]:
    got = when(condition)
    if wanted is None:
        check("the condition " + condition, "unexpected" in got, True)
    else:
        check("the condition " + condition, got, wanted)
def run_text(program, commands, name="p.ol"):
    """What the debug engine prints for a program given as a text: its messages, and the rest."""
    with tempfile.TemporaryDirectory() as folder:
        with open(os.path.join(folder, name), "w") as f:
            f.write(program)
        run = subprocess.run([os.path.abspath(sys.argv[1]), name], input="\n".join(commands) + "\n", capture_output=True,
                             text=True, cwd=folder, timeout=20)
    lines = run.stdout.splitlines()
    return [json.loads(line) for line in lines if line.startswith("{")], [line for line in lines if not line.startswith("{")]


def points(*list_of):
    return "breakpoints " + json.dumps({"p.ol": [{"line": l, "condition": c} if c else l for l, c in list_of]})


m, _ = run_text("for i in [1;4] do\n    ## one\n    ## two\n    print(i)\nend\n",
                [points((2, "i == 2"), (3, "i == 3")), "run"] + ["continue"] * 5)
check("two conditions that come to one statement", [variables(s, "Program")["i"] for s in m], ["2", "3"])

SHADOW = """var x = 100
var y = 7
func outer(x)
    var f = func()
        print("in")
    end
    f()
end
outer(5)
do
    var y = 8
    var g = func()
        print(x)
    end
    g()
end
"""
hidden = "'%s' is of the function around this one, which does not use it"
m, _ = run_text(SHADOW, [points((5, None), (13, None)), 'watch ["x", "y"]', "run", "continue", "continue"])
check("a name is never told as another variable that has it", [watched(s) for s in m], [[hidden % "x", "7"], ["100", hidden % "y"]])

m, _ = run_text("""class Ball
    func init()
        self.x = 1
    end
    func move()
        self.x = self.x + 1
    end
end
var ball = Ball()
func go(b)
    b.move()
    var z = 1
    return z
end
go(ball)
""", [points((6, None)), "run", "over", "continue"])
check("a field changed in a method, back in the caller", variables(m[1], "Changed"), {"ball.x": "2"})

_, said = run_text("""class Err
    func __str()
        print("asked")
        return "text"
    end
end
var co = coroutine.create(func()
    throw Err()
end)
try
    coroutine.resume(co)
catch e
    print("caught")
end
""", ["run", "continue"])
check("the text of an error that is caught is not asked for", said, ["caught"])


SCOPES = """var far = 10
global wide = 20
class Same
    func __eq(o)
        return true
    end
end
var same = Same()
func inner(v)
    var near = v
    return near + far
end
inner(1)
inner(2)
"""
for condition, wanted in [
        ("near == 2", "2"), ("v == 1 and far == 10 and wide == 20", "1"), ("far > near + 9", ""),
        ("same == 1", "comparing with __eq would call a function")]:
    check("from a function, the condition " + condition, when(condition, SCOPES, 11, ("Function", "v")), wanted)
m = drive({NAME: [{"line": 16, "condition": "i == 2"}, 18]}, ["over", "over", "continue"])
check("a step stops where a condition does not hold", [(x["reason"], where(x)) for x in m],
      [("breakpoint", "program:16"), ("step", "program:16"), ("breakpoint", "program:18")])

m = drive([12], ['watch ["sum", "b + total", "ball"]', "expand 0", "frame 1", 'watch ["i"]', "breakpoints {}", "over", "continue"],
          ['watch ["a", "nowhere", "list", "a ="]'])
check("what is watched, asked for before the start", watched(m[0]), ["1", "no variable 'nowhere' here", "of 3", "a comparison is written =="])
check("what is watched, changed at a stop", watched(m[1]), ["no variable 'sum' here", "10", "Ball"])
check("watched in the caller", watched(m[3]), ["no variable 'sum' here", "no variable 'b' here", "Ball"])
check("changed there, it stays in the caller", watched(m[4]), ["1"])
check("and it is told of the innermost call at the next stop", (where(m[6]), watched(m[6])), ("add:13 program:16", ["no variable 'i' here"]))


TWICE = """func half(n)
    var kept = 1
    kept = n.x.y
    return kept
end
try
    half(4)
catch e
    print(e)
end
"""
m, got, end = errors(TWICE + "half(\n    5)\n")
check("an error nothing catches, and it alone", [g[:2] for g in got], [("error", "half:3 program:11")])
check("its message, and the variables as they were", (end, variables(m[0], "Function")), ("p.ol:3: " + got[0][2], {"kept": "1", "n": "5"}))
m, got, end = errors('func setup()\n    var list = [1, 2].map(func(v)\n        throw "no {v}"\n    end)\nend\n')
check("a value thrown under a native function", got, [("error", "<lambda>:3 setup:2", "unhandled exception: no 1")])
CO = 'func body()\n    yield 1\n    throw "lost"\nend\nvar co = coroutine.create(body)\ncoroutine.resume(co)\n'
m, got, end = errors(CO + "coroutine.resume(co)\n")
check("in a coroutine, once", got, [("error", "body:3", "unhandled exception: lost")])
m, got, end = errors(CO + "try\n    coroutine.resume(co)\ncatch e\n    print(e)\nend\n")
check("in a coroutine whose resumer catches it", (got, end), ([], ""))
m, got, end = errors("var t = nil\nif t then\n    print(1)\nelseif t.x then\n    print(2)\nend\n")
check("the line the message tells, not the one of its `if`", (got[0][1], end[:7]), ("program:4", "p.ol:4:"))
m, got, end = errors("func deep(n)\n    return 1 + deep(n + 1)\nend\ndeep(1)\n")
check("a recursion without end", (got[0][1].split()[0], len(m[0]["frames"])), ("deep:2", 100))
sys.exit(1 if fails else 0)
