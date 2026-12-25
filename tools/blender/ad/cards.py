"""ドミノの札（1日＝1枚）。面に、その日の絵が浮かぶ。"""
import math

import bpy
from lib import *  # noqa: F401,F403
import lib
from domino import Dominoes, spiral

from cardinfo import *  # noqa: E402,F401,F403


def body_mesh(material, w=CW, h=CH, t=CT):
    """倒れる軸（下の前の角）が原点。+X へ倒れる"""
    o = slab("card_body", w, h, t, 0.0026, material, bevel=0.0007, segs=3, n=6)
    # slab は XY 面なので立てる：板の Y → Z、X → Y、厚み → -X
    m = Matrix(((0, 0, 1, -t / 2), (-1, 0, 0, 0), (0, 1, 0, h / 2), (0, 0, 0, 1)))
    o.data.transform(m)
    o.data.update()
    me = o.data
    bpy.data.objects.remove(o)
    return me


def face_mesh(i, material, uv, w=CW, h=CH, t=CT, inset=0.0):
    """後ろの面（倒れると上を向く）。uv = (u0, v0, u1, v1)"""
    me = bpy.data.meshes.new(f"face{i}")
    pts = rounded_outline(w - inset, h - inset, 0.0024, 6)
    # 後ろから見て左が +Y
    me.from_pydata([(-t - 0.00006, -x, y + h / 2) for x, y in pts], [], [tuple(range(len(pts)))[::-1]])
    layer = me.uv_layers.new(name="UVMap")
    u0, v0, u1, v1 = uv
    for lo in me.loops:
        x, y = pts[lo.vertex_index]
        layer.data[lo.index].uv = (lerp(u0, u1, x / w + 0.5), lerp(v0, v1, y / h + 0.5))
    me.update()
    if me.polygons[0].normal.x > 0:
        me.flip_normals()
    me.materials.append(material)
    return me


def face_mat(name, photo, blank):
    """白い札（日付だけ）→ その日の絵 → 空色、の順に変わる面。物ごとの rv（絵）と pt（空色）で決める"""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    p = lib._principled(m)
    p.inputs["Roughness"].default_value = 0.42
    p.inputs["Coat Weight"].default_value = 0.25
    p.inputs["Coat Roughness"].default_value = 0.15

    def tex(node, path):
        n = nt.nodes.new("ShaderNodeTexImage")
        n.name = node
        n.image = bpy.data.images.load(path, check_existing=True)
        n.extension = "EXTEND"
        return n

    def attr(key):
        n = nt.nodes.new("ShaderNodeAttribute")
        n.attribute_type = "OBJECT"
        n.attribute_name = f'["{key}"]'
        return n

    a, b = tex("blank", blank), tex("img", photo)
    mx = nt.nodes.new("ShaderNodeMixRGB")
    nt.links.new(attr("rv").outputs["Fac"], mx.inputs[0])
    nt.links.new(a.outputs["Color"], mx.inputs[1])
    nt.links.new(b.outputs["Color"], mx.inputs[2])
    info = nt.nodes.new("ShaderNodeObjectInfo")
    mx2 = nt.nodes.new("ShaderNodeMixRGB")
    nt.links.new(attr("pt").outputs["Fac"], mx2.inputs[0])
    nt.links.new(mx.outputs[0], mx2.inputs[1])
    nt.links.new(info.outputs["Color"], mx2.inputs[2])

    # 絵は、映像らしく少しだけ自分で光る（日かげでもくすまない）。ex はさらに足す分（4日目の札は、全画面の映像と同じ明るさから始まる）
    def math_node(op, x, y):
        n = nt.nodes.new("ShaderNodeMath")
        n.operation = op
        n.use_clamp = True
        for k, v in enumerate((x, y)):
            if isinstance(v, (int, float)):
                n.inputs[k].default_value = v
            else:
                nt.links.new(v, n.inputs[k])
        return n.outputs[0]
    e = math_node("MULTIPLY", math_node("MULTIPLY", attr("rv").outputs["Fac"], 0.42), math_node("SUBTRACT", 1.0, attr("pt").outputs["Fac"]))
    e = math_node("ADD", e, attr("ex").outputs["Fac"])
    dark = nt.nodes.new("ShaderNodeMixRGB")
    nt.links.new(e, dark.inputs[0])
    nt.links.new(mx2.outputs[0], dark.inputs[1])
    dark.inputs[2].default_value = (0, 0, 0, 1)
    nt.links.new(dark.outputs[0], p.inputs["Base Color"])
    nt.links.new(mx2.outputs[0], p.inputs["Emission Color"])
    nt.links.new(e, p.inputs["Emission Strength"])
    return m


def cell(i):
    c, r = i % COLS, i // COLS
    e = 0.0006
    return (c / COLS + e, 1 - (r + 1) / ROWS + e, (c + 1) / COLS - e, 1 - r / ROWS - e)
