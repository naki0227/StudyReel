"""スマホが撮っている「勉強机」。録画の画面・ドミノの札の絵・Vlog の中身を、全部この1つの机から描く。

人は出さない。手元のタイムラプスのように、鉛筆が走って文字が増え、光が動き、ノートが積み上がる。
"""
import json
import math

import bpy
from lib import *  # noqa: F401,F403
import lib

COVERS = ["#9EC3E2", "#F1F4F7", "#5E8FBA", "#E8D9C3", "#C9DDEE", "#2E3A46", "#F1F4F7", "#9EC3E2", "#E9B9A6", "#5E8FBA",
          "#F1F4F7", "#C9DDEE", "#9EC3E2", "#E8D9C3"]
NB_W, NB_H = 0.300, 0.212


def page_mat(name, stem):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    p = lib._principled(m)

    def img(node, kind, data):
        n = nt.nodes.new("ShaderNodeTexImage")
        n.name = node
        n.image = bpy.data.images.load(f"{lib.ASSETS}/pages/{stem}_{kind}.png", check_existing=True)
        n.extension = "CLIP"
        if data:
            n.image.colorspace_settings.name = "Non-Color"
            n.interpolation = "Closest"
        return n

    ink, order = img("ink", "ink", False), img("order", "order", True)
    prog = nt.nodes.new("ShaderNodeValue")
    prog.name = "progress"
    prog.outputs[0].default_value = 1.1
    less = nt.nodes.new("ShaderNodeMath")
    less.operation = "LESS_THAN"
    nt.links.new(order.outputs["Color"], less.inputs[0])
    nt.links.new(prog.outputs[0], less.inputs[1])
    mul = nt.nodes.new("ShaderNodeMath")
    mul.operation = "MULTIPLY"
    nt.links.new(ink.outputs["Alpha"], mul.inputs[0])
    nt.links.new(less.outputs[0], mul.inputs[1])
    # 薄い罫線
    co = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(co.outputs["UV"], sep.inputs[0])
    mod = nt.nodes.new("ShaderNodeMath")
    mod.operation = "PINGPONG"
    mod.inputs[1].default_value = 0.5
    sc = nt.nodes.new("ShaderNodeMath")
    sc.operation = "MULTIPLY"
    sc.inputs[1].default_value = 990 / 31.5
    nt.links.new(sep.outputs["Y"], sc.inputs[0])
    nt.links.new(sc.outputs[0], mod.inputs[0])
    ln = nt.nodes.new("ShaderNodeMath")
    ln.operation = "LESS_THAN"
    ln.inputs[1].default_value = 0.022
    nt.links.new(mod.outputs[0], ln.inputs[0])
    base = nt.nodes.new("ShaderNodeMixRGB")
    base.inputs[1].default_value = (*srgb("#FBFAF5"), 1)
    base.inputs[2].default_value = (*srgb("#CFDDE9"), 1)
    nt.links.new(ln.outputs[0], base.inputs[0])
    mx = nt.nodes.new("ShaderNodeMixRGB")
    nt.links.new(mul.outputs[0], mx.inputs[0])
    nt.links.new(base.outputs[0], mx.inputs[1])
    nt.links.new(ink.outputs["Color"], mx.inputs[2])
    nt.links.new(mx.outputs[0], p.inputs["Base Color"])
    p.inputs["Roughness"].default_value = 0.85
    return m


def open_notebook(material, parent=None):
    """開いたノート。のどに向かって少し沈む紙の丸み"""
    import bmesh
    root = empty("note", parent=parent)
    paper = mat("note_edge", "#EDEAE2", rough=0.9)
    cover = mat("note_cover", SKY, rough=0.6, bump=0.08, bump_scale=900)
    box("note_cov", (NB_W + 0.006, NB_H + 0.006, 0.0018), cover, (0, 0, 0.0009), 0.0007, parent=root)
    bm = bmesh.new()
    nx, ny = 60, 2
    uv = bm.loops.layers.uv.new("UVMap")
    grid = []
    for i in range(nx + 1):
        u = i / nx
        x = (u - 0.5) * NB_W
        k = abs(x) / (NB_W / 2)
        z = 0.0030 + 0.0062 * (1 - math.exp(-k * 11)) * (1 - 0.35 * k * k)
        grid.append([bm.verts.new((x, (j / ny - 0.5) * NB_H, z)) for j in range(ny + 1)])
    for i in range(nx):
        for j in range(ny):
            f = bm.faces.new((grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]))
            f.smooth = True
            for lo, (a, b) in zip(f.loops, ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))):
                lo[uv].uv = (a / nx, b / ny)
    me = bpy.data.meshes.new("note_page")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("note_page", me)
    me.materials.append(material)
    link(o, root)
    for s in (-1, 1):  # 紙の厚み
        box("note_block", (NB_W / 2 - 0.006, NB_H - 0.001, 0.0046), paper, (s * NB_W / 4 + s * 0.001, 0, 0.0040), 0.0004, parent=root)
    return root


