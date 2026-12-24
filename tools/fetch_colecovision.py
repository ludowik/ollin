#!/usr/bin/env python3
"""Fetches the ColecoVision BIOS and the whole No-Intro set of cartridges into docs/samples/colecovision/, and writes the list the menu shows.

    python3 -I tools/fetch_colecovision.py

Run BY HAND, not by the build: its results are committed, and it needs the network.

Source: the archive.org item `ef_coleco_no-intro_2024-03-17` ("Coleco - ColecoVision (No-Intro 2024-03-17)"), a set of one zip per ROM. The BIOS
is the one entry `[BIOS] ColecoVision (USA, Europe)`, every other zip is a cartridge. Credits: docs/THIRD_PARTY.md.

What is checked: that each zip arrived whole and that it holds exactly one file of at most 64 KB. The files are only read as bytes and never run. A file
is named after its No-Intro name (tools/nointro.py), which tells the region and the state of the dump: `zaxxon-usa-europe.col`.
"""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import nointro
from sample_paths import sample_path

ITEM = "ef_coleco_no-intro_2024-03-17"
BIOS_ENTRY = "[BIOS] ColecoVision (USA, Europe).zip"
MAX_ROM = 64 * 1024

REGION_TAGS = {"USA", "Europe", "USA, Europe", "Canada", "Brazil", "Taiwan"}
LANG_TAG = re.compile(r"^(En|Fr|De|Es|It)([,-][A-Za-z-]+)*$")
TESTS = {"ColecoVision Monitor Test", "Final Test Cartridge", "Super Controller Tester"}

GROUPS = ["Games", "Prototypes and betas", "Demos and programs", "Unlicensed", "Tests"]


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
    zips = nointro.item_zips(ITEM)
    print(len(zips), "zips in the item")
    got = nointro.fetch_roms(ITEM, zips, sorted(zips), MAX_ROM)
    bios = got.pop(BIOS_ENTRY)
    with open(sample_path("roms/bios.rom", "colecovision"), "wb") as f:
        f.write(bios)

    rows = []
    for zname, rom in got.items():
        name = zname[:-4]
        title, tags = nointro.split_name(name)
        rows.append({"name": name, "title": title, "tags": tags, "rom": rom, "group": group_of(title, tags)})

    # The label: the title, then the tags that tell one dump from another. A title that would still be twice keeps its whole name.
    for r in rows:
        r["label"] = r["title"] + "".join(" (" + t + ")" for t in plain(r["tags"]))
    seen = {}
    for r in rows:
        seen.setdefault((r["group"], r["label"]), []).append(r)
    for rs in seen.values():
        if len(rs) > 1:
            for r in rs:
                r["label"] = r["name"]
    for r in rows:
        r["file"] = "games/" + nointro.slug(r["name"]) + ".col"
    nointro.write_library("colecovision", rows, GROUPS, "The cartridges of the No-Intro set, as the menu lists them: [label, file, group].")
    print("wrote the BIOS,", len(rows), "cartridges and library.ol")


if __name__ == "__main__":
    sys.exit(main())
