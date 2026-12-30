# Backgammon

Backgammon against the computer at three levels, between two people at one screen, or the computer against itself. The board is turned to stand upright, as a
phone holds it: two columns of twelve points that reach in towards the hinge, White's home board under the hinge on the left and
Black's under it on the right, and a tray under each for the checkers that are borne off.

## What it plays

- **The rules**, all of them but the doubling cube: the bar (a checker that was hit enters before anything else moves), hits, points
  of two or more that cannot be landed on, bearing off (only once every checker is home; by the exact die, or by a larger one when no
  checker is further back), doubles played four times, and the rule that a turn plays as many of its dice as it can — and the larger one
  when only one can be played. A game is worth 1 point, 2 for a gammon (the loser has borne nothing off) and 3 for a backgammon (and still
  has a checker on the bar or in the winner's home board).
- **Left out**: the doubling cube and matches to several points. The first roll is an ordinary one for the player who goes first, and
  not the roll of one die each that decides who does.
- **The rules were checked against a plain enumeration.** `backgammon_testlib.ol` writes out every way of playing a roll from the rules
  in absolute points, with none of the engine's shortcuts, and `board_test.ol` compares it with `legalTurns` on ninety random positions
  — the positions a turn ends in, and the first moves it may begin with. Breaking a rule one line at a time makes the test fail, except
  where the line is only a shortcut.

## The computer

- **It looks at every way of playing the roll** (`legalTurns`: at most 75 at the start, a few hundred in a crowded position) and picks the position it
  likes best. A position is worth the race (pips, and the checkers borne off), what each side has built (points, a wall of consecutive
  ones, nothing wasted on the first points of the home board) and what each side leaves open to a hit, counted for both sides and
  subtracted, so that what is good for one is as bad for the other. The chance that a blot is hit comes from the number of the 36
  rolls that reach it. The side to move has a turn to put its blots right, so they cost it less.
- **It plays the textbook openings**: 3-1, 4-2 and 5-3 make a point, 6-1 makes the bar point, 6-5 runs a back checker. A test keeps
  them.
- **Three levels, told apart by how well they see.** Measured over 100 games a side: the plain search beats a player at random in 39 games of 40;
  Medium, the same search with a little noise added to what it sees, beats Easy (a lot of noise) 85 times and wins 38 games against the
  search with no noise; Hard looks at its five best turns against all 21 rolls of the other side and expects its best reply, and wins 64
  of 120 against that search — the second ply is worth less than the noise is. Noise was chosen over depth because
  it is what a player feels as a level.
- **It thinks between frames.** The search is a coroutine that gives the screen back every 40 positions with a bare `yield`, and the
  game gives it six milliseconds a frame. The computer waits at least 0.3 seconds before it plays, and plays its moves one after the other.

## Playing it

- Tap the dice to throw them, a checker to choose it, and a lit point to send it there; a checker borne off goes into its own tray, or
  is touched a second time. A **red** point is where the chosen checker lands with both dice one after the other, and touching it plays the two moves.
  A move that can only be made one way is made by itself after half a second. **Undo** takes back a move of the
  turn, and is not offered for the last one, which ends it.
- **The computer against itself** has a level for each side; the game counts in no score and is not kept, and leaves the one that was.
- **Two people** at one screen take the turns in turn; nothing is hidden from either, and the scores have a row of their own.
- A turn that cannot be played says so and is given up after a moment, or at a touch.

## What is kept

- **The game in progress**, at the start of each turn and when the dice are thrown: the position as the turn began, whose turn it is
  and what they threw, the mode and the level. It goes on by itself when the program is run again. Leaving a turn half played gives its moves up, not its dice. A save that is not a game
  that could have been played — a checker that appeared, a die that is not a die — is refused whole.
- **The scores**, when a game ends: wins, losses, the run of wins that is going on and the best one, and how many wins were gammons and
  backgammons, for each level, and a row for two people (a "win" there is White's).

## Languages

The game speaks French (the default) and English; "gammon" and "backgammon" are what the game is called in both. The texts are in
`texts.ol`, which `texts_test.ol` checks: every language has every key, and a text that carries figures or a name carries all of them. The
choice is made with the two buttons under the first-move button, or the L key, and is kept between two runs (`lib/i18n.ol`).

## The rules

The title has a button, "How to play" (or the H key), that shows a page of rules in place of it (`lib/helppage.ol`): the aim, how a roll is
played, the bar, bearing off, gammons and backgammons, and how to play with a finger. A touch or any key goes back. The paragraphs are the
`help` of each language in `texts.ol`.

## Files

| file | what it is |
|---|---|
| `backgammon.ol` | the entry: setup, the fit to the screen, the callback of the keys |
| `board.ol` | the rules, with nothing else: the board, what a die allows, the turns a roll allows, what a game is worth (`board_test.ol`) |
| `ai.ol` | the evaluation, the levels and the coroutine that thinks (`ai_test.ol`) |
| `scores.ol` | the scores: the book of `lib/scorebook.ol` and the gammons (`scores_test.ol`) |
| `state.ol` | what changes as a game runs |
| `save.ol` | the game in progress and its store (`save_test.ol`) |
| `play.ol` | what a frame does: the dice, the moves, the computer's turn, the end of a game, undo (`play_test.ol`) |
| `layout.ol` | where everything is, for a field as tall as the area's shape asks (`layout_test.ol`) |
| `screens.ol` | what a touch, a click and a key do on each screen (`screens_test.ol`) |
| `texts.ol` | the words of each language (`texts_test.ol`) |
| `draw.ol`, `sounds.ol` | the drawing and the sounds |
| `backgammon_testlib.ol` | what the tests share, and the plain enumeration of the rules |
| `play_testlib.ol` | what the tests of a game in progress share: a fresh game, time going by, a turn thrown as two chosen dice |

It shares `lib/scorebook.ol` (the scores), `lib/pointer.ol` (the fingers and the mouse), `lib/gamekit.ol` (the thinking, the text and
the buttons), `lib/helppage.ol` (the page of rules) and `lib/keep.ol` with Connect Four.
