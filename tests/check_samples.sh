#!/bin/bash
# CATALOGUE guard: docs/samples/index.json and the sample files must agree.
#
# Why: the catalogue is the only link between the playground's menu and the files. Renaming a
# sample leaves a dangling entry that NO test sees — the failure only shows when a reader opens
# the menu in the browser and gets nothing. Adding a sample without listing it is the symmetric
# mistake: the example exists in the repository and is reachable from nowhere.
#
# TESTS are not samples (convention in tests/samples.sh): the catalogue must not list them. Each test must
# import a file of its own directory, each helper (`*_testlib.ol`) must be imported by a test, and a listed
# sample with no test is reported as a note, not as a failure.
set -u
here=$(dirname "$0")
root=$(cd "$here/.." && pwd)
cd "$root" || exit 2

python3 - <<'PYEOF'
import glob, json, os, re, sys

# A LIBRARY is a file IMPORTED by another one: it is not opened on its own, so the menu must not
# offer it and the catalogue must not list it. That is read from the code rather than kept in a
# list — the list had to be rewritten the day the files moved, and an omission turns this guard
# into a false alarm. The resolution is the parser's: relative to the importing file's directory,
# with "." and ".." collapsed.
def path_is_absolute(p):
    # The parser's rule (paths.h): a leading "/" or a Windows drive letter.
    return p.startswith("/") or (len(p) > 1 and p[1] == ":")


def path_normalise(p):
    absolute = p.startswith("/")
    parts = []
    for seg in p.split("/"):
        if seg == "..":
            if parts and parts[-1] != "..":
                parts.pop()
            elif not absolute:
                parts.append(seg)
        elif seg and seg != ".":
            parts.append(seg)
    return ("/" if absolute else "") + "/".join(parts)

def imported_by(paths):
    libs = set()
    for rel in paths:
        base = os.path.dirname(rel) + "/" if os.path.dirname(rel) else ""
        src = open(os.path.join("docs/samples", rel), encoding="utf-8").read()
        for imp in re.findall(r'(?m)^\s*import\s+["\']([^"\']+)', src):
            if not imp.endswith(".ol"):
                imp += ".ol"
            libs.add(path_normalise(imp if path_is_absolute(imp) else base + imp))
    return libs

errs = []

# RECURSIVE, and by relative path: a sample kept in a sub-directory (an example split over several
# files) is a legitimate layout, and globbing the top level only would let it escape the catalogue
# entirely — exactly the oversight this guard exists to catch. The path is the identity, so two
# files of the same name in different directories no longer collide either.
every = {os.path.relpath(p, "docs/samples").replace(os.sep, "/")
         for p in glob.glob("docs/samples/**/*.ol", recursive=True)}
tests = {f for f in every if f.endswith("_test.ol")}
testlibs = {f for f in every if f.endswith("_testlib.ol")}
on_disk = every - tests - testlibs
# A shared library is also what a test of docs/samples/lib/ imports: a chip is written and tested before a machine uses it.
# A directory that holds a file named UNFINISHED is a sample under construction: what its tests import counts as a library until an entry of index.json names the
# sample (the check below then asks for the marker to be removed), so that the pieces can be committed one by one.
unfinished = {os.path.relpath(os.path.dirname(p), "docs/samples").replace(os.sep, "/")
              for p in glob.glob("docs/samples/**/UNFINISHED", recursive=True)}
building = {t for t in tests if t.startswith("lib/") or os.path.dirname(t) in unfinished}
LIBS = imported_by(on_disk) | (imported_by(building) - testlibs)
try:
    entries = json.load(open("docs/samples/index.json", encoding="utf-8"))
except Exception as e:
    print(f"SAMPLES: index.json is unreadable: {e}")
    sys.exit(1)

listed = []
for i, e in enumerate(entries):
    for key in ("group", "name", "file"):
        if not isinstance(e.get(key), str) or not e[key]:
            errs.append(f"entry {i + 1}: '{key}' is missing or is not a string")
    f = e.get("file")
    if isinstance(f, str):
        listed.append(f)
        if not os.path.isfile(os.path.join("docs/samples", f)):
            errs.append(f"{f}: listed but the file does not exist")
        if f in LIBS:
            errs.append(f"{f}: a library must not be offered as a sample")

for d in sorted(unfinished):
    if any(os.path.dirname(f) == d for f in listed):
        errs.append(f"{d}/UNFINISHED: the sample is listed now, so the marker must go")

