## A session of the machine, as the program runs it and without anything drawn: power-on with or without a tape, and what goes on from image to
## image. zx81.ol puts a screen on top of this; the tests run it as it is.

import "machine.ol"
import "keys.ol"
import "tape.ol"
import "../lib/quicksave.ol"



global booting = false
global autoText = nil           ## what is typed once the machine is at its prompt
global autoRun = []             ## the lines typed once the tape has been loaded, one at a time as the machine takes each (a program that was not saved to run by itself is started by a RUN)

## The ZX81 as it is at power-on, with `tapeBytes` in the drive (nil for none), and `runLines` to type once the program is loaded (an array of lines, nil for none).
## The ROM is the 8 KB of `rom`.
func powerOn(rom, tape, runLines)
    tapeEject()
    loadRom(rom)
    machineReset()
    tapeTraps()
    keysReset()
    booting = true
    autoText = nil
    autoRun = []
    if tape <> nil then
        tapeInsert(tape)
        autoText = LOAD_TEXT
        if runLines <> nil then
            autoRun = runLines.copy()
        end
    end
end

## The LOAD has finished: the ROM reports 0/0 on the bottom line, which it does when a program was loaded without being run.
func loadedQuietly()
    var rows = screenRows()
    return #rows == 24 and rows[24].trim() == "0/0"
end

## The display file as text: the 24 rows of 32 characters the ZX81 shows, a character it has no equivalent of as "?". The first byte of the file is
## a NEWLINE, and each row ends with one, so a row shorter than 32 is a row the screen did not fill.
func screenRows()
    var rows = []
    var a = read16(0x400C)
    if a < 0x4000 or a > 0x7FFF then
        return rows
    end
    a += 1
    var row = ""
    var guard = 0
    while rows.len() < 24 and guard < 1000 do
        var c = read8(a)
        a += 1
        guard += 1
        if c == 0x76 then
            rows.push(row)
            row = ""
        else
            var v = c & 0x7F
            var ch = "?"
            if v == 0 then
                ch = " "
            elseif v >= 0x26 and v <= 0x3F then
                ch = string.fromCode(65 + v - 0x26)
            elseif v >= 0x1C and v <= 0x25 then
                ch = string.fromCode(48 + v - 0x1C)
            elseif v == 0x0D then
                ch = "$"
            elseif v == 0x0B then
                ch = string.fromCode(34)
            elseif v == 0x1B then
                ch = "."
            elseif v == 0x19 then
                ch = ";"
            elseif v == 0x1A then
                ch = ","
            elseif v == 0x0E then
                ch = ":"
            elseif v == 0x0F then
                ch = "?"
            elseif v == 0x10 then
                ch = "("
            elseif v == 0x11 then
                ch = ")"
            elseif v == 0x14 then
                ch = "="
            elseif v == 0x15 then
                ch = "+"
            elseif v == 0x16 then
                ch = "-"
            elseif v == 0x17 then
                ch = "*"
            elseif v == 0x18 then
                ch = "/"
            end
            row += ch
        end
    end
    return rows
end

## Whether `text` is on the screen.
func onScreen(text)
    for row in screenRows() do
        if row.find(text) <> nil then
            return true
        end
    end
    return false
end

## The machine has booted: the bottom line of the screen holds the cursor of the line being typed (a K, since the keys give keywords) and nothing else.
func atPrompt()
    var rows = screenRows()
    return frameCount > 5 and #rows == 24 and rows[24].trim() == "K"
end

## One image of the host: the machine runs `budget` T-states, the held keys follow the host, and what a tape needs typed is typed.
func runSession(budget)
    machineRun(budget)
    if booting and atPrompt() then
        booting = false
        if autoText <> nil then
            typeLine(autoText)
            typeText(NEWLINE)
            autoText = nil
        end
    elseif #autoRun > 0 and autoText == nil and tapeCurrent <> nil and not keysBusy() and (loadedQuietly() or atPrompt()) then
        typeLine(autoRun.dequeue())
        typeText(NEWLINE)
    end
    keysTick()
end

## ── A snapshot at any moment ─────────────────────────────────────────────────────────────────────────────────────────────────────
## `quickSave` keeps the machine as it is, with what the session does around it (the text that is still to be typed) and where the tape in the drive was; `quickLoad`
## puts it back. It is kept under the name of the program and of the RAM it runs with (lib/quicksave.ol); the tape in the drive is the one the program was started with
## (a program loaded by name from the saved ones is not looked for again). A snapshot read from the store is only trusted when `quickValid` accepts it.
func quickValid(t)
    return typeof(t) == "map" and machineStateValid(t.machine) and isShaped(t, ["booting", "reading", "fromDrive"], {tapePos: [1, 1 << 40]}, {})
        and isArrayOf(t.autoRun, 0, 100, func(l) return typeof(l) == "string" end) and (t.autoText == nil or typeof(t.autoText) == "string")
end

func quickSave()
    quickKeep({machine: machineState(), booting: booting, autoText: autoText, autoRun: autoRun.copy(), tapePos: tapePos, reading: tapeCurrent <> nil,
               fromDrive: tapeCurrent <> nil and tapeCurrent == tapeBytes})
end

func hasQuick()
    return quickHas(quickValid)
end

## Returns whether there was a snapshot to go back to.
func quickLoad()
    if not hasQuick() then
        return false
    end
    machineRestore(quick.machine)
    keysReset()
    booting = quick.booting
    autoText = quick.autoText
    autoRun = quick.autoRun.copy()
    tapePos = quick.tapePos
    tapeCurrent = nil
    if quick.reading and quick.fromDrive then
        tapeCurrent = tapeBytes
    end
    tapeNamed = false
    recName = nil
    recBytes = []
    return true
end
