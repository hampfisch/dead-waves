"""Draws the app icon: a zombie in front of the sun, seen through the scope.
Run: Blender -b --factory-startup -P tools/make_icon.py   Writes assets/icon.png (1024 x 1024, transparent corners)."""
import bpy, math, os, numpy as np
from mathutils import Vector
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); N = 2048; TMP = f"{ROOT}/build/icon_zombie.png"; os.makedirs(f"{ROOT}/build", exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=f"{ROOT}/assets/models/zombies/shambler.glb")
rig = next(o for o in bpy.data.objects if o.type == "ARMATURE"); body = next(o for o in rig.children_recursive if o.type == "MESH" and not o.name.startswith("Gib"))
for o in bpy.data.objects: o.hide_render = o not in (rig, body)
act = next(a for a in bpy.data.actions if a.name.startswith("walk_b")); rig.animation_data_create(); rig.animation_data.action = act
if hasattr(act, "slots") and act.slots: rig.animation_data.action_slot = act.slots[0]
s = bpy.context.scene; s.frame_set(int(act.frame_range[0] + 5)); bpy.context.view_layer.update()
base = {pb.name: pb.matrix_basis.copy() for pb in rig.pose.bones}; rig.animation_data_clear()
from mathutils import Quaternion
def bend(name, x, y=0, z=0):  # degrees about the body's own axes
    pb = rig.pose.bones[name]; rest = pb.bone.matrix_local.to_quaternion(); q = Quaternion((0, 0, 1), math.radians(z)) @ Quaternion((0, 1, 0), math.radians(y)) @ Quaternion((1, 0, 0), math.radians(x))
    pb.rotation_mode = "QUATERNION"; pb.rotation_quaternion = rest.inverted() @ q @ rest
for n_, m_ in base.items(): rig.pose.bones[n_].matrix_basis = m_
bend("Spine", 20, 6); bend("Chest", 16, 4); bend("Neck", 10); bend("Head", -8, 24)
bend("UpperArm.L", -92, 14); bend("LowerArm.L", -14); bend("Hand.L", 48); bend("UpperArm.R", -66, -22); bend("LowerArm.R", -44); bend("Hand.R", 62)
bend("UpperLeg.L", -34, 6); bend("LowerLeg.L", 26); bend("UpperLeg.R", 24, -6); bend("LowerLeg.R", 24)
m = bpy.data.materials.new("k"); m.use_nodes = True; e = m.node_tree.nodes.new("ShaderNodeEmission"); m.node_tree.links.new(e.outputs[0], next(n for n in m.node_tree.nodes if n.type == "OUTPUT_MATERIAL").inputs[0]); body.data.materials.clear(); body.data.materials.append(m)
c = bpy.data.objects.new("c", bpy.data.cameras.new("c")); s.collection.objects.link(c); s.camera = c; c.data.type = "ORTHO"; c.data.ortho_scale = 2.0; c.location = (4.33, -2.5, .92); c.rotation_euler = (math.radians(90), 0, math.radians(60))
s.render.engine = "CYCLES"; s.cycles.samples = 8; s.render.film_transparent = True; s.render.resolution_x = s.render.resolution_y = N; s.render.image_settings.file_format = "PNG"; s.render.image_settings.color_mode = "RGBA"; s.render.filepath = TMP; bpy.ops.render.render(write_still=True)
im = bpy.data.images.load(TMP); a = np.empty(N * N * 4, np.float32); im.pixels.foreach_get(a); fig = a.reshape(N, N, 4)[::-1][..., 3]
y, x = np.mgrid[0:N, 0:N] / N * 2 - 1 + 1 / N; aa = 3 / N
def soft(d, w=aa): return np.clip(.5 - d / (2 * w), 0, 1)[..., None]  # d < 0 is inside
def over(base, col, k): return base * (1 - k) + np.array(col) * k
v = np.clip((y + .8) / 1.5, 0, 1)[..., None]; img = np.array([.66, .24, .07]) * (1 - v) + np.array([.98, .66, .27]) * v
r = np.hypot(x, y); sun = np.hypot(x - .0, y + .10); img = img + np.array([.30, .20, .10]) * np.exp(-(sun / .62)**2)[..., None]; img = over(img, [1., .91, .66], soft(sun - .40))
img = over(img, [.70, .33, .12], soft(.30 + .05 * np.sin(x * 4 + 1) + .03 * np.sin(x * 9) - y)); img = over(img, [.40, .165, .06], soft(.44 + .045 * np.sin(x * 3.1 - 1.2) - y)); img = over(img, [.17, .068, .03], soft(.575 + .03 * np.sin(x * 2.3 + 2) - y))
def place(k, dx, dy): jj = np.clip(((y - dy) / k + 1) * N / 2, 0, N - 1).astype(int); ii = np.clip(((x - dx) / k + 1) * N / 2, 0, N - 1).astype(int); q = fig[jj, ii]; q[(np.abs((x - dx) / k) > 1) | (np.abs((y - dy) / k) > 1)] = 0; return q[..., None]
img = over(img, [.055, .028, .02], place(.80, .16, .43))
ink = [.02, .014, .012]; R = .735
line = lambda d, w: soft(np.abs(d) - w)
for p, q in ((x, y), (y, x)):
    gap = np.abs(p) > .045; img = over(img, ink, line(q, .0065) * (gap & (np.abs(p) < R))[..., None]); img = over(img, ink, line(q, .021) * soft(.50 - np.abs(p)) * (np.abs(p) < R)[..., None])
    for t in (.13, .26, .39): img = over(img, ink, line(np.abs(p) - t, .006) * soft(np.abs(q) - .032))
img = over(img, [.85, .06, .03], soft(r - .020))
img = img * (1 - .55 * np.clip((r - .52) / .21, 0, 1)[..., None]**2); shell = np.array([.060, .056, .054]) * (1.25 - .55 * (y[..., None] + 1) / 2); img = img * soft(r - R) + shell * (1 - soft(r - R)); img = over(img, [.20, .185, .17], line(r - R - .012, .008) * (1 - .6 * (y[..., None] + 1) / 2))
half = .805; k = .37; qx, qy = np.maximum(np.abs(x) - half + k, 0), np.maximum(np.abs(y) - half + k, 0); edge = (qx**2.6 + qy**2.6)**(1 / 2.6) - k  # the rounded square macOS uses
out = np.dstack([np.clip(img, 0, 1), soft(edge)[..., 0]]); out[..., :3] *= out[..., 3:]; out = out.reshape(N // 2, 2, N // 2, 2, 4).mean((1, 3)); out[..., :3] /= np.maximum(out[..., 3:], 1e-4)
o = bpy.data.images.new("icon", N // 2, N // 2, alpha=True); o.pixels.foreach_set(out[::-1].astype(np.float32).ravel()); o.filepath_raw = f"{ROOT}/assets/icon.png"; o.file_format = "PNG"; o.save(); print("ICON saved")
