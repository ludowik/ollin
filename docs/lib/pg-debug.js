// The playground's debugger: it runs a program in the debug engine (src/debugger.h), inside an <iframe> (views/debug.js),
// and shows its state in a panel each time it stops. startDebug opens a session and returns what drives it.

const RUN = /^(continue|into|over|out)$/

// The two halves of the conversation with the engine. It asks for a command when the program stops (`wait`) and, during a
// long computation, whether there is one (`breathe`); between two frames of a running program it is told directly.
function createLink(onStop) {
  let engine = null
  let stopped = false
  let answer = null          // resolves the engine's wait
  let asked = null           // resolves `ask` with the engine's next message
  let last = Promise.resolve()   // what the stopped engine is told goes one after the other
  let breathing = false
  let queue = []

  const tell = (command) => {
    const resolve = answer
    answer = null
    resolve(command)
  }
  const inTurn = (action) => {
    last = last.then(() => (answer ? action() : null))
    return last
  }

  // A question to the stopped engine: null if it runs by then.
  const ask = (command) => inTurn(() => new Promise((resolve) => {
    asked = resolve
    tell(command)
  }))

  return {
    ask,
    connect(m) { engine = m },
    isStopped: () => stopped,
    wait(message) {
      const state = JSON.parse(message)
      return new Promise((resolve) => {
        answer = resolve
        if (asked) {
          const done = asked
          asked = null
          done(state)
        } else {
          stopped = true
          onStop(state)
        }
      })
    },
    async breathe() {
      breathing = true
      await new Promise((resolve) => setTimeout(resolve))
      breathing = false
      const commands = queue.join('\n')
      queue = []
      return commands
    },
    // An order, which has no answer: `pause` and `breakpoints` at any time, the others once stopped.
    send(command) {
      if (RUN.test(command)) {
        stopped = false
        inTurn(() => { tell(command) })
      } else if (stopped) {
        ask(command)
      } else if (breathing) {
        queue.push(command)
      } else if (engine) {
        engine.debugCommand(command)
      }
    },
  }
}

const el = (tag, className, text) => {
  const node = document.createElement(tag)
  if (className) node.className = className
  if (text !== undefined) node.textContent = text
  return node
}

