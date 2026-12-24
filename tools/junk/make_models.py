"""Builds the 3D models of all junk objects with Blender and saves them as models/junk.glb.

usage: python3 tools/junk/make_models.py   (needs the Python package "bpy")

Sizes are in metres. Small things are bigger than in reality, so that they stay visible.
Every model stands on the ground plane, is centred at its middle and uses one shared texture atlas.
"""
import json
import random
from math import atan2, cos, pi, sin, sqrt
from pathlib import Path

import bpy
from mathutils import Euler, Vector, noise

ROOT = Path(__file__).resolve().parents[2]
PLACES = json.loads((ROOT / "tools/junk/places.json").read_text())
GRID = 8
EDGE = 0.025  # Stay away from the neighbouring tiles.
FRONT, BACK, LEFT, RIGHT, TOP, BOTTOM = range(6)


class Tile:
    """A place in the atlas, or a part of it. `mirror` repeats it back and forth."""

    def __init__(self, name, crop=(0.0, 0.0, 1.0, 1.0), repeat=(1, 1), turned=False):
        self.column, self.row = PLACES[name]
        self.crop, self.repeat, self.turned = crop, repeat, turned

    def uv(self, u, v):
        if self.turned:
            u, v = v, 1.0 - u
        points = []
        for value, count, low, high in ((u, self.repeat[0], self.crop[0], self.crop[2]), (v, self.repeat[1], self.crop[1], self.crop[3])):
            value *= count
            fold = value % 2.0
            value = value if count == 1 else (fold if fold <= 1.0 else 2.0 - fold)
            points.append(EDGE + (low + value * (high - low)) * (1.0 - 2.0 * EDGE))
        return (self.column + points[0]) / GRID, 1.0 - (self.row + 1.0 - points[1]) / GRID


def piece(name, size=0.4):
    """A random part of a tile, for surfaces that show only a bit of the material."""
    x, y = random.uniform(0.0, 1.0 - size), random.uniform(0.0, 1.0 - size)
    return Tile(name, (x, y, x + size, y + size))


def tile(value):
    return Tile(value) if isinstance(value, str) else value


class Shape:
    def __init__(self):
        self.points, self.faces, self.uvs = [], [], []

    def grid(self, place, across, along, look, uv=None):
        """A sheet of quads. place(u, v) and uv(u, v) take values from 0 to 1."""
        look = tile(look)
        start = len(self.points)
        us = across if isinstance(across, list) else [i / across for i in range(across + 1)]
        vs = along if isinstance(along, list) else [i / along for i in range(along + 1)]
        spots = []
        for v in vs:
            for u in us:
                self.points.append(Vector(place(u, v)))
                spots.append(look.uv(*(uv(u, v) if uv else (u, v))))
        width = len(us)
        for j in range(len(vs) - 1):
            for i in range(width - 1):
                a = j * width + i
                corners = (a, a + 1, a + width + 1, a + width)
                self.faces.append([start + c for c in corners])
                self.uvs.append([spots[c] for c in corners])
        return self

    def add(self, other, at=(0, 0, 0), turn=(0, 0, 0), scale=(1, 1, 1)):
        start = len(self.points)
        rotation = Euler(turn).to_matrix()
        for point in other.points:
            self.points.append(rotation @ (point * Vector(scale)) + Vector(at))
        self.faces += [[start + i for i in face] for face in other.faces]
        self.uvs += other.uvs
        return self

    def bend(self, change):
        self.points = [Vector(change(p)) for p in self.points]
        return self

    def dent(self, amount, frequency=3.0, seed=0.0):
        shift = Vector((seed * 7.1, seed * 3.7, seed * 1.3))
        return self.bend(lambda p: p + noise.noise_vector(p * frequency + shift) * amount)


def box(size, looks, radius=0.0, cuts=0):
    """A box with rounded edges. `looks` is one tile or a dict with tiles per side and None as default."""
    shape = Shape()
    half = Vector(size) / 2.0
    radius = min(radius, min(half) * 0.98)
    sides = {
        FRONT: ((1, 0, 0), (0, 0, 1), (0, -1, 0)), BACK: ((-1, 0, 0), (0, 0, 1), (0, 1, 0)),
        LEFT: ((0, -1, 0), (0, 0, 1), (-1, 0, 0)), RIGHT: ((0, 1, 0), (0, 0, 1), (1, 0, 0)),
        TOP: ((1, 0, 0), (0, 1, 0), (0, 0, 1)), BOTTOM: ((-1, 0, 0), (0, 1, 0), (0, 0, -1)),
    }
    for side, axes in sides.items():
        look = looks.get(side, looks.get(None)) if isinstance(looks, dict) else looks
        if look is None:
            continue
        if isinstance(look, str) and side not in (looks if isinstance(looks, dict) else {}):
            look = piece(look, 0.7)
        right, up, out = (Vector(axis) for axis in axes)
        width, height = abs(right.dot(half)), abs(up.dot(half))

        def lines(extent):
            if radius <= 0.0:
                return [i / (cuts + 1) for i in range(cuts + 2)]
            edge = radius / (2.0 * extent)
            inner = [edge + (1.0 - 2.0 * edge) * i / (cuts + 1) for i in range(cuts + 2)]
            return [0.0] + inner + [1.0]

        def place(u, v):
            point = right * (u * 2.0 - 1.0) * width + up * (v * 2.0 - 1.0) * height + out * abs(out.dot(half))
            if radius <= 0.0:
                return point
            core = Vector([max(min(point[i], half[i] - radius), radius - half[i]) for i in range(3)])
            away = point - core
            return core + away.normalized() * radius
        shape.grid(place, lines(width), lines(height), look)
    return shape


def lathe(profile, look, sides=16, squash=1.0, arc=1.0):
    """Turns a line of (radius, height) points around the z axis."""
    look = tile(look)
    lengths = [0.0]
    for (r1, z1), (r2, z2) in zip(profile, profile[1:]):
        lengths.append(lengths[-1] + sqrt((r2 - r1) ** 2 + (z2 - z1) ** 2))
    total = lengths[-1]
    steps = [length / total for length in lengths]

    def place(u, v):
        index = min(range(len(steps)), key=lambda i: abs(steps[i] - v))
        radius, height = profile[index]
        angle = u * 2.0 * pi * arc
        return radius * sin(angle), -radius * cos(angle) * squash, height
    return Shape().grid(place, sides, steps, look)


def disc(radius, height, look, sides=16, bulge=0.0, up=True, squash=1.0, rings=1):
    """A round cap that shows a tile straight from above."""
    def place(u, v):
        angle = (u if up else -u) * 2.0 * pi
        return v * radius * cos(angle), v * radius * sin(angle) * squash, height + bulge * (1.0 - v * v)

    def flat(u, v):
        angle = (u if up else -u) * 2.0 * pi
        return 0.5 + 0.5 * v * cos(angle), 0.5 + 0.5 * v * sin(angle)
    return Shape().grid(place, sides, [1.0 - i / rings for i in range(rings + 1)], look, flat)


