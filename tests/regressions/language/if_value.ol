## An `if` that gives a value: what it gives, what it evaluates, and where it writes.

## a branch that is nil or false is given as it is, unlike with `and … or …`, which gives the other side of nil and false
assert((if true then nil else 1) == nil)
assert((if true then false else 1) == false)
assert((if true then 0 else 1) == 0)

## only the branch chosen is evaluated
var calls = []
func note(x)
    calls.push(x)
    return x
end
var got = if note(true) then note("a") else note("b")
assert(got == "a" and calls.join(" ") == "true a")
got = if note(nil) then note("a") elseif note("yes") then note("c") else note("d")
assert(got == "c" and calls.join(" ") == "true a nil yes c")

## the variable written may be read by the condition and by each branch
func turn(x, y)
    x = if x > y then x - y else y - x
    y = if x == 6 and y > 3 then [x, y] else x + y * 2
    return x, y
end
var a, b = turn(3, 9)
assert(a == 6 and b[1] == 6 and b[2] == 9)
a, b = turn(4, 1)
assert(a == 3 and b == 5)
a, b = (if a > b then a else b), (if a > b then b else a)
assert(a == 5 and b == 3)

## a function small enough to be copied into its caller
func least(x, y)
    return if x < y then x else y
end
a = least(a, b)
assert(a == 3 and least(least(9, 7), 8) == 7)

## ONE value per branch, even for a call in last position
func pair()
    return 1, 2
end
var p, q = if true then pair() else 0
assert(p == 1 and q == nil)
assert(#[if true then pair() else 0] == 1)

## a function in a branch captures its variables, each turn its own
var fs = []
for i in [1;4] do
    fs.push(if i % 2 == 0 then func() return i end else func() return -i end)
end
assert(fs.map(func(f) return f() end).join(" ") == "-1 2 -3 4")

## as a condition, an argument, a key, an element, the value of a map, an operand
var n = 0
while if n < 3 then true else false do
    n += 1
end
assert(n == 3)
var m = {[if n == 3 then "three" else "other"]: if n > 3 then 1 else 2}
assert(m.three == 2)
assert((if n == 3 then m else nil).three * 2 == 4)
assert("{if n == 3 then "it is {n}" else "no"}" == "it is 3")

## the error of a branch is reported, and `else if` reads as `elseif`
var error = nil
try
    n = if n == 3 then nil + 1 else 2
catch e
    error = e
end
assert(error <> nil and n == 3)
assert((if n == 1 then "one" else if n == 3 then "three" else "?") == "three")

## in a coroutine, a branch may suspend
var co = coroutine.create(func(x)
    var y = if x then yield "first" else 0
    return y
end)
assert(coroutine.resume(co, true) == "first")
assert(coroutine.resume(co, 8) == 8)
