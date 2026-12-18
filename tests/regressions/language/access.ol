## Regression tests — Member access: the inline cache and names that collide with class members.
## Each block locks down one precise bug. Run: ./build/ollin tests/regressions/language/access.ol — it must finish without error.

## GET_INDEX inline cache: invalidated when the map mutates, through its version
var ic = {x: 1, y: 2}
var ic_a = ic.x            ## fills the cache: (ic, "x") = 1
ic["x"] = 99               ## a mutation bumps the version, hence invalidates the cache
assert(ic_a == 1)
assert(ic.x == 99)         ## it must read again, not serve 1
ic["x"] = "str"            ## a change of type through the same site
assert(ic.x == "str")
var ic_s = 0               ## a site inside a loop, mutated every turn
for i = 1, 5 do
    ic["x"] = i
    ic_s += ic.x
end
assert(ic_s == 15)

## GET_INDEX inline cache: it only ever covers the object's OWN data. A resolution through the
## chain (the class, then the classes it extends) is NOT cached, so a mutation of the class stays visible from an
## instance already created.
class ICA
    func init(v)
        self.v = v
    end
    func kind()
        return "ICA"
    end
end
class ICB extends ICA
    func kind()
        return "ICB"
    end
end
var ica = ICA(1)
assert(ica.v == 1)         ## an own field, hence cacheable
ica.v = 2
assert(ica.v == 2)         ## a mutation of the instance bumps the version, so nothing stale
ICA["tag"] = "c1"
assert(ica.tag == "c1")    ## through the chain, which is not cached
ICA["tag"] = "c2"
assert(ica.tag == "c2")    ## a second mutation of the class is seen
ica["tag"] = "own"
assert(ica.tag == "own")   ## the own data shadows the class
var icb = ICB(5)
assert(icb.kind() == "ICB")
assert(icb.get_v_ok == nil)
assert(ICB.tag == "c2")    ## inherited from the parent class

## inline cache: the cached value is a NON-owning reference to the slot inside the map. The
## destination register may alias the object's own (`m = m.inner`), and the write would then
## destroy the map the value comes from, so the copy must happen BEFORE the register is written.
var ali = {inner: {v: 42}}
ali = ali.inner
assert(ali.v == 42)
var deep = {x: {x: {x: 9}}}
var pd = deep
for i = 1, 2 do
    pd = pd.x
end
assert(pd.x == 9)

## Writing nil onto a name that collides with a class method or the `len` fallback is a NO-OP
## (nil erases an absent key), so neither resolution can ever be confused by it.
class NilSh
    func init()
        self.a = 1
    end
    func m()
        return "klass"
    end
end
var nsh = NilSh()
nsh["m"] = nil
assert(nsh.m() == "klass")     ## the class method stays reachable
var nlen = {x: 1}
nlen["len"] = nil
assert(nlen.len() == 1)         ## the one REAL key; the built-in `len` fallback still resolves

## ── A cached field read follows an in-place overwrite ────────────────────────
## Overwriting a field leaves its slot where it is, so the inline cache of a GET_INDEX keeps answering —
## and must answer with the NEW value. Adding or deleting a key moves slots and must drop it.
var cacheObj = {a: 1, b: 2}
var cacheSeen = 0
for cacheI = 1, 6 do
    cacheSeen = cacheSeen * 10 + cacheObj.a
    cacheObj.a = cacheObj.a + 1
end
assert(cacheSeen == 123456)
var cacheLog = []
for cacheI = 1, 5 do
    cacheLog.push(cacheObj.b)
    if cacheI == 2 then
        cacheObj.b = nil               ## the entry disappears: the read must see nil, not the old slot
    elseif cacheI == 3 then
        cacheObj.b = 7                 ## and appears again, in a possibly different slot
    end
end
assert(cacheLog[1] == 2 and cacheLog[2] == 2 and cacheLog[3] == nil and cacheLog[4] == 7 and cacheLog[5] == 7)
class CachePt
    func init()
        self.n = 0
    end
    func bump()
        self.n = self.n + 1
        return self.n
    end
end
var cachePt = CachePt()
var cacheSum = 0
for cacheI = 1, 10 do
    cacheSum = cacheSum + cachePt.bump()
end
assert(cacheSum == 55 and cachePt.n == 10)

## An index read assigned to a local is written STRAIGHT into the local, with no temporary. The local can
## then be the object it reads (A == B), holding its last reference, or the key (A == C).
func walkList()
    var node = {v: 1, next: {v: 2, next: {v: 3, next: nil}}}
    var total = 0
    while node do
        total += node.v
        node = node.next       ## the only reference to the old node is the register being written
    end
    return total
end
assert(walkList() == 6)
func followKeys()
    var hops = [3, 1, 2]
    var k = 1
    k = hops[k]                ## the key register is the destination
    k = hops[k]
    return k
end
assert(followKeys() == 2)
var aliasArr = [[5, 6]]
aliasArr = aliasArr[1]         ## top level: the array held its last reference in the destination
assert(aliasArr[2] == 6)
var aliasStr = "abc"
aliasStr = aliasStr.len()
assert(aliasStr == 3)
