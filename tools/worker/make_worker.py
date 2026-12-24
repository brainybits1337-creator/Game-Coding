"""Turns the free figures of MakeHuman into the workers of the game.

python3 make_worker.py <folder "data" of MakeHuman 1.1> <folder of the game>

The game gets one body for everybody. Sex, age, build and face are changes to its points, and all clothes and
hair hang on the same points, so everything fits everybody. Results: models/worker.bin, textures/worker/*.webp
"""
import json
import multiprocessing
import sys
import zlib
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

from canvas import Sheet, grow, islands, load, paint_faces, paint_values, to_linear, to_srgb
from makehuman import BODY, Garment, Library

SOURCE, GAME = Path(sys.argv[1]), Path(sys.argv[2])
OUT = GAME / "textures/worker"
CLOTHES = SOURCE / "clothes"

library = Library(SOURCE)
BONES = library.skeleton()
NAMES = [bone[0] for bone in BONES]
WEIGHTS = library.weights(BONES)
MAN = library.macro("male")
WOMAN = library.macro("female")


# ---------------------------------------------------------------- shapes of the body

def difference(sex, **changes):
    return library.macro(sex, **changes) - (MAN if sex == "male" else WOMAN)


def ramp(low, high, value):
    share = np.clip((value - low) / (high - low), 0, 1)
    return share * share * (3 - 2 * share)


def face(sex, race="caucasian", **sliders):
    """Another face. Below the neck nothing changes."""
    change = difference(sex, race=race)
    # Without a little smile everybody looks angry.
    for unit, value in (("mouth-corner-puller", 0.6), ("mouth-elevation", 0.12), ("eyebrows-left-up", 0.35), ("eyebrows-right-up", 0.35),
                        ("eyebrows-left-inner-up", 0.3), ("eyebrows-right-inner-up", 0.3)):
        change = change + library.target(f"expression/units/{race}/{unit}") * value
    for name, value in sliders.items():
        group, _, rest = name.partition("_")
        rest = rest.replace("_", "-")
        for side in ("l-", "r-") if (f"{group}/l-{rest}") in library.names else ("",):
            change = change + library.target(f"{group}/{side}{rest}") * value
    height = (MAN if sex == "male" else WOMAN)[:, 1]
    # Some faces belong to smaller people. The head has to stay on the neck.
    neck = (height > 6.3) & (height < 7.0) & (np.abs(MAN[:, 0]) < 0.6)
    change = change - change[neck].mean(0)
    return change * ramp(5.9, 7.2, height)[:, None]


SHAPES = {"man": MAN, "woman": WOMAN}
for sex, title in (("male", "man"), ("female", "woman")):
    SHAPES[title + "_thin"] = difference(sex, weight="min")
    SHAPES[title + "_heavy"] = difference(sex, weight="max")
    SHAPES[title + "_strong"] = difference(sex, muscle="max")
    SHAPES[title + "_old"] = library.target(f"macrodetails/caucasian-{sex}-old") - library.target(f"macrodetails/caucasian-{sex}-young") \
        + library.target(f"macrodetails/universal-{sex}-old-averagemuscle-averageweight") \
        - library.target(f"macrodetails/universal-{sex}-young-averagemuscle-averageweight")
FACES = {
    "man": [
        dict(),
        dict(chin_chin_width_incr=0.7, head_head_square=0.6, nose_nose_width1_incr=0.5, nose_nose_hump_incr=0.4),
        dict(race="african", chin_chin_height_decr=0.2),
        dict(race="asian", head_head_round=0.3),
        dict(head_head_oval=0.7, nose_nose_scale_vert_incr=0.7, nose_nose_point_down=0.5, chin_chin_height_incr=0.5, cheek_cheek_volume_decr=0.8),
        dict(head_head_fat_incr=0.5, head_head_round=0.6, nose_nose_volume_incr=0.7, nose_nose_width3_incr=0.5, chin_chin_prominent_decr=0.4),
    ],
    "woman": [
        dict(),
        dict(chin_chin_width_incr=0.5, head_head_square=0.4, cheek_cheek_bones_incr=0.6, nose_nose_width1_incr=0.3),
        dict(race="african", cheek_cheek_bones_incr=0.3),
        dict(race="asian", head_head_oval=0.3),
        dict(head_head_oval=0.6, nose_nose_scale_vert_incr=0.4, nose_nose_hump_incr=0.4, cheek_cheek_volume_decr=0.7, chin_chin_height_incr=0.3),
        dict(head_head_round=0.6, head_head_fat_incr=0.4, nose_nose_point_up=0.6, nose_nose_volume_incr=0.3, cheek_cheek_volume_incr=0.5),
    ],
}
for title, faces in FACES.items():
    for number, sliders in enumerate(faces):
        SHAPES[f"{title}_face_{number}"] = face("male" if title == "man" else "female", **sliders)


# ---------------------------------------------------------------- pieces

class Piece:
    """Faces with everything that is needed to build them again on another body."""

    def __init__(self, refs, weights, offsets, scales, faces, uv, uv_faces):
        self.refs, self.weights, self.offsets, self.scales = refs, weights, offsets, scales
        self.faces, self.uv_faces = faces, uv_faces
        self.uv = np.stack([uv[:, 0], 1 - uv[:, 1]], 1)

    @classmethod
    def of(cls, garment, chosen=None):
        faces = garment.faces if chosen is None else garment.faces[chosen]
        uv_faces = garment.uv_faces if chosen is None else garment.uv_faces[chosen]
        return cls(garment.refs, garment.weights, garment.offsets, garment.scales, faces, garment.uv, uv_faces)

    def part(self, chosen):
        """Some of the faces, with the same places on the texture."""
        other = Piece(self.refs, self.weights, self.offsets, self.scales, self.faces[chosen], self.uv, self.uv_faces[chosen])
        other.uv = self.uv
        return other

    def points(self, body):
        scale = [abs(body[a]["xyz".index(axis)] - body[b]["xyz".index(axis)]) / size
                 for axis, a, b, size in self.scales] or [1, 1, 1]
        return (body[self.refs] * self.weights[:, :, None]).sum(1) + self.offsets * scale

    def normals(self, body):
        points = self.points(body)
        normals = np.zeros_like(points)
        for a, b, c in ((0, 1, 2), (0, 2, 3)):
            tri = self.faces[:, (a, b, c)]
            normal = np.cross(points[tri[:, 1]] - points[tri[:, 0]], points[tri[:, 2]] - points[tri[:, 0]])
            for corner in range(3):
                np.add.at(normals, tri[:, corner], normal)
        return normals / np.maximum(np.linalg.norm(normals, axis=1, keepdims=True), 1e-9)

    def pushed(self, body, amount):
        """The same piece, further away from the body. The amount in decimetres may differ for every vertex."""
        normals = self.normals(body)
        scale = np.array([abs(body[a]["xyz".index(axis)] - body[b]["xyz".index(axis)]) / size
                          for axis, a, b, size in self.scales] or [1, 1, 1])
        self.offsets = self.offsets + normals * np.reshape(amount, (-1, 1)) / scale
        return self


