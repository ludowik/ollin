#!/bin/bash
# The programs written here in the machine code of a console (the .asm files of docs/samples/) and the file committed beside each: its bytes are what the assembler makes of the
# source today. The assemblers also have to refuse what they do not know, since a wrong byte in its place would be a crash of the console.
set -u
cd "$(dirname "$0")/.." || exit 2
python3 -B - <<'PY'
import glob, sys
sys.path.insert(0, "tools")
from asmlib import assemble
from asm6809 import Asm6809
from asm_sm83 import AsmSm83

KINDS = [
    (Asm6809, "docs/samples/vectrex/programs/*.asm", ".bin", {"lda <$04": "9604", "leax -1,x": "3088ff", "lbne $4": "10260000"},
     ["frob", "lda nowhere", "lda #300", "bra $400", "lda [1,x]", "ldb 200,x", "leax #1", "lda 1,+x"]),
    (AsmSm83, "docs/samples/gameboy/roms/*.asm", ".rom", {"ld a,[hl+]": "2a", "ld [$C000],a": "ea00c0", "bit 7,h": "cb7c", "jr nz,2": "2000", "sub c": "91", "ldh [$40],a": "e040"},
     ["frob", "ld a,nowhere", "ld b,300", "jr $400", "ld [hl],[hl]", "ld b,[$C000]", "bit 8,a", "push sp", 'row "#"', "ld a"]),
]
fails = 0
sources = 0


def made(kind, line):
    """The bytes of one line, None when it is refused."""
    assembler = kind()
    try:
        assembler.run([line], "line")
        assembler.final = True
        return assembler.run([line], "line").hex()
    except SystemExit:
        return None


def fail(message):
    global fails
    print("FAIL " + message)
    fails += 1


for kind, pattern, extension, right, wrong in KINDS:
    paths = glob.glob(pattern)
    if not paths:
        fail("nothing at " + pattern)
    for path in paths:
        sources += 1
        with open(path[:-4] + extension, "rb") as f:
            if f.read() != assemble(kind, path):
                fail("%s: the %s beside it is not what it assembles to" % (path, extension))
    for line, code in right.items():
        if made(kind, line) != code:
            fail("%s makes %s of: %s" % (kind.__name__, made(kind, line), line))
    for line in wrong:
        if made(kind, line) is not None:
            fail("%s takes: %s" % (kind.__name__, line))
print("ok   %d program(s) in machine code" % sources if fails == 0 else "%d failure(s)" % fails)
sys.exit(1 if fails else 0)
PY
