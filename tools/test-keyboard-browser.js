// Tries keyboard.typed, keyboard.show and keyboard.hide against the WASM engine in Chromium.
//  - On a computer: the text the keys PRODUCE reaches the script, which a key name cannot say (a capital, a hyphen, an
//    apostrophe, an accent), no control character comes with it, and nothing is delivered while the page blocks the
//    keyboard (the playground's editor has the focus).
//  - A ui.textField takes the keys while it is edited: the program's typed() and keyboard.pressed() hear nothing, return
//    writes the variable and calls the callback, escape cancels, a click elsewhere validates and is not a click for the
//    program, and the limit counts characters. On a touch screen the same field raises the keyboard of a program that
//    never declared typed().
//  - The keyboard shrinks the window on some browsers: while a text field is edited the pane that holds the canvas keeps its
//    size (the program's area and its canvas do not shrink), and follows the window again when the edit ends, or when the
//    width changes, which no keyboard does. A program that was touched but asked for no keyboard follows the window all along.
//  - On a touch screen (emulated): the first tap gives the focus to the page's invisible text element WITHOUT asking for a
//    keyboard, the script's show() then lets the keyboard come (inputmode "text"), the text of the element reaches
//    typed() once and not twice, the iPhone's curly apostrophe arrives straight, backspace and return stay key names,
//    the tap still reaches mouse.pressed, and hide() gives the focus back.
// What no emulation can say is whether a real phone raises its keyboard: that was measured on an iPhone with a probe page
// (since removed), and the findings are in pg-text-input.js.
//
// By hand, like test-https-browser.js (no browser in tests/run.sh):  NODE_PATH=$(npm root -g) node tools/test-keyboard-browser.js
// The program is served from memory, so nothing is added to docs/samples.
const { chromium } = require('playwright')
const { serveDocs, CHROMIUM_ARGS } = require('./serve-docs')

const PROBE = '/samples/_keyboard_probe.ol'
const PROBE_TOUCH = '/samples/_keyboard_probe_touch.ol'
const FIELD = '/samples/_keyboard_field.ol'
const FIELD_TOUCH = '/samples/_keyboard_field_touch.ol'
const programField = `
global name = nil
global seen = ""
global typedLog = ""
global keyLog = ""
global clicks = 0
func keyboard.typed(text)
    typedLog += "[" + text + "]"
end
func keyboard.pressed(key)
    keyLog += key + ","
    if key == "f1" then
        assert(false, "NAME=" + name + " SEEN=" + seen + " TYPED=" + typedLog + " KEYS=" + keyLog + " CLICKS=" + clicks)
    end
end
func mouse.pressed(x, y)
    clicks += 1
end
func setup()
    ui.textField("Name", ref name, 6, "type here", func(t) seen += "<" + t + ">" end)
    ui.open()
end
func draw()
    gfx.clear(palette.BLACK)
end
`
// No keyboard.typed here: the field alone must make the page take the focus.
const programFieldTouch = `
global name = nil
global seen = ""
func keyboard.pressed(key)
    if key == "f1" then
        assert(false, "NAME=" + name + " SEEN=" + seen)
    end
end
func setup()
    ui.textField("Name", ref name, 20, "type here", func(t) seen += "<" + t + ">" end)
    ui.open()
end
func draw()
    gfx.clear(palette.BLACK)
end
`
const FIELD_FIT = '/samples/_keyboard_field_fit.ol'
const programFieldFit = programFieldTouch.replace('ui.open()\n', 'ui.open()\ngfx.fitArea()\n')
const programTouch = `
global typedLog = ""
global keyLog = ""
global taps = 0
global returns = 0
func keyboard.typed(text)
    typedLog += "[" + text + "]"
end
func keyboard.pressed(key)
    keyLog += key + ","
    if key == "f2" then
        keyboard.hide()
    elseif key == "f1" then
        assert(false, "TYPED=" + typedLog + " KEYS=" + keyLog + " TAPS=" + taps + " RETURNS=" + returns)
    end
end
func mouse.pressed(x, y)
    taps += 1
    keyboard.show()
end
func draw()
    if keyboard.isDown("return") then
        returns += 1
    end
    gfx.clear(palette.BLACK)
end
`
const program = `
global typedLog = ""
global keyLog = ""
func keyboard.typed(text)
    typedLog += "[" + text + "]"
end
global held = 0
func keyboard.released(key)
    held -= 1
end
func keyboard.pressed(key)
    held += 1
    keyLog += key + ","
    if key == "f1" then
        assert(false, "TYPED=" + typedLog + " KEYS=" + keyLog + " HELD={held}")
    end
end
func draw()
    gfx.clear(palette.BLACK)
end
`

