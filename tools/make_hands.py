"""Bakes the skin of the player's hands and writes the two jointed hands. Blender:
  Blender -b --factory-startup -P tools/make_hands.py -- [paint] [model]
Needs assets_src/hands/human_base_meshes_bundle.blend (Blender Studio, CC0) and the MakeHuman skins (CC0)."""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, numpy as np
bpy.ops.wm.read_factory_settings(use_empty=True)
from hand_rig import *
OUT = f"{ROOT}/assets/models/hands"; os.makedirs(OUT, exist_ok=True)
JOB = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["paint", "model", "sleeve"]
SIZE = int(next((a[5:] for a in JOB if a.startswith("size=")), 2048))


def line(P, pts):
    """Distance of every point to a polyline."""
    best = np.full(len(P), 9.)
    for a, b in zip(pts[:-1], pts[1:]):
        t = np.clip((P - a) @ (b - a) / ((b - a) @ (b - a)), 0, 1)[:, None]; best = np.minimum(best, np.linalg.norm(P - a - t * (b - a), axis=1))
    return best


def curve(pts, n=8):
    """Catmull-Rom through the points."""
    p = [np.array(v, float) for v in pts]; p = [2 * p[0] - p[1]] + p + [2 * p[-1] - p[-2]]; out = []
    for i in range(1, len(p) - 2):
        for t in np.linspace(0, 1, n, endpoint=False):
            out.append(.5 * (2 * p[i] + (p[i + 1] - p[i - 1]) * t + (2 * p[i - 1] - 5 * p[i] + 4 * p[i + 1] - p[i + 2]) * t * t + (3 * p[i] - p[i - 1] - 3 * p[i + 1] + p[i + 2]) * t ** 3))
    return out + [p[-2]]


def drop(P, N, pts, up):
    """Puts points given as x, y (millimetres) onto the back (up = 1) or the palm (up = -1)."""
    s = N[:, 2] * up > .15; Q = P[s]; return [Q[np.linalg.norm(Q[:, :2] - np.array(v) / 1000, axis=1).argmin()] for v in pts]


def even(pts):
    """More points between the few given, each still on the skin's height, smoothed along the way."""
    p = np.array(curve(pts, 6)); 
    for _ in range(6): p[1:-1] = .5 * p[1:-1] + .25 * (p[:-2] + p[2:])
    return p[::3]


