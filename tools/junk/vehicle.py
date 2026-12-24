"""The drill vehicle, welded together from things of the scrapyard.

It looks along the y axis. The origin is the middle of the ball that the game uses for collisions,
so the ground lies about one metre below it. The driver's eyes are at (0, -0.25, 0.86).
"""
from math import atan2, cos, pi, sin

from mathutils import Vector

from shapes import (
    BACK, BOTTOM, FRONT, LEFT, RIGHT, TOP, Shape, Tile, aim, bolt, box, crop, curve, disc, lathe, piece,
    plate, resample, rounded, spot, sweep, tube)
from shop_models import sheet

# Where the drill head turns. The game places it there.
DRILL = Vector((0.0, 0.95, -0.15))
TRACK, TRACK_WIDTH, SHOES = 0.7, 0.32, 46
HEADLIGHTS = [(-0.46, 0.75, 0.2, 0.08), (0.46, 0.75, 0.2, 0.08)] + [(x, 0.44, 1.4, 0.055) for x in (-0.45, -0.17, 0.17, 0.45)]


def sign(row, width):
    """One of the four stickers, seen from the negative y axis."""
    picture = spot("signs", 0.004, 1.0 - row / 4.0 - 0.246, 0.996, 1.0 - row / 4.0 - 0.004)
    return box((width, 0.004, width / 4.0), {FRONT: picture, None: "tin"})


def yellow(size=0.6):
    return piece("yellow_paint", size)


# ---------------------------------------------------------------- drill head

def drill_head(blade, groove, stones):
    """A cone with three spiral blades that carry the teeth. It starts at the origin and turns clockwise."""
    starts, twist, length, radius = 3, 0.95, 1.12, 0.55
    shape = Shape()

    def high(t):
        return radius * (1.0 - t) ** 0.82 + 0.02

    def around(a, t, share):
        """A point on the blade: a from 0 to 1 is the way to the next blade."""
        angle = 2.0 * pi * (a / starts + twist * t)
        return Vector((high(t) * share * sin(angle), length * t, high(t) * share * cos(angle)))
    rows = [i / 26.0 for i in range(27)]
    for start in range(starts):
        for look, outline in ((groove, [(0.40, 0.70), (0.62, 0.66), (0.85, 0.66), (1.03, 0.70)]), (blade, [(0.03, 0.70), (0.09, 0.98), (0.14, 1.0), (0.29, 0.98), (0.40, 0.70)])):
            steps = [a for a, _ in outline]

            def place(u, v):
                a, share = outline[round(u * (len(outline) - 1))]
                return around(start + a, v, share)
            shape.grid(place, [i / (len(steps) - 1) for i in range(len(steps))], rows, Tile(look, (0.05, 0.05, 0.95, 0.95), (1, 2)))
        for i in range(9):
            t = 0.04 + i * 0.104
            spot_at = around(start + 0.16, t, 0.985)
            out = Vector((spot_at.x, 0.0, spot_at.z)).normalized()
            ahead = Vector((0, 1, 0)).cross(out)
            way = (out * 0.8 + ahead * 0.45 + Vector((0, 0.55, 0))).normalized()
            size = 0.45 + 0.45 * (1.0 - t)
            if stones:
                gem = lathe([(0.0, -0.02), (0.05, 0.0), (0.056, 0.025), (0.034, 0.06), (0.0, 0.066)], piece("diamond", 0.45), 6)
                shape.add(lathe([(0.068, -0.03), (0.068, 0.008), (0.05, 0.016)], piece("steel", 0.3), 8), spot_at, aim(way), (size,) * 3)
                shape.add(gem, spot_at, aim(way), (size,) * 3)
            else:
                tooth = lathe([(0.052, -0.05), (0.048, 0.02), (0.03, 0.035), (0.026, 0.06), (0.0, 0.115)], piece("tin", 0.4), 8)
                shape.add(tooth, spot_at, aim(way), (size,) * 3)
    tip = lathe([(0.075, 0.0), (0.06, 0.05), (0.0, 0.16)], piece("diamond" if stones else "tin", 0.4), 5)
    shape.add(tip, (0, length - 0.05, 0), (-pi / 2, 0, 0))
    # The back shows the driver how the blades turn.
    edge = [around(start + a, 0.0, share) for start in range(starts) for a, share in ((0.03, 0.7), (0.09, 0.98), (0.14, 1.0), (0.29, 0.98), (0.4, 0.7), (0.62, 0.66), (0.85, 0.66))]
    edge.append(edge[0])

    def back(u, v):
        return edge[round(u * (len(edge) - 1))] * v
    shape.grid(back, len(edge) - 1, 2, "steel", lambda u, v: (0.5 + back(u, v).x * 0.8, 0.5 + back(u, v).z * 0.8))
    shape.add(lathe([(0.2, -0.05), (0.33, -0.05), (0.35, -0.03), (0.35, 0.0)], Tile("steel", (0.0, 0.0, 1.0, 0.3), (4, 1)), 30), turn=(-pi / 2, 0, 0))
    for start in range(starts):
        for share in (0.72, 0.88):
            shape.add(bolt(0.022, "tin"), around(start + 0.21, 0.0, share), (pi / 2, 0, 0))
    return shape


