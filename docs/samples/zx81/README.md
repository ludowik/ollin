# Sinclair ZX81

A ZX81 with 1, 16, 32 or 48 KB of RAM (16 by default) written entirely in Ollin, running the machine's own 8 KB ROM (`roms/zx81.rom`, the second edition). The files:

- `../lib/z80.ol`: the Z80, complete: the main page and the CB, DD, FD, ED, DDCB and FDCB pages, the undocumented opcodes and flag bits (3 and 5), the
  hidden MEMPTR register and the Q latch that some flags depend on, the block instructions with their repeat-time flags, DAA, the three interrupt modes,
  the non-maskable interrupt, HALT and the one-instruction delay of EI. `step()` runs one instruction and returns its T-states.
- `bus.ol`: the memory map: ROM at 0000 and again at 2000, RAM at 4000, the upper half of the address space showing the lower one.
- `machine.ol`: the machine around the processor: the 207 T-state line, the NMI generator and the maskable interrupt, the keyboard half-rows, and the
  video (below).
- `keys.ol`: the host's keyboard onto the matrix (`../lib/keymatrix.ol`, shared with the Oric), with what is the ZX81's own: its signs, its keywords and a word held back until it is whole. The matrix
  the two Sinclairs share, and a line of BASIC typed as the keys that make it, are in `../lib/sinclairkeys.ol`.
- `video.ol`: the picture as data: the text of the display file, and the lines of the last picture that changed, as rectangles to paint.
- `tape.ol`: `.P` files, read and written (below).
- `session.ol`: power-on and what goes on from image to image, without a screen: the tests run it as it is.
- `programs.ol`: the lines of the program menu, the size of the RAM among them.
- `zx81.ol`: the screen, the touch keyboard, the program menu.

## The video

The ZX81 has no video chip with a memory of its own. The picture is the display file, a list of the characters of the screen in the RAM, which the ROM
runs as code from the upper half of the address space. The video chip (the ULA) sees each instruction fetched there, takes the byte for a character code,
gives the processor a NOP instead, and draws the 8 pixels of that character for the line it is on (the character set is in the ROM at 1E00, read at the
address the I register and the code make). A row of the screen ends with a NEWLINE (76, a HALT that is run for real), and each of the 8 lines of a row is
one pass over it. Which of the 8 lines a pass is comes from the chip's count of the lines since the vertical sync (`beginPass`), not from the display file. So the emulator does the same: `../lib/z80.ol` calls a hook for every opcode fetched with address line 15 set, and `machine.ol` draws
from it. Nothing in the picture is read from the display file by the emulator itself: a ROM that builds its display differently, or a program that
draws with the processor's own timing, shows up as it is. What is not modelled: the programs that draw the picture themselves (pseudo high resolution,
WRX) beyond what falls out of the processor's own timing, and contention (the processor is never held up).

The maskable interrupt is not a line of its own: the ULA pulls it low while bit 6 of R is low, which is how the ROM's own `SLOW` mode and the
wait for a key work. A HALT is fast-forwarded to the next line or the next interrupt, with R advanced as the refreshes would have.

## The picture

The ROM makes a display file of 24 rows, 192 lines, and the picture is that. A program that sets up its own display file may have more (ZX Chess has 31
rows: seven blank ones above a board of eight ranks of three rows, then the letters of the files), and a real television shows them as far as it goes. The
machine keeps up to 256 lines (`PIC_H`, machine.ol) and the screen draws as many whole rows as the last picture had, never fewer than the 192 of the 24
rows (`pictureLines`, video.ol): a taller display file makes the picture taller, and its pixels smaller, the whole picture being fitted to the area.

## The memory

The last line of the program menu, *Memory*, is the RAM that is plugged in: return, a touch, or left and right change it between 1, 16 (the default), 32 and 48 KB,
and the choice is kept for the next time (the `data` module). It is read when the machine is powered on (`ramKb`, bus.ol), so it takes effect with the next program.