def tuck(inner, outer, gap=0.1):
    """Moves of `inner` that hide it below `outer`, because no two clothes were made for each other."""
    push = np.zeros(len(inner.refs))
    used = np.unique(inner.faces)
    for body in (MAN, WOMAN, MAN + SHAPES["man_heavy"], WOMAN + SHAPES["woman_heavy"]):
        starts, ways = inner.points(body), inner.normals(body)
        corners = outer.points(body)[np.concatenate([outer.faces[:, (0, 1, 2)], outer.faces[:, (0, 2, 3)]])]
        for part in np.array_split(used, len(used) // 200 + 1):
            reach = first_hit(starts[part] - ways[part], ways[part], corners) - 1.0
            push[part] = np.maximum(push[part], np.where(reach < gap, np.minimum(gap - reach, 0.8), 0))
    # The cloth around the edge gives way a little, too.
    edges = np.concatenate([inner.faces[:, (a, b)] for a, b in ((0, 1), (1, 2), (2, 3), (3, 0))])
    edges = np.concatenate([edges, edges[:, ::-1]])
    for _ in range(3):
        total, count = np.zeros(len(push)), np.zeros(len(push))
        np.add.at(total, edges[:, 0], push[edges[:, 1]])
        np.add.at(count, edges[:, 0], 1)
        push = np.maximum(push, 0.6 * total / np.maximum(count, 1))
    return -inner.normals(MAN) * push[:, None]


def first_hit(starts, ways, corners):
    """How far it is from every start to the nearest triangle."""
    a, e1, e2 = corners[:, 0], corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0]
    p = np.cross(ways[:, None], e2[None])
    size = (p * e1).sum(2)
    size[np.abs(size) < 1e-12] = np.inf
    s = starts[:, None] - a[None]
    u = (p * s).sum(2) / size
    q = np.cross(s, e1[None])
    v = (q * ways[:, None]).sum(2) / size
    t = (q * e2).sum(2) / size
    t[(u < -0.001) | (v < -0.001) | (u + v > 1.001) | (t < 0) | ~np.isfinite(size)] = np.inf
    return t.min(1)


def body_piece(chosen):
    """Part of the bare skin."""
    count = len(library.points)
    refs = np.repeat(np.arange(count)[:, None], 3, 1)
    weights = np.zeros((count, 3))
    weights[:, 0] = 1
    return Piece(refs, weights, np.zeros((count, 3)), [], library.faces[chosen], library.uv, library.uv_faces[chosen])


def components(garment):
    """Faces that are connected, the biggest group first."""
    return sorted(islands(garment.faces), key=len, reverse=True)


# ---------------------------------------------------------------- clothes

rng = np.random.default_rng(5)
CELL = (928, 928)
clothes = Sheet(2048, 2432, 7)
pieces = {}


def noise(size, cells, octaves=4):
    """Soft spots between 0 and 1."""
    total, weight = np.zeros((size[1], size[0]), np.float32), 0
    for octave in range(octaves):
        grid = rng.random((cells << octave, cells << octave)).astype(np.float32)
        total += np.asarray(Image.fromarray(grid).resize(size, Image.BICUBIC)) * 0.5 ** octave
        weight += 0.5 ** octave
    return np.clip(total / weight, 0, 1)


def normalized(pixels, mask, colourful=0.5):
    """Makes the average colour a medium grey, so that a tint decides the colour and the texture only the details."""
    linear = to_linear(pixels)
    ratio = linear / linear[mask].mean(0)
    grey = ratio @ np.float32([0.3, 0.59, 0.11])
    ratio = ratio * colourful + grey[..., None] * (1 - colourful)
    return to_srgb(ratio * to_linear(np.float32(0.5)))


def shade(name, size=CELL):
    """Folds and hidden corners are a little darker."""
    return 0.62 + 0.38 * np.maximum(load(CLOTHES / name / f"{name}_ao.png", size, "L"), 0.1)


def cloth(name, size=CELL):
    """Plain fabric with some grime from work."""
    grime = 1 - 0.3 * ramp(0.52, 0.8, noise(size, 9)) - 0.08 * noise(size, 64, 2)
    grey = 0.53 * shade(name, size) * grime * (1 + rng.normal(0, 0.025, (size[1], size[0])))
    return np.repeat(grey[..., None], 3, 2).astype(np.float32)


def folds(name, size=CELL):
    return load(CLOTHES / name / f"{name}_normal.png", size)


def add_cloth(title, piece, colours, tinted, normals, covers=()):
    """Puts the used parts of a texture on the common sheet. `tinted` is 1 where the player chooses the colour."""
    tinted = np.broadcast_to(np.float32(tinted), colours.shape[:2])
    cut_out(clothes, piece, np.concatenate([colours, tinted[..., None], normals], 2))
    pieces[title] = {"piece": piece, "covers": covers}


