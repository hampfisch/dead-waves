"""Builds the abandoned five-storey block, its barrier and the auto turret, and writes the floor plan the zombies walk by.
Run: Blender -b --factory-startup -P tools/make_building.py   then: tools/run.sh 100 --headless --import
Everything below is in game axes: x east, y up, z south, metres from the middle of the building at floor level.
Second UV: x = material number / 8, y = baked light. Shader: world/shaders/building.gdshader (KIND) and tank.gdshader for the turret."""
import bpy, bmesh, math, os, sys, json, numpy as np
from mathutils import Vector, Matrix, Euler, noise
from mathutils.geometry import tessellate_polygon
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); OUT = f"{ROOT}/assets/models/building"
OUTER, INNER, STEP, RAW, REBAR, WOOD, DARK, GLASS, PAINTED, BRICK = range(10)
X, Z, H, T, W = 15., 8., 3.6, .3, 3.0     # half length, half depth, storey height, slab and wall thickness, half size of a stairwell
AT = [85.3, -134.1]; YAW = -1.0015          # where it stands on the map, and how far it is turned: its front looks at the highway
rng = np.random.default_rng(5); U = lambda a, b: float(rng.uniform(a, b))
WELL = [(-11.7, -4.7, 1), (11.7, -4.7, -1)]  # west and east stairwell: middle x, middle z, which side its door corner is on
STAIR = [0, 1, 0, 1, 0]                     # the stairs from storey k up are in this well; you cross every storey
PART = [0., 2., -2., 1.6, -1.]; DOOR = [2., -3.5, 3.2, -3., 2.4]   # the wall across each storey, and the middle of its doorway
PX = {}                                     # storey -> bmesh
SOLID = [[] for _ in range(6)]              # what blocks a walker on each level: x0, z0, x1, z1
B = lambda x, y, z: Vector((x, -z, y))
class Part:
    def __init__(s): s.bm = bmesh.new(); s.k = s.bm.faces.layers.int.new("kind")
VIS = [Part() for _ in range(6)]; COL = Part(); RAIL = Part(); UNUSED = Part()  # old window posts: still drawn, so the dice fall as before and the floor plan stays
WINDOWS = []; TORN = []                     # openings to dress up at the end: (storey, outline, frame)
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
    """A flat shape with holes, pulled to a thickness. frame(u, v, w) gives the point; kinds = front, back, edge."""
    def ccw(q, want): return q if (sum((b[0] - a[0]) * (b[1] + a[1]) for a, b in zip(q, q[1:] + q[:1])) < 0) == want else q[::-1]
    loops = [ccw(untangle(outline), True)] + [ccw(untangle(h), False) for h in holes]; flat = [q for l in loops for q in l]; n = len(flat)
    tris = tessellate_polygon([[Vector((a, b, 0)) for a, b in l] for l in loops]); pts = [frame(a, b, 0) for a, b in flat] + [frame(a, b, thick) for a, b in flat]
    faces = [tuple(t) for t in tris] + [tuple(i + n for i in t) for t in tris]; area = lambda l: abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(l, l[1:] + l[:1]))) / 2; off = sum(area([flat[i] for i in f]) for f in tris) - area(loops[0]) + sum(area(l) for l in loops[1:])
    if abs(off) > 1e-3: print("PLATE wrong by %.4f m2" % off)
    ks = [kinds[0]] * len(tris) + [kinds[1]] * len(tris); at = 0
    for l in loops:
        m = len(l)
        for i in range(m): a, b = at + i, at + (i + 1) % m; faces.append((a, b, b + n, a + n)); ks.append(kinds[2])
        at += m
    solid(p, pts, faces, ks)
def box(p, a, b, kind, turn=None):
    pts = [(x, y, z) for x in (a[0], b[0]) for y in (a[1], b[1]) for z in (a[2], b[2])]
    if turn is not None: c = [(a[i] + b[i]) / 2 for i in range(3)]; m = Euler(turn).to_matrix(); pts = [tuple(m @ Vector([q[i] - c[i] for i in range(3)]) + Vector(c)) for q in pts]
    solid(p, pts, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)], [kind] * 6)
def both(k, *a, **kw):
    box(VIS[k], *a, **kw); box(COL, *a, **kw)
def rod(p, pts, r, kind, seg=5):
    """A bent bar through these points."""
    rings = []; q = [Vector(t) for t in pts]
    for i, c in enumerate(q):
        d = (q[min(i + 1, len(q) - 1)] - q[max(i - 1, 0)]).normalized(); s = d.cross(Vector((0, 1, 0)) if abs(d.y) < .9 else Vector((1, 0, 0))).normalized(); t = d.cross(s)
        rings.append([tuple(c + (s * math.cos(a) + t * math.sin(a)) * r) for a in np.linspace(0, 2 * math.pi, seg, endpoint=False)])
    v = [x for g in rings for x in g]; f = [(i * seg + j, i * seg + (j + 1) % seg, (i + 1) * seg + (j + 1) % seg, (i + 1) * seg + j) for i in range(len(q) - 1) for j in range(seg)] + [tuple(range(seg)), tuple(range(len(v) - seg, len(v)))]
    solid(p, v, f, [kind] * len(f))
def chunk(p, at, r, kind=RAW, col=False):
    """A broken lump of masonry."""
    b2 = bmesh.new(); bmesh.ops.create_icosphere(b2, subdivisions=1, radius=1); m = Euler((U(0, 6), U(0, 6), U(0, 6))).to_matrix() @ Matrix.Diagonal((U(.6, 1.2), U(.4, .8), U(.6, 1.1)))
    ps = [Vector(at) + m @ (v.co * U(.72, 1.1)) * r for v in b2.verts]; fs = [tuple(v.index for v in f.verts) for f in b2.faces]; b2.free()
    for q in ([p, COL] if col else [p]): solid(q, [tuple(a) for a in ps], fs, [kind] * len(fs))
