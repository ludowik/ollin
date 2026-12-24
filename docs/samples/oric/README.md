# Oric Atmos

An Oric Atmos with 48 KB written entirely in Ollin, running the machine's own BASIC 1.1 ROM (`roms/atmos.rom`, 16 KB). The files:

- `cpu6502.ol`: the MOS 6502, the undocumented opcodes included (they are emulated, not refused; the twelve that halt the processor stop the
  emulation with an error, except the one used by the tape, below), NMOS decimal arithmetic, cycles with page crossings. `execute` does any instruction
  from the globals; `cpuRun` is the loop the machine runs, with the registers in local variables and the common instructions written out (see "Speed").
- `bus.ol`: the memory map (RAM 0000-BFFF, the I/O page at 0300, ROM at C000) and the hook the video uses to know which lines changed.
- `machine.ol`: the 6522 VIA (`../lib/via6522.ol`, shared with the Vectrex), the AY-3-8912 on its port A (`../lib/psg.ol`, shared with the Vectrex), the
  keyboard matrix, the IRQ line.
- `disk.ol`: the Microdisc drive (its WD1793 controller, one drive, the .dsk images) and, in `bus.ol`, the 16 KB of RAM under the ROM that it frees. The machine starts on an image given to
  `powerOn`. The drive's own ROM is not here: what it does at power-on is written in Ollin (`diskBoot`), and a program that calls anything else in it is stopped with a message. Formatting is
  not done. What a program writes on its disk is kept in the browser, only the sectors that changed (`saves.ol`), and put back when the disk is started again; delete, in the menu, forgets it.
- `ula.ol`: the video chip, as a function from the screen memory to runs of colour.
- `keys.ol`: the host's keyboard onto the matrix. A key that makes text comes in as the character typed (which a phone gives too), pressed with the shift the Oric needs for it; the keys without text (arrows, return, escape, backspace) are held as long as the host holds them.
- `tape.ol`, `saves.ol` and `programs.ol`: the .tap files (read and written), the programs saved from the BASIC, and the list of programs.
- `session.ol`: power-on and what goes on from image to image (the boot, the tape's `CLOAD` and `RUN`), without a screen: the tests run it as it is.
- `oric.ol`: the screen, the touch controls, the program menu and the sound output.

## The tapes

A program menu starts the BASIC prompt or one of the tapes, which it lists in groups: the demos (`programs/`, ours), the games (`games/`) and the programs saved from the BASIC. A `.tap` file is the stream of bytes a tape carries (SYNC, a header, the name, the
data), without the pulses. The tape routines of the ROM wait for pulses on the VIA, which this machine does not make; so, as the other emulators do
("turbo tape"), a halting opcode is planted at the start of the two routines (the one that looks for the sync, E735, and the one that reads a
byte, E6C9) and `tape.ol` does what they would have done, from the bytes. The ROM's own `CLOAD""` does the rest: the messages, the name, the
load. Starting a tape types `CLOAD""` once the machine is at its prompt; our three have the auto-run flag, so the ROM runs the program itself.

`programs/colours.tap`, `programs/circles.tap` and `programs/music.tap` are ours. Their BASIC programs were typed into the emulated machine by `tools/oric_tapes.ol` and the
bytes the BASIC made of them were read back from its memory and wrapped in a tape by `tools/gen_oric_tapes.py` (run it from the repository root
after building `build/ollin`; it writes the same three files). The listings:

```
COLOURS                                         CIRCLES                        MUSIC
10 PAPER 0:INK 7:CLS                            10 HIRES                       10 PAPER 0:INK 7:CLS
20 FOR I=1 TO 7                                 20 CURSET 120,100,3            20 PRINT "MUSIC"
30 PRINT CHR$(27);CHR$(64+I);"COLOUR ";I        30 FOR R=4 TO 96 STEP 4        30 FOR N=1 TO 7
40 NEXT I                                       40 CIRCLE R,1                  40 MUSIC 1,4,N,10
                                                50 NEXT R                      50 PLAY 1,0,1,500
                                                                               60 WAIT 40
                                                                               70 NEXT N
                                                                               80 PLAY 0,0,0,0
```

(`INK` alone would not do for the colours: on the Oric it recolours the whole text screen, so each line writes its own attribute with an ESC sequence.)

## Saving a program

`CSAVE"NAME"` works as on the machine, and the program is kept in the browser's storage (the `data` module: a file beside the script when run
natively), with nothing to download. The ROM's routine that sends a byte to the tape is replaced like the two that read (`tape.ol`), so the
bytes of the .tap file are collected as the ROM writes them, until the file's own header says it is complete; `saves.ol` keeps it as hexadecimal
text under the program's name. The program then comes back by:
- `CLOAD"NAME"`, from a running BASIC: the name the ROM asks for is read from its memory and a saved program of that name is read in place of what is in
  the drive;