def tube(path, radius, look, sides=7):
    """A pipe along a line of points."""
    path = [Vector(p) for p in path]
    frames = []
    side = None
    for i, point in enumerate(path):
        way = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        if side is None:
            side = way.orthogonal().normalized()
        side = (side - way * side.dot(way)).normalized()
        frames.append((point, side, way.cross(side)))
    count = len(path) - 1

    def place(u, v):
        point, right, up = frames[round(v * count)]
        angle = -u * 2.0 * pi
        return point + (right * cos(angle) + up * sin(angle)) * radius
    return Shape().grid(place, sides, count, look)


def plate(place, across, along, look, back, thickness=0.012):
    """A bent sheet with a front and a back."""
    def behind(u, v):
        step = 0.01
        here = Vector(place(u, v))
        right = Vector(place(min(u + step, 1.0), v)) - Vector(place(max(u - step, 0.0), v))
        up = Vector(place(u, min(v + step, 1.0))) - Vector(place(u, max(v - step, 0.0)))
        return here - right.cross(up).normalized() * thickness
    shape = Shape().grid(place, across, along, look)
    return shape.grid(lambda u, v: behind(1.0 - u, v), across, along, back)


def curve(points, steps=4):
    """Rounds the corners of a path."""
    points = [Vector(p) for p in points]
    result = [points[0]]
    for a, b, c in zip(points, points[1:], points[2:]):
        start, end = b.lerp(a, 0.35), b.lerp(c, 0.35)
        for i in range(steps + 1):
            t = i / steps
            result.append(start.lerp(b, t).lerp(b.lerp(end, t), t))
    return result + [points[-1]]


def crop(name, left, bottom, right, top):
    return Tile(name, (left, bottom, right, top))


# ---------------------------------------------------------------- household

def box_closed():
    looks = {TOP: "cardboard", FRONT: "fragile", BACK: "fragile", None: crop("cardboard", 0.03, 0.05, 0.4, 0.95)}
    return box((0.56, 0.42, 0.4), looks, 0.012, 2).dent(0.035, 2.4, 1)


def box_open():
    shape = Shape()
    inside = crop("cardboard", 0.03, 0.05, 0.4, 0.95)
    for y, print_side in ((-0.2, FRONT), (0.2, BACK)):
        shape.add(box((0.52, 0.012, 0.34), {print_side: "fragile", None: inside}), (0, y, 0.17))
        shape.add(box((0.5, 0.01, 0.2), inside), (0, y * 1.38, 0.38), (0.9 * (1 if y < 0 else -1), 0, 0))
    for x in (-0.26, 0.26):
        shape.add(box((0.012, 0.4, 0.34), inside), (x, 0, 0.17))
        shape.add(box((0.2, 0.38, 0.01), inside), (x * 1.32, 0, 0.3), (0, 0.6 * (1 if x > 0 else -1), 0))
    shape.add(box((0.52, 0.4, 0.012), inside), (0, 0, 0.006))
    return shape.dent(0.03, 2.5, 2)


def bag(look, seed):
    random.seed(seed)

    def place(u, v):
        angle = u * 2.0 * pi
        high = v
        radius = 0.33 * sqrt(max(1.0 - (high * 2.0 - 0.86) ** 2 / 1.32, 0.0)) if high < 0.86 else 0.05 + (high - 0.86) * 0.55
        if v == 0.0:
            radius = 0.0
        folds = 1.0 + 0.10 * sin(angle * 7.0 + seed) * high ** 2
        return radius * folds * sin(angle), -radius * folds * cos(angle), high * 0.62
    heights = [0.0, 0.03, 0.12, 0.24, 0.38, 0.52, 0.65, 0.76, 0.84, 0.88, 0.94, 1.0]
    shape = Shape().grid(place, 20, heights, Tile(look, repeat=(2, 1)))
    return shape.dent(0.10, 3.4, seed).dent(0.05, 8.0, seed + 3)


def food_can(label, open_lid):
    r, h = 0.085, 0.24
    shape = lathe([(r, 0.02), (r, h - 0.02)], Tile(label, repeat=(2, 1)), 16)
    shape.add(lathe([(r * 0.93, 0.0), (r * 1.03, 0.004), (r * 1.03, 0.014), (r, 0.02)], piece("tin", 0.3), 16))
    shape.add(lathe([(r, h - 0.02), (r * 1.03, h - 0.014), (r * 1.03, h), (r * 0.94, h - 0.002)], piece("tin", 0.3), 16))
    shape.add(disc(r * 0.95, 0.003, piece("tin", 0.4), 16, up=False))
    if open_lid:
        shape.add(lathe([(r * 0.94, h), (r * 0.94, 0.03)], piece("steel", 0.3), 16))
        shape.add(disc(r * 0.94, 0.03, piece("rust", 0.3), 16))
        shape.add(disc(r * 0.92, 0.0, piece("tin", 0.4), 16), (0, r * 1.02, h + r * 0.75), (1.25, 0, 0))
        shape.add(disc(r * 0.92, 0.0, piece("tin", 0.4), 16, up=False), (0, r * 1.02, h + r * 0.75), (1.25, 0, 0))
    else:
        shape.add(disc(r * 0.95, h - 0.006, piece("tin", 0.4), 16))
    return shape.dent(0.018, 9.0, 4 if open_lid else 5)


def drink_can(label, crush, seed):
    r, h = 0.075, 0.25
    shape = lathe([(r, 0.022), (r, 0.08), (r, 0.12), (r, 0.17), (r, h - 0.03)], Tile(label, repeat=(2, 1)), 16)
    shape.add(lathe([(r * 0.72, 0.0), (r * 0.8, 0.0), (r, 0.022)], piece("tin", 0.3), 16))
    shape.add(lathe([(r, h - 0.03), (r * 0.84, h - 0.004), (r * 0.84, h), (r * 0.76, h - 0.006)], piece("tin", 0.3), 16))
    shape.add(disc(r * 0.78, h - 0.007, piece("tin", 0.4), 16)).add(disc(r * 0.74, 0.004, piece("tin", 0.4), 16, up=False))
    shape.add(box((0.03, 0.05, 0.004), "tin"), (0, -0.012, h - 0.002), (0.12, 0, 0))
    if crush == 1:
        shape.bend(lambda p: Vector((p.x * (1.0 - 0.5 * sin(pi * p.z / h) ** 2) + 0.03 * sin(pi * p.z / h), p.y * (1.0 + 0.12 * sin(pi * p.z / h)), p.z * 0.9)))
        shape.dent(0.03, 14.0, seed)
    if crush == 2:
        shape.bend(lambda p: Vector((p.x * (1.0 + 0.25 * sin(p.z * 60.0)), p.y * (1.0 + 0.2 * cos(p.z * 55.0)), p.z * 0.42)))
        shape.dent(0.03, 14.0, seed)
    return shape


def juice():
    side = crop("juice", 0.0, 0.0, 0.16, 0.5)
    return box((0.2, 0.13, 0.32), {FRONT: "juice", BACK: "juice", None: side}, 0.006, 1).dent(0.03, 5.0, 7)


