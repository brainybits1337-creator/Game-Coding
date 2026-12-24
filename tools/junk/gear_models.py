"""The tools for the hand and everything else that the shop sells, except for the vehicle.

Tools in the hand point forwards along the y axis, wares show their front to the negative y axis.
"""
import random
from math import cos, pi, sin, sqrt

from mathutils import Vector

from shapes import (
    BACK, Shape, Tile, aim, bolt, box, curve, disc, hose, lathe, piece, plate, resample, rounded, spot, sweep, tube)

AHEAD = (-pi / 2, 0, 0)  # Turns something that looks up so that it looks along the y axis.


def bar(path, sizes, look, up=(0, 0, 1), radius=0.2, caps=None):
    """A flat bar whose (width, height) changes along its path."""
    outlines = [rounded(w, h, min(w, h) * radius, 1) for w, h in sizes]
    return sweep(path, outlines, look, up, caps=caps)


def wrapped(angles, heights, radius, look, squash=1.0, steps=8):
    """A sticker on a round surface. radius(z) is the surface below it."""
    def place(u, v):
        angle = angles[0] + (angles[1] - angles[0]) * u
        z = heights[0] + (heights[1] - heights[0]) * v
        r = radius(z) + 0.0015
        return r * sin(angle), -r * cos(angle) * squash, z
    return Shape().grid(place, steps, 3, look)


def profile_at(profile):
    """The radius of a turned shape at some height."""
    def radius(z):
        for (r1, z1), (r2, z2) in zip(profile, profile[1:]):
            if z1 <= z <= z2:
                return r1 + (r2 - r1) * (z - z1) / max(z2 - z1, 1e-9)
        return profile[-1][0]
    return radius


# ---------------------------------------------------------------- tools for the hand

def crowbar():
    """A hexagonal bar. One end is a flat chisel, the other a goose neck with a split claw."""
    neck = curve([(0, 0.3, 0.0), (0, 0.44, 0.0), (0, 0.545, 0.02), (0, 0.565, 0.115), (0, 0.5, 0.165)], 6)
    paint = Tile("red_paint", (0.1, 0, 0.5, 1), (1, 3))
    shape = tube([(0, -0.4, 0.0), (0, -0.1, 0.0), (0, 0.1, 0.0)] + neck, 0.0195, paint, 6)
    # Bare steel where the paint has worn off.
    shape.add(tube(neck[-5:], 0.0202, piece("steel", 0.4), 6))
    way = (neck[-1] - neck[-2]).normalized()
    flat = way.cross(Vector((1, 0, 0)))
    for side in (-1, 1):
        start = neck[-1] - way * 0.012
        steps = [start + Vector((side * x, 0, 0)) + way * d + flat * -k for x, d, k in ((0.0105, 0.0, 0.0), (0.013, 0.035, 0.002), (0.0165, 0.075, 0.009), (0.019, 0.108, 0.021))]
        shape.add(bar(steps, [(0.02, 0.034), (0.019, 0.022), (0.015, 0.011), (0.011, 0.003)], piece("steel", 0.5), flat, caps=piece("steel", 0.2)))
    chisel = [(0, -0.39, 0.0), (0, -0.46, 0.0), (0, -0.53, 0.012), (0, -0.58, 0.028)]
    shape.add(bar(chisel, [(0.034, 0.034), (0.04, 0.026), (0.046, 0.013), (0.05, 0.003)], piece("steel", 0.5), caps=piece("steel", 0.2)))
    shape.add(lathe([(0.021, 0.0), (0.0255, 0.006), (0.0255, 0.2), (0.021, 0.206)], Tile("grip", (0.05, 0.05, 0.95, 0.95), (1, 2)), 12), (0, -0.33, 0), AHEAD)
    return shape


