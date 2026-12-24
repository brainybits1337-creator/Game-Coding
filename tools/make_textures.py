"""Draws the tileable textures for the scrap heap and the yard. Needs Pillow and numpy.

python3 tools/make_textures.py
"""
import math
import pathlib
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = pathlib.Path(__file__).resolve().parent.parent / "textures"
SIZE = 1024
random.seed(11)

COLORS = [
	(196, 188, 172), (150, 146, 140), (118, 122, 128), (92, 92, 96), (205, 205, 200),
	(170, 120, 84), (140, 92, 62), (190, 160, 118), (120, 142, 158), (178, 74, 60),
	(82, 112, 142), (112, 134, 92), (206, 176, 92), (70, 70, 74), (222, 220, 212),
]


def turned(points, angle, x, y):
	c, s = math.cos(angle), math.sin(angle)
	return [(x + px * c - py * s, y + px * s + py * c) for px, py in points]


def rectangle(w, h):
	return [(-w, -h), (w, -h), (w, h), (-w, h)]


def blob(r):
	return [(math.cos(a) * r * random.uniform(0.7, 1.1), math.sin(a) * r * random.uniform(0.7, 1.1))
		for a in np.linspace(0, math.tau, 12, endpoint=False)]


def shade(color, factor):
	return tuple(int(max(0, min(255, c * factor))) for c in color)


def draw_piece(color_layer, height_layer, level):
	"""Draws one piece of junk, repeated across the borders so that the texture tiles."""
	x, y, angle = random.random() * SIZE, random.random() * SIZE, random.random() * math.tau
	color = shade(random.choice(COLORS), random.uniform(0.75, 1.1))
	kind = random.choices(["can", "plank", "pipe", "sheet", "bag", "box", "tyre", "bits"], [5, 5, 4, 4, 3, 3, 1, 6])[0]
	parts = []  # polygon, colour, additional height
	if kind == "can":
		w, h = random.uniform(24, 34), random.uniform(14, 18)
		for i, light in enumerate([0.6, 0.95, 1.25, 1.0, 0.7]):
			band = [(-w, -h + i * h * 0.4), (w, -h + i * h * 0.4), (w, -h + (i + 1) * h * 0.4), (-w, -h + (i + 1) * h * 0.4)]
			parts.append((band, shade(color, light), [2, 10, 16, 10, 2][i]))
		parts.append(([(w * 0.86, -h), (w, -h), (w, h), (w * 0.86, h)], (205, 208, 212), 12))
	elif kind == "plank":
		w, h = random.uniform(60, 130), random.uniform(9, 17)
		parts.append((rectangle(w, h), shade((172, 128, 84), random.uniform(0.6, 1.1)), 8))
		parts.append(([(-w, -1), (w, -2), (w, 0), (-w, 1)], (84, 60, 40), 3))
	elif kind == "pipe":
		w, h = random.uniform(60, 150), random.uniform(5, 10)
		for i, light in enumerate([0.55, 1.2, 0.8]):
			parts.append(([(-w, -h + i * h * 0.67), (w, -h + i * h * 0.67), (w, -h + (i + 1) * h * 0.67), (-w, -h + (i + 1) * h * 0.67)],
				shade(color, light), [4, 14, 6][i]))
	elif kind == "sheet":
		w, h = random.uniform(40, 90), random.uniform(30, 60)
		ribs = 6
		for i in range(ribs):
			left, right = -w + 2 * w * i / ribs, -w + 2 * w * (i + 1) / ribs
			parts.append(([(left, -h), (right, -h), (right, h), (left, h)], shade(color, 1.08 if i % 2 else 0.78), 10 if i % 2 else 4))
	elif kind == "bag":
		r = random.uniform(30, 62)
		base = random.choice([(48, 50, 56), (66, 88, 124), (210, 210, 205), (60, 60, 62)])
		parts.append((blob(r), base, 8))
		parts.append((blob(r * 0.62), shade(base, 1.25), 16))
		parts.append((blob(r * 0.25), shade(base, 1.6), 22))
	elif kind == "box":
		w, h = random.uniform(30, 60), random.uniform(24, 46)
		carton = shade((186, 146, 98), random.uniform(0.75, 1.1))
		parts.append((rectangle(w, h), carton, 12))
		parts.append((rectangle(w, 4), shade(carton, 1.25), 13))
		parts.append((rectangle(w * 0.3, h * 0.3), shade(carton, 0.72), 12))
	elif kind == "tyre":
		r = random.uniform(44, 60)
		ring = lambda q: [(math.cos(a) * q, math.sin(a) * q) for a in np.linspace(0, math.tau, 26, endpoint=False)]
		parts += [(ring(r), (40, 40, 43), 10), (ring(r * 0.82), (62, 62, 66), 16), (ring(r * 0.55), (24, 24, 26), 2)]
	else:
		for _ in range(5):
			w, h = random.uniform(3, 12), random.uniform(2, 7)
			dx, dy = random.uniform(-40, 40), random.uniform(-40, 40)
			parts.append(([(px + dx, py + dy) for px, py in rectangle(w, h)], shade(random.choice(COLORS), 1.0), 6))
	for ox in (-SIZE, 0, SIZE):
		for oy in (-SIZE, 0, SIZE):
			if not (-170 < x + ox < SIZE + 170 and -170 < y + oy < SIZE + 170):
				continue
			if kind != "bits":
				shadow = turned([(px * 1.04, py * 1.1) for px, py in parts[0][0]] if kind not in ("can", "pipe", "sheet")
					else rectangle(w * 1.03, h * 1.12), angle, x + ox + 5, y + oy + 7)
				color_layer.polygon(shadow, fill=(26, 24, 24))
			for polygon, fill, rise in parts:
				place = turned(polygon, angle, x + ox, y + oy)
				color_layer.polygon(place, fill=fill)
				height_layer.polygon(place, fill=min(255, level + rise * 4))


