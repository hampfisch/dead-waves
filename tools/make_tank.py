# Measurements: afvdatabase.com/usa/m4sherman.html, en.wikipedia.org/wiki/M4_Sherman, tankarchives.com, quartermastersection.com; photographs on Wikimedia Commons, for reference only.
"""Builds the Sherman (M4A3, 75 mm gun, vertical volute springs) as separate moving parts, to scale.
Measured from US Army photographs and data sheets, see CREDITS.md.
Run: Blender -b --factory-startup -P tools/make_tank.py      Then: tools/run.sh 100 --headless --import
Forward is +y here and -z in the game. One unit is a metre. The running gear is placed by game/tank/tank_rig.gd, so it is made
once at the origin: Wheel, Sprocket, Idler, Roller, Arm, Link. The rest sits where it belongs.
Second UV: x = what it is made of (KIND), y = baked ambient occlusion. Vertex colour red = worn edges. Shader: world/shaders/tank.gdshader"""
import bpy, bmesh, math, os, numpy as np
from mathutils import Vector, Matrix, Euler
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); OUT = f"{ROOT}/assets/models/tank"; os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
KIND = dict(paint=0, steel=1, rubber=2, white=3, canvas=4, wood=5, black=6)
PARTS = {}; HERE = ["Hull"]; PI = math.pi
def add(o, kind="paint"):
    bpy.context.view_layer.objects.active = o; bpy.ops.object.select_all(action="DESELECT"); o.select_set(True); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    a = o.data.attributes.new("kind", "FLOAT", "POINT"); a.data.foreach_set("value", np.full(len(o.data.vertices), KIND[kind], np.float32)); PARTS.setdefault(HERE[0], []).append(o); return o
def new(bm): me = bpy.data.meshes.new("m"); bm.to_mesh(me); bm.free(); o = bpy.data.objects.new("p", me); bpy.context.collection.objects.link(o); return o
def mod(o, kind, **kw):
    bpy.context.view_layer.objects.active = o; m = o.modifiers.new("m", kind)
    for k, v in kw.items(): setattr(m, k, v)
    bpy.ops.object.modifier_apply(modifier="m"); return o
def bev(o, w, seg=2, ang=.6): return mod(o, "BEVEL", width=w, segments=seg, limit_method="ANGLE", angle_limit=ang) if w else o
def turn(rot): return Euler(rot).to_matrix().to_4x4()
def box(size, at, rot=(0, 0, 0), b=.006, kind="paint", seg=1):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1, matrix=Matrix.Translation(at) @ turn(rot) @ Matrix.Diagonal((*size, 1))); return add(bev(new(bm), b, seg), kind)
AX = {"X": Matrix.Rotation(PI / 2, 4, "Y"), "Y": Matrix.Rotation(-PI / 2, 4, "X"), "Z": Matrix()}
def lathe(profile, at=(0, 0, 0), axis="Z", seg=24, kind="paint", b=0., rot=(0, 0, 0)):
    """profile = [(along, radius)...] spun around the axis"""
    bm = bmesh.new(); m = Matrix.Translation(at) @ turn(rot) @ AX[axis]; rings = []
    for h, r in profile: rings.append([bm.verts.new(m @ Vector((r * math.cos(2 * PI * i / seg), r * math.sin(2 * PI * i / seg), h))) for i in range(seg)] if r > 1e-4 else [bm.verts.new(m @ Vector((0, 0, h)))])
    for a, c in zip(rings, rings[1:]):
        for i in range(seg):
            j = (i + 1) % seg
            if len(a) == 1 and len(c) == 1: continue
            bm.faces.new((a[0], c[j], c[i]) if len(a) == 1 else (a[i], a[j], c[0]) if len(c) == 1 else (a[i], a[j], c[j], c[i]))
    for r, flip in ((rings[0], 1), (rings[-1], 0)):
        if len(r) > 1 and profile[0] != profile[-1]: bm.faces.new(r[::-1] if flip else r)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); return add(bev(new(bm), b), kind)
def cyl(r, h, at, axis="X", seg=16, kind="paint", b=0., rot=(0, 0, 0)): return lathe([(-h / 2, r), (h / 2, r)], at, axis, seg, kind, b, rot)
def ring(R, r, h, at, axis="X", seg=28, kind="paint", b=0.): return lathe([(-h / 2, r), (-h / 2, R), (h / 2, R), (h / 2, r), (-h / 2, r)], at, axis, seg, kind, b)
def prism(outline, x0, x1, b=.01, kind="paint", seg=2, taper=1.):
    """side outline [(y, z)...] pulled from x0 to x1; taper shrinks the x1 end around its middle"""
    c = np.mean(outline, 0); bm = bmesh.new(); A = [bm.verts.new((x0, y, z)) for y, z in outline]; B = [bm.verts.new((x1, c[0] + (y - c[0]) * taper, c[1] + (z - c[1]) * taper)) for y, z in outline]; n = len(A)
    bm.faces.new(A); bm.faces.new(B[::-1]); [bm.faces.new((A[i], B[i], B[(i + 1) % n], A[(i + 1) % n])) for i in range(n)]; bmesh.ops.recalc_face_normals(bm, faces=bm.faces); return add(bev(new(bm), b, seg), kind)
def pipe(points, r, kind="paint", seg=8, closed=False):
    """a bent rod"""
    P = [Vector(p) for p in points]; bm = bmesh.new(); rings = []; n = len(P); up = Vector((.13, .31, .94))
    for i, p in enumerate(P):
        d = ((P[(i + 1) % n] if closed or i < n - 1 else p) - (P[i - 1] if closed or i else p)).normalized(); s = d.cross(up if abs(d.dot(up)) < .95 else Vector((1, 0, 0))).normalized(); u = s.cross(d); up = u
        rings.append([bm.verts.new(p + (s * math.cos(2 * PI * k / seg) + u * math.sin(2 * PI * k / seg)) * r) for k in range(seg)])
    for i in range(n if closed else n - 1):
        a, c = rings[i], rings[(i + 1) % n]; [bm.faces.new((a[k], a[(k + 1) % seg], c[(k + 1) % seg], c[k])) for k in range(seg)]
    if not closed: bm.faces.new(rings[0][::-1]); bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); return add(new(bm), kind)
