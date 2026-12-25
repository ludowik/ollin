# ZX Spectrum 48K

A Sinclair ZX Spectrum 48K written entirely in Ollin, running the machine's own 16 KB ROM, with its BASIC. The files:

- `../lib/z80.ol`: the Z80, shared with the ZX81 (see `../zx81/README.md` for what it was checked against).
- `bus.ol`: the memory map: the ROM at 0000, the 48 KB of RAM from 4000, and the cells of the picture that a write marks.
- `machine.ol`: the machine as a whole: the frame of 69,888 T-states with its interrupt, the keyboard and the other ports, the border, the flash, and `machineRun`.
- `beeper.ol`: the loudspeaker: the changes of bit 4 of port FE, turned into the samples of a stream.
- `video.ol`: the picture as data (where the lines of a cell are, the colours, the runs of pixels of a byte, the cells to draw again) and the text on the screen, read back through the ROM's character set, for the tests.
- `keys.ol`: the host's keyboard onto the matrix (`../lib/keymatrix.ol`, shared with the Oric and the ZX81), with what is the Spectrum's own: its signs, its keywords, the keys a game holds. The matrix the two
  Sinclairs share, and a line of BASIC typed as the keys that make it, are in `../lib/sinclairkeys.ol`.
- `tape.ol`: the .TAP cassette, read and written by the machine in place of the ROM's two routines.
- `snapshot.ol`: the .SNA snapshots of a 48K machine, which a program can start from.
- `session.ol`: power-on and what goes on from image to image, without a screen: the tests run it as it is.
- `programs.ol`: the programs the menu offers.
- `programs/ollin.tap`: a demo of ours in BASIC (colours, lines, circles, a tune). Its listing is in `tools/spectrum_tapes.ol`, which types it into the emulated machine;
  `python3 tools/gen_tapes.py spectrum` makes the tape again.
- `spectrum.ol`: the screen, the keyboard and the menu (`../lib/emushell.ol`, shared with the Oric, the ZX81 and the Vectrex).

## How the machine is made

The Spectrum has a video chip (the ULA) that reads the screen from the RAM by itself, so the picture is not made by the processor, as the ZX81's is: the emulator draws
it from the memory. The bitmap is at 4000 (256 by 192 pixels, in the order the chip reads it: three thirds of the screen, a character row at a time, the eight lines of a
character 256 bytes apart) and the attributes at 5800 (a byte a cell of 8 by 8 pixels: ink, paper, brightness and flash). A write to the screen marks its cell, and only
the cells that changed are drawn again.

The maskable interrupt is raised at the start of each frame (69,888 T-states, which is 50 images a second at 3.5 MHz) and held for 32 T-states; the ROM takes it in
interrupt mode 1, counts the frames in its FRAMES variable and scans the keyboard. A `HALT`, which a game uses to wait for the frame, is run in one go up to the next
interrupt (`fastPaths`), and so is the loop in which the ROM waits for a key at the prompt; `spectrum_test.ol` runs a session both ways and compares everything.

A program saved with `SAVE "NAME"` (the ROM asks for a key first) is kept in the browser's storage (`../lib/tapestore.ol`, shared with the Oric and the ZX81), and so are the arrays and the bytes (`DATA`, `CODE`).
`LOAD "NAME"` reads back what is of that name and of that kind, unless the tape in the drive has it. The program menu lists the five newest programs under "Saved", where delete forgets one; started
from there, a program that was not saved with a `LINE` is run.

The keyboard is the machine's: 8 half-rows of 5 keys, read on port FE with the half-rows chosen by the high byte of the address. A key the host holds is held on the matrix, which
is what a game reads; a character typed that the host does not hold is pressed for a few frames, with CAPS SHIFT or SYMBOL SHIFT as the Spectrum needs.

The tape is the ROM's own, with its two routines done by the machine ("turbo tape"): when the processor reaches LD-BYTES (0556) or SA-BYTES (04C2), one block of the .TAP file
is read into memory (or verified), or the block the program sends is kept, and the routine returns. The ROM's LOAD and SAVE do the rest: the names, the messages, the
headers, the program in memory. Starting a tape from the menu types `LOAD ""` once the machine is at its prompt. **A game with a loader of its own, one that reads the
tape's pulses itself (the speed-loaders of most commercial games from 1984), cannot be loaded this way**: those come as a .SNA snapshot, which the machine starts from at once.

## The ROM

`roms/spectrum.rom` is the 16 KB ROM of the 48K Spectrum. Other dumps of it, in the TOSEC set, differ in 272 to 2,516 bytes: this one is the dump the other emulators use.

## The programs

A program menu starts the BASIC prompt or one of the tapes of `games/`. To add a tape,
put its .TAP file beside the program and add a line to the list of `programs.ol`; a file with the extension .sna is started as a snapshot.

## The sound

