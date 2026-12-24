"""Drawn tiles of the texture atlas: cloth, warning stripes, instruments and plates for tools and the vehicle.

They borrow scratches, dirt and chipped paint from the photographed tiles, so that both fit together.
Every function returns a picture and, if the surface has a relief, its height from 0 to 1.
"""
from math import cos, pi, sin
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

SIZE = 1024
FONT = Path(__file__).resolve().parent / "label_font.ttf"
ACROSS, DOWN = np.meshgrid(np.arange(SIZE, dtype=np.float32), np.arange(SIZE, dtype=np.float32))
BRAND = "SCHROTT-KURT"


# ---------------------------------------------------------------- helpers

def clouds(seed, cells, octaves=4):
    """Soft random spots from 0 to 1."""
    dice = np.random.default_rng(seed)
    result = np.zeros((SIZE, SIZE), np.float32)
    for i in range(octaves):
        spots = Image.fromarray(dice.random((cells * 2 ** i + 1,) * 2).astype(np.float32))
        result += 0.55 ** i * np.asarray(spots.resize((SIZE, SIZE), Image.BICUBIC))
    low, high = np.percentile(result, (1, 99))
    return np.clip((result - low) / (high - low), 0.0, 1.0)


def soft(value, low, high):
    value = np.clip((value - low) / (high - low), 0.0, 1.0)
    return value * value * (3.0 - 2.0 * value)


def photo(photos, name):
    return np.asarray(photos[name].resize((SIZE, SIZE), Image.LANCZOS), np.float32)


def wear(photos, name, strength):
    """How much brighter or darker than usual a photographed tile is at every pixel."""
    light = photo(photos, name).mean(-1)
    return (1.0 + (light / light.mean() - 1.0) * strength)[..., None]


def mix(first, second, share):
    share = share[..., None] if np.ndim(share) == 2 else share
    return np.asarray(first, np.float32) * (1.0 - share) + np.asarray(second, np.float32) * share


def flat(*color):
    return np.ones((SIZE, SIZE, 3), np.float32) * np.array(color, np.float32)


def paint_left(photos):
    """1 where the yellow paint of the photo is still there, 0 where it has come off."""
    picture = photo(photos, "yellow_paint")
    return soft(picture[..., 0] - picture[..., 2], 55.0, 100.0)


def picture(array):
    return Image.fromarray(np.clip(array, 0, 255).astype(np.uint8))


def gray(image):
    return np.asarray(image.convert("L"), np.float32) / 255.0


def ring(draw, x, y, radius, **look):
    draw.ellipse((x - radius, y - radius, x + radius, y + radius), **look)


def write(draw, x, y, text, size, color, anchor="mm"):
    draw.text((x, y), text, font=ImageFont.truetype(str(FONT), size), fill=color, anchor=anchor)


def bolts(color, height, spots, radius=17):
    """Hexagon heads with a washer, lit from the top left."""
    layer = picture(color)
    relief = Image.fromarray((height * 255).astype(np.uint8))
    shade = Image.new("L", (SIZE, SIZE), 0)
    for x, y in spots:
        ring(ImageDraw.Draw(shade), x + 3, y + 5, radius * 1.65, fill=150)
    layer.paste((30, 24, 16), mask=shade.filter(ImageFilter.GaussianBlur(7)))
    draw, lift = ImageDraw.Draw(layer), ImageDraw.Draw(relief)
    for i, (x, y) in enumerate(spots):
        ring(draw, x, y, radius * 1.45, fill=(112, 108, 102))
        ring(draw, x - 1, y - 1, radius * 1.3, fill=(150, 146, 140))
        ring(lift, x, y, radius * 1.45, fill=170)
        turn = i * 0.7
        head = [(x + radius * cos(turn + k * pi / 3), y + radius * sin(turn + k * pi / 3)) for k in range(6)]
        draw.polygon(head, fill=(94, 90, 86))
        draw.polygon([(x + (a - x) * 0.82 - 1, y + (b - y) * 0.82 - 1) for a, b in head], fill=(168, 165, 160))
        lift.polygon(head, fill=255)
    return np.asarray(layer, np.float32), np.asarray(relief.filter(ImageFilter.GaussianBlur(1.5)), np.float32) / 255.0


# ---------------------------------------------------------------- cloth and rubber

