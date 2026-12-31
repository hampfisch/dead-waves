"""Works out how the hands hold each gun and writes assets/models/hands/grips.json.
Every grip starts from a rough guess in GRIPS; then the fingers, the thumb and the whole hand are moved together
(least squares) until skin touches the gun without going into it. Blender:
  Blender -b --factory-startup -P tools/fit_grips.py -- [m9 m4 ...] [draw=/folder]
Guns point along +X, up is +Z, the right side is -Y, the trigger is at the origin. A left hand is worked out as a right hand on a mirrored gun."""
import sys, os, json, time; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, numpy as np, configparser
from mathutils.bvhtree import BVHTree
from hand_rig import *
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
DRAW = next((a[5:] for a in ARGS if a.startswith("draw=")), None); ONLY = [a for a in ARGS if "=" not in a]
FILE = f"{ROOT}/assets/models/hands/grips.json"
LONG = ["index", "middle", "ring", "pinky"]; WIDE = {1: 21.5, 2: 17.6, 3: 16.5}      # how wide a finger is at each joint, measured on the model, mm
from grips import GRIPS, SCALE


# ---------------------------------------------------------------- the guns as solid shapes
def gun(id):
    bpy.ops.import_scene.gltf(filepath=f"{ROOT}/assets/models/guns/{id}_LOD0.glb"); parts = {}
    for f in [f"{ROOT}/assets/models/guns/{id}_extra_LOD0.glb"]:
        if os.path.exists(f): bpy.ops.import_scene.gltf(filepath=f)
    dg = bpy.context.evaluated_depsgraph_get()
    for o in list(bpy.data.objects):
        if o.type != "MESH" or o.name.startswith("leg"): continue
        me = o.data; me.calc_loop_triangles(); P = np.array([o.matrix_world @ v.co for v in me.vertices]) * SCALE.get(id, 1.); T = np.array([t.vertices[:] for t in me.loop_triangles]); k = o.name.split(".")[0]
        k = k if k in ("bolt", "mag") else "body"
        if k in parts: a, b = parts[k]; parts[k] = (np.concatenate([a, P]), np.concatenate([b, T + len(a)]))
        else: parts[k] = (P, T)
    return parts


class Solid:
    """Distance to the surface on a grid, negative inside."""
    STEP = .0025
    def __init__(s, meshes, mirrored, lo, hi):
        P = np.concatenate([m[0] for m in meshes]); off = np.cumsum([0] + [len(m[0]) for m in meshes]); T = np.concatenate([m[1] + o for m, o in zip(meshes, off)])
        if mirrored: P = P * [1, -1, 1]; T = T[:, ::-1]
        s.P, s.T = P, T; tree = BVHTree.FromPolygons(P.tolist(), T.tolist()); fn = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]])
        s.lo = np.array(lo); n = np.ceil((np.array(hi) - lo) / s.STEP).astype(int) + 1; D = np.empty(n); s.n = n
        for i in np.ndindex(*n):
            q = s.lo + np.array(i) * s.STEP; hit = tree.find_nearest(q.tolist(), .03); D[i] = hit[3] if hit[0] is not None else .03
        # inside: along each of three directions, count surfaces left minus surfaces entered
        votes = np.zeros(n, int)
        for ax in range(3):
            o = [a for a in range(3) if a != ax]; d = [0., 0., 0.]; d[ax] = 1.
            for i in range(n[o[0]]):
                for j in range(n[o[1]]):
                    p = np.zeros(3); p[o[0]] = s.lo[o[0]] + i * s.STEP + 1.3e-5; p[o[1]] = s.lo[o[1]] + j * s.STEP + 1.7e-5; p[ax] = -2.; at = []
                    for _ in range(80):
                        h = tree.ray_cast(p.tolist(), d)
                        if h[0] is None: break
                        at.append((h[0][ax], 1 if fn[h[2]][ax] < 0 else -1)); p[ax] = h[0][ax] + 2e-5
                    if at:
                        g = s.lo[ax] + np.arange(n[ax]) * s.STEP; w = sum(np.where(g > x, k, 0) for x, k in at); ix = [0, 0, 0]; ix[o[0]], ix[o[1]], ix[ax] = i, j, slice(None); votes[tuple(ix)] += w > 0
        s.D = np.where(votes >= 2, -D, D)
    def __call__(s, p):
        u = np.clip((p - s.lo) / s.STEP, 0, s.n - 1.001); i = u.astype(int); f = u - i; out = 0
        for c in range(8):
            o = np.array([c & 1, c >> 1 & 1, c >> 2 & 1]); w = np.prod(np.where(o, f, 1 - f), axis=1); j = i + o; out = out + w * s.D[j[:, 0], j[:, 1], j[:, 2]]
        return out