The loudspeaker is one bit (bit 4 of port FE), so the machine's own sound is a square wave, which is bright and harsh. `beeper.ol` turns the changes of that bit into samples
(each is the mean of the speaker over the time it covers, so a high note does not fold back into a lower one), takes out what is under 30 Hz (the coupling), and then does
what a small speaker in a plastic case does: two filters of the second order, a high-pass at 300 Hz and a low-pass at 4 kHz, with no peak. The level is
moderate: a note of the middle of the range peaks under 0.6 of the full scale. **These cuts are an approximation, chosen by ear and from the usual figures for
small speakers; no real machine was measured**, and they are the constants `SPEAKER_LOW_HZ` and `SPEAKER_HIGH_HZ` of `beeper.ol` if they want changing; `beepFilter` false gives the
square wave as it is. `beeper_test.ol` checks the response by frequency (a square wave of 80 Hz keeps about a third of its level, one of 1 kHz nearly all of it, one of 12 kHz about
a fifteenth, one of 8 kHz about a fifth) and that the filters' memory goes from one call to the next.

## A snapshot at any moment

F10, or RESET on a touch screen, starts the program over once the player has said yes. F8 keeps the machine as it is and F9 puts it back, as in the other emulators (`../lib/quicksave.ol`): the program goes on from there, to the T-state. The snapshot is the processor, the RAM
and the clock (`machineState`, `machine.ol`), with where the tape was and whether the machine was still booting (`sessionState`, `session.ol`). It takes about 130 KB in the store.

## What is verified, and what is not

No real Spectrum was available, so "verified" means checked against a source that could be read, or against the ROM's own behaviour.

- **The Z80** is the one of the ZX81, checked against the SingleStepTests cases (`../lib/z80_test.ol`).
- **The machine** boots the ROM to its copyright line, which it finds 48 KB under; the ROM's own frame counter goes up once a frame; BASIC can be typed and answers (`PRINT 6*7`);
  a program is saved by the ROM's own SAVE and loaded back by its LOAD (the .TAP file a SAVE makes is read again, byte for byte); the ROM's BEEP routine asked for middle C
  makes 262 periods in the second it was asked; a .SNA file starts the machine where it was made (files written by the tests only: no one else's was tried).
- **The game**, Manic Miner, is loaded by the ROM from its tape, shows its title and, on a key, its first cavern, with the score and the air (`spectrum_test.ol`). It was seen
  running in colour in the program. An arrow walks the miner without making him jump. **No game was played through.**
- **The colours** are the machine's eight, normal or bright, and the border follows port FE: it fills a band round the picture, not the whole screen. The levels (205 of 255 for a colour without brightness) are the usual ones; none was
  measured on a screen.

Not done: the **contention** of the memory (the video chip slowing the processor down for the memory they share, from 4000 to 7FFF, while it draws the picture), so a program that
counts its cycles to the line (a loader that times its pulses, a screen effect that changes the border or the attributes at a precise moment) does not do what it does on the
real machine; the **floating bus**; the **border** of a picture that changes during a frame (the loading stripes, a multicolour effect); the words of the **extended mode** of the BASIC
keywords (BEEP, the functions), which the host's keyboard cannot type as words (the keys of the touch keyboard can, as the machine has them); a Kempston joystick; the 128 KB machine
and its sound chip; the tape's pulses, and with them the tape in a real recorder.

## Speed

The machine has to run at 3.5 million T-states a second. The processor loop that makes most of the speed is `z80Burst` (`../lib/z80.ol`): between two interrupts the machine hands it
the plain instructions (loads, increments, jumps, calls, arithmetic, IX and IY, port access, and LDIR as a whole), which it runs with the program counter and the
stack pointer in local variables, and it sends the rest (DAA, CPL, HALT, EI, the halves of IX and IY...) one at a time to `step`. `fastPaths` false (a test setting) runs
everything through `step`, which is how the tests compare the two.

In Chromium (WebAssembly, one container), an image of the machine, processor and sound, takes 1.2 ms in Manic Miner, 2.4 in Cauldron and 3.7 in a BASIC program that prints and
draws, of the 20 ms it has. Most of the work of a game is in its own code, so one that computes more gains less. The program caps the work of a frame
(`MAX_CYCLES_PER_FRAME`), so a machine too slow plays in slow motion instead of freezing, and the speed indicator over the picture says so.

## Running the tests

    ./build/ollin docs/samples/spectrum/bus_test.ol
    ./build/ollin docs/samples/spectrum/beeper_test.ol
    ./build/ollin docs/samples/spectrum/video_test.ol
    ./build/ollin docs/samples/spectrum/keys_test.ol
    ./build/ollin docs/samples/spectrum/tape_test.ol
    ./build/ollin docs/samples/spectrum/spectrum_test.ol

or `bash tests/samples.sh`, which runs them with all the others.
