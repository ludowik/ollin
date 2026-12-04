"""Builds docs/samples/zx81/z80_cases.bin: a few single-instruction cases for every opcode of the Z80, taken from the SingleStepTests/z80 project
(github.com/SingleStepTests/z80, directory v1: for each instruction, 1000 cases made by an independent, hardware-accurate model, with the state of
the processor before and after, the memory it touched, the ports it used and one entry for each T-state it took).

Run by hand, from the repository root (it needs the network):  python3 -I tools/gen_z80_cases.py
The downloaded files are only parsed as JSON; nothing in them is executed.

The file is a sequence of records, all numbers little-endian:
    state of the processor before  (33 bytes)  a f b c d e h l  i r  pc sp ix iy  af' bc' de' hl'  wz  iff1 iff2 im ei  q
    memory before                  count (u8), then count times: address (u16), value (u8)
    state of the processor after   (33 bytes, the same layout)
    memory after                   count (u8), then count times: address (u16), value (u8)
    ports                          count (u8), then count times: address (u16), value (u8), direction (u8: 0 read, 1 write)
    T-states                       u8
"""
import json
import os
import struct
import sys
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BASE = "https://raw.githubusercontent.com/SingleStepTests/z80/main/v1/"
OUT = os.path.join(ROOT, "docs", "samples", "zx81", "z80_cases.bin")

PREFIXES = (0xCB, 0xDD, 0xED, 0xFD)


def names():
    for op in range(256):
        if op not in PREFIXES:
            yield "%02x" % op, 3
    for op in range(256):
        yield "cb %02x" % op, 3
    for op in range(256):
        yield "ed %02x" % op, 3
    for op in range(256):
        yield "dd %02x" % op, 2
    for op in range(256):
        yield "fd %02x" % op, 2
    for op in range(256):
        yield "dd cb __ %02x" % op, 2
    for op in range(256):
        yield "fd cb __ %02x" % op, 2


def fetch(arg):
    name, keep = arg
    url = BASE + urllib.parse.quote(name) + ".json"
    try:
        with urllib.request.urlopen(url, timeout=60) as r:
            return name, json.loads(r.read())[:keep]
    except urllib.error.HTTPError as e:
        if e.code == 404:
            return name, None
        raise


def state(s):
    return struct.pack(
        "<8B2B4H4HH4BB",
        s["a"], s["f"], s["b"], s["c"], s["d"], s["e"], s["h"], s["l"],
        s["i"], s["r"],
        s["pc"], s["sp"], s["ix"], s["iy"],
        s["af_"], s["bc_"], s["de_"], s["hl_"],
        s["wz"],
        s["iff1"], s["iff2"], s["im"], s["ei"],
        s["q"],
    )


def ram(entries):
    out = bytes([len(entries)])
    for a, v in entries:
        out += struct.pack("<HB", a, v)
    return out


def record(t):
    out = state(t["initial"]) + ram(t["initial"]["ram"])
    out += state(t["final"]) + ram(t["final"]["ram"])
    ports = t.get("ports", [])
    out += bytes([len(ports)])
    for a, v, d in ports:
        out += struct.pack("<HBB", a, v, 0 if d == "r" else 1)
    out += bytes([len(t["cycles"])])
    return out


def main():
    wanted = list(names())
    data = {}
    with ThreadPoolExecutor(8) as pool:
        for name, tests in pool.map(fetch, wanted):
            if tests is not None:
                data[name] = tests
    blob = b""
    count = 0
    for name, k in wanted:
        for t in data.get(name, []):
            blob += record(t)
            count += 1
    with open(OUT, "wb") as f:
        f.write(blob)
    print("%d cases from %d instructions, %d bytes" % (count, len(data), len(blob)))


main()
