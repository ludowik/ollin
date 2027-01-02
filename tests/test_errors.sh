#!/bin/bash
# Checks that the compiler rejects illegal redeclarations and assignments
OLLIN=${OLLIN:-./build/ollin}
PASS=0
FAIL=0

# Same as check_error, but the code lives in a FILE: an import resolves against the importing
# file's directory, which /dev/stdin does not have.
check_error_file() {
    local desc="$1"
    local file="$2"
    local expected="$3"
    local actual
    actual=$($OLLIN "$file" 2>&1)
    if echo "$actual" | grep -qF "$expected"; then
        echo "OK  $desc"
        PASS=$((PASS+1))
    else
        echo "FAIL $desc"
        echo "     expected: $expected"
        echo "     got:      $actual"
        FAIL=$((FAIL+1))
    fi
}

check_error() {
    local desc="$1"
    local code="$2"
    local expected="$3"
    local actual
    actual=$(echo "$code" | $OLLIN /dev/stdin 2>&1)
    if echo "$actual" | grep -qF "$expected"; then
        echo "OK  $desc"
        PASS=$((PASS+1))
    else
        echo "FAIL $desc"
        echo "     expected: $expected"
        echo "     got:      $actual"
        FAIL=$((FAIL+1))
    fi
}

check_error "local redeclaration" \
    'var x = 1
var x = 2' \
    "local variable 'x' already declared in this scope"

check_error "local redeclaration inside function" \
    'func f()
    var y = 1
    var y = 2
end' \
    "local variable 'y' already declared in this scope"

check_error "an if that gives a value has an else" \
    'var x = if true then 1' \
    "an 'if' that gives a value needs an 'else', not end of file"

check_error "an if that gives a value takes no end" \
    'var x = if true then 1 end' \
    "an 'if' that gives a value needs an 'else', not 'end'"

check_error "an if that gives a value is no operand" \
    'var x = 1 + if true then 1 else 2' \
    "an 'if' that gives a value must be in parentheses inside a larger expression"

# A number is refused wherever a yes or a no is asked, whatever its value.
while IFS='|' read -r where code; do
    check_error "a number is not a condition: $where" "$code" \
        "a number is not a condition: compare it, as in n <> 0 or n <> nil"
