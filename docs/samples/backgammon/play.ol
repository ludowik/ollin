## What a frame of backgammon does, with no drawing: the dice thrown and in the air, the moves of a turn made one at a time (a move that can
## only be made one way made by itself), the computer's turn (a search that is given a few milliseconds a frame, and the moves it chose
## played one after the other), the end of a game and what it is worth, taking a move back, and going on with a game that was kept.

import "state.ol"
import "save.ol"
import "sounds.ol"

const ROLL_TIME = 0.55          ## seconds the dice take to settle
const COMPUTER_PAUSE = 0.55     ## seconds before the computer throws the dice, so that its turn is seen to begin
const MIN_THINK = 0.3           ## seconds before the computer plays, however quick the search: a reply that is seen to come
const THINK_BUDGET = 0.006      ## seconds a frame the search may take; the rest of the frame is the game's
const MOVE_GAP = 0.45           ## seconds between two moves of the computer's
const FLIGHT_TIME = 0.28        ## how long a checker takes to go from one point to another
const PASS_TIME = 1.4           ## how long "no move" is shown before the turn goes to the other side
const AUTO_TIME = 0.5           ## how long the only move that can be made waits before it is made

func refreshLegal()
    legal = []
    if phase == "move" and outcome == nil then
        legal = nextMoves(board, who, left, needed)
    end
end

func beginThinking()
    thinker = startThinking(board, who, turnDice(dice[1], dice[2]), LEVELS[levelIdx], rng)
    thought = nil
    plan = nil
end

func stopThinking()
    thinker = nil
    thought = nil
    plan = nil
end

## The turn begins for `who`: nothing thrown, nothing played, nothing chosen.
func beginTurn()
    thinkTime = 0.0
    phase = "roll"
    dice = nil
    left = []
    needed = 0
    done = []
    legal = []
    selected = nil
    noAuto = false
    waitTime = 0.0
    autoTime = 0.0
    turnStart = copyBoard(board)
    stopThinking()
end

## Puts the game in the state a game is in when it begins or goes on.
func settle()
    outcome = nil
    flight = nil
    state = "play"
    beginTurn()
end

## A new game at the level, in the mode and with the first move that the title shows. What was in progress is given up, and is not counted.
func newGame()
    forgetGame()
    board = newBoard()
    who = 1
    turns = 0
    human = humanFirst and 1 or 2
    settle()
end

## Goes on with the game that was kept: the turn it was kept at, with the dice that were thrown.
func continueGame()
    var t = resumable
    mode = t.mode
    levelIdx = t.level
    human = t.human
    humanFirst = human == 1
    who = t.who
    turns = t.turns
    board = {pts: t.board.pts.copy(), bar: t.board.bar.copy(), off: t.board.off.copy()}
    settle()
    if t.dice <> nil then
        dice = t.dice.copy()
        afterRoll(false)
    end
end

## Throws the dice for whoever's turn it is: they are in the air for a moment, and then settle.
func rollDice()
    dice = [rng.randInt(1, 6), rng.randInt(1, 6)]
    phase = "rolling"
    rollTime = 0.0
    playSound(sndDice)
    saveGame()                      ## the throw is kept at once: leaving while the dice are in the air must not throw them again
end

## The dice have settled: the moves that can be played are known, and a turn that has none is given up.
func afterRoll(keep = true)
    left = turnDice(dice[1], dice[2])
    needed = diceToPlay(board, who, left)
    waitTime = 0.0
    autoTime = 0.0
    if needed == 0 then
        phase = "pass"
    else
        phase = "move"
        refreshLegal()
    end
    if keep then
        saveGame()
    end
end

## A turn is over: it goes to the other side, and the game is kept as it stands.
func endTurn()
    turns += 1
    who = 3 - who
    beginTurn()
    saveGame()
end

## The game ended with `winner`: it is worth what it is worth at once, and the screen follows when the checker lands.
func endGame(winner)
    var value = gameValue(board, winner)
    var result = "loss"
    if mode == "two" then
        if winner == 1 then
            result = "win"
        end
    elseif winner == human then
        result = "win"
    end
    outcome = {winner: winner, value: value, result: result}
    recordResult(scoreRow(), result, value)
    forgetGame()
end

func playSoundFor(m, hit)
    if hit then
        playSound(sndHit)
    elseif m.to == OFF then
        playSound(sndOff)
    else
        playSound(sndChecker)
    end
end

## Makes a move of the turn, which must be one of `legal`.
func makeMove(m)
    var hit = applyMove(board, who, m)
    done.push({move: m, hit: hit})
    left.remove(m.die)
    needed -= 1
    selected = nil
    autoTime = 0.0
    flight = {move: m, who: who, hit: hit, t: 0.0, dur: FLIGHT_TIME}
    playSoundFor(m, hit)
    if isOver(board) then
        endGame(winner(board))
    end
    refreshLegal()
