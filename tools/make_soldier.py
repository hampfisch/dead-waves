"""The other player in a two-player game: a living soldier (Rocketbox's Military_Male_02, MIT) on the zombies' skeleton, with
movements of somebody alive. Arms and back are bent by the game (game/net/friend.gd), so that he holds the gun he carries.
Run: Blender -b --factory-startup -P tools/make_soldier.py      Writes assets/models/soldier/soldier.glb and moves.glb."""
import bpy, math, os, re, sys, numpy as np
from mathutils import Matrix, Vector, Quaternion
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); sys.path.insert(0, f"{ROOT}/tools")
import make_people as mp
OUT = f"{ROOT}/assets/models/soldier"; os.makedirs(OUT, exist_ok=True); NAME = "Military_Male_02"; SRC = f"{ROOT}/assets_src/people/{NAME}"

def body():
    C = mp.offsets(); arm, body = mp.load(NAME); A = mp.axes(arm)
    for s in "LR":  # hands closed as round a grip
        for f in range(5):
            for j, a in enumerate((38, 58, 40)):
                pb = arm.pose.bones[f"Bip01 {s} Finger{f}{'' if j == 0 else j}"]; pb.rotation_mode = "QUATERNION"
                pb.rotation_quaternion = pb.rotation_quaternion @ Quaternion((0, 0, 1), math.radians(-a * (.4 if f == 0 else 1)))
    bpy.context.view_layer.update(); dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(body.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg); me.transform(body.matrix_world)
    groups = {g.index: g.name[6:] for g in body.vertex_groups}; under = lambda b: {x.name[6:] for x in arm.data.bones[b].children_recursive}
    jaw = under("Bip01 MJaw") | {"MJaw"}; head = under("Bip01 Head"); to = {v[0]: k for k, v in mp.BONES.items()}
    ours = lambda n: "Jaw" if n in jaw else "Head" if n in head else to.get(n) or f"Hand.{n[0]}"
    weights = [{} for _ in me.vertices]
    for v in me.vertices:
        for g in v.groups: n = ours(groups[g.group]); weights[v.index][n] = weights[v.index].get(n, 0) + g.weight
    kinds = [m.name.split("_", 1)[1].split(".")[0] for m in me.materials]; print("MATERIALS", kinds)
    rig = mp.our_rig(A, C)
    for o in (body, arm): bpy.data.objects.remove(o)
    obj = bpy.data.objects.new("Body", me); bpy.context.collection.objects.link(obj); obj.vertex_groups.clear(); vg = {n: obj.vertex_groups.new(name=n) for n in mp.BONES}
    for i, w in enumerate(weights):
        for n, x in sorted(w.items(), key=lambda q: -q[1])[:4]: vg[n].add([i], x, "REPLACE")
    import bmesh
    bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.delete(bm, geom=[f for f in bm.faces if kinds[f.material_index] not in ("body", "head")], context="FACES"); bmesh.ops.triangulate(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    which = [kinds[p.material_index] for p in me.polygons]; me.materials.clear(); order = {}  # clearing forgets who wore what
    for k in ("body", "head"):
        m = bpy.data.materials.new("soldier_" + k); m.use_nodes = True; nt = m.node_tree; bsdf = nt.nodes["Principled BSDF"]; bsdf.inputs["Roughness"].default_value = .82; bsdf.inputs["Metallic"].default_value = 0
        for what, size in (("color_acu", 1024), ("normal", 1024)):
            im = bpy.data.images.load(f"{SRC}/sm024_{k}_{what}.tga"); im.scale(size, size)
            if what == "color_acu":  # a little desert on him
                a = np.empty(size * size * 4, np.float32); im.pixels.foreach_get(a); a = a.reshape(-1, 4); a[:, :3] = a[:, :3] * .86 + np.array([.62, .50, .36]) * .10; im.pixels.foreach_set(a.ravel())
            im.filepath_raw = f"{ROOT}/build/raw/soldier_{k}_{what}.png"; im.file_format = "PNG"; im.save(); im = bpy.data.images.load(im.filepath_raw)
            if what == "normal": im.colorspace_settings.name = "Non-Color"
            t = nt.nodes.new("ShaderNodeTexImage"); t.image = im
            if what == "color_acu": nt.links.new(t.outputs[0], bsdf.inputs["Base Color"])
            else: n = nt.nodes.new("ShaderNodeNormalMap"); nt.links.new(t.outputs[0], n.inputs["Color"]); nt.links.new(n.outputs[0], bsdf.inputs["Normal"])
        order[k] = len(me.materials); me.materials.append(m)
    for p in me.polygons: p.use_smooth = True; p.material_index = order[which[p.index]]
    for l in [l.name for l in me.uv_layers][1:]: me.uv_layers.remove(me.uv_layers[l])
    obj.parent = rig; obj.modifiers.new("Armature", "ARMATURE").object = rig
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=f"{OUT}/soldier.glb", export_format="GLB", export_animations=False, export_skins=True, export_image_format="JPEG", export_jpeg_quality=88, export_def_bones=False)
    print("SOLDIER", len(me.polygons), "triangles")