def arc(c, r, a0, a1, n=9, plane="XZ"):
    out = []
    for i in range(n): q = a0 + (a1 - a0) * i / (n - 1); u, v = r * math.cos(q), r * math.sin(q); out.append({"XZ": (c[0] + u, c[1], c[2] + v), "YZ": (c[0], c[1] + u, c[2] + v), "XY": (c[0] + u, c[1] + v, c[2])}[plane])
    return out
def bolt(at, axis="X", r=.016, h=.014, kind="paint"): return cyl(r, h, at, axis, 6, kind)
def sheet(points, x0, x1, t=.012, kind="paint"):
    """bent plate following (y, z) points"""
    P = np.array(points, float); d = np.gradient(P, axis=0); n = np.c_[-d[:, 1], d[:, 0]] / np.hypot(*d.T)[:, None]; return prism(list(map(tuple, P)) + list(map(tuple, (P + n * t)[::-1])), x0, x1, 0, kind)
def star(at, r, normal, up=(0, 0, 1), ringed=False):
    n = Vector(normal).normalized(); u = Vector(up); u = (u - n * u.dot(n)).normalized(); s = u.cross(n); bm = bmesh.new(); c = Vector(at) + n * .005
    v = [bm.verts.new(c + (u * math.cos(PI * i / 5) + s * math.sin(PI * i / 5)) * (r if i % 2 == 0 else r * .382)) for i in range(10)]; m = bm.verts.new(c); fs = [bm.faces.new((m, v[i], v[(i + 1) % 10])) for i in range(10)]
    if ringed:
        for a in range(48):
            if a % 16 == 15: continue  # the ring was sprayed through a stencil with bridges
            q = [2 * PI * (a + e) / 48 for e in (0, 1)]; fs.append(bm.faces.new([bm.verts.new(c + (u * math.cos(w) + s * math.sin(w)) * R) for w, R in ((q[0], r * 1.08), (q[1], r * 1.08), (q[1], r * 1.26), (q[0], r * 1.26))]))
    bm.normal_update()
    for f in fs:
        if f.normal.dot(n) < 0: f.normal_flip()
    return add(new(bm), "white")
FONT = {"3": "111001111001111", "0": "111101101101111", "8": "111101111101111", "1": "010110010010111", "6": "111100111101111", "4": "101101111001001", "7": "111001010010010"}
def digits(text, at, h, normal, along):
    n, a = Vector(normal).normalized(), Vector(along).normalized(); u = n.cross(a) if n.cross(a).z > 0 else a.cross(n); bm = bmesh.new(); k = h / 5; fs = []
    for i, ch in enumerate(text):
        for j, on in enumerate(FONT[ch]):
            if on == "1": p = Vector(at) + n * .005 + a * (i * 4 + j % 3) * k * .8 + u * (4 - j // 3) * k; fs.append(bm.faces.new([bm.verts.new(p + a * x * k * .8 + u * y * k) for x, y in ((0, 0), (1, 0), (1, 1), (0, 1))]))
    bm.normal_update(); [f.normal_flip() for f in fs if f.normal.dot(n) < 0]; return add(new(bm), "white")
def loft(sections, seg=48):
    """rounded cast shapes: (z, front, rear, half width, how square the front, how square the rear)"""
    bm = bmesh.new(); rings = []
    for z, f, r, w, ef, er in sections:
        row = []
        for i in range(seg): q = 2 * PI * i / seg; c, s = math.cos(q), math.sin(q); e = 2 / (ef if c > 0 else er); row.append(bm.verts.new((w * math.copysign(abs(s)**e, s), (f if c > 0 else r) * math.copysign(abs(c)**e, c), z)))
        rings.append(row)
    for a, b in zip(rings, rings[1:]): [bm.faces.new((a[i], b[i], b[(i + 1) % seg], a[(i + 1) % seg])) for i in range(seg)]
    bm.faces.new(rings[0]); bm.faces.new(rings[-1][::-1]); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); return add(new(bm))
# ============================================================ hull
W = 1.31; LOW = .79; FLOOR = .43; SIDE = 1.21; ROOF = 1.985; G0, G1 = (2.42, 1.31), (1.30, ROOF)  # glacis foot and top
HERE[0] = "Hull"; gl = math.atan2(G1[1] - G0[1], G0[0] - G1[0]); gn = Vector((0, math.sin(gl), math.cos(gl)))  # glacis lean and normal
def on_glacis(x, t, out=0.): return Vector((x, G0[0] + (G1[0] - G0[0]) * t, G0[1] + (G1[1] - G0[1]) * t)) + gn * out
def deck(y): return ROOF if y > .30 else ROOF + (y - .30) * (ROOF - 1.505) / (.30 + 2.92)  # engine deck falls to the rear
prism([(2.36, SIDE + .02), G0, G1, (.30, ROOF), (-2.92, 1.505), (-2.97, SIDE), (-2.30, SIDE)], -W, W, .012)
prism([(2.10, SIDE + .05), (2.10, .60), (1.95, FLOOR), (-2.20, FLOOR), (-2.62, .62), (-2.70, SIDE + .05)], -LOW, LOW, .012)
nose = [(1.95, 1.36), (2.34, 1.345), (2.55, 1.27), (2.70, 1.13), (2.775, .95), (2.76, .77), (2.66, .61), (2.48, .50), (2.20, .455), (1.95, .46)]  # cast cover over the gearbox
prism(nose, -.80, .80, .02, seg=2)
for s in (-1, 1):
    prism([(2.52 + .315 * math.cos(q), .806 + .315 * math.sin(q)) for q in np.linspace(0, 2 * PI, 25)[:-1]], s * .78, s * .86, .02)  # final drive, behind the sprocket
    prism([(-2.47 + .13 * math.cos(q), .74 + .13 * math.sin(q)) for q in np.linspace(0, 2 * PI, 17)[:-1]], s * .78, s * .90, .012)  # idler arm
    fender = [(2.34, 1.25)] + [(2.50 + .46 * math.cos(q), .82 + .46 * math.sin(q)) for q in np.linspace(1.75, .42, 12)]
    sheet(fender, s * .80, s * W, .010); [box((.012, .30, .10), (s * W, 2.50, 1.235), (-.10, 0, 0), .002)]
    for y in np.arange(-2.75, 2.35, .20): bolt((s * (W + .004), y, SIDE + .035), "X", .011, .012)  # strip for the sand shields
    box((.012, 5.05, .05), (s * (W + .002), -.27, SIDE + .035), b=.003)
    box((W - .80, 5.0, .02), (s * (W + .80) / 2, -.25, SIDE - .002), b=0)
    # welded armour in front of the ammunition racks
    plate = [(.42, 1.37), (.42, 1.93), (1.20, 1.93), (1.62, 1.68), (1.62, 1.37)]
    prism(plate, s * W, s * (W + .034), .006); prism([(y - 1.75, z + (0 if z < 1.5 else -.04 if y > .5 else -.16)) for y, z in ((.42, 1.37), (.42, 1.90), (1.30, 1.90), (1.30, 1.37))], s * W, s * (W + .034), .006)
