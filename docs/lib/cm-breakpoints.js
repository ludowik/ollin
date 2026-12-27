// The debugger's marks in the editor: the breakpoints, set and removed by a click on a line number, and the line where
// the program is stopped. A breakpoint follows its line while the text above it changes.
import {
  StateField, StateEffect, RangeSet, MapMode, EditorView, lineNumbers, Decoration, GutterMarker, gutterLineClass,
} from '../vendor/codemirror.js'

// It goes with the text of its line, down when a line is inserted above and up when that one is deleted, and away only
// with this text. (By default, deleting the character before it is enough.)
const breakpoint = new (class extends GutterMarker {
  elementClass = 'cm-breakpoint'
  startSide = 1
  endSide = 1
  mapMode = MapMode.TrackDel
})()
const stoppedLine = Decoration.line({ class: 'cm-stopped' })

const toggle = StateEffect.define()       // the start of a line
const setStopped = StateEffect.define()   // the start of a line, or null

const breakpoints = StateField.define({
  create: () => RangeSet.empty,
  update(set, tr) {
    set = set.map(tr.changes)
    for (const e of tr.effects) {
      if (!e.is(toggle)) continue
      const end = tr.newDoc.lineAt(e.value).to   // a mark whose line was joined to this one is further on
      let had = false
      set.between(e.value, end, () => { had = true })
      set = had ? set.update({ filter: (from) => from < e.value || from > end })
        : set.update({ add: [breakpoint.range(e.value)] })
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

// The numbers of the lines that carry a breakpoint.
function linesOf(state) {
  const lines = new Set()
  state.field(breakpoints).between(0, state.doc.length, (from) => { lines.add(state.doc.lineAt(from).number) })
  return [...lines]
}

// The line numbers and all of the above. `onChange(lines)` is told when the set of lines is no longer the same.
export function debugMarks(onChange) {
  return [
    breakpoints,
    stopped,
    lineNumbers({
      domEventHandlers: {
        click(view, block) {
          view.dispatch({ effects: toggle.of(block.from) })
          return true
        },
      },
    }),
    EditorView.updateListener.of((update) => {
      if (update.startState.field(breakpoints) === update.state.field(breakpoints)) return
      const lines = linesOf(update.state)
      if (String(lines) !== String(linesOf(update.startState))) onChange(lines)
    }),
    EditorView.baseTheme({
      '.cm-lineNumbers .cm-gutterElement': { cursor: 'pointer' },
      '.cm-lineNumbers .cm-gutterElement.cm-breakpoint': { background: '#f87171', color: '#0f1117', borderRadius: '3px' },
      '.cm-line.cm-stopped': { background: 'rgba(251,191,36,0.24)', boxShadow: 'inset 3px 0 0 #fbbf24' },
    }),
  ]
}

// The breakpoints of a file, put on a state that has just been created for it.
export function withBreakpoints(state, lines) {
  const known = lines.filter((n) => n <= state.doc.lines)
  return known.length ? state.update({ effects: known.map((n) => toggle.of(lineStart(state, n))) }).state : state
}

// Shows where the program is stopped (null: nowhere).
export function showStopped(view, line) {
  const at = line === null ? null : lineStart(view.state, line)
  const effects = [setStopped.of(at)]
  if (at !== null) effects.push(EditorView.scrollIntoView(at, { y: 'center' }))
  view.dispatch({ effects })
}
