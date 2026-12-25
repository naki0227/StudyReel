"""「2027」の札とアプリのアイコンの札の絵を作る：python tiles.py <assets> <app-icon.png>"""
import sys

from PIL import Image, ImageDraw, ImageFont


def main(root, icon):
    n = 1024
    im = Image.new("RGB", (n, n), "#F7F9FB")
    d = ImageDraw.Draw(im)
    f = ImageFont.truetype(f"{root}/font/ShipporiMincho-SemiBold.ttf", 400)
    b = d.textbbox((0, 0), "2027", font=f)
    d.text(((n - b[2] - b[0]) / 2, (n - b[3] - b[1]) / 2), "2027", font=f, fill="#2E3A46")
    im.save("ui/tile/tile2027.png")
    Image.open(icon).convert("RGB").resize((n, n), Image.LANCZOS).save("ui/tile/tileicon.png")


main(*sys.argv[1:3])
