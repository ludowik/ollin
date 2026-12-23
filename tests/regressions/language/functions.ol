## Regression tests — Functions: multiple returns, destructuring, varargs and spreading, the registers a call must not clobber.
## Each block locks down one precise bug. Run: ./build/ollin tests/regressions/language/functions.ol — it must finish without error.

## ── Compiler: multiple returns ──────────────────────────────────────────────
## #1 multiple returns from a CLOSURE (a segfault before: CALL_FUNC without upvals)
var acc = 100
func split() return acc, acc * 2 end
var mr1, mr2 = split()
assert(mr1 == 100)
assert(mr2 == 200)

## #3 multiple returns from a METHOD and from a DYNAMIC CALL (the second value was nil before)
global obj = {}
func obj.two() return 10, 20 end
var me1, me2 = obj.two()
assert(me1 == 10)
assert(me2 == 20)

var dynf = func() return 7, 8 end
var dy1, dy2 = dynf()
assert(dy1 == 7)
assert(dy2 == 8)

## named multiple returns plus a global (no regression)
func pair() return 1, 2 end
var pa1, pa2 = pair()
assert(pa1 == 1 and pa2 == 2)
global gl1, gl2 = pair()
assert(gl1 == 1 and gl2 == 2)

## ── Compiler: register clobbered by a zero-argument call ────────────────────
## #4 object[key] and object.field where the object is a zero-argument call (nil, or a crash, before)
func mkmap() return {x: 42} end
assert(mkmap().x == 42)
func mkarr() return [9, 8] end
assert(mkarr()[1] == 9)

## #5 a zero-argument call as the LEFT operand: its result must not be overwritten by the
## evaluation of the right one
func mk5() return 5 end
func mk3() return 3 end
assert(mk5() + 2 == 7)
assert(mk5() + mk3() == 8)

## #6 switch on a zero-argument call as its subject (the wrong branch was taken before)
func subj() return 2 end
var branch = "none"
switch subj()
    case 1
        branch = "a"
    case 2
        branch = "b"
end
assert(branch == "b")

## ── VM: destructuring a SINGLE-VALUE call gives nil ─────────────────────────
## (the regression: a builtin, a constructor or an optional call left stale registers instead
## of nil)
var mrx = [4, 5, 6]
var la, lb = len(mrx)
assert(la == 3)
assert(lb == nil)
class MrPt
    func init(x, y) self.x = x self.y = y end
end
var pa, pb = MrPt(1, 2)
assert(pa.x == 1)
assert(pb == nil)
var mrf = nil
var oa, ob = mrf?()
assert(oa == nil and ob == nil)

## ── Compiler: expanding `...`, and spreading a call in last position ───────
## `...` and a call in LAST position expand to ALL of their values, as in Lua. Before, `...` gave
## a single value — or garbage when empty — outside a `return`.
func va_sum(...)
    var s = 0
    for v in [...] do s += v end   ## [...] is every vararg
    return s
end
assert(va_sum() == 0)
assert(va_sum(1, 2, 3, 4) == 10)

## forwarding: f(head, ...) passes on every vararg, with a dynamic argc
func va_fwd(head, ...) return head + va_sum(...) end
assert(va_fwd(100, 1, 2, 3) == 106)

## using the varargs several times in one body, with no corruption after a spread
func va_twice(...)
    var a = va_sum(...)
    var b = va_sum(...)
    return a + b
end
assert(va_twice(1, 2, 3) == 12)

## ... as a single value: the first vararg, or nil when there is none (no more garbage)
func va_first(...) return ... end
var vf = va_first(9, 8)
assert(vf == 9)

## multiple assignment from ...: var a, b = ...
func va_take2(...)
    var a, b = ...
    return a, b
end
var vt1, vt2 = va_take2(11, 22, 33)
assert(vt1 == 11 and vt2 == 22)
var vu1, vu2 = va_take2(5)
assert(vu1 == 5 and vu2 == nil)

## spreading a call in last position: f(a, g()), return g(), [x, g()]
func va_pair() return 1, 2 end
func va_add3(a, b, c) return a + b + c end
assert(va_add3(10, va_pair()) == 13)        ## g() expanded as the last argument
func va_ret() return va_pair() end
var vr1, vr2 = va_ret()
assert(vr1 == 1 and vr2 == 2)               ## returning a call in last position, expanded
var va_a = [0, va_pair()]
assert(len(va_a) == 3 and va_a[2] == 1 and va_a[3] == 2)  ## [x, g()] expanded