# ---------------------------------------------------------------- the hand as something to solve for
class Hand:
    def __init__(s):
        P, Q, fs, U, J, _ = cut(1); s.names, s.W = weights(P, Q, fs, J); s.P, s.J, s.Q = P, J, Q; fn = norm(np.cross(P[Q[:, 1]] - P[Q[:, 0]], P[Q[:, 2]] - P[Q[:, 0]])); N = np.zeros_like(P)
        for i in range(4): np.add.at(N, Q[:, i], fn)
        N = norm(N); own = np.full(len(P), -1)
        for k, f in enumerate(FINGERS): own[np.unique(Q[np.isin(fs, FINGERS[f])])] = k
        F = frames(J, 1); s.pads = {}; s.of = {f: np.nonzero(own == k)[0] for k, f in enumerate(FINGERS)}
        for k, f in enumerate(FINGERS):
            for i in range(3):
                m = F[f + str(i + 1)]; t = (P - m[:3, 3]) @ m[:3, 1] / np.linalg.norm(J[f][i + 1] - J[f][i]); s.pads[f + str(i + 1)] = np.nonzero((own == k) & (t > (.25 if i else .5)) & (t < (1.25 if i == 2 else .8)) & (N @ m[:3, 2] > .72))[0]
        s.pads["palm"] = np.nonzero((own < 0) & (N[:, 2] < -.75) & (P[:, 0] > .03) & (P[:, 0] < .082) & (np.abs(P[:, 1]) < .035))[0]
        s.pads["heel"] = np.nonzero((own < 0) & (N[:, 2] < -.6) & (P[:, 0] > .012) & (P[:, 0] < .05))[0]
        web = np.array([.058, .040, -.018]); s.pads["web"] = np.argsort(np.linalg.norm(P - web, axis=1))[:6]
        s.skin = np.nonzero(P[:, 0] > -.03)[0]
        s.keys = [("hand", 0)]
    # the unknowns: 3 moves (mm), 3 turns (degrees), then for each finger bend1, spread, bend2, bend3; the thumb gets twist too
    ORDER = [(f + "1", 0) for f in LONG] + [(f + "1", 1) for f in LONG] + [(f + "2", 0) for f in LONG] + [(f + "3", 0) for f in LONG] + [("thumb1", 0), ("thumb1", 1), ("thumb1", 2), ("thumb2", 0), ("thumb3", 0)]
    def turns(s, v):
        t = {}
        for (b, a), x in zip(s.ORDER, v[6:]): t.setdefault(b, [0., 0., 0.])[a] = float(x)
        return t
    def place(s, v, start):
        r = (Matrix.Rotation(np.radians(v[5]), 4, "Z") @ Matrix.Rotation(np.radians(v[4]), 4, "Y") @ Matrix.Rotation(np.radians(v[3]), 4, "X")); m = np.array(r); m[:3, 3] = v[:3] / 1000; return start @ m
    def points(s, v, start, which=slice(None)):
        G = s.place(v, start); M = pose(s.J, 1, s.turns(v)); H = np.c_[s.P[which], np.ones(len(s.P[which]))]; W = s.W[which]; out = np.zeros((len(H), 3))
        for i, n in enumerate(s.names):
            on = np.nonzero(W[:, i])[0]
            if len(on): out[on] += W[on, i:i + 1] * (H[on] @ (G @ M[n]).T)[:, :3]
        return out


