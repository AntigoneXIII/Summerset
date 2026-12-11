"""Builds the app icon and menu bar icon from the logo sources in Resources/source.

Run: python3 tools/make_icons.py   (needs Pillow; writes into Resources/)
"""
import os, shutil, subprocess, tempfile
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "Resources", "source")
OUT = os.path.join(ROOT, "Resources")


def app_icon_1024():
    # macOS icon grid: an 824 px rounded square centred on a 1024 px canvas, corner radius about 185 px.
    art = Image.open(os.path.join(SRC, "mark-orange.png")).convert("RGBA").resize((824, 824), Image.LANCZOS)
    scale = 4
    mask = Image.new("L", (824 * scale, 824 * scale), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, 824 * scale - 1, 824 * scale - 1), radius=185 * scale, fill=255)
    mask = mask.resize((824, 824), Image.LANCZOS)
    canvas = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    canvas.paste(art, (100, 100), mask)
    return canvas


def write_icns(icon):
    work = tempfile.mkdtemp()
    iconset = os.path.join(work, "AppIcon.iconset")
    os.mkdir(iconset)
    for pt in (16, 32, 128, 256, 512):
        for mult in (1, 2):
            px = pt * mult
            name = f"icon_{pt}x{pt}{'@2x' if mult == 2 else ''}.png"
            icon.resize((px, px), Image.LANCZOS).save(os.path.join(iconset, name))
    subprocess.run(["iconutil", "-c", "icns", iconset, "-o", os.path.join(OUT, "AppIcon.icns")], check=True)
    shutil.rmtree(work)


def menu_bar_icon():
    # Template image: black with the logo's alpha. The thin rays are thickened a little first, or they
    # fade to almost nothing at 18 pt.
    alpha = Image.open(os.path.join(SRC, "mark-transparent.png")).convert("RGBA").split()[3]
    alpha = alpha.crop(alpha.getbbox())
    alpha = alpha.filter(ImageFilter.MaxFilter(17))
    side = max(alpha.size)
    square = Image.new("L", (side, side), 0)
    square.paste(alpha, ((side - alpha.width) // 2, (side - alpha.height) // 2))
    for mult, suffix in ((1, ""), (2, "@2x"), (3, "@3x")):
        px = 18 * mult
        a = square.resize((px, px), Image.LANCZOS)
        img = Image.new("RGBA", (px, px), (0, 0, 0, 0))
        img.putalpha(a)
        img.save(os.path.join(OUT, f"MenuBarIcon{suffix}.png"))


if __name__ == "__main__":
    write_icns(app_icon_1024())
    app_icon_1024().save(os.path.join(OUT, "AppIcon-1024.png"))
    menu_bar_icon()
    print("wrote AppIcon.icns, AppIcon-1024.png, MenuBarIcon*.png")