- **1 KB**: the machine as it was sold. The RAM is repeated every 1 KB up to 7FFF, as it is on the real board, and the ROM finds its end (RAMTOP 4400).
- **16 KB**: the pack that most programs want.
- **32 and 48 KB**: more RAM above, at 8000 (up to BFFF for 32, to FFFF for 48), which answers the loads and stores of the program and not the fetches of
  instructions. That is how the pack is wired: an instruction fetched from the upper half is the video chip's business (it takes it for a character code),
  so the picture is still made from the lower half, and the upper RAM holds data only (PEEK and POKE, machine code that loads and stores), never code. The ROM
  looks for RAM up to 8000 only, so BASIC's RAMTOP stays there (a pack does not extend the BASIC program, it is for the program that uses it). Above the 32 KB
  pack there is nothing: a read gives FF and a write is lost.

## The tapes

A program menu starts the BASIC prompt or one of the `.P` files of `programs/` and `games/`, which the machine loads with the ROM's own `LOAD ""`. A `.P` file is the
memory of the ZX81 from its system variables (4009) to the end of the program, as the ROM sends it to the tape, without the name and the pulses. The
tape routines of the ROM wait for pulses on the keyboard port, which this machine does not make, so (as the other emulators do) `tape.ol` takes over
four routines, by address: LOAD-WAIT (0347) and LOAD-BYTE (034C) for loading, SAVE-LEADER (02FC) and SAVE-BYTE (031E) for saving; the machine does what
they would have done from the bytes, and the rest (the messages, the name, the program's run) is the ROM's own. A `SAVE` is accepted and finishes; the
bytes it produced are handed to `tapeWritten`, which the program does not use: **a program saved from the screen is not kept**.

`programs/hello.p`, `squares.p` and `plot.p` are ours. Their BASIC programs were typed into the emulated machine by `tools/zx81_tapes.ol`, saved by its
own `SAVE`, and the bytes were collected by `tools/gen_zx81_tapes.py` (run it from the repository root after building `build/ollin`; about a minute a
program; the files are not the same byte for byte each time, because FRAMES, a system variable, is part of what is saved). The listings:

```
HELLO                                   SQUARES                PLOT
10 PRINT "HELLO FROM THE ZX81"          10 FOR I=1 TO 20       10 FOR I=0 TO 63
20 PRINT                                20 PRINT I,I*I         20 PLOT I,I*I/92
30 FOR I=1 TO 8                         30 NEXT I              30 PLOT I,43-I*I/92
40 PRINT I,"OLLIN"                                             40 PLOT I,22
50 NEXT I                                                      50 NEXT I
```

The tapes of `games/` are not ours: `games/README.md` describes them.

## The keyboard

The 40 keys of the ZX81 are 8 half-rows of 5, selected by the high byte of the port address and read with a 0 for a key that is down. A key stays down
for four pictures and up for four before the next one, because the ROM scans the keyboard once a picture and debounces. On the host's keyboard
a letter is the letter's key, which at the start of a line is a keyword (`P` is `PRINT`); typing whole words (`print`) gives the keyword key too, by holding
a word back until a non-letter or a short pause ends it. Backspace is SHIFT and 0, the arrows SHIFT and 5 to 8, escape is BREAK (SHIFT and SPACE). On a
touch screen the keys of the machine are on the screen, with the keywords written on them (blue) and what SHIFT gives (orange); SHIFT latches for
one key; KBD raises the system keyboard instead, which gives the picture the room (`keyboard.covered`).

## A snapshot at any moment

F8 keeps the machine as it is (`quickSave`, `session.ol`) and F9 puts it back (`quickLoad`): the program goes on from there, and a message over the picture says which happened. The
snapshot is the state of the processor, of the RAM that is plugged in, of the video's counters (the line, the NMI generator, the vertical sync) and the two pictures (`machineState`,
`machine.ol`), with the text the session still has to type and where the tape was; the picture is drawn again whole after F9. The ROM is not in it, and neither are the keys. It is kept under
the name of the program and of the RAM it runs with (a snapshot made with 16 KB is not offered to a run with 48). A program loaded by name from the saved ones is not looked for again.

