"""ノートの中身（手書き風の文字）を絵にする。

1枚につき2つ：ink（文字だけ、透明）と order（どの順に書かれるか。0〜1 の明るさ）。
3D では order が進み具合より小さい所だけ見せるので、文字が1文字ずつ増えていく。
"""
import json
import math
import os
import random
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

W, H = 1400, 990  # 見開き（A5 を2枚）
PEN, BLUE, RED = (30, 35, 46), (38, 96, 156), (206, 62, 54)

MATH = ["二次関数の最大・最小", "y = x² − 4x + 7", "  = (x − 2)² + 3", "頂点 (2, 3)", "x = 2 のとき 最小値 3", "",
        "例題 3", "y = −2x² + 8x − 5", "  = −2(x − 2)² + 3", "0 ≦ x ≦ 3 のとき", "最大 3  最小 −5", "∴ 定義域に注意！"]
TRIG = ["三角関数", "sin²θ + cos²θ = 1", "tanθ = sinθ / cosθ", "加法定理", "sin(α+β) = sinα cosβ + cosα sinβ",
        "cos(α+β) = cosα cosβ − sinα sinβ", "", "問 12", "sin 75° = sin(45°+30°)", "= (√6 + √2) / 4", "できた！"]
ENG = ["英文法  時制", "accomplish   成し遂げる", "consistent   一貫した", "gradually   徐々に", "maintain   続ける",
       "eventually   最終的に", "", "She has been studying", "for three hours.", "→ 現在完了進行形", "until / by のちがい", "deadline は by"]
ENG2 = ["Reading  p.48", "commute   通勤する", "submit   提出する", "available   利用できる", "in advance   前もって", "",
        "I will have finished it", "by tomorrow.", "→ 未来完了", "もう一回とく：3, 7, 11"]
PHYS = ["運動方程式", "ma = F", "v = v₀ + at", "x = v₀t + ½at²", "v² − v₀² = 2ax", "", "斜面  θ = 30°", "ma = mg sinθ − μN",
        "N = mg cosθ", "a = g(sinθ − μcosθ)", "単位をそろえる"]
CHEM = ["酸化と還元", "2Cu + O₂ → 2CuO", "CuO + H₂ → Cu + H₂O", "酸化数  +2 → 0", "", "mol 計算", "n = m / M", "CO₂  44 g/mol",
        "8.8 g → 0.20 mol", "標準状態  4.48 L"]
HIST = ["近代の日本", "1868  明治維新", "1871  廃藩置県", "1889  憲法発布", "1894  日清戦争", "1904  日露戦争", "",
        "流れでおぼえる", "学制 → 徴兵令 → 地租改正", "まちがえた所をもう一度"]
MATH_EN = ["Quadratic functions", "y = x² − 4x + 7", "  = (x − 2)² + 3", "vertex (2, 3)", "min 3  at  x = 2", "",
           "Example 3", "y = −2x² + 8x − 5", "  = −2(x − 2)² + 3", "for 0 ≦ x ≦ 3", "max 3   min −5", "∴ check the domain!"]
TRIG_EN = ["Trigonometry", "sin²θ + cos²θ = 1", "tanθ = sinθ / cosθ", "", "sin(α+β) =", "sinα cosβ + cosα sinβ", "",
           "sin 75° = sin(45°+30°)", "= (√6 + √2) / 4"]
KOBUN = ["古文  助動詞", "き・けり   過去", "つ・ぬ   完了", "む・むず   推量", "べし   当然・義務", "",
         "春はあけぼの。", "やうやう白くなりゆく", "山ぎは、すこしあかりて", "活用は声に出す"]
BOOK = [MATH, ENG, PHYS, TRIG, HIST, CHEM, ENG2, KOBUN]
GRAM_E = ["Spanish  verbs", "hablar   to speak", "comer   to eat", "vivir   to live", "estudiar   to study", "",
          "He estudiado", "tres horas.", "→ present perfect", "review: ser / estar"]
VOCAB_E = ["Vocabulary  p.48", "consistent   steady", "gradually   little by little", "maintain   keep up",
           "eventually   in the end", "in advance   early", "", "use each one in", "a sentence", "→ redo 3, 7, 11"]
PHYS_E = ["Equations of motion", "ma = F", "v = v₀ + at", "x = v₀t + ½at²", "v² − v₀² = 2ax", "", "slope  θ = 30°",
          "ma = mg sinθ − μN", "N = mg cosθ", "a = g(sinθ − μcosθ)", "check the units"]
CHEM_E = ["Redox", "2Cu + O₂ → 2CuO", "CuO + H₂ → Cu + H₂O", "oxidation  +2 → 0", "", "moles", "n = m / M", "CO₂  44 g/mol",
          "8.8 g → 0.20 mol", "at STP  4.48 L"]
HIST_E = ["World history", "1776  independence", "1789  French Revolution", "1848  revolutions", "1914  First World War",
          "1945  United Nations", "", "learn the flow", "cause → event → result", "→ redo what I missed"]
LIT_E = ["Poetry notes", "simile   like, as", "metaphor   A is B", "rhyme   ABAB", "rhythm   da-DUM", "",
         "read it aloud twice", "mark the turn", "write one line", "of my own"]
BOOK_EN = [MATH_EN, GRAM_E, PHYS_E, TRIG_EN, HIST_E, CHEM_E, VOCAB_E, LIT_E]


