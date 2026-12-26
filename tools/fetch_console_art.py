#!/usr/bin/env python3
"""Fetches a photograph of each emulated console from Wikimedia Commons and makes, from each, the picture behind its menu and its tile on the home screen.
The Oric is not among them: its two pictures were made from a photograph supplied by hand.

    python3 -I tools/fetch_console_art.py [--from DIR]

Run BY HAND, not by the build: its results are committed, and it needs the network (with `--from DIR` it reads the photographs already downloaded there, under the
names this script gives them, and asks Commons only for who made them and under which licence).

For each console it writes `docs/samples/<emulator>/menu.jpg` (the photograph on black, cut to the machine, 1000 px on its longer
side: the menu shows it behind the buttons) and `docs/samples/icons/<emulator>.png` (the same on a 256 px black square: the tile of the home screen). It prints who took
each photograph of Commons, under which licence and where it is, for docs/THIRD_PARTY.md, the one place that keeps it.

A photograph on white is cut out by taking the white that is connected to the border for the background: the machine is
never white at its edge, and the keys and the screen inside it are not connected to the border.

The downloaded files are only read as pictures with PIL and never run, and what they look like is for a person to see after a run. Commons asks automated clients to name themselves and to go slowly: the requests carry a generic name and wait between them.
"""
import io
import json
import os
import re
import sys
import time
import urllib.parse
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sample_paths import sample_path
from PIL import Image, ImageDraw, ImageFilter

API = "https://commons.wikimedia.org/w/api.php"
AGENT = {"User-Agent": "ollin-console-art/1.0"}
FETCH_WIDTH = 1600          # Commons makes a picture of this width for us: more than the menu needs, so that the cut-out has pixels to spare
MENU_SIDE = 1000
ICON_SIDE = 256
MARGIN = 0.06               # of the longer side, left black around the machine

# emulator folder: (Commons file, what the background is, the brightness above which a pixel of a white background counts as background,
# and, where the machine encloses some of the background, a box (left, top, right, bottom) in which every bright pixel is background)
CONSOLES = {
    "vectrex": ("GCE-Vectrex-Bare-FL.jpg", "white", 215),
    "zx81": ("Sinclair ZX81.jpg", "white", 150),
    "spectrum": ("ZXSpectrum48k.jpg", "white", 150),
    "colecovision": ("ColecoVision-wController-L.png", "transparent", 0),
    "gameboy": ("Game-Boy-FL.jpg", "white", 245),
    "cpc": ("Amstrad CPC 6128.jpg", "white", 130, (120, 512, 650, 560)),
}


def get(url):
    for attempt in range(8):
        try:
            return urllib.request.urlopen(urllib.request.Request(url, headers=AGENT), timeout=60).read()
        except Exception as e:
            print("retry:", e)
            time.sleep(30)
    raise SystemExit("Commons does not answer")


def local_name(title):
    return re.sub(r"[^a-z0-9.]+", "-", title.lower())


def info(titles):
    """Per file: the page, the author and the licence, as Commons states them, and the address of a picture of FETCH_WIDTH."""
    q = {"action": "query", "titles": "|".join("File:" + t for t in titles), "prop": "imageinfo", "iiprop": "url|size|extmetadata", "iiurlwidth": FETCH_WIDTH,
         "iiextmetadatafilter": "LicenseShortName|Artist", "format": "json"}
    out = {}
    for p in json.loads(get(API + "?" + urllib.parse.urlencode(q)))["query"]["pages"].values():
        ii = p["imageinfo"][0]
        m = ii["extmetadata"]
        out[p["title"][5:]] = {
            "page": ii["descriptionurl"],
            "thumb": ii["thumburl"],
            "license": m.get("LicenseShortName", {}).get("value", "?"),
            "artist": re.sub(r"\s+", " ", re.sub("<[^>]+>", "", m.get("Artist", {}).get("value", "?"))).strip(),
        }
    return out


def machine_mask(im, background, threshold, enclosed=None):
    """An 'L' picture: 255 where the machine is, 0 where the background is."""
    if background == "transparent":
        return im.getchannel("A")
    rgb = im.convert("RGB")
    # White: the pixels bright enough, and connected to the border, are the background.
    light = rgb.convert("L").point(lambda v: 255 if v >= threshold else 0)
    flooded = light.copy()
    w, h = flooded.size
    seeds = [(x, 0) for x in range(w)] + [(x, h - 1) for x in range(w)] + [(0, y) for y in range(h)] + [(w - 1, y) for y in range(h)]
    for s in seeds:
        if flooded.getpixel(s) == 255:
            ImageDraw.floodfill(flooded, s, 128, thresh=0)
    if enclosed:
        box = flooded.crop(enclosed)
        flooded.paste(box.point(lambda v: 128 if v == 255 else v), enclosed)
    # What the flood reached (marked 128) is the background; the rest, bright or not, belongs to the machine.
    mask = flooded.point(lambda v: 0 if v == 128 else 255)
    # One pixel in: an edge pixel is half the machine and half the white, and would show as a light fringe on black.
    return mask.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(0.8))


def on_black(im, background, threshold, enclosed=None):
    """The photograph over black, cut to the machine and with a margin of black round it."""
    im = im.convert("RGBA") if background == "transparent" else im.convert("RGB")
    mask = machine_mask(im, background, threshold, enclosed)
    rgb = im.convert("RGB")
    black = Image.new("RGB", rgb.size, (0, 0, 0))
    out = Image.composite(rgb, black, mask)
    box = mask.point(lambda v: 255 if v > 40 else 0).getbbox()
    out = out.crop(box)
    side = max(out.size)
    pad = int(side * MARGIN)
    framed = Image.new("RGB", (out.width + 2 * pad, out.height + 2 * pad), (0, 0, 0))
    framed.paste(out, (pad, pad))
    return framed


def fit(im, side):
    scale = side / max(im.size)
    return im.resize((max(1, round(im.width * scale)), max(1, round(im.height * scale))), Image.LANCZOS)


def square(im, side):
    big = fit(im, side)
    tile = Image.new("RGB", (side, side), (0, 0, 0))
    tile.paste(big, ((side - big.width) // 2, (side - big.height) // 2))
    return tile


def main():
    local = None
    if "--from" in sys.argv:
        local = sys.argv[sys.argv.index("--from") + 1]
    titles = [c[0] for c in CONSOLES.values()]
    details = info(titles)
    for folder, (title, *cut) in CONSOLES.items():
        if local is None:
            time.sleep(8)
            data = get(details[title]["thumb"])
        else:
            with open(os.path.join(local, local_name(title)), "rb") as f:
                data = f.read()
        photo = Image.open(io.BytesIO(data))
        photo.load()
        framed = on_black(photo, *cut)
        fit(framed, MENU_SIDE).save(sample_path("menu.jpg", folder), quality=84, optimize=True)
        square(framed, ICON_SIDE).save(sample_path(folder + ".png", "icons"), optimize=True)
        print(folder, framed.size)
        d = details[title]
        print("    credit: [%s](%s), %s, %s" % (title, d["page"], d["artist"], d["license"]))


if __name__ == "__main__":
    sys.exit(main())
