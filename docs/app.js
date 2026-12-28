// Router of the Ollin single-page web app.
//
// One page (index.html, the shell) hosts several VIEWS, mounted on demand in #view. Each view is
// an HTML fragment (views/<name>.html) plus an init module (views/<name>.js, exporting
// init(ctx) → cleanup()).
//
// Hash routing:
//   #/<view>[/<anchor>]  changes view (#/tutorial, #/tutorial/for)
//   #<anchor> (with no /) is an internal anchor of the current view (native scrolling)
//   (empty)              is the last visited view, otherwise the default one (the home screen)
// The "#/" prefix is what tells a route from a plain anchor: the tutorial's section links
// (href="#intro") stay plain anchors and do not trigger a change of view.
//
// The WASM runtime is loaded ONCE (getOllin) and shared by every view, as is the <canvas>, which
// is moved into the active view and given back to the shell on unmount.

// A UNIQUE version token for this page load, used as a cache-buster for ALL imports and fetches
// (the router, the views, and the shared modules through ctx.v). One load therefore reuses the
// same module URL — no fresh copy per navigation, hence no unbounded growth of the module
// registry — while a reload (or a hardReload) starts again with a fresh token, hence the latest
// deployed version. Before that, a Date.now() on every import leaked one copy per navigation.
const V = Date.now()

// The common stylesheet of the menu bars. Injected HERE rather than declared in index.html:
// index.html may be served from the browser's cache, and a version predating the file would not
// reference it — whereas the views are always loaded fresh and no longer carry bar styles of
// their own. The bars would then have no style at all (observed). app.js, on the other hand, is
// imported with a version token, hence always fresh, and the stylesheet follows.
document.head.insertAdjacentHTML('beforeend', '<link rel="stylesheet" href="css/app-bar.css?v=' + V + '">')

// Installed as an app on macOS, Safari lays the window out in TWO ways, and the difference is
// what took four attempts to find. Both were measured on a Mac, through the perf view's readout:
//   at launch                 window 1536×930, page 1536×930 — the page fills the window, and the
//                             title bar is drawn OVER it, hence over our toolbar
//   after full screen, back   window 1536×930, page 1536×898 — Safari has put the page below the
//                             title bar, and reserving room again only made dead space
// The window less the page therefore says which one is in force. It is used as a YES/NO and never
// as the height: reading that difference AS the height gave double the gap coming back from full
// screen, the numbers read during the animation describing a window that is no longer the one
// being laid out.
const MAC_TITLEBAR_H = 32
if (/Mac/i.test(navigator.platform || '')) {
  const title_bar_over_page = () => {
    // Full screen first: there the page covers the whole screen and no title bar exists. A window
    // may never leave the area the system allows it — availTop and availHeight exclude the menu
    // bar and the Dock — so a page above that area, or taller than it, can only be full screen.
    const avail_top = screen.availTop !== undefined ? screen.availTop : 0
    const avail_height = screen.availHeight || screen.height
    if (window.screenY < avail_top || window.innerHeight > avail_height)
      return false
    return window.outerHeight - window.innerHeight < 8
  }
  const apply = () =>
    document.documentElement.style.setProperty('--mac-titlebar-measured',
                                               (title_bar_over_page() ? MAC_TITLEBAR_H : 0) + 'px')
  apply()
  // Entering and leaving full screen is ANIMATED, and the resize events raised along the way carry
  // the intermediate geometry. The state is read again once the window has come to rest, so a
  // value read mid-flight cannot be the one that stays.
  let settle = 0
  addEventListener('resize', () => {
    apply()
    clearTimeout(settle)
    settle = setTimeout(apply, 600)
  })
}

const { hardReload, isStandaloneApp } = await import('./lib/pg-run.js?v=' + V)

// On-screen crash capture, for diagnosing a device (iOS in full screen, with no console).
// Installed BEFORE any WASM load, so that hard faults are caught too.
const { installCrashOverlay, wireModule } = await import('./lib/pg-crashlog.js?v=' + V)
installCrashOverlay()

// The text a program types, on a phone: an invisible element of the page that takes the focus when the canvas is
// touched (lib/pg-text-input.js). The canvas is one node for the whole app, so this is installed once.
import('./lib/pg-text-input.js?v=' + V)
  .then((m) => m.installTextInput(document.getElementById('canvas')))
  .catch((e) => console.error('text input:', e))

