"""The shop: a hut made of boards and corrugated metal, and the computer that buys and sells."""
import random
from math import cos, pi, sin

from mathutils import Vector

from shapes import BACK, BOTTOM, FRONT, TOP, Shape, Tile, box, crop, curve, lathe, loft, outline, piece, plate, tube

# The computer looks along the negative y axis and stands on z = 0.
SCREEN = (0.8, 0.45)
SCREEN_MIDDLE = 0.4


class Whole:
    """Shows a complete picture of its own instead of a part of the atlas."""

    def uv(self, u, v):
        return u, v


# ---------------------------------------------------------------- computer

def computer(tower, speaker):
    middle = SCREEN_MIDDLE
    shape = Shape()

    def spread(point):
        return 0.5 + point.x, 0.5 + point.z - middle + 0.4 * point.y
    beige = Tile("beige_plastic", (0.03, 0.03, 0.97, 0.97))
    end = Vector((0, 0.47, middle))
    shape.add(loft([
        [end] * 25,
        outline(0.34, 0.26, 0.04, 0.47, middle),
        outline(0.44, 0.33, 0.05, 0.42, middle),
        outline(0.78, 0.5, 0.06, 0.16, middle - 0.015),
        outline(0.84, 0.53, 0.05, 0.105, middle - 0.02)], beige, spread))
    shape.add(loft([
        outline(0.8, 0.5, 0.05, 0.105, middle - 0.02),
        outline(0.92, 0.58, 0.05, 0.105, middle - 0.02),
        outline(0.92, 0.58, 0.05, 0.0, middle - 0.02),
        outline(0.914, 0.574, 0.048, -0.014, middle - 0.02),
        outline(0.89, 0.55, 0.042, -0.022, middle - 0.02),
        outline(0.84, 0.49, 0.036, -0.02, middle),
        outline(0.818, 0.468, 0.03, -0.008, middle)], beige, spread))
    dark = Tile("dark_plastic", (0.1, 0.1, 0.9, 0.9))
    shape.add(loft([
        outline(0.818, 0.468, 0.03, -0.008, middle),
        outline(SCREEN[0], SCREEN[1], 0.026, 0.014, middle)], dark, spread))
    # Name plate, buttons and power switch below the screen.
    shape.add(box((0.13, 0.008, 0.032), {FRONT: crop("tower", 0.125, 0.447, 0.402, 0.513), None: "tin"}), (-0.33, -0.024, 0.122))
    for i in range(5):
        shape.add(box((0.034, 0.012, 0.013), "grey_plastic", 0.003), (0.1 + i * 0.046, -0.024, 0.122))
    shape.add(box((0.05, 0.014, 0.03), "grey_plastic", 0.005), (0.39, -0.024, 0.122))
    foot = [(0.0, 0.0), (0.19, 0.0), (0.2, 0.012), (0.18, 0.028), (0.09, 0.045), (0.08, 0.1), (0.0, 0.1)]
    shape.add(lathe(foot, piece("beige_plastic", 0.8), 24, 0.8), (0, 0.2, 0))
    for side in (-1, 1):
        for i in range(7):
            shape.add(box((0.012, 0.018, 0.16), "rubber"), (side * (0.345 - i * 0.0218), 0.2 + i * 0.03, middle), (0, 0, side * 0.62))

    # Keyboard with a frame of its own.
    keys = Shape().add(box((0.62, 0.25, 0.032), "beige_plastic", 0.012))
    keys.add(box((0.575, 0.2, 0.02), {TOP: "keyboard", None: "dark_plastic"}, 0.003), (0, -0.004, 0.012))
    shape.add(keys, (-0.08, -0.31, 0.034), (0.09, 0, 0.03))
    cable = piece("rubber", 0.4)
    shape.add(tube(curve([(0.05, -0.19, 0.03), (0.1, -0.12, 0.007), (0.4, -0.07, 0.007), (0.56, 0.05, 0.007), (0.56, 0.4, 0.007)]), 0.006, cable, 6))

    # Mouse on a pad.
    shape.add(box((0.27, 0.23, 0.006), {TOP: piece("blue_plastic", 0.6), None: "rubber"}), (0.42, -0.31, 0.003), (0, 0, -0.06))
    mouse = box((0.07, 0.118, 0.04), "beige_plastic", 0.019, 3).bend(lambda p: Vector((p.x * (1.0 - 2.0 * max(p.y, 0.0)), p.y, p.z - 4.5 * p.y * p.y * (p.z > 0))))
    mouse.add(box((0.0025, 0.05, 0.004), "rubber"), (0, 0.03, 0.0165), (-0.27, 0, 0))
    mouse.add(box((0.058, 0.0025, 0.004), "rubber"), (0, 0.006, 0.0195))
    shape.add(mouse, (0.42, -0.31, 0.027), (0, 0, 0.2))
    shape.add(tube(curve([(0.41, -0.255, 0.02), (0.4, -0.2, 0.007), (0.47, -0.1, 0.006), (0.6, 0.0, 0.006), (0.6, 0.4, 0.006)]), 0.005, cable, 6))

    shape.add(tower, (0.74, 0.27, 0.277), (0, 0, -0.06), (1.15, 1.15, 1.15))
    shape.add(speaker, (-0.64, 0.12, 0.155), (0, 0, 0.12), (0.54, 0.54, 0.54))
    return shape