def claw():
    """A long grabber: a trigger pulls the rod, the rod closes four steel fingers."""
    shape = tube([(0, -0.55, 0), (0, -0.1, 0), (0, 0.33, 0)], 0.0185, Tile("yellow_paint", (0.1, 0.1, 0.5, 0.9), (1, 2)), 12)
    shape.add(lathe([(0.0, -0.56), (0.02, -0.56), (0.0225, -0.555), (0.0225, -0.47), (0.0185, -0.465)], piece("rubber", 0.5), 12), turn=AHEAD)
    rod = piece("tin", 0.5)
    shape.add(tube([(0, -0.38, 0.036), (0, 0.36, 0.036)], 0.006, rod, 7))
    for y in (-0.3, -0.02, 0.25):
        shape.add(box((0.05, 0.03, 0.07), "dark_plastic", 0.012), (0, y, 0.014))
        shape.add(bolt(0.006), (0.025, y, 0.014), (0, pi / 2, 0)).add(bolt(0.006), (-0.025, y, 0.014), (0, -pi / 2, 0))
    # Spring around the rod.
    coil = [(0.0125 * cos(i * 0.7), 0.04 + i * 0.0016, 0.036 + 0.0125 * sin(i * 0.7)) for i in range(110)]
    shape.add(tube(coil, 0.0022, piece("steel", 0.3), 4))
    # Pistol grip with a trigger.
    shape.add(sweep([(0, -0.4, 0.0), (0, -0.44, -0.05), (0, -0.47, -0.13)], rounded(0.034, 0.05, 0.014), Tile("grip", (0.05, 0.05, 0.95, 0.95)), caps="rubber"))
    shape.add(tube(curve([(0, -0.33, 0.03), (0, -0.33, -0.02), (0, -0.37, -0.06), (0, -0.4, -0.1)]), 0.007, piece("red_plastic", 0.4), 7))
    # Head with four hinged fingers.
    head = [(0.026, -0.02), (0.034, 0.0), (0.034, 0.05), (0.05, 0.06), (0.05, 0.085), (0.03, 0.1), (0.0, 0.1)]
    shape.add(lathe(head, piece("steel", 0.7), 14), (0, 0.3, 0), AHEAD)
    shape.add(lathe([(0.0205, 0.0), (0.026, 0.004), (0.026, 0.02), (0.0, 0.026)], piece("tin", 0.3), 12), (0, 0.4, 0), AHEAD)
    for i in range(4):
        angle = pi / 4 + i * pi / 2
        out, across = Vector((cos(angle), 0, sin(angle))), Vector((-sin(angle), 0, cos(angle)))
        line = [out * r + Vector((0, y, 0)) for r, y in ((0.035, 0.365), (0.085, 0.385), (0.135, 0.44), (0.15, 0.52), (0.13, 0.6), (0.085, 0.66), (0.045, 0.685))]
        steps = resample(curve(line, 3), 14)
        sizes = [(0.024 - 0.0006 * k, 0.011) for k in range(11)] + [(0.0155, 0.0095), (0.01, 0.007), (0.002, 0.003)]
        # The up direction of a bar is its thin side.
        shape.add(sweep(steps, [rounded(h, w, 0.002, 1) for w, h in sizes], Tile("red_paint", (0.0, 0.1 + 0.2 * i, 1.0, 0.25 + 0.2 * i), turned=True), across))
        shape.add(sweep(steps[-6:], [rounded(h * 1.12, w * 1.1, 0.002, 1) for w, h in sizes[-6:]], piece("steel", 0.4), across))
        for r, y in ((0.045, 0.367), (0.112, 0.412)):
            for sign in (-1, 1):
                shape.add(bolt(0.0065), out * r + Vector((0, y, 0)) + across * (0.012 * sign), aim(across * sign))
        shape.add(tube([out * 0.018 + Vector((0, 0.42, 0)), out * 0.112 + Vector((0, 0.412, 0))], 0.0055, rod, 6))
    return shape


def grinder():
    """An angle grinder. The disc lies below the gear head."""
    shape = Shape()

    def along(profile, look, sides=18, squash=1.0):
        shape.add(lathe(profile, look, sides, squash), turn=AHEAD)
    along([(0.0, -0.4), (0.03, -0.4), (0.036, -0.385), (0.034, -0.33), (0.031, -0.26), (0.034, -0.2), (0.043, -0.165)], Tile("grip", (0.05, 0.05, 0.95, 0.95), (2, 1)))
    along([(0.043, -0.165), (0.05, -0.15), (0.0505, -0.125), (0.046, -0.12)], piece("dark_plastic", 0.5))
    along([(0.046, -0.12), (0.05, -0.115), (0.053, -0.06), (0.054, 0.05), (0.05, 0.075), (0.044, 0.08)], Tile("helmet", (0.05, 0.05, 0.95, 0.95), (2, 1)))
    for i in range(14):
        angle = i * pi / 7.0
        shape.add(box((0.007, 0.036, 0.006), "rubber"), (0.0515 * sin(angle), -0.088, 0.0515 * cos(angle)), (0, angle, 0))
    name = spot("signs", 0.004, 0.754, 0.996, 0.996).crop
    for side, area in ((-1, name[2:] + name[:2]), (1, name)):
        brand = Tile("signs", area, turned=True)
        sticker = wrapped((-0.3, 0.3), (-0.065, 0.045), lambda z: 0.0538, brand, steps=6)
        shape.add(Shape().add(sticker, turn=(0, 0, pi / 2 * side)), turn=AHEAD)
    shape.add(box((0.022, 0.07, 0.012), "red_plastic", 0.004), (0, -0.21, -0.037))
    # Gear head of cast metal.
    shape.add(box((0.098, 0.13, 0.082), {None: "steel"}, 0.026), (0, 0.145, 0.0))
    for x in (-0.037, 0.037):
        for y in (0.1, 0.19):
            shape.add(bolt(0.007), (x, y, 0.039))
    shape.add(lathe([(0.018, 0.0), (0.02, 0.012), (0.0, 0.014)], piece("dark_plastic", 0.2), 12), (0, 0.145, 0.041))
    shape.add(lathe([(0.0, -0.075), (0.024, -0.075), (0.032, -0.06), (0.036, -0.036)], piece("steel", 0.5), 16), (0, 0.165, 0))
    # Side handle.
    shape.add(tube([(-0.045, 0.145, 0.0), (-0.075, 0.145, 0.0)], 0.013, piece("tin", 0.3), 8))
    shape.add(lathe([(0.013, 0.0), (0.028, 0.002), (0.028, 0.01), (0.017, 0.02), (0.0205, 0.05), (0.022, 0.1), (0.019, 0.135), (0.0, 0.142)], Tile("grip", (0.05, 0.05, 0.95, 0.95)), 14), (-0.068, 0.145, 0.0), (0, -pi / 2, 0))
    # Disc, nut and guard.
    middle = (0.0, 0.165, -0.078)
    radius = 0.152
    face = spot("cutting_disc", 0.01, 0.01, 0.99, 0.99)
    shape.add(disc(radius, 0.002, face, 36), middle).add(disc(radius, -0.002, face, 36, up=False), middle)
    shape.add(lathe([(radius, -0.002), (radius, 0.002)], Tile("cutting_disc", (0.0, 0.0, 0.1, 0.02), (6, 1)), 36), middle)
    shape.add(lathe([(0.0, -0.016), (0.02, -0.016), (0.022, -0.012), (0.022, -0.002)], piece("steel", 0.3), 6), middle)
    guard = [(0.034, 0.03), (0.16, 0.03), (0.168, 0.024), (0.169, -0.016), (0.164, -0.018)]
    inner = [(0.164, -0.018), (0.165, 0.022), (0.158, 0.027), (0.034, 0.027)]
    for profile in (guard[::-1], inner[::-1]):
        shape.add(lathe(profile, Tile("steel", (0.05, 0.05, 0.95, 0.95), (2, 1)), 24, arc=0.5), middle, (0, 0, -pi / 2))
    # Cable with a sleeve.
    line = curve([(0, -0.39, 0.0), (0, -0.47, -0.01), (0.02, -0.56, -0.08), (0.06, -0.62, -0.24)], 5)
    shape.add(lathe([(0.017, 0.0), (0.012, 0.01), (0.015, 0.012), (0.011, 0.022), (0.014, 0.024), (0.01, 0.034), (0.012, 0.036), (0.008, 0.06)], piece("rubber", 0.4), 10), (0, -0.4, 0), (pi / 2, 0, 0))
    return shape.add(tube(line, 0.0075, piece("rubber", 0.3), 7))


