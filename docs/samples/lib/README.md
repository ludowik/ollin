# Shared libraries of the samples

One section per library whose use needs more than its header: how to wire it, and what it expects.

## stage.ol and stage_draw.ol — the stage of the step-by-step examples

`stage.ol` is the player: the state, loading a program, the keys and the taps. `stage_draw.ol` is what it looks like: the
palette, and the panels, the chips, the code, the note, the header and the buttons. An example imports `stage.ol` (and
`area.ol`, for `rectOf`). "How the lexer works" and "How the parser works" share it and are written the same way: copy one.

### Writing an example

An example fills the `stage` map in its `setup()`, then calls `openMenu()` and `loadProgram(1)`. Its `draw()` begins with
`beginFrame()`, takes its room from `baseLayout()` and adds its own panels between `drawHeader()` and `drawFooter()`
(`drawCode`, `drawNote`). Everything but `skip` and `speed` is needed; the fields that are not in this table (`title`, `menu`, `columns`, `watch`, `errorNote`, `keywords`, `pace`…) are described above `global stage` in `stage.ol`:

| field | what it is |
|---|---|
| `programs` | the programs it can show, each a map with a `name` |
| `lessons` | a sentence per program, shown under the title |
| `build(i)` | the trace of program `i`: a map with `steps`, the list the player replays |
| `cpp` | the engine's text, by function: `{first, lines, trimmed}` |
| `skip` | adds the SKIP button, which runs to the next step flagged `event` |

The callbacks `update`, `keyboard.pressed` and `mouse.pressed` live in `stage.ol`: a module can declare them, a class
cannot. A `const` of the program that imports the file is not visible from it, which is why the example's own words come
through `stage`.

### A step

| field | what it is |
|---|---|
| `fn`, `at`, `span` | the function and the line it lights in the code panel, and how many more lines its statement covers |
| `also` | a second line to mark: the `case` label a switch jumped through |
| `stack` | the calls in progress, as `"tokenize > identifier"` |
| `note` | a sentence, said from there on |
| `err` | the message when the engine gives up |
| `event` | true when the line changed something: what SKIP runs up to |

The stage adds `dur`, `hand`, `said`, `noteId` and, from the example's `watch`, `watchText`. The tracers add their own fields
(see the head of `lexer/tracer.ol` and `parser/tracer.ol`).

### The player

A program plays by itself, and a tap pauses and resumes it. STEP BY STEP is the other way to read it: nothing moves until
you ask, every tap (or the Next button, or the right arrow) runs the next line, and Back (or the left arrow) goes back one.
The Step button, the S key and the menu switch the mode on and off; Play leaves it. SKIP (or the E key) runs up to the next
step flagged `event`.

Keys: space plays and pauses, up and down change the speed, a digit picks a program, `r` restarts. F7, F8 and F9 stand for
the previous, play/pause and next keys of an Apple keyboard (with fn, unless the system uses the F keys as standard).

## joystick.ol and view_distance.ol

Their headers give the wiring. Both are classes, and a class cannot receive a callback, so the host forwards the mouse
events to them by hand.

## emushell.ol — the program of an emulator

What the programs of the emulators (Spectrum, Oric, ZX81, Vectrex, ColecoVision, Game Boy, Amstrad CPC) share in the file that shows them: the menu and its choice, the screen of an error, the way back to the
menu, the keys and the taps that act on them (`shellKey`, and `pressTick`, which makes a button of the menu act once it has been seen pressed), the mouse and the fingers (`followScreenPointers`, called once at the end of the program: the menu takes its share of each gesture, and a touch sets `touchSeen`, which lives in `touchscreen.ol`), the keys the host held as the machine began (`holdOff` and `hostKeyHeld`, `hostkeys.ol`), a message over the picture, the keys F8 and F9 of the snapshots and F10 (or RESET) that starts over once the player has said yes (`machineKey`; the buttons of the screen are `shellButton`, and every machine has them first, in the order of `SHELL_BUTTONS`), a question that stops the machine until it is answered (`ask`), and one image of the machine
under the speed meter (`runMachine`), a file the machine cannot do without (`requireFile`: no program starts while one is missing; `requireRom` also keeps it in `romBytes`), and the photograph of the console behind the menu (`menu.jpg`, which lies beside the program; `setupCanvas` loads it). The program keeps its picture, its own keys and what starting a line does.

### Wiring it

The machine's files come first, because the shell uses three names they define: `runSession(budget)`, `CPU_HZ` and `totalCycles`
(`import "session.ol"`, then `import "../lib/emushell.ol"`). In `setup()` the program sets `onActivate`, the function that starts a line of the
menu, and `afterRun` if the machine has something to do in the time of an image (the sound). The callbacks (`keyboard.pressed`,
`mouse.pressed`, `touch.pressed`, `draw`, `update`) stay in the program, which calls `shellKey(key, backKeys)` first and
handles what it leaves: it returns whether it took the key. A program must not declare a function with the name of one of the
shell's (`drawMenu`, `backToMenu`…): the later declaration replaces the other, and a `drawMenu` that calls `drawMenu` calls itself.

## tapestore.ol, tapemenu.ol — the programs saved from the BASIC

