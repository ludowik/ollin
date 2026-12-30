## The text on the screen of an emulated machine, as strings: what its session and its tests look for to know how far it has got.

## `rows` rows of `cols` characters of the array `bytes`, from the index `at`. `mask` keeps the bits of a cell that are its code; what is not a printable ASCII code is a blank.
func asciiRows(bytes, at, rows, cols, mask)
    var list = []
    for r = 0, rows - 1 do
        var row = ""
        for c = 0, cols - 1 do
            var code = bytes[at + r * cols + c] & mask
            row += if (code >= 32 and code < 127) then string.fromCode(code) else " "
        end
        list.push(row)
    end
    return list
end

## Whether `text` is on the screen, on one row; `screenRows` is the machine's.
func onScreen(text)
    for row in screenRows() do
        if row.find(text) <> nil then
            return true
        end
    end
    return false
end
