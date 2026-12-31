"""Shapes shared by the small models: make_lamp.py and make_ray_gun.py. Blender only."""
import bpy, bmesh, math
from mathutils import Vector
def mat(name, col, rough, metal, alpha=1.):
    m = bpy.data.materials.new(name); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]; b.inputs["Base Color"].default_value = (*col, 1); b.inputs["Roughness"].default_value = rough; b.inputs["Metallic"].default_value = metal
    if alpha < 1: b.inputs["Alpha"].default_value = alpha; m.surface_render_method = "BLENDED"
    return m
def make(bm, m, smooth=True):
    me = bpy.data.meshes.new("m"); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free(); o = bpy.data.objects.new("p", me); bpy.context.collection.objects.link(o); me.materials.append(m)
    for p in me.polygons: p.use_smooth = smooth
    if smooth: me.set_sharp_from_angle(angle=math.radians(38))
    return o
def lathe(profile, m, at=(0, 0, 0), seg=20):
    bm = bmesh.new(); rings = [[bm.verts.new((at[0] + r * math.cos(2 * math.pi * i / seg), at[1] + r * math.sin(2 * math.pi * i / seg), at[2] + z)) for i in range(seg)] for z, r in profile]
    for a, c in zip(rings, rings[1:]): [bm.faces.new((a[i], a[(i + 1) % seg], c[(i + 1) % seg], c[i])) for i in range(seg)]
    bm.faces.new(rings[0][::-1]); bm.faces.new(rings[-1]); return make(bm, m)
def pipe(pts, r, m, seg=8):
    bm = bmesh.new(); P = [Vector(p) for p in pts]; rings = []
    for i, p in enumerate(P):
        d = (P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]).normalized(); s = d.cross(Vector((.2, .9, .35))).normalized(); u = s.cross(d)
        rings.append([bm.verts.new(p + (s * math.cos(2 * math.pi * k / seg) + u * math.sin(2 * math.pi * k / seg)) * r) for k in range(seg)])
    for a, c in zip(rings, rings[1:]): [bm.faces.new((a[k], a[(k + 1) % seg], c[(k + 1) % seg], c[k])) for k in range(seg)]
    bm.faces.new(rings[0][::-1]); bm.faces.new(rings[-1]); return make(bm, m)
