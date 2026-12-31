"""The movements every zombie shares: recorded walks and runs (Rocketbox) bent into something dead, plus crawling, attacks,
stumbles and falls made here. Run: Blender -b --factory-startup -P tools/make_moves.py
Writes assets/models/zombies/moves.glb: the bare skeleton with all clips, and prints the pace of each for people.cfg."""
import bpy, math, os, sys
from mathutils import Matrix, Vector, Quaternion
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); sys.path.insert(0, f"{ROOT}/tools")
import make_people as mp
FPS = 30; C = mp.offsets(); NAMES = list(mp.BONES)
# degrees. x: arms and legs swing forward, the back and head bend backward. y: sideways. z: twist. For the jaw, x opens it
R = lambda x=0, y=0, z=0: Quaternion((0, 0, 1), math.radians(z)) @ Quaternion((0, 1, 0), math.radians(y)) @ Quaternion((1, 0, 0), math.radians(-x))
S = lambda t, p=0.: math.sin(2 * math.pi * (t + p))
def e(a, b, t): k = min(1, max(0, (t - a) / (b - a))); return k * k * (3 - 2 * k)
# ---- read the recordings: how every bone is turned in the world, travel taken out
def record(file, first=None, last=None):
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.fbx(filepath=f"{ROOT}/assets_src/moves/{file}.max.fbx"); sc = bpy.context.scene
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE"); helper = bpy.data.objects["MotionExtractionHelper"]; a, b = map(int, max((x.frame_range for x in bpy.data.actions), key=lambda q: q[1])); out = []; h0 = None
    for f in range(first or a, (last or b) + 1):
        sc.frame_set(f); h = helper.matrix_world; h0 = h0 or h.to_translation(); q = h.to_quaternion() if f == (first or a) else q0; q0 = q
        G = {n: (arm.matrix_world @ arm.pose.bones["Bip01 " + src].matrix).to_quaternion() @ C[n] for n, (src, _p, _t) in mp.BONES.items() if "Bip01 " + src in arm.pose.bones}
        hip = (arm.matrix_world @ arm.pose.bones["Bip01 Pelvis"].matrix).to_translation() - (h.to_translation()); out.append((G, Vector((hip.x, hip.y, hip.z))))
    d = (h.to_translation() - h0); pace = Vector((d.x, d.y)).length / max(1, (len(out) - 1) / FPS); return out, pace
TAKES = {"walk_a": "m_walk_bruised", "walk_b": "m_walk_drunk", "walk_c": "f_walk_injured", "walk_d": "m_walk_slow_01", "walk_e": "f_walk_drunk", "walk_f": "f_walk_bruised",
    "run_a": "m_run_injured", "run_b": "f_run_injured", "run_c": "m_run_fast_01", "run_d": "m_run_fast_01", "run_e": "m_run_fast_01"}
rec = {k: record(v) for k, v in TAKES.items()}; idle, _ = record("m_idle_drunk_01", 200, 200)
mp.load("Male_Adult_01"); A = mp.axes(next(o for o in bpy.data.objects if o.type == "ARMATURE"))
for o in list(bpy.data.objects): bpy.data.objects.remove(o)
arm = mp.our_rig(A, C); arm.name = "Rig"; rest = {b.name: b.matrix_local.to_quaternion() for b in arm.data.bones}; HIP = arm.data.bones["Hips"].head_local.copy(); PAR = {n: mp.BONES[n][1] for n in NAMES}
for pb in arm.pose.bones: pb.rotation_mode = "QUATERNION"
arm.animation_data_create(); bpy.context.scene.render.fps = FPS
LEG = (arm.data.bones["UpperLeg.L"].length, arm.data.bones["LowerLeg.L"].length); OFF = {n: rest[PAR[n]].inverted() @ (arm.data.bones[n].head_local - arm.data.bones[PAR[n]].head_local) for n in NAMES if PAR[n]}
def place(G, hip):  # joint positions from turns
    P = {}
    for n in NAMES: P[n] = hip.copy() if not PAR[n] else P[PAR[n]] + G[PAR[n]] @ OFF[n]
    return P
def write(name, frames, loop):
    a = bpy.data.actions.new(name); a.use_fake_user = True; arm.animation_data.action = a; last = {}
    for i, (G, hip) in enumerate(frames):
        for n in NAMES:
            g = G[n]; p = PAR[n]; loc = (G[p].inverted() @ g) if p else g; base = (rest[p].inverted() @ rest[n]) if p else rest[n]; q = base.inverted() @ loc
            if n in last and last[n].dot(q) < 0: q = -q
            last[n] = q; pb = arm.pose.bones[n]; pb.rotation_quaternion = q; pb.keyframe_insert("rotation_quaternion", frame=i)
        pb = arm.pose.bones["Hips"]; pb.location = rest["Hips"].inverted() @ (hip - HIP); pb.keyframe_insert("location", frame=i)
def under(m, n):  # is bone m bone n, or hanging from it
    while m and m != n: m = PAR[m]
    return m == n
SUB = {n: [m for m in NAMES if under(m, n)] for n in NAMES}
def bend(G, turns):  # turn a bone, in the body's own directions, and everything hanging from it
    G = dict(G)
    for n in NAMES:
        if n in turns:
            q = turns[n].inverted() if n == "Jaw" else turns[n]
            for m in SUB[n]: G[m] = q @ G[m]
    return G
