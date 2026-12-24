"""Grows trees and takes pictures of them. The game shows these pictures far behind the fence.

pip install bpy pillow numpy
python3 tools/yard/make_trees.py

Every picture has a second one that says where its leaves look to, so the sun of the game can shine on them.
"""
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image

from studio import UP, Pile, bytes_of, cut_out, frames, leaves, photograph, unit

OUT = Path(__file__).resolve().parents[2] / "textures/yard"
# The sizes of the pictures on the sheet in pixels.
TALL, WIDE = (256, 512), (512, 512)


def needle_twig(random, needles=70):
    """A twig along the x axis, one metre long, with needles on all sides."""
    along = random.random(needles) ** 0.9
    angles = random.random(needles) * 2 * np.pi
    out = np.stack([np.full(needles, 0.85), np.cos(angles), np.sin(angles) * 0.55], 1)
    long = (0.17 - 0.09 * along)[:, None]
    root = np.stack([along, np.zeros(needles), np.zeros(needles)], 1)
    side = unit(np.cross(out, random.normal(size=(needles, 3)))) * 0.013
    points = np.stack([root - side, root + side, root + unit(out) * long], 1).reshape(-1, 3)
    return points, np.arange(needles * 3).reshape(-1, 3)


BARK = (0.33, 0.27, 0.22)


def spruce(seed, height, reach, tone, gaps=0.0, bare=0.06):
    tree = Pile(seed)
    random = tree.random
    lean = random.normal(size=2) * 0.012 * height
    tree.limb([(lean[0] * t * t, lean[1] * t * t, height * t) for t in np.linspace(0, 1, 9)], 0.016 * height, 0.002 * height, BARK)
    twig = needle_twig(random)
    level = bare * height
    places, ways, sizes, colours, normals = [], [], [], [], []
    while level < height * 0.985:
        t = level / height
        for angle in np.arange(0, 6.28, 6.28 / random.integers(6, 9)) + random.random() * 6.28:
            if random.random() < gaps:
                continue
            length = reach * ((1 - t) ** 0.85 * random.uniform(0.72, 1.12) + 0.02) * min(1.0, 0.72 + t * 3.0)
            angle += random.normal() * 0.15
            flat = np.array([np.cos(angle), np.sin(angle), 0.0])
            # Young branches point up, old ones hang down and lift their tips again.
            slope = np.interp(t, [0, 0.35, 0.75, 1.0], [-0.42, -0.2, 0.25, 0.9]) + random.normal() * 0.06
            steps = np.linspace(0, 1, 7)
            path = np.stack([lean[0] * t * t + flat[0] * length * steps, lean[1] * t * t + flat[1] * length * steps,
                             level + length * (slope * steps + 0.24 * steps ** 3)], 1)
            tree.limb(path, 0.004 * height * (1 - t) + 0.006, 0.004, np.array(BARK) * 0.8, 4)
            count = int(6 + length / reach * 26)
            for s in np.linspace(0.16, 1.0, count):
                spot = np.array([np.interp(s, steps, path[:, i]) for i in range(3)])
                way = np.interp(min(s + 0.05, 1.0), steps, path[:, 2]) - np.interp(s - 0.05, steps, path[:, 2])
                ahead = unit(np.array([flat[0] * length * 0.1, flat[1] * length * 0.1, way]))
                for side in (-1, 1):
                    across = np.array([-flat[1], flat[0], 0.0]) * side
                    long = length * (0.34 * (1 - s) + 0.1) * random.uniform(0.75, 1.2) + 0.012 * height
                    places.append(spot)
                    ways.append(ahead * 0.75 + across * (1.0 if s < 0.97 else 0.2) + UP * random.normal(-0.22, 0.12))
                    sizes.append(long)
                    young = s ** 3 * 0.24
                    colours.append(np.array(tone) * random.uniform(0.82, 1.14) + np.array([0.12, 0.16, 0.05]) * young)
                    normals.append(flat * (0.35 + 0.75 * s) + across * 0.3 + UP * 0.55)
        level += height * np.interp(t, [0, 1], [0.03, 0.017]) * random.uniform(0.8, 1.2)
    for spot in np.linspace(0.955, 1.0, 9):
        places.append(np.array([lean[0], lean[1], height * spot]))
        ways.append(UP + random.normal(size=3) * 0.12)
        sizes.append(0.035 * height)
        colours.append(np.array(tone) * 1.1)
        normals.append(UP + random.normal(size=3) * 0.5)
    places, sizes = np.array(places), np.array(sizes)
    turns = frames(np.array(ways), random.random(len(places)) * 6.28)
    tree.spread(twig, places, turns, sizes, np.array(colours), np.array(normals))
    return tree


