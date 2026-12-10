## The .SNA snapshot of a 48K Spectrum: the state of the machine at one instant, which a program starts from instead of loading from a tape. The file is 27 bytes
## of registers and the 49,152 bytes of the RAM from 4000: I, HL', DE', BC', AF', HL, DE, BC, IY, IX (each pair low byte first, AF as F then A), the interrupt
## flip-flop IFF2 (bit 2), R, AF, SP, the interrupt mode and the border. The program counter is not in the file: it is on the stack, as if an interrupt had
## just pushed it, and loading the snapshot is a return from it (RETN), which also gives IFF1 the value of IFF2.

import "machine.ol"

const SNA_HEADER = 27
const SNA_SIZE = 27 + 49152

func snaWord(bytes, i)
    return bytes[i] | (bytes[i + 1] << 8)
end

## Puts the machine in the state of the snapshot `bytes`. The ROM is in place (loadRom), and the clock goes on from where it was.
func loadSna(bytes)
    if #bytes <> SNA_SIZE then
        throw "a 48K snapshot is {SNA_SIZE} bytes, not {#bytes}"
    end
    regI = bytes[1]
    rg2[6] = bytes[2]
    rg2[5] = bytes[3]
    rg2[4] = bytes[4]
    rg2[3] = bytes[5]
    rg2[2] = bytes[6]
    rg2[1] = bytes[7]
    rg2[7] = bytes[8]
    rg2[8] = bytes[9]
    rg[6] = bytes[10]
    rg[5] = bytes[11]
    rg[4] = bytes[12]
    rg[3] = bytes[13]
    rg[2] = bytes[14]
    rg[1] = bytes[15]
    xy[2] = snaWord(bytes, 16)
    xy[1] = snaWord(bytes, 18)
    iff2 = (bytes[20] >> 2) & 1
    iff1 = iff2
    regR = bytes[21]
    rg[7] = bytes[22]
    rg[8] = bytes[23]
    regSP = snaWord(bytes, 24)
    imMode = bytes[26] & 3
    border = bytes[27] & 7
    for i = 1, 49152 do
        mem[0x4000 + i] = bytes[SNA_HEADER + i]
    end
    for i = 1, 768 do
        videoDirty[i] = true
    end
    regPC = read16(regSP)
    regSP = (regSP + 2) & 0xFFFF
    regWZ = regPC
    regQ = 0
    haltedFlag = false
    eiDelay = 0
    cpuPfx = 0
    irqLine = false
    nmiPending = false
    frameT = 0
end

## The snapshot of the machine as it is: the program counter is put on the stack of the copy (the machine's own memory is not touched).
func makeSna()
    var sp = (regSP - 2) & 0xFFFF
    var ram = []
    for i = 1, 49152 do
        ram.push(mem[0x4000 + i])
    end
    if sp >= 0x4000 and sp < 0xFFFF then
        ram[sp - 0x4000 + 1] = regPC & 0xFF
        ram[sp - 0x4000 + 2] = regPC >> 8
    end
    var out = [regI, rg2[6], rg2[5], rg2[4], rg2[3], rg2[2], rg2[1], rg2[7], rg2[8], rg[6], rg[5], rg[4], rg[3], rg[2], rg[1],
               xy[2] & 0xFF, xy[2] >> 8, xy[1] & 0xFF, xy[1] >> 8, iff2 << 2, regR, rg[7], rg[8], sp & 0xFF, sp >> 8, imMode, border]
    for b in ram do
        out.push(b)
    end
    return out
end
