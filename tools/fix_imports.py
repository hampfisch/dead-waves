"""Force GPU-compressed textures with mipmaps. Run after adding any texture: python3 tools/fix_imports.py
then: tools/run.sh 300 --headless --import"""
import glob, re, os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
def setp(path, **kv):
    s = open(path).read(); o = s
    for k, v in kv.items():
        k = k.replace("__", "/"); s = re.sub(rf"^{re.escape(k)}=.*$", f"{k}={v}", s, flags=re.M)
    if s != o: open(path, "w").write(s); print("updated", os.path.relpath(path, ROOT))
for p in glob.glob(f"{ROOT}/assets/**/*.import", recursive=True) + glob.glob(f"{ROOT}/world/**/*.import", recursive=True):
    if 'importer="texture"' not in open(p).read(): continue
    n = os.path.basename(p)
    if n.startswith("control."): setp(p, compress__mode=0, mipmaps__generate="false", detect_3d__compress_to=0); continue
    if "/loading/" in p: setp(p, compress__mode=1, compress__lossy_quality="0.88", mipmaps__generate="true"); continue
    normal = "_nor" in n and "rough_ao" not in n
    setp(p, compress__mode=2, mipmaps__generate="true", detect_3d__compress_to=0, compress__high_quality="true" if n.endswith(".hdr.import") or "rough_ao" in n else "false",
         compress__normal_map=1 if normal else 2, roughness__mode=1)
# the same loading pictures again as they are, for the plugin that lets macOS animate them
import shutil
os.makedirs(f"{ROOT}/assets/loading/raw", exist_ok=True)
for p in glob.glob(f"{ROOT}/assets/loading/*.jpg"): shutil.copyfile(p, f"{ROOT}/assets/loading/raw/{os.path.basename(p)[:-4]}.bin")
