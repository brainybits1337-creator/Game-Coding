"""Builds the texture atlas of all objects from three generated picture sheets and the drawings in drawn.py.

usage: python3 tools/junk/make_atlas.py <folder with materials.png, devices.png, prints.png>

Every tile is cut out of a sheet, straightened and stored at a fixed place, so that
make_models.py can address it by name. Also writes a normal map and a map with
roughness (green) and metal (blue).
"""
import json
import sys
from concurrent.futures import ProcessPoolExecutor
from itertools import repeat
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

from drawn import DRAWN

ROOT = Path(__file__).resolve().parents[2]
SHEET = 1200  # The coordinates below refer to sheets of this size.
COLUMNS, ROWS = 8, 10
TILE = 512
FONT = ROOT / "tools/junk/label_font.ttf"

# name: (sheet, corners, roughness, metal). Corners are a box or four points from the top left, clockwise.
CUTS = {
    "cardboard": ("materials", (14, 16, 288, 282), 0.9, 0.0),
    "plank_a": ("materials", (302, 118, 598, 180), 0.9, 0.0),
    "plank_b": ("materials", (302, 3, 598, 45), 0.9, 0.0),
    "bag_black": ("materials", (612, 2, 890, 292), 0.3, 0.0),
    "bag_blue": ("materials", (912, 2, 1192, 292), 0.35, 0.0),
    "rust": ("materials", (12, 314, 286, 586), 0.85, 0.35),
    "zinc": ("materials", (308, 310, 590, 590), 0.5, 0.7),
    "red_paint": ("materials", (606, 380, 894, 594), 0.35, 0.3),
    "blue_paint": ("materials", (914, 312, 1188, 588), 0.45, 0.3),
    "tread": ("materials", (62, 640, 240, 885), 0.9, 0.0),
    "enamel": ("materials", (348, 645, 552, 880), 0.35, 0.1),
    "steel": ("materials", (616, 616, 886, 880), 0.35, 0.85),
    "yellow_paint": ("materials", (914, 612, 1188, 890), 0.5, 0.25),
    "newspaper": ("materials", (20, 992, 236, 1192), 0.95, 0.0),
    "leather": ("materials", (314, 916, 590, 1190), 0.5, 0.0),
    "copper": ("materials", (628, 1035, 880, 1150), 0.3, 0.9),
    "fabric": ("materials", (985, 930, 1192, 1062), 0.95, 0.0),
    "washer": ("devices", (28, 8, 268, 290), 0.35, 0.1),
    "tv": ("devices", (308, 43, 592, 234), 0.35, 0.0),
    "microwave": ("devices", (608, 59, 892, 232), 0.35, 0.0),
    "tower": ("devices", ((973, 13), (1177, 15), (1172, 276), (973, 288)), 0.6, 0.0),
    "circuit": ("devices", (3, 303, 297, 597), 0.45, 0.2),
    "speaker": ("devices", ((357, 310), (543, 310), (541, 588), (359, 588)), 0.7, 0.0),
    "radio": ("devices", (609, 381, 891, 533), 0.4, 0.4),
    "fridge": ("devices", (940, 314, 1162, 580), 0.3, 0.1),
    "radiator": ("devices", (24, 636, 276, 866), 0.5, 0.5),
    "aircon": ("devices", (313, 658, 581, 846), 0.5, 0.4),
    "stove": ("devices", (627, 632, 873, 884), 0.35, 0.1),
    "rim": ("devices", (908, 608, 1192, 892), 0.3, 0.8),
    "battery": ("devices", ((32, 962), (274, 962), (288, 1106), (12, 1112)), 0.5, 0.0),
    "keyboard": ("devices", (310, 968, 591, 1126), 0.6, 0.0),
    "server": ("devices", (617, 920, 886, 1184), 0.5, 0.3),
    "engine": ("devices", (925, 930, 1175, 1170), 0.45, 0.5),
    "soup": ("prints", (6, 6, 294, 293), 0.6, 0.0),
    "peas": ("prints", (331, 20, 568, 276), 0.5, 0.1),
    "cola": ("prints", (606, 6, 894, 294), 0.3, 0.5),
    "lemonade": ("prints", (906, 6, 1194, 294), 0.3, 0.5),
    "volt": ("prints", (42, 334, 258, 580), 0.3, 0.5),
    "juice": ("prints", ((385, 352), (549, 322), (549, 580), (385, 596)), 0.6, 0.0),
    "milk": ("prints", ((693, 368), (825, 361), (823, 590), (693, 597)), 0.6, 0.0),
    "pizza": ("prints", ((932, 332), (1172, 326), (1186, 566), (912, 570)), 0.8, 0.0),
    "cereal": ("prints", (5, 605, 294, 895), 0.7, 0.0),
    "detergent": ("prints", (305, 605, 594, 895), 0.5, 0.0),
    "paint": ("prints", (650, 658, 853, 855), 0.5, 0.0),
    "oil": ("prints", (946, 634, 1156, 884), 0.4, 0.3),
    "sardines": ("prints", (22, 922, 280, 1180), 0.4, 0.4),
    "cookies": ("prints", (310, 911, 589, 1190), 0.4, 0.4),
    "chips": ("prints", (644, 928, 866, 1176), 0.35, 0.2),
    "fragile": ("prints", (906, 912, 1188, 1188), 0.9, 0.0),
}

