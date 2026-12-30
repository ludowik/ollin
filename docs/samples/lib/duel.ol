## A board game played one piece at a time against the computer, by two people on the same screen, or by the computer against itself, with no drawing: the piece on its way to its place, the computer's turn (a
## search that is given a few milliseconds a frame), the end of a game and what it is worth, taking a move back, and the game that is kept between two runs. Shared by Connect
## Four and tic-tac-toe, with duellayout.ol, duelscreens.ol, dueldraw.ol, dueltexts.ol and duelgame.ol, the whole of a game. Imported with "../lib/duel.ol".
##
## A game says what it is by useDuel, and defines the functions of its board: newBoard(), a map with `count`, how many pieces are down, and `moves`, the list of what was
## played, whole numbers; toMove(b), 1 or 2; canPlay(b, move), openMoves(b), playMove(b, move) and undo(b); justWon(b), winner(b) and isFull(b); and winningCells(b), what the end of a
## game lights. Also bestMove(b, level, rng), its search, which calls checkpoint() now and then, and arrivalOf(move), the piece
## on its way: {who, t: 0.0, dur} and what the drawing needs.

import "gamekit.ol"
import "i18n.ol"
import "scorebook.ol"

const MIN_THINK = 0.45          ## seconds before the computer answers, however quick the search: a reply that is seen to come
const THINK_BUDGET = 0.006      ## seconds a frame the search may take; the rest of the frame is the game's
const GAME_VERSION = 1
const SCORES_VERSION = 1
const NOBODY = 0               ## what `human` is when the computer plays both sides, and when two people do
const BOTH = 3

global duel = nil           ## what the game is: see useDuel
global state = "title"      ## "title", "play" or "over"
global game = nil           ## the board and the moves made
global human = 1            ## the number of the human player: 1 plays first; or NOBODY, or BOTH
global levelIdx = 2         ## the level the title shows, and the game in progress is played at: an index into duel.levels
global rivalIdx = 2         ## the level of player 2 when the computer plays both sides, levelIdx being that of player 1
global humanFirst = true    ## what the title says about who plays first
global playMode = "solo"    ## what the title says about who plays: "solo", against the computer, "duo", two people, or "watch", the computer against itself
global thinker = nil        ## the computer's search, a coroutine, while it is its turn
global thought = nil        ## the move the search has found, kept until the computer has been seen to think for a moment
global thinkTime = 0.0
global arrival = nil        ## the piece on its way to its place: {who, t, dur} and what the game adds
global outcome = nil        ## how the game ended: {result ("win", "loss" or "draw" for the human), winner (1, 2, or 0 for a draw), cells}
global hover = 1            ## the move the next piece is aimed at
global rng = Random()
global resumable = nil      ## a game in progress that was kept, which the title can go on with
global book = nil           ## the scores of each level
global sndPlace = nil       ## the two sounds of a piece, played and in its place, are the game's
global sndLand = nil
global sndWin = nil
global sndLose = nil
global sndDraw = nil
global sndClick = nil

