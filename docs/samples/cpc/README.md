# Amstrad CPC 6128

An Amstrad CPC 6128 written entirely in Ollin, running the machine's own ROMs: its system, its BASIC 1.1 and AMSDOS, the system of its disks. The files:

- `../lib/z80.ol`: the Z80, shared with the ZX81, the Spectrum and the ColecoVision (see `../zx81/README.md` for what it was checked against), with `z80_times.ol`: on this machine every instruction lasts a whole number of microseconds.
- `bus.ol` and `../lib/z80bus.ol`: the memory: 128 KB of RAM in eight banks with the seven layouts of the gate array, and the ROMs that cover its two ends when it is read.
- `raster.ol`: the video chip (a 6845, the type 0) and the part of the gate array that counts lines to interrupt the processor.
- `video.ol`: the picture, taken line by line as it goes by, and the text on the screen, read back through the system's character set, for the tests.
- `../lib/psg.ol`: the AY-3-8912, shared with the Oric.
- `disk.ol`: the disk drive, a NEC 765, and the disk images (.dsk). What the programs write is kept by `../lib/diskstore.ol`, shared with the Oric.
- `keys.ol`: the host's keyboard and the joystick onto the matrix (`../lib/keymatrix.ol`, shared with the Oric, the ZX81 and the Spectrum).
- `machine.ol`: the machine as a whole: the ports, the 8255 between the processor, the sound chip and the keyboard, and `machineRun`.
- `session.ol`: power-on and what goes on from image to image, without a screen: the tests run it as it is.
- `programs.ol`: the programs the menu offers; `games/README.md` describes the disks.
- `programs/ollin.dsk`: a demo of ours, the Spectrum's one in this machine's machine code: the name in five colours, a net of lines, circles and a tune. Its source is `programs/ollin.asm`, and
  `python3 tools/cpc_disk.py docs/samples/cpc/programs/ollin.asm docs/samples/cpc/programs/ollin.dsk` makes the disk of it (`tests/check_cartridges.sh` checks that the two agree). `demo_test.ol` runs it.
- `cpc.ol`: the screen, the inputs, the menu and the sound output (`../lib/emushell.ol`, shared with the other emulators); on a touch screen, `../lib/keystick.ol`, the controls that `programs.ol` describes for each program, shared with the Oric, the ZX81 and the Spectrum.

## How the machine is made

The picture has no fixed place in the memory and no fixed size: the video chip counts characters, lines and rows by the numbers a program gave its registers, and the gate array turns the bytes it finds into 2, 4 or 16
colours out of 27, by a mode and by pens that can change at any time. Programs use that: they change the colours on the way down, start the frame again in the middle of the screen to scroll a part of it, or take over the
border. So the picture cannot be drawn from the memory at the end of the frame. Each line is **taken as it goes by**: its bytes, its mode, its colours. The engine then turns the codes of the lines into pixels
(`image.setPixels`, one list of colours a line).

The gate array interrupts the processor every 52 lines, six times a frame, which is what a program splits its screen by. `raster.ol` keeps the counters, a line at a time; the processor runs alone until the first moment at which
they may interrupt it (`rasterWait`), or until the end of the line while the screen goes by, so that what a program writes behind the beam is not seen before the next picture.

The end of the frame is decided when its last line begins, and the vertical pulse starts as soon as its row is the one that goes by, even in the middle of it: Pinball Dreams and Batman Forever count on both.

## The disks

Starting a disk types `run"NAME`, with the file that looks like the first one of its directory, or the one that `programs.ol` says. The drive waits for the program: a byte is there as soon as it is asked for and the head moves
at once, so a disk loads in a fraction of the time it took. Faulty and weak sectors, by which disks were protected, are given back as the extended images have them.

The BASIC of the menu has an empty disk in its drive: `SAVE "NAME"`, `LOAD "NAME"`, `CAT` and `RUN "NAME"` are the machine's own. What is written on a disk, a program or a game's scores, is kept in the browser's storage and is
there the next time; delete, on its line of the menu, forgets it. The files of `games/` never change.

## The keyboard

A key of the host is the CPC's key of the same place or sign: a sign typed on a keyboard of another country is made of the CPC's keys that give it. COPY is F7 and CLR is delete; the function keys are F1 to F6.
In a game the arrows are the joystick, or the keys that the game has in its place (`programs.ol`), space is both the space bar and the first button, alt the second.

## What is verified, and what is not

- **The Z80** and its times: `../lib/z80_test.ol` (the zexdoc suite) and `z80_times_test.ol`. **The sound chip**: `../lib/psg_test.ol`.
- **The video chip** is checked by `raster_test.ol` against what its data sheet and the guides of the CPC's programmers say, **not against a real machine**.
- **The machine**: `machine_test.ol` and `session_test.ol` boot the ROMs, type BASIC and read the answers on the screen; `video_test.ol` checks that the picture is the same at full speed and one instruction at a time;
  `disk_test.ol` saves, loads and catalogues with the machine's own system; `games_a_test.ol` and `games_b_test.ol` start every disk of the menu and take it through a snapshot.
- **Seen**: every disk of the menu was started and looked at, and played for a few seconds (`games/README.md`). **None was played through**, and the sound was not compared with a real machine's.

What is not modelled: a program that changes the colours, the mode or the length of a line **inside a line** (parts of Batman Forever do; they show the wrong colours there), the other types of the video chip, the cassette, a second
drive, the CPC Plus.
