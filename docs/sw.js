// The service worker: it lets the site open without a network. The network always comes first, so that a deployment is seen
// at the next load as before; a copy (lib/offline-copies.js) answers when it does not.
importScripts('lib/offline-copies.js')

const SLOW_MS = 5000          // a network that gives nothing for that long counts as none, if there is a copy
const SLOW_FOR_MS = 60000     // and then for the files that follow too: half a page of each version would not work

self.addEventListener('install', () => self.skipWaiting())
self.addEventListener('activate', (e) => e.waitUntil(self.clients.claim()))

let slowUntil = 0

function pathOf(url) {
  const path = url.pathname
  return url.origin + (path.endsWith('/') ? path + 'index.html' : path)
}

async function copyOf(path) {
  const copy = await self.ollinCopies.find(self.registration.scope, path)
  if (!copy) return null
  // A new answer rather than the stored one, whose address would become that of a module, with its old version token.
  // The header tells the page that the network is away (fetchSample, lib/pg-run.js).
  return new Response(copy.body, {
    headers: { 'content-type': copy.headers.get('content-type') || 'application/octet-stream', 'x-ollin-offline': '1' },
  })
}

async function answer(event, path) {
  const copy = () => copyOf(path).catch(() => null)
  if (Date.now() < slowUntil) {
    const kept = await copy()
    if (kept) return kept
  }
  const network = fetch(event.request)
  network.catch(() => {})      // handled below, unless the copy has answered first
  let timer = 0
  const slow = new Promise((resolve) => { timer = setTimeout(resolve, SLOW_MS) })
  try {
    const response = await Promise.race([network, slow])
    if (response) {
      if (response.status === 200) event.waitUntil(self.ollinCopies.remember(path, response.clone()).catch(() => {}))
      return response
    }
    const kept = await copy()
    if (!kept) return network
    slowUntil = Date.now() + SLOW_FOR_MS
    return kept
  } catch (e) {
    const kept = await copy()
    if (kept) return kept
    throw e
  } finally {
    clearTimeout(timer)
  }
}

self.addEventListener('fetch', (event) => {
  const url = new URL(event.request.url)
  if (event.request.method !== 'GET' || !url.href.startsWith(self.registration.scope)) return
  if (url.searchParams.has('keep')) return       // pg-offline.js, which stores what it downloads itself
  event.respondWith(answer(event, pathOf(url)))
})