def nozzle():
    """The suction pipe with its hose. The mouth looks along the y axis."""
    pipe = lathe([(0.046, -0.12), (0.046, 0.25), (0.052, 0.255), (0.054, 0.262), (0.054, 0.29), (0.05, 0.297), (0.046, 0.3), (0.046, 0.36)], Tile("tin", (0.05, 0.05, 0.95, 0.95), (2, 2)), 20)
    pipe.add(lathe([(0.048, 0.34), (0.054, 0.345), (0.056, 0.38), (0.082, 0.46), (0.098, 0.52)], Tile("helmet", (0.05, 0.05, 0.95, 0.95), (2, 1)), 24))
    pipe.add(lathe([(0.097, 0.505), (0.109, 0.51), (0.113, 0.54), (0.108, 0.552), (0.1, 0.55), (0.092, 0.5), (0.05, 0.36)], Tile("rubber", (0.05, 0.05, 0.95, 0.95), (2, 1)), 24))
    pipe.add(lathe([(0.047, -0.2), (0.056, -0.195), (0.057, -0.1), (0.05, -0.085), (0.046, -0.08)], Tile("grip", (0.05, 0.05, 0.95, 0.5), (3, 1)), 20))
    shape = Shape().add(pipe, turn=AHEAD)
    for turn in (0.5, 2.6, 4.7):
        shape.add(bolt(0.006), (0.054 * sin(turn), 0.276, 0.054 * cos(turn)), aim((sin(turn), 0, cos(turn))))
    # A handle with the switch.
    shape.add(tube(curve([(0, 0.12, 0.04), (0, 0.1, 0.105), (0, -0.06, 0.11), (0, -0.1, 0.045)], 4), 0.014, Tile("dark_plastic", (0.05, 0.05, 0.6, 0.95)), 10))
    for y in (0.12, -0.1):
        shape.add(lathe([(0.051, -0.016), (0.053, -0.014), (0.053, 0.014), (0.051, 0.016)], piece("dark_plastic", 0.4), 20), (0, y, 0), AHEAD)
    shape.add(box((0.014, 0.036, 0.01), "red_plastic", 0.003), (0, 0.045, 0.121))
    line = [(0, -0.17, 0), (0, -0.3, -0.01), (-0.03, -0.46, -0.08), (-0.1, -0.6, -0.24), (-0.2, -0.66, -0.42)]
    return shape.add(hose(line, 0.05, Tile("dark_plastic", (0.05, 0.05, 0.95, 0.95), (2, 6)), 0.026, 0.09, 16))


# ---------------------------------------------------------------- wares

def nail(length):
    """It stands on its tip, with the head up."""
    outline = [(0.0, 0.0), (0.003, 0.009), (0.003, length - 0.002), (0.0088, length - 0.001), (0.0088, length + 0.0015), (0.0, length + 0.002)]
    return lathe(outline, piece("tin", 0.4), 7)