end

## The move from `from` to `to`, among those that can be made: when two dice take it there (a checker borne off by either), the smaller,
## which leaves the larger for the rest of the turn.
func pickMove(from, to)
    var best = nil
    for m in legal do
        if m.from == from and m.to == to and (best == nil or m.die < best.die) then
            best = m
        end
    end
    return best
end

## The human moves the checker on `from` to `to`. Whether it went: it is refused outside the human's turn, and when it is not a move.
func humanMove(from, to)
    if not humansTurn() or phase <> "move" then
        return false
    end
    var m = pickMove(from, to)
    if m == nil then
        return false
    end
    makeMove(m)
    return true
end

## The human throws the dice.
func humanRoll()
    if not canRoll() then
        return false
    end
    rollDice()
    return true
end

## Chooses the checker the human moves next, or lets it go; only a point with a move from it can be chosen. Whether it is chosen.
func select(from)
    if not humansTurn() or phase <> "move" then
        return false
    end
    for m in legal do
        if m.from == from then
            selected = from
            return true
        end
    end
    selected = nil
    return false
end

## The destinations of the checker that is chosen.
func destinations()
    var list = []
    if selected == nil then
        return list
    end
    for m in legal do
        if m.from == selected and not list.has(m.to) then
            list.push(m.to)
        end
    end
    return list
end

## The dice still to play: the thrown ones less those the turn has played. The order of `left` is not the order they were thrown in.
func rebuildLeft()
    left = turnDice(dice[1], dice[2])
    for d in done do
        left.remove(d.move.die)
    end
end

## Takes back the last move of the turn. The rest of the turn is the human's to play: what was the only move is not made by itself again.
func takeBackMove()
    if not canUndo() then
        return false
    end
    var d = done.pop()
    undoMove(board, who, d.move, d.hit)
    needed += 1
    rebuildLeft()
    selected = nil
    noAuto = true
    autoTime = 0.0
    refreshLegal()
    playSound(sndClick)
    return true
end

## The move that can be made, when all there is to do is one: the same checker to the same point, whichever die takes it there.
func onlyMove()
    if #legal == 0 then
        return nil
    end
    for m in legal do
        if m.from <> legal[1].from or m.to <> legal[1].to then
            return nil
        end
    end
    return pickMove(legal[1].from, legal[1].to)
end

func land()
    flight = nil
    if outcome <> nil then
        state = "over"
        if outcome.result == "win" then
            playSound(sndWin)
        else
            playSound(sndLose)
        end
        return
    end
    if needed == 0 then
        endTurn()
    end
end

## The computer's turn, once the dice have settled: the search, then the moves it found, one every MOVE_GAP.
func computerStep(dt)
    if plan <> nil then
        waitTime += dt
        if waitTime >= MOVE_GAP and #plan > 0 then
            waitTime = 0.0
            makeMove(plan.dequeue())
        end
        return
    end
    thinkTime += dt
    if thinker == nil then
        beginThinking()
    end
    if thought == nil then
        thought = thinkFor(thinker, THINK_BUDGET)
    end
    if thought <> nil and thinkTime >= MIN_THINK then
        plan = thought
        thought = nil
        thinker = nil
        waitTime = MOVE_GAP
    end
end

## One frame of `dt` seconds.
func updateFrame(dt)
    if state == "title" then
        return
    end
    if flight <> nil then
        flight.t += dt
        if flight.t >= flight.dur then
            land()
        end
        return
    end
    if state <> "play" then
        return
    end
    if phase == "roll" then
        if not isHuman(who) then
            waitTime += dt
            if waitTime >= COMPUTER_PAUSE then
                rollDice()
            end
        end
    elseif phase == "rolling" then
        rollTime += dt
        if rollTime >= ROLL_TIME then
            afterRoll()
        end
    elseif phase == "pass" then
        waitTime += dt
        if waitTime >= PASS_TIME then
            endTurn()
        end
    elseif not isHuman(who) then
        computerStep(dt)
    elseif not noAuto and onlyMove() <> nil then
        autoTime += dt
        if autoTime >= AUTO_TIME then
            makeMove(onlyMove())
        end
    end
end

## A turn that cannot be played is given up now, at a touch, rather than at the end of its wait.
func skipPass()
    if state == "play" and phase == "pass" and flight == nil then
        endTurn()
        return true
    end
    return false
end

## Back to the title: a game in progress is kept, and can be gone on with.
func goTitle()
    stopThinking()
    flight = nil
    state = "title"
end
