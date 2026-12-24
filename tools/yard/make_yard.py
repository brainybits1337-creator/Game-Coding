"""Builds the yard around the heap: car wrecks, containers, fence and crane.

pip install bpy pillow numpy
python3 tools/yard/make_yard.py [names]

Writes models/yard.glb and textures/yard/signs.webp. With names it builds only these things, for a quick look.
"""
import random
import sys

import bpy
from PIL import Image, ImageDraw, ImageFont

import buildings
from cars import CARS
from metalwork import ROOT, export, finish, finish_signs

WHITE, BLACK, RED, YELLOW = (238, 236, 228), (26, 26, 28), (186, 32, 26), (236, 184, 28)

THINGS = {
    "fence_a": lambda: buildings.fence("a"), "fence_b": lambda: buildings.fence("b"), "fence_c": lambda: buildings.fence("c"),
    "fence_frame": buildings.fence_frame,
    "crane_tower": buildings.crane_tower, "crane_top": buildings.crane_top, "crane_magnet": buildings.crane_magnet,
}
CONTAINERS = {"container_a": ("lynx", "code_a", False), "container_b": ("elk", "code_b", False), "container_c": ("service", "code_c", True)}
SIGNS = {"crane_tower_signs": buildings.tower_signs, "crane_top_signs": buildings.board_signs}


def bold(size):
    return ImageFont.truetype(str(ROOT / "tools/junk/label_font.ttf"), size)


def plain(size):
    return ImageFont.load_default(size)


def paint_signs():
    sheet = Image.new("RGBA", (1024, 1024), (128, 128, 128, 0))
    draw = ImageDraw.Draw(sheet)

    def text(name, words, colour, font, size, dy=0):
        """Fills the place of a sign with words as wide as possible."""
        left, top, right, bottom = buildings.SIGNS[name]
        box = draw.textbbox((0, 0), words, font=font(size))
        scale = min((right - left - 16) / (box[2] - box[0]), (bottom - top - 12) / (box[3] - box[1]))
        face = font(int(size * scale))
        box = draw.textbbox((0, 0), words, font=face)
        draw.text(((left + right - box[0] - box[2]) / 2, (top + bottom - box[1] - box[3]) / 2 + dy), words, font=face, fill=colour)
    text("kurt", "SCHROTT-KURT", BLACK, bold, 160)
    text("lynx", "NORDLUCHS", WHITE, bold, 160)
    text("elk", "ELCHLINE", WHITE, bold, 160)
    text("service", "SCHROTT-KURT", WHITE, bold, 160)
    for name, words in (("code_a", "NLXU 264107 3"), ("code_b", "ELCU 803552 7"), ("code_c", "KURT 000012 4")):
        text(name, words, WHITE, plain, 60)
    left, top, right, bottom = buildings.SIGNS["load"]
    for i, (word, number) in enumerate((("MAX.GROSS", "30480 KG"), ("", "67200 LB"), ("TARE", "2230 KG"), ("", "4920 LB"), ("NET", "28250 KG"), ("", "62280 LB"), ("CU.CAP.", "33.2 CU.M"))):
        draw.text((left + 12, top + 12 + i * 25), word, font=plain(21), fill=WHITE)
        draw.text((right - 12, top + 12 + i * 25), number, font=plain(21), fill=WHITE, anchor="ra")
    left, top, right, bottom = buildings.SIGNS["keep_out"]
    draw.rectangle((left + 2, top + 2, right - 3, bottom - 3), fill=WHITE, outline=RED, width=10)
    draw.ellipse((left + 88, top + 20, left + 168, top + 100), outline=RED, width=13)
    draw.line((left + 102, top + 34, left + 154, top + 86), fill=RED, width=13)
    for i, words in enumerate(("BETRETEN", "VERBOTEN")):
        draw.text(((left + right) / 2, top + 122 + i * 34), words, font=bold(34), fill=BLACK, anchor="mm")
    left, top, right, bottom = buildings.SIGNS["hanging"]
    draw.rectangle((left + 2, top + 2, right - 3, bottom - 3), fill=YELLOW, outline=BLACK, width=7)
    draw.polygon([(left + 66, top + 18), (left + 116, top + 108), (left + 16, top + 108)], outline=BLACK, width=8)
    draw.line((left + 66, top + 44, left + 66, top + 66), fill=BLACK, width=5)
    draw.rectangle((left + 48, top + 66, left + 84, top + 94), fill=BLACK)
    for i, words in enumerate(("SCHWEBENDE", "LASTEN")):
        draw.text((left + 128, top + 48 + i * 38), words, font=bold(34), fill=BLACK, anchor="lm")
    # Letters keep their colour where they are transparent, so that they have no dark rims.
    red, green, blue, alpha = sheet.split()
    solid = Image.new("RGB", sheet.size, WHITE)
    solid.paste(BLACK, (0, 0, 1024, 216))
    solid.paste(sheet.convert("RGB"), mask=alpha.point(lambda a: 255 if a > 8 else 0))
    solid.putalpha(alpha.point(lambda a: max(a, 2)))
    path = ROOT / "textures/yard/signs.webp"
    solid.save(path, quality=88, alpha_quality=90, method=6)
    print("signs.webp", path.stat().st_size // 1024, "kB")


def main():
    wanted = sys.argv[1:]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    done = []

    def chosen(name):
        random.seed(name)
        return not wanted or name in wanted
    for name, build in CARS.items():
        if chosen(name):
            thing, rust = build()
            done.append(finish(name, thing, rust, True))
    for name, look in CONTAINERS.items():
        if chosen(name):
            thing, signs = buildings.container(*look)
            done += [finish(name, thing, None, True, 0.8), finish_signs(name + "_signs", signs)]
    for name, build in THINGS.items():
        if chosen(name):
            done.append(finish(name, build(), None, "fence" in name or name == "crane_tower", 0.5))
    for name, build in SIGNS.items():
        if chosen(name):
            done.append(finish_signs(name, build()))
    paint_signs()
    if wanted:
        return done
    export(ROOT / "models/yard.glb", done)
    print(len(done), "models", (ROOT / "models/yard.glb").stat().st_size // 1024, "kB")


if __name__ == "__main__":
    main()
