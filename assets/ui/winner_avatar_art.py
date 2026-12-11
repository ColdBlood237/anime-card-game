"""Render the result-screen grade letters and upright crown in Blender."""

import math
import os
from pathlib import Path

import bpy


OUTPUT = Path(__file__).resolve().parent
GRADES = {
    "S": ("#FFF8AA", "#E68C09"),
    "A": ("#EEBEFF", "#742BD2"),
    "B": ("#A8EDFF", "#1461DE"),
    "C": ("#FFFFFF", "#8F9BAE"),
}


def linear_color(hex_color):
    channels = [int(hex_color[i:i+2], 16) / 255 for i in (1, 3, 5)]
    return tuple(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in channels)


def material(name, bottom, top=None):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*linear_color(bottom), 1)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    nodes.clear()
    shader = nodes.new("ShaderNodeEmission")
    shader.inputs["Color"].default_value = mat.diffuse_color
    links = mat.node_tree.links
    links.new(shader.outputs[0], nodes.new("ShaderNodeOutputMaterial").inputs["Surface"])
    if top:
        coords = nodes.new("ShaderNodeTexCoord")
        split = nodes.new("ShaderNodeSeparateXYZ")
        ramp = nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.elements[0].color = (*linear_color(bottom), 1)
        ramp.color_ramp.elements[1].color = (*linear_color(top), 1)
        ramp.color_ramp.elements.new(0.52).color = (*linear_color(top), 1)
        ramp.color_ramp.elements.new(0.47).color = (*linear_color(bottom), 1)
        links.new(coords.outputs["Generated"], split.inputs[0])
        links.new(split.outputs["Y"], ramp.inputs[0])
        links.new(ramp.outputs[0], shader.inputs["Color"])
    return mat


def lettering(scene, font, grade, center, fill, ink, white):
    curve = bpy.data.curves.new(f"Grade {grade} lettering", "FONT")
    curve.body = grade
    curve.font = font
    curve.align_x = "CENTER"
    curve.align_y = "CENTER"
    curve.materials.append(fill)
    text = bpy.data.objects.new(curve.name, curve)
    scene.collection.objects.link(text)
    with bpy.context.temp_override(scene=scene, view_layer=scene.view_layers[0]):
        bpy.context.view_layer.update()
        depsgraph = bpy.context.evaluated_depsgraph_get()
        mesh = bpy.data.meshes.new_from_object(text.evaluated_get(depsgraph), depsgraph=depsgraph)
    bpy.data.objects.remove(text, do_unlink=True)
    bpy.data.curves.remove(curve)
    for vertex in mesh.vertices:
        vertex.co.x += vertex.co.y * 0.24
    points = [v.co for v in mesh.vertices]
    left, right = min(v.x for v in points), max(v.x for v in points)
    bottom, top = min(v.y for v in points), max(v.y for v in points)
    scale = min(1.70 / (right - left + 0.14), 1.70 / (top - bottom + 0.14))
    for label, amount, height, paint in (
        ("drop", 0.068, 0.02, ink),
        ("edge", 0.065, 0.05, ink),
        ("rim", 0.016, 0.08, white),
        ("face", 0, 0.11, fill),
    ):
        # Offset copies make a round outline without the spikes from offsetting sharp font curves.
        offsets = [(0.0, 0.0)]
        if amount:
            offsets += [(math.cos(n * math.tau / 16) * amount, math.sin(n * math.tau / 16) * amount) for n in range(16)]
        for index, (dx, dy) in enumerate(offsets):
            layer = bpy.data.objects.new(f"Grade {grade} {label} {index}", mesh)
            scene.collection.objects.link(layer)
            layer.material_slots[0].link = "OBJECT"
            layer.material_slots[0].material = paint
            layer.scale = (scale, scale, 1)
            layer.location = (
                center[0] + (dx - (left + right) / 2) * scale,
                center[1] + (dy - (bottom + top) / 2) * scale - (0.055 if label == "drop" else 0),
                height,
            )


def polygon(scene, name, center, height, points, paint):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([(x, y, 0) for x, y in points], [], [tuple(range(len(points)))])
    mesh.materials.append(paint)
    obj = bpy.data.objects.new(name, mesh)
    obj.location = (*center, height)
    scene.collection.objects.link(obj)