def leaf_tree(seed, height, crown, tone, bark=BARK, low=0.2, clouds=15, cloud=0.42, tall=0.72, bush=False):
    """The crown consists of clouds of leaves with gaps between them. A limb leads to every cloud."""
    tree = Pile(seed)
    random = tree.random
    lean = random.normal(size=2) * 0.02 * height
    top = height * 0.86

    def stem(t):
        return np.array([lean[0] * t * t + 0.012 * height * np.sin(t * 5 + seed), lean[1] * t * t, top * t])
    thick = 0.0 if bush else 0.017 * height
    if not bush:
        tree.limb([stem(t) for t in np.linspace(0, 1, 12)], thick, thick * 0.12, bark, 9)
    middle, shape = np.array([lean[0] * 0.5, lean[1] * 0.5, height * (1 + low) / 2]), np.array([crown, crown, height * (1 - low) / 2])
    places, sizes, colours, normals = [], [], [], []

    def tufts(centre, size, count, tint, flat):
        """Leaves on the upper side of a cloud. The lower side and the inside are darker."""
        out = unit(random.normal(size=(count, 3)) + UP * 0.35)
        far = random.uniform(0.2, 1.0, (count, 1)) ** 0.4
        spots = centre + out * far * size * [1.0, 1.0, flat]
        shade = (0.42 + 0.58 * far ** 3) * (0.8 + 0.2 * out[:, 2:])
        places.append(spots)
        sizes.append(random.uniform(0.7, 1.2, count))
        colours.append(np.array(tone) * tint * shade * random.normal(1.0, 0.09, (count, 1)))
        return spots, out
    for i in range(clouds):
        # Spread evenly around the tree, some far out and some near the stem.
        z = 1.0 - 2.0 * (i + 0.5) / clouds
        angle = i * 2.39996 + seed + random.normal() * 0.3
        way = np.array([np.sqrt(1 - z * z) * np.cos(angle), np.sqrt(1 - z * z) * np.sin(angle), z])
        size = cloud * crown * random.uniform(0.62, 1.2)
        centre = middle + way * np.maximum(shape - size * 0.75, 0.0) * random.uniform(0.7, 1.12)
        centre[2] = np.clip(centre[2], size * 0.5, height - size * tall)
        t = np.clip((centre[2] / top - 0.2) * random.uniform(0.6, 0.95), 0.0, 0.97)
        root = stem(t) if not bush else np.append(random.normal(size=2) * 0.06 * crown, 0.0)
        bow = (root + centre) / 2 + UP * 0.04 * height * (0.4 - t) + random.normal(size=3) * 0.015 * height
        path = [(1 - u) ** 2 * root + 2 * u * (1 - u) * bow + u * u * centre for u in np.linspace(0, 1, 7)]
        wide = max(thick * (1 - t) * 0.45, 0.0035 * height)
        tree.limb(path, wide, wide * 0.4, bark, 5)
        tint = random.normal(1.0, 0.07) * np.array([1 + random.normal() * 0.05, 1.0, 1 + random.normal() * 0.05])
        parts = 9
        for k in range(parts):
            # Small clouds on the big one give it the lumps.
            z = 0.95 - 1.35 * (k + 0.5) / parts
            angle = k * 2.39996 + i
            lump = np.array([np.sqrt(1 - z * z) * np.cos(angle), np.sqrt(1 - z * z) * np.sin(angle), z])
            small = size * random.uniform(0.38, 0.6)
            spot = centre + lump * (size - small * 0.7) * [1.0, 1.0, tall] * random.uniform(0.85, 1.1)
            tree.limb([centre, (centre + spot) / 2 + UP * 0.04 * size, spot], wide * 0.35, wide * 0.12, bark, 3)
            count = int(68 * (small / (0.49 * cloud * crown)) ** 2)
            spots, out = tufts(spot, small, count, tint * (0.84 + 0.16 * z), tall)
            normals.append(out * 0.6 + lump * 0.6 + (spots - middle) / shape * 0.35 + random.normal(size=(count, 3)) * 0.14)
    places = np.concatenate(places)
    leaf = 0.11 if height > 7 else 0.07
    tree.spread(leaves(random, 30, leaf, 0.036 * crown + 0.03), places, frames(random.normal(size=places.shape), random.random(len(places)) * 6.28),
                np.concatenate(sizes), np.concatenate(colours), np.concatenate(normals))
    return tree