def cut_out(sheet, piece, texture):
    """Moves the used parts of a texture to a sheet and lets the piece use them there."""
    size = np.array([texture.shape[1], texture.shape[0]])
    mask = paint_faces(tuple(size), piece.uv, piece.uv_faces)
    old, piece.uv = piece.uv, piece.uv.copy()
    known = {}
    for island in islands(piece.uv_faces):
        corners = np.unique(piece.uv_faces[island])
        spots = old[corners] * size
        low = np.maximum(np.floor(spots.min(0)).astype(int) - 5, 0)
        high = np.minimum(np.ceil(spots.max(0)).astype(int) + 5, size)

        def tell(place, corners=corners, spots=spots, low=low):
            piece.uv[corners] = (spots - low + place) / (sheet.pixels.shape[1], sheet.pixels.shape[0])

        # Left and right shoes use the same picture.
        key = (*(low // 4), *(high // 4))
        if key in known:
            known[key].append(tell)
            continue
        known[key] = [tell]
        window = np.s_[low[1]:high[1], low[0]:high[0]]
        inside = mask[window]
        box = grow(texture[window], inside, 5)
        box[~np.asarray(Image.fromarray(inside).convert("L").filter(ImageFilter.MaxFilter(9))).astype(bool)] = box[inside].mean(0)
        sheet.add(box, lambda place, all=known[key]: [one(place) for one in all])


def bands(piece, size, stripes):
    """Where reflecting bands run around the body. The stripes are given in the space of the man."""
    places = paint_values(size, piece.uv, piece.uv_faces, piece.points(MAN), piece.faces)
    # The space between the pixels decides, so that slanted edges do not get steps.
    big = [np.asarray(Image.fromarray(places[..., i]).resize((size[0] * 3, size[1] * 3), Image.BILINEAR)) for i in range(3)]
    on = np.zeros(big[0].shape, bool)
    for stripe in stripes:
        on |= stripe(*big)
    return np.asarray(Image.fromarray(on).convert("L").resize(size, Image.BOX), np.float32) / 255


def with_bands(grey, on):
    silver = 0.8 + rng.normal(0, 0.02, grey.shape[:2])
    weave = 1 - 0.1 * ((np.add.outer(np.arange(grey.shape[0]), np.arange(grey.shape[1])) // 3) % 2)
    return grey * (1 - on[..., None]) + np.float32((silver * weave)[..., None]) * on[..., None]


def tartan(piece, body, size):
    """Checks like on the shirt of a lumberjack."""
    points = piece.points(body)
    a, b, c = (points[piece.faces[:, i]] for i in range(3))
    space = np.linalg.norm(np.cross(b - a, c - a), axis=1).sum()
    p, q, r = (piece.uv[piece.uv_faces[:, i]] * size for i in range(3))
    flat = np.abs((q - p)[:, 0] * (r - p)[:, 1] - (r - p)[:, 0] * (q - p)[:, 1]).sum()
    check = np.sqrt(flat / space) * 0.62
    y, x = np.mgrid[0:size[1], 0:size[0]] / check
    wide = [1 - 0.55 * ((t % 1) < 0.5) for t in (x, y)]
    thin = [np.where(np.abs((t % 1) - 0.75) < 0.035, 1.5, 1) * np.where(np.abs((t % 1) - 0.25) < 0.03, 0.6, 1) for t in (x, y)]
    return np.float32((wide[0] + wide[1]) / 2 * thin[0] * thin[1])


def top_and_trousers(name):
    garment = Garment(CLOTHES, name)
    groups = components(garment)
    heights = [garment.fit(MAN)[np.unique(garment.faces[group])][:, 1].max() for group in groups]
    top = np.concatenate([group for group, height in zip(groups, heights) if height > 2])
    trousers = np.concatenate([group for group, height in zip(groups, heights) if height <= 2])
    return garment, top, trousers


# T-shirt and jeans
suit, top, trousers = top_and_trousers("male_casualsuit06")
shirt_covers = suit.covers
add_cloth("shirt", Piece.of(suit, top), cloth("male_casualsuit06"), 1, folds("male_casualsuit06"), suit.covers)
piece = Piece.of(suit, trousers)
denim = load(CLOTHES / "male_casualsuit06/male_casualsuit06_diffuse.png", CELL)
used = paint_faces(CELL, piece.uv, piece.uv_faces)
grime = 1 - 0.25 * ramp(0.5, 0.8, noise(CELL, 8))
add_cloth("jeans", piece, normalized(denim, used, 0.2) * grime[..., None], 1, folds("male_casualsuit06"))

# Work trousers with reflecting bands around the shins
piece = Piece.of(suit, trousers)
ring = bands(piece, CELL, [lambda x, y, z: (y > -5.75) & (y < -5.25), lambda x, y, z: (y > -4.75) & (y < -4.25)])
knee = bands(piece, CELL, [lambda x, y, z: (y > -3.9) & (y < -2.1) & (z > 0.45)])
fabric = cloth("male_casualsuit06") * (1 - 0.45 * knee[..., None])
add_cloth("work_trousers", piece, with_bands(fabric, ring), 1 - ring, folds("male_casualsuit06"))

# Sweater
suit, top, _ = top_and_trousers("male_casualsuit02")
add_cloth("sweater", Piece.of(suit, top), cloth("male_casualsuit02", (720, 720)), 1, folds("male_casualsuit02", (720, 720)), suit.covers)

# Checked shirt
suit, top, _ = top_and_trousers("male_casualsuit03")
piece = Piece.of(suit, top)
add_cloth("checked", piece, np.minimum(cloth("male_casualsuit03") * 1.25 * tartan(piece, MAN, CELL)[..., None], 1), 1,
          folds("male_casualsuit03"), suit.covers)

# Jacket over a striped shirt
suit, top, _ = top_and_trousers("male_casualsuit05")
piece = Piece.of(suit, top)
colours = load(CLOTHES / "male_casualsuit05/male_casualsuit05_diffuse.png", CELL)
striped = np.zeros((CELL[1], CELL[0]), bool)
for island in islands(piece.uv_faces):
    spot = paint_faces(CELL, piece.uv, piece.uv_faces[island])
    if np.ptp(colours[spot].mean(0)) > 0.06:
        striped |= spot
used = paint_faces(CELL, piece.uv, piece.uv_faces) & ~striped
canvas = normalized(colours, used, 0.15) * (1 - 0.25 * ramp(0.5, 0.8, noise(CELL, 8)))[..., None]
add_cloth("jacket", piece, np.where(striped[..., None], colours, canvas), ~striped, folds("male_casualsuit05"), suit.covers)

# Dungarees. A little wider at the top, because they are worn over all kinds of shirts.
suit = Garment(CLOTHES, "male_worksuit01")
groups = components(suit)
piece = Piece.of(suit, np.concatenate([group for i, group in enumerate(groups) if i != 1]))
piece.pushed(MAN, 0.13 * ramp(0.6, 1.8, piece.points(MAN)[:, 1]))
colours = load(CLOTHES / "male_worksuit01/male_worksuit01_diffuse.png", CELL)
blue = ramp(1.08, 1.3, colours[..., 2] / np.maximum(colours[..., 0], 0.02)) * (colours[..., 2] > 0.3)
used = paint_faces(CELL, piece.uv, piece.uv_faces) & (blue > 0.9)
fabric = normalized(colours, used, 0.2) * (1 - 0.3 * ramp(0.5, 0.8, noise(CELL, 8)))[..., None]
add_cloth("dungarees", piece, colours * (1 - blue[..., None]) + fabric * blue[..., None], blue, folds("male_worksuit01"))

# Safety vest: a shirt without sleeves that is worn over everything else
suit, top, _ = top_and_trousers("male_casualsuit04")
groups = [top[island] for island in islands(suit.uv_faces[top])]
torso = [group for group in groups if np.abs(suit.fit(MAN)[np.unique(suit.faces[group])][:, 0].mean()) < 0.5]
piece = Piece.of(suit, np.concatenate(torso)).pushed(MAN, 0.2)
size = (720, 720)
on = bands(piece, size, [
    lambda x, y, z: (y > 1.35) & (y < 1.85), lambda x, y, z: (y > 2.7) & (y < 3.2),
    lambda x, y, z: (np.abs(x) > 0.72) & (np.abs(x) < 1.2) & (y > 3.2)])
zipper = bands(piece, size, [lambda x, y, z: (np.abs(x) < 0.05) & (z > 0.3)])
fabric = with_bands(np.minimum(cloth("male_casualsuit04", size) * 1.15, 1), on) * (1 - 0.75 * zipper[..., None])
add_cloth("vest", piece, fabric, (1 - on) * (1 - zipper), folds("male_casualsuit04", size))

# Shoes
for title, name in (("boots", "shoes02"), ("leather_shoes", "shoes01"), ("sneakers", "shoes05")):
    suit = Garment(CLOTHES, name)
    size = (470, 470)
    colours = load(CLOTHES / name / f"{name}_diffuse.png", size)
    flat = np.broadcast_to(np.float32([0.5, 0.5, 1.0]), colours.shape)
    if (CLOTHES / name / f"{name}_normal.png").exists():
        flat = load(CLOTHES / name / f"{name}_normal.png", size)
    add_cloth(title, Piece.of(suit), colours, 0, flat, suit.covers)


# ---------------------------------------------------------------- hats and gloves

TORSO, HEAD, *REST = sorted(islands(library.uv_faces[(library.faces < BODY).all(1)]), key=len, reverse=True)
HEAD_POINTS = np.unique(library.faces[HEAD])
FLAT = np.float32([0.5, 0.5, 1.0])


def relief(height, strength):
    """A normal map from a picture of heights."""
    down, right = np.gradient(height * strength)
    normal = np.stack([-right, down, np.ones_like(right)], 2)
    return np.float32(normal / np.linalg.norm(normal, axis=2, keepdims=True) * 0.5 + 0.5)


def hang(points, faces, uv, uv_faces):
    """Hangs new points on the three nearest points of the head."""
    distance = np.linalg.norm(points[:, None] - MAN[HEAD_POINTS][None], axis=2)
    near = np.argsort(distance, axis=1)[:, :3]
    weights = 1 / np.maximum(np.take_along_axis(distance, near, 1), 0.02)
    weights /= weights.sum(1, keepdims=True)
    refs = HEAD_POINTS[near]
    # MakeHuman measures its textures from the bottom, the pictures drawn here start at the top.
    return Piece(refs, weights, points - (MAN[refs] * weights[:, :, None]).sum(1), [], faces, uv * [1, -1] + [0, 1], uv_faces)


def grid(rows, columns, first=0):
    """Faces between rows of points."""
    i, j = np.mgrid[0:rows - 1, 0:columns - 1]
    corner = (first + i * columns + j).ravel()
    return np.stack([corner, corner + 1, corner + columns + 1, corner + columns], 1)


class Dome:
    """Follows the top of the head above a line from the forehead to the neck."""

    def __init__(self, front, back):
        front, back = np.array([0.0, *front]), np.array([0.0, *back])
        self.centre = (front + back) / 2
        self.ahead = (front - back) / np.linalg.norm(front - back)
        self.up = np.cross([-1.0, 0, 0], self.ahead)
        head = library.faces[HEAD]
        self.corners = MAN[np.concatenate([head[:, (0, 1, 2)], head[:, (0, 2, 3)]])]

    def way(self, angles, heights):
        """Angles start at the forehead. A height of 1 is the highest point, 0 the rim."""
        steep = np.asarray(heights) * np.pi / 2
        return np.cos(steep)[..., None] * (np.sin(angles)[..., None] * np.float64([1, 0, 0]) + np.cos(angles)[..., None] * self.ahead) \
            + np.sin(steep)[..., None] * self.up

    def reach(self, ways):
        """The distance to the outside of the head, without dents."""
        flat = ways.reshape(-1, 3)
        # Looking from the outside finds the hair line and not the inside of the skull.
        far = 3.0
        hits = np.concatenate([far - first_hit(self.centre + part * far, -part, self.corners) for part in np.array_split(flat, 8)])
        reach = hits.reshape(ways.shape[:2])
        ring = reach[:, :-1]
        for _ in range(4):
            ring = (np.roll(ring, 1, 1) + 2 * ring + np.roll(ring, -1, 1)) / 4
            inner = np.concatenate([ring[:1], ring, ring[-1:]])
            ring = (inner[:-2] + 2 * inner[1:-1] + inner[2:]) / 4
        return np.concatenate([ring, ring[:, :1]], 1)


def dashes(length, period):
    return (np.arange(length) % period) < period * 0.6


# Where hats begin: height and depth at the forehead and at the back of the head. Hair above this line disappears.
RIMS = {"cap": ((8.74, 1.5), (8.3, -0.42)), "beanie": ((8.76, 1.48), (8.02, -0.42)), "felt_hat": ((8.72, 1.5), (8.42, -0.42)),
        "helmet": ((8.7, 1.5), (8.35, -0.42))}

# A cap with a brim. Its texture is seen from above.
dome = Dome(*RIMS["cap"])
angles = np.linspace(0, 2 * np.pi, 49)
heights = np.concatenate([[0.0, 0.0], np.linspace(0.06, 1, 13)])
ways = dome.way(np.tile(angles, (len(heights), 1)), np.repeat(heights[:, None], 49, 1))
gap = 0.1 + 0.1 * np.sin(np.pi * heights[:, None] ** 0.8) * np.clip(np.cos(angles), 0, 1) ** 0.7
gap[0] = -0.05
points = (dome.centre + ways * (dome.reach(ways) + gap)[..., None]).reshape(-1, 3)
size = 400
circle = np.stack([np.sin(np.tile(angles, (len(heights), 1))), -np.cos(np.tile(angles, (len(heights), 1)))], 2)
uv = 0.5 + 0.47 * circle * (1 - heights[:, None, None])
uv[0] = 0.5 + 0.49 * circle[0]
faces = grid(len(heights), 49)
y, x = (np.mgrid[0:size, 0:size] + 0.5) / size - 0.5
turn, far = np.arctan2(x, -y), np.hypot(x, y)
weave = 1 + rng.normal(0, 0.05, (size, size)) - 0.05 * noise((size, size), 60, 2)
seam = np.min([np.abs(np.sin(turn - np.pi * k / 3)) * far + (np.cos(turn - np.pi * k / 3) < 0) for k in range(6)], 0)
stitch = (np.abs(seam - 0.012) < 0.003) & (np.sin(far * 420) > -0.3)
eyelets = np.min([np.hypot(x - 0.25 * np.sin(np.pi * (k + 0.5) / 3), y + 0.25 * np.cos(np.pi * (k + 0.5) / 3)) for k in range(6)], 0)
grey = 0.5 * weave * (1 - 0.35 * np.exp(-(seam / 0.004) ** 2)) * (1 - 0.22 * ramp(0.5, 0.8, noise((size, size), 6)))
grey = np.where(stitch, 0.72, grey)
grey = np.where(np.abs(eyelets - 0.012) < 0.005, 0.66, np.where(eyelets < 0.008, 0.12, grey))
grey = np.where(np.hypot(x, y) < 0.022, 0.42, grey)
# The badge of the scrap yard: a cog wheel.
across, along = x, y + 0.235
wheel = np.hypot(across, along)
teeth = 0.05 + 0.009 * np.sign(np.sin(np.arctan2(along, across) * 9 + 0.2))
badge = np.hypot(across / 1.15, along) < 0.088
cap = np.repeat(np.float32(grey)[..., None], 3, 2)
cap[badge] = (0.12, 0.12, 0.13)
cap[badge & (np.hypot(across / 1.15, along) > 0.081)] = (0.85, 0.66, 0.12)
cap[(wheel < teeth) & (wheel > 0.022)] = (0.93, 0.72, 0.13)
crown = hang(points, faces, uv.reshape(-1, 2), faces)
bumps = np.exp(-(seam / 0.006) ** 2) * -1.0 + np.exp(-((np.hypot(x, y) - 0.0) / 0.03) ** 2) * 2 + badge * 1.2
add_cloth("cap", crown, cap, ~badge, relief(bumps, 1.6))

across, out = np.meshgrid(np.linspace(-1, 1, 21), np.linspace(0, 1, 7))
rim_ways = dome.way(across[0] * 1.12, np.zeros(21))[None]
rim = dome.centre + rim_ways[0] * (dome.reach(np.concatenate([rim_ways, rim_ways[:, :1]], 1))[0, :21] + 0.1)[:, None]
length = 0.78 * np.sqrt(np.clip(1 - across ** 2, 0, 1)) ** 1.1
top = rim[None] + (length * out)[..., None] * np.array([0, -0.2, 1.0]) - (0.12 * across ** 2 * np.sin(out * np.pi / 2))[..., None] * np.array([0, 1.0, 0])
below = top - np.array([0, 0.035, 0])
points = np.concatenate([top.reshape(-1, 3), below.reshape(-1, 3)])
flat_uv = np.stack([0.5 + 0.46 * across, 0.04 + 0.4 * out * np.sqrt(np.clip(1.02 - across ** 2, 0, 1))], 2).reshape(-1, 2)
uv = np.concatenate([flat_uv, flat_uv + [0, 0.5]])
upper = grid(7, 21)
lower = grid(7, 21, 7 * 21)[:, ::-1]
last = np.arange(6 * 21, 7 * 21)
edge = np.stack([last[:-1], last[1:], last[1:] + 7 * 21, last[:-1] + 7 * 21], 1)
faces = np.concatenate([upper, lower, edge])
uv_faces = np.concatenate([upper, lower, np.stack([edge[:, 0], edge[:, 1], edge[:, 1], edge[:, 0]], 1)])
tall, wide = 300, 360
y, x = np.mgrid[0:tall, 0:wide]
grey = 0.5 * (1 + rng.normal(0, 0.05, (tall, wide))) * (1 - 0.15 * ramp(0.5, 0.8, noise((wide, tall), 5)))
half = (y % 150) / 150 / 0.88
arch = np.sqrt(np.clip(1.02 - ((x / wide - 0.5) / 0.46) ** 2, 1e-3, 1))
rows = half / arch
for k in range(1, 7):
    line = np.abs(rows - k / 7.0) < 0.012
    grey = np.where(line & (np.sin(x * 0.9) > -0.3), 0.68, grey)
grey[150:] *= 0.62
add_cloth("cap_brim", hang(points, faces, uv, uv_faces), np.repeat(np.float32(grey)[..., None], 3, 2), 1, np.broadcast_to(FLAT, (tall, wide, 3)))

# A knitted hat with a turned-up edge.
dome = Dome(*RIMS["beanie"])
heights = np.concatenate([[0.0, -0.05, -0.05, 0.0, 0.1, 0.19, 0.21, 0.2], np.linspace(0.24, 1, 12)])
gaps = np.concatenate([[0.05, 0.1, 0.2, 0.25, 0.25, 0.24, 0.18, 0.13], 0.13 + 0.1 * np.linspace(0, 1, 12) ** 2])
ways = dome.way(np.tile(angles, (len(heights), 1)), np.repeat(heights[:, None], 49, 1))
points = (dome.centre + ways * (dome.reach(ways) + gaps[:, None])[..., None])
points += (0.1 * np.clip(heights, 0, 1) ** 2)[:, None, None] * -dome.ahead
faces = grid(len(heights), 49)
steps = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(points[:, 12], axis=0), axis=1))])
uv = np.stack([np.tile(np.linspace(0.02, 0.98, 49), (len(heights), 1)), np.repeat((0.97 - 0.94 * steps / steps[-1])[:, None], 49, 1)], 2)
tall, wide = 300, 420
y, x = np.mgrid[0:tall, 0:wide]
loops = (x * 48 / wide) % 1
lift = np.abs(np.sin(loops * np.pi)) * (0.75 + 0.25 * np.sin(y * 1.25 + 3 * np.abs(loops - 0.5)))
grey = 0.5 * (0.45 + 0.65 * lift) * (1 + rng.normal(0, 0.05, (tall, wide))) * 1.15
piece = hang(points.reshape(-1, 3), faces, uv.reshape(-1, 2), faces)
add_cloth("beanie", piece, np.repeat(np.float32(grey)[..., None], 3, 2), 1, relief(lift, 1.4))

