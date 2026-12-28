"""Builds burnt-out stand-in vehicles for the highway until a scanned pack is chosen.
Run: Blender -b --factory-startup -P tools/make_standin_wrecks.py
Vertex colour: r = paint left, g = soot, b = free, a = baked ambient occlusion. World shader: world/shaders/wreck.gdshader"""
import bpy, bmesh, math, os, numpy as np
from mathutils import Vector, Matrix, noise
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); OUT = f"{ROOT}/assets/models/wrecks"; os.makedirs(OUT, exist_ok=True)
def new(name, bm):
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free(); o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o); return o
def prism(profile, w, taper=0., z0=0., z1=1., bevel=0.):
    """Side outline [(y, z)...] pulled across the width; the top can lean inwards."""
    bm = bmesh.new(); a = [bm.verts.new((-w / 2, y, z)) for y, z in profile]; b = [bm.verts.new((w / 2, y, z)) for y, z in profile]; n = len(a)
    bm.faces.new(a); bm.faces.new(b[::-1])
    for i in range(n): bm.faces.new((a[i], b[i], b[(i + 1) % n], a[(i + 1) % n]))
    for v in bm.verts: v.co.x *= 1 - taper * min(1, max(0, (v.co.z - z0) / (z1 - z0)))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); o = new("p", bm)
    if bevel: mod(o, "BEVEL", width=bevel, segments=3, limit_method="ANGLE", angle_limit=.5)
    return o
def box(size, at, rot=(0, 0, 0), bevel=0.):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1, matrix=Matrix.LocRotScale(Vector(at), __import__("mathutils").Euler(rot), Vector(size))); o = new("b", bm)
    if bevel: mod(o, "BEVEL", width=bevel, segments=2)
    return o
def cyl(r, h, at, axis="X", seg=28):
    bm = bmesh.new(); m = Matrix.Translation(at) @ (Matrix.Rotation(math.pi / 2, 4, "Y") if axis == "X" else Matrix.Rotation(math.pi / 2, 4, "X") if axis == "Y" else Matrix())
    bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=r, depth=h, matrix=m); return new("c", bm)
def mod(o, kind, **kw):
    bpy.context.view_layer.objects.active = o; m = o.modifiers.new("m", kind)
    for k, v in kw.items(): setattr(m, k, v)
    bpy.ops.object.modifier_apply(modifier="m")
