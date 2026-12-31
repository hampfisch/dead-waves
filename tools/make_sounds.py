"""Builds the game's sounds out of things that are not guns: firecrackers, cracking wood, hammers, slammed metal, keys and
growling people (CC0 recordings, see CREDITS.md), cut up, bent and stacked, plus some synthesis.
Run: Blender -b --factory-startup -P tools/make_sounds.py      Then: tools/run.sh 100 --headless --import
Wind, breath and the player's own voice still come from make_placeholder_sounds.py."""
import aud, glob, os, sys, wave, numpy as np
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); OUT = f"{ROOT}/assets/sounds"; SR = 44100; rng = np.random.default_rng(7)
FILES = {os.path.basename(f).split(".")[0].lower(): f for f in glob.glob(f"{ROOT}/assets_src/sounds/**/*.*", recursive=True) if f.lower().endswith((".ogg", ".wav", ".flac"))}; CACHE = {}
def rec(name, speed=1., length=None, at=0.):
    """A recording from its first loud moment. speed 0.5 = an octave down and twice as long."""
    if name not in CACHE:
        s = aud.Sound(FILES[name]); r = s.specs[0]; x = s.data().mean(1).astype(float)
        if r != SR: x = np.interp(np.arange(int(len(x) * SR / r)) * r / SR, np.arange(len(x)), x)
        i = max(0, int(np.argmax(np.abs(x) > np.abs(x).max() * .12)) - 20); CACHE[name] = x[i:] / np.abs(x).max()
    x = CACHE[name][int(at * SR):]; x = np.interp(np.arange(int(len(x) / speed)) * speed, np.arange(len(x)), x); x = x[:int(length * SR)] if length else x; x = x.copy(); n = min(len(x), 300); x[-n:] *= np.linspace(1, 0, n); return x
def t(d): return np.arange(int(SR * d)) / SR
def noise(d): return rng.standard_normal(int(SR * d))
def band(x, lo, hi, o=4):
    F = np.fft.rfft(x, len(x) + 4096); f = np.fft.rfftfreq(len(x) + 4096, 1 / SR); return np.fft.irfft(F / np.sqrt(1 + (lo / np.maximum(f, 1))**(2 * o)) / np.sqrt(1 + (f / hi)**(2 * o)))[:len(x)]
def norm(x, p=1.): return x / (np.abs(x).max() + 1e-9) * p
def put(a, b, at=0., g=1.):
    i = max(0, int(at * SR)); n = max(0, min(len(b), len(a) - i)); a[i:i + n] += b[:n] * g
def decay(x, k): return x * np.exp(-np.arange(len(x)) / SR * k)
def save(name, x, p=.9, fade=.02):
    x = np.atleast_2d(np.asarray(x)); x = x if x.shape[0] <= 2 else x.T; x = norm(x, p).copy(); n = int(SR * fade); x[:, -n:] *= np.linspace(1, 0, n)
    with wave.open(f"{OUT}/{name}.wav", "wb") as w: w.setnchannels(x.shape[0]); w.setsampwidth(2); w.setframerate(SR); w.writeframes((x.T * 32767).astype("<i2").tobytes())
def snap(width=.00016, bright=1.):  # the crack of a whip: air torn once, there and back
    n = int(SR * .012); x = np.zeros(n); k = max(2, int(width * SR)); x[1:1 + k] = np.linspace(1, .2, k); x[1 + k:1 + 2 * k] = np.linspace(-.9, -.1, k); x[1 + int(.0011 * SR)] = .5 * bright; return x + decay(band(noise(.012), 3500, 15000), 700) * .5 * bright
def grains(d, count, lo, hi, k, size=.0025):  # sand and pebbles: many tiny ticks, fewer and fewer
    a = np.zeros(int(SR * d))
    for at in np.minimum(rng.exponential(1 / k, count), d - .01): g = decay(band(noise(size * rng.uniform(.6, 2)), lo, hi), 900) * rng.uniform(.1, 1)**2; put(a, g, at)
    return a
def boom(f0, f1, d, k, bend=26): f = f1 + (f0 - f1) * np.exp(-t(d) * bend); return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t(d) * k) * np.minimum(1, t(d) * 900)
def echo(dry, d, taps, dull=1500, wash=.1, k=3.):  # the canyon answers: a few hard slaps, left and right, then a hiss dying away
    L, R = np.zeros(int(SR * d)), np.zeros(int(SR * d)); soft = band(dry[:int(.12 * SR)], 90, dull)
    for i, (at, g) in enumerate(taps): put(L, soft, at * (1 if i % 2 else 1.07), g * (1 if i % 2 else .55)); put(R, soft, at * (1.06 if i % 2 else 1), g * (.55 if i % 2 else 1))
    for c in (L, R): c += norm(band(noise(d), 120, dull * .8)) * np.exp(-t(d) * k) * np.minimum(1, t(d) * 25) * wash
    return np.stack([L, R])
def gun(name, d, crack, body, thump, metal, drive, taps, wash, k, dull=1500, peak=.97, tight=0., air=2.6, deep=False):
    x = np.zeros(int(SR * d)); put(x, snap(*crack[1:]), 0, crack[0])
    for n, sp, at, g, fall in body: put(x, decay(rec(n, sp * rng.uniform(.97, 1.03)), fall), at, g)
    for b, g in thump: put(x, b, .0006, g)
    for n, sp, at, g in metal: put(x, band(rec(n, sp * rng.uniform(.96, 1.04), .09), 1200, 12000), at, g)
    if tight: x *= np.where(t(d) < tight, 1, np.exp(-(t(d) - tight) * 60))
    x = np.tanh(x * drive); x = x - .55 * band(x, 20, 170, 2) * (0 if deep else 1); x = np.tanh((x + air * band(x, 2300, 15000, 2)) * 1.15); hp = x; e = echo(x, d, taps, dull, wash, k); y = np.stack([hp, hp]) + e; put(y[0], snap(.00012), 0, .35); put(y[1], snap(.00012), 0, .35); save(name, y, peak, min(.25, d * .3))
# ---- the five guns
C = [(.31, .20), (.52, .13), (.83, .10), (1.25, .06), (1.8, .035)]
for i, (a, b) in enumerate((("shot_02", "fw_05"), ("shot_02", "bang_05"))):  # M40: a whip crack that rolls away down the canyon
    gun(f"gun_m40_{i+1}", 2.6, (3.2, .00016, 1.3), [(a, 1.12, 0, 1.6, 22), (b, 1.25, .0004, 1.1, 26), ("wood_hit_01", 1.3, 0, .9, 40)], [(boom(210, 62, .16, 24), 1.0)], [], 2.6, C, .045, 2.2, 2300)
