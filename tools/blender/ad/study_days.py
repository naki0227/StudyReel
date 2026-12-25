"""札に浮かぶ、その日の机。コマ番号 = 何日目か（0 = 1/1）"""
from cardinfo import STUDIED
from study import *  # noqa: F401,F403


def build(lang):
    bpy.context.scene.render.use_motion_blur = False
    st = Study("hero_ja")

    def f(i):
        r = rnd(i * 17 + 1)
        if i == 3:
            st.book("hero_ja")
            st.set(i, i, 17.0, 1.0, key=False)
            return
        st.book(f"p{(i * 5 + 1) % 8}")
        st.set(i, i, r.choice([8, 9.5, 11, 13, 14.5, 16, 17, 19.5]) + r.uniform(-0.6, 0.6), r.uniform(0.35, 0.95), key=False)

    f.skip = lambda i: i not in STUDIED
    return f
