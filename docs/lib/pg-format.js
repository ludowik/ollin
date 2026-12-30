// On-demand Ollin formatter — reindentation by blocks, line by line and without an AST. It
// changes ONLY the indentation and the superfluous spaces, never the meaning. Conventions
// (see tests/syntax.ol):
//   func / if…then / while…do / for…do / class / try / enum → +1 level, closed by `end`
//   switch                                            → +1 (the level of the `case`s)
//   case / else (inside a switch) / default            → at the switch's level, body +1
//   case … do                                          → the `do` is an ordinary block of the
//     case's body; it shares the case's level and it is ITS `end` that closes it
//   else / elseif / catch                              → the line is outdented, the body is not
// A line that opens BOTH a block and a delimiter — `f(x, func()` — counts for ONE level only:
// the block "absorbs" the delimiters left open on its opening line, without which its body
// would be indented twice.
// Strings "…" and comments (## a line, ### a block ###) never have their content touched.
// On unbalanced blocks it returns { ok:false } and reformats nothing.

import { stringEnd } from './cm-lang.js'

const UNIT = '    '
// Every keyword opening a block closed by `end` (see docs/grammar.ebnf); `switch` and `do` are
// handled apart (their own stack, and an opener only at the start of a line).
const OPENERS = /\b(?:func|if|while|for|class|try|enum)\b/g
const count = (s, re) => (s.match(re) || []).length

// What an expression follows. An `if` there gives a VALUE — `x = if a then 1 else 2` — and is closed by no `end`.
const BEFORE_VALUE = new Set(['=', '(', ',', '[', '{', ':', ';', 'return', 'yield', 'in', 'throw', 'case', 'switch',
  'while', 'if', 'elseif'])

// Reads the lines of a program in order, and says of each what the blocks are made of: `read(line)` gives its code without
// the strings and the comments (a string leaves its quote, which tells that a value was there), the names of fields and the
// words of the value-ifs being masked, so that the `if`, `else`, `end`… left are those of statements. `ends` maps the
// number of a line, from 1, to that of the line whose `end` closes the block it opens; `inComment` says that the next line
// begins inside a ### comment.
function codeReader() {
  const open = []              // the blocks not closed yet, by the number of their line, and the value-ifs, by VALUE
  const heads = []             // the `if`s and `elseif`s waiting for their `then`: true for a value-if
  const VALUE = 0
  let line = 0, prev = '', loopHead = false, inRange = false
  const reader = { read, ends: new Map(), inComment: false }
  const inValue = () => open[open.length - 1] === VALUE

  function bare(s) {
    let r = '', i = 0
    while (true) {
      if (reader.inComment) {
        const close = s.indexOf('###', i)
        if (close < 0) return r
        reader.inComment = false
        i = close + 3
      }
      if (i >= s.length) return r
      if (s[i] === '"') {
        r += '"'
        i = stringEnd(s, i + 1)
      } else if (s.startsWith('###', i)) {
        reader.inComment = true
        i += 3
      } else if (s.startsWith('##', i)) {
        return r
      } else {
        r += s[i++]
      }
    }
  }

  function read(text) {
    line++
    if (prev === 'yield') prev = ''   // its values are on its own line: the next one is another statement
    const code = bare(text)
    return code.replace(/[A-Za-z_]\w*|\d[\w.]*|\.{3}|"|[^\s\w"]/g, (word, at) => {
      const before = prev
      const masked = '_'.repeat(word.length)
      prev = word
      if (/^[A-Za-z_]/.test(word) && (before === '.' || /^\s*:/.test(code.slice(at + word.length)))) {
        prev = 'field'   // `m.in` is a name, which no value follows
        return masked
      }
      let value = false
      switch (word) {
        case 'if':
          value = BEFORE_VALUE.has(before)
          open.push(value ? VALUE : line)
          heads.push(value)
          break
        case 'elseif':
          value = inValue()
          heads.push(value)
          break
        case 'then':
          value = heads.pop() === true
          break
        case 'else':
          value = inValue()
          if (value) open.pop()
          break
        case 'while': case 'for': loopHead = true; open.push(line); break
        case 'do':
          if (!loopHead) open.push(line)
          loopHead = false
          break
        case 'func': case 'class': case 'try': case 'enum': case 'switch': open.push(line); break
        case 'end': {
          const from = open.pop()
          if (from && from < line) reader.ends.set(from, line)
          break
        }
        case ';': inRange = true; break
        case '[': case ']':
          if (inRange) prev = 'range'   // `[1;3[` ends here: what follows is not in it
          inRange = false
          break
      }
      if (!value) return word
      if (word !== 'if' && word !== 'elseif') prev = '='   // a value follows the `then` and the `else` of a value-if
      return masked
    })
  }
  return reader
}

// The blocks that fold: a map from the number of a line, from 1, to that of the line whose `end` closes what it opens.
export function blockEnds(lines) {
  const reader = codeReader()
  for (const line of lines) reader.read(line)
  return reader.ends
}