def smooth_loop(fr, blend=5):  # make the last frames run into the first
    n = len(fr) - 1; out = []
    for i in range(n):
        k = max(0, (i - (n - blend)) / blend); G, h = fr[i]; G0, h0 = fr[0]; Gn, hn = fr[n]
        out.append(({b: G[b].slerp((G0[b] @ Gn[b].inverted()) @ G[b], k) for b in G}, h + (h0 - hn) * k))
    out.append(out[0]); return out
def full(G): G = dict(G); G.setdefault("Jaw", G["Head"] @ rest["Head"].inverted() @ rest["Jaw"]); return G
# what death adds to each walk: lean, head roll, how far each arm reaches, sway
STYLE = {"walk_a": (9, 16, 0, 12, 1.), "walk_b": (6, -20, 34, 8, 1.3), "walk_c": (14, 12, 8, 46, 1.), "walk_d": (17, -26, 52, 58, .8), "walk_e": (11, 24, 4, 20, 1.2), "walk_f": (20, -12, 66, 14, 1.)}
print("PACES")
for k, (fr, pace) in rec.items():
    fr = smooth_loop([(full(G), h) for G, h in fr]); n = len(fr) - 1; out = []
    for i, (G, h) in enumerate(fr):
        t = i / n
        if k in STYLE:
            lean, roll, la, ra, sw = STYLE[k]
            G = bend(G, {"Spine": R(-lean * .5 + 2 * S(t, .1), 3 * sw * S(t, .05)), "Chest": R(-lean * .5, -2 * sw * S(t, .05), 4 * sw * S(t, .3)), "Neck": R(-9 + 3 * S(2 * t)), "Head": R(lean * .8 + 15 + 5 * S(t, .4), roll + 5 * S(t, .15), 5 * S(t, .6)),
                "UpperArm.L": R(la + 4 * S(t, .2), 0, 4 * S(t)), "LowerArm.L": R(la * .28 + 6 * S(t, .55)), "Hand.L": R(-la * .7 + 9 * S(2 * t, .1), 0, 9 * S(t, .8)), "UpperArm.R": R(ra + 5 * S(t, .6)), "LowerArm.R": R(ra * .3 + 5 * S(t, .1)), "Hand.R": R(-ra * .7 + 9 * S(2 * t, .4), 0, 9 * S(t, .3)), "Jaw": R(-3 + 6 * S(t, .3))})
        else:
            a, roll = {"run_a": (26, 0), "run_b": (44, 0), "run_c": (12, 6), "run_d": (58, -18), "run_e": (74, 14)}[k]
            G = bend(G, {"Spine": R(-7), "Chest": R(-6, 0, 5 * S(t)), "Neck": R(-6), "Head": R(27 + 4 * S(2 * t), roll + 9 * S(t, .3), 6 * S(t, .5)), "UpperArm.L": R(a, 0, 0), "UpperArm.R": R(a * .7), "Hand.L": R(-16 + 10 * S(2 * t)), "Hand.R": R(-16 + 10 * S(2 * t, .5)), "Jaw": R(6 + 7 * S(t, .2))})
        out.append((G, h))
    write(k + "-loop", out, True); print("  %s %.2f m/s %.2f s" % (k, pace, n / FPS))
# ---- everything below starts from a tired, slumped stand taken from the drunk man
G0, h0 = idle[0]; G0 = bend(full(G0), {"Spine": R(-8), "Chest": R(-7), "Neck": R(-6), "Head": R(24, 10), "UpperArm.L": R(20), "UpperArm.R": R(12)}); h0 = Vector((0, 0, h0.z))
def legs(G, hip, feet):  # bend hips and knees so that each foot stands where it should
    G = dict(G)
    for s, foot in feet.items():
        u, l, f, t = (f"{x}.{s}" for x in ("UpperLeg", "LowerLeg", "Foot", "Toe")); a = hip + G["Hips"] @ OFF[u]; v = foot - a; d = min(max(v.length, .15), sum(LEG) - .002); v.normalize()
        k = math.acos(max(-1, min(1, (LEG[0]**2 + d * d - LEG[1]**2) / (2 * LEG[0] * d)))); fwd = G["Hips"] @ rest["Hips"].inverted() @ Vector((0, -1, 0)); ax = v.cross(fwd).normalized(); up = Quaternion(ax, k) @ v; lo = (foot - (a + up * LEG[0])).normalized()
        for b, want in ((u, up), (l, lo)): G[b] = (G[b] @ Vector((0, 1, 0))).rotation_difference(want) @ G[b]
        flat = Vector((0, 0, 1)).rotation_difference(Vector((0, 0, 1))); G[f] = rest[f] if foot.z < .2 else G[l] @ rest[l].inverted() @ rest[f]; G[t] = G[f] @ rest[f].inverted() @ rest[t]
    return G
