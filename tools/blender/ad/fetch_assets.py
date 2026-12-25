"""広告の 3D に使う Poly Haven の素材（CC0）を落とす。git には入れない。

使い方：python fetch_assets.py <置き場所>
"""
import json
import os
import sys
import time
import urllib.request
from concurrent.futures import ThreadPoolExecutor

TEXTURES = {"white_oak_veneer": "4k", "oak_veneer_03": "4k", "white_maple_veneer": "4k", "rough_linen": "2k",
            "painted_plaster_wall": "2k"}
HDRIS = {"lythwood_room": "2k", "kiara_interior": "2k"}
MODELS = {"stationery_supplies": "2k", "potted_plant_04": "2k", "desk_lamp_arm_01": "2k", "alarm_clock_01": "2k",
          "round_spectacles": "1k", "wall_clock": "2k", "tea_set_01": "1k"}
FONTS = {"KleeOne-SemiBold.ttf": "kleeone/KleeOne-SemiBold.ttf", "ShipporiMincho-SemiBold.ttf": "shipporimincho/ShipporiMincho-SemiBold.ttf",
         "Anton-Regular.ttf": "anton/Anton-Regular.ttf"}
UA = {"User-Agent": "ad-render-script"}


def get(url):
    for i in range(6):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=120) as r:
                return r.read()
        except OSError as e:
            print("retry", url, e)
            time.sleep(4 * 2 ** i)
    raise SystemExit("落とせなかった: " + url)


def save(url, path):
    if os.path.exists(path) and os.path.getsize(path):
        return
    os.makedirs(os.path.dirname(path), exist_ok=True)
    data = get(url)
    with open(path + ".part", "wb") as f:
        f.write(data)
    os.replace(path + ".part", path)


def jobs(root):
    for name, path in FONTS.items():
        yield f"https://raw.githubusercontent.com/google/fonts/main/ofl/{path}", f"{root}/font/{name}"
    for name, res in TEXTURES.items():
        files = json.loads(get(f"https://api.polyhaven.com/files/{name}"))
        for kind, key in (("diff", "Diffuse"), ("nor", "nor_gl"), ("rough", "Rough")):
            if key in files:
                fmt = files[key][res]
                yield fmt["jpg"]["url"], f"{root}/tex/{name}_{kind}.jpg"
    for name, res in HDRIS.items():
        files = json.loads(get(f"https://api.polyhaven.com/files/{name}"))
        yield files["hdri"][res]["hdr"]["url"], f"{root}/hdri/{name}.hdr"
    for name, res in MODELS.items():
        files = json.loads(get(f"https://api.polyhaven.com/files/{name}"))
        g = files["blend"][res]["blend"]
        yield g["url"], f"{root}/model/{name}/{name}.blend"
        for rel, f in g["include"].items():
            yield f["url"], f"{root}/model/{name}/{rel}"


if __name__ == "__main__":
    root = sys.argv[1]
    todo = list(jobs(root))
    with ThreadPoolExecutor(8) as ex:
        list(ex.map(lambda j: save(*j), todo))
    import pages
    pages.make_all(root)
    print(f"{len(todo)} files")
