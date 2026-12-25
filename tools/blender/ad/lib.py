"""広告の 3D の部品（素材・スマホ・文房具・光）。単位はメートル。"""
import math
import os
import random

import bpy  # bmesh より先に読む
import bmesh
from mathutils import Matrix, Vector

ASSETS = os.environ.get("AD_ASSETS", os.path.join(os.path.dirname(__file__), "assets"))


# ---------------------------------------------------------------- 色・動き
def srgb(h):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c)


PAPER, INK, SKY, DEEP, RED = "#F3F6F9", "#2E3A46", "#9EC3E2", "#5E8FBA", "#FF3B30"


def clamp(x, a=0.0, b=1.0):
    return max(a, min(b, x))


def lerp(a, b, t):
    return a + (b - a) * t


def ramp(t, a, b):
    return clamp((t - a) / (b - a)) if b != a else float(t >= b)


def ease_in(t, p=3):
    return clamp(t) ** p


def ease_out(t, p=3):
    return 1 - (1 - clamp(t)) ** p


def ease_io(t, p=3):
    t = clamp(t)
    return 0.5 * (2 * t) ** p if t < 0.5 else 1 - 0.5 * (2 - 2 * t) ** p


def spring(t, freq=3.2, damp=0.55):
    """t 秒後のばね（0→1）。damp<1 で少し行き過ぎて戻る"""
    if t <= 0:
        return 0.0
    w = 2 * math.pi * freq
    if damp >= 1:
        return 1 - math.exp(-w * t) * (1 + w * t)
    wd = w * math.sqrt(1 - damp * damp)
    return 1 - math.exp(-damp * w * t) * (math.cos(wd * t) + damp * w / wd * math.sin(wd * t))


# ---------------------------------------------------------------- 描画の設定
def setup(samples=64, percent=100, fps=30):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    s.cycles.device = "CPU"
    s.cycles.samples = samples
    s.cycles.use_adaptive_sampling = True
    s.cycles.adaptive_threshold = 0.02
    s.cycles.use_denoising = True
    s.cycles.denoiser = "OPENIMAGEDENOISE"
    s.cycles.denoising_input_passes = "RGB_ALBEDO_NORMAL"
    s.cycles.max_bounces = 8
    s.cycles.diffuse_bounces = 4
    s.cycles.glossy_bounces = 4
    s.cycles.transmission_bounces = 6
    s.cycles.sample_clamp_indirect = 6
    s.cycles.caustics_reflective = False
    s.cycles.caustics_refractive = False
    s.cycles.use_animated_seed = True
    s.render.use_persistent_data = True
    s.render.resolution_x, s.render.resolution_y = 1080, 1920
    s.render.resolution_percentage = percent
    s.render.fps = fps
    s.render.use_motion_blur = True
    s.render.motion_blur_shutter = 0.5
    s.render.image_settings.file_format = "PNG"
    s.render.image_settings.color_depth = "8"
    s.render.dither_intensity = 1.0
    try:
        s.view_settings.view_transform = "Khronos PBR Neutral"
    except TypeError:
        s.view_settings.view_transform = "Standard"
    return s


# ---------------------------------------------------------------- 素材
def _principled(m):
    return next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")