P0 = place(G0, h0); FEET = {s: Vector((P0[f"Foot.{s}"].x, P0[f"Foot.{s}"].y, .10)) for s in "LR"}; FEET["L"] += Vector((.02, -.10, 0)); FEET["R"] += Vector((-.02, .08, 0))
def clip(name, seconds, fn): n = round(seconds * FPS); write(name, [fn(i / n) for i in range(n + 1)], False)
def attack(side):
    o = "R" if side == "L" else "L"; m = 1 if side == "L" else -1
    def f(t):  # lunge from the hips, both arms, one leading; head goes for the throat
        up = e(0, .36, t) * (1 - e(.40, .54, t)); hit = e(.40, .54, t) * (1 - e(.68, 1, t)); hip = h0 + Vector((0, -.17 * hit + .05 * up, -.07 * hit - .02 * up))
        G = bend(G0, {"Hips": R(-6 * hit, 0, 10 * m * (up - hit)), "Spine": R(9 * up - 15 * hit, 0, 12 * m * (up - hit)), "Chest": R(10 * up - 15 * hit, 0, 12 * m * (up - hit)), "Neck": R(-6 * hit), "Head": R(8 * up + 16 * hit, -8 * m * hit), "Jaw": R(4 * up + 17 * hit),
            f"UpperArm.{side}": R(98 * up + 80 * hit, 0, -14 * m * hit), f"LowerArm.{side}": R(52 * up - 6 * hit), f"Hand.{side}": R(-40 * up + 20 * hit), f"UpperArm.{o}": R(58 * up + 66 * hit, 0, 10 * m * hit), f"LowerArm.{o}": R(46 * up + 12 * hit), f"Hand.{o}": R(-30 * up + 10 * hit)})
        feet = dict(FEET); feet[side] = FEET[side] + Vector((0, -.24 * hit, .07 * math.sin(math.pi * e(.36, .54, t)) * (1 - e(.54, .56, t)))); return legs(G, hip, feet), hip
    return f
clip("attack_a", 1.25, attack("L")); clip("attack_b", 1.25, attack("R"))
def stagger(m):
    def f(t):
        k = e(0, .20, t) * (1 - e(.32, 1, t)); hip = h0 + Vector((.05 * m * k, .13 * k, -.05 * k))
        G = bend(G0, {"Hips": R(7 * k, 5 * m * k, 9 * m * k), "Spine": R(17 * k, 6 * m * k, 13 * m * k), "Chest": R(15 * k, 0, 13 * m * k), "Neck": R(-10 * k), "Head": R(-26 * k, 8 * m * k), "Jaw": R(12 * k), "UpperArm.L": R(34 * k, -30 * k), "LowerArm.L": R(26 * k), "UpperArm.R": R(18 * k, 34 * k), "LowerArm.R": R(30 * k)})
        feet = dict(FEET); s = "R" if m > 0 else "L"; feet[s] = FEET[s] + Vector((0, .20 * k, .05 * math.sin(math.pi * e(0, .2, t)) * (1 - e(.2, .22, t)))); return legs(G, hip, feet), hip
    return f
clip("stagger_a", .7, stagger(1)); clip("stagger_b", .7, stagger(-1))
# crawling: flat on the belly, dragging itself by the hands
def crawl(t, reach=0.):
    G = bend({n: rest[n] for n in NAMES}, {"Hips": R(-80, 4 * S(t), 7 * S(t)), "Spine": R(6, 0, 5 * S(t)), "Spine1": R(8, 0, 6 * S(t)), "Chest": R(12, 0, 7 * S(t)), "Neck": R(20), "Head": R(26 + 4 * S(2 * t), 10 * S(t, .1), -8 * S(t)), "Jaw": R(6 + 6 * S(t, .3))}); hip = Vector((.02 * S(t), .30, .135 + .012 * S(2 * t))); turn = {}
    for s, ph, m in (("L", 0, 1), ("R", .5, -1)):
        r = S(t, ph) + (reach if s == "R" else 0); lift = max(0, S(t, ph + .25)); want_u = Vector((m * (.62 - .18 * r), -.75 * r - .30, -.28 + .20 * lift)).normalized(); want_l = Vector((m * (-.20 - .15 * r), -.92, -.30 + .22 * lift + .1 * r)).normalized()
        for b, w in ((f"UpperArm.{s}", want_u), (f"LowerArm.{s}", want_l), (f"Hand.{s}", Vector((m * -.05, -1, -.10 + .3 * lift)).normalized())):
            q = (G[b] @ Vector((0, 1, 0))).rotation_difference(w); 
            for x in SUB[b]: G[x] = q @ G[x]
        knee = max(0, S(t, ph + .5)); q = R(0, 0, 0); G = bend(G, {f"UpperLeg.{s}": Quaternion((0, 0, 1), math.radians(m * (6 + 10 * knee))) @ R(7), f"LowerLeg.{s}": R(6 - 4 * knee), f"Foot.{s}": R(-48)})
    return G, hip
n = round(1.5 * FPS); write("crawl-loop", [crawl(i / n) for i in range(n + 1)], True)
def crawl_attack(t):
    up = e(0, .4, t) * (1 - e(.45, .6, t)); G, h = crawl(.25, 0); hit = e(.45, .6, t) * (1 - e(.7, 1, t)); return bend(G, {"Chest": R(14 * up, 0, -14 * up), "Head": R(4 * up), "Jaw": R(14 * hit + 5 * up), "UpperArm.R": R(48 * up - 6 * hit, 0, 0), "LowerArm.R": R(20 * up)}), h
clip("crawl_attack", 1.1, crawl_attack)
def crawl_death(t):
    k = e(0, .55, t); G, h = crawl(.1); return bend(G, {"Chest": R(-13 * k), "Neck": R(-19 * k), "Head": R(-17 * k, 26 * k), "Jaw": R(8 * k), "UpperArm.L": R(0, 0, 14 * k)}), h - Vector((0, 0, .02 * k))
