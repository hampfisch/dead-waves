"""What a body comes apart into. Writes assets/models/zombies/gore/
 torsos.glb: each person's torso torn into left chest, right chest and belly, with ragged flesh on every tear (names: PERSON__chest_l ...)
 bits.glb:   shared by all: bowels, half a rib cage, spine, liver, and the small stuff (lump, strip, shard, loop, scrap)
Colours sit in the vertices, UV2.y marks flesh, as cut_zombie.py does it. Run: Blender -b --factory-startup -P tools/make_gore.py, then an import"""
import bpy, bmesh, numpy as np, os, glob, sys
from mathutils import Vector, noise as mn
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); IN = ROOT + "/assets/models/zombies/people"; OUT = ROOT + "/assets/models/zombies/gore"; os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(4); MEAT, DARK, FAT, BONE = (.34, .035, .025), (.13, .012, .010), (.60, .40, .20), (.74, .66, .52)
def clear(): bpy.ops.wm.read_factory_settings(use_empty=True)
def out(name):
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=f"{OUT}/{name}.glb", export_format="GLB", export_animations=False, export_skins=False, export_materials="NONE", export_vertex_color="ACTIVE"); print("GORE", name, sum(len(o.data.polygons) for o in bpy.data.objects))
def paint(me, fn, flesh=True):
    for u in list(me.uv_layers): me.uv_layers.remove(u) if flesh else None
    if flesh:
        me.uv_layers.new(name="UVMap"); u = me.uv_layers.new(name="Parts")
        for d in u.data: d.uv = (.5 / 16, .25)
    c = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT"); me.color_attributes.active_color = c
    for v, d in zip(me.vertices, c.data): d.color = (*fn(v), 1)
def add(name, verts, faces, fn, smooth=True):
    me = bpy.data.meshes.new(name); me.from_pydata([tuple(v) for v in verts], [], faces); me.update(); bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    for p in me.polygons: p.use_smooth = smooth
    paint(me, fn); o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o); return o
def tube(path, radius, sides=7):  # radius: number or list
    path = [np.array(p, float) for p in path]; V, F = [], []; up = np.array([.13, .31, .94]); n = len(path); radius = [radius] * n if np.isscalar(radius) else radius
    for i, p in enumerate(path):
        t = path[min(i + 1, n - 1)] - path[max(i - 1, 0)]; t /= np.linalg.norm(t) + 1e-9; a = np.cross(up, t); a /= np.linalg.norm(a) + 1e-9; b = np.cross(t, a); up = b
        V += [p + (a * np.cos(q) + b * np.sin(q)) * radius[i] for q in np.linspace(0, 2 * np.pi, sides, endpoint=False)]
    for i in range(n - 1): F += [(i * sides + k, i * sides + (k + 1) % sides, (i + 1) * sides + (k + 1) % sides, (i + 1) * sides + k) for k in range(sides)]
    F += [tuple(range(sides))[::-1], tuple((n - 1) * sides + k for k in range(sides))]; return V, F
def join(parts):
    V, F = [], []
    for v, f in parts: F += [tuple(i + len(V) for i in q) for q in f]; V += list(v)
    return V, F
def lump(size, seed, sub=2, rough=.5, freq=9.):
    bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.); s = Vector((seed * 3.1, seed * 1.7, 0)); V = []
    for v in bm.verts: d = v.co.normalized(); V.append(np.array(d * (1 + rough * mn.noise(d * freq * .2 + s) + rough * .5 * mn.noise(d * freq * .6 + s))) * np.array(size))
    F = [tuple(x.index for x in f.verts) for f in bm.faces]; bm.free(); return V, F
def tinted(base, other, seed, share=.5):
    s = Vector((seed * 2.3, 0, seed)); a, b = np.array(base), np.array(other)
    def f(v): k = np.clip(mn.noise(v.co * 38 + s) * 1.6 + share - .1, 0, 1); return (a * (1 - k) + b * k) * (.75 + .5 * (mn.noise(v.co * 90 + s) + .5))
    return f
