// What the modules that keep something in the browser's database (IndexedDB) share: the projects (pg-store.js) and the
// data of the programs (pg-data.js), each in a database of its own.

// Opens the database when first needed and gives `transaction(store, mode)`. iOS drops the connection of an app that
// was put in the background: a transaction that cannot start is tried once more on a new connection.
// `upgrade(db)` creates the stores.
export function database(name, version, upgrade) {
  let opening = null
  const open = () => {
    if (!opening) {
      opening = new Promise((resolve, reject) => {
        const req = indexedDB.open(name, version)
        req.onupgradeneeded = () => upgrade(req.result)
        req.onsuccess = () => resolve(req.result)
        req.onerror   = () => reject(req.error)
      })
    }
    return opening
  }
  const start = async (store, mode) => (await open()).transaction(store, mode)
  return async (store, mode) => {
    try {
      return await start(store, mode)
    } catch (_) {
      opening = null
      return start(store, mode)
    }
  }
}

export function reqAsync(request) {
  return new Promise((resolve, reject) => {
    request.onsuccess = () => resolve(request.result)
    request.onerror   = () => reject(request.error)
  })
}

// Resolves once what a transaction wrote is kept: a full disk is only known then. A failed request aborts the
// transaction, whose `error` is not set before that.
export function committed(transaction) {
  return new Promise((resolve, reject) => {
    transaction.oncomplete = () => resolve()
    transaction.onabort    = () => reject(transaction.error)
  })
}
