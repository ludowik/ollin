## The 6809 (docs/samples/vectrex/cpu.ol), one instruction at a time. Every expected value below was worked out by hand from the
## author's knowledge of the processor, NOT taken from a manual or another emulator: a mistake of understanding would be in the code
## and in the test alike. README.md says what is and is not verified.

import "cpu.ol"
import "../lib/emu_testlib.ol"

const START = 0xC800
const SCRATCH = 0xC900     ## data the programs read and write
const STACK = 0xCBF0
const USER = 0xCB00

func pokeWord(a, v)
    mem[a + 1] = (v >> 8) & 0xFF
    mem[a + 2] = v & 0xFF
end

func place(at, bytes)
    for i = 1, #bytes do
        write8(at + i - 1, bytes[i])
    end
end

## A fresh machine with `program` at START, the stacks set, and every vector pointing at a distinct address of RAM.
func boot(program)
    busReset()
    pokeWord(0xFFFE, START)
    pokeWord(0xFFF2, 0xCA30)
    pokeWord(0xFFF4, 0xCA20)
    pokeWord(0xFFF6, 0xCA10)
    pokeWord(0xFFF8, 0xCA00)
    pokeWord(0xFFFA, 0xCA40)
    pokeWord(0xFFFC, 0xCA50)
    place(START, program)
    cpuReset()
    rg[RS] = STACK
    rg[RU] = USER
    regCC = 0
end

## Runs one instruction and checks the cycles it took.
func cycles(name, want)
    check(name + " cycles", step(), want)
end

func flag(bit)
    return (regCC & bit) <> 0
end

## The flags as a string, N Z V C, for a compact check.
func flags()
    return (flag(CC_N) and "N" or "-") + (flag(CC_Z) and "Z" or "-") + (flag(CC_V) and "V" or "-") + (flag(CC_C) and "C" or "-")
end

## ── Loads, and the flags they set ────────────────────────────────────────────────────────────────────────────────────────────
boot([0x86, 0x42, 0x86, 0x00, 0x86, 0x80, 0xC6, 0x7F])        ## LDA #$42, LDA #0, LDA #$80, LDB #$7F
cycles("LDA #", 2)
checkHex("LDA", regA, 0x42)
check("LDA flags", flags(), "----")
cycles("LDA #0", 2)
check("LDA #0 flags", flags(), "-Z--")
cycles("LDA #$80", 2)
check("LDA #$80 flags", flags(), "N---")
cycles("LDB #", 2)
checkHex("LDB", regB, 0x7F)

boot([0xCC, 0x12, 0x34, 0x8E, 0xFF, 0xFF, 0x10, 0x8E, 0x00, 0x00, 0xCE, 0x80, 0x00])   ## LDD, LDX, LDY, LDU
cycles("LDD #", 3)
checkHex("LDD", regD(), 0x1234)
cycles("LDX #", 3)
checkHex("LDX", rg[RX], 0xFFFF)
check("LDX flags", flags(), "N---")
cycles("LDY #", 4)
check("LDY", rg[RY], 0)
check("LDY flags", flags(), "-Z--")
cycles("LDU #", 3)
checkHex("LDU", rg[RU], 0x8000)

## ── Addition and subtraction: the carry, the overflow, the half carry ────────────────────────────────────────────────────────
boot([0x86, 0x01, 0x8B, 0x7F])                                 ## LDA #1, ADDA #$7F
step()
cycles("ADDA #", 2)
checkHex("ADDA", regA, 0x80)
check("ADDA overflow flags", flags(), "N-V-")
check("ADDA half carry", flag(CC_H), true)

boot([0x86, 0x01, 0x8B, 0xFF])                                 ## 1 + $FF
step()
step()
checkHex("ADDA wraps", regA, 0)
check("ADDA carry flags", flags(), "-Z-C")
check("ADDA half carry again", flag(CC_H), true)

boot([0x86, 0x00, 0x80, 0x01])                                 ## SUBA #1 from 0
step()
cycles("SUBA #", 2)
checkHex("SUBA", regA, 0xFF)
check("SUBA borrow flags", flags(), "N--C")

boot([0x86, 0x80, 0x80, 0x01])                                 ## $80 - 1: signed overflow
step()
step()
checkHex("SUBA overflow", regA, 0x7F)
check("SUBA overflow flags", flags(), "--V-")

boot([0x86, 0x05, 0x81, 0x05, 0x81, 0x06])                     ## CMPA #5, CMPA #6: A stays
step()
cycles("CMPA #", 2)
check("CMPA equal flags", flags(), "-Z--")
step()
check("CMPA less flags", flags(), "N--C")
checkHex("CMPA keeps A", regA, 5)

boot([0x86, 0x10, 0x89, 0x05, 0x89, 0x05])                     ## ADCA with and without a carry in
step()
step()
checkHex("ADCA without carry", regA, 0x15)
regCC = CC_C
step()
checkHex("ADCA with carry", regA, 0x1B)

boot([0x86, 0x10, 0x82, 0x01])                                 ## SBCA with a carry in
step()
regCC = CC_C
step()
checkHex("SBCA", regA, 0x0E)

boot([0xCC, 0x00, 0x01, 0xC3, 0xFF, 0xFF])                     ## LDD #1, ADDD #$FFFF
step()
cycles("ADDD #", 4)
check("ADDD wraps", regD(), 0)
check("ADDD flags", flags(), "-Z-C")

boot([0xCC, 0x80, 0x00, 0x83, 0x00, 0x01])                     ## $8000 - 1
step()
cycles("SUBD #", 4)
checkHex("SUBD", regD(), 0x7FFF)
check("SUBD flags", flags(), "--V-")

boot([0x8E, 0x12, 0x34, 0x8C, 0x12, 0x34])                     ## CMPX
step()
cycles("CMPX #", 4)
check("CMPX flags", flags(), "-Z--")
boot([0xCC, 0x00, 0x05, 0x10, 0x83, 0x00, 0x05])               ## CMPD, page 1
step()
cycles("CMPD #", 5)
check("CMPD flags", flags(), "-Z--")

