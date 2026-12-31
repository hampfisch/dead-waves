"""The blood trail that shows the way through the building, from the front entrance up the stairs to the observation deck (user, 28 Dec 2026).
It looks like somebody was dragged upstairs: a streaky smear lying on every step, drips beside it, pools where they rested, hands along the walls.
Reads world/building/layout.json and lays it on the real model, so run it after tools/make_building.py.
UV = metres across and along, UV2.x = what it is: .1 smear, .3 pool or drip, .5 hand on a wall. Colours live in world/shaders/blood_trail.gdshader.
Run: Blender -b --factory-startup -P tools/make_blood_trail.py      Then: tools/run.sh 100 --headless --import"""
import bpy, json, math, os, heapq, random
from mathutils import Vector
from mathutils.bvhtree import BVHTree
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); random.seed(5)
P = json.load(open(f"{ROOT}/world/building/layout.json")); S = P["storey"]; HX, HZ = P["half"]; W, F = P["well_half"], P["flight"]
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=f"{ROOT}/assets/models/building/building.glb")
verts, faces = [], []
for o in bpy.data.objects:
    if o.type != "MESH" or o.name.split(".")[0] in ("Walls", "Rails"): continue
    n = len(verts); verts += [o.matrix_world @ v.co for v in o.data.vertices]; faces += [[n + i for i in p.vertices] for p in o.data.polygons]
tree = BVHTree.FromPolygons(verts, faces)  # Blender axes: game (x, y, z) = (x, -z, y)
def down(x, z, y, reach=1.6):
    """Height of what lies under a point at game height y, and whether there is anything."""
    top = y + .55; hit = tree.ray_cast(Vector((x, -z, top)), Vector((0, 0, -1)), reach)
    return hit[0].z if hit[0] else None
def corner(w, i):
    c = P["wells"][w]; m = W - F / 2; o = [(m, m), (m, -m), (-m, -m), (-m, m)][i % 4]; return (c[0] + c[2] * o[0], c[1] + o[1])
def walk(level, a, b, cell=.25):
    """Shortest way over a floor, keeping off walls and pillars."""
    solid = [(r[0] - .42, r[1] - .42, r[2] + .42, r[3] + .42) for r in P["solid"][level]]; f = P["floors"][level]; hx, hz = (HX, HZ) if isinstance(f[0], list) else f
    keys = [corner(0, 0)]
    def shut(x, z):
        if any(abs(x - k[0]) < .9 and abs(z - k[1]) < 1.3 for k in keys): return False
        if abs(x) > hx - .6 or (level and (z > hz - .6 or z < -HZ + .6)): return True
        if level == 0 and abs(z) > HZ - .6: return not (abs(x - 1.5) < .6 and z > 0)
        return any(r[0] < x < r[2] and r[1] < z < r[3] for r in solid)
    q = lambda p: (round(p[0] / cell), round(p[1] / cell)); s, g = q(a), q(b); seen = {s: 0}; came = {}; heap = [(0, s)]
    while heap:
        _, c = heapq.heappop(heap)
        if c == g: break
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                n = (c[0] + dx, c[1] + dy)
                if n == c or (n != g and shut(n[0] * cell, n[1] * cell)): continue
                d = seen[c] + math.hypot(dx, dy)
                if d < seen.get(n, 1e9): seen[n] = d; came[n] = c; heapq.heappush(heap, (d + math.hypot(n[0] - g[0], n[1] - g[1]), n))
    assert g in came or g == s, f"no way over floor {level}"
    out = [g]
    while out[-1] in came: out.append(came[out[-1]])
    return [a] + [(c[0] * cell, c[1] * cell) for c in out[::-1][1:-1]] + [b]
# the whole way as (x, z, height)
way = [(1.9, 13.5, 0.), (1.4, 11.4, 0.), (1.5, 9.4, 0.)]; rests = [(1.5, 6.3, 0.)]; at = (1.5, 6.9)
for k in range(len(P["stairs"])):
    w = P["stairs"][k]; start = corner(w, 0); way += [(x, z, k * S) for x, z in walk(k, at, start)]; rests.append((start[0], start[1], k * S))
    for i in range(4):
        a, b = corner(w, i), corner(w, i + 1)
        for j in range(1, 13):
            t = (i + j / 12) / 4; way.append((a[0] + (b[0] - a[0]) * j / 12, a[1] + (b[1] - a[1]) * j / 12, (k + t) * S))
    at = corner(w, 4)
box = P["gun_box"]; way += [(x, z, 3 * S) for x, z in walk(3, at, (box[0] - .6, box[1] + 1.3))]; rests.append((box[0] - .6, box[1] + 1.3, 3 * S))
# evenly spaced and rounded off
def even(pts, step):
    out = [pts[0]]; left = step
    for a, b in zip(pts, pts[1:]):
        d = math.dist(a[:2], b[:2])
        while d > 1e-6 and left <= d: t = left / d; a = tuple(a[i] + (b[i] - a[i]) * t for i in range(3)); out.append(a); d = math.dist(a[:2], b[:2]); left = step
        left -= d
    return out