// TEMPORARY, to remove once every device of the user has opened the site (CLAUDE.md, « À retirer »): what localStorage
// still holds and nothing reads any more, the data of the programs and the code of the playground's first version.
try {
  Object.keys(localStorage).filter((k) => k.startsWith('ollin-data:') || k === 'ollin-pg-code').forEach((k) => localStorage.removeItem(k))
} catch (_) {}

// The shared WASM runtime: one instance for the whole app, of the engine that the first view to ask for it declares
// (ROUTES). The debug view asks for another, in a page of its own.
let ollinPromise = null
function getOllin(engine = 'ollin') {
  if (ollinPromise) return ollinPromise
  ollinPromise = new Promise((resolve, reject) => {
    const s = document.createElement('script')
    s.src = 'wasm/' + engine + '.js?' + V
    s.onload = () => {
      const dir = s.src.replace(/\?.*$/, '').replace(/[^/]*$/, '')
      OllinModule(wireModule({
        locateFile: f => dir + f + '?' + V,
        canvas: document.getElementById('canvas'),
        print: (text) => { if (window.__ollinPrint) window.__ollinPrint(text) },
        printErr: () => {},
      })).then((module) => {
        // A handle for the console and for tools (tools/gen_sample_icons.js hides the readout through it),
        // as window.__ollinView is one for the editor.
        window.__ollinModule = module
        resolve(module)
      }).catch(reject)
    }
    s.onerror = () => reject(new Error('WASM not found'))
    document.head.appendChild(s)
  })
  return ollinPromise
}

// Table of views. anchorIsSection means the anchor is a section id to scroll to, with no
// remount. Otherwise the anchor is a view parameter (sample/<file>, say), and the view is
// remounted when it changes. transient marks a view that is a link which is opened, not a place the app
// goes back to: it is not remembered as the last route, an explicit address to it is never replaced by
// that last route, and no deploy banner appears over it. lock keeps the app on that one route (the kiosk).
// viewport is the content of the viewport meta. The playground and the run mode lock the zoom
// (maximum-scale) to avoid iOS's automatic zoom when the editor — whose font is under 16px — takes focus;
// that was the behaviour of the former standalone page, lost when moving to a single page with one shared
// viewport. The tutorial stays zoomable, for comfortable reading.
// A new view, chromeless or not, is one entry here, not an edit at each place that cares.
const VIEWPORT_PLAIN = 'width=device-width, initial-scale=1.0'
const VIEWPORT_LOCKED = 'width=device-width, initial-scale=1.0, maximum-scale=1.0'
const ROUTES = {
  home:       { html: 'views/home.html',       js: './views/home.js',       viewport: VIEWPORT_PLAIN },
  tutorial:   { html: 'views/tutorial.html',   js: './views/tutorial.js',   viewport: VIEWPORT_PLAIN, anchorIsSection: true },
  playground: { html: 'views/playground.html', js: './views/playground.js', viewport: VIEWPORT_LOCKED },
  run:        { html: 'views/run.html',        js: './views/run.js',        viewport: VIEWPORT_LOCKED + ', viewport-fit=cover', transient: true },
  play:       { html: 'views/play.html',       js: './views/play.js',       viewport: VIEWPORT_LOCKED + ', user-scalable=no, viewport-fit=cover', transient: true, lock: true },
  debug:      { html: 'views/debug.html',      js: './views/debug.js',      viewport: VIEWPORT_LOCKED, transient: true, engine: 'ollin-debug' },
  perf:       { html: 'views/perf.html',       js: './views/perf.js',       viewport: VIEWPORT_PLAIN },
}
const DEFAULT_VIEW = 'home'
// The last complete ROUTE visited (the view plus its sub-path: a tutorial anchor, a sample…),
// remembered so as to reopen it on the next launch. The whole route is stored, not just the
// view, so the exact sample or anchor comes back. The transient views are EXCLUDED: `run` requires an
// active project (we keep the last tutorial or playground route, so as not to reopen on "no project"),
// and `play` (the kiosk) is a link that is opened.
const LAST_HASH_KEY = 'ollin-last-route'

function applyViewport(view) {
  const meta = document.querySelector('meta[name="viewport"]')
  if (meta) meta.setAttribute('content', (ROUTES[view] || ROUTES[DEFAULT_VIEW]).viewport)
}

const viewEl     = document.getElementById('view')
const canvasHome = document.getElementById('canvas-home')

