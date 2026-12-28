#!/bin/bash
# Writes the version of docs/vendor/codemirror.js, a digest of its content, in docs/index.html: browsers keep the file until it
# changes. To run after each build of the bundle (tools/cm-entry.js); tests/check_imports.sh fails when it was forgotten.
set -e
cd "$(dirname "$0")/.."
version=$(git hash-object docs/vendor/codemirror.js | cut -c1-10)
sed -i "s/codemirror\.js?v=[A-Za-z0-9]*/codemirror.js?v=$version/" docs/index.html
