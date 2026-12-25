"""「4日目のドミノ」の音。曲と楽器は numpy で一から作る。札が当たる音と鉛筆だけは、本物の録音を薄く重ねる
（Freesound の CC0。出典は cc0/CREDITS.md）。合成だけだと、きれいすぎて作り物に聞こえるため。

仕掛け：冒頭の札は ド・レ・ミ と倒れて止まり、次のファが来ない。4日目の札が倒れた瞬間に初めてファが鳴り、
それが主音（ヘ長調・120 BPM＝15 コマで1拍）になって曲が始まる。時刻は domino-data.json（3D と同じ数字）から読む。

使い方：python3 domino_sound.py <出力.wav> [ja|en]
"""
import json
import math
import os
import sys
import wave

import numpy as np

SR, FPS = 48000, 30
HERE = os.path.dirname(os.path.abspath(__file__))
D = json.load(open(os.path.join(HERE, "../src/domino-data.json")))
A, C, E = D["a"], D["c"], D["e"]
LANG = sys.argv[2] if len(sys.argv) > 2 else "ja"
C0 = A["end"] + D["recLen"]
D0 = C0 + C["full"] + 1
E0 = D0 + D["vlogLen"]
TOTAL = E0 + E["end"]
G0 = C0 + C["hit5"]           # 1拍目
rng = np.random.default_rng(4)
N = int(TOTAL / FPS * SR)
dry, wet = np.zeros((N + SR * 4, 2)), np.zeros((N + SR * 4, 2))


def sec(frame):
    return frame / FPS


def beat(b):
    return G0 + b * 15


def put(x, frame, vol=1.0, pan=0.0, send=0.25):
    """frame（小数可）に置く。pan -1〜1、send は残響へ送る量"""
    i = int(sec(frame) * SR)
    if i < 0 or i >= len(dry):
        return
    x = x[:len(dry) - i] * vol
    l, r = math.cos((pan + 1) * math.pi / 4), math.sin((pan + 1) * math.pi / 4)
    s = np.stack([x * l, x * r], 1) * 1.2
    dry[i:i + len(x)] += s
    wet[i:i + len(x)] += s * send


def tt(length):
    return np.arange(int(length * SR)) / SR


def hz(m):
    return 440 * 2 ** ((m - 69) / 12)


def band(length, lo, hi):
    n = rng.standard_normal(int(length * SR))
    s = np.fft.rfft(n)
    f = np.fft.rfftfreq(len(n), 1 / SR)
    w = 1 / (1 + (lo / np.maximum(f, 1)) ** 6) / (1 + (f / hi) ** 6)
    x = np.fft.irfft(s * w, len(n))
    return x / (np.std(x) + 1e-9)


# ---------------------------------------------------------------- 本物の録音（CC0）

def load(name):
    with wave.open(os.path.join(HERE, "cc0", name)) as w:
        return np.frombuffer(w.readframes(w.getnframes()), "<i2") / 32768


CLACKS = load("clack.wav").reshape(-1, int(0.12 * SR))       # ドミノが当たる音 18 打。暗い順


def clack(i, size=1.0):
    """i 打目。毎回ちがう録音を、少しだけ高さを変えて使う。size が大きいほど低く重い"""
    y = CLACKS[(i * 7) % len(CLACKS)]
    q = 1 / size * (1 + 0.05 * math.sin(i * 2.399))
    return np.interp(np.arange(0, len(y) - 1, q), np.arange(len(y)), y)


def pencil(length):
    y = load("pencil.wav")[:int(length * SR)]
    return y * np.minimum(np.arange(len(y)) / (0.12 * SR), 1) * np.clip((len(y) - np.arange(len(y))) / (0.12 * SR), 0, 1)


# ---------------------------------------------------------------- 楽器

def wood(size=1.0):
    """木の札が当たる音"""
    x = tt(0.09)
    y = sum(a * np.sin(2 * math.pi * f / size * x + p) * np.exp(-x / d) for f, a, d, p in
            ((880, 0.55, 0.014, 0.3), (1530, 0.5, 0.010, 1.1), (2740, 0.32, 0.006, 0.2), (4100, 0.16, 0.004, 2.0)))
    return y * np.minimum(x / 0.0006, 1) + band(0.09, 1500, 7000) * np.exp(-x / 0.0035) * 0.16


