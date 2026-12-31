"""Builds the old brick works (user, 30 Dec 2026: brick, a more interesting shape, a water tower and a parking lot next door): three storeys, each smaller than
the one below, so every roof is a terrace; the engine hall with its sawtooth roof, chimney, water tower, parking lot; its barrier and the auto turret, and writes the floor plan the zombies walk by.
Run: Blender -b --factory-startup -P tools/make_building.py   then: tools/run.sh 100 --headless --import
Everything below is in game axes: x east, y up, z south, metres from the middle of the building at floor level.
Second UV: x = material number / 8, y = baked light. Shader: world/shaders/building.gdshader (KIND) and tank.gdshader for the turret."""
import bpy, bmesh, math, os, sys, json, numpy as np
from mathutils import Vector, Matrix, Euler, noise
from mathutils.geometry import tessellate_polygon
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); OUT = f"{ROOT}/assets/models/building"
sys.path.append(f"{ROOT}/tools"); import masonry
OUTER, INNER, STEP, RAW, REBAR, WOOD, DARK, GLASS, PAINTED, BRICK, ASPHALT, BLUE, WHITE = range(13)
KINDS = "OUTER INNER STEP RAW REBAR WOOD DARK GLASS PAINTED BRICK ASPHALT BLUE WHITE".split()
X, Z, H, T, W = 15., 8., 3.6, .3, 3.0     # half length, half depth, storey height, slab and wall thickness, half size of a stairwell
AT = [85.3, -134.1]; YAW = -1.0015          # where it stands on the map, and how far it is turned: its front looks at the highway
rng = np.random.default_rng(5); U = lambda a, b: float(rng.uniform(a, b))
WELL = [(0., -4.7, 1)]                      # the one stairwell, in the middle: middle x, middle z, which side its door corner is on
STAIR = [0, 0, 0]                           # the stairs from storey k up: one staircase from the entrance to the observation deck
N = 3                                       # storeys; level 3 is the deck on top
STOREY = [(15., 8.), (15., 3.9), (15., .8)] # half length, and how far south each reaches. Back and ends are sheer walls; only the front steps back, like a stair (user, 28 Dec 2026)
FLOOR = [STOREY[0]] + STOREY                # what each level's slab covers: the roof of the storey below it
PX = {}                                     # storey -> bmesh
SOLID = [[] for _ in range(N + 1)]              # what blocks a walker on each level: x0, z0, x1, z1
B = lambda x, y, z: Vector((x, -z, y))
class Part:
    def __init__(s): s.bm = bmesh.new(); s.k = s.bm.faces.layers.int.new("kind")
VIS = [Part() for _ in range(N + 1)]; COL = Part(); RAIL = Part(); UNUSED = Part()  # old window posts: still drawn, so the dice fall as before and the floor plan stays
HALL = [-27., -8., -15., 4.]                 # the engine hall: x0, z0, x1, z1
HAL = Part(); YARD = Part(); FINE = Part()  # the hall; what stands outside; small things without shadows
_hair = np.random.default_rng(3)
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
    if p not in (COL, RAIL): e = float(_hair.uniform(.001, .005)); a, b = [min(a[i], b[i]) - e for i in range(3)], [max(a[i], b[i]) + e for i in range(3)]  # pieces that touch never end in one plane: that flickers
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
def arched(h):
    """A tall window's outline with a flat arch on top."""
    if len(h) != 4 or h[2][1] - h[0][1] < 1: return h
    (a, b), (c, d) = h[0], h[2]; m, w = (a + c) / 2, (c - a) / 2; return [(a, b), (c, b)] + [(m + w * math.cos(t), d + .27 * math.sin(t)) for t in np.linspace(0, math.pi, 11)]
# ---- outer walls: one letter per bay. w window, x blown out, X blown out down to the floor, s solid, h high slit, d door
SOUTH = ["hhhhs" "dwXws", "wxsdwwxXws", "wswdwxsXww"]   # west to east. d and X lead out onto the terraces
NORTH = ["shhhh" "swdww", "swxwwswwxw", "wwsxwwxsww"]
EAST = ["wwwXs", "wxsw", "wsx"]; WEST = ["shdhs", "xwsw", "xsw"]  # north to south
OPEN = [[] for _ in range(N)]               # holes in the outer walls one can walk through, per storey
def facade(k, plan, L, frame, cut=None):
    n = len(plan); bay = 2 * L / n; holes = []; ragged = []
    for i, c in enumerate(plan):
        m = -L + (i + .5) * bay
        if cut and cut(m + bay * .5) < H - .05: continue
        if c == "w": h = [(m - .78, .95), (m + .78, .95), (m + .78, 2.45), (m - .78, 2.45)] if rng.random() < .55 else jag(m - .92, .85, m + .92, 2.7, .13, .4)
        elif c == "h": h = [(m - .7, 2.25), (m + .7, 2.25), (m + .7, 2.85), (m - .7, 2.85)]
        elif c == "x": h = jag(m - bay * .46, .32, m + bay * .46, 3.05, .24); ragged.append(h)
        elif c in "Xd": w = 1.35 if c == "X" else 1.05; h = None
        else: continue
        if h: holes.append(h)
        else: ragged.append((m - w, m + w, c))
    top = [(L, H - .006), (-L, H - .006)] if not cut else [(u, min(H, cut(u)) - (U(0, .3) if cut(u) < H else 0)) for u in np.arange(L, -L - .01, -.4)]
    # openings that reach the floor are notches in the bottom edge
    base = [(-L, 0)]
    for r in sorted([q for q in ragged if isinstance(q, tuple)]):
        a, b, c = r; hi = 2.95 if c == "X" else 2.45; side = lambda x, s, up: [(x + s * (U(0, .22) if c == "X" else U(0, .05)), y) for y in (np.linspace(0, hi, 8) if up else np.linspace(hi, 0, 8))]
        base += side(a, 1, True) + [(x, hi + (U(-.25, .1) if c == "X" else 0)) for x in np.linspace(a, b, 8)[1:-1]] + side(b, -1, False)
    base += [(L, 0)]
    for q in ragged:
        if isinstance(q, tuple): a_, b_ = frame(q[0], 0, -.25), frame(q[1], 0, T + .25); OPEN[k].append([min(a_[0], b_[0]), min(a_[2], b_[2]), max(a_[0], b_[0]), max(a_[2], b_[2])])
    for p in (VIS[k], COL): plate(p, base + top, [arched(h) for h in holes], lambda u, v, w: frame(u, v + k * H, w), T, (OUTER, INNER, BRICK))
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
def frames(k):
    """The four outer walls of storey k: how to place them and half their length. South, north, east, west."""
    x, zs = STOREY[k]; m, L = (zs - Z) / 2, (zs + Z) / 2
    return ((lambda u, v, w: (u, v, zs - w)), x), ((lambda u, v, w: (u, v, -Z + w)), x), ((lambda u, v, w: (x - w, v, u + m)), L - T), ((lambda u, v, w: (-x + w, v, u + m)), L - T)