def canvas(photos):
    """Olive cloth with a double seam along the edge."""
    step = 8.0
    warp, weft = np.abs(np.sin(pi * ACROSS / step)), np.abs(np.sin(pi * DOWN / step))
    over = (np.floor(ACROSS / step) + np.floor(DOWN / step)) % 2.0 > 0.5
    weave = np.where(over, warp * (0.5 + 0.5 * weft), weft * (0.5 + 0.5 * warp))
    folds = clouds(3, 3, 3)
    light = (0.8 + 0.2 * weave) * (0.74 + 0.44 * folds)
    color = mix(flat(118, 112, 72), flat(138, 126, 88), soft(clouds(4, 2, 5), 0.3, 0.9))
    color = mix(color, flat(84, 66, 42), 0.35 * soft(clouds(5, 3, 6), 0.55, 1.0)) * light[..., None]
    edge = np.minimum(np.minimum(ACROSS, SIZE - 1 - ACROSS), np.minimum(DOWN, SIZE - 1 - DOWN))
    along = np.where(np.minimum(ACROSS, SIZE - 1 - ACROSS) < np.minimum(DOWN, SIZE - 1 - DOWN), DOWN, ACROSS)
    height = 0.45 + 0.07 * weave + 0.35 * folds
    for at in (44, 74):
        near = np.abs(edge - at)
        color *= (1.0 - 0.4 * np.exp(-(near / 6.0) ** 2))[..., None]
        height -= 0.12 * np.exp(-(near / 6.0) ** 2)
        thread = (near < 4.0) & (along % 26.0 < 18.0)
        color[thread] = np.array((196, 184, 140)) * (0.75 + 0.35 * weave[thread])[..., None]
        height[thread] += 0.22
    color *= (1.0 - 0.45 * np.exp(-edge / 16.0))[..., None]
    return picture(color), np.clip(height, 0.0, 1.0)


def strap(photos):
    """A woven belt that runs from the bottom to the top."""
    rib = np.abs((ACROSS + np.abs(DOWN % 64.0 - 32.0)) % 22.0 - 11.0) / 11.0
    color = flat(96, 78, 50) * (0.6 + 0.5 * rib)[..., None] * (0.75 + 0.45 * clouds(8, 4))[..., None]
    height = 0.4 + 0.3 * rib
    side = np.minimum(ACROSS, SIZE - 1 - ACROSS)
    color *= (0.55 + 0.45 * soft(side, 0.0, 90.0))[..., None]
    near = np.abs(side - 130.0)
    thread = (near < 13.0) & (DOWN % 70.0 < 48.0)
    color[thread] = (206, 190, 146)
    height[thread] = 0.95
    return picture(color), height


def grip(photos):
    """Rubber with a diamond pattern for handles."""
    step = 64.0
    first, second = (ACROSS + DOWN) % step / step, (ACROSS - DOWN) % step / step
    knob = np.minimum(np.minimum(first, 1.0 - first), np.minimum(second, 1.0 - second)) * 2.0
    height = soft(knob, 0.12, 0.5)
    color = flat(40, 40, 43) * (0.45 + 0.75 * height)[..., None] * (0.8 + 0.4 * clouds(9, 5))[..., None]
    color = mix(color, flat(120, 108, 90), 0.3 * (1.0 - height) * soft(clouds(10, 6), 0.4, 1.0))
    return picture(color), height


# ---------------------------------------------------------------- painted metal

def hazard(photos):
    """Black and yellow warning stripes. The paint is chipped like in the photo."""
    base = photo(photos, "yellow_paint")
    left = paint_left(photos)
    stripe = soft(np.abs((ACROSS + DOWN) % 512.0 - 256.0), 126.0, 130.0)
    black = flat(33, 32, 34) * wear(photos, "zinc", 0.9)
    dust = flat(128, 112, 88)
    color = mix(base * np.array((1.04, 0.98, 0.8)), black, stripe * left)
    return picture(mix(color, dust, 0.35 * soft(clouds(12, 4, 5), 0.5, 1.0))), None


