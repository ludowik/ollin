local WIDTH = 1000
local HEIGHT = 600

local function depth(n)
    if n == 0 then
        return 0
    end
    return 1 + depth(n - 1)
end

local Entity = {}
Entity.__index = Entity
function Entity.new(x, y, vx, vy)
    return setmetatable({ x = x, y = y, vx = vx, vy = vy }, Entity)
end
function Entity:move()
    self.x = (self.x + self.vx) % WIDTH
    self.y = (self.y + self.vy) % HEIGHT
    return self.x + self.y
end

local Spinner = setmetatable({}, { __index = Entity })
Spinner.__index = Spinner
function Spinner.new(x, y, vx, vy)
    local o = Entity.new(x, y, vx, vy)
    o.turns = 0
    return setmetatable(o, Spinner)
end
function Spinner:move()
    self.turns = self.turns + 1
    return Entity.move(self) + depth(self.turns % 8)
end

local COUNT = 2000
local FRAMES = 500
local entities = {}
for i = 1, COUNT do
    local kind = Entity
    if i % 4 == 0 then
        kind = Spinner
    end
    entities[i] = kind.new(i % WIDTH, i % HEIGHT, i % 7 + 1, i % 5 + 1)
end

local acc = 0
local t0 = os.clock()
for frame = 1, FRAMES do
    for _, e in ipairs(entities) do
        acc = acc + e:move()
    end
end
local t1 = os.clock()
print(string.format("lua    entities %d = %d  time: %.4fs", COUNT * FRAMES, acc, t1 - t0))
