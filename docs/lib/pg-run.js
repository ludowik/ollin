// Execution logic SHARED by the inline Run (the playground) and the standalone mode (run.html).
// One source of truth for preloading the project into the WASM runtime and for handling errors —
// top-level ones (a failing image.load) AS WELL AS graphics frame ones (update/draw) — so that
// the two modes behave identically and cannot drift apart.

export const MANIFEST = 'ollin.project.json'

const offlineModule = () => import('./pg-offline.js' + new URL(import.meta.url).search)

// Fetched with this module, so that the first run does not wait for it. It carries this module's version token.
const dataModule = import('./pg-data.js' + new URL(import.meta.url).search)
dataModule.catch(() => {})     // a failure is met by runProgram

// What the engine makes of a resource is decided by its extension, here and nowhere else: the router below, the recognition
// of the names a program writes (findAssets) and the playground's preview all read these three lists.
const MODEL_EXTS = ['obj', 'gltf', 'glb']
const IMAGE_EXTS = ['png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp']
const DATA_EXTS  = ['bin', 'rom', 'dat', 'tap', 'p', 'sna']     // the ones a name alone gives away; any other extension reaches file.read only as a resource

// 'model', 'image', or 'file' (any other data).
export function resourceKind(ext) {
  ext = (ext || '').toLowerCase()
  if (MODEL_EXTS.includes(ext)) return 'model'
  return IMAGE_EXTS.includes(ext) ? 'image' : 'file'
}

// Hands the engine one resource under the name a script will ask for: 3D models (OBJ, GLTF, GLB) go to
// preloadModel, pictures to preloadImage, and anything else — a ROM, any data file — to preloadFile, where
// file.read finds its bytes. Shared by every way a resource reaches the engine.
export function preloadResource(m, name, b64, ext) {
  switch (resourceKind(ext)) {
    case 'model':
      if (m.preloadModel) m.preloadModel(name, b64, ext.toLowerCase())
      break
    case 'image':
      if (m.preloadImage) m.preloadImage(name, b64, ext.toLowerCase())
      break
    default:
      if (m.preloadFile) m.preloadFile(name, b64)
  }
}

// Pushes a project's files (.ol) and resources (images) into the runtime, before execution.
// `m` is the Ollin WASM module, `project` is { files, resources }.
export function loadProjectIntoRuntime(m, project) {
  if (!m) return
  try {
    // Always start from a CLEAN source table, sample mode (a null project) included:
    // otherwise, in the shared WASM instance, the sources of a previously run project would
    // stay importable, and the imports would be stale.
    if (m.resetSources) m.resetSources()
    // The pictures, models and data files too: a program never loads what the previous one was given.
    if (m.resetResources) m.resetResources()
    // The page's reader of files by name belongs to the example it was installed for (preloadProgramAssets puts it back).
    window.__ollinFetchFile = null
    if (!project) return
    for (const path in (project.files || {})) {
      if (path === MANIFEST) continue
      if (m.preloadSource) m.preloadSource(path, project.files[path])
    }
    const res = project.resources || {}
    for (const name in res) {
      preloadResource(m, name, res[name].b64, res[name].ext)
    }
  } catch (_) { /* best-effort preloading */ }
}

// Hands the engine the pane's size as window.__ollinRenderW/H (and its safe margins, __ollinSafe): the `window` module reads that pair when a
// program starts and, for a program that called gfx.fitArea, the engine reads it again on every frame
// to follow the area. A hidden pane measures 0 x 0: `onlyIfShown` leaves the pair alone then, whereas a
// launch measures once the pane is shown and publishes whatever it finds.
export function publishRenderArea(pane, onlyIfShown = false) {
  const r = pane.getBoundingClientRect()
  const w = Math.round(r.width)
  const h = Math.round(r.height)
  if (onlyIfShown && !(w > 0 && h > 0)) return
  window.__ollinRenderW = w
  window.__ollinRenderH = h
  window.__ollinSafe = safeInsets(pane, r)
}

