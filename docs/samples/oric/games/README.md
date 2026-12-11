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

## The games added later

The three come from the TOSEC set for the Oric-1 and Atmos kept on archive.org (item `Tangerine_Oric_1_and_Atmos_TOSEC_2012_04_23`, the file `Tangerine_Oric_1_and_Atmos_TOSEC_2012_04_23.zip`,
27,900,471 bytes, SHA-1 `6a105e737804a9e333549f31ecbae9d6314cdfa5`), from its `[TAP]` folder, each .tap unpacked from its own zip as it is. They load through the ROM's own routines and come up to their first
screen (`oric_test.ol` checks it); **none was played**. Rights: those of their authors and publishers, and nothing here says that they may be redistributed.

| File | Game | TOSEC file | SHA-1 | Bytes |
|---|---|---|---|---|
| `3d_fongus.tap` | 3D Fongus (Loriciels, 1985) | `3D Fongus (1985)(-).tap` | `2ae70d5051613971ebe4146a454a825a36eaf8bb` | 48,016 |
| `diamant_ile_maudite.tap` | Le Diamant de l'Ile Maudite (Loriciels, 1984) | the three tapes `Part 1`, `Part 2` and `Part 3` of `Diamant De L' Ile Maudite, Le (1984)(Loriciels)(fr)`, put end to end in that order | `f79c5b322872b551d1e680a637623d33cb33b50d` | 87,751 |
| `manic_miner.tap` | Manic Miner (a conversion for the Oric by N. Haworth, marked public domain by TOSEC) | `ZZZ-UNK-Manic Miner Conversion by N.Hawaworth (PD).tap` | `1bf5c57ad5c3bc41181e99a548bb9886b68b45cc` | 39,764 |

- The three parts of the Diamant are SHA-1 `a996d3c7b827f4a7a20b3eae96cb363b1dd567ae` (41,598 bytes), `47de0b7252b1eb69aa7a656c907144f9b4ca499c` (38,337) and `a720ffbc378b44ccc6f26c96ba910f7c9f79597a` (7,816);
  a .tap file is the files one after the other, so the three make one tape. Its first file is a short routine of machine code, not BASIC, which is why `oric_test.ol` treats it apart. The game says
  "Press ESC to play, unless you have saved a game on tape in the second part" (in French) and goes on to ask for a saved game if no key comes: **press ESC when that line is on the screen.** The
  alternate dump of the second part (marked `[a]`) was not used.
- 3D Fongus has a second dump marked `[a]` (same size), not used; there is also a disk version, which this emulator cannot read (it has no disk).
- Manic Miner: the version of the Oric site (Software Projects, adapted for the Telestrat) is not in the TOSEC set and its page asks for a login to download, so it was not taken; the conversion here
  waits for "any key" at its title.
