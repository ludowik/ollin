// RUN view (standalone full-screen execution) — init(ctx), called by app.js once the
// views/run.html fragment is mounted.
//   ctx = { root, getOllin, hardReload, navigate, v }
// It reloads the ACTIVE project from IndexedDB (written by the playground) and runs it through
// the SHARED logic (pg-run.js), with the same preloading and error handling as the playground's
// inline Run.

export async function init(ctx) {
  const { getOllin } = ctx
  const engine = getOllin()        // downloaded while the program is read
  engine.catch(() => {})           // told where it is awaited
  let mod = null   // the WASM module, captured by stop(); nothing smuggled through a global

  // Shared modules, cache-busted with the app's version token: one session reuses the same URL,
  // so the module registry does not grow.
  // Independent, so together: one after the other they cost a trip to the server each.
  const [Store, Thumb, Run, { pinToVisualViewport, keepPageAtTop }] = await Promise.all([
    import('../lib/pg-provider.js?v=' + ctx.v).then((m) => m.getProvider(ctx.v)),
    import('../lib/pg-thumb.js?v=' + ctx.v),   // the picture of a project's tile
    import('../lib/pg-run.js?v=' + ctx.v),
    import('../lib/pg-viewport.js?v=' + ctx.v),
  ])
  const { loadProjectIntoRuntime, launchProgram, resumeLoop, leaveProgram, sampleScope, sampleFromAnchor, fetchSample, watchRenderArea } = Run

  // The full-screen bar sticks to the top of the visible area when the keyboard opens. PHONES
  // only, not tablets or iPads, which get the desktop interface: a coarse pointer AND a small
  // screen (a short side under 600px separates phones, at most ~430, from iPads, at least 744).
  const isPhone = !!(window.matchMedia && window.matchMedia('(pointer: coarse)').matches)
               && Math.min(window.screen.width, window.screen.height) < 600
  const unpinViewport = isPhone ? pinToVisualViewport() : () => {}
  const unscroll = keepPageAtTop()

  const statusEl = document.getElementById('status')
  const outEl    = document.getElementById('out')
  const canvasEl = document.getElementById('canvas')   // the SHARED canvas, from the shell

  // Reparent the shared canvas into this view's graphics area.
  const pane = document.getElementById('output-pane')
  canvasEl.style.display = 'none'
  pane.appendChild(canvasEl)
  const unwatchArea = watchRenderArea(pane)   // a rotation resizes the pane: the engine follows (gfx.fitArea)

  // The bar (run.html) is out while the program loads, and brought back by its button. It folds after BAR_SECONDS without
  // a touch on it; on an area wider than it is tall, where it covers the program, as soon as the program runs or is touched. A text keeps it in its place above, where it hides no line.
  const bar = document.getElementById('bar')
  const unfoldBtn = document.getElementById('unfold')
  const BAR_SECONDS = 5
  const upright = window.matchMedia('(orientation: portrait)')
  let foldTimer = 0
  const foldBar = () => bar.classList.remove('open')
  const foldLater = () => {
    clearTimeout(foldTimer)
    foldTimer = setTimeout(() => (paused ? foldLater() : foldBar()), BAR_SECONDS * 1000)
  }
  const foldUnlessUpright = () => (upright.matches ? foldLater() : foldBar())
  unfoldBtn.addEventListener('click', () => {
    bar.classList.add('open')
    foldLater()
  })
  bar.addEventListener('pointerdown', foldLater)
  pane.addEventListener('pointerdown', () => { if (!paused && !upright.matches) foldBar() })

  function showText(text) {
    bar.classList.remove('folds')
    outEl.style.display    = 'block'
    canvasEl.style.display = 'none'
    outEl.textContent = (text && String(text).length) ? String(text) : '(no output)'
    outEl.className   = (text && String(text).startsWith('error:')) ? 'err' : 'ok'
  }

  // A project with no thumbnail gets one a few seconds into the run (never an example read from the
  // repository: it has no project to keep it in). Cancelled by a restart and when the view goes.
  let cancelThumb = null
  function scheduleThumbnail() {
    if (cancelThumb) cancelThumb()
    cancelThumb = Thumb.scheduleAutoThumbnail({
      mod,
      store: Store,
      project: exampleFile ? null : project,
      isCurrent: () => !capturing,
      report: Thumb.showNotice,
    })
  }

  // (Re)starts the current program. Used both at startup and by "Reload".
  async function launch() {
    if (cancelThumb) cancelThumb()
    cancelThumb = null
    statusEl.textContent = ''
    clearTimeout(foldTimer)      // it stays out while the program loads
    bar.classList.add('folds', 'open')
    const entryName = project ? (project.entry || '') : (exampleFile || '')
    await launchProgram(mod, {
      code,
      entryName,
      dataScope: exampleFile ? sampleScope(exampleFile) : (project && project.id),
      v: ctx.v,
      pane,
      canvasEl,
      hooks: {
        onError:   (msg) => { statusEl.textContent = ''; showText(msg) },
        // A graphics program: keyboard focus goes to the canvas, for interactive programs.
        // preventScroll, otherwise mobile scrolls to bring the canvas into the viewport.
        onRunning: () => {
          statusEl.textContent = ''
          foldUnlessUpright()
          try { canvasEl.focus({ preventScroll: true }) } catch (_) {}
          scheduleThumbnail()
        },
        onOutput:  (out) => showText(out),
      },
    })
  }

  // Execution controls: Reload, Restart, Pause/Resume. TWO distinct restarts:
  //  • "Reload" reloads the PAGE, hence a new WASM instance, from a fresh module.
  //  • "Restart" runs again WITHIN THE SAME WASM instance, with no reload: faster, with no
  //    reload flash, and safe since the object pools' re-entrance was fixed (see
  //    MapPool::release).
  const reloadBtn   = document.getElementById('reload-btn')
  const relaunchBtn = document.getElementById('relaunch-btn')
  const pauseBtn    = document.getElementById('pause-btn')
  const ICON_PAUSE = '<svg width="13" height="13" viewBox="0 0 16 16" fill="currentColor"><rect x="3.5" y="2.5" width="3.2" height="11" rx="1"/><rect x="9.3" y="2.5" width="3.2" height="11" rx="1"/></svg>'
  const ICON_PLAY  = '<svg width="13" height="13" viewBox="0 0 16 16" fill="currentColor"><path d="M4 2.5l9 5.5-9 5.5z"/></svg>'
  let paused = false
  function setPauseUI() {
    if (!pauseBtn) return
    pauseBtn.innerHTML = paused ? ICON_PLAY + '<span class="bar-label">Resume</span>'
                                : ICON_PAUSE + '<span class="bar-label">Pause</span>'
  }
  if (pauseBtn) {
    pauseBtn.addEventListener('click', () => {
      if (!mod) return
      if (paused) {
        resumeLoop(mod)
        paused = false
      } else {
        try { mod.pauseMainLoop() } catch (_) {}
        paused = true
      }
      setPauseUI()
    })
  }
  // Screenshot, stored as a PNG resource of the project. The capture is produced by the ENGINE at
  // the end of a frame, the only moment when the framebuffer holds the composed screen: without
  // preserveDrawingBuffer, canvas.toDataURL would give an empty image. Hence the round trip —
  // request_capture files the request, then we wait for a frame to deliver the PNG.
  const shotBtn = document.getElementById('shot-btn')

  function stamp() {
    const d = new Date()
    const p = (n) => String(n).padStart(2, '0')
    return `${d.getFullYear()}${p(d.getMonth() + 1)}${p(d.getDate())}-${p(d.getHours())}${p(d.getMinutes())}${p(d.getSeconds())}`
  }

  // One capture at a time: two clicks close together would tread on each other, the request
  // being a single piece of state on the engine's side, and the first to arrive taking the PNG
  // away — the second would wait in vain and then report a failure.
  let capturing = false

  async function capture() {
    if (!mod || !mod.requestCapture || capturing) return
    if (!project) {
      // A sample read from the repository has no resources to store the image in.
      statusEl.textContent = 'capture: create a project from this example'
      return
    }
    capturing = true
    try {
      await takeShot()
    } finally {
      capturing = false
    }
  }

  async function takeShot() {
    // While paused no frame goes by, so the loop is resumed for the length of the capture.
    const wasPaused = paused
    if (wasPaused) {
      resumeLoop(mod)
    }
    statusEl.textContent = 'capture…'
    mod.requestCapture()
    const b64 = await Thumb.waitCapture(mod)
    if (wasPaused) {
      try { mod.pauseMainLoop() } catch (_) {}
    }
    if (!b64) {
      statusEl.textContent = 'no screenshot available (nothing was rendered)'
      return
    }
    project.resources = project.resources || {}
    // A FREE name: the timestamp is to the second, so two captures close together would share a
    // key and the second would overwrite the project's first image.
    let name = 'capture-' + stamp() + '.png'
    for (let n = 2; project.resources[name] !== undefined; n++)
      name = 'capture-' + stamp() + '-' + n + '.png'
    project.resources[name] = { b64, ext: 'png' }
    // A capture the user asked for REPLACES the picture the project's tile shows, flat or not.
    // A picture that cannot be turned into a thumbnail must not lose the capture: the old tile stays.
    try { project.thumbnail = await Thumb.thumbnailFromPng(b64) } catch (_) {}
    await Store.saveProject(project)
    // Immediately usable by the program (image.load(name)), like an image added from the
    // editor.
    try { if (mod.preloadImage) mod.preloadImage(name, b64, 'png') } catch (_) {}
    statusEl.textContent = name
  }

  if (shotBtn) {
    shotBtn.addEventListener('click', () => { capture() })
  }
  if (reloadBtn) {
    reloadBtn.addEventListener('click', () => {
      location.reload()   // a brand-new WASM module (the safe path, and it keeps the #/run/… hash)
    })
  }
  if (relaunchBtn) {
    relaunchBtn.addEventListener('click', () => {
      // An IN-PLACE restart: it runs again in the SAME WASM instance, with no page reload.
      if (paused) {
        if (mod) resumeLoop(mod)
        paused = false
        setPauseUI()
      }
      launch()
    })
  }

  const stop = () => {
    if (cancelThumb) cancelThumb()
    clearTimeout(foldTimer)
    unwatchArea()
    leaveProgram(mod)
    unpinViewport()
    unscroll()
  }

  // Two sources: either a SAMPLE read straight from the repository (the #/run/sample/<file>
  // route, fetched fresh, so a refresh takes the repository's version again), or the ACTIVE
  // PROJECT from IndexedDB.
  const exampleFile = sampleFromAnchor(ctx.anchor)
  // The links to the editor preserve the current sample; otherwise they would go back to project mode.
  const debugLink = document.getElementById('debug-link')
  if (exampleFile) {
    for (const link of [debugLink, document.getElementById('editor-link')]) {
      link.setAttribute('href', '#/playground/sample/' + exampleFile)
    }
  }
  // On the page rather than in the route: reloading the editor must not start the program again.
  // Not for a click that opens another tab.
  debugLink.addEventListener('click', (e) => {
    if (!e.ctrlKey && !e.metaKey && !e.shiftKey) window.__ollinDebugOnOpen = true
  })
  let project = null
  let code = null
  document.getElementById('install-link').addEventListener('click', async () => {
    const App = await import('../lib/pg-app.js?v=' + ctx.v)
    if (exampleFile) App.openToInstall(ctx, 'sample/' + exampleFile)
    else if (project) App.openToInstall(ctx, await App.projectAnchor(project))
  })
  if (exampleFile) {
    try {
      code = await fetchSample(exampleFile, ctx.v)   // it rejects on a 404, so an HTML page is never run
    } catch (e) {
      statusEl.textContent = ''
      showText('error: ' + (e && e.message ? e.message : 'example not found: ' + exampleFile))
      return stop
    }
  } else {
    try {
      await Store.init()
      const id = Store.getActiveId()
      if (id) project = await Store.getProject(id)
    } catch (_) {}
    code = (project && project.files) ? (project.files[project.entry] ?? '') : null
    if (project === null || code === null) {
      statusEl.textContent = ''
      showText('error: no project. Open this mode from the editor, with the "Full screen" button.')
      return stop
    }
  }

  try {
    mod = await engine
  } catch (err) {
    statusEl.textContent = ''
    showText('error: WASM — ' + (err?.message ?? err))
    return stop
  }

  loadProjectIntoRuntime(mod, project)
  launch()

  return stop
}
