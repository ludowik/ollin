// The playground's debugger in a real browser (by hand: NODE_PATH=$(npm root -g) node tools/test-debug-browser.js
// [folder for its screenshots]). What the engine does at a stop is checked without a browser by tests/check_debugger.sh; here,
// what depends on one: a stop in the middle of an image, a pause during a long computation, the panel, the breakpoints.
const { chromium } = require('playwright')
const { serveDocs, checker, CHROMIUM_ARGS } = require('./serve-docs')

const SOURCE = `var frames, longest = 0, 0
var ball = {"x": 10, "speed": [3, 4]}
func move(b, dt)
    var before = b.x
    b.x = before + 2
    return b.x
end
func longLoop()
    var n = 0
    while true do
        n = n + 1
    end
end
func setup()
    gfx.canvas(W, H)
    print("ready")
end
func draw()
    gfx.clear(Color(0, 0, 1))
    frames = frames + 1
    gfx.fill(Color(1, 0, 0))
    gfx.rect(0, 0, W, H / 2)
    move(ball, deltaTime)
    gfx.fill(Color(0, 1, 0))
    gfx.rect(0, H / 2, W, H / 2)
    if deltaTime > longest then longest = deltaTime end
end
func mouse.pressed()
    longLoop()
end
`
const shots = process.argv[2]
const { check, failed } = checker()

// The full-screen view's Debug button opens the editor and starts the program there, once: not again when it is reloaded.
async function runFromFullScreen(browser, base) {
  const page = await (await browser.newContext({ viewport: { width: 390, height: 760 }, hasTouch: true, isMobile: true })).newPage()
  page.setDefaultTimeout(6000)
  await page.goto(base + '/index.html#/run/sample/_debug.ol')
  await page.waitForFunction(() => document.getElementById('canvas').style.display === 'block')
  check('full screen: the bar fits', await page.evaluate(() => document.getElementById('bar').scrollWidth <= innerWidth), true)
  if (shots) await page.screenshot({ path: shots + '/debug-from.png' })
  await page.locator('#debug-link').click()
  await page.waitForSelector('#debug-pane.stopped')
  check('full screen: the program is debugged in the editor', await page.locator('#debug-pane').isVisible(), true)
  await page.reload()
  await page.waitForFunction(() => document.getElementById('debug-btn') && !document.getElementById('debug-btn').disabled)
  await page.waitForTimeout(300)
  check('full screen: a reload does not start it again', await page.locator('#debug-pane').isVisible(), false)
  await page.close()
}

// A program without a canvas, whose page goes out of sight while it is stopped: its end is still told.
async function runPlain(browser, base) {
  const page = await browser.newPage()
  page.setDefaultTimeout(4000)
  await page.goto(base + '/index.html#/playground/sample/_plain.ol')
  await page.waitForFunction(() => window.__ollinView && window.__ollinView.state.doc.length > 5 && !document.getElementById('debug-btn').disabled)
  await page.locator('.cm-lineNumbers .cm-gutterElement', { hasText: /^2$/ }).click()
  await page.locator('#debug-btn').click()
  await page.waitForSelector('#debug-pane.stopped')
  check('plain: it stops before its first line', await page.locator('.dbg-status').innerText(), 'Paused, line 1')
  await page.keyboard.press('F8')
  await page.waitForFunction(() => document.querySelector('.dbg-status').textContent === 'Breakpoint, line 2')
  await page.frames()[1].evaluate(() => { window.dispatchEvent(new Event('pagehide')) })
  await page.keyboard.press('F8')
  await page.waitForTimeout(300)
  check('plain: it goes to its end', await page.locator('.dbg-status').innerText(), 'The program has ended')
  check('plain: what it printed', (await page.locator('.dbg-print').innerText()).trim(), '1')
  await page.close()
}

const FAILING = `var turns = 0
func setup()
    gfx.canvas(W, H)
end
func ship(s)
    var speed = 3
    return s.x + speed
end
func draw()
    gfx.clear(Color(0, 0, 1))
    turns += 1
    if turns == 5 then ship(nil) end
end
`

