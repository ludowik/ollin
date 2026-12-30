## The rules of a patience game, without a screen: piles of cards, what may move where, the steps played, undone and played again, and how a game is won. A game is
## DESCRIBED, by a map of rules, and `Patience` plays it (freecell/rules.ol and klondike/rules.ol are).
##
## The rules: `decks`, the number of decks; `piles`, the piles of the table in their order, as [kind, how many]; `deal(table, order)`, which lays the cards out with `put`;
## `kinds`, what each kind of pile does; and, when the game has them, `atOnce(table, to)`, the most cards that move together to the pile `to`, and `safe(table, card)`,
## whether a card may go to a goal by itself (safeByColours is one). A kind of pile is a map; what is left out is not allowed:
##   first      what an empty pile takes: a rank, or ANY_RANK
##   step       the rank of the next card, from the one under it: 1 going up, -1 going down; without it, the pile holds one card
##   suits      which suits follow one another: a value of Follow
##   run        which suits make a run that moves as one, a value of Follow; without it, only the top card moves, and only one is taken at a time
##   gives      whether its cards may be taken
##   goal       the game is won when every card is on such a pile
##   faceDown   its cards are face down (a stock); in the other piles the top card is always turned up
##   turn       for a stock, `turn(table)`: the step (a list of moves) that turning it plays, or nil
##   shows      how many of its last cards show, when the layout spreads them (1 without it)
##   want       for a kind that takes cards, how much a card sent without a place wants it, [when it has cards, when it is empty]: the smallest goes first
##
## Imported with a path relative to the importing file, "../lib/patience.ol".

import "cards.ol"
import "history.ol"
import "keep.ol"

const ANY_RANK = 0

enum Follow
    SAME_SUIT, OTHER_COLOUR, ANY_SUIT
end

func follows(rule, below, card)
    if rule == Follow.SAME_SUIT then
        return suitOf(below) == suitOf(card)
    end
    return rule == Follow.ANY_SUIT or isRed(below) <> isRed(card)
end

## A step without what undoing it needs: its moves as [from, to, n].
func bareStep(step)
    return step.map(func(move) return [move.from, move.to, move.n] end)
end

## Whether the moves of `step` start with those of `start`.
func startsWith(step, start)
    for i, move in start do
        var other = step[i]
        if other == nil or move.from <> other.from or move.to <> other.to or move.n <> other.n then
            return false
        end
    end
    return true
end

## Whether no card left in the game can need `card` to lie on: those of the other colour, one rank lower, are all on a goal. For a game of one deck whose columns
## alternate the colours.
func safeByColours(table, card)
    var up = 0
    for pile in table.piles do
        if pile.kind.goal and #pile.cards > 0 and isRed(pile.cards[1]) <> isRed(card) and rankOf(pile.cards.last()) >= rankOf(card) - 1 then
            up += 1
        end
    end
    return up == 2 or rankOf(card) <= 2
end

