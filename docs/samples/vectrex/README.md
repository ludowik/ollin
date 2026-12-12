# Vectrex (work in progress)

A Vectrex console written entirely in Ollin. So far: the memory bus (`bus.ol`), the Motorola 6809 (`cpu.ol`), the 6522 VIA
(`../lib/via6522.ol`, shared with the Oric), the beam that draws the vectors (`beam.ol`), the controls (`controls.ol`: joysticks and buttons), the sound chip itself (`../lib/psg.ol`, shared with the Oric, with the protocol of its bus) and `machine.ol`, which resets them together, wires the VIA's two hooks to the beam and the controls and runs the console and the sound chip (`machineRun`). `session.ol` is what the program does at power-on and for each image (`powerOn`, `runSession`), under the same names as the Oric's and the ZX81's. `vectrex.ol` shows the screen and reads the keyboard (the arrows are
joystick 1, A S D F its four buttons) and the touch screen (`touchpad.ol`: an analogue stick on the left half, four buttons at the
bottom right; they appear at the first touch, and a keyboard axis wins over the stick). The chip's samples go to the engine's `sound.stream`; a menu (`cartridges.ol`) starts either the console's built-in game, Mine Storm, or a cartridge from a short list.

## The system ROM

`bios.bin` is the console's 8 KB system ROM (it holds Mine Storm), kept in the repository at the owner's request. It was taken
from `rom.dat` in the vecx emulator's repository (github.com/jhawthorn/vecx); SHA-1 `65d07426b520ddd3115d40f255511e0fd2e20ae7`.
It is not our work: the Vectrex belongs to its rights holders. RetroPie reports that Smith Engineering allowed the free,
non-commercial distribution of the original Vectrex ROMs in 1992; this was not checked at the source, and it covers neither
commercial use nor third-party games.

## The cartridge

The menu lists Mine Storm (what the system ROM runs with nothing in the slot) and every file of the `CARTRIDGES` list of `cartridges.ol` that is there. To
add a cartridge of your own (32 KB at most, no banking), put its `.bin` file beside the program, in the browser as a resource of the project, and add a line to that
list. M (or the MENU button that shows once the screen has been touched) goes back to the menu.

`game.bin` is **Vexpawn**, a game of Hexpawn (pawns on a 3x3 board, the Vectrex learns from its games) by Kokovec, taken as
`Binary/Vexpawn.bin` from github.com/Kokovec/Vexpawn at commit `ea0e40a5b37ea98bea533361d7ce01ccac7bc2c3`; SHA-1 `7287b93dd150bb15ab4cb8536ee4d0262a6bce67`. It is released under the GNU GPL
version 3, whose text is in `LICENSE-vexpawn`; the sources are in that repository. Any other cartridge of up to 32 KB can replace it.

## The picture, and the flicker of some games

The picture is the lines the beam has drawn in the last frame (30,000 cycles, one 50 Hz frame of the console), at the brightness the game gave them, with under them **the ghosts**: the picture as it was
at up to three earlier moments (at least 10,000 cycles apart, up to 30,000 back), drawn dimmer, the brightness halving every 8,000 cycles (`GHOST_HALF_LIFE` in `beam.ol`). It stands for the phosphor, which does not
go out at once. **The decay is an approximation: no real screen was measured.**

A game that redraws its whole picture at 50 Hz (Vexpawn: 30,015 cycles between two redraws of a line, measured) looks as it always did, since its lines are redrawn on top of their ghosts. A game that cannot
keep up flickers on the real console as well: Berzerk with many robots redraws every 55,000 cycles or so (about 27 Hz), and some of its objects are drawn only every other time. Before the ghosts a line vanished one frame after it
was drawn; now it fades, and the brightness of the whole picture changed from one image to the next by 12 % on average (90 % of the images: under 21 %) instead of 26 % (52 %), measured on Berzerk with many robots with a half-life of 20,000 cycles and a span of 60,000 (since shortened, at the request of the user, who found the persistence too long: the smoothing of the flicker is smaller and was not measured again). The flicker is reduced, not removed, and a moving shape leaves a faint trail for a frame or two. `beam_test.ol` checks the ghosts' bookkeeping (which are kept, which are dropped, their brightness).

