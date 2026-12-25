"""本編：4日目の札 → 倒れる波を追う → 上がると365日の渦（リール）→ 12/31 が「Vlogを作る」を押す → リールが回る。

コマ 0〜。時刻は T にまとめる（音と文字も同じ数字を使う：timeline.json に書き出す）。
"""
import json
import os

from cards import *  # noqa: F401,F403
import lib

FPS = 30
T = dict(
    pull=1,          # 全画面だと思っていた映像が、そのまま奥へ倒れはじめる（引く・倒れるを1つの動きに）
    tip=7,
    hit5=22,         # 5日目に当たる（曲の1拍目。以後は 15 コマ = 1拍）
    chase=28,
    rise=112,        # 波がカメラを追い越し、カメラが上へ抜ける（6拍）
    top=147,         # 渦の全体
    slow=205,        # 最後の3枚
    press=247,       # 12/31 が「Vlogを作る」を押す（15拍）
    wave=251,        # 1年分の絵が、渦を伝ってスマホへ流れこむ
    result=275,      # できた
    dive=277,        # 画面の動画へ
    full=307,        # 画面いっぱい（19拍）
    end=309,
)
LAST = DAYS - 1
R_IN = 0.124
GAP = 0.0262
PITCH = CW + 0.0085
PAD = 0.0108  # 付箋の束の高さ＝スマホの画面の高さ。最後の札はこの上に立ち、平らに倒れて画面に乗る
PHONE_AT = (0.0, 0.0)


# ホームの「Vlogを作る」の位置（画面の中心からの高さ、メートル）。UI は 1080×2340 で、ボタンの中心は y=BUTTON_PX
BUTTON_PX = 1558
BUTTON_Y = (0.5 - BUTTON_PX / 2340) * SCREEN_H
VIDEO = (138, 400, 804, 1429)  # できた動画の枠（画面の中の x, y, 幅, 高さ）


def layout():
    """渦の点（外→内）。内側の端は、なめらかに曲がって中心のスマホの左の縁へまっすぐ入る。間隔はどこも同じ"""
    b = PITCH / (2 * math.pi)
    end_a = math.radians(222)  # 渦が終わる場所（位置の角度）
    target = Vector((-(PHONE_W / 2) - 0.0035, BUTTON_Y, 0))

    def pos(k):  # k: 終わりから外へ向かって測った角度。時計回りに進む
        r = R_IN + b * k
        a = end_a + k
        return Vector((r * math.cos(a), r * math.sin(a), 0))

    # 終わりから外へ：スマホ → 曲線 → 渦
    p0 = pos(0)
    d0 = (pos(0) - pos(0.002)).normalized()
    dist = (target - p0).length * 1.25
    dense = []
    N = 400
    for i in range(N, 0, -1):
        t = i / N
        h00, h10 = 2 * t ** 3 - 3 * t * t + 1, t ** 3 - 2 * t * t + t
        h01, h11 = -2 * t ** 3 + 3 * t * t, t ** 3 - t * t
        dense.append(p0 * h00 + d0 * dist * h10 + target * h01 + Vector((1, 0, 0)) * dist * h11)
    dense += [pos(k * 0.004) for k in range(0, 16000)]
    out = [(dense[0], 0.0)]
    acc, last = 0.0, dense[0]
    for p in dense[1:]:
        step = (p - last).length
        while acc + step >= GAP and len(out) < DAYS:
            q = last.lerp(p, (GAP - acc) / step)
            d = last - p
            out.append((q, math.atan2(d.y, d.x)))
            last, step, acc = q, (p - q).length, 0.0
        acc += step
        last = p
        if len(out) >= DAYS:
            break
    out.reverse()
    return [(p.x, p.y, h) for p, h in out]