def mat(name, color="#ffffff", rough=0.5, metallic=0.0, coat=0.0, sss=0.0, emit=None, strength=0.0, bump=0.0,
        bump_scale=400.0, alpha=None, sheen=0.0, trans=0.0, ior=1.45):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = _principled(m)
    p.inputs["Base Color"].default_value = (*(srgb(color) if isinstance(color, str) else color), 1)
    p.inputs["Roughness"].default_value = rough
    p.inputs["Metallic"].default_value = metallic
    p.inputs["Coat Weight"].default_value = coat
    p.inputs["Coat Roughness"].default_value = 0.08
    p.inputs["IOR"].default_value = ior
    if sheen:
        p.inputs["Sheen Weight"].default_value = sheen
    if trans:
        p.inputs["Transmission Weight"].default_value = trans
    if sss:
        p.inputs["Subsurface Weight"].default_value = sss
        p.inputs["Subsurface Radius"].default_value = (0.6, 0.5, 0.4)
        p.inputs["Subsurface Scale"].default_value = 0.004
    if emit:
        p.inputs["Emission Color"].default_value = (*srgb(emit), 1)
        p.inputs["Emission Strength"].default_value = strength
    if bump:
        nt = m.node_tree
        n = nt.nodes.new("ShaderNodeTexNoise")
        n.inputs["Scale"].default_value = bump_scale
        n.inputs["Detail"].default_value = 4
        c = nt.nodes.new("ShaderNodeTexCoord")
        b = nt.nodes.new("ShaderNodeBump")
        b.inputs["Strength"].default_value = bump
        b.inputs["Distance"].default_value = 0.0006
        nt.links.new(c.outputs["Object"], n.inputs["Vector"])
        nt.links.new(n.outputs["Fac"], b.inputs["Height"])
        nt.links.new(b.outputs["Normal"], p.inputs["Normal"])
    return m


def tex_mat(name, asset, scale=1.0, tint=None, tint_amount=0.0, rough_mul=1.0, bright=1.0, sat=1.0, normal=0.5,
            rot=0.0, coat=0.0):
    """Poly Haven の素材を、物の座標（1m = 1/scale 枚）で貼る"""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    p = _principled(m)
    co = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (scale, scale, scale)
    mp.inputs["Rotation"].default_value = (0, 0, rot)
    nt.links.new(co.outputs["Object"], mp.inputs["Vector"])

    def img(kind, data):
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = bpy.data.images.load(f"{ASSETS}/tex/{asset}_{kind}.jpg", check_existing=True)
        n.projection = "BOX"
        n.projection_blend = 0.1
        if data:
            n.image.colorspace_settings.name = "Non-Color"
        nt.links.new(mp.outputs["Vector"], n.inputs["Vector"])
        return n

    d = img("diff", False)
    hsv = nt.nodes.new("ShaderNodeHueSaturation")
    hsv.inputs["Saturation"].default_value = sat
    hsv.inputs["Value"].default_value = bright
    nt.links.new(d.outputs["Color"], hsv.inputs["Color"])
    last = hsv.outputs["Color"]
    if tint:
        mx = nt.nodes.new("ShaderNodeMixRGB")
        mx.blend_type = "MIX"
        mx.inputs[0].default_value = tint_amount
        mx.inputs[2].default_value = (*srgb(tint), 1)
        nt.links.new(last, mx.inputs[1])
        last = mx.outputs[0]
    nt.links.new(last, p.inputs["Base Color"])
    r = img("rough", True)
    mul = nt.nodes.new("ShaderNodeMath")
    mul.operation = "MULTIPLY"
    mul.inputs[1].default_value = rough_mul
    nt.links.new(r.outputs["Color"], mul.inputs[0])
    nt.links.new(mul.outputs[0], p.inputs["Roughness"])
    n = img("nor", True)
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nm.inputs["Strength"].default_value = normal
    nt.links.new(n.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], p.inputs["Normal"])
    p.inputs["Coat Weight"].default_value = coat
    return m


# ---------------------------------------------------------------- 形
def link(obj, parent=None):
    bpy.context.scene.collection.objects.link(obj)
    if parent:
        obj.parent = parent
    return obj


def empty(name, loc=(0, 0, 0), parent=None):
    o = bpy.data.objects.new(name, None)
    o.location = loc
    return link(o, parent)


def smooth(obj, angle=35):
    for p in obj.data.polygons:
        p.use_smooth = True
    try:
        obj.data.set_sharp_from_angle(angle=math.radians(angle))
    except AttributeError:
        pass
    return obj


def box(name, size, material, loc=(0, 0, 0), bevel=0.001, segs=3, parent=None, rot=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    bmesh.ops.scale(bm, vec=size, verts=bm.verts)
    if bevel:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=segs, profile=0.5, affect="EDGES")
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    o.data.materials.append(material)
    o.location, o.rotation_euler = loc, rot
    link(o, parent)
    return smooth(o)


