"""Containers, fence and crane for the yard. The z axis looks up, fronts look along -y."""
import random
from math import cos, pi, sin

import numpy as np
from mathutils import Vector, noise

from metalwork import GLASS, PAINT, PLASTIC, STEEL, WHITE, Look, Thing, bar, box, pipe, shapes, slat, turned

PAINTED = Look(WHITE, PAINT, 0.1)
DARK_PAINT = Look((0.62, 0.62, 0.62), PAINT, 0.2)
IRON = Look((0.42, 0.42, 0.43), STEEL, 0.35)
RUSTY = Look((0.36, 0.33, 0.31), STEEL, 0.75)
BLACK = Look((0.08, 0.08, 0.085), PLASTIC)
CONCRETE = Look((0.6, 0.59, 0.56), PLASTIC)
FLOOR = Look((0.3, 0.23, 0.16), PLASTIC)
PANE = Look((0.1, 0.14, 0.15), GLASS)
LAMP = Look((0.75, 0.77, 0.75), GLASS)
SIGNAL = Look((0.6, 0.05, 0.04), GLASS)


def wave(points):
    """A line of (along, depth) points as a function."""
    xs, ys = [p[0] for p in points], [p[1] for p in points]
    return lambda a: float(np.interp(a, xs, ys))


def trapezoid(length, pitch, depth, flat=0.25):
    """The profile of a corrugated wall: out, slope, in, slope. Returns its corners."""
    count = round(length / pitch)
    pitch = length / count
    points = []
    for i in range(count):
        a = i * pitch - length / 2
        slope = pitch * (0.5 - flat)
        points += [(a, 0.0), (a + pitch * flat, 0.0), (a + pitch * flat + slope, depth), (a + 2 * pitch * flat + slope, depth)]
    return points + [(length / 2, 0.0)]


def sheet(profile, height, rows, place, turned_over=False):
    """A wall with a profile. place(along, depth, up) says where a point is. Its front is where light counts, see shadows()."""
    points = [place(a, d, h) for h in np.linspace(0, height, rows + 1) for a, d in profile]
    n = len(profile)
    faces = [[i * n + k, i * n + k + 1, (i + 1) * n + k + 1, (i + 1) * n + k] for i in range(rows) for k in range(n - 1)]
    return points, [face[::-1] for face in faces] if turned_over else faces


# ---------------------------------------------------------------- container

LONG, WIDE, TALL = 6.06, 2.44, 2.59
ROWS = 11  # Walls have as many rows of points, for their dents.
SIDE = trapezoid(LONG - 0.36, 0.278, 0.036)
END = trapezoid(WIDE - 0.34, 0.25, 0.04)


# Where the signs are on signs.webp: left, top, right, bottom in pixels of a sheet with 1024 x 1024.
SIGNS = {
    "kurt": (0, 0, 1024, 216), "lynx": (0, 216, 1024, 376), "elk": (0, 376, 1024, 536), "service": (0, 536, 1024, 696),
    "code_a": (0, 696, 512, 760), "code_b": (0, 760, 512, 824), "code_c": (0, 824, 512, 888),
    "load": (512, 696, 768, 888), "keep_out": (768, 696, 1024, 888), "hanging": (0, 888, 384, 1024),
}


def sign(name, place, across=1, along=1):
    """A sign on a surface. place(u, v) says where its points are, from the lower left corner."""
    left, top, right, bottom = (value / 1024 for value in SIGNS[name])
    us = across if isinstance(across, list) else [i / across for i in range(across + 1)]
    points = [place(u, v / along) for v in range(along + 1) for u in us]
    places = [(left + (right - left) * u, 1 - bottom + (bottom - top) * v / along) for v in range(along + 1) for u in us]
    n = len(us)
    return points, [[i * n + k, i * n + k + 1, (i + 1) * n + k + 1, (i + 1) * n + k] for i in range(along) for k in range(n - 1)], places


