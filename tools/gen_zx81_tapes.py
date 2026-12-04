"""Builds the .P files of docs/samples/zx81/programs/ (hello, squares, plot).

The programs are typed into the emulated ZX81 by tools/zx81_tapes.ol, which saves them with the ROM's own SAVE; the bytes the ROM sent to the tape
are what a .P file holds (the memory from the system variables to the end of the program, with no name). Run it from the repository root after
building build/ollin:  python3 tools/gen_zx81_tapes.py   (it takes about a minute a program). The files it writes are not byte for byte the same each time:
the system variable FRAMES counts the pictures shown since the ROM started, and it is part of what is saved.
"""
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def main():
    out = subprocess.run([os.path.join(ROOT, "build", "ollin"), os.path.join(ROOT, "tools", "zx81_tapes.ol")],
                         capture_output=True, text=True, check=True, cwd=ROOT).stdout
    made = 0
    for line in out.splitlines():
        if not line.startswith("PROGRAM "):
            continue
        _, name, hexa = line.split(" ")
        path = os.path.join(ROOT, "docs", "samples", "zx81", "programs", name.lower() + ".p")
        with open(path, "wb") as f:
            f.write(bytes.fromhex(hexa))
        made += 1
        print("wrote", os.path.relpath(path, ROOT))
    if made == 0:
        sys.exit("no program came out of tools/zx81_tapes.ol")


main()