## a call in a NON-final position is adjusted to one value, as in Lua
func va_one(x) return x end
assert(va_one(va_pair()) == 1)

## Multiple reassignment, with no `var`, from a multi-return call: the same value had to reach the
## same target as at declaration. The compiler counted ONE value only, and the following targets
## read neighbouring registers, hence shifted values (1, 1, 2).
func maTrois()
    return 1, 2, 3
end
func maUne()
    return 7
end
global maG1 = 0
global maG2 = 0
var maA, maB, maC = maTrois()
maA, maB, maC = maTrois()
assert(maA == 1 and maB == 2 and maC == 3)
maG1, maG2 = maTrois()
assert(maG1 == 1 and maG2 == 2)
## Fewer values than targets: the targets beyond become nil, not the leftovers of a register.
var maX = 5
var maY = 5
maX, maY = maUne()
assert(maX == 7 and maY == nil)
## The same with a value whose evaluation leaves an intermediate in the register that the missing target reads.
var maNest = {k: {j: 3}}
maX, maY = maNest.k.j
assert(maX == 3 and maY == nil)
## Targets that are not plain variables.
var maM = {}
maM.u, maM.v = maTrois()
assert(maM.u == 1 and maM.v == 2)
var maT = [0, 0, 0]
maT[1], maT[3] = maTrois()
assert(maT[1] == 1 and maT[2] == 0 and maT[3] == 2)
## A swap: two values for two targets stays a parallel case, not a multi-return.
var maP = 1
var maQ = 2
maP, maQ = maQ, maP
assert(maP == 2 and maQ == 1)
## A method and varargs take the same path as a named function.
class MyPair
    func two()
        return 8, 9
    end
end
var myObj = MyPair()
var maD1 = 0
var maD2 = 0
maD1, maD2 = myObj.two()
assert(maD1 == 8 and maD2 == 9)
func maVarargs(...)
    var maV1, maV2 = ...
    maV1, maV2 = ...
    assert(maV1 == "a" and maV2 == "b")
end
maVarargs("a", "b")

## A return that yields NO value still leaves nil where the caller reads its result. The slot
## kept whatever was there, so `var a = g()` on a bare `return` came back with a neighbouring
## register — a function value. The three return paths (RETURN, RETURN_V, RETURN_SPREAD) go
## through the same point, and last_results_ stays 0: the multi-value model is untouched, which
## the last two assertions check.
## Held in a FUNCTION rather than at the top level: its locals then live in its own frame, and
## the top level of this file is close to the 255-register limit.
class RetK
    func m()
        return
    end
