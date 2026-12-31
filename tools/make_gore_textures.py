"""Paints blood and smoke, from numbers alone (nothing downloaded).
blood_spray_a/b: a jet of liquid flying to the right, 32 frames (8 x 4): sheets that stretch into strings and break into drops.
blood_burst: the same thrown out on every side. blood_marks: 16 stains (4 x 4 rows: splats, slanting hits, pools, runs down a wall).
smoke_lumps: 16 billowing clumps of smoke, lit by their own shape. All: red = thickness or shade, green + blue = slope, alpha = cover.
Run: Blender -b --factory-startup -P tools/make_gore_textures.py [-- spray|marks|smoke]  then tools/fix_imports.py and an import"""
import bpy, numpy as np, os, sys
OUT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))) + "/assets/textures"
JOBS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["spray", "marks", "smoke"]
def smooth(x, a, b): q = np.clip((x - a) / (b - a), 0, 1); return q * q * (3 - 2 * q)
def write(name, r, gb, a):
    h, w = a.shape; im = bpy.data.images.new(name, w, h, alpha=True); im.colorspace_settings.name = "Non-Color"; im.alpha_mode = "CHANNEL_PACKED"
    im.pixels.foreach_set(np.dstack([r, gb, a])[::-1].astype(np.float32).ravel()); im.filepath_raw = f"{OUT}/{name}.png"; im.file_format = "PNG"; im.save(); print("TEXTURE", name, w, h)
def noise(n, power, seed, lo=1):
    r = np.random.default_rng(seed); F = np.fft.rfft2(r.standard_normal((n, n))); fy, fx = np.fft.fftfreq(n)[:, None] * n, np.fft.rfftfreq(n)[None] * n; f = np.hypot(fx, fy); f[0, 0] = 1
    x = np.fft.irfft2(F * f**-power * (f >= lo), (n, n)); return (x - x.mean()) / x.std()
def slope(h, gain):  # x to the right, y up
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * gain; gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * gain; l = np.sqrt(gx * gx + gy * gy + 1); return np.dstack([-gx / l * .5 + .5, gy / l * .5 + .5])
def blur(a, k):
    for _ in range(k): a = (a + np.roll(a, 1, 0) + np.roll(a, -1, 0) + np.roll(a, 1, 1) + np.roll(a, -1, 1)) / 5
    return a
class Field:  # liquid as many small round blobs that melt into each other
    def __init__(s, n): s.n = n; s.f = np.zeros((n, n), np.float32)
    def add(s, x, y, r, m=1.):
        R = int(r * 2.6) + 2; x0, y0 = int(x) - R, int(y) - R; x1, y1 = x0 + 2 * R + 1, y0 + 2 * R + 1
        a, b, c, d = max(x0, 0), max(y0, 0), min(x1, s.n), min(y1, s.n)
        if a >= c or b >= d: return
        gx = np.exp(-(np.arange(a, c) - x)**2 / (r * r)); gy = np.exp(-(np.arange(b, d) - y)**2 / (r * r)); s.f[b:d, a:c] += (m * gy[:, None] * gx).astype(np.float32)
def edge_fade(n, k=6): e = np.minimum(np.arange(n), np.arange(n)[::-1]); e = smooth(e, 0, k); return e[:, None] * e
def finish(f, gain=5.):  # surface tension: a sharp rim, a rounded back
    a = smooth(f, .32, .46); t = np.sqrt(np.clip(f - .30, 0, None)); t = t / (1 + .55 * t); return t, slope(blur(t, 1), gain), a
def look(a, x, y):  # reads a repeating picture between its pixels
    n = len(a); x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int); u, v = x - x0, y - y0; x0 %= n; y0 %= n; x1, y1 = (x0 + 1) % n, (y0 + 1) % n
    return (a[y0, x0] * (1 - u) + a[y0, x1] * u) * (1 - v) + (a[y1, x0] * (1 - u) + a[y1, x1] * u) * v
