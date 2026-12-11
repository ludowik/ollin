# Games for the ZX Spectrum emulator

These tapes are other people's programs, kept here at the owner's request to try the emulator on real software, as for the ROM (see ../README.md).
Nothing in this repository says that they may be redistributed.

**`manicminer.tap` is Manic Miner**, written by Matthew Smith (1983, Bug-Byte, then Software Projects): Miner Willy goes through twenty caverns collecting keys, with the air running
out. It came from worldofspectrum.org/pub/sinclair/games/m/ManicMiner.tap.zip, unpacked as it was (the file there is `MANIC.TAP`, renamed); the zip has SHA-1
`e9e9571938450784bb181136898d44bd42ffe4df`, the tape SHA-1 `84808c20566aa65e9308c3f8910a16bacfa1b982`, 33,168 bytes. It holds six blocks, all in the ROM's own format with the right
parity: a BASIC loader (`ManicMiner`, which starts itself at line 10), a block of code `mmm` (256 bytes at 22784) and the game `mm1` (32,768 bytes at 32768), each with its header. That is
what lets the machine's loader read it. The menu types `LOAD ""` at the prompt, the ROM loads the three, and the title comes up with its music; a key (Enter, held for a few frames: the
title looks at the keyboard between its notes) brings the first cavern, Central Cavern. `spectrum_test.ol` checks that. The program was seen running in colour; no game was played through.

## The games added later

All four came from the World of Spectrum archive, as `<name>.tap.zip` under `worldofspectrum.org/pub/sinclair/games/` (the file names below are the ones in the zip), unpacked as they were and
renamed. Each is a .TAP file made of whole blocks, a BASIC loader first, which the ROM's own LOAD reads to its end (`spectrum_test.ol` checks that, and that no tape error is left on the screen). They were
started from the menu and looked at as far as their first screen (the title, the menu), in the browser; **none was played**. Rights: those of their publishers, and nothing here says that they may be
redistributed.

| File | Game | Origin | SHA-1 of the tape | Bytes |
|---|---|---|---|---|
| `jetsetwilly.tap` | Jet Set Willy (Software Projects, 1984) | `j/JetSetWilly.tap.zip`, `Jet Set Willy - R.D.Foord Software.tap.TAP` | `5c7ecc80e1794a449c1fe7fe57ecf832ee41187a` | 41,005 |
| `brucelee.tap` | Bruce Lee (Datasoft, 1984) | `b/BruceLee.tap.zip`, `BRUCELEE.TAP` | `111fc6fe5377b5c1ebf8ee5649959e57d356f75a` | 40,897 |
| `cauldron.tap` | Cauldron (Palace Software, 1985) | `c/Cauldron.tap.zip`, `CAULDRO1.TAP` | `629c2ff0cf69506bc4994af0ebc4ee58632eff07` | 48,452 |
| `lordsofmidnight.tap` | The Lords of Midnight (Beyond, 1984) | `l/LordsOfMidnightThe.tap.zip`, `LORDSMID.TAP` | `7deae86bf42e04007552a9602b404ec6f7d47529` | 49,232 |

Jet Set Willy asks, once loaded, for a code from the code sheet that came with the game (its copy protection); that is the game's own, and the emulator does nothing about it.
Bruce Lee's menu is chosen with the letters A, B and C, and Enter begins; The Lords of Midnight and Cauldron come up with their title.

**Games that were asked for and are not here.** Jetpac, Knight Lore and Sabre Wulf (Ultimate Play the Game): the pages of the archive for them hold the pictures and the notes, and no tape (the games were
withdrawn from the archive); the tape was not looked for anywhere else. Elite (Firebird) is there only as a .TZX file, which this emulator does not read, and its loader is not the ROM's.
