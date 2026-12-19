## Regression tests — Classes and instances: super, meta-methods, __str, constructors.
## Each block locks down one precise bug. Run: ./build/ollin tests/regressions/language/classes.ol — it must finish without error.

## ── Compiler: super ─────────────────────────────────────────────────────────
## #2 super across three levels (infinite recursion before, when the parent was looked up through the class of self)
class SA
    func tag() return "A" end
end
class SB extends SA
    func tag() return super.tag() end
end
class SC extends SB
    func tag() return super.tag() end
end
assert(SC().tag() == "A")

## super across two levels, with a value (no regression)
class NA
    func val() return 1 end
end
class NB extends NA
    func val() return super.val() + 10 end
end
assert(NB().val() == 11)

## ── VM: instantiating a class through a map field (the alias.Class() case) ──
class Widget
    func init(v) self.n = v end
end
global ns = {}
ns.W = Widget
var wi = ns.W(7)
assert(wi.n == 7)

## ── VM: <> honours __eq (before: == and <> were true at once) ───────────────
class EqV
    func init(x) self.x = x end
    func __eq(o) return self.x == o.x end
end
assert(EqV(1) == EqV(1))
assert(not (EqV(1) <> EqV(1)))
assert(EqV(1) <> EqV(2))

## ── VM: symmetric comparisons of instances (__lt and __le) ──────────────────
## (before: an instance to the left of > or to the right of < raised an error)
class CmpN
    func init(v) self.v = v end
    func __lt(o) return self.v < o end
    func __le(o) return self.v <= o end
end
var cn = CmpN(5)
assert(cn < 9)
assert(9 > cn)
assert(cn > 3)      ## an instance on the LEFT of >
assert(3 < cn)      ## an instance on the RIGHT of <
assert(cn >= 5)
assert(cn <= 5)

## ── VM: a meta-method call in a loop must not leak registers ────────────────
## (before: try_meta_binary/try_meta_unary push their frame at regs.size(), and neither
## op_RETURN nor finish_return (RETURN_V/RETURN_SPREAD) ever gave that space back — every
## `a + b` on instances permanently consumed a few registers, overflowing the register budget
## (4096 at the time) after a few hundred calls, with no recursion in sight. Two shapes are exercised: a
## meta-method body returning a scalar (plain RETURN) and one returning a freshly constructed
## instance (RETURN_V/RETURN_SPREAD), which leaked independently.
class LeakScalar
    func init(x) self.x = x end
    func __add(o) return self.x + o.x end   ## plain RETURN
end
var lsA = LeakScalar(1)
var lsB = LeakScalar(2)
var lsAcc = 0
for i in [1;2000] do
    lsAcc += lsA + lsB
end
assert(lsAcc == 6000)

class LeakCtor
    func init(v) self.v = v end
    func __add(o) return LeakCtor(self.v + o.v) end   ## RETURN_V: the value is a call
    func __neg()  return LeakCtor(-self.v) end
    func __eq(o)  return self.v == o.v end
end
var lc = LeakCtor(1)
var lcOther = LeakCtor(1)
for i in [1;2000] do
    lc = lc + LeakCtor(1)
    var negated = -lc                 ## RETURN_V again, through try_meta_unary
    var eqCheck = lc == lcOther       ## negate_result path, through <>
    var neqCheck = lc <> lcOther
end
assert(lc.v == 2001)

## ── VM: concatenation with __str, and no use-after-free ─────────────────────
class StrP
    func __str() return "SP" end
end
assert("x=" + StrP() == "x=SP")

## A __str that returns something other than a string is DESCRIBED, never dropped: a boolean,
## an array or a map used to yield the empty string in silence.
class StrBool
    func __str() return true end
end
class StrArr
    func __str() return [1, 2] end
end
class StrNum
    func __str() return 42 end
end
assert("[" + StrBool() + "]" == "[true]")
assert("[" + StrArr() + "]" == "[\{array}]")
assert("[" + StrNum() + "]" == "[42]")

## the other values a `__str` may hand back are named by their kind
class StrMap
    func __str() return {a: 1} end
end
class StrRange
    func __str() return [1;3] end
end
class StrFunc
    func __str() return func() end end
end
class StrClassValue
    func __str() return StrNum end
end
assert("[" + StrMap() + "]" == "[\{map}]" and "[" + StrRange() + "]" == "[\{range}]")
assert("[" + StrFunc() + "]" == "[\{function}]" and "[" + StrClassValue() + "]" == "[\{class}]")

## A `__str` that RETURNS NOTHING reads "nil", the value its result slot holds — the same answer
## whether it is written in Ollin or native, since both now go down one road.
class StrVoid
    func __str() return end
end
assert("[" + StrVoid() + "]" == "[nil]")

