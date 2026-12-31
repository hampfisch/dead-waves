"""Offline world bake. Run: Blender -b --factory-startup -P tools/bake_terrain.py
Writes world/terrain/* (heights, masks, scatter) and assets/textures/* (packed scans)."""
import bpy, json, os, sys, numpy as np
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = f"{ROOT}/world/terrain"; TEX = f"{ROOT}/assets/textures"
N, HALF = 1025, 512.0
rng = np.random.default_rng(7)

# ---------- noise ----------
def _hash(ix, iy, seed):
    h = (ix.astype(np.int64) * 374761393 + iy.astype(np.int64) * 668265263 + seed * 1274126177) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1103515245) & 0xFFFFFFFF
    return (h ^ (h >> 16)) & 0xFFFFFFFF
def perlin(x, y, seed=0):
    ix, iy = np.floor(x), np.floor(y); fx, fy = x - ix, y - iy
    u, v = fx**3 * (fx * (fx * 6 - 15) + 10), fy**3 * (fy * (fy * 6 - 15) + 10)
    def g(ox, oy):
        a = _hash(ix + ox, iy + oy, seed) / 4294967296.0 * 2 * np.pi
        return np.cos(a) * (fx - ox) + np.sin(a) * (fy - oy)
    a = g(0, 0) * (1 - u) + g(1, 0) * u; b = g(0, 1) * (1 - u) + g(1, 1) * u
    return (a * (1 - v) + b * v) * 1.5
def fbm(x, y, octaves, seed=0):
    s, a = 0, 1.0
    for o in range(octaves):
        s = s + a * perlin(x * 2**o + 17.3 * o, y * 2**o - 9.1 * o, seed + o); a *= .5
    return s
def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

# ---------- height ----------
def dunes(x, z, wl, seed):
    """Asymmetric wind-blown dunes: long windward side, steep lee side."""
    p = (x * .83 + z * .55) / wl + fbm(x / (wl * 3.5), z / (wl * 3.5), 3, seed) * 1.6
    t = p - np.floor(p)
    return np.where(t < .72, smooth(0, .72, t), 1 - smooth(.72, 1, t))
EDGE = 320.  # metres from the middle to where the player is told to turn round (user, 28 Dec 2026). The desert goes on; nothing walls it in
def border_wall(x, z, at):
    e = (np.abs(x)**4 + np.abs(z)**4) ** .25
    grad = np.sqrt(x**6 + z**6) / np.maximum(e, 1)**3
    t = np.clip(((e - at) / np.maximum(grad, .5) + fbm(x / 210, z / 210, 2, 51) * 30 - 10) / 50, 0, 1)
    q = .18  # even slope with rounded foot and crest, so no point is climbable
    return np.where(t < q, t * t / (2 * q), np.where(t > 1 - q, 1 - q - (1 - t)**2 / (2 * q), t - q / 2)) / (1 - q)
def crest_height(x, z): return 47 + fbm(x / 230, z / 230, 2, 61) * 15 + dunes(x, z, 75, 77) * 7
def raw_height(x, z, border=True):
    r = np.hypot(x, z)
    h = fbm(x / 310, z / 310, 4, 3) * 5.0 + fbm(x / 46, z / 46, 3, 11) * .55
    patch = smooth(-.1, .5, fbm(x / 260, z / 260, 2, 23)) * smooth(110, 200, r)
    h += dunes(x, z, 44, 31) * 2.3 * patch + dunes(x, z, 9, 37) * .22 * patch
    rn = r * (1 + .16 * fbm(x / 70 + 3, z / 70, 3, 41)) 
    hill = 37 / (1 + (rn / 62) ** 2)
    top = smooth(13, 4, r)
    h = h * (1 - .85 * smooth(60, 10, r)) + hill * (1 - top) + 36.2 * top
    e = (np.abs(x)**4 + np.abs(z)**4) ** .25
    if not border: return h
    h += border_wall(x, z, 442) * crest_height(x, z)
    return h