def milk():
    front = {FRONT: crop("milk", 0, 0, 1, 1), BACK: crop("milk", 0, 0, 1, 1), None: crop("milk", 0.02, 0.62, 0.2, 0.98)}
    shape = box((0.18, 0.18, 0.28), front, 0.005, 1)
    roof = crop("milk", 0.02, 0.9, 0.2, 0.99)
    for sign in (-1, 1):
        shape.grid(lambda u, v: ((u - 0.5) * 0.18 * -sign, sign * 0.09 * (1 - v), 0.14 + 0.08 * v), 2, 1, roof)
        shape.grid(lambda u, v: (sign * 0.09 * (1 - 0.35 * v), (u - 0.5) * 0.18 * sign * (1 - v), 0.14 + 0.08 * v), 2, 1, roof)
    shape.add(box((0.18, 0.012, 0.05), roof), (0, 0, 0.24))
    shape.add(lathe([(0.03, 0.0), (0.03, 0.03), (0.0, 0.03)], piece("white_plastic", 0.2), 10), (0, -0.05, 0.175), (0.85, 0, 0))
    return shape.dent(0.025, 5.0, 8)


def pizza_box():
    looks = {TOP: "pizza", None: crop("cardboard", 0.03, 0.05, 0.4, 0.95)}
    shape = box((0.44, 0.44, 0.05), looks, 0.004, 3)
    return shape.bend(lambda p: p + Vector((0, 0, 0.05 * (p.x * 2) ** 2 + 0.03 * sin(p.y * 6)))).dent(0.02, 4.0, 9)


def cereal():
    side = crop("cereal", 0.02, 0.86, 0.3, 0.98)
    return box((0.26, 0.09, 0.36), {FRONT: "cereal", BACK: "cereal", None: side}, 0.005, 2).dent(0.045, 5.0, 10)


def detergent():
    body = "red_plastic"
    outline = [(0.0, 0.0), (0.12, 0.0), (0.135, 0.02), (0.135, 0.24), (0.11, 0.3), (0.05, 0.35), (0.04, 0.38)]
    shape = lathe(outline, piece(body, 0.6), 16, 0.6)
    for turn in (0.0, pi):
        shape.add(Shape().grid(lambda u, v: (0.137 * sin((u - 0.5) * 2.0), -0.137 * 0.61 * cos((u - 0.5) * 2.0), 0.03 + 0.2 * v), 6, 1, "detergent"), turn=(0, 0, turn))
    shape.add(lathe([(0.05, 0.37), (0.05, 0.43), (0.045, 0.44), (0.0, 0.44)], piece("white_plastic", 0.3), 12))
    return shape.dent(0.02, 6.0, 11)


def bottle(look, cap):
    outline = [(0.0, 0.01), (0.06, 0.0), (0.068, 0.012), (0.068, 0.2), (0.06, 0.235), (0.028, 0.29), (0.025, 0.36), (0.03, 0.365), (0.03, 0.378), (0.018, 0.38)]
    shape = lathe(outline, Tile(look, (0.1, 0.1, 0.9, 0.9)), 14)
    label = "lemonade" if cap else "newspaper"
    shape.add(lathe([(0.0695, 0.06), (0.0695, 0.16)], Tile(label, (0.05, 0.25, 0.95, 0.75), (2, 1)), 14))
    if cap:
        shape.add(lathe([(0.032, 0.35), (0.032, 0.385), (0.0, 0.385)], piece("tin", 0.2), 10))
    return shape


def pet_bottle():
    outline = [(0.0, 0.015), (0.05, 0.0), (0.075, 0.03), (0.075, 0.08), (0.068, 0.09), (0.075, 0.1), (0.075, 0.13), (0.068, 0.14), (0.075, 0.15), (0.075, 0.25), (0.05, 0.31), (0.025, 0.35), (0.025, 0.38)]
    shape = lathe(outline, Tile("clear_plastic", (0.1, 0.1, 0.9, 0.9)), 14)
    shape.add(lathe([(0.077, 0.16), (0.077, 0.24)], Tile("cola", (0.1, 0.25, 0.9, 0.8), (2, 1)), 14))
    shape.add(lathe([(0.032, 0.37), (0.032, 0.405), (0.0, 0.405)], piece("red_plastic", 0.2), 10))
    shape.bend(lambda p: Vector((p.x * (1 - 0.35 * sin(pi * p.z / 0.4) ** 2), p.y, p.z)))
    return shape.dent(0.03, 9.0, 12)


def newspapers():
    edge = Tile("newspaper", (0.1, 0.4, 0.9, 0.46))
    shape = box((0.34, 0.44, 0.15), {TOP: "newspaper", BOTTOM: "newspaper", None: edge}, 0.0, 2)
    shape.bend(lambda p: p + Vector((0.025 * sin(p.z * 70), 0.02 * sin(p.z * 95 + 1), 0)))
    shape.add(box((0.35, 0.012, 0.157), piece("white_plastic", 0.1)), (0.01, 0.03, 0))
    shape.add(box((0.012, 0.45, 0.157), piece("white_plastic", 0.1)), (0.02, 0, 0))
    return shape


def board(length, width, height, name, broken=False, cuts=0):
    looks = {TOP: name, BOTTOM: name, FRONT: crop(name, 0, 0.1, 1, 0.35), BACK: crop(name, 0, 0.6, 1, 0.85), None: crop("wood_dark", 0.1, 0.1, 0.3, 0.4)}
    shape = box((length, width, height), looks, 0.0, cuts)
    if broken:
        shape.bend(lambda p: p + (Vector((0.16 * noise.noise(Vector((p.y * 40, p.z * 60, 0))), 0, 0)) if p.x > length * 0.45 else Vector()))
    return shape


def plank():
    return board(1.15, 0.14, 0.035, "plank_a", cuts=2).bend(lambda p: p + Vector((0, 0, 0.05 * p.x * p.x)))


def plank_broken():
    return board(0.72, 0.17, 0.03, "plank_b", True, 2)


def pallet():
    shape = Shape()
    for i in range(5):
        if i != 3:
            shape.add(board(1.1, 0.12, 0.022, "plank_a" if i % 2 else "plank_b"), (0, -0.34 + i * 0.17, 0.125), (0, 0, random.uniform(-0.02, 0.02)))
    for x in (-0.48, 0.0, 0.48):
        shape.add(box((0.1, 0.8, 0.09), {None: crop("plank_a", 0, 0.1, 1, 0.5)}), (x, 0, 0.068))
        shape.add(box((0.1, 0.8, 0.02), {None: crop("plank_b", 0, 0.1, 1, 0.5)}), (x, 0, 0.01))
    return shape


def pillow(width, height, thick, look, seed, crumple):
    shape = Shape()
    for sign in (1, -1):
        def place(u, v):
            a, b = u * 2 - 1, v * 2 - 1
            swell = max((1 - a ** 4) * (1 - b ** 4), 0.0) ** 0.5
            pinch = 1.0 - 0.06 * (1 - swell)
            return sign * a * width / 2 * pinch, b * height / 2 * pinch, sign * thick / 2 * swell
        shape.grid(place, 8, 8, look)
    return shape.dent(crumple, 7.0, seed)


def chips():
    return pillow(0.26, 0.34, 0.1, "chips", 13, 0.05)


def cushion():
    return pillow(0.55, 0.55, 0.2, "fabric", 14, 0.06)


