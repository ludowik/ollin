# Connect Four

Connect Four against the computer, between two people on the same screen, or the computer against itself, as an example for Ollin: drop discs in a grid of seven columns by six rows, and be the first to line
up four, across, up or on a diagonal.

## How the computer plays

- **The grid is two integers.** Each player's discs are one 49-bit integer, a bit per square: a column takes seven bits, its six squares
  and a guard bit above them that is never set, so that a line cannot run from the top of one column into the foot of the next. A line
  of four is then two shifts and two ANDs a direction (`hasFour` in `board.ol`). That is what makes a search fast enough for an interpreter: a
  complete random game is played in well under a millisecond, and the test checks the bits against a plain scan of a grid it keeps by
  itself, on four hundred random games.
- **Negamax with alpha-beta pruning** (`ai.ol`), the columns tried from the middle outwards. A position where the player to move can
  win at once is a win without looking further; one where the other side has a winning disc to drop must stop it, and with two it has
  lost. These shortcuts change no value: the test compares the search with a plain minimax, one that has none of them, on random
  positions, at four depths. When it stops looking, a position is worth the weight of the columns its discs are in, and the empty
  squares that would complete four for each side.
- **Ties are broken at random**, among the columns that are equally good, so two games are not the same.
- **Three levels**: Easy looks two moves ahead and plays a column at random three times in ten; Medium looks five ahead; Hard looks nine.
  Measured in the browser before the search was made about a third faster, nine moves took between a quarter of a second and six
  tenths of one, and ten took up to two seconds, which was too much for a phone.
- **It thinks between frames.** The search is a coroutine that gives the screen back every 500 positions with a bare `yield`, and the
  game gives it six milliseconds a frame (`thinkFor`, in `lib/gamekit.ol`). The grid goes on being drawn while the computer thinks, and the computer waits
  at least 0.45 seconds before it answers, however quick it was, so that a reply is seen to come. Outside a coroutine the same function
  simply goes on to the end, which is how the tests run it.

## What is kept

- **The game in progress**, after every disc: the list of columns played, the level and who plays: it goes on by itself when the program is run again. The game is played again from
  the list when it comes back, so a save is small and easy to check; one that is not a game that could have been played — a column that
  does not exist, a seventh disc in a column, a move after the game was won — is refused whole.
- **The scores**, when a game ends: wins, losses and draws at each level, the run of wins that is going on, the best run and the fewest
  moves a game was won in.
- A game that is **given up** — by starting another over it — is not counted. **Undo** takes back the human's last disc and the
  computer's reply to it; the computer's opening disc is not the human's to take back, and a game that is over stays over.
- **Two people** on the same screen take back one disc at a time, and count in no score. **The computer against itself** counts in none either, is not kept, and
  leaves the game that was.

## Languages

The game speaks French (the default) and English. The texts are in `texts.ol`, which `texts_test.ol` checks: every language has every key,
and a text that carries figures carries all of them. The choice is made with the two buttons under the level buttons, or the L key, and is
kept between two runs (`lib/i18n.ol`).

## The rules

The title has a button, "How to play" (or the H key), that shows a page of rules in place of it; a touch or any key goes back. The page
is the one `lib/helppage.ol` draws, and the paragraphs are the `help` of each language in `texts.ol`: they are cut into lines at the largest
size that fits, so a longer translation shrinks the text rather than running off the screen.

## Files

| file | what it is |
|---|---|
| `connect4.ol` | the entry |
| `board.ol` | the rules, with nothing else: the grid, the legal moves, the lines of four (tested by `board_test.ol`) |
| `ai.ol` | the search and the levels (`ai_test.ol`) |
| `play.ol` | a disc and its fall, the column that is aimed at, the sounds (`play_test.ol`, `screens_test.ol`, `save_test.ol`, `scores_test.ol`) |
| `layout.ol` | where the grid is (`layout_test.ol`) |
| `texts.ol` | the words of each language (`texts_test.ol`) |
| `draw.ol` | the grid and the discs |
| `connect4_testlib.ol` | what the tests share |

The rest is shared with tic-tac-toe, in `docs/samples/lib/`: `duel.ol` (the turns, the coroutine that thinks, the end of a game, undo, the game in
progress and the scores), `duellayout.ol`, `duelscreens.ol` and `dueldraw.ol` (the title, the buttons, the touches and the keys), `dueltexts.ol` and `duelgame.ol`.
