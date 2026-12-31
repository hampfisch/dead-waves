"""Builds the board on the building's ground floor wall where the Uzi hangs: old planks, a painted white outline behind the gun, iron pegs.
Faces -y here (+z in the game), its back on the wall at y = 0, z up from the floor. The gun itself is hung on it by game/building/wall_gun.gd.
Run: Blender -b --factory-startup -P tools/make_gun_board.py      Then: tools/run.sh 100 --headless --import"""
import bpy, bmesh, math, os, sys, random
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); from small_parts import *
from mathutils import Matrix
OUT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))) + "/assets/models/lamp"; random.seed(9)
bpy.ops.wm.read_factory_settings(use_empty=True)
IRON = mat("iron", (.035, .032, .03), .62, .5); RED = mat("red", (.24, .018, .012), .6, 0); CHALK = mat("chalk", (.62, .58, .50), .95, 0)
WOODS = [mat(f"wood{i}", c, .85, 0) for i, c in enumerate(((.105, .062, .034), (.135, .082, .046), (.082, .050, .029)))]
def box(c, size, m, roll=0., bevel=.004):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.); bmesh.ops.transform(bm, matrix=Matrix.Diagonal((*size, 1)), verts=bm.verts); bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=1, affect="EDGES")
    bmesh.ops.transform(bm, matrix=Matrix.Translation(c) @ Matrix.Rotation(roll, 4, "Y"), verts=bm.verts); return make(bm, m, False)
for i in range(4): box((random.uniform(-.02, .02), -.045, 1.235 + i * .175), (.92 + random.uniform(-.05, .05), .026, .165), WOODS[i % 3], random.uniform(-.012, .012))
for x in (-.32, .32): box((x, -.016, 1.5), (.09, .032, .74), WOODS[2])
for x in (-.32, .32):
    for i in range(4): o = lathe([(0, .008), (.004, .007), (.006, .003)], IRON, seg=8); o.data.transform(Matrix.Translation((x, -.057, 1.235 + i * .175)) @ Matrix.Rotation(math.pi / 2, 4, "X"))
for a, b in (((-.36, 1.29), (.36, 1.29)), ((-.36, 1.71), (.36, 1.71)), ((-.36, 1.29), (-.36, 1.71)), ((.36, 1.29), (.36, 1.71))):  # a rough painted frame
    m = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2); box((m[0], -.0595, m[1]), (max(.012, abs(a[0] - b[0])), .003, max(.012, abs(a[1] - b[1]))), CHALK, random.uniform(-.01, .01), .001)
for x in (-.12, .10): pipe([(x, -.05, 1.485), (x, -.13, 1.485), (x, -.135, 1.505)], .006, IRON, 7)
box((0, -.07, 1.90), (.44, .018, .10), RED, -.015)
ob = list(bpy.data.objects); bpy.ops.object.select_all(action="SELECT"); bpy.context.view_layer.objects.active = ob[0]; bpy.ops.object.join(); ob[0].name = "Board"
bpy.ops.export_scene.gltf(filepath=f"{OUT}/gun_board.glb", export_apply=True); print("BOARD done")
