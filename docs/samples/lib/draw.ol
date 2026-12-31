## The drawing helpers the samples that paint their own screens share (sudoku, blockudoku, calculator, tetris, weather, and the lexer and parser through stage.ol): a colour held as
## an array [r, g, b, a], and text that is placed, sized and coloured by one call. Imported with a path relative to the
## importing file, "../lib/draw.ol".

func fillC(col, alpha = 1)
    gfx.fill(col[1], col[2], col[3], col[4] * alpha)
end

## A text at (x, y), anchored by h and v (see gfx.textMode), `size` high, in the colour col.
func drawText(str, x, y, size, h, v, col, alpha = 1)
    gfx.fontSize(size)
    gfx.textMode(h, v)
    gfx.stroke(col[1], col[2], col[3], col[4] * alpha)
    gfx.text(str, x, y)
    gfx.noStroke()
end

## The colour `mix` of the way from `a` to `b` (arrays of the same length, one number per channel).
func mixColours(a, b, mix)
    var out = []
    for k = 1, len(a) do
        out.push(math.lerp(a[k], b[k], mix))
    end
    return out
end

## The whole canvas in strips of one colour each, from the colour `top` to the colour `bottom` (arrays [r, g, b, a]).
## The strips overlap by a row, so that no seam shows between two of them. There is one strip per level of the display
## that the colour crosses (a screen has 256 per channel): fewer show as steps, more change nothing. It runs every frame,
## so the blend is made channel by channel rather than by mixColours, which builds an array.
func drawGradient(top, bottom)
    var levels = math.max(math.abs(bottom[1] - top[1]), math.abs(bottom[2] - top[2]), math.abs(bottom[3] - top[3])) * 255
    var bands = math.clamp(math.ceil(levels) + 1, 2, H)
    var y0 = 0
    for i = 0, bands - 1 do
        var t = i / (bands - 1)
        gfx.fill(math.lerp(top[1], bottom[1], t), math.lerp(top[2], bottom[2], t),
            math.lerp(top[3], bottom[3], t), 1)
        var y1 = math.floor(H * (i + 1) / bands)
        gfx.rect(0, y0, W, y1 - y0 + 1)
        y0 = y1
    end
end

## The same gradient as an image one pixel wide, to be stretched over the canvas: for a program that is short of time and whose colours do not change.
func gradientImage(top, bottom)
    var img = image.create(1, 256)
    var rows = []
    for i = 0, 255 do
        var c = mixColours(top, bottom, i / 255)
        rows.push(Color(c[1], c[2], c[3]))
    end
    image.setPixels(img, rows)
    return img
end

## A text cut into the lines that fit `width` at the font size `size`, breaking between words, or only where `sep` stands (which the end of a
## line drops). An empty text has no line.
func wrapText(str, size, width, sep = " ")
    gfx.fontSize(size)
    var lines = []
    var line = ""
    for word in str.split(sep) do
        var trial = line + sep + word
        if line == "" then
            line = word
        elseif gfx.measureText(trial) > width then
            lines.push(line)
            line = word
        else
            line = trial
        end
    end
    if line <> "" then
        lines.push(line)
    end
    return lines
end

## The text if it is no wider than `width` at the font size `size`, and otherwise as much of its beginning as fits with three dots.
func cutText(str, size, width)
    gfx.fontSize(size)
    if gfx.measureText(str) <= width then
        return str
    end
    var n = str.len() - 1
    while n > 0 and gfx.measureText(str.substr(1, n) + "...") > width do
        n -= 1
    end
    return str.substr(1, n).trim() + "..."
end

## Paragraphs cut into lines by wrapText, with a blank line after each.
func wrapParagraphs(paragraphs, size, width)
    var lines = []
    for text in paragraphs do
        lines = lines.concat(wrapText(text, size, width))
        lines.push("")
    end
    return lines
end

const LINE_SPACING = 1.35           ## a line of text is this many times as high as its font size

## The paragraphs cut into lines at the largest size, `size` at most, for which they are no higher than `height` (width `width`): the size
## shrinks by the factor `shrink` while they are too high, down to `least`. Gives {size, lines}.
func fitParagraphs(paragraphs, size, width, height, least, shrink)
    var lines = wrapParagraphs(paragraphs, size, width)
    while #lines * size * LINE_SPACING > height and size > least do
        size *= shrink
        lines = wrapParagraphs(paragraphs, size, width)
    end
    return {size: size, lines: lines}
end

## The size at which the text is no wider than maxW, `size` at most: a translation is not as long as the original.
func fitSize(str, size, maxW)
    gfx.fontSize(size)
    var tw = gfx.measureText(str)
    if tw > maxW then
        return size * maxW / tw
    end
    return size
end

func fade(c, alpha)
    return Color(c.r, c.g, c.b, alpha)
end
