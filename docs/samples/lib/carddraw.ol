## The look of a card: its face, its back, the outline of a place with no card. Everything is drawn from shapes, the suits too, so that no picture is loaded and no font has to
## know them. `x`, `y` is the corner of the card and `w` its width; its height is CARD_RATIO times as much. Imported with "../lib/carddraw.ol".

import "cards.ol"
import "gamekit.ol"

const CARD_FACE = Color(0.99, 0.99, 0.97)
const CARD_EDGE = Color(0.45, 0.48, 0.5)
const CARD_RED = Color(0.78, 0.07, 0.12)
const CARD_BLACK = Color(0.1, 0.11, 0.14)
const CARD_BACK = Color(0.16, 0.27, 0.55)
const CARD_BACK_LINE = Color(0.55, 0.66, 0.92)
const RANK_NAMES = ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
const INDEX_SIZE = 0.46             ## the height of the rank in the corner, in widths of the card: it is what is read when only the top of a card shows
const INDEX_BAND = 0.5              ## the height of the band it stands in: how much of a card must show for it to be read

## The points of an arc of a circle, as [x1, y1, x2, y2…], from one angle to the other in degrees.
func arcPoints(x, y, r, from, to)
    var pts = []
    for i = 0, 10 do
        var a = math.rad(from + (to - from) * i / 10)
        pts.push(x + r * math.cos(a))
        pts.push(y + r * math.sin(a))
    end
    return pts
end

const DIAMOND = [0, -0.5, 0.38, 0, 0, 0.5, -0.38, 0]
const HEART = [0, 0.48].concat(arcPoints(-0.235, -0.2, 0.25, 145, 338)).concat(arcPoints(0.235, -0.2, 0.25, 202, 395))
const SPADE = [0, -0.5].concat(arcPoints(0.22, 0.13, 0.23, -35, 158)).concat(arcPoints(-0.22, 0.13, 0.23, 22, 215))
const STEM = [0, 0.05, 0.05, 0.36, 0.17, 0.5, -0.17, 0.5, -0.05, 0.36]
const CROWN = [-0.5, -0.32, -0.22, 0, 0, -0.42, 0.22, 0, 0.5, -0.32, 0.38, 0.35, -0.38, 0.35]

func cardInk(card)
    return if isRed(card) then CARD_RED else CARD_BLACK
end

## A suit `size` high around x, y, in the current fill.
func drawSuit(suit, x, y, size)
    gfx.push()
    gfx.translate(x, y)
    gfx.scale(size)
    if suit == Suit.DIAMONDS then
        gfx.polygon(DIAMOND)
    elseif suit == Suit.HEARTS then
        gfx.polygon(HEART)
    elseif suit == Suit.SPADES then
        gfx.polygon(SPADE)
        gfx.polygon(STEM)
    else
        gfx.circle(0, -0.25, 0.23)
        gfx.circle(-0.23, 0.1, 0.23)
        gfx.circle(0.23, 0.1, 0.23)
        gfx.circle(0, 0, 0.1)
        gfx.polygon(STEM)
    end
    gfx.pop()
end

func cardShape(x, y, w, fill, edge)
    gfx.push()
    gfx.fill(fill)
    gfx.stroke(edge)
    gfx.strokeSize(math.max(1, w * 0.02))
    gfx.segments(6)             ## the corners are a few pixels wide, and there are 52 cards: the default would cost a third of the picture
    gfx.rect(x, y, w, w * CARD_RATIO, w * 0.1)
    gfx.pop()
    gfx.noStroke()
end

## The face of a card. `covered` is true when another one lies on it and only its top shows: the rest is not drawn.
func drawFace(card, x, y, w, covered = false)
    var suit = suitOf(card)
    var rank = rankOf(card)
    cardShape(x, y, w, CARD_FACE, CARD_EDGE)
    label(RANK_NAMES[rank], x + w * 0.08, y + w * INDEX_BAND * 0.5, w * INDEX_SIZE, cardInk(card), "left")
    gfx.fill(cardInk(card))
    drawSuit(suit, x + w * 0.76, y + w * INDEX_BAND * 0.5, w * 0.32)
    if covered then
        return
    end
    if rank > 10 then
        gfx.push()
        gfx.translate(x + w * 0.5, y + w * 0.67)
        gfx.scale(w * 0.34)
        gfx.polygon(CROWN)
        gfx.pop()
        drawSuit(suit, x + w * 0.5, y + w * 1.09, w * 0.5)
    else
        drawSuit(suit, x + w * 0.5, y + w * 0.95, w * 0.68)
    end
end

func drawBack(x, y, w)
    cardShape(x, y, w, CARD_BACK, CARD_EDGE)
    gfx.noFill()
    gfx.stroke(CARD_BACK_LINE)
    gfx.strokeSize(math.max(1, w * 0.025))
    gfx.rect(x + w * 0.08, y + w * 0.08, w * 0.84, w * (CARD_RATIO - 0.16), w * 0.06)
    gfx.noStroke()
    gfx.fill(CARD_BACK_LINE)
    for i = 0, 2 do
        drawSuit(Suit.DIAMONDS, x + w * 0.5, y + w * (0.35 + 0.375 * i), w * 0.3)
    end
end

## The place of a pile with no card: a hollow, with the rank it waits for when there is one.
func drawPlace(x, y, w, ink, rank = nil)
    gfx.noFill()
    gfx.stroke(ink)
    gfx.strokeSize(math.max(1.5, w * 0.03))
    gfx.rect(x, y, w, w * CARD_RATIO, w * 0.1)
    gfx.noStroke()
    if rank <> nil then
        label(RANK_NAMES[rank], x + w * 0.5, y + w * CARD_RATIO * 0.5, w * 0.6, ink, "center")
    end
end

## An arrow that turns round x, y on a circle of radius `s`: clockwise when `forward` is true, the other way when it is not.
func drawRoundArrow(x, y, s, ink, forward)
    var side = if forward then 1 else -1
    var from = if forward then 70 else -160
    gfx.push()
    gfx.translate(x, y)
    gfx.noFill()
    gfx.stroke(ink)
    gfx.strokeSize(s * 0.32)
    gfx.arc(0, 0, 2 * s, 2 * s, math.rad(from), math.rad(from + 270))
    gfx.noStroke()
    gfx.fill(ink)
    gfx.polygon([side * s * 1.7, 0, side * s * 0.3, 0, side * s, -s * 1.1])
    gfx.pop()
end
