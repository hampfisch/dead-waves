"""Turns one Rocketbox person into a zombie: slim skeleton, slack jaw, clawed hands, dead skin, clouded eyes, bites, torn
clothes, dried blood and desert dust, then cuts the body into parts (cut_zombie.py).
Run: Blender -b --factory-startup -P tools/make_people.py -- NAME [NAME...]     tools/make_people.sh does all of them.
Writes assets/models/zombies/people/NAME.glb, NAME_color.png (alpha: hair cut-out, elsewhere gloss) and NAME_nor.png."""
import bpy, math, os, sys, zlib, numpy as np
from mathutils import Matrix, Vector
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); sys.path.insert(0, f"{ROOT}/tools")
import cut_zombie
OUT = f"{ROOT}/assets/models/zombies/people"; os.makedirs(OUT, exist_ok=True)
W, H = 3072, 2048  # body 2048 square on the left, head 1024 square top right, hair and gear bottom right
DROP = ("helmet", "glasses", "pistol")  # no helmets: a helmet that does not stop bullets would only confuse
# ours: (theirs, parent, bone it points at)
BONES = {"Hips": ("Pelvis", None, "Spine1"), "Spine": ("Spine", "Hips", "Spine1"), "Spine1": ("Spine1", "Spine", "Spine2"), "Chest": ("Spine2", "Spine1", "Neck"),
    "Neck": ("Neck", "Chest", "Head"), "Head": ("Head", "Neck", None), "Jaw": ("MJaw", "Head", "MBottomLip")}
for s in "LR":
    BONES |= {f"Shoulder.{s}": (f"{s} Clavicle", "Chest", f"{s} UpperArm"), f"UpperArm.{s}": (f"{s} UpperArm", f"Shoulder.{s}", f"{s} Forearm"),
        f"LowerArm.{s}": (f"{s} Forearm", f"UpperArm.{s}", f"{s} Hand"), f"Hand.{s}": (f"{s} Hand", f"LowerArm.{s}", f"{s} Finger2"),
        f"UpperLeg.{s}": (f"{s} Thigh", "Hips", f"{s} Calf"), f"LowerLeg.{s}": (f"{s} Calf", f"UpperLeg.{s}", f"{s} Foot"),
        f"Foot.{s}": (f"{s} Foot", f"LowerLeg.{s}", f"{s} Toe0"), f"Toe.{s}": (f"{s} Toe0", f"Foot.{s}", None)}
PARTS = {"head": ["Head", "Neck", "Jaw"], "arm_l": ["UpperArm.L"], "forearm_l": ["LowerArm.L", "Hand.L"], "arm_r": ["UpperArm.R"], "forearm_r": ["LowerArm.R", "Hand.R"],
    "leg_l": ["UpperLeg.L"], "shin_l": ["LowerLeg.L", "Foot.L", "Toe.L"], "leg_r": ["UpperLeg.R"], "shin_r": ["LowerLeg.R", "Foot.R", "Toe.R"]}

def load(name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=f"{ROOT}/assets_src/people/{name}/{name}.fbx")
    return next(o for o in bpy.data.objects if o.type == "ARMATURE"), next(o for o in bpy.data.objects if o.type == "MESH")

def axes(arm):  # world matrix of each of their bones, without scale
    return {b.name[6:]: Matrix.LocRotScale((arm.matrix_world @ b.matrix_local).to_translation(), (arm.matrix_world @ b.matrix_local).to_quaternion(), None) for b in arm.data.bones}

def offsets():
    """How our bones sit relative to theirs. Taken from one man and used for everybody, so one set of movements fits all."""
    A = axes(load("Male_Adult_01")[0]); C = {}
    for n, (src, _p, to) in BONES.items():
        h = A[src].to_translation()
        y = (A[to].to_translation() - h) if to else Vector((0, -.02, 1)) if n == "Head" else Vector((0, -1, 0))
        y.normalize(); x = Vector((1, 0, 0)); x = (x - y * x.dot(y)).normalized() if abs(y.x) < .9 else Vector((0, 1, 0)).cross(y).normalized(); z = x.cross(y)
        C[n] = A[src].to_quaternion().inverted() @ Matrix((x, y, z)).transposed().to_quaternion()
    return C