# A felt hat
suit = Garment(CLOTHES, "fedora01", "fedora")
felt = load(CLOTHES / "fedora01/materials/fedora_texture_grey.png", (420, 420))
used = paint_faces((420, 420), Piece.of(suit).uv, suit.uv_faces)
add_cloth("felt_hat", Piece.of(suit), normalized(felt, used, 0.1) * 0.95, 1, load(CLOTHES / "fedora01/materials/fedora_normal.png", (420, 420)))

# Gloves: the skin of the hands, a little thicker and made of cloth. The palms are covered with rubber.
column = {name: i for i, name in enumerate(NAMES)}
arms = sum(WEIGHTS[:, column[name]] for name in NAMES if name.startswith(("upperarm", "lowerarm", "hand")))
middle = MAN[library.faces].mean(1)
PALMS = np.concatenate(REST[:2])
# Sleeves end before the wrist, so a little of the forearm belongs to the hands.
wrist = np.zeros(len(middle), bool)
away = np.zeros(len(MAN))
for side in "lr":
    elbow, joint = (MAN[BONES[column[name + "_" + side]][2]].mean(0) for name in ("lowerarm", "hand"))
    along = (middle - elbow) @ (joint - elbow) / ((joint - elbow) @ (joint - elbow))
    wrist |= (along > 0.7) & (np.sign(middle[:, 0]) == np.sign(joint[0]))
    here = (MAN - elbow) @ (joint - elbow) / ((joint - elbow) @ (joint - elbow))
    away = np.where(np.sign(MAN[:, 0]) == np.sign(joint[0]), here, away)