def rounded_outline(w, h, r, n=14):
    pts = []
    for cx, cy, a0 in ((w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90), (-w / 2 + r, -h / 2 + r, 180),
                       (w / 2 - r, -h / 2 + r, 270)):
        for i in range(n + 1):
            a = math.radians(a0 + 90 * i / n)
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def slab(name, w, h, d, r, material, loc=(0, 0, 0), bevel=0.0, segs=4, parent=None, n=14):
    """角の丸い板。XY 面、厚みは Z（中心が原点）"""
    bm = bmesh.new()
    vs = [bm.verts.new((x, y, -d / 2)) for x, y in rounded_outline(w, h, r, n)]
    f = bm.faces.new(vs)
    ext = bmesh.ops.extrude_face_region(bm, geom=[f])
    top = [v for v in ext["geom"] if isinstance(v, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, vec=(0, 0, d), verts=top)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bevel:
        edges = [e for e in bm.edges if abs(e.verts[0].co.z - e.verts[1].co.z) < 1e-7]
        bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=segs, profile=0.5, affect="EDGES")
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    o.data.materials.append(material)
    o.location = loc
    link(o, parent)
    return smooth(o)


def face(name, w, h, r, material, loc=(0, 0, 0), parent=None, n=14):
    """角の丸い1枚の面（UV は 0〜1）。スマホの画面・写真・紙に使う"""
    bm = bmesh.new()
    vs = [bm.verts.new((x, y, 0)) for x, y in (rounded_outline(w, h, r, n) if r else
                                               [(w / 2, h / 2), (-w / 2, h / 2), (-w / 2, -h / 2), (w / 2, -h / 2)])]
    f = bm.faces.new(vs)
    uv = bm.loops.layers.uv.new("UVMap")
    for lo in f.loops:
        lo[uv].uv = (lo.vert.co.x / w + 0.5, lo.vert.co.y / h + 0.5)
    f.normal_update()
    if f.normal.z < 0:
        f.normal_flip()
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    o.data.materials.append(material)
    o.location = loc
    return link(o, parent)


def cyl(name, r, h, material, loc=(0, 0, 0), bevel=0.0, parent=None, rot=(0, 0, 0), verts=64, r2=None):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=verts, radius1=r, radius2=r if r2 is None else r2, depth=h)
    if bevel:
        edges = [e for e in bm.edges if abs(e.verts[0].co.z - e.verts[1].co.z) < 1e-7]
        bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=3, profile=0.5, affect="EDGES")
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    o.data.materials.append(material)
    o.location, o.rotation_euler = loc, rot
    link(o, parent)
    return smooth(o)


def tube(name, pts, r, material, parent=None, cyclic=False):
    c = bpy.data.curves.new(name, "CURVE")
    c.dimensions = "3D"
    c.bevel_depth = r
    c.bevel_resolution = 6
    sp = c.splines.new("BEZIER")
    sp.bezier_points.add(len(pts) - 1)
    for b, p in zip(sp.bezier_points, pts):
        b.co = p
        b.handle_left_type = b.handle_right_type = "AUTO"
    sp.use_cyclic_u = cyclic
    o = bpy.data.objects.new(name, c)
    c.materials.append(material)
    return link(o, parent)


def asset(name, only=None, skip=("wdg_", "hlp_")):
    """Poly Haven の .blend から物を取り込む。{名前: object}"""
    with bpy.data.libraries.load(f"{ASSETS}/model/{name}/{name}.blend") as (a, b):
        b.objects = [o for o in a.objects if not o.startswith(tuple(skip)) and (only is None or only(o))]
    out = {}
    for o in b.objects:
        if o is None:
            continue
        bpy.context.scene.collection.objects.link(o)
        out[o.name] = o
    return out


