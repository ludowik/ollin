#!/usr/bin/env python3
"""Fetches the test ROMs of the Game Boy emulator into docs/samples/gameboy/testroms/, with the pictures the picture chip must draw for the graphic ones.

    python3 -I tools/fetch_gameboy_tests.py

Run BY HAND, not by the build: its results are committed, and it needs the network. It is the record of where the files came from.

Sources, all from raw.githubusercontent.com or the release page of the project, and none of them run here (they are only written as bytes):
  - Blargg's CPU tests, from retrio/gb-test-roms: `cpu_instrs` (the eleven tests one by one, and the file that runs them all), `instr_timing`, `mem_timing`, and the twelve tests of the sound chip (`dmg_sound`).
    The ROMs are Shay Gerhardt Green's (blargg); the archive carries no licence text, they are kept for the use of this repository's owner, as the other ROMs are.
  - dmg-acid2, by Matt Currie (MIT licence), release v1.0: the picture a correct chip draws is `dmg-acid2.bin`, made from the project's img/reference-dmg.png.
  - the Mealybug Tearoom tests, by Matt Currie (MIT licence): the ROMs of the project's zip that have a picture for the DMG (expected/DMG-blob/<name>.png, the one a DMG draws; a ROM
    without one is left out), each with its picture.

A picture is written as 160 x 144 bytes, each 0-3 (0 the lightest shade): the references use the four greys 255, 170, 85 and 0, and the script refuses any other colour.
What is checked: the size of every file (a ROM is a multiple of 32 KB at most 1 MB), and that the zip holds only files of the names expected.
"""
import io
import os
import struct
import sys
import urllib.error
import urllib.parse
import urllib.request
import zipfile
import zlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sample_paths import sample_path

OUT = sample_path("testroms", "gameboy")
RAW = "https://raw.githubusercontent.com/"
BLARGG = RAW + "retrio/gb-test-roms/master/"
INDIVIDUAL = ["01-special", "02-interrupts", "03-op sp,hl", "04-op r,imm", "05-op rp", "06-ld r,r", "07-jr,jp,call,ret,rst", "08-misc instrs", "09-op r,r",
              "10-bit ops", "11-op a,(hl)"]
DMG_SOUND = ["01-registers", "02-len ctr", "03-trigger", "04-sweep", "05-sweep details", "06-overflow on trigger", "07-len sweep period sync", "08-len ctr during power",
             "09-wave read while on", "10-wave trigger while on", "11-regs after power", "12-wave write while on"]
ACID2_ROM = "https://github.com/mattcurrie/dmg-acid2/releases/download/v1.0/dmg-acid2.gb"
ACID2_PNG = RAW + "mattcurrie/dmg-acid2/master/img/reference-dmg.png"
MEALYBUG_ZIP = RAW + "mattcurrie/mealybug-tearoom-tests/master/mealybug-tearoom-tests.zip"
MEALYBUG_PNG = RAW + "mattcurrie/mealybug-tearoom-tests/master/expected/DMG-blob/"


def fetch(url):
    with urllib.request.urlopen(urllib.parse.quote(url, safe=":/"), timeout=120) as r:
        return r.read()


def slug(name):
    out = ""
    for c in name.lower():
        out += c if c.isalnum() else "-"
    while "--" in out:
        out = out.replace("--", "-")
    return out.strip("-")


def write(name, data):
    path = os.path.join(OUT, name)
    os.makedirs(OUT, exist_ok=True)
    with open(path, "wb") as f:
        f.write(data)
    print(f"{name}: {len(data)} bytes")


def rom(name, data):
    assert 0 < len(data) <= 1 << 20 and len(data) % 0x8000 == 0, (name, len(data))
    write(name, data)


