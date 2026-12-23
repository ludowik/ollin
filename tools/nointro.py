"""The No-Intro sets of archive.org, one zip per ROM: what the fetch_*.py scripts of the emulators share to read one and to write the list a menu shows."""
import hashlib
import io
import json
import os
import re
import urllib.parse
import urllib.request
import zipfile
from concurrent.futures import ThreadPoolExecutor

from sample_paths import sample_path


def fetch(url):
    with urllib.request.urlopen(url, timeout=120) as r:
        return r.read()


def split_name(name):
    """'Zaxxon (USA, Europe) (Rev 1)' -> ('Zaxxon', ['USA, Europe', 'Rev 1'])."""
    m = re.match(r"^(.*?)((?: \([^)]*\))*)$", name)
    return m.group(1), re.findall(r"\(([^)]*)\)", m.group(2))


def slug(name):
    """Lower-case letters, digits and dashes only: the web app finds the files a program names by a pattern that stops at a space or a quote."""
    return re.sub(r"[^a-z0-9]+", "-", name.lower().replace("&", " and ")).strip("-")


def item_zips(item):
    """The zips of an archive.org item: name -> what the site lists for it."""
    meta = json.loads(fetch("https://archive.org/metadata/" + item))
    return {f["name"]: f for f in meta["files"] if f["name"].endswith(".zip")}


def fetch_roms(item, zips, names, max_bytes):
    """The one file each of the zips `names` holds: name -> bytes, in the order of `names`. Stops at a zip that arrives damaged or holds anything else."""
    def get(name):
        data = fetch("https://archive.org/download/" + item + "/" + urllib.parse.quote(name))
        if hashlib.sha1(data).hexdigest() != zips[name].get("sha1"):
            raise SystemExit("SHA-1 of " + name + " is not the one archive.org lists")
        zf = zipfile.ZipFile(io.BytesIO(data))
        infos = zf.infolist()
        if len(infos) != 1 or not 0 < infos[0].file_size <= max_bytes:
            raise SystemExit("%s does not hold exactly one file of at most %d KB" % (name, max_bytes // 1024))
        return name, zf.read(infos[0])

    with ThreadPoolExecutor(8) as pool:
        return dict(pool.map(get, names))


def write_library(folder, rows, groups, intro):
    """Writes the ROMs of `rows` (label, file, group, rom) into the example `folder`, and its library.ol, in the order of `groups` then of the labels."""
    if len({r["file"] for r in rows}) != len(rows):
        raise SystemExit("two ROMs would have the same file name")
    os.makedirs(sample_path("games", folder), exist_ok=True)
    for r in rows:
        with open(sample_path(r["file"], folder), "wb") as f:
            f.write(r["rom"])
    rows = sorted(rows, key=lambda r: (groups.index(r["group"]), r["label"].lower()))
    lines = ["    [%s, %s, %s]" % (json.dumps(r["label"]), json.dumps(r["file"]), json.dumps(r["group"])) for r in rows]
    with open(sample_path("library.ol", folder), "w") as f:
        f.write("## " + intro + " Written by tools/fetch_" + folder + ".py: do not edit it by hand.\n"
                "## Credits and sources: docs/THIRD_PARTY.md.\n\n"
                "const LIBRARY = [\n" + ",\n".join(lines) + "\n]\n")