forearm = TORSO[wrist[TORSO] & (arms[library.faces[TORSO]].mean(1) > 0.5)]
hands = np.concatenate([PALMS, forearm])
piece = body_piece(hands)
piece.pushed(MAN, 0.035 + 0.07 * (1 - ramp(0.7, 0.86, away)))
size = (1024, 1024)
skin = load(SOURCE / "skins/textures/young_lightskinned_male_diffuse.png", size)
used = paint_faces(size, piece.uv, piece.uv_faces)
light = normalized(skin, used, 0)
down = piece.normals(MAN)
turned = paint_values(size, piece.uv, piece.uv_faces, np.concatenate([down, away[:, None]], 1), piece.faces)
# Which way the palm looks follows from the thumb and the other fingers of the hand.
facing = np.zeros(size[::-1], np.float32)
for side, sign in (("l", -1), ("r", 1)):
    hand, index, pinky = (MAN[BONES[column[name + "_" + side]][2]].mean(0) for name in ("hand", "index_01", "pinky_01"))
    palm = np.cross(index - hand, pinky - hand) * sign
    palm /= np.linalg.norm(palm)
    places = paint_values(size, piece.uv, piece.uv_faces, MAN[:, :1], piece.faces)[..., 0]
    facing = np.where(np.sign(places) == np.sign(hand[0]), turned[..., :3] @ np.float32(palm), facing)