## ── Logic ────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
boot([0x86, 0xF0, 0x84, 0x3C, 0x8A, 0x01, 0x88, 0xFF, 0x85, 0x80])   ## ANDA, ORA, EORA, BITA
step()
step()
checkHex("ANDA", regA, 0x30)
step()
checkHex("ORA", regA, 0x31)
step()
checkHex("EORA", regA, 0xCE)
step()
check("BITA", flags(), "N---")
checkHex("BITA keeps A", regA, 0xCE)

boot([0x1A, 0x03, 0x1C, 0xFE])                                 ## ORCC #3, ANDCC #$FE
cycles("ORCC", 3)
check("ORCC", regCC & 3, 3)
cycles("ANDCC", 3)
check("ANDCC", regCC & 3, 2)

## ── One-operand operations on the registers ──────────────────────────────────────────────────────────────────────────────────
boot([0x86, 0x01, 0x40, 0x86, 0x00, 0x40])                     ## NEGA
step()
cycles("NEGA", 2)
checkHex("NEGA 1", regA, 0xFF)
check("NEGA 1 flags", flags(), "N--C")
step()
step()
check("NEGA 0 flags", flags(), "-Z--")

boot([0x86, 0x80, 0x40])
step()
step()
check("NEGA $80 flags", flags(), "N-VC")

boot([0x86, 0x55, 0x43])                                       ## COMA
step()
step()
checkHex("COMA", regA, 0xAA)
check("COMA flags", flags(), "N--C")

boot([0x86, 0x03, 0x44, 0x44])                                 ## LSRA
step()
step()
checkHex("LSRA", regA, 1)
check("LSRA flags", flags(), "---C")
step()
checkHex("LSRA to zero", regA, 0)
check("LSRA zero flags", flags(), "-Z-C")

boot([0x86, 0x81, 0x47])                                       ## ASRA keeps the sign
step()
step()
checkHex("ASRA", regA, 0xC0)
check("ASRA flags", flags(), "N--C")

boot([0x86, 0x40, 0x48])                                       ## ASLA: bit 7 xor bit 6 is V
step()
step()
checkHex("ASLA", regA, 0x80)
check("ASLA flags", flags(), "N-V-")
boot([0x86, 0xC0, 0x48])
step()
step()
checkHex("ASLA carry", regA, 0x80)
check("ASLA carry flags", flags(), "N--C")

boot([0x86, 0x81, 0x49])                                       ## ROLA takes the carry in and gives bit 7 out
step()
regCC = CC_C
step()
checkHex("ROLA", regA, 0x03)
check("ROLA flags (V = bit 7 xor bit 6 of the old value)", flags(), "--VC")

boot([0x86, 0x02, 0x46])                                       ## RORA
step()
regCC = CC_C
step()
checkHex("RORA", regA, 0x81)
check("RORA flags", flags(), "N---")

boot([0x86, 0x80, 0x4A, 0x86, 0x7F, 0x4C, 0xC6, 0x00, 0x5A])   ## DECA, INCA, DECB
step()
step()
checkHex("DECA", regA, 0x7F)
check("DECA overflow flags", flags(), "--V-")
step()
step()
checkHex("INCA", regA, 0x80)
check("INCA overflow flags", flags(), "N-V-")
step()
step()
checkHex("DECB from 0", regB, 0xFF)
check("DECB flags", flags(), "N---")

boot([0x86, 0x7F, 0x4D, 0x4F])                                 ## TSTA, CLRA
step()
step()
check("TSTA", flags(), "----")
checkHex("TSTA keeps A", regA, 0x7F)
cycles("CLRA", 2)
checkHex("CLRA", regA, 0)
check("CLRA flags", flags(), "-Z--")

boot([0xC6, 0xFE, 0x5C, 0x5C])                                 ## INCB through zero
step()
step()
check("INCB", flags(), "N---")
step()
checkHex("INCB wraps", regB, 0)
check("INCB zero flags", flags(), "-Z--")

## ── Memory: direct, extended and indexed addresses, and what each costs ──────────────────────────────────────────────────────
boot([0x86, 0x5A, 0xB7, 0xC9, 0x00, 0x96, 0x00, 0xB6, 0xC9, 0x00])   ## STA ext, LDA direct (DP 0), LDA ext
step()
cycles("STA extended", 5)
checkHex("STA wrote", read8(SCRATCH), 0x5A)
regDP = 0xC9
cycles("LDA direct", 4)
checkHex("LDA direct (DP = C9)", regA, 0x5A)

boot([0xB6, 0xC9, 0x00])
write8(SCRATCH, 0x99)
cycles("LDA extended", 5)
checkHex("LDA extended", regA, 0x99)

boot([0x8E, 0xC9, 0x00, 0xA6, 0x84, 0xA6, 0x05, 0xA6, 0x1F, 0xE6, 0x80, 0xE6, 0x81])   ## the indexed forms
place(SCRATCH, [0x10, 0x20, 0x30, 0x40, 0x50, 0x60])
step()
cycles("LDA ,X", 4)
checkHex("LDA ,X", regA, 0x10)
cycles("LDA 5,X", 5)
checkHex("LDA 5,X", regA, 0x60)
cycles("LDA -1,X", 5)
checkHex("LDA -1,X reads below", regA, read8(SCRATCH - 1))
cycles("LDB ,X+", 6)
checkHex("LDB ,X+", regB, 0x10)
checkHex("X after ,X+", rg[RX], SCRATCH + 1)
cycles("LDB ,X++", 7)
checkHex("LDB ,X++", regB, 0x20)
checkHex("X after ,X++", rg[RX], SCRATCH + 3)