def stroke(ink, order, rng, pts, a, b, color=PEN, width=5):
    """手で引いた線。pts を a〜b の順番で描く"""
    d = ImageDraw.Draw(ink)
    n = len(pts) - 1
    for i in range(n):
        p, q = pts[i], pts[i + 1]
        p = (p[0] + rng.uniform(-0.7, 0.7), p[1] + rng.uniform(-0.7, 0.7))
        d.line([p, q], fill=(*color, 235), width=width)
        r = width / 2
        d.ellipse([q[0] - r, q[1] - r, q[0] + r, q[1] + r], fill=(*color, 235))
        x0, x1 = sorted((int(p[0]), int(q[0])))
        y0, y1 = sorted((int(p[1]), int(q[1])))
        order[max(0, y0 - 6):y1 + 7, max(0, x0 - 6):x1 + 7] = a + (b - a) * i / n


def line(p, q, n=24):
    return [(p[0] + (q[0] - p[0]) * i / n, p[1] + (q[1] - p[1]) * i / n) for i in range(n + 1)]


def parabola(ink, order, rng):
    cx, cy = 1230, 800
    stroke(ink, order, rng, line((cx - 150, cy + 60), (cx + 120, cy + 60)), 0.86, 0.88)
    stroke(ink, order, rng, line((cx - 90, cy + 120), (cx - 90, cy - 170)), 0.88, 0.90)
    stroke(ink, order, rng, [(cx + x, cy + 20 - x * x * 0.0165) for x in range(-104, 105, 4)], 0.90, 0.98, BLUE, 6)
    stroke(ink, order, rng, line((cx, cy + 20), (cx, cy + 60), 6), 0.98, 0.985, RED, 4)


def unit_circle(ink, order, rng):
    cx, cy, r = 1200, 800, 118
    stroke(ink, order, rng, line((cx - 160, cy), (cx + 160, cy)), 0.86, 0.88)
    stroke(ink, order, rng, line((cx, cy + 150), (cx, cy - 150)), 0.88, 0.90)
    stroke(ink, order, rng, [(cx + r * math.cos(t / 30 * math.pi), cy - r * math.sin(t / 30 * math.pi)) for t in range(61)],
           0.90, 0.96, BLUE, 6)
    stroke(ink, order, rng, line((cx, cy), (cx + r * 0.7, cy - r * 0.7)), 0.96, 0.98, RED, 5)


def draw(seed, lines_l, lines_r, font_path, out, figure=None):
    rng = random.Random(seed)
    ink = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    order = np.ones((H, W), dtype=np.float32)
    total = len([x for x in lines_l + lines_r if x])
    done = 0
    path = []
    for side, lines in ((0, lines_l), (1, lines_r)):
        x0 = 80 + side * (W // 2)
        y = 86
        for i, text in enumerate(lines):
            if not text:
                y += 34
                continue
            title = i == 0
            size = 50 if title else 39
            color = BLUE if title else (RED if text[-1] in "！意" or "もう" in text or text.startswith("→") else PEN)
            f = ImageFont.truetype(font_path, size)
            wide = f.getlength(text) + len(text) * 0.6
            if wide > W // 2 - 130:
                size = int(size * (W // 2 - 130) / wide)
                f = ImageFont.truetype(font_path, size)
            layer = Image.new("RGBA", (W // 2 - 90, size * 2), (0, 0, 0, 0))
            d = ImageDraw.Draw(layer)
            x = 0
            for ch in text:
                d.text((x, 14 + rng.uniform(-2, 2)), ch, font=f, fill=(*color, 245), stroke_width=1, stroke_fill=(*color, 245))
                x += d.textlength(ch, font=f) + rng.uniform(-0.6, 1.4)
            layer = layer.rotate(rng.uniform(-0.7, 0.5), resample=Image.BICUBIC, expand=False)
            ink.alpha_composite(layer, (x0, y))
            w = max(1, min(int(x), W // 2 - 90))
            span = np.linspace(done, done + 0.92, w, dtype=np.float32) / total
            order[y:y + int(size * 1.7), x0:x0 + w] = span[None, :]
            path.append([(x0 + 0) / W, (x0 + w) / W, 1 - (y + size * 1.15) / H, done / total, (done + 0.92) / total])
            if title:
                d2 = ImageDraw.Draw(ink)
                pts = [(x0 + k * w / 14, y + size * 1.62 + rng.uniform(-1.5, 1.5)) for k in range(15)]
                d2.line(pts, fill=(*BLUE, 170), width=5)
            done += 1
            y += 63 if not title else 96
    os.makedirs(os.path.dirname(out), exist_ok=True)
    if figure:
        figure(ink, order, rng)
    ink.save(out + "_ink.png")
    with open(out + "_path.json", "w") as fp:
        json.dump(path, fp)
    Image.fromarray((np.clip(order, 0, 1) * 65535).astype(np.uint16)).save(out + "_order.png")


def make_all(root):
    font = f"{root}/font/KleeOne-SemiBold.ttf"
    for i in range(8):
        fig = {0: parabola, 3: unit_circle}.get(i)
        draw(i, BOOK[i], BOOK[(i + 3) % 8], font, f"{root}/pages/p{i}", fig)
        draw(i, BOOK_EN[i], BOOK_EN[(i + 3) % 8], font, f"{root}/pages/e{i}", fig)
    draw(20, MATH, TRIG[:10], font, f"{root}/pages/hero_ja", parabola)
    draw(20, MATH_EN, TRIG_EN, font, f"{root}/pages/hero_en", parabola)


if __name__ == "__main__":
    make_all(sys.argv[1])
