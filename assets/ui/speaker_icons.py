"""Render the top-bar speaker icons with Blender in background mode."""

import math
from pathlib import Path
import tempfile

import bpy


HERE = Path(__file__).resolve().parent
CELL = 192
NAVY = (0.008, 0.016, 0.055)
SILVER = (0.42, 0.62, 0.88)
WHITE = (0.84, 0.93, 1)
RED = (0.96, 0.095, 0.13)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = "BLENDER_EEVEE"
scene.render.film_transparent = True
scene.render.resolution_x = scene.render.resolution_y = CELL
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
scene.view_settings.view_transform = "Standard"
bpy.ops.object.camera_add(location=(0, 0, 7))
scene.camera = bpy.context.object
scene.camera.data.type = "ORTHO"
scene.camera.data.ortho_scale = 3.2
for location, energy, size in [((-3, 4, 5), 560, 3.2), ((3, -1, 4), 170, 3.0)]:
    bpy.ops.object.light_add(type="AREA", location=location)
    light = bpy.context.object
    light.data.energy = energy
    light.data.size = size


def material(color):
    name = f"Speaker {color}"
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = next(node for node in mat.node_tree.nodes if node.type == "BSDF_PRINCIPLED")
    shader.inputs["Base Color"].default_value = (*color, 1)
    shader.inputs["Emission Color"].default_value = (*color, 1)
    shader.inputs["Emission Strength"].default_value = 0.24
    shader.inputs["Roughness"].default_value = 0.23
    shader.inputs["Coat Weight"].default_value = 0.35
    return mat


def shape(group, name, points, color, depth, width, filled=False):
    geo = bpy.data.curves.new(name, "CURVE")
    geo.dimensions = "2D" if filled else "3D"
    geo.fill_mode = "BOTH" if filled else "FULL"
    geo.extrude = 0.04 if filled else 0
    geo.bevel_depth = width
    geo.bevel_resolution = 5
    geo.use_fill_caps = True
    spline = geo.splines.new("POLY")
    spline.points.add(len(points) - 1)
    for vertex, (x, y) in zip(spline.points, points):
        vertex.co = (x, y, 0, 1)
    spline.use_cyclic_u = filled
    obj = bpy.data.objects.new(name, geo)
    obj.location.z = depth
    geo.materials.append(material(color))
    group.objects.link(obj)


def make_icon(on):
    group = bpy.data.collections.new("Sound on" if on else "Sound off")
    scene.collection.children.link(group)
    speaker = [(-1.28, -0.39), (-0.81, -0.39), (-0.15, -0.96), (0.12, -0.96),
               (0.12, 0.96), (-0.15, 0.96), (-0.81, 0.39), (-1.28, 0.39)]
    shape(group, "Speaker outline", speaker, NAVY, 0, 0.115, True)
    shape(group, "Speaker housing", speaker, SILVER, 0.1, 0.07, True)
    face = [(-0.74, -0.31), (-0.07, -0.82), (-0.01, -0.82),
            (-0.01, 0.82), (-0.07, 0.82), (-0.74, 0.31)]
    shape(group, "Speaker face", face, WHITE, 0.23, 0.026, True)
    if on:
        for i, radius in enumerate((0.55, 1.03), 1):
            wave = [(0.23 + radius * math.cos(angle), radius * math.sin(angle))
                    for angle in [math.radians(-54 + j * 108 / 32) for j in range(33)]]
            shape(group, f"Wave {i} outline", wave, NAVY, 0.08, 0.15)
            shape(group, f"Wave {i}", wave, WHITE, 0.17, 0.09)
    else:
        slash = [(-0.83, -0.92), (1.14, 0.91)]
        shape(group, "Mute slash outline", slash, NAVY, 0.39, 0.175)
        shape(group, "Mute slash", slash, RED, 0.49, 0.115)
    return group


groups = [make_icon(True), make_icon(False)]
pixels = [0.0] * (CELL * CELL * 8)
with tempfile.TemporaryDirectory(prefix="arena-speaker-") as temp:
    for i, group in enumerate(groups):
        for other in groups:
            other.hide_render = other != group
        scene.render.filepath = str(Path(temp) / f"{i}.png")
        bpy.ops.render.render(write_still=True)
        rendered = bpy.data.images.load(scene.render.filepath)
        source = list(rendered.pixels)
        for y in range(CELL):
            offset = (y * CELL * 2 + i * CELL) * 4
            pixels[offset:offset + CELL * 4] = source[y * CELL * 4:(y + 1) * CELL * 4]
        bpy.data.images.remove(rendered)

groups[0].hide_render = False
groups[1].hide_render = groups[1].hide_viewport = True
scene.render.filepath = "//speaker-preview.png"
sheet = bpy.data.images.new("Speaker toggle atlas", CELL * 2, CELL, alpha=True)
sheet.pixels = pixels
sheet.filepath_raw = str(HERE / "speaker-icons.png")
sheet.file_format = "PNG"
sheet.save()
sheet.pack()
bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "speaker-icons.blend"))