clip("crawl_death", .7, crawl_death)
# ---- climbing into the tank (user, 28 Dec 2026): up the side hand over hand, on all fours to the hatch, prising it open, in head first
ARM = (arm.data.bones["UpperArm.L"].length, arm.data.bones["LowerArm.L"].length)
def hold(G, hip, hands, out_=.8):  # bend shoulders and elbows so that each hand is where it should be
    G = dict(G); P = place(G, hip)
    for s, (goal, point) in hands.items():
        u, l, h = (f"{x}.{s}" for x in ("UpperArm", "LowerArm", "Hand")); m = 1 if s == "L" else -1; a = P[u]; v = goal - a; d = min(max(v.length, .12), sum(ARM) - .004); v.normalize()
        k = math.acos(max(-1, min(1, (ARM[0]**2 + d * d - ARM[1]**2) / (2 * ARM[0] * d)))); body = G["Chest"] @ rest["Chest"].inverted(); pole = body @ Vector((m * out_, .55, -.45)); ax = v.cross(pole).normalized()
        up = Quaternion(ax, k) @ v; lo = (goal - (a + up * ARM[0])).normalized()
        for b, want in ((u, up), (l, lo), (h, point)):
            q = (G[b] @ Vector((0, 1, 0))).rotation_difference(want)
            for x in SUB[b]: G[x] = q @ G[x]
    return G
KEEP = ("f", "z", "lean", "spine", "head", "twist", "jaw", "roll")
def between(keys, t):  # keys: (time, {what: value}); a soft start and stop at each, unless the key says go: straight through
    names = {k for _, d in keys for k in d}; out = {}
    for n in names:
        ks = [(a, d[n]) for a, d in keys if n in d]; vec = isinstance(ks[0][1], tuple); L = [(a, Vector(v) if vec else v) for a, v in ks]
        i = max([j for j, (a, _) in enumerate(L) if a <= t] or [0]); a, v0 = L[i]
        if i == len(L) - 1: out[n] = v0; continue
        b, v1 = L[i + 1]; k = (t - a) / (b - a); s0 = (v1 - L[i - 1][1]) / (b - L[i - 1][0]) if i else (v1 - v0) * 0; s1 = (L[i + 2][1] - v0) / (L[i + 2][0] - a) if i + 2 < len(L) else (v1 - v0) * 0
        w = b - a; out[n] = v0 * (2 * k**3 - 3 * k * k + 1) + s0 * (w * (k**3 - 2 * k * k + k) * .6) + v1 * (3 * k * k - 2 * k**3) + s1 * (w * (k**3 - k * k) * .6)
    return out
def acted(o, t, palm=(0, -.9, -.42)):  # o: one moment. f = forward, z = up, hands and feet as (side, forward, up)
    lean = o["lean"]; tw = o.get("twist", 0); ro = o.get("roll", 0); sp = o.get("spine", 0)
    G = bend({n: rest[n] for n in NAMES}, {"Hips": R(-lean, ro, tw)}); G = bend(G, {"Spine": R(-sp * .4, -ro * .3, -tw * .5), "Spine1": R(-sp * .3, 0, -tw * .4), "Chest": R(-sp * .3, 0, -tw * .5), "Neck": R(o["head"] * .45), "Head": R(o["head"] * .55 , 9 * S(t * 1.3, .2), 6 * S(t, .4)), "Jaw": R(o.get("jaw", 7))})
    hip = Vector((o.get("x", 0), -o["f"], o["z"])); feet = {s: Vector((o["foot" + s][0], -o["foot" + s][1], o["foot" + s][2])) for s in "LR"}; G = legs(G, hip, feet)
    for s in "LR":  # feet point down and back unless they stand
        if feet[s].z > .2 or lean > 40: G[f"Foot.{s}"] = R(o.get("toe", -lean * .55)) @ rest[f"Foot.{s}"]; G[f"Toe.{s}"] = R(o.get("toe", -lean * .55) + 22) @ rest[f"Toe.{s}"]
    P = {}
    for s in "LR": q = o["hand" + s]; P[s] = (Vector((q[0], -q[1], q[2])), Vector(o.get("palm", palm)).normalized())
    return hold(G, hip, P), hip
CLIMB = [(0, dict(f=0, z=.93, lean=8, spine=14, head=20, twist=0, handL=(.27, .20, .95), handR=(-.27, .16, .92), footL=(.11, .02, .10), footR=(-.11, -.08, .10), palm=(0, -.5, -.85), roll=0)),
    (.09, dict(f=.05, z=.90, lean=4, spine=2, head=36, twist=-8, handL=(.27, .30, 1.15), handR=(-.24, .36, 1.70), palm=(0, -.4, .9))),
    (.16, dict(f=.10, z=.90, lean=5, spine=0, head=32, twist=-10, roll=5, handL=(.24, .38, 1.60), handR=(-.26, .60, 2.00), footL=(.12, .06, .10), palm=(0, -.9, .1))),
    (.24, dict(f=.13, z=.93, lean=6, spine=2, head=28, twist=4, roll=0, handL=(.25, .60, 2.00), handR=(-.26, .60, 2.00), footL=(.15, .34, .50), footR=(-.12, 0, .10), palm=(0, -.95, -.2))),
    (.36, dict(f=.15, z=1.14, lean=10, spine=10, head=24, twist=9, roll=-6, footL=(.15, .38, .55), footR=(-.14, .10, .30), jaw=14)),
    (.45, dict(f=.13, z=1.26, lean=12, spine=12, head=24, twist=-6, roll=5, handL=(.25, .61, 2.00), footL=(.15, .38, .55), footR=(-.17, .40, .88))),
    (.55, dict(f=.18, z=1.50, lean=26, spine=16, head=26, twist=-9, roll=6, handL=(.27, .70, 2.00), handR=(-.27, .60, 2.00), footL=(.13, .22, .80), footR=(-.17, .40, .92))),
    (.64, dict(f=.28, z=1.78, lean=52, spine=18, head=34, twist=4, roll=0, handL=(.30, .92, 2.00), handR=(-.28, .82, 2.00), footL=(.15, .12, 1.12), footR=(-.17, .34, 1.10), jaw=5)),
    (.76, dict(f=.52, z=2.12, lean=70, spine=8, head=44, twist=10, roll=-7, handL=(.29, 1.10, 2.00), handR=(-.27, 1.24, 2.00), footL=(.17, .02, 1.62), footR=(-.24, .20, 2.06))),
    (.88, dict(f=.84, z=2.36, lean=74, spine=6, head=46, twist=-7, roll=5, handL=(.26, 1.52, 2.00), handR=(-.27, 1.30, 2.00), footL=(.17, .26, 2.12), footR=(-.17, .36, 2.05))),
    (1, dict(f=1.10, z=2.42, lean=76, spine=6, head=46, twist=0, roll=0, handL=(.24, 1.62, 2.00), handR=(-.24, 1.70, 2.00), footL=(.14, .64, 2.06), footR=(-.14, .56, 2.06)))]