def make_junk():
	color = Image.new("RGB", (SIZE, SIZE), (52, 47, 43))
	height = Image.new("L", (SIZE, SIZE), 20)
	color_layer, height_layer = ImageDraw.Draw(color), ImageDraw.Draw(height)
	count = 1500
	for i in range(count):
		draw_piece(color_layer, height_layer, 20 + int(120 * i / count))
	grime = np.random.default_rng(4).normal(0, 1, (SIZE // 8, SIZE // 8))
	grime = np.asarray(Image.fromarray(np.uint8(np.clip(grime * 40 + 128, 0, 255))).resize((SIZE, SIZE), Image.BICUBIC), np.float32)
	pixels = np.asarray(color, np.float32) * (0.82 + 0.36 * grime[..., None] / 255)
	Image.fromarray(np.uint8(np.clip(pixels, 0, 255))).save(OUT / "junk.jpg", quality=88)
	soft = np.asarray(height.filter(ImageFilter.GaussianBlur(1.6)), np.float32)
	dx = np.roll(soft, 1, 1) - np.roll(soft, -1, 1)
	dy = np.roll(soft, -1, 0) - np.roll(soft, 1, 0)
	normal = np.dstack([dx * 0.045, dy * 0.045, np.ones_like(soft)])
	normal /= np.linalg.norm(normal, axis=2, keepdims=True)
	Image.fromarray(np.uint8(normal * 127 + 128)).save(OUT / "junk_normal.png")


def make_gravel():
	size = 512
	image = Image.new("RGB", (size, size), (150, 140, 126))
	layer = ImageDraw.Draw(image)
	for i in range(5200):
		x, y, r = random.random() * size, random.random() * size, random.uniform(1.5, 6)
		tone = random.uniform(0.72, 1.18)
		stone = shade(random.choice([(150, 140, 126), (160, 152, 140), (132, 124, 114), (146, 132, 112)]), tone)
		for ox in (-size, 0, size):
			for oy in (-size, 0, size):
				layer.ellipse([x + ox - r, y + oy - r * 0.8, x + ox + r, y + oy + r * 0.8], fill=stone)
	image.save(OUT / "gravel.jpg", quality=86)


OUT.mkdir(exist_ok=True)
make_junk()
make_gravel()