def front_curve():
    """コマ → 倒れている先頭（番号＋進み）。加速して、加速して、最後の3枚だけ1枚ずつ"""
    import bisect
    # (コマ, 1秒あたりの枚数)
    rate = [(T["tip"], 0.0), (T["tip"] + 1, 1.2), (T["hit5"], 3.2), (T["hit5"] + 30, 8), (T["hit5"] + 60, 15), (T["rise"], 30),
            (T["rise"] + 16, 72), (T["top"], 95), (T["slow"] - 28, 104), (T["slow"] - 13, 90), (T["slow"], 0)]
    xs = [r[0] for r in rate]

    def v(f):
        if f <= xs[0] or f >= xs[-1]:
            return 0.0
        i = bisect.bisect_right(xs, f) - 1
        t = (f - xs[i]) / (xs[i + 1] - xs[i])
        t = t * t * (3 - 2 * t)
        return lerp(rate[i][1], rate[i + 1][1], t)

    steps = 8
    acc, out = 0.0, {}
    for f in range(0, T["slow"] + 1):
        out[f] = acc
        for s in range(steps):
            acc += v(f + (s + 0.5) / steps) / FPS / steps
    total = out[T["slow"]]
    # 4日目（番号3）から 12/29 が倒れ終わる所（LAST-2）まで、ちょうどになるよう全体を合わせる。始めは変えずに後半で合わせる
    want = (LAST - 2) - 3
    for f in out:
        w = clamp((f - T["hit5"] - 40) / (T["slow"] - T["hit5"] - 40)) ** 2.0
        out[f] = 3 + out[f] * lerp(1.0, want / total, w)
    # 最後の3枚：12/29 → 12/30 → 12/31（1枚ずつ。最後はためてから倒れる）
    s, p = T["slow"], T["press"]
    for f in range(s, T["end"] + 40):
        if f < s + 12:
            out[f] = LAST - 2 + ease_in((f - s) / 12, 1.4)
        elif f < s + 24:
            out[f] = LAST - 1 + ease_in((f - s - 12) / 12, 1.4)
        else:
            out[f] = LAST + clamp((f - s - 24) / (p - s - 24))
    return out


def follow_curve(front):
    out, v = {}, 0.0
    cur = front[0]
    for f in range(0, T["end"] + 40):
        gap = front[f] - cur
        cur += min(gap, 0.44)
        out[f] = cur
    return out


def last_angle(u):
    """12/31：もたれられて少し傾き、戻りかけて、倒れる（u: 0→1）"""
    c = Dominoes(CH, CT, GAP).contact
    a = 0.55 * c * math.sin(math.pi * clamp(u / 0.52)) * math.exp(-1.2 * u) if u < 0.52 else 0.0
    b = ease_in((u - 0.42) / 0.58, 2.6) * math.pi / 2
    return max(a, b)


