# Vectrex (work in progress)

A Vectrex console written entirely in Ollin. So far: the memory bus (`bus.ol`), the Motorola 6809 (`cpu.ol`), the 6522 VIA
(`via.ol`), the beam that draws the vectors (`beam.ol`), the controls (`controls.ol`: joysticks, buttons, a register file standing in
for the sound chip) and `machine.ol`, which resets them together. `vectrex.ol` shows the screen and reads the keyboard (the arrows are
joystick 1, A S D F its four buttons) and the touch screen (`touchpad.ol`: an analogue stick on the left half, four buttons at the
bottom right; they appear at the first touch, and a keyboard axis wins over the stick). The sound comes later; there is no cartridge selection yet (`game.bin` is the cartridge).

## The system ROM

`bios.bin` is the console's 8 KB system ROM (it holds Mine Storm), kept in the repository at the owner's request. It was taken
from `rom.dat` in the vecx emulator's repository (github.com/jhawthorn/vecx); SHA-1 `65d07426b520ddd3115d40f255511e0fd2e20ae7`.
It is not our work: the Vectrex belongs to its rights holders. RetroPie reports that Smith Engineering allowed the free,
non-commercial distribution of the original Vectrex ROMs in 1992; this was not checked at the source, and it covers neither
commercial use nor third-party games. ## The cartridge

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
- the Vectrex memory map: cartridge at 0000-7FFF, 1 KB of RAM at C800-CFFF seen twice, the 6522 at D000-DFFF, the system ROM
  at E000-FFFF, and the 0xFF a read gives where nothing answers.

What does give some confidence is the real system ROM: it runs 8 million instructions without an illegal opcode, programs the VIA the way
the model assumes (ACR 0x98: PB7 driven by T1 and a shift register shifting out under the system clock; PCR 0xCC), waits for T2 in its
frame loop, and ends up in the Mine Storm code at E016. That shows the pieces fit together, not that every flag or cycle is exact. With the beam, the system ROM draws its power-up screen
(the two dashed frames, the VECTREX logo, "GCE ENTERTAINING NEW IDEAS") with the right shapes and proportions: a wrong sign, axis or
blanking level would have made it unreadable. That is a check by eye, not a measurement. Likewise the controls: the cartridge's
own source (Vexpawn) uses the system ROM's joystick and button routines, and in the emulator a press of button 4 takes its intro
screen to the board with its six pawns.

`bus_test.ol`, `cpu_test.ol`, `via_test.ol`, `beam_test.ol` and `controls_test.ol` check that the code does what those beliefs say. They cannot tell a wrong belief: an error of
understanding sits in the code and in the test alike.

**The VIA moves forward after each instruction**, not during it: a register read or written by an instruction sees the chip as it stood at
the start of that instruction, not at the end where the real access happens. That is a few cycles of error, which shows as a slightly
wrong length of a vector drawn right after a velocity change. Within an instruction the beam does stop at each change of a pin
(a timer underflow, a shifted bit), so a ramp lasts exactly as long as T1 says. While writing `cpu_test.ol`, ten expectations written by hand disagreed
with the code; nine were mistakes of the test, one was a real bug of the code (a stale cycle count).

What would settle it: running the processor against a trusted reference (a published test suite of the 6809, or a reference
emulator), and a real system ROM that reaches its title screen.

## Speed

Measured on 6 million cycles of the system ROM and Vexpawn: **1.7 million cycles a second natively** and **0.66 million in the browser
(Chromium, WebAssembly)**, against the 1.5 million a real Vectrex runs at. In the browser the console therefore runs at less than half
speed, which a turn-based game like Vexpawn hides and an action game would not. The program caps the work of a frame
(`MAX_CYCLES_PER_FRAME`), so a slow machine plays in slow motion instead of freezing.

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
