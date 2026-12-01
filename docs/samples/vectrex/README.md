# Vectrex (work in progress)

A Vectrex console written entirely in Ollin. So far: the memory bus (`bus.ol`) and the Motorola 6809 (`cpu.ol`).
The 6522 VIA, the beam and the screen, the inputs and the sound come later.

## The system ROM

`bios.bin` is the console's 8 KB system ROM (it holds Mine Storm), kept in the repository at the owner's request. It was taken
from `rom.dat` in the vecx emulator's repository (github.com/jhawthorn/vecx); SHA-1 `65d07426b520ddd3115d40f255511e0fd2e20ae7`.
It is not our work: the Vectrex belongs to its rights holders. RetroPie reports that Smith Engineering allowed the free,
non-commercial distribution of the original Vectrex ROMs in 1992; this was not checked at the source, and it covers neither
commercial use nor third-party games. Put a cartridge as `game.bin` beside it to run a game.

## What is verified, and what is not

**Nothing here has been checked against an independent source.** When this was written no document and no reference emulator
could be read, so the following come from the author's knowledge of the machine:

- the 6809 opcode map, the flag rules and the cycle counts (the indexed adders, the pushes, the interrupt entries);
- the Vectrex memory map: cartridge at 0000-7FFF, 1 KB of RAM at C800-CFFF seen twice, the 6522 at D000-DFFF, the system ROM
  at E000-FFFF, and the 0xFF a read gives where nothing answers.

`bus_test.ol` and `cpu_test.ol` check that the code does what those beliefs say. They cannot tell a wrong belief: an error of
understanding sits in the code and in the test alike. While writing `cpu_test.ol`, ten expectations written by hand disagreed
with the code; nine were mistakes of the test, one was a real bug of the code (a stale cycle count).

What would settle it: running the processor against a trusted reference (a published test suite of the 6809, or a reference
emulator), and a real system ROM that reaches its title screen.

## Choices the processor makes where the hardware is not defined

- An illegal opcode, an illegal indexed post-byte, or EXG/TFR between an 8-bit and a 16-bit register stops with an error naming
  the address, instead of guessing.
- NMI is never masked (the real chip ignores it until the stack pointer is first loaded).
- CWAI, once an interrupt arrives, takes 4 cycles in this emulation: that figure is a guess.

## Running the tests

    ./build/ollin docs/samples/vectrex/bus_test.ol
    ./build/ollin docs/samples/vectrex/cpu_test.ol
