## Regression tests — Control flow: switch, break and continue, loops.
## Each block locks down one precise bug. Run: ./build/ollin tests/regressions/language/control.ol — it must finish without error.

## a nested if in first position of an else branch (there is no "else if" sugar, only elseif)
var ei = "?"
if false then
    ei = "then"
else
    if true then
        ei = "else>if"
    end
end
assert(ei == "else>if")
## elseif stays distinct, and works
var ec = 0
if false then
    ec = 1
elseif true then
    ec = 2
else
    ec = 3
end
assert(ec == 2)

## A switch catches neither `continue` nor `break`: a case does not fall through, so both can only
## mean the enclosing loop. (`break` used to be refused inside a switch, and before that the switch
## captured it, the loop carrying on silently.)
var sw_cont = ""
for i = 1, 4 do
    switch i
        case 2, 3
            continue
    end
    sw_cont = sw_cont + i
end
assert(sw_cont == "14")

var sw_brk = ""
for i = 1, 5 do
    switch i
        case 3
            break
        else
            sw_brk = sw_brk + i
    end
end
assert(sw_brk == "12")

## the else arm, a while loop, a repeat of the same loop through an inner if, and the loop's own
## code after the switch (which a break must skip)
var sw_w = 0
var sw_after = 0
while true do
    sw_w = sw_w + 1
    switch sw_w
        case 5
            if sw_w > 0 then
                break
            end
    end
    sw_after = sw_after + 1
end
assert(sw_w == 5 and sw_after == 4)

## a break in a switch crosses the try blocks between it and the loop (their handlers are popped)
var sw_try = 0
for i = 1, 3 do
    try
        switch i
            case 2
                break
        end
        sw_try = sw_try + 1
    catch e
        sw_try = -100
    end
end
try
    throw "later"
catch e
    sw_try = sw_try + 10
end
assert(sw_try == 11)

## and a closure taken in the loop keeps its own variable when the loop is left through a switch
var sw_fns = []
for i = 1, 3 do
    sw_fns.push(func() return i end)
    switch i
        case 2
            break
    end
end
assert(sw_fns.len() == 2 and sw_fns[1]() == 1 and sw_fns[2]() == 2)

## A loop nested INSIDE a switch arm keeps its own break: it must not reach the outer loop.
var sw_inner = ""
switch 1
    case 1
        for i = 1, 5 do
            if i == 3 then
                break
            end
            sw_inner = sw_inner + i
        end
end
assert(sw_inner == "12")

## A switch whose case values are all integers known at compile time jumps through a TABLE
## instead of comparing arm by arm. The table is invisible, so what is pinned here is that
## nothing it changes hands: an unmatched value, a hole in the span, a value repeated across
## arms, a negative value, a float subject (equality merges INTEGER and FLOAT, so `4 / 2` must
## reach `case 2`), a subject of another type, and an instance whose `__eq` decides — the last
## being the reason the comparison chain is still emitted as a slow path.
func swPick(k)
    switch k
    case 1
        return "un"
    case 2, 3
        return "deux-trois"
    case 7                     ## a hole: 4, 5 and 6 have no arm
        return "sept"
    case -2
        return "moins-deux"
    case 1
        return "jamais"        ## a repeated value belongs to the FIRST arm
    end
    return "autre"
end
assert(swPick(1) == "un" and swPick(2) == "deux-trois" and swPick(3) == "deux-trois")
assert(swPick(7) == "sept" and swPick(-2) == "moins-deux")
assert(swPick(5) == "autre" and swPick(99) == "autre" and swPick(-9) == "autre")
assert(swPick(4 / 2) == "deux-trois")   ## a division is a FLOAT, and 2.0 == 2
assert(swPick(2.5) == "autre" and swPick("2") == "autre" and swPick(nil) == "autre")

class SwNum
    func init(v) self.v = v end
    func __eq(o) return self.v == o end
end
assert(swPick(SwNum(7)) == "sept")      ## the meta-method decides, through the slow path
assert(swPick(SwNum(42)) == "autre")

enum SwTile GRASS = 0, ROCK, WATER end  ## an enum member is folded, so the table covers it
func swKind(t)
    switch t
    case SwTile.GRASS
        return "grass"
    case SwTile.WATER
        return "water"
    end
    return "?"
end
assert(swKind(SwTile.GRASS) == "grass" and swKind(SwTile.WATER) == "water")
assert(swKind(SwTile.ROCK) == "?")

var swAcc = 0                  ## a continue still traverses the switch and reaches the loop
for i = 1, 6 do
    switch i
    case 2
        continue
    case 5
        continue
    end
    swAcc = swAcc + i
end
assert(swAcc == 14)

## The same table for cases named by a `const`, beside plain numbers; a text among them brings the comparisons back.
const SW_ONE = 1
const SW_NEG = -3
const SW_TEXT = "text"
func swConst(k)
    switch k
        case SW_ONE, 2
            return "low"
        case SW_NEG
            return "negative"
    end
    return "none"
