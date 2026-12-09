"""Render the Profile icon atlas with Blender in background mode."""

import math
import os
from pathlib import Path
import tempfile

import bpy


HERE = Path(__file__).resolve().parent
CELL = 192
NAVY = (0.008, 0.016, 0.063)
GOLD = (0.93, 0.48, 0.035)
SUN = (1.0, 0.76, 0.19)
BLUE = (0.055, 0.42, 0.96)
ICE = (0.54, 0.83, 1)
RED = (0.94, 0.10, 0.09)
WHITE = (0.96, 0.92, 0.82)
PURPLE = (0.38, 0.17, 0.85)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = "BLENDER_EEVEE"
scene.render.resolution_x = scene.render.resolution_y = CELL
scene.render.resolution_percentage = 100
scene.render.film_transparent = True
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
scene.view_settings.view_transform = "Standard"

bpy.ops.object.camera_add(location=(0, 0, 9))
scene.camera = bpy.context.object
scene.camera.data.type = "ORTHO"
scene.camera.data.ortho_scale = 3.25
for position, power, size in [((-3, 4, 6), 680, 4), ((4, 1, 5), 260, 3), ((0, -4, 5), 215, 4)]:
    bpy.ops.object.light_add(type="AREA", location=position)
    bpy.context.object.data.energy = power
    bpy.context.object.data.shape = "DISK"
    bpy.context.object.data.size = size


def material(color):
    name = "Glaze " + str(color)
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = next(node for node in mat.node_tree.nodes if node.type == "BSDF_PRINCIPLED")
    shader.inputs["Base Color"].default_value = (*color, 1)
    shader.inputs["Emission Color"].default_value = (*color, 1)
    shader.inputs["Emission Strength"].default_value = 0.2
    shader.inputs["Roughness"].default_value = 0.24
    shader.inputs["Coat Weight"].default_value = 0.28
    return mat


def polygon(points, color, z=0.15, bevel=0.036):
    shape = bpy.data.curves.new("Enamel shape", "CURVE")
    shape.dimensions = "2D"
    shape.fill_mode = "BOTH"
    shape.extrude = 0.032
    shape.bevel_depth = bevel
    shape.bevel_resolution = 4
    spline = shape.splines.new("POLY")
    spline.points.add(len(points) - 1)
    for vertex, (x, y) in zip(spline.points, points):
        vertex.co = (x, y, 0, 1)
    spline.use_cyclic_u = True
    obj = bpy.data.objects.new("Enamel " + str(color), shape)
    bpy.context.collection.objects.link(obj)
    obj.location.z = z
    shape.materials.append(material(color))
    return obj


def badge(points, color, z=0.15):
    polygon(points, NAVY, z - 0.08, 0.105)
    polygon(points, color, z)


def circle(x, y, r, color, z=0.15, border=False):
    points = [(x + r * math.cos(i * math.tau / 64), y + r * math.sin(i * math.tau / 64)) for i in range(64)]
    if border:
        badge(points, color, z)
    else:
        polygon(points, color, z, min(0.026, r * 0.25))


def plate(x, y, w, h, color, z=0.15, tilt=0):
    c, s = math.cos(tilt), math.sin(tilt)
    points = [(x + a * c - b * s, y + a * s + b * c) for a, b in
              [(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)]]
    badge(points, color, z)


def radial(radii, angle=math.pi / 2):
    return [(r * math.cos(angle + i * math.tau / len(radii)), r * math.sin(angle + i * math.tau / len(radii)))
            for i, r in enumerate(radii)]


def target():
    for r, color, z in [(1.02, BLUE, 0.13), (0.76, ICE, 0.23), (0.55, BLUE, 0.32), (0.29, RED, 0.41)]:
        circle(-0.15, 0.03, r, color, z, r > 1)
    badge([(0.12, -0.02), (1.16, 0.69), (1.24, 0.49), (0.25, -0.18)], SUN, 0.55)
    polygon([(0.84, 0.46), (0.91, 0.92), (1.40, 0.97), (1.23, 0.56)], RED, 0.66)


def controller():
    badge([(-1.3, -0.62), (-1.24, 0.55), (-0.8, 0.85), (0.8, 0.85), (1.24, 0.55),
           (1.3, -0.62), (0.95, -0.85), (0.33, -0.4), (-0.33, -0.4), (-0.95, -0.85)], PURPLE)
    plate(-0.63, 0.22, 0.48, 0.14, WHITE, 0.3)
    plate(-0.63, 0.22, 0.14, 0.48, WHITE, 0.3)
    for x, y, color in [(0.62, 0.46, SUN), (0.83, 0.24, RED), (0.62, 0.02, ICE), (0.42, 0.24, WHITE)]:
        circle(x, y, 0.08, color, 0.31)


def bolt():
    badge([(0.2, 1.35), (-0.91, -0.13), (-0.17, -0.02), (-0.49, -1.3),
           (0.99, 0.41), (0.24, 0.3), (0.61, 1.35)], SUN)


def star():
    badge(radial([1.27, 0.58] * 5), GOLD)
    polygon(radial([1.03, 0.46] * 5), SUN, 0.27)