`tapestore.ol` keeps what a machine's SAVE writes in the `data` store, under its name (`saveTape`, `savedTape`, `forgetTape`, the 24 newest), and gives the lines of the menu (`savedEntries`, `entryBytes`,
`savedHint`, `forgetSaved`). The machine sets `tapeValid`, which says whether bytes are one of its files. `tapemenu.ol` is the part on the screen: `programSaved`, for the machine's `tapeWritten`, and
what the menu says and forgets of such a line (`menuHints`, `menuForgets`, which any library can add to).

## quicksave.ol — a snapshot at any moment

The snapshot that F8 keeps and F9 goes back to: the one in memory (`quick`) and the one in the browser's store, under the name of the program, that `startGuarded` is given (`entryKey`: its file). Every
emulator keeps it the same way: its `session.ol` says what it is made of in three functions, `sessionState()`, `sessionStateValid(state)` and `sessionRestore(state)`, and `quickSave()`,
`hasQuick()` and `quickLoad()` do the rest. The shell calls them; a program that holds something around the machine (a pause) sets `onRestored`. What is read back from the store is only
trusted when `sessionStateValid` accepts it (`isShaped`, `isBytes`, `isWholes`, `keep.ol`). Beside it is the place where the program was left (`quickLeft`, `leftSave`), which the shell keeps by itself (`keepPlace`): when the player goes to the menu or asks to start over, when the program goes out of sight (`window.hidden`), and every `LEFT_SECONDS`.
It never replaces the player's snapshot, and a snapshot the player takes removes it, so that it is always the later when there is one. Choosing a program in the menu goes on from the later of the two (`startEntry`, `latestState`); F9 goes back to the player's; starting over forgets the place. The menu (`openMenu`) lists the programs that have a snapshot first in their group, the latest first, and the others by name (`byLastSnapshot`). When the program's `gameSaved` says that the game has a save of its own too, the player is asked which to go on from, and the later one stands out (`snapshotOutdated`). The chips that two machines share write their own state: `viaState`/`viaRestore`/`viaStateValid` (`via6522.ol`), the same three for
`psgState` (`psg.ol`) and `cpuState` (`z80.ol`; the 6502 and the 6809 have theirs beside the processor). A state is a map of numbers, booleans and arrays of bytes, so that it goes through `data` as it is. The store belongs to this browser on this device: it does not follow the user to
another, and clearing the site's data removes it.

## duel.ol — a game of pieces against the computer

Connect Four and tic-tac-toe are the same game around two boards. A new one gives its board and its search (`duel.ol` lists the functions), its words and the drawing of its board.

| file | what it is |
|---|---|
| `duel.ol` | the turns, the search between frames, the end of a game, undo, the levels, the scores, the game in progress |
| `duellayout.ol`, `duelscreens.ol`, `dueldraw.ol` | the title and what surrounds the board: where it is, what a touch or a key does, what it looks like |
| `dueltexts.ol` | the words that such games share, in French and in English |
| `duelgame.ol` | the program around them, which the entry file relays the callbacks to |

## cardgame.ol — a patience game

A patience game is a description; the libraries play it. `docs/samples/freecell/` is a whole one: its rules, its layout, its words, and an entry file of a few lines.

| file | what it holds |
|---|---|
| `cards.ol`, `history.ol` | the cards as numbers, the numbered deals; undo and redo |
| `patience.ol` | the rules: the piles, what may move where, the safe cards, the win. Its header lists what a description says |
| `cardtable.ol`, `carddraw.ol` | the table on the screen: the taps, the drags, the cards on their way; how a card is drawn |
| `cardlayout.ol` | the places of the piles, and the bar with its buttons |
| `cardgame.ol`, `cardscreens.ol` | the program around the table: the keys, the clock, the sounds, the options, the statistics |
| `cardsave.ol`, `cardtexts.ol` | what is kept between two runs; the shared words, in French and English |

### Writing one

Copy `klondike/`, which has everything a patience game may need: a stock, cards face down, and two variants. Its `rules.ol` is a map that `Patience` reads; its `layout.ol` calls
`columnsLayout`, for a table that has a row of piles and columns under it. Another shape of table is laid out with `tableArea`, `newLayout`, then `addSpot` for each pile whose cards hide
one another and `addColumns` once for a row of columns, **in the order of `piles` in the rules**. `klondike.ol` only describes the game to `startCardGame` and hands the callbacks on.

- `deal(number, variant)` must give the same cards each time for a number: the game that is kept is the number of its deal and the moves played since. `numberedDeal(number, decks)` does it.
- `key` starts the names under which the game, the statistics and the choices are kept. A game with several ways of playing says how
  many in `variants`: the player chooses in the options, and each has its own statistics.
- `texts` is `{fr: {help: [...]}, en: {help: [...]}}`: the rules of the game only; how cards are dragged and the words of the menus are added. A game with variants also has `variantName` and `variants`.
- The engine's loop is stopped while nothing moves. Code that changes the picture by itself calls `repaint()`.

### Testing one

Nothing but the drawing needs a screen. `patience_testlib.ol` lays a table out by hand (`layOut`) and plays random games that check no card is lost and every undo comes back
(`checkRandomGames`); `checkCardLayout` (`cardlayout_testlib.ol`) checks a layout, to be called for each of the `TEST_AREAS`; `checkPatienceTexts` (`cardtexts_testlib.ol`) checks the texts, and
`checkSolution` that a deal can be won.