def suitcase():
    shape = box((0.62, 0.18, 0.44), "leather", 0.035, 2)
    shape.add(box((0.63, 0.012, 0.45), "wood_dark", 0.005))
    shape.add(tube(curve([(-0.08, 0, 0.21), (-0.08, 0, 0.27), (0.08, 0, 0.27), (0.08, 0, 0.21)]), 0.014, piece("wood_dark", 0.3)))
    for x in (-0.2, 0.2):
        shape.add(box((0.05, 0.03, 0.05), "gold", 0.005), (x, -0.005, 0.215))
        shape.add(box((0.035, 0.19, 0.45), "wood_dark", 0.004), (x, 0, 0))
    return shape.dent(0.02, 4.0, 15)


def crate():
    shape = Shape()
    look = "orange_plastic"
    for y in (-0.17, 0.17):
        for z in (0.03, 0.12, 0.21, 0.28):
            shape.add(box((0.5, 0.018, 0.05), look), (0, y, z))
        for x in (-0.24, -0.08, 0.08, 0.24):
            shape.add(box((0.03, 0.024, 0.3), look), (x, y, 0.15))
    for x in (-0.25, 0.25):
        for z in (0.03, 0.12, 0.28):
            shape.add(box((0.018, 0.34, 0.05), look), (x, 0, z))
        for y in (-0.08, 0.08):
            shape.add(box((0.024, 0.03, 0.3), look), (x, y, 0.15))
    return shape.add(box((0.5, 0.34, 0.012), look), (0, 0, 0.01))


def cone():
    outline = [(0.14, 0.03), (0.115, 0.13), (0.08, 0.27), (0.045, 0.41), (0.025, 0.5), (0.0, 0.5)]
    shape = lathe(outline, piece("orange_plastic", 0.8), 16)
    shape.add(lathe([(0.112, 0.15), (0.082, 0.27)], piece("white_plastic", 0.4), 16))
    shape.add(lathe([(0.067, 0.33), (0.05, 0.4)], piece("white_plastic", 0.4), 16))
    shape.add(box((0.36, 0.36, 0.035), "orange_plastic", 0.012), (0, 0, 0.018))
    return shape.bend(lambda p: p + Vector((0.12 * max(p.z - 0.2, 0) ** 1.5, 0, 0)))


def toilet():
    outline = [(0.0, 0.0), (0.13, 0.0), (0.12, 0.03), (0.09, 0.12), (0.11, 0.22), (0.17, 0.31), (0.19, 0.36), (0.19, 0.38), (0.13, 0.375), (0.1, 0.3), (0.05, 0.24), (0.0, 0.23)]
    shape = lathe(outline, Tile("enamel", (0.05, 0.05, 0.95, 0.95)), 18, 1.25)
    shape.add(box((0.38, 0.17, 0.34), "enamel", 0.025), (0, 0.27, 0.52))
    shape.add(box((0.2, 0.2, 0.36), "enamel", 0.03), (0, 0.2, 0.18))
    shape.add(box((0.4, 0.19, 0.035), "enamel", 0.012), (0, 0.27, 0.705))
    shape.add(lathe([(0.025, 0.0), (0.025, 0.02), (0.0, 0.02)], piece("tin", 0.2), 10), (0, 0.27, 0.72))
    seat = lathe([(0.12, 0.0), (0.12, 0.02), (0.195, 0.02), (0.2, 0.0)], piece("wood_dark", 0.6), 18, 1.25)
    return shape.add(seat, (0.02, 0.0, 0.385), (0.05, 0.0, 0.15))


# ---------------------------------------------------------------- rusty things

def oil_can():
    looks = {FRONT: "oil", BACK: "oil", None: crop("oil", 0.02, 0.88, 0.1, 0.98)}
    shape = box((0.28, 0.12, 0.36), looks, 0.012, 2)
    shape.add(lathe([(0.03, 0.0), (0.03, 0.035), (0.0, 0.035)], piece("red_plastic", 0.2), 10), (-0.08, 0, 0.18))
    shape.add(tube(curve([(0.02, 0, 0.175), (0.02, 0, 0.22), (0.11, 0, 0.22), (0.11, 0, 0.175)], 3), 0.011, piece("dark_plastic", 0.3), 6))
    return shape.dent(0.035, 6.0, 16)


def paint_bucket():
    r, h = 0.15, 0.3
    shape = lathe([(r, 0.02), (r, h - 0.02)], Tile("paint", repeat=(2, 1)), 20)
    shape.add(lathe([(r * 0.95, 0.0), (r * 1.02, 0.004), (r, 0.02)], piece("tin", 0.3), 20))
    shape.add(lathe([(r, h - 0.02), (r * 1.04, h - 0.012), (r * 1.04, h), (r * 0.9, h - 0.004), (r * 0.9, h - 0.08)], piece("tin", 0.4), 20))
    shape.add(disc(r * 0.92, h - 0.08, piece("blue_plastic", 0.4), 20)).add(disc(r * 0.97, 0.004, piece("rust", 0.4), 20, up=False))
    handle = [(r * 1.02 * cos(a), -0.1 * sin(a) - 0.02, h - 0.03 - 0.17 * sin(a)) for a in [pi * i / 8 for i in range(9)]]
    return shape.add(tube(handle, 0.006, piece("steel", 0.3), 5)).dent(0.03, 5.0, 17)


def bottle_crate():
    shape = crate()
    for i in range(3):
        for j in range(2):
            look = "green_glass" if (i + j) % 2 else "brown_glass"
            shape.add(bottle(look, True), (-0.16 + i * 0.16, -0.085 + j * 0.17, 0.02), (0, 0, i * 1.3 + j), (0.95, 0.95, 1.0))
    return shape


def flat_tin(label, radius, height, sides):
    shape = lathe([(radius * 0.97, 0.0), (radius, 0.006), (radius, height * 0.6), (radius * 1.02, height * 0.6), (radius * 1.02, height - 0.006), (radius * 0.98, height)], Tile(label, (0.0, 0.03, 1.0, 0.1), (4, 1)), sides)
    shape.add(disc(radius * 0.98, height, label, sides)).add(disc(radius * 0.97, 0.0, piece("tin", 0.5), sides, up=False))
    return shape.dent(0.015, 7.0, radius * 10)


def tyre():
    outer, inner, half = 0.37, 0.215, 0.115
    shape = lathe([(outer - 0.012, -half * 0.86), (outer, -half * 0.55), (outer, half * 0.55), (outer - 0.012, half * 0.86)], Tile("tread", (0.05, 0.0, 0.95, 1.0), (1, 9), True), 26)
    for sign in (-1, 1):
        ring = [(outer - 0.012, half * 0.86), (outer - 0.04, half), (inner + 0.05, half * 1.02), (inner, half * 0.8), (inner + 0.01, half * 0.6), (outer - 0.05, half * 0.55)]
        points = [(r, sign * z) for r, z in ring]
        shape.add(lathe(points if sign > 0 else points, Tile("rubber", (0.05, 0.05, 0.95, 0.95)), 26))
    return shape


def wheel():
    shape = tyre()
    shape.add(disc(0.225, 0.07, "rim", 26, bulge=0.02, rings=2))
    shape.add(disc(0.225, -0.05, piece("rust", 0.8), 26, up=False))
    return shape.add(lathe([(0.225, -0.05), (0.225, 0.07)], piece("steel", 0.6), 26))


def corrugated(look, back, seed):
    def place(u, v):
        x, y = (u - 0.5) * 0.95, (v - 0.5) * 0.75
        lift = 0.028 * sin(u * 2 * pi * 7) + 0.25 * max(u - 0.62, 0) ** 1.4 + 0.05 * sin(v * 3 + seed)
        return x, y, lift
    return plate(place, 42, 4, look, back).dent(0.05, 2.5, seed)