def container(name, code, opened=False):
    """Returns the container and its signs."""
    thing = Thing()
    x, y = WIDE / 2, LONG / 2
    low, high = 0.16, TALL - 0.09
    for side in (-1, 1):
        wall = sheet(SIDE, high - low, ROWS, lambda a, d, h: (side * (x - 0.012 - d), a, low + h), side < 0)
        thing.put(*wall, PAINTED, (0.0, side * 0.4))
        thing.add(bar((side * (x - 0.03), -y + 0.1, 0.09), (side * (x - 0.03), y - 0.1, 0.09), (0.05, 0.15)), DARK_PAINT)
        thing.add(bar((side * (x - 0.035), -y + 0.1, TALL - 0.07), (side * (x - 0.035), y - 0.1, TALL - 0.07), 0.065), PAINTED)
        # Pockets for a forklift.
        for a in (-1.03, 1.03):
            thing.add(box((0.012, 0.36, 0.115)), BLACK, (side * (x - 0.002), a, 0.09))
        for end in (-1, 1):
            thing.add(bar((side * (x - 0.085), end * (y - 0.08), 0.1), (side * (x - 0.085), end * (y - 0.08), TALL - 0.1), (0.155, 0.15)), PAINTED)
            for h in (0.055, TALL - 0.055):
                thing.add(box((0.166, 0.182, 0.12), 0.01), DARK_PAINT, (side * (x - 0.08), end * (y - 0.088), h))
                hole = turned([(0.036, 0.0), (0.0, 0.0)], 10)
                thing.add(hole, BLACK, (side * (x + 0.0045), end * (y - 0.088), h), (0, side * pi / 2, 0), (1, 1.4, 1))
                thing.add(hole, BLACK, (side * (x - 0.08), end * (y + 0.0045), h), (-end * pi / 2, 0, 0), (1, 1.2, 1))
    thing.put(*sheet(END, high - low, 6, lambda a, d, h: (a, y - 0.03 - d, low + h), True), PAINTED)
    roof = trapezoid(LONG - 0.2, 0.42, -0.02, 0.32)
    thing.put(*sheet(roof, WIDE - 0.06, 6, lambda a, d, h: (h - x + 0.03, a, TALL - 0.045 + d), True), PAINTED)
    thing.put([(-x + 0.05, -y + 0.05, 0.17), (x - 0.05, -y + 0.05, 0.17), (x - 0.05, y - 0.05, 0.17), (-x + 0.05, y - 0.05, 0.17)], [[0, 1, 2, 3]], FLOOR)
    for i in range(15):
        a = (i / 14 - 0.5) * (LONG - 0.5)
        thing.add(bar((-x + 0.05, a, 0.1), (x - 0.05, a, 0.1), (0.045, 0.12)), RUSTY)
    for h in (0.09, TALL - 0.07):
        thing.add(bar((-x + 0.1, -y + 0.05, h), (x - 0.1, -y + 0.05, h), (0.1, 0.13)), PAINTED)
        thing.add(bar((-x + 0.1, y - 0.05, h), (x - 0.1, y - 0.05, h), (0.08, 0.13)), PAINTED)
    for side in (-1, 1):
        thing.join(door(side), (side * (x - 0.16), -y + 0.045, 0.0), (0, 0, side * 1.95 if opened and side > 0 else (side * 0.12 if opened else 0.0)))
    dents = [(Vector((random.choice((-1, 1)) * x, random.uniform(-2.4, 2.4), random.uniform(0.5, 2.1))), random.uniform(0.25, 0.55), random.uniform(0.04, 0.1)) for _ in range(6)]
    shift = Vector((random.random() * 40, 0, 0))

    def bend(p):
        move = noise.noise_vector(p * 0.9 + shift) * 0.012
        for centre, reach, deep in dents:
            move.x -= (1 if centre.x > 0 else -1) * deep * np.exp(-((p - centre).length / reach) ** 2)
        return p + move
    # The name follows the waves of the walls.
    signs, depth = [], wave(SIDE)
    for side in (-1, 1):
        def on_wall(long, high_, start, up):
            stops = sorted({0.0, 1.0} | {(a - start) / long for a, _ in SIDE if start < a < start + long})
            stops = stops if side > 0 else [1.0 - u for u in stops[::-1]]
            return stops, lambda u, v: (side * (x - 0.004 - depth(start + (u if side > 0 else 1 - u) * long)), start + (u if side > 0 else 1 - u) * long, up + v * high_)
        for text, long, high_, start, up in ((name, 4.4, 0.6875, -2.2, 1.05), (code, 1.3, 0.1625, 1.45 if side > 0 else -2.75, 2.12)):
            stops, place = on_wall(long, high_, start, up)
            signs.append(sign(text, place, stops, 8 if text == name else 2))
    if not opened:
        flat = -y + 0.031
        signs.append(sign(code, lambda u, v: (0.2 + u * 0.78, flat, 2.05 + v * 0.0975)))
        signs.append(sign("load", lambda u, v: (0.42 + u * 0.46, flat, 1.25 + v * 0.345)))

    def bend_with_wall(p):
        # A wall is straight between its rows of points.
        step = (high - low) / ROWS
        row = int((p[2] - low) / step)
        lower, upper = Vector((p[0], p[1], low + row * step)), Vector((p[0], p[1], low + (row + 1) * step))
        return bend(lower).lerp(bend(upper), (p[2] - low) / step - row)
    signs = [([bend_with_wall(p) for p in points], faces, places) for points, faces, places in signs]
    return thing.bend(bend), signs


