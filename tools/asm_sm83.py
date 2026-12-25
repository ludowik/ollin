"""A small assembler for the SM83, the processor of the Game Boy, for the boot ROM and the cartridge written here: docs/samples/gameboy/roms/boot.asm and programs/ollin.asm, each made into the
file beside it.

    python3 tools/asm_sm83.py docs/samples/gameboy/roms/boot.asm docs/samples/gameboy/roms/boot.rom

It knows every instruction but `ld hl,sp+n`, `add sp,n`, `ld [nn],sp` and `rst`. Most of it is that of asm_z80.py, whose data it has too.
"""
from asm_z80 import ALONE, SHIFT, Z80Family
from asmlib import Refused, main


class AsmSm83(Z80Family):
    brackets = "[]"
    alone = dict(ALONE, reti=0xD9)
    shift = dict(SHIFT, swap=6)
    at_pair = {"[bc]": 0, "[de]": 1, "[hl+]": 2, "[hl-]": 3}
    absolute = (0xEA, 0xFA)

    def high_load(self, to, source):
        """The page FF00: ldh [n],a and ldh a,[n], n being the low byte or C."""
        if "a" not in (to, source):
            raise Refused("not a load: ldh %s,%s" % (to, source))
        code, place = (0xE0, to) if source == "a" else (0xF0, source)
        if place == "[c]":
            return bytes([code | 2])
        return bytes([code]) + self.byte(self.in_memory(place))

    def own(self, op, args):
        if op == "ldh":
            return self.high_load(*args)
        if op == "stop":
            return bytes([0x10, 0x00])
        return None


if __name__ == "__main__":
    main(AsmSm83)