let currentView    = null
let currentCleanup = null
let currentAnchor  = ''    // the current view's sub-path (a tutorial anchor, or ex/<file>)
let navSeq         = 0     // re-entrance guard: identifies the current navigation
// The kiosk (#/play/…) keeps the app on its one route: once it is mounted, every other hash is put
// back by route(). Leaving it takes loading another ADDRESS, not editing the hash of this one.
let kioskHash      = null

function parseHash() {
  const h = location.hash
  if (h.startsWith('#/')) {
    const parts = h.slice(2).split('/')
    // anchor is everything after the view: a section anchor (the tutorial) OR a parameterised
    // sub-route of the view ("ex/game_of_life.ol", for the playground or the run mode).
    return { view: parts[0] || DEFAULT_VIEW, anchor: parts.slice(1).join('/') }
  }
  // A bare anchor (#intro), or none: the current or default view, scrolled to the anchor.
  return { view: currentView || DEFAULT_VIEW, anchor: h.startsWith('#') ? h.slice(1) : '' }
}

// Puts the shared <canvas> back in the shell (hidden) and FLATTENS ITS STYLES: a view may set
// inline styles (the tutorial sets margin, borderRadius…), and without the reset they would leak
// into the next view, leaving the canvas off-centre.
function stowCanvas() {
  const canvas = document.getElementById('canvas')
  if (canvas && canvas.parentNode !== canvasHome) {
    canvas.style.cssText = 'display:none'
    canvasHome.appendChild(canvas)
  }
}

async function teardownCurrent() {
  if (currentCleanup) {
    try { currentCleanup() } catch (e) { console.error('cleanup:', e) }
    currentCleanup = null
  }
  stowCanvas()
}

async function mount(view, anchor) {
  const route = ROUTES[view] || ROUTES[DEFAULT_VIEW]
  const seq = ++navSeq                 // any later navigation invalidates this one
  const stale = () => seq !== navSeq

  await teardownCurrent()
  applyViewport(view)   // BEFORE the mount, so it is in place when the editor takes focus

  try {
    const res  = await fetch(route.html + '?v=' + V)
    const html = await res.text()
    if (stale()) {
      return
    }
    viewEl.innerHTML = html
    // The bar's "Reload" button, wherever a view has one under this id: wired here, once, not by each view.
    const hardReloadBtn = viewEl.querySelector('#hard-reload-btn')
    if (hardReloadBtn) {
      hardReloadBtn.addEventListener('click', hardReload)
    }

    const mod = await import(route.js + '?v=' + V)
    if (stale()) {
      return
    }
    const ctx = { root: viewEl, getOllin: () => getOllin(route.engine), hardReload, navigate, v: V, anchor }
    // Armed BEFORE the init: a view that rewrites page-global state while it starts (the kiosk's manifest)
    // must not be superseded half-way, which no cleanup would then undo.
    if (route.lock) {
      kioskHash = location.hash
    }
    const cleanup = (await mod.init(ctx)) || null
    if (stale()) {
      // A more recent navigation took over during the init, so this stale view is cleaned up at
      // once; otherwise its global listeners leak.
      if (cleanup) {
        try { cleanup() } catch (_) {}
      }
      return
    }
    currentCleanup = cleanup
    currentView = view
    currentAnchor = anchor
    if (!route.transient) {
      try {
        localStorage.setItem(LAST_HASH_KEY, '#/' + view + (anchor ? '/' + anchor : ''))
      } catch (_) {}
    }

    if (anchor) {
      scrollToAnchor(anchor)
    } else {
      window.scrollTo(0, 0)
    }
  } catch (e) {
    if (stale()) {
      return
    }
    kioskHash = null   // a view that failed to start must not trap the page
    console.error('Failed to mount the view "' + view + '":', e)
    viewEl.innerHTML = '<div style="padding:40px;text-align:center;font-family:system-ui,sans-serif;color:#dde4ef">' +
      '<p style="color:#f87171;font-weight:600;margin-bottom:12px">The view failed to load.</p>' +
      '<p id="view-error" style="margin-bottom:12px;overflow-wrap:anywhere"></p>' +
      '<button onclick="location.reload()" style="background:#9ba1ff;color:#fff;border:none;border-radius:7px;padding:9px 20px;font-size:14px;cursor:pointer">Reload</button></div>'
    document.getElementById('view-error').textContent = String(e && e.message || e)   // a phone has no console
    currentView = null
  }
}