def masks(P, Q, fs, J):
    fn = norm(np.cross(P[Q[:, 1]] - P[Q[:, 0]], P[Q[:, 2]] - P[Q[:, 0]])); N = np.zeros_like(P)
    for i in range(4): np.add.at(N, Q[:, i], fn)
    N = norm(N); n = len(P); own = np.full(n, -1); M = {k: np.zeros(n) for k in ("nail", "rim", "back", "crease", "fold", "flush", "vein", "pad", "tendon", "along", "lunula")}
    A = np.concatenate([Q[:, [0, 1]], Q[:, [1, 2]], Q[:, [2, 3]], Q[:, [3, 0]]]); A = np.concatenate([A, A[:, ::-1]]); deg = np.bincount(A[:, 0], minlength=n)
    def soft(v, times):
        for _ in range(times): v = .4 * v + .6 * np.bincount(A[:, 0], v[A[:, 1]], n) / deg
        return v
    back = N[:, 2].copy(); rest = frames(J, 1)
    for k, (f, sets) in enumerate(FINGERS.items()):
        v = np.unique(Q[np.isin(fs, sets)]); own[v] = k; m = rest[f + "2"]; back[v] = -(N[v] @ m[:3, 2])                       # the hinge frame looks at the palm
    back = soft(back, 25)
    for k, (f, sets) in enumerate(FINGERS.items()):
        j = J[f]
        nail = np.unique(Q[fs == sets[3]]); M["nail"][nail] = 1
        c = P[nail].mean(0); d = rest[f + "3"][:3, 1]; far = (P - c) @ d; reach = far[nail].max()
        near = np.min(np.linalg.norm(P[:, None] - P[nail][None], axis=2), 1); M["rim"] = np.maximum(M["rim"], np.where(own == k, smooth(.0022, .0002, near), 0) * (1 - M["nail"]))
        M["lunula"][nail] = smooth(-.2, -.85, far[nail] / reach)
        along = np.zeros(n); s = 0
        for i in range(3):
            t = (P - j[i]) @ norm(j[i + 1] - j[i]); L = np.linalg.norm(j[i + 1] - j[i]); along[t > 0] = (s + np.minimum(t, L * 1.6))[t > 0]; s += L
        mine = own == k; M["along"][mine] = along[mine]
        M["pad"][mine] = (smooth(0, .012, (P - j[2]) @ norm(j[3] - j[2])) * smooth(.1, -.4, back))[mine]
        for i, (jj, wide) in enumerate(((j[0], .010), (j[1], .0085), (j[2], .0048))):
            d = norm(j[min(i + 1, 3)] - j[i]); t = np.abs((P - jj) @ d); near = (np.linalg.norm(P - jj, axis=1) < .02)
            b = smooth(wide, 0, t) * near * smooth(.1, .75, back); ok = mine if i else (own == k) | ((own < 0) & near)
            M["crease"][ok] = np.maximum(M["crease"], b * (.35 if i == 0 else 1))[ok]; M["flush"][ok] = np.maximum(M["flush"], smooth(wide * 1.8, 0, t) * near * smooth(0, .8, back) * .8)[ok]
            if i:
                for off, deep in ((0, 1), (.0022, .5)) if i == 1 else ((0, 1),):
                    M["fold"][mine] = np.maximum(M["fold"], deep * smooth(.0011, 0, np.abs((P - jj) @ d + off)) * near * smooth(.15, -.35, back))[mine]
        w = j[0] + norm(j[1] - j[0]) * (.019 if f != "thumb" else 0); d = norm(j[1] - j[0]); M["fold"][mine] = np.maximum(M["fold"], smooth(.0012, 0, np.abs((P - w) @ d)) * smooth(.1, -.4, back) * .9)[mine]
        M["flush"][mine] = np.maximum(M["flush"], smooth(.004, .016, (P - j[2]) @ norm(j[3] - j[2])) * .75)[mine]
    M["own"] = own; M["back"] = back; M["N"] = N
    for pts, wide, deep in ([(86, 24), (74, 12), (66, -8), (66, -26), (70, -42)], .0011, 1), ([(74, 26), (60, 16), (48, -4), (40, -24)], .0011, .9), ([(76, 28), (60, 20), (44, 11), (28, 3), (12, 2)], .0013, 1.1), ([(-4, 24), (-2, 8), (-1, -10), (-3, -24)], .001, .8), ([(-9, 22), (-7, 6), (-7, -12), (-9, -22)], .0009, .5):
        M["fold"] = np.maximum(M["fold"], deep * smooth(wide * 1.7, 0, line(P, curve(even(drop(P, N, pts, -1))))) * smooth(.1, -.2, back))
    for pts, wide in ([(72, -26), (56, -22), (40, -14), (20, -14), (-10, -16), (-60, -18)], .0021), ([(74, 9), (58, 6), (44, -4), (38, -14)], .0018), ([(56, 6), (40, 14), (22, 16), (0, 18), (-40, 14)], .002), ([(70, -10), (60, -14), (54, -22)], .0014), ([(66, -37), (52, -32), (38, -28), (20, -14)], .0016):
        M["vein"] = np.maximum(M["vein"], smooth(wide * 1.9, 0, line(P, curve(even(drop(P, N, pts, 1))))) * smooth(0, .5, back))
    for f, a in (("index", 9), ("middle", 2), ("ring", -6), ("pinky", -13)):
        k = J[f][0] * 1000; M["tendon"] = np.maximum(M["tendon"], smooth(.0042, 0, line(P, curve(even(drop(P, N, [(k[0] - 4, k[1]), (k[0] * .6, k[1] * .7 + a * .3), (24, a)], 1))))) * smooth(.2, .7, back) * smooth(.012, .03, P[:, 0]))
    M["flush"] = np.maximum(M["flush"], smooth(-.2, -.7, back) * .35 * (own < 0))
    for k, t in (("fold", 2), ("vein", 8), ("tendon", 10), ("flush", 25), ("crease", 6), ("pad", 12), ("nail", 1)): M[k] = soft(M[k], t)
    return M