gun("gun_m82_1", 3.6, (3.4, .00022, 1.1), [("shot_02", .72, 0, 1.6, 14), ("fw_05", .70, .0004, 1.4, 11), ("cannon_01", .80, .001, 1.0, 7), ("wood_breaking_01", .8, .004, .5, 14)], [(boom(170, 36, .5, 7.5, 18), 1.0)], [("metal_slam_01", 1.3, .055, .5), ("metal_close_01", 1.1, .085, .35)], 3.2, [(.36, .28), (.66, .20), (1.05, .14), (1.6, .10), (2.3, .06)], .085, 1.5, 1900, air=3.0, deep=True)
gun("gun_m82_2", 3.6, (3.4, .00022, 1.1), [("shot_02", .68, 0, 1.6, 14), ("bang_05", .66, .0004, 1.4, 11), ("cannon_05", .78, .001, 1.0, 8), ("wood_cracking_04", .8, .002, .6, 14)], [(boom(160, 35, .5, 7.5, 18), 1.0)], [("metal_slam_01", 1.25, .055, .5), ("metal_close_01", 1.05, .088, .35)], 3.2, [(.36, .28), (.66, .20), (1.05, .14), (1.6, .10), (2.3, .06)], .085, 1.5, 1900, air=3.0, deep=True)
for i, a in enumerate(("shot_02", "fw_05", "shot_01", "bang_05", "wood_hit_01")):  # MG 42: a string of firecrackers, so each one must be very short
    gun(f"gun_mg42_{i+1}", .42, (2.9, .00014, 1.5), [(a, 1.35 + .04 * i, 0, 1.5, 52), ("shot_02", 1.5, .0003, .8, 60)], [(boom(240, 85, .07, 55), .9)], [("metal_hit_05", 1.4, .016, .22)], 2.7, [(.17, .09), (.29, .05)], .03, 13, 2600, .95, .034)
for i, a in enumerate(("fw_05", "shot_02", "bang_05", "wood_cracking_04")):  # BAR: a plank snapped over a knee
    gun(f"gun_bar_{i+1}", 1.0, (3.0, .00018, 1.1), [(a, 1.0, 0, 1.4, 26), ("shot_02", .98, .0003, 1.1, 28), ("wood_hit_02", .95, .001, .7, 34)], [(boom(200, 58, .14, 24), 1.25)], [("metal_close_01", 1.25, .034, .30)], 2.8, [(.30, .15), (.49, .10), (.74, .05)], .045, 6, 2000, .97, .07)
for i, a in enumerate(("shot_02", "shot_01", "wood_hit_01", "fw_05", "hammer_04")):  # Uzi: small, dry, nasty pops with a tick of steel
    gun(f"gun_uzi_{i+1}", .5, (2.7, .00012, 1.6), [(a, 1.6 + .05 * i, 0, 1.4, 48), ("shot_02", 1.75, .0002, .8, 55)], [(boom(290, 110, .06, 60), .7)], [("metal_hit_04", 1.5, .020, .34), ("tools_08", 1.6, .042, .18)], 2.4, [(.15, .08), (.26, .05)], .024, 11, 3000, .92, .03)
# ---- what bullets hit
for i in range(5):
    d = .75; a = np.zeros(int(SR * d)); m = rng.uniform(.9, 1.12)  # sand: a fist into a heavy bag, then the spray raining back down
    put(a, norm(band(rec("wood_hit_09", .8 * m), 40, 420)), 0, 1.0); put(a, decay(band(noise(.10), 500, 5200), 42), 0, .55); put(a, snap(.0002, .5), 0, .55); w = band(noise(.34), 1800, 9000) * np.interp(t(.34), [0, .05, .16, .34], [0, .8, .35, 0]); put(a, norm(w), .012, .30); put(a, grains(.6, 130, 2500, 11000, 6.5), .09, .5); save(f"sand_hit_{i+1}", a, .8, .1)
    d = 1.15; a = np.zeros(int(SR * d)); put(a, decay(rec(("hammer_03", "wood_hit_01", "hammer_04", "metal_hit_05", "wood_cracking_01")[i], 1.25 * m), 30), 0, 1.2); put(a, snap(), 0, 1.0); put(a, grains(.7, 34, 1200, 6000, 7, .005), .05, .7)  # rock: a crack, chips, and now and then the bullet sings away
    if i % 2 == 0: f = 3400 * m * np.exp(-t(.75) * 1.9) + 90 * np.sin(2 * np.pi * 31 * t(.75)); put(a, np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t(.75) * 4.2) * np.minimum(1, t(.75) * 60) + band(noise(.75), 2000, 5000) * .05 * np.exp(-t(.75) * 5), .012, .42)
    save(f"rock_hit_{i+1}", a, .8, .15)
    d = 1.7; a = np.zeros(int(SR * d)); f0 = (610, 880, 740, 1130, 505)[i]  # steel: hammer on a car door with a bell inside
    put(a, rec(("metal_hit_02", "hammer_01", "metal_sheet_01", "metal_hit_04", "metal_slam_01")[i], .9 * m), 0, 1.2); put(a, snap(), 0, 1.2); put(a, sum(np.sin(2 * np.pi * f0 * q * t(1.6) + q) * np.exp(-t(1.6) * (3.0 + 1.6 * j)) / (1 + .45 * j) for j, q in enumerate((1, 2.01, 2.76, 4.07, 5.4, 8.1))), .0008, .55); put(a, rec("metal_sheet_05", .7 * m), .02, .35); save(f"steel_hit_{i+1}", a, .85, .3)
    d = .5; a = np.zeros(int(SR * d)); put(a, norm(band(rec("wood_hit_08", .75 * m), 50, 900)), 0, 1.); put(a, band(rec("wood_cracking_02", .8 * m), 400, 5000), .004, .5); put(a, snap(.0002, .4), 0, .5)  # flesh: a slap, a snapped stick of celery, something wet
    g = sum(norm(band(noise(.28), q * .8, q * 1.25)) * np.maximum(0, np.sin(2 * np.pi * (19 + 4 * i) * t(.28) * (1 - .9 * t(.28)) + q))**2 for q in (480, 950, 1900)); put(a, decay(norm(g), 13), .018, .55); save(f"flesh_hit_{i+1}", a, .85, .06)
for i in range(4):  # a head: a melon dropped on a pavement, and the bits landing
    d = 1.1; m = rng.uniform(.9, 1.1); a = np.zeros(int(SR * d)); put(a, snap(.0003, .8), 0, 1.); put(a, rec("wood_breaking_01", .72 * m), 0, 1.0); put(a, norm(band(rec("impactwood14", .8 * m, .5), 40, 1200)), .002, .9); put(a, boom(150, 48, .2, 18), 0, .9); s = norm(sum(norm(band(noise(.45), q * .75, q * 1.3)) * np.maximum(0, np.sin(2 * np.pi * (15 + 3 * i) * t(.45) * (1 - .7 * t(.45)) + q * .01))**2 for q in (420, 850, 1700, 3100))); put(a, decay(s, 8), .02, .8)
    for at in rng.uniform(.25, .95, 9): put(a, decay(band(noise(.05), 300, 1500), 90), at, rng.uniform(.05, .22))
    save(f"head_burst_{i+1}", np.tanh(a * 1.4), .95, .2)
# ---- telling you that you hit: a dry tick; for a head, a crisp double crack with a bright ring
a = np.zeros(int(SR * .09)); put(a, decay(rec("wood_hit_05", 2.0), 60), 0, 1.); put(a, decay(rec("hammer_02", 1.7), 90), 0, .5); save("hit_marker", a, .42, .02)
a = np.zeros(int(SR * .5)); put(a, decay(rec("hammer_04", 1.5), 50), 0, 1.); put(a, decay(rec("wood_cracking_04", 1.4), 40), .045, .9); put(a, sum(np.sin(2 * np.pi * f * t(.42)) * np.exp(-t(.42) * k) for f, k in ((2350, 11), (3525, 14), (5870, 20))), .045, .28); save("hit_marker_head", a, .6, .1)
# ---- handling
def seq(name, d, parts, p, lo=120):
    a = np.zeros(int(SR * d)); [put(a, decay(rec(n, sp, .22), fall), at, g) for n, sp, at, g, fall in parts]; save(name, band(a, lo, 16000, 2), p, .05)
