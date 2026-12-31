"""Builds the 20 mm turret sold on the deck, after the user's picture (28 Dec 2026): a grey naval mount on a round foot, a slim black barrel with
a flared muzzle, a wide belt of rounds climbing out of the box, canvas bags and two shoulder arms. The first one is in tools/old.
The point it tilts round = origin, 1.42 m above the ground; it points along +x.
Parts: base (stands still), yoke (turns), head (turns and tilts), barrel (kicks back). Run: Blender -b --factory-startup -P tools/make_20mm.py      Then: tools/run.sh 100 --headless --import"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); from gun_parts import *
TO = os.path.dirname(os.path.dirname(os.path.abspath(__file__))) + "/assets/models/building"
F = -1.42; A = .045; tau = math.tau; RX = lambda a: Matrix.Rotation(a, 4, "X"); RY = lambda a: Matrix.Rotation(a, 4, "Y"); RZ = lambda a: Matrix.Rotation(a, 4, "Z")
def build(detail):
    k = Kit(detail == 0, 3.5); random.seed(8); fine = k.fine
    GREY = mat("paint_grey", (.36, .38, .41), .55, .15); BLACK = mat("gun_metal", (.022, .023, .026), .42, .85); STEEL = mat("steel", (.36, .36, .36), .32, .95); DARK = mat("dark", (.008, .008, .008), .9, 0); CANVAS = mat("canvas", (.40, .37, .31), .95, 0.); SEAM = mat("canvas_seam", (.27, .25, .21), .95, 0.)
    SHELL = mat("brass_shell", (.55, .38, .11), .28, .95); TIP = mat("shell_tip", (.055, .060, .065), .45, .6); BAND = mat("shell_band", (.55, .52, .12), .5, .1); INK = mat("ink", (.03, .03, .035), .6, 0.); RUBBER = mat("rubber", (.05, .035, .028), .85, 0.); LINK = mat("links", (.30, .30, .28), .35, .9)
    def bolt(x, y, z, r=.010, m=STEEL): k.put(lathe([(z, r * 1.5), (z + r * .4, r * 1.5), (z + r * .4, r), (z + r * 1.6, r), (z + r * 1.9, r * .7)], m, (x, y, 0), 6))
    def slab(pts, m, bevel=.004): return k._solid(pts, m, bevel)  # two outlines, corner to corner
    def sack(top, low, m=CANVAS):  # a canvas bag between a rim of four corners and a bottom of four, sagging a little
        n = 7; rings = []
        for i in range(n):
            t = i / (n - 1); c = sum((Vector(a).lerp(Vector(b), t) for a, b in zip(top, low)), Vector()) / 4; ring = []
            for j in range(4):
                a, b = Vector(top[j]).lerp(Vector(low[j]), t), Vector(top[(j + 1) % 4]).lerp(Vector(low[(j + 1) % 4]), t)
                for u in range(4): p = a.lerp(b, u / 4); out = (p - c); out.z = 0; ring.append(p + out.normalized() * (.016 * math.sin(math.pi * t) * math.sin(math.pi * (u / 4 + .001)) + random.uniform(-.004, .004) * (0 < i < n - 1)))
            rings.append(ring)
        o = k._solid(rings, m, 0); o.data.polygons.foreach_set("use_smooth", [True] * len(o.data.polygons))
        for i in range(4):  # rim, corner seams, stitches
            k.pipe([top[i], top[(i + 1) % 4]], .009, SEAM, 8); k.pipe([Vector(top[i]) * 1., (Vector(top[i]) + Vector(low[i])) / 2, low[i]], .0055, SEAM, 6)
        if fine:
            for i in range(4):
                a, b = Vector(top[i]), Vector(top[(i + 1) % 4])
                for u in range(1, 6): p = a.lerp(b, u / 6) - Vector((0, 0, .022)); k.put(lathe([(-.004, .007), (.004, .007)], STEEL, tuple(p), 8))
    # ---------------------------------------------------------------- foot
    k.now = "base"; N = 48 if fine else 20
    k.up([(F, .330), (F + .012, .330), (F + .012, .300), (F + .150, .285), (F + .152, .372), (F + .172, .372), (F + .174, .300), (F + .205, .300)], GREY, 0, 0, N)
    for i in range(16 if fine else 8): a = i * tau / (16 if fine else 8); k.box((.318 * math.cos(a), .318 * math.sin(a), F + .080), (.070, .012, .140), GREY, RZ(a), .003)
    for i in range(12): a = (i + .5) * tau / 12; bolt(.345 * math.cos(a), .345 * math.sin(a), F + .172, .010); bolt(.316 * math.cos(a), .316 * math.sin(a), F + .012, .008)
    k.now = "yoke"
    k.up([(F + .208, .300), (F + .210, .372), (F + .232, .378), (F + .250, .378), (F + .254, .366), (F + .262, .330), (F + .300, .322), (F + .304, .10)], GREY, 0, 0, N)
    for i in range(14): a = i * tau / 14; bolt(.350 * math.cos(a), .350 * math.sin(a), F + .252, .010)
    for a in (.3, 1.9, 3.4, 5.0): k.box((.372 * math.cos(a), .372 * math.sin(a), F + .212), (.040, .052, .070), GREY, RZ(a), .005)
    B = F + .300; TOPY = .088
    for s in (-1, 1):  # two legs a side, splayed, meeting under the pivot
        for foot, top in ((.262, .070), (-.262, -.085)):
            slab([[(foot - .042, s * .205, B), (foot + .042, s * .205, B), (top + .036, s * (TOPY + .030), -.060), (top - .036, s * (TOPY + .030), -.060)], [(foot - .042, s * .172, B), (foot + .042, s * .172, B), (top + .036, s * (TOPY + .002), -.060), (top - .036, s * (TOPY + .002), -.060)]], GREY, .005)
            k.box((foot, s * .19, B + .008), (.130, .085, .016), GREY, None, .003)
            for o in (-.048, .048): bolt(foot + o, s * .19 + .024, B + .016, .008); bolt(foot + o, s * .19 - .024, B + .016, .008)
        k.plate([(-.135, -.105), (.120, -.105), (.095, .010), (.045, .058), (-.045, .058), (-.095, .010)], s * (TOPY + .000), s * (TOPY + .034), GREY, .006)
        k.across([(TOPY + .030, .052), (TOPY + .046, .052), (TOPY + .052, .044), (TOPY + .056, .022)], STEEL, 0, 0, s, 24 if fine else 12)
        for a in range(6): q = a * tau / 6; k.screw(.037 * math.cos(q), .037 * math.sin(q), TOPY + .050, s, .0055, STEEL, DARK, False, True)
        for x, z in ((-.10, -.085), (.088, -.085), (-.075, .000), (.075, .000)): k.screw(x, z, TOPY + .034, s, .008, STEEL, DARK, False, True)
        k.pipe([(.200, s * .176, -.72), (-.205, s * .176, -.72)], .013, GREY, 8)
    k.pipe([(.215, -.17, -.80), (.215, .17, -.80)], .013, GREY, 8); k.pipe([(-.215, -.17, -.80), (-.215, .17, -.80)], .013, GREY, 8)
    # the tall box the belt comes out of, on the gun's left
    Y0, Y1 = .235, .420; X0, X1 = -.150, .135; ZT = -.285
    slab([[(X0, y, B) , (X1, y, B), (X1, y, ZT), (X0, y, ZT)] for y in (Y0, Y1)], GREY, .008); k.box(((X0 + X1) / 2, (Y0 + Y1) / 2, ZT - .010), (X1 - X0 + .030, Y1 - Y0 + .030, .026), GREY, None, .004); k.box(((X0 + X1) / 2, (Y0 + Y1) / 2, ZT + .006), (X1 - X0 - .020, Y1 - Y0 - .040, .012), DARK, None, 0)
    k.box(((X0 + X1) / 2, (Y0 + Y1) / 2, B + .012), (X1 - X0 + .070, Y1 - Y0 + .040, .024), GREY, None, .004); k.box(((X0 + X1) / 2, Y1 + .003, (B + ZT) / 2), (X1 - X0 - .070, .006, (ZT - B) * .84), GREY, None, .002)
    for x in (X0 + .018, X1 - .018):
        for i in range(6): k.screw(x, B + .07 + i * (ZT - B - .13) / 5, Y1, 1, .007, STEEL, DARK, False, True)
    k.box((X0 - .010, Y1 - .03, ZT - .08), (.030, .040, .060), STEEL, None, .004); k.box((X1 + .010, Y1 - .03, ZT - .08), (.030, .040, .060), STEEL, None, .004)
    k.pipe([(X0 - .02, .30, -.40), (-.14, .19, -.42)], .012, GREY, 8); k.pipe([(X1 + .02, .30, -.40), (.12, .19, -.42)], .012, GREY, 8)
    k.text("20 MM", (X0 + X1) / 2, ZT - .20, Y1 + .0065, 1, .055, INK, .0005); k.text("DEAD WAVES  No. 4", (X0 + X1) / 2, ZT - .255, Y1 + .0065, 1, .018, INK, .0005); k.text("KEEP CLEAR OF BRASS", (X0 + X1) / 2, ZT - .70, Y1 + .0065, 1, .016, INK, .0005)
    # belt: out of the box, bulging outwards, over the top and down into the gun
    P = [Vector(p) for p in ((-.005, .330, -.330), (-.005, .345, -.240), (-.010, .385, -.150), (-.040, .385, -.040), (-.085, .345, .070), (-.125, .270, .165), (-.140, .165, .205), (-.135, .070, .165), (-.130, .020, .110))]; pts = []
    Q = [2 * P[0] - P[1]] + P + [2 * P[-1] - P[-2]]
    for i in range(1, len(Q) - 2):
        for j in range(12): t = j / 12; a, b, c, d = Q[i - 1:i + 3]; pts.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t**3))
    way = [0.]; [way.append(way[-1] + (b - a).length) for a, b in zip(pts, pts[1:])]; step = .0375; n = int(way[-1] / step)
    for i in range(n):
        w = i * step; j = max(q for q in range(len(way)) if way[q] <= w); p = pts[j]; d = (pts[min(j + 1, len(pts) - 1)] - pts[max(j - 1, 0)]).normalized(); sg = 10 if fine else 6; roll = Vector((1, 0, 0)).cross(d).normalized()
        turn = RY(math.pi / 2) @ RZ(0); T = Matrix.Translation(p) @ RZ(.05 * math.sin(i * 1.7)) @ RY(math.pi / 2)
        for prof, m in (([(-.120, .0145), (-.113, .0145), (-.111, .0125), (-.107, .0125), (-.104, .0150), (.018, .0142), (.028, .0110), (.036, .0108)], SHELL), ([(.036, .0100), (.046, .0104), (.050, .0104)], BAND), ([(.050, .0104), (.076, .0092), (.104, .0062), (.120, .0030)], TIP)): o = lathe(prof, m, seg=sg); o.data.transform(T); k.put(o)
        for x in (-.080, -.020): k.box(p + Vector((x, 0, 0)) + d * step * .5, (.016, .0075, step * .80), LINK, d.to_track_quat("Z", "X").to_matrix().to_4x4(), .001); o = lathe([(-.010, .0168), (.010, .0168)], LINK, seg=sg); o.data.transform(Matrix.Translation(p + Vector((x, 0, 0))) @ RY(math.pi / 2)); k.put(o)
    # the big basket for the brass, on its frame behind
    top = [(-.340, .110, -.780), (-.340, -.110, -.780), (-.830, -.130, -.690), (-.830, .130, -.690)]; sack(top, [(-.370, .075, -1.370), (-.370, -.075, -1.370), (-.760, -.085, -1.340), (-.760, .085, -1.340)])
    for s in (-1, 1): k.pipe([(-.225, s * .150, -.98), (-.340, s * .115, -.79), (-.830, s * .135, -.685)], .011, GREY, 8); k.pipe([(-.250, s * .15, B + .02), (-.360, s * .092, -1.36), (-.770, s * .10, -1.33)], .008, GREY, 6); k.pipe([(-.50, s * .118, -.76), (-.62, s * .112, -1.06), (-.42, s * .100, -1.33)], .0045, SEAM, 6)
    # ---------------------------------------------------------------- gun
    k.now = "head"
    k.across([(-.088, .044), (.088, .044)], STEEL, 0, 0, 1, 20)
    k.plate([(-.560, A - .050), (-.140, A - .062), (.150, A - .062), (.215, A - .030), (.215, A + .040), (.170, A + .062), (-.300, A + .062), (-.560, A + .030)], -.060, .060, GREY, .008)
    k.plate([(-.700, A - .038), (-.560, A - .044), (-.560, A + .026), (-.690, A + .018)], -.045, .045, BLACK, .006); k.plate([(-.250, A + .060), (.090, A + .060), (.070, A + .092), (-.225, A + .092)], -.052, .052, BLACK, .006)
    for s in (-1, 1):
        k.plate([(-.480, A - .030), (-.300, A - .034), (-.300, A + .010), (-.330, A + .024), (-.480, A + .012)], s * .057, s * .0615, DARK, .003); k.bar([(s * .058, A - .046), (s * .072, A - .042), (s * .072, A - .026), (s * .058, A - .022)], -.230, .190, GREY, .002)
        for x in (-.53, -.27, -.20, .12, .18): k.screw(x, A + .036, .060, s, .008, STEEL, DARK, False, True)
        k.plate([(-.035, -.055), (.035, -.055), (.060, A - .040), (-.060, A - .040)], s * .040, s * .080, GREY, .004)
        # shoulder arms: a long grey tube on a strut, rubber at the end
        k.pipe([(-.180, s * .064, -.020), (-.280, s * .150, -.100), (-.560, s * .165, -.020), (-1.060, s * .170, .125)], .0175, GREY, 12); k.pipe([(-1.040, s * .170, .119), (-1.115, s * .170, .141), (-1.125, s * .170, .144)], .026, RUBBER, 12); k.pipe([(-.180, s * .066, A + .02), (-.420, s * .160, -.055)], .012, GREY, 8); k.pipe([(-.560, s * .165, -.020), (-.600, s * .050, .020)], .011, GREY, 8)
    k.curve([(-1.02, .172, .100), (-1.06, .180, -.040), (-1.00, .180, -.200), (-.900, .165, -.260), (-.800, .120, -.120), (-.700, .040, .010)], .0075, DARK, 8, 7)
    k.across([(.060, .010), (.115, .010), (.118, .017), (.160, .017), (.163, .012)], STEEL, -.10, A + .010, -1, 14)
    k.pipe([(-.625, .030, A + .02), (-.640, .030, A + .30), (-.655, .030, A + .345)], .0055, BLACK, 6); k.box((-.632, .030, A + .10), (.016, .020, .070), BLACK, None, .003); k.box((-.645, .030, A + .33), (.022, .014, .014), BLACK, None, .002); k.pipe([(-.625, .030, A + .02), (-.565, .030, A + .02)], .010, BLACK, 8)  # rear sight on its thin post
    k.along([(.200, .055), (.215, .060), (.225, .060), (.230, .052)], GREY, A)
    # narrow shield plate with its window, handle and strut, and the canvas bag under it
    sx = lambda z: .262 + (.04 - z) * .10
    for y0, y1, z0, z1 in ((-.215, -.050, -.350, .470), (.050, .215, -.350, .470), (-.050, .050, .180, .470), (-.050, .050, -.350, -.060)): slab([[(sx(z) + d, y, z) for y, z in ((y0, z0), (y1, z0), (y1, z1), (y0, z1))] for d in (0, .013)], GREY, .003)
    k.pipe([(sx(.47) + .006, -.212, .470), (sx(.53) + .006, -.150, .530), (sx(.53) + .006, .150, .530), (sx(.47) + .006, .212, .470)], .010, GREY, 8); k.box((sx(.55) + .006, 0, .555), (.012, .016, .060), BLACK, None, .003)
    for s in (-1, 1):
        k.plate([(.020, -.030), (.250, -.140), (.275, -.060), (.262, .060), (.215, .060), (.195, -.020), (.090, .020)], s * .066, s * .078, GREY, .004); k.curve([(sx(.16) - .002, s * .150, .160), (sx(.18) - .055, s * .150, .180), (sx(.27) - .055, s * .150, .270), (sx(.29) - .002, s * .150, .290)], .008, GREY, 8)
        for z in (-.30, -.10, .10, .30, .43): k.along([(sx(z) + .012, .010), (sx(z) + .019, .010), (sx(z) + .022, .006)], STEEL, z, s * .195, 6)
    b0 = sx(-.33); sack([(b0 + .020, .155, -.345), (b0 + .020, -.155, -.345), (b0 + .150, -.155, -.330), (b0 + .150, .155, -.330)], [(b0 + .060, .130, -.700), (b0 + .060, -.130, -.700), (b0 + .155, -.130, -.680), (b0 + .155, .130, -.680)])
    sack([(-.080, .062, -.075), (-.080, -.062, -.075), (-.330, -.062, -.050), (-.330, .062, -.050)], [(-.150, .035, -.420), (-.150, -.035, -.420), (-.235, -.030, -.440), (-.235, .030, -.440)])
    # ---------------------------------------------------------------- barrel
    k.now = "barrel"
    k.along([(.180, .040), (.300, .040), (.306, .046), (.330, .046), (.336, .038), (.500, .036), (.506, .041), (.530, .041), (.536, .034)], BLACK, A)
    for i in range(20 if fine else 8): x = .345 + i * (.0077 if fine else .019); k.along([(x, .034), (x + .001, .0415), (x + .0042, .0415), (x + .0052, .034)], BLACK, A)
    k.along([(.180, .012), (.560, .012)], BLACK, A + .052, 0, 10); k.box((.560, 0, A + .044), (.040, .034, .034), BLACK, None, .004); k.along([(.535, .040), (.545, .046), (.575, .046), (.585, .032)], BLACK, A)
    k.along([(.560, .0285), (.720, .0250), (1.000, .0215), (1.330, .0185), (1.336, .0230), (1.362, .0230), (1.368, .0190), (1.400, .0200), (1.520, .0370), (1.532, .0385), (1.536, .0360), (1.536, .0330), (1.450, .0150)], BLACK, A)
    k.along([(1.455, .0160), (1.457, .001)], DARK, A, 0, 14)
    k.finish("turret_20mm", detail, TO)
for d in (0, 1): build(d)
