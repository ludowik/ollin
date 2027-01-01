#!/bin/bash
# Runs a .ol script with the native-raylib binary under a virtual display (Xvfb), which allows
# the graphics to be tested with no screen and captured through gfx.screenshot("file.png")
# (a path relative to the working directory).
#
# Usage:         bash tools/run-headless.sh <script.ol> [args...]
# Prerequisites: bash tools/native-gfx.sh (build-gfx/ollin), and Xvfb installed.
set -e
cd "$(dirname "$0")/.."

BIN=${OLLIN_GFX:-build-gfx/ollin}   # tools/coverage.sh points it at the instrumented build
if [ ! -x "$BIN" ]; then
    echo "$BIN is missing - run bash tools/native-gfx.sh first"
    exit 1
fi
if [ $# -lt 1 ]; then
    echo "Usage: bash tools/run-headless.sh <script.ol> [args...]"
    exit 1
fi

# -noreset: the server would start again when a program closes its only window, and refuse the next one meanwhile.
exec xvfb-run -a -s "-screen 0 1280x800x24 -noreset" "$BIN" "$@"