def screw(length):
    shape = lathe([(0.0054 + 0.0012 * (i % 2), i * 0.004) for i in range(int(length / 0.004))], piece("zinc", 0.4), 8)
    return shape.add(bolt(0.0105, "zinc"), (0, 0, length - 0.002))


def nut(size):
    return lathe([(size * 0.5, 0.0), (size, 0.0), (size, size * 0.8), (size * 0.5, size * 0.8), (size * 0.5, 0.0)], piece("steel", 0.3), 6)


def wrench(length):
    """An open spanner along the x axis."""
    look = piece("tin", 0.7)
    shape = sweep([(-length / 2 + 0.024, 0, 0), (0, 0, 0), (length / 2 - 0.024, 0, 0)], rounded(0.023, 0.009, 0.003, 1), look)
    for side in (-1, 1):
        middle = Vector((side * length / 2.0, 0, 0))
        jaw = [middle + Vector((side * -0.022 * cos(a), 0.022 * sin(a), 0)) for a in [-2.2 + i * 0.4 for i in range(12)]]
        shape.add(sweep(jaw, rounded(0.016, 0.012, 0.003, 1), look, caps=look))
    return shape


def magnet():
    """A horseshoe magnet with bare poles, covered with small iron things."""
    random.seed("magnet")
    outline = rounded(0.062, 0.07, 0.008, 2)
    bend = [(0.105 * cos(a), 0, 0.105 * sin(a)) for a in [pi + i * pi / 14 for i in range(15)]]
    arms = [(-0.105, 0, 0.1), (-0.105, 0, 0.05)] + bend + [(0.105, 0, 0.05), (0.105, 0, 0.1)]
    shape = sweep(arms, outline, Tile("red_paint", (0.05, 0.0, 0.95, 1.0), (2, 2)), (0, 1, 0))
    for side in (-1, 1):
        pole = [(side * 0.105, 0, z) for z in (0.098, 0.13, 0.185)]
        shape.add(sweep(pole, rounded(0.058, 0.066, 0.006, 2), piece("steel", 0.6), (0, 1, 0), caps=piece("steel", 0.4)))
        shape.add(sweep([(side * 0.105, 0, z) for z in (0.094, 0.103)], rounded(0.066, 0.074, 0.008, 2), piece("tin", 0.3), (0, 1, 0), caps=piece("tin", 0.3)))
    shape.add(wrench(0.27), (0.004, -0.012, 0.19), (0, 0, 0.24))
    # Everything points away from the poles.
    parts = [lambda: nail(random.uniform(0.05, 0.075)), lambda: screw(random.uniform(0.035, 0.06)), lambda: nut(0.013)]
    for side in (-1, 1):
        for i in range(15):
            face = random.random()
            x, y = random.uniform(-0.024, 0.024), random.uniform(-0.028, 0.028)
            if face < 0.55:
                at, way = Vector((x, y, 0.186)), Vector((x * 14, y * 14, 1.0))
            elif face < 0.8:
                at, way = Vector((x, -0.032, random.uniform(0.12, 0.18))), Vector((x * 16, -1.0, 0.7))
            else:
                at, way = Vector((side * 0.028, y, random.uniform(0.12, 0.18))), Vector((side, y * 16, 0.7))
            way = way + Vector((random.uniform(-0.3, 0.3), random.uniform(-0.3, 0.3), 0))
            part = parts[0 if i % 5 < 2 else (1 if i % 5 < 4 else 2)]()
            shape.add(part, at + Vector((side * 0.105, 0, 0)), aim(way))
    return shape


HELMET = [(0.158, 0.0), (0.165, 0.004), (0.164, 0.01), (0.151, 0.015), (0.141, 0.023), (0.1385, 0.05), (0.131, 0.085), (0.113, 0.118), (0.08, 0.144), (0.041, 0.156), (0.0, 0.159)]


