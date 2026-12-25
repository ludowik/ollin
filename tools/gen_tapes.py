"""Builds the tapes of our own BASIC programs: docs/samples/{oric,zx81,spectrum}/programs/.

The programs are typed into the emulated machine by tools/<machine>_tapes.ol, which prints the bytes of each. On the ZX81 and the Spectrum they are those the ROM's
own SAVE sent to the tape, which a .P or a .TAP file holds as they are; on the Oric they are the listing as the BASIC keeps it, and the .tap header is made here. Run it from
anywhere after building build/ollin:  python3 tools/gen_tapes.py spectrum   (about a minute a program on the ZX81). The .P files are not byte for byte the same each time: the system
variable FRAMES counts the pictures shown since the ROM started, and it is part of what is saved.
"""
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ORIC_START = 0x0501
ORIC_AUTORUN = 0x80


def as_saved(name, data):
    return data


def oric_tape(name, data):
    end = ORIC_START + len(data)
    header = [0x00, 0x00, 0x00, ORIC_AUTORUN, end >> 8, end & 0xFF, ORIC_START >> 8, ORIC_START & 0xFF, 0x00]
    return bytes([0x16, 0x16, 0x16, 0x24] + header) + name.encode("ascii") + b"\x00" + data


MACHINES = {"oric": (".tap", oric_tape), "zx81": (".p", as_saved), "spectrum": (".tap", as_saved)}


def main():
    if len(sys.argv) != 2 or sys.argv[1] not in MACHINES:
        sys.exit("usage: python3 tools/gen_tapes.py " + "|".join(MACHINES))
    machine = sys.argv[1]
    extension, wrap = MACHINES[machine]
    out = subprocess.run([os.path.join(ROOT, "build", "ollin"), os.path.join(ROOT, "tools", machine + "_tapes.ol")],
                         capture_output=True, text=True, check=True, cwd=ROOT).stdout
    folder = os.path.join(ROOT, "docs", "samples", machine, "programs")
    os.makedirs(folder, exist_ok=True)
    made = 0
    for line in out.splitlines():
        if not line.startswith("PROGRAM "):
            continue
        _, name, hexa = line.split(" ")
        path = os.path.join(folder, name.lower() + extension)
        with open(path, "wb") as f:
            f.write(wrap(name, bytes.fromhex(hexa)))
        made += 1
        print("wrote", os.path.relpath(path, ROOT))
    if made == 0:
        sys.exit("no program came out of tools/" + machine + "_tapes.ol")


main()
