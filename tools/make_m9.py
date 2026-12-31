"""Builds the Beretta M9, the gun the player starts with, traced from the user's photo (29 Dec 2026): every outline below is in that photo's pixels.
Our own emblem and markings. Parts: bolt = the slide, mag = the magazine, body = the rest.
Run: Blender -b --factory-startup -P tools/make_m9.py      Then: tools/run.sh 100 --headless --import, and refit the hands (fit_grips.py -- m9)"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); from gun_parts import *
S = .000207                                                                    # metres in a pixel: 217 mm from muzzle to tang
def X(px): return (612 - px) * S
def Z(py, px=520): return (65 - (py - (px - 14) * .0165)) * S                  # the gun lies a degree crooked in the photo
def P(*pts): return [(X(a), Z(b, a)) for a, b in pts]
def soft(pts, hard=(), times=2):                                                # corners cut twice: a smooth bow; the listed corners stay
    keep = set(hard)
    for _ in range(times):
        out = []
        for i, b in enumerate(pts):
            if b in keep: out.append(b); continue
            a, c = pts[i - 1], pts[(i + 1) % len(pts)]; out += [(b[0] + (a[0] - b[0]) * .25, b[1] + (a[1] - b[1]) * .25), (b[0] + (c[0] - b[0]) * .25, b[1] + (c[1] - b[1]) * .25)]
        pts = out
    return pts
def along(pts, y):                                                             # x of a line of photo points at height y
    for (a, b), (c, d) in zip(pts, pts[1:]):
        if b <= y <= d: return a + (c - a) * (y - b) / (d - b), (c - a) / (d - b)
def inside(x, z, poly):
    c = False
    for (a, b), (d, e) in zip(poly, poly[1:] + poly[:1]):
        if (b > z) != (e > z) and x < (d - a) * (z - b) / (e - b) + a: c = not c
    return c
def off(x, z, poly):                                                           # how far from the outline
    q = Vector((x, z)); best = 9.
    for a, b in zip(poly, poly[1:] + poly[:1]):
        a, b = Vector(a), Vector(b); t = max(0, min(1, (q - a).dot(b - a) / max((b - a).length_squared, 1e-12))); best = min(best, (q - a - (b - a) * t).length)
    return best


def build(detail):
    k = Kit(detail == 0); random.seed(4); fine = k.fine
    BLUED = mat("slide", (.082, .085, .092), .42, .78); FRAME = mat("frame", (.066, .069, .074), .50, .62); BLACK = mat("shade", (.018, .018, .021), .42, .75); BARREL = mat("barrel", (.040, .041, .045), .24, .95); STEEL = mat("steel", (.42, .41, .39), .28, .95)
    GRIP = mat("grip", (.017, .016, .016), .58, 0); SMOOTH = mat("gripsmooth", (.034, .034, .036), .46, 0); MEDAL = mat("medal", (.080, .088, .086), .42, .3); DARK = mat("dark", (.004, .004, .004), .9, 0); WHITE = mat("mark", (.55, .54, .50), .6, 0); RED = mat("reddot", (.75, .07, .012), .35, 0)
    both = (-1, 1)
    # ================================================================ the slide
    k.now = "bolt"
    # the block at the muzzle: round about the barrel, with the spring's housing below
    k.bar(mirror([(.0052, Z(197, 90)), (.0088, Z(190, 90)), (.0092, Z(143, 90)), (.0092, Z(130, 90))]), X(130), X(53), BLUED, .0012)
    k.bar(mirror([(.0098, Z(135, 90)), (.0119, Z(118, 90)), (.0126, Z(92, 90)), (.0119, Z(64, 90)), (.0092, Z(44, 90)), (.0048, Z(32, 90))]), X(118), X(52), BLUED, .0010)
    k.bar(mirror([(.0092, Z(138, 130)), (.0106, Z(120, 130)), (.0108, Z(90, 130)), (.0098, Z(66, 130)), (.0076, Z(48, 130)), (.0074, Z(40, 130))]), X(146), X(114), BLACK, .0006)
    # the two long walls beside the open barrel; their flats stand proud and start with a sharp edge
    for s in both:
        k.bar([(s * .0092, Z(138, 380)), (s * .0132, Z(138, 380)), (s * .0132, Z(76, 380)), (s * .0116, Z(66, 380)), (s * .0098, Z(60, 380)), (s * .0086, Z(76, 380))], X(612), X(134), BLACK, .0004)
        k.plate(P((143, 79), (612, 85), (612, 147), (141, 137)), s * .0128, s * .0141, BLUED, .0003)
        k.plate(P((146, 52), (480, 58), (502, 70), (506, 76), (612, 78), (612, 70), (520, 62), (480, 54), (146, 48)), s * .0070, s * .0098, BLUED, .0003)   # the bright lip above
        k.plate(P((130, 139), (985, 152), (985, 156), (130, 143)), s * .0090, s * .0126, BLACK, 0)                                                         # the dark line to the frame
    # behind: closed, higher, sloping away to the hammer
    half = [(.0098, 149), (.0138, 148), (.0138, 86), (.0126, 66), (.0088, 38), (.0072, 32)]
    k.bar(mirror([(y, Z(p, 750)) for y, p in half]), X(908), X(611), BLACK, .0007)
    top = [(906, 34), (925, 46), (940, 60), (955, 76), (968, 95), (980, 122), (990, 151)]; rings = []
    for px, py in top:
        lim = Z(py, px); r = []
        for i, (y, p) in enumerate(half): r.append((y * (1 - .10 * max(0, (px - 940) / 50)), min(Z(p, 750), lim - (5 - i) * .00012)))
        rings.append([(X(px), y, z) for y, z in mirror(r)])
    k._solid(rings, BLACK, 0)
    tail = P((611, 85), (905, 89), (945, 90), (956, 104), (966, 126), (975, 150), (611, 147))
    for s in both:
        k.plate(tail, s * .0128, s * .0141, BLUED, .0003)
        for i in range(17 if fine else 0):                                     # slanting grooves to pull it by
            a = 622 + i * 11.6; k.plate(P((a, 84.5), (a + 6.2, 84.5), (a + 22, 148.5), (a + 15.8, 148.5)), s * .0138, s * .0148, BLUED, .0002)
        for i in range(16 if fine else 0): a = 628.6 + i * 11.6; k.plate(P((a, 85), (a + 4.6, 85), (a + 20.4, 148), (a + 15.8, 148)), s * .0140, s * .01415, DARK, 0)
        # the safety: a plate let into the wall with its red dot, the drum, the thumb piece
        k.plate(P((818, 96), (870, 98), (912, 98), (900, 118), (884, 141), (874, 144), (862, 141), (843, 130), (828, 115)), s * .0139, s * .0147, BLUED, .0003); k.curve([(x, s * .0146, z) for x, z in P((818, 96), (828, 115), (843, 130), (862, 141), (874, 144), (884, 141), (900, 118), (913, 97))], .00028, DARK, 4, 3)
        k.across([(.0146, .00175), (.0151, .0016), (.0152, .0010)], RED, X(870), Z(129, 870), s, 16); k.across([(.0146, .0021), (.01475, .0020)], DARK, X(870), Z(129, 870), s, 16)
        k.across([(.0130, .0066), (.0160, .0066), (.0166, .0060)], BLACK, X(889), Z(78, 889), s, 28); k.across([(.0165, .0046), (.0168, .0045)], BLUED, X(889), Z(79, 889), s, 24)
        k.plate(P((820, 74), (846, 70), (880, 58), (905, 56), (921, 66), (916, 88), (896, 100), (868, 97), (822, 96)), s * .0150, s * .0188, BLACK, .0009); k.box((X(842), s * .0189, Z(82, 842)), (.0062, .0006, .0007), STEEL, None, 0)
        for i in range(6 if fine else 0): k.box((X(826 + i * 5), s * .0189, Z(88, 830)), (.0005, .0006, .0026), BLUED, None, 0)
    k.across([(-.0142, .0010), (.0142, .0010)], STEEL, X(819), Z(45, 819), 1, 12)
    k.plate(P((600, 33), (600, 26), (905, 30), (905, 36)), -.0040, .0040, BLACK, .0004)                                                                    # the flat along the top
    for i in range(18 if fine else 0): k.box((X(625 + i * 11), 0, Z(27, 625 + i * 11)), (.0009, .0060, .0004), BLACK, None, 0)
    # sights: a rounded blade in front, a notch behind
    F = P((56, 34), (57, 21), (66, 13), (83, 6), (100, 2.6), (106, 20), (118, 23), (122, 36)); k.plate([F[0], F[1], F[6], F[7]], -.0046, .0046, BLACK, .0006); k.plate(F[:6], -.0016, .0016, BLUED, .0003)
    o = lathe([(0, .00095), (.0003, .0008)], WHITE, seg=12); o.data.transform(Matrix.Translation((X(103.5), 0, Z(11, 103))) @ Matrix.Rotation(-math.pi / 2 - .25, 4, "Y")); k.put(o)
    for s in both:
        k.plate(P((848, 42), (858, 15), (877, 15), (887, 42)), s * .0017, s * .0098, BLUED, .0005)
        o = lathe([(0, .0010), (.0003, .0008)], WHITE, seg=12); o.data.transform(Matrix.Translation((X(880.5), s * .0048, Z(23.5, 880))) @ Matrix.Rotation(-math.pi / 2 + .28, 4, "Y")); k.put(o)
    k.plate(P((848, 42), (855, 28), (880, 28), (887, 42)), -.0060, .0060, BLACK, .0004)
    k.plate(P((560, 84), (594, 72), (720, 74), (728, 84), (724, 92), (565, 92)), -.0150, -.0138, STEEL, .0004)                                              # extractor, right side only
    k.text("U.S. 9mm  M9-65490", X(366), Z(112, 366), .01410, 1, .0045, DARK, .00012); k.text("D W", X(523), Z(114, 523), .01410, 1, .0030, DARK, .00012)
    k.pipe([(X(523) + math.cos(a) * .0035, .0141, Z(114, 523) + math.sin(a) * .0027) for a in [i * math.tau / 24 for i in range(25)]], .00016, DARK, 4) if fine else None
    k.text("9mm PARABELLUM", X(380), Z(112, 380), .01410, -1, .0038, DARK, .00012)
    # ================================================================ barrel, frame, trigger, hammer
    k.now = "body"
    k.along([(-.012, .0066), (X(560), .0070), (X(130), .0069), (X(20), .0069), (X(14.5), .0063), (X(14), .0050), (X(20), .0046), (X(60), .0045)], BARREL); k.along([(X(48), .0046), (X(46), .0001)], DARK, seg=12); k.box((X(560), 0, Z(66, 560)), (.034, .0150, .0118), BARREL, None, .0012)
    k.plate(P((134, 136), (985, 146), (985, 170), (134, 165)), -.0089, .0089, DARK, 0)                                       # no light between slide and frame
    # the upper frame: a flat side above, a rounded belly below
    flat = P((130, 144), (992, 158), (985, 175), (735, 200), (700, 240), (560, 229), (432, 228), (400, 205), (370, 188), (340, 182), (130, 180)); k.plate(flat, -.0125, .0125, FRAME, .0006)
    belly = P((132, 170), (133, 211), (350, 216), (390, 222), (420, 238), (442, 262), (500, 246), (700, 250), (740, 190), (560, 190), (400, 180)); k.plate(belly, -.0092, .0092, BLACK, .0024)
    # the guard: one bow from the front lug round to the grip, ribbed in front
    bow = P(*soft([(424, 240), (442, 258), (456, 280), (463, 300), (464, 358), (490, 368), (525, 379), (565, 387), (610, 391), (650, 388), (690, 378), (712, 376), (722, 352), (704, 362), (680, 373), (650, 379), (610, 382), (570, 380), (530, 370), (502, 355), (484, 332), (475, 304), (480, 278), (498, 255), (524, 243), (560, 236)], [(424, 240), (560, 236), (464, 358), (463, 300)])); k.plate(bow, -.0052, .0052, FRAME, .0010)
    for i in range(12 if fine else 0): k.box((X(462.6), 0, Z(302 + i * 4.8, 463)), (.0009, .0098, .0005), BLACK, None, 0)
    # the grip's own metal: front strap, back strap and the long tang over the hand
    strap = P(*soft([(700, 236), (735, 185), (760, 160), (992, 158), (1000, 175), (1004, 205), (1000, 232), (985, 251), (969, 274), (963, 300), (968, 327), (985, 370), (1000, 405), (1025, 478), (1045, 533), (1057, 570), (1060, 600), (1057, 630), (1052, 655), (784, 655), (784, 590), (778, 548), (760, 472), (745, 427), (725, 394), (705, 378), (716, 340), (722, 312), (715, 285)], [(760, 160), (992, 158), (1052, 655), (784, 655), (700, 236)])); k.plate(strap, -.0110, .0110, FRAME, .0060)
    tang = [(992, 162, 212, .0104), (1008, 184, 235, .0098), (1022, 193, 231, .0088), (1036, 198, 228, .0078), (1050, 200, 225, .0068), (1058, 204, 220, .0054), (1062, 209, 215, .0030)]      # narrows and rounds off over the hand
    k._solid([[(X(x), y * w, z) for y, z in ((-.55, Z(a, x)), (.55, Z(a, x)), (1, Z(a * .72 + b * .28, x)), (1, Z(a * .3 + b * .7, x)), (.6, Z(b, x)), (-.6, Z(b, x)), (-1, Z(a * .3 + b * .7, x)), (-1, Z(a * .72 + b * .28, x)))] for x, a, b, w in tang], FRAME, 0)
    for i in range(22 if fine else 0):                                         # ribs down both straps
        t = i / 21; y = 455 + t * 165; x, lean = along([(745, 427), (760, 472), (778, 548), (784, 590), (784, 655)], y); k.box((X(x + 1.2), 0, Z(y, x)), (.0011, .0120, .0012), BLACK, Matrix.Rotation(-math.atan(lean), 4, "Y"), 0)
        y = 400 + t * 195; x, lean = along([(985, 370), (1000, 405), (1025, 478), (1045, 533), (1057, 570), (1060, 600)], y); k.box((X(x - 1.2), 0, Z(y, x)), (.0011, .0120, .0012), BLACK, Matrix.Rotation(-math.atan(lean), 4, "Y"), 0)
    for s in both:
        # the hollow behind the panel, and the raised plate in it
        k.plate(P((792, 158), (978, 160), (986, 208), (930, 262), (905, 246), (858, 196), (792, 192)), s * .0108, s * .0127, BLACK, .0003); k.plate(P((856, 160), (963, 161), (970, 197), (926, 240), (914, 238), (880, 190)), s * .0120, s * .0133, FRAME, .0004)
    # left side: takedown lever and its button, slide catch, trigger pin
    k.plate(P((535, 149), (596, 150), (596, 230), (578, 230), (577, 171), (535, 170)), .0120, .0127, DARK, 0); k.box((X(557), .0128, Z(165, 557)), (.0064, .0004, .0006), STEEL, None, 0)
    k.plate(P((476, 192), (476, 165), (482, 154), (492, 150), (535, 150), (535, 172), (528, 190), (515, 203), (500, 209), (490, 200)), .0122, .0142, FRAME, .0006); k.across([(.0120, .0029), (.01275, .0028)], DARK, X(484), Z(210, 484), 1, 18); k.across([(.0120, .0021), (.0142, .0020), (.0149, .0010)], STEEL, X(484), Z(210, 484), 1, 18)
    k.plate(P((602, 180), (603, 166), (609, 156), (621, 153), (692, 151), (700, 146), (780, 145), (790, 152), (793, 178), (735, 180), (716, 186), (710, 197), (622, 198), (609, 192)), .0122, .0146, FRAME, .0008); k.plate(P((622, 178), (704, 176), (708, 195), (624, 196), (611, 188)), .0140, .01475, BLACK, .0002)
    k.plate(P((733, 152), (791, 152), (791, 171), (733, 172)), .0140, .0180, BLACK, .0008); k.box((X(766), .0181, Z(163, 766)), (.0054, .0006, .0008), STEEL, None, 0)
    for i in range(7 if fine else 0): k.box((X(739 + i * 7.6), .0181, Z(157, 766)), (.0006, .0006, .0012), BLUED, None, 0)
    k.across([(.0118, .0031), (.0129, .0030)], DARK, X(617), Z(216, 617), 1, 20); k.across([(.0118, .0024), (.0136, .0023), (.0140, .0018)], STEEL, X(617), Z(216, 617), 1, 20); k.box((X(617), .0140, Z(212, 617)), (.0006, .0004, .0022), DARK, None, 0)
    k.across([(.0118, .0036), (.0136, .0034)], STEEL, X(484), Z(205, 484), -1, 18); k.across([(.0118, .0024), (.0134, .0022)], STEEL, X(617), Z(216, 617), -1, 16)
    k.text("1 1 2 5 7 1 3", X(300), Z(162, 300), .01250, 1, .0036, DARK, .00012); k.text("DEAD WAVES  U.S.A.", X(330), Z(163, 330), .01250, -1, .0030, DARK, .00012)
    # trigger, hammer, guide rod
    k.plate(P((600, 230), (610, 262), (611, 290), (605, 314), (590, 336), (572, 347), (556, 353), (558, 360), (575, 358), (596, 348), (613, 332), (621, 303), (634, 293), (636, 262), (650, 247), (653, 230)), -.0040, .0040, BLUED, .0008)
    k.plate(P((905, 60), (925, 44), (948, 50), (964, 48), (976, 43), (988, 47), (995, 60), (990, 84), (981, 108), (970, 120), (930, 110)), -.0036, .0036, BLUED, .0007); k.across([(-.0038, .0023), (.0038, .0023)], DARK, X(975), Z(62, 975)); k.across([(-.0037, .0030), (.0037, .0030)], STEEL, X(975), Z(62, 975))
    for i in range(6 if fine else 0): k.box((X(964 + i * 4.4), 0, Z(45.5 + abs(i - 2.5) * .9, 975)), (.0004, .0070, .0006), BLUED, None, 0)
    # ================================================================ the grip panels
    scoop = [(785, 372), (796, 362), (800, 350), (796, 336), (786, 326), (774, 317)]
    panel = P((746, 191), (856, 193), (926, 266), (929, 304), (938, 330), (984, 440), (1013, 520), (1031, 588), (1032, 618), (1028, 648), (850, 650), (822, 520), (797, 415), *scoop, (752, 222))
    check = P((757, 224), (866, 225), (920, 279), (922, 306), (931, 332), (977, 442), (1006, 522), (1024, 590), (1025, 617), (856, 618), (828, 505), (806, 415), *[(a + 7, b) for a, b in scoop], (766, 260))
    round_ = [(829, 225, .0052), (917, 573, .0052), (875, 383, .0116)]
    for s in both:
        k.plate(panel, s * .0104, s * .0156, SMOOTH, .0016); k.plate(check, s * .0150, s * .0161, GRIP, .0002)
        k.plate(P((854, 648), (858, 640), (890, 634), (945, 632), (1000, 636), (1024, 645), (1026, 650)), s * .0140, s * .0159, DARK, 0)                    # the shadowed arch at the foot
        k.curve([(x, s * .0128, z) for x, z in P((742, 192), (748, 228), (768, 322))], .0010, DARK, 5, 3)
        if fine:                                                               # chequering: pointed diamonds as fine as in the photo
            n = 0; a0, a1 = X(1026), X(755)
            for i in range(66):
                z = Z(228, 760) - i * .00128
                for j in range(40):
                    x = a1 - j * .00150 - (i % 2) * .00075
                    if x < a0 or not inside(x, z, check) or off(x, z, check) < .0011 or any(math.hypot(x - X(a), z - Z(b, a)) < r for a, b, r in round_): continue
                    bm = bmesh.new(); c = Vector((x, s * .01608, z)); tip = bm.verts.new(c + Vector((0, s * .0006, 0))); q = [bm.verts.new(c + Vector(d)) for d in ((.00068, 0, 0), (0, 0, .00116), (-.00068, 0, 0), (0, 0, -.00116))]; [bm.faces.new((tip, q[a], q[(a + 1) % 4])) for a in range(4)]; k.put(make(bm, GRIP, False)); n += 1
        # the round badge: our three nails
        cx, cz = X(875), Z(383, 875); k.across([(.0158, .0106), (.0171, .0105), (.0172, .0100), (.0168, .0097)], SMOOTH, cx, cz, s, 40); k.across([(.0164, .0098), (.01705, .0097)], MEDAL, cx, cz, s, 40)
        k.pipe([(cx + math.cos(a) * .0091, s * .0171, cz + math.sin(a) * .0091) for a in [i * math.tau / 36 for i in range(37)]], .00018, BLACK, 4) if fine else None
        for dx, dz in ((-.0038, -.0002), (0, .0010), (.0038, -.0002)):
            o = k.plate([(-.0004, -.0036), (.0004, -.0036), (.0005, .0024), (.0014, .0026), (.0014, .0034), (-.0014, .0034), (-.0014, .0026), (-.0005, .0024)], s * .0166, s * .0177, SMOOTH, 0); o.data.transform(Matrix.Translation((cx + dx, 0, cz + dz + .0010)) @ Matrix.Rotation(.10, 4, "Y"))
        k.text("DEAD WAVES", cx, cz - .0058, .0171, s, .0021, DARK, .0002)
        for px, py, turn in ((829, 225, .26), (917, 573, -.80)):
            k.across([(.0150, .0043), (.0166, .0042), (.0171, .0038), (.0172, .0030)], STEEL, X(px), Z(py, px), s, 26); k.box((X(px), s * .0172, Z(py, px)), (.0010, .0005, .0080), DARK, Matrix.Rotation(turn, 4, "Y"), 0)
        # the magazine button in its boss
        k.across([(.0108, .0055), (.0128, .0053), (.0131, .0048)], FRAME, X(766), Z(351, 766), s, 28); k.across([(.0126, .0038), (.0132, .0038)], DARK, X(766), Z(351, 766), s, 24); k.across([(.0126, .0030), (.0150, .0029), (.0153, .0025)], STEEL if s > 0 else FRAME, X(766), Z(351, 766), s, 24)
        k.across([(.0150, .0021), (.0154, .0020)], DARK, X(766), Z(351, 766), s, 20); k.across([(.0150, .0014), (.0155, .0013)], FRAME, X(766), Z(351, 766), s, 16)
    # the lanyard loop
    k.pipe([(X(1019) + math.cos(a) * .0040, 0, Z(671, 1019) + math.sin(a) * .0040) for a in [i * math.tau / 18 for i in range(19)]], .0011, STEEL, 8)
    # ================================================================ the magazine
    k.now = "mag"
    k.plate(P((800, 215), (926, 215), (930, 300), (1022, 662), (815, 662)), -.0096, .0096, STEEL, .0016); k.plate(P((781, 656), (992, 654), (990, 675), (860, 684), (786, 690)), -.0126, .0126, BLUED, .0012); k.plate(P((784, 659), (816, 659), (816, 688), (787, 689)), -.0129, .0129, BLACK, .0014)
    o = lathe([(0, .0048), (.013, .0048)], mat("brass", (.55, .33, .10), .28, .95), seg=12); o.data.transform(Matrix.Translation((X(905), 0, Z(206, 905))) @ Matrix.Rotation(math.pi / 2 - .1, 4, "Y")); k.put(o)
    k.finish("m9", detail)
for d in (0, 1): build(d)
