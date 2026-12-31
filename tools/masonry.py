"""Shared by the scripts that build houses: bodies from plates, boxes and rods, ragged holes, baked light, export.
Everything is in game axes: x east, y up, z south, metres. Second UV: x = material number / 8, y = baked light.
make_building.py has its own older copy on purpose, so that its dice, and with them its floor plan, never change."""
import bpy, bmesh, math, os, numpy as np
from mathutils import Vector, Matrix, Euler
from mathutils.geometry import tessellate_polygon
OUT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))) + "/assets/models/building"
rng = np.random.default_rng(11); U = lambda a, b: float(rng.uniform(a, b))
B = lambda x, y, z: Vector((x, -z, y))
class Part:
    def __init__(s): s.bm = bmesh.new(); s.k = s.bm.faces.layers.int.new("kind")
def solid(p, pts, faces, kinds):
    """A closed body from points in game axes; its faces are turned outwards."""
    v = [p.bm.verts.new(B(*q)) for q in pts]; fs = []
    for f, k in zip(faces, kinds):
        try: n = p.bm.faces.new([v[i] for i in f])
        except ValueError: continue
        n[p.k] = k; fs.append(n)
    bmesh.ops.recalc_face_normals(p.bm, faces=fs)
def untangle(l):
    """Cuts off the little loops where a ragged outline crosses itself; they made slivers of wall hang across holes."""
    side = lambda a, b, c: (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]); l = list(l); again = True
    while again and len(l) > 4:
        again = False; n = len(l)
        for i in range(n):
            for j in range(i + 2, n):
                if i == 0 and j == n - 1: continue
                a, b, c, d = l[i], l[i + 1], l[j], l[(j + 1) % n]
                if side(a, b, c) * side(a, b, d) < 0 and side(c, d, a) * side(c, d, b) < 0:
                    l = l[:i + 1] + l[j + 1:] if j - i <= n - (j - i) else l[i + 1:j + 1]; again = True; break
            if again: break
    return l
def plate(p, outline, holes, frame, thick, kinds):
    """A flat shape with holes, pulled to a thickness. frame(u, v, w) gives the point; kinds = front, back, edge (or a list: the outline's edge, then each hole's)."""
    def ccw(q, want): return q if (sum((b[0] - a[0]) * (b[1] + a[1]) for a, b in zip(q, q[1:] + q[:1])) < 0) == want else q[::-1]
    loops = [ccw(untangle(outline), True)] + [ccw(untangle(h), False) for h in holes]; flat = [q for l in loops for q in l]; n = len(flat)
    tris = tessellate_polygon([[Vector((a, b, 0)) for a, b in l] for l in loops]); pts = [frame(a, b, 0) for a, b in flat] + [frame(a, b, thick) for a, b in flat]
    faces = [tuple(t) for t in tris] + [tuple(i + n for i in t) for t in tris]; area = lambda l: abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(l, l[1:] + l[:1]))) / 2; off = sum(area([flat[i] for i in f]) for f in tris) - area(loops[0]) + sum(area(l) for l in loops[1:])
    if abs(off) > 1e-3: import traceback; print("PLATE wrong by %.4f m2" % off, traceback.extract_stack()[-2].lineno, traceback.extract_stack()[-3].lineno)
    ks = [kinds[0]] * len(tris) + [kinds[1]] * len(tris); at = 0
    for c, l in enumerate(loops):
        m = len(l); edge = kinds[2][c] if isinstance(kinds[2], list) else kinds[2]
        for i in range(m): a, b = at + i, at + (i + 1) % m; faces.append((a, b, b + n, a + n)); ks.append(edge)
        at += m
    solid(p, pts, faces, ks)
def box(p, a, b, kind, turn=None):
    pts = [(x, y, z) for x in (a[0], b[0]) for y in (a[1], b[1]) for z in (a[2], b[2])]
    if turn is not None: c = [(a[i] + b[i]) / 2 for i in range(3)]; m = Euler(turn).to_matrix(); pts = [tuple(m @ Vector([q[i] - c[i] for i in range(3)]) + Vector(c)) for q in pts]
    solid(p, pts, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)], [kind] * 6)
