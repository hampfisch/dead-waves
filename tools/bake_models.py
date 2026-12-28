"""Simplify the raw rock and plant scans. Run: Blender -b --factory-startup -P tools/bake_models.py
Writes assets/models/baked/*.glb; the engine adds further detail levels on import."""
import bpy, os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
JOBS = {  # output: (source, objects to keep or None, target triangles)
    "boulder_a": ("namaqualand_boulder_03", None, 7000), "boulder_b": ("namaqualand_boulder_05", None, 5000),
    "boulder_c": ("namaqualand_boulder_06", None, 5000), "cliff": ("namaqualand_cliff_02", None, 26000),
    "rock": ("namaqualand_rocks_01", 1, 420), "stone": ("namaqualand_stones_01", 1, 160),
    "bush": ("wild_rooibos_bush", 0, 2600), "branch": ("dry_branches_medium_01", 2, 900), "log": ("dead_quiver_trunk", None, 2200),
    "covered_car": ("covered_car", None, 9000), "tyre": ("old_tyre", None, 700), "barrel": ("barrel_03", None, 800), "barrier": ("concrete_road_barrier_02", None, 1600),
    "ammo_crate": ("wooden_military_crate", None, 3500)}
import sys
if "--" in sys.argv: JOBS = {k: v for k, v in JOBS.items() if k in sys.argv[sys.argv.index("--") + 1:]}  # only the named ones
os.makedirs(f"{ROOT}/assets/models/baked", exist_ok=True)
for out, (src, pick, tris) in JOBS.items():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=f"{ROOT}/assets_src/models/{src}/{src}.gltf")
    objs = sorted((o for o in bpy.data.objects if o.type == "MESH"), key=lambda o: o.name)
    keep = objs if pick is None else [objs[pick]]
    for o in list(bpy.data.objects):
        if o not in keep: bpy.data.objects.remove(o)
    for o in keep:
        o.parent = None; o.select_set(True)
    bpy.context.view_layer.objects.active = keep[0]
    if len(keep) > 1: bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    n = sum(len(p.vertices) - 2 for p in o.data.polygons)
    if n > tris:
        m = o.modifiers.new("d", "DECIMATE"); m.ratio = tris / n; bpy.ops.object.modifier_apply(modifier="d")
    # centre on the footprint, rest on the ground
    xs = [v.co for v in o.data.vertices]
    cx = (min(v.x for v in xs) + max(v.x for v in xs)) / 2; cy = (min(v.y for v in xs) + max(v.y for v in xs)) / 2; z0 = min(v.z for v in xs)
    for v in o.data.vertices: v.co.x -= cx; v.co.y -= cy; v.co.z -= z0
    o.name = o.data.name = out
    bpy.ops.export_scene.gltf(filepath=f"{ROOT}/assets/models/baked/{out}.glb", export_format="GLB", use_selection=True, export_image_format="JPEG" if out != "bush" else "AUTO", export_tangents=False)
    print("BAKED", out, n, "->", sum(len(p.vertices) - 2 for p in o.data.polygons), [round(d, 2) for d in o.dimensions], [s.name for s in o.data.materials])
