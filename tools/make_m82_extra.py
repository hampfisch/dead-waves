"""The Barrett's extra parts, after the user's three pictures: a big front bell with coated glass, an eyepiece, knurled
turrets with white marks, a ribbed zoom ring, ring clamps, a spirit level, a full-length rail and hex screws.
They go into a file of their own that BoxGuns.build hangs on the rifle, so the rifle's model stays as it came.
Run: Blender -b --factory-startup -P tools/make_m82_extra.py      Then: tools/run.sh 100 --headless --import"""
import bpy, bmesh, math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); from small_parts import *
from mathutils import Matrix, Vector
OUT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))) + "/assets/models/guns"; Z = .092  # the scope's middle line
def build(detail):
    bpy.ops.wm.read_factory_settings(use_empty=True); fine = detail == 0; N = 40 if fine else 16
    TUBE = mat("tube", (.030, .031, .034), .30, .80); KNOB = mat("knob", (.013, .013, .014), .38, .65); RAIL = mat("rail", (.045, .046, .049), .36, .85); STEEL = mat("steel", (.30, .30, .31), .24, .95)
    PAINT = mat("paint", (.80, .80, .76), .6, 0); LIME = mat("level", (.45, .85, .05), .12, 0); b = LIME.node_tree.nodes["Principled BSDF"]; b.inputs["Emission Color"].default_value = (.45, .9, .05, 1); b.inputs["Emission Strength"].default_value = .35; GLASS = mat("gun_glass", (.02, .02, .03), .05, .2); BLACK = mat("black", (.004, .004, .004), .9, 0)
    group = []
    def put(o): group.append(o); return o
    def along(profile, m, seg=N): o = lathe(profile, m, seg=seg); o.data.transform(Matrix.Translation((0, 0, Z)) @ Matrix.Rotation(math.pi / 2, 4, "Y")); return put(o)
    def box(c, size, m, turn=None, bevel=.0008):
        bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.); bmesh.ops.transform(bm, matrix=Matrix.Diagonal((*size, 1)), verts=bm.verts)
        if fine and bevel: bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=1, affect="EDGES")
        bmesh.ops.transform(bm, matrix=Matrix.Translation(c) @ (turn or Matrix()), verts=bm.verts); return put(make(bm, m, False))
    # front bell, open at the end with the lens set back in it
    along([(.140, .0190), (.150, .0212), (.168, .0232), (.205, .0300), (.232, .0338), (.250, .0345), (.300, .0345), (.3015, .0340), (.3015, .0312), (.286, .0306)], TUBE); along([(.2480, .0344), (.2490, .0352), (.2520, .0352), (.2530, .0344)], KNOB); along([(.2840, .0308), (.2862, .0306), (.2890, .0220), (.2900, .0110), (.2903, .0010)], GLASS)
    # eyepiece: a black bell with a lip, its lens set back in it
    along([(-.050, .0215), (-.060, .0285), (-.066, .0300), (-.118, .0302), (-.1200, .0292), (-.1200, .0262), (-.1100, .0252)], KNOB); along([(-.0700, .0299), (-.0710, .0308), (-.0760, .0308), (-.0770, .0299)], STEEL); along([(-.1088, .0254), (-.1102, .0252), (-.1118, .0150), (-.1122, .0010)], GLASS)
    # zoom ring with ribs
    along([(-.052, .0215), (-.051, .0238), (-.030, .0238), (-.029, .0205)], KNOB)
    for i in range(30 if fine else 0): a = i * math.tau / 30; box((-.0405, .0242 * math.cos(a), Z + .0242 * math.sin(a)), (.0175, .0022, .0026), KNOB, Matrix.Rotation(a - math.pi / 2, 4, "X"), .0004)
    # three turrets: cap, knurled side, ring of white marks
    def turret(turn, base, r, h):
        T = Matrix.Translation((.070, 0, Z)) @ turn; first = len(group)
        put(lathe([(base - .010, r * .82), (base, r * .82), (base, r), (base + h * .42, r), (base + h * .42, r * .94), (base + h * .50, r * .94), (base + h * .50, r * 1.04), (base + h - .0015, r * 1.04), (base + h, r * .96)], KNOB, seg=N)); put(lathe([(base + h - .0002, r * .60), (base + h + .0006, r * .58)], TUBE, seg=N))
        if fine:
            for i in range(34): a = i * math.tau / 34; box((r * 1.05 * math.cos(a), r * 1.05 * math.sin(a), base + h * .76), (.0013, .0014, h * .40), KNOB, Matrix.Rotation(a, 4, "Z"), 0)
            for i in range(28): a = i * math.tau / 28; tall = .24 if i % 4 == 0 else .13; box((r * math.cos(a), r * math.sin(a), base + h * (.04 + tall / 2)), (.0005, .00055, h * tall), PAINT, Matrix.Rotation(a, 4, "Z"), 0)
            box((r * .28, 0, base + h + .0008), (r * .52, .0011, .0006), PAINT, None, 0)
        for o in group[first:]: o.data.transform(T)
    turret(Matrix(), .0205, .0148, .0265); turret(Matrix.Rotation(-math.pi / 2, 4, "X"), .0205, .0138, .0225); turret(Matrix.Rotation(math.pi / 2, 4, "X"), .0205, .0144, .0320)
    # clamps with hex screws, and a spirit level on the rear one
    for x in (.008, .130):
        along([(x - .0095, .0195), (x - .0095, .0232), (x - .0085, .0242), (x + .0085, .0242), (x + .0095, .0232), (x + .0095, .0195)], TUBE)
        for s in (-1, 1):
            box((x, s * .0228, Z), (.0185, .0090, .0105), TUBE, None, .0012); box((x, s * .0175, .0560), (.0200, .0100, .0300), RAIL, None, .0012)
            for dx in (-.0048, .0048): put(lathe([(Z + .0050, .0026), (Z + .0066, .0025), (Z + .0070, .0019)], STEEL, (x + dx, s * .0236, 0), 10 if fine else 6))
            o = lathe([(0, .0052), (.0040, .0050), (.0050, .0036)], STEEL, seg=6); o.data.transform(Matrix.Translation((x, s * .0222, .0470)) @ Matrix.Rotation(-s * math.pi / 2, 4, "X")); put(o)
    box((.008, 0, Z + .0262), (.0130, .0330, .0060), KNOB, None, .0014); o = lathe([(-.0125, .0020), (-.0115, .0034), (.0115, .0034), (.0125, .0020)], LIME, seg=12); o.data.transform(Matrix.Translation((.008, 0, Z + .0300)) @ Matrix.Rotation(math.pi / 2, 4, "X")); put(o)
    for y in (-.0042, .0042): box((.008, y, Z + .0300), (.0072, .0007, .0071), BLACK, None, 0)
    # the rail along the top
    box((.335, 0, .0368), (.400, .0190, .0040), RAIL)
    for i in range(40): x = .140 + i * .0100; (.500 < x < .555) or box((x, 0, .0410), (.0052, .0212, .0052), RAIL)
    # screws and pins along both sides
    for x, z in ((-.330, .010), (-.255, .022), (-.255, -.012), (-.150, .022), (-.020, .024), (.215, .022), (.262, .020), (.262, -.018)):
        for s in (-1, 1): o = lathe([(0, .0046), (.0016, .0045), (.0024, .0034)], STEEL, seg=6 if x > -.3 else 16); o.data.transform(Matrix.Translation((x, s * .0252, z)) @ Matrix.Rotation(-s * math.pi / 2, 4, "X")); put(o); 
    bpy.ops.object.select_all(action="DESELECT"); [o.select_set(True) for o in group]; bpy.context.view_layer.objects.active = group[0]; bpy.ops.object.join(); group[0].name = "Extra"
    print("M82 EXTRA", detail, "triangles", sum(len(p.vertices) - 2 for p in group[0].data.polygons)); bpy.ops.export_scene.gltf(filepath=f"{OUT}/m82_extra_LOD{detail}.glb", export_apply=True)
for d in (0, 1): build(d)
