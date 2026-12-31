"""Paints assets/textures/gun_grime.png, the wear all guns share (world/shaders/gun.gdshader). Made from noise, nothing downloaded. Seamless.
Red: soft smudges. Green: scratches, most of them along the picture. Blue: ragged patches for chips. Alpha: fine pits.
Red, blue and alpha are spread evenly over 0..1, so "above .8" always means a fifth of the surface.
Run: Blender -b --factory-startup -P tools/make_gun_grime.py      Then: python3 tools/fix_imports.py and tools/run.sh 100 --headless --import"""
import bpy, os, numpy as np
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); N = 1024; rng = np.random.default_rng(12)
fy, fx = np.meshgrid(np.fft.fftfreq(N) * N, np.fft.fftfreq(N) * N, indexing="ij"); f = np.hypot(fx, fy); f[0, 0] = 1
def even(a): r = np.empty(a.size, np.float32); r[np.argsort(a.ravel())] = np.linspace(0, 1, a.size); return r.reshape(a.shape)
def noise(power, low=1., high=1e9, stretch=1.):
    k = np.hypot(fx * stretch, fy) if stretch != 1 else f; k = np.maximum(k, .5)
    return np.fft.ifft2(np.fft.fft2(rng.normal(size=(N, N))) * k ** -power * np.exp(-(low / k) ** 4) * np.exp(-(k / high) ** 2)).real
smudge = even(noise(1.7, 2., 180) / 1. + 0); chips = even(noise(1.25, 5., 400)); pits = even(noise(.35, 40., 420))
S = np.zeros((N, N), np.float32); yy = np.arange(N)
def scratch(x, y, ang, length, w, power, bend):
    n = int(length * 1.5); t = np.linspace(0, 1, n); a = ang + bend * (t - .5); px = x + np.cumsum(np.cos(a)) * length / n; py = y + np.cumsum(np.sin(a)) * length / n; s = power * np.sin(np.pi * t) ** .4 * (.55 + .45 * rng.random(n).cumsum() % 1)
    for o in range(-2, 3):
        q = py + o; iy = np.floor(q).astype(int); g = np.exp(-((iy - py) / w) ** 2) * s; np.maximum.at(S, (iy % N, np.floor(px).astype(int) % N), g)
for _ in range(1500): scratch(*rng.uniform(0, N, 2), rng.normal(0, .16), rng.uniform(15, 170), rng.uniform(.4, .75), rng.uniform(.12, .6) ** 1.2, rng.normal(0, .1))
for _ in range(420): scratch(*rng.uniform(0, N, 2), rng.uniform(-1.6, 1.6), rng.uniform(10, 120), rng.uniform(.4, .9), rng.uniform(.15, .9), rng.normal(0, .3))
for _ in range(40):  # where it was rubbed against something
    x, y, a = *rng.uniform(0, N, 2), rng.normal(0, .5)
    for _ in range(26): scratch(x + rng.normal(0, 16), y + rng.normal(0, 11), a + rng.normal(0, .05), rng.uniform(20, 90), .5, rng.uniform(.2, .8), .05)
A = np.dstack([smudge, np.clip(S, 0, 1), chips, pits]).astype(np.float32); im = bpy.data.images.new("t", N, N, alpha=True); im.colorspace_settings.name = "Non-Color"; im.alpha_mode = "CHANNEL_PACKED"
im.pixels.foreach_set(A[::-1].ravel()); im.filepath_raw = f"{ROOT}/assets/textures/gun_grime.png"; im.file_format = "PNG"; im.save(); print("GRIME done", A.mean((0, 1)))
