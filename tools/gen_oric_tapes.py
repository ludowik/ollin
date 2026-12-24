"""Builds the .tap files of docs/samples/oric/programs/ (colours, circles, music).

The BASIC programs are typed into the emulated Oric by tools/oric_tapes.ol, which prints each one as the tokenised bytes the ROM keeps from
0501, so the tapes hold exactly what the machine's own BASIC made of the text. This script wraps those bytes in a tape: the SYNC, the
header (type BASIC, auto-run, end and start addresses; the end is the first free byte, which the ROM puts in its
end-of-program pointer: one too low and the program is followed by garbage that BASIC runs), the name, then the program. Run it from the repository root, after building
build/ollin; it writes next to the example."""
import os
import subprocess
import sys

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), ".."))
START = 0x0501
BASIC_AUTORUN = 0x80


def tape(name, data):
    end = START + len(data)
    header = [0x00, 0x00, 0x00, BASIC_AUTORUN, end >> 8, end & 0xFF, START >> 8, START & 0xFF, 0x00]
    return bytes([0x16, 0x16, 0x16, 0x24] + header) + name.encode("ascii") + b"\x00" + data


def main():
    out = subprocess.run([os.path.join(ROOT, "build", "ollin"), os.path.join(ROOT, "tools", "oric_tapes.ol")],
                         capture_output=True, text=True, check=True, cwd=ROOT).stdout
    made = 0
    for line in out.splitlines():
        if not line.startswith("PROGRAM "):
            continue
        _, name, hexa = line.split(" ")
        path = os.path.join(ROOT, "docs", "samples", "oric", "programs", name.lower() + ".tap")
        with open(path, "wb") as f:
            f.write(tape(name, bytes.fromhex(hexa)))
        made += 1
        print("wrote", os.path.relpath(path, ROOT))
    if made == 0:
        sys.exit("no program came out of tools/oric_tapes.ol")


main()
