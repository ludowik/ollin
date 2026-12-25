"""What the small assemblers of tools/ share (asm6809.py, asm_sm83.py): the lines, the names, the expressions and the data. A processor is an `Assembler` with its `instruction`.

A line is "label: instruction operand ; comment". A name stands for the address of its line, or for a value with `name equ value`; an operand is numbers ($ for hexadecimal), names and Python's
operators. What is not known is refused, with the number of the line.

    fcb 1,2     bytes           fcc "text"   the characters of a text
    sines 127   a turn of 256 signed sines of that amplitude
    pad $FE     zeros up to that address
"""
import math
import re
import sys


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

    def data(self, op, operand):
        """The bytes of a line of data, None when `op` is not one."""
        if op == "fcb":
            return b"".join(self.number(self.value(v), 1) for v in operand.split(","))
        if op == "fcc":
            return operand.strip('"').encode("ascii")
        if op == "sines":
            size = self.value(operand)
            return bytes(round(size * math.sin(i * math.tau / 256)) & 0xFF for i in range(256))
        if op == "pad":
            size = self.value(operand) - self.here
            if size < 0:
                raise Refused("%d bytes too many before $%X" % (-size, self.here + size))
            return bytes(size)
        return None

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
                    op, operand = op.lower(), operand.strip()
                    data = self.data(op, operand)
                    out += self.instruction(op, operand) if data is None else data
            except (Refused, KeyError, IndexError, TypeError, ValueError, SyntaxError) as e:
                sys.exit("%s:%d: %s" % (path, number, e))
        return out


def assemble(kind, path):
    """The bytes of the program at `path`, by the assembler `kind`."""
    with open(path) as f:
        lines = f.read().splitlines()
    assembler = kind()
    assembler.run(lines, path)
    assembler.final = True
    return assembler.run(lines, path)


def main(kind, extension):
    """The command line of a tool: the file made is beside the source, with that extension."""
    if len(sys.argv) != 2 or not sys.argv[1].endswith(".asm"):
        sys.exit("usage: python3 %s <file.asm>" % sys.argv[0])
    code = assemble(kind, sys.argv[1])
    target = sys.argv[1][:-4] + extension
    with open(target, "wb") as f:
        f.write(code)
    print("wrote", target, len(code), "bytes")
