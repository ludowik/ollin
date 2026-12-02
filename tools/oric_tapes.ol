## Types the BASIC programs of the tapes into the emulated Oric and prints, for each, the bytes of its tokenised listing as the BASIC holds
## them in memory (tools/gen_oric_tapes.py wraps them into .tap files). Run by that script, not by hand.

import "../docs/samples/oric/keys.ol"

func newline()
    return string.fromCode(10)
end

func typeAndWait(text)
    typeText(text)
    var guard = 0
    while (#typedQueue > 0 or pulse <> nil or pulseFrames <> 0) and guard < 20000 do
        keysTick()
        machineRun(20000)
        guard += 1
    end
    for i = 1, 30 do
        keysTick()
        machineRun(20000)
    end
end

const Q = string.fromCode(34)
const PROGRAMS = [
    ["COLOURS", [
        "10 PAPER 0:INK 7:CLS",
        "20 FOR I=1 TO 7",
        "30 PRINT CHR$(27);CHR$(64+I);" + Q + "COLOUR " + Q + ";I",
        "40 NEXT I"]],
    ["CIRCLES", [
        "10 HIRES",
        "20 CURSET 120,100,3",
        "30 FOR R=4 TO 96 STEP 4",
        "40 CIRCLE R,1",
        "50 NEXT R"]],
    ["MUSIC", [
        "10 PAPER 0:INK 7:CLS",
        "20 PRINT " + Q + "MUSIC" + Q,
        "30 FOR N=1 TO 7",
        "40 MUSIC 1,4,N,10",
        "50 PLAY 1,0,1,500",
        "60 WAIT 40",
        "70 NEXT N",
        "80 PLAY 0,0,0,0"]]
]
loadRom(file.read("../docs/samples/oric/atmos.rom"))
machineReset()
var done = 0
while done < 3000000 do
    done += machineRun(20000)
end
func extract()
    var a = 0x501
    var bytes = []
    while true do
        var link = mem[a + 1] | (mem[a + 2] << 8)
        if link == 0 then
            break
        end
        for k = a, link - 1 do
            bytes.push(mem[k + 1])
        end
        a = link
    end
    bytes.push(0)
    bytes.push(0)
    var s = ""
    for b in bytes do
        s += "{b:02X}"
    end
    return s
end
for p in PROGRAMS do
    machineReset()
    var d = 0
    while d < 3000000 do
        d += machineRun(20000)
    end
    for l in p[2] do
        typeAndWait(l + newline())
    end
    print("PROGRAM " + p[1] + " " + extract())
end
