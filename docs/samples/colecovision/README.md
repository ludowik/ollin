# ColecoVision

A ColecoVision written entirely in Ollin, running the console's own 8 KB BIOS (OS 7) and the cartridges of the whole No-Intro set (200 of them). The files:

- `../lib/z80.ol`: the Z80, shared with the ZX81 and the Spectrum (see `../zx81/README.md` for what it was checked against).
- `../lib/tms9918.ol`: the TMS9918A video chip: its ports, registers, 16 KB of video RAM, four modes, 32 sprites, flags and interrupt. It is a chip of its own so that another machine (the MSX, the SG-1000) can use it.
- `../lib/sn76489.ol`: the SN76489 sound chip, likewise, and `../lib/chipout.ol`, the output stage it shares with `../lib/psg.ol` (the coupling filter and the hand-over to a sound stream).
- `bus.ol`: the memory map: the BIOS at 0000, the 1 KB of RAM repeated eight times over 6000-7FFF, the cartridge at 8000, and nothing driving the rest.
- `controls.ol`: the two controllers as the console reads them: a joystick half and a keypad half, chosen by a write to a port.
- `machine.ol`: the console as a whole: the frame of 262 lines of 228 T-states, the end of the picture, the non-maskable interrupt, the ports, and `machineRun`.
- `session.ol`: power-on with a cartridge, what goes on from image to image, the text on the screen (for the tests) and the snapshots.
- `video.ol`: the picture on the host's screen: the cells that changed are drawn into an image, and the sprites over it, row by row.
- `touchpad.ol`: the controllers on a touch screen: a joystick, two fire buttons, a keypad and a row of buttons, several fingers at once.
- `programs.ol` and `library.ol`: the menu. `library.ol` is written by `tools/fetch_colecovision.py` and is not edited.
- `programs/ollin.col`: a demo of ours, the Spectrum's one in this console's machine code: the name in five colours, a net of lines, circles and a tune. Its source is `programs/ollin.asm`, and
  `python3 tools/asm_z80.py docs/samples/colecovision/programs/ollin.asm docs/samples/colecovision/programs/ollin.col` makes the cartridge of it (`tests/check_cartridges.sh` checks that the two agree). `demo_test.ol` runs it.
- `colecovision.ol`: the screen, the keys, the menu and the sound output (`../lib/emushell.ol`, shared with the other emulators).

## How the machine is made

The processor is a Z80 at 3.579545 MHz. The BIOS is at 0000, 8 KB; the expansion port at 2000-5FFF has nothing plugged in and reads 0xFF; 6000-7FFF is 1 KB of RAM (the address lines above 9 are not decoded, so the RAM
shows eight times); the cartridge is at 8000-FFFF, a ROM that a write does not change. The BIOS looks at the first two bytes of the cartridge (`AA 55`: a game; `55 AA`: a test cartridge, which skips the title),
sets the video chip up, shows the title for twelve seconds, then jumps to the start address in the cartridge's header. The picture ends after 192 lines (43,776 T-states of the 59,736 of a frame); the video chip then
raises its flag and, if it is allowed, the processor's non-maskable interrupt, which is where a game changes the video RAM for the next picture.

The ports are the console's: `0xA0-0xBF` the video chip (bit 0 picks the data port or the control and status port), `0x80` and `0xC0` select the keypad or the joystick half of the controllers, `0xE0-0xFF` the sound
chip when written and the controllers when read (bit 1 of the address picks the controller). The BIOS's own `CONT_SCAN` and `DECODER` routines are what the controllers were written against: the table that turns a keypad
code into a key (`DEC_KBD_TBL`) is in `controls_test.ol`, and every key goes through it and comes back as itself.

**The picture is the video RAM at the moment the picture ends.** `vblankHook` draws from the chip's tables then, before the interrupt, so that what the game does in its interrupt handler (the next picture) is not drawn too early.
Sprites are looked at at the same moment: the four to a line, the fifth sprite flag, the coincidence flag. The chip's timing within the picture is not modelled: a register or the RAM changed while the picture is drawn takes
effect for the whole picture. Zaxxon, which this was made for, does not need more; a game that changes the colours or the tables part-way down the picture (a split screen) will show it.