seq("bolt", .85, [("lock_open_01", 1.25, 0, .5, 10), ("metal_hit_01", 1.15, 0, .8, 22), ("tools_07", 1.1, .10, .55, 12), ("metal_hit_04", .95, .16, .9, 24), ("tools_11", 1.05, .40, .55, 12), ("metal_close_01", 1.2, .50, 1., 18), ("hammer_04", 1.2, .57, .7, 40)], .62)
seq("mag_out", .6, [("metal_hit_04", 1.25, 0, .8, 30), ("metal_spring_01", 1.1, .05, .5, 14), ("wood_close_02", 1.2, .13, .7, 18)], .55)
seq("mag_in", .7, [("tools_05", 1.1, 0, .35, 10), ("wood_hammer_01", 1.15, .13, .8, 20), ("metal_close_01", 1.15, .135, 1., 20), ("metal_hit_01", 1.3, .30, .55, 30)], .62)
seq("slide", .4, [("metal_hit_04", 1.3, 0, .8, 26), ("metal_close_01", 1.45, .10, 1., 24)], .55); seq("dry_fire", .12, [("hammer_04", 1.7, 0, 1., 70), ("metal_hit_05", 1.6, .012, .4, 60)], .4)
# ---- money, box, ammunition
seq("ammo_pickup", .8, [("wood_close_01", 1., 0, .9, 14), ("metal_falling_02", 1.2, .08, .6, 6), ("metal_close_01", 1., .34, 1., 18), ("metal_hit_01", 1.1, .46, .6, 25)], .6)
a = np.zeros(int(SR * .95)); put(a, decay(rec("metal_close_01", 1.2), 20), 0, .8); put(a, rec("keys_05", 1.1), .07, .5); [put(a, sum(np.sin(2 * np.pi * f * q * t(.6)) * np.exp(-t(.6) * (7 + 4 * j)) / (1 + j) for j, q in enumerate((1, 2.76, 5.4))), at, .4) for f, at in ((1568, .10), (2093, .19))]; save("buy", a, .5, .2)
a = np.zeros(int(SR * .42)); [put(a, decay(np.tanh(3 * np.sin(2 * np.pi * 98 * t(.13)) + 2 * np.sin(2 * np.pi * 104 * t(.13))), 9), at, .7) for at in (0, .17)]; put(a, decay(rec("wood_hammer_02", .9), 30), 0, .7); save("denied", a, .4, .05)
a = np.zeros(int(SR * 2.)); f = 90 + 500 * (t(.5) / .5)**2; put(a, band(noise(.5), 700, 7000) * (t(.5) / .5)**3, 0, .5); put(a, np.tanh(2 * np.sin(2 * np.pi * np.cumsum(f) / SR)) * (t(.5) / .5)**2, 0, .3); put(a, band(rec("cannon_01", 1.1), 120, 9000), .5, .5); put(a, rec("metal_slam_01", 1.1), .5, .5); put(a, decay(rec("hammer_01", 1.), 20), .5, .8); put(a, rec("metal_falling_01", 1.1), .56, .35); put(a, sum(np.sin(2 * np.pi * q * t(1.4)) * np.exp(-t(1.4) * 3) for q in (196, 293.7, 392, 587)), .5, .22); save("max_ammo", np.tanh(a * 1.3), .85, .4)
# ---- the dead: real voices, dropped in pitch, with something bigger growling underneath
def voice(name, main, sp, under, usp, g, p, rough=0.):
    x = band(rec(main, sp), 70, 7000, 2); a = np.zeros(int(len(x) + SR * .15)); put(a, x, 0, 1.); u = norm(band(rec(under, usp), 60, 3800, 2)); put(a, u[:len(x)], .02, g)
    if rough: a *= 1 - rough + rough * (.5 + .5 * np.sin(2 * np.pi * np.cumsum(27 + 9 * np.sin(2 * np.pi * 1.7 * t(len(a) / SR + .01)[:len(a)])) / SR))
    b = np.zeros(int(len(a) + SR * .25)); put(b, a); put(b, band(a, 200, 1800), .11, .16); save(name, np.tanh(b * 1.5), p, .12)
for i, q in enumerate((("zombie-16", .80, "monster-5", .55, .5), ("zombie-17", .84, "monster-1", .5, .4), ("zombie-18", .78, "monster-14", .55, .45), ("zombie-21", .82, "monster-8", .45, .5), ("zombie-15", .74, "monster-16", .5, .5), ("zombie-19", .80, "monster-4", .5, .45), ("zombie-9", .72, "monster-3", .55, .5), ("zombie-12", .72, "monster-15", .5, .4))): voice(f"zombie_groan_{i+1}", *q, .75, .35)
for i, q in enumerate((("monster-2", .80, "zombie-13", .8, .7), ("monster-14", .78, "zombie-11", .85, .7), ("monster-1", .76, "zombie-5", .8, .7), ("monster-12", .72, "zombie-10", .9, .7), ("monster-18", .66, "zombie-6", .85, .8))): voice(f"zombie_attack_{i+1}", *q, .9, .2)
for i, q in enumerate((("zombie-23", .82, "monster-6", .6, .6), ("zombie-8", .80, "monster-13", .6, .6), ("zombie-20", .84, "monster-3", .5, .5), ("zombie-4", .78, "monster-17", .55, .5))): voice(f"zombie_death_{i+1}", *q, .8, .25)
# ---- the tank: a cannon, a big shell going off, eight loud cylinders, and a lot of steel
def loop(name, x, p, cross=.25):  # the end melts into the beginning, so it repeats without a seam
    n = int(cross * SR); q = np.sqrt(np.linspace(0, 1, n)); y = x[:-n].copy(); y[:n] = x[:n] * q + x[-n:] * q[::-1]; y = norm(y - y.mean(), p)
    with wave.open(f"{OUT}/{name}.wav", "wb") as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((y * 32767).astype("<i2").tobytes())
F_ = [(.42, .34), (.78, .24), (1.25, .17), (1.9, .11), (2.7, .07)]
gun("tank_shot", 4.2, (3.6, .00030, 1.1), [("shot_02", .52, 0, 1.6, 10), ("cannon_01", .60, .0006, 1.6, 5), ("bang_05", .50, .001, 1.4, 8), ("wood_breaking_01", .6, .004, .5, 12)], [(boom(150, 27, .9, 4.6, 14), 1.5)], [("metal_slam_01", .8, .10, .5), ("metal_close_01", .7, .17, .4)], 3.4, F_, .11, 1.25, 1500, air=2.7, deep=True)
for i, (a, b) in enumerate((("cannon_05", "bang_05"), ("cannon_01", "fw_05"))):
    d = 3.8; x = np.zeros(int(SR * d)); put(x, snap(.0004, 1.), 0, 2.2); put(x, decay(rec(a, .46), 3.2), 0, 1.7); put(x, decay(rec(b, .42), 6), .002, 1.5); put(x, boom(120, 24, 1.3, 3.2, 10), 0, 1.7); put(x, decay(band(noise(2.4), 60, 1900), 2.6), .01, .5)
    put(x, grains(3.0, 420, 700, 7000, 1.5, .006), .5, .55); put(x, grains(2.6, 60, 150, 1100, 1.6, .03), .6, .7); e = echo(np.tanh(x * 2.6), d, F_, 900, .10, 1.2); save(f"tank_blast_{i+1}", np.tanh(np.stack([x, x]) * 2.6) + e, .97, .6)