def crown(scene, center, ink, white):
    gold = material("Crown gloss", "#F5AA11", "#FFF18A")
    band = material("Cream crown band", "#F0D98D", "#FFFFFF")
    half = [
        (0.00, 0.65), (0.11, 0.30), (0.22, 0.16), (0.34, 0.12),
        (0.48, 0.18), (0.59, 0.27), (0.74, 0.46), (0.65, -0.02), (0.56, -0.37),
    ]
    body = half + [(-x, y) for x, y in reversed(half[1:])]
    polygon(scene, "Crown dark edge", center, 0.01, [(x * 1.054, y * 1.07) for x, y in body], ink)
    polygon(scene, "Crown gold body", center, 0.05, body, gold)

    def capsule(width, radius, y):
        half_width = width / 2 - radius
        return [
            (side * half_width + radius * math.cos(angle), y + radius * math.sin(angle))
            for side, offset in ((1, -math.pi / 2), (-1, math.pi / 2))
            for step in range(17)
            for angle in [offset + math.pi * step / 16]
        ]

    polygon(scene, "Band outline", center, 0.08, capsule(1.27, 0.14, -0.39), ink)
    polygon(scene, "Band fill", center, 0.11, capsule(1.16, 0.086, -0.38), band)
    for tip, (x, y) in enumerate(((-0.74, 0.43), (0.0, 0.65), (0.74, 0.43))):
        radius = 0.147 if tip == 1 else 0.122
        for name, r, depth, paint in (
            ("edge", radius + 0.018, 0.07, ink),
            ("gold", radius, 0.09, gold),
            ("shine", radius * 0.24, 0.12, white),
        ):
            shine = name == "shine"
            points = [
                (x - (0.03 if shine else 0) + math.cos(math.tau * n / 32) * r,
                 y + (0.04 if shine else 0) + math.sin(math.tau * n / 32) * r)
                for n in range(32)
            ]
            polygon(scene, f"Crown tip {tip} {name}", center, depth, points, paint)


def main():
    existing = set(bpy.data.objects)
    scene = bpy.data.scenes.new("Winner Avatar Art")
    try:
        font_path = Path(os.environ.get("WINDIR", "C:/Windows")) / "Fonts" / "ariblk.ttf"
        font = bpy.data.fonts.load(str(font_path), check_existing=True) if font_path.exists() else bpy.data.fonts[0]
        ink = material("Black outline", "#05070D")
        white = material("White rim", "#FFFFFF")
        for index, (grade, (top, bottom)) in enumerate(GRADES.items()):
            lettering(scene, font, grade, (-3 + 2 * index, 1), material(f"Grade {grade} fill", bottom, top), ink, white)
        crown(scene, (-3, -1), ink, white)
        camera_data = bpy.data.cameras.new("Winner Art Camera")
        camera = bpy.data.objects.new(camera_data.name, camera_data)
        scene.collection.objects.link(camera)
        camera.location = (0, 0, 10)
        camera_data.type = "ORTHO"
        camera_data.ortho_scale = 8
        scene.camera = camera
        scene.render.engine = "BLENDER_EEVEE"
        scene.render.resolution_x = 2048
        scene.render.resolution_y = 1024
        scene.render.resolution_percentage = 100
        scene.render.film_transparent = True
        scene.render.image_settings.file_format = "PNG"
        scene.render.image_settings.color_mode = "RGBA"
        scene.view_settings.view_transform = "Standard"
        scene.render.filepath = str(OUTPUT / "winner-avatar-art-512.png")
        bpy.ops.render.render(write_still=True, scene=scene.name)
        bpy.data.libraries.write(str(OUTPUT / "winner-avatar-art.blend"), {scene}, fake_user=True, compress=True)
        atlas = bpy.data.images.load(scene.render.filepath)
        try:
            atlas.scale(1024, 512)
            atlas.filepath_raw = str(OUTPUT / "winner-avatar-art.png")
            atlas.save()
        finally:
            bpy.data.images.remove(atlas)
    finally:
        for obj in tuple(bpy.data.objects):
            if obj not in existing:
                bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.scenes.remove(scene)


if __name__ == "__main__":
    main()
