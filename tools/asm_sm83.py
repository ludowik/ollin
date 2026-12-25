"""A small assembler for the SM83, the processor of the Game Boy, for the boot ROM written here: docs/samples/gameboy/roms/boot.asm, made into the boot.rom beside it.

    python3 tools/asm_sm83.py docs/samples/gameboy/roms/boot.asm

It knows every instruction but `ld hl,sp+n`, `add sp,n`, `ld [nn],sp` and `rst`. The lines, the names and the data are those of asmlib.py, and

    row "..##.."    a line of a picture, a dot of it dark; the eighth gives the tiles of the eight, one bit a dot
"""
import re

from asmlib import Assembler, Refused, main

ALONE = {"nop": 0x00, "rlca": 0x07, "rrca": 0x0F, "rla": 0x17, "rra": 0x1F, "daa": 0x27, "cpl": 0x2F, "scf": 0x37, "ccf": 0x3F, "halt": 0x76, "ret": 0xC9, "reti": 0xD9,
         "di": 0xF3, "ei": 0xFB}
REG = {"b": 0, "c": 1, "d": 2, "e": 3, "h": 4, "l": 5, "[hl]": 6, "a": 7}
PAIR = {"bc": 0, "de": 1, "hl": 2, "sp": 3}
STACK_PAIR = {"bc": 0, "de": 1, "hl": 2, "af": 3}
AT_PAIR = {"[bc]": 0, "[de]": 1, "[hl+]": 2, "[hl-]": 3}
CONDITION = {"nz": 0, "z": 1, "nc": 2, "c": 3}
ALU = {"add": 0, "adc": 1, "sub": 2, "sbc": 3, "and": 4, "xor": 5, "or": 6, "cp": 7}
SHIFT = {"rlc": 0, "rrc": 1, "rl": 2, "rr": 3, "sla": 4, "sra": 5, "swap": 6, "srl": 7}
BIT = {"bit": 1, "res": 2, "set": 3}
JUMP = {"jp": (0xC3, 0xC2), "call": (0xCD, 0xC4)}


class AsmSm83(Assembler):
    def __init__(self):
        super().__init__()
        self.rows = []

    def byte(self, text):
        return self.number(self.value(text), 1)

    def word(self, text):
        return self.number(self.value(text), 2)[::-1]

    def picture(self, operand):
        row = operand.strip('"')
        if not re.fullmatch(r"([.#]{8})+", row) or (self.rows and len(row) != len(self.rows[0])):
            raise Refused("not a row of tiles: " + operand)
        self.rows.append(row)
        if len(self.rows) < 8:
            return b""
        rows, self.rows = self.rows, []
        return bytes(int(r[x:x + 8].replace("#", "1").replace(".", "0"), 2) for x in range(0, len(row), 8) for r in rows)

    def load(self, to, source):
        if to in REG and source in REG and not to == source == "[hl]":
            return bytes([0x40 | REG[to] << 3 | REG[source]])
        if to in AT_PAIR and source == "a":
            return bytes([0x02 | AT_PAIR[to] << 4])
        if to == "a" and source in AT_PAIR:
            return bytes([0x0A | AT_PAIR[source] << 4])
        if to == "sp" and source == "hl":
            return bytes([0xF9])
        if to in PAIR:
            return bytes([0x01 | PAIR[to] << 4]) + self.word(source)
        if to == "a" and source.startswith("["):
            return bytes([0xFA]) + self.word(source.strip("[]"))
        if to.startswith("[") and to not in REG and source == "a":
            return bytes([0xEA]) + self.word(to.strip("[]"))
        if to in REG:
            return bytes([0x06 | REG[to] << 3]) + self.byte(source)
        raise Refused("not a load: ld %s,%s" % (to, source))

    def high_load(self, to, source):
        """The page FF00: ldh [n],a and ldh a,[n], n being the low byte or C."""
        if "a" not in (to, source):
            raise Refused("not a load: ldh %s,%s" % (to, source))
        code, place = (0xE0, to) if source == "a" else (0xF0, source)
        if place == "[c]":
            return bytes([code | 2])
        return bytes([code]) + self.byte(place.strip("[]"))

    def relative(self, target):
        return self.number(self.value(target) - self.here - 2, 1, True)

    def instruction(self, op, operand):
        if op == "row":
            return self.picture(operand)
        args = [a.strip() for a in operand.split(",")] if operand else []
        if op in ALONE and not args:
            return bytes([ALONE[op]])
        if op == "stop":
            return bytes([0x10, 0x00])
        if op == "ld":
            return self.load(*args)
        if op == "ldh":
            return self.high_load(*args)
        if op == "add" and args[0] == "hl":
            return bytes([0x09 | PAIR[args[1]] << 4])
        if op in ALU:
            source = args[-1]
            if source in REG:
                return bytes([0x80 | ALU[op] << 3 | REG[source]])
            return bytes([0xC6 | ALU[op] << 3]) + self.byte(source)
        if op in ("inc", "dec"):
            down = op == "dec"
            if args[0] in PAIR:
                return bytes([(0x0B if down else 0x03) | PAIR[args[0]] << 4])
            return bytes([(0x05 if down else 0x04) | REG[args[0]] << 3])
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
        if op in SHIFT:
            return bytes([0xCB, SHIFT[op] << 3 | REG[args[0]]])
        if op in BIT:
            n = self.value(args[0])
            if not 0 <= n <= 7:
                raise Refused("a bit is 0 to 7: " + args[0])
            return bytes([0xCB, BIT[op] << 6 | n << 3 | REG[args[1]]])
        raise Refused("unknown instruction: " + op)


if __name__ == "__main__":
    main(AsmSm83, ".rom")
