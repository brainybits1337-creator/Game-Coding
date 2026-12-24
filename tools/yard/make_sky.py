"""Makes the clouds of the sky: textures/yard/clouds.webp.

    python3 tools/yard/make_sky.py [width]

Every cloud is a body made of noise. For each point of the sky a ray goes through these bodies, and from
every place on its way another one towards the sun, so that clouds are bright on top and grey below.
The picture goes once around (left to right) and from the zenith (top) down to the horizon. Its rows lie
closer together near the horizon: row = 1 - sqrt(height of the direction). Takes about a minute.
"""

import sys
from multiprocessing import Pool
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parents[2]
WIDTH = int(sys.argv[1]) if len(sys.argv) > 1 else 4096
HEIGHT = WIDTH // 4
# The same sun as in scripts/surroundings.gd.
SUN = np.array((0.371, 0.813, -0.448), np.float32)
# Kilometres: radius of the earth, and where the clouds begin and end.
EARTH, BOTTOM, TOP = 6371.0, 1.25, 3.1
CELLS = 96
# The part of the weather that is overhead: no cloud in front of the sun.
OVER = (0.43, 0.59)


def soft(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def bubbles(job):
    """Round lumps that repeat without a seam: 1 in their middles, 0 far away."""
    count, seed = job
    random = np.random.default_rng(seed)
    points = random.random((count, count, count, 3), np.float32)
    line = (np.arange(CELLS, dtype=np.float32) + 0.5) * count / CELLS
    p = np.stack(np.meshgrid(line, line, line, indexing="ij"), -1)
    cell = np.floor(p).astype(np.int32)
    nearest = np.full(p.shape[:3], 9.0, np.float32)
    for x in (-1, 0, 1):
        for y in (-1, 0, 1):
            for z in (-1, 0, 1):
                c = cell + (x, y, z)
                w = c % count
                away = points[w[..., 0], w[..., 1], w[..., 2]] + c - p
                np.minimum(nearest, np.einsum("...i,...i", away, away), out=nearest)
    return 1.0 - np.clip(np.sqrt(nearest), 0.0, 1.0)


def drift(size, dims, slope, seed):
    """Smooth noise that repeats without a seam, evenly spread from 0 to 1."""
    random = np.random.default_rng(seed)
    shape = (size,) * dims
    k = np.sqrt(sum(np.square(f) for f in np.meshgrid(*[np.fft.fftfreq(size, 1.0 / size)] * dims, indexing="ij")))
    k[(0,) * dims] = 1.0
    wave = np.fft.fftn(random.standard_normal(shape)) * k ** -slope
    wave[(0,) * dims] = 0.0
    values = np.real(np.fft.ifftn(wave))
    order = np.empty(values.size, np.float32)
    order[np.argsort(values, axis=None)] = np.linspace(0.0, 1.0, values.size, dtype=np.float32)
    return order.reshape(shape)


def padded(volume):
    return np.pad(volume, [(0, 1)] * volume.ndim, mode="wrap").astype(np.float32)


def look_up(volume, *place):
    """Value at places given in tiles, between the points of the grid."""
    size = volume.shape[0] - 1
    index, parts = 0, []
    for p in place:
        q = (p - np.floor(p)) * size
        i = np.minimum(q.astype(np.int32), size - 1)
        parts.append(q - i)
        index = index * (size + 1) + i
    flat = volume.ravel()
    steps = [(size + 1) ** (len(place) - 1 - n) for n in range(len(place))]
    corners = [flat[index + sum(s for n, s in enumerate(steps) if c >> n & 1)] for c in range(1 << len(place))]
    for part in parts:
        corners = [a + (b - a) * part for a, b in zip(corners[::2], corners[1::2])]
    return corners[0]


def thick(x, y, z, fine=True):
    """How dense the cloud is at these places (y is the height above the ground)."""
    h = (y - BOTTOM) / (TOP - BOTTOM)
    cover = soft(0.44, 1.12, look_up(WEATHER, x / 22.0 + OVER[0], z / 22.0 + OVER[1]))
    # Flat below, round on top; the big ones reach higher.
    shape = soft(0.0, 0.07, h) * (1.0 - soft(0.35, 1.0, h / (0.2 + 0.95 * cover)))
    body = look_up(BODY, x / 4.3, y / 4.3, z / 4.3)
    d = body * shape - (1.0 - 0.72 * cover)
    if fine:
        lump = look_up(DETAIL, x / 1.15 + 0.3 * h, y / 1.15, z / 1.15)
        d = d - (1.0 - lump) * 0.17 * (1.0 - soft(0.1, 0.42, d))
    return np.clip(d * 3.2, 0.0, 1.0)


def row(j):
    up = max((1.0 - (j + 0.5) / HEIGHT) ** 2, 1e-5)
    turn = (np.arange(WIDTH, dtype=np.float32) + 0.5) / WIDTH * 2.0 * np.pi
    flat_ = np.sqrt(1.0 - up * up)
    # The direction for SKY_COORDS.x of the engine: 0 is behind (+z)... see shaders/sky.gdshader.
    way = np.stack((np.sin(turn) * flat_, np.full(WIDTH, up, np.float32), np.cos(turn) * flat_), 0).astype(np.float32)
    start, end = (-EARTH * up + np.sqrt((EARTH * up) ** 2 + 2.0 * EARTH * h + h * h) for h in (BOTTOM, TOP))
    end = min(end, start + 60.0)
    count = int(np.clip((end - start) / 0.05, 48, 240))
    step = (end - start) / count
    jitter = 0.2 + 0.6 * np.random.default_rng(j).random((WIDTH, 1), np.float32)
    t = start + (np.arange(count, dtype=np.float32)[None] + jitter) * step
    x, z = way[0][:, None] * t, way[2][:, None] * t
    y = np.sqrt((EARTH + up * t) ** 2 + (flat_ * t) ** 2) - EARTH
    d = np.zeros(t.shape, np.float32)
    rough = thick(x, y, z, False) > 0.0
    d[rough] = thick(x[rough], y[rough], z[rough])
    depth = d * step * 22.0
    through = np.exp(-np.cumsum(depth, 1) + depth)
    seen = (d > 0.0) & (through > 0.01)
    sx, sy, sz = x[seen], y[seen], z[seen]
    shade = np.zeros(sx.shape, np.float32)
    before = 0.0
    for far in (0.04, 0.1, 0.2, 0.36, 0.62, 1.0):
        middle = (before + far) / 2.0
        shade += thick(sx + SUN[0] * middle, sy + SUN[1] * middle, sz + SUN[2] * middle, far < 0.4) * (far - before) * 22.0
        before = far
    # Light that went straight through, and light that was scattered around many times.
    towards = (way[0] * SUN[0] + way[1] * SUN[1] + way[2] * SUN[2])[:, None].repeat(count, 1)[seen]
    glow = 0.62 + 0.38 * np.clip(towards, 0.0, 1.0) ** 3
    sun = (0.62 * np.exp(-shade) + 0.3 * np.exp(-0.28 * shade) + 0.13 * np.exp(-0.07 * shade)) * glow / 0.62
    sky = 0.3 + 0.7 * np.clip((sy - BOTTOM) / 1.1, 0.0, 1.0)
    light = np.zeros(t.shape + (3,), np.float32)
    light[seen] = sun[:, None] * np.array((1.02, 0.97, 0.88), np.float32) * 0.92 + sky[:, None] * np.array((0.27, 0.34, 0.44), np.float32)
    part = through * (1.0 - np.exp(-depth))
    alpha = part.sum(1)
    colour = (part[..., None] * light).sum(1) / np.maximum(alpha, 1e-4)[:, None]
    # Air lies in front of what is far away.
    distance = (part * t).sum(1) / np.maximum(alpha, 1e-4)
    air = np.exp(-np.maximum(distance - 5.0, 0.0) / 24.0)
    return colour, alpha, air


def prepare(parts):
    global BODY, DETAIL, WEATHER
    BODY, DETAIL, WEATHER = parts


def noises():
    with Pool(4) as pool:
        big, middle, small, tiny = pool.map(bubbles, [(4, 1), (9, 2), (18, 3), (36, 4)], 1)
    cauliflower = 0.55 * big + 0.28 * middle + 0.17 * small
    body = 0.5 * drift(CELLS, 3, 2.3, 5) + 0.5 * (cauliflower - cauliflower.min()) / np.ptp(cauliflower)
    body = (body - body.min()) / np.ptp(body)
    detail = 0.5 * middle + 0.32 * small + 0.18 * tiny
    detail = (detail - detail.min()) / np.ptp(detail)
    return padded(body), padded(detail), padded(drift(256, 2, 2.0, 11))


if __name__ == "__main__":
    parts = noises()
    with Pool(4, prepare, (parts,)) as pool:
        rows = pool.map(row, range(HEIGHT), 4)
    colour, alpha, air = (np.stack([r[i] for r in rows]) for i in range(3))
    # From light to the values of the screen, the bright parts pressed together.
    colour = 1.0 - np.exp(-1.75 * colour)
    colour = np.clip(colour, 0.0, 1.0) ** (1.0 / 2.2)
    alpha = np.clip(alpha, 0.0, 1.0) * air
    # The rays start a bit irregularly, which leaves grain at the edges. Smooth it, and drop single specks.
    layer = np.concatenate((colour * alpha[..., None], alpha[..., None]), -1)
    for axis in (0, 1):
        layer = 0.5 * layer + 0.25 * (np.roll(layer, 1, axis) + np.roll(layer, -1, axis))
    colour, alpha = layer[..., :3] / np.maximum(layer[..., 3:], 1e-4), layer[..., 3] * soft(0.02, 0.2, layer[..., 3])
    # Where there is no cloud, the colour of the next one goes on, so that no dark seams appear.
    weight = np.maximum(alpha, 0.0)[..., None]
    wide, sums = colour * weight, weight.copy()
    for shift in (1, 2, 4, 8, 16):
        wide = wide + sum(np.roll(wide, s, a) for s in (shift, -shift) for a in (0, 1)) * 0.2
        sums = sums + sum(np.roll(sums, s, a) for s in (shift, -shift) for a in (0, 1)) * 0.2
    spread = np.where(sums > 1e-5, wide / np.maximum(sums, 1e-5), 0.8)
    colour = np.where(weight > 0.02, colour, spread)
    picture = np.concatenate((colour, np.maximum(alpha, 2.0 / 255.0)[..., None]), -1)
    picture = Image.fromarray((np.clip(picture, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8), "RGBA")
    picture.save(HERE / "textures/yard/clouds.webp", quality=88, method=4, exact=True)
