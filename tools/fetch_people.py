"""Download the people, movements (Microsoft Rocketbox, MIT) and recorded sounds (OpenGameArt, CC0) behind the zombies
and the sound effects. Run: python3 tools/fetch_people.py    Everything goes to assets_src/, which is never shipped."""
import concurrent.futures as cf, hashlib, json, os, urllib.parse, urllib.request
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
UA = {"User-Agent": "asset-fetcher"}
REPO = "microsoft/Microsoft-Rocketbox"
PEOPLE = """Male_Adult_01 Male_Adult_03 Male_Adult_08 Male_Adult_12 Female_Adult_03 Female_Adult_08 Construction_Male_03
Medical_Male_02 Police_Male_02 Business_Male_03 Business_Female_02 Military_Male_02""".split()
MOVES = """m_walk_bruised m_walk_drunk f_walk_injured f_walk_bruised f_walk_drunk m_walk_slow_01 m_walk_slow_02 m_walk_stroll_01
m_run_injured f_run_injured m_run_fast_01 m_run_neutral_01 m_idle_drunk_01 m_walk_funny_01""".split()
SOUNDS = ["25-CC0-bang-sfx.zip", "100-CC0-wood-metal-SFX.zip", "independent_nu_ljudbank-wood_crack_hit_destruction.7z",
          "zombies.zip", "monster-sounds-volume-2.zip", "zombienoises.zip"]

def get(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=180).read()

def save(job):
    url, path, sha = job
    if not os.path.exists(path):
        data = get(url)
        if sha: assert hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest() == sha, path
        os.makedirs(os.path.dirname(path), exist_ok=True)
        open(path + ".part", "wb").write(data); os.replace(path + ".part", path)
    return os.path.getsize(path)

jobs = []
for f in json.loads(get(f"https://api.github.com/repos/{REPO}/git/trees/master?recursive=1"))["tree"]:
    p = f["path"].split("/")
    if f["type"] != "blob" or ".." in p: continue
    if p[:2] == ["Assets", "Avatars"] and p[3] in PEOPLE and not p[-1].endswith("_facial.fbx"):
        out = f"people/{p[3]}/{p[-1]}"
    elif p[:2] == ["Assets", "Animations"] and p[-1].split(".")[0] in MOVES: out = f"moves/{p[-1]}"
    elif f["path"] == "LICENSE.md": out = "people/LICENSE.md"
    else: continue
    jobs.append((f"https://raw.githubusercontent.com/{REPO}/master/" + urllib.parse.quote(f["path"]), f"{ROOT}/assets_src/{out}", f["sha"]))
for s in SOUNDS: jobs.append((f"https://opengameart.org/sites/default/files/{s}", f"{ROOT}/assets_src/sounds/{s}", None))
with cf.ThreadPoolExecutor(12) as ex: sizes = list(ex.map(save, jobs))
print(len(jobs), "files", round(sum(sizes) / 1e6), "MB")