boot([0x8E, 0xC9, 0x03, 0xA6, 0x82, 0xA6, 0x83, 0xA6, 0x86, 0xA6, 0x85])   ## ,-X ,--X A,X B,X
place(SCRATCH, [0x10, 0x20, 0x30, 0x40, 0x50, 0x60])
step()
cycles("LDA ,-X", 6)
checkHex("LDA ,-X", regA, 0x30)
cycles("LDA ,--X", 7)
checkHex("LDA ,--X", regA, 0x10)
checkHex("X after ,--X", rg[RX], SCRATCH)
regA = 2
cycles("LDA A,X", 5)
checkHex("LDA A,X", regA, 0x30)
regB = 0xFF
cycles("LDA B,X (B is signed: -1)", 5)
checkHex("LDA B,X", regA, read8(SCRATCH - 1))

boot([0x8E, 0xC9, 0x00, 0xA6, 0x89, 0x00, 0x04, 0xA6, 0x88, 0x03, 0xA6, 0x8B, 0xA6, 0x9F, 0xC9, 0x08])
place(SCRATCH, [0x10, 0x20, 0x30, 0x40, 0x50, 0x60])
pokeWord(SCRATCH + 8, SCRATCH + 2)
step()
cycles("LDA n16,X", 8)
checkHex("LDA n16,X", regA, 0x50)
cycles("LDA n8,X", 5)
checkHex("LDA n8,X", regA, 0x40)
setD(0x0001)
cycles("LDA D,X", 8)
checkHex("LDA D,X", regA, 0x20)
cycles("LDA [extended]", 9)
checkHex("LDA [extended]", regA, 0x30)

boot([0x8E, 0xC9, 0x00, 0xA6, 0x94])                           ## LDA [,X]
pokeWord(SCRATCH, SCRATCH + 4)
write8(SCRATCH + 4, 0x77)
step()
cycles("LDA [,X]", 7)
checkHex("LDA [,X]", regA, 0x77)

boot([0xA6, 0x8C, 0x03, 0x12, 0x12, 0x12, 0x44])               ## LDA n,PC: from the PC after the offset byte
cycles("LDA n,PC", 5)
checkHex("LDA n,PC", regA, 0x44)

## ── LEA ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
boot([0x8E, 0x00, 0x10, 0x30, 0x01, 0x30, 0x1F, 0x31, 0x84, 0x32, 0x62, 0x33, 0x41])   ## LEAX 1,X  LEAX -1,X  LEAY ,X  LEAS 2,S  LEAU 1,U
step()
cycles("LEAX 1,X", 5)
checkHex("LEAX", rg[RX], 0x11)
step()
checkHex("LEAX -1,X", rg[RX], 0x10)
step()
checkHex("LEAY ,X", rg[RY], 0x10)
step()
checkHex("LEAS 2,S", rg[RS], STACK + 2)
step()
checkHex("LEAU 1,U", rg[RU], USER + 1)

boot([0x8E, 0x00, 0x01, 0x30, 0x1F])                           ## LEAX -1,X gives zero: Z is set
step()
step()
check("LEAX zero flag", flag(CC_Z), true)

## ── Stores and the 16-bit registers ──────────────────────────────────────────────────────────────────────────────────────────
boot([0xCC, 0xAB, 0xCD, 0xFD, 0xC9, 0x00, 0x8E, 0x01, 0x02, 0xBF, 0xC9, 0x02, 0x10, 0x8E, 0x03, 0x04, 0x10, 0xBF, 0xC9, 0x04])
step()
cycles("STD extended", 6)
checkHex("STD high byte first", read8(SCRATCH), 0xAB)
checkHex("STD low byte", read8(SCRATCH + 1), 0xCD)
step()
cycles("STX extended", 6)
checkHex("STX", read16(SCRATCH + 2), 0x0102)
step()
cycles("STY extended", 7)
checkHex("STY", read16(SCRATCH + 4), 0x0304)

boot([0x10, 0xCE, 0xCB, 0x00, 0x10, 0xFF, 0xC9, 0x00, 0xFE, 0xC9, 0x00])   ## LDS #, STS, LDU
cycles("LDS #", 4)
checkHex("LDS", rg[RS], 0xCB00)
cycles("STS extended", 7)
checkHex("STS", read16(SCRATCH), 0xCB00)
cycles("LDU extended", 6)
checkHex("LDU", rg[RU], 0xCB00)

## ── Memory read-modify-write ─────────────────────────────────────────────────────────────────────────────────────────────────
boot([0x7C, 0xC9, 0x00, 0x7A, 0xC9, 0x00, 0x7F, 0xC9, 0x00, 0x7D, 0xC9, 0x00])   ## INC, DEC, CLR, TST extended
write8(SCRATCH, 0x7F)
cycles("INC extended", 7)
checkHex("INC extended", read8(SCRATCH), 0x80)
check("INC extended flags", flags(), "N-V-")
step()
checkHex("DEC extended", read8(SCRATCH), 0x7F)
cycles("CLR extended", 7)
checkHex("CLR extended", read8(SCRATCH), 0)
cycles("TST extended", 7)
check("TST extended flags", flags(), "-Z--")

boot([0x8E, 0xC9, 0x00, 0x6C, 0x84, 0x0C, 0x00])               ## INC ,X (indexed 6) ; INC direct (6)
regDP = 0xC9
cycles("LDX", 3)
step()
write8(SCRATCH, 1)
rg[RX] = SCRATCH
regPC = START + 3
cycles("INC ,X", 6)
checkHex("INC ,X", read8(SCRATCH), 2)
cycles("INC direct", 6)
checkHex("INC direct", read8(SCRATCH), 3)

## ── Branches, jumps, subroutines ─────────────────────────────────────────────────────────────────────────────────────────────
boot([0x20, 0x02, 0x86, 0x11, 0x86, 0x22])                     ## BRA over a load
cycles("BRA", 3)
checkHex("BRA target", regPC, START + 4)
step()
checkHex("BRA skipped a load", regA, 0x22)

boot([0x20, 0xFE])                                             ## BRA to itself
step()
checkHex("BRA backwards", regPC, START)

boot([0x26, 0x02, 0x27, 0x02])                                 ## BNE with Z clear takes, BEQ with Z clear does not
cycles("BNE taken", 3)
checkHex("BNE taken", regPC, START + 4)
boot([0x27, 0x02])
cycles("BEQ not taken", 3)
checkHex("BEQ not taken", regPC, START + 2)

