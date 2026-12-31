"""The kit the detailed guns are built from: make_m9.py, make_m4.py, make_gun_details.py, make_ray_gun.py. Blender only.
Guns point along +x, y is their left, z is up; the barrel's middle line is z = 0 and the trigger is at x = 0.
finish() measures every corner for the worn look of world/shaders/gun.gdshader: UV2.x = how much of an edge, UV2.y = how open to the light."""
import bpy, bmesh, math, os, random, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); from small_parts import *
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
OUT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))) + "/assets/models/guns"
class Kit:
    def __init__(self, fine, size=1.):  # size: how much bigger than a gun the thing is, for measuring wear
        bpy.ops.wm.read_factory_settings(use_empty=True); self.fine = fine; self.size = size; self.N = 32 if fine else 14; self.parts = {}; self.now = "body"
    def put(self, o): self.parts.setdefault(self.now, []).append(o); return o
    def along(self, profile, m, z=0., y=0., seg=None):  # turned round a line that runs forward: (x, radius)
        o = lathe(profile, m, seg=seg or self.N); o.data.transform(Matrix.Translation((0, y, z)) @ Matrix.Rotation(math.pi / 2, 4, "Y")); return self.put(o)
    def across(self, profile, m, x, z, side=1, seg=None):  # turned round a line that runs sideways: (distance from the middle, radius)
        o = lathe(profile, m, seg=seg or self.N); o.data.transform(Matrix.Translation((x, 0, z)) @ Matrix.Rotation(-side * math.pi / 2, 4, "X")); return self.put(o)
    def up(self, profile, m, x, y=0., seg=None): return self.put(lathe(profile, m, (x, y, 0), seg or self.N))
    def _solid(self, rings, m, bevel, steps=2):
        bm = bmesh.new(); R = [[bm.verts.new(p) for p in r] for r in rings]; n = len(R[0]); bm.faces.new(R[0]); bm.faces.new(R[-1][::-1])
        for a, b in zip(R, R[1:]): [bm.faces.new((a[i], b[i], b[(i + 1) % n], a[(i + 1) % n])) for i in range(n)]
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        if bevel: bmesh.ops.bevel(bm, geom=[e for e in bm.edges if e.calc_face_angle(0) > .35], offset=bevel, segments=steps if self.fine else 1, affect="EDGES", profile=.5, clamp_overlap=True)
        return self.put(make(bm, m))
    def plate(self, outline, y0, y1, m, bevel=.0008): return self._solid([[(x, y, z) for x, z in outline] for y in (y0, y1)], m, bevel)  # a side view (x, z), given thickness
    def bar(self, section, x0, x1, m, bevel=.0008): return self._solid([[(x, y, z) for y, z in section] for x in (x0, x1)], m, bevel)  # a cross section (y, z), pulled forward
    def box(self, c, size, m, turn=None, bevel=.0005):
        bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.); bmesh.ops.transform(bm, matrix=Matrix.Diagonal((*size, 1)), verts=bm.verts)
        if bevel and self.fine: bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=1, affect="EDGES")
        bmesh.ops.transform(bm, matrix=Matrix.Translation(c) @ (turn or Matrix()), verts=bm.verts); return self.put(make(bm, m, False))
    def pipe(self, pts, r, m, seg=8): return self.put(pipe(pts, r, m, seg if self.fine else 5))
    def curve(self, pts, r, m, seg=8, steps=5):  # a rounded pipe through the points
        P = [Vector(p) for p in pts]; P = [2 * P[0] - P[1]] + P + [2 * P[-1] - P[-2]]; out = []
        for i in range(1, len(P) - 2):
            for k in range(steps): t = k / steps; a, b, c, d = P[i - 1:i + 3]; out.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
        return self.pipe(out + [P[-2]], r, m, seg)
    def screw(self, x, z, y, side, r, m, dark, slot=True, hexed=False):  # its head on a side wall that stands at y
        self.across([(y - .001, r), (y + r * .28, r * .97), (y + r * .42, r * .74)], m, x, z, side, 6 if hexed else 14 if self.fine else 8)
        if self.fine and slot: self.box((x, side * (y + r * .42), z), (r * 1.5, .0003, r * .24), dark, Matrix.Rotation(random.uniform(0, 3), 4, "Y"), 0)
        if self.fine and hexed: self.across([(y + r * .40, r * .42), (y + r * .45, r * .40)], dark, x, z, side, 6)
    def text(self, words, x, z, y, side, size, m, deep=.00018):
        if not self.fine: return
        c = bpy.data.curves.new("t", "FONT"); c.body = words; c.size = size; c.extrude = deep; c.align_x = "CENTER"; c.align_y = "CENTER"; c.resolution_u = 2; o = bpy.data.objects.new("t", c); bpy.context.collection.objects.link(o)
        me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get())); bpy.data.objects.remove(o); me.materials.clear(); me.materials.append(m)
        me.transform(Matrix.Translation((x, side * y, z)) @ Matrix.Rotation(math.pi if side > 0 else 0, 4, "Z") @ Matrix.Rotation(math.pi / 2, 4, "X")); n = bpy.data.objects.new("p", me); bpy.context.collection.objects.link(n); return self.put(n)
    def rail(self, x0, x1, z, m, half=.0106, side=0, y0=0.):  # a toothed rail on top (side 0), underneath (2) or on the left/right (1, -1), standing z from the middle
        turn = {0: Matrix(), 2: Matrix.Rotation(math.pi, 4, "X"), 1: Matrix.Rotation(-math.pi / 2, 4, "X"), -1: Matrix.Rotation(math.pi / 2, 4, "X")}[side]; first = len(self.parts.get(self.now, []))
        self.box(((x0 + x1) / 2, 0, z - .0035), (x1 - x0, half * 1.5, .004), m); n = int((x1 - x0) / .010)
        for i in range(n): x = x0 + .005 + i * .010; self._solid([[(x - .0026, y, zz) for y, zz in S] for S in ([(-half * .78, z - .0020), (-half, z + .0002), (-half * .80, z + .0026), (half * .80, z + .0026), (half, z + .0002), (half * .78, z - .0020)],)] + [[(x + .0026, y, zz) for y, zz in ((-half * .78, z - .0020), (-half, z + .0002), (-half * .80, z + .0026), (half * .80, z + .0026), (half, z + .0002), (half * .78, z - .0020))]], m, .0004 if self.fine else 0, 1)
        for o in self.parts[self.now][first:]: o.data.transform(turn)
    def finish(self, name, detail, out=OUT):
        S = self.size

        done = []
        for part, group in self.parts.items():
            bpy.ops.object.select_all(action="DESELECT"); [o.select_set(True) for o in group]; bpy.context.view_layer.objects.active = group[0]
            if len(group) > 1: bpy.ops.object.join()
            group[0].name = part; group[0].data.name = part; done.append(group[0])
        V, F = [], []
        for o in done: n = len(V); V += [v.co.copy() for v in o.data.vertices]; F += [[n + i for i in p.vertices] for p in o.data.polygons]
        tree = BVHTree.FromPolygons(V, F); rng = random.Random(3); rays = []
        while len(rays) < (28 if self.fine else 12):
            d = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1))).normalized()
            if d.z > .05: rays.append(d)
        for o in done:
            me = o.data; bm = bmesh.new(); bm.from_mesh(me); bm.normal_update(); edge = {}
            for v in bm.verts:
                s = [e.calc_face_angle_signed(0) for e in v.link_edges if len(e.link_faces) == 2]; edge[v.index] = max(0., min(1., max(s, default=0) / .8))
            seen = set()
            for v in bm.verts:  # little ribs and points are all edge; they wear less than the gun's own corners
                if v.index in seen: continue
                island, todo = [], [v]; seen.add(v.index)
                while todo:
                    a = todo.pop(); island.append(a)
                    for e in a.link_edges:
                        b = e.other_vert(a)
                        if b.index not in seen: seen.add(b.index); todo.append(b)
                if max(max(a.co[i] for a in island) - min(a.co[i] for a in island) for i in range(3)) < .0205 * S:
                    for a in island: edge[a.index] *= .5
            for l in list(me.uv_layers): me.uv_layers.remove(l)
            uv = me.uv_layers.new(name="UVMap"); wear = me.uv_layers.new(name="UV2"); memo = {}
            for p in me.polygons:
                nr = p.normal; area = p.area / S / S; small = 1. if area < 4e-5 else max(0., 1 - (area - 4e-5) / 2.2e-4) * .8; ax = max(range(3), key=lambda i: abs(nr[i]))
                for li in p.loop_indices:
                    vi = me.loops[li].vertex_index; co = me.vertices[vi].co; key = (vi, tuple(round(c, 1) for c in nr))
                    if key not in memo:
                        at = co.lerp(p.center, .12) + nr * .0006 * S; q = nr.to_track_quat("Z", "Y"); hit = 0.
                        for d in rays: h = tree.ray_cast(at, q @ d, .030 * S); hit += 0 if h[0] is None else (1 - h[3] / (.030 * S)) ** .5
                        memo[key] = max(0., 1 - 1.25 * hit / len(rays))
                    uv.data[li].uv = (co[(ax + 1) % 3] * 10, co[(ax + 2) % 3] * 10); wear.data[li].uv = (edge[vi] * small, 1 - memo[key])
            bm.free()
        print(name.upper(), detail, "triangles", sum(len(p.vertices) - 2 for o in done for p in o.data.polygons)); bpy.ops.object.select_all(action="SELECT")
        bpy.ops.export_scene.gltf(filepath=f"{out}/{name}_LOD{detail}.glb", export_apply=True)
def mirror(half): return [(y, z) for y, z in half] + [(-y, z) for y, z in half[::-1]]  # one side of a cross section, from the bottom up, to the whole
