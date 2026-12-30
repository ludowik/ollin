#!/bin/bash
# Guards the playground's formatter and its folding (docs/lib/pg-format.js) on what line-by-line reading gets wrong: an `if` that gives a
# value has no `end`, and what follows a bare `yield` is another statement. The text below is formatted already, so it must
# come back as it is.
set -u
cd "$(dirname "$0")/.." || exit 2
command -v node >/dev/null || { echo "skipped: node is not installed"; exit 0; }
node --input-type=module - <<'EOF'
import { readFileSync } from 'fs'
const source = readFileSync('docs/lib/pg-format.js', 'utf8')
const { formatOllin, blockEnd } = await import('data:text/javascript,' + encodeURIComponent(source))
const text = `func f(a)
    yield
    if a then
        p()
    end
    var x = yield if a then "if" else 2
    var y = if a then [1, 2] elseif x then f(if x then 1 else 2) else nil
    x = m.in
    if x then
        q(1,
            if a then x else y)
        do
            q()
        end
    end
    while if a then x else y do
        q()
    end
    return if a then 1 else 2
end
`
const result = formatOllin(text)
const lines = text.trimEnd().split('\n')
const folds = lines.map((_, i) => [i + 1, blockEnd(n => lines[n - 1], i + 1, lines.length)]).filter(f => f[1] !== null).join(' ')
if (result.ok && result.code === text && folds === '1,20 3,5 9,15 12,14 16,18') {
    console.log('formatter and folding OK')
} else if (result.ok && result.code === text) {
    console.log('FAIL the blocks that fold: ' + folds)
    process.exit(1)
} else {
    console.log('FAIL the formatter changed a text that is already formatted:')
    console.log(result.ok ? result.code : result)
    process.exit(1)
}
EOF