- the program menu, which lists the five newest saved programs after the fixed ones; one started from there loads by itself, and is run if its header
  does not ask for that (a plain `CSAVE` does not). With the keyboard, delete or backspace on a saved line forgets it. A save of a name already
  kept replaces it, and the oldest of 24 go first. A saved program is also what `CLOAD"NAME"` finds when it is no longer in the menu.

Not done: a way to export a saved program as a .tap file for another emulator, or to import one (the bytes are exactly a .tap file, so it is a matter
of a download and an upload, which this example does not have), a way to forget one by touch, and a `CLOAD` that finds a name on a fixed tape other
than the one in the drive. `CSAVE` of a machine code program (`CSAVE"X",A#...,E#...`) goes through the same routine and the same header, and was not tried.

The tapes of `games/` are not ours: `games/README.md` describes them.

To add a tape of your own, put its `.tap` file in a folder beside the program (`games/` for a program that is not yours; in the browser, a resource of the project) and add a line to the
list of `programs.ol`, with the title of the group it goes under. A tape is read through the ROM's routines, so a tape with a machine code program or a header the ROM does not like behaves as it
would on the machine.

## A snapshot at any moment

F8 keeps the machine as it is (`quickSave`, `session.ol`) and F9 puts it back (`quickLoad`): the program goes on from there, and a message over the picture says which happened. The
snapshot is the state of the processor, of the VIA with the clock, of the sound chip and of the 48 KB of RAM, with the drive and the 16 KB of RAM under the ROM when there is a disk (`machineState`, `machine.ol`), with the images the session has counted, the
text it still has to type and where the tape in the drive was. The ROM is not in it, and neither are the keys. The tape in the drive is the one the program was started with: a program
started from the saved ones keeps its own snapshot, and a CLOAD of another saved program after the snapshot is not looked for again.