def panel(photos):
    """A yellow plate with bolts along its edge and dirt that ran down from them."""
    color = photo(photos, "yellow_paint")[::-1, ::-1].copy()
    height = np.full((SIZE, SIZE), 0.55, np.float32)
    edge = np.minimum(np.minimum(ACROSS, SIZE - 1 - ACROSS), np.minimum(DOWN, SIZE - 1 - DOWN))
    groove = np.exp(-((edge - 118.0) / 4.0) ** 2)
    color *= (1.0 - 0.62 * groove)[..., None]
    color *= (1.0 + 0.25 * np.exp(-((edge - 127.0) / 4.0) ** 2))[..., None]
    height -= 0.5 * groove
    spots = [(x, y) for x in (62, 212, 362, 512, 662, 812, 962) for y in (62, 962)]
    spots += [(x, y) for y in (212, 362, 512, 662, 812) for x in (62, 962)]
    dice = np.random.default_rng(14)
    streaks = np.zeros((SIZE, SIZE), np.float32)
    for x, y in spots:
        length = dice.uniform(90, 260)
        fall = np.clip((DOWN - y) / length, 0.0, 1.0)
        streaks += np.exp(-((ACROSS - x - dice.uniform(-6, 6)) / (6.0 + 9.0 * fall)) ** 2) * (fall > 0) * (1.0 - fall)
    color = mix(color, flat(86, 48, 22), 0.6 * np.clip(streaks, 0.0, 1.0))
    color = mix(color, flat(74, 58, 40), 0.5 * soft(DOWN / SIZE + 0.35 * clouds(15, 6), 0.85, 1.35))
    color, height = bolts(color, height, spots)
    return picture(color), height


def vent(photos):
    """Louvres that let the engine breathe."""
    color = photo(photos, "yellow_paint")[:, ::-1].copy()
    height = np.full((SIZE, SIZE), 0.4, np.float32)
    inside = soft(ACROSS, 96.0, 104.0) * soft(SIZE - ACROSS, 96.0, 104.0)
    for i in range(7):
        top = 84.0 + i * 126.0
        place = (DOWN - top) / 96.0
        within = (place > 0.0) & (place < 1.0)
        lip = np.where(within, 1.0 - place, 0.0) * inside
        slot = np.where((place >= 0.72) & (place < 1.0), 1.0, 0.0) * inside
        color *= (1.0 + (0.28 * np.exp(-((place - 0.06) / 0.07) ** 2) - 0.55 * np.where(within, place, 0.0)) * inside)[..., None]
        color = mix(color, flat(12, 11, 11), slot * 0.96)
        height += 0.6 * lip - 0.4 * slot
    color, height = bolts(color, np.clip(height, 0.0, 1.0), [(48, 48), (976, 48), (48, 976), (976, 976), (48, 512), (976, 512)], 15)
    return picture(color), height


def checker(photos):
    """Steel plate with raised lozenges that keep boots from slipping."""
    step = 128.0
    height = np.zeros((SIZE, SIZE), np.float32)
    for shift, turn in ((0.0, pi / 4), (step / 2.0, -pi / 4)):
        a = (ACROSS + shift) % step - step / 2.0
        b = (DOWN + shift) % step - step / 2.0
        long, short = a * cos(turn) + b * sin(turn), -a * sin(turn) + b * cos(turn)
        height = np.maximum(height, soft(1.0 - (long / 46.0) ** 2 - (short / 13.0) ** 2, 0.0, 0.6))
    base = photo(photos, "steel") * 0.72
    lit = np.roll(height, (3, 3), (0, 1)) - np.roll(height, (-3, -3), (0, 1))
    color = base * (0.72 + 0.5 * height - 0.5 * lit)[..., None]
    dirt = soft(clouds(17, 4, 5), 0.3, 0.9) * (1.0 - height)
    return picture(mix(color, flat(84, 66, 46), 0.75 * dirt)), 0.2 + 0.6 * height


def shoe(photos):
    """The plate of a crawler track: worn steel with dried mud."""
    steel = photo(photos, "steel") * np.array((0.56, 0.53, 0.5))
    rust = photo(photos, "rust")[::-1] * 0.8
    color = mix(steel, rust, 0.75 * soft(clouds(19, 4), 0.35, 0.8))
    dirt = soft(clouds(20, 5, 5) + 0.25 * np.abs(DOWN / SIZE - 0.5), 0.52, 0.72)
    earth = flat(112, 90, 64) * (0.65 + 0.6 * clouds(21, 40, 3))[..., None]
    return picture(mix(color, earth, 0.9 * dirt)), 0.3 + 0.4 * dirt * clouds(21, 40, 3)


