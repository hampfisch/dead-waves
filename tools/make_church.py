"""Builds the white church across the highway (building 2), after the user's photos (outside 30 Dec, inside 31 Dec 2026), shot to pieces: walls, stairs up the tower,
belfry, nave, damage, and the floor plan the zombies walk by. User rule: nothing stands in the way of somebody walking, so no columns.
"FLICKER" in the output lists surfaces lying in one plane; keep it at 0.
Run: Blender -b --factory-startup -P tools/make_church.py   then: tools/run.sh 300 --headless --import, build_world.gd, bake_walk_grid.gd
Game axes: x east, y up, z south, metres from the middle of the floor; the front with its three doors looks south (+z).
Levels: 0 nave, 1 choir loft, 2 attic (inside the roof), 3 tower room, 4 open belfry. Shader: world/shaders/church.gdshader (KIND)."""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, math, json, numpy as np, masonry
from masonry import solid, plate, rod, chunk, finish, bake, save, Part, U, rng, Vector, Euler
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KINDS = "SIDING TRIM PLASTER PLANK ROOF GLASS RAW STONE BRICK IRON BURNT MARBLE WALNUT SKY NIGHT TILES STAINED GILT FROST".split()
SIDING, TRIM, PLASTER, PLANK, ROOF, GLASS, RAW, STONE, BRICK, IRON, BURNT, MARBLE, WALNUT, SKY, NIGHT, TILES, STAINED, GILT, FROST = range(19)
AT = [19.5, -153.6]; YAW = 2.071            # across the highway from the ruin and some 50 m further down it; the doors look at the road
H, T = 4.8, .3                              # storey height, wall thickness
X, Z, FRONT = 10., 13., 11.                 # half width, half depth, where the front's two wings stand; the middle comes 2 m further out
PAV = 6.                                    # half width of that middle part
CZ, TW, TT = 7.5, 3.75, .25                 # the tower: middle, half width, wall thickness
WZ = CZ - TW + TT + 2.2                     # middle of the stairs, which stand against the back of the tower: a real room stays free in front
W, D = 2.2, 1.2                             # half size of the stairwell, width of its flights
EAVE, PITCH = 9.6, .40
LEVELS = 5
FINE = Part()                               # dentils, corner blocks, glass, rubble: small things that throw no shadow
VIS = [Part() for _ in range(5)]            # 0 walls and nave, 1 gallery, 2 roof, 3 tower, 4 belfry and spire
COL, RAIL, METAL = Part(), Part(), Part()
SOLID = [[] for _ in range(LEVELS)]         # what blocks a walker: x0, z0, x1, z1

# ---- small tools
_dice = np.random.default_rng(3)
def hair(): return float(_dice.uniform(.002, .009))  # no two pieces that touch end in exactly the same plane
def slab(p, f, a, b, kind, col=False, tilt=0.):
    """A box in a wall's own axes: u along it, v up, w into it."""
    cu, cv = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2; c, s = math.cos(tilt), math.sin(tilt)
    e = hair(); a, b = [min(a[i], b[i]) - e for i in range(3)], [max(a[i], b[i]) + e for i in range(3)]
    pts = [f(cu + (u - cu) * c - (v - cv) * s, cv + (u - cu) * s + (v - cv) * c, w) for u in (a[0], b[0]) for v in (a[1], b[1]) for w in (a[2], b[2])]
    for q in ([p, COL] if col else [p]): solid(q, pts, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)], [kind] * 6)
WORLD = lambda u, v, w: (u, v, w)
def box(p, a, b, kind, col=False): slab(p, WORLD, a, b, kind, col)
def beam(p, a, b, wide, tall, kind, col=False):
    """A squared timber from a to b."""
    a, b = Vector(a), Vector(b); d = (b - a).normalized(); e = hair(); a, b, wide, tall = a - d * e, b + d * e, wide + e, tall + e; s = d.cross(Vector((0, 1, 0)) if abs(d.y) < .95 else Vector((1, 0, 0))).normalized() * wide / 2; t = s.cross(d).normalized() * tall / 2
    pts = [tuple(e + s * i + t * j) for e in (a, b) for i in (-1, 1) for j in (-1, 1)]
    for q in ([p, COL] if col else [p]): solid(q, pts, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)], [kind] * 6)
def arch(m, y0, hw, top, n=10):
    """Outline of an opening with a round head, from the bottom left round to the bottom right."""
    r = hw; return [(m - hw, y0)] + [(m - r * math.cos(t), top - r + r * math.sin(t)) for t in np.linspace(0, math.pi, n + 1)] + [(m + hw, y0)]
def rect(m, y0, hw, top): return [(m - hw, y0), (m - hw, top), (m + hw, top), (m + hw, y0)]
def gothic(m, y0, hw, spring, top, n=8):
    """Outline of a pointed opening."""
    h = top - spring; R = (hw * hw + h * h) / (2 * hw); c = hw - R; end = math.atan2(h, -c); arc = [(c + R * math.cos(t), spring + R * math.sin(t)) for t in np.linspace(0, end, n + 1)]
    return [(m - hw, y0)] + [(m - x, y) for x, y in arc] + [(m + x, y) for x, y in arc[::-1][1:]] + [(m + hw, y0)]
def oval(m, c, a, b, n=16): return [(m + a * math.cos(t), c + b * math.sin(t)) for t in np.linspace(0, 2 * math.pi, n, endpoint=False)]
BOARD = .16
def torn(m, y0, hw, top, wild=.3):
    """A hole blown through boards: every board broke off somewhere else. y0 = 0 leaves it open to the floor."""
    n = max(3, round((top - y0) / BOARD)); left, right = [], []
    for i in range(n):
        t = (i + .5) / n; s = math.sqrt(max(.05, 1 - (2 * t - 1)**2)) if y0 > 0 else math.sqrt(max(.12, 1 - max(0, (t - .55) / .45)**2)); k = 0 if y0 == 0 and t < .5 else 1
        a, b = m - hw * s - U(0, wild) * (k or .3) + wild * .5 * k, m + hw * s + U(0, wild) * (k or .3) - wild * .5 * k; ya, yb = y0 + (top - y0) * i / n, y0 + (top - y0) * (i + 1) / n
        left += [(a, ya), (a + U(-.03, .03), yb)]; right += [(b, ya), (b + U(-.03, .03), yb)]
    return left + right[::-1]
# ---- walls: a flat sheet with openings
HOLES = []
def wall(p, f, u0, u1, y0, y1, windows=(), doors=(), blasts=(), thick=T, kinds=(SIDING, PLASTER, RAW), top=None, col=True):
    """windows: (outline, style). doors and blasts that reach the floor are notches in the bottom edge."""
    notches = sorted([d for d in doors] + [b for b in blasts if b[0][1] <= y0 + 1e-6], key=lambda o: o[0][0]); holes = [w[0] for w in windows] + [b for b in blasts if b[0][1] > y0 + 1e-6]
    line = [(u0, y0)] + [q for n in notches for q in n] + [(u1, y0)] + (top or [(u1, y1), (u0, y1)])
    for q in ((p, COL) if col else (p,)): plate(q, line, holes, f, thick, kinds[:2] + ([kinds[2]] + [TRIM] * len(windows) + [kinds[2]] * (len(holes) - len(windows)),))
    if thick == T and p is VIS[0]:
        for o in [w[0] for w in windows] + list(doors): lining(p, f, o, thick, o in [w[0] for w in windows])
    for o, style in windows: window(p, f, o, style)
    for d in doors: casing(p, f, d, .20, False)
    for b in blasts: wreck(p, f, b, thick, b[0][1] <= y0 + 1e-6)
def grow(o, by):
    """An outline a little larger; only for windows and doors, which are symmetrical."""
    us, vs = [q[0] for q in o], [q[1] for q in o]; m = (min(us) + max(us)) / 2; hw = max(us) - m; v0, v1 = min(vs), max(vs); round_ = len(o) > 5
    if o[0][1] != v0: return oval(m, (v0 + v1) / 2, hw + by, (v1 - v0) / 2 + by)
    return arch(m, v0 - (by if False else 0), hw + by, v1 + by) if round_ else rect(m, v0, hw + by, v1 + by)
def casing(p, f, o, by, sill=True):
    big = grow(o, by); g = lambda u, v, w: f(u, v, w - .075); inner_ = grow(o, -.014)
    if sill: v = o[0][1]; big = [(q[0], q[1] - .01) if q[1] == v else q for q in big]; inner_ = [(q[0], q[1] - .01) if q[1] == v else q for q in inner_]
    plate(p, big + inner_[::-1], [], g, .16, (TRIM, TRIM, TRIM))
    if sill: us = [q[0] for q in o]; v = o[0][1]; slab(p, f, (min(us) - by - .06, v - .13, -.16), (max(us) + by + .06, v + .004, .085), TRIM)
def lining(p, f, o, thick, sill):
    """The frame on the inside of the wall."""
    big, small = grow(o, .13), grow(o, -.010); g = lambda u, v, w: f(u, v, thick - .10 + w); plate(p, big + small[::-1], [], g, .145, (TRIM, TRIM, TRIM))
    if sill: us = [q[0] for q in o]; v = o[0][1]; slab(p, f, (min(us) - .18, v - .09, thick - .03), (max(us) + .18, v + .02, thick + .11), TRIM)
