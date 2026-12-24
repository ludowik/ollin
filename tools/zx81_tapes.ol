## The programs of docs/samples/zx81/programs/, typed into the emulated ZX81 and saved by its own SAVE: the machine takes the bytes the ROM sends to the
## tape (docs/samples/zx81/tape.ol), and tools/gen_zx81_tapes.py wraps what is printed here into .P files. Run by that script, not by hand.
##
## Each program is followed by a STOP, a SAVE and a GOTO 10, and started at the SAVE (RUN 9990): the program that is saved goes on after its SAVE when it
## is loaded, so the GOTO is what makes it run by itself once loaded, and the STOP is what keeps it from running into the SAVE when it ends.

import "../docs/samples/zx81/session.ol"

const PROGRAMS = [
    ["HELLO", [
        "10 PRINT " + QUOTE + "HELLO FROM THE ZX81" + QUOTE,
        "20 PRINT",
        "30 FOR I=1 TO 8",
        "40 PRINT I," + QUOTE + "OLLIN" + QUOTE,
        "50 NEXT I"
    ]],
    ["SQUARES", [
        "10 FOR I=1 TO 20",
        "20 PRINT I,I*I",
        "30 NEXT I"
    ]],
    ["PLOT", [
        "10 FOR I=0 TO 63",
        "20 PLOT I,I*I/92",
        "30 PLOT I,43-I*I/92",
        "40 PLOT I,22",
        "50 NEXT I"
    ]]
]

const STOP_LINE = 9980
const SAVE_LINE = 9990
const WAIT_AFTER_KEY = 150      ## frames the ROM needs after a line, before the next key is seen

var rom = file.read("../docs/samples/zx81/roms/zx81.rom")

func frames(n)
    for i = 1, n do
        runSession(65000)
    end
end

func enter(line)
    typeLine(line)
    typeText(NEWLINE)
    var guard = 0
    while keysBusy() and guard < 20000 do
        frames(1)
        guard += 1
    end
    frames(WAIT_AFTER_KEY)
end

for entry in PROGRAMS do
    powerOn(rom, nil)
    frames(150)
    var saved = nil
    tapeWritten = func(name, bytes)
        saved = bytes
    end
    for line in entry[2] do
        enter(line)
    end
    enter("{STOP_LINE} STOP")
    enter("{SAVE_LINE} SAVE " + QUOTE + entry[1] + QUOTE)
    enter("{SAVE_LINE + 5} GOTO 10")
    enter("RUN {SAVE_LINE}")
    var waited = 0
    while saved == nil and waited < 12000 do
        frames(10)
        waited += 10
    end
    if saved == nil then
        throw "the program {entry[1]} was not saved"
    end
    var hex = ""
    for b in saved do
        hex += "{b:02x}"
    end
    print("PROGRAM {entry[1]} {hex}")
end
