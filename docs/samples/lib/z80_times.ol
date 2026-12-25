## The T-states of the Z80's instructions (z80.ol), for a machine whose memory never makes it wait. The number in a name is this one; those of the same number that another machine
## tells apart have a name of their own. The instructions of 4, 8 and 12 that are not here take that everywhere.

const T5 = 5            ## RET with a condition that does not hold
const T6 = 6            ## INC and DEC of a pair, LD SP,HL
const T7 = 7            ## a read or a write by a pair, an operand that follows
const T9 = 9            ## LD between A and I or R
const T10 = 10          ## LD of a pair, POP, RET, JP, LD (HL),n, CALL not taken
const T11 = 11          ## ADD HL, INC (HL), IN and OUT of an address that follows
const T13 = 13          ## LD between A and an address, DJNZ taken
const T14 = 14          ## LD IX,nn, RETN
const T15 = 15          ## ADC and SBC HL, a rotation of (HL), and (IX+d) after its prefix
const T16 = 16          ## CPI and CPD
const T17 = 17          ## CALL
const T18 = 18          ## RLD and RRD
const T19 = 19          ## (IX+d), INC (IX+d) after its prefix
const T20 = 20          ## LD between a pair and an address (ED), BIT of (IX+d)
const T21 = 21          ## a block instruction that repeats
const T23 = 23          ## INC (IX+d)
const T_CB_IX = 23      ## a rotation, RES or SET of (IX+d)
const T_PUSH = 11       ## PUSH, RST, RET with a condition that holds, the NMI
const T_DJNZ_END = 8    ## DJNZ not taken
const T_HL_NN = 16      ## LD between HL and an address
const T_BLOCK = 16      ## LDI, LDD, and the input and output ones
const T_IO_C = 12       ## IN and OUT by BC
const T_EX_SP = 19      ## EX (SP),HL
const T_LD_IX_N = 15    ## LD (IX+d),n after its prefix
const T_IRQ = 13        ## an interrupt in modes 0 and 1
const T_IRQ2 = 19       ## and in mode 2