def build(lang):
    s = bpy.context.scene
    s.frame_start, s.frame_end = 0, T["end"]
    A = lib.ASSETS
    world_hdri("lythwood_room", 0.27, rot=2.2, sat=0.35, seen=1.3)
    desk = tex_mat("desk", "oak_veneer_03", 0.9, bright=1.14, sat=0.62, normal=0.35)
    box("desk", (3.2, 2.6, 0.03), desk, (0, 0, -0.015), 0.003)
    box("wall", (8, 0.05, 3), mat("wall", "#EDF1F5", rough=0.95, bump=0.12, bump_scale=70), (0, 1.32, 0.9), 0).visible_shadow = False
    props()

    # ---- 札
    white = mat("resin", "#F7F9FB", rough=0.38, coat=0.35, sss=0.15)
    body = body_mesh(white)
    pts = layout()
    D = Dominoes(CH, CT, GAP)
    reel = empty("reel")
    big = face_mat("faces", f"{A}/cards/photo.jpg", f"{A}/cards/blank.png")
    cards = []
    for i, (x, y, h) in enumerate(pts):
        o = bpy.data.objects.new(f"card{i}", body)
        o.location = (x, y, PAD if i >= LAST - 1 else 0)
        o.rotation_euler = (0, 0, h if i < LAST - 1 else 0)
        link(o, reel)
        near = i < 24 and os.path.exists(f"{A}/cards/b{i:03d}.png")
        if near:
            photo = f"{A}/cards/a{i:03d}_{lang}.jpg"
            if i == 3 and os.path.exists(f"{A}/ui/day4_{lang}.jpg"):  # 全画面の映像と同じ絵（文字は言語ごと）
                photo = f"{A}/ui/day4_{lang}.jpg"
            if i not in STUDIED or not os.path.exists(photo):
                photo = f"{A}/cards/b{i:03d}.png"
            m = face_mat(f"face{i}", photo, f"{A}/cards/b{i:03d}.png")
            uv = (0, 0, 1, 1)
        else:
            m, uv = big, cell(i)
        fo = bpy.data.objects.new(f"face{i}", face_mesh(i, m, uv))
        link(fo, o)
        lv = rnd(i * 7 + 2).random() * 0.6 + 0.4 * i / DAYS
        fo.color = (*srgb(BLUES[min(3, int(lv * 4))]), 1)
        fo["rv"], fo["pt"] = 0.0, 0.0
        cards.append((o, fo))

    x, y, _ = pts[LAST - 1]
    pad = mat("pad", "#BBD6EB", rough=0.8)
    slab("pad", 0.0475, 0.052, PAD, 0.0012, pad, (-(PHONE_W / 2) - 0.0030 - 0.0475 / 2, BUTTON_Y + 0.002, PAD / 2), 0.0003, segs=2)

    # ---- 倒れる動き
    front = front_curve()
    prev = {}
    hit = {}
    for f in range(-1, T["end"] + 2):
        fr = front.get(max(f, 0), LAST + 1)
        if fr >= LAST:
            u = clamp(fr - LAST)
            th = last_angle(u)
            ang = {LAST: th}
            nxt = th
            for k in range(LAST - 1, LAST - 60, -1):
                nxt = min(D.behind(max(nxt, 0)), math.pi / 2)
                if k == LAST - 2:  # 12/29 は、付箋の角で止まる
                    nxt = min(nxt, math.radians(42))
                nxt = max(nxt, prev.get(k, 0) - 0.02)
                ang[k] = nxt
        else:
            ang, _ = D.angles(fr, DAYS)
            ang = {k: v for k, v in ang.items() if k >= 3}
            if ang.get(LAST - 2, 0) > math.radians(42):
                nxt = ang[LAST - 2] = math.radians(42)
                for k in range(LAST - 3, LAST - 40, -1):
                    nxt = ang[k] = min(ang.get(k, 0), D.behind(nxt))
        rest = math.acos(CT / GAP)
        for k in set(ang) | set(prev):
            v = ang.get(k, rest)
            if k not in hit and v > 1e-4:   # 倒れはじめた時（まだ角度 0 の札を数えると、立っているうちから絵が出る）
                hit[k] = f
                if k not in prev:
                    cards[k][0].rotation_euler.y = 0
                    cards[k][0].keyframe_insert("rotation_euler", index=1, frame=f - 1)
            if k in prev and abs(prev[k] - v) < 1e-5:
                continue
            cards[k][0].rotation_euler.y = v
            cards[k][0].keyframe_insert("rotation_euler", index=1, frame=f)
        prev = {**{k: rest for k in prev}, **ang}
    for k in range(3):  # 1/1〜1/3 は、もう倒れている（白いまま）
        cards[k][0].rotation_euler.y = rest if k < 2 else 0
    for k in range(3):
        cards[k][0].hide_render = cards[k][1].hide_render = True

    # ---- 絵が浮かぶ・空色に染まる
    for k in range(3, DAYS):
        o, fo = cards[k]
        if k not in STUDIED:
            continue
        h0 = hit.get(k, 0) if k > 3 else -10
        lead = 1 if k > 40 else 4
        for f, v in ((h0 - lead, 0.0), (h0 + lead + 1, 1.0)) if k > 3 else ((0, 1.0),):
            fo["rv"] = v
            fo.keyframe_insert('["rv"]', frame=f)
        if k == 3:  # 全画面の映像と同じ明るさ → 朝の光の中の札
            for f, v in ((0, 0.58), (3, 0.58), (24, 0.06)):
                fo["ex"] = v
                fo.keyframe_insert('["ex"]', frame=f)
        p0 = h0 + 14 if k > 12 else h0 + 22 if k > 3 else 72
        if k > LAST - 5:  # 最後の数枚は、日付が読めるように染めない
            continue
        w0 = T["wave"] + 22 * (k / LAST) ** 0.62
        for f, v in ((p0, 0.0), (p0 + 14, 0.86), (w0, 0.86), (w0 + 4, 0.0)):
            fo["pt"] = v
            fo.keyframe_insert('["pt"]', frame=f)

    # ---- 中心のスマホ
    global SCREEN
    first = f"{A}/ui/c_{lang}/0000.jpg"
    SCREEN = image_mat("screen", first, emission=1.0, rough=0.05) if os.path.exists(first) \
        else mat("screen", "#F3F6F9", rough=0.05, emit="#F3F6F9", strength=0.9)
    ph = phone("ph", SCREEN, "#DCE3EA")
    ph.location = (*PHONE_AT, PHONE_D / 2 + 0.0022)

    # スマホが傾いて、札をするっと滑り落とし、浮き上がってカメラを向く
    last = cards[LAST][0]
    top = PHONE_D / 2 + 0.0008
    for f in range(T["press"] + 1, T["end"] + 2):
        z = PHONE_D / 2 + 0.0022 + rise_at(f)
        roll = -math.radians(30) * math.sin(math.pi * clamp((f - T["press"] - 6) / 22)) ** 1.2
        ph.location.z = z
        ph.rotation_euler = (0, roll, 0)
        ph.keyframe_insert("location", index=2, frame=f)
        ph.keyframe_insert("rotation_euler", index=1, frame=f)
        t = f - T["press"] - 9
        if t < 0:
            sl = 0.0
        else:
            sl = 0.00085 * t ** 2
        x0 = -PHONE_W / 2 - 0.0035 - sl
        p = Matrix.Rotation(roll, 3, "Y") @ Vector((x0, BUTTON_Y, top)) + Vector((0, 0, z))
        th = math.pi / 2 + roll
        if sl > 0.052:  # 画面から離れたら、下の札の上へ落ちる
            n = t - math.sqrt(0.052 / 0.00085)
            p.z = max(PAD + 0.014, p.z - 0.004 * n * n)
            th = lerp(th, math.pi / 2, clamp(n / 6))
            p.x = max(p.x, -0.110)
        last.location = p
        last.rotation_euler.y = th
        last.keyframe_insert("location", frame=f)
        last.keyframe_insert("rotation_euler", index=1, frame=f)

    lights()
    cam(pts, front)
    dump(front, hit)

    def frame(f):
        ui_frames(f, lang)
    return frame


