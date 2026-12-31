"""The left hand of Blender Studio's CC0 'GEO-body_male_realistic', cut off below the elbow and given joints.
Shared by make_hands.py (model and paint) and fit_grips.py (how it holds each gun).
Joints come from the sculptor's own face sets: one per finger bone."""
import bpy, numpy as np, os
from mathutils import Matrix, Vector
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FINGERS = {"thumb": (80, 81, 82, 83), "index": (76, 77, 78, 79), "middle": (72, 73, 74, 75), "ring": (68, 69, 70, 71), "pinky": (64, 65, 66, 67)}
PALM, FOREARM = 9, 12
KEEP_ARM = .085  # metres of forearm above the wrist: the sleeve hides the rest


def norm(v): return v / (np.linalg.norm(v, axis=-1, keepdims=True) + 1e-12)
def smooth(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


def _load():
    old = bpy.data.objects.get("GEO-body_male_realistic")
    if old: return old
    with bpy.data.libraries.load(f"{ROOT}/assets_src/hands/human_base_meshes_bundle.blend") as (_, b): b.objects = ["GEO-body_male_realistic"]
    o = b.objects[0]; bpy.context.scene.collection.objects.link(o); o.location = (0, 0, 0); return o


def body(level):
    """Points, quads, face sets and UVs of the body at one level of the sculpt."""
    o = _load(); m = o.modifiers[0]; m.levels = m.render_levels = level
    me = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    P = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", P); P = P.reshape(-1, 3)
    Q = np.empty(len(me.loops), int); me.loops.foreach_get("vertex_index", Q); assert len(Q) == 4 * len(me.polygons); Q = Q.reshape(-1, 4)
    base = o.data; fs = np.array([d.value for d in base.attributes[".sculpt_face_set"].data]); fs = np.repeat(fs, np.array([f.loop_total for f in base.polygons]) * 4 ** (level - 1))  # a face with n corners becomes n quads, then four each
    U = np.empty(len(me.loops) * 2); me.uv_layers[0].data.foreach_get("uv", U); U = U.reshape(-1, 4, 2)
    return P, Q, fs, U


def ring(P, Q, fs, a, b):
    """Middle of the seam between two face sets."""
    va = set(Q[np.isin(fs, a)].ravel()); vb = set(Q[np.isin(fs, b)].ravel()); v = list(va & vb); return P[v].mean(0)


def cut(level):
    """The hand alone, moved so that the wrist is the origin, the fingers point along +X, the back of the hand is +Z and the thumb +Y."""
    P, Q, fs, U = body(level); hand = [PALM] + [k for f in FINGERS.values() for k in f]
    on = P[Q].mean(1)[:, 0] > 0; keep = on & np.isin(fs, hand + [FOREARM]); Q, fs, U = Q[keep], fs[keep], U[keep]
    B, BQ, bfs, _ = body(1); bon = B[BQ].mean(1)[:, 0] > 0; BQ, bfs = BQ[bon], bfs[bon]
    J = {"wrist": ring(B, BQ, bfs, [PALM], [FOREARM])}
    for f, (a, b, c, n) in FINGERS.items():
        r1, r2, r3 = ring(B, BQ, bfs, [PALM], [a]), ring(B, BQ, bfs, [a], [b]), ring(B, BQ, bfs, [b], [c])
        tipset = B[np.unique(BQ[np.isin(bfs, [c, n])])]; d = norm(r3 - r2); tip = tipset[(tipset @ d).argmax()]; tip = r3 + d * ((tip - r3) @ d - .006)
        J[f] = [r1, r2, r3, tip]
    x = norm(J["middle"][0] - J["wrist"]); y = J["index"][0] - J["pinky"][0]; y = norm(y - x * (x @ y)); z = np.cross(x, y)
    nail = B[np.unique(BQ[bfs == 75])].mean(0) - J["middle"][3]
    if nail @ z < 0: z = -z                                    # a left hand: x, y, z is left-handed here, so mirror y, and say so
    M = np.stack([x, y, z]); T = lambda p: (p - J["wrist"]) @ M.T
    P = T(P); J = {k: T(np.array(v)) for k, v in J.items()}
    for f in FINGERS:
        r1, r2, r3, tip = J[f]
        if f == "thumb":   # its own bones sit deeper: root beside the wrist, then the two seams on the thumb itself
            J[f] = np.array([r1 + norm(J["wrist"] + [.014, .018, -.008] - r1) * .026, r2, r3, tip])
        else:              # a knuckle is 19 mm behind the web, nearer the back of the hand
            back = norm(norm(r1 - r2) * .5 + norm(J["wrist"] - r1)); J[f] = np.array([r1 + back * .019 + [0, 0, .002], r2 + [0, 0, .001], r3, tip])
    far = P[Q].mean(1)[:, 0] > -KEEP_ARM; Q, fs, U = Q[far], fs[far], U[far]
    used, Q = np.unique(Q.ravel(), return_inverse=True); Q = Q.reshape(-1, 4); P = P[used]
    U = U - 2.                                                 # the hand has a texture square of its own
    if np.linalg.det(M) < 0: Q = Q[:, ::-1]; U = U[:, ::-1]
    # the sculptor's wrist hangs; straighten it, so that the forearm of the resting hand runs along -X
    names, W = weights(P, Q, fs, J); far = P[P[:, 0] < -KEEP_ARM + .02].mean(0); a, b = norm(far), np.array([-1., 0, 0]); ax = np.cross(a, b); t = Matrix.Rotation(np.arcsin(np.linalg.norm(ax)), 4, Vector(norm(ax)))
    P = deform(P, names, W, {n: np.array(t) if n == "forearm" else np.eye(4) for n in names}); P = np.where((P[:, 0] < .01)[:, None], P - [0, 0, 0], P)
    return P, Q, fs, U, J, np.linalg.det(M)


def bones(J):
    """name: (parent, head, tail, up). Bending a bone about its own X closes the finger towards the palm."""
    out = {"hand": (None, J["wrist"], J["middle"][0], np.array([0, 0, 1.]))}
    out["forearm"] = ("hand", J["wrist"], J["wrist"] - [.08, 0, 0], np.array([0, 0, 1.]))
    for f in FINGERS:
        for i in range(3): out[f + str(i + 1)] = (f + str(i) if i else "hand", J[f][i], J[f][i + 1], None)
    return out


def frames(J, side):
    """Rest matrix of every bone, 4x4: Y along the bone, X the hinge, chosen so that turning +X closes the finger."""
    out = {}
    for n, (_, a, b, up) in bones(J).items():
        y = norm(b - a)
        if up is None:
            f = n[:-1]
            if f == "thumb": palmward = norm(np.array([.25, -.55 * side, -.8]))   # the thumb closes across the palm
            else: palmward = np.array([0, 0, -1.])
            x = norm(np.cross(y, palmward))
        else: x = norm(np.cross(y, -up))
        z = np.cross(x, y); m = np.eye(4); m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = x, y, z, a; out[n] = m
    return out


def weights(P, Q, fs, J):
    names = list(bones(J)); W = np.zeros((len(P), len(names))); I = {n: i for i, n in enumerate(names)}
    own = np.full(len(P), -1); order = list(FINGERS)
    for k, f in enumerate(order): own[np.unique(Q[np.isin(fs, FINGERS[f])])] = k
    wrist = smooth(-.012, .012, P[:, 0]); W[:, I["hand"]] = wrist; W[:, I["forearm"]] = 1 - wrist
    D = []
    for f in order:                                          # how near each point is to each finger's line
        a, b = J[f][0], J[f][1]; t = np.clip((P - a) @ (b - a) / ((b - a) @ (b - a)), -.2, 1.5)[:, None]; D.append(np.linalg.norm(P - a - t * (b - a), axis=1))
    D = np.stack(D, 1); S = np.exp(-D / .0035); S[own >= 0] = 0; S[own >= 0, own[own >= 0]] = 1; palm = own < 0
    S[palm, 0] *= 0; S[palm] /= S[palm].sum(1, keepdims=True) + 1e-9
    for k, f in enumerate(order):
        j = J[f]; r = (.016, .008, .007) if f == "thumb" else (.011, .0075, .006); share = np.ones(len(P))
        for i in range(3):
            d = norm(norm(j[i + 1] - j[i]) + norm(j[i] - (j[i - 1] if i else J["wrist"]))); s = (P - j[i]) @ d; go = smooth(-r[i], r[i], s)
            if i == 0: go = go * (S[:, k] if f != "thumb" else np.where(own == 0, 1, np.where(palm, smooth(.030, .010, D[:, 0]), 0)))
            here = share * go; n = I[f + str(i + 1)]; prev = I[f + str(i)] if i else None
            if i: W[:, n] = W[:, prev] * go; W[:, prev] *= 1 - go
            else:
                room = W[:, I["hand"]].copy(); W[:, n] = room * go; W[:, I["hand"]] = room * (1 - go)
    # soften across the skin, less on the fingers themselves
    A = np.concatenate([Q[:, [0, 1]], Q[:, [1, 2]], Q[:, [2, 3]], Q[:, [3, 0]]]); deg = np.bincount(A.ravel(), minlength=len(P))[:, None]
    soft = np.where(own < 0, .8, .35)[:, None]
    for _ in range(14):
        N = np.zeros_like(W)
        for c in range(W.shape[1]): N[:, c] = np.bincount(A[:, 0], W[A[:, 1], c], len(P)) + np.bincount(A[:, 1], W[A[:, 0], c], len(P))
        W = W * (1 - soft) + soft * N / np.maximum(deg, 1)
    top = np.sort(W, 1)[:, -4][:, None]; W = np.where(W < np.maximum(top, .004), 0, W); return names, W / W.sum(1, keepdims=True)


def mirror(P, Q, U, J):
    m = np.array([1, -1, 1.]); return P * m, Q[:, ::-1], U[:, ::-1], {k: v * m for k, v in J.items()}


# how far each joint may bend and spread, in degrees: (least, most)
LIMITS = {"1": (-15, 88), "2": (0, 105), "3": (0, 72)}


def pose(J, side, turns):
    """Matrices that carry points of the resting hand to a pose. `turns`: bone -> (bend, spread, twist) in degrees."""
    rest = frames(J, side); out = {}
    for n, (parent, *_ ) in bones(J).items():
        r = Matrix(rest[n]); a = [np.radians(v) for v in turns.get(n, (0, 0, 0))]
        local = Matrix.Rotation(a[1], 4, "Z") @ Matrix.Rotation(a[2], 4, "Y") @ Matrix.Rotation(a[0], 4, "X")
        out[n] = (out[parent] if parent else np.eye(4)) @ np.array(r @ local @ r.inverted())
    return out


def toward(direction, G, side):
    """Turns the forearm of a hand placed by G so that it runs along `direction` (gun space)."""
    d = norm(np.linalg.inv(G)[:3, :3] @ np.array(direction, float)); a = np.array([-1., 0, 0]); ax = np.cross(a, d); s_ = np.linalg.norm(ax)
    return np.array(Matrix.Rotation(np.arctan2(s_, a @ d), 4, Vector(norm(ax)))) if s_ > 1e-6 else np.eye(4)


def deform(P, names, W, mats):
    H = np.c_[P, np.ones(len(P))]; return sum(W[:, [i]] * (H @ mats[n].T)[:, :3] for i, n in enumerate(names) if W[:, i].any())


def mesh(name, P, Q, U=None):
    me = bpy.data.meshes.new(name); me.from_pydata(P.tolist(), [], Q.tolist())
    if U is not None: l = me.uv_layers.new(name="UVMap"); l.data.foreach_set("uv", U.reshape(-1))
    me.polygons.foreach_set("use_smooth", np.ones(len(Q), bool)); o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o); return o
