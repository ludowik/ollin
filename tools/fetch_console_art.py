#!/usr/bin/env python3
"""Fetches a photograph of each emulated console from Wikimedia Commons and makes, from each, the picture behind its menu and its tile on the home screen.

    python3 -I tools/fetch_console_art.py [--from DIR]

Run BY HAND, not by the build: its results are committed, and it needs the network (with `--from DIR` it reads the photographs already downloaded there, under the
names this script gives them, and asks Commons only for who made them and under which licence). It is the record of where the pictures came from.

For each console it writes `docs/samples/<emulator>/menu.jpg` (the photograph on black, cut to the machine, 1000 px on its longer
side: the menu shows it behind the buttons) and `docs/samples/icons/<emulator>.png` (the same on a 256 px black square: the tile of the home screen), and it writes
`docs/samples/console-photos.md`, which says who took each photograph, under which licence, and where it is.

The photographs are the work of their authors and are used under the licences below (public domain, CC0, CC BY-SA); the menu pictures are derivatives of them, so
the two that are CC BY-SA stay CC BY-SA. A photograph on white is cut out by taking the white that is connected to the border for the background: the machine is
never white at its edge, and the keys and the screen inside it are not connected to the border.

What is checked: a photograph whose background is declared black must have black corners (the script stops otherwise); the downloaded files are only read as
pictures with PIL and never run, and what they look like is for a person to see after a run. Commons asks automated clients to name themselves and to go slowly: the requests carry a generic name and wait between them.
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

# emulator folder: (Commons file, what the background is, the brightness above which a pixel of a white background counts as background)
CONSOLES = {
    "vectrex": ("GCE-Vectrex-Bare-FL.jpg", "white", 215),
    "oric": (None, "black", 0),            # no Commons photograph in three-quarter view on a clean ground: SUPPLIED

    "zx81": ("Sinclair ZX81.jpg", "white", 150),
    "spectrum": ("ZXSpectrum48k.jpg", "white", 150),
    "colecovision": ("ColecoVision-wController-L.png", "transparent", 0),
    "gameboy": ("Game-Boy-FL.jpg", "white", 245),
}
# What a person supplied instead: the picture, kept here so that the script can redo everything, and the corner (left, top, right, bottom) painted black because it holds
# a watermark of the picture's author, a few pixels of lettering that would pull the machine off the centre of its tile.
SUPPLIED = {"oric": ("console_art/oric-atmos.jpg", (0, 590, 200, 635))}
NAMES = {"vectrex": "Vectrex", "oric": "Oric Atmos", "zx81": "Sinclair ZX81", "spectrum": "Sinclair ZX Spectrum 48K", "colecovision": "ColecoVision", "gameboy": "Nintendo Game Boy"}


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


def machine_mask(im, background, threshold):
    """An 'L' picture: 255 where the machine is, 0 where the background is."""
    if background == "transparent":
        return im.getchannel("A")
    rgb = im.convert("RGB")
    if background == "black":
        for corner in [(0, 0), (rgb.width - 1, 0), (0, rgb.height - 1), (rgb.width - 1, rgb.height - 1)]:
            if max(rgb.getpixel(corner)) > 24:
                raise SystemExit("a photograph declared black has a corner that is not")
        # Nothing to cut out: the mask only tells where the machine is, for the crop (grown, so that no dark part of it is left out).
        return rgb.convert("L").point(lambda v: 255 if v > 10 else 0).filter(ImageFilter.MaxFilter(9))
    # White: the pixels bright enough, and connected to the border, are the background.
    light = rgb.convert("L").point(lambda v: 255 if v >= threshold else 0)
    flooded = light.copy()
    w, h = flooded.size
    seeds = [(x, 0) for x in range(w)] + [(x, h - 1) for x in range(w)] + [(0, y) for y in range(h)] + [(w - 1, y) for y in range(h)]
    for s in seeds:
        if flooded.getpixel(s) == 255:
            ImageDraw.floodfill(flooded, s, 128, thresh=0)
    # What the flood reached (marked 128) is the background; the rest, bright or not, belongs to the machine.
    mask = flooded.point(lambda v: 0 if v == 128 else 255)
    # One pixel in: an edge pixel is half the machine and half the white, and would show as a light fringe on black.
    return mask.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(0.8))


def on_black(im, background, threshold):
    """The photograph over black, cut to the machine and with a margin of black round it."""
    im = im.convert("RGBA") if background == "transparent" else im.convert("RGB")
    mask = machine_mask(im, background, threshold)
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
    titles = [c[0] for c in CONSOLES.values() if c[0]]
    details = info(titles)
    credits = []
    for folder, (title, background, threshold) in CONSOLES.items():
        if title is None:
            path, corner = SUPPLIED[folder]
            with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), path), "rb") as f:
                data = f.read()
            supplied = Image.open(io.BytesIO(data)).convert("RGB")
            ImageDraw.Draw(supplied).rectangle(corner, fill=(0, 0, 0))
            blank = io.BytesIO()
            supplied.save(blank, "PNG")
            data = blank.getvalue()
        elif local is None:
            time.sleep(8)
            data = get(details[title]["thumb"])
        else:
            with open(os.path.join(local, local_name(title)), "rb") as f:
                data = f.read()
        photo = Image.open(io.BytesIO(data))
        photo.load()
        framed = on_black(photo, background, threshold)
        fit(framed, MENU_SIDE).save(sample_path("menu.jpg", folder), quality=84, optimize=True)
        square(framed, ICON_SIDE).save(sample_path(folder + ".png", "icons"), optimize=True)
        print(folder, framed.size)
        if title is None:
            credits.append((NAMES[folder], folder, "tools/" + SUPPLIED[folder][0], "supplied by the user; the author is not known (a watermark in a corner of the original is painted out)", "not known", None))
        else:
            d = details[title]
            credits.append((NAMES[folder], folder, title, d["artist"], d["license"], d["page"]))
    lines = ["# The photographs behind the emulators' menus and on their tiles", "",
             "Fetched from Wikimedia Commons, cut out on black and scaled by `tools/fetch_console_art.py`; the pictures are `<emulator>/menu.jpg` and `icons/<emulator>.png`.",
             "A picture made from a CC BY-SA photograph is CC BY-SA too. The Oric's is the exception: its picture was supplied by the user, and where it comes from is not known.", "", "| Console | Photograph | Author | Licence |", "|---|---|---|---|"]
    for name, folder, title, artist, licence, page in credits:
        photo = "[%s](%s)" % (title, page) if page else "`%s`" % title
        lines.append("| %s | %s | %s | %s |" % (name, photo, artist, licence))
    with open(sample_path("console-photos.md", ""), "w") as f:
        f.write("\n".join(lines) + "\n")
    print("wrote console-photos.md")


if __name__ == "__main__":
    sys.exit(main())
