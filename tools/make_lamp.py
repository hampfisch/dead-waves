"""Builds the gas lamp: a red propane bottle on a steel foot, a hose up a pole, and a glass lantern with a glowing mantle.
Run: Blender -b --factory-startup -P tools/make_lamp.py      Then: tools/run.sh 100 --headless --import"""
import bpy, math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); from small_parts import *
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); OUT = f"{ROOT}/assets/models/lamp"; os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
IRON = mat("iron", (.035, .032, .03), .62, .5); BRASS = mat("brass", (.42, .25, .08), .38, .8); RED = mat("bottle", (.24, .018, .012), .5, .15); RUBBER = mat("hose", (.012, .012, .013), .8, 0); GLASS = mat("glass", (.75, .8, .8), .08, 0, .16); MANTLE = mat("mantle", (.8, .78, .7), .9, 0)
SOLID = []
S = SOLID.append
for i in range(3): a = i * 2 * math.pi / 3 + .4; c, s = math.cos(a), math.sin(a); S(pipe([(0, 0, .42), (c * .16, s * .16, .30), (c * .40, s * .40, .015)], .016, IRON)); S(lathe([(0, .045), (.014, .045), (.02, .03)], IRON, (c * .41, s * .41, 0), 12))
S(lathe([(.34, .034), (.36, .040), (.46, .040), (.48, .026), (1.25, .024), (1.27, .031), (1.33, .031), (1.35, .021), (2.26, .019)], IRON))
b = (.17, -.08, 0); S(lathe([(0, .10), (.03, .108), (.05, .112), (.06, .122), (.08, .13), (.36, .13), (.40, .122), (.43, .10), (.445, .05), (.455, .03)], RED, b, 24)); S(lathe([(.13, .1315), (.137, .1325), (.143, .1315)], RED, b, 24)); S(lathe([(.455, .022), (.52, .022), (.525, .012), (.56, .012)], BRASS, b, 14)); S(lathe([(.56, .034), (.575, .037), (.59, .034)], IRON, b, 10))
for q in range(4): a = q * math.pi / 2 + .5; S(pipe([(b[0] + .085 * math.cos(a), b[1] + .085 * math.sin(a), .42), (b[0] + .088 * math.cos(a), b[1] + .088 * math.sin(a), .56)], .008, RED, 6))
S(pipe([(b[0] + .092 * math.cos(t / 16 * 2 * math.pi), b[1] + .092 * math.sin(t / 16 * 2 * math.pi), .56) for t in range(17)], .009, RED, 6))
S(pipe([(b[0], b[1], .50), (.10, -.05, .53), (.045, -.035, .66), (.034, .02, .95), (.036, -.012, 1.3), (.03, .022, 1.7), (.034, -.01, 2.05), (.022, -.004, 2.24)], .009, RUBBER, 7))
# the lantern
S(lathe([(2.24, .03), (2.27, .06), (2.30, .11), (2.335, .118), (2.345, .108)], IRON)); S(lathe([(2.33, .022), (2.42, .018), (2.44, .030), (2.455, .012)], BRASS, seg=14))
S(lathe([(2.745, .108), (2.755, .150), (2.775, .150), (2.83, .075), (2.85, .070), (2.90, .070), (2.905, .088), (2.92, .088), (2.95, .03), (2.965, .012)], IRON, seg=24))
for i in range(6): a = i * math.pi / 3; c, s = math.cos(a) * .112, math.sin(a) * .112; S(pipe([(c, s, 2.335), (c, s, 2.755)], .005, IRON, 6))
for z in (2.47, 2.61): S(pipe([(.112 * math.cos(t / 24 * 2 * math.pi), .112 * math.sin(t / 24 * 2 * math.pi), z) for t in range(25)], .0035, IRON, 5))
S(pipe([(-.12, 0, 2.76), (-.125, 0, 2.94), (-.07, 0, 3.03), (0, 0, 3.055), (.07, 0, 3.03), (.125, 0, 2.94), (.12, 0, 2.76)], .005, IRON, 6))
mantle = lathe([(2.455, .014), (2.48, .034), (2.53, .042), (2.58, .037), (2.62, .022), (2.635, .008)], MANTLE, seg=16); mantle.name = "Mantle"
glass = lathe([(2.342, .094), (2.40, .100), (2.55, .102), (2.70, .099), (2.75, .094)], GLASS, seg=28); glass.name = "Glass"
bpy.ops.object.select_all(action="DESELECT")
for o in SOLID: o.select_set(True)
bpy.context.view_layer.objects.active = SOLID[0]; bpy.ops.object.join(); SOLID[0].name = "Lamp"
print("LAMP triangles", sum(len(p.vertices) - 2 for o in bpy.data.objects for p in o.data.polygons)); bpy.ops.export_scene.gltf(filepath=f"{OUT}/gas_lamp.glb", export_apply=True)
