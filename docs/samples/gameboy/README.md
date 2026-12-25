# Game Boy

A Game Boy (the original, DMG) written entirely in Ollin: the processor, the picture chip, the sound chip, the timers, the cartridges' circuits and the buttons, running a choice of well-known cartridges
(115 of them, Tetris first) behind a boot ROM of our own. The files:

- `../lib/sm83.ol`: the SM83, the console's processor, checked instruction by instruction against the SingleStepTests cases (`../lib/sm83_cases.bin`, written by `tools/gen_sm83_cases.py`).
- `../lib/gbcart.ol`: the cartridges' circuits: no circuit, MBC1, MBC2, MBC3 with its clock, and MBC5, with the RAM that a battery keeps and the state for a snapshot.
- `../lib/gbppu.ol`: the picture chip, which works dot by dot (a dot is a T-state): the four modes of a line, the background, the window, the sprites, the interrupts of the STAT register, the locks of the video RAM and of the sprite memory, and the 160 by 144 picture (`lcd`).
- `../lib/gbapu.ol`: the sound chip: two square voices (one with a sweep), the wave voice and the noise voice, the length counters, the envelopes, the sequencer, mixed into samples at 32,768 Hz for a sound stream (`../lib/chipout.ol`).
- `bus.ol`: the memory map, and the transfer into sprite memory (OAM DMA), which holds the bus while it goes.
- `machine.ol`: the console as a whole: the clock, the timers, the serial port, the buttons, the interrupts, `machineRun` and `machineRunShowing`, which runs the machine and shows each picture the moment it is complete.
- `session.ol`: power-on with a cartridge, the picture drawn at the end of each frame, the cartridge's RAM kept in the store, and the snapshots.
- `video.ol`: the picture on the host's screen: the shades of `lcd` put into an image at once.
- `roms/boot.rom`: the boot ROM, 256 bytes of the console's own machine code, written here. Its source is `roms/boot.asm`, and `python3 tools/asm_sm83.py docs/samples/gameboy/roms/boot.asm docs/samples/gameboy/roms/boot.rom` makes it again (`tests/check_cartridges.sh` checks that the two agree).
- `programs/ollin.gb`: a demo of ours, the Spectrum's one in this console's machine code: the name, a net of lines, circles and a tune, in three greys on black that turn with the notes. Its source is
  `programs/ollin.asm`, assembled as the boot ROM is, and `demo_test.ol` runs it. It has not the maker's logo in its header, without which a real console starts nothing.
- `touchpad.ol`: the controls on a touch screen, several fingers at once.
- `programs.ol` and `library.ol`: the menu. `library.ol` is written by `tools/fetch_gameboy.py` and is not edited; `games/README.md` describes the choice of cartridges.
- `gameboy.ol`: the screen, the keys, the menu and the sound output (`../lib/emushell.ol`, shared with the other emulators).
- `testroms/`: the test ROMs the emulator is checked against (`tools/fetch_gameboy_tests.py` fetched them; below), and the `*_test.ol` files that run them.

## How the machine is made