# Plain materials that borrow scratches and dirt from a photographed tile.
PLAIN = {
    "white_plastic": ((222, 220, 210), "enamel", 0.5, 0.0),
    "grey_plastic": ((128, 128, 126), "steel", 0.6, 0.0),
    "dark_plastic": ((52, 53, 56), "steel", 0.6, 0.0),
    "rubber": ((34, 34, 36), "zinc", 0.95, 0.0),
    "red_plastic": ((188, 40, 32), "zinc", 0.45, 0.0),
    "orange_plastic": ((222, 108, 24), "zinc", 0.5, 0.0),
    "green_glass": ((34, 98, 52), "steel", 0.08, 0.1),
    "brown_glass": ((98, 50, 18), "steel", 0.08, 0.1),
    "clear_plastic": ((168, 204, 214), "steel", 0.12, 0.1),
    "blue_plastic": ((38, 92, 168), "zinc", 0.5, 0.0),
    "beige_plastic": ((206, 190, 150), "enamel", 0.6, 0.0),
    "gold": ((232, 172, 52), "steel", 0.25, 0.9),
    "tin": ((178, 182, 186), "steel", 0.3, 0.9),
    "grime": ((232, 232, 230), "zinc", 0.7, 0.0),
    "wood_dark": ((96, 58, 34), "plank_a", 0.7, 0.0),
}


def cut(sheets, sheet, corners):
    picture = sheets[sheet]
    scale = picture.width / SHEET
    if isinstance(corners[0], tuple):
        (ax, ay), (bx, by), (cx, cy), (dx, dy) = corners
    else:
        left, top, right, bottom = corners
        (ax, ay), (bx, by), (cx, cy), (dx, dy) = (left, top), (right, top), (right, bottom), (left, bottom)
    # Pillow expects the corners counterclockwise from the top left.
    quad = [value * scale for value in (ax, ay, dx, dy, cx, cy, bx, by)]
    return picture.transform((TILE, TILE), Image.QUAD, quad, Image.BICUBIC)


def remove_brands(sheets):
    """The sheets contain a few names and signs that belong to real companies."""
    scale = sheets["devices"].width / SHEET
    draw = ImageDraw.Draw(sheets["devices"])
    draw.rectangle([value * scale for value in (717, 468, 742, 481)], fill=(206, 200, 184))
    draw.rounded_rectangle([value * scale for value in (344, 1092, 364, 1108)], 6, fill=(46, 46, 47))
    scale = sheets["prints"].width / SHEET
    draw = ImageDraw.Draw(sheets["prints"])
    draw.rounded_rectangle([value * scale for value in (397, 28, 507, 60)], 34, fill=(196, 38, 34))
    font = ImageFont.truetype(str(FONT), int(26 * scale))
    draw.text((452 * scale, 44 * scale), "Kruse", font=font, fill=(250, 240, 215), anchor="mm")