rubber = ramp(0.0, 0.18, facing) * ramp(0.92, 0.95, turned[..., 3])
knit = 0.9 + 0.1 * np.sin(np.add.outer(np.arange(size[1]), np.arange(size[0])) * 1.6)
cuff = 1 - 0.3 * (np.abs((turned[..., 3] * 22) % 1 - 0.5) < 0.2) * (turned[..., 3] < 0.92) * (turned[..., 3] > 0.5)
colours = light * 0.9 * (knit * cuff)[..., None]
colours = colours * (1 - rubber[..., None]) + np.float32([0.13, 0.13, 0.14]) * (light * 1.8) * rubber[..., None]
add_cloth("gloves", piece, np.float32(colours), 1 - rubber, np.broadcast_to(FLAT, colours.shape))

clothes.pack()
print("clothes fill %.0f %% of the sheet" % (100 * clothes.ground.mean() / clothes.pixels.shape[0]))

# Under a jacket nobody sees the bib of the dungarees.
piece = pieces["dungarees"]["piece"]
pieces["dungarees_low"] = {"piece": piece.part(piece.points(MAN)[piece.faces][:, :, 1].max(1) < 1.1), "covers": ()}
pairs = [(inner, outer) for outer in ("dungarees", "vest") for inner in ("shirt", "sweater", "checked", "jacket", "dungarees")
         if inner != outer and (inner, outer) != ("jacket", "dungarees")]
fork = multiprocessing.get_context("fork")
with fork.Pool() as pool:
    moves = pool.starmap(tuck, [(pieces[inner]["piece"], pieces[outer]["piece"]) for inner, outer in pairs], 1)
for (inner, outer), move in zip(pairs, moves):
    pieces[inner].setdefault("tucks", {})[outer] = move


# ---------------------------------------------------------------- skin

covered = {title: set(entry["covers"]) for title, entry in pieces.items()}
always = set.intersection(*(covered[title] for title in ("shirt", "sweater", "checked", "jacket"))) \
    | set.intersection(*(covered[title] for title in ("boots", "leather_shoes", "sneakers")))
bare = TORSO[[not always.issuperset(library.faces[face]) for face in TORSO]]
bare = bare[middle[bare][:, 1] > 0]
on_arm = arms[library.faces[bare]].mean(1) > 0.5
SKIN = {
    "head": HEAD,
    "neck": bare[~on_arm],
    "arms": bare[on_arm & ~wrist[bare]],
    "hands": np.concatenate([PALMS, bare[on_arm & wrist[bare]]]),
}
SKINS = {
    "man": ["young_lightskinned_male_diffuse", "middleage_lightskinned_male_diffuse", "old_lightskinned_male_diffuse",
            "young_darkskinned_male_diffuse", "middleage_darkskinned_male_diffuse", "old_darkskinned_male_diffuse"],
    "woman": ["young_lightskinned_female_diffuse", "middleage_lightskinned_female_diffuse", "old_lightskinned_female_diffuse",
              "young_darkskinned_female_diffuse", "middleage_darkskinned_female_diffuse", "old_darkskinned_female_diffuse"],
}