def solve(hand, solid, g):
    x, y = norm(np.array(g["fingers"], float)), np.array(g["thumb_side"], float); y = norm(y - x * (x @ y)); start = np.eye(4); start[:3, 0], start[:3, 1], start[:3, 2] = x, y, np.cross(x, y)
    # put the named spot of the hand on its place on the gun
    v0 = np.zeros(6 + len(hand.ORDER)); curl = g.get("curl", {})
    for k, (b, a) in enumerate(hand.ORDER):
        f = b[:-1]; c = curl.get(f, curl.get("all", (30, 0, 45, 25)) if f != "thumb" else (5, 0, 0, 10, 15))
        v0[6 + k] = {("1", 0): c[0], ("1", 1): c[1], ("1", 2): c[2] if f == "thumb" else 0, ("2", 0): c[3] if f == "thumb" else c[2], ("3", 0): c[4] if f == "thumb" else c[3]}[(b[-1], a)]
    spot, goal = g["put"]; p = hand.points(v0, start)[hand.pads[spot]].mean(0); start[:3, 3] = np.array(goal) - p + g.get("from", 0)
    touch = g.get("touch", {f + str(i): 1. for f in LONG for i in (1, 2, 3)} | {"thumb2": .6, "thumb3": 1., "palm": .6, "web": .5}); wants = [(hand.pads[k], w) for k, w in touch.items() if w]
    pins = [(hand.pads[k], np.array(q), w) for k, q, w in g.get("pins", [])] + [(hand.pads[spot], np.array(goal), g.get("put_weight", .15))]
    sig = np.r_[np.full(3, g.get("slide", 14.)), np.full(3, g.get("swing", 12.)), np.array([{"1": 30, "2": 30, "3": 22}[b[-1]] if a == 0 else 9. for b, a in hand.ORDER])]
    lo = np.r_[np.full(6, -90.), [(-22 if b == "thumb1" else -8) if a == 0 and b[-1] == "1" else 0 if a == 0 else -22 for b, a in hand.ORDER]]; hi = np.r_[np.full(6, 90.), [{"1": 88, "2": 105, "3": 68}[b[-1]] if a == 0 else 22 for b, a in hand.ORDER]]
    for k, (b, a) in enumerate(hand.ORDER):
        if b[:-1] == "thumb": lo[6 + k], hi[6 + k] = {("1", 0): (-25, 45), ("1", 1): (-40, 40), ("1", 2): (-30, 30), ("2", 0): (-12, 50), ("3", 0): (-15, 70)}[(b[-1], a)]
    base = [v0]; careful = np.ones(len(hand.skin)); careful[np.isin(hand.skin, hand.of["thumb"])] = g.get("careful", 1.)      # how much worse it is when the thumb cuts in
    def rest(v):
        v0 = base[0]
        p = hand.points(v, start); d = solid(p); dig = np.minimum(d[hand.skin] + .0008, 0) * 1000; r = [dig * 2.4 * careful]
        for ix, w in wants: r.append(np.clip(d[ix], -.0005, .02) * 1000 * w * .42 / np.sqrt(len(ix) / 6))
        for ix, q, w in pins: r.append((p[ix].mean(0) - q) * 1000 * w)
        for a, b in zip(LONG[:-1], LONG[1:]):        # fingers lie side by side, never through each other
            for i in (1, 2, 3):
                e = np.linalg.norm(p[hand.pads[a + str(i)]].mean(0) - p[hand.pads[b + str(i)]].mean(0)) * 1000; wide = WIDE[i] - (1.5 if b == "pinky" else 0)
                near = 0 if (a in busy or b in busy) else g.get("together", .6) * (.35 if i == 1 else 1)          # real fingers rest against each other
                r.append(np.array([min(e - wide * .93, 0) * 1.1 + max(e - wide - .8, 0) * near]))
        bend = v[6:22]; m1, m2, m3 = bend[0:4], bend[8:12], bend[12:16]
        # fingers of one hand move together: the last joint follows the middle one, and nobody curls while the neighbour is straight
        r.append((m3 - .6 * m2) / 11); r.append(np.minimum(m2 - .45 * m1, 0) / 8); r.append(np.minimum(m2 - 8, 0) / 4); r.append(np.minimum(m3 - 5, 0) / 4)
        for a in range(3):
            if LONG[a] in busy or LONG[a + 1] in busy: continue
            r.append(np.array([(m1[a + 1] - m1[a] - 3) / 13, (m2[a + 1] - m2[a] - 2) / 11, (bend[4 + a + 1] - bend[4 + a] + 3) / 7]))
        r.append(np.array([min(v[-2] - 2, 0) / 4, (v[-1] - .7 * v[-2] - 8) / 14])); r.append((v - v0) / sig * .55)
        r.append((np.minimum(v - lo, 0) + np.maximum(v - hi, 0)) * .6); r.append((np.maximum(np.abs(v[3:6]) - g.get("turn", 90), 0)) * 4); return np.concatenate(r)
    eps = np.r_[np.full(3, .2), np.full(3, .3), np.full(len(v0) - 6, .5)]
    def settle(rest, v, free, steps):
        lam = 3.; r = rest(v); cost = r @ r; it = 0
        for it in range(steps):
            Jc = np.stack([(rest(v + np.eye(len(v))[i] * eps[i]) - r) / eps[i] for i in free], 1); A = Jc.T @ Jc; b = Jc.T @ r; better = False
            for _ in range(6):
                w = v.copy(); w[free] -= np.linalg.solve(A + lam * np.diag(np.diag(A) + .01), b); rw = rest(w); cw = rw @ rw
                if cw < cost: better = True; gain = cost - cw; v, r, cost, lam = w, rw, cw, max(lam * .4, 1e-3); break
                lam *= 3
            if not better or gain < cost * 2e-4: break
        return v, cost, it
    # 1. the open hand comes to the gun
    N = {k: i + 6 for i, k in enumerate(hand.ORDER)}; v = v0.copy(); busy = g.get("free", ("index",))
    for f in LONG: v[N[f + "1", 0]] = min(v0[N[f + "1", 0]], g.get("open", 14)); v[N[f + "2", 0]] = min(v0[N[f + "2", 0]], 8); v[N[f + "3", 0]] = min(v0[N[f + "3", 0]], 4)
    v[N["thumb1", 0]] -= 8; body = [(hand.pads[k], w) for k, w in touch.items() if w and k in ("palm", "heel", "web")]
    def come(v):
        p = hand.points(v, start); d = solid(p); r = [np.minimum(d[hand.skin] + .0005, 0) * 1100]
        for ix, w in body: r.append(np.clip(d[ix], -.0005, .03) * 1000 * w * .5 / np.sqrt(len(ix) / 6))
        for ix, q, w in pins[-1:]: r.append((p[ix].mean(0) - q) * 1000 * max(w, .2))
        r.append((v[:6] / sig[:6]) * .8); r.append((np.maximum(np.abs(v[3:6]) - g.get("turn", 90), 0)) * 4); return np.concatenate(r)
    v, _, _ = settle(come, v, list(range(6)), 40)
    # 2. every finger closes, joint by joint, until it meets something
    for f in LONG:
        if f in busy: v[N[f + "1", 0]], v[N[f + "2", 0]], v[N[f + "3", 0]] = (v0[N[f + str(i), 0]] for i in (1, 2, 3)); continue
        dig0 = min(solid(hand.points(v, start, hand.of[f])).min(), 0)
        for j, most in (("1", v0[N[f + "1", 0]] + 25), ("2", 100), ("3", 62)):
            while v[N[f + j, 0]] < most:
                w = v.copy(); w[N[f + j, 0]] += 3
                if solid(hand.points(w, start, hand.of[f])).min() < dig0 - .0009: break
                v = w
    base[0] = np.r_[v0[:6] * 0 + v[:6] * .7, v[6:]]
    calm = [f for f in LONG if f not in busy]
    for j in "123":
        ix = [N[f + j, 0] for f in calm]; base[0][ix] = .3 * v[ix] + .7 * (np.median(v[ix]) + 3 * (np.arange(len(ix)) - (len(ix) - 1) / 2))
    # 3. everything together
    v, cost, it = settle(rest, v, list(range(len(v))), g.get("steps", 60))
    d = solid(hand.points(v, start)); touching = {k: round(float(d[ix].min() * 1000), 1) for k, ix in hand.pads.items()}
    return v, start, dict(cost=round(float(cost), 1), deepest=round(float(-d[hand.skin].min() * 1000), 1), steps=it + 1, gaps=touching)