def computer_screen():
    """The slightly bulged glass. The game shows its own picture on it."""
    def place(u, v):
        a, b = u * 2.0 - 1.0, v * 2.0 - 1.0
        return a * SCREEN[0] / 2.0, 0.014 - 0.02 * (1.0 - a * a) * (1.0 - b * b), SCREEN_MIDDLE + b * SCREEN[1] / 2.0
    return Shape().grid(place, 12, 8, Whole())


# ---------------------------------------------------------------- hut

# The hut uses the axes of the game: x, height and depth. Its open side is at negative depth.

def timber(length, width, thick, dark=False):
    """A weathered board along the x axis. Long ones repeat the picture."""
    name = "wood_dark" if dark else random.choice(("plank_a", "plank_b"))
    # Every board shows another part of the picture, in either direction.
    low, left = random.uniform(0.0, 0.45), random.uniform(0.0, 0.3)
    left, right = random.choice(((left, left + 0.7), (left + 0.7, left)))
    count = max(1, round(length / 0.8))
    wide = Tile(name, (left, low, right, low + 0.55), (count, 1))
    edge = Tile(name, (left, low, right, low + 0.14), (count, 1))
    return box((length, width, thick), {TOP: wide, BOTTOM: wide, FRONT: edge, BACK: edge, None: crop("wood_dark", 0.1, 0.1, 0.3, 0.4)}, 0.0, count - 1)


def sheet(width, length, look, repeat=(1, 1), depth=0.022):
    """Corrugated metal that lies flat, with the ribs along the y axis."""
    waves = max(2, round(width / 0.15))
    turned = piece(look, 0.8) if repeat == (1, 1) else Tile(look, repeat=repeat)

    def place(u, v):
        return (u - 0.5) * width, (v - 0.5) * length, depth * sin(u * 2.0 * pi * waves)
    return plate(place, waves * 4, repeat[1] * 2, turned, turned, 0.006)


UPRIGHT = (pi / 2, -pi / 2, 0)  # A board that stands and shows its wide side to the front.
SIDEWAYS = (0, -pi / 2, 0)  # A board that stands and shows its wide side to the left and right.


