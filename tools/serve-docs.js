// The static server of docs/ that the by-hand browser tools share (test-file-browser, test-keyboard-browser,
// test-https-browser, gen_sample_icons): one table of types, one 404, and no caching, so a tool that forgets a type or
// a rule is not the one that finds out. `inMemory` maps a URL path to [content type, body] for the programs and the
// data a test serves without adding a file to docs/. Returns the server, not yet listening.
const http = require('http')
const crypto = require('crypto')
const fs = require('fs')
const path = require('path')

const DOCS = path.join(__dirname, '..', 'docs')
const MIME = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.json': 'application/json',
               '.wasm': 'application/wasm', '.svg': 'image/svg+xml', '.png': 'image/png', '.ol': 'text/plain',
               '.glb': 'model/gltf-binary', '.obj': 'text/plain', '.webmanifest': 'application/json' }

function serveDocs(inMemory = {}) {
  return http.createServer((req, res) => {
    let url = decodeURIComponent(req.url.split('?')[0])
    if (inMemory[url]) {
      res.writeHead(200, { 'content-type': inMemory[url][0], 'cache-control': 'no-store' })
      return res.end(inMemory[url][1])
    }
    if (url.endsWith('/')) url += 'index.html'
    fs.readFile(path.join(DOCS, url), (err, data) => {
      if (err) {
        res.writeHead(404)
        return res.end()
      }
      const etag = `"${crypto.createHash('sha1').update(data).digest('hex')}"`      // as GitHub Pages does: the service worker reads it
      res.writeHead(200, { 'content-type': MIME[path.extname(url)] || 'application/octet-stream', 'cache-control': 'no-store', etag })
      res.end(data)
    })
  })
}

// What Chromium needs to draw without a graphics card, in a container.
const CHROMIUM_ARGS = ['--use-gl=angle', '--use-angle=swiftshader', '--no-sandbox']

// The checks of a browser test: `check(name, got, want)` prints one, and `failed()` says whether one failed.
function checker() {
  let bad = false
  const check = (name, got, want) => {
    const ok = got === want
    console.log((ok ? 'OK   ' : 'FAIL ') + name + (ok ? '' : `\n     expected: ${want}\n     got:      ${got}`))
    if (!ok) bad = true
  }
  return { check, failed: () => bad }
}

// From now on, window.__message is what stopped the program on the page, without the trace of the calls.
const keepFrameError = (page) => page.evaluate(() => {
  window.__message = null
  window.__ollinFrameError = (m) => { window.__message = m.split('\n    in ')[0] }
})

module.exports = { serveDocs, checker, keepFrameError, CHROMIUM_ARGS }