def pipe():
    path = curve([(-0.5, 0, 0), (0.25, 0, 0), (0.42, 0, 0.3)], 5)
    shape = tube(path, 0.055, Tile("rust", (0, 0, 1, 1), (1, 2)), 12)
    for x in (-0.5, -0.42):
        shape.add(lathe([(0.055, 0.0), (0.09, 0.0), (0.09, 0.03), (0.055, 0.03)], piece("rust", 0.4), 14), (x, 0, 0), (0, pi / 2, 0))
    shape.add(disc(0.054, 0.0, crop("rubber", 0.2, 0.2, 0.4, 0.4), 12, up=False), (-0.497, 0, 0), (0, pi / 2, 0))
    return shape.add(disc(0.054, 0.0, crop("rubber", 0.2, 0.2, 0.4, 0.4), 12), (0.418, 0, 0.297), (0, 0.51, 0))


def barrel(look, seed):
    r, h = 0.3, 0.88
    outline = [(r * 0.97, 0.0), (r * 1.03, 0.01), (r * 1.03, 0.025), (r, 0.03), (r, 0.27), (r * 1.05, 0.29), (r, 0.31), (r, 0.44), (r, 0.57), (r * 1.05, 0.59), (r, 0.61), (r, 0.85), (r * 1.03, 0.855), (r * 1.03, h), (r * 0.97, h), (r * 0.96, h - 0.02)]
    shape = lathe(outline, Tile(look, repeat=(2, 1)), 24)
    shape.add(disc(r * 0.97, h - 0.02, look, 24, rings=2)).add(disc(r * 0.97, 0.004, look, 24, up=False))
    shape.add(lathe([(0.04, 0.0), (0.04, 0.025), (0.0, 0.025)], piece("tin", 0.2), 8), (0.17, 0.08, h - 0.02))
    return shape.dent(0.09, 2.6, seed).dent(0.03, 7.0, seed)


def gear():
    teeth, look = 12, "rust"

    def radius(u):
        phase = (u * teeth) % 1.0
        return 0.27 if 0.25 <= phase < 0.75 else 0.215
    us = sorted({(i + offset) / teeth for i in range(teeth) for offset in (0.0, 0.2499, 0.25, 0.7499, 0.75)} | {1.0})
    shape = Shape()
    shape.grid(lambda u, v: (radius(u) * sin(u * 2 * pi), -radius(u) * cos(u * 2 * pi), (v - 0.5) * 0.09), us, 1, Tile(look, (0, 0.3, 1, 0.5)))
    for sign in (1, -1):
        def face(u, v):
            r = radius(u) * (1 - v) + 0.07 * v
            return sign * r * sin(u * 2 * pi), -r * cos(u * 2 * pi), sign * 0.045
        shape.grid(face, us, 1, look, lambda u, v: (0.5 + face(u, v)[0] * 1.7, 0.5 + face(u, v)[1] * 1.7))
    return shape.add(lathe([(0.07, 0.07), (0.1, 0.07), (0.1, -0.07), (0.07, -0.07), (0.07, 0.07)], piece("steel", 0.5), 14))


def beam():
    shape = Shape()
    for z in (-0.09, 0.09):
        shape.add(box((1.25, 0.17, 0.018), {None: "yellow_paint", TOP: "yellow_paint", BOTTOM: "yellow_paint"}, 0.003), (0, 0, z))
    shape.add(box((1.25, 0.016, 0.17), {FRONT: "yellow_paint", BACK: "yellow_paint", None: "rust"}))
    return shape


def exhaust():
    shape = lathe([(0.03, -0.27), (0.1, -0.24), (0.11, -0.22), (0.11, 0.22), (0.1, 0.24), (0.03, 0.27)], Tile("rust", repeat=(2, 1)), 16, 0.65)
    shape = Shape().add(shape, turn=(0, pi / 2, 0))
    shape.add(tube(curve([(0.25, 0, 0), (0.45, 0, 0), (0.55, 0.12, 0.05), (0.75, 0.12, 0.05)]), 0.032, piece("steel", 0.6), 9))
    return shape.add(tube(curve([(-0.25, 0, 0), (-0.42, 0, 0), (-0.52, -0.1, 0.12), (-0.6, -0.1, 0.3)]), 0.032, piece("rust", 0.6), 9))


# ---------------------------------------------------------------- scrap metal

def car_door():
    def skin(u, v):
        x = (u - 0.5) * (1.02 - 0.1 * v)
        return x, -0.09 * sin(pi * (0.15 + 0.8 * v)) - 0.02 * (v > 0.45), v * 0.62
    shape = plate(skin, 6, 7, "red_paint", "dark_plastic", 0.05)
    for u in (0.0, 1.0):
        shape.grid(lambda a, b: Vector(skin(u, b)) + Vector((0, 0.05 * (a if u else 1 - a), 0)), 1, 7, piece("rust", 0.3))
    frame = curve([(-0.45, -0.05, 0.6), (-0.3, 0.0, 1.0), (0.28, 0.0, 1.03), (0.45, -0.05, 0.6)], 3)
    shape.add(tube(frame, 0.024, piece("red_paint", 0.5), 6))
    shape.add(tube([(0.2, 0.0, 1.02), (0.22, -0.05, 0.6)], 0.014, piece("dark_plastic", 0.3), 5))
    shape.add(box((0.17, 0.03, 0.035), "tin", 0.012), (0.33, -0.11, 0.48))
    shape.add(box((0.14, 0.1, 0.1), "red_paint", 0.03), (-0.42, -0.14, 0.62))
    return shape.dent(0.05, 2.5, 21)


def hood():
    def skin(u, v):
        a, b = u * 2 - 1, v * 2 - 1
        fold = 0.12 * max(0.0, 1 - abs(b - 0.1 * a) * 3.5)
        return a * 0.62 * (1 - 0.06 * (b + 1)), b * 0.45, 0.1 * (1 - a * a) - 0.05 * b * b + fold
    return plate(skin, 10, 12, "blue_paint", piece("rust", 0.9), 0.02).dent(0.06, 2.3, 22)


def radiator():
    shape = box((0.62, 0.06, 0.46), {FRONT: "radiator", BACK: "radiator", None: "dark_plastic"}, 0.008, 2)
    for z in (-0.245, 0.245):
        shape.add(box((0.6, 0.08, 0.06), "dark_plastic", 0.02), (0, 0, z))
    shape.add(tube(curve([(-0.2, 0, 0.26), (-0.2, 0, 0.34), (-0.34, -0.06, 0.36)]), 0.026, piece("rubber", 0.4), 8))
    return shape.dent(0.05, 3.0, 23)


def bowl(tile_name, center, size, radius, depth, sides=20):
    """A dome or dish that continues the picture around it."""
    look = Tile(tile_name, (center[0] - size[0], center[1] - size[1], center[0] + size[0], center[1] + size[1]))
    return Shape().add(disc(radius, 0.0, look, sides, bulge=depth, rings=3), turn=(pi / 2, 0, 0))