def rod(p, pts, r, kind, seg=5):
    """A bent bar through these points."""
    rings = []; q = [Vector(t) for t in pts]
    for i, c in enumerate(q):
        d = (q[min(i + 1, len(q) - 1)] - q[max(i - 1, 0)]).normalized(); s = d.cross(Vector((0, 1, 0)) if abs(d.y) < .9 else Vector((1, 0, 0))).normalized(); t = d.cross(s)
        rings.append([tuple(c + (s * math.cos(a) + t * math.sin(a)) * r) for a in np.linspace(0, 2 * math.pi, seg, endpoint=False)])
    v = [x for g in rings for x in g]; f = [(i * seg + j, i * seg + (j + 1) % seg, (i + 1) * seg + (j + 1) % seg, (i + 1) * seg + j) for i in range(len(q) - 1) for j in range(seg)] + [tuple(range(seg)), tuple(range(len(v) - seg, len(v)))]
    solid(p, v, f, [kind] * len(f))
def chunk(p, at, r, kind):
    """A broken lump of masonry."""
    b2 = bmesh.new(); bmesh.ops.create_icosphere(b2, subdivisions=1, radius=1); m = Euler((U(0, 6), U(0, 6), U(0, 6))).to_matrix() @ Matrix.Diagonal((U(.6, 1.2), U(.4, .8), U(.6, 1.1)))
    ps = [Vector(at) + m @ (v.co * U(.72, 1.1)) * r for v in b2.verts]; fs = [tuple(v.index for v in f.verts) for f in b2.faces]; b2.free()
    solid(p, [tuple(a) for a in ps], fs, [kind] * len(fs))
def jag(x0, y0, x1, y1, amp=.16, step=.33):
    """Ragged hole around a rectangle, never reaching outside it."""
    out = []; per = [(x0, y0, x1, y0), (x1, y0, x1, y1), (x1, y1, x0, y1), (x0, y1, x0, y0)]
    for i, (a, b, c, d) in enumerate(per):
        n = max(2, round(math.hypot(c - a, d - b) / step)); nx, ny = [(0, 1), (-1, 0), (0, -1), (1, 0)][i]
        for j in range(n): k = j / n; w = U(0, amp) * (2.6 if j == 0 else 1); w2 = w if j else U(.1, .35); out.append((a + (c - a) * k + nx * w + (w2 if j == 0 and i in (0, 3) else -w2 if j == 0 else 0) * abs(ny), b + (d - b) * k + ny * w))
    return out