end
assert(swConst(1) == "low" and swConst(2) == "low" and swConst(1.0) == "low" and swConst(-3) == "negative")
assert(swConst(0) == "none" and swConst("1") == "none" and swConst(nil) == "none")
func swMixed(k, SW_ONE)
    switch k
        case SW_ONE
            return "parameter"
        case SW_TEXT
            return "text"
    end
    return "none"
end
assert(swMixed(9, 9) == "parameter" and swMixed(1, 9) == "none" and swMixed("text", 9) == "text")

## A switch whose case values reach the bounds of the 64-bit integer: the span between them
## overflows a signed subtraction, and the wrapped value used to pass the table's size test —
## the compiler then tried to allocate a vector of that size. It falls back to the chain.
func swWide(k)
    switch k
    case -9223372036854775807
        return "min"
    case 9223372036854775807
        return "max"
    end
    return "autre"
end
assert(swWide(-9223372036854775807) == "min")
assert(swWide(9223372036854775807) == "max")
assert(swWide(1) == "autre")

## A case value may be a variable: the branch is then found by the chain of comparisons, not the table
var cxKey = 2
var cxHit = "none"
switch 2
case cxKey
    cxHit = "variable"
else
    cxHit = "else"
end
assert(cxHit == "variable")
## a switch with no case at all runs its else
switch 3
else
    cxHit = "only else"
end
assert(cxHit == "only else")

## A numeric for with a float bound or step runs on doubles: forward, backward, and not at all
var cxFwd = 0
for x = 0.5, 2.5 do
    cxFwd += x
end
assert(cxFwd == 4.5)
var cxBack = []
for x = 2, 0.5, -0.5 do
    cxBack.push(x)
end
assert(#cxBack == 4 and cxBack[1] == 2 and cxBack[4] == 0.5)
var cxNone = 0
for x = 3.5, 1.5 do
    cxNone += 1
end
assert(cxNone == 0)

## a for with two variables over a range gives the value twice, as key and as value
var cxPairs = 0
for k, v in [1;3] do
    assert(k == v)
    cxPairs += v
end
assert(cxPairs == 6)

## ── a comparison that feeds a jump still leaves its value in its register ───────
## The VM takes the jump of an `if` or `while` condition together with the comparison; `a < b and c` keeps the
## comparison as the value of the whole expression when it is false, so the register must still be written.
var jc1, jc2 = 1, 2
var jv = jc1 > jc2 and 5
assert(jv == false and typeof(jv) == "bool")
jv = jc1 < jc2 and 5
assert(jv == 5)
jv = jc1 >= jc2 or "other"
assert(jv == "other")
var jcount = 0
var ji = 0
while ji < 10 and jcount < 100 do
    ji += 1
    if ji == 3 then
        jcount += 10
    elseif ji >= 8 then
        jcount += 1
    end
end
assert(ji == 10 and jcount == 13)
var jf = 0.5
var jtaken = ""
if jf < 1.5 then jtaken = jtaken + "a" end
if jf > 1.5 then jtaken = jtaken + "b" end
if jf <= 0.5 then jtaken = jtaken + "c" end
if jf >= 0.75 then jtaken = jtaken + "d" end
if jc1 == 1 then jtaken = jtaken + "e" end
assert(jtaken == "ace")

## ── the compiler fuses a comparison with the jump of its condition (COND_JUMP) ─────
## A condition that only NAMES a comparison's result reads its register: the result must be written.
var cjX = jc1 < jc2
if cjX then cjX = "read" end
assert(cjX == "read")
## Each operand of an `and` condition is its own test; a string comparison takes the slow path and writes its register.
var cjS = ""
for w in ["ant", "bee", "cat"] do
    if w > "ant" and w < "cat" then cjS = cjS + w end
    if w == "cat" and jc1 < jc2 then cjS = cjS + "!" end
end
assert(cjS == "bee!")
## A comparison decided by a meta-method falls back to the plain test.
class CjBox
    func init(v) self.v = v end
    func __lt(o) return self.v < o.v end
    func __eq(o) return self.v == o.v end
end
var cjM = ""
if CjBox(1) < CjBox(2) then cjM = cjM + "lt" end
if CjBox(3) < CjBox(2) then cjM = cjM + "no" end
if CjBox(2) == CjBox(2) and CjBox(1) <> CjBox(2) then cjM = cjM + "eq" end
assert(cjM == "lteq")
## An elseif chain whose conditions are `and`s: every false operand jumps to the next arm.
func cjArm(a, b)
    if a < 0 and b < 0 then
        return "both"
    elseif a < 0 and b >= 0 then
        return "a"
    elseif a >= 0 and b < 0 then
        return "b"
    else
        return "none"
    end
end
assert(cjArm(-1, -1) == "both" and cjArm(-1, 1) == "a" and cjArm(1, -1) == "b" and cjArm(1, 1) == "none")
## A while whose `and` mixes a string and a number.
var cjW = ""
while #cjW < 5 and cjW <> "xxx" do
    cjW = cjW + "x"
end
assert(cjW == "xxx")
