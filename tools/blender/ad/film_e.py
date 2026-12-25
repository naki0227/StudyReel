"""最後：できた動画の画面から引いて、冒頭と同じ朝の机へ。「2027」がくるっと回ってアプリのアイコンになり、
もう一度回って「2027」に戻り、倒れはじめる（＝冒頭の1コマ目）"""
from stage import *  # noqa: F401,F403
import film_a
from film_c import VIDEO

T = dict(pull=3, land=34, turn=30, back=104, tip=112, end=120)


def turn_at(f):
    """0 = 2027 が手前、π = アイコンが手前。勢いよく回って、少し行き過ぎて止まる"""
    def spin(t):
        return 0.0 if t <= 0 else 1 - math.exp(-7.0 * t) * math.cos(8.2 * t)
    a = spin((f - T["turn"]) / 22)
    b = ease_io((f - T["back"]) / 9, 1.8)
    return math.pi * (a + b)


def build(lang):
    s = bpy.context.scene
    s.frame_start, s.frame_end = 0, T["end"]
    st, c = Stage(lang), Cam()
    px = VIDEO[1] + VIDEO[3] / 2
    floc, fp, fup, d = screen_cam(px, VIDEO[2], c.tan)
    _, _, out = screen_point(px)
    a_start = film_a.poses(0)[0]
    for f in range(-1, T["end"] + 1):
        g = max(f, 0)
        tip = a_start * clamp((g - T["tip"]) / (T["end"] - T["tip"])) ** 2.0
        t = (g - T["turn"]) / 22
        hop = 0.010 * math.sin(math.pi * clamp(t * 2.2)) + 0.008 * math.sin(math.pi * clamp((g - T["back"]) / 9))
        st.pose(f, tip, 0, 0, 0, P3, turn_at(g), hop)
        st.set_light(f, lerp(-0.16, 0.0, g / T["end"]))
        k = clamp((g - T["pull"]) / (T["land"] - T["pull"]))
        k = ease_out(k, 2.6) * ease_io(clamp(k * 4), 1.5)
        drift = HERO_LOC + (HERO_LOC - HERO_TGT).normalized() * 0.022 * (1 - g / T["end"])
        loc = floc.lerp(drift, k) + out * 0.05 * math.sin(math.pi * k)
        q = look(floc, fp, fup).slerp(look(drift, HERO_TGT), ease_io(k, 1.3))
        foc = math.exp(lerp(math.log(d), math.log(HERO_FOC + 0.022 * (1 - g / T["end"]) - 0.026), k))
        foc = lerp(foc, HERO_FOC, ease_io((g - T["tip"] + 6) / 12))
        c.key(f, loc, q, foc, lerp(8, 2.8, clamp(k * 1.6)))

    def frame(f):
        p = f"{lib.ASSETS}/ui/e_{lang}/{min(f, T['end'] - 1):04d}.jpg"
        if os.path.exists(p):
            set_image(st.screen, p)
    return frame
