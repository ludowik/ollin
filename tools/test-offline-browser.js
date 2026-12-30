// The site without a network, by hand: NODE_PATH=$(npm root -g) node tools/test-offline-browser.js
// It opens the site, lets it keep what an installed app keeps, stops the server, and opens it again. (the changes under docs/ staged first)
const { chromium } = require('playwright')
const { execSync } = require('child_process')
const path = require('path')
const { serveDocs, checker, CHROMIUM_ARGS } = require('./serve-docs')

const { check, failed } = checker()
const ROM = 'tetris-attack-usa-europe-rev-1-sgb-enhanced.gb'

;(async () => {
  execSync('bash tools/gen-offline-list.sh', { cwd: path.join(__dirname, '..') })
  let server = serveDocs()
  await new Promise((r) => server.listen(0, r))
  const port = server.address().port
  const base = `http://localhost:${port}/`
  const browser = await chromium.launch({ args: CHROMIUM_ARGS })
  const context = await browser.newContext()
  const page = await context.newPage()
  await page.goto(base)
  await page.waitForSelector('.tile')
  await page.evaluate(() => navigator.serviceWorker.ready)
  const rewritten = (tag) => page.evaluate(async (tag) => {
    const url = new URL('grammar.ebnf', location.href).href
    const etag = tag || (await fetch(url)).headers.get('etag')
    const seen = await caches.open('ollin-seen')
    await new Promise((r) => setTimeout(r, 500))
    await seen.put(url, new Response('mark', { headers: { etag } }))
    await fetch(url)
    await new Promise((r) => setTimeout(r, 500))
    return await (await seen.match(url)).text() !== 'mark'
  }, tag)
  check('a file that has not changed is not written again', await rewritten(), false)
  check('one that has changed is', await rewritten('"old"'), true)

  const keep = (file) => page.evaluate(async (file) => {
    const { keepOffline } = await import('./lib/pg-offline.js?v=test')
    let last
    await keepOffline(file, (s) => { last = s })
    const index = await (await (await caches.open('ollin-kept')).match('kept-index'))?.json() || {}
    return { last, paths: Object.keys(index) }
  }, file)

  const one = await keep('tetris/tetris.ol')
  check('one example is kept', one.last, 'ready')
  check('with the engine', one.paths.includes('wasm/ollin.wasm'), true)
  check('without the other examples', one.paths.some((p) => p.endsWith('earth_day.jpg')), false)
  // Two apps at once, on copies that start empty again.
  await page.evaluate(async () => { for (const name of await caches.keys()) await caches.delete(name) })
  const both = await Promise.all([keep('model_3d/model_3d.ol'), keep('tetris/tetris.ol')])
  const orphans = await page.evaluate(async () => {
    const kept = await caches.open('ollin-kept')
    const index = await (await kept.match('kept-index')).json()
    const base = new URL('.', location.href).href
    return (await kept.keys()).filter((r) => !index[r.url.slice(base.length)] && !/kept-(index|for)/.test(r.url)).length
  })
  check('two apps at once lose nothing', both.map((b) => b.last).join() + orphans, 'ready,ready0')
  const all = await keep(null)
  check('the site is kept', all.last, 'ready')
  check('without the games of the emulators', all.paths.some((p) => p.includes('/games/')), false)
  // A synchronous read, as file.read makes: what it brought is remembered.
  const read = () => page.evaluate(async (rom) => {
    const run = await import('./lib/pg-run.js?v=test')
    try { await run.fetchSample('gameboy/gameboy.ol', 'test') } catch (_) {}
    await run.preloadProgramAssets({}, '', 'test', 'gameboy/gameboy.ol')
    const bytes = window.__ollinFetchFile('games/' + rom)
    await new Promise((r) => setTimeout(r, 1000))
    return bytes ? bytes.length : 0
  }, ROM)
  const size = await read()
  check('a game is read', size > 1000, true)

  // An example and a project as apps of their own, from the run bar. The database of an app of iOS is empty: here, that of another context.
  const manifest = (p) => p.evaluate(async () => (await fetch(document.querySelector('link[rel=manifest]').href)).json())
  const install = async (hash) => {
    await page.goto('about:blank')
    await page.goto(base + hash)
    await page.waitForFunction(() => document.getElementById('canvas').style.display === 'block', null, { timeout: 20000 })
    if (!await page.locator('#install-link').isVisible()) await page.click('#unfold')
    await page.click('#install-link')
    await page.waitForFunction(() => document.getElementById('go-btn')?.textContent === 'Touch to play' && document.title !== 'Ollin')
  }
  await install('#/run/sample/tetris/tetris.ol')
  check('the name of the example', (await manifest(page)).name, 'Tetris')
  check('the way to install is told', await page.locator('#gate-hint').isVisible() || await page.locator('#install-btn').isVisible(), true)
  if (process.argv[2]) await page.screenshot({ path: process.argv[2] + '/gate.png' })
  await page.click('#back-btn')
  await page.waitForSelector('#install-link', { state: 'attached' })
  check('back leads to the program', new URL(page.url()).hash, '#/run/sample/tetris/tetris.ol')

  await page.evaluate(async () => {
    const Store = await (await import('./lib/pg-provider.js?v=test')).getProvider('test')
    await Store.init()
    const p = await Store.createProject('Untitled')
    p.files = { [p.entry]: 'import "part.ol"\nfunc setup()\n  gfx.canvas(200, 200, title())\nend\nfunc draw()\n  gfx.clear(Color(1, 0, 0))\nend\n',
                'part.ol': 'func title()\n  return "é"\nend\n' }
    p.resources = { 'capture-20260101-101010.png': { b64: 'AAAA', ext: 'png' } }
    await Store.saveProject(p)
    Store.setActiveId(p.id)
  })
  await install('#/run')
  const app = await manifest(page)
  check('the name of the project', app.name, 'Untitled')
  const other = await (await browser.newContext({ hasTouch: true, viewport: { width: 390, height: 844 } })).newPage()
  await other.goto(app.start_url)
  await other.waitForFunction(() => document.getElementById('go-btn')?.textContent === 'Touch to play')
  check('the project is found where the database is empty', await other.textContent('#gate-title'), 'Untitled')
  await other.click('#go-btn')
  await other.waitForFunction(() => document.getElementById('canvas').style.display === 'block', null, { timeout: 20000 })
  check('and it runs', await other.locator('#fail').isVisible(), false)
  const found = (p, start) => p.evaluate(async (start) => {
    const App = await import('./lib/pg-app.js?v=test')
    const Store = await (await import('./lib/pg-provider.js?v=test')).getProvider('test')
    const project = await App.projectOfAnchor(new URL(start).hash.slice('#/play/'.length), Store)
    return project ? project.name + ' ' + Object.keys(project.files).includes('part.ol') : 'none'
  }, start)
  check('not another project of the same name', await other.evaluate(async () => {
    const Store = await (await import('./lib/pg-provider.js?v=test')).getProvider('test')
    await Store.init()
    return (await Store.listProjects()).map((p) => p.id).join()
  }) + ' ' + await found(other, app.start_url), 'untitled Untitled true')
  await page.evaluate(async () => {
    const Store = await (await import('./lib/pg-provider.js?v=test')).getProvider('test')
    await Store.renameProject(Store.getActiveId(), 'Renamed')
  })
  check('a renamed project is followed', await found(page, app.start_url), 'Renamed true')
  await other.goto('about:blank')
  await other.goto(base + '#/run/sample/tetris/tetris.ol')
  await other.waitForSelector('#bar')
  check('the bar holds on a phone', await other.evaluate(() => { const b = document.getElementById('bar'); return b.scrollWidth <= b.clientWidth }), true)
  if (process.argv[2]) await other.screenshot({ path: process.argv[2] + '/bar.png' })

  server.closeAllConnections()
  await new Promise((r) => server.close(r))
  await page.goto('about:blank')
  await page.goto(base)
  await page.waitForSelector('.tile')
  check('the home screen opens without a server', await page.locator('.tile').count() > 30, true)
  await page.evaluate(() => { location.hash = '#/run/sample/tetris/tetris.ol' })
  await page.waitForFunction(() => document.getElementById('canvas').style.display === 'block', null, { timeout: 20000 })
  check('an example runs without a server', true, true)
  await page.goto('about:blank')
  await page.goto(base + '#/playground/sample/game_of_life.ol')
  await page.waitForFunction(() => document.querySelectorAll('.cm-line').length > 5, null, { timeout: 15000 }).catch(() => {})
  check('the editor opens without a server', await page.locator('.cm-line').count() > 5, true)
  check('a game already opened is read without a server', await read(), size)
  check('an app never complete does not say it is', (await keep('earth/earth.ol')).last, 'missing')
  check('nothing new to keep is not a failure', (await keep(null)).last, 'ready')

  await browser.close()
  process.exit(failed() ? 1 : 0)
})()
