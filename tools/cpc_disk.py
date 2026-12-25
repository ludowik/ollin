"""Assembles a program for the Amstrad CPC (asm_z80.py) and puts it on a disk, as the only file of it, which RUN"NAME.BIN" loads and starts:

    python3 tools/cpc_disk.py docs/samples/cpc/programs/ollin.asm docs/samples/cpc/programs/ollin.dsk

The disk is in the machine's own "data" format, cut after the last track that is used: 9 sectors of 512 bytes a track, a directory of 2 KB, then blocks of 1 KB.
"""
import os

from asm_z80 import AsmZ80
from asmlib import Refused, main

SECTORS = 9
SECTOR = 512
BLOCK = 1024
DIRECTORY = 2048
EMPTY = 0xE5
MOST = 16 * BLOCK               # what one entry of the directory can hold
BINARY = 2


def header(name, start, size):
    """The 128 bytes that AMSDOS puts before the file."""
    h = bytearray(128)
    h[1:12] = name
    h[18] = BINARY
    h[21:23] = start.to_bytes(2, "little")
    h[23] = 0xFF
    h[24:26] = h[64:66] = size.to_bytes(2, "little")
    h[26:28] = start.to_bytes(2, "little")
    h[67:69] = sum(h[:67]).to_bytes(2, "little")
    return bytes(h)


def entry(name, size):
    """The line of the directory: the name, how many records of 128 bytes the file has, and its blocks, which follow the directory."""
    blocks = -(-size // BLOCK)
    numbers = [DIRECTORY // BLOCK + b for b in range(blocks)]
    return bytes([0]) + name + bytes([0, 0, 0, -(-size // 128)]) + bytes(numbers + [0] * (16 - blocks))


def track(number, data):
    head = bytearray(256)
    head[0:12] = b"Track-Info\r\n"
    head[16] = number
    head[20:24] = bytes([2, SECTORS, 0x4E, EMPTY])
    order = [(s * 5) % SECTORS for s in range(SECTORS)]         # one sector in two, for the machine to have the time to take each
    for place, s in enumerate(order):
        head[24 + 8 * place:32 + 8 * place] = bytes([number, 0, 0xC1 + s, 2, 0, 0, 0, 0])
    return bytes(head) + b"".join(data[s * SECTOR:(s + 1) * SECTOR] for s in order)


def disk(name, start, code):
    file = header(name, start, len(code)) + code
    if len(file) > MOST:
        raise Refused("too long for one entry of the directory: %d bytes" % len(file))
    data = entry(name, len(file)).ljust(DIRECTORY, bytes([EMPTY])) + file
    size = SECTORS * SECTOR
    tracks = -(-len(data) // size)
    data = data.ljust(tracks * size, bytes([EMPTY]))
    head = bytearray(256)
    head[0:34] = b"MV - CPCEMU Disk-File\r\nDisk-Info\r\n"
    head[48:52] = bytes([tracks, 1]) + (256 + size).to_bytes(2, "little")
    return bytes(head) + b"".join(track(t, data[t * size:(t + 1) * size]) for t in range(tracks))


def on_disk(path, assembler, code):
    name = os.path.splitext(os.path.basename(path))[0].upper().encode("ascii")
    return disk(name.ljust(8)[:8] + b"BIN", assembler.start, bytes(code))


if __name__ == "__main__":
    main(AsmZ80, on_disk)