if "bits" in sys.argv or "--" not in sys.argv:
    clear()
    for k in range(2):  # bowels: one long wet coil
        p = np.zeros(3); d = np.array([1., 0, 0]); path = []; r = []
        for i in range(74): d = d + rng.normal(0, .52, 3) * np.array([1, 1, .7]) - p * 3.4; d /= np.linalg.norm(d); p = p + d * .021; path.append(p.copy()); r.append(.0150 + .0028 * np.sin(i * 1.25))
        r[0] = r[-1] = .006; add("Guts_%d" % k, *tube(path, r, 6), tinted((.50, .16, .13), (.26, .028, .03), k + 1, .35))
    parts = []  # half a rib cage with its spine
    for i in range(7):
        y = i * .036; R = .105 + .030 * np.sin(i / 6 * 2.6); L = rng.uniform(.55, 1.)
        parts.append(tube([(R * np.sin(a) * .95, R * .85 * (1 - np.cos(a)) - .02, y - .035 * a / 2.6 + 0) for a in np.linspace(0, 2.6 * L, 8)], [.0068] * 7 + [.003], 5))
    parts += [lump((.021, .023, .015), 20 + i, 1, .5) for i in range(8)]
    for i in range(8): parts[-8 + i] = ([v + np.array([0, -.022, i * .034 - .012]) for v in parts[-8 + i][0]], parts[-8 + i][1])
    add("Ribs", *join(parts), tinted(BONE, MEAT, 5, .42))
    film = [lump((.050, .009, .075), 31, 2, .8)]; film[0] = ([v + np.array([.075, .030, .10]) for v in film[0][0]], film[0][1]); add("Meat_wall", *join(film), tinted(MEAT, FAT, 6, .2))
    parts = [([v + np.array([.012 * np.sin(i * .5), 0, i * .032]) for v in lump((.019, .021, .0145), 50 + i, 1, .6)[0]], lump((.019, .021, .0145), 50 + i, 1, .6)[1]) for i in range(8)] + [tube([(0, .012, -.05), (.005, .010, .1), (.01, .012, .30)], [.004, .006, .003], 5)]; add("Spine", *join(parts), tinted(BONE, MEAT, 8, .48))
    add("Liver", *lump((.085, .055, .034), 9, 3, .45, 5), tinted((.20, .022, .018), (.30, .03, .025), 9)); add("Lung", *lump((.052, .040, .095), 12, 3, .5, 7), tinted((.52, .17, .15), MEAT, 12))
    add("Bit_lump", *lump((.030, .024, .019), 13, 2, .9, 11), tinted(MEAT, DARK, 13)); add("Bit_strip", *lump((.055, .012, .008), 14, 2, .9, 13), tinted(MEAT, FAT, 14, .25)); add("Bit_shard", *join([lump((.040, .0068, .0055), 15, 1, .6), ([v + np.array([-.02, 0, 0]) for v in lump((.017, .012, .011), 16, 1, .9)[0]], lump((.017, .012, .011), 16, 1, .9)[1])]), tinted(BONE, MEAT, 15, .35))
    path = [(np.cos(a) * (.030 + .006 * a), np.sin(a) * .03, .006 * a) for a in np.linspace(0, 5.4, 15)]; add("Bit_loop", *tube(path, [.005] + [.0105] * 13 + [.004], 6), tinted((.50, .16, .13), (.26, .03, .03), 17, .35)); add("Bit_scrap", *lump((.036, .031, .0065), 18, 2, 1.1, 12), tinted(FAT, MEAT, 18, .6))
    out("bits")
