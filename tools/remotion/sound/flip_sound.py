"""「めくるノート」の音。numpy で一から作る。物が当たる音だけは CC0 の録音を薄く重ねる（cc0/CREDITS.md）。
時刻は src/flip-data.json（動きと同じ数字）。1拍 0.5 秒、ハ長調。
流れ：1・2・3日目で ド・ミ・ソ と上がる → 4日目の紙が戻って、音も止まる → スマホが飛び出して曲が始まる
→ 1年ぶんの紙が上がっていく音階になる → ぱたんと閉じて、終わりの和音。
使い方：python3 flip_sound.py <出力.wav> [ja|en]"""
import json
import os
import sys
import wave

import numpy as np

SR = 48000
HERE = os.path.dirname(os.path.abspath(__file__))
F = json.load(open(os.path.join(HERE, "../src/flip-data.json")))
JA = (sys.argv[2] if len(sys.argv) > 2 else "ja") == "ja"
rng = np.random.default_rng(7)
N = int(F["total"] * SR)
dry, wet = np.zeros((N + SR * 3, 2)), np.zeros((N + SR * 3, 2))


def put(x, t, vol=1.0, pan=0.0, send=0.2):
    i = int(t * SR)
    if i < 0 or i >= len(dry):
        return
    x = x[:len(dry) - i] * vol
    s = np.stack([x * np.cos((pan + 1) * np.pi / 4), x * np.sin((pan + 1) * np.pi / 4)], 1)
    dry[i:i + len(x)] += s
    wet[i:i + len(x)] += s * send


def tt(d):
    return np.arange(int(d * SR)) / SR


def hz(m):
    return 440 * 2 ** ((m - 69) / 12)


def band(x, lo, hi):
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = 1 / (1 + (lo / np.maximum(f, 1)) ** 4) / (1 + (f / hi) ** 4)
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


def mallet(m, d=0.9):   # 木琴：基音と、4倍・10倍の短い響き
    t = tt(d); f = hz(m)
    x = np.sin(2 * np.pi * f * t) * np.exp(-t * 6.5) + 0.28 * np.sin(2 * np.pi * 4 * f * t) * np.exp(-t * 17) + 0.07 * np.sin(2 * np.pi * 9.9 * f * t) * np.exp(-t * 45)
    return x * np.minimum(1, t / 0.0015)


def pluck(m, d=0.7):    # 指ではじく弦
    t = tt(d); f = hz(m)
    return sum(np.sin(2 * np.pi * f * k * t) / k ** 1.3 * np.exp(-t * (5 + 2.6 * k)) for k in range(1, 8)) * np.minimum(1, t / 0.002)


def bass(m, d=0.42):
    t = tt(d); f = hz(m)
    return (np.sin(2 * np.pi * f * t) + 0.35 * np.sin(4 * np.pi * f * t) * np.exp(-t * 9)) * np.minimum(1, t / 0.005) * np.exp(-t * 4) * np.minimum(1, (d - t) / 0.03)


def pad(notes, d):
    t = tt(d); env = np.minimum(1, t / 0.25) * np.minimum(1, (d - t) / 0.35)
    return sum(np.sin(2 * np.pi * hz(m) * (1 + e) * t + k) + 0.3 * np.sin(4 * np.pi * hz(m) * (1 + e) * t) for k, m in enumerate(notes) for e in (-0.0012, 0.0012)) * env


def pop(m, d=0.14):     # 字やシールがふくらむ、丸い「ぽ」
    t = tt(d); f = hz(m) * (1 + 0.5 * (1 - np.exp(-t * 38)))
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 30) * np.minimum(1, t / 0.003)


def paper(d=0.34, hi=5200):   # 紙がめくれる：なでる音が高くなって、最後に軽く当たる
    n = int(d * SR); t = np.arange(n) / SR; p = t / d
    a, b = band(rng.standard_normal(n), 700, 2200), band(rng.standard_normal(n), 2200, hi)
    env = np.sin(np.pi * np.minimum(1, p * 1.02)) ** 1.4
    x = (a * (1 - p) + b * (0.35 + 0.65 * p)) * env
    k = int(d * 0.86 * SR); tap = band(rng.standard_normal(int(0.05 * SR)), 300, 2600) * np.exp(-tt(0.05) * 90)
    m = min(len(tap), n - k); x[k:k + m] += 1.5 * tap[:m]
    return x


