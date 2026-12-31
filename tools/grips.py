"""Rough guesses for fit_grips.py: where each hand goes on each gun. Metres, gun space (+X muzzle, +Z up, -Y the gun's right side).
fingers: where the knuckles point. thumb_side: where the thumb's side of the hand faces. put: a spot of the hand and where it belongs.
curl: (bend at the knuckle, spread, middle joint, last joint) per finger; the thumb: (bend, spread, twist, middle, last)."""
SCALE = {"mg42": 1.22}
FIRE = {"index": (12, 0, 38, 18), "all": (48, 0, 62, 32), "thumb": (0, 0, 0, 8, 12)}
WRAP = {"middle1": .6, "middle2": 1, "middle3": 1, "ring1": .6, "ring2": 1, "ring3": 1, "pinky2": .8, "pinky3": 1, "index3": 1, "thumb2": .5, "thumb3": .8, "palm": .5, "heel": .5, "web": 1}
TWO = {"index2": 1, "index3": 1, "middle2": 1, "middle3": 1, "ring2": .8, "ring3": .8, "pinky2": .5, "pinky3": .5}
PINCH = {"index2": .5, "index3": 1, "middle2": .5, "middle3": 1, "ring3": .8, "thumb3": 1, "pinky3": .4}
HOLD = {"all": (40, 0, 45, 25), "thumb": (5, 0, 0, 12, 18)}


def fire(web, tip, thumb=None, fingers=(1, .02, -.12), up=(.1, .1, 1), **more):
    """The right hand on a pistol grip, finger on the trigger."""
    return {"hand": "right", "fingers": fingers, "thumb_side": up, "put": ("web", web), "put_weight": .4, "swing": 10, "curl": FIRE, "touch": WRAP, "pins": [("index3", tip, .6)] + ([("thumb3", thumb, .5)] if thumb else [])} | more


def under(at, fingers=(.52, -.85, 0), hand="left", **more):
    """The left hand lies under something, fingers up its right side, thumb up its left."""
    return {"hand": hand, "fingers": fingers, "thumb_side": (.9, .45, .05), "put": ("palm", at), "free": (), "swing": 12, "curl": {"all": (46, 0, 48, 28), "thumb": (10, 0, 0, 16, 22)}, "touch": TWO | {"thumb3": .8, "palm": 1}} | more


def beside(at, fingers=(1, -.15, 0), **more):
    """The left hand against the left side, fingers round the front."""
    return {"hand": "left", "fingers": fingers, "thumb_side": (.05, .1, 1), "put": ("palm", at), "free": (), "swing": 14, "curl": HOLD, "touch": TWO | {"thumb3": .6, "palm": 1}} | more


def hook(at, hand="right", fingers=None, **more):
    """Two fingers hooked in front of a cocking handle."""
    k = -1 if hand == "right" else 1
    return {"hand": hand, "part": "bolt", "fingers": fingers or (.8, -.6 * k, 0), "thumb_side": (.0, .1, 1), "put": ("index2", at), "put_weight": .6, "free": (), "swing": 14, "curl": {"all": (42, 0, 72, 40), "thumb": (16, 0, 0, 20, 24)}, "touch": {"index2": 1, "index3": .6, "middle2": .8, "thumb3": .6}} | more


def over(at, **more):
    """The left hand over the top, palm down, to pull a slide or a knob back."""
    return {"hand": "left", "part": "bolt", "fingers": (.55, -.7, .35), "thumb_side": (-.8, -.6, .1), "put": ("palm", at), "free": (), "swing": 14, "curl": {"all": (42, 0, 38, 20), "thumb": (8, 0, 0, 10, 15)}, "touch": TWO | {"thumb3": .8, "palm": .8}} | more