def washer():
    shape = box((0.6, 0.56, 0.84), {FRONT: "washer", None: "enamel"}, 0.02, 1)
    ring = lathe([(0.205, 0.0), (0.2, 0.035), (0.165, 0.045), (0.15, 0.02)], piece("tin", 0.7), 24)
    shape.add(ring, (-0.01, -0.28, -0.0), (pi / 2, 0, 0))
    shape.add(bowl("washer", (0.485, 0.49), (0.23, 0.165), 0.152, 0.045), (-0.01, -0.295, 0.0))
    for x in (0.115, 0.215):
        shape.add(lathe([(0.03, 0.0), (0.026, 0.03), (0.0, 0.03)], piece("white_plastic", 0.2), 12), (x, -0.28, 0.33), (pi / 2, 0, 0))
    return shape.dent(0.045, 2.6, 24)


def fridge():
    mint = crop("fridge", 0.36, 0.1, 0.62, 0.5)
    shape = box((0.6, 0.55, 1.12), {FRONT: "fridge", None: mint}, 0.06, 1)
    shape.add(tube(curve([(-0.24, -0.26, 0.2), (-0.24, -0.33, 0.2), (-0.24, -0.33, 0.0), (-0.24, -0.26, 0.0)], 3), 0.016, piece("tin", 0.4), 7))
    shape.add(box((0.605, 0.012, 1.1), "dark_plastic"), (0, -0.2, 0))
    return shape.dent(0.05, 2.2, 25)


def stove():
    shape = box((0.6, 0.56, 0.8), {FRONT: "stove", TOP: "steel", None: "enamel"}, 0.012, 1)
    shape.add(tube([(-0.22, -0.31, 0.12), (0.22, -0.31, 0.12)], 0.013, piece("dark_plastic", 0.3), 8))
    for x in (-0.21, 0.21):
        shape.add(box((0.02, 0.05, 0.02), "tin"), (x, -0.295, 0.12))
    for x in (-0.14, 0.14):
        for y in (-0.12, 0.13):
            shape.add(lathe([(0.05, 0.0), (0.05, 0.02), (0.0, 0.025)], piece("dark_plastic", 0.3), 12), (x, y, 0.4))
            for turn in (0.0, pi / 2):
                shape.add(box((0.22, 0.012, 0.012), "rubber"), (x, y, 0.435), (0, 0, turn))
    for x in (-0.19, 0.0, 0.1, 0.2):
        shape.add(lathe([(0.026, 0.0), (0.022, 0.035), (0.0, 0.035)], piece("dark_plastic", 0.2), 10), (x, -0.28, 0.305), (pi / 2, 0, 0))
    return shape.dent(0.04, 2.4, 26)


def aircon():
    shape = box((0.82, 0.3, 0.56), {FRONT: "aircon", None: "zinc"}, 0.015, 1)
    shape.add(bowl("aircon", (0.36, 0.5), (0.31, 0.45), 0.25, 0.035, 24), (-0.115, -0.152, 0.0))
    for x in (-0.3, 0.3):
        shape.add(box((0.07, 0.34, 0.04), "steel"), (x, 0, -0.295))
    return shape.dent(0.045, 2.5, 27)


def motor():
    shape = box((0.5, 0.42, 0.36), {None: crop("engine", 0.1, 0.0, 0.7, 0.5), TOP: "engine", FRONT: "engine", BACK: "engine"}, 0.05, 2)
    for x in (-0.13, 0.13):
        shape.add(box((0.17, 0.44, 0.1), "steel", 0.03), (x, 0, 0.21), (0, 0.5 * (1 if x > 0 else -1), 0))
        for i in range(4):
            shape.add(tube(curve([(x * 2.0, -0.15 + i * 0.1, 0.12), (x * 2.6, -0.15 + i * 0.1, 0.1), (x * 2.7, -0.12 + i * 0.08, -0.12)], 2), 0.022, piece("rust", 0.3), 6))
    shape.add(lathe([(0.11, 0.0), (0.12, 0.05), (0.0, 0.07)], piece("rubber", 0.5), 16), (0, 0, 0.26))
    for x, z, r in ((0.0, -0.06, 0.1), (0.15, 0.08, 0.06), (-0.14, 0.06, 0.05)):
        shape.add(lathe([(r, 0.0), (r * 0.9, 0.02), (r, 0.04), (0.0, 0.04)], piece("steel", 0.4), 14), (x, -0.21, z), (pi / 2, 0, 0))
    return shape.add(tube(curve([(-0.15, -0.2, 0.2), (-0.05, -0.32, 0.25), (0.14, -0.3, 0.12), (0.2, -0.2, 0.0)]), 0.02, piece("rubber", 0.4), 7))


# ---------------------------------------------------------------- electronics

def television():
    shape = box((0.72, 0.34, 0.5), {FRONT: "tv", None: "wood_dark"}, 0.012, 1)
    shape.add(box((0.5, 0.2, 0.36), "dark_plastic", 0.05), (0, 0.24, -0.02))
    screen = Tile("tv", (0.09, 0.13, 0.65, 0.89))
    shape.grid(lambda u, v: (-0.36 + 0.72 * (0.09 + 0.56 * u), -0.17 - 0.035 * (1 - (2 * u - 1) ** 2) * (1 - (2 * v - 1) ** 2), -0.25 + 0.5 * (0.13 + 0.76 * v)), 6, 6, screen)
    for z in (0.14, 0.06):
        shape.add(lathe([(0.032, 0.0), (0.028, 0.035), (0.0, 0.035)], piece("dark_plastic", 0.2), 10), (0.275, -0.17, z), (pi / 2, 0, 0))
    for x, lean in ((-0.03, -0.55), (0.03, 0.4)):
        shape.add(tube([(x, 0.05, 0.25), (x + lean * 0.5, 0.05, 0.62)], 0.007, piece("tin", 0.3), 5))
    return shape


def microwave():
    shape = box((0.58, 0.38, 0.33), {FRONT: "microwave", None: "beige_plastic"}, 0.012, 1)
    shape.add(tube(curve([(0.135, -0.19, 0.11), (0.135, -0.225, 0.11), (0.135, -0.225, -0.1), (0.135, -0.19, -0.1)], 3), 0.012, piece("beige_plastic", 0.2), 7))
    return shape.dent(0.03, 3.0, 28)


def tower():
    shape = box((0.22, 0.46, 0.48), {FRONT: "tower", None: "beige_plastic", BACK: "zinc"}, 0.01, 1)
    return shape.add(box((0.17, 0.012, 0.045), crop("tower", 0.15, 0.78, 0.92, 0.97)), (0.01, -0.25, 0.165))


def circuit():
    shape = box((0.46, 0.36, 0.014), {TOP: "circuit", BOTTOM: "circuit", None: "green_glass"})
    chips_at = (((0.26, 0.82), (0.2, 0.2), (0.17, 0.7, 0.36, 0.95)), ((0.27, 0.27), (0.35, 0.22), (0.1, 0.15, 0.45, 0.38)), ((0.7, 0.25), (0.13, 0.3), (0.62, 0.12, 0.76, 0.37)))
    for (u, v), (w, h), area in chips_at:
        shape.add(box((w * 0.46, h * 0.36, 0.025), {TOP: crop("circuit", *area), None: "rubber"}), ((u - 0.5) * 0.46, (v - 0.5) * 0.36, 0.018))
    for u, v in ((0.72, 0.92), (0.86, 0.92), (0.91, 0.82), (0.6, 0.7), (0.69, 0.69), (0.79, 0.67)):
        shape.add(lathe([(0.02, 0.0), (0.02, 0.05), (0.0, 0.05)], piece("blue_plastic", 0.2), 9), ((u - 0.5) * 0.46, (v - 0.5) * 0.36, 0.006))
    return shape.bend(lambda p: p + Vector((0, 0, 0.3 * p.x * p.y)))