# ---------------------------------------------------------------- tracks

def track_line():
    """The way of the chain: along the ground, around the front wheel, back and around the sprocket."""
    line = [(0, -0.5, -0.95), (0, 0.62, -0.95)]
    line += [(0, 0.76 + 0.27 * cos(a), -0.68 + 0.27 * sin(a)) for a in [-1.35 + i * 0.3 for i in range(10)]]
    line += [(0, 0.3, -0.432), (0, -0.2, -0.415), (0, -0.6, -0.385)]
    line += [(0, -0.8 + 0.25 * cos(a), -0.62 + 0.25 * sin(a)) for a in [1.6 + i * 0.3 for i in range(9)]]
    return resample(line, SHOES, closed=True)


def track(side, gear):
    shape = Shape()
    line = track_line()
    pitch = (line[1] - line[0]).length
    shape.add(sweep(line, rounded(0.03, 0.15, 0.006, 1), piece("rubber", 0.6), (1, 0, 0), closed=True))
    for i, point in enumerate(line):
        way = line[(i + 1) % SHOES] - line[i - 1]
        turn = (-atan2(way.z, way.y), pi, 0)
        shoe = box((TRACK_WIDTH, pitch * 0.93, 0.02), {None: piece("shoe", 0.55)}, 0.0).add(
            box((TRACK_WIDTH, 0.016, 0.032), {None: piece("steel", 0.4), BOTTOM: None}), (0, -pitch * 0.2, 0.024))
        outside = Vector((0.0, way.z, -way.y)).normalized()
        shape.add(shoe, point + outside * 0.024, turn)

    out = side * pi / 2.0
    hub = [(0.085, 0.045), (0.055, 0.05), (0.045, 0.07), (0.0, 0.07)]
    for y, z, radius in ((0.76, -0.68, 0.245), (-0.42, -0.862, 0.082), (-0.14, -0.862, 0.082), (0.14, -0.862, 0.082), (0.42, -0.862, 0.082)):
        big = radius > 0.2
        rim = [(radius, -0.06), (radius, 0.06), (radius * 0.84, 0.06), (radius * 0.72, 0.02)]
        wheel = lathe(rim + (hub if big else [(0.036, 0.04), (0.03, 0.065), (0.0, 0.065)]), Tile("yellow_paint" if big else "shoe", (0.1, 0.1, 0.9, 0.9), (2, 1)), 24 if big else 16)
        shape.add(wheel, (side * 0.06, y, z), (0, out, 0))
        for i in range(6 if big else 0):
            shape.add(bolt(0.012), (side * 0.105, y + 0.12 * cos(i * pi / 3), z + 0.12 * sin(i * pi / 3)), (0, out, 0))
    shape.add(gear, (side * 0.05, -0.8, -0.62), (0, out, 0), (0.88, 0.88, 1.0))
    for i in range(6):
        shape.add(bolt(0.014), (side * 0.12, -0.8 + 0.06 * cos(i * pi / 3), -0.62 + 0.06 * sin(i * pi / 3)), (0, out, 0))
    for y in (-0.25, 0.28):
        shape.add(lathe([(0.045, -0.05), (0.045, 0.04), (0.04, 0.05), (0.0, 0.05)], piece("steel", 0.4), 12), (0, y, -0.475), (0, out, 0))
    beam = box((0.13, 1.1, 0.2), {None: yellow(), TOP: "mud", (RIGHT if side > 0 else LEFT): Tile("yellow_paint", (0.0, 0.2, 1.0, 0.45))}, 0.015)
    shape.add(beam, (0, -0.03, -0.66))
    shape.add(sign(0, 0.5), (side * 0.068, -0.05, -0.66), (0, 0, out))
    for y in (-0.5, 0.42):
        shape.add(bolt(0.016), (side * 0.065, y, -0.64), (0, out, 0))
    return shape