def marimba(m, length=1.1):
    x = tt(length)
    f = hz(m)
    y = np.sin(2 * math.pi * f * x) * np.exp(-x / (0.42 * (60 / m) ** 1.5)) + 0.28 * np.sin(2 * math.pi * f * 3.93 * x) * np.exp(-x / 0.07) \
        + 0.10 * np.sin(2 * math.pi * f * 9.2 * x) * np.exp(-x / 0.022)
    return y * np.minimum(x / 0.0015, 1) * 0.5


def piano(m, length=2.6, soft=0.5):
    """フェルトを挟んだ、くぐもったピアノ"""
    x = tt(length)
    f = hz(m)
    y = np.zeros_like(x)
    for k in range(1, 9):
        fk = f * k * math.sqrt(1 + 0.0004 * k * k)
        if fk > 9000:
            break
        a = 1 / k ** (1.5 + soft) * (0.6 if k == 1 else 1)
        for det in (-0.35, 0.35):
            y += 0.5 * a * np.sin(2 * math.pi * (fk + det) * x + k) * np.exp(-x / (1.5 / (1 + 0.42 * k) * (60 / m)))
    y += band(length, 150, 900) * np.exp(-x / 0.012) * 0.05
    return y * np.minimum(x / 0.004, 1) * 0.55


def smooth(a, b, x):
    k = np.clip((x - a) / (b - a), 0, 1)
    return k * k * (3 - 2 * k)


def pad(notes, length, attack=0.35, release=0.6, bright=1500):
    x = tt(length + release)
    y = np.zeros((len(x), 2))
    for m in notes:
        for det, pan in ((-0.09, 0.2), (0.0, 0.5), (0.08, 0.8)):
            f = hz(m + det)
            ph = rng.random() * 6
            for k in range(1, 14):
                fk = f * k
                if fk > 7000:
                    break
                a = (1 / k) / (1 + (fk / bright) ** 2)
                s = a * np.sin(2 * math.pi * fk * x + ph * k)
                y[:, 0] += s * (1 - pan)
                y[:, 1] += s * pan
    env = smooth(0, attack, x) * (1 - smooth(length, length + release, x))
    return y * env[:, None] / max(1, len(notes)) * 0.75


def put2(y, frame, vol=1.0, send=0.35):
    i = int(sec(frame) * SR)
    y = y[:len(dry) - i] * vol
    dry[i:i + len(y)] += y
    wet[i:i + len(y)] += y * send


def bass(m, length):
    x = tt(length + 0.08)
    f = hz(m)
    y = np.sin(2 * math.pi * f * x) + 0.32 * np.sin(2 * math.pi * 2 * f * x) + 0.10 * np.sin(2 * math.pi * 3 * f * x)
    return y * smooth(0, 0.012, x) * (1 - smooth(length - 0.04, length + 0.08, x)) * np.exp(-x / 1.6) * 0.55


def kick():
    x = tt(0.32)
    f = 48 + 90 * np.exp(-x / 0.022)
    return np.sin(2 * math.pi * np.cumsum(f) / SR) * np.exp(-x / 0.11) * np.minimum(x / 0.002, 1)


def snap():
    x = tt(0.16)
    y = band(0.16, 1100, 5200)
    e = sum(np.where(x >= d, np.exp(-(x - d) / 0.010), 0) * g for d, g in ((0, .6), (0.009, .7), (0.019, 1)))
    return y * (e + 0.25 * np.exp(-x / 0.05)) * 0.12


def hat(length=0.05):
    x = tt(length * 3)
    return band(length * 3, 6500, 15000) * np.exp(-x / length * 1.6) * 0.055


def whoosh(length, f0, f1, peak=0.6):
    """風。中心の高さが動く雑音"""
    x = tt(length)
    n = 2048
    hop = n // 2
    out = np.zeros(len(x) + n)
    win = np.hanning(n)
    src = rng.standard_normal(len(x) + n)
    fr = np.fft.rfftfreq(n, 1 / SR)
    for i in range(0, len(x), hop):
        k = i / len(x)
        c = f0 * (f1 / f0) ** k
        w = np.exp(-0.5 * (np.log2(np.maximum(fr, 20) / c) / 0.75) ** 2)
        out[i:i + n] += np.fft.irfft(np.fft.rfft(src[i:i + n] * win) * w, n)
    out = out[:len(x)]
    k = x / length
    e = np.where(k < peak, (k / peak) ** 2.2, np.maximum(0, (1 - k) / (1 - peak)) ** 1.8)
    return out / (np.max(np.abs(out)) + 1e-9) * e