def finish(name, p, cut=0., info=True):
    bm = p.bm; bmesh.ops.triangulate(bm, faces=bm.faces)
    if cut:
        lo = [min(v.co[i] for v in bm.verts) for i in range(3)]; hi = [max(v.co[i] for v in bm.verts) for i in range(3)]
        big = lambda: [f for f in bm.faces if max(e.calc_length() for e in f.edges) > cut * 1.25 and f.calc_area() > .02]
        for i in range(3):
            for c in np.arange(math.floor(lo[i]) + .5, hi[i], cut):
                fs = [f for f in big() if min(v.co[i] for v in f.verts) < c - .02 and max(v.co[i] for v in f.verts) > c + .02]
                if fs: n = [0, 0, 0]; n[i] = 1; at = [0, 0, 0]; at[i] = c; bmesh.ops.bisect_plane(bm, geom=list({e for f in fs for e in f.edges}) + fs + list({v for f in fs for v in f.verts}), plane_co=at, plane_no=n)
        bmesh.ops.triangulate(bm, faces=bm.faces)
    if info:
        uv = bm.loops.layers.uv.new("UVMap"); bm.normal_update()
        for f in bm.faces:
            n = f.normal; ax = max(range(3), key=lambda i: abs(n[i]))
            for l in f.loops: c = l.vert.co; l[uv].uv = (c.y, c.z) if ax == 0 else (c.x, c.z) if ax == 1 else (c.x, c.y)
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free(); o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o); return o
bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = 24; sc.cycles.device = "CPU"; sc.render.bake.target = "VERTEX_COLORS"
sc.world = bpy.data.worlds.new("w"); sc.world.light_settings.distance = 7.
def bake(objs, hide=(), least={}):
    """least: material -> the darkest its baked light may get. Corners hidden under a window's frame would else smear across the wall."""
    for o in hide: o.hide_render = True
    for o in objs:
        me = o.data; me.materials.append(bpy.data.materials.get("M") or bpy.data.materials.new("M")); c = me.color_attributes.new("AO", "FLOAT_COLOR", "POINT"); me.color_attributes.active_color = c
        bpy.ops.object.select_all(action="DESELECT"); o.select_set(True); bpy.context.view_layer.objects.active = o; bpy.ops.object.bake(type="AO")
        n = len(me.vertices); a = np.empty(n * 4, np.float32); me.color_attributes["AO"].data.foreach_get("color", a); a = np.clip(a.reshape(-1, 4)[:, 0] * 1.05, 0, 1); me.color_attributes.remove(me.color_attributes["AO"])
        # a corner hidden inside another wall takes the light of its neighbours
        e = np.empty(len(me.edges) * 2, np.int32); me.edges.foreach_get("vertices", e); e = e.reshape(-1, 2)
        for _ in range(3):
            s = np.zeros(n); w = np.zeros(n)
            for i, j in ((0, 1), (1, 0)): ok = a[e[:, j]] > .02; np.add.at(s, e[:, i][ok], a[e[:, j]][ok]); np.add.at(w, e[:, i][ok], 1)
            dark = (a <= .02) & (w > 0); a[dark] = (s[dark] / w[dark]) * .7
        for _ in range(7):  # one dark corner under a frame must not streak across a whole wall
            s = np.zeros(n); w = np.zeros(n)
            for i, j in ((0, 1), (1, 0)): np.add.at(s, e[:, i], a[e[:, j]]); np.add.at(w, e[:, i], 1)
            a = np.maximum(a, .93 * s / np.maximum(w, 1))
        kind = np.empty(len(me.polygons), np.int32); me.attributes["kind"].data.foreach_get("value", kind); vi = np.empty(len(me.loops), np.int32); me.loops.foreach_get("vertex_index", vi); k = np.repeat(kind, 3); light = a[vi].copy()
        for m, lo in least.items(): light[k == m] = np.maximum(light[k == m], lo)
        lay = me.uv_layers.new(name="Info"); lay.data.foreach_set("uv", np.c_[(k + .05) / 8, 1 - light].astype(np.float32).ravel()); me.attributes.remove(me.attributes["kind"]); print("PART", o.name, "triangles", len(me.polygons), "light %.2f" % a.mean())