LEDGES = []
for k in range(N):
    for row, (f, L) in zip((SOUTH, NORTH, EAST, WEST), frames(k)): facade(k, row[k], L, f)
    x, zs = FLOOR[k]
    for a, b in (((-x - .1, 0, zs), (x + .1, 0, zs + .12)), ((-x - .1, 0, -Z - .12), (x + .1, 0, -Z)), ((x, 0, -Z), (x + .12, 0, zs)), ((-x - .12, 0, -Z), (-x, 0, zs))):
        if k: LEDGES.append((k, a, b))
# low walls round the terraces and the deck, with gaps to shoot through
def parapet(k, L, frame, gaps, kind=OUTER, start=None):
    L -= .005; lo = -L if start is None else start; n = max(3, round((L - lo) / .5)); top = [(u, 1.02 - (.60 if any(a < u < b for a, b in gaps) else 0) - U(0, .07)) for u in np.linspace(L, lo, n)]
    for p in (VIS[k], COL): plate(p, [(lo, -.3 if start is None else -.02), (L, -.3 if start is None else -.02)] + top, [], lambda u, v, w: frame(u, v + k * H, w + .005), T - .010, (OUTER, kind, RAW))
(s0, n0, e0, w0), (s1, n1, e1, w1), (s2, n2, e2, w2) = frames(0), frames(1), frames(2)
parapet(1, s0[1], s0[0], [(-12, -10.6), (-6, -4.4), (-.5, 1.2), (4.5, 6), (9.5, 11)]); parapet(2, s1[1], s1[0], [(-12.6, -11), (-9, -7.6), (-2.2, -.6), (3, 4.4), (10, 11.6)])
for k, (e_, w_), g in ((1, (e0, w0), (5.4, 6.8)), (2, (e1, w1), (1.6, 2.8))):  # the terraces' two ends, from the wall behind them to the front
    mid = (STOREY[k - 1][1] - Z) / 2; parapet(k, e_[1], e_[0], [(g[0] - mid, g[1] - mid)], start=STOREY[k][1] - mid); parapet(k, w_[1], w_[0], [(g[0] - mid, g[1] - mid)], start=STOREY[k][1] - mid)
parapet(3, s2[1], s2[0], [(-12.4, -11), (-6.2, -4.8), (-.8, .8), (4.2, 5.6), (10.6, 12)]); parapet(3, n2[1], n2[0], [(-11, -9.6), (-6, -4.6), (5, 6.4), (9.4, 10.8)]); parapet(3, e2[1], e2[0], [(-2, -.6), (1.8, 3)]); parapet(3, w2[1], w2[0], [(-.4, 1)])
# ---- slabs
def well_hole(w):  # open above the stairs, except the corner where they arrive
    cx, cz, s = WELL[w]; q = [(cx + s * W, cz - W + .0), (cx - s * W, cz - W), (cx - s * W, cz + W), (cx + s * (W - 1.5), cz + W), (cx + s * (W - 1.5), cz + W - 1.5), (cx + s * W, cz + W - 1.5)]; return q
EPS = .003
for k in range(N + 1):
    x, zs = FLOOR[k]; ring = [(-x + .15, -Z + .15), (x - .15, -Z + .15), (x - .15, zs - .15), (-x + .15, zs - .15)]; holes = []
    if k: h = well_hole(0); c = WELL[0]; holes.append([(c[0] + (x_ - c[0]) * .985, c[1] + (z_ - c[1]) * .985) for x_, z_ in h])
    for p in (VIS[k], COL): plate(p, ring, holes, lambda u, v, w: (u, k * H - w, v), T if k else .7, (STEP if k == 0 else RAW, RAW, RAW))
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
        if i: a = corner_box(w, i); both(k, (a[0], y0 - .05 if not k else y0 + i * rise - .28, a[1]), (a[2], y0 + i * rise, a[3]), STEP)
        for j in range(n):
            r = ring(w, i, j / n, (j + 1) / n); wear = U(-.012, .004); under = y0 - .05 if not k else y0 + i * rise + (j + 1) * rise / n - .36; box(VIS[k], (r[0], under, r[1]), (r[2], y0 + i * rise + (j + 1) * rise / n + wear - (.0 if j < n - 1 else .006), r[3]), STEP)
        r = ring(w, i, 0, 1); hi = [(0, 0), (1, 0), (1, 1), (0, 1)]; lo_side = [("z", 1), ("x", WELL[w][2]), ("z", 0), ("x", -WELL[w][2])][i]; pts = []
        for X_, Z_ in ((r[0], r[1]), (r[2], r[1]), (r[2], r[3]), (r[0], r[3])):
            if lo_side[0] == "z": t = (r[3] - Z_) / (r[3] - r[1]); t = t if lo_side[1] == 1 else 1 - t
            else: t = (X_ - r[0]) / (r[2] - r[0]); t = 1 - t if lo_side[1] > 0 else t
            pts += [(X_, y0 - .05 if not k else y0 + (i + t) * rise - .30, Z_), (X_, y0 + (i + t) * rise + .02, Z_)]
        solid(COL, pts, [(0, 2, 4, 6), (1, 3, 5, 7), (0, 1, 3, 2), (2, 3, 5, 4), (4, 5, 7, 6), (6, 7, 1, 0)], [RAW] * 6)
    # handrail round the open middle; the player cannot climb over it
    cx, cz, s = WELL[w]; q = W - D; line = [(q, q, 0), (q, -q, 1), (-q, -q, 2), (-q, q, 3), (q, q, 4)]
    for (a, b, h0), (c, d, h1) in zip(line, line[1:]):
        top = lambda t, y: (cx + s * (a + (c - a) * t), y0 + (h0 + (h1 - h0) * t) * rise + y, cz + b + (d - b) * t)
        if rng.random() < .85: rod(VIS[k], [top(0, .95), top(1, .95)], .024, REBAR, 5)
        for t in np.linspace(.06, .94, 5):
            if rng.random() < .8: rod(VIS[k], [top(t, 0), top(t + U(-.02, .02), .95)], .012, REBAR, 4)
        p = [top(0, -1.5), top(1, -1.5), top(1, 1.7), top(0, 1.7)]; n_ = Vector((d - b, 0, -(c - a))).normalized() * .04; solid(RAIL, p + [tuple(Vector(e) + n_) for e in p], [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], [RAW] * 6)
    if k < N - 1: continue  # further down the next stairs begin here, behind their barrier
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
def grille(k, a, b, y0, y1):
    """Bars in a big opening: you see the stairs through them, bullets pass, nobody climbs through."""
    A, C = Vector(a), Vector(b); L = (C - A).length; d = (C - A) / L; at_ = lambda u, v: (A.x + d.x * u, k * H + v, A.y + d.y * u)
    for u in np.arange(.14, L, .17):
        if rng.random() < .93: rod(VIS[k], [at_(u, y0 - .05), at_(u + U(-.03, .03), (y0 + y1) / 2), at_(u, y1 + .05)], .011, REBAR, 4)
    for v in (y0 + .35, y1 - .35): rod(VIS[k], [at_(-.05, v), at_(L + .05, v)], .016, REBAR, 4)
    n_ = Vector((-d.y, d.x)) * .03; p = [at_(0, y0 - .1), at_(L, y0 - .1), at_(L, y1 + .1), at_(0, y1 + .1)]
    solid(RAIL, p + [(q[0] + n_.x, q[1], q[2] + n_.y) for q in p], [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], [RAW] * 6)