def speaker():
    shape = box((0.36, 0.3, 0.56), {FRONT: "speaker", None: "wood_dark"}, 0.01, 1)
    for center, size, radius, z in (((0.49, 0.73), (0.22, 0.14), 0.08, 0.13), ((0.49, 0.31), (0.31, 0.21), 0.115, -0.105)):
        shape.add(bowl("speaker", center, size, radius, -0.03, 18), (-0.003, -0.156, z))
        shape.add(lathe([(radius * 1.02, 0.0), (radius, 0.014), (radius * 0.9, 0.012)], piece("rubber", 0.3), 18), (-0.003, -0.148, z), (pi / 2, 0, 0))
    return shape


def boombox():
    shape = box((0.66, 0.16, 0.34), {FRONT: "radio", None: "steel"}, 0.015, 1)
    shape.add(tube(curve([(-0.27, 0, 0.15), (-0.27, 0, 0.25), (0.27, 0, 0.25), (0.27, 0, 0.15)], 3), 0.014, piece("dark_plastic", 0.3), 7))
    for x in (-0.195, 0.195):
        shape.add(bowl("radio", (0.5 + x / 0.66, 0.31), (0.14, 0.24), 0.088, 0.02, 18), (x, -0.082, -0.062))
    return shape.add(tube([(0.25, 0.05, 0.16), (0.42, 0.05, 0.5)], 0.006, piece("tin", 0.3), 5))


def keyboard():
    shape = box((0.54, 0.22, 0.03), {TOP: "keyboard", None: "dark_plastic"}, 0.006, 1)
    shape.bend(lambda p: p + Vector((0, 0, 0.08 * p.y)))
    return shape.add(tube(curve([(0.1, 0.11, 0.0), (0.14, 0.24, 0.01), (0.3, 0.26, 0.0), (0.42, 0.12, 0.02), (0.34, -0.06, 0.0)]), 0.008, piece("rubber", 0.3), 5))


def server():
    return box((0.5, 0.46, 0.44), {FRONT: "server", None: "dark_plastic", BACK: "zinc"}, 0.008, 1).dent(0.02, 3.0, 29)


def car_battery():
    shape = box((0.36, 0.22, 0.24), {FRONT: "battery", BACK: "battery", None: "dark_plastic"}, 0.012, 1)
    shape.add(box((0.37, 0.23, 0.04), "rubber", 0.01), (0, 0, 0.125))
    for x, look in ((-0.12, "red_plastic"), (0.12, "blue_plastic")):
        shape.add(lathe([(0.032, 0.0), (0.026, 0.055), (0.0, 0.055)], piece(look, 0.3), 12), (x, -0.04, 0.145))
    return shape.add(tube(curve([(-0.15, 0, 0.14), (-0.15, 0, 0.21), (0.15, 0, 0.21), (0.15, 0, 0.14)], 3), 0.009, piece("rubber", 0.3), 6))


def copper_coil():
    around = [(0.16, -0.09), (0.3, -0.09), (0.33, -0.06), (0.33, 0.0), (0.33, 0.06), (0.3, 0.09), (0.16, 0.09), (0.15, 0.0), (0.16, -0.09)]
    shape = lathe(around, Tile("copper", (0, 0, 1, 1), (3, 2)), 24)
    for turn in (0.4, 2.5, 4.4):
        shape.add(box((0.2, 0.035, 0.2), "rubber", 0.012), (0.24 * cos(turn), 0.24 * sin(turn), 0), (0, 0, turn))
    end = curve([(0.33 * cos(5.2), 0.33 * sin(5.2), 0.02), (0.42, -0.2, 0.05), (0.5, -0.05, 0.12), (0.44, 0.05, 0.2)])
    return shape.add(tube(end, 0.013, crop("copper", 0.2, 0.2, 0.5, 0.5), 6))


def cables(look, seed):
    path = []
    for i in range(54):
        angle = i * 0.36
        radius = 0.2 + 0.05 * sin(i * 0.9 + seed)
        path.append((radius * cos(angle), radius * sin(angle) * 0.85, 0.03 + 0.035 * sin(i * 0.53 + seed) + i * 0.0016))
    path += [(0.34, 0.1, 0.03), (0.42, 0.02, 0.0)]
    shape = tube(path, 0.017, piece(look, 0.6), 5)
    return shape.add(box((0.07, 0.045, 0.035), "white_plastic", 0.006), (0.45, -0.01, 0.0), (0, 0, -0.6))


# ---------------------------------------------------------------- tools, pointing forwards along the y axis

def crowbar():
    line = curve([(0, -0.5, 0.0), (0, 0.38, 0.0), (0, 0.52, 0.02), (0, 0.55, 0.13), (0, 0.46, 0.17)], 5)
    shape = tube(line, 0.019, Tile("red_paint", (0.1, 0, 0.5, 1), (1, 3)), 8)
    shape.add(tube([(0, 0.485, 0.16), (0, 0.40, 0.185)], 0.02, piece("steel", 0.3), 8), scale=(1.5, 1, 1))
    shape.add(box((0.05, 0.1, 0.012), "steel", 0.004), (0, -0.53, 0.0), (0.2, 0, 0))
    return shape.add(tube([(0, -0.42, 0.0), (0, -0.2, 0.0)], 0.024, piece("rubber", 0.5), 8))


def claw():
    shape = tube([(0, -0.55, 0), (0, 0.3, 0)], 0.022, Tile("yellow_paint", (0.1, 0.1, 0.5, 0.9), (1, 3)), 10)
    shape.add(tube([(0, -0.56, 0), (0, -0.32, 0)], 0.03, piece("rubber", 0.5), 10))
    shape.add(tube([(0, -0.1, 0), (0, 0.02, 0)], 0.028, piece("rubber", 0.4), 10))
    shape.add(lathe([(0.0, 0.0), (0.05, 0.0), (0.06, 0.03), (0.06, 0.08), (0.03, 0.12), (0.0, 0.12)], piece("steel", 0.6), 12), (0, 0.38, 0), (pi / 2, 0, 0))
    for i in range(4):
        angle = pi / 4 + i * pi / 2
        x, z = cos(angle), sin(angle)
        line = curve([(0.03 * x, 0.36, 0.03 * z), (0.17 * x, 0.42, 0.17 * z), (0.18 * x, 0.6, 0.18 * z), (0.05 * x, 0.7, 0.05 * z)], 4)
        shape.add(tube(line, 0.016, piece("red_paint", 0.4), 6))
        shape.add(tube([(0.07 * x, 0.685, 0.07 * z), (0.03 * x, 0.72, 0.03 * z)], 0.02, piece("steel", 0.3), 6))
    return shape