# ---------------------------------------------------------------- a small language for shader nodes
class V:
    tree = None
    def __init__(s, sock): s.s = sock
    @classmethod
    def math(c, op, *a):
        n = c.tree.nodes.new("ShaderNodeMath"); n.operation = op
        for i, v in enumerate(a):
            if isinstance(v, V): c.tree.links.new(v.s, n.inputs[i])
            else: n.inputs[i].default_value = v
        return V(n.outputs[0])
    def __add__(s, o): return V.math("ADD", s, o)
    def __radd__(s, o): return V.math("ADD", o, s)
    def __mul__(s, o): return V.math("MULTIPLY", s, o)
    def __rmul__(s, o): return V.math("MULTIPLY", o, s)
    def __sub__(s, o): return V.math("SUBTRACT", s, o)
    def __rsub__(s, o): return V.math("SUBTRACT", o, s)
def step(a, b, x):
    n = V.tree.nodes.new("ShaderNodeMapRange"); n.interpolation_type = "SMOOTHSTEP"; V.tree.links.new(x.s, n.inputs[0]); n.inputs[1].default_value, n.inputs[2].default_value = a, b; return V(n.outputs[0])
def attr(k): n = V.tree.nodes.new("ShaderNodeAttribute"); n.attribute_name = k; return V(n.outputs["Fac"])
def place(scale=(1, 1, 1)):
    t = V.tree.nodes.new("ShaderNodeTexCoord"); m = V.tree.nodes.new("ShaderNodeMapping"); V.tree.links.new(t.outputs["Object"], m.inputs[0]); m.inputs["Scale"].default_value = scale; return m.outputs[0]
def noise(size, detail=3, rough=.55, stretch=(1, 1, 1)):
    """size in millimetres"""
    n = V.tree.nodes.new("ShaderNodeTexNoise"); V.tree.links.new(place(stretch), n.inputs["Vector"]); n.inputs["Scale"].default_value = 1000 / size; n.inputs["Detail"].default_value = detail; n.inputs["Roughness"].default_value = rough; return V(n.outputs[0])
def cells(size, stretch=(1, 1, 1), kind="DISTANCE_TO_EDGE"):
    n = V.tree.nodes.new("ShaderNodeTexVoronoi"); n.feature = kind; V.tree.links.new(place(stretch), n.inputs["Vector"]); n.inputs["Scale"].default_value = 1000 / size; return V(n.outputs["Distance"])
def mix(a, b, t, how="MIX"):
    n = V.tree.nodes.new("ShaderNodeMix"); n.data_type = "RGBA"; n.blend_type = how
    for sock, v in ((n.inputs[6], a), (n.inputs[7], b), (n.inputs[0], t)):
        if isinstance(v, V): V.tree.links.new(v.s, sock)
        else: sock.default_value = (*v, 1) if isinstance(v, tuple) else v
    return V(n.outputs[2])


