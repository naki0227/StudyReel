"""録画の画面と4日目の札の中身：ノート1枚が埋まるまで（2時間25分のタイムラプス）。0〜119 コマ"""
from study import *  # noqa: F401,F403

N = 120


def build(lang):
    bpy.context.scene.render.use_motion_blur = False  # タイムラプスは1コマずつくっきり
    st = Study("hero_" + lang)
    bpy.context.scene.frame_start, bpy.context.scene.frame_end = 0, N

    def at(f):
        t = clamp((f - 6) / 92)
        w = clamp(0.02 + 0.98 * (0.35 * t + 0.65 * ease_in(t, 1.7)))
        return dict(day=3, hour=9.5 + 7.3 * ease_io(t, 1.6), write=w)

    for f in range(-1, N + 1):
        st.set(f, **at(f))

    def frame(f):
        st.set(f, key=False, **at(f))
    return frame