GRIPS = {
    "m9": {
        "fire": fire((-.079, -.001, -.043), (.007, .001, -.044), (-.026, .027, -.022), fingers=(1, .02, -.12), careful=2.2, put_weight=1.2),      # its thumb lies high, on the other one's root
        # the free hand folds over the firing hand: its fingers lie on the other's knuckles, the first one tight under the guard
        "support": {"hand": "left", "against": ("body", "mag", "bolt", "fire"), "fingers": (.88, -.30, -.36), "thumb_side": (.40, .1, 1), "put": ("heel", (-.066, .026, -.072)), "swing": 12, "curl": {"all": (62, 0, 58, 30), "thumb": (0, 0, 0, 4, 6)},
            "free": (), "touch": TWO | {"thumb3": .4, "palm": .5, "heel": .7}, "careful": 3., "pins": [("thumb3", (.014, .026, -.036), .4), ("index3", (-.022, -.036, -.046), .35), ("middle3", (-.028, -.038, -.063), .35), ("ring3", (-.034, -.036, -.080), .35), ("pinky3", (-.040, -.034, -.096), .35)]},
        # the magazine stands in the fist: its foot in the palm, the first finger up its front edge, the thumb along its left side
        "mag": {"hand": "left", "part": "mag", "against": ("mag",), "fingers": (.62, -.25, .74), "thumb_side": (.30, .95, .08), "put": ("palm", (-.072, 0, -.130)), "put_weight": .5, "swing": 16, "free": (), "curl": {"index": (18, 0, 16, 8), "all": (48, 0, 52, 28), "thumb": (6, 0, 0, 10, 12)},
            "touch": {"index2": .8, "index3": 1, "middle2": .8, "middle3": 1, "ring3": .7, "pinky3": .5, "thumb3": 1, "palm": .7}, "pins": [("index3", (-.040, -.002, -.078), .6), ("thumb3", (-.055, .012, -.090), .5)]},
        "bolt": over((-.050, 0, .020)),
    },
    "m4": {
        "fire": fire((-.080, 0, -.056), (.006, .002, -.056), (-.030, .020, -.050), fingers=(1, .02, -.25), up=(.35, .1, 1)),
        "support": beside((.205, .020, -.080), (.95, -.35, 0)),
        "mag": beside((.075, .014, -.150), (.95, -.25, .1), part="mag", against=("mag",)),
    },
    "m40": {
        "fire": fire((-.108, 0, -.040), (.004, .002, -.058), (-.060, .028, -.035), fingers=(.95, .15, -.25), up=(.3, .1, 1)),
        "support": under((.27, 0, -.036)),
        "bolt": hook((-.006, -.052, -.040), fingers=(.55, .6, .5), touch={"index2": 1, "middle2": .8, "thumb3": 1}, curl={"all": (38, 0, 72, 42), "thumb": (22, 0, 0, 22, 26)}, pins=[("thumb3", (-.016, -.050, -.050), .8)]),
        "mag": {"hand": "right", "part": "mag", "against": ("mag", "body"), "fingers": (.3, .75, .5), "thumb_side": (-.4, -.35, .85), "put": ("index3", (.098, -.010, .004)), "put_weight": .6, "free": (), "swing": 20, "together": .2, "curl": {"index": (40, 0, 40, 20), "all": (56, 0, 58, 32), "thumb": (18, 0, 0, 20, 20)},
            "touch": {"index3": 1, "middle3": 1, "thumb3": 1.2}, "pins": [("middle3", (.110, -.010, -.002), .4), ("thumb3", (.074, -.016, .010), .8)]},
    },
    "m82": {
        "fire": fire((-.074, 0, -.072), (.008, .002, -.068), (-.028, .024, -.066), up=(.25, .1, 1)),
        "support": under((.38, 0, -.034)),
        "mag": under((.125, 0, -.146), part="mag"),
        "bolt": hook((.080, -.040, .001)),
    },
    "mg42": {
        "fire": fire((-.078, 0, -.064), (.006, .002, -.066), (-.024, .030, -.058), fingers=(1, .02, -.12), up=(.3, .1, 1), slide=22.),
        "support": under((.30, 0, -.032)),
        "mag": beside((.060, .104, -.060), part="mag"),
        "bolt": hook((.062, -.048, -.012)),
    },
    "bar": {
        "fire": fire((-.168, 0, -.020), (-.052, -.018, -.064), (-.130, .026, -.040), fingers=(.95, .2, -.25), up=(.25, .05, 1), turn=10, put_weight=.4, against=("body",)),
        "support": under((.27, 0, -.064)),
        "mag": under((.085, 0, -.166), part="mag"),
        "bolt": hook((.064, .042, -.013), "left"),
    },
    "uzi": {
        "fire": fire((-.078, 0, -.050), (.002, .002, -.045), (-.025, .022, -.045)),
        "support": under((.100, 0, -.031)),
        "mag": beside((-.040, .014, -.152), (.95, -.3, .1), part="mag", against=("body", "mag", "fire")),
        "bolt": over((.055, 0, .042), put=("index2", (.066, 0, .042)), touch={"index2": 1, "middle2": .8, "thumb3": .5}),
    },
    "spas12": {
        "fire": fire((-.086, 0, -.062), (.002, .002, -.072), (-.034, .030, -.060)),
        "support": under((.36, 0, -.072)),
        "mag": {"hand": "left", "part": "mag", "against": ("mag",), "fingers": (.9, -.3, .25), "thumb_side": (.3, .9, .2), "put": ("index3", (.112, -.004, -.054)), "put_weight": .6, "free": (), "swing": 20, "curl": {"all": (35, 0, 40, 20), "thumb": (15, 0, 0, 18, 18)},
            "touch": {"index3": 1, "middle3": 1, "thumb3": 1.2}, "pins": [("middle3", (.094, -.008, -.050), .6), ("thumb3", (.098, .008, -.036), .8)]},
        "bolt": hook((.156, -.038, .001)),
    },
    "ray": {
        "fire": fire((-.070, 0, -.018), (.006, .002, -.006), (-.022, .022, -.010), up=(.25, .1, 1)),
        "support": under((.155, 0, .032)),
        "mag": under((.092, 0, .011), part="mag", against=("mag",)),
    },
}


def _views(c, size, on): return [((0, -1, .15), c, size, (.4, -1, 1), on), ((0, 1, .15), c, size, (.4, 1, 1), on)]


SHOW = {id: _views((-.02, 0, -.05), .27, ("fire",)) + _views((g["support"]["put"][1][0], 0, g["support"]["put"][1][2] + .01), .27, ("fire", "support")) + _views((g["mag"]["put"][1][0], 0, g["mag"]["put"][1][2] + .02), .27, ("mag",)) + (_views((g["bolt"]["put"][1][0], 0, g["bolt"]["put"][1][2]), .27, ("bolt",)) if "bolt" in g else []) for id, g in GRIPS.items()}