done <<'EOF'
if|var n = 1 if n then print(1) end
elseif|var n = 0.5 if false then print(1) elseif n then print(1) end
while|var n = 0 while n do break end
an if that gives a value|var n = 0 var x = if n then 1 else 2
not|var n = 3 print(not n)
the right side of and|var n = 1 if true and n then print(1) end
or|var n = 1 if n or true then print(1) end
assert|assert(#[1])
__lt|class A func __lt(o) return 1 end end if A() < A() then print(1) end
__eq behind <>|class A func __eq(o) return 1 end end print(A() <> A())
__eq behind <>, the value of a call|class A func n() return 1 end func __eq(o) return self.n() end end print(A() <> A())
a chain of comparisons|class A func __lt(o) return 1 end end print(A() < A() < A())
filter|print([1, 2].filter(func(x) return x end))
sort|print([1, 2].sort(func(a, b) return a - b end))
EOF

check_error "param redeclaration via var" \
    'func f(a)
    var a = 1
end' \
    "local variable 'a' already declared in this scope"

check_error "a var used above its declaration (top level)" \
    'print(z)
var z = 1' \
    "undeclared variable 'z'"

check_error "a var used above its declaration (inside a function)" \
    'func f()
    print(w)
    var w = 1
end' \
    "undeclared variable 'w'"

# A function of the top level can be named above its declaration, but the program must have reached it by then; a
# misspelt name, or a function local to another, stays a compile error.
check_error "a function used as a value before its declaration has run" \
    'var f = later
func later() end' \
    "undefined: later"
check_error "a misspelt function used as a value" \
    'func f() return latter end
func later() end' \
    "undeclared variable 'latter'"
check_error "a function local to another used as a value elsewhere" \
    'func f() return inner end
func g()
    func inner() end
end' \
    "undeclared variable 'inner'"
check_error "assigning to a function declared below" \
    'func f() later = 3 end
func later() end' \
    "undeclared variable 'later'"

check_error "global redeclaration" \
    'global g = 1
global g = 2' \
    "global variable 'g' already declared"

check_error "global redeclaration across functions" \
    'global h = 1
func f()
    global h = 2
end' \
    "global variable 'h' already declared"

check_error "const sans init" \
    'const x' \
    "must be initialized"

check_error "const reassignment direct" \
    'const x = 1
x = 2' \
    "cannot assign to const 'x'"

check_error "const compound assignment" \
    'const x = 10
x += 1' \
    "cannot assign to const 'x'"

check_error "const reassignment inside function" \
    'const k = 42
func f()
    k = 0
end' \
    "cannot assign to const 'k'"

# The source line is attached in ONE place, and the mark is the exception TYPE. It used to be
# recognised by sniffing the message for ":<digits>:", which a time with seconds matches — the
# error then lost its line, at the moment it was needed most.
check_error "a message that looks like a location keeps its line" \
    'assert(false, "meeting at 12:30:45")' \
    "/dev/stdin:1: meeting at 12:30:45"
check_error "a message with a ratio keeps its line" \
    'assert(false, "ratio 3:4:5 refused")' \
    "/dev/stdin:1: ratio 3:4:5 refused"

check_error "the condition of an elseif has its own line" \
    'var t = nil
if t then
    print(1)
elseif t.x then
    print(2)
end' \
    "/dev/stdin:4: cannot index nil"

# A return ENDS its block, as in Lua: code written after one is dead, and its author meant it to
# run. Refused rather than silently dropped.
check_error "a statement after a return" \
    'func f()
    return 1
    var x = 2
end
print(f())' \
    "after 'return': a return ends its block"

# A line opening with a token that can only CONTINUE an expression is LINKED to the expression
# above and never begins a statement. The only case that contradicts the rule — nothing to
# continue — is refused, whichever token it is.
check_error "a statement beginning with a binary operator" \
    '* 2' \
    "a statement cannot begin with '*'"
check_error "a statement beginning with a field access" \
    'var a = 1
.field' \
    "a statement cannot begin with '.'"
check_error "a statement beginning with an assignment operator" \
    '/= 2' \
    "a statement cannot begin with '/='"
check_error "a statement beginning with a parenthesis" \
    'var f = func(n)
    return n
end
var a = 1
(f)(7)' \
    "a statement cannot begin with '('"
check_error "a statement beginning with a bracket" \
    'var a = 1
[9]' \
    "a statement cannot begin with '['"

# static is refused on init and on the meta-methods: a constructor and an operator always
# receive the object (documented under `method` in grammar.ebnf).
check_error "static init" \
    'class C
    static func init()
    end
end' \
    "'init' cannot be static"
check_error "a static meta-method" \
    'class D
    static func __add(a, b)
        return 1
    end
end' \
    "cannot be static"

# Two DIFFERENT modules under one alias in one scope is a genuine contradiction, and the message
# names both files instead of talking about a local variable.
check_error_file "two modules under one alias" tests/alias_clash_test.ol \
    "is already imported under that name in this scope"

# Every target of a multiple assignment must be an lvalue, the same rule as a single assignment.
check_error "a call as a multiple-assignment target" \
    'var x = 0
func f()
    return 1
end
f(), x = 1, 2' \
    "invalid assignment target"
check_error "an expression as a multiple-assignment target" \
    'var x = 0
var y = 0
x + 1, y = 1, 2' \
    "invalid assignment target"

# The comma between two items of a literal is mandatory (grammar.ebnf): newlines are not tokens,
# so without it "[1 2 3]" quietly read as three elements. One before the closing bracket is fine.
check_error "an array without a comma"    'var a = [1 2 3]'      "expected ',' between array elements"
check_error "a map without a comma"       'var m = {a: 1 b: 2}'  "expected ',' between map entries"

# A const stays a const through a multi-return destructuring: the early return of that path
# skipped the registration, and the write below went through in silence.
check_error "const through a multi-return destructuring" \
    'func f() return 1, 2 end
const a, b = f()
a = 99' \
    "cannot assign to const 'a'"

# A keyword spells a NAME as a map key or a field, but true/false/nil are left out: they carry
# a value, so ["true"] must be written out rather than turned into a string in silence.
check_error "true as a map-literal key"   'var m = {true: 1}'   "expected string, identifier, or [expr] key in map literal"
check_error "nil as a map-literal key"    'var m = {nil: 1}'    "expected string, identifier, or [expr] key in map literal"
check_error "a keyword as a variable name" 'var end = 1'        "unexpected token 'end'"
check_error "a field with no name"        'var m = {}
print(m.)'                                                      "expected a field name"

# Malformed numeric literals.
check_error "an octal literal with an invalid digit"      'print(0o18)'   "invalid octal literal"
check_error "octal 9"                    'print(0o9)'    "invalid octal literal"
check_error "a hex literal with an invalid letter"        'print(0xFFg)'  "invalid hexadecimal literal"
check_error "a hex literal with a dot stuck to it"            'print(0x1.5)'  "invalid hexadecimal literal"
check_error "hex underscore en tete"     'print(0x_FF)'  "invalid hexadecimal literal"
check_error "hex underscore final"       'print(0xFF_)'  "invalid hexadecimal literal"
check_error "hex underscore double"      'print(0xF__F)' "invalid hexadecimal literal"
check_error "a hex literal with no digit"           'print(0x)'     "invalid hexadecimal literal"
check_error "binary literal with an invalid digit"   'print(0b2)'    "invalid binary literal"
check_error "a binary literal with no digit"       'print(0b)'     "invalid binary literal"
check_error "a binary literal ending in an underscore"   'print(0b1_)'   "invalid binary literal"
check_error "** removed, exponentiation being ^" 'print(2 ** 3)' "use '^' for exponentiation"
check_error "a decimal literal with letters stuck to it"        'print(42abc)'  "invalid number literal"
check_error "decimal underscore final"   'print(1_)'     "invalid number literal"
check_error "decimal underscore double"  'print(1__0)'   "invalid number literal"
check_error "decimal double point"       'print(1.2.3)'  "invalid number literal"
check_error "an exponent with no digit"      'print(1e)'     "invalid number literal"
check_error "a signed exponent with no digit" 'print(1e+)'   "invalid number literal"
check_error "an underscore before the exponent"  'print(1_e5)'   "invalid number literal"
check_error "a double exponent"            'print(1e5e6)'  "invalid number literal"
check_error "an exponent followed by a dot"        'print(1e5.0)'  "invalid number literal"
check_error "a hex literal out of range"           'print(0xFFFFFFFFFFFFFFFFF)'      "out of range"
check_error "a decimal literal out of range"       'print(99999999999999999999999)' "out of range"

# string.find takes two strings and an optional number, and says so rather than searching for
# something it had to invent.
check_error "string.find with a non-string subject"  'print(string.find(42, "a"))'      "string.find: expected string"
check_error "string.find with a non-string needle"   'print(string.find("abc", 42))'    "string.find: expected string"
check_error "string.find with a non-number start"    'print(string.find("abc", "a", "x"))' "string.find: argument 3 expected number"
check_error "string.find with one argument"          'print(string.find("abc"))'        "string.find: missing argument"

# string.split refuses an empty separator instead of inventing an answer, and says which
# argument is of the wrong type.
check_error "string.split with an empty separator"   'print(string.split("a,b", ""))'   "string.split: the separator must not be empty"
check_error "string.split with a non-string subject" 'print(string.split(42, ","))'      "string.split: expected string"
check_error "string.split with a non-string separator" 'print(string.split("a", 42))'    "string.split: expected string"
check_error "string.split with a non-number max"     'print(string.split("a", ",", "x"))' "string.split: argument 3 expected number"
check_error "string.split with one argument"         'print(string.split("a"))'          "string.split: missing argument"

# map.copy takes a map or an instance: a class is neither a map to copy nor an object, and a number is no map.
check_error "map.copy of a class" 'class C
end
print(map.copy(C))' "map.copy: a class cannot be copied"
check_error "map.clear of a module"    'print(map.clear(math))'    "map.clear: a module or a class cannot be cleared"
check_error "map.clear of a class"     'class C
end
print(map.clear(C))'    "map.clear: a module or a class cannot be cleared"
check_error "map.clear of an enum"     'enum E
    A
end
print(E.clear())'    "cannot modify an enum"
check_error "map.clear of a number"    'print(map.clear(5))'    "map.clear: expected (map)"
check_error "map.copy of a number" 'print(map.copy(5))' "map.copy: expected (map)"

# array.repeat takes a whole count, and refuses a result longer than an array can be.
check_error "array.repeat with a fraction"       'print([1].repeat(1.5))'        "array.repeat: the count must be a whole number"
check_error "array.repeat with a non-number"     'print([1].repeat("a"))'        "array.repeat: argument 2 expected number"
check_error "array.repeat with no count"         'print([1].repeat())'           "array.repeat: missing argument"
check_error "array.repeat past the ceiling"      'print([1, 2].repeat(16777216))' "array.repeat: result longer than 16777216 elements"

# array.concat takes arrays only: a nil or a number is a mistake, and it is named.
check_error "array.concat with a nil"            'print([1].concat(nil))'          "array.concat: argument 2 expected array, got nil"
check_error "array.concat with a number last"    'print([1].concat([2], 3))'       "array.concat: argument 3 expected array, got int"
check_error "array.concat with no array"         'print(array.concat(5))'          "array.concat: expected (array, array...)"

# array.overwrite writes inside the array, from inside the source: nothing grows and nothing is cut short.
check_error "array.overwrite past the end"       'print([1, 2].overwrite(2, [7, 8]))'       "array.overwrite: 2 elements from index 2 go past the end (2)"
check_error "array.overwrite at index 0"         'print([1, 2].overwrite(0, [7]))'          "array.overwrite: the index must be a whole number from 1 to 3"
check_error "array.overwrite from past the source" 'print([1, 2].overwrite(1, [7], 3))'     "array.overwrite: the start must be a whole number from 1 to 2"
check_error "array.overwrite with too many"      'print([1, 2].overwrite(1, [7], 1, 2))'    "array.overwrite: the count must be a whole number from 0 to 1"
check_error "array.overwrite with a number"      'print([1, 2].overwrite(1, 7))'            "array.overwrite: argument 3 expected array, got int"

# array.shuffle works on an array, and names itself when given anything else.
check_error "array.shuffle on a number"          'print(array.shuffle(5))'         "array.shuffle: expected (array[, random])"
check_error "array.shuffle with a number as generator" 'print([1, 2].shuffle(5))'   "array.shuffle: expected a Random, got int"
check_error "array.shuffle with a map as generator"    'print([1, 2].shuffle({}))'  "array.shuffle: expected a Random, got map"

# Random takes an integer seed, and its draws are checked as math's are.
check_error "Random with a text seed"            'var r = Random("x")'              "Random: argument 1 expected number, got string"
check_error "Random with a seed out of range"    'var r = Random(1e30)'             "Random: integer argument out of range"
check_error "Random.seed without a seed"         'Random(1).seed()'                 "Random.seed: missing argument"
check_error "Random.randInt without argument"    'print(Random(1).randInt())'       "Random.randInt: at least one argument required"
check_error "Random.randInt with a bad range"    'print(Random(1).randInt(5, 1))'   "Random.randInt: lo must be <= hi"
check_error "Random.rand with a text bound"      'print(Random(1).rand("x"))'       "Random.rand: argument 1 expected number, got string"

# array.join takes a string separator, and says so instead of converting one silently.
check_error "array.join with a non-string separator" 'print([1, 2].join(42))' "array.join: the separator must be a string"

# string.number gives nil for a text that is not a number, but a non-STRING is a mistake of the
# script and says so.
check_error "string.number with a non-string"  'print(string.number(42))'  "string.number: expected string"
check_error "string.number with no argument"   'print(string.number())'    "string.number: missing argument"

# string.code answers nil for a character that is not there, but a non-STRING text or a non-number
# index is a mistake of the caller, not data.
check_error "string.code with a non-string"    'print(string.code(65))'     "string.code: expected string"
check_error "string.code with no argument"     'print(string.code())'       "string.code: missing argument"
check_error "string.code with a text index"    'print(string.code("a","1"))' "string.code: argument 2 expected number"

# string.fromCode builds a text from codepoints, so anything that is not one is a mistake of the
# caller: nothing is built, and the refusal names the argument at fault.
check_error "fromCode with no argument"        'print(string.fromCode())'       "string.fromCode: missing argument"
check_error "fromCode with a fractional code"  'print(string.fromCode(65.7))'   "must be a whole number (argument 1)"
check_error "fromCode with a negative code"    'print(string.fromCode(-1))'     "out of range 0..1114111 (argument 1)"
check_error "fromCode past the last codepoint" 'print(string.fromCode(1114112))' "out of range 0..1114111 (argument 1)"
check_error "fromCode with a surrogate"        'print(string.fromCode(0xD800))' "is a surrogate, not a character (argument 1)"
check_error "fromCode with a non-number"       'print(string.fromCode(72, "a"))' "string.fromCode: argument 2 expected number"

# string.repeat builds one allocation, so the size is checked BEFORE it is asked for: an
# allocation that fails gives no usable message, and on WASM it takes the program down.
check_error "repeat with a fractional count"   'print(string.repeat("x", 3.7))'  "the count must be a whole number"
check_error "repeat past the size ceiling"     'print(string.repeat("x", 2000000))' "result longer than 1048576 bytes"
check_error "repeat with a huge count"         'print(string.repeat("x", 1e12))' "result longer than 1048576 bytes"
check_error "repeat with a non-string"         'print(string.repeat(1, 2))'      "string.repeat: expected string"
check_error "repeat with a text count"         'print(string.repeat("x", "2"))'  "string.repeat: argument 2 expected number"

# string.replace refuses an empty needle, as split does, and names the wrong argument.
check_error "string.replace with an empty needle"   'print(string.replace("a-b", "", "x"))'      "string.replace: the needle must not be empty"
check_error "string.replace with a non-string subject" 'print(string.replace(42, "a", "b"))'     "string.replace: expected string"
check_error "string.replace with a non-string replacement" 'print(string.replace("a", "b", 42))' "string.replace: expected string"
check_error "string.replace with a non-number max"  'print(string.replace("a", "b", "c", "x"))'  "string.replace: argument 4 expected number"
check_error "string.replace with two arguments"     'print(string.replace("a", "b"))'            "string.replace: missing argument"

# startsWith and endsWith take two strings, and name themselves when they do not get them.
check_error "string.startsWith with a non-string subject" 'print(string.startsWith(42, "a"))' "string.startsWith: expected string"
check_error "string.endsWith with a non-string suffix"    'print(string.endsWith("a", 42))'   "string.endsWith: expected string"
check_error "string.endsWith with one argument"           'print(string.endsWith("a"))'       "string.endsWith: missing argument"

# Optional call: a non-nil, non-callable value is an error (only nil is ignored).
check_error "an optional call on an integer" \
    'var x = 42
print(x?())' \
    "call on non-function value"
check_error "an optional method on a data field" \
    'class A
    func init() self.x = 7 end
end
var a = A()
print(a.x?())' \
    "method call on non-function value"

# The loop variable is local to the loop, and does not leak afterwards.
check_error "a numeric for variable is not visible afterwards" \
    'for i = 1, 3 do end
print(i)' \
    "undeclared variable 'i'"
check_error "an iterator for variable is not visible afterwards" \
    'for k, v in {a: 1} do end
print(k)' \
    "undeclared variable 'k'"

# ── enum ─────────────────────────────────────────────────────────────────────
check_error "enum element declared twice" \
    'enum E A, B, A end' \
    "element 'A' declared twice"

check_error "enum write refused at compile time" \
    'enum E A, B end
E.A = 5' \
    "cannot modify enum 'E' element 'A'"

check_error "enum write through computed key" \
    'enum E A, B end
var k = "A"
E[k] = 5' \
    "cannot modify enum 'E'"

check_error "enum write in multi-assignment" \
    'enum E A, B end
var x = 0
E.A, x = 1, 2' \
    "cannot modify enum 'E' element 'A'"

check_error "enum write before its declaration" \
    'func f()
    E.A = 1
end
enum E A, B end
f()' \
    "cannot modify enum 'E' element 'A'"

check_error "enum write through alias (runtime guard)" \
    'enum E A, B end
var m = E
m.A = 5' \
    "cannot modify an enum"

check_error "enum delete refused" \
    'enum E A, B end
var m = E
m.A = nil' \
    "cannot modify an enum"


# ── ref ──────────────────────────────────────────────────────────────────────
check_error "ref on undeclared variable" \
    'var r = ref unknown_name' \
    "undeclared variable 'unknown_name'"

check_error "ref on a literal" \
    'var r = ref 42' \
    "ref expects a variable name"

check_error "ref with index" \
    'var t = [1, 2]
var r = ref t[1]' \
    "path of fields"


# ── module ui ────────────────────────────────────────────────────────────────
check_error "ui.checkbox without a reference" \
    'global g = true
ui.checkbox("Grille", g)' \
    "must be a reference"

check_error "ui.button without a function" \
    'ui.button("Replay", 42)' \
    "must be a function"

check_error "ui.button label not a string" \
    'func f() end
ui.button(42, f)' \
    "label must be a string"

check_error "ui.menu label not a string" \
    'var m = ui.menu(42)' \
    "label must be a string"

check_error "menu.list without a reference" \
    'global v = nil
ui.menu("Palette").list("Colour", ["red"], v)' \
    "reference"

check_error "ui.textField without a reference" \
    'global v = ""
ui.textField("Name", v)' \
    "must be a reference"

check_error "ui.textField without a variable" \
    'ui.textField("Name")' \
    "expected label, ref variable"

check_error "ui.textField label not a string" \
    'var v = ""
ui.textField(42, ref v)' \
    "label must be a string"

check_error "ui.textField with a bad extra argument" \
    'var v = ""
ui.textField("Name", ref v, [1])' \
    "extra argument must be a number"

check_error "ui.textField with a maximum length of zero" \
    'var v = ""
ui.textField("Name", ref v, 0)' \
    "maximum length must be a positive integer"

check_error "ui.textField with a fractional maximum length" \
    'var v = ""
ui.textField("Name", ref v, 2.5)' \
    "maximum length must be a positive integer"

check_error "ui.textField on a variable that is not a string" \
    'var v = 7
ui.textField("Name", ref v)' \
    "the variable must hold a string"

check_error "field.edit on an element that is not a text field" \
    'ui.button("Go", func() end).edit()' \
    "field.edit: this ui element is not a text field"

check_error "menu.textField without a reference" \
    'global v = ""
ui.menu("Profile").textField("City", v)' \
    "must be a reference"

check_error "webcam.open without a browser" \
    'webcam.open()' \
    "webcam: only available in the playground (WASM)"

check_error "ui.slider without a reference" \
    'global v = 1
ui.slider("Size", v, 1, 10)' \
    "must be a reference"

check_error "ui.slider with min >= max" \
    'global v = 1
ui.slider("Size", ref v, 10, 1)' \
    "min must be smaller than max"

check_error "ui.slider bounds not numbers" \
    'global v = 1
ui.slider("Size", ref v, "a", 10)' \
    "must be numbers"


check_error "https with an unencrypted address" \
    'https.get("http://example.org", func(r) end)' \
    "only https:// addresses are accepted"

check_error "https without a callback" \
    'https.get("https://example.org")' \
    "expected (url [, options], callback)"

check_error "https with an unknown option" \
    'https.get("https://example.org", {retries: 3}, func(r) end)' \
    "unknown option 'retries'"

check_error "json.parse of a broken text" \
    'json.parse("[1, 2")' \
    "expected ',' or ']' at position 6"

check_error "json.stringify of a function" \
    'json.stringify(func() return 1 end)' \
    "cannot write a function"

check_error "file.read of a missing file, with its line" \
    'var rom = 1
file.read("no_such_rom.bin")' \
    "no_such_rom.bin' not found"

check_error "a number for an option" \
'var o = {x: 0}
tween.to(o, {x: 1}, 1).repeat(2, 1)' \
"tween.repeat: argument 3 expected true or false, got int"
check_error "tween.to with zero duration" \
    'global o = {x: 0}
tween.to(o, {x: 1}, 0)' \
    "duration must be > 0"

check_error "tween.to with unknown curve" \
    'global o = {x: 0}
tween.to(o, {x: 1}, 1, "bounce_not_a_curve")' \
    "unknown curve"

check_error "tween.to on a missing field" \
    'global o = {x: 0}
tween.to(o, {y: 1}, 1)' \
    "missing from"

check_error "tween.to on a non-interpolable value" \
    'global o = {x: "a"}
tween.to(o, {x: 1}, 1)' \
    "cannot be interpolated"

check_error "tween.value without a reference" \
    'global v = 1
tween.value(v, 10, 1)' \
    "must be a reference"

check_error "tween.repeat with zero occurrences" \
    'global o = {x: 0}
tween.to(o, {x: 1}, 1).repeat(0)' \
    "integer >= 1"

check_error "tween.repeat with a fractional count" \
    'global o = {x: 0}
tween.to(o, {x: 1}, 1).repeat(2.5)' \
    "integer >= 1"

check_error "tween.repeat with a non-numeric count" \
    'global o = {x: 0}
tween.to(o, {x: 1}, 1).repeat("two")' \
    "a number or nil"

check_error "ui.list without a reference" \
    'global v = nil
ui.list("Colour", ["a", "b"], v)' \
    "must be a reference"

check_error "ui.list with a bad source" \
    'global v = nil
ui.list("Colour", 3, ref v)' \
    "must be an array, a map or an enum"

check_error "ui.list with an empty source" \
    'global v = nil
ui.list("Colour", [], ref v)' \
    "list is empty"

# Booleans: a sealed type. The sealing rests on a single point of passage (VM::as_double):
# arithmetic and the ordering comparisons refuse a boolean as they refuse nil.

check_error "arithmetic on a boolean" \
    'print(true + 1)' \
    "expected number, got boolean"

check_error "boolean on the right of an addition" \
    'print(1 + true)' \
    "expected number, got boolean"

check_error "negating a boolean" \
    'print(-true)' \
    "expected number, got boolean"

check_error "ordering two booleans" \
    'print(true < false)' \
    "expected number, got boolean"

check_error "comparing a boolean with a number by order" \
    'print(true >= 1)' \
    "expected number, got boolean"

check_error "compound assignment on a boolean" \
    'var b = true
b *= 2' \
    "expected number, got boolean"

# ── tween.sequence ─────────────────────────────────────────────────────────────
# An unknown key is REFUSED, with the list of the accepted ones: without that refusal a
# mistaken `duration` or `easing` would be silently ignored and the step would start with no
# duration. That is the mistake one hunts for longest.

check_error "tween.sequence with an unknown step key" \
    'global o = {x: 0}
tween.sequence(o, [{to: {x: 1}, duration: 1}])' \
    "unknown key 'duration'"

check_error "tween.sequence with an empty list" \
    'global o = {x: 0}
tween.sequence(o, [])' \
    "sequence is empty"

check_error "tween.sequence with a step that is not a map" \
    'global o = {x: 0}
tween.sequence(o, [3])' \
    "must be a map"

check_error "tween.sequence with a missing delay" \
    'global o = {x: 0}
tween.sequence(o, [{to: {x: 1}}])' \
    "missing or <= 0"

check_error "tween.sequence with a negative delay" \
    'global o = {x: 0}
tween.sequence(o, [{to: {x: 1}, delay: -1}])' \
    "missing or <= 0"

check_error "tween.sequence with a non-numeric delay" \
    'global o = {x: 0}
tween.sequence(o, [{to: {x: 1}, delay: "fast"}])' \
    "must be a number of seconds"

check_error "tween.sequence with an absent field" \
    'global o = {x: 0}
tween.sequence(o, [{to: {absent: 1}, delay: 1}])' \
    "is missing from the object"

check_error "tween.sequence with a list that is not an array" \
    'global o = {x: 0}
tween.sequence(o, {to: {x: 1}})' \
    "array of steps"

check_error "tween.sequence with a curve after the list" \
    'global o = {x: 0}
tween.sequence(o, [{to: {x: 1}, delay: 1}], "easeInOutQuad")' \
    "curve is declared per step"

check_error "tween.sequence with two end callbacks" \
    'global o = {x: 0}
tween.sequence(o, [{to: {x: 1}, delay: 1}], func() end, func() end)' \
    "only one completion callback"

check_error "tween.sequence with an unknown curve" \
    'global o = {x: 0}
tween.sequence(o, [{to: {x: 1}, delay: 1, curve: "no_such_curve"}])' \
    "unknown curve"

check_error "tween.sequence with a curve of the wrong type" \
    'var o = {x: 0}
tween.sequence(o, [{to: {x: 1}, delay: 1, curve: 5}])' \
    "expected a curve: a name or a function"

check_error "tween.to between instances sharing no numeric field" \
    'class TwP
    func init(n, s)
        self.n = n
        self.s = s
    end
end
var o = {p: TwP("x", "a")}
tween.to(o, {p: TwP(10, "b")}, 1)' \
    "no numeric field to animate"

check_error "tween.sequence with a tween as target" \
    'global o = {x: 0}
var inner = tween.sequence(o, [{to: {x: 1}, delay: 1}])
tween.sequence(o, [{to: inner, delay: 1}])' \
    "do not nest"

check_error "tween.to on a tween handle" \
    'global o = {x: 0}
var t = tween.to(o, {x: 1}, 1)
tween.to(t, {x: 1}, 1)' \
    "cannot be the animated object"

# ── modules audio / sound ────────────────────────────────────────────────────
check_error "audio.volume with a string" \
    'audio.volume("fort")' \
    "expected a number between 0 and 1"

check_error "sound.osc with an unknown waveform" \
    'sound.osc(440, "bruit")' \
    "unknown waveform"

check_error "sound.osc above the audible range" \
    'sound.osc(30000)' \
    "out of [0;20000]"

check_error "sound.osc with a negative frequency" \
    'sound.osc(-5)' \
    "out of [0;20000]"

check_error "sound.osc with a frequency that is neither a number nor a note" \
    'sound.osc({})' \
    "a number of hertz or a note name"

check_error "sound.osc with an unreadable note name" \
    'sound.osc("la")' \
    "unknown note"

check_error "sound.shape with a number" \
    'var o = sound.sine(440)
o.shape(3)' \
    "must be a name"

check_error "sound.volume with a string" \
    'var o = sound.sine(440)
o.volume("fort")' \
    "volume must be a number"

check_error "oscillator recycled while its handle is kept" \
    'var vieux = sound.sine(200)
for i = 1, 20 do
    sound.sine(300)
end
vieux.freq()' \
    "no longer exists"

check_error "sound.envelope with a negative time" \
    'sound.sine(440).envelope(-1, 0.1, 0.5, 0.1)' \
    "no value may be negative"

check_error "sound.envelope with a sustain above 1" \
    'sound.sine(440).envelope(0.1, 0.1, 5, 0.1)' \
    "sustain is a level"

check_error "sound.envelope with too few values" \
    'sound.sine(440).envelope(0.1, 0.1)' \
    "expected attack, decay, sustain, release"

check_error "sound.trigger with a zero duration" \
    'sound.sine(440).trigger(0)' \
    "duration must be > 0"

check_error "sound.tone without a frequency" \
    'sound.tone()' \
    "expected a frequency as first argument"

check_error "sound.tone without a duration" \
    'sound.tone(440)' \
    "duration must be a number of seconds"

check_error "sound.tone with too long a duration" \
    'sound.tone(440, 60)' \
    "duration exceeds 10 seconds"

check_error "sound.generate without a function" \
    'sound.generate(0.1, 42)' \
    "a function of time"

check_error "sound.rate out of range" \
    'sound.tone(440, 0.1).rate(0)' \
    "rate out of"

check_error "sound.loop with a number" \
    'sound.tone(440, 0.1).loop(3)' \
    "expected true, false, or no argument"

check_error "sound.stream without a rate" \
    'sound.stream()' \
    "expected the stream's sample rate"

check_error "sound.stream with a rate too low" \
    'sound.stream(100)' \
    "sample rate out of [8000;96000]"

check_error "Stream with a rate too high" \
    'Stream(200000)' \
    "sample rate out of [8000;96000]"

check_error "sound.stream with a NaN rate" \
    'sound.stream(math.sqrt(-1))' \
    "sample rate out of [8000;96000]"

check_error "sound.volume with a NaN" \
    'sound.stream(8000).volume(math.sqrt(-1))' \
    "volume must be a number"

check_error "stream write of something that is not an array" \
    'sound.stream(44100).write(5)' \
    "expected an array of samples"

check_error "stream write of a sample that is not a number" \
    'sound.stream(44100).write([0, "x"])' \
    "sample 2 is not a number"

check_error "a fifth stream while four are held" \
    'var a = [sound.stream(8000), sound.stream(8000), sound.stream(8000), sound.stream(8000)]
sound.stream(8000)' \
    "no stream available"

check_error "sound.sample without a time" \
    'sound.tone(440, 0.1).sample()' \
    "expected a time in seconds"

check_error "sound.note with a letter beyond G" \
    'sound.note("H4")' \
    "unknown note"

check_error "sound.note without an octave" \
    'sound.note("A")' \
    "has no octave"

check_error "sound.note with an octave out of range" \
    'sound.note("A12")' \
    "octave out of"

check_error "sound.note with a number" \
    'sound.note(440)' \
    "expected a note name"

check_error "assert with a non-string message" \
    'assert(false, 42)' \
    "the message must be a string"

check_error "assert with a non-string message, condition true" \
    'assert(true, 42)' \
    "the message must be a string"

check_error "break inside a switch outside any loop" \
    'switch 1
case 1
break
end' \
    "break outside loop"

check_error "continue inside a switch outside any loop" \
    'switch 1
case 1
continue
end' \
    "continue outside loop"

check_error "break inside a lambda declared in a loop" \
    'for i = 1, 2 do
var f = func()
break
end
end' \
    "break outside loop"

check_error "continue inside a lambda declared in a loop" \
    'for i = 1, 2 do
var f = func()
continue
end
end' \
    "continue outside loop"

check_error "date.now with a non-number instant" \
    'var d = date.now("today")' \
    "date.now: argument 1 expected number"

check_error "date.utc with a non-number instant" \
    'var d = date.utc([])' \
    "date.utc: argument 1 expected number"

check_error "date.parse with a non-text" \
    'var d = date.parse(20261101)' \
    "date.parse: expected string"

check_error "date.parse with no argument" \
    'var d = date.parse()' \
    "date.parse: missing argument"

check_error "date.utc with an instant out of range" \
    'var d = date.utc(1e300)' \
    "date.utc: the instant is out of range"

check_error "date.now with an instant out of range" \
    'var d = date.now(-1e300)' \
    "date.now: the instant is out of range"

check_error "date.monthLength with a month out of range" \
    'var d = date.monthLength(2026, 13)' \
    "date.monthLength: the month must be a whole number from 1 to 12"

check_error "date.monthLength with a month that is not whole" \
    'var d = date.monthLength(2026, 1.5)' \
    "date.monthLength: the month must be a whole number from 1 to 12"

check_error "date.monthLength with a year that is not whole" \
    'var d = date.monthLength(2026.5, 2)' \
    "date.monthLength: the year must be a whole number from -1000000000 to 1000000000"

check_error "date.monthLength with a text" \
    'var d = date.monthLength("2026", 2)' \
    "date.monthLength: argument 1 expected number"

check_error "date.monthLength with a year out of range" \
    'var d = date.monthLength(1e300, 2)' \
    "date.monthLength: the year must be a whole number from -1000000000 to 1000000000"

check_error "date.weekdayName with a day out of range" \
    'var d = date.weekdayName(8)' \
    "date.weekdayName: the day must be a whole number from 1 to 7"

check_error "date.weekdayName with a day that is not whole" \
    'var d = date.weekdayName(1.5)' \
    "date.weekdayName: the day must be a whole number from 1 to 7"

check_error "date.weekdayName with a text for a day" \
    'var d = date.weekdayName("1")' \
    "date.weekdayName: argument 1 expected number"

check_error "date.weekdayName with an unknown language" \
    'var d = date.weekdayName(1, "de")' \
    "date.weekdayName: unknown mode 'de' (expected \"en\" or \"fr\")"

check_error "date.weekdayName with an unknown form" \
    'var d = date.weekdayName(1, "en", "tiny")' \
    "date.weekdayName: unknown mode 'tiny' (expected \"long\" or \"short\")"

check_error "date.weekdayName with a language that is no text" \
    'var d = date.weekdayName(1, 2)' \
    "date.weekdayName: expected \"en\" or \"fr\""

check_error "date.monthName with a month out of range" \
    'var d = date.monthName(13)' \
    "date.monthName: the month must be a whole number from 1 to 12"

check_error "date.monthName with a month that is not whole" \
    'var d = date.monthName(1.5)' \
    "date.monthName: the month must be a whole number from 1 to 12"

check_error "date.monthName with a text for a month" \
    'var d = date.monthName("1")' \
    "date.monthName: argument 1 expected number"

check_error "date.monthName with an unknown language" \
    'var d = date.monthName(1, "de")' \
    "date.monthName: unknown mode 'de' (expected \"en\" or \"fr\")"

check_error "date.monthName with an unknown form" \
    'var d = date.monthName(1, "en", "tiny")' \
    "date.monthName: unknown mode 'tiny' (expected \"long\" or \"short\")"

check_error "data.get with a non-string key" \
    'data.get(1)' \
    "data.get: expected a string key"

check_error "data.set without a value" \
    'data.set("k")' \
    "data.set: expected a string key and a value"

check_error "data.set with a non-string key" \
    'data.set(1, 2)' \
    "data.set: expected a string key and a value"

check_error "data.set with a value that cannot be kept" \
    'data.set("k", func() end)' \
    "data: value must be a number, string, boolean, array or map"

check_error "data.set with a function inside an array" \
    'data.set("k", [1, func() end])' \
    "data.set: cannot write a function"

check_error "data.set with a map that has a key that is not a string" \
    'data.set("k", {[1]: 2})' \
    "data.set: a map key must be a string, got int"

check_error "data.set with a value that contains itself" \
    'var a = []
a.push(a)
data.set("k", a)' \
    "data.set: nested too deeply (or the value contains itself)"

check_error "data.has with a non-string key" \
    'data.has(nil)' \
    "data.has: expected a string key"

check_error "data.delete with a non-string key" \
    'data.delete(1)' \
    "data.delete: expected a string key"

check_error "Color with a component that is not a number" \
    'var c = Color("red", 0, 0)' \
    "Color: expected a number or a Color"

check_error "Color without argument" \
    'var c = Color()' \
    "Color: expected 1 to 4 numbers (or a Color)"

check_error "Color.gray without argument" \
    'var c = Color.gray()' \
    "Color.gray: expected a value"

check_error "Color.gray with a non-number" \
    'var c = Color.gray("x")' \
    "Color.gray must be a number"

check_error "Color method on an instance that lost a field" \
    'var c = Color(1, 0, 0)
c.r = nil
var d = c.pastel()' \
    "Color: missing field 'r'"

check_error "format with a character the allowlist does not know" \
    'var v = 1
print("{v:5$d}")' \
    "format: invalid character in spec"

check_error "format %d of a string" \
    'print("{"x":d}")' \
    "format: '%d' expects a number"

check_error "format %c of a string" \
    'print("{"x":c}")' \
    "format: '%c' expects a number"

check_error "format with a width past what C can render" \
    'print("{(1):99999999999d}")' \
    "format: invalid spec"

check_error "printf with an index below 1" \
    'printf("{0}", 1)' \
    "printf: index is 1-based, must be >= 1 (got 0)"

check_error "printf with an index that is not an integer" \
    'printf("{99999999999}", 1)' \
    "printf: invalid index '{99999999999}'"

check_error "printf with a first argument that is not a string" \
    'printf(42)' \
    "printf: first arg must be string"

check_error "tween.to with a non-string key in the target map" \
    'var o = {x: 0}
var t = {}
t[1] = 5
tween.to(o, t, 1)' \
    "tween.to: keys must be field names"

check_error "tween.to with a curve argument of the wrong type" \
    'var o = {x: 0}
tween.to(o, {x: 1}, 1, 5)' \
    "tween.to: argument 4 expected: curve name, function, or nil"

check_error "tween.to with two completion callbacks" \
    'var o = {x: 0}
tween.to(o, {x: 1}, 1, func(t) return t end, func() end, func() end)' \
    "tween.to: too many function arguments"

check_error "tween.to with a tween as target" \
    'var o = {x: 0}
var h = tween.to(o, {x: 1}, 1)
tween.to(o, h, 1)' \
    "a tween cannot be a target"

check_error "tween.to with too few arguments" \
    'tween.to({x: 0}, {x: 1})' \
    "tween.to: expected object, {field: target}, duration"

check_error "tween.to on something that is not an object" \
    'tween.to(5, {x: 1}, 1)' \
    "tween.to: first argument must be an object"

check_error "tween.to with a target that is not a map" \
    'tween.to({x: 0}, 5, 1)' \
    "tween.to: second argument must be a map {field: target}"

check_error "tween.to with an empty target map" \
    'tween.to({x: 0}, {}, 1)' \
    "tween.to: no target value"

check_error "tween.value with too few arguments" \
    'tween.value(1, 2)' \
    "tween.value: expected ref variable, target, duration"

check_error "tween.value with a value that is not a reference" \
    'tween.value(5, 10, 1)' \
    "first argument must be a reference"

check_error "tween.value on a string" \
    'var s = "a"
tween.value(ref s, 10, 1)' \
    "tween.value: value not interpolable (string"

check_error "tween.value between instances of different classes" \
    'var a = Color(0)
var b = {r: 1}
tween.value(ref a, b, 1)' \
    "both values must be instances of the same class"

check_error "tween.value between instances with no numeric field" \
    'class Name
    func init(n)
        self.n = n
    end
end
var a = Name("a")
var b = Name("b")
tween.value(ref a, b, 1)' \
    "no numeric field to animate"

check_error "tween.sequence with too few arguments" \
    'tween.sequence({x: 0})' \
    "tween.sequence: expected object, [steps]"

check_error "tween.sequence on something that is not an object" \
    'tween.sequence(5, [{delay: 1}])' \
    "tween.sequence: first argument must be an object"

check_error "tween.sequence with an argument that is not a callback" \
    'tween.sequence({x: 0}, [{delay: 1}], 5)' \
    "expected: completion callback, or nil"

check_error "tween.sequence with a non-string key in a step" \
    'var st = {}
st[1] = 2
tween.sequence({x: 0}, [st])' \
    "step 1: keys must be names"

check_error "tween.sequence with a target that is not an object" \
    'tween.sequence({x: 0}, [{delay: 1, to: {x: 1}, target: 5}])' \
    "\`target\` must be an object"

check_error "tween.sequence with a to that is not a map" \
    'tween.sequence({x: 0}, [{delay: 1, to: 5}])' \
    "\`to\` must be a non-empty map"

check_error "tween.sequence with a curve of the wrong type" \
    'tween.sequence({x: 0}, [{delay: 1, curve: 5}])' \
    "expected a curve: a name or a function"

check_error "tween.delay with a negative delay" \
    'var h = tween.to({x: 0}, {x: 1}, 1)
h.delay(-1)' \
    "tween.delay: delay must be >= 0"

check_error "a tween method on something that is not a tween" \
    'var cancel = tween.to({x: 0}, {x: 1}, 1).cancel
cancel({})' \
    "tween.cancel: expected a tween"

check_error "sound.sample without a time" \
    'var s = sound.tone(100, 0.01)
s.sample()' \
    "sound.sample: expected a time in seconds"

check_error "sound.rate with a non-number" \
    'var s = sound.tone(100, 0.01)
s.rate("fast")' \
    "sound.rate: rate must be a number"

check_error "sound.loop with a non-boolean" \
    'var s = sound.tone(100, 0.01)
s.loop(3)' \
    "sound.loop: expected true, false, or no argument"

check_error "a sound method on something that is not a sound" \
    'var duration = sound.tone(100, 0.01).duration
duration({})' \
    "sound.duration: expected a sound"

check_error "an oscillator method on something that is not an oscillator" \
    'var freq = sound.sine(100).freq
freq({})' \
    "sound.freq: expected an oscillator"

check_error "a sound used after its slot was taken back" \
    'var held = []
for i = 1, 40 do
    held.push(sound.tone(100, 0.01))
end
for h in held do
    h.duration()
end' \
    "this sound no longer exists"

check_error "math.min without argument" \
    'math.min()' \
    "math.min: at least one argument required"

check_error "math.max without argument" \
    'math.max()' \
    "math.max: at least one argument required"

check_error "math.min with a non-number among floats" \
    'math.min(1.5, "a")' \
    "math.min"

check_error "math.lerp with a missing argument" \
    'math.lerp(1, 2)' \
    "math.lerp"

check_error "math.hypot with a non-number" \
    'math.hypot(3, "a")' \
    "math.hypot"

check_error "math.approach without its time step" \
    'math.approach(0, 1, 6)' \
    "math.approach"

check_error "math.smoothStep with a non-number" \
    'math.smoothStep(0, 1, nil)' \
    "math.smoothStep"

check_error "math.randInt without argument" \
    'math.randInt()' \
    "math.randInt: at least one argument required"

check_error "math.randInt with a bound of zero" \
    'math.randInt(0)' \
    "math.randInt: argument must be > 0"

check_error "math.randInt with lo above hi" \
    'math.randInt(5, 1)' \
    "math.randInt: lo must be <= hi"

check_error "math.randInt with a bound past the integers" \
    'math.randInt(1e30)' \
    "math.randInt: integer argument out of range"

check_error "math.seed with a number past the integers" \
    'math.seed(1e30)' \
    "math.seed: integer argument out of range"

check_error "math.noiseSeed with a number past the integers" \
    'math.noiseSeed(1e30)' \
    "math.noiseSeed: integer argument out of range"

check_error "math.seed with a nil" \
    'math.seed(nil)' \
    "math.seed: argument 1 expected number, got nil"

check_error "math.noise without argument" \
    'math.noise()' \
    "math.noise: expects 1, 2 or 3 arguments"

check_error "math.noise with four arguments" \
    'math.noise(1, 2, 3, 4)' \
    "math.noise: expects 1, 2 or 3 arguments"

check_error "a for loop with a step of zero" \
    'for i = 1, 5, 0 do
end' \
    "step cannot be 0"

check_error "a range with a bound that is not a number" \
    'var r = [1;"a"]' \
    "range bound must be a number"

check_error "len without argument" \
    'print(len())' \
    "len() requires 1 argument"

check_error "extends something that is no class" \
    'global G = 5
class B extends G
end' \
    "a class can only extend a class, got int"

check_error "instanceOf without a class" \
    'class A
end
print(instanceOf(A(), 5))' \
    "instanceOf: the second argument must be a class, got int"

check_error "instanceOf with one argument" \
    'print(instanceOf({}))' \
    "instanceOf: expected (object, class)"

check_error "a recursion without end" \
    'func f(n)
    return f(n + 1) + 1
end
f(1)' \
    "stack overflow"

check_error "a string that is never closed" \
    'print("abc' \
    "unterminated string"

# check_error feeds the code through echo, which adds the newline that ends the string: here the file stops
# in the middle of it.
unterminated_eof=$(mktemp)
printf 'print("abc' > "$unterminated_eof"
check_error_file "a string that stops at the very end of the file" "$unterminated_eof" "unterminated string"
rm -f "$unterminated_eof"

check_error "a block comment that is never closed" \
    '### never closed
var a = 1' \
    "unterminated block comment"

check_error "an interpolation brace that is never closed" \
    'var x = 1
print("a {x")' \
    "unclosed brace in interpolation"

check_error "'..' written as an operator" \
    'var a = 1 .. 2' \
    "'..' is not valid syntax"

check_error "a semicolon ending a statement" \
    'var a = 1;' \
    "';' is not valid syntax"

check_error "an unexpected token inside an expression" \
    'var a = )' \
    "unexpected token ')'"

check_error "a class method written as func obj.field" \
    'class A
    func obj.f()
    end
end' \
    "a class method must be 'func name(...)'"

check_error "something other than func in a class body" \
    'class A
    var x = 1
end' \
    "expected 'func' inside class body"

check_error "a range that is not closed" \
    'var r = [1;3' \
    "expected ']' or '[' to close range"

check_error "super used as a value" \
    'class A
    func f()
    end
end
class B extends A
    func g()
        var x = super.f
    end
end' \
    "super: only method calls are supported"

check_error "super outside a method" \
    'func f()
    super.g()
end' \
    "'super' can only be used inside a method"

check_error "super in a class without a parent" \
    'class A
    func f()
        super.f()
    end
end' \
    "the current class has no parent"

check_error "return at the top level" \
    'return 1' \
    "return outside function"

check_error "... outside a variadic function" \
    'var x = ...' \
    "... outside a variadic function"

check_error "a default value that is computed" \
    'func f(a = 1 + n)
end' \
    "default values must be literal constants"

check_error "an import of a file that does not exist" \
    'import "no_such_file.ol"' \
    "import: cannot open"

check_error "assignment to an undeclared variable inside a function" \
    'func f()
    undefinedVar = 1
end
f()' \
    "undeclared variable 'undefinedVar'"

check_error "a compound assignment on an undeclared variable" \
    'undefinedZ += 1' \
    "undeclared variable 'undefinedZ'"

check_error "a field assignment on an undeclared object" \
    'undefinedObj.x = 1' \
    "undeclared variable 'undefinedObj'"

check_error "a multiple assignment to an undeclared variable" \
    'undefinedQ, b = 1, 2' \
    "undeclared variable 'undefinedQ' (use 'var' or 'global')"

check_error "a multiple assignment to a slot of an undeclared container" \
    'undefinedQ[1], undefinedQ[2] = 1, 2' \
    "undeclared variable 'undefinedQ'"

check_error "a function declared on an undeclared variable" \
    'func undefinedHolder.m()
end' \
    "undeclared variable 'undefinedHolder'"

check_error "an integer division by zero" \
    'var z = 0
print(1 / z)' \
    "runtime: division by zero"

check_error "an integer modulo by zero" \
    'var z = 0
print(5 % z)' \
    "runtime: modulo by zero"

check_error "a float modulo by zero" \
    'var z = 0.0
print(5.5 % z)' \
    "runtime: modulo by zero"

check_error "an integer floor division by zero" \
    'var z = 0
print(5 // z)' \
    "runtime: division by zero"

check_error "a float floor division by zero" \
    'var z = 0.0
print(5.5 // z)' \
    "runtime: division by zero"

check_error "a bitwise AND on a float" \
    'print(1.5 & 1)' \
    "runtime: & requires integer operands"

check_error "a bitwise OR on a float" \
    'print(1 | 1.5)' \
    "runtime: | requires integer operands"

check_error "a bitwise XOR on a float" \
    'print(1 ~ 1.5)' \
    "runtime: ^ requires integer operands"

check_error "a bitwise NOT on a float" \
    'print(~1.5)' \
    "runtime: ~ requires integer operand"

check_error "a left shift by a float" \
    'print(1 << 1.5)' \
    "runtime: << requires integer operands"

check_error "a right shift by a float" \
    'print(1 >> 1.5)' \
    "runtime: >> requires integer operands"

check_error "an array read with a float index" \
    'var a = [1]
print(a[1.5])' \
    "runtime: array index must be integer"

check_error "an array write with a float index" \
    'var a = [1]
a[1.5] = 2' \
    "runtime: array index must be integer"

check_error "an indexed write on a number" \
    'var n = 5
n[1] = 2' \
    "cannot assign index on int"

check_error "a numeric for over a string bound" \
    'for x = "a", 3 do
end' \
    "runtime: for: expected numeric bounds"

check_error "a float numeric for with a zero step" \
    'for x = 0.5, 3, 0 do
end' \
    "runtime: step cannot be 0"

check_error "an error inside a callback is placed once, where it happened" \
    'var a = [1]
var r = a.map(func(v)
    return v / 0
end)' \
    "/dev/stdin:3: runtime: division by zero"

# An inlined call (a top-level function whose body is one `return`) has no frame of its own: its error must still
# be placed on the line of the body, as when the function was called.
check_error "an error inside an inlined function is placed on its body" \
    'func half(v)
    return v / 0
end
var r = half(4)' \
    "/dev/stdin:2: runtime: division by zero"

check_error "a thrown value nobody catches" \
    'throw "boom"' \
    "unhandled exception: boom"

check_error "a call to an undefined function" \
    'undefinedFn()' \
    "undefined: undefinedFn"

check_error "an expression nested too deeply" \
    "var a = $(printf '(%.0s' $(seq 300))1$(printf ')%.0s' $(seq 300))" \
    "nesting too deep"

check_error "blocks nested too deeply" \
    "$(printf 'do\n%.0s' $(seq 300))$(printf 'end\n%.0s' $(seq 300))" \
    "nesting too deep"

check_error "an array literal that is never closed" \
    'var a = [1' \
    "unexpected end of file"

check_error "a literal nested too deeply" \
    "var a = $(printf '[%.0s' $(seq 300))$(printf ']%.0s' $(seq 300))" \
    "nesting too deep"

check_error "statements nested too deeply" \
    "$(printf 'if true then\n%.0s' $(seq 300))$(printf 'end\n%.0s' $(seq 300))" \
    "nesting too deep"

check_error "assignment to the result of a call" \
    'func f()
end
f() = 1' \
    "invalid assignment target"

check_error "a block that is never closed" \
    'if true then
    var a = 1
' \
    "unexpected end of file"

check_error "an enum that is never closed" \
    'enum E
    A
' \
    "unexpected end of file"

check_error "an argument list that is never closed" \
    'func f(' \
    "unexpected end of file"

check_error "ref at the end of the file" \
    'var a = ref' \
    "ref expects a variable name, not end of file"

check_error "yield is not an operand" \
    'var x = 1 + yield' \
    "unexpected token 'yield'"

check_error "yield outside a coroutine" \
    'yield' \
    "yield outside a coroutine"

check_error "an error inside a coroutine is reported where it happened" \
    'var co = coroutine.create(func()
    var t = nil
    return t.x.y
end)
coroutine.resume(co)' \
    ":3: cannot index nil with field 'x'"

check_error "a value thrown out of a coroutine with no handler anywhere" \
    'var co = coroutine.create(func()
    throw {code: 1}
end)
coroutine.resume(co)' \
    "unhandled exception: {map}"

check_error "a finished coroutine cannot be resumed" \
    'var co = coroutine.create(func()
end)
coroutine.resume(co)
coroutine.resume(co)' \
    "cannot resume a dead coroutine"

check_error "a yield cannot cross a native function" \
    'var co = coroutine.create(func()
    return [1].map(func(x)
        yield
    end)
end)
coroutine.resume(co)' \
    "cannot yield across a native call"

check_error "coroutine.create wants a function" \
    'coroutine.create(3)' \
    "coroutine.create: expected a function"

check_error "arithmetic on an array names its type" \
    'var a = [1] + 1' \
    "expected number, got array"

check_error "arithmetic on a coroutine names its type" \
    'var a = coroutine.create(func() end) + 1' \
    "expected number, got coroutine"

check_error "gamepad.isDown wants a button that exists" \
    'gamepad.isDown("cross")' \
    'gamepad.isDown: unknown button "cross" (a, b, x, y, l1, r1, l2, r2, select, start, l3, r3, up, down, left, right)'

check_error "gamepad.stick has two sides" \
    'gamepad.stick("middle")' \
    'gamepad.stick: expected "left" or "right", got "middle"'

check_error "a controller is from 1 to 4" \
    'gamepad.trigger("left", 5)' \
    'gamepad.trigger: the number of a controller must be a whole number from 1 to 4'

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ $FAIL -eq 0 ]
