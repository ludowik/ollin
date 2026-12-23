# Games for the ZX Spectrum emulator

**`manicminer.tap` is Manic Miner**: Miner Willy goes through twenty caverns collecting keys, with the air running
out. It holds six blocks, all in the ROM's own format with the right
parity: a BASIC loader (`ManicMiner`, which starts itself at line 10), a block of code `mmm` (256 bytes at 22784) and the game `mm1` (32,768 bytes at 32768), each with its header. That is
what lets the machine's loader read it. The menu types `LOAD ""` at the prompt, the ROM loads the three, and the title comes up with its music; a key (Enter, held for a few frames: the
title looks at the keyboard between its notes) brings the first cavern, Central Cavern. `spectrum_test.ol` checks that. The program was seen running in colour; no game was played through.

## The games added later

Each is a .TAP file made of whole blocks, a BASIC loader first, which the ROM's own LOAD reads to its end (`spectrum_test.ol` checks that, and that no tape error is left on the screen). They were
started from the menu and looked at as far as their first screen (the title, the menu), in the browser; **none was played**.

`jetsetwilly.tap`, `brucelee.tap`, `cauldron.tap` and `lordsofmidnight.tap`.

Jet Set Willy asks, once loaded, for a code from the code sheet that came with the game (its copy protection); that is the game's own, and the emulator does nothing about it.
Bruce Lee's menu is chosen with the letters A, B and C, and Enter begins; The Lords of Midnight and Cauldron come up with their title.

**Games that were asked for and are not here.** Jetpac, Knight Lore and Sabre Wulf (Ultimate Play the Game): the pages of the archive for them hold the pictures and the notes, and no tape (the games were
withdrawn from the archive); the tape was not looked for anywhere else. Elite (Firebird) is there only as a .TZX file, which this emulator does not read, and its loader is not the ROM's.
