"""A small assembler for the Z80, for the programs written here for the ColecoVision, docs/samples/colecovision/programs/ollin.asm, made into the .col beside it, and for the
Amstrad CPC (cpc_disk.py).

    python3 tools/asm_z80.py docs/samples/colecovision/programs/ollin.asm docs/samples/colecovision/programs/ollin.col

It knows the instructions these programs use: not those of IX and IY, nor most of the ED page. The lines, the names and the data are those of asmlib.py, and

    dw 1,2          words, the low byte first

What the Game Boy's processor has in common with the Z80 is in `Z80Family`, which asm_sm83.py completes; memory is written (hl) here and [hl] there.
"""
from asmlib import Assembler, Refused, main

ALONE = {"nop": 0x00, "rlca": 0x07, "rrca": 0x0F, "rla": 0x17, "rra": 0x1F, "daa": 0x27, "cpl": 0x2F, "scf": 0x37, "ccf": 0x3F, "halt": 0x76, "ret": 0xC9, "di": 0xF3, "ei": 0xFB}
PAIR = {"bc": 0, "de": 1, "hl": 2, "sp": 3}
STACK_PAIR = {"bc": 0, "de": 1, "hl": 2, "af": 3}
CONDITION = {"nz": 0, "z": 1, "nc": 2, "c": 3}
ALU = {"add": 0, "adc": 1, "sub": 2, "sbc": 3, "and": 4, "xor": 5, "or": 6, "cp": 7}
SHIFT = {"rlc": 0, "rrc": 1, "rl": 2, "rr": 3, "sla": 4, "sra": 5, "srl": 7}
BIT = {"bit": 1, "res": 2, "set": 3}
ONE_OPERAND = {"inc", "dec", "push", "pop", "ret", "djnz", "swap", *SHIFT}      # the others have two, at most
JUMP = {"jp": (0xC3, 0xC2), "call": (0xCD, 0xC4)}