def pencil(color=SKY, length=0.165):
    """六角の鉛筆。先が原点、+Z に伸びる"""
    root = empty("pencil")
    body = mat("pc_body", color, rough=0.3, coat=0.6)
    wood = mat("pc_wood", "#E6C79C", rough=0.7)
    lead = mat("pc_lead", "#33363C", rough=0.4)
    tin = mat("pc_tin", "#D5DAE0", rough=0.25, metallic=1)
    rub = mat("pc_rub", "#F7F7F5", rough=0.8)
    r = 0.0037
    cyl("lead", 0.0002, 0.005, lead, (0, 0, 0.0025), parent=root, verts=16, r2=0.0010)
    cyl("wood", 0.0009, 0.014, wood, (0, 0, 0.0115), parent=root, verts=24, r2=r * 0.98)
    c = cyl("body", r, length - 0.036, body, (0, 0, 0.018 + (length - 0.036) / 2), bevel=0.0003, parent=root, verts=6)
    for p in c.data.polygons:
        p.use_smooth = False
    cyl("tin", r * 1.02, 0.010, tin, (0, 0, length - 0.013), 0.0003, root, verts=32)
    cyl("rub", r * 0.95, 0.009, rub, (0, 0, length - 0.0045), 0.0012, root, verts=32)
    return root


def closed_notebook(i, z, parent=None):
    rng = rnd(100 + i)
    c = COVERS[i % len(COVERS)]
    cov = mat(f"nbc{i}", c, rough=0.55, bump=0.06, bump_scale=1200)
    pap = bpy.data.materials.get("nb_paper") or mat("nb_paper", "#F2EFE8", rough=0.95)
    r = empty(f"nb{i}", (rng.uniform(-0.004, 0.004), rng.uniform(-0.004, 0.004), z), parent)
    r.rotation_euler = (0, 0, rng.uniform(-0.09, 0.09))
    t = 0.0085
    box("c1", (0.150, 0.212, 0.0008), cov, (0, 0, 0.0004), 0.0003, parent=r)
    box("c2", (0.150, 0.212, 0.0008), cov, (0, 0, t - 0.0004), 0.0003, parent=r)
    box("sp", (0.0012, 0.212, t), cov, (-0.0746, 0, t / 2), 0.0004, parent=r)
    box("pp", (0.146, 0.207, t - 0.0016), pap, (0.001, 0, t / 2), 0.0002, parent=r)
    return r, t


