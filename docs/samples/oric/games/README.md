# Games for the Oric emulator

**`aigle_dor.tap` is L'Aigle d'Or**, the adventure game of Loriciels (1984): two BASIC files, `AIGLEDOR.1` (with the auto-run flag, it loads and runs the second) and
`AIGLEDOR.2`. It runs through the ROM's own routines like our tapes: the title screen and the
page of commands come up (`oric_test.ol`). It was also played, a frame at a time and with the screen written out as an image
(not in `oric_test.ol`): the name asked, the menu, the first room drawn in colour and the character walking in every direction (the arrow keys turn and
move him), the main door opening, the inventory on the status lines, the strength going down, the way back to the menu. The game programs a tone and an
envelope on the sound chip (registers 0, 1, 7, 8, 11 and 12); the sound was not listened to, and nothing was tried beyond the entrance hall.

## The games added later

They load through the ROM's own routines and come up to their first screen (`oric_test.ol` checks it); **none was played**.

| File | Game |
|---|---|
| `3d_fongus.tap` | 3D Fongus |
| `diamant_ile_maudite.tap` | Le Diamant de l'Ile Maudite, its three tapes put end to end |
| `manic_miner.tap` | Manic Miner |

- A .tap file is the files one after the other, so the three parts of the Diamant make one tape. Its first file is a short routine of machine code, not BASIC, which is why `oric_test.ol` treats it apart. The game says
  "Press ESC to play, unless you have saved a game on tape in the second part" (in French) and goes on to ask for a saved game if no key comes: **press ESC when that line is on the screen.** The
  alternate dump of the second part (marked `[a]`) was not used.
- 3D Fongus has a second dump marked `[a]` (same size), not used; there is also a disk version, which this emulator cannot read (it has no disk).
- Manic Miner: the version of the Oric site (Software Projects, adapted for the Telestrat) is not in the TOSEC set and its page asks for a login to download, so it was not taken; the conversion here
  waits for "any key" at its title.