def grinder():
    shape = Shape()
    shape.add(lathe([(0.0, -0.36), (0.032, -0.36), (0.04, -0.33), (0.036, -0.2), (0.05, -0.08), (0.056, 0.08), (0.05, 0.12), (0.0, 0.12)], Tile("yellow_paint", (0.05, 0.05, 0.95, 0.95)), 14), turn=(-pi / 2, 0, 0))
    shape.add(lathe([(0.034, -0.37), (0.045, -0.34), (0.042, -0.19)], piece("rubber", 0.6), 14), turn=(-pi / 2, 0, 0))
    shape.add(box((0.1, 0.12, 0.09), "steel", 0.025), (0, 0.16, 0.0))
    shape.add(tube([(0.04, 0.15, 0.01), (0.2, 0.15, 0.03)], 0.02, piece("rubber", 0.5), 9))
    blade = lathe([(0.0, 0.004), (0.16, 0.004), (0.16, -0.004), (0.0, -0.004)], Tile("steel", (0.05, 0.05, 0.95, 0.95), (6, 1)), 28)
    shape.add(blade, (0.0, 0.2, -0.065))
    shape.add(lathe([(0.03, 0.012), (0.03, -0.02), (0.0, -0.022)], piece("rust", 0.3), 10), (0.0, 0.2, -0.065))
    guard = lathe([(0.03, 0.03), (0.17, 0.03), (0.175, 0.02), (0.175, -0.015)], piece("dark_plastic", 0.7), 16, arc=0.5)
    back = lathe([(0.175, -0.015), (0.172, 0.018), (0.165, 0.026), (0.03, 0.026)], piece("dark_plastic", 0.7), 16, arc=0.5)
    for part in (guard, back):
        shape.add(part, (0.0, 0.2, -0.065), (0, 0, -pi / 2))
    line = curve([(0, -0.35, 0.0), (0, -0.5, -0.02), (0.05, -0.62, -0.2)])
    return shape.add(tube(line, 0.012, piece("rubber", 0.3), 6))


def nozzle():
    shape = lathe([(0.05, 0.0), (0.05, 0.5), (0.056, 0.51), (0.056, 0.56), (0.05, 0.57)], Tile("steel", (0.05, 0.05, 0.95, 0.95)), 14)
    shape.add(lathe([(0.052, 0.55), (0.058, 0.6), (0.085, 0.66), (0.1, 0.72)], Tile("yellow_paint", (0.05, 0.05, 0.95, 0.95)), 18))
    shape.add(lathe([(0.1, 0.71), (0.112, 0.715), (0.116, 0.745), (0.104, 0.75), (0.05, 0.6)], piece("rubber", 0.8), 18))
    shape = Shape().add(shape, (0, -0.2, 0), (-pi / 2, 0, 0))
    shape.add(tube([(0, -0.02, -0.03), (0, -0.05, -0.16)], 0.024, piece("red_plastic", 0.4), 9))
    for i in range(9):
        t = i / 8.0
        shape.add(lathe([(0.05, -0.02), (0.062, 0.0), (0.05, 0.02)], piece("dark_plastic", 0.4), 12), (0.02 * i * t, -0.22 - 0.045 * i, -0.02 * i * t), (-pi / 2 + 0.05 * i, 0, 0))
    return shape


MODELS = {
    "box_closed": box_closed, "box_open": box_open,
    "bag_black": lambda: bag("bag_black", 1.0), "bag_blue": lambda: bag("bag_blue", 2.0),
    "can_soup": lambda: food_can("soup", True), "can_peas": lambda: food_can("peas", False),
    "can_cola": lambda: drink_can("cola", 1, 1), "can_lemonade": lambda: drink_can("lemonade", 2, 2), "can_volt": lambda: drink_can("volt", 0, 3),
    "juice": juice, "milk": milk, "pizza_box": pizza_box, "cereal": cereal, "detergent": detergent,
    "bottle_green": lambda: bottle("green_glass", True), "bottle_brown": lambda: bottle("brown_glass", False), "bottle_pet": pet_bottle,
    "newspapers": newspapers, "plank": plank, "plank_broken": plank_broken, "pallet": pallet,
    "chips": chips, "cushion": cushion, "suitcase": suitcase, "crate": crate, "cone": cone, "toilet": toilet,
    "oil_can": oil_can, "paint_bucket": paint_bucket,
    "sardines": lambda: flat_tin("sardines", 0.14, 0.055, 20), "cookies": lambda: flat_tin("cookies", 0.17, 0.1, 22),
    "tyre": tyre, "wheel": wheel,
    "sheet_rust": lambda: corrugated("rust", "rust", 3.0), "sheet_zinc": lambda: corrugated("zinc", "zinc", 5.0),
    "pipe": pipe, "barrel_rust": lambda: barrel("rust", 5.0), "barrel_blue": lambda: barrel("blue_paint", 6.0),
    "gear": gear, "beam": beam, "exhaust": exhaust,
    "car_door": car_door, "hood": hood, "radiator": radiator, "washer": washer, "fridge": fridge, "stove": stove,
    "aircon": aircon, "motor": motor,
    "television": television, "microwave": microwave, "tower": tower, "circuit": circuit, "speaker": speaker,
    "boombox": boombox, "keyboard": keyboard, "server": server, "battery": car_battery, "copper": copper_coil,
    "bottle_crate": bottle_crate, "crowbar": crowbar, "claw": claw, "grinder": grinder, "nozzle": nozzle,
    "cables_black": lambda: cables("rubber", 0.0), "cables_red": lambda: cables("red_plastic", 2.0),
}


TOOLS = ("crowbar", "claw", "grinder", "nozzle")


def finish(name, shape, material):
    import bmesh
    low = Vector([min(p[i] for p in shape.points) for i in range(3)])
    high = Vector([max(p[i] for p in shape.points) for i in range(3)])
    middle = (low + high) / 2.0
    mesh = bpy.data.meshes.new(name)
    if name in TOOLS:
        middle = Vector()
    mesh.from_pydata([p - middle for p in shape.points], [], shape.faces)
    layer = mesh.uv_layers.new(name="UVMap")
    for polygon, corners in zip(mesh.polygons, shape.uvs):
        for loop, uv in zip(polygon.loop_indices, corners):
            layer.data[loop].uv = uv
    work = bmesh.new()
    work.from_mesh(mesh)
    bmesh.ops.remove_doubles(work, verts=work.verts, dist=0.0004)
    bmesh.ops.dissolve_degenerate(work, edges=work.edges, dist=0.0004)
    bmesh.ops.triangulate(work, faces=[f for f in work.faces if len(f.verts) > 3])
    work.to_mesh(mesh)
    work.free()
    mesh.shade_smooth()
    mesh.set_sharp_from_angle(angle=0.75)
    mesh.materials.append(material)
    thing = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(thing)
    return len(mesh.polygons), high - low


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    material = bpy.data.materials.new("junk")
    total = 0
    for name, build in MODELS.items():
        random.seed(name)
        count, size = finish(name, build(), material)
        total += count
        print(f"{name:14} {count:5} triangles  {size.x:.2f} x {size.y:.2f} x {size.z:.2f} m")
    print(len(MODELS), "models,", total, "triangles")
    (ROOT / "models").mkdir(exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(ROOT / "models/junk.glb"), export_format="GLB", export_materials="PLACEHOLDER", export_yup=True)


main()