// An error nothing catches, in the middle of an image: the program stops on it, and ends once it goes on.
async function runFailing(browser, base) {
  const page = await (await browser.newContext({ viewport: { width: 390, height: 760 }, deviceScaleFactor: 3, hasTouch: true, isMobile: true })).newPage()
  page.setDefaultTimeout(6000)
  page.on('pageerror', (e) => check('error: none in the page', e.message, ''))
  await page.goto(base + '/index.html#/playground/sample/_failing.ol')
  await page.waitForFunction(() => window.__ollinView && window.__ollinView.state.doc.length > 100 && !document.getElementById('debug-btn').disabled)
  await page.locator('#debug-btn').click()
  await page.waitForSelector('#debug-pane.stopped')
  await page.locator('[data-debug=continue]').click()
  await page.waitForSelector('#debug-pane.failed')
  check('error: the program stops on its line', await page.locator('.dbg-status').innerText(), 'Error, line 7')
  check('error: its message', await page.locator('.dbg-error').innerText(), "cannot index nil with field 'x'")
  check('error: the calls', (await page.locator('.dbg-call').allInnerTexts()).map((t) => t.replace(/\s+/g, ' ')).join(), 'ship _failing.ol:7,draw _failing.ol:12')
  check('error: the variables', (await page.locator('.dbg-near').innerText()).replace(/\s+/g, ' ').trim(), 'FUNCTION s (nil) nil speed (int) 3')
  check('error: it can only go on', await page.locator('[data-debug]:enabled').evaluateAll((all) => all.map((b) => b.dataset.debug).join()), 'continue')
  if (shots) await page.screenshot({ path: shots + '/debug-error.png' })
  await page.locator('[data-debug=continue]').click()
  await page.waitForFunction(() => document.querySelector('.dbg-status').textContent === 'The program failed')
  check('error: told as in a normal run', (await page.locator('#output-pane').innerText()).includes("_failing.ol:7: cannot index nil with field 'x'"), true)
  await page.close()
}

// A breakpoint with a condition: asked for by a long press or a right click, changed while the program is stopped, kept.
async function runConditions(browser, base, touch) {
  const name = touch ? 'condition, by touch' : 'condition, by mouse'
  const page = await (await browser.newContext({ viewport: { width: 390, height: 760 }, deviceScaleFactor: touch ? 3 : 1, hasTouch: touch, isMobile: touch })).newPage()
  page.setDefaultTimeout(6000)
  page.on('pageerror', (e) => check(name + ': no error in the page', e.message, ''))
  const asked = []
  let answer = ''
  page.on('dialog', (d) => {
    asked.push(d.defaultValue())
    if (answer === null) d.dismiss()
    else d.accept(answer)
  })
  const open = () => page.waitForFunction(() => window.__ollinView && window.__ollinView.state.doc.length > 100 && !document.getElementById('debug-btn').disabled)
  await page.goto(base + '/index.html#/playground/sample/_failing.ol')
  await open()
  const line = page.locator('.cm-lineNumbers .cm-gutterElement', { hasText: /^11$/ })
  const cdp = await page.context().newCDPSession(page)
  const hold = async (text) => {
    answer = text
    if (!touch) return line.click({ button: 'right' })
    const box = await line.boundingBox()
    const at = [{ x: box.x + box.width / 2, y: box.y + box.height / 2 }]
    await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: at })
    await page.waitForTimeout(700)
    await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] })
    await page.waitForTimeout(500)
  }
  const marks = () => page.evaluate(() => [...document.querySelectorAll('.cm-lineNumbers .cm-breakpoint')].map((e) => e.className.includes('cm-conditional') + e.textContent).join())
  await hold(null)
  check(name + ': nothing when it is cancelled', await marks(), '')
  await hold('turns == “3”')
  check(name + ': it is marked apart', await marks(), 'true11')
  check(name + ': how to is told at the first breakpoint', await page.locator('#thumb-notice').count(), 1)
  await hold('turns = 3')
  check(name + ': the condition is shown to be changed, its quotes straight', asked.join('|'), '||turns == "3"')
  await page.reload()
  await open()
  check(name + ': it is kept', await marks(), 'true11')
  await page.locator('#debug-btn').click()
  await page.waitForSelector('#debug-pane.stopped')
  const act = async (action, status) => {
    await page.locator('[data-debug=' + action + ']').click()
    await page.waitForFunction((s) => document.querySelector('.dbg-status').textContent === s, status)
  }
  const turns = () => page.evaluate(() => [...document.querySelectorAll('.dbg-var-head')].find((r) => r.querySelector('.dbg-name').textContent === 'turns').querySelector('.dbg-value').textContent)
  await act('continue', 'Breakpoint, line 11')
  check(name + ': a wrong one stops and says why', await page.locator('.dbg-error').innerText(), 'The condition of this breakpoint: a comparison is written ==')
  if (shots && touch) await page.screenshot({ path: shots + '/debug-condition.png' })
  await hold('turns == 3')
  await act('continue', 'Breakpoint, line 11')
  check(name + ': it stops when it holds', await turns() + await page.locator('.dbg-error').innerText(), '3')
  await hold('')
  check(name + ': without a condition again', await marks(), 'false11')
  await line.click()
  check(name + ': a touch removes it', await marks(), '')
  await page.close()
}