def jag(x0, y0, x1, y1, amp=.16, step=.33):
    """Ragged hole around a rectangle, never reaching outside it."""
    out = []; per = [(x0, y0, x1, y0), (x1, y0, x1, y1), (x1, y1, x0, y1), (x0, y1, x0, y0)]
    for i, (a, b, c, d) in enumerate(per):
        n = max(2, round(math.hypot(c - a, d - b) / step)); nx, ny = [(0, 1), (-1, 0), (0, -1), (1, 0)][i]
        for j in range(n): k = j / n; w = U(0, amp) * (2.6 if j == 0 else 1); w2 = w if j else U(.1, .35); out.append((a + (c - a) * k + nx * w + (w2 if j == 0 and i in (0, 3) else -w2 if j == 0 else 0) * abs(ny), b + (d - b) * k + ny * w))
    return out
def bars(p, hole, frame, n):
    for i in rng.choice(len(hole), min(n, len(hole)), replace=False):
        u, v = hole[i]; cu = sum(q[0] for q in hole) / len(hole); cv = sum(q[1] for q in hole) / len(hole); d = Vector((cu - u, cv - v)).normalized() * U(.25, .6); w = U(.08, .22)
        rod(p, [frame(u - d.x * .2, v - d.y * .2, w), frame(u + d.x * .5, v + d.y * .5, w + U(-.05, .05)), frame(u + d.x, v + d.y - U(0, .2), w + U(-.25, .25))], .011, REBAR, 4)
# ---- outer walls: one letter per bay. w window, x blown out, X blown out down to the floor, s solid, h high slit, d door
LONG, SHORT = 10, 5
SOUTH = ["hhhhs" "dwXws", "wxwww" "swxww", "wwsws" "wwxxw", "xwwww" "wwwxw", "wwxws" "wwsss"]   # west to east
NORTH = ["shhhh" "swdww", "sswxw" "wwwws", "wswww" "sxwws", "swwxw" "wwwss", "ssxww" "wwwws"]
EAST = ["wwwXs", "wswxw", "swwwx", "wsxww", "wwsss"]; WEST = ["shshs", "swxww", "wsxxw", "swwxw", "wsxww"]  # north to south
def facade(k, plan, L, frame, cut=None):
    n = len(plan); bay = 2 * L / n; holes = []; ragged = []
    for i, c in enumerate(plan):
        m = -L + (i + .5) * bay
        if cut and cut(m + bay * .5) < H - .05: continue
        if c == "w": h = [(m - .78, .95), (m + .78, .95), (m + .78, 2.55), (m - .78, 2.55)] if rng.random() < .55 else jag(m - .92, .85, m + .92, 2.7, .13, .4)
        elif c == "h": h = [(m - .7, 2.25), (m + .7, 2.25), (m + .7, 2.85), (m - .7, 2.85)]
        elif c == "x": h = jag(m - bay * .46, .32, m + bay * .46, 3.05, .24); ragged.append(h)
        elif c in "Xd": w = 1.35 if c == "X" else 1.05; h = None
        else: continue
        if h: holes.append(h)
        else: ragged.append((m - w, m + w, c))
    top = [(L, H), (-L, H)] if not cut else [(u, min(H, cut(u)) - (U(0, .3) if cut(u) < H else 0)) for u in np.arange(L, -L - .01, -.4)]
    # openings that reach the floor are notches in the bottom edge
    base = [(-L, 0)]
    for r in sorted([q for q in ragged if isinstance(q, tuple)]):
        a, b, c = r; hi = 2.95 if c == "X" else 2.45; side = lambda x, s, up: [(x + s * (U(0, .22) if c == "X" else U(0, .05)), y) for y in (np.linspace(0, hi, 8) if up else np.linspace(hi, 0, 8))]
        base += side(a, 1, True) + [(x, hi + (U(-.25, .1) if c == "X" else 0)) for x in np.linspace(a, b, 8)[1:-1]] + side(b, -1, False)
    base += [(L, 0)]
    for p in (VIS[k], COL): plate(p, base + top, holes, lambda u, v, w: frame(u, v + k * H, w), T, (OUTER, INNER, BRICK))
    f_ = lambda u, v, w: frame(u, v + k * H, w)
    for h in holes: (WINDOWS if len(h) == 4 else TORN).append((k, h, f_))
    TORN.append((k, base[1:-1], f_)) if len(base) > 2 else None
    if cut: TORN.append((k, [q for q in top if q[1] < H - .4], f_))
    for h in ragged:
        if not isinstance(h, tuple): bars(VIS[k], h, lambda u, v, w: frame(u, v + k * H, w), 9)
    for h in holes:  # sills and what is left of the frames
        if len(h) == 4 and h[0][1] < 1:
            (a, b), (c, d) = h[0], h[2]; f = lambda u, v, w: frame(u, v + k * H, w)
            q = [f(a - .1, b - .10, -.10), f(c + .1, b, .02)]; box(VIS[k], [min(q[0][i], q[1][i]) for i in range(3)], [max(q[0][i], q[1][i]) for i in range(3)], RAW)
            if rng.random() < .6:
                for u in (a + .03, (a + c) / 2, c - .03):
                    if rng.random() < .8: rod(UNUSED, [f(u, b, .16), f(u + U(-.02, .02), d if rng.random() < .7 else U(b + .4, d), .16)], .022, WOOD, 4)