star((W + .034, .98, 1.63), .20, (1, 0, 0), ringed=True); star((-W - .034, .98, 1.63), .20, (-1, 0, 0), ringed=True)
digits("3081467", (W, -2.35, 1.335), .11, (1, 0, 0), (0, 1, 0)); digits("3081467", (-W, -1.52, 1.335), .11, (-1, 0, 0), (0, -1, 0))
for x in np.linspace(-.76, .76, 20): bolt((x, 2.44, 1.332), "Z", .017, .03)  # bolted seam along the nose
box((1.62, .10, .03), (0, 2.42, 1.325), (-.12, 0, 0), .006)
for s in (-1, 1):  # towing eyes, front and rear
    for y, z, d in ((2.80, .72, 1), (-2.70, .70, -1)):
        prism([(y - d * .12, z - .06), (y - d * .12, z + .06), (y, z + .045), (y + d * .03, z), (y, z - .045)], s * .52 - .02, s * .52 + .02, .008); prism([(y - d * .12, z - .06), (y - d * .12, z + .06), (y, z + .045), (y + d * .03, z), (y, z - .045)], s * .52 + .05, s * .52 + .09, .008)
        pipe(arc((s * .555, y + d * .045, z), .055, -PI * .5 * d, PI * .5 * d + (PI if d < 0 else 0) * 0, 9, "YZ") if d > 0 else arc((s * .555, y - .045, z), .055, PI * .5, PI * 1.5, 9, "YZ"), .014, "steel"); cyl(.014, .15, (s * .555, y, z), "X", 8, "steel")
    # hoods over driver and bow gunner, each with its hatch and periscope
    x = s * .52; prism([(1.22, ROOF + .012), (1.60, ROOF - .005), (1.93, 1.60), (1.45, 1.70), (1.10, ROOF - .03)], x - .31, x + .31, .035, seg=3)
    box((.50, .40, .035), (x, 1.20, ROOF + .022), (0, 0, s * -.12), .012, seg=2); cyl(.085, .05, (x, 1.21, ROOF + .05), "Z", 20, b=.008); box((.15, .06, .07), (x, 1.225, ROOF + .09), b=.012); box((.12, .012, .035), (x, 1.258, ROOF + .098), b=.002, kind="black")
    for dx in (-.17, .17): cyl(.018, .10, (x + dx, 1.005, ROOF + .035), "X", 10)
    pipe([(x - .09, 1.05, ROOF + .04), (x - .09, 1.05, ROOF + .075), (x + .09, 1.05, ROOF + .075), (x + .09, 1.05, ROOF + .04)], .008)
    # head lamp in its cage
    p = on_glacis(s * .98, .30); lathe([(-.05, .02), (-.035, .055), (.0, .072), (.03, .075), (.036, .068)], p + Vector((0, .03, .11)), "Y", 18); cyl(.064, .008, p + Vector((0, .066, .11)), "Y", 18, "black"); cyl(.012, .10, p + Vector((0, 0, .04)), "Z", 8)
    for dx in (-.11, .0, .11): f = Vector((s * .98 + dx, 0, 0)); a, c = on_glacis(f.x, .17), on_glacis(f.x, .46); pipe([a, a + Vector((0, .03, .16)), a + Vector((0, -.02, .23)), c + Vector((0, .0, .12)), c], .009)
    a = on_glacis(s * .98, .17) + Vector((0, .025, .15)); pipe([a - Vector((.11, 0, 0)), a + Vector((.11, 0, 0))], .009)
    p = on_glacis(s * .70, .13); pipe([p + Vector((-.07, 0, 0)), p + Vector((-.06, .06, .09)), p + Vector((.06, .06, .09)), p + Vector((.07, 0, 0))], .018)  # lifting eyes
    pipe([(s * 1.02, -2.32, deck(-2.32)), (s * 1.02, -2.30, deck(-2.3) + .11), (s * 1.02, -2.16, deck(-2.16) + .11), (s * 1.02, -2.14, deck(-2.14))], .018)
    # filler caps, tail lamp, rear step
    for y in (-.62, -1.45): cyl(.115, .04, (s * 1.08, y, deck(y) + .015), "Z", 22, b=.008, rot=(.15, 0, 0)); box((.17, .025, .025), (s * 1.08, y, deck(y) + .045), (.15, 0, .5), .004)
    box((.10, .06, .07), (s * 1.12, -2.955, 1.43), b=.01); cyl(.026, .012, (s * 1.12, -2.99, 1.43), "Y", 12, "black"); pipe([(s * 1.12 - .09, -2.95, 1.52), (s * 1.12 - .09, -3.03, 1.50), (s * 1.12 + .09, -3.03, 1.50), (s * 1.12 + .09, -2.95, 1.52)], .009); pipe([(s * 1.12 - .09, -3.03, 1.50), (s * 1.12 - .09, -3.03, 1.38), (s * 1.12 - .09, -2.96, 1.36)], .009); pipe([(s * 1.12 + .09, -3.03, 1.50), (s * 1.12 + .09, -3.03, 1.38), (s * 1.12 + .09, -2.96, 1.36)], .009)