def ui_frames(f, lang):
    d = f"{lib.ASSETS}/ui/c_{lang}"
    if os.path.isdir(d):
        n = max(0, min(f, T["end"]) - (T["press"] - 10))
        p = f"{d}/{n:04d}.jpg"
        if os.path.exists(p):
            set_image(SCREEN, p)


def props():
    """渦のまわり。真上から見たときに、机の上の1枚の絵になるように置く"""
    import study
    pg = study.page_mat("pg", "p3")
    n = study.open_notebook(pg)
    n.location, n.rotation_euler = (0.17, -0.60, 0), (0, 0, 0.16)
    pc = study.pencil()
    pc.location, pc.rotation_euler = (-0.12, -0.50, 0.0042), (math.pi / 2, 0, math.radians(62))
    pile = empty("pile", (-0.37, 0.80, 0))
    z = 0
    for i in range(5):
        r, t = study.closed_notebook(i + 1, z, pile)
        z += t + 0.0003
    pot = empty("pot", (0.39, 0.79, 0))
    for o in asset("potted_plant_04").values():
        if o.parent is None:
            o.parent = pot
    pot.scale = (0.85,) * 3
    er = mat("eraser", "#F7F8F9", rough=0.8)
    sl = mat("sleeve", DEEP, rough=0.45)
    e = empty("er", (-0.335, -0.47, 0.007))
    e.rotation_euler = (0, 0, 0.5)
    box("e1", (0.050, 0.022, 0.013), er, (0, 0, 0), 0.003, parent=e)
    box("e2", (0.032, 0.0225, 0.0135), sl, (-0.007, 0, 0), 0.0008, parent=e)
    mug = empty("mug", (-0.30, -0.63, 0))
    w = mat("mug_m", "#F6F7F8", rough=0.18, coat=0.5)
    cyl("mug_b", 0.041, 0.085, w, (0, 0, 0.0425), 0.004, mug)
    cyl("mug_in", 0.037, 0.002, mat("tea", "#6B4022", rough=0.05), (0, 0, 0.0842), 0, mug)
    tube("mug_h", [(0.040, 0, 0.066), (0.064, 0, 0.060), (0.064, 0, 0.030), (0.040, 0, 0.020)], 0.005, w, mug)


def sun_dir(f):
    """日の来る向き。追うカメラの斜め後ろから低く差し、追うあいだにゆっくり回る"""
    t = clamp(f / T["end"])
    a = lerp(357, 312, ease_io((f - 30) / (T["rise"] - 28), 1.4))   # 列が曲がるのに合わせて回り、札の面はいつも日なた
    a = lerp(a, 298, ease_io((f - T["rise"]) / (T["end"] - T["rise"]), 1.3))
    az, el = math.radians(a), math.radians(lerp(30, 41, t))
    return Vector((math.cos(az) * math.cos(el), math.sin(az) * math.cos(el), math.sin(el)))


LIFT = 0.16