def ridges(x, z, octaves, seed):
    """Sharp crests and branching valleys: every octave is strongest on the crests of the one before."""
    s, a, w = 0, .5, 1.
    for o in range(octaves):
        n = (1.06 - np.sqrt(np.clip(perlin(x * 2.03**o + 31.7 * o, z * 2.03**o - 11.9 * o, seed + o), -1, 1)**2 + (.12 if o < 2 else .05)**2))**2 * w
        s = s + n * a; w = np.clip(n * 2.0, 0, 1); a *= .5
    return s
def far_height(x, z):
    """What you see beyond the map: open desert, bare foothills, then a mountain range all round, lower in the south."""
    r = np.hypot(x, z); a = np.arctan2(x, -z)
    h = raw_height(x, z, False) + smooth(520, 800, r) * (dunes(x, z, 210, 71) * 9 - 4)
    wx, wz = x + fbm(x / 900, z / 900, 3, 71) * 260, z + fbm(x / 900 + 9, z / 900, 3, 73) * 260
    lone = smooth(.55, .80, fbm(x / 520, z / 520, 2, 87) + .35) * smooth(720, 1000, r) * smooth(2300, 1500, r)  # single rocky hills on the plain
    h = h + lone * ridges(wx / 420, wz / 420, 6, 89) * 125
    side = .74 + .26 * np.cos(a - .5) + .16 * np.sin(a * 3 + 1.) 
    foot = 1500 + 300 * fbm(np.cos(a) * 1.7, np.sin(a) * 1.7, 3, 93)
    hills = smooth(foot, foot + 1100, r); peaks = smooth(foot + 900, foot + 3000, r) * smooth(8800, 6800, r)
    return h + hills * (30 + ridges(wx / 1050, wz / 1050, 7, 95) * 330 * side) + peaks * (ridges(wx / 2900, wz / 2900, 8, 97)* 1180 * side)

ax = np.linspace(-HALF, HALF, N)
X, Z = np.meshgrid(ax, ax)
H = raw_height(X, Z)

# ---------- highway ----------
ctrl = np.array([(96, -560), (74, -470), (40, -370), (22, -280), (34, -190), (74, -120), (118, -50),
                 (136, 30), (126, 120), (150, 230), (205, 350), (236, 460), (246, 560)], float)
def catmull(p, per=60):
    out = []
    for i in range(1, len(p) - 2):
        t = np.linspace(0, 1, per, endpoint=False)[:, None]
        a, b, c, d = p[i - 1], p[i], p[i + 1], p[i + 2]
        out.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t**2 + (3 * b - a - 3 * c + d) * t**3))
    return np.vstack(out)
path = catmull(ctrl)
s = np.r_[0, np.cumsum(np.hypot(*np.diff(path, axis=0).T))]
u = np.arange(0, s[-1], 2.0); path = np.c_[np.interp(u, s, path[:, 0]), np.interp(u, s, path[:, 1])]
def sample(A, x, z):
    fx, fz = np.clip(x + HALF, 0, N - 1.001), np.clip(z + HALF, 0, N - 1.001)
    i, j = fx.astype(int), fz.astype(int); a, b = fx - i, fz - j
    return (A[j, i] * (1 - a) + A[j, i + 1] * a) * (1 - b) + (A[j + 1, i] * (1 - a) + A[j + 1, i + 1] * a) * b
ph = sample(raw_height(X, Z, False), path[:, 0], path[:, 1])
inside = (np.abs(path).max(1) < 418); drawn = np.abs(path).max(1) < 509
k = np.hanning(61); k /= k.sum()
ph_s = np.convolve(np.pad(ph, 30, mode="edge"), k, "valid") + .35
dist = np.full(X.shape, 1e9); near = np.zeros(X.shape)
for (px, pz), y, ok in zip(path, ph_s, drawn):
    if not ok: continue
    i0, i1 = int(max(0, px + HALF - 28)), int(min(N, px + HALF + 29))
    j0, j1 = int(max(0, pz + HALF - 28)), int(min(N, pz + HALF + 29))
    d = np.hypot(X[j0:j1, i0:i1] - px, Z[j0:j1, i0:i1] - pz); sub = dist[j0:j1, i0:i1]
    m = d < sub; sub[m] = d[m]; near[j0:j1, i0:i1][m] = y
blend = smooth(26, 6.5, dist)
H = H * (1 - blend) + near * blend

