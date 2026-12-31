"""Extra parts that make the M40, MG 42, BAR and Uzi as detailed as the Barrett (user, 28 Dec 2026), after photos on Wikimedia Commons.
Each goes into ID_extra_LOD*.glb, which BoxGuns.build hangs on the gun, so the models themselves stay as they came.
M40: a modern scope like the Barrett's. MG 42: a ring sight. The BAR and Uzi keep their standard sights (user rule): nothing here may stand in their way.
Run: Blender -b --factory-startup -P tools/make_gun_details.py      Then: tools/run.sh 100 --headless --import"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); from gun_parts import *
turnx = lambda a: Matrix.Rotation(a, 4, "X")
def paints():
    global TUBE, KNOB, STEEL, PARK, DARK, WHITE, GLASS, BRASS, RED, REFLEX
    TUBE = mat("tube", (.024, .025, .027), .34, .75); KNOB = mat("knob", (.012, .012, .013), .42, .6); STEEL = mat("steel", (.28, .28, .28), .28, .95); PARK = mat("parkerized", (.055, .058, .062), .50, .80)
    DARK = mat("dark", (.004, .004, .004), .9, 0); WHITE = mat("mark", (.62, .61, .56), .6, 0); GLASS = mat("gun_glass", (.02, .02, .03), .05, .2); BRASS = mat("brass", (.50, .31, .10), .32, .95); RED = mat("reddot", (.5, .02, .012), .5, 0); REFLEX = mat("reflex", (.1, .1, .1), .05, 0)
def modern_scope(k, Z, x0, s, foot):  # the Barrett's kind of scope, s times its size, turrets at x0, standing on a rail whose top is at foot
    N = k.N; fine = k.fine; X = lambda x: x0 + (x - .070) * s
    A = lambda prof, m: k.along([(X(x), r * s) for x, r in prof], m, Z)
    A([(-.055, .0205), (.146, .0205)], TUBE); A([(.140, .0190), (.150, .0212), (.168, .0232), (.205, .0300), (.232, .0338), (.250, .0350), (.300, .0350), (.3015, .0345), (.3015, .0314), (.286, .0308)], TUBE)
    for x in (.2500, .2920): A([(x - .0020, .0349), (x - .0010, .0357), (x + .0010, .0357), (x + .0020, .0349)], KNOB)
    A([(.2840, .0310), (.2862, .0308), (.2890, .0220), (.2900, .0110), (.2903, .0010)], GLASS)
    A([(-.050, .0215), (-.060, .0285), (-.066, .0300), (-.118, .0302), (-.1200, .0292), (-.1200, .0262), (-.1100, .0252)], KNOB); A([(-.0700, .0299), (-.0710, .0308), (-.0760, .0308), (-.0770, .0299)], STEEL); A([(-.1088, .0254), (-.1102, .0252), (-.1118, .0150), (-.1122, .0010)], GLASS)
    A([(-.052, .0215), (-.051, .0238), (-.030, .0238), (-.029, .0205)], KNOB)
    for i in range(30 if fine else 0): a = i * math.tau / 30; k.box((X(-.0405), .0242 * s * math.cos(a), Z + .0242 * s * math.sin(a)), (.0175 * s, .0022 * s, .0026 * s), KNOB, turnx(a - math.pi / 2), .0003)
    k.box((X(-.0405), 0, Z + .0262 * s), (.0150 * s, .0040, .0045), KNOB, None, .0008)  # fin to turn the zoom ring by
    for i in range(9 if fine else 0): a = math.radians(140 - i * 13); k.box((X(-.0255), .0208 * s * math.cos(a), Z + .0208 * s * math.sin(a)), (.0030 if i % 2 else .0048, .0005, .0006), WHITE, turnx(a - math.pi / 2), 0)
    def turret(turn, base, r, h):
        T = Matrix.Translation((x0, 0, Z)) @ turn; first = len(k.parts["body"]); base *= s; r *= s; h *= s
        k.put(lathe([(base - .010 * s, r * .82), (base, r * .82), (base, r), (base + h * .42, r), (base + h * .42, r * .94), (base + h * .50, r * .94), (base + h * .50, r * 1.04), (base + h - .0015, r * 1.04), (base + h, r * .96)], KNOB, seg=N)); k.put(lathe([(base + h - .0002, r * .60), (base + h + .0006, r * .58)], TUBE, seg=N))
        if fine:
            for i in range(34): a = i * math.tau / 34; k.box((r * 1.05 * math.cos(a), r * 1.05 * math.sin(a), base + h * .76), (.0012, .0013, h * .40), KNOB, Matrix.Rotation(a, 4, "Z"), 0)
            for i in range(28): a = i * math.tau / 28; tall = .24 if i % 4 == 0 else .13; k.box((r * math.cos(a), r * math.sin(a), base + h * (.04 + tall / 2)), (.0005, .0005, h * tall), WHITE, Matrix.Rotation(a, 4, "Z"), 0)
            k.box((r * .28, 0, base + h + .0008), (r * .52, .0011, .0006), WHITE, None, 0)
        for o in k.parts["body"][first:]: o.data.transform(T)
    turret(Matrix(), .0205, .0148, .0265); turret(turnx(-math.pi / 2), .0205, .0138, .0225); turret(turnx(math.pi / 2), .0205, .0144, .0320)
    for x in (X(.008), X(.130)):
        r = .0242 * s; k.along([(x - .0088, r * .82), (x - .0088, r * .96), (x - .0078, r), (x + .0078, r), (x + .0088, r * .96), (x + .0088, r * .82)], TUBE, Z); top = Z - r * .60
        for side in (-1, 1):
            k.box((x, side * (r + .0006), Z), (.0170, .0078, .0094), TUBE, None, .0010); k.plate([(x - .0090, foot - .0045), (x + .0090, foot - .0045), (x + .0084, top + .006), (x - .0084, top + .006)], side * .0060, side * .0148, TUBE, .0010)
            for dx in (-.0044, .0044): k.put(lathe([(Z + .0046, .0024), (Z + .0060, .0023), (Z + .0064, .0017)], STEEL, (x + dx, side * (r + .0012), 0), 10 if fine else 6)); fine and k.put(lathe([(Z + .0063, .0011), (Z + .0066, .0010)], DARK, (x + dx, side * (r + .0012), 0), 6))
        k.across([(.0140, .0055), (.0185, .0053), (.0195, .0040)], STEEL, x, foot + .0010, 1, 6); k.screw(x, foot + .0010, .0146, -1, .0036, STEEL, DARK)
def m40(k):
    k.rail(-.0350, .1750, .0215, PARK); modern_scope(k, .0600, .0760, .90, .0245)
    for x, z in ((-.0190, -.0010), (.0300, -.0030), (.1660, -.0010)): k.screw(x, z, .0155, 1, .0021, STEEL, DARK, False)
    k.along([(.1790, .0166), (.1800, .0178), (.1850, .0178), (.1860, .0166)], PARK)  # recoil lug
    k.plate([(-.0400, .0050), (-.0400, .0120), (-.0560, .0155), (-.0600, .0130), (-.0560, .0090)], -.0165, -.0135, PARK, .0007); k.across([(.0140, .0014), (.0146, .0013)], RED, -.0370, .0060, -1, 10)  # safety
    k.plate([(.0040, .0060), (.0120, .0060), (.0120, -.0060), (.0040, -.0060)], .0140, .0172, PARK, .0009)  # bolt stop
    for x in (.7400, .7280, .7160): k.along([(x - .0012, .0100), (x - .0008, .0108), (x + .0008, .0108), (x + .0012, .0100)], PARK)
    k.text("7.62 mm  M40", .0950, .0040, .0158, 1, .0050, WHITE); k.text("NO. 221 654", .2250, .0030, .0160, 1, .0036, WHITE)
    for x, z in ((-.3300, -.0900), (.3000, -.0300)): k.across([(-.0215, .0036), (.0215, .0036)], PARK, x, z)
def mg42(k):
    H = .0760; x = .0480; w = .0250; h = .0185  # the ring sight on the feed cover: glass in a guarded frame
    k.plate([(x - .0340, .0440), (x + .0340, .0440), (x + .0320, .0530), (x - .0300, .0530)], -.0160, .0160, KNOB, .0014); k.rail(x - .0420, x + .0420, .0455, PARK)
    for s in (-1, 1): k.box((x + .0080, s * (w + .0016), H), (.0200, .0032, h * 2 + .0030), KNOB, None, .0011); k.plate([(x - .0200, .0520), (x + .0190, .0520), (x + .0180, .0590), (x - .0020, .0590)], s * .0150, s * (w + .0030), KNOB, .0009)
    k.box((x + .0080, 0, H + h + .0012), (.0220, w * 2 + .0064, .0030), KNOB, None, .0011); k.box((x + .0080, 0, H - h - .0012), (.0200, w * 2 + .0064, .0032), KNOB, None, .0011); k.box((x - .0140, 0, .0555), (.0220, .0200, .0060), KNOB, None, .0012)
    bm = bmesh.new(); q = [bm.verts.new(p) for p in ((x + .0080, -w, H - h), (x + .0080, w, H - h), (x + .0080, w, H + h), (x + .0080, -w, H + h))]; bm.faces.new(q); k.put(make(bm, REFLEX, False))
    k.across([(.0280, .0062), (.0340, .0060), (.0350, .0050)], KNOB, x + .0060, .0560); k.across([(.0280, .0044), (.0310, .0042)], STEEL, x - .0100, .0560, -1, 6)
    for i in range(18 if k.fine else 0): a = i * math.tau / 18; k.box((x + .0060 + .0062 * math.cos(a), .0312, .0560 + .0062 * math.sin(a)), (.0009, .0050, .0010), KNOB, Matrix.Rotation(-a, 4, "Y"), 0)
    for s in (-1, 1):
        for xx in (x - .0280, x + .0280): k.screw(xx, .0490, .0158, s, .0030, STEEL, DARK, hexed=True)
        for i in range(9): k.across([(.0238, .0026), (.0256, .0024), (.0262, .0014)], PARK, -.2600 + i * .0270, -.0245, s, 10)  # rivets
        for xx, z in ((-.2600, -.0080), (-.1700, -.0050), (.1220, .0080), (.1220, -.0180)): k.screw(xx, z, .0242, s, .0042, STEEL, DARK)
        k.bar([(s * .0240, -.0008), (s * .0256, .0002), (s * .0256, .0030), (s * .0240, .0040)], -.2640, -.0500, PARK, .0005); k.bar([(s * .0236, .0110), (s * .0252, .0118), (s * .0252, .0138), (s * .0236, .0146)], -.2640, -.0560, PARK, .0005)  # pressed ribs
        k.box((-.0350, s * .0150, .0430), (.0120, .0100, .0080), STEEL, None, .0016)  # the cover's latch
    for i in range(6): k.box((-.0080 + i * .0020 - .0100, 0, .0472), (.0009, .0300, .0010), PARK, None, 0)
    k.across([(-.0275, .0038), (.0275, .0038)], STEEL, .1160, .0360)  # hinge pin
    k.box((.1700, -.0285, .0040), (.0700, .0050, .0170), PARK, None, .0014); k.plate([(.1450, -.0030), (.1560, -.0030), (.1560, .0120), (.1450, .0120)], -.0370, -.0290, PARK, .0016)  # the lever for hot barrels
    for i in range(5 if k.fine else 0): k.box((.1470 + i * .0018, -.0372, .0045), (.0008, .0008, .0120), PARK, None, 0)
    k.curve([(.0440, -.0250, .0010), (.0440, -.0420, .0010), (.0440, -.0520, -.0060), (.0440, -.0540, -.0200)], .0042, STEEL, 10)
    for xx in (.6550, .6700, .6850): k.along([(xx - .0020, .0262), (xx - .0012, .0278), (xx + .0012, .0278), (xx + .0020, .0262)], PARK)
    for i in range(16 if k.fine else 0): a = i * math.tau / 16; k.box((.7020, .0215 * math.cos(a), .0215 * math.sin(a)), (.0120, .0030, .0030), PARK, turnx(a - math.pi / 2), .0003)
    k.text("M.G. 42", -.1650, .0068, .0243, 1, .0068, WHITE); k.text("8463  cof  44", -.1000, .0068, .0243, 1, .0050, WHITE); k.text("F", -.0640, -.0420, .0158, 1, .0050, WHITE); k.text("S", -.0480, -.0420, .0158, 1, .0050, WHITE)
def bar(k):
    for s in (-1, 1):
        k.bar([(s * .0195, -.0080), (s * .0208, -.0072), (s * .0208, .0085), (s * .0195, .0092)], -.0180, .0560, PARK, .0006); k.bar([(s * .0195, -.0330), (s * .0207, -.0322), (s * .0207, -.0300), (s * .0195, -.0292)], -.1300, .1550, PARK, .0004)
        for x, z, r in ((-.1300, .0020, .0036), (-.1050, -.0200, .0028), (.0220, -.0200, .0030), (.1460, .0120, .0036), (.1460, -.0180, .0030)): k.screw(x, z, .0200, s, r, STEEL, DARK)
    k.across([(.0200, .0060), (.0232, .0058)], PARK, -.0460, -.0260); k.plate([(-.0500, -.0230), (-.0430, -.0225), (-.0250, -.0320), (-.0270, -.0365), (-.0470, -.0290)], .0228, .0262, PARK, .0009)  # the selector
    k.text("A", -.0300, -.0165, .0200, 1, .0040, WHITE); k.text("F", -.0420, -.0140, .0200, 1, .0040, WHITE); k.text("S", -.0560, -.0165, .0200, 1, .0040, WHITE)
    k.text("U.S. AUTOMATIC RIFLE", .0780, .0170, .0202, 1, .0046, WHITE); k.text("CAL. .30  M1918A2", .0780, .0105, .0202, 1, .0046, WHITE); k.text("NO. 574 213", .0780, .0045, .0202, 1, .0040, WHITE)
    for x in [.4000 + i * .0160 for i in range(7)]: k.along([(x - .0024, .0100), (x - .0018, .0128), (x + .0018, .0128), (x + .0024, .0100)], PARK)  # cooling rings
    for i in range(12 if k.fine else 0): a = i * math.tau / 12; k.box((.5860, .0132 * math.cos(a), -.0340 + .0132 * math.sin(a)), (.0140, .0028, .0024), PARK, turnx(a - math.pi / 2), .0003)
    for x in (.6300, .7100): k.along([(x - .0030, .0100), (x - .0022, .0124), (x + .0022, .0124), (x + .0030, .0100)], PARK)
    for i in range(6): a = math.radians(30 + i * 60); k.box((.7700, .0112 * math.cos(a), .0112 * math.sin(a)), (.0260, .0030, .0014), DARK, turnx(a - math.pi / 2), 0)
    k.box((.0380, 0, -.0700), (.1020, .0330, .0060), PARK, None, .0016); k.curve([(.0000, .0100, -.0640), (-.0060, .0130, -.0740), (-.0060, .0050, -.0810)], .0022, STEEL, 6)
    for i in range(7 if k.fine else 0): k.box((-.0940, -.0262, .0295 + i * .0012), (.0150, .0010, .0005), STEEL, None, 0)
def uzi(k):
    for s in (-1, 1):
        for x, z, r in ((-.1750, .0200, .0032), (-.1750, -.0060, .0032), (.0220, .0230, .0026), (.1250, .0230, .0026)): k.screw(x, z, .0186, s, r, STEEL, DARK)
        k.bar([(s * .0186, -.0052), (s * .0200, -.0044), (s * .0200, -.0026), (s * .0186, -.0018)], -.1800, .1450, PARK, .0004); k.bar([(s * .0120, .0296), (s * .0140, .0296), (s * .0140, .0318), (s * .0120, .0318)], -.1360, .1180, PARK, .0004)
        k.across([(.0130, .0070), (.0152, .0068), (.0158, .0050)], PARK, .1400, .0400, s, 20 if k.fine else 10)
        for i in range(12 if k.fine else 0): k.box((.0420 + i * .0095, s * .0232, -.0110), (.0032, .0010, .0250), PARK, Matrix.Rotation(.35, 4, "Y"), .0003)
    for i in range(20 if k.fine else 0): a = i * math.tau / 20; k.box((.1660, .0152 * math.cos(a), .0152 * math.sin(a)), (.0130, .0024, .0020), PARK, turnx(a - math.pi / 2), .0003)
    for x in (.1950, .2060, .2170): k.along([(x - .0018, .0080), (x - .0012, .0100), (x + .0012, .0100), (x + .0018, .0080)], PARK)
    k.curve([(-.1900, .0180, .0180), (-.1960, .0300, .0180), (-.2060, .0300, .0110), (-.2060, .0300, -.0010), (-.1960, .0300, -.0060), (-.1900, .0180, -.0060)], .0018, STEEL, 6); k.curve([(.1480, .0180, .0060), (.1500, .0290, .0060), (.1500, .0310, -.0040), (.1500, .0290, -.0140), (.1480, .0180, -.0140)], .0018, STEEL, 6)
    k.box((-.0610, 0, -.0800), (.0060, .0200, .0520), PARK, None, .0018)
    k.text("SMG  9 mm", -.0400, .0230, .0190, 1, .0060, WHITE); k.text("A   R   S", -.0280, -.0140, .0218, 1, .0040, WHITE)
for d in (0, 1):
    for id, parts in (("m40", m40), ("mg42", mg42), ("bar", bar), ("uzi", uzi)): k = Kit(d == 0); random.seed(5); paints(); parts(k); k.finish(id + "_extra", d)