**The dots.** The shots of the ship in Fortress of Narzod are dots: the system ROM's Dot routines hold the beam on, standing still (the ramp off), for about 34 cycles. The model only drew a beam
that moved, so these shots were never drawn at all (the sound and the score showed they existed). `beamRun` now draws a zero-length line when the beam is on and stands still for at least `DOT_MIN_TICKS`
(24) cycles; shorter, it is the lead-in of a line (4 to 15 cycles with the beam on and the ramp not yet started), which a real beam shows as a faint brighter start and the picture must not. Checked on the beam data:
a column of dots rises from the ship at about 1,000 units an image, their brightness falling from 120 to 80 with the distance, as in a recording of the real game; `beam_test.ol` checks the dot, its minimum and the blanked beam.

**What was tried and removed.** A glow under every short line (to make stars and dots visible) turned the letters of the score and the tips of the ship into white smears, and was removed; so was an additive blend. A dot is
now a small solid disc (`DOT_WIDTH` of the width of the picture, 1.5 pixels at least in radius) and nothing else is added to the lines. The stars of the enemy missiles (eight lines of 200 to 300 units) are drawn as the lines they are.

## A snapshot at any moment

F8 keeps the console as it is (`quickSave`, `session.ol`) and F9 puts it back (`quickLoad`): the game goes on from there, and a message over the picture says which happened. The snapshot is the
state of the processor, of the VIA with the clock, of the sound chip, of the beam and of the 1 KB of RAM (`machineState`, `machine.ol`). The cartridge and the system ROM are not in it, and
neither are the controls, which are read again; the picture is empty after F9 and drawn again within an image. It is kept under the name of the cartridge.

The snapshot is also put in the browser's store (the `data` module), one per program, so that a later run of the same program goes back to it with F9. What is read back is only
trusted when it has the shape of a snapshot (every field there, in its range, the RAM of the right size): the store is written by a program and can be edited by anyone, and a state of the
wrong shape would stop the machine. The store belongs to this browser on this device (it does not follow the user to another, and clearing the site's data removes it). On a touch screen the
F8 and F9 buttons do the same. It takes about 3 KB in the store.

`session_test.ol` checks that a snapshot goes on exactly as the first time (the processor, the clock, the VIA's timer, the beam, the RAM, the sound chip and the picture after the same number of
images, and again after a second return), and that the sound chip's registers are back after F9.


## What is verified, and what is not

No real console was available, so "verified" means compared with a source that could be read. The sources: the Motorola MC6809 programming
manual (text, partly garbled), MAME's 6809 core in two versions (the old table-driven one, mame0139, and the current bus-cycle one), MAME's
`6522via.cpp`, the Western Design Center W65C22 data sheet (text and timing figures), the Vectrex service manual, and the vecx emulator.
Downloaded code was only read, never run. Where this file says "equal", the comparison was made by a script over every case, not by eye.

**The 6809.**
- Cycles: the base count of every legal opcode of the three pages, the extra cycles of all 256 indexed post-bytes, PSHS/PSHU/PULS/PULU
  (5 plus one per byte, for all 256 post-bytes), RTI (6, or 15 with the entire state), the interrupt entries (IRQ and NMI 19, FIRQ 10) and the
  long branches (5, 6 when taken) are equal to the old MAME core's tables. The one disagreement with that table is `[n]` (extended indirect, +5 here,
  +8 there); the current MAME core, which counts bus cycles, gives 5, and the old table carries a note that its index cycles are approximate.
- Flags and results: ASL, ASR, LSR, ROL, ROR, COM, NEG, DEC, INC, TST, CLR, SEX, SUB, CMP, SBC, ADD (with the half carry), ADC, AND, OR, EOR
  for every value of A and both carries in, DAA for every A, H and C, ADDD, SUBD and CMPD over thousands of pairs, and MUL, are equal to
  the rules of the manual's text (ASL's V is bit 7 XOR bit 6, DEC's V is "the operand was $80", C is a borrow after a subtraction...) and to
  the standard definitions of the others. The status of the other instructions rests on the tests of `cpu_test.ol` only.
- Against the 6809 core of vecx, run on the same instructions: 100,000 random machines (one instruction each, a random one of the three
  pages, random registers, flags, memory and operands, the I/O range excluded), 67,738 of them legal in both, were compared on every
  register, the flags, the program counter, the cycles and a checksum of the RAM. Everything is equal except what follows. The H flag after NEG,
  ASL, SUB, CMP and SBC (undefined in the manual). DAA, where vecx forgets a carry that was already set (the manual says C stays set,
  and MAME and we keep it). RTI, where vecx reads the E bit of the flags it is about to replace instead of the pulled ones (so it pulls the
  wrong number of registers; MAME and we read the pulled one). An indexed post-byte for `[n]` with a register field other than 00 (BF, DF, FF), which vecx
  does not decode as extended indirect and MAME and we do. And the forms we refuse (below), which vecx runs. The generator and
  the comparison were throwaway scripts: they are not in the repository, since they need vecx's source.
