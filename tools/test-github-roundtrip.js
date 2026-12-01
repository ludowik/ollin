// Pushes a project to a FAKE GitHub (an in-memory Git Data API) and pulls it back, to check that every file comes back as
// it left: the sources as text, and the resources — a picture, a model, a ROM holding every byte value — byte for byte,
// still resources. Decoding a resource as UTF-8 text on the way back altered every binary it did not know by name.
// By hand, like the browser tools (the suite has no JavaScript runner):  node tools/test-github-roundtrip.js
const crypto = require('crypto')
const path = require('path')
const { pathToFileURL } = require('url')

// ── the fake GitHub: one repository, one branch, blobs and trees by hash ──────────────────────────────────────────
const blobs = new Map()     // sha -> Buffer
let head = { commit: 'c0', tree: new Map() }   // path -> blob sha
const commits = new Map([['c0', head.tree]])
const sha = (buf) => crypto.createHash('sha1').update(buf).digest('hex')
const treeSha = (entries) => sha(Buffer.from([...entries].sort().join('\n')))

function folders(tree) {
  const out = new Map()
  for (const [p, s] of tree) {
    const top = p.split('/')[0]
    if (p.includes('/')) out.set(top, (out.get(top) || []).concat([p + ':' + s]))
  }
  return [...out].map(([name, list]) => ({ path: name, type: 'tree', sha: treeSha(list) }))
}

function reply(status, body) {
  return { ok: status < 300, status, json: async () => body }
}

globalThis.localStorage = { _m: new Map(), getItem(k) { return this._m.get(k) ?? null }, setItem(k, v) { this._m.set(k, String(v)) }, removeItem(k) { this._m.delete(k) } }
globalThis.fetch = async (url, opts = {}) => {
  const u = url.replace('https://api.github.com', '')
  const method = opts.method || 'GET'
  const body = opts.body ? JSON.parse(opts.body) : null
  let m
  if (u === '/user') return reply(200, { login: 'tester' })
  if (u === '/repos/tester/projects') return reply(200, { default_branch: 'main' })
  if (u === '/repos/tester/projects/git/ref/heads/main') return reply(200, { object: { sha: head.commit } })
  if ((m = u.match(/\/git\/commits\/(\w+)$/)) && method === 'GET') return reply(200, { tree: { sha: 't-' + m[1] } })
  if (u.endsWith('/git/trees/main?recursive=1')) {
    return reply(200, { tree: [...head.tree].map(([p, s]) => ({ path: p, type: 'blob', mode: '100644', sha: s })) })
  }
  if (u.endsWith('/git/trees/main')) return reply(200, { tree: folders(head.tree) })
  if (u.endsWith('/git/blobs') && method === 'POST') {
    const data = body.encoding === 'base64' ? Buffer.from(body.content, 'base64') : Buffer.from(body.content, 'utf-8')
    const s = sha(data)
    blobs.set(s, data)
    return reply(201, { sha: s })
  }
  if ((m = u.match(/\/git\/blobs\/(\w+)$/))) {
    // GitHub wraps its base64 every 60 characters.
    return reply(200, { encoding: 'base64', content: blobs.get(m[1]).toString('base64').replace(/(.{60})/g, '$1\n') })
  }
  if (u.endsWith('/git/trees') && method === 'POST') {
    const next = new Map(head.tree)
    for (const e of body.tree) {
      if (e.sha === null) next.delete(e.path)
      else next.set(e.path, e.sha)
    }
    const id = 'n' + commits.size
    commits.set(id, next)
    return reply(201, { sha: id, tree: folders(next) })
  }
  if (u.endsWith('/git/commits') && method === 'POST') return reply(201, { sha: body.tree })
  if (u.endsWith('/git/refs/heads/main') && method === 'PATCH') {
    head = { commit: body.sha, tree: commits.get(body.sha) }
    return reply(200, {})
  }
  return reply(404, { message: 'not found: ' + method + ' ' + u })
}

// ── the project ───────────────────────────────────────────────────────────────────────────────────────────────────
const everyByte = Buffer.from([...Array(256).keys(), 0, 255, 13, 10, 0xC3, 0x28])   // an invalid UTF-8 sequence among them
const b64 = (buf) => buf.toString('base64')
const project = {
  id: 'rom-box', name: 'ROM box',
  files: { 'main.ol': 'print("café")\n', 'ollin.project.json': '{"name":"ROM box","entry":"main.ol"}' },
  resources: {
    'bios.bin': { b64: b64(everyByte), ext: 'bin' },
    'game.rom': { b64: b64(everyByte.subarray(7)), ext: 'rom' },
    'noext': { b64: b64(everyByte), ext: 'noext' },
    'ship.glb': { b64: b64(everyByte.subarray(3, 90)), ext: 'glb' },
    'logo.png': { b64: b64(Buffer.from([0x89, 0x50, 0x4E, 0x47, 0, 255])), ext: 'png' },
    // Resources that LOOK like text: what makes a file a source is the role it was pushed in, not its extension.
    'level.txt': { b64: b64(Buffer.from([0x31, 0xFF, 0xFE, 0x0A])), ext: 'txt' },
    'map.json': { b64: b64(Buffer.from('{"w":3}\n')), ext: 'json' },
    'notes.md': { b64: b64(Buffer.from('# caf\u00e9 \xff')), ext: 'md' },
  },
}

;(async () => {
  const gh = await import(pathToFileURL(path.join(__dirname, '..', 'docs', 'lib', 'pg-github.js')).href)
  gh.setToken('x')
  gh.setRepo('tester/projects')
  await gh.pushProject(project, 'test')
  const back = await gh.pullProject('rom-box')
  let failed = false
  const check = (name, ok) => {
    console.log((ok ? 'OK   ' : 'FAIL ') + name)
    if (!ok) failed = true
  }
  check('the source comes back as text, accents included', back.files['main.ol'] === project.files['main.ol'])
  check('the manifest comes back as a file', back.files['ollin.project.json'] === project.files['ollin.project.json'])
  for (const name in project.resources) {
    const r = back.resources[name]
    check(name + ' comes back as a resource, byte for byte', !!r && r.b64 === project.resources[name].b64 && !(name in back.files))
  }
  check('nothing else came back', Object.keys(back.files).length === 2 && Object.keys(back.resources).length === 8)
  process.exit(failed ? 1 : 0)
})().catch((e) => { console.log('FAIL ' + e.message); process.exit(1) })