def helmet():
    """A miner's helmet with a lamp, a battery and the cable between them."""
    long = 1.18
    surface = profile_at(HELMET)

    def visor(p):
        ahead = min(max((-p.y - 0.12) / 0.07, 0.0), 1.0) if p.z < 0.024 else 0.0
        return p + Vector((0, -0.034, -0.012)) * ahead * ahead
    shell = lathe(HELMET, Tile("helmet", (0.03, 0.03, 0.97, 0.97), (2, 1)), 44, long)
    inner = [(0.0, 0.151), (0.075, 0.138), (0.108, 0.112), (0.126, 0.08), (0.134, 0.045), (0.136, 0.022), (0.15, 0.009), (0.158, 0.0)]
    shell.add(lathe(inner, Tile("dark_plastic", (0.05, 0.05, 0.95, 0.95), (2, 1)), 44, long))
    shape = shell.bend(visor)
    shape.add(lathe([(0.128, 0.05), (0.126, 0.006), (0.122, 0.006), (0.122, 0.05)], piece("leather", 0.8), 32, long))

    def top(r):
        """The height of the shell at a distance from the middle."""
        for (r1, z1), (r2, z2) in zip(HELMET[4:], HELMET[5:]):
            if r2 <= r <= r1:
                return z1 + (z2 - z1) * (r1 - r) / max(r1 - r2, 1e-9)
        return HELMET[4][1]
    for x, width in ((0.0, 0.024), (-0.046, 0.015), (0.046, 0.015)):
        reach = sqrt(0.1375 ** 2 - x * x)
        ridge = [(x, -reach * cos(a) * long, top(sqrt(x * x + (reach * cos(a)) ** 2)) + 0.001) for a in [0.12 + i * (pi - 0.24) / 18 for i in range(19)]]
        shape.add(sweep(ridge, rounded(width, 0.012, 0.005, 2), Tile("helmet", (0.1, 0.4, 0.9, 0.5), turned=True)))
    # Lamp.
    front = -0.139 * long
    shape.add(box((0.062, 0.034, 0.05), "dark_plastic", 0.008), (0, front - 0.004, 0.066))
    lamp = lathe([(0.0, -0.012), (0.026, -0.01), (0.034, 0.004), (0.041, 0.03), (0.0455, 0.045), (0.0455, 0.056), (0.041, 0.058)], Tile("dark_plastic", (0.1, 0.1, 0.9, 0.9)), 22)
    lamp.add(lathe([(0.0458, 0.04), (0.0485, 0.043), (0.0485, 0.056), (0.0415, 0.0595)], piece("tin", 0.4), 22))
    lamp.add(disc(0.047, 0.054, spot("lamp", 0.0, 0.0, 1.0, 1.0), 22, bulge=0.009, rings=3))
    for i in range(12):
        lamp.add(box((0.005, 0.004, 0.022), "rubber"), (0.0405 * cos(i * pi / 6), 0.0405 * sin(i * pi / 6), 0.028), (0, 0, i * pi / 6))
    shape.add(lamp, (0, front - 0.012, 0.074), (pi / 2 - 0.1, 0, 0))
    shape.add(lathe([(0.008, 0.0), (0.008, 0.008), (0.0, 0.009)], piece("red_plastic", 0.2), 10), (0.0, front - 0.03, 0.122), (0.1, 0, 0))
    # Cable around the side to the battery.
    line = [((surface(0.05) + 0.005) * sin(a), -(surface(0.05) + 0.005) * cos(a) * long, 0.05 + 0.012 * sin(a * 2.0)) for a in [0.2 + i * 0.17 for i in range(17)]]
    shape.add(tube(line, 0.0042, piece("rubber", 0.4), 7))
    for i in (4, 8, 12):
        shape.add(box((0.012, 0.014, 0.018), "dark_plastic", 0.003), line[i], (0, 0, 0.2 + i * 0.17))
    shape.add(box((0.078, 0.036, 0.056), {None: "dark_plastic", BACK: spot("signs", 0.0, 0.252, 0.25, 0.498)}, 0.007), (0, 0.139 * long + 0.012, 0.06))
    for a, row in ((-1.35, 0), (1.35, 3)):
        width = 0.32
        shape.add(wrapped((a - width, a + width), (0.064, 0.086), surface, spot("signs", 0.004, 0.754 - row / 4.0, 0.996, 0.996 - row / 4.0), long))
    return shape


