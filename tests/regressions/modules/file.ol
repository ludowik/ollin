## Regression tests — The file module.
## Run: ./build/ollin tests/regressions/modules/file.ol — it must finish without error.
## The fixtures sit beside this script (a resource is looked for beside the program): file_bytes256.bin holds every
## byte value once, in order; file_empty.bin nothing; file_text.bin the UTF-8 "café", a CR LF, a NUL and "end".

## Catches an error and returns its message, nil when there is none.
func failure(f)
    var message = nil
    try
        f()
    catch e
        message = e
    end
    return message
end

## ── read: every byte value, exactly ────────────────────────────────────────
var all = file.read("file_bytes256.bin")
assert(typeof(all) == "array" and #all == 256, "one element per byte")
for i = 1, 256 do
    assert(all[i] == i - 1 and typeof(all[i]) == "int", "the byte at offset {i - 1} is element {i}")
end

## Binary means binary: a NUL, a CR LF and UTF-8 bytes come through untouched, with no text conversion.
var text = file.read("file_text.bin")
assert(#text == 11, "the bytes of the file, not its characters")
assert(text[4] == 0xC3 and text[5] == 0xA9, "the two bytes of the é")
assert(text[6] == 13 and text[7] == 10, "a line break is not translated")
assert(text[8] == 0, "a NUL does not end the data")
assert(text[11] == 100, "and the end follows it")

assert(#file.read("file_empty.bin") == 0, "an empty file is an empty array")

## Each call builds a new array: what a script does to one does not reach the next.
var first = file.read("file_text.bin")
first[1] = 0
assert(file.read("file_text.bin")[1] == 99)

## The name is resolved as a path: "." and ".." collapse.
assert(#file.read("../modules/file_bytes256.bin") == 256)

## ── exists ─────────────────────────────────────────────────────────────────
assert(file.exists("file_bytes256.bin") == true)
assert(file.exists("file_empty.bin") == true, "an empty file exists")
assert(file.exists("file_missing.bin") == false)
assert(file.exists(".") == false, "a directory is no file")

## ── errors ─────────────────────────────────────────────────────────────────
var missing = failure(func() file.read("file_missing.bin") end)
assert(missing.startsWith("file.read: 'file_missing.bin' not found (looked in: "), "names the file: {missing}")
var found = missing.find("modules/file_missing.bin")
assert(found <> nil, "and the place beside the program: {missing}")
assert(failure(func() file.read(".") end) <> nil, "a directory cannot be read")
assert(failure(func() file.read() end) == "file.read: missing argument")
assert(failure(func() file.read(5) end) == "file.read: expected string")
assert(failure(func() file.exists() end) == "file.exists: missing argument")
assert(failure(func() file.exists(nil) end) == "file.exists: expected string")