def our_rig(A, C):
    arm = bpy.data.objects.new("Rig", bpy.data.armatures.new("Rig")); bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm; bpy.ops.object.mode_set(mode="EDIT")
    for n, (src, parent, to) in BONES.items():
        b = arm.data.edit_bones.new(n); b.head = (0, 0, 0); b.tail = (0, (A[to].to_translation() - A[src].to_translation()).length if to else .2 if n == "Head" else .07, 0)
        b.matrix = Matrix.LocRotScale(A[src].to_translation(), A[src].to_quaternion() @ C[n], None)
        if parent: b.parent = arm.data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT"); return arm

# ---- noise at points in space, so nothing shows a seam where the texture is cut
def noise(P, f, seed=0):
    p = P * f + seed * 17.31; i = np.floor(p).astype(np.int64); u = (p - i).astype(np.float32); u = u * u * (3 - 2 * u); r = np.zeros(len(P), np.float32)
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                h = ((i[:, 0] + dx) * 374761393 + (i[:, 1] + dy) * 668265263 + (i[:, 2] + dz) * 2147483647 + seed * 974711) & 0xffffffff
                h = ((h ^ (h >> 13)) * 1274126177) & 0xffffffff; h = (h ^ (h >> 16)) & 0xffff
                r += (h / 65535.).astype(np.float32) * (u[:, 0] if dx else 1 - u[:, 0]) * (u[:, 1] if dy else 1 - u[:, 1]) * (u[:, 2] if dz else 1 - u[:, 2])
    return r
def fbm(P, f, seed=0, o=4): return sum(noise(P, f * 2**k, seed + k) * .5**k for k in range(o)) / sum(.5**k for k in range(o))
def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def mix(a, b, k): return a + (np.asarray(b, np.float32) - a) * k[:, None]

def image(path, w, h):
    im = bpy.data.images.load(path); im.scale(w, h) if tuple(im.size) != (w, h) else None
    a = np.empty(w * h * 4, np.float32); im.pixels.foreach_get(a); bpy.data.images.remove(im); return a.reshape(h, w, 4)
def write(path, a):
    h, w = a.shape[:2]; im = bpy.data.images.new("o", w, h, alpha=a.shape[2] == 4); b = np.ones((h, w, 4), np.float32); b[..., :a.shape[2]] = np.clip(a, 0, 1)
    im.alpha_mode = "CHANNEL_PACKED"; im.pixels.foreach_set(b.ravel()); im.filepath_raw = path; im.file_format = "PNG"; im.save(); bpy.data.images.remove(im)

