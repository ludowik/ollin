# Games for the Oric emulator

**`aigle_dor.tap` is L'Aigle d'Or**, the adventure game of Loriciels (1984): two BASIC files, `AIGLEDOR.1` (with the auto-run flag, it loads and runs the second) and
`AIGLEDOR.2`. It runs through the ROM's own routines like our tapes: the title screen and the
page of commands come up (`oric_test.ol`). It was also played, a frame at a time and with the screen written out as an image
(not in `oric_test.ol`): the name asked, the menu, the first room drawn in colour and the character walking in every direction (the arrow keys turn and
move him), the main door opening, the inventory on the status lines, the strength going down, the way back to the menu. The game programs a tone and an
envelope on the sound chip (registers 0, 1, 7, 8, 11 and 12); the sound was not listened to, and nothing was tried beyond the entrance hall.

## The games added later

`3d_fongus.tap` (3D Fongus), `diamant_ile_maudite.tap` (Le Diamant de l'Ile Maudite) and `manic_miner.tap` (Manic Miner) load through the ROM's own routines and
come up to their first screen (`oric_test.ol` checks it); **none was played**.

- A .tap file is the files one after the other, so the three tapes of the Diamant, put end to end, make one. Its first file is a short routine of machine code, not BASIC, which is why `oric_test.ol` treats it apart. The game says
  "Press ESC to play, unless you have saved a game on tape in the second part" (in French) and goes on to ask for a saved game if no key comes: **press ESC when that line is on the screen.**
- Manic Miner: the version of the Oric site (Software Projects, adapted for the Telestrat) is not in the TOSEC set and its page asks for a login to download, so it was not taken; the conversion here
  waits for "any key" at its title.

## The best of the ranking of oric.org

Six more, taken from the top of the ranking the players of oric.org make (www.oric.org, "top games overall"), among those that exist on tape and that their authors give away. Each
was started and played for a few seconds in the emulator (`oric_test.ol` starts them all); **none was played through**.

| Game | Rank | How to begin |
|---|---|---|
| Attack of the PETSCII Robots | 9 | Space starts. The arrows move; W, A, S and D fire; Z searches, M moves an object, `[` and `]` change item and weapon |
| Impossible Mission | 13 | Space starts, in the lift: up and down move it, left and right leave it. Space jumps; in the lift it opens the pocket computer |
| Rush Hour 4K | 24 | B, A or E chooses the difficulty, I shows the instructions |
| Oricium | 28 | A key at "plug vsync cable", then Q; space skips the story; P plays, B is the beginner's game |
| Stormlord | 37 | Space starts and fires, the arrows move and jump |
| Boulder Dash | 147 | Space chooses the version, then the cave. The arrows move; space with an arrow digs without moving |

- `petscii_robots.tap` and `boulder_dash.tap` hold several files one after the other, which the game asks for by name when it needs them (`tapeFind`, `../tape.ol`). For the
  robots, the 19 tapes of the download were put end to end: `PETROBOTS`, `TITLE`, `FONTS`, `TILESET`, `MUSIC1`, `MUSIC2` and `LEVELA` to `LEVELM`. `ORICMON`, a tool, was left out.

## The games on disk

Five more of the same ranking, which need the Microdisc drive. Each was started, played for a few seconds and taken through a snapshot in the emulator; **none was played through**. Two of them
were saved from, switched off, and found again as they were: 1337 and Athanor 2.

| Game | Rank | How to begin |
|---|---|---|
| Athanor (in French) | 4 | Space passes the titles. Commands are typed: `NORD`, `AIDE`… |
| Blake's 7 | 8 | ESC skips the story, then the explanations. The arrows move the pointer, space clicks; on an object, 1 to 9 are the actions. Later, ESC opens the options |
| Space 1999 (in French) | 14 | ESC skips the story, then ESC again plays, CTRL goes on with the saved game. M and B walk, Z and X turn, CTRL acts, ESC puts down, `-` and `=` choose the object, T changes character |
| 1337 | 22 | ESC skips the introduction, N refuses the tutorial, 1 launches. S and X climb and dive, N and M roll, A fires, T arms a missile. Docked, 0 is the page of the saves: S goes down to a slot, return takes it, then S saves |
| Athanor 2 (in French) | – | Space passes the titles. Commands are typed: `NORD`, `SAVE`, `LOAD`… |