def hut():
    shape = Shape()

    def put(part, x, y, z, turn=(0, 0, 0)):
        shape.add(part, (x, -z, y), turn)

    def boards(count, start, step, length, width, thick, spot, turn, dark=False):
        for i in range(count):
            x, y, z = spot(start + i * step)
            put(timber(length + random.uniform(-0.03, 0.03), width, thick, dark), x, y, z + random.uniform(-0.006, 0.006),
                (turn[0], turn[1] + random.uniform(-0.006, 0.006), turn[2]))

    # Floor.
    put(box((6.3, 3.4, 0.1), {None: Tile("wood_dark", repeat=(3, 2))}, 0.0, 5), 0.0, 0.06, 0.4)
    for i in range(4):
        for j in range(4):
            put(timber(1.62, 0.15, 0.035), -2.44 + j * 1.63, 0.125, -1.9 + i * 0.16, (0, random.uniform(-0.006, 0.006), 0))
    boards(1, 0.0, 0.0, 6.5, 0.1, 0.03, lambda x: (x, 0.06, -1.98), (pi / 2, 0, 0))

    # Frame.
    for x in (-3.0, 3.0):
        for z in (-1.36, 1.85):
            put(timber(2.95, 0.17, 0.17), x, 1.5, z, SIDEWAYS)
        put(timber(3.3, 0.17, 0.17), x, 2.86, 0.25, (0, 0, pi / 2))
    put(timber(6.3, 0.17, 0.2), 0.0, 2.84, -1.36)
    put(timber(6.3, 0.17, 0.2), 0.0, 2.84, 1.85)

    # Walls: boards inside, corrugated metal outside.
    boards(25, -2.88, 0.24, 2.72, 0.232, 0.03, lambda x: (x, 1.48, 1.72), UPRIGHT)
    for side in (-1, 1):
        boards(13, -1.2, 0.24, 2.72, 0.232, 0.03, lambda z: (side * 2.9, 1.48, z), SIDEWAYS)
        for i, look in enumerate(("zinc", "rust", "blue_paint", "zinc") if side > 0 else ("rust", "zinc", "yellow_paint", "rust")):
            put(sheet(0.9, 2.7, look, (1, 2)), side * 3.12, 1.45, -1.06 + i * 0.84, (pi / 2, 0, side * pi / 2))
    for i in range(7):
        put(sheet(0.95, 2.7, ("zinc", "rust", "zinc", "red_paint")[i % 4], (1, 2)), -2.7 + i * 0.9, 1.45, 1.98, (pi / 2, 0, 0))

    # Roof, higher at the front.
    slope = 0.115
    for i, look in enumerate(("rust", "zinc", "blue_paint", "zinc", "rust", "zinc", "rust", "zinc")):
        put(sheet(0.94, 3.95, look, (1, 3), 0.026), -3.08 + i * 0.88, 3.17 + 0.02 * (i % 2), 0.38 + random.uniform(-0.05, 0.05),
            (slope, random.uniform(-0.012, 0.012), random.uniform(-0.012, 0.012)))
    chimney = tube([(0, 0, 0), (0, 0, 0.45), (0, 0, 0.95)], 0.11, Tile("rust", (0, 0, 1, 1), (2, 1)), 14)
    chimney.add(lathe([(0.2, 1.02), (0.02, 1.13), (0.0, 1.13)], piece("zinc", 0.6), 14))
    for turn in (0.3, 2.4, 4.5):
        chimney.add(box((0.012, 0.012, 0.14), "steel"), (0.105 * cos(turn), 0.105 * sin(turn), 0.98))
    put(chimney, 1.95, 2.95, 1.0)

    # Counter.
    boards(24, -2.76, 0.24, 0.93, 0.232, 0.035, lambda x: (x, 0.6, -1.42), UPRIGHT)
    for y in (0.24, 0.92):
        boards(1, 0.0, 0.0, 5.7, 0.09, 0.03, lambda x: (x, y, -1.452), (pi / 2, 0, 0))
    for i in range(4):
        for j in range(3):
            length = (1.7, 2.1, 1.9)[(i + j) % 3]
            left = -2.85 + sum((1.7, 2.1, 1.9)[(i + k) % 3] for k in range(j))
            put(timber(length - 0.006, 0.268, 0.06), left + length / 2.0, 1.08 + random.uniform(-0.002, 0.002), -1.5 + i * 0.272)
    put(box((5.72, 0.012, 0.05), {None: Tile("steel", (0.05, 0.3, 0.95, 0.5), (3, 1))}, 0.0, 2), 0.0, 1.082, -1.64)

    # Shelves on the back wall.
    for side in (-1, 1):
        for y in (1.3, 2.1):
            put(timber(1.85, 0.36, 0.035), side * 1.9, y, 1.5)
            for x in (-0.75, 0.75):
                put(box((0.03, 0.3, 0.012), "steel"), side * 1.9 + x, y - 0.024, 1.53)
                put(box((0.03, 0.012, 0.22), "steel"), side * 1.9 + x, y - 0.13, 1.69)

    # Awning of striped tarpaulin on a steel frame.
    width, front, wall, high, low = 6.27 / 11.0, -2.72, -1.5, 2.8, 2.34
    for i in range(11):
        look = "red_plastic" if i % 2 == 0 else "white_plastic"
        left = -6.27 / 2.0 + i * width

        def cloth(u, v):
            sag = 0.09 * sin(pi * v) + 0.015 * sin(pi * u) * sin(pi * v)
            return left + u * width, -(wall + (front - wall) * v), high + (low - high) * v - sag

        def fringe(u, v):
            return left + u * width, -front + 0.012 + 0.012 * sin(v * 3.0 + i), low - v * (0.17 + 0.07 * sin(pi * u))
        shape.add(plate(cloth, 3, 8, piece(look, 0.7), piece(look, 0.7), 0.006))
        shape.add(plate(fringe, 8, 2, piece(look, 0.4), piece(look, 0.4), 0.005))
    steel = piece("steel", 0.6)
    put(tube([(-3.16, 0, 0), (0, 0, 0), (3.16, 0, 0)], 0.024, steel, 8), 0.0, low - 0.012, front + 0.02)
    for x in (-3.08, 3.08):
        put(tube([(0, 0, 0), (0, 0, low - 0.01)], 0.032, piece("rust", 0.6), 9), x, 0.0, front + 0.02)
        put(tube([(0, front - wall, low - high), (0, 0, 0)], 0.018, steel, 7), x, high, wall)

    # Sign.
    for x in (-1.6, 1.6):
        put(timber(1.25, 0.1, 0.1), x, 3.22, -1.58, SIDEWAYS)
    put(box((3.9, 0.05, 0.92), {None: Tile("wood_dark", repeat=(3, 1))}, 0.0, 2), 0.0, 3.37, -1.68)
    put(box((3.7, 0.02, 0.74), {None: "tin", BACK: Tile("yellow_paint", (0.0, 0.1, 1.0, 0.6), (3, 1))}, 0.0, 2), 0.0, 3.37, -1.712)

    # Lamp shades over the counter.
    for x in (-1.45, 1.45):
        shade = lathe([(0.24, 0.0), (0.2, 0.05), (0.07, 0.13), (0.045, 0.2), (0.0, 0.2)], piece("green_glass", 0.5), 18)
        shade.add(lathe([(0.0, 0.185), (0.04, 0.185), (0.065, 0.12), (0.19, 0.045), (0.235, 0.0)], piece("white_plastic", 0.5), 18))
        shade.add(tube([(0, 0, 0.19), (0, 0, 0.62)], 0.009, piece("rubber", 0.3), 5))
        put(shade, x, 2.24, -1.4)
    return shape
