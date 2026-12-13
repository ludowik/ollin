// Tries the file module against the WASM engine in Chromium.
//  - A data file a program names (a literal "…bin" in its code) is downloaded beside the program, like a model or a picture,
//    and file.read gives its bytes exactly: every value 0..255 and a NUL, nothing converted. The file is served from memory
//    with a plain Content-Type, so the check is also that no text decoding has touched it.
//  - A file the program does not write out whole (the name is built when it runs, as a menu of ROMs builds it) is fetched when it is read, from beside the program,
//    and a second read of it does not ask the server again.
//  - A file uploaded through the playground's Resources picker (any extension) reaches file.read, and is the project's
//    own resource.
//  - The picker refuses a resource named like a source file or the manifest (it would come back from a sync as one).
//  - What one program was given — data file, picture, model — the next does not see: a sample run afterwards in the same page finds nothing, and neither does
//    an example of the tutorial (the tutorial runs a program without going through a project).
// By hand, like test-https-browser.js (no browser in tests/run.sh):  NODE_PATH=$(npm root -g) node tools/test-file-browser.js
// The programs and the data are served from memory, so nothing is added to docs/samples.
const { chromium } = require('playwright')
const { serveDocs } = require('./serve-docs')

// Every byte once, then a NUL and 0xFF again: a text decoding would change the high ones, and a C string would stop at the NUL.
const DATA = Buffer.from([...Array(256).keys(), 0, 255])
const SUM = DATA.reduce((a, b) => a + b, 0)

// Reads the file and reports on a click (the harness reads the message of the frame error).
const program = (name) => `
global report = ""
func setup()
    var bytes = file.read("${name}")
    var sum = 0
    for b in bytes do
        sum += b
    end
    report = "N=" + #bytes + " SUM=" + sum + " FIRST=" + bytes[1] + " HIGH=" + bytes[256] + " LAST=" + bytes[#bytes]
end
func mouse.pressed(x, y)
    assert(false, report)
end
func draw()
    gfx.clear(palette.BLACK)
end
`
// What a program can load, reported on a click: the data file, a picture and a model (the last two need the canvas first).
const loads = `
global report = ""
func found(f)
    var ok = true
    try
        f()
    catch e
        ok = false
    end
    return ok
end
func setup()
    gfx.canvas(64, 64)
    report = "EXISTS=" + file.exists("bios.bin") + " IMG=" + found(func() image.load("dot.png") end) + " OBJ=" + found(func() gfx.model("dot.obj") end)
end
func mouse.pressed(x, y)
    assert(false, report)
end
func draw()
    gfx.clear(palette.BLACK)
end
`
const DOT_PNG = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==', 'base64')
const DOT_OBJ = Buffer.from('v 0 0 0\nv 1 0 0\nv 0 1 0\nf 1 2 3\n')
// A program that does its reading in setup() and reports on a click what `setup` put into `report`.
const probeProgram = (setupBody) => `
global report = ""
func setup()
${setupBody}
end
func mouse.pressed(x, y)
    assert(false, report)
end
func draw()
    gfx.clear(palette.BLACK)
end
`
// The name is built at run time, so the page cannot know it from the code: the engine asks for it when it reads it.
const lazy = probeProgram(`    var name = "_file_" + "lazy" + ".bin"
    var first = file.read(name)
    var second = file.read(name)
    report = "N=" + #first + " SAME=" + (#second == #first) + " LAST=" + first[#first] + " MISSING=" + file.exists("_file_" + "nothing.bin")`)
const lazyProject = probeProgram('    report = "EXISTS=" + file.exists("_file_" + "lazy.bin")')
const PROBE = '/samples/_file_probe.ol'
const ABSENT = '/samples/_file_absent.ol'
const LAZY = '/samples/_file_lazy.ol'

