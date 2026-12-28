#!/bin/bash
# IMPORT guard: a module that another one imports statically must be in the import map of docs/index.html, which gives it a
# version. One left out works here and fails for whoever has visited the site before, whose browser still has the old one.
# The version of the CodeMirror bundle must be that of the file, or browsers would keep the previous bundle.
set -u
cd "$(dirname "$0")/.." || exit 2

python3 - <<'PYEOF'
import glob, os, re, sys

page = open("docs/index.html", encoding="utf-8").read()
errs = []
for path in glob.glob("docs/*.js") + glob.glob("docs/lib/*.js") + glob.glob("docs/views/*.js"):
    for target in re.findall(r"^(?:import\b|\}).*?\bfrom '(\.[^']+)'", open(path, encoding="utf-8").read(), flags=re.M):
        name = "./" + os.path.relpath(os.path.join(os.path.dirname(path), target), "docs")
        if "'" + name + "':" not in page:
            errs.append(f"{path} imports {name}, which the import map of docs/index.html does not have")
for e in errs:
    print("FAIL  " + e)
sys.exit(1 if errs else 0)
PYEOF
bad=$?
version=$(git hash-object docs/vendor/codemirror.js | cut -c1-10)
if ! grep -q "codemirror.js?v=$version'" docs/index.html; then
    echo "FAIL  the version of docs/vendor/codemirror.js in docs/index.html is not its own: run tools/stamp-codemirror.sh"
    bad=1
fi
[ "$bad" -eq 0 ] && echo "OK   static imports and their versions"
exit "$bad"