def cylinders(d, rate, k, tone, rough):  # one bark per cylinder, no two alike
    x = np.zeros(int(SR * (d + .2))); n = int((d + .2) * rate); g = [1, .72, .9, .6, 1.05, .78, .85, .66]
    for i in range(n): m = int(SR * .06); q = np.arange(m) / SR; f = tone * (1 + .05 * ((i * 3) % 8 - 4) / 4); put(x, (np.sin(2 * np.pi * f * q) + .6 * np.sin(2 * np.pi * f * 2.1 * q + i) + rough * rng.standard_normal(m) * np.exp(-q * 160)) * np.exp(-q * k) * np.minimum(1, q * 2500), (i + .10 * ((i * 5) % 8 - 4) / 8) / rate, g[i % 8] * rng.uniform(.92, 1.08))
    return x
L_ = 3.2; x = cylinders(L_, 47.5, 62, 78, .5); rat = np.zeros(len(x)); [put(rat, decay(rec("metal_hit_05", 1.5 * rng.uniform(.9, 1.1), .05), 90), at, rng.uniform(.1, .5)) for at in np.arange(0, L_, 1 / 11.875)]
loop("tank_idle", np.tanh(band(x, 30, 2600, 2) * 1.6) + band(rat, 900, 6000) * .16 + band(noise(L_ + .2), 200, 1500)[:len(x)] * .035, .8)
x = cylinders(L_, 118, 95, 122, .9); whir = sum(np.sin(2 * np.pi * f * np.arange(len(x)) / SR + 1.5 * np.sin(2 * np.pi * 3.125 * np.arange(len(x)) / SR)) * a for f, a in ((590, .10), (885, .06), (1180, .04)))
loop("tank_run", np.tanh(band(x, 35, 4200, 2) * 2.1) + whir + band(noise(L_ + .2), 300, 3000)[:len(x)] * .07, .85)
d = 4.; x = np.zeros(int(SR * (d + .25))); steels = ("metal_hit_01", "metal_hit_03", "metal_close_01", "metal_hit_02", "hammer_01", "tools_05")
for i, at in enumerate(np.arange(0, d + .2, 1 / 15.)): put(x, decay(rec(steels[(i * 5) % 6], .62 * rng.uniform(.9, 1.12), .16), 34), at + rng.uniform(0, .012), rng.uniform(.35, 1.) * (1.3 if i % 5 == 0 else 1))
for at in (.35, 1.3, 2.1, 3.15):  # dry pins squealing
    q = t(.42); f = 1750 + 330 * np.sin(2 * np.pi * 2.3 * q + at) + 60 * np.sin(2 * np.pi * 47 * q); put(x, np.sin(2 * np.pi * np.cumsum(f) / SR) * np.sin(np.pi * q / .42)**2 * (.6 + .4 * np.sin(2 * np.pi * 61 * q)), at, .20)
loop("tank_track", np.tanh((x + band(noise(d + .25), 60, 700)[:len(x)] * .25) * 1.4), .85)
q = t(2.25); x = sum(a * np.sin(2 * np.pi * f * q + .8 * np.sin(2 * np.pi * 8 * q)) for f, a in ((312, 1.), (624, .5), (936, .4), (1560, .2))) + band(noise(2.25), 500, 3500) * .5; loop("tank_turret", np.tanh(x * .7), .7)
d = 1.9; x = np.zeros(int(SR * d)); q = t(1.0); put(x, np.tanh(3 * np.sin(2 * np.pi * np.cumsum(150 + 60 * np.sin(2 * np.pi * 6.5 * q)**2) / SR)) * (.6 + .4 * np.sin(2 * np.pi * 6.5 * q)), 0, .35); put(x, decay(rec("metal_hit_01", .9), 20), 0, .7); [put(x, decay(rec("bang_05", .7 * rng.uniform(.9, 1.1), .3), 22), at, g) for at, g in ((.92, 1.), (1.06, .7), (1.15, .85), (1.24, .6), (1.32, .7), (1.39, .5))]; save("tank_start", np.tanh(x * 1.3), .8, .35)
seq("tank_breech_open", 1.6, [("metal_slam_01", .8, 0, 1., 12), ("metal_open_01", .9, .10, .7, 8), ("metal_falling_02", .75, .42, .9, 3), ("metal_hit_02", .8, .55, .6, 9)], .75, 60)
seq("tank_shell_in", 1.1, [("tools_05", .7, 0, .5, 6), ("metal_sheet_03", .7, .12, .35, 7), ("metal_hit_03", .62, .52, 1., 14), ("wood_close_01", .7, .53, .7, 16)], .7, 60)
seq("tank_breech_close", .9, [("metal_close_01", .62, 0, 1., 10), ("metal_slam_01", .72, .05, 1., 12), ("hammer_01", .7, .22, .6, 18)], .85, 60)
seq("tank_hatch", 1.3, [("metal_open_01", .75, 0, .8, 5), ("metal_slam_01", .62, .62, 1., 7), ("metal_close_01", .6, .64, .8, 9)], .8, 60)
d = 1.3; x = np.zeros(int(SR * d)); put(x, decay(rec("metal_slam_01", .5), 6), 0, 1.); put(x, decay(rec("cannon_01", .7), 9), 0, .8); put(x, boom(90, 35, .5, 9), 0, 1.); put(x, rec("metal_sheet_05", .55), .02, .5); save("tank_crash", np.tanh(x * 1.6), .9, .3)
for i in range(2):  # a car going flat
    d = 2.; x = np.zeros(int(SR * d)); [put(x, decay(rec(n, sp * rng.uniform(.9, 1.1)), k), at, g) for n, sp, at, g, k in (("metal_sheet_01", .55, 0, 1., 4), ("metal_sheet_05", .5, .08, .9, 4), ("metal_slam_01", .5, .02, .9, 6), ("wood_breaking_01", .6, .12, .6, 6), ("metal_falling_01", .7, .35, .6, 3), ("metal_sheet_02", .6, .42, .8, 5))]; put(x, grains(1.6, 260, 3000, 13000, 3, .004), .10, .8); put(x, boom(80, 32, .6, 7), 0, .8); save(f"tank_crush_{i+1}", np.tanh(x * 1.7), .9, .4)