// The expressions watched: added and removed while the program is stopped, kept, and told at each stop.
async function runWatches(browser, base) {
  const page = await (await browser.newContext({ viewport: { width: 390, height: 760 }, deviceScaleFactor: 3, hasTouch: true, isMobile: true })).newPage()
  page.setDefaultTimeout(6000)
  page.on('pageerror', (e) => check('watch: no error in the page', e.message, ''))
  let answer = null
  page.on('dialog', (d) => { answer === null ? d.dismiss() : d.accept(answer) })
  const start = async () => {
    await page.waitForFunction(() => window.__ollinView && window.__ollinView.state.doc.length > 100 && !document.getElementById('debug-btn').disabled)
    await page.locator('#debug-btn').tap()
    await page.waitForSelector('#debug-pane.stopped')
  }
  const watch = async (text) => {
    answer = text
    await page.locator('.dbg-add-watch').tap()
    await page.waitForTimeout(150)
  }
  const shown = async () => (await page.locator('.dbg-watched .dbg-var-head').allInnerTexts()).map((t) => t.replace(/[\s▸▾]+/g, ' ').trim()).join(' | ')
  await page.goto(base + '/index.html#/playground/sample/_debug.ol')
  await start()
  await watch('ball.x')
  await watch(null)
  await watch('ball.x')
  await watch('before + 1')
  await watch('ball')
  check('watch: one of each, in order', await shown(), "ball.x no variable 'ball' here | before + 1 no variable 'before' here | ball no variable 'ball' here")
  await page.locator('.cm-lineNumbers .cm-gutterElement', { hasText: /^6$/ }).tap()
  await page.locator('[data-debug=continue]').tap()
  await page.waitForFunction(() => document.querySelector('.dbg-status').textContent === 'Breakpoint, line 6')
  check('watch: their values at a stop', await shown(), 'ball.x (int) 12 | before + 1 (int) 11 | ball (map) of 2')
  await page.locator('.dbg-watched .dbg-var-head', { hasText: 'map' }).tap()
  await page.waitForTimeout(200)
  check('watch: a container opens', await page.locator('.dbg-watched .dbg-children .dbg-var-head').count(), 2)
  await page.evaluate(() => document.getElementById('thumb-notice')?.remove())
  if (shots) await page.screenshot({ path: shots + '/debug-watch.png' })
  await page.locator('.dbg-call').nth(1).tap()
  await page.waitForTimeout(200)
  check('watch: in the caller', (await shown()).includes("before + 1 no variable 'before' here"), true)
  await page.locator('.dbg-unwatch').nth(1).tap()
  await page.waitForTimeout(200)
  check('watch: one goes away', (await shown()).startsWith('ball.x (int) 12 | ball (map) of 2'), true)
  await page.reload()
  await start()
  check('watch: they are kept', await page.locator('.dbg-watched').count(), 2)
  await page.close()
}

