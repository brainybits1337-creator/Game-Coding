"""A photo studio for small things in large numbers: leaves, stones and blades of grass.

`Pile` collects triangles, `photograph` takes a picture of their colours with soft shadows and one that says
where they look to, so that the sun of the game can shine on the picture later.
"""
import tempfile

import bpy
import numpy as np

UP = np.array([0.0, 0.0, 1.0])


def unit(vectors):
    return vectors / np.maximum(np.linalg.norm(vectors, axis=-1, keepdims=True), 1e-9)


def frames(ways, rolls):
    """Turns that let the x axis look along each way."""
    ways = unit(ways)
    side = unit(np.cross(np.where(np.abs(ways[:, 2:]) > 0.95, [[1.0, 0.0, 0.0]], UP[None]), ways))
    up = np.cross(ways, side)
    c, s = np.cos(rolls)[:, None], np.sin(rolls)[:, None]
    return np.stack([ways, side * c + up * s, up * c - side * s], 2)


class Pile:
    """Collects triangles with a colour and a direction for the light."""

    def __init__(self, seed):
        self.random = np.random.default_rng(seed)
        self.points, self.triangles, self.colours, self.normals, self.count = [], [], [], [], 0

    def put(self, points, triangles, colours, normals):
        self.points.append(points)
        self.triangles.append(triangles + self.count)
        self.colours.append(np.broadcast_to(colours, points.shape))
        self.normals.append(np.broadcast_to(normals, points.shape))
        self.count += len(points)

    def spread(self, template, places, turns, sizes, colours, normals=None):
        """Copies of a small shape. All of a copy has one colour and, if given, one direction."""
        points, triangles = template[:2]
        copies, each = len(places), len(points)
        sizes = np.asarray(sizes, float)
        sizes = np.broadcast_to(sizes[:, None], (copies, 3)) if sizes.ndim == 1 else sizes
        moved = np.einsum("kij,knj->kni", turns, points[None] * sizes[:, None]) + places[:, None]
        corners = triangles[None] + (np.arange(copies) * each)[:, None, None]
        if normals is None:
            looks = np.einsum("kij,knj->kni", turns, template[2][None] / sizes[:, None]).reshape(-1, 3)
        else:
            looks = np.repeat(normals, each, 0)
        self.put(moved.reshape(-1, 3), corners.reshape(-1, 3), np.repeat(colours, each, 0), unit(looks))

    def limb(self, path, start, end, colour, sides=6):
        """A branch that gets thinner along its path."""
        path = np.asarray(path)
        turns = frames(unit(np.gradient(path, axis=0)), np.zeros(len(path)))
        angles = np.linspace(0, 2 * np.pi, sides, endpoint=False)
        ring = np.stack([np.zeros(sides), np.cos(angles), np.sin(angles)], 1)
        rings = np.einsum("kij,nj->kni", turns, ring)
        points = path[:, None] + rings * np.linspace(start, end, len(path))[:, None, None]
        a = np.arange(sides)
        quads = np.concatenate([np.stack([a, (a + 1) % sides, (a + 1) % sides + sides, a + sides], 1) + sides * k for k in range(len(path) - 1)])
        shade = self.random.uniform(0.8, 1.15, (len(path), sides, 1))
        self.put(points.reshape(-1, 3), np.concatenate([quads[:, [0, 1, 2]], quads[:, [0, 2, 3]]]),
                 (np.asarray(colour) * shade).reshape(-1, 3), rings.reshape(-1, 3))


def leaves(random, count, size, spread, wide=0.34):
    """A tuft of leaves around the origin. Every leaf is a small kite."""
    places = random.normal(size=(count, 3)) * spread
    turns = frames(random.normal(size=(count, 3)), random.random(count) * 6.28)
    kite = np.array([[0, 0, 0], [0.45, wide, 0.05], [1, 0, 0], [0.45, -wide, 0.05]]) * size
    points = (np.einsum("kij,nj->kni", turns, kite) + places[:, None]).reshape(-1, 3)
    corners = np.array([[0, 1, 2], [0, 2, 3]])[None] + (np.arange(count) * 4)[:, None, None]
    return points, corners.reshape(-1, 3)