# ---- the building: a barrier coming down, and the auto turret
d = 2.2; x = np.zeros(int(SR * d)); [put(x, decay(rec(n, sp * rng.uniform(.9, 1.1)), k), at, g) for n, sp, at, g, k in (("wood_breaking_01", .75, 0, 1., 6), ("wood_breaking_01", .55, .16, .9, 5), ("metal_sheet_02", .7, .30, .5, 5), ("wood_close_01", .5, .42, 1., 7), ("metal_falling_01", .8, .55, .4, 4), ("wood_close_01", .62, .75, .7, 9))]; put(x, grains(1.6, 120, 200, 2600, 2.0, .02), .12, 1.1); put(x, boom(85, 34, .5, 8), .40, .9); save("barrier_fall", np.tanh(x * 1.6), .9, .35)
d = 8 / 9.; x = np.zeros(int(SR * (d + .06)))
for i in range(9): at = i / 9.; put(x, snap(.0004, 1.), at, 1.6); put(x, decay(rec(("shot_02", "bang_05", "fw_05")[i % 3], rng.uniform(1.25, 1.4), .09), 55), at, 1.25); put(x, decay(rec("metal_hit_03", 1.7, .05), 80), at + .035, .22)
loop("turret_fire", np.tanh(x[:int(SR * (d + .03))] * 1.7), .8, .03)
seq("turret_down", .9, [("metal_slam_01", .95, 0, .9, 12), ("metal_hit_02", 1.1, .10, .6, 14), ("tools_05", 1., .28, .6, 9), ("metal_close_01", 1.2, .46, .6, 14)], .75, 60)
# an auto turret torn apart: a smash, its motor howling down and choking, springs and plates flying off, a dying buzz
d = 2.6; x = np.zeros(int(SR * d)); put(x, snap(.0003, 1.), 0, 1.1)
[put(x, decay(rec(n, sp), k), at, g) for n, sp, at, g, k in (("metal_slam_01", .75, 0, 1.2, 7), ("metal_sheet_01", .8, .01, .9, 5), ("metal_hit_02", .7, .13, .9, 9), ("metal_spring_01", 1.0, .20, .9, 5), ("metal_sheet_02", 1.1, .34, .7, 6), ("metal_spring_02", .8, .52, .7, 5), ("metal_falling_01", .9, .62, .8, 4), ("metal_falling_02", 1.1, 1.05, .6, 5), ("metal_hit_04", .8, 1.45, .5, 12), ("metal_hit_05", 1.0, 1.72, .35, 16))]
n = t(1.5); f = 60 + 520 * np.exp(-n * 2.2) * (1 + .10 * np.sin(2 * np.pi * 11 * n)); w = np.tanh(3 * np.sin(2 * np.pi * np.cumsum(f) / SR)) * (.55 + .45 * np.sign(np.sin(2 * np.pi * (24 - 11 * n) * n))) * np.exp(-n * 1.3)
put(x, band(w, 150, 5000), .05, .42); z = band(noise(1.3), 1800, 11000) * (np.sin(2 * np.pi * 50 * t(1.3)) > .55) * (np.interp(t(1.3), np.arange(0, 1.4, .05), rng.random(28)) > .55) * np.exp(-t(1.3) * 1.8); put(x, z, .25, .5); put(x, boom(120, 42, .35, 11), 0, .8)
save("turret_break", np.tanh(x * 1.5), .92, .3)
for i in range(2): seq(f"turret_hit_{i+1}", .6, [("metal_hit_02", .85 + .12 * i, 0, 1., 14), ("metal_sheet_01", 1.15 - .1 * i, .004, .6, 16), ("tools_05", 1.2, .07, .3, 14)], .7, 80)
# ---- version 1.6. Everything below comes last on purpose: what is above keeps its exact random numbers.
def drum(d, f0, k, bend=1.35, skin=.35):  # a great war drum: the skin's own notes (1, 1.59, 2.14 ... times the lowest), slack for a moment after the blow
    q = t(d); f = f0 * (1 + (bend - 1) * np.exp(-q * 26)); ph = 2 * np.pi * np.cumsum(f) / SR; x = sum(g * np.sin(ph * m + i) * np.exp(-q * k * (1 + i * .75)) for i, (m, g) in enumerate(((1, 1.), (1.59, .75), (2.14, .55), (2.30, .4), (2.65, .35), (2.92, .28), (3.60, .18))))
    x += decay(band(noise(d), 180, 1400), 38) * skin; return norm(x * np.minimum(1, q * 1500))
# the Barrett: a war drum struck once with a sledgehammer, still with the whip crack on top, then the drum answering from the hills
for i, (a, b) in enumerate((("shot_02", "fw_05"), ("shot_02", "bang_05"))):
    d = 3.4; x = np.zeros(int(SR * d)); put(x, snap(.00022, 1.1), 0, 2.4); put(x, decay(rec(a, .72 - .03 * i), 24), 0, 1.0); put(x, decay(rec(b, .66), 20), .0004, .7); put(x, decay(rec("wood_hammer_01", .55), 14), .001, .8)
    big = drum(2.2, 63 - 2 * i, 3.6); put(x, big, .0008, 3.0); put(x, drum(.9, 118, 7.5, 1.2, .1), .001, 1.2); x = np.tanh(x * 1.15); L, R = x.copy(), x.copy()
    for at, g in ((.33, .30), (.60, .21), (.98, .14), (1.5, .09)): e = band(big[:int(SR * .7)], 45, 700); put(L, e, at * (1.05 if at > .5 else 1), g * .9); put(R, e, at * (1 if at > .5 else 1.05), g)
    for c in (L, R): c += norm(band(noise(d), 70, 900)) * np.exp(-t(d) * 1.9) * np.minimum(1, t(d) * 20) * .06; put(c, band(rec("metal_slam_01", 1.3, .09), 1200, 12000), .075, .16)
    save(f"gun_m82_{i+1}", np.stack([L, R]), .98, .5)
# ---- footsteps: soft and low, a boot settling into the ground. No hiss: single bright ticks and loud noise sounded like radio static
def settle(d, lo, hi, shape, wob=.35):  # ground giving way: dull noise that swells and sinks, uneven like real sand
    n = band(noise(d), lo, hi, 2); slow = np.interp(t(d), np.linspace(0, d, 14), 1 + wob * rng.uniform(-1, 1, 14)); return norm(n * slow * np.interp(t(d), [q * d for q in shape[0]], shape[1]))
def crumbs(d, count, lo, hi, k): return norm(band(grains(d, count, lo, hi, k, .007), lo, hi, 2) + 1e-9)  # bigger, duller grains
for i in range(6):
    m = rng.uniform(.9, 1.12); a = np.zeros(int(SR * .42)); put(a, norm(band(rec("wood_hit_09", .52 * m, .16), 45, 210, 2)), .004, .75); put(a, settle(.24, 160, 1050, ([0, .16, .45, 1], [0, 1, .45, 0])), 0, .50); put(a, settle(.20, 220, 1500, ([0, .3, .6, 1], [0, .8, .5, 0])), .10 * m, .26); put(a, crumbs(.24, 16, 350, 1900, 9), .03, .10); save(f"step_sand_{i+1}", band(a, 40, 2400, 2), .42, .12)
for i in range(4):
    m = rng.uniform(.92, 1.1); a = np.zeros(int(SR * .32)); put(a, decay(band(rec("wood_hit_05", .62 * m), 70, 900, 2), 34), 0, 1.); put(a, settle(.10, 250, 1500, ([0, .2, 1], [0, 1, 0])), .004, .16); put(a, decay(band(rec("wood_hit_08", .8 * m), 90, 800, 2), 44), .085, .42); save(f"step_road_{i+1}", band(a, 45, 2200, 2), .42, .10)
