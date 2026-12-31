"""Builds the Grave Ray, a retro ray gun after the user's six pictures, with our own markings: a dark red drum with a round
window on each side where rainbow lights turn, louvres, a glowing tube in rings, a trumpet, a ring sight on a stalk, wire hoops
behind and a curved guard down to a ribbed grip. Points along +x with the origin at the trigger; parts named bolt and mag.
The material "rainbow" is replaced in the game by assets/shaders/rainbow.gdshader, which counts on the drum's middle (DX, DZ).
Run: Blender -b --factory-startup -P tools/make_ray_gun.py      Then: tools/run.sh 100 --headless --import"""
import bpy, bmesh, math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); from small_parts import *
from mathutils import Matrix, Vector
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); OUT = f"{ROOT}/assets/models/guns"
Y = .062; DX, DZ = -.066, .052  # height of the barrel line; middle of the drum
def glow(name, col, power):
    m = mat(name, tuple(c * .3 for c in col), .3, 0); b = m.node_tree.nodes["Principled BSDF"]; b.inputs["Emission Color"].default_value = (*col, 1); b.inputs["Emission Strength"].default_value = power; return m
def build(detail):
    bpy.ops.wm.read_factory_settings(use_empty=True); fine = detail == 0; N = 36 if fine else 14
    RED = mat("red", (.21, .012, .010), .30, .55); DARK = mat("dark", (.022, .021, .023), .42, .7); GRIP = mat("grip", (.012, .011, .011), .55, 0)
    STEEL = mat("steel", (.33, .33, .34), .22, .95); GOLD = mat("gold", (.50, .29, .08), .30, .9); FIRE = glow("fire", (.10, 1., .22), 2.6); RAIN = glow("rainbow", (1., .4, .1), 2.)
    parts = {"body": [], "mag": [], "bolt": []}; here = ["body"]
    def put(o): parts[here[0]].append(o); return o
    def along(profile, m, y=Y, z=0., seg=N): o = lathe(profile, m, seg=seg); o.data.transform(Matrix.Translation((0, z, y)) @ Matrix.Rotation(math.pi / 2, 4, "Y")); return put(o)
    def across(profile, m, x=DX, z=DZ, seg=N, side=1): o = lathe(profile, m, seg=seg); o.data.transform(Matrix.Translation((x, 0, z)) @ Matrix.Rotation(-side * math.pi / 2, 4, "X")); return put(o)
    def plate(outline, y0, y1, m, bevel=.0015):  # outline in x, z, pulled sideways
        bm = bmesh.new(); A = [bm.verts.new((x, y0, z)) for x, z in outline]; B = [bm.verts.new((x, y1, z)) for x, z in outline]; n = len(A); bm.faces.new(A); bm.faces.new(B[::-1]); [bm.faces.new((A[i], B[i], B[(i + 1) % n], A[(i + 1) % n])) for i in range(n)]
        if fine and bevel: bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=2, affect="EDGES", profile=.5)
        return put(make(bm, m))
    def rim(a, r, y=0.): return (DX + r * math.cos(math.radians(a)), y, DZ + r * math.sin(math.radians(a)))  # 0 = forward, 90 = up, 180 = back
    def sector(a0, a1, r0, r1, y0, y1, s, m, steps=14):  # a raised piece of the drum's sloping face
        bm = bmesh.new(); rows = []
        for i in range(steps + 1):
            a = a0 + (a1 - a0) * i / steps; rows.append([bm.verts.new(rim(a, r, s * y)) for r, y in ((r0, y0 - .006), (r1, y1 - .006), (r1, y1), (r0, y0))])
        for p, q in zip(rows, rows[1:]): [bm.faces.new((p[k], p[(k + 1) % 4], q[(k + 1) % 4], q[k])) for k in range(4)]
        bm.faces.new(rows[0]); bm.faces.new(rows[-1][::-1])
        if fine: bmesh.ops.bevel(bm, geom=[e for e in bm.edges if e.calc_length() > .004 and len(e.link_faces) == 2 and e.calc_face_angle(0) > .7], offset=.0008, segments=1, affect="EDGES")
        return put(make(bm, m))
    # the drum: sideways, with sloping faces so that its windows can be seen from behind the gun
    across([(-.027, .040), (-.0275, .0555), (-.022, .0590), (.022, .0590), (.0275, .0555), (.027, .040)], RED)
    for k in range(26 if fine else 12):  # ribs round the back of the rim
        a = 112 + k * (150 / (25 if fine else 11)); c = Vector(rim(a, .0597)); r = math.radians(a); bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.); bmesh.ops.transform(bm, matrix=Matrix.Translation(c) @ Matrix.Rotation(-r, 4, "Y") @ Matrix.Diagonal((.0062, .040, .0030, 1)), verts=bm.verts); put(make(bm, DARK, False))
    for s in (-1, 1):
        across([(.026, .0520), (.0268, .0552), (.0290, .0562), (.0312, .0545), (.0312, .0520), (.0270, .0505)], DARK, side=s)
        across([(.0290, .0515), (.0292, .0514), (.0392, .0330), (.0380, .0330)], RAIN, side=s)
        across([(.0365, .0345), (.0412, .0342), (.0425, .0322), (.0425, .0300), (.0445, .0270), (.0470, .0180), (.0478, .0100)], RED, side=s); across([(.0466, .0215), (.0480, .0212), (.0482, .0190), (.0474, .0185)], GOLD, side=s)
        across([(.0470, .0088), (.0500, .0086), (.0530, .0066), (.0536, .0030)], STEEL, side=s)
        sector(-112, 10, .0325, .0530, .0428, .0318, s, RED)  # the lower front of the window is covered
        for a in (-98, -76, -54, -32, -10): sector(a - 3.2, a + 3.2, .0375, .0490, .0417, .0354, s, DARK, 2)
        for a in range(0, 360, 60):  # our own mark: six coffin nails round the hub
            o = plate([(-.0012, .0225), (.0012, .0225), (.0019, .0262), (0, .0298), (-.0019, .0262)], s * .0425, s * .0462, GOLD, 0); o.data.transform(Matrix.Translation((DX, 0, DZ)) @ Matrix.Rotation(math.radians(a), 4, "Y"))
    # wire hoops on red sockets behind
    for a, out in ((128, .021), (160, .030), (192, .032), (224, .027)):
        put(pipe([rim(a, .057, -.017), rim(a, .059 + out * .72, -.0175), rim(a, .059 + out * .95, -.0145), rim(a, .059 + out, -.009), rim(a, .059 + out, .009), rim(a, .059 + out * .95, .0145), rim(a, .059 + out * .72, .0175), rim(a, .057, .017)], .0021, STEEL, 8 if fine else 5))
        for s in (-1, 1): put(pipe([rim(a, .056, s * .017), rim(a, .068, s * .0174)], .0039, RED, 10 if fine else 6)); put(pipe([rim(a, .067, s * .0174), rim(a, .0695, s * .0175)], .0046, GOLD, 10 if fine else 6))
    # housing between the drum and the tube, louvres on both sides
    plate([(-.050, .100), (-.012, .1005), (.046, .0915), (.050, .086), (.050, .036), (.040, .022), (-.030, .016), (-.050, .024)], -.0265, .0265, RED, .005)
    for s in (-1, 1):
        plate([(-.004, .084), (.043, .080), (.043, .044), (-.004, .036)], s * .0262, s * .0280, DARK, .0006)
        for i in range(5): z = .0435 + i * .0082; put(pipe([(-.002, s * .0288, z - .001), (.041, s * .0288, z + .001)], .0025, STEEL, 8 if fine else 5))
        plate([(-.004, .0885), (.044, .0845), (.044, .0815), (-.004, .0855)], s * .026, s * .0292, GOLD, .0005)
    # collar, tube of green light in rings, nose
    along([(.044, .026), (.046, .033), (.052, .0355), (.060, .0350), (.064, .031), (.064, .024)], RED); along([(.0635, .030), (.066, .0325), (.069, .030)], GOLD)
    along([(.062, .0265), (.100, .0258), (.140, .0232)], FIRE)
    for i in range(4): x = .076 + i * .0175; r = .0296 - i * .0010; along([(x - .0036, r - .006), (x - .0034, r - .001), (x - .0018, r), (x + .0018, r), (x + .0034, r - .001), (x + .0036, r - .006)], DARK if i % 2 else RED)
    along([(.138, .0225), (.139, .0268), (.146, .0268), (.160, .0225), (.172, .0150), (.177, .0100)], RED); along([(.1395, .0262), (.1415, .0282), (.1440, .0262)], GOLD)
    o = plate([(.130, .0865), (.150, .0885), (.168, .0800), (.176, .0720), (.180, .0745), (.176, .0880), (.186, .1010), (.160, .0985)], -.0016, .0016, RED, .0005)
    along([(.174, .0075), (.252, .0068)], STEEL)
    for i in range(3 if fine else 2): x = .186 + i * .010; along([(x - .0025, .0068), (x - .0016, .0112), (x + .0016, .0112), (x + .0025, .0068)], DARK, seg=N // 2 + 4)
    along([(.236, .0080), (.238, .0128), (.244, .0128), (.250, .0110), (.262, .0135), (.284, .0205), (.300, .0255), (.304, .0262), (.304, .0225), (.284, .0160), (.262, .0070)], RED); along([(.2435, .0118), (.2460, .0142), (.2485, .0118)], GOLD); along([(.300, .0250), (.3025, .0276), (.3055, .0276), (.3065, .0240)], GOLD); along([(.262, .0062), (.300, .0040), (.310, .0008)], FIRE, seg=12)
    if fine:
        for k in range(10): a = k * math.pi / 5; put(pipe([(.268, .0150 * math.cos(a), Y + .0150 * math.sin(a)), (.296, .0245 * math.cos(a), Y + .0245 * math.sin(a))], .0010, GOLD, 5))
    # the ring sight on its stalk, high enough to see over the drum
    put(pipe([(.222, 0, Y + .006), (.224, 0, .100), (.226, 0, .1295)], .0015, STEEL, 6)); R = 24 if fine else 12; put(pipe([(.226, .0112 * math.sin(k * math.tau / R), .1410 - .0112 * math.cos(k * math.tau / R)) for k in range(R + 1)], .0014, GOLD, 6))
    put(pipe([(.226, 0, .1300), (.226, 0, .1390)], .0005, STEEL, 4)); o = lathe([(-.0017, .0004), (-.0010, .0014), (0, .0018), (.0010, .0014), (.0017, .0004)], FIRE, (.226, 0, .1410), 10); put(o)
    # ribbed grip, curved guard down to its foot, trigger
    plate([(-.052, .020), (-.014, .016), (-.020, -.020), (-.033, -.058), (-.040, -.080), (-.030, -.094), (-.040, -.106), (-.086, -.094), (-.074, -.050), (-.062, -.010)], -.0140, .0140, GRIP, .0055)
    for i in range(8 if fine else 0): z = -.006 - i * .0102; x = -.0415 - i * .0033; [put(pipe([(x + .0155, s * .0140, z + .003), (x - .0145, s * .0140, z - .001)], .0021, DARK, 6)) for s in (-1, 1)]
    for s in (-1, 1): o = lathe([(0, .0056), (.0020, .0054), (.0028, .0040)], GOLD, seg=14); o.data.transform(Matrix.Translation((-.0615, s * .0132, -.092)) @ Matrix.Rotation(-s * math.pi / 2, 4, "X")); put(o)
    put(pipe([(.052, 0, .030), (.055, 0, .012), (.052, 0, -.014), (.040, 0, -.042), (.020, 0, -.066), (-.006, 0, -.084), (-.036, 0, -.097)], .0043, RED, 10 if fine else 6))
    put(pipe([(-.002, 0, .020), (.004, 0, .002), (-.002, 0, -.012), (.003, 0, -.020)], .0030, STEEL, 6))
    # the cell under the tube: slides out and a fresh one goes in
    here[0] = "mag"; plate([(.066, .040), (.118, .042), (.114, .018), (.070, .012)], -.0125, .0125, DARK, .003); plate([(.074, .019), (.110, .022), (.110, .032), (.074, .031)], -.0137, .0137, FIRE, .001)
    # the knob on top that jumps back with every shot
    here[0] = "bolt"; o = lathe([(.0920, .0055), (.1000, .0055), (.1010, .0085), (.1050, .0095), (.1085, .0080), (.1100, .0040)], STEEL, (.030, 0, 0), 18 if fine else 10); put(o); plate([(.012, .090), (.044, .088), (.044, .0945), (.012, .0985)], -.0065, .0065, DARK, .001)
    for name, group in parts.items():
        bpy.ops.object.select_all(action="DESELECT"); [o.select_set(True) for o in group]; bpy.context.view_layer.objects.active = group[0]; bpy.ops.object.join(); group[0].name = name
    print("RAY GUN", detail, "triangles", sum(len(p.vertices) - 2 for o in bpy.data.objects for p in o.data.polygons)); bpy.ops.export_scene.gltf(filepath=f"{OUT}/ray_LOD{detail}.glb", export_apply=True)
for d in (0, 1): build(d)