S_ = lambda u, v, w: (u, v, Z - w); N_ = lambda u, v, w: (u, v, -Z + w); E_ = lambda u, v, w: (X - w, v, u); W_ = lambda u, v, w: (-X + w, v, u)
def fall(L, start, low):  # wall top running down towards the collapsed south-east corner
    return lambda u: H if u < start else H - (H - low) * min(1, (u - start) / (L - start)) ** .75 + .25 * noise.noise((u * 1.7, start, 0))
LEDGES = []
for k in range(5):
    facade(k, SOUTH[k], X, S_, fall(X, 8.6, .5) if k == 4 else None); facade(k, NORTH[k], X, N_); facade(k, EAST[k], Z - T, E_, fall(Z - T, 1.6, .5) if k == 4 else None); facade(k, WEST[k], Z - T, W_)
    for a, b in (((-X - .1, 0, Z), (X + .1, 0, Z + .12)), ((-X - .1, 0, -Z - .12), (X + .1, 0, -Z)), ((X, 0, -Z), (X + .12, 0, Z)), ((-X - .12, 0, -Z), (-X, 0, Z))):  # ledges
        if k: LEDGES.append((k, a, b))
# parapet round the roof, with gaps to shoot through
def parapet(L, frame, gaps, end):
    n = round(2 * L / .5); top = [(u, 1.0 - (.72 if any(a < u < b for a, b in gaps) else 0) - U(0, .07)) for u in np.linspace(end, -L, n)]
    for p in (VIS[5], COL): plate(p, [(-L, -.3), (end, -.3)] + top, [], lambda u, v, w: frame(u, v + 5 * H, w), T, (OUTER, INNER, RAW))
parapet(X, S_, [(-12, -10.6), (-6, -4.4), (-.5, 1.2), (4.5, 6)], 8.2); parapet(X, N_, [(-7, -5.4), (0, 1.6), (6, 7.6), (11, 12.5)], X); parapet(Z - T, E_, [(-4, -2.4)], 1.2); parapet(Z - T, W_, [(0, 1.5), (5, 6.4)], Z - T)
# ---- slabs
def corner(k, x0, z0):  # the bite out of the south-east corner
    q = [(X - .15, z0)]; n = 9
    for i in range(1, n): a = i / n * math.pi / 2; r = 1 + U(-.13, .10); q.append((X - .15 - (X - .15 - x0) * math.sin(a) * r, Z - .15 - (Z - .15 - z0) * math.cos(a) * r))
    return q + [(x0, Z - .15)]
BITE = {5: (9.0, 2.6), 4: (11.4, 4.9)}
def well_hole(w):  # open above the stairs, except the corner where they arrive
    cx, cz, s = WELL[w]; q = [(cx + s * W, cz - W + .0), (cx - s * W, cz - W), (cx - s * W, cz + W), (cx + s * (W - 1.5), cz + W), (cx + s * (W - 1.5), cz + W - 1.5), (cx + s * W, cz + W - 1.5)]; return q
EPS = .003
for k in range(6):
    o = X - .15, Z - .15; ring = [(-o[0], -o[1]), (o[0], -o[1])] + (corner(k, *BITE[k]) if k in BITE else [(o[0], o[1])]) + [(-o[0], o[1])]; holes = []
    if k: h = well_hole(STAIR[k - 1]); c = WELL[STAIR[k - 1]]; holes.append([(c[0] + (x - c[0]) * .985, c[1] + (z - c[1]) * .985) for x, z in h])
    if k == 3: holes.append(jag(-3.2, 3.6, -.6, 6.2, .3, .4)); SOLID[3].append([-3.3, 3.5, -.5, 6.3])
    for p in (VIS[k], COL): plate(p, ring, holes, lambda u, v, w: (u, k * H - w, v), T if k else .7, (STEP if k < 5 else RAW, RAW, RAW))
    if k in BITE:
        bars(VIS[k], corner(k, *BITE[k])[1:-1], lambda u, v, w: (u, k * H - w, v), 8); SOLID[k].append([BITE[k][0] - .5, BITE[k][1] - .5, X, Z])
    if k == 3: bars(VIS[k], holes[-1], lambda u, v, w: (u, k * H - w, v), 10)
# ---- stairs: four short flights round an open middle, on solid masonry
D = 1.5
def ring(w, i, a, b):  # rectangle of flight i (after corner i) between shares a..b of its length
    cx, cz, s = WELL[w]; L = 2 * W - 2 * D; q = L / 2
    r = [((q, q - b * L), (W, q - a * L)), ((q - b * L, -W), (q - a * L, -q)), ((-W, -q + a * L), (-q, -q + b * L)), ((-q + a * L, q), (-q + b * L, W))][i]
    x = sorted((cx + s * r[0][0], cx + s * r[1][0])); return x[0], cz + r[0][1], x[1], cz + r[1][1]
def corner_box(w, i):
    cx, cz, s = WELL[w]; q = W - D / 2; a, b = [(q, q), (q, -q), (-q, -q), (-q, q)][i]; return cx + s * a - D / 2, cz + b - D / 2, cx + s * a + D / 2, cz + b + D / 2
