## A patience game on the screen: where each card is, the finger or the mouse that takes a run and puts it down, the tap that sends it where it is wanted most, and the cards
## that glide to their place. What may be played is patience.ol's to say. Only draw() needs a screen. Imported with "../lib/cardtable.ol".
##
## A game gives a layout, a map {w, spots}: the width of a card, and for each pile {x, y, fan, reach}: the corner of its first card, how far down each card shows over the
## next (0 for cards that hide one another), and the height the pile must not go past, its cards closing up to stay above it.
##
## Everything that moves does so in one way: `change` runs what changes the table, and every card whose place is not the same any more glides from where it is SEEN, be it in
## the hand, or on its way already. A game is told what happened by `told(what)`: "play", "follow" (a card went to a goal by itself), "undo", "redo", "refused" (nothing takes the
## card that was sent) or "back" (a run was let go where it cannot lie).

import "patience.ol"
import "area.ol"
import "carddraw.ol"

const GLIDE_TIME = 0.16             ## seconds a card takes to reach its place
const DRAG_START = 6                ## pixels a press moves before it is a drag and no longer a tap
const HIDDEN_FAN = 0.5              ## how much of the fan a card that is face down is given

class CardTable
    func init(table, told)
        self.table = table
        self.told = told
        self.layout = nil
        self.held = nil             ## the run in the hand: {from, n, x, y (where its first card is), dx, dy (from there to the pointer), startX, startY, moving, moves}
        self.glides = {}            ## the cards on their way: card to {x, y (where it left), t (seconds since, negative while it waits)}
        self.following = false      ## the safe cards go to the goals, one after the other
    end

    ## ── Where things are ───────────────────────────────────────────────────────────────────────────────────────────────────────

    func cardHeight()
        return self.layout.w * CARD_RATIO
    end

    ## How far the `i`-th card of a pile is from its first, in cards that show: those that are face down count for less.
    func rankOffset(pile, i)
        return math.min(i - 1, pile.down) * HIDDEN_FAN + math.max(0, i - 1 - pile.down)
    end

    ## The y of each card of the pile `p`.
    func rowsOf(p)
        var pile = self.table.piles[p]
        var spot = self.layout.spots[p]
        var last = self.rankOffset(pile, #pile.cards)
        var fan = spot.fan
        if fan > 0 and last > 0 then
            fan = math.min(fan, (spot.reach - spot.y - self.cardHeight()) / last)
        end
        var rows = []
        for i = 1, #pile.cards do
            rows.push(spot.y + fan * self.rankOffset(pile, i))
        end
        return rows
    end

    ## The place of every card, as a map from the card to {x, y}.
    func homes()
        var places = {}
        for p, pile in self.table.piles do
            var rows = self.rowsOf(p)
            for i, card in pile.cards do
                places[card] = {x: self.layout.spots[p].x, y: rows[i]}
            end
        end
        return places
    end

    ## Where a card is seen, `home` being its place.
    func seen(card, home)
        var glide = self.glides[card]
        if glide == nil then
            return home
        end
        var left = (1 - math.clamp(glide.t / GLIDE_TIME, 0, 1)) ^ 3
        return {x: home.x + (glide.x - home.x) * left, y: home.y + (glide.y - home.y) * left}
    end

    ## The card under a point, as {p, n}: the pile and how many cards there are from that one up; nil when there is none. An empty pile gives n = 0.
    func at(x, y)
        var w = self.layout.w
        var h = self.cardHeight()
        for p, pile in self.table.piles do
            var spot = self.layout.spots[p]
            if x >= spot.x and x <= spot.x + w then
                var rows = self.rowsOf(p)
                for i = #rows, 1, -1 do
                    if y >= rows[i] and y <= rows[i] + h then
                        return {p: p, n: #rows - i + 1}
                    end
                end
                if #rows == 0 and y >= spot.y and y <= spot.y + h then
                    return {p: p, n: 0}
                end
            end
        end
        return nil
    end

    ## ── What changes the table ─────────────────────────────────────────────────────────────────────────────────────────────────

    ## Runs `action`, and sends every card that it moved from where it was seen to its new place.
    func change(action)
        var before = self.seenPlaces()
        self.held = nil
        action()
        for card, home in self.homes() do
            var from = before[card]
            if from.x <> home.x or from.y <> home.y then
                self.glides[card] = {x: from.x, y: from.y, t: 0}
            end
        end
    end

    ## Deals the cards that are on the table: they come from the point x, y, row after row, each `stagger` seconds after the one before.
    func dealFrom(x, y, stagger)
        var wait = 0
        var row = 1
        var left = true
        while left do
            left = false
            for pile in self.table.piles do
                var card = pile.cards[row]
                if card <> nil then
                    self.glides[card] = {x: x, y: y, t: -wait}
                    wait += stagger
                    left = true
                end
            end
            row += 1
        end
    end

    ## Where every card is seen, those in the hand included.
    func seenPlaces()
        var places = self.homes()
        for card, home in places do
            places[card] = self.seen(card, home)
        end
        if self.held <> nil then
            for i, card in self.heldCards() do
                places[card] = self.heldPlace(i)
            end
        end
        return places
    end

    ## Through a local: called as a method, the function would be given this object first.
    func tell(what)
        var told = self.told
        told(what)
    end

    func play(step)
        self.change(func() self.table.play(step) end)
        self.following = true
        self.tell("play")
    end

    func undo()
        self.goBack("undo", func() return self.table.undo() end)
    end

    func redo()
        self.goBack("redo", func() return self.table.redo() end)
    end

    func goBack(what, action)
        var step = nil
        self.change(func() step = action() end)
        self.following = false
        if step <> nil then
            self.tell(what)
        end
    end

    func update(dt)
        for card, glide in self.glides do
            glide.t += dt
            if glide.t >= GLIDE_TIME then
                self.glides[card] = nil
            end
        end
        if self.following and self.held == nil and #self.glides == 0 then
            var move = self.table.safeMove()
            if move == nil then
                self.following = false
            else
                self.change(func() self.table.follow(move) end)
                self.tell("follow")
            end
        end
    end

    ## ── The hand ───────────────────────────────────────────────────────────────────────────────────────────────────────────────

    func heldCards()
        var cards = self.table.piles[self.held.from].cards
        var list = []
        for i = #cards - self.held.n + 1, #cards do
            list.push(cards[i])
        end
        return list
    end

    ## Where the `i`-th card of the hand is: the run keeps the look it had in its pile.
    func heldPlace(i)
        return {x: self.held.x, y: self.held.y + self.held.rows[i]}
    end

    ## Takes what is under the pointer; a stock is turned. Whether something was taken.
    func press(x, y)
        var hit = self.at(x, y)
        if hit == nil then
            return false
        end
        if self.table.piles[hit.p].kind.turn <> nil then
            var turned = self.table.stockStep()
            if turned <> nil then
                self.play(turned)
            end
            return false
        end
        if hit.n == 0 or hit.n > self.table.runLength(hit.p) then
            return false
        end
        var rows = self.rowsOf(hit.p)
        var first = #rows - hit.n + 1
        var left = self.layout.spots[hit.p].x
        var top = rows[first]
        var offsets = []
        for i = first, #rows do
            offsets.push(rows[i] - top)
        end
        self.held = {from: hit.p, n: hit.n, x: left, y: top, dx: x - left, dy: y - top, startX: x, startY: y, rows: offsets, moving: false,
            moves: self.table.movesFrom(hit.p, hit.n)}
        return true
    end

    func drag(x, y)
        var held = self.held
        if held == nil then
            return
        end
        if math.abs(x - held.startX) + math.abs(y - held.startY) >= DRAG_START then
            held.moving = true
        end
        if held.moving then
            held.x = x - held.dx
            held.y = y - held.dy
        end
    end

    ## Lets the run go: over a pile that takes it, it is played there; a tap sends it where it is wanted most.
    func release(x, y)
        var held = self.held
        if held == nil then
            return
        end
        self.drag(x, y)
        var move = nil
        if held.moving then
            move = self.dropMove()
        else
            move = self.table.bestMove(held.from, held.n)
        end
        if move <> nil then
            self.play([move])
            return
        end
        self.letGo()
        self.tell(held.moving and "back" or "refused")
    end

    ## The hand opens, and what it held goes back to its place.
    func letGo()
        self.change(func() end)
    end

    ## Of the piles that take the run in the hand, the one that its first card covers most, as a move; nil when it covers none.
    func dropMove()
        var w = self.layout.w
        var best = nil
        var most = 0
        for move in self.held.moves do
            var spot = self.layout.spots[move.to]
            var rows = self.rowsOf(move.to)
            var bottom = (rows.last() or spot.y) + self.cardHeight()
            var across = w - math.abs(self.held.x - spot.x)
            var down = math.min(self.held.y + self.cardHeight(), bottom) - math.max(self.held.y, spot.y)
            if across > 0 and down > 0 and across * down > most then
                best = move
                most = across * down
            end
        end
        return best
    end

    ## ── Drawing ────────────────────────────────────────────────────────────────────────────────────────────────────────────────

    ## The whole table, with the colours of `look`: place (an empty pile) and target (what takes the run in the hand).
    func draw(look)
        var w = self.layout.w
        var homes = self.homes()
        var inHand = {}
        if self.held <> nil then
            for card in self.heldCards() do
                inHand[card] = true
            end
        end
        var flying = []
        for p, pile in self.table.piles do
            var spot = self.layout.spots[p]
            var lying = pile.cards.filter(func(card) return self.glides[card] == nil and not inHand[card] end)
            if #lying == 0 then
                var first = pile.kind.first
                drawPlace(spot.x, spot.y, w, look.place, first <> ANY_RANK and first or nil)
            end
            for i, card in pile.cards do
                if self.glides[card] <> nil and not inHand[card] then
                    flying.push({card: card, down: i <= pile.down})
                elseif not inHand[card] then
                    if spot.fan > 0 or card == lying.last() then
                        self.drawCard(card, homes[card], i <= pile.down, spot.fan > 0 and card <> lying.last())
                    end
                end
            end
        end
        if self.held <> nil and self.held.moving then
            for move in self.held.moves do
                var target = self.table.piles[move.to].cards.last()
                var place = target <> nil and homes[target] or self.layout.spots[move.to]
                gfx.noFill()
                gfx.stroke(look.target)
                gfx.strokeSize(math.max(2, w * 0.06))
                gfx.rect(place.x, place.y, w, self.cardHeight(), w * 0.1)
                gfx.noStroke()
            end
        end
        for entry in flying do
            self.drawCard(entry.card, self.seen(entry.card, homes[entry.card]), entry.down, false)
        end
        if self.held <> nil then
            for i, card in self.heldCards() do
                self.drawCard(card, self.heldPlace(i), false, i < self.held.n)
            end
        end
    end

    func drawCard(card, place, down, covered)
        if down then
            drawBack(place.x, place.y, self.layout.w)
        else
            drawFace(card, place.x, place.y, self.layout.w, covered)
        end
    end
end
