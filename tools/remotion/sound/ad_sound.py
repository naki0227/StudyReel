"""広告（試作7・22秒）の音：自作の効果音を動きの時刻に置き、アプリの自作 BGM（Morning）と混ぜる。

効果音は numpy で一から作る（サンプルや他人の録音は使わない）。時刻は Proto7.tsx の T（60fps のフレーム）と同じ。
BGM は StudyTimerAndVideo/Resources/BGM/Morning.m4a（tools/bgm で作った自作の曲、100 BPM）。

使い方：python3 ad_sound.py <出力の m4a> [ja|en] [v3|pre3]
"""
import math
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np

SR = 48000
FPS = 60
DURATION = 1320 / FPS          # 22 秒
OUT = sys.argv[1] if len(sys.argv) > 1 else "ad_sound.m4a"
LANG = sys.argv[2] if len(sys.argv) > 2 else "ja"
# pre3：3.0 の前の版（今年の Vlog と1年の草の代わりに、1本に戻してハッシュタグとハート）。検索窓は StudyReel（9 文字）
EDITION = sys.argv[3] if len(sys.argv) > 3 else "v3"
HERE = os.path.dirname(os.path.abspath(__file__))
BGM = os.path.join(HERE, "../../../StudyTimerAndVideo/Resources/BGM/Morning.m4a")

rng = np.random.default_rng(7)


def t(seconds):
    return np.arange(int(seconds * SR)) / SR


def env(length, attack=0.003, decay=0.1):
    x = t(length)
    a = np.clip(x / attack, 0, 1)
    return a * np.exp(-np.maximum(x - attack, 0) / decay)


def lowpass(x, cutoff):
    # 1 次のローパス（やわらかくする）
    a = math.exp(-2 * math.pi * cutoff / SR)
    y = np.zeros_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc = (1 - a) * v + a * acc
        y[i] = acc
    return y


def bandnoise(length, low, high):
    n = rng.standard_normal(int(length * SR))
    spec = np.fft.rfft(n)
    freqs = np.fft.rfftfreq(len(n), 1 / SR)
    spec[(freqs < low) | (freqs > high)] = 0
    return np.fft.irfft(spec, len(n))


# ---- 効果音 ----
def pop(pitch=520, length=0.12, vol=0.5):
    """ぽん：音程が下がる丸い音"""
    x = t(length)
    f = pitch * (1 + 1.2 * np.exp(-x / 0.012))
    phase = 2 * math.pi * np.cumsum(f) / SR
    return vol * np.sin(phase) * env(length, 0.002, 0.04)


def click(vol=0.45):
    """カチッ：短い高い音と、ごく短い雑音"""
    x = t(0.03)
    tone = np.sin(2 * math.pi * 2400 * x) * env(0.03, 0.0005, 0.006)
    noise = bandnoise(0.03, 2000, 9000) * env(0.03, 0.0005, 0.004) * 0.3
    return vol * (tone + noise)


def tick(vol=0.18):
    x = t(0.02)
    return vol * np.sin(2 * math.pi * 3400 * x) * env(0.02, 0.0004, 0.004)


def toggle(vol=0.35):
    """スイッチ：2つの短い音"""
    a = click(vol * 0.8)
    b = np.concatenate([np.zeros(int(0.045 * SR)), pop(900, 0.06, vol * 0.6)])
    out = np.zeros(max(len(a), len(b)))
    out[:len(a)] += a
    out[:len(b)] += b
    return out


def whoosh(length=0.4, low=300, high=4000, vol=0.25, rise=0.6, up=True):
    """シュッ：雑音の帯を、音の高さを動かしながら出し入れする"""
    n = int(length * SR)
    noise = rng.standard_normal(n)
    out = np.zeros(n)
    # 帯の中心を動かす（細かく区切ってフィルタ）
    chunks = 24
    size = n // chunks
    for k in range(chunks):
        p = k / (chunks - 1)
        center = low * (high / low) ** (p if up else 1 - p)
        seg = noise[k * size:(k + 1) * size]
        spec = np.fft.rfft(seg)
        freqs = np.fft.rfftfreq(len(seg), 1 / SR)
        spec *= np.exp(-((np.log(np.maximum(freqs, 1)) - math.log(center)) ** 2) / 0.35)
        out[k * size:(k + 1) * size] = np.fft.irfft(spec, len(seg))
    x = np.linspace(0, 1, n)
    shape = np.where(x < rise, (x / rise) ** 2, ((1 - x) / (1 - rise)) ** 1.5)
    out = out / (np.max(np.abs(out)) + 1e-9)
    return vol * out * shape


