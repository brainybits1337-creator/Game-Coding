"""Paints the surface of everything made of sheet metal in the yard: rust, chips, dirt and scratches.

python3 tools/yard/make_metal.py <folder with materials.png>

rust.webp         rust that can be laid next to itself without seams, patched together from a picture
rust_normal.webp  its bumps
wear.webp         red: where paint comes off first, green: dirt that runs down, blue: scratches
noise.webp        three soft noises for the ground
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[2] / "textures/yard"
SIZE = 1024


def quilt(source, good, size, block, overlap, seed=2, tries=90):
    """Covers a square with pieces of `source`. Every piece fits its neighbours, and the borders fit each other."""
    random = np.random.default_rng(seed)
    step = block - overlap
    count = size // step
    result = np.zeros((size, size, 3), np.float32)
    done = np.zeros((size, size), bool)
    spots = np.argwhere(good[:source.shape[0] - block, :source.shape[1] - block])
    used = []
    for row in range(count):
        for column in range(count):
            ys, xs = (row * step + np.arange(block)) % size, (column * step + np.arange(block)) % size
            grid = np.ix_(ys, xs)
            here, known = result[grid], done[grid]
            best, chosen, taken = 1e9, None, None
            for y, x in spots[random.integers(len(spots), size=tries)]:
                piece = source[y:y + block, x:x + block]
                error = ((piece - here)[known] ** 2).mean() if known.any() else random.random()
                # Nobody shall see the same piece twice.
                error *= 1.0 + 3.0 * sum(np.exp(-((y - a) ** 2 + (x - b) ** 2) / 900) for a, b in used)
                if error < best:
                    best, chosen, taken = error, piece, (y, x)
            used.append(taken)
            weight = np.ones((block, block), np.float32)
            # The seam follows the line where both pieces are most alike.
            difference = ((chosen - here) ** 2).sum(2)
            for side in range(4):
                strip = np.rot90(difference, side)[:overlap]
                if not np.rot90(known, side)[:overlap].all():
                    continue
                cost = strip.T.copy()
                for i in range(1, block):
                    before = np.pad(cost[i - 1], 1, constant_values=1e9)
                    cost[i] += np.minimum(np.minimum(before[:-2], before[1:-1]), before[2:])
                line = np.zeros(block, int)
                line[-1] = cost[-1].argmin()
                for i in range(block - 2, -1, -1):
                    low = max(line[i + 1] - 1, 0)
                    line[i] = low + cost[i, low:line[i + 1] + 2].argmin()
                mask = np.clip((np.arange(overlap)[:, None] - line[None]) / 6.0 + 0.5, 0, 1)
                turned = np.rot90(weight, side).copy()
                turned[:overlap] = np.minimum(turned[:overlap], mask)
                weight = np.rot90(turned, -side)
            weight = np.where(known, weight, 1.0)[..., None]
            result[grid] = here * (1 - weight) + chosen * weight
            done[grid] = True
    return result


def fractal(random, size, start, octaves, fall=0.55, stretch=(1, 1)):
    """Soft noise from 0 to 1 without seams."""
    total, strength = np.zeros((size, size), np.float32), 1.0
    for octave in range(octaves):
        rows, columns = min(start * 2 ** octave * stretch[0], size), min(start * 2 ** octave * stretch[1], size)
        small = random.random((rows, columns)).astype(np.float32)
        small = np.pad(small, 2, mode="wrap")
        picture = Image.fromarray(small)
        picture = picture.resize((round((columns + 4) * size / columns), round((rows + 4) * size / rows)), Image.BICUBIC)
        left, top = round(2 * size / columns), round(2 * size / rows)
        total += np.asarray(picture)[top:top + size, left:left + size] * strength
        strength *= fall
    # Every value becomes equally common, so a threshold says directly how much is covered.
    order = total.ravel().argsort()
    even = np.empty(size * size, np.float32)
    even[order] = np.linspace(0, 1, size * size, dtype=np.float32)
    return even.reshape(size, size)


def even(values):
    order = values.ravel().argsort()
    result = np.empty(values.size, np.float32)
    result[order] = np.linspace(0, 1, values.size, dtype=np.float32)
    return result.reshape(values.shape)


def soften(values, radius):
    border = int(radius * 4) + 2
    picture = Image.fromarray(np.pad(values.astype(np.float32), border, mode="wrap"))
    small = np.asarray(picture)
    # Pillow blurs whole numbers only, so three box filters do the work.
    width = max(int(radius * 1.2), 1)
    kernel = np.ones(2 * width + 1) / (2 * width + 1)
    for _ in range(3):
        small = np.apply_along_axis(np.convolve, 0, small, kernel, "same")
        small = np.apply_along_axis(np.convolve, 1, small, kernel, "same")
    return small[border:-border, border:-border]


def normals(height, strength):
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    result = np.stack([-dx, dy, np.ones_like(height)], 2)
    return result / np.linalg.norm(result, axis=2, keepdims=True) / 2 + 0.5


def rust(folder):
    picture = Image.open(folder / "materials.png").convert("RGB")
    scale = picture.width / 1200
    picture = np.asarray(picture.crop([round(v * scale) for v in (22, 324, 276, 576)]), np.float32) / 255
    # Only pieces that show rust all over, not the paint between it.
    reddish = np.clip((picture[..., 0] - picture[..., 2]) * 4.5, 0, 1)
    block, overlap = 160, 32
    sums = np.pad(reddish, ((1, 0), (1, 0))).cumsum(0).cumsum(1)
    share = (sums[block:, block:] - sums[:-block, block:] - sums[block:, :-block] + sums[:-block, :-block]) / block ** 2
    good = np.zeros(reddish.shape, bool)
    good[:share.shape[0], :share.shape[1]] = share > np.percentile(share, 45)
    result = quilt(picture, good, SIZE, block, overlap)
    # Large bright and dark areas would show that the picture repeats.
    broad = np.stack([soften(result[..., i], 60) for i in range(3)], 2)
    result = result * (0.15 + 0.85 * broad.mean((0, 1)) / broad)
    # Fresh rust is orange, old rust nearly black.
    random = np.random.default_rng(6)
    fresh, old = fractal(random, SIZE, 5, 7, 0.65)[..., None], fractal(random, SIZE, 4, 7, 0.65)[..., None]
    result = result * (1 + np.clip(fresh * 2.4 - 1.3, 0, 1) * np.array([0.5, 0.22, -0.2]))
    result = np.clip(result * (1 - np.clip(old * 2.4 - 1.4, 0, 1) * np.array([0.42, 0.4, 0.34])), 0, 1)
    height = result.mean(2)
    return result, normals(height - soften(height, 8), 2.6)


def wear():
    random = np.random.default_rng(4)
    # Where paint comes off: large areas with ragged edges, and small chips everywhere.
    ragged = fractal(random, SIZE, 3, 8, 0.62)
    chips = fractal(random, SIZE, 24, 5, 0.7)
    spots = np.clip((chips - 0.93) * 14, 0, 1) * np.clip(fractal(random, SIZE, 5, 3) * 2.2 - 0.7, 0, 1)
    off = even(1 - ragged - 0.62 * spots - 0.05 * fractal(random, SIZE, 128, 3, 0.8))
    # Dirt runs down from many points.
    streaks = fractal(random, SIZE, 2, 6, 0.75, (1, 14))
    dirt = np.clip(0.55 * streaks + 0.3 * fractal(random, SIZE, 4, 7, 0.65) + 0.15 * fractal(random, SIZE, 100, 3), 0, 1)
    lines = Image.new("L", (SIZE * 2, SIZE * 2), 0)
    draw = ImageDraw.Draw(lines)
    for _ in range(420):
        x, y = random.random(2) * SIZE * 2
        angle = random.normal(0.0, 0.5) + (np.pi / 2 if random.random() < 0.2 else 0)
        long, bright = random.exponential(150) + 14, int(random.uniform(40, 255))
        for dx in (-SIZE * 2, 0, SIZE * 2):
            for dy in (-SIZE * 2, 0, SIZE * 2):
                draw.line((x + dx, y + dy, x + dx + np.cos(angle) * long, y + dy + np.sin(angle) * long), fill=bright, width=int(random.integers(1, 4)))
    scratches = np.asarray(lines.resize((SIZE, SIZE), Image.LANCZOS), np.float32) / 255
    scratches *= np.clip(fractal(random, SIZE, 40, 3) * 1.8 - 0.2, 0, 1)
    return np.stack([off, even(dirt), scratches], 2)


def noise():
    random = np.random.default_rng(9)
    return np.stack([fractal(random, 256, 3, 6), fractal(random, 256, 6, 5, 0.6), fractal(random, 256, 16, 4, 0.7)], 2)


def save(name, picture, quality):
    Image.fromarray(np.uint8(np.clip(picture, 0, 1) * 255 + 0.5)).save(OUT / name, quality=quality, method=6)
    print(name, (OUT / name).stat().st_size // 1024, "kB")


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    colour, bumps = rust(Path(sys.argv[1]))
    save("rust.webp", colour, 84)
    save("rust_normal.webp", bumps, 80)
    save("wear.webp", wear(), 88)
    save("noise.webp", noise(), 92)


main()