def pane(f, q, kind): n = len(q); solid(FINE, [f(u, v, .097) for u, v in q] + [f(u, v, .103) for u, v in q], [tuple(range(n)), tuple(range(n, 2 * n))] + [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)], [kind] * (n + 2))
def window(p, f, o, style=""):
    us, vs = [q[0] for q in o], [q[1] for q in o]; m, hw, v0, v1 = (min(us) + max(us)) / 2, (max(us) - min(us)) / 2, min(vs), max(vs); round_ = len(o) > 5
    if style == "oval":
        plate(p, grow(o, .12), [o], lambda u, v, w: f(u, v, w - .06), .12, (TRIM,) * 3); c = (v0 + v1) / 2; b = (v1 - v0) / 2
        for i in range(-2, 3):  # lattice
            for s in (-1, 1):
                if rng.random() < .8: k = i * .34; h = b * math.sqrt(max(0, 1 - (k * .8)**2)) * .8; q = lambda t: f(m + hw * max(-.96, min(.96, k + s * t * .42)), c + h * t, .08); beam(p, q(-1), q(1), .025, .025, TRIM)
        return
    casing(p, f, o, .15); cols = max(2, round(hw * 2 / .30)); rows = max(3, round((v1 - v0) / .36)); r = hw if round_ else 0; spring = v1 - r
    inside = lambda u, v: abs(u - m) <= hw and (v <= spring or (u - m)**2 + (v - spring)**2 <= hw * hw)
    lost = rng.random() < .22  # nothing left but the opening
    if lost: return
    reach = lambda u: spring + math.sqrt(max(0, r * r - (u - m)**2)) if round_ else v1
    for i in range(1, cols):
        u = m - hw + 2 * hw * i / cols; hi = reach(u)
        if rng.random() < .82: slab(p, f, (u - .016, v0, .08), (u + .016, hi if rng.random() < .8 else U(v0 + .4, hi), .12), TRIM)
    for j in range(1, rows):
        v = v0 + (v1 - v0) * j / rows; half = hw if v <= spring else math.sqrt(max(0, r * r - (v - spring)**2))
        if rng.random() < .82 and half > .1: a = m - half if rng.random() < .85 else m; slab(p, f, (a, v - (.03 if j == rows // 2 else .016), .07), (m + half, v + (.03 if j == rows // 2 else .016), .13), TRIM)
    for i in range(cols):
        for j in range(rows):
            a, b, c, d = m - hw + 2 * hw * i / cols, m - hw + 2 * hw * (i + 1) / cols, v0 + (v1 - v0) * j / rows, v0 + (v1 - v0) * (j + 1) / rows; x = rng.random()
            if x < (.52 if style == "stained" else .34) and all(inside(*q) for q in ((a, c), (b, c), (a, d), (b, d))): pane(f, [(a, c), (b, c), (b, d), (a, d)], STAINED if style == "stained" else GLASS)
            elif x < (.72 if style == "stained" else .55) and inside(a, d) and inside(b, c) and inside(a, c):  # a corner still in the frame
                q = [(a, c), (a + (b - a) * U(.4, 1), c), (a + (b - a) * U(.1, .4), c + (d - c) * U(.3, .6)), (a, c + (d - c) * U(.5, 1))]; pane(f, q, STAINED if style == "stained" else GLASS)
def wreck(p, f, o, thick, walk):
    """Studs, splinters and hanging boards in a hole."""
    us, vs = [q[0] for q in o], [q[1] for q in o]; u0, u1, v0, v1 = min(us), max(us), min(vs), max(vs)
    if not walk:
        for u in np.arange(u0 + U(.2, .5), u1 - .1, .55):
            if rng.random() < .8: h = v1 - v0; whole = rng.random() < .45; lo, hi = (v0 - .1, v1 + .1) if whole else ((v0 - .1, v0 + h * U(.2, .5)) if rng.random() < .5 else (v1 - h * U(.2, .5), v1 + .1)); slab(p, f, (u - .05, lo, .09), (u + .05, hi, thick - .06), RAW, tilt=0 if whole else U(-.10, .10))
    n = len(o)
    for i in range(0, n, 2):
        (a, v), (_, v_) = o[i], o[(i + 1) % n]; c = (v + v_) / 2; s = 1 if a < (u0 + u1) / 2 else -1; l = U(.08, .5) * (.4 if walk and c < 2.2 else 1); q = rng.random()
        if q < .62: slab(p, f, (min(a - s * .12, a + s * l), c - U(.03, .07), -.015), (max(a - s * .12, a + s * l), c + U(.02, .07), .012), SIDING if q < .35 else RAW, tilt=U(-.10, .10))
        elif q < .8: slab(p, f, (min(a - s * .1, a + s * l * .6), c - .05, thick - .03), (max(a - s * .1, a + s * l * .6), c - .01, thick - .015), RAW, tilt=U(-.3, .3))
def cornice(p, f, u0, u1, top, dent=True, out=.42, damage=.12):
    """Frieze, dentils and a crown, broken away here and there. `top` = upper edge."""
    slab(p, f, (u0, top - .72, -.05), (u1, top - .34, .02), TRIM); u = u0 - out
    while u < u1 + out - .05:
        to = min(u1 + out, u + U(1.2, 3.2))
        if rng.random() > damage or u < u0 + .5 or to > u1 - .5:
            slab(p, f, (u, top - .20, -out), (to, top - .02, .02), TRIM); slab(p, f, (max(u, u0 - out + .10), top - .02, -out - .07), (to, top + .07, .02), TRIM); slab(p, f, (max(u, u0 - .2), top - .34, -.17), (min(to, u1 + .2), top - .20, .02), TRIM)
            if dent:
                for d in np.arange(max(u, u0) + .06, min(to, u1) - .05, .24):
                    if rng.random() < .93: slab(FINE, f, (d, top - .33, -.28), (d + .12, top - .20, -.17), TRIM)
        else: rod(p, [f(u, top - .1, -.05), f(u + U(.2, .6), top - .3, -.3), f(u + U(.3, .8), top - U(.7, 1.2), -.25)], .02, RAW, 4)
        u = to
def quoins(p, f, u, s, y0, y1):
    """Blocks up a corner; s = which way along the wall they lie."""
    y, i = y0, 0
    while y < y1 - .1:
        l = .62 if i % 2 else .40
        if rng.random() < .94: slab(FINE, f, (min(u, u + s * l), y + .012, -.045), (max(u, u + s * l), min(y + .33, y1) - .012, .02), TRIM)
        y += .33; i += 1
front = lambda z: (lambda u, v, w: (u, v, z - w)); back = lambda z: (lambda u, v, w: (u, v, z + w)); east = lambda x: (lambda u, v, w: (x - w, v, u)); west = lambda x: (lambda u, v, w: (x + w, v, u))
# ---- outer walls
P = VIS[0]
def aw(m): return (arch(m, 5.95, .62, 8.35), "stained")
def rw(m): return (rect(m, 1.15, .66, 3.55), "stained")
DOOR, SIDE = rect(0, 0, .88, 2.95), [arch(s * 3.6, 0, .74, 3.35) for s in (-1, 1)]
F = front(Z)
fan = arch(0, 3.20, .84, 4.04)
wall(P, F, -PAV, PAV, 0, EAVE, [(fan, ""), (arch(0, 5.75, .92, 8.95), ""), (rect(-1.62, 5.75, .40, 8.0), ""), (rect(1.62, 5.75, .40, 8.0), "")], [SIDE[0], DOOR, SIDE[1]], [torn(4.15, 6.0, .85, 7.9), torn(-4.3, 4.35, .42, 5.2)])
for s in (-1, 1):  # posts and little roof of the middle door, and of the great window above it
    slab(P, F, (min(s * 1.12, s * 1.42), 0, -.14), (max(s * 1.12, s * 1.42), 4.20, .02), TRIM); beam(P, F(s * 1.75, 4.42, -.16), F(0, 5.12, -.16), .36, .14, TRIM)
    slab(P, F, (min(s * 1.17, s * 2.2), 8.14, -.16), (max(s * 1.17, s * 2.2), 8.36, .02), TRIM); beam(P, F(s * 2.45, 8.42, -.16), F(s * .30, 9.32, -.16), .36, .13, TRIM)
slab(P, F, (-1.7, 4.20, -.26), (1.7, 4.40, .02), TRIM); plate(P, [(-1.6, 4.4), (1.6, 4.4), (0, 5.05)], [], lambda u, v, w: F(u, v, w - .10), .10, (TRIM,) * 3)
for s in (-1, 1):
    a, b = (PAV, X) if s > 0 else (-X, -PAV)
    wall(P, front(FRONT), a, b, 0, EAVE, [aw(8.)] + [rw(8.)] if s > 0 else [aw(-8.)], [], [] if s > 0 else [torn(-8.1, 0, 1.0, 3.3)])
    wall(P, (east if s > 0 else west)(s * PAV), FRONT - T + .01, Z - T, 0, EAVE)
BAYS = [-11., -7., -3., 1., 5., 9.]
wall(P, east(X), -Z + .004, FRONT - T, 0, EAVE, [aw(m) for m in BAYS if m != 5.] + [rw(m) for m in BAYS if m != -3.], [], [torn(-3., 0, 1.35, 3.7), torn(5.2, 5.3, 1.5, 8.6), torn(-5.1, 3.75, .5, 4.9)])
wall(P, west(-X), -Z + .004, FRONT - T, 0, EAVE, [aw(m) for m in BAYS if m != -3.] + [rw(m) for m in BAYS if m not in (-7., 5.)], [], [torn(-7., 0, 1.2, 3.4), torn(-3., 5.6, 1.4, 8.8), torn(5.1, 1.0, 1.1, 3.6)])
wall(P, back(-Z), -X + T, X - T, 0, EAVE, [aw(-6.5), aw(6.5), rw(-6.5)], [], [torn(6.4, 0, 1.15, 3.2), torn(-4.7, 2.0, .5, 3.2)])
for s in (-1, 1):  # corners, eaves, corner boards of the pavilion
    side = (east if s > 0 else west)(s * X); ps = (east if s > 0 else west)(s * PAV)
    quoins(P, front(FRONT), s * X, -s, .3, EAVE - .72); quoins(P, side, FRONT, -1, .3, EAVE - .72); quoins(P, back(-Z), s * X, -s, .3, EAVE - .72); quoins(P, side, -Z, 1, .3, EAVE - .72); quoins(P, F, s * PAV, -s, .3, EAVE - .72); quoins(P, ps, Z, -1, .3, EAVE - .72)
    cornice(VIS[2], side, -Z, FRONT, EAVE); cornice(VIS[2], ps, FRONT + .45, Z, EAVE, damage=0); a, b = (PAV + .45, X) if s > 0 else (-X, -PAV - .45); cornice(VIS[2], front(FRONT), a, b, EAVE, damage=0)
cornice(VIS[2], F, -PAV, PAV, EAVE, damage=.06); cornice(VIS[2], back(-Z), -X, X, EAVE)
for f, a, b in ((F, -PAV, PAV), (back(-Z), -X, X), (east(X), -Z, FRONT), (west(-X), -Z, FRONT), (front(FRONT), PAV, X), (front(FRONT), -X, -PAV)): slab(P, f, (a, -.5, -.055), (b, .24, .05), STONE)
# ---- roofs and gables
R = VIS[2]; rise = lambda x, half, base: base + (half + .5 - abs(x)) * PITCH; ridge = rise(0, X, EAVE)
S = math.hypot(1, PITCH)
def slope(s, half, base, w=0.): return lambda u, v, k: (s * v / S, rise(v / S, half, base) + .10 - (k + w) * 1.0, u)
eave = (X + .5) * S; tw = TW * S
HOLE = [(-6.2, 3.4, 2.1, 1.7), (-1.0, 7.6, 1.0, .9)]
def blob(u, v, a, b, n=22): return [(u + a * U(.78, 1.12) * math.cos(t), v + b * U(.75, 1.15) * math.sin(t)) for t in np.linspace(0, 2 * math.pi, n, endpoint=False)]
for s in (-1, 1):
    line = [(-Z - .5, 0), (CZ - TW, 0), (CZ - TW, tw), (FRONT + .48, tw), (FRONT + .48, eave), (-Z - .5, eave)]; holes = [blob(*h) for h in (HOLE if s > 0 else [(1.2, 6.4, 1.5, 1.2), (-10.2, 5.2, .8, .8)])]
    for q in (R, COL): plate(q, line, holes, slope(s, X, EAVE), .16, (ROOF, RAW, RAW))
    for z in np.arange(-Z + .2, FRONT, 1.05):  # rafters, seen through the holes from below
        lo = tw + .1 if z > CZ - TW - .1 else .0; a = slope(s, X, EAVE)(z, lo, .27); b = slope(s, X, EAVE)(z, eave - .6, .27)
        hit = any(abs(z - h[0]) < h[2] * .9 for h in (HOLE if s > 0 else [])); mid = [tuple(a[i] + (b[i] - a[i]) * t for i in range(3)) for t in (.16, .48)]
        if hit and rng.random() < .75: beam(R, a, mid[0], .09, .2, RAW); beam(R, mid[1], b, .09, .2, RAW)
        else: beam(R, a, b, .09, .2, RAW)
    line = [(FRONT + .06, 0), (Z + .48, 0), (Z + .48, (PAV + .5) * S), (FRONT + .06, (PAV + .5) * S)]; plate(R, line, [], slope(s, PAV, EAVE), .16, (ROOF, RAW, RAW)); plate(COL, line, [], slope(s, PAV, EAVE), .16, (ROOF, RAW, RAW))
def gable(f, half, out=.42, windows=(), cut=0.):
    """The triangle under a roof's end, with its sloping cornice and dentils."""
    a = half; line = [(-a, EAVE), (a, EAVE), (a, rise(a, half, EAVE) - .1)] + ([(cut, rise(cut, half, EAVE) - .1), (cut, EAVE + .02), (-cut, EAVE + .02), (-cut, rise(cut, half, EAVE) - .1)] if cut else [(0, rise(0, half, EAVE) - .1)]) + [(-a, rise(a, half, EAVE) - .1)]
    plates = [line] if not cut else [[(cut, EAVE + .01), (a, EAVE + .01), (a, rise(a, half, EAVE) - .1), (cut, rise(cut, half, EAVE) - .1)], [(-a, EAVE + .01), (-cut, EAVE + .01), (-cut, rise(cut, half, EAVE) - .1), (-a, rise(a, half, EAVE) - .1)]]
    for l in plates:
        for q in (R, COL): plate(q, l, [w[0] for w in windows], f, T, (SIDING, RAW, [RAW] + [TRIM] * len(windows)))
    for o, style in windows: window(R, f, o, style)
    for s in (-1, 1):
        e = lambda x, dy, w: f(s * x, rise(x, half, EAVE) + dy, w)
        beam(R, e(half + .5, .0, -.22), e(cut, .0, -.22), .52, .16, TRIM); beam(R, e(half - .1, -.24, -.08), e(cut, -.24, -.08), .18, .30, TRIM)
        for x in np.arange(cut + .15, half - .3, .26):
            if rng.random() < .93: beam(FINE, e(x, -.15, -.26), e(x + .12, -.15, -.26), .12, .13, TRIM)
half_fan = [(-.75, 10.35)] + [(-.75 * math.cos(t), 10.35 + .55 * math.sin(t)) for t in np.linspace(0, math.pi, 11)][1:-1] + [(.75, 10.35)]
gable(F, PAV, windows=[(arch(0, 10.25, .68, 10.95), "")]); gable(front(FRONT), X, cut=TW); gable(back(-Z), X, windows=[(arch(0, 10.6, .7, 12.1), "")])
c = (7.0, -8.6); y = rise(7.4, X, EAVE) - .4; box(R, (c[0] - .5, y, c[1] - .42), (c[0] + .5, 13.0, c[1] + .42), BRICK, True)
for i in range(30): x, z = c[0] + U(-.45, .4), c[1] + U(-.38, .34); h = .075 * int(rng.integers(1, 6)) * (1 if x < c[0] + .1 else .4); box(R, (x, 13., z), (x + .2, 13. + h, z + .1), BRICK)
# ---- floors and ceilings
def well_hole(): q = [(W, -W), (-W, -W), (-W, W), (W - D, W), (W - D, W - D), (W, W - D)]; return [(x * .985, WZ + z * .985) for x, z in q]
def floor(k, line, holes, thick, kinds, part): [plate(q, line, holes, lambda u, v, w: (u, k * H - w, v), thick, kinds) for q in (part, COL)]
i_, j_, p_ = X - T, FRONT - T, PAV - T
TEE = [(-X + .1, -Z + .1), (X - .1, -Z + .1), (X - .1, FRONT - .1), (PAV - .1, FRONT - .1), (PAV - .1, Z - .1), (-PAV + .1, Z - .1), (-PAV + .1, FRONT - .1), (-X + .1, FRONT - .1)]
floor(0, TEE, [], .7, (MARBLE, STONE, STONE), P); EDGE = 2.3; ALTAR = -9.6  # where the loft ends; where the wall in front of the altar stands
floor(1, [(-i_, EDGE), (i_, EDGE), (i_, j_), (p_, j_), (p_, Z - T), (-p_, Z - T), (-p_, j_), (-i_, j_)], [well_hole()], T, (PLANK, PLASTER, RAW), VIS[1])
q = TW - .1
for k in (2, 3, 4): floor(k, [(-q, CZ - q), (q, CZ - q), (q, CZ + q), (-q, CZ + q)], [well_hole()], T, (PLANK, PLASTER, RAW), VIS[3])
plate(R, [(-p_, j_ - .1), (p_, j_ - .1), (p_, Z - T), (-p_, Z - T)], [], lambda u, v, w: (u, EAVE - .02 - w, v), .25, (RAW, PLASTER, PLASTER))
# ---- stairs: four short flights round a closed core, in a shaft with a door on every floor
def flight(i, a, b):
    L = 2 * W - 2 * D; q = L / 2; r = [((q, q - b * L), (W, q - a * L)), ((q - b * L, -W), (q - a * L, -q)), ((-W, -q + a * L), (-q, -q + b * L)), ((-q + a * L, q), (-q + b * L, W))][i]; return r[0][0], WZ + r[0][1], r[1][0], WZ + r[1][1]
def corner(i): q = W - D / 2; a, b = [(q, q), (q, -q), (-q, -q), (-q, q)][i]; return a - D / 2, WZ + b - D / 2, a + D / 2, WZ + b + D / 2
part_of = [0, 1, 3, 3, 4]; CORE = W - D
for k in range(LEVELS - 1):
    p = VIS[part_of[k]]; y0 = k * H; up = H / 4; n = 6
    for i in range(4):
        if i: a = corner(i); box(p, (a[0], y0 + i * up - .22, a[1]), (a[2], y0 + i * up - .004, a[3]), PLANK, True)
        for j in range(n):
            r_ = flight(i, j / n, (j + 1) / n); y = y0 + i * up + (j + 1) * up / n; nose = [(0, 0, 0, .035), (0, 0, .035, 0), (0, -.035, 0, 0), (-.035, 0, 0, 0)][i]
            box(p, (r_[0] + nose[0], y - .045, r_[1] + nose[1]), (r_[2] + nose[2], y - (.004 if j < n - 1 else .012), r_[3] + nose[3]), WALNUT if rng.random() < .93 else RAW); box(p, (r_[0] + .006, y - up / n - .10, r_[1] + .006), (r_[2] - .006, y - .05, r_[3] - .006), TRIM)
        r_ = flight(i, 0, 1); lo = [("z", 1), ("x", 1), ("z", 0), ("x", -1)][i]; pts = []
        for a, b in ((r_[0], r_[1]), (r_[2], r_[1]), (r_[2], r_[3]), (r_[0], r_[3])):
            t = (r_[3] - b) / (r_[3] - r_[1]) if lo[0] == "z" else (a - r_[0]) / (r_[2] - r_[0]); t = t if lo in (("z", 1), ("x", -1)) else 1 - t; pts += [(a, y0 + (i + t) * up - .30, b), (a, y0 + (i + t) * up + .02, b)]
        solid(COL, pts, [(0, 2, 4, 6), (1, 3, 5, 7), (0, 1, 3, 2), (2, 3, 5, 4), (4, 5, 7, 6), (6, 7, 1, 0)], [RAW] * 6)
        # the ceiling under the next turn is boarded in, and a rail runs up along the outer wall
        under = [tuple(Vector(q_) - Vector((0, .02, 0))) for q_ in pts[::2]]; solid(p, under + [(x, y - .03, z) for x, y, z in under], [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], [PLASTER] * 6)
        m = W - .09; a, b = [((m, CORE), (m, -CORE)), ((CORE, -m), (-CORE, -m)), ((-m, -CORE), (-m, CORE)), ((-CORE, m), (CORE, m))][i]
        if rng.random() < .85: beam(p, (a[0], y0 + i * up + 1.0, WZ + a[1]), (b[0], y0 + (i + 1) * up + 1.0, WZ + b[1]), .05, .07, WALNUT)
    # the core
    top_ = y0 + H if k < LEVELS - 2 else y0 + H + .96
    box(p, (-CORE, y0 - (0 if k else .05), WZ - CORE), (CORE, top_, WZ + CORE), PLASTER, True)
box(VIS[4], (-CORE - .06, (LEVELS - 1) * H + .96, WZ - CORE - .06), (CORE + .06, (LEVELS - 1) * H + 1.04, WZ + CORE + .06), WALNUT, True)
a = corner(0); y = (LEVELS - 1) * H; beam(VIS[4], (a[0], y + .95, a[1]), (a[2], y + .95, a[1]), .07, .07, WALNUT); [beam(VIS[4], (x, y, a[1]), (x, y + .95, a[1]), .04, .04, TRIM) for x in np.linspace(a[0] + .1, a[2] - .1, 6)]; box(RAIL, (a[0], y, a[1] - .05), (a[2], y + 1.7, a[1]), RAW)
lift = lambda f, y: lambda u, v, w: f(u, v + y, w)
for k in range(LEVELS):
    p = VIS[part_of[k]]; low = k == LEVELS - 1; hi = H - T - .01 if not low else 1.0; m = W + .1; y = k * H; kind = (PLASTER, PLASTER, RAW) if not low else (TRIM, TRIM, TRIM); th = .18; fz = WZ + m + .09
    for s_ in (1, -1): wall(p, lift((east if s_ > 0 else west)(s_ * (m + .09)), y), WZ - W - .02, fz - th - .003, 0, hi, blasts=[torn(WZ - .3, 1.5, .45, 2.7)] if k == 3 and s_ > 0 else [], thick=th, kinds=kind)
    a, b = (-TW + .05, TW - .05) if k < 2 else (-m - .09, m + .09); door = rect((CORE + W) / 2, 0, D / 2 - .04, 2.45); f = lift(front(fz), y)
    if low:
        wall(p, f, a, CORE, 0, hi, thick=th, kinds=kind); slab(p, f, (a - .03, hi, -.04), (CORE + .05, hi + .07, th + .04), WALNUT); slab(p, f, (CORE - .14, 0, -.05), (CORE + .02, hi + .16, th + .05), WALNUT)
        for s_ in (1, -1): slab(p, (east if s_ > 0 else west)(s_ * (m + .09)), (WZ - W, y + hi, -.04), (fz - .24, y + hi + .07, th + .04), WALNUT)
        SOLID[k].append([-m, fz - th, CORE, fz])
    else:
        wall(p, f, a, b, 0, hi, doors=[door], blasts=[torn(-1.0, 1.4, .5, 2.5)] if k == 3 else [], thick=th, kinds=kind); SOLID[k] += [[a, fz - th, CORE, fz], [W, fz - th, b, fz]]
    c = corner(0); SOLID[k] += [[m - .09, WZ - W, m + .09, WZ + m], [-m - .09, WZ - W, -m + .09, WZ + m], [-W, WZ - W, W, c[1]], [-W, c[1], c[0], WZ + W]]
fz = WZ + W + .19; bz = CZ - TW - .03
for k in (0, 1):  # seen from the nave the shaft is one plain block, as wide as the tower
    SOLID[k] += [[-TW, bz, TW, bz + .28], [-TW, bz, -TW + .2, fz], [TW - .2, bz, TW, fz]]
wall(VIS[0], back(bz), -TW - .03, TW + .03, 0, 12.96, thick=.24, kinds=(PLASTER, PLASTER, RAW), top=[(TW + .03, 11.9), (0, 13.2), (-TW - .03, 11.9)])
for s_ in (1, -1):
    f = (east if s_ > 0 else west)(s_ * (TW + .03)); line = [(bz + .24, 0), (fz - .004, 0), (fz - .004, 9.25), (j_ - .02, 9.25), (j_ - .02, 11.9), (bz + .24, 11.9)]
    for q in (VIS[0], COL): plate(q, line, [], f, .10, (PLASTER, RAW, RAW))
# ---- the tower
p = VIS[3]; y0, y1 = 9.31, 4 * H; SHOP = 3 * H; DZ = 9.75
def tower_side(k):
    return [(front(CZ + TW), 0.), (east(TW), CZ), (back(CZ - TW), 0.), (west(-TW), CZ)][k]
for k in range(4):
    f, m = tower_side(k); L = TW if k % 2 == 0 else TW - TT
    ws = [(arch(m, SHOP + .95, .62, SHOP + 3.55), ""), (rect(m - 1.18, SHOP + .95, .34, SHOP + 2.75), ""), (rect(m + 1.18, SHOP + .95, .34, SHOP + 2.75), "")]
    if k == 1: ws = ws[:2]
    if k % 2:  # in two pieces, so that the upper one can have a doorway onto the landing of the iron stair outside
        if k == 3: ws = ws[:2] if DZ > m else ws
        wall(p, f, m - L, m + L, y0, SHOP, [], [], [torn(m - .6, 12.7, .7, 14.0)] if k == 3 else [], thick=TT, kinds=(SIDING, PLASTER, RAW))
        wall(p, f, m - L, m + L, SHOP, y1 - .012, ws, [rect(DZ, SHOP, .66, SHOP + 2.35)] if k == 3 else [], [torn(DZ, SHOP, .86, SHOP + 2.9)] if k == 1 else [], thick=TT, kinds=(SIDING, PLASTER, RAW))
    else: wall(p, f, m - L, m + L, y0, y1 - .012, ws, [], [torn(2.35, 12.55, .55, 14.0)] if k == 0 else [], thick=TT, kinds=(SIDING, PLASTER, RAW))
    for s in (-1, 1):
        u = m + s * (TW + .05); slab(p, f, (min(u, u - s * .55), 11.0 if k != 2 else 10.5, -.05), (max(u, u - s * .55), y1 - .6, .02), TRIM); slab(p, f, (m + min(s * .72, s * 1.66), SHOP + 2.88, -.14), (m + max(s * .72, s * 1.66), SHOP + 3.04, .02), TRIM)
    cornice(p, f, m - TW, m + TW, y1, dent=False, out=.40, damage=.10); box_ = (m - TW, SHOP, .02), (m + TW, SHOP + 4, .05); 
    if k % 2: slab(RAIL, f, (m - TW, SHOP, .02), (DZ - .62, SHOP + 4, .05), RAW); slab(RAIL, f, (DZ + .62, SHOP, .02), (m + TW, SHOP + 4, .05), RAW)
    else: slab(RAIL, f, *box_, RAW)
    # the balustrade
    g = lambda u, v, w, f=f: f(u, v + y1, w - .02); gone = {0: (1.5, 2.9), 1: (CZ - 2.6, CZ - 1.7)}.get(k, (9, 9)); pb = VIS[4]
    for u in (m - TW + .16, m, m + TW - .16): slab(pb, g, (u - .15, 0, .0), (u + .15, 1.10, .30), TRIM, True); slab(pb, g, (u - .19, 1.10, -.04), (u + .19, 1.17, .34), TRIM)
    for a, b in ((m - TW + .3, m - .15), (m + .15, m + TW - .3)):
        for lo, hi, w0, w1 in ((.08, .17, .07, .23), (.88, 1.0, .04, .26)):
            cuts = [(a, b)] if not a < gone[0] < b else [(a, gone[0]), (gone[1], b)]
            for e, h in cuts: slab(pb, g, (e, lo, w0), (h, hi, w1), TRIM, True)
        for u in np.arange(a + .1, b - .05, .19):
            if not gone[0] < u < gone[1] and rng.random() < .93: slab(pb, g, (u - .035, .17, .115), (u + .035, .88, .185), TRIM, True); slab(pb, g, (u - .05, .35, .10), (u + .05, .55, .20), TRIM)
    slab(RAIL, g, (m - TW, 0, .02), (m + TW, 1.25, .08), RAW)
i = TW - TT
for k in (2, 3, 4):
    if k == 3: SOLID[k] += [[-TW - .2, CZ + i, TW + .2, CZ + TW + .2], [-TW - .2, CZ - TW - .2, TW + .2, CZ - i]] + [[min(s * i, s * (TW + .2)), a, max(s * i, s * (TW + .2)), b] for s in (-1, 1) for a, b in ((CZ - TW, DZ - .66), (DZ + .66, CZ + TW))]; continue
    d = i if k < 4 else TW - .3; SOLID[k] += [[-TW - .2, CZ + d, TW + .2, CZ + TW + .2], [-TW - .2, CZ - TW - .2, TW + .2, CZ - d], [d, CZ - TW, TW + .2, CZ + TW], [-TW - .2, CZ - TW, -d, CZ + TW]]
# ---- iron ladders up both long walls, and an iron stair from the roof into the tower (user, 31 Dec 2026: so zombies can follow by the roof)
LZ = 3.; ROOF_Y = EAVE + .10; STAIR = ((5.2, 12.0), (9.0, SHOP))
def ladders():  # a function, so that its names touch nothing else here
    q_ = VIS[2]
    for s in (-1, 1):
        x0 = X + .74
        for d in (-1, 1):
            rod(q_, [(s * x0, -.05, LZ + d * .25), (s * x0, ROOF_Y - .15, LZ + d * .25), (s * x0, ROOF_Y + .15, LZ + d * .36), (s * x0, ROOF_Y + 1.0, LZ + d * .36), (s * (x0 - .12), ROOF_Y + 1.14, LZ + d * .36), (s * (x0 - .75), ROOF_Y + 1.14, LZ + d * .36), (s * (x0 - .87), ROOF_Y + 1.02, LZ + d * .36), (s * (x0 - .87), ROOF_Y + .2, LZ + d * .36)], .026, IRON, 6)
            for y in (.9, 3.3, 5.7, 8.1): rod(q_, [(s * x0, y, LZ + d * .25), (s * (X - .02), y - .05, LZ + d * .25)], .017, IRON, 4)
        for i_ in range(1, 33): rod(q_, [(s * x0, i_ * .3, LZ - .25), (s * (x0 + (.03 if i_ in (9, 22) else 0)), i_ * .3 - (.05 if i_ in (9, 22) else 0), LZ), (s * x0, i_ * .3, LZ + .25)], .015, IRON, 5)
        (za, ya), (zb, yb) = STAIR; at = lambda x, t, dy=0.: (s * x, ya + (yb - ya) * t + dy, za + (zb - za) * t)
        for x in (3.86, 4.96): beam(q_, at(x, 0, -.14), at(x, 1, -.14), .05, .20, IRON)
        for i_ in range(1, 13): t = (i_ - .5) / 12; c = at(4.41, t, .02); box(q_, (c[0] - .55, c[1] - .035, c[2] - .15), (c[0] + .55, c[1], c[2] + .15), IRON)
        box(q_, (s * 4.37 - .63, SHOP - .06, zb), (s * 4.37 + .63, SHOP - .012, zb + 1.45), IRON)
        for z in (zb + .15, zb + 1.35): rod(q_, [(s * 4.95, SHOP - .06, z), (s * 3.76, SHOP - 1.15, z)], .03, IRON, 5)
        for h in (.52, 1.0): rod(q_, [at(4.97, 0, h), at(4.97, 1, h), (s * 4.97, SHOP + h, zb + 1.42), (s * 3.8, SHOP + h, zb + 1.42)], .022, IRON, 5)
        for a, b in [(at(4.97, t, -.1), at(4.97, t, 1.0)) for t in (.02, .34, .67)] + [((s * 4.97, SHOP - .05, z), (s * 4.97, SHOP + 1.0, z)) for z in (zb + .05, zb + 1.42)]: rod(q_, [a, b], .02, IRON, 5)
        line = [(za, ya - .12), (za, ya), (zb, SHOP), (zb + 1.45, SHOP), (zb + 1.45, SHOP - .12), (zb, SHOP - .12)]; n = 6  # ramp and landing in one piece: at a seam the feet catch
        solid(METAL, [(x, y, z) for x in sorted((s * 3.64, s * 5.0)) for z, y in line], [(0, 1, 2, 5), (5, 2, 3, 4), (6, 11, 8, 7), (11, 10, 9, 8)] + [(j, (j + 1) % n, (j + 1) % n + n, j + n) for j in range(n)], [IRON] * 10)
        solid(RAIL, [(x, y + d, z) for x in sorted((s * 5.0, s * 5.04)) for y, z in ((ya, za), (yb, zb)) for d in (-.3, 1.3)], [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)], [RAW] * 6)
        lo, hi = sorted((s * 5.0, s * 5.04)); box(RAIL, (lo, SHOP - .1, zb), (hi, SHOP + 1.3, zb + 1.5), RAW); lo, hi = sorted((s * 3.72, s * 5.04)); box(RAIL, (lo, SHOP - .1, zb + 1.45), (hi, SHOP + 1.3, zb + 1.49), RAW)
        lo, hi = sorted((s * TW, s * 6.8)); box(RAIL, (lo, 10.4, FRONT + .40), (hi, 14.6, FRONT + .45), RAW)  # nobody steps down onto the porch roof: zombies could not follow
ladders()
# ---- the open belfry and the lantern: eight sides
p = VIS[4]; TAN = math.tan(math.pi / 8)
def side8(i, d):
    a = i * math.pi / 4; n, t = (math.sin(a), math.cos(a)), (math.cos(a), -math.sin(a)); return lambda u, v, w: (n[0] * (d - w) + t[0] * u, v, CZ + n[1] * (d - w) + t[1] * u)
def ring8(d0, d1, y0, y1, kind=TRIM, skip=(), col=False):
    for i in range(8):
        if i in skip: continue
        f = side8(i, 0); q = [f(s * d * TAN, y, -d) for y in (y0, y1) for d, s in ((d0, -1), (d0, 1), (d1, 1), (d1, -1))]
        for r in ([p, COL] if col else [p]): solid(r, q, [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], [kind] * 6)
B4 = 4 * H; d8 = 3.62; hs = d8 * TAN; LOST = 3  # the post between sides 3 and 4, at the back, was shot away
for i in range(8):
    f = side8(i, d8); hw = hs - .17; spring = B4 + 2.75; a_, b_ = -hw, hw
    line = [(a_, B4)] + [(-hw * math.cos(t), spring + hw * .92 * math.sin(t)) for t in np.linspace(0, math.pi, 13)] + [(b_, B4)]
    if i == LOST: line = line[:-1] + [(b_, spring + .1), (b_ + .06, spring - .5), (hs - .03, spring - .3)]; line = [(-hs, B4)] + line + [(hs, spring - .2)]
    elif i == LOST + 1: line = [(-hs, spring - .2), (-hs + .03, spring - .35), (a_ - .05, spring - .6), (a_, spring + .1)] + line[1:] + [(hs, B4)]
    else: line = [(-hs, B4)] + line + [(hs, B4)]
    for q in (p, COL): plate(q, line + [(hs, B4 + 4.3), (-hs, B4 + 4.3)], [], f, .24, (TRIM,) * 3)
    for s in (-1, 1):  # caps and feet of the posts
        if (i, s) in ((LOST, 1), (LOST + 1, -1)): continue
        u = s * (hs - .085); slab(p, f, (u - .12, B4, -.05), (u + .12, B4 + .22, .28), TRIM); slab(p, f, (u - .13, spring - .12, -.05), (u + .13, spring, .28), TRIM)
f = side8(LOST, d8); beam(p, f(hs, B4, .12), f(hs - .03, B4 + .55, .10), .2, .2, TRIM); beam(p, f(hs - .5, B4 + .1, .7), f(hs - 1.5, B4 + .13, 1.0), .16, .16, TRIM)
y = B4 + 4.3; ring8(d8 - .5, d8 + .06, y - .32, y - .12); ring8(d8 - .4, d8 + .36, y - .12, y + .10, skip=(1,)); ring8(d8 - .4, d8 + .46, y + .10, y + .20, skip=(1,)); ring8(0, d8 + .30, y + .2, y + .3, ROOF, col=True); ring8(0, d8 - .1, y - .3, y - .22, RAW)
for i in range(8):
    f = side8(i, d8)
    for u in np.arange(-hs + .05, hs - .05, .24):
        if rng.random() < .92 and i != 1: slab(FINE, f, (u, y - .24, -.20), (u + .12, y - .12, -.05), TRIM)
    if i % 2: c = f(-hs, y + .3, -.15); chunk(p, (c[0], y + .42, c[2]), .16, IRON)
L0 = y + .3; d9 = 2.8; h9 = d9 * TAN
for i in range(8):
    f = side8(i, d9); blast = i == 1; o = oval(0, L0 + 2.0, .50, .92)
    for q in (p, COL): plate(q, [(-h9, L0), (h9, L0), (h9, L0 + 3.7), (-h9, L0 + 3.7)], [torn(.08, L0 + 1.0, .72, L0 + 2.9)] if blast else [o], f, .16, (TRIM, RAW, RAW))
    if blast: wreck(p, f, torn(.08, L0 + 1.0, .72, L0 + 2.9), .16, False)
    else: window(p, f, o, "oval")
    for s in (-1, 1): slab(p, f, (min(s * h9, s * (h9 - .2)), L0, -.07), (max(s * h9, s * (h9 - .2)), L0 + 3.55, .01), TRIM)
    slab(p, f, (-h9, L0, -.09), (h9, L0 + .30, .01), TRIM)
y = L0 + 3.7; ring8(d9 - .3, d9 + .12, y - .22, y - .02); ring8(d9 - .3, d9 + .34, y - .02, y + .14); ring8(0, d9 + .28, y + .14, y + .22, ROOF)
prof = [(2.42, 0), (2.42, .75), (2.27, 1.2), (1.88, 1.7), (1.25, 2.1), (.6, 2.35), (.16, 2.45), (.10, 2.8)]; n = 24; pts = [(r * math.sin(a), y + .2 + v, CZ + r * math.cos(a)) for r, v in prof for a in np.linspace(0, 2 * math.pi, n, endpoint=False)]
solid(p, pts, [(i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j) for i in range(len(prof) - 1) for j in range(n)] + [tuple(range(n)), tuple(range(len(pts) - n, len(pts)))], [TRIM] * ((len(prof) - 1) * n + 2))
top = y + 3.0; prof = [(.40 * math.sin(t), -.40 * math.cos(t)) for t in np.linspace(.15, math.pi - .15, 9)]; n = 14; pts = [(r * math.sin(a), top + .35 + v, CZ + r * math.cos(a)) for r, v in prof for a in np.linspace(0, 2 * math.pi, n, endpoint=False)]
solid(p, pts, [(i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j) for i in range(8) for j in range(n)] + [tuple(range(n)), tuple(range(8 * n, 9 * n))], [IRON] * (8 * n + 2))
v = lambda x, h, z=0.: (x + h * .10, top + .7 + h, CZ + z)  # the weathervane, bent by a hit
rod(p, [v(0, 0), v(0, 1.2), v(.05, 2.4)], .035, IRON, 6); rod(p, [v(-.95, 1.55), v(.95, 1.55)], .028, IRON, 5); rod(p, [v(0, 1.0, -.6), v(0, 1.0, .6)], .024, IRON, 5); rod(p, [v(-.6, 1.0), v(.6, 1.0)], .024, IRON, 5)
for s in (-1, 1): rod(p, [v(s * .15, 1.55), v(s * .35, 1.85), v(s * .6, 1.85), v(s * .7, 1.62)], .02, IRON, 4); rod(p, [v(s * .15, 1.55), v(s * .35, 1.27), v(s * .6, 1.25), v(s * .7, 1.5)], .02, IRON, 4)
solid(p, [v(.95, 1.72, -.012), v(1.3, 1.55, -.012), v(.95, 1.38, -.012), v(.95, 1.72, .012), v(1.3, 1.55, .012), v(.95, 1.38, .012)], [(0, 1, 2), (3, 4, 5), (0, 1, 4, 3), (1, 2, 5, 4), (2, 0, 3, 5)], [IRON] * 5)
# the bell, over the middle of the stairs; it rings when shot
y = B4 + 2.3; prof = [(.70, 0), (.66, .08), (.50, .32), (.42, .62), (.36, .85), (.20, .98), (.05, 1.02)]; n = 20; pts = [(r * math.sin(a), y + h, CZ + r * math.cos(a)) for r, h in prof for a in np.linspace(0, 2 * math.pi, n, endpoint=False)]; fs = [(i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j) for i in range(6) for j in range(n)] + [tuple(range(n)), tuple(range(6 * n, 7 * n))]
for q in (p, METAL): solid(q, pts, fs, [IRON] * len(fs))
beam(p, (-d8 + .1, y + 1.15, CZ), (d8 - .1, y + 1.15, CZ), .2, .24, RAW)
# ---- inside, after the photo of it whole: vault, marble, stained glass, gold behind the altar, dark pews
N = VIS[0]; G = VIS[1]
VAULT = [(9.72, 8.5), (9.35, 9.0), (8.6, 9.55), (7.5, 10.0), (6.0, 10.6), (4.0, 11.38), (2.0, 12.15), (0., 12.85)]
def vault(x): x = abs(x); return float(np.interp(-x, [-a for a, _ in VAULT], [b for _, b in VAULT]))
def shell(p, nu, nv, at, gone, thick, kinds):
    """A bent sheet of small squares, with torn holes where gone(u, v) says so. at(u, v, w) gives the point, u and v from 0 to 1."""
    P_ = {}; pts = []; faces = []; ks = []; keep = np.array([[not gone((i + .5) / nu, (j + .5) / nv) for j in range(nv)] for i in range(nu)])
    def pt(i, j, w):
        if (i, j, w) not in P_:
            full = all(0 <= a < nu and 0 <= b < nv and keep[a, b] for a in (i - 1, i) for b in (j - 1, j)) or i in (0, nu) or j in (0, nv); r1 = np.random.default_rng(i * 1000 + j); d = (0, 0) if full else r1.uniform(-.38, .38, 2); P_[i, j, w] = len(pts); pts.append(at((i + d[0]) / nu, (j + d[1]) / nv, w * thick))
        return P_[i, j, w]
    for i in range(nu):
        for j in range(nv):
            if not keep[i, j]: continue
            q = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]; faces.append(tuple(pt(*c, 0) for c in q)); ks.append(kinds[0]); faces.append(tuple(pt(*c, 1) for c in q[::-1])); ks.append(kinds[1])
            for (a, b), (c, d), (e, g) in ((q[0], q[1], (i, j - 1)), (q[1], q[2], (i + 1, j)), (q[2], q[3], (i, j + 1)), (q[3], q[0], (i - 1, j))):
                if not (0 <= e < nu and 0 <= g < nv and keep[e, g]): faces.append((pt(a, b, 0), pt(a, b, 1), pt(c, d, 1), pt(c, d, 0))); ks.append(kinds[1])
    solid(p, pts, faces, ks)
length = [0]
for (a, b), (c, d) in zip(VAULT, VAULT[1:]): length.append(length[-1] + math.hypot(a - c, b - d))
def on_vault(t): t *= length[-1]; return float(np.interp(t, length, [a for a, _ in VAULT])), float(np.interp(t, length, [b for _, b in VAULT]))
z0, z1 = ALTAR + .02, j_ - .04; TORN = {1: [(3.6, -6.0, 2.0), (8.3, -1.0, 1.1), (6.2, 6.2, .8)], -1: [(6.2, 1.2, 1.5), (4.8, -8.4, .8)]}
for s_ in (1, -1):
    def gone(u, v, s_=s_):
        z = z0 + (z1 - z0) * u; x, _ = on_vault(v)
        if z > bz + .1 and x < TW + .03: return True
        return any((x - a)**2 + (z - b)**2 < (r_ * (1 + .22 * math.sin(3 * math.atan2(z - b, x - a) + a) + .12 * math.sin(7 * math.atan2(z - b, x - a))))**2 for a, b, r_ in TORN[s_])
    def place(u, v, w, s_=s_): x, y = on_vault(v); return (s_ * x, y + w, z0 + (z1 - z0) * u)
    shell(R, 72, 38, place, gone, .05, (SKY, RAW))
    for z in (-9.42, -5.0, -1.0, 3.0, 7.0, 10.5):  # cream ribs, springing from brackets on the walls
        n = 12; lost = lambda x: (z > bz and x < TW + .1) or any((x - a)**2 + (z - b)**2 < (r_ * .95)**2 for a, b, r_ in TORN[s_])
        for i in range(n):
            (a, b), (c, d) = on_vault(i / n), on_vault((i + 1) / n)
            if not lost((a + c) / 2): beam(R, (s_ * a, b - .04, z), (s_ * c, d - .04, z), .40, .20, TRIM); beam(R, (s_ * a, b - .16, z), (s_ * c, d - .16, z), .20, .12, TRIM)
        if z < 10: box(R, (s_ * 9.72, 7.9, z - .16), (s_ * 9.45, 8.6, z + .16), TRIM); box(R, (s_ * 9.72, 7.68, z - .10), (s_ * 9.58, 7.92, z + .10), TRIM)
    x = [a for a, _ in VAULT if a > TW + .1]; line = [(TW + .02, 9.2), (9.72, 9.2)] + [(a, vault(a) + .06) for a in x if vault(a) > 9.3] + [(TW + .02, vault(TW) + .06)]; plate(R, line, [], lambda u, v, w: (s_ * u, v, j_ - .05 + w), .06, (PLASTER, RAW, RAW))
    # panelling along the side walls: a rail and a foot, but never across an opening
    f = (east if s_ > 0 else west)(s_ * (X - T)); gaps = [(-4.6, -1.4)] if s_ > 0 else [(-8.5, -5.5), (3.6, 6.6)]; a = ALTAR + .02
    for g0, g1 in gaps + [(j_ - .02, 0)]:
        slab(N, f, (a, 0, -.05), (g0, .20, .02), TRIM); slab(N, f, (a, .92, -.07), (g0, 1.0, .02), TRIM)
        for u in np.arange(a + .12, g0 - .7, .95): slab(FINE, f, (u, .30, -.022), (u + .75, .82, .02), TRIM)
        a = g1
# the wall in front of the altar, its pointed arch, two niches and two doors
AW = front(ALTAR); ARCH = gothic(0, 0, 3.1, 4.7, 9.6); NICHE = [gothic(s_ * 5.35, 1.35, .82, 3.5, 5.2) for s_ in (-1, 1)]; SIDES = [rect(s_ * 8.35, 0, .72, 2.5) for s_ in (-1, 1)]
crown = [(9.72, vault(9.72) + .05)] + [(a, vault(a) + .08) for a, _ in VAULT[1:]] + [(-a, vault(a) + .08) for a, _ in VAULT[::-1][1:]]
wall(N, AW, -9.72, 9.72, 0, 9.6, [], [], [], thick=.28, kinds=(PLASTER, PLASTER, TRIM), top=crown) if False else None
line = [(-9.72, 0)] + [q for n_ in (SIDES[0], ARCH, SIDES[1]) for q in n_] + [(9.72, 0)] + crown; shot = [torn(-7.3, 5.6, .55, 6.9), torn(4.6, 7.6, .7, 8.9)]
for q in (N, COL): plate(q, line, NICHE + shot, AW, .28, (PLASTER, PLASTER, [TRIM] * 3 + [RAW] * 2))
for o in shot: wreck(N, AW, o, .28, False)
def rim(p, f, o, by, out, kind=TRIM, inner_=-.012):
    """A moulding round an outline that stands on its feet."""
    us = [q[0] for q in o]; m = (min(us) + max(us)) / 2; hw = max(us) - m; v0, top_ = o[0][1], max(q[1] for q in o); sp = o[1][1]
    big = gothic(m, v0, hw + by, sp, top_ + by * 1.25); small = gothic(m, v0, hw + inner_, sp, top_ + inner_ * 1.25); plate(p, big + small[::-1], [], lambda u, v, w: f(u, v, w - out), out + .03, (kind,) * 3)
rim(N, AW, ARCH, .34, .10); rim(N, AW, ARCH, .16, .17)
for s_, o in zip((-1, 1), NICHE):  # a gold niche with a statue on its stand, candles in front
    rim(N, AW, o, .16, .09); m = s_ * 5.35; g = lambda u, v, w: AW(u, v, w + .28); plate(N, [(m - .95, 1.2), (m + .95, 1.2), (m + .95, 5.35), (m - .95, 5.35)], [], g, .05, (GILT, RAW, RAW)); plate(N, gothic(m, 4.05, .80, 4.06, 5.18) if False else [(m - .84, 4.2), (m + .84, 4.2), (m + .5, 4.75), (m, 5.2), (m - .5, 4.75)], [], lambda u, v, w: g(u, v, w - .03), .02, (NIGHT, RAW, RAW))
    slab(N, AW, (m - .62, 1.28, -.42), (m + .62, 1.40, .28), TRIM); box(N, (m - .28, 1.4, ALTAR - .22), (m + .28, 2.0, ALTAR + .30), TRIM)
    prof = [(.24, 0), (.27, .05), (.20, .5), (.23, .95), (.25, 1.15), (.12, 1.32), (.07, 1.38)] + ([(.11, 1.46), (.12, 1.56), (.07, 1.68), (.01, 1.70)] if s_ < 0 else [(.05, 1.40)]); n = 14  # the right one lost its head
    pts = [(m + r_ * math.sin(a) * (1 + .10 * math.cos(5 * a) * (h < 1)), 2.0 + h, ALTAR + .04 + r_ * .8 * math.cos(a)) for r_, h in prof for a in np.linspace(0, 2 * math.pi, n, endpoint=False)]; c = len(prof)
    solid(N, pts, [(i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j) for i in range(c - 1) for j in range(n)] + [tuple(range(n)), tuple(range((c - 1) * n, c * n))], [TRIM] * ((c - 1) * n + 2))
    box(N, (m - .8, 0, ALTAR + .02), (m + .8, .92, ALTAR + .62), WALNUT, True); box(N, (m - .86, .92, ALTAR + .02), (m + .86, .98, ALTAR + .68), WALNUT); SOLID[0].append([m - .8, ALTAR, m + .8, ALTAR + .62])
    for i in range(12):
        for j in range(3):
            if rng.random() < .72: x, z = m - .72 + i * .13, ALTAR + .16 + j * .17; box(FINE, (x - .035, .98, z - .035), (x + .035, .98 + U(.05, .13), z + .035), FROST if rng.random() < .8 else STAINED)
for o in SIDES: us = [q[0] for q in o]; big = rect((us[0] + us[-1]) / 2, 0, .72 + .15, 2.65); small = rect((us[0] + us[-1]) / 2, 0, .72 - .012, 2.488); plate(N, big + small[::-1], [], lambda u, v, w: AW(u, v, w - .07), .10, (TRIM,) * 3)
# behind the arch: gold below, night sky above
A0 = -Z + T; HW = 3.5; END = back(A0 + .10)
plate(N, [(-HW - .1, 0), (HW + .1, 0), (HW + .1, 10.4), (-HW - .1, 10.4)], [], END, .08, (RAW, NIGHT, RAW)); box(COL, (-HW, 0, A0), (HW, 10, A0 + .18), RAW)
for m, hw, sp, top_ in ((0, 1.45, 5.0, 7.3), (-2.35, .72, 4.1, 5.7), (2.35, .72, 4.1, 5.7)):
    o = gothic(m, .035, hw, sp, top_); plate(N, o, [], lambda u, v, w: (u, v, A0 + .17 + w), .045, (RAW, GILT, GILT)); big, small = gothic(m, .035, hw + .11, sp, top_ + .15), gothic(m, .035, hw - .012, sp, top_ - .015); plate(N, big + small[::-1], [], lambda u, v, w: (u, v, A0 + .165 + w), .10, (TRIM,) * 3)
for s_ in (1, -1):  # its side walls and pointed ceiling
    f = lambda u, v, w: (s_ * (HW + w), v, u); hole = [torn(-11.2, 2.6, .55, 4.2)] if s_ > 0 else []
    for q in (N, COL): plate(q, [(A0 + .02, 0), (ALTAR - .27, 0), (ALTAR - .27, 4.72), (A0 + .02, 4.72)], hole, f, .14, (PLASTER, PLASTER, RAW))
    SOLID[0].append([min(s_ * HW, s_ * (HW + .14)), A0, max(s_ * HW, s_ * (HW + .14)), ALTAR])
    arc = gothic(0, 4.7, HW, 4.7, 10.0, 12)[1:14]
    def bow(u, v, w, s_=s_): i = v * 12; j = min(int(i), 11); t = i - j; x = arc[j][0] + (arc[j + 1][0] - arc[j][0]) * t; y = arc[j][1] + (arc[j + 1][1] - arc[j][1]) * t; return (s_ * x, y + w, A0 + .1 + (ALTAR - .27 - A0 - .1) * u)
    shell(N, 9, 24, bow, lambda u, v: s_ < 0 and (u - .6)**2 * 7 + (v - .35)**2 * 30 < .5, .05, (SKY, RAW))
    # flat ceilings over the two side rooms
    a, b = sorted((s_ * (HW + .16), s_ * i_)); plate(N, [(a, A0), (b, A0), (b, ALTAR - .287), (a, ALTAR - .287)], [], lambda u, v, w: (u, 5.25 - w, v), .12, (RAW, PLASTER, RAW))
line_at = lambda a, b: SOLID[0].append([a, ALTAR - .28, b, ALTAR])
line_at(-9.7, -9.07); line_at(-7.63, -3.1); line_at(3.1, 7.63); line_at(9.07, 9.7)
# altar on three low steps, the carved white screen behind it, the cross above
def octagon(p, r_, y0, y1, z, kind, col=True): pts = [(r_ * 1.35 * math.sin(a), y, z + r_ * math.cos(a)) for y in (y0, y1) for a in np.arange(8) * math.pi / 4 + math.pi / 8]; [solid(q, pts, [tuple(range(8)), tuple(range(8, 16))] + [(i, (i + 1) % 8, (i + 1) % 8 + 8, i + 8) for i in range(8)], [kind] * 10) for q in ([p, COL] if col else [p])]
AZ = -11.05
octagon(N, 1.42, -.02, .13, AZ, TRIM); octagon(N, 1.18, .12, .26, AZ, TRIM); SOLID[0].append([-1.85, A0, 1.85, AZ + 1.0])
box(N, (-.95, .26, AZ - .32), (.95, 1.18, AZ + .32), TRIM, True); box(N, (-1.1, 1.18, AZ - .42), (1.1, 1.29, AZ + .42), TRIM, True); box(N, (-.32, .5, AZ + .31), (.32, .95, AZ + .345), GILT)
for x in (-.82, .82): rod(N, [(x, .26, AZ + .38), (x, 1.18, AZ + .38)], .055, GILT, 8)
for x in (-.85, -.55, -.25, .3, .6, .9):
    if rng.random() < .75: h = U(.35, .5); rod(FINE, [(x, 1.29, AZ - .1), (x, 1.29 + h, AZ - .1)], .022, GILT, 6); rod(FINE, [(x, 1.29 + h, AZ - .1), (x, 1.29 + h + U(.05, .2), AZ - .1)], .016, FROST, 6)
rod(N, [(1.15, .30, AZ + .5), (1.45, .30, AZ + .2)], .022, GILT, 6)
SZ = A0 + .42
def spire(x, w, y0, y1, tip, z=SZ, d=.17):
    box(N, (x - w, y0, z - d), (x + w, y1, z + d), TRIM); pts = [(x - w, y1, z - d), (x + w, y1, z - d), (x + w, y1, z + d), (x - w, y1, z + d), (x, y1 + tip, z)]; solid(N, pts, [(0, 1, 2, 3), (0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)], [TRIM] * 5)
box(N, (-1.75, 0, SZ - .2), (1.75, 1.5, SZ + .22), TRIM, True); box(N, (-1.85, 1.5, SZ - .2), (1.85, 1.6, SZ + .28), TRIM)
for x, w, h in ((-1.45, .26, 2.75), (-.85, .28, 3.05), (.85, .28, 3.05), (1.45, .26, 2.3)):
    spire(x, w, 1.6, h, .5 if x < 1.4 else .02); o = gothic(x, 1.75, w - .08, h - .45, h - .1, 5); plate(N, o, [], lambda u, v, w_: (u, v, SZ + .19 - w_), .02, (NIGHT, RAW, RAW)) if h > 2.5 else None
    for s_ in (-1, 1): spire(x + s_ * w, .035, 1.6, h + .1, .3, SZ + .12, .035) if h > 2.5 else None
spire(0, .36, 1.6, 3.9, .75); o = gothic(0, 1.8, .25, 3.1, 3.6, 6); plate(N, o, [], lambda u, v, w_: (u, v, SZ + .19 - w_), .02, (GILT, RAW, RAW)); [spire(s_ * .36, .045, 1.6, 4.0, .4, SZ + .12, .045) for s_ in (-1, 1)]
for a, b, w in (((.10, 6.6), (-.10, 8.5), .20), ((-.62, 7.85), (.60, 7.98), .20)): beam(N, (a[0], a[1], A0 + .45), (b[0], b[1], A0 + .45), w, .08, GILT)
rod(N, [(-.1, 8.45, A0 + .45), (-.1, 9.4, A0 + .4)], .012, IRON, 4)
# pews: dark wood, carved ends
END_ = [(-.30, 0), (-.30, .10), (-.20, .16), (-.15, .26), (-.22, .36), (-.31, .42), (-.31, .50), (-.10, .56), (.06, .66), (.10, .82), (.09, .97), (.13, 1.06), (.22, 1.09), (.29, 1.03), (.28, .92), (.27, .5), (.30, .2), (.30, 0)]
def pew(p, k, x0, x1, z, turn=0., state=0):
    """state 0 whole, 1 one end shot away, 2 tipped over backwards."""
    y = k * H; m = (x0 + x1) / 2; e = Euler((1.35 if state == 2 else 0, turn, 0)).to_matrix(); base = Vector((m, y + (.30 if state == 2 else .003), z)); f = lambda u, v, w: tuple(e @ Vector((u - m, v, w)) + base); b = x1 - U(1.0, 2.6) if state == 1 else x1
    slab(p, f, (x0, .43, -.29), (b, .475, .17), WALNUT, True); slab(p, f, (x0, .50, .165), (b, .98, .205), WALNUT, True); slab(p, f, (x0, .97, .13), (b, 1.03, .25), WALNUT); slab(p, f, (x0, .28, -.05), (b, .43, -.02), WALNUT)
    for u in [x0, x1] + ([m] if x1 - x0 > 3 else []):
        if u > b + .05 and rng.random() < .5: continue
        o = END_ if u != m else [(a, min(c, .97)) for a, c in END_ if c < .5 or a > .05]
        plate(p, o if u != m else [(-.24, 0), (-.24, .43), (.19, .43), (.22, 0)], [], lambda w, v, t: f(u + t - .035, v, w), .07, (WALNUT,) * 3)
    if state == 1: [slab(p, f, (b - .05, h, w), (b + U(.1, .5), h + .05, w + .02), RAW, tilt=U(-.15, .15)) for h, w in ((.44, -.2), (.44, 0), (.6, .18), (.8, .18))]
for i, z in enumerate((-6.6, -4.85, -3.1, -1.35, .4, 2.0)):
    for s_ in (-1, 1): a, b = sorted((s_ * 1.3, s_ * 6.5)); q = (i, s_); pew(N, 0, a, b, z, U(-.012, .012) if q not in ((1, 1), (4, -1)) else .10 * s_, 1 if q in ((1, 1), (3, -1), (5, 1)) else 2 if q in ((2, 1),) else 0); SOLID[0].append([a, z - .30, b, z + .28])
for s_ in (-1, 1):
    for z in (5.4, 7.2): a, b = sorted((s_ * 5.2, s_ * 8.9)); pew(G, 1, a, b, z, U(-.03, .03), int(s_ > 0 and z > 6)); SOLID[1].append([a, z - .30, b, z + .28])
# the loft's front, its beams, and the panel along the tower block
f = lambda u, v, w: (u, v + H, EDGE - .06 + w); wall(G, f, -9.72, 9.72, -.42, 1.0, blasts=[torn(4.4, .12, 1.0, .9)], thick=.13, kinds=(TRIM, TRIM, RAW)); SOLID[1].append([-9.7, EDGE - .06, 9.7, EDGE + .08])
for a, b in ((-9.72, 3.2), (5.6, 9.72)):
    slab(G, f, (a, 1.0, -.07), (b, 1.08, .20), WALNUT); slab(G, f, (a, -.50, -.05), (b, -.30, .02), TRIM)
    for u in np.arange(a + .15, b - .8, 1.0): slab(FINE, f, (u, -.12, -.025), (u + .8, .82, .01), TRIM)
for s_ in (-1, 1):
    for x in (5.2, 7.7): box(G, (s_ * x - .13, H - T - .30, EDGE + .10), (s_ * x + .13, H - T + .02, j_ + .01), WALNUT)
# the wall under the loft and the organ above it, both on the tower block
f = back(bz); m_ = TW + .02
for u0, u1 in ((-m_, m_),):
    slab(N, f, (u0, 0, -.05), (u1, .22, .02), TRIM); slab(N, f, (u0, .92, -.07), (u1, 1.0, .02), TRIM); slab(N, f, (u0, 3.72, -.06), (u1, 3.86, .02), TRIM)
    for u in np.linspace(u0 + .12, u1 - .98, 7): slab(FINE, f, (u, .30, -.022), (u + .84, .84, .02), TRIM)
for m, hw, top_ in ((0, .95, 3.45), (-2.35, .62, 3.1), (2.35, .62, 3.1)):
    big, small = gothic(m, 1.15, hw + .12, 2.3, top_ + .15), gothic(m, 1.15, hw - .012, 2.3, top_ - .015); plate(N, big + small[::-1], [], lambda u, v, w: f(u, v, w - .07), .10, (TRIM,) * 3); plate(N, gothic(m, 1.15, hw, 2.3, top_), [], lambda u, v, w: f(u, v, w - .02), .03, (NIGHT if m else GILT, RAW, RAW))
g = lambda u, v, w: f(u, v + H, w); slab(G, g, (-2.6, 0, -.52), (2.6, 1.15, .02), WALNUT, True); slab(G, g, (-2.7, 1.15, -.58), (2.7, 1.25, .02), WALNUT); SOLID[1].append([-2.6, bz - .52, 2.6, bz])
for i in range(21):
    x = -2.3 + i * .23; h = 2.1 + 1.3 * abs(math.cos(i * math.pi / 10)); lean = U(-.02, .02)
    if rng.random() < .82: q = g(x, 0, -.30); rod(G, [(q[0], q[1] + 1.2, q[2]), (q[0] + lean, q[1] + 1.2 + h, q[2])], .085, GILT, 8)
for x in (-2.52, 2.52): slab(G, g, (x - .09, 1.2, -.45), (x + .09, 3.9, .02), WALNUT)
slab(G, g, (-2.62, 2.3, -.44), (2.62, 2.42, -.40), WALNUT)
# iron lanterns on long chains; one came down
def lantern(x, y, z, lean=0.):
    r_ = .30; h = 1.25; e = Euler((lean, 0, lean * .4)).to_matrix(); at = lambda a, v, w: tuple(e @ Vector((w * math.sin(a), v, w * math.cos(a))) + Vector((x, y, z))); A = np.arange(7) * math.pi / 3
    for a, b in zip(A, A[1:]):
        if rng.random() < .7: q = [at(a, .1, r_ * .90), at(b, .1, r_ * .90), at(b, h, r_ * .90), at(a, h, r_ * .90)]; solid(R, q + [tuple(Vector(c) * .999 + Vector((x, y + .6, z)) * .001) for c in q], [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], [FROST] * 6)
        beam(R, at(a, -.02, r_), at(a, h + .16, r_), .035, .035, IRON)
        for v, t in ((.03, .12), (h + .02, .14)): beam(R, at(a, v, r_ * .97), at(b, v, r_ * .97), .04, t, IRON)
        beam(R, at(a, h + .08, r_), at(a, h + .55, .05), .02, .02, IRON)
    return at(0, h + .55, 0)
for s_ in (-1, 1):
    for z in (-7.4, -3.9, .2):
        if (s_, z) == (1, -3.9): lantern(3.0, .26, -8.2, 1.42); continue
        c = lantern(s_ * 5.0, 5.4, z, U(-.05, .05)); rod(R, [c, (s_ * 5.0, vault(5.0) + .02, z)], .014, IRON, 4)
for k, p in ((0, N),):  # the middle doors: one leaf open against the wall, the other blown into the hall
    f = lambda u, v, w: (u, v, Z - T - .09 - w)
    def leaf(p, f, u, wide, tall): slab(p, f, (u, .02, 0), (u + wide, tall, .05), WALNUT); [slab(p, f, (u + wide * a, tall * b, -.014), (u + wide * c, tall * d, .064), WALNUT) for a, b, c, d in ((.14, .06, .86, .28), (.14, .34, .86, .62), (.14, .68, .86, .95))]
    leaf(p, f, 1.06, .85, 2.9); leaf(p, f, -2.70, .60, 2.6); leaf(p, f, 4.54, .66, 2.6); leaf(p, lambda u, v, w: (-1.9 + v * .5 + u * .85, .06 + w + v * .012, 10.6 + v * .85 - u * .5), 0, .85, 2.9)
# ---- rubble, boards, dust; only for the eye
def plank(p, x, y, z, l, turn, tip=0., kind=None): d = Vector((math.cos(turn) * math.cos(tip), math.sin(tip), math.sin(turn) * math.cos(tip))) * l / 2; c = Vector((x, y + .03 + abs(math.sin(tip)) * l / 2, z)); beam(p, c - d, c + d, .14, .022, kind if kind is not None else (SIDING if rng.random() < .5 else RAW))
free = lambda k, x, z: not any(a - .15 < x < c + .15 and b - .15 < z < d + .15 for a, b, c, d in SOLID[k])
def heap(k, p, x, z, r, n):
    p = FINE
    for i in range(n): a, q = U(0, 6.28), r * U(0, 1)**.7; (plank(p, x + q * math.cos(a), k * H + U(0, .3) * (1 - q / r), z + q * math.sin(a), U(.4, 1.7), U(0, 6.3), U(-.25, .25)) if rng.random() < .65 else chunk(p, (x + q * math.cos(a), k * H + .05, z + q * math.sin(a)), U(.06, .2), PLASTER))
for q in ((0, N, 7.9, -3.2, 1.5, 34), (0, N, -8.3, -7., 1.3, 26), (0, N, -8.1, 9.2, 1.2, 26), (0, N, 3.6, -7.9, 1.2, 26), (0, N, 6.6, -11.3, 1.1, 22), (0, N, -7.8, 1.4, 1.1, 18), (1, G, 8.9, 5.0, .7, 14), (1, G, 4.6, 11.6, .7, 14), (3, VIS[3], 2.9, CZ + 2.3, .5, 10)): heap(*q)
for k, p, a, b, c, d, n in ((0, N, -9.4, -12.4, 9.4, 10.4, 150), (0, N, -5.4, 10.4, 5.4, 12.4, 20), (1, G, -9.4, 2.7, 9.4, 10.4, 60), (3, VIS[3], -3.2, CZ + 1.3, 3.2, CZ + 3.2, 12), (4, VIS[4], -3.2, CZ + 1.3, 3.2, CZ + 3.2, 10)):
    for i in range(n):
        x, z = U(a, c), U(b, d)
        if free(k, x, z): p = FINE; (chunk(p, (x, k * H + .01, z), U(.02, .09), PLASTER) if rng.random() < .7 else plank(p, x, k * H, z, U(.25, .9), U(0, 6.3)))
for (x, z, r, n) in ((12.0, -3., 1.7, 26), (-12., -7., 1.5, 20), (-8.1, 12.4, 1.2, 18), (6.4, -14.6, 1.4, 16), (4.6, 14.3, 1.2, 12), (11.5, 5.4, 1.4, 14)): heap(0, N, x, z, r, n)
# ---- outside: steps, notice board, the picket fence
box(N, (-5.2, -.5, Z), (5.2, -.012, Z + 1.0), STONE); f = front(Z + 2.4)
for u in (6.55, 8.45): slab(N, f, (u - .06, -.6, -.06), (u + .06, 1.75, .06), TRIM, True)
slab(N, f, (6.55, .75, -.05), (8.45, 1.85, .05), TRIM, True); slab(N, f, (6.72, .85, -.065), (8.28, 1.68, -.04), IRON); plate(N, [(6.35, 1.85), (8.65, 1.85), (7.5, 2.3)], [], lambda u, v, w: f(u, v, w - .08), .16, (TRIM,) * 3); SOLID[0].append([6.4, Z + 2.3, 8.6, Z + 2.5])
for j, w in enumerate((1.0, .7, 1.15, .85)): [slab(N, f, (7.5 - w / 2 + a * w, 1.5 - j * .17, -.072), (7.5 - w / 2 + b * w, 1.56 - j * .17, -.06), TRIM) for a, b in ((0, .3), (.36, .62), (.7, 1.)) if rng.random() < .8]
f = front(FRONT - .3); a, b = -13.3, -X - .1
for u in (a, (a + b) / 2, b - .1): slab(N, f, (u, -.5, -.07), (u + .14, 1.35, .07), TRIM, True); slab(N, f, (u - .04, 1.35, -.11), (u + .18, 1.42, .11), TRIM)
for u in np.arange(a + .22, b - .12, .15):
    if rng.random() < .8: s = .5 + .5 * math.cos((u - a) / (b - a) * 4 * math.pi); slab(N, f, (u, .1, -.015), (u + .07, 1.0 + .18 * s, .015), TRIM, tilt=0 if rng.random() < .85 else U(-.3, .3))
for v in (.3, .8): slab(N, f, (a, v, .015), (b, v + .08, .05), TRIM)
slab(COL, f, (a, 0, -.02), (b, 1.1, .02), TRIM); SOLID[0].append([a, FRONT - .4, b, FRONT - .2])
# ---- the outer walls in the floor plan
def line_(k, axis, at, a, b, gaps=()):
    lo, hi = sorted(at)
    for g0, g1 in [(a, a)] + sorted(gaps) + [(b, b)]:
        if g0 > a + .01 or g0 == b: SOLID[k].append([a, lo, g0, hi] if axis == "x" else [lo, a, hi, g0])
        a = g1
for k in (0, 1):
    z0 = not k
    line_(k, "x", (Z - T, Z), -PAV, PAV, [(-4.34, -2.86), (-.88, .88), (2.86, 4.34)] if z0 else []); line_(k, "x", (FRONT - T, FRONT), PAV, X); line_(k, "x", (FRONT - T, FRONT), -X, -PAV, [(-9.1, -7.1)] if z0 else [])
    line_(k, "z", (X - T, X), -Z, FRONT, [(-4.3, -1.7)] if z0 else []); line_(k, "z", (-X, -X + T), -Z, FRONT, [(-8.15, -5.85)] if z0 else []); line_(k, "x", (-Z, -Z + T), -X, X, [(5.3, 7.5)] if z0 else [])
    line_(k, "z", (PAV - T, PAV), FRONT, Z); line_(k, "z", (-PAV, -PAV + T), FRONT, Z)
# ---- to meshes
bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = 24; sc.cycles.device = "CPU"; sc.render.bake.target = "VERTEX_COLORS"
sc.world = bpy.data.worlds.new("w"); sc.world.light_settings.distance = 7.
parts = [finish(n, v, 1.0) for n, v in zip(("Nave", "Gallery", "Roof", "Tower", "Belfry", "Fine"), VIS + [FINE])]; hidden = [finish(n, v, info=False) for n, v in (("Walls", COL), ("Rails", RAIL), ("Metal", METAL))]; print("COLLISION", len(hidden[0].data.polygons))
g = Part(); solid(g, [(-60, -.06, -60), (60, -.06, -60), (60, -.06, 60), (-60, -.06, 60)], [(0, 1, 2, 3)], [0]); finish("G", g, info=False)
print("FLICKER places in all:", masonry.settle(parts, KINDS)); bake(parts, hidden, {SIDING: .78, TRIM: .55, PLASTER: .22, SKY: .30, NIGHT: .35, GILT: .35, PLANK: .20, WALNUT: .24}); save(parts + hidden, "church")
r2 = lambda rs: [[round(float(v), 2) for v in r] for r in rs]; room = [[-i_, -Z + T, i_, j_], [-p_, j_, p_, Z - T]]; tower = [[-TW, CZ - TW, TW, CZ + TW]]
loft = [[-i_, EDGE, i_, j_], [-p_, j_, p_, Z - T]]
json.dump({"model": "church", "shader": "church", "at": AT, "yaw": YAW, "half": [X, Z], "reach": [14., 17.], "storey": H, "wall": T, "wells": [[0., round(WZ, 3), 1]], "well_half": W, "flight": D, "stairs": [0] * (LEVELS - 1),
    "floors": [[[-X, -Z, X, Z]], r2(loft), r2(tower), r2(tower), r2(tower)], "storeys": [r2(room), r2(room), r2(tower), r2(tower)], "walls": [r2(s) for s in SOLID],
    "ladders": [{"foot": [s * (X + 1.14), LZ], "top": [s * (X - .1), LZ], "out": [s * (X + 2.9), LZ], "height": round(ROOF_Y, 2)} for s in (-1, 1)],
    "roof": {"rect": [-X - .5, -Z - .5, X + .5, FRONT + .4], "half": X + .5, "eave": round(ROOF_Y, 2), "pitch": PITCH, "holes": [[round(float(v), 2) for v in (min(a, b), h[0] - h[2] * 1.12, max(a, b), h[0] + h[2] * 1.12)] for s_, hs_ in ((1, HOLE), (-1, [(1.2, 6.4, 1.5, 1.2), (-10.2, 5.2, .8, .8)])) for h in hs_ for a, b in [(s_ * (h[1] - h[3] * 1.15) / S, s_ * (h[1] + h[3] * 1.15) / S)]], "solid": [[-TW, CZ - TW, TW, FRONT + .5], [6.5, -9.1, 7.5, -8.1]]},
    "climbs": [{"side": s, "x": [TW, 5.0], "from": list(STAIR[0]), "to": list(STAIR[1]), "end": STAIR[1][0] + 1.45, "door": DZ, "level": 3} for s in (-1, 1)],
    "ways_in": [[0, 14.6, 0, 12.0], [3.6, 14.6, 3.6, 12.0], [-3.6, 14.6, -3.6, 12.0], [-8.1, 12.6, -8.1, 9.4], [11.6, -3, 8.6, -3], [-11.6, -7, -8.6, -7], [6.4, -14.6, 6.4, -11.6]]}, open(f"{ROOT}/world/building/church.json", "w"))
print("CHURCH done")