// How far into the pane the parts of the screen that a device may cut off reach — the notch, the rounded corners, the home bar —,
// in pixels, as window.safeTop/Right/Bottom/Left. env(safe-area-inset-*) are measured from the edges of the viewport (and are
// zero unless the page asked for viewport-fit=cover, which the run and play views do), so a pane that starts below a bar has
// less to give up than the viewport. A custom property reads back as the expression written for it, so the values are put in the
// paddings of a hidden probe, which read back resolved. What the page itself lays over the top of the pane counts too: the view says it
// as --page-top, from the top of the viewport.
function safeInsets(pane, rect) {
  const probe = document.createElement('div')
  probe.style.cssText = 'position:fixed;visibility:hidden;pointer-events:none;top:0;left:0;'
    + 'padding:max(env(safe-area-inset-top), var(--page-top, 0px)) env(safe-area-inset-right) env(safe-area-inset-bottom) env(safe-area-inset-left)'
  pane.appendChild(probe)
  const style = getComputedStyle(probe)
  const edge = (name) => parseFloat(style[name]) || 0
  const top = edge('paddingTop'), right = edge('paddingRight'), bottom = edge('paddingBottom'), left = edge('paddingLeft')
  probe.remove()
  return {
    top: Math.max(0, top - rect.top),
    right: Math.max(0, right - (window.innerWidth - rect.right)),
    bottom: Math.max(0, bottom - (window.innerHeight - rect.bottom)),
    left: Math.max(0, left - rect.left),
  }
}

// Keeps that pair equal to the pane's size as it CHANGES — a rotation, a window resize, a moved divider.
// Returns what stops the watching.
export function watchRenderArea(pane) {
  if (typeof ResizeObserver === 'undefined') return () => {}
  const observer = new ResizeObserver(() => publishRenderArea(pane, true))
  observer.observe(pane)
  return () => observer.disconnect()
}

// What a program holds while it runs and the host must release when it stops: a graphics program that does not follow
// the area makes the engine lock the screen's orientation, and keep its canvas whole by scaling it down to fit where the
// browser refuses (otherwise the whole site would stay locked), and a program that writes text keeps the keyboard of a
// phone up and the touches of the canvas to itself.
export function releaseProgramHolds() {
  try { screen.orientation.unlock() } catch (_) {}
  if (window.__ollinHoldStop) window.__ollinHoldStop()   // and the engine's own fit of it
  if (window.__ollinTextInput) window.__ollinTextInput.reset()   // a keyboard left up, a text still wanted
}

let lastStart = 0        // counts the starts and the stops
let running = null       // the engine whose program may have something to keep when the page goes away

// Whether nothing was started nor stopped since the stopProgram that gave `start`. A launch asks after each wait: the
// view may have been left meanwhile, or another program started.
export const isLatest = (start) => start === lastStart

// Stops the program for good: it is told first (window.hidden), so that it keeps what it wants to find again. A program
// that is still being launched does not start. Gives what `isLatest` takes.
export function stopProgram(m) {
  const start = ++lastStart
  if (m) {
    try { m.programHidden(true) } catch (_) {}
    try { m.pauseMainLoop() } catch (_) {}
  }
  return start
}

// Leaves the program for good, with its view: it stops, and what it held and what was set for it on the page go away.
export function leaveProgram(m) {
  releaseProgramHolds()
  stopProgram(m)
  window.__ollinFrameError = undefined
  window.__ollinRenderW = undefined
  window.__ollinRenderH = undefined
  window.__ollinSafe = undefined
}

// The key of the `data` module for a sample of the repository.
export const sampleScope = (file) => 'sample:' + file

// The page goes to the background or is closed: iOS may end it there without another word. Both events are needed, a
// page that is closed or left while in sight only having the second in some browsers.
const pageHidden = () => { try { running && running.programHidden(false) } catch (_) {} }
document.addEventListener('visibilitychange', () => { if (document.hidden) pageHidden() })
window.addEventListener('pagehide', pageHidden)