def mud(photos):
    grain = clouds(23, 60, 3)
    color = mix(flat(74, 58, 42), flat(142, 118, 86), clouds(24, 6, 5)) * (0.62 + 0.62 * grain)[..., None]
    return picture(color), 0.25 + 0.6 * grain


def helmet(photos):
    """Glossy yellow plastic with scuffs."""
    color = flat(238, 176, 22) * wear(photos, "zinc", 0.35) * wear(photos, "steel", 0.12)
    scuff = soft(clouds(26, 5, 6), 0.7, 0.98) * soft(clouds(27, 90, 2), 0.35, 0.8)
    color = mix(color, flat(250, 226, 160), 0.55 * scuff)
    return picture(mix(color, flat(92, 70, 40), 0.4 * soft(clouds(28, 4, 5), 0.62, 1.0))), None


# ---------------------------------------------------------------- instruments and signs

def gauge(draw, lift, x, y, radius, title, share, red):
    ring(draw, x, y, radius * 1.16, fill=(26, 26, 28))
    ring(draw, x, y, radius * 1.1, fill=(178, 176, 170))
    ring(draw, x + 2, y + 3, radius * 1.03, fill=(92, 90, 88))
    ring(draw, x, y, radius, fill=(236, 230, 208))
    ring(lift, x, y, radius * 1.16, fill=235)
    ring(lift, x, y, radius, fill=60)
    begin, sweep = 0.75 * pi, 1.5 * pi
    box = [value for value in (x - radius * 0.9, y - radius * 0.9, x + radius * 0.9, y + radius * 0.9)]
    draw.arc(box, (begin + sweep * red) * 180 / pi, (begin + sweep) * 180 / pi, fill=(206, 44, 30), width=int(radius * 0.12))
    for i in range(21):
        angle = begin + sweep * i / 20
        inner = 0.66 if i % 5 == 0 else 0.78
        draw.line([x + radius * inner * cos(angle), y + radius * inner * sin(angle), x + radius * 0.9 * cos(angle), y + radius * 0.9 * sin(angle)],
                  fill=(30, 30, 30), width=max(2, int(radius * (0.05 if i % 5 == 0 else 0.025))))
    write(draw, x, y + radius * 0.52, title, int(radius * 0.32), (40, 38, 36))
    angle = begin + sweep * share
    tail = (x - radius * 0.18 * cos(angle), y - radius * 0.18 * sin(angle))
    draw.line([*tail, x + radius * 0.8 * cos(angle), y + radius * 0.8 * sin(angle)], fill=(196, 34, 24), width=max(3, int(radius * 0.07)))
    ring(draw, x, y, radius * 0.13, fill=(28, 28, 30))


def bulb(draw, lift, x, y, color):
    ring(draw, x, y, 27, fill=(20, 20, 22))
    ring(draw, x, y, 23, fill=(150, 148, 144))
    ring(draw, x, y, 18, fill=color)
    ring(draw, x - 5, y - 6, 7, fill=tuple(min(255, value + 110) for value in color))
    ring(lift, x, y, 25, fill=230)