The snapshot is also put in the browser's store (the `data` module), one per program, so that a later run of the same program goes back to it with F9. What is read back is only
trusted when it has the shape of a snapshot (every field there, in its range, the RAM of the right size): the store is written by a program and can be edited by anyone, and a state of the
wrong shape would stop the machine. The store belongs to this browser on this device (it does not follow the user to another, and clearing the site's data removes it). On a touch screen the
F8 and F9 buttons do the same. It takes about 150 KB in the store.

`oric_test.ol` checks that a snapshot taken while a BASIC program runs goes on exactly as the first time (the same registers, memory, clock and screen after the same number of images,
and again after a second return), and that what the BASIC held (a variable) is back after F9.


## Speed

The machine is run by `cpuRun` (`cpu6502.ol`) and `machineRun` (`machine.ol`). What costs time in Ollin is a function call, a global variable and every copy of a
value, so the loop keeps the registers, the flags, the arrays and its constants in local variables, does the common instructions itself, and hands the rest
(the undocumented opcodes, the decimal mode, `PHP`, `PLP`, `RTI`, `BRK`, the pointer jump) to `execute`, which does every instruction from the globals. The ROM's
wait for a key (the loop the BASIC prompt spends its time in) is run in bulk up to the next event of the VIA, which leaves the machine exactly as the rounds would have.
Measured on one machine, in the native interpreter, against the same code before (the same program, run alternately): a BASIC loop of arithmetic is 1.7 times faster
(about 11 million cycles a second, eleven times the Atmos's clock), the typing session and the tape loading about 2 to 2.5 times, and the whole benchmark 2.1 times.

Both shortcuts have to leave no trace: `fastPaths` false (which also turns `fastCpu` off) runs every instruction by `execute`, and `oric_test.ol` runs the same session both ways
(boot, typing during the wait, a BASIC program) and compares the cycle, the registers, the memory, the screen and the frame count; `cpu6502_test.ol` runs the 1,952 cases
of the independent set through both, then 6,720 random states (operands at the edges: zero, the sign, equal operands, decimal mode) through both and compares everything.

## What is verified, and what is not

No real Oric was available, so "verified" means compared with a source that could be read.

**The 6502.** `cpu6502_test.ol` runs `cpu6502_cases.bin`: eight single-instruction cases for each of the 244 opcodes that do not halt, taken from the
SingleStepTests project (github.com/SingleStepTests/65x02, the 6502 set, where a reference implementation produced 10,000 cases per opcode).
A case is the registers and memory touched before and after and the number of cycles, with random data, so flags, decimal mode, page crossings
and zero page wrap all turn up. The same core passed 400 cases per opcode (97,600) and Klaus Dormann's functional test
(64 KB, 96 million cycles; not kept here). What it does not check: the dummy reads and writes of the bus, which the cases list cycle by cycle and this
core does not make (a dummy read of a VIA register could clear a flag on a real machine; nothing here was checked for it), the interrupt timing to the cycle, and the halting opcodes. The interrupts, BRK, the reset and the halts have hand-made tests.
Writing the decode table, the cases found a wrong addressing mode for JSR, a wrong cycle table for BRK and the stack operations, and a `0 and`
(zero is false in Ollin) that made SHY write to a wrong address.

**The memory and the ROM.** The ROM boots to the Atmos screen ("ORIC EXTENDED BASIC V1.1", "37631 BYTES FREE", "Ready"): the text of the real ROM comes out
right, which shows the processor, the VIA's timer interrupt, the keyboard scan and the memory fit together. `oric_test.ol` types BASIC into it (a
product, a string with a quote and a comma, a line with a colon, an equal sign and a plus, a semicolon) and reads the results from the screen memory.

**The keyboard.** The matrix (which key is at which row and column, and how the row and the column mask reach PB3) is taken from the source of the
Oricutron emulator (github.com/pete-gordon/oricutron, read, never run). Every character the tests type comes out right through the ROM, shifted ones
included, and the ROM's own CLOAD`""` is typed that way.

**The VIA and the sound chip** are the two of the Vectrex, with their tests and the verification that `../vectrex/README.md` describes. What is Oric's own
is the wiring: CA2 and CB2 as the BC1 and BDIR of the sound chip, and register 14 as the keyboard's column mask. The sound is the emulated chip, sample by sample,
at 46,875 a second; `oric_test.ol` checks that the music tape sets a note on the chip, not how it sounds. The coupling capacitor's cut (20 Hz here) is not
known for the Oric: it was chosen low, only to remove the constant level. CB1 and CA1 (the tape input and the printer) are not modelled.

**The video.** `ula_test.ol` checks the rules written at the head of `ula.ol` (serial attributes, inverse video, the two character sets, double height,
flashing, hires, and which lines are drawn again): they are the rules as the Oric documentation and the source of the Oricutron emulator (read, never run) give them, as understood here;
no line-by-line comparison with another renderer was made, and nothing was measured on a screen. Not verified: the exact flash rate (16 frames on, 16 off here), the
timing of an attribute inside a line, and the colours (pure 0/1 levels of red, green and blue; a real monitor differs). The picture is 240 x 224,
the visible area of the ULA's 50 Hz frame, without borders. A frame is 20,000 cycles, which this emulation counts and does not time to the line.

**The tape** is checked end to end, in both directions: a typed program is saved, forgotten by `NEW`, loaded back by name and run; the file the ROM writes is the length its header says, and holds the program's bytes as the BASIC keeps them. Reading: each of the three tapes is loaded with `CLOAD""` in `oric_test.ol` and does its work (the colour lines, circles in
the hires memory, a note on the chip). Not checked: the game beyond its entrance hall, its sound by ear, and the pulses of a real cassette (there are none here).

`cpu6502_test.ol`, `disk_test.ol`, `ula_test.ol`, `keys_test.ol`, `oric_test.ol`, `../lib/via6522_test.ol` and `../lib/psg_test.ol` check that the code does what
those beliefs say. They cannot tell a wrong belief: an error of understanding sits in the code and in the test alike.
