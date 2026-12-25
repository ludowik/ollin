## The programs of docs/samples/zx81/programs/, typed into the emulated ZX81 and saved by its own SAVE: the machine takes the bytes the ROM sends to the
## tape (docs/samples/zx81/tape.ol), and tools/gen_tapes.py wraps what is printed here into .P files. Run by that script, not by hand.
##
## Each program is followed by a STOP, a SAVE and a GOTO 10, and started at the SAVE (RUN 9990): the program that is saved goes on after its SAVE when it
## is loaded, so the GOTO is what makes it run by itself once loaded, and the STOP is what keeps it from running into the SAVE when it ends.

import "../docs/samples/zx81/session.ol"
import "../docs/samples/lib/tapestore.ol"

## The Spectrum's demo on this machine: no colour (a letter in two is grey), no sound, and a picture of 64 by 28 points, of which each turn of the loops makes two, or four.
const PROGRAMS = [
    ["OLLIN", [
        "10 DIM A$(5,29)",
        "11 LET A$(1)=" + QUOTE + " ***  *     *     ***** *   *" + QUOTE,
        "12 LET A$(2)=" + QUOTE + "*   * *     *       *   **  *" + QUOTE,
        "13 LET A$(3)=" + QUOTE + "*   * *     *       *   * * *" + QUOTE,
        "14 LET A$(4)=" + QUOTE + "*   * *     *       *   *  **" + QUOTE,
        "15 LET A$(5)=" + QUOTE + " ***  ***** ***** ***** *   *" + QUOTE,
        "20 FOR Y=1 TO 5",
        "25 FOR X=1 TO 29",
        "30 IF A$(Y,X)<>" + QUOTE + "*" + QUOTE + " THEN GOTO 55",
        "35 LET L=INT ((X-1)/6)",
        "40 LET C=128",
        "45 IF L=1 OR L=3 THEN LET C=136",
        "50 PRINT AT Y,X;CHR$ C",
        "55 NEXT X",
        "60 NEXT Y",
        "70 GOSUB 300",
        "80 FOR I=0 TO 60 STEP 10",
        "90 LET S=I*.43/(63-I)",
        "100 FOR X=I TO 63",
        "110 LET Y=(X-I)*S",
        "120 PLOT X,Y",
        "130 PLOT 63-X,27-Y",
        "140 NEXT X",
        "150 NEXT I",
        "160 PAUSE 150",
        "170 GOSUB 300",
        "180 FOR R=3 TO 13 STEP 5",
        "190 FOR A=0 TO PI/2 STEP 1/R",
        "200 LET X=R*COS A",
        "210 LET Y=R*SIN A",
        "220 PLOT 31+X,14+Y",
        "230 PLOT 31-X,14+Y",
        "240 PLOT 31+X,14-Y",
        "250 PLOT 31-X,14-Y",
        "260 NEXT A",
        "270 NEXT R",
        "280 PAUSE 150",
        "290 GOTO 70",
        "300 FOR Y=8 TO 21",
        "310 PRINT AT Y,0;" + QUOTE + " ".repeat(32) + QUOTE,
        "320 NEXT Y",
        "330 RETURN"
    ]]
]

const STOP_LINE = 9980
const SAVE_LINE = 9990
const LISTING_LIMIT = 1500      ## frames the ROM may take, after a line, to list the program again

var rom = file.read("../docs/samples/zx81/roms/zx81.rom")

func frames(n)
    for i = 1, n do
        runSession(65000)
    end
end

func enter(line)
    enterLine(line)
    while keysBusy() do
        frames(1)
    end
end

## Types a line of the program, and waits for the cursor alone: the ROM has taken it, and sees the next key.
func enterProgram(line)
    enter(line)
    for i = 1, LISTING_LIMIT // 10 do
        frames(10)
        var rows = screenRows()
        if #rows == 24 and rows[24].trim() == "K" then
            return
        end
    end
    throw "the machine did not take the line: {line}"
end

for entry in PROGRAMS do
    powerOn(rom, nil)
    frames(150)
    var saved = nil
    tapeWritten = func(name, bytes)
        saved = bytes
    end
    for line in entry[2] do
        enterProgram(line)
    end
    enterProgram("{STOP_LINE} STOP")
    enterProgram("{SAVE_LINE} SAVE " + QUOTE + entry[1] + QUOTE)
    enterProgram("{SAVE_LINE + 5} GOTO 10")
    enter("RUN {SAVE_LINE}")
    var waited = 0
    while saved == nil and waited < 12000 do
        frames(10)
        waited += 10
    end
    if saved == nil then
        throw "the program {entry[1]} was not saved"
    end
    print("PROGRAM {entry[1]} {bytesToHex(saved)}")
end