for i in range(5):
    m = rng.uniform(.92, 1.1); a = np.zeros(int(SR * .45)); put(a, decay(band(rec("wood_hit_01", .60 * m), 70, 1000, 2), 30), 0, 1.); put(a, settle(.14, 250, 1700, ([0, .2, 1], [0, 1, 0])), .006, .20); put(a, decay(band(rec("wood_hit_08", .75 * m), 90, 900, 2), 46), .09, .38); put(a, crumbs(.22, 7, 500, 2300, 9), .10, .09); save(f"step_floor_{i+1}", band(a, 45, 2600, 2), .45, .12)
for i in range(6):
    m = rng.uniform(.85, 1.1); a = np.zeros(int(SR * .66)); put(a, settle(.36, 180, 1100, ([0, .28, .66, 1], [0, .5, 1, 0]), .5), 0, .5); put(a, crumbs(.36, 14, 350, 1700, 5), .04, .10); put(a, norm(band(rec("wood_hit_09", .50 * m, .2), 40, 320, 2)), .33, 1.); save(f"zombie_step_{i+1}", band(a, 40, 2200, 2), .45, .12)
# ---- more voices: what they do close to you, runners screaming, the dead far off at night, and a turret's attackers
for i, q in enumerate((("zombie-3", .86, "monster-9", .6, .8), ("zombie-7", .82, "monster-10", .6, .8), ("zombie-14", .84, "monster-7", .58, .8), ("zombie-22", .80, "monster-11", .55, .9), ("zombie-2", .85, "monster-12", .6, .8), ("zombie-24", .80, "monster-13", .62, .8))): voice(f"zombie_near_{i+1}", *q, .92, .45)
for i, q in enumerate((("zombie-1", 1.12, "monster-2", 1.05, .8), ("zombie-13", 1.18, "monster-18", .95, .7), ("zombie-6", 1.15, "monster-14", 1.0, .8), ("zombie-10", 1.2, "monster-1", 1.05, .7))): voice(f"runner_scream_{i+1}", *q, .95, .3)
for i, q in enumerate((("zombie-9", .52, "monster-15", .42, .5), ("zombie-16", .50, "monster-3", .40, .5), ("zombie-19", .54, "monster-4", .40, .5))):  # heard across the valley: low, long, with the hills in it
    x = band(rec(q[0], q[1]), 90, 1500, 2); u = norm(band(rec(q[2], q[3]), 60, 900, 2)); n = max(len(x), len(u)); a = np.zeros(n + SR * 2); put(a, x, 0, 1.); put(a, u, .05, q[4]); src = a.copy(); [put(a, band(src, 100, 900), at, g) for at, g in ((.27, .4), (.55, .3), (.93, .2), (1.4, .12))]; save(f"zombie_far_{i+1}", a, .7, .6)
# ---- the horror casino: a coin dropped on a coffin lid, and a jackpot on broken music box bells
def bell(f, d, k, g=1.): return g * sum(np.sin(2 * np.pi * f * m * t(d)) * np.exp(-t(d) * k * (1 + j)) / (1 + j) for j, m in enumerate((1, 2.76, 5.40, 8.93)))
for i, f in enumerate((2210, 2480, 2090)):
    a = np.zeros(int(SR * .5)); put(a, bell(f, .4, 13), 0, .7); put(a, bell(f * 1.34, .34, 15), .055, .6); put(a, decay(rec("wood_hit_05", 1.3), 60), 0, .5); put(a, decay(rec("keys_05", 1.5, .2), 14), .02, .5); save(f"coin_{i+1}", a, .55, .1)
a = np.zeros(int(SR * 1.5))
for j, f in enumerate((880, 1046.5, 1244.5, 1480, 1760)): put(a, bell(f * rng.uniform(.988, 1.012), .9, 5.5), j * .062, .6)  # a diminished chord: a prize you should not want
put(a, rec("keys_05", 1.15), .12, .45); [put(a, bell(rng.uniform(1900, 3100), .2, 22), at, .22) for at in np.sort(rng.uniform(.25, .95, 11))]; put(a, boom(74, 50, .8, 5), 0, .35); save("jackpot", a, .7, .4)
# ---- gas lamps
x = band(noise(3.2), 1400, 9000) * (1 + .12 * np.sin(2 * np.pi * 9 * t(3.2))) + band(noise(3.2), 90, 420) * 1.2; loop("lamp_hiss", x, .35)
a = np.zeros(int(SR * 1.)); put(a, decay(rec("hammer_02", 1.8), 80), 0, .5); put(a, band(noise(.9), 60, 700) * np.interp(t(.9), [0, .05, .14, .9], [0, 1, .4, 0]), .06, 1.2); put(a, band(noise(.8), 1500, 7000) * np.interp(t(.8), [0, .08, .8], [0, .5, 0]), .07, .5); put(a, boom(120, 55, .25, 14), .07, .7); save("lamp_light", a, .6, .3)
# ---- the Grave Ray: a wet electric yelp that dives, on top of a firecracker; and its bolt bursting like a jar of lightning
for i in range(3):
    d = .75; m = rng.uniform(.95, 1.06); q = t(d); f = 240 * m + 2700 * m * np.exp(-q * 15) + 260 * np.exp(-q * 5) * np.sin(2 * np.pi * 37 * q); x = np.tanh(2.2 * np.sin(2 * np.pi * np.cumsum(f) / SR) + .8 * np.sin(2 * np.pi * np.cumsum(f * 1.51) / SR)) * np.exp(-q * 7.5) * np.minimum(1, q * 900)
    put(x, snap(.00016, 1.3), 0, 2.2); put(x, decay(rec(("shot_02", "bang_05", "fw_05")[i], 1.3), 34), 0, 1.1); put(x, boom(210, 70, .2, 17), 0, .9); z = band(noise(.5), 2500, 13000) * (np.interp(t(.5), np.arange(0, .52, .012), rng.random(44)) > .62) * np.exp(-t(.5) * 7); put(x, z, .03, .30)
    x = np.tanh(x * 1.5); save(f"gun_ray_{i+1}", np.stack([x, x]) * .8 + echo(x, d, [(.15, .12), (.29, .08)], 2400, .03, 7), .95, .15)
for i in range(2):
    d = 1.7; x = np.zeros(int(SR * d)); put(x, snap(.0003, 1.), 0, 1.8); put(x, decay(rec(("bang_05", "cannon_05")[i], .85), 9), 0, 1.4); put(x, boom(150, 40, .6, 7), 0, 1.4); q = t(1.1); f = 900 * np.exp(-q * 6) + 90 + 50 * np.sin(2 * np.pi * 29 * q); put(x, np.tanh(3 * np.sin(2 * np.pi * np.cumsum(f) / SR)) * np.exp(-q * 5), .004, .6)
    z = band(noise(1.2), 1800, 12000) * (np.interp(t(1.2), np.arange(0, 1.23, .016), rng.random(77)) > .6) * np.exp(-t(1.2) * 3.6); put(x, z, .03, .5); put(x, grains(1.2, 60, 1500, 9000, 4, .004), .08, .4); save(f"ray_blast_{i+1}", np.tanh(x * 1.6), .95, .35)
print("SOUNDS done")