## A CLASS passes is_callable but is not a `__str`: naming the class is all that can be said, and
## calling it would instantiate. Only the class NAME comes back.
class StrIsClass
end
StrIsClass.__str = StrP
assert("[" + StrIsClass() + "]" == "[\{StrIsClass}]")

## ── core: printing several instances that have __str (a use-after-free before) ──
## value_to_string(__str) runs bytecode and may reallocate regs; print read args[i] straight from
## regs, which left a dangling pointer for the following arguments. Fixed by copying the
## arguments, as printf does. We merely check that it does not crash.
class PrUAF
    func init(n) self.n = n end
    func __str() return "P" + self.n end
end
func pr_deep(d)
    if d > 0 then
        return pr_deep(d - 1)
    end
    return PrUAF(9)
end
print(PrUAF(1), 42, PrUAF(2), PrUAF(3))
print(pr_deep(30), PrUAF(4), pr_deep(20))

## ── A constructor gives the OBJECT, and the COMPILER is what settles it ────
## `init` used to be a flag on the call frame: the VM saved self, popped, then rewrote the result
## in its three return paths. The compiler knows it is compiling an init, so every `return` there
## evaluates its values — they may have side effects — and hands back self, which sits in R[0].
class CtA
    func init(x)
        self.x = x
        if x > 10 then
            return "too big"     ## an explicit return in the middle: the object still wins
        end
        self.tag = "small"
        return 42
    end
end
class CtB
    func init()
        var f = func() return 7 end
        self.v = f()
    end
end

## a `return` inside a try inside a constructor: the handler must still be live for the value
class CtC
    func init(v)
        try
            self.v = v.field
            return
        catch e
            self.v = "caught"
        end
    end
end

## a multiple return from an init still yields the object, and nothing more
class CtD
    func init() return 1, 2, 3 end
end
func ctorChecks()
    var a1 = CtA(3)
    var a2 = CtA(99)
    assert(a1.x == 3 and a1.tag == "small")
    assert(a2.x == 99 and a2.tag == nil) ## the early return did leave the rest unrun
    assert(a1 <> 42 and a2 <> "too big")
    assert(CtC(1).v == "caught")
    assert(CtB().v == 7)                 ## a lambda inside a constructor keeps its own return value
    var g1, g2 = CtD()                   ## a multiple return still yields the object, and nothing more
    assert(g1 <> nil and g2 == nil)
end
ctorChecks()

## an optional call through super: the parent method is called when it is there
class SqBase
    func tag() return "base" end
end
class SqChild extends SqBase
    func tag() return super.tag?() end
end
assert(SqChild().tag() == "base")

print("regressions ok")

## `__class__` is NOT part of the language: it is a key like any other. The class of an object is a slot the engine
## fills, that no script reads or writes, and it used to be reachable under that name (and a number stored there was
## read as a pointer to a map: a crash, from a script or from a JSON text).
class CxBase
    func tag() return "base" end
end
class CxOther
    func tag() return "other" end
end
var cxObj = CxBase()
cxObj.__class__ = CxOther
assert(cxObj.tag() == "base", "writing __class__ does not change the class of an object")
assert(cxObj.__class__ == CxOther, "it is stored as the field it is")
cxObj["__class__"] = 5
assert(cxObj.__class__ == 5 and cxObj.tag() == "base", "a number there is only a number")
var cxPlain = {__class__: 7, a: 1}
assert(cxPlain.__class__ == 7 and len(cxPlain) == 2, "a literal key is an entry like the others")
var cxBare = {a: 1}
assert(cxBare.__class__ == nil, "a map has no such field until one is written")
var cxProto = {__str: func(self) return "viaProto" end}
var cxWith = {__class__: cxProto}
assert("{cxWith}" == "{map}", "a map is not given a class by that key: it has no prototype chain")

## classOf and instanceOf: the only way to ask for the class of an object, which no script can read as a field.
class CxAnimal
end
class CxDog extends CxAnimal
end
class CxCat extends CxAnimal
end
class CxPuppy extends CxDog
end
var cxPup = CxPuppy()
assert(classOf(cxPup) == CxPuppy and classOf(CxCat()) == CxCat, "the class an instance was made from")
assert(classOf({}) == nil and classOf(5) == nil and classOf(nil) == nil and classOf(CxDog) == nil, "nil for what is no instance")
assert(classOf(CxPuppy()) == CxPuppy, "of an object that nothing else holds")
assert(instanceOf(cxPup, CxPuppy) and instanceOf(cxPup, CxDog) and instanceOf(cxPup, CxAnimal), "all along the chain")
assert(not instanceOf(cxPup, CxCat) and not instanceOf(CxDog(), CxPuppy), "not a sibling, not a subclass")
assert(not instanceOf({}, CxAnimal) and not instanceOf(5, CxAnimal) and not instanceOf(nil, CxAnimal), "what is no instance is none")
assert(not instanceOf(CxPuppy, CxAnimal), "a class is not an instance of its parent")
assert(instanceOf(Color(1), Color) and classOf(Color(1)) == Color, "a native class too")
assert(instanceOf(cxPup, CxDog) == true and typeof(instanceOf(cxPup, CxCat)) == "bool")