def fender(side):
    """Tread plate over the track with a slope at the front."""
    shape = Shape()
    line = [(0, -1.08, -0.36), (0, -1.0, -0.29), (0, 0.72, -0.29), (0, 1.0, -0.42)]
    steps = resample(curve(line, 3), 15)

    def place(u, v):
        point = steps[round(v * 14)]
        return Vector(((u - 0.5) * 0.36, point.y, point.z))
    shape.add(plate(place, 2, 14, Tile("checker", repeat=(1, 5)), piece("mud", 0.8), 0.014))
    edge = [Vector((side * 0.18, p.y, p.z - 0.02)) for p in steps]
    shape.add(sweep(edge, rounded(0.014, 0.055, 0.004, 1), yellow(0.4), caps=yellow(0.2)))
    flap = box((0.34, 0.016, 0.2), {None: "rubber"}, 0.0, 1)
    shape.add(flap, (0, -1.09, -0.46), (-0.12, 0, 0))
    return shape


# ---------------------------------------------------------------- body

def slab(points, width, look, others):
    """A body with a side view given by (y, z) points, listed clockwise as seen from the right.

    others gives single faces a look of their own, by the number of their first point.
    """
    shape = Shape()
    count = len(points)
    middle = (sum(y for y, _ in points) / count, sum(z for _, z in points) / count)
    for i in range(count):
        a, b = points[i], points[(i + 1) % count]

        def place(u, v):
            return (u - 0.5) * width, a[0] + (b[0] - a[0]) * v, a[1] + (b[1] - a[1]) * v
        shape.grid(place, 1, 1, others.get(i, look))
    low = (min(y for y, _ in points), min(z for _, z in points))
    size = max(max(y for y, _ in points) - low[0], max(z for _, z in points) - low[1])
    for side in (1, -1):
        def cap(u, v):
            index = round(u * count) % count
            y, z = points[index if side > 0 else -index % count]
            return side * width / 2.0, middle[0] + (y - middle[0]) * v, middle[1] + (z - middle[1]) * v

        def flat(u, v):
            _, y, z = cap(u, v)
            return (y - low[0]) / size, (z - low[1]) / size
        shape.grid(cap, count, 1, look, flat)
    return shape


def seat():
    shape = box((0.46, 0.46, 0.13), {None: "leather"}, 0.04, 2)
    for x in (-0.24, 0.24):
        shape.add(box((0.05, 0.42, 0.12), {None: "rubber"}, 0.02), (x, 0, 0.01))
    back = box((0.46, 0.12, 0.6), {None: "leather"}, 0.05, 2)
    for x in (-0.19, 0.19):
        back.add(box((0.08, 0.15, 0.5), {None: "rubber"}, 0.03), (x, 0.01, 0))
    shape.add(back, (0, -0.26, 0.3), (0.16, 0, 0))
    return shape.dent(0.02, 5.0, 40)