# ---- a new level: strings of firecrackers and the number slamming down
def cracker(m, g): x = np.zeros(int(SR * .5)); put(x, snap(.00012 / m, 1.1), 0, 2.2 * g); put(x, decay(rec(("bang_02", "bang_05", "bang_03", "bang_01")[int(rng.integers(4))], 1.5 * m, .3), 34), 0, 1.0 * g); put(x, decay(band(noise(.25), 900, 6000), 24), .002, .22 * g); return x
for v in range(2):
    d = 2.9; L_, R_ = np.zeros(int(SR * d)), np.zeros(int(SR * d))
    for side in range(2):
        for i in range(13):
            c = cracker(rng.uniform(.85, 1.3), rng.uniform(.55, 1.)); at = .10 + i * .095 + rng.uniform(0, .05); put(L_, c, at, 1. if side == 0 else .45); put(R_, c, at + .0004, 1. if side else .45)
    end = np.zeros(int(SR * 1.2)); put(end, cracker(.55, 1.6)); put(end, boom(130, 42, .5, 9), 0, 1.); put(L_, end, 1.27, .9); put(R_, end, 1.29, .9)
    for at, g in ((.19, .16), (.41, .10), (.77, .06)): e = band(L_ + R_, 120, 1500, 2)[:int(SR * (d - at))]; put(L_, e, at, g); put(R_, e, at * 1.07, g)
    save(f"firecrackers_{v+1}", np.tanh(np.stack([L_, R_]) * .8), .92, .5)
d = 2.6; x = np.zeros(int(SR * d)); put(x, drum(2.4, 46, 2.4), .05, 1.2); put(x, drum(1.6, 69, 4.), .055, .5); put(x, decay(rec("metal_slam_01", .5), 7), .05, .55); put(x, boom(110, 32, 1.1, 4, 14), .05, 1.); [put(x, bell(f, 2.2, 1.6), .06, .10) for f in (110, 164.8, 233.1)]; save("wave_slam", np.tanh(x * 1.3), .9, .5)
# ---- version 1.8 (user, 28 Dec 2026): a real crack for the M40 and the MG 42, a realistic .50 for the Barrett, and the new guns
def shock(rise, fall, d=.02):  # a blast wave as microphones see it: up at once, down through zero, a shallow pull back
    q = t(d); return (1 - q / fall) * np.exp(-1.6 * q / fall) * np.minimum(1, q / rise)
def crackle(d, lo, hi, k, rough=.5):  # torn air: noise in uneven bursts, never a smooth hiss
    x = band(noise(d), lo, hi, 2); g = np.interp(t(d), np.arange(0, d + .002, .0011), 1 + rough * rng.uniform(-1, 1, len(np.arange(0, d + .002, .0011)))); return norm(x * g * np.exp(-t(d) * k))
def hills(dry, d, first, count, spread, hi, lo, gain, wide=.12):  # the shot comes back from the dunes again and again, later ones duller and closer together
    L, R = np.zeros(int(SR * d)), np.zeros(int(SR * d)); at = first
    for i in range(count):
        f = i / count; e = band(dry[:int(.16 * SR)], 50, hi * (lo / hi)**f, 2); g = gain * (1 - f)**1.7 * rng.uniform(.55, 1.); p = rng.uniform(-1, 1); put(L, e, at, g * (1 - .45 * p)); put(R, e, at * (1 + wide * .1 * p), g * (1 + .45 * p)); at += spread * rng.uniform(.35, 1.5) * (1 - .55 * f)
    return np.stack([L, R])
def shot(name, d, crack, air, body, low, extra, drive, back, peak=.97, fade=.4):
    x = np.zeros(int(SR * d)); put(x, snap(*crack[1:]), 0, crack[0]); put(x, shock(.00004, crack[1] * 9), 0, crack[0] * .6)
    for a, g in air + body + low: put(x, a, .0002, g)
    for n, sp, at, g, k in extra: put(x, decay(rec(n, sp), k), at, g)
    x = np.tanh(x * drive); y = np.stack([x, x]) + hills(x, d, *back); save(name, y / np.abs(y).max(), peak, fade)
for i in range(2):  # M40: a whip cracked beside your ear, then the crack running away over the sand
    shot(f"gun_m40_{i+1}", 2.4, (3.6, .00013 + .00002 * i, 1.7), [(crackle(.09, 2600, 15000, 75), 2.1), (crackle(.20, 1100, 6500, 34), .9)], [(crackle(.16, 280, 1500, 42), .8)], [(boom(190, 75, .10, 40), .55)], [("shot_02" if i else "shot_01", 1.35, 0, .8, 45)], 2.2, (.21, 11, .13, 5200, 1100, .20))
for i in range(2):  # Barrett: the blast you feel in the chest. A hard edge, a wall of low noise, then thunder rolling off for seconds
    lows = [(shock(.00008, .0085, .05), 2.6), (boom(88, 31, .75, 5.2, 14), 1.7), (norm(band(noise(1.1), 24, 130, 2) * np.exp(-t(1.1) * 5.5)), 1.5)]
    shot(f"gun_m82_{i+1}", 4.2, (3.4, .00030, 1.2), [(crackle(.16, 1700, 12000, 42), 1.5), (crackle(.42, 500, 4200, 15), 1.15)], [(crackle(.60, 130, 1100, 9), 1.6)], lows, [("cannon_01" if i else "cannon_05", .72, .001, .8, 7), ("metal_slam_01", 1.3, .085, .13, 40)], 1.7, (.26, 22, .19, 1500, 170, .34, .3), .98, .9)
for i in range(5):  # MG 42: each round its own crack; at twenty a second they make the ripping-cloth sound
    shot(f"gun_mg42_{i+1}", .5, (3.4, .00012 + .00001 * i, 1.6), [(crackle(.05, 2400, 15000, 110), 2.0), (crackle(.07, 900, 5200, 75), .9)], [(crackle(.06, 260, 1300, 80), .9)], [(boom(210, 85, .05, 70), .7)], [("metal_hit_05", 1.4, .018, .16, 60)], 2.3, (.13, 6, .055, 3600, 1200, .10), .95, .15)
for i in range(3):  # M4: a sharp, thin, very fast crack with the spring twanging in the stock
    shot(f"gun_m4_{i+1}", .75, (3.2, .00011, 1.8), [(crackle(.06, 2900, 15500, 95), 2.0), (crackle(.12, 1200, 6000, 55), .9)], [(crackle(.09, 350, 1700, 62), .7)], [(boom(230, 95, .06, 60), .6)], [("metal_close_01", 1.7, .026, .14, 50)], 2.1, (.17, 8, .07, 4200, 1300, .13), .95, .2)
for i in range(3):  # Beretta: a flat, dry smack and the slide snapping home
    shot(f"gun_m9_{i+1}", .65, (2.9, .00016, 1.4), [(crackle(.05, 2200, 13000, 100), 1.6), (crackle(.10, 800, 4200, 60), 1.0)], [(crackle(.09, 260, 1300, 58), 1.0)], [(boom(210, 90, .07, 50), .8)], [("metal_hit_04", 1.6, .030, .20, 55), ("tools_08", 1.5, .055, .12, 60)], 1.9, (.18, 6, .08, 2800, 900, .11), .93, .2)
