# Games for the ZX Spectrum emulator

These tapes are other people's programs, kept here at the owner's request to try the emulator on real software, as for the ROM (see ../README.md).
Nothing in this repository says that they may be redistributed.

**`manicminer.tap` is Manic Miner**, written by Matthew Smith (1983, Bug-Byte, then Software Projects): Miner Willy goes through twenty caverns collecting keys, with the air running
out. It came from worldofspectrum.org/pub/sinclair/games/m/ManicMiner.tap.zip, unpacked as it was (the file there is `MANIC.TAP`, renamed); the zip has SHA-1
`e9e9571938450784bb181136898d44bd42ffe4df`, the tape SHA-1 `84808c20566aa65e9308c3f8910a16bacfa1b982`, 33,168 bytes. It holds six blocks, all in the ROM's own format with the right
parity: a BASIC loader (`ManicMiner`, which starts itself at line 10), a block of code `mmm` (256 bytes at 22784) and the game `mm1` (32,768 bytes at 32768), each with its header. That is
what lets the machine's loader read it. The menu types `LOAD ""` at the prompt, the ROM loads the three, and the title comes up with its music; a key (Enter, held for a few frames: the
title looks at the keyboard between its notes) brings the first cavern, Central Cavern. `spectrum_test.ol` checks that. The program was seen running in colour; no game was played through.
