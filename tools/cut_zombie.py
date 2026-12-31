"""Prepares any rigged zombie for dismemberment. Used by make_standin_zombie.py, and later on bought models.
 - splits the skin wherever the controlling bone changes from one body part to another
 - closes both sides of every cut with a torn-flesh cap
 - writes the part number to UV2.x and 'this is a cap' to UV2.y; the shader hides severed parts by number
 - adds free-standing copies of each part (Gib_*) to throw around when it comes off"""
import bpy, bmesh, numpy as np
from mathutils import Vector
PARTS = ["torso", "head", "arm_l", "forearm_l", "arm_r", "forearm_r", "leg_l", "shin_l", "leg_r", "shin_r"]
STANDARD_BONES = {"head": ["Head", "Neck"], "arm_l": ["UpperArm.L"], "forearm_l": ["LowerArm.L", "Hand.L", "Finger*.L"], "arm_r": ["UpperArm.R"],
    "forearm_r": ["LowerArm.R", "Hand.R", "Finger*.R"], "leg_l": ["UpperLeg.L"], "shin_l": ["LowerLeg.L", "Foot.L"], "leg_r": ["UpperLeg.R"], "shin_r": ["LowerLeg.R", "Foot.R"]}
from fnmatch import fnmatch
def cut(obj, rig, bones):
    of = {}
    for g in obj.vertex_groups:
        of[g.index] = next((PARTS.index(p) for p, pats in bones.items() if any(fnmatch(g.name, q) for q in pats)), 0)
    bm = bmesh.new(); bm.from_mesh(obj.data); dl = bm.verts.layers.deform.verify()
    # layers first: adding one later invalidates every face and vertex reference held
    ids = bm.faces.layers.int.new("part"); cap = bm.faces.layers.int.new("cap")
    uvl = bm.loops.layers.uv.verify()
    part = {}
    for f in bm.faces:
        s = np.zeros(len(PARTS))
        for v in f.verts:
            for g, w in v[dl].items(): s[of[g]] += w
        part[f] = int(s.argmax())
    # drop stray islands: a face takes the majority part of its neighbours
    for _ in range(6):
        for f in bm.faces:
            nb = [part[o] for e in f.edges for o in e.link_faces if o is not f]
            if nb and nb.count(part[f]) <= len(nb) // 3: part[f] = max(set(nb), key=nb.count)
    for f in bm.faces: f[ids] = part[f]
    seams = [e for e in bm.edges if len(e.link_faces) == 2 and e.link_faces[0][ids] != e.link_faces[1][ids]]
    opened = bmesh.ops.split_edges(bm, edges=seams)["edges"]  # hems, collars and hair cards are open too: cap only the cuts
    col = bm.verts.layers.float_color.get("Col"); caps = 0
    todo = {e for e in opened if e.is_valid and len(e.link_faces) == 1}
    while todo:
        e = todo.pop(); loop = [e.verts[0], e.verts[1]]
        while True:
            nx = next((x for x in loop[-1].link_edges if x in todo), None)
            if nx is None: break
            todo.discard(nx); loop.append(nx.other_vert(loop[-1]))
        if loop[0] is loop[-1]: loop.pop()
        if len(loop) < 3: continue
        f0 = e.link_faces[0]; pid = f0[ids]; c = sum((v.co for v in loop), Vector()) / len(loop)
        inner = sum((v.co for v in {v for x in loop for g in x.link_faces if g[ids] == pid for v in g.verts}), Vector()) 
        # duplicate the rim so the cap has its own hard edge and flesh colour, then a dished two-ring fan
        rims = []
        for k, dish in ((1., 0.), (.55, .010)):
            ring = []
            for v in loop:
                n = bm.verts.new(c + (v.co - c) * k * (1 + (.12 * np.sin(v.co.x * 300 + v.co.y * 210 + v.co.z * 170) if k < 1 else 0)))
                for g, w in v[dl].items(): n[dl][g] = w
                if col: n[col] = (.20, .022, .016, 1) if k == 1 else (.30, .05, .035, 1)
                ring.append(n)
            rims.append(ring)
        m = bm.verts.new(c)
        for g, w in loop[0][dl].items(): m[dl][g] = w
        if col: m[col] = (.72, .62, .48, 1)  # bone
        fs = []; N = len(loop); flip = any(l.vert is loop[0] and l.link_loop_next.vert is loop[1] for l in f0.loops)
        for i in range(N):
            j = (i + 1) % N; a, b, p, q = rims[0][i], rims[0][j], rims[1][i], rims[1][j]
            for t in ((a, b, q), (a, q, p), (p, q, m)):
                try: fs.append(bm.faces.new(t[::-1] if flip else t))
                except ValueError: pass
        for f in fs: f[ids] = pid; f[cap] = 1; f.smooth = False
        caps += 1
    uv2 = bm.loops.layers.uv.new("Parts")
    for f in bm.faces:
        for l in f.loops: l[uv2].uv = ((f[ids] + .5) / 16, 1 - (.75 if f[cap] else .25))  # glTF flips V
    bm.to_mesh(obj.data); print("CUT caps", caps, "triangles", len(bm.faces))
    for pid in range(1, len(PARTS)):
        b2 = bm.copy(); i2 = b2.faces.layers.int["part"]
        want = {pid} | ({pid + 1} if PARTS[pid] in ("arm_l", "arm_r", "leg_l", "leg_r") else set())
        bmesh.ops.delete(b2, geom=[f for f in b2.faces if f[i2] not in want], context="FACES")
        me = bpy.data.meshes.new("Gib_" + PARTS[pid]); b2.to_mesh(me); b2.free(); me.transform(__import__("mathutils").Matrix.Translation(-sum((v.co for v in me.vertices), Vector()) / max(1, len(me.vertices))))
        o = bpy.data.objects.new("Gib_" + PARTS[pid], me); bpy.context.collection.objects.link(o)
        m = o.modifiers.new("d", "DECIMATE"); m.ratio = min(1, 900 / max(1, len(me.polygons))); bpy.context.view_layer.objects.active = o; bpy.ops.object.modifier_apply(modifier="d")
    rng = np.random.default_rng(2)
    for k in range(3):  # loose chunks for burst heads
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=.035); o = bpy.context.object; o.name = f"Gib_chunk_{k}"
        for v in o.data.vertices: v.co *= float(rng.uniform(.55, 1.25)); v.co.z *= .7
        ca = o.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        for d in ca.data: d.color = (*(np.array([.30, .04, .03]) * rng.uniform(.5, 1.3)), 1)
        o.data.uv_layers.new(name="UVMap") if not o.data.uv_layers else None; u = o.data.uv_layers.new(name="Parts")
        for d in u.data: d.uv = (.5 / 16, .25)
    bm.free()
def export(path):
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_animations=True, export_animation_mode="ACTIONS", export_skins=True, export_materials="NONE",
        export_vertex_color="ACTIVE", export_force_sampling=True, export_optimize_animation_size=True, export_def_bones=False)
    print("EXPORTED", path)