# ---------- cover dunes: crescents with the steep side away from the hill, where waves gather out of sight ----------
HILL = np.array([0., -11.])
cover = [(-14, 118, 30, 4.6), (-2, 160, 32, 5.2), (16, 128, 20, 4.8), (22, 172, 34, 5.4), (-20, 196, 38, 5.6), (10, 214, 34, 5.8), (33, 222, 40, 5.8), (-6, 252, 40, 6.2),
         (20, 268, 40, 6.2), (42, 158, 26, 5.0), (66, 176, 36, 5.4), (84, 214, 40, 5.8), (-44, 142, 34, 5.0), (-60, 186, 40, 5.6), (-78, 140, 34, 5.0), (-88, 196, 42, 5.8), (-36, 236, 42, 6.0), (-104, 160, 36, 5.2)]
cr, cb = np.hypot(X - HILL[0], Z - HILL[1]), np.arctan2(X - HILL[0], -(Z - HILL[1]))
wobble = fbm(X / 38, Z / 38, 3, 141) * 5
for deg, rad, half, high in cover:
    along = ((cb - np.radians(deg) + np.pi) % (2 * np.pi) - np.pi) * cr / half
    out_ = cr - rad - wobble - np.minimum(along**2, 1.5) * 9  # horns trail outward, away from the hill
    crest = high * np.clip(1 - along**2, 0, 1)
    lee = np.maximum(crest * 2.75, .5)
    shape = np.where(out_ < 0, smooth(-26, 0, out_), 1 - smooth(0, 1, out_ / lee))
    H += crest * shape * smooth(7, 20, dist)

# ---------- the smaller map: everything is laid out on the old, wide ground first, so nothing that stays has moved ----------
closing = border_wall(X, Z, EDGE); H_wide = H; e_ = (np.abs(X)**4 + np.abs(Z)**4) ** .25
H = H - border_wall(X, Z, 442) * crest_height(X, Z)
off_road = smooth(8, 45, dist); H = H + smooth(335, 420, e_) * smooth(500, 440, e_) * np.clip(.45 + fbm(X / 90, Z / 90, 3, 63), 0, 1.2) * 5 * off_road  # low swells, and no wall
rim = smooth(470, 508, np.maximum(np.abs(X), np.abs(Z))); H = H * (1 - rim) + (far_height(X, Z)) * rim  # meets the far landscape
gz, gx = np.gradient(H_wide); slope_wide = np.degrees(np.arctan(np.hypot(gx, gz))); gx_wide, gz_wide = gx, gz

# the player is told to turn round and held there, so steep dunes no longer have to seal the map
gz, gx = np.gradient(H); slope = np.degrees(np.arctan(np.hypot(gx, gz)))
print("SEALED by the edge at", EDGE, "height", H.min().round(1), H.max().round(1))

# ---------- scatter ----------
H_new, slope_new, gx_new, gz_new = H, slope, gx, gz; H, slope, gx, gz = H_wide, slope_wide, gx_wide, gz_wide
R = np.hypot(X, Z)
outcrop = smooth(.18, .55, fbm(X / 95, Z / 95, 3, 101))
gravel = np.clip(smooth(-.1, .45, fbm(X / 60, Z / 60, 4, 111)) * .8 + smooth(150, 30, R) * .7 + outcrop * .5 + smooth(16, 7, dist) * .6, 0, 1)
E4 = (np.abs(X)**4 + np.abs(Z)**4) ** .25
BIG = ("cliff", "boulder_a", "boulder_b", "boulder_c", "bush")  # these also stand beyond the edge
scatter = {}
taken = []
def place(kind, count, prob, smin, smax, sink, clear_road=9, clear_top=9, keep=0., tilt=.15, power=2.):
    pts = []
    for _ in range(count * 60):
        if len(pts) >= count: break
        x, z = rng.uniform(-430, 430, 2)
        r = np.hypot(x, z)
        if r < clear_top or sample(dist, x, z) < clear_road or sample(slope, x, z) > 40: continue
        if rng.random() > sample(prob, x, z): continue
        sc = smin + (smax - smin) * rng.random() ** power
        if keep and any((x - a)**2 + (z - b)**2 < (keep * sc + c)**2 for a, b, c in taken): continue
        if keep: taken.append((x, z, keep * sc))
        nx, nz = -sample(gx, x, z), -sample(gz, x, z)
        pts.append([x, sample(H, x, z) - sink * sc, z, rng.uniform(0, 6.2832), sc, nx, nz, rng.uniform(-tilt, tilt), rng.uniform(-tilt, tilt)])
    scatter[kind] = pts; print(kind, len(pts))