def rise_at(f):
    return LIFT * ease_io((f - T["press"] - 6) / (T["full"] - T["press"] - 6), 2.0) if f > T["press"] + 6 else 0.0


def lights():
    sun = light("SUN", "sun", energy=3.0, color=(1.0, 0.94, 0.86), angle=math.radians(0.8))
    sun.rotation_mode = "QUATERNION"
    win = empty("win")
    fm = mat("frame", "#FFFFFF", rough=0.6)
    for x in (-0.55, 0.0, 0.55):
        box("bar", (0.040, 0.02, 3.4), fm, (x, 0, 0), 0.002, parent=win)
    for z in (-0.9, -0.3, 0.3, 0.9):
        box("bar", (3.4, 0.02, 0.030), fm, (0, 0, z), 0.002, parent=win)
    for o in win.children:
        o.visible_camera = o.visible_glossy = False
    for f in range(0, T["end"] + 1, 3):
        d = sun_dir(f)
        sun.rotation_quaternion = (-d).to_track_quat("-Z", "Y")
        sun.keyframe_insert("rotation_quaternion", frame=f)
        win.location = d * 2.6
        win.rotation_mode = "QUATERNION"
        win.rotation_quaternion = d.to_track_quat("Y", "Z")
        win.keyframe_insert("location", frame=f)
        win.keyframe_insert("rotation_quaternion", frame=f)


def path_at(pts, u):
    u = clamp(u, 0, len(pts) - 1.001)
    i = int(u)
    t = u - i
    a, b = pts[i], pts[i + 1]
    dh = (b[2] - a[2] + math.pi) % (2 * math.pi) - math.pi
    return Vector((lerp(a[0], b[0], t), lerp(a[1], b[1], t), 0)), a[2] + dh * t


def look(loc, target, up):
    """カメラの向き（up を指定できる）"""
    f = (target - loc).normalized()
    r = f.cross(up).normalized()
    u = r.cross(f)
    return Matrix((r, u, -f)).transposed().to_quaternion()