lathe([(-.05, .15), (.0, .155), (.03, .13), (.045, .06), (.047, 0)], (0, 1.18, ROOF + .02), "Z", 24)  # ventilator between the hatches
p = on_glacis(.60, .40); lathe([(-.06, .15), (.02, .145), (.07, .11), (.10, .055), (.105, .0)], p, "Y", 24, rot=(gl * .55, 0, 0))  # bow machine gun in its ball
lathe([(0, .034), (.16, .034), (.17, .028), (.17, 0)], p + Vector((0, .06, .03)), "Y", 12, "steel"); cyl(.013, .32, p + Vector((0, .20, .03)), "Y", 10, "steel")
# folded travel lock for the gun
p = on_glacis(0, .62, .04); pipe([p + Vector((-.16, .0, -.0)), p + Vector((0, .20, -.10)), p + Vector((.16, 0, 0))], .018); ring(.085, .06, .05, p + Vector((0, .24, -.13)), "X", 18)
# splash guard round the turret
[box((.16, .02, .07), (1.02 * math.sin(q), 1.02 * math.cos(q) + .02, ROOF + .03), (0, 0, -q), .003) for q in np.linspace(-.85, .85, 12)]
# engine deck: two grille doors with slats, hinges, handles
el = math.atan2(ROOF - 1.505, 3.22)
for s in (-1, 1):
    for y0, y1 in ((-1.62, -.90), (-2.46, -1.70)):
        mid = (y0 + y1) / 2; box((.035, y1 - y0, .035), (s * .025, mid, deck(mid) + .022), (el, 0, 0), .006); box((.035, y1 - y0, .035), (s * .80, mid, deck(mid) + .022), (el, 0, 0), .006)
        for y in (y0, y1): box((.80, .035, .035), (s * .41, y, deck(y) + .022), (el, 0, 0), .006)
        box((.76, y1 - y0 - .03, .006), (s * .41, mid, deck(mid) + .004), (el, 0, 0), 0, "black"); n = int((y1 - y0) / .052)
        for y in np.linspace(y0 + .045, y1 - .045, n): box((.76, .014, .046), (s * .41, y, deck(y) + .020), (el + .55, 0, 0), .002)
        for y in (y0 + .14, y1 - .14): cyl(.017, .12, (s * .83, y, deck(y) + .035), "Y", 10)
        pipe([(s * .12, y0 + .10, deck(y0 + .10) + .03), (s * .12, y0 + .10, deck(y0 + .1) + .075), (s * .26, y0 + .10, deck(y0 + .1) + .075), (s * .26, y0 + .10, deck(y0 + .10) + .03)], .008)
# rear plate: louvres that turn the exhaust down, tow hitch, stowage rack with bedrolls and cans
box((1.52, .03, .34), (0, -2.735, 1.03), (.1, 0, 0), .008)
for z in (.80, .88, .96, 1.04): box((1.40, .26, .012), (0, -2.79, z), (-.55, 0, 0), .003)
for x in (-.70, -.23, .23, .70): box((.012, .22, .34), (x, -2.79, .93), b=.003)
for s in (-1, 1): ring(.075, .060, .30, (s * .36, -2.70, 1.10), "Y", 18, "steel")
for x in np.linspace(-.84, .84, 5): pipe([(x, -2.88, 1.50), (x, -2.98, 1.53), (x, -3.36, 1.50), (x, -3.36, 1.72)], .011)
for z, y in ((1.72, -3.36), (1.50, -3.36), (1.52, -3.13)): pipe([(-.86, y, z), (.86, y, z)], .011)
HERE[0] = "Hull"
def roll(at, L, r, axis="X", kind="canvas"):
    lathe([(-L / 2, r * .35), (-L / 2, r * .92), (-L * .46, r), (-L * .28, r * .985), (-L * .25, r * .88), (-L * .22, r * .985), (0, r * 1.02), (L * .22, r * .985), (L * .25, r * .88), (L * .28, r * .985), (L * .46, r), (L / 2, r * .92), (L / 2, r * .35)], at, axis, 18, kind)
    for d in (-.25, .25): v = Vector(at); v["XYZ".index(axis)] += d * L; ring(r * .93, r * .84, .035, v, axis, 18, "canvas")
roll((-.36, -3.12, 1.655), .90, .125); roll((.30, -3.22, 1.63), .62, .10); roll((-.30, -3.10, 1.865), .70, .095)
def jerrycan(at, rot=(0, 0, 0)):
    m = Matrix.Translation(at) @ turn(rot); q = lambda *v: m @ Vector(v)
    o = box((.165, .345, .43), (0, 0, 0), b=.035, seg=3); o.data.transform(m)
    for d in (-.05, 0, .05): h = pipe([q(d, -.09, .21), q(d, -.09, .265), q(d, .07, .265), q(d, .07, .21)], .010)
    cyl(.034, .05, q(0, .135, .235), "Z", 12)
    for s in (-1, 1): b_ = box((.008, .30, .02), (0, 0, 0), b=.002); b_.data.transform(m @ Matrix.Translation((s * .084, 0, 0)) @ turn((.85, 0, 0))); b_ = box((.008, .30, .02), (0, 0, 0), b=.002); b_.data.transform(m @ Matrix.Translation((s * .084, 0, 0)) @ turn((-.85, 0, 0)))
