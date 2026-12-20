"""広告の CG の試し：部屋（机・勉強道具・スマホ・窓・ライト）とキャラクター（白くて丸い、頭に録画の赤い丸）。
Cycles（CPU）で1枚描いて、かかった時間を出す。

使い方：python room_test.py <出力の png> [横の画素数]
"""
import math
import sys
import time

import bpy
from mathutils import Vector

out = sys.argv[1] if len(sys.argv) > 1 else "/tmp/room.png"
width = int(sys.argv[2]) if len(sys.argv) > 2 else 540

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def mat(name, color, rough=0.5, sss=0.0, emission=None, strength=0.0, metallic=0.0, coat=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*color, 1)
    p.inputs["Roughness"].default_value = rough
    p.inputs["Metallic"].default_value = metallic
    if sss:
        p.inputs["Subsurface Weight"].default_value = sss
        p.inputs["Subsurface Radius"].default_value = (0.4, 0.3, 0.25)
    if coat:
        p.inputs["Coat Weight"].default_value = coat
    if emission:
        p.inputs["Emission Color"].default_value = (*emission, 1)
        p.inputs["Emission Strength"].default_value = strength
    return m


def srgb(hexcode):
    h = hexcode.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c)


def add(obj, material, smooth=True, bevel=None, subdiv=0):
    obj.data.materials.append(material)
    if smooth and hasattr(obj.data, "polygons"):
        for poly in obj.data.polygons:
            poly.use_smooth = True
    if bevel:
        b = obj.modifiers.new("bevel", "BEVEL")
        b.width = bevel
        b.segments = 4
    if subdiv:
        s = obj.modifiers.new("subdiv", "SUBSURF")
        s.levels = subdiv
        s.render_levels = subdiv
    return obj


def box(name, size, loc, material, bevel=0.01, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.object
    o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    return add(o, material, smooth=False, bevel=bevel)


def sphere(name, radius, loc, material, scale=(1, 1, 1), segments=64):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=radius, location=loc, segments=segments, ring_count=segments // 2)
    o = bpy.context.object
    o.name = name
    o.scale = scale
    return add(o, material)


def cylinder(name, radius, depth, loc, material, rot=(0, 0, 0), bevel=None):
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth, location=loc, rotation=rot, vertices=48)
    o = bpy.context.object
    o.name = name
    return add(o, material, bevel=bevel)


# ---- 色 ----
WALL = mat("wall", srgb("#EEF2F6"), rough=0.9)
FLOOR = mat("floor", srgb("#D9CBB8"), rough=0.7)
WOOD = mat("wood", srgb("#E4D2B8"), rough=0.45)
WHITE_BODY = mat("body", srgb("#FFFFFF"), rough=0.55, sss=0.15)
INK = mat("ink", srgb("#2E3A46"), rough=0.15, coat=1.0)
RED = mat("red", srgb("#E8463A"), rough=0.25, coat=1.0)
CHEEK = mat("cheek", srgb("#9EC3E2"), rough=0.6)
PAPER = mat("paper", srgb("#FBFCFD"), rough=0.8)
RULE = mat("rule", srgb("#C9D6E2"), rough=0.8)
PENCIL = mat("pencil", srgb("#F2C14E"), rough=0.4)
MUG = mat("mug", srgb("#F4F1EC"), rough=0.3, coat=0.5)
COFFEE = mat("coffee", srgb("#6B4A35"), rough=0.1)
PHONE = mat("phone", srgb("#1B2129"), rough=0.2, metallic=0.3)
SCREEN = mat("screen", srgb("#EAF1F7"), rough=0.2, emission=srgb("#EAF1F7"), strength=1.2)
BOOK1 = mat("book1", srgb("#9EC3E2"), rough=0.6)
BOOK2 = mat("book2", srgb("#E8B7A8"), rough=0.6)
BOOK3 = mat("book3", srgb("#B9C9A8"), rough=0.6)
SKYM = mat("sky", srgb("#CFE6F7"), rough=1, emission=srgb("#DDEEFB"), strength=3.0)
FRAME = mat("frame", srgb("#FFFFFF"), rough=0.6)
LAMP = mat("lamp", srgb("#F4F1EC"), rough=0.3)
BULB = mat("bulb", srgb("#FFE6B8"), rough=0.3, emission=srgb("#FFE2B0"), strength=12)