def vacuum():
    """A workshop vacuum cleaner on casters. Its pipe stands beside it."""
    shape = Shape()
    dark = "dark_plastic"
    shape.add(lathe([(0.0, 0.056), (0.13, 0.056), (0.2, 0.062), (0.207, 0.075), (0.203, 0.098), (0.18, 0.112), (0.17, 0.114)], Tile(dark, (0.05, 0.05, 0.95, 0.95), (2, 1)), 30))
    for i in range(4):
        turn = pi / 4 + i * pi / 2
        x, y = 0.185 * sin(turn), -0.185 * cos(turn)
        shape.add(lathe([(0.026, 0.0), (0.03, 0.004), (0.03, 0.022), (0.026, 0.026)], piece("rubber", 0.4), 14), (x - 0.013, y, 0.031), (0, pi / 2, 0))
        for side in (-1, 1):
            shape.add(disc(0.027, 0.0, piece("grey_plastic", 0.3), 14), (x + side * 0.013, y, 0.031), (0, side * pi / 2, 0))
            shape.add(box((0.004, 0.022, 0.044), "steel"), (x + side * 0.018, y, 0.046))
        shape.add(box((0.042, 0.03, 0.006), "steel"), (x, y, 0.066))
    drum = [(0.17, 0.11), (0.17, 0.176), (0.176, 0.182), (0.176, 0.19), (0.17, 0.196), (0.17, 0.335), (0.176, 0.341), (0.176, 0.349), (0.17, 0.355), (0.17, 0.4)]
    shape.add(lathe(drum, Tile("tin", (0.03, 0.03, 0.97, 0.97), (3, 1)), 36))
    shape.add(lathe([(0.17, 0.386), (0.184, 0.388), (0.186, 0.396), (0.186, 0.406), (0.18, 0.41)], piece("rubber", 0.6), 36))
    lid = [(0.182, 0.405), (0.189, 0.412), (0.189, 0.43), (0.178, 0.45), (0.15, 0.468), (0.128, 0.474), (0.122, 0.482), (0.12, 0.545), (0.112, 0.572), (0.085, 0.588), (0.0, 0.596)]
    shape.add(lathe(lid, Tile("red_plastic", (0.03, 0.03, 0.97, 0.97), (2, 1)), 36))
    for i in range(24):
        turn = i * pi / 12
        if min(i, 24 - i) > 2:
            shape.add(box((0.008, 0.008, 0.044), "rubber"), (0.1195 * sin(turn), -0.1195 * cos(turn), 0.513), (0, 0, turn))
    # Switch plate, handle and latches.
    shape.add(box((0.072, 0.02, 0.05), dark, 0.006), (0, -0.118, 0.514))
    shape.add(box((0.032, 0.012, 0.02), "red_plastic", 0.003), (-0.012, -0.13, 0.514), (0.25, 0, 0))
    shape.add(lathe([(0.007, 0.0), (0.006, 0.006), (0.0, 0.007)], piece("green_glass", 0.2), 9), (0.022, -0.128, 0.514), (pi / 2, 0, 0))
    shape.add(sweep(curve([(-0.105, 0, 0.56), (-0.1, 0, 0.64), (0.1, 0, 0.64), (0.105, 0, 0.56)], 5), rounded(0.03, 0.022, 0.009), Tile("grip", (0.05, 0.05, 0.4, 0.95), (1, 2)), (0, 1, 0)))
    for side in (-1, 1):
        shape.add(box((0.012, 0.045, 0.075), "steel", 0.003), (side * 0.187, 0, 0.385))
        shape.add(tube([(side * 0.196, -0.018, 0.405), (side * 0.196, 0.018, 0.405)], 0.006, piece("tin", 0.2), 7))
    label = 0.62
    shape.add(wrapped((-label, label), (0.232, 0.284), lambda z: 0.17, spot("signs", 0.004, 0.254, 0.996, 0.496), steps=12))
    # Hose from the drum to the pipe.
    turn = 1.0
    way = Vector((sin(turn), -cos(turn), 0))
    shape.add(lathe([(0.044, 0.0), (0.044, 0.012), (0.034, 0.018), (0.034, 0.05), (0.03, 0.052)], piece(dark, 0.6), 18), way * 0.166 + Vector((0, 0, 0.225)), aim(way))
    at = way * 0.2 + Vector((0, 0, 0.225))
    line = [at, at + way * 0.09, (0.33, -0.24, 0.27), (0.45, -0.2, 0.5), (0.43, -0.1, 0.78), (0.31, -0.04, 0.83), (0.285, -0.02, 0.72)]
    shape.add(hose(line, 0.0255, Tile(dark, (0.05, 0.05, 0.95, 0.95), (1, 8)), 0.017, 0.1, 12))
    x, y = 0.285, -0.015
    shape.add(tube([(x, y, 0.06), (x, y, 0.3), (x, y, 0.72)], 0.0185, Tile("tin", (0.05, 0.05, 0.6, 0.95), (1, 2)), 14))
    shape.add(lathe([(0.02, 0.0), (0.0245, 0.004), (0.0245, 0.05), (0.02, 0.056)], piece(dark, 0.4), 14), (x, y, 0.36))
    shape.add(lathe([(0.021, 0.0), (0.03, 0.006), (0.03, 0.05), (0.026, 0.056)], piece(dark, 0.4), 14), (x, y, 0.69))
    foot = box((0.27, 0.09, 0.036), dark, 0.014, 1)
    foot.add(box((0.272, 0.094, 0.01), {None: "rubber"}), (0, 0, -0.016))
    foot.add(lathe([(0.034, 0.0), (0.026, 0.03), (0.024, 0.06)], piece(dark, 0.4), 14), (0, 0, 0.012))
    return shape.add(foot, (x + 0.02, y, 0.022), (0, 0, 0.2))


def cloth(size, look, radius, bulge, seed):
    """A stuffed bag."""
    shape = box(size, {side: look for side in range(6)}, radius, 6)
    half = Vector(size) / 2.0

    def swell(p):
        a, b, c = (p[i] / half[i] for i in range(3))
        return Vector((
            p.x * (1.0 + bulge * (1.0 - b * b) * (1.0 - c * c)),
            p.y * (1.0 + 2.0 * bulge * (1.0 - a * a) * (1.0 - c * c)),
            p.z * (1.0 + 0.4 * bulge * (1.0 - a * a) * (1.0 - b * b))))
    return shape.bend(swell).dent(0.012, 9.0, seed)


def buckle():
    shape = Shape()
    for x in (-0.018, 0.018):
        shape.add(box((0.005, 0.005, 0.034), "gold", 0.0015), (x, 0, 0))
    for z in (-0.0145, 0.0145):
        shape.add(box((0.041, 0.005, 0.005), "gold", 0.0015), (0, 0, z))
    return shape.add(box((0.004, 0.004, 0.032), "gold"), (0, -0.003, 0))


