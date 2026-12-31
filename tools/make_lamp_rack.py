"""Builds the board on the building's wall where gas lamps are sold: old planks, iron hooks, two hanging lanterns and a coil of hose.
Faces -y here (+z in the game), its back on the wall at y = 0, z up from the floor.
Run: Blender -b --factory-startup -P tools/make_lamp_rack.py      Then: tools/run.sh 100 --headless --import"""
import bpy, bmesh, math, os, sys, random
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); from small_parts import *
from mathutils import Matrix
OUT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))) + "/assets/models/lamp"; random.seed(4)
bpy.ops.wm.read_factory_settings(use_empty=True)
IRON = mat("iron", (.035, .032, .03), .62, .5); BRASS = mat("brass", (.42, .25, .08), .38, .8); RUBBER = mat("hose", (.012, .012, .013), .8, 0); GLASS = mat("glass", (.75, .8, .8), .08, 0, .16); RED = mat("bottle", (.24, .018, .012), .5, .15)
WOODS = [mat(f"wood{i}", c, .85, 0) for i, c in enumerate(((.105, .062, .034), (.135, .082, .046), (.082, .050, .029)))]
MANTLE = mat("mantle", (.8, .55, .3), .9, 0); b = MANTLE.node_tree.nodes["Principled BSDF"]; b.inputs["Emission Color"].default_value = (1, .55, .2, 1); b.inputs["Emission Strength"].default_value = 4.
def box(c, size, m, roll=0., bevel=.004):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.); bmesh.ops.transform(bm, matrix=Matrix.Diagonal((*size, 1)), verts=bm.verts); bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=1, affect="EDGES")
    bmesh.ops.transform(bm, matrix=Matrix.Translation(c) @ Matrix.Rotation(roll, 4, "Y"), verts=bm.verts); return make(bm, m, False)
for i in range(6): box((random.uniform(-.02, .02), -.045, 1.02 + i * .175), (1.12 + random.uniform(-.06, .05), .026, .165), WOODS[i % 3], random.uniform(-.012, .012))
for x in (-.40, .40): box((x, -.016, 1.46), (.09, .032, 1.12), WOODS[2])
for x in (-.40, .40):
    for i in range(6): o = lathe([(0, .008), (.004, .007), (.006, .003)], IRON, seg=8); o.data.transform(Matrix.Translation((x + random.uniform(-.015, .015), -.057, 1.02 + i * .175)) @ Matrix.Rotation(math.pi / 2, 4, "X"))
def lantern(x, z, s):
    T = Matrix.Translation((x, -.17, z)) @ Matrix.Rotation(.5, 4, "Z") @ Matrix.Scale(s, 4) @ Matrix.Translation((0, 0, -3.055)); P = []
    P += [lathe([(2.24, .03), (2.27, .06), (2.30, .11), (2.335, .118), (2.345, .108)], IRON), lathe([(2.33, .022), (2.42, .018), (2.44, .030), (2.455, .012)], BRASS, seg=12), lathe([(2.745, .108), (2.755, .150), (2.775, .150), (2.83, .075), (2.85, .070), (2.90, .070), (2.905, .088), (2.92, .088), (2.95, .03), (2.965, .012)], IRON, seg=24)]
    for i in range(6): a = i * math.pi / 3; c, q = math.cos(a) * .112, math.sin(a) * .112; P.append(pipe([(c, q, 2.335), (c, q, 2.755)], .005, IRON, 6))
    P += [pipe([(-.12, 0, 2.76), (-.125, 0, 2.94), (-.07, 0, 3.03), (0, 0, 3.055), (.07, 0, 3.03), (.125, 0, 2.94), (.12, 0, 2.76)], .006, IRON, 6), lathe([(2.455, .014), (2.48, .034), (2.53, .042), (2.58, .037), (2.62, .022), (2.635, .008)], MANTLE, seg=14), lathe([(2.342, .094), (2.40, .100), (2.55, .102), (2.70, .099), (2.75, .094)], GLASS, seg=24)]
    for o in P: o.data.transform(T)
    pipe([(x, -.05, z + .03), (x, -.13, z + .05), (x, -.175, z + .01), (x, -.165, z - .025), (x, -.14, z - .015)], .007, IRON, 7)
lantern(-.27, 1.86, .78); lantern(.27, 1.80, .78)
for k in range(3): pipe([(.03 + (.095 + k * .012) * math.cos(t / 20 * 2 * math.pi), -.07 - k * .012, 1.10 + (.095 + k * .012) * math.sin(t / 20 * 2 * math.pi)) for t in range(21)], .009, RUBBER, 6)
box((0, -.075, 2.02), (.60, .018, .15), RED, .02)
ob = [o for o in bpy.data.objects]; bpy.ops.object.select_all(action="SELECT"); bpy.context.view_layer.objects.active = ob[0]; bpy.ops.object.join(); ob[0].name = "Rack"
print("RACK triangles", sum(len(p.vertices) - 2 for p in ob[0].data.polygons)); bpy.ops.export_scene.gltf(filepath=f"{OUT}/lamp_rack.glb", export_apply=True)