rocky = np.clip(outcrop + smooth(140, 40, R) * .25, 0, 1)
place("cliff", 11, outcrop * (R > 150) * (E4 < 400), .45, .95, 1.1, 26, keep=11, tilt=.06)
place("boulder_a", 110, rocky, .45, 1.7, .22, 10, 11, keep=1.6, tilt=.3)
place("boulder_b", 150, rocky, .8, 2.6, .1, 9, 10, keep=.8, tilt=.3)
place("boulder_c", 150, rocky, .9, 2.8, .1, 9, 10, keep=.8, tilt=.3)
place("rock", 9000, gravel**2, .7, 3.4, .03, 5, 2, tilt=.5, power=3)
place("stone", 15000, gravel**1.5 * (.15 + .85 * smooth(260, 30, R)), .7, 2.4, .012, 4.6, 0, tilt=.5)
place("bush", 5200, smooth(-.15, .5, fbm(X / 75, Z / 75, 3, 121)) * smooth(440, 400, E4), .8, 1.9, .03, 6.5, 9, tilt=.12)
place("branch", 420, .2 + .8 * gravel, .8, 1.6, -.02, 5, 6, tilt=.1)
place("log", 26, np.ones_like(H) * (E4 < 420), .8, 1.3, .02, 8, 16, keep=1.4, tilt=.1)

# ---------- the highway: wrecks in clusters, scrap around them (own generator, so the rocks stay put) ----------
wr = np.random.default_rng(77); P2 = path[inside]; seg = np.r_[0, np.cumsum(np.hypot(*np.diff(P2, axis=0).T))]
SIZE = {"sedan": 4.8, "hatch": 4.2, "suv": 5.0, "pickup": 5.6, "van": 5.5, "bus": 10.9, "covered_car": 4.4}
for k in list(SIZE) + ["tyre", "barrel", "barrier"]: scatter[k] = []
parked = []
def put(kind, along, off, turn, sink=.0, scale=1., on_road=False):
    x = np.interp(along, seg, P2[:, 0]); z = np.interp(along, seg, P2[:, 1]); x2, z2 = np.interp(along + 1, seg, P2[:, 0]), np.interp(along + 1, seg, P2[:, 1])
    dx, dz = x2 - x, z2 - z; l = np.hypot(dx, dz); dx, dz = dx / l, dz / l; x += -dz * off; z += dx * off; half = SIZE.get(kind, 1.) / 2
    if any(np.hypot(x - a, z - b) < half * .92 + c + .5 for a, b, c in parked) or max(abs(x), abs(z)) > 412: return False
    parked.append((x, z, half * .92 if half > 1 else .5)); y = sample(H, x, z) + (.05 if on_road and abs(off) < 3.4 else 0) - sink
    scatter[kind].append([x, y, z, np.arctan2(-dx, -dz) + turn, scale, -sample(gx, x, z), -sample(gz, x, z), 0., 0.] + PAINTS[wr.integers(len(PAINTS))]); return True
PAINTS = [[.42, .42, .40], [.30, .06, .045], [.09, .15, .24], [.48, .44, .34], [.10, .10, .10], [.20, .26, .20], [.36, .26, .12], [.50, .50, .50]]
small = ["sedan", "hatch", "suv", "pickup", "van", "sedan", "suv", "covered_car"]
def turned(): return wr.choice([0, np.pi]) + wr.normal(0, .16)
put("bus", 262, 1.2, .52, .16, on_road=True); put("bus", 505, -2.6, np.pi - .20, .16, on_road=True)
for centre, count, spread in ((205, 5, 26), (268, 6, 24), (345, 8, 30), (440, 6, 26), (505, 5, 26), (610, 3, 30)):  # pile-ups
    made = tries = 0
    while made < count and tries < 60:
        tries += 1; off = wr.choice([-1.8, 1.8, -5.6, 5.8, 0.]); made += put(wr.choice(small), centre + wr.normal(0, spread * .5), off + wr.normal(0, .35), turned() + (wr.normal(0, .9) if wr.random() < .35 else 0), .10, on_road=True)