def backpack(bottle):
    """A canvas rucksack with a rolled blanket and a bottle in the side pocket."""
    shape = Shape().add(cloth((0.34, 0.18, 0.43), "canvas", 0.045, 0.16, 51), (0, 0, 0.215))
    # The lid runs from the back over the top to the front.
    line = resample(curve([(0, 0.1, 0.36), (0, 0.1, 0.445), (0, -0.02, 0.468), (0, -0.115, 0.44), (0, -0.142, 0.36), (0, -0.142, 0.245)], 5), 15)

    def lid(u, v):
        a = u * 2.0 - 1.0
        point = line[round(v * 14)] if abs(v * 14 - round(v * 14)) < 1e-6 else line[int(v * 14)].lerp(line[min(int(v * 14) + 1, 14)], v * 14 - int(v * 14))
        return Vector((a * 0.186, point.y + 0.018 * a ** 4, point.z - 0.026 * a ** 4 * (1.0 - v) - 0.016 * (1.0 - a * a) * v ** 3))
    shape.add(plate(lid, 10, 14, "canvas", piece("canvas", 0.5), 0.007))
    pocket = cloth((0.22, 0.075, 0.17), "canvas", 0.025, 0.12, 52)
    shape.add(pocket, (0, -0.125, 0.125))
    shape.add(plate(lambda u, v: ((u - 0.5) * 0.236, -0.1 - 0.082 * sin(min(v * 1.6, 1.0) * pi / 2), 0.222 - 0.07 * v ** 1.6 - 0.012 * v * (1.0 - (2.0 * u - 1.0) ** 2)), 8, 6, Tile("canvas", (0.0, 0.0, 1.0, 0.5)), piece("canvas", 0.4), 0.006))
    for side in (-1, 1):
        shape.add(cloth((0.07, 0.125, 0.19), "canvas", 0.025, 0.12, 53 + side), (side * 0.195, 0.0, 0.12))
        shape.add(sweep([(side * 0.236, 0.066, 0.19), (side * 0.24, 0.0, 0.192), (side * 0.236, -0.066, 0.19)], rounded(0.006, 0.02, 0.002, 1), piece("leather", 0.4)))
    shape.add(bottle, (0.2, 0.004, 0.1), (0.05, 0.1, 0.4), (0.68, 0.68, 0.68))
    # Leather straps with brass buckles.
    for x in (-0.1, 0.1):
        path = [Vector((x, p.y - 0.006 * (i > 5), p.z + 0.007 * (i <= 7))) for i, p in enumerate(line)] + [Vector((x, -0.15, 0.215)), Vector((x, -0.152, 0.17))]
        shape.add(sweep(path, rounded(0.027, 0.006, 0.0015, 1), Tile("leather", (0.1, 0.05, 0.3, 0.95), (1, 2)), (0, 0.3, 1), caps="leather"))
        shape.add(buckle(), (x, -0.158, 0.262))
        shape.add(sweep([(x, -0.156, 0.236), (x, -0.158, 0.27)], rounded(0.032, 0.008, 0.002, 1), piece("leather", 0.3), (0, 0.3, 1)))
    # Rolled blanket.
    end = [(0.072, 0.4), (0.068, 0.408), (0.054, 0.411), (0.052, 0.419), (0.035, 0.419), (0.034, 0.413), (0.017, 0.413), (0.016, 0.42), (0.0, 0.42)]
    blanket = lathe([(0.072, 0.02), (0.073, 0.12), (0.072, 0.21), (0.073, 0.3), (0.072, 0.4)], Tile("fabric", (0.02, 0.02, 0.98, 0.98), (2, 2)), 26)
    blanket.add(lathe(end, Tile("fabric", (0.1, 0.1, 0.9, 0.5), (4, 1)), 26)).add(lathe([(r, 0.42 - z) for r, z in end[::-1]], Tile("fabric", (0.1, 0.1, 0.9, 0.5), (4, 1)), 26))
    blanket.dent(0.008, 12.0, 55)
    shape.add(blanket, (-0.21, -0.005, 0.545), (0, pi / 2, 0))
    for x in (-0.115, 0.115):
        ring = [(0.0735, -0.013), (0.0775, -0.012), (0.0775, 0.012), (0.0735, 0.013)]
        shape.add(lathe(ring, Tile("leather", (0.1, 0.1, 0.9, 0.3), (2, 1)), 26), (x, -0.005, 0.545), (0, pi / 2, 0))
        shape.add(buckle(), (x, -0.086, 0.55))
        shape.add(sweep([(x, -0.07, 0.5), (x, -0.06, 0.462), (x, -0.03, 0.455)], rounded(0.022, 0.005, 0.0015, 1), piece("leather", 0.3), (0, 0.3, 1)))
        back = curve([(x * 0.6, 0.085, 0.42), (x * 0.75, 0.15, 0.4), (x * 1.0, 0.165, 0.24), (x * 1.25, 0.1, 0.04)], 5)
        shape.add(sweep(back, rounded(0.05, 0.012, 0.004, 1), Tile("strap", (0.0, 0.0, 1.0, 1.0), (1, 3)), (0, 1, 0.2)))
    return shape