def door(side):
    """One wing. Its hinge stands at the origin, the wing reaches to the middle of the container."""
    thing = Thing()
    wide, low, high = WIDE / 2 - 0.17, 0.17, TALL - 0.15
    # A frame with a panel that has flat grooves.
    grooves = []
    for i in range(5):
        a = low + 0.1 + i * (high - low - 0.2) / 5
        step = (high - low - 0.2) / 5
        grooves += [(a, 0.0), (a + step * 0.12, 0.0), (a + step * 0.2, 0.025), (a + step * 0.8, 0.025), (a + step * 0.88, 0.0)]
    grooves.append((high - 0.1, 0.0))
    points = [(-side * w, d + 0.012, h) for h, d in grooves for w in (0.07, wide / 2, wide - 0.06)]
    thing.put(points, [[i * 3 + k, i * 3 + k + 1, i * 3 + k + 4, i * 3 + k + 3][::-side] for i in range(len(grooves) - 1) for k in (0, 1)], PAINTED)
    for h in (low + 0.05, high - 0.05):
        thing.add(bar((-side * 0.02, 0.0, h), (-side * (wide - 0.01), 0.0, h), (0.05, 0.1)), PAINTED)
    for w in (0.045, wide - 0.035):
        thing.add(bar((-side * w, 0.0, low), (-side * w, 0.0, high), (0.06, 0.05), (0, 1, 0)), PAINTED)
    # Seals.
    thing.add(bar((-side * (wide - 0.002), -0.01, low), (-side * (wide - 0.002), -0.01, high), (0.02, 0.03), (0, 1, 0)), BLACK)
    for h in (low - 0.006, high + 0.006):
        thing.add(bar((0, -0.005, h), (-side * wide, -0.005, h), (0.03, 0.016)), BLACK)
    for i in range(4):
        h = low + 0.25 + i * (high - low - 0.5) / 3
        thing.add(box((0.14, 0.022, 0.09), 0.008), DARK_PAINT, (-side * 0.03, -0.03, h))
        thing.add(pipe([(side * 0.045, -0.035, h - 0.06), (side * 0.045, -0.035, h + 0.06)], 0.016, 8), IRON)
    # Two bars that turn to lock the door, with their handles.
    for w, up in ((0.34, 1.02), (0.78, 1.16)):
        thing.add(pipe([(-side * w, -0.055, low - 0.1), (-side * w, -0.055, high + 0.09)], 0.017, 8), IRON)
        for h in (low - 0.07, high + 0.06):
            thing.add(box((0.075, 0.05, 0.05), 0.008), IRON, (-side * w, -0.045, h))
        for h in (low + 0.3, 0.98, 1.6, high - 0.3):
            thing.add(box((0.1, 0.05, 0.04), 0.008), DARK_PAINT, (-side * w, -0.035, h))
        thing.add(bar((-side * w, -0.075, up), (-side * (w - 0.36), -0.07, up + 0.01), (0.014, 0.036)), IRON)
        thing.add(box((0.08, 0.05, 0.075), 0.01), IRON, (-side * (w - 0.3), -0.045, up - 0.01))
    return thing


# ---------------------------------------------------------------- fence

PANEL = 1.3


def ripple(width, pitch=0.076, depth=0.009, steps=6):
    """The round profile of a roof sheet."""
    count = round(width / pitch) * steps
    return [((i / count - 0.5) * width, depth * cos(i / steps * 2 * pi)) for i in range(count + 1)]