- SYNC takes 4 cycles and the resumption of a CWAI by an interrupt 7, as in MAME. Illegal opcodes that MAME treats as no-ops stop the
  emulation with an error here.

**The 6522.** Compared with the data sheet and `6522via.cpp`: the register map, the T1 latch and the free-running period (latch + 2: figure 2-4 and
MAME), T2 as a one-shot that keeps counting down from $FFFF, which accesses clear which flags, IER bit 7, the PB7 output replacing bit 7 of port B,
the reads of the ports (an output pin reads its register, an input pin its level), and the shift register under the system clock (mode 110): most
significant bit first, two cycles per bit (figure 2-11 and MAME: it was a guess), the byte rotating, CB2 staying at the last bit. Differences:
- the first period of a one-shot timer is N + 1 cycles here, N + 1.5 in the data sheet (figure 2-3) and N + 2 in MAME: half a cycle either way,
  which this model cannot express, so the ramp of a vector may be about a cycle short;
- the shift register's flag rises on the last bit here, one cycle later in MAME and in figure 2-11;
- PB7 goes low at a load of T1 whatever ACR says, MAME only when bit 7 of ACR is set; a free-running T1 that was never loaded raises its
  flag here and not in MAME. No program of the console depends on either.
- the VIA is read and written as it stood at the start of the instruction, not at the cycle of the access (see below).

**The analog side.** The service manual says that the DAC drives the X axis directly and, through the 4052 multiplexer, four places: the Y hold,
the zero reference, the brightness hold and the sound; that the integrators take the axis voltages through switches closed by RAMP, with the
zero reference on their other input, and are discharged by ZERO. That is the model of `beam.ol`. The select codes (0 to 3 in that order), the
demultiplexer enabled by PB0 low, the speed as the axis value minus the zero reference, the brightness being the positive part of its hold, CA2
low sending the beam back to the centre and CB2 blanking are those of vecx, which uses the same arithmetic (its Y axis points down, ours up). The comparator of the
joysticks (PB5 high when the axis is above the DAC, channels 0 and 1 for the first joystick) is vecx's too. Not confirmed: the screen size, 33000 x 41000
units (vecx's own constants, which are themselves a calibration, not a measure), and the exact gain and polarity of the analog circuits.

**The controls.** The buttons and the bus lines of the sound chip are checked against the schematic (see the sound chip below).

**The memory map.** Cartridge at 0000-7FFF, 1 KB of RAM at C800-CFFF seen twice, the 6522 at D000, the system ROM at E000-FFFF and 0xFF where
nothing answers are vecx's map. Difference: vecx also puts RAM (and, for a write, the VIA too) at D800-DFFF, where this emulation puts only the VIA.
No program of the console uses that range.

**The sound chip**, an AY-3-8912. Checked against the General Instrument data manual (the PDF, text and figures): a tone is the clock over 16
times its period and the noise the same with its 5-bit period, the minimum period being 1; the envelope is the clock over 256 times its
period for a whole cycle of 16 steps (figures 7 and 8), the ten shapes of figure 7, the extreme repeated when a ramp reverses, the counter
coming back to its initial value when hold and alternate are both set; the mixer active low, bit 4 of an amplitude register choosing the
envelope, bit 6 of register 7 the direction of port A, every register at 0 after a reset; the 16 volume levels in steps of 3 dB (figure 9). Also
checked: against MAME's source (the noise register's input, bit 0 XOR bit 3 of 17 bits, from 1 at reset, "verified on AY-3-8910 and YM2149
chips"; a tone period of 0 acting as 1; the chip ticking at the clock over 8 with an envelope step of twice its period, that is 16
times); against the schematic of the logic board in the Vectrex service manual (the chip's CLK on the processor's E clock, that is
1.5 MHz from the 6 MHz crystal over 4; BC1 and BDIR on PB3 and PB4 of the 6522; its eight I/O pins IO0-IO7 wired to the controllers'
switches SW0-SW7, so register 14 carries the buttons); and against the vecx emulator (the bus table, the buttons active low in bits 0-3). Not
confirmed by any source read: the phase the counters start in, and the real converter's measured levels (the manual gives the nominal ones).