def blip(m, vol=1.0):
    """録画ボタンと「Vlogを作る」の、ぽん"""
    x = tt(0.34)
    f = hz(m) * (1 + 0.5 * np.exp(-x / 0.008))
    return vol * np.sin(2 * math.pi * np.cumsum(f) / SR) * np.exp(-x / 0.075) * np.minimum(x / 0.001, 1) * 0.7


def tick(f=3200, d=0.004):
    x = tt(0.03)
    return (np.sin(2 * math.pi * f * x) + 0.5 * np.sin(2 * math.pi * f * 1.51 * x)) * np.exp(-x / d) * np.minimum(x / 0.0004, 1) * 0.5


def glass():
    """ガラスに、コツン"""
    x = tt(0.4)
    y = sum(a * np.sin(2 * math.pi * f * x) * np.exp(-x / d) for f, a, d in ((1870, .5, .030), (3150, .4, .020), (5230, .22, .013), (340, .6, .024)))
    return y * np.minimum(x / 0.0005, 1) * 0.6


def scratch(length):
    """紙の上を走る鉛筆"""
    x = tt(length)
    y = band(length, 2400, 8200)
    s = np.abs(np.sin(2 * math.pi * 5.2 * x + 1.6 * np.sin(2 * math.pi * 1.3 * x))) ** 1.4
    return y * s * 0.028


# ---------------------------------------------------------------- 冒頭
DO, RE, MI, FA = 72, 74, 76, 77
for j, (fr, m, p) in enumerate(((A["h1"], DO, -0.25), (A["h2"], RE, -0.1), (A["h3"], MI, 0.05))):
    put(wood(1.15), fr, 0.36, p, 0.35)
    put(clack(j, 1.35), fr, 0.34, p, 0.35)
    put(marimba(m), fr, 0.42, p, 0.5)
    put(marimba(m - 12), fr, 0.25, p, 0.4)
put(glass(), A["stop"], 0.62, 0.12, 0.6)
put(wood(1.4), A["stop"], 0.26, 0.12, 0.3)
put(clack(5, 1.6), A["stop"], 0.26, 0.12, 0.3)
put(tick(900, 0.012), A["stop"] + 9, 0.05, 0.1, 0.4)
put(tick(760, 0.014), A["stop"] + 14, 0.045, 0.1, 0.4)
x = tt(0.2)
put(band(0.2, 1800, 6000) * (x / 0.2) ** 2 * 0.09, A["slip"], 1.0, 0.1, 0.3)          # ずるっ
put(blip(72), A["press"], 0.85, 0.05, 0.35)
put(tick(2100, 0.006), A["press"], 0.35, 0.05, 0.2)
put(whoosh(0.95, 260, 3400, 0.74), A["press"] - 1, 0.26, 0, 0.35)

# ---------------------------------------------------------------- 録画：鉛筆と時計が、だんだん速く
rec = A["press"]
put(scratch((86 - 14) / FPS), rec + 14, 0.45, 0.15, 0.12)
put(pencil((86 - 14) / FPS), rec + 14, 0.24, 0.15, 0.12)
f = rec + 12.0
step = 11.0
k = 0
while f < rec + 85:
    put(tick(2500 if k % 2 else 3000, 0.005), f, 0.10 + 0.10 * (f - rec) / 86, -0.2 if k % 2 else 0.2, 0.25)
    put(piano([55, 60, 62, 60][k % 4] + 12, 1.0, 0.9), f, 0.10 + 0.16 * ((f - rec) / 86) ** 2, 0.0, 0.5)
    f += step
    step = max(2.2, step * 0.885)
    k += 1
put2(pad((48, 55, 62, 67), 2.2, 1.6, 0.25, 900), rec + 18, 0.18)
put(tick(1700, 0.007), rec + 86, 0.8, 0, 0.2)
put(tick(1100, 0.009), rec + 88, 0.5, 0, 0.2)
put(whoosh(0.8, 1700, 260, 0.22), C0 + 1, 0.16, 0, 0.35)
put(wood(1.5), C0 + C["tip"] + 1, 0.16, -0.2, 0.4)

