## The T-states of the Z80's instructions (../lib/z80.ol) in the Amstrad CPC, in place of ../lib/z80_times.ol: the gate array lets the processor reach the memory one T-state in four, so each
## access waits for its turn, and every instruction takes a whole number of microseconds. Programs count on it to change the colours at a given line.

const T5 = 8            ## RET with a condition that does not hold
const T6 = 8            ## INC and DEC of a pair, LD SP,HL
const T7 = 8            ## a read or a write by a pair, an operand that follows
const T9 = 12           ## LD between A and I or R
const T10 = 12          ## LD of a pair, POP, RET, JP, LD (HL),n, CALL not taken
const T11 = 12          ## ADD HL, INC (HL), IN and OUT of an address that follows
const T13 = 16          ## LD between A and an address, DJNZ taken
const T14 = 16          ## LD IX,nn, RETN
const T15 = 16          ## ADC and SBC HL, a rotation of (HL), and (IX+d) after its prefix
const T16 = 16          ## CPI and CPD
const T17 = 20          ## CALL
const T18 = 20          ## RLD and RRD
const T19 = 20          ## (IX+d), INC (IX+d) after its prefix
const T20 = 24          ## LD between a pair and an address (ED), BIT of (IX+d)
const T21 = 24          ## a block instruction that repeats
const T23 = 24          ## INC (IX+d)
const T_CB_IX = 28      ## a rotation, RES or SET of (IX+d)
const T_PUSH = 16       ## PUSH, RST, RET with a condition that holds, the NMI
const T_DJNZ_END = 12   ## DJNZ not taken
const T_HL_NN = 20      ## LD between HL and an address
const T_BLOCK = 20      ## LDI, LDD, and the input and output ones
const T_IO_C = 16       ## IN and OUT by BC
const T_EX_SP = 24      ## EX (SP),HL
const T_LD_IX_N = 20    ## LD (IX+d),n after its prefix
const T_IRQ = 20        ## an interrupt in modes 0 and 1
const T_IRQ2 = 28       ## and in mode 2