def fence(kind):
    """Sheets from old roofs. Their lower edge stands on the ground."""
    thing = Thing()
    wide = PANEL + 0.07
    if kind == "a":
        # A corner is bent forward.
        thing.put(*sheet(ripple(wide), 2.0, 7, lambda a, d, h: (a, d, h)), PAINTED)

        def bend(p):
            over = max(p.x * 0.75 + p.z - 2.08, 0.0)
            return p + Vector((-0.2 * over, -1.1 * over ** 1.35, -0.55 * over)) + Vector((0, 0.02 * noise.noise(p * 1.7), 0))
        return thing.bend(bend)
    if kind == "b":
        thing.put(*sheet(trapezoid(wide, 0.18, 0.032, 0.2), 1.9, 6, lambda a, d, h: (a, d - 0.02, h)), PAINTED)
        return thing.bend(lambda p: p + Vector((0, 0.03 * noise.noise(p * 1.3 + Vector((7, 0, 0))) - 0.05 * np.exp(-((p.x - 0.2) ** 2 + (p.z - 0.7) ** 2) / 0.08), 0)))
    # Two pieces, one over the other.
    lower = Thing().put(*sheet(ripple(wide), 1.25, 5, lambda a, d, h: (a, d, h)), PAINTED)
    upper = Thing().put(*sheet(ripple(wide - 0.12), 0.98, 4, lambda a, d, h: (a, d, h)), PAINTED)
    thing.join(lower).join(upper, (0.03, -0.024, 1.08), (0.0, 0.035, 0.0))
    return thing.bend(lambda p: p + Vector((0, 0.025 * noise.noise(p * 1.6 + Vector((0, 0, 9))), 0)))


def fence_frame():
    """The post and the rails behind one panel."""
    thing = Thing()
    y = 0.07
    left = -PANEL / 2
    for d in (-0.032, 0.032):
        thing.add(bar((left, y + d, 0), (left, y + d, 2.22), (0.075, 0.008), (0, 1, 0)), RUSTY)
    thing.add(bar((left, y, 0), (left, y, 2.22), (0.008, 0.06), (0, 1, 0)), RUSTY)
    for h in (0.42, 1.5):
        thing.add(bar((-PANEL / 2, 0.032, h), (PANEL / 2, 0.032, h), (0.03, 0.05)), RUSTY)
        for k in range(4):
            # Screws with washers on the front.
            thing.add(turned([(0.016, 0.0), (0.012, 0.005), (0.007, 0.005), (0.006, 0.012), (0.0, 0.012)], 7), IRON, (-0.49 + k * 0.325, -0.012, h), (pi / 2, 0, 0))
    thing.add(bar((left, y + 0.03, 1.7), (left, y + 0.95, 0.0), (0.045, 0.045)), RUSTY)
    return thing


# ---------------------------------------------------------------- crane

TOWER, HALF = 11.0, 0.75