def spray(name, seed, kind):  # a sheet of liquid opens like a fan, holes tear in it, a web of strings is left, and that breaks into drops
    rng = np.random.default_rng(seed); n = 256; frames = 32; T = np.zeros((n * 4, n * 8)); C = T.copy(); D = np.full((n * 4, n * 8, 2), .5); mask = edge_fade(n); N = 512; jet = kind == "jet"
    web = [noise(N, 2.7, seed * 10 + i, 5 + 2 * i) for i in range(3)]; rag = noise(N, 1.5, seed * 10 + 5, 3); wx, wy = noise(N, 1.9, seed * 10 + 6, 2), noise(N, 1.9, seed * 10 + 7, 2)
    yy, xx = np.mgrid[0:n, 0:n].astype(float); X = (xx - (8 if jet else n / 2)) / (n * (.95 if jet else .5)); Y = (yy - n / 2) / (n * (.95 if jet else .5))
    drops = []
    for _ in range(300):
        a = rng.normal(0, .27) if jet else rng.uniform(0, 6.283); drops.append((a, rng.uniform(.45, 1.12) * (np.exp(-(a / .6)**2) if jet else rng.uniform(.6, 1)), min(rng.exponential(1.0) + .55, 4.6), rng.uniform(.03, .22), rng.normal(0, .05), rng.uniform(1, 3.4)))
    for i in range(frames):
        t = (i + .8) / frames; go = (1 - np.exp(-3.2 * t)) / (1 - np.exp(-3.2)); size = .06 + .86 * go
        u, v = X / size, Y / size; w = .035 + .05 * t; px, py = (u * 150 + 77) % N, (v * 150 + 201) % N; u = u + w * look(wx, px, py); v = v + w * look(wy, px, py)
        r = np.hypot(u, v); ang = np.arctan2(v, u); rim = look(rag, (ang * 74 + 40) % N, np.full_like(ang, 20.)) * .5 + look(rag, (ang * 190 + 11) % N, np.full_like(ang, 90.)) * .30  # fingers along the front
        outer = (.70 + .24 * rim) * (np.exp(-(ang / .52)**4) if jet else 1); tail = smooth(t, .18, .95) * (.62 if jet else .75)  # the back end lets go and flies after the rest
        inside = smooth(outer - r, -.015, .05) * smooth(r - tail * (.75 + .25 * look(rag, (ang * 120 + 300) % N, np.full_like(ang, 160.))), -.02, .05)
        gu, gv = u * 120 + 60, v * (165 if jet else 120) + 130; ridge = np.maximum(1 - np.abs(look(web[0], gu, gv)) * .80, (1 - np.abs(look(web[1], gu * 1.3, gv * 1.3)) * .95) * .97)
        level = -1.2 + 1.98 * smooth(t, -.05, .55) + .20 * smooth(t, .5, 1.); film = np.clip((ridge - level) * (3.0 + 6 * t), 0, 1.5); beads = smooth(look(web[2], gu * 1.5, gv * 1.5) + 1.6 - 2.9 * smooth(t, .42, 1.05), -.25, .35)
        F = Field(n); thick = (1.25 - .75 * smooth(t, 0, .6)); F.f = blur(inside * film * beads * thick, 1).astype(np.float32)
        for a, s, m, late, curl, long in drops:
            d = s * (1 - np.exp(-3.2 * max(0., t - late * .5))) / (1 - np.exp(-3.2)) * .98
            if d < .05: continue
            q = a + curl * d; k = max(1, int(long * (1 - t) * 2.2))  # still a short thread, drawn out along its flight
            for j in range(k): e = d * (1 - .035 * j); F.add((8 if jet else n / 2) + np.cos(q) * e * n * (.95 if jet else .5), n / 2 + np.sin(q) * e * n * (.95 if jet else .5), m * (1.1 - .35 * t) * (1 - .12 * j), .9)
        h, sl, al = finish(F.f); y, x = (i // 8) * n, (i % 8) * n; T[y:y + n, x:x + n] = h * mask; C[y:y + n, x:x + n] = al * mask; D[y:y + n, x:x + n] = sl
    write(name, np.clip(T * .8, 0, 1), D, C)
if "spray" in JOBS: spray("blood_spray_a", 3, "jet"); spray("blood_spray_b", 8, "jet"); spray("blood_burst", 21, "burst")
if "marks" in JOBS:
    n = 256; H = np.zeros((n * 4, n * 4)); A = H.copy(); D = np.full((n * 4, n * 4, 2), .5); rng = np.random.default_rng(5); mask = edge_fade(n, 5)
    for k in range(16):
        row = k // 4; F = Field(n); c = n / 2
        if row == 0:  # straight down: a blot with rays and a halo of drops
            for _ in range(int(rng.uniform(4, 8))):  # several blobs that ran together, never a star
                px, py = c + rng.normal(0, .10) * n, c + rng.normal(0, .10) * n; w = rng.uniform(.02, .07) * n
                for _ in range(16): a = rng.uniform(0, 6.283); d = abs(rng.normal(0, 1)) * w; F.add(px + np.cos(a) * d, py + np.sin(a) * d, rng.uniform(3, 6) + w * .45, .6)
            for _ in range(int(rng.uniform(5, 11))):  # a few short, crooked spurts, broken into beads
                a = rng.uniform(0, 6.283); at = rng.uniform(.08, .15) * n; L = rng.uniform(.05, .20) * n; w = rng.uniform(1.2, 3.4); bend = rng.normal(0, .5)
                for q in np.linspace(0, 1, int(L) + 2):
                    if q < .55 or rng.random() < .45: F.add(c + np.cos(a + bend * q) * (at + L * q), c + np.sin(a + bend * q) * (at + L * q), w * (1.25 - .75 * q), .6)
            for _ in range(150): a = rng.uniform(0, 6.283); d = min(.47, .12 + rng.exponential(.11)) * n; F.add(c + np.cos(a) * d, c + np.sin(a) * d, min(7, rng.lognormal(.15, .65)), 1)
        elif row == 1:  # came in at a slant, moving to the right: long drops with tails, all pointing the same way
            for _ in range(int(rng.uniform(34, 60))):
                a = rng.normal(0, .20); d = rng.beta(1.3, 1.6) * .84 * n + 10; w = rng.exponential(2.0) + 1.0; w = min(w, 9) * (1.1 - d / n * .5); L = w * rng.uniform(2.5, 8)
                for q in np.linspace(0, 1, int(L * 1.3) + 3): F.add(8 + np.cos(a) * (d + L * q), c + np.sin(a) * (d + L * q), w * (1 - .85 * q) + .45, .6)
            for _ in range(26): F.add(18 + abs(rng.normal(0, .13)) * n, c + rng.normal(0, .06) * n, rng.uniform(4, 10), .5)
        elif row == 2:  # a pool: smooth, thick, wandering edge
            for _ in range(46): a = rng.uniform(0, 6.283); d = np.sqrt(rng.random()) * .27 * n; F.add(c + np.cos(a) * d * rng.uniform(.8, 1.2), c + np.sin(a) * d, rng.uniform(15, 27), .8)
            for _ in range(5):
                a = rng.uniform(0, 6.283); w = rng.uniform(5, 9)
                for q in np.linspace(.2, .43, 40): a += rng.normal(0, .03); F.add(c + np.cos(a) * q * n, c + np.sin(a) * q * n, w, .5)
        else:  # on a wall: a splat that has run down
            for _ in range(50): a = rng.uniform(0, 6.283); d = abs(rng.normal(0, .085)) * n; F.add(c + np.cos(a) * d, n * .24 + np.sin(a) * d, rng.uniform(4, 10), .5)
            for _ in range(90): a = rng.uniform(0, 6.283); d = rng.uniform(.06, .23) * n; F.add(c + np.cos(a) * d, n * .24 + np.sin(a) * d, rng.exponential(1.2) + .7, 1)
            for _ in range(int(rng.uniform(7, 12))):
                x = c + rng.normal(0, .10) * n; L = rng.uniform(.15, .66) * n; w = rng.uniform(1.6, 3.4)
                for q in np.linspace(0, 1, int(L)): x += rng.normal(0, .12); F.add(x, n * .26 + L * q, w * (.8 + .3 * q) * (1.35 if q > .96 else 1), .7)
        h, s, al = finish(F.f, 4.); y, x = row * n, (k % 4) * n; H[y:y + n, x:x + n] = np.clip(h, 0, 1.4) / 1.4 * mask; A[y:y + n, x:x + n] = al * mask; D[y:y + n, x:x + n] = s
    write("blood_marks", H, D, A)
if "smoke" in JOBS:
    n = 256; S = np.zeros((n * 4, n * 4)); A = S.copy(); D = np.full((n * 4, n * 4, 2), .5); yy, xx = (np.mgrid[0:n, 0:n] - n / 2 + .5) / (n / 2)
    for k in range(16):
        rng = np.random.default_rng(100 + k); w1 = noise(n, 1.7, 300 + k, 2) * .035; w2 = noise(n, 1.7, 400 + k, 2) * .035; X, Y = xx + w1, yy + w2; z = np.full((n, n), -1.)
        for count, r0, spread in ((6, .36, .30), (20, .20, .52), (54, .105, .66)):  # lumps upon lumps, like a cauliflower
            for _ in range(count):
                a = rng.uniform(0, 6.283); d = np.sqrt(rng.random()) * spread; cx, cy = np.cos(a) * d, np.sin(a) * d; r = r0 * rng.uniform(.7, 1.3); base = np.sqrt(max(0., .72**2 - d * d)) * 1.05 - r * rng.uniform(.25, .75); q = r * r - (X - cx)**2 - (Y - cy)**2; z = np.where(q > 0, np.maximum(z, base + np.sqrt(np.maximum(q, 0))), z)
        body = z > -1; z = np.where(body, z, 0.); z = blur(z, 9); deep = np.clip((z - blur(z, 60)) * 4.5 + .60, 0, 1); rr = np.hypot(xx, yy)
        al = blur(body.astype(float), 60); al = smooth(al + noise(n, 1.5, 600 + k, 4) * .06, .22, 1.02) * smooth(rr, .98, .60); y, x = (k // 4) * n, (k % 4) * n
        S[y:y + n, x:x + n] = deep; A[y:y + n, x:x + n] = al; D[y:y + n, x:x + n] = slope(z, 13.)
    write("smoke_lumps", S, D, A)
