## The keys of the host, as an emulator reads them. A key that is already down as the machine starts, or goes on after a question (the one that chose the line of the menu, or that
## answered), is not the machine's until it has been let go: a game would take return for its START, and escape would break into a program. The shell (emushell.ol) says when,
## with `holdOff`, and whatever gives a key to a machine asks `hostKeyHeld`. Imported with a path relative to the importing file, "../lib/hostkeys.ol".

const HOST_DIGITS = ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"]
const HOST_LETTERS = ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l", "m", "n", "o", "p", "q", "r", "s", "t", "u", "v", "w", "x", "y", "z"]
## Every key that a machine reads must be here: one that is not is never held off.
const HOST_KEY_NAMES = ["left", "right", "up", "down", "space", "return", "escape", "backspace", "delete", "f1", "f2", "f3", "f4", "f5", "f6", "f7", "shift", "ctrl", "alt"].concat(HOST_LETTERS, HOST_DIGITS)

global heldOver = []            ## the keys that were down then and have not been let go since

## The buttons of a game controller that a machine may be given, and those that were down as it started.
const HOST_BUTTONS = ["a", "b", "x", "y", "start", "select", "up", "right", "down", "left"]
global buttonsOver = []

## Whether the host's keyboard has the key down, whoever it is for (false in a build without one).
func hostKeyDown(name)
    return keyboard <> nil and keyboard.isDown(name)
end

func holdOff()
    heldOver = HOST_KEY_NAMES.filter(hostKeyDown)
    buttonsOver = HOST_BUTTONS.filter(func(name) return gamepad.isDown(name) end)
end

## Whether the key is down for the machine. Any call notices all the keys that were let go, so a key need not be asked for at each image.
func hostKeyHeld(name)
    if #heldOver > 0 then
        heldOver = heldOver.filter(hostKeyDown)
    end
    return hostKeyDown(name) and not heldOver.has(name)
end

## The same as `hostKeyHeld`, for a button of the controller.
func hostButtonHeld(name)
    if #buttonsOver > 0 then
        buttonsOver = buttonsOver.filter(func(held) return gamepad.isDown(held) end)
    end
    return gamepad.isDown(name) and not buttonsOver.has(name)
end

## The bits of the keys that are down for the machine, `keys` being a list of [key, bits].
func hostMask(keys)
    var mask = 0
    for k in keys do
        if hostKeyHeld(k[1]) then
            mask = mask | k[2]
        end
    end
    return mask
end
