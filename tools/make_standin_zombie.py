"""Builds a mannequin with a humanoid rig and simple animations, as a stand-in for a bought zombie.
Run: Blender -b --factory-startup -P tools/make_standin_zombie.py   (then it calls cut_zombie.py)"""
import bpy, math, os, sys, numpy as np
from mathutils import Vector, Quaternion, Matrix
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); sys.path.insert(0, f"{ROOT}/tools")
import cut_zombie
rng = np.random.default_rng(4)
bpy.ops.wm.read_factory_settings(use_empty=True)
# faces -Y, up Z, its left is +X.  name: (head, tail, parent, radius at head, radius at tail)
B = {"Hips": ((0, 0, .95), (0, 0, 1.06), None, .125, .12), "Spine": ((0, 0, 1.06), (0, .01, 1.24), "Hips", .115, .13),
     "Chest": ((0, .01, 1.24), (0, .02, 1.46), "Spine", .145, .115), "Neck": ((0, .02, 1.46), (0, 0, 1.56), "Chest", .058, .055),
     "Head": ((0, 0, 1.56), (0, -.01, 1.78), "Neck", .078, .088)}
for s, n in ((1, "L"), (-1, "R")):
    B[f"Shoulder.{n}"] = ((s * .04, .02, 1.43), (s * .17, .02, 1.42), "Chest", .06, .066)
    B[f"UpperArm.{n}"] = ((s * .17, .02, 1.42), (s * .30, .02, 1.17), f"Shoulder.{n}", .056, .043)
    B[f"LowerArm.{n}"] = ((s * .30, .02, 1.17), (s * .41, -.01, .94), f"UpperArm.{n}", .042, .029)
    B[f"Hand.{n}"] = ((s * .41, -.01, .94), (s * .475, -.02, .79), f"LowerArm.{n}", .034, .026)
    B[f"UpperLeg.{n}"] = ((s * .095, 0, .93), (s * .11, 0, .50), "Hips", .088, .058)
    B[f"LowerLeg.{n}"] = ((s * .11, 0, .50), (s * .12, .02, .10), f"UpperLeg.{n}", .057, .037)
    B[f"Foot.{n}"] = ((s * .12, .03, .06), (s * .13, -.15, .035), f"LowerLeg.{n}", .046, .034)
    for f in range(5):  # finger bones carry no mesh; they make the rig as heavy as a bought one
        p = f"Hand.{n}"; h = Vector((s * (.46 + .004 * f), -.05 + .015 * f, .80))
        for j in range(3):
            t = h + Vector((s * .008, 0, -.022)); B[f"Finger{f}{j}.{n}"] = (tuple(h), tuple(t), p, 0, 0); p = f"Finger{f}{j}.{n}"; h = t
# rig
arm = bpy.data.objects.new("Rig", bpy.data.armatures.new("Rig")); bpy.context.collection.objects.link(arm)
bpy.context.view_layer.objects.active = arm; bpy.ops.object.mode_set(mode="EDIT")
for n, (h, t, p, *_r) in B.items():
    b = arm.data.edit_bones.new(n); b.head, b.tail = h, t; b.roll = 0
    if p: b.parent = arm.data.edit_bones[p]
bpy.ops.object.mode_set(mode="OBJECT")
# body: overlapping spheres fused by a voxel remesh
objs = []
def ball(c, r, sc=(1, 1, 1)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=12, radius=r, location=c); o = bpy.context.object; o.scale = sc; objs.append(o)
for n, (h, t, p, r0, r1) in B.items():
    if r0 <= 0: continue
    h, t = Vector(h), Vector(t)
    wide = {"Hips": (1.25, .85, 1), "Spine": (1.15, .8, 1), "Chest": (1.25, .85, 1), "Head": (.9, 1.12, 1.05)}.get(n, (1, 1, 1))
    for k in np.linspace(0, 1, 9): ball(h.lerp(t, k), r0 + (r1 - r0) * k, wide)
ball((0, -.07, 1.60), .05); ball((0, -.105, 1.655), .02)
for s in (1, -1): ball((s * .035, -.078, 1.70), .026); ball((s * .085, .0, 1.67), .022, (.5, 1, 1.4))
for o in objs: o.select_set(True)
bpy.context.view_layer.objects.active = objs[0]; bpy.ops.object.join(); body = bpy.context.object; body.name = "Body"
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
def mod(kind, **kw):
    m = body.modifiers.new("m", kind)
    for a, v in kw.items(): setattr(m, a, v)
    bpy.ops.object.modifier_apply(modifier="m")
