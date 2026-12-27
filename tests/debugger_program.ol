## The program tests/check_debugger.sh drives: its line numbers are written there.
global score = 3
var list = [3, 1, 2]
var total = 0
class Ball
    func init(x)
        self.x = x
    end
end
var ball = Ball(7)
func add(a, b)
    var sum = a + b
    return sum
end
for i in [1;3] do
    total = total + add(i, 10)
end
list.sort(func(a, b)
    return a < b
end)
func count()
    yield 1
    yield 2
end
var co = coroutine.create(count)
coroutine.resume(co)
coroutine.resume(co)
while total > 34 do total = total - 1 end
func fails()
    throw "no"
end
try
    fails()
catch e
    score = 4
end
func setup()
    var inner = total
    score = score + inner
    total = 100
    score = total
    ball.x = 8
    list[2] = 5
    score = 0
end
