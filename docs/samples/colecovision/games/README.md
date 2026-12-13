# The cartridges of the ColecoVision emulator

These are other people's programs, kept here at the owner's request to try the emulator on real software, as for the ROMs of the other emulators. Nothing in this repository says that they may be redistributed.

All 200 files are the cartridges of the No-Intro set `ef_coleco_no-intro_2024-03-17` ("Coleco - ColecoVision (No-Intro 2024-03-17)") of archive.org, one `.col` file for each zip of the set, unpacked as it was. The name of a
file is the No-Intro name made of lower-case letters, digits and dashes (the web app finds the files a program writes out by a pattern that stops at a space or a quote), which keeps the region and the state of the dump:
`zaxxon-usa-europe.col`, `zaxxon-taiwan-en-unl.col` (an unlicensed Taiwanese version), `dig-dug-usa-proto.col` (a prototype), `donkey-kong-usa-europe-v1-1.col` (a revision).

`../../../tools/fetch_colecovision.py` is the record of where they came from and how they were checked: it downloads each zip, refuses one whose SHA-1 is not the one archive.org lists for it, one that does not hold exactly one
file of at most 64 KB, and writes the files and `../library.ol`, the list the menu shows. The files are only read as bytes and never run.

The set holds retail cartridges, prototypes and betas, demos and promotional programs, unlicensed releases and three test cartridges. The menu groups them: **Games** (148), **Prototypes and betas** (38), **Demos and programs** (7),
**Unlicensed** (4) and **Tests** (3). A cartridge is 2 to 32 KB; the console's window for it is 32 KB at 8000, and what a cartridge does not fill reads as 0xFF.

**Zaxxon** (`zaxxon-usa-europe.col`, 24,576 bytes, SHA-1 `1733b3407939f5c37e39d5494abfa4137f500707`) is the game the emulator was made for: Sega's isometric shooter of 1982 in Coleco's version. It was started from the menu and
played for a few seconds. **No other cartridge was started** (the emulator is not checked against them): some use parts of the console that are not modelled (README.md of the emulator).

The BIOS, `../bios.rom` (8,192 bytes), comes from the same set (`[BIOS] ColecoVision (USA, Europe)`) and is the ColecoVision's OS 7: MD5 `2c66f5911e5b42b8ebe113403548eee7`, CRC32 `3aa93ef3`, which are the figures the emulators
publish for it.