jerrycan((.78, -3.13, 1.74), (0, 0, 0)); jerrycan((-.92, -.02, ROOF + .21), (0, 0, PI / 2 + .04)); jerrycan((-.92, -.02 - .185, ROOF + .20), (.02, 0, PI / 2))
# tools strapped to the deck, tow cable down the left side
def on(x, y, h=.03): return Vector((x, y, deck(y) + h))
pipe([on(.98, -2.02), on(.98, -1.10)], .016, "wood"); prism([(-1.09, 0), (-.80, .0), (-.80, .02), (-1.09, .02)], .86, 1.10, .006, "steel").data.transform(Matrix.Translation((0, 0, deck(-.95) + .025)))
pipe([on(1.20, -2.40), on(1.20, -1.72)], .017, "wood"); box((.06, .22, .05), on(1.20, -1.68, .035), (0, 0, PI / 2), .008, "steel")
pipe([on(-1.14, -2.60, .02)] + [on(-1.14 + .025 * math.sin(k), y, .02) for k, y in enumerate(np.linspace(-2.45, .1, 14))] + [Vector((-1.16, .5, ROOF + .02)), Vector((-1.18, 1.05, ROOF + .02))], .015, "steel")
for e in (on(-1.14, -2.68, .02), Vector((-1.19, 1.13, ROOF + .02))): pipe(arc(e, .05, 0, 2 * PI * .97, 14, "XY"), .014, "steel", closed=True)
for k in range(4): box((.40, .145, .055), on_glacis(-.02, .10 + .105 * k, .035) + Vector((0, 0, 0)), (-gl, 0, 0), .010, "steel") if k < 2 else None  # spare track shoes on the nose
# the six spring brackets, bolted to the hull
BOGIES = (1.63, .17, -1.29)
for s in (-1, 1):
    X = lambda x: s * x
    for y in BOGIES:
        o = prism([(y - .19, .84), (y + .19, .84), (y + .175, .66), (y + .125, .40), (y - .125, .40), (y - .175, .66)], X(.80), X(1.205), .022, seg=2)
        prism([(y - .235, .88), (y + .235, .88), (y + .235, .52), (y - .235, .52)], X(.788), X(.815), .008)
        for dy in (-.205, .205):
            for z in (.56, .645, .73, .815): bolt((X(.822), y + dy, z), "X", .014, .02)
        for dy in np.linspace(-.125, .125, 5): prism([(y + dy - .016, .83), (y + dy + .016, .83), (y + dy * .74 + .014, .42), (y + dy * .74 - .014, .42)], X(1.20), X(1.222), .007)
        for dy in (-.07, .07): cyl(.028, .02, (X(1.215), y + dy, .435), "X", 14, b=.004); [bolt((X(x_), y + dy, .39), "Z", .015, .04) for x_ in (1.0, 1.16)]
        for d in (-1, 1): lathe([(0, .085), (.02, .095), (.05, .095), (.055, .075), (.09, .075), (.095, .055), (.12, .055)], (X(1.054), y + d * .085, .60), "Z", 18, rot=(PI, 0, 0))  # volute springs peeping out
        skid = [(y - .13, .845), (y - .10, .905), (y + .02, .925), (y + .20, .925), (y + .30, .895), (y + .335, .84), (y + .325, .80)]; sheet(skid, X(.96), X(1.15), .014)
        prism([(y - .15, .85), (y - .10, .76), (y - .30, .885), (y - .325, .935), (y - .29, .965), (y - .24, .945)], X(1.155), X(1.185), .010); cyl(.022, .20, (X(1.10), y - .285, .925), "X", 12)
# ============================================================ turret, turning about x = y = 0
RING = 2.0; HERE[0] = "Turret"
def t_(p): return Vector(p) + Vector((0, 0, 0))
loft([(RING - .012, .84, .93, .885, 2.2, 2.2), (RING + .035, .87, .97, .93, 2.3, 2.3), (RING + .06, .88, 1.13, .955, 2.35, 2.6), (RING + .11, .88, 1.215, .965, 2.4, 2.75), (RING + .22, .86, 1.235, .965, 2.4, 2.8), (RING + .33, .82, 1.23, .945, 2.35, 2.8),
      (RING + .43, .76, 1.205, .905, 2.25, 2.7), (RING + .51, .68, 1.15, .84, 2.1, 2.6), (RING + .575, .585, 1.055, .745, 2., 2.5), (RING + .62, .45, .93, .62, 2., 2.4), (RING + .648, .28, .74, .46, 2., 2.3), (RING + .66, .10, .50, .28, 2., 2.2)], 64)