class Z80Family(Assembler):
    brackets = "()"
    alone = ALONE
    shift = SHIFT
    at_pair = {}            # the pairs that point to the byte A is loaded from or stored to
    absolute = (0, 0)       # the opcodes of A stored at an address, and loaded from one
    stores_hl = False       # whether HL can be stored at an address

    def __init__(self):
        super().__init__()
        self.at_hl = self.brackets[0] + "hl" + self.brackets[1]
        self.reg = {"b": 0, "c": 1, "d": 2, "e": 3, "h": 4, "l": 5, self.at_hl: 6, "a": 7}

    def plain(self, text):
        """The value of an operand that is a number: one in brackets would be the memory there, which the instruction does not take."""
        if self.in_memory(text) is not None:
            raise Refused("no memory here: " + text)
        return self.value(text)

    def byte(self, text):
        return self.number(self.plain(text), 1)

    def word(self, text):
        return self.number(self.plain(text), 2)[::-1]

    def in_memory(self, text):
        """What is between the brackets, None when there are none. An address is taken in the Z80's too, for a source the two processors share."""
        return text[1:-1] if text[0] + text[-1] in (self.brackets, "()") else None

    def load(self, to, source):
        if to in self.reg and source in self.reg and not to == source == self.at_hl:
            return bytes([0x40 | self.reg[to] << 3 | self.reg[source]])
        if to in self.at_pair and source == "a":
            return bytes([0x02 | self.at_pair[to] << 4])
        if to == "a" and source in self.at_pair:
            return bytes([0x0A | self.at_pair[source] << 4])
        if to == "sp" and source == "hl":
            return bytes([0xF9])
        if to == "a" and self.in_memory(source):
            return bytes([self.absolute[1]]) + self.word(self.in_memory(source))
        if self.in_memory(to) and to != self.at_hl and source == "a":
            return bytes([self.absolute[0]]) + self.word(self.in_memory(to))
        if self.in_memory(to) and to != self.at_hl and source == "hl" and self.stores_hl:
            return bytes([0x22]) + self.word(self.in_memory(to))
        if to in PAIR and not self.in_memory(source):
            return bytes([0x01 | PAIR[to] << 4]) + self.word(source)
        if to in self.reg:
            return bytes([0x06 | self.reg[to] << 3]) + self.byte(source)
        raise Refused("not a load: ld %s,%s" % (to, source))

    def own(self, op, args):
        """The instructions of the one processor, None for the others."""
        return None

    def instruction(self, op, operand):
        if op == "dw":
            return b"".join(self.word(v) for v in operand.split(","))
        args = [a.strip() for a in operand.split(",")] if operand else []
        if len(args) > (1 if op in ONE_OPERAND else 2):
            raise Refused("too many operands: %s %s" % (op, operand))
        code = self.own(op, args)
        if code is not None:
            return code
        if op in self.alone and not args:
            return bytes([self.alone[op]])
        if op == "ld":
            return self.load(*args)
        if op == "add" and args[0] == "hl":
            return bytes([0x09 | PAIR[args[1]] << 4])
        if op in ALU:
            if len(args) == 2 and args[0] != "a":
                raise Refused("not a sum the processor makes: %s %s" % (op, operand))
            source = args[-1]
            if source in self.reg:
                return bytes([0x80 | ALU[op] << 3 | self.reg[source]])
            return bytes([0xC6 | ALU[op] << 3]) + self.byte(source)
        if op in ("inc", "dec"):
            down = op == "dec"
            if args[0] in PAIR:
                return bytes([(0x0B if down else 0x03) | PAIR[args[0]] << 4])
            return bytes([(0x05 if down else 0x04) | self.reg[args[0]] << 3])
        if op in ("push", "pop"):
            return bytes([(0xC5 if op == "push" else 0xC1) | STACK_PAIR[args[0]] << 4])
        if op == "jr":
            if len(args) == 1:
                return bytes([0x18]) + self.relative(args[0])
            return bytes([0x20 | CONDITION[args[0]] << 3]) + self.relative(args[1])
        if op == "jp" and args == ["hl"]:
            return bytes([0xE9])
        if op in JUMP:
            always, when = JUMP[op]
            if len(args) == 1:
                return bytes([always]) + self.word(args[0])
            return bytes([when | CONDITION[args[0]] << 3]) + self.word(args[1])
        if op == "ret":
            return bytes([0xC0 | CONDITION[args[0]] << 3])
        if op in self.shift:
            return bytes([0xCB, self.shift[op] << 3 | self.reg[args[0]]])
        if op in BIT:
            n = self.value(args[0])
            if not 0 <= n <= 7:
                raise Refused("a bit is 0 to 7: " + args[0])
            return bytes([0xCB, BIT[op] << 6 | n << 3 | self.reg[args[1]]])
        raise Refused("unknown instruction: " + op)


class AsmZ80(Z80Family):
    absolute = (0x32, 0x3A)
    stores_hl = True

    def register(self, name):
        if name == self.at_hl:
            raise Refused("a port is read and written through a register")
        return self.reg[name]

    def own(self, op, args):
        if op == "djnz":
            return bytes([0x10]) + self.relative(args[0])
        if op == "out" and args[0] == "(c)" and args[1] in self.reg:
            return bytes([0xED, 0x41 | self.register(args[1]) << 3])
        if op == "in" and args[1] == "(c)":
            return bytes([0xED, 0x40 | self.register(args[0]) << 3])
        if op == "out" and args[1] == "a":
            return bytes([0xD3]) + self.byte(self.in_memory(args[0]))
        if op == "in" and args[0] == "a":
            return bytes([0xDB]) + self.byte(self.in_memory(args[1]))
        if op == "retn" and not args:
            return bytes([0xED, 0x45])
        return None


if __name__ == "__main__":
    main(AsmZ80)
