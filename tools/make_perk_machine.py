"""Builds the vending machine that sells perks (user, 28 Dec 2026): a rotten casino one, with a lit arch, bulbs, bottles behind glass and a coin slot.
Parts: body, and one lit emblem for each perk (icon_*), of which Perks shows one. Front is +x. Colours come from data/perks.cfg.
Run: Blender -b --factory-startup -P tools/make_perk_machine.py      Then: tools/run.sh 100 --headless --import"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); from gun_parts import *
turnx = lambda a: Matrix.Rotation(a, 4, "X"); TO = os.path.dirname(os.path.dirname(os.path.abspath(__file__))) + "/assets/models/building"
def lit(name, col, power): m = mat(name, col, .4, 0); b = m.node_tree.nodes["Principled BSDF"]; b.inputs["Emission Color"].default_value = (*col, 1); b.inputs["Emission Strength"].default_value = power; return m
def arch(w, z0, z1, rise, n=16): return [(-w, z0), (-w, z1)] + [(-w * math.cos(math.pi * i / n), z1 + rise * math.sin(math.pi * i / n)) for i in range(1, n)] + [(w, z1), (w, z0)]
def build(detail):
    k = Kit(detail == 0, 6.); random.seed(6); fine = k.fine
    CAB = mat("cabinet", (.5, .5, .5), .45, .1); CHROME = mat("chrome", (.42, .41, .38), .25, .95); DARK = mat("dark", (.010, .008, .007), .9, 0); GOLD = mat("gold", (.50, .33, .10), .35, .9); CREAM = mat("cream", (.42, .36, .25), .6, 0); RUB = mat("rubber", (.02, .02, .02), .8, 0)
    SIGN = lit("sign", (.5, .5, .5), .8); BULB = lit("bulb", (1., .62, .25), 2.2); ICON = lit("icon", (1., .92, .78), 1.6); BOTTLE = lit("bottle", (.5, .5, .5), .55); PANE = mat("pane", (.55, .60, .62), .08, 0, .13)
    k.bar(arch(.500, .070, 1.680, .400), -.360, .020, CAB, .012); k.bar(arch(.500, 1.440, 1.680, .400), .010, .300, CAB, .014)
    for a, b, lo, hi in ((-.500, -.430, .07, 1.45), (.170, .500, .07, 1.45), (-.440, .180, .07, .225), (-.440, .180, .470, .760)): k.bar([(a, lo), (b, lo), (b, hi), (a, hi)], .010, .300, CAB, .010)
    k.box((.030, -.130, 1.100), (.010, .610, .700), DARK, None, 0); k.box((.150, -.130, .770), (.250, .600, .012), CHROME, None, .002)
    # the lit arch with its name plate, gilt rim and bulbs
    k.bar(arch(.415, 1.500, 1.690, .310), .296, .316, SIGN, .004)
    def rim(w, z0, z1, rise, r, m, x): P = arch(w, z0, z1, rise); k.pipe([(x, y, z) for y, z in P + [P[0]]], r, m, 8)
    rim(.440, 1.475, 1.690, .335, .016, GOLD, .306); rim(.490, 1.450, 1.685, .388, .010, CHROME, .302); k.box((.318, 0, 1.555), (.012, .770, .105), DARK, None, .004); k.box((.314, 0, 1.555), (.012, .795, .128), GOLD, None, .004)
    P = arch(.466, 1.500, 1.690, .362, 14)
    P = [P[0], (P[0][0], 1.595)] + P[1:-1] + [(P[-1][0], 1.595), P[-1]]
    for i, (y, z) in enumerate(P): k.along([(.300, .019), (.306, .019), (.310, .012), (.318, .015), (.330, .013), (.337, .006), (.338, .001)], DARK if i == 4 else BULB, z, y, 12 if fine else 7)
    # bottles on three shelves behind the glass
    for row in range(3):
        z = .776 + row * .222; k.box((.120, -.130, z), (.180, .600, .010), CHROME, None, .002); k.box((.206, -.130, z - .012), (.006, .600, .030), CREAM, None, .001)
        for i in range(7):
            if (row, i) in ((0, 5), (1, 1), (2, 3), (2, 4)): continue  # sold out
            o = lathe([(z + .005, .026), (z + .010, .029), (z + .090, .029), (z + .112, .022), (z + .130, .011), (z + .158, .010)], BOTTLE, (.150, -.385 + i * .085, 0), 14 if fine else 8); k.put(o); k.put(lathe([(z + .156, .0135), (z + .168, .0135), (z + .170, .011)], GOLD, (.150, -.385 + i * .085, 0), 12 if fine else 7)); k.put(lathe([(z + .035, .0296), (z + .075, .0296)], CREAM, (.150, -.385 + i * .085, 0), 14 if fine else 8))
    k.box((.270, -.130, 1.100), (.006, .610, .690), PANE, None, 0)
    for y in (-.436, .176): k.box((.300, y, 1.105), (.022, .026, .716), CHROME, None, .005)
    for z in (.756, 1.450): k.box((.300, -.130, z), (.022, .640, .026), CHROME, None, .005)
    # coin side
    k.box((.303, .335, 1.110), (.014, .240, .560), CHROME, None, .008); k.box((.312, .335, 1.310), (.008, .190, .110), CREAM, None, .003); k.box((.3165, .335, 1.325), (.002, .150, .020), DARK, None, 0); k.box((.3165, .335, 1.292), (.002, .110, .012), DARK, None, 0)
    k.along([(.308, .040), (.318, .040), (.324, .034)], GOLD, 1.180, .300); k.box((.325, .300, 1.180), (.004, .007, .046), DARK, None, 0); k.along([(.308, .020), (.330, .018), (.334, .012)], CHROME, 1.180, .395)
    for i in range(6): k.box((.314, .280 + (i % 3) * .055, 1.075 - (i // 3) * .050), (.016, .038, .030), CREAM if i != 4 else BULB, None, .004)
    k.box((.312, .335, .925), (.012, .130, .075), DARK, None, .003); k.box((.322, .335, .945), (.010, .120, .034), CHROME, Matrix.Rotation(.35, 4, "Y"), .003)
    k.along([(.300, .024), (.312, .024), (.316, .019)], CHROME, .640, .400); k.box((.317, .400, .640), (.003, .005, .022), DARK, None, 0)
    # where the bottle drops
    k.box((.090, -.130, .350), (.010, .610, .250), DARK, None, 0); k.box((.180, -.130, .232), (.200, .600, .012), CHROME, None, .002); k.box((.262, -.130, .385), (.012, .585, .165), CHROME, Matrix.Rotation(-.22, 4, "Y"), .004); rim_ = [(-.445, .222), (.185, .222), (.185, .475), (-.445, .475)]; k.pipe([(.302, y, z) for y, z in rim_ + [rim_[0]]], .011, CHROME, 8)
    # stripes, vents, feet, sides
    for z in (.560, .600, .640): k.box((.302, -.110, z), (.008, .560, .016), GOLD, None, .002)
    for i in range(7): k.box((.301, .335, .150 + i * .034), (.008, .220, .014), DARK, None, 0); k.box((.307, .335, .162 + i * .034), (.018, .230, .006), CAB, Matrix.Rotation(.5, 4, "Y"), .001)
    for x in (-.300, .230):
        for y in (-.430, .430): k.up([(0, .040), (.012, .042), (.030, .030), (.075, .030)], RUB, x, y)
    for s in (-1, 1):
        for z in (.45, 1.05, 1.60): k.box((-.150, s * .502, z), (.330, .010, .030), CHROME, None, .003)
        for x in (-.330, .0): 
            for z in (.20, .80, 1.35): k.screw(x, z, .500, s, .011, CHROME, DARK)
    k.curve([(-.350, .300, .300), (-.400, .320, .120), (-.420, .420, .030), (-.500, .600, .012)], .011, RUB, 8)
    # ---- the five emblems, in the middle of the arch
    X, Z0 = .322, 1.790
    def flat(name, outline, x0=X, x1=X + .022, m=ICON): k.now = name; k.bar([(y, Z0 + z) for y, z in outline], x0 - .008, x1, m, .004)
    def ring(name, r0, r1, a0, a1, n=24): k.now = name; [k.bar([(r * math.cos(a), Z0 + r * math.sin(a)) for r, a in ((r0, p), (r1, p), (r1, q), (r0, q))], X - .008, X + .020, ICON, 0) for p, q in ((a0 + (a1 - a0) * i / n, a0 + (a1 - a0) * (i + 1.05) / n) for i in range(n))]
    # y runs to the reader's left... seen from the front (+x) y grows to the right hand of the machine, so emblems are drawn the way they read
    ring("icon_reload", .078, .104, math.radians(60), math.radians(350)); flat("icon_reload", [(.052, .058), (.120, .080), (.048, .132)]); k.along([(X, .001), (X + .001, .030), (X + .018, .030), (X + .024, .022)], ICON, Z0, 0, 6)
    flat("icon_health", [(.090 * math.sin(a) * (math.sin(a / 2))**1.5, .125 * math.cos(a) - .010) for a in [math.tau * i / 30 for i in range(30)]])
    for i in (-1, 0, 1): flat("icon_ammo", [(i * .068 + dy, z) for dy, z in ((-.024, -.110), (.024, -.110), (.024, .030), (.018, .070), (0, .108), (-.018, .070), (-.024, .030))]); flat("icon_ammo", [(i * .068 - .029, -.118), (i * .068 + .029, -.118), (i * .068 + .029, -.100), (i * .068 - .029, -.100)], X, X + .026)
    flat("icon_strength", [(.082 * math.sin(a) * (1. if math.cos(a) > -.3 else .72), .030 + .085 * math.cos(a)) for a in [math.tau * i / 26 for i in range(26)]]); flat("icon_strength", [(-.044, -.110), (.044, -.110), (.050, -.030), (-.050, -.030)])
    for s in (-1, 1): k.along([(X + .010, .026), (X + .0235, .025)], DARK, Z0 + .028, s * .034, 14)
    k.bar([(-.011, Z0 - .038), (.011, Z0 - .038), (0, Z0 - .010)], X + .010, X + .0235, DARK, 0)
    for i in range(4): k.box((X + .0225, -.030 + i * .020, Z0 - .088), (.003, .004, .040), DARK, None, 0)
    flat("icon_rate", [(.030, .125), (-.070, -.012), (-.014, -.012), (-.036, -.125), (.072, .026), (.012, .026)])
    k.finish("perk_machine", detail, TO)
for d in (0, 1): build(d)