def crane_tower():
    thing = Thing()
    sections, tall = 4, TOWER / 4
    corners = [(-HALF, -HALF), (HALF, -HALF), (HALF, HALF), (-HALF, HALF)]
    for x, y in corners:
        for s in range(sections):
            low, high = 0.35 + s * tall if s == 0 else s * tall, (s + 1) * tall
            for size, dx, dy in (((0.15, 0.022), 0.0, 1), ((0.022, 0.15), 1, 0.0)):
                # Angles, open to the inside.
                move = 0.064
                thing.add(bar((x - np.sign(x) * dx * 0 + 0, y, low), (x, y, high), size, (0, 1, 0)).bend(
                    lambda p, dx=dx, dy=dy, x=x, y=y: p + Vector((np.sign(x) * move * dx, np.sign(y) * move * dy, 0))), PAINTED)
            # Plates and bolts where two sections meet.
            thing.add(box((0.2, 0.2, 0.05)), DARK_PAINT, (x, y, high))
            for bx, by in ((-0.07, -0.07), (0.07, -0.07), (0.07, 0.07), (-0.07, 0.07)):
                thing.add(turned([(0.018, -0.06), (0.018, 0.06), (0.0, 0.06)], 6), IRON, (x + bx, y + by, high))
    for i in range(4):
        (ax, ay), (bx, by) = corners[i], corners[(i + 1) % 4]
        steps = 12
        for k in range(steps):
            low, high = 0.4 + k * (TOWER - 0.5) / steps, 0.4 + (k + 1) * (TOWER - 0.5) / steps
            a, b = ((ax, ay), (bx, by)) if k % 2 == 0 else ((bx, by), (ax, ay))
            thing.add(pipe([(*a, low), (*b, high)], 0.032, 6), PAINTED)
            if k % 3 == 0:
                thing.add(pipe([(ax, ay, low), (bx, by, low)], 0.03, 6), PAINTED)
    # The ladder inside.
    for x in (-0.2, 0.2):
        thing.add(bar((x, 0.45, 0.3), (x, 0.45, TOWER), (0.045, 0.02), (0, 1, 0)), DARK_PAINT)
    for k in range(int(TOWER / 0.3)):
        thing.add(pipe([(-0.2, 0.45, 0.5 + k * 0.3), (0.2, 0.45, 0.5 + k * 0.3)], 0.013, 5), IRON)
    # The foot: a cross of beams, loaded with concrete.
    for turn in (0, pi / 2):
        for d in (-0.13, 0.13):
            thing.add(box((4.4, 0.24, 0.03)), DARK_PAINT, (0, 0, 0.2 + d), (0, 0, turn + pi / 4))
        thing.add(box((4.4, 0.03, 0.26)), DARK_PAINT, (0, 0, 0.2), (0, 0, turn + pi / 4))
    for i in range(4):
        angle = i * pi / 2
        for level in range(2):
            size = (1.25, 0.8, 0.5)
            thing.add(box(size, 0.03, 1), CONCRETE, (1.42 * cos(angle) + 0.02 * level, 1.42 * sin(angle), 0.6 + level * 0.52), (0, 0, angle + pi / 2 + 0.03 * (level + i)))
            for side in (-0.35, 0.35):
                loop = [(side - 0.06, 0, 0), (side - 0.05, 0, 0.08), (side + 0.05, 0, 0.08), (side + 0.06, 0, 0)]
                if level == 1:
                    thing.add(pipe(shapes.curve(loop, 2), 0.012, 5), RUSTY, (1.42 * cos(angle), 1.42 * sin(angle), 1.36), (0, 0, angle + pi / 2))
    return thing


def tower_signs():
    """Warnings at the foot of the crane, on both sides that people can see."""
    signs = []
    for turn in (0.0, pi / 2):
        def on_tower(across, up, wide, high):
            def place(u, v):
                a, b = across + (u - 0.5) * wide, -HALF - 0.1
                return a * cos(turn) - b * sin(turn), a * sin(turn) + b * cos(turn), up + v * high
            return place
        signs.append(sign("keep_out", on_tower(0.0, 1.9, 0.9, 0.675)))
        signs.append(sign("hanging", on_tower(0.0, 2.65, 0.9, 0.32)))
    return signs


JIB, REACH = 17.0, 14.0  # The length of the jib, and how far out the trolley stands.