TIMES = [0, .23, .42, .62, .94, 1.17, 2.28, 2.55, 2.92, 3.26, 3.6]; CLIMB = [(a / 3.6, d) for a, (_, d) in zip(TIMES, CLIMB)]  # seconds
CLIMB += [(a / 3.6, d) for a, d in [  # a boot skids off the track and it hangs by one hand, kicking, before it finds a hold again
    (1.36, dict(z=.99, f=.02, lean=2, spine=-4, twist=20, roll=-11, head=30, handL=(.36, .30, 1.42), handR=(-.25, .60, 2.00), footL=(.17, .22, .34), footR=(-.13, .20, .30), jaw=22)),
    (1.58, dict(z=1.01, f=.07, twist=12, roll=-5, handL=(.30, .56, 1.86), footL=(.15, .36, .62), footR=(-.17, .10, .52))),
    (1.74, dict(z=1.04, f=.09, twist=-4, roll=5, handL=(.25, .61, 2.00), handR=(-.25, .60, 2.00), footL=(.15, .37, .40), footR=(-.17, .38, .84), jaw=16)),
    (1.90, dict(z=1.10, twist=6, roll=-4, footL=(.15, .37, .66), footR=(-.17, .38, .62))),
    (2.06, dict(z=1.24, f=.14, lean=14, spine=12, footL=(.15, .37, .60), footR=(-.17, .40, .90), jaw=8))]]; CLIMB.sort(key=lambda k: k[0])
def fours(t):  # hands and knees; a hand and the knee across move together
    o = dict(f=0, z=.44 + .015 * S(2 * t) - .045 * max(0, S(t, .55))**2, lean=76 + 5 * max(0, S(t, .5)), spine=6, head=40 + 9 * S(t), twist=10 * S(t, .1), roll=9 * S(t, .35), jaw=8)
    for s, ph, m in (("L", 0, 1), ("R", .5, -1)):
        u = (t + ph) % 1; a = (.17 - .68 * u) if u < .5 else -.17 + .34 * e(.5, 1, u); up = .10 * math.sin(math.pi * max(0, (u - .5) * 2)); o["hand" + s] = (m * .24, .56 + a, .02 + up)
        u = (t + ph + .5) % 1; a = (.17 - .68 * u) if u < .5 else -.17 + .34 * e(.5, 1, u); up = .05 * math.sin(math.pi * max(0, (u - .5) * 2)); o["foot" + s] = (m * .14, -.50 + a, .08 + up)
    return acted(o, t)
clip("tank_climb", 3.6, lambda t: acted(between(CLIMB, t), t)); n = FPS; write("tank_fours-loop", [fours(i / n) for i in range(n + 1)], True)
# ---- a ladder (user, 31 Dec 2026): one round takes it up .6 m, two rungs; the body stands still here, the game lifts it. Rungs .40 ahead, every .3 m
def ladder(t):
    o = dict(f=.03 + .015 * S(2 * t), z=.99 + .012 * S(2 * t, .2), x=.03 * S(t, .1), lean=9, spine=6, head=34 + 5 * S(t, .3), twist=8 * S(t, .05), roll=6 * S(t, .3), jaw=10 + 5 * S(2 * t), toe=6, palm=(0, -.75, .55)); grip = .64
    for s, ph, m in (("L", 0, 1), ("R", .5, -1)):
        def at(u, top): k = e(0, 1, (u - grip) / (1 - grip)); return (top - .6 * u, 0.) if u < grip else (top - .6 * grip + .6 * grip * k, math.sin(math.pi * (u - grip) / (1 - grip)))
        h, a = at((t + ph) % 1, 1.80); o["hand" + s] = (m * .17, .40 - .12 * a, h + .04 * a); h, a = at((t + ph + .5) % 1, .72); o["foot" + s] = (m * .12, .27 - .16 * a, h + .03 * a)
    return acted(o, t)