# ---- 部屋 ----
box("floor", (6, 6, 0.02), (0, 0, -0.01), FLOOR, bevel=None)
box("wall_back", (6, 0.05, 3.2), (0, 1.6, 1.6), WALL, bevel=None)
box("wall_left", (0.05, 6, 3.2), (-1.9, 0, 1.6), WALL, bevel=None)
# 窓（左の壁）：明るい空の板と白い枠
box("window_sky", (0.01, 1.0, 0.9), (-1.87, 0.4, 1.65), SKYM, bevel=None)
for z in (1.2, 1.65, 2.1):
    box(f"wf_h{z}", (0.04, 1.04, 0.04), (-1.86, 0.4, z), FRAME, bevel=0.005)
for y in (-0.1, 0.4, 0.9):
    box(f"wf_v{y}", (0.04, 0.04, 0.94), (-1.86, y, 1.65), FRAME, bevel=0.005)
# 本棚（奥の壁）
box("shelf", (0.9, 0.22, 0.03), (0.8, 1.45, 1.55), WOOD)
for i, m in enumerate([BOOK1, BOOK2, BOOK3, BOOK1, BOOK2]):
    h = 0.24 + (i % 2) * 0.04
    box(f"shelf_book{i}", (0.06, 0.18, h), (0.5 + i * 0.075, 1.45, 1.565 + h / 2), m, bevel=0.004)
# 時計（奥の壁）
cylinder("clock", 0.17, 0.03, (-0.6, 1.57, 2.05), FRAME, rot=(math.radians(90), 0, 0), bevel=0.01)
box("clock_h", (0.012, 0.005, 0.09), (-0.6, 1.545, 2.08), INK, bevel=None)
box("clock_m", (0.008, 0.005, 0.13), (-0.56, 1.545, 2.07), RED, bevel=None, rot=(0, math.radians(-60), 0))

# ---- 机 ----
DESK_Z = 0.74
box("desk_top", (1.7, 0.85, 0.045), (0, 0.55, DESK_Z), WOOD, bevel=0.012)
for x in (-0.8, 0.8):
    for y in (0.2, 0.9):
        box(f"leg{x}{y}", (0.05, 0.05, DESK_Z), (x, y, DESK_Z / 2), WOOD, bevel=0.006)

top = DESK_Z + 0.0225
# ノート（開いたもの）
box("note_l", (0.26, 0.2, 0.008), (-0.12, 0.3, top + 0.004), PAPER, bevel=0.002, rot=(0, math.radians(-2), math.radians(-6)))
box("note_r", (0.26, 0.2, 0.008), (0.13, 0.27, top + 0.004), PAPER, bevel=0.002, rot=(0, math.radians(2), math.radians(-6)))
for i in range(5):
    box(f"rule{i}", (0.2, 0.003, 0.001), (0.13, 0.21 + i * 0.03, top + 0.009), RULE, bevel=None, rot=(0, 0, math.radians(-6)))
# 鉛筆
cylinder("pencil", 0.006, 0.17, (0.05, 0.18, top + 0.008), PENCIL, rot=(0, math.radians(90), math.radians(30)))
# マグ
cylinder("mug", 0.045, 0.1, (-0.55, 0.35, top + 0.05), MUG, bevel=0.008)
cylinder("coffee", 0.04, 0.005, (-0.55, 0.35, top + 0.095), COFFEE)
bpy.ops.mesh.primitive_torus_add(major_radius=0.03, minor_radius=0.008, location=(-0.6, 0.35, top + 0.05), rotation=(math.radians(90), 0, 0))
add(bpy.context.object, MUG)
# 本の山
for i, m in enumerate([BOOK1, BOOK2, BOOK3]):
    box(f"book{i}", (0.24 - i * 0.02, 0.17, 0.035), (0.6, 0.55, top + 0.018 + i * 0.036), m, bevel=0.004, rot=(0, 0, math.radians(8 - i * 6)))
# スタンドのライト
cylinder("lamp_base", 0.07, 0.02, (0.6, 0.85, top + 0.01), LAMP, bevel=0.006)
cylinder("lamp_arm", 0.01, 0.45, (0.6, 0.85, top + 0.24), LAMP)
sphere("lamp_head", 0.07, (0.52, 0.8, top + 0.47), LAMP, scale=(1.3, 1, 0.8))
sphere("lamp_bulb", 0.035, (0.52, 0.8, top + 0.43), BULB)