def crane_top():
    """Everything that turns. The origin is the middle of the ring on top of the tower."""
    thing = Thing()
    thing.add(turned([(0.0, 0.0), (0.92, 0.0), (0.98, 0.03), (0.98, 0.1), (0.9, 0.12), (0.9, 0.2), (0.98, 0.22), (0.98, 0.3), (0.0, 0.3)], 32), IRON)
    thing.add(box((1.9, 2.1, 0.32), 0.02), PAINTED, (0, 0, 0.46))
    base, root, peak = 0.62, 1.5, 5.4
    # The point in the middle that holds the bars of both arms.
    for x in (-0.62, 0.62):
        for y in (-0.7, 0.7):
            thing.add(bar((x, y, base), (x * 0.16, y * 0.16, peak), 0.12, (0, 1, 0)), PAINTED)
        for k in range(3):
            t0, t1 = k * 0.27, (k + 1) * 0.27
            f = lambda t, y: (x * (1 - 0.84 * t), y * (1 - 0.84 * t), base + (peak - base) * t)
            thing.add(pipe([f(t0, -0.7), f(t1, 0.7)], 0.03, 6), PAINTED).add(pipe([f(t1, -0.7), f(t1, 0.7)], 0.03, 6), PAINTED)
    for y in (-0.7, 0.7):
        for k in range(1, 4):
            t = k * 0.25
            thing.add(pipe([(-0.62 * (1 - 0.84 * t), y * (1 - 0.84 * t), base + (peak - base) * t), (0.62 * (1 - 0.84 * t), y * (1 - 0.84 * t), base + (peak - base) * t)], 0.03, 6), PAINTED)
    thing.add(box((0.34, 0.4, 0.3), 0.02), PAINTED, (0, 0, peak))
    thing.add(pipe([(0, 0, peak + 0.1), (0, 0, peak + 0.7)], 0.025, 6), DARK_PAINT).add(turned([(0.06, 0.0), (0.06, 0.1), (0.045, 0.15), (0.0, 0.17)], 12), SIGNAL, (0, 0, peak + 0.7))
    # The long arm: two tubes below, one above, and struts between them.
    bay, tip = 1.15, -JIB
    count = int((JIB - 0.7) / bay)
    for x in (-0.5, 0.5):
        thing.add(bar((x, -0.7, root), (x, tip, root), 0.09), PAINTED)
    ridge = root + 1.0
    thing.add(bar((0, -0.7 - bay * 0.5, ridge), (0, tip + 0.9, ridge - 0.28), 0.1), PAINTED)
    thing.add(bar((0, -0.7 - bay * 0.5, ridge), (0, -0.62, base + 0.6), 0.09), PAINTED)
    for k in range(count + 1):
        y = -0.7 - k * bay
        thing.add(bar((-0.5, y, root), (0.5, y, root), 0.05), PAINTED)
        if k == count:
            break
        up = ridge - 0.28 * k / count
        for x in (-0.5, 0.5):
            thing.add(pipe([(x, y, root), (0, y - bay / 2, up)], 0.024, 6), PAINTED).add(pipe([(0, y - bay / 2, up), (x, y - bay, root)], 0.024, 6), PAINTED)
        side = 0.5 if k % 2 else -0.5
        thing.add(pipe([(side, y, root), (-side, y - bay, root)], 0.02, 6), PAINTED)
    end = -0.7 - count * bay
    for x in (-0.5, 0.5):
        thing.add(pipe([(x, end, root), (0, tip + 0.9, ridge - 0.28)], 0.024, 6), PAINTED).add(pipe([(x, tip, root), (0, tip + 0.9, ridge - 0.28)], 0.03, 6), PAINTED)
    thing.add(box((1.12, 0.1, 0.2)), PAINTED, (0, tip, root)).add(box((0.9, 0.05, 0.5)), DARK_PAINT, (0, tip - 0.06, root - 0.02))
    for y, k in ((-5.6, 0.0), (-12.2, 0.0)):
        for x in (-0.05, 0.05):
            thing.add(pipe([(x, -0.1, peak + 0.05), (x * 0.6, y, ridge - 0.28 * (-y - 0.7) / (JIB - 1.6) + 0.05)], 0.018, 5), IRON)
    # The short arm with its weights, the winch and a railing.
    back = 5.6
    for x in (-0.48, 0.48):
        thing.add(bar((x, 0.7, root - 0.05), (x, back, root - 0.05), (0.1, 0.24)), PAINTED)
        thing.add(pipe([(x * 0.2, 0.1, peak + 0.05), (x, back - 0.8, root + 0.1)], 0.022, 5), IRON)
        for k in range(5):
            thing.add(pipe([(x * 1.25, 1.0 + k * 0.85, root + 0.05), (x * 1.25, 1.0 + k * 0.85, root + 1.1)], 0.016, 5), DARK_PAINT)
        for h in (0.55, 1.1):
            thing.add(pipe([(x * 1.25, 1.0, root + h), (x * 1.25, 4.4, root + h)], 0.016, 5), DARK_PAINT)
    thing.add(box((1.2, 3.5, 0.03)), IRON, (0, 2.7, root + 0.08))
    for k in range(3):
        thing.add(box((1.35, 0.36, 1.35), 0.03, 1), CONCRETE, (0, back - 0.75 + k * 0.38, root - 0.55), (0.0, 0.01 * k, 0))
        for x in (-0.48, 0.48):
            thing.add(box((0.07, 0.12, 0.5)), IRON, (x, back - 0.75 + k * 0.38, root + 0.15))
    ridges = [(0.24 + 0.012 * (i % 2), -0.42 + i * 0.028) for i in range(31)]
    drum = [(0.0, -0.5), (0.34, -0.5), (0.34, -0.44), (0.24, -0.44), *ridges, (0.24, 0.44), (0.34, 0.44), (0.34, 0.5), (0.0, 0.5)]
    thing.add(turned(drum, 18), IRON, (0, 3.5, root + 0.45), (0, pi / 2, 0))
    thing.add(box((0.5, 0.55, 0.5), 0.03), PAINTED, (-0.2, 2.6, root + 0.36)).add(turned([(0.0, -0.3), (0.16, -0.3), (0.17, 0.25), (0.0, 0.3)], 14), DARK_PAINT, (0.3, 2.6, root + 0.36), (0, pi / 2, 0))
    # The board with the name.
    for x in (-0.68, 0.68):
        thing.add(box((0.03, 3.5, 0.74)), PAINTED, (x, 2.7, root + 0.58))
    thing.join(cabin(), (1.5, -0.55, 0.35))
    thing.add(box((0.7, 1.2, 0.06)), DARK_PAINT, (0.98, -0.3, 0.36))
    for x in (-0.75, 0.75):
        thing.add(box((0.32, 0.12, 0.24), 0.02), DARK_PAINT, (x, -1.12, 0.42), (0.6, 0, 0)).add(box((0.27, 0.02, 0.19)), LAMP, (x, -1.18, 0.4), (0.6, 0, 0))
    # The trolley below the long arm.
    thing.add(box((0.95, 0.8, 0.07)), DARK_PAINT, (0, -REACH, root - 0.17))
    for x in (-0.5, 0.5):
        for y in (-0.32, 0.32):
            thing.add(turned([(0.0, -0.03), (0.08, -0.03), (0.08, 0.03), (0.0, 0.03)], 12), IRON, (x * 0.88, -REACH + y, root - 0.09), (0, pi / 2, 0))
            thing.add(box((0.03, 0.1, 0.2)), DARK_PAINT, (x * 0.98, -REACH + y, root - 0.1))
    for x in (-0.12, 0.12):
        thing.add(turned([(0.0, -0.025), (0.15, -0.025), (0.12, 0.0), (0.15, 0.025), (0.0, 0.025)], 16), IRON, (x, -REACH, root - 0.22), (0, pi / 2, 0))
    return thing