for k, w in enumerate(STAIR):
    y0 = k * H; rise = H / 4; n = 5
    for i in range(4):
        if i: a = corner_box(w, i); both(k, (a[0], y0 - .05, a[1]), (a[2], y0 + i * rise, a[3]), STEP)
        for j in range(n):
            r = ring(w, i, j / n, (j + 1) / n); wear = U(-.012, .004); box(VIS[k], (r[0], y0 - .05, r[1]), (r[2], y0 + i * rise + (j + 1) * rise / n + wear - (.0 if j < n - 1 else .006), r[3]), STEP)
        r = ring(w, i, 0, 1); hi = [(0, 0), (1, 0), (1, 1), (0, 1)]; lo_side = [("z", 1), ("x", WELL[w][2]), ("z", 0), ("x", -WELL[w][2])][i]; pts = []
        for X_, Z_ in ((r[0], r[1]), (r[2], r[1]), (r[2], r[3]), (r[0], r[3])):
            if lo_side[0] == "z": t = (r[3] - Z_) / (r[3] - r[1]); t = t if lo_side[1] == 1 else 1 - t
            else: t = (X_ - r[0]) / (r[2] - r[0]); t = 1 - t if lo_side[1] > 0 else t
            pts += [(X_, y0 - .05, Z_), (X_, y0 + (i + t) * rise + .02, Z_)]
        solid(COL, pts, [(0, 2, 4, 6), (1, 3, 5, 7), (0, 1, 3, 2), (2, 3, 5, 4), (4, 5, 7, 6), (6, 7, 1, 0)], [RAW] * 6)
    # handrail round the open middle; the player cannot climb over it
    cx, cz, s = WELL[w]; q = W - D; line = [(q, q, 0), (q, -q, 1), (-q, -q, 2), (-q, q, 3), (q, q, 4)]
    for (a, b, h0), (c, d, h1) in zip(line, line[1:]):
        top = lambda t, y: (cx + s * (a + (c - a) * t), y0 + (h0 + (h1 - h0) * t) * rise + y, cz + b + (d - b) * t)
        if rng.random() < .85: rod(VIS[k], [top(0, .95), top(1, .95)], .024, REBAR, 5)
        for t in np.linspace(.06, .94, 5):
            if rng.random() < .8: rod(VIS[k], [top(t, 0), top(t + U(-.02, .02), .95)], .012, REBAR, 4)
        p = [top(0, -1.5), top(1, -1.5), top(1, 1.7), top(0, 1.7)]; n_ = Vector((d - b, 0, -(c - a))).normalized() * .04; solid(RAIL, p + [tuple(Vector(e) + n_) for e in p], [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], [RAW] * 6)
    c = corner_box(w, 0); y = (k + 1) * H; rod(VIS[k + 1], [(c[0], y + .95, c[1]), (c[2], y + .95, c[1])], .024, REBAR); [rod(VIS[k + 1], [(x, y, c[1]), (x, y + .95, c[1])], .014, REBAR, 4) for x in np.linspace(c[0], c[2], 5)]
    box(RAIL, (c[0], y, c[1] - .05), (c[2], y + 1.7, c[1]), RAW)
# ---- walls round the stairwells, door at the corner
def inner(k, a, b, holes=(), hi=H - T, thick=.18, top=None, col=True):
    """Upright wall from a to b (x, z) on storey k."""
    A, C = Vector(a), Vector(b); L = (C - A).length; d = (C - A) / L; n = Vector((-d.y, d.x)); f = lambda u, v, w: (A.x + d.x * u + n.x * (w - thick / 2), k * H + v, A.y + d.y * u + n.y * (w - thick / 2))
    base = [(0, 0)]; hs = []
    for h in holes:
        if len(h) == 3: x0, x1, y1 = h; base += [(x0, 0), (x0 + U(0, .05), y1), (x1 - U(0, .05), y1), (x1, 0)]
        else: hs.append(h)
    base += [(L, 0)] + ([(L, hi), (0, hi)] if top is None else [(u, top(u) - U(0, .25)) for u in np.arange(L, -.01, -.35)])
    for p in ([VIS[k], COL] if col else [VIS[k]]): plate(p, base, hs, f, thick, (INNER, INNER, RAW))
    for h in hs: bars(VIS[k], h, f, 4)
for k in range(6):
    for w, (cx, cz, s) in enumerate(WELL):
        if not ((k < 5 and STAIR[k] == w) or (k and STAIR[k - 1] == w)): continue
        hi = H - T if k < 5 else 2.3; low = None if k < 5 else (lambda u: 1.5 + .8 * noise.noise((u * .8, 3, w)) + .4)
        x = cx + s * (W + .09); inner(k, (x, cz - W), (x, cz + W), [jag(1.2, 1.1, 2.9, 2.5, .2)] if k in (1, 2, 4) else [], hi, top=low)
        z = cz + W + .09; a, b = cx - s * W, cx + s * (W - 1.5); inner(k, (min(a, b), z), (max(a, b), z), [jag(1.1, 1.2, 3.1, 2.6, .2)] if k in (0, 3) else [], hi, top=low)
        SOLID[k] += [[x - .09, cz - W, x + .09, cz + W], [min(a, b), z - .09, max(a, b), z + .09]]
        c = corner_box(w, 0); q = [cx - W, cz - W, cx + W, cz + W]  # all of the well except its door corner
        SOLID[k] += [[q[0], q[1], q[2], c[1]], [q[0], c[1], c[0], q[3]] if s > 0 else [c[2], c[1], q[2], q[3]]]
        if k < 5: box(VIS[k], (min(b, x), k * H + 2.35, z - .09), (max(b, x), k * H + hi, z + .09), INNER); box(COL, (min(b, x), k * H + 2.35, z - .09), (max(b, x), k * H + hi, z + .09), INNER)
