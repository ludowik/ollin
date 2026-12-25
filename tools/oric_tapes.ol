## Types the BASIC programs of the tapes into the emulated Oric and prints, for each, the bytes of its tokenised listing as the BASIC holds
## them in memory (tools/gen_tapes.py wraps them into .tap files). Run by that script, not by hand.

import "../docs/samples/oric/session.ol"

## Types a line, lets the machine run it for a while, and makes sure that the screen, which wraps it after 38 characters, shows it as it was meant.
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
    if screenRows().map(func(row) return row.substr(3) end).join("").find(text) == nil then
        throw "the machine did not take the line: {text}"
    end
end

const Q = QUOTE

## The Spectrum's demo on this machine. A cell of the high resolution screen is dots or an attribute, never both: a block of the name is a paper attribute, which holds until the next one, and the
## colour of the lines is an ink attribute in the first column of each row.
const PROGRAMS = [
    ["OLLIN", [
        "10 PAPER 0:INK 7:HIRES:POKE #26A,10:C$=" + Q + "13265" + Q,
        "20 FOR Y=1 TO 5:READ A$:FOR X=30 TO 1 STEP -1",
        "30 V=16:IF MID$(A$,X,1)=" + Q + "#" + Q + " THEN V=16+VAL(MID$(C$,INT((X+5)/6),1))",
        "40 CURSET 6*X+24,8*Y,3:FILL 8,1,V:NEXT X",
        "50 MUSIC 1,4,2*Y,0:PLAY 1,0,1,300:NEXT Y",
        "60 GOSUB 200",
        "70 FOR I=0 TO 225 STEP 15",
        "80 CURSET 6+I,197,3:DRAW 233-I,-I*.6,1:P=I/12:GOSUB 250",
        "90 CURSET 239-I,58,3:DRAW I-233,I*.6,1:P=P+4:GOSUB 250",
        "100 NEXT I:WAIT 150:GOSUB 200",
        "110 FOR R=8 TO 64 STEP 8",
        "120 CURSET 123,127,3:CIRCLE R,1:P=R/4:GOSUB 250",
        "130 NEXT R",
        "140 RESTORE:FOR Y=1 TO 5:READ A$:NEXT Y",
        "145 FOR N=1 TO 32:READ D,P:GOSUB 250",
        "150 B=N:J=N-5*INT(N/5):GOSUB 230:WAIT D*12:NEXT N",
        "160 WAIT 150:GOTO 60",
        "200 CURSET 0,58,3:FILL 140,40,64",
        "210 FOR J=0 TO 4:B=J:GOSUB 230:NEXT J:RETURN",
        "230 B=B+INT(B/5):V=VAL(MID$(C$,B-5*INT(B/5)+1,1))",
        "240 CURSET 0,58+28*J,3:FILL 28,1,V:RETURN",
        "250 O=INT(P/12):MUSIC 1,4+O,INT(P-12*O)+1,0:PLAY 1,0,1,1500:RETURN",
        "300 DATA " + Q + " ###  #     #     ##### #   # " + Q,
        "310 DATA " + Q + "#   # #     #       #   ##  # " + Q,
        "320 DATA " + Q + "#   # #     #       #   # # # " + Q,
        "330 DATA " + Q + "#   # #     #       #   #  ## " + Q,
        "340 DATA " + Q + " ###  ##### ##### ##### #   # " + Q,
        "400 DATA 2,0,2,2,2,4,2,0,2,0,2,2,2,4,2,0",
        "410 DATA 2,4,2,5,4,7,2,4,2,5,4,7",
        "420 DATA 1,7,1,9,1,7,1,5,2,4,2,0,1,7,1,9,1,7,1,5,2,4,2,0",
        "430 DATA 2,0,2,-5,4,0,2,0,2,-5,4,0"]]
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
