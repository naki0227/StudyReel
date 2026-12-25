"""冒頭：「2027」→ 1/1 → 1/2 → 1/3 が倒れ、スマホにもたれて止まる → ずるっと滑って録画ボタンを押す → 画面へ飛び込む"""
from stage import *  # noqa: F401,F403

T = dict(h1=8, h2=18, h3=27, stop=36, slip=60, press=66, dive=67, full=90, end=91)


def poses(f):
    """(2027, 1/1, 1/2, 1/3 の傾き, 1/3 の足元, 1/3 の斜め, 1/3 の左へのずれ)"""
    z_stop = 0.0455
    zb = screen_point(BUTTON_PX)[0].z
    y3, a3s = slide(z_stop)
    # 1/3：倒れて、画面にもたれて止まる → 少しずつ軋む → 滑ってボタンを押す → 受けに乗って止まる
    z = z_stop
    if f < T["h3"]:
        a3 = 0.0
    elif f < T["stop"]:
        a3 = a3s * ease_in((f - T["h3"]) / (T["stop"] - T["h3"]), 2.1)
    else:
        creak = 0.0009 * clamp((f - T["stop"] - 6) / 14)
        z = z_stop - creak
        if f > T["slip"]:
            z = lerp(z, zb, ease_in((f - T["slip"]) / (T["press"] - T["slip"]), 1.7))
        if f > T["press"]:
            z = lerp(zb, 0.0318, ease_out((f - T["press"] - 3) / 9, 2.0))
        y3, a3 = slide(z)
    bounce = 0.035 * math.exp(-(f - T["stop"]) / 3.0) * abs(math.sin((f - T["stop"]) * 0.9)) if f > T["stop"] else 0
    a3 -= bounce
    hit = math.asin((G3 - CT) / CH)
    a2max = lean(CH, y3 - P2, CT, a3, CH)
    a2 = 0.0 if f < T["h2"] else min(a2max, hit * ease_in((f - T["h2"]) / (T["h3"] - T["h2"]), 2.1)) if f < T["h3"] else a2max
    a1max = lean(CH, G3, CT, a2, CH)
    a1 = 0.0 if f < T["h1"] else min(a1max, hit * ease_in((f - T["h1"]) / (T["h2"] - T["h1"]), 2.1)) if f < T["h2"] else a1max
    t0 = math.asin((P1 - P0 - CT) / TILE)
    a0max = lean(TILE, P1 - P0, CT, a1, CH)
    a0 = min(a0max, t0 * ((f + 11) / (T["h1"] + 11)) ** 2.0) if f < T["h1"] else a0max
    # 1/3 は、当たった拍子に左へ傾いて引っかかる（赤いボタンが全部見える）→ カクッと起き直って、角がボタンを押す
    lean_l = math.radians(-15)
    if f < T["stop"]:
        r = lean_l * ease_in((f - T["h3"]) / (T["stop"] - T["h3"]), 2.6) if f > T["h3"] else 0.0
    else:
        t = f - T["stop"]
        r = lean_l * (1 + 0.16 * math.exp(-t / 4.0) * math.sin(t * 0.9) - 0.07 * clamp((t - 6) / 16))
        if f > T["slip"]:
            r = lerp(r, math.radians(3.0), ease_in((f - T["slip"]) / (T["press"] - T["slip"]), 1.8))
        if f > T["press"]:
            r = math.radians(3.0) * (1 - ease_out((f - T["press"]) / 9, 2.0))
    side = 0.0042 * clamp(-r / math.radians(15), 0, 1.2) if r < 0 else 0.0
    return a0, a1, a2, a3, y3, r, side


def build(lang):
    s = bpy.context.scene
    s.frame_start, s.frame_end = 0, T["end"]
    st, c = Stage(lang), Cam()
    btn, _, out = screen_point(BUTTON_PX)
    for f in range(-1, T["end"] + 1):
        a0, a1, a2, a3, y3, roll, side = poses(f)
        st.pose(f, a0, a1, a2, a3, y3, roll=roll, side=side)
        st.set_light(f, f / 260)
        # カメラ：止まらない。札の勢いと一緒に近づき、ボタンへ、そのまま画面へ
        g = max(f, 0)
        k = ease_io((g + 6) / (T["stop"] + 14), 1.7)
        k0 = ease_io(6 / (T["stop"] + 14), 1.7)
        k = (k - k0) / (1 - k0)
        mid = screen_point(1170)[0]          # 画面の真ん中。止まっているあいだは、ことばの下にスマホ全体が入る
        near = btn + Vector((0.128, -0.300, 0.112))
        loc = HERO_LOC.lerp(near, k)
        tgt = HERO_TGT.lerp(btn.lerp(mid, 0.90) + Vector((-0.006, 0, 0.0)), k)
        foc = lerp(HERO_FOC, (near - btn).length - 0.006, k)
        w = ease_io((g - T["stop"] - 11) / (T["press"] - T["stop"] - 3), 2.0)
        close = btn + Vector((0.074, -0.215, 0.088))
        loc, tgt = loc.lerp(close, w), tgt.lerp(btn.lerp(mid, 0.42), w)
        foc = lerp(foc, (close - btn).length, w)
        q = look(loc, tgt)
        stop = lerp(5.6, 5.0, k)
        if g > T["dive"]:
            floc, fp, fup, d = screen_cam(1170, 1080, c.tan)
            n = (g - T["dive"]) / (T["full"] - T["dive"])
            # いったん画面の正面へ回りながら少し下がり、加速して飛び込む
            m = 0.25 * ease_io(n, 1.6) + 0.75 * ease_in(n, 2.3)
            hump = 0.0
            loc = loc.lerp(floc, m) + out * hump
            q = q.slerp(look(floc, fp, fup), m)
            foc = lerp(foc, d + hump, m)
            stop = lerp(stop, 8, m)
        c.key(f, loc, q, foc, stop)

    def frame(f):
        p = f"{lib.ASSETS}/ui/a_{lang}/{min(f, T['end'] - 1):04d}.jpg"
        if os.path.exists(p):
            set_image(st.screen, p)
    return frame
