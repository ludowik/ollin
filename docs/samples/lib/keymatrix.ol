## What the keyboards of the emulators (Spectrum, Oric, ZX81, CPC) have in common: a matrix of 8 rows (`setMatrixRows` for another number: the CPC has 10) by 8 columns, the key at row r and column c being bit c of
## keyRows[r + 1]; the keys held by several sources at once (the host's key, a typed character, a button of a touch screen), each press matched by
## its own release; the characters waiting to be typed, each pressed for a few frames; the fingers of a touch screen; and the host's keys followed by name. What each machine adds
## is its table of keys (`keyTable`: name -> [row, column]), the way a character is made of keys, and what the matrix is read for.

import "hostkeys.ol"
import "keep.ol"

## The characters a string literal cannot hold on their own: a double quote ends it, a backslash is two in it, and a newline is written by its code.
const QUOTE = string.fromCode(34)
const BACKSLASH = string.fromCode(92)
const NEWLINE = string.fromCode(10)

global keyRows = [0].repeat(8)      ## the pressed keys: bit c of keyRows[r + 1] is the key at row r, column c
global keyTable = {}                ## name -> [row, column], set by the machine
global keyCount = [0].repeat(64)    ## how many sources hold each key, row by row
global typedQueue = []              ## what is still to press: a pulse is [row, column, ...] and the machine knows the rest
global pulse = nil                  ## the one being pressed
global pulseFrames = 0          ## how long it stays down yet (0 while only its shifts are down), or, below 0, the pause after it
global pulseClock = nil             ## the frame of the machine in which the typed characters last moved
global heldKeys = {}                ## name -> its state in `followHost`
global heldFrames = {}              ## name -> for how many images it has been down there
global pressHook = nil              ## a function (name, down) for a machine whose key of that name is not one key of the matrix (nil: the table's)

global pressFrames = 3              ## how long a typed character stays down, then up (a machine that scans its keyboard slowly sets more)
global releaseFrames = 2