def detector():
    """A metal detector. The coil is at the negative y axis, the display looks at the one who carries it."""
    shape = Shape()
    dark = Tile("dark_plastic", (0.05, 0.05, 0.95, 0.95), (4, 1))
    way = Vector((0.0, 0.79, 0.61)).normalized()
    start = Vector((0.0, -0.5, 0.03))

    def ring(radius, thick, look, sides=36):
        around = [(radius + thick * cos(a), 0.7 * thick * sin(a)) for a in [-pi / 2 + i * pi / 4 for i in range(9)]]
        return lathe(around, look, sides, 1.18)
    shape.add(ring(0.138, 0.0135, dark), start - Vector((0, 0, 0.012)))
    shape.add(ring(0.1545, 0.004, Tile("red_plastic", (0.1, 0.1, 0.9, 0.5), (3, 1))), start - Vector((0, 0, 0.012)))
    for x in (-0.026, 0.026):
        shape.add(box((0.018, 0.31, 0.013), "dark_plastic", 0.005), start + Vector((x, 0, -0.012)))
    for y in (-0.07, 0.07):
        shape.add(box((0.25, 0.016, 0.011), "dark_plastic", 0.004), start + Vector((0, y, -0.012)))
    shape.add(box((0.05, 0.08, 0.012), "dark_plastic", 0.005), start + Vector((0, 0, -0.006)))
    for x in (-0.017, 0.017):
        shape.add(box((0.007, 0.04, 0.05), "dark_plastic", 0.003), start + Vector((x, 0, 0.018)))
    for side in (-1, 1):
        shape.add(lathe([(0.011, 0.0), (0.012, 0.008), (0.0, 0.01)], piece("red_plastic", 0.2), 8), start + Vector((side * 0.02, 0, 0.026)), (0, side * pi / 2, 0))
    base = start + Vector((0, 0, 0.026))

    def at(distance):
        return base + way * distance
    shape.add(tube([at(0.0), at(0.18), at(0.36)], 0.0105, Tile("grey_plastic", (0.05, 0.05, 0.6, 0.95)), 12))
    shape.add(tube([at(0.34), at(0.6), at(1.02)], 0.0135, Tile("tin", (0.05, 0.05, 0.6, 0.95), (1, 2)), 12))
    for distance in (0.33, 0.62):
        shape.add(lathe([(0.0135, -0.004), (0.0195, 0.0), (0.0205, 0.034), (0.0135, 0.042)], piece("dark_plastic", 0.4), 12), at(distance), aim(way))
        shape.add(box((0.012, 0.03, 0.012), "red_plastic", 0.003), at(distance + 0.018) + Vector((0, -0.012, 0.018)), (0.66, 0, 0))
    side, high = Vector((1, 0, 0)), Vector((1, 0, 0)).cross(way)
    coil = [at(0.03 + 0.62 * i / 130.0) + (side * cos(i * 0.5) + high * sin(i * 0.5)) * (0.0135 if i < 66 else 0.0165) for i in range(131)]
    shape.add(tube(coil, 0.0028, piece("rubber", 0.3), 5))
    # Handle, control box and arm rest.
    hand = at(0.76)
    grip = sweep(curve([hand, hand + Vector((0, 0.012, 0.06)), hand + Vector((0, -0.012, 0.13))], 4), rounded(0.03, 0.038, 0.012), Tile("grip", (0.05, 0.05, 0.95, 0.95)), (0, 1, 0))
    shape.add(grip)
    control = box((0.13, 0.046, 0.118), {None: "dark_plastic", BACK: spot("display", 0.02, 0.02, 0.98, 0.98)}, 0.008)
    shape.add(control, hand + Vector((0, -0.03, 0.17)), (0.62, 0, 0))
    shape.add(tube(curve([coil[-1], at(0.7) + Vector((0, -0.03, 0.05)), hand + Vector((0, -0.06, 0.14))]), 0.0032, piece("rubber", 0.3), 5))
    end = at(0.98)
    rest = Shape()
    for look, inner in ((Tile("dark_plastic", (0.05, 0.05, 0.95, 0.5), (2, 1)), False), (piece("rubber", 0.6), True)):
        def place(u, v):
            angle = -1.75 + 3.5 * ((1.0 - u) if inner else u)
            r = 0.052 if inner else 0.057
            return r * sin(angle), (v - 0.5) * 0.095, r - r * cos(angle) + (0.005 if inner else 0.0)
        rest.grid(lambda u, v: place(1.0 - u, v), 16, 1, look)
    shape.add(rest, end + high * 0.012, (0.66, 0, 0))
    shape.add(sweep([end + Vector((x, -0.004, 0.06 + 0.05 * (1 - (x / 0.056) ** 2) ** 0.5)) for x in (-0.056, -0.04, 0.0, 0.04, 0.056)], rounded(0.03, 0.004, 0.001, 1), piece("strap", 0.6), (0, 0, 1)))
    shape.add(lathe([(0.0, -0.004), (0.017, -0.002), (0.018, 0.03), (0.0135, 0.034)], piece("rubber", 0.3), 12), at(1.0), aim(way))
    return shape
