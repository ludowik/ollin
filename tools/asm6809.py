"""A small assembler for the Motorola 6809, for the Vectrex cartridges written here: docs/samples/vectrex/programs/*.asm, each made into the .bin beside it.

    python3 tools/asm6809.py docs/samples/vectrex/programs/ollin.asm

It knows the instructions and the addressing modes those programs use, and refuses the rest with the number of the line: no indirect addressing, no macro. A line is
"label: instruction operand ; comment". A name stands for the address of its line, or for a value with `name equ value`; an operand is numbers ($ for hexadecimal), names and Python's
operators. An address is written on two bytes, or on one (in the page of DP) after a "<". The branches have the short form, or the long one with their name in "l" (lbra).

    fcb 1,2     bytes           fcc "text"   the characters of a text
    fdb 1,2     words           sines 127    a turn of 256 signed sines of that amplitude
"""
import math
import re
import sys

INHERENT = {"nop": 0x12, "rts": 0x39, "abx": 0x3A, "mul": 0x3D, "sex": 0x1D, "daa": 0x19}
FOR_A_B = {"neg": 0x0, "com": 0x3, "lsr": 0x4, "ror": 0x6, "asr": 0x7, "lsl": 0x8, "rol": 0x9, "dec": 0xA, "inc": 0xC, "tst": 0xD, "clr": 0xF}
ON_MEMORY = dict(FOR_A_B, jmp=0xE)
BRANCHES = {"bra": 0x20, "bhi": 0x22, "bls": 0x23, "bcc": 0x24, "bcs": 0x25, "bne": 0x26, "beq": 0x27, "bvc": 0x28, "bvs": 0x29, "bpl": 0x2A, "bmi": 0x2B,
            "bge": 0x2C, "blt": 0x2D, "bgt": 0x2E, "ble": 0x2F}
# The opcode with an immediate operand, and the size of the operand; the other modes are 10, 20 and 30 further.
WITH_OPERAND = {"suba": (0x80, 1), "cmpa": (0x81, 1), "subd": (0x83, 2), "anda": (0x84, 1), "bita": (0x85, 1), "lda": (0x86, 1), "eora": (0x88, 1), "adca": (0x89, 1),
                "ora": (0x8A, 1), "adda": (0x8B, 1), "cmpx": (0x8C, 2), "ldx": (0x8E, 2), "subb": (0xC0, 1), "cmpb": (0xC1, 1), "addd": (0xC3, 2), "andb": (0xC4, 1),
                "bitb": (0xC5, 1), "ldb": (0xC6, 1), "eorb": (0xC8, 1), "adcb": (0xC9, 1), "orb": (0xCA, 1), "addb": (0xCB, 1), "ldd": (0xCC, 2), "ldu": (0xCE, 2),
                "ldy": (0x108E, 2), "lds": (0x10CE, 2), "cmpy": (0x108C, 2), "cmpd": (0x1083, 2)}
STORES = {"sta": 0x87, "jsr": 0x8D, "stx": 0x8F, "stb": 0xC7, "std": 0xCD, "stu": 0xCF, "sty": 0x108F}
LEA = {"leax": 0x30, "leay": 0x31, "leas": 0x32, "leau": 0x33}
STACK = {"pshs": 0x34, "puls": 0x35, "pshu": 0x36, "pulu": 0x37}
STACK_BIT = {"cc": 1, "a": 2, "b": 4, "d": 6, "dp": 8, "x": 0x10, "y": 0x20, "u": 0x40, "s": 0x40, "pc": 0x80}
PAIR_CODE = {"d": 0, "x": 1, "y": 2, "u": 3, "s": 4, "pc": 5, "a": 8, "b": 9, "cc": 10, "dp": 11}
INDEX_REG = {"x": 0x00, "y": 0x20, "u": 0x40, "s": 0x60}
INDEX_AUTO = {"+": 0x80, "++": 0x81, "-": 0x82, "--": 0x83}
INDEX_ACC = {"b": 0x85, "a": 0x86, "d": 0x8B}


class Refused(Exception):
    pass