def photograph(pile, height, width, size, reach, above=False, samples=(24, 12)):
    """Returns the colours with their alpha, and the directions, seen from the front or from above.

    In the directions red points to the right of the picture, green to its top and blue to the viewer.
    From above there is a third picture with the heights from 0 to 1."""
    points, triangles, looks = np.concatenate(pile.points), np.concatenate(pile.triangles), unit(np.concatenate(pile.normals))
    if not above:
        looks = np.stack([looks[:, 0], looks[:, 2], -looks[:, 1]], 1)
    pictures, passes = [], [np.concatenate(pile.colours), looks / 2 + 0.5]
    if above:
        low, high = points[:, 2].min(), points[:, 2].max()
        passes.append(np.repeat((points[:, 2:] - low) / (high - low), 3, 1))
    for kind, values in enumerate(passes):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        mesh = bpy.data.meshes.new("pile")
        mesh.vertices.add(len(points))
        mesh.vertices.foreach_set("co", points.astype(np.float32).ravel())
        mesh.loops.add(triangles.size)
        mesh.loops.foreach_set("vertex_index", triangles.astype(np.int32).ravel())
        mesh.polygons.add(len(triangles))
        mesh.polygons.foreach_set("loop_start", np.arange(0, triangles.size, 3, dtype=np.int32))
        layer = mesh.attributes.new("tone", "FLOAT_COLOR", "POINT")
        layer.data.foreach_set("color", np.concatenate([values, np.ones((len(values), 1))], 1).astype(np.float32).ravel())
        mesh.update()
        mesh.materials.append(_paint(reach if kind == 0 else 0.0))
        scene = bpy.context.scene
        scene.collection.objects.link(bpy.data.objects.new("pile", mesh))
        pictures.append(_render(scene, height, width, size, samples[min(kind, 1)], above))
    return [pictures[0]] + [picture[..., :3] for picture in pictures[1:]]


def _paint(reach):
    """Shows the colours of the points as they are, with soft shadows if `reach` says how far to look for neighbours."""
    material = bpy.data.materials.new("tone")
    material.use_nodes = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    nodes.clear()
    tone, glow, out = nodes.new("ShaderNodeVertexColor"), nodes.new("ShaderNodeEmission"), nodes.new("ShaderNodeOutputMaterial")
    tone.layer_name = "tone"
    last = tone
    if reach:
        last = nodes.new("ShaderNodeAmbientOcclusion")
        last.inputs["Distance"].default_value = reach
        last.samples = 4
        links.new(tone.outputs["Color"], last.inputs["Color"])
    links.new(last.outputs["Color"], glow.inputs["Color"])
    links.new(glow.outputs[0], out.inputs[0])
    return material


def _render(scene, height, width, size, samples, above):
    camera = bpy.data.cameras.new("camera")
    camera.type = "ORTHO"
    camera.ortho_scale = max(height, width)
    camera.clip_end = 1000.0
    eye = bpy.data.objects.new("camera", camera)
    eye.location = (0.0, 0.0, 200.0) if above else (0.0, -200.0, height / 2.0)
    eye.rotation_euler = (0.0 if above else np.pi / 2.0, 0.0, 0.0)
    scene.collection.objects.link(eye)
    scene.camera = eye
    scene.render.engine = "CYCLES"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = False
    scene.cycles.use_adaptive_sampling = False
    scene.cycles.max_bounces = 0
    scene.render.film_transparent = True
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.view_settings.view_transform = "Raw"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.color_depth = "16"
    with tempfile.TemporaryDirectory() as folder:
        scene.render.filepath = f"{folder}/picture.png"
        bpy.ops.render.render(write_still=True)
        picture = bpy.data.images.load(scene.render.filepath)
        picture.colorspace_settings.name = "Non-Color"
        pixels = np.empty(size[0] * size[1] * 4, np.float32)
        picture.pixels.foreach_get(pixels)
    return pixels.reshape(size[1], size[0], 4)[::-1]


def shrink(picture, factor=2):
    height, width = picture.shape[0] // factor, picture.shape[1] // factor
    return picture.reshape(height, factor, width, factor, -1).mean((1, 3))


def fill_edges(colour, alpha, steps=24):
    """Lets the colours run into the empty space, so that no dark rims appear in the distance."""
    weight = alpha.copy()
    result = colour * alpha
    for _ in range(steps):
        spread = sum(np.roll(result, shift, axis) for shift, axis in ((1, 0), (-1, 0), (1, 1), (-1, 1)))
        around = sum(np.roll(weight, shift, axis) for shift, axis in ((1, 0), (-1, 0), (1, 1), (-1, 1)))
        empty = weight < 0.02
        result = np.where(empty, spread / 4, result)
        weight = np.where(empty, around / 4, weight)
    return result / np.maximum(weight, 1e-4)


def cut_out(colour, normal):
    """Half the size, with colours that reach a little beyond the edges of the thing."""
    alpha = colour[..., 3:]
    small = shrink(alpha)
    flat = np.maximum(small, 1e-4)
    return (np.concatenate([fill_edges(shrink(colour[..., :3] * alpha) / flat, small), small], 2),
            fill_edges(shrink(normal * alpha) / flat, small))


def bytes_of(picture):
    """Pictures lose the colours of pixels that are completely empty, so there are none."""
    pixels = np.uint8(np.clip(picture, 0, 1) * 255 + 0.5)
    if pixels.shape[2] == 4:
        pixels[..., 3] = np.maximum(pixels[..., 3], 2)
    return pixels