// Runs `code` and routes the result through hooks supplied by the caller:
//   hooks.onError(msg)    an error (top-level OR graphics frame), as an "error: …" string
//   hooks.onRunning()     the program has opened a canvas (the graphics loop has started)
//   hooks.onOutput(text)  the text output of a non-graphics program
//   hooks.filename        optional: the source file name shown in the errors
//   hooks.dataScope       optional: the key of the `data` module's project scope
export async function runProgram(m, code, canvasEl, hooks) {
  // What the program before still wrote would be missing from the data read here: it stops first, and its last error
  // goes to its own hooks.
  const start = stopProgram(m)
  // An error inside a frame (update/draw): the WASM runtime (emscripten_frame) has already
  // stopped the loop and passes the message up to here.
  window.__ollinFrameError = (msg) => hooks.onError('error: ' + (msg || 'runtime error'))
  running = m
  try {
    if (!(await (await dataModule).loadInto(m, hooks.dataScope || '_', () => isLatest(start)))) return
  } catch (e) {
    hooks.onError('error: ' + (e && e.message ? e.message : e))
    return
  }
  let out
  try {
    out = await m.execute(code, hooks.filename || '')   // a promise when the debug engine stopped on the way
  } catch (e) {
    // A SYNCHRONOUS hard trap (an in-place restart on iOS) is caught here, which raises the
    // diagnostic overlay WITH the stack — the name of the faulting function — that the text
    // message alone would lose. The overlay only opens for a hard fault.
    try { window.__ollinCrash && window.__ollinCrash.captureError('execute (rerun)', e) } catch (_) {}
    hooks.onError('error: ' + (e && e.message ? e.message : e))
    return
  }
  // A top-level error can arise AFTER the canvas is open (an image.load right after
  // gfx.canvas, say), so it is handled before the "canvas visible" branch; otherwise the
  // screen would stay mute.
  if (typeof out === 'string' && out.startsWith('error:')) {
    hooks.onError(out)
    return
  }
  if (canvasEl && canvasEl.style.display === 'block') {
    hooks.onRunning()
  } else {
    hooks.onOutput(out)
  }
}

// The 3D models and the pictures referenced are preloaded from samples/ (of no effect for a project whose models are already
// among its resources), and so are the files the entry imports, and THEIR assets. Best-effort: a file that
// does not come is reported by the engine when the program asks for it, so a caller never has to guard.
export async function preloadProgramAssets(m, code, v, entryName) {
  await installFileFetcher(v, entryName)
  try {
    // The entry's own assets do not depend on its imports: their downloads start now, while the imports are
    // walked, and the pass below finds them in the cache of downloads instead of starting them.
    assetNames(code).forEach((name) => fetchAsset(name, v, entryName))
    const imported = await preloadSampleImports(m, code, v, entryName)
    await preloadSampleAssets(m, code + '\n' + imported, v, entryName)
  } catch (_) {}
}

// Resumes a paused loop. The clock break comes BEFORE: the frame that follows must not be charged with
// the time spent paused, otherwise every animation jumps forward by the length of the pause.
export function resumeLoop(m) {
  try { m.clockBreak() } catch (_) {}
  try { m.resumeMainLoop() } catch (_) {}
}

// Is the app running "installed" (added to the iOS home screen, or in a window of its own)? The full screen alone does not tell: a tab
// of a browser in full screen shows the same. It counts for a kiosk, whose start address says ?app (views/play.js), and for a window seen
// without it before.
export function isStandaloneApp() {
  try {
    const mode = (name) => window.matchMedia('(display-mode: ' + name + ')').matches
    if (window.navigator.standalone === true || mode('standalone')) {
      sessionStorage.setItem('ollin-installed', '1')
      return true
    }
    return mode('fullscreen') && (new URLSearchParams(location.search).has('app') || sessionStorage.getItem('ollin-installed') === '1')
  } catch (_) {
    return false
  }
}

// Everything a launch does around runProgram: the preloading of what the entry file imports and
// references, the `data` module's scope, the area handed to the engine. The run view and the kiosk
// view both start a program through it, so the two cannot drift apart.
//   entryName   ONE name for the file being run: the base its imports resolve against, on the
//               preloading side and inside the engine, which derives its base directory from this
//               very string. Two formulas would let the two disagree.
//   dataScope   the key of the `data` module's project scope
//   hooks       those of runProgram, minus the filename
//   assets      the promise of preloadProgramAssets, when the caller started it earlier (the kiosk does, while
//               its launch screen is up); otherwise it is started here
export async function launchProgram(m, { code, entryName, dataScope, v, pane, canvasEl, hooks, assets }) {
  const start = stopProgram(m)
  await (assets || preloadProgramAssets(m, code, v, entryName))
  if (!isLatest(start)) return
  // FRESH render dimensions are handed to the engine (the `window` module reads
  // __ollinRenderW/H first). Without this, the value set by the playground PERSISTS on window,
  // and W/H stay frozen at the old size in full screen.
  publishRenderArea(pane)
  await runProgram(m, code, canvasEl, { ...hooks, filename: entryName, dataScope })
}

