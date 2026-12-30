// The copies of the files of the site for use without a network: what the service worker (sw.js, which loads this by importScripts, hence no
// module) and the page (pg-offline.js, pg-run.js) must agree on. By address, without the version tokens, they are in
//   ollin-kept  the whole site or one example, all of one deployment, that an installed app downloads (pg-offline.js)
//   ollin-seen  what a page asked for, once the worker was there, and was not kept
//   ollin-next  a new deployment on its way to ollin-kept, which counts from the moment it holds its index, hence as a whole
self.ollinCopies = (() => {
  const KEPT = 'ollin-kept'
  const SEEN = 'ollin-seen'
  const NEXT = 'ollin-next'
  const INDEX = 'kept-index'      // { path: digest }

  // The caches in the order they are read. `base` is the address of the site.
  async function layers(base) {
    const names = [KEPT, SEEN]
    if (await caches.has(NEXT) && await (await caches.open(NEXT)).match(base + INDEX)) names.unshift(NEXT)
    return Promise.all(names.map((name) => caches.open(name)))
  }

  async function find(base, address) {
    for (const cache of await layers(base)) {
      const copy = await cache.match(address)
      if (copy) return copy
    }
    return null
  }

  async function remember(address, response) {
    const seen = await caches.open(SEEN)
    const tag = response.headers.get('etag')
    const known = await (await caches.open(KEPT)).match(address) || (tag && (await seen.match(address))?.headers.get('etag') === tag)
    if (known) return response.body?.cancel()      // else what it brings would be held in memory for nobody
    await seen.put(address, response)
  }

  return { KEPT, SEEN, NEXT, INDEX, layers, find, remember }
})()
