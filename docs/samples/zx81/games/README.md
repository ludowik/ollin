# Games for the ZX81 emulator

**`monstermaze.p` is 3D Monster Maze**: you are in a maze with a Tyrannosaurus Rex. The tape holds
36 bytes after the end that its own system variables announce, which the ROM never reads. It was not saved to run by itself, so the menu types RUN after
the LOAD (the fourth element of its line in `../programs.ol`). The program was loaded and run in the emulator (`zx81_test.ol` checks its first screen), and a
touch of a key brings the title picture; no game was played through.

**`zxchess.p` is ZX Chess II** (the title on its screen: ZXCHESS-II). It cannot be started by a plain RUN, and that is what stopped it at first (the processor ended in a `DI` and a `HALT` at the top of the memory, with a blank
picture). The BASIC part is three lines: `1 SAVE "ZXCHESS"`, `2 PRINT USR 20480` and `3 REM DELETE DEZE LIJN EN RUN DIT PROGRAMMA IN FAST MODE` (Dutch: delete
this line and run this program in FAST mode). The machine code is addressed as if that third line, 56 bytes long, were not there: with it, USR 20480 lands 56
bytes before the real start, in the middle of a routine, which runs to a `DI` and a `HALT` that nothing can end. The menu therefore types what the line asks
for, `3` (which deletes the line), `FAST` and `RUN` (the fourth element of its line in `../programs.ol` is the list of lines). Then the title comes up: "PLAY,
ANALYSE OR LOAD (P,A,L)?" (`zx81_test.ol`). No game was played.

## The games added later

`mazogs.p` (Mazogs) and `flight.p` (Flight Simulation) both run on the 16 KB of RAM the machine has by default.
They load and come up to their first screen (`zx81_test.ol` checks it); **neither was played**.

Mazogs was saved to run by itself and starts as soon as it is loaded (its picture comes up with the text "A MAZE ADVENTURE GAME"); Flight Simulation was not, so the menu types RUN after the LOAD, as for 3D
Monster Maze, and its title screen asks whether to do just the final approach (Y or N).

**Rath of Kong** was asked for and is not here: the archive has no game of that name (the only game of that kind in its folders, `k/KONG.ZIP`, is *Crazy Kong*, a different program, which was not taken).