def castle():
    plate(0, -0.39, 2.40, 1.36, BLUE)
    for x in (-0.83, 0.83):
        plate(x, 0.16, 0.59, 1.96, ICE, 0.23)
        for dx in (-0.2, 0, 0.2):
            plate(x + dx, 1.19, 0.12, 0.17, ICE, 0.24)
    plate(0, -0.59, 0.43, 0.81, NAVY, 0.38)
    circle(0, -0.16, 0.21, NAVY, 0.38)


def scroll():
    plate(0, 0, 1.57, 2.10, WHITE, tilt=-0.08)
    for y in (-1.03, 1.02):
        plate(0, y, 1.92, 0.27, GOLD, 0.30, -0.08)
    for y, width in [(0.52, 1.02), (0.22, 1.02), (-0.09, 0.83), (-0.40, 0.69)]:
        polygon([(-0.51, y), (width - 0.51, y), (width - 0.51, y - 0.07), (-0.51, y - 0.07)], GOLD, 0.32)


def tag():
    badge([(-1.22, -0.09), (0.22, -1.13), (1.25, 0.14), (0.29, 1.02), (-0.86, 0.85)], GOLD)
    circle(-0.68, 0.47, 0.13, NAVY, 0.32)
    polygon([(-0.21, 0.38), (0.89, 0.11), (0.01, -0.79)], SUN, 0.29)


def cards():
    plate(-0.63, 0.03, 0.93, 1.84, BLUE, 0.12, 0.30)
    plate(0.58, 0.03, 0.93, 1.84, PURPLE, 0.16, -0.29)
    plate(0, -0.04, 1.09, 1.95, WHITE, 0.29)
    badge([(0, 0.58), (0.36, 0), (0, -0.58), (-0.36, 0)], RED, 0.47)


def medal(rank, color, inset):
    for x, tilt in [(-0.35, 0.28), (0.35, -0.28)]:
        plate(x, 0.73, 0.59, 1.13, BLUE, 0.12, tilt)
    circle(0, -0.32, 0.83, color, 0.26, True)
    circle(0, -0.32, 0.63, inset, 0.37)
    face = bpy.data.curves.new("Rank", "FONT")
    face.body = str(rank)
    face.align_x = "CENTER"
    face.align_y = "CENTER"
    face.size = 0.90
    face.extrude = 0.028
    face.bevel_depth = 0.017
    obj = bpy.data.objects.new("Rank " + str(rank), face)
    bpy.context.collection.objects.link(obj)
    obj.location = (0, -0.29, 0.51)
    face.materials.append(material(NAVY))


def gear():
    badge(radial([1.19, 1.19, 0.93, 0.93] * 8), ICE)
    circle(0, 0, 0.70, BLUE, 0.27)
    circle(0, 0, 0.40, NAVY, 0.38)
    circle(0, 0, 0.24, ICE, 0.46)


def silhouette():
    circle(0, 0.48, 0.46, ICE, 0.24, True)
    badge([(-0.98, -0.96), (-0.83, -0.48), (-0.5, -0.25), (0.5, -0.25), (0.83, -0.48),
           (0.98, -0.96)], BLUE)


icons = [
    target, controller, bolt, star, castle, scroll, tag, cards,
    lambda: medal(1, GOLD, SUN), lambda: medal(2, (0.51, 0.62, 0.78), ICE),
    lambda: medal(3, (0.69, 0.23, 0.06), (0.89, 0.48, 0.18)), gear, silhouette,
]
sheet_size = CELL * 4
sheet_pixels = [0.0] * (sheet_size * sheet_size * 4)
collections = []
with tempfile.TemporaryDirectory(prefix="arena-profile-") as temp:
    for i, draw in enumerate(icons):
        before = set(bpy.data.objects)
        draw()
        group = bpy.data.collections.new(f"{i:02} {draw.__name__}")
        scene.collection.children.link(group)
        for obj in set(bpy.data.objects) - before:
            for collection in list(obj.users_collection):
                collection.objects.unlink(obj)
            group.objects.link(obj)
        collections.append(group)
        scene.render.filepath = str(Path(temp) / f"{i}.png")
        bpy.ops.render.render(write_still=True)
        image = bpy.data.images.load(scene.render.filepath)
        pixels = list(image.pixels)
        for y in range(CELL):
            offset = (((3 - i // 4) * CELL + y) * sheet_size + i % 4 * CELL) * 4
            sheet_pixels[offset:offset + CELL * 4] = pixels[y * CELL * 4:(y + 1) * CELL * 4]
        bpy.data.images.remove(image)
        group.hide_render = True
        group.hide_viewport = True

collections[0].hide_render = collections[0].hide_viewport = False
scene.render.filepath = "//profile-icons-preview.png"
sheet = bpy.data.images.new("Profile icon atlas", sheet_size, sheet_size, alpha=True)
sheet.pixels = sheet_pixels
sheet.filepath_raw = str(HERE / "profile-icons.png")
sheet.file_format = "PNG"
sheet.save()
sheet.pack()
bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "profile-icons.blend"))
