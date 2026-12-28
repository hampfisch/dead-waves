"""Download the CC0 Poly Haven scans used by the game. Run: python3 tools/fetch_assets.py
Raw texture layers go to assets_src/ (not shipped); models and sky go straight to assets/."""
import concurrent.futures as cf, hashlib, json, os, urllib.request
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
UA = {"User-Agent": "asset-fetcher"}
LAYERS = ["sandy_gravel", "gravelly_sand", "rock_face_03", "asphalt_01", "rusty_metal_02"]
MODELS = {"namaqualand_boulder_03": "2k", "namaqualand_boulder_05": "2k", "namaqualand_boulder_06": "2k",
          "namaqualand_cliff_02": "2k", "namaqualand_rocks_01": "1k", "namaqualand_stones_01": "1k",
          "dry_branches_medium_01": "1k", "wild_rooibos_bush": "1k", "dead_quiver_trunk": "1k",
          "covered_car": "2k", "old_tyre": "1k", "barrel_03": "1k", "concrete_road_barrier_02": "1k", "wooden_military_crate": "1k"}
SKY = "qwantani_noon_puresky"

def get(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=120).read()

def files(asset):
    return json.loads(get(f"https://api.polyhaven.com/files/{asset}"))

def save(job):
    entry, path = job
    if not os.path.exists(path):
        data = get(entry["url"])
        assert hashlib.md5(data).hexdigest() == entry["md5"], path
        os.makedirs(os.path.dirname(path), exist_ok=True)
        open(path, "wb").write(data)
    return os.path.getsize(path)

jobs = []
for a in LAYERS:
    f = files(a)
    for k in ("Diffuse", "nor_gl", "arm", "Displacement"):
        e = f[k]["2k"]; e = e.get("jpg") or e["png"]
        jobs.append((e, f"{ROOT}/assets_src/{a}/{k}{os.path.splitext(e['url'])[1]}"))
for a, res in MODELS.items():
    g = files(a)["gltf"][res]["gltf"]
    d = f"{ROOT}/assets_src/models/{a}"
    jobs.append((g, f"{d}/{a}.gltf"))
    for rel, e in g["include"].items():
        assert ".." not in rel
        jobs.append((e, f"{d}/{rel}"))
jobs.append((files(SKY)["hdri"]["4k"]["hdr"], f"{ROOT}/assets/hdri/{SKY}.hdr"))
with cf.ThreadPoolExecutor(10) as p:
    print(len(jobs), "files", sum(p.map(save, jobs)) // 2**20, "MB")
