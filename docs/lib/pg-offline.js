// What an installed app keeps for use without a network (the service worker, sw.js, answers with it). offline.json lists every
// file of the site with a digest of its content, that of git; it is written by tools/gen-offline-list.sh at each commit.
//
// The files of a new deployment are gathered apart and put in place together, once they are all there: an interrupted download goes on
// at the next launch, and the copies are never a mix of two versions.
const KEPT = 'ollin-kept'
const SEEN = 'ollin-seen'
const NEXT = 'ollin-next'
const INDEX = 'kept-index'     // in KEPT, { path: digest }
const AT_ONCE = 4

// The games of the emulators are most of the weight of the site: they are kept once opened, or with the emulator installed as an app.
const wholeSite = (path) => !/\/(games|testroms)\/|_test\.ol$|\.md$/.test(path)

// One example: the application, the shared libraries, the folder of the example, and every source: one example may import another's.
// A project ('') brings its own files with it: the application is enough.
const oneApp = (file) => {
  const folder = file.includes('/') ? file.slice(0, file.indexOf('/') + 1) : file
  return (path) => !/^wasm\/ollin-debug|^data\/|_test\.ol$|\.md$/.test(path) &&
    (!path.startsWith('samples/') || file && (path === 'samples/index.json' || path.startsWith('samples/lib/') || path.endsWith('.ol') || path.startsWith('samples/' + folder)))
}

async function digestOf(bytes) {
  const head = new TextEncoder().encode('blob ' + bytes.length + '\0')
  const all = new Uint8Array(head.length + bytes.length)
  all.set(head)
  all.set(bytes, head.length)
  const sha = new Uint8Array(await crypto.subtle.digest('SHA-1', all))
  return [...sha].map((b) => b.toString(16).padStart(2, '0')).join('').slice(0, 12)
}

// Keeps the site (null), or the app of an example or of a project. `tell(state)`: 'ready', 'missing' (it will go on at the next launch), or a percentage.
export async function keepOffline(file, tell) {
  const wanted = file === null ? wholeSite : oneApp(file)
  const at = (path) => new URL(path, document.baseURI.replace(/[?#].*$/, '')).href
  const kept = await caches.open(KEPT)
  const stored = await kept.match(at(INDEX))
  const index = stored ? await stored.json() : {}
  let list
  try {
    list = await (await fetch(at('offline.json') + '?keep=' + Date.now())).json()
  } catch (_) {
    return tell(stored && Object.keys(index).some(wanted) ? 'ready' : 'missing')
  }
  // What another app of the site has kept is brought up to date with the rest.
  const todo = Object.keys(list).filter((path) => (wanted(path) || index[path]) && index[path] !== list[path])
  const gone = Object.keys(index).filter((path) => !list[path])
  const next = await caches.open(NEXT)
  let done = 0
  let missing = 0
  const queue = [...todo]
  const download = async () => {
    for (let path = queue.shift(); path; path = queue.shift()) {
      try {
        const before = await next.match(at(path))
        if (!before || before.headers.get('x-digest') !== list[path]) {
          const r = await fetch(at(path) + '?keep=' + list[path])
          const bytes = new Uint8Array(await r.arrayBuffer())
          // Another content is another deployment, on its way or just gone: the next launch will tell.
          if (!r.ok || await digestOf(bytes) !== list[path]) throw new Error(path)
          await next.put(at(path), new Response(bytes, {
            headers: { 'content-type': r.headers.get('content-type') || 'application/octet-stream', 'x-digest': list[path] },
          }))
        }
      } catch (_) {
        missing++
      }
      done++
      tell(Math.floor((done / todo.length) * 100))
    }
  }
  await Promise.all(Array.from({ length: AT_ONCE }, download))
  if (missing) return tell('missing')
  const seen = await caches.open(SEEN)
  for (const path of todo) {
    await kept.put(at(path), await next.match(at(path)))
    await seen.delete(at(path))
    index[path] = list[path]
  }
  for (const path of gone) {
    await kept.delete(at(path))
    delete index[path]
  }
  if (todo.length || gone.length) await kept.put(at(INDEX), new Response(JSON.stringify(index)))
  await caches.delete(NEXT)
  tell('ready')
}

// A synchronous request, which is how a program reads a file by its name, does not go through the service worker, but it does read
// a blob: what it brings is remembered by the first function, and found again, { address: blob address }, by the second.
export async function rememberFile(address, bytes) {
  const url = address.replace(/[?#].*$/, '')
  if (await (await caches.open(KEPT)).match(url)) return
  await (await caches.open(SEEN)).put(url, new Response(bytes))
}

export async function offlineFiles(folder) {
  const base = new URL(folder, document.baseURI.replace(/[?#].*$/, '')).href
  const urls = new Map()
  for (const name of [KEPT, SEEN]) {
    const cache = await caches.open(name)
    for (const request of await cache.keys()) {
      if (!request.url.startsWith(base) || urls.has(request.url)) continue
      urls.set(request.url, URL.createObjectURL(await (await cache.match(request)).blob()))
    }
  }
  return urls
}