def board_signs():
    """The name of the yard on both sides of the short arm."""
    return [sign("kurt", lambda u, v: (side * 0.6975, 2.7 + side * (u - 0.5) * 3.45, 1.5 + 0.58 + (v - 0.5) * 0.7277)) for side in (-1, 1)]


def cabin():
    """The cab of the crane: a frame with large panes."""
    thing = Thing()
    x, y, z = 0.55, 0.8, 1.95
    tilt = 0.22  # The front pane leans forward at the top.
    thing.add(box((2 * x, 2 * y, 0.08), 0.02), PAINTED, (0, 0, 0.04)).add(box((2 * x + 0.1, 2 * y + 0.3, 0.08), 0.03), PAINTED, (0, -0.06, z))
    front = [(-x, -y, 0.08), (x, -y, 0.08), (x, -y - tilt, z), (-x, -y - tilt, z)]
    for a, b in ((front[0], front[3]), (front[1], front[2]), ((-x, y, 0), (-x, y, z)), ((x, y, 0), (x, y, z)), ((-x, 0.1, 0), (-x, 0.1, z)), ((x, 0.1, 0), (x, 0.1, z))):
        thing.add(bar(a, b, 0.06, (0, 1, 0)), PAINTED)
    for h, f in ((0.62, 0.62 / z), (0.1, 0.05)):
        for side in (-x, x):
            thing.add(bar((side, -y - tilt * f, h), (side, y, h), 0.05), PAINTED)
        thing.add(bar((-x, -y - tilt * f, h), (x, -y - tilt * f, h), 0.05), PAINTED)
    inner = x - 0.01
    thing.put([(-inner, -y, 0.1), (inner, -y, 0.1), (inner, -y - tilt, z - 0.04), (-inner, -y - tilt, z - 0.04)], [[0, 1, 2, 3]], PANE)
    for side in (-inner, inner):
        thing.put([(side, -y, 0.64), (side, 0.1, 0.64), (side, 0.1, z), (side, -y - tilt, z)], [[0, 1, 2, 3]], PANE)
        thing.put([(side, 0.1, 0.64), (side, y, 0.64), (side, y, z), (side, 0.1, z)], [[0, 1, 2, 3]], PANE)
        thing.put([(side, -y, 0.05), (side, y, 0.05), (side, y, 0.64), (side, -y - tilt * 0.3, 0.64)], [[0, 1, 2, 3]], PAINTED)
    thing.put([(-x, y, 0.05), (x, y, 0.05), (x, y, z), (-x, y, z)], [[0, 1, 2, 3]], PAINTED)
    return thing