# ---- the wall across each storey, with the doorway the barrier fills; other walls; columns; furniture
for k in range(5):
    x, d = PART[k], DOOR[k]; u = d + Z - T
    inner(k, (x, -Z + T), (x, Z - T), [(u - 1., u + 1., 2.4)] + [jag(a, 1.9, a + 1.3, 2.9, .2, .35) for a in ((u + 2.2,) if u < 8 else (u - 4.2,))], thick=.22)
    SOLID[k] += [[x - .11, -Z, x + .11, d - 1.], [x - .11, d + 1., x + .11, Z]]
    for cx in (-5.2, 5.2):
        for cz in (-1.2, 3.6): both(k, (cx - .22, k * H, cz - .22), (cx + .22, k * H + H - T + .01, cz + .22), RAW); SOLID[k].append([cx - .22, cz - .22, cx + .22, cz + .22])
    for z in (-1.2, 3.6): box(VIS[k], (-X + T, (k + 1) * H - T - .32, z - .16), (X - T if k < 4 or z < 0 else 8.4, (k + 1) * H - T + .01, z + .16), RAW)
WALLS = {0: [((-14.7, 2.2), (-7.4, 2.2))], 1: [((-8.6, 2.2), (-3.4, 2.2)), ((7.2, 1.0), (7.2, 7.7))], 2: [((-7.6, 1.), (-7.6, 7.7)), ((4.2, -7.7), (4.2, -3.4))], 3: [((6.8, 2.4), (14.7, 2.4)), ((-7.8, 2.), (-7.8, 5.2))], 4: [((2.6, -7.7), (2.6, -3.2)), ((-9.8, 3.2), (-5.4, 3.2))]}
for k, ws in WALLS.items():
    for a, b in ws:
        L = math.dist(a, b); s_ = U(0, 9); inner(k, a, b, [], top=lambda u: max(.5, min(3.2, 1.1 + 2.4 * abs(noise.noise((u * .45, s_, 0))) + (1.2 if u < L * .4 else 0)))); SOLID[k].append([min(a[0], b[0]) - .1, min(a[1], b[1]) - .1, max(a[0], b[0]) + .1, max(a[1], b[1]) + .1])
def desk(k, x, z, r):
    y = k * H; m = Matrix.Translation((x, y, z)) @ Matrix.Rotation(r, 4, "Y")
    for a, b in (((-.75, .70, -.38), (.75, .75, .38)), ((-.72, 0, -.35), (-.66, .70, .35)), ((.30, 0, -.35), (.72, .70, .35))):
        pts = [tuple(m @ Vector((i, j, l))) for i in (a[0], b[0]) for j in (a[1], b[1]) for l in (a[2], b[2])]
        for p in (VIS[k], COL): solid(p, pts, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)], [WOOD] * 6)
    c, s = abs(math.cos(r)), abs(math.sin(r)); SOLID[k].append([x - .75 * c - .38 * s, z - .75 * s - .38 * c, x + .75 * c + .38 * s, z + .75 * s + .38 * c])
def cabinet(k, x, z, r, lying=False):
    y = k * H; a = (.26, .95, .31) if not lying else (.95, .26, .31); both(k, (x - a[0], y, z - a[2]), (x + a[0], y + 2 * a[1], z + a[2]), REBAR, turn=None if not r else (0, r, 0)); q = max(a[0], a[2]) if r else 0; SOLID[k].append([x - max(a[0], q), z - max(a[2], q), x + max(a[0], q), z + max(a[2], q)])
def heap(k, x, z, r, n=26):
    for i in range(n): a, q = U(0, 6.3), r * U(0, 1) ** .7; s = U(.10, .34) * (1.25 - q / r * .7); chunk(VIS[k], (x + q * math.cos(a), k * H + s * .3 + (1 - q / r) * .35, z + q * math.sin(a)), s, RAW if rng.random() < .75 else OUTER)
    SOLID[k].append([x - r * .5, z - r * .5, x + r * .5, z + r * .5]); chunk(COL, (x, k * H, z), r * .62)
for q in [(0, -4, 6.6, .1), (0, 8.4, 6.6, -.1), (1, -5.6, 6.9, 0), (1, 10.6, 3.4, 1.4), (2, 7.8, 5.8, .3), (2, -12.6, 5.6, 1.5), (3, 10.6, 6.2, .2), (3, -11.6, 1.6, .1), (4, -12.4, 6.4, 0), (4, 5.8, 2.0, 1.2)]: desk(*q)
for q in [(0, -14.2, 4, 0), (0, 13.2, -7.2, 0), (1, 14.2, 6.6, 0), (2, -4.4, -7.2, 0), (2, 1.6, 7.2, 0, True), (3, 3.4, 7.2, 0), (3, 1., -7.2, 0, True), (4, -5.6, -7.2, 0)]: cabinet(*q)
for q in [(0, -6.2, 7., 1.1), (0, 3., -1.6, .9), (1, 5.0, -6.8, 1.1), (1, -13.6, 6.6, 1.2), (2, -.2, -6.6, 1.2), (2, 11.8, 6.6, 1.2), (3, -13.4, 6.8, 1.1), (4, 8.2, 1.4, 1.2), (4, -7.2, -1.2, .9), (5, 3.5, -5.8, 1.1), (5, -4.6, 5.8, 1.)]: heap(*q)
for k in range(6):  # crumbs everywhere, paper-thin planks, wires
    for i in range(130):
        x, z = U(-14.3, 14.3), U(-7.4, 7.4)
        if any(a - .1 < x < c + .1 and b - .1 < z < d + .1 for a, b, c, d in SOLID[k]): continue
        s = U(.02, .10); chunk(VIS[k], (x, k * H + s * .3, z), s, RAW if rng.random() < .8 else WOOD)
    if k < 5:
        for i in range(5): x, z = U(-7, 7), U(-7, 7); y = (k + 1) * H - T; rod(VIS[k], [(x, y, z), (x + U(-.1, .1), y - U(.2, .5), z + U(-.1, .1)), (x + U(-.25, .25), y - U(.6, 1.2), z + U(-.2, .2))], .008, DARK, 4)