function scrollToAnchor(id) {
  const el = document.getElementById(id)
  if (el) {
    el.scrollIntoView({ behavior: 'smooth' })
  }
}

// Programmatic navigation, available to the views through ctx.navigate.
function navigate(view, anchor) {
  location.hash = '#/' + view + (anchor ? '/' + anchor : '')
}

async function route() {
  // The kiosk: any other route is refused, and the address put back (replaceState raises no event).
  if (kioskHash !== null && location.hash !== kioskHash) {
    history.replaceState(null, '', kioskHash)
    return
  }
  const { view, anchor } = parseHash()
  // An unknown view falls back to the default one, and the hash is REWRITTEN to say so: left as
  // it was, the address would name a view that does not exist and, being remembered on mount,
  // would come back at every launch. That is what a bookmark on the former "#/tutoriel" does.
  if (view && !ROUTES[view]) {
    location.replace('#/' + DEFAULT_VIEW)
    return
  }
  if (view === currentView && ROUTES[view]) {
    // The anchor is a section (the tutorial): scroll, with no remount.
    if (ROUTES[view].anchorIsSection) {
      if (anchor) {
        scrollToAnchor(anchor)
      }
      return
    }
    // The anchor is a view parameter (sample/<file>): the same value is already mounted, a
    // changed one (another sample) means a remount.
    if (anchor === currentAnchor) {
      return
    }
  }
  await mount(view, anchor)
}

addEventListener('hashchange', route)

// The browser's offer to install the page as an app (Chrome, Edge, Android) arrives once, possibly before
// any view exists: it is kept here, and the kiosk's gate offers it behind a button. The other views make no
// use of it, so the browser's own banner is held back everywhere. 'ollin-install-state' says it changed.
window.addEventListener('beforeinstallprompt', (e) => {
  e.preventDefault()
  window.__installPrompt = e
  window.dispatchEvent(new Event('ollin-install-state'))
})
window.addEventListener('appinstalled', () => {
  window.__installPrompt = null
  window.dispatchEvent(new Event('ollin-install-state'))
})

// Startup: reopen the LAST route visited (remembered on every mount, `run` excepted). It is
// restored when the tab is reopened "bare", with no explicit route, OR when the app is installed
// (a frozen launch URL rather than the last position). Otherwise — a browser tab with an
// explicit route, a deep link, a bookmark — that route wins. With no remembered route the
// default is the home screen.
function boot() {
  let last = null
  try {
    last = localStorage.getItem(LAST_HASH_KEY)
  } catch (_) {}
  // NEVER override an EXPLICIT navigation to a transient view: the "Full screen" button opens
  // index.html#/run in a new context, and in installed mode the restoration below would replace
  // it with the last route (which never includes `run`), so full screen would no longer start.
  // The same goes for #/play, whose address is what an installed kiosk relaunches.
  const explicitTransient = ROUTES[parseHash().view]?.transient
  if (!explicitTransient && last && (isStandaloneApp() || !location.hash) && location.hash !== last) {
    location.hash = last   // triggers hashchange, hence route()
    return
  }
  route()
}
boot()

// State of the GitHub Pages deployment: one check, non-blocking. Since V = Date.now(), a load
// ALWAYS fetches the last SUCCESSFUL deployment, so it is enough to look at the STATUS of the
// last github-pages deployment:
//   in_progress, queued, pending  a new version is on its way (offer to reload)
//   failure, error                the last deployment failed (we are seeing the previous version)
//   success (or an unreachable, rate-limited API)  stay silent, we are up to date.
// The repository is public and api.github.com allows CORS. Best-effort:
//  - the GitHub token (the author's, through pg-github) is used when present, which raises the
//    limit from 60 to 5000 requests an hour;
//  - a TERMINAL result is cached for two minutes (sessionStorage), which avoids hitting the API
//    on every reload (useful behind a shared NAT). The transient state, a deployment under way,
//    is NOT cached, so "Reload" always sees fresh state.
const DEPLOY_REPO = 'ludowik/ollin'
const DEPLOY_CACHE_KEY = 'ollin-deploy-state'
const DEPLOY_DISMISS_KEY = 'ollin-deploy-dismissed'
const DEPLOY_TTL = 120000
const TRANSIENT = ['in_progress', 'queued', 'pending']

