## The runs of bits (docs/samples/lib/bitruns.ol).

import "bitruns.ol"

func check(what, got, want)
    assert(got == want, "{what}: got {got}, wanted {want}")
end

const EIGHT = bitRuns(8)
check("a table for every byte", #EIGHT, 256)
check("a clear byte has no run", #EIGHT[1], 0)
check("a full byte is one run of 8", EIGHT[256].join(","), "0,8")
check("the leftmost bit is bit 7", EIGHT[0x80 + 1].join(","), "0,1")
check("the rightmost is bit 0", EIGHT[0x01 + 1].join(","), "7,1")
check("two runs", EIGHT[0xC3 + 1].join(","), "0,2,6,2")
check("a run in the middle", EIGHT[0x3C + 1].join(","), "2,4")
check("alternate pixels", EIGHT[0xAA + 1].join(","), "0,1,2,1,4,1,6,1")

const SIX = bitRuns(6)
check("a table for every cell of six", #SIX, 64)
check("six pixels, all set", SIX[64].join(","), "0,6")
check("six pixels, the leftmost", SIX[0x20 + 1].join(","), "0,1")
check("six pixels, the rightmost", SIX[0x01 + 1].join(","), "5,1")
check("six pixels, two runs", SIX[0x33 + 1].join(","), "0,2,4,2")

print("bitruns: ALL GREEN")
