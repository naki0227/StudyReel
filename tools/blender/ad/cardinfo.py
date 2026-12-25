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


TOTAL_MIN = 9320  # 1年で撮った時間：155時間20分（画面・Vlog・札の数字は、全部この表から出す）


def _minutes():
    """5分刻みで、全部足すとちょうど TOTAL_MIN。1/4 は 2時間25分。年の後半ほど少し長い"""
    days = sorted(STUDIED - {3})
    w = {i: 0.45 + 1.1 * rnd(i * 31 + 5).random() ** 1.3 + 0.45 * i / DAYS for i in days}
    units = (TOTAL_MIN - 145) // 5 - 2 * len(days)
    k = units / sum(w.values())
    out = {i: 2 + int(w[i] * k) for i in days}
    rest = (TOTAL_MIN - 145) // 5 - sum(out.values())
    for i in sorted(days, key=lambda i: -(w[i] * k % 1))[:rest]:
        out[i] += 1
    return {3: 145, **{i: u * 5 for i, u in out.items()}}


MINUTES = _minutes()


def minutes(i):
    return MINUTES[i]


def streak():
    n = 0
    while DAYS - 1 - n in STUDIED:
        n += 1
    return n