TOP = RING + .655; GUN = (0, .64, RING + .235)
cyl(.90, .05, (0, 0, RING - .02), "Z", 48)
prism([(.62, RING + .055), (.98, RING + .055), (1.03, RING + .12), (1.02, RING + .33), (.92, RING + .46), (.62, RING + .50)], -.66, -.615, .02); prism([(.62, RING + .055), (.98, RING + .055), (1.03, RING + .12), (1.02, RING + .33), (.92, RING + .46), (.62, RING + .50)], .615, .66, .02)  # cheeks the gun shield turns between
box((1.26, .30, .05), (0, .86, RING + .055), b=.015); box((1.24, .06, .42), (0, .78, RING + .26), b=.01, kind="black")
for s in (-1, 1): [bolt((s * .668, y, RING + z), "X", .016, .016) for y, z in ((.92, .10), (.95, .24), (.90, .38), (.75, .44))]
C = (.40, -.28); ring(.375, .285, .075, (*C, TOP + .010), "Z", 40, b=.010); ring(.335, .285, .045, (*C, TOP + .060), "Z", 40, b=.006); cyl(.286, .01, (*C, TOP - .02), "Z", 32, "black")  # commander's hatch ring
[bolt((C[0] + .352 * math.cos(q), C[1] + .352 * math.sin(q), TOP + .052), "Z", .012, .012) for q in np.linspace(0, 2 * PI, 13)[:-1]]
L_ = (-.42, -.22); lathe([(-.03, .27), (.015, .27), (.03, .255), (.032, .0)], (*L_, TOP - .012), "Z", 32).data.transform(Matrix.Translation((L_[0], L_[1], 0)) @ Matrix.Diagonal((.82, 1.12, 1, 1)) @ Matrix.Translation((-L_[0], -L_[1], 0)))  # loader's oval hatch
[cyl(.018, .10, (L_[0] - .235, L_[1] + d, TOP + .015), "Y", 10) for d in (-.12, .12)]; pipe([(L_[0] + .08, L_[1] - .08, TOP + .01), (L_[0] + .08, L_[1] - .08, TOP + .06), (L_[0] + .08, L_[1] + .08, TOP + .06), (L_[0] + .08, L_[1] + .08, TOP + .01)], .009)
P_ = (.42, .30); cyl(.095, .05, (*P_, TOP - .055), "Z", 22, b=.008); box((.15, .065, .09), (*P_, TOP - .005), b=.014); box((.12, .012, .04), (P_[0], P_[1] + .034, TOP + .01), b=.002, kind="black")  # gunner's periscope
pipe([(P_[0] - .11, P_[1] + .09, TOP - .07), (P_[0] - .11, P_[1] + .08, TOP + .055), (P_[0] + .11, P_[1] + .08, TOP + .055), (P_[0] + .11, P_[1] + .09, TOP - .07)], .007)
lathe([(-.06, .14), (.0, .145), (.025, .125), (.045, .07), (.05, 0)], (0, -.84, TOP - .02), "Z", 24)  # ventilator
lathe([(-.05, .075), (.05, .07), (.06, .055), (.09, .05), (.09, 0)], (-.52, -.86, TOP - .05), "Z", 18)  # aerial pot
cyl(.045, .10, (-.55, .28, TOP - .06), "Z", 14, rot=(-.35, 0, 0)); cyl(.034, .11, (-.55, .28, TOP - .055), "Z", 14, "black", rot=(-.35, 0, 0))  # smoke mortar
box((.02, .10, .06), (.16, .16, TOP + .02), b=.003); box((.02, .02, .05), (.16, .42, TOP - .01), b=.003)  # sighting vanes
for x, y, z in ((.80, -.45, .46), (-.80, -.45, .46), (.56, .42, .56), (-.56, .42, .56)): n = Vector((x, y * .5, .0)).normalized(); s = Vector((-n.y, n.x, 0)); c = Vector((x, y, RING + z)); pipe([c - s * .05 - n * .03, c - s * .045 + n * .055 + Vector((0, 0, .02)), c + s * .045 + n * .055 + Vector((0, 0, .02)), c + s * .05 - n * .03], .016)
prism([(-.52, RING + .16), (-.52, RING + .36), (-.34, RING + .36), (-.34, RING + .16)], -.925, -.975, .02); cyl(.02, .20, (-.965, -.545, RING + .26), "Z", 10); cyl(.03, .02, (-.985, -.43, RING + .26), "X", 14)  # pistol port
star((.957, -.42, RING + .27), .155, (1, -.05, .10)); star((-.957, -.02, RING + .27), .155, (-1, .02, .08))
for x in (-.42, -.14, .14, .42): box((.05, .06, .03), (x, -1.235, RING + .30), b=.004); 
pipe([(-.62, -1.20, RING + .32), (-.60, -1.33, RING + .32), (.60, -1.33, RING + .32), (.62, -1.20, RING + .32)], .010); pipe([(-.62, -1.20, RING + .14), (-.60, -1.40, RING + .13), (.60, -1.40, RING + .13), (.62, -1.20, RING + .14)], .010)
for x in np.linspace(-.6, .6, 5): pipe([(x, -1.33, RING + .32), (x, -1.40, RING + .13), (x, -1.18, RING + .12)], .008)
box((.42, .17, .19), (.30, -1.305, RING + .235), (0, .0, .03), .012, "wood"); box((.30, .16, .17), (-.36, -1.305, RING + .23), (0, 0, -.05), .010); roll((-.02, -1.30, RING + .41), .80, .085)
# ============================================================ parts that move on the turret
HERE[0] = "Aerial"; AER = (-.52, -.86, TOP + .04); lathe([(0, .016), (.05, .012), (.10, .007), (1.9, .0035), (1.92, 0)], AER, "Z", 6, "steel")
for side, name in ((-1, "HatchLeft"), (1, "HatchRight")):  # two half lids that swing outward
    HERE[0] = name; n = 18; pts = [(C[0] + side * .31 * math.sin(q), C[1] + .31 * math.cos(q)) for q in np.linspace(.03, PI - .03, n)]; bm = bmesh.new(); lo = [bm.verts.new((*p, TOP + .080)) for p in pts]; hi = [bm.verts.new((*p, TOP + .112)) for p in pts]
    bm.faces.new(lo); bm.faces.new(hi[::-1]); [bm.faces.new((lo[i], lo[(i + 1) % n], hi[(i + 1) % n], hi[i])) for i in range(n)]; bmesh.ops.recalc_face_normals(bm, faces=bm.faces); add(bev(new(bm), .008, 2))
    x = C[0] + side * .325; [cyl(.018, .09, (x, C[1] + d, TOP + .088), "Y", 10) for d in (-.10, .10)]; [box((.10, .05, .018), (x - side * .05, C[1] + d, TOP + .118), b=.004) for d in (-.10, .10)]
    pipe([(C[0] + side * .10, C[1] - .06, TOP + .11), (C[0] + side * .10, C[1] - .06, TOP + .15), (C[0] + side * .10, C[1] + .06, TOP + .15), (C[0] + side * .10, C[1] + .06, TOP + .11)], .008)
    if side > 0: cyl(.06, .03, (C[0] + .17, C[1] + .15, TOP + .12), "Z", 16); box((.10, .045, .05), (C[0] + .17, C[1] + .15, TOP + .15), b=.01)
