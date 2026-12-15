# The cartridges of the Game Boy emulator

These are other people's programs, kept here at the owner's request to try the emulator on real software, as for the ROMs of the other emulators. Nothing in this repository says that they may be redistributed.

The 115 files are a choice from the cartridges of the No-Intro set `ef_Nintendo_Gameboy_No-Intro_2024-04-23` ("Nintendo - Game Boy (No-Intro 2024-04-23)") of archive.org, which has some 2,200 files and a quarter of a gigabyte: the
repository keeps well-known titles of the console, one dump of each, unpacked as it was. The choice is the list `WANTED` of `../../../tools/fetch_gameboy.py`; for each title the script takes the retail dump (no prototype,
beta, sample, demo, unlicensed or compilation release) of the first region in the order World, USA and Europe, USA, Europe, and of the latest revision. The name of a file is the No-Intro name made of lower-case letters, digits and
dashes (the web app finds the files a program writes out by a pattern that stops at a space or a quote): `tetris-world-rev-1.gb`.

`../../../tools/fetch_gameboy.py` is the record of where they came from and how they were checked: it downloads each zip, refuses one whose SHA-1 is not the one archive.org lists for it or that does not hold exactly one file of
at most 2 MB, leaves out a cartridge whose header checksum is wrong, whose circuit the emulator does not have (`../../lib/gbcart.ol`) or that is made for the Game Boy Color alone, and writes the files and `../library.ol`, the list
the menu shows. The files are only read as bytes and never run.

Nothing here has been checked beyond the test ROMs of `../testroms/` (see `../README.md`): **a game was started from the menu only where `../README.md` says so**.