What does give some confidence is the real system ROM: it runs 8 million instructions without an illegal opcode, programs the VIA the way
the model assumes (ACR 0x98: PB7 driven by T1 and a shift register shifting out under the system clock; PCR 0xCC), waits for T2 in its
frame loop, and ends up in the Mine Storm code at E016. That shows the pieces fit together, not that every flag or cycle is exact. With the beam, the system ROM draws its power-up screen
(the two dashed frames, the VECTREX logo, "GCE ENTERTAINING NEW IDEAS") with the right shapes and proportions: a wrong sign, axis or
blanking level would have made it unreadable. That is a check by eye, not a measurement. Likewise the controls: the cartridge's
own source (Vexpawn) uses the system ROM's joystick and button routines, and in the emulator a press of button 4 takes its intro
screen to the board with its six pawns.

`bus_test.ol`, `cpu_test.ol`, `../lib/via6522_test.ol`, `beam_test.ol`, `controls_test.ol`, `../lib/psg_test.ol`, `touchpad_test.ol` and `machine_test.ol` check that the code does what those beliefs say. They cannot tell a wrong belief: an error of
understanding sits in the code and in the test alike.

**The VIA is brought up to date when an event is due or when a register is touched**, and an access sees the chip as it stood at the start
of the instruction that makes it, not at the end where the real access happens. That is a few cycles of error, which shows as a slightly
wrong length of a vector drawn right after a velocity change. Within an instruction the beam does stop at each change of a pin
(a timer underflow, a shifted bit), so a ramp lasts exactly as long as T1 says. While writing `cpu_test.ol`, ten expectations written by hand disagreed
with the code; nine were mistakes of the test, one was a real bug of the code (a stale cycle count). A later review found another of the
same kind (BSR taking the cycles of an earlier indexed instruction), which no hand-derived test had looked for.

**The sound is an emulated chip, not a recording.** The sources are the General Instrument data manual (a reprint, cdn.hackaday.io/files/1689687229126912/AY-3-8910-manual.pdf), the Vectrex service manual (gtoal.com/vectrex/repair/Vectrex-Service_Manual.pdf), MAME's `ay8910.cpp` and the vecx emulator, all on GitHub or the sites named. `../lib/psg.ol` runs the chip in output samples of 32 console cycles (46,875 a second), each the
mean of four chip ticks, and `psgTake` applies the speaker's coupling capacitor. What the real system ROM and Vexpawn write to it is
plausible: at power-up the ROM sets the three tones to periods 120, 160 and 239, that is 781, 586 and 392 Hz, which are G5, D5 and G4, a
chord, and the game's music mixes tones with the noise. Measured in the browser (an analyser on the page's output) the stream is there, with
the level the chip gives, and the engine's queue ran dry zero times in the test of the stream (a 440 Hz tone, two seconds). Whether it SOUNDS
like a Vectrex is a question for an ear that knows one: the volume curve is the nominal one of the manual, not the measure of a real converter, the phase the counters start in is an assumption, and
the path from the chip to the speaker is only partly modelled: the 220 uF into 8 ohms that cuts below about 90 Hz is (the service manual's power
board schematic), the volume control, the amplifier's response and the speaker are not.
`../lib/psg_test.ol` checks the optimised loop against a plain model written tick by tick
(random registers, rewritten mid-run), the noise against the 17 bits moved one by one, the ten envelope shapes against the figure of the
manual, and the volume levels against its formula.

What would settle it now: a real console, to measure the analog side and the sound, and a published test suite of the 6809 (vecx is
itself not a reference: the comparison above found four faults of its own).

## Speed

Measured on the first 6 million cycles of the system ROM and Vexpawn: **about 5 million cycles a second natively** and **2 million in
the browser (Chromium, WebAssembly)**, against the 1.5 million a real Vectrex runs at: the browser keeps up with the console, with a margin
of about a third. The program caps the work of a frame (`MAX_CYCLES_PER_FRAME`), so a slower machine plays in slow motion instead of freezing.