def cam(pts, front):
    c = camera(35, 4.0)
    c.rotation_mode = "QUATERNION"
    tan = 18 / 35
    p4, h4 = path_at(pts, 3)
    fw = Vector((math.cos(h4), math.sin(h4), 0))
    mid = p4 + Vector((0, 0, CH / 2)) - fw * CT
    d0 = (CH / 2) / tan  # 札の面がぴったり画面いっぱいになる距離
    follow = follow_curve(front)
    prevq = None
    for f in range(-1, T["end"] + 2):
        g = max(f, 0)
        fr = front.get(g, LAST)
        # A：札の面から引く
        k = clamp((g - T["pull"]) / 32)
        k = ease_out(k, 2.2) * ease_io(clamp(k * 3), 1.5)
        A_loc = mid - fw * lerp(d0, 0.124, k) + Vector((0, 0, lerp(0, 0.032, k))) + Vector((-fw.y, fw.x, 0)) * lerp(0, 0.020, k)
        A_tgt = mid + fw * lerp(0.0, 0.030, k) + Vector((0, 0, lerp(0, -0.004, k)))
        A_f = lerp(d0, (A_loc - mid).length, 1)
        # B：波の後ろを追う
        t = clamp((g - T["chase"] + 8) / (T["rise"] - T["chase"]))
        back = lerp(4.6, 7.4, t)
        fo = follow[g]
        at, h = path_at(pts, max(0, fo - back))
        ahead, h2 = path_at(pts, fo + lerp(0.6, 1.6, t) + 0.45 * (min(fr, fo + 14) - fo))
        side = Vector((-math.sin(h), math.cos(h), 0))   # 進む向きの左＝渦の外側
        B_loc = at + side * lerp(0.012, 0.034, t) + Vector((0, 0, lerp(0.092, 0.150, t)))
        B_tgt = ahead + Vector((0, 0, lerp(0.022, 0.004, t)))
        w = ease_io((g - T["tip"]) / 30, 2.0)
        loc = A_loc.lerp(B_loc, w)
        tgt = A_tgt.lerp(B_tgt, w)
        q1 = look(loc, tgt, Vector((0, 0, 1)))
        foc = lerp((loc - mid).length, (path_at(pts, min(fr, fo + 4))[0] + Vector((0, 0, 0.03)) - loc).length, w)
        # C：真上へ。速く動き出して、ゆっくり止まる。いつも渦を見ている
        drift = (g - T["top"]) / 60
        C_loc = Vector((0, -0.26 + 0.03 * drift, 1.54 - 0.11 * drift))
        roll = math.radians(lerp(9, -7, ease_io((g - T["rise"]) / (T["slow"] - T["rise"]), 1.4)))   # 見ているあいだも、ゆっくり回る
        north = Vector((math.sin(roll), math.cos(roll), 0))
        if g > T["rise"]:
            r = (g - T["rise"]) / (T["top"] + 22 - T["rise"])
            r = ease_out(r, 3.2) * ease_io(clamp(r * 6), 1.5)
            aim_k = ease_io(clamp((g - T["rise"]) / 26), 1.6)
            up = Vector((0, 0, 1)).lerp(north, ease_io(clamp((g - T["rise"]) / 34), 1.5))
            tgt2 = tgt.lerp(Vector((0, 0.015, 0)), aim_k)
            loc = loc.lerp(C_loc, r)
            q = look(loc, tgt2, up)
            foc = lerp(foc, (C_loc - Vector((0, 0, 0.02))).length, r)
        else:
            q = q1
        # D：中心のスマホへ降りる
        if g > T["slow"] - 14:
            btn = Vector((0, BUTTON_Y, PHONE_D + 0.004))
            m = ease_io((g - T["slow"] + 14) / (T["press"] - T["slow"] + 5), 2.4)   # 押す 9 コマ前には着いて、ボタンの字を読ませる
            D_loc = btn + Vector((-0.036, -0.092, 0.168))
            D_tgt = btn + Vector((-0.009, 0.004, 0.0))
            loc = loc.lerp(D_loc, m)
            q = q.slerp(look(D_loc, D_tgt, Vector((0, 1, 0))), m)
            foc = lerp(foc, (D_loc - btn).length, m)
        # E：押された勢いで少し引いて、リールが回るのを見てから、画面へ飛び込む
        if g > T["press"]:
            up = rise_at(g)
            vy = (0.5 - (VIDEO[1] + VIDEO[3] / 2) / 2340) * SCREEN_H
            sc = Vector((0, vy, PHONE_D + 0.0026 + up))
            m = ease_io((g - T["press"] - 3) / 27, 2.0)
            E_loc = Vector((0, -0.06, 1.02))
            E_q = look(E_loc, Vector((0, 0.004, 0)), Vector((0, 1, 0)))
            loc = loc.lerp(E_loc, m)
            q = q.slerp(E_q, m)
            foc = lerp(foc, (E_loc - sc).length, m)
            if g > T["dive"]:
                dd = (SCREEN_W * VIDEO[2] / 1080 / 2) / (tan * 9 / 16)  # 動画の枠がちょうど画面の幅になる距離
                n = clamp((g - T["dive"]) / (T["full"] - T["dive"]))
                n = 0.35 * n + 0.65 * ease_in(n, 2.4) if n < 1 else 1.0
                n *= ease_io(clamp((g - T["dive"]) / 8), 1.5)
                z = math.exp(lerp(math.log(max(0.02, loc.z - sc.z)), math.log(dd), n))
                k2 = ease_io(n, 1.6)
                loc = Vector((lerp(loc.x, 0, k2), lerp(loc.y, vy, k2), sc.z + z))
                q = q.slerp(look(sc + Vector((0, 0, dd)), sc, Vector((0, 1, 0))), k2)
                foc = z
        if prevq and prevq.dot(q) < 0:
            q.negate()
        prevq = q
        c.location, c.rotation_quaternion = loc, q
        c.keyframe_insert("location", frame=f)
        c.keyframe_insert("rotation_quaternion", frame=f)
        c.data.dof.focus_distance = max(0.02, foc)
        c.data.dof.keyframe_insert("focus_distance", frame=f)
        st = lerp(5.6, lerp(3.2, 5.0, t), w)
        st = lerp(st, 4.0, ease_io((g - T["rise"]) / 20)) if g > T["rise"] else st
        st = lerp(st, 9.0, ease_io((g - T["dive"]) / 20)) if g > T["dive"] else st
        if g < 12:
            st = lerp(22, st, g / 12)
        c.data.dof.aperture_fstop = st
        c.data.dof.keyframe_insert("aperture_fstop", frame=f)


def dump(front, hit):
    """音と文字の時刻合わせに使う数字"""
    p = os.environ.get("AD_DUMP")
    if p:
        json.dump(dict(T=T, front=front, hit=hit, rest=[i for i in range(DAYS) if i not in STUDIED]), open(p, "w"))