def lever(tall, lean):
    top = Vector((lean * 0.2, 0.02, tall))
    shape = tube([(0, 0, 0), top * 0.5, top], 0.009, piece("tin", 0.4), 8)
    shape.add(lathe([(0.016, -0.02), (0.02, 0.0), (0.021, 0.06), (0.026, 0.085), (0.02, 0.1), (0.0, 0.104)], Tile("grip", (0.1, 0.1, 0.9, 0.5)), 12), top, aim(top))
    shape.add(lathe([(0.009, 0.0), (0.009, 0.006), (0.0, 0.009)], piece("red_plastic", 0.1), 8), top + top.normalized() * 0.102, aim(top))
    return shape.add(lathe([(0.04, 0.0), (0.034, 0.02), (0.014, 0.045), (0.009, 0.06)], piece("rubber", 0.4), 12))


def pod(upper):
    """An instrument box that looks back at the driver."""
    face = spot("dashboard", 0.01, 0.5 if upper else 0.0, 0.99, 1.0 if upper else 0.5)
    shape = box((0.3, 0.07, 0.16), {None: "dark_plastic"}, 0.012)
    shape.add(box((0.286, 0.006, 0.143), {FRONT: face, None: "rubber"}), (0, -0.036, 0))
    hood = plate(lambda u, v: ((u - 0.5) * 0.31, 0.04 - 0.1 * v, 0.084 + 0.006 * sin(pi * v)), 1, 3, piece("rubber", 0.4), piece("rubber", 0.4), 0.006)
    return shape.add(hood).add(tube([(0, 0.02, -0.07), (0, 0.1, -0.5)], 0.02, piece("steel", 0.4), 8))


def headlight(radius):
    """The housing looks along the y axis. The glass is a model of its own, so that it can shine."""
    shape = lathe([(0.0, -0.09), (radius * 0.5, -0.085), (radius * 0.95, -0.03), (radius * 1.08, -0.01), (radius * 1.08, 0.012), (radius * 0.97, 0.014), (radius * 0.95, 0.0)],
                  Tile("dark_plastic", (0.1, 0.1, 0.9, 0.9)), 20)
    shape.add(lathe([(radius * 1.1, -0.004), (radius * 1.1, 0.014), (radius * 0.96, 0.017)], piece("tin", 0.4), 20))
    return Shape().add(shape, turn=(-pi / 2, 0, 0))


def lights():
    shape = Shape()
    for x, y, z, radius in HEADLIGHTS:
        shape.add(disc(radius * 1.12, 0.0, spot("lamp", 0.0, 0.0, 1.0, 1.0), 20, bulge=0.012, rings=2), (x, y + 0.004, z), (-pi / 2, 0, 0))
    return shape


def radiator():
    """The cooler at the back. The things in the heap have loose hoses, this one does not."""
    shape = box((0.84, 0.07, 0.56), {FRONT: "radiator", BACK: "radiator", None: "dark_plastic"}, 0.01)
    for z in (-0.3, 0.3):
        shape.add(box((0.82, 0.1, 0.07), {None: "steel"}, 0.02), (0, 0, z))
    shape.add(lathe([(0.03, 0.0), (0.034, 0.012), (0.034, 0.024), (0.0, 0.028)], piece("tin", 0.3), 10), (0.2, 0, 0.335))
    for x in (-0.2, 0.0, 0.2):
        shape.add(box((0.02, 0.012, 0.56), {None: yellow(0.2)}), (x, -0.045, 0))
    return shape


