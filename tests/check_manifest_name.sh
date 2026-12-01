#!/bin/bash
# GUARD: the name of the project manifest is written in THREE modules of docs/lib/, on purpose. They never import one
# another — each is loaded by a view through `import(…?v=<version>)` so that a new deployment is never served from a
# cache, and a static `import` between them would load a copy without that version — so the constant cannot be shared.
# What can be checked is that the three copies stay the same string: a manifest the store writes under one name and the
# GitHub layer looks for under another would make every pulled project lose its name and its entry point, silently.
set -u
here=$(dirname "$0")
root=$(cd "$here/.." && pwd)
cd "$root" || exit 2

files="docs/lib/pg-store.js docs/lib/pg-run.js docs/lib/pg-github.js"
seen=""
for f in $files; do
    line=$(grep -E "^(export )?const MANIFEST *= *'[^']*'" "$f")
    if [ "$(echo "$line" | grep -c .)" -ne 1 ]; then
        echo "FAIL $f does not declare MANIFEST exactly once"
        exit 1
    fi
    seen="$seen$(echo "$line" | sed -E "s/.*'([^']*)'.*/\1/")"$'\n'
done
if [ "$(echo -n "$seen" | sort -u | wc -l)" -eq 1 ]; then
    echo "OK   the manifest is named '$(echo -n "$seen" | head -1)' in all three modules of docs/lib/"
else
    echo "FAIL the modules of docs/lib/ name the manifest differently:"
    paste -d' ' <(echo $files | tr ' ' '\n') <(echo -n "$seen")
    exit 1
fi
