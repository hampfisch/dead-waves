#!/usr/bin/env python3
"""Cuts the BAR's own sights out of our copy of the model: its rear leaf is a solid block in the line of sight.
BoxGuns fits an open ring and post instead. Run again after copying a new BAR from the gun session. Safe to repeat."""
import json, struct, pathlib

HERE = pathlib.Path(__file__).resolve().parent.parent / "assets/models/guns"
# x along the barrel, y up, metres: (x from, x to, lowest y, must reach above)
CUT = [(-0.108, -0.028, 0.0285, 0.0325), (0.683, 0.703, 0.0135, 0.0185)]

for lod in (0, 1):
    path = HERE / f"bar_LOD{lod}.glb"
    d = bytearray(path.read_bytes())
    n = struct.unpack_from("<I", d, 12)[0]
    j = json.loads(d[20:20 + n])
    start = 28 + n
    body = next(x for x in j["nodes"] if x["name"] == "body")
    gone = 0
    for prim in j["meshes"][body["mesh"]]["primitives"]:
        pos, idx = j["accessors"][prim["attributes"]["POSITION"]], j["accessors"][prim["indices"]]
        at = start + j["bufferViews"][pos["bufferView"]].get("byteOffset", 0)
        v = [struct.unpack_from("<3f", d, at + 12 * i) for i in range(pos["count"])]
        fmt, size = ("<3H", 2) if idx["componentType"] == 5123 else ("<3I", 4)
        at = start + j["bufferViews"][idx["bufferView"]].get("byteOffset", 0)
        for t in range(idx["count"] // 3):
            tri = struct.unpack_from(fmt, d, at + t * 3 * size)
            if tri[0] == tri[1] == tri[2]:
                continue
            p = [v[i] for i in tri]
            for x0, x1, low, reach in CUT:
                if all(x0 <= q[0] <= x1 and q[1] >= low for q in p) and max(q[1] for q in p) > reach:
                    struct.pack_into(fmt, d, at + t * 3 * size, tri[0], tri[0], tri[0])  # an empty triangle draws nothing
                    gone += 1
                    break
    path.write_bytes(d)
    print(path.name, "triangles removed:", gone)
