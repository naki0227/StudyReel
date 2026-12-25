"""できあがった Vlog の中身：同じ机・同じ構図で、1か月ずつ日付が飛ぶ（アプリの1年の Vlog と同じく、日ごとにカットで切り替わる）。
カットのたびに、使い終わったノートが1冊増え、鉢が育ち、季節の物が替わる。始めは速く、だんだんゆっくり。0〜98 コマ（0〜9 はタイトル）"""
from cardinfo import DAYS, STUDIED
from study import *  # noqa: F401,F403

TITLE = 10
CUTS = [4] * 7 + [5, 5, 6, 7, 8, 10, 20]
N = TITLE + sum(CUTS)
HOURS = [9.5, 16.2, 12.0, 8.6, 14.8, 10.6, 17.0, 13.0, 9.0, 15.6, 11.4, 16.6, 8.8, 10.4]
PAGES = [0, 1, 5, 2, 7, 3, 6, 4, 1, 0, 2, 5, 3, 0]


def day_of(n):
    want = DAYS - 1 if n == len(CUTS) - 1 else 26 * n + 13
    if n == 0:
        want = 3
    return min((d for d in STUDIED if d // 26 == min(n, 13)), key=lambda d: abs(d - want))


def cut_at(f):
    """(何番目のカットか, カットの中の進み 0〜1, カットの中のコマ)"""
    f = max(0, f - TITLE)
    for n, k in enumerate(CUTS):
        if f < k:
            return n, f / k, f
        f -= k
    return len(CUTS) - 1, 1.0, CUTS[-1]


def build(lang):
    bpy.context.scene.render.use_motion_blur = False  # タイムラプスは1コマずつくっきり
    st = Study("hero_" + lang)
    book = "p" if lang == "ja" else "e"

    def frame(f):
        n, t, k = cut_at(f)
        r = rnd(n * 13 + 4)
        st.book(f"{book}{PAGES[n]}")
        w0 = r.uniform(0.25, 0.55)
        w = w0 + 0.022 * k if n < len(CUTS) - 1 else 0.62 + 0.40 * ease_out(k / 15, 1.6)
        st.set(f, day_of(n) if n else 3, HOURS[n] + 0.10 * k, w, key=False)
        z = f / N
        st.cam.location = (0.010, lerp(-0.345, -0.330, z), lerp(0.440, 0.420, z))
    return frame
