"""What the small assemblers of tools/ share (asm6809.py, asm_z80.py, asm_sm83.py): the lines, the names, the expressions and the data. A processor is an `Assembler` with its `instruction`.

A line is "label: instruction operand ; comment". A name stands for the address of its line, or for a value with `name equ value`; an operand is numbers ($ for hexadecimal), names and Python's
operators. What is not known is refused, with the number of the line.

    fcb 1,2     bytes           fcc "text"   the characters of a text
    sines 127   a turn of 256 signed sines of that amplitude
    row "..##.."    a line of a picture, a dot of it dark; the eighth gives the tiles of the eight, one bit a dot
    include "file"  the lines of that file, found from the one that names it
    org $8000   where the first byte goes, 0 without it
    pad $FE     zeros up to that address
"""
import math
import os
import re
import sys


class Refused(Exception):
    pass


class Assembler:
    def __init__(self):
        self.names = {}
        self.rows = []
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

    def relative(self, target):
        """The distance of a short branch, an instruction of two bytes."""
        return self.number(self.value(target) - self.here - 2, 1, True)

    def picture(self, operand):
        row = operand.strip('"')
        if not re.fullmatch(r"([.#]{8})+", row) or (self.rows and len(row) != len(self.rows[0])):
            raise Refused("not a row of tiles: " + operand)
        self.rows.append(row)
        if len(self.rows) < 8:
            return b""
        rows, self.rows = self.rows, []
        return bytes(int(r[x:x + 8].replace("#", "1").replace(".", "0"), 2) for x in range(0, len(row), 8) for r in rows)

    def data(self, op, operand):
        """The bytes of a line of data, None when `op` is not one."""
        if op == "fcb":
            return b"".join(self.number(self.value(v), 1) for v in operand.split(","))
        if op == "fcc":
            if not re.fullmatch(r'"[^"]*"', operand):
                raise Refused("not a text between quotes, without a semicolon: " + operand)
            return operand[1:-1].encode("ascii")
        if op == "sines":
            size = self.value(operand)
            return bytes(round(size * math.sin(i * math.tau / 256)) & 0xFF for i in range(256))
        if op == "row":
            return self.picture(operand)
        if op == "pad":
            size = self.value(operand) - self.here
            if size < 0:
                raise Refused("%d bytes too many before $%X" % (-size, self.here + size))
            return bytes(size)
        return None

    def run(self, lines):
        out = b""
        self.start = 0
        for path, number, line in lines:
            try:
                text = re.sub(r";.*", "", line).strip()
                named = re.match(r"(\w+)\s+equ\s+(.+)", text)
                if named:
                    self.names[named[1]] = self.value(named[2])
                    continue
                label = re.match(r"(\w+):\s*", text)
                self.here = self.start + len(out)
                if label:
                    if not self.final and label[1] in self.names:
                        raise Refused("named twice: " + label[1])
                    self.names[label[1]] = self.here
                    text = text[label.end():]
                if text:
                    op, _, operand = text.partition(" ")
                    op, operand = op.lower(), operand.strip()
                    if op == "org":
                        if out:
                            raise Refused("org comes before the first byte")
                        self.start = self.value(operand)
                        continue
                    if self.rows and op != "row":
                        raise Refused("the picture before this has not a multiple of 8 rows")
                    data = self.data(op, operand)
                    out += self.instruction(op, operand) if data is None else data
            except (Refused, KeyError, IndexError, TypeError, ValueError, SyntaxError) as e:
                sys.exit("%s:%d: %s" % (path, number, e))
        if self.rows:
            sys.exit("%s: the last picture has not a multiple of 8 rows" % path)
        return out


def source(path):
    """The lines of a program, each with its file and its number."""
    lines = []
    with open(path) as f:
        for number, line in enumerate(f.read().splitlines(), 1):
            other = re.match(r'\s*include\s+"(.+)"', line)
            if other:
                lines += source(os.path.join(os.path.dirname(path), other[1]))
            else:
                lines.append((path, number, line))
    return lines


def assemble(kind, path, wrap=None):
    """The bytes of the program at `path`, by the assembler `kind`; `wrap(path, assembler, bytes)` gives what to make of them."""
    lines = source(path)
    assembler = kind()
    assembler.run(lines)
    assembler.final = True
    code = assembler.run(lines)
    return wrap(path, assembler, code) if wrap else code


def main(kind, wrap=None):
    """The command line of a tool."""
    if len(sys.argv) != 3 or not sys.argv[1].endswith(".asm"):
        sys.exit("usage: python3 %s <file.asm> <the file to make>" % sys.argv[0])
    try:
        code = assemble(kind, sys.argv[1], wrap)
    except Refused as e:
        sys.exit("%s: %s" % (sys.argv[1], e))
    with open(sys.argv[2], "wb") as f:
        f.write(code)
    print("wrote", sys.argv[2], len(code), "bytes")