// The variables of a stopped program, as trees whose branches are asked for when they open. What was open stays open at
// the next stop, and a value that changed since the last one is marked.
// What the last step changed and the variables of the call shown go in `near`, the rest in `far`, below the call stack; the
// expressions the user watches are above all of them, in `watch`, and `unwatch(expression)` lets one go.
function createVariables(watch, near, far, link, unwatch) {
  const open = new Set()
  let before = new Map()
  let now = new Map()

  // Adds the row of a variable; what opens it is returned if it was open at the last stop.
  function add(parent, variable, path) {
    const item = parent.appendChild(el('div'))
    const head = el(variable.ref === undefined ? 'div' : 'button', 'dbg-var-head')
    const arrow = el('span', 'dbg-arrow')
    if (variable.error) {
      head.append(arrow, el('span', 'dbg-name', variable.name), el('span', 'dbg-value dbg-none', variable.error))
      item.appendChild(head)
      return null
    }
    const value = el('span', 'dbg-value' + (variable.type === 'string' ? ' dbg-string' : ''), variable.text)
    head.append(arrow, el('span', 'dbg-name', variable.name), el('span', 'dbg-type', '(' + variable.type + ')'), value)
    item.appendChild(head)
    now.set(path, variable.text)
    if (before.has(path) && before.get(path) !== variable.text) value.classList.add('changed')
    if (variable.ref === undefined) return null

    const children = el('div', 'dbg-children')
    item.appendChild(children)
    const setOpen = (isOpen) => {
      children.hidden = !isOpen
      arrow.textContent = isOpen ? '▾' : '▸'
      head.setAttribute('aria-expanded', isOpen)
    }
    setOpen(false)
    const load = async (from) => {
      const answer = await link.ask('expand ' + variable.ref + ' ' + from)
      if (!answer) return false
      for (const child of answer.variables) {
        const reopen = add(children, child, path + '\u0000' + child.name)
        if (reopen) await reopen()
      }
      const shown = from + answer.variables.length
      if (shown < answer.total) {
        const more = el('button', 'dbg-more', (answer.total - shown) + ' more…')
        more.addEventListener('click', () => { more.remove(); load(shown) })
        children.appendChild(more)
      }
      return true
    }
    const unfold = async () => {
      if (!children.childElementCount && !(await load(0))) return
      setOpen(true)
      open.add(path)
    }
    head.addEventListener('click', () => {
      if (children.hidden) {
        unfold()
      } else {
        setOpen(false)
        open.delete(path)
      }
    })
    return open.has(path) ? unfold : null
  }

  // The rows of what is watched; returns what opens again those that were. `depth` is that of the call shown: a value is
  // compared with the one it had in the innermost call only.
  function drawWatched(list, depth) {
    watch.textContent = ''
    const later = []
    for (const variable of list) {
      const row = watch.appendChild(el('div', 'dbg-watched'))
      const reopen = add(row, variable, 'Watched ' + depth + '\u0000' + variable.name)
      if (reopen) later.push(reopen)
      const remove = row.appendChild(el('button', 'dbg-unwatch', '×'))
      remove.setAttribute('aria-label', 'Stop watching ' + variable.name)
      remove.addEventListener('click', () => unwatch(variable.name))
    }
    return later
  }

  let drawing = 0
  let shownDepth = 0
  // One after the other, until something else is drawn.
  async function reopenAll(later) {
    const mine = drawing
    for (const reopen of later) {
      if (mine !== drawing) return
      await reopen()
    }
  }
  return {
    async showWatched(list) {
      await reopenAll(drawWatched(list, shownDepth))
    },
    // `place` names the call the variables are those of, `depth` calls from the innermost: a value is compared with the one it
    // had in the same.
    async show({ changed = [], scopes, watched }, place, depth, isNewStop) {
      ++drawing
      shownDepth = depth
      if (isNewStop) {
        before = now
        now = new Map()
      }
      near.textContent = ''
      far.textContent = ''
      // The rows first, all of them; the branches that were open then come one after the other.
      const later = drawWatched(watched, depth)
      const drawGroup = (side, title, where, list) => {
        const group = side.appendChild(el('div'))
        group.appendChild(el('div', 'dbg-title', title))
        for (const variable of list) {
          const reopen = add(group, variable, where + '\u0000' + variable.name)
          if (reopen) later.push(reopen)
        }
      }
      if (changed.length) drawGroup(near, 'Changed', 'Changed', changed)
      for (const { title, own, variables } of scopes) {
        // The program's variables are the same ones, whether it is the call shown or not.
        drawGroup(own ? near : far, title, own && place !== 'program' ? place : title, variables)
      }
      await reopenAll(later)
    },
    clear() {
      ++drawing
      watch.textContent = ''
      near.textContent = ''
      far.textContent = ''
    },
  }
}

