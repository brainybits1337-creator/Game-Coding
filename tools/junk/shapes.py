"""Building blocks for the models: textured sheets, boxes, turned shapes and pipes."""
import json
import random
from math import cos, pi, sin, sqrt
from pathlib import Path

from mathutils import Euler, Vector, noise

ROOT = Path(__file__).resolve().parents[2]
PLACES = json.loads((ROOT / "tools/junk/places.json").read_text())
COLUMNS, ROWS = 8, 10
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
        return (self.column + points[0]) / COLUMNS, 1.0 - (self.row + 1.0 - points[1]) / ROWS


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
    """A pipe along a line of points. `radius` is a number or a list with one per point."""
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
        index = round(v * count)
        point, right, up = frames[index]
        angle = u * 2.0 * pi
        return point + (right * cos(angle) + up * sin(angle)) * (radius[index] if isinstance(radius, list) else radius)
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


def outline(width, height, radius, depth, lift=0.0, steps=5):
    """A closed rounded rectangle that faces the viewer, for loft()."""
    points = []
    for corner, (side, up) in enumerate(((1, -1), (1, 1), (-1, 1), (-1, -1))):
        for i in range(steps + 1):
            angle = (corner - 1 + i / steps) * pi / 2.0
            points.append(Vector((
                side * (width / 2.0 - radius) + radius * cos(angle), depth,
                lift + up * (height / 2.0 - radius) + radius * sin(angle))))
    return points + [points[0]]


def loft(rings, look, uv):
    """A skin over outlines, listed from the back to the front. uv(point) places the picture."""
    sides, steps = len(rings[0]) - 1, len(rings) - 1

    def place(u, v):
        return rings[round(v * steps)][round(u * sides)]
    return Shape().grid(place, sides, steps, look, lambda u, v: uv(place(u, v)))


def spot(name, left, bottom, right, top):
    """An exact part of a tile, for pictures with a frame of their own."""
    return Tile(name, tuple((value - EDGE) / (1.0 - 2.0 * EDGE) for value in (left, bottom, right, top)))


def resample(path, count, closed=False):
    """`count` points with equal distances along a line. A closed line does not repeat its first point."""
    path = [Vector(p) for p in path] + ([Vector(path[0])] if closed else [])
    lengths = [0.0]
    for a, b in zip(path, path[1:]):
        lengths.append(lengths[-1] + (b - a).length)
    result, index = [], 0
    for i in range(count):
        wanted = lengths[-1] * i / (count if closed else count - 1)
        while index < len(path) - 2 and lengths[index + 1] < wanted:
            index += 1
        part = (wanted - lengths[index]) / max(lengths[index + 1] - lengths[index], 1e-9)
        result.append(path[index].lerp(path[index + 1], min(part, 1.0)))
    return result


def hose(path, radius, look, rib=0.03, depth=0.12, sides=10):
    """A corrugated hose through some points."""
    line = curve(path, 5)
    length = sum((b - a).length for a, b in zip(line, line[1:]))
    count = max(2, round(length / rib)) * 2 + 1
    wide = [radius * (1.0 + (depth if i % 2 else -depth)) for i in range(count)]
    return tube(resample(line, count), wide, look, sides)


def sweep(path, outline, look, up=(0, 0, 1), closed=False, caps=None):
    """Pulls a flat outline of (side, up) points, listed counterclockwise, along a path.

    `outline` can also be a list with one outline per point, all with the same number of corners."""
    path = [Vector(p) for p in path]
    path = path + [path[0]] if closed else path
    frames, last = [], len(path) - 1
    for i, point in enumerate(path):
        before = path[last - 1] if closed and i == 0 else path[max(i - 1, 0)]
        after = path[1] if closed and i == last else path[min(i + 1, last)]
        way = (after - before).normalized()
        side = way.cross(Vector(up)).normalized()
        frames.append((point, side, side.cross(way)))
    rings = outline if isinstance(outline[0][0], (tuple, list)) else [outline] * (last + 1)
    ring = list(rings[0]) + [rings[0][0]]
    around = len(ring) - 1

    def corner(index, u):
        point, side, high = frames[index]
        a, b = rings[index][round(u * around) % around]
        return point + side * a + high * b
    shape = Shape().grid(lambda u, v: corner(round(v * last), 1.0 - u), around, last, look)
    if caps:
        size = 2.0 * max(max(abs(a), abs(b)) for a, b in ring)

        def flat(u, v):
            a, b = ring[round(u * around)]
            return 0.5 + v * a / size, 0.5 + v * b / size
        shape.grid(lambda u, v: frames[last][0].lerp(corner(last, u), v), around, 1, caps, flat)
        shape.grid(lambda u, v: frames[0][0].lerp(corner(0, 1.0 - u), v), around, 1, caps, lambda u, v: flat(1.0 - u, v))
    return shape


def aim(way):
    """The turn that lets something that looks up the z axis look along `way`."""
    return Vector((0, 0, 1)).rotation_difference(Vector(way)).to_euler()


def bolt(size=0.012, look="steel"):
    """A hexagon head on a washer, looking up."""
    outline = [(size * 1.5, 0.0), (size * 1.5, size * 0.25), (size, size * 0.25), (size, size * 0.9), (size * 0.75, size * 1.1), (0.0, size * 1.1)]
    return lathe(outline, piece(look, 0.15), 6)


def rounded(width, height, radius, steps=3):
    """A rounded rectangle for sweep()."""
    points = []
    for corner, (side, up) in enumerate(((1, -1), (1, 1), (-1, 1), (-1, -1))):
        for i in range(steps + 1):
            angle = (corner - 1 + i / steps) * pi / 2.0
            points.append((side * (width / 2.0 - radius) + radius * cos(angle), up * (height / 2.0 - radius) + radius * sin(angle)))
    return points