def make(name, C):
    rng = np.random.default_rng(zlib.crc32(name.encode())); src = f"{ROOT}/assets_src/people/{name}"
    arm, body = load(name); A = axes(arm); at = {n: np.array(m.to_translation()) for n, m in A.items()}; MW = arm.matrix_world
    # ---- expression and hands, baked in before the small bones go
    def nudge(bone, move=(0, 0, 0), turn=None):
        pb = arm.pose.bones["Bip01 " + bone]; p = A[bone].to_translation()
        D = Matrix.Translation(Vector(move)) @ (Matrix.Translation(p) @ turn.to_matrix().to_4x4() @ Matrix.Translation(-p) if turn else Matrix())
        pb.matrix = MW.inverted() @ D @ MW @ pb.matrix; bpy.context.view_layer.update()
    from mathutils import Quaternion
    gape = rng.uniform(9, 21); nudge("MJaw", (rng.uniform(-.003, .003), 0, 0), Quaternion((1, 0, 0), math.radians(gape)))
    for s, k in (("L", 1), ("R", -1)):
        nudge(f"{s}Cheek", (-k * .006, .005, 0)); nudge(f"{s}InnerEyebrow", (0, .001, -.004)); nudge(f"{s}OuterEyebrow", (0, .002, -.001))
        nudge(f"{s}EyeBlinkTop", (0, 0, -rng.uniform(.0, .004))); nudge(f"{s}EyeBlinkBottom", (0, 0, -.0015)); nudge(f"{s}MouthCorner", (k * .001, .001, -.003))
        for f in range(5):
            for j, a in enumerate((rng.uniform(4, 22), rng.uniform(20, 48), rng.uniform(15, 38))):
                pb = arm.pose.bones[f"Bip01 {s} Finger{f}{'' if j == 0 else j}"]; pb.rotation_mode = "QUATERNION"
                pb.rotation_quaternion = pb.rotation_quaternion @ Quaternion((0, 0, 1), math.radians(-a * (.5 if f == 0 else 1)))
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(body.evaluated_get(bpy.context.evaluated_depsgraph_get()), preserve_all_data_layers=True, depsgraph=bpy.context.evaluated_depsgraph_get())
    me.transform(body.matrix_world); groups = {g.index: g.name[6:] for g in body.vertex_groups}
    head_kids = {b.name[6:] for b in arm.data.bones["Bip01 Head"].children_recursive}; jaw_kids = {b.name[6:] for b in arm.data.bones["Bip01 MJaw"].children_recursive} | {"MJaw"}
    to = {v[0]: k for k, v in BONES.items()}
    def ours(n): return "Jaw" if n in jaw_kids else "Head" if n in head_kids else to.get(n) or f"Hand.{n[0]}"
    weights = [{} for _ in me.vertices]
    for v in me.vertices:
        for g in v.groups:
            n = groups[g.group]; weights[v.index][ours(n)] = weights[v.index].get(ours(n), 0) + g.weight
    mats = [m.name.split("_", 1)[1].split(".")[0] for m in me.materials]
    rig = our_rig(A, C)
    for o in (body, arm): bpy.data.objects.remove(o)
    obj = bpy.data.objects.new("Body", me); bpy.context.collection.objects.link(obj); obj.vertex_groups.clear()
    vg = {n: obj.vertex_groups.new(name=n) for n in BONES}
    for i, w in enumerate(weights):
        for n, x in sorted(w.items(), key=lambda q: -q[1])[:4]: vg[n].add([i], x, "REPLACE")
    import bmesh
    bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.delete(bm, geom=[f for f in bm.faces if mats[f.material_index] in DROP or name.startswith("Police") and mats[f.material_index] == "opacity"], context="FACES")
    bmesh.ops.triangulate(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    # ---- one texture sheet
    extras = [i for i, m in enumerate(mats) if m not in ("body", "head") + DROP and not (name.startswith("Police") and m == "opacity")]; cell = {}
    for i, m in enumerate(mats):
        if m == "body": cell[i] = (0, 0, 2048, 2048)
        elif m == "head": cell[i] = (2048, 1024, 1024, 1024)
        elif i in extras: h = 1024 // len(extras) & ~3; cell[i] = (2048, h * extras.index(i), 1024, h)
    T = len(me.polygons); mi = np.empty(T, int); me.polygons.foreach_get("material_index", mi); tv = np.empty(T * 3, int); me.loops.foreach_get("vertex_index", tv); tv = tv.reshape(-1, 3)
    uvl = me.uv_layers.active; first = uvl.name
    for x in [l.name for l in me.uv_layers if l.name != first]: me.uv_layers.remove(me.uv_layers[x])  # a second layout would take the place of the part numbers
    uvl = me.uv_layers[first]; uv = np.empty(T * 6, np.float32); uvl.data.foreach_get("uv", uv); uv = uv.reshape(-1, 3, 2); uv -= np.floor(uv.min(1, keepdims=True) + 1e-4)
    box = np.array([cell.get(i, (0, 0, 1, 1)) for i in range(len(mats))], np.float32)[mi]; px = box[:, None, :2] + np.clip(uv, 0, 1) * box[:, None, 2:]
    uvl.data.foreach_set("uv", (px / (W, H)).astype(np.float32).ravel()); uvl.name = "UVMap"
    V = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", V); V = V.reshape(-1, 3); N = np.empty_like(V).ravel(); me.vertices.foreach_get("normal", N); N = N.reshape(-1, 3)
    color = np.zeros((H, W, 4), np.float32); nor = np.zeros((H, W, 3), np.float32); nor[:] = (.5, .5, 1); spec = np.zeros((H, W), np.float32)
    files = os.listdir(src); kind = np.zeros((H, W), np.int8)
    for i, (x, y, w, h) in cell.items():
        f = lambda k: next((f"{src}/{n}" for n in files if n.endswith(".tga") and f"_{mats[i]}_{k}" in n), None)
        color[y:y + h, x:x + w] = image(f("color"), w, h); kind[y:y + h, x:x + w] = {"body": 1, "head": 2, "opacity": 3}.get(mats[i], 4)
        if mats[i] != "opacity": color[y:y + h, x:x + w, 3] = 1
        if f("normal"): nor[y:y + h, x:x + w] = image(f("normal"), w, h)[..., :3]
        if f("specular"): spec[y:y + h, x:x + w] = image(f("specular"), w, h)[..., :3].mean(2)
    # eyeballs are the loose pieces of the head around the eye bones
    parent = list(range(len(V)))
    def root(x):
        while parent[x] != x: parent[x] = parent[parent[x]]; x = parent[x]
        return x
    for a, b, c in tv: parent[root(b)] = root(a); parent[root(c)] = root(a)
    piece = np.array([root(i) for i in range(len(V))]); eyeball = np.zeros(T, bool)
    for k in np.unique(piece[tv[np.array([mats[i] == "head" for i in mi])]]):
        q = V[piece == k]; mid = (q.min(0) + q.max(0)) / 2
        if len(q) < 200 and min(np.linalg.norm(mid - at[e]) for e in ("LEye", "REye")) < .025: eyeball |= piece[tv[:, 0]] == k
    # where in space every texel sits
    pos = np.full((H, W, 3), np.nan, np.float32); nrm = np.zeros((H, W, 3), np.float32); ball = np.zeros((H, W), bool)
    for t in range(T):
        a, b, c = px[t] - .5; x0, y0 = np.maximum(np.floor(px[t].min(0)) - 1, 0).astype(int); x1, y1 = np.ceil(px[t].max(0)).astype(int) + 1; x1 = min(x1, W); y1 = min(y1, H)
        d = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        if abs(d) < 1e-6: continue
        X, Y = np.meshgrid(np.arange(x0, x1), np.arange(y0, y1)); u = ((X - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (Y - a[1])) / d; v = ((b[0] - a[0]) * (Y - a[1]) - (X - a[0]) * (b[1] - a[1])) / d
        e = 1.2 / math.sqrt(abs(d)); m = (u > -e) & (v > -e) & (u + v < 1 + e); q = np.stack([1 - u - v, u, v], -1)[m]; yy, xx = Y[m], X[m]
        pos[yy, xx] = q @ V[tv[t]]; nrm[yy, xx] = q @ N[tv[t]]; ball[yy, xx] |= eyeball[t]
    for _ in range(5):  # grow past the edges so mipmaps do not bleed the old colours in
        for ax, k in ((0, 1), (0, -1), (1, 1), (1, -1)):
            r = np.roll(pos, k, ax); g = np.isnan(pos[..., 0]) & ~np.isnan(r[..., 0]); pos[g] = r[g]; nrm[g] = np.roll(nrm, k, ax)[g]
    on = ~np.isnan(pos[..., 0]) & (kind > 0); P = pos[on]; Nn = nrm[on]; K = kind[on]; c = color[on][:, :3].copy(); al = color[on][:, 3].copy(); sp = spec[on]; ball = ball[on]; gy, gx = np.nonzero(on); inside = (K == 2) & ((gx - 2048) / 1024 < .225) & ((gy - 1024) / 1024 < .41) & (not name.startswith("Police")); h = np.zeros(len(P), np.float32)
    lum = lambda q: q @ np.array([.3, .59, .11], np.float32)
    lip = (at["MUpperLip"] + at["MBottomLip"]) / 2; eyes = (at["LEye"], at["REye"])
    # ---- which texels are bare skin
    face = (K == 2) & (P[:, 1] < at["Head"][1] - .06) & (np.abs(P[:, 0]) < .05) & (P[:, 2] < at["LEye"][2] - .015) & (P[:, 2] > lip[2] + .012)
    ref = np.median(c[face], 0); chroma = lambda q: q / (q.sum(-1, keepdims=True) + .02); L = lum(c); Lr = float(lum(ref))
    away = np.linalg.norm(chroma(c) - chroma(ref), axis=1); skin = (1 - ss(.035, .075, away)) * ss(.25, .45, L / Lr) * (1 - ss(1.9, 2.4, L / Lr))
    hand = np.minimum(np.linalg.norm(P - at["L Finger1"], axis=1), np.linalg.norm(P - at["R Finger1"], axis=1))
    skin = np.where(K == 1, skin * np.where((P[:, 2] > .52) & (P[:, 2] < 1.0) & (np.abs(P[:, 0]) < .27), 0, 1) * np.where(P[:, 2] < .1, 0, 1), 0)
    hair = np.where(K == 2, ss(.62, .38, L / Lr) * (P[:, 2] > at["LEye"][2] + .02), 0); skin = np.where(K == 2, 1 - hair, skin)
    if name.startswith("Military"): cap = (K == 2) & (P[:, 2] > at["LEye"][2] + .040 - .45 * np.maximum(0, P[:, 1] - at["LEye"][1] - .03) * 0) & (P[:, 1] < 9) | (K == 2) & (c[:, 2] > c[:, 0] * 1.02) & (P[:, 2] > at["LEye"][2]); skin = np.where(cap, 0, skin); hair = np.where(cap, 0, hair)
    if name.startswith("Police"): skin = np.where(K == 2, skin * (np.abs(P[:, 2] - at["LEye"][2]) < .03), 0)
    # ---- cloth: bleached by the sun, filthy
    n1, n2, n3 = fbm(P, 9, 1), fbm(P, 38, 5), fbm(P, 150, 9, 3); detail = (c / np.maximum(ref, .04))
    cloth = mix(c, L[:, None] * np.array([1.04, 1., .92], np.float32), np.clip(.20 + .80 * (c.max(1) - c.min(1)), 0, .70).astype(np.float32)); cloth = cloth * (.70 + .5 * n1[:, None]) * (.82 + .36 * n3[:, None])
    if name.startswith("Military"): teal = (K == 2) & (c[:, 2] > c[:, 0]) & cap; cloth[teal] = (L[:, None] * [.98, .92, .72] * (.75 + .4 * n1[:, None]))[teal]  # the brim faded to a different colour from the uniform
    cloth = mix(cloth, [.17, .13, .09], ss(.52, .74, n2) * .45)
    # ---- skin: grey-green and waxy, purple where blood has settled, veins
    old = mix(ref[None], [Lr * 1.0, Lr * .99, Lr * .88], np.array([.78]))[0]; tone = old * np.array(rng.choice([[.82, .82, .75], [.86, .81, .77], [.78, .81, .78], [.88, .80, .70]])); tone = tone * min(1, .50 / lum(tone)) * .98
    dead = tone * np.clip(detail, .2, 1.5) ** np.array([.95, 1.1, 1.1]); dead = dead * (.74 + .5 * n1[:, None]) * (.86 + .28 * n3[:, None])
    dead = mix(dead, tone * [.62, .46, .52], ss(.50, .74, fbm(P, 14, 21)) * .75); dead = mix(dead, tone * [.72, .74, .42], ss(.55, .75, fbm(P, 20, 25)) * .5)
    warp = P + (np.stack([noise(P, 60, 31), noise(P, 60, 32), noise(P, 60, 33)], 1) - .5) * .02
    vein = np.maximum(1 - np.abs(fbm(warp, 62, 41, 3) - .5) * 30, 0) * ss(.46, .66, fbm(P, 15, 45)); dead = mix(dead, tone * [.40, .33, .47], np.clip(vein, 0, 1) * .42); h += np.clip(vein, 0, 1) * .10 * skin
    crack = np.maximum(1 - np.abs(fbm(warp, 90, 51, 2) - .5) * 26, 0) * ss(.5, .7, n1); dead = mix(dead, tone * [.45, .30, .24], crack * .55); h -= crack * .18 * skin
    for e in eyes:  # sunken, bruised sockets
        d = np.linalg.norm((P - e) / [1.25, 1, 1], axis=1); dead = mix(dead, tone * [.30, .20, .21], (1 - ss(.012, .034, d + (n2 - .5) * .012)) * .88)
    dead = mix(dead, tone * [.42, .22, .20], (1 - ss(.010, .024, np.linalg.norm((P - lip) / [1.5, 1.6, 1], axis=1))) * .7)
    c = mix(cloth, dead, skin); c = np.where((K == 2)[:, None] & (hair > .5)[:, None], mix(cloth * .8, [.30, .25, .19], ss(.4, .7, n2) * .5), c)
    c = np.where((K == 3)[:, None], mix(cloth * .75, [.30, .25, .19], ss(.4, .7, n2) * .45), c)
    gloss = np.where(skin > .5, .34, .06 + sp * .25); gloss = gloss + hair * .08
    # ---- wounds: [centre, size, how much bone shows]. Clothes are torn open over them
    spots = []
    def spot(bone, to, share, side, r, bone_shows=0.):
        p = at[bone] * (1 - share) + at[to] * share; d = np.asarray(side, float) / np.linalg.norm(side); q = V[np.argmax(((V - p) @ d) - 1.6 * np.linalg.norm((V - p) - ((V - p) @ d)[:, None] * d, axis=1))]
        spots.append((q, r, bone_shows))
    s, k = ("L", 1) if rng.random() < .5 else ("R", -1); o, ko = ("R", -1) if s == "L" else ("L", 1)
    menu = [lambda: spot(f"{s} UpperArm", f"{s} Forearm", rng.uniform(.3, .7), (k * .6, -1, .3), rng.uniform(.045, .065)), lambda: spot(f"{o} Forearm", f"{o} Hand", rng.uniform(.3, .6), (ko * .4, -1, .2), rng.uniform(.04, .06), .8),
        lambda: spot("Spine1", "Spine2", rng.uniform(-.5, .7), (k * .55, -1, 0), rng.uniform(.06, .095), .5), lambda: spot("Neck", "Head", .2, (ko * 1., -.55, .1), rng.uniform(.030, .042)),
        lambda: spot(f"{s} Thigh", f"{s} Calf", rng.uniform(.25, .75), (k * .5, -1, 0), rng.uniform(.05, .08)), lambda: spot("Head", "LEye" if k > 0 else "REye", .8, (k * .75, -.75, -.35), rng.uniform(.024, .034), .9),
        lambda: spot(f"{o} Clavicle", f"{o} UpperArm", .7, (ko * .3, -.8, .8), rng.uniform(.05, .07), .5), lambda: spot("Spine2", "Neck", rng.uniform(0, .5), (ko * .3, 1, 0), rng.uniform(.07, .1), .7), lambda: spot(f"{o} Calf", f"{o} Foot", .4, (0, -1, 0), rng.uniform(.04, .055), .8)]
    chosen = rng.permutation(len(menu))[:5].tolist()
    if not {3, 5} & set(chosen): chosen[0] = int(rng.choice([3, 5]))  # the face or neck always tells the story
    for i in chosen: menu[i]()
    raw = np.zeros(len(P), np.float32); soak = np.zeros(len(P), np.float32); bone = np.zeros(len(P), np.float32); wd = np.full(len(P), -9, np.float32)
    edge = (fbm(P, 45, 61) - .5) * 1.1 + (fbm(P, 130, 66, 2) - .5) * .5
    for q, r, b in spots:
        d = np.linalg.norm(P - q, axis=1) / r + edge; wd = np.maximum(wd, 1 - d); raw = np.maximum(raw, ss(1., .82, d)); bone = np.maximum(bone, ss(.42, .25, d + (noise(P, 60, 71) - .5) * .5) * b)
        down = P[:, 2] < q[2]; side = np.linalg.norm((P - q)[:, :2], axis=1); run = np.where(down, np.maximum(0, 1 - side / (r * 1.25)) * np.maximum(0, 1 - (q[2] - P[:, 2]) / (r * 7 * (.35 + noise(P * [1, 1, .06], 95, 73)))), 0)
        soak = np.maximum(soak, np.maximum(ss(2.5, 1.0, d + (n1 - .5) * 1.4), np.clip(run * 2.4, 0, 1)))
    # tears in the cloth with skin behind, where nothing bit
    tear = np.zeros(len(P), np.float32)
    for _ in range(9):
        q = V[rng.integers(len(V))]; ax = rng.normal(size=3) * [.6, .6, 1.3]; ax /= np.linalg.norm(ax); l = rng.uniform(.03, .085); w = l * rng.uniform(.16, .36); v = P - q; al_ = v @ ax
        tear = np.maximum(tear, 1 - np.sqrt((al_ / l)**2 + (np.linalg.norm(v - al_[:, None] * ax, axis=1) / w)**2) - (edge * .55))
    tear = ss(0, .14, tear) * (1 - skin) * (K == 1) * (P[:, 2] > .13) * (1 - raw); fray = ss(-.25, 0, wd) * (1 - skin) * (K != 3)
    c = mix(c, dead * .8 if len(dead) == len(c) else dead, tear); gloss = np.where(tear > .5, .28, gloss); h -= tear * .9
    # blood: mouth, chin, chest
    feast = rng.choice([.25, .5, .8, 1.]); m = (P - lip - [rng.uniform(-.012, .012), 0, rng.uniform(-.012, .002)]) / [.036 * (.6 + .4 * feast), .05, .020 * (.5 + .6 * feast)]; mouth = min(1, feast + .35) * ss(1.5, .7, np.linalg.norm(m, axis=1) + (n2 - .5) * 1.6); drop = lip[2] - P[:, 2]; front = P[:, 1] < at["Neck"][1] + .01
    run = np.where(front, min(1, .3 + feast) * ss(-.010, .012, drop + (n2 - .5) * .03) * ss(.046, .018, np.abs(P[:, 0] - lip[0]) + (n1 - .5) * .05) * ss(0, .35, noise(P * [1, 1, .05], 110, 81) * rng.uniform(.9, 1.5) - .25 - drop * rng.uniform(1.6, 4.)), 0)
    bib = np.where(front, feast * ss(.03, .13, drop) * np.exp(-((P[:, 0] - lip[0]) / .10)**2 - ((drop - .19) / .13)**2) * rng.uniform(.75, 1.5), 0); bib = ss(.36, .60, bib * (.35 + 1.1 * n1) * (.6 + .8 * n2))
    spray = ss(.74, .79, fbm(P, 70, 85, 2)) * ss(.5, .7, n1); blood = np.clip(np.maximum.reduce([mouth * .95, run, bib * .92, soak * .9, spray * .8]), 0, 1) * np.where(K == 3, .35, 1)
    wet = ss(.45, .8, fbm(P, 24, 91)); dark = mix(np.full_like(c, 1) * [.125, .030, .022], [.27, .028, .020], wet); c = mix(c, dark * (.7 + .6 * n3[:, None]), blood * .93); gloss = gloss * (1 - blood) + blood * (.16 + .42 * wet)
    # open flesh
    fib = noise(warp * [1, 1, .35], 260, 95); meat = mix(np.full_like(c, 1) * [.20, .028, .022], [.37, .070, .048], ss(.35, .75, fib)); meat = mix(meat, [.10, .012, .012], ss(.35, .8, wd + (n2 - .5) * .5) * .75)
    meat = mix(meat, [.50, .36, .20], ss(.66, .78, fbm(P, 85, 97, 2)) * .4); meat = mix(meat, [.56, .47, .34], bone * .9); c = mix(c, [.07, .035, .025], fray * (1 - raw) * .85); c = mix(c, meat, raw)
    gloss = gloss * (1 - raw) + raw * (.62 - .25 * bone); h -= raw * (.9 + 1.2 * np.clip(wd, 0, 1)) - raw * (fib * .45 + bone * .8); h += fray * (1 - raw) * .5
    # dust from the desert: on the feet, the shoulders and anything facing up
    dust = np.clip(ss(.55, .0, P[:, 2] + (n1 - .5) * .35) * (.72 - .34 * ss(.11, .05, P[:, 2])) + ss(.3, .9, Nn[:, 2]) * .42 + .13, 0, 1) * (.45 + .8 * n2) * (1 - raw * .8) * (1 - blood * .55); dust = np.where(K == 2, dust * .38, dust)
    c = mix(c, np.array([.66, .53, .38]) * (.8 + .4 * n3[:, None]), np.clip(dust, 0, .8)); gloss *= 1 - np.clip(dust, 0, .8) * .8
    # mouth inside, then eyes
    tooth = inside & (L > .33) & (color[on][:, 1] > .27); gum = color[on][:, :3]
    c[inside] = (gum * [.50, .30, .28])[inside]; c[tooth] = (gum * [.80, .68, .46])[tooth] * (.6 + .6 * n2[tooth])[:, None]; gloss[inside] = .22; h[inside] = 0
    gx0, gy0 = gx[ball], gy[ball]; q = L[ball]; dark = q < np.percentile(q, 4); cx, cy = np.median(gx0[dark]), np.median(gy0[dark])  # the pupil
    r = np.hypot(gx0 - cx, gy0 - cy) / 1024; B = P[ball]; white = mix(np.full_like(B, 1) * [.66, .61, .50], [.42, .10, .08], ss(.5, .72, fbm(B, 330, 101, 2)) * .65)
    white = mix(white, [.52, .58, .57], ss(.0205, .0175, r)); white = mix(white, [.22, .25, .26], np.exp(-((r - .019) / .0022)**2) * .75); white = mix(white, [.34, .39, .40], ss(.0085, .006, r) * .75)
    c[ball] = white * (.35 + .65 * ss(.055, .03, r))[:, None]; gloss[ball] = .85; h[ball] = 0
    out = np.zeros((H, W, 4), np.float32); out[..., :3] = c.mean(0); out[on, :3] = c; out[on, 3] = np.where(K == 3, al, np.where(K == 4, 1, np.clip(gloss, .02, 1))); out[(kind == 3) & ~on, 3] = 0
    write(f"{OUT}/{name}_color.png", out)
    # ---- normals at half size, with the wounds and tears carved in
    hh = np.zeros((H, W), np.float32); hh[on] = h; hh = hh.reshape(H // 2, 2, W // 2, 2).mean((1, 3)); half = nor.reshape(H // 2, 2, W // 2, 2, 3).mean((1, 3)); n = half * 2 - 1
    gy, gx = np.gradient(hh); ok = on[::2, ::2]; n[..., 0] -= gx * 1.3 * ok; n[..., 1] -= gy * 1.3 * ok; n[..., 2] = np.maximum(n[..., 2], .05); n /= np.linalg.norm(n, axis=2, keepdims=True); write(f"{OUT}/{name}_nor.png", n * .5 + .5)
    # dent the body itself under the big wounds
    for q, r, b in spots:
        d = np.linalg.norm(V - q, axis=1) / r; V -= N * (np.clip(1 - d, 0, 1) * r * .28)[:, None]
    me.vertices.foreach_set("co", V.ravel()); me.materials.clear()
    for a_ in list(me.color_attributes): me.color_attributes.remove(a_)
    me.color_attributes.new("Col", "FLOAT_COLOR", "POINT").data.foreach_set("color", np.ones(len(V) * 4, np.float32)); me.update()
    for p in me.polygons: p.use_smooth = True; p.material_index = 0
    obj.parent = rig; obj.modifiers.new("Armature", "ARMATURE").object = rig
    cut_zombie.cut(obj, rig, PARTS); bpy.ops.wm.save_as_mainfile(filepath=f"{ROOT}/build/raw/{name}.blend", compress=False)
    cut_zombie.export(f"{OUT}/{name}.glb"); print("PERSON", name, "triangles", len(obj.data.polygons), "height %.2f" % V[:, 2].max(), "wounds", chosen)
if __name__ == "__main__":
    C = offsets()
    for n in sys.argv[sys.argv.index("--") + 1:]: make(n, C)
