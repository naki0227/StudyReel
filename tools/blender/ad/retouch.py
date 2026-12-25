"""整えたコマの小さな傷を消す（描き直すと1時間かかるため）：python retouch.py <c のコマの置き場所>
・60〜92 コマ：奥の壁の外の黒い所が、上の端に見える → 両どなりの壁の色でうめる
・303 コマ：スマホの角に1コマだけ出る白い反射 → まわりの色でうめる"""
import os
import sys

import numpy as np
from PIL import Image, ImageFilter


def fill(im, mask, soft):
    """mask の所を、行ごとに左右の色でつなぎ、縁をぼかして重ねる"""
    a = np.asarray(im).astype(np.float32)
    b = a.copy()
    x = np.arange(a.shape[1])
    for y in np.where(mask.any(1))[0]:
        ok = ~mask[y]
        for ch in range(3):
            b[y, :, ch] = np.interp(x, x[ok], a[y, ok, ch])
    b = np.asarray(Image.fromarray(b.astype(np.uint8)).filter(ImageFilter.GaussianBlur(soft))).astype(np.float32)
    k = np.asarray(Image.fromarray((mask * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(soft / 2))).astype(np.float32)[..., None] / 255
    k = np.where(mask[..., None], 1, k)
    return Image.fromarray((a * (1 - k) + b * k + 0.5).astype(np.uint8))


def grow(mask, px):
    """四角く px ずつ広げる（積み上げた和で数える。MaxFilter は大きいと遅い）"""
    m = mask.astype(np.int32)
    for ax in (0, 1):
        c = np.cumsum(np.pad(m, [(px + 1, px) if k == ax else (0, 0) for k in (0, 1)]), axis=ax)
        n = c.shape[ax]
        m = (np.take(c, range(2 * px + 1, n), ax) - np.take(c, range(0, n - 2 * px - 1), ax) > 0).astype(np.int32)
    return m > 0


d = sys.argv[1]
for n in list(range(56, 96)) + [303]:
    p = f"{d}/{n:04d}.jpg"
    if not os.path.exists(p):
        continue
    im = Image.open(p).convert("RGB")
    a = np.asarray(im).astype(np.float32)
    lum = a @ np.array((0.2126, 0.7152, 0.0722), np.float32)
    mask = np.zeros(lum.shape, bool)
    if n == 303:
        box = (slice(1770, 1860), slice(895, 945))
        mask[box] = lum[box] > 238
        mask = grow(mask, 9)
        soft = 6
    else:
        mask[:130] = lum[:130] < 118
        mask = grow(mask, 26)
        mask[150:] = False
        soft = 16
    if mask.sum() < 200:
        continue
    print(n, int(mask.sum()))
    fill(im, mask, soft).save(p, quality=96, subsampling=0)
