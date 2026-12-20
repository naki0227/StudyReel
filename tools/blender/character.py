"""広告のキャラクターの 3D モデル（見本：tools/pv/3d/ref/）。
Three.js で動かせるよう、パーツを名前付きの入れ子にして GLB で書き出す。確認用に4方向の絵も描く。

  mochi（足元が原点。前は -Y）
  ├ foot_L, foot_R
  └ squash（体の伸び縮みの中心。足元）
      └ body_group（体の中心）
          ├ body, eye_L/R, shine_L/R, cheek_L/R, mouth, dot, dot_shine
          └ arm_L_pivot, arm_R_pivot（肩。回すと腕が上がる）
              └ arm_L, arm_R

使い方：python character.py <出力の glb> [確認の絵を置くフォルダ]
"""
import math
import os
import sys

import bpy
from mathutils import Vector

out_glb = sys.argv[1] if len(sys.argv) > 1 else "/tmp/mochi.glb"
preview_dir = sys.argv[2] if len(sys.argv) > 2 else None

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def srgb(hexcode):
    h = hexcode.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c)


def material(name, hexcode, rough=0.5, coat=0.0, sheen=0.0, sss=0.0, emission=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    color = srgb(hexcode)
    p.inputs["Base Color"].default_value = (*color, 1)
    p.inputs["Roughness"].default_value = rough
    if coat:
        p.inputs["Coat Weight"].default_value = coat
        p.inputs["Coat Roughness"].default_value = 0.05
    if sheen:
        p.inputs["Sheen Weight"].default_value = sheen
        p.inputs["Sheen Tint"].default_value = (1, 1, 1, 1)
    if sss:
        p.inputs["Subsurface Weight"].default_value = sss
        p.inputs["Subsurface Radius"].default_value = (0.5, 0.4, 0.35)
        p.inputs["Subsurface Scale"].default_value = 0.03
    if emission:
        p.inputs["Emission Color"].default_value = (*color, 1)
        p.inputs["Emission Strength"].default_value = emission
    return m


WHITE = material("mochi_body", "#FFFFFF", rough=0.6, sheen=0.35, sss=0.12)
INK = material("mochi_ink", "#2E3A46", rough=0.12, coat=1.0)
NAVY = material("mochi_feet", "#2E3A46", rough=0.45)
SKY = material("mochi_cheek", "#9EC3E2", rough=0.7)
RED = material("mochi_red", "#E8463A", rough=0.2, coat=1.0)
SHINE = material("mochi_shine", "#FFFFFF", rough=0.2, emission=2.0)


def empty(name, loc, parent=None):
    o = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(o)
    o.location = loc
    if parent:
        o.parent = parent
    return o


def ellipsoid(name, radius, loc, mat, scale=(1, 1, 1), parent=None, rot=(0, 0, 0), subdiv=2):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=radius, location=(0, 0, 0), segments=48, ring_count=24)
    o = bpy.context.object
    o.name = name
    o.scale = scale
    o.rotation_euler = rot
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    for poly in o.data.polygons:
        poly.use_smooth = True
    o.data.materials.append(mat)
    if subdiv:
        mod = o.modifiers.new("subdiv", "SUBSURF")
        mod.levels = subdiv
        mod.render_levels = subdiv
    if parent:
        o.parent = parent
    o.location = loc
    return o


# ---- 寸法（m） ----
R = 0.27                      # 体の半径（横）
SX, SY, SZ = 1.0, 0.92, 1.05  # 体の伸び（前後に少し薄く、縦に少し長く）
FOOT_H = 0.035
CZ = FOOT_H + R * SZ - 0.01   # 体の中心の高さ


def surface_y(x, z):
    """体の前の面の y（体の中心からの座標）"""
    k = 1 - (x / (R * SX)) ** 2 - (z / (R * SZ)) ** 2
    return -R * SY * math.sqrt(max(k, 0))


root = empty("mochi", (0, 0, 0))
squash = empty("squash", (0, 0, 0), root)
body_group = empty("body_group", (0, 0, CZ), squash)

ellipsoid("body", R, (0, 0, 0), WHITE, scale=(SX, SY, SZ), parent=body_group, subdiv=1)

