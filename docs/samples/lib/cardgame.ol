## A whole patience game around its table: the fingers, the mouse and the keys, the bar and the screens of options, the clock, the sounds, what is kept between two runs. A game
## is its rules (patience.ol), its layout (cardlayout.ol) and its words. Imported with "../lib/cardgame.ol" by the entry file, which calls startCardGame in setup() and relays
## update, draw and keyboard.pressed to updateCardGame, drawCardGame and cardGameKey (freecell/freecell.ol is an example).
##
## The game is described by a map: `name`, the title of the window; `key`, what the names of its stores start with; `deals`, how many numbered deals it has; `deal(number, variant)`, which
## always gives the same table (Patience) for the same ones; `layout(w, h)`, for an area; and `texts`, {help} for each language, as
## cardtexts.ol says. A game that can be played in several ways has `variants`, how many there are; the player chooses one in the options, and each has its statistics.
##
## A still table is not drawn again: the engine's loop is stopped, and `repaint` asks for a picture when something changed.

import "cardsave.ol"
import "cardtable.ol"
import "cardscreens.ol"
import "cardtexts.ol"
import "pointer.ol"
import "gamekit.ol"

const DEAL_STAGGER = 0.012      ## seconds between two cards of the deal
const KEEP_TIME = 5             ## the clock is kept every so many seconds, a player who thinks for long making no move that would keep it
const LONGEST_FRAME = 1.0       ## seconds a frame counts for at most: the clock does not run while the page is hidden
const TABLE_KEYS = {u: "undo", backspace: "undo", r: "redo", n: "new", escape: "menu", m: "menu"}

global cardSounds = {}          ## by what happened, as CardTable tells it, and "goal", "won" and "click"; empty without a screen
global cardArea = {w: -1, h: -1}         ## the area the layout is for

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
    gfx.antialias(true, 2)      ## the default reach smears the thin letters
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
    session.view = nil
    openBook()
    readChosenVariant()
    var kept = keptSession()
    if kept == nil then
        newDeal(math.randInt(1, game.deals))
    else
        setTable(kept.number, kept.variant, kept.table)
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
        if table().isWon() then
            name = "won"
            winGame()
        else
            session.stuck = not table().hasMoves()
        end
        saveSession()
    end
    playSound(cardSounds[name])
end

func setTable(number, variant, played)
    session.number = number
    session.variant = variant
    session.view = CardTable(played, tableTold)
    session.time = 0.0
    session.won = false
    session.stuck = not played.hasMoves()
    areaChanged(cardArea)
    session.view.layOut(session.game.layout(W, H))
    pointerId = nil
end

## A game that is left while its last cards go up by themselves is played to the end first: it can be won.
func finishFollowing()
    if session.view.following then
        table().followAll()
        if table().isWon() then
            winGame()
        end
    end
end

## Deals the game `number`, by the variant that is chosen. The one it replaces is lost when it had begun, unless it is dealt again.
func newDeal(number, variant = nil)
    variant = variant or session.chosen
    if session.view <> nil and not session.won then
        finishFollowing()
        if not session.won and (number <> session.number or variant <> session.variant) and moveCount() > 0 then
            countLoss()
        end
    end
    setTable(number, variant, session.game.deal(number, variant))
    session.view.dealFrom(CX - session.view.layout.w / 2, H, DEAL_STAGGER)
    saveSession()
    showScreen("game")
end

func newGame()
    newDeal(math.randInt(1, session.game.deals))
end

## The next variant is chosen. A game in progress ends by the one it began with; a deal that nobody has touched is dealt again by the new one.
func switchVariant()
    chooseVariant(session.chosen % variantCount() + 1)
    if not hasStarted() then
        setTable(session.number, session.chosen, session.game.deal(session.number, session.chosen))
    end
end

## What a button of the bar does, and its key. A game that is won is not taken back.
func actOnTable(name)
    if name == "undo" and not session.won then
        session.view.undo()
    elseif name == "redo" and not session.won then
        session.view.redo()
    elseif name == "new" then
        newGame()
    elseif name == "menu" then
        pointerId = nil
        playSound(cardSounds.click)
        showScreen("options")
    end
end

func cardGameKey(key)
    repaint()
    if session.screen <> "game" then
        keyOnScreen(key)
    elseif TABLE_KEYS[key] <> nil then
        actOnTable(TABLE_KEYS[key])
    elseif endShown() and (key == "return" or key == "space") then
        newGame()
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
    var name = rectIndexAt(session.view.layout.buttons, x, y)
    if name <> nil then
        actOnTable(name)
    elseif endShown() then
        pressEnd(x, y)
    elseif not session.won and session.view.press(x, y) then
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

## One frame of `dt` seconds. A picture is still asked for when the last card stops: it shows it in its place.
func advanceCardGame(dt)
    var view = session.view
    if pointerId == nil and view.held <> nil then
        view.letGo()
    end
    var moving = #view.glides > 0
    view.update(dt)
    if moving or #view.glides > 0 then
        repaint()
    end
    if session.screen == "game" and not session.won and not session.stuck and moveCount() > 0 then
        var shown = math.floor(session.time)
        session.time += math.min(dt, LONGEST_FRAME)
        var now = math.floor(session.time)
        if now <> shown then
            repaint()
            if now % KEEP_TIME == 0 then
                saveSession()
            end
        end
    end
end
