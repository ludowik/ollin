#!/usr/bin/env python3
"""Fetches the ColecoVision BIOS and the whole No-Intro set of cartridges into docs/samples/colecovision/, and writes the list the menu shows.

    python3 -I tools/fetch_colecovision.py

Run BY HAND, not by the build: its results are committed, and it needs the network. It is the record of where the files came from.

Source: the archive.org item `ef_coleco_no-intro_2024-03-17` ("Coleco - ColecoVision (No-Intro 2024-03-17)"), a set of one zip per ROM. The BIOS
is the one entry `[BIOS] ColecoVision (USA, Europe)`: 8,192 bytes, MD5 2c66f5911e5b42b8ebe113403548eee7 and CRC32 3aa93ef3, which are the figures
the emulators publish for the ColecoVision's OS 7 ROM (the script refuses a BIOS that differs). Every other zip is a cartridge.

These files are other people's: the BIOS is Coleco's and the cartridges belong to their publishers. They are in this repository because its owner
chose to have the original ROMs, as for the other emulators, and nothing says that they may be redistributed.

What is checked: each zip's SHA-1 against the one archive.org lists for it, that it holds exactly one file of at most 64 KB, and the BIOS's MD5 and
CRC32. The files are only read as bytes and never run. File names are made of lower-case letters, digits and dashes (the web app finds the files a program
names by a pattern that stops at a space or a quote), from the No-Intro name, which tells the region and the state of the dump: `zaxxon-usa-europe.col`.
"""
import hashlib
import io
import json
import os
import re
import sys
import urllib.parse
import urllib.request
import zipfile
from concurrent.futures import ThreadPoolExecutor

ITEM = "ef_coleco_no-intro_2024-03-17"
BASE = "https://archive.org/download/" + ITEM + "/"
META = "https://archive.org/metadata/" + ITEM
BIOS_ENTRY = "[BIOS] ColecoVision (USA, Europe).zip"
BIOS_MD5 = "2c66f5911e5b42b8ebe113403548eee7"
BIOS_CRC = 0x3AA93EF3
MAX_ROM = 64 * 1024

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "docs", "samples", "colecovision")
REGION_TAGS = {"USA", "Europe", "USA, Europe", "Canada", "Brazil", "Taiwan"}
LANG_TAG = re.compile(r"^(En|Fr|De|Es|It)([,-][A-Za-z-]+)*$")
TESTS = {"ColecoVision Monitor Test", "Final Test Cartridge", "Super Controller Tester"}

GROUPS = ["Games", "Prototypes and betas", "Demos and programs", "Unlicensed", "Tests"]


def fetch(url):
    with urllib.request.urlopen(url, timeout=120) as r:
        return r.read()


def split_name(name):
    """'Zaxxon (USA, Europe)' -> ('Zaxxon', ['USA, Europe'])."""
    m = re.match(r"^(.*?)((?: \([^)]*\))*)$", name)
    title = m.group(1)
    tags = re.findall(r"\(([^)]*)\)", m.group(2))
    return title, tags


def slug(name):
    s = name.lower().replace("&", " and ")
    s = re.sub(r"[^a-z0-9]+", "-", s).strip("-")
    return s


def group_of(title, tags):
    if title in TESTS:
        return "Tests"
    if any(t.startswith(("Beta", "Proto")) for t in tags):
        return "Prototypes and betas"
    if any(t in ("Demo", "Promo", "Program") for t in tags):
        return "Demos and programs"
    if "Unl" in tags:
        return "Unlicensed"
    return "Games"


def plain(tags):
    """The tags that say more than the region and the language."""
    return [t for t in tags if t not in REGION_TAGS and not LANG_TAG.match(t) and t != "Unl"]


def main():
    meta = json.loads(fetch(META))
    zips = {f["name"]: f for f in meta["files"] if f["name"].endswith(".zip")}
    names = sorted(zips)
    print(len(names), "zips in the item")

    def get(name):
        data = fetch(BASE + urllib.parse.quote(name))
        want = zips[name].get("sha1")
        if hashlib.sha1(data).hexdigest() != want:
            raise SystemExit("SHA-1 of " + name + " is not the one archive.org lists")
        zf = zipfile.ZipFile(io.BytesIO(data))
        infos = zf.infolist()
        if len(infos) != 1 or infos[0].file_size > MAX_ROM or infos[0].file_size == 0:
            raise SystemExit(name + " does not hold exactly one small file")
        return name, (zf.read(infos[0]), infos[0].CRC)

    with ThreadPoolExecutor(8) as pool:
        got = dict(pool.map(get, names))

    bios, bios_crc = got.pop(BIOS_ENTRY)
    if hashlib.md5(bios).hexdigest() != BIOS_MD5 or bios_crc != BIOS_CRC:
        raise SystemExit("the BIOS is not the ColecoVision OS 7 ROM")
    os.makedirs(os.path.join(ROOT, "games"), exist_ok=True)
    with open(os.path.join(ROOT, "bios.rom"), "wb") as f:
        f.write(bios)

    rows = []
    for zname, (data, crc) in got.items():
        name = zname[:-4]
        title, tags = split_name(name)
        rows.append({"name": name, "title": title, "tags": tags, "data": data})

    # The label: the title, then the tags that tell one dump from another. A title that would still be twice keeps its whole name.
    for r in rows:
        r["label"] = r["title"] + "".join(" (" + t + ")" for t in plain(r["tags"]))
    seen = {}
    for r in rows:
        seen.setdefault((group_of(r["title"], r["tags"]), r["label"]), []).append(r)
    for rs in seen.values():
        if len(rs) > 1:
            for r in rs:
                r["label"] = r["name"]
    for r in rows:
        r["group"] = group_of(r["title"], r["tags"])
        r["file"] = "games/" + slug(r["name"]) + ".col"
    files = [r["file"] for r in rows]
    if len(set(files)) != len(files):
        raise SystemExit("two ROMs would have the same file name")

    for r in rows:
        with open(os.path.join(ROOT, r["file"]), "wb") as f:
            f.write(r["data"])

    rows.sort(key=lambda r: (GROUPS.index(r["group"]), r["label"].lower()))
    lines = []
    for r in rows:
        lines.append("    [%s, %s, %s]" % (json.dumps(r["label"]), json.dumps(r["file"]), json.dumps(r["group"])))
    out = (
        "## The cartridges of the No-Intro set, as the menu lists them: [label, file, group]. Written by tools/fetch_colecovision.py: do not edit it by hand.\n"
        "## Where the files come from, and the rights on them: games/README.md.\n\n"
        "const LIBRARY = [\n" + ",\n".join(lines) + "\n]\n"
    )
    with open(os.path.join(ROOT, "library.ol"), "w") as f:
        f.write(out)
    print("wrote the BIOS,", len(rows), "cartridges and library.ol")


if __name__ == "__main__":
    sys.exit(main())