def save(pixels, name, quality=86):
    OUT.mkdir(parents=True, exist_ok=True)
    image = Image.fromarray((np.clip(pixels, 0, 1) * 255 + 0.5).astype(np.uint8))
    image.save(OUT / f"{name}.webp", quality=quality, method=4)


# All skins use the same places on their textures.
DENSITY = {"head": 1.0, "neck": 0.5, "arms": 0.4, "hands": 0.62}


def skin_sheet(paint):
    """`paint` gets the size of the whole texture and returns it for one part of the body."""
    sheet = Sheet(1152, 1400, 3)
    parts = {}
    for part, chosen in SKIN.items():
        parts[part] = body_piece(chosen)
        size = round(2048 * DENSITY[part])
        cut_out(sheet, parts[part], paint((size, size), part))
    sheet.pack()
    return sheet.pixels, parts


# Dark skin gets the same tone at every age. Otherwise some of the pictures are far too red.
DARK_SKIN = np.array([0.35, 0.21, 0.145])


def make_skin(title, number):
    source = Image.open(SOURCE / "skins/textures" / f"{SKINS[title][number]}.png").convert("RGB")
    pixels, parts = skin_sheet(lambda size, part: np.asarray(source.resize(size, Image.LANCZOS), np.float32) / 255)
    if number >= 3:
        head = parts["head"]
        spots = (head.uv[np.unique(head.uv_faces)] * [pixels.shape[1] - 1, pixels.shape[0] - 1]).round().astype(int)
        pixels = np.clip(pixels * DARK_SKIN / np.median(pixels[spots[:, 1], spots[:, 0]], 0), 0, 1)
    save(pixels, f"skin_{title}_{number}")


# ---------------------------------------------------------------- beards

def beard(points):
    """How long a full beard, a moustache and a goatee grow here, from 0 to 1."""
    x, y, z = np.abs(points[..., 0]), points[..., 1], points[..., 2]
    lips = np.where(z > 1.2, ramp(0.9, 1.25, np.hypot(x / 0.29, (y - 7.5) / 0.12)), 1)
    jaw = ramp(0, 0.14, z - 0.62 - 0.42 * np.maximum(7.7 - y, 0))
    cheek = ramp(0, 0.14, np.interp(z, [0.5, 0.8, 0.92, 1.15, 1.35, 1.45, 1.6], [8.2, 8.15, 7.85, 7.64, 7.6, 7.7, 7.76]) - y)
    full = jaw * cheek * lips
    moustache = ramp(0, 0.05, 7.75 - y) * ramp(0, 0.05, y - 7.4) * ramp(0, 0.08, 0.38 - x) * ramp(1.2, 1.35, z) * lips
    goatee = full * np.maximum(ramp(0, 0.1, 0.34 - x) * ramp(1.05, 1.2, z), moustache)
    return np.stack([full, moustache, goatee], -1)


def shells(length, count=8):
    """Thin layers above the skin. Every layer shows fewer hairs, and all of them end at the skin around the beard."""
    chosen = library.faces[HEAD][length[library.faces[HEAD]].max(1) > 0.02]
    used, faces = np.unique(chosen, return_inverse=True)
    faces = faces.reshape(-1, 4)
    places, length = MAN[used], length[used]
    outside = body_piece(HEAD).normals(MAN)[used]
    down = np.array([0, -1.0, 0]) - outside * -outside[:, 1:2]
    offsets, shade = [], []
    for layer in np.arange(1, count + 1) / count:
        offsets.append((outside * layer * 0.8 + down * layer ** 2 * 0.5) * length[:, None])
        thin = ramp(0, 0.5, length / length.max())
        shade.append(0.99 * (1 - thin) + (0.12 + 0.8 * layer) * thin)
    refs = np.tile(np.repeat(used[:, None], 3, 1), (count, 1))
    around = np.arctan2(places[:, 0], places[:, 2] - 0.5) * 1.0
    uv = np.tile(np.stack([around, places[:, 1]], 1) / 0.4, (count, 1))
    all_faces = np.concatenate([faces + layer * len(used) for layer in range(count)])
    piece = Piece(refs, np.tile([1.0, 0, 0], (len(refs), 1)), np.concatenate(offsets), [], all_faces, uv, all_faces)
    return {"piece": piece, "covers": (), "shade": np.concatenate(shade)}


grows = beard(MAN)
pieces["beard_full"] = shells(grows[:, 0] * (0.09 + 0.06 * ramp(1.2, 1.5, MAN[:, 2]) * ramp(7.45, 7.1, MAN[:, 1])))
pieces["beard_moustache"] = shells(grows[:, 1] * 0.085)
pieces["beard_goatee"] = shells(grows[:, 2] * 0.12)


def soft(field, axis, reach):
    return sum(np.roll(field, step, axis) for step in range(-reach, reach + 1)) / (2 * reach + 1)


strand = soft(soft(rng.random((256, 256)), 0, 7), 1, 0)
strand = strand + 0.3 * soft(soft(rng.random((256, 256)), 0, 12), 1, 6)
rank = np.empty(strand.size)
rank[np.argsort(strand.ravel())] = np.linspace(0, 1, strand.size)
grey = 0.5 * (0.75 + 0.5 * soft(rng.random((256, 256)), 0, 9) + 0.25 * (rank.reshape(strand.shape) - 0.5))
save(np.stack([grey, grey, grey, rank.reshape(strand.shape)], 2), "strands", 92)


def paint_beard(size, part):
    if part != "head":
        return np.zeros((size[1], size[0], 3), np.float32)
    piece = body_piece(HEAD)
    return beard(paint_values(size, piece.uv, piece.uv_faces, MAN, piece.faces)).astype(np.float32)


mask, parts = skin_sheet(paint_beard)
for part, piece in parts.items():
    pieces["skin_" + part] = {"piece": piece, "covers": ()}
save(np.asarray(Image.fromarray((mask * 255).astype(np.uint8)).resize((576, 700), Image.BOX), np.float32) / 255, "beard", 90)

with fork.Pool() as pool:
    pool.starmap(make_skin, [(title, number) for title, names in SKINS.items() for number in range(len(names))], 1)
# Nothing is fully transparent, because the import of Godot changes the colours of such places.
clothes.pixels[..., 3] = 0.15 + 0.85 * clothes.pixels[..., 3]
save(clothes.pixels[..., :4], "clothes")
save(clothes.pixels[..., 4:], "clothes_normal", 90)


# ---------------------------------------------------------------- eyes, hair and everything else that is drawn on lines