// The buttons take the focus away from the program and give it back, which must not stop its time.
async function runTime(browser, base) {
  const page = await (await browser.newContext({ viewport: { width: 1100, height: 760 } })).newPage()
  page.setDefaultTimeout(6000)
  await page.goto(base + '/index.html#/playground/sample/_debug.ol')
  await page.waitForFunction(() => window.__ollinView && window.__ollinView.state.doc.length > 100 && !document.getElementById('debug-btn').disabled)
  await page.locator('.cm-lineNumbers .cm-gutterElement', { hasText: /^6$/ }).click()
  await page.locator('#debug-btn').click()
  await page.waitForSelector('#debug-pane.stopped')
  page.on('dialog', (d) => d.accept('dt'))
  await page.locator('.dbg-add-watch').click()
  const times = []
  for (let i = 0; i < 4; i++) {
    await page.locator('[data-debug=continue]').click()
    await page.waitForFunction((n) => document.querySelector('.dbg-status').textContent === 'Breakpoint, line 6' &&
      [...document.querySelectorAll('.dbg-var-head')].some((r) => r.querySelector('.dbg-name').textContent === 'before' && r.querySelector('.dbg-value').textContent === String(10 + 2 * n)), i)
    times.push(await page.evaluate(() => document.querySelector('.dbg-watched .dbg-value').textContent.slice(0, 6)))
  }
  check('time: each frame lasts what a frame does, the buttons clicked', times.join(), '0.0166,0.0166,0.0166,0.0166')
  await page.close()
}