## The same goes for the name of a class and the class it extends: slots of the engine, no entries. A script can neither
## read them nor write them, so there is no cycle to follow for ever.
assert(CxDog.__parent__ == nil and CxDog.__name__ == nil and len(CxDog) == 0, "a class holds its methods and nothing more")
class CxNamed
    func hello()
        return "hello"
    end
end
class CxChild extends CxNamed
    func other()
        return "other"
    end
end
assert(len(CxChild) == 1 and map.keys(CxChild)[1] == "other", "the entries of a class are its methods")
CxChild.__parent__ = CxChild
CxChild.__name__ = "Nope"
assert(CxChild().hello() == "hello" and instanceOf(CxChild(), CxNamed), "writing them changes nothing of the chain")
assert(CxChild().missing == nil and not instanceOf(CxChild(), CxDog), "a missing field ends the walk")
assert("{CxChild()}" == "\{CxChild}", "nor the name an instance wears")

## A class that extends another has a link to it (Map::proto) and is still no instance: as an operand it is not an object
## whose meta-method could run, so it never reaches the __add of its parent.
class CxOp
    func __add(o)
        return 42
    end
end
class CxOpChild extends CxOp
end
var cxOpSum = nil
try
    cxOpSum = CxOpChild + 1
catch e
end
assert(cxOpSum == nil, "a class is no operand of its parent's meta-methods")
assert(CxOp() + 1 == 42 and CxOpChild() + 1 == 42, "the instances of both are")

## The class slot is not a field: an instance has no key of its own for it, and an empty one is still true.
class CxEmpty
end
var cxEmpty = CxEmpty()
var cxSeen = 0
for k in cxEmpty do
    cxSeen += 1
end
assert(len(cxEmpty) == 0 and cxSeen == 0, "an instance with no field has none, and iterating it finds none")
assert(cxEmpty and true, "and it is truthy all the same")
assert(not ({} and true), "while an empty map is still false")

## Instances share SHAPES (Shape, map.h), and one read site serves every object of a shape, from its own slot or from
## its class. Each case below reads through ONE site (a function) so the cache entry of the first object meets the next.
class ShPt
    func init(x, y)
        self.x = x
        self.y = y
    end
    func sum()
        return self.x + self.y
    end
end
class ShOther
    func init(y, x)
        self.y = y
        self.x = x
    end
    func sum()
        return 100
    end
end
func shX(o)
    return o.x
end
func shSum(o)
    return o.sum()
end
var shA = ShPt(1, 2)
var shB = ShPt(3, 4)
var shC = ShOther(5, 6)
assert(shX(shA) == 1 and shX(shB) == 3 and shX(shC) == 6, "one site reads the field of each object, in its own order")
assert(shSum(shA) == 3 and shSum(shB) == 7 and shSum(shC) == 100, "and the method of each class")
shB.sum = func() return -1 end
assert(shSum(shA) == 3 and shB.sum() == -1, "an own field added later shadows the method for that object only")
ShPt.sum = func(self) return self.x * 10 end
assert(shSum(shA) == 10, "a method replaced in the class is seen through the cache")
ShPt.sum = nil
var shGone = nil
try
    shGone = shSum(shA)
catch e
end
assert(shGone == nil, "and a method removed from it is gone")
shA.x = nil
assert(shX(shA) == nil and shA.y == 2 and len(shA) == 1, "a field set to nil is removed (the object leaves its shape)")
shA.x = 9
assert(shX(shA) == 9 and shX(ShPt(7, 8)) == 7, "and a shaped object still reads right after it")
var shKey = ShPt(1, 2)
shKey[1] = "one"
assert(shKey[1] == "one" and shX(shKey) == 1 and len(shKey) == 3, "a key that is no name leaves the shape too")
class ShWide
end
var shWide = ShWide()
for i = 1, 40 do
    shWide["f" + i] = i
end
assert(len(shWide) == 40 and shWide.f1 == 1 and shWide.f40 == 40, "many fields leave the shape for a dictionary")
var shCopy = map.copy(shB)
shCopy.x = 30
assert(shX(shCopy) == 30 and shX(shB) == 3 and instanceOf(shCopy, ShPt), "a copy has its own slots and keeps its class")
map.clear(shCopy)
shCopy.y = 1
assert(len(shCopy) == 1 and shCopy.y == 1 and shX(shCopy) == nil, "a cleared object starts over")
var shKeys = map.keys(ShPt(1, 2))
assert(len(shKeys) == 2 and shKeys.has("x") and shKeys.has("y"), "iteration and keys see the slots")
