"""広告の 3D のコマを描く。

使い方：python render.py --scene film --first 0 --last 99 --samples 64 --percent 100 --parts 20 --part 0 --out frames
parts と part で、コマを飛び飛びに分けて並べて描ける（重い場面が1台に偏らないように）。
"""
import argparse
import importlib
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

ap = argparse.ArgumentParser()
ap.add_argument("--scene", required=True)
ap.add_argument("--first", type=int, default=0)
ap.add_argument("--last", type=int, default=0)
ap.add_argument("--step", type=int, default=1)
ap.add_argument("--samples", type=int, default=64)
ap.add_argument("--percent", type=int, default=100)
ap.add_argument("--parts", type=int, default=1)
ap.add_argument("--part", type=int, default=0)
ap.add_argument("--out", default="frames")
ap.add_argument("--lang", default="ja")
ap.add_argument("--noblur", action="store_true")
a = ap.parse_args()

import bpy  # noqa: E402
import lib  # noqa: E402

scene = lib.setup(a.samples, a.percent)
mod = importlib.import_module(a.scene)
t = time.time()
per_frame = mod.build(a.lang) or (lambda f: None)
if a.noblur:
    scene.render.use_motion_blur = False
print(f"build {time.time() - t:.1f}s objects={len(bpy.data.objects)}", flush=True)
os.makedirs(a.out, exist_ok=True)
skip = getattr(per_frame, "skip", lambda f: False)
frames = [f for f in range(a.first, a.last + 1, a.step) if not skip(f)][a.part::a.parts]
for f in frames:
    path = os.path.abspath(f"{a.out}/{f:04d}")
    if os.path.exists(path + ".jpg"):
        continue
    t = time.time()
    scene.frame_set(f)
    per_frame(f)
    im = scene.render.image_settings
    im.file_format, im.quality = "JPEG", 97
    scene.render.filepath = path + ".jpg"
    bpy.ops.render.render(write_still=True)
    print(f"FRAME {f} {time.time() - t:.1f}s", flush=True)