boot([0x21, 0x05])                                             ## BRN never branches
cycles("BRN", 3)
checkHex("BRN", regPC, START + 2)

## the conditions, each against flag settings that make it true and false
func branches(cond, ccBits)
    boot([0x20 + cond, 0x10])
    regCC = ccBits
    step()
    return regPC == START + 2 + 0x10
end
check("BHI", branches(2, 0), true)
check("BHI with C", branches(2, CC_C), false)
check("BLS with Z", branches(3, CC_Z), true)
check("BCC", branches(4, 0), true)
check("BCS", branches(5, CC_C), true)
check("BVC", branches(8, 0), true)
check("BVS", branches(9, CC_V), true)
check("BPL", branches(0xA, 0), true)
check("BMI", branches(0xB, CC_N), true)
check("BGE equal flags", branches(0xC, 0), true)
check("BGE N only", branches(0xC, CC_N), false)
check("BLT N only", branches(0xD, CC_N), true)
check("BGT clear", branches(0xE, 0), true)
check("BGT with Z", branches(0xE, CC_Z), false)
check("BLE with Z", branches(0xF, CC_Z), true)
check("BLE N and V", branches(0xF, CC_N | CC_V), false)
check("BGE N and V", branches(0xC, CC_N | CC_V), true)
check("BGE V only", branches(0xC, CC_V), false)
check("BLT V only", branches(0xD, CC_V), true)
check("BLT N and V", branches(0xD, CC_N | CC_V), false)
check("BGT N and V", branches(0xE, CC_N | CC_V), true)
check("BGT V only", branches(0xE, CC_V), false)
check("BLE V only", branches(0xF, CC_V), true)
check("BHI with Z", branches(2, CC_Z), false)
check("BLS with C", branches(3, CC_C), true)
check("BLS with neither", branches(3, 0), false)

boot([0x16, 0x01, 0x00])                                       ## LBRA +$100
cycles("LBRA", 5)
checkHex("LBRA", regPC, START + 3 + 0x100)
boot([0x10, 0x26, 0x01, 0x00])                                 ## LBNE
cycles("LBNE taken", 6)
checkHex("LBNE", regPC, START + 4 + 0x100)
boot([0x10, 0x27, 0x01, 0x00])
cycles("LBEQ not taken", 5)
checkHex("LBEQ not taken", regPC, START + 4)

boot([0x8D, 0x02, 0x12, 0x12, 0x39])                           ## BSR then RTS at the target
cycles("BSR", 7)
checkHex("BSR target", regPC, START + 4)
checkHex("BSR pushes the return address", read16(rg[RS]), START + 2)
checkHex("BSR moved S", rg[RS], STACK - 2)
cycles("RTS", 5)
checkHex("RTS", regPC, START + 2)
checkHex("RTS moved S back", rg[RS], STACK)

boot([0xBD, 0xC8, 0x10])                                       ## JSR extended
place(START + 0x10, [0x39])
cycles("JSR extended", 8)
checkHex("JSR", regPC, START + 0x10)
step()
checkHex("RTS after JSR", regPC, START + 3)

boot([0x17, 0x00, 0x10])                                       ## LBSR
cycles("LBSR", 9)
checkHex("LBSR target", regPC, START + 3 + 0x10)

boot([0x7E, 0xC8, 0x40])                                       ## JMP extended
cycles("JMP extended", 4)
checkHex("JMP", regPC, START + 0x40)
boot([0x0E, 0x40])                                             ## JMP direct
regDP = 0xC8
cycles("JMP direct", 3)
checkHex("JMP direct", regPC, 0xC840)

## ── The stack ────────────────────────────────────────────────────────────────────────────────────────────────────────────────
boot([0x86, 0x11, 0xC6, 0x22, 0x34, 0x06, 0x4F, 0x5F, 0x35, 0x06])   ## PSHS A,B ... PULS A,B
step()
step()
cycles("PSHS A,B", 7)
checkHex("PSHS A,B moved S", rg[RS], STACK - 2)
checkHex("PSHS pushes B before A (B at the higher address)", read8(STACK - 1), 0x22)
checkHex("PSHS then A", read8(STACK - 2), 0x11)
step()
step()
cycles("PULS A,B", 7)
checkHex("PULS A", regA, 0x11)
checkHex("PULS B", regB, 0x22)
checkHex("PULS moved S back", rg[RS], STACK)

boot([0x8E, 0x12, 0x34, 0x34, 0x10, 0x8E, 0x00, 0x00, 0x35, 0x10])   ## PSHS X, PULS X
step()
cycles("PSHS X", 7)
checkHex("PSHS X low byte at the higher address", read8(STACK - 1), 0x34)
checkHex("PSHS X high byte lower", read8(STACK - 2), 0x12)
step()
step()
checkHex("PULS X", rg[RX], 0x1234)

boot([0x8E, 0x12, 0x34, 0x36, 0x10, 0x37, 0x20])               ## PSHU X, PULU Y
step()
step()
checkHex("PSHU moved U", rg[RU], USER - 2)
cycles("PULU Y", 7)
checkHex("PULU Y", rg[RY], 0x1234)

boot([0x34, 0x80])                                             ## PSHS PC pushes the address after the instruction
cycles("PSHS PC", 7)
checkHex("PSHS PC", read16(rg[RS]), START + 2)

## ── Inherent operations ──────────────────────────────────────────────────────────────────────────────────────────────────────
boot([0x86, 0x03, 0xC6, 0x05, 0x3D])                           ## MUL
step()
step()
cycles("MUL", 11)
checkHex("MUL", regD(), 15)
check("MUL flags", flags(), "----")
boot([0x86, 0x80, 0xC6, 0x02, 0x3D])
step()
step()
step()
checkHex("MUL $80 * 2", regD(), 0x100)
boot([0x86, 0xFF, 0xC6, 0xFF, 0x3D])                           ## $FF * $FF = $FE01: bit 7 of the low byte is clear
step()
step()
step()
checkHex("MUL $FF * $FF", regD(), 0xFE01)
check("MUL carry is bit 7 of B", flag(CC_C), false)
boot([0x86, 0x0F, 0xC6, 0x10, 0x3D])                           ## $0F * $10 = $F0: bit 7 set
step()
step()
step()
check("MUL carry set", flag(CC_C), true)
boot([0x86, 0x00, 0xC6, 0x10, 0x3D])
step()
step()
step()
check("MUL zero", flags(), "-Z--")