ROPE = 3.35


def crane_magnet():
    """Ropes, hook block and magnet. The origin is where the ropes leave the trolley."""
    thing = Thing()
    for x in (-0.12, 0.12):
        for y in (-0.13, 0.13):
            thing.add(pipe([(x, y, 0.0), (x * 0.6, y * 0.8, -ROPE)], 0.011, 5), IRON)
    z = -ROPE - 0.2
    for x in (-0.13, 0.13):
        thing.add(box((0.035, 0.42, 0.5), 0.015), PAINTED, (x, 0, z))
    for x in (-0.06, 0.06):
        thing.add(turned([(0.0, -0.025), (0.17, -0.025), (0.135, 0.0), (0.17, 0.025), (0.0, 0.025)], 18), IRON, (x, 0, z + 0.05), (0, pi / 2, 0))
    thing.add(box((0.3, 0.2, 0.14), 0.02), DARK_PAINT, (0, 0, z - 0.27))
    hook = shapes.curve([(0, 0, z - 0.3), (0, 0, z - 0.5), (0, 0.1, z - 0.6), (0, 0.1, z - 0.74), (0, -0.02, z - 0.8), (0, -0.12, z - 0.7)], 3)
    thing.add(shapes.tube(hook, [0.035] * (len(hook) - 5) + [0.034, 0.032, 0.028, 0.022, 0.012], "steel", 9), IRON)
    ring = [(0.0, 0.02 + 0.09 * cos(a), z - 0.84 + 0.09 * sin(a)) for a in np.linspace(0, 2 * pi, 15)]
    thing.add(pipe(ring, 0.02, 7), IRON)
    top = z - 1.62
    for k in range(3):
        angle = k * 2 * pi / 3 + 0.4
        a, b = Vector((0, 0.02, z - 0.92)), Vector((0.62 * cos(angle), 0.62 * sin(angle), top + 0.12))
        links = 13
        for i in range(links):
            p, q = a.lerp(b, i / links), a.lerp(b, (i + 1.25) / links)
            way = (q - p).normalized()
            side = way.cross(Vector((cos(angle), sin(angle), 0)) if i % 2 else way.cross(Vector((cos(angle), sin(angle), 0)))).normalized() * 0.024
            loop = [p + side, q + side, q - side, p - side, p + side]
            thing.add(pipe(loop, 0.0095, 5), IRON)
        thing.add(box((0.05, 0.14, 0.18), 0.02), IRON, (0.62 * cos(angle), 0.62 * sin(angle), top + 0.05), (0, 0, angle))
    disc = [(0.0, 0.02), (0.3, 0.02), (0.34, -0.02), (0.72, -0.05), (0.88, -0.09), (0.94, -0.14), (0.94, -0.36), (0.88, -0.4), (0.78, -0.4), (0.76, -0.37), (0.42, -0.37), (0.4, -0.4), (0.0, -0.4)]
    thing.add(turned(disc, 36), DARK_PAINT, (0, 0, top))
    for k in range(12):
        angle = k * pi / 6
        thing.add(bar((0.36 * cos(angle), 0.36 * sin(angle), top + 0.0), (0.86 * cos(angle), 0.86 * sin(angle), top - 0.05), (0.03, 0.06)), DARK_PAINT)
    thing.add(turned([(0.17, 0.0), (0.17, 0.1), (0.13, 0.13), (0.0, 0.13)], 14), IRON, (0, 0, top + 0.02))
    # The cable that brings the current.
    cable = shapes.curve([(0.12, 0.3, 0.0), (0.18, 0.34, -1.6), (0.3, 0.42, -ROPE - 0.9), (0.42, 0.36, top + 0.42), (0.26, 0.12, top + 0.3), (0.12, 0.04, top + 0.12)], 5)
    thing.add(pipe(cable, 0.016, 6), BLACK)
    return thing


MAGNET_FACE = -ROPE - 0.2 - 1.62 - 0.4  # Where the things hang.
