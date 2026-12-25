"""画面の絵（ui/*.mp4）と札の絵を assets へ広げる：python unpack.py <assets>"""
import glob
import os
import shutil
import subprocess
import sys

import imageio_ffmpeg

HERE = os.path.dirname(os.path.abspath(__file__)) + "/ui"


def main(root):
    for p in glob.glob(f"{HERE}/*.mp4"):
        d = f"{root}/ui/{os.path.basename(p)[:-4]}"
        shutil.rmtree(d, ignore_errors=True)
        os.makedirs(d)
        subprocess.check_call([imageio_ffmpeg.get_ffmpeg_exe(), "-v", "error", "-i", p, "-start_number", "0", "-q:v", "1", f"{d}/%04d.jpg"])
    for src, dst in (("cards", "cards"), ("still", "ui"), ("tile", "pages")):
        os.makedirs(f"{root}/{dst}", exist_ok=True)
        for p in glob.glob(f"{HERE}/{src}/*"):
            shutil.copy(p, f"{root}/{dst}/")


main(sys.argv[1])
