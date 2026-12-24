"""Collects pieces of many textures on one sheet."""
import numpy as np
from PIL import Image, ImageDraw


def to_linear(srgb):
    return np.where(srgb <= 0.04045, srgb / 12.92, ((srgb + 0.055) / 1.055) ** 2.4)


def to_srgb(linear):
    linear = np.clip(linear, 0, 1)
    return np.where(linear <= 0.0031308, linear * 12.92, 1.055 * linear ** (1 / 2.4) - 0.055)


def load(path, size=None, mode="RGB"):
    image = Image.open(path).convert(mode)
    if size and image.size != size:
        image = image.resize(size, Image.LANCZOS)
    return np.asarray(image, np.float32) / 255


def grow(pixels, mask, steps):
    """Lets the colours run over the edge of their island, so that no seams appear in the distance."""
    pixels, mask = pixels.copy(), mask.copy()
    for _ in range(steps):
        total = np.zeros_like(pixels)
        count = np.zeros(mask.shape, np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            near = np.roll(mask, (dy, dx), (0, 1))
            total += np.roll(pixels, (dy, dx), (0, 1)) * near[..., None]
            count += near
        fresh = ~mask & (count > 0)
        pixels[fresh] = total[fresh] / count[fresh][:, None]
        mask |= fresh
    return pixels


def islands(uv_faces):
    """Numbers of faces that belong together on the texture."""
    parent = np.arange(uv_faces.max() + 1)

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    for face in uv_faces:
        root = find(face[0])
        for corner in face[1:]:
            parent[find(corner)] = root
    roots = np.array([find(face[0]) for face in uv_faces])
    return [np.where(roots == root)[0] for root in np.unique(roots)]


def paint_faces(size, uv, uv_faces):
    """True where the texture is used. The uv have their origin at the top left."""
    image = Image.new("L", size)
    draw = ImageDraw.Draw(image)
    for face in uv_faces:
        draw.polygon([tuple(p) for p in uv[face] * size], fill=255, outline=255)
    return np.asarray(image) > 0


def paint_values(size, uv, uv_faces, values, faces):
    """Spreads values of the vertices, for example their places in space, over the texture."""
    result = np.zeros((size[1], size[0], values.shape[1]), np.float32)
    for uv_face, face in zip(uv_faces, faces):
        for corners in ((0, 1, 2), (0, 2, 3)):
            p = uv[uv_face[list(corners)]] * size - 0.5
            v = values[face[list(corners)]]
            low = np.maximum(np.floor(p.min(0)).astype(int) - 1, 0)
            high = np.minimum(np.ceil(p.max(0)).astype(int) + 2, size)
            if (high <= low).any():
                continue
            x, y = np.meshgrid(np.arange(low[0], high[0]), np.arange(low[1], high[1]))
            (ax, ay), (bx, by), (cx, cy) = p
            area = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay)
            if abs(area) < 1e-9:
                continue
            b = ((x - ax) * (cy - ay) - (cx - ax) * (y - ay)) / area
            c = ((bx - ax) * (y - ay) - (x - ax) * (by - ay)) / area
            inside = (b > -0.05) & (c > -0.05) & (b + c < 1.05)
            spot = ((1 - b - c)[..., None] * v[0] + b[..., None] * v[1] + c[..., None] * v[2])
            result[low[1]:high[1], low[0]:high[0]][inside] = spot[inside]
    return result


class Sheet:
    """Many small pictures on a big one. Their places are known after pack()."""

    def __init__(self, width, height, channels):
        self.pixels = np.zeros((height, width, channels), np.float32)
        self.ground = np.zeros(width, int)
        self.waiting = []

    def add(self, box, tell):
        """`tell` is called with the place of this box."""
        self.waiting.append((box, tell))

    def pack(self):
        """The tallest boxes come first. Each one goes where the ground is lowest."""
        height, width = self.pixels.shape[:2]
        for box, tell in sorted(self.waiting, key=lambda entry: -entry[0].shape[0]):
            rows, columns = box.shape[:2]
            y, x = min((self.ground[x:x + columns].max(), x) for x in range(0, width - columns + 1, 4))
            assert y + rows <= height, "The sheet is full."
            self.pixels[y:y + rows, x:x + columns] = box
            self.ground[x:x + columns] = y + rows
            tell(np.array([x, y]))
        self.waiting.clear()
