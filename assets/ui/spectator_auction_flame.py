"""Render the spectator auction's outlined timer flame to a transparent PNG."""

from pathlib import Path

import bpy


OUTPUT = Path(__file__).resolve().parent


def flame_layer(scene, name, start, curves, depth, bottom, top):
    outline = [start]
    for control1, control2, end in curves:
        x, y = outline[-1]
        for step in range(1, 13):
            t = step / 12
            u = 1 - t
            outline.append((
                u**3 * x + 3 * u**2 * t * control1[0] + 3 * u * t**2 * control2[0] + t**3 * end[0],
                u**3 * y + 3 * u**2 * t * control1[1] + 3 * u * t**2 * control2[1] + t**3 * end[1],
            ))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([(x, y, depth) for x, y in outline[:-1]], [], [tuple(range(len(outline) - 1))])
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    nodes.clear()
    link = mat.node_tree.links.new
    coordinates = nodes.new("ShaderNodeTexCoord")
    separate = nodes.new("ShaderNodeSeparateXYZ")
    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = (*bottom, 1)
    ramp.color_ramp.elements[1].color = (*top, 1)
    shader = nodes.new("ShaderNodeEmission")
    link(coordinates.outputs["Generated"], separate.inputs[0])
    link(separate.outputs["Y"], ramp.inputs[0])
    link(ramp.outputs[0], shader.inputs["Color"])
    link(shader.outputs[0], nodes.new("ShaderNodeOutputMaterial").inputs["Surface"])
    mesh.materials.append(mat)
    return obj


def main():
    existing = set(bpy.data.objects)
    scene = bpy.data.scenes.new("Spectator Auction Flame")
    try:
        start = (0.10, 0.92)
        outline = [
            ((0.35, 0.57), (-0.08, 0.46), (0.29, 0.19)),
            ((0.48, 0.22), (0.48, 0.43), (0.47, 0.51)),
            ((0.87, 0.22), (0.88, -0.26), (0.71, -0.52)),
            ((0.53, -0.89), (-0.33, -0.96), (-0.62, -0.57)),
            ((-0.91, -0.22), (-0.67, 0.18), (-0.44, 0.39)),
            ((-0.40, 0.27), (-0.40, 0.11), (-0.27, 0.07)),
            ((-0.35, 0.53), (-0.14, 0.84), start),
        ]
        rim = flame_layer(scene, "Dark outline", start, outline, 0, (0.09, 0.012, 0.009), (0.09, 0.012, 0.009))
        rim.scale = (1.07, 1.07, 1)
        flame_layer(scene, "Glossy red and orange", start, outline, 0.05, (1, 0.45, 0.03), (0.82, 0.022, 0.012))
        hot_start = (0.02, 0.31)
        flame_layer(scene, "Yellow core", hot_start, [
            ((0.14, 0.06), (0.01, 0.00), (0.17, -0.14)),
            ((0.27, -0.20), (0.36, -0.08), (0.34, 0.01)),
            ((0.59, -0.25), (0.46, -0.67), (0.01, -0.68)),
            ((-0.34, -0.67), (-0.52, -0.26), (-0.29, -0.11)),
            ((-0.28, -0.24), (-0.15, -0.29), (-0.12, -0.17)),
            ((-0.12, -0.03), (-0.20, 0.03), hot_start),
        ], 0.10, (1, 0.93, 0.40), (1, 0.39, 0.025))
        scene.render.engine = "BLENDER_EEVEE"
        scene.render.resolution_x = scene.render.resolution_y = 512
        scene.render.resolution_percentage = 100
        scene.render.film_transparent = True
        scene.render.image_settings.file_format = "PNG"
        scene.render.image_settings.color_mode = "RGBA"
        scene.view_settings.view_transform = "Standard"
        camera_data = bpy.data.cameras.new("Flame Camera")
        camera = bpy.data.objects.new(camera_data.name, camera_data)
        scene.collection.objects.link(camera)
        camera.location = (0, 0, 8)
        camera_data.type = "ORTHO"
        camera_data.ortho_scale = 2.22
        scene.camera = camera
        scene.render.filepath = str(OUTPUT / "spectator-auction-flame.png")
        bpy.ops.render.render(write_still=True, scene=scene.name)
        bpy.data.libraries.write(str(OUTPUT / "spectator-auction-flame.blend"), {scene}, fake_user=True, compress=True)
    finally:
        for obj in tuple(bpy.data.objects):
            if obj not in existing:
                bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.scenes.remove(scene)


if __name__ == "__main__":
    main()