for i in range(150):  # fallen masonry outside, most of it below the broken corner
    a = U(0, 6.28); q = U(0, 1); near = rng.random() < .6; x, z = (X - 1 + 4.2 * q * math.cos(a), Z + .6 + 3.2 * q * abs(math.sin(a))) if near else ((U(-X, X), (Z + U(.1, 1.6)) * (1 if rng.random() < .5 else -1)))
    if abs(x) < X + .1 and abs(z) < Z + .1: continue
    s = U(.05, .42) if near else U(.03, .16); chunk(VIS[0], (x, s * .15 - .1, z), s, RAW if rng.random() < .6 else OUTER)
# water tank and a mast on the roof
y = 5 * H; both(5, (-1.2, y + .5, -5.4), (.9, y + 2.0, -3.6), REBAR); [box(VIS[5], (x - .05, y, z - .05), (x + .05, y + .5, z + .05), REBAR) for x in (-1.1, .8) for z in (-5.3, -3.7)]; SOLID[5].append([-1.2, -5.4, .9, -3.6])
rod(VIS[5], [(-13.8, y, 6.8), (-13.75, y + 3, 6.8), (-13.3, y + 5.6, 6.9)], .035, REBAR, 6); both(5, (2.2, y, .4), (3.5, y + .9, 1.5), REBAR); SOLID[5].append([2.2, .4, 3.5, 1.5])
# ---- what makes it look lived in and shot at; only for the eye, nothing to walk into. Own dice, so the floor plan above never changes
rng = np.random.default_rng(77)
def fbox(k, f, a, b, kind, turn=None):
    p, q = f(*a), f(*b); box(VIS[k], [min(p[i], q[i]) for i in range(3)], [max(p[i], q[i]) for i in range(3)], kind, turn)
def shard(k, f, pts, w, kind=GLASS):
    n = len(pts); solid(VIS[k], [f(u, v, w) for u, v in pts] + [f(u, v, w + .005) for u, v in pts], [tuple(range(n)), tuple(range(n, 2 * n))] + [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)], [kind] * (n + 2))
for k, a, b in LEDGES:  # the ledges came down in pieces
    i = 0 if b[0] - a[0] > 1 else 2; at_ = a[i]
    while at_ < b[i] - .05:
        to = min(b[i], at_ + U(.8, 2.6)); lo, hi = list(a), list(b); lo[i], hi[i] = at_, to; lo[1], hi[1] = k * H - .34 + U(0, .02), k * H - .06 - U(0, .015)
        out = 2 - i; far = abs(b[out]) > abs(a[out]); cut_ = U(0, .025) if rng.random() < .8 else U(.05, .09)
        if far: hi[out] -= cut_ * (1 if hi[out] > 0 else -1)
        else: lo[out] -= cut_ * (1 if lo[out] > 0 else -1)
        if rng.random() < .10 and to - at_ < 2: c = [(lo[j] + hi[j]) / 2 for j in range(3)]; p0, p1 = list(c), list(c); p0[i], p1[i] = lo[i] - .1, hi[i] + .1; rod(VIS[k], [p0, [c[0], c[1] - .05, c[2]], p1], .009, REBAR, 4)
        else: box(VIS[k], lo, hi, RAW)
        at_ = to
for k, h, f in TORN:  # half bricks sticking out of every torn edge
    n = len(h); cu = sum(q[0] for q in h) / n; cv = sum(q[1] for q in h) / n
    for i in range(n):
        (u0, v0), (u1, v1) = h[i], h[(i + 1) % n]; L = math.hypot(u1 - u0, v1 - v0)
        if L > .9 or L < .02: continue
        for j in range(max(1, round(L / .15))):
            t = (j + U(0, 1)) / max(1, round(L / .15)); u, v = u0 + (u1 - u0) * t, round((v0 + (v1 - v0) * t) / .075) * .075; w = [.02, .15][int(rng.integers(2))]; l = U(.05, .12)
            if rng.random() < .72: fbox(k, f, (u - l, v - .032, w), (u + l, v + .032, w + .11), BRICK, None if rng.random() < .8 else (U(-.12, .12), U(-.2, .2), U(-.12, .12)))
