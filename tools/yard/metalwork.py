"""The workshop for everything made of sheet metal: collects shapes, gives them paint, rust and soft shadows, and saves them.

What the shader of the yard reads:
UV       moves the pattern of rust and scratches, so that it differs from part to part
COLOR    the colour of the part, and in the alpha how much light gets to it
UV2.x    how much of the paint has come off, from 0 to 1
UV2.y    what the part is made of: PAINT takes on the colour of the whole thing, the others keep their own
"""
import random
import sys
from math import cos, pi, sin
from pathlib import Path

import bpy
import bmesh
import numpy as np
from mathutils import Euler, Vector, noise

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/junk"))
import shapes  # noqa: E402

PAINT, STEEL, PLASTIC, GLASS = 0.0, 1.0, 2.0, 3.0
WHITE = (1.0, 1.0, 1.0)
ANY = "steel"  # The shapes ask for a place on the atlas of the heap, which nobody needs here.


class Look:
    def __init__(self, tone=WHITE, kind=PAINT, rust=0.15):
        self.tone, self.kind, self.rust = tone, kind, rust


class Thing:
    def __init__(self):
        self.points, self.faces, self.looks, self.shifts = [], [], [], []

    def put(self, points, faces, look, shift=None):
        start = len(self.points)
        self.points += [Vector(p) for p in points]
        self.faces += [[start + i for i in face] for face in faces]
        self.looks += [look] * len(faces)
        self.shifts += [shift or (random.random() * 2.0, random.random() * 2.0)] * len(faces)
        return self

    def add(self, shape, look, at=(0, 0, 0), turn=(0, 0, 0), scale=(1, 1, 1)):
        rotation = Euler(turn).to_matrix()
        return self.put([rotation @ (p * Vector(scale)) + Vector(at) for p in shape.points], shape.faces, look)

    def join(self, other, at=(0, 0, 0), turn=(0, 0, 0)):
        start = len(self.points)
        rotation = Euler(turn).to_matrix()
        self.points += [rotation @ p + Vector(at) for p in other.points]
        self.faces += [[start + i for i in face] for face in other.faces]
        self.looks += other.looks
        self.shifts += other.shifts
        return self

    def bend(self, change):
        self.points = [Vector(change(p)) for p in self.points]
        return self


def box(size, radius=0.0, cuts=0):
    return shapes.box(size, ANY, radius, cuts)


def bar(a, b, size, up=(0, 0, 1)):
    """A straight beam with a square or rectangular profile."""
    wide, high = (size, size) if isinstance(size, (int, float)) else size
    a, b = Vector(a), Vector(b)
    if abs((b - a).normalized().dot(Vector(up))) > 0.99:
        up = (0, 1, 0)
    outline = [(-wide / 2, -high / 2), (wide / 2, -high / 2), (wide / 2, high / 2), (-wide / 2, high / 2)]
    return shapes.sweep([a, b], outline, ANY, up, caps=ANY)


def slat(a, b, size, steps=6, up=(0, 0, 1)):
    """A bar with points in between, so that it bends together with what it sits on."""
    wide, high = size
    a, b = Vector(a), Vector(b)
    outline = [(-wide / 2, -high / 2), (wide / 2, -high / 2), (wide / 2, high / 2), (-wide / 2, high / 2)]
    return shapes.sweep([a.lerp(b, i / steps) for i in range(steps + 1)], outline, ANY, up, caps=ANY)


def pipe(path, radius, sides=8):
    return shapes.tube(path, radius, ANY, sides)


def turned(profile, sides=20):
    return shapes.lathe(profile, ANY, sides)


# ---------------------------------------------------------------- cutting

def solid(points, faces, name="solid"):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(p) for p in points], [], faces)
    work = bmesh.new()
    work.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(work, faces=work.faces)
    work.to_mesh(mesh)
    work.free()
    mesh.materials.append(bpy.data.materials.get(name) or bpy.data.materials.new(name))
    thing = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(thing)
    return thing


def prism(outline, place, near, far, name):
    """A flat outline pulled from `near` to `far`. place(a, b, depth) says where its points are."""
    count = len(outline)
    points = [place(a, b, near) for a, b in outline] + [place(a, b, far) for a, b in outline]
    faces = [list(range(count)), list(range(count, 2 * count))[::-1]]
    faces += [[i, (i + 1) % count, (i + 1) % count + count, i + count] for i in range(count)]
    return solid(points, faces, name)


def carve(body, cutters):
    """Cuts solids out of a body. Returns points, triangles, and for each triangle the name of what it came from."""
    for cutter in cutters:
        change = body.modifiers.new("cut", "BOOLEAN")
        change.object = cutter
        change.operation = "DIFFERENCE"
        change.solver = "MANIFOLD"
        change.material_mode = "TRANSFER"
    graph = bpy.context.evaluated_depsgraph_get()
    done = body.evaluated_get(graph)
    mesh = done.to_mesh()
    work = bmesh.new()
    work.from_mesh(mesh)
    bmesh.ops.remove_doubles(work, verts=work.verts, dist=0.0005)
    bmesh.ops.triangulate(work, faces=[f for f in work.faces if len(f.verts) > 4])
    names = [slot.material.name for slot in done.material_slots]
    points = [v.co.copy() for v in work.verts]
    faces = [[v.index for v in f.verts] for f in work.faces]
    origins = [names[f.material_index] for f in work.faces]
    work.free()
    done.to_mesh_clear()
    for thing in [body, *cutters]:
        bpy.data.objects.remove(thing)
    return points, faces, origins