def dashboard(photos):
    """Two instrument panels, each twice as wide as high."""
    board = picture(flat(58, 60, 62) * wear(photos, "steel", 0.4))
    relief = Image.new("L", (SIZE, SIZE), 110)
    draw, lift = ImageDraw.Draw(board), ImageDraw.Draw(relief)
    for top in (0, 512):
        draw.rounded_rectangle((14, top + 14, 1009, top + 497), 40, outline=(22, 22, 24), width=6)
        draw.rounded_rectangle((20, top + 20, 1003, top + 491), 36, outline=(104, 104, 104), width=3)
        for x in (50, 974):
            for y in (50, 462):
                ring(draw, x, top + y, 15, fill=(30, 30, 32))
                ring(draw, x - 1, top + y - 1, 12, fill=(158, 156, 150))
                draw.line((x - 8, top + y - 6, x + 8, top + y + 6), fill=(48, 46, 44), width=4)
                ring(lift, x, top + y, 14, fill=210)
    gauge(draw, lift, 262, 226, 158, "RPM", 0.62, 0.82)
    gauge(draw, lift, 590, 190, 112, "°C", 0.44, 0.8)
    gauge(draw, lift, 846, 190, 112, "BAR", 0.7, 0.9)
    for x, color in ((470, (62, 196, 78)), (560, (240, 166, 32)), (650, (206, 40, 30)), (740, (54, 116, 206)), (830, (62, 196, 78))):
        bulb(draw, lift, x, 400, color)
    write(draw, 262, 446, "B 700", 48, (226, 180, 40))
    # Lower panel: hour meter, switches, key and emergency stop.
    draw.rectangle((92, 572, 372, 668), fill=(16, 17, 16), outline=(140, 138, 132), width=6)
    write(draw, 232, 622, "04 217,6", 60, (236, 232, 214))
    for i, title in enumerate(("I", "II", "III", "IV")):
        x = 130 + i * 96
        ring(draw, x, 852, 32, fill=(24, 24, 26))
        ring(draw, x, 852, 26, fill=(164, 162, 156))
        ring(lift, x, 852, 30, fill=220)
        end = 806 if i % 3 else 898
        draw.line((x, 852, x, end), fill=(92, 90, 88), width=18)
        draw.line((x - 3, 852, x - 3, end), fill=(222, 220, 214), width=8)
        write(draw, x, 748, title, 40, (226, 222, 206))
    ring(draw, 590, 640, 62, fill=(28, 28, 30))
    ring(draw, 590, 640, 52, fill=(174, 172, 166))
    ring(lift, 590, 640, 58, fill=215)
    draw.rounded_rectangle((582, 606, 598, 674), 6, fill=(22, 22, 24))
    write(draw, 590, 734, "START", 36, (226, 222, 206))
    gauge(draw, lift, 590, 872, 78, "V", 0.56, 0.85)
    ring(draw, 836, 768, 168, fill=(236, 186, 24))
    ring(draw, 836, 768, 168, outline=(30, 28, 24), width=5)
    for word, y, size in (("STOP", 642, 46), ("NOT-AUS", 896, 34)):
        write(draw, 836, y, word, size, (28, 26, 24))
    ring(draw, 842, 776, 96, fill=(60, 14, 10))
    ring(draw, 836, 768, 92, fill=(176, 26, 20))
    ring(draw, 830, 760, 74, fill=(214, 44, 34))
    ring(draw, 808, 734, 22, fill=(240, 128, 112))
    ring(lift, 836, 768, 92, fill=255)
    color = np.asarray(board, np.float32) * wear(photos, "zinc", 0.3)
    color = mix(color, flat(120, 104, 80), 0.4 * soft(clouds(31, 4, 5), 0.55, 1.0))
    return picture(color), gray(relief.filter(ImageFilter.GaussianBlur(2.5)))


def lamp(photos):
    """The front of a headlight, seen from straight ahead."""
    x, y = ACROSS - SIZE / 2.0, DOWN - SIZE / 2.0
    far, angle = np.hypot(x, y) / (SIZE / 2.0), np.arctan2(y, x)
    facets = 0.5 + 0.5 * np.sin(angle * 24.0) * np.sin(far * 34.0)
    glow = np.exp(-(far / 0.34) ** 2)
    color = mix(flat(196, 190, 172), flat(255, 250, 226), np.clip(0.35 + 0.4 * facets + glow, 0.0, 1.0))
    color *= (0.86 + 0.14 * np.abs(np.sin(ACROSS * pi / 46.0)))[..., None]
    color = mix(color, flat(255, 255, 246), soft(glow, 0.45, 0.95))
    chrome = 150.0 + 90.0 * np.sin(angle * 2.0 + 0.8)
    color = mix(color, np.stack([chrome, chrome, chrome * 1.02], -1), soft(far, 0.86, 0.88))
    color *= (1.0 - 0.7 * np.exp(-((far - 0.87) / 0.018) ** 2))[..., None]
    return picture(color), None


