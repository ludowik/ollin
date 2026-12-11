# ZX Spectrum 48K

A Sinclair ZX Spectrum 48K written entirely in Ollin, running the machine's own 16 KB ROM, with its BASIC. The files:

- `../lib/z80.ol`: the Z80, shared with the ZX81 (see `../zx81/README.md` for what it was checked against).
- `bus.ol`: the memory map: the ROM at 0000, the 48 KB of RAM from 4000, and the cells of the picture that a write marks.
- `machine.ol`: the machine as a whole: the frame of 69,888 T-states with its interrupt, the keyboard and the other ports, the border, the flash, and `machineRun`.
- `beeper.ol`: the loudspeaker: the changes of bit 4 of port FE, turned into the samples of a stream.
- `video.ol`: the picture as data (where the lines of a cell are, the colours, the runs of pixels of a byte) and the text on the screen, read back through the ROM's character set, for the tests.
- `keys.ol`: the host's keyboard onto the matrix (`../lib/keymatrix.ol`, shared with the Oric and the ZX81), and a line of BASIC typed as the keys that make it.
- `tape.ol`: the .TAP cassette, read and written by the machine in place of the ROM's two routines.
- `snapshot.ol`: the .SNA snapshots of a 48K machine, loaded and made.
- `session.ol`: power-on and what goes on from image to image, without a screen: the tests run it as it is.
- `programs.ol`: the programs the menu offers.
- `spectrum.ol`: the screen, the keyboard and the menu (`../lib/emushell.ol`, shared with the Oric, the ZX81 and the Vectrex).

## How the machine is made

The Spectrum has a video chip (the ULA) that reads the screen from the RAM by itself, so the picture is not made by the processor, as the ZX81's is: the emulator draws
it from the memory. The bitmap is at 4000 (256 by 192 pixels, in the order the chip reads it: three thirds of the screen, a character row at a time, the eight lines of a
character 256 bytes apart) and the attributes at 5800 (a byte a cell of 8 by 8 pixels: ink, paper, brightness and flash). A write to the screen marks its cell, and only
the cells that changed are drawn again.

The maskable interrupt is raised at the start of each frame (69,888 T-states, which is 50 images a second at 3.5 MHz) and held for 32 T-states; the ROM takes it in
interrupt mode 1, counts the frames in its FRAMES variable and scans the keyboard. A `HALT`, which a game uses to wait for the frame, is run in one go up to the next
interrupt (`fastPaths`), and `spectrum_test.ol` runs a session both ways and compares everything.

The keyboard is the machine's: 8 half-rows of 5 keys, read on port FE with the half-rows chosen by the high byte of the address. A key the host holds is held on the matrix, which
is what a game reads; a character typed that the host does not hold is pressed for a few frames, with CAPS SHIFT or SYMBOL SHIFT as the Spectrum needs.

The tape is the ROM's own, with its two routines done by the machine ("turbo tape"): when the processor reaches LD-BYTES (0556) or SA-BYTES (04C2), one block of the .TAP file
is read into memory (or verified), or the block the program sends is kept, and the routine returns. The ROM's LOAD and SAVE do the rest: the names, the messages, the
headers, the program in memory. Starting a tape from the menu types `LOAD ""` once the machine is at its prompt. **A game with a loader of its own, one that reads the
tape's pulses itself (the speed-loaders of most commercial games from 1984), cannot be loaded this way**: those come as a .SNA snapshot, which the machine starts from at once.

## The ROM

`spectrum.rom` is the 16 KB ROM of the 48K Spectrum, kept in the repository at the owner's request, as for the ZX81's and the Oric's. It is `src/48.rom` of
github.com/chernandezba/zesarux (the emulator ZEsarUX), branch `master` (the commit was not recorded); SHA-1 `5ea7c2b824672e914525d1d5c419d71b84a426a2`, which is the checksum that
the 48K ROM of the other emulators has. It is not our work: the ROM is the property of its rights holders, and nothing here says that it may be redistributed. The licence of the
repository it came from was not checked either. Three other dumps of the 48K ROM, in the TOSEC set on archive.org, differ from it in 272 to 2,516 bytes; this one was taken for
being the reference checksum.

## The programs

A program menu starts the BASIC prompt or one of the tapes of `games/`, which are other people's programs (`games/README.md` says where they come from). To add a tape,
put its .TAP file beside the program and add a line to the list of `programs.ol`; a file with the extension .sna is started as a snapshot.

## The sound

