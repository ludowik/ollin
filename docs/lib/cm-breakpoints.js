// The debugger's marks in the editor: the breakpoints, set and removed by a click on a line number, and the line where
// the program is stopped. A breakpoint follows its line while the text above it changes. A long press, or a right click, asks
// for the condition it stops on.
// A list of breakpoints holds the number of a line or, with a condition, { line, condition }.
import {
  StateField, StateEffect, RangeSet, MapMode, EditorView, lineNumbers, Decoration, GutterMarker, gutterLineClass,
} from '../vendor/codemirror.js'

// It goes with the text of its line, down when a line is inserted above and up when that one is deleted, and away only
// with this text. (By default, deleting the character before it is enough.)
class Breakpoint extends GutterMarker {
  constructor(condition) {
    super()
    this.condition = condition
    this.elementClass = condition ? 'cm-breakpoint cm-conditional' : 'cm-breakpoint'
  }
  eq(other) { return this.condition === other.condition }
  startSide = 1
  endSide = 1
  mapMode = MapMode.TrackDel
}
const stoppedLine = Decoration.line({ class: 'cm-stopped' })

const setBreakpoint = StateEffect.define()   // { at: the start of a line, condition: '' for none, null to remove it }
const setStopped = StateEffect.define()   // the start of a line, or null

const breakpoints = StateField.define({
  create: () => RangeSet.empty,
  update(set, tr) {
    set = set.map(tr.changes)
    for (const e of tr.effects) {
      if (!e.is(setBreakpoint)) continue
      const { at, condition } = e.value
      const end = tr.newDoc.lineAt(at).to   // a mark whose line was joined to this one is further on
      set = set.update({
        filter: (from) => from < at || from > end,
        add: condition === null ? [] : [new Breakpoint(condition).range(at)],
      })
    }
    return set
  },
  provide: (field) => gutterLineClass.from(field),
})

const stopped = StateField.define({
  create: () => null,
  update(at, tr) {
    if (at !== null) at = tr.changes.mapPos(at, 1)
    for (const e of tr.effects) {
      if (e.is(setStopped)) at = e.value
    }
    return at
  },
  provide: (field) => EditorView.decorations.compute([field, 'doc'], (state) => {
    const at = state.field(field)
    return at === null ? Decoration.none : Decoration.set([stoppedLine.range(state.doc.lineAt(at).from)])
  }),
})

const lineStart = (state, line) => state.doc.line(Math.max(1, Math.min(line, state.doc.lines))).from

// The breakpoints, one a line.
function listOf(state) {
  const lines = new Map()
  state.field(breakpoints).between(0, state.doc.length, (from, _, mark) => {
    lines.set(state.doc.lineAt(from).number, mark.condition)
  })
  return [...lines].map(([line, condition]) => (condition ? { line, condition } : line))
}

const HOLD_MS = 450
const MOVE_PX = 10

// The gestures on a line number. iOS tells of no long press, hence the timer.
function gestures(askCondition) {
  let timer = null
  let start = null
  let held = false   // the press has been answered: the click and the menu that end it are not another one

  const conditionAt = (view, at) => {
    let condition = null
    view.state.field(breakpoints).between(at, view.state.doc.lineAt(at).to, (_, __, mark) => { condition = mark.condition })
    return condition
  }
  const ask = (view, at) => {
    const condition = askCondition(view.state.doc.lineAt(at).number, conditionAt(view, at) || '')
    if (condition !== null) view.dispatch({ effects: setBreakpoint.of({ at, condition }) })
  }
  const release = () => { clearTimeout(timer) }
  return {
    click(view, block) {
      if (!held) {
        const condition = conditionAt(view, block.from) === null ? '' : null
        view.dispatch({ effects: setBreakpoint.of({ at: block.from, condition }) })
      }
      held = false
      return true
    },
    contextmenu(view, block) {
      release()
      if (!held) {
        held = start !== null
        ask(view, block.from)
      }
      return true
    },
    touchstart(view, block, e) {
      release()
      held = false
      start = e.touches.length === 1 ? { x: e.touches[0].clientX, y: e.touches[0].clientY } : null
      if (start) {
        timer = setTimeout(() => {
          held = true
          ask(view, block.from)
        }, HOLD_MS)
      }
      return false
    },
    touchmove(view, block, e) {
      const touch = e.touches[0]
      if (start && Math.hypot(touch.clientX - start.x, touch.clientY - start.y) > MOVE_PX) release()
      return false
    },
    touchend() {
      release()
      start = null
      const answered = held
      setTimeout(() => { held = false }, HOLD_MS)   // past the click of this press, if there is one
      return answered
    },
    touchcancel() {
      release()
      start = null
      return false
    },
  }
}

// The line numbers and all of the above. `onChange(list)` is told when the breakpoints are no longer the same;
// `askCondition(line, condition)` gives the new condition, '' for none and null to change nothing.
export function debugMarks(onChange, askCondition) {
  return [
    breakpoints,
    stopped,
    lineNumbers({ domEventHandlers: gestures(askCondition) }),
    EditorView.updateListener.of((update) => {
      if (update.startState.field(breakpoints) === update.state.field(breakpoints)) return
      const list = listOf(update.state)
      if (JSON.stringify(list) !== JSON.stringify(listOf(update.startState))) onChange(list)
    }),
    EditorView.baseTheme({
      '.cm-lineNumbers .cm-gutterElement': {
        cursor: 'pointer', '-webkit-user-select': 'none', userSelect: 'none', '-webkit-touch-callout': 'none',
      },
      '.cm-lineNumbers .cm-gutterElement.cm-breakpoint': { background: '#f87171', color: '#0f1117', borderRadius: '3px' },
      '.cm-lineNumbers .cm-gutterElement.cm-conditional': {
        background: 'transparent', color: '#f87171', boxShadow: 'inset 0 0 0 2px #f87171',
      },
      '.cm-line.cm-stopped': { background: 'rgba(251,191,36,0.24)', boxShadow: 'inset 3px 0 0 #fbbf24' },
    }),
  ]
}

// The breakpoints of a file, put on a state that has just been created for it.
export function withBreakpoints(state, list) {
  const effects = list
    .map((b) => (typeof b === 'number' ? { line: b, condition: '' } : b))
    .filter(({ line }) => line <= state.doc.lines)
    .map(({ line, condition }) => setBreakpoint.of({ at: lineStart(state, line), condition }))
  return effects.length ? state.update({ effects }).state : state
}

// Shows where the program is stopped (null: nowhere).
export function showStopped(view, line) {
  const at = line === null ? null : lineStart(view.state, line)
  const effects = [setStopped.of(at)]
  if (at !== null) effects.push(EditorView.scrollIntoView(at, { y: 'center' }))
  view.dispatch({ effects })
}
