# The cartridges of the ColecoVision emulator

The 200 files are the cartridges of a No-Intro set, one `.col` file for each zip, unpacked as it was. The name of a
file is the No-Intro name made of lower-case letters, digits and dashes (the web app finds the files a program writes out by a pattern that stops at a space or a quote), which keeps the region and the state of the dump:
`zaxxon-usa-europe.col`, `zaxxon-taiwan-en-unl.col` (an unlicensed Taiwanese version), `dig-dug-usa-proto.col` (a prototype), `donkey-kong-usa-europe-v1-1.col` (a revision).

`../../../tools/fetch_colecovision.py` downloads each zip, refuses one that arrives damaged or does not hold exactly one file of at most 64 KB, and writes the files and `../library.ol`, the list the menu shows. The files are only read as bytes and never run.

The set holds retail cartridges, prototypes and betas, demos and promotional programs, unlicensed releases and three test cartridges. The menu groups them: **Games** (148), **Prototypes and betas** (38), **Demos and programs** (7),
**Unlicensed** (4) and **Tests** (3). A cartridge is 2 to 32 KB; the console's window for it is 32 KB at 8000, and what a cartridge does not fill reads as 0xFF.

**Zaxxon** (`zaxxon-usa-europe.col`) is the game the emulator was made for: Sega's isometric shooter of 1982 in Coleco's version. It was started from the menu and
played for a few seconds. **No other cartridge was started** (the emulator is not checked against them): some use parts of the console that are not modelled (README.md of the emulator).