// Bytes to base64, in chunks so as not to overflow the argument stack.
export function bytesToB64(bytes) {
  let bin = ''
  const CHUNK = 0x8000
  for (let i = 0; i < bytes.length; i += CHUNK) {
    bin += String.fromCharCode.apply(null, bytes.subarray(i, i + CHUNK))
  }
  return btoa(bin)
}

// Session cache of the binary assets already fetched (or being fetched), keyed by the folder of the entry AND the name as written in the code:
// two programs in two folders may each name their own `menu.jpg`, and a key of the name alone gave the second the first's file. A relaunch would otherwise re-download them: the six models of
// the 3D example weigh 5.7 MB, and `cache: no-cache` forbids even the HTTP cache from serving them.
const _assetCache = new Map()

// A resource a script NAMES is looked for beside the program first, then at the root of samples/ —
// the same rule the engine follows for a native run (asset_candidates, paths.h), so an example kept
// in its own directory carries its data beside it while a shared asset stays reachable. Returns the
// bytes, or null: the preloading is best-effort, and the engine reports a genuinely missing one.
function fetchAsset(name, v, entry) {
  const dir = dirOf(entry || '')
  const key = dir + '\0' + name
  if (_assetCache.has(key)) return _assetCache.get(key)
  const found = (async () => {
    for (const url of dir ? [dir + name, name] : [name]) {
      try {
        const r = await fetch(sampleUrl(url, v), { cache: 'no-cache' })
        if (r.ok) return new Uint8Array(await r.arrayBuffer())
      } catch (_) { /* try the next place */ }
    }
    return null
  })()
  // The promise is what is kept, so that two requests for one file share a download; a miss is forgotten.
  _assetCache.set(key, found)
  found.then((bytes) => { if (!bytes) _assetCache.delete(key) })
  return found
}

let withoutNetwork = false     // the last example read was a copy (sw.js)
let offlineUrls = new Map()    // the copies of the files of the running example, without a network

// What file.read asks for, by name, when the page did not hand it over (the engine calls it synchronously, through window.__ollinFetchFile): the same two places as
// fetchAsset, one fetch each. It is how a program reads a file it does not write out whole: a menu of two hundred ROMs, whose names are built or listed in a data
// file, could not have them all downloaded at its start. Answers the bytes, or null.
async function installFileFetcher(v, entry) {
  const dir = dirOf(entry || '')
  for (const url of offlineUrls.values()) URL.revokeObjectURL(url)
  offlineUrls = new Map()
  if (dir && (withoutNetwork || navigator.onLine === false)) {
    try { offlineUrls = await (await offlineModule()).offlineFiles('samples/' + dir) } catch (_) {}
  }
  const missing = new Set()    // a file.exists polled every frame must not send a request every frame
  window.__ollinFetchFile = (name) => {
    if (missing.has(name)) return null
    for (const url of dir ? [dir + name, name] : [name]) {
      try {
        const xhr = new XMLHttpRequest()
        const address = new URL(sampleUrl(url, v), document.baseURI).href
        const copy = offlineUrls.get(address.replace(/\?.*$/, ''))
        xhr.open('GET', copy || address, false)
        xhr.overrideMimeType('text/plain; charset=x-user-defined')    // a synchronous request may not ask for an arraybuffer
        xhr.send(null)
        if (xhr.status === 200) {
          const text = xhr.responseText
          const bytes = new Uint8Array(text.length)
          for (let i = 0; i < text.length; i++) bytes[i] = text.charCodeAt(i) & 0xff
          if (!copy) offlineModule().then((m) => m.rememberFile(address, bytes)).catch(() => {})
          return bytes
        }
      } catch (_) { /* try the next place */ }
    }
    missing.add(name)
    return null
  }
}

// SAMPLE mode: preloads the 3D models referenced by gfx.model("x.obj") and the pictures referenced
// by image.load("x.png") (user projects go through their own resources instead). The key is the name AS
// WRITTEN in the code, which is what the engine looks up — never the URL it was found at.
export async function preloadSampleAssets(m, code, v, entry = '') {
  if (!m || typeof code !== 'string') return
  // Fetched CONCURRENTLY, and handed over as each one arrives: the assets are independent of one another,
  // and six in single file cost six round trips before the first frame.
  await Promise.all(assetNames(code).map(async (name) => {
    const bytes = await fetchAsset(name, v, entry)
    if (bytes) preloadResource(m, name, bytesToB64(bytes), assetExt(name))
  }))
}