def main():
    done = json.load(open(FILE)) if os.path.exists(FILE) else {}
    bpy.ops.wm.read_factory_settings(use_empty=True); hand = Hand(); fine = cut(2); fw = weights(fine[0], fine[1], fine[2], fine[4])
    for id, grips in GRIPS.items():
        if ONLY and id not in ONLY: continue
        bpy.ops.wm.read_factory_settings(use_empty=True); parts = gun(id); done.setdefault(id, {})
        shapes = {}
        if "show" in ARGS:      # only pictures of what is in grips.json
            shapes = {n: (g["hand"], np.array(g["at"]), g["turns"]) for n, g in done[id].items()}; draw(id, parts, shapes, fine, fw); continue
        for name, g in grips.items():
            t0 = time.time(); left = g["hand"] == "left"; k = np.array([1, -1, 1]); c = np.array(g["put"][1]) * (k if left else 1); g = dict(g)
            if left:
                for key in ("fingers", "thumb_side"): g[key] = np.array(g[key]) * k
                g["put"] = (g["put"][0], np.array(g["put"][1]) * k); g["pins"] = [(a, np.array(q) * k, w) for a, q, w in g.get("pins", [])]
            solid = Solid([parts["hand:" + p if p in ("fire", "support") else p] for p in g.get("against", ("body", "mag", "bolt")) if p in parts or "hand:" + p in parts], left, c - g.get("room", (.13, .085, .12)), c + g.get("room", (.13, .085, .12)))
            best = None         # tried from several places, because a hand can get stuck on the wrong side of an edge
            for move, turn in ((0, 0, 0), 0), ((0, -.014, 0), 0), ((-.008, -.006, .010), 12), ((0, -.010, -.012), -12), ((.006, -.020, .014), 0), ((-.012, -.004, 0), -8):
                h = dict(g); h["put"] = (g["put"][0], np.array(g["put"][1], float)); f = norm(np.array(g["fingers"], float)); u = norm(np.array(g["thumb_side"], float)); h["fingers"] = f + u * np.tan(np.radians(turn))
                n = np.cross(f, u); h["from"] = f * move[0] - n * move[1] + u * move[2]; got = solve(hand, solid, h)
                if best is None or got[2]["cost"] < best[2]["cost"]: best = got
            v, start, info = best; G = hand.place(v, start); turns = hand.turns(v)
            ready = None
            if name == "fire":      # off the trigger: the same hand, the first finger straight along the frame above it
                N = {k_: i + 6 for i, k_ in enumerate(hand.ORDER)}; top = None
                for b1 in range(-8, 40, 4):
                    for side in range(-4, 21, 4):
                        for b2 in (6, 14, 22, 30):
                            w = v.copy(); w[N["index1", 0]], w[N["index1", 1]], w[N["index2", 0]], w[N["index3", 0]] = b1, side, b2, b2 * .55; q_ = hand.points(w, start); d_ = solid(q_[hand.of["index"]]); tip = q_[hand.pads["index3"]].mean(0)
                            price = max(-d_.min() * 1000 - .6, 0) * 6 + max(solid(tip[None])[0] * 1000 - 3, 0) * .5 + abs(b2 - 14) * .06 + max(g["pins"][0][1][2] + .022 - tip[2], 0) * 300 + max(tip[1] + .004, 0) * 400
                            if top is None or price < top[0]: top = (price, w)
                ready = {b: np.round(t, 1).tolist() for b, t in hand.turns(top[1]).items() if b.startswith("index")}; print(id, "ready finger", round(float(top[0]), 1), ready)
            D = hand.points(v, start) * (k if left else 1); q = hand.Q[:, ::-1] if left else hand.Q; parts["hand:" + name] = (D, np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]]))      # so the other hand can lie on this one
            if left: S = np.diag([1, -1, 1, 1.]); G = S @ G @ S; turns = {b: [a, -s, -t] for b, (a, s, t) in turns.items()}
            done[id][name] = {"hand": g["hand"], "part": g.get("part", "body"), "at": np.round(G, 5).tolist(), "hold": [float(x) for x in grips[name]["put"][1]], "turns": {b: np.round(t, 1).tolist() for b, t in turns.items()}} | ({"ready": ready} if ready else {}); shapes[name] = (g["hand"], G, turns)
            print(f"{id}.{name}: cost {info['cost']}, deepest {info['deepest']} mm, {info['steps']} steps, {time.time() - t0:.0f} s, gaps", {a: b for a, b in info["gaps"].items() if abs(b) > 1.5}, flush=True)
        if DRAW: draw(id, parts, shapes, fine, fw)
    if not DRAW or "keep" in ARGS or True:
        import fcntl; lock = open(FILE + ".lock", "w"); fcntl.flock(lock, fcntl.LOCK_EX)       # several guns are fitted side by side
        old = json.load(open(FILE)) if os.path.exists(FILE) else {}; old.update({k: v for k, v in done.items() if not ONLY or k in ONLY}); json.dump(old, open(FILE, "w"), separators=(",", ":"))