EYES = {"brown": (0.33, 0.19, 0.11), "brownlight": (0.5, 0.35, 0.18), "green": (0.38, 0.45, 0.26),
        "bluegreen": (0.33, 0.5, 0.48), "blue": (0.31, 0.47, 0.66), "grey": (0.55, 0.6, 0.62)}
eyes = []
for name, colour in EYES.items():
    eye = load(SOURCE / f"eyes/materials/{name}_eye.png", (256, 256))
    # The originals shine like glass. Real eyes are paler.
    iris = np.max([1 - ramp(27, 31, np.hypot(*(np.mgrid[:256, :256] - np.array(middle)[:, None, None]))) for middle in ((76, 180), (181, 74))], 0)[..., None]
    light = eye.mean(-1, keepdims=True)
    light = light / light[iris[..., 0] > 0.5].mean()
    eyes.append(eye * (1 - iris) + np.clip(light * np.array(colour), 0, 1) * iris)
save(np.concatenate(eyes, 1), "eyes", 92)
pieces["eyes"] = {"piece": Piece.of(Garment(SOURCE / "eyes", "low-poly")), "covers": ()}

lines = Sheet(1024, 512, 4)


def lonely(path, size):
    """Hair in a neutral grey, so that a tint decides its colour."""
    pixels = load(path, size, "RGBA")
    pixels[..., :3] = normalized(pixels[..., :3], pixels[..., 3] > 0.5, 0.35)
    pixels[..., :3] = grow(pixels[..., :3], pixels[..., 3] > 0.3, 8)
    return pixels


for title, folder, name in [("brows_0", "eyebrows", "eyebrow001"), ("brows_1", "eyebrows", "eyebrow012"), ("brows_2", "eyebrows", "eyebrow009"),
                            ("lashes", "eyelashes", "eyelashes01")]:
    piece = Piece.of(Garment(SOURCE / folder, name))
    cut_out(lines, piece, lonely(next((SOURCE / folder / name).glob("*.png")), (300, 300)))
    pieces[title] = {"piece": piece, "covers": ()}
lines.pack()
save(lines.pixels, "lines", 90)

HAIR = {"short": "short02", "side": "short04", "neat": "short03", "curls": "short01", "afro": "afro01", "bob": "bob01",
        "fringe": "bob02", "long": "long01", "ponytail": "ponytail01", "braid": "braid01"}
for title, name in HAIR.items():
    pieces["hair_" + title] = {"piece": Piece.of(Garment(SOURCE / "hair", name)), "covers": ()}
    save(lonely(next((SOURCE / "hair" / name).glob("*diffuse.png")), (640, 640)), "hair_" + title)


# ---------------------------------------------------------------- the file for the game

def to_game(vectors):
    """Metres instead of decimetres, and the figure looks to -z like everything in Godot."""
    return np.asarray(vectors, np.float32) * np.float32([-0.1, 0.1, -0.1])


used = np.unique(np.concatenate(
    [np.unique(entry["piece"].refs[np.unique(entry["piece"].faces)]) for entry in pieces.values()]
    + [np.array([v for _, a, b, _ in entry["piece"].scales for v in (a, b)], int) for entry in pieces.values()]
    + [np.array(corners, int) for bone in BONES for corners in bone[2:4]]))
number = np.full(len(library.points), -1)
number[used] = np.arange(len(used))
blob = bytearray()


def store(array, kind):
    """Rounding the numbers makes the file much smaller. Nobody sees a hundredth of a millimetre."""
    array = np.asarray(array)
    if kind == "f":
        array = np.round(array.astype(np.float64) * 65536) / 65536
    place = len(blob)
    blob.extend(array.astype({"f": "<f4", "i": "<i4"}[kind]).tobytes())
    return [place, len(blob) - place]


content = {
    "bones": [[name, NAMES.index(parent) if parent else -1, number[start].tolist(), number[end].tolist()]
              for name, parent, start, end, _ in BONES],
    "rims": {name: [int(number[HEAD_POINTS[np.argmin(np.linalg.norm(MAN[HEAD_POINTS] - (0, *place), axis=1))]]) for place in rim]
             for name, rim in RIMS.items()},
    "shapes": {name: store(to_game(shape[used]), "f") for name, shape in SHAPES.items()},
    "pieces": {},
}
for title, entry in pieces.items():
    piece = entry["piece"]
    corners = np.stack([piece.faces, piece.uv_faces], 2).reshape(-1, 2)
    unique, order = np.unique(corners, axis=0, return_inverse=True)
    quads = order.reshape(-1, 4)
    # Godot wants the corners of a front side clockwise.
    triangles = np.concatenate([quads[:, (0, 2, 1)], quads[:, (0, 3, 2)]])
    points, spots = unique[:, 0], piece.uv[unique[:, 1]]
    refs = piece.refs[points]
    follow = (WEIGHTS[refs] * np.clip(piece.weights[points], 0, None)[:, :, None]).sum(1)
    strongest = np.argsort(-follow, axis=1)[:, :4]
    strength = np.take_along_axis(follow, strongest, 1)
    strength /= np.maximum(strength.sum(1, keepdims=True), 1e-9)
    content["pieces"][title] = {
        "size": len(points),
        "refs": store(number[refs], "i"),
        "weights": store(piece.weights[points], "f"),
        "offsets": store(to_game(piece.offsets[points]), "f"),
        "scales": [["xyz".index(axis), int(number[a]), int(number[b]), size / 10] for axis, a, b, size in piece.scales],
        "uv": store(spots, "f"),
        "bones": store(strongest, "i"),
        "strength": store(strength, "f"),
        "triangles": store(triangles, "i"),
    }
    if "shade" in entry:
        content["pieces"][title]["shade"] = store(entry["shade"][points], "f")
    if "tucks" in entry:
        content["pieces"][title]["tucks"] = {outer: store(to_game(move[points]), "f") for outer, move in entry["tucks"].items()}
    print("%-16s %5d points %5d triangles" % (title, len(points), len(triangles)))
head = json.dumps(content, separators=(",", ":")).encode()
plain = len(head).to_bytes(4, "little") + head + bytes(blob)
packed = zlib.compress(plain, 9)
(GAME / "models/worker.bin").write_bytes(len(plain).to_bytes(4, "little") + packed)
print("worker.bin: %.1f MB, unpacked %.1f MB" % (len(packed) / 1e6, len(plain) / 1e6))
