## FreeCell: bring the 52 cards to the four goals, by suit and from the ace, with four free cells to put cards aside. Nearly every deal can be won, and each has a number, the one
## it has in the FreeCell of Windows. The rules are described in rules.ol and played by the base that patience games share (lib/patience.ol, lib/cardtable.ol).

import "rules.ol"
import "layout.ol"
import "draw.ol"
import "../lib/cardtable.ol"
import "../lib/pointer.ol"

const DEALS = 32000             ## the deals of the FreeCell of Windows, the only ones whose name is known
const DEAL_STAGGER = 0.012      ## seconds between two cards of the deal
const KEYS = {u: "undo", backspace: "undo", r: "redo", n: "new"}

global view = nil               ## the table on the screen (CardTable)
global number = 0
global size = {w: -1, h: -1}

func told(what)
end

func newGame(deal)
    number = deal
    view = CardTable(newFreecell(deal), told)
    view.layout = freecellLayout(W, H)
    view.dealFrom(CX - view.layout.w / 2, H, DEAL_STAGGER)
end

func setup()
    gfx.canvas(W, H, "FreeCell")
    gfx.fitArea()
    followPointers()
    newGame(math.randInt(1, DEALS))
end

func layOutTable()
    if areaChanged(size) then
        view.layout = freecellLayout(W, H)
    end
end

## What a button of the bar and its key do.
func act(name)
    if name == "undo" then
        view.undo()
    elseif name == "redo" then
        view.redo()
    elseif name == "new" then
        newGame(math.randInt(1, DEALS))
    end
end

func keyboard.pressed(key)
    var name = KEYS[key]
    if name <> nil then
        act(name)
    end
end

func pointerDown(id, x, y)
    if pointerId <> nil then
        return
    end
    for name, r in view.layout.buttons do
        if inRect(x, y, r) then
            act(name)
            return
        end
    end
    if view.press(x, y) then
        pointerId = id
    end
end

func pointerMove(id, x, y)
    if pointerId == id and pointerId <> nil then
        view.drag(x, y)
    end
end

func pointerUp(id, x, y)
    if pointerId == id and pointerId <> nil then
        pointerId = nil
        view.release(x, y)
    end
end

func update(dt)
    releaseLostPointer(touch.count(), mouse.isDown())
    if pointerId == nil and view.held <> nil then
        view.letGo()
    end
    layOutTable()
    view.update(dt)
end

func draw()
    layOutTable()
    drawTable(view, number)
end