end
func checkValuelessReturn()
    func retNone()
        return
    end
    func retImplicit()
        var unused = 1
    end
    func retSpread()
        return retNone()
    end
    func twoArgs(a, b)
        return "" + a + "|" + b
    end
    var rn = retNone()
    var ri = retImplicit()
    var rs = retSpread()
    assert(rn == nil and ri == nil and rs == nil)
    var rd, re = retNone()
    assert(rd == nil and re == nil)
    assert(RetK().m() == nil)
    ## Zero values REMAIN zero values where the count matters: an array literal ending on such a
    ## call is empty, and a non-final argument is adjusted to exactly one nil (the Lua model).
    assert(#[retNone()] == 0)
    assert(twoArgs(retNone(), "tail") == "nil|tail")
end
checkValuelessReturn()

## ── Multi-value expansion on a METHOD call ──────────────────────────────────
## The rule held everywhere but here: `obj.m(...)` was adjusted to ONE value, silently. The layout
## is the reason — an expansion rides on a call to a VALUE, while only a method call can decide
## whether the receiver takes `self` — so what is checked below is that BOTH hold at once.
##
## The declarations stay at the TOP level, where a class and a `func` cost no register, and the
## locals live in one function with a budget of its own: this file is close to the 255 registers
## the top level allows, and a peak reached inside a `do` block counts just the same.
class SinkVa
    func init()
        self.seen = []
    end
    func take(...)
        for v in [...] do
            self.seen.push(v)
        end
        return #self.seen
    end
    func three(a, b, c)
        return "{a}/{b}/{c}"
    end
end

class VaBase
    func init()
        self.log = ""
    end
    func note(...)
        for v in [...] do
            self.log = self.log + "{v}"
        end
        return self.log
    end
end
class VaChild extends VaBase
    func note(...)
        return "[" + super.note(...) + "]"
    end
end
class VaTwo
    func go(...)
        return ...
    end
end

global vaMap = {}
global vaOpt = {}
global vaCount = 0
global vaArr = [1, 2, 3]

func vaPair()
    return 10, 20
end
func vaIdx()
    return 2, 99
end
func vaCounted()
    vaCount += 1
    return 1, 2
end
func vaFwd(...)
    return SinkVa().take(...)
end
func vaFwd2(...)
    return vaMap.join(...)
end
func vaFwd3(...)
    return "abcdef".substr(...)
end
func vaFwd4(...)
    return VaTwo().go(...)
end

## A variadic function must keep its `...` across a NESTED call. It did not: a callee's registers
## start at the call base and run for its own reg_count, which can reach past the caller's own —
## and that is exactly where the caller's varargs live. A register-hungry callee therefore
## overwrote them, and `...` read back that callee's leftovers, silently. Found through the method
## expansion below, whose callee happened to be hungry enough to show it.
func vaFat(a)
    var t1 = a + 1
    var t2 = t1 + a
    var t3 = t2 + t1
    var t4 = t3 + t2
    var t5 = t4 + t3
    var t6 = t5 + t4
    var t7 = t6 + t5
    var t8 = t7 + t6
    var t9 = t8 + t7
    return t9 + t8
end
func vaAfterNested(...)
    var used = vaFat(1)
    var out = ""
    for v in [...] do
        out = out + "[" + "{v}" + "]"
    end
    return out + "/{used}"
end
func vaInner(...)
    var t1 = 1
    var t2 = t1 + 1
    var t3 = t2 + 1
    var t4 = t3 + 1
    var out = ""
    for v in [...] do
        out = out + "{v}"
    end
    return out
end
func vaAfterVariadic(...)
    var inner = vaInner(7, 8, 9, 10, 11)
    var out = ""
    for v in [...] do
        out = out + "[" + "{v}" + "]"
    end
    return out + "/" + inner
end

func vaBuiltinTail(...)
    return "{math.max(0, ...)}/{math.min(...)}"
end

class VaFwd
    func take(...)
        return vaInner(...)
    end
end
## A vararg tail forwarded through a METHOD, with a live method call before it: three variadic
## frames at once (this function, take, vaInner), and the innermost one's window plus its own
## vararg area reach past the OUTERMOST one's varargs. Lifting only the immediate caller's buried
## them: vaInner read back 1, 1, 9 for 7, 8, 9, and this function's own `...` was gone too.
func vaThreeDeep(...)
    var vaFwd = VaFwd()
    var first = vaFwd.take(1)
    var second = vaFwd.take(...)
    var out = ""
    for v in [...] do
        out = out + "[" + "{v}" + "]"
    end
    return first + "/" + second + "/" + out
end

class VaSix
    func init(a, b, c, d, e, f)
        self.first = a
    end
end
func vaAfterClass(...)
    var o = VaSix(1, ...)
    var out = ""
    for v in [...] do
        out = out + "[" + "{v}" + "]"
    end
    return out + "/{o.first}"
end

func vaCheck()
    assert(vaAfterNested(1, 2, 3) == "[1][2][3]/144")   ## the varargs survived the nested call
    ## And survived a callee that is ITSELF variadic: its vararg area starts above its register
    ## window and reaches further, so lifting to the window's end alone was not enough.
    assert(vaAfterVariadic(1, 2, 3) == "[1][2][3]/7891011")
    ## And survived instantiating a CLASS with a `...` tail: that path writes its arguments at the
    ## static register, past the slots the compiler reserved, so it wrote over the caller's own
    ## varargs BEFORE any frame was pushed — `f(7, 8, 9, 10, 11)` read back 11, 8, 9, 10, 11.
    assert(vaAfterClass(7, 8, 9, 10, 11) == "[7][8][9][10][11]/1")
    ## Three variadic frames live at once — see vaThreeDeep. The outermost frame's varargs are the
    ## ones that were lost, so the assertion checks BOTH what the innermost call received and what
    ## the outer `...` still reads afterwards.
    assert(vaThreeDeep(7, 8, 9) == "1/789/[7][8][9]")
    ## A BUILTIN under a `...` tail: the branch the abandoned fresh area used to size its result
    ## slots for. It is reachable without graphics, unlike a builtin returning TWO values under a
    ## tail (`var w, h = gfx.measureText(...)`), which only the Xvfb run can exercise.
    assert(vaBuiltinTail(3, 9, 4) == "9/3")

    ## Declared HERE, not at the top level: `func obj.field(...)` is a lambda assigned to a field,
    ## so it takes a register, and this file leaves none to spare up there.
    func vaMap.join(...)
        var out = ""
        for v in [...] do
            out = out + "{v}"
        end
        return out
    end
    func vaOpt.one(a, b)
        return "{a},{b}"
    end

    assert(vaFwd(1, 2, 3) == 3)      ## self injected AND three varargs arrived
    assert(vaFwd() == 0)             ## no vararg at all
    var sink = SinkVa()
    assert(sink.three(1, vaPair()) == "1/10/20")   ## a call in last position
    assert(sink.take(vaPair()) == 2)               ## a call as the only argument

    ## A MAP member takes no self, so its arguments must NOT be shifted by one.
    assert(vaFwd2(1, 2, 3) == "123")
    assert(vaMap.join(vaPair()) == "1020")

    ## A native method of a string and of an array.
    assert(vaFwd3(2, 3) == "bcd")
    vaArr.insert(vaIdx())
    assert(vaArr[2] == 99)

    ## `super` goes through the same compiler path, so it expands too.
    assert(VaChild().note(7, 8) == "[78]")

    ## An OPTIONAL call is the exception: its arguments stay unevaluated, so a multi-value tail is
    ## adjusted to one value instead of expanding.
    assert(vaOpt.one?(vaCounted()) == "1,nil")
    assert(vaCount == 1)
    assert(vaOpt.missing?(vaCounted()) == nil)
    assert(vaCount == 1)             ## a missing method evaluates nothing at all

    ## The expansion survives a multi-return, and nests.
    var a, b, c = vaFwd4(4, 5, 6)
    assert(a == 4 and b == 5 and c == 6)
    var two = VaTwo()
    assert(two.go(two.go(1, 2)) == 1)
    print("method-call expansion ok")
end
vaCheck()

## ── Compiler: calls and destructuring that expand a tail ──
func cxTwo(...)
    return ...
end
global cxP
global cxQ
func cxVa(...)
    var p, q = cxTwo(...)
    var r, s = cxTwo(cxTwo(5, 6))
    cxP, cxQ = cxTwo(...)
    return p, q, r, s
end
var cxV1, cxV2, cxV3, cxV4 = cxVa(7, 8)
assert(cxV1 == 7 and cxV2 == 8 and cxV3 == 5 and cxV4 == 6)
assert(cxP == 7 and cxQ == 8)

## an expression as the callee takes the spread too
var cxFns = [func(...) return ... end]
func cxCallIdx(...)
    return cxFns[1](...)
end
var cxC1, cxC2, cxC3 = cxCallIdx(1, 2, 3)
assert(cxC1 == 1 and cxC2 == 2 and cxC3 == 3)

## `...` as a single value is the first vararg
func cxFirst(...)
    var f = ...
    return f
end
assert(cxFirst(9, 8) == 9)

## a constructor's return value is evaluated for its effect, and the object is returned anyway
var cxCalls = 0
func cxCount(n)
    cxCalls += 1
    return n
end
class CxK
    func init(n)
        self.n = n
        return cxCount(n)
    end
end
assert(CxK(3).n == 3 and cxCalls == 1)

## A function whose LAST statement is an `if` (or a `switch`) that returns in its branch still ends with
## its own epilogue: the jump that skips the branch lands right after the branch's RETURN, and with no
## epilogue there the function fell off its end into the code that follows it — the next function, or
## its own body again (an endless loop, then "stack overflow").
func endGuard(x)
    if x == 0 then
        return "zero"
    end
end
func endNeighbour()
    return "neighbour"
end
assert(endGuard(0) == "zero")
assert(endGuard(1) == nil)
assert(endNeighbour() == "neighbour")

func endGuardPair(x)
    if x == 0 then
        return 1, 2
    end
end
var egA, egB = endGuardPair(5)
assert(egA == nil and egB == nil)

func endSwitch(x)
    switch x
        case 1
            return "one"
        case 2
            return "two"
    end
end
func endSwitchNeighbour()
    return "after"
end
assert(endSwitch(2) == "two")
assert(endSwitch(9) == nil)
assert(endSwitchNeighbour() == "after")

class EndGuardCls
    func pick(x)
        if x == 0 then
            return "zero"
        end
    end
    func other()
        return "other"
    end
end
var egObj = EndGuardCls()
assert(egObj.pick(0) == "zero")
assert(egObj.pick(1) == nil)
assert(egObj.other() == "other")

var endLambda = func(x)
    if x == 0 then
        return "zero"
    end
end
assert(endLambda(0) == "zero")
assert(endLambda(1) == nil)

## ── A running closure keeps its upvalues alive ──────────────────────────────
## The frame holds the closure it runs: when the script drops the last other reference in the middle of
## the call, the captured variable must still be readable, and a closure called again afterwards is intact.
var dropped = nil
func makeSelfDropping(seed)
    var n = seed
    return func(x)
        dropped = nil
        n = n + x
        return n
    end
end
dropped = makeSelfDropping(10)
assert(dropped(5) == 15)
assert(dropped == nil)
var kept = makeSelfDropping(1)
var again = kept
assert(kept(1) == 2 and again(1) == 3)

## ── An indexed write reads its container and key BEFORE the value runs code ────
## The key and the container are read in place (no copy) when nothing to their right can run code; with a call
## on the right, a captured local the call changes must still be read as it was before.
var wrI = 1
var wrArr = [10, 20, 30]
func wrBump()
    wrI = wrI + 1
    return 99
end
wrArr[wrI] = wrBump()
assert(wrArr[1] == 99 and wrArr[2] == 20 and wrI == 2)
var wrRows = [[0, 0], [0, 0]]
var wrR = 1
func wrNext()
    wrR = 2
    return 7
end
wrRows[wrR][wrR] = wrNext()
assert(wrRows[1][1] == 7 and wrRows[2][2] == 0)

## The ordinary call (a function that is not variadic, given exactly its parameters) takes a short way in the VM; every other
## shape of call must still take the long one, by name and through a value alike.
func pcAdd(a, b)
    return a + b
end
func pcDefault(a, b = 10)
    return a + b
end
func pcRest(a, ...)
    return a + #[...]
end
var pcByValue = pcAdd
var pcDefaultValue = pcDefault
var pcRestValue = pcRest
assert(pcAdd(1, 2) == 3 and pcByValue(1, 2) == 3)
assert(pcDefault(1) == 11 and pcDefault(1, 2) == 3)
assert(pcDefaultValue(1) == 11 and pcDefaultValue(1, 2) == 3)
assert(pcRest(1) == 1 and pcRest(1, 7, 8) == 3)
assert(pcRestValue(1) == 1 and pcRestValue(1, 7, 8) == 3)
var pcN = 0
var pcCount = func(step)
    pcN = pcN + step
    return pcN
end
assert(pcCount(2) == 2 and pcCount(3) == 5 and pcN == 5)
func pcMake(start)
    var n = start
    return func(step)
        n = n + step
        return n
    end
end
var pcA = pcMake(10)
var pcB = pcMake(100)
assert(pcA(1) == 11 and pcB(1) == 101 and pcA(1) == 12 and pcB(5) == 106)
var pcSum = 0
for i = 1, 5 do
    var inc = func(x)
        return x + i
    end
    pcSum = pcSum + inc(10)
end
assert(pcSum == 65)

## ── Compiler: a recursive top-level function after a top-level `var` ───────
## Its recursive calls are compiled before its upvalues are known. They are direct (CALL_FUNC) unless the body NAMES a
## top-level local; a capture the scan missed would run the closure without its upvalues. Every way of naming one is
## exercised below, each in a recursive function, and the capture is reached at every depth.
var rcBase = 1000
var rcLog = []
var rcTable = {}
func rcRead(n)
    if n == 0 then
        return rcBase
    end
    return rcRead(n - 1) + 1
end
assert(rcRead(3) == 1003)
func rcWrite(n)
    rcBase = rcBase + 1
    if n > 0 then
        rcWrite(n - 1)
    end
end
rcWrite(2)
assert(rcBase == 1003)
func rcCompound(n)
    rcBase += 1
    if n > 0 then
        rcCompound(n - 1)
    end
end
rcCompound(1)
assert(rcBase == 1005)
var rcAdd = func(x) return x + 1 end
func rcCallLocal(n)
    if n == 0 then
        return 0
    end
    return rcAdd(rcCallLocal(n - 1))
end
assert(rcCallLocal(4) == 4)
func rcIndexAssign(n)
    rcTable[n] = n * 2
    if n > 0 then
        rcIndexAssign(n - 1)
    end
end
rcIndexAssign(2)
assert(rcTable[0] == 0 and rcTable[2] == 4)
func rcLambdaOnly(n)
    var push = func(v) rcLog.push(v) end
    push(n)
    if n > 0 then
        rcLambdaOnly(n - 1)
    end
end
rcLambdaOnly(2)
assert(rcLog.join(",") == "2,1,0")
func rcNestedFunc(n)
    func inner()
        return rcBase
    end
    if n == 0 then
        return inner()
    end
    return rcNestedFunc(n - 1)
end
assert(rcNestedFunc(3) == 1005)
func rcMethod(n)
    class RcBox
        func get()
            return rcBase
        end
    end
    if n == 0 then
        return RcBox().get()
    end
    return rcMethod(n - 1)
end
assert(rcMethod(2) == 1005)
var rcHandlers = {}
func rcFieldFunc(n)
    func rcHandlers.last()
        return n
    end
    if n > 0 then
        rcFieldFunc(n - 1)
    end
end
rcFieldFunc(2)
assert(rcHandlers.last() == 0)
## a parameter SHADOWING a top-level local: the conservative path, still correct
func rcShadow(rcBase)
    if rcBase == 0 then
        return 0
    end
    return rcShadow(rcBase - 1) + 2
end
assert(rcShadow(3) == 6)
## naming nothing of the top level: the direct path
func rcPlain(n)
    if n <= 1 then
        return n
    end
    return rcPlain(n - 1) + rcPlain(n - 2)
end
assert(rcPlain(15) == 610)

## A variadic frame starts above all its arguments, its varargs left below it, and its results go back down to where the
## call began: a constructor, a method, a meta-method, a deep recursion and a coroutine body, each variadic.
class VaBox
    func init(...)
        self.n = #[...]
    end
    func pick(i, ...)
        return [...][i]
    end
    func __add(...)
        return VaBox(1, 2, 3, ...)
    end
end
var vaBox = VaBox(7, 8)
assert(vaBox.n == 2, "a variadic constructor returns the object")
assert(vaBox.pick(2, "a", "b", "c") == "b", "a variadic method returns to its call")
assert((vaBox + vaBox).n == 4, "a variadic meta-method")
func vaDepth(n, ...)
    if n == 0 then
        return #[...]
    end
    return vaDepth(n - 1, n, ...)
end
assert(vaDepth(50) == 50, "fifty variadic frames, each above the varargs of the last")
var vaCo = coroutine.create(func(a, ...)
    var got = yield a, ...
    return got, ...
end)
assert([coroutine.resume(vaCo, 1, 2, 3)].join(",") == "1,2,3", "a variadic coroutine body yields its varargs")
assert([coroutine.resume(vaCo, "x")].join(",") == "x,2,3", "and still has them when it resumes")

## A deep recursion fits: the register file was capped at 4096 registers for the whole program, so a
## function of three registers failed near 1300 levels. 10,000 levels stay under the browser's ceiling too.
func deepRec(n)
    if n == 0 then
        return 0
    end
    return deepRec(n - 1) + 1
end
assert(deepRec(10000) == 10000)

## INLINING: a top-level function whose body is one `return <expression>` is compiled in place of its calls. What
## the call meant must not change.
global inCount = 0
func inNext()
    inCount += 1
    return inCount
end
func inSquare(x)
    return x * x
end
## Each argument is evaluated once, in order.
assert(inSquare(inNext()) == 1 and inCount == 1)
func inPair(a, b)
    return a * 10 + b
end
assert(inPair(inNext(), inNext()) == 23)
## A parameter hides a local of the caller with the same name, for the body only.
var inX = 5
func inTwice(inX)
    return inX * 2
end
assert(inTwice(3) == 6 and inX == 5)
## The body reads the GLOBAL even where a local of the same name is in scope: there the call stays a call.
global inG = 2
func inAddG(x)
    return x + inG
end
func inShadowed()
    var inG = 100
    return inAddG(1)
end
assert(inShadowed() == 3 and inAddG(1) == 3)
## An inlined call is ONE value wherever a call would expand: a destructuring, an array, a tail argument, a return.
func inCountArgs(...)
    return [...].len()
end
## Each case follows a call of three values, so a path that read the count of the last call would find 3.
var inW1, inW2, inW3 = maTrois()
var inA, inB = inPair(1, 2)
assert(inA == 12 and inB == nil)
inW1, inW2, inW3 = maTrois()
assert([inPair(1, 2)].len() == 1)
inW1, inW2, inW3 = maTrois()
assert(inCountArgs(0, inPair(1, 2)) == 2)
func inRet()
    return inPair(3, 4)
end
inW1, inW2, inW3 = maTrois()
var inP, inQ = inRet()
assert(inP == 34 and inQ == nil)
## The value of an inlined call is read where the call put it, whatever its body is: a constant and a bare parameter
## are values that no operation writes, and the last register an argument used is not theirs.
func inTen(a)
    return 10
end
func inSame(a)
    return a
end
var inSum = 4
inSum += inTen(inSum / 2)
assert(inSum == 14 and 1 + inTen(inSum * 2) == 11)
assert(inSame(inSum + 1) * inSame(inSum + 2) == 240)
var inSeen = ""
switch inTen(inSum + 3)
case 10
    inSeen = "ten"
end
assert(inSeen == "ten")
## A call above the declaration is a call to a name not defined yet, whether the body could be inlined or not.
var inEarly = ""
try
    inLate(1)
catch e
    inEarly = e
end
assert(inEarly == "undefined: inLate")
func inLate(a)
    return a + 1
end
assert(inLate(1) == 2)
## A recursive body is inlined once at the call; the call inside it stays a call.
func inFact(n)
    return n <= 1 and 1 or n * inFact(n - 1)
end
assert(inFact(6) == 720)
## An inlined body may call another inlined function.
func inQuad(x)
    return inSquare(x) * inSquare(x)
end
assert(inQuad(2) == 16)
## Fewer arguments than parameters: a real call, the missing one nil.
func inOrZero(a, b)
    return b == nil and a or a + b
end
assert(inOrZero(4) == 4 and inOrZero(4, 1) == 5)
## A local argument is read in place, not copied, when no closure of the function can write it; the body may then
## write its result into that same local.
func inMix(x, y)
    return x * y + x
end
func inSelfArg()
    var a = 3
    a = inMix(a, a)
    return a
end
assert(inSelfArg() == 12)
## When a closure of the function can write the local, the argument is copied: the parameter keeps the value it had at
## the call, even if the body runs code that changes the local.
func inAfterHook(n)
    return inHook() + n
end
func inCaptured()
    var a = 1
    global inHook = func()
        a = 100
        return 0
    end
    return inAfterHook(a)
end
assert(inCaptured() == 1)
## The same at the top level, where every top-level function may write a top-level local.
var inTopA = 1
func inTopBump()
    inTopA = 100
    return 0
end
func inTopAfter(n)
    return inTopBump() + n
end
assert(inTopAfter(inTopA) == 1)
## A closure that rebinds the argument through a multiple assignment is seen too.
var inTopB = 1
func inTopSwap()
    inTopB, inTopA = 100, 1
    return 0
end
func inTopAfterSwap(n)
    return inTopSwap() + n
end
assert(inTopAfterSwap(inTopB) == 1)

## A function of the top level is a value above its declaration too, as it can be called there: in a variable, an argument, a map,
## and it is the same value as below.
func namedEarly()
    var one = declaredLater
    var kept = {go: closesLater}
    return [one(1), kept.go(1), [1, 2].map(declaredLater).join(), one]
end
var laterBase = 10
func declaredLater(n)
    return n + 1
end
func closesLater(n)
    return laterBase + n
end
var early = namedEarly()
assert(early[1] == 2 and early[2] == 11 and early[3] == "23")
assert(early[4] == declaredLater)