def display(photos):
    """The control box of the metal detector."""
    board = picture(flat(44, 46, 48) * wear(photos, "steel", 0.35))
    relief = Image.new("L", (SIZE, SIZE), 120)
    draw, lift = ImageDraw.Draw(board), ImageDraw.Draw(relief)
    draw.rounded_rectangle((90, 90, 934, 610), 46, fill=(14, 15, 16))
    lift.rounded_rectangle((90, 90, 934, 610), 46, fill=60)
    draw.rounded_rectangle((130, 130, 894, 570), 26, fill=(158, 184, 132))
    ink = (28, 38, 26)
    for i, metal in enumerate(("Fe", "Al", "Cu", "Ag", "Au")):
        write(draw, 202 + i * 150, 176, metal, 54, ink)
        for k in range(3):
            left = 142 + i * 150 + k * 44
            tall = (30, 48, 40, 70, 62, 96, 88, 70, 104, 132, 118, 140, 168, 176, 150)[i * 3 + k]
            draw.rectangle((left, 400 - tall, left + 34, 400), fill=ink)
    write(draw, 160, 490, "79", 130, ink, "lm")
    write(draw, 866, 490, "0,35 m", 84, ink, "rm")
    for i, color in enumerate(((60, 160, 74), (206, 60, 40), (222, 170, 40))):
        x = 232 + i * 280
        draw.rounded_rectangle((x - 104, 690, x + 104, 810), 34, fill=(16, 16, 18))
        draw.rounded_rectangle((x - 96, 696, x + 96, 800), 30, fill=color)
        draw.rounded_rectangle((x - 84, 704, x + 84, 738), 16, fill=tuple(min(255, value + 46) for value in color))
        lift.rounded_rectangle((x - 104, 690, x + 104, 810), 34, fill=235)
    write(draw, 512, 902, BRAND, 74, (214, 208, 190))
    color = np.asarray(board, np.float32) * wear(photos, "zinc", 0.25)
    return picture(color), gray(relief.filter(ImageFilter.GaussianBlur(3)))


def signs(photos):
    """Four stickers below each other, each four times as wide as high."""
    board = Image.new("RGB", (SIZE, SIZE), (228, 224, 210))
    draw = ImageDraw.Draw(board)
    draw.rectangle((0, 0, SIZE, 255), fill=(20, 48, 96))
    draw.rectangle((12, 12, 1011, 243), outline=(232, 184, 48), width=8)
    write(draw, 512, 132, BRAND, 140, (240, 190, 52))
    draw.rectangle((0, 256, SIZE, 511), fill=(236, 180, 30))
    draw.rectangle((0, 256, SIZE, 280), fill=(26, 26, 28))
    draw.rectangle((0, 488, SIZE, 511), fill=(26, 26, 28))
    write(draw, 40, 388, "B 700", 210, (26, 26, 28), "lm")
    write(draw, 984, 352, "DRILL", 78, (26, 26, 28), "rm")
    write(draw, 984, 430, "5200 kg", 66, (26, 26, 28), "rm")
    draw.rectangle((0, 512, SIZE, 767), fill=(226, 222, 208))
    draw.rectangle((0, 512, 250, 767), fill=(188, 36, 28))
    write(draw, 125, 642, "S", 210, (240, 234, 220))
    write(draw, 290, 610, "TURBO 90", 128, (30, 30, 34), "lm")
    write(draw, 290, 712, "WET + DRY", 74, (188, 36, 28), "lm")
    draw.rectangle((0, 768, SIZE, 1023), fill=(238, 190, 30))
    for i, mark in enumerate(("!", "flash", "gear", "stop")):
        x = 132 + i * 253
        if mark == "stop":
            ring(draw, x, 896, 98, fill=(236, 232, 222), outline=(196, 30, 24), width=22)
            draw.line((x - 66, 962, x + 66, 830), fill=(196, 30, 24), width=22)
            continue
        draw.polygon([(x, 786), (x + 116, 992), (x - 116, 992)], fill=(26, 26, 28))
        draw.polygon([(x, 818), (x + 90, 976), (x - 90, 976)], fill=(246, 206, 40))
        if mark == "!":
            write(draw, x, 918, "!", 132, (26, 26, 28))
        elif mark == "flash":
            draw.polygon([(x + 14, 846), (x - 30, 918), (x - 2, 918), (x - 16, 966), (x + 32, 896), (x + 4, 896)], fill=(26, 26, 28))
        else:
            for k in range(8):
                ring(draw, x + 33 * cos(k * pi / 4), 928 + 33 * sin(k * pi / 4), 11, fill=(26, 26, 28))
            ring(draw, x, 928, 32, fill=(26, 26, 28))
            ring(draw, x, 928, 13, fill=(246, 206, 40))
    color = np.asarray(board, np.float32) * wear(photos, "zinc", 0.5)
    bare = photo(photos, "steel") * 0.8
    scratches = soft(clouds(33, 22, 5), 0.86, 0.9)
    color = mix(color, bare, 0.85 * scratches)
    return picture(mix(color, flat(104, 86, 62), 0.4 * soft(clouds(34, 5, 5), 0.5, 1.0))), None


