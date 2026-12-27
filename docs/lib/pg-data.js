// What the programs keep with the `data` module, in the browser's database: one record per key, so a write costs the
// value written and not everything the program keeps.
//
// `data.get` answers at once and the database does not. So a program's records are read before it starts (loadInto)
// and the engine works on that copy, handing each write to window.__ollinData, which stores it in the background.
// The transactions of one store run in the order they were created: a load sees every write made before it.
//
// A record's key is [scope, key]: the scope is 'p:<project>' or 'shared' (data.shared). Its value is the text of
// encode_value (src/modules/data_module.cpp).

const SEARCH = new URL(import.meta.url).search     // the app's version token, handed on to what is imported here
const { database, reqAsync, committed } = await import('./pg-idb.js' + SEARCH)

const STORE = 'values'
const transaction = database('ollin-data', 1, (db) => db.createObjectStore(STORE))

const SHARED = 'shared'
let project = 'p:_'        // the scope of the program that runs
let warned = false

const scopeName = (scope) => (scope === 1 ? SHARED : project)
const allOf = (scope) => IDBKeyRange.bound([scope], [scope, []])     // an array sorts after every text

async function report(error) {
  console.warn('data:', error)
  if (warned) return
  warned = true
  const { showNotice } = await import('./pg-thumb.js' + SEARCH)
  const full = error && error.name === 'QuotaExceededError'
  showNotice(full ? 'Not saved: the browser has no room left' : 'Not saved: the browser refuses to keep data', false)
}

async function write(change) {
  try {
    const tx = await transaction(STORE, 'readwrite')
    const done = committed(tx)
    change(tx.objectStore(STORE))
    // Now, and not once the browser finds nothing more to do: a page that goes away would lose the write.
    tx.commit()
    await done
  } catch (e) {
    report(e)
  }
}

// Called by the engine on every write, scope 0 being the project and 1 the shared data. The scope's name is taken
// now: another program may have started by the time the transaction does.
window.__ollinData = {
  save(scope, key, value) {
    const id = [scopeName(scope), key]
    write((store) => store.put(value, id))
  },
  remove(scope, key) {
    const id = [scopeName(scope), key]
    write((store) => store.delete(id))
  },
  clear(scope) {
    const range = allOf(scopeName(scope))
    write((store) => store.delete(range))
  },
}

async function readScope(scope) {
  const store = (await transaction(STORE, 'readonly')).objectStore(STORE)
  const [keys, values] = await Promise.all([reqAsync(store.getAllKeys(allOf(scope))), reqAsync(store.getAll(allOf(scope)))])
  return keys.map((key, i) => [key[1], values[i]])
}

// Gives the engine `m` the data of the project `name` and the shared data. A database that cannot be read leaves the
// program with none, and says so: it runs all the same. Nothing is given if `wanted` says, once the records are read, that
// the program is not to start any more: the one that runs would write under this name. Returns whether it was given.
export async function loadInto(m, name, wanted = () => true) {
  const scope = 'p:' + name
  let kept = [[], []]
  warned = false
  try {
    kept = await Promise.all([readScope(scope), readScope(SHARED)])
  } catch (e) {
    report(e)
  }
  if (!wanted()) return false
  project = scope
  m.dataReset()
  kept.forEach((entries, i) => entries.forEach(([key, value]) => m.dataPut(i, key, value)))
  return true
}