mod("REMESH", mode="VOXEL", voxel_size=.0115); mod("SMOOTH", iterations=6, factor=.5)
n = len(body.data.polygons) * 2; mod("DECIMATE", ratio=min(1, 24000 / n)); mod("TRIANGULATE")
for p in body.data.polygons: p.use_smooth = True
me = body.data; V = np.array([v.co for v in me.vertices]); names = [n for n in B if B[n][3] > 0]
# smooth skin weights from distance to each bone
D = []
for n in names:
    a, b = np.array(B[n][0]), np.array(B[n][1]); ab = b - a; k = np.clip(((V - a) @ ab) / (ab @ ab), 0, 1)[:, None]
    D.append(np.linalg.norm(V - a - ab * k, axis=1) / (B[n][3] + B[n][4]) * 2)
D = np.array(D).T; W = 1 / np.maximum(D, .05)**6
for i, n in enumerate(names):  # no bleeding between left and right
    if n.endswith(".L"): W[V[:, 0] < -.005, i] = 0
    if n.endswith(".R"): W[V[:, 0] > .005, i] = 0
top = np.argsort(-W, axis=1)[:, :3]; groups = [body.vertex_groups.new(name=n) for n in names]
for v in range(len(V)):
    w = W[v, top[v]]; w = w / w.sum()
    for g, x in zip(top[v], w):
        if x > .02: groups[g].add([v], float(x), "REPLACE")
# colour: skin, torn shirt, trousers, shoes, old blood
main = np.array(names)[top[:, 0]]; skin = np.array([.43, .44, .35]); col = np.tile(skin, (len(V), 1)); z = V[:, 2]
jag = .03 * np.sin(V[:, 0] * 90) + .025 * np.sin(V[:, 1] * 70 + 2)
shirt = np.isin(main, ["Spine", "Chest", "Shoulder.L", "Shoulder.R", "Hips"]) & (z > .98 + jag) | np.char.startswith(main, "UpperArm") & (z > 1.24 + jag)
pants = np.char.startswith(main, "UpperLeg") | (main == "Hips") & ~shirt | np.char.startswith(main, "LowerLeg") & (z > .17 + jag)
col[shirt] = [.36, .35, .33]; col[pants] = [.13, .14, .17]; col[np.char.startswith(main, "Foot")] = [.07, .055, .045]
bl = np.exp(-(((V - [.03, -.12, 1.32]) / [.12, .12, .16])**2).sum(1)) + .8 * np.exp(-(((V - [0, -.11, 1.60]) / [.05, .06, .05])**2).sum(1)); col = col * (1 - bl[:, None]) + np.array([.12, .012, .01]) * bl[:, None]
for s in (1, -1): col[(np.linalg.norm(V - [s * .036, -.105, 1.70], axis=1) < .017)] = [.62, .60, .5]
col *= rng.uniform(.88, 1.08, (len(V), 1))
ca = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT"); ca.data.foreach_set("color", np.c_[col, np.ones(len(V))].astype(np.float32).ravel())
uv = me.uv_layers.new(name="UVMap"); L = np.empty(len(me.loops), int); me.loops.foreach_get("vertex_index", L)
uv.data.foreach_set("uv", np.c_[V[L, 0] + V[L, 1], V[L, 2]].astype(np.float32).ravel())
body.parent = arm; m = body.modifiers.new("Armature", "ARMATURE"); m.object = arm
# ---- animations. Angles in degrees about the body's own axes: x forward/back (negative = forward), y sideways, z twist.
rest = {b.name: b.matrix_local.to_quaternion() for b in arm.data.bones}
for pb in arm.pose.bones: pb.rotation_mode = "QUATERNION"
def R(x=0, y=0, z=0): return Quaternion((0, 0, 1), math.radians(z)) @ Quaternion((0, 1, 0), math.radians(y)) @ Quaternion((1, 0, 0), math.radians(x))
arm.animation_data_create(); FPS = 30; bpy.context.scene.render.fps = FPS
def action(name, seconds, fn, step=2):
    a = bpy.data.actions.new(name); a.use_fake_user = True; arm.animation_data.action = a; n = round(seconds * FPS)
    last = {}
    for f in list(range(0, n, step)) + [n]:
        pose, off = fn(f / n)
        for pb in arm.pose.bones:
            q = rest[pb.name].inverted() @ pose.get(pb.name, Quaternion()) @ rest[pb.name]
            if pb.name in last and last[pb.name].dot(q) < 0: q = -q
            last[pb.name] = q; pb.rotation_quaternion = q; pb.keyframe_insert("rotation_quaternion", frame=f)
        h = arm.pose.bones["Hips"]; h.location = rest["Hips"].inverted() @ Vector(off); h.keyframe_insert("location", frame=f)
