"""Builds the minigun turret (user's picture, 28 Dec 2026): six barrels on a turntable and a thick black pedestal, two belts hanging behind.
Middle of the silver pivot = origin, 1.10 m above the ground; it points along +x. The markings are our own.
Parts: base (stands still), yoke (turns), head (turns and tilts), barrel (the six barrels, spin round a line .030 above the origin).
Run: Blender -b --factory-startup -P tools/make_minigun.py      Then: tools/run.sh 100 --headless --import"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); from gun_parts import *
TO = os.path.dirname(os.path.dirname(os.path.abspath(__file__))) + "/assets/models/building"
X = lambda px: (px - 405) * .001346
Z = lambda py: (262 - py) * .001346
A = .030; tau = math.tau; RX = lambda a: Matrix.Rotation(a, 4, "X"); RY = lambda a: Matrix.Rotation(a, 4, "Y"); RZ = lambda a: Matrix.Rotation(a, 4, "Z")
def build(detail):
    k = Kit(detail == 0, 3.); random.seed(5); fine = k.fine
    BLACK = mat("gun_metal", (.020, .021, .023), .38, .80); GREY = mat("grey_metal", (.085, .090, .098), .50, .70); BARREL = mat("barrel_steel", (.012, .012, .013), .24, .92); STEEL = mat("steel", (.42, .42, .42), .30, .95)
    BRASS = mat("brass", (.42, .27, .09), .34, .95); COAT = mat("dark", (.014, .014, .015), .78, .1); HOLE = mat("hole", (.004, .004, .004), .95, 0); RED = mat("red", (.55, .02, .015), .45, .05); WHITE = mat("white", (.78, .78, .74), .55, 0.); INK = mat("ink", (.02, .02, .025), .6, 0.); CABLE = mat("cable", (.16, .16, .165), .7, .1); SHELL = mat("brass_shell", (.55, .36, .10), .28, .95)
    def bolt(x, y, z, r=.0075, m=STEEL): k.put(lathe([(z, r * 1.5), (z + r * .4, r * 1.5), (z + r * .4, r), (z + r * 1.6, r), (z + r * 1.9, r * .7)], m, (x, y, 0), 6))
    # ---------------------------------------------------------------- pedestal
    k.now = "base"; C = X(425)
    k.up([(Z(522) - .004, .100), (Z(515), .110), (Z(505), .110), (Z(503), .104)], BLACK, C)
    k.up([(-.980, .080), (-.612, .080), (-.604, .083), (-.600, .083), (Z(545), .083), (Z(541), .090), (Z(524), .090)], BLACK, C)
    k._solid([[(C + sx * .118, sy * .118, z) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for z in (Z(712), Z(694))], BLACK, .010)  # square collar with four big bolts, as in the picture
    k._solid([[(C + sx * .20, sy * .20, z) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for z in (-1.10, -1.075)], BLACK, .012)
    k.up([(-1.078, .120), (-1.055, .118), (-1.040, .098), (-.970, .094), (-.955, .080)], BLACK, C)
    for sx in (-1, 1):
        for sy in (-1, 1):
            bolt(C + sx * .092, sy * .092, Z(694), .012); bolt(C + sx * .165, sy * .165, -1.075, .015); a = math.atan2(sy, sx)
            k._solid([[(C + .078 * math.cos(a) - o * math.sin(a), .078 * math.sin(a) + o * math.cos(a), -.90), (C + .080 * math.cos(a) - o * math.sin(a), .080 * math.sin(a) + o * math.cos(a), -1.076), (C + .200 * math.cos(a) - o * math.sin(a), .200 * math.sin(a) + o * math.cos(a), -1.076)] for o in (-.006, .006)], BLACK, .001)
    for s in (-1, 1):  # access plates on both sides, the box in front
        k.plate([(X(367), Z(660)), (X(410), Z(660)), (X(410), Z(590)), (X(367), Z(590))], s * .066, s * .088, BLACK, .004)
        for x, z in ((371, 596), (406, 596), (371, 654), (406, 654)): k.screw(X(x), Z(z), .088, s, .0045, STEEL, HOLE)
        k.text("M-7", X(386), Z(610), .0885, s, .012, WHITE, .0004)
    k.box((X(494), .0, Z(597)), (.040, .110, .118), BLACK, None, .004); k.box((X(511), 0, Z(597)), (.006, .096, .104), GREY, None, .002)
    for y in (-.040, .040):
        for z in (560, 634): k.along([(X(513), .005), (X(516), .005), (X(517), .003)], STEEL, Z(z), y, 6)
    for i in range(16 if fine else 0): a = i * tau / 16; k.box((C + .0915 * math.cos(a), .0915 * math.sin(a), Z(532)), (.005, .013, .017), COAT, RZ(a), .001)
    # ---------------------------------------------------------------- turntable, fork, belts
    k.now = "yoke"
    k.up([(Z(502), .100), (Z(500), .108), (Z(487), .112), (Z(484), .112), (Z(479), .104), (Z(478), .040)], BLACK, C)
    for i in range(12): a = (i + .5) * tau / 12; bolt(C + .092 * math.cos(a), .092 * math.sin(a), Z(480), .0065 if i % 3 else .009)
    for i in range(4): a = i * tau / 4 + .4; k.box((C + .113 * math.cos(a), .113 * math.sin(a), Z(492)), (.014, .030, .020), BLACK, RZ(a), .002)
    for s in (-1, 1):
        k.plate([(X(383), Z(482)), (X(443), Z(482)), (X(455), Z(470)), (X(441), Z(430)), (X(437), Z(300)), (X(439), Z(262)), (X(428), Z(236)), (X(405), Z(228)), (X(382), Z(236)), (X(371), Z(262)), (X(383), Z(300))], s * .112, s * .134, GREY, .005)
        k.plate([(X(393), Z(455)), (X(428), Z(455)), (X(428), Z(322)), (X(393), Z(322))], s * .1335, s * .1352, BLACK, .003)
        for x, z in ((391, 312), (430, 312), (393, 468), (433, 468)): k.screw(X(x), Z(z), .134, s, .006, STEEL, HOLE, False, True)
        k.across([(.132, .038), (.139, .038), (.141, .031), (.141, .029), (.148, .028), (.150, .024), (.150, .006), (.147, .005)], STEEL, 0, 0, s, 30 if fine else 14); k.across([(.146, .0055), (.1475, .005)], HOLE, 0, 0, s, 8)
        q = [math.radians(d) for d in range(12, 170, 12)]; k.plate([(.050 * math.cos(a), .050 * math.sin(a)) for a in q] + [(.028 * math.cos(a), .028 * math.sin(a)) for a in q[::-1]], s * .134, s * .1385, BRASS, .0008)  # the brass quarter with its holes
        for d in (35, 62, 90, 118, 146): a = math.radians(d); k.across([(.138, .0042), (.1392, .0040)], HOLE, .039 * math.cos(a), .039 * math.sin(a), s, 8)
        k.box((X(412), s * .100, Z(474)), (.080, .050, .014), GREY, None, .003)
    k.plate([(X(385), Z(484)), (X(440), Z(484)), (X(440), Z(462)), (X(385), Z(462))], -.115, .115, GREY, .004)
    n = 34 if fine else 17; path = []  # two belts hang from the feeder, sag towards the pedestal and lie on the ground
    for i in range(n + 1):
        t = i / n; path.append(Vector((X(320) - .030 * math.sin(t * math.pi) - .015 * t, 0, Z(402) - t * (.880 + Z(402) - Z(402)))))
    for y in (-.031, .031):
        for i in range(n):
            p, d = path[i], (path[i + 1] - path[i]); turn = d.to_track_quat("X", "Y").to_matrix().to_4x4(); w = d.length
            k.box(p + d * .5 + Vector((0, y, 0)), (w * .62, .052, .022), COAT, turn, .003); k.box(p + d * .5 + Vector((0, y, 0)), (w * .98, .020, .015), BLACK, turn, .002)
            for e in (-1, 1): k.box(p + d * .5 + Vector((0, y + e * .0265, 0)), (w * .50, .008, .029), COAT, turn, .002)
            if fine or i % 2 == 0: o = lathe([(-.027, .0052), (.012, .0052), (.017, .0035), (.018, .0030)], SHELL, seg=8 if fine else 5); o.data.transform(Matrix.Translation(p + d * .5 + Vector((-.013, y, 0))) @ turn @ RX(math.pi / 2)); k.put(o); o = lathe([(-.027, .0052), (.012, .0052), (.017, .0035)], SHELL, seg=8 if fine else 5); o.data.transform(Matrix.Translation(p + d * .5 + Vector((.013, y, 0))) @ turn @ RX(math.pi / 2)); k.put(o)
        for i in range(5): a = i * .55; k.box((X(320) - .03 - .035 * i, y * (1 + .1 * i), -1.070 + .012 * (i % 2)), (.034, .052, .024), COAT, RY(.25 * (-1)**i) @ RZ(.1 * i), .003)
    # ---------------------------------------------------------------- the gun itself
    k.now = "head"
    k.along([(X(372), .070), (X(374), .078), (X(392), .080), (X(394), .074), (X(400), .074), (X(402), .082), (X(436), .084), (X(440), .080), (X(444), .080), (X(446), .086), (X(460), .086), (X(464), .078), (X(466), .050)], BLACK, A)
    for i in range(18 if fine else 9): a = i * tau / (18 if fine else 9); k.box((X(419), .083 * math.sin(a), A + .083 * math.cos(a)), (.040, .010, .007), GREY, RX(-a), .0015)
    for i in range(8): a = (i + .5) * tau / 8; k.along([(X(460), .0062), (X(464), .0062), (X(466), .004)], STEEL, A + .072 * math.cos(a), .072 * math.sin(a), 6)
    k.plate([(X(376), Z(180)), (X(436), Z(188)), (X(446), Z(205)), (X(446), Z(222)), (X(374), Z(222))], -.052, .052, BLACK, .005)
    for i in range(5): k.box((X(392 + i * 11), 0, Z(181 + i * 2)), (.006, .088, .008), GREY, None, .001)
    k.plate([(X(262), Z(212)), (X(270), Z(203)), (X(352), Z(200)), (X(366), Z(206)), (X(372), Z(222)), (X(372), Z(284)), (X(360), Z(294)), (X(272), Z(294)), (X(262), Z(284))], -.066, .066, GREY, .010)  # the grey cast body
    for s in (-1, 1):
        for i in range(5): k.box((X(276 + i * 19), s * .068, Z(247)), (.007, .010, .092), GREY, None, .0025)
        for x, z in ((267, 216), (267, 280), (366, 216), (366, 280), (316, 208), (316, 290)): k.screw(X(x), Z(z), .068, s, .006, STEEL, HOLE, False, True)
        k.across([(.066, .030), (.074, .030), (.078, .025), (.080, .012)], GREY, X(318), Z(247), s, 18); k.across([(.080, .009), (.083, .008)], STEEL, X(318), Z(247), s, 6)
        k.bar([(s * .062, Z(306)), (s * .078, Z(306)), (s * .078, Z(294)), (s * .062, Z(294))], X(240), X(440), BLACK, .002)
    k.along([(X(243), .040), (X(246), .0455), (X(268), .0455), (X(270), .042), (X(380), .042), (X(382), .0455), (X(402), .0455), (X(406), .038)], BLACK, Z(168)); k.along([(X(406), .020), (X(414), .020), (X(416), .012)], STEEL, Z(168), 0, 12)  # drive motor
    for i in range(12 if fine else 0): a = i * tau / 12; k.box((X(325), .0425 * math.sin(a), Z(168) + .0425 * math.cos(a)), (.130, .0025, .0025), GREY, RX(-a), .0005)
    for a in (.7, 2.4, 3.9, 5.6): k.along([(X(238), .004), (X(243), .004)], STEEL, Z(168) + .034 * math.cos(a), .034 * math.sin(a), 6)
    k.box((X(300), 0, Z(192)), (.110, .070, .020), BLACK, None, .003); k.box((X(316), 0, Z(119)), (.064, .060, .056), BLACK, None, .004); k.box((X(337), 0, Z(112)), (.012, .050, .042), GREY, None, .002); k.text("28 V", X(314), Z(122), .0305, 1, .014, WHITE, .0004); k.text("28 V", X(314), Z(122), .0305, -1, .014, WHITE, .0004)
    k.along([(X(262), .017), (X(266), .021), (X(272), .021), (X(274), .018), (X(280), .018), (X(282), .021), (X(290), .021), (X(292), .015)], BRASS, Z(122))  # brass elbow
    k.curve([(X(264), 0, Z(122)), (X(240), 0, Z(123)), (X(232), 0, Z(132)), (X(231), 0, Z(150))], .0165, BRASS, 14, 4); k.up([(Z(156), .012), (Z(152), .019), (Z(146), .019), (Z(144), .016)], BRASS, X(231))
    k.curve([(X(231), 0, Z(150)), (X(222), .010, Z(190)), (X(216), .040, Z(225)), (X(228), .050, Z(262))], .0085, COAT, 8)
    # rear: frame, controls, grips
    k.plate([(X(20), Z(190)), (X(24), Z(178)), (X(200), Z(178)), (X(236), Z(196)), (X(236), Z(206)), (X(196), Z(190))], -.070, .070, COAT, .004); k.plate([(X(188), Z(195)), (X(214), Z(192)), (X(236), Z(206)), (X(240), Z(330)), (X(228), Z(345)), (X(198), Z(330))], -.058, .058, BLACK, .005)
    k.plate([(X(85), Z(190)), (X(178), Z(190)), (X(182), Z(276)), (X(92), Z(272))], -.048, .048, BLACK, .006); k.plate([(X(108), Z(200)), (X(150), Z(200)), (X(150), Z(262)), (X(108), Z(262))], .046, .053, GREY, .003); k.plate([(X(108), Z(200)), (X(150), Z(200)), (X(150), Z(262)), (X(108), Z(262))], -.053, -.046, GREY, .003)
    for x in (86, 122, 158): bolt(X(x), .030, Z(178), .006); bolt(X(x), -.030, Z(178), .006)
    for s in (-1, 1):
        k.curve([(X(22), s * .070, Z(182)), (X(16), s * .070, Z(230)), (X(20), s * .070, Z(290)), (X(24), s * .070, Z(318))], .0165, COAT, 14, 5); k.plate([(X(10), Z(326)), (X(48), Z(324)), (X(50), Z(312)), (X(12), Z(312))], s * .070 - .019, s * .070 + .019, COAT, .004)
        k.pipe([(X(46), s * .070, Z(318)), (X(100), s * .046, Z(300)), (X(110), s * .040, Z(272))], .008, COAT, 8)
        for i in range(9 if fine else 0): k.box((X(17), s * .070, Z(200 + i * 12)), (.036, .036, .0035), COAT, RY(.05), .001)
        k.plate([(X(48), Z(216)), (X(64), Z(222)), (X(68), Z(250)), (X(56), Z(256)), (X(50), Z(240))], s * .070 - .009, s * .070 + .009, RED, .003)
    k.box((X(70), 0, Z(235)), (.050, .120, .020), BLACK, None, .003); k.across([(.048, .010), (.056, .010), (.058, .007)], RED, X(166), Z(216), 1, 14); k.across([(.048, .010), (.056, .010), (.058, .007)], RED, X(166), Z(216), -1, 14)
    for px, y in ((116, .022),): k.up([(Z(335), .012), (Z(332), .018), (Z(318), .019), (Z(316), .016), (Z(306), .016), (Z(304), .021), (Z(290), .021), (Z(288), .017), (Z(274), .017)], BRASS, X(px), y)
    k.curve([(X(116), .022, Z(333)), (X(122), .026, Z(362)), (X(150), .034, Z(380)), (X(182), .040, Z(364)), (X(196), .044, Z(326))], .0085, CABLE, 10, 6); k.curve([(X(196), .062, Z(300)), (X(192), .066, Z(340)), (X(212), .066, Z(372)), (X(230), .062, Z(352))], .0045, CABLE, 8, 6)
    k.across([(.020, .021), (.072, .022), (.076, .018)], STEEL, X(218), Z(273), 1, 18); k.up([(Z(354), .010), (Z(350), .014), (Z(334), .015), (Z(332), .012), (Z(318), .012), (Z(316), .016), (Z(300), .016)], BRASS, X(226), .056)
    for i in range(4): k.pipe([(X(160 + i * 5), .046, Z(232 + i * 3)), (X(178 + i * 3), .058, Z(250 + i * 4)), (X(200), .056, Z(262 + i * 3))], .003, COAT, 6)
    # feeder box with our own plate
    k.plate([(X(262), Z(333)), (X(462), Z(322)), (X(462), Z(402)), (X(262), Z(402))], -.075, .075, BLACK, .005); k.box((X(320), 0, Z(312)), (.140, .110, .040), BLACK, None, .004); k.box((X(320), 0, Z(405)), (.105, .128, .016), GREY, None, .003)
    for s in (-1, 1):
        k.plate([(X(272), Z(394)), (X(371), Z(394)), (X(371), Z(340)), (X(272), Z(340))], s * .0745, s * .0770, WHITE, .001); k.text("DEAD WAVES", X(321), Z(356), .0772, s, .0165, INK, .0004); k.text("GRAVE GRINDER  M-7", X(321), Z(370), .0772, s, .0095, INK, .0004); k.text("7.62 mm   3000 / min", X(321), Z(382), .0772, s, .0095, RED, .0004)
        for x, z in ((380, 340), (452, 336), (380, 394), (452, 394)): k.screw(X(x), Z(z), .075, s, .005, STEEL, HOLE)
    # ---------------------------------------------------------------- what spins
    k.now = "barrel"; e = X(1060)
    for i in range(6):
        a = (i + .5) * tau / 6; y, z = .0400 * math.sin(a), A + .0400 * math.cos(a); k.along([(X(440), .0135), (X(500), .0135), (X(504), .0118), (X(960), .0108), (X(1050), .0104), (X(1050), .0052), (X(1030), .0050)], BARREL, z, y, 16 if fine else 8); k.along([(X(1030), .0051), (X(1032), .001)], HOLE, z, y, 8)
        for x in (722, 752): k.along([(X(x) - .004, .0112), (X(x) - .003, .0150), (X(x) + .003, .0150), (X(x) + .004, .0112)], GREY, z, y, 10)
    k.along([(X(440), .018), (X(985), .017)], BLACK, A, 0, 12); k.along([(X(463), .060), (X(466), .070), (X(478), .070), (X(481), .058)], BLACK, A)
    k.along([(X(720), .056), (X(722), .0615), (X(750), .0615), (X(753), .056)], GREY, A)
    for a in (0., math.pi): k.box((X(737), .064 * math.sin(a), A + .064 * math.cos(a)), (.024, .022, .012), GREY, RX(-a), .002); k.along([(X(737) - .017, .004), (X(737) + .017, .004)], STEEL, A + .067 * math.cos(a), .067 * math.sin(a), 6)
    for x in (862, 920): k.along([(X(x) - .004, .0575), (X(x) - .0032, .0595), (X(x) + .0032, .0595), (X(x) + .004, .0575)], BLACK, A)
    S = 36 if fine else 18; bm = bmesh.new(); prof = [(X(958), .0560), (X(962), .0600), (X(1054), .0600), (X(1060), .0585), (X(1060), .0530), (X(964), .0530)]  # the slotted can
    rings = [[bm.verts.new((x, r * math.sin(i * tau / S), A + r * math.cos(i * tau / S))) for i in range(S)] for x, r in prof]
    for a_, b_ in zip(rings, rings[1:] + rings[:1]): [bm.faces.new((a_[i], b_[i], b_[(i + 1) % S], a_[(i + 1) % S])) for i in range(S)]
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); k.put(make(bm, GREY))
    for i in range(6): a = i * tau / 6; k.box((X(1018), .0598 * math.sin(a), A + .0598 * math.cos(a)), (.066, .0075, .0016), HOLE, RX(-a), 0)
    k.finish("turret_minigun", detail, TO)
for d in (0, 1): build(d)