func clearKeys()
    keyRows = [0].repeat(#keyRows)
end

## A key is down while at least one source holds it: each press is matched by its own release, so the end of a typed character does not let go of
## a key the host still holds.
func setKey(row, col, down)
    var at = row * 8 + col + 1
    keyCount[at] = math.max(0, keyCount[at] + (if down then 1 else -1))
    if keyCount[at] > 0 then
        keyRows[row + 1] = keyRows[row + 1] | (1 << col)
    else
        keyRows[row + 1] = keyRows[row + 1] & ~(1 << col) & 0xFF
    end
end

## The key of that name goes down or up.
func pressKey(name, down)
    if pressHook <> nil then
        pressHook(name, down)
        return
    end
    var key = keyTable[name]
    setKey(key[1], key[2], down)
end

## Whether typed characters are still waiting to go down and up.
func keysBusy()
    return #typedQueue > 0 or pulse <> nil or pulseFrames <> 0
end

## Follows the host's keys of `names`: one goes down on the matrix when the host's does, and up when it lets go. With `ordered`, a key that goes down
## while typed characters are still waiting takes its turn behind them, as a pulse of its own, instead of overtaking them: a Return pressed right
## after a fast line would otherwise run the line before its last characters were typed. A key let go at once stays down as long as a typed character does, or the machine
## might not look at its keyboard in the meantime.
func followHost(names, allowed, ordered)
    for name in names do
        var down = allowed and hostKeyHeld(name)
        var state = heldKeys[name]          ## nil or false: not down; true: down on the matrix; "queued": it went down behind the typed characters, and is not on the matrix until let go
        if down and not state then
            if ordered and keysBusy() then
                var key = keyTable[name]
                typedQueue.push([key[1], key[2], false])
                heldKeys[name] = "queued"
            else
                heldKeys[name] = true
                heldFrames[name] = 0
                pressKey(name, true)
            end
        elseif state and not down and (state <> true or heldFrames[name] >= pressFrames) then
            if state == true then
                pressKey(name, false)
            end
            heldKeys[name] = false
        end
        if heldKeys[name] == true then
            heldFrames[name] += 1
        end
    end
end

## For a machine whose letters, digits and space are held as long as the host holds them, which is what a game reads (Spectrum, CPC).
##
## A letter or the space is its key on every host. A digit is its key only when that is what the press typed: on a French keyboard the digits are made with the host's shift, and the key alone is a sign.
const PLAIN_KEYS = HOST_LETTERS.concat(["space"])
global digitsTyped = {}             ## the digits the host's keys have typed and still hold

## With ctrl or alt nothing is typed, and the key is the digit's.
func followPlain()
    followHost(PLAIN_KEYS, true, false)
    if hostKeyHeld("ctrl") <> hostKeyHeld("alt") then
        for d in HOST_DIGITS do
            if hostKeyHeld(d) then
                digitsTyped[d] = true
            end
        end
    end
    var digits = digitsTyped.keys()
    followHost(digits, true, false)
    for d in digits do
        if not hostKeyDown(d) and not heldKeys[d] then
            digitsTyped[d] = nil
        end
    end
end

## What the host's keyboard typed: a character that no held key gives is typed by `typeChar`, the machine's.
func hostType(text)
    for i = 1, text.len() do
        var ch = text.substr(i, 1)
        var plain = keyOfChar(ch, {})
        if plain == nil or not hostKeyDown(plain[1]) then
            typeChar(ch)
        elseif HOST_DIGITS.has(ch) then
            digitsTyped[ch] = true
        end
    end
end

## Queues a text to be typed key by key (a newline is the machine's RETURN).
func typeText(text)
    for i = 1, text.len() do
        typeChar(text.substr(i, 1))
    end
end

## The right alt of the keyboards that make signs with it (a French one) comes as ctrl and alt together: neither is for the machine then.
func altGr()
    return hostKeyDown("ctrl") and hostKeyDown("alt")
end

## The shift that goes with a typed key, [row, column, whether SHIFT goes with it, ...]; whether there is one.
func pressShift(p, down)
    if p[3] then
        pressKey("shift", down)
    end
    return p[3]
end

global pulseShifts = pressShift         ## function(pulse, down): moves the keys that go with a typed one and says whether it has any, for a machine that has others than SHIFT

func anyHeld(names)
    for name in names do
        if heldKeys[name] then
            return true
        end
    end
    return false
end

## One frame of the typed characters: the one being pressed goes up when its time is over, then the next
## one goes down. `frame` is the number of the frame the machine is in: a host that shows more images a second than the machine makes comes several times in the same
## one, which counts once, or a key would be down and up again between two scans of the ROM (nil: each call is a frame).
## The keys that go with the pulse (`pulseShifts`) go down a frame ahead of it, for a ROM that looks at them before the
## others, and would take a key that goes down in the middle of its scan for the plain one.
func pulseTick(frame)
    if frame <> nil and frame == pulseClock then
        return
    end
    pulseClock = frame
    if pulse <> nil and pulseFrames == 0 then
        setKey(pulse[1], pulse[2], true)
        pulseFrames = pressFrames
    elseif pulse <> nil then
        pulseFrames -= 1
        if pulseFrames <= 0 then
            setKey(pulse[1], pulse[2], false)
            pulseShifts(pulse, false)
            pulse = nil
            pulseFrames = -releaseFrames
        end
    elseif pulseFrames < 0 then
        pulseFrames += 1
    elseif #typedQueue > 0 then
        pulse = typedQueue.dequeue()
        if not pulseShifts(pulse, true) then
            setKey(pulse[1], pulse[2], true)
            pulseFrames = pressFrames
        end
    end
end

func isLetter(ch)
    return (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z")
end

## Whether the key of that name is down on the matrix.
func keyDown(name)
    var key = keyTable[name]
    return (keyRows[key[1] + 1] & (1 << key[2])) <> 0
end

## The character `ch` as [name of its key, whether it needs the shift], from the machine's table `shifted` (character -> key); nil when the machine cannot make it.
func keyOfChar(ch, shifted)
    if ch == " " then
        return ["space", false]
    elseif ch == NEWLINE then
        return ["return", false]
    elseif shifted[ch] <> nil then
        return [shifted[ch], true]
    elseif keyTable[ch.lower()] <> nil then
        return [ch.lower(), false]
    end
    return nil
end

## The keys that a stick on a touch screen holds (keystick.ol): up, right, down, left (the bits of `touchDirs`, firepad.ol), then the two round buttons; "" for none.
const ARROW_STICK = ["up", "right", "down", "left", "space", "return"]

## The fingers on the keys of a touch screen: each holds a key until it goes up. A shift is not held, it latches: touched, it goes with the next key.
global fingerKeys = {}              ## finger -> the names of the keys it holds
global latchedShifts = []

## A shift is touched: it latches, or lets go if it was.
func latchShift(name)
    if latchedShifts.remove(name) == nil then
        latchedShifts.push(name)
    end
end

func shiftLatched(name)
    return latchedShifts.has(name)
end

## A finger is on the key `name`, or on a button that is several keys (their names); with `shifted`, the latched shifts go down with it and are used up.
func fingerDown(id, name, shifted = false)
    var names = if typeof(name) == "array" then name else [name]
    if shifted then
        names = names.concat(latchedShifts)
        latchedShifts = []
    end
    fingerKeys[id] = names
    for key in names do
        pressKey(key, true)
    end
end

func fingerUp(id)
    var names = fingerKeys[id]
    if names <> nil then
        fingerKeys[id] = nil
        for key in names do
            pressKey(key, false)
        end
    end
end

## `id` holds the keys `names` and no other: those it held and has no more go up.
func fingerHolds(id, names)
    var before = fingerKeys[id] or []
    fingerKeys[id] = names
    for name in names do
        if not before.has(name) then
            pressKey(name, true)
        end
    end
    for name in before do
        if not names.has(name) then
            pressKey(name, false)
        end
    end
end

## Whether a finger holds the key `name`.
func fingerOn(name)
    for names in fingerKeys.values() do
        if names.has(name) then
            return true
        end
    end
    return false
end

## Every key is up.
func keysResetState()
    fingerKeys = {}
    latchedShifts = []
    typedQueue = []
    pulse = nil
    pulseFrames = 0
    heldKeys = {}
    digitsTyped = {}
    keyCount = [0].repeat(8 * #keyRows)
    clearKeys()
end

## The typing that goes on, for a snapshot of the machine: what is still to press, and the key that is down. Without it the line that starts a program would stay half typed.
func typingState()
    return {queue: typedQueue.map(func(p) return p.copy() end), pulse: if pulse then pulse.copy() else nil, frames: pulseFrames}
end

func isPulse(p)
    return isArrayOf(p, 3, 5, func(v) return isBool(v) or isWhole(v, 0, 9) end) and isWhole(p[1], 0, #keyRows - 1) and isWhole(p[2], 0, 7)
end

func typingStateValid(s)
    return isShaped(s, [], {frames: [-100, 100]}, {}) and isArrayOf(s.queue, 0, 1 << 20, isPulse) and (s.pulse == nil or isPulse(s.pulse))
end

## Goes on with it, every key being up.
func typingRestore(s)
    typedQueue = s.queue.map(func(p) return p.copy() end)
    pulse = if s.pulse then s.pulse.copy() else nil
    pulseFrames = s.frames
    if pulse <> nil then
        pulseShifts(pulse, true)
        if pulseFrames > 0 then
            setKey(pulse[1], pulse[2], true)
        end
    end
end

func setMatrixRows(rows)
    keyRows = [0].repeat(rows)
    keysResetState()
end
