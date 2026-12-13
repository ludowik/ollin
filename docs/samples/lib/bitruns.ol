## The runs of set bits in a row of pixels held in the low bits of a byte, the leftmost pixel being the highest bit: what the emulators (Spectrum, ZX81, Oric) draw
## a row of their screen with, one rectangle per run instead of one per pixel. Imported with a path relative to the importing file, "../lib/bitruns.ol".

## For each value of `width` pixels (RUNS[v + 1], from 0 to 2^width - 1): x1, w1, x2, w2... of its runs of set bits, 0-based from the left.
func bitRuns(width)
    var table = []
    for v = 0, (1 << width) - 1 do
        var runs = []
        var x = 0
        while x < width do
            if (v & (1 << (width - 1 - x))) <> 0 then
                var w = 1
                while x + w < width and (v & (1 << (width - 1 - x - w))) <> 0 do
                    w += 1
                end
                runs.push(x)
                runs.push(w)
                x += w
            else
                x += 1
            end
        end
        table.push(runs)
    end
    return table
end