way = even(way, .05)
for _ in range(60): way = [way[0]] + [tuple((way[i - 1][c] + 2 * way[i][c] + way[i + 1][c]) / 4 for c in range(3)) for i in range(1, len(way) - 1)] + [way[-1]]
V, UV, KIND, FACE = [], [], [], []
def vert(x, y, z, u, v, kind): V.append((x, -z, y)); UV.append((u, v)); KIND.append(kind); return len(V) - 1
ACROSS = 7; along = 0.; last = None; low = 0
for i, (x, z, y) in enumerate(way):
    a, b = way[max(i - 2, 0)], way[min(i + 2, len(way) - 1)]; dx, dz = b[0] - a[0], b[1] - a[1]; l = math.hypot(dx, dz) or 1; sx, sz = -dz / l, dx / l
    along += .05; wob = .10 * math.sin(along * .9) + .05 * math.sin(along * 2.3); half = .30 + .07 * math.sin(along * .61 + 1); row = []
    for c in range(ACROSS):
        off = (c / (ACROSS - 1) * 2 - 1) * half + wob; px, pz = x + sx * off, z + sz * off; h = down(px, pz, y)
        if h is None or abs(h - y) > .45: h = None if y > .2 or h is not None else -.02
        if h is None: low += 1
        row.append(None if h is None else vert(px, h + .006, pz, (c / (ACROSS - 1) * 2 - 1) * half + 5, along, .1))
    if last:
        for c in range(ACROSS - 1):
            q = (last[c], last[c + 1], row[c + 1], row[c])
            if None not in q and max(V[k][2] for k in q) - min(V[k][2] for k in q) < .32: FACE.append(q)
    last = row
def flat(x, z, y, r, stretch=1.):
    n = max(3, int(r / .07)); grid = {}; turn = random.uniform(0, 6.28); seed = random.uniform(0, 50)
    for i in range(n + 1):
        for j in range(n + 1):
            u, v = (i / n * 2 - 1), (j / n * 2 - 1); ax, az = u * r * stretch, v * r; px, pz = x + ax * math.cos(turn) - az * math.sin(turn), z + ax * math.sin(turn) + az * math.cos(turn); h = down(px, pz, y)
            grid[i, j] = None if h is None or abs(h - y) > .4 else vert(px, h + .009, pz, u, v, .3)
    for i in range(n):
        for j in range(n):
            q = (grid[i, j], grid[i + 1, j], grid[i + 1, j + 1], grid[i, j + 1])
            if None not in q and max(V[k][2] for k in q) - min(V[k][2] for k in q) < .04: FACE.append(q)
for x, z, y in rests: flat(x, z, y, random.uniform(.55, .75), 1.2)
hands = 0; since = 2.
for i in range(20, len(way) - 5, 6):
    x, z, y = way[i]; a, b = way[i - 3], way[i + 3]; dx, dz = b[0] - a[0], b[1] - a[1]; l = math.hypot(dx, dz) or 1; dx, dz = dx / l, dz / l; since += .3
    if random.random() < .55: o = random.choice((-1, 1)) * random.uniform(.35, .75); flat(x - dz * o, z + dx * o, y, random.uniform(.02, .075), random.uniform(1, 1.8))
    if since > 3.2 and i > 100:  # a hand dragged along the wall
        for side in random.sample((-1, 1), 2):
            nx, nz = -dz * side, dx * side; run = random.uniform(.7, 1.2); rows = []; ok = True
            for j in range(13):
                t = j / 12; ox, oz = x + dx * t * run, z + dz * t * run; pair = []
                for up in (0, 1):
                    h = y + 1.18 + (t * run * (way[min(i + 20, len(way) - 1)][2] - y) if y % S > .05 else 0) - .10 * t * t + up * .13; hit = tree.ray_cast(Vector((ox, -oz, h)), Vector((nx, -nz, 0)), 1.5)
                    if not hit[0] or abs(hit[1].dot(Vector((nx, -nz, 0)))) < .8: ok = False; break
                    pair.append((hit[0].x - nx * .008, hit[0].z, -hit[0].y - nz * .008, hit[3]))
                if not ok: break
                rows.append(pair)
            if ok and max(p[3] for r in rows for p in r) - min(p[3] for r in rows for p in r) < .06:
                ids = [[vert(p[0], p[1], p[2], up, j / 12 * run, .5) for up, p in enumerate(r)] for j, r in enumerate(rows)]; FACE += [(a[0], a[1], b[1], b[0]) for a, b in zip(ids, ids[1:])]; hands += 1; since = 0; break
me = bpy.data.meshes.new("BloodTrail"); me.from_pydata(V, [], FACE); me.update()
for name, val in (("UVMap", UV), ("UV2", [(k, 0) for k in KIND])):
    layer = me.uv_layers.new(name=name)
    for loop in me.loops: layer.data[loop.index].uv = (val[loop.vertex_index][0], 1 - val[loop.vertex_index][1])
ob = bpy.data.objects.new("BloodTrail", me); [bpy.data.objects.remove(o) for o in list(bpy.data.objects) if o != ob]; bpy.context.collection.objects.link(ob); ob.select_set(True)
for p in me.polygons: p.use_smooth = True
bpy.ops.export_scene.gltf(filepath=f"{ROOT}/assets/models/building/blood_trail.glb", export_apply=True)
print("BLOOD TRAIL", round(along), "m long,", len(FACE), "faces,", hands, "hands,", low, "points over holes")
