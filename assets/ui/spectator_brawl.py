"""Build the spectator brawl puff and the transparent 2 x 4 sticker atlas in Blender."""

import math
import os
from pathlib import Path

import bpy


OUTPUT = Path(__file__).resolve().parent
WORDS = ("POW!", "KAPOW!", "WHAM!", "SMACK!", "BAM!", "BOOM!")


def emission(name, color):
    material = bpy.data.materials.new(name)
    material.diffuse_color = (*color, 1)
    material.use_nodes = True
    nodes = material.node_tree.nodes
    nodes.clear()
    shader = nodes.new("ShaderNodeEmission")
    shader.inputs["Color"].default_value = (*color, 1)
    material.node_tree.links.new(shader.outputs[0], nodes.new("ShaderNodeOutputMaterial").inputs["Surface"])
    return material, shader


def glossy_gold():
    material, shader = emission("Brawl • gold lettering", (1.0, 0.55, 0.03))
    nodes = material.node_tree.nodes
    coordinates = nodes.new("ShaderNodeTexCoord")
    split = nodes.new("ShaderNodeSeparateXYZ")
    ramp = nodes.new("ShaderNodeValToRGB")
    colors = [
        (0.0, (1.0, 0.30, 0.01)),
        (0.44, (1.0, 0.61, 0.02)),
        (0.50, (1.0, 0.82, 0.14)),
        (1.0, (1.0, 0.96, 0.58)),
    ]
    for index, (at, color) in enumerate(colors):
        elem = ramp.color_ramp.elements[index] if index < 2 else ramp.color_ramp.elements.new(at)
        elem.position = at
        elem.color = (*color, 1)
    links = material.node_tree.links
    links.new(coordinates.outputs["Generated"], split.inputs[0])
    links.new(split.outputs["Y"], ramp.inputs[0])
    links.new(ramp.outputs[0], shader.inputs["Color"])
    return material


def burst(scene, name, center, size, depth, material):
    vertices = []
    for index in range(24):
        angle = math.tau * index / 24
        radius = 1 if index % 2 == 0 else 0.70
        vertices.append((math.cos(angle) * size[0] * radius, math.sin(angle) * size[1] * radius, 0))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], [tuple(range(len(vertices)))])
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)
    obj.location = (*center, depth)
    mesh.materials.append(material)


def sticker(scene, word, font, center, gold, ink, light):
    layers = []
    for name, offset, z, material in (
        ("drop", 0.055, 0.05, ink),
        ("ink", 0.058, 0.10, ink),
        ("rim", 0.021, 0.15, light),
        ("face", 0.0, 0.20, gold),
    ):
        curve = bpy.data.curves.new(f"{word} {name}", "FONT")
        curve.body = word
        curve.font = font
        curve.align_x = "CENTER"
        curve.align_y = "CENTER"
        curve.offset = offset
        curve.materials.append(material)
        text = bpy.data.objects.new(curve.name, curve)
        scene.collection.objects.link(text)
        with bpy.context.temp_override(scene=scene, view_layer=scene.view_layers[0]):
            bpy.context.view_layer.update()
            depsgraph = bpy.context.evaluated_depsgraph_get()
            mesh = bpy.data.meshes.new_from_object(text.evaluated_get(depsgraph), depsgraph=depsgraph)
        width = text.dimensions.x
        name = text.name
        bpy.data.objects.remove(text, do_unlink=True)
        bpy.data.curves.remove(curve)
        layer = bpy.data.objects.new(name, mesh)
        scene.collection.objects.link(layer)
        layers.append((layer, z, width))
    scale = min(1.40, 4.12 / max(layer[2] for layer in layers))
    for layer, z, _width in layers:
        layer.scale = (scale, scale, 1)
        layer.location = (center[0], center[1] - (0.09 if z == 0.05 else 0), z)


def create_puff(scene):
    with bpy.context.temp_override(scene=scene, view_layer=scene.view_layers[0]):
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, radius=0.46)
        obj = bpy.context.view_layer.objects.active
        obj.name = "Spectator Brawl Puff"
        for vertex in obj.data.vertices:
            x, y, z = vertex.co.normalized()
            lobes = 1 + 0.070 * math.cos(8 * x + 3 * z) * math.cos(4 * y - 2 * z) + 0.043 * math.sin(7 * y + 6 * z)
            vertex.co *= lobes
            vertex.co.x *= 1.10
            vertex.co.z *= 0.90
        for face in obj.data.polygons:
            face.use_smooth = True
        white = bpy.data.materials.new("Brawl • white cloud")
        white.diffuse_color = (1, 1, 1, 1)
        obj.data.materials.append(white)
        options = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
        active_scene = {"use_active_scene": True} if "use_active_scene" in options else {"use_selection": True}
        bpy.ops.export_scene.gltf(
            filepath=str(OUTPUT / "spectator-brawl-puff.glb"),
            export_format="GLB",
            **active_scene,
        )
        return obj


def main():
    existing_objects = set(bpy.data.objects)
    puff_scene = bpy.data.scenes.new("Spectator Brawl • Puff")
    sticker_scene = bpy.data.scenes.new("Spectator Brawl • Stickers")
    try:
        puff = create_puff(puff_scene)
        font_path = Path(os.environ.get("WINDIR", "C:/Windows")) / "Fonts" / "ariblk.ttf"
        font = bpy.data.fonts.load(str(font_path), check_existing=True) if font_path.exists() else bpy.data.fonts[0]
        gold = glossy_gold()
        ink, _ = emission("Brawl • outline", (0.070, 0.025, 0.012))
        light, _ = emission("Brawl • edge light", (1.0, 0.76, 0.17))
        star, _ = emission("Brawl • starburst", (0.95, 0.30, 0.05))
        for index, word in enumerate(WORDS):
            center = (-2.5 if index % 2 == 0 else 2.5, 3.75 - index // 2 * 2.5)
            if index % 2 == 0:
                burst(sticker_scene, word + " burst outline", center, (2.12, 0.94), -0.02, ink)
                burst(sticker_scene, word + " burst fill", center, (2.01, 0.83), 0.0, star)
            sticker(sticker_scene, word, font, center, gold, ink, light)

        camera_data = bpy.data.cameras.new("Brawl Atlas Camera")
        camera = bpy.data.objects.new(camera_data.name, camera_data)
        sticker_scene.collection.objects.link(camera)
        camera.location = (0, 0, 10)
        camera_data.type = "ORTHO"
        camera_data.ortho_scale = 10
        sticker_scene.camera = camera
        sticker_scene.render.engine = "BLENDER_EEVEE"
        sticker_scene.render.resolution_x = sticker_scene.render.resolution_y = 1024
        sticker_scene.render.resolution_percentage = 100
        sticker_scene.render.film_transparent = True
        sticker_scene.render.image_settings.file_format = "PNG"
        sticker_scene.render.image_settings.color_mode = "RGBA"
        sticker_scene.view_settings.view_transform = "Standard"
        sticker_scene.render.filepath = str(OUTPUT / "spectator-brawl-words.png")
        bpy.ops.render.render(write_still=True, scene=sticker_scene.name)
        bpy.data.libraries.write(
            str(OUTPUT / "spectator-brawl.blend"),
            {puff_scene, sticker_scene},
            fake_user=True,
            compress=True,
        )
        print(f"Brawl puff: {len(puff.data.polygons)} triangles")
    finally:
        for obj in tuple(bpy.data.objects):
            if obj not in existing_objects:
                bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.scenes.remove(puff_scene)
        bpy.data.scenes.remove(sticker_scene)


if __name__ == "__main__":
    main()
