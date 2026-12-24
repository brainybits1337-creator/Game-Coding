"""Car wrecks. A body is a skin over cross sections, with the cabin, windows, doors and wheel wells cut out of it."""
import random
from math import cos, exp, pi, sin, tanh

import numpy as np
from mathutils import Vector, noise
from mathutils.bvhtree import BVHTree

from metalwork import GLASS, PAINT, PLASTIC, STEEL, WHITE, Look, Thing, bar, box, carve, pipe, prism, shapes, slat, solid, turned

SKIN = Look(WHITE, PAINT, 0.1)
CUT = {
    "skin": SKIN,
    "cabin": Look((0.2, 0.19, 0.18), PLASTIC, 0.0),
    "window": Look((0.07, 0.07, 0.07), PLASTIC, 0.0),
    "door": Look((0.75, 0.75, 0.75), PAINT, 0.35),
    "well": Look((0.13, 0.11, 0.1), PAINT, 0.45),
    "bay": Look((0.5, 0.5, 0.5), PAINT, 0.4),
}
BLACK = Look((0.09, 0.09, 0.095), PLASTIC)
GREY = Look((0.24, 0.24, 0.25), PLASTIC)
SEAT = Look((0.22, 0.19, 0.17), PLASTIC)
RUBBER = Look((0.1, 0.1, 0.1), PLASTIC)
CHROME = Look((0.72, 0.73, 0.74), STEEL, 0.12)
IRON = Look((0.42, 0.42, 0.43), STEEL, 0.45)
RUSTY = Look((0.36, 0.33, 0.31), STEEL, 0.8)
PANE = Look((0.1, 0.13, 0.13), GLASS)
LENS = Look((0.62, 0.66, 0.68), GLASS)
RED = Look((0.5, 0.05, 0.04), GLASS)
ORANGE = Look((0.8, 0.34, 0.05), GLASS)
PLATE = Look((0.78, 0.78, 0.74), PLASTIC)


def at(l, w, h):
    """Cars are described by how far a point is to the front, to the left and up. The front looks along -y."""
    return Vector((w, -l, h))


def line(points, soft=0.05):
    """A line through some points that takes its corners softly."""
    points = sorted(points)
    xs, ys = [p[0] for p in points], [p[1] for p in points]
    return lambda l: float(np.interp([l + soft * k / 3.0 for k in range(-3, 4)], xs, ys).mean())