# ---------------------------------------------------------------- 札の1年：1枚＝1音
front, rest = D["front"], set(D["rest"])
times = {}
for i in range(1, len(front)):
    a, b = front[i - 1], front[i]
    for c in range(int(math.floor(a)) + 1, int(math.floor(b)) + 1):
        times[c] = i - 1 + (c - a) / max(1e-6, b - a)
penta = [65, 67, 69, 72, 74]
woods = [wood(s) for s in (0.92, 1.0, 1.08, 1.18)]
marims = {}
for c, fr in sorted(times.items()):
    if c <= 3 or c >= 363:
        continue
    rate = (times.get(c + 1, fr + 1) - times.get(c - 1, fr - 1)) / 2
    per_s = FPS / max(rate, 0.05)
    v = min(1.0, (9 / per_s) ** 0.62)
    pan = 0.75 * math.sin(c * 0.0873) * min(1, per_s / 30)
    put(woods[c % 4], C0 + fr, 0.30 * v, pan, 0.25)
    put(clack(c, 1.25 - 0.2 * min(1, per_s / 60)), C0 + fr, 0.34 * v, pan, 0.25)
    if (c - 0) in rest and c < 60:
        continue
    step = min(17, (c - 4) if c < 14 else 10 + int((c - 14) / 46))
    if per_s > 16 and c % 2:
        continue
    if per_s > 45 and c % 4:
        continue
    m = penta[(c * 2 if per_s > 16 else step) % 5] + 12 * min(2, (step // 5 if per_s <= 16 else 1 + (c // 5) % 2))
    if c == 4:
        m = FA
    if m not in marims:
        marims[m] = marimba(m, 0.9)
    put(marims[m], C0 + fr, (0.78 if c == 4 else 0.34) * (v ** 0.8), pan, 0.5)

# ---------------------------------------------------------------- 曲
F_, Dm, Bb, Cc, Am = (53, 60, 65, 69), (50, 57, 65, 69), (46, 58, 62, 69), (48, 55, 64, 67), (45, 57, 64, 67)
# (拍, 長さ, 和音, 低音, 強さ, 明るさ)。全開は 6 拍（上へ抜けて渦が見える）からの1回だけ。1年の Vlog と最後は余韻として薄く
F0 = (C0 + times[4] - G0) / 15       # 4日目の札が当たる、ちょうどその瞬間（木琴のファと同じ時刻）に和音も鳴らす
P = (C["press"] - C["hit5"]) / 15    # 「Vlogを作る」を押す拍。ここから後は P からの拍で数える
SONG = [(F0, 4 - F0, F_, 41, .50, 1100), (4, 1, Bb, 34, .64, 1600), (5, 1, Cc, 36, .74, 2100),
        (6, 2, F_, 41, .86, 5200), (8, 2, Dm, 38, .86, 3000), (10, 1.1, Bb, 34, .84, 2500), (11.1, 1.1, Cc, 36, .80, 2200),
        (P, 2, Bb, 46, .50, 2000), (P + 2, 1.9, Cc, 48, .46, 2400),
        (P + 4, 1.5, F_, 41, .34, 2200), (P + 5.5, 1.4, Dm, 38, .32, 2000),
        (P + 7, 2, Bb, 34, .42, 2200), (P + 9, 1.8, Cc, 36, .42, 2200),
        (P + 11, 3.5, F_, 41, .50, 2600), (P + 14.5, 2, Bb, 34, .46, 1700), (P + 16.5, 1.6, F_, 41, .40, 1500)]
for b, ln, ch, lo, v, br in SONG:
    big = b == 6
    notes = tuple(ch) + ((72, 79, 81) if big else (72,) if v > .7 else ())
    put2(pad(notes, ln / 2, 0.06 if big else 0.18, 0.7, br), beat(b), 0.50 * v, 0.45)
    if 1 <= b < 13:
        n = max(1, int(round(ln)))
        for j in range(n):
            put(bass(lo + (12 if lo < 32 and j % 2 else 0), min(0.46, (ln - j) / 2)), beat(b + j), 0.20 * v, 0, 0.05)
    else:
        put(bass(lo + (12 if lo < 32 else 0), min(1.9, ln / 2)), beat(b), 0.26 * v, 0, 0.05)
    for j, m in enumerate(ch):
        put(piano(m + 12, 2.4), beat(b) + j * 0.5, 0.22 * v, -0.3 + 0.2 * j, 0.5)

# 拍子：4日目から静かに入り、放つ所で全開。最後の3枚の前で消える
def groove(b0, b1, v, full):
    b = b0
    while b < b1 - 0.01:
        q = b % 1
        if q == 0:
            put(kick(), beat(b), 0.40 * v if (b % 2 == 0 or full) else 0.30 * v, 0, 0.03)
            if b % 2 == 1:
                put(snap(), beat(b), 0.75 * v, 0.05, 0.3)
        put(hat(0.022 if q else 0.03), beat(b) + (0.9 if q else 0), (0.9 if q == 0.5 else 0.5) * v, 0.25 if q else -0.2, 0.1)
        b += 0.25 if full else 0.5


groove(1, 6, 0.50, False)
groove(6, 12, 0.80, True)

# 旋律（木琴と鍵盤）：渦が見えた所。最後は、ことばのあとに静かに返す
MEL = [(6, 77), (6.5, 81), (7, 84), (8, 86), (8.5, 84), (9, 81), (9.5, 79), (10, 82), (10.5, 81), (11, 79), (11.5, 77),
       (P + 4, 77), (P + 4.5, 81), (P + 5, 84), (P + 5.75, 82), (P + 6.5, 81),
       (P + 12.5, 81), (P + 13, 84), (P + 14.5, 82), (P + 15.25, 81), (P + 16.5, 77)]
for b, m in MEL:
    q = 1.0 if b < 13 else 0.42
    put(marimba(m, 1.4), beat(b), 0.36 * q, 0.12, 0.5)
    put(piano(m, 2.0, 0.3), beat(b), 0.26 * q, -0.12, 0.5)
    put(piano(m - 12, 2.0, 0.6), beat(b), 0.16 * q, 0.0, 0.4)

# 真上へ抜ける風
put(whoosh(1.5, 300, 2600, 0.42), C0 + C["rise"] - 12, 0.26, 0, 0.5)
# 最後の3枚：ド・レ・ミ…（冒頭と同じ）。ためて、ファと一緒に「Vlogを作る」
s = C["slow"]
for fr, m in ((s + 12, DO), (s + 24, RE), (s + 29, MI)):
    put(wood(1.1), C0 + fr, 0.36, -0.15, 0.4)
    put(clack(fr, 1.2), C0 + fr, 0.36, -0.15, 0.4)
    put(marimba(m), C0 + fr, 0.55, -0.1, 0.6)
p = C0 + C["press"]
put(wood(1.3), p, 0.34, 0, 0.3)
put(clack(4, 1.4), p, 0.28, 0, 0.3)
put(blip(77), p, 0.56, 0, 0.4)
put(marimba(FA, 1.6), p, 0.48, 0, 0.6)
put(marimba(FA - 12, 1.6), p, 0.30, 0, 0.5)
# 1年が渦を伝って流れこむ：駆け上がる音
n = 44
for i in range(n):
    fr = p + 4 + 26 * (i / n) ** 0.72
    m = penta[i % 5] + 12 * (i // 15)
    put(marimba(min(m, 101), 0.6), fr, 0.06 + 0.05 * i / n, 0.8 * math.sin(i * 0.7), 0.7)
put(whoosh(1.1, 400, 5200, 0.8), p + 3, 0.15, 0, 0.5)
put(blip(84), C0 + C["result"], 0.42, 0, 0.5)
put(whoosh(0.7, 500, 2400, 0.8), C0 + C["full"] - 20, 0.13, 0, 0.4)
# 1年の Vlog：ノートが1冊ずつ積まれる
last = 0
for i, v in enumerate(D["vlog"]):
    if v["cut"] != last:
        fr = C0 + C["result"] + i
        put(wood(2.1), fr, 0.16 if fr < D0 - 6 else 0.34 if fr < E0 else 0.2, -0.35, 0.25)
        last = v["cut"]

# ---------------------------------------------------------------- 最後：巻き戻し（ド・レ・ミと起き上がる）→ ファ
put(whoosh(1.2, 2200, 320, 0.25), E0 - 2, 0.17, 0, 0.5)
for k, m in enumerate((DO, RE, MI)):
    fr = E0 + E["up"] + 3 + 7.5 * k
    put(wood(1.0), fr, 0.20, 0.1 - 0.12 * k, 0.4)
    put(clack(k + 9, 1.3), fr, 0.18, 0.1 - 0.12 * k, 0.4)
    put(marimba(m, 1.2), fr, 0.30, 0.1 - 0.12 * k, 0.6)
    put(piano(m, 1.6, 0.3), fr, 0.16, 0.0, 0.5)
t0 = E0 + E["turn"]
put(wood(1.5), E0 + E["up"] + 3 + 22.5, 0.34, -0.2, 0.4)
put(whoosh(0.4, 700, 2200, 0.5), t0, 0.12, -0.1, 0.4)
put(wood(1.6), t0 + 9, 0.34, -0.1, 0.4)
for m, v in ((FA, 0.46), (FA - 12, 0.16), (FA + 12, 0.14)):       # 初めて4つ続く：アイコン・ことば・ファが同じ瞬間
    put(marimba(m, 1.9), beat(P + 11), v, 0.0, 0.65)
    put(piano(m, 2.8, 0.3), beat(P + 11), v * 0.55, 0.1, 0.5)
word, per = ("スタディリール", 2.4) if LANG == "ja" else ("StudyReel", 1.9)
for i in range(len(word)):
    put(tick(2300 + 140 * (i % 3), 0.0045), t0 + 33 + (i + 1) * per, 0.20, 0.1, 0.12)
put(blip(81), t0 + 36 + len(word) * per, 0.30, 0, 0.5)
put(whoosh(0.42, 800, 1900, 0.5), E0 + E["back"], 0.09, -0.1, 0.4)
put(wood(1.6), E0 + E["back"] + 9, 0.22, -0.1, 0.4)

# ---------------------------------------------------------------- 残響と仕上げ
ln = int(2.4 * SR)
x = np.arange(ln) / SR
ir = np.stack([rng.standard_normal(ln), rng.standard_normal(ln)], 1) * (np.exp(-x / 0.24) * np.minimum(x / 0.012, 1))[:, None]
sp = np.fft.rfft(ir, axis=0)
fq = np.fft.rfftfreq(ln, 1 / SR)
ir = np.fft.irfft(sp * (1 / (1 + (fq / 5200) ** 2) / (1 + (180 / np.maximum(fq, 1)) ** 4))[:, None], ln, axis=0)
ir /= np.sqrt((ir ** 2).sum(0))
size = len(wet) + ln
rev = np.fft.irfft(np.fft.rfft(wet, size, axis=0) * np.fft.rfft(ir, size, axis=0), size, axis=0)[:len(wet)]
room = np.stack([band(len(dry) / SR, 120, 900), band(len(dry) / SR, 120, 900)], 1)[:len(dry)] * 0.0016   # 朝の部屋の空気
mix = dry + rev * 0.42 + room
# 朝の空気：2.8kHz から上を開き、55Hz より下は切る
fq = np.fft.rfftfreq(len(mix), 1 / SR)
air = (1 + 1.0 / (1 + (2800 / np.maximum(fq, 1)) ** 2)) / (1 + (55 / np.maximum(fq, 1)) ** 4)
mix = np.fft.irfft(np.fft.rfft(mix, axis=0) * air[:, None], len(mix), axis=0)
# くり返しの継ぎ目：終わりの余韻を頭に重ねる
tail = mix[N:N + SR].copy() * np.linspace(1, 0, SR)[:, None]
mix = mix[:N]
mix[:SR] += tail
mix = np.tanh(mix / np.max(np.abs(mix)) * 1.1) / np.tanh(1.1) * 0.89
edge = np.minimum(np.arange(len(mix)), np.arange(len(mix))[::-1]) / (0.004 * SR)     # 頭と終わりの 4ms だけ丸めて、プチッと鳴らさない
mix *= np.minimum(edge, 1)[:, None]
with wave.open(sys.argv[1], "wb") as w:
    w.setnchannels(2)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes((np.clip(mix, -1, 1) * 32767).astype("<i2").tobytes())
print("書き出した", sys.argv[1], round(N / SR, 2), "秒")