**Time is the T-state**, 4,194,304 a second, and the processor sets the pace. The chips are lazy: the picture chip, the timers and the serial port are brought up to a moment only when something needs them, which is an access
of the processor to one of them (at the exact cycle of the access, and a cycle is counted before the access, as the real one's is) or the start of an instruction, when an interrupt request that the game has allowed must be there to be seen. A halted
processor goes straight to the next event that can ask for such an interrupt. So does a game that waits in a loop instead: a turn of the loop that changed nothing
and read nothing that moves by itself will be followed by the same turn until that event, so the clock is moved by whole turns, and so are the delays counted in a register (`skipWait` in `machine.ol`, held to an instruction-by-instruction run by `wait_test.ol`). This is what keeps a machine of four million events a second affordable, and what makes the picture exact to the dot where the
games' tricks need it: a register written in the middle of a line takes effect at the dot it was written at.

**The picture is drawn when a frame is complete** (`machineRunShowing` stops at the end of each frame, while `lcd` is whole), whatever the host's own frame falls on, so there is no tearing. 
**The console starts on a boot ROM of our own** (the maker's is not ours to ship), which the processor runs from address 0 as the real one does: it clears the video RAM, puts the name "Ollin" in tiles, brings it down the screen with the
scroll register, rings two notes on the first voice, leaves the registers as the maker's ROM leaves them and writes to FF50, which takes it off the bus and gives the cartridge its first 256 bytes back (`mapBoot` in `machine.ol`).
It does not check the cartridge's header, as the maker's does. Any key or touch cuts it short, and the last line of the menu turns it off for good: the machine then starts as it would have been left (the processor at 0100). `boot_test.ol` runs it.

**A cartridge's battery RAM is kept** in the store under the file name (`session.ol`: at most once in two seconds while a game writes it) and put back at the next power-on. A snapshot (S or F8, and L or F9 to go back to it; the buttons SAVE and LOAD on a touch screen) is the whole
console at the moment, taken where the picture chip is steady (a snapshot asked for in the middle of a line is taken a few dots later), kept under the cartridge's file name, and trusted only when `sessionStateValid` accepts it.
The snapshot holds the battery RAM too, so going back to it undoes what the game saved after it. When a cartridge has both a snapshot and a save of the game, starting it from the menu asks which to go on from,
and the later one stands out (`savedSinceQuick`). RESET, F10 or R switches the console off and on again with the game's save, once the player has said yes.
A game that uses its battery RAM to work in (Super Mario Land 2, Wario Land, Kirby's Dream Land 2, Donkey Kong Land, Pokemon, Mole Mania) seems to have saved a moment after any snapshot, so its own save is the one that stands out.

## What is checked

- **The processor**: every instruction against the SingleStepTests cases; Blargg's `cpu_instrs` (all eleven ROMs), `instr_timing` and `mem_timing` pass (`blargg_*_test.ol`).
- **The picture**: `dmg-acid2` is drawn exactly (no pixel differs). Of the Mealybug Tearoom tests, which change the chip's registers in the middle of a line to the dot, 24 have an expected picture and
  **none is exact**: `picture_roms_test.ol` holds, for each, the number of pixels that differ and fails if it grows. What is wrong is the timing of the changes within the line of mode 3
  (the position of the background fetch when a register changes, the window's start, the lock of the palettes), which only a few games depend on.
- **The sound**: nine of the twelve `dmg_sound` ROMs pass (registers, length counters, trigger, sweep, sweep details, overflow on trigger, length counters during power, registers after power). The three that read or write the
  wave RAM while the wave voice plays (09, 10, 12) are not modelled: on the real chip the wave RAM then shows the byte being played, here it shows its content.
- **The timers and the serial port** are checked by Blargg's ROMs and by tests of the edges (`machine_test.ol`): the lost writes at an overflow, the reload window, the abort of a transfer.
- **The games**: all 115 cartridges of the menu were started and run for seven seconds of the console's time (`powerOn`, then frames, with Start pressed now and then): none stopped on an unknown opcode or an error and all draw a picture of more than one shade at some moment. **That is all that has been checked of them**: nobody has played them through.
  Running them found one fault, since corrected: a game that copies sprites out of the video RAM and runs its code from the cartridge meanwhile was held off the cartridge, because the transfer held the whole bus (`bus.ol`, `dmaFromVideo`).

## What is not modelled

The Game Boy Color (the palettes, the second bank of video RAM and of work RAM, the double speed); the Super Game Boy's borders; the link cable (a byte sent is read back as 0xFF, and what a game sent is kept in `serialText`);
the infrared port; the circuits that are not in the table of `gbcart.ol` (a cartridge of another kind is refused with a message). Small things of the real chip that no test or game here needs: the
request of mode 2 at line 144, a change of LCDC bit 5 in the middle of a line, the byte a conflicting access reads during a transfer into sprite memory (it reads 0xFF, the real one the byte being transferred).

## Speed

The machine takes five to seven milliseconds of the host's time for a frame of a busy game (Tetris, Zelda) on a desktop, and a little more than one for drawing the picture: the host's frame is sixteen. (A browser runs this several times slower.) A slower host plays in slow motion
(the meter at the corner says so) rather than freezing: a frame of the host runs at most two frames of the console (eight in fast forward).
