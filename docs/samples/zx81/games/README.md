# Games for the ZX81 emulator

These tapes are other people's programs, kept here at the owner's request to try the emulator on real software, as for the ROM (see ../README.md).
Nothing in this repository says that they may be redistributed.

**`monstermaze.p` is 3D Monster Maze**, written by Malcolm Evans for J.K. Greye Software (1981): you are in a maze with a Tyrannosaurus Rex. It came from
www.zx81.nl/dload/software/m/MONSTERM.ZIP, unpacked as it was (the file there is `MONSTERM.P`, renamed); SHA-1 `f1815764327b732cccc0a2405682d22c686a0303`, 10,612 bytes. The tape holds
36 bytes after the end that its own system variables announce, which the ROM never reads. It was not saved to run by itself, so the menu types RUN after
the LOAD (the fourth element of its line in `../programs.ol`). The program was loaded and run in the emulator (`zx81_test.ol` checks its first screen), and a
touch of a key brings the title picture; no game was played through.

**ZX Chess** (www.zx81.nl/dload/software/z/ZXCHESS.ZIP) was tried and is not here: the program loads and runs, then the processor stops for good in a `HALT`
at the top of the memory (7FFC) with a blank picture, waiting for something the machine does not give it. Not looked into further.