for q, (k, h, f) in enumerate(WINDOWS):
    (a, b), (c, d) = h[0], h[2]; tall = d - b > 1; m = (a + c) / 2; bar = lambda u0, v0, u1, v1, w=.13: fbox(k, f, (u0, v0, w), (u1, v1, w + .05), PAINTED if q % 3 else WOOD)
    fbox(k, f, (a - .16, d + .03, -.15), (c + .16, d + .13, .02), RAW)  # a hood against the sun
    for e in ((a, b, a + .05, d), (c - .05, b, c, d), (a, b, c, b + .05), (a, d - .05, c, d)):
        if rng.random() < .85: bar(*e)
    if not tall:
        for u in np.linspace(a, c, 7)[1:-1]: rod(VIS[k], [f(u, b, .09), f(u + U(-.02, .02), d, .09)], .009, REBAR, 4)
        continue
    if rng.random() < .75: bar(m - .025, b, m + .025, d if rng.random() < .8 else U(b + .5, d))
    if rng.random() < .55: bar(a, b + 1.08, c if rng.random() < .7 else m, b + 1.12)
    for x0, x1 in ((a + .05, m - .025), (m + .025, c - .05)):  # what is left of the panes
        for cx, cy, sx, sy in ((x0, b + .05, 1, 1), (x1, b + .05, -1, 1), (x0, d - .05, 1, -1), (x1, d - .05, -1, -1)):
            if rng.random() < .42: l, g = U(.12, .6), U(.12, .7); shard(k, f, [(cx, cy), (cx + sx * l, cy), (cx + sx * l * U(.2, .5), cy + sy * g * U(.3, .6)), (cx, cy + sy * g)], .15)
    x = rng.random()
    if x < .16 and k:  # a shutter hanging open
        s = 1 if rng.random() < .5 else -1; e = c + .02 if s > 0 else a - .02; tilt = U(-.16, .05) * s
        for i in range(8): y0 = b + .04 + i * .19; o = tilt * (y0 - d); fbox(k, f, (e + o, y0, -.05), (e + s * .70 + o, y0 + .165, -.025), WOOD)
        for u in (.08, .60): shard(k, f, [(e + s * u + tilt * (b - d), b), (e + s * (u + .05) + tilt * (b - d), b), (e + s * (u + .05), d), (e + s * u, d)], -.062, WOOD)
    elif x < .34 and k:  # an air conditioner under the window
        u = m + U(-.3, .3); y0 = b - .72; fbox(k, f, (u - .42, y0, -.42), (u + .42, y0 + .55, -.07), PAINTED); [fbox(k, f, (u - .36, y0 + .07 + i * .06, -.432), (u + .12, y0 + .09 + i * .06, -.42), DARK) for i in range(7)]
        for s in (-1, 1): rod(VIS[k], [f(u + s * .36, y0 - .28, 0), f(u + s * .36, y0 - .01, -.40), f(u + s * .36, y0 - .01, 0)], .014, REBAR, 4)
        rod(VIS[k], [f(u + .38, y0 + .1, -.1), f(u + .47, y0 - .3, -.03), f(u + .45, y0 - 1.1, -.02), f(u + .48, y0 - 1.6, -.03)], .012, DARK, 5)
# drain pipes, some broken off; cables along the walls and hanging from the roof
def drain(f, u, lo, hi):
    for k in range(5):
        y0, y1 = max(lo, k * H), min(hi, (k + 1) * H)
        if y1 - y0 < .2: continue
        rod(VIS[k], [f(u, y0, -.20), f(u + U(-.015, .015), (y0 + y1) / 2, -.20), f(u, y1, -.20)], .055, PAINTED, 8)
        for y in (y0 + .3, (y0 + y1) / 2): rod(VIS[k], [f(u, y, -.20), f(u, y + .07, -.20)], .07, PAINTED, 8); fbox(k, f, (u - .02, y + .02, -.2), (u + .02, y + .05, .02), REBAR)