for i in range(2):  # the 20 mm: slower and deeper than the Barrett, with a steel breech slamming behind it
    lows = [(shock(.0001, .011, .06), 2.4), (boom(74, 27, .8, 4.6, 12), 1.8), (norm(band(noise(1.2), 22, 110, 2) * np.exp(-t(1.2) * 5)), 1.4)]
    shot(f"gun_20mm_{i+1}", 3.6, (3.0, .00036, 1.), [(crackle(.18, 1300, 9000, 34), 1.3), (crackle(.45, 380, 3000, 14), 1.2)], [(crackle(.6, 110, 900, 8), 1.6)], lows, [("cannon_01", .6 + .04 * i, .001, .9, 6), ("metal_slam_01", .8, .16, .30, 16)], 1.7, (.30, 18, .2, 1200, 150, .3, .3), .97, .8)
# the perk machines: coins falling, a relay, a bottle rolling out, a jingle on a cracked music box
seq("perk_buy", 1.5, [("tools_08", 1.8, 0, .5, 30), ("tools_05", 1.9, .09, .4, 30), ("metal_hit_04", 1.9, .20, .35, 30), ("metal_close_01", 1.1, .34, .8, 14), ("metal_hit_02", .8, .62, .7, 12)], .8, 90)
def music_box(f, d=1.4): q = t(d); return sum(g * np.sin(2 * np.pi * f * m * q * (1 + .002 * np.sin(2 * np.pi * 5.1 * q))) * np.exp(-q * (3 + 2.4 * m)) for m, g in ((1, 1.), (2.76, .35), (5.4, .18), (8.9, .07)))
x = np.zeros(int(SR * 3.0))
for i, (n, at) in enumerate(((0, 0), (3, .20), (7, .40), (6, .62), (3, .95), (-1, 1.30))): put(x, music_box(587.3 * 2**(n / 12) * rng.uniform(.994, 1.006)), at, .8)  # minor, and a little out of tune
L = x + .3 * np.roll(x, int(.031 * SR)); R = x + .3 * np.roll(x, int(.047 * SR)); save("perk_jingle", np.stack([L, R]), .7, .5)
x = band(noise(2.0), 60, 900, 2) * .15 + sum(g * np.sin(2 * np.pi * 50 * m * t(2.0)) for m, g in ((1, .5), (2, 1.), (4, .35), (6, .2), (12, .1))) * (1 + .1 * np.sin(2 * np.pi * 1.5 * t(2.0))); n = int(.1 * SR); x[:n] = x[:n] * np.linspace(0, 1, n) + x[-n:] * np.linspace(1, 0, n); x = x[:-n]
with wave.open(f"{OUT}/perk_hum.wav", "wb") as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((norm(x, .5) * 32767).astype("<i2").tobytes())
for i in range(2):  # SPAS-12: a fat, flat bang, wider and lower than the rifles, and the bolt clacking after it
    lows = [(shock(.00006, .006, .04), 1.7), (boom(135, 48, .28, 13, 20), 1.3)]
    shot(f"gun_spas12_{i+1}", 1.7, (3.1, .00020, 1.3), [(crackle(.10, 1900, 12500, 60), 1.7), (crackle(.24, 600, 4200, 26), 1.2)], [(crackle(.28, 170, 1100, 20), 1.3)], lows, [("shot_02", .85 + .06 * i, 0, .8, 24), ("metal_close_01", 1.2, .075, .30, 30), ("metal_hit_04", 1.3, .150, .22, 40)], 1.9, (.22, 12, .13, 2200, 500, .22), .96, .35)
# ---- zombies on the tank, as heard from inside it: fists and knees on thick plate, boots sliding off steel
for i in range(4): m = 1 + .09 * (i - 1.5); a = np.zeros(int(SR * .9)); put(a, boom(150 * m, 62 * m, .8, 7), 0, 1.); put(a, band(decay(rec(("metal_slam_01", "metal_hit_02", "metal_slam_01", "metal_hit_04")[i], .55 * m, .8), 9), 70, 1500), 0, .9); save(f"hull_bang_{i + 1}", a, .85, .1)
for i in range(3): d = .55 + .1 * i; a = band(noise(d), 300 + 90 * i, 2600, 2) * np.clip(np.sin(np.pi * t(d) / d), 0, 1)**.7 * (.55 + .45 * np.abs(np.sin(2 * np.pi * (31 + 6 * i) * t(d)))); put(a, band(decay(rec("metal_sheet_01", .8 + .12 * i, d), 5), 200, 3000), .02, .5); save(f"hull_scrape_{i + 1}", a, .6, .08)
# ---- the minigun turret: an electric motor winding up (its pitch is raised in the game), and fifty rounds a second torn off a roll
d = 2.; q = t(d + .3); x = sum(a * np.sin(2 * np.pi * f * q + b * np.sin(2 * np.pi * 50 * q)) for f, a, b in ((400, .9, .5), (800, .6, .8), (1200, .30, .6), (2000, .18, 1.), (150, .8, .2))) * (1 + .22 * np.sin(2 * np.pi * 50 * q)) + band(noise(d + .3), 700, 5000) * (.5 + .35 * np.sin(2 * np.pi * 50 * q)); loop("minigun_spin", np.tanh(x * .7), .7)
d = 1.; x = np.zeros(int(SR * (d + .05)))
for i in range(51): at = i / 50.; g = rng.uniform(.85, 1.1); put(x, snap(.00035, 1.), at, 1.7 * g); put(x, decay(rec(("shot_02", "bang_05", "fw_05")[i % 3], rng.uniform(.95, 1.12), .07), 48), at, 1.1 * g); put(x, boom(150, 70, .05, 40), at, .9 * g)
loop("minigun_fire", np.tanh((x + band(noise(d + .05), 60, 420) * .30) * 1.5), .92, .02)
x = np.zeros(int(SR * 1.2)); put(x, decay(rec("metal_close_01", .8), 9), 0, .9); put(x, decay(rec("metal_hit_03", .7), 14), .09, .8); put(x, np.sin(2 * np.pi * np.cumsum(60 + 260 * t(1.0)) / SR) * np.minimum(1, t(1.0) * 6) * np.exp(-t(1.0) * 2.2), .12, .5); save("minigun_start", np.tanh(x), .7, .3)
# ---- the empty brass of the 20 mm hitting concrete: a thick tube rings high and short, then skips and rolls
for i in range(5):
    d = .9; m = rng.uniform(.92, 1.10); a = np.zeros(int(SR * d))
    def ding(f, k, g): return g * sum(np.sin(2 * np.pi * f * r * t(d) + rng.uniform(0, 6)) * np.exp(-t(d) * k * q) * w for r, q, w in ((1, 1., 1.), (2.32, 1.5, .55), (3.87, 2.2, .35), (5.6, 3.2, .20)))
    for at, g in ((0, 1.), (rng.uniform(.05, .08), .28), (rng.uniform(.13, .17), .16)): put(a, ding(2150 * m * rng.uniform(.98, 1.02), 13, g), at); put(a, decay(band(noise(.02), 1500, 9000), 260), at, .9 * g); put(a, boom(420, 260, .05, 70), at, .5 * g)
    put(a, band(grains(.5, 26, 2200, 8000, 7), 1500, 9000), .10, .35); save(f"case_drop_{i + 1}", np.tanh(a * 1.2), .75, .12)
