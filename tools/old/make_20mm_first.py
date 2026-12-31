"""Builds the 20 mm turret sold on the roof (user, 28 Dec 2026: low rate of fire, huge range), after old anti-aircraft guns. Middle of the swivel = origin, 1 m above the ground; it points along +x.
Parts: base (stands still), head (turns), barrel (kicks back). Run: Blender -b --factory-startup -P tools/make_20mm.py      Then: tools/run.sh 100 --headless --import"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); from gun_parts import *
turnx = lambda a: Matrix.Rotation(a, 4, "X"); TO = os.path.dirname(os.path.dirname(os.path.abspath(__file__))) + "/assets/models/building"
def build(detail):
    k = Kit(detail == 0, 3.5); random.seed(8); fine = k.fine
    GREEN = mat("paint_green", (.095, .105, .060), .60, .2); STEEL = mat("steel", (.24, .24, .24), .32, .95); GUN = mat("gun_metal", (.040, .042, .046), .42, .85); DARK = mat("dark", (.006, .006, .006), .9, 0); RED = mat("red", (.35, .03, .02), .6, .1); WHITE = mat("mark", (.5, .48, .42), .6, 0); GLASS = mat("gun_glass", (.02, .02, .03), .05, .2); BRASS = mat("brass", (.5, .32, .10), .3, .95)
    k.now = "base"
    k.up([(-.62, .085), (-.60, .100), (-.56, .100), (-.54, .078), (-.24, .068), (-.22, .105), (-.17, .125), (-.150, .125)], GREEN, 0)
    for i in range(3):
        a = math.radians(60 + 120 * i); c, s = math.cos(a), math.sin(a); W = lambda r, z, o=0.: (r * c - o * s, r * s + o * c, z)
        k.pipe([W(.05, -.46), W(.40, -.80), W(.62, -.965)], .034, GREEN, 10); k.pipe([W(.04, -.66), W(.42, -.86)], .020, GREEN, 8); k.put(lathe([(-1.0, .105), (-.985, .110), (-.965, .080), (-.945, .040)], STEEL, W(.62, 0), 16 if fine else 8))
        for o in (-.06, .06): k.put(lathe([(-.985, .016), (-.955, .016), (-.950, .010)], STEEL, W(.655, 0, o), 6))
        k.put(lathe([(-.205, .012), (-.140, .012), (-.136, .008)], STEEL, W(.100, 0), 6))
    for i in range(12 if fine else 0): a = i * math.tau / 12; k.box((.118 * math.cos(a), .118 * math.sin(a), -.195), (.018, .010, .046), GREEN, Matrix.Rotation(a, 4, "Z"), .002)
    k.now = "head"
    k.up([(-.150, .118), (-.105, .118), (-.095, .100)], STEEL, 0)
    for s in (-1, 1):
        k.plate([(-.130, -.110), (.130, -.110), (.090, .040), (.050, .070), (-.050, .070), (-.090, .040)], s * .088, s * .112, GREEN, .006); k.across([(.080, .040), (.128, .040), (.136, .030)], STEEL, 0, 0, s, 20 if fine else 10); k.screw(-.095, -.080, .112, s, .012, STEEL, DARK, hexed=True); k.screw(.095, -.080, .112, s, .012, STEEL, DARK, hexed=True)
    k.plate([(-.420, -.062), (.360, -.062), (.380, -.040), (.380, .052), (.330, .070), (-.380, .070), (-.420, .040)], -.072, .072, GUN, .007); k.plate([(-.460, -.045), (-.415, -.055), (-.415, .055), (-.460, .045)], -.058, .058, GUN, .006)
    for s in (-1, 1):
        k.bar([(s * .070, -.030), (s * .080, -.024), (s * .080, -.006), (s * .070, 0)], -.380, .340, GUN, .002)
        for x in (-.36, -.24, .22, .33): k.screw(x, .040, .072, s, .011, STEEL, DARK)
        k.along([(.340, .021), (.350, .026), (.740, .026), (.752, .020)], STEEL, -.045, s * .052, 14 if fine else 8)  # the two buffers
        for i in range(26 if fine else 0): k.along([(.362 + i * .0142, .0255), (.366 + i * .0142, .0295), (.370 + i * .0142, .0255)], GUN, -.045, s * .052, 12)
    # shield, notched for the barrel
    for s in (-1, 1):
        k._solid([[(.300 + dx - abs(y) * .12, y, z) for y, z in ((s * .085, -.230), (s * .330, -.180), (s * .360, .200), (s * .260, .300), (s * .085, .300))] for dx in (0, .012)], GREEN, .003); k.pipe([(.120, s * .100, -.060), (.280, s * .200, -.100)], .012, GREEN); k.pipe([(.060, s * .110, .040), (.270, s * .240, .180)], .012, GREEN)
        for y, z in ((.12, -.19), (.30, -.15), (.33, .17), (.24, .27), (.12, .27)): k.along([(.300 - y * .12, .011), (.318 - y * .12, .011), (.322 - y * .12, .006)], STEEL, z, s * y, 8)
    k.bar([(-.085, .150), (.085, .150), (.085, .300), (-.085, .300)], .292, .304, GREEN, .002); k.bar([(-.085, -.230), (.085, -.230), (.085, -.110), (-.085, -.110)], .292, .304, GREEN, .002)
    # drum on top, its rounds showing
    k.across([(-.066, .118), (-.060, .128), (.060, .128), (.066, .118), (.066, .040), (.074, .038), (.074, .001)], GUN, -.040, .185, 1, 36 if fine else 16); k.across([(.060, .110), (.0705, .108), (.0705, .060)], GREEN, -.040, .185); k.across([(.060, .110), (.0705, .108), (.0705, .060)], GREEN, -.040, .185, -1)
    for s in (-1, 1):
        for i in range(8): a = i * math.tau / 8; k.box((-.040 + .084 * math.cos(a), s * .071, .185 + .084 * math.sin(a)), (.046, .006, .010), GUN, Matrix.Rotation(-a, 4, "Y"), .002)
    k.curve([(-.110, 0, .295), (-.090, 0, .345), (.010, 0, .345), (.030, 0, .295)], .009, STEEL, 8); k.box((-.040, 0, .078), (.150, .100, .030), GUN, None, .005)
    # sight box, lamp, cables, cocking handle
    k.box((-.200, .115, .120), (.170, .080, .095), GREEN, None, .008); k.along([(-.120, .030), (-.090, .034), (-.070, .034), (-.069, .028), (-.080, .026)], GUN, .120, .115); k.along([(-.084, .026), (-.082, .010), (-.0815, .001)], GLASS, .120, .115); k.along([(-.290, .010), (-.286, .012), (-.284, .001)], RED, .145, .115, 12)
    k.curve([(-.280, .115, .100), (-.340, .130, .030), (-.330, .110, -.060), (-.200, .100, -.100), (-.080, .060, -.120)], .009, DARK, 8); k.across([(.070, .012), (.150, .012), (.154, .020), (.200, .020), (.204, .014)], STEEL, -.180, .010, -1, 14); k.pipe([(-.440, .040, 0), (-.500, .050, -.020), (-.505, .050, -.110)], .011, STEEL); k.pipe([(-.440, -.040, 0), (-.500, -.050, -.020), (-.505, -.050, -.110)], .011, STEEL)
    k.text("20 mm", -.020, .010, .0805, 1, .040, WHITE, .001); k.text("20 mm", .060, .010, .0805, -1, .040, WHITE, .001)
    k.now = "barrel"
    k.along([(.360, .046), (.480, .044), (.490, .036), (.820, .031), (1.50, .025), (1.520, .025)], GUN, .012); 
    for i in range(16): k.along([(.500 + i * .018, .034), (.503 + i * .018, .046), (.509 + i * .018, .046), (.512 + i * .018, .034)], GUN, .012)
    k.along([(1.500, .030), (1.510, .040), (1.690, .044), (1.700, .038), (1.700, .018), (1.660, .016)], GUN, .012); k.along([(1.662, .017), (1.664, .001)], DARK, .012, seg=14)
    for x in (1.545, 1.595, 1.645):
        for s in (-1, 1): k.box((x, s * .0405, .012), (.026, .010, .040), DARK, None, 0)
    k.along([(1.300, .026), (1.305, .031), (1.335, .031), (1.340, .026)], STEEL, .012); k.plate([(1.310, .040), (1.330, .040), (1.326, .085), (1.316, .085)], -.003, .003, GUN, .001)
    k.finish("turret_20mm", detail, TO)
for d in (0, 1): build(d)