write("ladder-loop", [ladder(i / FPS) for i in range(FPS + 1)], True)
FAR = .62  # the middle of the hatch lies this far ahead of a zombie kneeling beside it, its lids .10 above the roof
def lids(t): return .17 * e(.36, .43, t) * (1 - e(.45, .475, t)) + .28 * e(.54, .66, t) + .72 * e(.68, .80, t)  # how far open; Zombie.lids in the game says the same
def heave(t):  # two blows on the lid, a pull that fails, then the pull that does it
    th = 2.1 * lids(t); come = e(0, .08, t); grip = 1 - e(.76, .86, t); strain = (e(.33, .38, t) * (1 - e(.44, .46, t)) + e(.52, .58, t) * (1 - e(.70, .80, t))); shake = strain * math.sin(t * 150); peer = e(.86, 1, t); drop = e(.445, .475, t) * (1 - e(.48, .54, t))
    blow = lambda c: math.sin(math.pi * min(1, max(0, (t - c + .075) / .10)))**1.5 if t < c + .025 else 0; hitR, hitL = blow(.17), blow(.28); up = max(hitR, hitL)
    o = dict(f=-.02 - .13 * come + .10 * peer - .09 * strain + .04 * drop, z=.44 + .10 * come + .11 * strain - .02 * peer - .04 * drop + .006 * shake, lean=76 - 34 * come - 16 * strain - 12 * up + 32 * peer + 9 * drop, spine=6 + 26 * come - 24 * strain, head=46 - 34 * come + 20 * strain - 16 * peer, twist=3 * shake + 16 * hitR - 16 * hitL, roll=2 * shake, jaw=6 + 22 * strain + 10 * up, footL=(.15, -.50, .08), footR=(-.15, -.46 + .05 * strain, .08))
    for s, m, h in (("L", 1, hitL), ("R", -1, hitR)):
        edge = Vector((m * (.325 - .30 * math.cos(th)), FAR - .06, .085 + .30 * math.sin(th))); rim = Vector((m * .27, FAR - .28, .10)); start = Vector((m * .24, .56, .02)); fist = Vector((m * .13, FAR - .02, .12)); g = fist.lerp(edge, e(.29, .34, t)).lerp(rim, 1 - grip)
        o["hand" + s] = tuple(start.lerp(g, come) + Vector((m * .06 * h, -.12 * h, .46 * h)))
    return acted(o, t, (0, -.8, -.6))
clip("tank_heave", 2.6, heave); LAST = dict(f=-.05, z=.52, lean=74, spine=32, head=-4, twist=0, roll=0, jaw=6, handL=(.27, FAR - .28, .10), handR=(-.27, FAR - .28, .10), footL=(.15, -.50, .08), footR=(-.15, -.46, .08), palm=(0, -.8, -.6), toe=-41.)
TOPPLE = [(0, LAST), (.18, dict(f=.16, z=.60, lean=98, spine=26, head=-8, handL=(.17, FAR, -.18), handR=(-.27, FAR - .22, .10), footL=(.15, -.44, .10), footR=(-.15, -.40, .09), palm=(0, -.4, -.9), roll=7, jaw=16, toe=-60.)),
    (.36, dict(f=.36, z=.72, lean=128, spine=18, head=-6, handL=(.13, FAR + .02, -.42), handR=(-.14, FAR, -.30), footL=(.17, -.30, .52), footR=(-.15, -.24, .20), palm=(0, 0, -1.), roll=-8, twist=8, toe=-100.)),
    (.54, dict(f=.54, z=.58, lean=160, spine=8, head=0, handL=(.12, FAR + .02, -.60), handR=(-.12, FAR, -.62), footL=(.16, .10, 1.20), footR=(-.18, -.12, .92), roll=5, twist=-6, toe=-150.)),
    (.70, dict(f=FAR, z=.18, lean=176, spine=0, head=4, handL=(.10, FAR, -1.0), handR=(-.10, FAR, -1.05), footL=(.12, FAR + .12, .92), footR=(-.14, FAR - .20, .84), toe=-170.)),
    (.84, dict(f=FAR, z=-.62, lean=179, spine=0, handL=(.10, FAR, -1.8), handR=(-.10, FAR, -1.8), footL=(.10, FAR - .10, .12), footR=(-.12, FAR + .10, .10))),
    (1, dict(f=FAR, z=-1.75, lean=180, spine=0, head=4, handL=(.10, FAR, -2.9), handR=(-.10, FAR, -2.9), footL=(.10, FAR, -1.0), footR=(-.10, FAR, -1.0), roll=0, twist=0, jaw=10, toe=-175.))]
TOPPLE = [(q, d) for q, (_, d) in zip((0, .13, .26, .40, .74, .87, 1), TOPPLE)] + [(.57, dict(f=.55, z=.47, lean=164, roll=-9, twist=9, handL=(.12, FAR, -.72), handR=(-.12, FAR, -.72), footL=(.13, .22, 1.16), footR=(-.15, .02, 1.02)))]; TOPPLE.sort(key=lambda k: k[0])
def topple(t):  # it sticks at the hips for a moment and kicks
    o = between(TOPPLE, t); w = e(.28, .40, t) * (1 - e(.80, .92, t))
    for s, p in (("L", 0), ("R", .5)): q = S(t * 6.2, p); o["foot" + s] = Vector(o["foot" + s]) + Vector((0, .22 * q * w, -.13 * max(0, -q) * w))
    o["roll"] = o["roll"] + 5 * S(t * 3.1) * w; return acted(o, t)
