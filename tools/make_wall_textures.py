"""Paints the building's wall surfaces, tileable, from noise alone (nothing downloaded): old stucco with cracks and repairs, and brickwork.
plaster covers 4 x 4 m, brick 1.92 x 1.8 m. Colour + height in one picture, normal (xy) + roughness + shade in the other, like the ground's.
Run: Blender -b --factory-startup -P tools/make_wall_textures.py   then: python3 tools/fix_imports.py and tools/run.sh 300 --headless --import"""
import bpy, numpy as np, os
OUT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))) + "/assets/textures"; rng = np.random.default_rng(12)
def cloud(n, power, lo=1, hi=1e9, seed=None):  # fractal noise that repeats without a seam, 0..1 with mean .5
    r = np.random.default_rng(seed) if seed is not None else rng; F = np.fft.rfft2(r.standard_normal((n, n))); fy, fx = np.fft.fftfreq(n)[:, None] * n, np.fft.rfftfreq(n)[None] * n; f = np.hypot(fx, fy); f[0, 0] = 1
    x = np.fft.irfft2(F * f**-power * (f >= lo) * (f <= hi), (n, n)); x -= x.mean(); return np.clip(.5 + x / (x.std() * 5), 0, 1)
def smooth(x, a, b): q = np.clip((x - a) / (b - a), 0, 1); return q * q * (3 - 2 * q)
def mix(a, b, k): k = k[..., None] if np.ndim(a) > 2 or np.ndim(b) > 2 or np.ndim(a) == 1 else k; return a * (1 - k) + b * k
def warp(x, dx, dy): n = len(x); yy, xx = np.mgrid[0:n, 0:n]; return x[(yy + dy.astype(int)) % n, (xx + dx.astype(int)) % n]
def cells(n, count, seed):  # distance to the nearest edge between random cells: crack lines
    r = np.random.default_rng(seed); p = r.random((count, 2)) * n; p = np.concatenate([p + (i * n, j * n) for i in (-1, 0, 1) for j in (-1, 0, 1)]); p = p[((p > -n * .3) & (p < n * 1.3)).all(1)]
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32); a = np.full((n, n), 1e9, np.float32); b = a.copy()
    for y, x in p: d = np.hypot(yy - y, xx - x).astype(np.float32); near = d < a; b = np.where(near, a, np.minimum(b, d)); a = np.where(near, d, a)
    return b - a
def write(name, rgb, a):
    h, w = a.shape; im = bpy.data.images.new(name, w, h, alpha=True); im.colorspace_settings.name = "Non-Color"; im.alpha_mode = "CHANNEL_PACKED"; im.pixels.foreach_set(np.dstack([rgb, a])[::-1].astype(np.float32).ravel()); im.filepath_raw = f"{OUT}/{name}.png"; im.file_format = "PNG"; im.save(); print("TEXTURE", name, w, h)
def srgb(c): c = np.clip(c, 0, 1); return np.where(c < .0031308, c * 12.92, 1.055 * c**(1 / 2.4) - .055)
def normal(height, metres, tile):  # height in metres
    px = tile / height.shape[1]; gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) / (2 * px); gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) / (2 * px); l = np.sqrt(gx * gx + gy * gy + 1); return np.dstack([-gx / l * .5 + .5, gy / l * .5 + .5])
N = 2048
grain = cloud(N, .55, 120); trowel = cloud(N, 1.5, 6, 220); big = cloud(N, 1.9, 1, 40); blot = cloud(N, 1.6, 2, 60); dx, dy = (cloud(N, 1.4, 4, 300) - .5) * 190, (cloud(N, 1.4, 4, 300) - .5) * 190
crack = warp(cells(N, 13, 3), dx, dy); hair = warp(cells(N, 90, 4), dx * .8, dy * .8); where = smooth(cloud(N, 1.8, 1, 20), .45, .62)
line = np.maximum(1 - smooth(crack, 1.0, 5.0), (1 - smooth(hair, .8, 3.0)) * .6 * where)
col = mix(np.array([.46, .385, .285]), np.array([.56, .49, .385]), smooth(big, .25, .75)); col = mix(col, np.array([.37, .33, .275]), smooth(blot, .56, .78) * .55); col = mix(col, np.array([.43, .42, .39]), smooth(warp(cloud(N, 2.2, 1, 9), dx * .3, dy * .3), .66, .68) * .75)  # grey cement repairs
col *= (.84 + .32 * trowel)[..., None] * (.90 + .20 * grain)[..., None]; col = mix(col, np.array([.10, .085, .07]), line * .80); pits = smooth(cloud(N, .2, 60, 400), .74, .80); col = mix(col, col * .6, pits * .6)
damage = np.clip(.62 * cloud(N, 1.75, 1, 200) + .28 * cloud(N, 1.0, 12, 700) + .10 * grain + .07 * (1 - smooth(crack, 0, 60)), 0, 1); damage = np.argsort(np.argsort(damage[::4, ::4].ravel())).reshape(N // 4, N // 4) / (N // 4)**2  # evened out: a limit of .9 takes exactly the worst tenth
k = np.arange(N) / 4; i0 = k.astype(int); f = (k - i0); g = damage; g = g[i0] * (1 - f)[:, None] + g[(i0 + 1) % (N // 4)] * f[:, None]; g = g[:, i0] * (1 - f) + g[:, (i0 + 1) % (N // 4)] * f; damage = np.clip(g + (grain - .5) * .02, 0, 1)
rel = trowel * .010 + grain * .0016 + big * .012 - line * .004 - pits * .0015
write("plaster_albedo_height", srgb(col), damage); nm = normal(rel, 4., 4.); write("plaster_normal_rough_ao", np.dstack([nm, np.clip(.80 + .15 * grain - .1 * smooth(big, .5, .9), 0, 1)]), np.clip(1 - line * .6 - pits * .4, 0, 1))
W_, H_ = 1024, 1024; yy, xx = np.mgrid[0:H_, 0:W_]; wob = lambda s: (cloud(1024, 1.3, 6, 200, s) - .5); by = (yy / H_ * 24 + wob(1) * .35); row = np.floor(by).astype(int); bx = xx / W_ * 8 + .5 * (row % 2) + wob(2) * .12; c = np.floor(bx).astype(int) % 8; row %= 24
ex = np.abs(bx - np.floor(bx) - .5) * .24; ey = np.abs(by - np.floor(by) - .5) * .075; edge = np.maximum(ex - .114, ey - .0315) + wob(3) * .006; joint = smooth(edge, -.0025, .0015); t = rng.random((24, 8, 3))[row, c]; g1 = cloud(1024, .6, 60); g2 = cloud(1024, 1.5, 3, 200); chip = smooth(g2 + .5 * smooth(edge, -.02, 0), .80, .95)
brick = mix(np.array([.235, .098, .060]), np.array([.365, .185, .115]), t[..., 0]); brick = mix(brick, np.array([.17, .095, .075]), (t[..., 1] > .86) * .8); brick *= (.72 + .36 * g1 + .2 * g2)[..., None]; mortar = np.array([.33, .30, .255]) * (.75 + .4 * g1)[..., None]; col = mix(brick, mortar, np.maximum(joint, 0)); col = mix(col, mortar * 1.05, smooth(g2, .58, .72) * .45)
rel = (1 - joint) * .011 * (.8 + .4 * t[..., 2]) - chip * .006 + g1 * .0022; write("brick_albedo_height", srgb(col), np.clip(1 - joint, 0, 1)); write("brick_normal_rough_ao", np.dstack([normal(rel, 0, 1.9), .84 + .14 * g1]), np.clip(1 - joint * .5 - chip * .3, 0, 1))