boot([0xC6, 0x80, 0x1D, 0xC6, 0x00, 0x1D])                     ## SEX
step()
cycles("SEX", 2)
checkHex("SEX negative", regA, 0xFF)
check("SEX negative flags", flags(), "N---")
step()
step()
checkHex("SEX positive", regA, 0)
check("SEX zero flags", flags(), "-Z--")

boot([0x8E, 0x00, 0xF0, 0xC6, 0x20, 0x3A])                     ## ABX
step()
step()
cycles("ABX", 3)
checkHex("ABX", rg[RX], 0x110)

boot([0x86, 0x15, 0x8B, 0x27, 0x19])                           ## DAA after 15 + 27
step()
step()
checkHex("ADDA 15 + 27", regA, 0x3C)
cycles("DAA", 2)
checkHex("DAA", regA, 0x42)
boot([0x86, 0x99, 0x8B, 0x01, 0x19])                           ## 99 + 01 = 100
step()
step()
step()
checkHex("DAA 99 + 1", regA, 0)
check("DAA carries", flags(), "-Z-C")
boot([0x86, 0x15, 0x19])                                       ## V is undefined after DAA; here it is cleared, as MAME and vecx do
regCC = CC_V
step()
step()
check("DAA clears V", flag(CC_V), false)

boot([0x86, 0x12, 0xC6, 0x34, 0x1E, 0x89])                     ## EXG A,B
step()
step()
cycles("EXG", 8)
checkHex("EXG A", regA, 0x34)
checkHex("EXG B", regB, 0x12)
boot([0x8E, 0x12, 0x34, 0x1F, 0x12])                           ## TFR X,Y
step()
cycles("TFR", 6)
checkHex("TFR", rg[RY], 0x1234)
checkHex("TFR keeps the source", rg[RX], 0x1234)
boot([0x1F, 0x81])                                             ## TFR A,X: widths differ
assert(failure(func() step() end) <> nil, "TFR between widths is refused")
boot([0x1F, 0x07])
assert(failure(func() step() end) <> nil, "TFR to a register that does not exist is refused")

boot([0x12])
cycles("NOP", 2)

## ── Interrupts ───────────────────────────────────────────────────────────────────────────────────────────────────────────────
## IRQ: refused while I is set, taken when it is clear. Everything is stacked, E is set, and RTI brings it back.
func handler(at, code)
    place(at, code)
end
boot([0x86, 0x11, 0x86, 0x22, 0x86, 0x33])
handler(0xCA00, [0x3B])                                        ## RTI
regCC = CC_I
irqLine = true
cycles("an IRQ while masked is not taken", 2)
checkHex("a masked IRQ leaves the PC alone", regPC, START + 2)
regCC = 0
regB = 0x77
rg[RX] = 0x1234
rg[RY] = 0x5678
rg[RU] = 0x9ABC
regDP = 0xC8
var sBefore = rg[RS]
var pcBefore = regPC
cycles("IRQ entry", 19)
checkHex("IRQ vector", regPC, 0xCA00)
checkHex("IRQ stacks 12 bytes", rg[RS], sBefore - 12)
check("IRQ sets E and I", regCC & (CC_E | CC_I | CC_F), CC_E | CC_I)
checkHex("IRQ stacks the PC", read16(rg[RS] + 10), pcBefore)
checkHex("IRQ stacks A", read8(rg[RS] + 1), 0x11)
checkHex("IRQ stacks B", read8(rg[RS] + 2), 0x77)
checkHex("IRQ stacks DP", read8(rg[RS] + 3), 0xC8)
checkHex("IRQ stacks X", read16(rg[RS] + 4), 0x1234)
checkHex("IRQ stacks Y", read16(rg[RS] + 6), 0x5678)
checkHex("IRQ stacks U", read16(rg[RS] + 8), 0x9ABC)
irqLine = false
regA = 0
regB = 0
rg[RX] = 0
cycles("RTI with E", 15)
checkHex("RTI returns", regPC, pcBefore)
checkHex("RTI restores A", regA, 0x11)
checkHex("RTI restores B", regB, 0x77)
checkHex("RTI restores X", rg[RX], 0x1234)
checkHex("RTI restores S", rg[RS], sBefore)
check("RTI restores the flags", regCC & CC_I, 0)

## FIRQ saves only the PC and the flags, with E clear.
boot([0x86, 0x11, 0x86, 0x22])
handler(0xCA10, [0x3B])
step()
firqLine = true
sBefore = rg[RS]
cycles("FIRQ entry", 10)
checkHex("FIRQ vector", regPC, 0xCA10)
checkHex("FIRQ stacks 3 bytes", rg[RS], sBefore - 3)
check("FIRQ sets I and F, not E", regCC & (CC_E | CC_I | CC_F), CC_I | CC_F)
firqLine = false
cycles("RTI without E", 6)
checkHex("RTI after FIRQ", regPC, START + 2)
checkHex("RTI after FIRQ restores S", rg[RS], sBefore)

## FIRQ is refused while F is set; an IRQ while the FIRQ handler runs (I is set) too.
boot([0x12, 0x12])
regCC = CC_F
firqLine = true
step()
checkHex("a masked FIRQ is not taken", regPC, START + 1)
regCC = CC_I
irqLine = true
firqLine = false
step()
checkHex("a masked IRQ is not taken", regPC, START + 2)