drain(S_, -14.55, .3, 17.4); drain(S_, 3.05, 7.6, 14.2); drain(N_, 14.55, .3, 17.4); drain(N_, -2.95, .3, 9.1); drain(E_, -7.4, .3, 17.2); drain(W_, 7.4, 4.1, 17.2)
for f, L, n in ((S_, 14, 6), (N_, 14, 6), (E_, 7, 3), (W_, 7, 3)):
    for i in range(n):
        k = int(rng.integers(1, 5)); a = U(-L, L * .4); b = a + U(2.5, 7); b = min(b, L); y = k * H - .42; rod(VIS[k - 1], [f(u, y - 1.1 * U(.7, 1) * (1 - ((u - (a + b) / 2) / ((b - a) / 2))**2) * .35, -.05) for u in np.linspace(a, b, 9)], .010, DARK, 4)
        u = U(-L, L * .5); y = U(9, 17); rod(VIS[int(y // H)], [f(u, y, -.03), f(u + U(-.1, .1), y - U(.8, 1.5), -.07), f(u + U(-.2, .2), y - U(2, 3), -.05)], .010, DARK, 4)
# ---- to meshes
def finish(name, p, cut=0., info=True):
    bm = p.bm; bmesh.ops.triangulate(bm, faces=bm.faces)
    if cut:
        lo = [min(v.co[i] for v in bm.verts) for i in range(3)]; hi = [max(v.co[i] for v in bm.verts) for i in range(3)]
        big = lambda: [f for f in bm.faces if f.calc_area() > .25]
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
def bake(objs, hide=()):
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
        kind = np.empty(len(me.polygons), np.int32); me.attributes["kind"].data.foreach_get("value", kind); vi = np.empty(len(me.loops), np.int32); me.loops.foreach_get("vertex_index", vi); k = np.repeat(kind, 3)
        lay = me.uv_layers.new(name="Info"); lay.data.foreach_set("uv", np.c_[(k + .05) / 8, 1 - a[vi]].astype(np.float32).ravel()); me.attributes.remove(me.attributes["kind"]); print("PART", o.name, "triangles", len(me.polygons), "light %.2f" % a.mean())
def save(objs, file):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs: o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=f"{OUT}/{file}.glb", export_format="GLB", use_selection=True, export_materials="NONE"); print("SAVED", file, os.path.getsize(f"{OUT}/{file}.glb") // 1024, "KB")
storeys = [finish(f"Storey{k}", VIS[k], 1.0) for k in range(6)]; col = finish("Walls", COL, info=False); rail = finish("Rails", RAIL, info=False); print("COLLISION", len(col.data.polygons))
g = Part(); solid(g, [(-60, -.06, -60), (60, -.06, -60), (60, -.06, 60), (-60, -.06, 60)], [(0, 1, 2, 3)], [0]); ground = finish("G", g, info=False)
bake(storeys, [col, rail]); save(storeys + [col, rail], "building")
for o in storeys + [col, rail]: o.hide_render = True
# ---- the barrier: a doorway blocked with planks, furniture and rubble
b = Part(); rng = np.random.default_rng(9)
for i in range(7): y = .25 + i * .34; box(b, (-.05 + U(-.08, .08), y - .10, -1.12), (.0 + .05 * (i % 2), y + .09, 1.12), WOOD, (U(-.22, .22), U(-.03, .03), 0))
for z in (-.55, .5): box(b, (.09, 0, z - .07), (.15, 2.3, z + .07), WOOD, (U(-.16, .16), 0, 0))
box(b, (-.62, 0, -.85), (-.16, 1.15, -.15), REBAR, (0, .2, .06)); box(b, (.16, .1, -.3), (.22, 1.75, .75), REBAR, (.1, 0, -.13)); box(b, (-.8, .5, .1), (-.15, .56, .95), WOOD, (.3, .1, .5))
for i in range(46): a = U(-1.05, 1.05); s = U(.09, .26); chunk(b, (U(-.75, .75), s * .4 + U(0, .4) * (1 - abs(a)), a), s, RAW)
o = finish("Barrier", b); bake([o]); save([o], "barrier"); o.hide_render = True
# ---- the auto turret, for the tank's shader: 0 paint, 1 steel, 6 black
P, S, K = 0, 1, 6; f = Part(); h = Part()
for a in (math.pi / 2, math.pi / 2 + 2.2, math.pi / 2 - 2.2):
    c, s = math.cos(a), math.sin(a); rod(f, [(c * .06, .62, s * .06), (c * .30, .34, s * .30), (c * .56, .03, s * .56)], .028, P, 8); rod(f, [(c * .56 - s * .07, .015, s * .56 + c * .07), (c * .56 + s * .07, .015, s * .56 - c * .07)], .035, S, 6); rod(f, [(0, .26, 0), (c * .36, .27, s * .36)], .012, S, 6)
rod(f, [(0, .22, 0), (0, .70, 0)], .045, S, 12); rod(f, [(0, .66, 0), (0, .73, 0)], .10, P, 16)
# the head turns about (0, 0, 0) = the pivot, .86 above the ground; the barrel points to -z
box(h, (-.075, -.07, -.16), (.075, .09, .42), P); box(h, (-.055, .09, -.10), (.055, .125, .28), S); [box(h, (s * .10 - .012, -.14, -.08), (s * .10 + .012, .07, .10), P) for s in (-1, 1)]; rod(h, [(-.12, 0, 0), (.12, 0, 0)], .028, S, 10)
rod(h, [(0, .02, -.16), (0, .02, -.80)], .036, S, 14); rod(h, [(0, .02, -.80), (0, .02, -1.0)], .019, S, 10); rod(h, [(0, .02, -.98), (0, .02, -1.07)], .030, K, 10)
for z in np.arange(-.22, -.78, -.075): rod(h, [(0, .02, z), (0, .02, z - .022)], .043, S, 14)
box(h, (.085, -.20, -.02), (.27, .06, .30), P); box(h, (.10, .06, 0), (.255, .075, .28), S); [box(h, (.06 + i * .006, .02 + i * .007, .06), (.10 + i * .006, .05 + i * .007, .13), 3) for i in range(4)]
box(h, (-.20, .0, -.14), (-.085, .11, .10), P); rod(h, [(-.143, .055, -.14), (-.143, .055, -.17)], .036, K, 14); rod(h, [(-.143, .13, .02), (-.143, .20, .02)], .006, K, 6); rod(h, [(0, -.01, .42), (.02, -.16, .40), (0, -.24, .1), (0, -.13, 0)], .010, K, 6)
for s in (-1, 1): box(h, (min(s * .09, s * .30), -.17, -.20), (max(s * .09, s * .30), .24, -.185), P, (0, s * -.22, 0))
f, h = finish("Base", f), finish("Head", h); h.location = B(0, .86, 0); g2 = ground; g2.location.z = .06; bake([f, h]); save([f, h], "turret")
json.dump({"at": AT, "yaw": YAW, "tank": [21.5, 1.0, 2.84], "half": [X, Z], "storey": H, "wall": T, "wells": [list(w) for w in WELL], "well_half": W, "flight": D, "stairs": STAIR, "partition": PART, "doorway": DOOR, "solid": [[[round(float(v), 2) for v in r] for r in s] for s in SOLID],
    "bite": {str(k): list(v) for k, v in BITE.items()}, "ways_in": [[1.5, 9.6, 1.5, 6.9], [7.5, 9.6, 7.5, 6.9], [16.6, 3.1, 13.6, 3.1], [7.5, -9.6, 7.5, -6.8]], "openings": [[.45, 7.4, 2.55, 8.4], [6.15, 7.4, 8.85, 8.4], [14.4, 1.75, 15.4, 4.42], [6.45, -8.4, 8.55, -7.4]],
    "turret_box": [11.6, -5.2, 0.0, 0], "gun_box": [5.6, -2.2, 0.0, 5]}, open(f"{ROOT}/world/building/layout.json", "w"))
print("BUILDING done")
