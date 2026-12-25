"""できあがった Vlog の中身：同じ机・同じ構図のまま、1年が流れる。ノートが積み上がり、鉢が育ち、季節の物が入れ替わる。0〜107 コマ"""
from study import *  # noqa: F401,F403

N = 108


def day_at(f):
    """始めは1日ずつ、加速して、12/31 に静かに着く"""
    t = clamp(f / 88)
    return 3 + 361 * ease_io(t, 2.1)


def build(lang):
    bpy.context.scene.render.use_motion_blur = False  # タイムラプスは1コマずつくっきり
    st = Study("hero_ja")

    def at(f):
        d = day_at(f)
        k = f * 0.42
        return dict(day=d, hour=12.2 + 4.4 * math.sin(k * 0.55 + 4.0), write=0.18 + 0.72 * ((f * 0.055) % 1.0))

    for f in range(-1, N + 1):
        st.set(f, **at(f))
    c = st.cam
    for f, y, z in ((0, -0.345, 0.440), (N, -0.326, 0.416)):
        c.location = (0.010, y, z)
        c.keyframe_insert("location", frame=f)

    def frame(f):
        d = int(day_at(f))
        st.book(f"p{(int(f * 0.055) * 3 + 1) % 8}")
        st.set(f, key=False, **at(f))
    return frame