# ---------------------------------------------------------------- 画像・画面
def image_mat(name, path, emission=0.0, rough=0.35, coat=0.0, spec=0.5):
    """静止画を貼る。emission>0 なら光る画面"""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    p = _principled(m)
    t = nt.nodes.new("ShaderNodeTexImage")
    t.name = "img"
    t.image = bpy.data.images.load(path, check_existing=True)
    t.extension = "EXTEND"
    t.interpolation = "Cubic"
    if emission:
        p.inputs["Base Color"].default_value = (0.004, 0.004, 0.005, 1)
        nt.links.new(t.outputs["Color"], p.inputs["Emission Color"])
        p.inputs["Emission Strength"].default_value = emission
    else:
        nt.links.new(t.outputs["Color"], p.inputs["Base Color"])
    p.inputs["Roughness"].default_value = rough
    p.inputs["Coat Weight"].default_value = coat
    p.inputs["Specular IOR Level"].default_value = spec
    return m


def set_image(material, path):
    n = material.node_tree.nodes["img"]
    old = n.image
    if old and old.filepath == path:
        return
    n.image = bpy.data.images.load(path, check_existing=True)
    if old and old.users == 0:
        bpy.data.images.remove(old)


# ---------------------------------------------------------------- スマホ（実在の機種・ロゴには似せない）
PHONE_W, PHONE_H, PHONE_D = 0.0720, 0.1500, 0.0080
SCREEN_W, SCREEN_H = 0.0680, 0.0680 * 2340 / 1080


def phone(name="phone", screen=None, body="#E9EDF1"):
    """原点は本体の中心。画面は +Z を向き、上は +Y"""
    root = empty(name)
    frame = mat(name + "_frame", body, rough=0.28, metallic=0.85)
    back = mat(name + "_back", body, rough=0.35, coat=0.3)
    black = mat(name + "_bezel", "#050608", rough=0.06, coat=1.0)
    h = SCREEN_H + 0.004
    slab(name + "_body", PHONE_W, h, PHONE_D, 0.0112, frame, bevel=0.0022, segs=5, parent=root)
    slab(name + "_glass", PHONE_W - 0.0018, h - 0.0018, 0.0006, 0.0103, black, (0, 0, PHONE_D / 2), bevel=0.0002, segs=2,
         parent=root)
    scr = screen or mat(name + "_scr", "#000000", rough=0.05)
    face(name + "_screen", SCREEN_W, SCREEN_H, 0.0092, scr, (0, 0, PHONE_D / 2 + 0.00034), parent=root)
    slab(name + "_backglass", PHONE_W - 0.003, h - 0.003, 0.0006, 0.0098, back, (0, 0, -PHONE_D / 2), bevel=0.0002, segs=2,
         parent=root)
    # 背面のカメラ：横長の台に丸が2つ
    slab(name + "_bump", 0.030, 0.0135, 0.0018, 0.0066, back, (-0.0165, h / 2 - 0.0125, -PHONE_D / 2 - 0.0009),
         bevel=0.0005, parent=root)
    lens = mat(name + "_lens", "#0b0d12", rough=0.03, coat=1.0)
    ring = mat(name + "_ring", "#c9d0d8", rough=0.2, metallic=1.0)
    for x in (-0.0235, -0.0095):
        cyl(name + "_ring", 0.0056, 0.0022, ring, (x, h / 2 - 0.0125, -PHONE_D / 2 - 0.0022), 0.0003, root)
        cyl(name + "_lens", 0.0048, 0.0006, lens, (x, h / 2 - 0.0125, -PHONE_D / 2 - 0.0034), 0.0001, root)
    # 横のボタン
    for y, l in ((0.030, 0.012), (0.012, 0.012)):
        slab(name + "_btn", 0.0016, l, 0.0026, 0.0007, frame, (-PHONE_W / 2 - 0.0001, y, 0), bevel=0.0003, parent=root)
    slab(name + "_btn", 0.0016, 0.018, 0.0026, 0.0007, frame, (PHONE_W / 2 + 0.0001, 0.020, 0), bevel=0.0003, parent=root)
    return root