WHITE = (0.78, 0.77, 0.73)
TREES = [
    # Pictures of 256 x 512 pixels: height and width of the place in metres.
    [(lambda: spruce(1, 13.6, 2.7, (0.29, 0.4, 0.24)), 14.0, 7.0), (lambda: spruce(2, 13.4, 2.3, (0.31, 0.42, 0.22), 0.06), 14.0, 7.0),
     (lambda: spruce(3, 13.0, 3.0, (0.27, 0.38, 0.26), 0.03, 0.1), 14.0, 7.0), (lambda: spruce(4, 13.5, 2.0, (0.33, 0.42, 0.24), 0.12, 0.16), 14.0, 7.0),
     (lambda: spruce(5, 13.2, 2.9, (0.28, 0.4, 0.28)), 14.0, 7.0), (lambda: spruce(6, 13.6, 2.5, (0.32, 0.41, 0.22), 0.2, 0.12), 14.0, 7.0),
     (lambda: leaf_tree(7, 13.2, 2.5, (0.5, 0.58, 0.27), WHITE, 0.2, 20, 0.5, 0.95), 14.0, 7.0),
     (lambda: leaf_tree(8, 13.5, 2.3, (0.48, 0.57, 0.26), WHITE, 0.26, 17, 0.52, 1.0), 14.0, 7.0)],
    # Pictures of 512 x 512 pixels.
    [(lambda: leaf_tree(11, 11.4, 4.8, (0.42, 0.53, 0.24)), 12.0, 12.0), (lambda: leaf_tree(12, 11.2, 4.9, (0.45, 0.53, 0.23), BARK, 0.2, 18, 0.37), 12.0, 12.0),
     (lambda: leaf_tree(13, 11.5, 4.6, (0.39, 0.51, 0.25), BARK, 0.13, 14, 0.46, 0.8), 12.0, 12.0),
     (lambda: leaf_tree(14, 3.9, 2.6, (0.44, 0.54, 0.26), BARK, -0.3, 13, 0.46, 0.8, True), 6.0, 6.0)],
]


def one(number):
    row, column = number // 8, number % 8
    build, height, width = TREES[row][column]
    size = (TALL, WIDE)[row]
    return photograph(build(), height, width, (size[0] * 2, size[1] * 2), height * 0.2)


def main():
    if len(sys.argv) > 1:
        colour, normal = one(int(sys.argv[1]))
        np.savez(sys.argv[2], colour=colour, normal=normal)
        return
    # Blender can only take one picture at a time, so every tree gets its own program.
    with tempfile.TemporaryDirectory() as folder:
        numbers = [row * 8 + column for row, trees in enumerate(TREES) for column in range(len(trees))]

        def run(number):
            subprocess.run([sys.executable, __file__, str(number), f"{folder}/{number}.npz"], check=True, stdout=subprocess.DEVNULL)
        with ThreadPoolExecutor(4) as pool:
            list(pool.map(run, numbers))
        sheet, normals = np.zeros((1024, 2048, 4), np.float32), np.zeros((1024, 2048, 3), np.float32)
        for number in numbers:
            row, column = number // 8, number % 8
            size = (TALL, WIDE)[row]
            data = np.load(f"{folder}/{number}.npz")
            place = np.s_[row * 512:row * 512 + size[1], column * size[0]:(column + 1) * size[0]]
            sheet[place], normals[place] = cut_out(data["colour"], data["normal"])
    OUT.mkdir(parents=True, exist_ok=True)
    Image.fromarray(bytes_of(sheet)).save(OUT / "trees.webp", quality=84, alpha_quality=80, method=6)
    Image.fromarray(bytes_of(normals)).save(OUT / "trees_normal.webp", quality=74, method=6)
    print("trees.webp", (OUT / "trees.webp").stat().st_size // 1024, "kB, normals", (OUT / "trees_normal.webp").stat().st_size // 1024, "kB")


main()