async function checkPagesDeploy() {
  // Pointless in a transient view, where a program is running: no banner over it, and no API calls
  // from that view. The kiosk must show nothing but its program.
  if (ROUTES[parseHash().view]?.transient) return
  let state = null
  try {
    const cached = JSON.parse(sessionStorage.getItem(DEPLOY_CACHE_KEY) || 'null')
    if (cached && (Date.now() - cached.t) < DEPLOY_TTL) {
      state = cached.state
    } else {
      const token = localStorage.getItem('ollin-gh-token')   // authenticated, hence a 5000/h limit
      const headers = { Accept: 'application/vnd.github+json' }
      if (token) headers.Authorization = 'Bearer ' + token
      const api = (p) => fetch('https://api.github.com/repos/' + DEPLOY_REPO + p, { headers, cache: 'no-store' })
        .then(r => (r.ok ? r.json() : Promise.reject(r.status)))
      const deps = await api('/deployments?environment=github-pages&per_page=1')
      if (Array.isArray(deps) && deps.length) {
        const st = await api('/deployments/' + deps[0].id + '/statuses?per_page=1')
        state = Array.isArray(st) && st[0] ? st[0].state : null
      }
      // Only stable states are cached, so an "under way" state is always checked again.
      if (state && !TRANSIENT.includes(state)) {
        try { sessionStorage.setItem(DEPLOY_CACHE_KEY, JSON.stringify({ t: Date.now(), state })) } catch (_) {}
      }
    }
  } catch (_) { return /* offline, rate-limited or private: stay silent */ }
  // No nagging: once the user has dismissed the banner for THIS state, we say no more for the
  // session (a change of state shows it again).
  let dismissed = null
  try { dismissed = sessionStorage.getItem(DEPLOY_DISMISS_KEY) } catch (_) {}
  if (dismissed === state) return
  if (TRANSIENT.includes(state)) {
    showDeployBanner('⏳ A new version is deploying - reload in a moment.', true, state)
  } else if (state === 'failure' || state === 'error') {
    showDeployBanner('⚠ The last deployment failed - you are seeing the previous version.', false, state)
  }
}

// A banner anchored at the BOTTOM, so it does not cover the toolbar; styled in index.html.
function showDeployBanner(msg, offerReload, state) {
  if (document.getElementById('deploy-banner')) return
  const bar = document.createElement('div')
  bar.id = 'deploy-banner'
  const txt = document.createElement('span'); txt.className = 'msg'; txt.textContent = msg
  bar.appendChild(txt)
  if (offerReload) {
    const rb = document.createElement('button')
    rb.className = 'reload'; rb.textContent = 'Reload'
    rb.addEventListener('click', () => hardReload())
    bar.appendChild(rb)
  }
  const close = document.createElement('button')
  close.className = 'close'; close.textContent = '✕'; close.title = 'Close'
  close.addEventListener('click', () => {
    bar.remove()
    try { sessionStorage.setItem(DEPLOY_DISMISS_KEY, state) } catch (_) {}
  })
  bar.appendChild(close)
  document.body.appendChild(bar)
}
checkPagesDeploy()

// Use without a network (sw.js). An installed app keeps what it needs, a few seconds after its start so as not to
// hold it back: the kiosk its program, the others the site. A tab downloads nothing that was not asked for.
// 'ollin-offline-state' says that window.__ollinOffline changed.
async function installOffline() {
  if (!('serviceWorker' in navigator) || window !== window.top) return
  try {
    await navigator.serviceWorker.register('sw.js', { updateViaCache: 'none' })
    if (!isStandaloneApp()) return
    navigator.storage?.persist?.().catch(() => {})
    await new Promise((resolve) => setTimeout(resolve, 3000))
    const { view, anchor } = parseHash()
    const kept = await caches.has('ollin-kept')      // the first time only is worth a word
    const { keepOffline } = await import('./lib/pg-offline.js?v=' + V)
    const { sampleFromAnchor } = await import('./lib/pg-run.js?v=' + V)
    await keepOffline(ROUTES[view]?.lock ? sampleFromAnchor(anchor) || '' : null, (state) => {
      window.__ollinOffline = state
      window.dispatchEvent(new Event('ollin-offline-state'))
      if (state === 'ready' && !kept && !ROUTES[parseHash().view]?.transient) {
        import('./lib/pg-thumb.js?v=' + V).then((m) => m.showNotice('Ollin now works without a network.'))
      }
    })
  } catch (e) {
    console.error('offline:', e)
  }
}
installOffline()