async function run(browser, base, name, options) {
  const page = await (await browser.newContext(options)).newPage()
  page.setDefaultTimeout(4000)
  page.on('pageerror', (e) => check(name + ': no error in the page', e.message, ''))
  await page.goto(base + '/index.html#/playground/sample/_debug.ol')
  await page.waitForFunction(() => window.__ollinView && window.__ollinView.state.doc.length > 100 && !document.getElementById('debug-btn').disabled)
  const line = (n) => page.locator('.cm-lineNumbers .cm-gutterElement', { hasText: new RegExp('^' + n + '$') })
  const status = () => page.locator('.dbg-status').innerText()
  const stoppedAt = (n) => page.waitForFunction((n) => {
    const at = document.querySelector('.cm-stopped')
    const view = window.__ollinView
    return at && document.querySelector('#debug-pane.stopped') && view.state.doc.lineAt(view.posAtDOM(at)).number === n
  }, n, { timeout: 8000 }).then(() => true, () => false)
  const variable = (n) => page.evaluate((n) => {
    const rows = [...document.querySelectorAll('.dbg-near .dbg-var-head, .dbg-variables .dbg-var-head')]
    const row = rows.find((r) => r.querySelector('.dbg-name').textContent === n)
    return row ? row.querySelector('.dbg-value').textContent : null
  }, n)
  const act = (action) => page.locator('[data-debug=' + action + ']').click()

  await line(23).click()
  check(name + ': a click sets a breakpoint', await page.locator('.cm-lineNumbers .cm-breakpoint').count(), 1)
  const edit = (change) => page.evaluate((c) => window.__ollinView.dispatch({ changes: c }), change)
  const marked = () => page.locator('.cm-lineNumbers .cm-breakpoint').allInnerTexts().then((t) => t.join())
  await edit({ from: 0, insert: '    \n  ' })
  check(name + ': it follows its line down', await marked(), '24')
  await edit({ from: 0, to: 5 })
  check(name + ': and up', await marked(), '23')
  await page.locator('#format-btn').click()
  check(name + ': and stays through Format', await marked() + await page.evaluate(() => window.__ollinView.state.doc.line(1).text), '23var frames, longest = 0, 0')
  await page.locator('#debug-btn').click()
  check(name + ': it stops before its first line', await stoppedAt(1), true)
  await act('continue')
  check(name + ': it stops there', await stoppedAt(23), true)
  check(name + ': the output of the program', (await page.locator('.dbg-print').innerText()).trim(), 'ready')
  check(name + ': its variables', await variable('frames'), '1')
  check(name + ': the frame lasts what a frame does, although the program was stopped', (await variable('deltaTime')).slice(0, 6), '0.0166')
  // Half of the image is drawn: red above, and the blue of the background below.
  const image = await page.locator('.dbg-stage').screenshot()
  const pixels = await page.evaluate(async (b64) => {
    const img = new Image()
    img.src = 'data:image/png;base64,' + b64
    await img.decode()
    const c = document.createElement('canvas')
    c.width = img.width
    c.height = img.height
    const g = c.getContext('2d')
    g.drawImage(img, 0, 0)
    const at = (y) => [...g.getImageData(img.width / 2, img.height * y, 1, 1).data].slice(0, 3)
    return [at(0.25), at(0.75)]
  }, image.toString('base64'))
  check(name + ': the image as far as it is drawn', pixels.map(([r, , b]) => (r > 200 && b < 90 ? 'red' : b > 200 && r < 90 ? 'blue' : r + ' ' + b)).join(), 'red,blue')

  await act('into')
  check(name + ': into the function', await stoppedAt(4), true)
  check(name + ': two calls in the stack', await page.locator('.dbg-call').count(), 2)
  await page.locator('.dbg-var-head', { hasText: 'b' }).first().click()
  await page.waitForTimeout(100)
  check(name + ': the fields of its argument', await variable('x'), '10')
  await act('over')
  await stoppedAt(5)
  await act('over')
  check(name + ': the next line', await stoppedAt(6), true)
  await page.waitForTimeout(100)
  check(name + ': what was open stays open, and shows the change', await page.locator('.dbg-value.changed', { hasText: '12' }).count(), 1)
  check(name + ': the change first, then the locals, above the call stack', await page.evaluate(() =>
    [...document.querySelectorAll('.dbg-near .dbg-title, .dbg-panel .dbg-stack')].slice(0, 3).map((e) => e.textContent.slice(0, 8)).join()),
    'Changed,Function,move_deb')
  check(name + ': what the step changed', await page.locator('.dbg-near .dbg-var-head').first().innerText().then((t) => t.replace(/\s+/g, ' ').trim()), 'b.x (int) 12')
  if (shots) await page.screenshot({ path: shots + '/debug-' + name + '.png' })
  await act('out')
  check(name + ': out of it', await stoppedAt(24), true)

  await page.locator('.cm-line').nth(2).click()
  const inputmode = () => page.evaluate(() => window.__ollinView.contentDOM.getAttribute('inputmode'))
  check(name + ': the code brings no keyboard', await inputmode(), 'none')
  await line(23).click()
  await page.waitForTimeout(600)
  await act('continue')
  await page.waitForTimeout(400)
  check(name + ': it runs on without the breakpoint', await status(), 'Running')
  await act('pause')
  await page.waitForSelector('#debug-pane.stopped')
  const frames = Number(await variable('frames'))
  check(name + ': images went by', frames > 5, true)
  check(name + ': the time spent stopped does not count', Number(await variable('longest')) < 0.4, true)
  await act('continue')
  const box = await page.locator('.dbg-stage').boundingBox()
  await page.mouse.move(box.x + box.width / 2, box.y + box.height / 2)
  await page.mouse.down()
  await page.waitForTimeout(700)
  await page.mouse.up()
  await act('pause')
  await page.waitForSelector('#debug-pane.stopped', { timeout: 8000 }).catch(() => {})
  check(name + ': a loop without end is paused', Number(await variable('n')) > 1000, true)
  await page.locator('#run-btn').click()
  check(name + ': the program goes away', await page.locator('.dbg-stage iframe').count(), 0)
  check(name + ': the code can be typed in again', await inputmode() + await page.locator('#debug-pane').isVisible(), 'textfalse')
  check(name + ': and its mark in the editor', await page.locator('.cm-stopped').count(), 0)
  await page.locator('#run-btn').click()
  await page.waitForTimeout(600)
  check(name + ': the normal run still works', await page.evaluate(() => document.getElementById('canvas').style.display), 'block')
  await page.close()
}

;(async () => {
  const server = serveDocs({ '/samples/_debug.ol': ['text/plain', SOURCE], '/samples/_failing.ol': ['text/plain', FAILING], '/samples/_plain.ol': ['text/plain', 'var a = 1\nprint(a)\n'] })
  await new Promise((resolve) => server.listen(0, resolve))
  const base = 'http://localhost:' + server.address().port
  const browser = await chromium.launch({ args: CHROMIUM_ARGS })
  try {
    await runPlain(browser, base)
    await runFromFullScreen(browser, base)
    await runFailing(browser, base)
    await runTime(browser, base)
    await runWatches(browser, base)
    await runConditions(browser, base, true)
    await runConditions(browser, base, false)
    await run(browser, base, 'computer', { viewport: { width: 1280, height: 800 } })
    await run(browser, base, 'phone', { viewport: { width: 390, height: 760 }, deviceScaleFactor: 3, hasTouch: true, isMobile: true })
  } catch (e) {
    check('the scenario went to its end', e.message, '')
  }
  await browser.close()
  server.close()
  process.exit(failed() ? 1 : 0)
})()
