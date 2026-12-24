## Types the BASIC programs of the tapes into the emulated Oric and prints, for each, the bytes of its tokenised listing as the BASIC holds
## them in memory (tools/gen_oric_tapes.py wraps them into .tap files). Run by that script, not by hand.

import "../docs/samples/oric/session.ol"

## Types a line and lets the machine run it for a while.
func typeLine(text)
    typeText(text + NEWLINE)
    var guard = 0
    while keysBusy() and guard < 20000 do
        runSession(FRAME_CYCLES)
        guard += 1
    end
    for i = 1, 30 do
        runSession(FRAME_CYCLES)
    end
end

const PROGRAMS = [
    ["COLOURS", [
        "10 PAPER 0:INK 7:CLS",
        "20 FOR I=1 TO 7",
        "30 PRINT CHR$(27);CHR$(64+I);" + QUOTE + "COLOUR " + QUOTE + ";I",
        "40 NEXT I"]],
    ["CIRCLES", [
        "10 HIRES",
        "20 CURSET 120,100,3",
        "30 FOR R=4 TO 96 STEP 4",
        "40 CIRCLE R,1",
        "50 NEXT R"]],
    ["MUSIC", [
        "10 PAPER 0:INK 7:CLS",
        "20 PRINT " + QUOTE + "MUSIC" + QUOTE,
        "30 FOR N=1 TO 7",
        "40 MUSIC 1,4,N,10",
        "50 PLAY 1,0,1,500",
        "60 WAIT 40",
        "70 NEXT N",
        "80 PLAY 0,0,0,0"]]
]
var rom = file.read("../docs/samples/oric/roms/atmos.rom")

func extract()
    return bytesToHex(memCopy(0x501, word16(mem, 0x9C + 1) - 0x501))
end
for p in PROGRAMS do
    powerOn(rom, nil)
    while booting do
        runSession(FRAME_CYCLES)
    end
    for l in p[2] do
        typeLine(l)
    end
    print("PROGRAM " + p[1] + " " + extract())
end