What was done, each time checked to leave the result unchanged: the VIA is brought up to date only when an event is due or a register is
touched (it was moved forward after every instruction), and the end of a byte in the shift register is an event, not each of its bits;
the beam is told of the elapsed cycles only when a pin it sees changes, and a shifted byte reaches it in one piece; hot code
(the opcodes that make most of a run in `execute`, `beamRun`, the slow loop of `viaAdvance`, the fetch of a byte) is written out instead of calling small functions;
and **waiting loops are skipped**. A loop of a few bytes that polls the VIA for a flag (not for a counter, whose value moves with every cycle), or that only counts a register down, does the same
thing on each trip: once a trip is seen to leave registers and memory as they were (or, for a countdown, to only decrement the register),
the clock is moved over the remaining trips up to the next VIA event or the end of the run. The cycles are counted as the loop would have
counted them. Checks: the 450 000 port writes of the first 23 million cycles, with their times, every line the beam draws over 24 million
cycles, and the state after one instruction of every opcode (three pages, tens of thousands of random states) come out identical to
the version without any of this; `cpu_test.ol` also runs small programs both ways, and the opcodes written out in `execute` against the
general path.

The processor's own loop (`cpuFast`, in `cpu.ol`) keeps the registers, the clock and its tables in local variables and does the common
instructions itself from a decoded table, handing the others and every interrupt to `execute`. In the same process it is 1.15 times faster than
the general loop, natively and in Chromium (2.4 to 2.8 million cycles a second there, on the container used for these measurements). That is less than for the Oric, because the
time of a run is mostly not the processor's: of a run of the system ROM and Vexpawn, roughly a quarter goes to the writes to the VIA's registers
(each one brings the chip up to date, tells the beam and the controls), a fifth to the events that bring it up to date, and a tenth to recognising waiting loops.
`cpu_test.ol` runs every opcode the loop does, from random states, through it and through `execute` and compares everything;
`machine_test.ol` runs a whole session both ways.

## Choices the processor makes where the hardware is not defined

- An illegal opcode, an illegal indexed post-byte, or EXG/TFR between an 8-bit and a 16-bit register stops with an error naming
  the address, instead of guessing.
- NMI is never masked (the real chip ignores it until the stack pointer is first loaded).

## Running the tests

    ./build/ollin docs/samples/vectrex/bus_test.ol
    ./build/ollin docs/samples/vectrex/cpu_test.ol
    ./build/ollin docs/samples/lib/via6522_test.ol
    ./build/ollin docs/samples/lib/psg_test.ol
    ./build/ollin docs/samples/vectrex/beam_test.ol
    ./build/ollin docs/samples/vectrex/controls_test.ol
    ./build/ollin docs/samples/vectrex/touchpad_test.ol
    ./build/ollin docs/samples/vectrex/machine_test.ol
    ./build/ollin docs/samples/vectrex/cartridges_test.ol

## The cartridges of `games/`

Five commercial cartridges, other people's programs kept here to try the emulator on real software; nothing here says that they may be redistributed (the rights are those of GCE, Milton Bradley and the
authors of each). Each is a dump of the cartridge's ROM, 4 or 8 KB, which begins with the copyright line `g GCE` that the system ROM reads (`cartridges_test.ol` checks it). They were started from the menu and
looked at in the browser, each on its first screen with the game drawn and moving; **none was played through**.

| File | Game | Origin | SHA-1 | Bytes |
|---|---|---|---|---|
| `berzerk.bin` | Berzerk (1982) | archive.org item `vectrex-berzerk`, `Berzerk-1982.vec` | `e4badd494ed548721328ef869d33ad70e3e522c9` | 4,096 |
| `scramble.bin` | Scramble (1982) | `GeneralComputerVectrex-GoodVect-1.06.rar` (item `vectrex-goodvect-archive-1.06`), `Scramble (1982).7z` | `38e38b5c60466146d4648f8929b5ce3a08dcbe0d` | 4,096 |
| `startrek.bin` | Star Trek: The Motion Picture (1982) | archive.org item `vectrex-startrek`, `StarTrek-TheMotionPicture-1982.vec` | `3a2ee61316fb316d9e9efdf5ee405e813475b466` | 4,096 |
| `webwars.bin` | Web Wars (1983) | the same GoodVect rar, `Web Warp (1983).7z` (which holds Web Warp and Web Wars), `Web Wars (1983).vec` | `08e2df9f7769c16a4d730adf8d659f8ea4be7f9d` | 8,192 |
| `narzod.bin` | Fortress of Narzod (1982) | item `vectrex-fortressofnarzon`, `FortressofNarzod-1982.vec` | `286e061331289b031de33725a4966c379c1df47f` | 8,192 |

Berzerk, Scramble and Fortress of Narzod were taken from the single-game items and the GoodVect set both, and the checksums agree. The ".vec" files are the plain bytes of the ROM under another extension,
renamed `.bin`; the variants marked `[b1]`, `[o1]` or "prototype" of the same sets were not used. Mine Storm, the built-in game, is the system ROM's own and needs no cartridge.