def join(objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1: bpy.ops.object.join()
    return bpy.context.view_layer.objects.active
def boolean(o, tools, op="DIFFERENCE"):
    for t in tools: mod(o, "BOOLEAN", operation=op, solver="EXACT", object=t); bpy.data.objects.remove(t)
def vehicle(name, L, W, floor, hood, belt, roof, cab, wheels, r, doors, bed=None, seed=1, bonnet=0., tilt=0., taper=.16, panel=False):
    """cab = (windscreen base, windscreen top, rear top, rear base) along y; the front of the car is at -y."""
    rng = np.random.default_rng(seed); f, b = -L / 2, L / 2; a0, a1, a2, a3 = cab
    low = [(f + .06, floor), (f, floor + .22), (f + .03, hood - .16), (f + .22, hood - .03), (a0, belt - .02), (a3, belt), (b - .10, belt - .05), (b, belt - .28), (b - .04, floor + .1), (b - .16, floor)]
    body = prism(low, W, .05, floor + .5, belt, .055); top = prism([(a0, belt - .10), (a0, belt - .02), (a1, roof - .03), ((a1 + a2) / 2, roof), (a2, roof - .03), (a3, belt - .02), (a3, belt - .10)], W * .97, taper, belt, roof, .05)
    boolean(body, [top], "UNION"); t = .055; cuts = []
    cuts.append(prism([(a0 + .10, floor + .16), (a0 + .10, belt - .03), (a1 + .07, roof - t), (a2 - .07, roof - t), (a3 - .10, belt - .03), (a3 - .10, floor + .16)], W - .17, taper * .92, belt, roof))
    cuts.append(box((W * (1 - taper) * .86, L * 1.2, roof - belt - .15), (0, 0, (roof + belt) / 2 + .02)) if not panel else box((W * .74, a1 - f + .4, roof - belt - .15), (0, (f + a1) / 2 - .2, (roof + belt) / 2 + .02)))
    for y0, y1 in doors:  # side windows
        cuts.append(prism([(y0, belt + .045), (max(y0, a1 + (a0 - a1) * .16), roof - .115), (min(y1, a2 + (a3 - a2) * .16), roof - .115), (y1, belt + .045)], W * 1.3))
    for y in wheels:
        for s in (-1, 1): cuts.append(cyl(r * 1.22, .34, (s * (W / 2 - .06), y, r * .92)))
    cuts.append(prism([(f + .30, floor + .12), (f + .30, hood - .02 + .6), (a0 - .12, hood + .6), (a0 - .12, floor + .12)], W - .34))  # engine bay
    if bed: cuts.append(box((W - .16, bed[1] - bed[0], belt - floor - .25), (0, sum(bed) / 2, (belt + floor + .25) / 2 + .06)))
    for s in (-1, 1): cuts.append(cyl(.095, .22, (s * (W / 2 - .27), f + .05, hood - .24), "Y", 20))
    cuts.append(box((W * .46, .16, .13), (0, f + .02, hood - .24)))
    for y0, y1 in doors:  # door gaps
        for y in (y0 - .055, y1 + .055):
            for s in (-1, 1): cuts.append(box((.05, .014, belt - floor - .16), (s * W / 2, y, (belt + floor) / 2 + .06)))
    boolean(body, cuts); parts = [body]
    slope = math.atan2(belt - hood, a0 - f - .22)
    lid = box((W - .30, a0 - f - .40, .03), (0, 0, 0), bevel=.010); h = a0 - .12
    lid.data.transform(Matrix.Translation((0, h, belt - .005)) @ Matrix.Rotation(slope - bonnet, 4, "X") @ Matrix.Translation((0, -(a0 - f - .40) / 2, 0))); parts.append(lid)
    parts += [box((.55, .55, .42), (.03, (f + a0) / 2 + .1, floor + .42), (0, .05, .1), .04), box((W - .5, .06, .4), (0, f + .36, floor + .38), bevel=.01)]
    for y in (f - .02, b + .02): parts.append(box((W * .97, .11, .17), (.02, y, floor + .18), (0, .02 * rng.normal(), .03 * rng.normal()), .035))
    for k, row in enumerate(np.arange(a1 + .25, a3 - .55, .98)):  # burnt seat frames
        for x in (-W * .22, W * .22): parts += [box((.46, .46, .08), (x, row, floor + .42), (.06, 0, 0), .02), box((.44, .07, .56), (x, row + .27, floor + .70), (-.22, 0, .02), .02)]
    parts.append(cyl(.17, .03, (-W * .22, a0 + .42, belt - .02), "Y", 20)); parts.append(box((W - .2, .24, .20), (0, a0 + .22, belt - .16), bevel=.03))
    for i, y in enumerate(wheels):
        for s in (-1, 1):
            flat = rng.random() < .65; x = s * (W / 2 - .13); c = r * (.74 if flat else 1)
            rim = cyl(r * .66, .19, (x, y, c), seg=24); boolean(rim, [cyl(r * .54, .10, (x + s * .09, y, c), seg=24)]); parts += [rim, cyl(r * .13, .20, (x, y, c), seg=12)]
            for k in range(5): q = 2 * math.pi * k / 5; parts.append(box((.03, r * .10, r * .52), (x + s * .045, y + math.sin(q) * r * .3, c + math.cos(q) * r * .3), (-q, 0, 0)))
            if not flat:
                bpy.ops.mesh.primitive_torus_add(major_radius=r * .83, minor_radius=r * .20, major_segments=28, minor_segments=10, location=(x, y, r), rotation=(0, math.pi / 2, 0)); parts.append(bpy.context.object)
            else: parts.append(box((.22, r * 1.5, .05), (x, y, .025), (0, 0, .05), .02))
    for p in parts: p.select_set(True); bpy.context.view_layer.objects.active = p; bpy.ops.object.transform_apply(location=True, rotation=True, scale=True) if p.location.length or True else None; bpy.ops.object.select_all(action="DESELECT")
    soot = {}; o = join(parts); o.name = o.data.name = name; me = o.data
    bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.002); bmesh.ops.triangulate(bm, faces=bm.faces)
    for _ in range(4):
        long = [e for e in bm.edges if e.calc_length() > .34]
        if not long: break
        bmesh.ops.subdivide_edges(bm, edges=long, cuts=1); bmesh.ops.triangulate(bm, faces=bm.faces)
    # dents, sag and buckled sheet metal
    hits = [(Vector((rng.choice([-1, 1]) * W / 2, rng.uniform(f, b), rng.uniform(floor + .1, roof))), rng.uniform(.25, .6), rng.uniform(.04, .13)) for _ in range(7)] + [(Vector((rng.uniform(-.5, .5), (a1 + a2) / 2, roof)), .8, .10)]
    for v in bm.verts:
        c = v.co.copy(); n3 = Vector((noise.noise(c * 1.7 + Vector((seed, 0, 0))), noise.noise(c * 1.7 + Vector((0, seed, 9))), noise.noise(c * 1.7 + Vector((5, 0, seed))))); k = min(1, c.z / .5)
        v.co += n3 * .028 * k
        for at, rad, deep in hits:
            q = (c - at).length / rad
            if q < 1: v.co += Vector((-c.x, 0, .55 - c.z)).normalized() * deep * (1 - q * q)**2
        v.co.z += tilt * c.x * k
    bm.normal_update(); uv = bm.loops.layers.uv.verify()
    for fc in bm.faces:
        n = fc.normal; ax = max(range(3), key=lambda i: abs(n[i]))
        for l in fc.loops: p = l.vert.co; l[uv].uv = ((p.y, p.z) if ax == 0 else (p.x, p.z) if ax == 1 else (p.x, p.y))
    bm.to_mesh(me); bm.free()
    bpy.ops.object.select_all(action="DESELECT"); o.select_set(True); bpy.context.view_layer.objects.active = o; bpy.ops.object.shade_smooth_by_angle(angle=math.radians(38))
    # bake ambient occlusion per vertex
    bpy.ops.mesh.primitive_plane_add(size=30); plane = bpy.context.object; o.select_set(True); plane.select_set(False); bpy.context.view_layer.objects.active = o
    sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = 48; sc.cycles.device = "CPU"; ao = me.color_attributes.new("AO", "FLOAT_COLOR", "POINT"); me.color_attributes.active_color = ao
    if not me.materials: me.materials.append(bpy.data.materials.new("Wreck"))
    sc.render.bake.target = "VERTEX_COLORS"; bpy.ops.object.bake(type="AO"); bpy.data.objects.remove(plane)
    n = len(me.vertices); A = np.empty(n * 4, np.float32); me.color_attributes["AO"].data.foreach_get("color", A); A = A.reshape(-1, 4)[:, 0]; P = np.array([v.co for v in me.vertices])
    q = np.array([noise.fractal(Vector(p) * 1.3 + Vector((seed * 3, 0, 0)), 1., 2., 4) for p in P]); cabin = np.exp(-(((P[:, 1] - (a0 + a2) / 2) / (.42 * (a3 - a0)))**2)) * (P[:, 2] > belt - .2)
    paint = np.clip(.42 + q * .9 - cabin * .55 - (P[:, 1] < a0) * .22 * (bonnet > 0), 0, 1); black = np.clip(cabin * .9 - q * .6 + (1 - A) * .35, 0, 1)
    me.color_attributes.remove(me.color_attributes["AO"]); ca = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT"); ca.data.foreach_set("color", np.c_[paint, black, np.zeros(n), np.clip(A * 1.05, 0, 1)].astype(np.float32).ravel()); me.color_attributes.active_color = ca
    o.select_set(True); bpy.ops.export_scene.gltf(filepath=f"{OUT}/{name}.glb", export_format="GLB", use_selection=True, export_materials="PLACEHOLDER", export_vertex_color="ACTIVE", export_all_vertex_colors=False)
    print("WRECK", name, "triangles", len(me.polygons), "size", [round(x, 2) for x in o.dimensions], "mean light", A.mean().round(2))
