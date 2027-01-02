## Regression tests — The gamepad module.
## Each block locks down one precise bug. Run: ./build/ollin tests/regressions/modules/gamepad.ol — it must finish without error.

## ── With no controller ─────────────────────────────────────────────────────
## The module exists with no controller and no screen: a script that reads it runs and sees nothing. What a controller
## does is in tests/gfx_gamepad_test.ol.
assert(typeof(gamepad) == "module")
assert(typeof(gamepad.list()) == "array" and #gamepad.list() == 0)
assert(gamepad.isDown("a") == false and gamepad.isDown("start", 4) == false)
var gpX, gpY = gamepad.stick()
assert(gpX == 0 and gpY == 0)
gpX, gpY = gamepad.stick("right", 2)
assert(gpX == 0 and gpY == 0)
assert(gamepad.trigger() == 0 and gamepad.trigger("right", 1) == 0)

## ── The keys it holds ──────────────────────────────────────────────────────
assert(gamepad.keys.a == "space" and gamepad.keys.b == "escape" and gamepad.keys.start == "return")
assert(gamepad.keys.up == "up" and gamepad.keys.x == nil)
