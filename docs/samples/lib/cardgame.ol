## A whole patience game around its table: the fingers, the mouse and the keys, the bar and the screens of options, the clock, the sounds, what is kept between two runs. A game
## is its rules (patience.ol), its layout (cardlayout.ol) and its words. Imported with "../lib/cardgame.ol" by the entry file, which calls startCardGame in setup() and relays
## update, draw and keyboard.pressed to updateCardGame, drawCardGame and cardGameKey (freecell/freecell.ol is an example).
##
## The game is described by a map: `name`, the title of the window; `key`, what the names of its stores start with; `deals`, how many numbered deals it has; `deal(number)`, which
## gives the table of one (Patience); `layout(w, h)`, for an area; and `texts`, {title, help} for each language of cardtexts.ol.
##
## A still table is not drawn again: the engine's loop is stopped, and `repaint` asks for a picture when something changed.

import "cardsave.ol"
import "cardtable.ol"
import "cardscreens.ol"
import "cardtexts.ol"
import "pointer.ol"
import "menu.ol"
import "gamekit.ol"

const DEAL_STAGGER = 0.012      ## seconds between two cards of the deal
const LONGEST_FRAME = 1.0       ## seconds a frame counts for at most: the clock does not run while the page is hidden
const TABLE_KEYS = {u: "undo", backspace: "undo", r: "redo", n: "new", escape: "menu", m: "menu"}

global cardSounds = {}          ## by what happened, as CardTable tells it, and "goal", "won", "click", "deal"; empty without a screen
global cardArea = {w: -1, h: -1}

func buildCardSounds()
    cardSounds = {
        play: thudSound(0.09, 190, 300, 0.5, 0.5, 55).volume(0.3),
        goal: sound.tone(sound.note("E5"), 0.12, "triangle").envelope(0.003, 0.05, 0.5, 0.05).volume(0.25),
        refused: sound.tone(120, 0.1, "square").envelope(0.003, 0.03, 0.5, 0.05).volume(0.12),
        won: arpeggioSound(0.9, 392, 98, 8, 2.0).volume(0.25),
        click: clickSound()
    }
    cardSounds.follow = cardSounds.goal
    cardSounds.back = cardSounds.play
    cardSounds.undo = cardSounds.play
    cardSounds.redo = cardSounds.play
end

func startCardGame(game)
    gfx.canvas(W, H, game.name)
    gfx.fitArea()
    gfx.noLoop()
    followPointers()
    usePatienceTexts(game.texts, game.key + ".language")
    restoreLanguage()
    buildCardSounds()
    useCardMenu(game.key + ".sound")
    openCardGame(game)
end

## What needs no screen of the start: the statistics, and the game that was in progress or a new one.
func openCardGame(game)
    session.game = game
    openBook()
    var kept = keptSession()
    if kept == nil then
        newDeal(math.randInt(1, game.deals))
    else
        setTable(kept.number, kept.table)
        session.time = kept.time
    end
end

func repaint()
    if gfx <> nil then
        gfx.redraw()
    end
end

## What the table says of what was done on it.
func tableTold(what)
    var name = what
    if what == "play" and table().piles[table().history.past.last().last().to].kind.goal then
        name = "goal"
    end
    if what <> "refused" and what <> "back" then
        session.stuck = not table().hasMoves()
        if table().isWon() then
            session.won = true
            name = "won"
            countWin()
        end
        saveSession()
    end
    playSound(cardSounds[name])
end

func setTable(number, played)
    session.number = number
    session.view = CardTable(played, tableTold)
    session.time = 0.0
    session.won = false
    session.stuck = not played.hasMoves()
    session.view.layOut(session.game.layout(W, H))
    pointerId = nil
end

## Deals the game `number`. The one it replaces is lost when it had begun, unless it is dealt again.
func newDeal(number)
    if session.view <> nil and number <> session.number and moveCount() > 0 and not session.won then
        countLoss()
    end
    setTable(number, session.game.deal(number))
    session.view.dealFrom(CX - session.view.layout.w / 2, H, DEAL_STAGGER)
    saveSession()
    showScreen("game")
end

func newGame()
    newDeal(math.randInt(1, session.game.deals))
end

## What a button of the bar does, and its key.
func actOnTable(name)
    if name == "undo" then
        session.view.undo()
    elseif name == "redo" then
        session.view.redo()
    elseif name == "new" then
        newGame()
    elseif name == "menu" then
        playSound(cardSounds.click)
        showScreen("options")
    end
end

func cardGameKey(key)
    repaint()
    if session.screen <> "game" then
        keyOnScreen(key)
    elseif session.won then
        if key == "n" or key == "return" or key == "space" then
            newGame()
        elseif key == "escape" or key == "m" then
            showScreen("options")
        end
    elseif TABLE_KEYS[key] <> nil then
        actOnTable(TABLE_KEYS[key])
    end
end

func pointerDown(id, x, y)
    repaint()
    if pointerId <> nil then
        return
    end
    if session.screen <> "game" then
        playSound(cardSounds.click)
        screens[session.screen].press(x, y)
        return
    end
    var buttons = session.view.layout.buttons
    if session.won then
        if inRect(x, y, buttons.menu) then
            actOnTable("menu")
        elseif inRect(x, y, wonLayout().button) then
            newGame()
        end
        return
    end
    for name, r in buttons do
        if inRect(x, y, r) then
            actOnTable(name)
            return
        end
    end
    if session.view.press(x, y) then
        pointerId = id
    end
end

func pointerMove(id, x, y)
    if pointerId == id then
        session.view.drag(x, y)
        repaint()
    end
end

func pointerUp(id, x, y)
    if pointerId == id then
        pointerId = nil
        session.view.release(x, y)
        repaint()
    end
end

func updateCardGame(dt)
    if areaChanged(cardArea) then
        session.view.layOut(session.game.layout(W, H))
        repaint()
    end
    releaseLostPointer(touch.count(), mouse.isDown())
    advanceCardGame(dt)
end

## One frame of `dt` seconds. The picture is asked for before and after: the last one of a card that moves shows it in its place.
func advanceCardGame(dt)
    var view = session.view
    if pointerId == nil and view.held <> nil then
        view.letGo()
    end
    if #view.glides > 0 then
        repaint()
    end
    view.update(dt)
    if #view.glides > 0 then
        repaint()
    end
    if session.screen == "game" and not session.won and moveCount() > 0 then
        var shown = math.floor(session.time)
        session.time += math.min(dt, LONGEST_FRAME)
        if math.floor(session.time) <> shown then
            repaint()
        end
    end
end
