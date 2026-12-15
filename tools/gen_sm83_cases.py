"""Builds docs/samples/lib/sm83_cases.bin: a few single-instruction cases for every opcode of the Game Boy's SM83 processor, taken from the
SingleStepTests/sm83 project (github.com/SingleStepTests/sm83, directory v1: for each instruction, 1000 cases made by an independent model of
the real chip, with the state of the processor before and after, the memory it touched, and one entry for each machine cycle it took, telling
what the bus did in it).

Run by hand, from the repository root (it needs the network):  python3 -I tools/gen_sm83_cases.py
The downloaded files are only parsed as JSON; nothing in them is executed.

The file is a sequence of records, all numbers little-endian:
    state of the processor before  (14 bytes)  a f b c d e h l  pc sp  ime ie
    memory before                  count (u8), then count times: address (u16), value (u8)
    state of the processor after   (14 bytes, the same layout, but the last byte is `ei`: an EI whose effect is still to come)
    memory after                   count (u8), then count times: address (u16), value (u8)
    machine cycles                 count (u8), then count times: address (u16), value (u8), what the bus did (u8: 0 nothing, 1 read, 2 write)
"""
import json
import os
import struct
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BASE = "https://raw.githubusercontent.com/SingleStepTests/sm83/main/v1/"
OUT = os.path.join(ROOT, "docs", "samples", "lib", "sm83_cases.bin")

KEEP = 3
KINDS = {"---": 0, "r-m": 1, "-wm": 2}


def names():
    for op in range(256):
        if op != 0xCB:
            yield "%02x" % op
    for op in range(256):
        yield "cb %02x" % op


def fetch(name):
    url = BASE + urllib.parse.quote(name) + ".json"
    try:
        with urllib.request.urlopen(url, timeout=60) as r:
            return name, json.loads(r.read())[:KEEP]
    except urllib.error.HTTPError as e:
        if e.code == 404:
            return name, None
        raise


def state(s, last):
    return struct.pack(
        "<8B2HBB",
        s["a"], s["f"], s["b"], s["c"], s["d"], s["e"], s["h"], s["l"],
        s["pc"], s["sp"], s["ime"], s.get(last, 0),
    )


def ram(entries):
    out = bytes([len(entries)])
    for a, v in entries:
        out += struct.pack("<HB", a, v)
    return out


def record(t):
    out = state(t["initial"], "ie") + ram(t["initial"]["ram"])
    out += state(t["final"], "ei") + ram(t["final"]["ram"])
    out += bytes([len(t["cycles"])])
    for cycle in t["cycles"]:
        if cycle is None:
            out += struct.pack("<HBB", 0, 0, 0)
        else:
            out += struct.pack("<HBB", cycle[0], cycle[1], KINDS[cycle[2]])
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
    for name in wanted:
        for t in data.get(name, []):
            blob += record(t)
            count += 1
    with open(OUT, "wb") as f:
        f.write(blob)
    print("%d cases from %d instructions, %d bytes" % (count, len(data), len(blob)))


main()
