#!/usr/bin/env python3
"""Converts the Khronos Suzanne sample model into docs/samples/model_3d/suzanne.obj.

    python3 tools/convert_suzanne_obj.py

Run BY HAND, not by the build: the .obj is committed, and this needs the network.

Source: KhronosGroup/glTF-Sample-Assets (Models/Suzanne). Credit and licence: docs/THIRD_PARTY.md.

Why .obj and not the original glTF: the "3D models" example teaches that an .obj carries its
GEOMETRY ALONE, with no material, so the script's fill decides the colour — rubik.glb and
helmet.glb already cover the textured path.

Texture coordinates are dropped for the same reason (nothing samples a texture here), and
positions and normals are written with four decimals — enough for a display model, and it halves
the file against the source's full precision.
"""
import json
import os
import sys
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gltf_util as gl

BASE = "https://raw.githubusercontent.com/KhronosGroup/glTF-Sample-Assets/main/Models/Suzanne/glTF/"


def fetch(name):
    with urllib.request.urlopen(BASE + name) as r:
        return r.read()


def main():
    doc = json.loads(fetch("Suzanne.gltf"))
    blob = fetch("Suzanne.bin")
    prim = gl.only_primitive(doc, gl.mesh_node(doc))
    pos = gl.accessor(doc, blob, prim["attributes"]["POSITION"])
    nrm = gl.accessor(doc, blob, prim["attributes"]["NORMAL"])
    idx = [t[0] for t in gl.accessor(doc, blob, prim["indices"])]

    path = gl.sample_path("suzanne.obj")
    with open(path, "w") as f:
        f.write("# Suzanne, the Blender mascot - external model (OBJ) for Ollin\n")
        f.write("# " + gl.CREDIT + "\n")
        for p in pos:
            f.write("v %.4f %.4f %.4f\n" % p)
        for n in nrm:
            f.write("vn %.4f %.4f %.4f\n" % n)
        for k in range(0, len(idx), 3):
            a, b, c = (i + 1 for i in idx[k:k + 3])
            f.write(f"f {a}//{a} {b}//{b} {c}//{c}\n")
    print(f"{path}: {os.path.getsize(path)} bytes, {len(pos)} vertices, {len(idx) // 3} triangles")


if __name__ == "__main__":
    main()