def moves():
    src = open(f"{ROOT}/tools/make_moves.py").read()  # everything it can do, but for its last lines, which save
    src = src[:src.index("arm.animation_data.action = None\n")]
    src = src.replace('TAKES = {', 'TAKES = {"s_walk": "m_walk_stroll_01", "s_run": "m_run_neutral_01", ', 1)
    src = src.replace('mp.load("Male_Adult_01"); A =', 'mine = {k: rec.pop(k) for k in ("s_walk", "s_run")}; mp.load("Male_Adult_01"); A =', 1)
    g = {"__file__": f"{ROOT}/tools/make_moves.py", "__name__": "moves"}; exec(compile(src, "make_moves.py", "exec"), g)
    R, bend, legs, write, S, FPS, place, rest, NAMES = (g[k] for k in ("R", "bend", "legs", "write", "S", "FPS", "place", "rest", "NAMES"))
    for k, (fr, pace) in g["mine"].items():
        fr = g["smooth_loop"]([(g["full"](G), h) for G, h in fr]); write(k + "-loop", fr, True); print("  %s %.2f m/s %.2f s" % (k, pace, (len(fr) - 1) / FPS))
        if k == "s_walk":
            low = []
            for G, h in fr:
                P = place(G, h); hip = h + Vector((0, .06, -.36)); G2 = bend(G, {"Hips": R(-14), "Spine": R(-8), "Chest": R(-4), "Neck": R(10), "Head": R(16)})
                low.append((legs(G2, hip, {s: P[f"Foot.{s}"].copy() for s in "LR"}), hip))
            write("s_crouch_walk-loop", low, True)
    base = {n: rest[n] for n in NAMES}; H = g["HIP"]
    def stand(low, lean, wide, fore):
        def f(t):
            hip = Vector((0, .02 + low * .12, H.z - .03 - low + .004 * S(t))); G = bend(base, {"Hips": R(-lean * .5, 0, -12), "Spine": R(-lean * .3 + .8 * S(t, .1), 0, 6), "Chest": R(-lean * .2 + 1.2 * S(t, .1), 0, 6), "Neck": R(lean * .4), "Head": R(lean * .6)})
            return legs(G, hip, {"L": Vector((wide, -fore, .10)), "R": Vector((-wide, fore, .10))}), hip
        return f
    for name, how in (("s_idle", (0, 3, .13, .11)), ("s_crouch", (.40, 22, .15, .20))):
        f = stand(*how); n = 3 * FPS; write(name + "-loop", [f(i / n) for i in range(n + 1)], True)
    keep = {"s_walk-loop", "s_run-loop", "s_crouch_walk-loop", "s_idle-loop", "s_crouch-loop", "crawl-loop", "ladder-loop", "death_back_a"}; arm = g["arm"]; arm.animation_data.action = None
    for a in list(bpy.data.actions):
        if a.name not in keep: bpy.data.actions.remove(a)
    for pb in arm.pose.bones: pb.rotation_quaternion = (1, 0, 0, 0); pb.location = (0, 0, 0)
    me = bpy.data.meshes.new("Stub"); me.from_pydata([(0, 0, 0), (.01, 0, 0), (0, .01, 0)], [], [(0, 1, 2)]); o = bpy.data.objects.new("Stub", me); bpy.context.collection.objects.link(o)
    o.vertex_groups.new(name="Hips").add([0, 1, 2], 1, "REPLACE"); o.parent = arm; o.modifiers.new("a", "ARMATURE").object = arm
    mp.cut_zombie.export(f"{OUT}/moves.glb"); print("CLIPS", sorted(a.name for a in bpy.data.actions))
body(); moves()