## NMI cannot be masked, and takes the edge once.
boot([0x12, 0x12])
handler(0xCA50, [0x3B])
regCC = CC_I | CC_F
nmiPending = true
cycles("NMI entry", 19)
checkHex("NMI vector", regPC, 0xCA50)
check("NMI is taken once", nmiPending, false)

## SWI, SWI2 and SWI3 have their own vectors; only SWI masks.
boot([0x3F])
cycles("SWI", 19)
checkHex("SWI vector", regPC, 0xCA40)
check("SWI masks I and F", regCC & (CC_I | CC_F), CC_I | CC_F)
boot([0x10, 0x3F])
cycles("SWI2", 20)
checkHex("SWI2 vector", regPC, 0xCA20)
check("SWI2 does not mask", regCC & (CC_I | CC_F), 0)
boot([0x11, 0x3F])
cycles("SWI3", 20)
checkHex("SWI3 vector", regPC, 0xCA30)

## SYNC waits for a line, even a masked one; a masked line only lets the program go on.
boot([0x13, 0x86, 0x42])
cycles("SYNC", 4)
cycles("SYNC waits", 2)
cycles("SYNC keeps waiting", 2)
checkHex("SYNC holds the PC", regPC, START + 1)
regCC = CC_I
irqLine = true
cycles("SYNC released by a masked IRQ runs the next instruction", 2)
checkHex("the instruction after SYNC runs", regA, 0x42)
boot([0x13])
handler(0xCA00, [0x12])
step()
irqLine = true
cycles("SYNC released by an IRQ that is taken", 19)
checkHex("the IRQ handler runs", regPC, 0xCA00)

## CWAI stacks the state at once and waits; the interrupt then only names its vector.
boot([0x3C, 0xEF, 0x86, 0x42])
handler(0xCA00, [0x3B])
sBefore = rg[RS]
regCC = CC_I
cycles("CWAI", 20)
checkHex("CWAI stacked 12 bytes", rg[RS], sBefore - 12)
cycles("CWAI waits", 2)
irqLine = true
cycles("CWAI released by an IRQ", 7)
checkHex("CWAI vector", regPC, 0xCA00)
checkHex("CWAI pushed nothing more", rg[RS], sBefore - 12)
irqLine = false
step()
checkHex("RTI after CWAI", regPC, START + 2)

## The VIA's interrupt reaches the processor, and time passes in the VIA as instructions run.
boot([0x86, 0xC0, 0xB7, 0xD0, 0x0E, 0x86, 0x04, 0xB7, 0xD0, 0x04, 0x7F, 0xD0, 0x05, 0x12, 0x12])   ## enable T1, load 4, start, NOPs
handler(0xCA00, [0x3B])
step()
step()
step()
step()
check("T1 not started yet", viaIrq(), false)
cycles("CLR T1 high starts T1", 7)
check("the instruction's cycles moved the VIA on: T1 has underflowed", viaIrq(), true)
cycles("the VIA's IRQ is taken before the next instruction", 19)
checkHex("the IRQ vector", regPC, 0xCA00)

## ── Waiting loops are skipped without changing the outcome ────────────────────────────────────────────────────────────────────
## The same program run instruction by instruction and through cpuRun, which skips idle and delay loops, must end alike: the same
## registers, the same memory and the same clock.
func finalState()
    return "A{regA} B{regB} CC{regCC} PC{regPC} cycles{totalCycles} mem{read8(SCRATCH)}"
end

func bothWays(name, program, budget, handlerCode = nil)
    boot(program)
    if handlerCode <> nil then
        place(0xCA00, handlerCode)
    end
    while totalCycles < budget do
        step()
    end
    var slow = finalState()
    boot(program)
    if handlerCode <> nil then
        place(0xCA00, handlerCode)
    end
    skippedCycles = 0
    cpuRun(budget)
    check(name + ": cpuRun ends where stepping ends", finalState(), slow)
    return slow
end

## NOP, DECB, BNE: a delay loop; B counts 200 down, and the program then stores a marker
bothWays("delay loop", [0xC6, 200, 0x12, 0x5A, 0x26, 0xFC, 0x86, 0x42, 0xB7, 0xC9, 0x00, 0x20, 0xFE], 3000)
assert(skippedCycles > 1000, "the delay loop was skipped, not run: {skippedCycles}")
bothWays("delay loop of DECA", [0x86, 77, 0x4A, 0x26, 0xFD, 0xC6, 0x42, 0xF7, 0xC9, 0x00, 0x20, 0xFE], 3000)
bothWays("a delay loop cut short by the end of the run", [0xC6, 250, 0x12, 0x5A, 0x26, 0xFC, 0x20, 0xFE], 500)
bothWays("a delay count across the sign boundary", [0xC6, 0x90, 0x5A, 0x26, 0xFD, 0x86, 0x42, 0x20, 0xFE], 2000)

## polling T2: start it, then BITA the flag register until it is up
var pollT2 = [0x86, 0x05, 0xB7, 0xD0, 0x08, 0x7F, 0xD0, 0x09, 0x86, 0x20, 0xB5, 0xD0, 0x0D, 0x27, 0xFB, 0x86, 0x42, 0xB7, 0xC9, 0x00, 0x20, 0xFE]
bothWays("polling a VIA flag", pollT2, 600)
var longPoll = [0x86, 0xFF, 0xB7, 0xD0, 0x08, 0x86, 0x10, 0xB7, 0xD0, 0x09, 0x86, 0x20, 0xB5, 0xD0, 0x0D, 0x27, 0xFB, 0x86, 0x42, 0xB7, 0xC9, 0x00, 0x20, 0xFE]
bothWays("polling a long wait", longPoll, 6000)
assert(skippedCycles > 3000, "the wait was skipped, not run: {skippedCycles}")
check("after the wait the marker is stored", read8(SCRATCH), 0x42)
bothWays("polling a long wait, run ends first", longPoll, 3000)
check("the skip does not run past the end of the run: T2 is not due, nothing stored", read8(SCRATCH), 0)

