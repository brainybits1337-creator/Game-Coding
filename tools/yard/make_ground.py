"""Pours gravel, tramples earth, sows grass, and takes pictures of them from above. Also weeds seen from the side.

python3 tools/yard/make_ground.py

The pictures from above show 2 x 2 metres and can be laid next to each other without seams.
The alpha of the colours says how high something is, so that sand fills the gaps between stones first.
"""
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image

from studio import UP, Pile, bytes_of, cut_out, frames, photograph, shrink, unit

OUT = Path(__file__).resolve().parents[2] / "textures/yard"
SIDE = 2.0
PIXELS = 1024
WEED = 256


def soft_noise(random, size, waves):
    """Noise without seams. `waves` lists how many bumps fit in the picture and how strong they are."""
    y, x = np.mgrid[0:size, 0:size] / size
    result = np.zeros((size, size))
    for count, strength in waves:
        for _ in range(7):
            a, b = random.integers(-count, count + 1, 2)
            result += strength * np.sin(2 * np.pi * (a * x + b * y) + random.random() * 6.28)
    return result / sum(s for _, s in waves) / 2.6


def ball(detail):
    """An icosahedron whose faces were split `detail` times."""
    g = (1 + 5 ** 0.5) / 2
    points = [(-1, g, 0), (1, g, 0), (-1, -g, 0), (1, -g, 0), (0, -1, g), (0, 1, g), (0, -1, -g), (0, 1, -g), (g, 0, -1), (g, 0, 1), (-g, 0, -1), (-g, 0, 1)]
    faces = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
             (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    points = [np.array(p) / np.linalg.norm(p) for p in points]
    for _ in range(detail):
        middles, split = {}, []

        def between(a, b):
            key = (min(a, b), max(a, b))
            if key not in middles:
                middles[key] = len(points)
                points.append(unit(points[a] + points[b]))
            return middles[key]
        for a, b, c in faces:
            d, e, f = between(a, b), between(b, c), between(c, a)
            split += [(a, d, f), (d, b, e), (f, e, c), (d, e, f)]
        faces = split
    return np.array(points), np.array(faces)


def stone(random, detail):
    """A ball that lost some slices, so it has flat sides and edges."""
    points, faces = ball(detail)
    points = points * random.uniform(0.9, 1.1, (len(points), 1)) if detail < 2 else points
    for way in unit(random.normal(size=(9, 3))):
        over = np.maximum(points @ way - random.uniform(0.5, 0.86), 0.0)
        points = points - over[:, None] * way
    normals = np.zeros_like(points)
    flat = np.cross(points[faces[:, 1]] - points[faces[:, 0]], points[faces[:, 2]] - points[faces[:, 0]])
    for corner in range(3):
        np.add.at(normals, faces[:, corner], flat)
    return points, faces, unit(normals)


def repeated(places, reach, *others):
    """Copies whatever touches a border to the other side of the picture."""
    lists = [[places], *[[o] for o in others]]
    for dx in (-SIDE, 0, SIDE):
        for dy in (-SIDE, 0, SIDE):
            if dx or dy:
                moved = places + [dx, dy, 0]
                near = np.all(np.abs(moved[:, :2]) < SIDE / 2 + reach, 1)
                for store, values in zip(lists, (moved, *others)):
                    store.append(values[near])
    return [np.concatenate(store) for store in lists]


def floor(pile, colours, heights, steps=420):
    """The earth below everything, a sheet with bumps that also goes on without seams."""
    line = np.linspace(-SIDE / 2 - 0.1, SIDE / 2 + 0.1, steps)
    x, y = np.meshgrid(line, line)
    size = heights.shape[0]
    # Smooth values between the points of the noise.
    u, v = ((x / SIDE + 0.5) % 1.0) * size, ((y / SIDE + 0.5) % 1.0) * size
    a, b = np.floor(u).astype(int), np.floor(v).astype(int)
    s, t = u - a, v - b

    def pick(grid):
        s_, t_ = (s[..., None], t[..., None]) if grid.ndim == 3 else (s, t)
        return ((grid[b % size, a % size] * (1 - s_) + grid[b % size, (a + 1) % size] * s_) * (1 - t_)
                + (grid[(b + 1) % size, a % size] * (1 - s_) + grid[(b + 1) % size, (a + 1) % size] * s_) * t_)
    z = pick(heights)
    step = line[1] - line[0]
    normals = unit(np.stack([-np.gradient(z, step, axis=1), -np.gradient(z, step, axis=0), np.ones_like(z)], 2))
    k = np.arange((steps - 1) * steps).reshape(steps - 1, steps)[:, :-1].ravel()
    faces = np.concatenate([np.stack([k, k + 1, k + steps + 1], 1), np.stack([k, k + steps + 1, k + steps], 1)])
    pile.put(np.stack([x, y, z], 2).reshape(-1, 3), faces, pick(colours).reshape(-1, 3), normals.reshape(-1, 3))
    return lambda places: heights[((places[:, 1] / SIDE + 0.5) % 1.0 * size).astype(int) % size, ((places[:, 0] / SIDE + 0.5) % 1.0 * size).astype(int) % size]


# How often a stone has which colour.
STONES = [(22, (0.5, 0.49, 0.47)), (20, (0.42, 0.4, 0.38)), (16, (0.56, 0.52, 0.46)), (12, (0.33, 0.32, 0.32)), (10, (0.62, 0.6, 0.56)),
          (9, (0.47, 0.39, 0.31)), (5, (0.72, 0.7, 0.66)), (1.6, (0.48, 0.32, 0.25)), (0.8, (0.42, 0.26, 0.16)), (0.2, (0.33, 0.44, 0.35))]


def stones(pile, below, count, small, large, detail, sink, flat=(0.55, 0.95), kinds=9):
    random = pile.random
    chances = np.array([c for c, _ in STONES], float)
    tones = np.array([t for _, t in STONES])[random.choice(len(STONES), count, p=chances / chances.sum())]
    tones = tones * random.normal(1.0, 0.1, (count, 1)) + random.normal(0, 0.008, (count, 3))
    size = small + (large - small) * random.random(count) ** 2.4
    places = np.concatenate([random.uniform(-SIDE / 2, SIDE / 2, (count, 2)), np.zeros((count, 1))], 1)
    sizes = size[:, None] * np.stack([random.uniform(0.8, 1.25, count), random.uniform(0.7, 1.0, count), random.uniform(*flat, count)], 1)
    places[:, 2] = below(places) + size * (0.45 - sink * random.random(count))
    ways = np.concatenate([random.normal(size=(count, 2)), random.normal(0, 0.45, (count, 1))], 1)
    kind = random.integers(kinds, size=count)
    places, sizes, tones, ways, kind = repeated(places, large * 1.5, sizes, tones, ways, kind)
    for k in range(kinds):
        chosen = kind == k
        pile.spread(stone(random, detail), places[chosen], frames(ways[chosen], random.normal(0, 0.35, chosen.sum())), sizes[chosen], tones[chosen])


def gravel():
    pile = Pile(3)
    random = pile.random
    bumps = soft_noise(random, 128, [(2, 1.0), (4, 0.7), (9, 0.3)])
    fine = random.normal(size=(128, 128, 1)) * 0.05
    below = floor(pile, np.array([0.36, 0.32, 0.27]) * (1 + 0.16 * bumps[..., None] + fine), bumps * 0.012)
    stones(pile, below, 26000, 0.003, 0.009, 1, 0.8)
    stones(pile, below, 8600, 0.009, 0.021, 2, 0.75)
    stones(pile, below, 420, 0.02, 0.036, 2, 0.9)
    return photograph(pile, SIDE, SIDE, (PIXELS * 2, PIXELS * 2), 0.05, True, (20, 8))


def earth():
    pile = Pile(5)
    random = pile.random
    bumps = soft_noise(random, 256, [(3, 1.0), (7, 0.6), (17, 0.45), (40, 0.3)])
    tint = soft_noise(random, 256, [(2, 1.0), (5, 0.8), (11, 0.4)])[..., None]
    fine = random.normal(size=(256, 256, 1)) * 0.05
    tone = np.array([0.37, 0.31, 0.25]) * (1 + 0.2 * tint + fine) + 0.03 * tint * np.array([1.0, 0.4, -0.4])
    below = floor(pile, tone, bumps * 0.011, 900)
    stones(pile, below, 15000, 0.002, 0.006, 1, 1.05)
    stones(pile, below, 900, 0.006, 0.02, 2, 1.15)
    return photograph(pile, SIDE, SIDE, (PIXELS * 2, PIXELS * 2), 0.05, True, (20, 8))


def blades(pile, places, ways, long, wide, bow, tones, lift=0.8, segments=4):
    """Blades of grass that start upright and bend over towards `ways`."""
    count = len(places)
    t = np.linspace(0, 1, segments + 1)
    out = ways / np.maximum(np.linalg.norm(ways[:, :2], axis=1, keepdims=True), 1e-6)
    side = np.stack([-out[:, 1], out[:, 0], np.zeros(count)], 1)
    line = (places[:, None] + out[:, None] * (long * bow)[:, None, None] * (t ** 1.8)[None, :, None]
            + UP * (long * (1 - 0.45 * bow))[:, None, None] * (t - 0.45 * np.clip(bow, 0, 1)[:, None] * t ** 3)[..., None])
    half = side[:, None] * (wide[:, None] * (1 - t[None] ** 2.2) * 0.5 + 0.0004)[..., None]
    points = np.stack([line - half, line + half], 2)
    k = np.arange(segments)[:, None] * 2
    quad = np.concatenate([k + [0, 1, 3], k + [0, 3, 2]])
    faces = quad[None] + (np.arange(count) * (segments + 1) * 2)[:, None, None]
    shade = (0.55 + 0.45 * t)[None, :, None, None] * tones[:, None, None]
    looks = np.broadcast_to((out * (1 - lift) + UP * lift)[:, None, None], points.shape)
    pile.put(points.reshape(-1, 3), faces.reshape(-1, 3), np.broadcast_to(shade, points.shape).reshape(-1, 3), looks.reshape(-1, 3))


def greens(random, count, dry):
    """Fresh and dry tones of grass."""
    fresh = np.array([0.33, 0.43, 0.17]) * random.normal(1.0, 0.14, (count, 1)) + random.normal(0, 0.02, (count, 3))
    straw = np.array([0.6, 0.54, 0.32]) * random.normal(1.0, 0.12, (count, 1))
    return np.where(random.random((count, 1)) < dry, straw, fresh)


def lawn():
    pile = Pile(8)
    random = pile.random
    bumps = soft_noise(random, 128, [(2, 1.0), (5, 0.8), (9, 0.5)])
    floor(pile, np.array([0.24, 0.21, 0.13]) * (1 + 0.2 * bumps[..., None]), bumps * 0.01, 200)
    count = 62000
    places = np.concatenate([random.uniform(-SIDE / 2, SIDE / 2, (count, 2)), np.zeros((count, 1))], 1)
    ways = np.concatenate([random.normal(size=(count, 2)), np.zeros((count, 1))], 1)
    patch = bumps[((places[:, 1] / SIDE + 0.5) * 128).astype(int) % 128, ((places[:, 0] / SIDE + 0.5) * 128).astype(int) % 128]
    long, wide, bow = random.uniform(0.04, 0.12, count) * (1 + 0.4 * patch), random.uniform(0.002, 0.0055, count), random.uniform(0.3, 1.1, count)
    tones = greens(random, count, 0.16) * (1 + 0.15 * patch[:, None])
    blades(pile, *repeated(places, 0.14, ways, long, wide, bow, tones))
    return photograph(pile, SIDE, SIDE, (PIXELS * 2, PIXELS * 2), 0.06, True, (20, 8))


def tuft(pile, count, height, wide, dry, spread=0.05, bow=(0.1, 0.8)):
    random = pile.random
    places = np.concatenate([random.normal(0, spread, (count, 2)), np.zeros((count, 1))], 1)
    ways = np.concatenate([places[:, :2] + random.normal(0, spread * 0.7, (count, 2)), np.zeros((count, 1))], 1)
    blades(pile, places, ways, height * random.uniform(0.45, 1.0, count), np.full(count, wide) * random.uniform(0.6, 1.2, count),
           random.uniform(*bow, count), greens(random, count, dry), 0.6, 6)


def weed(number):
    """Small plants for the foot of the fence. The place is 0.6 x 0.6 metres."""
    pile = Pile(20 + number)
    random = pile.random
    if number == 0:
        tuft(pile, 260, 0.36, 0.007, 0.2, 0.06)
    elif number == 1:
        # Tall grass with seeds.
        tuft(pile, 150, 0.32, 0.006, 0.35, 0.05)
        for _ in range(26):
            root, lean = np.append(random.normal(0, 0.04, 2), 0.0), np.append(random.normal(0, 0.11, 2), 0.0)
            tall = random.uniform(0.38, 0.56)
            line = [root + lean * t ** 2 + UP * tall * t for t in np.linspace(0, 1, 7)]
            pile.limb(line, 0.0016, 0.001, (0.56, 0.52, 0.3), 3)
            seeds = 34
            at = random.uniform(0.76, 1.0, seeds)
            spots = root + lean * at[:, None] ** 2 + UP * (tall * at)[:, None] + random.normal(0, 0.004, (seeds, 3))
            pile.spread(ball(0) + (ball(0)[0],), spots, frames(random.normal(0, 0.5, (seeds, 3)) + UP, np.zeros(seeds)),
                        np.full((seeds, 3), [0.008, 0.0026, 0.0026]), np.array([0.62, 0.54, 0.33]) * random.normal(1, 0.1, (seeds, 1)))
    elif number == 2:
        # Broad leaves in a circle, like dock and plantain.
        tuft(pile, 60, 0.22, 0.005, 0.15, 0.09)
        for k in range(26):
            way = np.array([np.cos(k * 2.4), np.sin(k * 2.4), 0.0])
            long, up = random.uniform(0.16, 0.3), random.uniform(0.35, 1.3)
            t = np.linspace(0, 1, 9)
            line = way * (long * t)[:, None] + UP * (long * up * (t - 0.55 * t ** 2.2))[:, None]
            half = 0.042 * np.sin(np.pi * np.clip(t * 0.9 + 0.08, 0, 1)) ** 0.8 * (t > 0.16) + 0.003
            side = np.array([-way[1], way[0], 0.0])
            points = np.stack([line - side * half[:, None] + UP * half[:, None] * 0.35, line, line + side * half[:, None] + UP * half[:, None] * 0.35], 1)
            faces = [[i * 3 + a, i * 3 + a + 1, i * 3 + a + 4] for i in range(8) for a in (0, 1)] + [[i * 3 + a, i * 3 + a + 4, i * 3 + a + 3] for i in range(8) for a in (0, 1)]
            tone = np.array([0.3, 0.42, 0.18]) * random.normal(1.0, 0.12) + np.array([0.16, 0.02, 0.0]) * (random.random() < 0.2)
            rib = np.broadcast_to(np.array([[0.92], [1.2], [0.92]]), (9, 3, 1))
            pile.put(points.reshape(-1, 3), np.array(faces), (tone * rib).reshape(-1, 3), np.tile(unit(way * 0.4 + UP), (27, 1)))
    else:
        # Stems with small leaves and yellow flowers.
        tuft(pile, 90, 0.2, 0.005, 0.2, 0.07)
        for _ in range(13):
            root, lean = np.append(random.normal(0, 0.05, 2), 0.0), np.append(random.normal(0, 0.12, 2), 0.0)
            tall = random.uniform(0.3, 0.52)
            pile.limb([root + lean * t ** 2 + UP * tall * t for t in np.linspace(0, 1, 7)], 0.0028, 0.0016, (0.34, 0.4, 0.2), 4)
            count = 30
            at = random.uniform(0.08, 0.92, count)
            spots = root + lean * at[:, None] ** 2 + UP * (tall * at)[:, None]
            ways = np.concatenate([random.normal(size=(count, 2)), np.zeros((count, 1))], 1)
            blades(pile, spots, ways, random.uniform(0.03, 0.075, count) * (1.2 - at), np.full(count, 0.013), random.uniform(0.7, 1.1, count), greens(random, count, 0.0), 0.7)
            heads = 9
            spots = root + lean + UP * tall + random.normal(0, [0.022, 0.022, 0.012], (heads, 3))
            pile.spread(ball(1) + (ball(1)[0],), spots, frames(random.normal(size=(heads, 3)), np.zeros(heads)), np.full((heads, 3), [0.009, 0.009, 0.006]),
                        np.array([0.86, 0.68, 0.12]) * random.normal(1, 0.08, (heads, 1)))
    return photograph(pile, 0.6, 0.6, (WEED * 2, WEED * 2), 0.08)


JOBS = {"gravel": gravel, "earth": earth, "lawn": lawn, **{f"weed{n}": lambda n=n: weed(n) for n in range(4)}}


def main():
    if len(sys.argv) > 1:
        np.savez(sys.argv[2], *JOBS[sys.argv[1]]())
        return
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as folder:
        # Blender can only take one picture at a time, so every picture gets its own program.
        with ThreadPoolExecutor(4) as pool:
            list(pool.map(lambda job: subprocess.run([sys.executable, __file__, job, f"{folder}/{job}.npz"], check=True, stdout=subprocess.DEVNULL), JOBS))
        for name in ("gravel", "earth", "lawn"):
            data = np.load(f"{folder}/{name}.npz")
            colour, normal, height = (shrink(data[f"arr_{i}"]) for i in range(3))
            tall = height[..., :1]
            low, high = np.percentile(tall, (1, 99.5))
            tall = np.clip((tall - low) / (high - low), 0, 1)
            Image.fromarray(bytes_of(np.concatenate([colour[..., :3], 0.2 + 0.8 * tall], 2))).save(OUT / f"{name}.webp", quality=86, alpha_quality=70, method=6)
            Image.fromarray(bytes_of(normal)).save(OUT / f"{name}_normal.webp", quality=80, method=6)
        pairs = [cut_out(*(np.load(f"{folder}/weed{n}.npz")[f"arr_{i}"] for i in range(2))) for n in range(4)]
        Image.fromarray(bytes_of(np.concatenate([p[0] for p in pairs], 1))).save(OUT / "weeds.webp", quality=86, alpha_quality=80, method=6)
        Image.fromarray(bytes_of(np.concatenate([p[1] for p in pairs], 1))).save(OUT / "weeds_normal.webp", quality=76, method=6)


if __name__ == "__main__":
    main()
