// What a program leaves to the next one in the same page, in a real browser (by hand:
// NODE_PATH=$(npm root -g) node tools/test-programs-browser.js). The engine and its graphics context stay from one to the other.
const { chromium } = require('playwright')
const { serveDocs, checker, CHROMIUM_ARGS } = require('./serve-docs')

const FAILING = `func draw()
    gfx.translate(40, 0)
    gfx.blendMode("add")
    gfx.text("text", 0, 0)
    assert(false, "first stopped")
end
`
const NEXT = `global img = nil
func setup()
    gfx.canvas(200, 200)
    img = image.create(20, 20)
    image.beginDraw(img)
    gfx.noStroke()
    gfx.fill(1, 0, 0)
    gfx.rect(0, 0, 20, 20)
    gfx.fill(0, 1, 0)
    gfx.rect(0, 0, 20, 20)
    image.endDraw()
end
func draw()
    var r, g, b, a = image.getPixel(img, 10, 10)
    assert(false, "second drew {r} {g} {b}")
end
`
const { check, failed } = checker()

;(async () => {
  const server = serveDocs({
    '/samples/_failing.ol': ['text/plain', Buffer.from(FAILING)],
    '/samples/_next.ol': ['text/plain', Buffer.from(NEXT)],
  })
  await new Promise(done => server.listen(0, done))
  const browser = await chromium.launch({ args: CHROMIUM_ARGS })
  const page = await (await browser.newContext({ serviceWorkers: 'block' })).newPage()
  const shows = text => page.waitForFunction(t => document.body.innerText.includes(t), text, { timeout: 15000 }).then(() => true, () => false)
  await page.goto(`http://localhost:${server.address().port}/#/run/sample/_failing.ol`)
  check('the first program fails inside draw()', await shows('first stopped'), true)
  await page.evaluate(() => { location.hash = '#/run/sample/_next.ol' })
  check('its blend mode does not reach the next one', await shows('second drew 0 1 0'), true)
  await browser.close()
  server.close()
  process.exit(failed() ? 1 : 0)
})()
