"""札に浮かぶ、その日の机。コマ番号 = 何日目か（0 = 1/1）"""
from cardinfo import STUDIED
from study import *  # noqa: F401,F403


# 毎日、撮る角度がちがう：(カメラ, 見る所, レンズ)
VIEWS = [((0.010, -0.345, 0.440), (0.002, 0.004, 0.010), 34), ((0.0, -0.060, 0.520), (0.0, -0.030, 0.0), 34),
         ((-0.250, -0.300, 0.300), (0.010, -0.010, 0.010), 38), ((0.260, -0.290, 0.280), (-0.010, 0.000, 0.010), 38),
         ((0.060, -0.270, 0.200), (0.050, -0.030, 0.010), 40), ((-0.080, -0.250, 0.230), (-0.075, -0.030, 0.010), 42),
         ((0.050, -0.420, 0.180), (-0.010, 0.060, 0.035), 36), ((-0.170, -0.200, 0.420), (-0.040, 0.030, 0.0), 36)]


def build(lang):
    bpy.context.scene.render.use_motion_blur = False
    st = Study("hero_" + lang)
    book = "p" if lang == "ja" else "e"

    def f(i):
        r = rnd(i * 17 + 1)
        if i == 3:
            st.book("hero_" + lang)
            st.set(i, i, 17.0, 1.0, key=False)
            return
        loc, tgt, lens = VIEWS[i * 3 % 8]
        st.cam.location = Vector(loc) * r.uniform(0.96, 1.05)
        aim(st.cam, tgt)
        st.cam.data.lens = lens
        st.cam.data.dof.focus_distance = (st.cam.location - Vector(tgt)).length
        st.book(f"{book}{(i * 5 + 1) % 8}")
        right = tgt[0] > 0.03  # 右のページを写す日は、右まで書いてある
        st.set(i, i, r.choice([8, 9.5, 11, 13, 14.5, 16, 17, 19.5]) + r.uniform(-0.6, 0.6), r.uniform(0.75, 0.95) if right else r.uniform(0.35, 0.95), key=False)

    f.skip = lambda i: i not in STUDIED
    return f