class Car:
    """`top`: the line over hood and roof. `belt`: below the windows. `half`: half the width. `roof`: half the width of the upper edge.
    `base`: the lower edge."""

    def __init__(self, top, belt, half, roof, base, wheels, middle, bow=0.13):
        self.top, self.belt, self.half, self.roof, self.base = line(top), line(belt), line(half), line(roof), line(base)
        self.front, self.back = max(p[0] for p in top), min(p[0] for p in top)
        self.wheels, self.middle, self.bow = wheels, middle, bow
        self.hub, self.arch = 0.29, 0.355
        spots = set(np.linspace(self.back, self.front, 58).round(3)) | {round(p[0], 3) for p in top}
        spots |= {round(end + d, 3) for end, d in [(self.front, -0.03), (self.front, -0.07), (self.back, 0.03), (self.back, 0.07)]}
        self.stations = [s for i, s in enumerate(sorted(spots))]
        self.stations = [s for i, s in enumerate(self.stations) if i == 0 or i == len(self.stations) - 1 or s - self.stations[i - 1] > 0.012]

    def height(self, l, w):
        """The upper surface. Screens and bumpers bulge in the middle."""
        turn = tanh((l - self.middle) / 0.35)
        return self.top(l + self.bow * turn * min(abs(w) / self.roof(l), 1.0) ** 2) + 0.025 * (1.0 - min(abs(w) / self.roof(l), 1.0) ** 2)

    def ring(self, l, inset=0.0, floor=None):
        """Points around the car, seen from the front, starting at the lower middle."""
        half, belt, roof = self.half(l) - inset, self.belt(l) - inset * 0.3, self.roof(l) - inset * 0.8
        base = self.base(l) if floor is None else floor
        edge = max(self.height(l, self.roof(l)) - inset, belt + 0.012)
        rise = min(max((edge - belt) / 0.3, 0.12), 1.0)
        mid = (base + belt) / 2.0 + 0.05
        side = [(0.0, base), (half * 0.5, base), (half - 0.15, base), (half - 0.055, base + 0.012), (half - 0.02, base + 0.06), (half - 0.008, base + 0.17),
                (half, mid), (half - 0.003, mid + 0.02), (half - 0.012, (mid + belt) / 2.0), (half - 0.02, belt - 0.05), (half - 0.034, belt - 0.015), (half - 0.06, belt)]
        shoulder, eave = side[-1], (roof + 0.012, max(edge - 0.08 * rise, belt + 0.004))
        for t in (0.25, 0.5, 0.75):
            side.append((shoulder[0] + (eave[0] - shoulder[0]) * t + 0.012 * rise * sin(pi * t), shoulder[1] + (eave[1] - shoulder[1]) * t))
        side += [eave, (roof - 0.004, edge - 0.04 * rise), (roof - 0.03, edge - 0.012 * rise), (roof - 0.075, max(self.height(l, roof - 0.075) - inset, edge - 0.006 * rise))]
        side += [(roof * t, self.height(l, roof * t) - inset) for t in (0.66, 0.33, 0.0)]
        return [at(l, w, h) for w, h in side] + [at(l, -w, h) for w, h in side[-2:0:-1]]

    def shell(self, stations, name, inset=0.0, floor=None):
        rings = [self.ring(l, inset, floor) for l in stations]
        around, points = len(rings[0]), [p for l in stations for p in self.ring(l, inset, floor)]
        faces = [[i * around + k, i * around + (k + 1) % around, (i + 1) * around + (k + 1) % around, (i + 1) * around + k]
                 for i in range(len(rings) - 1) for k in range(around)]
        # Front and back get points of their own, so that they can have dents.
        columns = 8
        for first in (0, (len(rings) - 1) * around):
            rows = []
            for k in range(3, around // 2):
                right, left = first + k, first + around - k
                inner = [points[left].lerp(points[right], c / columns) for c in range(1, columns)]
                rows.append([left, *range(len(points), len(points) + columns - 1), right])
                points += inner
            for lower, upper in zip(rows, rows[1:]):
                faces += [[lower[c], lower[c + 1], upper[c + 1], upper[c]] for c in range(columns)]
            faces += [[first + around - 2, first + around - 1, first, first + 1, first + 2, *rows[0][::-1]], [first + around // 2, *rows[-1]]]
        return solid(points, faces, name)

    def pane(self, front, back, low=0.03, high=0.085):
        """The outline of a side window between two places, below the edge of the roof."""
        upper, lower = [], []
        for l in np.linspace(back, front, 12):
            top = self.height(l, self.roof(l)) - high
            if top - self.belt(l) - low > 0.045:
                upper.append((l, top))
                lower.append((l, self.belt(l) + low))
        outline = lower + upper[::-1]
        return [(p.x, p.y) for p in shapes.curve([Vector((*p, 0)) for p in outline + outline[:1]], 2)][:-1]

    def side_cut(self, outline, name, near=-1.3, far=1.3):
        return prism(outline, lambda l, h, depth: at(l, depth, h), near, far, name)

    def slab(self, front, back, margin, name, down=0.16, up=0.2, steps=10):
        """A piece of the upper skin, for screens and the hood."""
        rows = np.linspace(back, front, steps + 1)
        across = np.linspace(-1, 1, 9)
        points = []
        for shift in (-down, up):
            for l in rows:
                wide = self.roof(l) - margin
                points += [at(l, wide * a, self.height(l, wide * a) + shift) for a in across]
        n, m = len(across), len(rows)
        faces = []
        for i in range(m - 1):
            for k in range(n - 1):
                a = i * n + k
                faces += [[a, a + 1, a + n + 1, a + n], [a + m * n, a + m * n + n, a + m * n + n + 1, a + m * n + 1]]
        for i in range(m - 1):
            for a in (i * n, i * n + n - 1):
                faces.append([a, a + n, a + n + m * n, a + m * n])
        for k in range(n - 1):
            for a in (k, (m - 1) * n + k):
                faces.append([a, a + 1, a + 1 + m * n, a + m * n])
        return solid(points, faces, name)

    def well(self, l, side):
        circle = [(l + self.arch * cos(a), self.hub + 0.02 + self.arch * sin(a)) for a in np.linspace(0, 2 * pi, 26)[:-1]]
        return self.side_cut(circle, "well", side * 0.54, side * 1.3)


def wheel(flat=0.0):
    """A wheel around the x axis, with the outside at the positive end."""
    thing = Thing()
    tyre = turned([(0.185, -0.075), (0.2, -0.09), (0.25, -0.096), (0.283, -0.086), (0.296, -0.06), (0.298, 0.0), (0.296, 0.06), (0.283, 0.086), (0.25, 0.096), (0.2, 0.09), (0.185, 0.075)], 26)
    thing.add(tyre, RUBBER, turn=(0, pi / 2, 0))
    thing.add(turned([(0.19, 0.08), (0.178, 0.074), (0.165, 0.03), (0.14, 0.024), (0.1, 0.052), (0.062, 0.058), (0.055, 0.075), (0.0, 0.08)], 26), IRON, turn=(0, pi / 2, 0))
    thing.add(turned([(0.0, -0.03), (0.165, -0.03), (0.178, -0.074), (0.19, -0.08)], 20), RUSTY, turn=(0, pi / 2, 0))
    for k in range(8):
        angle = k * pi / 4
        thing.add(turned([(0.021, 0.0), (0.0, 0.0005)], 8), BLACK, (0.043, 0.122 * cos(angle), 0.122 * sin(angle)), (0, pi / 2, 0))
    if flat:
        thing.bend(lambda p: Vector((p.x * (1 + 0.25 * max(-p.z - 0.2, 0) / 0.1), p.y, max(p.z, -0.298 + flat + 0.02 * abs(p.y)))))
    return thing


def hub():
    """What remains when somebody took the wheel."""
    thing = Thing()
    thing.add(turned([(0.0, 0.06), (0.05, 0.06), (0.055, 0.02), (0.125, 0.018), (0.128, 0.0), (0.125, -0.012), (0.0, -0.012)], 20), RUSTY, turn=(0, pi / 2, 0))
    for k in range(4):
        thing.add(turned([(0.008, 0.0), (0.008, 0.03), (0.0, 0.03)], 6), IRON, (0.02, 0.07 * cos(k * pi / 2), 0.07 * sin(k * pi / 2)), (0, pi / 2, 0))
    return thing


class Build:
    """Puts one car together."""

    def __init__(self, car, seed):
        self.car, self.thing = car, Thing()
        random.seed(seed)

    def body(self, panes, screens, doors=(), hood=False, holes=()):
        """panes: front and back end of every side window. screens: places of the windscreen and the rear window.
        doors: side, front and back end and lower edge of openings without a door."""
        car = self.car
        inside = [l for l in car.stations if car.cabin[1] + 0.02 < l < car.cabin[0] - 0.02][::2]
        cutters = [car.shell([car.cabin[1], *inside, car.cabin[0]], "cabin", 0.045, 0.3)]
        cutters += [car.side_cut(car.pane(*pane), "window") for pane in panes]
        cutters += [car.slab(front, back, 0.075, "window") for front, back in screens]
        for side, front, back, low in doors:
            window = car.pane(front, back, 0.03, 0.078)
            outline = [(front, low), (front, car.belt(front) + 0.02)] + [p for p in window if p[1] > car.belt(p[0]) + 0.05] + [(back, low)]
            cutters.append(car.side_cut(outline, "door", side * 0.5, side * 1.3))
        if hood:
            front, back = hood
            cutters.append(prism([(back, 0.32), (front, 0.32), (front, 1.4), (back, 1.4)], lambda l, h, depth: at(l, depth, h), -0.52, 0.52, "bay"))
            cutters.append(car.slab(front, back, 0.05, "bay", 0.035))
        cutters += holes
        cutters += [car.well(l, side) for l in car.wheels for side in (-1, 1)]
        points, faces, origins = carve(car.shell(car.stations, "skin"), cutters)
        for name in dict.fromkeys(origins):
            self.thing.put(points, [f for f, o in zip(faces, origins) if o == name], CUT[name])
        self.tree = BVHTree.FromPolygons(points, faces)
        return self

    def seam(self, points, above=False, wide=0.0045, look=BLACK, lift=0.002):
        """The gap around a door or a lid: a dark line that lies on the skin. Points are (front, up) or (front, left)."""
        side, points = points
        path = shapes.resample([Vector((*p, 0)) for p in points], max(3, int(sum((Vector(a) - Vector(b)).length for a, b in zip(points, points[1:])) / 0.06)))
        hits = []
        for p in path:
            start, way = (at(p.x, p.y, 3.0), Vector((0, 0, -1))) if above else (at(p.x, side * 1.5, p.y), Vector((-side, 0, 0)))
            place, normal, _, distance = self.tree.ray_cast(start, way)
            if place is None or (not above and abs(place.x) < 0.45):
                hits.append(None)
                continue
            hits.append((place, normal if normal.dot(way) < 0 else -normal))
        for a, b in zip(hits, hits[1:]):
            if a is None or b is None or (a[0] - b[0]).length > 0.16:
                continue
            across = (b[0] - a[0]).cross(a[1] + b[1]).normalized() * wide
            self.thing.put([a[0] - across + a[1] * lift, a[0] + across + a[1] * lift, b[0] + across + b[1] * lift, b[0] - across + b[1] * lift], [[0, 1, 2, 3]], look)
        return self

    def door_lines(self, front, back, low=0.3):
        car = self.car
        for side in (-1, 1):
            window = [p for p in car.pane(front, back, 0.0, 0.05) if p[1] > car.belt(p[0]) + 0.03]
            window.sort(key=lambda p: -p[0])
            self.seam((side, [(back, car.belt(back)), (back, low + 0.05), (back + 0.05, low), (front - 0.05, low), (front, low + 0.05), (front, car.belt(front))]))
            if window:
                self.seam((side, [(front, car.belt(front)), *window, (back, car.belt(back))]))
            self.thing.add(box((0.022, 0.15, 0.028), 0.01), BLACK, at(back + 0.13, side * (car.half(back + 0.13) + 0.006), car.belt(back) - 0.075))
        return self

    def bumper(self, front, height, look, size=(0.05, 0.13), wrap=0.42, off=0.035):
        car = self.car
        end = car.front if front else car.back
        way = 1 if front else -1
        path = []
        for k in range(7):
            l = end - way * (wrap * (1 - k / 6.0) ** 1.6 + 0.012)
            path.append((l + way * off * (k / 6.0) ** 2, -(car.half(l) + off * (1 - (k / 6.0) ** 3))))
        path += [(end + way * (off + 0.025), -car.half(end) * 0.6), (end + way * (off + 0.035), 0.0)]
        path = path + [(l, -w) for l, w in path[-2::-1]]
        path = [at(l, w, height) for l, w in path]
        wide, high = size[0] / 2.0, size[1] / 2.0
        outline = [(-wide, -high), (wide * 0.7, -high), (wide, -high * 0.5), (wide, high * 0.5), (wide * 0.7, high), (-wide, high)]
        if front:
            outline = [(-a, b) for a, b in outline[::-1]]
        self.thing.add(shapes.sweep(path, outline, "steel", caps="steel"), look)
        return self

    def strip(self, height, look=BLACK, front=(None, None)):
        """A moulding on the doors between the wheels. `front` can say where it begins, right and left."""
        car = self.car
        for side, front in zip((-1, 1), front):
            front = car.wheels[0] - car.arch - 0.04 if front is None else front
            back = car.wheels[1] + car.arch + 0.04
            path = [at(l, side * (car.half(l) + 0.004), height) for l in np.linspace(back, front, 12)]
            self.thing.add(shapes.sweep(path, [(-0.012, -0.022), (0.012, -0.022), (0.012, 0.022), (-0.012, 0.022)], "steel", caps="steel"), look)
        return self

    def lamp(self, l, w, h, size, look, round_=False, rim=CHROME, turn=0.0):
        """Lights at the front (positive l) or back."""
        way = 1 if l > 0 else -1
        spin = (0, 0, turn * (1 if w > 0 else -1) * way)
        if round_:
            self.thing.add(turned([(size * 0.5, 0.0), (size * 0.5, 0.03), (size * 0.46, 0.035), (size * 0.44, 0.024)], 20), rim, at(l, w, h), (way * pi / 2, 0, spin[2]))
            self.thing.add(turned([(size * 0.44, 0.024), (size * 0.34, 0.036), (size * 0.18, 0.043), (0.0, 0.046)], 20), look, at(l, w, h), (way * pi / 2, 0, spin[2]))
            return self
        self.thing.add(box((size[0], 0.05, size[1]), 0.012), look, at(l, w, h), spin)
        if rim:
            self.thing.add(box((size[0] + 0.024, 0.04, size[1] + 0.024), 0.012), rim, at(l - way * 0.012, w, h), spin)
        return self

    def grille(self, l, h, size, bars, look=CHROME):
        half = size[0] / 2
        self.thing.add(slat(at(l, -half, h), at(l, half, h), (0.034, size[1]), 8), BLACK)
        for k in range(bars):
            z = h - size[1] / 2 + (k + 0.5) * size[1] / bars
            self.thing.add(slat(at(l + 0.016, -half, z), at(l + 0.016, half, z), (0.022, size[1] / bars * 0.4), 8), look)
        return self

    def plate(self, l, h):
        self.thing.add(slat(at(l, -0.25, h), at(l, 0.25, h), (0.02, 0.11), 6), PLATE)
        return self

    def seats(self, rows, bench):
        for l in rows:
            for w in (-0.37, 0.37):
                self.thing.add(box((0.5, 0.5, 0.15), 0.05, 1), SEAT, at(l, w, 0.42), (0.12, 0, 0))
                self.thing.add(box((0.48, 0.13, 0.6), 0.055, 1), SEAT, at(l - 0.27, w, 0.73), (-0.25, 0, 0))
                self.thing.add(box((0.24, 0.08, 0.15), 0.035), SEAT, at(l - 0.37, w, 1.08), (-0.2, 0, 0))
        if bench is not None:
            self.thing.add(box((1.24, 0.5, 0.16), 0.05, 1), SEAT, at(bench, 0, 0.42), (0.1, 0, 0))
            self.thing.add(box((1.24, 0.14, 0.55), 0.055, 1), SEAT, at(bench - 0.27, 0, 0.7), (-0.25, 0, 0))
        return self

    def cockpit(self, l, h):
        self.thing.add(box((1.32, 0.32, 0.17), 0.05, 1), GREY, at(l, 0, h))
        ring = [Vector((0.185 * cos(a), 0.185 * sin(a), 0)) for a in np.linspace(0, 2 * pi, 19)]
        wheel_ = Thing().add(pipe(ring, 0.013, 6), BLACK)
        wheel_.add(box((0.34, 0.03, 0.012)), BLACK).add(turned([(0.055, 0.0), (0.045, 0.02), (0.0, 0.024)], 12), BLACK)
        self.thing.join(wheel_, at(l - 0.27, 0.36, h + 0.1), (1.05, 0, 0))
        self.thing.add(pipe([at(l - 0.27, 0.36, h + 0.1), at(l, 0.36, h - 0.02)], 0.022, 6), BLACK)
        return self

    def engine(self, l, h=0.52):
        """Motor, radiator and battery, for cars without a hood."""
        thing = self.thing
        thing.add(box((0.46, 0.5, 0.3), 0.03), RUSTY, at(l, 0.02, h))
        thing.add(box((0.2, 0.44, 0.09), 0.025), IRON, at(l, -0.02, h + 0.19))
        for k in range(4):
            y = l - 0.16 + k * 0.105
            thing.add(pipe(shapes.curve([at(y, 0.02, h + 0.21), at(y, 0.17, h + 0.24), at(y, 0.26, h + 0.12), at(y, 0.27, h - 0.05)]), 0.019, 6), RUSTY)
            thing.add(pipe(shapes.curve([at(y, -0.06, h + 0.24), at(y + 0.02, -0.12, h + 0.3), at(l - 0.24, -0.2, h + 0.26), at(l - 0.3, -0.24, h + 0.12)]), 0.007, 5), BLACK)
        thing.add(turned([(0.13, 0.0), (0.14, 0.01), (0.14, 0.05), (0.12, 0.07), (0.05, 0.075), (0.0, 0.075)], 20), BLACK, at(l + 0.02, -0.02, h + 0.24))
        thing.add(box((0.62, 0.05, 0.36), 0.01), BLACK, at(l + 0.42, 0, h + 0.02))
        thing.add(box((0.66, 0.07, 0.04), 0.01), IRON, at(l + 0.42, 0, h + 0.21))
        thing.add(pipe(shapes.curve([at(l + 0.42, 0.22, h + 0.2), at(l + 0.34, 0.24, h + 0.27), at(l + 0.2, 0.12, h + 0.2)]), 0.022, 7), BLACK)
        thing.add(box((0.2, 0.26, 0.2), 0.012), BLACK, at(l - 0.16, -0.38, h + 0.06))
        for k in (-1, 1):
            thing.add(turned([(0.012, 0.0), (0.012, 0.02), (0.0, 0.02)], 8), IRON, at(l - 0.16 + k * 0.08, -0.38, h + 0.16))
        thing.add(box((0.16, 0.18, 0.16), 0.03), PLATE, at(l + 0.12, 0.4, h + 0.08))
        return self

    def below(self):
        """Axles and exhaust, for wrecks that lie on others."""
        car = self.car
        for l in car.wheels:
            self.thing.add(pipe([at(l, -0.6, car.hub), at(l, 0.6, car.hub)], 0.035, 7), RUSTY)
            for w in (-0.45, 0.45):
                self.thing.add(pipe([at(l - 0.12, w, car.hub - 0.02), at(l - 0.1, w, car.hub + 0.3)], 0.045, 8), RUSTY)
        path = shapes.curve([at(0.9, 0.2, 0.2), at(0.2, 0.12, 0.15), at(-0.9, 0.16, 0.15), at(car.back + 0.25, 0.42, 0.2), at(car.back - 0.04, 0.45, 0.22)])
        self.thing.add(pipe(path, 0.024, 7), RUSTY)
        self.thing.add(turned([(0.0, -0.26), (0.08, -0.25), (0.09, -0.2), (0.09, 0.2), (0.08, 0.25), (0.0, 0.26)], 14), RUSTY, at(car.back + 0.55, 0.38, 0.21), (pi / 2, 0, 0.25))
        return self

    def on(self, wheels):
        """wheels: for front left, front right, back left and back right "wheel", "flat", "hub" or nothing."""
        for (l, side), kind in zip([(l, side) for l in self.car.wheels for side in (1, -1)], wheels):
            if kind:
                part = hub() if kind == "hub" else wheel(0.05 if kind == "flat" else 0.0)
                self.thing.join(part, at(l, side * (self.car.half(l) - (0.17 if kind == "hub" else 0.125)), self.car.hub), (random.random() * 6 if kind == "wheel" else 0.0, 0, 0 if side > 0 else pi))
        return self

    def mirror(self, l, sides=(-1, 1)):
        for side in sides:
            w = self.car.half(l) + 0.02
            self.thing.add(box((0.17, 0.07, 0.11), 0.03, 1), BLACK, at(l, side * (w + 0.05), self.car.belt(l) + 0.09), (0, 0, side * 0.15))
        return self

    def glass(self, front, back, crack=0.0):
        """A screen that is still there."""
        car = self.car
        rows, across = np.linspace(back, front, 9), np.linspace(-1, 1, 13)
        points = [at(l, (car.roof(l) - 0.07) * a, car.height(l, (car.roof(l) - 0.07) * a) - 0.022) for l in rows for a in across]
        n = len(across)
        self.thing.put(points, [[i * n + k, i * n + k + 1, (i + 1) * n + k + 1, (i + 1) * n + k] for i in range(len(rows) - 1) for k in range(n - 1)], PANE)
        return self

    def side_glass(self, front, back, sides=(-1, 1)):
        car = self.car
        for side in sides:
            outline = car.pane(front, back, 0.02, 0.075)
            points = []
            for l, h in outline:
                share = (h - car.belt(l)) / max(car.height(l, car.roof(l)) - 0.08 - car.belt(l), 0.05)
                points.append(at(l, side * (car.half(l) - 0.06 + (car.roof(l) + 0.012 - car.half(l) + 0.06) * share - 0.018), h))
            self.thing.put(points, [list(range(len(points)))[::side]], PANE)
        return self

    def dents(self, pushes, rough=0.006):
        """pushes: where, how far around, and which way the metal went."""
        shift = Vector((random.random() * 50, random.random() * 50, random.random() * 50))

        def bend(p):
            move = noise.noise_vector(p * 1.7 + shift) * rough * 1.5 + noise.noise_vector(p * 5.0 + shift) * rough * 0.6
            for centre, reach, push in pushes:
                move += Vector(push) * exp(-((p - centre).length / reach) ** 2)
            return p + move
        self.thing.bend(bend)
        return self

    def sag(self, share, tilt=0.0):
        """Something heavy lay on the roof."""
        car, shift = self.car, random.random() * 50

        def bend(p):
            belt = car.belt(-p.y) - 0.02
            if p.z < belt:
                return p
            part = share * (1.0 + 0.35 * noise.noise(Vector((p.x * 1.5, p.y * 1.2, shift))) + tilt * p.x)
            over = p.z - belt
            return Vector((p.x * (1 + 0.1 * part * over), p.y + 0.12 * part * over, belt + over * (1 - part)))
        self.thing.bend(bend)
        return self

    def press(self, height, seed):
        """What the press leaves of a car: a flat packet full of folds."""
        car = self.car
        shift = Vector((seed * 3.1, seed * 5.7, seed * 1.9))
        tall = max(p.z for p in self.thing.points)

        def bend(p):
            belt = car.belt(-p.y)
            low = min(p.z, belt) / belt
            high = max(p.z - belt, 0.0) / (tall - belt)
            soft = noise.noise_vector(p * 1.6 + shift)
            fine = noise.noise_vector(p * 4.5 + shift)
            # The sides fold like an accordion, the roof ends up right on top of the doors.
            fold = sin(low * 7.5 + soft.x * 2.5) * 0.075 * min(low * 3, 1)
            out = 1 if p.x > 0 else -1
            edge = min(abs(p.x) / 0.75, 1.0) ** 3
            return Vector((p.x * (1.03 + 0.05 * high) + out * edge * fold + soft.x * 0.05 + fine.x * 0.03,
                           p.y * (1.0 - 0.02 * high) + soft.y * 0.07 + fine.y * 0.03 + high * 0.1,
                           0.05 + height * (low * 0.72 + high * 0.28) + soft.z * 0.07 * low + fine.z * 0.045 * (0.3 + low)))
        self.thing.bend(bend)
        return self


# ---------------------------------------------------------------- three kinds of cars

def hatch():
    car = Car(top=[(2.0, 0.6), (1.965, 0.7), (1.85, 0.765), (1.2, 0.865), (0.86, 0.915), (0.2, 1.325), (0.02, 1.38), (-0.6, 1.415), (-1.4, 1.37), (-1.6, 1.31), (-1.9, 0.9), (-1.96, 0.84), (-2.0, 0.76)],
              belt=[(2.0, 0.56), (1.9, 0.69), (0.9, 0.865), (0.0, 0.89), (-1.0, 0.91), (-1.75, 0.9), (-2.0, 0.74)],
              half=[(2.0, 0.66), (1.94, 0.74), (1.7, 0.8), (0.9, 0.835), (0.0, 0.84), (-1.2, 0.835), (-1.8, 0.8), (-1.95, 0.75), (-2.0, 0.69)],
              roof=[(2.0, 0.6), (1.7, 0.7), (0.86, 0.735), (0.2, 0.605), (-0.6, 0.6), (-1.5, 0.59), (-1.95, 0.68), (-2.0, 0.64)],
              base=[(2.0, 0.27), (1.85, 0.21), (1.0, 0.18), (-1.0, 0.18), (-1.8, 0.23), (-2.0, 0.32)], wheels=(1.24, -1.22), middle=-0.4)
    car.cabin = (0.82, -1.78)
    return car


def saloon():
    car = Car(top=[(2.25, 0.62), (2.215, 0.72), (2.05, 0.785), (1.2, 0.875), (0.78, 0.925), (0.12, 1.32), (-0.06, 1.375), (-0.6, 1.4), (-1.15, 1.365), (-1.32, 1.315), (-1.78, 0.985), (-1.92, 0.955), (-2.28, 0.925), (-2.35, 0.85)],
              belt=[(2.25, 0.58), (2.1, 0.71), (0.8, 0.88), (0.0, 0.9), (-1.0, 0.92), (-2.2, 0.89), (-2.35, 0.8)],
              half=[(2.25, 0.7), (2.17, 0.78), (1.9, 0.835), (0.9, 0.86), (-1.3, 0.86), (-2.0, 0.835), (-2.27, 0.785), (-2.35, 0.72)],
              roof=[(2.25, 0.64), (1.9, 0.73), (0.78, 0.755), (0.12, 0.615), (-1.2, 0.605), (-1.78, 0.72), (-2.1, 0.74), (-2.35, 0.66)],
              base=[(2.25, 0.27), (2.0, 0.21), (1.2, 0.18), (-1.3, 0.18), (-2.0, 0.24), (-2.35, 0.33)], wheels=(1.4, -1.33), middle=-0.55)
    car.cabin = (0.74, -1.62)
    return car


def van():
    car = Car(top=[(2.2, 0.86), (2.17, 0.98), (2.08, 1.06), (1.96, 1.1), (1.4, 1.79), (1.2, 1.9), (0.5, 1.95), (-2.0, 1.94), (-2.32, 1.9), (-2.4, 1.8)],
              belt=[(2.2, 0.82), (2.05, 1.0), (1.5, 1.05), (-2.3, 1.05), (-2.4, 1.02)],
              half=[(2.2, 0.72), (2.12, 0.8), (1.9, 0.855), (1.0, 0.88), (-2.2, 0.88), (-2.34, 0.86), (-2.4, 0.82)],
              roof=[(2.2, 0.66), (1.95, 0.79), (1.4, 0.73), (1.0, 0.735), (-2.3, 0.735), (-2.4, 0.7)],
              base=[(2.2, 0.32), (2.0, 0.25), (-2.2, 0.25), (-2.4, 0.32)], wheels=(1.34, -1.36), middle=-2.0, bow=0.16)
    car.hub, car.arch, car.cabin = 0.31, 0.37, (1.9, -2.33)
    return car


def rust_of(car, seed):
    """Rust starts low, around the wheels and at random places."""
    shift = Vector((seed * 11.3, seed * 4.1, seed * 7.7))

    def rust(p):
        low = min(max((0.44 - p.z) / 0.26, 0.0), 1.0)
        near = max(exp(-(((-p.y - l) ** 2 + (p.z - car.hub) ** 2) ** 0.5 - car.arch) ** 2 / 0.006) for l in car.wheels)
        return 0.28 * low + 0.3 * near + 0.34 * max(noise.noise(p * 0.9 + shift) * 1.6, 0.0)
    return rust


def hatch_wreck():
    """Without a hood, one door and two wheels."""
    car = hatch()
    build = Build(car, 1).body(panes=[(0.5, 0.0), (-0.09, -1.02)], screens=[(0.8, 0.25), (-1.63, -1.87)], doors=[(1, 0.66, -0.02, 0.33)], hood=(1.86, 0.98))
    build.door_lines(0.72, -0.05).seam((0, [(-1.62, 0.5), (-1.62, -0.5)]), True)
    build.engine(1.38).cockpit(0.62, 0.8).seats([0.0], -0.95).below()
    build.bumper(False, 0.42, BLACK).strip(0.5, BLACK, (None, -0.03))
    build.grille(1.995, 0.55, (0.74, 0.12), 4, GREY).lamp(2.0, 0.5, 0.55, (0.2, 0.13), LENS).lamp(1.995, -0.5, 0.55, (0.2, 0.13), BLACK)
    for side in (-1, 1):
        build.lamp(-1.965, side * 0.63, 0.66, (0.15, 0.24), RED, rim=BLACK, turn=0.15)
    build.plate(-2.0, 0.62)
    build.mirror(0.6, (-1,)).glass(-1.63, -1.87).side_glass(-0.09, -1.02, (-1,))
    build.on(["flat", "hub", None, "wheel"])
    build.dents([(at(1.95, -0.7, 0.55), 0.45, (0.14, 0.2, 0.02)), (at(-0.5, -0.85, 0.6), 0.35, (0.1, 0, 0)), (at(-0.5, 0.1, 1.41), 0.4, (0, 0, -0.07))])
    return build.thing, rust_of(car, 1)


def saloon_wreck():
    """All doors are there, but something heavy lay on it."""
    car = saloon()
    build = Build(car, 2).body(panes=[(0.45, -0.1), (-0.19, -1.02)], screens=[(0.73, 0.17), (-1.35, -1.72)])
    build.door_lines(0.66, -0.145).door_lines(-0.155, -1.08)
    build.seam((0, [(2.12, 0.62), (0.88, 0.69)]), True).seam((0, [(2.12, -0.62), (0.88, -0.69)]), True).seam((0, [(0.88, 0.69), (0.88, -0.69)]), True)
    build.seam((0, [(-1.86, 0.66), (-2.3, 0.63)]), True).seam((0, [(-1.86, -0.66), (-2.3, -0.63)]), True).seam((0, [(-1.86, 0.66), (-1.86, -0.66)]), True)
    build.cockpit(0.55, 0.82).seats([-0.06], -0.95).below()
    build.bumper(True, 0.42, CHROME, (0.05, 0.11)).bumper(False, 0.45, CHROME, (0.05, 0.11)).strip(0.52, CHROME)
    build.grille(2.25, 0.57, (0.56, 0.15), 5)
    for side in (-1, 1):
        build.lamp(2.225, side * 0.52, 0.58, 0.19, LENS if side > 0 else BLACK, True, turn=0.12)
        build.lamp(-2.32, side * 0.6, 0.68, (0.24, 0.14), RED, turn=0.12).lamp(2.19, side * 0.7, 0.56, (0.09, 0.1), ORANGE, rim=BLACK, turn=0.5)
    build.plate(2.325, 0.42).plate(-2.355, 0.7)
    build.mirror(0.52, (1,)).glass(-1.35, -1.72).side_glass(-0.19, -1.02)
    build.on(["wheel", "flat", "wheel", None])
    build.sag(0.42, 0.25).dents([(at(2.2, 0.5, 0.6), 0.5, (-0.05, 0.22, 0.03)), (at(-2.2, -0.6, 0.7), 0.4, (0.12, -0.16, 0)), (at(1.5, 0.0, 0.85), 0.45, (0, 0, -0.08))])
    return build.thing, rust_of(car, 2)


def van_wreck():
    """An old delivery van."""
    car = van()
    rear = [prism([(w0, 1.1), (w1, 1.1), (w1, 1.62), (w0, 1.62)], lambda a, b, depth: at(depth, a, b), -2.7, -2.2, "window") for w0, w1 in ((-0.62, -0.06), (0.06, 0.62))]
    build = Build(car, 3).body(panes=[(1.68, 0.92)], screens=[(1.88, 1.44)], doors=[(-1, 1.72, 0.86, 0.8)], holes=rear)
    build.door_lines(1.76, 0.82, 0.76).seam((1, [(0.7, 0.4), (0.7, 1.72), (-0.5, 1.72), (-0.5, 0.4), (0.7, 0.4)]))
    build.seam((1, [(0.7, 1.0), (-2.2, 1.0)])).seam((-1, [(0.7, 1.0), (-2.2, 1.0)]))
    for side in (-1, 1):
        for l in (-0.75, -1.25, -1.75) if side > 0 else (0.45, -0.05, -0.55, -1.05, -1.55):
            build.thing.add(bar(at(l, side * 0.868, 1.12), at(l - 0.001, side * 0.775, 1.7), (0.05, 0.02), (1, 0, 0)), SKIN)
        build.lamp(-2.37, side * 0.72, 0.72, (0.12, 0.34), RED, rim=BLACK)
        build.lamp(2.185, side * 0.52, 0.68, 0.2, LENS if side < 0 else BLACK, True, turn=0.1).lamp(2.17, side * 0.62, 0.5, (0.12, 0.07), ORANGE, rim=BLACK)
    build.cockpit(1.62, 0.98).seats([0.95], None).below()
    build.bumper(True, 0.38, GREY, (0.05, 0.16)).bumper(False, 0.4, GREY, (0.05, 0.12))
    build.grille(2.195, 0.72, (0.6, 0.1), 3, GREY)
    build.plate(2.272, 0.4).thing.add(slat(at(-2.402, 0, 0.42), at(-2.402, 0, 1.72), (0.012, 0.02), 6, (0, 1, 0)), BLACK)
    build.mirror(1.7, (1,)).glass(1.88, 1.44)
    build.on([None, "wheel", "flat", "wheel"])
    build.dents([(at(2.2, -0.6, 0.9), 0.5, (0.1, 0.18, 0)), (at(-1.2, 0.88, 0.7), 0.5, (-0.13, 0, 0)), (at(-0.8, 0.0, 1.95), 0.7, (0, 0, -0.12)), (at(-1.9, -0.88, 0.9), 0.4, (0.1, 0, 0.02))], 0.009)
    return build.thing, rust_of(car, 3)


def pressed(car, panes, screens, height, seed):
    build = Build(car, seed).body(panes, screens)
    build.strip(0.5).below()
    if seed % 2:
        build.bumper(True, 0.42, CHROME)
    build.press(height, seed)
    base = rust_of(car, seed)
    return build.thing, lambda p: 0.14 + base(Vector((p.x, p.y, p.z * 1.8))) * 0.8


CARS = {
    "hatch": hatch_wreck, "saloon": saloon_wreck, "van": van_wreck,
    "hatch_flat": lambda: pressed(hatch(), [(0.5, 0.0), (-0.09, -1.02)], [(0.8, 0.25), (-1.63, -1.87)], 0.5, 4),
    "saloon_flat": lambda: pressed(saloon(), [(0.45, -0.1), (-0.19, -1.02)], [(0.73, 0.17), (-1.35, -1.72)], 0.46, 5),
    "van_flat": lambda: pressed(van(), [(1.68, 0.92)], [(1.88, 1.44)], 0.62, 6),
}