def paint():
    P, Q, fs, U, J, _ = cut(3); M = masks(P, Q, fs, J); low = mesh("low", *cut(2)[:2], cut(2)[3]); high = mesh("high", P, Q, U)
    bpy.data.objects.remove(bpy.data.objects["GEO-body_male_realistic"])
    for k, v in M.items():
        if k in ("own", "N"): continue
        a = high.data.attributes.new(k, "FLOAT", "POINT"); a.data.foreach_set("value", v.astype(np.float32))
    mat = bpy.data.materials.new("skin"); mat.use_nodes = True; T = V.tree = mat.node_tree; T.nodes.clear(); high.data.materials.append(mat)
    nail, rim, back, crease, fold, flush, vein, pad, tendon, along, lunula = (attr(k) for k in ("nail", "rim", "back", "crease", "fold", "flush", "vein", "pad", "tendon", "along", "lunula"))
    dorsal = step(-.15, .45, back); skin = 1 - nail; big, mid, fine = noise(26, 4), noise(5, 4), noise(.9, 3)
    ao = T.nodes.new("ShaderNodeAmbientOcclusion"); ao.inputs["Distance"].default_value = .009; ao.samples = 16; hollow = V(ao.outputs["AO"])
    # relief, in millimetres
    lines = step(0, .13, cells(1.25, (1, 1.25, 1))) * .6 + step(0, .16, cells(.62, (1.3, 1, 1))) * .4          # the net of tiny lines on the back of a hand
    wave = V.math("SINE", along * (6283 / 1.55) + noise(3.2, 2) * 7)                                         # folded skin over a knuckle
    prints = V.math("SINE", V.math("MULTIPLY", cells(9, kind="F1") * 9 + noise(5, 1) * 2.2, 6.283 / .52))
    tall = (lines * dorsal * .055 + (step(0, .2, cells(1.9, (1, 1.6, 1))) * .04 + fine * .03) * (1 - dorsal) + mid * .05 + crease * step(-.55, .5, wave) * .24 - fold * .62
            + prints * pad * .012 + vein * .42 * (noise(14, 1) * .6 + .7) + tendon * .42) * skin + nail * (noise(1.1, 2, stretch=(.05, 1, 1)) * .03) - rim * .12
    # colour
    c = mix((.385, .200, .125), (.475, .270, .178), big); c = mix(c, (.52, .305, .225), (1 - dorsal) * .75)      # tanned back, paler palm
    c = mix(c, (.50, .155, .105), flush * (mid * .55 + .50)); c = mix(c, (.33, .26, .27), vein * dorsal * .58)
    c = mix(c, (.56, .21, .15), step(.52, .74, noise(9, 4)) * .42); c = mix(c, (.33, .165, .10), step(.665, .72, noise(3.1, 2)) * dorsal * .35)      # blotches, freckles
    c = mix(c, (.27, .125, .085), V.math("MINIMUM", fold * .80 + crease * step(.2, -.8, wave) * .48, 1.)); c = mix(c, (.36, .20, .135), (1 - lines) * dorsal * .24)
    n_ = mix((.46, .245, .185), (.60, .42, .345), step(.35, 1, lunula)); n_ = mix(n_, (.20, .13, .09), step(.45, .75, noise(4, 4)) * .3); c = mix(c, n_, step(.3, .8, nail))
    c = mix(c, (.22, .10, .075), rim * .42)
    # a day in the desert: dust in the hollows, oil and soot from the guns, dirt under the nails
    dirt = step(.42, .68, noise(17, 5, .62)); sink = step(.93, .55, hollow); grime = V.math("MINIMUM", dirt * .50 + sink * .50 + fold * .35 + (1 - lines) * .10 * dorsal + rim * .55 + crease * step(.1, -.9, wave) * .22, 1.)
    c = mix(c, (.105, .070, .046), grime * (.60 - nail * .3)); c = mix(c, (.045, .038, .034), step(.60, .74, noise(11, 6, .68)) * (pad * .6 + .32) * .7)
    c = mix(c, (.55, .41, .27), step(.5, .75, noise(23, 3)) * dorsal * .16)
    rough = (.56 + fine * .10 - flush * .05 + (1 - lines) * .08) * skin + nail * (.27 + mid * .12) + grime * .16 - pad * .06
    AO = step(.25, 1.0, hollow)
    emit = T.nodes.new("ShaderNodeEmission"); out = T.nodes.new("ShaderNodeOutputMaterial"); bsdf = T.nodes.new("ShaderNodeBsdfDiffuse"); bump = T.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 1; bump.inputs["Distance"].default_value = .001; T.links.new(tall.s, bump.inputs["Height"]); T.links.new(bump.outputs[0], bsdf.inputs["Normal"])
    pack = T.nodes.new("ShaderNodeCombineColor"); [T.links.new(v.s, pack.inputs[i]) for i, v in enumerate((AO, rough, nail))]
    # bake from the finest sculpt onto the game's
    sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = 6; sc.cycles.use_denoising = False
    try: pr = bpy.context.preferences.addons["cycles"].preferences; pr.compute_device_type = "METAL"; pr.get_devices(); [setattr(d, "use", True) for d in pr.devices]; sc.cycles.device = "GPU"
    except Exception as e: print("no GPU", e)
    lm = bpy.data.materials.new("bake"); lm.use_nodes = True; low.data.materials.append(lm); tex = lm.node_tree.nodes.new("ShaderNodeTexImage"); lm.node_tree.nodes.active = tex
    b = sc.render.bake; b.use_selected_to_active = True; b.cage_extrusion = .0012; b.max_ray_distance = .003; b.margin = 24; b.margin_type = "EXTEND"
    high.select_set(True); low.select_set(True); bpy.context.view_layer.objects.active = low
    for name, kind, col in (("skin_albedo", "EMIT", c.s), ("skin_orm", "EMIT", pack.outputs[0]), ("skin_normal", "NORMAL", None)):
        im = bpy.data.images.new(name, SIZE, SIZE); im.colorspace_settings.name = "sRGB" if name == "skin_albedo" else "Non-Color"; tex.image = im
        if col: T.links.new(col, emit.inputs[0]); T.links.new(emit.outputs[0], out.inputs[0])
        else: T.links.new(bsdf.outputs[0], out.inputs[0])
        bpy.ops.object.bake(type=kind); im.filepath_raw = f"{OUT}/{name}.png"; im.file_format = "PNG"; im.save(); print("baked", name)


