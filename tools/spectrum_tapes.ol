## The programs of docs/samples/spectrum/programs/, typed into the emulated Spectrum and saved by its own SAVE, with the LINE that makes them start once loaded:
## tools/gen_tapes.py writes what is printed here into .TAP files. Run by that script, not by hand.

import "../docs/samples/spectrum/session.ol"
import "../docs/samples/lib/tapestore.ol"

const Q = QUOTE

## The picture is drawn with INK 8, which leaves each cell the colour it was given beforehand: a line changes colour as it goes.
const PROGRAMS = [
    ["OLLIN", [
        "10 BORDER 0: PAPER 0: INK 7: BRIGHT 1: CLS",
        "20 LET c$=" + Q + "26453" + Q + ": RESTORE 300",
        "30 FOR y=1 TO 5: READ a$: FOR x=1 TO LEN a$",
        "40 IF a$(x)=" + Q + "#" + Q + " THEN PRINT AT y,x+1; PAPER VAL c$(INT ((x+5)/6));" + Q + " " + Q,
        "50 NEXT x: BEEP .06,y*4: NEXT y",
        "60 GOSUB 200",
        "70 FOR i=0 TO 255 STEP 15",
        "80 PLOT INK 8;i,0: DRAW INK 8;255-i,i*.43: BEEP .02,i/8",
        "90 PLOT INK 8;255-i,111: DRAW INK 8;i-255,-i*.43: BEEP .02,i/8+4",
        "100 NEXT i: PAUSE 75: GOSUB 200",
        "110 FOR r=6 TO 54 STEP 6",
        "120 CIRCLE INK 8;127,56,r: BEEP .04,r/3",
        "130 NEXT r",
        "140 RESTORE 400: FOR n=1 TO 32: READ d,p",
        "150 BORDER VAL c$(1+n-5*INT (n/5)): BEEP d/8,p: NEXT n",
        "160 BORDER 0: PAUSE 75: GOTO 60",
        "200 FOR y=7 TO 21: PRINT AT y,0; INK VAL c$(INT ((y-4)/3));" + Q + " ".repeat(32) + Q + ": NEXT y: RETURN",
        "300 DATA " + Q + " ###  #     #     ##### #   #" + Q,
        "310 DATA " + Q + "#   # #     #       #   ##  #" + Q,
        "320 DATA " + Q + "#   # #     #       #   # # #" + Q,
        "330 DATA " + Q + "#   # #     #       #   #  ##" + Q,
        "340 DATA " + Q + " ###  ##### ##### ##### #   #" + Q,
        "400 DATA 2,0,2,2,2,4,2,0,2,0,2,2,2,4,2,0",
        "410 DATA 2,4,2,5,4,7,2,4,2,5,4,7",
        "420 DATA 1,7,1,9,1,7,1,5,2,4,2,0,1,7,1,9,1,7,1,5,2,4,2,0",
        "430 DATA 2,0,2,-5,4,0,2,0,2,-5,4,0"
    ]]
]
const IMAGES_AFTER_LINE = 30

func images(n)
    for i = 1, n do
        runSession(FRAME_T)
    end
end

## The last line of the screen: the cursor alone once the ROM has taken what was typed.
func bottomText()
    var rows = screenRows()
    return rows[#rows].trim()
end

func enter(line)
    enterLine(line)
    while keysBusy() do
        images(1)
    end
    images(IMAGES_AFTER_LINE)
end

var rom = file.read("../docs/samples/spectrum/roms/spectrum.rom")
for entry in PROGRAMS do
    var saved = nil
    tapeWritten = func(name, bytes)
        saved = bytes
    end
    powerOn(rom, nil, nil)
    while booting do
        images(1)
    end
    for line in entry[2] do
        enter(line)
        if bottomText() <> "K" then
            throw "the machine did not take the line: {line}"
        end
    end
    enter("SAVE " + Q + entry[1] + Q + " LINE 10")
    typeText(" ")
    for i = 1, 500 do
        images(1)
    end
    if saved == nil then
        throw "the program {entry[1]} was not saved"
    end
    print("PROGRAM {entry[1]} {bytesToHex(saved)}")
end
