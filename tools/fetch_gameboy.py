#!/usr/bin/env python3
"""Fetches a choice of Game Boy cartridges into docs/samples/gameboy/games/ and writes the list the menu shows.

    python3 -I tools/fetch_gameboy.py

Run BY HAND, not by the build: its results are committed, and it needs the network. It is the record of where the files came from.

Source: the archive.org item `ef_Nintendo_Gameboy_No-Intro_2024-04-23` ("Nintendo - Game Boy (No-Intro 2024-04-23)"), a set of one zip per ROM. The whole
set is some 2,200 files and a quarter of a gigabyte; the repository keeps the games named in WANTED (well-known titles of the console), one dump of each:
the retail one (no prototype, beta, sample, demo, unlicensed or compilation release), of the region and the revision that come first in the orders below.

These files are other people's: the cartridges belong to their publishers. They are in this repository because its owner chose to have the original ROMs, as for
the other emulators, and nothing says that they may be redistributed.

What is checked: each zip's SHA-1 against the one archive.org lists for it, that it holds exactly one file of at most 2 MB, the header checksum of the cartridge, that it is a
circuit the emulator has (lib/gbcart.ol) and that it is not made for the Game Boy Color alone (the emulator is the original Game Boy). The files are only read as bytes and
never run. File names are made of lower-case letters, digits and dashes (the web app finds the files a program names by a pattern that stops at a space or a quote), from
the No-Intro name: `tetris-world-rev-1.gb`.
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

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sample_paths import sample_path

ITEM = "ef_Nintendo_Gameboy_No-Intro_2024-04-23"
BASE = "https://archive.org/download/" + ITEM + "/"
META = "https://archive.org/metadata/" + ITEM
MAX_ROM = 2 * 1024 * 1024

# The titles kept, as No-Intro writes them before the parentheses.
WANTED = [
    "Adventure Island", "Adventure Island II - Aliens in Paradise", "Alleyway", "Asteroids", "Baseball", "Batman - Return of the Joker", "Battletoads", "Battletoads-Double Dragon",
    "Bionic Commando", "Blades of Steel", "Bomberman GB", "Boxxle", "Boxxle II", "Bubble Bobble", "Bubble Bobble Part 2", "Burai Fighter Deluxe", "BurgerTime Deluxe",
    "Castlevania - The Adventure", "Castlevania II - Belmont's Revenge", "Castlevania Legends", "Chase H.Q.", "Contra - The Alien Wars", "Daffy Duck", "Dig Dug", "Donkey Kong",
    "Donkey Kong Land", "Donkey Kong Land 2", "Dr. Mario", "DuckTales", "DuckTales 2", "Earthworm Jim", "Elevator Action", "Faceball 2000", "Final Fantasy Legend, The",
    "Final Fantasy Legend II", "Final Fantasy Legend III", "Flipull", "Frogger", "Gargoyle's Quest", "Gauntlet II", "Golf", "Gradius - The Interstellar Assault", "Harvest Moon GB",
    "Heiankyo Alien", "Kid Dracula", "Kid Icarus - Of Myths and Monsters", "Kirby's Block Ball", "Kirby's Dream Land", "Kirby's Dream Land 2", "Kirby's Pinball Land",
    "Kirby's Star Stacker", "Kwirk - He's A-maze-ing!", "Legend of Zelda, The - Link's Awakening", "Lemmings", "Looney Tunes", "Marble Madness", "Mario & Yoshi",
    "Mario's Picross", "Mega Man - Dr. Wily's Revenge", "Mega Man II", "Mega Man III", "Mega Man IV", "Metroid II - Return of Samus", "Missile Command", "Mole Mania",
    "Mortal Kombat", "Mortal Kombat II", "Motocross Maniacs", "Ms. Pac-Man", "Mystic Quest", "Nemesis", "Ninja Boy", "Ninja Gaiden Shadow", "Operation C", "Pac-Man",
    "Paperboy", "Paperboy 2", "Pinball - Revenge of the 'Gator", "Pinball Dreams", "Pinball Fantasies", "Pipe Dream", "Pokemon - Blue Version", "Pokemon - Red Version",
    "Prince of Persia", "R-Type", "R-Type II", "Shanghai", "Soccer Mania", "Space Invaders", "Spy vs Spy - Operation Boobytrap", "Star Wars", "Street Fighter II",
    "Street Racer", "Super Mario Land", "Super Mario Land 2 - 6 Golden Coins", "Tamagotchi", "Tasmania Story", "Teenage Mutant Ninja Turtles - Fall of the Foot Clan",
    "Teenage Mutant Ninja Turtles II - Back from the Sewers", "Teenage Mutant Ninja Turtles III - Radical Rescue", "Tennis", "Tetris", "Tetris 2", "Tetris Attack",
    "Tiny Toon Adventures - Babs' Big Break", "Tiny Toon Adventures 2 - Montana's Movie Madness", "Trip World", "Turrican", "Wario Blast Featuring Bomberman!",
    "Wario Land - Super Mario Land 3", "Wario Land II", "Wave Race", "Wizards & Warriors X - The Fortress of Fear", "Yoshi", "Yoshi's Cookie",
]

REGION_ORDER = ["World", "USA, Europe", "USA", "Europe"]
SKIPPED_TAGS = ("Proto", "Beta", "Sample", "Demo", "Aftermarket", "Unl", "Collection", "Alt", "Kiosk", "Promo", "Program", "Pirate", "Possible", "Tournament", "Competition")
# The circuits of lib/gbcart.ol, by the byte at 0147.
SUPPORTED_TYPES = {0x00, 0x01, 0x02, 0x03, 0x05, 0x06, 0x08, 0x09, 0x0F, 0x10, 0x11, 0x12, 0x13, 0x19, 0x1A, 0x1B, 0x1C, 0x1D, 0x1E}
# Group of the menu: the first letter of the title (without a leading "The" kept at the end, as No-Intro writes it).
GROUPS = [("A to C", "A", "C"), ("D to K", "D", "K"), ("L to P", "L", "P"), ("R to Z", "R", "Z")]


def fetch(url):
    with urllib.request.urlopen(url, timeout=120) as r:
        return r.read()


def split_name(name):
    """'Zaxxon (USA, Europe) (Rev 1)' -> ('Zaxxon', ['USA, Europe', 'Rev 1'])."""
    m = re.match(r"^(.*?)((?: \([^)]*\))*)$", name)
    return m.group(1), re.findall(r"\(([^)]*)\)", m.group(2))


def slug(name):
    return re.sub(r"[^a-z0-9]+", "-", name.lower().replace("&", " and ")).strip("-")


def rank(tags):
    """Smaller is better: the region first, then the later revision."""
    region = next((REGION_ORDER.index(t) for t in tags if t in REGION_ORDER), None)
    if region is None:
        return None
    rev = max((int(t[4:]) if t[4:].isdigit() else ord(t[4:]) - 64 for t in tags if re.fullmatch(r"Rev (\d+|[A-Z])", t)), default=0)
    return (region, -rev)


def header_ok(rom):
    if len(rom) < 0x150:
        return "too short"
    total = 0
    for i in range(0x134, 0x14D):
        total = (total - rom[i] - 1) & 0xFF
    if total != rom[0x14D]:
        return "header checksum"
    if rom[0x147] not in SUPPORTED_TYPES:
        return "circuit 0x%02X" % rom[0x147]
    if rom[0x143] == 0xC0:
        return "Game Boy Color only"
    return None


def group_of(title):
    first = re.sub(r"^(The|A) ", "", title)[:1].upper()
    for name, low, high in GROUPS:
        if low <= first <= high:
            return name
    return GROUPS[-1][0]


def main():
    meta = json.loads(fetch(META))
    zips = {f["name"]: f for f in meta["files"] if f["name"].endswith(".zip")}
    best = {}
    for zname in sorted(zips):
        title, tags = split_name(zname[:-4])
        if title not in WANTED or any(word in t for t in tags for word in SKIPPED_TAGS):
            continue
        r = rank(tags)
        if r is not None and (title not in best or r < best[title][0]):
            best[title] = (r, zname)
    for t in WANTED:
        if t not in best:
            print("not in the set:", t)

    def get(item):
        title, (_r, zname) = item
        data = fetch(BASE + urllib.parse.quote(zname))
        if hashlib.sha1(data).hexdigest() != zips[zname].get("sha1"):
            raise SystemExit("SHA-1 of " + zname + " is not the one archive.org lists")
        infos = zipfile.ZipFile(io.BytesIO(data)).infolist()
        if len(infos) != 1 or infos[0].file_size > MAX_ROM or infos[0].file_size == 0:
            raise SystemExit(zname + " does not hold exactly one file of at most 2 MB")
        return title, zname, zipfile.ZipFile(io.BytesIO(data)).read(infos[0])

    with ThreadPoolExecutor(8) as pool:
        got = list(pool.map(get, sorted(best.items())))

    os.makedirs(sample_path("games", "gameboy"), exist_ok=True)
    rows = []
    for title, zname, rom in got:
        why = header_ok(rom)
        if why:
            print("left out:", zname, "(" + why + ")")
            continue
        rows.append({"label": title, "file": "games/" + slug(zname[:-4]) + ".gb", "group": group_of(title), "rom": rom})
    files = [r["file"] for r in rows]
    if len(set(files)) != len(files):
        raise SystemExit("two ROMs would have the same file name")
    for r in rows:
        with open(sample_path(r["file"], "gameboy"), "wb") as f:
            f.write(r["rom"])

    rows.sort(key=lambda r: ([g[0] for g in GROUPS].index(r["group"]), r["label"].lower()))
    lines = ["    [%s, %s, %s]" % (json.dumps(r["label"]), json.dumps(r["file"]), json.dumps(r["group"])) for r in rows]
    out = (
        "## The cartridges of the No-Intro set that the menu lists: [label, file, group]. Written by tools/fetch_gameboy.py: do not edit it by hand.\n"
        "## Where the files come from, and the rights on them: games/README.md.\n\n"
        "const LIBRARY = [\n" + ",\n".join(lines) + "\n]\n"
    )
    with open(sample_path("library.ol", "gameboy"), "w") as f:
        f.write(out)
    print("wrote", len(rows), "cartridges and library.ol")


if __name__ == "__main__":
    sys.exit(main())