// Runs `program` ({ project, code, entryName, dataScope }) in `root`, the debugger's pane (playground.html).
//   breakpoints()       the breakpoints, { file: list } (cm-breakpoints.js)
//   watches()           the expressions to watch, a list; onWatches(list) keeps what it becomes
//   askWatch()          the text of a new one, or null
//   onPlace(file, line) shows a line of the program; onPlace(null) when it runs again
//   onKey(event)        a key pressed in the program's page
//   onFail(message)     the program ended on an error; the session stays open
export function startDebug(root, program, { breakpoints, watches, onWatches, askWatch, onPlace, onKey, onFail }) {
  const part = (name) => root.querySelector('.dbg-' + name)
  const statusEl = part('status'), errorEl = part('error'), stackEl = part('stack'), printEl = part('print')
  const buttons = [...root.querySelectorAll('[data-debug]')]
  const link = createLink(showStop)
  const variables = createVariables(part('watch'), part('near'), part('variables'), link,
    (expression) => setWatches(watches().filter((other) => other !== expression)))
  let running = false   // the program, stopped or not: neither loading nor ended

  const sendBreakpoints = () => link.send('breakpoints ' + JSON.stringify(breakpoints()))

  async function setWatches(list) {
    if (!link.isStopped()) return
    onWatches(list)
    const answer = await link.ask('watch ' + JSON.stringify(list))
    if (answer) variables.showWatched(answer.watched)
  }

  // `message`: what is wrong. After an error of the program (`failed`), it can only go on to its end.
  function setState(text, depth, message = '', failed = false) {
    root.classList.toggle('stopped', depth > 0)
    root.classList.toggle('failed', failed)
    statusEl.textContent = text
    errorEl.textContent = message
    const canStep = depth > 0 && !failed
    const enabled = { pause: running && depth === 0, continue: depth > 0, into: canStep, over: canStep, out: canStep && depth > 1 }
    for (const button of buttons) button.disabled = !enabled[button.dataset.debug]
  }

  function showStop(state) {
    const top = state.frames[0]
    setState({ breakpoint: 'Breakpoint', pause: 'Paused', step: 'Stopped', error: 'Error' }[state.reason] + ', line ' + top.line,
             state.frames.length, state.message, state.reason === 'error')
    stackEl.textContent = ''
    state.frames.forEach((frame, i) => {
      const call = el('button', 'dbg-call')
      call.classList.toggle('active', i === 0)
      call.append(el('span', 'dbg-name', frame.name), el('span', 'dbg-at', frame.file.split('/').pop() + ':' + frame.line))
      call.addEventListener('click', async () => {
        const answer = await link.ask('frame ' + i)
        if (!answer) return
        for (const other of stackEl.children) other.classList.toggle('active', other === call)
        onPlace(frame.file, frame.line)
        variables.show(answer, frame.name, i, false)
      })
      stackEl.appendChild(call)
    })
    onPlace(top.file, top.line)
    variables.show(state, top.name, 0, true)
  }

  function act(action) {
    const button = buttons.find((b) => b.dataset.debug === action)
    if (button.disabled) return
    if (action === 'pause') {
      statusEl.textContent = 'Pausing…'
    } else {
      setState('Running', 0)
      onPlace(null)
      frame.contentWindow.focus()
    }
    link.send(action)
  }

  function end(text) {
    running = false
    setState(text, 0)
    onPlace(null)
  }

  window.__ollinDebugSession = {
    ...program,
    wait: link.wait,
    breathe: link.breathe,
    isRun: (command) => RUN.test(command),
    ready(m) {
      link.connect(m)
      sendBreakpoints()
      link.send('watch ' + JSON.stringify(watches()))
      link.send('entry')   // it stops before its first line, and is run from there
      running = true
      setState('Running', 0)
    },
    print(text) {
      printEl.appendChild(el('div', '', text))
      while (printEl.childElementCount > 500) printEl.firstChild.remove()
      printEl.scrollTop = printEl.scrollHeight
    },
    finished: () => end('The program has ended'),
    fail(message) {
      end('The program failed')
      onFail(message)
    },
    key: onKey,
  }
  printEl.textContent = ''
  stackEl.textContent = ''
  setState('Loading…', 0)
  const frame = el('iframe')
  frame.title = 'The program'
  frame.allow = 'autoplay; camera; microphone; accelerometer; gyroscope; gamepad'
  frame.src = location.pathname + '#/debug'
  part('stage').replaceChildren(frame)

  const listeners = new AbortController()
  for (const button of buttons) {
    button.addEventListener('click', () => act(button.dataset.debug), { signal: listeners.signal })
  }

  part('add-watch').addEventListener('click', () => {
    const text = askWatch()
    if (text && !watches().includes(text)) setWatches([...watches(), text])
  }, { signal: listeners.signal })

  return {
    act,
    // The key that does the same thing whether the program is stopped or not.
    toggle: () => act(link.isStopped() ? 'continue' : 'pause'),
    sendBreakpoints,
    // The page goes away with the program, whatever it was doing.
    close() {
      listeners.abort()
      frame.remove()
      variables.clear()
      window.__ollinDebugSession = undefined
      onPlace(null)
    },
  }
}
