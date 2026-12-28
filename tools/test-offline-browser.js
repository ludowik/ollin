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
  check('without the other examples', one.paths.some((p) => p.startsWith('samples/earth')), false)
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
  check('nothing new to keep is not a failure', (await keep(null)).last, 'ready')

  await browser.close()
  process.exit(failed() ? 1 : 0)
})()