clip("tank_topple", 1.6, topple)
# ---- falls: a loose body of joints and sticks dropped under gravity, then dressed with the skeleton
import numpy as np
JOINTS = ["Hips", "Chest", "Neck", "Head", "Top", "UpperArm.L", "LowerArm.L", "Hand.L", "Tip.L", "UpperArm.R", "LowerArm.R", "Hand.R", "Tip.R", "UpperLeg.L", "LowerLeg.L", "Foot.L", "Toe.L", "UpperLeg.R", "LowerLeg.R", "Foot.R", "Toe.R"]
FAT = {"Hips": .11, "Chest": .12, "Neck": .07, "Head": .08, "Top": .09, "UpperArm": .065, "LowerArm": .04, "Hand": .03, "Tip": .02, "UpperLeg": .09, "LowerLeg": .055, "Foot": .055, "Toe": .02}
MASS = {"Hips": 14, "Chest": 16, "Neck": 5, "Head": 4, "Top": 3, "UpperArm": 3, "LowerArm": 2, "Hand": 1, "Tip": .5, "UpperLeg": 8, "LowerLeg": 5, "Foot": 2, "Toe": 1}
def fall(name, seconds, hits, buckle, start=0.): 
    """hits: {joint: velocity} given at the start; buckle: seconds until (left knee, right knee, back) give way."""
    G, hip = legs(G0, h0, FEET), h0; P = place(G, hip); top = lambda P, G: P["Head"] + G["Head"] @ Vector((0, .19, 0)); tip = lambda P, G, s: P[f"Hand.{s}"] + G[f"Hand.{s}"] @ Vector((0, .15, 0))
    X = np.array([top(P, G) if j == "Top" else tip(P, G, j[-1]) if j[:3] == "Tip" else P[j] for j in JOINTS], float); idx = {j: i for i, j in enumerate(JOINTS)}; w = np.array([1 / MASS[j.split(".")[0]] for j in JOINTS]); fat = np.array([FAT[j.split(".")[0]] for j in JOINTS]); fat = np.minimum(fat, np.maximum(X[:, 2], .02))
    sticks = [("Hips", "Chest"), ("Chest", "Neck"), ("Neck", "Head"), ("Head", "Top"), ("Hips", "UpperLeg.L"), ("Hips", "UpperLeg.R"), ("UpperLeg.L", "UpperLeg.R"), ("Chest", "UpperArm.L"), ("Chest", "UpperArm.R"), ("UpperArm.L", "UpperArm.R"), ("Neck", "UpperArm.L"), ("Neck", "UpperArm.R"), ("Chest", "UpperLeg.L"), ("Chest", "UpperLeg.R"), ("Hips", "UpperArm.L"), ("Hips", "UpperArm.R")] + [(f"{a}.{s}", f"{b}.{s}") for s in "LR" for a, b in (("UpperArm", "LowerArm"), ("LowerArm", "Hand"), ("Hand", "Tip"), ("UpperLeg", "LowerLeg"), ("LowerLeg", "Foot"), ("Foot", "Toe"))]
    ST = [(idx[a], idx[b], np.linalg.norm(X[idx[a]] - X[idx[b]]), 1.) for a, b in sticks]
    LIM = [(idx[a], idx[b], lo * np.linalg.norm(X[idx[a]] - X[idx[b]]), hi * np.linalg.norm(X[idx[a]] - X[idx[b]])) for a, b, lo, hi in [("Chest", "LowerLeg.L", .74, 1.04), ("Chest", "LowerLeg.R", .74, 1.04), ("Neck", "UpperLeg.L", .84, 1.05), ("Neck", "UpperLeg.R", .84, 1.05), ("Chest", "Top", .80, 1.03), ("Neck", "Top", .86, 1.02), ("Head", "UpperArm.L", .8, 1.35), ("Head", "UpperArm.R", .8, 1.35), ("Hips", "Neck", .80, 1.02), ("Hips", "LowerLeg.L", .55, 1.05), ("Hips", "LowerLeg.R", .55, 1.05), ("LowerLeg.L", "LowerLeg.R", .6, 3.2), ("Foot.L", "Foot.R", .5, 3), ("UpperLeg.L", "Foot.L", .42, 1.012), ("UpperLeg.R", "Foot.R", .42, 1.012), ("UpperArm.L", "Hand.L", .5, 1.06), ("UpperArm.R", "Hand.R", .5, 1.06), ("LowerArm.L", "Tip.L", .7, 1.05), ("LowerArm.R", "Tip.R", .7, 1.05), ("LowerLeg.L", "Toe.L", .85, 1.12), ("LowerLeg.R", "Toe.R", .85, 1.12), ("Chest", "LowerArm.L", .55, 1.5), ("Chest", "LowerArm.R", .55, 1.5)]]
    hold = [(idx["UpperLeg.L"], idx["Foot.L"], buckle[0]), (idx["UpperLeg.R"], idx["Foot.R"], buckle[1]), (idx["Hips"], idx["Top"], buckle[2])]; hold = [(a, b, np.linalg.norm(X[a] - X[b]), t) for a, b, t in hold]
    dt = 1 / 240; V = np.zeros_like(X); 
    for j, v in hits.items(): V[idx[j]] += v
    frames = []; pole = {}
    for step in range(int(seconds * 240) + 1):
        T = step * dt
        if step % 8 == 0: frames.append(X.copy())
        V[:, 2] -= 9.81 * dt; V *= 1 - .5 * dt; Y = X + V * dt
        for it in range(14):
            for a, b, L, _k in ST: 
                d = Y[b] - Y[a]; l = np.linalg.norm(d) + 1e-9; c = d * (l - L) / l / (w[a] + w[b]); Y[a] += c * w[a]; Y[b] -= c * w[b]
            for a, b, lo, hi in LIM:
                d = Y[b] - Y[a]; l = np.linalg.norm(d) + 1e-9; L = min(max(l, lo), hi)
                if L != l: c = d * (l - L) / l / (w[a] + w[b]) * .8; Y[a] += c * w[a]; Y[b] -= c * w[b]
            for a, b, L, until in hold:
                if T < until: d = Y[b] - Y[a]; l = np.linalg.norm(d) + 1e-9; c = d * (l - L) / l / (w[a] + w[b]) * .6 * (1 - T / until); Y[a] += c * w[a]; Y[b] -= c * w[b]
            for s, m in (("L", 1), ("R", -1)):  # knees bend forwards, elbows backwards
                h_, k_, f_ = Y[idx[f"UpperLeg.{s}"]], Y[idx[f"LowerLeg.{s}"]], Y[idx[f"Foot.{s}"]]; side = Y[idx["UpperLeg.L"]] - Y[idx["UpperLeg.R"]]; ln = f_ - h_; fw = np.cross(side, ln); fw /= np.linalg.norm(fw) + 1e-9; off = (k_ - (h_ + f_) / 2) @ fw
                if off < .012: Y[idx[f"LowerLeg.{s}"]] += fw * (.012 - off) * .6; Y[idx[f"UpperLeg.{s}"]] -= fw * (.012 - off) * .1; Y[idx[f"Foot.{s}"]] -= fw * (.012 - off) * .3
            low = Y[:, 2] < fat; Y[low, 2] = fat[low]
        V = (Y - X) / dt; low = Y[:, 2] <= fat + .002; V[low, :2] *= .90; V[low, 2] *= .3; X = Y
    k = len(frames); settle = [f for f in frames]
    # dress: turn every bone to follow its joints, torso by three points
    D = {n: G[n].copy() for n in NAMES}; out = []; base = X0 = frames[0]
    def frame3(F, a, b, c): y = Vector(F[idx[b]] - F[idx[a]]).normalized(); x = Vector(F[idx[c + ".L"]] - F[idx[c + ".R"]]); x = (x - y * x.dot(y)).normalized(); return Matrix((x, y, x.cross(y))).transposed().to_quaternion()
    for F in settle:
        g = {}; hq = frame3(F, "Hips", "Chest", "UpperLeg") @ frame3(base, "Hips", "Chest", "UpperLeg").inverted(); cq = frame3(F, "Chest", "Neck", "UpperArm") @ frame3(base, "Chest", "Neck", "UpperArm").inverted()
        for n in NAMES:
            if n == "Hips": q = hq
            elif n in ("Spine", "Spine1"): q = hq.slerp(cq, .33 if n == "Spine" else .66)
            elif n in ("Chest",) or n.startswith("Shoulder"): q = cq
            elif n == "Neck": a = Vector(base[idx["Head"]] - base[idx["Neck"]]); q = (cq @ a).rotation_difference(Vector(F[idx["Head"]] - F[idx["Neck"]])) @ cq
            elif n == "Head": a = Vector(base[idx["Top"]] - base[idx["Head"]]); q = (cq @ a).rotation_difference(Vector(F[idx["Top"]] - F[idx["Head"]])) @ cq
            elif n == "Jaw": q = g["Head"]
            else:
                b, s = n.split("."); nx = {"UpperArm": "LowerArm", "LowerArm": "Hand", "Hand": "Tip", "UpperLeg": "LowerLeg", "LowerLeg": "Foot", "Foot": "Toe"}.get(b); pq = g[PAR[n]]
                if nx: a = Vector(base[idx[f"{nx}.{s}"]] - base[idx[n]]); q = (pq @ a).rotation_difference(Vector(F[idx[f"{nx}.{s}"]] - F[idx[n]])) @ pq
                else: q = pq
            g[n] = q
        out.append(({n: g[n] @ D[n] for n in NAMES}, Vector(F[idx["Hips"]])))
    write(name, out, False); print("  fall", name, "lowest %.2f highest %.2f at the end" % (settle[-1][:, 2].min(), settle[-1][:, 2].max()))
