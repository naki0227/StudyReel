"""最後：できた動画の画面から引いて、冒頭と同じ朝の机へ。「2027」がくるっと回ってアプリのアイコンになり、
もう一度回って「2027」に戻り、倒れはじめる（＝冒頭の1コマ目）"""
from stage import *  # noqa: F401,F403
import film_a
from film_c import VIDEO

T = dict(pull=2, land=40, up=19, turn=51, back=156, tip=165, end=174)
# ことばと検索窓が入るあいだの、アイコンの札に寄った構え
LAND_LOC = Vector((0.176, -0.375, 0.106))
LAND_TGT = Vector((-0.002, -0.128, 0.030))
FACE = math.radians(9)     # アイコンの面は、カメラのほうを向いて止まる


def turn_at(f):
    """0 = 2027 が手前、π = アイコンが手前。勢いよく回って、少し行き過ぎて止まる"""
    def spin(t):
        return 0.0 if t <= 0 else 1 - math.exp(-7.0 * t) * math.cos(8.2 * t)
    a = spin((f - T["turn"]) / 22)
    b = ease_io((f - T["back"]) / 9, 1.8)
    return (math.pi + FACE) * a + (math.pi - FACE) * b


def stand_up(f, i):
    """倒れていた札が、奥から順に、巻き戻すように起き上がる（1 → 0。少し行き過ぎて戻る）"""
    t = (f - T["up"] - i * 7.5) / 11
    return 1.0 if t <= 0 else math.exp(-5.2 * t) * math.cos(5.6 * t) if t < 2.4 else 0.0


def build(lang):
    s = bpy.context.scene
    s.frame_start, s.frame_end = 0, T["end"]
    st, c = Stage(lang), Cam()
    px = VIDEO[1] + VIDEO[3] / 2
    floc, fp, fup, d = screen_cam(px, VIDEO[2], c.tan)
    _, _, out = screen_point(px)
    a_start = film_a.poses(0)[0]
    f0, f1, f2, f3, fy = film_a.poses(film_a.T["end"])[:5]
    for f in range(-1, T["end"] + 1):
        g = max(f, 0)
        tip = a_start * clamp((g - T["tip"]) / (T["end"] - T["tip"])) ** 2.0
        t = (g - T["turn"]) / 22
        hop = 0.010 * math.sin(math.pi * clamp(t * 2.2)) + 0.008 * math.sin(math.pi * clamp((g - T["back"]) / 9))
        b3 = f3 * stand_up(g, 0)
        y3 = lerp(P3, fy, max(0.0, stand_up(g, 0)))
        b2 = min(f2 * stand_up(g, 1), lean(CH, y3 - P2, CT, max(0, b3), CH))
        b1 = min(f1 * stand_up(g, 2), lean(CH, G3, CT, max(0, b2), CH))
        b0 = min(f0 * stand_up(g, 3), lean(TILE, P1 - P0, CT, max(0, b1), CH)) if g < T["tip"] else tip
        st.pose(f, b0, b1, b2, b3, y3, turn_at(g), hop)
        st.set_light(f, lerp(-0.16, 0.0, g / T["end"]))
        k = clamp((g - T["pull"]) / (T["land"] - T["pull"]))
        k = ease_out(k, 2.6) * ease_io(clamp(k * 4), 1.5)
        # 止まらずに、じわっと寄り続ける → 冒頭の構えへ
        h = ease_io((g - T["back"] + 7) / (T["end"] - T["back"] + 7), 1.7)
        land = LAND_LOC + (LAND_LOC - LAND_TGT) * 0.06 * (1 - g / T["back"])
        rest, rtgt = land.lerp(HERO_LOC, h), LAND_TGT.lerp(HERO_TGT, h)
        rfoc = lerp((land - Vector((0, P0 - TILE_T, 0.040))).length, HERO_FOC, h)
        loc = floc.lerp(rest, k) + out * 0.05 * math.sin(math.pi * k)
        q = look(floc, fp, fup).slerp(look(rest, rtgt), k ** 0.6)   # 向きは位置より先に。遅らせると、スマホが左へ振れてから右へ戻る
        foc = math.exp(lerp(math.log(d), math.log(rfoc), k))
        c.key(f, loc, q, foc, lerp(8, 5.6, clamp(k * 1.6)))

    def frame(f):
        p = f"{lib.ASSETS}/ui/e_{lang}/{min(f, T['end'] - 1):04d}.jpg"
        if os.path.exists(p):
            set_image(st.screen, p)
    return frame
