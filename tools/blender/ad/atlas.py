"""札の絵をまとめて1枚にする（文字も入れる）。

使い方：python atlas.py <assets> <勉強机の365枚の置き場所>
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

import cardinfo as ci

CW, CH = 216, 384


def label(im, i, white, scale=1.0, shade=True):
    """アプリの「撮った日」と同じ：左上に日と曜日、右下に時間"""
    W, H = im.size
    k = W / 216
    if white and shade:
        g = Image.new("L", (1, H), 0)
        for y in range(H):
            a = max(0, 1 - y / (H * 0.36)) * 105 + max(0, (y - H * 0.80) / (H * 0.2)) * 60
            g.putpixel((0, y), int(a))
        im.paste(Image.new("RGB", (W, H), (30, 38, 48)), (0, 0), g.resize((W, H)))
    d = ImageDraw.Draw(im)
    day = ci.date(i)
    col = "white" if white else "#2E3A46"
    d.text((17 * k, 8 * k), f"{day.month}/{day.day}", font=F("ShipporiMincho-SemiBold.ttf", 50 * k), fill=col)
    d.text((19 * k, 70 * k), day.strftime("%a"), font=F("CormorantGaramond.ttf", 28 * k), fill=col)
    if white:
        m = ci.minutes(i)
        s = f"{m // 60}h {m % 60:02d}m" if m >= 60 else f"{m}m"
        f = F("NotoSansJP[wght].ttf", 20 * k)
        try:
            f.set_variation_by_axes([700])
        except OSError:
            pass
        w = d.textlength(s, font=f)
        x1, y1 = W - 13 * k, H - 14 * k
        d.rounded_rectangle([x1 - w - 20 * k, y1 - 33 * k, x1, y1], 17 * k, fill=(52, 62, 74))
        d.text((x1 - w - 10 * k, y1 - 31 * k), s, font=f, fill="white")
    return im


ROOT = ""


def F(name, size):
    return ImageFont.truetype(f"{ROOT}/font/{name}", int(size))


def main(root, src):
    global ROOT
    ROOT = root
    os.makedirs(f"{root}/cards", exist_ok=True)
    A = Image.new("RGB", (CW * ci.COLS, CH * ci.ROWS), "#F6F8FA")
    B = Image.new("RGB", A.size, "#F6F8FA")
    for i in range(ci.DAYS):
        c, r = i % ci.COLS, i // ci.COLS
        blank = label(Image.new("RGB", (CW, CH), "#F6F8FA"), i, False)
        B.paste(blank, (c * CW, r * CH))
        path = f"{src}/{i:04d}.jpg"
        if i in ci.STUDIED and os.path.exists(path):
            A.paste(label(Image.open(path).convert("RGB").resize((CW, CH), Image.LANCZOS), i, True), (c * CW, r * CH))
        else:
            A.paste(blank, (c * CW, r * CH))
        if i < 24:  # 近くで見える札は大きいまま
            label(Image.new("RGB", (540, 960), "#F6F8FA"), i, False).save(f"{root}/cards/b{i:03d}.png")
            if i in ci.STUDIED and os.path.exists(path):
                label(Image.open(path).convert("RGB").resize((540, 960), Image.LANCZOS), i, True).save(f"{root}/cards/a{i:03d}.jpg", quality=94)
    A.save(f"{root}/cards/photo.jpg", quality=92)
    B.save(f"{root}/cards/blank.png")


if __name__ == "__main__":
    main(*sys.argv[1:3])