def sparkle(length=0.8, count=40, vol=0.14, seed=3):
    """キラキラ：小さな高い粒をばらまく（だんだん高く）"""
    r = np.random.default_rng(seed)
    out = np.zeros(int((length + 0.2) * SR))
    for i in range(count):
        at = (i / count) ** 0.8 * length + r.uniform(-0.01, 0.01)
        f = 2000 + 2500 * (i / count) + r.uniform(-200, 200)
        x = t(0.08)
        blip = np.sin(2 * math.pi * f * x) * env(0.08, 0.001, 0.02)
        s = max(0, int(at * SR))
        out[s:s + len(blip)] += blip[: len(out) - s] * vol * r.uniform(0.6, 1)
    return out


def tap(vol=0.22):
    """打ち込みのタップ：低めの短い音"""
    x = t(0.04)
    return vol * (np.sin(2 * math.pi * 600 * x) * 0.6 + bandnoise(0.04, 800, 3000) * 0.4) * env(0.04, 0.0008, 0.01)


def chime(vol=0.35):
    """最後のチャイム：鐘の和音（ド・ミ・ソ）"""
    out = np.zeros(int(2.2 * SR))
    for k, (f, d) in enumerate([(1046.5, 0.0), (1318.5, 0.07), (1568.0, 0.14)]):
        x = t(2.0)
        bell = sum(np.sin(2 * math.pi * f * h * x) * (0.6 ** i) for i, h in enumerate([1, 2.01, 3.03]))
        tone = bell * env(2.0, 0.004, 0.55)
        s = int(d * SR)
        out[s:s + len(tone)] += tone * vol / 2
    return out


def thump(vol=0.4):
    """どん：低い丸い音（言葉が出るとき）"""
    x = t(0.25)
    f = 110 * (1 + 1.5 * np.exp(-x / 0.02))
    return vol * np.sin(2 * math.pi * np.cumsum(f) / SR) * env(0.25, 0.002, 0.08)


# ---- 置く（フレーム → 音） ----
track = np.zeros(int((DURATION + 2) * SR))


def put(frame, sound, gain=1.0):
    s = int(frame / FPS * SR)
    e = min(len(track), s + len(sound))
    track[s:e] += sound[: e - s] * gain


# Proto7 の T と同じ
T = dict(pull=24, press=88, rec=96, toggle=136, mosaic=160, stop=204, shrink=214, home=222,
         scrollTop=276, tapShare=368, sheet=378, week=440, sheetDown=520, vlogTap=556, vlogSheet=566,
         vlog=680, week2=760, month=800, year=828, grass=880, words=1000, icon=1076)

put(0, pop(620, 0.16, 0.55))                         # 赤い丸
put(T["pull"], whoosh(0.9, 200, 1800, 0.16, 0.3, up=False))  # カメラが引く
put(T["press"], click())                             # 録画ボタン
put(T["rec"] + 2, pop(880, 0.1, 0.3))
# タイマーが加速する：チクタクの間がだんだん短く
at = T["rec"] + 8
gap = 14.0
while at < T["toggle"] + 10:
    put(at, tick())
    at += gap
    gap = max(2.2, gap * 0.82)
put(T["toggle"] + 16, toggle())                      # 顔にモザイク オン
put(T["mosaic"], pop(420, 0.18, 0.55))               # モザイクがぽん
put(T["stop"], click())                              # 停止
put(T["shrink"], whoosh(0.5, 2500, 500, 0.22, 0.4))  # 縮んでホームのカードに
put(T["shrink"] + 34, pop(700, 0.1, 0.3))            # カードに収まる
put(T["scrollTop"], whoosh(0.8, 400, 2000, 0.14, 0.5))   # ホームを上へ
# D-56 がめくれて止まる：細かいチクチクのあとにぽん
for k in range(10):
    put(T["scrollTop"] + 10 + int(60 * (1 - (1 - k / 10) ** 0.25)), tick(0.12))
put(T["scrollTop"] + 70, pop(560, 0.14, 0.5))
put(T["tapShare"], tap(0.3))                         # 共有する
put(T["sheet"], whoosh(0.45, 400, 3500, 0.22, 0.35, up=True))   # シートがせり上がる
put(T["sheet"] + 30, pop(760, 0.1, 0.3))             # 数字がシートに収まる
put(T["week"], tap(0.3))                             # 今週に切り替え
for i in range(7):
    put(T["week"] + 6 + i * 4, pop(500 + i * 70, 0.08, 0.22))   # 棒が弾みながら伸びる
