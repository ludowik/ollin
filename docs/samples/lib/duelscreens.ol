## What a touch, a click and a key do on each screen of a game of lib/duel.ol, with no drawing. The rectangles that decide what was hit are the ones the drawing uses. A piece is
## AIMED by pressing or moving over the board and played when the finger lifts over it, so that a finger can choose the place and then let go; a click is both at once.
##
## The game defines playLayout(viewH), the layout of its screen (playFrame and what it adds); aimAt(x, y), the move a point is over, or nil; and keyOnBoard(key), which aims or plays by
## the keys, and says whether the key was one of its own.

import "duel.ol"
import "duellayout.ol"
import "pointer.ol"

const MODES = ["solo", "duo", "watch"]      ## in the order of their buttons

global viewH = TITLE_H      ## the height of the field: it follows the shape of the area

func titleLay()
    return titleLayout(viewH, #duel.levels, #i18n.languages, resumable <> nil, playMode)
end

func playLay()
    return playLayout(viewH)
end

## The move that a point aims at while a game goes on, or nil.
func aimedMove(x, y)
    return state == "play" and aimAt(x, y) or nil
end

func chooseLevel(i)
    levelIdx = math.clamp(i, 1, #duel.levels)
    playSound(sndClick)
end

func chooseRival(i)
    rivalIdx = math.clamp(i, 1, #duel.levels)
    playSound(sndClick)
end

func chooseMode(mode)
    playMode = mode
    playSound(sndClick)
end

func pickLanguage(code)
    chooseLanguage(code)
    playSound(sndClick)
end

## Who plays first is only asked in a game against the computer.
func toggleFirst()
    if playMode == "solo" then
        humanFirst = not humanFirst
        playSound(sndClick)
    end
end

## The choices of the title that are rows of buttons: whether the point was on one.
func pressChoices(lay, x, y)
    for choice in [[lay.modes, func(i) chooseMode(MODES[i]) end], [lay.levels, chooseLevel], [lay.rivals, chooseRival],
                   [lay.languages, func(i) pickLanguage(i18n.languages[i]) end]] do
        var i = choice[1] <> nil and rectIndexAt(choice[1], x, y) or nil
        if i <> nil then
            choice[2](i)
            return true
        end
    end
    return false
end

func pressTitle(x, y)
    var lay = titleLay()
    if pressChoices(lay, x, y) then
        return
    end
    if inRect(x, y, lay.help) then
        openHelp(sndClick)
    elseif lay.first <> nil and inRect(x, y, lay.first) then
        toggleFirst()
    elseif lay.cont <> nil and inRect(x, y, lay.cont) then
        continueGame()
    elseif inRect(x, y, lay.start) then
        newGame()
    end
end

## Whether the left button begins another game; it takes a move back otherwise.
func offersNewGame()
    return state == "over" or isWatched()
end

func pressLeft()
    if offersNewGame() then
        newGame()
    else
        undoMove()
    end
end

## A press in a game or after it: the board is aimed at, the buttons act at once.
func pressPlay(id, x, y)
    var lay = playLay()
    var move = aimedMove(x, y)
    if inRect(x, y, lay.left) then
        pressLeft()
    elseif inRect(x, y, lay.right) then
        goTitle()
    elseif move <> nil then
        pointerId = id
        hover = move
    end
end

## A finger, or the mouse, goes down at x, y. Only one at a time is followed; `id` can be 0, which is why it is compared and never tested.
func pointerDown(id, x, y)
    if pointerId <> nil then
        return
    end
    if helpOpen then
        closeHelp(sndClick)
    elseif state == "title" then
        pressTitle(x, y)
    else
        pressPlay(id, x, y)
    end
end

func pointerMove(id, x, y)
    var move = aimedMove(x, y)
    if move <> nil then
        hover = move
    end
end

## It lifts: a piece is played where it is, when it was aimed and is still over the board.
func pointerUp(id, x, y)
    if pointerId == nil or pointerId <> id then
        return
    end
    pointerId = nil
    var move = aimedMove(x, y)
    if move <> nil then
        hover = move
        humanPlay(move)
    end
end

## The keys "1" to `n`, each with its number.
func digitKeys(n)
    var keys = {}
    for i = 1, n do
        keys["{i}"] = i
    end
    return keys
end

const TITLE_CHOICE_KEYS = {left: true, right: true, up: true, down: true, f: true}      ## the levels and who begins, which two people do not choose

func keyTitle(key)
    if key == "t" then
        chooseMode(MODES[MODES.indexOf(playMode) % #MODES + 1])
    elseif playMode == "duo" and TITLE_CHOICE_KEYS.has(key) then
        return
    elseif key == "left" then
        chooseLevel(levelIdx - 1)
    elseif key == "right" then
        chooseLevel(levelIdx + 1)
    elseif playMode == "watch" and (key == "up" or key == "down") then
        chooseRival(rivalIdx + (key == "up" and 1 or -1))
    elseif key == "up" or key == "down" or key == "f" then
        toggleFirst()
    elseif key == "l" then
        pickLanguage(nextLanguage())
    elseif key == "h" then
        openHelp(sndClick)
    elseif key == "c" and resumable <> nil then
        continueGame()
    elseif key == "space" or key == "return" then
        newGame()
    end
end

func keyPlay(key)
    if key == "escape" or key == "m" then
        goTitle()
    elseif offersNewGame() then
        if key == "space" or key == "return" then
            newGame()
        end
    elseif key == "u" or key == "backspace" then
        undoMove()
    elseif not keyOnBoard(key) and (key == "space" or key == "return") then
        humanPlay(hover)
    end
end

func keyPressed(key)
    if helpOpen then
        closeHelp(sndClick)
    elseif state == "title" then
        keyTitle(key)
    else
        keyPlay(key)
    end
end