The loudspeaker is one bit (bit 4 of port FE), so the machine's own sound is a square wave, which is bright and harsh. `beeper.ol` turns the changes of that bit into samples
(each is the mean of the speaker over the time it covers, so a high note does not fold back into a lower one), takes out what is under 30 Hz (the coupling), and then does
what a small speaker in a plastic case does: two filters of the second order, a high-pass at 300 Hz and a low-pass at 4 kHz, with no peak. The level is about half of what the
square wave alone would give (a note's peak is under 0.7 of the full scale, against 0.98 before). **These cuts are an approximation, chosen by ear and from the usual figures for
small speakers; no real machine was measured**, and they are the constants `SPEAKER_LOW_HZ` and `SPEAKER_HIGH_HZ` of `beeper.ol` if they want changing; `beepFilter` false gives the
square wave as it is. `beeper_test.ol` checks the response by frequency (a square wave of 80 Hz keeps about a third of its level, one of 1 kHz nearly all of it, one of 12 kHz about
a fifteenth, one of 8 kHz about a fifth) and that the filters' memory goes from one call to the next.

## A snapshot at any moment

F8 keeps the machine as it is (`quickSave`, `session.ol`) and F9 puts it back (`quickLoad`): the program goes on from there, with no menu, and a message over the picture says which
happened (F9 before any F8 says there is none). It is a .SNA snapshot (`snapshot.ol`) with what that format does not keep: whether the processor was in a HALT, both interrupt
flip-flops, and where the tape was.

The snapshot is also put in the browser's store (the `data` module), one per program, under the name of its file (the BASIC prompt has its own): a later run of the same game, even
on its title or while it loads, goes back to it with F9. What is read back is only trusted when it is a snapshot (the right number of bytes, each between 0 and 255, the other fields
of the right kind): the store is written by a program and can be edited by anyone, and a loaded snapshot of the wrong shape would stop the machine. It takes about 130 KB in the store,
which belongs to this browser on this device (it does not follow the user to another, and clearing the site's data removes it). On a touch screen the two buttons F8 and F9 of the last row of the keyboard do the same.
(F5, the first choice, is the browser's reload, which the engine does not stop; F8 and F9 have no meaning for a browser.)

## What is verified, and what is not

No real Spectrum was available, so "verified" means checked against a source that could be read, or against the ROM's own behaviour.

- **The Z80** is the one of the ZX81, checked against the SingleStepTests cases (`../lib/z80_test.ol`).
- **The machine** boots the ROM to its copyright line, which it finds 48 KB under; the ROM's own frame counter goes up once a frame; BASIC can be typed and answers (`PRINT 6*7`);
  a program is saved by the ROM's own SAVE and loaded back by its LOAD (the .TAP file a SAVE makes is read again, byte for byte); the ROM's BEEP routine asked for middle C
  makes 262 periods in the second it was asked; a snapshot of the machine starts a new one where the first was (our own snapshots only: no one else's was tried).
- **The game**, Manic Miner, is loaded by the ROM from its tape, shows its title and, on a key, its first cavern, with the score and the air (`spectrum_test.ol`). It was seen
  running in colour in the program. **No game was played through**, and the effect of the keys on the miner was not checked (`spectrum_test.ol` checks only the key that starts the game).
- **The colours** are the machine's eight, normal or bright, and the border follows port FE: it fills a band round the picture, not the whole screen. The levels (205 of 255 for a colour without brightness) are the usual ones; none was
  measured on a screen.

Not done: the **contention** of the memory (the video chip slowing the processor down for the memory they share, from 4000 to 7FFF, while it draws the picture), so a program that
counts its cycles to the line (a loader that times its pulses, a screen effect that changes the border or the attributes at a precise moment) does not do what it does on the
real machine; the **floating bus**; the **border** of a picture that changes during a frame (the loading stripes, a multicolour effect); the keys of the **extended mode** of the BASIC
keywords (BEEP, the functions), which the host's keyboard cannot type as words (the keys of the touch keyboard can, as the machine has them); a Kempston joystick; the 128 KB machine
and its sound chip; the tape's pulses, and with them the tape in a real recorder. The saved programs (a SAVE) are not kept between two runs of the program.

## Speed

The machine has to run at 3.5 million T-states a second. The processor loop that makes most of the speed is `z80Burst` (`../lib/z80.ol`): between two interrupts the machine hands it
the plain instructions (loads, increments, jumps, calls, the arithmetic of the accumulator, port access, and LDIR as a whole), which it runs with the program counter and the
stack pointer in local variables, and it sends the rest (the prefixed instructions, EXX, DAA, HALT, EI...) one at a time to `step`. `fastPaths` false (a test setting) runs
everything through `step`, which is how the tests compare the two.

Measured on one container, on Manic Miner, **before** this loop: about 17 million T-states a second natively and 4.5 million in the browser (Chromium, WebAssembly), 1.3 times the
real machine. **With it**: the loading and the title (the tape routine, the music) run at 34 million natively against 12 without it (2.8 times faster), and the first cavern, with
the miner standing or walking, at about 130 million natively and **58 million in the browser, 17 times the real machine**. That second figure is flattered by what that game does
in a frame (most of its time is an LDIR copy, which the loop does in one go), so a game that computes more will gain less; the program caps the work of a frame
(`MAX_CYCLES_PER_FRAME`), so a machine too slow plays in slow motion instead of freezing, and the speed indicator over the picture says so.

## Running the tests

    ./build/ollin docs/samples/spectrum/bus_test.ol
    ./build/ollin docs/samples/spectrum/beeper_test.ol
    ./build/ollin docs/samples/spectrum/video_test.ol
    ./build/ollin docs/samples/spectrum/keys_test.ol
    ./build/ollin docs/samples/spectrum/tape_test.ol
    ./build/ollin docs/samples/spectrum/spectrum_test.ol

or `bash tests/samples.sh`, which runs them with all the others.