v = lambda x, y, z=0: np.array([x, y, z], float)
fall("death_back_a", 1.6, {"Top": v(.3, 5.5, .5), "Head": v(.2, 4.5, .3), "Neck": v(0, 3.2, 0), "Chest": v(.2, 2.2, 0), "Hand.L": v(.5, -1, 1), "Hand.R": v(-.5, 0, 2)}, (.35, .22, .25))
fall("death_back_b", 1.6, {"Chest": v(.8, 3.2, .2), "UpperArm.L": v(.4, 4.6, 0), "Neck": v(.3, 2.6, 0), "Hand.R": v(-1, -2, 1.5)}, (.18, .4, .3))
fall("death_front_a", 1.6, {"Top": v(-.2, -3.4, 0), "Neck": v(0, -2.2, 0), "Chest": v(0, -1.6, 0)}, (.12, .16, .5))
fall("death_front_b", 1.7, {"Top": v(1.2, -1.6, 0), "Chest": v(.9, -1.0, 0), "Hips": v(-.3, .3, 0)}, (.05, .32, .15))
arm.animation_data.action = None
for pb in arm.pose.bones: pb.rotation_quaternion = (1, 0, 0, 0); pb.location = (0, 0, 0)
me = bpy.data.meshes.new("Stub"); me.from_pydata([(0, 0, 0), (.01, 0, 0), (0, .01, 0)], [], [(0, 1, 2)]); o = bpy.data.objects.new("Stub", me); bpy.context.collection.objects.link(o); o.vertex_groups.new(name="Hips").add([0, 1, 2], 1, "REPLACE"); o.parent = arm; o.modifiers.new("a", "ARMATURE").object = arm
bpy.ops.wm.save_as_mainfile(filepath=f"{ROOT}/build/raw/moves.blend"); mp.cut_zombie.export(f"{ROOT}/assets/models/zombies/moves.glb")
