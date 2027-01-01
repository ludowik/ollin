#!/bin/bash
# Guard of the layers of src/platform: only src/platform/raylib names raylib, its matrices (raymath) or its drawing
# (rlgl). Elsewhere the engine asks a layer.
set -u
cd "$(dirname "$0")/.." || exit 2

found=$(grep -rlE '#include [<"](raylib|rlgl|raymath)\.h' src | grep -v '^src/platform/raylib/' | sort)
if [ -n "$found" ]; then
    echo "LAYERS: these include raylib, which belongs in src/platform/raylib:" $found
    exit 1
fi
echo "OK   layers"