# スマホと台（キャラクターの前。こちらに背を向けて、キャラクターを撮っている）
box("stand", (0.07, 0.06, 0.012), (0.33, 0.12, top + 0.006), LAMP, bevel=0.004)
phone = box("phone", (0.075, 0.008, 0.155), (0.33, 0.12, top + 0.09), PHONE, bevel=0.008, rot=(math.radians(-12), 0, math.radians(8)))
cam_dot = sphere("phone_lens", 0.008, (0.31, 0.112, top + 0.15), INK)

# ---- キャラクター（机の向こうに座っている） ----
CX, CY = 0.0, 0.72
body_z = top + 0.23
body = sphere("body", 0.27, (CX, CY, body_z), WHITE_BODY, scale=(1.0, 0.92, 1.05))
# 目（少しだけ体に埋める）
for side in (-1, 1):
    sphere(f"eye{side}", 0.032, (CX + side * 0.085, CY - 0.235, body_z + 0.05), INK, scale=(0.8, 0.5, 1.1))
    sphere(f"shine{side}", 0.009, (CX + side * 0.085 - 0.01, CY - 0.252, body_z + 0.068), mat(f"shine{side}", (1, 1, 1), emission=(1, 1, 1), strength=3))
    sphere(f"cheek{side}", 0.035, (CX + side * 0.16, CY - 0.2, body_z - 0.01), CHEEK, scale=(1, 0.35, 0.55))
# 口
sphere("mouth", 0.012, (CX, CY - 0.245, body_z - 0.02), INK, scale=(1.2, 0.5, 0.7))
# 頭の赤い丸
sphere("dot", 0.055, (CX, CY - 0.02, body_z + 0.3), RED)
# 腕：机に乗せた、むくむくの手
for side in (-1, 1):
    sphere(f"arm{side}", 0.07, (CX + side * 0.2, CY - 0.25, top + 0.05), WHITE_BODY, scale=(0.9, 1.3, 0.75))

# ---- 光 ----
world = bpy.data.worlds.new("world")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (*srgb("#E8EEF4"), 1)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.6

bpy.ops.object.light_add(type="AREA", location=(-1.7, 0.4, 1.7), rotation=(0, math.radians(-75), 0))
win = bpy.context.object
win.data.energy = 220
win.data.size = 1.2
win.data.color = srgb("#F2F7FF")
bpy.ops.object.light_add(type="POINT", location=(0.52, 0.78, top + 0.4))
lamp = bpy.context.object
lamp.data.energy = 25
lamp.data.color = srgb("#FFD9A0")
lamp.data.shadow_soft_size = 0.05
bpy.ops.object.light_add(type="AREA", location=(0.6, -1.6, 1.5), rotation=(math.radians(70), 0, math.radians(20)))
fill = bpy.context.object
fill.data.energy = 120
fill.data.size = 2

# ---- カメラ（縦長。少し上から、机ごしにキャラクター） ----
bpy.ops.object.camera_add(location=(0.18, -0.95, 1.12))
cam = bpy.context.object
scene.camera = cam
direction = Vector((0.02, 0.5, top + 0.12)) - cam.location
cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
cam.data.lens = 32
cam.data.dof.use_dof = True
cam.data.dof.focus_object = body
cam.data.dof.aperture_fstop = 2.8

# ---- 描画 ----
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 48
scene.cycles.use_denoising = True
scene.render.resolution_x = width
scene.render.resolution_y = int(width * 16 / 9)
scene.render.resolution_percentage = 100
scene.view_settings.view_transform = "AgX"
scene.view_settings.look = "AgX - Medium High Contrast"
scene.view_settings.exposure = -0.8
scene.render.filepath = out
scene.render.threads_mode = "AUTO"

if out.endswith(".glb"):
    # Three.js（Remotion）で描くために書き出す。光は Three.js 側で当てる
    for o in list(bpy.data.objects):
        if o.type in ("LIGHT", "CAMERA"):
            bpy.data.objects.remove(o)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_apply=True)
    print("EXPORTED", out)
    raise SystemExit(0)

start = time.time()
bpy.ops.render.render(write_still=True)
print(f"RENDER_SECONDS {time.time() - start:.1f} {scene.render.resolution_x}x{scene.render.resolution_y}")