class Assembler:
    def __init__(self):
        self.names = {}
        self.final = False
        self.here = 0

    def value(self, text):
        """The value of an expression; 0 on the first pass for a name that comes later."""
        python = re.sub(r"\$([0-9A-Fa-f]+)", r"0x\1", text.strip())
        if not re.fullmatch(r"[\w\s+\-*/()&|<>]+", python):
            raise Refused("not an expression: " + text)
        unknown = [n for n in re.findall(r"\b[A-Za-z_]\w*", python) if n not in self.names]
        if unknown:
            if self.final:
                raise Refused("unknown name: " + unknown[0])
            return 0
        return int(eval(python, {"__builtins__": {}}, self.names))

    def number(self, n, size, signed=False):
        bits = 8 * size
        if self.final and not -(1 << (bits - 1)) <= n < (1 << (bits - 1 if signed else bits)):
            raise Refused("%d does not fit in %d bits" % (n, bits))
        return (n & ((1 << bits) - 1)).to_bytes(size, "big")

    def opcode(self, code):
        return code.to_bytes(2 if code > 0xFF else 1, "big")

    def indexed(self, operand):
        offset, reg = [t.strip() for t in operand.split(",")]
        auto = reg.strip("xyus")
        reg = reg.strip("+-")
        if reg not in INDEX_REG:
            raise Refused("not an index register: " + reg)
        code = INDEX_REG[reg]
        if auto:
            if offset or auto not in INDEX_AUTO:
                raise Refused("not an addressing mode: " + operand)
            return bytes([INDEX_AUTO[auto] | code])
        if offset == "":
            return bytes([0x84 | code])
        if offset in INDEX_ACC:
            return bytes([INDEX_ACC[offset] | code])
        # One size for both passes, whatever the offset turns out to be.
        return bytes([0x88 | code]) + self.number(self.value(offset), 1, True)

    def memory(self, code, operand):
        """An instruction on the memory, `code` being its opcode with an immediate operand."""
        if "," in operand:
            return self.opcode(code + 0x20) + self.indexed(operand)
        if operand.startswith("<"):
            return self.opcode(code + 0x10) + self.number(self.value(operand[1:]) & 0xFF, 1)
        return self.opcode(code + 0x30) + self.number(self.value(operand), 2)

    def instruction(self, op, operand):
        if op == "fcb":
            return b"".join(self.number(self.value(v), 1) for v in operand.split(","))
        if op == "fdb":
            return b"".join(self.number(self.value(v), 2) for v in operand.split(","))
        if op == "fcc":
            return operand.strip('"').encode("ascii")
        if op == "sines":
            size = self.value(operand)
            return bytes(round(size * math.sin(i * math.tau / 256)) & 0xFF for i in range(256))
        if op in INHERENT:
            return bytes([INHERENT[op]])
        if op[:-1] in FOR_A_B and op[-1] in "ab":
            return bytes([FOR_A_B[op[:-1]] | (0x40 if op[-1] == "a" else 0x50)])
        if op in ON_MEMORY:
            code = ON_MEMORY[op]
            if "," in operand:
                return bytes([0x60 | code]) + self.indexed(operand)
            if operand.startswith("<"):
                return bytes([code]) + self.number(self.value(operand[1:]) & 0xFF, 1)
            return bytes([0x70 | code]) + self.number(self.value(operand), 2)
        if op in BRANCHES:
            return bytes([BRANCHES[op]]) + self.number(self.value(operand) - self.here - 2, 1, True)
        if op == "lbra" or op == "lbsr":
            return bytes([0x16 if op == "lbra" else 0x17]) + self.number((self.value(operand) - self.here - 3) & 0xFFFF, 2)
        if op == "bsr":
            return bytes([0x8D]) + self.number(self.value(operand) - self.here - 2, 1, True)
        if op[:1] == "l" and op[1:] in BRANCHES:
            return bytes([0x10, BRANCHES[op[1:]]]) + self.number((self.value(operand) - self.here - 4) & 0xFFFF, 2)
        if op in WITH_OPERAND:
            code, size = WITH_OPERAND[op]
            if operand.startswith("#"):
                return self.opcode(code) + self.number(self.value(operand[1:]), size)
            return self.memory(code, operand)
        if op in STORES:
            return self.memory(STORES[op], operand)
        if op in LEA:
            return bytes([LEA[op]]) + self.indexed(operand)
        if op in STACK:
            return bytes([STACK[op], sum(STACK_BIT[r.strip()] for r in operand.split(","))])
        if op in ("tfr", "exg"):
            a, b = [PAIR_CODE[r.strip()] for r in operand.split(",")]
            return bytes([0x1F if op == "tfr" else 0x1E, a << 4 | b])
        raise Refused("unknown instruction: " + op)

    def run(self, lines, path):
        out = b""
        for number, line in enumerate(lines, 1):
            try:
                text = re.sub(r";.*", "", line).strip()
                named = re.match(r"(\w+)\s+equ\s+(.+)", text)
                if named:
                    self.names[named[1]] = self.value(named[2])
                    continue
                label = re.match(r"(\w+):\s*", text)
                self.here = len(out)
                if label:
                    if not self.final and label[1] in self.names:
                        raise Refused("named twice: " + label[1])
                    self.names[label[1]] = self.here
                    text = text[label.end():]
                if text:
                    op, _, operand = text.partition(" ")
                    out += self.instruction(op.lower(), operand.strip())
            except (Refused, KeyError, ValueError, SyntaxError) as e:
                sys.exit("%s:%d: %s" % (path, number, e))
        return out


def assemble(path):
    with open(path) as f:
        lines = f.read().splitlines()
    assembler = Assembler()
    assembler.run(lines, path)
    assembler.final = True
    return assembler.run(lines, path)


if __name__ == "__main__":
    if len(sys.argv) != 2 or not sys.argv[1].endswith(".asm"):
        sys.exit("usage: python3 tools/asm6809.py <file.asm>")
    code = assemble(sys.argv[1])
    target = sys.argv[1][:-4] + ".bin"
    with open(target, "wb") as f:
        f.write(code)
    print("wrote", target, len(code), "bytes")