def model():
    P, Q, fs, U, J, _ = cut(2); bpy.data.objects.remove(bpy.data.objects["GEO-body_male_realistic"]); names, W = weights(P, Q, fs, J)
    under = smooth(-.026, -.050, P[:, 0]); t = P[:, 0] < -.02; mid = np.array([0, *P[t][:, 1:].mean(0)]); thin = 1 - .4 * under[:, None]     # slimmer inside the cuff, so no skin shows through
    P = np.where(under[:, None] > 0, np.c_[P[:, 0], (mid + (P - mid) * thin)[:, 1:]], P)
    for side, name in ((1, "right"), (-1, "left")):
        p, q, u, j = (P, Q, U, J) if side > 0 else mirror(P, Q, U, J); o = mesh("Hand", p, q, u); mt = bpy.data.materials.get("skin_") or bpy.data.materials.new("skin_"); o.data.materials.append(mt)
        a = bpy.data.armatures.new("Rig"); r = bpy.data.objects.new("Rig", a); bpy.context.scene.collection.objects.link(r); bpy.context.view_layer.objects.active = r; bpy.ops.object.mode_set(mode="EDIT"); F = frames(j, side)
        for n, (parent, head, tail, _u) in bones(j).items():
            e = a.edit_bones.new(n); e.head = head; e.tail = tail; e.matrix = Matrix(F[n]); e.length = float(np.linalg.norm(tail - head)); e.parent = a.edit_bones[parent] if parent else None
        bpy.ops.object.mode_set(mode="OBJECT")
        for i, n in enumerate(names):
            g = o.vertex_groups.new(name=n)
            for v in np.nonzero(W[:, i])[0]: g.add([int(v)], float(W[v, i]), "REPLACE")
        o.parent = r; m = o.modifiers.new("Rig", "ARMATURE"); m.object = r
        bpy.ops.object.select_all(action="DESELECT"); o.select_set(True); r.select_set(True)
        bpy.ops.export_scene.gltf(filepath=f"{OUT}/hand_{name}.glb", use_selection=True, export_animations=False, export_tangents=True, export_materials="EXPORT", export_yup=True)
        o.name = r.name = "done"; print(name, len(p), "points", len(q) * 2, "triangles")


BEND = float(next((a[5:] for a in JOB if a.startswith("bend=")), 14))


