# Games for the ZX81 emulator

These tapes are other people's programs, kept here at the owner's request to try the emulator on real software, as for the ROM (see ../README.md).
Nothing in this repository says that they may be redistributed.

**`monstermaze.p` is 3D Monster Maze**, written by Malcolm Evans for J.K. Greye Software (1981): you are in a maze with a Tyrannosaurus Rex. It came from
www.zx81.nl/dload/software/m/MONSTERM.ZIP, unpacked as it was (the file there is `MONSTERM.P`, renamed); SHA-1 `f1815764327b732cccc0a2405682d22c686a0303`, 10,612 bytes. The tape holds
36 bytes after the end that its own system variables announce, which the ROM never reads. It was not saved to run by itself, so the menu types RUN after
the LOAD (the fourth element of its line in `../programs.ol`). The program was loaded and run in the emulator (`zx81_test.ol` checks its first screen), and a
touch of a key brings the title picture; no game was played through.

**`zxchess.p` is ZX Chess II** (the title on its screen: ZXCHESS-II, (C)1981 Artic Computing), from www.zx81.nl/dload/software/z/ZXCHESS.ZIP, unpacked as it was
(`ZXCHESS.P`, renamed); SHA-1 `b70d4ded0d0e4c5b55bfc4444b0c6c70cc398396`, 14,184 bytes (again a few bytes after the announced end). Rights: Artic Computing's,
and nothing here says that it may be redistributed.

It cannot be started by a plain RUN, and that is what stopped it at first (the processor ended in a `DI` and a `HALT` at the top of the memory, with a blank
picture). The BASIC part is three lines: `1 SAVE "ZXCHESS"`, `2 PRINT USR 20480` and `3 REM DELETE DEZE LIJN EN RUN DIT PROGRAMMA IN FAST MODE` (Dutch: delete
this line and run this program in FAST mode). The machine code is addressed as if that third line, 56 bytes long, were not there: with it, USR 20480 lands 56
bytes before the real start, in the middle of a routine, which runs to a `DI` and a `HALT` that nothing can end. The menu therefore types what the line asks
for, `3` (which deletes the line), `FAST` and `RUN` (the fourth element of its line in `../programs.ol` is the list of lines). Then the title comes up: "PLAY,
ANALYSE OR LOAD (P,A,L)?" (`zx81_test.ol`). No game was played.

## The games added later

Both came from www.zx81.nl/dload/software/, as the zips below, unpacked as they were (the file name inside is the one of the table), and both run on the 16 KB of RAM the machine has by default.
They load and come up to their first screen (`zx81_test.ol` checks it); **neither was played**. Rights: those of their authors, and nothing here says that they may be redistributed.

| File | Game | Origin | SHA-1 of the zip | SHA-1 of the tape | Bytes |
|---|---|---|---|---|---|
| `mazogs.p` | Mazogs (Bug-Byte, 1982, by Don Priestley) | `m/MAZOGS.ZIP`, `MAZOGS.P` | `2bc053d85d12ffbc3ef3a4ea9ae9afbc1bb7b529` | `3371fe6f4ae07111e80ce913f4b4bce7a485387f` | 12,898 |
| `flight.p` | Flight Simulation (Psion, 1982) | `f/FLIGHT.ZIP`, `FLIGHT.P` | `d663ba3ce3331c40d6aed800a8178de0d2552aeb` | `54763f7150e3c0221b59d4dee87a5ba420c41825` | 13,795 |

Mazogs was saved to run by itself and starts as soon as it is loaded (its picture comes up with the text "A MAZE ADVENTURE GAME"); Flight Simulation was not, so the menu types RUN after the LOAD, as for 3D
Monster Maze, and its title screen asks whether to do just the final approach (Y or N).

**Rath of Kong** was asked for and is not here: the archive has no game of that name (the only game of that kind in its folders, `k/KONG.ZIP`, is *Crazy Kong*, a different program, which was not taken).