if "torsos" in sys.argv or "--" not in sys.argv:
    keep = []; clear()
    for f in sorted(glob.glob(IN + "/*.glb")):
        who = os.path.basename(f)[:-4]; old = set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=f); new = [o for o in bpy.data.objects if o not in old]; body = next(o for o in new if o.name.startswith("Body")); me = body.data
        bm = bmesh.new(); bm.from_mesh(me); uv2 = bm.loops.layers.uv[1]; uv1 = bm.loops.layers.uv[0]
        bmesh.ops.delete(bm, geom=[q for q in bm.faces if int(q.loops[0][uv2].uv.x * 16) != 0], context="FACES"); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.0004)
        zs = [v.co.z for v in bm.verts]; waist = min(zs) + (max(zs) - min(zs)) * .43; part = bm.faces.layers.int.new("p"); s = Vector((hash(who) % 97, 3, 1)) if False else Vector((len(who) * 1.7, 3, 1))
        bmesh.ops.triangulate(bm, faces=bm.faces)
        for q in bm.faces: c = q.calc_center_median(); w = mn.noise(c * 14 + s) * .045 + mn.noise(c * 40 + s) * .02; q[part] = 2 if c.z + w < waist else (0 if c.x + w * .9 + .02 > 0 else 1)
        for label, name in enumerate(("chest_l", "chest_r", "belly")):
            b = bm.copy(); pl = b.faces.layers.int["p"]; bmesh.ops.delete(b, geom=[q for q in b.faces if q[pl] != label], context="FACES"); u1, u2 = b.loops.layers.uv[0], b.loops.layers.uv[1]; col = b.verts.layers.float_color.new("Col")
            for v in b.verts: v[col] = (1, 1, 1, 1)
            for q in b.faces:  # the stumps where arms, legs and neck were
                if q.loops[0][u2].uv.y < .5:
                    for l in q.loops: g = mn.noise(l.vert.co * 45 + s); l.vert[col] = (*np.clip(np.array(BONE if g > .42 else (MEAT if g > -.2 else DARK)) * (1 + .5 * g), .005, 1), 1)
            todo = {e for e in b.edges if len(e.link_faces) == 1}; caps = []
            while todo:
                e = todo.pop(); loop = [e.verts[0], e.verts[1]]
                while True:
                    nx = next((x for x in loop[-1].link_edges if x in todo), None)
                    if nx is None: break
                    todo.discard(nx); loop.append(nx.other_vert(loop[-1]))
                if loop[0] is loop[-1]: loop.pop()
                if len(loop) < 6: continue
                c = sum((v.co for v in loop), Vector()) / len(loop); mid = sum((v.co for v in b.verts), Vector()) / len(b.verts); inward = (mid - c).normalized(); rings = []
                span = sum((v.co - c).length for v in loop) / len(loop)
                for k, dish, tone in ((1., 0., DARK), (.86, .010, MEAT), (.62, .34, MEAT), (.30, .55, DARK)):  # hollow, with ragged walls
                    ring = []
                    for v in loop:
                        wob = mn.noise(v.co * 60 + s * k); n = b.verts.new(c + (v.co - c) * k * (1 + .16 * wob * (k < 1)) + inward * dish * span * (1 + .5 * wob)); t = np.array(tone) * (1 + .7 * wob)
                        if k == .86 and wob > .12: t = np.array(FAT) * .9
                        if k == .62 and mn.noise(v.co * 25 + s) > .18: t = np.array(BONE) * .8
                        n[col] = (*np.clip(t, .005, 1), 1); ring.append(n)
                    rings.append(ring)
                m = b.verts.new(c + inward * span * .60); m[col] = (*DARK, 1); N = len(loop); L0 = next(l for l in e.link_faces[0].loops if l.edge is e) if e.is_valid and e.link_faces else None; flip = bool(L0 and L0.vert is loop[0])
                for i in range(N):
                    j = (i + 1) % N; tris = []
                    for a, d in zip(rings, rings[1:]): tris += [(a[i], a[j], d[j]), (a[i], d[j], d[i])]
                    tris.append((rings[-1][i], rings[-1][j], m))
                    for t in tris:
                        try: caps.append(b.faces.new(t[::-1] if flip else t))
                        except ValueError: pass
            for q in caps:
                q.smooth = True
                for l in q.loops: l[u2].uv = (.5 / 16, .25)
            obj = bpy.data.meshes.new(f"{who}__{name}"); b.to_mesh(obj); b.free(); co = sum((v.co for v in obj.vertices), Vector()) / len(obj.vertices); obj.transform(__import__("mathutils").Matrix.Translation(-co)); obj.color_attributes.active_color = obj.color_attributes["Col"]
            o = bpy.data.objects.new(obj.name, obj); bpy.context.collection.objects.link(o); o.location = co; keep.append(o); mod = o.modifiers.new("d", "DECIMATE"); mod.ratio = min(1, 1100 / max(1, len(obj.polygons))); bpy.context.view_layer.objects.active = o; bpy.ops.object.modifier_apply(modifier="d")
            for extra in [x.name for x in o.data.color_attributes if x.name != "Col"]: o.data.color_attributes.remove(o.data.color_attributes[extra])
        bm.free()
        for o in new: bpy.data.objects.remove(o)
        print("TORSO", who, [len(o.data.polygons) for o in keep[-3:]])
    out("torsos")
