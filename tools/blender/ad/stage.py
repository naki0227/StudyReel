"""冒頭と最後の舞台：朝の机に、「2027」の札・1/1・1/2・1/3・スタンドのスマホが一列に並ぶ。"""
import math
import os

from cards import *  # noqa: F401,F403
import lib

TILE, TILE_T = 0.066, 0.0125        # 「2027」／アイコンの札
G3 = 0.0400                         # 札の間隔
SEAT_TILT = math.radians(17)
BUTTON_PX = 2112                    # 録画ボタンの中心（1080×2340 の画面）
P3 = 0.0024                         # 1/3 の足元（y）
PHONE_X = 0.0135                    # 札の右上の角が、ちょうど録画ボタンに乗るように、スマホを右へずらす
P2, P1 = P3 - G3, P3 - 2 * G3
P0 = P1 - 0.046


def screen_point(px):
    """画面の上からの px → 机の座標（スマホの中心線の上）"""
    arm = Vector((PHONE_X, 0.022, 0.006))
    up = Vector((0, math.sin(SEAT_TILT), math.cos(SEAT_TILT)))
    out = Vector((0, -math.cos(SEAT_TILT), math.sin(SEAT_TILT)))
    along = 0.012 + SCREEN_H / 2 + 0.002 + (0.5 - px / 2340) * SCREEN_H
    return arm + up * along + out * (0.0025 + PHONE_D + 0.0006), up, out


def lean(h, d, t, th_next, H):
    """高さ h の札が、d だけ先にある（厚み t・高さ H・傾き th_next の）札にもたれるときの傾き"""
    b0 = (d - t * math.cos(th_next), t * math.sin(th_next))
    b1 = (b0[0] + H * math.sin(th_next), b0[1] + H * math.cos(th_next))

    def hits(a):
        p, q = (0.0, 0.0), (h * math.sin(a), h * math.cos(a))

        def side(u, v, w):
            return (v[0] - u[0]) * (w[1] - u[1]) - (v[1] - u[1]) * (w[0] - u[0])
        return side(p, q, b0) * side(p, q, b1) < 0 and side(b0, b1, p) * side(b0, b1, q) < 0

    lo, hi = 0.0, math.pi / 2
    n = 400
    for i in range(1, n + 1):
        a = hi * i / n
        if hits(a) or h * math.cos(a) < 0:
            hi = a
            break
        lo = a
    else:
        return math.pi / 2
    for _ in range(24):
        m = (lo + hi) / 2
        if hits(m):
            hi = m
        else:
            lo = m
    return lo


def tile_mesh(material):
    return body_mesh(material, TILE, TILE, TILE_T)


def decal(name, path, back):
    """札の面に貼る絵。back=True は後ろの面（手前のカメラから見える側）"""
    m = image_mat(name, path, emission=0.0, rough=0.35)
    if not back:  # アイコンは、日かげの向きでもくすませない
        p = lib._principled(m)
        m.node_tree.links.new(m.node_tree.nodes["img"].outputs["Color"], p.inputs["Emission Color"])
        p.inputs["Emission Strength"].default_value = 0.30
    me = bpy.data.meshes.new(name)
    k = 1 if back else 0.86                                      # アイコンは白い札の中に、そろった余白で収める
    pts = rounded_outline(TILE * k, TILE * k, 0.0152 * k, 16)
    x = -TILE_T - 0.00008 if back else 0.00008
    s = -1 if back else 1
    me.from_pydata([(x, s * px, py + TILE / 2) for px, py in pts], [], [tuple(range(len(pts)))])
    uv = me.uv_layers.new(name="UVMap")
    for lo in me.loops:
        px, py = pts[lo.vertex_index]
        uv.data[lo.index].uv = (px / (TILE * k) + 0.5, py / (TILE * k) + 0.5)
    me.update()
    if (me.polygons[0].normal.x > 0) == back:
        me.flip_normals()
    me.materials.append(m)
    return bpy.data.objects.new(name, me)


