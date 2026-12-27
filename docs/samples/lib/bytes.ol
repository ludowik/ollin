## The bytes of a file or of a memory: parts of it copied, compared and read as numbers, and their text in hexadecimal digits, which is how `data` keeps them. Imported with a path relative to the
## importing file, "../lib/bytes.ol".

## A copy of `size` elements of `source` from the index `from`.
func blockOf(source, from, size)
    return [0].repeat(size).overwrite(1, source, from, size)
end

## Whether `source` has `bytes` from the index `at`.
func holdsAt(source, at, bytes)
    for i, b in bytes do
        if source[at + i - 1] <> b then
            return false
        end
    end
    return true
end

## The same for the characters of a text.
func holdsText(source, at, text)
    for i = 1, text.len() do
        if source[at + i - 1] <> text.code(i) then
            return false
        end
    end
    return true
end

## The 16-bit number at the index `at` of an array of bytes, the low byte first.
func word16(bytes, at)
    return bytes[at] | (bytes[at + 1] << 8)
end

## Refuses a file whose size is not the one of what it must hold (`what`).
func requireSize(what, bytes, size)
    if #bytes <> size then
        throw "{what} is {size} bytes, not {#bytes}"
    end
end

## The value of each hexadecimal digit, capital or small, and the two digits of each byte.
const HEX_VALUE = {}
for i = 0, 15 do
    HEX_VALUE["{i:X}"] = i
    HEX_VALUE["{i:x}"] = i
end
const HEX_PAIR = []
for b = 0, 255 do
    HEX_PAIR.push("{b:02X}")
end

func bytesToHex(bytes)
    var parts = []
    for b in bytes do
        parts.push(HEX_PAIR[b + 1])
    end
    return parts.join("")
end

## The bytes a text of hexadecimal digits holds, or nil when it is not one.
func hexToBytes(text)
    if typeof(text) <> "string" or text.len() % 2 <> 0 then
        return nil
    end
    var bytes = []
    var high = nil
    for c in text do
        var v = HEX_VALUE[c]
        if v == nil then
            return nil
        end
        if high == nil then
            high = v
        else
            bytes.push(high * 16 + v)
            high = nil
        end
    end
    return bytes
end