for a in np.arange(25, seg[-1] - 20, 31.):  # and strays in between
    if wr.random() < .62: put(wr.choice(small), a + wr.uniform(-9, 9), wr.choice([-1.8, 1.8, 6.2, -6.4]), turned(), .10, on_road=True)
cars = [p for p in parked if p[2] > 1.2]
for kind, count, sink, lo, hi in (("tyre", 46, .02, .9, 1.1), ("barrel", 22, .03, .95, 1.05)):
    for _ in range(count): put(kind, wr.choice([205, 268, 345, 440, 505, wr.uniform(30, seg[-1] - 30)]) + wr.normal(0, 18), wr.choice([-1, 1]) * wr.uniform(2.5, 8.5), wr.uniform(0, 6.28), sink, wr.uniform(lo, hi))
for a0_, side in ((232, 1), (398, -1), (556, 1)):  # abandoned roadblocks
    for k in range(5): put("barrier", a0_ + k * .5, side * (-3.4 + k * 1.75), np.pi / 2 + wr.normal(0, .12), .04, on_road=True)
for k in ("bush", "branch", "log", "boulder_a", "boulder_b", "boulder_c"): scatter[k] = [p for p in scatter[k] if all(np.hypot(p[0] - a, p[2] - b) > c + 1. for a, b, c in parked)]
print("WRECKS", {k: len(scatter[k]) for k in scatter if k in SIZE or k in ("tyre", "barrel", "barrier")}, "road length", seg[-1].round())

# ---------- back to the smaller map: drop what lies under its border ----------
H, slope, gx, gz = H_new, slope_new, gx_new, gz_new
for k in scatter: scatter[k] = [[p[0], p[1] + sample(H, p[0], p[2]) - sample(H_wide, p[0], p[2])] + p[2:] for p in scatter[k] if k in BIG or sample(closing, p[0], p[2]) < .03]
cars = [c for c in cars if sample(closing, c[0], c[1]) < .03]
on_map = np.array([sample(closing, x, z) < .06 for x, z in path]) & inside
near_edge = 0 * closing
print("SMALLER MAP", {k: len(v) for k, v in scatter.items()}, "road points", on_map.sum())

# ---------- baked occlusion (sky visibility + rock contact) ----------
ao = np.ones_like(H)
for rad in (3, 8, 20, 48):
    acc = np.zeros_like(H)
    for a in np.arange(8) * np.pi / 4:
        dx, dz = int(round(np.cos(a) * rad)), int(round(np.sin(a) * rad))
        acc += np.clip((np.roll(H, (dz, dx), (0, 1)) - H) / rad, 0, 1.5)
    ao = np.minimum(ao, 1 - .75 * acc / 8)
for kind, rad in (("cliff", 9.), ("boulder_a", 1.7), ("boulder_b", .75), ("boulder_c", .7)):
    for x, y, z, _, sc, *_ in scatter[kind]:
        w = rad * sc * 1.7 + 1
        i0, i1, j0, j1 = [int(np.clip(v, 0, N)) for v in (x + HALF - w, x + HALF + w + 1, z + HALF - w, z + HALF + w + 1)]
        d = np.hypot(X[j0:j1, i0:i1] - x, Z[j0:j1, i0:i1] - z)
        ao[j0:j1, i0:i1] *= .5 + .5 * smooth(rad * sc * .6, w, d)

for x, z, c in cars:
    i0, i1, j0, j1 = [int(np.clip(v, 0, N)) for v in (x + HALF - 6, x + HALF + 7, z + HALF - 6, z + HALF + 7)]
    ao[j0:j1, i0:i1] *= .62 + .38 * smooth(c * .5, c + 1.6, np.hypot(X[j0:j1, i0:i1] - x, Z[j0:j1, i0:i1] - z))
rock = np.clip(smooth(27, 36, slope) + smooth(.8, 1.15, outcrop + fbm(X / 17, Z / 17, 3, 131) * .35) * smooth(12, 24, dist), 0, 1)
control = np.dstack([gravel, rock, smooth(12, 4.5, dist), ao])