put(T["sheetDown"], whoosh(0.4, 3000, 500, 0.18, 0.3))     # シートが下がる
put(T["vlogTap"], tap(0.3))                           # Vlog のアイコン（3.0 は「Vlogを作る」）を押す
put(T["vlogSheet"], whoosh(0.45, 400, 3500, 0.2, 0.35, up=True))   # Vlog のシートがせり上がる
put(T["vlogSheet"] + 26, pop(640, 0.12, 0.35))
# Vlog の画面：タブの切り替え → Vlogを作る → 作っています → できた
VT = dict(week=600, month=632, year=660, makePre3=662, makeV3=688)
tab_times = [VT["week"], VT["month"]] + ([VT["year"]] if EDITION == "v3" else [])
for f in tab_times:
    put(f, tap(0.25))
    put(f + 4, sparkle(0.2, 10, 0.07, seed=f))          # サムネイルが流れる
make = VT["makePre3"] if EDITION == "pre3" else VT["makeV3"]
put(make, tap(0.32))                                     # Vlogを作る
at = make + 10
gap = 9.0
while at < make + 58:                                    # 作っています（だんだん速く）
    put(at, tick(0.12))
    at += gap
    gap = max(2.5, gap * 0.85)
put(make + 60, pop(700, 0.16, 0.5))                      # できた
if EDITION == "v3":
    put(T["grass"], sparkle(1.0, 60, 0.12, seed=9))      # できた1年の Vlog が 365 マスに分かれて草へ
    put(T["words"], thump(0.45))                         # ONE YEAR.
    put(T["words"] + 12, thump(0.35))                    # ONE REEL.
else:
    Y = 786                                              # 共有する
    put(Y, tap(0.3))
    put(Y + 18, whoosh(0.45, 400, 3500, 0.2, 0.35, up=True))   # 共有のシートがせり上がる
    for i in range(5):
        put(Y + 26 + i * 4, pop(700 + i * 80, 0.07, 0.2))      # 送り先が並ぶ
    put(Y + 64, tap(0.3))                                # トークを押す
    put(Y + 76, whoosh(0.4, 3000, 600, 0.18, 0.3))       # シートが下がり、動画が吹き出しに
    put(Y + 104, pop(820, 0.1, 0.3))                     # 送った
    put(Y + 124, pop(640, 0.14, 0.42))                   # 友達の返事
    put(Y + 160, pop(980, 0.12, 0.4))                    # 拍手の反応
put(T["icon"], whoosh(0.6, 2500, 600, 0.2, 0.35))    # カードがアイコンに縮む
put(T["icon"] + 34, pop(820, 0.12, 0.35))
for k in range(7 if (LANG == "ja" and EDITION == "v3") else 9):          # 検索窓に打ち込む（スタディリール 7 文字・StudyReel 9 文字）
    put(T["icon"] + 70 + k * 5, tap(0.2))
put(T["icon"] + 116, pop(600, 0.16, 0.5))            # App Store で無料
put(T["icon"] + 118, chime(0.32))

# ---- BGM と混ぜる ----
with tempfile.TemporaryDirectory() as tmp:
    sfx_wav = os.path.join(tmp, "sfx.wav")
    peak = np.max(np.abs(track)) + 1e-9
    data = np.clip(track / peak * 0.9, -1, 1)
    with wave.open(sfx_wav, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((data * 32767).astype(np.int16).tobytes())
    # BGM：0.3 秒で入って、最後の 1.6 秒で消える。効果音より少し下げる。全体は SNS 向けに -14 LUFS
    fade_out_start = DURATION - 1.6
    filt = (
        f"[0:a]atrim=0:{DURATION},afade=t=in:d=0.3,afade=t=out:st={fade_out_start}:d=1.6,volume=0.28[bgm];"
        f"[1:a]volume=0.9[sfx];"
        f"[bgm][sfx]amix=inputs=2:normalize=0,loudnorm=I=-14:TP=-1.5:LRA=11,atrim=0:{DURATION}[out]"
    )
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", BGM, "-i", sfx_wav, "-filter_complex", filt,
                    "-map", "[out]", "-ar", "48000", "-c:a", "aac", "-b:a", "192k", OUT], check=True)
print("WROTE", OUT)