cx, cz, s = WELL[0]
for k in range(N + 1):
    hi = H - T if k < N else 1.1; low = None if k < N else (lambda u: 1.12)
    x = cx + W + .09; inner(k, (x, cz - W), (x, cz + W), [], hi, top=low); x2 = cx - W - .09; inner(k, (x2, cz - W), (x2, cz + W), [], hi, top=low)
    z = cz + W + .09; a, b = cx - W - .18, cx + W - 1.5; inner(k, (a, z), (b, z), [[(.5, .75), (b - a - .3, .75), (b - a - .3, 2.85), (.5, 2.85)]] if k < N else [], hi, top=low)
    if k < N: grille(k, (a + .5, z), (b - .3, z), .75, 2.85)
    SOLID[k] += [[x - .09, cz - W, x + .09, cz + W], [x2 - .09, cz - W, x2 + .09, cz + W], [a, z - .09, b, z + .09]]
    c = corner_box(0, 0); q = [cx - W, cz - W, cx + W, cz + W]; SOLID[k] += [[q[0], q[1], q[2], c[1]], [q[0], c[1], c[0], q[3]]]  # all of the well except its door corner
    if k < N: box(VIS[k], (b, k * H + 2.5, z - .09), (x + .09, k * H + hi, z + .09), INNER); box(COL, (b, k * H + 2.5, z - .09), (x + .09, k * H + hi, z + .09), INNER)
# ---- columns, beams, broken inner walls, furniture
COLUMNS = [[(-5.2, -1.2), (5.2, -1.2), (-5.2, 3.6), (5.2, 3.6), (-10.4, 3.6), (10.4, -1.2)], [(-7.2, -1.2), (7.2, -1.2), (-11.6, 1.4), (11.6, 1.4)], [(-8.4, -2.4), (8.4, -2.4)]]
for k in range(N):
    x_, zs = STOREY[k]
    for cx, cz in COLUMNS[k]: both(k, (cx - .22, k * H, cz - .22), (cx + .22, k * H + H - T + .01, cz + .22), RAW); SOLID[k].append([cx - .22, cz - .22, cx + .22, cz + .22])
    for z in ((-1.2, 3.6) if k == 0 else (-1.2,)): box(VIS[k], (-x_ + T, (k + 1) * H - T - .32, z - .16), (x_ - T, (k + 1) * H - T + .01, z + .16), RAW)
WALLS = {0: [((-14.7, 2.2), (-7.4, 2.2)), ((9.2, -7.7), (9.2, -3.4))], 1: [((-14.7, .6), (-9.6, .6)), ((8.4, -7.7), (8.4, -4.2))], 2: [((-9.6, -7.7), (-9.6, -4.4)), ((10.2, -3.4), (14.7, -3.4))]}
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
for q in [(0, -4, 6.6, .1), (0, 11.6, 6.6, -.1), (1, -4.9, 3.1, 0), (1, 12.6, -5.4, 1.5), (2, 6.6, -6.6, .1), (2, -12.6, -6.4, .2)]: desk(*q)
for q in [(0, -14.2, 4, 0), (0, 13.2, -7.2, 0), (1, -14.3, 3.2, 0), (1, 14.3, 2.4, 0), (2, 14.3, -6.9, 0)]: cabinet(*q)
for q in [(0, -9.2, 6.6, 1.1), (0, -11.5, -5.8, 1.2), (1, -12.6, -6.4, 1.2), (1, 13.4, 6.4, 1.1), (1, -13.2, 6.4, 1.1), (2, 13.6, 2.6, .8), (2, -13.2, -1.2, 1.)]: heap(*q)
for k in range(N + 1):  # crumbs everywhere, paper-thin planks, wires
    for i in range(130):
        x, z = U(-FLOOR[k][0] + .5, FLOOR[k][0] - .5), U(-7.4, FLOOR[k][1] - .5)
        if any(a - .1 < x < c + .1 and b - .1 < z < d + .1 for a, b, c, d in SOLID[k]): continue
        s = U(.02, .10); chunk(VIS[k], (x, k * H + s * .3, z), s, RAW if rng.random() < .8 else WOOD)
    if k < N:
        for i in range(5): x, z = U(-7, 7), U(-1, STOREY[k][1] - .6); y = (k + 1) * H - T; rod(VIS[k], [(x, y, z), (x + U(-.1, .1), y - U(.2, .5), z + U(-.1, .1)), (x + U(-.25, .25), y - U(.6, 1.2), z + U(-.2, .2))], .008, DARK, 4)
for i in range(110):  # fallen masonry outside
    a = U(0, 6.28); q = U(0, 1); near = rng.random() < .4; x, z = (X - 1 + 4.2 * q * math.cos(a), Z + .6 + 3.2 * q * abs(math.sin(a))) if near else ((U(-X, X), (Z + U(.1, 1.6)) * (1 if rng.random() < .5 else -1)))
    if abs(x) < X + .1 and abs(z) < Z + .1: continue
    s = U(.05, .34) if near else U(.03, .16); chunk(VIS[0], (x, s * .15 - .1, z), s, RAW if rng.random() < .6 else OUTER)
# water tank and a mast on the deck, bricks and sandbag-like heaps on the terraces are above
y = N * H; both(N, (-13.4, y + .5, -7.2), (-11.4, y + 1.9, -5.4), REBAR); [box(VIS[N], (x - .05, y, z - .05), (x + .05, y + .5, z + .05), REBAR) for x in (-13.3, -11.5) for z in (-7.1, -5.5)]; SOLID[N].append([-13.4, -7.2, -11.4, -5.4])
rod(VIS[N], [(14.3, y, -7.4), (14.32, y + 3, -7.4), (14., y + 5.6, -7.3)], .035, REBAR, 6)
# ---- what makes it look lived in and shot at; only for the eye, nothing to walk into. Own dice, so the floor plan above never changes
rng = np.random.default_rng(77)
def fbox(k, f, a, b, kind, turn=None):
    p, q = f(*a), f(*b); box(VIS[k], [min(p[i], q[i]) for i in range(3)], [max(p[i], q[i]) for i in range(3)], kind, turn)
def shard(k, f, pts, w, kind=GLASS):
    n = len(pts); solid(VIS[k], [f(u, v, w) for u, v in pts] + [f(u, v, w + .005) for u, v in pts], [tuple(range(n)), tuple(range(n, 2 * n))] + [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)], [kind] * (n + 2))
def wedge(p, f, pts, w0, w1, kind):
    n = len(pts); solid(p, [f(u, v, w0) for u, v in pts] + [f(u, v, w1) for u, v in pts], [tuple(range(n)), tuple(range(n, 2 * n))] + [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)], [kind] * (n + 2))
def slab(p, f, a, b, kind, col=False):
    for q in ((p, COL) if col else (p,)): x, y = f(*a), f(*b); box(q, [min(x[i], y[i]) for i in range(3)], [max(x[i], y[i]) for i in range(3)], kind)