## `description`: `key`, what the names of its stores start with; `levels`, a list of {name, blunder} and what its search needs, `blunder` being the chance that the computer
## plays at random instead of the move it found, which makes a level beatable without making it play stupidly in between; `aim`, the move the aim starts at;
## and `mostMoves`, the most one player makes in a game.
func useDuel(description)
    duel = description
    game = newBoard()
    hover = duel.aim
    book = newBook(duel.key + ".scores", SCORES_VERSION, #duel.levels, {fastest: [0, duel.mostMoves]})     ## `fastest`, the fewest moves a win took, is 0 until a game is won
end

func buildDuelSounds()
    sndWin = arpeggioSound(0.7, 392, 98, 7, 2.2).volume(0.2)
    sndLose = arpeggioSound(0.7, 330, -60, 6, 2.5).volume(0.2)
    sndDraw = sound.tone(260, 0.35, "triangle").envelope(0.005, 0.05, 0.5, 0.2).volume(0.16)
    sndClick = clickSound()
end

## What a level is called in the language of the moment.
func levelLabel(i)
    return tr("levels")[duel.levels[i].name]
end

func levelName()
    return levelLabel(levelIdx)
end

## Whether the game on the board has nobody but the computer.
func isWatched()
    return human == NOBODY
end

## Whether two people play on the same screen.
func isShared()
    return human == BOTH
end

## Whether one person plays against the computer, which is what the scores count.
func isSolo()
    return human == 1 or human == 2
end

func playedByHuman(player)
    return human == player or isShared()
end

## The result for the human, "win", "loss" or "draw", of a game that ended with `winner`. Between two people or two computers a win is a win.
func resultFor(winner)
    if winner == 0 then
        return "draw"
    elseif winner == human or not isSolo() then
        return "win"
    end
    return "loss"
end

## How many pieces the human has played: the first player has played one more than the second when the count is odd.
func humanMoves()
    return (game.count + 2 - human) // 2
end

func humansTurn()
    return state == "play" and arrival == nil and playedByHuman(toMove(game))
end

## Whether a move can be taken back now. When the computer opens, its opening piece is not the human's to take back.
func canUndo()
    return state == "play" and not isWatched() and arrival == nil and game.count > (if human == 2 then 1 else 0)
end

## The board that a list of moves makes, or nil when the list is not a game that can have been played: a move that is refused, or one after the game was won. What a save is
## checked with.
func replay(moves)
    var b = newBoard()
    for move in moves do
        if not canPlay(b, move) or justWon(b) then
            return nil
        end
        playMove(b, move)
    end
    return b
end

## The move the computer plays at a level: the search's, or one at random when it blunders. `b` is changed while it thinks and put back before it answers.
func chooseMove(b, level, rng)
    if level.blunder > 0 and rng.rand() < level.blunder then
        var open = openMoves(b)
        return open[rng.randInt(1, #open)]
    end
    return bestMove(b, level, rng)
end

## A coroutine that works the move out on a COPY of the game, so that the game goes on being drawn, and read, meanwhile.
func startThinking(b, level, rng)
    var copy = replay(b.moves)
    return coroutine.create(func()
        return chooseMove(copy, level, rng)
    end)
end

func beginThinking()
    var level = if isWatched() and toMove(game) == 2 then rivalIdx else levelIdx
    thinker = startThinking(game, duel.levels[level], rng)
    thought = nil
    thinkTime = 0.0
end

func stopThinking()
    thinker = nil
    thought = nil
end

## Puts the game in the state a game is in when it begins or goes on: nothing on its way, nothing being thought, nobody has won.
func settle()
    outcome = nil
    arrival = nil
    stopThinking()
    hover = duel.aim
    state = "play"
    if not playedByHuman(toMove(game)) then
        beginThinking()
    end
end

## A new game as the title says. What was in progress is given up, and is not counted; the computer against itself leaves it alone.
func newGame()
    if playMode == "watch" then
        human = NOBODY
    else
        human = if playMode == "duo" then BOTH elseif humanFirst then 1 else 2
        forgetGame()
    end
    game = newBoard()
    settle()
end

## Goes on with the game that was kept.
func continueGame()
    var t = resumable
    levelIdx = t.level
    human = t.human
    playMode = if isShared() then "duo" else "solo"
    if isSolo() then
        humanFirst = human == 1
    end
    game = replay(t.moves)
    settle()
end

## A game ended at `level` ("win", "loss" or "draw" for the human), after `moves` moves of the human's.
func recordResult(level, result, moves)
    var s = countResult(book, level, result)
    if result == "win" then
        s.fastest = lesser(s.fastest, moves)
    end
    saveBook(book)
end

## The game ended with `winner` (1, 2, or 0 for a draw): it is worth what it is worth at once, and the screen follows when the piece is in its place.
func endGame(winner)
    outcome = {winner: winner, result: resultFor(winner), cells: winningCells(game)}
    if isSolo() then
        recordResult(levelIdx, outcome.result, humanMoves())
    end
    if not isWatched() then
        forgetGame()
    end
end

## Plays a piece for whoever's turn it is, by a move that is open.
func playPiece(move)
    arrival = arrivalOf(move)
    playMove(game, move)
    playSound(sndPlace)
    if justWon(game) then
        endGame(winner(game))
    elseif isFull(game) then
        endGame(0)
    else
        saveGame()
    end
end

## The human plays `move`. Whether it was played: it is refused outside the human's turn, while a piece is on its way, and where there is no room.
func humanPlay(move)
    if humansTurn() and canPlay(game, move) then
        playPiece(move)
        return true
    end
    return false
end

func land()
    arrival = nil
    playSound(sndLand)
    if outcome == nil then
        if not playedByHuman(toMove(game)) then
            beginThinking()
        end
        return
    end
    state = "over"
    playSound({win: sndWin, loss: sndLose, draw: sndDraw}[outcome.result])
end

func think(dt)
    thinkTime += dt
    if thought == nil then
        thought = thinkFor(thinker, THINK_BUDGET)
    end
    if thought <> nil and thinkTime >= MIN_THINK then
        var move = thought
        stopThinking()
        playPiece(move)
    end
end

## One frame of `dt` seconds.
func updateFrame(dt)
    if state == "title" then
        return
    end
    if arrival <> nil then
        arrival.t += dt
        if arrival.t >= arrival.dur then
            land()
        end
    elseif state == "play" and thinker <> nil then
        think(dt)
    end
end

## Takes back the human's last piece, and the computer's reply to it, which brings the game back to the human's turn; between two people, the last piece.
func undoMove()
    if not canUndo() then
        return false
    end
    stopThinking()
    undo(game)
    while not playedByHuman(toMove(game)) and game.count > 0 do
        undo(game)
    end
    if not playedByHuman(toMove(game)) then
        beginThinking()
    end
    saveGame()
    playSound(sndClick)
    return true
end

## Back to the title: a game in progress is kept, and can be gone on with.
func goTitle()
    stopThinking()
    arrival = nil
    state = "title"
end

## The save of a game in progress: the list of the moves played, the level, and who the human is (1, 2 or BOTH). The position is played again from the list when the game comes back, which
## keeps the save small and easy to check: a list that is not a game that can have been played makes the whole save refused, and the game starts as if there were none. Only a game
## that is going on is kept; a finished one is in the scores, and one of the computer against itself is nobody's.
func gameKey()
    return duel.key + ".game"
end

func gameSaveState()
    return {v: GAME_VERSION, level: levelIdx, human: human, moves: game.moves.copy()}
end

## Whether what was read back is a game that can be played on from where it was left.
func gameSaveValid(t)
    if typeof(t) <> "map" or t.v <> GAME_VERSION then
        return false
    end
    if not isWhole(t.level, 1, #duel.levels) or not isWhole(t.human, 1, BOTH) then
        return false
    end
    if typeof(t.moves) <> "array" then
        return false
    end
    var b = replay(t.moves)
    return b <> nil and not justWon(b) and not isFull(b)
end

func forgetGame()
    data.delete(gameKey())
    resumable = nil
end

## Keeps the game in progress. A game with nothing on the board is nothing to go on with, and takes back what an earlier one had kept.
func saveGame()
    if state <> "play" or isWatched() then
        return
    end
    if game.count == 0 then
        forgetGame()
        return
    end
    var t = gameSaveState()
    data.set(gameKey(), t)
    resumable = t
end

## At the start: the game a previous run kept, when there is one to trust.
func loadGame()
    resumable = trusted(data.get(gameKey()), gameSaveValid)
end

## The program begins: a game that was kept goes on at once, with no button to press; the title comes first otherwise.
func resumeKept()
    loadGame()
    if resumable <> nil then
        continueGame()
    end
end
