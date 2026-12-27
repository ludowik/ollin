// DEBUG view — init(ctx), called by app.js. It runs the program that the playground hands it, with the debug engine.
// A page of its own, in an <iframe>, because an engine is a page's: the canvas, the sound, what the program holds of the
// window. The playground closes it to stop the program, in whatever state it is.
export async function init(ctx) {
  const session = window.parent !== window && window.parent.__ollinDebugSession   // (lib/pg-debug.js)
  if (!session) {
    ctx.navigate('playground')
    return
  }
  const engine = ctx.getOllin()
  engine.catch(() => {})
  const Run = await import('../lib/pg-run.js?v=' + ctx.v)
  const pane = document.getElementById('output-pane')
  const canvasEl = document.getElementById('canvas')
  pane.appendChild(canvasEl)
  Run.watchRenderArea(pane)

  const sound = (action) => {
    for (const device of (window.miniaudio && window.miniaudio.devices) || []) {
      if (device && device.webaudio) device.webaudio[action]().catch(() => {})
    }
  }
  // The image of a program stopped while it draws, over the canvas. It is centred, as the canvas is and as a
  // gfx.viewport is in it.
  let picture = null
  const showPicture = (pixels, width, height, shownWidth, shownHeight) => {
    if (!picture) picture = pane.appendChild(document.createElement('canvas'))
    picture.width = width
    picture.height = height
    picture.getContext('2d').putImageData(new ImageData(new Uint8ClampedArray(pixels.buffer), width, height), 0, 0)
    picture.style.cssText = `display:block; pointer-events:none; width:${shownWidth}px; height:${shownHeight}px; `
      + `transform:${canvasEl.style.transform}`
  }

  // While the engine waits, nothing may be called in it but what it waits for.
  let waiting = false
  const awaited = async (answer) => {
    waiting = true
    const command = await answer
    waiting = false
    return command
  }

  window.__ollinPrint = session.print
  window.__ollinDebug = {
    wait: async (message) => {
      sound('suspend')
      const command = await awaited(session.wait(message))
      if (session.isRun(command)) {
        sound('resume')
        if (picture) picture.style.display = 'none'
      }
      return command
    },
    picture: showPicture,
    breathe: () => awaited(session.breathe()),
  }
  // The debugger's keys work wherever the focus is.
  window.addEventListener('keydown', session.key, true)

  try {
    const m = await engine
    const hidden = m.programHidden   // called when the page goes out of sight, whenever that is
    m.programHidden = (forGood) => { if (!waiting) hidden(forGood) }
    session.ready(m)
    Run.loadProjectIntoRuntime(m, session.project)
    await Run.launchProgram(m, {
      code: session.code,
      entryName: session.entryName,
      dataScope: session.dataScope,
      v: ctx.v,
      pane,
      canvasEl,
      hooks: {
        onError: session.fail,
        onRunning: () => canvasEl.focus({ preventScroll: true }),
        onOutput: session.finished,
      },
    })
  } catch (e) {
    session.fail('error: ' + (e && e.message ? e.message : e))
  }
}