def machine(gear, motor, barrel, oil_can, crowbar):
    shape = Shape()
    for side in (-1, 1):
        shape.add(track(side, gear), (side * TRACK, 0, 0))
        shape.add(fender(side), (side * TRACK, 0, 0))

    # Hull between the tracks.
    hull = [(-1.02, -0.36), (0.6, -0.36), (0.74, -0.5), (0.74, -0.7), (0.6, -0.84), (-0.9, -0.84), (-1.02, -0.7)]
    shape.add(slab(hull, 1.02, yellow(0.9), {4: "mud"}))
    shape.add(box((1.1, 1.72, 0.12), {None: yellow(), LEFT: Tile("panel", (0, 0.0, 1, 0.14), (2, 1)), RIGHT: Tile("panel", (0, 0.0, 1, 0.14), (2, 1)), TOP: Tile("checker", repeat=(2, 3))}, 0.0, 5), (0, -0.16, -0.24))

    # Hood in front of the driver.
    hood = [(0.16, 0.2), (0.6, 0.12), (0.72, 0.02), (0.72, -0.36), (0.16, -0.36)]
    shape.add(slab(hood, 0.98, yellow(0.9), {}))
    shape.add(box((0.5, 0.36, 0.02), {TOP: "vent", None: yellow(0.2)}, 0.004), (0, 0.385, 0.166), (-0.18, 0, 0))
    for side in (-1, 1):
        shape.add(sign(1, 0.42), (side * 0.492, 0.42, -0.08), (0, 0, side * pi / 2))
        for y, z in ((0.22, 0.14), (0.22, -0.13), (0.66, -0.13), (0.64, 0.04)):
            shape.add(bolt(0.013), (side * 0.49, y, z), (0, side * pi / 2, 0))
        shape.add(tube(curve([(side * 0.43, 0.24, 0.17), (side * 0.43, 0.26, 0.24), (side * 0.43, 0.5, 0.2), (side * 0.43, 0.52, 0.12)], 3), 0.011, piece("dark_plastic", 0.4), 7))

    # Gear housing that carries the drill head.
    front = lathe([(0.3, -0.44), (0.33, -0.34), (0.34, -0.26), (0.43, -0.24), (0.43, -0.15), (0.36, -0.13), (0.36, -0.055), (0.2, -0.05)], Tile("steel", (0.05, 0.05, 0.95, 0.95), (4, 1)), 32)
    shape.add(front, DRILL, (-pi / 2, 0, 0))
    ring = lathe([(0.432, -0.24), (0.443, -0.23), (0.443, -0.16), (0.432, -0.15)], Tile("hazard", (0.0, 0.3, 1.0, 0.42), (6, 1)), 36)
    shape.add(ring, DRILL, (-pi / 2, 0, 0))
    for i in range(16):
        angle = (i + 0.5) * pi / 8.0
        shape.add(bolt(0.017), DRILL + Vector((0.395 * sin(angle), -0.145, 0.395 * cos(angle))), (-pi / 2, 0, 0))
    for side in (-1, 1):
        # Hydraulic cylinders and hoses.
        back, tip = Vector((side * 0.5, 0.14, 0.02)), Vector((side * 0.4, 0.78, -0.1))
        middle = back.lerp(tip, 0.62)
        shape.add(tube([back, middle], 0.036, piece("dark_plastic", 0.5), 12))
        shape.add(tube([middle, tip], 0.018, piece("tin", 0.4), 10))
        shape.add(lathe([(0.0, -0.01), (0.042, -0.01), (0.042, 0.03), (0.02, 0.034)], piece("steel", 0.3), 12), middle, aim(tip - back))
        for point in (back, tip):
            shape.add(box((0.05, 0.08, 0.08), {None: piece("rust", 0.4)}, 0.015), point)
        for i in range(2):
            x = side * (0.12 + i * 0.09)
            shape.add(tube(curve([(x, 0.68, 0.06), (x, 0.78, 0.2 - i * 0.03), (x * 1.15, 0.86, 0.16), (x * 1.2, 0.8, 0.02)], 4), 0.016, piece("rubber", 0.5), 8))
            shape.add(lathe([(0.02, 0.0), (0.02, 0.03), (0.016, 0.034)], piece("copper", 0.2), 8), (x, 0.675, 0.05), aim((0, 0.5, 0.7)))

    # Warning stripes at the front.
    for side in (-1, 1):
        shape.add(box((0.34, 0.03, 0.12), {None: "steel", BACK: Tile("hazard", (0.0, 0.0, 1.0, 0.36))}, 0.006), (side * TRACK, 1.005, -0.45), (0.45, 0, 0))
    blade = [(0.8, -0.62), (0.9, -0.66), (0.98, -0.86), (0.94, -0.88), (0.84, -0.7), (0.76, -0.68)]
    shape.add(slab(blade, 0.98, Tile("hazard", (0.0, 0.0, 1.0, 0.3), (2, 1)), {}))

    # Driver's place.
    shape.add(seat(), (0, -0.33, 0.02))
    shape.add(box((0.34, 0.34, 0.14), {None: "dark_plastic"}, 0.01), (0, -0.33, -0.1))
    for side in (-1, 1):
        shape.add(pod(side < 0), (side * 0.42, 0.27, 0.565), (-0.62, 0, side * -0.42))
        shape.add(lever(0.4, side * -0.25), (side * 0.17, 0.2, 0.17))
        shape.add(box((0.1, 0.02, 0.13), {None: "grip"}, 0.004), (side * 0.1, 0.1, -0.08), (0.7, 0, 0))
        shape.add(box((0.05, 0.5, 0.36), {None: yellow(), (RIGHT if side > 0 else LEFT): crop("panel", 0, 0.1, 1, 0.95)}, 0.012), (side * 0.53, -0.38, 0.0))
        shape.add(box((0.09, 0.4, 0.03), {None: "leather"}, 0.012), (side * 0.53, -0.38, 0.195))

    # Engine from a car, with a bulkhead behind the driver.
    shape.add(box((1.04, 0.03, 0.72), {None: yellow(), FRONT: "checker", BACK: "checker"}, 0.006), (0, -0.66, 0.16))
    shape.add(motor, (0, -0.9, 0.08), (0, 0, pi / 2), (0.92, 1.15, 1.0))
    shape.add(radiator(), (0, -1.17, 0.08))
    for side in (-1, 1):
        shape.add(tube(curve([(side * 0.44, -0.68, 0.42), (side * 0.44, -1.2, 0.42), (side * 0.44, -1.2, -0.2)], 4), 0.02, piece("yellow_paint", 0.5), 8))
    shape.add(tube([(-0.44, -1.2, 0.4), (0.44, -1.2, 0.4)], 0.02, piece("yellow_paint", 0.5), 8))
    pipe = tube(curve([(0.3, -0.9, 0.24), (0.44, -0.86, 0.3), (0.45, -0.84, 0.8), (0.45, -0.84, 1.34)], 4), 0.034, Tile("rust", (0, 0, 1, 1), (1, 2)), 12)
    pipe.add(lathe([(0.052, 0.0), (0.052, 0.34)], Tile("steel", (0.0, 0.0, 1.0, 0.6), (2, 1)), 14), (0.45, -0.84, 0.62))
    for z in (0.62, 0.96):
        pipe.add(lathe([(0.034, 0.0), (0.056, 0.0), (0.056, 0.012), (0.034, 0.012)], piece("rust", 0.3), 14), (0.45, -0.84, z - 0.006))
    pipe.add(disc(0.038, 0.0, piece("rust", 0.2), 12, bulge=0.008), (0.45, -0.868, 1.366), (0.75, 0, 0)).add(disc(0.038, 0.0, piece("rust", 0.2), 12, up=False), (0.45, -0.868, 1.366), (0.75, 0, 0))
    shape.add(pipe)
    cleaner = lathe([(0.03, 0.0), (0.03, 0.12), (0.085, 0.13), (0.09, 0.15), (0.09, 0.26), (0.1, 0.265), (0.1, 0.285), (0.04, 0.32), (0.0, 0.32)], Tile("tin", (0.05, 0.05, 0.95, 0.95)), 18)
    shape.add(cleaner, (-0.22, -0.86, 0.3))
    # A barrel as the fuel tank, a tool box, a can of oil and a spare crowbar.
    tank = Shape().add(barrel, turn=(0, pi / 2, 0), scale=(0.56, 0.56, 0.56))
    shape.add(tank, (-0.7, -0.98, -0.12), (0, 0, pi / 2))
    for y in (-0.86, -0.62):
        shape.add(lathe([(0.172, -0.014), (0.176, -0.012), (0.176, 0.012), (0.172, 0.014)], piece("steel", 0.4), 20), (-0.7, y, -0.12), (pi / 2, 0, 0))
    chest = box((0.26, 0.5, 0.2), {None: "red_paint"}, 0.012)
    chest.add(box((0.268, 0.508, 0.012), {None: "rubber"}), (0, 0, 0.045))
    chest.add(tube(curve([(0, -0.09, 0.1), (0, -0.09, 0.135), (0, 0.09, 0.135), (0, 0.09, 0.1)], 3), 0.008, piece("tin", 0.3), 6))
    for y in (-0.14, 0.14):
        chest.add(box((0.012, 0.04, 0.06), {None: "tin"}, 0.002), (0.134, y, 0.04))
    shape.add(chest, (0.71, -0.62, -0.18))
    shape.add(oil_can, (0.71, -0.16, -0.14), (0, 0, pi / 2 + 0.06), (0.72, 0.9, 0.78))
    shape.add(crowbar, (-0.585, -0.12, 0.06), (0, -pi / 2, 0), (0.8, 0.8, 0.8))
    for y in (-0.5, 0.1):
        shape.add(box((0.06, 0.03, 0.05), {None: "steel"}, 0.006), (-0.565, y, 0.06))

    # Roll bars with a roof.
    paint = Tile("yellow_paint", (0.1, 0.0, 0.4, 1.0), (1, 2))
    for side in (-1, 1):
        bars = [(0.53, 0.2, -0.2), (0.57, 0.3, 0.3), (0.53, 0.42, 1.28), (0.53, 0.3, 1.315), (0.53, -0.6, 1.315), (0.53, -0.7, 1.24), (0.53, -0.7, -0.2)]
        shape.add(tube(curve([(side * x, y, z) for x, y, z in bars], 4), 0.026, paint, 10))
        shape.add(tube([(side * 0.53, -0.69, 0.8), (side * 0.53, -0.2, 1.31)], 0.016, paint, 8))
    for y, z in ((0.36, 1.31), (-0.1, 1.315), (-0.64, 1.3), (-0.7, 0.62)):
        shape.add(tube([(-0.53, y, z), (0.53, y, z)], 0.02, paint, 8))
    shape.add(sheet(1.3, 1.36, "zinc", (1, 2), 0.013), (0, -0.14, 1.362))
    for y in (-0.8, 0.52):
        shape.add(box((1.3, 0.03, 0.05), {None: yellow(), BACK: Tile("yellow_paint", (0.0, 0.3, 1.0, 0.4))}, 0.006), (0, y, 1.362))
    beacon = lathe([(0.055, 0.0), (0.055, 0.02), (0.045, 0.026), (0.045, 0.09), (0.03, 0.112), (0.0, 0.116)], piece("orange_plastic", 0.5), 16)
    shape.add(beacon, (-0.36, -0.55, 1.37))
    mirror = tube(curve([(0.0, 0.0, 0.0), (-0.12, 0.05, 0.02), (-0.14, 0.05, 0.1)], 3), 0.008, piece("dark_plastic", 0.3), 6)
    mirror.add(box((0.1, 0.02, 0.17), {None: "dark_plastic", FRONT: crop("tin", 0.2, 0.2, 0.7, 0.8)}, 0.008), (-0.14, 0.045, 0.16), (0, 0, -0.35))
    shape.add(mirror, (-0.55, 0.38, 0.88))

    for x, y, z, radius in HEADLIGHTS:
        shape.add(headlight(radius), (x, y, z))
        shape.add(box((0.05, 0.08, 0.06), {None: "steel"}, 0.006), (x, y - 0.05, z - radius))
    return shape