for k in range(N):  # brick piers between the windows, and a row of bricks standing out under every ledge
    for row, (f, L) in zip((SOUTH, NORTH, EAST, WEST), frames(k)):
        plan = row[k]; n = len(plan); bay = 2 * L / n; y = k * H
        for i in range(n + 1):
            near = plan[max(0, i - 1):i + 1]; u = -L + i * bay; u = min(max(u, -L + .262), L - .262)
            if (set(near) & set("xX") and 0 < i < n) or (row is WEST and k == 0): continue
            slab(VIS[k], f, (u - .24, y + .002, -.13), (u + .24, y + 3.05, .02), OUTER); slab(VIS[k], f, (u - .28, y + .002, -.17), (u + .28, y + .34, .035), RAW); slab(VIS[k], f, (u - .28, y + 3.02, -.17), (u + .28, y + 3.12, .035), RAW)
        if row is WEST and k == 0: continue
        for u in np.arange(-L + .2, L - .1, .36):
            if rng.random() < .93: slab(FINE, f, (u - .09, y + 3.12, -.082), (u + .09, y + 3.30, .02), BRICK)
f = s0[0]  # the entrance: a stone frame with a gable, as wide as the door
for u in (.18, 2.82): slab(VIS[0], f, (u - .26, 0, -.24), (u + .26, 2.62, .02), RAW, True); slab(VIS[0], f, (u - .32, 2.55, -.30), (u + .32, 2.72, .02), RAW)
slab(VIS[0], f, (-.22, 2.72, -.27), (3.22, 3.10, .02), RAW, True); wedge(VIS[0], f, [(-.34, 3.10), (3.34, 3.10), (1.5, 4.02)], -.31, -.12, RAW); wedge(VIS[0], f, [(.45, 3.20), (2.55, 3.20), (1.5, 3.76)], -.33, -.30, BRICK)
for x, z in ((-14.78, -7.78), (14.78, -7.78), (-14.78, .58), (14.78, .58)): box(VIS[N], (x - .30, N * H - .3, z - .30), (x + .30, N * H + 1.32, z + .30), OUTER); box(VIS[N], (x - .37, N * H + 1.32, z - .37), (x + .37, N * H + 1.44, z + .37), RAW)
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
    if tall:  # a flat brick arch, the gap under it boarded in
        arc = arched(h)[2:]; n_ = len(arc) - 1
        shard(k, f, arc, .10, PAINTED if q % 3 else WOOD)
        for i in range(n_):
            (u0, v0), (u1, v1) = arc[i], arc[i + 1]; out = lambda u, v: (m + (u - m) * 1.30, d + (v - d) * 1.30 + .20 * math.sqrt(max(0, 1 - ((u - m) / (c - m))**2)))
            if rng.random() < .94: wedge(VIS[k], f, [(u0, v0), (u1, v1), out(u1, v1), out(u0, v0)], -.05 - .012 * (i % 2), .03, BRICK)
    else: fbox(k, f, (a - .16, d + .03, -.10), (c + .16, d + .18, .02), RAW)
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
    for k in range(N):
        y0, y1 = max(lo, k * H), min(hi, (k + 1) * H)
        if y1 - y0 < .2: continue
        rod(VIS[k], [f(u, y0, -.20), f(u + U(-.015, .015), (y0 + y1) / 2, -.20), f(u, y1, -.20)], .055, PAINTED, 8)
        for y in (y0 + .3, (y0 + y1) / 2): rod(VIS[k], [f(u, y, -.20), f(u, y + .07, -.20)], .07, PAINTED, 8); fbox(k, f, (u - .02, y + .02, -.2), (u + .02, y + .05, .02), REBAR)
drain(s0[0], -14.55, .3, 3.3); drain(s0[0], 3.05, .3, 3.3); drain(n0[0], -2.95, .3, 10.6); drain(n0[0], 7.6, 3.7, 10.6); drain(e0[0], -7.2, .3, 3.3); drain(s1[0], -14.55, 3.7, 7.); drain(s2[0], 14.55, 7.3, 10.6); drain(e1[0], -5.4, 3.7, 7.)
for k in range(N):
    for (f, L), n in zip(frames(k), (3, 4, 2, 2)[:3 if k == 0 else 4]):
        for i in range(n):
            a = U(-L, L * .3); b = min(a + U(2.5, 6), L); y = (k + 1) * H - .42; rod(VIS[k], [f(u, y - 1.1 * U(.7, 1) * (1 - ((u - (a + b) / 2) / ((b - a) / 2))**2) * .35, -.05) for u in np.linspace(a, b, 9)], .010, DARK, 4)
        u = U(-L, L * .5); y = (k + 1) * H - U(.2, .5); rod(VIS[k], [f(u, y, -.03), f(u + U(-.1, .1), y - U(.8, 1.5), -.07), f(u + U(-.2, .2), y - U(2, 2.8), -.05)], .010, DARK, 4)
