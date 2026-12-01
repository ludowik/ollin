// The static server of docs/ that the by-hand browser tools share (test-file-browser, test-keyboard-browser,
// test-https-browser, gen_sample_icons): one table of types, one 404, and no caching, so a tool that forgets a type or
// a rule is not the one that finds out. `inMemory` maps a URL path to [content type, body] for the programs and the
// data a test serves without adding a file to docs/. Returns the server, not yet listening.
const http = require('http')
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
      res.writeHead(200, { 'content-type': MIME[path.extname(url)] || 'application/octet-stream', 'cache-control': 'no-store' })
      res.end(data)
    })
  })
}

module.exports = { serveDocs }