// Session cache of imported .ol sources (resolved path to text), which avoids downloading them
// again on every restart (a page reload means a fresh module, hence an empty cache).
const _importSrcCache = new Map()

// The transitive .ol imports of a file from samples/, walked breadth-first, each path RESOLVED as
// the parser resolves it — relative to the importing file's directory, "." and ".." collapsed —
// which keeps the keys identical to the ones the engine will look up, sub-directories included.
// `onFile(key, src)` is called once per file reached, and a file that cannot be fetched is simply
// skipped: an import is best-effort here in BOTH uses, the engine being the one that reports a
// genuinely missing module. The walk is written ONCE — preloading a sample into the runtime and
// forking one into a project are the same traversal, and a resolution fix applied to one of two
// copies would leave the other wrong.
async function walkImports(entry, code, v, onFile) {
  const seen = new Set()
  let level = [...new Set(findImports(code).map((imp) => resolveImport(dirOf(entry), imp)))]
  // One LEVEL at a time, its files fetched concurrently: the siblings of a level are known from the
  // start and are independent, so a file per round trip made three of them where one was enough.
  while (level.length) {
    const wanted = level.filter((key) => !seen.has(key))
    wanted.forEach((key) => seen.add(key))
    const sources = await Promise.all(wanted.map(async (key) => {
      let src = _importSrcCache.get(key)
      if (src === undefined) {
        try {
          src = await fetchSample(key, v)
          _importSrcCache.set(key, src)
        } catch (_) {
          return null
        }
      }
      return src
    }))
    const next = []
    wanted.forEach((key, i) => {
      const src = sources[i]
      if (src === null) return         // missing: skipped, the engine reports it as the error it is
      onFile(key, src)
      for (const imp of findImports(src)) next.push(resolveImport(dirOf(key), imp))
    })
    // Deduplicated: `seen` is only filled AFTER the filter, so two files of one level importing
    // the same library would both survive it — fetched twice, and handed to onFile twice.
    level = [...new Set(next)]
  }
}

// SAMPLE mode: preloads the imported .ol files into the runtime's source registry, so that
// `import` resolves when a sample is run straight from the repository (a user project already
// preloads all of its files). It returns the CONCATENATION of the sources reached, so the caller
// can preload the models and images THEY reference too. Best-effort: a missing import is ignored
// here, and the engine reports it as the error it is.
export async function preloadSampleImports(m, code, v, entry = '') {
  if (!m || !m.preloadSource || typeof code !== 'string') return ''
  const collected = []
  await walkImports(entry, code, v, (key, src) => {
    m.preloadSource(key, src)        // the key is the resolved path, what source_get() looks for
    collected.push(src)
  })
  return collected.join('\n')
}

// Import-resolution helpers, SHARED by the runtime preloading and the sample-project
// collection, so there is a single rule, identical to the parser's.
function findImports(src) {
  const re = /(?:^|\n)\s*import\s+["']([^"']+)["']/g
  const out = []
  let mm
  while ((mm = re.exec(src))) {
    let p = mm[1]
    if (!p.endsWith('.ol')) p += '.ol'
    out.push(p)
  }
  return out
}
const dirOf = (p) => (p.includes('/') ? p.slice(0, p.lastIndexOf('/') + 1) : '')
// Resolution identical to the parser's: base_dir plus the path, unless the path is absolute, then
// "." and ".." collapsed. The result is the module's IDENTITY — the registry key the engine looks
// up, and the file name a forked project stores it under — so a shared library reached from two
// sample directories must come out as ONE string, without a path that walks upwards.
const resolveImport = (parentDir, imp) => pathNormalise(imp[0] === '/' ? imp : parentDir + imp)
function pathNormalise(p) {
  const absolute = p.startsWith('/')
  const parts = []
  for (const seg of p.split('/')) {
    if (seg === '..') {
      if (parts.length && parts[parts.length - 1] !== '..') parts.pop()
      else if (!absolute) parts.push(seg)
    } else if (seg && seg !== '.') {
      parts.push(seg)
    }
  }
  return (absolute ? '/' : '') + parts.join('/')
}

