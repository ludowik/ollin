# Vectrex (work in progress)

A Vectrex console written entirely in Ollin. So far: the memory bus (`bus.ol`), the Motorola 6809 (`cpu.ol`), the 6522 VIA
(`via.ol`), the beam that draws the vectors (`beam.ol`), the controls (`controls.ol`: joysticks, buttons, the bus the sound chip hangs on), the sound chip itself (`psg.ol`) and `machine.ol`, which resets them together and wires the VIA's two hooks to the beam and the controls. `vectrex.ol` shows the screen and reads the keyboard (the arrows are
joystick 1, A S D F its four buttons) and the touch screen (`touchpad.ol`: an analogue stick on the left half, four buttons at the
bottom right; they appear at the first touch, and a keyboard axis wins over the stick). The chip's samples go to the engine's `sound.stream`; there is no cartridge selection yet (`game.bin` is the cartridge).

## The system ROM

`bios.bin` is the console's 8 KB system ROM (it holds Mine Storm), kept in the repository at the owner's request. It was taken
from `rom.dat` in the vecx emulator's repository (github.com/jhawthorn/vecx); SHA-1 `65d07426b520ddd3115d40f255511e0fd2e20ae7`.
It is not our work: the Vectrex belongs to its rights holders. RetroPie reports that Smith Engineering allowed the free,
non-commercial distribution of the original Vectrex ROMs in 1992; this was not checked at the source, and it covers neither
commercial use nor third-party games.

## The cartridge

`game.bin` is **Vexpawn**, a game of Hexpawn (pawns on a 3x3 board, the Vectrex learns from its games) by Kokovec, taken as
`Binary/Vexpawn.bin` from github.com/Kokovec/Vexpawn at commit `ea0e40a5b37ea98bea533361d7ce01ccac7bc2c3`; SHA-1 `7287b93dd150bb15ab4cb8536ee4d0262a6bce67`. It is released under the GNU GPL
version 3, whose text is in `LICENSE-vexpawn`; the sources are in that repository. Any other cartridge of up to 32 KB can replace it.

## What is verified, and what is not

**Nothing here has been checked against an independent source.** When this was written no document and no reference emulator
could be read, so the following come from the author's knowledge of the machine:

- the 6809 opcode map, the flag rules and the cycle counts (the indexed adders, the pushes, the interrupt entries);
- the 6522: register behaviour, the timers' periods (T1 free-running: latch + 2), the shift register (one bit per 2 cycles
  is a guess), the interrupt flags;
- the analog side: port A as the DAC, the mux selects, the ramp on PB7, CA2 as zero, CB2 as blank, one unit of position per cycle per
  unit of velocity, and the screen size (about 33000 x 41000 of those units: a guess);
- the controls: the comparator on PB5, the joystick channels, the buttons as register 14 of the sound chip (active low), and the bus
  lines PB3 (BC1) and PB4 (BDIR) (read from the system ROM's own code, which reads the buttons with PB3 alone);
- the sound chip, an AY-3-8912. Checked against the General Instrument data manual (the PDF, text and figures): a tone is the clock over 16
  times its period and the noise the same with its 5-bit period, the minimum period being 1; the envelope is the clock over 256 times its
  period for a whole cycle of 16 steps (figures 7 and 8), the ten shapes of figure 7, the extreme repeated when a ramp reverses, the counter
  coming back to its initial value when hold and alternate are both set; the mixer active low, bit 4 of an amplitude register choosing the
  envelope, bit 6 of register 7 the direction of port A, every register at 0 after a reset; the 16 volume levels in steps of 3 dB (figure 9). Also
  checked: against MAME's source (the noise register's input, bit 0 XOR bit 3 of 17 bits, from 1 at reset, "verified on AY-3-8910 and YM2149
  chips"; a tone period of 0 acting as 1; the chip ticking at the clock over 8 with an envelope step of twice its period, that is 16
  times); against the schematic of the logic board in the Vectrex service manual (the chip's CLK on the processor's E clock, that is
  1.5 MHz from the 6 MHz crystal over 4; BC1 and BDIR on PB3 and PB4 of the 6522; its eight I/O pins IO0-IO7 wired to the controllers'
  switches SW0-SW7, so register 14 carries the buttons); and against the vecx emulator (the bus table, the buttons active low in bits 0-3). Not
  confirmed by any source read: the phase the counters start in, and the real converter's measured levels (the manual gives the nominal ones);
