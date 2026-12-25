#!/bin/bash
# The cartridges written here (docs/samples/vectrex/programs/*.asm) and the .bin committed beside each: the bytes are what tools/asm6809.py makes of the source today. The
# assembler also has to refuse what it does not know, since a wrong byte in its place would be a crash of the console.
set -u
cd "$(dirname "$0")/.." || exit 2
python3 -B - <<'PY'
import glob, sys
sys.path.insert(0, "tools")
import asm6809

fails = 0
sources = glob.glob("docs/samples/vectrex/programs/*.asm")
for path in sources:
    with open(path[:-4] + ".bin", "rb") as f:
        if f.read() != asm6809.assemble(path):
            print("FAIL %s: its .bin is not what it assembles to (python3 tools/asm6809.py %s)" % (path, path))
            fails += 1

def refuses(line):
    assembler = asm6809.Assembler()
    try:
        assembler.run([line], "line")
        assembler.final = True
        assembler.run([line], "line")
    except SystemExit:
        return True
    return False

for line in ["frob", "lda nowhere", "lda #300", "bra $400", "lda [1,x]", "ldb 200,x", "leax #1", "lda 1,+x"]:
    if not refuses(line):
        print("FAIL the assembler takes: " + line)
        fails += 1
if refuses("here: lda <$04"):
    print("FAIL the assembler refuses a right line")
    fails += 1
print("ok   %d cartridge(s), %d refusals" % (len(sources), 8) if fails == 0 else "%d failure(s)" % fails)
sys.exit(1 if fails or not sources else 0)
PY
