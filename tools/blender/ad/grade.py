"""描き終えたコマの色を、朝の空気に寄せる（黄ばみを抜き、光を白く、影を少し青く）。
    python grade.py <入力の置き場所> <出力の置き場所> [同時に動かす数]
札やスマホに貼る絵には掛けない（3D の中で一緒に掛かるので、二重になる）"""
import os
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from PIL import Image

GAIN = np.array((0.968, 1.004, 1.036), np.float32)
SHADOW = np.array((-0.022, 0.004, 0.034), np.float32)
LUMA = np.array((0.2126, 0.7152, 0.0722), np.float32)


def grade(a):
    x = a.astype(np.float32) / 255
    r, g, b = x[..., 0:1], x[..., 1:2], x[..., 2:3]
    l = (x @ LUMA)[..., None]
    red = np.clip((r - g) * 4 - 0.9, 0, 1)                       # 録画ボタンや赤ペンはそのまま
    warm = np.clip((r - b) * 3.2, 0, 1) * (1 - red)
    x = l + (x - l) * (1 - 0.36 * warm)
    x = x * (GAIN * (1 - red) + red) + (1 - l) ** 1.5 * SHADOW * (1 - red)
    x = np.clip(x, 0, 1)
    x = 1 - (1 - x) ** 1.10
    s = x * x * (3 - 2 * x)                                      # 明るくした分、締まりを少し戻す
    return ((x * 0.86 + s * 0.14) * 255 + 0.5).astype(np.uint8)


def one(job):
    src, dst = job
    if os.path.exists(dst) and os.path.getmtime(dst) >= os.path.getmtime(src):
        return
    Image.fromarray(grade(np.asarray(Image.open(src).convert("RGB")))).save(dst, quality=96, subsampling=0)


if __name__ == "__main__":
    a, b = sys.argv[1:3]
    os.makedirs(b, exist_ok=True)
    jobs = [(f"{a}/{f}", f"{b}/{f}") for f in sorted(os.listdir(a)) if f.endswith(".jpg")]
    with ProcessPoolExecutor(int(sys.argv[3]) if len(sys.argv) > 3 else 4) as ex:
        list(ex.map(one, jobs, chunksize=4))
    print(b, len(jobs))