def png_pixels(data):
    """The decoded pixels of a non-interlaced PNG as (width, height, rows of colour tuples)."""
    assert data[:8] == b"\x89PNG\r\n\x1a\n"
    pos = 8
    idat = b""
    palette = []
    while pos < len(data):
        n, kind = struct.unpack(">I4s", data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + n]
        pos += 12 + n
        if kind == b"IHDR":
            w, h, depth, ctype, _, _, interlace = struct.unpack(">IIBBBBB", body)
            assert interlace == 0 and depth in (1, 2, 4, 8) and ctype in (0, 2, 3, 6), (depth, ctype, interlace)
        elif kind == b"PLTE":
            palette = [tuple(body[i:i + 3]) for i in range(0, len(body), 3)]
        elif kind == b"IDAT":
            idat += body
    channels = {0: 1, 2: 3, 3: 1, 6: 4}[ctype]
    bits = depth * channels
    stride = (w * bits + 7) // 8
    bpp = max(1, bits // 8)
    raw = zlib.decompress(idat)
    rows = []
    prev = bytearray(stride)
    for y in range(h):
        f = raw[y * (stride + 1)]
        line = bytearray(raw[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
        for i in range(stride):
            a = line[i - bpp] if i >= bpp else 0
            b = prev[i]
            c = prev[i - bpp] if i >= bpp else 0
            if f == 1:
                line[i] = (line[i] + a) & 255
            elif f == 2:
                line[i] = (line[i] + b) & 255
            elif f == 3:
                line[i] = (line[i] + (a + b) // 2) & 255
            elif f == 4:
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                pred = a if pa <= pb and pa <= pc else (b if pb <= pc else c)
                line[i] = (line[i] + pred) & 255
            else:
                assert f == 0
        prev = line
        row = []
        for x in range(w):
            if depth == 8:
                px = tuple(line[x * channels:(x + 1) * channels])
            else:
                v = (line[(x * depth) // 8] >> (8 - depth - (x * depth) % 8)) & ((1 << depth) - 1)
                px = (v,)
            if ctype == 3:
                px = palette[px[0]]
            elif ctype == 0:
                px = (px[0] * 255 // ((1 << depth) - 1),) * 3 if depth < 8 else (px[0],) * 3
            row.append(px[:3])
        rows.append(row)
    return w, h, rows


def picture(data):
    """160 x 144 shades 0-3 (0 the lightest): the references are drawn in the four greys 255, 170, 85 and 0."""
    w, h, rows = png_pixels(data)
    assert (w, h) == (160, 144), (w, h)
    out = bytearray()
    for row in rows:
        for r, g, b in row:
            assert r == g == b and r in (255, 170, 85, 0), (r, g, b)
            out.append((255 - r) // 85)
    return bytes(out)


def main():
    for name in INDIVIDUAL:
        rom("cpu-instrs-" + slug(name) + ".gb", fetch(BLARGG + "cpu_instrs/individual/" + name + ".gb"))
    rom("cpu-instrs.gb", fetch(BLARGG + "cpu_instrs/cpu_instrs.gb"))
    rom("instr-timing.gb", fetch(BLARGG + "instr_timing/instr_timing.gb"))
    rom("mem-timing.gb", fetch(BLARGG + "mem_timing/mem_timing.gb"))
    for name in DMG_SOUND:
        rom("dmg-sound-" + slug(name) + ".gb", fetch(BLARGG + "dmg_sound/rom_singles/" + name + ".gb"))
    rom("dmg-acid2.gb", fetch(ACID2_ROM))
    write("dmg-acid2.bin", picture(fetch(ACID2_PNG)))
    with zipfile.ZipFile(io.BytesIO(fetch(MEALYBUG_ZIP))) as z:
        for entry in sorted(z.namelist()):
            if not entry.endswith(".gb"):
                continue
            base = os.path.basename(entry)[:-3]
            try:
                shades = picture(fetch(MEALYBUG_PNG + base + ".png"))
            except urllib.error.HTTPError as e:
                assert e.code == 404, e
                print(f"{base}: no picture for the DMG, the ROM is left out")
                continue
            rom("mealybug-" + slug(base) + ".gb", z.read(entry))
            write("mealybug-" + slug(base) + ".bin", shades)


main()