The snapshot is also put in the browser's store (the `data` module), one per program, so that a later run of the same program goes back to it with F9. What is read back is only
trusted when it has the shape of a snapshot (every field there, in its range, the RAM of the right size): the store is written by a program and can be edited by anyone, and a state of the
wrong shape would stop the machine. The store belongs to this browser on this device (it does not follow the user to another, and clearing the site's data removes it). On a touch screen the
F8 and F9 buttons do the same. It takes about 65 KB in the store.

`zx81_test.ol` checks that a snapshot taken while a BASIC program runs goes on exactly as the first time (the same registers, memory, clock and picture after the same number of images, and
again after a second return), and that what the BASIC held (a variable) is back after F9.

## Speed

The machine has to run at 3.25 million T-states a second. What would take most of the time is done in one go (`runTogether`, machine.ol):
- `z80Burst` (`../lib/z80.ol`, shared with the Spectrum and the ColecoVision) runs the plain instructions, up to the end of the line. It reads the memory without going
  through the bus, so `mem` holds the lower half again in the upper one (`busMirror`, bus.ol).
- `displayRun`: the characters of a row of the display file, which the processor takes for NOPs while the video chip draws them, are half of all the
  instructions of a picture. They are run together, with the NEWLINE that ends the row. A line made of the same characters as in the last picture is copied from it, when
  nothing has written to them since (`lastChange`, bus.ol, keeps when each 32 bytes of the RAM last changed).
- `marginLineRun` and `rowLineRun`: the two interrupt handlers of the ROM, one for each line of the margins and one for each line of a row.
- `waitLoopRun`: the ROM waits for the end of the picture in a two-instruction loop (`BIT 0,(HL)` and `JR Z` back, at 04CF), a quarter of the T-states at the prompt.

The last two are only for a ROM that has these very bytes. All of them stop wherever running one instruction at a time would do something else (a line ending, an interrupt
becoming possible through bit 6 of R, the budget). `zx81_test.ol` runs the programs of the menu, BASIC and pieces of machine code both ways (`fastPaths` false is the
one-by-one way), with budgets of all sizes, and compares after each the clock, the registers, the memory, the picture and what is marked changed in it.
The screen is painted byte by byte too, only where the picture changed (`pictureRender`, video.ol). The speed of a run is
shown over the picture, in a corner, while the machine runs slow (`../lib/speedmeter.ol`).

## What is verified

- `../lib/z80_test.ol`: 3,796 single-instruction cases (`../lib/z80_cases.bin`, built by `tools/gen_z80_cases.py` from the SingleStepTests/z80 project, whose cases come
  from an independent model of the real chip: every register, the flags, MEMPTR, Q, the memory, the ports and the T-states), the CP/M program `prelim.com`
  (from github.com/superzazu/z80, `roms/`), the interrupts, HALT, EI and the fetch hook, and 1,500 random machines run both through `step` and through `z80Burst`, which must come out alike
  in everything. `zexdoc.cim` and `zexall.cim` (the Z80 instruction
  exercisers, same source) are kept for a long by-hand run, outside the suite. **`zexdoc` has been run in full: all 67 tests pass** (checksums of the real chip
  for the documented flags), about 47 billion T-states in all; the longest test alone (`aluop a,<b,c,d,e,h,l,(hl),a>`) is 2.5 billion instructions. Each test
  was run in its own process, four at a time, from a copy of `zexdoc.cim` whose table of tests (at 013A, a list of words ended by 0) holds that one test.
  `zexall` (all the flags, the undocumented ones too) has not been run.
- `keys_test.ol`: the keys, the keywords, SHIFT, the typing of a word.
- `video_test.ol`: the text of the character codes, and the picture painted whole or only where it changed.
- `zx81_test.ol`: the memory and the ports, the line and the interrupts, the boot to the `K` prompt, the picture's pixels, BASIC typed and run, SAVE and
  LOAD, the `LOAD` of an unknown name, the programs of the menu and its size of RAM.

## Limits

No 56 KB pack with RAM at 2000 (the packs are 1, 16, 32 and 48 KB), no sound (the ZX81 has none), no printer, no pseudo high resolution or WRX, no contention, and a saved program is not kept.