class Patience
    ## `order` is the cards of the decks, in the order they are dealt.
    func init(rules, order)
        self.rules = rules
        self.piles = []
        self.firsts = {}
        for entry in rules.piles do
            self.firsts[entry[1]] = #self.piles + 1
            for i = 1, entry[2] do
                self.piles.push({name: entry[1], kind: rules.kinds[entry[1]], cards: [], down: 0})
            end
        end
        self.history = History()
        rules.deal(self, order)
    end

    ## The number of the first pile of the kind called `name`; the others follow it.
    func first(name)
        return self.firsts[name]
    end

    ## How many piles of the kind called `name` are empty.
    func emptyPiles(name)
        return #self.piles.filter(func(pile) return pile.name == name and #pile.cards == 0 end)
    end

    ## Deals a card on the pile `p`, face down when `down` is true or when its kind says so.
    func put(p, card, down = false)
        var pile = self.piles[p]
        pile.cards.push(card)
        if down or pile.kind.faceDown then
            pile.down = #pile.cards
        end
    end

    ## Whether `card` may lie on `below` in a pile of this kind, the suits following `rule`.
    func isNext(kind, rule, below, card)
        return rankOf(card) == rankOf(below) + kind.step and follows(rule, below, card)
    end

    ## How many cards, from the top of the pile `p`, may be taken together.
    func runLength(p)
        var pile = self.piles[p]
        var cards = pile.cards
        var most = #cards - pile.down
        if not pile.kind.gives or most == 0 then
            return 0
        end
        if pile.kind.run == nil then
            return 1
        end
        var n = 1
        while n < most and self.isNext(pile.kind, pile.kind.run, cards[#cards - n], cards[#cards - n + 1]) do
            n += 1
        end
        return n
    end

    ## Whether the pile `p` takes a run of `n` cards whose lowest is `card`, whatever the number of cards that move at once.
    func takes(p, card, n)
        var pile = self.piles[p]
        var kind = pile.kind
        if n > 1 and kind.run == nil then
            return false
        end
        if #pile.cards == 0 then
            return kind.first <> nil and (kind.first == ANY_RANK or kind.first == rankOf(card))
        end
        return kind.step <> nil and self.isNext(kind, kind.suits, pile.cards.last(), card)
    end

    func canMove(from, to, n)
        return n >= 1 and n <= self.runLength(from) and self.lets(from, to, n)
    end

    ## The rest of canMove, once the `n` top cards of the pile `from` are known to make a run.
    func lets(from, to, n)
        var cards = self.piles[from].cards
        return self.takes(to, cards[#cards - n + 1], n) and (n == 1 or self.rules.atOnce == nil or n <= self.rules.atOnce(self, to))
    end

    ## Whether the move changes something: a whole pile sent to an empty one of the same kind does not.
    func isUseful(from, to, n)
        var source = self.piles[from]
        var target = self.piles[to]
        return n < #source.cards or #target.cards > 0 or source.name <> target.name
    end

    ## The moves of the `n` top cards of the pile `from`, the useless ones left out.
    func movesFrom(from, n)
        var list = []
        if n > self.runLength(from) then
            return list
        end
        for to = 1, #self.piles do
            if self.lets(from, to, n) and self.isUseful(from, to, n) then
                list.push({from: from, to: to, n: n})
            end
        end
        return list
    end

    ## Every move there is, but the turning of a stock.
    func allMoves()
        var list = []
        for from = 1, #self.piles do
            for n = 1, self.runLength(from) do
                list = list.concat(self.movesFrom(from, n))
            end
        end
        return list
    end

    ## The place the `n` top cards of the pile `from` want most, as a move, or nil when nothing takes them. A card on a goal is where it is wanted: it is only dragged away.
    func bestMove(from, n)
        if self.piles[from].kind.goal then
            return nil
        end
        var best = nil
        var bestWant = nil
        for move in self.movesFrom(from, n) do
            var pile = self.piles[move.to]
            var want = pile.kind.want[if #pile.cards == 0 then 2 else 1]
            if best == nil or want < bestWant then
                best = move
                bestWant = want
            end
        end
        return best
    end

    func applyAll(moves)
        for move in moves do
            self.apply(move)
        end
    end

    ## The last move first.
    func revertAll(moves)
        for i = #moves, 1, -1 do
            self.revert(moves[i])
        end
    end

    ## The whole table, face-down cards counted, as one text: two tables are the same when their texts are.
    func text()
        return self.piles.map(func(pile) return "{pile.down}:" + pile.cards.join() end).join("/")
    end

    ## Whether something can still be played: a move there is, or one that turning the stock brings. A stock that goes round with nothing to play is not one.
    func hasMoves()
        var turned = []
        var seen = {}
        var found = #self.allMoves() > 0
        var step = self.stockStep()
        while not found and step <> nil do
            self.applyAll(step)
            turned = turned.concat(step)
            var now = self.text()
            found = #self.allMoves() > 0
            step = if not seen[now] then self.stockStep() else nil
            seen[now] = true
        end
        self.revertAll(turned)
        return found
    end

    ## The step that turning the stock plays, or nil when there is none or when it cannot be turned.
    func stockStep()
        for pile in self.piles do
            if pile.kind.turn <> nil then
                return pile.kind.turn(self)
            end
        end
        return nil
    end

    func isWon()
        var count = 0
        for pile in self.piles do
            if pile.kind.goal then
                count += #pile.cards
            end
        end
        return count == DECK * self.rules.decks
    end

    ## A card that can go to a goal and will not be missed, as a move, or nil.
    func safeMove()
        if self.rules.safe == nil then
            return nil
        end
        for from, pile in self.piles do
            for move in self.movesFrom(from, 1) do
                if self.piles[move.to].kind.goal and self.rules.safe(self, pile.cards.last()) then
                    return move
                end
            end
        end
        return nil
    end

    ## Plays a step, a list of moves that is undone as one. A move keeps what undoing it needs.
    func play(step)
        var moves = step.map(func(move) return move.copy() end)
        self.applyAll(moves)
        self.history.add(moves)
    end

    ## Plays a move that follows from the last step (a card that goes to its goal by itself): both are undone together.
    func follow(move)
        if #self.history.past == 0 then
            self.play([move])
            return
        end
        self.apply(move)
        self.history.past.last().push(move)
        self.history.future = []
    end

    ## Plays every card that is safe on its goal, as part of the last step.
    func followAll()
        var move = self.safeMove()
        while move <> nil do
            self.follow(move)
            move = self.safeMove()
        end
    end

    ## The step taken back or played again, or nil when there is none.
    func undo()
        var step = self.history.undo()
        if step <> nil then
            self.revertAll(step)
        end
        return step
    end

    func redo()
        var step = self.history.redo()
        if step <> nil then
            self.applyAll(step)
        end
        return step
    end

    func apply(move)
        var source = self.piles[move.from]
        var target = self.piles[move.to]
        move.fromDown = source.down
        self.carry(source, target, move.n)
        self.turnUp(source)
        self.turnUp(target)
    end

    func revert(move)
        var source = self.piles[move.from]
        var target = self.piles[move.to]
        self.carry(target, source, move.n)
        source.down = move.fromDown
        self.turnUp(target)
    end

    ## The `n` top cards of `source` go to `target`: in the same order, or turned over as one packet when they are turned from one side to the other.
    func carry(source, target, n)
        var packet = []
        for i = 1, n do
            packet.push(source.cards.pop())
        end
        if source.kind.faceDown == target.kind.faceDown then
            packet.reverse()
        end
        for card in packet do
            target.cards.push(card)
        end
    end

    func turnUp(pile)
        if pile.kind.faceDown then
            pile.down = #pile.cards
        else
            pile.down = math.clamp(pile.down, 0, math.max(0, #pile.cards - 1))
        end
    end

    ## A game is kept as what was played since the deal, not as the piles: it is replayed when it comes back, each move being checked, so that whatever the store holds,
    ## the cards are those of the deal and lie where the rules allow.

    func record()
        return {past: self.history.past.map(bareStep), future: self.history.future.map(bareStep)}
    end

    ## Plays what `record` gave on a table that has just been dealt. False, the table being left where the replay stopped, when it cannot be trusted.
    func replay(kept)
        if typeof(kept) <> "map" or typeof(kept.past) <> "array" or typeof(kept.future) <> "array" then
            return false
        end
        ## What was undone last is to be played again first: it is the end of the list.
        var ahead = kept.future.copy().reverse()
        for bare in kept.past.concat(ahead) do
            if not self.replayStep(bare) then
                return false
            end
        end
        for i = 1, #ahead do
            self.undo()
        end
        return true
    end

    func replayStep(bare)
        if not isArrayOf(bare, 1, 1000, func(entry) return isWholes(entry, 3, 1, 1000) end) then
            return false
        end
        var step = bare.map(func(entry) return {from: entry[1], to: entry[2], n: entry[3]} end)
        var turned = self.stockStep()
        var given = if turned <> nil and startsWith(step, turned) then #turned else 0       ## the moves that the stock gives, which no rule of the piles allows
        for i, move in step do
            if move.from > #self.piles or move.to > #self.piles or (i > given and not self.canMove(move.from, move.to, move.n)) then
                return false
            end
            self.apply(move)
        end
        self.history.add(step)
        return true
    end
end