def fresh(): bpy.ops.wm.read_factory_settings(use_empty=True)
JOBS = {
 "sedan": dict(L=4.6, W=1.80, floor=.20, hood=.88, belt=.94, roof=1.40, cab=(-.95, -.25, 1.05, 1.62), wheels=(-1.38, 1.36), r=.33, doors=[(-.42, .38), (.50, 1.22)], seed=3, bonnet=.0, tilt=.02),
 "hatch": dict(L=4.0, W=1.74, floor=.20, hood=.92, belt=.98, roof=1.47, cab=(-.95, -.30, 1.45, 1.86), wheels=(-1.25, 1.24), r=.32, doors=[(-.45, .42), (.54, 1.42)], seed=5, bonnet=.95, tilt=-.02),
 "suv": dict(L=4.8, W=1.92, floor=.30, hood=1.08, belt=1.16, roof=1.80, cab=(-.95, -.35, 1.98, 2.24), wheels=(-1.45, 1.42), r=.40, doors=[(-.50, .42), (.54, 1.34), (1.48, 1.98)], seed=8, tilt=.03),
 "pickup": dict(L=5.4, W=1.94, floor=.34, hood=1.08, belt=1.14, roof=1.78, cab=(-1.15, -.55, .62, .84), wheels=(-1.70, 1.62), r=.41, doors=[(-.66, .10), (.22, .66)], bed=(1.02, 2.55), seed=11, bonnet=.75),
 "van": dict(L=5.2, W=1.98, floor=.28, hood=1.10, belt=1.22, roof=2.15, cab=(-1.75, -1.15, 2.42, 2.55), wheels=(-1.62, 1.55), r=.36, doors=[(-1.25, -.42)], seed=14, taper=.08, panel=True, tilt=.02),
 "bus": dict(L=10.6, W=2.45, floor=.38, hood=1.20, belt=1.40, roof=2.95, cab=(-5.18, -5.02, 5.10, 5.22), wheels=(-3.25, 3.05), r=.50, doors=[(-4.7 + 1.22 * i, -3.62 + 1.22 * i) for i in range(8)], seed=17, taper=.05)}
import sys
pick = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else JOBS
for n in pick: fresh(); vehicle(n, **JOBS[n])
