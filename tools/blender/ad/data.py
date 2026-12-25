"""Remotion と音に渡す時刻の表を書き出す：python data.py <出力.json>（bpy の入った Python で）"""
import json
import sys

import cardinfo as ci
import film_a
import film_c
import film_e
import study_vlog

def main(out):
    months = {}
    for d in ci.STUDIED:
        months[ci.date(d).month] = months.get(ci.date(d).month, 0) + ci.minutes(d)
    vlog = []
    for f in range(study_vlog.N):
        n, _, k = study_vlog.cut_at(f)
        date = ci.date(study_vlog.day_of(n))
        vlog.append(dict(cut=n, m=date.month, d=date.day, total=months[date.month]))
    count, days = [], 0
    for i in range(ci.DAYS + 1):
        count.append(days)
        days += i in ci.STUDIED
    front = film_c.front_curve()
    json.dump(dict(recLen=78, vlogLen=44, a=film_a.T, c=film_c.T, e=film_e.T, vlog=vlog, front=[round(front[i], 3) for i in range(film_c.T["end"] + 1)],
                   title=study_vlog.TITLE, count=count, streak=ci.streak(), total=ci.TOTAL_MIN, clips=len(ci.STUDIED),
                   rest=[i for i in range(ci.DAYS) if i not in ci.STUDIED]), open(out, "w"), separators=(",", ":"))


main(sys.argv[1])
