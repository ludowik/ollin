// Tries the `data` module's storage on the web (docs/lib/pg-data.js) in Chromium: what one run writes the next one reads,
// in a page of its own and by a restart in place; the data that was in localStorage is moved, and what is already in
// the database wins over it; more than the few megabytes of localStorage are kept; each program has its own data, and
// all have the shared one; a write that fails is said.
// By hand, like test-file-browser.js (no browser in tests/run.sh):  NODE_PATH=$(npm root -g) node tools/test-data-browser.js
const { chromium } = require('playwright')
const { serveDocs } = require('./serve-docs')

const TRICKY = `"a" + string.fromCode(34) + string.fromCode(92) + string.fromCode(10) + string.fromCode(1) + string.fromCode(8) + string.fromCode(12) + string.fromCode(0) + "é€😀z"`
const programs = {
  _data_write: `
data.set("text", ${TRICKY})
data.set("list", [1, 2.5, true, {deep: ["é"]}])
data.set("gone", 1)
data.delete("gone")
data.set("runs", data.get("runs", 0) + 1)
data.shared.set("name", "shared by all")
print("written {data.get("runs")}")`,
  _data_read: `
print("empty={#data.keys()} shared={data.shared.get("name")}")`,
  _data_old: `
print("best={data.get("best")} text={data.get("text") == ${TRICKY.replace(' + string.fromCode(0)', '')}} count={data.get("count")} keys={data.keys().join(",")}")
data.set("count", data.get("count", 0) + 1)`,
  _data_big: `
var part = "0123456789abcdef".repeat(65536)
for i = 1, 12 do
    data.set("big {i}", part + i)
end
print("done")`,
  _data_clear: `
data.set("x", 1)
data.clear()
data.set("y", 2)
print("cleared")`,
}
const readBack = `
print("text={data.get("text") == ${TRICKY}} list={data.get("list")[4].deep[1]} keys={data.keys().join(",")} runs={data.get("runs")}")`

const files = {}
for (const name in programs) files[`/samples/${name}.ol`] = ['text/plain', programs[name]]
const server = serveDocs(files)

server.listen(0, '127.0.0.1', async () => {
  const base = `http://127.0.0.1:${server.address().port}/index.html`
  const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--no-sandbox'] })
  let failed = false
  const check = (name, got, want) => {
    const ok = got === want
    console.log((ok ? 'OK   ' : 'FAIL ') + name + (ok ? '' : `\n     expected: ${want}\n     got:      ${got}`))
    if (!ok) failed = true
  }
  const visitor = () => browser.newContext({ viewport: { width: 900, height: 600 } })
  // Runs a program in a new page of the visitor and gives what it printed.
  const run = async (who, name, code) => {
    if (code) files[`/samples/${name}.ol`][1] = code
    const page = await who.newPage()
    page.on('pageerror', (e) => check('no error of the page', e.message, ''))
    await page.goto(`${base}#/run/sample/${name}.ol`)
    await page.waitForSelector('#out.ok, #out.err', { timeout: 30000 })
    await page.waitForTimeout(300)
    return page
  }
  const printed = async (page) => (await page.textContent('#out')).trim()
  try {
    const who = await visitor()
    const first = await run(who, '_data_write')
    check('a program writes', await printed(first), 'written 1')
    await first.click('#relaunch-btn')
    await first.waitForFunction(() => document.getElementById('out').textContent.includes('written 2'), null, { timeout: 5000 }).catch(() => {})
    check('a restart in place reads what the run before wrote', await printed(first), 'written 2')
    await first.waitForTimeout(300)
    check('and nothing goes to localStorage', await first.evaluate(() => Object.keys(localStorage).filter((k) => k.startsWith('ollin-data:')).join()), '')
    check('a new page reads it back, any character', await printed(await run(who, '_data_write', readBack)), 'text=true list=é keys=list,runs,text runs=2')
    check('another program has only the shared data', await printed(await run(who, '_data_read')), 'empty=0 shared=shared by all')
    await run(who, '_data_clear')
    check('clear, then a write', await printed(await run(who, '_data_clear', 'print(data.keys().join(","))')), 'y')

    // What an earlier version of the site left, written as its engine did.
    const old = await visitor()
    await old.addInitScript(() => {
      if (sessionStorage.getItem('seeded')) return
      sessionStorage.setItem('seeded', '1')
      localStorage.setItem('ollin-data:p:sample:_data_old.ol',
        '{"best":"i42","count":"i1","text":"sa\\"\\\\\\n\\u0001\\u0008\\u000cé€😀z"}')
    })
    const moved = await run(old, '_data_old')
    check('the data of localStorage is moved', await printed(moved), 'best=42 text=true count=1 keys=best,count,text')
    check('and removed from there', await moved.evaluate(() => Object.keys(localStorage).filter((k) => k.startsWith('ollin-data:')).join()), '')
    check('what the database already has is not overwritten', await printed(await run(old, '_data_old')), 'best=42 text=true count=2 keys=best,count,text')

    const big = await run(who, '_data_big')
    await big.waitForTimeout(1500)
    check('12 MB are kept', (await printed(await run(who, '_data_big', `print(data.keys().join(","))`))).split(',').length, 12)

    // The browser has no room left: said once, and the program goes on.
    const full = await visitor()
    await full.addInitScript(() => {
      IDBObjectStore.prototype.put = () => { throw new DOMException('full', 'QuotaExceededError') }
    })
    const refused = await run(full, '_data_clear', programs._data_clear)
    check('a write that fails is said', await refused.textContent('#thumb-notice').catch(() => ''), 'Not saved: the browser has no room left')
    check('and the program runs', await printed(refused), 'cleared')
  } catch (e) {
    check('the harness ran to its end', String(e), '')
  }
  await browser.close()
  server.close()
  process.exit(failed ? 1 : 0)
})
