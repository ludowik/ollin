#!/bin/bash
# Guard of the layers of src/platform: only src/platform/raylib names raylib, its matrices (raymath) or its drawing
# (rlgl). Elsewhere the engine asks a layer. The files still to be moved behind one are listed here, and the list only
# gets shorter: a file that no longer needs raylib must leave it.
set -u
cd "$(dirname "$0")/.." || exit 2

pending="
engine_font.h graphics3d.cpp graphics3d_internal.h graphics_camera.cpp graphics_chunks.cpp graphics_context.cpp
graphics_internal.h graphics_module.cpp graphics_quat.cpp graphics_quat.h graphics_shapes.cpp graphics_state.h
graphics_style.cpp image_module.cpp keyboard_module.cpp motion_module.cpp mouse_module.cpp touch_module.cpp
ui_module.cpp wasm_main.cpp
"
bad=0
found=$(grep -rlE '#include [<"](raylib|rlgl|raymath)\.h' src | grep -v '^src/platform/raylib/' | xargs -n1 basename | sort)
for f in $found; do
    grep -qw -- "$f" <<<"$pending" || { echo "LAYERS: $f includes raylib, which belongs in src/platform/raylib"; bad=1; }
done
for f in $pending; do
    grep -qx -- "$f" <<<"$found" || { echo "LAYERS: $f no longer includes raylib, take it off the list of this guard"; bad=1; }
done
[ $bad -eq 0 ] && echo "OK   layers ($(wc -w <<<"$pending") files still to move)"
exit $bad
