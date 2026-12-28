#!/bin/bash
# Writes docs/offline.json, every file of the site with the start of its git digest: what an installed app keeps for use without a
# network (docs/lib/pg-offline.js). It reads the INDEX of git, hence what the commit under way will hold: the pre-commit hook runs it.
#   --check   says whether the list of the last commit is that of its files (the pre-push hook)
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

# `git ls-files -s` and `git ls-tree -r` both give the digest in some column and the path after a tab.
list() {
    python3 -I -c '
import json, sys
column = int(sys.argv[1])
files = {}
for entry in sys.stdin.buffer.read().decode().split("\0"):
    if entry:
        head, path = entry.split("\t", 1)
        if path != "docs/offline.json":
            files[path[len("docs/"):]] = head.split(" ")[column][:12]
print(json.dumps(files, indent=0, sort_keys=True, ensure_ascii=False))' "$1"
}

if [ "${1:-}" = --check ]; then
    [ "$(git ls-tree -rz HEAD docs | list 2)" = "$(git show HEAD:docs/offline.json 2>/dev/null)" ]
else
    git ls-files -sz docs | list 1 >docs/offline.json
fi
