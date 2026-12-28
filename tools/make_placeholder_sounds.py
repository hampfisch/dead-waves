"""Synthesises stand-in sounds until recorded ones are chosen.
Run: Blender -b --factory-startup -P tools/make_placeholder_sounds.py"""
import os, wave, numpy as np
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets/sounds"); os.makedirs(OUT, exist_ok=True)
SR = 44100; rng = np.random.default_rng(3)
def t(d): return np.arange(int(SR * d)) / SR
def noise(d): return rng.standard_normal(int(SR * d))
def band(x, lo, hi):
    F = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(F * (1 / (1 + (lo / np.maximum(f, 1))**4)) * (1 / (1 + (f / hi)**4)), len(x))
def norm(x, p=.9): return x / np.abs(x).max() * p
def put(a, b, at, g=1.):
    i = int(at * SR); n = min(len(b), len(a) - i)
    if n > 0: a[i:i + n] += b[:n] * g
def save(name, x, p=.9, fade=.02):
    n = int(SR * fade); x = norm(x, p).copy(); x[-n:] *= np.linspace(1, 0, n)
    with wave.open(f"{OUT}/{name}.wav", "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((x * 32767).astype("<i2").tobytes())
def click(f, d=.05, g=1.): return g * (np.sin(2 * np.pi * f * t(d)) + .6 * np.sin(2 * np.pi * f * 2.76 * t(d))) * np.exp(-t(d) * 110) + band(noise(d), 1500, 9000) * np.exp(-t(d) * 160)
# rifle: supersonic crack, body, low thump, then echoes rolling off the dunes
d = 5.0; x = np.zeros(int(SR * d))
put(x, norm(noise(.03)) * np.exp(-t(.03) * 190), 0, 1.3)
put(x, norm(band(noise(.5), 90, 2600)) * np.exp(-t(.5) * 15), .001, 1.5)
put(x, np.sin(2 * np.pi * (46 * t(.5) + 26 * (1 - np.exp(-t(.5) * 18)) / 18 * 6)) * np.exp(-t(.5) * 8), .002, 1.1)
x = np.tanh(x * 2.2)
tail = norm(band(noise(d), 60, 900)) * np.exp(-t(d) * 1.15) * np.minimum(1, t(d) * 14) * .20
echo = np.zeros_like(x); src = band(x[:SR // 2], 60, 1100)
for at, g in ((.34, .30), (.61, .22), (.97, .20), (1.42, .13), (2.05, .09), (2.8, .05)):
    k = np.exp(-t(.14) * 26) * np.abs(noise(.14)); put(echo, np.convolve(src, k / k.sum()), at, g * 1.9)
save("rifle_shot", x + tail + echo, .97, .5)
for n, seq in (("bolt", ((0, 900), (.11, 640), (.42, 720), (.55, 1050))), ("mag_out", ((0, 500), (.09, 800))), ("mag_in", ((0, 420), (.05, 700), (.07, 380)))):
    a = np.zeros(int(SR * .75))
    for at, f in seq: put(a, click(f), at); 
    if n == "bolt":
        for at in (.14, .45): put(a, band(noise(.1), 1800, 7000) * np.hanning(int(SR * .1)), at, .16)
    save(n, a, .5)
save("dry_fire", click(1300, .06), .35)
def ring(fs, d, k): return sum(np.sin(2 * np.pi * f * t(d) + i) * np.exp(-t(d) * (k + i * 1.8)) / (1 + i * .5) for i, f in enumerate(fs))
for i in range(3):
    m = 1 + .05 * i; a = ring([523 * m, 1204 * m, 1830 * m, 2911 * m, 4307 * m], 1.3, 5); put(a, norm(noise(.02)) * np.exp(-t(.02) * 200), 0, 2); save(f"steel_hit_{i+1}", a, .8, .2)
    a = np.zeros(int(SR * .4)); put(a, norm(band(noise(.4), 120, 1500)) * np.exp(-t(.4) * 20), 0); save(f"sand_hit_{i+1}", a, .7)
    a = np.zeros(int(SR * .35)); put(a, norm(band(noise(.35), 800, 5000)) * np.exp(-t(.35) * 28), 0); put(a, click(2300 * m, .05), 0, .5); save(f"rock_hit_{i+1}", a, .7)
for i in range(6):
    d_ = .30; e = np.exp(-((t(d_) - .06) / .035)**2) + .6 * np.exp(-((t(d_) - .16) / .05)**2)
    save(f"step_sand_{i+1}", band(noise(d_), 250 + 40 * i, 2600 + 200 * i) * e, .4)
a = ring([1900, 2850], .07, 60); save("hit_marker", a, .35, .01)
a = np.zeros(int(SR * .2)); put(a, ring([2500, 3750], .12, 38), 0); put(a, ring([3300, 4950], .12, 34), .055); save("hit_marker_head", a, .45, .02)
save("breath_in", band(noise(.9), 500, 2600) * np.hanning(int(SR * .9)), .16); save("breath_out", band(noise(1.1), 350, 1900) * np.hanning(int(SR * 1.1))**1.5, .2)
d = 16.; w = np.zeros(int(SR * d)); n = noise(d)
for lo, hi, r, s in ((70, 260, .13, 0), (220, 700, .21, 2), (600, 1700, .33, 4)):
    m = .55 + .45 * np.sin(2 * np.pi * np.round(r * d) / d * t(d) + s) * np.sin(2 * np.pi * 2 / d * t(d) + s); w += norm(band(n, lo, hi)) * m * (240 / lo)**.35
save("wind_loop", w, .5, .0001)
# ---- milestone 2: pistol, zombies, player
d = 1.6; x = np.zeros(int(SR * d)); put(x, norm(noise(.02)) * np.exp(-t(.02) * 260), 0, 1.1); put(x, norm(band(noise(.3), 160, 3800)) * np.exp(-t(.3) * 30), .001, 1.3); put(x, np.sin(2 * np.pi * 95 * t(.2)) * np.exp(-t(.2) * 24), .001, .7); x = np.tanh(x * 2)
save("pistol_shot", x + norm(band(noise(d), 90, 1300)) * np.exp(-t(d) * 4.5) * np.minimum(1, t(d) * 30) * .13, .8, .3)
a = np.zeros(int(SR * .3)); put(a, click(1500), 0); put(a, click(1050), .09, 1.3); save("slide", a, .45)
def voice(d, f0, wob, rough, forms, seed):  # buzzy source through a few throat resonances
    r = np.random.default_rng(seed); n = int(SR * d); w = np.interp(np.arange(n), np.linspace(0, n, 12), r.uniform(-1, 1, 12))
    f = f0(np.linspace(0, 1, n)) * (1 + wob * w); ph = 2 * np.pi * np.cumsum(f) / SR; src = np.sign(np.sin(ph)) * .4 + np.sin(ph) + rough * r.standard_normal(n) * (.5 + .5 * np.sin(ph * .5))
    return norm(sum(g * norm(band(band(src, lo, hi), lo, hi)) for lo, hi, g in forms))
for i in range(5):
    d_ = 1.3 + .25 * i; k = np.linspace(0, 1, int(SR * d_)); save(f"zombie_groan_{i+1}", voice(d_, lambda u: 72 + 9 * i + 22 * np.sin(np.pi * u) - 14 * u, .10, .9, ((180, 420, 1), (500, 900, .7), (1300, 2300, .22)), 10 + i) * np.minimum(1, k * 6) * (1 - k)**.6, .7, .1)
for i in range(3):
    d_ = .75; k = np.linspace(0, 1, int(SR * d_)); save(f"zombie_attack_{i+1}", voice(d_, lambda u: 110 + 14 * i + 90 * np.exp(-((u - .35) / .25)**2), .14, 1.6, ((250, 600, 1), (800, 1500, .9), (2000, 3400, .4)), 30 + i) * np.minimum(1, k * 9) * (1 - k)**.8, .8, .05)
    d_ = 1.0; k = np.linspace(0, 1, int(SR * d_)); save(f"zombie_death_{i+1}", voice(d_, lambda u: 120 + 10 * i - 70 * u, .12, 1.3, ((200, 500, 1), (600, 1100, .7)), 50 + i) * np.minimum(1, k * 20) * (1 - k)**1.4, .7, .1)
    a = np.zeros(int(SR * .35)); put(a, norm(band(noise(.3), 90, 800)) * np.exp(-t(.3) * 24), 0); put(a, norm(band(noise(.2), 900, 4200)) * np.exp(-t(.2) * 34) * (.5 + .5 * np.sin(2 * np.pi * 43 * t(.2))), .012, .5); save(f"flesh_hit_{i+1}", a, .8)
    a = np.zeros(int(SR * .7)); put(a, norm(band(noise(.4), 70, 700)) * np.exp(-t(.4) * 15), 0, 1.2); put(a, click(900 + 200 * i, .03), 0, .5); put(a, norm(band(noise(.6), 1200, 5200)) * np.exp(-t(.6) * 9) * np.abs(np.sin(2 * np.pi * (31 + 5 * i) * t(.6)))**3, .02, .6); save(f"head_burst_{i+1}", a, .9)
    a = np.zeros(int(SR * .45)); put(a, norm(band(noise(.2), 60, 500)) * np.exp(-t(.2) * 26), 0, 1.2); k = np.linspace(0, 1, int(SR * .4)); put(a, voice(.4, lambda u: 150 + 12 * i - 50 * u, .06, .5, ((350, 750, 1), (1000, 1700, .5)), 70 + i) * np.minimum(1, k * 25) * (1 - k)**1.5, .03, .7); save(f"player_hurt_{i+1}", a, .7)
d_ = 1.6; k = np.linspace(0, 1, int(SR * d_)); a = voice(d_, lambda u: 140 - 70 * u, .06, .8, ((300, 700, 1), (900, 1500, .4)), 90) * np.minimum(1, k * 20) * (1 - k)**1.6; put(a, norm(band(noise(.4), 50, 400)) * np.exp(-t(.4) * 14), .75, .9); save("player_death", a, .7, .2)
a = np.zeros(int(SR * .7)); [put(a, click(f), at, g) for at, f, g in ((0, 380, 1.2), (.13, 1700, .5), (.17, 2100, .4), (.22, 1850, .5), (.27, 2300, .35), (.42, 520, 1.1))]; save("ammo_pickup", a, .5)
# ---- milestone 5: asphalt steps, creaking wrecks
for i in range(4):
    a = np.zeros(int(SR * .26)); put(a, norm(band(noise(.05), 300, 1900 + 250 * i)) * np.exp(-t(.05) * 70), .01, 1.0); put(a, norm(band(noise(.09), 900, 4200)) * np.exp(-t(.09) * 45), .055, .45); put(a, np.sin(2 * np.pi * (95 + 8 * i) * t(.08)) * np.exp(-t(.08) * 45), .01, .6); save(f"step_road_{i+1}", a, .4)
for i in range(3):
    d_ = 1.8 + .4 * i; n = int(SR * d_); r = np.random.default_rng(80 + i); w = np.interp(np.arange(n), np.linspace(0, n, 14), r.uniform(-1, 1, 14)); ph = 2 * np.pi * np.cumsum(210 + 60 * i + 55 * w) / SR
    stick = np.clip(np.sin(2 * np.pi * np.cumsum(17 + 9 * w) / SR), 0, 1)**4; a = sum(np.sin(ph * k_) / k_**.7 for k_ in (1, 2.31, 3.87, 5.2)) * stick * np.hanning(n); save(f"metal_creak_{i+1}", band(a, 150, 3800), .45, .1)
print("SOUNDS", len(os.listdir(OUT)))
