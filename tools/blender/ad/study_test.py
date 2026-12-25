from study import *
CASES = [(3, 9, .55, "hero_ja"), (3, 16.5, 1, "hero_ja"), (95, 8, .5, "p1"), (200, 12, .8, "p2"), (300, 15, .7, "p4"), (362, 20, .9, "p3")]
def build(lang):
    st = Study("hero_" + lang)
    def f(i):
        d, h, w, b = CASES[i % len(CASES)]
        st.book(b); st.set(i, d, h, w, key=False)
    return f