def thud(f0=95, d=0.32):
    t = tt(d); f = f0 * (1 + 1.1 * np.exp(-t * 45))
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 15) + 0.35 * band(rng.standard_normal(len(t)), 250, 2400) * np.exp(-t * 60)


def shaker(d=0.07):
    t = tt(d); return band(rng.standard_normal(len(t)), 5500, 12000) * np.exp(-t * 55) * np.minimum(1, t / 0.006)


def kick():
    t = tt(0.24); return np.sin(2 * np.pi * np.cumsum(52 + 75 * np.exp(-t * 42)) / SR) * np.exp(-t * 15)


def snap():
    t = tt(0.12); return band(rng.standard_normal(len(t)), 1100, 5200) * np.exp(-t * 42)


def clack():
    w = wave.open(os.path.join(HERE, "cc0/clack.wav")); x = np.frombuffer(w.readframes(w.getnframes()), "<i2").reshape(-1, w.getnchannels()).mean(1) / 32768
    x = np.interp(np.arange(0, len(x), w.getframerate() / SR), np.arange(len(x)), x)[:int(0.3 * SR)]
    return x / np.abs(x).max()


C = clack()
# ---- 物の音
drop = np.sqrt(1800 / 5200) - 0.3
for t, v in ((drop, 0.8), (drop + 0.35, 0.3)):
    put(thud(), t, 0.5 * v); put(C, t, 0.22 * v)
put(paper(0.5), F["open"] + 0.18, 0.30)
for i, t in enumerate(F["turns"]):
    put(paper(0.36), t + 0.12, 0.26, 0.15 * (-1) ** i)
put(paper(0.36, 3600), F["fail"] + 0.03, 0.20)
put(thud(120, 0.2), F["fail"] + 0.72, 0.30); put(C, F["fail"] + 0.72, 0.12)
for t in (F["push"], F["see"], F["grow"], F["year"]):
    put(paper(0.42), t + 0.14, 0.24)
for i, t in enumerate(F["riff"]):
    put(paper(0.36 - 0.014 * i, 5200 + 220 * i), t + 0.03, 0.17 + 0.006 * i, 0.3 * (-1) ** i)
put(paper(0.44), F["shut"] + 0.12, 0.26)
put(thud(80), F["shut"] + 0.58, 0.62); put(C, F["shut"] + 0.58, 0.30)

# ---- 字とシールが跳ねる音（ハ長調の五音）
PENTA = [72, 74, 76, 79, 81, 84, 86, 88, 91]


def letters(t, n, step, base=0, v=0.07):
    for i in range(n):
        put(pop(PENTA[(base + i) % len(PENTA)]), t + i * step + 0.02, v, -0.4 + 0.8 * i / max(1, n - 1))


letters(0.5, 10, 0.035)
for k, t in enumerate((F["film"] + 0.42, F["see"] + 0.36, F["grow"] + 0.36, F["year"] + 0.36, F["vlog"] + 0.02)):
    letters(t, (11, 4, 8, 7, 9)[k] if JA else 14, 0.045, k, 0.055)
for t, m in ((F["film"] + 0.5, 64), (F["see"] + 0.85, 67), (F["grow"] + 0.85, 69), (F["vlog"] + 0.7, 72)):
    put(pop(m, 0.2), t + 0.06, 0.20)
for t in (F["film"] + 0.12, F["see"] + 0.38, F["grow"] + 0.38, F["vlog"] + 0.1):   # 画面が立ち上がる「ぽんっ」
    put(pop(55, 0.24), t + 0.05, 0.26)
for t in (F["press"],):   # 録画ボタン
    put(pop(88, 0.1), t, 0.12); put(C, t, 0.08)

# ---- 1・2・3日目：ド・ミ・ソ。4日目は、上がりかけて下がる
for t, m in zip((2.0, 3.0, 4.0), (72, 76, 79)):
    put(mallet(m), t, 0.26); put(mallet(m - 12), t, 0.12); put(pluck(m - 24), t, 0.12)
    put(mallet(m), t + 0.25, 0.09)
for i, m in enumerate((81, 83)):
    put(mallet(m, 0.5), F["fail"] + 0.05 + 0.17 * i, 0.13)
for i, m in enumerate((67, 66, 65, 64)[:len("三日坊主")]):   # 「三日坊主？」：半音ずつ、とぼとぼ
    put(mallet(m, 0.6), F["quit"] + 0.03 + 0.125 * i, 0.17); put(pluck(m - 12), F["quit"] + 0.03 + 0.125 * i, 0.08)
put(mallet(71, 0.7), F["quit"] + 0.72, 0.17)