def cutting_disc(photos):
    """The abrasive disc of the angle grinder with its paper label."""
    x, y = ACROSS - SIZE / 2.0, DOWN - SIZE / 2.0
    far = np.hypot(x, y) / (SIZE / 2.0)
    grain = clouds(36, 130, 2)
    net = np.maximum(np.abs(np.sin((x + y) * pi / 30.0)), np.abs(np.sin((x - y) * pi / 30.0))) ** 6
    color = flat(66, 60, 58) * (0.6 + 0.75 * grain)[..., None] * (1.0 + 0.3 * net)[..., None]
    color = mix(color, flat(128, 122, 116), soft(far, 0.93, 0.99) * 0.7)
    paper = Image.new("RGB", (SIZE, SIZE), (232, 178, 30))
    draw = ImageDraw.Draw(paper)
    ring(draw, 512, 512, 330, outline=(30, 28, 28), width=20)
    draw.rectangle((190, 330, 834, 420), fill=(30, 28, 28))
    write(draw, 512, 376, "METAL", 84, (240, 190, 40))
    write(draw, 512, 640, "125 x 1,6", 80, (30, 28, 28))
    write(draw, 512, 724, "12 200 / min", 52, (188, 34, 26))
    color = mix(color, np.asarray(paper, np.float32) * wear(photos, "zinc", 0.6), soft(-far, -0.68, -0.665))
    color = mix(color, photo(photos, "steel"), soft(-far, -0.2, -0.19))
    return picture(color), 0.35 + 0.4 * grain * soft(far, 0.66, 0.7)


def diamond(photos):
    """Cut faces of an icy blue stone."""
    dice = np.random.default_rng(38)
    count, small = 70, 512
    points = dice.random((count, 2)) * small
    x, y = np.meshgrid(np.arange(small, dtype=np.float32), np.arange(small, dtype=np.float32))
    best, second = np.full((small, small), 1e9, np.float32), np.full((small, small), 1e9, np.float32)
    owner = np.zeros((small, small), np.int32)
    for i, (px, py) in enumerate(points):
        away = (np.abs(x - px) + 0.6 * np.abs(y - py) + 0.4 * np.hypot(x - px, y - py)).astype(np.float32)
        nearer = away < best
        second = np.where(nearer, best, np.minimum(second, away))
        owner = np.where(nearer, i, owner)
        best = np.where(nearer, away, best)
    tilt = dice.uniform(-1.0, 1.0, (count, 2))
    height = 0.5 + ((x - points[owner, 0]) * tilt[owner, 0] + (y - points[owner, 1]) * tilt[owner, 1]) / 90.0
    light = 0.72 + 0.3 * tilt[owner, 0] + 0.2 * tilt[owner, 1] + (height - 0.5) * 0.7
    color = mix(flat(96, 176, 214)[:small, :small], flat(236, 252, 255)[:small, :small], np.clip(light, 0.0, 1.0))
    color = mix(color, flat(255, 255, 255)[:small, :small], 0.5 * soft(3.0 - (second - best), 0.0, 3.0))
    big = picture(color).resize((SIZE, SIZE), Image.LANCZOS)
    return big, np.clip(np.asarray(Image.fromarray(height.astype(np.float32)).resize((SIZE, SIZE), Image.BICUBIC)), 0.0, 1.0)


# name: (function, roughness, metal)
DRAWN = {
    "canvas": (canvas, 0.95, 0.0), "strap": (strap, 0.9, 0.0), "grip": (grip, 0.85, 0.0), "helmet": (helmet, 0.3, 0.0),
    "hazard": (hazard, 0.5, 0.2), "panel": (panel, 0.5, 0.25), "vent": (vent, 0.5, 0.25), "checker": (checker, 0.45, 0.7),
    "shoe": (shoe, 0.75, 0.4), "mud": (mud, 1.0, 0.0), "dashboard": (dashboard, 0.5, 0.0), "lamp": (lamp, 0.15, 0.1),
    "display": (display, 0.35, 0.0), "signs": (signs, 0.45, 0.0), "cutting_disc": (cutting_disc, 0.9, 0.0), "diamond": (diamond, 0.08, 0.2),
}