# ---------------------------------------------------------------- saving

def finish(name, thing, rust=None, floor=False, reach=0.6, sharp=0.6, material=None):
    """Turns a thing into an object. rust(point) adds to the rust of the parts, `floor` darkens what is close to the ground."""
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(p) for p in thing.points], [], thing.faces)
    looks = mesh.attributes.new("look", "INT", "FACE")
    looks.data.foreach_set("value", range(len(thing.faces)))
    work = bmesh.new()
    work.from_mesh(mesh)
    bmesh.ops.dissolve_degenerate(work, edges=work.edges, dist=0.0003)
    bmesh.ops.triangulate(work, faces=[f for f in work.faces if len(f.verts) > 3])
    work.to_mesh(mesh)
    work.free()
    mesh.validate()
    mesh.shade_smooth()
    mesh.set_sharp_from_angle(angle=sharp)
    index = np.empty(len(mesh.loops), np.int32)
    mesh.loops.foreach_get("vertex_index", index)
    points = np.empty(len(mesh.vertices) * 3, np.float32)
    mesh.vertices.foreach_get("co", points)
    points = points.reshape(-1, 3)
    face_of = np.repeat(np.arange(len(mesh.polygons)), 3)
    origin = np.empty(len(mesh.polygons), np.int32)
    mesh.attributes["look"].data.foreach_get("value", origin)
    tone = np.array([look.tone for look in thing.looks])[origin][face_of]
    kind = np.array([look.kind for look in thing.looks])[origin][face_of]
    off = np.array([look.rust for look in thing.looks])[origin][face_of]
    if rust:
        extra = np.array([rust(Vector(p)) for p in points])[index]
        off = np.where(kind < PLASTIC, off + extra, off)
    first, second = mesh.uv_layers.new(name="UVMap"), mesh.uv_layers.new(name="UV2")
    first.data.foreach_set("uv", np.array(thing.shifts)[origin][face_of].astype(np.float32).ravel())
    second.data.foreach_set("uv", np.stack([np.clip(off, 0, 1), kind / 4.0], 1).astype(np.float32).ravel())
    mesh.materials.append(material or bpy.data.materials.get("metal") or bpy.data.materials.new("metal"))
    result = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(result)
    light = shadows(result, floor, reach)
    colours = mesh.color_attributes.new("COLOR", "FLOAT_COLOR", "CORNER")
    colours.data.foreach_set("color", np.concatenate([tone, light[index][:, None]], 1).astype(np.float32).ravel())
    mesh.color_attributes.active_color = colours
    print(f"{name:16} {len(mesh.polygons):6} triangles")
    return result


def finish_signs(name, signs):
    """Writing and warnings that stick on a thing. Every sign is a list of points, faces and places in signs.webp."""
    points, faces, places = [], [], []
    for own, own_faces, own_places in signs:
        faces += [[len(points) + i for i in face] for face in own_faces]
        points += [tuple(p) for p in own]
        places += own_places
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(points, [], faces)
    layer = mesh.uv_layers.new(name="UVMap")
    for loop in mesh.loops:
        layer.data[loop.index].uv = places[loop.vertex_index]
    mesh.materials.append(bpy.data.materials.get("signs") or bpy.data.materials.new("signs"))
    result = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(result)
    return result


def shadows(thing, floor, reach, samples=64):
    """How much of the sky every point sees."""
    scene, mesh = bpy.context.scene, thing.data
    scene.render.engine = "CYCLES"
    scene.cycles.samples = samples
    if scene.world is None:
        scene.world = bpy.data.worlds.new("world")
    scene.world.light_settings.distance = reach
    layer = mesh.color_attributes.new("light", "FLOAT_COLOR", "POINT")
    mesh.color_attributes.active_color = layer
    ground = None
    if floor:
        ground = solid([(-20, -20, 0), (20, -20, 0), (20, 20, 0), (-20, 20, 0)], [[0, 1, 2, 3]], "ground")
    hidden = [o for o in scene.collection.objects if o not in (thing, ground)]
    for other in hidden:
        other.hide_render = True
    bpy.ops.object.select_all(action="DESELECT")
    thing.select_set(True)
    bpy.context.view_layer.objects.active = thing
    bpy.ops.object.bake(type="AO", target="VERTEX_COLORS")
    for other in hidden:
        other.hide_render = False
    values = np.empty(len(mesh.vertices) * 4, np.float32)
    mesh.color_attributes["light"].data.foreach_get("color", values)
    mesh.color_attributes.remove(mesh.color_attributes["light"])
    if ground:
        bpy.data.objects.remove(ground)
    return values.reshape(-1, 4)[:, 0]


def export(path, things):
    bpy.ops.object.select_all(action="DESELECT")
    for thing in things:
        thing.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True, export_materials="PLACEHOLDER", export_yup=True,
                              export_vertex_color="NAME", export_vertex_color_name="COLOR", export_all_vertex_colors=False)