class Study:
    def __init__(self, stem="hero_ja", hdri=0.55):
        self.stem = stem
        world_hdri("lythwood_room", hdri, rot=2.2, sat=0.35)
        self.bg = bpy.context.scene.world.node_tree.nodes["Background"]
        box("desk", (1.8, 0.80, 0.03), tex_mat("desk", "oak_veneer_03", 1.1, bright=1.14, sat=0.62, normal=0.35), (0, 0.02, -0.015), 0.003)
        box("wall", (4, 0.05, 3), mat("wall", "#EAF0F6", rough=0.95, bump=0.12, bump_scale=70), (0, 0.46, 0.8), 0)
        self.page = page_mat("page", stem)
        self.note = open_notebook(self.page)
        self.note.location = (0.0, -0.045, 0)
        self.pen = pencil()
        self.pen.rotation_mode = "XYZ"
        self.path = json.load(open(f"{lib.ASSETS}/pages/{stem}_path.json"))
        # 積み上がるノート（左の奥）
        self.pile = empty("pile", (-0.150, 0.205, 0))
        self.nbs, z = [], 0
        for i in range(14):
            r, t = closed_notebook(i, z, self.pile)
            self.nbs.append(r)
            z += t + 0.0003
        # 育つ鉢植え
        self.plant = asset("potted_plant_04")
        self.pot = empty("pot", (0.150, 0.215, 0))
        for o in self.plant.values():
            if o.parent is None:
                o.parent = self.pot
        self.pot.scale = (0.72,) * 3
        self.leaf = self.plant["potted_plant_04_plant"]
        # 飲み物（季節で替わる）
        self.mug = empty("mug", (0.205, 0.070, 0))
        white = mat("mug_m", "#F6F7F8", rough=0.18, coat=0.5)
        cyl("mug_b", 0.034, 0.078, white, (0, 0, 0.039), 0.004, self.mug)
        cyl("mug_in", 0.0305, 0.002, mat("tea", "#7A4A26", rough=0.08), (0, 0, 0.0772), 0, self.mug)
        tube("mug_h", [(0.033, 0, 0.062), (0.055, 0, 0.056), (0.055, 0, 0.026), (0.033, 0, 0.018)], 0.0042, white, self.mug)
        self.glass = empty("glass", (0.205, 0.070, 0))
        g = mat("glass_m", "#FFFFFF", rough=0.0, trans=1.0, ior=1.45)
        cyl("gl_o", 0.029, 0.105, g, (0, 0, 0.0525), 0.002, self.glass, r2=0.033)
        cyl("gl_tea", 0.0268, 0.078, mat("mugi", "#C47A2C", rough=0.02, trans=0.85, ior=1.33), (0, 0, 0.044), 0.001, self.glass, r2=0.0295)
        for k, (x, y, a) in enumerate(((-0.010, 0.004, 0.3), (0.011, -0.006, 1.0), (0.001, 0.012, 2.0))):
            box("ice", (0.019, 0.019, 0.019), g, (x, y, 0.080 + 0.003 * k), 0.003, parent=self.glass, rot=(0.3 * a, 0.2, a))
        # 花びら・落ち葉
        self.petals = empty("petals")
        pm = mat("petal", "#F6CBD4", rough=0.6, sss=0.3)
        rng = rnd(5)
        for k in range(9):
            q = face("petal", 0.013, 0.017, 0.0055, pm, (rng.uniform(-0.19, 0.17), rng.uniform(-0.15, 0.15), 0.0105 if k % 2 else 0.012), self.petals, 5)
            q.rotation_euler = (rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), rng.uniform(0, 6))
        self.leaves = empty("leaves")
        for k, (x, y, c, a) in enumerate(((0.125, -0.125, "#D9793A", 0.4), (-0.185, 0.045, "#E0A63C", 2.0), (0.075, 0.115, "#C8553A", 4.0))):
            self._leaf(x, y, c, a)
        # 光：窓の桟を通る日差し
        self.sun = light("SUN", "sun", energy=5.5, angle=math.radians(0.9))
        self.sun.rotation_mode = "XYZ"
        self.lamp = light("SPOT", "lamp", (0.30, 0.10, 0.42), 0, srgb("#FFD9A8"), 0.03, look=(0.0, -0.02, 0))
        self.lamp.data.spot_size = math.radians(80)
        self.lamp.data.spot_blend = 0.8
        fm = mat("frame", "#FFFFFF", rough=0.6)
        self.window = empty("window")
        for x in (-0.36, 0.0, 0.36):
            box("bar", (0.030, 0.02, 1.6), fm, (x, 0, 0), 0.002, parent=self.window)
        for z in (-0.5, -0.1, 0.3):
            box("bar", (1.5, 0.02, 0.022), fm, (0, 0, z), 0.002, parent=self.window)
        for s, x in ((1, 0.9), (1, -0.9)):
            box("side", (1.0, 0.02, 2.4), fm, (x, 0, 0), 0, parent=self.window)
        self.window.visible_camera = False
        for o in self.window.children:
            o.visible_camera = False
            o.visible_glossy = False
        self.cam = camera(34, 5.6)
        self.cam.location = (0.010, -0.345, 0.440)
        aim(self.cam, (0.002, 0.004, 0.010))
        self.cam.data.dof.focus_distance = 0.56

    def _leaf(self, x, y, c, a):
        pts = [(0, 0.030), (0.006, 0.013), (0.021, 0.014), (0.012, 0.002), (0.016, -0.010), (0.003, -0.007)]
        full = pts + [(-px, py) for px, py in reversed(pts[1:])]
        me = bpy.data.meshes.new("leaf")
        me.from_pydata([(px, py, 0.004 * math.sin(px * 160)) for px, py in full] + [(0, 0, 0.002)], [],
                       [(i, (i + 1) % len(full), len(full)) for i in range(len(full))])
        o = bpy.data.objects.new("leaf", me)
        me.materials.append(mat("leaf_m", c, rough=0.6, sss=0.2))
        o.location, o.rotation_euler = (x, y, 0.012), (0.1, 0.06, a)
        link(o, self.leaves)

    def pen_at(self, p):
        """書き進み p（0〜1）のときの鉛筆の先（ノートの上の座標）"""
        for x0, x1, y, a, b in self.path:
            if p <= b:
                t = clamp((p - a) / (b - a)) if b > a else 1
                u, v = lerp(x0, x1, t), y
                break
        else:
            x0, x1, y, a, b = self.path[-1]
            u, v = x1, y
        return (u - 0.5) * NB_W + self.note.location.x, (v - 0.5) * NB_H + self.note.location.y

    def light_at(self, hour, season=0.0):
        """hour 6〜21。窓は左の手前上。暗くしない（夕方も明るい琥珀色まで）"""
        t = clamp((hour - 7) / 11)
        az = lerp(-72, 20, t)
        el = 28 + 22 * math.sin(math.pi * clamp(t))
        warm = clamp(abs(t - 0.45) / 0.55) ** 2
        col = [lerp(a, b, warm) for a, b in zip((1.0, 0.965, 0.915), (1.0, 0.74, 0.48))]
        eve = clamp((hour - 17.5) / 2)
        return az, el, col, 3.25 * (1 - 0.72 * eve), eve

    def set(self, f, day=3, hour=9, write=1.0, jitter=0.0, pen=True, key=True):
        rng = rnd(int(day) * 7 + 3)
        n = clamp(int(day / 26), 0, 13)
        frac = day / 26 - n
        for i, nb in enumerate(self.nbs):
            on = i <= n
            nb.scale = (1, 1, 1) if on else (0.0001,) * 3
            if key:
                nb.keyframe_insert("scale", frame=f - 0.49)
                nb.keyframe_insert("scale", frame=f + 0.49)
        g = lerp(0.42, 1.12, clamp(day / 364) ** 0.8)
        self.leaf.scale = (g, g, g)
        month = day / 30.4
        self.mug.scale = (1,) * 3 if not 4.6 <= month < 8.7 else (0.0001,) * 3
        self.glass.scale = (1,) * 3 if 4.6 <= month < 8.7 else (0.0001,) * 3
        self.petals.scale = (1,) * 3 if 2.7 <= month < 3.9 else (0.0001,) * 3
        self.leaves.scale = (1,) * 3 if 9.2 <= month < 11.3 else (0.0001,) * 3
        az, el, col, e, eve = self.light_at(hour)
        d = Vector((math.sin(math.radians(az)) * math.cos(math.radians(el)), -math.cos(math.radians(az)) * math.cos(math.radians(el)),
                    math.sin(math.radians(el))))
        self.sun.rotation_mode = "QUATERNION"
        self.sun.rotation_quaternion = (-d).to_track_quat("-Z", "Y")
        self.window.location = d * 0.95 + Vector((0, 0.03, 0.05))
        self.window.rotation_euler = (0, 0, math.radians(az))
        self.sun.data.energy, self.sun.data.color = e, col
        self.lamp.data.energy = 7 * eve
        self.bg.inputs[1].default_value = lerp(0.27, 0.22, eve)
        self.page.node_tree.nodes["progress"].outputs[0].default_value = write if write < 1 else 1.5
        x, y = self.pen_at(clamp(write))
        wig = 0.0022 * math.sin(f * 2.4) if write < 1 else 0
        self.pen.location = (x + 0.001, y + wig, 0.0105)
        self.pen.rotation_mode = "QUATERNION"
        lean = Vector((0.52 + 0.05 * math.sin(f * 1.7), -0.60 + 0.04 * math.sin(f * 1.3), 0.62))
        self.pen.rotation_quaternion = lean.to_track_quat("Z", "Y")
        if not pen or write >= 1:
            self.pen.location = (-0.01 + rng.uniform(-0.02, 0.02), -0.128, 0.0125)
            a = math.radians(8 + rng.uniform(-14, 14))
            self.pen.rotation_quaternion = Vector((math.cos(a), math.sin(a), 0)).to_track_quat("Z", "Y")
        if key:
            for o, ps in ((self.pen, ("location", "rotation_quaternion")), (self.sun, ("rotation_quaternion",)), (self.leaf, ("scale",)),
                          (self.window, ("location", "rotation_euler"))):
                for p in ps:
                    o.keyframe_insert(p, frame=f)

    def book(self, stem):
        if stem == self.stem:
            return
        self.stem = stem
        for k in ("ink", "order"):
            n = self.page.node_tree.nodes[k]
            n.image = bpy.data.images.load(f"{lib.ASSETS}/pages/{stem}_{k}.png", check_existing=True)
            if k == "order":
                n.image.colorspace_settings.name = "Non-Color"
        self.path = json.load(open(f"{lib.ASSETS}/pages/{stem}_path.json"))