HERE[0] = "Shield"; gy, gz = GUN[1], GUN[2]  # tips up and down with the gun, around GUN
prism([(gy + .40 * math.cos(q) * (1 if abs(q) < 1.2 else .92), gz + .285 * math.sin(q)) for q in np.linspace(-1.75, 1.75, 21)] + [(gy - .05, gz)], -.60, .60, .03, seg=3)
loft([(gz - .235, .20, .1, .20, 2, 2), (gz - .20, .30, .1, .29, 2.3, 2), (gz - .10, .40, .1, .35, 2.5, 2), (gz + .02, .43, .1, .36, 2.5, 2), (gz + .12, .39, .1, .33, 2.4, 2), (gz + .20, .30, .1, .26, 2.2, 2), (gz + .235, .20, .1, .16, 2, 2)], 32).data.transform(Matrix.Translation((0, gy + .055, 0)))
lathe([(0, .175), (.08, .165), (.16, .135), (.22, .125), (.235, .115), (.235, .084)], (0, gy + .42, gz), "Y", 28)
lathe([(0, .055), (.06, .05), (.07, .035), (.07, .0)], (-.27, gy + .385, gz + .01), "Y", 16); cyl(.021, .16, (-.27, gy + .47, gz + .01), "Y", 12, "steel"); cyl(.010, .02, (-.27, gy + .552, gz + .01), "Y", 10, "black")  # machine gun beside the cannon
lathe([(0, .05), (.05, .045), (.05, .0)], (.27, gy + .385, gz + .03), "Y", 16); cyl(.022, .01, (.27, gy + .437, gz + .03), "Y", 12, "black")  # gunner's telescope
for s in (-1, 1): [bolt((s * .47, gy + .388 + d, gz + z), "Y", .016, .018) for z, d in ((-.13, -.03), (.13, -.03))]; pipe([(s * .33, gy + .22, gz + .24), (s * .33, gy + .22, gz + .30), (s * .33, gy + .10, gz + .31), (s * .33, gy + .10, gz + .25)], .012)
HERE[0] = "Barrel"; lathe([(-.35, .080), (.60, .080), (.62, .078), (1.20, .071), (2.10, .0605), (2.16, .0605), (2.175, .058), (2.18, .050), (2.18, .0375), (1.55, .0375), (1.55, 0)], (0, gy, gz), "Y", 32); cyl(.0374, .012, (0, gy + 1.60, gz), "Y", 24, "black")
# ============================================================ running gear, each at the origin, axle along x
HERE[0] = "Wheel"; ring(.254, .205, .228, (0, 0, 0), "X", 40, "rubber", b=.008); ring(.208, .190, .20, (0, 0, 0), "X", 40, b=.003)
lathe([(-.045, 0), (-.045, .06), (-.018, .10), (-.012, .192), (.012, .192), (.018, .10), (.045, .06), (.045, 0)], (0, 0, 0), "X", 40)
for i in range(6): q = PI / 3 * i; [prism([(y * math.cos(q) - z * math.sin(q), y * math.sin(q) + z * math.cos(q)) for y, z in ((-.022, .05), (.022, .05), (.012, .195), (-.012, .195))], s * .014, s * .038, .005, taper=.96) for s in (-1, 1)]
for s in (-1, 1): lathe([(0, .062), (.06, .058), (.075, .05), (.075, .0)], (s * .04, 0, 0), "X", 20, rot=(0, 0, 0 if s > 0 else PI)); [bolt((s * .055, .045 * math.cos(q), .045 * math.sin(q)), "X", .007, .012) for q in np.linspace(0, 2 * PI, 7)[:-1]]
HERE[0] = "Sprocket"; R = 13 * .1524 / (2 * PI); lathe([(-.17, 0), (-.17, .13), (-.15, .15), (-.13, .19), (.13, .19), (.15, .15), (.17, .13), (.17, 0)], (0, 0, 0), "X", 32)
def tooth_ring(x):
    n = 13; pts = []
    for i in range(n):
        for d, r in ((-.5, R - .052), (-.36, R - .046), (-.22, R - .012), (-.10, R + .030), (.0, R + .036), (.10, R + .030), (.22, R - .012), (.36, R - .046)): q = 2 * PI * (i + d) / n; pts.append((r * math.cos(q), r * math.sin(q)))
    bm = bmesh.new(); k = len(pts); inner = [(.165 * math.cos(2 * PI * (i / k - .5 / n)), .165 * math.sin(2 * PI * (i / k - .5 / n))) for i in range(k)]; L = [[bm.verts.new((x + e, y, z)) for y, z in p] for e in (-.0135, .0135) for p in (pts, inner)]
    for i in range(k):
        j = (i + 1) % k; bm.faces.new((L[0][i], L[0][j], L[1][j], L[1][i])); bm.faces.new((L[2][i], L[3][i], L[3][j], L[2][j])); bm.faces.new((L[0][i], L[2][i], L[2][j], L[0][j])); bm.faces.new((L[1][i], L[1][j], L[3][j], L[3][i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); add(bev(new(bm), .004, 1)); 
    for i in range(n): q = 2 * PI * i / n; bolt((x + math.copysign(.018, x), .205 * math.cos(q), .205 * math.sin(q)), "X", .013, .014); cyl(.021, .029, (x, .236 * math.cos(q + PI / n), .236 * math.sin(q + PI / n)), "X", 14, "black")
for x in (-.185, .185): tooth_ring(x)
for s in (-1, 1): [cyl(.019, .03, (s * .175, .105 * math.cos(q), .105 * math.sin(q)), "X", 6) for q in np.linspace(0, 2 * PI, 10)[:-1]]; lathe([(0, .062), (.02, .058), (.03, .0)], (s * .17, 0, 0), "X", 20, rot=(0, 0, 0 if s > 0 else PI))
HERE[0] = "Idler"
for x in (-.075, .075):
    ring(.280, .235, .075, (x, 0, 0), "X", 40, b=.006); lathe([(-.014, 0), (-.014, .24), (.014, .24), (.014, 0)], (x, 0, 0), "X", 40); [cyl(.045, .031, (x, .165 * math.cos(q), .165 * math.sin(q)), "X", 18, "black") for q in np.linspace(0, 2 * PI, 7)[:-1]]
cyl(.10, .20, (0, 0, 0), "X", 24, b=.01)
for s in (-1, 1): lathe([(0, .075), (.05, .068), (.06, .05), (.06, 0)], (s * .09, 0, 0), "X", 20, rot=(0, 0, 0 if s > 0 else PI)); [bolt((s * .115, .083 * math.cos(q), .083 * math.sin(q)), "X", .010, .05) for q in np.linspace(0, 2 * PI, 7)[:-1]]
HERE[0] = "Roller"; lathe([(-.085, .095), (-.085, .120), (-.075, .125), (.075, .125), (.085, .120), (.085, .095), (.05, .085), (-.05, .085), (-.085, .095)], (0, 0, 0), "X", 28, "steel"); cyl(.09, .11, (0, 0, 0), "X", 24, b=.006); cyl(.035, .19, (0, 0, 0), "X", 14, b=.004)
[bolt((s * .058, .062 * math.cos(q), .062 * math.sin(q)), "X", .010, .012) for s in (-1, 1) for q in np.linspace(0, 2 * PI, 7)[:-1]]
HERE[0] = "Arm"; A = .355  # from the pivot near the bracket (origin) forward to the axle; the rear arm is the same one turned round
for s in (-1, 1):
    prism([(-.058, -.05), (-.058, .050), (.05, .058), (.26, .048), (A + .02, .042), (A + .05, .0), (A + .02, -.042), (.24, -.050)], s * .125, s * .160, .010); lathe([(0, .052), (.03, .048), (.045, .034), (.045, 0)], (s * .155, A, 0), "X", 18, rot=(0, 0, 0 if s > 0 else PI)); cyl(.026, .03, (s * .205, A, 0), "X", 6)
    for y in (.09, .19): cyl(.017, .039, (s * .1475, y, -.005), "X", 12, "black")
    prism([(-.06, .115), (.02, .155), (.15, .105), (.245, .060), (.225, .035), (.05, .055), (-.06, .065)], s * .085, s * .125, .010)
cyl(.026, .33, (0, A, 0), "X", 14, "steel"); box((.17, .10, .05), (0, .0, .10), b=.012)
HERE[0] = "Link"  # one track shoe. The path it follows runs through the pins; +z is toward the wheels
box((.415, .118, .048), (0, 0, -.002), b=.010, kind="rubber")
for s in (-1, 1):
    b1 = box((.215, .030, .014), (s * .098, .0, -.030), (0, 0, s * .30), .004, "rubber"); box((.18, .026, .012), (s * .11, -.040 if 0 else .036, -.029), (0, 0, s * .30), .004, "rubber")
    [cyl(.0135, .475, (0, d * .044, 0), "X", 6, "steel") for d in ((-1, 1) if s > 0 else ())]
    prism([(.0762 + .064 * (1 if abs(q) < PI / 2 else -1) * .5 + .024 * math.cos(q), .024 * math.sin(q)) for q in np.linspace(-PI * .99, PI * .99, 12)], s * .205, s * .243, 0, "steel")  # connector to the next shoe
    prism([(.0762 - .030, .018), (.0762 + .030, .018), (.0762 + .017, .062), (.0762 + .009, .103), (.0762 - .009, .103), (.0762 - .017, .062)], s * .176, s * .226, .005, "steel", taper=.86)  # guide tooth
# ============================================================ finish: join, wear, shade, place
PIVOT = {"Turret": (0, 0, RING), "Shield": GUN, "Barrel": GUN, "Aerial": AER, "HatchLeft": (C[0] - .325, C[1], TOP + .088), "HatchRight": (C[0] + .325, C[1], TOP + .088)}
PARENT = {"Shield": "Turret", "Aerial": "Turret", "HatchLeft": "Turret", "HatchRight": "Turret", "Barrel": "Shield"}; LOOSE = ("Wheel", "Sprocket", "Idler", "Roller", "Arm", "Link"); MADE = {}
for name, objs in PARTS.items():
    bpy.ops.object.select_all(action="DESELECT"); [o.select_set(True) for o in objs]; bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1: bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active; o.name = o.data.name = name; bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.triangulate(bm, faces=bm.faces)
    if name in ("Hull", "Turret"):  # enough points to hold the shading
        for _ in range(3):
            long = [e for e in bm.edges if e.calc_length() > .28 and max(f.calc_area() for f in e.link_faces or [bm.faces[0]]) > .012] if bm.faces.ensure_lookup_table() is None else []
            if not long: break
            bmesh.ops.subdivide_edges(bm, edges=long, cuts=1); bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.normal_update(); uv = bm.loops.layers.uv.new("UVMap")
    for f in bm.faces:
        ax = max(range(3), key=lambda i: abs(f.normal[i]))
        for l in f.loops: p = l.vert.co; l[uv].uv = (p.y, p.z) if ax == 0 else (p.x, p.z) if ax == 1 else (p.x, p.y)
    wear = np.zeros(len(bm.verts), np.float32)
    for i, v in enumerate(bm.verts):
        if v.link_edges: wear[i] = np.clip(np.mean([v.normal.dot((v.co - e.other_vert(v).co).normalized()) for e in v.link_edges]) * 1.7, 0, 1)
    bm.to_mesh(o.data); bm.free(); bpy.ops.object.select_all(action="DESELECT"); o.select_set(True); bpy.ops.object.shade_smooth_by_angle(angle=math.radians(36)); MADE[name] = (o, wear)
sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = 64; sc.cycles.device = "CPU"; sc.render.bake.target = "VERTEX_COLORS"
bpy.ops.mesh.primitive_plane_add(size=30); plane = bpy.context.object
for name, (o, wear) in MADE.items():
    me = o.data
    for n2, (o2, _) in MADE.items(): o2.hide_render = n2 != name if name in LOOSE else n2 in LOOSE
    plane.hide_render = name in LOOSE; ao = me.color_attributes.new("AO", "FLOAT_COLOR", "POINT"); me.color_attributes.active_color = ao
    me.materials.clear(); me.materials.append(bpy.data.materials.get("Tank") or bpy.data.materials.new("Tank"))
    bpy.ops.object.select_all(action="DESELECT"); o.select_set(True); bpy.context.view_layer.objects.active = o; bpy.ops.object.bake(type="AO")
    n = len(me.vertices); a = np.empty(n * 4, np.float32); me.color_attributes["AO"].data.foreach_get("color", a); a = np.clip(a.reshape(-1, 4)[:, 0] * 1.05, 0, 1); kind = np.empty(n, np.float32); me.attributes["kind"].data.foreach_get("value", kind); me.color_attributes.remove(me.color_attributes["AO"])
    lay = me.uv_layers.new(name="Info"); vi = np.empty(len(me.loops), np.int32); me.loops.foreach_get("vertex_index", vi); lay.data.foreach_set("uv", np.c_[(kind[vi] + np.clip(wear[vi], 0, 1) * .9) / 8, 1 - a[vi]].astype(np.float32).ravel()); me.attributes.remove(me.attributes["kind"])
    print("TANK", name, "triangles", len(me.polygons), "size", [round(x, 2) for x in o.dimensions], "light", a.mean().round(2))
bpy.data.objects.remove(plane)
for name, (o, _) in MADE.items():
    if name in PIVOT: p = Vector(PIVOT[name]); o.data.transform(Matrix.Translation(-p)); o.location = p - (Vector(PIVOT[PARENT[name]]) if name in PARENT else Vector())
for name, up in PARENT.items(): MADE[name][0].parent = MADE[up][0]
bpy.ops.object.select_all(action="SELECT"); bpy.ops.export_scene.gltf(filepath=f"{OUT}/sherman.glb", export_format="GLB", use_selection=True, export_materials="PLACEHOLDER", export_vertex_color="ACTIVE", export_all_vertex_colors=False)
print("TANK done", os.path.getsize(f"{OUT}/sherman.glb") // 1024, "KB")