S = lambda t, p=0.: math.sin(2 * math.pi * (t + p))
def walk(limp, reach, lean, sway):
    def f(t):
        p = {}
        for n, ph, amp in (("L", 0, 1), ("R", .5, limp)):
            sw = S(t, ph); lift = max(0, S(t, ph + .25)); p[f"UpperLeg.{n}"] = R(-24 * amp * sw - 6); p[f"LowerLeg.{n}"] = R(10 + 38 * amp * lift); p[f"Foot.{n}"] = R(-4 - 10 * amp * sw)
        p["Hips"] = R(4, sway * S(t, .1), 5 * S(t)); p["Spine"] = R(lean, -sway * .7 * S(t, .1), -6 * S(t)); p["Chest"] = R(lean * .6, 0, -5 * S(t, .05))
        p["Head"] = R(-lean * .8 + 6 * S(2 * t, .2), 9 * S(t, .3), 5 * S(t, .6)); p["Neck"] = R(-6)
        p["UpperArm.L"] = R(-reach + 9 * S(t, .5), 20, 0); p["LowerArm.L"] = R(-reach * .45 - 8 + 6 * S(t, .35)); p["Hand.L"] = R(12 + 8 * S(t))
        p["UpperArm.R"] = R(-reach * .45 + 12 * S(t), -20, 0); p["LowerArm.R"] = R(-22 + 7 * S(t, .2)); p["Hand.R"] = R(18)
        return p, (0, 0, -.035 + .018 * abs(S(t)) )
    return f
action("walk_a-loop", 1.5, walk(.55, 28, 14, 5)); action("walk_b-loop", 1.7, walk(.8, 62, 9, 7)); action("walk_c-loop", 1.4, walk(.9, 8, 22, 4))
def run(t):
    p = {}
    for n, ph in (("L", 0), ("R", .5)):
        sw = S(t, ph); lift = max(0, S(t, ph + .22)); p[f"UpperLeg.{n}"] = R(-46 * sw - 16); p[f"LowerLeg.{n}"] = R(16 + 84 * lift); p[f"Foot.{n}"] = R(6 - 16 * sw)
    p["Hips"] = R(10, 3 * S(t), 9 * S(t)); p["Spine"] = R(16, -3 * S(t), -10 * S(t)); p["Chest"] = R(12, 0, -10 * S(t, .04)); p["Neck"] = R(-16); p["Head"] = R(-16 + 5 * S(2 * t), 8 * S(t, .3), 6 * S(t, .6))
    p["UpperArm.L"] = R(-44 + 34 * S(t), 16); p["LowerArm.L"] = R(-52 + 16 * S(t, .1)); p["UpperArm.R"] = R(-44 - 34 * S(t), -16); p["LowerArm.R"] = R(-52 - 16 * S(t, .1)); p["Hand.L"] = R(24); p["Hand.R"] = R(24)
    return p, (0, 0, -.05 + .055 * abs(S(t, .12)))
action("run-loop", .62, run, 1)
def crawl(t):
    p = {"Hips": R(78, 3 * S(t), 5 * S(t)), "Spine": R(-10, 0, 7 * S(t)), "Chest": R(-14, 0, 6 * S(t)), "Neck": R(-26), "Head": R(-30, 6 * S(t))}
    for n, ph, s in (("L", 0, 1), ("R", .5, -1)):
        r = S(t, ph); p[f"UpperArm.{n}"] = R(-128 - 26 * r, 18 * s, 0); p[f"LowerArm.{n}"] = R(-28 + 24 * r); p[f"Hand.{n}"] = R(30)
        p[f"UpperLeg.{n}"] = R(8 + 9 * r, 5 * s); p[f"LowerLeg.{n}"] = R(10 + 10 * r)
    return p, (0, .35, -.80 + .012 * S(2 * t))