## polling a COUNTER: its value moves with time without any event, so a trip that read the same high byte as the one before is not
## proof that the next one will. T1 is loaded with 0x2000 and read until its high byte is 8.
bothWays("polling the high byte of a counter", [0x86, 0x00, 0xB7, 0xD0, 0x04, 0x86, 0x20, 0xB7, 0xD0, 0x05, 0xB6, 0xD0, 0x05, 0x81, 0x08, 0x26, 0xF9, 0x86, 0x42, 0xB7, 0xC9, 0x00, 0x20, 0xFE], 9000)
check("the loop is left when the counter gets there", read8(SCRATCH), 0x42)

## SYNC and CWAI wait for an interrupt, which cpuRun's loop has to notice: the VIA's T1 raises one while the processor waits.
var enableT1 = [0x86, 0xC0, 0xB7, 0xD0, 0x0E, 0x86, 0x40, 0xB7, 0xD0, 0x04, 0x7F, 0xD0, 0x05]
var afterWait = [0x86, 0x11, 0xB7, 0xC9, 0x01, 0x20, 0xFE]
var handlerStores42 = [0xB6, 0xD0, 0x04, 0x86, 0x42, 0xB7, 0xC9, 0x00, 0x3B]     ## reading T1CL clears the flag, or the IRQ would come again
bothWays("SYNC released by the VIA's IRQ", enableT1.concat([0x13]).concat(afterWait), 600, handlerStores42)
check("the handler ran", read8(SCRATCH), 0x42)
check("and the program went on after SYNC", read8(SCRATCH + 1), 0x11)
bothWays("CWAI taken by the VIA's IRQ", enableT1.concat([0x3C, 0xEF]).concat(afterWait), 600, handlerStores42)
check("the handler ran after CWAI", read8(SCRATCH), 0x42)
check("and returned to the instruction after CWAI", read8(SCRATCH + 1), 0x11)

## a loop that writes each trip is not idle: all its trips must run
bothWays("a loop with a write in it", [0x86, 0x01, 0xB7, 0xC9, 0x00, 0x4C, 0x26, 0xFA, 0x20, 0xFE], 400)
check("a loop that writes is never skipped", skippedCycles, 0)

## The cycles an indexed address adds belong to that instruction alone: a BSR after one is still 7.
boot([0xA6, 0x89, 0x00, 0x00, 0x8D, 0x00])
cycles("LDA n16,X", 8)
cycles("BSR right after an indexed instruction", 7)

## An error inside cpuRun must not leave its limit set: steps that follow would skip loops.
boot([0x01])
assert(failure(func() cpuRun(100) end) <> nil, "an illegal opcode stops cpuRun")
check("and runLimit is back to 0", runLimit, 0)

## An input the host changes between two runs: the loop must see it, whatever the previous run saw. LDA $D000 / ANDA #$20 / BEQ loop /
## STA $C800 / BRA *. The first run stops after the read and before the branch, with the register the next trip would also have.
func idlePollRun(skipping)
    boot([0xB6, 0xD0, 0x00, 0x84, 0x20, 0x27, 0xF9, 0xB7, 0xC8, 0x00, 0x20, 0xFE])
    viaInB = 0
    var runs = [36, 5000]
    for k = 1, 2 do
        if skipping then
            cpuRun(runs[k])
        else
            var limit = totalCycles + runs[k]
            while totalCycles < limit do
                step()
            end
            viaCatchUp()
        end
        viaInB = 0x20
    end
    var seen = read8(0xC800)
    viaInB = 0
    return seen
end

checkHex("a loop sees an input changed between two runs", idlePollRun(true), 0x20)
checkHex("as when run an instruction at a time", idlePollRun(false), 0x20)

## ── The opcodes written out in execute give what the general path gives ─────────────────────────────────────────────────────────
## Each is run on the same random machine through execute and through the dispatch of the general path (written again here), and the
## registers, the flags, the PC, the cycles and the RAM must come out alike, errors included.
global seed = 4242

func rnd(n)
    seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF
    return (seed >> 8) % n
end

## Half of the bytes are edge values, where the flags change.
func edgeByte()
    if rnd(2) == 0 then
        return rnd(256)
    end
    var edges = [0, 1, 0x7F, 0x80, 0x81, 0xFF]
    return edges[rnd(6) + 1]
end

func randomMachine(opcode)
    boot([opcode, edgeByte(), edgeByte(), edgeByte()])
    regA = edgeByte()
    regB = edgeByte()
    regDP = rnd(2) == 0 and 0xC9 or 0xD0
    regCC = rnd(256)
    rg[RX] = 0xC900 + rnd(0x200)
    rg[RY] = 0xC900 + rnd(0x200)
    rg[RU] = 0xC900 + rnd(0x200)
    rg[RS] = 0xCA00 + rnd(0x100)
    for i = 0xC900, 0xCBFF do
        write8(i, rnd(256))
    end
end

func signature(cycles, err)
    var sum = cycles * 3 + #err * 5 + regA * 7 + regB * 11 + regDP * 13 + regCC * 17 + regPC * 19 + rg[RX] * 23 + rg[RY] * 29 + rg[RU] * 31 + rg[RS] * 37
    for i = 0xC900, 0xCBFF do
        sum += read8(i) * (i % 31 + 1)
    end
    return "{sum} {err} {viaOrb} {viaOra} {viaT1} {viaSr}"
end

## The dispatch of execute for the opcodes it does not write out, on an opcode already fetched.
func generalPath(op)
    if op < 0x10 then
        return memoryOp(op)
    elseif op < 0x40 then
        return miscOp(op)
    elseif op < 0x60 then
        return registerOp(op)
    elseif op < 0x80 then
        return memoryOp(op)
    end
    return alu(op, 0)
end

var writtenOut = [0x12, 0x86, 0xC6, 0x97, 0xD7, 0xA6, 0xD5, 0xB6, 0xCC, 0x5A]
for op in writtenOut do
    for trial = 1, 200 do
        var state = seed
        randomMachine(op)
        var fast = ""
        try
            fast = signature(execute(), "")
        catch e
            fast = signature(-1, "{e}")
        end
        seed = state
        randomMachine(op)
        var general = ""
        try
            instrPC = regPC
            extraCycles = 0
            var fetched = fetch8()
            general = signature(generalPath(fetched), "")
        catch e
            general = signature(-1, "{e}")
        end
        assert(fast == general, "opcode 0x{op:02X} written out in execute differs from the general path (trial {trial}): {fast} against {general}")
    end
