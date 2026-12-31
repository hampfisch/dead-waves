#!/usr/bin/env python3
"""Makes the BAR's and Uzi's own sights usable in our copies. Starts from the gun session's models as first committed.
 Uzi: the cocking knob stood right in the line of sight, so it is pressed flat; the front blade rises to the line.
 BAR: the rear leaf was a solid block, so it is cut (BoxGuns puts back the same leaf with its peep hole open), the parts
 behind it are lowered, and the front post and its ears rise to the line.
 M40: its old scope goes; make_gun_details.py puts a modern one on (user, 28 Dec 2026). MG 42: the rear leaf goes, for the ring sight."""
import json, struct, pathlib, subprocess

ROOT = pathlib.Path(__file__).resolve().parent.parent
FIRST = "2be14f3"  # the commit that brought the untouched models in
# metres: (part, x from, x to, farthest z from the middle, height that stays put, top as modelled, top wanted)
STRETCH = {"uzi": [("bolt", 0.050, 0.076, 1, 0.033, 0.051, 0.037), ("body", -0.175, -0.163, 0.0062, 0.030, 0.048, 0.0425),
		("body", 0.1385, 0.1465, 0.0025, 0.030, 0.045, 0.050)],
	"bar": [("body", -0.108, -0.0415, 1, 0.030, 0.050, 0.0395), ("body", 0.683, 0.703, 1, 0.018, 0.040, 0.046)]}
CUT = {"bar": [("body", -0.0515, -0.0405, 0.0095, 0.0365)], "m40": [("body", -0.075, 0.275, 0.05, 0.0205)], "mg42": [("body", 0.128, 0.30, 0.05, 0.0315), ("body", -0.225, -0.205, 0.05, 0.030)]}  # x from, x to, farthest z, lowest y

for gun in ("uzi", "bar", "m40", "mg42"):
    for lod in (0, 1):
        rel = f"assets/models/guns/{gun}_LOD{lod}.glb"
        d = bytearray(subprocess.run(["git", "show", f"{FIRST}:{rel}"], cwd=ROOT, capture_output=True, check=True).stdout)
        n = struct.unpack_from("<I", d, 12)[0]
        j = json.loads(d[20:20 + n])
        start, gone, moved = 28 + n, 0, 0
        for node in j["nodes"]:
            if "mesh" not in node:
                continue
            for prim in j["meshes"][node["mesh"]]["primitives"]:
                pos, idx = j["accessors"][prim["attributes"]["POSITION"]], j["accessors"][prim["indices"]]
                at = start + j["bufferViews"][pos["bufferView"]].get("byteOffset", 0)
                v = [struct.unpack_from("<3f", d, at + 12 * i) for i in range(pos["count"])]
                fmt, size = ("<3H", 2) if idx["componentType"] == 5123 else ("<3I", 4)
                it = start + j["bufferViews"][idx["bufferView"]].get("byteOffset", 0)
                for part, x0, x1, side, low in CUT.get(gun, []):
                    for t in range(idx["count"] // 3 if part == node["name"] else 0):
                        tri = struct.unpack_from(fmt, d, it + t * 3 * size)
                        if all(x0 <= v[i][0] <= x1 and v[i][1] >= low and abs(v[i][2]) <= side for i in tri):
                            struct.pack_into(fmt, d, it + t * 3 * size, tri[0], tri[0], tri[0])  # an empty triangle draws nothing
                            gone += 1
                for part, x0, x1, side, foot, top, want in STRETCH.get(gun, []):
                    if part != node["name"]:
                        continue
                    for i, (x, y, z) in enumerate(v):
                        if x0 <= x <= x1 and abs(z) <= side and y > foot:
                            struct.pack_into("<f", d, at + 12 * i + 4, foot + (y - foot) * (want - foot) / (top - foot))
                            moved += 1
        (ROOT / rel).write_bytes(d)
        print(rel, "triangles cut:", gone, "points moved:", moved)