def stand(name="stand", color="#F1F4F7", base_y=0.012):
    """L 字のスマホスタンド。置き面は原点、画面は -Y を向く。(root, スマホを置く empty)"""
    root = empty(name)
    m = mat(name + "_m", color, rough=0.42, bump=0.02)
    tilt = math.radians(17)
    slab(name + "_base", 0.074, 0.082, 0.006, 0.014, m, (0, base_y, 0.003), bevel=0.0018, parent=root)
    arm = empty(name + "_arm", (0, 0.022, 0.006), root)
    arm.rotation_euler = (math.pi / 2 - tilt, 0, 0)
    slab(name + "_back", 0.050, 0.088, 0.005, 0.012, m, (0, 0.040, 0), bevel=0.0016, parent=arm)
    slab(name + "_lip", 0.050, 0.004, 0.018, 0.0018, m, (0, 0.010, 0.009), bevel=0.0009, parent=arm)
    slab(name + "_lip2", 0.050, 0.010, 0.0035, 0.0017, m, (0, 0.0145, 0.0165), bevel=0.0009, parent=arm)
    seat = empty(name + "_seat", (0, 0.012 + SCREEN_H / 2 + 0.002, 0.0025 + PHONE_D / 2 + 0.0002), arm)
    return root, seat


# ---------------------------------------------------------------- 光・カメラ
def world_hdri(name, strength=1.0, rot=0.0, sat=1.0, seen=None):
    """seen：カメラに直接写る明るさ（照明の強さとは別に決める。ぼけた背景の部屋を明るく見せる）"""
    w = bpy.data.worlds.new("world")
    bpy.context.scene.world = w
    w.use_nodes = True
    nt = w.node_tree
    bg = nt.nodes["Background"]
    env = nt.nodes.new("ShaderNodeTexEnvironment")
    env.image = bpy.data.images.load(f"{ASSETS}/hdri/{name}.hdr", check_existing=True)
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Rotation"].default_value = (0, 0, rot)
    co = nt.nodes.new("ShaderNodeTexCoord")
    hs = nt.nodes.new("ShaderNodeHueSaturation")
    hs.inputs["Saturation"].default_value = sat
    nt.links.new(co.outputs["Generated"], mp.inputs["Vector"])
    nt.links.new(mp.outputs["Vector"], env.inputs["Vector"])
    nt.links.new(env.outputs["Color"], hs.inputs["Color"])
    nt.links.new(hs.outputs["Color"], bg.inputs["Color"])
    bg.inputs["Strength"].default_value = strength
    if seen is not None:
        lp = nt.nodes.new("ShaderNodeLightPath")
        mr = nt.nodes.new("ShaderNodeMapRange")
        mr.inputs["To Min"].default_value, mr.inputs["To Max"].default_value = strength, seen
        nt.links.new(lp.outputs["Is Camera Ray"], mr.inputs["Value"])
        nt.links.new(mr.outputs["Result"], bg.inputs["Strength"])
    return bg


def light(kind, name, loc=(0, 0, 0), energy=10.0, color=(1, 1, 1), size=1.0, size_y=None, look=None, angle=None, parent=None):
    d = bpy.data.lights.new(name, kind)
    d.energy, d.color = energy, color
    if kind == "AREA":
        d.size = size
        if size_y:
            d.shape, d.size_y = "RECTANGLE", size_y
    elif kind == "SUN":
        d.angle = angle if angle is not None else math.radians(0.8)
    elif kind in ("POINT", "SPOT"):
        d.shadow_soft_size = size
    o = bpy.data.objects.new(name, d)
    o.location = loc
    link(o, parent)
    if look is not None:
        aim(o, look)
    return o


def aim(o, target, roll=0.0):
    q = (Vector(target) - Vector(o.location)).to_track_quat("-Z", "Y")
    o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = q @ Matrix.Rotation(roll, 4, "Z").to_quaternion()


def camera(lens=50, fstop=2.8):
    d = bpy.data.cameras.new("cam")
    d.sensor_fit = "VERTICAL"
    d.sensor_height = 36
    d.lens = lens
    d.clip_start = 0.002
    d.dof.use_dof = fstop is not None
    if fstop:
        d.dof.aperture_fstop = fstop
        d.dof.aperture_blades = 0
    o = bpy.data.objects.new("cam", d)
    link(o)
    bpy.context.scene.camera = o
    return o


def rnd(seed):
    return random.Random(seed)