def draw_tile(name, photos):
    """The picture and the relief of a drawn tile in the size of the atlas."""
    picture, height = DRAWN[name][0](photos)
    if height is not None:
        height = np.asarray(Image.fromarray(height.astype(np.float32)).resize((TILE, TILE), Image.BOX))
    return picture.resize((TILE, TILE), Image.LANCZOS), height


def main():
    source = Path(sys.argv[1])
    sheets = {name: Image.open(source / f"{name}.png").convert("RGB") for name in ("materials", "devices", "prints")}
    remove_brands(sheets)
    tiles = {}
    surface = {}
    for name, (sheet, corners, rough, metal) in CUTS.items():
        tiles[name] = cut(sheets, sheet, corners)
        surface[name] = (rough, metal)
    for name, (color, pattern, rough, metal) in PLAIN.items():
        light = np.asarray(tiles[pattern].convert("L"), dtype=np.float32)
        light = 1.0 + (light / light.mean() - 1.0) * 0.45
        tiles[name] = Image.fromarray((np.clip(np.array(color) * light[..., None], 0, 255)).astype(np.uint8))
        surface[name] = (rough, metal)

    photos, reliefs = dict(tiles), {}
    with ProcessPoolExecutor() as pool:
        for name, (picture, height) in zip(DRAWN, pool.map(draw_tile, DRAWN, repeat(photos))):
            tiles[name], reliefs[name] = picture, height
            surface[name] = DRAWN[name][1:]

    assert len(tiles) <= COLUMNS * ROWS
    size = (COLUMNS * TILE, ROWS * TILE)
    atlas = Image.new("RGB", size, (110, 100, 90))
    detail = Image.new("RGB", size, (255, 200, 0))
    places = {}
    for index, name in enumerate(tiles):
        column, row = index % COLUMNS, index // COLUMNS
        places[name] = (column, row)
        atlas.paste(tiles[name], (column * TILE, row * TILE))
        rough, metal = surface[name]
        light = np.asarray(tiles[name].convert("L"), dtype=np.float32) / 255.0
        shade = np.clip(rough + (light.mean() - light) * 0.35, 0.05, 1.0)
        pixels = np.zeros((TILE, TILE, 3), dtype=np.uint8)
        pixels[..., 0] = 255
        pixels[..., 1] = (shade * 255).astype(np.uint8)
        pixels[..., 2] = int(metal * 255)
        detail.paste(Image.fromarray(pixels), (column * TILE, row * TILE))

    # Bright means high. That is not always true, but gives every surface a fine relief.
    height = np.array(atlas.convert("L").filter(ImageFilter.GaussianBlur(1.6)), dtype=np.float32) / 255.0
    for name, relief in reliefs.items():
        if relief is not None:
            left, top = (place * TILE for place in places[name])
            height[top:top + TILE, left:left + TILE] = relief
    slope_x = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 2.2
    slope_y = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 2.2
    length = np.sqrt(slope_x ** 2 + slope_y ** 2 + 1.0)
    normal = np.stack([-slope_x / length, slope_y / length, 1.0 / length], -1)
    normal = Image.fromarray(((normal * 0.5 + 0.5) * 255).astype(np.uint8))

    out = ROOT / "textures"
    atlas.save(out / "objects.webp", quality=88, method=5)
    normal.resize((size[0] // 2, size[1] // 2), Image.LANCZOS).save(out / "objects_normal.webp", quality=88, method=5)
    detail.resize((size[0] // 4, size[1] // 4), Image.LANCZOS).save(out / "objects_surface.webp", quality=85, method=5)
    (ROOT / "tools/junk/places.json").write_text(json.dumps(places, indent=1))
    tiles["grime"].save(out / "grime.webp", quality=88)


if __name__ == "__main__":
    main()