end

## ── The loop that runs the program gives what execute gives ────────────────────────────────────────────────────────────────────
## cpuRun does most instructions itself (cpuFast) with the registers in local variables. For every opcode it does, the same random machine is
## run one instruction through it and through cpuRun with `fastCpu` off (which sends every instruction to execute): the registers, the flags,
## the PC, the clock, the RAM, the VIA and the count of bus writes must come out alike, errors included. The program is in the cartridge's
## ROM, where the loop does it; the data is in the RAM, the VIA's page or the ROM according to the address the random bytes make.
const CODE = 0x0100
var addressBytes = [0xC8, 0xC9, 0xCA, 0xCB, 0xCC, 0xD0, 0xD8, 0x00, 0x01, 0x7F, 0x80, 0xE0, 0xFF]

func operandByte()
    if rnd(2) == 0 then
        return addressBytes[rnd(#addressBytes) + 1]
    end
    return edgeByte()
end

func fastMachine(op, at)
    randomMachine(op)
    mem[at + 1] = op
    mem[at + 2] = operandByte()
    mem[at + 3] = operandByte()
    mem[at + 4] = operandByte()
    regPC = at
    if rnd(4) == 0 then
        regDP = 0
    end
    if rnd(8) == 0 then
        rg[RS] = [0xC7FF, 0xC800, 0xCBFF, 0xCFFF, 0xD000, 0x0100, 0xFFFF][rnd(7) + 1]
    end
    totalCycles = 0
    busWrites = 0
end

func fastSignature(cycles, err)
    return "{signature(cycles, err)} {regPC} {totalCycles} {busWrites} {viaDdrb} {viaDdra} {viaIfr} {viaIer} {viaClock} {viaT2} {viaAcr}"
end

func runOnce(op, fast, at)
    fastCpu = fast
    fastMachine(op, at)
    var result = ""
    try
        result = fastSignature(cpuRun(1), "")
    catch e
        result = fastSignature(-1, "{e}")
    end
    fastCpu = true
    return result
end

var fastOps = []
for op = 0, 255 do
    if FAST[op + 1] <> 0 then
        fastOps.push(op)
    end
end
assert(#fastOps > 100, "the fast loop does {#fastOps} opcodes")
for op in fastOps do
    var trials = 30
    var kind = (FAST[op + 1] >> 8) & 0xFF
    if kind >= Fk.CMP and kind <= Fk.ADD or kind == Fk.SUBD or kind == Fk.ADDD or kind == Fk.CMPX or kind == Fk.NEGM or kind == Fk.ASL or kind == Fk.DEC or kind == Fk.INC then
        trials = 200
    end
    for trial = 1, trials do
        var state = seed
        var fast = runOnce(op, true, CODE)
        seed = state
        var general = runOnce(op, false, CODE)
        assert(fast == general, "opcode 0x{op:02X} in the fast loop differs from execute (trial {trial}): {fast} against {general}")
    end
end

## An instruction whose bytes are not all in ROM (the last bytes of the cartridge's space, the last of the address space) is left to execute.
for at in [0x7FFC, 0x7FFD, 0x7FFE, 0x7FFF, 0xFFFC, 0xFFFD, 0xFFFE, 0xFFFF, 0xC800, 0xD000] do
    for op in [0xB6, 0xCC, 0x86, 0x26, 0x7E] do
        for trial = 1, 10 do
            var state = seed
            var fast = runOnce(op, true, at)
            seed = state
            var general = runOnce(op, false, at)
            assert(fast == general, "opcode 0x{op:02X} at 0x{at:04X} in the fast loop differs from execute (trial {trial}): {fast} against {general}")
        end
    end
end

## ── Reset, and what is refused ───────────────────────────────────────────────────────────────────────────────────────────────
boot([0x12])
cpuReset()
check("reset masks I and F", regCC, CC_I | CC_F)
checkHex("reset takes the PC from FFFE", regPC, START)

boot([0x01])
assert(failure(func() step() end) <> nil, "illegal opcode 0x01")
boot([0x10, 0x01])
assert(failure(func() step() end) <> nil, "illegal opcode 0x1001")
boot([0x87, 0x00])
assert(failure(func() step() end) <> nil, "STA immediate does not exist")
boot([0x11, 0x8E, 0x00, 0x00])
regCC = CC_C
assert(failure(func() step() end) <> nil, "LDX does not exist on page 2")
check("and it is refused before it touches the flags", regCC, CC_C)
boot([0x11, 0xC6, 0x00])
assert(failure(func() step() end) <> nil, "no B operation exists on page 2")
boot([0x10, 0xC6, 0x00])
assert(failure(func() step() end) <> nil, "nor on page 1, but LDS and STS")
boot([0xA6, 0x87])
assert(failure(func() step() end) <> nil, "illegal indexed post-byte")
boot([0xA6, 0x90])
assert(failure(func() step() end) <> nil, "indirect ,R+ does not exist")
boot([0xA6, 0x91])
check("indirect ,R++ exists", failure(func() step() end), nil)
boot([0xA6, 0x90])
rg[RX] = 0x1234
failure(func() step() end)
check("an illegal indexed mode is refused before it moves the index register", rg[RX], 0x1234)
boot([0xA6, 0xD2])
rg[RU] = 0xCB00
failure(func() step() end)
check("also for ,-R indirect", rg[RU], 0xCB00)

## ── The cycle counter ────────────────────────────────────────────────────────────────────────────────────────────────────────
boot([0x86, 0x01, 0x8B, 0x01, 0x12])
check("cpuRun runs whole instructions", cpuRun(5), 6)
check("totalCycles", totalCycles, 6)

print("vectrex cpu: ALL GREEN")
