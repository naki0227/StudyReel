"""札の並びの決まり（どの日に撮ったか、日付、時間）。Blender がなくても読める。"""
import datetime
import random


def rnd(seed):
    return random.Random(seed)


CW, CH, CT = 0.028125, 0.0500, 0.0050  # 幅・高さ・厚み（9:16。縦の動画と同じ形）
GAP = 0.0280
DAYS = 365
YEAR = 2027
COLS, ROWS = 20, 19
BLUES = ["#C3DBEE", "#A9CBE6", "#8DB8DC", "#6E9FCB"]


def studied(i):
    """i 日目（0 = 1/1）に撮ったか。撮った日は全部で 247 日。はじめの3日は撮っていない"""
    return i in STUDIED


def _make():
    rng = rnd(2027)
    fixed_yes, fixed_no = set(range(3, 8)) | set(range(355, 365)), {0, 1, 2, 8, 13}
    rest = [i for i in range(DAYS) if i not in fixed_yes | fixed_no]
    # はじめは休みがち、だんだん増える
    rest.sort(key=lambda i: rng.random() - 0.35 * (i / DAYS))
    return fixed_yes | set(rest[:247 - len(fixed_yes)])


STUDIED = _make()


def date(i):
    return datetime.date(YEAR, 1, 1) + datetime.timedelta(days=i)


def minutes(i):
    if i == 3:
        return 145
    r = rnd(i * 31 + 5)
    return int(round((40 + 130 * r.random() + 50 * i / DAYS) / 5) * 5)
