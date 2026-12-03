# Games for the Oric emulator

These tapes are other people's programs, kept here at the owner's request to try the emulator on real software, as for the ROM (see ../README.md).
Nothing in this repository says that they may be redistributed.

**`aigle_dor.tap` is L'Aigle d'Or**, the adventure game of Loriciels (1984, by Louis Marie Rocques). It is a copy of the file `Aigle D'or, Le (1984)(Loriciels).tap` that the owner added to the repository (renamed); SHA-1
`e8b5d417d482809a5145e1d160d01064721fe4e7`, 54,630 bytes: two BASIC files, `AIGLEDOR.1` (with the auto-run flag, it loads and runs the second) and
`AIGLEDOR.2`. The game is a commercial product, and nothing here says that it may be redistributed: the page of the oric.org archive that lists it
states no licence, and where the owner got the file was not checked. It runs through the ROM's own routines like our tapes: the title screen and the
page of commands come up (`oric_test.ol`). It was also played, a frame at a time and with the screen written out as an image
(not in `oric_test.ol`): the name asked, the menu, the first room drawn in colour and the character walking in every direction (the arrow keys turn and
move him), the main door opening, the inventory on the status lines, the strength going down, the way back to the menu. The game programs a tone and an
envelope on the sound chip (registers 0, 1, 7, 8, 11 and 12); the sound was not listened to, and nothing was tried beyond the entrance hall.