# ---------- save ----------
def save_png(path, a):
    a = np.clip(a, 0, 1).astype(np.float32); h, w = a.shape[:2]
    if a.shape[2] == 3: a = np.dstack([a, np.ones((h, w), np.float32)])
    im = bpy.data.images.new("t", w, h, alpha=True); im.colorspace_settings.name = "Non-Color"; im.alpha_mode = "CHANNEL_PACKED"
    im.pixels.foreach_set(a[::-1].ravel()); im.filepath_raw = path; im.file_format = "PNG"; im.save(); bpy.data.images.remove(im)
def load(path):
    im = bpy.data.images.load(path); im.colorspace_settings.name = "Non-Color"; w, h = im.size
    p = np.empty(w * h * 4, np.float32); im.pixels.foreach_get(p); bpy.data.images.remove(im); return p.reshape(h, w, 4)[::-1]
os.makedirs(OUT, exist_ok=True); os.makedirs(TEX, exist_ok=True)
H.astype("<f4").tofile(f"{OUT}/height.bin")
save_png(f"{OUT}/control.png", control[:1024, :1024])
nr = 1 / np.sqrt(gx**2 + gz**2 + 1); 
# far landscape, polar rings
RINGS, SEG = 170, 640
ang = np.linspace(0, 2 * np.pi, SEG + 1)[:-1]; rad = np.r_[470 * (1500 / 470) ** np.linspace(0, 1, 60, endpoint=False), np.linspace(1500, 7000, 95, endpoint=False), np.linspace(7000, 9000, 15)]
A, RR = np.meshgrid(ang, rad); fx, fz = np.cos(A) * RR, np.sin(A) * RR
sq = np.maximum(np.abs(fx), np.abs(fz)); fh = far_height(fx, fz) - 14 * smooth(511, 496, sq) - .25 * smooth(560, 530, sq)
np.dstack([fx, fh, fz]).astype("<f4").tofile(f"{OUT}/far.bin")
up = np.degrees(np.arctan2(fh - 38, RR)).max(0); print("MOUNTAINS stand", up.min().round(1), "to", up.max().round(1), "degrees above the horizon")
json.dump({"scatter": {k: np.round(v, 3).tolist() for k, v in scatter.items()},
           "road": np.round(np.c_[path[on_map], ph_s[on_map]], 3).tolist(), "road_drawn": np.round(np.c_[path[drawn], ph_s[drawn]], 3).tolist(), "far": [RINGS, SEG]}, open(f"{OUT}/layout.json", "w"))
# sun position in the sky scan
im = bpy.data.images.load(f"{ROOT}/assets/hdri/qwantani_noon_puresky.hdr"); w, h = im.size
p = np.empty(w * h * 4, np.float32); im.pixels.foreach_get(p); L = p.reshape(h, w, 4)[::-1][..., :3].sum(2)
j, i = np.unravel_index(L.argmax(), L.shape); th = (j + .5) / h * np.pi; ph_ = (i + .5) / w * 2 * np.pi
print("SUN pixel", i, j, "elevation", 90 - np.degrees(th), "u", (i + .5) / w, "max", L.max(), "horizon rgb", p.reshape(h, w, 4)[::-1][h // 2 - 20, :, :3].mean(0))
if "--no-tex" not in sys.argv:
    S = f"{ROOT}/assets_src"
    for name, key in (("sandy_gravel", "sand"), ("gravelly_sand", "gravel"), ("rock_face_03", "rock"), ("asphalt_01", "asphalt"), ("rusty_metal_02", "steel")):
        f = {x.split(".")[0]: f"{S}/{name}/{x}" for x in os.listdir(f"{S}/{name}")}
        d, n, m, t = (load(f[q]) for q in ("Diffuse", "nor_gl", "arm", "Displacement"))
        t = t[..., 0]; lo, hi = np.percentile(t, [1, 99]); t = (t - lo) / max(hi - lo, 1e-4)
        save_png(f"{TEX}/{key}_albedo_height.png", np.dstack([d[..., :3], t]))
        save_png(f"{TEX}/{key}_normal_rough_ao.png", np.dstack([n[..., 0], n[..., 1], m[..., 1], m[..., 0]]))
        print(key, d.shape, "mean", d[..., :3].mean((0, 1)).round(3))
