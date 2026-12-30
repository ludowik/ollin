## What the games of lib/duel.ol look like, but for the board: the title, the scores, the line that says whose move it is and how a game ended, the buttons. It only reads the
## state. The game defines pieceColour(player), drawLogo(lay) and drawBoard(lay), and, when it offers the computer against itself, drawPiece(x, y, player) for the title, and says its colours by useLook.

import "duelscreens.ol"

global look = nil           ## the colours: background, ink, dim, and those of drawKey

func useLook(colours)
    look = colours
end

func sideName(player)
    return tr("sides")[player]
end

func drawButton(r, text, enabled, primary)
    drawKey(look, r, text, enabled, primary)
end

## What is said under the board, and its colour: whose move it is, or how the game ended.
func statusText()
    if state == "over" then
        if outcome.winner == 0 then
            return tr("draw"), look.ink
        elseif isWatched() or isShared() then
            return tr("sideWins")(sideName(outcome.winner)), pieceColour(outcome.winner)
        elseif outcome.winner == human then
            return tr("youWin"), pieceColour(human)
        end
        return tr("computerWins"), pieceColour(outcome.winner)
    end
    if outcome <> nil then
        return "", look.ink                    ## the piece that ended the game is still on its way
    end
    var who = toMove(game)
    if isWatched() or isShared() then
        return tr("sideTurn")(sideName(who)), pieceColour(who)
    elseif who <> human then
        return tr("thinking") + dots(), look.dim
    end
    return tr("yourMove"), pieceColour(human)
end

func headline()
    if isWatched() then
        return tr("watched")(sideName(1), levelName(), sideName(2), levelLabel(rivalIdx))
    elseif isShared() then
        return tr("shared")
    end
    return tr("youPlay")(levelName(), sideName(human))
end

func drawPlay()
    var lay = playLay()
    label(tr("title"), VIEW_W / 2, lay.headerY + 24, 28, look.ink, "center")
    label(headline(), VIEW_W / 2, lay.headerY + 50, 15, look.dim, "center")
    drawBoard(lay)
    var text, col = statusText()
    label(text, VIEW_W / 2, lay.statusY, 22, col, "center")
    if offersNewGame() then
        drawButton(lay.left, tr("playAgain"), true, state == "over")
    else
        drawButton(lay.left, tr("undo"), canUndo(), false)
    end
    drawButton(lay.right, tr("menu"), true, false)
end

func drawTitle()
    var lay = titleLay()
    drawLogo(lay)
    label(tr("title"), VIEW_W / 2, lay.titleY, 38, look.ink, "center")
    label(tr("subtitle"), VIEW_W / 2, lay.subtitleY, 16, look.dim, "center")
    if lay.modes <> nil then
        for i, r in lay.modes do
            drawButton(r, tr("modes")[MODES[i]], true, MODES[i] == playMode)
        end
    end
    if lay.levels <> nil then
        for i, r in lay.levels do
            drawButton(r, levelLabel(i), true, i == levelIdx)
        end
    end
    if lay.rivals <> nil then
        for i, r in lay.rivals do
            drawButton(r, levelLabel(i), true, i == rivalIdx)
        end
        for player, at in lay.marks do
            drawPiece(at.x, at.y, player)
        end
    elseif lay.first <> nil then
        drawButton(lay.first, humanFirst and tr("youFirst") or tr("computerFirst"), true, false)
    end
    for i, r in lay.languages do
        drawButton(r, i18n.languages[i].upper(), true, i18n.languages[i] == i18n.lang)
    end
    drawButton(lay.help, tr("howTo"), true, false)
    if lay.note <> nil then
        drawNote(lay.note, tr("sharedNote"))
    elseif playMode == "watch" then
        drawNote(lay.scores, tr("watchNote"))
    else
        drawScores(lay.scores)
    end
    if lay.cont <> nil then
        drawButton(lay.cont, tr("continue")(#resumable.moves), true, true)
        drawButton(lay.start, tr("newGame"), true, false)
    else
        drawButton(lay.start, tr("play"), true, true)
    end
end

func drawPanel(r)
    gfx.noStroke()
    gfx.fill(look.off)
    gfx.rect(r.x, r.y, r.w, r.h, 12)
end

func drawNote(r, text)
    drawPanel(r)
    label(text, r.x + r.w / 2, r.y + r.h / 2, 16, look.dim, "center")
end

## The scores of the level the title shows.
func drawScores(r)
    drawPanel(r)
    var mid = r.x + r.w / 2
    var s = book.entries[levelIdx]
    label(tr("levelOf")(levelName()), mid, r.y + 22, 16, look.dim, "center")
    label(tr("record")(s.wins, s.losses, s.draws), mid, r.y + 54, 20, look.ink, "center")
    var fastest = s.fastest > 0 and tr("moves")(s.fastest) or tr("none")
    label(tr("bestRun")(s.bestStreak, fastest), mid, r.y + 92, 15, look.dim, "center")
end

func drawDuel()
    gfx.clear(look.background)
    gfx.segments(24)                       ## the corners and the pieces are small: the default 64 segments each would be thousands of triangles
    if helpOpen then
        drawHelpPage(helpArea(viewH), look.ink, look.dim)
    elseif state == "title" then
        drawTitle()
    else
        drawPlay()
    end
end