def sleeve():
    """The sleeve of a field shirt: a tube of cloth pushed up the arm in a cloth simulation, so its folds are real ones, and a buttoned cuff."""
    AROUND, ALONG, LONG, SQUEEZE = 60, 52, .32, .040
    def arm(x):  # half width and half height of the forearm, x metres behind the wrist
        t = np.clip(x / .22, 0, 1); return .0315 + .0185 * t ** .8, .0245 + .0225 * t ** .8
    def tube(n, m, x0, x1, gap, lip=None):
        X = np.linspace(x0, x1, m); a = np.linspace(0, 2 * np.pi, n, endpoint=False); w, h = arm(X); g = gap(X)
        P = np.stack([-np.repeat(X, n), (np.outer(w + g, np.cos(a))).ravel(), (np.outer(h + g, np.sin(a))).ravel() - .001], 1)
        i = np.arange(m - 1)[:, None] * n + np.arange(n)[None]; j = np.arange(m - 1)[:, None] * n + (np.arange(n)[None] + 1) % n
        Q = np.stack([i, i + n, j + n, j], 2).reshape(-1, 4); return P, Q
    sc = bpy.context.scene; body_, bq = tube(48, 40, -.01, .36, lambda x: 0 * x - .0015); solid = mesh("arm", body_, bq); solid.modifiers.new("c", "COLLISION"); solid.collision.thickness_outer = .0015; solid.collision.cloth_friction = 12
    P, Q = tube(AROUND, ALONG, .052, .052 + LONG, lambda x: .0050 + .0085 * smooth(.05, .13, x)); rng = np.random.default_rng(5)
    P += np.repeat(rng.normal(0, .0011, (ALONG, 1, 3)) * [1, 1, 1], AROUND, 1).reshape(-1, 3) + rng.normal(0, .0005, P.shape); o = mesh("cloth", P, Q)
    g = o.vertex_groups.new(name="pin"); ring0 = list(range(AROUND * 2)); ring1 = list(range(AROUND * (ALONG - 2), AROUND * ALONG)); g.add(ring0 + ring1, 1, "REPLACE")
    o.shape_key_add(name="long"); k = o.shape_key_add(name="pushed"); 
    for v in ring1: k.data[v].co.x += SQUEEZE; k.data[v].co.y += .004
    k.value = 0; k.keyframe_insert("value", frame=1); k.value = 1; k.keyframe_insert("value", frame=26)
    c = o.modifiers.new("Cloth", "CLOTH"); t = c.settings; t.quality = 7; t.mass = .22; t.tension_stiffness = t.compression_stiffness = 30; t.shear_stiffness = 12; t.bending_stiffness = BEND; t.effector_weights.gravity = .45; t.vertex_group_mass = "pin"; t.pin_stiffness = 1
    c.collision_settings.distance_min = .0016; c.collision_settings.use_self_collision = True; c.collision_settings.self_distance_min = .0014; c.collision_settings.collision_quality = 3
    sc.frame_start, sc.frame_end = 1, 44; c.point_cache.frame_end = 44
    for f in range(1, 45): sc.frame_set(f)
    e = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh(); C = np.empty(len(e.vertices) * 3); e.vertices.foreach_get("co", C); C = C.reshape(ALONG, AROUND, 3)
    def finer(v, axis, wrap):                                    # twice the points, on a smooth curve through the old ones
        g = lambda k: np.roll(v, -k, axis) if wrap else np.take(v, np.clip(np.arange(v.shape[axis]) + k, 0, v.shape[axis] - 1), axis)
        half = (9 * (v + g(1)) - g(-1) - g(2)) / 16; out = np.stack([v, half], axis + 1).reshape([v.shape[i] * (2 if i == axis else 1) for i in range(3)]); return out if wrap else np.take(out, np.arange(out.shape[axis] - 1), axis)
    for _ in range(2): C[1:-1] = .5 * C[1:-1] + .125 * (C[:-2] + C[2:] + np.roll(C, 1, 1)[1:-1] + np.roll(C, -1, 1)[1:-1])   # washed soft
    C = finer(finer(C, 1, True), 0, False); ALONG, AROUND = C.shape[:2]
    a = np.linspace(0, 2 * np.pi, AROUND, endpoint=False)
    # the cuff, from inside its hem to where it meets the sleeve: (behind the wrist, how far off the skin)
    prof = [(.050, .0030), (.030, .0022), (.0142, .0024), (.0128, .0034), (.0130, .0046), (.0150, .0052), (.0172, .0050), (.0182, .0046), (.0195, .0051), (.030, .0056), (.040, .0056), (.0465, .0051), (.0475, .0046), (.0490, .0052), (.0515, .0054)]
    rows = []
    for x, gap in prof:
        w, h = arm(np.array(x)); lap = .0016 * smooth(-.25, -.17, np.sin(a - 2.55)) * smooth(-.6, .2, np.cos(a - 2.55)); wob = .0006 * np.sin(a * 3 + x * 90) + .0004 * np.sin(a * 7 + 1)
        rows.append(np.stack([np.full(AROUND, -x) + .0008 * np.sin(a * 2 + .5), (w + gap + lap + wob) * np.cos(a), (h + gap + lap + wob) * np.sin(a) - .001], 1))
    R = np.concatenate([np.array(rows), C[1:]]); m = len(R); n = AROUND
    P = np.concatenate([R, R[:, :1]], 1); n1 = n + 1                          # a seam for the texture
    i = np.arange(m - 1)[:, None] * n1 + np.arange(n)[None]; Q = np.stack([i, i + n1, i + n1 + 1, i + 1], 2).reshape(-1, 4)
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(R, axis=0), axis=2).mean(1))]); uv = np.stack([np.tile(np.linspace(0, 1, n1), m), np.repeat(run, n1)], 1)
    Pf = P.reshape(-1, 3); hem = len(prof)
    # how freely each spot can move, and how deep in a fold it lies
    w, h = arm(-R[..., 0]); off = np.hypot(R[..., 1] / w, (R[..., 2] + .001) / h) - 1; loose = smooth(.10, .42, off) * smooth(hem - 1, hem + 14, np.arange(m))[:, None] * smooth(m, m - 16, np.arange(m))[:, None]
    under = smooth(.5, -.9, np.sin(a))[None]; loose = loose * (.45 + .55 * under)
    r_ = np.hypot(R[..., 1], R[..., 2]); mean = r_.copy()
    for _ in range(14): mean = (mean + np.roll(mean, 1, 1) + np.roll(mean, -1, 1) + np.concatenate([mean[:1], mean[:-1]]) + np.concatenate([mean[1:], mean[-1:]])) / 5
    deep = np.clip(.5 + (r_ - mean) / .007, 0, 1); ext = lambda v: np.concatenate([v, v[:, :1]], 1).ravel(); uv2 = np.stack([ext(loose), ext(deep)], 1)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for side, name in ((1, "right"), (-1, "left")):
        p, q = (Pf, Q) if side > 0 else (Pf * [1, -1, 1], Q[:, ::-1]); c_ = p[q].mean(1); fn = np.cross(p[q[:, 1]] - p[q[:, 0]], p[q[:, 2]] - p[q[:, 0]])
        outer = np.arange(len(q)) // n > 8
        if (fn * (c_ * [0, 1, 1]))[outer].sum() < 0: q = q[:, ::-1]
        o = mesh("Sleeve", p, q, uv[q]); l = o.data.uv_layers.new(name="UV2"); l.data.foreach_set("uv", uv2[q].reshape(-1)); o.data.materials.append(bpy.data.materials.new("sleeve")); bpy.ops.object.select_all(action="DESELECT")
        # the button
        b = []; bx, ba = -.031, 2.75 if side > 0 else np.pi - 2.75; w_, h_ = arm(np.array(.031)); at = np.array([bx, (w_ + .0078) * np.cos(ba), (h_ + .0078) * np.sin(ba) - .001]); up = norm(np.array([0, np.cos(ba) / w_, np.sin(ba) / h_])); u_ = np.array([1., 0, 0]); v_ = np.cross(up, u_)
        for rr, zz in ((0, .0008), (.0022, .0008), (.0034, .0009), (.0045, .0019), (.0055, .0017), (.0058, .0006), (.0056, -.0012)):
            b.append([at + up * zz + (u_ * np.cos(t) + v_ * np.sin(t)) * rr for t in np.linspace(0, 2 * np.pi, 28, endpoint=False)])
        b = np.array(b); i = np.arange(len(b) - 1)[:, None] * 28 + np.arange(28)[None]; j = np.arange(len(b) - 1)[:, None] * 28 + (np.arange(28)[None] + 1) % 28; bqs = np.stack([i, i + 28, j + 28, j], 2).reshape(-1, 4)
        bo = mesh("Button", b.reshape(-1, 3), bqs); bo.data.materials.append(bpy.data.materials.new("button")); o.select_set(True); bo.select_set(True)
        bpy.ops.export_scene.gltf(filepath=f"{OUT}/sleeve_{name}.glb", use_selection=True, export_animations=False, export_tangents=True, export_yup=True); print("sleeve", name, len(p), "points", len(q) * 2, "triangles, loosest", loose.max().round(2))
        for x in (o, bo): x.name = "done"


if "paint" in JOB: paint()
if "model" in JOB:
    bpy.ops.wm.read_factory_settings(use_empty=True); model()
if "sleeve" in JOB:
    bpy.ops.wm.read_factory_settings(use_empty=True); sleeve()
