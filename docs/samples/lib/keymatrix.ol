## What the keyboards of the emulators (Spectrum, Oric, ZX81) have in common: a matrix of 8 rows by 8 columns, the key at row r and column c being bit c of
## keyRows[r + 1]; the keys held by several sources at once (the host's key, a typed character, a button of a touch screen), each press matched by
## its own release; the characters waiting to be typed, each pressed for a few frames; the fingers of a touch screen; and the host's keys followed by name. What each machine adds
## is its table of keys (`keyTable`: name -> [row, column]), the way a character is made of keys, and what the matrix is read for.

## The two characters a string literal cannot hold on its own: a double quote ends it, and a newline is written by its code.
const QUOTE = string.fromCode(34)
const NEWLINE = string.fromCode(10)

global keyRows = [0].repeat(8)      ## the pressed keys: bit c of keyRows[r + 1] is the key at row r, column c
global keyTable = {}                ## name -> [row, column], set by the machine
global keyCount = [0].repeat(64)    ## how many sources hold each key, row by row
global typedQueue = []              ## what is still to press: a pulse is [row, column, ...] and the machine knows the rest
global pulse = nil                  ## the one being pressed
global pulseFrames = 0          ## how long it stays down yet (0 while only its shifts are down), or, below 0, the pause after it
global pulseClock = nil             ## the frame of the machine in which the typed characters last moved
global heldKeys = {}                ## name -> true while the host holds it
global hostDown = nil               ## a function (name) -> whether the host holds the key: the keyboard module when nil (tests give their own)
global pressHook = nil              ## a function (name, down) for a machine whose key of that name is not one key of the matrix (nil: the table's)

global pressFrames = 3              ## how long a typed character stays down, then up (a machine that scans its keyboard slowly sets more)
global releaseFrames = 2

func clearKeys()
    keyRows = [0].repeat(8)
end

## A key is down while at least one source holds it: each press is matched by its own release, so the end of a typed character does not let go of
## a key the host still holds.
func setKey(row, col, down)
    var at = row * 8 + col + 1
    keyCount[at] = math.max(0, keyCount[at] + (down and 1 or -1))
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

func hostHolds(name)
    if hostDown <> nil then
        return hostDown(name)
    end
    return keyboard <> nil and keyboard.isDown(name)
end

## Follows the host's keys of `names`: one goes down on the matrix when the host's does, and up when it lets go. With `ordered`, a key that goes down
## while typed characters are still waiting takes its turn behind them, as a pulse of its own, instead of overtaking them: a Return pressed right
## after a fast line would otherwise run the line before its last characters were typed.
func followHost(names, allowed, ordered)
    for name in names do
        var down = allowed and hostHolds(name)
        var state = heldKeys[name]          ## nil or false: not down; true: down on the matrix; "queued" (went down behind the typed characters) or "held over": not on the matrix until let go
        if down and not state then
            if ordered and keysBusy() then
                var key = keyTable[name]
                typedQueue.push([key[1], key[2], false])
                heldKeys[name] = "queued"
            else
                heldKeys[name] = true
                pressKey(name, true)
            end
        elseif state and not down then
            if state == true then
                pressKey(name, false)
            end
            heldKeys[name] = false
        end
    end
end

func anyHeld(names)
    for name in names do
        if heldKeys[name] then
            return true
        end
    end
    return false
end

## One frame of the typed characters: the one being pressed goes up when its time is over (`press(pulse, down)` is the machine's), then the next
## one goes down. `frame` is the number of the frame the machine is in: a host that shows more images a second than the machine makes comes several times in the same
## one, which counts once, or a key would be down and up again between two scans of the ROM (nil: each call is a frame).
## `shifts(pulse, down)`, if there is one, moves the keys that go with the pulse and says whether it has any: they go down a frame ahead of it, for a ROM that looks at them before the
## others, and would take a key that goes down in the middle of its scan for the plain one.
func pulseTick(press, frame = nil, shifts = nil)
    if frame <> nil and frame == pulseClock then
        return
    end
    pulseClock = frame
    if pulse <> nil and pulseFrames == 0 then
        press(pulse, true)
        pulseFrames = pressFrames
    elseif pulse <> nil then
        pulseFrames -= 1
        if pulseFrames <= 0 then
            press(pulse, false)
            if shifts <> nil then
                shifts(pulse, false)
            end
            pulse = nil
            pulseFrames = -releaseFrames
        end
    elseif pulseFrames < 0 then
        pulseFrames += 1
    elseif #typedQueue > 0 then
        pulse = typedQueue.dequeue()
        if shifts == nil or not shifts(pulse, true) then
            press(pulse, true)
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

## A finger is on the key `name`; with `shifted`, the latched shifts go down with it and are used up.
func fingerDown(id, name, shifted = false)
    var names = [name]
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

## Whether a finger holds the key `name`.
func fingerOn(name)
    for names in fingerKeys.values() do
        if names.has(name) then
            return true
        end
    end
    return false
end

## The keys that choose in a menu or answer a question may still be down on the host as the machine goes on: they are not the machine's until they have been let go (a game would take
## one for a jump, and escape would break into a program).
func holdOverKeys()
    for name in ["return", "space", "escape"] do
        if hostHolds(name) and not heldKeys[name] then
            heldKeys[name] = "held over"
        end
    end
end

## Every key is up.
func keysResetState()
    fingerKeys = {}
    latchedShifts = []
    typedQueue = []
    pulse = nil
    pulseFrames = 0
    heldKeys = {}
    holdOverKeys()
    keyCount = [0].repeat(64)
    clearKeys()
end
