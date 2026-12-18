## Entities: the shape of a game's update loop. An array of objects of two classes, a method called on each one
## every frame, fields read and written across many objects, a call up to the parent class and a small recursive
## helper. The top-level variables above the functions are deliberate: real programs have them, and they change
## how a call to a top-level function is compiled.

var WIDTH = 1000
var HEIGHT = 600

func depth(n)
    if n == 0 then
        return 0
    end
    return 1 + depth(n - 1)
end

class Entity
    func init(x, y, vx, vy)
        self.x = x
        self.y = y
        self.vx = vx
        self.vy = vy
    end
    func move()
        self.x = (self.x + self.vx) % WIDTH
        self.y = (self.y + self.vy) % HEIGHT
        return self.x + self.y
    end
end

class Spinner extends Entity
    func init(x, y, vx, vy)
        super.init(x, y, vx, vy)
        self.turns = 0
    end
    func move()
        self.turns += 1
        return super.move() + depth(self.turns % 8)
    end
end

var COUNT = 2000
var FRAMES = 500
## Filled by index, not by push: icount-history.json measures this script on every past engine, and the first ones had
## no push.
var entities = []
for i = 1, COUNT do
    var kind = Entity
    if i % 4 == 0 then
        kind = Spinner
    end
    entities[i] = kind(i % WIDTH, i % HEIGHT, i % 7 + 1, i % 5 + 1)
end

var acc = 0
var t0 = cpuTime()
for frame = 1, FRAMES do
    for e in entities do
        acc += e.move()
    end
end
var t1 = cpuTime()
printf("ollin  entities {} = {}  time: {}s", COUNT * FRAMES, acc, t1 - t0)