class Stage:
    def __init__(self, lang):
        A = lib.ASSETS
        self.lang = lang
        world_hdri("lythwood_room", 0.25, rot=2.2, sat=0.30)
        box("desk", (2.6, 1.5, 0.03), tex_mat("desk", "oak_veneer_03", 0.9, bright=1.14, sat=0.62, normal=0.35), (0, -0.10, -0.015), 0.003)
        box("wall", (5, 0.05, 3), mat("wall", "#EAF0F6", rough=0.95, bump=0.12, bump_scale=70), (0, 0.52, 0.9), 0).visible_shadow = False
        st, seat = stand(base_y=0.047)
        st.location.x = PHONE_X
        self.screen = image_mat("screen", f"{A}/ui/a_{lang}/0000.jpg", emission=1.0, rough=0.05) if os.path.exists(f"{A}/ui/a_{lang}/0000.jpg") \
            else mat("screen", "#D9E3EC", rough=0.05, emit="#D9E3EC", strength=0.8)
        self.phone = phone("ph", self.screen, "#DCE3EA")
        self.phone.parent = seat
        self.row = empty("row")
        self.row.rotation_euler = (0, 0, math.pi / 2)   # 札は +X へ倒れる → スマホ（+Y）へ
        white = mat("resin", "#F7F9FB", rough=0.38, coat=0.35, sss=0.15)
        body = body_mesh(white)
        self.cards = []
        for i, y in enumerate((P1, P2, P3)):
            o = bpy.data.objects.new(f"card{i}", body)
            o.location = (y, 0, 0)
            link(o, self.row)
            m = face_mat(f"face{i}", f"{A}/cards/b{i:03d}.png", f"{A}/cards/b{i:03d}.png")
            fo = bpy.data.objects.new(f"face{i}", face_mesh(i, m, (0, 0, 1, 1)))
            fo["rv"], fo["pt"] = 0.0, 0.0
            link(fo, o)
            self.cards.append(o)
        # 「2027」の札。裏はアプリのアイコン
        self.spin = empty("spin", (P0 - TILE_T / 2, 0, 0), self.row)
        self.tile = bpy.data.objects.new("tile", tile_mesh(mat("tile_m", "#F7F9FB", rough=0.3, coat=0.5)))
        self.tile.location = (TILE_T / 2, 0, 0)
        link(self.tile, self.spin)
        link(decal("d2027", f"{A}/pages/tile2027.png", True), self.tile)
        link(decal("dicon", f"{A}/pages/tileicon.png", False), self.tile)
        self.props()
        self.light()

    def props(self):
        import study
        pg = study.page_mat("pg", f"hero_{self.lang}")
        pg.node_tree.nodes["progress"].outputs[0].default_value = 0.0
        n = study.open_notebook(pg)
        n.location, n.rotation_euler = (-0.235, 0.060, 0), (0, 0, 0.30)
        pc = study.pencil()
        pc.location, pc.rotation_euler = (-0.075, -0.150, 0.0042), (math.pi / 2, 0, math.radians(-32))
        z, pile = 0, empty("pile", (0.190, 0.265, 0))
        pile.rotation_euler = (0, 0, -0.12)
        for i, c in enumerate((5, 0, 1, 2)):
            r, t = study.closed_notebook(c, z, pile)
            z += t + 0.0003
        pot = empty("pot", (-0.012, 0.330, 0))   # ことばの後ろに葉が来ない所
        for o in asset("potted_plant_04").values():
            if o.parent is None:
                o.parent = pot
        pot.scale = (0.95,) * 3
        er = mat("eraser", "#F7F8F9", rough=0.8)
        sl = mat("sleeve", DEEP, rough=0.45)
        e = empty("er", (-0.070, -0.045, 0.0068))
        e.rotation_euler = (0, 0, 0.6)
        box("e1", (0.044, 0.020, 0.012), er, (0, 0, 0), 0.003, parent=e)
        box("e2", (0.028, 0.0205, 0.0125), sl, (-0.007, 0, 0), 0.0008, parent=e)
        mug = empty("mug", (-0.235, 0.300, 0))
        w = mat("mug_m", "#F6F7F8", rough=0.18, coat=0.5)
        cyl("mug_b", 0.038, 0.082, w, (0, 0, 0.041), 0.004, mug)
        cyl("mug_in", 0.034, 0.002, mat("tea", "#6B4022", rough=0.05), (0, 0, 0.0812), 0, mug)
        tube("mug_h", [(0.037, 0, 0.064), (0.060, 0, 0.058), (0.060, 0, 0.028), (0.037, 0, 0.020)], 0.0046, w, mug)

    def light(self):
        sun = light("SUN", "sun", energy=2.9, color=(1.0, 0.94, 0.86), angle=math.radians(0.8))
        sun.rotation_mode = "QUATERNION"
        win = empty("win")
        win.rotation_mode = "QUATERNION"
        fm = mat("frame", "#FFFFFF", rough=0.6)
        for x in (-0.42, 0.0, 0.42):
            box("bar", (0.030, 0.02, 2.4), fm, (x, 0, 0), 0.002, parent=win)
        for z in (-0.6, -0.18, 0.24, 0.66):
            box("bar", (2.4, 0.02, 0.022), fm, (0, 0, z), 0.002, parent=win)
        for o in win.children:
            o.visible_camera = o.visible_glossy = False
        self.sun, self.win = sun, win

    def set_light(self, f, t):
        """朝の光。左の手前から低く差して、ゆっくり動く"""
        az, el = math.radians(lerp(212, 200, t)), math.radians(lerp(31, 35, t))
        d = Vector((math.cos(az) * math.cos(el), math.sin(az) * math.cos(el), math.sin(el)))
        self.sun.rotation_quaternion = (-d).to_track_quat("-Z", "Y")
        self.win.rotation_quaternion = d.to_track_quat("Y", "Z")
        self.win.location = d * 1.6 + Vector((0.02, 0, 0))
        self.sun.keyframe_insert("rotation_quaternion", frame=f)
        self.win.keyframe_insert("rotation_quaternion", frame=f)
        self.win.keyframe_insert("location", frame=f)

    def pose(self, f, tile, a1, a2, a3, p3=P3, turn=0.0, lift=0.0, roll=0.0, side=0.0):
        self.tile.rotation_euler.y = tile
        self.tile.keyframe_insert("rotation_euler", index=1, frame=f)
        self.spin.rotation_euler.z = turn
        self.spin.keyframe_insert("rotation_euler", index=2, frame=f)
        self.spin.location.z = lift
        self.spin.keyframe_insert("location", index=2, frame=f)
        for o, a in zip(self.cards, (a1, a2, a3)):
            o.rotation_euler.y = a
            o.keyframe_insert("rotation_euler", index=1, frame=f)
        # 1/3 だけは、斜めに引っかかって止まる（roll：札の面の中での傾き。side：左へのずれ）
        o = self.cards[2]
        o.location = (p3, side, CW / 2 * abs(math.sin(roll)) * math.cos(a3))
        o.keyframe_insert("location", frame=f)
        o.rotation_euler.x = roll
        o.keyframe_insert("rotation_euler", index=0, frame=f)


