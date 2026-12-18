import time

WIDTH = 1000
HEIGHT = 600

def depth(n):
    if n == 0:
        return 0
    return 1 + depth(n - 1)

class Entity:
    def __init__(self, x, y, vx, vy):
        self.x = x
        self.y = y
        self.vx = vx
        self.vy = vy
    def move(self):
        self.x = (self.x + self.vx) % WIDTH
        self.y = (self.y + self.vy) % HEIGHT
        return self.x + self.y

class Spinner(Entity):
    def __init__(self, x, y, vx, vy):
        super().__init__(x, y, vx, vy)
        self.turns = 0
    def move(self):
        self.turns += 1
        return super().move() + depth(self.turns % 8)

COUNT = 2000
FRAMES = 500
entities = []
for i in range(1, COUNT + 1):
    cls = Spinner if i % 4 == 0 else Entity
    entities.append(cls(i % WIDTH, i % HEIGHT, i % 7 + 1, i % 5 + 1))

acc = 0
t0 = time.process_time()
for frame in range(FRAMES):
    for e in entities:
        acc += e.move()
t1 = time.process_time()
print(f"python entities {COUNT * FRAMES} = {acc}  time: {t1-t0:.4f}s")