action("crawl-loop", 1.5, crawl)
e = lambda a, b, t: (lambda k: k * k * (3 - 2 * k))(min(1, max(0, (t - a) / (b - a))))
def attack(t):
    up = e(0, .38, t) * (1 - e(.42, .56, t)); hit = e(.42, .56, t) * (1 - e(.7, 1, t)); p, o = walk(.6, 28, 14, 0)(0)
    p["Spine"] = R(14 - 14 * up + 18 * hit, 0, 14 * up - 14 * hit); p["Chest"] = R(8 - 12 * up + 14 * hit, 0, 10 * up - 12 * hit); p["Head"] = R(-14 + 8 * up - 12 * hit)
    p["UpperArm.L"] = R(-28 - 85 * up - 45 * hit, 18); p["LowerArm.L"] = R(-20 - 40 * up - 5 * hit); p["UpperArm.R"] = R(-13 - 105 * up - 60 * hit, -18); p["LowerArm.R"] = R(-22 - 35 * up)
    p["UpperLeg.L"] = R(-20 * hit - 6); p["UpperLeg.R"] = R(12 * hit); p["LowerLeg.L"] = R(16 * hit + 6); return p, (0, -.10 * hit, -.03 - .03 * hit)
action("attack", 1.25, attack)
def crawl_attack(t):
    p, o = crawl(.25); up = e(0, .4, t) * (1 - e(.45, .6, t)); p["Chest"] = R(-14 - 16 * up); p["UpperArm.R"] = R(-128 - 50 * up, -18); p["Head"] = R(-30 - 10 * up); return p, o
action("crawl_attack", 1.1, crawl_attack)
def stagger(t):
    k = e(0, .25, t) * (1 - e(.35, 1, t)); p, o = walk(.55, 28, 14, 5)(0); p["Spine"] = R(14 - 34 * k, 0, 16 * k); p["Chest"] = R(8 - 22 * k, 0, 12 * k); p["Head"] = R(-12 + 34 * k)
    p["UpperArm.L"] = R(-28 + 40 * k, 40 * k + 20); p["UpperArm.R"] = R(-13 + 50 * k, -40 * k - 20); return p, (0, .08 * k, -.035)
action("stagger", .6, stagger)
def fall(back, twist):
    def f(t):
        k = e(.05, .72, t)**1.4; b = math.sin(math.pi * e(.0, .6, t)); r = e(.7, .82, t) * (1 - e(.82, 1, t)); s = -1 if back else 1; p = {}
        p["Hips"] = R(s * (86 * k - 4 * r), 0, twist * k); p["Spine"] = R(12 * b - s * 4 * k); p["Chest"] = R(10 * b); p["Head"] = R(22 * b - s * 12 * k, 14 * k)
        p["UpperArm.L"] = R(-28 * (1 - k) - 35 * b, 20 - 62 * k); p["UpperArm.R"] = R(-13 * (1 - k) - 20 * b, -20 + 48 * k); p["LowerArm.L"] = R(-20 - 18 * k); p["LowerArm.R"] = R(-22 - 30 * k)
        for n, a in (("L", 1), ("R", .5)): p[f"UpperLeg.{n}"] = R(-46 * b * a - (10 * a if back else -4) * k, (4 if n == "L" else -9) * k); p[f"LowerLeg.{n}"] = R(80 * b * a + 14 * a * k)
        return p, (0, s * -.20 * k, -.83 * k - .10 * b * (1 - k))
    return f
action("death_back", 1.15, fall(True, 14)); action("death_front", 1.25, fall(False, -18))
def crawl_death(t):
    p, o = crawl(.1); k = e(0, .5, t); p["Neck"] = R(-26 * (1 - k)); p["Head"] = R(-30 * (1 - k), 22 * k); p["Chest"] = R(-14 * (1 - k)); p["Hips"] = R(78 + 10 * k); return p, (0, .35, -.80 - .04 * k)
action("crawl_death", .7, crawl_death)
arm.animation_data.action = None
for pb in arm.pose.bones: pb.rotation_quaternion = (1, 0, 0, 0); pb.location = (0, 0, 0)
cut_zombie.cut(body, arm, cut_zombie.STANDARD_BONES)
cut_zombie.export(f"{ROOT}/assets/models/zombies/shambler.glb")