def slide(z):
    """1/3 の上の角が画面の高さ z に触れているときの（足元 y, 傾き）"""
    p, up, _ = screen_point(1170)
    y = p.y + (z - p.z) * up.y / up.z
    return y - math.sqrt(CH * CH - z * z), math.acos(clamp(z / CH))


def look(loc, target, up=Vector((0, 0, 1))):
    f = (target - loc).normalized()
    r = f.cross(up).normalized()
    return Matrix((r, r.cross(f), -f)).transposed().to_quaternion()


# 最初（＝最後）のカメラ
# 冒頭の構え。ことば（縦 230〜580px）の下に、スマホの上端と「2027」が収まる
HERO_LOC = Vector((0.213, -0.386, 0.196))
HERO_TGT = Vector((0.013, -0.050, 0.092))
HERO_FOC = 0.367


def screen_cam(px_y, width_px, tan):
    """画面の px_y を中心に、width_px がちょうど画角の幅になる位置"""
    p, up, out = screen_point(px_y)
    d = (SCREEN_W * width_px / 1080 / 2) / (tan * 9 / 16)
    return p + out * d, p, up, d


class Cam:
    def __init__(self):
        self.o = camera(35, 2.8)
        self.o.rotation_mode = "QUATERNION"
        self.prev = None
        self.tan = 18 / 35

    def key(self, f, loc, q, foc, stop):
        if self.prev and self.prev.dot(q) < 0:
            q.negate()
        self.prev = q.copy()
        self.o.location, self.o.rotation_quaternion = loc, q
        self.o.keyframe_insert("location", frame=f)
        self.o.keyframe_insert("rotation_quaternion", frame=f)
        d = self.o.data.dof
        d.focus_distance, d.aperture_fstop = max(0.01, foc), stop
        d.keyframe_insert("focus_distance", frame=f)
        d.keyframe_insert("aperture_fstop", frame=f)