- the Vectrex memory map: cartridge at 0000-7FFF, 1 KB of RAM at C800-CFFF seen twice, the 6522 at D000-DFFF, the system ROM
  at E000-FFFF, and the 0xFF a read gives where nothing answers.

What does give some confidence is the real system ROM: it runs 8 million instructions without an illegal opcode, programs the VIA the way
the model assumes (ACR 0x98: PB7 driven by T1 and a shift register shifting out under the system clock; PCR 0xCC), waits for T2 in its
frame loop, and ends up in the Mine Storm code at E016. That shows the pieces fit together, not that every flag or cycle is exact. With the beam, the system ROM draws its power-up screen
(the two dashed frames, the VECTREX logo, "GCE ENTERTAINING NEW IDEAS") with the right shapes and proportions: a wrong sign, axis or
blanking level would have made it unreadable. That is a check by eye, not a measurement. Likewise the controls: the cartridge's
own source (Vexpawn) uses the system ROM's joystick and button routines, and in the emulator a press of button 4 takes its intro
screen to the board with its six pawns.

`bus_test.ol`, `cpu_test.ol`, `via_test.ol`, `beam_test.ol`, `controls_test.ol`, `psg_test.ol`, `touchpad_test.ol` and `machine_test.ol` check that the code does what those beliefs say. They cannot tell a wrong belief: an error of
understanding sits in the code and in the test alike.

**The VIA is brought up to date when an event is due or when a register is touched**, and an access sees the chip as it stood at the start
of the instruction that makes it, not at the end where the real access happens. That is a few cycles of error, which shows as a slightly
wrong length of a vector drawn right after a velocity change. Within an instruction the beam does stop at each change of a pin
(a timer underflow, a shifted bit), so a ramp lasts exactly as long as T1 says. While writing `cpu_test.ol`, ten expectations written by hand disagreed
with the code; nine were mistakes of the test, one was a real bug of the code (a stale cycle count). A later review found another of the
same kind (BSR taking the cycles of an earlier indexed instruction), which no hand-derived test had looked for.

**The sound is an emulated chip, not a recording.** The sources are the General Instrument data manual (a reprint, cdn.hackaday.io/files/1689687229126912/AY-3-8910-manual.pdf), the Vectrex service manual (gtoal.com/vectrex/repair/Vectrex-Service_Manual.pdf), MAME's `ay8910.cpp` and the vecx emulator, all on GitHub or the sites named. `psg.ol` runs the chip in output samples of 32 console cycles (46,875 a second), each the
mean of four chip ticks, and `psgTake` applies the speaker's coupling capacitor. What the real system ROM and Vexpawn write to it is
plausible: at power-up the ROM sets the three tones to periods 120, 160 and 239, that is 781, 586 and 392 Hz, which are G5, D5 and G4, a
chord, and the game's music mixes tones with the noise. Measured in the browser (an analyser on the page's output) the stream is there, with
the level the chip gives, and the engine's queue ran dry zero times in the test of the stream (a 440 Hz tone, two seconds). Whether it SOUNDS
like a Vectrex is a question for an ear that knows one: the volume curve is the nominal one of the manual, not the measure of a real converter, the phase the counters start in is an assumption, and
the path from the chip to the speaker is only partly modelled: the 220 uF into 8 ohms that cuts below about 90 Hz is (the service manual's power
board schematic), the volume control, the amplifier's response and the speaker are not.
`psg_test.ol` checks the optimised loop against a plain model written tick by tick
(random registers, rewritten mid-run), the noise against the 17 bits moved one by one, the ten envelope shapes against the figure of the
manual, and the volume levels against its formula.

What would settle it: running the processor against a trusted reference (a published test suite of the 6809, or a reference
emulator), and a real system ROM that reaches its title screen.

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

## Choices the processor makes where the hardware is not defined

- An illegal opcode, an illegal indexed post-byte, or EXG/TFR between an 8-bit and a 16-bit register stops with an error naming
  the address, instead of guessing.
- NMI is never masked (the real chip ignores it until the stack pointer is first loaded).
- CWAI, once an interrupt arrives, takes 4 cycles in this emulation: that figure is a guess.

## Running the tests

    ./build/ollin docs/samples/vectrex/bus_test.ol
    ./build/ollin docs/samples/vectrex/cpu_test.ol
    ./build/ollin docs/samples/vectrex/via_test.ol
    ./build/ollin docs/samples/vectrex/beam_test.ol
    ./build/ollin docs/samples/vectrex/controls_test.ol
    ./build/ollin docs/samples/vectrex/touchpad_test.ol
    ./build/ollin docs/samples/vectrex/machine_test.ol