export function formatOllin(src) {
  const lines = src.split('\n')
  const out = []
  // Stack of BLOCK contexts. Each entry is { kind: 'block'|'switch'|'case', absorb: the
  // delimiters left open on the block's opening line, already counted by it }.
  const st = []
  let delim = 0                 // depth of the open delimiters { [ ( (maps, arrays, calls)
  let absorbed = 0              // the sum of the stack's `absorb` values
  const reader = codeReader()
  const top = () => (st.length ? st[st.length - 1].kind : undefined)
  const pushBlock = (kind, absorb = 0) => { st.push({ kind, absorb }); absorbed += absorb }
  const popBlock = () => { const e = st.pop(); absorbed -= e.absorb; return e }
  const level = () => st.length + delim - absorbed

  for (const raw of lines) {
    const trimmed = raw.replace(/\s+$/, '')   // strips the trailing spaces
    const body = trimmed.trim()

    // A line that begins inside a ### comment is kept as it is, though code may follow the end of the comment.
    const verbatim = reader.inComment
    const code = reader.read(raw).trim()
    if (code === '' && (verbatim || body === '')) { out.push(trimmed); continue }

    const first = (code.match(/^([A-Za-z_]\w*)/) || [])[1] || ''
    const inSwitch = top() === 'case' || top() === 'caseblock' || top() === 'switch'

    let show = level()             // the indentation level the line is shown at

    if (first === 'end') {
      if (top() === 'caseblock') {
        // `case … do`: this `end` closes the body's do block; the case itself runs to the
        // next case or to the switch's `end`.
        st[st.length - 1].kind = 'case'
        show = level() - 1
      } else {
        if (top() === 'case') popBlock()            // the end of a case body
        if (st.length === 0) return { ok: false, error: 'an "end" with no block open' }
        const closed = popBlock()                   // closes the block or switch
        // `end` aligns with the line that opened the block: its absorbed delimiters still
        // count, since they are only closed here (`end)`).
        show = level() - closed.absorb
      }
    } else if (first === 'case' || first === 'default' ||
               (first === 'else' && inSwitch)) {
      if (top() === 'case') popBlock()              // end of the previous case
      show = level()                           // at the switch's level
      // `case … do`: the body's do block shares the case's level, and its `end` closes only
      // that block (the case runs to the next case or to the switch's `end`).
      pushBlock(/\bdo\s*$/.test(code) ? 'caseblock' : 'case')
    } else if (first === 'else' || first === 'elseif' || first === 'catch') {
      show = level() - 1                       // the line is outdented, the stack unchanged
    } else {
      // A line starting with a closing delimiter is outdented by one step.
      if (/^[})\]]/.test(code)) show = level() - 1
      // Net BLOCK openings and closings on the line (a one-liner nets zero).
      const sw = count(code, /\bswitch\b/g)
      // A standalone `do` (doStmt) is an opener only when it is the line's first word: in
      // `while x do` or `for i=1,10 do`, `first` is `while` or `for`, not `do`.
      const doBlock = first === 'do' ? 1 : 0
      let net = count(code, OPENERS) - count(code, /\bend\b/g)
      const opened = st.length
      while (net > 0) { pushBlock('block'); net-- }
      while (net < 0) { if (top() === 'case') popBlock(); if (st.length) popBlock(); net++ }
      for (let k = 0; k < sw; k++) pushBlock('switch')
      for (let k = 0; k < doBlock; k++) pushBlock('block')
      // Delimiters left open by this line are already represented by the level of the block it
      // opens, so the innermost block absorbs them.
      const openDelims = delimBalance(code)
      if (st.length > opened && openDelims > 0) {
        st[st.length - 1].absorb = openDelims
        absorbed += openDelims
      }
    }

    out.push(verbatim ? trimmed : UNIT.repeat(Math.max(0, show)) + body)

    delim = Math.max(0, delim + delimBalance(code))   // update the delimiters for what follows
  }

  if (st.length !== 0) return { ok: false, error: 'unclosed block (a missing "end")' }
  return { ok: true, code: out.join('\n') }
}

// Balance of the delimiters on a line of bare code: { } (maps), ( ) (calls and groups) and
// [ ] (arrays). Brackets are ambiguous in Ollin — in a range, "[a;b[" closes with "[" and
// "]a;b]" opens with "]" — but a range ALWAYS holds a ";" between its bounds, so on a line
// carrying one the brackets are not counted. Without that, an array written over several lines
// would have its content outdented.
function delimBalance(code) {
  const brackets = !code.includes(';')
  let n = 0
  for (const c of code) {
    if (c === '{' || c === '(') n++
    else if (c === '}' || c === ')') n--
    else if (brackets && c === '[') n++
    else if (brackets && c === ']') n--
  }
  return n
}
