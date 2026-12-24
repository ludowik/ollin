## A patience game on the screen: where each card is, the finger or the mouse that takes a run and puts it down, the tap that sends it where it is wanted most, and the cards
## that glide to their place. What may be played is patience.ol's to say. Only draw() needs a screen. Imported with "../lib/cardtable.ol".
##
## A game gives a layout (cardlayout.ol makes them), a map {w, spots, reach}: the width of a card; for each pile {x, y, fan}, the corner of its first card and how far down
## each card shows over the next (0 for cards that hide one another), and `spread`, {x, y}, how far apart are the last cards of a pile that shows several; and the height no pile goes past, its cards closing up to stay above it.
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
        self.held = nil             ## the run in the hand: {from, cards, rows (how far down each is from the first), x, y (where the first is), dx, dy (from there to
                                    ## the pointer), moving, moves (what may be played)}
        self.glides = {}            ## the cards on their way: card to {x, y (where it left), t (seconds since, negative while it waits)}
        self.goOn()
    end

    ## The safe cards go to the goals one after the other (`following`), being part of the last step: there is one, and nothing is left to play again, which they would wipe.
    func goOn()
        var history = self.table.history
        self.following = #history.past > 0 and #history.future == 0
    end

    ## The layout of a new area: what was in the hand or on its way is put in its place, its coordinates being those of the old one.
    func layOut(layout)
        self.layout = layout
        self.held = nil
        self.glides = {}
    end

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
            fan = math.min(fan, (self.layout.reach - spot.y - self.cardHeight()) / last)
        end
        var rows = []
        for i = 1, #pile.cards do
            rows.push(spot.y + fan * self.rankOffset(pile, i))
        end
        return rows
    end

    ## The place of each card of the pile `p`, as {x, y}.
    func placesOf(p)
        var spot = self.layout.spots[p]
        var rows = self.rowsOf(p)
        var spread = spot.spread or {x: 0, y: 0}
        var hidden = math.max(0, #rows - (self.table.piles[p].kind.shows or 1))         ## the cards that lie under the first of those that show
        return rows.map(func(y, i)
            var k = math.max(0, i - 1 - hidden)
            return {x: spot.x + k * spread.x, y: y + k * spread.y}
        end)
    end

    ## The place of every card, as a map from the card to {x, y}.
    func homes()
        var places = {}
        for p, pile in self.table.piles do
            var own = self.placesOf(p)
            for i, card in pile.cards do
                places[card] = own[i]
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
        return {x: math.lerp(home.x, glide.x, left), y: math.lerp(home.y, glide.y, left)}
    end

    ## The card under a point, as {p, n}: the pile and how many cards there are from that one up; nil when there is none. An empty pile gives n = 0.
    func at(x, y)
        var w = self.layout.w
        var h = self.cardHeight()
        for p, pile in self.table.piles do
            var spot = self.layout.spots[p]
            var places = self.placesOf(p)
            for i = #places, 1, -1 do
                if inRect(x, y, rectOf(places[i].x, places[i].y, w, h)) then
                    return {p: p, n: #places - i + 1}
                end
            end
            if #places == 0 and inRect(x, y, rectOf(spot.x, spot.y, w, h)) then
                return {p: p, n: 0}
            end
        end
        return nil
    end

    ## Runs `action`, and sends every card whose place it changed from where it was seen to its new one; what was in the hand goes to its place.
    func change(action)
        var before = self.homes()
        var seen = {}
        for card, home in before do
            seen[card] = self.seen(card, home)
        end
        if self.held <> nil then
            for i, card in self.held.cards do
                seen[card] = self.heldPlace(i)
            end
        end
        self.held = nil
        action()
        for card, home in self.homes() do
            var from = seen[card]
            var kept = self.glides[card] <> nil and before[card].x == home.x and before[card].y == home.y      ## it is on its way there already
            if not kept and (from.x <> home.x or from.y <> home.y) then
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

    func tell(what)
        var told = self.told
        told(what)
    end

    func play(step)
        self.change(func() self.table.play(step) end)
        self.goOn()
        self.tell("play")
    end

    func undo()
        if #self.table.history.past > 0 then
            self.goBack("undo", func() self.table.undo() end)
        end
    end

    func redo()
        if #self.table.history.future > 0 then
            self.goBack("redo", func() self.table.redo() end)
        end
    end

    func goBack(what, action)
        self.change(action)
        self.goOn()
        self.tell(what)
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
        var places = self.placesOf(hit.p)
        var first = #places - hit.n + 1
        var left = places[first].x
        var top = places[first].y
        var cards = []
        var offsets = []
        for i = first, #places do
            var card = self.table.piles[hit.p].cards[i]
            cards.push(card)
            offsets.push(places[i].y - top)
            self.glides[card] = nil
        end
        self.held = {from: hit.p, cards: cards, rows: offsets, x: left, y: top, dx: x - left, dy: y - top, moving: false, moves: self.table.movesFrom(hit.p, hit.n)}
        return true
    end

    func drag(x, y)
        var held = self.held
        if held == nil then
            return
        end
        var toX = x - held.dx
        var toY = y - held.dy
        if held.moving or math.abs(toX - held.x) + math.abs(toY - held.y) >= DRAG_START then
            held.moving = true
            held.x = toX
            held.y = toY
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
            move = self.table.bestMove(held.from, #held.cards)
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

    ## The whole table, with the colours of `look`: place (an empty pile) and target (what takes the run in the hand).
    func draw(look)
        var w = self.layout.w
        var homes = self.homes()
        var inHand = {}
        if self.held <> nil then
            for card in self.held.cards do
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
                if pile.kind.turn <> nil and self.table.stockStep() <> nil then
                    drawRoundArrow(spot.x + w / 2, spot.y + self.cardHeight() / 2, w * 0.22, look.place, true)          ## what was turned can come back
                end
            end
            var hidden = #pile.cards - (pile.kind.shows or 1)
            var aside = spot.spread <> nil and spot.spread.x > 0          ## a card shows its side, and not its top
            for i, card in pile.cards do
                if inHand[card] then
                    continue
                end
                if self.glides[card] <> nil then
                    flying.push({card: card, down: i <= pile.down})
                elseif spot.fan > 0 or i > hidden or card == lying.last() then
                    self.drawCard(card, homes[card], i <= pile.down, card <> lying.last() and not aside)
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
            for i, card in self.held.cards do
                self.drawCard(card, self.heldPlace(i), false, i < #self.held.cards)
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