# 目：少し縦長の黒い粒を、体の面に半分埋める
for side, name in ((-1, "L"), (1, "R")):
    x, z = side * 0.088, 0.035
    y = surface_y(x, z)
    eye = ellipsoid(f"eye_{name}", 0.03, (x, y * 0.985, z), INK, scale=(0.78, 0.42, 1.12), parent=body_group)
    ellipsoid(f"shine_{name}", 0.0085, (x - 0.008, surface_y(x - 0.008, z + 0.016) - 0.004, z + 0.016), SHINE, parent=body_group, subdiv=0)
    cx, cz = side * 0.158, -0.03
    ellipsoid(f"cheek_{name}", 0.036, (cx, surface_y(cx, cz) * 0.975, cz), SKY, scale=(1.0, 0.3, 0.55), parent=body_group, rot=(0, 0, side * math.radians(28)))

ellipsoid("mouth", 0.011, (0, surface_y(0, -0.025) * 0.99, -0.025), INK, scale=(1.25, 0.45, 0.75), parent=body_group)

# 頭の赤い丸：少しだけ体に沈める
dot_z = R * SZ + 0.018
ellipsoid("dot", 0.05, (0, -0.01, dot_z), RED, parent=body_group)
ellipsoid("dot_shine", 0.012, (-0.017, -0.045, dot_z + 0.025), SHINE, parent=body_group, subdiv=0)

# 腕：肩（体の横の少し上）を回転の中心に。腕は下へ垂れる短い楕円
for side, name in ((-1, "L"), (1, "R")):
    pivot = empty(f"arm_{name}_pivot", (side * (R * SX - 0.035), 0.0, 0.02), body_group)
    ellipsoid(f"arm_{name}", 0.06, (side * 0.025, 0, -0.07), WHITE, scale=(0.82, 0.82, 1.35), parent=pivot, rot=(0, side * math.radians(-12), 0))

# 足：前に少し出た、つぶれた楕円
for side, name in ((-1, "L"), (1, "R")):
    ellipsoid(f"foot_{name}", 0.06, (side * 0.092, -0.045, FOOT_H * 0.55), NAVY, scale=(1.15, 1.45, 0.62), parent=root)

# ---- 書き出し ----
os.makedirs(os.path.dirname(out_glb) or ".", exist_ok=True)
bpy.ops.export_scene.gltf(filepath=out_glb, export_format="GLB", export_apply=True)
print("EXPORTED", out_glb)

if not preview_dir:
    raise SystemExit(0)

# ---- 確認の絵（灰色の背景・4方向） ----
os.makedirs(preview_dir, exist_ok=True)
world = bpy.data.worlds.new("world")
scene.world = world
world.use_nodes = True
bg = world.node_tree.nodes["Background"]
bg.inputs["Color"].default_value = (*srgb("#DCE1E7"), 1)
bg.inputs["Strength"].default_value = 0.7

bpy.ops.mesh.primitive_plane_add(size=6, location=(0, 0, 0))
floor = bpy.context.object
floor.data.materials.append(material("floor", "#C9D0D8", rough=0.9))

bpy.ops.object.light_add(type="AREA", location=(-1.2, -1.4, 1.6))
key = bpy.context.object
key.data.energy = 140
key.data.size = 1.5
key.rotation_euler = (Vector((0, 0, CZ)) - key.location).to_track_quat("-Z", "Y").to_euler()
bpy.ops.object.light_add(type="AREA", location=(1.4, -0.6, 0.9))
fill = bpy.context.object
fill.data.energy = 50
fill.data.size = 2
fill.rotation_euler = (Vector((0, 0, CZ)) - fill.location).to_track_quat("-Z", "Y").to_euler()
bpy.ops.object.light_add(type="AREA", location=(0.3, 1.4, 1.2))
rim = bpy.context.object
rim.data.energy = 80
rim.data.size = 1
rim.rotation_euler = (Vector((0, 0, CZ)) - rim.location).to_track_quat("-Z", "Y").to_euler()

bpy.ops.object.camera_add()
cam = bpy.context.object
scene.camera = cam
cam.data.lens = 70

scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 64
scene.cycles.use_denoising = True
scene.render.resolution_x = 700
scene.render.resolution_y = 700
scene.view_settings.view_transform = "AgX"
scene.view_settings.look = "AgX - Medium High Contrast"
scene.view_settings.exposure = -0.7

target = Vector((0, 0, CZ - 0.02))
for name, angle in (("front", 0), ("three-quarter", 35), ("side", 90), ("back", 180)):
    a = math.radians(angle)
    dist = 1.9
    cam.location = Vector((math.sin(a) * dist, -math.cos(a) * dist, CZ + 0.32))
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(preview_dir, f"model-{name}.png")
    bpy.ops.render.render(write_still=True)
    print("RENDERED", name)