# ---- the engine hall: one high room with a sawtooth roof, brick on all sides, open to the yard, the back and the lobby
hx0, hz0, hx1, hz1 = HALL; TOOTH = 4.; LOW, HIGH = 4.75, 6.75; rng = np.random.default_rng(21)
saw = [(hx1 - .004, 0), (hx1 - .004, LOW + .22)]
for i in (2, 1, 0): x = hx0 + i * TOOTH; saw += [(x + .02, HIGH + .22), (x, HIGH + .22)] + ([(x - .01, LOW + .22)] if i else [])
def bow(m, y0, hw, spring, rise): return [(m - hw, y0), (m + hw, y0)] + [(m + hw * math.cos(t), spring + rise * math.sin(t)) for t in np.linspace(0, math.pi, 15)]
def rag(x0, y0, x1, y1): return jag(x0, y0, x1, y1, .2, .33)
def hall_wall(f, line, wins, gates, blasts):
    """gates: notches in the bottom edge, given as (middle, half width, spring, rise, torn)."""
    foot = []
    for m, hw, sp, ri, torn_ in sorted(gates):
        arc = [(m + hw * math.cos(t), sp + ri * math.sin(t)) for t in np.linspace(math.pi, 0, 13)]
        if torn_: arc = [(u + U(-.16, .16), v + U(-.2, .16)) for u, v in arc]
        foot += [(m - hw, 0)] + arc + [(m + hw, 0)]
        if torn_: TORN2.append(([(m - hw, 0)] + arc + [(m + hw, 0)], f))
    for q in (HAL, COL): plate(q, [(line[0][0], 0)] + foot + line[1:], [w[0] for w in wins] + blasts, f, T, (OUTER, OUTER, BRICK))
    for h in blasts: TORN2.append((h, f)); bars(HAL, h, f, 7)
    for h, (m, y0, hw, sp, ri) in wins + [(None, (m, None, hw, sp, ri)) for m, hw, sp, ri, t_ in gates if not t_]:
        arc = [(m + hw * math.cos(t), sp + ri * math.sin(t)) for t in np.linspace(0, math.pi, 15)]; g = (hw + .26) / hw
        for i in range(14):
            (u0, v0), (u1, v1) = arc[i], arc[i + 1]; e = lambda u, v: (m + (u - m) * g, sp + (v - sp) * (ri + .28) / ri)
            if rng.random() < .95: wedge(HAL, f, [(u0, v0), (u1, v1), e(u1, v1), e(u0, v0)], -.055 - .012 * (i % 2), .03, BRICK)
        wedge(HAL, f, [(m - .13, sp + ri - .02), (m + .13, sp + ri - .02), (m + .19, sp + ri + .40), (m - .19, sp + ri + .40)], -.12, .02, RAW)
        if y0 is None: [slab(HAL, f, (m + s_ * (hw + .22) - .2, 0, -.10), (m + s_ * (hw + .22) + .2, .9, .02), RAW) for s_ in (-1, 1)]; continue
        slab(HAL, f, (m - hw - .14, y0 - .16, -.12), (m + hw + .14, y0, .04), RAW)
        high = lambda u: sp + ri * math.sqrt(max(0, 1 - ((u - m) / hw)**2))  # iron glazing bars, most panes gone
        us = np.linspace(m - hw, m + hw, 6); vs = np.arange(y0, sp + ri, .52)
        for u in us[1:-1]:
            if rng.random() < .85: slab(HAL, f, (u - .018, y0, .13), (u + .018, high(u) if rng.random() < .8 else U(y0 + .8, sp), .165), REBAR)
        for v in vs[1:]:
            w_ = hw if v < sp else hw * math.sqrt(max(0, 1 - ((v - sp) / ri)**2))
            if rng.random() < .85: slab(HAL, f, (m - w_, v - .018, .135), (m + w_, v + .018, .160), REBAR)
        for a, b in zip(us, us[1:]):
            for c_, d_ in zip(vs, vs[1:]):
                if d_ < min(high(a), high(b)) and rng.random() < .30: x = U(.4, 1); wedge(FINE, f, [(a, c_), (b, c_), (b, c_ + (d_ - c_) * x), (a, c_ + (d_ - c_) * U(.4, 1))], .143, .149, GLASS)
TORN2 = []; win = lambda m, y0=1.0, hw=1.0, sp=3.0, ri=.62: (bow(m, y0, hw, sp, ri), (m, y0, hw, sp, ri))
hall_wall(lambda u, v, w: (u, v, hz1 - w), [(hx0, 0)] + saw, [win(-25), win(-17.2)], [(-21., 1.7, 2.7, 1.0, False)], [rag(-26.4, 4.7, -25.4, 5.5)])
hall_wall(lambda u, v, w: (u, v, hz0 + w), [(hx0, 0)] + saw, [win(-25), win(-16.6, hw=.8)], [(-21.4, 1.5, 1.9, .9, True)], [])
hall_wall(lambda u, v, w: (hx0 + w, v, u), [(hz0 + T, 0), (hz1 - T, 0), (hz1 - T, LOW), (hz0 + T, LOW)], [win(-5.4), win(-2.), win(1.4)], [], [])
for f, us in ((lambda u, v, w: (u, v, hz1 - w), (-26.74, -23.35, -18.65, -15.3)), (lambda u, v, w: (u, v, hz0 + w), (-26.74, -23.6, -19.2, -15.3)), (lambda u, v, w: (hx0 + w, v, u), (-7.72, -3.7, -.3, 3.72))):
    for u in us: slab(HAL, f, (u - .25, 0, -.14), (u + .25, 4.45, .02), OUTER); slab(HAL, f, (u - .30, 0, -.18), (u + .30, .4, .035), RAW); slab(HAL, f, (u - .30, 4.42, -.18), (u + .30, 4.54, .035), RAW)
for h, f in TORN2:
    for (u0, v0), (u1, v1) in zip(h, h[1:]):
        for t in np.arange(0, 1, .16 / max(.05, math.hypot(u1 - u0, v1 - v0))):
            u, v = u0 + (u1 - u0) * t, round((v0 + (v1 - v0) * t) / .075) * .075; w = [.02, .15][int(rng.integers(2))]; l = U(.05, .12)
            if rng.random() < .7 and v > .06: slab(HAL, f, (u - l, v - .032, w), (u + l, v + .032, w + .11), BRICK)
plate(HAL, [(hx0 + .15, hz0 + .15), (hx1 + .14, hz0 + .15), (hx1 + .14, hz1 - .15), (hx0 + .15, hz1 - .15)], [], lambda u, v, w: (u, -.004 - w, v), .7, (STEP, RAW, RAW)); box(COL, (hx0 + .15, -.7, hz0 + .15), (hx1 + .14, 0, hz1 - .15), STEP)
for i in range(3):
    x = hx0 + i * TOOTH; a, b = (x + .03, HIGH), (x + TOOTH - .03, LOW); d = lambda u: b[1] + (a[1] - b[1]) * (b[0] - u) / (b[0] - a[0])
    holes = [[(x + c + p_ * math.cos(t) * U(.8, 1.15), z + q_ * math.sin(t) * U(.8, 1.15)) for t in np.linspace(0, 2 * math.pi, 14, endpoint=False)] for c, z, p_, q_ in (((1.9, -4.6, .9, 1.2),), ((2.2, .6, 1.1, 1.3), (1.4, -5.9, .6, .7)), ((2., -2.4, .8, .9),))[i]]
    for q in (HAL, COL): plate(q, [(a[0], hz0 + T + .01), (b[0], hz0 + T + .01), (b[0], hz1 - T - .01), (a[0], hz1 - T - .01)], holes, lambda u, v, w: (u, d(u) + .05 - w, v), .05, (REBAR, REBAR, REBAR))
    for z in np.arange(hz0 + .9, hz1 - .5, 1.7):  # rafters, and the frames of the upright glass
        n_ = 10; rod(HAL, [(a[0], a[1] - .08, z), (b[0], b[1] - .08, z)], .05, REBAR, 4)
        rod(HAL, [(x + .03, LOW + .05, z), (x + .03, HIGH - .02, z)], .04, REBAR, 4)
    for v in (LOW + .06, (LOW + HIGH) / 2, HIGH - .06): rod(HAL, [(x + .03, v, hz0 + T), (x + .03, v, hz1 - T)], .035, REBAR, 4)
    for z in np.arange(hz0 + .35, hz1 - .8, .56):
        for v in (LOW + .1, LOW + 1.05):
            if rng.random() < .33: e = U(.4, .9); wedge(FINE, lambda u, v_, w: (x + .03 + w, v_, u), [(z, v), (z + .52, v), (z + .52, v + e), (z, v + e * U(.4, 1))], 0, .006, GLASS)
    rod(HAL, [(x + .02, LOW - .10, hz0 + T), (x + .02, LOW - .10, hz1 - T)], .11, REBAR, 6)  # the girder that carries it