The video chip draws **only what changed** (`vdpCellDirty`, `vdpPatDirty`): a write to a name marks its cell, a write to a pattern or a colour marks every cell that shows it. The sprites are drawn every picture.

The BIOS shows its title for twelve seconds of a real console. `runSession` goes through that part sixteen times faster and without sound (`booting`): until the processor is seen in the cartridge, or for seventeen seconds of a console whose BIOS starts none.

## The menu

The list is long, so it scrolls (`../lib/choices.ol`, which keeps a short list squeezed on the screen as before): up and down move, a drag or the wheel scrolls, a letter or a digit goes to the first title that begins with it, return or a tap
starts it. The cursor stands on Zaxxon when the program starts. The cartridges are named in `library.ol` and **not written out in the code**: a program that names its data files is sent them all at its start, which two hundred ROMs make
three and a half megabytes. `file.read` of a name the page has not been given asks the page for it when it is read (`../../views/tutorial.html`, "The file module"), so only the cartridge that is started is downloaded.

## The ROMs

`roms/bios.rom` is the 8 KB OS 7 ROM of the ColecoVision, `games/` holds the 200 cartridges of a No-Intro set. `tools/fetch_colecovision.py` downloads them again and
writes `roms/bios.rom`, the files of `games/` and `library.ol`. `games/README.md` has the rest.

## What is verified, and what is not

- **The Z80** is checked by `../lib/z80_test.ol` against the zexdoc suite (see `../zx81/README.md`).
- **The video chip** is checked by `../lib/tms9918_test.ol` against the TI data manual and Programmer's Guide as read by the author: the ports and the read-ahead, the tables of each mode, the sprite rules (the line a sprite begins
  on, the 16 by 16 layout, the doubling, the early clock, the fifth sprite, the coincidence). **Not against a real chip**; two points are from memory of other emulators and not from the manual: the sprite Y values above 224 are
  taken as above the picture, and the low five bits of the status are the number of the last sprite looked at when there is no fifth one.
- **The sound chip** is checked by `../lib/sn76489_test.ol` against the description on SMS Power and its data sheet: the latch and data bytes, 440 Hz for a register of 254, the attenuation of 2 dB a step, and the noise's shift
  register against a model written a second time one tick at a time. **The taps of the noise** (bits 0 and 1 feeding bit 14, a register of 15 bits) are those that page gives for the ColecoVision and are not measured on one.
  The loudspeaker is not modelled; the output is a high pass at 90 Hz and a gain.
- **The machine** is checked by `machine_test.ol` with the real BIOS: with no cartridge it asks for the power to be turned off; with Zaxxon it shows its title, waits twelve seconds, offers its options, and the key 1 starts the
  game in Graphics II with sprites. Running in bursts and one instruction at a time give the same video RAM, registers and frame count.
- **Seen**: Zaxxon was started from the menu in a browser (Chromium), played for a few seconds with the keyboard and the touch controls, and the picture, the sprites and the sound were looked at. **No other cartridge was
  started**; the 199 others are in the menu and will run or not. **Not tried on a real phone.**

## Speed

On a native build the machine runs at about 60 million T-states a second in Zaxxon (17 times the real console), without the drawing. In a browser (Chromium, WebAssembly, software rendering, in the
container the tests run in) the speed meter reads a margin of about 3: the emulation alone could run three times as fast as it must. The loops in which a game waits for the end of the picture are gone through at once
(`z80PollTurn` in `../lib/z80.ol`), so a game that waits a lot costs the least. The speed indicator over the picture appears when it falls behind.

## A snapshot at any moment

F8 keeps the console as it is and F9 puts it back (on a touch screen, the F8 and F9 buttons of the row); F10, or RESET, starts the cartridge over once the player has said yes. The snapshot is kept in the `data` store under the name of the cartridge's file (two lines of the menu can share a title, never a file), so the next run of the same game can go back to it
(`../lib/quicksave.ol`); a snapshot read back from the store is only trusted when `sessionStateValid` accepts its shape. It holds the processor, the video RAM and registers, the sound chip, the 1 KB of RAM, the place in the frame and whether the BIOS's title is over.

## Not modelled

The expansion port (the Atari 2600 adapter, the Super Game Module with its RAM and its AY sound chip, the ADAM), the driving and roller controllers (the spinner), and the video chip's timing within the picture.