def save(objs, file):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs: o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=f"{OUT}/{file}.glb", export_format="GLB", use_selection=True, export_materials="NONE"); print("SAVED", file, os.path.getsize(f"{OUT}/{file}.glb") // 1024, "KB")


def pieces(me):
    """For every corner of a mesh, the number of the closed piece it belongs to."""
    n = len(me.vertices); e = np.empty(len(me.edges) * 2, np.int32); me.edges.foreach_get("vertices", e); e = e.reshape(-1, 2); lab = np.arange(n)
    while True:
        new = lab.copy(); np.minimum.at(new, e[:, 0], lab[e[:, 1]]); np.minimum.at(new, e[:, 1], lab[e[:, 0]]); new = new[new]
        if (new == lab).all(): return lab
        lab = new
def settle(objs, names):
    """Pushes one of two pieces that share a plane 4 mm forward, until none do. Returns what is left."""
    for _ in range(4):
        left = fights(objs, names, push=.004)
        if not left: break
    return fights(objs, names, say=True)
def fights(objs, names, gap=.0012, push=0., say=False):
    """Finds surfaces lying in the same plane and facing the same way: the graphics card cannot tell which is in front, and they flicker.
    Prints where, in game axes, and returns how many places there are."""
    tris = []; info = []; who = []; labs = [pieces(o.data) for o in objs]; moves = {}
    for n_o, o in enumerate(objs):
        me = o.data; v = np.empty(len(me.vertices) * 3, np.float64); me.vertices.foreach_get("co", v); v = v.reshape(-1, 3); f = np.empty(len(me.polygons) * 3, np.int32); me.polygons.foreach_get("vertices", f); k = np.empty(len(me.polygons), np.int32); me.attributes["kind"].data.foreach_get("value", k)
        t = v[f.reshape(-1, 3)]; tris.append(np.stack([t[..., 0], t[..., 2], -t[..., 1]], -1)); info.append(k); L = labs[n_o][f.reshape(-1, 3)[:, 0]]; who.append(np.c_[np.full(len(k), n_o), L])
    t = np.concatenate(tris); k = np.concatenate(info); n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]); a = np.linalg.norm(n, axis=1); ok = (a > 4e-3) & ~((n[:, 1] < -.9 * a) & (np.abs(t[:, :, 1].mean(1) / 4.8 - np.round(t[:, :, 1].mean(1) / 4.8)) < .02));   # undersides on the ground are never seen
    t, k, a = t[ok], k[ok], a[ok]; who = np.concatenate(who)[ok]; big = {}
    for w_, a_ in zip(map(tuple, who), a): big[w_] = big.get(w_, 0) + a_
    n = n[ok] / a[:, None]; c = t.mean(1); d = (n * c).sum(1)
    groups = {}
    for shift in (0, .5):
        for i, q in enumerate(map(tuple, np.c_[np.round(n * 200), np.floor(d / .004 + shift)].astype(int))): groups.setdefault((shift,) + q, []).append(i)
    from mathutils.bvhtree import BVHTree
    every = np.concatenate(tris); tree = None if push else BVHTree.FromPolygons(every.reshape(-1, 3).tolist(), np.arange(len(every) * 3).reshape(-1, 3).tolist()); dice = np.random.default_rng(1)
    def seen(at, m):
        """Somebody could stand where this spot shows: some way out of it is open for half a metre."""
        o = Vector(at) + Vector(m) * .004
        for _ in range(14):
            way = (Vector(m) * 1.0 + Vector(dice.normal(0, .75, 3))).normalized()
            if way.dot(Vector(m)) < .05: continue
            hit = tree.ray_cast(o, way, 40.)
            if hit[0] is None or (hit[3] > .3 and hit[1].dot(way) < 0): return True  # not from inside a hollow wall
        return False
    found = {}
    s_at = lambda q, w: w[0] * t[q, 0] + w[1] * t[q, 1] + w[2] * t[q, 2]
    for g in groups.values():
        if len(g) < 2 or (k[g] == k[g[0]]).all(): continue
        g = np.array(g); m = n[g[0]]; ax = int(np.argmax(np.abs(m))); uv = [i for i in range(3) if i != ax]; p = t[g][:, :, uv]
        lo, hi = p.min(1), p.max(1)
        for j, q in enumerate(g):
            near = (k[g] != k[q]) & (lo <= hi[j]).all(1) & (hi >= lo[j]).all(1)
            if not near.any(): continue
            for w in ((1/3, 1/3, 1/3), (.7, .15, .15), (.15, .7, .15), (.15, .15, .7)):
                s = w[0] * p[j, 0] + w[1] * p[j, 1] + w[2] * p[j, 2]; e = [(p[:, (i + 1) % 3, 0] - p[:, i, 0]) * (s[1] - p[:, i, 1]) - (p[:, (i + 1) % 3, 1] - p[:, i, 1]) * (s[0] - p[:, i, 0]) for i in range(3)]
                hit = ((e[0] > 1e-6) & (e[1] > 1e-6) & (e[2] > 1e-6)) | ((e[0] < -1e-6) & (e[1] < -1e-6) & (e[2] < -1e-6)); hit[j] = False; hit &= np.abs(d[g] - d[q]) < gap
                for h in g[hit]:
                    if k[h] != k[q] and (push or seen(s_at(q, w), m)):
                        x, y = tuple(who[h]), tuple(who[q]); low = min((x, y), key=lambda i: (big[i], i))
                        if x != y: moves.setdefault((low, tuple(np.round(m, 2)), round(float(d[q]), 2)), (m, float(d[q])))
                        found.setdefault((names[min(k[h], k[q])], names[max(k[h], k[q])]), {})[tuple(np.round(c[q] * 1.0).astype(int))] = tuple(np.round(c[q], 2)) + ("xyz"[ax],)
    if push:
        for (low, _, _), (m, at) in moves.items():
            me = objs[low[0]].data; ids = np.flatnonzero(labs[low[0]] == low[1])
            for i in ids:
                c_ = me.vertices[i].co
                if abs(c_.x * m[0] + c_.z * m[1] - c_.y * m[2] - at) < .0016: c_.x += m[0] * push; c_.z += m[1] * push; c_.y -= m[2] * push
    for pair, at in sorted(found.items(), key=lambda q: -len(q[1])) if say else []: print("FLICKER", *pair, len(at), "places, such as", *[tuple(float(x) if not isinstance(x, str) else x for x in q) for q in list(at.values())[:9]])
    return sum(len(a) for a in found.values())