box(HAL, (hx0 + T, 4.05, -2.2), (hx1, 4.35, -1.95), REBAR); rod(HAL, [(-20.4, 4.05, -2.08), (-20.4, 2.75, -2.08)], .018, DARK, 4); rod(HAL, [(-20.4, 2.75, -2.08), (-20.28, 2.6, -2.08), (-20.4, 2.46, -2.08), (-20.55, 2.56, -2.08)], .035, REBAR, 6); box(HAL, (-20.7, 3.85, -2.35), (-20.1, 4.42, -1.8), PAINTED)
# the boiler along the west wall, its pipe to the chimney, a workbench and what fell down
def tube(p, a, b, r0, r1, kind, seg=18, col=False, caps=True):
    a, b = Vector(a), Vector(b); d = (b - a).normalized(); s_ = d.cross(Vector((0, 1, 0)) if abs(d.y) < .9 else Vector((1, 0, 0))).normalized(); t_ = s_.cross(d)
    pts = [tuple(c + (s_ * math.cos(x) + t_ * math.sin(x)) * r_) for c, r_ in ((a, r0), (b, r1)) for x in np.arange(seg) * 2 * math.pi / seg]
    for q in ((p, COL) if col else (p,)): solid(q, pts, [(i, (i + 1) % seg, (i + 1) % seg + seg, i + seg) for i in range(seg)] + ([tuple(range(seg)), tuple(range(seg, 2 * seg))] if caps else []), [kind] * (seg + 2 * caps))
tube(HAL, (-25.3, 1.45, -6.6), (-25.3, 1.45, -2.6), 1.0, 1.0, REBAR, 22, True); [tube(HAL, (-25.3, 1.45, z - .05), (-25.3, 1.45, z + .05), 1.05, 1.05, PAINTED, 22) for z in (-6.3, -5.2, -4., -2.9)]; [box(HAL, (-26.2, 0, z - .15), (-24.4, .75, z + .15), BRICK) for z in (-5.9, -3.3)]
tube(HAL, (-25.3, 1.45, -2.6), (-25.3, 1.45, -2.48), .55, .5, PAINTED, 14); rod(HAL, [(-25.3, 2.4, -5.6), (-25.3, 3.7, -5.6), (-25., 3.95, -5.9), (-19.6, 3.95, -7.2), (-18.7, 3.95, -8.3)], .20, REBAR, 10); SOLID[0].append([-26.4, -6.7, -24.2, -2.4])
box(HAL, (-19.2, .82, 2.55), (-15.6, .92, 3.4), WOOD); box(COL, (-19.2, 0, 2.55), (-15.6, .92, 3.4), WOOD); [box(HAL, (x - .06, 0, z - .06), (x + .06, .82, z + .06), WOOD) for x in (-19.0, -17.4, -15.8) for z in (2.65, 3.3)]; box(HAL, (-18.6, .92, 2.8), (-18.2, 1.2, 3.1), REBAR); SOLID[0].append([-19.2, 2.55, -15.6, 3.7])
VIS0 = VIS[0]; VIS[0] = HAL; heap(0, -25.6, 2.4, 1.0, 24); heap(0, -16.4, -6.6, .9, 20)
for i in range(120):
    x, z = U(hx0 + .5, hx1 - .5), U(hz0 + .5, hz1 - .5)
    if not any(a - .1 < x < c + .1 and b - .1 < z < d_ + .1 for a, b, c, d_ in SOLID[0]): s = U(.02, .11); chunk(HAL, (x, s * .3, z), s, BRICK if rng.random() < .6 else RAW)
VIS[0] = VIS0
SOLID[0] += [[hx0, hz1 - T, -22.7, hz1], [-19.3, hz1 - T, hx1, hz1], [hx0, hz0, -22.75, hz0 + T], [-20.05, hz0, hx1, hz0 + T], [hx0, hz0, hx0 + T, hz1]]
# ---- the chimney, its top shot off
CX, CZ_ = -18.4, -10.2; box(YARD, (CX - 1.6, -.8, CZ_ - 1.6), (CX + 1.6, 2.2, CZ_ + 1.6), OUTER); box(COL, (CX - 1.6, -.8, CZ_ - 1.6), (CX + 1.6, 2.2, CZ_ + 1.6), OUTER); box(YARD, (CX - 1.72, 2.2, CZ_ - 1.72), (CX + 1.72, 2.4, CZ_ + 1.72), RAW); SOLID[0].append([CX - 1.6, CZ_ - 1.6, CX + 1.6, CZ_ + 1.6])
TOP = 21.; rad = lambda y: 1.36 - .42 * (y - 2.4) / (TOP - 2.4); ys = np.linspace(2.35, TOP, 16); seg = 20; pts = []; fc = []
ragged = [TOP + 1.1 * math.sin(a + .6) + .5 * math.sin(3 * a) + U(-.22, .22) for a in np.arange(seg) * 2 * math.pi / seg]
for inside_ in (0, 1):
    for j, y in enumerate(ys):
        for i in range(seg): a = i * 2 * math.pi / seg; r_ = rad(y) - .30 * inside_; pts.append((CX + r_ * math.cos(a), y if j < 15 else ragged[i], CZ_ + r_ * math.sin(a)))
v_ = lambda s_, j, i: s_ * 16 * seg + j * seg + i % seg
for s_ in (0, 1): fc += [(v_(s_, j, i), v_(s_, j, i + 1), v_(s_, j + 1, i + 1), v_(s_, j + 1, i)) for j in range(15) for i in range(seg)]
fc += [(v_(0, 15, i), v_(0, 15, i + 1), v_(1, 15, i + 1), v_(1, 15, i)) for i in range(seg)] + [(v_(0, 0, i), v_(0, 0, i + 1), v_(1, 0, i + 1), v_(1, 0, i)) for i in range(seg)]
solid(YARD, pts, fc, [OUTER] * (len(fc) - 2 * seg) + [BRICK] * 2 * seg); tube(COL, (CX, 2.3, CZ_), (CX, TOP, CZ_), rad(2.4), rad(TOP), OUTER, 12)
for y in (6., 10.5, 15., 18.6): tube(YARD, (CX, y, CZ_), (CX, y + .12, CZ_), rad(y) + .035, rad(y) + .03, REBAR, seg)
for y in np.arange(2.8, 19.5, .42):  # iron rungs up the side that faces the yard
    if rng.random() < .93: z = CZ_ + rad(y); rod(YARD, [(CX - .18, y, z - .03), (CX - .18, y, z + .14), (CX + .18, y, z + .14), (CX + .18, y, z - .03)], .013, REBAR, 4)
# ---- the water tower: iron legs, a riveted tank with a balcony and a pointed roof
WX, WZ = 26.6, -9.; LEG = [(sx, sz) for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]; HT = 11.5; foot_, head_ = 2.7, 1.75
at_leg = lambda i, y: (WX + LEG[i % 4][0] * (foot_ + (head_ - foot_) * y / HT), y, WZ + LEG[i % 4][1] * (foot_ + (head_ - foot_) * y / HT))
for i in range(4):
    a = at_leg(i, 0); box(YARD, (a[0] - .45, -1., a[2] - .45), (a[0] + .45, .28, a[2] + .45), RAW); box(COL, (a[0] - .45, -1., a[2] - .45), (a[0] + .45, .28, a[2] + .45), RAW); tube(YARD, at_leg(i, .2), at_leg(i, HT), .15, .13, PAINTED, 8, True)
    for y0, y1 in ((.6, 4.2), (4.2, 7.9), (7.9, HT)):
        rod(YARD, [at_leg(i, y1), at_leg(i + 1, y1)], .07, PAINTED, 6)
        for p_, q_ in ((at_leg(i, y0), at_leg(i + 1, y1)), (at_leg(i + 1, y0), at_leg(i, y1))):
            if rng.random() < .9: rod(YARD, [p_, q_], .028, REBAR, 4)