// The resources referenced by Ollin code: file names carrying one of the given extensions. We
// collect EVERY string literal that looks like a file, without requiring it to be the direct
// argument of model() or image.load(): a name may live in a data table or a variable (see
// docs/samples/model_3d.ol). The preloading is best-effort — a string that is not a resource
// gives a 404, which is ignored, whereas a missed resource makes the program fail.
function findAssets(code, exts) {
  const re = new RegExp(`["']([^"'\\s]+\\.(?:${exts}))["']`, 'gi')
  const out = []
  let mm
  while ((mm = re.exec(code))) out.push(mm[1])
  return out
}

const findModels = (code) => findAssets(code, MODEL_EXTS.join('|'))
// image.loadData (embedded base64) has no asset to collect, and so is not concerned.
const findImages = (code) => findAssets(code, IMAGE_EXTS.join('|'))
const findDataFiles = (code) => findAssets(code, DATA_EXTS.join('|'))
// Every binary asset a code names, once each, and the extension of one of them.
const assetNames = (code) => [...new Set([...findModels(code), ...findImages(code), ...findDataFiles(code)])]
export const assetExt = (name) => name.split('.').pop().toLowerCase()

// Builds a complete PROJECT from a sample of the repository: the entry file, all its transitive
// .ol imports (as files) and the 3D models it references (as base64 binary resources). It serves
// to open a sample as a real multi-file project and to fork it faithfully. It rejects if the
// entry file cannot be found; missing imports and assets are ignored (best-effort). It returns
// { files, resources, entry }.
export async function collectSampleProject(entryFile, v) {
  const files = {}
  const resources = {}
  // The ENTRY file is the one failure that must not be silent, so it is fetched here and its
  // rejection propagates; its imports go through the shared walk, where a miss is ignored.
  const entrySrc = await fetchSample(entryFile, v)
  files[entryFile] = entrySrc
  await walkImports(entryFile, entrySrc, v, (key, src) => { files[key] = src })

  // The binary assets referenced — 3D models (model("x.obj")) AND external images
  // (image.load("x.png")) — become base64 resources of the project.
  const allCode = Object.values(files).join('\n')
  const names = assetNames(allCode)
  const fetched = await Promise.all(names.map((name) => fetchAsset(name, v, entryFile)))
  names.forEach((name, i) => {
    if (fetched[i])
      resources[name] = { b64: bytesToB64(fetched[i]), ext: assetExt(name) }
  })
  return { files, resources, entry: entryFile }
}

// A "hard" reload, SHARED by every page: a cache-busted URL, which bypasses the page's own HTTP cache — a plain
// location.reload() may serve the old page again. The copies kept for use without a network stay: they answer only then.
export function hardReload() {
  // Keep the fragment (#/view/…): otherwise a hard reload loses the current route (a sample at
  // #/playground/sample/…, say) and falls back to the default view.
  location.replace(location.pathname + '?t=' + Date.now() + location.hash)
}

// Adds a unique cache-buster to a URL, forcing a fresh version.
export function freshUrl(url) {
  // The cache-buster goes BEFORE the fragment (#anchor), so the fragment is not lost.
  const h = url.indexOf('#')
  const base = h >= 0 ? url.slice(0, h) : url
  const frag = h >= 0 ? url.slice(h) : ''
  return base + (base.includes('?') ? '&' : '?') + 't=' + Date.now() + frag
}

// Samples read straight from the repository (the #/<view>/sample/<file> route). Single source of
// the route scheme and of the fetch, used by playground.js AND run.js.
export function sampleFromAnchor(anchor) {
  return (anchor || '').startsWith('sample/') ? anchor.slice('sample/'.length) : null
}

// The URL of a file of samples/, in ONE place: the prefix, the cache-busting token and the cache
// policy are a single decision, and three copies of it would drift apart.
const sampleUrl = (file, v) => 'samples/' + file + '?v=' + v

// Fetches a sample's code, fresh. It rejects unless the server answers 200, which avoids running or
// displaying the body of a 404 (an HTML page).
export async function fetchSample(file, v) {
  const r = await fetch(sampleUrl(file, v), { cache: 'no-cache' })
  if (!r.ok) throw new Error('example not found: ' + file)
  withoutNetwork = r.headers.has('x-ollin-offline')
  return r.text()
}