# The ICONS the home screen shows. An entry may name one (tools/gen_sample_icons.js writes them); a
# name with no file would show a generated tile in its place, so it fails nowhere and nobody sees it,
# and a picture no entry names is dead weight shipped to every visitor. Only existence and weight are
# checked: whether a picture still matches its example is for the generator to renew.
ICON_MAX = 200 * 1024
named = set()
for e in entries:
    icon = e.get("icon")
    if icon is None:
        continue
    f = e.get("file")
    if not (isinstance(icon, str) and icon.startswith("icons/") and icon.endswith(".png")):
        errs.append(f"{f}: 'icon' must be a path under icons/ ending in .png")
        continue
    named.add(icon)
    path = os.path.join("docs/samples", icon)
    if not os.path.isfile(path):
        errs.append(f"{f}: icon {icon} does not exist")
    elif os.path.getsize(path) > ICON_MAX:
        errs.append(f"{icon}: {os.path.getsize(path) // 1024} KB, more than the {ICON_MAX // 1024} KB an icon may weigh")
    elif open(path, "rb").read(8) != b"\x89PNG\r\n\x1a\n":
        errs.append(f"{icon}: not a PNG")
# The TEXTS the app shows beside an example: what it is (`description`, required: one sentence) and how it is played
# (`controls`, for an example that takes input). They are what the headers of the programs used to say, so that a header
# keeps only the idea of the program.
for e in entries:
    f = e.get("file")
    desc = e.get("description")
    if not (isinstance(desc, str) and desc.strip().endswith(".") and "\n" not in desc):
        errs.append(f"{f}: 'description' must be one sentence ending in a full stop")
    ctl = e.get("controls")
    if ctl is not None and not (isinstance(ctl, str) and ctl.strip()):
        errs.append(f"{f}: 'controls', when given, must be a text")
for p in sorted(glob.glob("docs/samples/icons/*")):
    rel = os.path.relpath(p, "docs/samples").replace(os.sep, "/")
    if rel not in named:
        errs.append(f"{rel}: in docs/samples/icons/ but named by no entry of index.json")

for f in listed:
    if listed.count(f) > 1:
        errs.append(f"{f}: listed more than once")
        break

for f in sorted(on_disk - set(listed) - LIBS):
    errs.append(f"{f}: present in docs/samples/ but absent from index.json")
for f in sorted(LIBS - on_disk):
    errs.append(f"{f}: imported by a sample but the file does not exist")

# A test imports what it checks, from its own directory, and only files that exist.
directory = os.path.dirname
for t in sorted(tests):
    imports = imported_by({t})
    for f in sorted(imports - every):
        errs.append(f"{t}: imports {f}, which does not exist")
    if not any(directory(f) == directory(t) and f in on_disk for f in imports):
        errs.append(f"{t}: imports no file of its own directory, so it is attached to no script")
for f in sorted(testlibs - imported_by(tests)):
    errs.append(f"{f}: a test helper that no test imports")


# A group split in two by a stray entry in between would show TWICE in the menu, the order of the
# groups being that of their first appearance.
seen, prev = [], None
for e in entries:
    g = e.get("group")
    if g != prev and g in seen:
        errs.append(f"group '{g}': its entries are not contiguous, so the menu would show it twice")
    if g != prev:
        seen.append(g)
    prev = g

# A function declared in an example AND in one of the files it imports, with other parameters, is a name that two pieces of code mean differently: the imports are
# flattened into the program, so the later declaration replaces the earlier one for BOTH, and the other one's calls fail at run time (the Vectrex menu: its own
# inRect(x, y, rx, ry, rw, rh) replaced lib/area.ol's inRect(x, y, r) that lib/choices.ol calls, and a touch on a line of the menu raised "expected number, got map").
def closure(entry):
    seen, todo = [], [entry]
    while todo:
        f = todo.pop()
        if f in seen or not os.path.exists(os.path.join("docs/samples", f)):
            continue
        seen.append(f)
        todo.extend(imported_by([f]))
    return seen

for entry in listed:
    declared = {}
    for f in closure(entry):
        src = open(os.path.join("docs/samples", f), encoding="utf-8").read()
        for name, params in re.findall(r'(?m)^func\s+([A-Za-z_][A-Za-z_0-9]*)\s*\(([^)]*)\)', src):
            declared.setdefault(name, []).append((f, params.strip()))
    for name, where in declared.items():
        if len({f for f, _ in where}) > 1 and len({p for _, p in where}) > 1:
            errs.append(f"{entry}: the function '{name}' is declared with different parameters in " + " and ".join(f"{f} ({p})" for f, p in where))

if errs:
    for e in errs[:8]:
        print(f"SAMPLES: {e}")
    print(f"FAIL  {len(errs)} problem(s) in the sample catalogue")
    sys.exit(1)
groups = len(dict.fromkeys(e["group"] for e in entries))
print(f"OK   sample catalogue ({len(entries)} samples in {groups} groups, {len(LIBS)} libraries, {len(named)} icons, {len(tests)} tests)")

# A sample is covered by a test of its own directory (a sample in a folder), or by `<name>_test.ol` beside it.
def covered(f):
    d = directory(f)
    if d:
        return any(directory(t) == d for t in tests)
    return f[:-3] + "_test.ol" in tests
bare = [f for f in listed if not covered(f)]
if bare:
    print(f"NOTE {len(bare)} of {len(listed)} samples have no test: {', '.join(bare)}")
PYEOF