tube(YARD, (WX, -.5, WZ), (WX, HT + .3, WZ), .22, .22, REBAR, 12, True)
tube(YARD, (WX, HT, WZ), (WX, HT + .14, WZ), 3.15, 3.15, PAINTED, 28, True)
n = 28; R0 = 2.45; rng2 = np.random.default_rng(5); cell = 2 * math.pi * R0 / n; ring_ = [(0, 0)]; HOLES = [(9.4, 2.0, .62), (3.1, 1.2, .16), (4.4, 2.3, .11), (12.6, 1.0, .13), (13.7, 2.5, .10), (7.5, 1.1, .12)]
def rolled(u, v, w): a = u / R0; return (WX + (R0 - w) * math.cos(a), HT + .14 + v, WZ + (R0 - w) * math.sin(a))
for i in range(n):  # panel by panel, so holes can be cut
    u0, u1 = i * cell, (i + 1) * cell; hs = [[(u + r_ * math.cos(t) * rng2.uniform(.75, 1.2), v + r_ * math.sin(t) * rng2.uniform(.75, 1.2)) for t in np.linspace(0, 2 * math.pi, 9, endpoint=False)] for u, v, r_ in HOLES if u0 + r_ * 1.25 < u < u1 - r_ * 1.25]
    line = [(u0, 0), (u1, 0), (u1, 3.4), (u0, 3.4)]
    if u0 < 9.4 < u1: line = [(u0, 0), (u1, 0), (u1, 1.5), (u1 - .13, 1.8), (u1 - .05, 2.2), (u1, 2.5), (u1, 3.4), (u0, 3.4)]
    plate(YARD, line, hs, rolled, .035, (PAINTED, REBAR, REBAR))
tube(COL, (WX, HT, WZ), (WX, HT + 3.5, WZ), R0, R0, PAINTED, 16); tube(YARD, (WX, HT + 3.52, WZ), (WX, HT + 4.95, WZ), 2.75, .12, PAINTED, 28); tube(COL, (WX, HT + 3.5, WZ), (WX, HT + 4.95, WZ), 2.75, .12, PAINTED, 12); rod(YARD, [(WX, HT + 4.9, WZ), (WX, HT + 5.9, WZ)], .03, REBAR, 5)
for v in (.25, 1.75, 3.25): tube(YARD, (WX, HT + .14 + v, WZ), (WX, HT + .2 + v, WZ), R0 + .03, R0 + .03, REBAR, n, caps=False)
for i in range(28):
    a0, a1 = i * math.pi / 14, (i + 1) * math.pi / 14; g = lambda a, y: (WX + 3.05 * math.cos(a), HT + .14 + y, WZ + 3.05 * math.sin(a)); gone = 9 < i < 13
    if not gone: rod(YARD, [g(a0, 0), g(a0, .95)], .018, REBAR, 4); [rod(YARD, [g(a0, y), g(a1, y)], .016, REBAR, 4) for y in (.5, .95)]
lx, lz = WX, WZ + 3.2; [rod(YARD, [(lx + s_ * .2, 2.2, lz), (lx + s_ * .2, HT + 1.1, lz)], .02, REBAR, 4) for s_ in (-1, 1)]; [rod(YARD, [(lx - .2, y, lz), (lx + .2, y, lz)], .012, REBAR, 4) for y in np.arange(2.4, HT + .2, .36) if rng.random() < .9]
# ---- the parking lot: old asphalt (stripes: building.gdshader), kerbs, lamp posts, a pay hut, a sign. The wrecks are placed by build_world.gd
UP = .43; LOT = [33., -3.2, 53., 11.2]; lot = lambda u, v, w: (u, UP - .02 - w, v)
edge = [(LOT[0] + (LOT[2] - LOT[0]) * t, LOT[1] + U(-.18, .1)) for t in np.linspace(0, 1, 24)] + [(LOT[2] + U(-.12, .2), LOT[1] + (LOT[3] - LOT[1]) * t) for t in np.linspace(.05, .95, 16)] + [(LOT[0] + (LOT[2] - LOT[0]) * t, LOT[3] + U(-.1, .2)) for t in np.linspace(1, 0, 24)] + [(LOT[0] + U(-.2, .12), LOT[1] + (LOT[3] - LOT[1]) * t) for t in np.linspace(.95, .05, 16)]
for q in (YARD, COL):
    plate(q, edge, [], lot, .1, (ASPHALT, ASPHALT, ASPHALT)); mx, mz = (LOT[0] + LOT[2]) / 2, (LOT[1] + LOT[3]) / 2
    n = len(edge); out = [(x + .35 * np.sign(x - mx) * (abs(x - mx) > 9.6), z + .35 * np.sign(z - mz) * (abs(z - mz) > 6.8)) for x, z in edge]
    solid(q, [lot(x, z, .001) for x, z in edge] + [lot(x, z, .11) for x, z in out], [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)], [ASPHALT] * n)
for i in range(7):
    for z in (-2.55, 10.55):
        if rng.random() < .85: x = 33.5 + 2.7 * (i + .5); t = U(-.05, .05); box(YARD, (x - .85, UP - .02, z - .09), (x + .85, UP + .13, z + .09), RAW, (0, t, 0))  # no collision: nobody should trip over them in a fight
def lamp(x, z, lean=(0, 0)):
    g = lambda y: (x + lean[0] * y / 6, UP - .1 + y, z + lean[1] * y / 6); tube(YARD, g(0), g(.7), .13, .12, RAW, 10, True); tube(YARD, g(.6), g(6.), .06, .045, PAINTED, 8, True); t = g(6.)
    rod(YARD, [t, (t[0], t[1] + .15, t[2] + .35), (t[0], t[1] + .12, t[2] + 1.1)], .035, PAINTED, 6); box(YARD, (t[0] - .13, t[1] + .02, t[2] + 1.), (t[0] + .13, t[1] + .16, t[2] + 1.55), DARK)
