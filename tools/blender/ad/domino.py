"""ドミノの並びと倒れ方。

倒れ方は計算で決める（物理演算は使わない。何度描いても同じになり、速さを自由に付けられる）。
先頭で倒れている1枚の角度だけを決めると、後ろの札は「前の札の面に上の角が触れている」という条件から
順に決まる。本物のドミノと同じように重なって、隙間もめり込みも出ない。
"""
import math


class Dominoes:
    def __init__(self, height, thick, spacing):
        self.h, self.w, self.d = height, thick, spacing
        self.contact = math.asin((spacing - thick) / height)  # 次の札に触れる角度

    def behind(self, ahead):
        """前の札の角度 → それに寄りかかる札の角度"""
        x = (self.d * math.cos(ahead) - self.w) / self.h
        return ahead + math.asin(max(-1, min(1, x)))

    def angles(self, front, count, tail=60):
        """front: 倒れている先頭の番号＋進み（小数）。0〜count。返すのは {番号: 角度}。書いていない番号は立っている"""
        n = int(math.floor(front))
        frac = front - n
        out = {}
        if n >= count:  # 最後まで倒れた：最後の札は寝ている
            n, th = count - 1, math.pi / 2
        else:
            # 倒れはじめはゆっくり、触れる直前が一番速い
            th = self.contact * frac ** 1.7
        for k in range(n, max(-1, n - tail), -1):
            out[k] = th
            th = min(self.behind(th), math.pi / 2)
        return out, th


def spiral(count, spacing, pitch, r_in, start_angle=0.0, clockwise=True):
    """外から内へ巻く等間隔の点。[(x, y, 進む向き)]。最後の点が内側"""
    pts = []
    b = pitch / (2 * math.pi)
    th = r_in / b  # 内側から外へ数える
    for _ in range(count):
        r = b * th
        pts.append((r, th))
        th += spacing / math.sqrt(r * r + b * b)
    pts.reverse()
    out = []
    s = -1 if clockwise else 1
    t0 = pts[0][1]
    for r, t in pts:
        a = start_angle + s * (t0 - t)
        # 進む向き：角度方向＋内向き
        dx = -b * math.cos(a) + r * -math.sin(a) * s
        dy = -b * math.sin(a) + r * math.cos(a) * s
        out.append((r * math.cos(a), r * math.sin(a), math.atan2(dy, dx)))
    return out