const server = serveDocs({
  [PROBE]: ['text/plain', 'var gone = "_file_gone.bin"    ## a name that comes from nowhere must not stop the preloading of the others\n' + program('_file_probe.bin')],
  [ABSENT]: ['text/plain', loads],
  [LAZY]: ['text/plain', lazy],
  '/samples/_file_lazy.bin': ['application/octet-stream', DATA],
  '/samples/_file_probe.bin': ['application/octet-stream', DATA],
})

const expected = `N=258 SUM=${SUM} FIRST=0 HIGH=255 LAST=255`

server.listen(0, '127.0.0.1', async () => {
  const base = `http://127.0.0.1:${server.address().port}/index.html`
  const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--no-sandbox'] })
  let failed = false
  const check = (name, got, want) => {
    const ok = got === want
    console.log((ok ? 'OK   ' : 'FAIL ') + name + (ok ? '' : `\n     expected: ${want}\n     got:      ${got}`))
    if (!ok) failed = true
  }
  const hook = (page) => page.evaluate(() => { window.__message = null; window.__ollinFrameError = (m) => { window.__message = m } })
  const message = async (page) => {
    await page.waitForSelector('#canvas', { state: 'visible', timeout: 30000 })
    await page.locator('#canvas').click({ delay: 150 })
    await page.waitForTimeout(400)
    const m = await page.evaluate(() => window.__message)
    return m && m.replace(/^.*?: /, '')
  }
  try {
    const page = await (await browser.newContext({ viewport: { width: 900, height: 600 } })).newPage()

    // 1. A sample: the data file is found beside the program and handed over before the run.
    const pageErrors = []
    page.on('pageerror', (e) => pageErrors.push(e.message))
    await page.goto(`${base}#/run${PROBE.replace('/samples/', '/sample/')}`)
    await page.waitForTimeout(5000)
    await hook(page)
    check('a data file beside a sample reaches file.read, byte for byte', await message(page), expected)
    check('and a file the code names that is not there is no error of the page', pageErrors.join('; '), '')

    // 1b. A name built at run time is not in the code, so it is not preloaded: the engine asks the page for it, once.
    const lz = await (await browser.newContext({ viewport: { width: 900, height: 600 } })).newPage()
    let lazyRequests = 0
    lz.on('request', (r) => { if (r.url().includes('_file_lazy.bin')) lazyRequests++ })
    await lz.goto(`${base}#/run${LAZY.replace('/samples/', '/sample/')}`)
    await lz.waitForTimeout(5000)
    await hook(lz)
    check('a file whose name is built when the program runs is fetched when it is read', await message(lz), 'N=258 SAME=true LAST=255 MISSING=false')
    check('and asked of the server once, for two reads', lazyRequests, 1)

    // 1c. The reader belongs to the example: a project run afterwards on the same page must not find the example's file.
    await lz.goto(`${base}#/playground`)
    await lz.waitForFunction(() => window.__ollinView, null, { timeout: 20000 })
    await lz.waitForSelector('#run-btn:not([disabled])', { timeout: 30000 })
    await lz.waitForTimeout(1500)   // the editor takes its project after the button enables
    await lz.evaluate((code) => {
      const v = window.__ollinView
      v.dispatch({ changes: { from: 0, to: v.state.doc.length, insert: code } })
    }, lazyProject)
    await lz.click('#run-btn')
    await lz.waitForTimeout(5000)
    await hook(lz)
    check('a project run after an example does not read the example\'s files', await message(lz), 'EXISTS=false')

    // 2. A file uploaded through the playground's picker, whatever its extension, is a resource of the project.
    // A page of its own: the playground's run must start from a fresh engine, as a visitor's does.
    const pg = await (await browser.newContext({ viewport: { width: 900, height: 600 } })).newPage()
    await pg.goto(`${base}#/playground`)
    await pg.waitForFunction(() => window.__ollinView, null, { timeout: 20000 })
    // The picker does nothing until the playground has its project: wait for the run button, which enables with it.
    await pg.waitForSelector('#run-btn:not([disabled])', { timeout: 30000 })
    await pg.setInputFiles('#img-file-input', { name: 'bios.bin', mimeType: 'application/octet-stream', buffer: DATA })
    // The picker reads the file asynchronously: the run must wait until the resource is the project's.
    await pg.waitForFunction(() => (document.getElementById('res-list')?.textContent || '').includes('bios.bin'), null, { timeout: 20000 })
    await pg.evaluate((code) => {
      const v = window.__ollinView
      v.dispatch({ changes: { from: 0, to: v.state.doc.length, insert: code } })
    }, program('bios.bin'))
    await pg.click('#run-btn')
    await pg.waitForTimeout(5000)
    await hook(pg)
    check('a file picked in the playground reaches file.read', await message(pg), expected)

    // A resource called like a source file would come back from a sync as a source: the picker refuses it.
    let refusal = ''
    pg.once('dialog', (d) => { refusal = d.message(); d.dismiss() })
    await pg.setInputFiles('#img-file-input', { name: 'data.ol', mimeType: 'text/plain', buffer: Buffer.from('print(1)') })
    await pg.waitForTimeout(500)
    check('a resource named like a source file is refused', refusal.includes('"data.ol" cannot be a resource') && !(await pg.evaluate(() => (document.getElementById('res-list')?.textContent || '').includes('data.ol'))) ? 'refused' : refusal || 'accepted', 'refused')

    // The pictures and the models of a project are preloaded like the data files, and emptied with them (checked below).
    await pg.setInputFiles('#img-file-input', [{ name: 'dot.png', mimeType: 'image/png', buffer: DOT_PNG }, { name: 'dot.obj', mimeType: 'text/plain', buffer: DOT_OBJ }])
    await pg.waitForFunction(() => { const t = document.getElementById('res-list')?.textContent || ''; return t.includes('dot.png') && t.includes('dot.obj') }, null, { timeout: 20000 })
    await pg.evaluate((code) => {
      const v = window.__ollinView
      v.dispatch({ changes: { from: 0, to: v.state.doc.length, insert: code } })
    }, loads)
    await pg.click('#run-btn')   // the button is also the stop button: the program of the previous step is still running
    await pg.waitForTimeout(500)
    await pg.click('#run-btn')
    await pg.waitForTimeout(4000)
    await hook(pg)
    check('a picture and a model picked in the playground load', await message(pg), 'EXISTS=true IMG=true OBJ=true')

    // 3. The tutorial runs its examples on the same engine and does not go through a project (it comes right after the playground's run: a sample run in between would empty the table itself): it must not see the file either.
    // The example of the file module asks for bios.bin and prints what it finds.
    await pg.evaluate(() => { location.hash = '#/tutorial/file' })
    await pg.waitForSelector('#file .code-btn.run', { state: 'attached', timeout: 20000 })
    await pg.evaluate(() => document.querySelector('#file .code-btn.run').click())   // the buttons only show on hover
    await pg.waitForTimeout(1500)
    const shown = await pg.evaluate(() => document.querySelector('#file .inline-output')?.textContent || '')
    check('an example of the tutorial does not see the file the project was given', shown.trim(), 'put bios.bin beside the program')
    // 4. What that program was given is gone for the next one: a sample run next, in the SAME page (one shared engine),
    // finds nothing of the project's upload.
    await pg.evaluate((hash) => { location.hash = hash }, `#/run${ABSENT.replace('/samples/', '/sample/')}`)
    await pg.waitForTimeout(5000)
    await hook(pg)
    check('a program does not see the file, the picture or the model the previous one was given', await message(pg), 'EXISTS=false IMG=false OBJ=false')
  } catch (e) {
    console.log('FAIL ' + e.message)
    failed = true
  } finally {
    await browser.close()
    server.close()
    process.exit(failed ? 1 : 0)
  }
})