lamp(43., -3.7, (.15, 0)); lamp(33.6, -3.7, (-.8, .3)); f = lambda *_: 0
rod(YARD, [(53.6, UP + .15, 4.), (52.9, UP + .13, 9.8)], .055, PAINTED, 8); rod(COL, [(53.6, UP + .15, 4.), (52.9, UP + .13, 9.8)], .055, PAINTED, 6); tube(YARD, (53.65, UP - .2, 3.7), (53.65, UP + .5, 3.75), .13, .12, RAW, 10, True)  # the one a car brought down
bx, bz = 31.2, 7.4; HUT = [bx - 1.1, bz - 1.1, bx + 1.1, bz + 1.1]; y0 = UP - .5
box(COL, (HUT[0], y0, HUT[1]), (HUT[2], UP + 2.6, HUT[3]), OUTER); box(YARD, (HUT[0], y0, HUT[1]), (HUT[2], UP + 1.0, HUT[3]), OUTER); box(YARD, (HUT[0] - .06, UP + 1., HUT[1] - .06), (HUT[2] + .06, UP + 1.08, HUT[3] + .06), RAW)
for x in (HUT[0], HUT[2] - .26):
    for z in (HUT[1], HUT[3] - .26): box(YARD, (x, UP + 1.05, z), (x + .26, UP + 2.35, z + .26), OUTER)
box(YARD, (HUT[0] + .2, UP + 1., HUT[1] + .2), (HUT[2] - .2, UP + 2.4, HUT[3] - .2), DARK); box(YARD, (HUT[0] - .25, UP + 2.35, HUT[1] - .25), (HUT[2] + .25, UP + 2.55, HUT[3] + .25), RAW)
for i in range(6): y = UP + 1.12 + i * .2; box(YARD, (HUT[0] - .05, y, HUT[3] - .02), (HUT[2] + .05, y + .16, HUT[3] + .03), WOOD, (0, 0, U(-.06, .06))) if rng.random() < .85 else None; box(YARD, (HUT[2] - .02, y, HUT[1] - .05), (HUT[2] + .03, y + .16, HUT[3] + .05), WOOD, (U(-.06, .06), 0, 0)) if rng.random() < .85 else None
sx, sz = 34.2, 12.3; [tube(YARD, (sx + e, UP - .6, sz), (sx + e, UP + 3.3, sz), .05, .05, PAINTED, 8, True) for e in (-.6, .6)]
box(YARD, (sx - .75, UP + 1.9, sz + .02), (sx + .75, UP + 3.4, sz + .07), BLUE); box(COL, (sx - .75, UP + 1.9, sz), (sx + .75, UP + 3.4, sz + .08), BLUE); box(YARD, (sx - .28, UP + 2.1, sz + .06), (sx - .10, UP + 3.2, sz + .085), WHITE)
arc = [(sx - .1 + .36 * math.sin(t) * k_, UP + 2.89 + .31 * math.cos(t) * k_) for k_, ts in ((1, np.linspace(0, math.pi, 12)), (.46, np.linspace(math.pi, 0, 12))) for t in ts]; plate(YARD, arc, [], lambda u, v, w: (u, v, sz + .062 + w), .022, (WHITE,) * 3)
for x in np.arange(33.4, 53.6, 2.5):  # what stands of the fence behind it
    if x in (43.4,): continue
    t = U(-.12, .12); rod(YARD, [(x, UP - .5, -4.6), (x + t, UP + 1.7, -4.6 + U(-.2, .2))], .03, REBAR, 6)
    if rng.random() < .6: rod(YARD, [(x + t, UP + 1.65, -4.6), (x + 2.5, UP + U(.9, 1.7), -4.6)], .02, REBAR, 4)
CARS = [["sedan", 34.85, -.3, .04, [.30, .06, .045]], ["suv", 40.3, -.2, 3.10, [.42, .42, .40]], ["pickup", 48.3, .1, -.24, [.20, .26, .20]], ["van", 37.6, 8.2, 3.2, [.48, .44, .34]], ["hatch", 45.7, 8.4, .06, [.09, .15, .24]], ["sedan", 51.2, 7.9, .30, [.10, .10, .10]], ["tyre", 43.2, 5.2, 1., [.1, .1, .1]], ["barrel", 32.1, 4.9, .4, [.36, .26, .12]], ["barrel", 32.7, 5.5, 1.9, [.30, .06, .045]]]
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
storeys = [finish(f"Storey{k}", VIS[k], 1.0) for k in range(N + 1)] + [finish("Hall", HAL, 1.0), finish("Yard", YARD, 2.0), finish("Fine", FINE)]; print("FLICKER places in all:", masonry.settle(storeys, KINDS)); col = finish("Walls", COL, info=False); rail = finish("Rails", RAIL, info=False); print("COLLISION", len(col.data.polygons))
g = Part(); solid(g, [(-60, -.06, -60), (60, -.06, -60), (60, -.06, 60), (-60, -.06, 60)], [(0, 1, 2, 3)], [0]); ground = finish("G", g, info=False)
bake(storeys, [col, rail]); save(storeys + [col, rail], "building")
for o in storeys + [col, rail]: o.hide_render = True
# ---- the barrier: a doorway blocked with planks, furniture and rubble
b = Part(); rng = np.random.default_rng(9)
for i in range(7): y = .25 + i * .34; box(b, (-.05 + U(-.08, .08), y - .10, -.76), (.0 + .05 * (i % 2), y + .09, .76), WOOD, (U(-.16, .16), U(-.03, .03), 0))
for z in (-.45, .42): box(b, (.09, 0, z - .07), (.15, 2.3, z + .07), WOOD, (U(-.12, .12), 0, 0))
box(b, (-.60, 0, -.70), (-.16, 1.15, -.05), REBAR, (0, .12, .06)); box(b, (.16, .1, -.3), (.22, 1.75, .55), REBAR, (.1, 0, -.13)); box(b, (-.7, .5, .0), (-.15, .56, .68), WOOD, (.3, .1, .5))
for i in range(38): a = U(-.68, .68); s = U(.09, .24); chunk(b, (U(-.70, .55), s * .4 + U(0, .4) * (1 - abs(a)), a), s, RAW)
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
json.dump({"at": AT, "yaw": YAW, "tank": [21.5, 1.0, 2.84], "half": [X, Z], "storey": H, "wall": T, "wells": [list(w) for w in WELL], "well_half": W, "flight": D, "stairs": STAIR, "storeys": [[[-X, -Z, X, Z], HALL]] + STOREY[1:], "floors": [[[-X, -Z, X, Z], HALL]] + FLOOR[1:], "wings": [HALL], "reach": [25.0, 14.0], "middle": [-6.0, 0.0],
    "pads": [[-30.0, -13.5, 30.0, 11.0, 13.0, 0.0], [30.0, -4.8, 54.0, 11.6, 9.0, UP - .04]], "yard": [HUT], "cars": CARS, "lift": UP - .04,
    "barrier": [WELL[0][0] + W - D + .30, WELL[0][1] + W - D / 2], "solid": [[[round(float(v), 2) for v in r] for r in s] for s in SOLID], "ways_in": [[1.5, 9.6, 1.5, 6.9], [7.5, 9.6, 7.5, 6.9], [16.6, 3.1, 13.6, 3.1], [7.5, -9.6, 7.5, -6.8], [-21., 5.6, -21., 2.6], [-21.4, -9.6, -21.4, -6.6]],
    "openings": [[[round(float(v), 2) for v in r] for r in s] for s in OPEN], "turret_box": [11.9, -5.2, 0.0, 0], "gun_box": [7.0, -4.6, -.25, 3]}, open(f"{ROOT}/world/building/layout.json", "w"))
print("BUILDING done")