def draw(id, parts, shapes, fine, fw):
    from grips import SHOW
    sc = bpy.context.scene; [bpy.data.objects.remove(o) for o in list(bpy.data.objects)]
    sc.render.engine = "CYCLES"; sc.cycles.samples = 10; sc.cycles.use_denoising = True; sc.render.resolution_x = sc.render.resolution_y = 620; w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (.45, .47, .52, 1)
    def paint_(o, c, r=.5): m = bpy.data.materials.new("m"); m.use_nodes = True; p = m.node_tree.nodes["Principled BSDF"]; p.inputs["Base Color"].default_value = (*c, 1); p.inputs["Roughness"].default_value = r; o.data.materials.append(m)
    for k, (P, T) in parts.items():
        if k.startswith("hand:"): continue
        o = mesh(k, P, T); o.data.polygons.foreach_set("use_smooth", np.zeros(len(T), bool)); paint_(o, (.06, .065, .07) if k == "body" else (.16, .15, .12), .4)
    P, Q, fs, U, J, _ = fine; names, W = fw; made = {}
    for n, (side, G, turns) in shapes.items():
        p, q, j, s = (P, Q, J, 1) if side == "right" else (*[mirror(P, Q, U, J)[i] for i in (0, 1, 3)], -1); B = pose(j, s, turns); B["forearm"] = toward(GRIPS[id][n].get("arm", (-1, -.12, -.38) if s > 0 else (-.75, .5, -.5)), G, s); D = deform(p, names, W, B); o = mesh(n, np.c_[D, np.ones(len(D))] @ G.T[:, :3], q); paint_(o, (.47, .28, .20)); made[n] = o
    for i, (d, c, size, sun, on) in enumerate(SHOW[id]):
        for n, o in made.items(): o.hide_render = n not in on
        if not any(n in on for n in made): continue
        d = Vector(d).normalized(); cd = bpy.data.cameras.new("c"); cd.type = "ORTHO"; cd.ortho_scale = size; cd.clip_start = .01; ca = bpy.data.objects.new("c", cd); sc.collection.objects.link(ca); ca.location = Vector(c) + d; ca.rotation_euler = d.to_track_quat("Z", "Y").to_euler(); sc.camera = ca
        l = bpy.data.lights.new("l", "SUN"); l.energy = 3.5; l.angle = .2; lo = bpy.data.objects.new("l", l); lo.rotation_euler = Vector(sun).to_track_quat("Z", "Y").to_euler(); sc.collection.objects.link(lo); sc.render.filepath = f"{DRAW}/grip_{id}_{i}.png"; bpy.ops.render.render(write_still=True); lo.hide_render = True


main()