const asProgram = (text) => ['text/plain', text]
const server = serveDocs({
  [PROBE]: asProgram(program), [PROBE_TOUCH]: asProgram(programTouch), [FIELD]: asProgram(programField),
  [FIELD_TOUCH]: asProgram(programFieldTouch), [FIELD_FIT]: asProgram(programFieldFit),
})

server.listen(0, '127.0.0.1', async () => {
  const browser = await chromium.launch({ args: CHROMIUM_ARGS })
  let failed = false
  try {
    const page = await (await browser.newContext({ viewport: { width: 900, height: 600 } })).newPage()
    await page.goto(`http://127.0.0.1:${server.address().port}/index.html#/run${PROBE.replace('/samples/', '/sample/')}`)
    await page.waitForTimeout(5000)
    await page.evaluate(() => { window.__message = null; window.__ollinFrameError = (m) => { window.__message = m.split('\n    in ')[0] } })
    await page.mouse.click(450, 300)
    await page.waitForTimeout(200)

    const cdp = await page.context().newCDPSession(page)
    const press = async (key) => { await page.keyboard.press(key); await page.waitForTimeout(120) }
    // Playwright cannot press a character its US layout lacks: CDP sends it as text, as a layout would.
    const typeText = async (text) => {
      await cdp.send('Input.dispatchKeyEvent', { type: 'keyDown', key: text, text, unmodifiedText: text })
      await cdp.send('Input.dispatchKeyEvent', { type: 'keyUp', key: text })
      await page.waitForTimeout(120)
    }
    const setBlocked = async (blocked) => { await page.evaluate((b) => { window.__ollinKbdBlocked = b }, blocked); await page.waitForTimeout(150) }

    for (const key of ['a', 'Shift+A', '1', 'Minus', 'Quote', 'Space', 'Enter', 'Tab', 'Backspace']) await press(key)
    for (const text of ['é', 'ç', 'œ', '€']) await typeText(text)
    await setBlocked(true)
    await press('z')
    await press('y')
    await setBlocked(false)
    await press('q')
    // Down and up between two frames, as the keyboard of a phone does: the release is told all the same.
    await page.evaluate(() => {
      for (const type of ['keydown', 'keyup'])
        document.body.dispatchEvent(new KeyboardEvent(type, { key: 'b', code: 'KeyB', keyCode: 66, bubbles: true }))
    })
    await page.waitForTimeout(150)
    await press('F1')
    await page.waitForTimeout(300)

    const message = await page.evaluate(() => window.__message)
    const expected = 'TYPED=[a][A][1][-][\'][ ][é][ç][œ][€][q] KEYS=a,shift,a,1,space,return,tab,backspace,q,b,f1, HELD=1'
    const ok = typeof message === 'string' && message.endsWith(expected)
    console.log(ok ? 'OK   keyboard.typed' : `FAIL keyboard.typed\n  got      ${message}\n  expected ...${expected}`)
    failed = !ok

    // ── a touch screen ─────────────────────────────────────────────────────────────────────────────────
    const phone = await (await browser.newContext({ viewport: { width: 390, height: 700 }, hasTouch: true, isMobile: true })).newPage()
    // Which event each focus() of the invisible element happens in (window.event is empty outside an event handler). An
    // iPhone raises its keyboard only for a focus() taken inside the gesture of a tap, and Chromium does not care: this is
    // the only way for the test to see a focus taken a frame later, from show(), which a phone refused.
    await phone.addInitScript(() => {
      window.__focusLog = []
      const focus = HTMLElement.prototype.focus
      HTMLElement.prototype.focus = function (...args) {
        if (this.isContentEditable) window.__focusLog.push(window.event ? window.event.type : 'outside any event')
        return focus.apply(this, args)
      }
    })
    await phone.goto(`http://127.0.0.1:${server.address().port}/index.html#/run${PROBE_TOUCH.replace('/samples/', '/sample/')}`)
    await phone.waitForTimeout(5000)
    await phone.evaluate(() => { window.__message = null; window.__ollinFrameError = (m) => { window.__message = m.split('\n    in ')[0] } })
    const sinkState = () => phone.evaluate(() => {
      const el = document.activeElement
      return { sink: !!(el && el.isContentEditable), mode: el && el.getAttribute ? el.getAttribute('inputmode') : null,
               wanted: !!(window.__ollinTextInput && window.__ollinTextInput.wanted) }
    })
    const before = await sinkState()
    // Held for a while: the engine polls its input once per frame, and a tap that opens and closes inside one frame is
    // never seen (page.touchscreen.tap does exactly that).
    const holdTouch = async (pg, sess, x, y) => {
      await sess.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x, y, id: 0 }] })
      await pg.waitForTimeout(150)
      await sess.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] })
      await pg.waitForTimeout(400)
    }
    const box = await phone.evaluate(() => { const r = document.getElementById('canvas').getBoundingClientRect(); return { x: r.x + r.width / 2, y: r.y + r.height / 2 } })
    const session = await phone.context().newCDPSession(phone)
    await holdTouch(phone, session, box.x, box.y)
    const afterTap = await sinkState()
    const focusLog = await phone.evaluate(() => window.__focusLog)
    const insert = async (text) => { await session.send('Input.insertText', { text }); await phone.waitForTimeout(120) }
    const key = async (name, code, vk) => {
      await session.send('Input.dispatchKeyEvent', { type: 'rawKeyDown', key: name, code, windowsVirtualKeyCode: vk })
      await session.send('Input.dispatchKeyEvent', { type: 'keyUp', key: name, code, windowsVirtualKeyCode: vk })
      await phone.waitForTimeout(120)
    }
    await insert('é')
    await insert('\u2018')            // the iPhone's smart apostrophe
    await insert('ab')                 // two characters in one event
    // A real key with a character: raylib hears it too (GLFW), and the sink gets the same character. Once, not twice.
    await session.send('Input.dispatchKeyEvent', { type: 'keyDown', key: 'x', code: 'KeyX', text: 'x', unmodifiedText: 'x', windowsVirtualKeyCode: 88 })
    await session.send('Input.dispatchKeyEvent', { type: 'keyUp', key: 'x', code: 'KeyX', windowsVirtualKeyCode: 88 })
    await phone.waitForTimeout(150)
    await key('Backspace', 'Backspace', 8)
    // Down and up with no frame between them, as an on-screen keyboard sends it.
    for (let n = 0; n < 5; n++) {
      await phone.evaluate(() => {
        for (const type of ['keydown', 'keyup'])
          document.activeElement.dispatchEvent(new KeyboardEvent(type, { key: 'Enter', code: 'Enter', keyCode: 13, bubbles: true }))
      })
      await phone.waitForTimeout(120)
    }
    const typedWhileUp = await sinkState()
    // Back from another application: the keyboard is gone (Chromium has none), the focus may have stayed or not.
    const focusCount = () => phone.evaluate(() => window.__focusLog.length)
    const beforeStale = await focusCount()
    await holdTouch(phone, session, box.x, box.y)
    const staleTap = { ...(await sinkState()), focuses: (await focusCount()) - beforeStale }
    await phone.evaluate(() => {
      Object.defineProperty(document, 'hidden', { value: true, configurable: true })
      document.dispatchEvent(new Event('visibilitychange'))
      delete document.hidden
    })
    const whileHidden = await sinkState()
    await holdTouch(phone, session, box.x, box.y)
    const afterReturn = await sinkState()
    await key('F2', 'F2', 113)         // the script calls keyboard.hide()
    await phone.waitForTimeout(300)
    const afterHide = await sinkState()
    await key('F1', 'F1', 112)
    await phone.waitForTimeout(300)
    const touchMessage = await phone.evaluate(() => window.__message)

    const checks = [
      ['the program asks for text (typed declared)', before.wanted === true],
      ['no sink has the focus before any tap', before.sink === false],
      ['the first tap armed the sink, and the script\'s show() let the keyboard come', afterTap.sink === true && afterTap.mode === 'text'],
      ['the first tap took the focus inside its touchend, never from show() a frame later (' + focusLog.join(', ') + ')',
       focusLog.length >= 1 && focusLog.every((type) => type === 'touchend')],
      ['the tap still reached mouse.pressed', typeof touchMessage === 'string' && /TAPS=[1-9]/.test(touchMessage)],
      ['the text arrived once, the curly apostrophe straight', typeof touchMessage === 'string' && touchMessage.includes("TYPED=[é]['][ab][x] ") && !touchMessage.includes('[é][é]')],
      ['backspace and return stayed key names', typeof touchMessage === 'string' && /KEYS=x,backspace,return,/.test(touchMessage)],
      ['a key let go at once is down for one frame', typeof touchMessage === 'string' && touchMessage.endsWith('RETURNS=5')],
      ['the sink kept the focus while typing', typedWhileUp.sink === true],
      ['a tap takes the focus anew when the keyboard has gone without it', staleTap.sink && staleTap.mode === 'text' && staleTap.focuses === 1],
      ['a page that is hidden gives the focus back, and the next tap takes it again', !whileHidden.sink && afterReturn.sink && afterReturn.mode === 'text'],
      ['hide() gave the focus back', afterHide.sink === false],
    ]
    for (const [name, ok2] of checks) {
      console.log((ok2 ? 'OK   ' : 'FAIL ') + name)
      if (!ok2) failed = true
    }
    if (failed) console.log('  touch message: ' + touchMessage)

    // ── a ui text field ────────────────────────────────────────────────────────────────────────────────
    // The field's row, as ui_module.cpp lays it out: the stack hangs from the top right, under what the page lays over the pane (--page-top), a header row first, then the
    // field. A point inside the field, in CSS pixels of the canvas.
    const fieldPoint = async (pg) => pg.evaluate(() => {
      const r = document.getElementById('canvas').getBoundingClientRect()
      const font = Math.max(9, r.height * 0.02)
      const row = font * 1.8
      const probe = document.createElement('div')
      probe.style.cssText = 'position:fixed;visibility:hidden;padding-top:var(--page-top, 0px)'
      document.getElementById('output-pane').appendChild(probe)
      const safe = Math.max(0, (parseFloat(getComputedStyle(probe).paddingTop) || 0) - r.top)
      probe.remove()
      return { x: r.right - font * 0.9 - font, y: r.top + safe + font * 0.9 + row + font * 0.22 + row / 2, left: r.left + 40, mid: r.top + r.height / 2 }
    })
    const holdClick = async (pg, x, y) => {
      await pg.mouse.move(x, y)
      await pg.mouse.down()
      await pg.waitForTimeout(150)
      await pg.mouse.up()
      await pg.waitForTimeout(150)
    }
    await page.goto(`http://127.0.0.1:${server.address().port}/index.html#/run${FIELD.replace('/samples/', '/sample/')}`)
    await page.waitForTimeout(5000)
    await page.evaluate(() => { window.__message = null; window.__ollinFrameError = (m) => { window.__message = m.split('\n    in ')[0] } })
    const fp = await fieldPoint(page)
    await holdClick(page, fp.x, fp.y)                         // start editing
    for (const text of ['a']) await typeText(text)
    await press('Shift+B')
    for (const text of ['é', '1', '2', '3', '4']) await typeText(text)   // the 6-character limit stops the last one
    await press('Backspace')
    await typeText('9')
    await press('Enter')                                      // validates
    await press('q')                                          // not editing any more: the program hears it again
    await holdClick(page, fp.x, fp.y)
    await press('Backspace')
    await typeText('x')
    await press('Escape')                                     // cancels
    await holdClick(page, fp.x, fp.y)
    await press('Backspace')
    await typeText('y')
    await holdClick(page, fp.left, fp.mid)                    // a click elsewhere validates, and is not the program's
    await press('F1')
    await page.waitForTimeout(300)
    const fieldMessage = await page.evaluate(() => window.__message)
    const fieldExpected = 'NAME=aBé12y SEEN=<aBé129><aBé12y> TYPED=[q] KEYS=q,f1, CLICKS=0'
    const fieldOk = typeof fieldMessage === 'string' && fieldMessage.endsWith(fieldExpected)
    console.log(fieldOk ? 'OK   ui.textField' : `FAIL ui.textField\n  got      ${fieldMessage}\n  expected ...${fieldExpected}`)
    if (!fieldOk) failed = true

    const phone2 = await (await browser.newContext({ viewport: { width: 390, height: 700 }, hasTouch: true, isMobile: true })).newPage()
    await phone2.goto(`http://127.0.0.1:${server.address().port}/index.html#/run${FIELD_TOUCH.replace('/samples/', '/sample/')}`)
    await phone2.waitForTimeout(5000)
    await phone2.evaluate(() => { window.__message = null; window.__ollinFrameError = (m) => { window.__message = m.split('\n    in ')[0] } })
    const wantedByField = await phone2.evaluate(() => !!(window.__ollinTextInput && window.__ollinTextInput.wanted))
    const fp2 = await fieldPoint(phone2)
    const session2 = await phone2.context().newCDPSession(phone2)
    await holdTouch(phone2, session2, fp2.x, fp2.y)
    const raised = await phone2.evaluate(() => { const el = document.activeElement; return !!(el && el.isContentEditable) && el.getAttribute('inputmode') === 'text' })
    await session2.send('Input.insertText', { text: 'ab' })
    await phone2.waitForTimeout(150)
    await session2.send('Input.dispatchKeyEvent', { type: 'rawKeyDown', key: 'Enter', code: 'Enter', windowsVirtualKeyCode: 13 })
    await session2.send('Input.dispatchKeyEvent', { type: 'keyUp', key: 'Enter', code: 'Enter', windowsVirtualKeyCode: 13 })
    await phone2.waitForTimeout(300)
    const lowered = await phone2.evaluate(() => !(document.activeElement && document.activeElement.isContentEditable))
    await session2.send('Input.dispatchKeyEvent', { type: 'rawKeyDown', key: 'F1', code: 'F1', windowsVirtualKeyCode: 112 })
    await session2.send('Input.dispatchKeyEvent', { type: 'keyUp', key: 'F1', code: 'F1', windowsVirtualKeyCode: 112 })
    await phone2.waitForTimeout(300)
    const phoneFieldMessage = await phone2.evaluate(() => window.__message)
    const phoneChecks = [
      ['a text field alone makes the page want text (no typed declared)', wantedByField],
      ['tapping the field raised the keyboard', raised],
      ['the text of the keyboard reached the field and return validated it', typeof phoneFieldMessage === 'string' && phoneFieldMessage.endsWith('NAME=ab SEEN=<ab>')],
      ['validating lowered the keyboard', lowered],
    ]
    for (const [name, ok3] of phoneChecks) {
      console.log((ok3 ? 'OK   ' : 'FAIL ') + name)
      if (!ok3) failed = true
    }
    if (!phoneChecks.every((c) => c[1])) console.log('  field message: ' + phoneFieldMessage)

    // The "done" key of a phone's keyboard (or a swipe down) closes it without the engine being told: the edit must end,
    // validated, and the program must hear nothing of the typed text.
    {
      const pg = await (await browser.newContext({ viewport: { width: 390, height: 700 }, hasTouch: true, isMobile: true })).newPage()
      await pg.goto(`http://127.0.0.1:${server.address().port}/index.html#/run${FIELD_TOUCH.replace('/samples/', '/sample/')}`)
      await pg.waitForTimeout(5000)
      await pg.evaluate(() => { window.__message = null; window.__ollinFrameError = (m) => { window.__message = m.split('\n    in ')[0] } })
      const pt = await fieldPoint(pg)
      const sess = await pg.context().newCDPSession(pg)
      await holdTouch(pg, sess, pt.x, pt.y)
      await sess.send('Input.insertText', { text: 'cd' })
      await pg.waitForTimeout(150)
      await pg.evaluate(() => document.activeElement.blur())   // what "done" does
      await pg.waitForTimeout(500)
      await sess.send('Input.dispatchKeyEvent', { type: 'rawKeyDown', key: 'F1', code: 'F1', windowsVirtualKeyCode: 112 })
      await sess.send('Input.dispatchKeyEvent', { type: 'keyUp', key: 'F1', code: 'F1', windowsVirtualKeyCode: 112 })
      await pg.waitForTimeout(300)
      const doneMessage = await pg.evaluate(() => window.__message)
      const doneOk = typeof doneMessage === 'string' && doneMessage.endsWith('NAME=cd SEEN=<cd>')
      console.log((doneOk ? 'OK   ' : 'FAIL ') + 'closing the keyboard validates the field')
      if (!doneOk) {
        failed = true
        console.log('  message: ' + doneMessage)
      }
    }

    // ── the window shrinks while a field is edited (a keyboard that resizes the page) ────────────────
    // Once with gfx.fitArea (the area follows the pane) and once without (the engine scales the canvas to fit the pane).
    for (const [label, url] of [['fitArea', FIELD_FIT], ['scale to fit', FIELD_TOUCH]]) {
      const pg = await (await browser.newContext({ viewport: { width: 390, height: 700 }, hasTouch: true, isMobile: true })).newPage()
      await pg.goto(`http://127.0.0.1:${server.address().port}/index.html#/run${url.replace('/samples/', '/sample/')}`)
      await pg.waitForTimeout(5000)
      const measure = () => pg.evaluate(() => {
        const pane = document.getElementById('output-pane').getBoundingClientRect()
        const cv = document.getElementById('canvas').getBoundingClientRect()
        return { pane: Math.round(pane.height), width: Math.round(pane.width), canvas: Math.round(cv.height), area: window.__ollinRenderH }
      })
      const pt = await fieldPoint(pg)
      const sess = await pg.context().newCDPSession(pg)
      await holdTouch(pg, sess, pt.x, pt.y)
      const before = await measure()
      await pg.setViewportSize({ width: 390, height: 420 })     // what a keyboard that resizes the page does
      await pg.waitForTimeout(800)
      const during = await measure()
      await pg.setViewportSize({ width: 360, height: 420 })     // a window made narrower: that is no keyboard
      await pg.waitForTimeout(800)
      const narrower = await measure()
      await pg.setViewportSize({ width: 390, height: 320 })     // another width and a lower window at once: the page is laid out again under the measure
      await pg.waitForTimeout(1500)
      const covered = await pg.evaluate(() => window.__ollinTextInput.covered())
      await sess.send('Input.dispatchKeyEvent', { type: 'rawKeyDown', key: 'Enter', code: 'Enter', windowsVirtualKeyCode: 13 })
      await sess.send('Input.dispatchKeyEvent', { type: 'keyUp', key: 'Enter', code: 'Enter', windowsVirtualKeyCode: 13 })
      await pg.waitForTimeout(800)
      const after = await measure()
      const shrinkChecks = [
        [`${label}: the pane keeps its size while the field is edited`, during.pane === before.pane],
        [`${label}: the canvas keeps its size while the field is edited`, Math.abs(during.canvas - before.canvas) <= 1],
        [`${label}: the area handed to the engine keeps its size`, during.area === before.area],
        [`${label}: a change of width is followed, the keyboard being up or not`, narrower.width === before.width - 30],
        [`${label}: and no keyboard is taken to cover the canvas because of it`, covered === 0],
        [`${label}: the pane follows the window again once the edit ends`, after.pane < before.pane - 50],
      ]
      for (const [name, ok4] of shrinkChecks) {
        console.log((ok4 ? 'OK   ' : 'FAIL ') + name)
        if (!ok4) failed = true
      }
      if (!shrinkChecks.every((c) => c[1])) console.log('  before ' + JSON.stringify(before) + ' during ' + JSON.stringify(during) + ' narrower ' + JSON.stringify(narrower) + ' covered ' + covered + ' after ' + JSON.stringify(after))
    }

    // ── the keyboard goes while the program keeps the focus: an iPad with a hardware keyboard, which leaves its bar of shortcuts ──
    {
      const pg = await (await browser.newContext({ viewport: { width: 1000, height: 748 }, hasTouch: true })).newPage()
      // Chromium has no system keyboard: the height it takes from the visible area is made up.
      await pg.addInitScript(() => {
        const height = Object.getOwnPropertyDescriptor(VisualViewport.prototype, 'height').get
        Object.defineProperty(VisualViewport.prototype, 'height', { get() { return height.call(this) - (window.__taken || 0) } })
      })
      await pg.goto(`http://127.0.0.1:${server.address().port}/index.html#/run${PROBE_TOUCH.replace('/samples/', '/sample/')}`)
      await pg.waitForTimeout(5000)
      const sess = await pg.context().newCDPSession(pg)
      await holdTouch(pg, sess, 500, 400)
      const take = (px, wait) => pg.evaluate(async ([taken, ms]) => {
        window.__taken = taken
        window.visualViewport.dispatchEvent(new Event('resize'))
        const share = Math.round(window.__ollinTextInput.covered() * 100) + (window.__ollinTextInput.isUp() ? ' up' : '')
        await new Promise((done) => setTimeout(done, ms))
        return share + (document.activeElement && document.activeElement.isContentEditable ? ' focused' : ' free')
      }, [px, wait])
      const seen = []
      // The bar alone, the keyboard, a small move while typing (not followed), then the keyboard gone and the bar that takes its place.
      for (const [px, wait] of [[170, 400], [350, 400], [320, 400], [0, 100], [170, 400]]) seen.push(await take(px, wait))
      const expectedSeen = '23 focused, 47 up focused, 47 up focused, 0 focused, 23 free'
      const goneOk = seen.join(', ') === expectedSeen
      console.log(goneOk ? 'OK   a keyboard that goes gives the focus back, the bar of shortcuts alone does not' : `FAIL a keyboard that goes: got ${seen.join(', ')}, expected ${expectedSeen}`)
      if (!goneOk) failed = true
    }

    // ── the window is resized after a touch, no keyboard having been asked for ───────────────────────
    {
      const pg = await (await browser.newContext({ viewport: { width: 1000, height: 700 }, hasTouch: true })).newPage()
      await pg.goto(`http://127.0.0.1:${server.address().port}/index.html#/run${PROBE.replace('/samples/', '/sample/')}`)
      await pg.waitForTimeout(5000)
      const measure = () => pg.evaluate(() => {
        const pane = document.getElementById('output-pane').getBoundingClientRect()
        const el = document.activeElement
        return { width: Math.round(pane.width), height: Math.round(pane.height), armed: !!(el && el.isContentEditable && el.inputMode === 'none') }
      })
      const sess = await pg.context().newCDPSession(pg)
      await holdTouch(pg, sess, 500, 400)
      const before = await measure()
      await pg.setViewportSize({ width: 1000, height: 500 })
      await pg.waitForTimeout(600)
      const lower = await measure()
      await pg.setViewportSize({ width: 800, height: 500 })
      await pg.waitForTimeout(600)
      const narrower = await measure()
      const resizeOk = before.armed && lower.height === before.height - 200 && narrower.width === before.width - 200
      console.log((resizeOk ? 'OK   ' : 'FAIL ') + 'a touched program that asked for no keyboard follows the window')
      if (!resizeOk) {
        failed = true
        console.log('  before ' + JSON.stringify(before) + ' lower ' + JSON.stringify(lower) + ' narrower ' + JSON.stringify(narrower))
      }
    }
  } catch (e) {
    console.log('FAIL', e.message)
    failed = true
  }
  await browser.close()
  server.close()
  process.exit(failed ? 1 : 0)
})