# ---- 曲（8.0 秒の録画ボタンから本編。その前の1小節は助走）
CH = {"C": (48, [60, 64, 67, 71]), "Am": (45, [60, 64, 67, 69]), "F": (41, [60, 65, 69, 72]), "G": (43, [59, 62, 67, 74])}
for i, m in enumerate((67, 72, 74, 79)):
    put(mallet(m), 7.0 + 0.25 * i, 0.15 + 0.02 * i)
put(bass(43), 7.0, 0.22); put(bass(43), 7.5, 0.22)
MEL = {8: [(0, 76), (.75, 79), (1.25, 81), (1.5, 79)], 10: [(0, 84), (.75, 81), (1.25, 79), (1.5, 76)], 12: [(0, 77), (.75, 81), (1.25, 84), (1.5, 86)], 14: [(0, 83), (.5, 79)],
       18: [(0, 88), (.75, 86), (1.25, 84), (1.5, 79)], 20: [(0, 81), (.25, 83)]}
BARS = [(8, "C"), (10, "Am"), (12, "F"), (14, "G"), (16, "G"), (18, "C"), (20, "F")]
for b, name in BARS:
    root, ch = CH[name]
    long = 1.0 if b == 20 else 2.0
    build = b in (14, 16)
    put(pad([m for m in ch], long + 0.3), b, 0.010, 0, 0.5)
    for k in range(int(long * 4)):
        t = b + k * 0.25
        if t >= F["shut"] + 0.5:
            break
        put(pluck(ch[(k * 3) % 4] + 12 * (k % 4 == 3)), t, 0.055, 0.35 * (-1) ** k)
        put(shaker(), t + (0.012 if k % 2 else 0), 0.035 if k % 2 else 0.02, 0.3)
        if k % 2 == 0 and not (build and b == 16):
            put(kick(), t, 0.20) if k % 4 == 0 else put(snap(), t, 0.075, -0.1)
        if k in (0, 3, 4, 6):
            put(bass(root + (12 if k == 3 else 0)), t, 0.20)
    for dt, m in MEL.get(b, []):
        put(mallet(m), b + dt, 0.17, 0.05); put(mallet(m + 12, 0.4), b + dt, 0.03)
# 1年ぶん：紙1枚に1音。だんだん速く、上へ
for i, t in enumerate(F["riff"]):
    m = [67, 69, 71, 72, 74, 76, 77, 79, 81, 83, 84, 86][i]
    put(mallet(m, 0.6), t + 0.12, 0.13 + 0.006 * i, 0.3 * (-1) ** i)
    put(kick(), t + 0.12, 0.06 + 0.008 * i)

# ---- 終わり：閉じて、シールが並び、検索窓に字が入り、和音で置く
for i in range(5):
    put(pop(PENTA[2 + i], 0.18), F["end"] + 0.1 + i * 0.1, 0.12, -0.5 + 0.25 * i)
n, per = (8, 0.075) if JA else (9, 0.06)
for i in range(n):
    t = F["end"] + 0.55 + (i + 1) * per
    k = tt(0.03); put(band(rng.standard_normal(len(k)), 1500, 5200) * np.exp(-k * 170), t, 0.16)
last = F["end"] + 0.55 + n * per + 0.16
for i, m in enumerate((60, 67, 72, 76, 79, 84)):
    put(mallet(m, 1.8), last + 0.045 * i, 0.16)
put(bass(36, 1.4), last, 0.24); put(pad([60, 64, 67, 74], 2.0), last, 0.012, 0, 0.5)

# ---- 部屋の響き（短め・明るめ）
L = int(0.9 * SR)
ir = np.stack([band(rng.standard_normal(L), 300, 7000) * np.exp(-tt(0.9) * 7.5) for _ in range(2)], 1); ir[:int(0.008 * SR)] = 0
ir /= np.sqrt((ir ** 2).sum(0)); M = len(wet) + L
for c in range(2):
    dry[:, c] += np.fft.irfft(np.fft.rfft(wet[:, c], M) * np.fft.rfft(ir[:, c], M), M)[:len(dry)]
x = np.tanh(dry[:N] * 1.15)
fade = np.minimum(1, (N - np.arange(N)) / (0.35 * SR)) * np.minimum(1, np.arange(N) / (0.004 * SR))
x = x * fade[:, None]; x *= 0.8 / np.abs(x).max()
with wave.open(sys.argv[1], "wb") as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes((x * 32767).astype("<i2").tobytes())
